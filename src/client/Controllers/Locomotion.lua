-- Locomotion (0.1.44, owner: "the running lean-forward moves from my reference clips are still missing";
-- docs/Plan-Movement-Combat-v3.md M1 / M2 / M7 + sec 4). Our own movement set replaces the avatar pack in the
-- character's Animate script (idle / walk / run / jump / fall: AnimClips Loco_*), so every character moves the same
-- voxel way and the tracks replicate like any other animation. On top, on the LOCAL character only:
--   * sprinting (Controllers/Sprint) = Loco_Run (leaning, Movement priority) over the walk + Loco_SprintStart burst + dust
--   * turning while moving = Loco_LeanL / Loco_LeanR, weight by turn rate x speed (smoothed)
--   * landing = Loco_Land, or Loco_LandHard from a big fall (Parkour plays its own roll)
--   * 0.1.242 moving while the body faces elsewhere (Shift Lock, aiming): Loco_StrafeR / Loco_StrafeL / Loco_Back by
--     the move direction in the body's space, phase-locked to Animate's walk (no more sliding the forward walk
--     sideways), and the body leans toward the move: side tilt (Loco_LeanL / LeanR), forward / back pitch (LeanF / LeanB)
-- Real Animation assets through the Animator only (never hand-posed joints, CLAUDE.md).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Anim = require(ReplicatedStorage.Shared.Modules.Anim)

