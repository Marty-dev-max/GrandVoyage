-- CombatService: basic attacks, skills, buffs, regen and player damage (server-authoritative)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local ClassesCfg = require(Shared.Config.Classes)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local StylesCfg = require(Shared.Config.Styles) -- 0.1.437 style trainers (Arts locks)
local Islands = require(Shared.Config.Islands)
local DamageTypes = require(Shared.Config.DamageTypes)
local MasteryCfg = require(Shared.Config.Mastery)
local TalentsCfg = require(Shared.Config.Talents)
local SkillTree = require(Shared.Config.SkillTree)
local Reach = require(ReplicatedStorage.Shared.Modules.Reach)
local HitboxDebug = require(script.Parent.HitboxDebug)
-- 0.1.365 (owner: "hits are a dome"): frontal boxes, projectile paths and cylinders on the body box (Config/Hitboxes)
local Hitbox = require(Shared.Modules.Hitbox)
local HitboxCfg = require(Shared.Config.Hitboxes)
local Formulas = require(Shared.Modules.Formulas)
local Net = require(Shared.Modules.Net)
local GameConfig = require(Shared.Config.GameConfig)

local Combat = {}
local R
local buffs = {} -- player -> { {id, stats, expires} }
local lastAttack = {}
local skillCd = {} -- player -> { skillId -> time }
local lastHurt = {}

