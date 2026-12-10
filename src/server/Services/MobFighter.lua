-- MobFighter (0.1.347-remake, owner: "combat NPCs fight like players": M1 animations, a visible block, attacks and
-- skills that flow). Not a service: MonsterService / BossMoves require it. Only humanoid voxel monsters (R15Mob)
-- that fight in melee get a `mob.fighter`; everything else keeps its single attack clip.
--   * weapon type from the monster's attack clip (Config/MonsterLooks `attack`, or `weapon` to name it): the player
--     combo of that weapon (AnimClips.Weapons[w].combo) plays hit by hit, crossfaded like Controllers/CharAnim does
--     for players, at a speed that fits the gap to the next swing; damage still lands on each clip's strike frame
--     (MonsterService.Swing), a short hitstop on that frame gives the blow weight.
--   * rhythm: strings of 4 (Quick gaps), a longer rest after the finisher (GameConfig.MobAI.Fighter).
--   * the weapon's combat stance (upper body, softer while moving) + standing legs while it has a target.
--   * skills (boss / elite specials, named boss moves, guard breaks, feints): the weapon's skill clip with an
--     anticipation hold, then a fast release into the strike frame (F.Windup) instead of one slowed-down swing.
-- All clips are real animations played through the Animator on the server (they replicate to every client).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage.Shared
local Anim = require(Shared.Modules.Anim)
local Clips = require(Shared.Config.AnimClips)
local MonsterLooks = require(Shared.Config.MonsterLooks)
local GameConfig = require(Shared.Config.GameConfig)

local F = {}
local FC = GameConfig.MobAI.Fighter
-- weapon types a humanoid monster can fight with, in lookup order (Fists shares Brawler_Hook with Knuckles)
local ORDER = { "Knuckles", "Sword", "Hammer", "Shoes", "DualSword", "StormBaton", "Fists" }
local byClip = {}
for _, w in ipairs(ORDER) do
	local cfg = Clips.Weapons[w]
	for _, c in ipairs(cfg and cfg.combo or {}) do
		if byClip[c] == nil then
			byClip[c] = w
		end
	end
end
F.ByClip = byClip -- (tests)