local GameSettings = UserSettings():GetService("UserGameSettings")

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
local SPRINT = require(ReplicatedStorage.Shared.Config.GameConfig).Sprint or {} -- 0.1.401 run threshold + tempo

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
	local Lean = require(script.Parent.Lean)
	local st
	local function onChar(char)
		st = { lean = 0, leanL = 0, leanR = 0, yaw = nil, minVy = 0, running = false, air = false, sR = 0, sL = 0, sB = 0, pF = 0, pB = 0 }
		task.spawn(apply, char)
	end
	if player.Character then
		onChar(player.Character)
	end
	player.CharacterAdded:Connect(onChar)

	-- 0.1.401: the live track is asked from Anim every time (Anim caches it per animator). The old cache here kept the
	-- first track after Anim had swapped it for a local copy (asset slow to load at spawn), so the copy played at full
	-- weight untouched while this controller weighted a dead track: the sprint run never showed properly.
	local tracks = {} -- name -> true once used (so its weight keeps being driven back down)
	local function track(h, name)
		local tr = Anim.Track(h, name)
		if not tr then
			return nil
		end
		tracks[name] = true
		if tr.Priority ~= Enum.AnimationPriority.Movement then
			tr.Priority = Enum.AnimationPriority.Movement -- over Animate's Core walk (Loco_Run is Core as an asset)
		end
		if not tr.IsPlaying then
			tr:Play(0.2, 0.001, 1)
		end
		return tr
	end
	local function weight(h, name, w)
		local tr = track(h, name)
		if tr then
			tr:AdjustWeight(math.max(0.001, w), 0.1)
		end
		return tr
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

		-- 0.1.242: the move in the body's own space (x = right, z = back). Facing the way you move (the normal camera)
		-- gives x = z = 0 here, so only Shift Lock / aiming / walking backwards bring the steps in
		-- (only while the body is turned by the camera / aim, not by the move: in the normal camera the body lags a
		-- turn for a moment and that must not flicker the steps)
		local decoupled = GameSettings.RotationType == Enum.RotationType.CameraRelative or not h.AutoRotate
		local rel = (decoupled and speed > 0.5) and r.CFrame:VectorToObjectSpace(flat).Unit or Vector3.zero
		local movingK = (busy or not onGround) and 0 or math.clamp(speed / base, 0, 1.2)
		local fwd = decoupled and -rel.Z or 1
		-- 0.1.401 (owner: "the run looks like a fast walk"): a fast character (BaseSpeed up to 24 from END) moved with
		-- the WALK clip sped up x1.5 unless W was double-tapped. Now any move at RunAnimFrom studs/s or more runs
		-- (hysteresis 2 studs/s so it does not flicker at the edge); the double-tap sprint runs as before.
		local runFrom = SPRINT.RunAnimFrom or 21
		local fastMove = speed >= (st.running and runFrom - 2 or runFrom)
		local sprinting = Sprint.IsRunning() and speed > base
		local running = (sprinting or fastMove) and not busy and onGround
		if running and not st.running and sprinting then
			-- the first step of a sprint: a low burst + a kick of dust behind the feet
			Anim.Play(h, "Loco_SprintStart", { fade = 0.05 })
			local feet = r.Position - Vector3.new(0, 2.8, 0) - (speed > 1 and flat.Unit or look) * 1.5
			pcall(VFX.Smoke, feet, Color3.fromRGB(205, 190, 165), 6, 2.2)
		end
		st.running = running
		local k = 1 - math.exp(-dt * 8)
		-- the sprint's hard forward lean only for the forward part of the move (a sideways sprint in Shift Lock steps)
		st.lean += ((running and math.clamp(fwd * 1.4, 0, 1) or 0) - st.lean) * k
		-- lean into turns once moving (left turn = positive yaw rate), and toward a sideways move
		local moveK = busy and 0 or math.clamp(speed / base, 0, 1.5)
		local tl = math.clamp(turn / 4, -1, 1) * moveK * 0.9
		local side = rel.X * math.min(1, movingK) * 0.75 -- + = moving right
		st.leanL += (math.clamp(math.max(0, tl) + math.max(0, -side), 0, 1) - st.leanL) * k
		st.leanR += (math.clamp(math.max(0, -tl) + math.max(0, side), 0, 1) - st.leanR) * k
		-- the steps: side-steps / backpedal take the legs in proportion to how sideways / backwards the move is
		local ks = 1 - math.exp(-dt * 10)
		st.sR += (math.max(0, rel.X) * math.min(1, movingK * 1.5) - st.sR) * ks
		st.sL += (math.max(0, -rel.X) * math.min(1, movingK * 1.5) - st.sL) * ks
		st.sB += (math.max(0, rel.Z) * math.min(1, movingK * 1.5) - st.sB) * ks
		st.pF += ((decoupled and math.max(0, fwd) * movingK * 0.6 * (1 - st.lean) or 0) - st.pF) * ks
		st.pB += (math.max(0, rel.Z) * movingK * 0.7 - st.pB) * ks
		local walk -- Animate's walk track: the steps follow its phase and tempo
		for _, tr in ipairs(h:GetPlayingAnimationTracks()) do
			local a = tr.Animation
			if a and (a.Name == "WalkAnim" or a.Name == "RunAnim") and (not walk or tr.WeightCurrent > walk.WeightCurrent) then
				walk = tr
			end
		end
		for name, w in pairs({ Loco_StrafeR = st.sR, Loco_StrafeL = st.sL, Loco_Back = st.sB }) do
			if w > 0.01 or tracks[name] then
				local t = weight(h, name, w)
				if t and t.IsPlaying and walk and walk.Length > 0 and t.Length > 0 then
					local want = (walk.TimePosition / walk.Length) * t.Length
					if math.abs(t.TimePosition - want) > t.Length * 0.06 then
						t.TimePosition = want
					end
					t:AdjustSpeed(walk.Speed * t.Length / walk.Length)
				end
			end
		end
		-- 0.1.364: the procedural lean (Controllers/Lean) replaces the old lean clips while it is on (no double tilt)
		local clipLean = Lean.On() and 0 or 1
		if st.pF > 0.01 or tracks.Loco_LeanF then
			weight(h, "Loco_LeanF", st.pF * clipLean)
		end
		if st.pB > 0.01 or tracks.Loco_LeanB then
			weight(h, "Loco_LeanB", st.pB * clipLean)
		end
		-- the run (leaning hard) over the walk. 0.1.401: tempo = speed / RunTempo capped at RunTempoMax (was speed / 16
		-- uncapped: x2.3 at a full sprint, tiny frantic steps that read as a fast walk); past the cap the stride covers it
		local run = weight(h, "Loco_Run", st.lean)
		if run and run.IsPlaying then
			run:AdjustSpeed(math.clamp(speed / (SPRINT.RunTempo or 18), SPRINT.RunTempoMin or 0.8, SPRINT.RunTempoMax or 1.55))
		end
		-- turn leans share the Movement layer: keep them small while sprinting so the forward lean stays
		local tk = 1 - 0.6 * st.lean
		weight(h, "Loco_LeanL", st.leanL * tk * clipLean)
		weight(h, "Loco_LeanR", st.leanR * tk * clipLean)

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
