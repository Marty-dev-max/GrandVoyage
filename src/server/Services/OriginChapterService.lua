-- O4 + O6 (0.1.298-remake, docs/Plan-Origins-v2.md sec 2): chapters 2 and 3 of every Origin's own story
-- (Config/OriginChapters). They run on the Legends engine: LegendService.Event hands every event here (Apply), the
-- 2 s spot check calls Tick (a chapter opens once its level / story point is reached) and wants a chapter step's
-- secret mini boss like a Legend's. Save: p.chapters = { active = { [id] = { step, n } }, done = { [id] = endingId },
-- counters = {}, seen = {}, paid = { ["id:ending"] = true } }.
-- An ending with `haven = true` turns on the Echo Conch's Haven line (O5: p.conchHaven, attribute ConchHaven).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Chapters = require(Shared.Config.OriginChapters)
local Net = require(Shared.Modules.Net)

local OCS = {}
local R

local function stateOf(p)
	p.chapters = type(p.chapters) == "table" and p.chapters or {}
	local s = p.chapters
	s.active = s.active or {}
	s.done = s.done or {}
	s.counters = s.counters or {}
	s.paid = s.paid or {}
	return s
end
OCS.StateOf = stateOf

function OCS.HasActive(p)
	return type(p.chapters) == "table" and type(p.chapters.active) == "table" and next(p.chapters.active) ~= nil
end

-- pure: open every chapter this save may start now; returns the ids opened
function OCS.Unlocks(p)
	local s = stateOf(p)
	local out = {}
	for _, id in ipairs(Chapters.Order) do
		local ch = Chapters.Chapters[id]
		if not s.done[id] and not s.active[id] and Chapters.CanUnlock(ch, p) then
			s.active[id] = { step = 1, n = 0 }
			table.insert(out, id)
		end
	end
	return out
end