local function clipLen(name)
	local c = Clips[name]
	if not c then
		return 0.6
	end
	if c.length then
		return c.length
	end
	local keys = c.keys
	return keys and keys[#keys] and keys[#keys].t or 0.6
end

-- the weapon type of a monster id (nil = not a melee fighter: beasts, gunners, sling throwers)
function F.WeaponOf(def)
	local e = MonsterLooks.ById and MonsterLooks.ById[def.id]
	if not e or (def.attackRange or 0) > 15 then
		return nil
	end
	if e.weapon and Clips.Weapons[e.weapon] then
		return e.weapon
	end
	return byClip[e.attack or "Brawler_Hook"]
end

-- MonsterService.StartLoops (R15 voxel humanoids): who fights like a player; stance state is reset (the loops were
-- all stopped by sleep() or never started)
function F.Setup(mob)
	local w = F.WeaponOf(mob.def)
	local cfg = w and Clips.Weapons[w]
	mob.fighter = cfg and { w = w, cfg = cfg, list = cfg.combo } or nil
	mob.stanceOn, mob.stanceMoving, mob.legsOn = nil, nil, nil
	mob.action = nil
	-- load every clip it may swing now (Studio check: a clip's first play on a rig starts late while the asset loads,
	-- so the first swing / skill reached its strike frame after the hit had landed)
	if cfg and mob.hum then
		local names = { "Guard_Block" }
		for _, k in ipairs({ "stance", "stanceLegs", "Melee", "AoE", "Dash" }) do
			if cfg[k] then
				table.insert(names, cfg[k])
			end
		end
		for _, c in ipairs(cfg.combo) do
			table.insert(names, c)
		end
		for _, n in ipairs(names) do
			Anim.Track(mob.hum, n)
		end
	end
end

-- the clip for the next swing: clip, speed, combo step (nil = not a fighter). kind = nil | "break" | "feint"
function F.Pick(mob, kind, now)
	local f = mob.fighter
	if not f then
		return mob.attackClip or "Mon_Attack", 1, nil
	end
	now = now or os.clock()
	local S = mob.def.attackSpeed or 1.5
	local list = f.list
	local n
	if kind == "break" then
		n = #list -- a guard break is the string's heavy finisher
	elseif now - (mob.comboAt or 0) > S * FC.Reset or mob.comboTarget ~= mob.target or not mob.comboN or mob.comboN >= #list then
		n = 1
	else
		n = mob.comboN + 1
	end
	mob.comboN, mob.comboAt, mob.comboTarget = n, now, mob.target
	local clip = list[n]
	-- the swing must be over before the next one (players: clip length fitted into the attack interval)
	local gap = S * (n >= #list and FC.Rest or FC.Quick)
	local speed = math.clamp(clipLen(clip) / math.max(0.2, gap * 0.95), 1, 1.8)
	return clip, speed, n
end

-- seconds until the next plain swing may start (MonsterService fight branch)
function F.Gap(mob, S)
	local f = mob.fighter
	if not f or not mob.comboN then
		return S
	end
	if mob.comboN >= #f.list or os.clock() - (mob.comboAt or 0) > S * FC.Reset then
		return S * FC.Rest
	end
	return S * FC.Quick
end

-- did the last swing end a string? (MobBrain.AfterSwing: step back / raise a guard only between strings)
function F.StringDone(mob)
	local f = mob.fighter
	return not f or not mob.comboN or mob.comboN >= #f.list
end

local function stopPrev(mob, tr, fade)
	local prev = mob.action
	mob.action = tr
	if prev and prev ~= tr and prev.IsPlaying then
		prev:Stop(fade)
	end
end

-- a short slow-down on the strike frame (weight of the blow), then the swing's own speed again
local function hitstop(mob, tr, speed)
	if not tr or mob.action ~= tr or not tr.IsPlaying then
		return
	end
	tr:AdjustSpeed(0.12)
	task.delay(FC.Hitstop, function()
		if mob.action == tr and tr.IsPlaying then
			tr:AdjustSpeed(speed or 1)
		end
	end)
end

-- a skill / heavy swing: the clip runs to the top of its wind-up, HOLDS there (creeping, so it never freezes), then
-- releases faster than normal into the strike frame, which lands exactly `t` s from now; follow-through at speed 1
function F.Windup(mob, clip, t)
	local hum = mob.hum
	if not hum or not mob.walkTrack or not clip then
		return nil
	end
	local tr = Anim.Play(hum, clip, { fade = 0.15 })
	if not tr then
		return nil
	end
	stopPrev(mob, tr, 0.15)
	local strike = Anim.Strike(clip)
	if strike <= 0.02 or t <= 0 then
		return tr
	end
	if t <= strike * 1.2 then
		tr:AdjustSpeed(strike / t)
		task.delay(t, function()
			hitstop(mob, tr, 1)
		end)
		return tr
	end
	-- driven by the track's real TimePosition every frame (Studio check: a clip's first play on a rig starts late
	-- while the asset loads, and fixed timers then struck ~0.15 s after the hit): run to the top of the wind-up,
	-- creep there, then release at whatever speed reaches the strike frame on the deadline
	local pre, rel, creep = strike * FC.Hold, FC.Release, 0.03
	local deadline = os.clock() + t
	local last = 1
	local conn
	conn = RunService.Heartbeat:Connect(function()
		if mob.action ~= tr or not tr.IsPlaying or mob.dead then
			conn:Disconnect()
			return
		end
		local left = deadline - os.clock()
		if left <= 0 then
			conn:Disconnect()
			hitstop(mob, tr, 1)
			return
		end
		local pos = tr.TimePosition
		local need = strike - pos
		-- creep = the anticipation hold (or already on the strike frame: wait for the hit)
		local want = creep
		if need > 0.01 and left <= need / rel then
			want = math.clamp(need / left, rel, 4) -- the release
		elseif need > 0.01 and pos < pre then
			want = 1 -- the wind-up
		end
		if math.abs(want - last) > 0.02 then
			last = want
			tr:AdjustSpeed(want)
		end
	end)
	return tr
end

-- one plain swing (MonsterService.Swing): returns the seconds until its strike frame. delay > 0 (guard break / feint)
-- = the strike comes that much later: the swing holds its wind-up instead of playing in slow motion
function F.Play(mob, clip, speed, delay)
	delay = delay or 0
	local strike = Anim.Strike(clip)
	if not mob.walkTrack then
		return strike / speed + delay -- dormant / no loops: timing only
	end
	if delay > 0 then
		F.Windup(mob, clip, strike / speed + delay)
		return strike / speed + delay
	end
	-- crossfade out of the previous swing (CharAnim, v0.25.17): the fade shortens as the swings speed up
	local fade = math.clamp(0.1 / speed, 0.05, 0.12)
	local tr = Anim.Play(mob.hum, clip, { fade = fade, speed = speed })
	if tr then
		stopPrev(mob, tr, fade)
		task.delay(strike / speed, function()
			hitstop(mob, tr, speed)
		end)
	end
	return strike / speed
end

-- the clip a fighter uses for a skill of this kind ("Melee" | "AoE" | "Dash" | "Ranged"), nil = not a fighter
function F.SkillClip(mob, kind)
	local f = mob.fighter
	if not f then
		return nil
	end
	return f.cfg[kind] or Clips.SkillKinds[kind] or f.list[#f.list]
end

-- boss / elite specials (MonsterService bossSlam / bossCharge, BossMoves): wind up the skill clip so it strikes at t.
-- false = not a fighter (the caller keeps its old behaviour)
function F.Skill(mob, kind, t)
	local clip = F.SkillClip(mob, kind)
	if not clip then
		return false
	end
	-- plants its feet for the wind-up (no plain swing or walk replaces the clip before it strikes)
	mob.knockUntil = math.max(mob.knockUntil or 0, os.clock() + t + 0.1)
	mob.lastAttack = math.max(mob.lastAttack or 0, os.clock() + t)
	if mob.hum and mob.root then
		mob.hum:MoveTo(mob.root.Position)
	end
	F.Windup(mob, clip, t)
	mob.comboN = nil -- a skill ends the string
	return true
end

-- every AI step (0.2 s): the weapon stance while it has a target, softer while moving; standing legs when still
function F.Step(mob, busy)
	local f = mob.fighter
	local hum = mob.hum
	if not f or not hum or not mob.walkTrack then
		return
	end
	local cfg = f.cfg
	local want = mob.target ~= nil and not busy and not mob.dead and cfg.stance ~= nil
	if want ~= (mob.stanceOn == true) then
		mob.stanceOn = want
		mob.stanceMoving = nil
		if want then
			Anim.Play(hum, cfg.stance, { fade = 0.3 })
		else
			Anim.Stop(hum, cfg.stance, 0.3)
			if cfg.stanceLegs and mob.legsOn then
				Anim.Stop(hum, cfg.stanceLegs, 0.2)
			end
			mob.legsOn = nil
		end
	end
	if not want then
		return
	end
	-- Hysteresis: a mob nudged by a player or its separation offset hovers around one speed,
	-- and a single threshold flipped the leg loop on/off every step (seen in Studio, 0.1.355).
	local v = mob.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local moving = mob.stanceMoving == true
	if speed > 3 then
		moving = true
	elseif speed < 1 then
		moving = false
	end
	if moving ~= mob.stanceMoving then
		mob.stanceMoving = moving
		local tr = Anim.Track(hum, cfg.stance)
		if tr and tr.IsPlaying then
			tr:AdjustWeight(moving and 0.45 or 1, 0.2)
		end
	end
	if cfg.stanceLegs then
		local legs = not moving and hum.FloorMaterial ~= Enum.Material.Air
		local now = os.clock()
		if legs ~= (mob.legsOn == true) and now - (mob.legsAt or 0) >= 0.5 then
			mob.legsOn = legs
			mob.legsAt = now
			if legs then
				Anim.Play(hum, cfg.stanceLegs, { fade = 0.2 })
			else
				Anim.Stop(hum, cfg.stanceLegs, 0.15)
			end
		end
	end
end

return F
