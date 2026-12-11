-- MobNav (remake, .claude/skills/recast-navigation): how field monsters get from A to B without walking into walls.
-- Not a service: MonsterService.Init calls Nav.Init; MonsterService.step and MobBrain call Nav.Go every AI step (0.2 s)
-- instead of a bare Humanoid:MoveTo. Numbers: GameConfig.MobAI.Nav.
--
-- Detour ideas mapped onto Roblox:
--   * shortcut first (dtNavMeshQuery::raycast): a sphere cast at knee height toward the goal; clear = walk straight,
--     no path at all (most chases in open ground).
--   * blocked = PathfindingService path (Recast navmesh) for THIS mob's size (agent radius / height from its model,
--     one params set per size), computed off the AI loop with a cap on paths in flight (sliced find path budget).
--   * follow, don't replay (dtPathCorridor): advance waypoints as they are reached, jump on Jump waypoints, re-plan
--     when the goal moved more than a quarter of the way (or Repath s while chasing), and keep checking the shortcut
--     so a path is dropped as soon as the line is clear again.
--   * stuck check: no progress for StuckTime = jump + re-plan; again = side step; still stuck = "fail" (the caller
--     picks another goal, e.g. a new wander spot).
--   * crowd-lite (DetourCrowd separation): nearby mobs push each other's move target apart, so a pack surrounds a
--     player instead of stacking on one spot.
--   * 0.1.44 climb (owner): a chaser that faces a wall it cannot get round climbs it like a player (Parkour_Climb on
--     R15 monsters): root anchored and moved up the face, over the lip, then let go.
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Anim = require(ReplicatedStorage.Shared.Modules.Anim)

local Nav = {}
local C = GameConfig.MobAI.Nav
local mobs = {}
local inflight = 0
Nav.Debug = false

function Nav.Init(list)
	mobs = list
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- static scenery only (walls, houses, rocks, terrain blocks): monsters, players and ships never block the shortcut
local sceneParams = RaycastParams.new()
sceneParams.FilterType = Enum.RaycastFilterType.Include
local sceneAt = -1
local function scene()
	local now = os.clock()
	if now - sceneAt > 5 then
		sceneAt = now
		local list = {}
		for _, name in ipairs({ "World", "Handmade", "VoxelTerrainTest" }) do
			local f = workspace:FindFirstChild(name)
			if f then
				table.insert(list, f)
			end
		end
		sceneParams.FilterDescendantsInstances = list
	end
	return sceneParams
end

-- size of the mob, measured once (agent radius / height, feet below the root)
local function agentOf(mob)
	local st = mob.nav
	if st.radius then
		return st
	end
	local ok, cf, size = pcall(mob.model.GetBoundingBox, mob.model)
	if not ok then
		cf, size = mob.root.CFrame, Vector3.new(4, 5, 4)
	end
	st.radius = math.clamp(math.max(size.X, size.Z) / 2, 1, C.MaxRadius)
	st.height = math.clamp(size.Y, 3, C.MaxHeight)
	st.feet = mob.root.Position.Y - (cf.Position.Y - size.Y / 2)
	local key = string.format("%d_%d", math.ceil(st.radius), math.ceil(st.height))
	st.key = key
	return st
end

local paramsByKey = {}
local function paramsFor(st)
	local p = paramsByKey[st.key]
	if not p then
		p = {
			AgentRadius = math.ceil(st.radius),
			AgentHeight = math.ceil(st.height),
			AgentCanJump = true,
			AgentCanClimb = false,
			WaypointSpacing = C.Spacing,
			Costs = { Water = math.huge },
		}
		paramsByKey[st.key] = p
	end
	return p
end

local function setMode(mob, mode)
	local st = mob.nav
	if st.mode ~= mode then
		st.mode = mode
		mob.model:SetAttribute("Nav", mode) -- shows in Studio's Properties while testing
	end
end

local function drawPath(wps)
	local f = workspace:FindFirstChild("NavDebug")
	if not f then
		f = Instance.new("Folder")
		f.Name = "NavDebug"
		f.Parent = workspace
	end
	for _, w in ipairs(wps) do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size = Vector3.new(0.7, 0.7, 0.7)
		p.Material = Enum.Material.Neon
		p.Color = w.jump and Color3.fromRGB(255, 150, 40) or Color3.fromRGB(80, 220, 255)
		p.Position = w.pos
		p.Parent = f
		task.delay(C.DebugLife, function()
			p:Destroy()
		end)
	end
