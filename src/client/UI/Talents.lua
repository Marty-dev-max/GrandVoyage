-- Talents UI (remake R3): the Talents window (T) with tabs TALENTS (cards you hold + the waiting pick) and MASTERY
-- (the 5 Field Mastery tracks, their perks and how to train them), STANDING (remake R6 L2: what the Marines, the
-- pirates and the townsfolk think of you, RepService "RepState"), and the pick screen (3 cards, keep 1).
-- Server: TalentService (TalentState / TalentPick, push "Talents"), MasteryService.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local TalentsCfg = require(Shared.Config.Talents)
local MasteryCfg = require(Shared.Config.Mastery)
local Factions = require(Shared.Config.Factions)
local Affinity = require(Shared.Config.Affinity) -- U4 Island Affinity (Standing: island rows)
local Rarity = require(Shared.Modules.Rarity)
local Icons = require(Shared.Config.Icons)
local Net = require(Shared.Modules.Net)
local UI = require(script.Parent.UIKit)
local Audio = require(script.Parent.Parent.Controllers.Audio)

local TL = {}
local T = UI.Theme
local New = UI.New

TL.state = nil -- last TalentState / "Talents" push
local tab = "Talents"
local redraw = {} -- window id -> render fn (re-run on a push while open)

local function clear(frame)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function fetch()
	local res = Net.Request("TalentState")
	if res.ok and res.data then
		TL.state = res.data
	end
	return TL.state
end

local function rarityColor(r)
	return Rarity.Get(r).color
end

-- "RARE - IRONWALL", "LEGENDARY - KEYSTONE", "EPIC - OUTLAW", "RARE - SWORD ART" + its colour
local ART = { Knuckles = "FIST", Shoes = "KICK", Sword = "SWORD", Slingshot = "MUSKET", StormBaton = "BATON", Hammer = "HAMMER", MedKit = "POWDER" }
local function groupOf(t)
	local pth = t.path and TalentsCfg.PathById[t.path]
	if pth then
		return TalentsCfg.IsKeystone(t) and "KEYSTONE - " .. string.upper(pth.name) or string.upper(pth.name), pth.color
	elseif t.origin then
		return (TalentsCfg.IsOath(t) and "OATH - " or "ORIGIN - ") .. string.upper(t.origin), T.Gold
	elseif t.weapon then
		return (ART[t.weapon] or string.upper(t.weapon)) .. " ART", T.Orange
	end
	return "FIELD MASTERY", T.Green
end

-- one talent card: w x h frame with rarity rim, icon, name, rarity, effect, requirement
local function card(parent, t, w, h, order, big)
	local c = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.fromOffset(w, h), LayoutOrder = order or 0, Parent = parent })
	UI.Corner(c, 10)
	UI.RarityStyle(c, t.rarity)
	local col = rarityColor(t.rarity)
	local inner = New("Frame", { BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.08, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), ZIndex = 3, Parent = c })
	UI.Corner(inner, 8)
	local group, gcol = groupOf(t)
	New("Frame", { BackgroundColor3 = gcol, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 5), ZIndex = 4, Parent = inner })
	local isz = big and 72 or 44
	-- T2 icons: each talent its own tal_<Id> once uploaded, else the shared fallback
	UI.Icon(inner, Icons["tal_" .. t.id] and ("tal_" .. t.id) or t.icon, isz, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, big and 16 or 10), ZIndex = 5 })
	local y = (big and 16 or 10) + isz + 6
	UI.Text(inner, string.upper(t.name), big and 18 or 13, col, "Display", { Position = UDim2.fromOffset(6, y), Size = UDim2.new(1, -12, 0, big and 24 or 18), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5 })
	y += big and 26 or 19
	UI.Text(inner, string.upper(t.rarity) .. " - " .. group, big and 11 or 9, gcol:Lerp(T.TextSoft, 0.35), "Display", { Position = UDim2.fromOffset(6, y), Size = UDim2.new(1, -12, 0, 14), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5 })
	y += big and 22 or 17
	UI.Text(inner, t.text, big and 17 or 13, T.Green, "Semi", { Position = UDim2.fromOffset(8, y), Size = UDim2.new(1, -16, 0, big and 48 or 34), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, ZIndex = 5 })
	if big then
		UI.Text(inner, "Needs: " .. TalentsCfg.NeedText(t), 12, T.TextSoft, "Semi", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -66), Size = UDim2.new(1, -16, 0, 32), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, ZIndex = 5 })
	end
	return c, inner
end

