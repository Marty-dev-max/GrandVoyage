-- U1 Legends = Unique Scenarios (docs/Plan-Legends.md sec 1, data in Config/Legends). Watches what players really do
-- (LS.Event from MonsterService kills, CombatService parries / hits, MobBrain deeds, deaths), unlocks a hidden story
-- when its trigger is met (gold UNIQUE SCENARIO banner), walks its steps and grants the chosen ending.
-- Save: p.legend = { counters = { [key] = n }, active = { [id] = { step, n } }, done = { [id] = endingId }, flags = {} }
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Legends = require(Shared.Config.Legends)
local Net = require(Shared.Modules.Net)
local DayClock = require(Shared.Modules.DayClock)

local LS = {}
local R

local function stateOf(p)
	p.legend = p.legend or {}
	local s = p.legend
	s.counters = s.counters or {}
	s.active = s.active or {}
	s.done = s.done or {}
	s.flags = s.flags or {}
	return s
end

-- does event (kind, target, info) count for condition c?
function LS.Matches(c, kind, target, info, night)
	if c.kind ~= kind or (c.target and c.target ~= target) then
		return false
	end
	if c.flawless and not (info and info.flawless) then
		return false
	end
	if c.night and not night then
		return false
	end
	return true
end

-- the whole state machine, no Roblox calls (tested offline): returns a list of what happened
-- { { "unlock", id } | { "step", id } | { "ending", id, endingId } }
function LS.Apply(s, kind, target, info, night)
	local out = {}
	-- streak resets: a monster hurt you / you went down
	if kind == "Hit" or kind == "Die" then
		for _, id in ipairs(Legends.Order) do
			local sc = Legends.Scenarios[id]
			if not s.done[id] and not s.active[id] then
				for i, c in ipairs(sc.trigger) do
					if c.resetOn == kind then
						s.counters[id .. ":" .. i] = nil
					end
				end
			end
			local a = s.active[id]
			local st = a and sc.steps[a.step]
			if st and st.goal and st.goal.resetOn == kind then
				a.n = 0
			end
		end
		return out
	end
	for _, id in ipairs(Legends.Order) do
		local sc = Legends.Scenarios[id]
		if s.done[id] then
			continue
		end
		local a = s.active[id]
		if a then
			local st = sc.steps[a.step]
			if st and st.goal and LS.Matches(st.goal, kind, target, info, night) then
				a.n += 1
				if a.n >= (st.goal.count or 1) then
					if a.step >= #sc.steps then
						s.done[id] = st.ending or "done"
						s.active[id] = nil
						table.insert(out, { "ending", id, s.done[id] })
					else
						a.step += 1
						a.n = 0
						table.insert(out, { "step", id })
					end
				end
			end
		else
			local all = true
			for i, c in ipairs(sc.trigger) do
				local key = id .. ":" .. i
				local n = s.counters[key] or 0
				if LS.Matches(c, kind, target, info, night) then
					n += 1
					s.counters[key] = n
				end
				if n < (c.count or 1) then
					all = false
				end
			end
			if all then
				for i in ipairs(sc.trigger) do
					s.counters[id .. ":" .. i] = nil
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

-- for the Quests -> Legends tab: only stories you found; the rest is a count
function LS.View(p)
	local s = stateOf(p)
	local v = { active = {}, done = {}, hidden = 0 }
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
			table.insert(v.done, { id = id, name = sc.name, icon = sc.icon, tier = sc.tier, text = e and e.text, title = e and e.title })
		else
			v.hidden += 1
		end
	end
	return v
end

local function grantEnding(player, id, endingId)
	local e = Legends.Scenarios[id].endings[endingId]
	if not e then
		return
	end
	if e.beli then
		R.PlayerService.AddBeli(player, e.beli)
	end
	local got = {}
	for _, it in ipairs(e.items or {}) do
		R.InventoryService.AddItem(player, it[1], it[2])
		table.insert(got, { id = it[1], qty = it[2] })
	end
	if e.rep then
		pcall(R.RepService.Add, player, e.rep)
	end
	if e.flag then
		stateOf(R.PlayerService.Profile(player)).flags[e.flag] = true
	end
	if e.title then
		R.TitleService.Grant(player, e.title)
	end
	R.WorldFirstService.Claim(player, "Legend_" .. id)
	Net.Push(player, "Loot", { beli = e.beli, items = got })
	Net.Push(player, "LegendEnd", { id = id, name = Legends.Scenarios[id].name, icon = Legends.Scenarios[id].icon, text = e.text })
end

local function pushAll(player, p, results)
	for _, r in ipairs(results) do
		local sc = Legends.Scenarios[r[2]]
		if r[1] == "unlock" then
			Net.Push(player, "LegendUnlock", { id = r[2], name = sc.name, icon = sc.icon, intro = sc.intro, tier = sc.tier })
		elseif r[1] == "ending" then
			grantEnding(player, r[2], r[3])
		end
	end
	Net.Push(player, "Legends", LS.View(p))
	R.PlayerService.MarkDirty(player)
end

-- kind = Kill | Parry | Spare | Rob | Hit | Die; info.flawless for kills
function LS.Event(player, kind, target, info)
	local p = R.PlayerService.Profile(player)
	if not p then
		return
	end
	local results = LS.Apply(stateOf(p), kind, target, info, DayClock.IsNight())
	if #results > 0 then
		pushAll(player, p, results)
	elseif kind ~= "Hit" and kind ~= "Die" and next(p.legend.active) then
		Net.Push(player, "Legends", LS.View(p)) -- progress on an active step
	end
end

function LS.Init(registry)
	R = registry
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
		Net.Push(player, "Legends", LS.View(p))
		R.PlayerService.MarkDirty(player)
		return true
	end, 0.5)
	Net.Handle("LegendView", function(player)
		local p = R.PlayerService.Profile(player)
		if not p then
			return false
		end
		return true, nil, LS.View(p)
	end, 0.5)
end

return LS