end

-- path request, off the AI loop; at most MaxInflight at a time (others keep walking straight and ask again later)
local function request(mob, goal, now)
	local st = mob.nav
	if st.pending or inflight >= C.MaxInflight or now < (st.noPathUntil or 0) then
		return
	end
	st.pending = true
	inflight += 1
	local from = mob.root.Position - Vector3.new(0, st.feet - 1, 0)
	task.spawn(function()
		local path = PathfindingService:CreatePath(paramsFor(st))
		local ok = pcall(path.ComputeAsync, path, from, goal)
		inflight -= 1
		st.pending = false
		if mob.dead or not mob.root then
			return
		end
		local status = ok and path.Status or Enum.PathStatus.NoPath
		if status ~= Enum.PathStatus.Success then
			st.wps = nil
			st.noPathUntil = os.clock() + C.NoPathWait
			st.noPath = (st.noPath or 0) + 1
			return
		end
		local wps = {}
		for _, w in ipairs(path:GetWaypoints()) do
			table.insert(wps, { pos = w.Position, jump = w.Action == Enum.PathWaypointAction.Jump })
		end
		st.wps, st.wi = wps, 2
		st.pathGoal, st.pathAt = goal, os.clock()
		st.noPath = 0
		if Nav.Debug then
			drawPath(wps)
		end
	end)
end

-- the straight line toward the goal (Detour raycast): a sphere at knee height, scenery only
local function clearLine(mob, goal)
	local st = mob.nav
	local pos = mob.root.Position
	local d = flat(goal - pos)
	local dist = d.Magnitude
	if dist < 0.5 then
		return true
	end
	local r = math.min(st.radius * 0.7, C.CastMax)
	local origin = Vector3.new(pos.X, pos.Y - st.feet + r + C.KneeLift, pos.Z)
	-- 0.1.370: Spherecast errors past 1024 studs (a mob chasing a far player); the near CastLen studs are what
	-- matter (a wall right ahead) - beyond that the path is planned again as it gets closer
	local hit = workspace:Spherecast(origin, r, d.Unit * math.clamp(dist - 1, 0, C.CastLen or 300), scene())
	return hit == nil
end

-- crowd-lite: push away from mobs closer than Sep x radius (nearest Neighbors), refreshed every 0.4 s
local function separation(mob, now)
	local st = mob.nav
	if now - (st.sepAt or 0) < 0.4 then
		return st.push or Vector3.zero
	end
	st.sepAt = now
	local pos = mob.root.Position
	local min = st.radius * C.Sep
	local push, n = Vector3.zero, 0
	for _, o in pairs(mobs) do
		if o ~= mob and not o.dead and o.root and n < C.Neighbors then
			local d = flat(pos - o.root.Position)
			local m = d.Magnitude
			local reach = math.max(min, (o.nav and o.nav.radius or 2) * C.Sep)
			if m < reach then
				n += 1
				push += (m > 0.05 and d.Unit or Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit) * ((reach - m) / reach)
			end
		end
	end
	if push.Magnitude > 1 then
		push = push.Unit
	end
	st.push = push
	return push
end

local function moveTo(mob, at, now)
	local st = mob.nav
	if not st.issued or (st.issued - at).Magnitude > 0.5 or now - st.issuedAt > 2 then
		st.issued, st.issuedAt = at, now
		mob.hum:MoveTo(at)
	end
end

