-- Shots (0.1.133, plain module): the server side of every projectile (players' basic-attack shots in CombatService,
-- monsters' ranged attacks in MonsterService.Swing). The shot flies the Ballistics path from the shooter's shoulder
-- toward the aim point and stops on the FIRST thing in the way: a body (monster / player / NPC ship) or a wall of the
-- scenery (World, Handmade, the voxel test island, ships, Terrain). No damage ever lands behind a wall.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Ballistics = require(ReplicatedStorage.Shared.Modules.Ballistics)
local Reach = require(ReplicatedStorage.Shared.Modules.Reach)
local Proj = require(ReplicatedStorage.Shared.Config.Projectiles)

local S = {}

local sceneAt, sceneList = -1, {}
local function scene()
	local now = os.clock()
	if now - sceneAt > 5 then
		sceneAt = now
		sceneList = { workspace.Terrain }
		for _, name in ipairs({ "World", "Handmade", "VoxelTerrainTest", "Ships" }) do
			local f = workspace:FindFirstChild(name)
			if f then
				table.insert(sceneList, f)
			end
		end
	end
	return sceneList
end

-- a client's aim point, if it is a real point (finite); a far one is pulled in along the same line
function S.Aim(origin: Vector3, v)
	if typeof(v) ~= "Vector3" then
		return nil
	end
	local d = v - origin
	local m = d.Magnitude
	if m ~= m or m == math.huge or m < 0.5 then
		return nil -- NaN / inf / on top of the shooter
	end
	if m > Proj.MaxAim then
		return origin + d.Unit * Proj.MaxAim
	end
	return v
end

-- aim at a body (Auto Battle / a locked target without a pointer): the middle of its box
function S.BodyAim(model)
	local ok, cf = pcall(model.GetBoundingBox, model)
	if ok then
		return cf.Position
	end
	return model:GetPivot().Position
end

function S.Origin(rootPos: Vector3)
	return rootPos + Vector3.new(0, Proj.MuzzleUp, 0)
end

local function solid(inst, skip)
	if inst == workspace.Terrain then
		return true
	end
	if not inst:IsA("BasePart") or not inst.CanCollide or inst.Transparency >= 0.9 then
		return false -- invisible spawn pads, decorations you walk through
	end
	return not (skip and inst:IsDescendantOf(skip))
end

-- the ship model the shooter stands on (its rails and masts never block its own crew's shots)
local function shipUnder(origin)
	local ships = workspace:FindFirstChild("Ships")
	if not ships then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { ships }
	local hit = workspace:Raycast(origin, Vector3.new(0, -14, 0), params)
	local m = hit and hit.Instance
	while m and m.Parent ~= ships do
		m = m.Parent
	end
	return m
end

-- fire one shot. cfg = a Config/Projectiles profile.
-- opts.bodies = { { model = Model, ... } } (what it may hit; the table comes back as result.body)
-- opts.skip = a model the shot passes through (the shooter's own ship / the monster's own body)
-- returns { kind = "body" | "wall" | "none", pos, t, body?, normal?, inst?, from, vel, g }
function S.Fire(origin: Vector3, aim: Vector3, cfg, opts)
	opts = opts or {}
	local vel = Ballistics.Solve(origin, aim, cfg)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = scene()
	params.IgnoreWater = true
	local skip = opts.skip or shipUnder(origin)
	local function cast(a, b)
		for _ = 1, 4 do
			local dir = b - a
			if dir.Magnitude < 0.05 then
				return nil
			end
			local hit = workspace:Raycast(a, dir, params)
			if not hit then
				return nil
			end
			if solid(hit.Instance, skip) then
				return hit.Position, hit.Normal, hit.Instance
			end
			a = hit.Position + dir.Unit * 0.05 -- pass through it and look again (a ray starting inside a part ignores it)
		end
		return nil
	end
	local bodies = {}
	for _, b in ipairs(opts.bodies or {}) do
		local model = b.model
		if model and model.Parent then
			local ok, cf, size = pcall(model.GetBoundingBox, model)
			if ok then
				b.c = cf.Position
				b.r = model:GetAttribute("BodyPts") and 1e4 or size.Magnitude / 2 -- a serpent's body trails far from its head
				table.insert(bodies, b)
			end
		end
	end
	local res = Ballistics.Trace(origin, vel, cfg, {
		raycast = cast,
		bodies = bodies,
		gap = function(q, b)
			return Reach.Gap(q, b.model)
		end,
		maxTime = opts.maxTime,
	})
	res.from, res.vel, res.g = origin, vel, cfg.gravity or 0
	return res
end

return S
