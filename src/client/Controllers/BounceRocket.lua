-- BounceRocket (client, 0.1.212-remake; reworked 0.1.219, owner: "like the first picture, but holding lets you launch:
-- now it flies and stops at the chosen point, I want it to fly PAST the point, a soaring launch"). With the Fruit slot
-- in your hands (hotbar), hold the left OR right mouse button on a spot (a roof edge, a tree, the ground ahead, up to
-- Fruits.BounceRocket.Range): both rubber arms shoot out and LATCH onto it (Slingshot.ArmsTo, the same arms as
-- Slingshot Launch) and stay there while you hold, the rubber creaking higher as it stretches (WindTime = fully drawn).
-- Let go = the arms yank you at the spot (arms first, Bounce_SlingFly), you pass just over it, the hands let go and
-- you keep SOARING on past it, flat out like a dart (Bounce_RocketFly) with the wind lines streaming, in a long arc
-- (MinOver..MaxOver studs past the spot by the charge, climbing at most SoarUp, Gravity pulls you down), then land
-- with a thud. A quick tap of the left button is still a normal punch; nothing to grab = the click does its usual thing.
-- The server ("BounceRocket" grab / go / cancel in CombatService) checks the fruit in hand, range and cooldown, shows
-- the arms + wind lines to everyone (FX "Sling" + "BounceRocket") and clamps how far / fast the body may travel; this
-- client owns its character's physics and moves itself (like Dash).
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
local st = { phase = nil, t0 = 0, button = nil, snd = nil, full = false, to = nil, normal = nil, arms = nil }
local lastGo = -math.huge

local function Sling()
	return require(script.Parent.Slingshot)
end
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

local function letGoArms(t)
	if st.arms then
		Sling().LetGo(char(), st.arms, t)
		st.arms = nil
	end
end

local function cancel(tell)
	if tell and st.phase == "wind" then
		task.spawn(Net.Request, "BounceRocket", { phase = "cancel" })
	end
	stopSound()
	letGoArms(0.15)
	local h = hum()
	if h then
		Anim.Stop(h, "Bounce_SlingGrab", 0.12)
		h.AutoRotate = true
	end
	st.phase, st.button, st.to = nil, nil, nil
end

-- the spot under the pointer (the screen centre with Shift Lock / no mouse): position + surface normal, or nil
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
local function aimSpot()
	local cam, r = workspace.CurrentCamera, root()
	if not cam or not r then
		return nil
	end
	local loc
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter or not UserInputService.MouseEnabled then
		loc = cam.ViewportSize / 2
	else
		loc = UserInputService:GetMouseLocation()
	end
	local ray = cam:ViewportPointToRay(loc.X, loc.Y)
	local skip = { char() }
	for _, n in ipairs({ "ClientFX", "FruitFX", "VFX", "VoxelFX" }) do
		local f = workspace:FindFirstChild(n)
		if f then
			table.insert(skip, f)
		end
	end
	aimParams.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, aimParams)
	if not hit then
		return nil
	end
	local d = (hit.Position - r.Position).Magnitude
	if d > CFG.Range or d < CFG.GrabMin then
		return nil
	end
	return hit.Position, hit.Normal
end

-- where the body is aimed for a grab: just off a floor / roof top; for a wall or an eave's underside, just outside
-- and above its top edge (found by probing down from above, a step inside the edge) so the pull clears the edge and
-- the soar carries on over the roof
local function clearPoint(to, normal, from)
	if normal.Y > 0.6 then
		return to + normal * 2 + Vector3.new(0, 3, 0)
	end
	local into = -Vector3.new(normal.X, 0, normal.Z)
	if into.Magnitude < 0.1 then
		into = (to - from) * Vector3.new(1, 0, 1)
	end
	into = into.Magnitude > 0.01 and into.Unit or Vector3.new(0, 0, -1)
	local probe = to + into * 2.5 + Vector3.new(0, 30, 0)
	local hit = workspace:Raycast(probe, Vector3.new(0, -34, 0), aimParams)
	if hit and hit.Position.Y >= to.Y - 0.5 then
		return Vector3.new(to.X, hit.Position.Y, to.Z) - into * 1.5 + Vector3.new(0, 3.5, 0)
	end
	return to + normal * 2 + Vector3.new(0, 3, 0)
