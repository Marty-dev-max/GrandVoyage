-- SlingCharge (client, 0.1.209-remake, owner): a slingshot in hand is CHARGED. Hold the left mouse button to stretch
-- the band (the rubber creaks, its pitch rising), release to shoot where the pointer is (any direction, up too).
-- The longer the hold (Projectiles.SlingCharge.Time for a full stretch), the faster, flatter, farther and harder the
-- shot and the less it scatters. The server stamps the start (SlingDraw) and clamps our charge to the hold time it
-- saw itself, so a client cannot claim a full stretch. Controllers/Crosshair draws the reticle from Charge().
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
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
local st = { on = false, t0 = 0, snd = nil, full = false }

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

function SlingCharge.Begin()
	if st.on then
		return
	end
	st.on, st.t0, st.full = true, os.clock(), false
	task.spawn(Net.Request, "SlingDraw")
	st.snd = Audio.Play("SlingStretch", { pitch = 0.85 })
	local h = hum()
	if h then
		Anim.Play(h, "Sling_Draw", { fade = 0.12 })
	end
end

function SlingCharge.Cancel()
	if st.on then
		stop()
	end
end

-- let go: fire at the pointer with what was stretched
function SlingCharge.Release()
	if not st.on then
		return
	end
	local c = SlingCharge.Charge()
	stop()
	Audio.Play(c > 0.5 and "SlingSnap2" or "SlingSnap", { pitch = 0.9 + 0.25 * c, volume = 0.75 + 0.35 * c })
	require(script.Parent.Combat).ChargedShot(nil, c)
end

function SlingCharge.Start()
	RunService.RenderStepped:Connect(function()
		if not st.on then
			return
		end
		if not SlingCharge.Ready() then
			stop() -- switched weapon, Auto Battle on, died...
			return
		end
		local c = SlingCharge.Charge()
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
	end)
end

return SlingCharge
