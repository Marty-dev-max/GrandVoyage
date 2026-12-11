-- SeaBeastService (Sea Beasts v2, docs/Plan-SeaBeasts.md, owner 7 Dec 2026): the giant boss beasts of the Doldrums.
-- Real boss fights like the Bay Serpent but much harder: a full body (head + SerpentChain segments + tail), a
-- telegraphed kit per species (Config/SeaBeasts Moves + kit), 3 phases (60% / 30%: new moves, faster, enraged colors),
-- weak points (Exposed head x2, Lanternmaw's lure), Swallow (small ships held in the jaws until the crew breaks out),
-- whirlpool pull (Gulp), a wave that throws players off the deck, ship crush.
-- The server owns ONE invisible root Part (the head's hitbox, moved by AlignPosition / AlignOrientation like the Bay
-- Serpent) + attributes; Controllers/BeastBody draws the whole beast on every client from Assets.SeaBeasts, tinted
-- from LookSeed (Shared/Modules/BeastLook). HP, damage, rewards, card + boss bar stay in MonsterService (Spawn with
-- opts.model / static / onDamage). The Doldrums encounter (CalmTick, from ShipService.calmBeltTick) replaced the old
-- "a placeholder Leviathan every 4 s".
-- Model attributes: SeaBeast (species id), LookSeed, Tier, Scale, NeckOffset, BodyY, BodyRadius, BodyPts, Jaw (0..1.3),
-- Phase (1-3), Exposed, LureCharge (0..1), Swallow, Move, SeaState (rising / fight / diving / display), Gone.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local SB = require(Shared.Config.SeaBeasts)
local Vox = require(Shared.Config.SeaBeastVox)
local Monsters = require(Shared.Config.Monsters)
local GameConfig = require(Shared.Config.GameConfig)
local Net = require(Shared.Modules.Net)
local Chain = require(Shared.Modules.SerpentChain)
local Look = require(Shared.Modules.BeastLook)

local S = {}
local R
local SEA = GameConfig.SeaLevel
local WY = SEA + 0.4 -- telegraphs / splashes sit on the water
local UNPARRY = { unparryable = true }
local E, AI = SB.Encounter, SB.AI
local beasts = {} -- live beast records
local shipCd = setmetatable({}, { __mode = "k" }) -- ship -> os.clock() before which no new beast comes for it
local lastTell = {}

function S.Init(registry)
	R = registry
end

-- ===== helpers =====
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end
local function flatDist(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end
local function unitOr(v, fallback)
	return v.Magnitude > 1e-3 and v.Unit or fallback
end

local function shipOk(ship)
	return ship and ship.root and ship.root.Parent and not ship.sinking
end

-- where it is fighting: the ship it came for, else the player it focuses (Dev spawns without a ship)
local function targetPos(b)
	if shipOk(b.ship) then
		return b.ship.root.Position, b.ship.radius or 12
	end
	local r = b.focus and b.focus.Parent and R.PlayerService.Root(b.focus)
	if r then
		return r.Position, 6
	end
	return nil, 0
end

local function alivePlayers()
	local out = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local r = R.PlayerService.Root(pl)
		local h = R.PlayerService.Humanoid(pl)
		if r and h and h.Health > 0 and r.Position.Y < SEA + 90 and r.Position.Y > SEA - 40 then
			table.insert(out, { pl = pl, root = r, hum = h })
		end
	end
	return out
end

-- 0.1.370 (owner): sea monsters chase their prey until it is on land (Config/SeaBeasts Chase). "On land" = standing on
-- solid ground that is not a ship's deck (a dock, a beach, a rock), or inside an island's land circle and not in water.
-- Swimming, on a deck or in the air over the sea = still at sea. Also used by MonsterService's Bay Serpent.
local SeaZones = require(Shared.Modules.SeaZones)
function S.OnLand(player)
	local root = R.PlayerService.Root(player)
	local hum = R.PlayerService.Humanoid(player)
	if not root or not hum then
		return false
	end
	if R.ShipService.IsOnShip(player) then
		return false
	end
	local fm = hum.FloorMaterial
	if fm == Enum.Material.Water or hum:GetState() == Enum.HumanoidStateType.Swimming then
		return false
	end
	if fm ~= Enum.Material.Air then
		return true
	end
	return (SeaZones.OnIslandLand(root.Position))
end

-- the prey still counts: alive, in the game, not on land for longer than Chase.LandGrace (landT = a table the caller
-- keeps per hunter: [player] = os.clock() it was first seen on land)
function S.StillPrey(player, landT, now)
	if not player or not player.Parent then
		return false
	end
	local hum = R.PlayerService.Humanoid(player)
	if not hum or hum.Health <= 0 or not R.PlayerService.Root(player) then
		return false
	end
	if S.OnLand(player) then
		landT[player] = landT[player] or now
		return now - landT[player] < SB.Chase.LandGrace
	end
	landT[player] = nil
	return true
end

-- anyone aboard (a ship whose whole crew went ashore is no prey any more)
local function crewed(ship)
	for _, pl in ipairs(Players:GetPlayers()) do
		if R.ShipService.IsAboard(pl, ship) then
			return true
		end
	end
	return false
end

local function inCircle(center, radius)
	local out = {}
	for _, e in ipairs(alivePlayers()) do
		if flatDist(e.root.Position, center) <= radius then
			table.insert(out, e)
		end
	end
	return out
end

local function inLine(from, to, width)
	local out = {}
	local d = flat(to - from)
	local len = d.Magnitude
	if len < 0.1 then
		return out
	end
	local u = d.Unit
	for _, e in ipairs(alivePlayers()) do
		local rel = flat(e.root.Position - from)
		local along = rel:Dot(u)
		local side = (rel - u * along).Magnitude
		if along >= -width / 2 and along <= len + width / 2 and side <= width / 2 then
			table.insert(out, e)
		end
	end
	return out
end

local function airborne(e)
	return e.hum.FloorMaterial == Enum.Material.Air
end

local function phaseOf(b)
	return SB.Phases[b.phase] or SB.Phases[1]
end

-- shorter telegraphs when it is badly hurt
local function tt(b, t)
	return t * (b.phase >= 3 and 0.85 or 1)
end

local function hitPlayers(b, list, mult)
	for _, e in ipairs(list) do
		pcall(R.CombatService.MonsterHit, b.mob, e.pl, mult, UNPARRY)
	end
end

local function hitShips(b, list, frac, pieces, at)
	for _, ship in ipairs(list) do
		if shipOk(ship) then
			R.ShipService.DamageShip(ship, ship.maxHp * frac * phaseOf(b).ship, nil, nil)
			R.ShipService.Smash(ship, at or (ship.root.Position + Vector3.new(0, 3, 0)), pieces or 3)
		end
	end
end

-- a toast to everyone near the beast (throttled per text)
local function tell(b, text, kind, key)
	local pos = b.root.Position
	local now = os.clock()
	for _, pl in ipairs(Players:GetPlayers()) do
		local r = R.PlayerService.Root(pl)
		local k = pl.UserId .. (key or text)
		if r and flatDist(r.Position, pos) < 520 and now - (lastTell[k] or 0) > 3 then
			lastTell[k] = now
			R.PlayerService.Notify(pl, text, kind or "bad")
		end
	end
end

local function tele(b, data)
	data.dodge = true
	data.sea = true
	Net.FX("Telegraph", data, b.root.Position, 800)
end

-- beast-only moments drawn by Controllers/BeastBody (reliable: the body animation depends on them)
local function beastFx(b, move, data)
	data = data or {}
	data.model = b.model
	data.move = move
	Net.FX("BeastFX", data, b.root.Position, 900)
end

local function setJaw(b, v)
	b.model:SetAttribute("Jaw", v)
end

local function setState(b, st)
	b.state = st
	b.model:SetAttribute("SeaState", st)
end

-- the head's mouth in world space (marker from the generator)
local function mouthPos(b)
	return b.root.CFrame:PointToWorldSpace(b.mouth)
end

-- ===== movement overrides set by moves (each expires by itself) =====
-- hold = { pos = Vector3 | fn = function(now) -> Vector3, untilT, vel }   (where the head goes, flat)
-- yGoal = { y, untilT }   face = { dir, untilT }   pitch = { a, untilT }
local function hold(b, untilT, pos, vel, fn)
	b.hold = { pos = pos, fn = fn, untilT = untilT, vel = vel }
end
local function rise(b, h, untilT)
	b.yGoal = { y = SEA + h, untilT = untilT }
end

local function releaseShip(b)
	local sw = b.swallow
	if sw and sw.ship then
		sw.ship.beastHold = nil
	end
	b.swallow = nil
	b.model:SetAttribute("Swallow", false)
	for _, ship in pairs(R.ShipService.List()) do
		if ship.beastPullBy == b then
			ship.beastPull = nil
		end
	end
end

-- stop whatever move is going on (stagger, break free, dive)
local function cancel(b)
	b.moveId += 1
	b.hold, b.yGoal, b.face, b.pitch = nil, nil, nil, nil
	b.lure, b.crush = nil, nil
	releaseShip(b)
	setJaw(b, 0)
	b.model:SetAttribute("LureCharge", 0)
	b.model:SetAttribute("Move", "")
end

local function live(b, id)
	return not b.dead and not b.mob.dead and b.moveId == id and b.state == "fight"
end

-- head down on the water, x2 damage for t seconds
local function expose(b, t, at)
	local now = os.clock()
	b.exposedUntil = now + t
	b.model:SetAttribute("Exposed", true)
	local spot = at or b.root.Position
	hold(b, now + t, flat(spot), 60 * b.scale)
	rise(b, b.halfY * 0.35, now + t)
	b.pitch = { a = -0.18, untilT = now + t }
	b.busyUntil = math.max(b.busyUntil, now + t)
	b.nextMove = math.max(b.nextMove, now + t + 1.5)
	setJaw(b, 0.25)
	beastFx(b, "Exposed", { time = t })
	tell(b, "💥 Its head is down! Hit it now: x" .. SB.ExposedMult .. " damage!", "good", "beastExposed")
end

-- ===== moves =====
local MOVES = {}

function MOVES.Bite(b, id, c, now)
	local tpos, trad = targetPos(b)
	if not tpos then
		return
	end
	local t = tt(b, c.tele)
	local head = b.root.Position
	local dir = unitOr(flat(tpos - head), b.root.CFrame.LookVector)
	local from = Vector3.new(head.X, WY, head.Z)
	local to = Vector3.new(tpos.X, WY, tpos.Z) + dir * (trad * 0.5 + 6)
	local w = c.width * b.scale
	b.busyUntil = now + t + 0.8
	rise(b, b.sp.rear * b.scale, now + t)
	b.face = { dir = dir, untilT = now + t + 0.6 }
	b.pitch = { a = 0.12, untilT = now + t }
	setJaw(b, 1)
	tele(b, { kind = "line", from = from, to = to, width = w, time = t })
	Net.FX("MobAlert", { model = b.model }, head, 800)
	task.delay(t, function()
		if not live(b, id) then
			return
		end
		local t2 = os.clock()
		hold(b, t2 + 0.6, to, 220 * b.scale)
		rise(b, b.halfY * 0.4, t2 + 0.6)
		b.pitch = { a = -0.3, untilT = t2 + 0.5 }
		Net.FX("SerpentBite", { from = from, to = to }, to, 800)
		task.delay(0.28, function()
			if not live(b, id) then
				return
			end
			setJaw(b, 0)
			Net.FX("Splash", { pos = to }, to, 800)
			hitPlayers(b, inLine(from, to, w), c.hit)
			hitShips(b, R.ShipService.InLine(from, to, w), c.ship, 5, nil)
			if c.exposed then
				expose(b, c.exposed, to)
			end
		end)
	end)
end

function MOVES.Coil(b, id, c, now)
	local tpos, trad = targetPos(b)
	if not tpos or not b.pieces then
		return
	end
	local t = tt(b, c.tele)
	-- the loop of body nearest the ship rises and crashes down on its near side
	local best, bestD = b.pieces[math.ceil(#b.pieces / 2)], math.huge
	for i = 2, #b.pieces - 2 do
		local d = flatDist(b.pieces[i].pos, tpos)
		if d < bestD then
			best, bestD = b.pieces[i], d
		end
	end
	local toward = unitOr(flat(best.pos - tpos), Vector3.xAxis)
	local radius = c.radius * b.scale
	local center = Vector3.new(tpos.X, WY, tpos.Z) + toward * math.min(trad * 0.6, bestD)
	b.busyUntil = now + t + 0.6
	b.face = { dir = unitOr(flat(tpos - b.root.Position), b.root.CFrame.LookVector), untilT = now + t + 0.6 }
	rise(b, b.sp.rear * b.scale * 0.6, now + t)
	tele(b, { kind = "circle", pos = center, radius = radius, time = t })
	beastFx(b, "Coil", { pos = center, time = t, radius = radius })
	tell(b, "🐍 The coil is coming down: get to the far side of the deck!", "bad", "beastCoil")
	task.delay(t, function()
		if not live(b, id) then
			return
		end
		Net.FX("Slam", { pos = center + Vector3.new(0, 2, 0), radius = radius }, center, 800)
		Net.FX("Splash", { pos = center }, center, 800)
		hitPlayers(b, inCircle(center, radius), c.hit)
		hitShips(b, R.ShipService.InCircle(center, radius), c.ship, 5, center + Vector3.new(0, 3, 0))
	end)
end

function MOVES.Roar(b, id, c, now)
	local t = tt(b, c.tele)
	local head = b.root.Position
	local center = Vector3.new(head.X, WY, head.Z)
	local radius = c.radius * b.scale
	b.busyUntil = now + t + 0.8
	rise(b, b.sp.rear * b.scale * 1.05, now + t + 0.6)
	b.pitch = { a = 0.35, untilT = now + t + 0.6 }
	setJaw(b, 1.2)
	tele(b, { kind = "circle", pos = center, radius = radius, time = t })
	beastFx(b, "Roar", { pos = center, time = t, radius = radius })
	tell(b, "🗣️ It's about to ROAR: jump as the ring closes!", "bad", "beastRoar")
	task.delay(t, function()
		if not live(b, id) then
			return
		end
		for _, e in ipairs(inCircle(center, radius)) do
			if airborne(e) then
				Net.FX("Miss", { pos = e.root.Position + Vector3.new(0, 3, 0), text = "DODGED" }, e.root.Position, 200)
			else
				Net.Push(e.pl, "Stun", { seconds = c.stun })
			end
		end
		task.delay(0.6, function()
			if live(b, id) then
				setJaw(b, 0)
			end
		end)
	end)
end

function MOVES.Crush(b, id, c, now)
	local ship = b.ship
	if not shipOk(ship) then
		return MOVES.Coil(b, id, SB.Moves.Coil, now)
	end
	local t = tt(b, c.tele)
	local r = (ship.radius or 12) + b.spec.radius * 1.3
	local a0 = math.atan2(b.root.Position.Z - ship.root.Position.Z, b.root.Position.X - ship.root.Position.X)
	local w = (math.pi * 2.2) / t -- a little more than one lap: the body wraps the hull
	b.busyUntil = now + t + 0.6
	b.crush = { dealt = 0, need = b.mob.maxHp * c.breakFree }
	hold(b, now + t, nil, (w * r) * 1.5 + 30, function(tn)
		local a = a0 + w * (tn - now)
		local sp = ship.root.Position
		return Vector3.new(sp.X + math.cos(a) * r, 0, sp.Z + math.sin(a) * r)
	end)
	rise(b, b.sp.swim * b.scale * 0.7, now + t)
	tele(b, { kind = "circle", pos = Vector3.new(ship.root.Position.X, WY, ship.root.Position.Z), radius = r, time = t })
	beastFx(b, "Crush", { time = t })
	tell(b, "🐍 It's coiling round your ship! Hit it hard to break free!", "bad", "beastCrush")
	task.delay(t, function()
		if not live(b, id) or not b.crush then
			return
		end
		b.crush = nil
		if not shipOk(ship) then
			return
		end
		local sp = ship.root.Position
		Net.FX("Slam", { pos = sp + Vector3.new(0, 2, 0), radius = r }, sp, 800)
		hitPlayers(b, inCircle(sp, r), c.hit)
		hitShips(b, { ship }, c.ship, 8, nil)
		ship.slowUntil = os.clock() + c.slow
		tell(b, "⛓️ Your hull is crushed: the ship is slowed!", "bad", "beastCrushed")
	end)
end

local function chomp(b, id, c, now)
	-- a ship too big to swallow: the jaws come down on it
	local ship = b.ship
	local t = tt(b, c.tele)
	local sp = ship.root.Position
	local radius = (ship.radius or 12) + 6
	b.busyUntil = now + t + 0.8
	rise(b, b.sp.rear * b.scale * 1.1, now + t)
	b.face = { dir = unitOr(flat(sp - b.root.Position), b.root.CFrame.LookVector), untilT = now + t + 0.6 }
	setJaw(b, 1.3)
	tele(b, { kind = "circle", pos = Vector3.new(sp.X, WY, sp.Z), radius = radius, time = t })
	task.delay(t, function()
		if not live(b, id) or not shipOk(ship) then
			return
		end
		local at = ship.root.Position
		hold(b, os.clock() + 0.7, at, 200 * b.scale)
		rise(b, b.halfY * 0.6, os.clock() + 0.7)
		task.delay(0.3, function()
			if not live(b, id) or not shipOk(ship) then
				return
			end
			setJaw(b, 0)
			Net.FX("SerpentBite", { from = b.root.Position, to = at }, at, 800)
			hitPlayers(b, inCircle(at, radius), 1.8)
			hitShips(b, { ship }, c.chomp, 8, nil)
			expose(b, c.exposed * 0.5, at)
		end)
	end)
end

function MOVES.Swallow(b, id, c, now)
	local ship = b.ship
	if not shipOk(ship) then
		return MOVES.Bite(b, id, SB.Moves.Bite, now)
	end
	if (ship.radius or 12) > c.maxRadius * b.scale * (GameConfig.WorldScale or 1) then
		return chomp(b, id, c, now)
	end
	local t = tt(b, c.tele)
	local sp = ship.root.Position
	local center = Vector3.new(sp.X, WY, sp.Z)
	local radius = (ship.radius or 12) + 8
	b.busyUntil = now + t + 1
	rise(b, b.sp.rear * b.scale * 1.15, now + t)
	b.face = { dir = unitOr(flat(sp - b.root.Position), b.root.CFrame.LookVector), untilT = now + t + 1 }
	b.pitch = { a = 0.25, untilT = now + t }
	setJaw(b, 1.3)
	tele(b, { kind = "circle", pos = center, radius = radius, time = t })
	beastFx(b, "Swallow", { time = t })
	tell(b, "😱 It wants to SWALLOW your ship: sail out of the circle!", "bad", "beastSwallow")
	task.delay(t, function()
		if not live(b, id) or not shipOk(ship) then
			return
		end
		local at = ship.root.Position
		local t2 = os.clock()
		if flatDist(at, center) > radius then
			-- they got away: the jaws snap shut on empty water
			hold(b, t2 + 0.6, center, 200 * b.scale)
			rise(b, b.halfY * 0.5, t2 + 0.6)
			task.delay(0.3, function()
				if live(b, id) then
					setJaw(b, 0)
					Net.FX("Splash", { pos = center }, center, 800)
					tell(b, "🌊 Dodged! The jaws closed on empty water.", "good", "beastSwallowMiss")
				end
			end)
			return
		end
		-- caught: the head comes down over the ship and holds it
		b.swallow = { ship = ship, need = b.mob.maxHp * c.escape, dealt = 0, untilT = t2 + c.hold, nextTick = t2 + c.tick, c = c }
		ship.beastHold = { pos = at, untilT = t2 + c.hold + 0.2 }
		b.model:SetAttribute("Swallow", true)
		b.busyUntil = t2 + c.hold + 1
		b.nextMove = math.max(b.nextMove, t2 + c.hold + 3)
		hold(b, t2 + c.hold, nil, 200 * b.scale, function()
			return shipOk(ship) and ship.root.Position or at
		end)
		rise(b, b.halfY * 0.75, t2 + c.hold)
		setJaw(b, 0.55)
		Net.FX("SerpentBite", { from = b.root.Position, to = at }, at, 800)
		Net.FX("Splash", { pos = at }, at, 800)
		tell(b, "🦷 Your ship is in its jaws! Hit it hard to break free!", "bad", "beastSwallowed")
	end)
end

-- the swallow plays out over several steps (gnaw ticks, break out, time up)
local function swallowStep(b, now)
	local sw = b.swallow
	local ship, c = sw.ship, sw.c
	if not shipOk(ship) then
		releaseShip(b)
		return
	end
	local away = unitOr(flat(ship.root.Position - b.root.Position), Vector3.xAxis)
	if sw.dealt >= sw.need then
		releaseShip(b)
		ship.beastPush = { dir = away, speed = 60, untilT = now + 1.2, time = 1.2 }
		setJaw(b, 1)
		tell(b, "💪 You broke out of the jaws! It's stunned!", "good", "beastFree")
		expose(b, c.exposed, ship.root.Position + away * -10)
		return
	end
	if now >= sw.untilT then
		releaseShip(b)
		hitShips(b, { ship }, c.fail, 10, nil)
		hitPlayers(b, inCircle(ship.root.Position, (ship.radius or 12) + 6), 1.5)
		ship.beastPush = { dir = away, speed = 50, untilT = now + 1.2, time = 1.2 }
		setJaw(b, 1)
		task.delay(0.5, function()
			if not b.dead then
				setJaw(b, 0)
			end
		end)
		tell(b, "💀 It chewed up your hull and spat it out!", "bad", "beastSpat")
		return
	end
	if now >= sw.nextTick then
		sw.nextTick = now + c.tick
		hitShips(b, { ship }, c.gnaw, 1, nil)
		-- the jaw works on the hull
		setJaw(b, (b.model:GetAttribute("Jaw") or 0) > 0.4 and 0.3 or 0.6)
		local pct = math.floor(math.min(1, sw.dealt / math.max(1, sw.need)) * 100)
		tell(b, "🦷 Break out of the jaws! " .. pct .. "%", "bad", "beastJaws" .. math.floor(pct / 20))
	end
end

function MOVES.Lure(b, id, c, now)
	local t = tt(b, c.tele)
	local head = b.root.Position
	local radius = c.radius * b.scale
	b.busyUntil = now + t + 0.6
	b.lure = { dealt = 0, need = b.mob.maxHp * c.stagger, c = c }
	rise(b, b.sp.rear * b.scale, now + t)
	b.pitch = { a = 0.15, untilT = now + t }
	tele(b, { kind = "circle", pos = Vector3.new(head.X, WY, head.Z), radius = radius, time = t })
	beastFx(b, "Lure", { time = t })
	tell(b, "💡 Its lure is charging! Break it (x" .. c.weakMult .. " damage) or turn your back!", "bad", "beastLure")
	local t0 = now
	task.spawn(function()
		while live(b, id) and b.lure and os.clock() - t0 < t do
			b.model:SetAttribute("LureCharge", math.clamp((os.clock() - t0) / t, 0, 1))
			task.wait(0.1)
		end
	end)
	task.delay(t, function()
		if not live(b, id) or not b.lure then
			return
		end
		b.lure = nil
		b.model:SetAttribute("LureCharge", 0)
		local lp = b.root.CFrame:PointToWorldSpace(b.lurePos)
		beastFx(b, "LureFlash", { pos = lp, radius = radius })
		for _, e in ipairs(inCircle(b.root.Position, radius)) do
			local toLure = unitOr(flat(lp - e.root.Position), Vector3.xAxis)
			local facing = flat(e.root.CFrame.LookVector)
			if facing.Magnitude > 0.1 and facing.Unit:Dot(toLure) > 0.3 then
				Net.Push(e.pl, "Stun", { seconds = c.stun })
				R.PlayerService.Notify(e.pl, "😵 Blinded by the lure! (turn your back next time)", "bad")
			end
		end
	end)
end

function MOVES.Gulp(b, id, c, now)
	local t = tt(b, c.tele)
	local m = mouthPos(b)
	local center = Vector3.new(m.X, WY, m.Z)
	local radius = c.radius * b.scale
	local pull = c.pull * b.scale
	b.busyUntil = now + t + 0.6
	hold(b, now + t + 0.4, b.root.Position, 10)
	rise(b, b.halfY * 0.35, now + t + 0.4)
	b.pitch = { a = 0.2, untilT = now + t }
	setJaw(b, 1.3)
	tele(b, { kind = "circle", pos = center, radius = radius, time = t })
	beastFx(b, "Gulp", { pos = center, time = t, radius = pull })
	for _, ship in pairs(R.ShipService.List()) do
		if shipOk(ship) and flatDist(ship.root.Position, center) <= pull then
			ship.beastPull = { pos = center, speed = c.pullSpeed, untilT = now + t }
			ship.beastPullBy = b
		end
	end
	tell(b, "🌀 It's sucking the sea in: sail AWAY from its mouth!", "bad", "beastGulp")
	task.delay(t, function()
		if not live(b, id) then
			return
		end
		releaseShip(b)
		setJaw(b, 0)
		Net.FX("SerpentBite", { from = center + Vector3.new(0, 10, 0), to = center }, center, 800)
		Net.FX("Splash", { pos = center }, center, 800)
		hitPlayers(b, inCircle(center, radius), c.hit)
		hitShips(b, R.ShipService.InCircle(center, radius), c.ship, 8, nil)
	end)
end

function MOVES.Wave(b, id, c, now)
	local t = tt(b, c.tele)
	local head = b.root.Position
	local center = Vector3.new(head.X, WY, head.Z)
	local radius = c.radius * b.scale
	b.busyUntil = now + t + 0.8
	rise(b, b.sp.rear * b.scale * 1.1, now + t - 0.3)
	b.pitch = { a = 0.3, untilT = now + t - 0.3 }
	tele(b, { kind = "circle", pos = center, radius = radius, time = t })
	beastFx(b, "Wave", { pos = center, time = t, radius = radius })
	tell(b, "🌊 A huge wave is coming: get to the FAR side of the deck!", "bad", "beastWave")
	task.delay(t - 0.3, function()
		if live(b, id) then
			-- the belly flop: the whole front crashes down
			rise(b, b.halfY * 0.2, os.clock() + 1)
			b.pitch = { a = -0.25, untilT = os.clock() + 0.6 }
		end
	end)
	task.delay(t, function()
		if not live(b, id) then
			return
		end
		Net.FX("Splash", { pos = center }, center, 800)
		for _, e in ipairs(inCircle(center, radius)) do
			local dir = unitOr(flat(e.root.Position - center), Vector3.xAxis)
			pcall(R.CombatService.MonsterHit, b.mob, e.pl, c.hit, UNPARRY)
			Net.Push(e.pl, "Knock", { dir = dir, power = c.knock })
		end
		for _, ship in ipairs(R.ShipService.InCircle(center, radius)) do
			if shipOk(ship) then
				local dir = unitOr(flat(ship.root.Position - center), Vector3.xAxis)
				ship.beastPush = { dir = dir, speed = c.push, untilT = os.clock() + 1.5, time = 1.5 }
			end
		end
		hitShips(b, R.ShipService.InCircle(center, radius), c.ship, 3, nil)
	end)
end

function MOVES.Barrage(b, id, c, now)
	local tpos, trad = targetPos(b)
	if not tpos then
		return
	end
	local t = tt(b, c.tele)
	local radius = c.radius * b.scale
	local spots = {}
	-- one on the ship, the rest on players / around it
	table.insert(spots, Vector3.new(tpos.X, WY, tpos.Z))
	local near = inCircle(tpos, trad + 40)
	for _ = 2, c.count do
		local e = near[math.random(math.max(1, #near))]
		local base = e and e.root.Position or tpos
		local a = math.random() * math.pi * 2
		local off = Vector3.new(math.cos(a), 0, math.sin(a)) * math.random() * trad
		table.insert(spots, Vector3.new(base.X, WY, base.Z) + off)
	end
	b.busyUntil = now + t + 0.4 * c.count + 0.5
	rise(b, b.sp.rear * b.scale * 0.9, now + t + 0.4 * c.count)
	b.face = { dir = unitOr(flat(tpos - b.root.Position), b.root.CFrame.LookVector), untilT = now + t + 0.4 * c.count }
	for i, spot in ipairs(spots) do
		local delay = (i - 1) * 0.4
		task.delay(delay, function()
			if live(b, id) then
				tele(b, { kind = "circle", pos = spot, radius = radius, time = t })
			end
		end)
		task.delay(delay + t - 0.25, function()
			if live(b, id) then
				setJaw(b, 0.9)
			end
		end)
		task.delay(delay + t, function()
			if not live(b, id) then
				return
			end
			setJaw(b, 0.2)
			Net.FX("SerpentSpit", { from = mouthPos(b), to = spot + Vector3.new(0, 2, 0) }, spot, 800)
			hitPlayers(b, inCircle(spot, radius), c.hit)
			hitShips(b, R.ShipService.InCircle(spot, radius), c.ship, 2, spot + Vector3.new(0, 3, 0))
		end)
	end
end

-- 0.1.370 packs: moves that seize the ship (hold it in the jaws, coil it, pull it, lure the crew) - only one beast of a
-- pack at a time, or two holds would fight over the same hull
local GRAB = { Swallow = true, Crush = true, Gulp = true, Lure = true }
local function shipSeized(b)
	if not b.ship then
		return false
	end
	if b.ship.beastHold or b.ship.beastPull then
		return true
	end
	for _, o in ipairs(beasts) do
		if o ~= b and o.ship == b.ship and not o.dead and (o.swallow or o.crush or o.lure or (GRAB[o.lastMove] and os.clock() < o.busyUntil + 1)) then
			return true
		end
	end
	return false
end

local function pickMove(b)
	local list = b.sp.kit[b.phase] or b.sp.kit[1]
	if shipSeized(b) then
		local free = {}
		for _, m in ipairs(list) do
			if not GRAB[m] then
				table.insert(free, m)
			end
		end
		if #free > 0 then
			list = free
		end
	end
	local m = list[math.random(#list)]
	for _ = 1, 4 do
		if m ~= b.lastMove or #list == 1 then
			break
		end
		m = list[math.random(#list)]
	end
	return m
end

local function doMove(b, now, forced)
	local m = forced or pickMove(b)
	local c = SB.Moves[m]
	local fn = MOVES[m]
	if not c or not fn then
		return
	end
	b.lastMove = m
	b.moveId += 1
	b.model:SetAttribute("Move", m)
	b.nextMove = now + (c.tele or 1) + b.sp.interval * phaseOf(b).speed
	b.busyUntil = now + (c.tele or 1)
	local ok, err = pcall(fn, b, b.moveId, c, now)
	if not ok then
		warn("[SeaBeastService] move " .. m .. ": " .. tostring(err))
	end
end

-- ===== phases / damage / life =====
local function enrage(b, ph)
	b.phase = ph
	b.model:SetAttribute("Phase", ph)
	beastFx(b, "Enrage", { phase = ph })
	tell(b, (ph >= 3 and "🔥🔥 " or "🔥 ") .. b.sp.name .. (ph >= 3 and " is FURIOUS!" or " is enraged!"), "bad", "beastPhase" .. ph)
	b.nextMove = math.max(b.nextMove, os.clock() + 1.5)
end

local function onDamage(b, _mob, amount)
	local now = os.clock()
	if b.exposedUntil and now < b.exposedUntil then
		amount *= SB.ExposedMult
	end
	if b.lure then
		amount *= b.lure.c.weakMult
		b.lure.dealt += amount
	end
	if b.crush then
		b.crush.dealt += amount
	end
	if b.swallow then
		b.swallow.dealt += amount
	end
	return amount
end

local function finish(b)
	b.dead = true
	local i = table.find(beasts, b)
	if i then
		table.remove(beasts, i)
	end
end

function S.Dive(b, why)
	if b.dead or b.state == "diving" then
		return
	end
	cancel(b)
	setState(b, "diving")
	b.untilT = os.clock() + AI.DiveTime
	b.ap.MaxVelocity = (b.swimY - b.hiddenY) / AI.DiveTime * 1.3
	if b.ship then
		shipCd[b.ship] = os.clock() + E.FleeCooldown
	end
	Net.FX("Splash", { pos = Vector3.new(b.root.Position.X, WY, b.root.Position.Z) }, b.root.Position, 800)
	if why ~= "silent" then
		tell(b, "🌊 " .. b.sp.name .. " dived back into the deep...", "info", "beastDive")
	end
end

local function gone(b)
	finish(b)
	b.model:SetAttribute("Gone", true)
	R.MonsterService.Forget(b.mob)
	local model = b.model
	task.delay(4, function()
		model:Destroy()
	end)
end

local function onDeath(b)
	if b.dead then
		return
	end
	cancel(b)
	finish(b)
	if b.ship then
		shipCd[b.ship] = os.clock() + E.KillCooldown
	end
	tell(b, "🏆 " .. b.sp.name .. " sinks beneath the waves!", "good", "beastDead")
end

-- another ship (or player) to fight when its own is gone
local function retarget(b)
	local best, bestD = nil, E.Range
	for _, ship in pairs(R.ShipService.List()) do
		if shipOk(ship) and not ship.npc and (b.display or ship.zone == "CalmBelt" or not b.encounter) and crewed(ship) then
			local d = flatDist(ship.root.Position, b.root.Position)
			if d < bestD then
				best, bestD = ship, d
			end
		end
	end
	if best then
		b.ship, b.focus = best, nil
		return
	end
	b.ship = nil
	if not b.encounter then
		local near, nd = nil, E.Range
		for _, e in ipairs(alivePlayers()) do
			local d = flatDist(e.root.Position, b.root.Position)
			if d < nd and not S.OnLand(e.pl) then
				near, nd = e.pl, d
			end
		end
		b.focus = near
	end
end

-- ===== the step (10 Hz) =====
local function bodyStep(b, now)
	local head = b.root.CFrame:PointToWorldSpace(b.neck)
	local anchor = Vector3.new(head.X, math.min(head.Y, b.bodyY), head.Z)
	local riseH = math.max(0, head.Y - b.bodyY)
	Chain.Push(b.chain, anchor)
	b.pieces = Chain.Pieces(b.chain, anchor)
	if now - (b.ptsAt or 0) >= 0.2 then
		b.ptsAt = now
		-- the same neck curl as Controllers/BeastBody, so hits on the raised neck count
		local reach = 8 * b.scale + riseH * 0.75
		local pts = {}
		for _, pc in ipairs(b.pieces) do
			local k = math.max(0, 1 - pc.d / reach)
			table.insert(pts, { pos = pc.pos + Vector3.yAxis * riseH * k ^ 1.4 })
		end
		b.model:SetAttribute("BodyPts", Chain.Pack(pts))
	end
end

local function step(b, dt, now)
	local mob = b.mob
	if mob.dead then
		onDeath(b)
		return
	end
	local pos = b.root.Position
	local goal, y = nil, b.swimY
	local look
	local vel = AI.MaxVelocity * math.sqrt(b.scale) / phaseOf(b).speed
	-- phases
	local ph = SB.PhaseAt(mob.hp / math.max(1, mob.maxHp))
	if ph > b.phase and b.state == "fight" then
		enrage(b, ph)
	end
	if b.exposedUntil and now >= b.exposedUntil then
		b.exposedUntil = nil
		b.model:SetAttribute("Exposed", false)
		setJaw(b, 0)
	end
	local tpos = targetPos(b)
	if b.state == "display" then
		b.angle += dt * 0.12
		local r = 60 * b.scale
		goal = b.home + Vector3.new(math.cos(b.angle), 0, math.sin(b.angle)) * r
		look = Vector3.new(-math.sin(b.angle), 0, math.cos(b.angle))
		vel = 80
	elseif b.state == "rising" then
		goal = flat(b.home)
		y = b.swimY + 10 * b.scale
		if tpos then
			look = flat(tpos - pos)
		end
		vel = 40
		if now >= b.untilT then
			setState(b, "fight")
			b.nextMove = now + 3
			beastFx(b, "Rise", {})
		end
	elseif b.state == "diving" then
		goal = flat(pos)
		y = b.hiddenY
		if now >= b.untilT then
			gone(b)
			return
		end
	elseif b.state == "fight" then
		-- 0.1.370 (owner): no leash. Its ship stays the target wherever it sails (out of the Doldrums too) while someone
		-- is aboard; a crew that all went ashore (LandGrace s) or a dev-spawn focus on land is let go
		b.landT = b.landT or {}
		if b.ship and shipOk(b.ship) then
			if crewed(b.ship) then
				b.emptyT = nil
			else
				b.emptyT = b.emptyT or now
				if now - b.emptyT > SB.Chase.LandGrace then
					releaseShip(b)
					b.ship, b.emptyT = nil, nil
					tpos = nil
				end
			end
		elseif b.focus and not S.StillPrey(b.focus, b.landT, now) then
			b.focus = nil
			tpos = nil
		end
		if not tpos then
			retarget(b)
			tpos = targetPos(b)
		end
		-- ... but a prey far beyond MaxDist (teleported, or truly outran it) ends the hunt
		if tpos and flatDist(tpos, pos) > SB.Chase.MaxDist then
			S.Dive(b)
			return
		end
		if not tpos then
			b.lost = (b.lost or 0) + dt
			if b.lost > E.GiveUp then
				S.Dive(b)
			end
			goal = flat(pos)
		else
			b.lost = 0
			local trad = select(2, targetPos(b))
			if b.swallow then
				swallowStep(b, now)
			end
			if b.crush and b.crush.dealt >= b.crush.need then
				cancel(b)
				tell(b, "💪 You broke the coil!", "good", "beastCoilBreak")
				expose(b, SB.Moves.Crush.exposed, pos)
			end
			if b.lure and b.lure.dealt >= b.lure.need then
				local c = b.lure.c
				cancel(b)
				beastFx(b, "LureBreak", {})
				tell(b, "💥 You broke the lure! It's staggered!", "good", "beastLureBreak")
				expose(b, c.exposed, pos)
			end
			-- circle the target at a standoff distance; hold still (facing it) while winding up a move
			b.angle += AI.CircleSpeed * dt * b.spin / phaseOf(b).speed
			local r = b.sp.orbit * b.scale * (b.ringK or 1) + trad
			local ring = flat(tpos) + Vector3.new(math.cos(b.angle), 0, math.sin(b.angle)) * r
			-- far behind a fleeing ship: sprint at CatchUp x its speed
			local far = flatDist(pos, ring)
			if far > SB.Chase.CatchUpFrom then
				local preyRoot = (b.ship and b.ship.root) or (b.focus and R.PlayerService.Root(b.focus))
				local okV, v = pcall(function()
					return preyRoot.AssemblyLinearVelocity -- (pcall: Lune smoke tests have no physics properties)
				end)
				local preyV = okV and v and flat(v).Magnitude or 0
				vel = math.max(vel, preyV * SB.Chase.CatchUp, AI.MaxVelocity)
			end
			if now < b.busyUntil then
				goal = flat(pos)
				look = flat(tpos - pos)
			else
				goal = ring
				local mv = flat(ring - pos)
				look = mv.Magnitude > 3 and mv or Vector3.new(-math.sin(b.angle), 0, math.cos(b.angle)) * b.spin
				-- a pack takes turns: MoveGap s between two moves on the same ship
				local gapOk = not b.ship or now >= (b.ship.beastMoveAt or 0)
				if now >= b.nextMove and far < r * 0.6 and gapOk then
					if b.ship then
						b.ship.beastMoveAt = now + E.MoveGap
					end
					doMove(b, now)
				end
			end
		end
	end
	-- move overrides (expire by themselves)
	if b.hold then
		if now < b.hold.untilT then
			local p = b.hold.fn and b.hold.fn(now) or b.hold.pos
			if p then
				goal = flat(p)
				local mv = flat(p - pos)
				if mv.Magnitude > 3 and not b.face then
					look = mv
				end
			end
			vel = b.hold.vel or vel
		else
			b.hold = nil
		end
	end
	if b.yGoal then
		if now < b.yGoal.untilT then
			y = b.yGoal.y
		else
			b.yGoal = nil
		end
	end
	if b.face then
		if now < b.face.untilT then
			look = b.face.dir
		else
			b.face = nil
		end
	end
	local pitch = 0
	if b.pitch then
		if now < b.pitch.untilT then
			pitch = b.pitch.a
		else
			b.pitch = nil
		end
	end
	if goal then
		b.ap.Position = Vector3.new(goal.X, y, goal.Z)
	end
	b.ap.MaxVelocity = math.max(vel, 20)
	if look and flat(look).Magnitude > 0.05 then
		b.lookDir = flat(look).Unit
	end
	b.ao.CFrame = CFrame.lookAt(Vector3.zero, b.lookDir) * CFrame.Angles(pitch, 0, 0)
	bodyStep(b, now)
	local bb = b.root:FindFirstChildWhichIsA("BillboardGui")
	if bb then
		bb.Enabled = false -- the top boss bar shows it (a plate inside a 60-stud head reads as clutter)
	end
end

-- ===== spawning =====
local function weightedSpecies(tier)
	local list = SB.Roster(tier)
	local total = 0
	for _, s in ipairs(list) do
		total += s.weight or 1
	end
	local x = math.random() * total
	for _, s in ipairs(list) do
		x -= s.weight or 1
		if x <= 0 then
			return s.id
		end
	end
	return list[1] and list[1].id
end
S.WeightedSpecies = weightedSpecies

-- a seed whose roll is the wanted rare look (Dev tab "X:shiny"), else any seed
local function seedFor(id, rare)
	for _ = 1, 20000 do
		local s = math.random(1, 2147483000)
		if not rare or Look.Roll(id, s).rare == rare then
			return s
		end
	end
	return math.random(1, 2147483000)
end
S.SeedFor = seedFor

local function vec(t, k)
	return t and Vector3.new(t[1], t[2], t[3]) * k or Vector3.zero
end

-- opts: { tier = "Doldrums", seed, rare = "Shiny"|"Albino", ship, focus = player, display = bool, encounter = bool }
function S.Spawn(id, pos, opts)
	opts = opts or {}
	local sp = SB.Species[id]
	local vx = Vox[id]
	if not sp or not vx then
		return nil, "unknown sea beast " .. tostring(id)
	end
	local base = Monsters[sp.monster]
	if not base then
		return nil, "no monster " .. sp.monster
	end
	local tierId = opts.tier or "Doldrums"
	local tier = SB.Tiers[tierId] or SB.Tiers.Doldrums
	local seed = opts.seed or seedFor(id, opts.rare)
	local look = Look.Roll(id, seed)
	local scale = tier.size * look.size
	local k = sp.voxel * scale
	local headSize = vec(vx.Head.size, k)
	local def = table.clone(base)
	def.hp = math.floor(base.hp * tier.hp)
	def.atk = math.floor(base.atk * tier.atk)

	local now = os.clock()
	local b = {
		id = id, sp = sp, seed = seed, look = look, scale = scale, k = k, tier = tierId,
		halfY = headSize.Y / 2, halfZ = headSize.Z / 2,
		neck = vec(vx.Head.marks.Neck, k), mouth = vec(vx.Head.marks.Mouth, k), lurePos = vec(vx.Head.marks.Lure, k),
		spec = { segments = sp.body.segments, spacing = sp.body.spacing * scale, shrink = sp.body.shrink, radius = sp.body.radius * scale, tailLength = sp.body.tailLength * scale },
		home = flat(pos), angle = opts.angle or math.random() * math.pi * 2, spin = opts.spin or (math.random() < 0.5 and -1 or 1),
		ringK = opts.ringK,
		phase = 1, moveId = 0, nextMove = now + 4, busyUntil = 0, untilT = 0,
		ship = opts.ship, focus = opts.focus, display = opts.display, encounter = opts.encounter,
	}
	b.swimY = SEA + sp.swim * scale
	b.hiddenY = SEA - headSize.Y - 25
	b.bodyY = SEA - b.spec.radius * 0.35

	local model = Instance.new("Model")
	model.Name = sp.monster
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = headSize * 0.85
	root.Transparency = 1
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = true
	root.Anchored = false
	local tpos = targetPos(b)
	b.lookDir = tpos and unitOr(flat(tpos - pos), Vector3.xAxis) or Vector3.xAxis
	local startY = opts.display and b.swimY or b.hiddenY
	root.CFrame = CFrame.lookAt(Vector3.new(pos.X, startY, pos.Z), Vector3.new(pos.X, startY, pos.Z) + b.lookDir)
	root.Parent = model
	model.PrimaryPart = root
	local hum = Instance.new("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = model
	hum.PlatformStand = true
	pcall(function()
		hum.EvaluateStateMachine = false
	end)
	local att = Instance.new("Attachment")
	att.Name = "SeaAttach"
	att.Parent = root
	local ap = Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.MaxForce = 1e10
	ap.MaxVelocity = 40
	ap.Responsiveness = 16
	ap.Position = root.CFrame.Position
	ap.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.MaxTorque = 1e11
	ao.Responsiveness = 8
	ao.CFrame = CFrame.lookAt(Vector3.zero, b.lookDir)
	ao.Parent = root
	b.ap, b.ao, b.root, b.model = ap, ao, root, model

	model:SetAttribute("SeaBeast", id)
	model:SetAttribute("LookSeed", seed)
	model:SetAttribute("Tier", tierId)
	model:SetAttribute("Scale", scale)
	model:SetAttribute("NeckOffset", b.neck)
	model:SetAttribute("BodyY", b.bodyY)
	model:SetAttribute("BodyRadius", b.spec.radius)
	model:SetAttribute("Jaw", 0)
	model:SetAttribute("Phase", 1)
	model:SetAttribute("Exposed", false)
	model:SetAttribute("LureCharge", 0)
	model:SetAttribute("Swallow", false)
	model:SetAttribute("Rare", look.rare or "")
	b.chain = Chain.New(b.spec)
	Chain.Reset(b.chain, root.CFrame:PointToWorldSpace(b.neck), -b.lookDir)
	model.Parent = workspace:FindFirstChild("Monsters") or workspace

	local mob = R.MonsterService.Spawn(sp.monster, pos, {
		model = model, def = def, static = true, noRespawn = true, seaBeast = true,
		canDamage = function()
			return b.state == "fight" or b.state == "rising"
		end,
		onDamage = function(m, amount)
			return onDamage(b, m, amount)
		end,
		onDeath = function()
			onDeath(b)
		end,
	})
	if not mob then
		model:Destroy()
		return nil, "spawn failed"
	end
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	b.mob = mob
	mob.beast = b
	if opts.display then
		setState(b, "display")
	else
		setState(b, "rising")
		b.untilT = now + AI.RiseTime
		ap.MaxVelocity = (b.swimY - b.hiddenY) / AI.RiseTime * 1.4
		local up = Vector3.new(pos.X, WY, pos.Z)
		Net.FX("SerpentRise", { pos = up }, up, 900)
		Net.FX("SeaKingRise", { pos = up }, up, 900)
		tell(b, "⚠️ Something HUGE is rising from the deep...", "bad", "beastRise")
	end
	bodyStep(b, now)
	table.insert(beasts, b)
	return b
end

function S.List()
	return beasts
end

function S.Clear()
	for i = #beasts, 1, -1 do
		local b = beasts[i]
		cancel(b)
		gone(b)
	end
end

-- Dev tab helpers
function S.Nearest(pos)
	local best, bd = nil, math.huge
	for _, b in ipairs(beasts) do
		local d = flatDist(b.root.Position, pos)
		if d < bd then
			best, bd = b, d
		end
	end
	return best
end

function S.SetPhase(b, ph)
	local frac = (SB.Phases[ph] and SB.Phases[ph].at or 1) - 0.01
	b.mob.hp = math.max(1, math.floor(b.mob.maxHp * frac))
	R.MonsterService.UpdateBar(b.mob)
end

function S.Expose(b, t)
	if b.state == "fight" then
		cancel(b)
		expose(b, t or 5, b.root.Position)
	end
end

function S.ForceMove(b, m)
	if b.state == "fight" and SB.Moves[m] then
		cancel(b)
		doMove(b, os.clock(), m)
	end
end

-- ===== the Doldrums encounter (ShipService.calmBeltTick, once a second per player ship) =====
function S.CalmTick(ship)
	if ship.npc or not ship.owner then
		return
	end
	if ship.zone ~= "CalmBelt" then
		ship.beastCalm = 0
		return
	end
	ship.beastCalm = (ship.beastCalm or 0) + 1
	if ship.beastCalm < E.Delay or (shipCd[ship] or 0) > os.clock() or #beasts >= E.MaxServer then
		return
	end
	for _, b in ipairs(beasts) do
		-- one beast per ship, and one already fighting near by takes on this ship too
		if b.ship == ship or (b.state ~= "display" and flatDist(b.root.Position, ship.root.Position) < E.Range) then
			return
		end
	end
	S.SpawnPack(ship)
end

-- 0.1.370 (owner): a whole pack of 4-5 comes at once, spread evenly round the ship, all circling the same way on
-- rings of different size, breaking the surface PackRise s apart (MaxServer caps the total). Also Admin seabeast "pack".
function S.SpawnPack(ship)
	local n = math.min(math.random(E.Pack[1], E.Pack[2]), E.MaxServer - #beasts)
	if n <= 0 then
		return 0
	end
	shipCd[ship] = os.clock() + E.KillCooldown -- a fresh pack only after this one is gone + its cooldown
	local a0 = math.random() * math.pi * 2
	local spin = math.random() < 0.5 and -1 or 1
	if n > 1 then
		tell({ root = ship.root }, "⚠️ A PACK of sea beasts is rising around your ship!", "bad", "beastPack")
	end
	for i = 1, n do
		local id = weightedSpecies("Doldrums")
		if id then
			local a = a0 + (i - 1) * math.pi * 2 / n
			local at = ship.root.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * (E.SpawnDist + (ship.radius or 12))
			task.delay((i - 1) * E.PackRise, function()
				if shipOk(ship) and #beasts < E.MaxServer then
					S.Spawn(id, at, { ship = ship, encounter = true, angle = a, spin = spin, ringK = 1 + (i - 1) * 0.12 })
				end
			end)
		end
	end
	return n
end

-- the ship sank / was put away: the beast looks for another one (or gives up)
function S.ShipGone(ship)
	for _, b in ipairs(beasts) do
		if b.ship == ship then
			releaseShip(b)
			b.ship = nil
		end
	end
end

function S.Start()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then
			return
		end
		local stepDt = math.min(acc, 0.5)
		acc = 0
		local now = os.clock()
		for i = #beasts, 1, -1 do
			local b = beasts[i]
			if b and not b.dead then
				local ok, err = pcall(step, b, stepDt, now)
				if not ok then
					warn("[SeaBeastService] " .. tostring(err))
				end
			end
		end
	end)
end

return S
