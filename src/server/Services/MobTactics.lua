-- MobTactics (U2 adaptive combat AI, docs/Plan-Legends.md sec 2): monsters read how each player fights and answer it.
-- Not a service: MonsterService requires it (MS.Tac) and asks it from its AI step; numbers in GameConfig.MobAI.Adapt.
--   Tally per player: share = how much of their recent hits on monsters came from range; parries = recent parry times.
--   Guard Break: the player held Block >= Break.HoldFor s -> a slow, glowing blow that breaks the guard (GuardService
--     opts.breaks). A parry still beats it, so it punishes turtling, not skill.
--   Feint: the player parried Feint.Parries times lately -> the next swing winds up Feint.Delay s slower.
--   Leap (gap closer): a melee field monster jumps at a player who kites or shoots from Leap.Min..Max studs.
--   Deflect: humanoids swat ranged hits from the front ("DEFLECT!"), then stay open for Deflect.Cooldown s.
--   Dodge (0.1.95): field monsters Dodge.Level+ sometimes hop back out of a light melee hit ("DODGE!", no damage).
--   Pack: Pack.Min+ field monsters on one player take turns (Pack.Attackers swing at once); one flanker circles to the
--     player's back (a guard only covers the front) and may strike from there; the others circle at Pack.Ring.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Reach = require(ReplicatedStorage.Shared.Modules.Reach)
local Nav = require(script.Parent.MobNav)

local T = {}
local A = GameConfig.MobAI.Adapt
local R, Brain, mobs
local tally = {} -- player -> { share, parries = { os.clock() } }
local turns = {} -- player -> { [mob] = turn end }
local flanker = {} -- player -> mob
local rested = {} -- mob -> may take a turn again at

function T.Init(registry, brain, list)
	R, Brain, mobs = registry, brain, list
	Players.PlayerRemoving:Connect(function(p)
		tally[p], turns[p], flanker[p] = nil, nil, nil
	end)
end

local function tallyOf(player)
	local t = tally[player]
	if not t then
		t = { share = 0, parries = {} }
		tally[player] = t
	end
	return t
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function humanoidLike(def)
	local s = def.style and def.style.shape
	return s == "humanoid" or s == "fishman"
end

local function melee(mob)
	return (mob.def.attackRange or 0) <= 15
end

-- smart enough for the guard / feint tricks: humanoids of that level, elites (mini bosses) and bosses
local function cunning(mob, level)
	local d = mob.def
	return mob.veteran ~= nil or d.isBoss or d.mini or (humanoidLike(d) and (d.level or 0) >= level) -- U3: Veterans learned every trick
end

local function say(mob, text)
	local p = mob.root.Position
	Net.FX("Miss", { pos = p + Vector3.new(0, 4, 0), text = text }, p, 200)
end

-- ===== tally =====
-- every player hit on a monster (MS.Guard, before the damage): was it from range? Returns true when it was.
local function noteHit(mob, player)
	local root = R.PlayerService.Root(player)
	if not root or not mob.root then
		return false
	end
	local ranged = Reach.Gap(root.Position, mob.model) > A.RangedDist
	local t = tallyOf(player)
	t.share += ((ranged and 1 or 0) - t.share) * A.ShareStep
	return ranged
end

function T.OnParried(_mob, player)
	table.insert(tallyOf(player).parries, os.clock())
end

local function recentParries(player, now)
	local list = tallyOf(player).parries
	for i = #list, 1, -1 do
		if now - list[i] > A.Feint.Window then
			table.remove(list, i)
		end
	end
	return #list
end

