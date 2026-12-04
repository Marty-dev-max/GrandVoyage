-- QuestPath (client, v0.24.12, owner): a glowing yellow trail on the ground from you to the current quest objective
-- (State.questTarget, set by UI/Quest), on top of the light column at the objective (Readability beacon).
--  * The route comes from PathfindingService (walks around houses, cliffs and water); if no path is found it falls back
--    to a straight line. Recomputed when the target changes or you have moved a few studs.
--  * Drawn as small flat voxel tiles every few studs, snapped to the ground, with a brightness wave running toward the
--    objective. Only the first ~260 studs are drawn; hidden while sailing / swimming / flying and near the objective.
--  * Settings: follows the "navGuide" toggle (Settings -> Navigation guide).
--  * 0.1.79 (owner): no trail on the ground any more: ONE glowing voxel arrow floats beside you and points along
--    the route (a point ~10 studs ahead on the path, so it bends round houses), bobbing forward like a nudge.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local State = require(script.Parent.Parent.State)
local Settings = require(script.Parent.Settings)

local QP = {}
local player = Players.LocalPlayer
local COLOR = Color3.fromRGB(255, 214, 64)
local SPACING = 3
local MAX_TILES = 88
local folder
local route = {} -- list of Vector3 (tile positions, from the player toward the target)
local lastFrom, lastTarget, busy

