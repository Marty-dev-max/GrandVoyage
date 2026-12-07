-- AffinityService (U4 Legends, docs/Plan-Legends.md sec 3): how much each island trusts you. Numbers: Config/Affinity.
-- Save: p.affinity[islandId] = 0..100, p.affinityMarks["<island>:<mark>"] = true (story, legend, legend:<id>, mini,
-- boss), p.affinityDay = { day, [island] = deliveries counted today }, p.home = home port island (Trusted only).
-- Fed by QuestService (story steps, kills -> mini boss / MVP boss first kills), LegendService (endings),
-- RepService.OnDeed (spare / ruthless where you stand), InventoryService IslandTrade (deliveries).
-- Read by: shops (ShopBuy price + Trusted secret stock), ShipService (sunk-ship repair on that island), LegendService
-- (Friendly = clearer rumors), PlayerService (respawn at the home port), Talents -> Standing ("AffinityState").
-- Player attributes for the client: OnIsland (island you stand on), IslandTier (-1..2 there), IslandMult (price there).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local A = require(Shared.Config.Affinity)
local Islands = require(Shared.Config.Islands)
local Quests = require(Shared.Config.Quests)
local Legends = require(Shared.Config.Legends)
local Factions = require(Shared.Config.Factions)

local AS = {}
local R

-- monster id -> island, for "first kill" marks
local MINI, BOSS = {}, {}
for _, isl in ipairs(Islands.List) do
	for _, m in ipairs(isl.minis or {}) do
		MINI[m.monster] = MINI[m.monster] or isl.id
	end
	if isl.boss and isl.boss.id then
		BOSS[isl.boss.id] = BOSS[isl.boss.id] or isl.id
	end
end
AS.MINI, AS.BOSS = MINI, BOSS

function AS.Init(registry)
	R = registry
end

local function data(p)
	if type(p.affinity) ~= "table" then
		p.affinity = {}
	end
	if type(p.affinityMarks) ~= "table" then
		p.affinityMarks = {}
	end
	return p.affinity, p.affinityMarks
end

-- the island under a world position (flat distance from its middle), or nil at sea
function AS.IslandAt(pos)
	if typeof(pos) ~= "Vector3" then
		return nil
	end
	local best, bd
	for _, isl in ipairs(Islands.List) do
		local d = Vector2.new(pos.X - isl.x, pos.Z - (isl.z or 0)).Magnitude
		if d <= (isl.radius or 150) + 40 and (not bd or d < bd) then
			best, bd = isl.id, d
		end
	end
	return best
end

function AS.Score(p, islandId)
	local aff = data(p)
	return math.clamp(tonumber(aff[islandId or ""]) or 0, 0, A.Max)
end

function AS.Marked(p, islandId, mark)
	local _, marks = data(p)
	return marks[islandId .. ":" .. mark] == true
end

local function townHostile(p)
	if not (R and R.RepService) then
		return false
	end
	return Factions.TierOf(R.RepService.Score(p, "Town")).tier <= -1
end

-- -1 Hostile (Townsfolk), 0 Neutral, 1 Friendly, 2 Trusted
function AS.Tier(p, islandId)
	if not p or not islandId then
		return 0
	end
	if townHostile(p) then
		return -1
	end
	return A.TierOf(AS.Score(p, islandId)).tier
end

-- role = the NPC selling ("Shop" default, "Shipwright" for repairs): one you saved in an island event (U5) adds its cut
local function memory(p, islandId, role)
	local ok, m = pcall(function()
		return R.IslandEventService and R.IslandEventService.MemoryMult(p, islandId, role) or 1
	end)
	return ok and m or 1
end

function AS.PriceMult(player, islandId, role)
	local p = R.PlayerService.Profile(player)
	if not p then
		return 1
	end
	return (A.PriceMult[AS.Tier(p, islandId)] or 1) * memory(p, islandId, role)
end

-- the island you respawn on after a knock-out, if you picked a home port and it still trusts you
function AS.HomeIsland(p)
	local h = p and p.home
	if type(h) == "string" and Islands.ById[h] and AS.Tier(p, h) >= 2 then
		return h
	end
	return nil
end

local function both(p, islandId)
	return AS.Marked(p, islandId, "story") and AS.Marked(p, islandId, "legend")
end