-- ===== Deflect (called by MS.Guard for every player hit on a monster) =====
-- returns true when the monster swats the hit away (the caller deals no damage)
function T.Deflect(mob, player)
	local ranged = noteHit(mob, player)
	local D = A.Deflect
	local now = os.clock()
	if not ranged or mob.dead or not mob.root or not cunning(mob, D.Level) or not melee(mob) then
		return false
	end
	if now < (mob.deflectReady or 0) or now < (mob.knockUntil or 0) or tallyOf(player).share < A.Share or math.random() > D.Chance then
		return false
	end
	local root = R.PlayerService.Root(player)
	local to = root and flat(root.Position - mob.root.Position)
	local look = flat(mob.root.CFrame.LookVector)
	if not to or to.Magnitude < 0.1 or look.Magnitude < 0.1 or to.Unit:Dot(look.Unit) < 0.3 then
		return false -- only from the front
	end
	mob.deflectReady = now + D.Cooldown
	local at = mob.root.Position + mob.root.CFrame.LookVector * 1.8 + Vector3.new(0, 1.5, 0)
	Net.FX("Guard", { kind = "block", pos = at }, at, 200)
	say(mob, "DEFLECT!")
	return true
end

-- ===== Dodge (0.1.95, Combat v4: monsters dodge too; called by MS.Guard after Deflect) =====
-- a light melee hit on a free field monster: Dodge.Chance (elites Dodge.Elite) it hops Dodge.Dist back (MS.Knockback
-- keeps it off cliffs, walls and the sea) and takes nothing. Never mid-swing, open, staggered or right after a dodge.
function T.Dodge(mob, player, heavy)
	local D = A.Dodge
	local d, now = mob.def, os.clock()
	-- 0.1.100 (owner): a monster that gave up (surrender / flee / leave = Brain.Busy) never rolls away
	if heavy or not D or mob.dead or not mob.root or d.isBoss or (d.level or 0) < D.Level or not melee(mob) or Brain.Busy(mob) then
		return false
	end
	if (d.style and (d.style.scale or 1) >= 2) or mob.sea or mob.chain or d.static or mob.opts.static then
		return false
	end
	if now < (mob.dodgeReady or 0) or now < (mob.knockUntil or 0) or now - (mob.lastAttack or 0) < D.Committed
		or now < (mob.openUntil or 0) or now < (mob.staggerUntil or 0) or math.random() > (d.mini and D.Elite or D.Chance) then
		return false
	end
	local root = R.PlayerService.Root(player)
	if not root or Reach.Gap(root.Position, mob.model) > A.RangedDist then
		return false -- shots and far skills are Deflect's business
	end
	mob.dodgeReady = now + D.Cooldown
	local from = mob.root.Position
	local to = R.MonsterService.Knockback(mob, root.Position, D.Dist, 1, D.Time)
	if not to or (mob.knockUntil or 0) <= now then
		return false -- no room behind it (wall, cliff, sea): it takes the hit
	end
	say(mob, "DODGE!")
	-- 0.1.99 (owner: the dodge was hard to see): every client tumbles a copy of it backward (VFX MobRoll)
	-- 0.1.103 (owner: it rolled on the spot, then warped): the copy travels from -> to itself (VFX MobRoll keyframes)
	Net.FX("MobRoll", { model = mob.model, dir = 1, time = 0.5, from = from, to = to }, from, 200)
	return true
end

-- ===== the next swing: nil (plain) | "break" | "feint" =====
function T.Pick(mob, player, now)
	if not player or not melee(mob) then
		return nil
	end
	local B, F = A.Break, A.Feint
	local held = R.GuardService.HeldFor(player)
	if held >= B.HoldFor and cunning(mob, B.Level) and now >= (mob.breakReady or 0) then
		mob.breakReady = now + B.Cooldown
		return "break"
	end
	if cunning(mob, F.Level) and now >= (mob.feintReady or 0) and recentParries(player, now) >= F.Parries and math.random() < F.Chance then
		mob.feintReady = now + F.Cooldown
		table.clear(tallyOf(player).parries) -- it waits for the player to start parrying again
		return "feint"
	end
	return nil
end

