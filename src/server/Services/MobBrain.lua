-- MobBrain (remake R6 L1, docs/Plan-LivingWorld.md): what a field monster notices and how brave it is.
-- Not a service: MonsterService requires it, calls Init from its own Init and asks it every AI step (0.2 s).
-- Numbers: GameConfig.MobAI.
--   mob.state: idle | suspect (turned toward a noise, "?") | fight | retreat (running to an ally under RetreatHp)
--              | flee (beast, morale broke) | surrender (humanoid, hands up, prompt) | leave (spared / robbed / gave up)
--   mob.morale 0..Start: allies dying close by, the group's elite dying, low HP and a much stronger player wear it
--   down; at 0 in a fight the monster breaks. Bosses, elites, crew and sea monsters never break.
--   Humanoids guard: after a swing they sometimes step back or raise a block (front hits x Block.Mult, posture fills,
--   full or a heavy hit = GUARD BREAK). The guard is checked by CombatService.hitTarget (B.Guard).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Formulas = require(ReplicatedStorage.Shared.Modules.Formulas)
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Anim = require(ReplicatedStorage.Shared.Modules.Anim)
local Factions = require(ReplicatedStorage.Shared.Config.Factions)
local Nav = require(script.Parent.MobNav)
local Reach = require(ReplicatedStorage.Shared.Modules.Reach)
local wantsFight, spotted, greet -- L2, defined below

local B = {}
local A = GameConfig.MobAI
local MO = A.Morale
local R, MS, mobs

function B.Init(registry, ms, list)
	R, MS, mobs = registry, ms, list
end

local BUSY = { flee = true, surrender = true, leave = true }

local function setState(mob, s)
	if mob.state ~= s then
		mob.state = s
		mob.model:SetAttribute("AIState", s)
	end
end

local function humanoidLike(def)
	local s = def.style and def.style.shape
	return s == "humanoid" or s == "fishman"
end

-- monsters that use the brain at all: field monsters that walk (not bosses, sea monsters, ship crew or statues)
local function uses(mob)
	local d = mob.def
	return not (d.isBoss or d.isLeviathan or d.static or mob.opts.static or mob.opts.model or mob.opts.seaBoss or mob.sea or mob.chain or d.serpent) and mob.hum ~= nil
end
B.Uses = uses

-- dungeon waves / guild-war guards (opts.onDeath) must die to count: they never break either
local function canBreak(mob)
	return uses(mob) and not mob.def.mini and not mob.opts.onDeath and not mob.veteran -- U3: a Veteran never breaks or yields
end

local function canGuard(mob)
	return uses(mob) and humanoidLike(mob.def)
end

function B.Setup(mob)
	mob.morale = MO.Start
	mob.posture = 0
	mob.lastBreath = nil
	setState(mob, "idle")
end

function B.Busy(mob)
	return BUSY[mob.state] == true
end

local function say(mob, text)
	local p = mob.root.Position
	Net.FX("Miss", { pos = p + Vector3.new(0, 4, 0), text = text }, p, 200)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function face(mob, pos)
	local look = Vector3.new(pos.X, mob.root.Position.Y, pos.Z)
	if (look - mob.root.Position).Magnitude > 0.5 then
		mob.root.CFrame = CFrame.lookAt(mob.root.Position, look)
	end
end

