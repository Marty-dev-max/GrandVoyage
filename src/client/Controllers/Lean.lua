-- Lean (0.1.364-remake, owner 11 Dec 2026: "characters lean / tilt with their movement, in normal running and in
-- Shift Lock strafe / backpedal, smoothed, never fighting the walk / run clips, never stuck or snapping back").
-- Every player's character on THIS client (yours from MoveDirection, others from their root's velocity: no network
-- traffic, everyone sees everyone lean) gets a small procedural tilt on its Root joint (HumanoidRootPart -> LowerTorso):
--   * roll (side tilt) toward a sideways move + into turns (yaw rate x speed)
--   * pitch forward when moving forward, back when backpedalling
-- The move is read in the body's own axes (root RightVector / LookVector . move): in Shift Lock the body faces the
-- camera, so that is the same as the camera's RightVector / LookVector dot of the spec; in the normal camera the body
-- faces the move, so the forward pitch + turn roll carry the lean there.
--
-- WHY this method (v0.13 / v0.14 joint poses moved NOTHING in the owner's Studio): R15 avatars spawn with the Avatar Joint
-- Upgrade, i.e. AnimationConstraint joints, not Motor6Ds. v0.13 wrote Motor6D.C0 (errors / no Motor6D there), v0.14 moved
-- the joints' RigAttachments (Roblox: never move RigAttachments). Roblox's way for both joint kinds: after the Animator
-- has written this frame's pose, multiply an offset onto `joint.Transform` in RunService.PreSimulation (client). The
-- Animator rewrites Transform every frame, so the lean rides ON TOP of the walk / run / combat clips and never fights them.
-- PreAnimation puts back the un-leaned Transform first, so a joint the Animator leaves alone never accumulates
-- (no stuck tilt). The offset pivots at the feet (GameConfig.Lean.PivotFeet), so the feet stay planted.
-- Neutral (eases back to 0, no snap): standing still, swimming, seated, flying, parkour, climbing, downed, ragdoll,
-- dead, body tilted by another system (swim / leap AlignOrientation), Settings -> Movement -> Body Lean off.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local Lean = {}
local player = Players.LocalPlayer
local CFG = GameConfig.Lean or {}

local Settings, Swim, Parkour, Flight -- required in Start (Locomotion pattern)

local NEUTRAL_STATES = {
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Dead] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.GettingUp] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
}

-- char -> { joint, kind, base (Transform before our offset, this frame), applied (bool), roll, pitch, yaw }
local states = {}

-- true = the procedural lean is on (Locomotion then drops its old Loco_LeanL / LeanR / LeanF / LeanB clip weights)
function Lean.On()
	if CFG.Enabled == false then
		return false
	end
	return not (Settings and Settings.Values.leanBody == false)
end

-- the Root joint of an R15 character, either kind (Motor6D or AnimationConstraint), found by what it links
local function findRoot(char, hrp)
	local low = char:FindFirstChild("LowerTorso")
	if not low then
		return nil
	end
	for _, d in ipairs(low:GetChildren()) do
		if d:IsA("Motor6D") and d.Part0 == hrp and d.Part1 == low then
			return d, "motor"
		end
	end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("AnimationConstraint") then
			local a0, a1 = d.Attachment0, d.Attachment1
			if a0 and a1 and a0.Parent == hrp and a1.Parent == low then
				return d, "constraint"
			end
		elseif d:IsA("Motor6D") and d.Part0 == hrp and d.Part1 == low then
			return d, "motor"
		end
	end
	return nil
end

-- the joint frame in root space (Motor6D C0, or Attachment0 for an AnimationConstraint)
local function jointFrame(s)
	if s.kind == "motor" then
		return s.joint.C0
	end
	local a0 = s.joint.Attachment0
	return a0 and a0.CFrame or CFrame.identity
end

local function neutral(char, h, r, isLocal)
	if h.Health <= 0 or h.Sit or h.PlatformStand or char:GetAttribute("Downed") then
		return true
	end
	if NEUTRAL_STATES[h:GetState()] then
		return true
	end
	if r.CFrame.UpVector.Y < 0.97 then -- swim tilt, dive leap, a ship's heel: someone else owns the body's angle
		return true
	end
	if isLocal then
		if (Swim and Swim.IsSwimming()) or (Parkour and Parkour.Busy()) or (Flight and Flight.IsFlying()) then
			return true
		end
	end
	return false
end

