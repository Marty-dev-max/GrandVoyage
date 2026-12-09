-- U1 Legends = Unique Scenarios (docs/Plan-Legends.md sec 1, data in Config/Legends). Watches what players really do
-- (LS.Event from MonsterService kills, CombatService parries / hits, MobBrain deeds, deaths), unlocks a hidden story
-- when its trigger is met (gold UNIQUE SCENARIO banner), walks its steps and grants the chosen ending.
-- Save: p.legend = { counters = { [key] = n }, active = { [id] = { step, n } }, done = { [id] = endingId }, flags = {},
--   paid = { ["id:ending"] = true } (items / beli already given for that ending), hintIx = n (rumor rotation) }
-- U1 leftovers (0.1.104): Arrive spots (Legends.Spots, checked every 2 s), Talk goals + rumors (WorldBuilder talkTo ->
-- LS.OnTalk), Rowan's Old Compass leads (`leads` in the view while you carry RowanCompass), Legend Rewind (Store token,
-- request LegendRewind: back to the story's choice, the old ending's title / flag / rep taken back).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Legends = require(Shared.Config.Legends)
local Net = require(Shared.Modules.Net)
local DayClock = require(Shared.Modules.DayClock)
local WeaponInfo = require(Shared.Modules.WeaponInfo)
local ItemDB = require(Shared.Modules.ItemDB)
local SeaZones = require(Shared.Modules.SeaZones)
local Factions = require(Shared.Config.Factions)
local Monsters = require(Shared.Config.Monsters)
local Finishers = require(Shared.Config.Finishers)
local OriginChapters = require(Shared.Config.OriginChapters)

local LS = {}
local R
-- U8: when a player last used an item (food = potions) / cast a skill, for the noPotion / noSkill fight conditions
local lastUse, lastSkill = {}, {}

local RUMOR_ROLES = { Guide = true, Tavern = true }
local RUMOR_COOLDOWN = 40 -- seconds between two rumors for one player
local COMPASS = "RowanCompass"

local function stateOf(p)
	p.legend = p.legend or {}
	local s = p.legend
	s.counters = s.counters or {}
	s.active = s.active or {}
	s.done = s.done or {}
	s.flags = s.flags or {}
	s.paid = s.paid or {}
	return s
end

LS.StateOf = stateOf -- U7: the Informant sells hints (NpcTalkService)

