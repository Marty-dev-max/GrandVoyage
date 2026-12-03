# Detour: using the navmesh at runtime

## Queries (dtNavMeshQuery)

| Query | Use |
|---|---|
| `findNearestPoly(center, halfExtents)` | snap a world point (spawn, click, target) onto the mesh. Do this FIRST for start and goal; a point off the mesh = no path |
| `findPath(startRef, endRef, ...)` | A* over polygons -> corridor (list of polygon refs). If the goal is unreachable it returns a PARTIAL path to the closest reachable polygon |
| `findStraightPath(...)` | funnel / string pulling over the corridor -> corner points + flags (start, end, off-mesh link). These are the waypoints to walk |
| `initSlicedFindPath` / `updateSlicedFindPath(maxIter)` / `finalizeSlicedFindPath` | the same A* spread over many frames with an iteration budget. `finalizeSlicedFindPathPartial` keeps going from an existing corridor |
| `raycast(startRef, start, end)` | walk a straight line on the mesh: tells if it is clear, where it hits, the polygons crossed. Used for shortcuts and "can I go straight?" |
| `moveAlongSurface(startRef, start, end)` | slide a position along the mesh (stays on it, slides along walls). The core of an agent step |
| `findDistanceToWall`, `getPolyWallSegments` | wall distance for steering and cover |
| `findPolysAroundCircle`, `findLocalNeighbourhood`, `queryPolygons` | area queries (spawn spots, flee targets, local obstacle walls) |
| `findRandomPoint`, `findRandomPointAroundCircle` | random reachable point (patrol / wander / flee target) |
| `getPolyHeight`, `closestPointOnPoly` | ground height on the mesh |

Query filter (`dtQueryFilter`): per-area cost (`setAreaCost`), include/exclude flags. Different mobs = different
filters on the same mesh (a crab may cross shallow water, a bandit may not).

## Path following (dtPathCorridor + agent update)

1. Keep the corridor (polygon list) for the current goal.
2. Each tick: `findCorners` = the next few straight-path corners. Steer toward the first corner.
3. Optimize: `optimizePathVisibility` (raycast ahead up to `pathOptimizationRange`; if clear, cut the corridor) and
   `optimizePathTopology` (small local re-search every `topologyOptTime`). Gives natural, non-zigzag movement.
4. Move with `moveAlongSurface`, then `fixPathStart` / `trimInvalidPath` if polygons vanished (tile rebuilt).
5. Re-plan when: the target moved enough, the path is invalid, the agent made no progress, or the corridor end is not
   the real goal (partial path) and time passed (`targetReplanTime`).
6. Off-mesh link reached: switch state to "on link", play the special move (jump, climb), then continue.

## Crowd (DetourCrowd): many agents together

Per agent params: `radius`, `height`, `maxAcceleration`, `maxSpeed`, `collisionQueryRange` (who counts as a neighbour,
~12 x radius), `pathOptimizationRange` (~30 x radius), `separationWeight`, `updateFlags`, `obstacleAvoidanceType`
(quality preset 0..3), `queryFilterType`.

Each crowd update, for every agent:
1. Path requests are queued and solved with the sliced search under a global budget (`DT_CROWD_MAX_ITERS_PER_UPDATE`):
   many agents never stall the frame.
2. Neighbours = other agents within `collisionQueryRange` (proximity grid).
3. Desired velocity = toward the next corner, slowing down near the end.
4. **Separation**: push away from neighbours closer than radius x 2, weighted by `separationWeight`.
5. **Obstacle avoidance** (`dtObstacleAvoidanceQuery`): sample candidate velocities (adaptive rings around the desired
   one), score each by time-to-collision with neighbours (as moving circles) and wall segments, plus how far it is from
   the desired velocity and the current one; pick the best. This is a velocity-obstacle / RVO-style method.
6. Integrate with max acceleration, then collision resolution: push overlapping agents apart (a few iterations).
7. Move along the surface, update the corridor.

Cheap version for Roblox (crowd-lite): steps 3 + 4 + a simple wall/ally ray check, run for nearby mobs only, at 5-10 Hz.

## Tile cache (DetourTileCache): moving obstacles

Stores compressed voxel layers per tile. Adding an obstacle (cylinder, box, oriented box) marks the touched tiles; an
update rebuilds only those tiles from the cached layers (fast, no re-rasterization). Use for doors, gates, placed
buildings, barricades. Roblox analogue: `path.Blocked` on existing paths + Roblox updates its own navmesh when parts
change; in our own grid nav, mark the cells of the obstacle and re-run A* only for agents whose path crosses them.

## Costs of the methods (rules of thumb)

- `findNearestPoly` and `raycast` are cheap: use them freely.
- Full `findPath` over a big mesh is the expensive part: cache, slice, and re-plan rarely.
- Crowd avoidance scales with neighbours x samples: cap neighbours (Detour uses 6) and only run it for active agents.