-- ===== face lock (0.1.327, owner: backing off looked like walking in circles) =====
-- While it backs off or circles, the monster keeps its face on `on` (a BasePart, usually the player's root): the
-- Humanoid stops turning toward where it walks (AutoRotate off) and an AlignOrientation turns it smoothly instead.
-- MonsterService.step calls B.FaceStep every AI step; the lock ends by itself at faceUntil.
local function faceAo(mob)
	local ao = mob.faceAo
	if ao and ao.Parent == mob.root then
		return ao
	end
	local att = Instance.new("Attachment")
	att.Name = "FaceLockAtt"
	att.Parent = mob.root
	ao = Instance.new("AlignOrientation")
	ao.Name = "FaceLock"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.MaxTorque = math.huge
	ao.Responsiveness = A.BackStep.Turn
	ao.Enabled = false
	ao.Parent = mob.root
	mob.faceAo = ao
	return ao
end

local function faceFree(mob)
	mob.faceUntil, mob.faceOn = nil, nil
	if mob.faceAo then
		mob.faceAo.Enabled = false
	end
	if mob.hum then
		mob.hum.AutoRotate = true
	end
	if mob.backSlow then
		mob.backSlow = nil
		if mob.hum then
			mob.hum.WalkSpeed = mob.def.moveSpeed
		end
	end
end
B.FaceFree = faceFree

local function faceAim(mob)
	local d = flat(mob.faceOn.Position - mob.root.Position)
	if d.Magnitude > 0.5 then
		mob.faceAo.CFrame = CFrame.lookAt(Vector3.zero, d.Unit)
	end
end

function B.FaceLock(mob, on, now, hold)
	if not (mob.hum and mob.root and on) then
		return
	end
	local ao = faceAo(mob)
	mob.faceOn = on
	mob.faceUntil = math.max(mob.faceUntil or 0, now + hold)
	mob.hum.AutoRotate = false
	faceAim(mob)
	ao.Enabled = true
end

function B.FaceStep(mob, now)
	if not mob.faceUntil then
		return
	end
	local on = mob.faceOn
	if now >= mob.faceUntil or BUSY[mob.state] or mob.state == "retreat" or not on or not on.Parent or not mob.hum or not mob.faceAo then
		faceFree(mob)
		return
	end
	faceAim(mob)
end

-- the same group: the same spawn zone, or the same kind of monster
local function sameGroup(a, b)
	return (a.zone ~= nil and a.zone == b.zone) or a.def.id == b.def.id
end

local function allies(mob, radius)
	local out = {}
	local p = mob.root.Position
	for _, o in pairs(mobs) do
		if o ~= mob and not o.dead and o.root and o.root.Parent and not BUSY[o.state] and sameGroup(mob, o) and (o.root.Position - p).Magnitude <= radius then
			table.insert(out, o)
		end
	end
	return out
end

-- profile counters for later (L2 faction memory): spared, robbed, ruthless (cut down after it gave up)
function B.Deed(player, kind, def)
	local p = R.PlayerService.Profile(player)
	if p then
		p.deeds = p.deeds or {}
		p.deeds[kind] = (p.deeds[kind] or 0) + 1
	end
	pcall(R.RepService.OnDeed, player, kind, def) -- L2 faction memory
	local crewDeed = kind == "spared" and "Spare" or kind == "robbed" and "RobShip" or kind == "arrested" and "Arrest"
	if crewDeed then
		pcall(R.RecruitService.Ideal, player, crewDeed) -- N6
	end
	local lk = kind == "spared" and "Spare" or kind == "robbed" and "Rob" or kind == "arrested" and "Arrest"
	if lk and def then
		pcall(R.LegendService.Event, player, lk, def.id) -- U1 Legends
	end
end

-- ===== senses =====
local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Include
local function clearLine(mob, root)
	local world = workspace:FindFirstChild("World")
	if not world then
		return true
	end
	losParams.FilterDescendantsInstances = { world }
	local from = mob.root.Position + Vector3.new(0, 1.5, 0)
	local to = root.Position + Vector3.new(0, 1, 0)
	local hit = workspace:Raycast(from, to - from, losParams)
	return hit == nil or hit.Distance > (to - from).Magnitude - 2
end

local function sightOf(mob, mult)
	local base = mob.def.aggroRadius or 26
	local k = mob.drowsy or 1 -- U6: asleep in camp (MobLife) = sees you much later
	return base * A.SightMult * (mult or 1) * k, base * A.Near * k
end

local function inCone(mob, root)
	local off = flat(root.Position - mob.root.Position)
	local look = flat(mob.root.CFrame.LookVector)
	if off.Magnitude < 0.1 or look.Magnitude < 0.1 then
		return true
	end
	return off.Unit:Dot(look.Unit) >= math.cos(math.rad(A.SightHalf))
end

-- 0.1.397: does this monster hunt this player (a Relic Seeker seen by Marines, Services/HuntService)? -> heat, hunt
local function huntHeat(mob, pl)
	local HS = R.HuntService
	if not HS then
		return nil
	end
	local ok, heat, hunt = pcall(HS.Hunts, mob, pl)
	if ok then
		return heat, hunt
	end
	return nil
end

-- L2: a hostile faction spots you from farther (Factions.SightMult by RepTier); a hunter by its heat (the larger)
local function sees(mob, pl, root)
	local mult = Factions.SightMult[MS.RepTier(mob, pl)]
	local heat = huntHeat(mob, pl)
	if heat then
		mult = math.max(mult or 1, heat.sight)
	end
	local sight, near = sightOf(mob, mult)
	local d = flat(root.Position - mob.root.Position).Magnitude
	if d <= near then
		return true, d
	end
	return d <= sight and inCone(mob, root) and clearLine(mob, root), d
end

local function suspect(mob, pl, at, now)
	if mob.state == "fight" or mob.state == "retreat" then
		return
	end
	setState(mob, "suspect")
	mob.suspectOf = pl
	mob.suspectUntil = now + A.SuspectTime
	if mob.hum then
		mob.hum:MoveTo(mob.root.Position)
	end
	face(mob, at)
	if now - (mob.lookedAt or -99) >= A.LookEvery then
		mob.lookedAt = now
		Net.FX("MobAlert", { model = mob.model, text = "?" }, mob.root.Position, 200)
	end
end

-- L2 faction memory: aggressive monsters fight, and so does any faction monster that holds a grudge (Hostile-)
function wantsFight(mob, pl)
	if MS.CowedBy(mob, pl) then
		return false
	end
	-- 0.1.397: a hunter (Marine) fights a hunted Relic Seeker on sight, even when it is normally peaceful
	return mob.def.aggro or MS.RepTier(mob, pl) <= -1 or huntHeat(mob, pl) ~= nil
end

-- a grudge: "IT'S YOU!" the first time it spots you. 0.1.397: a hunter shouts its hunt line instead, marks the chase
-- as a hunt (B.HuntStep may give it up) and the player gets the SPOTTED warning
function spotted(mob, pl)
	local heat, hunt = huntHeat(mob, pl)
	if heat then
		mob.huntOf, mob.huntSeenAt = pl, nil
		pcall(R.HuntService.Spot, pl, mob.def.name)
	end
	if MS.RepTier(mob, pl) <= -1 and mob.grudgeSaid ~= pl then
		mob.grudgeSaid = pl
		say(mob, "IT'S YOU!")
	elseif heat and mob.huntSaid ~= pl then
		mob.huntSaid = pl
		say(mob, R.HuntService.Line(hunt, "shouts") or "!")
	end
end

-- 0.1.397: a hunt chase (started by spotted) goes on while the hunter keeps the player in sight. Out of its sight
-- (line of sight or range) for heat.lose s, or the player safe / pardoned = it gives up (returns false: the caller
-- drops the target). Once the player has hurt it, it is a normal fight (no lose timer).
function B.HuntStep(mob, troot, now)
	local pl = mob.huntOf
	if not pl then
		return true
	end
	if pl ~= mob.target or (mob.damageBy and (mob.damageBy[pl] or 0) > 0) then
		mob.huntOf = nil
		return true
	end
	local heat, hunt = huntHeat(mob, pl)
	if not heat then
		mob.huntOf = nil
		say(mob, "...")
		return false -- safe zone, home island, pardoned
	end
	local sight = sightOf(mob, heat.sight)
	local d = flat(troot.Position - mob.root.Position).Magnitude
	if d <= sight * 1.25 and clearLine(mob, troot) then
		mob.huntSeenAt = now
		pcall(R.HuntService.Spot, pl, mob.def.name)
		return true
	end
	mob.huntSeenAt = mob.huntSeenAt or now
	if now - mob.huntSeenAt >= heat.lose then
		mob.huntOf, mob.huntSeenAt = nil, nil
		say(mob, R.HuntService.Line(hunt, "lost") or "?")
		Net.FX("MobAlert", { model = mob.model, text = "?" }, mob.root.Position, 200)
		return false
	end
	return true
end

-- Friendly+: a monster of your friends' faction that sees you says hello now and then
function greet(mob, now)
	if not Factions.Of[mob.def.id] or now - (mob.greetedAt or -999) < Factions.GreetEvery then
		return
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		local ok, root = MS.ValidTarget(mob, pl)
		if ok and MS.RepTier(mob, pl) >= 1 and flat(root.Position - mob.root.Position).Magnitude <= (mob.def.aggroRadius or 26) and inCone(mob, root) then
			mob.greetedAt = now
			face(mob, root.Position)
			say(mob, MS.RepTier(mob, pl) >= 2 and "AN HONOR!" or "AHOY!")
			return
		end
	end
end

-- idle / suspect: returns a player to fight (aggressive monsters that saw someone), else nil
function B.Sense(mob, now)
	local def = mob.def
	if mob.state == "fight" or mob.state == "retreat" then
		setState(mob, "idle")
	end
	if mob.state == "suspect" then
		local pl = mob.suspectOf
		local ok, root = MS.ValidTarget(mob, pl)
		if ok then
			face(mob, root.Position)
			if wantsFight(mob, pl) and sees(mob, pl, root) then
				spotted(mob, pl)
				return pl
			end
		end
		if not ok or now >= mob.suspectUntil then
			setState(mob, "idle")
			mob.suspectOf = nil
		end
		return nil
	end
	local best, bestD, heard, heardD
	for _, pl in ipairs(Players:GetPlayers()) do
		local ok, root = MS.ValidTarget(mob, pl)
		if ok and not MS.CowedBy(mob, pl) then
			local d = flat(root.Position - mob.root.Position).Magnitude
			if wantsFight(mob, pl) and d < (bestD or math.huge) and sees(mob, pl, root) then
				best, bestD = pl, d
			elseif d <= A.HearRadius * (mob.drowsy or 1) and d < (heardD or math.huge) then
				local v = root.AssemblyLinearVelocity
				if flat(v).Magnitude > A.HearSpeed then
					heard, heardD = pl, d
				end
			end
		end
	end
	if best then
		spotted(mob, best)
		return best
	end
	greet(mob, now)
	if heard then
		local root = R.PlayerService.Root(heard)
		if root then
			suspect(mob, heard, root.Position, now)
		end
	end
	return nil
end

-- a fight: monsters of OTHER groups within HearRadius turn to look (their own group is called by OnProvoke)
function B.Noise(mob, player)
	local now = os.clock()
	local root = R.PlayerService.Root(player)
	if not root or not mob.root then
		return
	end
	local p = mob.root.Position
	for _, o in pairs(mobs) do
		if o ~= mob and not o.dead and o.root and o.target == nil and uses(o) and not BUSY[o.state] and o.state ~= "suspect" and not sameGroup(mob, o) and (o.root.Position - p).Magnitude <= A.HearRadius then
			suspect(o, player, root.Position, now)
		end
	end
end

-- ===== morale =====
local function breakNow(mob)
	local from = mob.target and R.PlayerService.Root(mob.target)
	mob.target = nil
	mob.blockStart, mob.blockUntil = nil, nil
	if mob.hum then
		Anim.Stop(mob.hum, "Guard_Block", 0.1)
	end
	if humanoidLike(mob.def) then
		B.Surrender(mob, from and from.Position)
	else
		B.Flee(mob, from and from.Position)
	end
end

-- 0.1.43 (owner: bandits died before they could give up, a strong player kills in one blow): a blow that would kill a
-- humanoid that can still break may make it yield instead, once per life
function B.LastBreath(mob, player)
	if not canBreak(mob) or BUSY[mob.state] or mob.lastBreath or not humanoidLike(mob.def) then
		return false
	end
	mob.lastBreath = true
	mob.power = mob.power or Formulas.MonsterPower(mob.def)
	local k = MO.YieldOnKill
	if (player:GetAttribute("Power") or 0) / math.max(1, mob.power) > MO.OutclassRatio then
		k += MO.YieldOutclassed
	end
	if (mob.morale or MO.Start) < MO.Start * 0.5 then
		k += MO.YieldLowMorale
	end
	if math.random() >= k then
		return false
	end
	mob.morale = 0
	breakNow(mob)
	return true
end

local function lower(mob, amount)
	if not canBreak(mob) or BUSY[mob.state] then
		return
	end
	mob.morale = math.max(0, (mob.morale or MO.Start) - amount)
end

-- ===== L3 factions clash (0.1.47, docs/Plan-LivingWorld.md) =====
-- mob.foe = another monster it fights: an enemy-faction monster it spotted (Clash.SpotRadius, line of sight), one that
-- hit it, or the one attacking a player its own faction likes (Friendly+: they come to help, "WE'VE GOT YOU!").
local CL = A.Clash
local function factionOf(mob)
	return Factions.Of[mob.def.id]
end
local function foeOk(mob)
	local f = mob.foe
	return f ~= nil and not f.dead and f.root ~= nil and f.root.Parent ~= nil and not BUSY[f.state]
		and (f.root.Position - mob.home).Magnitude <= CL.Leash
end
local function free(o)
	return o.target == nil and not foeOk(o) and not o.dead and o.root ~= nil and uses(o) and not BUSY[o.state]
end

-- `mob` started fighting `player`: the monsters of the faction that opposes mob's and likes the player join in
local function assist(mob, player)
	local f = factionOf(mob)
	local friend = f and Factions.Enemy[f]
	if not friend or not mob.root or (player:GetAttribute("RepTier_" .. friend) or 0) < 1 then
		return
	end
	local p, shouted = mob.root.Position, false
	for _, o in pairs(mobs) do
		if factionOf(o) == friend and free(o) and (o.root.Position - p).Magnitude <= CL.AssistRadius then
			o.foe = mob
			if not shouted then
				shouted = true
				say(o, "WE'VE GOT YOU!")
			end
		end
	end
end

local function spotFoe(mob)
	local f = factionOf(mob)
	local enemy = f and Factions.Enemy[f]
	if not enemy then
		return nil
	end
	local best, bestD = nil, CL.SpotRadius
	for _, o in pairs(mobs) do
		if o ~= mob and factionOf(o) == enemy and not o.dead and o.root and not BUSY[o.state] then
			local d = (o.root.Position - mob.root.Position).Magnitude
			if d < bestD and clearLine(mob, o.root) then
				best, bestD = o, d
			end
		end
	end
	return best
end

-- MonsterService.step asks this when the monster has no player to fight: true = it is fighting a monster this step
function B.FoeStep(mob, now)
	if not uses(mob) or BUSY[mob.state] then
		return false
	end
	if not foeOk(mob) then
		mob.foe = nil
		if now < (mob.clashScan or 0) then
			return false
		end
		mob.clashScan = now + CL.ScanEvery
		mob.foe = spotFoe(mob)
		if not mob.foe then
			return false
		end
		Net.FX("MobAlert", { model = mob.model }, mob.root.Position, 250)
	end
	setState(mob, "fight")
	local f = mob.foe
	if Reach.Gap(mob.root.Position, f.model) > mob.def.attackRange then
		mob.hum.WalkSpeed = mob.def.moveSpeed * A.ChaseMult
		Nav.Go(mob, f.root.Position, now, true)
	else
		Nav.Halt(mob)
		face(mob, f.root.Position)
		if now - mob.lastAttack >= mob.def.attackSpeed then
			mob.lastAttack = now
			MS.Swing(mob, f.root.Position, function()
				MS.MobHit(mob, f)
			end, nil, f.model)
		end
	end
	return true
end

function B.OnProvoke(mob, player)
	pcall(assist, mob, player)
	if not uses(mob) then
		return
	end
	setState(mob, "fight")
	mob.suspectOf = nil
	-- sizing the player up: a far stronger one shakes it (Power: PlayerService attribute vs Formulas.MonsterPower)
	mob.power = mob.power or Formulas.MonsterPower(mob.def)
	local ratio = (player:GetAttribute("Power") or 0) / math.max(1, mob.power)
	if ratio > MO.OutclassRatio and not mob.sizedUp then
		mob.sizedUp = true
		lower(mob, MO.Outclassed * math.min(2, ratio / MO.OutclassRatio))
	end
	-- U6: a camp member whistles first, its mates then come one at a time (MobLife.Alarm); beasts keep the pack call
	local okL, handled = pcall(function()
		return MS.Life.Alarm(mob, player)
	end)
	if okL and handled then
		return
	end
	-- the pack joins in (aggressive ones only: passive herds were the "mobbed new players" problem of v0.25.4)
	for _, o in ipairs(allies(mob, A.CallRadius)) do
		if o.target == nil and o.def.aggro then
			task.delay(0.2 + math.random() * 0.4, function()
				if not o.dead then
					MS.Provoke(o, player)
				end
			end)
		end
	end
end

function B.OnDeath(mob, killer)
	if not mob.root then
		return
	end
	local p = mob.root.Position
	local leader = mob.def.mini ~= nil
	-- 0.1.131 (owner: a monkey joined a human fight): only the chief's OWN kin react to its death: its group, its faction,
	-- or beasts of the same shape (a monkey king's monkeys). Before, every thinking monster within LeaderRadius lost
	-- heart AND was provoked at the killer, so wild animals near a slain mini boss charged in.
	local myFaction = factionOf(mob)
	local myShape = mob.def.style and mob.def.style.shape
	local function kin(o)
		if sameGroup(mob, o) then
			return true
		end
		if myFaction then
			return factionOf(o) == myFaction
		end
		return not humanoidLike(mob.def) and factionOf(o) == nil and o.def.style and o.def.style.shape == myShape
	end
	for _, o in pairs(mobs) do
		if o ~= mob and not o.dead and o.root and uses(o) then
			local d = (o.root.Position - p).Magnitude
			if leader and d <= MO.LeaderRadius and kin(o) then
				lower(o, MO.LeaderDied)
				if mob.def.mini and o.target == nil and killer then
					MS.Provoke(o, killer) -- the chief is down: everyone turns on the one who did it
				end
			elseif d <= A.CallRadius * 1.5 and sameGroup(mob, o) then
				lower(o, MO.AllyDied)
				if killer and o.target == nil and o.def.aggro and d <= A.CallRadius then
					MS.Provoke(o, killer)
				end
			end
		end
	end
end

-- idle: morale creeps back, the low-HP retreat may happen again once healed to full
function B.Calm(mob, now)
	if mob.state == "fight" or mob.state == "retreat" then
		setState(mob, "idle")
	end
	mob.morale = math.min(MO.Start, (mob.morale or MO.Start) + MO.Recover * 0.2)
	if mob.hp >= mob.maxHp then
		mob.lowHpDone = nil
		mob.sizedUp = nil
	end
end

-- ===== fighting =====
-- true = the brain moved the monster this step (MonsterService skips its chase / attack)
function B.Fight(mob, troot, now)
	if not uses(mob) then
		return false
	end
	if mob.state ~= "fight" and mob.state ~= "retreat" then
		setState(mob, "fight")
	end
	if canBreak(mob) and mob.morale <= 0 then
		breakNow(mob)
		return true
	end
	-- low HP: shaken, and it runs to an ally of its group (calling it in) for a few seconds
	if not mob.lowHpDone and mob.hp < mob.maxHp * A.RetreatHp then
		mob.lowHpDone = true
		lower(mob, MO.LowHp)
		if canBreak(mob) and mob.morale <= 0 then
			breakNow(mob)
			return true
		end
		local best, bestD = nil, 80
		for _, o in ipairs(allies(mob, 80)) do
			local d = (o.root.Position - mob.root.Position).Magnitude
			if d < bestD then
				best, bestD = o, d
			end
		end
		if best and bestD > 10 then
			mob.backUntil, mob.backHoldAt = nil, nil
			faceFree(mob) -- a low-HP run to an ally turns and runs
			setState(mob, "retreat")
			mob.retreatTo = best
			mob.retreatUntil = now + A.RetreatTime
			mob.blockStart, mob.blockUntil = nil, nil
			say(mob, "HELP!")
			if best.target == nil and mob.target then
				MS.Provoke(best, mob.target)
			end
		end
	end
	if mob.state == "retreat" then
		local to = mob.retreatTo
		if now < mob.retreatUntil and to and not to.dead and to.root and (to.root.Position - mob.root.Position).Magnitude > 8 then
			mob.hum.WalkSpeed = mob.def.moveSpeed * 1.25
			Nav.Go(mob, to.root.Position, now, true)
			return true
		end
		mob.hum.WalkSpeed = mob.def.moveSpeed
		setState(mob, "fight")
	end
	-- stepping back after a swing: backpedals facing the player (face lock), then holds its ground a beat
	if mob.backUntil then
		if now < mob.backUntil then
			if mob.backHoldAt and now >= mob.backHoldAt then
				mob.backHoldAt = nil
				mob.hum:MoveTo(mob.root.Position)
			end
			return true
		end
		mob.backUntil, mob.backHoldAt = nil, nil
		if mob.backSlow then
			mob.backSlow = nil
			mob.hum.WalkSpeed = mob.def.moveSpeed
		end
	end
	-- guard up: faces the player and does not swing
	if mob.blockUntil and mob.blockStart and now >= mob.blockStart then
		if now < mob.blockUntil then
			mob.hum:MoveTo(mob.root.Position)
			face(mob, troot.Position)
			return true
		end
		mob.blockStart, mob.blockUntil = nil, nil
		Anim.Stop(mob.hum, "Guard_Block", 0.15)
	end
	return false
end

-- right after a swing: humanoids sometimes step back (spacing) or raise a guard once the swing is done
function B.AfterSwing(mob, troot, now)
	if not canGuard(mob) or mob.state ~= "fight" then
		return
	end
	local G = A.Block
	if math.random() < A.BackOffChance then
		local away = flat(mob.root.Position - troot.Position)
		if away.Magnitude > 0.1 then
			-- 0.1.327 (owner): it used to turn its back, walk off and turn round again (read as walking in circles).
			-- Now, once the swing's strike is out, it backpedals facing the player, then holds before it closes in.
			local BS = A.BackStep
			local strike = mob.swingStrike or Anim.Strike(mob.attackClip or "Mon_Attack") -- 0.1.347: the clip just swung
			mob.backUntil = now + strike + BS.Time + BS.Hold
			mob.backHoldAt = now + strike + BS.Time
			B.FaceLock(mob, troot, now, strike + BS.Time + BS.Hold)
			task.delay(strike, function()
				if mob.dead or not mob.hum or not mob.root or mob.backUntil == nil or mob.state ~= "fight" then
					return
				end
				local back = flat(mob.root.Position - troot.Position)
				back = back.Magnitude > 0.1 and back.Unit or away.Unit
				mob.backSlow = true
				mob.hum.WalkSpeed = mob.def.moveSpeed * BS.Speed
				mob.hum:MoveTo(mob.root.Position + back * A.BackOffDist)
			end)
		end
	elseif now >= (mob.blockReadyAt or 0) and math.random() < G.Chance then
		local after = math.max(0.6, (mob.swingStrike or 0) + 0.15) -- after the swing's strike
		local start = now + after
		mob.blockStart, mob.blockUntil = start, start + G.Time
		mob.blockReadyAt = start + G.Time + G.Cooldown
		mob.posture = 0
		task.delay(after, function()
			if not mob.dead and mob.blockStart == start and mob.hum then
				Anim.Play(mob.hum, "Guard_Block", { fade = 0.1 })
			end
		end)
	end
end

-- 0.1.347 (owner: "when it blocks, let me see it"): a reflex guard like a player's. A free humanoid fighter that takes
-- a plain blow from the front may throw its guard up right away (Block.React): the rest of the string is blocked
-- (BLOCK sparks + ShieldBlock sound, Guard FX) until a heavy blow / finisher breaks it. Not mid-swing, staggered or open.
local function reactGuard(mob, attacker, heavy, now)
	local G = A.Block
	if heavy or not G.React or not canGuard(mob) or mob.state ~= "fight" or mob.dead or not mob.root then
		return
	end
	if now < (mob.blockReadyAt or 0) or now < (mob.swingUntil or 0) or now < (mob.knockUntil or 0)
		or now < (mob.staggerUntil or 0) or now < (mob.openUntil or 0) or math.random() > G.React then
		return
	end
	local aroot = R.PlayerService.Root(attacker)
	if not aroot then
		return
	end
	local to = flat(aroot.Position - mob.root.Position)
	local look = flat(mob.root.CFrame.LookVector)
	if to.Magnitude < 0.1 or look.Magnitude < 0.1 or to.Unit:Dot(look.Unit) < 0.2 then
		return
	end
	mob.blockStart, mob.blockUntil = now, now + G.Time
	mob.blockReadyAt = now + G.Time + G.Cooldown
	mob.posture = 0
	mob.comboN = nil -- the guard breaks its own string off
	mob.hum:MoveTo(mob.root.Position)
	Anim.Play(mob.hum, "Guard_Block", { fade = 0.06 })
end

local function guardBreak(mob, at)
	mob.blockStart, mob.blockUntil = nil, nil
	mob.posture = 0
	mob.knockUntil = math.max(mob.knockUntil or 0, os.clock() + A.Block.BreakStun)
	if mob.hum then
		Anim.Stop(mob.hum, "Guard_Block", 0.05)
		mob.hum:MoveTo(mob.root.Position)
	end
	Net.FX("Guard", { kind = "break", pos = at }, at, 200)
end

-- CombatService.hitTarget, before the damage lands: a blow from the front into a raised guard is cut down.
-- heavy = Heavy Attack / strong skill (knockPower >= 2): breaks the guard at once. Returns the damage (+ "block").
function B.Guard(mob, attacker, dmg, heavy)
	local now = os.clock()
	if not mob.blockStart or now < mob.blockStart or now > mob.blockUntil or mob.dead or not mob.root then
		pcall(reactGuard, mob, attacker, heavy, now) -- this blow lands; the guard is up for the next ones
		return dmg
	end
	local aroot = R.PlayerService.Root(attacker)
	if not aroot then
		return dmg
	end
	local to = flat(aroot.Position - mob.root.Position)
	local look = flat(mob.root.CFrame.LookVector)
	if to.Magnitude > 0.1 and look.Magnitude > 0.1 and to.Unit:Dot(look.Unit) < 0.2 then
		return dmg -- from the side / behind: the guard does not cover it
	end
	local at = mob.root.Position + mob.root.CFrame.LookVector * 1.6 + Vector3.new(0, 1.5, 0)
	if heavy then
		guardBreak(mob, at)
		return dmg
	end
	mob.posture = (mob.posture or 0) + A.Block.PostureHit + dmg / math.max(1, mob.maxHp) * 160
	if mob.posture >= A.Block.PostureMax then
		guardBreak(mob, at)
		return dmg
	end
	Net.FX("Guard", { kind = "block", pos = at }, at, 200)
	return math.max(1, math.floor(dmg * A.Block.Mult)), "block"
end

-- ===== breaking =====
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
-- a step away from `from` that stays on land (tries turning left / right when the way ahead is sea or a drop)
local function awayStep(mob, from, dist)
	local me = mob.root.Position
	local dir = flat(me - (from or (me - mob.root.CFrame.LookVector)))
	dir = dir.Magnitude > 0.1 and dir.Unit or flat(mob.root.CFrame.LookVector).Unit
	local world = workspace:FindFirstChild("World")
	groundParams.FilterDescendantsInstances = { world }
	for _, a in ipairs({ 0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4 }) do
		local d = CFrame.Angles(0, a, 0):VectorToWorldSpace(dir)
		local to = me + d * dist
		local hit = world and workspace:Raycast(to + Vector3.new(0, 12, 0), Vector3.new(0, -30, 0), groundParams)
		if hit and hit.Material ~= Enum.Material.Water and hit.Position.Y > 1 then
			return hit.Position
		end
	end
	return me
end

function B.Flee(mob, from)
	setState(mob, "flee")
	mob.fleeFrom = from
	mob.fleeUntil = os.clock() + A.Flee.Time
	mob.hum.WalkSpeed = mob.def.moveSpeed * A.Flee.Speed
	say(mob, "RUNS AWAY!")
end

function B.Surrender(mob, from)
	setState(mob, "surrender")
	mob.surrenderAt = os.clock()
	mob.hum:MoveTo(mob.root.Position)
	if from then
		face(mob, from)
	end
	mob.model:SetAttribute("Surrender", true)
	say(mob, "I YIELD!")
	if mob.model:GetAttribute("R15Mob") then
		Anim.Play(mob.hum, "Mob_Yield", { fade = 0.25 })
	end
	-- a white rag on a stick planted beside it (welded to the root, so it reads the same whatever the pose)
	local flag = Instance.new("Model")
	flag.Name = "WhiteFlag"
	local function part(size, cf, color, mat)
		local p = Instance.new("Part")
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.Parent = flag
		local w = Instance.new("WeldConstraint")
		w.Part0 = mob.root
		w.Part1 = p
		w.Parent = p
	end
	local _, size = mob.model:GetBoundingBox()
	local h = size.Y + 1.5
	local base = mob.root.CFrame * CFrame.new(1.8, 0, -0.4)
	local foot = mob.root.Position.Y - size.Y * 0.45
	local poleCf = CFrame.new(base.Position.X, foot + h / 2, base.Position.Z) * (base - base.Position)
	part(Vector3.new(0.3, h, 0.3), poleCf, Color3.fromRGB(120, 86, 52), Enum.Material.Wood)
	part(Vector3.new(0.12, 1.5, 2.2), poleCf * CFrame.new(0, h / 2 - 0.9, 1.15), Color3.fromRGB(245, 245, 240), Enum.Material.Plaster)
	flag.Parent = mob.model
	-- the choice: ROB (EXP + its loot) or SPARE (EXP only), answered with the YieldChoice request (MonsterService)
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "YieldPrompt"
	pp.ActionText = "Rob or Spare"
	pp:SetAttribute("MarineText", "Arrest or Spare") -- F5b: a Marine sees (and answers) ARREST instead of ROB (Interact)
	pp.ObjectText = mob.def.name
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 12
	pp.RequiresLineOfSight = false
	pp.Parent = mob.root
	pp.Triggered:Connect(function(pl)
		if mob.state == "surrender" and not mob.dead then
			local marine = pl:GetAttribute("Faction") == "Marine"
			Net.Push(pl, "Prompt", { kind = "Surrender", uid = mob.uid, marine = marine or nil,
				text = mob.def.name .. (marine and " gives up! Put it in irons, or let it go?" or " gives up! Take what it carries, or let it go?") })
		end
	end)
end

-- spared / robbed / gave up waiting: drops the flag, runs off, gone in a puff (MS.Vanish -> respawns as usual)
function B.Leave(mob, from, robbed)
	setState(mob, "leave")
	mob.leaveUntil = os.clock() + 3.5
	local fromPos = from and typeof(from) == "Instance" and R.PlayerService.Root(from)
	mob.fleeFrom = fromPos and fromPos.Position or mob.fleeFrom
	mob.model:SetAttribute("Surrender", nil)
	local f = mob.model:FindFirstChild("WhiteFlag")
	if f then
		f:Destroy()
	end
	local pp = mob.root:FindFirstChild("YieldPrompt")
	if pp then
		pp:Destroy()
	end
	if mob.hum then
		Anim.Stop(mob.hum, "Mob_Yield", 0.2)
		mob.hum.WalkSpeed = mob.def.moveSpeed * 1.3
	end
	if robbed ~= nil then
		say(mob, robbed == "arrest" and "ARRESTED!" or robbed and "ROBBED!" or "THANK YOU!")
	end
end

-- surrender / flee / leave steps (MonsterService.step skips everything else while B.Busy)
function B.BusyStep(mob, now)
	if mob.state == "surrender" then
		mob.hum:MoveTo(mob.root.Position)
		if now - mob.surrenderAt > A.Surrender.Time then
			B.Leave(mob, nil, nil) -- nobody came to decide: it slips away
		end
	elseif mob.state == "flee" then
		if now >= mob.fleeUntil then
			setState(mob, "idle")
			mob.morale = MO.Start * 0.6
			mob.hum.WalkSpeed = mob.def.moveSpeed
			mob.wanderGoal = mob.home -- MonsterService walks it home through MobNav
			return
		end
		if now - (mob.lastMove or 0) > 0.6 or not mob.fleeTo then
			mob.lastMove = now
			mob.fleeTo = awayStep(mob, mob.fleeFrom, 18)
		end
		Nav.Go(mob, mob.fleeTo, now, true)
	elseif mob.state == "leave" then
		if now >= (mob.leaveUntil or 0) then
			MS.Vanish(mob)
			return
		end
		if now - (mob.lastMove or 0) > 0.6 or not mob.fleeTo then
			mob.lastMove = now
			mob.fleeTo = awayStep(mob, mob.fleeFrom, 18)
		end
		Nav.Go(mob, mob.fleeTo, now, true)
	end
end

return B