-- attributes for the island you stand on (shop price tags, secret stock)
local function refreshHere(player, p, islandId)
	player:SetAttribute("OnIsland", islandId)
	local t = islandId and AS.Tier(p, islandId) or 0
	player:SetAttribute("IslandTier", islandId and t or nil)
	player:SetAttribute("IslandMult", islandId and (A.PriceMult[t] or 1) * memory(p, islandId, "Shop") or nil)
end

-- change the score (n may be negative); `say` = toast the gain
function AS.Add(player, islandId, n, reason, quiet)
	local p = R.PlayerService.Profile(player)
	local isl = Islands.ById[islandId or ""]
	if not p or not isl or not n or n == 0 then
		return
	end
	local aff = data(p)
	local old = AS.Score(p, islandId)
	local cap = both(p, islandId) and A.Max or A.TrustedCap
	local new = math.clamp(old + n, 0, cap)
	aff[islandId] = new
	R.PlayerService.MarkDirty(player)
	if new == old then
		return
	end
	local t0, t1 = A.TierOf(old).tier, A.TierOf(new).tier
	if not quiet then
		if t1 > t0 then
			local t = A.TierById[t1]
			Net.Push(player, "Banner", { title = "🏝️ " .. isl.name .. ": " .. string.upper(t.id), subtitle = A.Effects[t1] })
		elseif t1 < t0 then
			R.PlayerService.Notify(player, isl.name .. " trusts you less: now " .. A.TierById[t1].id, "bad")
		elseif reason then
			Net.Push(player, "Toast", { text = "🏝️ " .. isl.name .. " " .. (n > 0 and "+" or "") .. (new - old) .. " (" .. reason .. ")", kind = n > 0 and "good" or "bad" })
		end
	end
	if player:GetAttribute("OnIsland") == islandId then
		refreshHere(player, p, islandId)
	end
end

-- a once-per-island deed: marks it and pays its points the first time only. Returns true the first time.
function AS.Mark(player, islandId, mark, n, reason, quiet)
	local p = R.PlayerService.Profile(player)
	if not p or not Islands.ById[islandId or ""] then
		return false
	end
	local _, marks = data(p)
	local key = islandId .. ":" .. mark
	if marks[key] then
		return false
	end
	marks[key] = true
	R.PlayerService.MarkDirty(player)
	AS.Add(player, islandId, n or 0, reason, quiet)
	if (mark == "story" or mark == "legend") and both(p, islandId) and AS.Score(p, islandId) < A.Max then
		AS.Add(player, islandId, A.Max - AS.Score(p, islandId), reason, quiet) -- the second Trusted mark: straight to 100
	end
	return true
end

-- ===== hooks =====

-- QuestService.Event: kills of the island's mini boss / MVP boss
function AS.Event(player, kind, target)
	if kind ~= "Kill" or type(target) ~= "string" then
		return
	end
	if MINI[target] then
		AS.Mark(player, MINI[target], "mini", A.Gain.MiniFirst, "beat the island's mini boss")
	end
	if BOSS[target] then
		AS.Mark(player, BOSS[target], "boss", A.Gain.BossFirst, "beat the island's boss")
	end
end

local function nextStep(s)
	if s.prologue then
		local chain = Quests.Prologue[s.prologue]
		-- C3: the Castaway's training chain ends on Daybreak and the main chain goes on there
		return chain and chain[(s.index or 0) + 1] or Quests.Main[1]
	end
	return Quests.Main[(s.index or 0) + 1]
end

-- QuestService complete(): one story step done (s = the finished step)
function AS.OnQuestStep(player, s, quiet)
	if not s or not Islands.ById[s.island or ""] then
		return
	end
	AS.Add(player, s.island, A.Gain.QuestStep, nil, quiet) -- (no reason = no toast; a new tier still shows)
	local nx = nextStep(s)
	if not nx or nx.island ~= s.island then
		AS.Mark(player, s.island, "story", A.Gain.StoryDone, "finished the island's story", quiet)
	end
end

-- LegendService: an ending of a Unique Scenario (sea-wide stories count for the island you stand on: nothing)
function AS.OnLegend(player, scenarioId, quiet)
	local sc = Legends.Scenarios[scenarioId or ""]
	if not sc or not Islands.ById[sc.island or ""] then
		return
	end
	if AS.Mark(player, sc.island, "legend:" .. scenarioId, A.Gain.Legend, "a story of the island", quiet) then
		AS.Mark(player, sc.island, "legend", 0, nil, quiet)
	end
end