-- 0.1.44: climb the wall between the mob and `goal` if there is one with a reachable top. true = climbing now.
local function tryClimb(mob, goal, now)
	local st = mob.nav
	local def = mob.def or {}
	if not C.Climb or st.climbing or now < (st.climbNext or 0) or def.isBoss or def.noClimb or st.radius > C.ClimbMaxRadius then
		return false
	end
	st.climbNext = now + C.ClimbEvery
	local root = mob.root
	local pos = root.Position
	local dir = flat(goal - pos)
	if dir.Magnitude < 0.5 then
		return false
	end
	dir = dir.Unit
	local feetY = pos.Y - st.feet
	local hit = workspace:Raycast(Vector3.new(pos.X, feetY + 1.2, pos.Z), dir * (st.radius + 3), scene())
	if not hit or math.abs(hit.Normal.Y) > 0.35 then
		return false
	end
	local n = flat(hit.Normal)
	if n.Magnitude < 0.1 then
		return false
	end
	n = n.Unit
	local over = hit.Position - n * (st.radius + 1.2)
	local top = workspace:Raycast(Vector3.new(over.X, feetY + C.ClimbMax + 2, over.Z), Vector3.new(0, -(C.ClimbMax + 2), 0), scene())
	if not top or top.Normal.Y < 0.6 or top.Material == Enum.Material.Water then
		return false
	end
	local rise = top.Position.Y - feetY
	if rise < C.StepUp or rise > C.ClimbMax then
		return false
	end
	if workspace:Raycast(top.Position + Vector3.new(0, 0.3, 0), Vector3.new(0, st.height, 0), scene()) then
		return false -- no room to stand up there
	end
	st.climbing = true
	st.wps, st.issued = nil, nil
	setMode(mob, "climb")
	local rot = CFrame.lookAt(Vector3.zero, -n).Rotation
	local face = hit.Position + n * math.max(0.8, st.radius * 0.7)
	local p0 = Vector3.new(face.X, pos.Y, face.Z)
	local p1 = Vector3.new(face.X, top.Position.Y + st.feet + 0.4, face.Z)
	local p2 = Vector3.new(over.X, top.Position.Y + st.feet + 0.1, over.Z)
	local track = mob.model:GetAttribute("R15Mob") and Anim.Play(mob.hum, "Parkour_Climb", { fade = 0.1 }) or nil
	root.Anchored = true
	task.spawn(function()
		local function go(to, t)
			local from = root.Position
			local t0 = os.clock()
			while true do
				if mob.dead or not root.Parent then
					return false
				end
				local k = math.min(1, (os.clock() - t0) / math.max(t, 0.05))
				root.CFrame = CFrame.new(from:Lerp(to, k)) * rot
				if k >= 1 then
					return true
				end
				RunService.Heartbeat:Wait()
			end
		end
		local _ = go(p0, 0.12) and go(p1, (p1.Y - p0.Y) / C.ClimbSpeed) and go(p2, 0.28)
		if track then
			track:Stop(0.15)
		end
		if not mob.dead and root.Parent then
			root.Anchored = false
		end
		st.climbing = false
		st.progPos = nil
		st.noPath = 0
	end)
	return true
end

-- stand still (attack range, guard, stun): drops the path so the next Go starts fresh
function Nav.Halt(mob)
	local st = mob.nav
	if st then
		st.wps, st.issued, st.sideUntil = nil, nil, nil
		st.lastGo = 0
	end
	if mob.hum and mob.root then
		mob.hum:MoveTo(mob.root.Position)
	end
end