-- the arrow, top view, row 1 = the tip (model -Z = forward)
local SHAPE = { "...X...", "..XXX..", ".XXXXX.", "XXXXXXX", "..XXX..", "..XXX..", "..XXX.." }
local CELL = 0.32
local arrow
local function buildArrow()
	arrow = Instance.new("Model")
	arrow.Name = "QuestArrow"
	local core = Instance.new("Part")
	core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch, core.CastShadow = true, false, false, false, false
	core.Transparency = 1
	core.Size = Vector3.new(0.2, 0.2, 0.2)
	core.Parent = arrow
	arrow.PrimaryPart = core
	local rows = #SHAPE
	for r, line in ipairs(SHAPE) do
		for c = 1, #line do
			if string.sub(line, c, c) == "X" then
				local p = Instance.new("Part")
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
				p.Material = Enum.Material.Neon
				-- pixel shading: a pale tip, deeper gold toward the tail, a checker of lighter cubes
				p.Color = Color3.fromRGB(255, 246, 170):Lerp(COLOR:Lerp(Color3.fromRGB(240, 150, 20), 0.5), (r - 1) / (rows - 1))
				if (r + c) % 2 == 0 then
					p.Color = p.Color:Lerp(Color3.new(1, 1, 1), 0.1)
				end
				p.Size = Vector3.new(CELL, CELL * 0.8, CELL)
				p.CFrame = CFrame.new((c - (#line + 1) / 2) * CELL, 0, (r - (rows + 1) / 2) * CELL)
				p.Parent = arrow
			end
		end
	end
	local light = Instance.new("PointLight")
	light.Color = COLOR
	light.Brightness = 1.2
	light.Range = 7
	light.Parent = core
	arrow.Parent = folder
end

local function rayParams()
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { folder }
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(ex, pl.Character)
		end
	end
	for _, name in ipairs({ "VoxelFX", "HeritageAnim", "Mobs", "Monsters", "Ships" }) do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ex, f)
		end
	end
	p.FilterDescendantsInstances = ex
	p.IgnoreWater = false
	return p
end

-- points every SPACING studs along a polyline, snapped to the ground
local function resample(points)
	local out = {}
	local params = rayParams()
	local carry = 1.5 -- start a little ahead of the feet
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local seg = b - a
		local len = seg.Magnitude
		local d = carry
		while d < len and #out < MAX_TILES do
			local p = a + seg * (d / len)
			local hit = workspace:Raycast(p + Vector3.new(0, 4, 0), Vector3.new(0, -12, 0), params)
			if hit then
				table.insert(out, { pos = hit.Position + Vector3.new(0, 0.07, 0), up = hit.Normal })
			end
			d += SPACING
		end
		carry = d - len
		if #out >= MAX_TILES then
			break
		end
	end
	return out
end

local function compute(from, target)
	busy = true
	local points
	if (target - from).Magnitude < 520 then
		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 })
		local ok = pcall(function()
			path:ComputeAsync(from, target)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			points = {}
			for _, w in ipairs(path:GetWaypoints()) do
				table.insert(points, w.Position)
			end
		end
	end
	if not points then
		points = { from, target }
	end
	-- stop short of the objective (the beacon and the NPC are there)
	local total = 0
	for i = 1, #points - 1 do
		total += (points[i + 1] - points[i]).Magnitude
	end
	local keep = { points[1] }
	local walked = 0
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local len = (b - a).Magnitude
		if walked + len > total - 5 then
			local k = math.max(0, total - 5 - walked) / math.max(len, 0.01)
			table.insert(keep, a + (b - a) * k)
			break
		end
		table.insert(keep, b)
		walked += len
	end
	route = resample(keep)
	busy = false
end

function QP.Start()
	folder = Instance.new("Folder")
	folder.Name = "QuestPath"
	folder.Parent = workspace
	buildArrow()
	local hidden = CFrame.new(0, -500, 0)
	local acc = 0
	local seek = 0
	RunService.Heartbeat:Connect(function(dt)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		-- 0.1.80: Kill steps follow the nearest live monster of that kind (the island spawn offsets were off)
		if State.questMonster and root then
			seek -= dt
			if seek <= 0 then
				seek = 0.5
				local mobs = workspace:FindFirstChild("Monsters")
				local best, bestD
				for _, m in ipairs(mobs and mobs:GetChildren() or {}) do
					if m:GetAttribute("MonsterId") == State.questMonster and m.PrimaryPart then
						local h = m:FindFirstChildOfClass("Humanoid")
						local d = (m.PrimaryPart.Position - root.Position).Magnitude
						if (not h or h.Health > 0) and (not bestD or d < bestD) then
							best, bestD = m.PrimaryPart.Position, d
						end
					end
				end
				if best then
					State.questTarget = best
				end
			end
		end
		local target = State.questTarget
		local show = root and hum and target and Settings.Values.navGuide ~= false
			and hum.SeatPart == nil and not hum.PlatformStand
			and hum:GetState() ~= Enum.HumanoidStateType.Swimming
			and (target - root.Position).Magnitude > 14
		if not show then
			arrow:PivotTo(hidden)
			route = {}
			lastTarget = nil
			return
		end
		local feet = root.Position - Vector3.new(0, 2.6, 0)
		acc += dt
		local moved = not lastFrom or (feet - lastFrom).Magnitude > 6
		if not busy and ((target ~= lastTarget and (not lastTarget or (target - lastTarget).Magnitude > 12)) or (moved and acc > 0.6) or acc > 4) then
			acc = 0
			lastFrom, lastTarget = feet, target
			task.spawn(compute, feet, target)
		end
		-- aim at the first route point ~10 studs ahead (the route bends round houses), else straight at the target
		local aim = target
		for _, p in ipairs(route) do
			if Vector3.new(p.pos.X - feet.X, 0, p.pos.Z - feet.Z).Magnitude > 10 then
				aim = p.pos
				break
			end
		end
		local dir = Vector3.new(aim.X - feet.X, 0, aim.Z - feet.Z)
		if dir.Magnitude < 0.1 then
			return
		end
		dir = dir.Unit
		local t = os.clock()
		local nudge = (math.sin(t * 5) + 1) * 0.35
		local at = feet + dir * (3.6 + nudge) + Vector3.new(0, 1.1 + math.sin(t * 2.4) * 0.12, 0)
		arrow:PivotTo(CFrame.lookAt(at, at + dir))
	end)
end

return QP
