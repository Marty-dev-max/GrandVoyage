-- IslandEventService (U5 Legends, docs/Plan-Legends.md sec 4): raids on islands that have players on them, and the
-- NPCs who remember who saved them. Numbers + kinds: Config/IslandEvents.
-- An event spawns raiders (taken from the island's own monster grounds, made aggressive) at the shop, at the edge of a
-- monster ground or at the docks, and publishes workspace attribute "IslandEvent_<island>" = "id|kind|name|x|z|endsAt|note"
-- (client Controllers/IslandEvents). All raiders down in time = defended: rewards for every player who hurt one,
-- AffinityService Gain.Defend, Townsfolk standing, p.saved["<island>:<role>"] += 1 (a gift the first time), the
-- Legends event "Defend" (target = kind). Time up = the raiders leave (MonsterService.Kill, no loot).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Cfg = require(Shared.Config.IslandEvents)
local Islands = require(Shared.Config.Islands)
local Monsters = require(Shared.Config.Monsters)

local IE = {}
local R

local running = {} -- islandId -> ev
local nextAt = {} -- islandId -> os.clock() of the next chance
local lastId = 0
local greeted = {} -- player -> { [key] = true } (one "you again!" per NPC per session)

function IE.Init(registry)
	R = registry
end

local function rnd(range)
	return range[1] + math.random() * (range[2] - range[1])
end

local params
local function ground(x, z)
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
	end
	local roots = {}
	for _, n in ipairs({ "World", "Handmade" }) do
		local f = workspace:FindFirstChild(n)
		if f then
			table.insert(roots, f)
		end
	end
	params.FilterDescendantsInstances = roots
	local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), params)
	if hit and hit.Position.Y > 0 then
		return hit.Position + Vector3.new(0, 3, 0)
	end
	return nil
end

-- the island's raiders: its spawn monsters of the wanted kind (humanoid or beast), the strongest first
function IE.RaidersOf(isl, pick)
	local list = {}
	for _, sp in ipairs(isl.spawns or {}) do
		local def = Monsters[sp.monster]
		if def and not def.isBoss and not def.mini then
			local humanoid = def.style and def.style.shape == "humanoid"
			if (pick == "humanoid") == humanoid then
				table.insert(list, def)
			end
		end
	end
	if #list == 0 then -- an island without that kind: any of its monsters
		for _, sp in ipairs(isl.spawns or {}) do
			local def = Monsters[sp.monster]
			if def and not def.isBoss and not def.mini then
				table.insert(list, def)
			end
		end
	end
	table.sort(list, function(a, b)
		return (a.level or 1) > (b.level or 1)
	end)
	return list
end

-- where an event of that kind happens on that island (Vector3 on the ground), or nil when the island has no such place
function IE.SpotOf(isl, kind)
	local k = Cfg.Kinds[kind]
	local x, z
	if k.at == "npc" then
		local n = R.WorldBuilder.FindNPC(k.role, isl.id)
		if not n then
			return nil
		end
		x, z = n.pos.X, n.pos.Z
	elseif k.at == "dock" then
		local d = R.WorldBuilder.NearestDock(Vector3.new(isl.x, 0, isl.z or 0))
		if not d or d.islandId ~= isl.id then
			return nil
		end
		local p = d.landCf.Position
		x, z = p.X, p.Z
	else -- the monster ground nearest the middle of the island: the beasts break out toward the village
		local best, bd
		for _, sp in ipairs(isl.spawns or {}) do
			local d = sp.offset.Magnitude
			if not bd or d < bd then
				best, bd = sp, d
			end
		end
		if not best then
			return nil
		end
		x, z = isl.x + best.offset.X * 0.6, (isl.z or 0) + best.offset.Y * 0.6
	end
	return ground(x, z)
end

local function publish(ev)
	local note = ev.left .. " raiders"
	workspace:SetAttribute("IslandEvent_" .. ev.island, string.format("%d|%s|%s|%d|%d|%d|%s", ev.id, ev.kind, ev.name,
		math.floor(ev.pos.X), math.floor(ev.pos.Z), math.floor(ev.endsAt), note))
end

local function playersOn(isl)
	local out = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root and R.AffinityService.IslandAt(root.Position) == isl.id then
			table.insert(out, pl)
		end
	end
	return out