end

-- hold a mouse button: the arms shoot out and latch onto the spot (false = not now / nothing to grab: the click goes
-- on to its usual use)
function Rocket.Begin(button)
	if st.phase or not Rocket.Ready() then
		return false
	end
	if os.clock() - lastGo < CFG.Cooldown then
		return false -- the rubber is still recovering: the click does its usual thing
	end
	local to, normal = aimSpot()
	if not to then
		if button == "R" then
			require(script.Parent.Parent.UI.UIKit).Toast("Nothing to grab there", "bad")
		end
		return false
	end
	st.phase, st.t0, st.button, st.full, st.to, st.normal = "wind", os.clock(), button, false, to, normal
	st.aimAt = clearPoint(to, normal, root().Position)
	st.snd = Audio.Play("RubberStretch", { pitch = 0.8 })
	local c, h, r = char(), hum(), root()
	st.arms = Sling().ArmsTo(c, to, CFG.HoldMax + 3)
	if h and r then
		h.AutoRotate = false
		local flat = (to - r.Position) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.5 then
			r.CFrame = CFrame.lookAt(r.Position, r.Position + flat.Unit)
		end
		Anim.Play(h, "Bounce_SlingGrab", { fade = 0.08 })
	end
	task.spawn(function()
		local res = Net.Request("BounceRocket", { phase = "grab", to = to })
		if st.phase == "wind" and st.to == to and not (res == true or (type(res) == "table" and res.ok)) then
			if type(res) == "table" and res.msg then
				require(script.Parent.Parent.UI.UIKit).Toast(res.msg, "bad")
			end
			cancel(false)
		end
	end)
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