-- does event (kind, target, info) count for condition c?
function LS.Matches(c, kind, target, info, night)
	if c.kind ~= kind or (c.target and c.target ~= target) then
		return false
	end
	if c.targets and not table.find(c.targets, target) then
		return false
	end
	if c.island and not (info and info.island == c.island) then
		return false
	end
	if c.tide and not (info and info.tide) then
		return false
	end
	if c.flawless and not (info and info.flawless) then
		return false
	end
	if c.night and not night then
		return false
	end
	-- U8 fight conditions (a Kill's info, LS.Event fills them in)
	if c.weapon and not (info and (info.weapon == c.weapon or (type(c.weapon) == "table" and table.find(c.weapon, info.weapon)))) then
		return false
	end
	if c.within and not (info and info.secs and info.secs <= c.within) then
		return false
	end
	if c.noPotion and not (info and info.noPotion) then
		return false
	end
	if c.noSkill and not (info and info.noSkill) then
		return false
	end
	if c.fruit and not (info and info.fruit) then
		return false
	end
	if c.gap and not (info and info.gap and info.gap >= c.gap) then
		return false
	end
	if c.secret and not (info and info.secret == c.secret) then -- U8 (0.1.156) secret mini boss
		return false
	end
	-- U8 batch 4: sea / standing conditions (LS.Event fills rep / bounty / merciful for every event)
	if c.zone and not (info and info.zone == c.zone) then
		return false
	end
	if c.morale and not (info and info.morale and info.morale < c.morale) then
		return false
	end
	if c.shipHp and not (info and info.shipHp and info.shipHp >= c.shipHp) then
		return false
	end
	if c.bounty and not (info and info.bounty and info.bounty >= c.bounty) then
		return false
	end
	if c.merciful and not (info and info.merciful) then
		return false
	end
	if c.parts and not (info and info.kinds and info.kinds >= c.parts and info.allCats) then
		return false
	end
	if c.rep then
		for f, tier in pairs(c.rep) do
			if not (info and info.rep and (info.rep[f] or -9) >= tier) then
				return false
			end
		end
	end
	return true
end

-- U8 batch 4: one more for a counter; `distinct` conditions only count a target they have not seen yet
local function bump(seen, key, c, target, n)
	if not c.distinct then
		return n + 1
	end
	local set = seen[key] or {}
	seen[key] = set
	local t = tostring(target)
	if set[t] then
		return n
	end
	set[t] = true
	return n + 1
end

-- the whole state machine, no Roblox calls (tested offline): returns a list of what happened
-- { { "unlock", id } | { "step", id } | { "ending", id, endingId } }
-- book = { order, defs } (0.1.298: the Origin chapters, Config/OriginChapters.Book); nil = the Legends. A story with
-- no `trigger` never unlocks here (chapters are opened by OriginChapterService).
function LS.Apply(s, kind, target, info, night, book)
	local order = book and book.order or Legends.Order
	local defs = book and book.defs or Legends.Scenarios
	local out = {}
	s.seen = s.seen or {} -- U8 batch 4: targets already counted by `distinct` trigger conditions
	-- streak resets: a monster hurt you / you went down
	if kind == "Hit" or kind == "Die" then
		for _, id in ipairs(order) do
			local sc = defs[id]
			if not s.done[id] and not s.active[id] then
				for i, c in ipairs(sc.trigger or {}) do
					if c.resetOn == kind then
						s.counters[id .. ":" .. i] = nil
						s.seen[id .. ":" .. i] = nil
					end
				end
			end
			local a = s.active[id]
			local st = a and sc.steps[a.step]
			if st and st.goal and st.goal.resetOn == kind then
				a.n = 0
				a.seen = nil
			end
		end
		return out
	end
	for _, id in ipairs(order) do
		local sc = defs[id]
		if s.done[id] then
			continue
		end
		local a = s.active[id]
		if a then
			local st = sc.steps[a.step]
			if st and st.goal and LS.Matches(st.goal, kind, target, info, night) then
				a.seen = a.seen or {}
				a.n = bump(a.seen, "step", st.goal, target, a.n)
				if next(a.seen) == nil then
					a.seen = nil
				end
				if a.n >= (st.goal.count or 1) then
					if a.step >= #sc.steps then
						s.done[id] = st.ending or "done"
						s.active[id] = nil
						table.insert(out, { "ending", id, s.done[id] })
					else
						a.step += 1
						a.n = 0
						a.seen = nil
						table.insert(out, { "step", id })
					end
				end
			end
		elseif sc.trigger then
			local all = true
			for i, c in ipairs(sc.trigger) do
				local key = id .. ":" .. i
				local n = s.counters[key] or 0
				if LS.Matches(c, kind, target, info, night) then
					n = bump(s.seen, key, c, target, n)
					s.counters[key] = n
				end
				if n < (c.count or 1) then
					all = false
				end
			end
			if all then
				for i in ipairs(sc.trigger) do
					s.counters[id .. ":" .. i] = nil
					s.seen[id .. ":" .. i] = nil
				end
				s.active[id] = { step = 1, n = 0 }
				table.insert(out, { "unlock", id })
			end
		end
	end
	return out
end

-- a choice step answered: returns the ending id or nil
function LS.Choose(s, id, choiceId)
	local sc = Legends.Scenarios[id]
	local a = s.active[id]
	local st = sc and a and sc.steps[a.step]
	if not (st and st.choice) then
		return nil
	end
	for _, c in ipairs(st.choice) do
		if c.id == choiceId then
			s.done[id] = c.ending
			s.active[id] = nil
			return c.ending
		end
	end
	return nil
end

-- Legend Rewind on a finished story: back to its choice step. Returns the old ending id or nil (not finished / no
-- choice). The old ending counts as paid so choosing it again later never pays its items twice.
function LS.Rewind(s, id)
	local old = s.done[id]
	local step = Legends.ChoiceStep(id)
	if not (old and step) then
		return nil
	end
	s.paid[id .. ":" .. old] = true
	s.done[id] = nil
	s.active[id] = { step = step, n = 0 }
	return old
end

function LS.CanRewindAny(p)
	local s = stateOf(p)
	for id in pairs(s.done) do
		if Legends.ChoiceStep(id) then
			return true
		end
	end
	return false
end

-- where Rowan's Old Compass points: stories you have not found (their `at` spot) and active steps that ask you to go
-- somewhere (Arrive goals). Returns { { x, z, r } } in world studs.
function LS.Leads(s)
	local out = {}
	local function add(spotId)
		local pos, r = Legends.SpotPos(spotId)
		if pos then
			table.insert(out, { x = math.floor(pos.X), z = math.floor(pos.Y), r = math.floor(r) })
		end
	end
	for _, id in ipairs(Legends.Order) do
		local sc = Legends.Scenarios[id]
		if not s.done[id] then
			local a = s.active[id]
			local st = a and sc.steps[a.step]
			if st and st.goal and (st.goal.kind == "Arrive" or (st.goal.kind == "Deliver" and Legends.Spots[st.goal.target])) then -- U8: Deliver spots too
				add(st.goal.target)
			elseif not a and sc.at then
				add(sc.at)
			end
		end
	end
	return out
end

-- the next rumor about a story still hidden on this island (rotates through them), or nil
-- clear = the island is Friendly or better (U4 Affinity): its own stories are told with their clearer `clues`
function LS.NextHint(s, islandId, clear)
	local pool = {}
	for _, id in ipairs(Legends.Order) do
		local sc = Legends.Scenarios[id]
		if (sc.island == nil or sc.island == islandId) and not s.done[id] and not s.active[id] then
			for _, h in ipairs(clear and sc.island == islandId and sc.clues or sc.hints or {}) do
				table.insert(pool, h)
			end
		end
	end
	if #pool == 0 then
		return nil
	end
	s.hintIx = ((s.hintIx or 0) % #pool) + 1
	return pool[s.hintIx]
end

-- for the Quests -> Legends tab: only stories you found; the rest is a count
function LS.View(p)
	local s = stateOf(p)
	local v = { active = {}, done = {}, hidden = 0, rewinds = p.storeTokens and p.storeTokens.LegendRewind or 0 }
	for _, id in ipairs(Legends.Order) do
		local sc = Legends.Scenarios[id]
		local a = s.active[id]
		if a then
			local st = sc.steps[a.step]
			local choices
			for _, c in ipairs(st.choice or {}) do
				choices = choices or {}
				table.insert(choices, { id = c.id, label = c.label })
			end
			table.insert(v.active, {
				id = id, name = sc.name, icon = sc.icon, tier = sc.tier, intro = sc.intro, text = st.text,
				n = a.n, need = st.goal and (st.goal.count or 1), choices = choices,
			})
		elseif s.done[id] then
			local e = sc.endings[s.done[id]]
			table.insert(v.done, { id = id, name = sc.name, icon = sc.icon, tier = sc.tier, text = e and e.text, title = e and e.title, canRewind = Legends.ChoiceStep(id) ~= nil })
		else
			v.hidden += 1
		end
	end
	return v
end

local function grantEnding(player, id, endingId)
	local e = Legends.Scenarios[id].endings[endingId]
	local p = R.PlayerService.Profile(player)
	if not (e and p) then
		return
	end
	local s = stateOf(p)
	-- items / beli only the first time this ending is reached (a Legend Rewind must not farm them)
	local key = id .. ":" .. endingId
	local pay = not s.paid[key]
	s.paid[key] = true
	local got = {}
	if pay then
		if e.beli then
			R.PlayerService.AddBeli(player, e.beli)
		end
		for _, it in ipairs(e.items or {}) do
			R.InventoryService.AddItem(player, it[1], it[2])
			table.insert(got, { id = it[1], qty = it[2] })
		end
	end
	if e.rep then
		pcall(R.RepService.Add, player, e.rep)
	end
	if e.flag then
		s.flags[e.flag] = true
	end
	if e.title then
		R.TitleService.Grant(player, e.title)
	end
	R.WorldFirstService.Claim(player, "Legend_" .. id)
	pcall(R.AffinityService.OnLegend, player, id) -- U4: a story of that island
	task.defer(function()
		pcall(R.QuestService.Check, player) -- O1 Trials: Legends of the Sea pays at once
	end)
	if pay then
		Net.Push(player, "Loot", { beli = e.beli, items = got })
	end
	Net.Push(player, "LegendEnd", { id = id, name = Legends.Scenarios[id].name, icon = Legends.Scenarios[id].icon, text = e.text })
end

-- Legend Rewind: what the old ending gave that belongs to the choice is taken back (title, flag, reputation)
local function revokeEnding(player, p, id, endingId)
	local e = Legends.Scenarios[id].endings[endingId]
	if not e then
		return
	end
	if e.flag then
		stateOf(p).flags[e.flag] = nil
	end
	if e.rep then
		local back = {}
		for f, n in pairs(e.rep) do
			back[f] = -n
		end
		pcall(R.RepService.Add, player, back)
	end
	if e.title and p.titles then
		p.titles[e.title] = nil
		if p.title == e.title then
			p.title = nil
		end
		pcall(R.TitleService.SetAttributes, player, p)
	end
end

-- the view the client gets (with the compass leads while you carry Rowan's Old Compass)
local function viewFor(player, p)
	local v = LS.View(p)
	if R.OriginChapterService then
		v.chapters = R.OriginChapterService.View(p) -- 0.1.298: your Origin's chapters 2 + 3
	end
	if R.InventoryService.Count(player, COMPASS) > 0 then
		v.leads = LS.Leads(stateOf(p))
	end
	return v
end

LS.ViewFor = function(player, p) -- 0.1.298: OriginChapterService pushes this view after a chapter moves
	return viewFor(player, p)
end

function LS.Refresh(player)
	local p = R.PlayerService.Profile(player)
	if p then
		Net.Push(player, "Legends", viewFor(player, p))
	end
end

-- events that come often (ticks, walking, talking): no progress push unless something happened
local QUIET = { Hit = true, Die = true, Arrive = true, Talk = true, Sail = true, Island = true }

local function pushAll(player, p, results)
	local ended = {}
	for _, r in ipairs(results) do
		local sc = Legends.Scenarios[r[2]]
		if r[1] == "unlock" then
			Net.Push(player, "LegendUnlock", { id = r[2], name = sc.name, icon = sc.icon, intro = sc.intro, tier = sc.tier })
		elseif r[1] == "ending" then
			grantEnding(player, r[2], r[3])
			table.insert(ended, r[2])
		end
	end
	Net.Push(player, "Legends", viewFor(player, p))
	R.PlayerService.MarkDirty(player)
	-- U8 batch 4: a finished story is itself an event ("Legend", Legend of the First Sea counts them)
	for _, id in ipairs(ended) do
		LS.Event(player, "Legend", id)
	end
end

-- kind = Kill | Parry | Spare | Rob | Hit | Die | Arrive | Talk | Veteran | Grudge; info.flawless for kills,
-- info.island for Talk, info.tide for Veteran (VeteranService)
-- U8: what a kill looked like (MonsterService passes `since` = when you first hurt it, `level` = its level)
local function killInfo(player, p, info)
	info = info or {}
	info.weapon = WeaponInfo.TypeOf(p)
	info.fruit = p.fruit and p.fruit.id or nil -- U8: a Cursed Fruit user (Commodore's Seastone)
	if info.since then
		info.secs = os.clock() - info.since
		info.noPotion = (lastUse[player] or -math.huge) < info.since
		info.noSkill = (lastSkill[player] or -math.huge) < info.since
	end
	if info.level then
		info.gap = info.level - (p.baseLevel or 1)
	end
	-- U8 batch 4: your own ship's hull left, while you stand on it (Bay Serpent's Egg)
	local ship = R.ShipService.GetShipOf(player)
	if ship and ship.maxHp and ship.maxHp > 0 and R.ShipService.IsAboard(player, ship) then
		info.shipHp = (ship.hp or 0) / ship.maxHp
	end
	return info
end

-- U8 batch 4: who you are right now, for every event: standing tier per faction, bounty, never cut down a monster
-- that gave up (MobBrain deed "ruthless")
local function standing(player, p, info)
	info = info or {}
	info.rep = {}
	for _, f in ipairs(Factions.Order) do
		info.rep[f] = Factions.TierOf(R.RepService.Score(p, f)).tier
	end
	info.bounty = p.bounty or 0
	info.merciful = not (p.deeds and (p.deeds.ruthless or 0) > 0)
	return info
end

-- U8 Deliver goals: standing in the goal's spot (an Arrive) or talking to its NPC (a Talk) with every item hands them
-- over (taken from the bag) and counts as a "Deliver" event; short of items = a toast with what is still missing
function LS.DeliverGoals(s, book)
	local list = {}
	for _, id in ipairs(book and book.order or Legends.Order) do
		local a = s.active[id]
		local st = a and (book and book.defs or Legends.Scenarios)[id].steps[a.step]
		if st and st.goal and st.goal.kind == "Deliver" then
			table.insert(list, { id = id, goal = st.goal })
		end
	end
	return list
end
local function tryDeliver(player, p, kind, target, info)
	local list = LS.DeliverGoals(stateOf(p))
	if type(p.chapters) == "table" and p.chapters.active then -- 0.1.298: Origin chapters deliver the same way
		for _, d in ipairs(LS.DeliverGoals(p.chapters, OriginChapters.Book)) do
			table.insert(list, d)
		end
	end
	for _, d in ipairs(list) do
		local g = d.goal
		local here = (kind == "Arrive" and g.target == target and not g.island)
			or (kind == "Talk" and g.target == target and info and info.island == g.island)
		if here then
			local short = {}
			for _, it in ipairs(g.items) do
				local have = R.InventoryService.Count(player, it[1])
				if have < it[2] then
					local def = ItemDB.Get(it[1])
					table.insert(short, (it[2] - have) .. " x " .. (def and def.name or it[1]))
				end
			end
			if #short > 0 then
				local sc = Legends.Scenarios[d.id] or OriginChapters.Chapters[d.id]
				R.PlayerService.Notify(player, sc.icon .. " Still needed: " .. table.concat(short, ", "), "info")
			else
				for _, it in ipairs(g.items) do
					R.InventoryService.RemoveItem(player, it[1], it[2])
				end
				LS.Event(player, "Deliver", target, info)
			end
		end
	end
end

function LS.Event(player, kind, target, info)
	local p = R.PlayerService.Profile(player)
	if not p then
		return
	end
	if kind == "Kill" then
		info = killInfo(player, p, info)
	elseif kind == "Arrive" or kind == "Talk" then
		tryDeliver(player, p, kind, target, info)
	end
	if kind ~= "Hit" and kind ~= "Die" then
		info = standing(player, p, info)
	end
	local night = DayClock.IsNight()
	local results = LS.Apply(stateOf(p), kind, target, info, night)
	-- 0.1.298: the same event moves your Origin's open chapter (true = it moved: push the view)
	local OCS = R.OriginChapterService
	local chapterMoved = OCS and OCS.Apply(player, p, kind, target, info, night)
	if #results > 0 then
		pushAll(player, p, results)
	elseif chapterMoved or (not QUIET[kind] and (next(p.legend.active) or (OCS and OCS.HasActive(p)))) then
		Net.Push(player, "Legends", viewFor(player, p)) -- progress on an active step
	end
end

-- U8 batch 4: what a launched design is made of: kinds = different part ids, allCats = a part of every category
function LS.ShipInfo(design)
	local Parts = require(Shared.Config.ShipParts).Parts
	local ids, cats, kinds = {}, {}, 0
	for _, part in ipairs(require(Shared.Modules.ShipStats).Parts(design)) do
		local def = Parts[part.id]
		if def and not ids[part.id] then
			ids[part.id] = true
			kinds += 1
			cats[def.category or "?"] = true
		end
	end
	local all = true
	for _, def in pairs(Parts) do
		if def.category and not cats[def.category] then
			all = false
		end
	end
	return { kinds = kinds, allCats = all }
end

-- ShipService.Launch (a real ship, not a test sail): "Launch" event
function LS.OnLaunch(player, design)
	LS.Event(player, "Launch", nil, LS.ShipInfo(design))
end

-- U8 (0.1.156): a Trusted island's Guide (Island Affinity tier 2) teaches the island's secret finisher
-- (Config/Finishers) and puts it in your BASIC set; talking to the Guide of another Trusted island whose finisher you
-- know switches back to that one. Returns true when something changed.
function LS.TeachFinisher(player, islandId)
	local p = R.PlayerService.Profile(player)
	local sk = Finishers.ByIsland[islandId or ""]
	if not (p and sk and R.AffinityService and R.AffinityService.Tier(p, islandId) >= 2) then
		return false
	end
	p.finishers = p.finishers or {}
	local new = not p.finishers[sk.id]
	if not new and p.finisher == sk.id then
		return false
	end
	p.finishers[sk.id] = true
	p.finisher = sk.id
	R.PlayerService.MarkDirty(player)
	task.delay(1.6, function() -- after the quest dialog opens
		if player.Parent then
			Net.Push(player, "Toast", {
				text = new and ("🗝️ This island trusts you. Secret finisher learned: " .. sk.name .. " (skill row of your fists / weapon)")
					or ("🗝️ " .. sk.name .. " is your finisher again (fists / weapon skill row)"),
				kind = "good",
			})
		end
	end)
	return true
end

-- an NPC "Talk" prompt (WorldBuilder talkTo): Talk goals, then maybe a rumor about a story still hidden here
local lastRumor = {}
function LS.OnTalk(player, role, islandId)
	if type(role) ~= "string" or type(islandId) ~= "string" then
		return
	end
	LS.Event(player, "Talk", role, { island = islandId })
	if role == "Guide" then
		LS.TeachFinisher(player, islandId)
	end
	if not RUMOR_ROLES[role] then
		return
	end
	local now = os.clock()
	if lastRumor[player] and now - lastRumor[player] < RUMOR_COOLDOWN then
		return
	end
	local p = R.PlayerService.Profile(player)
	local clear = p and R.AffinityService and R.AffinityService.Tier(p, islandId) >= 1
	local hint = p and LS.NextHint(stateOf(p), islandId, clear)
	if hint then
		lastRumor[player] = now
		local who = role == "Guide" and "Rowan" or "The Tavern Keeper"
		if role == "Guide" then
			local Quests = require(Shared.Config.Quests)
			who = Quests.Guide[islandId] or who
		end
		task.delay(1.2, function() -- after the quest dialog / shop window opens
			if player.Parent then
				Net.Push(player, "Toast", { text = (clear and "🤝 " .. who .. " trusts you: \"" or "💬 " .. who .. " leans in: \"") .. hint .. "\"", kind = "info" })
			end
		end)
	end
end

function LS.Init(registry)
	R = registry
end

-- Arrive spots: fire once when a player walks into one (standing there does not fire again)
local inside = {} -- player -> { [spotId] = true }
local onIsland = {} -- player -> island id they are on (U8 batch 4 "Island" events)
local spotList = {}
for id in pairs(Legends.Spots) do
	local pos, r = Legends.SpotPos(id)
	table.insert(spotList, { id = id, pos = pos, r = r, y = Legends.Spots[id].y })
end

-- ===== U8 (0.1.156) secret mini bosses (Legends.Secrets): one per player and secret, only while a step wants it =====
local secretMobs = {} -- player -> { [secretId] = mob }
local SECRET_NEAR = 70 -- studs past the spot's radius: come this close and it comes out
local SECRET_FAR = 260 -- go this far away and it goes back into hiding

function LS.SecretDef(sid)
	local sd = Legends.Secrets[sid]
	local base = sd and Monsters[sd.base]
	if not base then
		return nil
	end
	local def = table.clone(base)
	def.secret = sid
	def.name = sd.name
	def.level = base.level + (sd.levels or 0)
	def.atk = math.floor(base.atk * (sd.atkMult or 1))
	def.def = math.floor((base.def or 0) * (sd.defMult or 1))
	def.exp = math.floor(base.exp * (sd.exp or 1))
	def.jobExp = math.floor((base.jobExp or 0) * (sd.exp or 1))
	def.drops = sd.drops or base.drops
	def.mini = def.mini or { secret = true } -- shows as an Elite (model attribute)
	return def
end

-- the secrets this player's active steps are waiting for
local function wantedSecrets(p)
	local out = {}
	for _, id in ipairs(Legends.Order) do
		local a = p.legend and p.legend.active and p.legend.active[id]
		local st = a and Legends.Scenarios[id].steps[a.step]
		if st and st.goal and st.goal.secret then
			out[st.goal.secret] = true
		end
	end
	for _, id in ipairs(OriginChapters.Order) do -- 0.1.298: an Origin chapter's mini boss
		local a = type(p.chapters) == "table" and p.chapters.active and p.chapters.active[id]
		local st = a and OriginChapters.Chapters[id].steps[a.step]
		if st and st.goal and st.goal.secret then
			out[st.goal.secret] = true
		end
	end
	return out
end

local groundParams -- made on first use (the offline Lune test loads this file without RaycastParams)
local function groundAt(pos2)
	if not groundParams then
		groundParams = RaycastParams.new()
		groundParams.FilterType = Enum.RaycastFilterType.Include
	end
	local world = workspace:FindFirstChild("World")
	groundParams.FilterDescendantsInstances = { world or workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(pos2.X, 400, pos2.Y), Vector3.new(0, -500, 0), groundParams)
	return hit and hit.Position or Vector3.new(pos2.X, 20, pos2.Y)
end

local function rescale(mob, k)
	local model, hum = mob.model, mob.hum
	local hip = hum and hum.HipHeight or 0
	local ok = pcall(function()
		model:ScaleTo(model:GetScale() * k)
	end)
	if ok and hum and hum.HipHeight > 0 and math.abs(hum.HipHeight - hip) < 1e-3 then
		hum.HipHeight = hip * k -- some rigs keep their old hip height after ScaleTo (VeteranService does the same)
	end
end

local function dropSecret(player, sid)
	local list = secretMobs[player]
	local mob = list and list[sid]
	if list then
		list[sid] = nil
	end
	if mob and not mob.dead then
		pcall(R.MonsterService.Remove, mob)
	end
end

local function checkSecrets(player, p, root)
	local want = wantedSecrets(p)
	local list = secretMobs[player] or {}
	secretMobs[player] = list
	for sid, mob in pairs(list) do
		if mob.dead or not want[sid] then
			dropSecret(player, sid)
		end
	end
	for sid in pairs(want) do
		local sd = Legends.Secrets[sid]
		local pos, r = Legends.SpotPos(sd.at)
		local d = (Vector2.new(root.Position.X, root.Position.Z) - pos).Magnitude
		local mob = list[sid]
		if mob and d > r + SECRET_FAR then
			dropSecret(player, sid)
		elseif not mob and d <= r + SECRET_NEAR and (not sd.night or DayClock.IsNight()) then
			local def = LS.SecretDef(sid)
			local at = groundAt(pos)
			mob = def and R.MonsterService.Spawn(sd.base, at, { def = def, hpMult = sd.hpMult, noRespawn = true,
				zone = { center = at, radius = math.max(16, r * 0.6) } })
			if mob then
				list[sid] = mob
				if sd.scale and sd.scale ~= 1 then
					rescale(mob, sd.scale)
				end
				mob.model:SetAttribute("SecretFor", player.UserId)
				Net.FX("MobAlert", { model = mob.model }, at, 250)
				Net.Push(player, "Toast", { text = "⚠️ " .. sd.name .. " has come out to face you!", kind = "bad" })
			end
		end
	end
end

local function checkSpots(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local here = inside[player] or {}
	inside[player] = here
	local flat = Vector2.new(root.Position.X, root.Position.Z)
	for _, sp in ipairs(spotList) do
		local dist = (flat - sp.pos).Magnitude
		local isIn = dist <= sp.r and (not sp.y or root.Position.Y >= sp.y)
		if isIn and not here[sp.id] then
			here[sp.id] = true
			LS.Event(player, "Arrive", sp.id)
		elseif not isIn and here[sp.id] and (dist > sp.r + 10 or (sp.y and root.Position.Y < sp.y - 6)) then
			here[sp.id] = nil -- a little slack so walking along the edge (or down from a high spot) does not flicker
		end
	end
	local p = R.PlayerService.Profile(player)
	if p then
		if R.OriginChapterService then
			R.OriginChapterService.Tick(player, p) -- 0.1.298: open a chapter once its level / story point is reached
		end
		checkSecrets(player, p, root)
	end
	-- U8 batch 4: "Island" when you set foot inside an island's radius (once per visit), "Sail" every tick you stand
	-- on a ship at sea (info: sea zone + that ship's morale)
	local isl, d = SeaZones.NearestIsland(root.Position)
	if isl and d <= (isl.radius or 0) then
		if onIsland[player] ~= isl.id then
			onIsland[player] = isl.id
			LS.Event(player, "Island", isl.id)
		end
	elseif not isl or d > (isl.radius or 0) + 60 then
		onIsland[player] = nil
	end
	local ship = R.ShipService.Under(player)
	if ship and ship.morale and not ship.npc and not ship.test then
		LS.Event(player, "Sail", nil, { zone = SeaZones.Get(root.Position), morale = ship.morale })
	end
end

function LS.Start()
	Net.Handle("LegendChoose", function(player, data)
		local p = R.PlayerService.Profile(player)
		if not (p and type(data) == "table" and type(data.id) == "string" and type(data.choice) == "string") then
			return false
		end
		local endingId = LS.Choose(stateOf(p), data.id, data.choice)
		if not endingId then
			return false
		end
		grantEnding(player, data.id, endingId)
		Net.Push(player, "Legends", viewFor(player, p))
		R.PlayerService.MarkDirty(player)
		LS.Event(player, "Legend", data.id) -- U8 batch 4 (a re-choice after a Rewind is not counted twice: distinct)
		return true
	end, 0.5)
	Net.Handle("LegendView", function(player)
		local p = R.PlayerService.Profile(player)
		if not p then
			return false
		end
		return true, nil, viewFor(player, p)
	end, 0.5)
	-- spend a Legend Rewind token (Store) on a finished story with a choice
	Net.Handle("LegendRewind", function(player, data)
		local p = R.PlayerService.Profile(player)
		if not (p and type(data) == "table" and type(data.id) == "string" and Legends.Scenarios[data.id]) then
			return false
		end
		p.storeTokens = p.storeTokens or {}
		if (p.storeTokens.LegendRewind or 0) <= 0 then
			return false, "Buy a Legend Rewind in the Store first (Gems)"
		end
		local s = stateOf(p)
		local old = LS.Rewind(s, data.id)
		if not old then
			return false, "That story has no choice to make again"
		end
		p.storeTokens.LegendRewind -= 1
		revokeEnding(player, p, data.id, old)
		R.PlayerService.Notify(player, "⏪ " .. Legends.Scenarios[data.id].name .. ": choose again in Quests -> Legends", "good")
		Net.Push(player, "Legends", viewFor(player, p))
		R.PlayerService.MarkDirty(player)
		return true
	end, 1)
	-- the compass appears / its leads refresh when you get it (and on join)
	R.DataService.Loaded:Connect(function(player)
		task.delay(2, function()
			if player.Parent then
				LS.Refresh(player)
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		inside[player] = nil
		onIsland[player] = nil
		for sid in pairs(secretMobs[player] or {}) do
			dropSecret(player, sid)
		end
		secretMobs[player] = nil
		lastRumor[player] = nil
		lastUse[player] = nil
		lastSkill[player] = nil
	end)
	-- U8: noPotion / noSkill fights (any item used = a potion: food is the healing here)
	Net.AfterHandle(function(player, action, _, result)
		if result and result.ok then
			if action == "UseItem" then
				lastUse[player] = os.clock()
			elseif action == "CastSkill" then
				lastSkill[player] = os.clock()
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(2)
			for _, player in ipairs(Players:GetPlayers()) do
				if R.PlayerService.Profile(player) then
					local ok, err = pcall(checkSpots, player)
					if not ok then
						warn("[LegendService] spot check:", err)
					end
				end
			end
		end
	end)
end

return LS
