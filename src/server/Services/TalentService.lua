-- TalentService (remake R3): Talent cards (Config/Talents). Every base level up = one pick (p.talentPicks). While a
-- pick is waiting the server keeps an offer of up to 3 cards (p.talentOffer, saved: leaving does not reroll it) drawn
-- by rarity weight from the talents you qualify for (TOTAL attributes, Field Mastery levels, level) and do not own.
-- No qualifying card = the pick waits until one unlocks (Refresh on stat / mastery / level changes).
-- v2 (0.1.83): Paths, Keystone / Oath caps, Origin filter + leak, top-Path slot (see roll); TS.Reset = Store reset.
-- Requests: TalentState (talents, picks, offer, mastery), TalentPick { id }. Push "Talents" = the same state.
-- Player attribute TalentPicks drives the HUD button.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local TalentsCfg = require(Shared.Config.Talents)
local Formulas = require(Shared.Modules.Formulas)
local Net = require(Shared.Modules.Net)

local TS = {}
local R

function TS.Init(registry)
	R = registry
end

local function ctxOf(player, p)
	local d = R.PlayerService.Derived(player) or Formulas.Compute(p)
	local stats = {}
	for _, k in ipairs(Formulas.StatNames) do
		stats[k] = d[k] or 0
	end
	return {
		stats = stats,
		mastery = R.MasteryService.Levels(p),
		level = p.baseLevel or 1,
		paths = TalentsCfg.PathCounts(p),
		fruit = p.fruit, -- 0.1.223: fruit cards need that fruit (and its Mastery)
		favor = require(game:GetService("ReplicatedStorage").Shared.Config.Fruits).HasFavor(p), -- 0.1.234 Sea's Favor cards
	}
end

local function owned(p, id)
	return table.find(p.talents or {}, id) ~= nil
end

-- take one card out of pool by rarity weight (nil when empty)
local function take(pool)
	local total = 0
	for _, t in ipairs(pool) do
		total += TalentsCfg.Rarity[t.rarity].weight
	end
	local r = math.random() * total
	for i, t in ipairs(pool) do
		r -= TalentsCfg.Rarity[t.rarity].weight
		if r <= 0 or i == #pool then
			return table.remove(pool, i)
		end
	end
	return nil
end

-- draw up to n eligible cards: one leans to your top Path, Keystones / Oaths capped, other Origins' cards only by
-- the OriginLeak chance (never their Oath)
local function roll(player, p, n)
	local ctx = ctxOf(player, p)
	local keys, oaths = 0, 0
	for _, id in ipairs(p.talents or {}) do
		local t = TalentsCfg.ById[id]
		if t then
			keys += TalentsCfg.IsKeystone(t) and 1 or 0
			oaths += TalentsCfg.IsOath(t) and 1 or 0
		end
	end
	local pool, leak = {}, {}
	for _, t in ipairs(TalentsCfg.List) do
		local ok = not owned(p, t.id)
			and TalentsCfg.Meets(t, ctx)
			and not (TalentsCfg.IsKeystone(t) and keys >= TalentsCfg.MaxKeystones)
			and not (TalentsCfg.IsOath(t) and oaths >= TalentsCfg.MaxOaths)
		if ok and t.origin and t.origin ~= p.origin then
			if not TalentsCfg.IsOath(t) then
				table.insert(leak, t)
			end
		elseif ok then
			table.insert(pool, t)
		end
	end
	local out = {}
	-- top Path (most cards held) gets one slot when it still has cards to offer
	local top, best = nil, 0
	for id, c in pairs(ctx.paths) do
		if c > best then
			top, best = id, c
		end
	end
	if top then
		local mine = {}
		for _, t in ipairs(pool) do
			if t.path == top then
				table.insert(mine, t)
			end
		end
		local t = take(mine)
		if t then
			table.insert(out, t.id)
			table.remove(pool, table.find(pool, t))
		end
	end
	while #out < n and #pool > 0 do
		table.insert(out, take(pool).id)
	end
	if #leak > 0 and math.random() < TalentsCfg.OriginLeak then
		local t = take(leak)
		if #out >= n then
			out[#out] = t.id
		else
			table.insert(out, t.id)
		end
	end
	return out
end

function TS.State(p)
	return {
		talents = p.talents or {},
		picks = p.talentPicks or 0,
		offer = p.talentOffer,
		mastery = R.MasteryService.State(p),
	}
end

local function push(player, p)
	player:SetAttribute("TalentPicks", p.talentPicks or 0)
	player:SetAttribute("TalentOffer", p.talentOffer ~= nil)
	Net.Push(player, "Talents", TS.State(p))
end

-- make sure a waiting pick has an offer (none = it waits for a card to unlock), then tell the client
function TS.Refresh(player)
	local p = R.PlayerService.Profile(player)
	if not p then
		return
	end
	p.talents = p.talents or {}
	p.talentPicks = p.talentPicks or 0
	if p.talentOffer then
		-- drop cards that became owned some other way (or were removed from the config)
		local keep = {}
		for _, id in ipairs(p.talentOffer) do
			if TalentsCfg.ById[id] and not owned(p, id) then
				table.insert(keep, id)
			end
		end
		p.talentOffer = #keep > 0 and keep or nil
	end
	if p.talentPicks > 0 and not p.talentOffer then
		local offer = roll(player, p, TalentsCfg.Offer)
		p.talentOffer = #offer > 0 and offer or nil
	elseif p.talentPicks <= 0 then
		p.talentOffer = nil
	end
	R.PlayerService.MarkDirty(player)
	push(player, p)
end

-- PlayerService.GiveExp: `n` base levels gained
function TS.OnLevelUp(player, n)
	local p = R.PlayerService.Profile(player)
	if not p or n <= 0 then
		return
	end
	p.talentPicks = (p.talentPicks or 0) + n
	R.PlayerService.Notify(player, "New Talent card to pick! Menu (Level orb or M), Skills, TALENTS", "level")
	TS.Refresh(player)
end

-- Store "Talent Reset": every card back as a pick (the offer rerolls)
function TS.Reset(player)
	local p = R.PlayerService.Profile(player)
	if not p or #(p.talents or {}) == 0 then
		return false
	end
	p.talentPicks = (p.talentPicks or 0) + #p.talents
	p.talents = {}
	p.talentOffer = nil
	R.PlayerService.Recompute(player)
	TS.Refresh(player)
	return true
end

function TS.Start()
	R.DataService.Loaded:Connect(function(player)
		TS.Refresh(player)
	end)
	Net.Handle("TalentState", function(player)
		local p = R.PlayerService.Profile(player)
		if not p then
			return false
		end
		return { ok = true, data = TS.State(p) }
	end, 0.3)
	Net.Handle("TalentPick", function(player, data)
		local p = R.PlayerService.Profile(player)
		local id = type(data) == "table" and data.id
		if not p or type(id) ~= "string" or not TalentsCfg.ById[id] then
			return false, "Unknown talent"
		end
		if (p.talentPicks or 0) <= 0 or not p.talentOffer or not table.find(p.talentOffer, id) then
			return false, "That card is not on offer"
		end
		if owned(p, id) then
			return false, "You already have it"
		end
		table.insert(p.talents, id)
		p.talentPicks -= 1
		p.talentOffer = nil
		R.PlayerService.Recompute(player)
		TS.Refresh(player)
		local root = R.PlayerService.Root(player)
		if root then
			Net.FX("LevelUp", { pos = root.Position, job = true }, root.Position, 200)
		end
		return { ok = true, msg = "Talent learned: " .. TalentsCfg.ById[id].name, data = TS.State(p) }
	end, 0.4)
end

return TS
