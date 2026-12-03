-- Locomotion (0.1.44, owner: "the running lean-forward moves from my reference clips are still missing";
-- docs/Plan-Movement-Combat-v3.md M1 / M2 / M7 + sec 4). Our own movement set replaces the avatar pack in the
-- character's Animate script (idle / walk / run / jump / fall: AnimClips Loco_*), so every character moves the same
-- voxel way and the tracks replicate like any other animation. On top, on the LOCAL character only:
--   * sprinting (Controllers/Sprint) = Loco_Run (leaning, Movement priority) over the walk + Loco_SprintStart burst + dust
--   * turning while moving = Loco_LeanL / Loco_LeanR, weight by turn rate x speed (smoothed)
--   * landing = Loco_Land, or Loco_LandHard from a big fall (Parkour plays its own roll)
-- Real Animation assets through the Animator only (never hand-posed joints, CLAUDE.md).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Anim = require(ReplicatedStorage.Shared.Modules.Anim)

local Locomotion = {}
local player = Players.LocalPlayer

-- Animate script slot -> our clip
local SLOTS = {
	{ "idle", "Animation1", "Loco_Idle" }, { "idle", "Animation2", "Loco_Idle" },
	-- Animate's "run" slot plays from speed 16 up (every normal move here), so it gets the walk too;
	-- the sprint run is ours (Heartbeat below, Movement priority, weight follows the sprint)
	{ "walk", "WalkAnim", "Loco_Walk" }, { "run", "RunAnim", "Loco_Walk" },
	{ "jump", "JumpAnim", "Loco_Jump" }, { "fall", "FallAnim", "Loco_Fall" },
}
local LAND_SOFT, LAND_HARD = 28, 62 -- studs/s downward at touchdown

local function apply(char)
	local animate = char:WaitForChild("Animate", 15)
	if not animate then
		return
	end
	for _, s in ipairs(SLOTS) do
		local folder = animate:WaitForChild(s[1], 5)
		local a = folder and folder:FindFirstChild(s[2])
		local id = Anim.Id(s[3])
		if a and a:IsA("Animation") and id and a.AnimationId ~= id then
			a.AnimationId = id -- the Animate script reloads its set when an Animation changes
		end
	end
end

function Locomotion.Start()
	local Sprint = require(script.Parent.Sprint)
	local Parkour = require(script.Parent.Parkour)
	local Swim = require(script.Parent.Swim)
	local Flight = require(script.Parent.Flight)
	local VFX = require(script.Parent.VFX)
	local st
	local function onChar(char)
		st = { lean = 0, leanL = 0, leanR = 0, yaw = nil, minVy = 0, running = false, air = false }
		task.spawn(apply, char)
	end
	if player.Character then
		onChar(player.Character)
	end
	player.CharacterAdded:Connect(onChar)

	local tracks = {}
	local function track(h, name)
		local t = tracks[name]
		if not t or t.hum ~= h then
			local tr = Anim.Track(h, name)
			if not tr then
				return nil
			end
			tr.Priority = Enum.AnimationPriority.Movement -- over Animate's Core walk (Loco_Run is Core as an asset)
			t = { hum = h, tr = tr }
			tracks[name] = t
		end
		if not t.tr.IsPlaying then
			t.tr:Play(0.2, 0.001, 1)
		end
		return t.tr
	end
	local function weight(h, name, w)
		local tr = track(h, name)
		if tr then
			tr:AdjustWeight(math.max(0.001, w), 0.1)
		end
	end

	RunService.Heartbeat:Connect(function(dt)
		local char = player.Character
		local h = char and char:FindFirstChildOfClass("Humanoid")
		local r = char and char:FindFirstChild("HumanoidRootPart")
		if not h or not r or not st or h.Health <= 0 then
			return
		end
		local vel = r.AssemblyLinearVelocity
		local flat = Vector3.new(vel.X, 0, vel.Z)
		local speed = flat.Magnitude
		local base = player:GetAttribute("BaseSpeed") or 16
		local busy = Parkour.Busy() or Swim.IsSwimming() or Flight.IsFlying() or h.PlatformStand or h.Sit
		local onGround = h.FloorMaterial ~= Enum.Material.Air
		-- turn rate (rad/s) from the body's facing
		local look = r.CFrame.LookVector
		local yaw = math.atan2(-look.X, -look.Z)
		local turn = 0
		if st.yaw then
			local d = yaw - st.yaw
			d = (d + math.pi) % (2 * math.pi) - math.pi
			turn = d / math.max(dt, 1 / 240)
		end
		st.yaw = yaw

		local running = Sprint.IsRunning() and not busy and onGround and speed > base
		if running and not st.running then
			-- the first step of a sprint: a low burst + a kick of dust behind the feet
			Anim.Play(h, "Loco_SprintStart", { fade = 0.05 })
			local feet = r.Position - Vector3.new(0, 2.8, 0) - (speed > 1 and flat.Unit or look) * 1.5
			pcall(VFX.Smoke, feet, Color3.fromRGB(205, 190, 165), 6, 2.2)
		end
		st.running = running
		local k = 1 - math.exp(-dt * 8)
		st.lean += ((running and 1 or 0) - st.lean) * k
		-- lean into turns once moving (left turn = positive yaw rate)
		local moveK = busy and 0 or math.clamp(speed / base, 0, 1.5)
		local tl = math.clamp(turn / 4, -1, 1) * moveK * 0.9
		st.leanL += (math.max(0, tl) - st.leanL) * k
		st.leanR += (math.max(0, -tl) - st.leanR) * k
		-- the sprint: our run (leaning hard) over the walk, at the tempo Animate gave it before (speed / 16)
		weight(h, "Loco_Run", st.lean)
		local run = tracks.Loco_Run
		if run and run.tr.IsPlaying then
			run.tr:AdjustSpeed(math.max(0.6, speed / 16))
		end
		-- turn leans share the Movement layer: keep them small while sprinting so the forward lean stays
		local tk = 1 - 0.6 * st.lean
		weight(h, "Loco_LeanL", st.leanL * tk)
		weight(h, "Loco_LeanR", st.leanR * tk)

		-- landing by height (fall speed at touchdown)
		if not onGround and not busy then
			st.air = true
			st.minVy = math.min(st.minVy, vel.Y)
		elseif onGround and st.air then
			st.air = false
			local vy = -st.minVy
			st.minVy = 0
			if not busy and vy > LAND_HARD then
				Anim.Play(h, "Loco_LandHard", { fade = 0.04 })
				pcall(VFX.Smoke, r.Position - Vector3.new(0, 2.8, 0), Color3.fromRGB(200, 190, 170), 10, 3.5)
			elseif not busy and vy > LAND_SOFT then
				Anim.Play(h, "Loco_Land", { fade = 0.04, speed = speed > base * 0.8 and 1.6 or 1 })
			end
		else
			st.minVy = 0
			st.air = false
		end
	end)
end

return Locomotion