-- ===================== PICK (3 cards, keep 1) =====================
function TL.Pick()
	local st = fetch()
	local win = UI.Window("TalentPick", "Pick a Talent", UDim2.fromOffset(900, 470), T.Purple, "skills")
	local body = win.body
	local function render()
		clear(body)
		st = TL.state
		if not st then
			return
		end
		local picks = st.picks or 0
		UI.Text(body, picks > 1 and ("Keep one card. " .. picks .. " picks waiting.") or "Keep one card. It stays with you for good.", 16, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 24), TextXAlignment = Enum.TextXAlignment.Center })
		if picks <= 0 then
			UI.Text(body, "No pick waiting. You get one every level.", 18, T.Text, "Semi", { Position = UDim2.fromOffset(0, 120), Size = UDim2.new(1, 0, 0, 30), TextXAlignment = Enum.TextXAlignment.Center })
			return
		end
		if not st.offer or #st.offer == 0 then
			UI.Text(body, "No card unlocked for you yet. Raise an attribute or a Field Mastery, then come back.", 18, T.Text, "Semi", { Position = UDim2.fromOffset(40, 120), Size = UDim2.new(1, -80, 0, 60), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true })
			return
		end
		local row = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 1, -34), Parent = body })
		UI.List(row, Enum.FillDirection.Horizontal, 18, Enum.HorizontalAlignment.Center)
		for i, id in ipairs(st.offer) do
			local t = TalentsCfg.ById[id]
			if t then
				local _, inner = card(row, t, 260, 360, i, true)
				local btn, holder = UI.Button(inner, "PICK", rarityColor(t.rarity), UDim2.fromOffset(150, 46), function()
					local res = Net.Request("TalentPick", { id = id })
					if res.msg then
						UI.Toast(res.msg, res.ok and "good" or "bad")
					end
					if res.ok then
						Audio.Play("BlkLevelUp")
						TL.state = res.data or TL.state
						if (TL.state.picks or 0) > 0 and TL.state.offer then
							render()
						else
							UI.CloseWindow("TalentPick")
						end
						if redraw.Talents then
							redraw.Talents()
						end
					end
				end)
				UI.GuideTag(btn, "TalentCard") -- QuestGuide: each of the 3 PICK buttons flashes
				holder.AnchorPoint = Vector2.new(0.5, 1)
				holder.Position = UDim2.new(0.5, 0, 1, -14)
				holder.ZIndex = 6
			end
		end
	end
	redraw.TalentPick = render
	render()
end