local AnimClips = require(Shared.Config.AnimClips)
local AmmoCfg = require(Shared.Config.Ammo)
-- ranged basic attacks: the shot flies this long after the release frame (matches VFX.Projectile durations)
local CHARGE_BONUS = 0.6 -- full charge = x1.6 damage (client Combat CHARGE_TIME = 1.2 s)
-- 0.1.133: shots are real projectiles (Config/Projectiles, Services/Shots): aimed, dropping, stopped by walls
local Shots = require(script.Parent.Shots)
-- v0.25.77 melee cleave: share of the hit the others in the arc take (heavy weapons sweep harder), and how many
local CLEAVE = { Fists = 0.6, Knuckles = 0.6, Shoes = 0.7, Sword = 0.75, DualSword = 0.7, TriSword = 0.9, Hammer = 0.85, StormBaton = 0.7 }
-- (v0.25.51: the Navigator's baton is melee now; 0.1.365: the cap is Config/Hitboxes CleaveMax, the arc a front box)
local combos = {} -- player -> { n, last }
local WeaponInfo = require(Shared.Modules.WeaponInfo)
local Hotbar = require(Shared.Modules.Hotbar) -- 0.1.207 empty hands = no attack
local Projectiles = require(Shared.Config.Projectiles)
-- 0.1.209 charged slingshot: when the band started stretching (SlingDraw), on the server's own clock
local slingDraw = {} -- player -> os.clock()
-- a shot aimed at `aim` scattered inside a cone of `deg` degrees (uniform over the cone's disc)
local function spreadAim(origin, aim, deg)
	local d = aim - origin
	if deg <= 0 or d.Magnitude < 0.5 then
		return aim
	end
	local up = math.abs(d.Unit.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis
	local cf = CFrame.lookAt(origin, aim, up)
	local a = math.rad(deg) * math.sqrt(math.random())
	local dir = (cf * CFrame.Angles(0, 0, math.random() * 2 * math.pi) * CFrame.Angles(a, 0, 0)).LookVector
	return origin + dir * d.Magnitude
end
local WeaponRange = WeaponInfo.Range

function Combat.Init(registry)
	R = registry
end

-- U5: seconds since a monster or player last hurt you (Echo Conch shop: not while fighting)
function Combat.HurtAgo(player)
	return os.clock() - (lastHurt[player] or 0)
end

function Combat.GetBuffs(player)
	local total = {}
	local list = buffs[player]
	if list then
		local now = os.clock()
		for _, b in ipairs(list) do
			if b.expires > now then
				for k, v in pairs(b.stats) do
					total[k] = (total[k] or 0) + v
				end
			end
		end
	end
	return total
end

-- 0.1.366 Bounce v2 Gear 3 (Config/Bounce Gear3): IsGear3Inflated = player attribute Gear3Until (server time) while
-- the balloon body lasts. The first Bounce move used meanwhile takes all the air (its giant version) and deflates
-- you; deflating (that move, the time running out, another Gear, death) starts the Gear 3 cooldown.
local BounceCfg = require(Shared.Config.Bounce)
local GEAR3_CD = "F_GearUp:Gear3" -- skillCd key of the Gear 3 form (Gear 2 keeps "F_GearUp")
local gear3 = {} -- player -> { stamp, cd }
local function gear3End(player)
	local g = gear3[player]
	gear3[player] = nil
	if player:GetAttribute("Gear3Until") ~= nil then
		player:SetAttribute("Gear3Until", nil)
	end
	if g then
		skillCd[player] = skillCd[player] or {}
		skillCd[player][GEAR3_CD] = os.clock() + g.cd
	end
	return g ~= nil
end
Combat.Gear3End = gear3End

function Combat.ClearBuffs(player)
	buffs[player] = nil
	player:SetAttribute("Buffs", "")
	player:SetAttribute("PumpUntil", nil)
	gear3End(player)
end

-- v0.25.69 Bounce Pump Up (owner): while pumped every Bounce move is faster (skill `pumped` table overrides its fields)
-- 0.1.366 Gear 2 (owner): startup -30% (strikes at 0.7 of the time, clips 1/0.7 faster), cooldowns -30%
local PUMP_SPEED = 1 / BounceCfg.Gear2.Startup -- clips play this much faster, strikes land that much sooner
local PUMP_CD = BounceCfg.Gear2.Cooldown
function Combat.Pumped(player)
	return Combat.HasBuff(player, "F_GearUp")
end

local function syncBuffAttr(player)
	local ids = {}
	for _, b in ipairs(buffs[player] or {}) do
		table.insert(ids, b.id)
	end
	player:SetAttribute("Buffs", table.concat(ids, ","))
end

function Combat.AddBuff(player, id, stats, duration)
	buffs[player] = buffs[player] or {}
	local list = buffs[player]
	for i = #list, 1, -1 do
		if list[i].id == id then
			table.remove(list, i)
		end
	end
	table.insert(list, { id = id, stats = stats, expires = os.clock() + duration })
	syncBuffAttr(player)
	R.PlayerService.Recompute(player)
end

-- 0.1.85: end every Bounce Gear (Pump Up = Gear 2, Gear 3, Gear 4): the wheel's "Base" slice and a new Gear
function Combat.GearOff(player)
	local list = buffs[player]
	if list then
		for i = #list, 1, -1 do
			if list[i].id == "F_GearUp" or list[i].id == "F_Gear3" or list[i].id == "F_Gear4" then
				table.remove(list, i)
			end
		end
		syncBuffAttr(player)
		R.PlayerService.Recompute(player)
	end
	player:SetAttribute("PumpUntil", nil)
	gear3End(player) -- 0.1.366: the balloon deflates too
end

-- 0.1.366: the giant (Gear 3 air transfer) version of a Bounce move: bigger box / path, harder, flung further, and
-- the inflation phase (its giant clip, Gear3.Anims) before the smash; nil when not inflated. No side effects: the
-- cast calls Combat.Gear3Consume once it really goes off (the limb takes the air, the torso deflates).
function Combat.Gear3Consume(player)
	if gear3End(player) then
		Combat.RemoveBuff(player, "F_Gear3")
	end
end
function Combat.Gear3Shape(player, skill)
	if skill.fruit ~= "Bounce" or not BounceCfg.MoveKey[skill.id] or not gear3[player] then
		return nil
	end
	local G = BounceCfg.Gear3.Giant
	local over = {
		width = (skill.width or (skill.kind == "Melee" and HitboxCfg.MeleeWidth or HitboxCfg.ProjectileWidth)) * G.Width,
		range = (skill.range or 10) * G.Range,
		knockDist = (skill.knockDist or 8) * G.Knock,
		knockPower = (skill.knockPower or 2) * 1.3,
		splash = skill.splash and skill.splash * 1.5 or nil,
		line = skill.line and skill.line * G.Width or nil,
		height = (skill.height or HitboxCfg.SkillHeight) * 1.4,
		anim = BounceCfg.Gear3.Anims[skill.id] or skill.anim,
		giant = true,
	}
	if skill.hold then
		local h = table.clone(type(skill.hold) == "table" and skill.hold or {})
		h.dmg = (h.dmg or 0.3) * G.Dmg
		over.hold = h
	end
	return setmetatable(over, { __index = skill })
end

-- true while the buff `id` is running on the player (Balloon Body bounces blows back, v0.25.66)
function Combat.RemoveBuff(player, id)
	local list = buffs[player]
	for i = #(list or {}), 1, -1 do
		if list[i].id == id then
			table.remove(list, i)
		end
	end
	syncBuffAttr(player)
	R.PlayerService.Recompute(player)
end

function Combat.HasBuff(player, id)
	local now = os.clock()
	for _, b in ipairs(buffs[player] or {}) do
		if b.id == id and b.expires > now then
			return true
		end
	end
	return false
end

-- remake M4: wash off the bad effects (any buff with a negative stat). Players have no poison / fire / bleed yet:
-- those come with R5 and should hook in here (Miracle Mist, the later Antidote).
function Combat.Cleanse(player)
	R.StatusService.Cure(player) -- N1 (0.1.263): Burn / Poison / Bleed / Blind go too
	local list = buffs[player]
	if not list then
		return
	end
	local changed = false
	for i = #list, 1, -1 do
		for _, v in pairs(list[i].stats) do
			if type(v) == "number" and v < 0 then
				table.remove(list, i)
				changed = true
				break
			end
		end
	end
	if changed then
		syncBuffAttr(player)
		R.PlayerService.Recompute(player)
	end
end

local function weaponType(player)
	-- equipped weapon, else the class's own style (Modules/WeaponInfo, shared with the client)
	return WeaponInfo.TypeOf(R.DataService.Get(player))
end

-- 0.1.207 hotbar: empty hands (key put away) or a tool in hand (map, bottle) = no attacks, no combat skills
local function emptyHands(player)
	local p = R.DataService.Get(player)
	return p ~= nil and not Hotbar.Fights(p)
end

local function alive(player)
	local hum = R.PlayerService.Humanoid(player)
	return hum and hum.Health > 0 and not R.KnockdownService.IsDowned(player)
end

-- 0.1.436: hit-stunned (HitStunService), carrying a downed player or in an execution (ExecuteService) = no attacks,
-- skills or dashes. Blocking / parrying stays allowed.
local function busy(player)
	local char = player.Character
	return R.HitStunService.Stunned(player) or (char ~= nil and (char:GetAttribute("Carrying") ~= nil or char:GetAttribute("Executing") ~= nil))
end
Combat.Busy = busy

-- ===== Damage to players =====
local castCount = setmetatable({}, { __mode = "k" }) -- player -> skills cast (talent free cast)
local cheatReady = setmetatable({}, { __mode = "k" }) -- player -> os.clock() when the talent cheat-death is back
-- 0.1.237 hit feedback: the Damage FX names the attacker (by = its model / character, src = a PvP attacker's UserId) so
-- clients put the hit spark on the side it came from, cut a sword slash through the victim and shake the attacker
local function hurtFX(player, root, amount, info)
	local killer = info and info.killer
	return {
		pos = root.Position + Vector3.new(0, 3, 0), amount = amount, crit = info and info.crit, toPlayer = true, char = player.Character,
		by = (info and info.by) or (killer and killer.Character) or nil,
		cut = info and info.cut or nil, -- a bladed monster (cutlass, claws, axe, trident): the victim gets the slash line
		src = killer and killer ~= player and killer.UserId or nil,
		kind = info and info.kind or nil, -- N1 (0.1.263): a status tick (burn / poison / bleed) colors the number
	}
end
function Combat.DamagePlayer(player, amount, info)
	local hum = R.PlayerService.Humanoid(player)
	local root = R.PlayerService.Root(player)
	if not hum or hum.Health <= 0 or not root then
		return
	end
	if player:GetAttribute("Invulnerable") or R.KnockdownService.IsDowned(player) then
		return
	end
	if amount > 0 and info and (info.by or info.killer) then
		R.ExecuteService.OnHurt(player) -- 0.1.436: a blow on an executor breaks the execution
	end
	-- Ships v3 N7 Cover Me: a Devoted follower near you takes a monster's / a player's blow instead
	if info and (info.by or info.killer) and amount > 0 and R.RecruitService.CoverMe(player, amount) then
		return
	end
	if info and info.killer and info.killer ~= player then
		R.PvPService.NoteDamage(info.killer, player) -- 0.1.136: keeps both in PvP combat (a PvP OFF waits for it)
	end
	-- v0.25.14: a lethal monster hit knocks you DOWN (KnockdownService); PvP (info.killer) still kills,
	-- v0.25.129: except a Marine with Seastone gear on a Pirate: down, so they can be cuffed (MarineService)
	local cuff = info and info.killer and (R.MarineService.CanDown(info.killer, player) or R.PvPService.DownsInstead(player, info.killer))
	-- 0.1.83 talents Second Life / Unbroken / Stubborn Pulse: a blow that would down you leaves 1 HP (cooldown per card)
	if hum.Health - amount <= 0 and hum.Health > 1 then
		local d = R.PlayerService.Derived(player)
		if d and (d.cheatDeath or 0) > 0 and os.clock() >= (cheatReady[player] or 0) then
			cheatReady[player] = os.clock() + TalentsCfg.CheatDeathCd / d.cheatDeath
			amount = hum.Health - 1
			Net.FX("Miss", { pos = root.Position + Vector3.new(0, 4, 0), text = "UNBROKEN!" }, root.Position, 200)
		end
	end
	-- C3 Tutorial (Config/Tutorial): no death until the training's final test is won; HP stops at 1
	if hum.Health - amount <= 0 and player:GetAttribute("TutorialSafe") and R.TutorialService and R.TutorialService.Safe(player) then
		amount = math.max(0, hum.Health - 1)
		if os.clock() - (lastHurt[player] or 0) > 2 then
			Net.FX("Miss", { pos = root.Position + Vector3.new(0, 4, 0), text = "HANG ON!" }, root.Position, 200)
		end
	end
	if hum.Health - amount <= 0 and (cuff or not (info and info.killer)) and GameConfig.Knockdown.Enabled then
		Net.FX("Damage", hurtFX(player, root, amount, info), root.Position, 200)
		R.KnockdownService.Down(player)
		if info and info.killer then
			pcall(R.BountyService.OnDowned, player, info.killer) -- R4: a hunter's takedown collects the notice
			pcall(R.PvPService.OnDefeated, player, info.killer) -- 0.1.434: beaten by a player = their PvP goes OFF
		end
		return
	end
	hum.Health = math.max(0, hum.Health - amount)
	lastHurt[player] = os.clock()
	Net.FX("Damage", hurtFX(player, root, amount, info), root.Position, 200)
	if hum.Health <= 0 and info and info.killer then
		R.PvPService.OnPlayerKilled(player, info.killer)
	end
end

-- Monster hits player
-- v0.25.65 fruit passives (docs/Plan-Fruits-v2.md): how a monster's blows land. Gunners shoot, blades/claws/axes
-- cut, everything else is blunt. Bosses / elites with Tōki (def.toki) or Seastone weapons ignore Logia bodies.
local MonsterLooks = require(Shared.Config.MonsterLooks)
local HELD_DMG = { HeldRifle = "shot", HeldPistol = "shot", HeldCutlass = "slash", HeldClaws = "slash", HeldBattleAxe = "slash", HeldTrident = "slash",
	-- 0.1.372 story-name boss weapons (Config/StoryNames S.Looks); the long jitte stays blunt
	HeldAxeHand = "slash", HeldKnives = "slash", HeldLongClaws = "slash", HeldGreatLance = "slash", HeldSawSword = "slash" }
local function monsterDmgType(def)
	if def.dmgType then
		return def.dmgType
	end
	local look = MonsterLooks.ById[def.id]
	return look and HELD_DMG[look.held or ""] or "blunt"
end
Combat.MonsterDmgType = monsterDmgType
local LOGIA = { Blaze = true, Haze = true }
local smokeZones = {} -- v0.25.76 Smoke Screen clouds { pos, r, untilT }
local oilZones = {} -- v0.25.84 Oil Slick puddles { pos, r, untilT }: monsters on them are slowed and slip
local cageZones = {} -- 0.1.244 F6 Smoke Cage rings { pos, r, untilT, caught = { target... } }
local SlickCfg = require(Shared.Config.Fruits).SlickSkate
local function inOil(pos)
	local now = os.clock()
	for i = #oilZones, 1, -1 do
		local z = oilZones[i]
		if now > z.untilT then
			table.remove(oilZones, i)
		else
			local flat = (pos - z.pos) * Vector3.new(1, 0, 1)
			if flat.Magnitude <= z.r and math.abs(pos.Y - z.pos.Y) < 8 then
				return z
			end
		end
	end
	return nil
end
-- slow a monster to k x its own speed for `secs` (restored from its own speed, so stacking cannot freeze it)
local function slowMob(mob, k, secs)
	if not mob.hum or mob.dead then
		return
	end
	mob.hum.WalkSpeed = mob.def.moveSpeed * k
	mob.slowUntil = math.max(mob.slowUntil or 0, os.clock() + secs)
	task.delay(secs + 0.05, function()
		if mob.hum and not mob.dead and os.clock() >= (mob.slowUntil or 0) then
			mob.hum.WalkSpeed = mob.def.moveSpeed
		end
	end)
end
local channels = {} -- v0.25.79 held barriers: player -> { skill, t0, shape, radius, mult, magic }

-- a blow (monster, or a player since 0.1.220) that a held barrier stops: the Wall covers its holder's front, the Dome everyone inside it from
-- monsters outside it
local function barrierBlocksFrom(fromPos, victim)
	if not fromPos then
		return false
	end
	for holder, ch in pairs(channels) do
		local hr = R.PlayerService.Root(holder)
		if hr then
			if ch.shape == "Wall" and holder == victim then
				local to = (fromPos - hr.Position) * Vector3.new(1, 0, 1)
				local look = hr.CFrame.LookVector * Vector3.new(1, 0, 1)
				if to.Magnitude > 0.1 and look.Magnitude > 0.1 and to.Unit:Dot(look.Unit) > 0.2 then
					return true, hr.Position + look.Unit * 3
				end
			elseif ch.shape == "Dome" then
				local vr = R.PlayerService.Root(victim)
				if vr and (vr.Position - hr.Position).Magnitude <= ch.radius and (fromPos - hr.Position).Magnitude > ch.radius - 1 then
					return true, vr.Position
				end
			end
		end
	end
	return false
end
local function barrierBlocks(mob, victim)
	return barrierBlocksFrom(mob.root and mob.root.Position, victim)
end

-- true = the blow was absorbed by the victim's fruit body (Logia passes through, rubber bounces bullets back,
-- a split body lets blades through)
local function fruitBody(mob, player, mult)
	local fruit = player:GetAttribute("Fruit")
	if not fruit or (player:GetAttribute("SeastoneUntil") or 0) > os.clock() then
		return false
	end
	local root = R.PlayerService.Root(player)
	local at = root and root.Position + Vector3.new(0, 3, 0)
	local kind = monsterDmgType(mob.def)
	if LOGIA[fruit] and not mob.def.toki then
		if at then
			Net.FX("Miss", { pos = at, text = fruit == "Blaze" and "FLAME BODY" or "SMOKE BODY" }, at, 200)
		end
		return true
	elseif fruit == "Split" and kind == "slash" then
		if at then
			Net.FX("Miss", { pos = at, text = "SPLIT!" }, at, 200)
		end
		return true
	elseif fruit == "Bounce" and (kind == "shot" or (kind == "blunt" and not mob.def.isBoss and (Combat.HasBuff(player, "F_Gear3") or BounceCfg.Gear3Inflated(player)))) then
		-- the bullet bounces off the rubber and flies back at the shooter; puffed up (Gear 3 balloon body, 0.1.366; was Balloon Body v0.25.66) blunt
		-- blows from any side bounce back too (bosses hit too hard to bounce)
		local back = math.max(1, math.floor(mob.def.atk * (mult or 1)))
		if at then
			Net.FX("Miss", { pos = at, text = "BOING!" }, at, 200)
			if kind == "shot" then
				Net.FX("Cannonball", { from = at, to = mob.root.Position, t = 0.18 }, at, 300)
			else
				Net.FX("Skill", { skill = "F_BalloonBounce", from = at, to = mob.root.Position, char = player.Character }, at, 200)
			end
		end
		task.delay(0.18, function()
			if not mob.dead then
				R.MonsterService.Damage(mob, back, player, false, "fruit")
			end
		end)
		return true
	elseif fruit == "Slick" and kind == "blunt" and not mob.def.isBoss and Combat.HasBuff(player, "F_SlipAway") then
		-- v0.25.89 Slip Away: blunt blows slide off the oiled body (blades, bullets and bosses still land)
		if at then
			Net.FX("Miss", { pos = at, text = "SLIPPED OFF" }, at, 200)
		end
		return true
	end
	return false
end

-- the skill as this player casts it: Skill Tree nodes (0.1.84), then the awake fruit Talent cards' mods (0.1.223,
-- Talents.FruitMods). Every cast path uses it (CastSkill, ChannelStart, StairsStart).
function Combat.Upgraded(p, skill)
	skill = SkillTree.Apply(skill, SkillTree.Effects(p, skill))
	local mods = TalentsCfg.FruitMods(p, skill)
	if mods then
		skill = setmetatable(mods, { __index = skill })
	end
	return skill
end

-- ===== 0.1.220 Fruits v3 F1 (docs/Plan-Fruits-v3.md): fruit bodies against players + Willpower =====
local FruitsV3 = require(Shared.Config.Fruits)
local function inSea(player)
	local hum = R.PlayerService.Humanoid(player)
	return hum ~= nil and (hum:GetState() == Enum.HumanoidStateType.Swimming or hum.FloorMaterial == Enum.Material.Water)
end
-- Armament Toki hits Element bodies. Seastone weapons (0.1.238 F5a-2, FruitService.SeastoneOf) are checked
-- in fruitBodyPvP, after the body roll, so the victim sees "SEASTONE!" exactly when it mattered.
-- 0.1.271 (owner): only while it is switched ON (J), and it also goes through the Body lines' guards (Bounce rubber
-- shrugging blunt blows / reflecting shots), except Config/Toki Toggle.Armament.KeepResist (Split still takes no slash)
local TokiToggle = require(Shared.Config.Toki).Toggle
local function tokiArmament(attacker)
	return R.TokiService.IsOn(attacker, "Armament")
end
-- "RESISTED" / "UNMOVED" over a player whose Willpower pushed a fruit power back
local function willResist(victim, text)
	local vr = R.PlayerService.Root(victim)
	if vr then
		Net.FX("WillResist", { pos = vr.Position + Vector3.new(0, 4, 0), text = text, char = victim.Character }, vr.Position, 200)
	end
end
-- a player's blow on another player: nil = it lands; "block" = a held barrier stopped it; "body" = the victim's fruit
-- body took it (Element passes through, Body lines shrug off their own blow type); "reflect" = a rubber body sent a
-- shot back. Chance by FruitsV3.BodyChance (the victim's FRU against the attacker's WIL); Seastone-sealed = nothing.
local function fruitBodyPvP(attacker, victim, dtype, ad, vd)
	local aroot, vroot = R.PlayerService.Root(attacker), R.PlayerService.Root(victim)
	local at = vroot and vroot.Position + Vector3.new(0, 3, 0)
	local blocked, bat = barrierBlocksFrom(aroot and aroot.Position, victim)
	if blocked then
		Net.FX("Miss", { pos = bat + Vector3.new(0, 3, 0), text = "BLOCKED" }, bat, 200)
		Net.FX("Skill", { skill = "F_BarrierBlock", from = bat, to = aroot.Position }, bat, 200)
		return "block"
	end
	local fruit = victim:GetAttribute("Fruit")
	local f = fruit and FruitsV3.ById[fruit]
	if not f or (victim:GetAttribute("SeastoneUntil") or 0) > os.clock() then
		return nil
	end
	local guard
	local armPierce = false -- 0.1.271: the body would have taken it, but the blow is coated in Armament
	if f.line == "Element" then
		guard = not inSea(victim)
		armPierce = guard and tokiArmament(attacker)
	else
		local g = FruitsV3.BodyGuard[fruit]
		guard = g ~= nil and (g[dtype] == true or (dtype == "Blunt" and g.BluntBuff ~= nil and Combat.HasBuff(victim, g.BluntBuff)))
		local keep = TokiToggle.Armament.KeepResist[fruit]
		armPierce = guard and tokiArmament(attacker) and not (keep and keep[dtype])
	end
	-- 0.1.223 cards Second Skin / Formless; 0.1.234 Fruit Breaker (Sea's Favor) halves it, Clear Mind lifts the WIL
	local bodyChance = (FruitsV3.BodyChance(vd.FRU, (ad.WIL or 0) * (1 + (ad.clearMind or 0))) + (vd.fruitBody or 0)) * (1 - (ad.fruitBreaker or 0))
	if not guard or math.random() >= bodyChance then
		return nil
	end
	if armPierce then
		willResist(victim, "ARMAMENT!")
		return nil
	end
	-- 0.1.238 F5a-2: the Seastone Jitte passes every fruit body, a Seastone Edge the Logia ones
	local ss = R.FruitService.SeastoneOf(attacker)
	if ss.pierce or (ss.edge and f.line == "Element") then
		willResist(victim, "SEASTONE!")
		return nil
	end
	if at then
		local text = (fruit == "Blaze" and "FLAME BODY") or (fruit == "Haze" and "SMOKE BODY") or (fruit == "Split" and "SPLIT!")
			or (fruit == "Bounce" and "BOING!") or (fruit == "Slick" and "SLIPPED OFF") or "MISS"
		Net.FX("Miss", { pos = at, text = text }, at, 200)
		if fruit == "Bounce" and dtype == "Pierce" and aroot then
			Net.FX("Cannonball", { from = at, to = aroot.Position, t = 0.18 }, at, 300)
			return "reflect"
		end
	end
	return "body"
end
-- a fruit's control power (knock / pull / slow) on a player, after the victim's Willpower: 0 = unmoved
local function fruitControl(attacker, victim)
	local ad, vd = R.PlayerService.Derived(attacker), R.PlayerService.Derived(victim)
	local k = FruitsV3.WillControl(vd and (vd.WIL or 0) * (1 + (vd.clearMind or 0)), ad and ad.FRU) -- 0.1.234 Clear Mind
	if k <= 0 then
		willResist(victim, "UNMOVED")
	elseif k < 1 - FruitsV3.Will.ShowAt then
		willResist(victim, "RESISTED")
	end
	return k
end
Combat.FruitControl = fruitControl

-- ===== 0.1.244 Fruits v3 F6 (Mastery 75 moves) =====
-- Prism Lance: a small clear barrier wall standing where the lance stopped, facing back along its flight. Solid (it
-- blocks walking monsters and players alike), gone after `secs`.
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Include
local function barrierWall(at, dir, secs)
	local folder = workspace:FindFirstChild("FruitWalls")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "FruitWalls"
		folder.Parent = workspace
	end
	local scenery = {}
	for _, n in ipairs({ "World", "Handmade", "VoxelTerrainTest" }) do
		table.insert(scenery, workspace:FindFirstChild(n))
	end
	wallParams.FilterDescendantsInstances = scenery
	local hit = workspace:Raycast(at + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), wallParams)
	local floorY = hit and hit.Position.Y or at.Y - 2.5
	dir = (dir * Vector3.new(1, 0, 1)).Magnitude > 0.1 and (dir * Vector3.new(1, 0, 1)).Unit or Vector3.new(0, 0, -1)
	local base = Vector3.new(at.X, floorY, at.Z)
	local w = Instance.new("Part")
	w.Name = "PrismWall"
	w.Anchored = true
	w.CanCollide = true
	w.CanQuery = false
	w.CanTouch = false
	w.CastShadow = false
	w.Material = Enum.Material.Glass
	w.Color = Color3.fromRGB(150, 235, 255)
	w.Transparency = 0.45
	w.Size = Vector3.new(10, 7, 1.2)
	w.CFrame = CFrame.lookAt(base + Vector3.new(0, 3.5, 0), base + Vector3.new(0, 3.5, 0) - dir)
	w:SetAttribute("BarrierWall", true)
	w.Parent = folder
	task.delay(secs, function()
		if w.Parent then
			w.CanCollide = false
			game:GetService("TweenService"):Create(w, TweenInfo.new(0.4), { Transparency = 1 }):Play()
			task.delay(0.45, function()
				w:Destroy()
			end)
		end
	end)
	return w
end
-- Sky Hurl: lift a target `height` studs and slam it down (the second hit of the skill lands on the slam). Monsters
-- through MonsterService.Hurl (bosses too heavy); players by their Willpower (fruitControl)
local function hurl(attacker, t, height, at)
	task.delay(at, function()
		if t.mob then
			R.MonsterService.Hurl(t.mob, height)
		elseif t.player and alive(t.player) then
			local k = fruitControl(attacker, t.player)
			if k > 0 then
				Net.Push(t.player, "Knock", { dir = Vector3.new(0, 1, 0), power = 62 * k })
				task.delay(0.6, function()
					if alive(t.player) then
						Net.Push(t.player, "Knock", { dir = Vector3.new(0, -1, 0), power = 120 })
					end
				end)
			end
		end
	end)
end

-- opts (U2 MobTactics): breaks = a guard-break blow (GuardService.Check)
function Combat.MonsterHit(mob, player, mult, opts)
	if R.KnockdownService.IsDowned(player) then
		R.KnockdownService.TryExecute(mob, player)
		return
	end
	local d = R.PlayerService.Derived(player)
	if not d then
		return
	end
	if fruitBody(mob, player, mult) then
		return
	end
	do
		local blocked, at = barrierBlocks(mob, player)
		if blocked then
			Net.FX("Miss", { pos = at + Vector3.new(0, 3, 0), text = "BLOCKED" }, at, 200)
			Net.FX("Skill", { skill = "F_BarrierBlock", from = at, to = mob.root.Position }, at, 200)
			return
		end
	end
	-- 0.1.103 boss weapon skills: Iron Wall sends shots back, Glasses Push catches the next melee blow and counters
	if mob.root and not mob.dead then
		local ranged = (mob.def.attackRange or 0) > 15
		local wall = ranged and ClassesCfg.SkillById.W_IronWall
		local glasses = not ranged and not (opts and opts.unparryable) and ClassesCfg.SkillById.W_GlassesPush
		local proot = R.PlayerService.Root(player)
		if proot and wall and Combat.HasBuff(player, wall.id) then
			local back = math.max(1, math.floor(Formulas.Damage(mob.def.atk, 0, (mult or 1) * wall.reflect, 0)))
			Net.FX("Guard", { kind = "block", pos = proot.Position + Vector3.new(0, 1.5, 0) }, proot.Position, 200)
			Net.FX("Miss", { pos = proot.Position + Vector3.new(0, 3, 0), text = "REFLECTED" }, proot.Position, 200)
			Net.FX("Reflect", { from = proot.Position + Vector3.new(0, 1.5, 0), to = mob.root.Position }, proot.Position, 200)
			task.delay(0.25, function()
				if not mob.dead then
					R.MonsterService.Damage(mob, back, player, false, "blunt")
				end
			end)
			return
		elseif proot and glasses and Combat.HasBuff(player, glasses.id) then
			Combat.RemoveBuff(player, glasses.id) -- one blow per stance
			local amount = math.max(1, math.floor(Formulas.Damage(d.atk, 0, glasses.counter, 100))) -- always a crit (x1.5), no DEF
			Net.FX("Guard", { kind = "parry", pos = proot.Position + Vector3.new(0, 1.5, 0), char = player.Character }, proot.Position, 200)
			Net.FX("Miss", { pos = proot.Position + Vector3.new(0, 3, 0), text = "COUNTER!" }, proot.Position, 200)
			R.TokiService.Gain(player, "Observation", require(Shared.Config.Toki).Mastery.Gain.ObservationCounter) -- F9
			R.MonsterService.Stun(mob, mob.def.isBoss and glasses.counterStun * 0.4 or glasses.counterStun)
			R.MonsterService.Damage(mob, amount, player, true, "slash")
			return "parry"
		end
	end
	-- v0.25.76 Smoke Screen: a monster blinded by the cloud swings at nothing half the time
	if mob.root and #smokeZones > 0 then
		local now = os.clock()
		for i = #smokeZones, 1, -1 do
			local z = smokeZones[i]
			if now > z.untilT then
				table.remove(smokeZones, i)
			elseif (mob.root.Position - z.pos).Magnitude <= z.r and math.random() < 0.5 then
				local root = R.PlayerService.Root(player)
				if root then
					Net.FX("Miss", { pos = root.Position + Vector3.new(0, 3, 0), text = "LOST IN SMOKE" }, root.Position, 150)
				end
				return
			end
		end
	end
	-- v0.25.84 Oil Slick: a monster standing in the oil loses its footing on some of its own swings
	if mob.root and #oilZones > 0 and inOil(mob.root.Position) and math.random() < SlickCfg.OilSlip then
		Net.FX("Miss", { pos = mob.root.Position + Vector3.new(0, 3, 0), text = "SLIPPED!" }, mob.root.Position, 150)
		return
	end
	-- 0.1.87 (owner: skill, not dice): no random misses. A blow misses only when it is dodged (dash i-frames) or
	-- the player is out of reach on the strike frame (checked by MonsterService before calling this)
	local crit = mob.def.critChance and math.random() < mob.def.critChance
	-- remake: no class type matchup any more (damage types only change what players deal to monsters)
	local dmg = Formulas.Damage(mob.def.atk, d.def, (mult or 1) * (crit and 1.5 or 1), mob.def.isBoss and 5 or 1)
	-- remake R1: dash i-frames, Block (front, x0.3 + posture) and Parry (the monster is dazed) come first
	local guarded, gk = R.GuardService.Check(player, mob.root and mob.root.Position, dmg, { boss = mob.def.isBoss, breaks = opts and opts.breaks, unparryable = opts and opts.unparryable })
	if gk == "parry" then
		R.MonsterService.Stun(mob, mob.def.isBoss and GameConfig.Guard.ParryStunBoss or GameConfig.Guard.ParryStun)
		R.MonsterService.Tac.OnParried(mob, player) -- U2: enough parries and the monsters start to feint
		R.MonsterService.AddStance(mob, GameConfig.Stance.Parried, player) -- 0.1.87: a parry rocks its stance
		if (d.parryHeal or 0) > 0 then
			Combat.HealPlayer(player, (R.PlayerService.Humanoid(player) or { MaxHealth = 0 }).MaxHealth * d.parryHeal)
		end
		R.LegendService.Event(player, "Parry", mob.def.id) -- U1 Legends: parry streaks
		return "parry" -- C3 BossMoves: reflect / Unique Scenario hooks
	elseif not guarded then
		return
	end
	local raw = dmg
	dmg = guarded
	Combat.DamagePlayer(player, dmg, { crit = crit or nil, by = mob.model, cut = monsterDmgType(mob.def) == "slash" or nil })
	mob.hurt = mob.hurt or {} -- U1 Legends: a "flawless" kill needs this monster to never hurt you
	mob.hurt[player] = true
	R.LegendService.Event(player, "Hit", mob.def.id)
	if gk == "block" then
		-- 0.1.83 talents Thornhide / Living Fortress / Bastion Oath: part of the blocked blow goes back
		if (d.reflectBlock or 0) > 0 and not mob.dead then
			R.MonsterService.Damage(mob, math.max(1, math.floor(raw * d.reflectBlock)), player, false, "slash")
		end
		return -- a blocked blow never stuns or shoves
	end
	if alive(player) then
		R.HitStunService.Player(player, "mob") -- 0.1.436: a short hit-stun (shorter than a PvP one)
	end
	R.StatusService.FromMonster(mob, player) -- N1 (0.1.263): claws bleed, rot poisons, fire burns, ink blinds
	-- INT monsters can stun (the client freezes movement for a moment)
	if mob.def.stunChance and math.random() < mob.def.stunChance and not R.KnockdownService.IsDowned(player) then
		local root = R.PlayerService.Root(player)
		if root then
			Net.FX("Miss", { pos = root.Position + Vector3.new(0, 3, 0), text = "STUNNED!" }, root.Position, 200)
		end
		Net.Push(player, "Stun", { seconds = 1 })
	end
	-- v0.25.17 (owner): boss blows and special attacks shove you away from the attacker (on the ground or in the air)
	local proot = R.PlayerService.Root(player)
	if proot and mob.root and (mob.def.isBoss or (mult or 1) >= 1.3) and not R.KnockdownService.IsDowned(player) then
		local away = (proot.Position - mob.root.Position) * Vector3.new(1, 0, 1)
		Net.Push(player, "Knock", { dir = away.Magnitude > 0.1 and away.Unit or proot.CFrame.LookVector * -1, power = mob.def.isBoss and 55 or 32 })
	end
end

-- ===== target helpers =====
-- Returns { kind="mob", mob=... } or { kind="player", player=... }
local function resolveTarget(attacker, inst)
	if typeof(inst) ~= "Instance" then
		return nil
	end
	local mob = R.MonsterService.FromInstance(inst)
	if mob and not mob.dead then
		return { kind = "mob", mob = mob, pos = mob.root.Position, model = mob.model }
	end
	local model = inst:IsA("Model") and inst or inst:FindFirstAncestorOfClass("Model")
	local pl = model and Players:GetPlayerFromCharacter(model)
	if pl and pl ~= attacker and alive(pl) and R.PvPService.CanFight(attacker, pl) then
		return { kind = "player", player = pl, pos = R.PlayerService.Root(pl).Position, model = pl.Character }
	end
	-- v0.25.42 (owner): NPC hulls can be beaten apart by hand too, not only with cannons
	local ship = R.ShipService.NpcShipOf(inst)
	if ship then
		return { kind = "ship", ship = ship, pos = inst:IsA("BasePart") and inst.Position or ship.root.Position, model = ship.model }
	end
	return nil
end

-- damage over time: `ticks` hits of `perTick`, 0.6 s apart (burn / poison); a fresh one replaces the old of the same kind
local dots = setmetatable({}, { __mode = "k" }) -- mob -> { [kind] = token }
local function applyDot(attacker, mob, kind, perTick, ticks)
	local ad = R.PlayerService.Derived(attacker)
	if ad and (ad.dotPct or 0) > 0 then
		perTick = math.floor(perTick * (1 + ad.dotPct)) -- 0.1.83 talents (Bloodtide)
	end
	mob.dotBy = mob.dotBy or {}
	mob.dotBy[attacker] = math.max(mob.dotBy[attacker] or 0, os.clock() + ticks * 0.6) -- Open Veins reads it
	dots[mob] = dots[mob] or {}
	local token = (dots[mob][kind] or 0) + 1
	dots[mob][kind] = token
	-- v0.25.80 (owner): you SEE it burn / sicken (flames or green fumes on the body for the whole dot)
	if mob.model and mob.root then
		Net.FX("Burning", { model = mob.model, kind = kind, seconds = ticks * 0.6 + 0.2 }, mob.root.Position, 250)
	end
	task.spawn(function()
		for _ = 1, ticks do
			task.wait(0.6)
			if mob.dead or dots[mob][kind] ~= token then
				return
			end
			R.MonsterService.Damage(mob, math.max(1, perTick), attacker.Parent and attacker or nil, false, kind)
		end
	end)
end

-- the element a fruit's skills hit with (colors the numbers; Blaze also burns)
local FRUIT_ELEMENT = { Blaze = "fire", Haze = "smoke", Ward = "barrier", Split = "slash", Slick = "slick", Bounce = "rubber" }

-- ===== Talent v2 (0.1.83, Config/Talents header) =====
local trophies = setmetatable({}, { __mode = "k" }) -- player -> { expiry times } (Trophy Wall)
local hitCount = setmetatable({}, { __mode = "k" }) -- player -> hits landed (Flurry Engine)
function Combat.AddTrophy(player)
	local list = trophies[player] or {}
	trophies[player] = list
	table.insert(list, os.clock() + TalentsCfg.TrophyTime)
	while #list > TalentsCfg.TrophyMax do
		table.remove(list, 1)
	end
end
local function trophyStacks(player)
	local list, now = trophies[player], os.clock()
	if not list then
		return 0
	end
	for i = #list, 1, -1 do
		if list[i] < now then
			table.remove(list, i)
		end
	end
	return #list
end
-- damage multiplier from the attacker's talents against this monster (first hit, mark, execute, stronger, DoT on it,
-- fleeing / surrendering, Trophy Wall)
local function talentMult(attacker, d, mob)
	local k = 1
	mob.hitBy = mob.hitBy or {}
	local first = not mob.hitBy[attacker]
	local now = os.clock()
	if first then
		mob.hitBy[attacker] = true
		k += d.firstHit or 0
		if (d.mark or 0) > 0 then
			mob.markBy = mob.markBy or {}
			mob.markBy[attacker] = now + 6
		end
	elseif mob.markBy and (mob.markBy[attacker] or 0) > now then
		k += d.mark or 0
	end
	if (d.execute or 0) > 0 and mob.hp < mob.maxHp * 0.2 then
		k += d.execute
	end
	local p = R.PlayerService.Profile(attacker)
	if (d.vsStronger or 0) > 0 and p and (mob.def.level or 0) > (p.baseLevel or 1) then
		k += d.vsStronger
	end
	if (d.openVeins or 0) > 0 and mob.dotBy and (mob.dotBy[attacker] or 0) > now then
		k += d.openVeins
	end
	if (d.noMercy or 0) > 0 and (mob.state == "surrender" or mob.state == "flee") then
		k += d.noMercy
	end
	if (d.trophy or 0) > 0 then
		k += d.trophy * trophyStacks(attacker)
	end
	return k
