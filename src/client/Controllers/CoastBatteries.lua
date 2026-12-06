-- CoastBatteries (phase O8): the client side of the fort guns (Services/CoastBatteryService, Config/CoastBatteries).
--  * every gun (Model tagged CoastBattery) turns its Turret toward the ship in its `Target` ObjectValue, easing back to
--    its rest yaw (attr RestYaw) when nobody is watched; only guns near the camera turn
--  * BatteryShell FX (reliable): muzzle flash + smoke + a short recoil, then the shell flies a slow high arc (the landing
--    marker is the server's Telegraph circle); warning shots trail white smoke
--  * BatterySalute FX: the flag dips and rises again (friendly ship coming in)
-- Turrets are anchored server parts moved only here (the server never touches them after building).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local VFX = require(script.Parent.VFX)
local Audio = require(script.Parent.Audio)

local CB = {}

local guns = {} -- model -> { turret, pivot (CFrame at rest), yaw, recoil }
local TURN_RATE = 1.6 -- rad/s
local NEAR = 900 -- studs: guns farther than this from the camera do not animate

local function add(m)
	if not m:IsA("Model") or guns[m] then
		return
	end
	local t = m:FindFirstChild("Turret")
	if not t then
		return
	end
	local rest = m:GetAttribute("RestYaw") or 0
	guns[m] = { turret = t, pos = t:GetPivot().Position, rest = rest, yaw = rest, recoil = 0 }
end

local function wrap(a)
	return math.atan2(math.sin(a), math.cos(a))
end

local function step(dt)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for m, g in pairs(guns) do
		if not m.Parent or not g.turret.Parent then
			guns[m] = nil
		elseif (g.pos - camPos).Magnitude <= NEAR and not m:GetAttribute("Dead") then
			local want = g.rest
			local tv = m:FindFirstChild("Target")
			local tgt = tv and tv.Value
			if tgt and tgt.Parent and tgt:IsA("Model") then
				local p = tgt:GetPivot().Position
				local d = Vector3.new(p.X - g.pos.X, 0, p.Z - g.pos.Z)
				if d.Magnitude > 1 then
					want = math.atan2(-d.X, -d.Z)
				end
			end
			local diff = wrap(want - g.yaw)
			local turn = math.clamp(diff, -TURN_RATE * dt, TURN_RATE * dt)
			g.recoil = math.max(0, g.recoil - dt * 3)
			if math.abs(turn) > 1e-4 or g.recoil > 0 or g.dirty then
				g.yaw = wrap(g.yaw + turn)
				g.dirty = g.recoil > 0
				-- recoil: the turret kicks back along its barrels, then slides home
				local back = math.sin(math.min(1, g.recoil) * math.pi) * 0.8
				g.turret:PivotTo(CFrame.new(g.pos) * CFrame.Angles(0, g.yaw, 0) * CFrame.new(0, 0, back))
			end
		end
	end
end

local function onShell(d)
	if typeof(d.from) ~= "Vector3" or typeof(d.to) ~= "Vector3" then
		return
	end
	local t = math.clamp(tonumber(d.t) or 3, 0.3, 12)
	local m = d.gun
	if typeof(m) == "Instance" and guns[m] then
		guns[m].recoil = 1
		guns[m].dirty = true
	end
	VFX.Flash(d.from, Color3.fromRGB(255, 210, 120), 5)
	VFX.Smoke(d.from, Color3.fromRGB(225, 222, 215), 10, 6)
	Audio.Play("Cannon", { pos = d.from, pitch = d.kind == "Dome" and 0.85 or 0.75 })
	local dist = (Vector3.new(d.to.X, 0, d.to.Z) - Vector3.new(d.from.X, 0, d.from.Z)).Magnitude
	local arc = math.clamp(dist * 0.32, 25, 130)
	local trail = d.warn and Color3.fromRGB(240, 240, 240) or Color3.fromRGB(255, 150, 60)
	VFX.Projectile(d.from, d.to, Color3.fromRGB(30, 30, 34), 2.2, t, arc, trail)
end

local function onSalute(d)
	local m = d.gun
	if typeof(m) ~= "Instance" or not m.Parent then
		return
	end
	local parts = {}
	for _, c in ipairs(m:GetChildren()) do
		if c:IsA("BasePart") and (c.Name == "Flag" or c.Name == "FlagMark") then
			table.insert(parts, c)
		end
	end
	for _, p in ipairs(parts) do
		local home = p.CFrame
		local down = TweenService:Create(p, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = home * CFrame.new(0, -4, 0) })
		down:Play()
		down.Completed:Connect(function()
			task.wait(0.5)
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = home }):Play()
			end
		end)
	end
end

function CB.Start()
	for _, m in ipairs(CollectionService:GetTagged("CoastBattery")) do
		add(m)
	end
	CollectionService:GetInstanceAddedSignal("CoastBattery"):Connect(function(m)
		task.defer(add, m) -- the turret children replicate with the model
	end)
	CollectionService:GetInstanceRemovedSignal("CoastBattery"):Connect(function(m)
		guns[m] = nil
	end)
	Net.OnFX(function(kind, data)
		if type(data) ~= "table" then
			return
		end
		if kind == "BatteryShell" then
			local ok, err = pcall(onShell, data)
			if not ok then
				warn("[CoastBatteries]", err)
			end
		elseif kind == "BatterySalute" then
			pcall(onSalute, data)
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return CB