-- ===================== WINDOW (Talents / Mastery) =====================
local function renderTalents(body, st)
	local top = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), Parent = body })
	local picks = st.picks or 0
	UI.Text(top, picks > 0 and (picks .. " pick" .. (picks > 1 and "s" or "") .. " waiting") or "You get a pick every level", 18, picks > 0 and T.Gold or T.TextSoft, "Display", { Position = UDim2.fromOffset(4, 14), Size = UDim2.new(1, -230, 0, 26), TextXAlignment = Enum.TextXAlignment.Left })
	if picks > 0 then
		local pickBtn, holder = UI.Button(top, "PICK A CARD", T.Purple, UDim2.fromOffset(210, 46), function()
			TL.Pick()
		end)
		UI.GuideTag(pickBtn, "TalentPickBtn") -- QuestGuide
		holder.AnchorPoint = Vector2.new(1, 0)
		holder.Position = UDim2.new(1, -4, 0, 4)
	end
	-- Path bars: cards held per Path, the rank reached (3 / 6 / 9) and its bonus
	local counts = TalentsCfg.PathCounts({ talents = st.talents })
	local bars = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, 0, 0, 58), Parent = body })
	New("UIGridLayout", { CellSize = UDim2.new(0.25, -6, 0, 26), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = bars })
	for i, pth in ipairs(TalentsCfg.Paths) do
		local n = counts[pth.id] or 0
		local rank, v = TalentsCfg.PathRank(pth.id, n)
		local chip = New("Frame", { BackgroundColor3 = T.PanelDeep, LayoutOrder = i, Parent = bars })
		UI.Corner(chip, 6)
		UI.Stroke(chip, n > 0 and pth.color or T.Edge, n > 0 and 2 or 1)
		New("Frame", { BackgroundColor3 = pth.color, BackgroundTransparency = n > 0 and 0.45 or 0.85, BorderSizePixel = 0, Size = UDim2.fromScale(math.min(1, n / 9), 1), Parent = chip })
		local bonus = rank > 0 and ("  " .. pth.label .. " +" .. (pth.flat and tostring(v) or (math.floor(v * 100 + 0.5) .. "%"))) or ""
		UI.Text(chip, string.upper(pth.name) .. " " .. n .. "/9" .. bonus, 12, n > 0 and T.Text or T.TextSoft, "Display", { Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -12, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3 })
	end
	local sc = UI.Scroll(body, UDim2.new(1, 0, 1, -124))
	sc.Position = UDim2.fromOffset(0, 124)
	New("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10), Parent = sc })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(196, 176), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sc })
	local list = st.talents or {}
	if #list == 0 then
		UI.Text(sc, "No talents yet.", 16, T.TextSoft, "Semi", { Size = UDim2.fromOffset(300, 30) })
	end
	for i, id in ipairs(list) do
		local t = TalentsCfg.ById[id]
		if t then
			card(sc, t, 196, 176, i, false)
		end
	end
end

local function renderMastery(body, st)
	local sc = UI.Scroll(body, UDim2.new(1, 0, 1, 0))
	UI.List(sc, nil, 10)
	New("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10), Parent = sc })
	local m = st.mastery or {}
	for i, id in ipairs(MasteryCfg.Order) do
		local f = MasteryCfg.Fields[id]
		local e = m[id] or { lv = 1, xp = 0, next = MasteryCfg.ToNext(1) }
		local row = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, 0, 0, 132), LayoutOrder = i, Parent = sc })
		UI.Corner(row, 10)
		UI.Stroke(row, f.color:Lerp(T.Edge, 0.4), 2)
		UI.Icon(row, f.icon, 64, { Position = UDim2.fromOffset(12, 14) })
		UI.Text(row, string.upper(f.name), 18, f.color, "Display", { Position = UDim2.fromOffset(90, 10), Size = UDim2.fromOffset(260, 24), TextXAlignment = Enum.TextXAlignment.Left })
		local maxed = e.lv >= MasteryCfg.Max
		UI.Text(row, "Lv." .. e.lv .. " / " .. MasteryCfg.Max, 16, T.Text, "Number", { Position = UDim2.fromOffset(90, 36), Size = UDim2.fromOffset(160, 20), TextXAlignment = Enum.TextXAlignment.Left })
		local bar = UI.Bar(row, f.color, UDim2.fromOffset(240, 16), nil, 0)
		bar.back.Position = UDim2.fromOffset(90, 60)
		local ratio = maxed and 1 or math.clamp((e.xp or 0) / math.max(1, e.next or 1), 0, 1)
		pcall(function()
			bar:Set(ratio, maxed and "MAX" or ((e.xp or 0) .. " / " .. (e.next or 0)))
		end)
		UI.Text(row, f.how, 12, T.TextSoft, "Semi", { Position = UDim2.fromOffset(90, 82), Size = UDim2.fromOffset(260, 40), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true })
		-- perks: three chips, lit once reached
		local perks = New("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 360, 0, 10), Size = UDim2.new(1, -370, 1, -20), Parent = row })
		UI.List(perks, Enum.FillDirection.Horizontal, 8)
		for j, perk in ipairs(f.perks) do
			local on = e.lv >= perk.lv and not perk.soon
			local chip = New("Frame", { BackgroundColor3 = on and f.color:Lerp(T.PanelDeep, 0.55) or T.PanelDeep:Lerp(Color3.new(0, 0, 0), 0.3), Size = UDim2.new(1 / #f.perks, -6, 1, 0), LayoutOrder = j, Parent = perks })
			UI.Corner(chip, 8)
			UI.Stroke(chip, on and f.color or T.Edge, 2)
			-- Mastery v2: perks of later plan phases say SOON (docs/Plan-Mastery-v2.md)
			UI.Text(chip, "LV " .. perk.lv .. (perk.soon and "  SOON" or ""), 12, on and T.Gold or (perk.soon and T.Orange or T.TextSoft), "Display", { Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 0, 16), TextXAlignment = Enum.TextXAlignment.Left })
			UI.Text(chip, perk.name, 14, on and T.Text or T.TextSoft, "Display", { Position = UDim2.fromOffset(6, 26), Size = UDim2.new(1, -12, 0, 20), TextXAlignment = Enum.TextXAlignment.Left })
			UI.Text(chip, perk.text, 12, on and T.Green or T.TextSoft, "Semi", { Position = UDim2.fromOffset(6, 50), Size = UDim2.new(1, -12, 1, -56), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true })
		end
	end
end

-- U4 Island Affinity (AffinityService "AffinityState"): one row per island you found, under the factions
local function renderIslands(sc)
	local res = Net.Request("AffinityState")
	local st = res.ok and res.data
	if not st or not sc.Parent then
		return
	end
	UI.Section(sc, "🏝️", "Islands", T.Green).LayoutOrder = 20
	UI.Text(sc, "Each island remembers you on its own. " .. (st.needs or ""), 14, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 40), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, LayoutOrder = 21 })
	for i, e in ipairs(st.list or {}) do
		local tier = Affinity.TierById[e.tier] or Affinity.TierById[0]
		local row = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, 0, 0, 132), LayoutOrder = 21 + i, Parent = sc })
		UI.Corner(row, 10)
		UI.Stroke(row, tier.color:Lerp(T.Edge, 0.5), 2)
		UI.Icon(row, e.id == st.home and "⚓" or "🏝️", 52, { Position = UDim2.fromOffset(14, 16) })
		UI.Text(row, string.upper(e.name), 18, T.Text, "Display", { Position = UDim2.fromOffset(84, 10), Size = UDim2.new(1, -310, 0, 24), TextXAlignment = Enum.TextXAlignment.Left })
		UI.Text(row, string.upper(tier.id), 18, tier.color, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 10), Size = UDim2.fromOffset(200, 24), TextXAlignment = Enum.TextXAlignment.Right })
		-- bar 0..100, ticks at each tier
		local back = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, Position = UDim2.fromOffset(84, 40), Size = UDim2.new(1, -100, 0, 16), Parent = row })
		UI.Stroke(back, T.Edge, 1)
		New("Frame", { BackgroundColor3 = tier.color, BorderSizePixel = 0, Size = UDim2.fromScale(math.clamp(e.score / Affinity.Max, 0, 1), 1), Parent = back })
		for _, t in ipairs(Affinity.Tiers) do
			if t.at > 0 and t.at < Affinity.Max then
				New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.5, BorderSizePixel = 0, Position = UDim2.new(t.at / Affinity.Max, -1, 0, 0), Size = UDim2.new(0, 2, 1, 0), Parent = back })
			end
		end
		UI.Text(back, e.score .. " / " .. Affinity.Max, 12, T.Text, "Number", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3 })
		-- what you did there: lit = done
		local marks = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(84, 62), Size = UDim2.new(1, -100, 0, 22), Parent = row })
		UI.List(marks, Enum.FillDirection.Horizontal, 6)
		for j, m in ipairs({ { e.story, "STORY" }, { e.legend, "LEGEND" }, { e.mini, "MINI BOSS" }, { e.boss, "BOSS" } }) do
			local chip = New("Frame", { BackgroundColor3 = m[1] and T.Green:Lerp(T.PanelDeep, 0.45) or T.PanelDeep:Lerp(Color3.new(0, 0, 0), 0.3), Size = UDim2.fromOffset(110, 22), LayoutOrder = j, Parent = marks })
			UI.Corner(chip, 6)
			UI.Stroke(chip, m[1] and T.Green or T.Edge, 1)
			UI.Text(chip, m[2], 11, m[1] and T.Text or T.TextSoft, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
		end
		local effect = Affinity.Effects[e.tier] or ""
		if e.secret and #e.secret > 0 then
			effect ..= " Secret stock: " .. #e.secret .. " pieces."
		end
		UI.Text(row, effect, 13, e.tier >= 1 and T.Green or (e.tier < 0 and T.Orange or T.TextSoft), "Semi", { Position = UDim2.fromOffset(84, 90), Size = UDim2.new(1, -310, 0, 36), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true })
		-- Trusted: pick this island as your home port (where you wake up after a knock-out)
		if e.tier >= 2 then
			local isHome = e.id == st.home
			local _, holder = UI.Button(row, isHome and "HOME PORT" or "SET HOME PORT", isHome and T.Gold or T.Green, UDim2.fromOffset(200, 34), function()
				local r = Net.Request("AffinityHome", { island = isHome and "" or e.id })
				if r.msg then
					UI.Toast(r.msg, r.ok and "good" or "bad")
				end
				if redraw.Talents then
					redraw.Talents()
				end
			end)
			holder.AnchorPoint = Vector2.new(1, 1)
			holder.Position = UDim2.new(1, -16, 1, -12)
		end
	end
	if (st.hidden or 0) > 0 then
		UI.Text(sc, st.hidden .. " more islands you have not found yet.", 13, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 200 })
	end