end
-- after a landed hit: Flurry Engine (every 5th hit strikes twice), boss slows (Snare Line / Ground Shaker)
local function talentAfterHit(attacker, d, mob, dmg, isCrit, element, match)
	if (d.twinHit or 0) > 0 then
		hitCount[attacker] = (hitCount[attacker] or 0) + 1
		if hitCount[attacker] % 5 == 0 then
			task.delay(0.12, function()
				if not mob.dead and attacker.Parent then
					R.MonsterService.Damage(mob, dmg, attacker, isCrit, element, match)
				end
			end)
		end
	end
	if (d.bossSlow or 0) > 0 and mob.def.isBoss and not mob.dead then
		slowMob(mob, 1 - math.min(0.5, d.bossSlow), 2)
	end
end

-- opts: critBonus, ignoreDef, slow, splash (ammo), element (number color), dot = { kind, pct, ticks }
local SHIP_HIT = 0.6
local function hitTarget(attacker, target, mult, magic, opts)
	local d = R.PlayerService.Derived(attacker)
	if not d then
		return
	end
	opts = opts or {}
	if R.TokiService.IsOn(attacker, "Armament") then
		mult *= 1 + TokiToggle.Armament.DamageBonus -- 0.1.271: a coated blow hits harder
	end
	-- N1 (0.1.263): Blind (Haze smoke, ink, mist) = 30% of your blows miss
	if target.kind ~= "ship" and R.StatusService.Misses(attacker) then
		local tp = target.pos or (target.mob and target.mob.root and target.mob.root.Position)
		if tp then
			Net.FX("Miss", { pos = tp + Vector3.new(0, 3, 0), text = "MISS" }, tp, 200)
		end
		return
	end
	local crit = (d.crit or 0) + (opts.critBonus or 0)
	local atk = (magic == "fruit" and d.fruitAtk) or (magic and d.matk) or d.atk
	local spell = magic == true -- magic weapons: never miss, half DEF, no crits (fruit hits play like blows)
	if target.kind == "ship" then
		-- hulls shrug off most of a blow (they have ship HP); crits still count
		local dmg = atk * mult * SHIP_HIT * (math.random() * 100 < crit and 1.5 or 1) * (1 + (d.shipHitMult or 0)) -- R3 Hull Breaker
		-- Ships v3 N2: slashes (Split fruit, Slash skills) cut the rigging x2 and the hull only x0.5
		local slash = opts.element == "slash" or opts.dtype == "Slash"
		local SD = require(Shared.Modules.ShipDamage)
		R.ShipService.DamageShip(target.ship, math.max(1, math.floor(dmg * (slash and SD.Mult("Slash", "Hull") or 1))), nil, attacker)
		if slash then
			R.ShipService.PartHit(target.ship, target.pos or target.ship.root.Position, dmg, "Slash", attacker)
		end
		return
	end
	if target.kind == "mob" then
		local mob = target.mob
		-- 0.1.87: no random misses (a blow in reach always lands); a staggered monster takes more
		local bonus = 1
		if mob.staggerUntil and os.clock() < mob.staggerUntil then
			bonus *= GameConfig.Stance.StaggerDmg
		end
		if mob.def.isBoss then
			bonus += d.dmgVsBoss
		end
		if mob.def.style and mob.def.style.shape == "fishman" then
			bonus += d.dmgVsSeafolk
		end
		-- remake: damage types (Config/DamageTypes). Fruit hits are Element, everything else follows the weapon.
		local dtype = opts.dtype or (magic == "fruit" and "Element") or DamageTypes.OfWeapon(weaponType(attacker))
		local typeK, match = DamageTypes.Mult(dtype, mob.def.id)
		bonus *= typeK * R.OriginService.DamageMult(R.PlayerService.Profile(attacker)) -- remake R2 Origin (Relic Seeker)
		-- remake R3 talents: damage-type cards, Last Stand under 30% HP
		bonus *= 1 + ((d.dmgType and d.dmgType[dtype]) or 0)
		if (d.lastStand or 0) > 0 then
			local ahum = R.PlayerService.Humanoid(attacker)
			if ahum and ahum.Health < ahum.MaxHealth * 0.3 then
				bonus *= 1 + d.lastStand
			end
		end
		bonus *= talentMult(attacker, d, mob)
		local mdef = opts.ignoreDef and 0 or (spell and mob.def.def * 0.5 or mob.def.def)
		local dmg, isCrit = Formulas.Damage(atk, mdef, mult * bonus, spell and 0 or crit)
		if isCrit and (d.killshot or 0) > 0 and mob.hp < mob.maxHp * 0.3 then
			dmg = math.floor(dmg * (1 + d.killshot)) -- Killshot / One Breath Cut
		end
		if opts.split and not mob.def.isBoss then
			local ar = R.PlayerService.Root(attacker)
			mob.splitKill = opts.split
			mob.splitDir = ar and (mob.root.Position - ar.Position) * Vector3.new(1, 0, 1) or nil
		else
			mob.splitKill = nil
		end
		-- remake R6: a humanoid holding its guard takes a front blow at Block.Mult (heavy hits break the guard)
		local guarded
		dmg, guarded = R.MonsterService.Guard(mob, attacker, dmg, (opts.knockPower or 0) >= 2)
		if guarded == "deflect" or guarded == "dodge" then
			R.MonsterService.Provoke(mob, attacker) -- U2: swatted a ranged hit away (Deflect) / hopped out of it (Dodge)
			return
		end
		R.MonsterService.Damage(mob, dmg, attacker, isCrit, opts.element, match)
		if opts.shot then
			-- 0.1.246 (owner): the shooter's hit marker, sent only to them and only once the server says the shot landed
			Net.Push(attacker, "HitMarker", { crit = isCrit or nil, kill = (mob.dead or mob.hp <= 0) or nil, blocked = guarded and true or nil, pos = mob.root.Position })
			if opts.musket then
				R.MasteryService.Add(attacker, "Gunner", MasteryCfg.Gain.MusketHit or 0)
			end
		end
		if magic == "fruit" then
			-- 0.1.221 Fruits v3 F2: Mastery EXP from hits that land (bosses x2, much weaker monsters x1/4)
			local ap = R.PlayerService.Profile(attacker)
			R.FruitService.OnHit(attacker, mob.def.isBoss and "boss" or "mob", ((ap and ap.baseLevel) or 1) - (mob.def.level or 1))
		end
		R.MonsterService.AddStance(mob, nil, attacker, dmg, opts) -- 0.1.87: every hit wears its stance down
		if not guarded and not mob.dead then
			R.HitStunService.Mob(mob, attacker) -- 0.1.436: a short flinch (diminishing, poise break)
		end
		R.PetService.OnOwnerHit(attacker, mob)
		talentAfterHit(attacker, d, mob, dmg, isCrit, opts.element, match)
		-- knockback on the hits that should feel heavy (combo finisher, Heavy Attack, strong skills; crits a little)
		local knock = not guarded and (opts.knock or (isCrit and 2.5 or nil))
		local bossCC = (magic == "fruit" and mob.def.isBoss) and FruitsV3.Will.BossCC or 1 -- 0.1.220: bosses shrug off half
		if knock and bossCC < 1 then
			knock *= bossCC
		end
		if knock and not mob.dead then
			local aroot = R.PlayerService.Root(attacker)
			if aroot then
				R.MonsterService.Knockback(mob, opts.knockFrom or aroot.Position, knock, opts.knockPower or (isCrit and 1 or 1))
			end
		end
		if opts.dot and not mob.dead then
			applyDot(attacker, mob, opts.dot[1], math.floor(dmg * opts.dot[2]), opts.dot[3])
		elseif (d.bleedOnHit or 0) > 0 and not mob.dead and math.random() < d.bleedOnHit then
			applyDot(attacker, mob, "bleed", math.max(1, math.floor(dmg * 0.12)), 5) -- talents Serrated / Hemorrhage...
		elseif (d.burnKick or 0) > 0 and not mob.dead and weaponType(attacker) == "Shoes" and math.random() < d.burnKick then
			applyDot(attacker, mob, "burn", math.max(1, math.floor(dmg * 0.15)), 3) -- R3 talent Ember Kick
		end
		if opts.stun and not mob.dead and not mob.def.isBoss then
			-- v0.25.77 dazed (Smoke Pellet): frozen in place for opts.stun seconds
			R.MonsterService.Stun(mob, opts.stun)
		end
		if opts.slow and mob.hum and not mob.dead then
			slowMob(mob, opts.slow, 2 * bossCC) -- frost / dazed: slowed for 2 s
		end
		if opts.splash then
			-- blast: everyone else nearby takes half (no chain explosions)
			for _, other in ipairs(R.MonsterService.InRadius(mob.root.Position, opts.splash)) do
				if other ~= mob and not other.dead then
					hitTarget(attacker, { kind = "mob", mob = other, pos = other.root.Position, model = other.model }, mult * 0.5, magic, { critBonus = opts.critBonus, element = "fire" })
				end
			end
		end
	elseif target.kind == "player" then
		local td = R.PlayerService.Derived(target.player)
		if not td then
			return
		end
		R.FruitService.TrySeastone(attacker, target.player)
		R.RecruitService.Provoke(target.player, attacker) -- 0.1.72: their sailors fight back
		-- 0.1.220 Fruits v3 F1: the blow's type, then held barriers / the victim's fruit body
		local dtype = opts.dtype or (magic == "fruit" and "Element") or DamageTypes.OfWeapon(weaponType(attacker))
		local body = fruitBodyPvP(attacker, target.player, dtype, d, td)
		if body == "block" or body == "body" then
			return
		end
		-- PvP damage is reduced by 40% so fights last longer
		local pdef = opts.ignoreDef and 0 or (spell and td.mdef or td.def)
		local pk = 1
		local tp = R.PlayerService.Profile(target.player)
		if (d.arrestDmg or 0) > 0 and tp and (tp.bounty or 0) > 0 then
			pk += d.arrestDmg -- Arrest Warrant
		end
		if (d.noMercy or 0) > 0 and R.KnockdownService.IsDowned(target.player) then
			pk += d.noMercy -- No Mercy
		end
		local thum = R.PlayerService.Humanoid(target.player)
		if (d.execute or 0) > 0 and thum and thum.Health < thum.MaxHealth * 0.2 then
			pk += d.execute
		end
		-- 0.1.220: Willpower cuts fruit skill damage; a Body-line fruit user takes extra Element damage
		if magic == "fruit" then
			local cut = FruitsV3.WillDamageCut((td.WIL or 0) * (1 + (td.clearMind or 0)), d.FRU) -- 0.1.234 Clear Mind
			if cut > 0 then
				pk *= 1 - cut
				if cut >= FruitsV3.Will.ShowAt then
					willResist(target.player, "RESISTED")
				end
			end
		end
		do
			local vf = FruitsV3.ById[target.player:GetAttribute("Fruit") or ""]
			if vf and (d.vsFruit or 0) > 0 then
				pk *= 1 + d.vsFruit -- 0.1.234 Salt Blood (Sea's Favor)
			end
			local weak = vf and FruitsV3.LineWeakness[vf.line]
			if weak and weak[dtype] then
				pk *= 1 + weak[dtype]
			end
		end
		local dmg, isCrit = Formulas.Damage(atk, pdef, mult * 0.6 * pk, spell and 0 or crit)
		local aroot = R.PlayerService.Root(attacker)
		if body == "reflect" then
			-- rubber: the shot flies back at the shooter (half of it)
			task.delay(0.18, function()
				if alive(attacker) then
					Combat.DamagePlayer(attacker, math.max(1, math.floor(dmg * 0.5)), { killer = target.player })
				end
			end)
			return
		end
		-- remake R1: the target's dodge / block / parry (a parry stuns the attacker)
		local guarded, gk = R.GuardService.Check(target.player, aroot and aroot.Position, dmg, { attacker = attacker })
		if gk == "parry" then
			Net.Push(attacker, "Stun", { seconds = GameConfig.Guard.ParryStunPvP })
			return
		elseif not guarded then
			return
		end
		Combat.DamagePlayer(target.player, guarded, { crit = isCrit, killer = attacker })
		if gk ~= "block" and alive(target.player) then
			R.HitStunService.Player(target.player, "pvp") -- 0.1.436: they cannot run off mid-combo
		end
		if opts.shot then
			Net.Push(attacker, "HitMarker", { crit = isCrit or nil, kill = not alive(target.player) or nil, pvp = true, pos = target.pos })
		end
		if magic == "fruit" then
			R.FruitService.OnHit(attacker, "player") -- 0.1.221: Mastery EXP from landed hits
		end
		-- N1 (0.1.263): a burning / poisoned / bleeding blow, a talent bleed, Haze smoke = statuses in PvP too
		if alive(target.player) then
			local SC = require(Shared.Modules.Status)
			local sk = opts.dot and SC.FromDot[opts.dot[1] or ""]
			if sk then
				R.StatusService.Apply(target.player, sk, { src = attacker })
			elseif (d.bleedOnHit or 0) > 0 and math.random() < d.bleedOnHit then
				R.StatusService.Apply(target.player, "Bleed", { src = attacker, secs = 3 })
			end
			if opts.element == "smoke" and math.random() < SC.SmokeBlind then
				R.StatusService.Apply(target.player, "Blind", { src = attacker })
			end
		end
		-- 0.1.220: a fruit skill's shove moves players too, as far as their Willpower lets it
		if magic == "fruit" and opts.knock and alive(target.player) then
			local k = fruitControl(attacker, target.player)
			local vr = R.PlayerService.Root(target.player)
			local from = opts.knockFrom or (aroot and aroot.Position)
			if k > 0 and vr and from then
				local away = (vr.Position - from) * Vector3.new(1, 0, 1)
				Net.Push(target.player, "Knock", { dir = away.Magnitude > 0.1 and away.Unit or vr.CFrame.LookVector * -1, power = math.clamp(opts.knock * 3, 18, 60) * k })
			end
		end
	end
end

-- O3 (0.1.147-remake): a thrown bomb bursts at pos (Config/Items bomb, InventoryService UseItem): every living
-- monster within radius takes an Element hit x mult (+ burn). Returns how many it hit.
function Combat.Blast(player, pos, radius, mult, burn)
	if not alive(player) then
		return 0
	end
	local n = 0
	for _, mob in ipairs(R.MonsterService.InRadius(pos, radius)) do
		if not mob.dead then
			hitTarget(player, { kind = "mob", mob = mob, pos = mob.root.Position, model = mob.model }, mult, false, {
				dtype = "Element", element = "fire", knock = 3, knockFrom = pos, knockPower = 1.2, dot = burn and { "burn", burn[1], burn[2] } or nil,
			})
			if not mob.dead then
				R.MonsterService.Provoke(mob, player)
			end
			n += 1
		end
	end
	return n
end

-- a hit that lands on the attack animation's strike frame (damage used to land before the fist/blade got there)
local function hitLater(delay, attacker, target, mult, magic, opts)
	local swungAt = os.clock()
	task.delay(delay, function()
		if not attacker.Parent or not alive(attacker) then
			return
		end
		-- 0.1.436: hit-stunned before the strike frame = the blow never comes out (the first hit wins a trade)
		if delay > 0.02 and R.HitStunService.Since(attacker, swungAt, swungAt + math.min(delay, 0.5)) then
			return
		end
		if target.kind == "mob" and target.mob.dead then
			return
		end
		if target.kind == "ship" and target.ship.sinking then
			return
		end
		if target.kind == "player" and not alive(target.player) then
			return
		end
		-- 0.1.87: a melee blow lands only if the target is still in reach on the strike frame (stepped / dashed away = miss)
		if opts and opts.reach then
			local root = R.PlayerService.Root(attacker)
			local model = target.model or (target.mob and target.mob.model)
			local far = root and model and model.Parent and Reach.Gap(root.Position, model) > opts.reach
			if root and model then
				HitboxDebug.Point(root.Position, opts.reach, model, not far)
			end
			if far then
				local at = model:GetPivot().Position
				Net.FX("Miss", { pos = at + Vector3.new(0, 3, 0) }, at, 200)
				return
			end
		end
		hitTarget(attacker, target, mult, magic, opts)
	end)
end

-- the wait before the next basic attack: quick inside a 4-hit string, end-lag after the finisher (GameConfig.M1)
-- v0.25.75: each weapon's own tempo (WeaponInfo.M1: quick / finish / reset), same numbers as the client
local function m1Gap(player, d)
	local c = combos[player]
	local m = WeaponInfo.M1Of(weaponType(player))
	if not c or os.clock() - c.last >= m.reset then
		return d.attackInterval * m.quick
	end
	return d.attackInterval * (c.n >= GameConfig.M1.Hits and m.finish or m.quick)
end

-- which combo hit this basic attack is (the clients play the same clip: it is sent in the FX), and how fast to play
-- it: a swing longer than the attack interval is sped up to fit, so fast attackers never queue swings that lag behind
local function comboStep(player, wType)
	local w = AnimClips.Weapons[wType] or AnimClips.Weapons.Fists
	local m = WeaponInfo.M1Of(wType)
	local c = combos[player] or { n = 0, last = 0 }
	combos[player] = c
	local now = os.clock()
	c.n = (now - c.last < m.reset) and (c.n % #w.combo) + 1 or 1
	c.last = now
	local clip = AnimClips[w.combo[c.n]]
	local d = R.PlayerService.Derived(player)
	local length = clip and clip.keys[#clip.keys].t or 0.3
	local speed = math.clamp(length / math.max(0.15, (d and d.attackInterval or 0.6) * m.quick * 0.9), 1, 2.5)
	return c.n, (clip and clip.strike or 0.12) / speed, speed
end

-- the clip a skill plays (same choice as the client's CharAnim) and its strike time
local function skillStrike(player, skill)
	local w = AnimClips.Weapons[weaponType(player)] or {}
	local name = skill.anim or (skill.heavy and AnimClips.HeavyFor(weaponType(player))) or w[skill.kind] or AnimClips.SkillKinds[skill.kind] or "Skill_Cast"
	local clip = AnimClips[name]
	return clip and clip.strike or 0.15
end

local function inRadiusTargets(attacker, pos, radius)
	local list = {}
	for _, mob in ipairs(R.MonsterService.InRadius(pos, radius)) do
		table.insert(list, { kind = "mob", mob = mob, pos = mob.root.Position })
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= attacker and alive(pl) then
			local root = R.PlayerService.Root(pl)
			if root and (root.Position - pos).Magnitude <= radius and R.PvPService.CanFight(attacker, pl) then
				table.insert(list, { kind = "player", player = pl, pos = root.Position })
			end
		end
	end
	return list
end

-- ===== 0.1.365 hit shapes (Config/Hitboxes, Modules/Hitbox): what a box / path / cylinder touches =====
local function modelOf(t)
	return t.model or (t.mob and t.mob.model) or (t.player and t.player.Character)
end
-- 0.1.470 trees: every hit shape below also chops the trees it touches (Services/TreeService, GameConfig.Trees);
-- `chop` = chops per hit (nil = a skill's SkillChop). Never lets a tree error break the attack.
local function chopTrees(fn, ...)
	local TS = R.TreeService
	if TS and TS[fn] then
		local ok, err = pcall(TS[fn], ...)
		if not ok then
			warn("[CombatService] tree chop: " .. tostring(err))
		end
	end
end
-- everyone (monsters, fair-game players) whose BODY the box touches, nearest to `from` first
local function boxTargets(attacker, cf, size, from, chop)
	chopTrees("HitBox", attacker, cf, size, chop)
	local list = {}
	for _, t in ipairs(inRadiusTargets(attacker, cf.Position, Hitbox.Reach(size) + 3)) do
		local m = modelOf(t)
		if m and Hitbox.Touches(cf, size, m) then
			t.model = m
			t.d = from and Reach.Gap(from, m) or 0
			table.insert(list, t)
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	return list
end
-- AoEZone: everyone inside an upright cylinder (radius across the ground, `height` tall) at `center`
local function zoneTargets(attacker, center, radius, height)
	height = height or HitboxCfg.ZoneHeight
	chopTrees("HitZone", attacker, center, radius, height)
	local list = {}
	for _, t in ipairs(inRadiusTargets(attacker, center, math.sqrt(radius * radius + height * height / 4) + 3)) do
		local m = modelOf(t)
		if m and Hitbox.InCylinder(center, radius, height, m) then
			t.model = m
			table.insert(list, t)
		end
	end
	HitboxDebug.Cylinder(center, radius, height, #list > 0)
	return list
end
-- LinearProjectile: everyone the flight from `from` along unit `dir` (`length` studs, `width` across) passes through,
-- each with `along` = how far out it is met, nearest first
local function pathTargets(attacker, from, dir, length, width)
	local cf, size = Hitbox.Path(from, dir, length, width, math.max(width, 6))
	chopTrees("HitBox", attacker, cf, size)
	local list = {}
	for _, t in ipairs(inRadiusTargets(attacker, cf.Position, Hitbox.Reach(size) + 3)) do
		local m = modelOf(t)
		if m and Hitbox.Touches(cf, size, m) then
			t.model = m
			t.along = math.min(length, Hitbox.Along(from, dir, m))
			table.insert(list, t)
		end
	end
	table.sort(list, function(a, b)
		return a.along < b.along
	end)
	HitboxDebug.Box(cf, size, #list > 0)
	return list
end
-- the frontal box of whoever stands at `pos` facing `dir` (size = width x height x length), with the ping slack
local function frontBox(pos, dir, size)
	return Hitbox.Front(pos, dir, size + HitboxCfg.Slack, HitboxCfg.Back)
end
-- a facing the client asks for: flat, finite, and not behind the character the server sees (a lagging turn is fine)
local function facing(root, want)
	local look = Hitbox.Flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
	local d = Hitbox.Flat(want)
	if d and d:Dot(look) > -0.5 then
		return d
	end
	return look
end

-- 0.1.365 basic attacks + MeleeBox skills: on the strike frame a box in front of the attacker (from where the server
-- sees them NOW, along `dir`) hits every body it touches; nothing behind. `primary` (the target the client aimed at)
-- takes the full blow, the others `share` of it, at most `maxOthers` of them (nil = all at full). With no primary the
-- nearest one in the box takes the full blow. A primary that left the box = "MISS" over it.
-- Returns the list (in a callback: `after(list)` runs on the strike frame).
local function boxStrike(delay, attacker, dir, size, primary, mult, magic, opts, share, maxOthers, after)
	local swungAt = os.clock()
	task.delay(delay, function()
		if not attacker.Parent or not alive(attacker) then
			return
		end
		if delay > 0.02 and R.HitStunService.Since(attacker, swungAt, swungAt + math.min(delay, 0.5)) then
			return -- 0.1.436: stunned during the wind-up
		end
		local root = R.PlayerService.Root(attacker)
		if not root then
			return
		end
		local cf, sz = frontBox(root.Position, dir, size)
		local list = boxTargets(attacker, cf, sz, root.Position, opts and opts.chop)
		HitboxDebug.Box(cf, sz, #list > 0)
		local pKey = primary and (primary.mob or primary.player)
		local fullKey = pKey
		if not pKey and list[1] then
			fullKey = list[1].mob or list[1].player
		end
		local others, gotPrimary = 0, false
		for _, t in ipairs(list) do
			local key = t.mob or t.player
			if key == fullKey then
				gotPrimary = gotPrimary or key == pKey
				hitTarget(attacker, t, mult, magic, opts)
			elseif not maxOthers or others < maxOthers then
				others += 1
				hitTarget(attacker, t, mult * (share or 1), magic, opts)
			end
		end
		if pKey and not gotPrimary then
			local m = modelOf(primary)
			if m and m.Parent then
				local at = m:GetPivot().Position
				Net.FX("Miss", { pos = at + Vector3.new(0, 3, 0) }, at, 200)
			end
		end
		if after then
			after(list)
		end
	end)
end

-- healer (remake R3, optional): their heal perks / talents count (d.healMult) and the HP really restored trains their
-- Doctor Mastery (healing yourself counts Gain.SelfHealK)
function Combat.HealPlayer(player, amount, healer)
	local hum = R.PlayerService.Humanoid(player)
	local root = R.PlayerService.Root(player)
	if hum and hum.Health > 0 then
		local hd = healer and R.PlayerService.Derived(healer)
		amount *= (1 + (hd and hd.healMult or 0)) * R.StatusService.HealMult(player) -- N1: Poison halves it
		local before = hum.Health
		hum.Health = math.min(hum.MaxHealth, hum.Health + amount)
		if healer and hum.Health > before then
			local G = MasteryCfg.Gain
			R.MasteryService.Add(healer, "Doctor", (hum.Health - before) * G.HealPerHp * (healer == player and G.SelfHealK or 1))
		end
		if root then
			Net.FX("Heal", { pos = root.Position + Vector3.new(0, 3, 0), amount = math.floor(amount) }, root.Position, 200)
		end
	end
end

local function partyInRadius(player, radius)
	local root = R.PlayerService.Root(player)
	local list = { player }
	if not root then
		return list
	end
	for _, m in ipairs(R.PartyService.Members(player)) do
		if m ~= player and alive(m) then
			local r2 = R.PlayerService.Root(m)
			if r2 and (r2.Position - root.Position).Magnitude <= radius then
				table.insert(list, m)
			end
		end
	end
	return list
end

-- may this player cast this skill, and at what level? (class / fruit / Toki / signature / finisher / Mastery rules)
-- returns lv, or nil + why. 0.1.365: shared by CastSkill and the hold skills (ChannelStart)
local function skillLevel(player, p, skill)
	local lv
	if not skill or not p then
		return nil, "Skill not learned"
	end
	if skill.fruit then
		local why
		lv, why = R.FruitService.SkillLevel(player, skill)
		if not lv then
			return nil, why
		end
		if skill.kind == "Buff" or skill.kind == "PartyBuff" then
			lv = 1 -- fruit buffs do not scale with mastery (they would get absurd)
		end
	elseif skill.toki then
		-- v0.25.70 Toki skills: yours if you have that Toki
		lv = R.TokiService.Has(p, skill.toki) and 1 or nil
		if not lv then
			return nil, "You do not have the " .. skill.toki .. SN.Text(" Toki")
		end
	elseif skill.signature then
		-- 0.1.102 boss weapon signature skills: that weapon in hand (+ W.Unlock kills with it for the second one)
		if WeaponInfo.WeaponId(p) ~= skill.signature then
			return nil, "Needs its weapon in hand"
		end
		local k = p.weaponKills and p.weaponKills[skill.signature] or 0
		if k < skill.unlock then
			return nil, "Unlocks after " .. skill.unlock .. " kills with this weapon (" .. k .. ")"
		end
		lv = 1
	elseif skill.finisher then
		-- U8 Legends secret finishers (Config/Finishers): taught by a Trusted island's Guide, any weapon, level 1
		lv = (type(p.finishers) == "table" and p.finishers[skill.id]) and 1 or nil
	elseif skill.mastery then
		-- remake M4 Mastery skills: open at that field's level, always cast at skill level 1
		if MasteryCfg.Level(p, skill.mastery) < skill.lv then
			return nil, "Needs " .. skill.mastery .. " Mastery Lv." .. skill.lv
		end
		lv = 1
	else
		lv = p.skills[skill.id]
		-- 0.1.437 (owner): a style's Arts need its trainer's lesson first (Config/Styles)
		if lv and not StylesCfg.ArtsOpen(p, skill.class) then
			return nil, StylesCfg.LockText(skill.class, function(id)
				return Islands.ById[id] and Islands.ById[id].name or id
			end)
		end
	end
	if not lv then
		return nil, "Skill not learned"
	end
	if not skill.fruit and not skill.toki and not skill.mastery and not skill.signature and not skill.finisher and skill.class ~= p.class and skill.class ~= "Common" then
		return nil, "Switch to " .. (ClassesCfg.Classes[skill.class] and ClassesCfg.Classes[skill.class].name or "that class") .. " to use this skill"
	end
	return lv
end

-- ===== handlers =====
-- v0.25.81: every character gets one starter pouch of Musket Balls (the first time they shoot or load in as a
-- Sharpshooter)
function Combat.MusketStarter(player)
	local p = R.DataService.Get(player)
	if not p or p.musketStarter then
		return
	end
	if R.InventoryService.AddItem(player, AmmoCfg.ById[AmmoCfg.Default].item, AmmoCfg.Starter) then
		p.musketStarter = true
		R.PlayerService.MarkDirty(player)
		R.PlayerService.Notify(player, "Starter pouch: " .. AmmoCfg.Starter .. SN.Text(" Musket Balls", true), "good")
	end
end

local function setup()
	R.DataService.Loaded:Connect(function(pl)
		task.delay(4, function()
			if pl.Parent and AmmoCfg.Weapons[weaponType(pl)] then
				Combat.MusketStarter(pl) -- a Sharpshooter sees the pouch right away
			end
		end)
	end)
	Net.Handle("Attack", function(player, data)
		if not alive(player) or player:GetAttribute("Cuffed") ~= nil or player:GetAttribute("Vending") or busy(player) then
			return false
		end
		if emptyHands(player) then
			return false, "Your hands are empty: pick a slot with 1-0"
		end
		local d = R.PlayerService.Derived(player)
		local now = os.clock()
		local gap = m1Gap(player, d)
		local since = lastAttack[player] and now - lastAttack[player] or math.huge
		-- 0.1.87 riposte: right after a parry the counter comes out at once (no end-lag wait)
		if since < gap * 0.9 and not R.GuardService.Riposte(player, true) then
			return false
		end
		local target = resolveTarget(player, data.target)
		local root = R.PlayerService.Root(player)
		local wType = weaponType(player)
		local range = WeaponRange[wType] or 10
		-- 0.1.133 projectiles: a shooting weapon fires at the client's aim point (mouse / crosshair) with or without a
		-- target; a locked target alone = aim at its body. The server traces the flight itself (walls, first body).
		local shotCfg, shotKind = WeaponInfo.ShotOf(R.DataService.Get(player))
		local origin = root and Shots.Origin(root.Position)
		local aim = shotCfg and origin and Shots.Aim(origin, data.aim)
		-- 0.1.209 (owner): a slingshot shot is charged: the client's 0..1 is clamped to the hold time the server saw
		-- (SlingDraw .. now); more charge = faster, flatter, farther, harder and less scattered (Projectiles.SlingCharge).
		-- A shot with no pointer aim (Auto Battle / a locked target) flies uncharged and unscattered, as before.
		local slingC
		if shotKind == "Sling" and origin then
			local k = Projectiles.SlingCharge
			local t0 = slingDraw[player]
			slingDraw[player] = nil
			if root and root.Parent then
				root.Parent:SetAttribute("SlingDrawAt", nil) -- 0.1.218: the band lets go for everyone (SlingBand)
			end
			local want = tonumber(data.charge) or 0
			want = want == want and want or 0
			slingC = math.clamp(math.min(want, t0 and (now - t0 + k.Slack) / k.Time or 0), 0, 1)
			shotCfg = Projectiles.Charged(shotCfg, slingC)
			if aim then
				aim = spreadAim(origin, aim, k.Spread * (1 - slingC))
			end
		end
		if not root or not (target or aim) then
			return false
		end
		if shotCfg then
			range = shotCfg.range
		end
		if not aim and Reach.Gap(root.Position, target.model) > range + 4.5 then
			return false, "Too far away"
		end
		lastAttack[player] = now
		-- v0.25.52 (owner): the Navigator stays an INT class: its melee baton hits with MATK (no lightning ball since v0.25.51)
		local magic = wType == "StormBaton"
		R.WeaponService.Draw(player, wType)
		local n, strike, speed = comboStep(player, wType)
		-- v0.25.81 (owner): the musket fires Musket Balls, 1 per shot; none left = no shot
		local ammo, mult = nil, 1
		if AmmoCfg.Weapons[wType] then
			ammo = AmmoCfg.ById[AmmoCfg.Default]
			Combat.MusketStarter(player)
			if not R.InventoryService.RemoveItem(player, ammo.item, 1) then
				lastAttack[player] = nil
				R.PlayerService.Notify(player, SN.Text("Out of Musket Balls: buy more at the General Store", true), "bad")
				return false, SN.Text("Out of Musket Balls", true)
			end
			mult = ammo.mult
		end
		-- v0.25.75 rhythm: the weapon's damage shape for hit n, PERFECT timing (+20%, the client saw the click land on the
		-- beat; the server checks it came right after the gap), FLAWLESS finisher after three perfect hits
		local rh = WeaponInfo.Rhythm
		mult *= WeaponInfo.M1Mult(wType, n)
		local c = combos[player]
		local perfect = data.perfect == true and n > 1 and since <= gap + rh.Window + 0.35
		if n == 1 then
			c.perfects = 0
		elseif perfect then
			c.perfects = (c.perfects or 0) + 1
		end
		local flawless = perfect and n == 4 and c.perfects == 3
		if perfect then
			mult *= rh.Perfect * (flawless and rh.Flawless or 1)
		end
		if slingC then
			mult *= 1 + Projectiles.SlingCharge.DamageBonus * slingC
		end
		-- 0.1.133: the shot flies its ballistic path from the shoulder: it hits the FIRST body on the way (the locked
		-- target, any other monster / fair-game player, an NPC hull) or stops on a wall (no damage behind it)
		local shot
		if shotCfg then
			local bodies = {}
			if target then
				table.insert(bodies, { t = target, model = target.model })
			end
			for _, tt in ipairs(inRadiusTargets(player, origin, range + 12)) do
				local key = tt.mob or tt.player
				if not target or key ~= (target.mob or target.player) then
					tt.model = tt.mob and tt.mob.model or tt.player.Character
					table.insert(bodies, { t = tt, model = tt.model })
				end
			end
			shot = Shots.Fire(origin, aim or Shots.BodyAim(target.model), shotCfg, { bodies = bodies })
			if shot.kind == "wall" and shot.inst then
				local st = resolveTarget(player, shot.inst)
				if st and st.kind == "ship" then
					shot.kind, shot.body = "body", { t = st }
				end
			end
			target = shot.kind == "body" and shot.body.t or nil
		end
		local riposte = R.GuardService.Riposte(player)
		if riposte then
			mult *= GameConfig.Guard.RiposteMult
			if target then
				Net.FX("Miss", { pos = target.pos + Vector3.new(0, 4, 0), text = "RIPOSTE!" }, target.pos, 200)
			end
		end
		local fx = { from = root.Position, to = target and target.pos, weapon = wType, char = player.Character, combo = n, speed = speed, ammo = ammo and ammo.id, perfect = (perfect and target) and true or nil, flawless = (flawless and target) and true or nil, target = (perfect and target) and target.model or nil }
		if shot then
			-- the client draws this exact path (Ballistics.Pos) and bursts where it ends: on the body, a wall, or in the air
			fx.to, fx.o, fx.vel, fx.g, fx.t = shot.pos, shot.from, shot.vel, shot.g, shot.t
			fx.hit = shot.kind == "body" or nil
			fx.wall = shot.kind == "wall" and shot.normal or nil
		end
		if slingC then
			fx.sling, fx.charge = true, math.floor(slingC * 100 + 0.5) / 100
		end
		Net.FX("BasicAttack", fx, root.Position, 250)
		local hopts = ammo and { critBonus = ammo.critBonus, ignoreDef = ammo.ignoreDef, slow = ammo.slow, splash = ammo.splash, element = ammo.element, dot = ammo.dot } or {}
		if not shotCfg and not ammo then
			hopts.reach = range + 4.5 -- the same slack as the request check (ping), measured again on the strike frame
		end
		if wType == "MedKit" then
			-- the Doctor's stinging powder: a little poison on every throw
			hopts.element, hopts.dot = "poison", { "poison", 0.15, 3 }
		end
		if shotCfg then
			hopts.shot = true -- a ranged shot (WeaponInfo.ShotOf): hitTarget confirms the hit to the shooter (HitMarker)
			hopts.musket = shotKind == "Musket" or nil -- Ships v3 N2 (owner): musket hits train Gunner Mastery
		end
		-- the last hit of the combo shoves the monster back (v0.24.12, owner)
		local comboLen = #((AnimClips.Weapons[wType] or AnimClips.Weapons.Fists).combo)
		if n == comboLen and comboLen > 1 then
			hopts.knock, hopts.knockPower = 5, 1
			if flawless then
				hopts.knock, hopts.knockPower = 9, 2.4
			end
		end
		if riposte then
			hopts.ignoreDef, hopts.riposte = true, true
			hopts.knock, hopts.knockPower = hopts.knock or 4, math.max(hopts.knockPower or 0, 2) -- breaks a raised guard
		end
		if shotCfg or ammo or (target and target.kind == "ship") then
			if target then
				hitLater(strike + (shot and shot.t or 0), player, target, mult, magic, hopts)
			end
		else
			-- 0.1.365 (owner: "the hitbox is a dome"): a melee swing hits a BOX in front of you (Config/Hitboxes, per
			-- weapon) on the strike frame: the target you aimed at takes the blow, everyone else in the box CLEAVE of it
			-- (v0.25.77, up to CleaveMax); nothing behind or beside you
			hopts.reach = nil
			hopts.chop = GameConfig.Trees.M1Chop -- 0.1.470: a basic swing chops trees in its box too
			local dir = facing(root, target and (target.pos - root.Position) or data.dir)
			boxStrike(strike, player, dir, HitboxCfg.Weapon[wType] or HitboxCfg.Default, target, mult, magic, hopts, CLEAVE[wType] or 0.6, HitboxCfg.CleaveMax)
		end
		return true
	end, 0.2)

	-- Manual mode swing at the air (owner, v0.22.8: a click always punches, even with nothing in reach): the same
	-- attack clip for everyone to see, no target, no damage, no ammo; shares the attack-speed limit with Attack
	Net.Handle("Swing", function(player, data)
		if not alive(player) or player:GetAttribute("Cuffed") ~= nil or player:GetAttribute("Vending") or busy(player) then
			return false
		end
		if emptyHands(player) then
			return false, "Your hands are empty: pick a slot with 1-0"
		end
		local d = R.PlayerService.Derived(player)
		local now = os.clock()
		if lastAttack[player] and now - lastAttack[player] < m1Gap(player, d) * 0.9 then
			return false
		end
		local root = R.PlayerService.Root(player)
		if not root then
			return false
		end
		local dir = facing(root, type(data) == "table" and data.dir)
		lastAttack[player] = now
		local wType = weaponType(player)
		R.WeaponService.Draw(player, wType)
		local n, strike, speed = comboStep(player, wType)
		Net.FX("BasicAttack", { from = root.Position, to = root.Position + dir * (WeaponRange[wType] or 8), weapon = wType, char = player.Character, combo = n, speed = speed, miss = true }, root.Position, 250)
		-- 0.1.365: a swing at "nothing" still hits whatever is in its box in front of you (the nearest takes the blow,
		-- the rest CLEAVE of it); shooting weapons never come here (they always send Attack with an aim)
		if not WeaponInfo.ShotOf(R.DataService.Get(player)) and not AmmoCfg.Weapons[wType] then
			local mult = WeaponInfo.M1Mult(wType, n)
			local hopts = { chop = GameConfig.Trees.M1Chop } -- 0.1.470: swinging at a tree chops it
			local comboLen = #((AnimClips.Weapons[wType] or AnimClips.Weapons.Fists).combo)
			if n == comboLen and comboLen > 1 then
				hopts.knock, hopts.knockPower = 5, 1
			end
			if wType == "MedKit" then
				hopts.element, hopts.dot = "poison", { "poison", 0.15, 3 }
			end
			boxStrike(strike, player, dir, HitboxCfg.Weapon[wType] or HitboxCfg.Default, nil, mult, wType == "StormBaton", hopts, CLEAVE[wType] or 0.6, HitboxCfg.CleaveMax)
		end
		R.RecruitService.HitInArc(player, root.Position, dir, WeaponRange[wType] or 8, d.atk) -- 0.1.50 open PvP: other crews' sailors
		R.SeaEventService.MeleeHit(player, root.Position, dir, WeaponRange[wType] or 8, d.atk) -- 0.1.74 camp gun towers
		R.CoastBatteryService.MeleeHit(player, root.Position, dir, WeaponRange[wType] or 8, d.atk) -- O8 fort guns
		return true
	end, 0.15)

	-- Dash: the client moves itself; we keep the cooldown honest and broadcast the streak for everyone else
	local lastDash = {}
	Net.Handle("Dash", function(player, data)
		local now = os.clock()
		if lastDash[player] and now - lastDash[player] < GameConfig.Dash.Cooldown * (1 - (player:GetAttribute("DashCut") or 0)) * 0.9 then
			return false
		end
		local root = R.PlayerService.Root(player)
		if not root or not alive(player) or player:GetAttribute("Cuffed") ~= nil or typeof(data.dir) ~= "Vector3" or R.KnockdownService.IsDowned(player) or busy(player) then
			return false
		end
		lastDash[player] = now
		R.GuardService.OnDash(player) -- remake R1: i-frames
		local dir = Vector3.new(data.dir.X, 0, data.dir.Z)
		dir = dir.Magnitude > 0.01 and dir.Unit or root.CFrame.LookVector
		-- 0.1.366 Gear 2 dash (owner): the body flickers out, a pink afterimage stays, a faster warp (FruitFX.Gear2Dash)
		local g2 = player:GetAttribute("Fruit") == "Bounce" and Combat.Pumped(player)
		local reach = GameConfig.Dash.Speed * GameConfig.Dash.Duration * (g2 and BounceCfg.Gear2.Dash.SpeedMult or 1)
		Net.FX("Dash", { from = root.Position, to = root.Position + dir * reach, char = player.Character, gear2 = g2 or nil }, root.Position, 250)
		return true
	end, 0.3)

	-- Slingshot Launch (Bounce passive, v0.25.66): the client aims, grabs a spot with both arms and flings itself there
	-- (it owns its character's physics); we check the fruit, the range and the cooldown and show the arms to everyone
	local FruitsCfg = require(Shared.Config.Fruits)
	local slings = {} -- player -> { to, at, last }
	-- 0.1.212 Bounce Rocket (Bounce passive), 0.1.219 rework: hold = the arms latch onto a spot ("grab"), let go = the
	-- body is yanked at it and soars on past it ("go"); "cancel" = the arms let go. The client flies itself (like Dash);
	-- the server checks the fruit in hand, the range and the cooldown, takes the charge from the hold time IT saw,
	-- shows the arms + wind lines to everyone (FX "Sling" + "BounceRocket") and keeps the body inside the flight's
	-- envelope (distance from the start, height) while it flies: anything past it is pulled back (Fruits.BounceRocket)
	local rockets = {} -- player -> { to, at, last }
	-- pull (0.1.227: a tap) = pulled to the spot and stopping there: no soar past it, no climb above it
	local function rocketGuard(player, start, to, k, pull, mult)
		local cfg = FruitsCfg.BounceRocket
		-- 0.1.368: Gear 2 flies x Rocket.Gear2Mult (0.1.405: the soar past the spot too, and its climb x sqrt(mult))
		mult = mult or 1
		local speed = (cfg.MinSpeed + (cfg.MaxSpeed - cfg.MinSpeed) * k) * mult
		local over = pull and 0 or (cfg.MinOver + (cfg.MaxOver - cfg.MinOver) * k) * mult
		local reach = ((to - start) * Vector3.new(1, 0, 1)).Magnitude + over + cfg.Slack
		local top = math.max(to.Y, start.Y) + 5 + (pull and 8 or cfg.SoarUp * cfg.SoarUp * mult / (2 * cfg.Gravity)) + cfg.Slack
		local fast = speed * 1.6 + 40 -- studs/s between samples (replication arrives in bursts: generous)
		local window = (to - start).Magnitude / speed + over / (speed * 0.8) + 3.5 -- + the glide down
		task.spawn(function()
			local t0 = os.clock()
			local root = R.PlayerService.Root(player)
			local good, prev, prevT = start, start, t0
			while root and root.Parent and os.clock() - t0 < window do
				task.wait(0.1)
				local pos = root.Position
				local now = os.clock()
				local flat = ((pos - start) * Vector3.new(1, 0, 1)).Magnitude
				local step = (pos - prev).Magnitude / math.max(now - prevT, 0.05)
				if flat > reach or pos.Y > top or step > fast then
					root.AssemblyLinearVelocity = Vector3.zero
					root.CFrame = CFrame.new(good) * root.CFrame.Rotation
					break
				end
				good, prev, prevT = pos, pos, now
			end
		end)
	end
	Net.Handle("BounceRocket", function(player, data)
		local cfg = FruitsCfg.BounceRocket
		local now = os.clock()
		local st = rockets[player] or { last = -math.huge }
		rockets[player] = st
		local p = R.DataService.Get(player)
		local root = R.PlayerService.Root(player)
		if type(data) ~= "table" or not root then
			return false
		end
		if data.phase == "cancel" then
			if st.to then
				st.to = nil
				Net.FX("Sling", { char = player.Character, phase = "cancel" }, root.Position, 350)
			end
			return true
		end
		if player:GetAttribute("Fruit") ~= "Bounce" or not p or Hotbar.Held(p) ~= "Fruit" or not alive(player) or player:GetAttribute("Cuffed") ~= nil then
			return false
		end
		if (player:GetAttribute("SeastoneUntil") or 0) > now then
			return false, "Seastone! Your fruit powers are sealed"
		end
		if player:GetAttribute("Vending") or player:GetAttribute("Cuffed") ~= nil or R.KnockdownService.IsDowned(player) then
			return false
		end
		-- 0.1.368 the Rocket into an enemy (owner spec): the client grabs a monster / fair-game player in reach with both
		-- arms and flies in; we check reach + cooldown here and land the damage + knockback only if the body really got
		-- there by the time it should have (Rocket.Slam.Reach). Gear 3 = Gigant Cannonball: everyone round the impact.
		if data.phase == "slam" then
			local S = BounceCfg.Rocket.Slam
			local tgt = resolveTarget(player, data.target)
			local m = tgt and tgt.kind ~= "ship" and modelOf(tgt)
			if not m then
				return false, "Nothing to grab there"
			end
			local gap = Reach.Gap(root.Position, m)
			if gap > cfg.Range + 8 then
				return false, "Too far"
			end
			if now - (st.slam or -math.huge) < S.Cooldown * 0.85 then
				return false, "Arms still stretched"
			end
			st.slam, st.to = now, nil
			local gm = Combat.Pumped(player) and BounceCfg.Rocket.Gear2Mult or 1
			local giant = BounceCfg.Gear3Inflated(player)
			local t = S.Grab / gm + math.clamp(gap / (S.Speed * gm), 0, S.MaxFlight)
			Net.FX("Sling", { char = player.Character, phase = "slam", target = m, t = t, giant = giant or nil }, root.Position, 350)
			rocketGuard(player, root.Position, m:GetPivot().Position, 0, true, gm * (S.Speed / FruitsCfg.BounceRocket.MinSpeed))
			task.delay(t + 0.05, function()
				local r2 = R.PlayerService.Root(player)
				if not r2 or not alive(player) or not m.Parent then
					return
				end
				if tgt.kind == "mob" and tgt.mob.dead then
					return
				end
				local C = giant and BounceCfg.Rocket.Cannonball or S
				if Reach.Gap(r2.Position, m) > C.Reach then
					return -- never got there (a wall, a dodge): no slam
				end
				local at = r2.Position
				local o = { knock = C.Knock, knockPower = C.KnockPower, knockFrom = at }
				if giant then
					for _, z in ipairs(zoneTargets(player, at, C.Radius, C.Height)) do
						hitTarget(player, z, C.Mult, "fruit", table.clone(o))
					end
				else
					tgt.pos = m:GetPivot().Position
					hitTarget(player, tgt, C.Mult, "fruit", o)
				end
				Net.FX("BounceSlam", { char = player.Character, pos = at, to = m:GetPivot().Position, giant = giant or nil, gear2 = gm > 1 or nil }, at, 300)
			end)
			return true
		end
		if data.phase == "grab" then
			local to = data.to
			if typeof(to) ~= "Vector3" or to.Magnitude ~= to.Magnitude or to.Magnitude > 1e6 then
				return false
			end
			local dist = (to - root.Position).Magnitude
			if dist > cfg.Range + 8 or dist < cfg.GrabMin * 0.5 then
				return false, "Too far"
			end
			if now - st.last < cfg.Cooldown * 0.85 then
				return false, "Arms still stretched"
			end
			st.to, st.at = to, now
			Net.FX("Sling", { char = player.Character, to = to, phase = "grab" }, root.Position, 350)
			return true
		elseif data.phase == "go" then
			if not st.to or now - (st.at or 0) > cfg.HoldMax + 1.5 then
				return false
			end
			local to = st.to
			st.to, st.last = nil, now
			-- the charge is the hold the server saw (a client cannot claim a full stretch it did not hold)
			local want = tonumber(data.charge) or 0
			want = want == want and want or 0
			local k = math.clamp(math.min(want, (now - st.at + 0.15) / cfg.WindTime), 0, 1)
			local pull = data.pull == true -- 0.1.227: a tap = pulled to the spot, no soar
			if pull then
				k = 0
			end
			local speed = cfg.MinSpeed + (cfg.MaxSpeed - cfg.MinSpeed) * k
			local over = pull and 0 or cfg.MinOver + (cfg.MaxOver - cfg.MinOver) * k
			local passT = (to - root.Position).Magnitude / speed
			Net.FX("Sling", { char = player.Character, to = to, phase = "go", t = passT }, root.Position, 350)
			Net.FX("BounceRocket", { char = player.Character, t = passT + over / (speed * 0.8) }, root.Position, 300)
			rocketGuard(player, root.Position, to, k, pull, Combat.Pumped(player) and BounceCfg.Rocket.Gear2Mult or 1)
			return true
		end
		return false
	end, 0.1)
	Players.PlayerRemoving:Connect(function(pl)
		rockets[pl] = nil
	end)
	Net.Handle("Sling", function(player, data)
		local cfg = FruitsCfg.Slingshot
		local st = slings[player] or { last = 0 }
		slings[player] = st
		local root = R.PlayerService.Root(player)
		if type(data) ~= "table" or not root or not alive(player) or player:GetAttribute("Cuffed") ~= nil or player:GetAttribute("Vending") then
			return false
		end
		if player:GetAttribute("Fruit") ~= "Bounce" or not player:GetAttribute("FruitSpace") then -- 0.1.221: Space passive at Fruit Mastery 20
			return false, "Only a rubber body can do that"
		end
		-- 0.1.227 (owner): the rubber arms grab only while the Bounce fruit itself is in your hands
		local sp = R.DataService.Get(player)
		if data.phase ~= "cancel" and (not sp or Hotbar.Held(sp) ~= "Fruit") then
			return false, "Hold your fruit to stretch your arms"
		end
		if (player:GetAttribute("SeastoneUntil") or 0) > os.clock() then
			return false, "Seastone! Your fruit powers are sealed"
		end
		local now = os.clock()
		if data.phase == "grab" then
			local to = data.to
			if typeof(to) ~= "Vector3" or to.Magnitude ~= to.Magnitude or to.Magnitude > 1e6 then
				return false
			end
			local dist = (to - root.Position).Magnitude
			if dist > cfg.Range + 8 or dist < cfg.MinDist * 0.5 then
				return false, "Too far"
			end
			if now - st.last < cfg.Cooldown * (Combat.Pumped(player) and cfg.PumpCooldownMult or 1) * 0.85 then
				return false, "Arms still stretched"
			end
			st.to, st.at = to, now
			Net.FX("Sling", { char = player.Character, to = to, phase = "grab" }, root.Position, 350)
			return true
		elseif data.phase == "go" then
			if not st.to or now - (st.at or 0) > cfg.GrabSeconds + 1.5 then
				return false
			end
			st.last = now
			local pumped = Combat.Pumped(player)
			Net.FX("Sling", { char = player.Character, to = st.to, phase = "go", pumped = pumped }, root.Position, 350)
			if pumped then
				-- v0.25.69 (owner): pumped, you rocket straight along the arms and ram whatever is in the way
				local from, to = root.Position, st.to + Vector3.new(0, cfg.PumpLift, 0)
				local path = to - from
				local d = R.PlayerService.Derived(player)
				local magic = "fruit" -- Slingshot Launch is a Bounce move: Fruit Mastery
				local seen = {}
				for step = 0, path.Magnitude + 6, 4 do
					local at = from + path.Unit * math.min(step, path.Magnitude)
					for _, tt in ipairs(inRadiusTargets(player, at, 6)) do
						local key = tt.mob or tt.player
						if key and not seen[key] then
							seen[key] = true
							hitLater(step / cfg.PumpSpeed, player, tt, cfg.PumpMult, magic, { element = "rubber", knock = 8, knockPower = 2.4, knockFrom = from })
						end
					end
				end
			end
			st.to = nil
			return true
		elseif data.phase == "cancel" then
			st.to = nil
			Net.FX("Sling", { char = player.Character, phase = "cancel" }, root.Position, 350)
			return true
		end
		return false
	end, 0.08)
	Players.PlayerRemoving:Connect(function(pl)
		slings[pl] = nil
		slingDraw[pl] = nil
	end)
	-- 0.1.209: the band starts stretching (the client holds the attack button with a slingshot in hand)
	-- 0.1.218: everyone sees the band stretch: the character carries SlingDrawAt (server time it began; SlingBand on
	-- every client draws the strands to the drawing hand); { off = true } = let go without a shot. The slingshot comes
	-- into the hand right away (it used to appear only with the shot).
	Net.Handle("SlingDraw", function(player, data)
		local char = player.Character
		if type(data) == "table" and data.off then
			slingDraw[player] = nil
			if char then
				char:SetAttribute("SlingDrawAt", nil)
			end
			return true
		end
		if not alive(player) or player:GetAttribute("Cuffed") ~= nil or emptyHands(player) then
			return false
		end
		slingDraw[player] = os.clock()
		if char then
			char:SetAttribute("SlingDrawAt", workspace:GetServerTimeNow())
			R.WeaponService.Draw(player, weaponType(player))
		end
		return true
	end, 0.1)

	-- ===== v0.25.79 Channel skills (Shield: Barrier Wall / Dome): start on key down, end on key up =====
	local function endChannel(player, ch)
		if channels[player] ~= ch then
			return
		end
		channels[player] = nil
		local c = player.Character
		if c then
			c:SetAttribute("Channel", nil)
			c:SetAttribute("ChannelR", nil)
		end
		local skill = ch.skill
		skillCd[player] = skillCd[player] or {}
		skillCd[player][skill.id] = os.clock() + (ch.cd or skill.cd)
		if ch.hold then
			-- 0.1.365 a hold skill: it just stops (the cooldown starts now); the client puts its own clip away
			if c then
				c:SetAttribute("HoldSkill", nil)
			end
			Net.Push(player, "HoldEnd", { skill = skill.id, cd = ch.cd or skill.cd, ticks = ch.ticks })
			return
		end
		local root = R.PlayerService.Root(player)
		if not root or not alive(player) or player:GetAttribute("Cuffed") ~= nil then
			return
		end
		-- the release: the wall slams forward / the dome bursts outward, knocking back what it hits
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		look = look.Magnitude > 0.1 and look.Unit or Vector3.zAxis
		local center = skill.shape == "Wall" and root.Position + look * 5 or root.Position
		local r = skill.shape == "Wall" and (skill.pushRadius or 9) or (skill.radius or 14)
		local opts = { element = "barrier", knock = skill.shape == "Wall" and 12 or 9, knockPower = 2.5, knockFrom = root.Position }
		-- 0.1.365: the Wall slams a box in front of you, the Dome bursts as a cylinder
		local hitList
		if skill.shape == "Wall" then
			local cf, size = frontBox(root.Position, look, Vector3.new(r * 1.6, 10, r + 3))
			hitList = boxTargets(player, cf, size, root.Position)
			HitboxDebug.Box(cf, size, #hitList > 0)
		else
			hitList = zoneTargets(player, center, r)
		end
		for _, t in ipairs(hitList) do
			hitTarget(player, t, ch.mult, ch.magic, opts)
		end
		Net.FX("Skill", { skill = skill.id .. "_End", from = root.Position, to = center, char = player.Character, radius = r, look = look }, root.Position, 350)
		R.FruitService.OnCast(player)
	end
	-- ===== 0.1.365 Channeling (hold) skills (Config/Hitboxes, owner spec): a skill with `hold = {...}` (Jab Rush, Bounce
	-- Gatling) runs while its key / button is held: ChannelStart pays `sp` and starts a loop that hits a frontal box
	-- every hold.tick s and drains hold.sp SP a tick; it stops at once on ChannelEnd (key up), no SP, a stun
	-- (StunnedUntil, Net.Push "Stun"), death, cuffs or hold.max s. The cooldown starts when it stops (endChannel).
	-- A Gear 2 (pumped) cast uses the skill's `pumped.hold` (a shorter tick).
	local function stunned(player)
		return (player:GetAttribute("StunnedUntil") or 0) > workspace:GetServerTimeNow() or busy(player) -- 0.1.436 hit-stun too
	end
	local function holdStart(player, skill)
		if channels[player] or not alive(player) or player:GetAttribute("Cuffed") ~= nil or player:GetAttribute("Vending") or stunned(player) then
			return false
		end
		if emptyHands(player) then
			return false, "Your hands are empty: pick a slot with 1-0"
		end
		local p = R.DataService.Get(player)
		local lv, why = skillLevel(player, p, skill)
		if not lv then
			return false, why
		end
		local pumped = skill.fruit == "Bounce" and Combat.Pumped(player)
		if pumped and skill.pumped then
			skill = setmetatable(table.clone(skill.pumped), { __index = skill })
		end
		skill = Combat.Upgraded(p, skill)
		local giant = Combat.Gear3Shape(player, skill) -- 0.1.366 Gear 3: a giant flurry (both arms take the air)
		if giant then
			skill = giant
		end
		skillCd[player] = skillCd[player] or {}
		local now = os.clock()
		if skillCd[player][skill.id] and now < skillCd[player][skill.id] then
			return false, "On cooldown"
		end
		local sp = player:GetAttribute("SP") or 0
		if sp < skill.sp then
			return false, "Not enough SP"
		end
		player:SetAttribute("SP", sp - skill.sp)
		if giant then
			Combat.Gear3Consume(player)
		end
		local hold = HitboxCfg.HoldOf(skill)
		-- damage of one tick = the skill's mult x hold.dmg (Skill Tree / card upgrades of `mult` still count)
		local mult = (skill.mult or 1) * (type(skill.hold) == "table" and skill.hold.dmg or 0.3) * (1 + 0.1 * (lv - 1))
		-- v0.25.75 LINK: started right after your M1 finisher = the whole flurry hits harder
		local c = combos[player]
		if c and c.n == 4 and now - c.last <= WeaponInfo.Rhythm.LinkWindow then
			mult *= WeaponInfo.Rhythm.Link
			Net.Push(player, "Link", {})
		end
		local magic = skill.fruit and "fruit" or (skill.magic == true)
		local opts = {}
		if skill.fruit then
			opts.element = FRUIT_ELEMENT[skill.fruit]
		end
		opts.dtype = skill.dtype
		opts.slow = skill.slow
		local ch = { skill = skill, t0 = now, hold = true, cd = skill.cd * (pumped and PUMP_CD or 1), ticks = 0 }
		channels[player] = ch
		local char = player.Character
		if char then
			char:SetAttribute("HoldSkill", skill.id)
		end
		lastAttack[player] = now
		if skill.fruit then
			R.FruitService.OnCast(player)
		else
			R.WeaponService.Draw(player, weaponType(player))
		end
		local size = HitboxCfg.SkillBox(skill)
		task.spawn(function()
			local nextFx = 0
			if giant then
				-- the inflation phase: both arms blow up first (FruitFX), the giant fists start after it
				local root = R.PlayerService.Root(player)
				if root then
					Net.FX("Skill", { fx = "None", from = root.Position, to = root.Position + root.CFrame.LookVector * (skill.range or 9), char = player.Character, skill = skill.id, hold = true, giant = true, inflate = BounceCfg.Gear3.Giant.Charge, strike = 0 }, root.Position, 350)
				end
				task.wait(BounceCfg.Gear3.Giant.Charge)
			end
			while channels[player] == ch do
				local root = R.PlayerService.Root(player)
				if not root or not alive(player) or player:GetAttribute("Cuffed") ~= nil or stunned(player) or os.clock() - ch.t0 > hold.max then
					endChannel(player, ch)
					break
				end
				if ch.ticks > 0 then -- the first tick is paid by `sp`
					local left = (player:GetAttribute("SP") or 0) - hold.sp
					if left < 0 then
						endChannel(player, ch)
						break
					end
					player:SetAttribute("SP", left)
				end
				ch.ticks += 1
				-- the facing the server sees (the client turns you toward your aim while you hold)
				local dir = Hitbox.Flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
				if os.clock() >= nextFx then
					nextFx = os.clock() + hold.fxEvery
					Net.FX("Skill", { fx = skill.fx, from = root.Position, to = root.Position + dir * (skill.range or 9), char = player.Character, skill = skill.id, hold = true, pumped = pumped or nil, giant = giant and true or nil, strike = 0 }, root.Position, 350)
				end
				boxStrike(0, player, dir, size, nil, mult, magic, opts, 1, nil)
				task.wait(hold.tick)
			end
		end)
		return true
	end
	Combat.HoldStunned = stunned

	Net.Handle("ChannelStart", function(player, data)
		local skill = ClassesCfg.SkillById[type(data) == "table" and data.skillId or ""]
		if skill and skill.hold then
			return holdStart(player, skill)
		end
		if not skill or skill.kind ~= "Channel" or channels[player] or not alive(player) or player:GetAttribute("Cuffed") ~= nil then
			return false
		end
		local lv, why = R.FruitService.SkillLevel(player, skill)
		if not lv then
			return false, why
		end
		skill = Combat.Upgraded(R.PlayerService.Profile(player), skill) -- 0.1.223: Skill Tree nodes + fruit cards here too
		skillCd[player] = skillCd[player] or {}
		if skillCd[player][skill.id] and os.clock() < skillCd[player][skill.id] then
			return false, "On cooldown"
		end
		local sp = player:GetAttribute("SP") or 0
		if sp < skill.sp then
			return false, "Not enough SP"
		end
		player:SetAttribute("SP", sp - skill.sp)
		local d = R.PlayerService.Derived(player)
		local ch = { skill = skill, t0 = os.clock(), shape = skill.shape, radius = skill.radius or 14, mult = (skill.mult or 1) * (1 + 0.1 * (lv - 1)), magic = "fruit" }
		channels[player] = ch
		local c = player.Character
		if c then
			c:SetAttribute("Channel", skill.shape)
			c:SetAttribute("ChannelR", skill.radius)
		end
		if skill.shape == "Dome" then
			-- v0.25.81 (owner): the dome is a solid wall for monsters: one that reaches it stops at the glass (it is held at
			-- the rim every frame, no shove); bosses are too big to hold (their blows are still blocked)
			local conn
			conn = RunService.Heartbeat:Connect(function()
				local root = R.PlayerService.Root(player)
				if channels[player] ~= ch or not root then
					conn:Disconnect()
					return
				end
				local center = root.Position
				local r = ch.radius
				for _, mob in ipairs(R.MonsterService.InRadius(center, r + 2)) do
					local mr = mob.root
					if not mob.dead and mr and not mob.def.isBoss and not mob.def.isLeviathan then
						local off = (mr.Position - center) * Vector3.new(1, 0, 1)
						local dist = off.Magnitude
						if dist < r + 1 and dist > 0.1 then
							local out = off.Unit
							local rot = mr.CFrame - mr.Position
							mr.CFrame = rot + Vector3.new(center.X, mr.Position.Y, center.Z) + out * (r + 1)
							local v = mr.AssemblyLinearVelocity
							local inward = v:Dot(-out)
							if inward > 0 then
								mr.AssemblyLinearVelocity = v + out * inward
							end
						end
					end
				end
			end)
		end
		task.spawn(function()
			while channels[player] == ch do
				task.wait(0.25)
				if channels[player] ~= ch then
					break
				end
				local left = (player:GetAttribute("SP") or 0) - skill.spPerSec * 0.25
				if left < 0 or os.clock() - ch.t0 > (skill.maxHold or 6) or not alive(player) then
					endChannel(player, ch)
					break
				end
				player:SetAttribute("SP", left)
			end
		end)
		return true
	end, 0.2)
	Net.Handle("ChannelEnd", function(player)
		local ch = channels[player]
		if ch then
			endChannel(player, ch)
		end
		return true
	end, 0.05)
	Players.PlayerRemoving:Connect(function(pl)
		channels[pl] = nil
	end)

	-- Barrier Steps (Shield passive): the stepping client tells the server so the others see the step
	Net.Handle("BarrierStep", function(player, data)
		local root = R.PlayerService.Root(player)
		if player:GetAttribute("Fruit") ~= "Ward" or not player:GetAttribute("FruitSpace") or not root or type(data) ~= "table" or typeof(data.pos) ~= "Vector3" or (data.pos - root.Position).Magnitude > 12 then
			return false
		end
		Net.FX("Skill", { skill = "F_BarrierStep", from = data.pos, to = data.pos, stepper = player.UserId }, root.Position, 300)
		return true
	end, 0.12)

	-- v0.25.80 Glass Stairway (Shield, owner): StairsStart pays and opens a short drawing window; the drawing client
	-- builds its steps locally (instant, collidable) and sends them in batches; every other client builds the same
	-- collidable steps from the FX, so anyone can climb them. Steps must chain (<= Run + Rise apart) and stay near you.
	local stairs = {}
	Net.Handle("StairsStart", function(player, data)
		local skill = ClassesCfg.SkillById[type(data) == "table" and data.skillId or ""]
		if not skill or skill.kind ~= "Stairs" or not alive(player) or player:GetAttribute("Cuffed") ~= nil then
			return false
		end
		local lv, why = R.FruitService.SkillLevel(player, skill)
		if not lv then
			return false, why
		end
		skill = Combat.Upgraded(R.PlayerService.Profile(player), skill) -- 0.1.223: Skill Tree nodes + fruit cards here too
		skillCd[player] = skillCd[player] or {}
		if skillCd[player][skill.id] and os.clock() < skillCd[player][skill.id] then
			return false, "On cooldown"
		end
		local sp = player:GetAttribute("SP") or 0
		if sp < skill.sp then
			return false, "Not enough SP"
		end
		player:SetAttribute("SP", sp - skill.sp)
		skillCd[player][skill.id] = os.clock() + skill.cd
		local d = R.PlayerService.Derived(player)
		stairs[player] = { t0 = os.clock(), n = 0, max = skill.maxSteps or 32, hold = skill.maxHold or 5, per = skill.spPerStep or 0,
			mult = (skill.mult or 1) * (1 + 0.1 * (lv - 1)), magic = "fruit", hit = {} }
		R.FruitService.OnCast(player)
		return true
	end, 0.2)
	Net.Handle("StairStep", function(player, data)
		local st = stairs[player]
		local root = R.PlayerService.Root(player)
		local cfg = FruitsCfg.GlassStairs
		if not st or not root or type(data) ~= "table" or type(data.pts) ~= "table" or os.clock() - st.t0 > st.hold + 1.5 then
			return false
		end
		local ok = {}
		for i, pt in ipairs(data.pts) do
			if i > 12 or st.n >= st.max or typeof(pt) ~= "Vector3" or pt ~= pt then
				break
			end
			if (pt - root.Position).Magnitude > cfg.Reach then
				break
			end
			if st.last and (pt - st.last).Magnitude > cfg.Run + cfg.Rise + 0.6 then
				break
			end
			-- v0.25.81 (owner): every step costs SP (draw for as long as your SP lasts)
			local spNow = player:GetAttribute("SP") or 0
			if spNow < st.per then
				break
			end
			player:SetAttribute("SP", spNow - st.per)
			st.last = pt
			st.n += 1
			table.insert(ok, pt)
			-- a step that bursts out under / into a monster hurts it (each one once per stairway)
			for _, tt in ipairs(inRadiusTargets(player, pt + Vector3.new(0, 1.5, 0), 4)) do
				local key = tt.mob or tt.player
				if key and not st.hit[key] then
					st.hit[key] = true
					hitTarget(player, tt, st.mult, st.magic, { element = "barrier", knock = 4, knockPower = 1.2, knockFrom = pt })
				end
			end
		end
		if #ok > 0 then
			Net.FX("Skill", { skill = "F_GlassStairs_Step", from = ok[1], to = ok[#ok], pts = ok, first = st.n == #ok, stepper = player.UserId }, root.Position, 500)
		end
		return true
	end, 0.05)

	Net.Handle("GearOff", function(player)
		Combat.GearOff(player)
		return true
	end, 0.3)
	Net.Handle("CastSkill", function(player, data)
		if type(data) ~= "table" then
			return false
		end
		if not alive(player) or player:GetAttribute("Cuffed") ~= nil or player:GetAttribute("Vending") or busy(player) then
			return false
		end
		local p = R.DataService.Get(player)
		local skill = ClassesCfg.SkillById[data.skillId]
		if skill and emptyHands(player) then
			return false, "Your hands are empty: pick a slot with 1-0"
		end
		if skill and (skill.kind == "Channel" or skill.kind == "Stairs") then
			return false -- held barriers go through ChannelStart / ChannelEnd, Glass Stairway through StairsStart
		end
		if skill and skill.hold then
			return false -- 0.1.365 hold skills (Channeling) go through ChannelStart / ChannelEnd
		end
		local lv, whyNot = skillLevel(player, p, skill)
		if not lv then
			return false, whyNot
		end
		local pumped = skill.fruit == "Bounce" and skill.id ~= "F_GearUp" and Combat.Pumped(player)
		if pumped and skill.pumped then
			-- the pumped version of the move: its `pumped` fields win, the rest is the normal skill
			skill = setmetatable(table.clone(skill.pumped), { __index = skill })
		end
		skill = Combat.Upgraded(p, skill) -- 0.1.84 Skill Tree upgrade nodes (+ 0.1.223 fruit Talent cards)
		-- 0.1.85 Bounce Gear wheel: data.form picks one of the skill's forms (Gear 3 / Gear 4); Pump Up itself = Gear 2
		if skill.forms and type(data.form) == "string" and skill.forms[data.form] then
			local f = skill.forms[data.form]
			if f.questLock then -- 0.1.253 (owner): Gear 4 / Gear 5 wait for their unlock quest
				return false, f.name .. " unlocks with a quest (coming later)"
			end
			if not FruitsV3.SkillOpen(p.fruit, f) then
				return false, f.name .. " needs Fruit Mastery " .. f.mastery
			end
			skill = setmetatable(table.clone(f), { __index = skill })
		end
		-- 0.1.366: each Gear form keeps its own cooldown (Gear 3's starts when it deflates); Gear 2 = the skill id
		local cdKey = skill.form and (skill.id .. ":" .. skill.form) or skill.id
		-- 0.1.366 Gear 3 air transfer: inflated + a Bounce move = its giant version (Config/Bounce Gear3.Giant)
		local giant = Combat.Gear3Shape(player, skill)
		if giant then
			skill = giant
		end
		skillCd[player] = skillCd[player] or {}
		local now = os.clock()
		if skillCd[player][cdKey] and now < skillCd[player][cdKey] then
			return false, "On cooldown"
		end
		local sp = player:GetAttribute("SP") or 0
		if sp < skill.sp then
			return false, "Not enough SP"
		end
		local root = R.PlayerService.Root(player)
		local d = R.PlayerService.Derived(player)
		local mult = (skill.mult or 1) * (1 + 0.1 * (lv - 1))
		-- 0.1.103 Shark Dash: harder when you launch from the sea (swimming, not on a deck)
		if skill.waterMult and root and root.Position.Y < GameConfig.SeaLevel + 0.5 and not R.ShipService.IsOnShip(player) then
			mult *= skill.waterMult
		end
		-- v0.25.65: charge-up skills hit harder the longer the key was held (client sends 0..1)
		if skill.charge then
			local c = tonumber(data.charge) or 0
			mult *= 1 + CHARGE_BONUS * math.clamp(c == c and c or 0, 0, 1)
		end
		-- v0.25.75 LINK: a damage skill right after your M1 finisher hits harder (weave skills into the strings)
		do
			local c = combos[player]
			local rh = WeaponInfo.Rhythm
			if c and c.n == 4 and now - c.last <= rh.LinkWindow and skill.mult then
				mult *= rh.Link
				Net.Push(player, "Link", {})
			end
		end
		-- 0.1.83 talents Undertow / Echo of the Deep: every (5 - cards)th skill costs no SP and hits +25%
		local freeCast = false
		if d and (d.freeCast or 0) > 0 then
			castCount[player] = (castCount[player] or 0) + 1
			if castCount[player] % math.max(2, 5 - d.freeCast) == 0 then
				freeCast = true
				mult *= 1.25
			end
		end
		local magic = skill.magic == true
		if skill.fruit then
			magic = "fruit" -- fruit skills hit with fruitAtk (Fruit Mastery, remake)
		end
		local kind = skill.kind
		local fxData = { fx = skill.fx, from = root.Position, char = player.Character, skill = skill.id, form = skill.form } -- form: 0.1.244 Gear 3 FX + clip
		local strike = skillStrike(player, skill)
		if giant then
			-- the giant smash: harder; its own clip (raise, blow, smash) carries the inflation phase, a move without one
			-- (Bounce Axe: the leg already rises slowly) waits half of it more
			mult *= BounceCfg.Gear3.Giant.Dmg
			if not BounceCfg.Gear3.Anims[skill.id] then
				strike += BounceCfg.Gear3.Giant.Charge * 0.5
			end
			fxData.giant = true
			fxData.anim = skill.anim -- (CharAnim plays the giant clip)
			fxData.width = skill.width
		end
		local travel = skill.travel or 0.2 -- a Ranged skill reaches its target this long after the strike frame
		if pumped then
			strike /= PUMP_SPEED
			travel = 0.06 -- compressed air: there in a blink
			fxData.pumped = true
			fxData.speed = PUMP_SPEED
		end
		-- v0.25.80: clients time projectiles with the server (strike frame, then the flight / delay)
		fxData.strike = strike
		fxData.travel = kind == "Ranged" and travel or skill.delay
		fxData.splash = skill.splash
		local skillOpts = nil
		if skill.fruit then
			local el = FRUIT_ELEMENT[skill.fruit]
			skillOpts = { element = el, dot = el == "fire" and { "burn", 0.2, 3 } or nil }
		end
		if skill.slow then
			skillOpts = skillOpts or {}
			skillOpts.slow = skill.slow -- dazed (Navigator Baton Flurry)
		end
		if skill.stun then
			skillOpts = skillOpts or {}
			skillOpts.stun = skill.stun -- v0.25.77 Smoke Pellet: lost in the smoke
		end
		if skill.split then
			skillOpts = skillOpts or {}
			skillOpts.split = skill.split -- v0.25.77 Swordsman: a kill by this skill cuts the monster in two
		end
		if skill.dtype then
			skillOpts = skillOpts or {}
			skillOpts.dtype = skill.dtype -- remake: a skill can name its own damage type (Config/DamageTypes)
		end
		-- knockback (v0.24.12): damage skills shove on their LAST hit; power = the skill's multiplier (Heavy Attack 2.2+)
		local knockPower = skill.knockPower or (skill.heavy and math.max(2.2, mult)) or mult
		local knockDist = skill.knockDist or math.clamp(2.5 + knockPower * 2, 3, 10) -- Recoil Cannon sends them far
		local function lastHitOpts(isLast, from)
			if not isLast or (kind ~= "Melee" and kind ~= "Ranged" and kind ~= "Dash" and kind ~= "AoE" and kind ~= "GroundAoE") then
				return skillOpts
			end
			local o = table.clone(skillOpts or {})
			o.knock, o.knockPower, o.knockFrom = knockDist, knockPower, from
			return o
		end

		local aimDir = typeof(data.dir) == "Vector3" and Vector3.new(data.dir.X, 0, data.dir.Z) or nil
		if aimDir and (aimDir.Magnitude < 0.5 or aimDir.Magnitude ~= aimDir.Magnitude or aimDir.Magnitude == math.huge) then
			aimDir = nil
		end
		aimDir = aimDir and aimDir.Unit
		-- v0.25.48 (owner: hold-to-aim follows the cursor up and down): the path may tilt, at most ~53 degrees
		local aim3 = aimDir
		if aimDir and data.dir.Y == data.dir.Y and math.abs(data.dir.Y) < math.huge then
			local y = math.clamp(data.dir.Unit.Y, -0.8, 0.8)
			aim3 = aimDir * math.sqrt(1 - y * y) + Vector3.new(0, y, 0)
		end
		-- v0.25.50 (owner: skills did not hurt NPC hulls, only M1): every damage skill also hits hostile ships in its area
		local shipDmg = math.floor(((magic == "fruit" and d.fruitAtk) or (magic and d.matk) or d.atk) * mult * (skill.hits or 1) * 0.8)
		local function shipLine(from, to)
			task.delay(strike, R.ShipService.SkillHit, player, from, to, 8, shipDmg)
		end
		local function shipCircle(center, radius)
			task.delay(math.max(0.25, strike), R.ShipService.SkillHitCircle, player, center, radius, shipDmg)
		end
		if skill.rush and pumped then
			-- 0.1.366 Gear 2 Bounce Bazooka (owner): rush up to Gear2.BazookaDash studs at the enemy in front (the locked
			-- target, else the aim / your facing), then the two palms land at once: a wide box from where you stop
			local t = resolveTarget(player, data.target)
			local dir = Hitbox.Flat(t and (t.pos - root.Position) or aimDir or root.CFrame.LookVector) or Vector3.new(0, 0, -1)
			local want = t and math.max(0, Reach.Gap(root.Position, t.model) - 3) or BounceCfg.Gear2.BazookaDash
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { player.Character, workspace:FindFirstChild("Monsters") }
			params.RespectCanCollide = true
			local dist = math.min(want, BounceCfg.Gear2.BazookaDash)
			local hit = workspace:Raycast(root.Position, dir * math.max(0.1, dist), params)
			if hit then
				dist = math.max(0, hit.Distance - 3)
			end
			local speed = BounceCfg.Gear2.BazookaDashSpeed
			local rushT = dist / speed
			root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
			if dist > 0.5 then
				Net.Push(player, "SkillDash", { dir = dir, dist = dist, speed = speed })
			end
			local land = root.Position + dir * dist
			fxData.to = land + dir * (skill.range or 10)
			fxData.rush = dist
			fxData.rushT = rushT
			strike = rushT + 0.03
			fxData.strike = strike
			fxData.travel = 0.04
			shipLine(root.Position, land + dir * (skill.range or 10))
			local size = Vector3.new(math.max(10, (skill.splash or 8) * 1.4), HitboxCfg.SkillHeight, (skill.range or 10) * 0.6 + 4)
			boxStrike(strike, player, dir, size, t, mult, magic, lastHitOpts(true, root.Position), 1, nil)
		elseif kind == "Melee" then
			-- 0.1.365 MeleeBox (Config/Hitboxes): an instant box in front of you, `range` long, `width` wide, on the strike
			-- frame (each of `hits` again); every body in it takes the hit, nothing behind you. Aimed (manual) = along the
			-- aim; a locked target = toward it (out of reach = refused unless there is an aim to swing along).
			local range = skill.range or 10
			local t = resolveTarget(player, data.target)
			if t and Reach.Gap(root.Position, t.model) > range + 4.5 then
				if not aimDir then
					return false, "Too far away"
				end
				t = nil
			end
			local dir = facing(root, t and (t.pos - root.Position) or aimDir)
			if not t then
				root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
			end
			fxData.to = t and t.pos or (root.Position + (aim3 or dir) * math.max(range, 40))
			if t and t.kind == "ship" then
				-- a hull: the old single-target blows
				for i = 1, skill.hits or 1 do
					hitLater(strike + (skill.hitEvery or 0.09) * (i - 1), player, t, mult, magic, lastHitOpts(i == (skill.hits or 1), root.Position))
				end
			else
				-- ships in front take the hit too (at sea there are rarely monsters to aim at); v0.25.42: from anywhere
				shipLine(root.Position, root.Position + dir * (t and range or math.max(range, 40)))
				local size = HitboxCfg.SkillBox(skill)
				local from = root.Position
				for i = 1, skill.hits or 1 do
					local first = i == 1
					boxStrike(strike + (skill.hitEvery or 0.09) * (i - 1), player, dir, size, t, mult, magic, lastHitOpts(i == (skill.hits or 1), from), 1, nil, first and function(list)
						local lead = list[1]
						for _, tt in ipairs(list) do
							if t and (tt.mob or tt.player) == (t.mob or t.player) then
								lead = tt
							end
						end
						-- 0.1.244 Sky Hurl: the first one the hand reaches is thrown up
						if skill.hurl and lead and (lead.mob or lead.player) then
							hurl(player, lead, skill.hurl, 0)
						end
						if skill.id == "OniSlash" then
							for _, tt in ipairs(list) do
								hitLater(0.15, player, tt, mult * 0.5, magic)
							end
						end
					end or nil)
				end
			end
		elseif kind == "Ranged" then
			-- 0.1.365 LinearProjectile (Config/Hitboxes): flies straight along the aim to MaxDistance (`range`), its hitbox
			-- `width` across (or `line` x 2), at range / `travel` studs a second; the last `fade` studs fade out and hurt
			-- nobody. Every body on the way is hit (pierce), or with `firstHit` / `splash` it bursts on the first body it
			-- meets (a cylinder of `splash`). A locked target (Auto Battle) = a homing shot at it, as before.
			local range = skill.range or 10
			local t = resolveTarget(player, data.target)
			if t and Reach.Gap(root.Position, t.model) > range + 4.5 then
				if not aimDir then
					return false, "Too far away"
				end
				t = nil
			end
			if not t and not aimDir then
				return false, "No target"
			end
			local width = HitboxCfg.ProjectileWidthOf(skill)
			local land = strike + travel
			if not t then
				root.CFrame = CFrame.lookAt(root.Position, root.Position + aimDir)
				local shipRange = math.max(range, 40)
				fxData.to = root.Position + aim3 * shipRange
				fxData.fade = skill.fade
				shipLine(root.Position, root.Position + aimDir * shipRange)
				local onPath = pathTargets(player, root.Position, aim3, range, width)
				if skill.firstHit or skill.splash then
					-- v0.25.81 Ward Pistol / fire balls: it flies until it meets someone (or its range) and bursts there
					local first = onPath[1]
					local dist = first and first.along or range
					local burst = root.Position + aim3 * dist
					fxData.to = burst
					fxData.travel = travel * dist / range
					for _, tt in ipairs(zoneTargets(player, burst, skill.splash or 5)) do
						hitLater(strike + travel * dist / range, player, tt, mult, magic, lastHitOpts(true, root.Position))
					end
				else
					for _, tt in ipairs(onPath) do
						-- the fading tail of the flight deals no damage (`fade`, owner: the fire fist fades over its last 10 studs)
						if not (skill.fade and tt.along > range - skill.fade) then
							local at = strike + travel * tt.along / range
							for i = 1, skill.hits or 1 do
								hitLater(at + (skill.hitEvery or 0.09) * (i - 1), player, tt, mult, magic, lastHitOpts(i == (skill.hits or 1), root.Position))
							end
						end
					end
				end
				if skill.wall then
					-- 0.1.244 Prism Lance: a small barrier wall where the lance stops
					task.delay(land, barrierWall, root.Position + aimDir * range, aimDir, skill.wall)
				end
			else
				local target = t
				fxData.to = target.pos
				if target.kind ~= "ship" then
					shipLine(root.Position, target.pos) -- a crewman on deck: the hull under him takes it too
				end
				for i = 1, skill.hits or 1 do
					hitLater(land + (skill.hitEvery or 0.09) * (i - 1), player, target, mult, magic, lastHitOpts(i == (skill.hits or 1), root.Position))
				end
				if skill.splash then
					-- v0.25.66 Recoil Cannon: the shock wave around the target (a cylinder) throws everyone near it too
					for _, tt in ipairs(zoneTargets(player, target.pos, skill.splash)) do
						if (tt.mob or tt.player) ~= (target.mob or target.player) then
							hitLater(land + 0.03, player, tt, mult * 0.7, magic, lastHitOpts(true, root.Position))
						end
					end
				end
				if skill.line then
					-- v0.25.69 pumped Stretch Pistol: the blast of air hits everything between you and the target too
					local from = root.Position
					local path = target.pos - from
					if path.Magnitude > 0.5 then
						local len = path.Magnitude
						if skill.pierce then
							-- v0.25.81 Flying Slash: the wave flies on through to its full range, cutting everyone in its way
							len = math.max(len, skill.range or 40)
						end
						for _, tt in ipairs(pathTargets(player, from, path.Unit, len, width)) do
							if (tt.mob or tt.player) ~= (target.mob or target.player) then
								hitLater(strike + travel * tt.along / len, player, tt, mult * 0.8, magic, lastHitOpts(true, from))
							end
						end
					end
				end
				-- 0.1.244 F6: Prism Lance leaves a wall at the end of its (pierced) flight
				if skill.wall then
					local path = (target.pos - root.Position) * Vector3.new(1, 0, 1)
					local dir = path.Magnitude > 0.5 and path.Unit or (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
					local reach = skill.pierce and math.max(path.Magnitude, skill.range or 40) or path.Magnitude + 3
					task.delay(land, barrierWall, root.Position + dir * reach, dir, skill.wall)
				end
				if skill.pull and target.kind == "mob" then
					-- v0.25.65 Smoke Grip: drag the monster to you (a shove away from a point behind it)
					local from = root.Position
					task.delay(land, function()
						local mob = target.mob
						if mob and not mob.dead and mob.root then
							local away = (mob.root.Position - from) * Vector3.new(1, 0, 1)
							if away.Magnitude > 6 then
								-- dragged to ~4 studs in front of you, at a speed it can actually travel (v0.25.77)
								local dist = away.Magnitude - 4.5
								if mob.def.isBoss then
									dist *= FruitsV3.Will.BossCC -- 0.1.220: bosses come half the way
								end
								R.MonsterService.Knockback(mob, mob.root.Position + away.Unit * 5, dist / 0.88, 3, math.clamp(dist / 80, 0.24, 0.45))
							end
						end
					end)
				elseif skill.pull and target.kind == "player" then
					-- 0.1.220 Fruits v3: Smoke Grip drags players too, as far as their Willpower lets it
					local from = root.Position
					local victim = target.player
					task.delay(land, function()
						local vr = R.PlayerService.Root(victim)
						if not vr or not alive(victim) then
							return
						end
						local toMe = (from - vr.Position) * Vector3.new(1, 0, 1)
						if toMe.Magnitude > 6 then
							local k = fruitControl(player, victim)
							if k > 0 then
								Net.Push(victim, "Knock", { dir = toMe.Unit, power = math.clamp(toMe.Magnitude * 2.2, 20, 75) * k })
							end
						end
					end)
				end
			end
		elseif kind == "Dash" then
			-- dash toward the target (or straight ahead), hitting everything along the way
			local t = resolveTarget(player, data.target)
			local dir = t and (t.pos - root.Position) or aimDir or root.CFrame.LookVector
			dir = Vector3.new(dir.X, 0, dir.Z)
			if dir.Magnitude < 0.1 then
				dir = root.CFrame.LookVector
			end
			dir = dir.Unit
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { player.Character, workspace:FindFirstChild("Monsters") }
			params.RespectCanCollide = true
			-- v0.25.84 Slick Slide: a longer charge slides further too (x0.7 tapped .. x1.3 fully charged)
			local range = skill.range
			if skill.charge then
				local c = tonumber(data.charge) or 0
				range *= 0.7 + 0.6 * math.clamp(c == c and c or 0, 0, 1)
			end
			local hit = workspace:Raycast(root.Position, dir * range, params)
			local dist = hit and math.max(0, hit.Distance - 3) or range
			local from = root.Position
			local to = from + dir * dist
			-- v0.24.14 (playtest: the dash felt like a teleport): the caster's client slides there at DASH_SPEED (it owns
			-- its physics); the hits below land along the path at the same speed
			Net.Push(player, "SkillDash", { dir = dir, dist = dist, speed = 60 })
			fxData.to = to
			shipLine(from, from + dir * skill.range)
			-- 0.1.365: you are the projectile: a body-wide box swept along the slide (+ a little past where you stop)
			local seen = {}
			for _, tt in ipairs(pathTargets(player, from, dir, dist + 4, skill.width or 8)) do
				local key = tt.mob or tt.player
				if key and not seen[key] then
					seen[key] = true
					hitLater(0.08 + tt.along / 60, player, tt, mult, magic, lastHitOpts(true))
				end
			end
			if skill.chain and next(seen) then
				-- 0.1.244 F6 Ricochet Slide: off the first one you hit, slide on into the nearest one you have not hit yet
				-- (up to `chain` in all, each within `chainRange` of where you are); every bounce is a SkillDash push
				task.spawn(function()
					local hits = 0
					for _ in pairs(seen) do
						hits += 1
					end
					task.wait(0.1 + dist / 60)
					while hits < skill.chain and alive(player) do
						local r = R.PlayerService.Root(player)
						if not r then
							break
						end
						local best, bestD
						for _, tt in ipairs(inRadiusTargets(player, r.Position, skill.chainRange or 20)) do
							local key = tt.mob or tt.player
							local dd = (tt.pos - r.Position).Magnitude
							if key and not seen[key] and (not bestD or dd < bestD) then
								best, bestD = tt, dd
							end
						end
						if not best then
							break
						end
						seen[best.mob or best.player] = true
						hits += 1
						local to = (best.pos - r.Position) * Vector3.new(1, 0, 1)
						local go = math.max(0, to.Magnitude - 3)
						if to.Magnitude > 0.5 then
							Net.Push(player, "SkillDash", { dir = to.Unit, dist = go, speed = 70 })
							Net.FX("Skill", { skill = skill.id, fx = "None", from = r.Position, to = best.pos, char = player.Character, bounce = hits }, r.Position, 250)
						end
						hitLater(0.06 + go / 70, player, best, mult, magic, lastHitOpts(true, r.Position))
						task.wait(0.12 + go / 70)
					end
				end)
			end
		elseif kind == "AoE" then
			fxData.to = root.Position
			fxData.radius = skill.radius
			shipCircle(root.Position, skill.radius or 10)
			if skill.ticks then
				-- v0.25.65: lingering storms (White Out, Scatter Storm) hit again every tickEvery seconds, around you
				fxData.vanish = skill.vanish
				if skill.vanish then
					-- v0.25.76 White Out: you ARE the smoke while it spins: nothing can hit you
					local stamp = os.clock()
					player:SetAttribute("Invulnerable", true)
					player:SetAttribute("VanishAt", stamp)
					task.delay(strike + skill.vanish, function()
						if player:GetAttribute("VanishAt") == stamp then
							player:SetAttribute("Invulnerable", nil)
						end
					end)
				end
				for i = 1, skill.ticks do
					task.delay(strike + (skill.delay or 0) + (i - 1) * (skill.tickEvery or 0.3), function()
						local r = R.PlayerService.Root(player)
						if r and alive(player) then
							-- 0.1.365 AoEZone: a cylinder around you (no more ball reaching over / under ledges)
							for _, t in ipairs(zoneTargets(player, r.Position, skill.radius, skill.zoneHeight)) do
								hitTarget(player, t, mult, magic, lastHitOpts(i == skill.ticks, r.Position))
							end
						end
					end)
				end
			else
				-- 0.1.365 AoEZone around you, taken on the strike frame (who is in it then)
				task.delay(strike, function()
					local r = R.PlayerService.Root(player)
					if r and alive(player) then
						for _, t in ipairs(zoneTargets(player, r.Position, skill.radius, skill.zoneHeight)) do
							hitTarget(player, t, mult, magic, lastHitOpts(true, r.Position))
						end
					end
				end)
			end
		elseif kind == "GroundAoE" then
			local pos = typeof(data.pos) == "Vector3" and data.pos or nil
			if not pos then
				local t = resolveTarget(player, data.target)
				pos = t and t.pos
			end
			if not pos or (pos - root.Position).Magnitude > (skill.range or 40) + 6 then
				return false, "Invalid position"
			end
			fxData.to = pos
			fxData.radius = skill.radius
			shipCircle(pos, skill.radius or 10)
			if skill.smoke then
				-- v0.25.76 Smoke Screen: monsters inside the cloud miss half their blows for `smoke` seconds
				table.insert(smokeZones, { pos = pos, r = skill.radius or 14, untilT = os.clock() + skill.smoke })
				fxData.smoke = skill.smoke
			end
			if skill.oil then
				-- v0.25.84 Oil Slick: the puddle stays (slows + trips monsters, Combat.Start loop + MonsterHit)
				local landAt = math.max(0.25, strike) + (skill.delay or 0)
				task.delay(landAt, function()
					table.insert(oilZones, { pos = pos, r = skill.radius or 14, untilT = os.clock() + skill.oil })
				end)
				fxData.oil = skill.oil
			end
			-- 0.1.244 F6 Cinder Rain: the area is a strip `strip` studs long across the spot, along the way you face;
			-- a target counts when it is within `radius` of that line
			local stripA, stripB
			if skill.strip then
				local dir = (pos - root.Position) * Vector3.new(1, 0, 1)
				dir = dir.Magnitude > 0.5 and dir.Unit or (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
				stripA, stripB = pos - dir * skill.strip / 2, pos + dir * skill.strip / 2
				fxData.dir = dir
				fxData.strip = skill.strip
			end
			local function areaTargets()
				if not stripA then
					return zoneTargets(player, pos, skill.radius, skill.zoneHeight) -- 0.1.365 AoEZone: a cylinder at the spot
				end
				local out = {}
				local ab = stripB - stripA
				for _, t in ipairs(inRadiusTargets(player, pos, skill.strip / 2 + skill.radius)) do
					local k = math.clamp((t.pos - stripA):Dot(ab) / ab:Dot(ab), 0, 1)
					if ((stripA + ab * k - t.pos) * Vector3.new(1, 0, 1)).Magnitude <= skill.radius then
						table.insert(out, t)
					end
				end
				return out
			end
			-- 0.1.244 F6 Smoke Cage: who is inside when it closes stays inside (Combat.Start loop); players by Willpower
			if skill.cage then
				fxData.cage = skill.cage
				task.delay(math.max(0.25, strike) + (skill.delay or 0), function()
					local caught = {}
					for _, t in ipairs(inRadiusTargets(player, pos, skill.radius)) do
						if t.mob and not t.mob.def.isBoss then
							table.insert(caught, { mob = t.mob })
						elseif t.player then
							table.insert(caught, { player = t.player, k = fruitControl(player, t.player) })
						end
					end
					table.insert(cageZones, { pos = pos, r = skill.radius, untilT = os.clock() + skill.cage, caught = caught })
				end)
			end
			-- v0.25.65: `ticks` = a lingering area (Flame Twister) or a delayed chain of bursts (Emberflies `delay`)
			for i = 1, skill.ticks or 1 do
				task.delay(math.max(0.25, strike) + (skill.delay or 0) + (i - 1) * (skill.tickEvery or 0.3), function()
					for _, t in ipairs(areaTargets()) do
						hitTarget(player, t, mult, magic, lastHitOpts(i == (skill.ticks or 1), pos))
					end
				end)
			end
		elseif kind == "Heal" then
			Combat.HealPlayer(player, (skill.power or 50) * (1 + 0.25 * (lv - 1)) + d.matk * 0.5, player)
		elseif kind == "PartyHeal" then
			fxData.radius = skill.radius
			local amount = (skill.power or 100) * (1 + 0.2 * (lv - 1)) + d.matk * 1.2
			for _, m in ipairs(partyInRadius(player, skill.radius or 30)) do
				local mh = skill.pct and R.PlayerService.Humanoid(m)
				-- remake M4 Miracle Mist: `pct` = a share of each one's own max HP
				Combat.HealPlayer(m, mh and mh.MaxHealth * skill.pct or amount, player)
				if skill.cleanse then
					Combat.Cleanse(m)
					R.StatusService.Immune(m, skill.statusImmune or 0) -- N1: Miracle Mist wards off new statuses
				end
			end
			local myRoot = R.PlayerService.Root(player)
			if myRoot then -- 0.1.50: the crews following you and your party get the same share
				R.RecruitService.HealCrew(player, myRoot.Position, skill.radius or 30, skill.pct or 0.25)
			end
		elseif kind == "Buff" or kind == "PartyBuff" then
			local stats = {}
			local scale = 1 + 0.15 * (lv - 1)
			for k, v in pairs(skill.buff) do
				stats[k] = v * scale
			end
			local targets = kind == "PartyBuff" and partyInRadius(player, skill.radius or 30) or { player }
			if skill.buff.foodHeal then
				R.MasteryService.Add(player, "Cook", MasteryCfg.Gain.Feast) -- remake R3: a feast trains Cook Mastery
			end
			if skill.syringe then
				-- v0.25.77 Adrenaline Shot: a syringe flies into every crewmate it reaches (FX)
				fxData.allies = {}
				fxData.radius = skill.radius or 30 -- v0.25.80: the halo on the ground shows how far it reaches
				for _, m in ipairs(targets) do
					if m ~= player and m.Character then
						table.insert(fxData.allies, m.Character)
					end
				end
			end
			if skill.forms then
				Combat.GearOff(player) -- one Gear at a time
			end
			for _, m in ipairs(targets) do
				Combat.AddBuff(m, skill.buffId or skill.id, stats, skill.duration)
			end
			fxData.duration = skill.duration -- v0.25.84: Slip Away keeps the caster glossy this long (FruitFX)
			if skill.id == "F_GearUp" and not skill.form then
				-- clients read this to charge faster / show the pumped moves (server time, GetServerTimeNow)
				player:SetAttribute("PumpUntil", workspace:GetServerTimeNow() + skill.duration)
			elseif skill.form == "Gear3" then
				-- 0.1.366 IsGear3Inflated: the balloon body for `duration` s (clients inflate the torso from Gear3Until);
				-- the Gear 3 cooldown waits until it deflates (gear3End)
				local stamp = os.clock()
				gear3[player] = { stamp = stamp, cd = skill.cd }
				player:SetAttribute("Gear3Until", workspace:GetServerTimeNow() + skill.duration)
				task.delay(skill.duration, function()
					local g = gear3[player]
					if g and g.stamp == stamp then
						Combat.Gear3Consume(player) -- the air ran out
					end
				end)
			end
		elseif kind == "Roar" then
			local ok, why = R.TokiService.Roar(player, skill)
			if not ok then
				return false, why
			end
			fxData = nil -- the roar has its own FX (TokiRoar)
		elseif kind == "ShipBuff" then
			if not R.ShipService.AddShipBuff(player, skill.id, skill.buff.shipSpeed * (1 + 0.15 * (lv - 1)), skill.duration) then
				return false, "You must be on a ship"
			end
		elseif kind == "ShipRepair" then
			if not R.ShipService.RepairNearby(player, skill.power * (1 + 0.2 * (lv - 1)), skill.plug) then
				return false, "You must be on a ship"
			end
		elseif kind == "ShipTurn" then -- Mastery v2 M6 Hard Turn (Navigator 50)
			local okT, why = R.ShipService.HardTurn(player)
			if not okT then
				return false, why
			end
			fxData = nil -- ShipHardTurn FX instead
		end

		if freeCast then
			if root then
				Net.FX("Miss", { pos = root.Position + Vector3.new(0, 4, 0), text = "FREE CAST!" }, root.Position, 120)
			end
		else
			player:SetAttribute("SP", sp - skill.sp)
		end
		local cd = skill.cd * (pumped and PUMP_CD or 1)
		skillCd[player][cdKey] = now + cd
		if skill.form == "Gear3" and gear3[player] then
			skillCd[player][cdKey] = math.huge -- set for real when it deflates (gear3End)
		end
		if giant then
			Combat.Gear3Consume(player) -- the move took the air: deflated, the Gear 3 cooldown starts now
		end
		if skill.forms and skill.form then
			cd = 0.5 -- (the client keys F_GearUp's cooldown for every form: do not block Gear 2 on the wheel)
		end
		if skill.fruit then
			R.FruitService.OnCast(player)
		end
		lastAttack[player] = now
		if not skill.fruit and not skill.toki and not skill.mastery and kind ~= "ShipBuff" and kind ~= "ShipRepair" and kind ~= "ShipTurn" then
			R.WeaponService.Draw(player, weaponType(player))
		end
		if fxData then
			Net.FX("Skill", fxData, root.Position, 350)
		end
		return { ok = true, data = { cd = cd } }
	end, 0.15)
end

function Combat.Start()
	setup()
	Players.PlayerRemoving:Connect(function(pl)
		buffs[pl] = nil
		gear3[pl] = nil
		lastAttack[pl] = nil
		skillCd[pl] = nil
		lastHurt[pl] = nil
		combos[pl] = nil
	end)
	-- v0.25.84 Oil Slick: monsters standing in a puddle keep sliding about at OilSlow speed
	task.spawn(function()
		while true do
			task.wait(0.4)
			if #oilZones > 0 then
				local now = os.clock()
				for i = #oilZones, 1, -1 do
					local z = oilZones[i]
					if now > z.untilT then
						table.remove(oilZones, i)
					else
						for _, mob in ipairs(R.MonsterService.InRadius(z.pos, z.r)) do
							if not mob.dead and not mob.def.isBoss then
								slowMob(mob, SlickCfg.OilSlow, 0.6)
							end
						end
					end
				end
			end
		end
	end)
	-- 0.1.244 F6 Smoke Cage: whoever was caught inside bounces back off the smoke wall until it lifts
	task.spawn(function()
		while true do
			task.wait(0.15)
			local now = os.clock()
			for i = #cageZones, 1, -1 do
				local z = cageZones[i]
				if now > z.untilT then
					table.remove(cageZones, i)
				else
					for _, t in ipairs(z.caught) do
						if t.mob and not t.mob.dead and t.mob.root then
							local off = (t.mob.root.Position - z.pos) * Vector3.new(1, 0, 1)
							if off.Magnitude > z.r - 1.5 and (t.next or 0) < now then
								t.next = now + 0.35
								-- shoved from a point outside the ring: back toward the middle
								R.MonsterService.Knockback(t.mob, t.mob.root.Position + off.Unit * 4, math.min(off.Magnitude, 7), 3, 0.2)
							end
						elseif t.player and alive(t.player) then
							local vr = R.PlayerService.Root(t.player)
							local off = vr and (vr.Position - z.pos) * Vector3.new(1, 0, 1)
							if off and off.Magnitude > z.r - 1.5 and (t.next or 0) < now then
								t.next = now + 0.35
								if (t.k or 1) > 0 then
									Net.Push(t.player, "Knock", { dir = -off.Unit, power = 45 * (t.k or 1) })
								end
							end
						end
					end
				end
			end
		end
	end)
	-- HP/SP regen + buff expiry
	task.spawn(function()
		while true do
			task.wait(2)
			local now = os.clock()
			for _, pl in ipairs(Players:GetPlayers()) do
				local d = R.PlayerService.Derived(pl)
				local hum = R.PlayerService.Humanoid(pl)
				if d and hum and hum.Health > 0 and not R.KnockdownService.IsDowned(pl) then
					-- Mastery v2 M2: cooked food buffs (hpRegen / spRegen) speed regen up; HP regen from food keeps
					-- going at half strength in a fight
					local bf = Combat.GetBuffs(pl)
					local sp = pl:GetAttribute("SP") or 0
					pl:SetAttribute("SP", math.min(d.maxSp, sp + (1 + d.maxSp * 0.015 + d.WIL * 0.1) * (1 + (bf.spRegen or 0))))
					local hpTick = (hum.MaxHealth * 0.015 + d.VIT * 0.3) * R.StatusService.HealMult(pl) -- N1: Poison halves it
					if now - (lastHurt[pl] or 0) > 6 then
						hum.Health = math.min(hum.MaxHealth, hum.Health + hpTick * (1 + (bf.hpRegen or 0)))
					elseif (bf.hpRegen or 0) > 0 then
						hum.Health = math.min(hum.MaxHealth, hum.Health + hpTick * bf.hpRegen * 0.5)
					end
				end
				local list = buffs[pl]
				if list then
					local changed = false
					for i = #list, 1, -1 do
						if list[i].expires <= now then
							table.remove(list, i)
							changed = true
						end
					end
					if changed then
						syncBuffAttr(pl)
						R.PlayerService.Recompute(pl)
					end
				end
			end
		end
	end)
end

return Combat