-- swing options for MS.Swing: { delay = extra wind-up s, opts for CombatService.MonsterHit, mult }
function T.SwingFor(mob, move)
	if move == "break" then
		say(mob, "GUARD BREAK!")
		Net.FX("MobTell", { model = mob.model, kind = "break", time = A.Break.WindUp }, mob.root.Position, 200)
		return { delay = A.Break.WindUp, hit = { breaks = true }, mult = A.Break.Mult }
	elseif move == "feint" then
		return { delay = A.Feint.Delay }
	end
	return nil
end

-- ===== Leap (gap closer), from the chase branch: true = it leapt (skip the walk this step) =====
local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Include
function T.Leap(mob, troot, player, dist, now)
	local L = A.Leap
	if not Brain.Uses(mob) or not melee(mob) or dist < L.Min or dist > L.Max or now < (mob.leapReady or 0) or now < (mob.knockUntil or 0) then
		return false
	end
	if dist < L.Far and tallyOf(player).share < A.Share then
		return false -- close and not shooting: just run
	end
	local world = workspace:FindFirstChild("World")
	local from = mob.root.Position + Vector3.new(0, 1.5, 0)
	if world then
		losParams.FilterDescendantsInstances = { world, workspace:FindFirstChild("Handmade") }
		local hit = workspace:Raycast(from, troot.Position - from, losParams)
		if hit then
			mob.leapReady = now + 1 -- something in the way: look again in a second
			return false
		end
	end
	-- never jump into the sea or off a drop: ground (not water) under the landing spot
	local land = troot.Position - flat(troot.Position - mob.root.Position).Unit * 4
	local ground = world and workspace:Raycast(land + Vector3.new(0, 4, 0), Vector3.new(0, -16, 0), losParams)
	if world and (not ground or ground.Material == Enum.Material.Water) then
		mob.leapReady = now + 2
		return false
	end
	mob.leapReady = now + L.Cooldown
	Nav.Halt(mob)
	mob.knockUntil = math.max(mob.knockUntil or 0, now + L.Tell + L.Air)
	local p = mob.root.Position
	Net.FX("Telegraph", { kind = "line", from = p - Vector3.new(0, 2.5, 0), to = troot.Position - Vector3.new(0, 2.5, 0), width = 3, time = L.Tell }, p, 250)
	say(mob, "!")
	task.delay(L.Tell, function()
		if mob.dead or not mob.root or not troot.Parent then
			return
		end
		local d = flat(troot.Position - mob.root.Position)
		if d.Magnitude < 1 then
			return
		end
		-- driven by a LinearVelocity on a ballistic arc (the humanoid's own air control would eat a plain velocity),
		-- like MS.Knockback; lands 4 studs short of the player
		local root = mob.root
		local go = d.Unit * math.max(0, d.Magnitude - 4) / L.Air
		local up = workspace.Gravity * L.Air * 0.5
		if not (mob.def.isBoss or (mob.def.style and (mob.def.style.scale or 1) >= 2)) then
			-- 0.1.100 (owner: it read as a front flip): a dive, arms first, over the jump, then a quick roll on landing.
			-- 0.1.103: the copy flies the same arc itself (peak g*Air^2/8), so it never rolls on the spot and warps
			Net.FX("MobRoll", { model = mob.model, dir = -1, time = L.Air + 0.32, dive = L.Air / (L.Air + 0.32), from = root.Position, to = root.Position + go * L.Air, arc = workspace.Gravity * L.Air * L.Air / 8 }, root.Position, 200)
		end
		root.CFrame = CFrame.lookAt(root.Position, root.Position + d)
		mob.hum:MoveTo(root.Position)
		local att = Instance.new("Attachment")
		att.Parent = root
		local lv = Instance.new("LinearVelocity")
		lv.Attachment0 = att
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.MaxForce = math.huge
		lv.Parent = root
		local t0 = os.clock()
		while os.clock() - t0 < L.Air and lv.Parent and not mob.dead do
			lv.VectorVelocity = go + Vector3.new(0, up - workspace.Gravity * (os.clock() - t0), 0)
			task.wait()
		end
		lv:Destroy()
		att:Destroy()
	end)
	return true
end

-- ===== Pack: take turns, flank, circle =====
-- pure turn pool (self-tested below): may `mob` swing at this player now? pool = { [mob] = turn end }
local function takeTurn(pool, mob, now, alive, P)
	for m, untilT in pairs(pool) do
		if now > untilT or not alive(m) then
			pool[m] = nil
			rested[m] = now + P.Rest
		end
	end
	if pool[mob] then
		return true
	end
	if now < (rested[mob] or 0) then
		return false
	end
	local n = 0
	for _ in pairs(pool) do
		n += 1
	end
	if n < P.Attackers then
		pool[mob] = now + P.Hold
		return true
	end
	return false
end
T._takeTurn = takeTurn

local function fighters(player, troot, P)
	local n = 0
	for _, o in pairs(mobs) do
		if o.target == player and not o.dead and o.root and Brain.Uses(o) and not Brain.Busy(o) and (o.root.Position - troot.Position).Magnitude <= P.Radius then
			n += 1
		end
	end
	return n
end

-- called at the top of the fight branch: true = it moved this step (circling / flanking), skip the normal chase + swing
function T.Pack(mob, troot, player, now)
	local P = A.Pack
	if not Brain.Uses(mob) or not melee(mob) or mob.def.mini then
		return false -- elites fight freely
	end
	mob.packCheck = mob.packCheck or 0
	if now >= mob.packCheck then
		mob.packCheck = now + 0.5
		mob.packed = fighters(player, troot, P) >= P.Min
	end
	if not mob.packed then
		return false
	end
	local pool = turns[player] or {}
	turns[player] = pool
	local alive = function(m)
		return not m.dead and m.target == player
	end
	if takeTurn(pool, mob, now, alive, P) then
		return false -- presser: chase and swing as usual
	end
	local fl = flanker[player]
	if not fl or not alive(fl) then
		flanker[player] = mob
		fl = mob
	end
	local look = flat(troot.CFrame.LookVector)
	look = look.Magnitude > 0.1 and look.Unit or Vector3.zAxis
	if fl == mob then
		-- the flanker: get behind the player, then strike from the blind spot (no turn needed)
		local spot = troot.Position - look * P.Flank
		if flat(spot - mob.root.Position).Magnitude < 3.5 then
			return false
		end
		mob.hum.WalkSpeed = mob.def.moveSpeed * GameConfig.MobAI.ChaseMult
		Nav.Go(mob, spot, now, true)
		return true
	end
	-- the rest circle at Ring, a step round each time, waiting for a turn
	local off = flat(mob.root.Position - troot.Position)
	off = off.Magnitude > 0.1 and off.Unit or -look
	mob.circleDir = mob.circleDir or (math.random() < 0.5 and -1 or 1)
	local ang = math.atan2(off.Z, off.X) + mob.circleDir * 0.5
	local spot = troot.Position + Vector3.new(math.cos(ang), 0, math.sin(ang)) * P.Ring
	mob.hum.WalkSpeed = mob.def.moveSpeed
	-- 0.1.327 (owner): stalking round the player (and backing out to the ring) keeps its face on them, no turn-and-walk
	Brain.FaceLock(mob, troot, now, 0.5)
	Nav.Go(mob, spot, now, true)
	return true
end

-- self-test of the turn pool: two at once, a third waits, a finished turn rests before the next
do
	local P = { Attackers = 2, Hold = 3, Rest = 1.5 }
	local pool, yes = {}, function()
		return true
	end
	local a, b, c = {}, {}, {}
	assert(takeTurn(pool, a, 0, yes, P) and takeTurn(pool, b, 0, yes, P) and not takeTurn(pool, c, 0, yes, P), "pack: 2 turns")
	assert(takeTurn(pool, c, 3.1, yes, P), "pack: c gets a turn after a and b end")
	assert(not takeTurn(pool, a, 3.2, yes, P), "pack: a rests")
	rested[a], rested[b], rested[c] = nil, nil, nil
end

return T
