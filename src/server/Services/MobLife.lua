-- MobLife (U6 Legends, docs/Plan-Legends.md sec 6): living monsters. Numbers + lines: Config/MobLife.
-- Not a service: MonsterService requires it, calls Init from its own Init and asks it every idle AI step (0.2 s).
--   Life.Idle(mob, now)   humanoid camps live a routine (patrol / rest / train / chat by day, sleep + one sentry at
--                         night) and skirmish squads march on their camp; true = it moved the monster this step
--   Life.Alarm(mob, pl)   MobBrain.OnProvoke: a camp member whistles (stands still WindUp s), then its camp mates come
--                         one at a time; true = handled (MobBrain skips the old all-at-once pack call)
--   Life.OnDeath(mob, top) MonsterService die(): ground clears for the Elite Commander, skirmish bookkeeping
-- Model attribute "Routine" = patrol | rest | train | chat | sleep (client Controllers/MobLife draws Zzz).
-- mob.drowsy (asleep) = sight + hearing multiplier, read by MobBrain.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local DayClock = require(Shared.Modules.DayClock)
local ItemDB = require(Shared.Modules.ItemDB)
local Monsters = require(Shared.Config.Monsters)
local Islands = require(Shared.Config.Islands)
local Factions = require(Shared.Config.Factions)
local Cfg = require(Shared.Config.MobLife)
local Nav = require(script.Parent.MobNav)

local Life = {}
local RT, AL, ES, SK = Cfg.Routine, Cfg.Alarm, Cfg.Escalate, Cfg.Skirmish
local R, MS, mobs, Brain

local camps = {} -- zone table -> camp (humanoid camps: props, ring, seats, alarm, sentry, trainer)
local clears = {} -- zone table -> { os.clock() of each clear }
local commanders = {} -- zone table -> the commander mob while it lives
local zoneSize, zoneKills = {}, {} -- zone table -> group size seen / player kills since the last clear
local skirmishes = {} -- islandId -> ev
local nextSkirmish = {} -- islandId -> os.clock()
local force -- Dev tab: "day" | "night" | nil
local lastId = 100000 -- (ids share the IslandEvent_<island> attribute with IslandEventService, whose ids start at 1)

function Life.Init(registry, ms, list, brain)
	R, MS, mobs, Brain = registry, ms, list, brain
end

local function rnd(range)
	return range[1] + math.random() * (range[2] - range[1])
end

local function humanoidLike(def)
	local s = def.style and def.style.shape
	return s == "humanoid" or s == "fishman"
end
Life.HumanoidLike = humanoidLike

local params
local function ground(x, z)
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
	end
	local roots = {}
	for _, n in ipairs({ "World", "Handmade", "VoxelTerrainTest" }) do
		local f = workspace:FindFirstChild(n)
		if f then
			table.insert(roots, f)
		end
	end
	params.FilterDescendantsInstances = roots
	local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), params)
	if hit and hit.Position.Y > 0 then
		return hit.Position
	end
	return nil
end

local function isNight()
	if force then
		return force == "night"
	end
	return DayClock.IsNight()
end

local function setRoutine(mob, r)
	if mob.model and mob.model:GetAttribute("Routine") ~= r then
		mob.model:SetAttribute("Routine", r)
	end
end

local function say(mob, text)
	if mob.root then
		Net.FX("MobTalk", { model = mob.model, text = text }, mob.root.Position, 140)
	end
end

local function face(mob, pos)
	local p = mob.root.Position
	local look = Vector3.new(pos.X, p.Y, pos.Z)
	if (look - p).Magnitude > 0.5 then
		mob.root.CFrame = CFrame.lookAt(p, look)
	end
end

local function near(pos, radius)
	local out = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root and (root.Position - pos).Magnitude <= radius then
			table.insert(out, pl)
		end
	end
	return out
end

local function tell(list, text, kind)
	for _, pl in ipairs(list) do
		if pl.Parent then
			pcall(R.PlayerService.Notify, pl, text, kind)
		end
	end
end

