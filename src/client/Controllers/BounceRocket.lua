-- BounceRocket (client, 0.1.212-remake, owner): the Bounce Bounce no Mi body launch. With the Fruit slot in your hands
-- (hotbar), hold the left OR right mouse button = wind up: you sink into a low crouch, arms swept back, the rubber
-- body stretching (creak rising). Let go = you rocket forward (where the camera looks) in a long low flight, flat
-- out like a dart, arms trailing, wind lines streaming round the body, then land with a thud. A longer wind-up flies
-- farther and faster (Fruits.BounceRocket). A quick tap of the left button is still a normal punch.
-- The server ("BounceRocket" in FruitService... CombatService) checks the fruit + cooldown and shows the wind lines to
-- everyone else (FX "BounceRocket"); this client owns its character's physics and moves itself (like Dash / Slingshot).
-- Slingshot Launch (RMB aim + LMB grab, or U) is untouched while anything else is held.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Anim = require(Shared.Modules.Anim)
local Fruits = require(Shared.Config.Fruits)
local Audio = require(script.Parent.Audio)

local Rocket = {}
local player = Players.LocalPlayer
local CFG = Fruits.BounceRocket
local st = { phase = nil, t0 = 0, button = nil, snd = nil, full = false }
local lastGo = -math.huge

local function char()
	return player.Character
end
local function hum()
	local c = char()
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function root()
	local c = char()
	return c and c:FindFirstChild("HumanoidRootPart")
end

-- the Bounce fruit is the thing in your hands, and you can move freely
function Rocket.Ready()
	local h, r, c = hum(), root(), char()
	if not h or not r or h.Health <= 0 or player:GetAttribute("Fruit") ~= "Bounce" then
		return false
	end
	if require(script.Parent.Combat).Held() ~= "Fruit" then
		return false
	end
	if c:GetAttribute("Downed") or h.SeatPart or player:GetAttribute("Vending") then
		return false
	end
	local okF, flying = pcall(function()
		return require(script.Parent.Flight).IsFlying()
	end)
	local okS, swimming = pcall(function()
		return require(script.Parent.Swim).IsSwimming()
	end)
	return not (okF and flying) and not (okS and swimming)
end

function Rocket.Busy()
	return st.phase ~= nil
end

function Rocket.Charge()
	if st.phase ~= "wind" then
		return 0
	end
	return math.clamp((os.clock() - st.t0) / CFG.WindTime, 0, 1)
end

local function stopSound()
	if st.snd then
		st.snd:Stop()
		st.snd:Destroy()
		st.snd = nil
	end
end

local function cancel()
	stopSound()
	local h = hum()
	if h then
		Anim.Stop(h, "Bounce_RocketWind", 0.12)
		h.AutoRotate = true
	end
	st.phase, st.button = nil, nil
end

-- hold a mouse button: start winding up (false = not now, the click goes on to its usual use)
function Rocket.Begin(button)
	if st.phase or not Rocket.Ready() then
		return false
	end
	if os.clock() - lastGo < CFG.Cooldown then
		return false -- the rubber is still recovering: the click does its usual thing
	end
	st.phase, st.t0, st.button, st.full = "wind", os.clock(), button, false
	st.snd = Audio.Play("RubberStretch", { pitch = 0.8 })
	local h = hum()
	if h then
		Anim.Play(h, "Bounce_RocketWind", { fade = 0.1 })
	end
	return true
end

