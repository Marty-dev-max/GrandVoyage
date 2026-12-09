-- TownGates (R6 L5, 0.1.298-remake): the client side of Services/TownGateService (Config/LivingWorld Gates).
-- Every gate (Model tagged TownGate, leaves LeafL / LeafR with PrimaryPart "Hinge" in the shut pose) is swung HERE,
-- for this player only:
--   * barred (player attr Gate_<id> = wanted / hostile / night): shut and solid for you, unless you are inside the
--     walls (then it opens as you walk up, so you can always leave)
--   * allowed by night (gate attr Night): shut, the guard opens it when you are within Gate.Near
--   * allowed by day: open
-- The leaves collide only on this client and only while (nearly) shut; the server keeps them non-collidable and
-- pushes back a barred player who gets through anyway.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local LW = require(ReplicatedStorage.Shared.Config.LivingWorld)
local Audio = require(script.Parent.Audio)

local TownGates = {}

local player = Players.LocalPlayer
local G = LW.Gate
local OPEN_ANGLE = math.rad(95)
local NEAR_CAM = 400 -- gates farther than this from the camera are left as they are
local gates = {} -- model -> { id, leaves = { { model, closed, sign } }, k (0 shut .. 1 open), solid }

local function setup(m)
	if gates[m] or not m:IsA("Model") then
		return
	end
	local out, center = m:GetAttribute("Out"), m:GetAttribute("Center")
	if typeof(out) ~= "Vector3" or typeof(center) ~= "Vector3" then
		return
	end
	local leaves = {}
	for _, name in ipairs({ "LeafL", "LeafR" }) do
		local lm = m:FindFirstChild(name)
		if not (lm and lm.PrimaryPart) then
			return -- not streamed in yet: try again next frame
		end
		local closed = lm:GetPivot()
		-- swing inward: pick the turn that moves the leaf's middle to the inside of the wall
		local box, size = lm:GetBoundingBox()
		local mid = closed:PointToObjectSpace(box.Position)
		local sign = 1
		local test = (closed * CFrame.Angles(0, OPEN_ANGLE, 0)):PointToWorldSpace(mid)
		if (test - center):Dot(out) > 0 then
			sign = -1
		end
		local parts = {}
		for _, d in ipairs(lm:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "Hinge" then
				table.insert(parts, d)
			end
		end
		table.insert(leaves, { model = lm, closed = closed, sign = sign, parts = parts, size = size })
	end
	gates[m] = { id = m:GetAttribute("GateId"), out = out, center = center, width = m:GetAttribute("Width") or 20, leaves = leaves, k = 0, solid = nil } -- built shut
end

local function pending()
	for _, m in ipairs(CollectionService:GetTagged("TownGate")) do
		if not gates[m] then
			setup(m)
		end
	end
end

local function wantOpen(g, m, root)
	local why = player:GetAttribute("Gate_" .. tostring(g.id))
	local night = m:GetAttribute("Night") == true
	if not root then
		return not (why or night)
	end
	local d = root.Position - g.center
	local lz = d:Dot(g.out)
	local lx = math.abs(d:Dot(Vector3.new(g.out.Z, 0, -g.out.X)))
	local close = lx <= g.width / 2 + 14 and math.abs(lz) <= G.Near and math.abs(d.Y) <= 30
	if why then
		return lz < 0 and close -- inside the walls: let them out
	end
	if night then
		return close
	end
	return true
end

local function step(dt)
	pending()
	local cam = workspace.CurrentCamera
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	for m, g in pairs(gates) do
		if not m.Parent then
			gates[m] = nil
		elseif cam and (cam.CFrame.Position - g.center).Magnitude <= NEAR_CAM then
			local target = wantOpen(g, m, root) and 1 or 0
			if g.k ~= target then
				local was = g.k
				local rate = dt / math.max(0.1, G.Swing)
				g.k = target > g.k and math.min(target, g.k + rate) or math.max(target, g.k - rate)
				if (was == 0 or was == 1) and root and (root.Position - g.center).Magnitude < 80 then
					pcall(Audio.Play, "ShipCreak", { pos = g.center })
				end
				local e = g.k * g.k * (3 - 2 * g.k) -- smoothstep
				for _, lf in ipairs(g.leaves) do
					if lf.model.Parent then
						lf.model:PivotTo(lf.closed * CFrame.Angles(0, lf.sign * OPEN_ANGLE * e, 0))
					end
				end
			end
			local solid = g.k < 0.35
			if g.solid ~= solid then
				g.solid = solid
				for _, lf in ipairs(g.leaves) do
					for _, p in ipairs(lf.parts) do
						p.CanCollide = solid
					end
				end
			end
		end
	end
end

function TownGates.Start()
	CollectionService:GetInstanceAddedSignal("TownGate"):Connect(function(m)
		task.defer(setup, m)
	end)
	CollectionService:GetInstanceRemovedSignal("TownGate"):Connect(function(m)
		gates[m] = nil
	end)
	RunService.Heartbeat:Connect(function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[TownGates]", err)
		end
	end)
end

return TownGates