-- walk toward `goal`; call every AI step while it should keep going. chase = the goal moves (a player): re-plan
-- on a timer too. Returns "arrived" | "moving" | "fail" (stuck for good or no path: pick another goal).
function Nav.Go(mob, goal: Vector3, now: number, chase: boolean?)
	if not mob.hum or not mob.root then
		return "fail"
	end
	mob.nav = mob.nav or {}
	local st = agentOf(mob)
	if st.climbing then
		return "moving"
	end
	local pos = mob.root.Position
	local left = flat(goal - pos).Magnitude
	if left <= C.Arrive + (chase and 0 or st.radius * 0.5) then
		if not chase then
			Nav.Halt(mob)
		end
		return "arrived"
	end

	-- progress / stuck (a pause in driving, e.g. knockback or a guard, restarts the clock)
	if now - (st.lastGo or 0) > 0.6 or not st.progPos then
		st.progPos, st.progT, st.stuckN = pos, now, 0
	end
	st.lastGo = now
	if flat(pos - st.progPos).Magnitude >= C.StuckDist then
		st.progPos, st.progT = pos, now
		if now - (st.freeAt or 0) > 2 then
			st.stuckN = 0 -- walking freely again for a while
		end
	elseif now - st.progT > C.StuckTime then
		st.progPos, st.progT = pos, now
		st.stuckN = (st.stuckN or 0) + 1
		st.freeAt = now
		mob.hum.Jump = true
		st.wps = nil -- re-plan from here
		if chase and tryClimb(mob, goal, now) then
			return "moving"
		end
		if st.stuckN >= C.FailAfter or (st.noPath or 0) >= 2 then
			st.stuckN = 0
			setMode(mob, "stuck")
			Nav.Halt(mob)
			return "fail"
		end
		if st.stuckN >= 2 then
			local side = flat(goal - pos)
			side = side.Magnitude > 0.1 and side.Unit:Cross(Vector3.yAxis) or Vector3.xAxis
			local sign = (st.stuckN % 2 == 0) and 1 or -1
			st.sidePos = pos + side * sign * C.SideStep
			st.sideUntil = now + 0.8
		end
	end
	if st.sideUntil and now < st.sideUntil then
		setMode(mob, "side")
		moveTo(mob, st.sidePos, now)
		return "moving"
	end

	local push = separation(mob, now) * (st.radius * C.SepWeight)

	-- shortcut: straight line clear -> walk straight, forget the path
	if now - (st.lineAt or 0) >= C.DirectEvery or st.lineGoal == nil or (st.lineGoal - goal).Magnitude > 3 then
		st.lineAt, st.lineGoal = now, goal
		st.lineClear = clearLine(mob, goal)
	end
	-- 0.1.44: the target is up on a wall / roof / ledge the path cannot reach (or no path at all): climb to it
	if chase and not st.lineClear and ((goal.Y - (pos.Y - st.feet)) >= C.StepUp or (st.noPath or 0) > 0) and tryClimb(mob, goal, now) then
		return "moving"
	end
	if st.lineClear and (goal.Y - (pos.Y - st.feet)) < C.StepUp then
		st.wps = nil
		setMode(mob, "direct")
		moveTo(mob, left > st.radius * 3 and goal + push or goal, now)
		return "moving"
	end

	-- path: (re)plan when there is none, the goal moved a quarter of the way, or (chasing) Repath s went by
	local wps = st.wps
	if wps and st.pathGoal then
		local moved = (st.pathGoal - goal).Magnitude
		if moved > math.max(4, left * C.RepathMove) or (chase and now - st.pathAt > C.Repath) then
			request(mob, goal, now)
		end
	elseif not st.pending then
		request(mob, goal, now)
	end
	wps = st.wps
	if not wps then
		-- waiting for a path (or none found): keep heading for the goal, the stuck check takes over at a wall
		setMode(mob, st.noPathUntil and now < st.noPathUntil and "nopath" or "wait")
		moveTo(mob, goal, now)
		return "moving"
	end
	setMode(mob, "path")
	-- advance waypoints we already reached (flat distance; a jump waypoint also needs the height)
	local i = st.wi or 2
	while i <= #wps do
		local w = wps[i]
		local d = flat(w.pos - pos).Magnitude
		if d > C.Reached or (w.jump and pos.Y - st.feet < w.pos.Y - 1) then
			break
		end
		i += 1
	end
	st.wi = i
	if i > #wps then
		st.wps = nil
		moveTo(mob, goal, now)
		return "moving"
	end
	local w = wps[i]
	if w.jump and flat(w.pos - pos).Magnitude < C.Reached * 1.6 then
		mob.hum.Jump = true
	end
	moveTo(mob, w.jump and w.pos or w.pos + push * 0.5, now)
	return "moving"
end

-- a spot to wander to: flat ground that is not water and not more than WanderClimb above the mob (roofs, rock tops)
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
function Nav.GroundPoint(center: Vector3, radius: number, refY: number)
	groundParams.FilterDescendantsInstances = scene().FilterDescendantsInstances
	for _ = 1, 5 do
		local a = math.random() * math.pi * 2
		local r = math.sqrt(math.random()) * radius
		local x, z = center.X + math.cos(a) * r, center.Z + math.sin(a) * r
		local hit = workspace:Raycast(Vector3.new(x, refY + C.WanderUp, z), Vector3.new(0, -C.WanderUp - 30, 0), groundParams)
		if hit and hit.Material ~= Enum.Material.Water and hit.Position.Y < refY + C.WanderClimb and hit.Normal.Y > 0.7 then
			return hit.Position
		end
	end
	return nil
end

function Nav.SetDebug(on)
	Nav.Debug = on
	if not on then
		local f = workspace:FindFirstChild("NavDebug")
		if f then
			f:Destroy()
		end
	end
end

return Nav