-- the Legends tab view: your Origin's chapters (open + finished) and what the next locked one needs
function OCS.View(p)
	local s = stateOf(p)
	local v = { origin = p.origin, active = {}, done = {} }
	for _, id in ipairs(Chapters.Order) do
		local ch = Chapters.Chapters[id]
		if ch.origin == p.origin then
			local a = s.active[id]
			if a then
				local st = ch.steps[a.step]
				local choices
				for _, c in ipairs(st.choice or {}) do
					choices = choices or {}
					table.insert(choices, { id = c.id, label = c.label })
				end
				-- 0.1.314: newest chapter first (book order is 1b, 2, 3): the HUD tracker shows active[1], and after a jump
				-- to chapter 3 it showed a still-open chapter 1b while the Legends tab led with chapter 3 (S2 QA)
				table.insert(v.active, 1, { id = id, n = ch.label or ch.n, name = ch.name, icon = ch.icon, tier = ch.tier, intro = ch.intro, text = st.text,
					step = a.step, steps = #ch.steps, have = a.n, need = st.goal and (st.goal.count or 1), choices = choices })
			elseif s.done[id] then
				local e = ch.endings[s.done[id]]
				table.insert(v.done, { id = id, n = ch.label or ch.n, name = ch.name, icon = ch.icon, text = e and e.text, title = e and e.title })
			end
		end
	end
	v.next = Chapters.NextLockedText(p, s.done, s.active) -- 0.1.302: an open chapter 3 read "opens at Lv 45"
	return v
end

local function push(player, p)
	Net.Push(player, "Legends", R.LegendService.ViewFor(player, p))
end

local function setHaven(player, p)
	player:SetAttribute("ConchHaven", p.conchHaven == true or nil)
end

-- the step's `done` lines in the dialog box (after the NPC's own quest line, so it speaks last)
local function sayDone(player, st)
	local d = st and st.done
	if not d then
		return
	end
	task.delay(0.4, function()
		if player.Parent then
			Net.Push(player, "QuestDialog", { speaker = d[1] ~= "" and d[1] or nil, lines = d[2] })
		end
	end)
end

local function grant(player, p, id, endingId)
	local ch = Chapters.Chapters[id]
	local e = ch and ch.endings[endingId]
	if not e then
		return
	end
	local s = stateOf(p)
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
		if e.rep then
			pcall(R.RepService.Add, player, e.rep)
		end
	end
	if e.title then
		R.TitleService.Grant(player, e.title)
	end
	if e.haven then -- O5: the Haven line of the Echo Conch
		p.conchHaven = true
		setHaven(player, p)
	end
	if pay then
		Net.Push(player, "Loot", { beli = e.beli, items = got })
	end
	Net.Push(player, "ChapterEnd", { id = id, n = ch.label or ch.n, name = ch.name, icon = ch.icon, text = e.text })
	task.defer(function()
		pcall(R.QuestService.Check, player) -- chapter 3 = the trial "Origin's Call"
	end)
end

-- every Legends event (LegendService.Event, info already filled in): returns true when a chapter moved
function OCS.Apply(player, p, kind, target, info, night)
	if not OCS.HasActive(p) then
		return false
	end
	local s = stateOf(p)
	-- which step each chapter was on (to say the finished step's `done` lines)
	local before = {}
	for id, a in pairs(s.active) do
		before[id] = a.step
	end
	local results = R.LegendService.Apply(s, kind, target, info, night, Chapters.Book)
	if #results == 0 then
		return false
	end
	for _, r in ipairs(results) do
		local ch = Chapters.Chapters[r[2]]
		local st = ch and ch.steps[before[r[2]] or 1]
		sayDone(player, st)
		if r[1] == "ending" then
			grant(player, p, r[2], r[3])
		end
	end
	R.PlayerService.MarkDirty(player)
	return true
end

-- every 2 s (LegendService spot check): open chapters whose time has come
function OCS.Tick(player, p)
	local opened = OCS.Unlocks(p)
	if #opened == 0 then
		return
	end
	for _, id in ipairs(opened) do
		local ch = Chapters.Chapters[id]
		Net.Push(player, "ChapterUnlock", { id = id, n = ch.label or ch.n, name = ch.name, icon = ch.icon, intro = ch.intro })
	end
	R.PlayerService.MarkDirty(player)
	push(player, p)
end

-- a chapter's choice step answered: returns the ending id or nil
function OCS.Choose(p, id, choiceId)
	local ch = Chapters.Chapters[id]
	local s = stateOf(p)
	local a = s.active[id]
	local st = ch and a and ch.steps[a.step]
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

-- Admin `chapter` (Dev tab): "Id" = open at step 1, "Id:n" = jump to step n, "Id:reset" = forget it
function OCS.AdminSet(player, value)
	local p = R.PlayerService.Profile(player)
	local id, arg = tostring(value or ""):match("^([%w_]+):?(%w*)$")
	local ch = id and Chapters.Chapters[id]
	if not (p and ch) then
		return false, "use Ch2_<Origin>, Ch3_<Origin>:2 or Ch2_<Origin>:reset"
	end
	local s = stateOf(p)
	s.done[id] = nil
	if arg == "reset" then
		s.active[id] = nil
		for k in pairs(s.paid) do
			if k:sub(1, #id + 1) == id .. ":" then
				s.paid[k] = nil
			end
		end
	else
		s.active[id] = { step = math.clamp(tonumber(arg) or 1, 1, #ch.steps), n = 0 }
	end
	R.PlayerService.MarkDirty(player)
	push(player, p)
	return true, id .. (s.active[id] and (" -> step " .. s.active[id].step) or " reset")
end

function OCS.Init(registry)
	R = registry
end

function OCS.Start()
	Net.Handle("ChapterChoose", function(player, data)
		local p = R.PlayerService.Profile(player)
		if not (p and type(data) == "table" and type(data.id) == "string" and type(data.choice) == "string") then
			return false
		end
		local ch = Chapters.Chapters[data.id]
		if not ch or ch.origin ~= p.origin then
			return false
		end
		local st = ch.steps[(stateOf(p).active[data.id] or {}).step or 0]
		local endingId = OCS.Choose(p, data.id, data.choice)
		if not endingId then
			return false
		end
		sayDone(player, st)
		grant(player, p, data.id, endingId)
		R.PlayerService.MarkDirty(player)
		push(player, p)
		return true
	end, 0.5)
	R.DataService.Loaded:Connect(function(player)
		local p = R.PlayerService.Profile(player)
		if p then
			setHaven(player, p)
		end
	end)
end

return OCS