-- RepService.OnDeed: spared / ruthless where the player stands
function AS.OnDeed(player, kind)
	local g = kind == "spared" and A.Gain.Spare or kind == "ruthless" and A.Gain.Ruthless
	local root = g and R.PlayerService.Root(player)
	local id = root and AS.IslandAt(root.Position)
	if id then
		AS.Add(player, id, g, kind == "spared" and "mercy" or "cut down one who gave up")
	end
end

-- InventoryService IslandTrade: a delivery to the island's Trader (a few count per day)
function AS.OnDeliver(player, islandId)
	local p = R.PlayerService.Profile(player)
	if not p or not Islands.ById[islandId or ""] then
		return
	end
	local day = math.floor(os.time() / 86400)
	if type(p.affinityDay) ~= "table" or p.affinityDay.day ~= day then
		p.affinityDay = { day = day }
	end
	local n = (p.affinityDay[islandId] or 0) + 1
	if n > A.Gain.DeliverPerDay then
		return
	end
	p.affinityDay[islandId] = n
	AS.Add(player, islandId, A.Gain.Deliver, "delivery")
end

-- saves from before U4: credit the story steps and stories already done (once)
function AS.Backfill(player)
	local p = R.PlayerService.Profile(player)
	if not p or p.affinityV == 1 then
		return
	end
	p.affinityV = 1
	local q = type(p.quest) == "table" and p.quest or { step = 1 }
	local chain = p.origin and Quests.Prologue[p.origin]
	if chain then
		local doneTo = type(q.pro) == "table" and ((q.pro.i or 1) - 1) or ((q.step or 1) > 1 and #chain or 0)
		for i = 1, math.min(doneTo, #chain) do
			AS.OnQuestStep(player, chain[i], true)
		end
	end
	for i = 1, math.min((q.step or 1) - 1, #Quests.Main) do
		AS.OnQuestStep(player, Quests.Main[i], true)
	end
	local s = type(p.legend) == "table" and p.legend or {}
	for id in pairs(type(s.done) == "table" and s.done or {}) do
		AS.OnLegend(player, id, true)
	end
	R.PlayerService.MarkDirty(player)
end

-- ===== Standing page =====
function AS.State(p)
	local out = { list = {}, home = AS.HomeIsland(p), hostile = townHostile(p), needs = A.TrustedNeeds }
	for _, isl in ipairs(Islands.List) do
		if p.unlocked and p.unlocked[isl.id] then
			local tier = AS.Tier(p, isl.id)
			table.insert(out.list, {
				id = isl.id, name = isl.name, score = AS.Score(p, isl.id), tier = tier,
				story = AS.Marked(p, isl.id, "story"), legend = AS.Marked(p, isl.id, "legend"),
				mini = AS.Marked(p, isl.id, "mini"), boss = AS.Marked(p, isl.id, "boss"),
				secret = tier >= 2 and A.SecretList(isl.id) or nil,
			})
		end
	end
	out.hidden = #Islands.List - #out.list
	return out
end

function AS.Start()
	R.DataService.Loaded:Connect(function(player)
		pcall(AS.Backfill, player)
	end)
	Net.Handle("AffinityState", function(player)
		local p = R.PlayerService.Profile(player)
		if not p then
			return false
		end
		return { ok = true, data = AS.State(p) }
	end, 0.3)
	-- home port: { island = id } (Trusted there) or { island = "" } to go back to the last island you visited
	Net.Handle("AffinityHome", function(player, req)
		local p = R.PlayerService.Profile(player)
		if not p or type(req) ~= "table" or type(req.island) ~= "string" then
			return false
		end
		if req.island == "" then
			p.home = nil
			R.PlayerService.MarkDirty(player)
			return true, "Home port cleared: you wake up on the last island you visited"
		end
		local isl = Islands.ById[req.island]
		if not isl or AS.Tier(p, req.island) < 2 then
			return false, "Only an island that trusts you can be your home port"
		end
		p.home = req.island
		R.PlayerService.MarkDirty(player)
		return true, isl.name .. " is now your home port"
	end, 1)
	-- which island you stand on (2 s), for the shop's price tags and secret stock on the client
	task.spawn(function()
		while true do
			task.wait(2)
			for _, player in ipairs(Players:GetPlayers()) do
				local p = R.PlayerService.Profile(player)
				local root = p and R.PlayerService.Root(player)
				if root then
					refreshHere(player, p, AS.IslandAt(root.Position))
				end
			end
		end
	end)
end

return AS
