-- CrewBody (0.1.431-remake, owner 12 Dec 2026: "crew NPCs: an HP bar over each, the weapon of their job, move and
-- fight like a player"). Not a service: RecruitService requires it for the sailors who FOLLOW their captain ashore.
--   * body: a real R15 rig dressed by VoxelChar (the player build: same blocks, same joints) instead of the old anchored
--     block preview. The root stays anchored: the server keeps the logical spot (attr "At"), Controllers/RecruitLife
--     glides the root there on every client; every clip below is played through the Animator HERE and replicates.
--   * weapon: Config/Recruits R.ProfWeapon (a player weapon type per profession), carried by WeaponService.DressNpc:
--     drawn in the hands while fighting, back on the body Fight.Holster s after the last blow.
--   * moves: idle + run loops (Loco_Run weight follows the speed), the weapon's combat stance while fighting, the
--     weapon's player combo hit by hit (Services/MobFighter timing: strike frame, hitstop, crossfades), a skill (the
--     weapon's skill clip wound up) every Fight.SkillEvery s, a dash burst (Dash FX afterimages) to catch up, a climb
--     clip on a jump-up, Hurt when hit, lying down while knocked out.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Shared = ReplicatedStorage.Shared
local Anim = require(Shared.Modules.Anim)
local Clips = require(Shared.Config.AnimClips)
local Recruits = require(Shared.Config.Recruits)
local GameConfig = require(Shared.Config.GameConfig)
local Fighter = require(script.Parent.MobFighter)

local CB = {}
local FIGHT = Recruits.Fight
local R15_IDLE = "rbxassetid://507766388" -- Roblox's own R15 idle (free for every game), as the voxel monsters use

local base -- one plain R15 rig (CreateHumanoidModelFromDescription yields): cloned for every sailor

local function baseRig()
	if base then
		return base
	end
	local desc = Instance.new("HumanoidDescription")
	desc.BodyTypeScale = 0
	desc.ProportionScale = 0
	local m = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	local animate = m:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	base = m
	return m
end

-- the rig for one sailor record (look from Recruits.Look). Returns the model (root = HumanoidRootPart, anchored).
function CB.Build(r)
	local VoxelChar = require(Shared.Modules.VoxelChar)
	local m = baseRig():Clone()
	VoxelChar.Apply(m, Recruits.Look(r), r.race, r.variant, nil)
	local hum = m:FindFirstChildOfClass("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	hum.RequiresNeck = false
	hum.EvaluateStateMachine = false -- an anchored, scripted body: no falling / climbing states of its own
	local root = m:FindFirstChild("HumanoidRootPart")
	m.PrimaryPart = root
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = d == root
			d.CanCollide = false
			d.CanQuery = false -- never found by hit boxes, raycasts or clicks meant for monsters / players
			d.CanTouch = false
			d.Massless = true
			d:SetAttribute("NoVoxel", true)
		end
	end
	m:SetAttribute("CrewRig", true) -- Controllers/RecruitLife moves only the root of these
	m:SetAttribute("RealModel", true)
	return m
end

local function loop(hum, id, weight)
	local animator = Anim.Animator(hum)
	if not animator then
		return nil
	end
	local a = Instance.new("Animation")
	a.Name = "CrewIdle"
	a.AnimationId = id
	local ok, tr = pcall(animator.LoadAnimation, animator, a)
	if not ok then
		return nil
	end
	tr.Looped = true
	tr.Priority = Enum.AnimationPriority.Core
	tr:Play(0, weight)
	return tr
end

-- after the model is parented: loops, weapon, the clips it will swing (loaded now: a clip's first play starts late)
function CB.Setup(f)
	local m = f.model
	local hum = m:FindFirstChildOfClass("Humanoid")
	local wpn = Recruits.WeaponOf(f.r)
	local cfg = Clips.Weapons[wpn.type] or Clips.Weapons.Fists
	f.hum = hum
	f.wpn = wpn
	-- MobFighter reads these fields (its `mob`): fighter = weapon combo, walkTrack = loops running, def.attackSpeed
	f.fighter = { w = wpn.type, cfg = cfg, list = cfg.combo }
	f.def = { attackSpeed = GameConfig.Crew.AttackEvery }
	if not hum then
		return
	end
	loop(hum, R15_IDLE, 1)
	local run = Anim.Playable("Loco_Run") and "Loco_Run" or nil
	f.walkTrack = run and Anim.Play(hum, run, { fade = 0, weight = 0.01 }) or loop(hum, "rbxassetid://507777826", 0.01)
	for _, k in ipairs({ "stance", "stanceLegs", "Melee", "Ranged", "AoE" }) do
		if cfg[k] then
			Anim.Track(hum, cfg[k])
		end
	end
	for _, c in ipairs(cfg.combo) do
		Anim.Track(hum, c)
	end
	for _, c in ipairs({ "Hurt", "Parkour_Climb", "Loco_SprintStart" }) do
		Anim.Track(hum, c)
	end
	f.out = nil
	CB.Draw(f, false)
	m:SetAttribute("Weapon", wpn.type)
	m:SetAttribute("CrewWeapon", wpn.label)
end

-- weapon in the hands (true) or on the body (false); WeaponService does the mounting
function CB.Draw(f, out)
	out = out == true
	if f.out == out then
		return
	end
	f.out = out
	local R = CB.R
	local WS = R and R.WeaponService
	if WS and WS.DressNpc then
		pcall(WS.DressNpc, f.model, f.wpn.type, out, { spec = f.wpn.blade })
	end
end

-- every tick (0.2 s): speed = studs a second it moved this tick; fighting = has a target; down = knocked out
function CB.Step(f, speed, fighting, down, now)
	local hum = f.hum
	if not hum or not f.walkTrack then
		return
	end
	-- run loop weight + rate follow the speed (a smoothed value: ticks are uneven)
	f.speedS = (f.speedS or 0) * 0.5 + speed * 0.5
	local s = down and 0 or f.speedS
	local w = math.clamp(s / FIGHT.RunAt, 0.01, 1)
	if math.abs(w - (f.runW or 0)) > 0.05 then
		f.runW = w
		f.walkTrack:AdjustWeight(w, 0.2)
		f.walkTrack:AdjustSpeed(math.clamp(s / 16, 0.6, 1.6))
	end
	if fighting then
		f.lastFight = now
		CB.Draw(f, true)
	elseif f.out and now - (f.lastFight or 0) > FIGHT.Holster then
		CB.Draw(f, false)
	end
	-- the weapon's stance while fighting (upper body, softer while moving); standing legs when still
	local cfg = f.fighter.cfg
	local want = fighting and not down and cfg.stance ~= nil
	if want ~= (f.stanceOn == true) then
		f.stanceOn = want
		if want then
			Anim.Play(hum, cfg.stance, { fade = 0.3 })
		else
			Anim.Stop(hum, cfg.stance, 0.3)
		end
	end
	local moving = s > 3
	if want and moving ~= f.stanceMoving then
		f.stanceMoving = moving
		local tr = Anim.Track(hum, cfg.stance)
		if tr and tr.IsPlaying then
			tr:AdjustWeight(moving and 0.45 or 1, 0.2)
		end
	end
	local legs = want and not moving and cfg.stanceLegs ~= nil
	if legs ~= (f.legsOn == true) then
		f.legsOn = legs
		if legs then
			Anim.Play(hum, cfg.stanceLegs, { fade = 0.2 })
		elseif cfg.stanceLegs then
			Anim.Stop(hum, cfg.stanceLegs, 0.15)
		end
	end
	if down ~= (f.downOn == true) then
		f.downOn = down
		if down then
			for _, tr in ipairs(Anim.Animator(hum) and Anim.Animator(hum):GetPlayingAnimationTracks() or {}) do
				if tr.Priority ~= Enum.AnimationPriority.Core then
					tr:Stop(0.2)
				end
			end
			f.stanceOn, f.legsOn = nil, nil
		end
	end
end

-- one plain blow of the weapon's combo at `target` (a monster's mob table, or nil for a player): returns the seconds
-- until its strike frame (damage lands then) and the combo step
function CB.Swing(f, now)
	f.target = f.foeKey
	local clip, speed, n = Fighter.Pick(f, nil, now)
	local t = Fighter.Play(f, clip, speed, 0)
	return t, n, clip
end

-- seconds until the next plain swing (quick inside a string, a rest after the finisher)
function CB.Gap(f)
	return Fighter.Gap(f, f.def.attackSpeed)
end

-- the weapon's skill: wound up, strikes `FIGHT.SkillWind` s from now. Returns the clip name.
function CB.Skill(f)
	local cfg = f.fighter.cfg
	local clip = f.wpn.ranged and (cfg.Ranged or cfg.Melee) or (cfg.Melee or cfg.AoE) or f.fighter.list[#f.fighter.list]
	Fighter.Windup(f, clip, FIGHT.SkillWind)
	f.comboN = nil -- a skill ends the string
	return clip
end

function CB.Hurt(f)
	if f.hum and f.walkTrack then
		Anim.Play(f.hum, "Hurt", { fade = 0.05 })
	end
end

-- a dash burst (catching up): the lean-in clip; the Dash FX (afterimages, speed lines, dust) is sent by the caller
function CB.Dash(f)
	if f.hum and f.walkTrack then
		Anim.Play(f.hum, "Loco_SprintStart", { fade = 0.05, speed = 1.4 })
	end
end

-- a jump up a ledge (Crew.JumpClimb): a short climb pull
function CB.Climb(f)
	if f.hum and f.walkTrack then
		local tr = Anim.Play(f.hum, "Parkour_Climb", { fade = 0.05 })
		if tr then
			task.delay(0.45, function()
				tr:Stop(0.15)
			end)
		end
	end
end

return CB
