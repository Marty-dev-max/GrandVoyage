# Recast: building a navmesh (from voxels to polygons)

Coordinates: right-handed, Y up (same as Roblox). Recast works in voxels: `cs` = cell size on X/Z, `ch` = cell height
on Y, both in world units. Every agent parameter is converted to voxels: `walkableHeight = ceil(agentHeight / ch)`,
`walkableClimb = floor(agentMaxClimb / ch)`, `walkableRadius = ceil(agentRadius / cs)`.

## The pipeline (Sample_SoloMesh order)

| # | Step | What it does | Our analogue |
|---|---|---|---|
| 1 | `rcCalcGridSize` | grid size from the geometry bounds and `cs` | VoxelTerrain N = 2R / cell |
| 2 | `rcCreateHeightfield`, `rcMarkWalkableTriangles`, `rcRasterizeTriangles` | rasterize every triangle into vertical spans per (x, z) column; triangles steeper than `walkableSlopeAngle` are marked not walkable | VoxelTerrain H[] already IS a 1-span heightfield |
| 3 | `rcFilterLowHangingWalkableObstacles` | a non-walkable span just above a walkable one (curb, step) becomes walkable if within `walkableClimb` | step-up |
| 4 | `rcFilterLedgeSpans` | spans next to a drop bigger than `walkableClimb` become not walkable (no standing on cliff lips) | cliff edges |
| 5 | `rcFilterWalkableLowHeightSpans` | not walkable if the gap to the span above is < `walkableHeight` (low ceilings) | caves, under props |
| 6 | `rcBuildCompactHeightfield` | keep only the open space above walkable spans, with neighbour links (a neighbour is connected only if the height difference <= `walkableClimb`) | |
| 7 | `rcErodeWalkableArea(walkableRadius)` | shrink walkable area away from walls/edges by the radius, so the agent CENTRE can go anywhere left | "radius erosion" |
| 8 | area marking (`rcMarkConvexPolyArea`, box, cylinder) | paint area types (water, road, grass, door) used later for costs and flags | PathfindingModifier |
| 9 | regions: `rcBuildDistanceField` + `rcBuildRegions` (watershed), or `rcBuildRegionsMonotone`, or `rcBuildLayerRegions` | group cells into simple regions | |
| 10 | `rcBuildContours(maxSimplificationError, maxEdgeLen)` | trace region borders and simplify them | |
| 11 | `rcBuildPolyMesh(maxVertsPerPoly)` | triangulate contours, merge into convex polygons (<= 6 verts) | the navmesh |
| 12 | `rcBuildPolyMeshDetail(detailSampleDist, detailSampleMaxError)` | extra triangles so heights on slopes/stairs are right | |
| 13 | `dtCreateNavMeshData` | pack polys + detail + off-mesh links + flags for Detour | |

Partition choice (step 9): **watershed** = best polygons, slowest, can leave holes or overlaps in odd spots; good for
precomputed solo meshes. **Monotone** = fastest, long thin polygons (worse paths); fine for runtime rebuilds.
**Layers** = medium, needed for tiles with overlapping floors (tile cache).

## rcConfig: every parameter and how to tune it

| Field | Units | Meaning | Typical start (human, studs) |
|---|---|---|---|
| `cs` | wu | voxel size on X/Z. Smaller = tighter fit to walls, much slower (cost grows ~1/cs^2) | radius / 2 .. radius / 3 (1 stud) |
| `ch` | wu | voxel height. Must resolve step height | cs / 2 (0.5) |
| `walkableSlopeAngle` | deg | steepest walkable triangle | 45 |
| `walkableHeight` | vx | min floor-to-ceiling clearance | ceil(5 / ch) |
| `walkableClimb` | vx | max ledge step | floor(stepHeight / ch) |
| `walkableRadius` | vx | erosion from walls | ceil(radius / cs) |
| `maxEdgeLen` | vx | split long border edges (keeps polys reasonable) | 12 / cs |
| `maxSimplificationError` | vx | how far simplified borders may drift | 1.1 - 1.5 |
| `minRegionArea` | vx^2 | drop tiny isolated islands (rooftops, table tops) | 8 x 8 |
| `mergeRegionArea` | vx^2 | merge small regions into neighbours | 20 x 20 |
| `maxVertsPerPoly` | - | 3..6, use 6 | 6 |
| `detailSampleDist` | wu | 0 = no detail mesh; else sample spacing x cs | 6 x cs |
| `detailSampleMaxError` | wu | allowed height error of the detail mesh | 1 x ch |
| `tileSize`, `borderSize` | vx | tiled build: tile width, and border = walkableRadius + 3 so tiles match | 32-64 |

Symptoms -> knob:
- Paths hug walls or clip corners: raise `walkableRadius` (or use a bigger agent radius).
- Stairs/steps not connected: `walkableClimb` too small, or `ch` too coarse to represent the step.
- Slopes cut into islands: `walkableSlopeAngle` too low, or `cs` large on rough ground.
- Little walkable bits on roofs/rocks: raise `minRegionArea`.
- Agents float/sink on slopes: no detail mesh (`detailSampleDist` 0) or a big `detailSampleMaxError`.
- Build too slow: bigger `cs`, monotone partition, tiles (rebuild only changed tiles).

## Tiles and streaming (Sample_TileMesh)

Big worlds are cut into square tiles built separately (same config, `borderSize` padding so edges line up). Detour
stitches neighbouring tiles at runtime; tiles can be loaded/unloaded/rebuilt one at a time. This is what lets a game
change a door, place a building, or stream a far island without rebuilding everything. Roblox does this for you;
in Luau, mirror it by keeping per-chunk navigation data and rebuilding only the chunk that changed.

## Off-mesh connections

A link between two points that is not walkable ground (jump down, ladder, gap, teleport, boat ramp). Stored with
radius, direction (one-way or both), area and flags. Path following must play a special move when it reaches one.
Roblox: `PathfindingLink` between two Attachments.

## Area types and flags

Each polygon has an area id (0..63; `RC_WALKABLE_AREA` 63 by default) and 16-bit flags. A query filter gives each area
a cost multiplier and includes/excludes flags (e.g. "swim", "door", "disabled"). Cost changes route choice; excluded
flags make polygons impassable for that query only. Roblox: `Costs` table keyed by Material name or modifier Label,
and `math.huge` = forbidden.