-- let go: yanked at the spot by the arms, past it, and soaring on
local function launch()
	local h, r, c = hum(), root(), char()
	if st.phase ~= "wind" or not h or not r or not st.to then
		cancel(true)
		return nil
	end
	local k = Rocket.Charge()
	if k * CFG.WindTime < CFG.MinHold then
		-- a tap, not a wind-up: no launch (a left tap still punches: the caller decides)
		cancel(true)
		return false
	end
	stopSound()
	st.phase = "fly"
	lastGo = os.clock()
	local speed = CFG.MinSpeed + (CFG.MaxSpeed - CFG.MinSpeed) * k
	local over = CFG.MinOver + (CFG.MaxOver - CFG.MinOver) * k
	local start = r.Position
	-- pass just over the spot, a little off its surface (a roof edge: over the edge, not into the wall: clearPoint)
	local target = st.aimAt or (st.to + Vector3.new(0, 3, 0))
	local path = target - start
	local dir = path.Magnitude > 0.5 and path.Unit or r.CFrame.LookVector
	-- the soar keeps the pull's heading; a pull straight up heads where the camera looks
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.25 then
		local cam = workspace.CurrentCamera
		local lv = cam and cam.CFrame.LookVector or r.CFrame.LookVector
		flat = Vector3.new(lv.X, 0, lv.Z)
	end
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
	local passT = path.Magnitude / speed
	local soarT = over / (speed * 0.8)
	task.spawn(Net.Request, "BounceRocket", { phase = "go", charge = k })
	h.AutoRotate = false
	r.CFrame = CFrame.lookAt(r.Position, r.Position + flat)
	Anim.Stop(h, "Bounce_SlingGrab", 0.04)
	Anim.Play(h, "Bounce_SlingFly", { fade = 0.06 })
	Audio.Play("RocketWhoosh", { volume = 0.7 + 0.3 * k, pitch = 0.95 + 0.15 * k })
	pcall(function()
		local V = require(script.Parent.VFX)
		V.Ring(start - Vector3.new(0, 2.6, 0), 5 + 5 * k, Color3.new(1, 1, 1), 0.35)
		V.Afterimages(c, (passT + soarT) * 0.7, 0.05)
	end)
	Rocket.WindLines(c, passT + soarT)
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
	local mode = "pull" -- pull (the arms drag you at the spot) -> soar (past it, hands let go)
	local passPos, vh, vy
	local conn
	local function done(hitWall)
		conn:Disconnect()
		lv:Destroy()
		att:Destroy()
		letGoArms(0.12)
		local v = vh and (vh + Vector3.new(0, vy, 0)) or dir * speed
		if r.Parent then
			-- keep some momentum: you skid on after the landing instead of stopping dead
			r.AssemblyLinearVelocity = hitWall and Vector3.new(0, -4, 0) or Vector3.new(v.X, math.min(v.Y, 0), v.Z) * 0.4 + Vector3.new(0, -6, 0)
		end
		Anim.Stop(h, "Bounce_SlingFly", 0.15)
		Anim.Stop(h, "Bounce_RocketFly", 0.18)
		h.AutoRotate = true
		st.phase, st.button, st.to = nil, nil, nil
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
	conn = RunService.Heartbeat:Connect(function(dt)
		dt = math.max(dt, 1 / 240)
		local t = os.clock() - t0
		if not r.Parent or h.Health <= 0 or c:GetAttribute("Downed") or t > passT * 2 + soarT * 2 + 3 then
			return done(false)
		end
		local v
		if mode == "pull" then
			-- passed the spot (or the pull is taking far too long): the hands let go and you soar on
			if (r.Position - target):Dot(dir) >= 0 or t > passT * 2 + 0.3 then
				mode, passPos = "soar", r.Position
				letGoArms(0.14)
				Anim.Stop(h, "Bounce_SlingFly", 0.08)
				Anim.Play(h, "Bounce_RocketFly", { fade = 0.08 })
				Audio.Play("RocketWhoosh", { volume = 0.5 + 0.3 * k, pitch = 1.15 + 0.15 * k })
				local hs = (dir * speed * Vector3.new(1, 0, 1)).Magnitude
				vh = flat * math.max(hs, speed * 0.8)
				vy = math.clamp(dir.Y * speed, 6, CFG.SoarUp) -- always a little up as you pass: a launch, not a drop
			else
				v = dir * speed
			end
		end
		if mode == "soar" then
			vy -= CFG.Gravity * dt
			v = vh + Vector3.new(0, vy, 0)
			local went = ((r.Position - passPos) * Vector3.new(1, 0, 1)).Magnitude
			if went >= over then
				-- 0.1.220: past the soar's reach while still up high: glide on down in an arc (the forward speed bleeds
				-- off, Glide per second) instead of dropping straight down
				vh *= math.exp(-CFG.Glide * dt)
			end
			-- coming down onto ground: land
			if vy < 0 and workspace:Raycast(r.Position, Vector3.new(0, -3.4 + vy * dt, 0), wall) then
				return done(false)
			end
		end
		-- a wall / cliff ahead ends the flight there (no tunnelling through scenery); soaring into a slope you can ride
		-- (a roof, a hillside) slides you up along it and off its top instead
		local ahead = workspace:Raycast(r.Position, v * dt * 2 + v.Unit * 1.5, wall)
		if ahead then
			if mode == "soar" and ahead.Normal.Y > 0.3 then
				local along = v - ahead.Normal * v:Dot(ahead.Normal)
				vh = Vector3.new(along.X, 0, along.Z)
				vy = math.clamp(along.Y, 4, CFG.SoarUp)
				v = vh + Vector3.new(0, vy, 0)
			else
				return done(true)
			end
		end
		lv.VectorVelocity = v
		local face = Vector3.new(v.X, 0, v.Z)
		if face.Magnitude > 1 then
			r.CFrame = CFrame.lookAt(r.Position, r.Position + face.Unit)
		end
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
			return cancel(true)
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
		-- held as long as it can: let fly
		if os.clock() - st.t0 > CFG.HoldMax then
			launch()
			return
		end
		-- face the spot the arms hold
		local r, h = root(), hum()
		if r and h and st.to then
			h.AutoRotate = false
			local flat = (st.to - r.Position) * Vector3.new(1, 0, 1)
			if flat.Magnitude > 0.5 then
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
		st.phase, st.button, st.to, st.arms = nil, nil, nil, nil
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
