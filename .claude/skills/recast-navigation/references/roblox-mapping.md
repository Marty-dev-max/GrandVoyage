# Recast/Detour ideas in Roblox (Luau)

## Mapping table

| Recast / Detour | Roblox | Notes |
|---|---|---|
| agent radius / height / climb | `CreatePath({ AgentRadius, AgentHeight, AgentCanJump, AgentCanClimb, WaypointSpacing, Costs, SupportPartialPath })` | one params table per agent TYPE, cache it |
| `findPath` + `findStraightPath` | `path:ComputeAsync(from, to)` + `path:GetWaypoints()` | yields; wrap in pcall |
| partial path | `SupportPartialPath = true` -> `Enum.PathStatus.ClosestNoPath` | walk to the closest point, then re-plan |
| off-mesh connection | `PathfindingLink` (Attachment0/1, `Label`, `IsBidirectional`) -> waypoint `Action = Custom` | follower plays the move for that Label |
| area cost / flags | `Costs = { Water = 20, Mud = 5, DangerZone = math.huge }` keyed by Material name or `PathfindingModifier.Label`; `PassThrough = true` for doors | |
| corridor invalid | `path.Blocked:Connect(function(blockedIdx) ... end)` | re-plan if blockedIdx >= current waypoint |
| `raycast` shortcut | `workspace:Raycast` / `Blockcast` at knee height from root to target | if clear, `MoveTo` the target directly |
| `moveAlongSurface` | `Humanoid:MoveTo` (built-in controller) | `MoveToFinished` fires after 8 s anyway: re-issue for long legs |
| crowd separation | your own step (below) | Humanoids have no avoidance |

## Follower (server, one coroutine per mob, with re-plan + stuck checks)

```lua
local PathfindingService = game:GetService("PathfindingService")
local AGENTS = {} -- cache per type
local function pathFor(kind, p)
	AGENTS[kind] = AGENTS[kind] or PathfindingService:CreatePath(p)
	return AGENTS[kind] -- a Path object can be reused for new ComputeAsync calls
end

-- returns waypoints or nil; never errors
local function plan(path, from, to)
	local ok = pcall(path.ComputeAsync, path, from, to)
	if not ok then return nil end
	local s = path.Status
	if s == Enum.PathStatus.Success or s == Enum.PathStatus.ClosestNoPath then
		return path:GetWaypoints()
	end
	return nil
end

-- step through waypoints; caller re-plans when this returns false
local function follow(hum, root, wps, isCurrent)
	for i = 2, #wps do
		if not isCurrent() then return false end
		local w = wps[i]
		if w.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
		if w.Action == Enum.PathWaypointAction.Custom then --[[ play the link move for w.Label ]] end
		hum:MoveTo(w.Position)
		local t0, last = os.clock(), root.Position
		local function flatGap() local d = root.Position - w.Position; return Vector3.new(d.X, 0, d.Z).Magnitude end
		while flatGap() > 2 do
			task.wait(0.1)
			if os.clock() - t0 > 1 then -- no progress for 1 s = stuck
				if (root.Position - last).Magnitude < 1 then hum.Jump = true; return false end
				t0, last = os.clock(), root.Position
			end
			if not isCurrent() then return false end
		end
	end
	return true
end
```

Re-plan policy (Detour `targetReplanTime` idea): re-plan when the goal moved > max(4, 0.25 x remaining distance),
after `Blocked`, after a stuck return, or every 1.5 s while chasing. Before planning, try the cheap shortcut: a
`Blockcast` from root to target at knee height; clear = plain `MoveTo(target)`, no path at all.

## Crowd-lite step (separation + soft avoidance), 5-10 Hz for awake mobs

```lua
-- desired: Vector3 (flat) toward the next waypoint; others: nearby mob roots (already filtered by range)
local function steer(rootPos, desired, others, radius)
	local push = Vector3.zero
	for _, o in others do
		local d = (rootPos - o) * Vector3.new(1, 0, 1)
		local m = d.Magnitude
		local min = radius * 2.2
		if m > 0.01 and m < min then
			push += d.Unit * ((min - m) / min) -- stronger when closer
		end
	end
	local v = desired + push * 1.5 -- separationWeight
	return if v.Magnitude > 0.01 then v.Unit else desired
end
-- hum:MoveTo(rootPos + steer(...) * 6) instead of the raw waypoint while neighbours are close
```

Cap neighbours (nearest 6), skip sleeping mobs, and spread mobs over frames (index % frames).

## Grid A* over a heightfield (our VoxelTerrain islands, no PathfindingService)

The VoxelTerrain map already is a 1-span heightfield: `map.H` (height in steps), `map.N`, `map.cell`, `map.step`,
`map.WATER`. Recast's filters become simple rules per cell edge:

- walkable cell: not water, not `KIND == Water`, slope ok (no neighbour drop > climb on every side = not a spike).
- edge a -> b allowed if `|H[b] - H[a]| * step <= climb` (climb = Humanoid step or 2.3 with jump), and for diagonals
  both orthogonal cells are allowed too (no corner cutting).
- erosion (walkableRadius): precompute distance to the nearest unwalkable cell (two-pass chamfer); forbid cells with
  distance < radius / cell. Different mob sizes reuse the same distance field with different thresholds.
- cost = length x areaCost(KIND) + up-step penalty; heuristic = octile distance.
- string pulling: walk the cell path and drop every corner that has a clear line (Bresenham over cells checking the
  same edge rule) to the last kept point = straight path, few waypoints.
- slicing: run A* with an iteration budget per Heartbeat (e.g. 300 node expansions total, shared round-robin) =
  `updateSlicedFindPath`. Keep a per-mob coroutine or state table.
- chunks (tiles): if the map changes (building placed), rebuild only the touched cells' walkable flags and the
  distance field around them.

Store per-island grids on the server only; never send them to clients.

## Debug drawing

```lua
local function drawPath(wps, color)
	local f = Instance.new("Folder"); f.Name = "PathDebug"; f.Parent = workspace
	for _, w in wps do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Size = Vector3.new(0.6, 0.6, 0.6); p.Material = Enum.Material.Neon
		p.Color = w.Action == Enum.PathWaypointAction.Jump and Color3.new(1, 0.6, 0) or color
		p.Position = w.Position; p.Parent = f
	end
	task.delay(5, function() f:Destroy() end)
end
```

In Studio, Settings -> Studio -> Visualization "Show Navigation Mesh" shows Roblox's own navmesh (check whether the
voxel steps and docks are connected before blaming the follower).

## Where this project moves things today

- `src/client/Controllers/QuestPath.lua`: client-only PathfindingService path for the yellow quest trail (straight-line
  fallback).
- `src/server/Services/MonsterService.lua` + `MobBrain.lua`: mobs move with direct `Humanoid:MoveTo` (chase, back off,
  flee via awayStep). No navmesh paths yet: the follower + crowd-lite above are the upgrade path when mobs get stuck on
  walls, houses or voxel cliffs.
