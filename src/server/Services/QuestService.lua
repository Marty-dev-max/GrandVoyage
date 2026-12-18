-- QuestService: the main story chain (Config/Quests). Server-authoritative progress, rewards and NPC dialog.
-- Progress comes from three places:
--   * QS.Event(player, kind, target, amount): called by other services (kills, ship sinks, dungeon clears, chests)
--   * Net.AfterHandle: successful client requests (AllocateStat, EquipItem, CastSkill, Refine, LaunchShip, ...)
--   * QS.Check(player): state goals (Reach, JobLevel, Level, Class), re-checked whenever the profile syncs
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Config.Quests)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local Islands = require(Shared.Config.Islands)
local Charts = require(Shared.Modules.Charts)
local Net = require(Shared.Modules.Net)
local Tutorial = require(Shared.Config.Tutorial)

local QS = {}
local R

-- successful request -> quest event kind
-- (stat points from the Stats window's Apply / Auto upgrade are reported by PlayerService with the amount raised)
local ACTION_EVENTS = {
	AllocateStat = "Stat",
	EquipItem = "Equip",
	CastSkill = "Skill",
	Refine = "Refine",
	ShopBuy = "Buy",
	FactionBuy = "Buy", -- O3 Black Market / Navy Commissary
	RecruitCrew = "Hire",
	LaunchShip = "Launch",
	Dash = "Dash", -- C3 Tutorial step 4
}
local STATE_KINDS = { Reach = true, JobLevel = true, Level = true, Class = true, Talent = true, Arrive = true, Trials = true, Ship = true }

-- 0.1.394: owns any ship (new characters start with none and buy the Dinghy; old saves keep theirs)
local function hasShip(p)
	for slot = 1, 3 do
		if type(p.ships) == "table" and p.ships[slot] then
			return true
		end
	end
	return false
end
QS.HasShip = hasShip

-- C3: a TutorialService call that never breaks the quest flow (nil when it is missing / fails)
local function tut(fn, ...)
	local TS = R and R.TutorialService
	if not TS then
		return nil
	end
	local ok, v = pcall(TS[fn], ...)
	return ok and v or nil
end

local function questOf(p)
	if type(p.quest) ~= "table" then
		p.quest = { step = 1, progress = 0, v = Quests.SaveVersion }
	end
	local q = p.quest
	-- inserted steps: saves already past the insertion point move up one (nobody redoes a step)
	if (q.v or 1) < 2 then
		if q.step >= 12 then -- v2: Bay Serpent at 12
			q.step += 1
		end
		q.v = 2
	end
	if q.v < 3 then
		if q.step >= 10 then -- v3: Boar Hunt at 10 (after the Job Master)
			q.step += 1
		end
		q.v = 3
	end
	if q.v < 4 then
		if q.step >= 12 then -- v4 (0.1.394): "A Ship of Your Own" at 12, before "Set Sail!"
			q.step += 1
		end
		q.v = 4
	end
	if q.v < 5 then
		-- v5 (0.1.430): "Set Sail!" (13) and "The Serpent at the Gate" (14) left the chain. A save on either lands on
		-- "Reach Conch Bay" (now 13, progress reset); later steps move down two
		if q.step == 13 or q.step == 14 then
			q.step = 13
			q.progress = 0
		elseif q.step >= 15 then
			q.step -= 2
		end
		q.v = 5
	end
	if q.v < 6 then
		-- v6 (0.1.477, Brief B G1): 5 island boss steps went in. Move by step id (Quests.MainIdsV5), keep progress; a
		-- finished chain stays finished (the step after E05). Boss steps you are already past owe you their Sea Chart
		-- Piece: quest.chartBack, paid once by QS.Check when the bag is ready
		-- (0.1.478: lands in the v6 numbering, Quests.MainIdsV6, so the v7 step below can move it on by id)
		local old, v6 = Quests.MainIdsV5, Quests.MainIdsV6
		local at6 = {}
		for i, id in ipairs(v6) do
			at6[id] = i
		end
		if q.step <= #old then
			q.step = at6[old[q.step]] or q.step
		else
			q.step = #v6 + 1
			q.progress = 0
		end
		local owed = 0
		for _, id in ipairs(Quests.SealedPieces) do
			if at6[id] and at6[id] < q.step then
				owed += 1
			end
		end
		q.chartBack = owed > 0 and owed or nil
		q.v = 6
	end
	if q.v < 7 then
		-- v7 (0.1.478, Brief B G2): the finale E06-E09 after E05. A chain finished in v6 goes on at E06 (the "Story"
		-- achievement stays earned: quest.oldEnd); every other step keeps its id
		local v6 = Quests.MainIdsV6
		if q.step <= #v6 then
			local s = Quests.ById[v6[q.step]]
			q.step = s and s.index or q.step
		else
			q.step = Quests.ById.E06.index
			q.progress = 0
			q.oldEnd = true
		end
		q.v = 7
	end
	return q
end
QS.QuestOf = questOf -- (tools/test.luau: save migration)

-- C3 (0.1.219): a prologue save from before the Tutorial was put in front: move it by step id (a step that is gone,
-- e.g. PM1, lands on the first story step after the training). Those characters already had their ship and map.
local function migratePro(q)
	local pro = q.pro
	if (pro.v or 1) >= Quests.ProVersion then
		return
	end
	local was = pro.v or 1
	pro.v = Quests.ProVersion
	local chain = Quests.Prologue[pro.origin or ""]
	-- v1 saves: the chains before the Tutorial; v2: before the Ship step (0.1.394)
	local old = was < 2 and Quests.ProOld[pro.origin or ""] or Quests.ProOld2[pro.origin or ""]
	if not chain or not old then
		return
	end
	local id = old[pro.i or 1]
	local firstStory
	for i, s in ipairs(chain) do
		if s.id == id then
			pro.i = i
			return
		end
		if not firstStory and not s.tut then
			firstStory = i
		end
	end
	pro.i = firstStory or 1
	q.progress = 0
end

-- R5 (0.1.27): the Origin prologue (quest.pro = { origin, i }) runs before main step 1; returns the chain + index
local function proChain(q)
	local pro = type(q.pro) == "table" and q.pro or nil
	if pro then
		migratePro(q)
	end
	local chain = pro and Quests.Prologue[pro.origin or ""]
	if chain and (pro.i or 1) <= #chain then
		return chain, pro.i or 1
	end
	if pro then
		q.pro = nil -- finished (or an Origin without a prologue)
	end
	return nil
end

local function stepOf(p)
	local q = questOf(p)
	local chain, i = proChain(q)
	if chain then
		return chain[i]
	end
	return Quests.Main[q.step]
end
QS.StepOf = stepOf

-- Arrive goals: the character stands on that island (flat distance from its middle)
local function onIsland(player, islandId)
	local isl = Islands.ById[islandId or ""]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (isl and root) then
		return false
	end
	local d = Vector2.new(root.Position.X - isl.x, root.Position.Z - (isl.z or 0)).Magnitude
	return d <= isl.radius + 30 and root.Position.Y > -5
end

-- 0.1.430 (owner): in-the-moment quests (Config/Quests Q.Events) shown IN PLACE of the current step while they run.
-- Per session only (keyed by the player): a rejoin, the fight won or the beast gone gives the chain back.
local events = setmetatable({}, { __mode = "k" }) -- player -> { s = event step, key }

local function push(player, showDialog)
	local p = R.PlayerService.Profile(player)
	if not p then
		return
	end
	local q = questOf(p)
	local chain, i = proChain(q)
	local s = stepOf(p)
	local ev = events[player]
	if ev then
		Net.Push(player, "Quest", {
			step = q.step, -- (the chain's own step: Charts + the story list keep reading it)
			total = #Quests.Main,
			progress = 0,
			done = false,
			id = ev.s.id,
			event = true,
			dialog = showDialog and ev.s.dialog or nil,
			lines = ev.s.dialog,
			speaker = Quests.SpeakerOf(ev.s),
			tutorial = false,
			pro = chain and { i = i, n = #chain } or nil,
		})
		tut("Sync", player, s)
		return
	end
	local lines = s and Quests.DialogFor(s, p.origin)
	Net.Push(player, "Quest", {
		step = q.step,
		total = #Quests.Main,
		progress = q.progress,
		done = s == nil,
		id = s and s.id,
		dialog = showDialog and lines or nil,
		lines = lines, -- Replay talk (Origin-specific lines)
		speaker = s and Quests.SpeakerOf(s) or nil,
		tutorial = q.step <= Quests.TutorialEnd,
		oldEnd = q.oldEnd, -- (0.1.478: finished before the finale: the Story achievement stays done)
		pro = chain and { i = i, n = #chain } or nil,
		trials = QS.TrialsOpen and QS.TrialsOpen(p) and QS.TrialsView(p) or nil, -- O1 board (Quests -> Story)
	})
	tut("Sync", player, s) -- C3: training props, the mini boss, no-death flag
end
QS.Push = push

local function grant(player, reward)
	if not reward then
		return
	end
	if reward.beli then
		R.PlayerService.AddBeli(player, reward.beli)
	end
	if (reward.exp or 0) > 0 or (reward.job or 0) > 0 then
		R.PlayerService.GiveExp(player, reward.exp or 0, reward.job or 0)
	end
	local got = {}
	for _, it in ipairs(reward.items or {}) do
		R.InventoryService.AddItem(player, it[1], it[2])
		table.insert(got, { id = it[1], qty = it[2] })
	end
	Net.Push(player, "Loot", { beli = reward.beli, items = got })
end

-- 0.1.430: start an in-the-moment quest (Q.Events[key]); its dialog follows after `delay` s (a beast's intro shot)
function QS.StartEvent(player, key, delay)
	local s = Quests.Events[key]
	if not s or not R.PlayerService.Profile(player) then
		return false
	end
	local ev = { s = s, key = key }
	events[player] = ev
	push(player, false)
	task.delay(Quests.EventMaxTime or 600, function() -- a beast removed some other way never says it ended
		if events[player] == ev then
			QS.EndEvent(player, key, false)
		end
	end)
	task.delay(delay or 0, function()
		if player.Parent and events[player] == ev then
			Net.Push(player, "QuestDialog", { speaker = Quests.SpeakerOf(s), lines = s.dialog })
		end
	end)
	return true
end

-- won = true: reward + QUEST COMPLETE; false: a short line, nothing paid. Either way the chain step comes back.
function QS.EndEvent(player, key, won)
	local ev = events[player]
	if not ev or ev.key ~= key then
		return false
	end
	events[player] = nil
	if not player.Parent then
		return false
	end
	if won then
		grant(player, ev.s.reward)
		R.PlayerService.MarkDirty(player)
		Net.Push(player, "QuestComplete", { title = ev.s.title, reward = ev.s.reward })
		push(player, false)
		if ev.s.won then
			task.delay(2.5, function()
				if player.Parent and not events[player] then
					Net.Push(player, "QuestDialog", { speaker = Quests.SpeakerOf(ev.s), lines = ev.s.won })
				end
			end)
		end
	else
		push(player, false)
		if ev.s.lost then
			R.PlayerService.Notify(player, ev.s.lost, "info")
		end
	end
	return true
end

function QS.EventOf(player)
	local ev = events[player]
	return ev and ev.key or nil
end

-- ===== 0.1.430 (owner): the Echo Conch (the game's shell phone) once Daybreak's story is done =====
-- Given ONCE per save (p.conchGift) when the chain reaches "Reach Conch Bay" (T13) or is past it, also to saves that
-- were already there. `intro` = Rowan explains the remote shop (the T13 dialog says it for players who just got
-- there, so they do not hear it twice). A save that already owned one just gets the flag.
local CONCH_FROM = Quests.ById.T13
local CONCH_INTRO = {
	"(A shell in your bag rings: it's Rowan!) Found the Echo Conch I slipped into your bag? The little crab inside can ring a shop for you from anywhere. Pick it on your hotbar and open SHOP.",
	"It orders from the General Store and the crab charges a bit for delivery. If the townsfolk ever turn on you and the shops won't serve you, it rings the Black Market instead: they still deliver, by cargo gull, but they charge more.",
}
function QS.GiveConch(player, p, intro)
	if p.conchGift or not CONCH_FROM then
		return false
	end
	local q = questOf(p)
	if proChain(q) or (q.step or 1) < CONCH_FROM.index then
		return false
	end
	p.conchGift = true
	R.PlayerService.MarkDirty(player)
	if R.InventoryService.Count(player, "SeaCompass") <= 0 then
		R.InventoryService.AddItem(player, "SeaCompass", 1) -- (v5 saves moved off the old serpent step never got it)
	end
	if R.InventoryService.Count(player, "EchoConch") > 0 then
		return false
	end
	R.InventoryService.AddItem(player, "EchoConch", 1)
	Net.Push(player, "Loot", { items = { { id = "EchoConch", qty = 1 } } })
	if intro then
		task.delay(3, function()
			if player.Parent then
				Net.Push(player, "QuestDialog", { speaker = Quests.Guide.Daybreak, lines = CONCH_INTRO })
			end
		end)
	end
	return true
end

-- 0.1.477 (v6 migration): the Sea Chart Pieces of boss steps a save had already passed when they went in. Pieces
-- only (no beli / exp); the flag is cleared in the same call, so it pays once.
function QS.PayChartBack(player, p)
	local q = questOf(p)
	local n = tonumber(q.chartBack) or 0
	if n <= 0 then
		q.chartBack = nil
		return false
	end
	q.chartBack = nil
	R.InventoryService.AddItem(player, "SeaChartPiece", n)
	R.PlayerService.MarkDirty(player)
	Net.Push(player, "Loot", { items = { { id = "SeaChartPiece", qty = n } } })
	return true
end

-- ===== G2 (0.1.478, Brief B): the saga finale on Epilogue =====
-- the platform at the north end of the Mist Commodore's square: World/Epilogue bossSquare builds it 26 studs north
-- (local -Z) of the boss spot; Quests.FinalePlatform = that offset (local), turned with the island like every offset
local FINALE_REACH, FINALE_WINDOW = 70, 180
local finaleTalk = setmetatable({}, { __mode = "k" }) -- player -> os.clock() of FinaleTalk
function QS.FinaleSpot()
	local isl = Islands.ById.Epilogue
	local base = isl and isl.localOffsets and isl.localOffsets.boss
	if not base then
		return nil
	end
	local v = base + Quests.FinalePlatform
	local c, s = math.cos(isl.yaw or 0), math.sin(isl.yaw or 0)
	return Vector3.new(isl.x + c * v.X + s * v.Y, 0, (isl.z or 0) - s * v.X + c * v.Y)
end

-- E09 done: the 6 Sea Chart Pieces (the step paid the 6th) become the First Sea Chart, the title, Vane's last line
local function finale(player)
	local Inv = R.InventoryService
	local n = Inv.Count(player, "SeaChartPiece")
	if n > 0 then
		Inv.RemoveItem(player, "SeaChartPiece", math.min(n, 6))
	end
	if Inv.Count(player, Quests.FinaleChart) <= 0 then
		Inv.AddItem(player, Quests.FinaleChart, 1)
		Net.Push(player, "Loot", { items = { { id = Quests.FinaleChart, qty = 1 } } })
	end
	if R.TitleService then
		R.TitleService.Grant(player, Quests.FinaleTitle)
	end
	task.delay(3, function()
		if player.Parent then
			Net.Push(player, "QuestDialog", { speaker = Quests.Guide.Epilogue, lines = { Quests.FinaleLines.last } })
		end
	end)
end
QS.Finale = finale

-- the island's story is done: the Sea Compass points to the next port and its name shows from now on (Charts)
local function chartNext(player, step)
	local id = Charts.RevealedBy(step)
	local isl = id and Islands.ById[id]
	if not isl then
		return
	end
	if R.InventoryService.Count(player, "SeaCompass") <= 0 then
		R.InventoryService.AddItem(player, "SeaCompass", 1)
	end
	task.delay(2.5, function()
		if player.Parent then
			Net.Push(player, "Banner", { title = "🧭 New Course Charted", subtitle = "Your compass points to " .. isl.name })
		end
	end)
end

local function complete(player)
	local p = R.PlayerService.Profile(player)
	local s = stepOf(p)
	if not s then
		return
	end
	local q = questOf(p)
	if s.prologue then
		-- Origin prologue: next prologue step (no Gems: the main chain pays those)
		local keep = q.pro.keep -- (Admin "prologue" tests keep the main step's progress here)
		q.pro.i = (q.pro.i or 1) + 1
		q.progress = 0
		proChain(q)
		if not q.pro and keep then
			q.progress = keep
		elseif not q.pro and s.island == "Daybreak" and q.step == 1 then
			q.step = 2 -- C3: the Castaway trained with Rowan already (T01 = "Talk to Rowan")
		end
		R.PlayerService.MarkDirty(player)
		grant(player, s.reward)
		tut("OnStepDone", player, s) -- C3: kit, end of training, end of no-death
		pcall(R.AffinityService.OnQuestStep, player, s) -- U4 Island Affinity
		Net.Push(player, "QuestComplete", { title = s.title, reward = s.reward })
		push(player, true)
		task.defer(QS.Check, player)
		return
	end
	q.step += 1
	q.progress = 0
	R.PlayerService.MarkDirty(player)
	grant(player, s.reward)
	if Quests.Main[q.step] == CONCH_FROM then
		QS.GiveConch(player, p, false) -- 0.1.430: Daybreak done; the T13 dialog below is the conch's intro
	end
	if s.id == "E09" then
		finale(player) -- G2 (0.1.478): the chart + the title + Vane's last line
	end
	tut("OnStepDone", player, s) -- C3: the Castaway's no-death ends after T05
	pcall(R.AffinityService.OnQuestStep, player, s) -- U4 Island Affinity
	local PearlsCfg = require(Shared.Config.Pearls)
	R.PearlService.Earn(player, PearlsCfg.Sources.QuestStep + (s.index == Quests.TutorialEnd and PearlsCfg.Sources.TutorialDone or 0), "quest")
	Net.Push(player, "QuestComplete", { title = s.title, reward = s.reward })
	chartNext(player, q.step)
	push(player, true)
	-- the next step may already be satisfied (e.g. you were already Job Lv.10)
	task.defer(QS.Check, player)
end

local function matches(goal, kind, target)
	if goal.kind ~= kind then
		return false
	end
	return goal.target == nil or target == nil or goal.target == target
end

function QS.Event(player, kind, target, amount)
	local p = R.PlayerService.Profile(player)
	if not p then
		return
	end
	-- dailies and achievements listen to the same events
	if R.ProgressService then
		R.ProgressService.Event(player, kind, target, amount)
	end
	if R.AffinityService then
		pcall(R.AffinityService.Event, player, kind, target) -- U4: island mini boss / boss first kills
	end
	if kind == "Kill" or kind == "Bounty" then
		QS.TrialEvent(player, kind, target) -- O1 Trials (boss kills with a damage share, WANTED notices)
	end
	local s = stepOf(p)
	if not s or STATE_KINDS[s.goal.kind] or not matches(s.goal, kind, target) then
		return
	end
	local q = questOf(p)
	q.progress += amount or 1
	R.PlayerService.MarkDirty(player)
	if q.progress >= (s.goal.count or 1) then
		complete(player)
	else
		push(player, false)
	end
end

-- ===== O1 Trials of the Wild Current (Config/Quests Q.Trials: the board of main step E05) =====
-- p.trials = { n = { [trialId] | ["<trialId>:<subKind>"] = count }, b = { [trialId] = { [bossId] = true } },
--              done = { [trialId] = os.time() } }
local E05 = Quests.ById.E05
local function trialsOf(p)
	if type(p.trials) ~= "table" then
		p.trials = {}
	end
	local t = p.trials
	t.n = type(t.n) == "table" and t.n or {}
	t.b = type(t.b) == "table" and t.b or {}
	t.done = type(t.done) == "table" and t.done or {}
	return t
end

-- the board is open on E05 and after it (never during an Origin prologue)
local function trialsOpen(p)
	local q = questOf(p)
	if not E05 or proChain(q) then
		return false
	end
	return q.step >= E05.index
end
QS.TrialsOpen = trialsOpen

local function legendsDone(p)
	local n = 0
	local s = type(p.legend) == "table" and p.legend or {}
	for _ in pairs(type(s.done) == "table" and s.done or {}) do
		n += 1
	end
	return n
end

-- n, need of one trial ("Any" = the sub-goal closest to done)
function QS.TrialProgress(p, t)
	local tr = trialsOf(p)
	if t.kind == "Legends" then
		return math.min(legendsDone(p), t.count), t.count
	end
	if t.kind == "Origin" then -- O6 (0.1.298): chapter 3 of your Origin (Config/OriginChapters)
		return require(Shared.Config.OriginChapters).FinalDone(p) and 1 or 0, 1
	end
	if t.kind == "Any" then
		local best, bn, bneed = -1, 0, 1
		for _, a in ipairs(t.any or {}) do
			local n = tr.n[t.id .. ":" .. a.kind] or 0
			if n / a.count > best then
				best, bn, bneed = n / a.count, n, a.count
			end
		end
		return math.min(bn, bneed), bneed
	end
	if t.kind == "Boss" and t.distinct then
		local n = 0
		for _ in pairs(tr.b[t.id] or {}) do
			n += 1
		end
		return math.min(n, t.count), t.count
	end
	return math.min(tr.n[t.id] or 0, t.count), t.count
end

local function trialsView(p)
	local tr = trialsOf(p)
	local out = {}
	for _, t in ipairs(Quests.Trials) do
		local n, need = QS.TrialProgress(p, t)
		local e = { id = t.id, n = n, need = need, done = tr.done[t.id] ~= nil }
		if t.any then
			e.sub = {}
			for _, a in ipairs(t.any) do
				table.insert(e.sub, { label = a.label, n = math.min(tr.n[t.id .. ":" .. a.kind] or 0, a.count), need = a.count })
			end
		end
		table.insert(out, e)
	end
	return out
end

QS.TrialsView = trialsView

local function trialsDoneCount(p)
	local tr = trialsOf(p)
	local n = 0
	for _, t in ipairs(Quests.Trials) do
		if not t.soon and tr.done[t.id] then
			n += 1
		end
	end
	return n
end

local function payTrial(player, t)
	local rw = t.reward or {}
	if (rw.exp or 0) > 0 then
		R.PlayerService.GiveExp(player, rw.exp, math.floor(rw.exp * Quests.TrialJobShare))
	end
	if rw.beli then
		R.PlayerService.AddBeli(player, rw.beli)
	end
	local got = {}
	for _, it in ipairs(rw.items or {}) do
		R.InventoryService.AddItem(player, it[1], it[2])
		table.insert(got, { id = it[1], qty = it[2] })
	end
	Net.Push(player, "Loot", { beli = rw.beli, items = got })
	Net.Push(player, "Banner", { title = t.icon .. " Trial Passed: " .. t.name, subtitle = "+" .. tostring(rw.exp or 0) .. " EXP  -  Trials of the Wild Current" })
end

-- pays every finished trial (once each); returns true when one was paid
local function checkTrials(player, p)
	if not trialsOpen(p) then
		return false
	end
	local tr = trialsOf(p)
	local paid = false
	for _, t in ipairs(Quests.Trials) do
		if not t.soon and not tr.done[t.id] then
			local n, need = QS.TrialProgress(p, t)
			if n >= need then
				tr.done[t.id] = os.time()
				paid = true
				payTrial(player, t)
			end
		end
	end
	if paid then
		R.PlayerService.MarkDirty(player)
	end
	return paid
end

-- kind = "Kill" (target = monster id) | "Bounty" | "SeaEvent" | "Hunt" (info.level = the hunted monster's level)
function QS.TrialEvent(player, kind, target, info)
	local p = R.PlayerService.Profile(player)
	if not p or not trialsOpen(p) then
		return
	end
	if kind == "Hunt" then
		if not (type(info) == "table" and (info.level or 0) >= Quests.HardHuntLevel) then
			return
		end
		kind = "HardHunt"
	end
	local tr = trialsOf(p)
	local hit = false
	for _, t in ipairs(Quests.Trials) do
		if not t.soon and not tr.done[t.id] then
			if t.kind == "Boss" and kind == "Kill" and table.find(t.targets, target) then
				if t.distinct then
					tr.b[t.id] = tr.b[t.id] or {}
					tr.b[t.id][target] = true
				else
					tr.n[t.id] = (tr.n[t.id] or 0) + 1
				end
				hit = true
			elseif t.kind == kind then
				tr.n[t.id] = (tr.n[t.id] or 0) + 1
				hit = true
			elseif t.kind == "Any" then
				for _, a in ipairs(t.any or {}) do
					if a.kind == kind then
						local k = t.id .. ":" .. a.kind
						tr.n[k] = (tr.n[k] or 0) + 1
						hit = true
					end
				end
			end
		end
	end
	if hit then
		R.PlayerService.MarkDirty(player)
		checkTrials(player, p)
		push(player, false)
		task.defer(QS.Check, player)
	end
end

-- C3: the Daybreak steps the Origin training already taught pass by themselves; a character still without its
-- Sea Chart gets it from Rowan on the main chain at the latest (0.1.394: the chart only; the ship is bought)
local function tutorialCheck(player, p, s)
	local q = questOf(p)
	if p.kitPending and not proChain(q) and q.step >= 2 then
		if tut("GiveKit", player, true) then
			Net.Push(player, "QuestDialog", { speaker = Quests.Guide.Daybreak, lines = { "Here, take my old sea chart. Pick it on your hotbar to look at it." } })
		end
	end
	if s and not s.prologue and Tutorial.AutoPass[s.id] and type(p.tut) == "table" and p.tut.done then
		complete(player)
		return true
	end
	return false
end

function QS.Check(player)
	local p = R.PlayerService.Profile(player)
	local s = p and stepOf(p)
	if p and not p.conchGift then
		QS.GiveConch(player, p, true) -- 0.1.430: saves already past Daybreak get the Echo Conch (once) + Rowan's intro
	end
	if p then
		QS.PayChartBack(player, p)
	end
	if p and tutorialCheck(player, p, s) then
		return
	end
	if p and checkTrials(player, p) then -- O1: Legends finished elsewhere pay their trial here
		push(player, false)
	end
	if s and s.goal.kind == "Trials" then
		local doneN = trialsDoneCount(p)
		if doneN >= (s.goal.count or 0) and p.baseLevel >= (s.goal.level or 0) then
			complete(player)
			return
		end
		local q = questOf(p)
		if q.progress ~= doneN then
			q.progress = doneN
			push(player, false)
		end
		return
	end
	if s and s.goal.kind == "Stat" and p.stats then
		-- already trained enough (by hand earlier, or by Auto upgrade): done; saves that got stuck here before v0.22.3
		local raised = 0
		for _, v in pairs(p.stats) do
			raised += math.max(0, v) -- remake attributes start at 0
		end
		if raised >= (s.goal.count or 1) then
			complete(player)
		end
		return
	end
	if not s or not STATE_KINDS[s.goal.kind] then
		return
	end
	local g = s.goal
	local done = (g.kind == "Reach" and p.unlocked[g.target])
		or (g.kind == "Arrive" and onIsland(player, g.target))
		or (g.kind == "JobLevel" and (p.jobLevel >= g.count or (p.classSwitches or 0) > 0))
		or (g.kind == "Level" and p.baseLevel >= g.count)
		or (g.kind == "Class" and (p.classSwitches or 0) > 0)
		or (g.kind == "Talent" and #(p.talents or {}) >= (g.count or 1))
		or (g.kind == "Ship" and hasShip(p))
	if done then
		if g.kind == "Ship" then
			tut("GiveBottle", player) -- (an old save that owned its ship before the step existed gets the bottle here)
		end
		complete(player)
	else
		local q = questOf(p)
		local cur = (g.kind == "JobLevel" and p.jobLevel) or (g.kind == "Level" and p.baseLevel) or (g.kind == "Talent" and #(p.talents or {})) or 0
		if q.progress ~= cur then
			q.progress = cur
			push(player, false)
		end
	end
end

-- NPC "Talk" prompts (WorldBuilder calls this for every NPC). Returns true if a quest dialog was shown.
function QS.OnTalk(player, role, islandId)
	local p = R.PlayerService.Profile(player)
	local s = p and stepOf(p)
	if not s then
		if role == "Guide" then
			Net.Push(player, SN.Text("QuestDialog"), { speaker = Quests.Guide[islandId] or "Guide", lines = { "You've done everything I could ask, Captain. The Grand Current awaits beyond the Crimson Wall!" } })
			return true
		end
		return false
	end
	if s.goal.kind == "Talk" and s.goal.target == role and s.island == islandId then
		QS.Event(player, "Talk", role)
		return true
	end
	if role == "Guide" then
		-- remind the player what to do (or point them to the right island)
		local there = Islands.ById[s.island]
		local lines = s.island == islandId and Quests.DialogFor(s, p.origin) or { "Your next job is on " .. (there and there.name or s.island) .. ". Check the quest tracker on the left!" }
		Net.Push(player, "QuestDialog", { speaker = Quests.Guide[islandId] or "Guide", lines = lines })
		return true
	end
	return false
end

function QS.Init(registry)
	R = registry
end

function QS.Start()
	Net.AfterHandle(function(player, action, _payload, result)
		local kind = ACTION_EVENTS[action]
		if kind and result and result.ok then
			QS.Event(player, kind)
		end
	end)
	Net.Handle("QuestPing", function(player, data)
		-- client-only actions that cannot be cheated in a meaningful way (turning Auto Battle on)
		if data.kind == "Auto" then
			QS.Event(player, "Auto")
		end
		return true
	end, 1)
	-- v0.25.8 (owner: no quest after rejoining): the client asks with QuestState while still on the title menu, where
	-- Net's gate refuses it, so push the quest as soon as a character slot is loaded (also after MENU -> PLAY)
	R.DataService.Loaded:Connect(function(player)
		task.delay(1.5, function()
			if player.Parent and R.PlayerService.Profile(player) then
				push(player, false)
				QS.Check(player)
			end
		end)
	end)
	-- Arrive goals (Origin prologue: reach Daybreak) are checked from the character's position
	task.spawn(function()
		while true do
			task.wait(2)
			for _, player in ipairs(game:GetService("Players"):GetPlayers()) do
				local p = R.PlayerService.Profile(player)
				local s = p and stepOf(p)
				if s and s.goal.kind == "Arrive" then
					QS.Check(player)
				end
			end
		end
	end)
	Net.Handle("QuestState", function(player)
		push(player, false)
		QS.Check(player)
		return true
	end, 1)
	-- G2 (0.1.478): E09 "Climb, Then". The mentor on the platform is client-local (Controllers/FinaleMentor), so its
	-- prompt asks here: FinaleTalk (on E09, standing by the platform) -> the client plays Cutscenes "Finale_<origin>"
	-- -> FinaleDone (within FINALE_WINDOW s of the talk) completes the step (QS.Event Talk Mentor -> complete -> finale)
	Net.Handle("FinaleTalk", function(player)
		local p = R.PlayerService.Profile(player)
		local s = p and stepOf(p)
		if not s or s.id ~= "E09" or events[player] then
			return false, "Not now"
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local spot = QS.FinaleSpot()
		if not root or not spot or Vector2.new(root.Position.X - spot.X, root.Position.Z - spot.Z).Magnitude > FINALE_REACH then
			return false, "Come closer"
		end
		finaleTalk[player] = os.clock()
		return true
	end, 1)
	Net.Handle("FinaleDone", function(player)
		local p = R.PlayerService.Profile(player)
		local s = p and stepOf(p)
		local at = finaleTalk[player]
		if not s or s.id ~= "E09" or not at or os.clock() - at > FINALE_WINDOW then
			return false
		end
		finaleTalk[player] = nil
		QS.Event(player, "Talk", "Mentor")
		return true
	end, 1)
	Net.Handle("QuestSkipTutorial", function(player)
		local p = R.PlayerService.Profile(player)
		local q = p and questOf(p)
		if not q or q.step > Quests.TutorialEnd then
			return false, "The tutorial is already over"
		end
		q.step = Quests.TutorialEnd + 1
		-- 0.1.394: no free ship any more: without one, the skip lands on "A Ship of Your Own" (then Reach Conch Bay)
		local shipStep = Quests.ById.T10S
		if not hasShip(p) and shipStep then
			q.step = shipStep.index
		end
		q.progress = 0
		q.pro = nil -- the Origin prologue goes with it
		QS.GiveConch(player, p, false) -- 0.1.430: landing on T13 = Daybreak done (its dialog is the conch intro)
		tut("Release", player) -- C3: the ship + chart, no-death off, the yard cleared
		if R.InventoryService.Count(player, "SeaCompass") <= 0 then
			R.InventoryService.AddItem(player, "SeaCompass", 1)
		end
		R.PlayerService.MarkDirty(player)
		push(player, true)
		task.defer(QS.Check, player)
		return true, "Tutorial skipped"
	end, 2)
end

return QS
