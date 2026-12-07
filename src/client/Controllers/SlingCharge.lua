-- SlingCharge (client, 0.1.209-remake, owner): a slingshot in hand is CHARGED. Hold the left mouse button to stretch
-- the band (the rubber creaks, its pitch rising), release to shoot where the pointer is (any direction, up too).
-- The longer the hold (Projectiles.SlingCharge.Time for a full stretch), the faster, flatter, farther and harder the
-- shot and the less it scatters. The server stamps the start (SlingDraw) and clamps our charge to the hold time it
-- saw itself, so a client cannot claim a full stretch. Controllers/Crosshair draws the reticle from Charge().
-- 0.1.216 (owner: "let a tap on mobile charge the slingshot too"): on a touch screen a finger held still on the world
-- for K.TouchHold s starts the stretch, sliding it aims (the ring follows the finger), lifting it shoots there; a
-- quicker tap stays the plain shot (Combat's TouchTapInWorld). The mobile attack button charges too (UI/HUD): hold,
-- let go = shoot at your target or the nearest monster. SetAim / Aim = the touch aim point (screen, inset excluded).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Anim = require(Shared.Modules.Anim)
local WeaponInfo = require(Shared.Modules.WeaponInfo)
local Projectiles = require(Shared.Config.Projectiles)
local State = require(script.Parent.Parent.State)
local Audio = require(script.Parent.Audio)

local SlingCharge = {}
local K = Projectiles.SlingCharge
local player = Players.LocalPlayer
local st = { on = false, t0 = 0, snd = nil, full = false, aim = nil, input = nil }
local touch -- the finger that may become a charge: { input, start, t0 }
local DRAW_W0 = 0.4 -- Sling_Draw weight at the start of a stretch (1 = full draw at a full charge)
local lastTouchShot = 0

local function hum()
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

-- a slingshot (not a gun) is the thing in your hands and you aim by hand (manual mode)
function SlingCharge.Ready()
	if State.auto or (State.build and State.build.active) or player:GetAttribute("Vending") or not State.profile then
		return false
	end
	local Combat = require(script.Parent.Combat)
	if string.sub(Combat.Held(), 1, 2) ~= "w:" then
		return false
	end
	local _, kind = WeaponInfo.ShotOf(State.profile)
	return kind == "Sling"
end

function SlingCharge.Charging()
	return st.on
end

-- 0..1 (0 when not charging)
function SlingCharge.Charge()
	if not st.on then
		return 0
	end
	return math.clamp((os.clock() - st.t0) / K.Time, 0, 1)
end

local function stop()
	st.on = false
	st.input = nil
	if st.snd then
		st.snd:Stop()
		st.snd:Destroy()
		st.snd = nil
	end
	local h = hum()
	if h then
		Anim.Stop(h, "Sling_Draw", 0.08)
	end
end

-- input (optional, 0.1.217) = the touch that holds the band: when it ends, the shot goes off even if the event that
-- should end it never arrives (two fingers at once, a finger that slid onto a button: the band stayed stretched)
function SlingCharge.Begin(input)
	if st.on then
		return
	end
	st.on, st.t0, st.full, st.aim, st.input = true, os.clock(), false, nil, input
	task.spawn(Net.Request, "SlingDraw")
	st.snd = Audio.Play("SlingStretch", { pitch = 0.85 })
	local h = hum()
	if h then
		-- 0.1.218: the draw starts part way and its weight follows the charge (RenderStepped below), so the drawing
		-- hand comes back as the band stretches (SlingBand pins the pouch to that hand)
		Anim.Play(h, "Sling_Draw", { fade = 0.12, weight = DRAW_W0 })
	end
end

-- the band goes slack without a shot: tell the server (other players stop drawing our band, SlingBand)
function SlingCharge.Slack()
	task.spawn(Net.Request, "SlingDraw", { off = true })
end

function SlingCharge.Cancel()
	if st.on then
		stop()
		SlingCharge.Slack()
	end
end

-- the touch aim point while charging: a Vector2 (screen, inset excluded) or a function giving one (the attack
-- button follows its target); nil = the mouse / the screen center
function SlingCharge.SetAim(v)
	st.aim = v
end
-- true while a finger / the attack button aims the charge (not the mouse)
function SlingCharge.TouchAiming()
	return st.on and st.aim ~= nil
end
function SlingCharge.Aim()
	local a = st.aim
	if type(a) == "function" then
		local ok, v = pcall(a)
		return ok and typeof(v) == "Vector2" and v or nil
	end
	return a
end

-- a touch charge just went off: the tap event that may follow the same finger must not shoot again
function SlingCharge.TouchShotJustFired()
	return os.clock() - lastTouchShot < 0.3
end

-- let go: fire at the pointer (screenPos, else the touch aim, else the mouse) with what was stretched
function SlingCharge.Release(screenPos)
	if not st.on then
		return
	end
	local c = SlingCharge.Charge()
	local aim = screenPos or SlingCharge.Aim()
	stop()
	Audio.Play(c > 0.5 and "SlingSnap2" or "SlingSnap", { pitch = 0.9 + 0.25 * c, volume = 0.75 + 0.35 * c })
	SlingCharge.Kick(0.06 + 0.14 * c)
	require(script.Parent.Combat).ChargedShot(aim, c)
end

local function v2(p)
	return Vector2.new(p.X, p.Y)
end

-- touch screens: a finger on the world (not on a button) that stays still K.TouchHold s starts a charge
local function touchInput()
	UserInputService.TouchStarted:Connect(function(input, processed)
		if processed or touch or st.on or not SlingCharge.Ready() then
			return
		end
		touch = { input = input, start = v2(input.Position), t0 = os.clock() }
	end)
	UserInputService.TouchMoved:Connect(function(input)
		if not touch or input ~= touch.input then
			return
		end
		if st.on and touch.charging then
			st.aim = v2(input.Position)
		elseif (v2(input.Position) - touch.start).Magnitude > (K.TouchMove or 16) then
			touch = nil -- the finger is dragging the camera: no charge
		end
	end)
	UserInputService.TouchEnded:Connect(function(input)
		if not touch or input ~= touch.input then
			return
		end
		local was = touch.charging
		touch = nil
		if was and st.on then
			lastTouchShot = os.clock()
			SlingCharge.Release(v2(input.Position))
		end
	end)
	local function over(input)
		local s = input.UserInputState
		return s == Enum.UserInputState.End or s == Enum.UserInputState.Cancel
	end
	RunService.Heartbeat:Connect(function()
		-- 0.1.217: the input holding the band has ended but nobody let go (a missed TouchEnded): shoot where it aimed
		if st.on and st.input and over(st.input) then
			if touch and touch.input == st.input then
				touch = nil
			end
			lastTouchShot = os.clock()
			SlingCharge.Release()
			return
		end
		if touch and over(touch.input) then
			touch = nil
		end
		if touch and not touch.charging and not st.on and os.clock() - touch.t0 >= (K.TouchHold or 0.2) then
			if SlingCharge.Ready() then
				SlingCharge.Begin(touch.input)
				touch.charging = true
				st.aim = touch.start
			else
				touch = nil
			end
		end
	end)
end

-- 0.1.211 (owner: "while charging, zoom in a little and shake the camera a little"): the camera narrows by up to
-- K.Zoom degrees of FOV as the band stretches (added on top of whatever FOV the game has, like Sprint does, and eased
-- back after the shot) and trembles a little, more as the stretch tightens; the release gives one small kick
local fovOff, kick = 0, 0
local function camera(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local c = SlingCharge.Charge()
	local want = st.on and -(K.Zoom or 8) * (c * (2 - c)) or 0 -- ease-out: most of the zoom early in the stretch
	local nf = fovOff + (want - fovOff) * (1 - math.exp(-dt * (st.on and 6 or 10)))
	if cam.CameraType == Enum.CameraType.Custom then
		cam.FieldOfView += nf - fovOff
		local s = (st.on and (K.Shake or 0.05) * (0.3 + 0.7 * c) or 0) + kick
		if s > 0.001 then
			local t = os.clock() * 32
			cam.CFrame = cam.CFrame * CFrame.new(math.noise(t, 11) * s, math.noise(t, 12) * s, 0) * CFrame.Angles(0, 0, math.noise(t, 13) * s * 0.05)
		end
	end
	fovOff = nf
	kick = math.max(0, kick - dt * 1.6)
end

function SlingCharge.Kick(amount)
	kick = math.max(kick, amount)
end

function SlingCharge.Start()
	RunService:BindToRenderStep("GVSlingCam", Enum.RenderPriority.Camera.Value + 2, camera)
	touchInput()
	RunService.RenderStepped:Connect(function()
		if not st.on then
			return
		end
		if not SlingCharge.Ready() then
			stop() -- switched weapon, Auto Battle on, died...
			SlingCharge.Slack()
			return
		end
		local c = SlingCharge.Charge()
		local h = hum()
		local tr = h and Anim.Track(h, "Sling_Draw")
		if tr and tr.IsPlaying then
			tr:AdjustWeight(DRAW_W0 + (1 - DRAW_W0) * c * (2 - c), 0.05)
		end
		if st.snd then
			-- the band creaks higher as it tightens, and holds its note once fully drawn
			st.snd.PlaybackSpeed = 0.85 + 0.45 * c
			st.snd.Volume = 0.55 * (0.7 + 0.5 * c)
		end
		if c >= 1 and not st.full then
			st.full = true
			Audio.Play("BlkTick", { pitch = 1.5, volume = 0.8 }) -- fully drawn
		end
	end)
	player.CharacterAdded:Connect(function()
		st.on = false
		st.snd = nil
		touch = nil
	end)
end

return SlingCharge