end

local function renderStanding(body)
	local res = Net.Request("RepState")
	local st = res.ok and res.data
	if not st or not body.Parent then
		return
	end
	local sc = UI.Scroll(body, UDim2.new(1, 0, 1, 0))
	UI.List(sc, nil, 10)
	New("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10), Parent = sc })
	UI.Text(sc, "They remember what you do: who you fight, who you spare, who you rob.", 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 0 })
	for i, e in ipairs(st.list or {}) do
		local info = Factions.Info[e.id]
		local tier = Factions.TierById[e.tier] or Factions.TierById[0]
		local row = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, 0, 0, 118), LayoutOrder = i, Parent = sc })
		UI.Corner(row, 10)
		UI.Stroke(row, info.color:Lerp(T.Edge, 0.4), 2)
		UI.Icon(row, info.icon, 60, { Position = UDim2.fromOffset(14, 16) })
		UI.Text(row, string.upper(info.name), 18, info.color, "Display", { Position = UDim2.fromOffset(90, 12), Size = UDim2.fromOffset(360, 24), TextXAlignment = Enum.TextXAlignment.Left })
		UI.Text(row, string.upper(tier.id), 18, tier.color, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 12), Size = UDim2.fromOffset(200, 24), TextXAlignment = Enum.TextXAlignment.Right })
		-- bar from -100 (left) to 100 (right), filled from the middle
		local back = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, Position = UDim2.fromOffset(90, 44), Size = UDim2.new(1, -106, 0, 18), Parent = row })
		UI.Stroke(back, T.Edge, 1)
		local k = math.clamp(e.score / Factions.Max, -1, 1)
		New("Frame", { BackgroundColor3 = tier.color, BorderSizePixel = 0, AnchorPoint = Vector2.new(k < 0 and 1 or 0, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(math.abs(k) / 2, 1), Parent = back })
		for _, t in ipairs(Factions.Tiers) do
			if t.at > -1000 then
				local x = 0.5 + (t.at + (t.at < 0 and -1 or 0)) / Factions.Max / 2
				New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.new(x, -1, 0, 0), Size = UDim2.new(0, 2, 1, 0), Parent = back })
			end
		end
		New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.new(0.5, -1, 0, -3), Size = UDim2.new(0, 2, 1, 6), Parent = back })
		UI.Text(back, tostring(e.score), 12, T.Text, "Number", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3 })
		local effect = (e.id == "Town" and Factions.TownEffects or Factions.Effects)[e.tier] or ""
		local why = e.score ~= e.raw and ("  (deeds " .. e.raw .. ", your side / bounty " .. (e.score - e.raw >= 0 and "+" or "") .. (e.score - e.raw) .. ")") or ""
		UI.Text(row, effect .. why, 13, e.tier >= 1 and T.Green or (e.tier <= -1 and T.Orange or T.TextSoft), "Semi", { Position = UDim2.fromOffset(90, 70), Size = UDim2.new(1, -106, 0, 40), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true })
	end
	local d = st.deeds or {}
	UI.Text(sc, "Spared " .. (d.spared or 0) .. "   Robbed " .. (d.robbed or 0) .. ((d.arrested or 0) > 0 and ("   Arrested " .. d.arrested) or "") .. "   Cut down after they gave up " .. (d.ruthless or 0), 14, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 10 })
	UI.Text(sc, "Bad standing fades slowly while you play.", 13, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 11 })
	renderIslands(sc)
end

function TL.Open()
	local st = fetch()
	local Panels = require(script.Parent.Panels) -- (required here: Panels requires this module)
	local win = UI.Window("Talents", "Talents", Panels.PageSize, T.Purple, "skills", { fullscreen = true })
	Panels.PageTabs(win, "Talents")
	local body = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = win.body })
	local function render()
		clear(body)
		st = TL.state
		if not st then
			UI.Text(body, "Loading...", 16, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 30) })
			return
		end
		UI.TabBar(body, { { "Talents", "🃏", "Talents" }, { "Mastery", "🔨", "Mastery" }, { "Standing", "🏴", "Standing" } }, tab, function(t)
			tab = t
			render()
		end)
		local inner = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 1, -52), Parent = body })
		if tab == "Mastery" then
			renderMastery(inner, st)
		elseif tab == "Standing" then
			task.spawn(renderStanding, inner)
		else
			renderTalents(inner, st)
		end
	end
	redraw.Talents = render
	render()
end

Net.OnPush("Talents", function(d)
	TL.state = d
	for id, fn in pairs(redraw) do
		if UI.IsOpen(id) then
			pcall(fn)
		end
	end
end)

return TL