end

local function tell(players, text, kind)
	for _, pl in ipairs(players) do
		if pl.Parent then
			R.PlayerService.Notify(pl, text, kind)
		end
	end
end

local function finish(ev, won)
	running[ev.island] = nil
	workspace:SetAttribute("IslandEvent_" .. ev.island, nil)
	for _, mob in ipairs(ev.mobs) do
		if not mob.dead then
			pcall(R.MonsterService.Kill, mob) -- time up: they run off with the loot (no drops, no EXP)
		end
	end
	local k = Cfg.Kinds[ev.kind]
	local isl = Islands.ById[ev.island]
	local nearby = playersOn(isl)
	if not won then
		tell(nearby, k.lost, "bad")
		return
	end
	tell(nearby, k.saved, "good")
	local exp, lv = 0, 0
	for _, mob in ipairs(ev.mobs) do
		exp += mob.def.exp or 0
		lv += mob.def.level or 1
	end
	exp = math.floor(exp * Cfg.ExpMult)
	local beli = math.floor(Cfg.BeliPer * lv / math.max(1, #ev.mobs))
	for pl in pairs(ev.defenders) do
		if pl.Parent then
			IE.Reward(pl, ev.island, ev.kind, exp, beli)
		end
	end
end

-- one defender's share (also the Admin test path)
function IE.Reward(pl, islandId, kind, exp, beli)
	local k = Cfg.Kinds[kind]
	local p = R.PlayerService.Profile(pl)
	if not p or not k then
		return
	end
	local root = R.PlayerService.Root(pl)
	if exp > 0 then
		R.PlayerService.GiveExp(pl, exp, math.floor(exp * 0.6), root and root.Position)
	end
	R.PlayerService.AddBeli(pl, beli)
	local got = {}
	p.saved = type(p.saved) == "table" and p.saved or {}
	local key = islandId .. ":" .. k.role
	p.saved[key] = (p.saved[key] or 0) + 1
	if p.saved[key] == 1 then -- the first time: a thank-you gift
		for _, it in ipairs(k.gift or {}) do
			R.InventoryService.AddItem(pl, it[1], it[2])
			table.insert(got, { id = it[1], qty = it[2] })
		end
	end
	Net.Push(pl, "Loot", { beli = beli, items = got })
	R.PlayerService.MarkDirty(pl)
	pcall(R.AffinityService.Add, pl, islandId, require(Shared.Config.Affinity).Gain.Defend, "defended the island")
	pcall(R.RepService.Add, pl, { Town = Cfg.Town })
	pcall(R.LegendService.Event, pl, "Defend", kind, { island = islandId }) -- "The Merchant You Saved" and later stories (U8: + island)
end

-- a remembered NPC greets you (WorldBuilder talkTo); true = it remembers you
function IE.OnTalk(player, role, islandId)
	local p = R.PlayerService.Profile(player)
	if not p or type(p.saved) ~= "table" then
		return false
	end
	for _, kind in ipairs(Cfg.Order) do
		local k = Cfg.Kinds[kind]
		local key = islandId .. ":" .. k.role
		if k.role == role and (p.saved[key] or 0) > 0 then
			greeted[player] = greeted[player] or {}
			if not greeted[player][key] then
				greeted[player][key] = true
				task.delay(0.8, function()
					if player.Parent then
						Net.Push(player, "Toast", { text = "💛 \"" .. k.line .. "\"", kind = "good" })
					end
				end)
			end
			return true
		end
	end
	return false
end

-- a shopkeeper / shipwright you saved on that island: their extra price cut (AffinityService.PriceMult)
function IE.MemoryMult(p, islandId, role)
	if type(p.saved) == "table" and (p.saved[(islandId or "") .. ":" .. (role or "Shop")] or 0) > 0 then
		return Cfg.MemoryDiscount
	end
	return 1
end

-- start one event now (kind nil = a random one this island can host). Returns ev or nil, why
function IE.StartEvent(islandId, kind)
	local isl = Islands.ById[islandId or ""]
	if not isl then
		return nil, "unknown island"
	end
	if running[islandId] then
		return nil, "an event is already running there"
	end
	if R.MonsterService.Life and R.MonsterService.Life.SkirmishOn(islandId) then
		return nil, "a skirmish is running there" -- (U6: it uses the same IslandEvent_<island> attribute)
	end
	local kinds = kind and { kind } or table.clone(Cfg.Order)
	if not kind then
		for i = #kinds, 2, -1 do
			local j = math.random(i)
			kinds[i], kinds[j] = kinds[j], kinds[i]
		end
	end
	for _, kd in ipairs(kinds) do
		local k = Cfg.Kinds[kd]
		local pos = k and IE.SpotOf(isl, kd)
		local raiders = k and IE.RaidersOf(isl, k.pick) or {}
		if pos and #raiders > 0 then
			local players = playersOn(isl)
			local n = math.min(Cfg.Count.max, Cfg.Count.base + Cfg.Count.perPlayer * math.max(0, #players - 1))
			lastId += 1
			local ev = { id = lastId, island = isl.id, kind = kd, name = k.name, pos = pos, endsAt = os.time() + Cfg.Duration, mobs = {}, defenders = {}, left = 0 }
			for i = 1, n do
				local base = raiders[((i - 1) % math.min(2, #raiders)) + 1] -- the two strongest kinds, mixed
				local def = table.clone(base)
				def.aggro = true -- raiders always fight, even ones that are passive in their grounds
				def.aggroRadius = math.max(def.aggroRadius or 0, 26)
				local a = i / n * math.pi * 2
				local at = pos + Vector3.new(math.cos(a) * k.radius * 0.5, 0, math.sin(a) * k.radius * 0.5)
				local mob = R.MonsterService.Spawn(def.id, at, {
					def = def, hpMult = Cfg.HpMult, noRespawn = true, islandEvent = ev.id,
					zone = { center = pos, radius = k.radius },
					onDeath = function(m)
						for pl in pairs(m.damageBy or {}) do
							ev.defenders[pl] = true
						end
					end,
				})
				if mob then
					table.insert(ev.mobs, mob)
					ev.left += 1
				end
			end
			if #ev.mobs == 0 then
				return nil, "no raider could spawn"
			end
			running[isl.id] = ev
			publish(ev)
			tell(players, "⚠️ " .. isl.name .. ": " .. k.start, "bad")
			return ev
		end
	end
	return nil, "this island has no place for that event"
end

function IE.Running()
	return running
end

-- Dev tab: beat the event running on that island right now, with you as its defender (the loop pays out)
function IE.DevWin(player, islandId)
	local ev = running[islandId]
	if not ev then
		return false, "no event running on this island"
	end
	ev.defenders[player] = true
	for _, mob in ipairs(ev.mobs) do
		if not mob.dead then
			pcall(R.MonsterService.Kill, mob)
		end
	end
	return true, "Raiders down: rewards in a moment"
end

function IE.Start()
	Players.PlayerRemoving:Connect(function(pl)
		greeted[pl] = nil
	end)
	for _, isl in ipairs(Islands.List) do
		nextAt[isl.id] = os.clock() + rnd(Cfg.FirstAfter)
	end
	task.spawn(function()
		while true do
			task.wait(2)
			local now = os.clock()
			-- running events: count the fallen, end on time
			for _, ev in pairs(running) do
				local left = 0
				for _, mob in ipairs(ev.mobs) do
					if not mob.dead then
						left += 1
						for pl in pairs(mob.damageBy or {}) do
							ev.defenders[pl] = true -- (a raider still standing at the end counts its hitters too)
						end
					end
				end
				if left ~= ev.left then
					ev.left = left
					publish(ev)
				end
				if left == 0 then
					finish(ev, true)
				elseif os.time() >= ev.endsAt then
					finish(ev, false)
				end
			end
			-- new events: islands with players on them whose time has come
			local count = 0
			for _ in pairs(running) do
				count += 1
			end
			for _, isl in ipairs(Islands.List) do
				if count >= Cfg.MaxAtOnce then
					break
				end
				if not running[isl.id] and now >= (nextAt[isl.id] or math.huge) then
					nextAt[isl.id] = now + rnd(Cfg.Every)
					if #playersOn(isl) > 0 and IE.StartEvent(isl.id) then
						count += 1
					end
				end
			end
		end
	end)
end

return IE