local function step(char, plr, dt, on, camPos)
	local h = char:FindFirstChildOfClass("Humanoid")
	local r = char:FindFirstChild("HumanoidRootPart")
	if not h or not r then
		return
	end
	local s = states[char]
	if not s or not s.joint or not s.joint.Parent then
		local j, kind = findRoot(char, r)
		if not j then
			return
		end
		s = { joint = j, kind = kind, roll = 0, pitch = 0, yaw = nil, applied = false }
		states[char] = s
	end
	if s.kind == "constraint" and not s.joint.Enabled then
		return -- ragdolled (joints swapped / off): leave it alone
	end
	local isLocal = plr == player
	local cf = r.CFrame
	local look = cf.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local turn = 0
	if s.yaw then
		local d = (yaw - s.yaw + math.pi) % (2 * math.pi) - math.pi
		turn = d / math.max(dt, 1 / 240) -- rad/s, + = turning left
	end
	s.yaw = yaw

	local tRoll, tPitch = 0, 0
	local far = camPos and (cf.Position - camPos).Magnitude > (CFG.MaxDistance or 250)
	if on and not far and not neutral(char, h, r, isLocal) then
		local vel = r.AssemblyLinearVelocity
		local flat = Vector3.new(vel.X, 0, vel.Z)
		local speed = flat.Magnitude
		local base = math.max(4, plr:GetAttribute("BaseSpeed") or h.WalkSpeed or 16)
		local k = math.clamp(speed / base, 0, 1)
		local dir = Vector3.zero
		local md = h.MoveDirection
		if isLocal and md.Magnitude > 0.1 then
			dir = Vector3.new(md.X, 0, md.Z).Unit * k -- your input: turns at once, no waiting for the velocity
		elseif speed > 0.5 then
			dir = flat.Unit * k
		end
		local right = cf.RightVector:Dot(dir) -- + = moving to the body's right
		local fwd = look:Dot(dir) -- + = forward, - = backpedal
		local maxRoll, maxPitch = math.rad(CFG.MaxRoll or 9), math.rad(CFG.MaxPitch or 6)
		local turnK = math.clamp(turn / (CFG.TurnRate or 4), -1, 1) * k * (CFG.TurnShare or 0.8)
		-- roll about the body's back axis: + = lean left (left turn / moving left), - = lean right
		tRoll = math.clamp(turnK - right, -1, 1) * maxRoll
		-- pitch about the body's right axis: - = lean forward, + = lean back
		if fwd >= 0 then
			tPitch = -fwd * maxPitch
		else
			tPitch = -fwd * math.rad(CFG.MaxPitchBack or 4)
		end
		if h.FloorMaterial == Enum.Material.Air then
			tRoll *= CFG.AirScale or 0.5
			tPitch *= CFG.AirScale or 0.5
		end
	end
	local moving = tRoll ~= 0 or tPitch ~= 0
	local a = 1 - math.exp(-dt * (moving and (CFG.Smooth or 8) or (CFG.ReturnSmooth or 6)))
	s.roll += (tRoll - s.roll) * a
	s.pitch += (tPitch - s.pitch) * a
	if math.abs(s.roll) < 1e-4 and math.abs(s.pitch) < 1e-4 then
		s.roll, s.pitch = 0, 0
		s.applied = false
		return -- upright: no write at all (the joint is the Animator's alone)
	end
	-- rotate the body about its feet (root space), expressed in the joint's own frame
	local feet = -(r.Size.Y / 2 + h.HipHeight) * (CFG.PivotFeet or 1)
	local m = CFrame.new(0, feet, 0) * CFrame.Angles(s.pitch, 0, s.roll) * CFrame.new(0, -feet, 0)
	local c0 = jointFrame(s)
	local offset = c0:Inverse() * m * c0
	local base = s.joint.Transform
	s.base = base
	local out = offset * base
	s.joint.Transform = out
	s.out = out
	s.applied = true
end

function Lean.Start()
	Settings = require(script.Parent.Settings)
	Swim = require(script.Parent.Swim)
	Parkour = require(script.Parent.Parkour)
	Flight = require(script.Parent.Flight)

	-- before the Animator: take our offset back off, so a joint no clip touches this frame keeps its own pose
	RunService.PreAnimation:Connect(function()
		for char, s in pairs(states) do
			if not char.Parent then
				states[char] = nil
			elseif s.applied and s.joint and s.joint.Parent and s.base and s.out and s.joint.Transform == s.out then
				s.joint.Transform = s.base
			end
		end
	end)
	-- after the Animator wrote this frame's pose: lean on top of it
	RunService.PreSimulation:Connect(function(dt)
		local on = Lean.On()
		local cam = workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		for _, plr in ipairs(Players:GetPlayers()) do
			local char = plr.Character
			if char then
				local ok, err = pcall(step, char, plr, dt, on, camPos)
				if not ok and not Lean._warned then
					Lean._warned = true
					warn("[Lean] " .. tostring(err))
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(plr)
		if plr.Character then
			states[plr.Character] = nil
		end
	end)
end

-- Dev / tests: the current lean of a character in degrees (roll, pitch)
function Lean.Get(char)
	local s = states[char]
	if not s then
		return 0, 0
	end
	return math.deg(s.roll), math.deg(s.pitch)
end

return Lean