-- ===== camps =====
local function campMob(mob)
	return mob.zone ~= nil and not mob.opts.noRespawn and not mob.def.mini and not mob.veteran and humanoidLike(mob.def)
end

local function part(parent, name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Wood
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Parent = parent
	return p
end

-- a campfire (logs, a ring of stones, a neon flame with light) and a straw training dummy, built at run time
local function buildProps(camp)
	local folder = workspace:FindFirstChild("CampProps")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CampProps"
		folder.Parent = workspace
	end
	local model = Instance.new("Model")
	model.Name = "Camp"
	local f = camp.fire
	local brown = Color3.fromRGB(110, 72, 44)
	for i = 0, 3 do
		local a = i * math.pi / 4
		part(model, "Log", Vector3.new(0.7, 0.7, 4), CFrame.new(f + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, a, 0), brown)
	end
	for i = 0, 7 do
		local a = i * math.pi / 4
		part(model, "Stone", Vector3.new(0.9, 0.6, 0.9), CFrame.new(f + Vector3.new(math.cos(a) * 2.6, 0.3, math.sin(a) * 2.6)), Color3.fromRGB(120, 118, 112), Enum.Material.Slate)
	end
	local flame = part(model, "Flame", Vector3.new(1.4, 1.8, 1.4), CFrame.new(f + Vector3.new(0, 1.4, 0)) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(255, 140, 40), Enum.Material.Neon)
	flame.Transparency = 0.15
	part(model, "Core", Vector3.new(0.8, 1.2, 0.8), CFrame.new(f + Vector3.new(0, 1.3, 0)), Color3.fromRGB(255, 220, 110), Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = Color3.fromRGB(255, 170, 80), 18, 2, true
	light.Parent = flame
	-- the dummy: a post, a crossbar, a straw sack body + head
	local d = camp.dummy
	local straw = Color3.fromRGB(214, 186, 110)
	part(model, "Post", Vector3.new(0.6, 6, 0.6), CFrame.new(d + Vector3.new(0, 3, 0)), brown)
	part(model, "Arms", Vector3.new(4, 0.5, 0.5), CFrame.new(d + Vector3.new(0, 4.4, 0)) * CFrame.Angles(0, camp.dummyYaw, 0), brown)
	part(model, "Sack", Vector3.new(1.8, 2.4, 1.2), CFrame.new(d + Vector3.new(0, 3.6, 0)) * CFrame.Angles(0, camp.dummyYaw, 0), straw, Enum.Material.Fabric)
	part(model, "Head", Vector3.new(1.3, 1.3, 1.3), CFrame.new(d + Vector3.new(0, 5.6, 0)) * CFrame.Angles(0, camp.dummyYaw, 0), straw, Enum.Material.Fabric)
	model.Parent = folder
	camp.props = model
end

local function campOf(mob)
	if not campMob(mob) then
		return nil
	end
	local z = mob.zone
	local c = camps[z]
	if c then
		return c
	end
	local center = ground(z.center.X, z.center.Z) or z.center
	c = { zone = z, center = center, radius = z.radius, ring = {}, fire = center }
	local a0 = math.random() * math.pi * 2
	local dr = math.max(6, z.radius * 0.55)
	c.dummy = ground(center.X + math.cos(a0) * dr, center.Z + math.sin(a0) * dr) or (center + Vector3.new(math.cos(a0) * dr, 0, math.sin(a0) * dr))
	c.dummyYaw = -a0
	for i = 1, RT.PatrolPoints do
		local a = a0 + i / RT.PatrolPoints * math.pi * 2
		local r = math.max(8, z.radius * RT.PatrolRing)
		table.insert(c.ring, ground(center.X + math.cos(a) * r, center.Z + math.sin(a) * r) or center)
	end
	pcall(buildProps, c)
	camps[z] = c
	return c
end
Life.CampOf = campOf

local function seatOf(mob, camp)
	local a = (mob.uid * 2.39996) % (math.pi * 2)
	return camp.fire + Vector3.new(math.cos(a) * RT.SeatRing, 0, math.sin(a) * RT.SeatRing)
end

local function alive(o)
	return o and not o.dead and o.root ~= nil
end

local function pick(mob, camp, night, now)
	if camp.trainer == mob then
		camp.trainer = nil
	end
	local act = { night = night, i = math.random(#camp.ring), nextLine = now + rnd(RT.TalkEvery) }
	if night then
		if not alive(camp.sentry) or camp.sentry == mob then
			camp.sentry = mob
			act.kind = "patrol"
		else
			act.kind = "sleep"
		end
		act.untilT = now + 45
		return act
	end
	local w = table.clone(RT.Weights)
	if alive(camp.trainer) then
		w.train = 0
	end
	local total = 0
	for _, v in pairs(w) do
		total += v
	end
	local roll = math.random() * total
	for _, k in ipairs({ "patrol", "rest", "train", "chat" }) do
		roll -= w[k] or 0
		if roll <= 0 then
			act.kind = k
			break
		end
	end
	act.kind = act.kind or "patrol"
	if act.kind == "train" then
		camp.trainer = mob
	end
	act.untilT = now + rnd(RT.ActFor)
	return act
end

local function walk(mob, pos, now, speed)
	if mob.hum then
		mob.hum.WalkSpeed = mob.def.moveSpeed * (speed or 1)
	end
	return Nav.Go(mob, pos, now) ~= "moving"
end

local function run(mob, camp, act, now)
	local k = act.kind
	if k ~= "sleep" then
		mob.drowsy = nil
	end
	if k == "patrol" then
		setRoutine(mob, "patrol")
		if walk(mob, camp.ring[act.i], now, 0.6) then
			act.i = act.i % #camp.ring + 1
		end
		return true
	end
	if k == "train" then
		local reach = math.clamp((mob.def.attackRange or 7) - 1, 3, 12)
		local off = camp.center - camp.dummy
		local dir = off.Magnitude > 0.1 and off.Unit or Vector3.new(1, 0, 0)
		if not walk(mob, camp.dummy + dir * reach, now, 0.8) then
			return true
		end
		setRoutine(mob, "train")
		face(mob, camp.dummy)
		if now >= (act.swingAt or 0) then
			act.swingAt = now + RT.TrainEvery
			MS.Swing(mob, camp.dummy + Vector3.new(0, 3.5, 0), function() end)
			if math.random() < 0.2 then
				say(mob, RT.TrainLines[math.random(#RT.TrainLines)])
			end
		end
		return true
	end
	-- rest / chat / sleep: a seat by the fire
	if not walk(mob, seatOf(mob, camp), now, 0.7) then
		return true
	end
	if not act.seated then
		act.seated = true
		face(mob, camp.fire)
	end
	setRoutine(mob, k)
	if k == "sleep" then
		mob.drowsy = RT.Drowsy
	elseif now >= act.nextLine then
		act.nextLine = now + rnd(RT.TalkEvery) * (k == "rest" and 2 or 1)
		local lines = k == "rest" and RT.RestLines or RT.Lines
		say(mob, lines[math.random(#lines)])
	end
	return true
end

-- a skirmish squad: march on the camp, then roam it until a foe is in sight (MobBrain.FoeStep takes over)
local function squadIdle(mob, now)
	if not mob.hum then
		return false
	end
	setRoutine(mob, nil)
	if not mob.marchGoal or walk(mob, mob.marchGoal, now, 1.1) then
		local z = mob.zone
		mob.marchGoal = Nav.GroundPoint(z.center, z.radius * 0.7, mob.root.Position.Y) or z.center
	end
	return true
end

function Life.Idle(mob, now)
	if mob.opts.skirmish then
		return squadIdle(mob, now)
	end
	local camp = campOf(mob)
	if not camp or not mob.hum then
		return false
	end
	local night = isNight()
	local act = mob.act
	if not act or now >= act.untilT or act.night ~= night then
		act = pick(mob, camp, night, now)
		mob.act = act
	end
	return run(mob, camp, act, now)
end

-- out of the routine (a fight): awake, no seat
function Life.Rouse(mob)
	mob.drowsy = nil
	mob.act = nil
	setRoutine(mob, nil)
	local camp = mob.zone and camps[mob.zone]
	if camp and camp.trainer == mob then
		camp.trainer = nil
	end
end

-- ===== the alarm whistle =====
function Life.Alarm(mob, player)
	Life.Rouse(mob)
	local camp = campOf(mob)
	if not camp or not mob.root then
		return false
	end
	local now = os.clock()
	if camp.alarmUntil and now < camp.alarmUntil then
		return true -- the camp is already called: this one is one of the helpers (or the fight goes on)
	end
	local function mates()
		local out = {}
		for _, o in pairs(mobs) do
			if o ~= mob and o.zone == mob.zone and alive(o) and o.target == nil and o.def.aggro and not Brain.Busy(o) then
				table.insert(out, o)
			end
		end
		local p = mob.root.Position
		table.sort(out, function(a, b)
			return (a.root.Position - p).Magnitude < (b.root.Position - p).Magnitude
		end)
		return out
	end
	if #mates() == 0 then
		return false
	end
	camp.alarmUntil = now + AL.Hold
	mob.knockUntil = math.max(mob.knockUntil or 0, now + AL.WindUp) -- it stands still, whistling
	if mob.hum then
		mob.hum:MoveTo(mob.root.Position)
	end
	Net.FX("MobWhistle", { model = mob.model, t = AL.WindUp }, mob.root.Position, 260)
	task.delay(AL.WindUp, function()
		if mob.dead then
			camp.alarmUntil = nil -- cut short: nobody heard it
			return
		end
		local t = 0
		for i, o in ipairs(mates()) do
			if i > AL.MaxHelpers then
				break
			end
			if i > 1 then
				t += rnd(AL.Gap)
			end
			task.delay(t, function()
				if alive(o) and o.target == nil and not Brain.Busy(o) then
					MS.Provoke(o, player)
					if math.random() < 0.4 then
						say(o, "COMING!")
					end
				end
			end)
		end
	end)
	return true
end

-- ===== escalation: the Elite Commander =====
function Life.AccessoryFor(level)
	local fit = {}
	for _, id in ipairs(ES.Accessories) do
		local def = ItemDB.Get(id)
		if def and (def.reqLevel or 1) <= level + 5 then
			table.insert(fit, def)
		end
	end
	table.sort(fit, function(a, b)
		return (a.reqLevel or 1) > (b.reqLevel or 1)
	end)
	local top = math.min(3, #fit)
	return top > 0 and fit[math.random(top)].id or nil
end

function Life.CommanderDef(base)
	local def = table.clone(base)
	def.name = humanoidLike(base) and (base.name .. " Commander") or ("Alpha " .. base.name)
	def.level = (base.level or 1) + ES.LevelAdd
	def.hp = math.floor(base.hp * ES.HpMult)
	def.atk = math.floor((base.atk or 0) * ES.AtkMult)
	def.exp = math.floor((base.exp or 0) * ES.ExpMult)
	def.jobExp = math.floor((base.jobExp or 0) * ES.ExpMult)
	if type(base.beli) == "table" then
		def.beli = { base.beli[1] * ES.BeliMult, base.beli[2] * ES.BeliMult }
	end
	def.cardChance = (base.cardChance or 0) * ES.CardMult
	def.mini = "summon" -- gold ELITE plate, whistles up two of its own kind, never yields
	def.summon = base.id
	def.aggro = true
	def.aggroRadius = math.max(base.aggroRadius or 0, 22)
	def.respawn = nil
	def.drops = table.clone(base.drops or {})
	local acc = Life.AccessoryFor(def.level)
	if acc then
		table.insert(def.drops, { acc, ES.AccessoryChance, 1, 1 })
	end
	return def
end

local function rescale(mob, k)
	local model, hum = mob.model, mob.hum
	local hip = hum and hum.HipHeight or 0
	local ok = pcall(function()
		model:ScaleTo(model:GetScale() * k)
	end)
	if ok and hum and hum.HipHeight > 0 and math.abs(hum.HipHeight - hip) < 1e-3 then
		hum.HipHeight = hip * k
	end
end

function Life.SpawnCommander(zone, base)
	if alive(commanders[zone]) then
		return nil
	end
	local def = Life.CommanderDef(base)
	local pos = ground(zone.center.X, zone.center.Z) or zone.center
	local mob = MS.Spawn(base.id, pos + Vector3.new(0, 1, 0), { def = def, zone = zone, noRespawn = true, lifeCommander = true })
	if not mob then
		return nil
	end
	rescale(mob, ES.Scale)
	commanders[zone] = mob
	Net.FX("MobWhistle", { model = mob.model, t = 1.2 }, pos, 300)
	tell(near(pos, 320), "⚠️ " .. def.name .. " came to avenge the camp!", "bad")
	return mob
end

local function onClear(mob, top)
	local z = mob.zone
	local now = os.clock()
	local list = clears[z] or {}
	for i = #list, 1, -1 do
		if now - list[i] > ES.Window then
			table.remove(list, i)
		end
	end
	table.insert(list, now)
	clears[z] = list
	if #list >= ES.Clears then
		clears[z] = {}
		local base = Monsters[mob.def.id] or mob.def
		task.delay(ES.Delay, function()
			pcall(Life.SpawnCommander, z, base)
		end)
		pcall(R.PlayerService.Notify, top, "The ground is clear again... something is coming.", "bad")
	else
		pcall(R.PlayerService.Notify, top, "Ground cleared (" .. #list .. "/" .. ES.Clears .. ")", "good")
	end
end

-- ===== skirmishes =====
local function islandAt(pos)
	local ok, id = pcall(R.AffinityService.IslandAt, pos)
	return ok and id or nil
end

local function playersOn(islandId)
	local out = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root and islandAt(root.Position) == islandId then
			table.insert(out, pl)
		end
	end
	return out
end

-- the squad that marches on a camp: the enemy faction's look (SK.Squads), the camp monster's numbers, no loot
function Life.SquadDef(campDef, enemy)
	local sq = SK.Squads[enemy]
	local tpl = sq and Monsters[sq.model]
	if not tpl then
		return nil
	end
	local def = table.clone(tpl)
	for _, k in ipairs({ "level", "hp", "atk", "def", "exp", "jobExp", "beli" }) do
		def[k] = campDef[k]
	end
	def.name = sq.name
	def.drops = {}
	def.card = nil
	def.cardChance = 0
	def.aggro = false -- it came for the camp: it fights a player only when hit (or hated)
	def.aggroRadius = 30
	def.mini, def.isBoss, def.respawn = nil, nil, nil
	return def
end

local function campAlive(zone)
	local n = 0
	for _, o in pairs(mobs) do
		if o.zone == zone and alive(o) and not o.opts.skirmish then
			n += 1
		end
	end
	return n
end

local function squadAlive(ev)
	local n = 0
	for _, o in ipairs(ev.squad) do
		if alive(o) then
			n += 1
		end
	end
	return n
end

local function publish(ev, a, b)
	local note = a .. " vs " .. b
	if note == ev.note then
		return
	end
	ev.note = note
	workspace:SetAttribute("IslandEvent_" .. ev.island, string.format("%d|Skirmish|%s|%d|%d|%d|%s", ev.id, ev.name,
		math.floor(ev.center.X), math.floor(ev.center.Z), math.floor(ev.endsAt), note))
end

local function finish(ev, winner)
	skirmishes[ev.island] = nil
	if workspace:GetAttribute("IslandEvent_" .. ev.island) and string.find(workspace:GetAttribute("IslandEvent_" .. ev.island), "|Skirmish|", 1, true) then
		workspace:SetAttribute("IslandEvent_" .. ev.island, nil)
	end
	for _, o in ipairs(ev.squad) do
		if alive(o) then
			pcall(MS.Vanish, o) -- the squad marches off (won, or time is up)
		end
	end
	local winName = Factions.Info[winner] and Factions.Info[winner].name or winner
	local players = playersOn(ev.island)
	local exp = math.floor(ev.pool * SK.ExpShare)
	local loser = winner == ev.faction and ev.enemy or ev.faction
	for pl, h in pairs(ev.helped) do
		if pl.Parent and (h[winner] or 0) > (h[loser] or 0) then
			local root = R.PlayerService.Root(pl)
			if exp > 0 then
				pcall(R.PlayerService.GiveExp, pl, exp, math.floor(exp * 0.6), root and root.Position)
			end
			pcall(R.RepService.Add, pl, { [winner] = SK.Rep })
			pcall(R.PlayerService.Notify, pl, "⚔️ The " .. winName .. " won and remember your help! +" .. exp .. " EXP", "good")
		end
	end
	tell(players, "⚔️ Skirmish over: the " .. winName .. " hold the field.", "info")
end

function Life.StartSkirmish(islandId, zone)
	local isl = Islands.ById[islandId or ""]
	if not isl or skirmishes[islandId] then
		return nil, "a skirmish is already running there"
	end
	local ok, running = pcall(R.IslandEventService.Running)
	if ok and running and running[islandId] then
		return nil, "an island event is running there"
	end
	-- the camp: the given zone, else any living faction camp on that island
	local camp, faction
	for _, o in pairs(mobs) do
		local f = Factions.Of[o.def.id]
		if f and o.zone and alive(o) and not o.opts.noRespawn and (zone == nil or o.zone == zone) and islandAt(o.zone.center) == islandId then
			camp, faction = o, f
			break
		end
	end
	if not camp then
		return nil, "no faction camp on this island"
	end
	local enemy = Factions.Enemy[faction]
	local base = Monsters[camp.def.id] or camp.def
	local def = enemy and Life.SquadDef(base, enemy)
	if not def then
		return nil, "no squad for " .. tostring(faction)
	end
	local z = camp.zone
	local from
	for _ = 1, 8 do
		local a = math.random() * math.pi * 2
		local r = z.radius + SK.StartOut
		from = ground(z.center.X + math.cos(a) * r, z.center.Z + math.sin(a) * r)
		if from then
			break
		end
	end
	from = from or z.center
	local players = playersOn(islandId)
	local n = math.min(SK.Squad.max, SK.Squad.base + SK.Squad.perPlayer * math.max(0, #players - 1))
	lastId += 1
	local ev = { id = lastId, island = islandId, zone = z, faction = faction, enemy = enemy, squad = {}, helped = {}, pool = 0,
		center = z.center, endsAt = os.time() + SK.Duration,
		name = enemy == "Marine" and "Marines Raid the Camp" or "Pirates Raid the Garrison" }
	local march = { center = z.center, radius = z.radius + 12 }
	for i = 1, n do
		local a = i / n * math.pi * 2
		local p = from + Vector3.new(math.cos(a) * 4, 1, math.sin(a) * 4)
		local mob = MS.Spawn(def.id, p, { def = def, zone = march, noRespawn = true, skirmish = ev })
		if mob then
			mob.home = z.center -- (MobBrain's clash leash is measured from home)
			table.insert(ev.squad, mob)
		end
	end
	if #ev.squad == 0 then
		return nil, "the squad could not spawn"
	end
	skirmishes[islandId] = ev
	publish(ev, #ev.squad, campAlive(z))
	tell(players, "⚔️ " .. isl.name .. ": " .. ev.name .. "! Help a side and they will remember it.", "bad")
	return ev
end

function Life.SkirmishOn(islandId)
	return skirmishes[islandId] ~= nil
end

function Life.OnDeath(mob, top)
	if R.NpcTalkService then
		pcall(R.NpcTalkService.NoteKill, mob, top) -- U7: the bar talks about the last boss kill
	end
	-- skirmish bookkeeping: who helped which side
	local ev = mob.opts.skirmish
	local helpedSide
	if ev then
		helpedSide = ev.faction -- a squad fighter fell: its hitters helped the camp
	elseif mob.zone then
		for _, e in pairs(skirmishes) do
			if e.zone == mob.zone then
				ev, helpedSide = e, e.enemy -- a camp fighter fell: its hitters helped the squad
				break
			end
		end
	end
	if ev then
		ev.pool += mob.def.exp or 0
		for pl in pairs(mob.damageBy or {}) do
			if typeof(pl) == "Instance" then
				ev.helped[pl] = ev.helped[pl] or {}
				ev.helped[pl][helpedSide] = (ev.helped[pl][helpedSide] or 0) + 1
			end
		end
	end
	if mob.opts.lifeCommander then
		commanders[mob.zone] = nil
		if top then
			tell(near(mob.root.Position, 250), "🏆 " .. top.DisplayName .. " brought down " .. mob.def.name .. "!", "good")
		end
		return
	end
	if not mob.zone or mob.opts.noRespawn or mob.def.mini or mob.opts.skirmish then
		return
	end
	-- a "clear" = as many kills at this ground as its group is big (members respawn in seconds, so the ground is
	-- rarely empty all at once); the group size = the most members ever seen alive there together
	local z = mob.zone
	local n = 1
	for _, o in pairs(mobs) do
		if o ~= mob and o.zone == z and alive(o) and not o.opts.noRespawn then
			n += 1
		end
	end
	zoneSize[z] = math.max(zoneSize[z] or 0, n)
	if not top then
		return -- (a monster killed by monsters does not count)
	end
	zoneKills[z] = (zoneKills[z] or 0) + 1
	if zoneKills[z] >= zoneSize[z] then
		zoneKills[z] = 0
		onClear(mob, top)
	end
end

-- ===== Dev tab (admin `moblife`) =====
function Life.Dev(player, v)
	local root = R.PlayerService.Root(player)
	if v == "day" or v == "night" then
		force = v
		return true, "Monster routine: " .. v
	elseif v == "clock" then
		force = nil
		return true, "Monster routine follows the clock"
	end
	if not root then
		return false, "no character"
	end
	local best, bd
	for _, o in pairs(mobs) do
		if o.zone and alive(o) and not o.opts.noRespawn then
			local d = (o.zone.center - root.Position).Magnitude
			if not bd or d < bd then
				best, bd = o, d
			end
		end
	end
	if v == "commander" then
		if not best then
			return false, "no monster ground near you"
		end
		local m = Life.SpawnCommander(best.zone, Monsters[best.def.id] or best.def)
		return m ~= nil, m and (m.def.name .. " is coming") or "a commander is already out there"
	elseif v == "skirmish" then
		local id = islandAt(root.Position)
		if not id then
			return false, "stand on an island"
		end
		local ev, why = Life.StartSkirmish(id)
		return ev ~= nil, ev and (ev.name .. " (" .. #ev.squad .. ")") or why
	end
	return false, "day | night | clock | commander | skirmish"
end

function Life.Start()
	for _, isl in ipairs(Islands.List) do
		nextSkirmish[isl.id] = os.clock() + rnd(SK.FirstAfter)
	end
	task.spawn(function()
		while true do
			task.wait(2)
			local now = os.clock()
			for _, ev in pairs(skirmishes) do
				local a, b = squadAlive(ev), campAlive(ev.zone)
				publish(ev, a, b)
				if a == 0 then
					finish(ev, ev.faction)
				elseif b == 0 then
					finish(ev, ev.enemy)
				elseif os.time() >= ev.endsAt then
					finish(ev, a > b and ev.enemy or ev.faction)
				end
			end
			for _, isl in ipairs(Islands.List) do
				if now >= (nextSkirmish[isl.id] or math.huge) then
					nextSkirmish[isl.id] = now + rnd(SK.Every)
					if #playersOn(isl.id) > 0 then
						pcall(Life.StartSkirmish, isl.id)
					end
				end
			end
		end
	end)
end

return Life