-- wind lines: thin white trails on a ring of attachments round the body (also drawn on other players' rockets)
function Rocket.WindLines(c, seconds)
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if not r then
		return
	end
	local made = {}
	for i = 1, CFG.Lines do
		local a = i / CFG.Lines * math.pi * 2
		local rad = 1.6 + (i % 2) * 0.9
		local off = Vector3.new(math.cos(a) * rad, math.sin(a) * rad * 0.8, 0)
		local a0 = Instance.new("Attachment")
		a0.Name = "GVRocketLine"
		a0.Position = off
		a0.Parent = r
		local a1 = Instance.new("Attachment")
		a1.Name = "GVRocketLine"
		a1.Position = off + off.Unit * 0.12
		a1.Parent = r
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(255, 205, 235))
		tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(1, 1) })
		tr.WidthScale = NumberSequence.new(1, 0.1)
		tr.Lifetime = 0.12 + (i % 3) * 0.05
		tr.MinLength = 0.05
		tr.FaceCamera = true
		tr.LightEmission = 0.6
		tr.LightInfluence = 0.2
		tr.Parent = r
		table.insert(made, a0)
		table.insert(made, a1)
		table.insert(made, tr)
	end
	task.delay(seconds, function()
		-- trails stop emitting, then fade out over their own lifetime (no popping off)
		for _, x in ipairs(made) do
			if x:IsA("Trail") then
				x.Enabled = false
			end
		end
		task.wait(0.4)
		for _, x in ipairs(made) do
			x:Destroy()
		end
	end)
end

-- let go: the flight
local function launch()
	local h, r, c = hum(), root(), char()
	if st.phase ~= "wind" or not h or not r then
		return cancel()
	end
	local k = Rocket.Charge()
	if k * CFG.WindTime < CFG.MinHold then
		-- a tap, not a wind-up: no rocket (a left tap still punches: the caller decides)
		cancel()
		return false
	end
	stopSound()
	st.phase = "fly"
	lastGo = os.clock()
	local cam = workspace.CurrentCamera
	local look = cam and cam.CFrame.LookVector or r.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z).Unit
	local dist = CFG.MinDist + (CFG.MaxDist - CFG.MinDist) * k
	local speed = CFG.MinSpeed + (CFG.MaxSpeed - CFG.MinSpeed) * k
	local T = dist / speed
	local lift = CFG.Lift * (0.6 + 0.4 * k) -- a long LOW arc: peak height in studs
	task.spawn(Net.Request, "BounceRocket", { dir = flat, charge = k })
	h.AutoRotate = false
	r.CFrame = CFrame.lookAt(r.Position, r.Position + flat)
	Anim.Stop(h, "Bounce_RocketWind", 0.04)
	Anim.Play(h, "Bounce_RocketFly", { fade = 0.06 })
	Audio.Play("RocketWhoosh", { volume = 0.7 + 0.3 * k, pitch = 0.95 + 0.15 * k })
	pcall(function()
		local V = require(script.Parent.VFX)
		V.Ring(r.Position - Vector3.new(0, 2.6, 0), 5 + 5 * k, Color3.new(1, 1, 1), 0.35)
		V.Afterimages(c, T * 0.6, 0.05)
	end)
	Rocket.WindLines(c, T)
	local att = Instance.new("Attachment")
	att.Name = "GVRocketAtt"
	att.Parent = r
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = math.huge
	lv.Parent = r
	h:ChangeState(Enum.HumanoidStateType.Freefall)
	local wall = RaycastParams.new()
	wall.FilterType = Enum.RaycastFilterType.Exclude
	wall.FilterDescendantsInstances = { c, workspace:FindFirstChild("ClientFX"), workspace:FindFirstChild("FruitFX") }
	wall.RespectCanCollide = true
	local t0 = os.clock()
	local conn
	local function done(hitWall)
		conn:Disconnect()
		lv:Destroy()
		att:Destroy()
		if r.Parent then
			-- keep some momentum: you skid on after the landing instead of stopping dead
			r.AssemblyLinearVelocity = hitWall and Vector3.new(0, -4, 0) or flat * speed * 0.35 + Vector3.new(0, -8, 0)
		end
		Anim.Stop(h, "Bounce_RocketFly", 0.18)
		h.AutoRotate = true
		st.phase, st.button = nil, nil
		-- the landing: a thud and a puff of dust where you come down
		task.delay(0.05, function()
			local ray = workspace:Raycast(r.Position, Vector3.new(0, -8, 0), wall)
			local at = ray and ray.Position or r.Position - Vector3.new(0, 3, 0)
			Audio.Play("RocketLand", { pos = at, volume = 0.6 + 0.3 * k })
			pcall(function()
				local V = require(script.Parent.VFX)
				V.Ring(at + Vector3.new(0, 0.1, 0), 4 + 3 * k, Color3.fromRGB(235, 225, 205), 0.4)
				V.Smoke(at, Color3.fromRGB(215, 205, 190), 6, 2)
			end)
			pcall(function()
				require(script.Parent.SlingCharge).Kick(0.12 + 0.15 * k)
			end)
		end)
	end
	-- 0.1.214: the flight ends on DISTANCE covered, not on time: when physics runs slower than real time (a busy
	-- Studio, a weak phone) a timed flight fell short (56 of 75 studs in Studio); time only caps it at 2x
	local from = r.Position
	conn = RunService.Heartbeat:Connect(function(dt)
		local t = os.clock() - t0
		local went = ((r.Position - from) * Vector3.new(1, 0, 1)).Magnitude
		if went >= dist or t >= T * 2 or not r.Parent or h.Health <= 0 or c:GetAttribute("Downed") then
			return done(false)
		end
		local s = math.clamp(went / dist, 0, 1)
		local v = flat * speed + Vector3.new(0, 4 * lift * (1 - 2 * s) / T, 0)
		-- a wall / cliff ahead ends the flight there (no tunnelling through scenery)
		if workspace:Raycast(r.Position, v * math.max(dt, 1 / 60) * 2 + v.Unit * 1.5, wall) then
			return done(true)
		end
		lv.VectorVelocity = v
		r.CFrame = CFrame.lookAt(r.Position, r.Position + flat)
	end)
	return true
