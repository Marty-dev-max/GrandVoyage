---
name: recast-navigation
description: Navmesh pathfinding and AI movement the Recast/Detour way, applied to Roblox. Use for monster/NPC/pet pathing, chase and flee movement, crowds of mobs that must not bump into each other, PathfindingService setup (agent size, costs, PathfindingModifier, PathfindingLink, Blocked), paths over voxel terrain with steps and cliffs, or a custom Luau grid A* / navmesh when PathfindingService is not enough.
license: Zlib (ideas from recastnavigation by Mikko Mononen and contributors; no code copied)
metadata:
  source: https://github.com/recastnavigation/recastnavigation (commit 9f4ce64, read 2026-12-03)
  triggers: navmesh, pathfinding, PathfindingService, path, waypoint, chase, flee, avoidance, crowd, steering, A*, agent radius, step height, stuck mob, string pulling
---

# Recast Navigation, for Roblox / Luau

recastnavigation is the C++ navmesh library used by Unity, Unreal, Godot and many games. We cannot run C++ in Roblox,
so this skill is the **method**: how Recast builds walkable space, how Detour queries and follows it, and how each idea
maps onto Roblox `PathfindingService` or onto our own Luau code. Read the reference files only when the task needs them:

- `references/recast-build.md` = the navmesh build pipeline and every config parameter (what to tune when paths are wrong).
- `references/detour-runtime.md` = queries, path following, sliced search, crowds / local avoidance, tile cache.
- `references/roblox-mapping.md` = PathfindingService recipes, a Luau grid A* over a heightfield, budgets, debugging.

## The 6 ideas that matter

1. **The navmesh is not collision.** It is a simplified "where an agent of THIS size may stand" map. Never use it for
   physics or exact animation paths; Detour follows it with a movement controller that re-plans.
2. **One navmesh per agent type.** Size (radius + height), max slope, and max step-up decide what is walkable. A crab, a
   human and a giant boss need different settings (Roblox: different `CreatePath` agent params).
3. **Build by voxelizing.** Rasterize geometry into a heightfield of spans, drop spans too steep / too low / ledges,
   shrink walkable area by the agent radius (erode), split into regions, trace contours, make convex polygons, add a
   height-detail mesh. Voxel size is THE quality/speed knob.
4. **Path = corridor, then string pulling.** A* over polygons gives a strip of polygons (the corridor); the funnel
   algorithm (`findStraightPath`) pulls it tight into a few corner waypoints. Do not walk polygon centres.
5. **Follow, don't replay.** An agent keeps a path corridor, steers to the next visible corner, optimizes ahead
   (raycast shortcuts), and re-plans when blocked or when the target moved enough. Long searches are time-sliced.
6. **Crowds steer locally.** Many agents = global path each + local avoidance per frame (separation, velocity sampling
   around neighbours). Mobs that bunch, push or jitter are missing this layer, not a better path.

## Decision: which tool

| Need | Use |
|---|---|
| A mob/NPC/pet walks to a point across buildings, around walls | `PathfindingService:CreatePath` + waypoint follower (roblox-mapping.md "Follower") |
| Chase a moving player at close range in open ground | direct `Humanoid:MoveTo` toward the target, re-path only when a ray to the target is blocked |
| Avoid water / mud / roads cost | `Costs` table by Material name or `PathfindingModifier.Label` |
| Jump gaps, ladders, ship gangplanks, teleports | `PathfindingLink` (Recast "off-mesh connection") -> waypoint `Action = Custom`, `Label` |
| Many mobs in one camp | path per mob, but steer with the crowd-lite step (separation + avoid) |
| Huge procedural voxel island, thousands of queries, server budget | our own grid A* over the VoxelTerrain heightfield (roblox-mapping.md "Grid A*") |
| Door / bridge opens or closes, obstacle moves | `path.Blocked` + recompute (Recast TileCache idea: rebuild only the touched area) |

## Hard rules (Roblox + this project)

- All AI movement is SERVER-side (server-authoritative game). Clients only draw (e.g. `Controllers/QuestPath`).
- `ComputeAsync` yields and can fail: always `pcall`, check `path.Status == Enum.PathStatus.Success`, and have a
  straight-line fallback (QuestPath already does this).
- Never compute a path every frame. Re-path on a timer (0.5-1.5 s), on `Blocked`, or when the goal moved more than
  ~1/4 of the remaining distance. Spread mobs across frames (time-slicing = Detour sliced find path).
- Agent params must match the real model: `AgentRadius` = half the body width rounded UP, `AgentHeight` = full height.
  Big voxel bosses (HRP 20 studs up) need their own params, and ranges are measured with `Reach.Gap` (CLAUDE.md).
- Step-up: players auto-hop ledges <= `GameConfig.Parkour.StepMax` (2.3). Mobs only climb what Humanoid does by itself;
  on the voxel islands (2-stud steps) set `AgentCanJump = true` and make the follower jump on `Action == Jump`.
- Water: ships and swimmers are not on the land navmesh. Cost water high (`Costs = { Water = math.huge }`) for land
  mobs, and keep mob "flee" logic (MobBrain awayStep) away from the sea.
- Keep every number in a config table (GameConfig) and bump `GameConfig.Version` with any change.

## Debug checklist (when a path is wrong)

1. Draw the waypoints (small neon parts, one per waypoint, colored by Action) before tuning anything.
2. `NoPath`: start or goal is not on walkable ground (inside a part, on a roof, in water, too close to a wall for the
   radius). Snap the goal down with a ray and toward open space, or allow a partial path.
3. Path squeezes through gaps the model cannot fit: radius too small (Recast: walkableRadius erosion).
4. Path refuses stairs / voxel steps: step too high for the agent; use `AgentCanJump` or ramps/links.
5. Mob gets stuck on a corner: follower moves to waypoints without checking progress. Add "no progress for 1 s ->
   skip waypoint / re-path / small jump".
6. Mobs stack and shove: add the separation step (detour-runtime.md "Crowd").