end

-- let go of the button that started the wind-up; returns true when it launched (false = it was a tap)
function Rocket.Release(button)
	if st.phase ~= "wind" or (button and st.button ~= button) then
		return nil
	end
	return launch()
end

function Rocket.Start()
	RunService.RenderStepped:Connect(function()
		if st.phase ~= "wind" then
			return
		end
		if not Rocket.Ready() then
			return cancel()
		end
		-- the key-up can get lost: check the real button state too
		local b = st.button == "R" and Enum.UserInputType.MouseButton2 or Enum.UserInputType.MouseButton1
		if not UserInputService:IsMouseButtonPressed(b) then
			launch()
			return
		end
		local k = Rocket.Charge()
		if st.snd then
			st.snd.PlaybackSpeed = 0.8 + 0.45 * k
		end
		if k >= 1 and not st.full then
			st.full = true
			Audio.Play("BlkTick", { pitch = 1.3, volume = 0.8 })
		end
		-- face where you will fly while winding up
		local r, cam = root(), workspace.CurrentCamera
		local h = hum()
		if r and cam and h then
			h.AutoRotate = false
			local lv = cam.CFrame.LookVector
			local flat = Vector3.new(lv.X, 0, lv.Z)
			if flat.Magnitude > 0.1 then
				r.CFrame = r.CFrame:Lerp(CFrame.lookAt(r.Position, r.Position + flat.Unit), 0.25)
			end
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.UserInputType ~= Enum.UserInputType.MouseButton2 then
			return
		end
		Rocket.Begin("R")
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			Rocket.Release("R")
		end
	end)
	player.CharacterAdded:Connect(function()
		st.phase, st.button = nil, nil
		stopSound()
	end)
	-- other players' rockets: the wind lines (their body + pose replicate by themselves)
	Net.OnFX(function(kind, d)
		if kind ~= "BounceRocket" or type(d) ~= "table" or typeof(d.char) ~= "Instance" or d.char == char() then
			return
		end
		Rocket.WindLines(d.char, math.clamp(tonumber(d.t) or 0.8, 0.2, 2))
		local r = d.char:FindFirstChild("HumanoidRootPart")
		if r then
			Audio.Play("RocketWhoosh", { pos = r.Position, volume = 0.7 })
		end
	end)
end

return Rocket
