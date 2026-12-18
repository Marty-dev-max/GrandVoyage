-- Panels: every window (bag, stats, skills, job, refine, shop, tavern, shipyard, map, bosses,
-- guild, dungeon, party, market, settings)
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local ClassesCfg = require(Shared.Config.Classes)
local Islands = require(Shared.Config.Islands)
local Dungeons = require(Shared.Config.Dungeons)
local ItemDB = require(Shared.Modules.ItemDB)
local Formulas = require(Shared.Modules.Formulas)
local GearSets = require(Shared.Config.GearSets) -- R4 boss gear sets
local Enchants = require(Shared.Config.Enchants) -- R4 0.1.55 enchant lines
local ShipStats = require(Shared.Modules.ShipStats)
local ShipModel = require(Shared.Modules.ShipModel)
local ShipPresets = require(Shared.Config.ShipPresets)
local ShipHull = require(Shared.Modules.ShipHull)
local Rarity = require(Shared.Modules.Rarity)
local Net = require(Shared.Modules.Net)
local UI = require(script.Parent.UIKit)
local Prices = require(script.Parent.Prices)
local CardArt = require(script.Parent.CardArt)
local ForgeScene = require(script.Parent.ForgeScene)
local TalentsUI = require(script.Parent.Talents) -- remake R3 Talent cards + Field Mastery
local CookUI = require(script.Parent.Cook) -- Mastery v2 M2 cooking at campfires
local TimingBarUI = require(script.Parent.TimingBar) -- Mastery v2 M4 timed ship repairs
local CrewFlagUI = require(script.Parent.CrewFlag) -- 0.1.120-remake O9 crew flag editor
local CrewPanelUI = require(script.Parent.CrewPanel) -- 0.1.144-remake CR1 Sailors window (crew orders)
local PartyColors = require(script.Parent.PartyColors) -- GUI v2 phase C: one colour per party member
local MasteryCfg = require(Shared.Config.Mastery)
local State = require(script.Parent.Parent.State)
local Audio = require(script.Parent.Parent.Controllers.Audio)
local Settings = require(script.Parent.Parent.Controllers.Settings)
local Atmos = require(script.Parent.Parent.Controllers.Atmos)
local CharAnim = require(script.Parent.Parent.Controllers.CharAnim)
local CreatureAnim = require(script.Parent.Parent.Controllers.CreatureAnim)
local Cutscene = require(script.Parent.Parent.Controllers.Cutscene) -- C1 Origin intros (Legends -> Memories, Dev tab)
local CutscenesCfg = require(Shared.Config.Cutscenes)

local Panels = {}
local player = Players.LocalPlayer
local T = UI.Theme
local New = UI.New
local Classes = ClassesCfg.Classes
local COIN = UI.CurrencyIcon
local FruitsCfg = require(ReplicatedStorage.Shared.Config.Fruits)
local Tex = require(ReplicatedStorage.Shared.Config.Textures)
local PearlsCfg = require(ReplicatedStorage.Shared.Config.Pearls)
local PetsCfg = require(ReplicatedStorage.Shared.Config.Pets)
local DailiesCfg = require(ReplicatedStorage.Shared.Config.Dailies)
local AchievementsCfg = require(ReplicatedStorage.Shared.Config.Achievements)
local QuestsCfg = require(ReplicatedStorage.Shared.Config.Quests)
local TitlesCfg = require(ReplicatedStorage.Shared.Config.Titles)
local TitleStyle = require(script.Parent.TitleStyle)
local ChartsView = require(script.Parent.Parent.Controllers.ChartsView)
local AffinityCfg = require(ReplicatedStorage.Shared.Config.Affinity) -- U4 Island Affinity (secret stock)
local FactionShops = require(ReplicatedStorage.Shared.Config.FactionShops) -- O3 Black Market / Commissary / Fence

local function req(action, payload, okSound)
	local res = Net.Request(action, payload)
	if res.msg and not res.throttled then
		UI.Toast(res.msg, res.ok and "good" or "bad")
	end
	if res.ok and okSound then
		Audio.Play(okSound)
	end
	return res
end

local function clear(frame)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function onProfile(win, fn)
	local conn = State.Changed:Connect(function(k)
		if k == "profile" then
			fn()
		end
	end)
	win.frame.Destroying:Connect(function()
		conn:Disconnect()
	end)
end

local kindIcon = { Ammo = "🔸", Weapon = "⚔️", Armor = "🧥", Headgear = "🎩", Accessory = "💍", Consumable = "🍖", Material = "🪵", Card = "🃏" }

local function equippedUid(uid)
	if not State.profile then
		return false
	end
	for _, u in pairs(State.profile.equipment) do
		if u == uid then
			return true
		end
	end
	return false
end

-- 0.1.141: a short hover card for a grid cell: the name, rarity + kind, the main numbers (the details pane has the rest)
local function shortTip(entry, def)
	local tier = ItemDB.Rarity(def)
	local lines = { "<b>" .. ItemDB.DisplayName(entry) .. "</b>", UI.Colored(string.upper(tier.id), tier.color) .. "  " .. (def.typeLabel or def.kind or "") }
	local nums = {}
	for _, k in ipairs({ { "atk", "ATK" }, { "matk", "MATK" }, { "def", "DEF" } }) do
		if def[k[1]] and def[k[1]] > 0 then
			table.insert(nums, k[2] .. " " .. UI.Colored(tostring(def[k[1]]), T.Info))
		end
	end
	for _, k in ipairs(Formulas.StatNames) do
		if def[k] then
			table.insert(nums, Formulas.StatInfo[k].name .. " " .. UI.Colored("+" .. def[k], T.Positive))
		end
	end
	if #nums > 0 then
		table.insert(lines, table.concat(nums, "   "))
	end
	return table.concat(lines, "\n")
end

-- Item cell (0.1.141, owner): icon + badges only, the name in the hover card and the details pane
local function itemTile(parent, entry, onClick, selected)
	local def = ItemDB.ForEntry(entry)
	if not def then
		return
	end
	local tier = ItemDB.Rarity(def)
	local b = UI.ItemSlot(parent, def, {
		size = 84,
		selected = selected,
		equipped = equippedUid(entry.uid),
		qty = entry.qty,
		refine = entry.refine,
		tooltip = function()
			return shortTip(entry, def), tier.color
		end,
		onClick = function()
			onClick(entry, def)
		end,
	})
	if def.kind == "Fruit" then
		UI.FruitFx(b, def.fruit, 4)
	end
	return b
end

-- 0.1.141 details pane (owner): grouped by color and spacing instead of one block of same-size white text.
--   1 core numbers (ATK / DEF in blue, attribute bonuses in green, enchants in violet)
--   2 requirement in pale yellow, red when you do not meet it
--   3 effect / description in soft grey with its numbers highlighted in gold
--   4 meta (card slots, value) small and muted, under a divider
local function itemInfo(parent, entry, def)
	local p = State.profile
	local order = 0
	local function line(text, style, color, props)
		order += 1
		local l = UI.Label(parent, text, style, props)
		l.LayoutOrder = order
		l.Size = UDim2.new(1, -10, 0, 0)
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.TextYAlignment = Enum.TextYAlignment.Top
		if color then
			l.TextColor3 = color
		end
		return l
	end
	local function gap(h)
		order += 1
		New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, h), LayoutOrder = order, Parent = parent })
	end
	-- 1 core numbers
	local core = {}
	local g = ItemDB.Grade(def)
	if g and g.rarity == (def.baseRarity or def.rarity) then
		table.insert(core, "Grade  " .. UI.Colored(g.name .. "  x" .. g.mult, T.Gold))
	end
	for _, k in ipairs({ { "atk", "ATK" }, { "matk", "MATK" }, { "def", "DEF" } }) do
		if def[k[1]] and (k[1] == "def" or def[k[1]] > 0) then
			table.insert(core, k[2] .. "  " .. UI.Colored(tostring(def[k[1]]), T.Info))
		end
	end
	for _, k in ipairs(Formulas.StatNames) do
		if def[k] then
			table.insert(core, Formulas.StatInfo[k].name .. "  " .. UI.Colored("+" .. def[k], T.Positive))
		end
	end
	if def.kind == "Card" then
		table.insert(core, "Socket  " .. UI.Colored(tostring(def.cardSlot), T.Info))
	end
	for _, l in ipairs(entry.ench or {}) do
		table.insert(core, UI.Colored(Enchants.Text(l), Color3.fromRGB(199, 155, 255)))
	end
	-- 0.1.238 F5a-2: Seastone weapons
	if def.seastonePierce then
		table.insert(core, UI.Colored("Seastone: passes every fruit body", Color3.fromRGB(120, 205, 220)))
	elseif entry.seaEdge then
		table.insert(core, UI.Colored("Seastone Edge: passes Logia bodies", Color3.fromRGB(120, 205, 220)))
	end
	for _, c in ipairs(core) do
		line(c, "Body", Color3.new(1, 1, 1), { TextSize = 17 })
	end
	-- 2 requirement
	if def.reqLevel then
		local met = (p and p.baseLevel or 0) >= def.reqLevel
		if #core > 0 then
			gap(2)
		end
		line("Requires Lv " .. def.reqLevel .. (def.typeLabel and ("  |  " .. def.typeLabel) or ""), "Body", met and T.TextReq or T.Red)
	end
	-- 3 effect
	if def.desc then
		gap(4)
		line(UI.Highlight(def.desc, T.Gold), "Body", T.TextBody)
	end
	-- 4 meta
	gap(6)
	order += 1
	UI.Divider(parent, { LayoutOrder = order, Size = UDim2.new(1, -10, 0, 1) })
	if def.slots and def.slots > 0 then
		local cards = {}
		for _, c in ipairs(entry.cards or {}) do
			local cd = ItemDB.Get(c)
			table.insert(cards, cd and cd.name or c)
		end
		line("Card slots " .. #(entry.cards or {}) .. "/" .. def.slots .. (#cards > 0 and (":  " .. table.concat(cards, ", ")) or ""), "Meta")
	end
	line("Value " .. COIN .. " " .. UI.Format(def.price or 0), "Meta")
end

-- ===================== INVENTORY =====================
-- held Cursed Fruit (v0.25.33): EAT / STORE / DROP card at the bottom of the screen
local fruitCard
function Panels.FruitChoice(uid, def)
	if fruitCard then
		fruitCard:Destroy()
	end
	local pg = game:GetService("Players").LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = New("ScreenGui", { Name = "FruitChoice", ResetOnSpawn = true, DisplayOrder = 25, Parent = pg })
	fruitCard = gui
	local card = New("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -150), Size = UDim2.fromOffset(520, 116), BackgroundColor3 = T.Panel, Parent = gui })
	UI.Bevel(card)
	UI.Text(card, def.name, 20, Rarity.Get(def.rarity).color, "Display", { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 26), TextXAlignment = Enum.TextXAlignment.Center })
	local row = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 46), Size = UDim2.new(1, -32, 0, 54), Parent = card })
	UI.List(row, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
	local function done()
		State.heldFruit = nil
		if gui.Parent then
			gui:Destroy()
		end
	end
	UI.Button(row, "🍎 EAT", T.Pink, UDim2.fromOffset(150, 50), function()
		local cur = State.profile.fruit
		-- 0.1.221 Fruits v3: every fruit keeps its own Mastery (FruitService shelf)
		local warn = cur and ("\nYour current fruit power (" .. (FruitsCfg.ById[cur.id] and FruitsCfg.ById[cur.id].name or cur.id) .. ") leaves you. Its Mastery is kept if you ever eat that fruit again.") or ""
		-- 0.1.234 F5a: the first fruit costs the Sea's Favor for good
		if FruitsCfg.HasFavor(State.profile) then
			warn ..= "\nYou lose SEA'S FAVOR forever (faster swimming, longer breath, Favor nodes + cards)."
		end
		gui.Enabled = false
		UI.Confirm("Eat the " .. def.name .. "?" .. warn .. "\nFruit users can never swim again.", function()
			local res = req("EatFruit", { uid = uid })
			if res.ok then
				UI.Banner(SN.Text("Cursed Fruit!"), def.name, Rarity.Get(def.rarity).color, def.rarity)
				done()
			else
				gui.Enabled = true
			end
		end, function()
			gui.Enabled = true
		end, "Eat it", "Not yet")
	end)
	UI.Button(row, "🎒 STORE", T.Blue, UDim2.fromOffset(150, 50), function()
		req("StoreFruit", {})
		done()
	end)
	UI.Button(row, "⬇ DROP", T.Red, UDim2.fromOffset(150, 50), function()
		gui.Enabled = false
		UI.Confirm("Drop the " .. def.name .. " on the ground?\nOther players may pick it up (trade rules apply). It fades in 2 minutes.", function()
			req("DropFruit", { uid = uid })
			done()
		end, function()
			gui.Enabled = true
		end, "Drop it", "Keep it")
	end)
end

-- each class's particles drifting over the Job Master backdrop (pixel icons from Config/Icons)
local CLASS_FX = {
	Brawler = { icons = { "knuckles", "flame" } },
	Swordsman = { icons = { "sword" } },
	DualBlade = { icons = { "dual_swords" } },
	TriBlade = { icons = { "tri_swords" } },
	Sniper = { icons = { "slingshot" } },
	Cook = { icons = { "meat", "flame" } },
	Navigator = { icons = { "pt_cloud", "compass" }, bubble = true },
	Doctor = { icons = { "potion" }, plus = true },
	Shipwright = { icons = { "gear", "hammer" } },
}

-- v0.25.68 (owner): the Bag / Stats character stands in the class's sea like at the Job Master: a gradient in the
-- class color, the shallow water below the horizon, the class particles drifting; the character keeps its own colors
-- (no glow, no tint). Returns the CharacterView refresh and setClass(classId) for later class changes.
local function classStage(panel, stage, opts)
	panel.ClipsDescendants = true
	local bg = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 0, Parent = panel })
	local bgGrad = New("UIGradient", { Rotation = 115, Parent = bg })
	local water = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.6), Size = UDim2.fromScale(1, 0.4), ZIndex = 0, Parent = bg })
	local waterGrad = New("UIGradient", { Rotation = 90, Parent = water })
	New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), ZIndex = 0, Parent = water })
	local cid0 = State.profile and State.profile.class
	local c0 = Classes[cid0 or ""]
	local o = { water = true, plainLight = true, tint = c0 and c0.color, onFrame = function(h)
		-- the horizon in the stage's space -> the panel's space
		local ok = pcall(function()
			local y = stage.AbsolutePosition.Y + stage.AbsoluteSize.Y * h - panel.AbsolutePosition.Y
			local k = math.clamp(y / math.max(1, panel.AbsoluteSize.Y), 0.2, 0.95)
			water.Position = UDim2.fromScale(0, k)
			water.Size = UDim2.fromScale(1, 1 - k)
		end)
		if not ok then
			water.Position = UDim2.fromScale(0, h)
			water.Size = UDim2.fromScale(1, 1 - h)
		end
	end }
	for k, v in pairs(opts or {}) do
		o[k] = v
	end
	local _, refresh = UI.CharacterView(stage, nil, o)
	local fxLayer, shown
	local function setClass(cid)
		local c = Classes[cid or ""]
		if not c or cid == shown then
			return
		end
		shown = cid
		-- a little deeper than the Job Master so the gear tiles and the text stay readable on it
		bgGrad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, c.color:Lerp(Color3.new(1, 1, 1), 0.2)), ColorSequenceKeypoint.new(0.55, c.color:Lerp(Color3.fromRGB(30, 26, 60), 0.2)), ColorSequenceKeypoint.new(1, c.color:Lerp(Color3.fromRGB(30, 26, 60), 0.55)) })
		waterGrad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, c.color:Lerp(Color3.new(1, 1, 1), 0.45)), ColorSequenceKeypoint.new(0.35, c.color:Lerp(Color3.new(1, 1, 1), 0.1)), ColorSequenceKeypoint.new(1, c.color:Lerp(Color3.fromRGB(24, 20, 52), 0.55)) })
		if fxLayer then
			fxLayer:Destroy()
		end
		local fx = CLASS_FX[cid] or {}
		fxLayer = UI.Sparkles(bg, c.color:Lerp(Color3.new(1, 1, 1), 0.5), 16, { float = true, icons = fx.icons, iconFrac = 0.45, iconMin = 14, iconMax = 22, star = 0.5, plus = fx.plus, bubble = fx.bubble, color2 = Color3.new(1, 1, 1), z = 0 })
	end
	setClass(cid0)
	return refresh, setClass
end

function Panels.Inventory(args)
	local win = UI.Window("Inventory", "Inventory", UDim2.fromOffset(1180, 600), T.Ocean, "🎒", { fullscreen = true })
	-- left: your character wearing your gear, with the equipment slots around it (tap a slot to inspect it)
	local charPanel = UI.Card(win.body, UDim2.new(0.36, -10, 1, 0), T.PanelDeep)
	-- GUI v2 phase D (0.1.310, plan rule 4): the item grid takes the whole right side; a picked item opens a small
	-- POPUP card over the grid's right edge (the 3D item on its glow, details, EQUIP / USE / CARDS / SELL) with its own X
	local left = New("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0.36, 0, 0, 0), Size = UDim2.new(0.64, 0, 1, -56), Parent = win.body })
	local right = UI.Card(win.body, UDim2.new(0.3, 0, 1, -4))
	right.Name = "ItemPopup"
	right.AnchorPoint = Vector2.new(1, 0)
	right.Position = UDim2.new(1, -2, 0, 0)
	right.ZIndex = 40
	right.Visible = false
	-- the statue fills the panel (behind the gear slots) so there is plenty of room to drag it round, even on phones
	local stage = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 1, -110), Parent = charPanel })
	local refreshChar, setStageClass = classStage(charPanel, stage, { zoomStart = 1.25 }) -- smaller: the gear tiles covered the head
	-- 0.1.141 (owner: labels everywhere): no "drag to turn" line and no names under the gear slots (the slot's hover
	-- card says what goes there)
	local slotCols = {}
	for k, side in ipairs({ 0, 1 }) do
		local col = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(side, 0), Position = UDim2.new(side, side == 0 and 12 or -12, 0, 12), Size = UDim2.new(0, 84, 1, -24), Parent = charPanel })
		UI.List(col, nil, 12)
		slotCols[k] = col
	end
	local lastWeaponType
	-- title: under the statue; tap to choose one (Config/Titles)
	local titleBtn = New("TextButton", { Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -24, 0, 40), BackgroundColor3 = T.Inset, BackgroundTransparency = 0.1, ZIndex = 5, Parent = charPanel })
	UI.Corner(titleBtn, 10)
	local titleStroke = New("UIStroke", { Color = T.Gold, Thickness = 1.5, Transparency = 0.2, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = titleBtn })
	local titleText = UI.Text(titleBtn, "", 16, T.Text, "Display", { Size = UDim2.new(1, -48, 1, 0), Position = UDim2.fromOffset(12, 0), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6, TextWrapped = false })
	UI.Icon(titleBtn, "scroll", 22, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), ZIndex = 6 }) -- v0.25.99: the pixel font has no ✎
	UI.Tactile(titleBtn)
	UI.Tooltip(titleBtn, function()
		return "Your title: shown above your head and in chat. Tap to change it.", T.Gold
	end)
	local titlePicker
	local titleCat = "Voyage"
	local function openTitles()
		if titlePicker then
			titlePicker:Destroy()
		end
		local p = State.profile
		if not p then
			return
		end
		titlePicker = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 1, -12), ClipsDescendants = true, ZIndex = 30, Parent = charPanel })
		UI.Corner(titlePicker, 14)
		New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.PanelDeep), Rotation = 90, Parent = titlePicker })
		UI.Stroke(titlePicker, T.Gold, 3)
		UI.Text(titlePicker, "TITLES", 22, T.Gold, "Display", { Position = UDim2.fromOffset(14, 8), Size = UDim2.fromOffset(200, 28), ZIndex = 31 })
		local closeB = New("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = T.Red, Text = "X", TextColor3 = Color3.new(1, 1, 1), FontFace = Font.fromEnum(Enum.Font.Arcade), TextSize = 20, ZIndex = 32, Parent = titlePicker })
		UI.Corner(closeB, 8)
		closeB.Activated:Connect(function()
			titlePicker:Destroy()
			titlePicker = nil
		end)
		-- categories scroll sideways when the panel is narrow (they used to spill into the bag)
		local tabs = New("ScrollingFrame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 44), Size = UDim2.new(1, -20, 0, 42), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = 4, BorderSizePixel = 0, ZIndex = 31, Parent = titlePicker })
		local cats = {}
		for _, c in ipairs(TitlesCfg.Categories) do
			table.insert(cats, { c, "", c, T.Gold })
		end
		local tb = UI.TabBar(tabs, cats, titleCat, function(c)
			titleCat = c
			openTitles()
		end, 30)
		tb.AutomaticSize = Enum.AutomaticSize.X
		tb.Size = UDim2.fromOffset(0, 36)
		for _, d in ipairs(tb:GetDescendants()) do
			if d:IsA("GuiObject") then
				d.ZIndex = 32
			end
		end
		local list = UI.Scroll(titlePicker, UDim2.new(1, -16, 1, -100))
		list.Position = UDim2.fromOffset(8, 92)
		list.ZIndex = 31
		UI.List(list, nil, 6)
		local current = p.title == nil and TitlesCfg.Default or p.title
		local function row(name, color, sub, owned, equipped, onPick, order, tierId)
			local r = New("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.new(1, -10, 0, 52), BackgroundColor3 = owned and T.Panel or T.PanelDeep, LayoutOrder = order, ZIndex = 32, Parent = list })
			UI.Corner(r, 10)
			UI.Stroke(r, equipped and T.Gold or T.Edge, equipped and 3.5 or 2)
			local nl = UI.Text(r, name, 18, owned and color or T.TextSoft, "Display", { Position = UDim2.fromOffset(12, 3), Size = UDim2.new(1, -110, 0, 24), ZIndex = 33, TextWrapped = false })
			if tierId then
				-- the preview looks exactly like the nameplate (locked ones are just dimmed)
				TitleStyle.Apply(nl, tierId)
				if not owned then
					nl.TextTransparency = 0.45
				end
			end
			UI.Text(r, sub, 12, T.TextSoft, "Semi", { Position = UDim2.fromOffset(12, 27), Size = UDim2.new(1, -110, 0, 20), ZIndex = 33 })
			UI.Text(r, equipped and "WEARING" or (owned and "WEAR" or "LOCKED"), 14, equipped and T.Green or (owned and T.Gold or T.TextSoft), "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.fromOffset(90, 52), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 33 })
			if owned and not equipped then
				UI.Tactile(r)
				r.Activated:Connect(onPick)
			end
		end
		row("No title", T.Text, "Show only your name", true, current == "", function()
			req("SetTitle", {})
			titlePicker:Destroy()
			titlePicker = nil
		end, 0)
		for k, t in ipairs(TitlesCfg.List) do
			local owned = p.titles and p.titles[t.id] == true
			if t.category == titleCat and (owned or not t.hidden) then
				local tier = Rarity.Get(t.tier)
				row(t.name, tier.color, string.upper(t.tier) .. "  •  " .. (t.soon and not owned and "coming with the next sea" or t.desc), owned, current == t.id, function()
					req("SetTitle", { id = t.id }, "Equip")
					if titlePicker then
						titlePicker:Destroy()
						titlePicker = nil
					end
				end, k, t.tier)
			end
		end
	end
	titleBtn.Activated:Connect(openTitles)
	UI.Pad(right, 12)
	-- the filter tabs scroll sideways on small screens instead of piling on top of each other
	local filterRow = New("ScrollingFrame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = 4, BorderSizePixel = 0, Parent = left })
	local grid = UI.Scroll(left, UDim2.new(1, 0, 1, -44))
	grid.Position = UDim2.fromOffset(0, 44)
	New("UIGridLayout", { CellSize = UDim2.fromOffset(84, 84), CellPadding = UDim2.fromOffset(9, 9), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	New("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), Parent = grid })
	local selectedUid
	local filter = "All"
	local render
	local lastClick = { uid = nil, t = 0 }
	-- uid -> the cells showing it (grid + gear slot), so picking an item moves the gold frame at once (0.1.141)
	local cellsByUid = {}
	local function track(uid, cell)
		if uid and cell then
			cellsByUid[uid] = cellsByUid[uid] or {}
			table.insert(cellsByUid[uid], cell)
		end
	end
	-- nothing picked: the popup closes (and the gold frame leaves the cell)
	local function placeholder()
		clear(right)
		right.Visible = false
		selectedUid = nil
		for _, cells in pairs(cellsByUid) do
			for _, c in ipairs(cells) do
				if c.Parent then
					UI.SlotSelect(c, false)
				end
			end
		end
	end
	placeholder()

	local function detail(entry, def)
		clear(right)
		if not right.Visible then
			right.Visible = true
			UI.Pop(right, 0.25)
		end
		local oldList = right:FindFirstChildOfClass("UIListLayout")
		if oldList then
			oldList:Destroy() -- (the empty-state placeholder stacks with a list; the detail view places things itself)
		end
		selectedUid = entry.uid
		for uid, cells in pairs(cellsByUid) do
			for _, c in ipairs(cells) do
				if c.Parent then
					UI.SlotSelect(c, uid == selectedUid)
				end
			end
		end
		local tier = ItemDB.Rarity(def)
		-- top ~55%: the item big on spinning rarity rays (3D model for weapons and fruits), then the details, then the
		-- actions along the bottom (one = centered, two or more = side by side across the full width)
		-- 0.1.141 (owner): the preview on top, then the name big and white with its rarity in color under it, then
		-- the grouped details (itemInfo), then ONE primary action with the others quieter
		local HEAD = 0.44
		local head = New("Frame", { Size = UDim2.new(1, 0, HEAD, -6), ClipsDescendants = true, BackgroundColor3 = T.Inset, Parent = right })
		UI.Corner(head, 12)
		New("UIStroke", { Color = tier.color, Thickness = 1.5, Transparency = 0.35, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = head })
		New("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1):Lerp(tier.color, 0.25), Color3.new(1, 1, 1)), Parent = head })
		-- v0.25.41 (owner): no sunburst behind the item, it just floats in its glow with the particles
		local glow = New("ImageLabel", { BackgroundTransparency = 1, Image = Tex.glow, ImageColor3 = tier.color:Lerp(Color3.new(1, 1, 1), 0.3), ImageTransparency = 0.35, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.9, 0.9), ZIndex = 3, Parent = head })
		UI.Sparkles(head, Color3.new(1, 1, 1), 8, { float = true, z = 4, star = 0.6, alpha = 0.6 })
		if def.kind == "Fruit" then
			UI.FruitFx(head, def.fruit, 10)
		end
		New("UIAspectRatioConstraint", { Parent = glow })
		local iconId = UI.ItemIconId(def)
		-- 0.1.373 (owner: the inspector): the item's 3D model big, turning; drag it (mouse or finger) to look round it
		local big = (def.kind == "Card" and CardArt.Fitted(head, def).holder)
			or UI.ItemModelView(head, def, 200, { inspect = true, props = { ZIndex = 5 } })
			or (def.kind == "Fruit" and UI.ModelView(head, "Fruits", def.fruit, 200, 0.9, { ZIndex = 5 }))
			or (UI.AccessoryView(head, def.id, 200, { ZIndex = 5 }))
			or (def.weaponType and UI.WeaponView(head, def, 200, 0.7, { ZIndex = 5 }))
			or (def.kind == "Egg" and (UI.VoxelEgg(head, def.id, 200, { ZIndex = 5 })))
			or (UI.VoxelIcon(head, UI.ItemIconName(def), 200, { ZIndex = 5 }))
		if not big and iconId then
			big = New("ImageLabel", { BackgroundTransparency = 1, Image = iconId, ScaleType = Enum.ScaleType.Fit, ZIndex = 5, Parent = head })
		elseif not big then
			big = UI.Text(head, def.icon or kindIcon[def.kind] or "", 64, T.Text, "Display", { TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5 })
		end
		big.AnchorPoint = Vector2.new(0.5, 0.5)
		big.Position = UDim2.fromScale(0.5, 0.5)
		big.Size = UDim2.fromScale(0.8, 0.8)
		if def.kind == "Card" then
			big.Size = UDim2.fromScale(1, 0.92) -- the card fits itself
		else
			New("UIAspectRatioConstraint", { Parent = big })
		end
		UI.Pop(big, 0.5) -- (v0.25.41, owner: no rarity jingle when an item opens in the preview)
		local t0 = os.clock()
		local conn
		conn = RunService.RenderStepped:Connect(function()
			if not head.Parent then
				conn:Disconnect()
				return
			end
			big.Position = UDim2.new(0.5, 0, 0.5, math.sin((os.clock() - t0) * 2.2) * 5)
		end)
		-- header: the name big and white (rainbow for the top tiers), the rarity + kind in the rarity's color
		local nameL = UI.Text(right, ItemDB.DisplayName(entry), 21, T.Text, "Display", { Position = UDim2.new(0, 2, HEAD, 6), Size = UDim2.new(1, -4, 0, 26), TextWrapped = false })
		local tierL = UI.Text(right, string.upper(tier.id) .. "   " .. string.upper(def.typeLabel or def.kind or ""), 16, UI.Shade(tier.color, 0.2), "Display", { Position = UDim2.new(0, 2, HEAD, 34), Size = UDim2.new(1, -4, 0, 20), TextWrapped = false })
		UI.RarityText(nameL, def.rarity)
		UI.RarityText(tierL, def.rarity)
		-- details (scroll if long)
		local info = UI.Scroll(right, UDim2.new(1, 0, 1 - HEAD, -(62 + 66)))
		info.Position = UDim2.new(0, 0, HEAD, 62)
		info.ScrollBarThickness = 4
		UI.List(info, nil, 5)
		itemInfo(info, entry, def)
		-- v0.25.36 (owner): vanity per piece: show or hide THIS worn piece on your character (stats stay)
		if def.slot and def.slot ~= "weapon" and require(ReplicatedStorage.Shared.Modules.Accessory).Has(def.id) then
			local hidden = State.profile.settings and State.profile.settings.hiddenGear or {}
			UI.Toggle(info, "Show on character", not hidden[def.id], function(on)
				State.profile.settings = State.profile.settings or {}
				State.profile.settings.hiddenGear = State.profile.settings.hiddenGear or {}
				State.profile.settings.hiddenGear[def.id] = (not on) or nil
				task.spawn(req, "SetAutoSettings", { gearVisible = { id = def.id, show = on } })
			end, "Hide it without losing its stats")
		end
		-- actions
		local actions = {}
		local function act(label, color, fn)
			table.insert(actions, { label, color, fn })
		end
		if def.slot then
			if equippedUid(entry.uid) then
				act("Unequip", "secondary", function()
					req("UnequipItem", { slot = def.slot }, "Equip")
				end)
			else
				act("Equip", "primary", function()
					req("EquipItem", { uid = entry.uid }, "Equip")
				end)
			end
		end
		if def.kind == "Consumable" and not def.special then
			act("Use", "primary", function()
				if def.shipRepair then
					-- remake M4 Shipwright: a repair is timed (green = x1.5 and the leaks plugged)
					local st = req("RepairStart", { uid = entry.uid })
					if not (st.ok and st.data) then
						return
					end
					local t = TimingBarUI.Run(st.data, { title = "Patching the hull...", color = MasteryCfg.Fields.Shipwright.color })
					req("UseItem", { uid = entry.uid, token = st.data.token, t = t })
					return
				end
				req("UseItem", { uid = entry.uid })
			end)
		end
		if def.kind == "Egg" then
			local function hatch(count)
				local res = req("HatchEgg", { uid = entry.uid, count = count })
				if res.ok and res.data then
					Panels.HatchReveal(res.data.egg, res.data.species)
					if res.data.capped then
						UI.Toast("Hatched " .. #res.data.species .. " (roster or eggs ran out)", "info")
					end
				end
			end
			act("🐣 Hatch", "primary", function()
				hatch(1)
			end)
			local have = 0
			for _, e in ipairs(State.profile.inventory or {}) do
				if e.id == entry.id then
					have += e.qty or 1
				end
			end
			if have > 1 then
				act("🐣 x" .. math.min(10, have), "secondary", function()
					hatch(10)
				end)
			end
		end
		if def.kind == "Fruit" then
			-- v0.25.33 (owner): Use = hold it in your hand; a click then chooses Eat / Store / Drop (Panels.FruitChoice)
			act("Use", "primary", function()
				local res = req("HoldFruit", { uid = entry.uid })
				if res.ok then
					State.heldFruit = { uid = entry.uid, def = def, choose = function()
						Panels.FruitChoice(entry.uid, def)
					end }
					UI.CloseAll()
					UI.Toast("Click (or tap) to Eat, Store or Drop the " .. def.name, "info")
				end
			end)
		end
		if def.kind == "Card" then
			act("Insert", "secondary", function()
				Panels.Refine({ tab = "Cards" })
			end)
		elseif def.slots and def.slots > 0 then
			act("Cards", "secondary", function()
				Panels.Refine({ tab = "Cards", uid = entry.uid })
			end)
		end
		-- 0.1.315 (S2 QA): worn gear cannot be sold (the server refuses it): no Sell until it is unequipped
		local worn = def.slot ~= nil and equippedUid(entry.uid)
		act("Sell", worn and "secondary" or "danger", function()
			if worn then
				UI.Toast("Unequip it first to sell it", "bad")
				return
			end
			-- 0.1.312 (owner, after S2 QA sold a test axe by accident): ask first. The price shown is the server's
			-- (InventoryService ShopSell: half the item's price, capped by sellCap, times the count)
			local qty = entry.qty or 1
			local each = math.floor(math.min((def.price or 0) * 0.5, def.sellCap or math.huge))
			local what = (qty > 1 and (qty .. "x ") or "") .. (def.name or "item")
			UI.Confirm("Sell " .. what .. " for " .. UI.Format(each * qty) .. " Doubloons?\nThis cannot be undone.", function()
				req("ShopSell", { uid = entry.uid, qty = qty }, "Coin")
			end, nil, "Sell", "Cancel")
		end)
		local bar = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 56), Parent = right })
		UI.List(bar, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
		-- the primary action is wider than the others (weights 1.6 : 1)
		local n, weight = #actions, 0
		for _, a in ipairs(actions) do
			weight += a[2] == "primary" and 1.6 or 1
		end
		for _, a in ipairs(actions) do
			local k = (a[2] == "primary" and 1.6 or 1) / weight
			local w = n == 1 and UDim2.new(0.62, 0, 1, -6) or UDim2.new(k, -math.ceil(8 * (n - 1) * k), 1, -6)
			local btn = UI.Button(bar, a[1], a[2], w, a[3])
			if a[1] == "Equip" then
				UI.GuideTag(btn, "Equip:" .. def.id) -- QuestGuide: "Equip the Bandana"
			end
			local cap = btn:FindFirstChildOfClass("UITextSizeConstraint")
			if cap then
				cap.MaxTextSize = a[2] == "primary" and 22 or 18
			end
		end
		-- the popup's own X (top-right corner of the preview)
		-- (0.1.317: 64 px on touch screens, S2 QA: 36 drew ~14 px on a phone)
		local xs = UI.IsMobile and 64 or 36
		local _, xh = UI.Button(right, "X", "danger", UDim2.fromOffset(xs, xs), placeholder)
		xh.Name = "PopupClose"
		xh.AnchorPoint = Vector2.new(1, 0)
		xh.Position = UDim2.new(1, -6, 0, 6)
		xh.ZIndex = 10
	end

	-- an equipment slot around the character: the item's icon, or a faded hint of what goes there
	local function gearSlot(col, label, hintIcon, entry, def, onClick)
		local b = UI.ItemSlot(col, def, {
			size = 84,
			hint = hintIcon,
			selected = entry ~= nil and entry.uid == selectedUid,
			refine = entry and entry.refine,
			onClick = onClick,
			tooltip = function()
				if def then
					return (entry and shortTip(entry, def) or ("<b>" .. def.name .. "</b>")) .. "\n" .. UI.Colored(label, T.TextMeta), (ItemDB.Rarity(def)).color
				end
				return "<b>" .. label .. "</b>\nEmpty: tap to see what fits", T.Line
			end,
		})
		track(entry and entry.uid, b)
		if def and entry and def.slots and def.slots > 0 then
			-- card sockets: filled = gold dot (bottom right)
			local dots = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -5, 1, -7), Size = UDim2.fromOffset(def.slots * 11, 8), ZIndex = 6, Parent = b })
			UI.List(dots, Enum.FillDirection.Horizontal, 3)
			for k = 1, def.slots do
				local d = New("Frame", { Size = UDim2.fromOffset(8, 8), BackgroundColor3 = (entry.cards and entry.cards[k]) and T.Gold or T.PanelTop, BorderSizePixel = 0, ZIndex = 6, Parent = dots })
				UI.Corner(d, 4)
			end
		end
		return b
	end

	-- 0.1.81 (owner, GPO reference): "Item Status Buffs" = what your worn gear, cards and enchants add, summed.
	-- 0.1.141 (owner: the cramped box was unreadable): a small "Total stats" button that opens a panel with the list
	local buffsBtn, buffsHolder = UI.Button(charPanel, "Total stats", "secondary", UDim2.fromOffset(172, 34))
	buffsHolder.AnchorPoint = Vector2.new(0.5, 1)
	buffsHolder.Position = UDim2.new(0.5, 0, 1, -60)
	buffsHolder.ZIndex = 6
	local buffsBox = New("Frame", { Name = "TotalStats", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -100), Size = UDim2.new(1, -40, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = T.Inset, BackgroundTransparency = 0.03, Visible = false, ZIndex = 20, Parent = charPanel })
	UI.Corner(buffsBox, 10)
	New("UIStroke", { Color = T.Line, Thickness = 1, Transparency = 0.3, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = buffsBox })
	New("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), Parent = buffsBox })
	buffsBtn.Activated:Connect(function()
		buffsBox.Visible = not buffsBox.Visible
		UI.SetButtonColor(buffsBtn, buffsBox.Visible and "gold" or "secondary")
	end)
	if args and args.totals then
		buffsBox.Visible = true -- (UI harness snapshot)
	end
	local BUFF_LABEL = { equipDef = "DEF", equipMdef = "MDEF", def = "DEF", mdef = "MDEF", atk = "ATK", matk = "MATK", maxHp = "Max HP", maxSp = "Max SP", cannonDamage = "Cannon dmg", shipHp = "Ship HP",
		parryAdd = "Parry window", parryHeal = "Parry heal", postureDmg = "Stance damage", postureCut = "Posture cut", dashCut = "Dash cooldown cut", aspd = "Attack speed" }
	local BUFF_SECONDS = { parryAdd = true, dodgeAdd = true } -- shown as +0.05s, not as a percent
	-- 0.1.93 (owner): each row in its stat's color (Vitality green, Willpower purple, ... like the Stats window)
	local DEF_C, ATK_C, GUARD_C = Color3.fromRGB(110, 190, 255), Color3.fromRGB(255, 120, 90), Color3.fromRGB(255, 225, 120)
	local BUFF_COLOR = { equipDef = DEF_C, def = DEF_C, defPct = DEF_C, equipMdef = UI.StatColor.WIL, mdef = UI.StatColor.WIL,
		atk = ATK_C, atkPct = ATK_C, matk = UI.StatColor.FRU, maxHp = UI.StatColor.VIT, hpPct = UI.StatColor.VIT, maxSp = UI.StatColor.DEX,
		parryAdd = GUARD_C, parryHeal = GUARD_C, postureCut = GUARD_C, blockCut = GUARD_C, postureDmg = ATK_C,
		dashCut = UI.StatColor.DEX, aspd = UI.StatColor.DEX, dodgeAdd = UI.StatColor.DEX, speedPct = UI.StatColor.DEX, crit = UI.StatColor.LUK }
	local function drawBuffs(p)
		clear(buffsBox)
		UI.List(buffsBox, nil, 4)
		UI.Label(buffsBox, "FROM YOUR GEAR", "Heading", { Size = UDim2.new(1, 0, 0, 20), TextSize = 13, ZIndex = 21 })
		local b = Formulas.EquipBonus(p)
		local rows = {}
		for k, v in pairs(b) do
			if type(v) == "number" and v ~= 0 and k ~= "weaponAtk" and k ~= "weaponMatk" then
				local name = BUFF_LABEL[k] or Enchants.Label[k] or k
				local pct = v ~= math.floor(v)
				local txt = BUFF_SECONDS[k] and (v .. "s") or pct and (math.floor(v * 1000 + 0.5) / 10 .. "%") or tostring(math.floor(v + 0.5))
				table.insert(rows, { name, txt, UI.StatColor[k] or BUFF_COLOR[k] or T.Green })
			end
		end
		table.sort(rows, function(a, c)
			return a[1] < c[1]
		end)
		if #rows == 0 then
			UI.Label(buffsBox, "Wear gear to see what it adds", "Meta", { Size = UDim2.new(1, 0, 0, 18), ZIndex = 21 })
		end
		for k, r in ipairs(rows) do
			local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = k, ZIndex = 21, Parent = buffsBox })
			UI.Text(row, r[1], 16, T.TextBody, "Semi", { Size = UDim2.new(0.68, 0, 1, 0), ZIndex = 21, TextWrapped = false, TextYAlignment = Enum.TextYAlignment.Center })
			UI.Text(row, "+" .. r[2], 15, r[3], "Number", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.32, 0, 1, 0), ZIndex = 21, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center })
		end
	end

	local function drawEquip(p)
		drawBuffs(p)
		local tid = p.title == nil and TitlesCfg.Default or p.title
		local tdef = TitlesCfg.ById[tid or ""]
		if tdef and p.titles and p.titles[tdef.id] then
			local tier = Rarity.Get(tdef.tier)
			titleText.Text = "« " .. tdef.name .. " »"
			TitleStyle.Apply(titleText, tdef.tier)
			titleStroke.Color = tier.color
		else
			titleText.Text = "No title"
			TitleStyle.Apply(titleText, "Common")
			titleText.TextColor3 = T.TextMeta
			titleStroke.Color = T.Line
		end
		for _, col in ipairs(slotCols) do
			clear(col)
			UI.List(col, nil, 14)
		end
		local function slotOf(slot, label, hint, col, filterKind)
			local entry = p.equipment[slot] and Formulas.FindItem(p, p.equipment[slot])
			local def = entry and ItemDB.ForEntry(entry)
			gearSlot(col, label, hint, entry, def, function()
				if entry then
					detail(entry, def)
				else
					filter = filterKind
					render()
				end
			end)
			return def
		end
		slotOf("headgear", "Headgear", "🎩", slotCols[1], "Armor")
		local wdef = slotOf("weapon", "Weapon", "⚔️", slotCols[1], "Weapon")
		local fdef = p.fruit and ItemDB.Get("Fruit_" .. p.fruit.id)
		gearSlot(slotCols[1], "Fruit", "🍎", nil, fdef, function()
			Panels.Open("Skills")
		end)
		slotOf("armor", "Armor", "🛡️", slotCols[2], "Armor")
		slotOf("accessory", "Accessory", "💍", slotCols[2], "Armor")
		local pet
		for _, x in ipairs(p.pets and p.pets.list or p.pets or {}) do
			if type(x) == "table" and x.uid == p.activePet then
				pet = x
			end
		end
		local btn = gearSlot(slotCols[2], "Pets", "🐾", nil, nil, function()
			Panels.Open("Pets")
		end)
		if pet then
			if btn then
				local view = UI.PetView(btn, pet, 80, 0.6, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 5 })
				if view then
					for _, c in ipairs(btn:GetChildren()) do
						if c:IsA("ImageLabel") or c:IsA("TextLabel") then
							c.Visible = false
						end
					end
				end
			end
		end
		-- the statue holds the equipped weapon (bare hands when none)
		local wType = wdef and require(Shared.Modules.WeaponInfo).TypeOf(p) or "Fists" -- 0.1.57: the sword style shows (2 / 3 blades)
		if wType ~= lastWeaponType or not charPanel:GetAttribute("Drawn") then
			lastWeaponType = wType
			charPanel:SetAttribute("Drawn", true)
			refreshChar(wType)
		end
	end

	render = function()
		clear(grid)
		clear(filterRow)
		cellsByUid = {}
		local p = State.profile
		if not p then
			return
		end
		drawEquip(p)
		local bar = UI.TabBar(filterRow, {
			{ "All", "", "All", T.Ocean },
			{ "Weapon", "", "Weapons", T.Red },
			{ "Armor", "", "Gear", T.Blue },
			{ "Consumable", "", "Food", T.Green },
			{ "Material", "", "Mats", T.Orange },
			{ "Card", "", "Cards", T.Purple },
		}, filter, function(f)
			filter = f
			render()
		end, 32)
		bar.AutomaticSize = Enum.AutomaticSize.X
		bar.Size = UDim2.fromOffset(0, 38)
		local list = {}
		for i, e in ipairs(p.inventory) do
			local def = ItemDB.ForEntry(e)
			if def and (filter == "All" or def.kind == filter or (filter == "Armor" and (def.kind == "Headgear" or def.kind == "Accessory"))) then
				table.insert(list, { e = e, def = def, i = i })
			end
		end
		-- 0.1.262 (owner): what you wear / hold comes first, then highest rarity first, like a gacha inventory
		local worn = {}
		for _, uid in pairs(type(p.equipment) == "table" and p.equipment or {}) do
			if type(uid) == "string" then
				worn[uid] = true
			end
		end
		table.sort(list, function(a, b)
			local wa, wb = worn[a.e.uid] == true, worn[b.e.uid] == true
			if wa ~= wb then
				return wa
			end
			local ra, rb = ItemDB.Rarity(a.def).rank, ItemDB.Rarity(b.def).rank
			if ra ~= rb then
				return ra > rb
			end
			return a.i < b.i
		end)
		for order, it in ipairs(list) do
			local tile = itemTile(grid, it.e, function(entry, def)
				-- double-click gear with card slots: straight to the Insert Card page
				local now = os.clock()
				if lastClick.uid == entry.uid and now - lastClick.t < 0.4 and def.slots and def.slots > 0 then
					lastClick.uid = nil
					Panels.Refine({ tab = "Cards", uid = entry.uid })
					return
				end
				lastClick.uid, lastClick.t = entry.uid, now
				detail(entry, def)
			end, it.e.uid == selectedUid)
			if tile then
				tile.LayoutOrder = order
				UI.GuideTag(tile, "Item:" .. tostring(it.e.id)) -- QuestGuide: the Bandana in the Bag
				track(it.e.uid, tile)
			end
		end
		if selectedUid then
			local e = Formulas.FindItem(p, selectedUid)
			-- 0.1.311 (S2 QA): a filter tab that hides the picked item (and its gear slot) closes the popup
			local shown = false
			for _, c in ipairs(cellsByUid[selectedUid] or {}) do
				if c.Parent then
					shown = true
				end
			end
			if e and shown then
				detail(e, ItemDB.ForEntry(e))
			else
				selectedUid = nil
				placeholder()
			end
		end
	end
	render()
	-- open straight on an item (used by the UI harness and by "show me" links)
	if args and args.select and State.profile then
		local e = Formulas.FindItem(State.profile, args.select)
		if e then
			detail(e, ItemDB.ForEntry(e))
		end
	end
	onProfile(win, render)
	onProfile(win, function()
		setStageClass(State.profile and State.profile.class)
	end)
	-- the stall: a labelled button under the detail card (the market stall icon + OPEN STALL)
	local stallBtn, h = UI.Button(win.body, "🏪 Open Stall", "secondary", UDim2.fromOffset(240, 48), function()
		Panels.StallSetup()
	end)
	UI.Tooltip(stallBtn, function()
		return "Open Stall: sell your items to other players", T.Orange
	end)
	h.AnchorPoint = Vector2.new(1, 1) -- (0.1.310: under the grid, bottom-right; the item popup covers it while open)
	h.Position = UDim2.new(1, 0, 1, 0)
end

-- ===================== SKILLS / STATS / TALENTS = one window =====================
-- 0.1.68-remake (owner): Skills, Stats and Talents are three pages of one window: page tabs sit on the top border
-- (in the full-screen title bar when full screen); a tab swaps the window in place (same size, same full-screen
-- choice, no pop: UI.SwapOpen). Each page keeps its own window id so the code that refreshes it still works.
local PAGES = { { "Skills", "SKILLS", "SkillPoints" }, { "Stats", "STATS", "StatPoints" }, { "Talents", "TALENTS", "TalentPicks" } }
Panels.PageSize = UDim2.fromOffset(1100, 620)
local IS_PAGE = { Skills = true, Stats = true, Talents = true }
function Panels.SwapPage(from, to)
	UI.FullPref[to] = UI.FullPref[from]
	UI.SwapOpen = true
	pcall(Panels.Open, to)
	UI.CloseWindow(from)
	UI.SwapOpen = nil
end
function Panels.PageTabs(win, current)
	local bar = New("Frame", { Name = "Pages", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(#PAGES * 118, 40), ZIndex = 30, Parent = win.frame })
	New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = bar })
	for i, pg in ipairs(PAGES) do
		local n = player:GetAttribute(pg[3]) or 0
		-- 0.1.141 UI cleanup: the open page is the one gold tab; the others are secondary.
		-- 0.1.301 UI polish: unspent points are a red count badge on the tab's corner ("SKILLS  3" ran into the next tab)
		local b, h = UI.Button(bar, pg[2], pg[1] == current and "gold" or "secondary", UDim2.fromOffset(112, 40), function()
			if pg[1] ~= current then
				Panels.SwapPage(current, pg[1])
			end
		end)
		UI.ButtonTextMax(b, 14)
		UI.GuideTag(b, "Page:" .. pg[1]) -- QuestGuide: the STATS / TALENTS tab
		UI.CountBadge(h, n, 34)
		h.LayoutOrder = i
		h.ZIndex = 30
	end
	local function place()
		local slim = win.frame:FindFirstChild("SlimBar")
		if win.full and slim then -- in the title bar, left of the X / shrink buttons
			bar.AnchorPoint = Vector2.new(1, 0)
			bar.Position = UDim2.new(1, -130, 0, (slim.Size.Y.Offset - 40) / 2)
		else -- on the top border, left of the centred title plaque
			bar.AnchorPoint = Vector2.new(0, 0)
			bar.Position = UDim2.fromOffset(24, -20)
		end
	end
	place()
	win.resized.Event:Connect(place)
end

-- ===================== STATS =====================
function Panels.Stats()
	-- like the Bag: your character on the left; on the right the attribute table. Plan points with - / +, then Apply
	-- (nothing is spent until you press it). Below, the combat numbers those attributes give you.
	local win = UI.Window("Stats", "Stats", Panels.PageSize, T.Purple, "📊", { fullscreen = true })
	Panels.PageTabs(win, "Stats")
	local charPanel = UI.Card(win.body, UDim2.new(0.38, -10, 1, 0), T.PanelDeep)
	local stage = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 134), Size = UDim2.new(1, 0, 1, -160), Parent = charPanel })
	local refreshChar, setStageClass = classStage(charPanel, stage)
	-- v0.25.72: your Toki color (only shown when you have a Toki)
	local tokiBtn, tokiHolder = UI.Button(charPanel, "🎨", T.Gold, UDim2.fromOffset(46, 46), function()
		Panels.TokiColor()
	end)
	tokiHolder.AnchorPoint = Vector2.new(1, 0)
	tokiHolder.Position = UDim2.new(1, -10, 0, 10)
	tokiHolder.ZIndex = 6
	UI.Tooltip(tokiBtn, function()
		return SN.Text("Toki color"), T.Gold
	end)
	-- v0.25.43 (owner: the top looked empty): name centered, class on the 2nd line, levels on the 3rd, big and clear
	local CENTER = Enum.TextXAlignment.Center
	local nameLabel = UI.Text(charPanel, "", 30, T.Text, "Display", { Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -28, 0, 36), TextXAlignment = CENTER })
	local classLabel = UI.Text(charPanel, "", 22, T.Text, "Display", { Position = UDim2.fromOffset(14, 52), Size = UDim2.new(1, -28, 0, 26), TextXAlignment = CENTER })
	local subLabel = UI.Text(charPanel, "", 19, T.TextSoft, "Display", { Position = UDim2.fromOffset(14, 82), Size = UDim2.new(1, -28, 0, 24), TextXAlignment = CENTER })
	-- v0.25.70: Power (what Conqueror Toki compares) + your Toki in its own color
	local powerLabel = UI.Text(charPanel, "", 17, T.Gold, "Display", { Position = UDim2.fromOffset(14, 110), Size = UDim2.new(1, -28, 0, 22), TextXAlignment = CENTER })
	powerLabel.RichText = true
	-- scrolls when the window is short (small screens) instead of spilling out of the frame
	local right = UI.Scroll(win.body, UDim2.new(0.62, 0, 1, 0))
	right.Position = UDim2.new(0.38, 0, 0, 0)
	local SINFO = Formulas.StatInfo -- remake attributes: name + what it does
	local pend = {}
	local drawn = false

	local function planCost(p)
		local total = 0
		for _, s in ipairs(Formulas.StatNames) do
			for k = 0, (pend[s] or 0) - 1 do
				total += Formulas.StatCost(p.stats[s] + k)
			end
		end
		return total
	end

	local render
	render = function()
		clear(right)
		local p, d = State.profile, State.derived
		if not p or not d then
			return
		end
		local cls = Classes[p.class]
		nameLabel.Text = player.DisplayName
		tokiHolder.Visible = type(p.toki) == "table" and next(p.toki) ~= nil and (p.toki.Conqueror or p.toki.Armament or p.toki.Observation) ~= nil
		-- the name wears the equipped title's tier color; levels in the EXP / JOB ring colors
		local tdef = TitlesCfg.ById[p.title or ""]
		nameLabel.TextColor3 = tdef and Rarity.Get(tdef.tier).color or T.Text
		classLabel.Text = cls and cls.name or p.class
		classLabel.TextColor3 = Color3.new(1, 1, 1) -- on the class-colored backdrop (v0.25.68)
		setStageClass(p.class)
		subLabel.RichText = true
		do
			local parts = { UI.Colored("Power " .. Formulas.Power(d, p.baseLevel), T.Gold) }
			for _, k in ipairs(require(Shared.Config.Toki).Kinds) do
				local e = type(p.toki) == "table" and p.toki[k.id]
				if e then
					table.insert(parts, UI.Colored(k.name, require(Shared.Config.Toki).ColorOf(e)))
				end
			end
			powerLabel.Text = table.concat(parts, "   ")
		end
		subLabel.Text = UI.Colored("Base Lv." .. p.baseLevel, Color3.new(1, 1, 1)) .. "     " .. UI.Colored("Arts Lv." .. p.jobLevel, T.Gold)
		if not drawn then
			drawn = true
			refreshChar(require(Shared.Modules.WeaponInfo).TypeOf(p))
		end
		local left = p.statPoints - planCost(p)
		-- remake: all six attributes together stop at Formulas.MaxTotal
		local used = Formulas.Spent(p.stats) + planCost(p)
		local capLeft = Formulas.MaxTotal - used

		-- v0.25.67 (owner: cramped header, LUK row hidden under the buttons, unclear colors): a points pill + a
		-- Reset Stats button (opens the Store product) on top, column colors BASE white / BONUS green / NEXT COST yellow
		local ROW0, ROWH, ROWGAP = 92, 48, 6
		local tblH = ROW0 + 6 * (ROWH + ROWGAP) + 12 + 50 + 28
		local tbl = UI.Card(right, UDim2.new(1, -12, 0, tblH), T.Panel)
		UI.Pad(tbl, 14)
		local pill = New("Frame", { BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.1, Size = UDim2.fromOffset(250, 48), Parent = tbl })
		UI.Corner(pill, 10)
		New("UIStroke", { Color = left > 0 and T.Gold or T.Grey, Thickness = 2, Transparency = 0.2, Parent = pill })
		UI.Text(pill, "POINTS LEFT", 17, T.TextSoft, "Display", { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -110, 1, 0), TextYAlignment = Enum.TextYAlignment.Center })
		UI.Text(pill, tostring(left), 30, left > 0 and T.Gold or T.Text, "Number", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 0), Size = UDim2.new(0, 90, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center })
		local resetBtn, rh = UI.Button(tbl, "Reset Stats", "danger", UDim2.fromOffset(190, 46), function()
			-- refunds every point you spent (Store benefit "ResetStats": the Robux prompt; Gems in the Store)
			pend = {}
			render()
			req("StoreBuyRobux", { id = "ResetStats" })
		end)
		rh.AnchorPoint = Vector2.new(1, 0)
		rh.Position = UDim2.new(1, 0, 0, 0)
		UI.Tooltip(resetBtn, function()
			return "Reset Stats: get back every stat point you spent and plan your build again (also in the Store for Gems).", T.Red
		end)
		local usedL = UI.Text(tbl, "USED " .. used .. " / " .. Formulas.MaxTotal, 15, capLeft > 0 and T.TextSoft or T.Red, "Display", { Position = UDim2.fromOffset(262, 0), Size = UDim2.new(1, -462, 0, 48), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center })
		UI.Tooltip(usedL, function()
			return "All six attributes together stop at " .. Formulas.MaxTotal .. " points (one attribute at " .. Formulas.MaxStat .. "): pick what your character is good at.", T.Gold
		end)
		-- column titles, in the same color as their numbers
		local cols = { { "ATTRIBUTE", 0, 0.32, T.TextSoft }, { "BASE", 0.32, 0.12, T.Text }, { "BONUS", 0.44, 0.12, T.Green }, { "TOTAL", 0.56, 0.16, T.Gold } }
		for _, c in ipairs(cols) do
			UI.Text(tbl, c[1], 14, c[4], "Display", { Position = UDim2.new(c[2], c[2] == 0 and 12 or 0, 0, 62), Size = UDim2.new(c[3], 0, 0, 22), TextXAlignment = c[2] == 0 and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center })
		end
		local canMore = false -- QuestGuide: any + still worth pressing
		for i, s in ipairs(Formulas.StatNames) do
			local y = ROW0 + (i - 1) * (ROWH + ROWGAP)
			local row = New("Frame", { BackgroundColor3 = i % 2 == 0 and T.PanelDeep or T.PanelTop, BackgroundTransparency = 0.3, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, ROWH), Parent = tbl })
			UI.Corner(row, 10)
			local base, n = p.stats[s], pend[s] or 0
			local bonus = (d[s] or base) - base
			local MID = Enum.TextYAlignment.Center
			local info = SINFO[s] or { name = s, desc = "" }
			local nameL = UI.Text(row, info.name, 17, UI.StatColor[s] or T.Text, "Display", { Position = UDim2.fromOffset(12, 4), Size = UDim2.new(0.32, -12, 0, 24), TextYAlignment = MID })
			UI.Text(row, info.desc, 12, T.TextSoft, "Semi", { Position = UDim2.fromOffset(12, 29), Size = UDim2.new(0.32, -12, 0, 15), TextYAlignment = MID })
			UI.Tooltip(nameL, function()
				return info.name .. " (" .. s .. ", " .. info.group .. "): " .. info.desc, UI.StatColor[s] or T.Text
			end)
			UI.Text(row, tostring(base) .. (n > 0 and ('<font color="#7CFF9B"> +' .. n .. "</font>") or ""), 22, T.Text, "Number", { Position = UDim2.fromScale(0.32, 0), Size = UDim2.new(0.12, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = MID })
			local bl = UI.Text(row, bonus ~= 0 and ((bonus > 0 and "+" or "") .. bonus) or "0", 22, bonus < 0 and T.Red or T.Green, "Number", { Position = UDim2.fromScale(0.44, 0), Size = UDim2.new(0.12, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = MID })
			if bonus == 0 then
				bl.TextTransparency = 0.5 -- nothing adds to it yet: the same green, dimmed
			end
			-- v0.25.69 (owner): hover the bonus to see where it comes from (gear, cards, fruit, later Toki)
			UI.Tooltip(bl, function()
				local lines, sum = { s .. " bonus" }, 0
				for _, src in ipairs((Formulas.StatSources(p))[s] or {}) do
					table.insert(lines, src[1] .. "  " .. (src[2] > 0 and "+" or "") .. src[2])
					sum += src[2]
				end
				if bonus - sum ~= 0 then
					table.insert(lines, "Other  " .. (bonus - sum > 0 and "+" or "") .. (bonus - sum))
				end
				if #lines == 1 then
					table.insert(lines, SN.Text("Nothing yet: gear, cards and a Cursed Fruit can add to it"))
				end
				return table.concat(lines, "\n"), T.Green
			end)
			local nextCost = Formulas.StatCost(base + n)
			local maxed = base + n >= Formulas.MaxStat
			local canAdd = not maxed and nextCost <= left and capLeft > 0
			-- TOTAL = what the formulas use (your points + plan + bonuses)
			local nl = UI.Text(row, tostring(base + n + bonus), 22, maxed and T.TextSoft or T.Gold, "Number", { Position = UDim2.fromScale(0.56, 0), Size = UDim2.new(0.16, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = MID })
			if base + n + bonus == 0 then
				nl.TextTransparency = 0.5
			end
			local function stepBtn(text, color, xOff, fn)
				local b, h = UI.Button(row, text, color, UDim2.fromOffset(44, 38), fn)
				h.AnchorPoint = Vector2.new(1, 0.5)
				h.Position = UDim2.new(1, xOff, 0.5, -2)
				return b
			end
			stepBtn("−", "secondary", -56, function()
				if n > 0 then
					pend[s] = n - 1
					render()
				end
			end)
			local plus = stepBtn("+", canAdd and "primary" or "secondary", -6, function()
				if canAdd then
					pend[s] = n + 1
					render()
				else
					UI.Toast(maxed and (info.name .. " is at the maximum")
						or (capLeft <= 0 and ("All attributes are at the " .. Formulas.MaxTotal .. " point cap"))
						or "Not enough points", "bad")
				end
			end)
			if canAdd then
				canMore = true
				UI.GuideTag(plus, "StatPlus", { GuideUnion = true }) -- QuestGuide frames the + column as one
			end
		end
		-- bottom row: Apply (the one main action) + Clear when a plan is pending.
		-- 0.1.141 (owner): the Auto upgrade toggle is gone (PlayerService.AutoStats is retired)
		local any = planCost(p) > 0
		local foot = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, ROW0 + 6 * (ROWH + ROWGAP) + 6), Size = UDim2.new(1, 0, 0, 48), Parent = tbl })
		UI.List(foot, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center)
		local applyBtn = UI.Button(foot, any and "Apply" or "Plan points with +", any and "primary" or "secondary", UDim2.new(any and 0.7 or 1, any and -5 or 0, 1, 0), function()
			if not any then
				return
			end
			local res = req("AllocateStats", { add = pend }, "LevelUp")
			if res.ok then
				pend = {}
			end
		end)
		if any then
			local planned = 0
			for _, v in pairs(pend) do
				planned += v
			end
			-- QuestGuide: Apply once enough points are planned for the quest (or no + is left)
			UI.GuideTag(applyBtn, "StatApply", { GuidePlanned = planned, GuideCanMore = canMore })
		end
		if any then
			UI.Button(foot, "Clear", "secondary", UDim2.new(0.3, -5, 1, 0), function()
				pend = {}
				render()
			end)
		end

		-- combat numbers
		-- combat numbers: the card grows with however many rows the grid needs at this width
		-- v0.25.43: fixed 3 x 4 grid; the AutomaticSize card lost its frame after a re-render (Reset plan)
		local cs = UI.Card(right, UDim2.new(1, -12, 0, 5 * 30 + 24), T.PanelDeep)
		cs.Position = UDim2.fromOffset(0, tblH + 12)
		UI.Pad(cs, 12)
		local grid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = cs })
		New("UIGridLayout", { CellSize = UDim2.new(1 / 3, -12, 0, 26), CellPadding = UDim2.fromOffset(18, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
		local SC = UI.StatColor
		for i, l in ipairs({
			-- v0.25.8 (owner: too plain): each derived stat in the color of the attribute it comes from (remake set)
			{ "HP", d.maxHp, SC.VIT }, { "SP", d.maxSp, SC.WIL }, { "Stamina", d.maxStamina or 100, SC.END },
			{ d.martial and "ATK (fists)" or "ATK (weapon)", d.atk, d.martial and SC.MAR or SC.WPN }, { "MATK", d.matk, SC.WPN }, { "Fruit ATK", d.fruitAtk or 0, SC.FRU },
			{ "DEF", d.def, SC.VIT }, { "MDEF", d.mdef, SC.WIL }, { "FLEE", d.flee, SC.END },
			{ "HIT", d.hit, SC.WPN }, { "CRIT", string.format("%.1f%%", d.crit), SC.WPN }, { "Attack every", string.format("%.2fs", d.attackInterval), SC.MAR },
			{ "Cannon dmg", "+" .. math.floor(d.cannonDamage * 100) .. "%", Color3.fromRGB(255, 120, 90) },
			{ "Ship speed", "+" .. math.floor(d.shipSpeed * 100) .. "%", Color3.fromRGB(110, 210, 255) },
		}) do
			l.order = i
			local r = New("Frame", { BackgroundTransparency = 1, LayoutOrder = l.order, Parent = grid })
			UI.Text(r, l[1], 15, l[3], "Semi", { Size = UDim2.new(0.6, 0, 1, 0) })
			UI.Text(r, tostring(l[2]), 16, T.Text, "Number", { Size = UDim2.new(1, -4, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
		end
	end
	render()
	onProfile(win, render)
	win.resized.Event:Connect(render)
end

-- ===================== SKILLS =====================
-- ===================== SKILLS (full screen: skill tree + loadout) =====================
-- Skills tab: tiers (Basic / class / Cursed Fruit / next job) as a grid of skill nodes, the picked skill's details on the
-- right with Learn. Skill Sets tab (v0.25.71): the 6 hotbar sets (keys 1-6) with their skills and an Auto switch each.
local SkillLook = require(script.Parent.SkillLook)
-- 0.1.317 (S2 QA phone check: upgrade nodes ~20 px, too small to tap): phones start zoomed in and may zoom further
local skillsView = { side = "Skills", tier = nil, pick = nil, node = nil, zoom = UI.IsMobile and 1.35 or 0.8 }
local ZOOM_MIN, ZOOM_MAX = 0.45, UI.IsMobile and 2.2 or 1.4
local SkillTree = require(Shared.Config.SkillTree)
local skillNode -- defined below (big skill node)

-- 0.1.84 Skill Tree node graph (docs/Plan-SkillTree.md): the tab's emblem in the middle (core), its skills on a ring,
-- each skill's upgrade nodes fanned out behind it in two rows. Pan = scroll / drag, zoom = the - / + buttons.
local TREE_SIZE, RING = 1200, 270
local NODE_SLOT = { P1 = { -1, 1 }, X = { 0, 1 }, H1 = { 1, 1 }, P2 = { -1, 2 }, M = { 0, 2 }, T = { 0, 2 }, H2 = { 1, 2 }, FV1 = { -0.55, 3 }, FV2 = { 0.55, 3 } }
local NODE_COLOR = { P = Color3.fromRGB(255, 120, 70), H = Color3.fromRGB(90, 210, 255), X = Color3.fromRGB(120, 230, 120), T = Color3.fromRGB(120, 230, 120), M = Color3.fromRGB(255, 205, 60), F = Color3.fromRGB(60, 205, 190) }
local NODE_TAG = { P1 = "PWR I", P2 = "PWR II", H1 = "CD I", H2 = "CD II", M = "MOD", FV1 = "SEA I", FV2 = "SEA II" }
local function treeLine(parent, a, b, color, lit)
	local d = b - a
	New("Frame", {
		BackgroundColor3 = lit and color or Color3.fromRGB(70, 76, 92), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2), Size = UDim2.fromOffset(d.Magnitude, lit and 6 or 4),
		Rotation = math.deg(math.atan2(d.Y, d.X)), ZIndex = 1, Parent = parent,
	})
end
local function skillTreeCanvas(left, p, list, core, onPick)
	local holder = New("Frame", { BackgroundColor3 = T.PanelDeep, ClipsDescendants = true, Size = UDim2.fromScale(1, 1), Parent = left })
	UI.Corner(holder, 12)
	UI.Stroke(holder, T.Edge, 2)
	local sc = New("ScrollingFrame", {
		-- (0.1.317: the right 60 px is the zoom column, so the - / + buttons never cover a node)
		BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, -60, 1, 0), ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.XY, ElasticBehavior = Enum.ElasticBehavior.Never, Parent = holder,
	})
	local world = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(TREE_SIZE, TREE_SIZE), Parent = sc })
	local scale = New("UIScale", { Scale = skillsView.zoom, Parent = world })
	local function fit(center)
		local z = skillsView.zoom
		scale.Scale = z
		sc.CanvasSize = UDim2.fromOffset(TREE_SIZE * z, TREE_SIZE * z)
		if center then
			-- 0.1.318 (S2 QA phone: the first view was the empty bottom-right corner): CanvasPosition is in the same
			-- (scaled) pixels as AbsoluteCanvasSize / AbsoluteWindowSize; the old maths took the unscaled canvas
			-- (TREE_SIZE * zoom) and overshot by the screen UIScale (0.7 on a phone: 506 instead of 315)
			local ac, w = sc.AbsoluteCanvasSize, sc.AbsoluteWindowSize
			if ac.X < 1 then
				ac = Vector2.new(TREE_SIZE * z, TREE_SIZE * z) -- (no layout yet: harness)
			end
			sc.CanvasPosition = Vector2.new(math.max(0, (ac.X - w.X) / 2), math.max(0, (ac.Y - w.Y) / 2))
		end
	end
	fit(false)
	task.defer(function()
		if skillsView.scroll then
			sc.CanvasPosition = skillsView.scroll -- keep the view where it was after a click re-renders
		else
			fit(true)
			-- 0.1.319 (S2 QA: still 47-66 px off on PC and phone): the first centring ran while the window was still
			-- growing / shrinking into place (open tween, FitSize), so it centres again whenever the scroll window or
			-- canvas changes size during the first 1.5 s, and once more after the tween, until the player touches it
			local settleUntil = os.clock() + 1.5
			local function recentre()
				if os.clock() < settleUntil and sc.Parent and not skillsView.touched then
					fit(true)
				end
			end
			skillsView.touched = false
			sc:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(recentre)
			sc:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(recentre)
			task.delay(0.5, recentre)
			task.delay(1, recentre)
			sc.InputBegan:Connect(function(io)
				local t = io.UserInputType
				if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseWheel then
					skillsView.touched = true
				end
			end)
		end
		sc:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			skillsView.scroll = sc.CanvasPosition
		end)
	end)
	-- 0.1.262 (owner): click-drag anywhere on the tree pans it (a ScrollingFrame only drags by touch). A press that
	-- moves more than 6 px is a pan, so the node under the pointer is not picked when you let go.
	do
		local UIS = game:GetService("UserInputService")
		local pan -- { start = Vector2, from = Vector2, moved = bool }
		local lastPan = 0
		-- 0.1.311 (S2 QA): in a tilted window AbsolutePosition is in the SurfaceGui canvas: points go through
		-- UI.Tilt.CanvasPoint (screen point for a flat window), and only the top tilted window under the pointer pans
		local function inHolder(pt)
			local a, s = holder.AbsolutePosition, holder.AbsoluteSize
			return pt.X >= a.X and pt.X <= a.X + s.X and pt.Y >= a.Y and pt.Y <= a.Y + s.Y
		end
		local function mouseGui()
			return UI.Tilt.CanvasPoint(holder, UIS:GetMouseLocation()) -- (nil = off the window's plane)
		end
		local c1 = UIS.InputBegan:Connect(function(io)
			-- 0.1.317 (S2 QA: a finger drag panned 2-3x too far): on touch screens the ScrollingFrame's own touch
			-- scroll pans; the custom drag (for the mouse) would add a second pan on the emulated mouse events
			if UI.IsMobile then
				return
			end
			if io.UserInputType == Enum.UserInputType.MouseButton1 and holder.Parent and holder.Visible then
				local pt = mouseGui()
				local sg = holder:FindFirstAncestorOfClass("SurfaceGui")
				local top = sg and UI.Tilt.TopAt(UIS:GetMouseLocation())
				if pt and inHolder(pt) and (not sg or (top and holder:IsDescendantOf(top))) then
					pan = { start = pt, from = sc.CanvasPosition, moved = false }
				end
			end
		end)
		local c2 = UIS.InputChanged:Connect(function(io)
			if pan and io.UserInputType == Enum.UserInputType.MouseMovement then
				local now = mouseGui()
				if not now then
					return
				end
				local d = now - pan.start
				if not pan.moved and d.Magnitude > 6 then
					pan.moved = true
				end
				if pan.moved then
					-- 0.1.318: CanvasPosition is in the scaled pixels the pointer moves in (Absolute* space), so the
					-- tree follows the pointer 1:1 (it divided by the screen scale before: too fast on small screens)
					local ac, aw = sc.AbsoluteCanvasSize, sc.AbsoluteWindowSize
					local maxX = math.max(0, ac.X - aw.X)
					local maxY = math.max(0, ac.Y - aw.Y)
					local want = pan.from - d
					sc.CanvasPosition = Vector2.new(math.clamp(want.X, 0, maxX), math.clamp(want.Y, 0, maxY))
				end
			end
		end)
		local c3 = UIS.InputEnded:Connect(function(io)
			if pan and io.UserInputType == Enum.UserInputType.MouseButton1 then
				if pan.moved then
					lastPan = os.clock()
				end
				pan = nil
			end
		end)
		holder.Destroying:Connect(function()
			c1:Disconnect()
			c2:Disconnect()
			c3:Disconnect()
		end)
		local pick = onPick
		onPick = function(...)
			if os.clock() - lastPan < 0.25 or (pan and pan.moved) then
				return -- that release ended a pan
			end
			return pick(...)
		end
	end
	local zooms = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(44, 100), ZIndex = 20, Parent = holder })
	UI.List(zooms, Enum.FillDirection.Vertical, 8)
	for i, z in ipairs({ { "-", -0.15 }, { "+", 0.15 } }) do
		local _, h = UI.Button(zooms, z[1], T.Grey, UDim2.fromOffset(44, 44), function()
			skillsView.zoom = math.clamp(skillsView.zoom + z[2], ZOOM_MIN, ZOOM_MAX)
			skillsView.scroll = nil
			fit(true)
		end)
		h.LayoutOrder = i
		h.ZIndex = 20
	end
	local C = Vector2.new(TREE_SIZE / 2, TREE_SIZE / 2)
	-- core
	local coreF = New("Frame", { BackgroundColor3 = core.color or T.Gold, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(C.X, C.Y), Size = UDim2.fromOffset(140, 140), ZIndex = 4, Parent = world })
	UI.Corner(coreF, 70)
	UI.Stroke(coreF, T.Gold, 5)
	New("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(120, 120, 140)), Rotation = 90, Parent = coreF })
	UI.Icon(coreF, core.icon, 84, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), ZIndex = 5 })
	UI.Text(coreF, string.upper(core.name or ""), 13, T.Text, "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 8), Size = UDim2.fromOffset(220, 18), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5 })
	local n = math.max(1, #list)
	for i, e in ipairs(list) do
		local sk, lv, locked = e[1], e[2], e[4]
		local ang = math.rad(-90 + (i - 1) * 360 / n)
		local dir = Vector2.new(math.cos(ang), math.sin(ang))
		local perp = Vector2.new(-dir.Y, dir.X)
		local at = C + dir * RING
		local learned = lv > 0
		local col = SkillLook.Color(sk)
		treeLine(world, C, at, col, learned)
		local nodes = SkillTree.NodesOf(p, sk) -- 0.1.234: Sea's Favor nodes only while you have it
		local owned = SkillTree.Owned(p, sk) or {} -- 0.1.222: fruit skills keep theirs in the fruit
		local pos = {}
		for _, nd in ipairs(nodes) do
			local slot = NODE_SLOT[nd.id]
			pos[nd.id] = at + dir * (95 * slot[2]) + perp * (70 * slot[1])
		end
		-- lines first so the nodes sit on top
		for _, nd in ipairs(nodes) do
			local froms = #nd.needs > 0 and nd.needs or { "_skill" }
			for _, f in ipairs(froms) do
				local a = f == "_skill" and at or pos[f]
				if a then
					treeLine(world, a, pos[nd.id], NODE_COLOR[string.sub(nd.id, 1, 1)], owned[nd.id] == true)
				end
			end
		end
		local bought = 0
		for _, nd in ipairs(nodes) do
			bought += owned[nd.id] and 1 or 0
			local ncol = NODE_COLOR[string.sub(nd.id, 1, 1)]
			local can = learned and SkillTree.CanBuy(sk, nd.id, owned)
			local picked = skillsView.pick == sk.id and skillsView.node == nd.id
			local b = New("TextButton", {
				Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(pos[nd.id].X, pos[nd.id].Y),
				Size = UDim2.fromOffset(nd.id == "M" and 58 or 50, nd.id == "M" and 58 or 50),
				BackgroundColor3 = owned[nd.id] and ncol or (can and ncol:Lerp(T.PanelDeep, 0.6) or Color3.fromRGB(40, 44, 56)), ZIndex = 3, Parent = world,
			})
			UI.Corner(b, nd.id == "M" and 12 or 25)
			UI.Stroke(b, picked and T.Gold or (can and ncol or T.Edge), picked and 4 or 2)
			UI.Text(b, NODE_TAG[nd.id] or string.upper(string.sub(nd.name, 1, 6)), 10, owned[nd.id] and Color3.new(0, 0, 0) or (can and T.Text or T.TextSoft), "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
			UI.Tactile(b)
			b.Activated:Connect(function()
				onPick(sk.id, nd.id)
			end)
		end
		local node = skillNode(world, sk, learned and bought or 0, learned and #nodes or (sk.fruit and 1 or #nodes), skillsView.pick == sk.id and not skillsView.node, locked, function()
			onPick(sk.id, nil)
		end)
		node.AnchorPoint = Vector2.new(0.5, 0.35)
		node.Position = UDim2.fromOffset(at.X, at.Y)
		node.ZIndex = 5
		for _, d in ipairs(node:GetDescendants()) do
			if d:IsA("GuiObject") then
				d.ZIndex = 5
			end
		end
	end
end

function skillNode(parent, sk, lv, maxLv, picked, locked, onClick)
	local c = SkillLook.Color(sk)
	local node = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(120, 150), Parent = parent })
	local ring = New("TextButton", { Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(92, 92), BackgroundColor3 = Color3.new(1, 1, 1), Parent = node })
	UI.Corner(ring, 46)
	New("UIGradient", { Color = ColorSequence.new(c:Lerp(Color3.new(1, 1, 1), 0.35), c:Lerp(Color3.new(0, 0, 0), 0.35)), Rotation = 90, Parent = ring })
	UI.Stroke(ring, picked and T.Gold or T.Edge, picked and 5 or 3)
	local img = SkillLook.IconId(sk)
	if img then
		New("ImageLabel", { BackgroundTransparency = 1, Image = img, ImageTransparency = locked and 0.55 or 0, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(70, 70), Parent = ring })
	end
	if locked then
		UI.Text(ring, "🔒", 30, T.Text, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	end
	local badge = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 98), Size = UDim2.fromOffset(64, 24), BackgroundColor3 = T.PanelDeep, Parent = node })
	UI.Corner(badge, 12)
	UI.Stroke(badge, T.Edge, 2)
	UI.Text(badge, lv .. "/" .. maxLv, 15, lv > 0 and T.Gold or T.TextSoft, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	UI.Text(node, sk.name, 14, T.Text, "Bold", { Position = UDim2.fromOffset(0, 114), Size = UDim2.new(1, 0, 0, 34), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true })
	UI.Tactile(ring)
	ring.Activated:Connect(onClick)
	return node
end

local function statLine(parent, label, value, order)
	local r = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order, Parent = parent })
	UI.Text(r, "◆ " .. label, 15, T.TextSoft, "Semi", { Size = UDim2.new(0.6, 0, 1, 0) })
	UI.Text(r, value, 15, T.Text, "Bold", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.4, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
end

-- the skills a tier tab shows: { skill, level, max, locked }
local function tierSkills(p, tier)
	local out = {}
	if tier == "Toki" then
		for _, s in ipairs(require(Shared.Config.Toki).Skills) do
			if type(p.toki) == "table" and p.toki[s.toki] then
				table.insert(out, { s, 1, 1, false })
			end
		end
	elseif tier == "Fruit" then
		local fruit = p.fruit and FruitsCfg.ById[p.fruit.id]
		for _, s in ipairs(fruit and fruit.skills or {}) do
			local open = FruitsCfg.SkillOpen(p.fruit, s) -- 0.1.221: older saves keep what they had open
			table.insert(out, { s, open and 1 or 0, 1, not open })
		end
	elseif tier == "Basic" then
		for _, s in ipairs(Classes.Common.skills) do
			table.insert(out, { s, p.skills[s.id] or 0, s.maxLevel, false })
		end
	elseif Classes[tier] then
		for _, s in ipairs(Classes[tier].skills) do
			table.insert(out, { s, p.skills[s.id] or 0, s.maxLevel, false })
		end
	end
	return out
end

function Panels.Skills(args)
	if args and args.tab then
		skillsView.side = "Skills"
	end
	local win = UI.Window("Skills", "Skills", Panels.PageSize, T.Gold, "✨", { fullscreen = true })
	Panels.PageTabs(win, "Skills")
	local side = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 150, 1, 0), Parent = win.body })
	UI.List(side, nil, 10)
	local content = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(162, 0), Size = UDim2.new(1, -162, 1, 0), Parent = win.body })
	local render

	local function sidebar()
		clear(side)
		UI.List(side, nil, 10)
		for i, it in ipairs({ { "Skills", "✨", "Skill Tree" } }) do
			local on = skillsView.side == it[1]
			-- 0.1.301 UI polish: no emoji on this button (its icon image sat on top of the first letter)
			local b, h = UI.Button(side, string.upper(it[3]), on and "gold" or "secondary", UDim2.new(1, -6, 0, 50), function()
				skillsView.side = it[1]
				render()
			end)
			UI.ButtonTextMax(b, 14)
			h.LayoutOrder = i
		end
		local p = State.profile
		if p then
			local pts = UI.Card(side, UDim2.new(1, -6, 0, 70), T.PanelDeep)
			pts.LayoutOrder = 10
			UI.Text(pts, "SKILL POINTS", 13, T.TextSoft, "Display", { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 18) })
			UI.Text(pts, tostring(p.skillPoints or 0), 30, (p.skillPoints or 0) > 0 and T.Gold or T.Text, "Number", { Position = UDim2.fromOffset(10, 26), Size = UDim2.new(1, -20, 0, 36) })
			-- 0.1.222 Fruits v3: Fruit Points (1 every 5 Fruit Mastery) pay for the fruit skills' nodes
			if p.fruit then
				local fp = FruitsCfg.FruitPoints(p.fruit)
				local fcard = UI.Card(side, UDim2.new(1, -6, 0, 70), T.PanelDeep)
				fcard.LayoutOrder = 11
				UI.Text(fcard, "FRUIT POINTS", 13, T.TextSoft, "Display", { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 18) })
				UI.Text(fcard, tostring(fp), 30, fp > 0 and T.Pink or T.Text, "Number", { Position = UDim2.fromOffset(10, 26), Size = UDim2.new(1, -20, 0, 36) })
			elseif FruitsCfg.HasFavor(p) then
				-- 0.1.234 F5a: Sea's Favor (never ate a fruit): Favor Points (1 every 10 levels) pay for the SEA nodes
				local vp = FruitsCfg.FavorPoints(p)
				local vcard = UI.Card(side, UDim2.new(1, -6, 0, 70), T.PanelDeep)
				vcard.LayoutOrder = 11
				UI.Text(vcard, "FAVOR POINTS", 13, T.TextSoft, "Display", { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 18) })
				UI.Text(vcard, tostring(vp), 30, vp > 0 and Color3.fromRGB(60, 205, 190) or T.Text, "Number", { Position = UDim2.fromOffset(10, 26), Size = UDim2.new(1, -20, 0, 36) })
			end
		end
	end

	-- ---------- skill tree ----------
	local function renderTree(p)
		local tiers = { { "Basic", "⚓", "Basic", T.Grey }, { p.class, Classes[p.class] and Classes[p.class].icon or "⚔️", Classes[p.class] and Classes[p.class].name or p.class, Classes[p.class] and Classes[p.class].color } }
		if p.fruit then
			local f = FruitsCfg.ById[p.fruit.id]
			table.insert(tiers, { "Fruit", f and f.icon or "🍎", f and f.name or "Fruit", f and f.color })
		end
		if type(p.toki) == "table" and next(p.toki) and (p.toki.Conqueror or p.toki.Armament or p.toki.Observation) then
			table.insert(tiers, { "Toki", "👑", SN.Text("Toki"), T.Gold })
		end
		table.insert(tiers, { "Next", "🔒", "Job 2", T.Grey })
		local valid = false
		for _, t in ipairs(tiers) do
			valid = valid or t[1] == skillsView.tier
		end
		if not valid then
			skillsView.tier = p.class
		end
		UI.TabBar(content, tiers, skillsView.tier, function(id)
			skillsView.tier = id
			skillsView.pick, skillsView.node, skillsView.scroll = nil, nil, nil
			render()
		end, 40)
		local left = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 54), Size = UDim2.new(0.6, -10, 1, -54), Parent = content })
		local right = UI.Card(content, UDim2.new(0.4, 0, 1, -54), T.Panel)
		right.Position = UDim2.new(0.6, 0, 0, 54)
		if skillsView.tier == "Next" then
			local names = {}
			for _, id in ipairs(ClassesCfg.SecondJobs[p.class] or {}) do
				table.insert(names, id)
			end
			UI.Text(left, SN.Text("🔒 Second jobs open with the Grand Current update.\n") .. (#names > 0 and ("Paths for your class: " .. table.concat(names, ", ")) or "Equip a weapon to see the paths of its arts."), 18, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 120) })
			UI.Pad(right, 14)
			UI.Text(right, "Coming soon", 22, T.Text, "Display")
			return
		end
		local list = tierSkills(p, skillsView.tier)
		if not skillsView.pick or not ClassesCfg.SkillById[skillsView.pick] then
			skillsView.pick = list[1] and list[1][1].id
		end
		local coreInfo = {}
		for _, t in ipairs(tiers) do
			if t[1] == skillsView.tier then
				coreInfo = { icon = t[2], name = t[3], color = t[4] }
			end
		end
		skillTreeCanvas(left, p, list, coreInfo, function(skillId, nodeId)
			skillsView.pick, skillsView.node = skillId, nodeId
			render()
		end)
		-- detail panel
		local sk = skillsView.pick and ClassesCfg.SkillById[skillsView.pick]
		if not sk then
			return
		end
		UI.Pad(right, 14)
		local lv = sk.fruit and (FruitsCfg.SkillOpen(p.fruit, sk) and 1 or 0) or (p.skills[sk.id] or 0)
		local owned = SkillTree.Owned(p, sk) or {} -- 0.1.222: fruit skills keep theirs in the fruit
		local nd = skillsView.node and SkillTree.Node(sk, skillsView.node)
		if nd then
			-- an upgrade node: what it adds, what it needs, BUY
			local col = NODE_COLOR[string.sub(nd.id, 1, 1)]
			UI.Text(right, string.upper(nd.name), 24, col, "Display", { Size = UDim2.new(1, 0, 0, 30) })
			UI.Text(right, sk.name .. " upgrade", 15, T.TextSoft, "Semi", { Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 20) })
			UI.Text(right, nd.text, 20, T.Green, "Semi", { Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 0, 56), TextWrapped = true })
			local needTxt = #nd.needs == 0 and ("Needs: " .. sk.name .. " learned") or ("Needs: " .. table.concat((function()
				local names = {}
				for _, id in ipairs(nd.needs) do
					local x = SkillTree.Node(sk, id)
					table.insert(names, x and x.name or id)
				end
				return names
			end)(), nd.any and " or " or " and "))
			UI.Text(right, needTxt, 15, T.TextSoft, "Semi", { Position = UDim2.fromOffset(0, 130), Size = UDim2.new(1, 0, 0, 40), TextWrapped = true })
			UI.Text(right, "Cost: " .. nd.cost .. (sk.fruit and " Fruit Point" or (nd.favor and " Favor Point" or " skill point")) .. (nd.cost > 1 and "s" or ""), 16, T.Gold, "Bold", { Position = UDim2.fromOffset(0, 172), Size = UDim2.new(1, 0, 0, 22) })
			local can = lv > 0 and SkillTree.CanBuy(sk, nd.id, owned) and SkillTree.Points(p, sk, nd) >= nd.cost
			local label = owned[nd.id] and "OWNED" or (lv == 0 and (sk.fruit and ("NEEDS FRUIT MASTERY " .. (sk.mastery or 1)) or "LEARN THE SKILL FIRST") or "BUY")
			local _, h = UI.Button(right, label, can and T.Green or T.Grey, UDim2.new(1, 0, 0, 52), function()
				if can then
					req("BuySkillNode", { skillId = sk.id, node = nd.id }, "LevelUp")
				else
					UI.Toast(owned[nd.id] and "Already bought" or (lv == 0 and "Learn the skill first" or (SkillTree.Points(p, sk, nd) < nd.cost and (sk.fruit and "Not enough Fruit Points (1 every 5 Fruit Mastery)" or (nd.favor and "Not enough Favor Points (1 every 10 levels)" or "Not enough skill points")) or "Buy the node before it first")), "bad")
				end
			end)
			h.AnchorPoint = Vector2.new(0, 1)
			h.Position = UDim2.fromScale(0, 1)
			return
		end
		local nodes = SkillTree.NodesOf(p, sk) -- 0.1.234: Sea's Favor nodes only while you have it
		local bought = 0
		for _, x in ipairs(nodes) do
			bought += owned[x.id] and 1 or 0
		end
		local eff = SkillTree.Apply(sk, SkillTree.Effects(p, sk))
		local head = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 84), Parent = right })
		local chip = New("Frame", { Size = UDim2.fromOffset(78, 78), BackgroundColor3 = SkillLook.Color(sk), Parent = head })
		UI.Corner(chip, 14)
		UI.Stroke(chip, T.Edge, 3)
		local img = SkillLook.IconId(sk)
		if img then
			New("ImageLabel", { BackgroundTransparency = 1, Image = img, Size = UDim2.fromScale(0.9, 0.9), Position = UDim2.fromScale(0.05, 0.05), ScaleType = Enum.ScaleType.Fit, Parent = chip })
		end
		UI.Text(head, sk.name, 24, T.Text, "Display", { Position = UDim2.fromOffset(90, 2), Size = UDim2.new(1, -90, 0, 30) })
		UI.Text(head, (sk.fruit and ("Mastery " .. (sk.mastery or 1)) or (lv > 0 and ("Upgrades " .. bought .. " / " .. #nodes) or "Not learned")) .. "   •   " .. (SkillLook.IsSupport(sk) and "Support" or "Attack") .. " • " .. sk.kind, 15, T.Gold, "Bold", { Position = UDim2.fromOffset(90, 36), Size = UDim2.new(1, -90, 0, 20) })
		local info = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 92), Size = UDim2.new(1, 0, 1, -170), Parent = right })
		UI.List(info, nil, 4)
		UI.Text(info, sk.desc or "", 16, T.Text, "Semi", { Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 0 })
		local o = 1
		local function line(a, b)
			statLine(info, a, b, o)
			o += 1
		end
		local function num(v)
			return string.format("%g", math.floor(v * 10 + 0.5) / 10)
		end
		line("SP cost", tostring(eff.sp))
		line("Cooldown", num(eff.cd) .. " s")
		if eff.range and eff.range > 0 then
			line("Range", num(eff.range) .. " studs")
		end
		if eff.radius then
			line("Area", num(eff.radius) .. " studs")
		end
		if eff.mult then
			line("Damage", string.format("x%.2f", eff.mult))
		end
		if eff.duration then
			line("Lasts", num(eff.duration) .. " s")
		end
		if sk.hits then
			line("Hits", tostring(sk.hits))
		end
		local btns = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 60), Parent = right })
		UI.List(btns, Enum.FillDirection.Horizontal, 10)
		local StyleCfg = require(Shared.Config.Styles)
		if not sk.fruit and not sk.toki and not StyleCfg.ArtsOpen(p, sk.class) then
			-- 0.1.437 (owner): a style you have not learned stays locked (its trainer teaches it)
			UI.Text(btns, StyleCfg.LockText(sk.class, function(islandId)
				return Islands.ById[islandId] and Islands.ById[islandId].name or islandId
			end), 14, T.Red, "Semi", { Size = UDim2.new(1, 0, 0, 52), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Center })
		elseif not sk.fruit and not sk.toki and lv == 0 then
			local can = (p.skillPoints or 0) > 0
			UI.Button(btns, "Learn (1 point)", can and T.Green or T.Grey, UDim2.new(0.5, -5, 0, 52), function()
				if can then
					req("LearnSkill", { skillId = sk.id }, "LevelUp")
				else
					UI.Toast("No skill points left", "bad")
				end
			end)
		elseif not sk.toki and #nodes > 0 and lv > 0 then
			UI.Text(btns, "Tap the small nodes around it to upgrade", 14, T.Gold, "Semi", { Size = UDim2.new(0.5, -5, 0, 52), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Center })
		end
		if lv > 0 then
			-- v0.25.71: skills are not placed by hand any more: every skill sits in its set (keys 1-6)
			local where = sk.fruit and "Set 2 (Fruit)" or (sk.toki and SN.Text("the Toki sets (4-6)") or (sk.class == "Common" and "Set 3 (Basic)" or "Set 1 (Class)"))
			UI.Text(btns, "On the hotbar in " .. where, 14, T.TextSoft, "Semi", { Size = UDim2.new(0.5, -5, 0, 52), TextYAlignment = Enum.TextYAlignment.Center })
		end
	end

	render = function()
		local p = State.profile
		sidebar()
		clear(content)
		if not p then
			return
		end
		renderTree(p) -- 0.1.81 (owner): the Skill Sets page is gone
	end
	render()
	onProfile(win, render)
	win.resized.Event:Connect(render)
end

-- ===================== JOB CHANGE =====================
-- v0.25.37 (owner reference: a hero-select screen), full screen: class emblems on a wheel at the left (pick one and
-- the wheel turns it to the middle), your character in the middle holding that class's weapon with CHOOSE / SWITCH
-- under it, the class name + its top three stats (rings, ranked 1-2-3) on the right, and its type disc (kanji in
-- the middle, green half = types it beats, red half = types it is weak to) bottom right.
local function roundCorner(f)
	f:SetAttribute("PxKeep", true) -- PixelUI squares every corner; these are meant to be round
	New("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
end
-- a stroke for a round piece: a mitred join fills the corners and draws a square box around the circle
local function roundStroke(f, color, thick)
	local st = UI.Stroke(f, color, thick)
	st.LineJoinMode = Enum.LineJoinMode.Round
	return st
end

local function typeDisc(parent, typeId, color, size)
	local Types = require(Shared.Config.MonsterTypes)
	local ty = Types[typeId]
	local disc = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(size, size), Parent = parent })
	roundCorner(disc)
	-- top half green (beats), bottom half red (weak to): a hard stop in one gradient
	local GREEN, RED = Color3.fromRGB(120, 200, 110), Color3.fromRGB(236, 112, 96)
	New("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, GREEN), ColorSequenceKeypoint.new(0.495, GREEN), ColorSequenceKeypoint.new(0.505, RED), ColorSequenceKeypoint.new(1, RED) }), Parent = disc })
	roundStroke(disc, T.Edge, 3)
	local core = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(250, 244, 230), ZIndex = 3, Parent = disc })
	roundCorner(core)
	roundStroke(core, T.Edge, 2.5)
	if ty then
		UI.Text(core, ty.kanji, math.floor(size * 0.22), color or ty.color, "Semi", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
	end
	-- the small badges: beaten types on the green half, the ones that beat it on the red half
	local function badge(id, angle)
		local t = Types[id]
		local r = size * 0.37
		local b = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.cos(math.rad(angle)) * r, 0.5, math.sin(math.rad(angle)) * r), Size = UDim2.fromOffset(size * 0.2, size * 0.2), BackgroundColor3 = t.color, ZIndex = 4, Parent = disc })
		roundCorner(b)
		roundStroke(b, Color3.new(1, 1, 1), 2)
		UI.Text(b, t.kanji, math.floor(size * 0.1), Color3.new(1, 1, 1), "Semi", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5 })
		UI.Tooltip(b, function()
			return t.name, t.color
		end)
	end
	if ty then
		local function spread(i, count)
			return count == 1 and 0 or (i == 1 and -40 or 40)
		end
		for i, id in ipairs(ty.beats) do
			badge(id, -90 + spread(i, #ty.beats))
		end
		local weak = Types.WeakTo(typeId)
		for i, id in ipairs(weak) do
			badge(id, 90 - spread(i, #weak))
		end
	end
	return disc
end

-- a ring of square segments filled to `k` (0..1), the stat and its rank in the middle (reference: Power/Accel/Speed)
local function statRing(parent, stat, rank, k, color, size)
	local f = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size + 22), Parent = parent })
	local N = 18
	for i = 1, N do
		local a = math.rad(i / N * 360 - 90)
		local on = i <= math.floor(k * N + 0.5)
		local seg = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.cos(a) * size * 0.42, 0, size / 2 + math.sin(a) * size * 0.42), Size = UDim2.fromOffset(size * 0.13, size * 0.13), Rotation = math.deg(a), BackgroundColor3 = on and color or T.PanelDeep, BorderSizePixel = 0, Parent = f })
		if on then
			roundStroke(seg, UI.Shade(color, -0.35), 1)
		end
	end
	UI.Text(f, tostring(rank), math.floor(size * 0.3), color, "Display", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, size / 2 - size * 0.06), Size = UDim2.fromOffset(size * 0.6, size * 0.34), TextXAlignment = Enum.TextXAlignment.Center })
	UI.Text(f, stat, math.floor(size * 0.13), T.Text, "Display", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, size / 2 + size * 0.17), Size = UDim2.fromOffset(size * 0.6, size * 0.16), TextXAlignment = Enum.TextXAlignment.Center })
	return f
end

function Panels.JobMaster()
	if GameConfig.WeaponArts then
		return TalentsUI.Open() -- remake R3: no classes to pick; the Job Master shows Talents + Field Mastery
	end
	UI.FullPref.Job = true -- always full screen: no shrink button, only the X (owner)
	local win = UI.Window("Job", "Job Master", UDim2.fromOffset(1180, 620), T.Green, "🎓", { fullscreen = true })
	if win.maxBtn then
		win.maxBtn.Visible = false
	end
	local list = ClassesCfg.FirstJobs
	local n = #list
	local sel = math.max(1, table.find(list, State.profile and State.profile.class or "") or 1)

	-- owner: the background is the class's own color, a bright gradient (not dark)
	local bg = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromOffset(-24, -14), Size = UDim2.new(1, 48, 1, 28), ZIndex = 0, Parent = win.body })
	local bgGrad = New("UIGradient", { Rotation = 115, Parent = bg })
	local bgGlow = New("ImageLabel", { BackgroundTransparency = 1, Image = Tex.glow, ImageColor3 = Color3.new(1, 1, 1), ImageTransparency = 0.55, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.39, 0.42), Size = UDim2.fromScale(0.9, 1.1), ZIndex = 0, Parent = bg })
	local _ = bgGlow
	-- v0.25.40 (owner): the shallow sea covers the whole screen below the horizon, a gradient in the class color
	local water = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.47), Size = UDim2.fromScale(1, 0.53), ZIndex = 0, Parent = bg })
	local waterGrad = New("UIGradient", { Rotation = 90, Parent = water })
	local shoreLine = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), ZIndex = 0, Parent = water })
	local _ = shoreLine
	local fxLayer -- class particles, remade per class
	-- left: the class wheel
	local wheel = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.2, 0, 1, 0), ClipsDescendants = true, ZIndex = 2, Parent = win.body })
	-- middle: the character on a podium, the button under it
	local mid = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(0.2, 0), Size = UDim2.new(0.38, 0, 1, 0), ZIndex = 2, Parent = win.body })
	-- v0.25.148 (owner: a white disc covered the character): the class glow sits BEHIND the statue (it was in `mid`,
	-- ZIndex 2, drawn over the ZIndex 1 viewport), and the statue keeps its own colors (plainLight) so it stands out
	local aura = New("ImageLabel", { BackgroundTransparency = 1, Image = Tex.glow, ImageTransparency = 0.5, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.39, 0.42), Size = UDim2.fromScale(0.42, 0.75), ZIndex = 0, Parent = bg })
	-- the character stands in the sea lit by the class color (reference), drag to turn 360, wheel to zoom. The view
	-- covers the whole window (the water must reach every edge) and puts the character in the middle column
	local stage = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(-24, -14), Size = UDim2.new(1, 48, 1, 28), ZIndex = 1, Parent = win.body })
	local _, refreshChar = UI.CharacterView(stage, nil, { water = true, plainLight = true, zoom = true, zoomStart = 1.5, shiftX = -0.11, shiftY = 0.07, onFrame = function(h)
		water.Position = UDim2.fromScale(0, h)
		water.Size = UDim2.fromScale(1, 1 - h)
	end })
	UI.Text(mid, "drag to turn  •  scroll to zoom", 12, Color3.new(1, 1, 1), "Semi", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.76, 4), Size = UDim2.fromOffset(260, 16), TextXAlignment = Enum.TextXAlignment.Center })
	local btnHolder = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(260, 92), Parent = mid })
	-- right: name, description, stat rings, then the type card
	local right = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(0.6, 0), Size = UDim2.new(0.4, 0, 1, 0), ZIndex = 2, Parent = win.body })

	local items = {}
	local show
	local function place(animate)
		for i, it in ipairs(items) do
			local k = ((i - sel + math.floor(n / 2)) % n) - math.floor(n / 2) -- -3..3, the picked one at 0
			local a = math.abs(k)
			local size = math.max(52, 124 - a * 26)
			local goal = { Size = UDim2.fromOffset(size, size), Position = UDim2.new(0.5, 34 - a * a * 9, 0.5, k * 104) }
			it.btn.ZIndex = 10 - a
			if animate and a < math.floor(n / 2) then
				TweenService:Create(it.btn, TweenInfo.new(0.32, Enum.EasingStyle.Back), goal):Play()
			else
				it.btn.Size, it.btn.Position = goal.Size, goal.Position
			end
			it.btn.BackgroundTransparency = a >= 3 and 0.6 or 0
			it.ring.Thickness = a == 0 and 5 or 2.5
			it.ring.Color = a == 0 and Color3.new(1, 1, 1) or T.Edge
		end
	end
	for i, cid in ipairs(list) do
		local c = Classes[cid]
		local btn = New("TextButton", { Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = c.color, Parent = wheel })
		roundCorner(btn)
		New("UIGradient", { Rotation = 90, Color = ColorSequence.new(UI.Shade(c.color, 0.25), UI.Shade(c.color, -0.3)), Parent = btn })
		local ring = roundStroke(btn, T.Edge, 2.5)
		UI.Icon(btn, c.icon, 40, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.58, 0.58), ZIndex = btn.ZIndex + 1 })
		UI.Tooltip(btn, function()
			return c.name, c.color
		end)
		btn.Activated:Connect(function()
			if sel ~= i then
				sel = i
				Audio.Play("UIClick")
				place(true)
				show(true)
			end
		end)
		items[i] = { btn = btn, ring = ring }
	end
	local lastWeapon
	show = function(animate)
		local p = State.profile
		if not p then
			return
		end
		local cid = list[sel]
		local c = Classes[cid]
		local Types = require(Shared.Config.MonsterTypes)
		local ty = Types[c.mtype or ""]
		aura.ImageColor3 = c.color:Lerp(Color3.new(1, 1, 1), 0.6)
		waterGrad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, c.color:Lerp(Color3.new(1, 1, 1), 0.55)), ColorSequenceKeypoint.new(0.35, c.color:Lerp(Color3.new(1, 1, 1), 0.2)), ColorSequenceKeypoint.new(1, c.color:Lerp(Color3.fromRGB(24, 20, 52), 0.45)) })
		if fxLayer then
			fxLayer:Destroy()
		end
		local fx = CLASS_FX[cid] or {}
		fxLayer = UI.Sparkles(bg, c.color:Lerp(Color3.new(1, 1, 1), 0.5), 22, { float = true, icons = fx.icons, iconFrac = 0.45, iconMin = 16, iconMax = 26, star = 0.5, plus = fx.plus, bubble = fx.bubble, color2 = Color3.new(1, 1, 1), z = 0 })
		bgGrad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, c.color:Lerp(Color3.new(1, 1, 1), 0.35)), ColorSequenceKeypoint.new(0.55, c.color), ColorSequenceKeypoint.new(1, c.color:Lerp(Color3.fromRGB(30, 26, 60), 0.35)) })
		-- the statue holds this class's weapon
		local w = c.weapons[1] or "Fists"
		if cid ~= lastWeapon then
			lastWeapon = cid
			refreshChar(w, c.color)
		end
		-- button: CHOOSE the first time, SWITCH after that; your own class says CURRENT
		clear(btnHolder)
		local switches = p.classSwitches or 0
		local cost = switches == 0 and 0 or p.baseLevel * GameConfig.ClassSwitchCostPerLevel
		local locked = switches == 0 and p.jobLevel < GameConfig.JobChangeLevel
		local current = cid == p.class
		local label = current and "CURRENT" or (locked and ("JOB LV." .. GameConfig.JobChangeLevel) or (switches == 0 and "CHOOSE" or "SWITCH"))
		local b = UI.Button(btnHolder, label, (current or locked) and T.Grey or c.color, UDim2.new(1, 0, 0, 60), function()
			if current or locked then
				return
			end
			local msg = (switches == 0 and "Choose " or "Switch to ") .. c.name .. "?" .. (cost > 0 and ("\nCost: " .. UI.Format(cost) .. " Doubloons") or "\nYour first switch is free.") .. "\nYour " .. Classes[p.class].name .. " progress is kept."
			UI.Confirm(msg, function()
				local res = req("ChangeJob", { class = cid })
				if res.ok then
					UI.Banner("Class Change!", c.name, c.color, "Legendary")
				end
			end, nil, switches == 0 and "Choose" or "Switch", "Cancel")
		end)
		b.Parent.Position = UDim2.fromOffset(0, 0)
		local saved = p.classProgress and p.classProgress[cid]
		local note = current and ("Job Lv." .. p.jobLevel) or (locked and ("Reach Job Lv." .. GameConfig.JobChangeLevel .. " to switch")
			or ((saved and ("Saved: Job Lv." .. saved.jobLevel .. "  •  ") or "") .. (cost == 0 and "Free" or (COIN .. " " .. UI.Format(cost)))))
		UI.Text(btnHolder, note, 14, Color3.new(1, 1, 1), "Semi", { Position = UDim2.fromOffset(0, 64), Size = UDim2.new(1, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Center })

		-- right side
		clear(right)
		local role = UI.Text(right, string.upper(c.role or ""), 30, Color3.new(1, 1, 1), "Display", { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 36), TextWrapped = false, TextScaled = true })
		New("UITextSizeConstraint", { MaxTextSize = 30, Parent = role })
		role.TextTransparency = 0.4
		local nameL = UI.Text(right, c.name, 56, T.Text, "Display", { Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 58), TextWrapped = false, TextScaled = true })
		New("UITextSizeConstraint", { MaxTextSize = 56, Parent = nameL })
		local descL = UI.Text(right, c.desc or "", 16, Color3.new(1, 1, 1), "Semi", { Position = UDim2.fromOffset(0, 100), Size = UDim2.new(1, 0, 0, 44) })
		UI.Stroke(descL, UI.Shade(c.color, -0.5), 1.5, Enum.ApplyStrokeMode.Contextual)
		-- top three stats of its build, ranked
		local build = {}
		for stat, wgt in pairs(c.build or {}) do
			table.insert(build, { stat, wgt })
		end
		table.sort(build, function(x, y)
			return x[2] > y[2] or (x[2] == y[2] and x[1] < y[1])
		end)
		local rings = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 150), Size = UDim2.new(1, 0, 0, 150), Parent = right })
		UI.List(rings, Enum.FillDirection.Horizontal, 14)
		for r = 1, math.min(3, #build) do
			statRing(rings, build[r][1], r, build[r][2] / 5, UI.StatColor[build[r][1]] or c.color, r == 1 and 128 or 104)
		end
		-- the class card: type disc + weapon + skills
		local card = UI.Card(right, UDim2.new(1, 0, 1, -316), T.PanelDeep)
		card.Position = UDim2.fromOffset(0, 316)
		-- v0.25.41 (owner: empty space at the bottom): a bigger disc and bigger text, both centered in the card
		local disc = typeDisc(card, c.mtype, c.color, 184)
		disc.AnchorPoint = Vector2.new(0, 0.5)
		disc.Position = UDim2.new(0, 14, 0.5, 0)
		local col = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(212, 10), Size = UDim2.new(1, -224, 1, -20), Parent = card })
		local lay = UI.List(col, nil, 10)
		lay.VerticalAlignment = Enum.VerticalAlignment.Center
		-- fixed line heights (no AutomaticSize: every line has a known box, nothing can overlap)
		local function line(text, size, color, kind, order, lines)
			return UI.Text(col, text, size, color, kind, { RichText = true, Size = UDim2.new(1, 0, 0, math.ceil(size * 1.25 * lines)), TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = order })
		end
		line(ty and (ty.kanji .. "  " .. string.upper(ty.name)) or "", 24, c.color, "Display", 1, 1)
		local beats, weak = {}, {}
		for _, id in ipairs(ty and ty.beats or {}) do
			table.insert(beats, UI.Colored(Types[id].name, Types[id].color))
		end
		for _, id in ipairs(ty and Types.WeakTo(c.mtype) or {}) do
			table.insert(weak, UI.Colored(Types[id].name, Types[id].color))
		end
		line(UI.Colored("STRONG VS ", Color3.fromRGB(120, 200, 110)) .. table.concat(beats, ", ") .. "\n" .. UI.Colored("WEAK TO ", Color3.fromRGB(236, 112, 96)) .. table.concat(weak, ", "), 18, T.Text, "Semi", 2, 2)
		line(string.format("Deals +%d%% to the type it beats, %d%% less to the one it is weak to.", math.floor((Types.Bonus - 1) * 100 + 0.5), math.floor((1 - Types.Penalty) * 100 + 0.5)), 15, T.TextSoft, "Semi", 3, 2)
		local names = {}
		for _, sk in ipairs(c.skills) do
			table.insert(names, sk.name)
		end
		line(UI.Colored("Weapon: ", T.Gold) .. w .. "\n" .. UI.Colored("Skills: ", T.Gold) .. table.concat(names, " • "), 17, T.Text, "Semi", 4, 3)
		if animate then
			UI.Pop(nameL, 0.8)
		end
	end
	place(false)
	show(false)
	onProfile(win, function()
		show(false)
	end)
end

-- ===================== REFINE / CARDS =====================
function Panels.Refine(opts)
	-- Blacksmith, full screen: sidebar Forge / Insert Card, your gear on the left, the picked piece on a glowing stage.
	-- Forge = refine (+1) with the anvil animation; Insert Card = the item in the middle with a "+" socket per card slot.
	-- Double-clicking gear with card slots in the Bag opens straight on Insert Card.
	opts = opts or {}
	local smithK = FactionShops.SmithMult[opts.island or ""] or 1 -- O3: Rumhold's Rogue Smith
	local win = UI.Window("Refine", "Blacksmith", UDim2.fromOffset(1100, 620), T.Orange, "🔨", { fullscreen = true })
	local tab = (opts.tab == "Cards" or opts.tab == "Enchant") and opts.tab or "Forge"
	local lockLine -- Enchant tab: index of the line to keep on the next roll
	local selected = opts.uid
	local useGuard = false
	local equippedOnly = false
	local busy = false
	local side = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 160, 1, 0), Parent = win.body })
	local listPane = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(172, 0), Size = UDim2.new(0.34, -100, 1, 0), Parent = win.body })
	local stage = UI.Card(win.body, UDim2.new(0.66, -84, 1, 0), T.PanelDeep)
	stage.AnchorPoint = Vector2.new(1, 0)
	stage.Position = UDim2.fromScale(1, 0)
	stage.ClipsDescendants = true
	local render
	local fitCol = function() end

	local function count(id)
		local n = 0
		for _, x in ipairs(State.profile.inventory) do
			if x.id == id then
				n += x.qty or 1
			end
		end
		return n
	end

	-- the item on its pedestal: glow ring + the 3D weapon (or the item's icon). v0.25.106 (owner): no sunburst rays
	local function showcase(parent, def, y, size)
		local holder = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, y), Size = UDim2.fromOffset(size, size), Parent = parent })
		local tier = ItemDB.Rarity(def)
		local ring = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.86), BackgroundColor3 = tier.color:Lerp(T.PanelDeep, 0.55), Parent = holder })
		UI.Corner(ring, size)
		UI.Stroke(ring, tier.color:Lerp(Color3.new(1, 1, 1), 0.3), 4)
		New("ImageLabel", { BackgroundTransparency = 1, Image = Tex.glow, ImageColor3 = tier.color, ImageTransparency = 0.3, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = holder })
		-- v0.25.112 (owner): blades showed their pixel art here (the thin 3D katana read badly on the stage).
		-- 0.1.373 (owner: items are models now): every item is its 3D model, framed to fill the ring, drag to turn it
		local view = UI.ItemModelView(holder, def, math.floor(size * 0.86), { inspect = true, props = { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) } })
		if not view then
			local img = UI.ItemIconId(def)
			if img then
				New("ImageLabel", { BackgroundTransparency = 1, Image = img, ScaleType = Enum.ScaleType.Fit, ResampleMode = Enum.ResamplerMode.Pixelated, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.6, 0.6), Parent = holder })
			end
		end
		return holder
	end

	local function centerText(parent, text, size, color, font, y, w, h)
		return UI.Text(parent, text, size, color, font, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y), Size = UDim2.fromOffset(w, h), TextXAlignment = Enum.TextXAlignment.Center })
	end

	-- material / coin tiles in a centered row
	local function costRow(parent, y, cost)
		local mats = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y), Size = UDim2.fromOffset(300, 78), Parent = parent })
		UI.List(mats, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
		local all = true
		local order = 0
		for k, v in pairs(cost) do
			local beli = k == "beli"
			local have = beli and (State.profile.beli or 0) or count(k)
			local enough = have >= v
			all = all and enough
			order += 1
			local t = New("Frame", { Size = UDim2.fromOffset(78, 78), BackgroundColor3 = T.Panel, LayoutOrder = beli and 99 or order, Parent = mats })
			UI.Corner(t, 12)
			UI.Stroke(t, enough and T.Edge or T.Red, 3)
			local img = beli and UI.IconId("coin") or UI.ItemIconId(ItemDB.Get(k))
			if img then
				New("ImageLabel", { BackgroundTransparency = 1, Image = img, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromScale(0.72, 0.72), Position = UDim2.fromScale(0.14, 0.04), Parent = t })
			end
			UI.Text(t, beli and UI.Short(v) or (have .. "/" .. v), 14, enough and T.Text or T.Red, "Number", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, -4, 0, 16), TextXAlignment = Enum.TextXAlignment.Right })
		end
		return all
	end

	-- v0.25.106 (owner): Forge shows how far the item is up its rarity's refine track (one pip per level) and what comes
	-- at the end; at the top of the track the FORGE button becomes EVOLVE (Ascend: next rarity, refine back to +0).
	-- Everything sits in a fixed 560x600 column scaled to the stage (no overlaps on small screens); FORGE / EVOLVE play
	-- the Blacksmith cutscene (UI/ForgeScene) and the result shows after it.
	local function renderForge(p, e, def, col)
		local cur = e.refine or 0
		local canEvo, nextR, need, cost = ItemDB.AscendInfo(e)
		local cap = canEvo and need or GameConfig.Refine.Max
		local tier = ItemDB.Rarity(def)
		showcase(col, def, 100, 190)
		centerText(col, ItemDB.DisplayName(e), 24, T.Text, "Display", 202, 540, 28)
		-- refine track
		local track = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 238), Size = UDim2.fromOffset(540, 20), Parent = col })
		UI.List(track, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Center)
		local pw = math.min(30, math.floor((540 - 4 * (cap - 1)) / cap))
		for i = 1, cap do
			local pip = New("Frame", { Size = UDim2.fromOffset(pw, 18), BackgroundColor3 = i <= cur and tier.color or T.PanelDeep, LayoutOrder = i, Parent = track })
			UI.Stroke(pip, i == cur + 1 and T.Gold or T.Edge, 2)
		end
		local goal
		if canEvo then
			local to = Rarity.Get(nextR)
			goal = string.format('+%d / +%d  then EVOLVE to <font color="#%s">%s</font>', cur, need, to.color:ToHex(), string.upper(nextR))
		else
			goal = "+" .. cur .. " / +" .. cap .. (def.kind == "Weapon" and nextR and ("  •  " .. nextR) or "")
		end
		centerText(col, goal, 15, T.Text, "Bold", 264, 540, 20)

		local function play(action, payload, after)
			if busy then
				return
			end
			busy = true
			local res
			task.spawn(function()
				res = Net.Request(action, payload)
			end)
			ForgeScene.Play(stage, def, function()
				while res == nil do
					task.wait()
				end
				busy = false
				after(res)
				if stage.Parent then
					render()
				end
			end)
		end

		if canEvo and cur >= need then
			local to = Rarity.Get(nextR)
			centerText(col, string.format('<font color="#%s">%s</font>  >  <font color="#%s">%s</font>', tier.color:ToHex(), string.upper(tier.id), to.color:ToHex(), string.upper(to.id)), 28, T.Text, "Display", 300, 540, 34)
			local payOk = costRow(col, 346, cost)
			centerText(col, "Refine goes back to +0  •  ATK +" .. math.floor(GameConfig.Ascend.AtkStep * 100) .. "%  •  +1 card slot", 15, T.TextSoft, "Bold", 436, 540, 20)
			local _, vh = UI.Button(col, "🔥 EVOLVE", payOk and T.Orange or T.Grey, UDim2.fromOffset(300, 60), function()
				if not payOk then
					UI.Toast("Not enough materials", "bad")
					return
				end
				UI.Confirm("Evolve " .. ItemDB.DisplayName(e) .. " to " .. string.upper(nextR) .. "?\nIts refine goes back to +0.", function()
					play("Ascend", { uid = e.uid }, function(res)
						if res.data and res.data.result == "evolved" then
							Audio.Play("RefineSuccess")
							local ne = Formulas.FindItem(State.profile, e.uid) or e
							UI.Banner("Evolved!", ItemDB.DisplayName(ne), to.color, nextR)
						else
							UI.Toast(res.msg or "Could not evolve", "bad")
						end
					end)
				end, nil, "Evolve", "Cancel")
			end)
			vh.AnchorPoint = Vector2.new(0.5, 1)
			vh.Position = UDim2.new(0.5, 0, 1, -10)
			return
		end
		if cur >= cap then
			centerText(col, "Already at +" .. cap .. "!", 26, T.Gold, "Display", 310, 400, 34)
			return
		end
		local cls = Classes[p.class]
		local chance = math.min(1, GameConfig.Refine.Chance[cur + 1] + (cls and cls.passive and cls.passive.refineBonus or 0))
		local mat, qty, beliCost = ItemDB.RefineMaterial(cur)
		beliCost = math.ceil(beliCost * smithK) -- O3: the Rogue Smith charges more (server does the same)
		centerText(col, "+" .. cur .. "  >  +" .. (cur + 1), 30, T.Gold, "Display", 296, 300, 36)
		costRow(col, 340, { [mat] = qty, beli = beliCost })
		local barHolder = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 428), Size = UDim2.fromOffset(360, 24), Parent = col })
		local cBar = UI.Bar(barHolder, chance >= 1 and T.Green or (chance >= 0.4 and T.Gold or T.Red), UDim2.fromOffset(360, 24), "Success " .. math.floor(chance * 100) .. "%")
		cBar:Set(chance)
		local risk = cur < GameConfig.Refine.Safe and '<font color="#7CFF9B">Safe: cannot fail</font>' or (cur >= GameConfig.Refine.BreakFrom and '<font color="#FF5C6C">Risk: failure may SHATTER the item</font>' or '<font color="#FFB347">Risk: failure drops 1 level</font>')
		centerText(col, risk, 15, T.Text, "Bold", 460, 480, 20)
		local _, gh = UI.Button(col, useGuard and "🛡 Charm: ON" or "🛡 Charm: OFF", useGuard and T.Purple or T.Grey, UDim2.fromOffset(170, 56), function()
			useGuard = not useGuard
			render()
		end)
		gh.AnchorPoint = Vector2.new(1, 1)
		gh.Position = UDim2.new(0.5, -10, 1, -12)
		UI.Tooltip(gh:FindFirstChildWhichIsA("TextButton") or gh, function()
			return "Willpower Charm: a failed forge does not drop or break the item (uses one charm)", T.Purple
		end)
		local _, fh = UI.Button(col, "🔨 FORGE", T.Orange, UDim2.fromOffset(260, 60), function()
			play("Refine", { uid = e.uid, useGuard = useGuard }, function(res)
				local r = res.data and res.data.result
				if r == "success" then
					Audio.Play("RefineSuccess")
					local ne = Formulas.FindItem(State.profile, e.uid) or e
					UI.Banner("Success!", ItemDB.DisplayName(ne), T.Gold, (ne.refine or 0) >= 10 and "Mythic" or ((ne.refine or 0) >= 7 and "Legendary" or nil))
				elseif r == "fail" then
					Audio.Play("RefineFail")
					UI.Banner("Failed...", res.msg, T.Grey)
				elseif r == "broken" then
					Audio.Play("RefineBreak")
					UI.Banner("Shattered!", res.msg, T.Red)
					selected = nil
				else
					UI.Toast(res.msg or "Could not forge", "bad")
				end
			end)
		end)
		fh.AnchorPoint = Vector2.new(0, 1)
		fh.Position = UDim2.new(0.5, 0, 1, -10)
	end

	-- Insert Card: the item in the middle, a socket per card slot around it; tap "+" to choose a card that fits
	local pickingSlot
	local function renderCards(p, e, def, col)
		showcase(col, def, 260, 230)
		UI.Text(col, ItemDB.DisplayName(e), 24, T.Text, "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 392), Size = UDim2.new(1, -20, 0, 28), TextXAlignment = Enum.TextXAlignment.Center })
		local slots = def.slots or 0
		if slots == 0 then
			UI.Text(col, "This item has no card slots.", 18, T.TextSoft, "Semi", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 430), Size = UDim2.fromOffset(400, 24), TextXAlignment = Enum.TextXAlignment.Center })
			return
		end
		for k = 1, slots do
			-- sockets sit on an arc above / beside the item
			local a = math.rad(-90 + (k - (slots + 1) / 2) * 70)
			local pos = UDim2.new(0.5, math.cos(a) * 190, 0, 260 + math.sin(a) * 160)
			local cardId = e.cards and e.cards[k]
			local cdef = cardId and ItemDB.Get(cardId)
			local b = New("TextButton", { Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(92, 92), BackgroundColor3 = cdef and Color3.new(1, 1, 1) or T.Panel, Rotation = 45, Parent = col })
			UI.Corner(b, 16)
			if cdef then
				UI.RarityStyle(b, cdef.rarity, true)
			end
			UI.Stroke(b, pickingSlot == k and T.Gold or T.Edge, pickingSlot == k and 5 or 3)
			local inner = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Rotation = -45, Parent = b })
			if cdef then
				local img = UI.ItemIconId(cdef)
				if img then
					New("ImageLabel", { BackgroundTransparency = 1, Image = img, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromScale(0.75, 0.75), Position = UDim2.fromScale(0.125, 0.125), ZIndex = 4, Parent = inner })
				end
				UI.Text(col, cdef.name, 13, T.Gold, "Bold", { AnchorPoint = Vector2.new(0.5, 0), Position = pos + UDim2.fromOffset(0, 62), Size = UDim2.fromOffset(160, 16), TextXAlignment = Enum.TextXAlignment.Center })
			else
				UI.Text(inner, "+", 46, T.Text, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
				UI.Tactile(b)
				b.Activated:Connect(function()
					pickingSlot = (pickingSlot == k) and nil or k
					render()
				end)
			end
		end
		-- card picker: cards in the bag that fit this item
		if pickingSlot then
			local pick = UI.Card(stage, UDim2.new(0.42, 0, 1, -20), T.Panel)
			pick.AnchorPoint = Vector2.new(1, 0)
			pick.Position = UDim2.new(1, -10, 0, 10)
			pick.ZIndex = 30
			UI.Pad(pick, 10)
			UI.Text(pick, "PICK A CARD", 18, T.Gold, "Display", { Size = UDim2.new(1, 0, 0, 22) })
			local sc = UI.Scroll(pick, UDim2.new(1, 0, 1, -28))
			sc.Position = UDim2.fromOffset(0, 28)
			UI.List(sc, nil, 6)
			local n = 0
			for _, c in ipairs(p.inventory) do
				local cd = ItemDB.Get(c.id)
				if cd and cd.kind == "Card" and (cd.cardSlot == def.slot or cd.cardSlot == def.kind or cd.cardSlot == "Any") then
					n += 1
					local row = New("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.new(1, -8, 0, 64), Parent = sc })
					UI.Corner(row, 10)
					UI.RarityStyle(row, cd.rarity)
					UI.Tactile(row)
					local img = UI.ItemIconId(cd)
					if img then
						New("ImageLabel", { BackgroundTransparency = 1, Image = img, ScaleType = Enum.ScaleType.Fit, Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(52, 52), ZIndex = 4, Parent = row })
					end
					UI.Text(row, cd.name .. "  x" .. (c.qty or 1), 15, T.Text, "Bold", { Position = UDim2.fromOffset(64, 4), Size = UDim2.new(1, -70, 0, 20), ZIndex = 4 })
					UI.Text(row, cd.desc or "", 12, T.TextSoft, "Semi", { Position = UDim2.fromOffset(64, 24), Size = UDim2.new(1, -70, 0, 36), ZIndex = 4 })
					row.Activated:Connect(function()
						UI.Confirm("Insert " .. cd.name .. " into " .. ItemDB.DisplayName(e) .. "?\nCards cannot be taken out again.", function()
							local res = req("InsertCard", { cardUid = c.uid, targetUid = e.uid })
							if res.ok then
								Audio.Play("AnvilClang", { pitch = 1.3 })
								UI.Banner("Card inserted!", cd.name, T.Gold, cd.rarity)
							end
							pickingSlot = nil
							render()
						end, nil, "Insert", "Cancel")
					end)
				end
			end
			if n == 0 then
				UI.Text(sc, "No cards for this kind of gear in your bag. Monsters drop them now and then.", 14, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 60) })
			end
		end
	end

	-- R4 0.1.55 Enchant: re-roll the item's bonus lines (Config/Enchants); tap a line to keep it (costs LockMult x)
	local function renderEnchant(_, e, def, col)
		showcase(col, def, 100, 190)
		centerText(col, ItemDB.DisplayName(e), 24, T.Text, "Display", 202, 540, 28)
		local lines = e.ench or {}
		if lockLine and not lines[lockLine] then
			lockLine = nil
		end
		centerText(col, Enchants.LineCount(def) .. " line" .. (Enchants.LineCount(def) > 1 and "s" or "") .. " for " .. string.upper(def.rarity or "Common") .. "  •  tap a line to keep it", 14, T.TextSoft, "Bold", 236, 540, 18)
		for i = 1, Enchants.LineCount(def) do
			local l = lines[i]
			local q = l and Enchants.Quality(def, l) or 0
			local c = not l and T.TextSoft or (q >= 0.85 and T.Gold or (q >= 0.5 and T.Green or T.Text))
			local b = New("TextButton", { Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 262 + (i - 1) * 48), Size = UDim2.fromOffset(420, 42), BackgroundColor3 = T.Panel, Parent = col })
			UI.Corner(b, 10)
			UI.Stroke(b, lockLine == i and T.Gold or T.Edge, lockLine == i and 4 or 2)
			UI.Text(b, (lockLine == i and "KEEP  " or "") .. (l and Enchants.Text(l) or "(empty)"), 17, c, "Bold", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
			if l then
				UI.Tactile(b)
				b.Activated:Connect(function()
					lockLine = (lockLine == i) and nil or i
					render()
				end)
			end
		end
		local cost = Enchants.CostOf(def, lockLine ~= nil)
		cost.beli = math.ceil(cost.beli * smithK) -- O3 Rogue Smith
		local payOk = costRow(col, 412, cost)
		local _, h = UI.Button(col, "✨ ENCHANT", payOk and T.Purple or T.Grey, UDim2.fromOffset(280, 60), function()
			if busy then
				return
			end
			if not payOk then
				UI.Toast("Not enough materials", "bad")
				return
			end
			local go = function()
				busy = true
				local res = req("Enchant", { uid = e.uid, keep = lockLine })
				busy = false
				if res.ok then
					Audio.Play("AnvilClang", { pitch = 1.2 })
					local out = {}
					for _, l in ipairs(res.data and res.data.ench or {}) do
						table.insert(out, Enchants.Text(l))
					end
					UI.Banner("Enchanted!", table.concat(out, "  "), T.Purple)
				end
				render()
			end
			if #lines > 0 then
				UI.Confirm("Re-roll the enchant lines of " .. ItemDB.DisplayName(e) .. "?" .. (lockLine and "\nThe KEEP line stays." or "\nEvery line changes."), go, nil, "Enchant", "Cancel")
			else
				go()
			end
		end)
		h.AnchorPoint = Vector2.new(0.5, 1)
		h.Position = UDim2.new(0.5, 0, 1, -10)
		-- 0.1.238 Fruits v3 F5a-2: Seastone Edge (weapons only, top-right corner of the stage): Seastone Shards set into
		-- the edge, its blows always pass Logia bodies (InventoryService "SeastoneEdge")
		if def.slot == "weapon" then
			local teal = Color3.fromRGB(120, 205, 220)
			if e.seaEdge or def.seastonePierce then
				local badge = New("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(176, 44), BackgroundColor3 = T.Panel, Parent = col })
				UI.Corner(badge, 10)
				UI.Stroke(badge, teal, 2)
				UI.Text(badge, def.seastonePierce and "SEASTONE" or "SEASTONE EDGE", 14, teal, "Bold", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
			else
				local edge = FruitsCfg.Seastone.Edge
				local beli = math.ceil(edge.beli * smithK)
				local _, eh = UI.Button(col, "SEASTONE EDGE", T.Blue, UDim2.fromOffset(176, 44), function()
					if busy then
						return
					end
					if State.profile.fruit then
						UI.Toast(SN.Text("Seastone drains Cursed Fruit users: you cannot carry it"), "bad")
						return
					end
					UI.Confirm(string.format("Set a Seastone Edge on %s?\nCosts %d Seastone Shards (you have %d) + %s Doubloons.\nIts blows always pass Logia bodies (flame, smoke).\nA fruit user cannot hold it afterwards.",
						ItemDB.DisplayName(e), edge.shards, count("SeastoneShard"), UI.Short(beli)), function()
						busy = true
						local res = req("SeastoneEdge", { uid = e.uid })
						busy = false
						if res.ok then
							Audio.Play("AnvilClang", { pitch = 0.9 })
							UI.Banner("Seastone Edge!", "Its blows pass Logia bodies now", teal)
						end
						render()
					end, nil, "Set Edge", "Cancel")
				end)
				eh.AnchorPoint = Vector2.new(1, 0)
				eh.Position = UDim2.new(1, -8, 0, 8)
			end
		end
	end

	local listScroll
	render = function()
		local keepY = listScroll and listScroll.CanvasPosition.Y or 0
		clear(side)
		clear(listPane)
		clear(stage)
		local p = State.profile
		if not p then
			return
		end
		-- sidebar
		UI.List(side, nil, 10)
		-- (0.1.322, S2 QA phone check: "Insert Card" did not fit the 154 px tab in the pixel font: "Cards")
		for i, it in ipairs({ { "Forge", "🔨", "Forge" }, { "Cards", "🃏", "Cards" }, { "Enchant", "✨", "Enchant" } }) do
			local _, h = UI.Button(side, it[2] .. " " .. it[3], tab == it[1] and T.Orange or T.Grey, UDim2.new(1, -6, 0, 50), function()
				tab = it[1]
				pickingSlot = nil
				lockLine = nil
				render()
			end)
			h.LayoutOrder = i
		end
		-- gear list
		local _, eh = UI.Button(listPane, (equippedOnly and "☑" or "☐") .. " Equipped only", equippedOnly and T.Ocean or T.Grey, UDim2.new(1, 0, 0, 38), function()
			equippedOnly = not equippedOnly
			render()
		end)
		eh.Position = UDim2.fromOffset(0, 0)
		local list = UI.Scroll(listPane, UDim2.new(1, 0, 1, -48))
		list.Position = UDim2.fromOffset(0, 48)
		listScroll = list
		task.defer(function()
			list.CanvasPosition = Vector2.new(0, keepY)
		end)
		UI.List(list, nil, 8)
		New("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), Parent = list }) -- v0.25.106: tile rims were clipped
		local first
		for _, e in ipairs(p.inventory) do
			local def = ItemDB.ForEntry(e)
			local fits = def and ((tab == "Forge" and def.refinable) or (tab == "Cards" and def.slots and def.slots > 0) or (tab == "Enchant" and Enchants.Can(def)))
			if fits and (not equippedOnly or equippedUid(e.uid)) then
				first = first or e.uid
				local isSel = selected == e.uid
				local b = New("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.new(1, -10, 0, 86), Parent = list })
				UI.Corner(b, 12)
				UI.RarityStyle(b, def.rarity, isSel)
				UI.Tactile(b)
				local img = UI.ItemIconId(def)
				if img then
					New("ImageLabel", { BackgroundTransparency = 1, Image = img, ScaleType = Enum.ScaleType.Fit, Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(70, 70), ZIndex = 4, Parent = b })
				end
				UI.Text(b, ItemDB.DisplayName(e), 17, T.Text, "Display", { Position = UDim2.fromOffset(86, 6), Size = UDim2.new(1, -92, 0, 22), ZIndex = 4, TextWrapped = false })
				UI.Text(b, (def.reqLevel and ("Lv." .. def.reqLevel .. "  •  ") or "") .. (def.typeLabel or def.kind) .. (equippedUid(e.uid) and "  •  equipped" or ""), 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(86, 30), Size = UDim2.new(1, -92, 0, 16), ZIndex = 4 })
				if def.slots and def.slots > 0 then
					local dots = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(86, 54), Size = UDim2.fromOffset(120, 22), ZIndex = 4, Parent = b })
					UI.List(dots, Enum.FillDirection.Horizontal, 6)
					for k = 1, def.slots do
						local filled = e.cards and e.cards[k]
						local d = New("Frame", { Size = UDim2.fromOffset(20, 20), Rotation = 45, BackgroundColor3 = filled and T.Gold or T.PanelDeep, ZIndex = 5, Parent = dots })
						UI.Corner(d, 4)
						UI.Stroke(d, T.Edge, 2)
					end
				end
				b.Activated:Connect(function()
					selected = e.uid
					pickingSlot = nil
					lockLine = nil
					render()
				end)
			end
		end
		if not first then
			UI.Text(list, tab == "Forge" and "Nothing to forge: weapons and armor can be forged." or (tab == "Enchant" and "No gear to enchant: weapons, armor, headgear and accessories can be." or "No gear with card slots yet."), 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 50) })
		end
		local e = selected and Formulas.FindItem(p, selected)
		if not e and first then
			selected = first
			e = Formulas.FindItem(p, first)
		end
		if not e then
			return
		end
		local def = ItemDB.ForEntry(e)
		-- a 560x600 design column scaled to fit the stage (the window's own UIScale measured with a 100-px probe)
		local col = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(560, 600), Parent = stage })
		local colScale = New("UIScale", { Parent = col })
		fitCol = function()
			local probe = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(100, 100), Parent = stage })
			local anc = probe.AbsoluteSize.X / 100
			probe:Destroy()
			local s = stage.AbsoluteSize
			if anc > 0 and s.X > 0 and s.Y > 0 then
				colScale.Scale = math.min(s.X / anc / 580, s.Y / anc / 612, 1.3)
			end
		end
		pcall(fitCol)
		if tab == "Forge" then
			renderForge(p, e, def, col)
		elseif tab == "Enchant" then
			renderEnchant(p, e, def, col)
		else
			renderCards(p, e, def, col)
		end
	end
	render()
	onProfile(win, function()
		if not busy then
			render()
		end
	end)
	win.resized.Event:Connect(render)
	stage:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		pcall(fitCol)
	end)
end

-- ===================== SHOP =====================
-- v0.25.42 (owner reference "SHOP" board): one item card for the Shop, a player's stall and the stall setup:
-- rarity tile, icon, name, quantity badge, a price (or a price box) and a row of buttons along the bottom
local function shopGrid(parent, size)
	local grid = UI.Scroll(parent, size)
	New("UIGridLayout", { CellSize = UDim2.fromOffset(150, 214), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = grid })
	New("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = grid })
	return grid
end
local function byRarity(list, defOf)
	table.sort(list, function(x, y)
		local rx, ry = ItemDB.Rarity(defOf(x)).rank, ItemDB.Rarity(defOf(y)).rank
		if rx ~= ry then
			return rx > ry
		end
		return (x.i or 0) < (y.i or 0)
	end)
	return list
end
-- o = { def, entry?, order, qty?, price? (text), priceBox? (default text), buttons = { { label, color, fn }, ... } }
-- returns the card and the price TextBox (when asked for one)
local function shopCard(parent, o)
	local def = o.def
	local card = New("Frame", { LayoutOrder = o.order or 0, Parent = parent })
	UI.Corner(card, 12)
	UI.RarityStyle(card, def.rarity)
	if def.kind == "Fruit" then
		UI.FruitFx(card, def.fruit, 4)
	end
	-- 0.1.373 (owner): shop goods are their 3D models too (turn while pointed at, or always with Item Spin = All)
	local pic = UI.ItemPicture(card, def, 88, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), ZIndex = 4 }, { host = card })
	if not pic then
		UI.Text(card, def.icon or kindIcon[def.kind] or "❔", 44, T.Text, "Display", { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 70), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
	end
	if o.qty and o.qty > 1 then
		UI.Text(card, "x" .. o.qty, 14, T.Text, "Number", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 4), Size = UDim2.fromOffset(60, 16), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })
	end
	local nm = UI.Text(card, o.entry and ItemDB.DisplayName(o.entry) or def.name, 15, T.Text, "Semi", { Position = UDim2.fromOffset(6, 94), Size = UDim2.new(1, -12, 0, 36), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 4 })
	UI.RarityText(nm, def.rarity)
	local box
	if o.priceBox then
		box = New("TextBox", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 132), Size = UDim2.new(1, -20, 0, 28), PlaceholderText = "Price", Text = o.priceBox, FontFace = UI.Fonts.Number, TextSize = 16, TextColor3 = T.Gold, BackgroundColor3 = T.PanelDeep, ZIndex = 5, Parent = card })
		UI.Corner(box, 6)
		UI.Stroke(box, T.Edge, 2)
		box:GetPropertyChangedSignal("Text"):Connect(function()
			local digits = box.Text:gsub("%D", "")
			if digits ~= box.Text then
				box.Text = digits
			end
		end)
	elseif o.price then
		UI.Text(card, o.price, 15, T.Gold, "Number", { Position = UDim2.fromOffset(6, 134), Size = UDim2.new(1, -12, 0, 22), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
	end
	local row = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -16, 0, 38), ZIndex = 4, Parent = card })
	UI.List(row, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center)
	local n = #(o.buttons or {})
	local btns = {}
	-- 0.1.301 UI polish: one label size for the whole row (SELL 1 was tiny next to a huge ALL), and a bulk button that
	-- repeats the main one's colour turns secondary (one loud button per card; Refused = danger keeps its colour)
	-- each button is as wide as its label needs (STORE | ALL), and the text cap is the one the tightest label fits
	local lens, total = {}, 0
	for i, bt in ipairs(o.buttons or {}) do
		lens[i] = math.max(utf8.len(bt[1]) or #bt[1], 3)
		total += lens[i]
	end
	local cap = 22
	for i in ipairs(o.buttons or {}) do
		cap = math.min(cap, UI.RowTextMax({ string.rep("x", lens[i]) }, 134 * lens[i] / total - 3 - 16, 22))
	end
	local first = o.buttons and o.buttons[1] and o.buttons[1][2]
	for i, bt in ipairs(o.buttons or {}) do
		local color = bt[2]
		if i > 1 and color == first and color ~= T.Red then
			color = "secondary"
		end
		local b = UI.Button(row, bt[1], color, UDim2.new(lens[i] / total, n > 1 and -3 or 0, 1, 0), bt[3])
		UI.ButtonTextMax(b, cap)
		table.insert(btns, b)
	end
	UI.Tooltip(card, function()
		return "<b>" .. def.name .. "</b>  " .. string.upper(ItemDB.Rarity(def).id) .. (def.desc and ("\n" .. def.desc) or ""), ItemDB.Rarity(def).color
	end)
	return card, box, btns
end

function Panels.Shop()
	-- grid of item cards (icon, name, price, BUY, and a bulk button beside it for stackable things), rarest first
	local win = UI.Window("Shop", "Shop", UDim2.fromOffset(820, 600), T.Green, "🛍️")
	local grid = shopGrid(win.body)
	local items = {}
	for i, id in ipairs(ItemDB.Shop) do
		local def = ItemDB.Get(id)
		if def then
			table.insert(items, { def = def, i = i })
		end
	end
	-- U4 Island Affinity (server AffinityService, attributes OnIsland / IslandTier / IslandMult): a Trusted island's
	-- shop shows its secret stock (ShopBuy checks it again), a Friendly one sells 15% cheaper
	local lp = game:GetService("Players").LocalPlayer
	local here = lp:GetAttribute("OnIsland")
	local secretN = 0
	if here and (lp:GetAttribute("IslandTier") or 0) >= 2 then
		for _, id in ipairs(AffinityCfg.SecretList(here)) do
			local def = ItemDB.Get(id)
			if def and not table.find(ItemDB.Shop, id) then
				table.insert(items, { def = def, i = 1000 + secretN })
				secretN += 1
			end
		end
	end
	byRarity(items, function(x)
		return x.def
	end)
	local buys = {} -- { button, cost }
	-- remake R6 L2: the townsfolk's view of you sets the price (server RepService.Price, attribute ShopMult)
	local pm = lp:GetAttribute("ShopMult") or 1
	local im = lp:GetAttribute("IslandMult") or 1 -- (same order of math as the server: price x island, then x townsfolk)
	local function unit(def)
		return math.max(1, math.ceil(((def.price or 0) * im) * pm))
	end
	local isl = here and Islands.ById[here]
	if im < 1 and isl then
		UI.Toast(isl.name .. " counts you a friend: " .. math.floor((1 - im) * 100 + 0.5) .. "% off here", "good")
	end
	if secretN > 0 and isl then
		UI.Toast("Trusted on " .. isl.name .. ": the shopkeeper shows you " .. secretN .. " pieces from under the counter", "good")
	end
	if pm < 1 then
		UI.Toast("The townsfolk like you: " .. math.floor((1 - pm) * 100 + 0.5) .. "% off", "good")
	elseif pm > 1 then
		UI.Toast("The shopkeeper eyes you warily: prices +" .. math.floor((pm - 1) * 100 + 0.5) .. "%", "bad")
	end
	-- 0.1.437 (owner): no weapons or styles in the General Store any more; the Mystery Blade moved to the Loguetown
	-- sword shop (Panels.BladeShop), the styles' weapons come from the style trainers (Config/Styles)
	for order, it in ipairs(items) do
		local def, id = it.def, it.def.id
		local gems = it.i >= 1000 and AffinityCfg.SecretGems[id] -- U5: a secret piece sold for Gems (the Echo Conch)
		if gems then
			shopCard(grid, { def = def, order = order, price = PearlsCfg.Icon .. " " .. gems, buttons = { { "BUY", T.Purple, function()
				req("ShopBuy", { id = id, qty = 1 }, "Purchase")
			end } } })
			continue
		end
		-- ammo comes in handfuls
		local q1, q2 = 1, 10
		if def.kind == "Ammo" then
			q1, q2 = 20, 99
		end
		local buttons = { { "BUY", T.Green, function()
			req("ShopBuy", { id = id, qty = q1 }, "Purchase")
		end } }
		if def.stack then
			table.insert(buttons, { "x" .. q2, "secondary", function()
				req("ShopBuy", { id = id, qty = q2 }, "Purchase")
			end })
		end
		local _, _, btns = shopCard(grid, { def = def, order = order, qty = q1 > 1 and q1 or nil, price = COIN .. " " .. UI.Format(unit(def) * q1), buttons = buttons }) -- ammo: BUY = one handful (badge xN)
		table.insert(buys, { btns[1], unit(def) * q1 })
		if btns[2] then
			table.insert(buys, { btns[2], unit(def) * q2, "secondary" }) -- 0.1.150: one primary per card (BUY), the bulk buy is secondary
		end
	end
	-- v0.25.43 (owner): buy buttons are green when you can afford them, red when you can't
	local function recolor()
		local have = State.profile and State.profile.beli or 0
		for _, b in ipairs(buys) do
			UI.SetButtonColor(b[1], have >= b[2] and (b[3] or T.Green) or T.Red)
		end
	end
	recolor()
	onProfile(win, recolor)
end

function Panels.BladeOffer()
	local res = req("BladeLook")
	local def = res.ok and res.data and ItemDB.Get(res.data.id)
	if not def then
		return
	end
	require(script.Parent.ItemReveal).Play(def) -- famous (Rare+) blades get the full reveal first
	local win = UI.Window("BladeOffer", "Blade Merchant", UDim2.fromOffset(460, 520), ItemDB.Rarity(def).color, "⚔️")
	UI.List(win.body, nil, 8, Enum.HorizontalAlignment.Center)
	local stage = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.fromOffset(260, 220), LayoutOrder = 1, Parent = win.body })
	UI.Corner(stage, 12)
	UI.RarityStyle(stage, def.rarity)
	local vp = UI.WeaponView(stage, def, 220, true)
	if vp then
		vp.AnchorPoint = Vector2.new(0.5, 0.5)
		vp.Position = UDim2.fromScale(0.5, 0.5)
	end
	local nm = UI.Text(win.body, def.name, 22, T.Text, "Display", { Size = UDim2.new(1, 0, 0, 28), TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2 })
	UI.RarityText(nm, def.rarity)
	local lean = Formulas.StatLine(def)
	UI.Text(win.body, string.format("%s  •  ATK %d  •  %s\nCard slots %d  •  Needs Lv.%d", def.typeLabel or "Sword", def.atk, lean, def.slots or 0, def.reqLevel or 1), 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 40), TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 3 })
	UI.Text(win.body, COIN .. " " .. UI.Format(def.price), 20, T.Gold, "Number", { Size = UDim2.new(1, 0, 0, 26), TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 4 })
	local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -40, 0, 50), LayoutOrder = 5, Parent = win.body })
	UI.List(row, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
	local have = State.profile and State.profile.beli or 0
	UI.Button(row, "BUY", have >= def.price and T.Green or T.Red, UDim2.fromOffset(170, 48), function()
		if req("BladeBuy", nil, "Purchase").ok then
			win:Destroy()
		end
	end)
	UI.Button(row, "PASS", T.Panel, UDim2.fromOffset(170, 48), function()
		req("BladePass")
		win:Destroy()
	end)
end

-- 0.1.437 (owner): the Loguetown sword shop, the only place that sells the Mystery Blade (server BladeLook / BladeBuy
-- check you stand by its keeper, role "BladeShop")
function Panels.BladeShop()
	local StyleCfg = require(Shared.Config.Styles)
	local keeper = StyleCfg.BladeShop
	local win = UI.Window("BladeShop", keeper.name .. " - " .. keeper.sub, UDim2.fromOffset(540, 400), T.Gold, "⚔️")
	UI.List(win.body, nil, 8)
	UI.Text(win.body, keeper.line, 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 58), LayoutOrder = 1 })
	local grid = shopGrid(win.body, UDim2.new(1, 0, 0, 250))
	grid.LayoutOrder = 2
	-- v0.25.123 (owner): the blade merchant shows one random blade for a fee; BUY or PASS without knowing its tier
	local fee = GameConfig.BladeRoll.Fee
	local _, _, lookBtns = shopCard(grid, { def = { id = "MysteryBlade", name = "Mystery Blade", kind = "Weapon", weaponType = "Sword", grade = "Keen", rarity = "Common", desc = "Pay to see one blade from the shop's chest. Most are plain good steel, a few are famous. Can you tell which?" }, order = 0, price = COIN .. " " .. UI.Format(fee), buttons = { { "LOOK", T.Gold, function()
		Panels.BladeOffer()
	end } } })
	local function recolor()
		local have = State.profile and State.profile.beli or 0
		UI.SetButtonColor(lookBtns[1], have >= fee and T.Gold or T.Red)
	end
	recolor()
	onProfile(win, recolor)
end

-- 0.1.437 (owner): a style trainer (role "Trainer", Config/Styles). Talking teaches the style (its Arts open) and hands
-- over the style's weapon once; server StyleService "LearnStyle".
function Panels.Trainer(args)
	local StyleCfg = require(Shared.Config.Styles)
	local id = args and args.style
	local st, tr = StyleCfg.List[id or ""], StyleCfg.Trainers[id or ""]
	if not st or not tr then
		return
	end
	local def = ItemDB.Get(st.item)
	local win = UI.Window("Trainer", tr.name, UDim2.fromOffset(520, 560), T.Orange, st.icon)
	if not StyleCfg.Learned(State.profile, id) then
		Audio.Play2D("Voice_" .. id) -- 0.1.446: the trainer greets you out loud (ElevenLabs line = tr.lines.greet)
	end
	local body = win.body
	local function render()
		local p = State.profile
		clear(body)
		UI.List(body, nil, 8, Enum.HorizontalAlignment.Center)
		UI.Text(body, string.upper(tr.sub), 14, T.Value, "Display", { Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 1 })
		local learned = StyleCfg.Learned(p, id)
		local gifted = p and type(p.styleGifts) == "table" and p.styleGifts[id] == true
		local line, label
		if not learned then
			line, label = tr.lines.greet, "LEARN " .. string.upper(st.name)
		elseif def and not gifted and type(p and p.styles) == "table" then
			line, label = tr.lines.gift, "TAKE " .. string.upper(def.name)
		else
			line = tr.lines.done
		end
		UI.Text(body, line, 15, T.TextSoft, "Semi", { Size = UDim2.new(1, -16, 0, 64), TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2 })
		local stage = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.fromOffset(220, 190), LayoutOrder = 3, Parent = body })
		UI.Corner(stage, 8)
		if def then
			local vp = UI.WeaponView(stage, def, 190, true)
			if vp then
				vp.AnchorPoint = Vector2.new(0.5, 0.5)
				vp.Position = UDim2.fromScale(0.5, 0.5)
			end
		end
		UI.Text(body, st.name .. (def and ("  •  " .. def.name) or ""), 16, T.Text, "Display", { Size = UDim2.new(1, 0, 0, 24), TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 4 })
		UI.Text(body, learned and "You know this style: its Arts skills are open in the Skills window." or "Learning opens this style's Arts skills.", 13, learned and T.Green or T.TextSoft, "Semi", { Size = UDim2.new(1, -16, 0, 34), TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 5 })
		if label then
			local _, h = UI.Button(body, label, "primary", UDim2.fromOffset(300, 50), function()
				if req("LearnStyle", { style = id }).ok then
					UI.Toast(tr.lines.teach, "good")
				end
			end)
			h.LayoutOrder = 6
		end
	end
	render()
	onProfile(win, render)
end

-- O3 (0.1.147-remake): a faction shop (Config/FactionShops): Rumhold's Black Market, Bastion Rock's Navy Commissary.
-- Same cards as the General Store; the price follows your standing with the shop's faction (server FactionBuy).
local TIER_NAMES = { [2] = "Honored", [1] = "Friendly", [0] = "Neutral", [-1] = "Hostile", [-2] = "Hated" }
-- 0.1.158 (S2 bug): the panel follows RepTier_<faction> live (attribute set by RepService.Refresh), no polling
local function onTier(win, faction, fn)
	local lp = game:GetService("Players").LocalPlayer
	local conn = lp:GetAttributeChangedSignal("RepTier_" .. faction):Connect(fn)
	win.frame.Destroying:Connect(function()
		conn:Disconnect()
	end)
end
-- the standing tag at the top of a faction window: "Pirates: Friendly  -7%"
local function tierTag(parent, faction, tier, note)
	local good = tier > 0
	local color = tier == 0 and T.TextBody or (good and T.Positive or T.Red)
	return UI.Label(parent, faction .. "s: " .. (TIER_NAMES[tier] or "?") .. (note and ("   " .. note) or ""), "Label", { Name = "TierTag", Size = UDim2.new(1, 0, 0, 26), TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left })
end
local function tierNote(k)
	if not k then
		return "refused"
	end
	if k == 1 then
		return "normal prices"
	end
	return k < 1 and ("prices -" .. math.floor((1 - k) * 100 + 0.5) .. "%") or ("prices +" .. math.floor((k - 1) * 100 + 0.5) .. "%")
end

function Panels.FactionShop(args)
	local shopId = type(args) == "table" and args.panel
	local shop = FactionShops.Shops[shopId or ""]
	if not shop then
		return
	end
	local lp = game:GetService("Players").LocalPlayer
	local win = UI.Window("Shop", shop.name, UDim2.fromOffset(820, 600), shop.color, shop.icon)
	local items = {}
	for i, id in ipairs(FactionShops.Stock(shopId, ItemDB.Shop)) do
		local def = ItemDB.Get(id)
		if def then
			table.insert(items, { def = def, i = i })
		end
	end
	byRarity(items, function(x)
		return x.def
	end)
	local buys = {}
	local function recolor()
		local have = State.profile and State.profile.beli or 0
		for _, b in ipairs(buys) do
			UI.SetButtonColor(b[1], have >= b[2] and (b[3] or T.Green) or T.Red)
		end
	end
	local shown
	local function fill()
		local tier = lp:GetAttribute("RepTier_" .. shop.faction) or 0
		if tier == shown then
			return
		end
		local k = FactionShops.Mult(shopId, tier) -- 0.1.465: the Black Market (open) prices Hated as Hostile
		if shown ~= nil or (k and k ~= 1) then
			UI.Toast(shop.faction .. "s: " .. (TIER_NAMES[tier] or "?") .. " - " .. tierNote(k), (k and k < 1) and "good" or (k == 1 and "info" or "bad"))
		end
		shown = tier
		for _, c in ipairs(win.body:GetChildren()) do
			c:Destroy()
		end
		buys = {}
		tierTag(win.body, shop.faction, tier, tierNote(k))
		local grid = shopGrid(win.body, UDim2.new(1, 0, 1, -30))
		grid.Position = UDim2.fromOffset(0, 30)
		for order, it in ipairs(items) do
			local def, id = it.def, it.def.id
			local unit = FactionShops.Unit(shopId, def, tier)
			local q1, q2 = 1, 10
			if def.kind == "Ammo" then
				q1, q2 = 20, 99
			end
			local buttons = { { "BUY", T.Green, function()
				req("FactionBuy", { shop = shopId, id = id, qty = q1 }, "Purchase")
			end } }
			if def.stack then
				table.insert(buttons, { "x" .. q2, T.Green, function()
					req("FactionBuy", { shop = shopId, id = id, qty = q2 }, "Purchase")
				end })
			end
			local deal = (shop.mult[id] or 1) < 1 and " ★" or ""
			local price = unit and (COIN .. " " .. UI.Format(unit * q1) .. deal) or "Refused"
			local _, _, btns = shopCard(grid, { def = def, order = order, qty = q1 > 1 and q1 or nil, price = price, buttons = buttons })
			local big = math.huge -- refused (Hated): every button stays red
			table.insert(buys, { btns[1], unit and unit * q1 or big })
			if btns[2] then
				table.insert(buys, { btns[2], unit and unit * q2 or big, "secondary" }) -- 0.1.301: bulk buy secondary, like the Shop
			end
		end
		recolor()
	end
	fill()
	onProfile(win, recolor)
	onTier(win, shop.faction, fill)
end
Panels.BlackMarket = Panels.FactionShop
Panels.Commissary = Panels.FactionShop

-- O3: the Fence (Rumhold) buys plunder from your bag (FactionShops.Fence.goods) above the town rate
function Panels.Fence()
	local lp = game:GetService("Players").LocalPlayer
	local faction = FactionShops.Fence.faction
	local win = UI.Window("Fence", "The Fence", UDim2.fromOffset(820, 600), T.Gold, "💰")
	local shown
	local function fill()
		local tier = lp:GetAttribute("RepTier_" .. faction) or 0
		local rate = FactionShops.Fence.rate[tier]
		if shown ~= nil and tier ~= shown then
			UI.Toast(faction .. "s: " .. (TIER_NAMES[tier] or "?") .. " - the Fence " .. (rate and ("pays " .. math.floor(rate * 100 + 0.5) .. "%") or "refuses you"), (rate and tier > shown) and "good" or "bad")
		end
		shown = tier
		for _, c in ipairs(win.body:GetChildren()) do
			c:Destroy()
		end
		tierTag(win.body, faction, tier, rate and ("pays " .. math.floor(rate * 100 + 0.5) .. "% (a town shop pays 50%)") or "refused")
		local grid = shopGrid(win.body, UDim2.new(1, 0, 1, -30))
		grid.Position = UDim2.fromOffset(0, 30)
		local n = 0
		for _, e in ipairs(State.profile and State.profile.inventory or {}) do
			local def = ItemDB.Get(e.id)
			local plunder = def and table.find(FactionShops.Fence.goods, def.id)
			if plunder then
				local unit = FactionShops.FenceUnit(def, tier)
				n += 1
				local qty = e.qty or 1
				local buttons = { { qty > 1 and "SELL" or "SELL 1", unit and T.Gold or T.Red, function()
					req("FenceSell", { uid = e.uid, qty = 1 }, "Coin")
				end } }
				if qty > 1 then
					table.insert(buttons, { "ALL", unit and T.Gold or T.Red, function()
						req("FenceSell", { uid = e.uid, qty = qty }, "Coin")
					end })
				end
				shopCard(grid, { def = def, order = n, qty = qty > 1 and qty or nil, price = unit and (COIN .. " " .. UI.Format(unit) .. " each") or "Refused", buttons = buttons })
			end
		end
		if n == 0 then
			UI.Text(win.body, "\"Nothing I want. Bring me plunder: purses, posters, badges, maps, ingots, tidecore...\"", 18, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 60), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Position = UDim2.fromOffset(0, 40) })
		end
	end
	fill()
	onProfile(win, fill)
	onTier(win, faction, fill)
end

-- ===================== TREASURE CHEST (0.1.281, Ship Home H3) =====================
-- the Treasure Chest in your ship's Captain's Cabin (ShipHomeService): your bag on the left, the chest on the right,
-- coins on top. Opened by the server from the chest prompt (OpenPanel ShipChest { slot, name })
-- 0.1.281 Ship Home H3 Treasure Chest / 0.1.283 H4 Cargo Hold: bag on the left, the ship's store on the right.
-- The hold has three shelves (ItemDB.HoldCategory, GameConfig.ShipHome.Hold stacks each) picked with tabs.
local HOLD_TABS = {
	{ "food", "🍖", "Provisions", "Food and cooking ingredients: the ship's larder. Your crew eats one cooked dish a day from here (more stars = more morale); raw food waits for the Galley Stove." },
	{ "powder", "🛢️", "Powder & Shot", "Gunpowder, ammo and bombs. Chain / Bomb Shot take Gunpowder from here before your bag." },
	{ "arms", "⚔️", "Arms", "Spare weapons, kept below deck." },
}
local holdTab = "food"
local function shipStore(args, hold)
	args = type(args) == "table" and args or {}
	local key = tostring(args.slot or 1)
	-- 0.1.287 N5: the Larder (args.larder) = the Provisions shelf alone, opened anywhere aboard from the morale bar
	local larder = hold and args.larder == true
	local win = hold and UI.Window("ShipHold", larder and "Larder" or "Cargo Hold", UDim2.fromOffset(1000, 640), T.Gold, larder and "🍖" or "📦")
		or UI.Window("ShipChest", "Treasure Chest", UDim2.fromOffset(1000, 640), T.Gold, "💰")
	local HC = GameConfig.ShipHome
	local store, take = hold and "HoldStore" or "ChestStore", hold and "HoldTake" or "ChestTake"
	if larder then
		holdTab = "food"
	end
	local function move(action, uid, qty)
		req(action, { uid = uid, qty = qty, larder = larder or nil })
	end
	local function fill()
		clear(win.body)
		local p = State.profile or {}
		local all = hold and p.shipHolds or p.shipChests
		local chest = (type(all) == "table" and all[key]) or { beli = 0, items = {} }
		local items = type(chest.items) == "table" and chest.items or {}
		local top = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, 0, 0, 52), Parent = win.body })
		UI.Corner(top, 10)
		local tabInfo
		if hold then
			-- shelf tabs with their fill
			local used = {}
			for _, e in ipairs(items) do
				local c = ItemDB.HoldCategory(e.id)
				if c then
					used[c] = (used[c] or 0) + 1
				end
			end
			local tabs = {}
			for _, t in ipairs(HOLD_TABS) do
				if not larder or t[1] == "food" then
					table.insert(tabs, { t[1], t[2], t[3] .. " " .. (used[t[1]] or 0) .. "/" .. (HC.Hold[t[1]] or 0) })
				end
				if t[1] == holdTab then
					tabInfo = t
				end
			end
			local bar = UI.TabBar(top, tabs, holdTab, function(id)
				holdTab = id
				fill()
			end, 38)
			bar.Position = UDim2.fromOffset(8, 4)
		else
			-- coins row
			UI.Text(top, COIN .. " Chest " .. UI.Format(chest.beli or 0) .. "    •    Bag " .. UI.Format(p.beli or 0), 18, T.Gold, "Number",
				{ Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -420, 1, 0), TextXAlignment = Enum.TextXAlignment.Left })
			local btns = {
				{ "STORE 1K", T.Gold, function()
					req("ChestCoins", { amount = math.min(1000, p.beli or 0) }, "Coin")
				end },
				{ "STORE ALL", T.Gold, function()
					req("ChestCoins", { amount = p.beli or 0 }, "Coin")
				end },
				{ "TAKE ALL", T.Green, function()
					req("ChestCoins", { amount = -(chest.beli or 0) }, "Coin")
				end },
			}
			for i, b in ipairs(btns) do
				local bb, h = UI.Button(top, b[1], b[2], UDim2.fromOffset(126, 38), b[3])
				UI.ButtonTextMax(bb, 13) -- 0.1.301: one label size for the three coin buttons
				h.AnchorPoint = Vector2.new(1, 0.5)
				h.Position = UDim2.new(1, -8 - (#btns - i) * 132, 0.5, 0)
			end
		end
		local function fits(e)
			return not hold or ItemDB.HoldCategory(e.id) == holdTab
		end
		-- two halves: bag | store
		local function half(x, title)
			local col = New("Frame", { BackgroundTransparency = 1, Position = UDim2.new(x, x > 0 and 6 or 0, 0, 60), Size = UDim2.new(0.5, -6, 1, -60), Parent = win.body })
			UI.Text(col, title, 17, T.Text, "Display", { Size = UDim2.new(1, 0, 0, 26), TextXAlignment = Enum.TextXAlignment.Center })
			local grid = shopGrid(col, UDim2.new(1, 0, 1, -30))
			grid.Position = UDim2.fromOffset(0, 30)
			return grid
		end
		local bagGrid = half(0, "Your Bag")
		local storeTitle = hold and (tabInfo and tabInfo[3] or "Hold") or ("Chest " .. #items .. " / " .. HC.ChestStacks)
		local chestGrid = half(0.5, (args.name and (args.name .. ": ") or "") .. storeTitle)
		local n = 0
		for _, e in ipairs(p.inventory or {}) do
			local def = ItemDB.ForEntry(e)
			if def and not equippedUid(e.uid) and fits(e) then
				n += 1
				local qty = e.qty or 1
				local buttons = { { "STORE", T.Gold, function()
					move(store, e.uid, 1)
				end } }
				if qty > 1 then
					table.insert(buttons, { "ALL", T.Gold, function()
						move(store, e.uid, qty)
					end })
				end
				shopCard(bagGrid, { def = def, entry = e, order = n, qty = qty > 1 and qty or nil, buttons = buttons })
			end
		end
		if n == 0 and hold then
			UI.Text(bagGrid, "Nothing for this shelf in your bag.", 15, T.TextSoft, "Semi",
				{ Size = UDim2.new(1, -20, 0, 60), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true })
		end
		local shown = 0
		for i, e in ipairs(items) do
			local def = ItemDB.ForEntry(e)
			if def and fits(e) then
				shown += 1
				local qty = e.qty or 1
				local buttons = { { "TAKE", T.Green, function()
					move(take, e.uid, 1)
				end } }
				if qty > 1 then
					table.insert(buttons, { "ALL", T.Green, function()
						move(take, e.uid, qty)
					end })
				end
				shopCard(chestGrid, { def = def, entry = e, order = i, qty = qty > 1 and qty or nil, buttons = buttons })
			end
		end
		if shown == 0 then
			local hint = hold and (tabInfo and tabInfo[4] or "") or "Empty. Treasure kept here stays with this ship; if she sinks, about a third of it floats away in crates."
			UI.Text(chestGrid, hint, 15, T.TextSoft, "Semi", { Size = UDim2.new(1, -20, 0, 80), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true })
		end
	end
	fill()
	onProfile(win, fill)
end

function Panels.ShipChest(args)
	shipStore(args, false)
end

function Panels.ShipHold(args)
	shipStore(args, true)
end

-- ===================== TAVERN =====================
-- v0.25.142 (owner): crew are recruited, not bought. The Tavern Keeper shows your crew; sailors walking around the
-- tavern are talked to one by one (Panels.Recruit, opened by the server when you press T on one).
local Recruits = require(Shared.Config.Recruits)

local function wantText(w)
	if w.kind == "coin" then
		return COIN .. " " .. UI.Format(w.amount)
	end
	local def = ItemDB.Get(w.id)
	return w.qty .. "x " .. (def and def.name or w.id)
end

local function canGive(w)
	local p = State.profile
	if w.kind == "coin" then
		return (p.beli or 0) >= w.amount
	end
	local n = 0
	for _, e in ipairs(p.inventory or {}) do
		if e.id == w.id then
			n += e.qty or 1
		end
	end
	return n >= w.qty
end

-- "New sailors in 7:32" (Config/Recruits Rotate, server clock), kept ticking while the label lives
local function rotateClock(label)
	task.spawn(function()
		while label.Parent do
			local s = math.floor(Recruits.NextIn(workspace:GetServerTimeNow()))
			label.Text = string.format("New sailors arrive in %d:%02d", s // 60, s % 60)
			task.wait(1)
		end
	end)
end

local function stars(n)
	return string.rep("★", n or 1)
end

-- one crew row: tier-colored name, job + stats, buttons on the right
local function crewRow(parent, order, r, buttons)
	local prof = Recruits.Professions[r.prof] or {}
	local tier = Recruits.Tier(r)
	local row = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, -8, 0, 58), LayoutOrder = order, Parent = parent })
	UI.Corner(row, 8)
	New("Frame", { BackgroundColor3 = tier.color, BorderSizePixel = 0, Size = UDim2.new(0, 6, 1, 0), Parent = row })
	local bw = #buttons * 128
	UI.Text(row, (prof.icon or "") .. " " .. r.name, 16, tier.color, "Display", { Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -24 - bw, 0, 22), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	UI.Text(row, stars(r.stars) .. " " .. tier.name .. "  •  " .. (prof.name or "") .. "  •  Skill " .. (r.skill or 100) .. "%  •  " .. Recruits.EffectText(r), 13, T.TextSoft, "Semi",
		{ Position = UDim2.fromOffset(16, 32), Size = UDim2.new(1, -24 - bw, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	for i, b in ipairs(buttons) do
		local _, h = UI.Button(row, b[1], b[2], UDim2.fromOffset(120, 40), b[3])
		h.AnchorPoint = Vector2.new(1, 0.5)
		h.Position = UDim2.new(1, -8 - (#buttons - i) * 128, 0.5, 0)
	end
	return row
end

function Panels.Tavern()
	UI.CloseWindow("Tavern")
	local win = UI.Window("Tavern", "Tavern", UDim2.fromOffset(680, 560), T.Red, "🍺")
	local p = State.profile
	local design = p.ships[p.activeShip] or p.ships[1]
	local st = ShipStats.Compute(design, p.crew)
	UI.List(win.body, nil, 8)
	UI.Section(win.body, "🧑‍✈️", "Your Crew", T.Red, (p.crew or 0) .. " / " .. st.crewCap .. " bunks").LayoutOrder = 1
	local list = p.recruits or {}
	local b = Recruits.Bonus(list)
	UI.Text(win.body, string.format("Crew bonus:  reload -%d%%   speed +%d%%   hull +%.1f%%/s   heal +%.1f%%/s", b.reload * 100, b.speed * 100, b.repair * 100, b.heal * 100),
		14, Color3.fromRGB(150, 230, 150), "Semi", { Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 2 })
	local clock = UI.Text(win.body, "", 14, T.Gold, "Semi", { Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 3 })
	rotateClock(clock)
	local scroll = UI.Scroll(win.body, UDim2.new(1, 0, 1, -130))
	scroll.LayoutOrder = 4
	UI.List(scroll, nil, 6)
	local function reopen()
		win:Destroy()
		Panels.Tavern()
	end
	for i, r in ipairs(list) do
		crewRow(scroll, i, r, {
			{ "CONTRACT", "secondary", function()
				if req("MakeContract", { seed = r.seed }).ok then
					reopen()
				end
			end },
			{ "DISMISS", T.Red, function()
				if req("DismissRecruit", { seed = r.seed }).ok then
					reopen()
				end
			end },
		})
	end
	if #list == 0 then
		UI.Text(scroll, "No one yet. Sailors looking for a ship hang around this tavern: walk up to one and press T.", 15, T.TextSoft, "Semi",
			{ Size = UDim2.new(1, -8, 0, 44), LayoutOrder = 500, TextWrapped = true })
	end
	-- Crew Contracts in your bag (bought in a stall, or your own): sign one to take that sailor on
	local n = 0
	for _, e in ipairs(p.inventory or {}) do
		if e.id == "CrewContract" and type(e.recruit) == "table" and Recruits.ValidRecord(e.recruit) then
			n += 1
			if n == 1 then
				UI.Text(scroll, "📜 Contracts in your bag", 15, T.Gold, "Display", { Size = UDim2.new(1, -8, 0, 26), LayoutOrder = 600 })
			end
			crewRow(scroll, 600 + n, e.recruit, {
				{ "SIGN", T.Green, function()
					if req("SignContract", { uid = e.uid }).ok then
						reopen()
					end
				end },
			})
		end
	end
	UI.Text(scroll, "CONTRACT turns a sailor into a Crew Contract item you can sell in a stall. Whoever signs it gets them, stats and all.",
		12, T.TextSoft, "Semi", { Size = UDim2.new(1, -8, 0, 34), LayoutOrder = 900, TextWrapped = true })
end

-- one sailor: who they are, their tier, job, stats and what they want (args from the server's OpenPanel push)
function Panels.Recruit(c)
	if type(c) ~= "table" or not c.key then
		return
	end
	local prof = Recruits.Professions[c.prof] or {}
	local tier = Recruits.Tier(c)
	UI.CloseWindow("Recruit") -- talking to the next sailor replaces the card
	-- v0.25.148 (owner: the name overflowed the title plaque): short title, the name lives in the card
	local win = UI.Window("Recruit", "Recruit", UDim2.fromOffset(640, 470), T.Red, prof.icon or "🍺")
	-- left: the sailor on a tier-colored stage with a tier ribbon
	-- v0.25.149 (owner: not a black box): white base so the tier gradient shows, pixel sparks + a halftone burst in the tier color
	local stage = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(220, 330), ClipsDescendants = true, Parent = win.body })
	UI.Corner(stage, 12)
	UI.Gradient(stage, tier.color:Lerp(Color3.new(1, 1, 1), 0.15), tier.color:Lerp(Color3.new(0, 0, 0), 0.7), 90)
	UI.Stroke(stage, tier.color, 2)
	UI.Halftone(stage, tier.color:Lerp(Color3.new(1, 1, 1), 0.45), { size = UDim2.fromOffset(240, 240), pos = UDim2.fromOffset(110, 150) })
	UI.Sparkles(stage, tier.color:Lerp(Color3.new(1, 1, 1), 0.5), 18, { float = true, star = 0.5, color2 = Color3.new(1, 1, 1) })
	if typeof(c.model) == "Instance" and c.model.Parent then
		local m = c.model:Clone()
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("ProximityPrompt") or d:IsA("BillboardGui") then
				d:Destroy()
			end
		end
		local vp = UI.ModelViewOf(stage, m, 220, 0.5)
		vp.Position = UDim2.fromOffset(0, 20)
	end
	local ribbon = New("Frame", { BackgroundColor3 = tier.color:Lerp(Color3.new(0, 0, 0), 0.6), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 40), ZIndex = 5, Parent = stage })
	New("Frame", { BackgroundColor3 = tier.color, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), ZIndex = 5, Parent = ribbon })
	UI.Text(ribbon, stars(c.stars) .. "  " .. string.upper(tier.name), 16, T.Gold, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
	-- right: name, job, quote, stats, wants, buttons
	local x = 238
	local function line(text, size, color, font, y, h)
		return UI.Text(win.body, text, size, color, font, { Position = UDim2.fromOffset(x, y), Size = UDim2.new(1, -x, 0, h or 22), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	end
	line(c.name, 22, tier.color, "Display", 0, 28)
	line((prof.icon or "") .. " " .. (prof.name or "") .. "  •  " .. (c.race or ""), 15, T.Text, "Semi", 32)
	local q = line("\"" .. (c.line or "") .. "\"", 14, T.TextSoft, "Semi", 58, 38)
	q.TextWrapped = true
	q.TextTruncate = Enum.TextTruncate.None
	local box = New("Frame", { BackgroundColor3 = T.PanelDeep, Position = UDim2.fromOffset(x, 102), Size = UDim2.new(1, -x, 0, 104), Parent = win.body })
	UI.Corner(box, 8)
	local skill = c.skill or 100
	local skillC = skill >= 110 and Color3.fromRGB(130, 230, 130) or skill < 90 and Color3.fromRGB(255, 130, 120) or T.Text
	local function stat(i, label, value, color)
		UI.Text(box, label, 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(12, 8 + (i - 1) * 31), Size = UDim2.fromOffset(70, 24) })
		UI.Text(box, value, 15, color, "Semi", { Position = UDim2.fromOffset(84, 8 + (i - 1) * 31), Size = UDim2.new(1, -92, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	end
	stat(1, "SKILL", skill .. "%", skillC)
	stat(2, "ON SHIP", Recruits.EffectText(c), Color3.fromRGB(150, 230, 150))
	stat(3, "TRAIT", Recruits.TraitText(c), Color3.fromRGB(170, 200, 255))
	line("WANTS", 13, T.TextSoft, "Semi", 216)
	line(wantText(c.want), 20, canGive(c.want) and T.Gold or Color3.fromRGB(255, 120, 110), "Number", 236, 26)
	local p = State.profile
	local design = p.ships[p.activeShip] or p.ships[1]
	local st = ShipStats.Compute(design, p.crew)
	line("Bunks: " .. (p.crew or 0) .. " / " .. st.crewCap, 14, p.crew < st.crewCap and T.TextSoft or Color3.fromRGB(255, 120, 110), "Semi", 266)
	local ok = not c.have and canGive(c.want) and p.crew < st.crewCap
	local _, btn = UI.Button(win.body, c.have and "IN YOUR CREW" or "RECRUIT", ok and T.Green or T.Red, UDim2.fromOffset(220, 50), function()
		if c.have then
			return
		end
		if req("RecruitCrew", { key = c.key }, "Purchase").ok then
			win:Destroy()
		end
	end)
	btn.Position = UDim2.new(0, x, 0, 296)
	local _, bye = UI.Button(win.body, "LATER", T.Panel, UDim2.fromOffset(130, 50), function()
		win:Destroy()
	end)
	bye.Position = UDim2.new(0, x + 232, 0, 296)
	local clock = UI.Text(win.body, "", 13, T.Gold, "Semi", { Position = UDim2.fromOffset(0, 346), Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center })
	rotateClock(clock)
end

-- ===================== SHIPYARD =====================
-- v0.25.150 (owner): two tabs: your 3 ship slots (edit / use) and BUY A SHIP = ready-made Dinghy / Sloop / Galleon that
-- cost exactly their blocks (Doubloons + Wood), then go on editing them in the builder
local shipwrightTab = "ships"
local function ownedCount(id)
	local p = State.profile
	if id == "beli" then
		return p.beli or 0
	end
	local n = 0
	for _, e in ipairs(p.inventory or {}) do
		if e.id == id then
			n += e.qty or 1
		end
	end
	return n
end

local function shipSlots(body, win, reopen)
	local p = State.profile
	UI.List(body, nil, 10)
	for slot = 1, 3 do
		local d = p.ships[slot]
		local card = UI.Card(body, UDim2.new(1, 0, 0, 108), slot == p.activeShip and T.OceanDark:Lerp(T.Panel, 0.5) or nil)
		card.LayoutOrder = slot
		UI.Pad(card, 10)
		if d then
			local st = ShipStats.Compute(d, p.crew, { shipSpeed = State.derived and State.derived.shipSpeed })
			UI.Text(card, "⛵ " .. d.name .. (slot == p.activeShip and '  <font color="#FFD54A">(active)</font>' or ""), 22, T.Text, "Display", { Size = UDim2.new(1, -250, 0, 26) })
			UI.Text(card, string.format(SN.Text("%d parts • HP %d • %d cannons\nSpeed: %d in wind / %d in the Doldrums"), st.partCount, st.hp, #st.cannons, ShipStats.Speed(st, 1), ShipStats.Speed(st, 0)), 15, T.TextSoft, "Semi", { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, -250, 0, 40) })
			if p.shipSunk and slot == p.activeShip then
				UI.Text(card, "⚠️ Sunk: repairs are charged when you launch", 14, T.Red, "Bold", { Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, -250, 0, 18) })
			end
		else
			UI.Text(card, "Empty slot: build one or buy one", 22, T.TextSoft, "Display")
		end
		local _, h1 = UI.Button(card, d and "🔨 Edit" or "🔨 Build", T.Orange, UDim2.fromOffset(116, 44), function()
			local res = req("BuildEnter", { slot = slot })
			if res.ok then
				win:Destroy()
			end
		end)
		h1.Position = UDim2.new(1, -240, 0, 20)
		-- v0.25.23 (owner): the Shipwright only edits; the ACTIVE ship is the one in your bottle (0.1.48: BASIC set
		-- "Ship in a Bottle" uncorks it or puts it away)
		if d and slot ~= p.activeShip then
			local _, h2 = UI.Button(card, "⭐ Use", T.Green, UDim2.fromOffset(116, 44), function()
				if req("SetActiveShip", { slot = slot }).ok then
					p.activeShip = slot
					reopen()
				end
			end)
			h2.Position = UDim2.new(1, -118, 0, 20)
		end
	end
end

local function shipShop(body, reopen)
	local p = State.profile
	-- default slot: the first empty one, else the active one
	local pick = p.activeShip or 1
	for s = 1, 3 do
		if not p.ships[s] then
			pick = s
			break
		end
	end
	local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -64), Parent = body })
	UI.List(row, Enum.FillDirection.Horizontal, 10)
	local slotRow = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 54), Parent = body })
	local slotBtns = {}
	local function paintSlots()
		for s, b in pairs(slotBtns) do
			UI.SetButtonColor(b, s == pick and T.Gold or T.Grey)
		end
	end
	UI.Text(slotRow, "Into slot:", 16, T.TextSoft, "Semi", { Size = UDim2.fromOffset(110, 44), Position = UDim2.fromOffset(0, 5) })
	for s = 1, 3 do
		local d = p.ships[s]
		local b, h = UI.Button(slotRow, s .. (d and (": " .. d.name) or ": empty"), T.Grey, UDim2.fromOffset(200, 44), function()
			pick = s
			paintSlots()
		end)
		h.Position = UDim2.fromOffset(110 + (s - 1) * 208, 5)
		UI.ButtonTextMax(b, 14) -- 0.1.301: one label size for the three slots ("1: Little Dinghy" was tiny next to "3: empty")
		slotBtns[s] = b
	end
	paintSlots()
	-- 0.1.199 (owner): what the Shipwright charges to order the missing Wood (server prices, +markup, island mult)
	local quotes = {}
	local qres = Net.Request("ShipOrderQuote", {})
	if qres.ok and type(qres.data) == "table" then
		quotes = qres.data
	end
	for i, e in ipairs(ShipPresets.List) do
		local card = UI.Card(row, UDim2.new(1 / 3, -7, 1, 0))
		card.LayoutOrder = i
		card.ClipsDescendants = true
		local stage = New("Frame", { BackgroundColor3 = T.OceanDark, Size = UDim2.new(1, 0, 0, 180), Parent = card })
		UI.Corner(stage, 10)
		UI.Gradient(stage, T.Ocean:Lerp(Color3.new(1, 1, 1), 0.25), T.OceanDark, 90)
		local ok, m = pcall(ShipModel.BuildDesign, e.design, CFrame.new())
		if ok and m then
			local vp = UI.ModelViewOf(stage, m, 180, 0.35)
			vp.AnchorPoint = Vector2.new(0.5, 0)
			vp.Position = UDim2.fromScale(0.5, 0)
		end
		local st = ShipStats.Compute(e.design, p.crew)
		UI.Text(card, e.name, 22, T.Gold, "Display", { Position = UDim2.fromOffset(10, 188), Size = UDim2.new(1, -20, 0, 26) })
		local d1 = UI.Text(card, e.desc, 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(10, 216), Size = UDim2.new(1, -20, 0, 34) })
		d1.TextWrapped = true
		UI.Text(card, string.format("%d parts  •  HP %d  •  %d guns\nSpeed %d  •  Crew %d", st.partCount, st.hp, #st.cannons, ShipStats.Speed(st, 1), st.crewCap), 13, T.Text, "Semi",
			{ Position = UDim2.fromOffset(10, 252), Size = UDim2.new(1, -20, 0, 34) })
		-- cost chips: red when you are short
		local cost = ShipPresets.PriceOf(e) -- 0.1.394: the Dinghy has a flat price
		local can = true
		local costRow = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 292), Size = UDim2.new(1, -20, 0, 24), Parent = card })
		UI.List(costRow, Enum.FillDirection.Horizontal, 12)
		for _, k in ipairs({ "beli", "Wood" }) do
			local v = cost[k] or 0
			local short = ownedCount(k) < v
			can = can and not short
			-- 0.1.301 UI polish: fixed-width chips, icon then number (auto-sized chips drew over each other)
			local f = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(112, 22), Parent = costRow })
			local ic = UI.Icon(f, k == "beli" and "coin" or (UI.ItemIconName(ItemDB.Get("Wood")) or "ore"), 20)
			ic.Position = UDim2.fromOffset(0, 1)
			UI.Text(f, UI.Format(v), 16, short and T.Red or T.Text, "Number", { Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -24, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
		end
		-- short on materials: the Shipwright orders them (one Doubloon total, shown here and on the order card)
		local q = quotes[e.id]
		local orderable = not can and type(q) == "table" and type(q.lines) == "table" and #q.lines > 0 and not q.blocked
		if orderable then
			local affordable = (q.have or 0) >= (q.total or 0)
			local f = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 318), Size = UDim2.new(1, -20, 0, 22), Parent = card })
			UI.Text(f, "With order:", 14, T.TextSoft, "Semi", { Size = UDim2.fromOffset(80, 22), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
			UI.Icon(f, "coin", 18).Position = UDim2.fromOffset(84, 2)
			UI.Text(f, UI.Format(q.total), 16, affordable and T.Gold or T.Red, "Number", { Position = UDim2.fromOffset(106, 0), Size = UDim2.new(1, -106, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
		end
		local _, buy = UI.Button(card, orderable and "BUY + ORDER" or "BUY", can and T.Green or (orderable and T.Orange or T.Red), UDim2.new(1, -20, 0, 46), function()
			local target = p.ships[pick]
			local function done(res)
				if res.ok then
					p.ships[pick] = ShipHull.Clone(e.design)
					p.activeShip = pick
					shipwrightTab = "ships"
					reopen()
				end
			end
			local function order(quote)
				UI.OrderConfirm("Buy the " .. e.name .. ": you are short of materials. The Shipwright can order them for you:", quote, function(qq)
					done(req("BuyShipPreset", { id = e.id, slot = pick, order = true, maxOrder = qq.order }, "Purchase"))
				end)
			end
			local function go()
				if orderable then
					order(q)
					return
				end
				local res = Net.Request("BuyShipPreset", { id = e.id, slot = pick })
				if not res.ok and type(res.data) == "table" and type(res.data.order) == "table" and #res.data.order.lines > 0 then
					order(res.data.order) -- (short after all: the bag changed since the tab opened)
					return
				end
				if res.msg and not res.throttled then
					UI.Toast(res.msg, res.ok and "good" or "bad")
				end
				if res.ok then
					Audio.Play("Purchase")
				end
				done(res)
			end
			if target then
				UI.Confirm("Replace " .. target.name .. " in slot " .. pick .. "?\nIts parts are refunded.", go, nil, "Replace", "Cancel")
			else
				go()
			end
		end)
		buy.AnchorPoint = Vector2.new(0, 1)
		buy.Position = UDim2.new(0, 10, 1, -10)
		UI.GuideTag(buy, "ShipBuy:" .. e.id) -- QuestGuide: "A Ship of Your Own" flashes the Dinghy's BUY
	end
end

function Panels.Shipwright(opts)
	if type(opts) == "table" and (opts.tab == "ships" or opts.tab == "buy") then
		shipwrightTab = opts.tab -- (0.1.199: the UI harness opens the Buy tab)
	end
	UI.CloseWindow("Shipyard")
	-- 0.1.394: no ship yet (new characters buy their first) = open on BUY A SHIP
	local ships = State.profile and State.profile.ships or {}
	if not (ships[1] or ships[2] or ships[3]) then
		shipwrightTab = "buy"
	end
	local win = UI.Window("Shipyard", "Shipyard", UDim2.fromOffset(820, 600), T.OceanDark, "⚓")
	local function reopen()
		win:Destroy()
		Panels.Shipwright()
	end
	UI.TabBar(win.body, { { "ships", "⛵", "Your Ships", T.Ocean }, { "buy", "🛍️", "Buy a Ship", T.Green } }, shipwrightTab, function(id)
		shipwrightTab = id
		reopen()
	end)
	local body = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 1, -52), Parent = win.body })
	if shipwrightTab == "buy" then
		shipShop(body, reopen)
	else
		shipSlots(body, win, reopen)
	end
end

-- ===================== MAP / FAST TRAVEL =====================
function Panels.FastTravel()
	local win = UI.Window("Map", SN.Text(Islands.SeaName), UDim2.fromOffset(1000, 480), T.Ocean, "🗺️", { fullscreen = true })
	-- the sea strip sits in the middle of the window (full screen used to leave it stuck to the top)
	-- W1 (owner refs: a chart of only the first sea): the Azure East as it lies in the world: the Crimson Wall down the
	-- west (left) side, the Doldrums and the Grand Current along the bottom, Backflow Peak in the bottom-left corner.
	-- Islands are drawn where they are (x east, -z north).
	local strip = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(1, 0, 1, -70), Parent = win.body })
	local WALL_W = 0.1 -- the wall column (scale of the strip width)
	local BAND = 42 -- the Doldrums band and the Grand Current band at the bottom (px each)
	-- R5: the Origin home islands lie east of Daybreak (W1), close together: they get small tiles of their own in a
	-- staggered column at the east edge (north to south like the sea), the route islands end left of it
	local ORIGIN_AT = {}
	do
		local list = {}
		for _, isl in ipairs(Islands.List) do
			if isl.origin then
				table.insert(list, isl)
			end
		end
		table.sort(list, function(a, b)
			return (a.z or 0) < (b.z or 0)
		end)
		for i, isl in ipairs(list) do
			local k = #list > 1 and (i - 1) / (#list - 1) or 0.5
			ORIGIN_AT[isl.id] = Vector2.new(i % 2 == 1 and 0.9 or 0.965, k) -- zigzag: the strip is too short for one column
		end
	end
	-- v0.25.110 (owner: tiles ran into each other and the Doldrums bands): islands live in an inner sea frame that keeps
	-- a whole tile + its two label lines between the bands, and z is spread over the farthest island's z
	local maxZ = 1
	for _, isl in ipairs(Islands.Route) do
		maxZ = math.max(maxZ, math.abs(isl.z or 0))
	end
	-- x: Backflow Peak's mouth just right of the wall column, Daybreak (x 0) at 0.8, the origin column right of it
	local WS = require(game:GetService("ReplicatedStorage").Shared.Modules.WorldShape)
	local x1 = next(ORIGIN_AT) and 0.8 or 0.92
	local left = WS.Mouth.X - 400
	local function mapPos(x, z)
		return math.clamp(WALL_W + 0.06 + (x - left) / (0 - left) * (x1 - WALL_W - 0.06), WALL_W + 0.02, 0.97), 0.5 + math.clamp(z / maxZ, -1, 1) * 0.5
	end
	UI.Corner(strip, 16)
	-- v0.25.148 (owner: should read as sea water): deep-to-shallow blue + pixel wave crests scattered on a fixed hash
	UI.Gradient(strip, Color3.fromRGB(46, 150, 206), Color3.fromRGB(22, 92, 162), 90)
	UI.Stroke(strip, T.Edge, 3)
	strip.ClipsDescendants = true
	local function hash(a, b)
		local h = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
		return h - math.floor(h)
	end
	for i = 1, 70 do
		local hx, hy = hash(i, 1), hash(i, 2)
		local wave = New("Frame", { BackgroundTransparency = 1, Position = UDim2.new(hx * 0.86, 0, 0.1 + hy * 0.8, 0), Size = UDim2.fromOffset(18, 6), Parent = strip })
		-- a crest = two short pixel dashes, the right one a step higher (like ~)
		New("Frame", { BackgroundColor3 = Color3.fromRGB(170, 228, 250), BackgroundTransparency = 0.45, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 3), Size = UDim2.fromOffset(8, 3), Parent = wave })
		New("Frame", { BackgroundColor3 = Color3.fromRGB(170, 228, 250), BackgroundTransparency = 0.45, BorderSizePixel = 0, Position = UDim2.fromOffset(8, 0), Size = UDim2.fromOffset(8, 3), Parent = wave })
		if hash(i, 3) > 0.6 then
			New("Frame", { BackgroundColor3 = Color3.fromRGB(12, 70, 130), BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.fromOffset(2, 6), Size = UDim2.fromOffset(14, 3), Parent = wave })
		end
	end
	-- the bottom: the Doldrums (still, dark water), then the Grand Current band past it (locked for now)
	do
		local calm = New("Frame", { BackgroundColor3 = Color3.fromRGB(18, 58, 86), Size = UDim2.new(1, 0, 0, BAND), Position = UDim2.new(0, 0, 1, -2 * BAND), Parent = strip })
		for k = 1, 14 do -- a few faint flat ripples
			New("Frame", { BackgroundColor3 = Color3.fromRGB(70, 120, 150), BackgroundTransparency = 0.7, BorderSizePixel = 0, Position = UDim2.new(WALL_W + hash(k, 6) * (0.95 - WALL_W), 0, 0.2 + hash(k, 7) * 0.6, 0), Size = UDim2.fromOffset(16, 2), Parent = calm })
		end
		UI.Text(calm, "☠  " .. string.upper(Islands.CalmName) .. "  •  no wind, Leviathans", 16, Color3.fromRGB(190, 230, 240), "Bold", { Position = UDim2.fromScale(WALL_W, 0), Size = UDim2.fromScale(1 - WALL_W, 1), TextXAlignment = Enum.TextXAlignment.Center })
		local band = New("Frame", { BackgroundColor3 = Color3.fromRGB(26, 70, 140), Size = UDim2.new(1, 0, 0, BAND), Position = UDim2.new(0, 0, 1, -BAND), Parent = strip })
		UI.Gradient(band, Color3.fromRGB(40, 96, 176), Color3.fromRGB(20, 52, 112), 90)
		UI.Text(band, "🌊  " .. string.upper(Islands.RedLine.nextSea) .. "  •  only through " .. Islands.RedLine.peakName .. "  (next update)", 16, Color3.fromRGB(220, 230, 255), "Bold", { Position = UDim2.fromScale(WALL_W, 0), Size = UDim2.fromScale(1 - WALL_W, 1), TextXAlignment = Enum.TextXAlignment.Center })
	end
	local TW, TH = 110, 96
	local sea = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, TH / 2 + 8), Size = UDim2.new(1, 0, 1, -(TH + 8 + 2 * BAND + 40)), Parent = strip })
	local p = State.profile
	local n = #Islands.List
	for _, isl in ipairs(Islands.List) do
		local x, y = mapPos(isl.x, isl.z or 0)
		local small = ORIGIN_AT[isl.id]
		if small then
			x, y = small.X, small.Y
		end
		local unlocked = p.unlocked[isl.id]
		local charted = ChartsView.Known(isl.id)
		-- v0.25.19 (owner): each island is its pixel-art emblem (tools/gen_island_icons.py) with our name on the ribbon;
		-- uncharted islands are a dark silhouette with "???"
		local dot = New("ImageButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = small and UDim2.fromOffset(66, 58) or UDim2.fromOffset(TW, TH), BackgroundTransparency = 1,
			Image = UI.IconId("isl_" .. isl.id) or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = charted and (unlocked and Color3.new(1, 1, 1) or Color3.fromRGB(170, 170, 185)) or Color3.fromRGB(40, 45, 60), AutoButtonColor = false, Parent = sea })
		UI.Tactile(dot)
		UI.Text(dot, charted and isl.name or "???", 13, Color3.fromRGB(255, 244, 214), "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.785, 0), Size = UDim2.new(0.74, 0, 0.15, 0), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextScaled = true })
		if small then -- no room for the level / chest lines under a small tile: the level goes in a tooltip
			UI.Tooltip(dot, function()
				return (charted and isl.name or "???") .. "  Lv." .. isl.levels[1] .. "-" .. isl.levels[2] .. (unlocked and "" or "  (locked)") .. (isl.subtitle and charted and ("  •  " .. isl.subtitle) or "")
			end)
		end
		UI.Text(dot, small and "" or "Lv." .. isl.levels[1] .. "-" .. isl.levels[2] .. (unlocked and "" or "  🔒"), 13, Rarity.LevelColor(player:GetAttribute("Level") or 1, isl.levels[1]), "Number", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromOffset(140, 16), TextXAlignment = Enum.TextXAlignment.Center })
		local found, total = 0, 0
		for _, m in ipairs(game:GetService("CollectionService"):GetTagged("Chest")) do
			if m:GetAttribute("Island") == isl.id then
				total += 1
				if p.chests and p.chests[m:GetAttribute("ChestId")] then
					found += 1
				end
			end
		end
		if total > 0 and not small then
			UI.Text(dot, "🧰 " .. found .. "/" .. total, 15, found == total and T.Gold or T.Text, "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 20), Size = UDim2.fromOffset(100, 18), TextXAlignment = Enum.TextXAlignment.Center })
		end
		dot.Activated:Connect(function()
			if not unlocked then
				UI.Toast(charted and "Not discovered yet: reach it first" or "Uncharted: finish this island's story and your compass will point the way", "bad")
				return
			end
			-- 0.1.61 (owner): no fast travel; the chart only tells you where the island is
			UI.Toast(isl.name .. "  Lv." .. isl.levels[1] .. "-" .. isl.levels[2] .. ": sail there by ship", "info")
		end)
	end
	-- Mastery v2 M6 Storm Sense (Navigator Lv 30): sea currents (arrow dashes along each lane), storms and open
	-- whirlpools on the chart; storms move, so their markers follow the live list while the window is open.
	-- Everything is placed in SCALE (the full-screen window's UIScale would scale pixel offsets twice); only the
	-- frame's height/width ratio is read from AbsoluteSize (mapPos stretches z differently from x), and the current
	-- dashes are redrawn when it changes. pcall: the Lune UI harness has no AbsoluteSize.
	local navLv = (p.mastery and p.mastery.Navigator and p.mastery.Navigator.lv) or 1
	if navLv >= 30 then
		pcall(function()
			local Currents = require(game:GetService("ReplicatedStorage").Shared.Modules.Currents)
			local WeatherCtl = require(script.Parent.Parent.Controllers.Weather)
			local layer = New("Frame", { Name = "StormSense", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = sea })
			local laneLayer = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = layer })
			local function aspect()
				local s = sea.AbsoluteSize
				return (s.X > 1 and s.Y > 1) and s.Y / s.X or 0.45
			end
			local function sc(x, z)
				local sx, sy = mapPos(x, z)
				return Vector2.new(sx, sy)
			end
			local function drawLanes()
				laneLayer:ClearAllChildren()
				local asp = aspect()
				for _, lane in ipairs(Currents.Lanes) do
					local a, b = sc(lane.from.X, lane.from.Z), sc(lane.to.X, lane.to.Z)
					local col = lane.out and Color3.fromRGB(200, 250, 255) or Color3.fromRGB(150, 220, 200)
					local n = 6
					for i = 0, n - 1 do -- dashes with a little head, pointing with the flow
						local p1, p2 = a:Lerp(b, (i + 0.15) / n), a:Lerp(b, (i + 0.75) / n)
						local dx, dy = p2.X - p1.X, (p2.Y - p1.Y) * asp -- in "width" units
						local dash = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale((p1.X + p2.X) / 2, (p1.Y + p2.Y) / 2), Size = UDim2.new(math.sqrt(dx * dx + dy * dy), 0, 0, 3),
							Rotation = math.deg(math.atan2(dy, dx)), BackgroundColor3 = col, BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 3, Parent = laneLayer })
						New("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(5, 7), BackgroundColor3 = col, BorderSizePixel = 0, ZIndex = 3, Parent = dash })
					end
				end
			end
			drawLanes()
			sea:GetPropertyChangedSignal("AbsoluteSize"):Connect(drawLanes)
			-- markers on their own layer ABOVE the island tiles (inside `layer` they hid behind the islands)
			local markLayer = New("Frame", { Name = "StormMarks", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = sea })
			local marks = {}
			local function refresh()
				for _, m in ipairs(marks) do
					m:Destroy()
				end
				marks = {}
				for _, e in ipairs(WeatherCtl.List()) do
					local c = sc(e.x, e.z)
					local rw = math.max(0.022, sc(e.x + e.r, e.z).X - c.X) -- radius in width units (x scale), never smaller than ~36 px across
					local m = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(c.X, c.Y), Size = UDim2.fromScale(rw * 2, rw * 2), BackgroundTransparency = e.kind == "S" and 0.45 or 0.3,
						BackgroundColor3 = e.kind == "S" and Color3.fromRGB(70, 70, 96) or Color3.fromRGB(14, 50, 92), ZIndex = 50 })
					-- ScaleWithParentSize: the default FitWithinMaxSize squeezed the circle into the sea band's short
					-- height (3 px markers)
					New("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Width, AspectType = Enum.AspectType.ScaleWithParentSize, Parent = m })
					m:SetAttribute("PxKeep", true)
					New("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = m }) -- (UI.Corner is always square: voxel UI)
					UI.Stroke(m, e.kind == "S" and Color3.fromRGB(200, 200, 230) or Color3.fromRGB(120, 220, 255), 2).LineJoinMode = Enum.LineJoinMode.Round
					UI.Text(m, e.kind == "S" and "⛈" or "🌀", 22, T.Text, "Bold", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(32, 32), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 51 })
					m.Parent = markLayer -- parented LAST: PixelUI squares a UICorner it sees before PxKeep is set
					table.insert(marks, m)
				end
			end
			refresh()
			task.spawn(function()
				while layer.Parent do
					task.wait(1)
					pcall(refresh)
				end
			end)
		end)
	end
	-- 0.1.59: the running sea event as a pulsing pin (everyone sees its beacon anyway); follows the attribute live
	pcall(function()
		local SeaEventsCtl = require(script.Parent.Parent.Controllers.SeaEvents)
		local pin
		local function draw()
			if pin then
				pin:Destroy()
				pin = nil
			end
			local ev = SeaEventsCtl.Current()
			if not ev then
				return
			end
			local mx, my = mapPos(ev.x, ev.z)
			local col = SeaEventsCtl.COLORS[ev.kind] or T.Gold
			pin = New("Frame", { Name = "SeaEventPin", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(mx, my), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = Color3.fromRGB(20, 24, 40), ZIndex = 52 })
			UI.Stroke(pin, col, 3)
			UI.Text(pin, ev.kind == "Convoy" and "⚓" or "📦", 20, col, "Bold", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 53 })
			UI.Text(pin, string.upper(ev.name or ev.kind), 12, col, "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.fromOffset(160, 14), TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.3, ZIndex = 53 })
			pin.Parent = sea
			task.spawn(function()
				local me = pin
				while me.Parent do
					me.BackgroundTransparency = 0.15 + 0.25 * (0.5 + 0.5 * math.sin(os.clock() * 5))
					task.wait(0.1)
				end
			end)
		end
		draw()
		local con = workspace:GetAttributeChangedSignal("SeaEvent"):Connect(draw)
		sea.Destroying:Connect(function()
			con:Disconnect()
		end)
	end)
	-- GUI v2 phase C (0.1.309): you + your party as pins in their PartyColors colour (the HUD party list's dots),
	-- following them live while the map is open. A member whose character is not loaded here has no pin.
	pcall(function()
		local pins = {}
		local function makePin(uid, name, me)
			local col = PartyColors.Of(uid)
			local pin = New("Frame", { Name = me and "YouPin" or "PartyPin", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(me and 18 or 14, me and 18 or 14), BackgroundColor3 = col, BorderSizePixel = 0, ZIndex = 60, Parent = sea })
			UI.Stroke(pin, Color3.new(0, 0, 0), 3)
			UI.Text(pin, me and "YOU" or string.upper(name), 11, col, "Display", { Name = "Tag", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -4), Size = UDim2.fromOffset(160, 12), TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.2, TextWrapped = false, ZIndex = 61 })
			return pin
		end
		task.spawn(function()
			while sea.Parent do
				local want = {}
				local members = PartyColors.Members()
				if #members == 0 then
					want[player.UserId] = player.DisplayName
				end
				for _, m in ipairs(members) do
					want[m.userId] = tostring(m.name)
				end
				for uid, name in pairs(want) do
					local root = PartyColors.Root(uid)
					local pin = pins[uid]
					if root then
						if not pin then
							pin = makePin(uid, name, uid == player.UserId)
							pins[uid] = pin
						end
						local mx, my = mapPos(root.Position.X, root.Position.Z)
						pin.Position = UDim2.fromScale(mx, my)
						pin.BackgroundColor3 = PartyColors.Of(uid)
						pin.Visible = true
					elseif pin then
						pin.Visible = false
					end
				end
				for uid, pin in pairs(pins) do
					if not want[uid] then
						pin:Destroy()
						pins[uid] = nil
					end
				end
				task.wait(0.5)
			end
		end)
	end)
	-- v0.25.148 (owner: should look like a stone wall): dark mortar + rows of red stone blocks with offset joints,
	-- shades from the hash, a lit top edge, the name on a dark plaque
	-- W1: the wall runs down the WEST (left) side and Backflow Peak rises where it meets the bands at the bottom
	local rl = New("Frame", { AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(WALL_W, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(70, 26, 22), ClipsDescendants = true, Parent = strip })
	UI.Stroke(rl, T.Edge, 3)
	local ROWS, PER = 16, 3
	for r = 0, ROWS - 1 do
		local off = (r % 2) * 0.5
		for c = -1, PER do
			local shade = hash(r, c + 11)
			local col = Color3.fromRGB(150, 52, 40):Lerp(Color3.fromRGB(206, 92, 66), shade)
			local b = New("Frame", { BackgroundColor3 = col, BorderSizePixel = 0, Position = UDim2.new((c + off) / PER, 2, r / ROWS, 2), Size = UDim2.new(1 / PER, -4, 1 / ROWS, -4), Parent = rl })
			New("Frame", { BackgroundColor3 = col:Lerp(Color3.new(1, 1, 1), 0.22), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), Parent = b }) -- lit top lip
			New("Frame", { BackgroundColor3 = col:Lerp(Color3.new(0, 0, 0), 0.3), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 3), Parent = b })
			if shade > 0.8 then -- a crack
				New("Frame", { BackgroundColor3 = Color3.fromRGB(60, 22, 18), BorderSizePixel = 0, Position = UDim2.fromScale(0.3, 0.3), Size = UDim2.new(0.3, 0, 0, 2), Parent = b })
			end
		end
	end
	local plaque = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.22, 0), Size = UDim2.new(1, -12, 0, 60), BackgroundColor3 = Color3.fromRGB(30, 16, 16), BackgroundTransparency = 0.15, ZIndex = 5, Parent = rl })
	UI.Stroke(plaque, Color3.fromRGB(120, 60, 40), 2)
	UI.Text(plaque, string.upper(Islands.RedLine.name), 16, T.Text, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
	do
		local pk = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(WALL_W + 0.07, 0, 0, 2 * BAND + 64), ZIndex = 7, Parent = strip })
		for i = 0, 3 do -- stepped mound: each tier narrower, a grass lip on the top one, the reverse falls down its face
			local w = 1 - i * 0.22
			local tier = New("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -i * 22), Size = UDim2.new(w, 0, 0, 24), BackgroundColor3 = Color3.fromRGB(120, 92, 70):Lerp(Color3.fromRGB(168, 138, 104), i / 3), BorderSizePixel = 0, ZIndex = 7 + i, Parent = pk })
			New("Frame", { BackgroundColor3 = i == 3 and Color3.fromRGB(96, 170, 80) or Color3.fromRGB(190, 160, 124), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 4), ZIndex = 7 + i, Parent = tier })
		end
		New("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.62, 0, 1, 0), Size = UDim2.new(0, 10, 1, -10), BackgroundColor3 = Color3.fromRGB(140, 210, 250), BorderSizePixel = 0, ZIndex = 12, Parent = pk })
		local tag = New("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 6, 1, -(2 * BAND + 70)), Size = UDim2.new(WALL_W + 0.07, -12, 0, 40), BackgroundColor3 = Color3.fromRGB(30, 16, 16), BackgroundTransparency = 0.15, ZIndex = 13, Parent = strip })
		UI.Stroke(tag, Color3.fromRGB(120, 60, 40), 2)
		UI.Text(tag, "⛰ " .. string.upper(Islands.RedLine.peakName) .. "\nLv." .. GameConfig.GrandLineLevel, 13, T.Text, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 14 })
	end
	UI.Text(win.body, SN.Text("The route runs west from Daybreak: pick a heading, steer around sea stacks and stop at sandbars and wrecks. Keep north of the Doldrums (no wind, Leviathans). Past the last island, ") .. Islands.RedLine.peakName .. " in the south-west corner leads to the " .. Islands.RedLine.nextSea .. " (next update).", 16, T.TextSoft, "Semi", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 64), TextXAlignment = Enum.TextXAlignment.Center })
end
Panels.Map = Panels.FastTravel

-- ===================== BOSS BOARD =====================
function Panels.BossBoard()
	local win = UI.Window("Boss", "Bosses & Bounties", UDim2.fromOffset(780, 580), T.Red, "👑")
	task.spawn(Net.Request, "GetBossBoard")
	task.spawn(Net.Request, "GetGuildWar")
	local list = UI.Scroll(win.body, UDim2.new(0.6, 0, 1, 0))
	local poster = New("Frame", { BackgroundColor3 = Color3.fromRGB(244, 226, 186), Size = UDim2.new(0.38, 0, 1, 0), Position = UDim2.new(0.62, 0, 0, 0), Parent = win.body })
	UI.Corner(poster, 6)
	UI.Stroke(poster, Color3.fromRGB(110, 76, 40), 4)
	UI.Pad(poster, 12)
	UI.List(poster, nil, 6, Enum.HorizontalAlignment.Center)
	local p = State.profile
	local ink = Color3.fromRGB(70, 44, 24)
	local function posterText(text, size, kind)
		local t = New("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, size + 6), Text = text, TextSize = size, FontFace = UI.Fonts[kind], TextColor3 = ink, TextWrapped = true, Parent = poster })
		return t
	end
	posterText(p.faction == "Marine" and "MARINE" or "WANTED", 44, "Display")
	posterText(p.faction == "Marine" and "SERVICE RECORD" or "DEAD OR ALIVE", 16, "Bold")
	local photo = New("ImageLabel", { Size = UDim2.fromOffset(150, 150), BackgroundColor3 = Color3.fromRGB(220, 200, 160), Parent = poster })
	UI.Stroke(photo, ink, 3)
	task.spawn(function()
		local ok, url = pcall(Players.GetUserThumbnailAsync, Players, player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		if ok then
			photo.Image = url
		end
	end)
	posterText(string.upper(player.DisplayName), 24, "Display")
	posterText(p.faction == "Marine" and ("Merit " .. UI.Format(player:GetAttribute("Merit") or 0)) or (COIN .. " " .. UI.Format(p.bounty)), 28, "Number")
	posterText((p.faction == "None" and "Civilian" or p.faction) .. (player:GetAttribute("GuildName") and ("  •  " .. player:GetAttribute("GuildName")) or ""), 15, "Bold")
	local wanted -- R4: BountyList answer { list, mine, min }
	local render
	local function loadWanted(res)
		res = res or Net.Request("BountyList")
		if res and res.ok and res.data then
			wanted = res.data
			if render then
				render()
			end
		end
	end
	-- 0.1.434 (owner): the Wanted section is a wall of parchment WANTED posters, one per player on this server with a
	-- bounty (Config/Bounties.PosterMin): headshot, name, bounty, level, where they were seen, the reward. Click a
	-- poster = take that notice (server BountyTake validates); the one you hunt wears a red HUNTING stamp + CANCEL.
	-- Your target then shows as a red pixel skull on the compass strip, the sea chart and over their head.
	local thumbs = {}
	local function headshot(img, userId)
		if thumbs[userId] then
			img.Image = thumbs[userId]
			return
		end
		task.spawn(function()
			local ok, url = pcall(Players.GetUserThumbnailAsync, Players, userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
			if ok and url then
				thumbs[userId] = url
				if img.Parent then
					img.Image = url
				end
			end
		end)
	end
	local function wantedPoster(grid, w, i)
		local hunted = w.hunting
		local waitFor = math.max(w.shield or 0, w.cooldown or 0)
		local paper = hunted and Color3.fromRGB(240, 200, 170) or Color3.fromRGB(244, 226, 186)
		local card = New("TextButton", { Name = "Poster_" .. w.userId, Text = "", AutoButtonColor = false, BackgroundColor3 = paper, LayoutOrder = i, Parent = grid })
		card:SetAttribute("UserId", w.userId)
		UI.Corner(card, 4)
		UI.Stroke(card, hunted and Color3.fromRGB(170, 30, 24) or Color3.fromRGB(110, 76, 40), hunted and 3 or 2)
		local function line(text, y, h, kind, color, props)
			local t = New("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(0, 6, 0, y), Size = UDim2.new(1, -12, 0, h), Text = text, TextScaled = true, FontFace = UI.Fonts[kind], TextColor3 = color or ink, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
			for k, v in pairs(props or {}) do
				t[k] = v
			end
			return t
		end
		line("WANTED", 5, 22, "Display")
		local photo = New("ImageLabel", { Name = "Photo", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 31), Size = UDim2.fromOffset(84, 84), BackgroundColor3 = Color3.fromRGB(220, 200, 160), Parent = card })
		UI.Stroke(photo, ink, 2)
		headshot(photo, w.userId)
		if not w.pvp then
			local tag = New("TextLabel", { Name = "PvPOff", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 4, 0, -4), Size = UDim2.fromOffset(56, 16), BackgroundColor3 = Color3.fromRGB(60, 60, 66), Text = "PVP OFF", TextScaled = true, FontFace = UI.Fonts.Bold, TextColor3 = Color3.new(1, 1, 1), ZIndex = photo.ZIndex + 2, Parent = photo })
			UI.Corner(tag, 3)
		end
		if hunted then
			local stamp = New("TextLabel", { Name = "Stamp", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.new(1.15, 0, 0, 24), Rotation = -14, BackgroundTransparency = 1, Text = "HUNTING", TextScaled = true, FontFace = UI.Fonts.Display, TextColor3 = Color3.fromRGB(200, 30, 24), ZIndex = photo.ZIndex + 3, Parent = photo })
			New("UIStroke", { Color = Color3.fromRGB(200, 30, 24), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = stamp })
			UI.PixelGlyph(photo, "skull", Color3.fromRGB(220, 40, 36), { AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromOffset(-6, -6), Size = UDim2.fromOffset(22, 22), ZIndex = photo.ZIndex + 3 })
		end
		line(string.upper(w.name), 120, 18, "Display")
		line(COIN .. " " .. UI.Format(w.bounty), 140, 20, "Number", Color3.fromRGB(150, 40, 24))
		line("Lv." .. tostring(w.level or 1) .. "  " .. tostring(w.near or "?"), 162, 14, "Semi")
		line("Reward " .. COIN .. " " .. UI.Format(w.reward or 0), 177, 14, "Semi")
		if hunted then
			local _, h = UI.Button(card, "CANCEL", T.Red, UDim2.new(1, -12, 0, 28), function()
				loadWanted(req("BountyDrop", {}))
			end)
			h.Position = UDim2.new(0, 6, 0, 197)
		else
			local foot = waitFor > 0 and string.format("wait %d:%02d", waitFor // 60, waitFor % 60) or "CLICK TO HUNT"
			line(foot, 201, 18, "Bold", waitFor > 0 and Color3.fromRGB(120, 100, 80) or Color3.fromRGB(150, 40, 24))
			card.Activated:Connect(function()
				loadWanted(req("BountyTake", { userId = w.userId }, "BlkClick"))
			end)
			UI.Tactile(card)
		end
		return card
	end
	local function wantedSection()
		UI.Section(list, "🎯", "Wanted", T.Gold, wanted and "click a poster to hunt" or "...")
		if not wanted then
			return
		end
		if #wanted.list == 0 then
			UI.Text(list, "Nobody on this server has a price on their head right now.", 15, T.TextSoft, "Semi", { Size = UDim2.new(1, -12, 0, 22) })
			return
		end
		local grid = New("Frame", { Name = "WantedWall", BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = list })
		New("UIGridLayout", { CellSize = UDim2.new(1 / 3, -8, 0, 232), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = grid })
		for i, w in ipairs(wanted.list) do
			wantedPoster(grid, w, i)
		end
	end
	task.spawn(function()
		loadWanted()
		-- 0.1.434: the wall stays current while open (who joined / left, bounties, where they were seen)
		while win.frame.Parent do
			task.wait(6)
			if win.frame.Parent then
				loadWanted()
			end
		end
	end)
	render = function()
		clear(list)
		UI.List(list, nil, 6)
		wantedSection()
		UI.Section(list, "👑", "MVP Bosses", T.Red)
		local board = State.bossBoard
		if board then
			for _, b in ipairs(board.list) do
				local card = UI.Card(list, UDim2.new(1, -12, 0, 62), b.alive and Color3.fromRGB(110, 30, 44) or nil)
				UI.Pad(card, 8)
				UI.Text(card, "☠ " .. b.name, 19, b.alive and T.Red or T.Text, "Display", { Size = UDim2.new(1, 0, 0, 22) })
				local left = b.nextSpawn - board.serverTime - (os.clock() - (board.receivedAt or os.clock()))
				UI.Text(card, "Lv." .. b.level .. "  •  " .. ChartsView.NameOf(b.island) .. "  •  " .. (b.alive and "ALIVE NOW!" or string.format("respawns in %d:%02d", math.max(0, left) // 60, math.max(0, left) % 60)), 15, b.alive and T.Gold or T.TextSoft, "Semi", { Position = UDim2.fromOffset(0, 26) })
			end
		end
		local gw = State.guildWar
		if gw then
			UI.Section(list, "⚔️", "Crew War", gw.active and T.Red or T.Gold, gw.active and "IN PROGRESS!" or "Saturdays")
			for _, f in ipairs(gw.forts) do
				UI.Text(list, "🏰 " .. f.name .. "  •  held by " .. f.owner, 16, f.faction == "Marine" and T.Marine or (f.faction == "Pirate" and T.Pirate or T.TextSoft), "Bold")
			end
		end
	end
	render()
	local conn = State.Changed:Connect(function(k)
		if k == "bossBoard" or k == "guildWar" then
			render()
		end
	end)
	win.frame.Destroying:Connect(function()
		conn:Disconnect()
	end)
end

-- ===================== GUILD =====================
local crewTab = "crew" -- 0.1.120 O9: "crew" | "flag"
local function guildPage(body, args) -- GUI v2 phase C: the Crew tab of the Crew window (was its own "Guild" window)
	if type(args) == "table" and (args.tab == "crew" or args.tab == "flag") then
		crewTab = args.tab
	end
	-- v0.25.108 (owner): CREW (shipmates). Forming one picks no side; invite online players by name; crewmates share a
	-- party when they come online. Your own side: Jolly Roger here, Marines at the Marine Registrar (Conch Bay).
	-- 0.1.120 (O9): tabs Crew | Flag (UI/CrewFlag: the leader paints the flag every crewmate's ship flies)
	task.spawn(Net.Request, "GuildInfo")
	local function factionLine(parent)
		local f = player:GetAttribute("Faction") or "None"
		local label = f == "Marine" and "⚓ Marine" or (f == "Pirate" and "☠️ Pirate" or "Civilian")
		-- v0.25.110: the side on its own line, the Pirate button under it (the button covered the text in the narrow card)
		local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, f == "None" and 70 or 26), Parent = parent })
		UI.Text(row, "Your side: " .. label, 17, f == "Marine" and T.Marine or (f == "Pirate" and T.Pirate or T.TextSoft), "Bold", { Size = UDim2.new(1, 0, 0, 24) })
		if f == "None" then
			local _, h = UI.Button(row, "☠️ RAISE THE JOLLY ROGER", T.Pirate, UDim2.new(1, 0, 0, 40), function()
				UI.Confirm(SN.Text("Become a Pirate? Every NPC ship becomes fair game and beating Marines raises your bounty.\nMarines enlist at the Marine Registrar in Conch Bay instead."), function()
					req("SetFaction", { faction = "Pirate" })
				end, nil, "Pirate!", "Not yet")
			end)
			h.Position = UDim2.fromOffset(0, 28)
		end
		return row
	end
	local function render()
		clear(body)
		local oldLayout = body:FindFirstChildOfClass("UIListLayout")
		if oldLayout then
			oldLayout:Destroy()
		end
		local g = State.guild
		local function tabs()
			return UI.TabBar(body, { { "crew", "👥", "Members", T.Purple }, { "flag", "🏴", "Flag", T.Red } }, crewTab, function(id)
				if id ~= crewTab then
					crewTab = id
					render()
				end
			end)
		end
		if g and crewTab == "flag" then
			tabs()
			local area = New("Frame", { Name = "FlagTab", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 1, -52), Parent = body })
			CrewFlagUI.Tab(area, g)
			return
		end
		if g then
			UI.List(body, nil, 8)
			tabs().LayoutOrder = 0
			-- 0.1.76 crew bounty: everyone's bounty together (online = live, offline = last saved)
			local function bountyOf(uid, m)
				local pl = Players:GetPlayerByUserId(tonumber(uid) or 0)
				return pl and (pl:GetAttribute("Bounty") or 0) or (m.bounty or 0)
			end
			local total = 0
			for uid, m in pairs(g.members) do
				total += bountyOf(uid, m)
			end
			local head = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 1, Parent = body })
			UI.Text(head, "🏴 " .. g.name .. "  Lv." .. g.level, 30, T.Gold, "Display", { Size = UDim2.new(0.6, 0, 1, 0), TextWrapped = false })
			UI.Text(head, "Crew Bounty  " .. COIN .. " " .. UI.Format(total), 20, T.Pirate, "Bold", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.4, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
			local f = factionLine(body)
			-- invite by name
			local inv = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 3, Parent = body })
			local box = New("TextBox", { Size = UDim2.new(1, -170, 1, 0), PlaceholderText = "Player name", Text = "", ClearTextOnFocus = false, FontFace = UI.Fonts.Bold, TextSize = 20, TextColor3 = T.Text, PlaceholderColor3 = T.TextSoft, BackgroundColor3 = T.PanelDeep, Parent = inv })
			UI.Corner(box, 10)
			UI.Stroke(box, T.Edge, 2.5)
			local _, ih = UI.Button(inv, "📨 INVITE", T.Green, UDim2.fromOffset(160, 46), function()
				if #box.Text >= 2 then
					local res = req("CrewInvite", { name = box.Text })
					if res.ok then
						box.Text = ""
					end
				end
			end)
			ih.AnchorPoint = Vector2.new(1, 0)
			ih.Position = UDim2.fromScale(1, 0)
			local sec = UI.Section(body, "👥", "Crewmates", T.Purple)
			if typeof(sec) == "Instance" then
				sec.LayoutOrder = 4
			end
			local list = UI.Scroll(body, UDim2.new(1, 0, 0, 250))
			list.LayoutOrder = 5
			UI.List(list, nil, 4)
			for uid, m in pairs(g.members) do
				local online = Players:GetPlayerByUserId(tonumber(uid) or 0) ~= nil
				local row = UI.Card(list, UDim2.new(1, -12, 0, 46))
				UI.Pad(row, 8)
				UI.Text(row, (m.rank == "Leader" and "👑 " or "• ") .. m.name .. "  [" .. m.rank .. "]" .. (online and '  <font color="#7CFF9B">online</font>' or ""), 17, T.Text, "Bold")
				local b = bountyOf(uid, m)
				if b > 0 then
					UI.Text(row, COIN .. " " .. UI.Format(b), 15, T.Pirate, "Bold", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, g.leader == player.UserId and -86 or 0, 0, 2), Size = UDim2.fromOffset(170, 24), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
				end
				if g.leader == player.UserId and tonumber(uid) ~= player.UserId then
					local _, h = UI.Button(row, "Kick", T.Red, UDim2.fromOffset(74, 32), function()
						req("GuildKick", { userId = uid })
					end)
					h.Position = UDim2.new(1, -76, 0, -2)
				end
			end
			local _, lh = UI.Button(body, "Leave Crew", T.Red, UDim2.fromOffset(190, 46), function()
				UI.Confirm("Leave the crew?", function()
					req("GuildLeave")
				end, nil, "Leave", "Stay")
			end)
			lh.LayoutOrder = 6
			if f then
				f.LayoutOrder = 2
			end
			return
		end
		local left = UI.Card(body, UDim2.new(0.48, 0, 1, 0))
		UI.Pad(left, 14)
		UI.List(left, nil, 8)
		UI.Section(left, "🏗️", "Form a Crew", T.Gold)
		UI.Text(left, "Requires Lv." .. GameConfig.GuildCreateLevel .. "  •  " .. COIN .. " " .. UI.Format(GameConfig.GuildCreateCost), 15, T.TextSoft, "Semi")
		local box = New("TextBox", { Size = UDim2.new(1, 0, 0, 44), PlaceholderText = "Crew name", Text = "", ClearTextOnFocus = false, FontFace = UI.Fonts.Bold, TextSize = 20, TextColor3 = T.Text, PlaceholderColor3 = T.TextSoft, BackgroundColor3 = T.PanelDeep, Parent = left })
		UI.Corner(box, 10)
		UI.Stroke(box, T.Edge, 2.5)
		UI.Text(left, "A crew is your band of shipmates: invite players by name, and crewmates join the same party when they come online. Forming a crew picks no side.", 14, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 80) })
		UI.Button(left, "Form Crew", T.Green, UDim2.new(1, 0, 0, 48), function()
			req("GuildCreate", { name = box.Text }, "Purchase")
		end)
		factionLine(left)
		local right = UI.Scroll(body, UDim2.new(0.5, 0, 1, 0))
		right.Position = UDim2.new(0.5, 0, 0, 0)
		UI.List(right, nil, 6)
		UI.Section(right, "🤝", "Join a Crew", T.Green)
		task.spawn(function()
			local res = Net.Request("GuildList")
			table.sort(res.data or {}, function(a, b) -- 0.1.76: the most wanted crews first
				return (a.bounty or 0) > (b.bounty or 0)
			end)
			if #(res.data or {}) == 0 then
				UI.Text(right, "No crews yet: form the first one!", 15, T.TextSoft, "Semi", { Size = UDim2.new(1, -12, 0, 30) })
			end
			for _, g2 in ipairs(res.data or {}) do
				local row = UI.Card(right, UDim2.new(1, -12, 0, 52))
				UI.Pad(row, 8)
				UI.Text(row, "🏴 " .. g2.name .. "  (" .. g2.count .. ")" .. ((g2.bounty or 0) > 0 and ("   " .. COIN .. " " .. UI.Format(g2.bounty)) or ""), 17, T.Text, "Bold")
				local _, h = UI.Button(row, "Join", T.Green, UDim2.fromOffset(84, 34), function()
					req("GuildJoin", { id = g2.id })
				end)
				h.Position = UDim2.new(1, -86, 0, -2)
				if g2.flag then -- 0.1.120 O9: see their flag (and report it)
					local _, fh = UI.Button(row, "Flag", T.Red, UDim2.fromOffset(84, 34), function()
						CrewFlagUI.ViewWindow(g2.id)
					end)
					fh.Position = UDim2.new(1, -178, 0, -2)
				end
			end
		end)
	end
	render()
	local conn = State.Changed:Connect(function(k)
		if k == "guild" then
			render()
		end
	end)
	local fconn = player:GetAttributeChangedSignal("Faction"):Connect(render)
	body.Destroying:Connect(function()
		conn:Disconnect()
		fconn:Disconnect()
	end)
end

-- v0.25.108 (owner): the Marine Registrar in Conch Bay: enlist in the Marines or resign (back to Civilian)
function Panels.Marine()
	local win = UI.Window("Marine", "Marine Registrar", UDim2.fromOffset(620, 440), T.Marine, "⚓")
	local body = win.body
	local function render()
		clear(body)
		UI.List(body, nil, 10)
		local f = player:GetAttribute("Faction") or "None"
		UI.Text(body, f == "Marine" and "⚓ You serve in the Marines." or (f == "Pirate" and "☠️ You fly the Jolly Roger." or "You are a Civilian."), 22, f == "Marine" and T.Marine or (f == "Pirate" and T.Pirate or T.Text), "Display", { LayoutOrder = 1 })
		UI.Text(body, "Marines: Marine NPC ships leave you alone. Catch pirates for Merit and a cut of their bounty. Seastone gear and the Marine Mast. Requires Lv." .. GameConfig.GuildCreateLevel .. "; wanted pirates cannot enlist.", 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 90), LayoutOrder = 2 })
		local _, h
		if f == "Marine" then
			_, h = UI.Button(body, "RESIGN", T.Red, UDim2.fromOffset(260, 56), function()
				UI.Confirm("Leave the Marines and become a Civilian?", function()
					req("SetFaction", { faction = "None" })
				end, nil, "Resign", "Stay")
			end)
		else
			_, h = UI.Button(body, "⚓ ENLIST", T.Marine, UDim2.fromOffset(260, 56), function()
				req("SetFaction", { faction = "Marine" })
			end)
		end
		h.LayoutOrder = 3
	end
	render()
	local conn = player:GetAttributeChangedSignal("Faction"):Connect(render)
	win.frame.Destroying:Connect(function()
		conn:Disconnect()
	end)
end

-- ===================== HOME-ISLAND TRADER (R5 0.1.28, Config/IslandTrades) =====================
local IslandTrades = require(Shared.Config.IslandTrades)
-- R3 Station Assignment (0.1.51-remake): the captain gives each player aboard one post (ShipService "Stations")
local STATION_SHORT = { Navigator = "NAV", Gunner = "GUNS", Shipwright = "CARP", Cook = "COOK" }
local STATION_COLOR = { Navigator = T.Ocean, Gunner = T.Red, Shipwright = T.Green, Cook = T.Orange }
function Panels.Stations()
	local ST = MasteryCfg.Stations
	local win = UI.Window("Stations", "Ship Stations", UDim2.fromOffset(660, 520), T.Ocean, "⚓")
	local body = win.body
	local function render(roster)
		clear(body)
		UI.List(body, nil, 8)
		UI.Text(body, "Give each crewmate aboard one post. A post helps the whole ship by that player's Mastery level and trains it while you sail.", 14, T.TextSoft, "Semi",
			{ Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 1 })
		local scroll = UI.Scroll(body, UDim2.new(1, 0, 1, -52))
		scroll.LayoutOrder = 2
		UI.List(scroll, nil, 6)
		for i, m in ipairs(roster or {}) do
			local row = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, -12, 0, 92), LayoutOrder = i, Parent = scroll })
			UI.Corner(row, 8)
			local tag = (m.captain and "  (captain)" or "") .. (m.aboard and "" or "  - not aboard")
			UI.Text(row, m.name .. tag, 17, m.aboard and T.Text or T.TextSoft, "Display", { Position = UDim2.fromOffset(10, 8), Size = UDim2.new(1, -20, 0, 22), TextWrapped = false })
			local effect = m.field ~= "" and (ST[m.field].name .. ": " .. MasteryCfg.StationText(m.field, m.lv[m.field])) or "No post"
			UI.Text(row, effect, 13, m.field ~= "" and T.Gold or T.TextSoft, "Semi", { Position = UDim2.fromOffset(10, 30), Size = UDim2.new(1, -20, 0, 18), TextWrapped = false })
			local btns = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 52), Size = UDim2.new(1, -20, 0, 34), Parent = row })
			UI.List(btns, Enum.FillDirection.Horizontal, 6)
			for k, field in ipairs(ST.Order) do
				local on = m.field == field
				local _, h = UI.Button(btns, STATION_SHORT[field] .. " Lv" .. (m.lv[field] or 1), on and T.Gold or STATION_COLOR[field], UDim2.fromOffset(140, 32), function()
					local res = req("Stations", { op = "set", id = m.id, field = on and "" or field })
					if res.ok and res.data then
						render(res.data.roster)
					end
				end)
				h.LayoutOrder = k
			end
		end
	end
	task.spawn(function()
		local res = req("Stations", { op = "list" })
		if res.ok and res.data and body.Parent then
			render(res.data.roster)
		end
	end)
end

function Panels.Trader(args)
	local island = args and args.island
	local tr = island and IslandTrades.ByIsland[island]
	if not tr then
		return
	end
	local mat = ItemDB.Get(tr.material)
	local win = UI.Window("Trader", tr.name, UDim2.fromOffset(640, 560), T.Green, "🔁")
	local body = win.body
	local scroll
	local function render()
		local keep = scroll and scroll.CanvasPosition
		clear(body)
		UI.List(body, nil, 8)
		UI.Text(body, tr.line, 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 1 })
		UI.Text(body, "You have: " .. ownedCount(tr.material) .. "x " .. mat.name .. "   •   " .. COIN .. " " .. UI.Format(State.profile and State.profile.beli or 0), 16, T.Gold, "Bold",
			{ Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 2 })
		scroll = UI.Scroll(body, UDim2.new(1, 0, 1, -84))
		scroll.LayoutOrder = 3
		UI.List(scroll, nil, 6)
		for i, t in ipairs(tr.trades) do
			local row = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, -12, 0, 92), LayoutOrder = i, Parent = scroll })
			UI.Corner(row, 8)
			local get = t.get
			local def = get.item and ItemDB.Get(get.item)
			if def then
				local tile = itemTile(row, { uid = "trade" .. i, id = def.id, qty = get.qty or 1 }, function() end)
				if tile then
					tile.Position = UDim2.fromOffset(4, 4)
				end
			else
				UI.Text(row, COIN, 40, T.Gold, "Display", { Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(84, 84), TextXAlignment = Enum.TextXAlignment.Center })
			end
			local title = def and (def.name .. ((get.qty or 1) > 1 and (" x" .. get.qty) or "")) or (UI.Format(get.beli) .. " Doubloons")
			local nm = UI.Text(row, title, 18, T.Text, "Display", { Position = UDim2.fromOffset(100, 10), Size = UDim2.new(1, -250, 0, 24), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
			if def then
				UI.RarityText(nm, def.rarity)
			end
			-- what it costs: each part green when you have enough, red when not
			local parts, ok = {}, true
			for k, n in pairs(t.give) do
				if k ~= "beli" then
					local have = ownedCount(k)
					local d = ItemDB.Get(k)
					ok = ok and have >= n
					table.insert(parts, UI.Colored(n .. "x " .. (d and d.name or k) .. " (" .. have .. ")", have >= n and T.Green or T.Red))
				end
			end
			if t.give.beli then
				local enough = (State.profile and State.profile.beli or 0) >= t.give.beli
				ok = ok and enough
				table.insert(parts, UI.Colored(COIN .. " " .. UI.Format(t.give.beli), enough and T.Green or T.Red))
			end
			local cost = UI.Text(row, table.concat(parts, "   +   "), 14, T.TextSoft, "Semi", { Position = UDim2.fromOffset(100, 40), Size = UDim2.new(1, -250, 0, 44), RichText = true })
			cost.TextYAlignment = Enum.TextYAlignment.Top
			local _, h = UI.Button(row, "TRADE", ok and T.Green or T.Red, UDim2.fromOffset(130, 48), function()
				req("IslandTrade", { island = island, i = i }, "Purchase")
			end)
			h.AnchorPoint = Vector2.new(1, 0.5)
			h.Position = UDim2.new(1, -10, 0.5, 0)
		end
		if keep then
			scroll.CanvasPosition = keep
		end
	end
	render()
	onProfile(win, render)
end

-- ===================== SWORD MASTER (0.1.57, Whetstone Isle) =====================
-- the three sword styles (Config/SwordStyles): LEARN here, USE any learned one (also key 8 anywhere)
function Panels.SwordMaster()
	local Styles = require(Shared.Config.SwordStyles)
	local Classes = require(Shared.Config.Classes).Classes
	local win = UI.Window("SwordMaster", "Master Ironreed", UDim2.fromOffset(660, 560), T.Red, "⚔️")
	if not require(Shared.Config.Styles).Learned(State.profile, "Swordsman") then
		Audio.Play2D("Voice_Swordsman") -- 0.1.446: Master Ironreed greets you out loud
	end
	local body = win.body
	local function render()
		local p = State.profile
		clear(body)
		UI.List(body, nil, 8)
		-- 0.1.437 (owner): the dojo is the Sword Style trainer too: learn the style (+ a katana once) before the forms
		local StyleCfg = require(Shared.Config.Styles)
		local tr = StyleCfg.Trainers.Swordsman
		local known = StyleCfg.Learned(p, "Swordsman")
		local gifted = p and type(p.styleGifts) == "table" and p.styleGifts.Swordsman == true
		local giftDef = ItemDB.Get(StyleCfg.List.Swordsman.item)
		local open = not known or (giftDef and not gifted and type(p and p.styles) == "table")
		UI.Text(body, not known and tr.lines.greet or open and tr.lines.gift or tr.lines.done, 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 1 })
		if open then
			local _, h = UI.Button(body, known and ("TAKE " .. string.upper(giftDef.name)) or "LEARN THE SWORD STYLE", "primary", UDim2.fromOffset(320, 48), function()
				if req("LearnStyle", { style = "Swordsman" }).ok then
					UI.Toast(tr.lines.teach, "good")
				end
			end)
			h.LayoutOrder = 1
		end
		local cur = Styles.Current(p)
		for i, id in ipairs(Styles.Order) do
			local st = Styles.Styles[id]
			local row = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, -8, 0, 128), LayoutOrder = 1 + i, Parent = body })
			UI.Corner(row, 8)
			UI.Icon(row, st.icon, 72, { Position = UDim2.fromOffset(12, 28) })
			local col = Classes[st.arts] and Classes[st.arts].color or T.Text
			UI.Text(row, st.name, 20, col, "Display", { Position = UDim2.fromOffset(100, 8), Size = UDim2.new(1, -260, 0, 26), TextWrapped = false })
			UI.Text(row, st.desc, 14, T.TextSoft, "Semi", { Position = UDim2.fromOffset(100, 36), Size = UDim2.new(1, -260, 0, 44) })
			local learned = Styles.Learned(p, id)
			local note, color, label, fn
			if id == cur then
				note, color, label = "In use", T.Gold, "IN USE"
			elseif learned then
				note, color, label = "Learned", T.Green, "USE"
				fn = function()
					req("SwordStyle", { op = "use", style = id }, "Purchase")
				end
			else
				local need = st.need
				local ok, why, kind = Styles.CanLearn(p, id)
				note = string.format("Needs %s Arts Lv.%d  +  %s %s", Classes[need.arts] and Classes[need.arts].name or need.arts, need.lv, COIN, UI.Format(need.beli))
				if not ok then
					note = note .. "\n" .. why
				end
				color, label = ok and T.Green or T.Red, "LEARN"
				fn = function()
					req("SwordStyle", { op = "learn", style = id }, "Purchase")
				end
				if kind == "trial" then -- 0.1.75: the master's spar comes before the lesson
					color, label = T.Gold, "TRIAL"
					fn = function()
						if req("SwordStyle", { op = "trial", style = id }).ok then
							win:Destroy()
						end
					end
				end
			end
			UI.Text(row, note, 13, color, "Semi", { Position = UDim2.fromOffset(100, 82), Size = UDim2.new(1, -260, 0, 40) })
			local _, h = UI.Button(row, label, color, UDim2.fromOffset(130, 48), fn or function() end)
			h.AnchorPoint = Vector2.new(1, 0.5)
			h.Position = UDim2.new(1, -10, 0.5, 0)
		end
		UI.Text(body, "Styles change how you fight with ANY sword. Switch between learned styles anywhere with key 8.", 13, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 9 })
	end
	render()
	onProfile(win, render)
end

-- ===================== DUNGEON =====================
function Panels.Dungeon(args)
	local d = Dungeons[args and args.dungeonId or "CircusTent"]
	if not d then
		return
	end
	local win = UI.Window("Dungeon", d.name, UDim2.fromOffset(560, 400), T.Purple, "🏰")
	UI.List(win.body, nil, 10)
	UI.Text(win.body, "Min Lv." .. d.minLevel .. "  •  Party up to " .. d.maxParty .. "  •  " .. (d.timeLimit // 60) .. " min limit  •  " .. (d.cooldown // 60) .. " min cooldown", 16, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 40) })
	UI.Section(win.body, "🌊", #d.waves .. " Waves + Boss", T.Purple)
	UI.Text(win.body, "Rewards: " .. COIN .. " " .. UI.Format(d.reward.beli) .. "  •  " .. UI.Format(d.reward.exp) .. " EXP  •  refine materials", 16, T.Gold, "Bold")
	UI.Button(win.body, "⚔️ ENTER (whole party)", "primary", UDim2.new(1, 0, 0, 56), function() -- 0.1.301: the main action, not a red danger button
		local res = req("DungeonEnter", { id = args.dungeonId })
		if res.ok then
			win:Destroy()
		end
	end)
end

-- ===================== PARTY / PLAYERS =====================
-- GUI v2 phase C (0.1.309): the Party tab of the Crew window. Member cards (colour dot = the same colour as on the
-- HUD party list and the World Map pins, Lv, HP / SP, how far away), KICK for the leader, invite by name, and the
-- players in this server with Invite / Duel.
local function partyPage(body)
	local live = {} -- userId -> { hp = bar, sp = bar, far = label }
	local function render()
		clear(body)
		live = {}
		UI.List(body, nil, 6)
		local members = PartyColors.Members()
		UI.Section(body, "👥", "Your Party", T.Green, #members > 0 and (#members .. " / 6  shared EXP") or "shared EXP")
		local meLeader = false
		for _, m in ipairs(members) do
			if m.userId == player.UserId and m.leader then
				meLeader = true
			end
		end
		if #members == 0 then
			UI.Text(body, "You are not in a party. Invite someone below: party members share EXP when they fight close together.", 15, T.TextSoft, "Semi", { Size = UDim2.new(1, -8, 0, 40), TextWrapped = true })
		else
			for _, m in ipairs(members) do
				local col = PartyColors.Of(m.userId)
				local card = UI.Card(body, UDim2.new(1, -8, 0, 58))
				card.Name = "Member"
				local dot = New("Frame", { Name = "Dot", BackgroundColor3 = col, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(14, 14), Parent = card })
				UI.Stroke(dot, Color3.new(0, 0, 0), 2)
				local pl = Players:GetPlayerByUserId(m.userId)
				local lv = pl and pl:GetAttribute("Level")
				UI.Text(card, (m.leader and "★ " or "") .. tostring(m.name) .. (m.userId == player.UserId and "  (you)" or ""), 16, m.leader and T.Gold or T.Text, "Bold", { Position = UDim2.fromOffset(32, 6), Size = UDim2.new(0.42, -32, 0, 20), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
				UI.Text(card, lv and ("Lv." .. lv) or "", 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(32, 30), Size = UDim2.new(0.2, 0, 0, 18), TextWrapped = false })
				local far = UI.Text(card, "", 13, T.TextSoft, "Semi", { Position = UDim2.new(0.2, 32, 0, 30), Size = UDim2.new(0.22, -32, 0, 18), TextWrapped = false })
				local hp = UI.Bar(card, Color3.fromRGB(215, 40, 44), UDim2.new(0.34, 0, 0, 16), "", 0)
				hp.back.Position = UDim2.new(0.42, 0, 0, 8)
				local sp = UI.Bar(card, Color3.fromRGB(50, 120, 235), UDim2.new(0.34, 0, 0, 16), "", 0)
				sp.back.Position = UDim2.new(0.42, 0, 0, 32)
				live[m.userId] = { hp = hp, sp = sp, far = far }
				if meLeader and m.userId ~= player.UserId then
					local _, kh = UI.Button(card, "KICK", T.Red, UDim2.fromOffset(84, 36), function()
						UI.Confirm("Remove " .. tostring(m.name) .. " from the party?", function()
							req("PartyKick", { userId = m.userId })
						end)
					end)
					kh.AnchorPoint = Vector2.new(1, 0.5)
					kh.Position = UDim2.new(1, -8, 0.5, 0)
				end
			end
			UI.Button(body, "Leave Party", T.Red, UDim2.fromOffset(170, 40), function()
				req("PartyLeave")
			end)
		end
		-- invite by name (any player in this server; the first name that starts with what you typed)
		local inv = New("Frame", { Name = "InviteRow", BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 42), Parent = body })
		local box = New("TextBox", { Size = UDim2.new(1, -170, 1, 0), PlaceholderText = "Player name", Text = "", ClearTextOnFocus = false, FontFace = UI.Fonts.Bold, TextSize = 18, TextColor3 = T.Text, PlaceholderColor3 = T.TextSoft, BackgroundColor3 = T.PanelDeep, Parent = inv })
		UI.Corner(box, 6)
		UI.Stroke(box, T.Edge, 2)
		local _, ih = UI.Button(inv, "INVITE", T.Green, UDim2.fromOffset(160, 42), function()
			local q = string.lower(box.Text)
			if #q < 2 then
				return
			end
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl ~= player and (string.sub(string.lower(pl.Name), 1, #q) == q or string.sub(string.lower(pl.DisplayName), 1, #q) == q) then
					local res = req("PartyInvite", { userId = pl.UserId })
					if res.ok then
						box.Text = ""
					end
					return
				end
			end
			UI.Toast("Nobody by that name in this server", "bad")
		end)
		ih.AnchorPoint = Vector2.new(1, 0)
		ih.Position = UDim2.fromScale(1, 0)
		UI.Section(body, "🌐", "Players Here", T.Ocean)
		local list = UI.Scroll(body, UDim2.new(1, 0, 0, 220))
		UI.List(list, nil, 4)
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= player then
				local row = UI.Card(list, UDim2.new(1, -12, 0, 48))
				UI.Pad(row, 8)
				local f = pl:GetAttribute("Faction") or "None"
				UI.Text(row, pl.DisplayName .. "  Lv." .. (pl:GetAttribute("Level") or 1) .. "  " .. (pl:GetAttribute("ClassName") or ""), 16, f == "Marine" and T.Marine or (f == "Pirate" and T.Pirate or T.Text), "Bold")
				local _, h1 = UI.Button(row, "Invite", T.Green, UDim2.fromOffset(78, 32), function()
					req("PartyInvite", { userId = pl.UserId })
				end)
				h1.Position = UDim2.new(1, -164, 0, -2)
				local _, h2 = UI.Button(row, "Duel", T.Red, UDim2.fromOffset(78, 32), function()
					req("DuelRequest", { userId = pl.UserId })
				end)
				h2.Position = UDim2.new(1, -80, 0, -2)
			end
		end
	end
	render()
	local conn = State.Changed:Connect(function(k)
		if k == "party" then
			render()
		end
	end)
	body.Destroying:Connect(function()
		conn:Disconnect()
	end)
	-- live HP / SP / distance while the tab is open
	task.spawn(function()
		while body.Parent do
			local myRoot = PartyColors.Root(player.UserId)
			for uid, w in pairs(live) do
				local hpK, spK = PartyColors.Vitals(uid)
				w.hp:Set(hpK, "HP " .. math.floor(hpK * 100 + 0.5) .. "%")
				w.sp:Set(spK, "SP " .. math.floor(spK * 100 + 0.5) .. "%")
				local root = PartyColors.Root(uid)
				if uid == player.UserId then
					w.far.Text = ""
				elseif root and myRoot then
					w.far.Text = math.floor((root.Position - myRoot.Position).Magnitude) .. " m"
				else
					w.far.Text = "far away"
				end
			end
			task.wait(0.5)
		end
	end)
end

-- ===================== CREW WINDOW =====================
-- GUI v2 phase C (0.1.309, owner): Sailors (your NPC crew) + Party + Crew (the player crew / guild) in ONE "Crew"
-- window with a tab bar. The old window ids open it on their tab: Panels.Sailors / Party / Guild, the Sailors key
-- (tap) and the menu wheel's Crew tile. The page frame is rebuilt on every tab switch (each page cleans up on Destroying).
local crewWinTab = "sailors"
function Panels.Crew(args)
	args = type(args) == "table" and args or {}
	if args.tab == "sailors" or args.tab == "party" or args.tab == "guild" then
		crewWinTab = args.tab
	end
	local win = UI.Window("Crew", "Crew", UDim2.fromOffset(900, 680), T.Ocean, "🧑‍✈️")
	local body = win.body
	local page, bar
	local function show(tab)
		crewWinTab = tab
		if bar then
			bar:Destroy()
		end
		if page then
			page:Destroy()
		end
		bar = UI.TabBar(body, { { "sailors", "🧑‍✈️", "Sailors" }, { "party", "👥", "Party" }, { "guild", "🏴", "Crew" } }, tab, function(id)
			if id ~= crewWinTab then
				show(id)
			end
		end)
		bar.Name = "CrewTabs"
		local top = bar.Size.Y.Offset + 4
		page = New("Frame", { Name = "CrewPage", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, top), Size = UDim2.new(1, 0, 1, -top), Parent = body })
		if tab == "sailors" then
			CrewPanelUI.Build(page)
		elseif tab == "party" then
			partyPage(page)
		else
			guildPage(page, args.guild)
		end
	end
	show(crewWinTab)
end
Panels.Party = function()
	Panels.Crew({ tab = "party" })
end
Panels.Guild = function(args)
	Panels.Crew({ tab = "guild", guild = args })
end

-- ===================== AUTO BATTLE (v0.25.44, owner: the gear next to the AUTO / MANUAL switch) =====================
function Panels.AutoBattle()
	local win = UI.Window("AutoBattle", "Auto Battle", UDim2.fromOffset(560, 250), T.Green, "autobattle")
	local ab = GameConfig.AutoBattle
	local function render()
		clear(win.body)
		local p = State.profile
		if not p then
			return
		end
		p.settings = p.settings or {}
		local function stepper(y, label, value, onStep, hint)
			local row = UI.Card(win.body, UDim2.new(1, 0, 0, 70), T.PanelDeep)
			row.Position = UDim2.fromOffset(0, y)
			UI.Text(row, label, 18, T.Text, "Bold", { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(0.55, 0, 0, 26) })
			UI.Text(row, hint, 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(14, 38), Size = UDim2.new(0.55, 0, 0, 18) })
			for k, d in ipairs({ -1, 1 }) do
				local _, h = UI.Button(row, d < 0 and "-" or "+", "secondary", UDim2.fromOffset(48, 44), function() -- 0.1.301: calm steppers (were pink / green), like Stats
					onStep(d)
				end)
				h.AnchorPoint = Vector2.new(1, 0.5)
				h.Position = UDim2.new(1, k == 1 and -142 or -10, 0.5, -2)
			end
			UI.Text(row, value, 22, T.Gold, "Number", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -62, 0.5, 0), Size = UDim2.fromOffset(78, 30), TextXAlignment = Enum.TextXAlignment.Center })
		end
		local radius = State.SearchRadius()
		stepper(0, "Search range", radius .. "", function(d)
			local v = math.clamp(radius + d * 5, ab.MinRadius, ab.SearchRadius)
			p.settings.autoRadius = v
			State.Fire("profile")
			task.spawn(req, "SetAutoSettings", { autoRadius = v })
		end, "how far Auto Battle looks for monsters (studs)")
		-- (v0.25.55: "Eat below" moved to the gear on the F1 / F2 potion slots, Panels.Potion)
		UI.Text(win.body, "Auto Battle never wanders more than " .. ab.LeashRadius .. " studs from where it started. Pick the skill sets it may use in Skills -> Skill Sets (AUTO ON / OFF). Potions: the gear on the F1 / F2 slots.", 14, T.TextSoft, "Semi", { Position = UDim2.fromOffset(4, 80), Size = UDim2.new(1, -8, 0, 60) })
	end
	render()
	onProfile(win, render)
end

-- ===================== POTION SLOT (v0.25.55, owner reference) =====================
-- The gear on the F1 (HP) / F2 (SP) hotbar slot: pick Auto or one potion, and the HP / SP % it drinks below by itself
-- (0 = off). Settings hpItem / spItem / hpPct / spPct (SetAutoSettings); Combat.PotionPick / autoPotion read them.
function Panels.Potion(args)
	local kind = args and args.kind == "sp" and "sp" or "hp"
	local Combat = require(script.Parent.Parent.Controllers.Combat)
	local label = kind == "hp" and "HP" or "SP"
	local color = kind == "hp" and T.Red or T.Ocean
	local win = UI.Window("Potion", label .. " potion", UDim2.fromOffset(500, 300), color, kind == "hp" and "meat_s" or "grog_s")
	local potions = {}
	for _, id in ipairs(ItemDB.Shop) do
		if Combat.PotionPower(ItemDB.Get(id), kind) then
			table.insert(potions, id)
		end
	end
	local function render()
		clear(win.body)
		local p = State.profile
		if not p then
			return
		end
		p.settings = p.settings or {}
		local pick = p.settings[kind .. "Item"] or "Auto"
		local pct = p.settings[kind .. "Pct"] or Combat.POTION_PCT[kind]
		UI.Text(win.body, "Choose the " .. label .. " potion to use", 15, T.Text, "Bold", { Size = UDim2.new(1, 0, 0, 24), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
		local row = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 92), Parent = win.body })
		UI.List(row, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center)
		local _, byId = Combat.PotionsOwned(kind)
		local function choose(id)
			p.settings[kind .. "Item"] = id
			State.Fire("profile")
			task.spawn(req, "SetAutoSettings", { [kind .. "Item"] = id })
			render()
		end
		for _, id in ipairs({ "Auto", table.unpack(potions) }) do
			local on = pick == id
			local b = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = on and Color3.fromRGB(255, 244, 214) or Color3.fromRGB(232, 222, 200), Size = UDim2.fromOffset(86, 86), Parent = row })
			UI.Corner(b, 12)
			UI.Stroke(b, on and T.Green or T.Edge, on and 4 or 2)
			UI.Tactile(b)
			if id == "Auto" then
				UI.Text(b, "Auto", 18, T.Edge, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
			else
				local def = ItemDB.Get(id)
				New("ImageLabel", { BackgroundTransparency = 1, Image = UI.ItemIconId(def) or "", ScaleType = Enum.ScaleType.Fit, Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 1, -24), Parent = b })
				local n = byId[id] and byId[id].qty or 0
				local q = UI.Text(b, tostring(n), 15, n > 0 and Color3.new(1, 1, 1) or T.Red, "Number", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -2), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Center })
				New("UIStroke", { Color = T.Edge, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = q })
				UI.Tooltip(b, function()
					return "<b>" .. def.name .. "</b>\n" .. (def.desc or ""), color
				end)
			end
			b.Activated:Connect(function()
				choose(id)
			end)
		end
		-- auto drink threshold: drag the knob (steps of 5%), all the way left = off
		UI.Text(win.body, "Auto drink when " .. label, 14, T.Text, "Bold", { Position = UDim2.fromOffset(6, 136), Size = UDim2.new(0.62, 0, 0, 22), TextWrapped = false })
		local valueText = UI.Text(win.body, "", 14, T.Gold, "Bold", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 136), Size = UDim2.new(0.36, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
		local track = New("Frame", { BackgroundColor3 = T.PanelDeep, Position = UDim2.fromOffset(6, 168), Size = UDim2.new(1, -12, 0, 22), Active = true, Parent = win.body })
		UI.Corner(track, 8)
		UI.Stroke(track, T.Edge, 2)
		local fill = New("Frame", { BackgroundColor3 = color, Size = UDim2.fromScale(0, 1), Parent = track })
		UI.Corner(fill, 8)
		for _, t in ipairs({ 0.25, 0.5, 0.75 }) do
			New("Frame", { BackgroundColor3 = T.Edge, BackgroundTransparency = 0.3, BorderSizePixel = 0, Position = UDim2.new(t, -1, 0.2, 0), Size = UDim2.new(0, 2, 0.6, 0), Parent = track })
		end
		local knob = New("Frame", { BackgroundColor3 = T.Gold, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(16, 32), ZIndex = 3, Parent = track })
		UI.Corner(knob, 4)
		UI.Stroke(knob, T.Edge, 2)
		local function show(v)
			fill.Size = UDim2.fromScale(v / 100, 1)
			knob.Position = UDim2.fromScale(v / 100, 0.5)
			valueText.Text = v > 0 and ("Below " .. v .. "%") or "Off"
		end
		show(pct)
		local dragging, value = false, pct
		local function setFrom(x)
			local k = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
			value = math.clamp(math.floor(k * 20 + 0.5) * 5, 0, 95)
			show(value)
		end
		track.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				setFrom(input.Position.X)
			end
		end)
		local UIS = game:GetService("UserInputService")
		local moved = UIS.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				setFrom(input.Position.X)
			end
		end)
		local ended = UIS.InputEnded:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				dragging = false
				p.settings[kind .. "Pct"] = value
				State.Fire("profile")
				task.spawn(req, "SetAutoSettings", { [kind .. "Pct"] = value })
			end
		end)
		track.Destroying:Connect(function()
			moved:Disconnect()
			ended:Disconnect()
		end)
		UI.Text(win.body, "Drinks by itself in Auto Battle and in manual play. Auto = the smallest potion that fills the gap.", 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(6, 200), Size = UDim2.new(1, -12, 0, 36) })
	end
	render()
end

-- ===================== MARKET (buyer) =====================
function Panels.Stall(args)
	local res = Net.Request("StallView", { sellerId = args.sellerId })
	if not res.ok then
		UI.Toast(res.msg or "This stall is closed", "bad")
		return
	end
	local data = res.data
	local win = UI.Window("Stall", data.title, UDim2.fromOffset(820, 600), T.Orange, "🏪")
	local pearlStall = data.currency == "pearls"
	local CUR = pearlStall and PearlsCfg.Icon or COIN
	local have = pearlStall and (State.profile.pearls or 0) or State.profile.beli
	UI.Text(win.body, "Seller: " .. data.seller .. "   •   You have " .. CUR .. " " .. UI.Format(have) .. (pearlStall and " tradable Gems" or ""), 16, T.TextSoft, "Semi")
	local grid = shopGrid(win.body, UDim2.new(1, 0, 1, -32))
	grid.Position = UDim2.fromOffset(0, 32)
	local items = {}
	for i, it in ipairs(data.items) do
		if it.qty > 0 and ItemDB.ForEntry(it) then
			it.i = i
			table.insert(items, it)
		end
	end
	byRarity(items, function(x)
		return ItemDB.Get(x.id)
	end)
	for order, it in ipairs(items) do
		shopCard(grid, { def = ItemDB.ForEntry(it), entry = it, order = order, qty = it.qty, price = CUR .. " " .. UI.Format(it.price), buttons = { { "BUY", have >= it.price and T.Green or T.Red, function()
			local r = req("StallBuy", { sellerId = args.sellerId, index = it.index, qty = 1 }, "Purchase")
			if r.ok then
				win:Destroy()
				Panels.Stall(args)
			end
		end } } })
	end
end

-- ===================== MARKET (seller) =====================
function Panels.StallSetup()
	local win = UI.Window("StallSetup", "Your Stall", UDim2.fromOffset(820, 620), T.Orange, "🏪")
	if State.stall and State.stall.open then
		-- v0.25.43 (owner): manage an open stall (also from its counter): your listed items first (REMOVE takes one
		-- back), then your bag (set a price, ADD lists it), CLOSE STALL at the bottom returns everything unsold
		local body = win.body
		local function alive()
			return win.frame.Parent ~= nil
		end
		local function render()
			if not alive() then
				return
			end
			local st = State.stall
			if not st or not st.open then
				win:Destroy()
				return
			end
			clear(body)
			local cur = st.currency == "pearls" and PearlsCfg.Icon or COIN
			local listed = 0
			for _, it in ipairs(st.items or {}) do
				if it.qty > 0 then
					listed += 1
				end
			end
			UI.Text(body, st.title, 22, T.Gold, "Display", { Position = UDim2.fromOffset(0, 4), Size = UDim2.new(0.55, 0, 0, 30) })
			UI.Text(body, listed .. " listed  •  ADD bag items to sell more", 14, T.TextSoft, "Semi", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 10), Size = UDim2.new(0.45, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Right })
			local grid = shopGrid(body, UDim2.new(1, 0, 1, -104))
			grid.Position = UDim2.fromOffset(0, 40)
			local order = 0
			for _, it in ipairs(st.items or {}) do
				local def = ItemDB.ForEntry(it)
				if it.qty > 0 and def then
					order += 1
					local card = shopCard(grid, { def = def, entry = it, order = order, qty = it.qty, price = cur .. " " .. UI.Format(it.price), buttons = { { "REMOVE", T.Red, function()
						req("StallRemove", { index = it.index })
					end } } })
					UI.Text(card, "ON SALE", 12, T.Green, "Display", { Position = UDim2.fromOffset(6, 4), Size = UDim2.fromOffset(80, 16), ZIndex = 5 })
				end
			end
			local p = State.profile
			local bag = {}
			for i, e in ipairs(p.inventory) do
				local def = ItemDB.ForEntry(e)
				if def and not equippedUid(e.uid) then
					table.insert(bag, { e = e, def = def, i = i })
				end
			end
			byRarity(bag, function(x)
				return x.def
			end)
			for _, b in ipairs(bag) do
				order += 1
				local box
				local _, bx = shopCard(grid, { def = b.def, entry = b.e, order = order, qty = b.e.qty or 1, priceBox = tostring(b.def.price or 100), buttons = { { "ADD", T.Green, function()
					req("StallAdd", { uid = b.e.uid, price = tonumber(box.Text) or 0, qty = b.e.qty or 1 })
				end } } })
				box = bx
			end
			local _, h = UI.Button(body, "CLOSE STALL", T.Red, UDim2.new(1, 0, 0, 52), function()
				req("StallClose")
				win:Destroy()
			end)
			h.Position = UDim2.new(0, 0, 1, -54)
		end
		render()
		local conn = State.Changed:Connect(function(k)
			if k == "stall" or k == "profile" then
				render()
			end
		end)
		win.frame.Destroying:Connect(function()
			conn:Disconnect()
		end)
		return
	end
	local currency = "beli"
	local curRow = New("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0.62, 0, 0, 0), Size = UDim2.new(0.38, 0, 0, 44), Parent = win.body })
	local function drawCurrency()
		for _, c in ipairs(curRow:GetChildren()) do
			c:Destroy()
		end
		UI.TabBar(curRow, { { "beli", COIN, "Doubloons", T.Gold }, { "pearls", PearlsCfg.Icon, "Pearls", T.Ocean } }, currency, function(id)
			currency = id
			drawCurrency()
			if id == "pearls" then
				UI.Toast("Gem stalls: Lv." .. PearlsCfg.Trade.MinLevel .. "+, " .. math.floor(PearlsCfg.Trade.TaxRate * 100) .. "% tax, " .. math.floor(PearlsCfg.Trade.ListingFeeRate * 100) .. "% listing fee, items held " .. PearlsCfg.Trade.LockHours .. "h can't be listed", "info")
			end
		end, 36)
	end
	drawCurrency()
	-- v0.25.42 (owner): the same cards as the Shop: set a price on a card, Pick it, then OPEN STALL. The header row
	-- sits inside the body (it used to poke up into the title plaque)
	local title = New("TextBox", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(0.6, -8, 0, 40), PlaceholderText = "Stall name, e.g. Cheap Cards!", Text = "", FontFace = UI.Fonts.Bold, TextSize = 20, TextColor3 = T.Text, PlaceholderColor3 = T.TextSoft, BackgroundColor3 = T.PanelDeep, Parent = win.body })
	UI.Corner(title, 10)
	UI.Stroke(title, T.Edge, 2.5)
	curRow.Position = UDim2.new(0.6, 0, 0, 4)
	curRow.Size = UDim2.new(0.4, 0, 0, 44)
	local grid = shopGrid(win.body, UDim2.new(1, 0, 1, -118))
	grid.Position = UDim2.fromOffset(0, 54)
	local chosen = {}
	local p = State.profile
	local list = {}
	for i, e in ipairs(p.inventory) do
		local def = ItemDB.ForEntry(e)
		if def and not equippedUid(e.uid) then
			table.insert(list, { e = e, def = def, i = i })
		end
	end
	byRarity(list, function(x)
		return x.def
	end)
	for order, it in ipairs(list) do
		local e = it.e
		local pickBtn, price -- (set right below; the click comes later)
		local _, box, btns = shopCard(grid, { def = it.def, entry = e, order = order, qty = e.qty or 1, priceBox = tostring(it.def.price or 100), buttons = { { "PICK", T.Grey, function()
			local on = not chosen[e.uid]
			chosen[e.uid] = on and price or nil
			UI.SetButtonColor(pickBtn, on and T.Green or T.Grey)
			pickBtn.Text = on and "LISTED" or "PICK"
		end } } })
		pickBtn, price = btns[1], box
	end
	local _, h = UI.Button(win.body, "OPEN STALL", T.Green, UDim2.new(1, 0, 0, 52), function()
		local items = {}
		for uid, box in pairs(chosen) do
			local e = Formulas.FindItem(p, uid)
			table.insert(items, { uid = uid, price = tonumber(box.Text) or 0, qty = e and e.qty or 1 })
		end
		local res = req("StallOpen", { title = title.Text ~= "" and title.Text or (player.DisplayName .. "'s Stall"), items = items, currency = currency }, "Purchase")
		if res.ok then
			win:Destroy()
		end
	end)
	h.Position = UDim2.new(0, 0, 1, -54)
end


-- ===================== SETTINGS =====================
-- Anime-Vanguards-style: category sidebar on the left, toggle rows on the right
local settingsCategory = "General"
local devTarget = "" -- Dev tab target player (kept while the window is reopened; "" = yourself)

-- ===================== COUNCIL (0.1.129, docs/Plan-Council.md) =====================
-- Settings -> Council: only for the Tidecrown Sovereign and the five Elder seats (CouncilService checks every request
-- on the server: this tab only shows the buttons). Mask / robe toggle, announce, world events, grant a Special title.
local CouncilCfg = require(ReplicatedStorage.Shared.Config.Council)
local CouncilCtl = require(script.Parent.Parent.Controllers.Council)
local councilTitle = CouncilCfg.GrantTitles[1] -- picked title to grant (kept while the window is reopened)
local councilGrantTo = ""

local function councilTab(list, rerender)
	local D = UI.Dark
	local role = CouncilCtl.Role()
	local st = CouncilCtl.State
	if not role then
		UI.Text(list, "You hold no seat of " .. CouncilCfg.CouncilName .. ".", 15, D.soft, "Semi")
		return
	end
	local seat = role == "elder" and CouncilCfg.SeatById[st.seat or ""] or nil
	local color = seat and seat.color or CouncilCfg.Sovereign.color
	local name = seat and seat.name or CouncilCfg.Sovereign.title
	local shownNow = st.shown == true
	-- who you are + the mask / robe toggle
	local head = New("Frame", { BackgroundColor3 = D.tab, Size = UDim2.new(1, -8, 0, 92), Parent = list })
	UI.Corner(head, 6)
	UI.Stroke(head, color, 2)
	UI.Text(head, (seat and seat.icon or "👑") .. "  " .. name, 22, color, "Display", { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -230, 0, 30), TextWrapped = false })
	local status = role == "sovereign"
			and (shownNow and "UNMASKED: crown, aura and your title for all to see." or "MASKED: you look like any other sailor.")
		or (shownNow and "ROBED: your seat's title and aura are showing." or "MASKED: nobody knows you sit on the council.")
	UI.Text(head, status, 14, D.text, "Semi", { Position = UDim2.fromOffset(14, 42), Size = UDim2.new(1, -230, 0, 44) })
	local label = role == "sovereign" and (shownNow and "Put the mask on" or "Unmask") or (shownNow and "Hide the robe" or "Wear the robe")
	local _, th = UI.Button(head, label, shownNow and D.track or color, UDim2.fromOffset(196, 52), function()
		req("Council", { op = "mask", on = not shownNow })
	end)
	th.AnchorPoint = Vector2.new(1, 0.5)
	th.Position = UDim2.new(1, -12, 0.5, -2)
	if role == "sovereign" then
		UI.Text(list, "The first unmask in " .. math.floor(CouncilCfg.Sovereign.ceremonyGap / 60) .. " minutes darkens every sky and tells the whole server.", 13, D.soft, "Semi", { Size = UDim2.new(1, -8, 0, 36) })
	end
	-- live cooldown lines (Elders only; the ruler has none)
	local timers = {}
	local function timerLine(key, what)
		local t = UI.Text(list, "", 13, D.gold, "Semi", { Size = UDim2.new(1, -8, 0, 20) })
		table.insert(timers, { t = t, key = key, what = what })
	end
	-- 1. announce
	UI.Section(list, "📢", "Announce", color)
	local arow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 46), Parent = list })
	local abox = New("TextBox", { Size = UDim2.new(1, -170, 1, 0), PlaceholderText = "A message for the whole server (" .. CouncilCfg.Announce.maxLen .. " max)", Text = "", ClearTextOnFocus = false,
		FontFace = UI.Fonts.Bold, TextSize = 16, TextColor3 = D.text, PlaceholderColor3 = D.soft, BackgroundColor3 = D.pill, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = arow })
	UI.Corner(abox, 6)
	UI.Stroke(abox, D.line, 2)
	UI.Pad(abox, 8)
	local _, ah = UI.Button(arow, "Announce", color, UDim2.fromOffset(160, 42), function()
		local text = string.sub(abox.Text, 1, CouncilCfg.Announce.maxLen * 4)
		if req("Council", { op = "announce", text = text }).ok then
			abox.Text = ""
		end
	end)
	ah.AnchorPoint = Vector2.new(1, 0)
	ah.Position = UDim2.new(1, 0, 0, 0)
	if role == "elder" then
		timerLine("ann", "Next announcement")
	end
	-- 2. world events
	UI.Section(list, "🌊", "Call a World Event", color)
	local evs = {}
	for _, e in ipairs(CouncilCfg.Events) do
		if role == "sovereign" or not e.sovereignOnly then
			table.insert(evs, e)
		end
	end
	local grid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, math.ceil(#evs / 2) * 54), Parent = list })
	New("UIGridLayout", { CellSize = UDim2.new(0.5, -8, 0, 46), CellPadding = UDim2.fromOffset(8, 8), Parent = grid })
	for _, e in ipairs(evs) do
		UI.Button(grid, e.name, color, nil, function()
			req("Council", { op = "event", id = e.id })
		end)
	end
	local lines = {}
	for _, e in ipairs(evs) do
		table.insert(lines, e.name .. ": " .. e.desc)
	end
	UI.Text(list, table.concat(lines, "\n"), 13, D.soft, "Semi", { Size = UDim2.new(1, -8, 0, #lines * 18 + 6) })
	if role == "elder" then
		UI.Text(list, "One event per " .. math.floor(CouncilCfg.EventCooldown / 60) .. " minutes, and only while no other world event runs.", 13, D.soft, "Semi", { Size = UDim2.new(1, -8, 0, 20) })
		timerLine("ev", "Next world event")
	end
	-- 3. grant a Special title
	UI.Section(list, "🏅", "Grant a Title", color)
	local grow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 46), Parent = list })
	local gbox = New("TextBox", { Size = UDim2.new(1, -170, 1, 0), PlaceholderText = "Player name", Text = councilGrantTo, ClearTextOnFocus = false,
		FontFace = UI.Fonts.Bold, TextSize = 16, TextColor3 = D.text, PlaceholderColor3 = D.soft, BackgroundColor3 = D.pill, TextXAlignment = Enum.TextXAlignment.Left, Parent = grow })
	UI.Corner(gbox, 6)
	UI.Stroke(gbox, D.line, 2)
	UI.Pad(gbox, 8)
	gbox.FocusLost:Connect(function()
		councilGrantTo = string.sub(gbox.Text, 1, 40)
	end)
	local tgrid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, math.ceil(#CouncilCfg.GrantTitles / 2) * 54), Parent = list })
	New("UIGridLayout", { CellSize = UDim2.new(0.5, -8, 0, 46), CellPadding = UDim2.fromOffset(8, 8), Parent = tgrid })
	for _, id in ipairs(CouncilCfg.GrantTitles) do
		local t = TitlesCfg.ById[id]
		if t then
			local on = councilTitle == id
			UI.Button(tgrid, t.name, on and Rarity.Get(t.tier).color or D.track, nil, function()
				councilTitle = id
				councilGrantTo = string.sub(gbox.Text, 1, 40)
				rerender()
			end)
		end
	end
	local _, gh = UI.Button(grow, "Grant", color, UDim2.fromOffset(160, 42), function()
		councilGrantTo = string.sub(gbox.Text, 1, 40)
		req("Council", { op = "grant", title = councilTitle, target = string.sub((gbox.Text:gsub("^%s+", ""):gsub("%s+$", "")), 1, 40) }, "Equip")
	end)
	gh.AnchorPoint = Vector2.new(1, 0)
	gh.Position = UDim2.new(1, 0, 0, 0)
	UI.Text(list, "The council can never create items, money, Gems or EXP, change stats, or kick anyone. Every act goes into the Sovereign's log.", 13, D.soft, "Semi", { Size = UDim2.new(1, -8, 0, 40) })
	-- keep the cooldown lines ticking; re-draw when the server pushes a new state
	local alive = true
	head.Destroying:Connect(function()
		alive = false
	end)
	local off = CouncilCtl.OnChange(function()
		if alive then
			rerender()
		end
	end)
	head.Destroying:Connect(off)
	task.spawn(function()
		while alive do
			for _, tm in ipairs(timers) do
				local left = CouncilCtl.Left(tm.key)
				tm.t.Text = left > 0 and string.format("%s in %d:%02d", tm.what, math.floor(left / 60), left % 60) or (tm.what .. ": ready")
			end
			task.wait(1)
		end
	end)
end

-- Developer tab: seat the council (target box + seat) and read the log
local councilSeatPick = CouncilCfg.Seats[1].id
local function councilDev(list, targetText)
	local D = UI.Dark
	UI.Section(list, "👑", "Elder Council", CouncilCfg.Sovereign.color)
	UI.Text(list, "Type a name in Target Player (or tap a chip), pick a seat, then Grant. Revoke empties the picked seat. Seats survive profile resets.", 13, D.soft, "Semi", { Size = UDim2.new(1, -8, 0, 40) })
	local grid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, math.ceil(#CouncilCfg.Seats / 3) * 62), Parent = list })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(176, 54), CellPadding = UDim2.fromOffset(8, 8), Parent = grid })
	local chips = {}
	local holders = {}
	local function paint()
		for id, b in pairs(chips) do
			local s = CouncilCfg.SeatById[id]
			local h = holders[id]
			b.Text = s.icon .. " " .. s.id .. "\n" .. (h and (h.holder .. (h.online and " (here)" or "")) or "empty")
			UI.SetButtonColor(b, councilSeatPick == id and s.color or D.track)
		end
	end
	for _, s in ipairs(CouncilCfg.Seats) do
		local b = UI.Button(grid, s.id, D.track, nil, function()
			councilSeatPick = s.id
			paint()
		end)
		b.TextSize = 13
		chips[s.id] = b
	end
	local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), Parent = list })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(176, 46), CellPadding = UDim2.fromOffset(8, 8), Parent = row })
	local logText
	local function refresh(n)
		local res = Net.Request("Council", { op = "info", n = n or 15 })
		if not (res.ok and type(res.data) == "table") then
			if logText then
				logText.Text = "Log: " .. tostring(res.msg or "not available")
			end
			return
		end
		holders = {}
		for _, s in ipairs(res.data.seats or {}) do
			if s.holder then
				holders[s.id] = s
			end
		end
		paint()
		if logText then
			local out = {}
			for _, e in ipairs(res.data.log or {}) do
				table.insert(out, string.format("%s  %s [%s] %s %s", os.date("%d/%m %H:%M", e.t or 0), tostring(e.n), tostring(e.r), tostring(e.a), tostring(e.i or "")))
			end
			logText.Text = #out == 0 and "Log: empty" or ("Log (" .. #out .. " of " .. tostring(res.data.total) .. ", newest first):\n" .. table.concat(out, "\n"))
			logText.Size = UDim2.new(1, -8, 0, math.max(1, #out + 1) * 17 + 8)
		end
	end
	UI.Button(row, "Grant Seat", CouncilCfg.Sovereign.color, nil, function()
		local t = targetText()
		if t == "" then
			UI.Toast("Type the player's name in Target Player first", "bad")
			return
		end
		req("Council", { op = "seat", seat = councilSeatPick, target = t })
		refresh()
	end)
	UI.Button(row, "Revoke Seat", T.Red, nil, function()
		req("Council", { op = "seat", seat = councilSeatPick, revoke = true })
		refresh()
	end)
	UI.Button(row, "Full Log (200)", D.track, nil, function()
		refresh(CouncilCfg.LogKeep)
	end)
	logText = UI.Text(list, "Log: loading...", 12, D.text, "Semi", { Size = UDim2.new(1, -8, 0, 24), TextYAlignment = Enum.TextYAlignment.Top })
	paint()
	task.spawn(refresh)
end
-- 0.1.215 (owner: "put the PvP setting in Settings, not on the bar"): the PvP state in words, for the Settings row
-- and the HUD pill. Returns text, tone ("forced" / "off" = OFF countdown / "safe" / "on"; nil = plain OFF), short
-- (the pill's caption)
function Panels.PvPStatus()
	local forced = player:GetAttribute("PvPForced")
	if forced then
		return "FORCED ON: " .. tostring(forced), "forced", "PVP FORCED"
	end
	local offAt = player:GetAttribute("PvPOffAt")
	local left = offAt and (offAt - workspace:GetServerTimeNow()) or 0
	if left > 0 then
		return "turning OFF in " .. math.ceil(left) .. " s (no PvP damage meanwhile)", "off", "PVP OFF IN " .. math.ceil(left)
	end
	local on = player:GetAttribute("PvPOn") == true
	local safe = player:GetAttribute("PvPSafe")
	if on and safe then
		return "ON, but " .. tostring(safe) .. " is safe: nobody can attack you here", "safe", "PVP ON - SAFE ZONE"
	end
	if on then
		return "ON: players with PvP ON can attack you (and your ship)", "on", "PVP ON"
	end
	return "OFF: players cannot hurt you or your ship", nil, nil
end

function Panels.Settings(args)
	if args and args.cat then
		settingsCategory = (args.cat == "Hotkeys" or args.cat == "Developer" or args.cat == "Council") and args.cat or "General"
	end
	-- 0.1.77 (owner reference: GPO settings): one dark panel, a scrolling list cut into sections
	-- (---- GRAPHICS ----, AUDIO, INTERFACE) with OFF / ON pills and slider bars; Hotkeys and Developer on tabs above
	local win = UI.Window("Settings", "Settings", UDim2.fromOffset(660, 620), T.Accent, nil, { dark = true })
	local D = UI.Dark
	-- 0.1.317 (S2 QA phone check): keyboard hotkeys mean nothing on a touch screen: no Hotkeys tab there
	local cats = UI.IsMobile and { "General" } or { "General", "Hotkeys" }
	if UI.IsMobile and settingsCategory == "Hotkeys" then
		settingsCategory = "General"
	end
	if CouncilCtl.Role() then -- 0.1.129: the Sovereign and the Elder seats
		table.insert(cats, "Council")
	end
	if RunService:IsStudio() or game.CreatorId == player.UserId then
		table.insert(cats, "Developer")
	end
	if not table.find(cats, settingsCategory) then
		settingsCategory = "General"
	end
	local side = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), Parent = win.body })
	UI.List(side, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right)
	local box = New("Frame", { BackgroundColor3 = D.pill, BackgroundTransparency = 0.3, Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 1, -44), Parent = win.body })
	UI.Corner(box, 6)
	UI.Stroke(box, D.line, 2)
	local list = UI.Scroll(box, UDim2.new(1, -12, 1, -12))
	list.Position = UDim2.fromOffset(6, 6)
	local render
	local function sidebar()
		clear(side)
		UI.List(side, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right)
		for _, c in ipairs(cats) do
			local on = settingsCategory == c
			local b = New("TextButton", { Text = c, FontFace = UI.Fonts.Display, TextSize = 17, TextColor3 = on and D.gold or D.soft, AutoButtonColor = false,
				BackgroundColor3 = on and D.tab or D.pill, Size = UDim2.fromOffset(#c * 16 + 30, 34), Parent = side })
			UI.Corner(b, 6)
			UI.Stroke(b, on and D.gold or D.line, 2)
			b.Activated:Connect(function()
				settingsCategory = c
				sidebar()
				render()
			end)
		end
	end
	render = function()
		clear(list)
		UI.List(list, nil, 2)
		local v = Settings.Values
		if settingsCategory == "General" then
			-- 0.1.215 (owner): PvP ON / OFF lives here now (it was the L slot on the hotbar; key L still toggles it).
			-- Same server rules as 0.1.136 (PvPService SetPvP): ON at once, OFF after OffDelay s without PvP damage,
			-- FORCED (bounty / war / outlaw) keeps it ON, SAFE plazas protect everyone
			local Hotkeys = require(script.Parent.Parent.Controllers.Hotkeys)
			UI.DarkSection(list, "PvP")
			UI.DarkToggle(list, "PvP", player:GetAttribute("PvPWant") == true, function(on)
				task.spawn(function()
					local res = Net.Request("SetPvP", { on = on })
					if res and res.msg then
						UI.Toast(res.msg, on and "pvp" or (res.ok and "info" or "bad"))
					end
					-- not taken (too fast, not loaded): put the switch back to what the server says
					if (player:GetAttribute("PvPWant") == true) ~= on and settingsCategory == "General" and list.Parent then
						render()
					end
				end)
			end, "Fight players (and ships) who also have PvP ON. Key " .. Hotkeys.Label("PvP"))
			local pvpNow = UI.Text(list, "", 15, D.soft, "Semi", { Size = UDim2.new(1, -8, 0, 24), TextXAlignment = Enum.TextXAlignment.Left })
			task.spawn(function()
				while pvpNow.Parent do
					local text, tone = Panels.PvPStatus()
					pvpNow.Text = "   Now: " .. text
					pvpNow.TextColor3 = (tone == "forced" or tone == "on") and T.Red or (tone == "safe" and T.Info or D.soft)
					task.wait(0.25)
				end
			end)
			UI.DarkSection(list, "Graphics")
			UI.DarkChoice(list, "Quality", Settings.Presets, v.quality, function(q)
				Settings.Set("quality", q)
				render()
			end, "Low = fastest, Ultra = prettiest")
			UI.DarkToggle(list, "Damage Numbers", v.damageNumbers, function(on)
				Settings.Set("damageNumbers", on)
			end)
			UI.DarkSlider(list, "Screen Shake", tonumber(v.screenShake) or 1, function(x) -- 0.1.237: hit shake strength
				Settings.Set("screenShake", x)
			end)
			UI.DarkSection(list, "Movement")
			UI.DarkToggle(list, "Auto Run", v.autoRun, function(on)
				Settings.Set("autoRun", on)
			end, "Run whenever you move. Double-tap W to walk")
			UI.DarkToggle(list, "Body Lean", v.leanBody ~= false, function(on)
				Settings.Set("leanBody", on)
			end, "Characters tilt into turns, strafes and runs")
			UI.DarkSection(list, "Audio")
			for _, a in ipairs({ { "master", "Master" }, { "music", "Music" }, { "sfx", "Effects" }, { "ui", "Interface" }, { "ambience", "Ocean & Wind" }, { "voice", "Voices" } }) do
				UI.DarkSlider(list, a[2], v[a[1]] or 1, function(x)
					Settings.Set(a[1], x)
				end)
			end
			UI.DarkSection(list, "Interface")
			UI.DarkToggle(list, "Range Rings", v.rangeRings, function(on)
				Settings.Set("rangeRings", on)
			end, "Attack / skill range under you, cannon arcs on the water")
			UI.DarkToggle(list, "Navigation Guide", v.navGuide, function(on)
				Settings.Set("navGuide", on)
			end, "Dotted line to the next island while sailing")
			if not UI.IsMobile then
				UI.DarkToggle(list, "Tilted Menus", v.tiltMenus3d, function(on)
					Settings.Set("tiltMenus3d", on)
				end, "Menus lean in 3D at the side of the screen. Off = flat in the middle")
			end
			-- 0.1.373 (owner): Bag items are 3D models; turning only the one you point at saves frames with a full bag
			UI.DarkChoice(list, "Item Spin", { "All", "Hover" }, v.itemSpin == "Hover" and "Hover" or "All", function(q)
				Settings.Set("itemSpin", q)
				render()
			end, "Bag items turn: All = every item, Hover = only the one you point at or pick")
			UI.DarkToggle(list, "Easy Ship Physics", v.shipEasy, function(on)
				Settings.Set("shipEasy", on)
			end, "Your ship stays level: no heeling, gun ports never shut")
			local sizes = { Small = 0.85, Normal = 1, Large = 1.15 }
			local cur = "Normal"
			for k, x in pairs(sizes) do
				if math.abs(v.uiScale - x) < 0.01 then
					cur = k
				end
			end
			UI.DarkChoice(list, "UI Size", { "Small", "Normal", "Large" }, cur, function(k)
				Settings.Set("uiScale", sizes[k])
				render()
			end)
		elseif settingsCategory == "Hotkeys" then
			-- v0.25.44 (owner): rebind keys: tap a key cap, then press the new key (Esc cancels). Taking a key that is
			-- in use swaps the two actions
			local Hotkeys = require(script.Parent.Parent.Controllers.Hotkeys)
			local top = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 46), Parent = list })
			UI.Text(top, "Tap a key, then press the new one.", 15, T.TextSoft, "Semi", { Size = UDim2.new(1, -200, 1, 0) })
			local _, rh = UI.Button(top, "Reset all", T.Red, UDim2.fromOffset(180, 40), function()
				Hotkeys.Reset()
				render()
			end)
			rh.AnchorPoint = Vector2.new(1, 0)
			rh.Position = UDim2.new(1, 0, 0, 2)
			-- two per row (plain frames: scale-sized grid cells do not show in the snapshot renderer)
			local row
			for i, a in ipairs(Hotkeys.Actions) do
				if i % 2 == 1 then
					row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 46), Parent = list })
				end
				local r = UI.Card(row, UDim2.new(0.5, -6, 1, 0), D.tab)
				r.Position = UDim2.new(i % 2 == 1 and 0 or 0.5, i % 2 == 1 and 0 or 6, 0, 0)
				UI.Text(r, a[2], 14, D.text, "Bold", { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -110, 1, 0) })
				local btn, h
				btn, h = UI.Button(r, Hotkeys.Label(a[1]), D.track, UDim2.fromOffset(88, 36), function()
					btn.Text = "..."
					UI.SetButtonColor(btn, T.Accent)
					local conn
					conn = UserInputService.InputBegan:Connect(function(input)
						if input.UserInputType ~= Enum.UserInputType.Keyboard then
							return
						end
						conn:Disconnect()
						if input.KeyCode ~= Enum.KeyCode.Escape then
							if not Hotkeys.Set(a[1], input.KeyCode.Name) then
								UI.Toast(input.KeyCode.Name .. " can't be used", "bad")
							end
						end
						render()
					end)
				end)
				h.AnchorPoint = Vector2.new(1, 0.5)
				h.Position = UDim2.new(1, -6, 0.5, -2)
			end
		elseif settingsCategory == "Council" then
			councilTab(list, render)
		elseif settingsCategory == "Developer" then
			UI.Text(list, "Only works in Studio or for the game's owner.", 13, T.TextSoft, "Semi")
			-- 0.1.112 (owner): target player box. Empty = yourself; every player command below goes to this player
			-- (world commands such as weather or the voxel island ignore it). Tap a name chip to fill it, Me to clear it.
			UI.Section(list, "🎯", "Target Player", T.Accent)
			local trow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 44), Parent = list })
			local tbox = New("TextBox", { Size = UDim2.new(1, -130, 1, 0), PlaceholderText = "Player name (empty = me)", Text = devTarget, ClearTextOnFocus = false,
				FontFace = UI.Fonts.Bold, TextSize = 18, TextColor3 = D.text, PlaceholderColor3 = D.soft, BackgroundColor3 = D.pill, Parent = trow })
			UI.Corner(tbox, 6)
			UI.Stroke(tbox, D.line, 2)
			UI.Pad(tbox, 8)
			local who = UI.Text(list, "", 14, D.gold, "Semi", { Size = UDim2.new(1, -8, 0, 22) })
			local chips = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), Parent = list })
			New("UIGridLayout", { CellSize = UDim2.fromOffset(176, 40), CellPadding = UDim2.fromOffset(8, 8), Parent = chips })
			local fillChips
			local function setTarget(name)
				devTarget = string.sub(name or "", 1, 40)
				if tbox.Text ~= devTarget then
					tbox.Text = devTarget
				end
				fillChips()
			end
			fillChips = function()
				clear(chips)
				local others = {}
				for _, pl in ipairs(Players:GetPlayers()) do
					if pl ~= player then
						table.insert(others, pl)
					end
				end
				table.sort(others, function(a, b)
					return a.Name:lower() < b.Name:lower()
				end)
				chips.Size = UDim2.new(1, 0, 0, math.ceil(#others / 3) * 48)
				who.Text = (devTarget == "" and "Commands go to: you" or ("Commands go to: " .. devTarget))
					.. (#others == 0 and "   (no other players in this server)" or "   (tap a name below)")
				local pick = devTarget:lower()
				for _, pl in ipairs(others) do
					local on = pick ~= "" and (pick == pl.Name:lower() or pick == pl.DisplayName:lower())
					UI.Button(chips, pl.DisplayName, on and T.Accent or D.track, nil, function()
						setTarget(pl.Name)
					end)
				end
			end
			local _, meh = UI.Button(trow, "Me", D.track, UDim2.fromOffset(120, 40), function()
				setTarget("")
			end)
			meh.AnchorPoint = Vector2.new(1, 0)
			meh.Position = UDim2.new(1, 0, 0, 0)
			tbox.FocusLost:Connect(function()
				setTarget((tbox.Text:gsub("^%s+", ""):gsub("%s+$", "")))
			end)
			setTarget(devTarget)
			local conns = { Players.PlayerAdded:Connect(fillChips), Players.PlayerRemoving:Connect(function()
				task.defer(fillChips)
			end) }
			chips.Destroying:Connect(function()
				for _, c in ipairs(conns) do
					c:Disconnect()
				end
			end)
			local function devGrid(title, icon, color, buttons)
				UI.Section(list, icon, title, color)
				local rows = math.ceil(#buttons / 3)
				local grid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, rows * 54), Parent = list })
				New("UIGridLayout", { CellSize = UDim2.fromOffset(176, 46), CellPadding = UDim2.fromOffset(8, 8), Parent = grid })
				for _, c in ipairs(buttons) do
					UI.Button(grid, c[1], color, nil, function()
						-- the box text counts even if it was never unfocused (typed, then a command tapped)
						local t = tbox.Text:gsub("^%s+", ""):gsub("%s+$", "")
						local function send()
							req("Admin", { cmd = c[2], value = c[3], target = t ~= "" and string.sub(t, 1, 40) or nil })
						end
						if c[4] then -- c[4](targetText) = the question of a command that cannot be undone (asked first)
							UI.Confirm(c[4](t), send, nil, "Yes, do it", "Cancel")
						else
							send()
						end
					end)
				end
			end
			councilDev(list, function()
				return string.sub((tbox.Text:gsub("^%s+", ""):gsub("%s+$", "")), 1, 40)
			end)
			-- 0.1.201 (owner): Reset Data (replaces "New Player"): wipes the target's character (Origin pick + intro again)
			devGrid("Reset Data", "⚠️", T.Red, { { "Reset Data", "resetdata", nil, function(t)
				return "Reset ALL data of " .. (t ~= "" and t or "your own character") .. "?\nThey go back to character creation. This cannot be undone."
			end } })
			devGrid("Player", "🧪", T.Accent, { { "Reset Lv1", "resetlevel" }, { "Lv70", "level" }, { "Job Lv.10", "joblevel" }, { "+1M " .. COIN, "beli" }, { "Materials", "items" }, { "New Weapons", "weapons" }, { "Boss Drops", "bossdrops" }, { "+1000 " .. PearlsCfg.Icon, "pearls" }, { "Next Quest", "questnext" } })
			-- heritages (and their variants) to test on this character (respawns with the new look)
			local LooksCfg = require(ReplicatedStorage.Shared.Config.Looks)
			local herButtons = {}
			for _, h in ipairs(LooksCfg.Heritages) do
				for vi, v in ipairs(h.variants or { { name = h.name } }) do
					table.insert(herButtons, { (#h.variants > 1) and v.name or h.name, "heritage", h.id .. ":" .. vi })
				end
			end
			devGrid("Race", "🧬", T.Orange, herButtons)
			local fruitButtons = {}
			for _, f in ipairs(FruitsCfg.List) do
				table.insert(fruitButtons, { f.icon .. " " .. f.id, "fruit", f.id })
			end
			table.insert(fruitButtons, { "+Mastery", "mastery" })
			table.insert(fruitButtons, { "Remove Fruit", "removefruit" })
			table.insert(fruitButtons, { "Spawn Tree Fruit", "spawnfruit" })
			table.insert(fruitButtons, { "Next Fruit Spot", "spawnfruit", "next" }) -- 0.1.228: each hidden spot in turn, you land beside it
			devGrid(SN.Text("Cursed Fruits"), "🍎", T.Pink, fruitButtons)
			devGrid("Role", "🏴", T.Red, { { "Four Tempests", "role", "FourTempests" }, { "Seven Privateers", "role", "SevenPrivateers" }, { "Remove Role", "role", "none" } })
			devGrid(SN.Text("Toki"), "👑", T.Gold, { { SN.Text("Conqueror Toki"), "toki", "Conqueror" }, { SN.Text("Armament Toki"), "toki", "Armament" }, { SN.Text("Observation Toki"), "toki", "Observation" },
				{ "Evasive (Ctrl)", "toki", "Evasive" }, { "Arm + Obs + Evasive", "toki", "Three" }, { SN.Text("Remove Toki"), "toki", "none" }, -- 0.1.271 (J / G / Ctrl)
				{ SN.Text("Toki +5 Lv"), "tokilv", "+5" }, { SN.Text("Toki Lv 25"), "tokilv", "25" }, { SN.Text("Toki Lv 1"), "tokilv", "1" }, { SN.Text("+200 Toki EXP"), "tokilv", "exp" } }) -- F9 Toki Mastery
			-- 0.1.265 Conqueror detail: the Roar without SP / cooldown, and a clash with a stand-in rival (sky split)
			devGrid("Conqueror Roar", "👑", T.Gold, { { "Roar Now", "tokiroar" }, { "Clash Test", "tokiroar", "clash" } })
			-- F5b (0.1.255): cuff yourself -> 20 s -> the nearest Navy jail; Free Me = sentence served now
			devGrid("Handcuffs", "⛓️", T.Blue or T.Accent, { { "Cuff Me", "cuffme" }, { "Free Me", "cuffme", "free" } })
			-- remake M6 tests: weather spawns where the server sees your ship (or you); Navigator levels change the save
			devGrid("Sea Weather", "⛈", T.Purple, { { "Storm Here", "storm", "storm" }, { "Whirlpool Ahead", "storm", "whirl" }, { "Clear Test Weather", "storm", "clear" },
				{ "Navigator Lv30", "field", "Navigator:30" }, { "Navigator Lv50", "field", "Navigator:50" }, { "Navigator Lv3 (back)", "field", "Navigator:3:24" } })
			-- R4 sea events (start one on the stretch with the most players, i.e. yours when testing alone)
			devGrid("Sea Events", "⚓", T.Gold, { { "Convoy Raid", "seaevent", "convoy" }, { "Wreck Salvage", "seaevent", "salvage" }, { "Camp Bombard", "seaevent", "camp" }, { "End Event", "seaevent", "end" },
				{ "My Bounty 50k", "bounty", "50000" }, { "My Bounty 0", "bounty", "0" } })
			-- remake R6 L2: faction standing (raw score; Talents > Standing shows the result)
			devGrid("Standing", "⚓", T.Blue or T.Purple, { { "Marines Hated", "rep", "Marine:-70" }, { "Marines Friendly", "rep", "Marine:40" }, { "Pirates Hostile", "rep", "Pirate:-40" },
				{ "Pirates Friendly", "rep", "Pirate:40" }, { "Town Hated", "rep", "Town:-70" }, { "Town Honored", "rep", "Town:70" }, { "Marine 0", "rep", "Marine:0" }, { "Pirate 0", "rep", "Pirate:0" }, { "Town 0", "rep", "Town:0" } })
			-- remake: Veloren-style voxel island (World/VoxelIsland) built in open sea ahead of you, then you land on it
			devGrid("Voxel Terrain", "🗺️", T.Green, { { "Island seed 7", "vterrain", "7" }, { "Island seed 1", "vterrain", "1" }, { "Random Island", "vterrain", "random" },
				{ "Big Island (450)", "vterrain", "7:450" }, { "Small Island (180)", "vterrain", "3:180" }, { "Remove Island", "vterrain", "clear" } })
			-- Sea Beasts v2 (SeaBeastService): a real boss fight near your ship (or you), the gallery (both species, harmless,
			-- 2 min), rare looks, next-sea tiers, phases and single moves on the nearest beast
			devGrid("Sea Beasts", "🐉", T.Red, { { "Sea Beast Gallery", "seabeast", "gallery" }, { "Fight Bramblejaw", "seabeast", "Bramblejaw" },
				{ "Fight Lanternmaw", "seabeast", "Lanternmaw" }, { "Doldrums Pack (4-5)", "seabeast", "pack" }, { "Random Beast", "seabeast", "random" }, { "Shiny Beast", "seabeast", "random:shiny" },
				{ "Albino Beast", "seabeast", "random:albino" }, { "Sea 2 size", "seabeast", "random:sea2" }, { "Sea 3 size", "seabeast", "random:sea3" },
				{ "Phase 2 (60%)", "seabeast", "phase2" }, { "Phase 3 (30%)", "seabeast", "phase3" }, { "Expose head", "seabeast", "exposed" },
				{ "Move: Bite", "seabeast", "move:Bite" }, { "Move: Coil", "seabeast", "move:Coil" }, { "Move: Roar", "seabeast", "move:Roar" },
				{ "Move: Crush", "seabeast", "move:Crush" }, { "Move: Swallow", "seabeast", "move:Swallow" }, { "Move: Lure", "seabeast", "move:Lure" },
				{ "Move: Gulp", "seabeast", "move:Gulp" }, { "Move: Wave", "seabeast", "move:Wave" }, { "Move: Barrage", "seabeast", "move:Barrage" },
				{ "Remove Beasts", "seabeast", "clear" } })
			devGrid("Monster Paths", "🧭", T.Green, { { "Show Paths", "navdebug", "on" }, { "Hide Paths", "navdebug", "off" } })
			-- Ships v3 N1 (0.1.263): statuses on yourself (Services/StatusService)
			devGrid("Status Effects (N1)", "☠", T.Red, { { "Burn", "status", "Burn" }, { "Poison", "status", "Poison" }, { "Bleed", "status", "Bleed" },
				{ "Blind", "status", "Blind" }, { "Cure all", "status", "cure" }, { "+3 Antidote", "status", "antidote" } })
			-- Ships v3 N2: part damage on the nearest NPC ship (else your own)
			devGrid("Ship Parts (N2)", "⛵", T.Red, { { "Chain Shot (rig -1/3)", "shippart", "chain" }, { "Helm shot away", "shippart", "helm" },
				{ "Bomb a gun", "shippart", "gun" }, { "Fix all parts", "shippart", "fix" }, { "Parts info", "shippart", "info" } })
			-- Ships v3 N3: your own ship (sail it out first): open a leak / break the hull, rig, helm and a gun, then repair
			devGrid("Leaks + Repair Points (N3)", "🔨", T.Red, { { "My ship: open a leak", "shippart", "mine:leak" }, { "My ship: break parts", "shippart", "mine:hurt" },
				{ "My ship: info", "shippart", "mine:info" }, { "+5 Patch Planks", "give", "PatchPlanks:5" }, { "+Hammer", "give", "CarpenterHammer:1" }, { "+2 Sail Cloth", "give", "SailCloth:2" } })
			-- Ships v3 N4 on the NEAREST NPC ship: strike its colours (white flag -> ROB / RELEASE / RECRUIT at its helm),
			-- a test storm on it, a storm that sinks it (floating wreck), info (wind / tacking / state)
			-- Ships v3 N5: serve the crew's meal from the larder now (24 min apart in play); "low" drops morale to 25 first
			devGrid("Galley + Larder (N5)", "🍖", T.Gold, { { "Crew meal now", "meal", "" }, { "Morale 25 + meal", "meal", "low" },
				{ "+6 Raw Meat", "give", "RawMeat:6" }, { "+3 Fresh Fish", "give", "FreshFish:3" } })
			devGrid("Crew Loyalty (N6)", "🤝", T.Green, { { "Loyalty +20 all", "loyalty", "+20" }, { "Loyalty -20 all", "loyalty", "-20" },
				{ "Deed: Boss (Glory)", "loyalty", "deed:Boss" }, { "Deed: Rob ship (Gold)", "loyalty", "deed:RobShip" },
				{ "Deed: New island (Horizon)", "loyalty", "deed:Discover" }, { "Deed: Release (Order)", "loyalty", "deed:Release" },
				{ "Deed: Sink Marine (Freedom)", "loyalty", "deed:SinkMarine" }, { "Deed: Revive (Kin)", "loyalty", "deed:Revive" },
				{ "Port call (Disloyal leave)", "loyalty", "port" }, { "Bring deserters back", "loyalty", "rehire" }, { "+2 Grilled Fish", "give", "GrilledFish:2" } })
			-- Ships v3 N7: combos need a Devoted sailor (Loyalty +20 above), the mutiny / fleet buttons force the events
			devGrid("Combos + Mutiny + Fleet (N7)", "⚔️", T.Red, { { "Combos ready now", "combo", "reset" }, { "Combos: any job (test)", "combo", "any" },
				{ "Mutiny (Quell window)", "mutiny", "warn" }, { "Mutiny: fight now", "mutiny", "now" }, { "End mutiny", "mutiny", "end" },
				{ "Fleet loyalty +20", "fleet", "+20" }, { "Fleet loyalty -20", "fleet", "-20" }, { "Fleet betrays you", "fleet", "betray" },
				{ "Fleet port call", "fleet", "port" } })
			devGrid("NPC Ships + White Flag (N4)", "⚐", T.Red, { { "Spawn Pirate Dinghy ahead", "shippart", "spawn:Pirate1" },
				{ "Spawn Marine Sloop ahead", "shippart", "spawn:Marine1" }, { "Strike its colours", "shippart", "yield" }, { "Storm on it", "shippart", "storm" },
				{ "Storm sinks it (wreck)", "shippart", "stormsink" }, { "NPC ship info", "shippart", "info" }, { "Chain Shot it", "shippart", "chain" } })
			-- O8: how the fort guns treat YOU (every fort, overrides your real standing until "Real standing"); "Sail to" launches
			-- your ship out at sea in front of that island, bow pointing in
			devGrid("Coast Batteries: test (O8)", "💣", T.Red, { { "Hostile", "coastbattery", "Hostile" }, { "Unfriendly", "coastbattery", "Unfriendly" },
				{ "Neutral", "coastbattery", "Neutral" }, { "Friendly", "coastbattery", "Friendly" }, { "Real standing", "coastbattery", "real" },
				{ "Status", "coastbattery", "status" }, { "Sail to Bastion Rock", "coastbattery", "sail:BastionRock" },
				{ "Sail to Rumhold", "coastbattery", "sail:ShackleReef" }, { "Rebuild guns", "coastbattery", "rebuild" } })
			-- 0.1.417: the secret duel boss (SecretBossService): summon in front of you, clear your cooldowns, stand at his spot
			devGrid("Secret Boss: Peerless Hawk", "⚔", T.Red, { { "Summon here", "secretboss", "spawn" }, { "Reset my record", "secretboss", "reset" },
				{ "Go to his spot", "secretboss", "spot" }, { "Send him away", "secretboss", "end" }, { "Status", "secretboss", "status" },
				{ "HP to phase 2", "secretboss", "hurt:0.55" }, { "HP to phase 3", "secretboss", "hurt:0.2" }, { "Finish him", "secretboss", "hurt:0" } })
			-- the Crimson Wall Ward (Plan-Council sec 7): put the target on the wall; masked = struck, unmasked / robed = passes
			devGrid("Wall Ward", "🧱", T.Red, { { "Onto the wall crest", "wallward", "top" }, { "Wall face (mid-air)", "wallward", "face" } })
			devGrid("Crew Flags (O9)", "🏴", T.Red, { { "Clear crew flag", "clearflag", "" }, { "Flag reports", "flagreports", "" } })
			devGrid("World Firsts", "⭐", T.Gold, { { "Clear (Studio)", "wfclear", "" } })
			devGrid("Veterans (U3)", "☠️", T.Red, { { "Nearest -> Veteran", "veteran", "" }, { "Red Tide 2 min", "redtide", "120" }, { "End Red Tide", "redtide", "off" } })
			devGrid("Island Affinity (U4)", "🏝️", T.Green, { { "+20 here", "affinity", "20" }, { "-20 here", "affinity", "-20" }, { "Trusted here", "affinity", "trusted" }, { "Reset here", "affinity", "reset" } })
			devGrid("Legends (U8)", "📜", T.Purple or T.Gold, { { "One-Horn step", "legend", "BoarParry:secret" }, { "Striped King step", "legend", "TigerOath:secret" }, { "Old Grabhand step", "legend", "MonkeyBanana:secret" }, { "Trapeze step 1", "legend", "TrapezeNoNet:1" }, { "Reset Boar", "legend", "BoarParry:reset" }, { "Reset Tiger", "legend", "TigerOath:reset" }, { "Reset Monkey", "legend", "MonkeyBanana:reset" }, { "Reset Trapeze", "legend", "TrapezeNoNet:reset" } })
			devGrid("Origin Chapters (O4-O6)", "🧭", T.Gold, { { "Open chapter 1b", "chapter", "1" }, { "Ch 1b last step", "chapter", "1:last" }, { "Reset chapter 1b", "chapter", "1:reset" }, { "Open chapter 2", "chapter", "2" }, { "Ch 2 last step", "chapter", "2:last" }, { "Reset chapter 2", "chapter", "2:reset" }, { "Open chapter 3", "chapter", "3" }, { "Ch 3 last step", "chapter", "3:last" }, { "Reset chapter 3", "chapter", "3:reset" }, { "Haven line on/off", "chapter", "haven" }, { "Origin: Castaway", "origin", "Castaway" }, { "Origin: Marine Cadet", "origin", "MarineCadet" } })
			devGrid("Trials (O1)", "⚓", T.Gold, { { "Open board (E05)", "trials", "open" }, { "Pass next trial", "trials", "pass" }, { "Reset trials", "trials", "reset" } })
			devGrid("Island Events (U5)", "🐚", T.Orange, { { "Shop raid here", "islandevent", "ShopRaid" }, { "Beasts here", "islandevent", "FarmRaid" }, { "Dock raid here", "islandevent", "DockRaid" }, { "Win it now", "islandevent", "win" }, { "Give Echo Conch", "give", "EchoConch:1" }, { "Take Echo Conch", "give", "EchoConch:-1" } })
			devGrid("Living Monsters (U6)", "🔥", T.Red, { { "Camps: day", "moblife", "day" }, { "Camps: night", "moblife", "night" }, { "Camps: clock", "moblife", "clock" }, { "Commander here", "moblife", "commander" }, { "Skirmish here", "moblife", "skirmish" } })
			devGrid("Living NPCs (U7)", "🗺️", T.Purple, { { "Offer: Patch", "npctalk", "offer Patch" }, { "Offer: Freebie", "npctalk", "offer Freebie" }, { "Offer: Master Touch", "npctalk", "offer MasterTouch" }, { "Offer: Wanted", "npctalk", "offer Wanted" }, { "Offer: Hull", "npctalk", "offer Hull" }, { "Dig X here", "npctalk", "dig Silver" }, { "Rumor", "npctalk", "rumor" }, { "Go to Informant", "npctalk", "informant" }, { "Reset", "npctalk", "reset" } })
			devGrid("Outsider Welcome (O7)", "☠️", T.Red, { { "Welcome here", "welcome", "start" }, { "Leader down", "welcome", "leader" }, { "End welcome", "welcome", "end" }, { "Grudge 0", "welcome", "grudge 0" }, { "Grudge 2", "welcome", "grudge 2" }, { "Grudge 4", "welcome", "grudge 4" } })
			devGrid("Hitboxes", "🎯", T.Gold, { { "Show Hitboxes", "hitbox", "on" }, { "Hide Hitboxes", "hitbox", "off" } })
			devGrid("Pets & World", "🐾", T.Green, { { "Eggs + Bait", "eggs" }, { "Pet +15 Lv", "petlevel" }, { "Reset Chests", "chestreset" }, { "Model Gallery", "models" }, { "Guild War", "gw_start" }, { "End War", "gw_end" } })
			-- time of day preview (client only)
			UI.Section(list, "🌅", "Time of Day", T.Gold)
			local tgrid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 108), Parent = list })
			New("UIGridLayout", { CellSize = UDim2.fromOffset(176, 46), CellPadding = UDim2.fromOffset(8, 8), Parent = tgrid })
			for _, c in ipairs({ { "Sunrise", 6.4 }, { "Noon", 13 }, { "Golden Hour", 16.8 }, { "Sunset", 18.3 }, { "Night (moon)", 23 }, { "Live cycle", false } }) do
				UI.Button(tgrid, c[1], T.Gold, nil, function()
					Atmos.SetClock(c[2] or nil)
				end)
			end
			-- animation self-check: what the animation controllers see (send a screenshot of this if poses do not play)
			UI.Section(list, "🥊", "Animation Check", T.Pink)
			local info = UI.Text(list, "", 15, T.Text, "Semi", { Size = UDim2.new(1, 0, 0, 84) })
			local function refresh()
				local c, m = CharAnim.Stats, CreatureAnim.Survey()
				local a = require(game:GetService("ReplicatedStorage").Shared.Modules.Anim).Stats
				info.Text = string.format("Me: %s, played %d (last %s), last FX %s\nAnims: loaded %d, local copies %d, failed %d\nMonsters near: %d rigged, %d plain, %d animating",
					c.kind, c.posed, c.lastClip, c.lastFX, a.loaded, a.fallback, a.failed, m.rigged, m.plain, m.animated)
			end
			refresh()
			local agrid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), Parent = list })
			New("UIGridLayout", { CellSize = UDim2.fromOffset(176, 46), CellPadding = UDim2.fromOffset(8, 8), Parent = agrid })
			for _, c in ipairs({ { "Test Punch", "Brawler_Uppercut" }, { "Test Kick", "Cook_AxeKick" }, { "Refresh", false } }) do
				UI.Button(agrid, c[1], T.Pink, nil, function()
					if c[2] then
						CharAnim.Play(game:GetService("Players").LocalPlayer.Character, c[2])
					end
					task.delay(0.1, refresh)
				end)
			end
			-- C1: Origin intro cutscenes (Controllers/Cutscene; Cut_* clips are Studio previews until uploaded)
			UI.Section(list, "🎬", "Cutscenes", T.Gold)
			local cgrid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), Parent = list })
			New("UIGridLayout", { CellSize = UDim2.fromOffset(176, 46), CellPadding = UDim2.fromOffset(8, 8), Parent = cgrid })
			for _, id in ipairs(CutscenesCfg.Order) do
				if CutscenesCfg.Get(id) then
					UI.Button(cgrid, "Intro: " .. id, T.Gold, nil, function()
						task.spawn(Cutscene.Play, id)
					end)
				end
			end
			-- 0.1.45: Kimodo previews made on this PC (kimodo-gen.bat -> AnimClipsLocal.lua), one button each
			local prev = {}
			for name, clip in pairs(require(game:GetService("ReplicatedStorage").Shared.Modules.Anim).Clips) do
				if type(clip) == "table" and clip.preview then -- (AnimClips also holds helpers such as HeavyFor)
					table.insert(prev, name)
				end
			end
			table.sort(prev)
			if #prev > 0 then
				UI.Section(list, "🎬", "Kimodo Previews", T.Purple)
				local pgrid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, math.ceil(#prev / 3) * 54), Parent = list })
				New("UIGridLayout", { CellSize = UDim2.fromOffset(176, 46), CellPadding = UDim2.fromOffset(8, 8), Parent = pgrid })
				for _, name in ipairs(prev) do
					UI.Button(pgrid, name, T.Purple, nil, function()
						CharAnim.Play(game:GetService("Players").LocalPlayer.Character, name)
						task.delay(0.1, refresh)
					end)
				end
			end
		end
	end
	sidebar()
	render()
end

local windowIds = { Shipwright = "Shipyard", Map = "Map", BossBoard = "Boss", JobMaster = "Job", Refine = "Refine", Blacksmith = "Refine", Sailors = "Crew", Party = "Crew", Guild = "Crew" }

-- ===================== MENU HUB =====================
-- 0.1.68-remake (owner): the menu is the hexagon wheel on M (UI/MenuWheel), every window in it
function Panels.MenuHub()
	require(script.Parent.MenuWheel).Toggle(Panels.MenuItems or {}, Panels.Open)
end

-- ===================== QUESTS JOURNAL (story / daily / achievements) =====================
local function secondsToReset()
	local t = os.date("!*t")
	return 86400 - (t.hour * 3600 + t.min * 60 + t.sec)
end

local function achValue(p, a)
	local st = p.ach or {}
	if a.counter then
		return (st.counters or {})[a.counter] or 0
	end
	local function count(t)
		local n = 0
		for _ in pairs(t or {}) do
			n += 1
		end
		return n
	end
	local qstep = State.quest and State.quest.step or 1
	if a.state == "islands" then
		return count(p.unlocked)
	elseif a.state == "chests" then
		return count(p.chests)
	elseif a.state == "fruit" then
		return p.fruit and 1 or 0
	elseif a.state == "mastery" then
		return p.fruit and p.fruit.mastery or 0
	elseif a.state == "pets" then
		return #(p.pets or {})
	elseif a.state == "petStage" then
		local m = 0
		for _, pet in ipairs(p.pets or {}) do
			m = math.max(m, pet.stage or 1)
		end
		return m
	elseif a.state == "tutorial" then
		return qstep > QuestsCfg.TutorialEnd and 1 or 0
	elseif a.state == "story" then
		return (qstep > #QuestsCfg.Main or (State.quest and State.quest.oldEnd)) and 1 or 0
	elseif a.state == "level" then
		return p.baseLevel
	elseif a.state == "beli" then
		return p.beli
	end
	return 0
end

-- ===================== HUNTS (v0.25.18) =====================
-- repeatable "Defeat <monster> x40" for every island monster (Config/Hunts, ProgressService). Owner reference layout:
-- list on the left, the picked hunt on the right (monster, progress, reward cards, buttons).
local HuntsCfg = require(Shared.Config.Hunts)
local MonstersCfg = require(Shared.Config.Monsters)
local huntList -- { { id, def, pos } } sorted by level
local function hunts()
	if not huntList then
		huntList = {}
		local seen = {}
		for _, isl in ipairs(Islands.List) do
			for _, sp in ipairs(isl.spawns) do
				local def = MonstersCfg[sp.monster]
				if def and not seen[def.id] then
					seen[def.id] = true
					table.insert(huntList, { id = def.id, def = def, pos = Vector3.new(isl.x + sp.offset.X, 8, (isl.z or 0) + sp.offset.Y) })
				end
			end
		end
		table.sort(huntList, function(a, b2)
			return a.def.level < b2.def.level
		end)
	end
	return huntList
end
local huntPick
local function rewardCard(parent, icon, amount, label, color, def)
	local c = UI.Card(parent, UDim2.new(1 / 3, -6, 1, 0), color:Lerp(T.Panel, 0.55))
	local chip = UI.IconChip(c, def and "" or icon, color, 44)
	if def then -- 0.1.373: an item reward shows its turning 3D model on the chip
		UI.ItemPicture(chip, def, 52, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = chip.ZIndex + 2 }, { host = c })
	end
	chip.Position = UDim2.fromOffset(8, 8)
	UI.Text(c, amount, 17, T.Text, "Display", { Position = UDim2.fromOffset(60, 6), Size = UDim2.new(1, -64, 0, 24), TextWrapped = false })
	UI.Text(c, label, 12, T.TextSoft, "Semi", { Position = UDim2.fromOffset(60, 32), Size = UDim2.new(1, -64, 0, 18), TextWrapped = false })
	return c
end
local function renderHunts(body, p, rerender, close)
	-- v0.25.101 (the buttons fell below the frame): measure the visible height in this frame's own units with a 100-px
	-- probe (UI.GetScale missed the full-screen window's UIScale)
	local probe = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(100, 1), Parent = body })
	local okH, absH = pcall(function()
		local k = probe.AbsoluteSize.X / 100
		return k > 0 and body.AbsoluteSize.Y / k or nil
	end)
	probe:Destroy()
	local H = math.max(360, ((okH and absH and absH > 0) and absH or 520) - 8)
	local split = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, H), Parent = body })
	local left = UI.Scroll(split, UDim2.new(0.42, -6, 1, 0))
	UI.List(left, nil, 6)
	UI.Pad(left, 4)
	local right = UI.Card(split, UDim2.new(0.58, -6, 1, 0), T.Panel)
	right.AnchorPoint = Vector2.new(1, 0)
	right.Position = UDim2.fromScale(1, 0)
	local active = type(p.hunt) == "table" and p.hunt or nil
	local list = hunts()
	huntPick = huntPick or (active and active.id) or (list[1] and list[1].id)
	local picked
	for i, h in ipairs(list) do
		local need = math.max(1, h.def.level - HuntsCfg.LevelLead)
		local isActive = active and active.id == h.id
		local on = h.id == huntPick
		if on then
			picked = h
		end
		local row = UI.Card(left, UDim2.new(1, -8, 0, 64), on and T.Gold:Lerp(T.Panel, 0.55) or T.Panel)
		row.LayoutOrder = i
		if on then
			UI.Stroke(row, T.Gold, 3)
		end
		UI.Text(row, "[Repeat] Hunt " .. h.def.name, 15, T.Text, "Display", { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(0.68, -12, 0, 22), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
		local status = isActive and ((active.progress or 0) .. " / " .. HuntsCfg.Count) or (p.baseLevel >= need and "Available" or ("Lv." .. need))
		UI.Text(row, status, 13, isActive and T.Gold or (p.baseLevel >= need and T.Orange or T.TextSoft), "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.new(0.32, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
		local bar = UI.Bar(row, T.Gold, UDim2.new(1, -24, 0, 12), "", 0)
		bar.back.Position = UDim2.fromOffset(12, 40)
		bar:Set(isActive and (active.progress or 0) / HuntsCfg.Count or 0)
		local hit = New("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = row.ZIndex + 5, Parent = row })
		hit.Activated:Connect(function()
			huntPick = h.id
			rerender()
		end)
	end
	if not picked then
		return
	end
	-- right: the picked hunt
	local def = picked.def
	local need = math.max(1, def.level - HuntsCfg.LevelLead)
	local isActive = active and active.id == picked.id
	local prog = isActive and (active.progress or 0) or 0
	UI.Pad(right, 14)
	UI.Text(right, "[Repeat] Hunt " .. def.name, 22, T.Text, "Display", { Size = UDim2.new(1, -170, 0, 30), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
	local req2 = New("Frame", { BackgroundColor3 = T.PanelDeep, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(160, 30), Parent = right })
	UI.Text(req2, "Requires Lv." .. need, 13, p.baseLevel >= need and T.Text or T.Red, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
	local info = UI.Card(right, UDim2.new(1, 0, 0, 110), T.Ocean:Lerp(T.Panel, 0.7))
	info.Position = UDim2.fromOffset(0, 40)
	local portrait = UI.Card(info, UDim2.fromOffset(94, 94), T.Green:Lerp(T.Panel, 0.4))
	portrait.Position = UDim2.fromOffset(8, 8)
	if not (UI.ModelAsset("Monsters", def.id) and UI.ModelView(portrait, "Monsters", def.id, 90, 0.5, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })) then
		UI.Icon(portrait, "skull", 70, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	end
	UI.Text(portrait, "Lv." .. def.level, 12, T.Text, "Display", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -2), Size = UDim2.fromOffset(60, 16), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 8 })
	UI.Text(info, "Defeat " .. UI.Colored(def.name, T.Orange) .. " x" .. HuntsCfg.Count, 17, T.Text, "Display", { RichText = true, Position = UDim2.fromOffset(114, 18), Size = UDim2.new(1, -124, 0, 26), TextWrapped = false })
	local ty = def.mtype and require(Shared.Config.MonsterTypes)[def.mtype]
	UI.Text(info, (ty and (UI.Colored("[" .. ty.kanji .. "] " .. ty.name, ty.color) .. "   ") or "") .. UI.Colored(string.rep("★", def.stars or 1), T.Gold), 14, T.Text, "Display", { RichText = true, Position = UDim2.fromOffset(114, 46), Size = UDim2.new(1, -124, 0, 20), TextWrapped = false })
	UI.Text(info, "Defeat " .. HuntsCfg.Count .. " " .. def.name .. " • repeatable, no limit", 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(114, 70), Size = UDim2.new(1, -124, 0, 36) })
	UI.Text(right, "Progress", 17, T.Text, "Display", { Position = UDim2.fromOffset(0, 166), Size = UDim2.fromOffset(140, 26) })
	local bar = UI.Bar(right, T.Gold, UDim2.new(1, -150, 0, 24), prog .. " / " .. HuntsCfg.Count, 0)
	bar.back.Position = UDim2.fromOffset(150, 167)
	bar:Set(prog / HuntsCfg.Count)
	UI.Text(right, "Rewards", 17, T.Text, "Display", { Position = UDim2.fromOffset(0, 208), Size = UDim2.fromOffset(200, 26) })
	local rewards = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 238), Size = UDim2.new(1, 0, 0, 64), Parent = right })
	UI.List(rewards, Enum.FillDirection.Horizontal, 8)
	local b = def.beli or { 0, 0 }
	rewardCard(rewards, "⭐", UI.Format(math.floor(def.exp * HuntsCfg.Count * HuntsCfg.ExpMult)), "EXP", T.Purple)
	rewardCard(rewards, "🪙", UI.Format(math.floor((b[1] + b[2]) / 2 * HuntsCfg.Count * HuntsCfg.BeliMult)), "Doubloons", T.Gold)
	local it = HuntsCfg.Items[1]
	local itDef = it and ItemDB.Get(it[1])
	if itDef then
		rewardCard(rewards, UI.ItemIconName(itDef) or "potion", "x" .. it[2], itDef.name, T.Green, itDef)
	end
	local btns = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 58), Parent = right })
	if isActive and prog >= HuntsCfg.Count then
		UI.Button(btns, "CLAIM REWARD", T.Green, UDim2.new(1, 0, 1, 0), function()
			if req("HuntClaim", nil, "RarityEpic").ok then
				rerender()
			end
		end)
	elseif isActive then
		New("UIGridLayout", { CellSize = UDim2.new(0.5, -5, 1, 0), CellPadding = UDim2.fromOffset(10, 0), Parent = btns })
		UI.Button(btns, "Abandon Quest", T.Red, UDim2.new(1, 0, 1, 0), function()
			if req("HuntAbandon").ok then
				rerender()
			end
		end)
		UI.Button(btns, "Guide Me", T.Green, UDim2.new(1, 0, 1, 0), function()
			State.questTarget = picked.pos
			UI.Toast("Follow the quest arrow to the " .. def.name .. "s", "info")
			close()
		end)
	else
		UI.Button(btns, active and "Switch to this quest" or "Start this hunt", p.baseLevel >= need and T.Orange or T.Grey, UDim2.new(1, 0, 1, 0), function()
			if req("HuntStart", { id = picked.id }).ok then
				rerender()
			end
		end)
	end
end

function Panels.Quests(args)
	local win = UI.Window("Quests", "Quests", UDim2.fromOffset(880, 600), T.Gold, "📜", { fullscreen = true })
	local tab = args and args.tab or "Hunts"
	local tabs = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 46), Parent = win.body })
	local body = UI.Scroll(win.body, UDim2.new(1, 0, 1, -52))
	body.Position = UDim2.fromOffset(0, 52)
	local render
	render = function()
		clear(tabs)
		clear(body)
		local p = State.profile
		if not p then
			return
		end
		UI.TabBar(tabs, { { "Hunts", "⚔️", "Hunts", T.Orange }, { "Story", "📖", "Story", T.Gold }, { "Daily", "📅", "Daily", T.Green }, { "Ach", "🏆", "Achievements", T.Purple }, { "Legends", "⭐", "Legends", T.Gold } }, tab, function(id)
			tab = id
			render()
		end, 40)
		UI.List(body, nil, 8)
		if tab == "Hunts" then
			renderHunts(body, p, render, function()
				UI.CloseWindow("Quests")
			end)
		elseif tab == "Daily" then
			local left = secondsToReset()
			UI.Section(body, "📅", "Today's Dailies", T.Green, string.format("resets in %dh %02dm", left // 3600, (left % 3600) // 60))
			local d = p.daily
			if not d or not d.list then
				UI.Text(body, "Loading today's dailies...", 15, T.TextSoft, "Semi")
				return
			end
			local beli = math.floor(DailiesCfg.Reward.beliPerLevel * p.baseLevel ^ 0.85)
			local allClaimed = true
			for i, e in ipairs(d.list) do
				local tpl
				for _, t in ipairs(DailiesCfg.Pool) do
					if t.id == e.id then
						tpl = t
					end
				end
				local done = e.progress >= e.count
				allClaimed = allClaimed and e.claimed
				local card = UI.Card(body, UDim2.new(1, -12, 0, 84), (done and T.Green or T.Panel):Lerp(T.Panel, done and 0.7 or 0))
				local chip = UI.IconChip(card, tpl and tpl.icon or "📅", T.Green, 52)
				chip.Position = UDim2.fromOffset(12, 16)
				local text = tpl and string.format(tpl.text, e.count, e.targetName or "") or e.id
				UI.Text(card, text, 19, T.Text, "Display", { Position = UDim2.fromOffset(76, 10), Size = UDim2.new(1, -250, 0, 24), TextWrapped = false })
				local bar = UI.Bar(card, T.Green, UDim2.new(1, -250, 0, 16), e.progress .. " / " .. e.count, 0)
				bar.back.Position = UDim2.fromOffset(76, 38)
				bar:Set(e.progress / e.count)
				UI.Text(card, COIN .. " " .. UI.Format(beli) .. "   •   " .. PearlsCfg.Icon .. " " .. DailiesCfg.Reward.pearls .. "   •   EXP", 13, T.Gold, "Bold", { Position = UDim2.fromOffset(76, 58), Size = UDim2.new(1, -250, 0, 18) })
				local label = e.claimed and "Claimed ✓" or (done and "Claim!" or "In progress")
				local _, h = UI.Button(card, label, (done and not e.claimed) and T.Green or T.Grey, UDim2.fromOffset(150, 46), function()
					if done and not e.claimed then
						local res = req("DailyClaim", { index = i }, "Coin")
						if res.ok then
							render()
						end
					end
				end)
				h.AnchorPoint = Vector2.new(1, 0.5)
				h.Position = UDim2.new(1, -16, 0.5, 0)
			end
			local bonus = UI.Card(body, UDim2.new(1, -12, 0, 64), T.Gold:Lerp(T.Panel, 0.75))
			local chip = UI.IconChip(bonus, "🎁", T.Gold, 44)
			chip.Position = UDim2.fromOffset(12, 10)
			local items = {}
			for _, it in ipairs(DailiesCfg.Bonus.items) do
				local def = ItemDB.Get(it[1])
				table.insert(items, it[2] .. "x " .. (def and def.name or it[1]))
			end
			UI.Text(bonus, "Daily bonus: claim all 3  →  " .. PearlsCfg.Icon .. " " .. DailiesCfg.Bonus.pearls .. " + " .. table.concat(items, ", "), 16, T.Text, "Display", { Position = UDim2.fromOffset(68, 0), Size = UDim2.new(1, -240, 1, 0) })
			local ready = allClaimed and not d.bonusClaimed
			local _, h = UI.Button(bonus, d.bonusClaimed and "Claimed ✓" or "Claim Bonus", ready and T.Gold or T.Grey, UDim2.fromOffset(150, 44), function()
				if ready then
					local res = req("DailyBonus", nil, "RarityEpic")
					if res.ok then
						render()
					end
				end
			end)
			h.AnchorPoint = Vector2.new(1, 0.5)
			h.Position = UDim2.new(1, -16, 0.5, 0)
		elseif tab == "Legends" then
			-- U1 Unique Scenarios (LegendService): only stories you found show; the rest stay a count, no hints
			State.onLegends = function()
				if body:IsDescendantOf(game) and tab == "Legends" then
					render()
				end
			end
			-- C1 Memories: watch your Origin's intro again (Controllers/Cutscene)
			local myOrigin = p and p.origin
			if myOrigin then
				local cs = CutscenesCfg.Get(myOrigin)
				UI.Section(body, "📖", "Memories", T.Gold, "the day your story began")
				local mrow = UI.Card(body, UDim2.new(1, -12, 0, 70), T.Panel)
				UI.Text(mrow, cs and cs.title or string.upper(myOrigin), 17, T.Text, "Display", { Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -200, 0, 24), TextWrapped = false })
				UI.Text(mrow, cs and cs.line or "This memory is still being drawn. Coming soon.", 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(14, 32), Size = UDim2.new(1, -200, 0, 32) })
				if cs then
					local _, h = UI.Button(mrow, "Watch", T.Gold, UDim2.fromOffset(150, 42), function()
						task.spawn(Cutscene.Play, myOrigin)
					end)
					h.AnchorPoint = Vector2.new(1, 0.5)
					h.Position = UDim2.new(1, -12, 0.5, 0)
				end
			end
			local lv = State.legends
			if not lv then
				task.spawn(function()
					local res = Net.Request("LegendView")
					if res.ok and res.data then
						State.legends = res.data
						State.onLegends()
					end
				end)
				UI.Text(body, "Loading legends...", 15, T.TextSoft, "Semi")
				return
			end
			local TIER = { "Rare", "Epic", "Legendary" }
			-- O4 / O6 (0.1.298): your Origin's own chapters 2 + 3 (OriginChapterService), in the open
			local chv = lv.chapters
			if chv and (#chv.active > 0 or #chv.done > 0 or chv.next) then
				UI.Section(body, "🧭", "Your Origin", T.Gold, "chapters 2 and 3 of your own story")
				for _, a in ipairs(chv.active) do
					local card = New("Frame", { Size = UDim2.new(1, -12, 0, a.choices and 158 or 128), BackgroundColor3 = Color3.new(1, 1, 1), Parent = body })
					UI.Corner(card, 12)
					UI.RarityStyle(card, TIER[a.tier or 2] or "Epic")
					local chip = UI.IconChip(card, a.icon or "🧭", Rarity.Get(TIER[a.tier or 2] or "Epic").color, 52)
					chip.Position = UDim2.fromOffset(12, 12)
					chip.ZIndex = 4
					UI.Text(card, "CHAPTER " .. a.n .. "  •  " .. a.name .. "  (step " .. a.step .. " / " .. a.steps .. ")", 18, T.Text, "Display", { Position = UDim2.fromOffset(76, 8), Size = UDim2.new(1, -90, 0, 24), ZIndex = 4, TextWrapped = false })
					UI.Text(card, a.intro or "", 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(76, 32), Size = UDim2.new(1, -90, 0, 32), ZIndex = 4 })
					UI.Text(card, a.text or "", 15, T.Gold, "Bold", { Position = UDim2.fromOffset(76, 66), Size = UDim2.new(1, -90, 0, 34), ZIndex = 4 })
					if a.need and a.need > 1 then
						local bar = UI.Bar(card, T.Gold, UDim2.new(1, -100, 0, 14), a.have .. " / " .. a.need, 0)
						bar.back.Position = UDim2.fromOffset(76, 104)
						bar.back.ZIndex = 4
						bar:Set(a.have / a.need)
					end
					for i, c in ipairs(a.choices or {}) do
						local _, h = UI.Button(card, c.label, T.Gold, UDim2.fromOffset(210, 42), function()
							req("ChapterChoose", { id = a.id, choice = c.id }, "RarityEpic")
						end)
						h.Position = UDim2.fromOffset(76 + (i - 1) * 222, 106)
						h.ZIndex = 5
					end
				end
				for _, dn in ipairs(chv.done) do
					local card = UI.Card(body, UDim2.new(1, -12, 0, 70), T.Panel)
					local chip = UI.IconChip(card, dn.icon or "🧭", T.Gold, 44)
					chip.Position = UDim2.fromOffset(12, 13)
					local t = dn.title and TitlesCfg.ById[dn.title]
					UI.Text(card, "Chapter " .. dn.n .. ": " .. dn.name .. "  ✓" .. (t and ('  <font color="#FFD54A">title: ' .. t.name .. "</font>") or ""), 17, T.Text, "Display", { Position = UDim2.fromOffset(68, 6), Size = UDim2.new(1, -80, 0, 22), TextWrapped = false })
					UI.Text(card, dn.text or "", 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(68, 32), Size = UDim2.new(1, -80, 0, 32) })
				end
				if chv.next then
					local row = UI.Card(body, UDim2.new(1, -12, 0, 40), T.Panel)
					UI.Text(row, "🔒  " .. chv.next, 14, T.TextSoft, "Semi", { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 1, 0) })
				end
			end
			UI.Section(body, "⭐", "Unique Scenarios", T.Gold, #lv.done .. " found & finished  •  " .. lv.hidden .. " still hidden")
			if #lv.active == 0 and #lv.done == 0 then
				UI.Text(body, "No legend has found you yet. They start from what you do, not from a quest board.", 16, T.TextSoft, "Semi")
			end
			for _, a in ipairs(lv.active) do
				local card = New("Frame", { Size = UDim2.new(1, -12, 0, a.choices and 150 or 120), BackgroundColor3 = Color3.new(1, 1, 1), Parent = body })
				UI.Corner(card, 12)
				UI.RarityStyle(card, TIER[a.tier or 1] or "Rare")
				local chip = UI.IconChip(card, a.icon or "⭐", Rarity.Get(TIER[a.tier or 1] or "Rare").color, 52)
				chip.Position = UDim2.fromOffset(12, 12)
				chip.ZIndex = 4
				UI.Text(card, a.name, 19, T.Text, "Display", { Position = UDim2.fromOffset(76, 8), Size = UDim2.new(1, -90, 0, 24), ZIndex = 4, TextWrapped = false })
				UI.Text(card, a.intro or "", 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(76, 32), Size = UDim2.new(1, -90, 0, 30), ZIndex = 4 })
				UI.Text(card, a.text or "", 15, T.Gold, "Bold", { Position = UDim2.fromOffset(76, 64), Size = UDim2.new(1, -90, 0, 22), ZIndex = 4 })
				if a.need then
					local bar = UI.Bar(card, T.Gold, UDim2.new(1, -100, 0, 16), a.n .. " / " .. a.need, 0)
					bar.back.Position = UDim2.fromOffset(76, 92)
					bar.back.ZIndex = 4
					bar:Set(a.n / a.need)
				end
				for i, c in ipairs(a.choices or {}) do
					local _, h = UI.Button(card, c.label, T.Gold, UDim2.fromOffset(210, 42), function()
						req("LegendChoose", { id = a.id, choice = c.id }, "RarityEpic")
					end)
					h.Position = UDim2.fromOffset(76 + (i - 1) * 222, 94)
					h.ZIndex = 5
				end
			end
			for _, dn in ipairs(lv.done) do
				local card = UI.Card(body, UDim2.new(1, -12, 0, 70), T.Panel)
				local chip = UI.IconChip(card, dn.icon or "⭐", T.Grey, 44)
				chip.Position = UDim2.fromOffset(12, 13)
				local t = dn.title and TitlesCfg.ById[dn.title]
				UI.Text(card, dn.name .. "  ✓" .. (t and ('  <font color="#FFD54A">title: ' .. t.name .. "</font>") or ""), 17, T.Text, "Display", { Position = UDim2.fromOffset(68, 6), Size = UDim2.new(1, -80, 0, 22), TextWrapped = false })
				UI.Text(card, dn.text or "", 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(68, 32), Size = UDim2.new(1, -(dn.canRewind and 260 or 80), 0, 32) })
				-- 0.1.104 Legend Rewind (Store token): reopen this story's choice
				if dn.canRewind then
					local have = lv.rewinds or 0
					local _, h = UI.Button(card, have > 0 and ("Choose again (" .. have .. ")") or "Choose again", have > 0 and T.Gold or T.Grey, UDim2.fromOffset(170, 40), function()
						if have > 0 then
							req("LegendRewind", { id = dn.id }, "RarityEpic")
						else
							UI.Toast("Buy a Legend Rewind in the Store (Gems), then choose again here", "info")
						end
					end)
					h.AnchorPoint = Vector2.new(1, 0.5)
					h.Position = UDim2.new(1, -12, 0.5, 0)
				end
			end
			-- 0.1.101 Hall of Firsts (WorldFirstService): who did it first in the whole game
			UI.Section(body, "🏆", "Hall of Firsts", T.Gold, "first in the whole game = World First title, next 9 = Pioneer")
			if not State.worldFirsts then
				State.worldFirsts = {}
				task.spawn(function()
					local res = Net.Request("WorldFirsts")
					if res.ok and type(res.data) == "table" then
						State.worldFirsts = res.data
						State.onLegends()
					end
				end)
			end
			for _, e in ipairs(State.worldFirsts) do
				local row = UI.Card(body, UDim2.new(1, -12, 0, 34), T.Panel)
				local who = e.holder and ('<font color="#FFD54A">' .. e.holder .. "</font>  +" .. math.max(0, e.n - 1) .. " pioneers") or "nobody yet"
				UI.Text(row, e.label .. "   " .. who, 15, T.Text, "Semi", { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), TextWrapped = false })
			end
		elseif tab == "Ach" then
			local st = p.ach or {}
			local done, claimedN = st.done or {}, st.claimed or {}
			local n = 0
			for _ in pairs(done) do
				n += 1
			end
			UI.Section(body, "🏆", "Achievements", T.Purple, n .. " / " .. #AchievementsCfg.List)
			-- title picker
			local titleRow = UI.Card(body, UDim2.new(1, -12, 0, 54), T.Purple:Lerp(T.Panel, 0.75))
			local cur = TitlesCfg.ById[(p.title == nil and TitlesCfg.Default) or p.title or ""]
			UI.Text(titleRow, "Title:  " .. (cur and ("« " .. cur.name .. " »") or "none") .. "   (all titles: Bag -> title button)", 16, T.Text, "Display", { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -200, 1, 0) })
			if cur then
				local _, h = UI.Button(titleRow, "Hide title", T.Grey, UDim2.fromOffset(150, 40), function()
					req("SetTitle", {})
				end)
				h.AnchorPoint = Vector2.new(1, 0.5)
				h.Position = UDim2.new(1, -12, 0.5, 0)
			end
			-- unlocked & unclaimed first, then in progress, then claimed
			local order = {}
			for i, a in ipairs(AchievementsCfg.List) do
				local rank = (done[a.id] and not claimedN[a.id]) and 0 or (done[a.id] and 2 or 1)
				table.insert(order, { a = a, rank = rank, i = i })
			end
			table.sort(order, function(x, y)
				if x.rank ~= y.rank then
					return x.rank < y.rank
				end
				return x.i < y.i
			end)
			for _, o in ipairs(order) do
				local a = o.a
				local isDone = done[a.id] == true
				local card = New("Frame", { Size = UDim2.new(1, -12, 0, 74), BackgroundColor3 = Color3.new(1, 1, 1), Parent = body })
				UI.Corner(card, 12)
				if isDone then
					UI.RarityStyle(card, a.rarity or "Rare")
				else
					UI.Gradient(card, T.PanelTop, T.PanelDeep, 90)
					UI.Stroke(card, T.Edge, 2.5)
				end
				local chip = UI.IconChip(card, a.icon, isDone and Rarity.Get(a.rarity or "Rare").color or T.Grey, 48)
				chip.Position = UDim2.fromOffset(12, 13)
				chip.ZIndex = 4
				UI.Text(card, a.name .. (a.title and ('  <font color="#FFD54A">title: ' .. a.title .. "</font>") or ""), 18, T.Text, "Display", { Position = UDim2.fromOffset(72, 8), Size = UDim2.new(1, -250, 0, 22), ZIndex = 4, TextWrapped = false })
				UI.Text(card, a.desc .. "   •   " .. PearlsCfg.Icon .. " " .. a.pearls, 13, T.Text, "Semi", { Position = UDim2.fromOffset(72, 32), Size = UDim2.new(1, -250, 0, 16), ZIndex = 4 })
				local v = math.min(achValue(p, a), a.count)
				if not isDone then
					local bar = UI.Bar(card, T.Purple, UDim2.new(1, -250, 0, 12), UI.Format(v) .. " / " .. UI.Format(a.count))
					bar.back.Position = UDim2.fromOffset(72, 52)
					bar:Set(v / a.count)
				end
				local label, color, action
				if isDone and not claimedN[a.id] then
					label, color, action = "Claim " .. PearlsCfg.Icon .. a.pearls, T.Green, function()
						req("AchievementClaim", { id = a.id }, "RarityEpic")
					end
				elseif isDone and a.title and p.title ~= a.id then
					label, color, action = "Wear Title", T.Purple, function()
						req("SetTitle", { id = a.id })
					end
				elseif isDone then
					label, color = (p.title == a.id) and "Wearing ✓" or "Done ✓", T.Grey
				else
					label, color = "Locked", T.Grey
				end
				local _, h = UI.Button(card, label, color, UDim2.fromOffset(150, 42), function()
					if action then
						action()
					end
				end)
				h.AnchorPoint = Vector2.new(1, 0.5)
				h.Position = UDim2.new(1, -12, 0.5, 0)
				h.ZIndex = 5
			end
		else
			-- Story: chapters by island
			local q = State.quest
			local cur = q and q.step or 1
			-- remake HUD: the tracker is one line now, so the current step's details + Replay / Skip tutorial live here
			local now = q and QuestsCfg.ById[q.id or ""]
			if now then
				local nc = UI.Card(body, UDim2.new(1, -12, 0, 118), T.Gold:Lerp(T.Panel, 0.72))
				nc.LayoutOrder = -1
				UI.Text(nc, "NOW: " .. now.title, 20, T.Gold, "Display", { Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 0, 24), TextWrapped = false })
				UI.Text(nc, now.text or "", 16, T.Text, "Bold", { Position = UDim2.fromOffset(16, 36), Size = UDim2.new(1, -330, 0, 20) })
				UI.Text(nc, now.hint or "", 14, T.TextSoft, "Semi", { Position = UDim2.fromOffset(16, 60), Size = UDim2.new(1, -330, 0, 50), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
				local _, rh = UI.Button(nc, "Replay talk", T.Ocean, UDim2.fromOffset(140, 40), function()
					UI.CloseWindow("Quests")
					require(script.Parent.Quest).Dialog(q.speaker or QuestsCfg.SpeakerOf(now), q.lines or now.dialog)
				end)
				rh.AnchorPoint = Vector2.new(1, 0.5)
				rh.Position = UDim2.new(1, q.tutorial and -170 or -16, 0.5, 0)
				if q.tutorial then
					local _, sh = UI.Button(nc, "Skip tutorial", T.Grey, UDim2.fromOffset(140, 40), function()
						UI.Confirm(SN.Text("Skip the Daybreak tutorial? You keep everything you have, but miss its rewards."), function()
							task.spawn(Net.Request, "QuestSkipTutorial")
							UI.CloseWindow("Quests")
						end, nil, "Skip", "Keep playing")
					end)
					sh.AnchorPoint = Vector2.new(1, 0.5)
					sh.Position = UDim2.new(1, -16, 0.5, 0)
				end
			end
			-- O1: the Trials of the Wild Current board (server QuestService, push "Quest" .trials once E05 is reached)
			if q and q.trials then
				local doneN, openN = 0, 0
				for _, e in ipairs(q.trials) do
					local t = QuestsCfg.TrialById[e.id]
					if t and not t.soon then
						openN += 1
						doneN += e.done and 1 or 0
					end
				end
				local gate = QuestsCfg.ById.E05 and QuestsCfg.ById.E05.goal.level or 70
				UI.Section(body, "⚓", "Trials of the Wild Current", T.Gold, doneN .. " / " .. openN .. " passed")
				UI.Text(body, "Any order. Each trial pays on its own. Pass them all and reach Lv." .. gate .. SN.Text(" to open the way to the Wild Current (Backflow Peak)."), 14, T.TextSoft, "Semi", { Size = UDim2.new(1, -12, 0, 36), TextWrapped = true })
				for _, e in ipairs(q.trials) do
					local t = QuestsCfg.TrialById[e.id]
					if t then
						local card = UI.Card(body, UDim2.new(1, -12, 0, 100), (e.done and T.Green or T.Panel):Lerp(T.Panel, e.done and 0.7 or 0))
						local chip = UI.IconChip(card, t.icon, t.soon and T.Grey or (e.done and T.Green or T.Gold), 52)
						chip.Position = UDim2.fromOffset(12, 18)
						UI.Text(card, t.name .. (t.soon and "  (coming soon)" or ""), 19, t.soon and T.TextSoft or T.Text, "Display", { Position = UDim2.fromOffset(76, 8), Size = UDim2.new(1, -270, 0, 24), TextWrapped = false })
						UI.Text(card, t.text, 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(76, 34), Size = UDim2.new(1, -270, 0, 34), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
						if e.sub then
							local parts = {}
							for _, s in ipairs(e.sub) do
								table.insert(parts, s.label .. " " .. s.n .. "/" .. s.need)
							end
							UI.Text(card, table.concat(parts, "   or   "), 14, e.done and T.Green or T.Gold, "Bold", { Position = UDim2.fromOffset(76, 72), Size = UDim2.new(1, -270, 0, 18) })
						elseif not t.soon then
							local bar = UI.Bar(card, e.done and T.Green or T.Gold, UDim2.new(1, -270, 0, 14), e.n .. " / " .. e.need)
							bar.back.Position = UDim2.fromOffset(76, 74)
							bar:Set(e.need > 0 and e.n / e.need or 0)
						end
						local rw = t.reward or {}
						UI.Text(card, "+" .. UI.Format(rw.exp or 0) .. " EXP", 18, t.soon and T.TextSoft or T.Gold, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 14), Size = UDim2.fromOffset(180, 24), TextXAlignment = Enum.TextXAlignment.Right })
						UI.Text(card, e.done and "PASSED" or (t.soon and "LOCKED" or (COIN .. " " .. UI.Format(rw.beli or 0))), 15, e.done and T.Green or T.TextSoft, "Bold", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 44), Size = UDim2.fromOffset(180, 20), TextXAlignment = Enum.TextXAlignment.Right })
					end
				end
			end
			UI.Section(body, "📖", GameConfig.SagaName, T.Gold, math.min(cur - 1, #QuestsCfg.Main) .. " / " .. #QuestsCfg.Main .. " steps")
			local chapters, orderIds = {}, {}
			for i, s in ipairs(QuestsCfg.Main) do
				if not chapters[s.island] then
					chapters[s.island] = { first = i, last = i }
					table.insert(orderIds, s.island)
				end
				chapters[s.island].last = i
			end
			for _, islandId in ipairs(orderIds) do
				local ch = chapters[islandId]
				local isl = Islands.ById[islandId]
				local total = ch.last - ch.first + 1
				local doneN = math.clamp(cur - ch.first, 0, total)
				local state = doneN >= total and "✅" or (doneN > 0 or cur == ch.first) and "▶" or "🔒"
				local card = UI.Card(body, UDim2.new(1, -12, 0, 64), (state == "▶" and T.Gold or T.Panel):Lerp(T.Panel, state == "▶" and 0.7 or 0))
				UI.Text(card, state .. "  " .. ChartsView.Name(isl or islandId) .. (islandId == "Daybreak" and "  (tutorial)" or ""), 20, T.Text, "Display", { Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -32, 0, 24) })
				local bar = UI.Bar(card, T.Gold, UDim2.new(1, -32, 0, 14), doneN .. " / " .. total)
				bar.back.Position = UDim2.fromOffset(16, 38)
				bar:Set(doneN / total)
				if state == "▶" and QuestsCfg.Main[cur] then
					UI.Text(body, "   Now: " .. QuestsCfg.Main[cur].title .. "  —  " .. QuestsCfg.Main[cur].text, 15, T.Gold, "Bold")
				end
			end
			-- G2 (0.1.478, Brief B): the Sealed Orders found so far, one per boss step done (from the quest step, no save
			-- field); each carries the wax ring seal with three waves
			local found = {}
			for _, id in ipairs(QuestsCfg.SealedOrderList or {}) do
				local s = QuestsCfg.ById[id]
				if s and s.index and cur > s.index then
					table.insert(found, id)
				end
			end
			if #found > 0 then
				UI.Section(body, "📜", "Sealed Orders", T.Gold, #found .. " / " .. #QuestsCfg.SealedOrderList)
				UI.Text(body, "No signature. Only a wax ring seal with three waves.", 14, T.TextSoft, "Semi", { Size = UDim2.new(1, -12, 0, 20), TextWrapped = true })
				for _, id in ipairs(found) do
					local s = QuestsCfg.ById[id]
					local card = UI.Card(body, UDim2.new(1, -12, 0, 64), T.Panel)
					UI.Text(card, ChartsView.Name(Islands.ById[s.island] or s.island) .. "  ·  " .. s.title, 15, T.Gold, "Bold", { Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -32, 0, 18), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
					UI.Text(card, QuestsCfg.SealedOrders[id], 14, T.Text, "Semi", { Position = UDim2.fromOffset(16, 26), Size = UDim2.new(1, -32, 0, 34), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
				end
			end
		end
	end
	render()
	onProfile(win, render)
end

-- ===================== PETS =====================
function Panels.Pets()
	-- like the Bag: a grid of square tiles (the pet itself), name on hover, sorted the way you like
	local win = UI.Window("Pets", "Pets", UDim2.fromOffset(980, 620), T.Green, "🐾", { fullscreen = true })
	local selected
	local sortBy = "Recent"
	local top = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.6, -10, 0, 40), Parent = win.body })
	local left = UI.Scroll(win.body, UDim2.new(0.6, -10, 1, -48))
	left.Position = UDim2.fromOffset(0, 48)
	New("UIGridLayout", { CellSize = UDim2.fromOffset(96, 96), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = left })
	New("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), Parent = left })
	local right = UI.Card(win.body, UDim2.new(0.4, 0, 1, 0))
	right.Position = UDim2.new(0.6, 0, 0, 0)
	UI.Pad(right, 12)
	local render, empty
	render = function()
		clear(left)
		clear(right)
		clear(top)
		local p = State.profile
		if not p then
			return
		end
		local pets = p.pets or {}
		local bar = UI.TabBar(top, { { "Recent", "🕒", "Recent", T.Ocean }, { "Rarity", "⭐", "Rarity", T.Gold }, { "Level", "📈", "Level", T.Green } }, sortBy, function(id)
			sortBy = id
			render()
		end, 32)
		bar.Size = UDim2.new(1, -90, 1, 0)
		UI.Text(top, #pets .. "/" .. PetsCfg.MaxPets, 18, T.Text, "Number", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 6), Size = UDim2.fromOffset(80, 24), TextXAlignment = Enum.TextXAlignment.Right })
		if empty then
			empty:Destroy()
			empty = nil
		end
		if #pets == 0 then
			-- v0.25.101 (owner: the hint sat squeezed in one grid cell): a centred empty card over the grid area
			empty = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 48), Size = UDim2.new(0.6, -10, 1, -48), Parent = win.body })
			UI.List(empty, nil, 14, Enum.HorizontalAlignment.Center).VerticalAlignment = Enum.VerticalAlignment.Center
			local eggs = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(240, 110), LayoutOrder = 1, Parent = empty })
			UI.List(eggs, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center)
			UI.VoxelEgg(eggs, "SeaEgg", 100)
			UI.VoxelEgg(eggs, "GoldenEgg", 100)
			UI.Text(empty, "NO COMPANIONS YET", 20, T.Text, "Display", { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 2 })
			for i, line in ipairs({ { "egg", "Hatch eggs from chests or the Store" }, { "bait", "Buy Sea Bait at the General Store, bring a wild creature under 35% HP, then press Capture" } }) do
				local row = New("Frame", { BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.3, Size = UDim2.new(0.85, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 + i, Parent = empty })
				UI.Corner(row, 10)
				New("UIPadding", { PaddingLeft = UDim.new(0, 56), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), Parent = row })
				UI.Icon(row, line[1], 36, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -46, 0.5, 0) }) -- (x is inside the 56 px padding)
				UI.Text(row, line[2], 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextYAlignment = Enum.TextYAlignment.Center })
			end
		end
		local order = {}
		for i, pet in ipairs(pets) do
			if PetsCfg.ById[pet.species] then
				table.insert(order, { pet = pet, i = i, rank = Rarity.Get(PetsCfg.ById[pet.species].rarity).rank or 0 })
			end
		end
		table.sort(order, function(a, b)
			if sortBy == "Rarity" and a.rank ~= b.rank then
				return a.rank > b.rank
			elseif sortBy == "Level" and a.pet.level ~= b.pet.level then
				return a.pet.level > b.pet.level
			end
			return a.i > b.i -- newest first
		end)
		for k, o in ipairs(order) do
			local pet = o.pet
			local sp = PetsCfg.ById[pet.species]
			local isActive = p.activePet == pet.uid
			local tile = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1), LayoutOrder = k, Parent = left })
			UI.Corner(tile, 14)
			UI.RarityStyle(tile, sp.rarity, pet.uid == selected)
			UI.Tactile(tile)
			local key = sp.id .. "_" .. pet.stage
			local view = UI.ModelAsset("Pets", key) and UI.PetView(tile, pet, 84, false, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 4 })
			if not view then
				local chip = UI.IconChip(tile, sp.icon, PetsCfg.PaletteColors(sp.id, pet.pal)[1], 56)
				chip.AnchorPoint = Vector2.new(0.5, 0.5)
				chip.Position = UDim2.fromScale(0.5, 0.5)
				chip.ZIndex = 4
			end
			UI.Text(tile, "Lv." .. pet.level, 13, T.Text, "Number", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -5, 1, -3), Size = UDim2.fromOffset(50, 15), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })
			if isActive then
				UI.Text(tile, "⭐", 18, T.Gold, "Display", { Position = UDim2.fromOffset(4, 2), Size = UDim2.fromOffset(22, 22), ZIndex = 5 })
			end
			UI.Tooltip(tile, function()
				return "<b>" .. (pet.name or sp.stages[pet.stage]) .. "</b>" .. (pet.name and ("  " .. sp.stages[pet.stage]) or "") .. (isActive and "  (summoned)" or "") .. "\nLv." .. pet.level .. "  •  Stage " .. pet.stage .. "/3  •  " .. sp.rarity, Rarity.Get(sp.rarity).color
			end)
			tile.Activated:Connect(function()
				selected = pet.uid
				render()
			end)
		end
		-- detail
		local pet = selected and (function()
			for _, x in ipairs(pets) do
				if x.uid == selected then
					return x
				end
			end
			return nil
		end)() or (p.activePet and (function()
			for _, x in ipairs(pets) do
				if x.uid == p.activePet then
					return x
				end
			end
			return nil
		end)())
		UI.List(right, nil, 8, Enum.HorizontalAlignment.Center)
		if not pet then
			UI.Section(right, "🥚", "Egg Odds", T.Gold)
			-- v0.25.101: each egg as its model + one row per companion, most likely first (emoji in the text drew boxes)
			for i, id in ipairs({ "SeaEgg", "GoldenEgg" }) do
				local egg = PetsCfg.Eggs[id]
				if egg then
					local card = New("Frame", { BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.3, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = i, Parent = right })
					UI.Corner(card, 10)
					New("UIPadding", { PaddingLeft = UDim.new(0, 96), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = card })
					UI.VoxelEgg(card, id, 80, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -90, 0.5, 0) })
					local col = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
					UI.List(col, nil, 3)
					UI.Text(col, egg.name, 16, Rarity.Get(egg.rarity).color, "Display", { Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 0 })
					local list = {}
					for sid, w in pairs(egg.weights) do
						table.insert(list, { sid = sid, w = w })
					end
					table.sort(list, function(a, b)
						return a.w > b.w
					end)
					for k, it in ipairs(list) do
						local sp = PetsCfg.ById[it.sid]
						local r = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = k, Parent = col })
						UI.Text(r, sp and sp.stages[1] or it.sid, 14, sp and Rarity.Get(sp.rarity).color or T.Text, "Semi", { Size = UDim2.new(0.7, 0, 1, 0) })
						UI.Text(r, it.w .. "%", 14, T.Text, "Number", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.3, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
					end
				end
			end
			return
		end
		local sp = PetsCfg.ById[pet.species]
		-- 3D showcase of the Blender model (falls back to the icon chip until AssetService has loaded it)
		local key = sp.id .. "_" .. pet.stage
		if UI.ModelAsset("Pets", key) then
			local head = New("Frame", { Size = UDim2.new(1, 0, 0, 170), ClipsDescendants = true, Parent = right })
			UI.Corner(head, 12)
			UI.RarityStyle(head, sp.rarity, true)
			New("ImageLabel", { BackgroundTransparency = 1, Image = Tex.glow, ImageColor3 = sp.color:Lerp(Color3.new(1, 1, 1), 0.4), ImageTransparency = 0.25, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(190, 190), ZIndex = 3, Parent = head })
			UI.PetView(head, pet, 170, 0.7, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 5 })
		else
			local chip = UI.IconChip(right, sp.icon, PetsCfg.PaletteColors(sp.id, pet.pal)[1], 96)
			chip.Rotation = -5
		end
		-- pets v3: its name (filtered by the server) over the stage name, then its palette + Duck looks
		UI.Text(right, pet.name or sp.stages[pet.stage], 26, T.Text, "Display", { TextXAlignment = Enum.TextXAlignment.Center })
		if pet.name then
			UI.Text(right, sp.stages[pet.stage], 14, T.TextSoft, "Semi", { TextXAlignment = Enum.TextXAlignment.Center })
		end
		local palRow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), Parent = right })
		UI.List(palRow, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center).VerticalAlignment = Enum.VerticalAlignment.Center
		for i, c in ipairs(PetsCfg.PaletteColors(sp.id, pet.pal)) do
			local sw = New("Frame", { BackgroundColor3 = c, Size = UDim2.fromOffset(20, 20), LayoutOrder = i, Parent = palRow })
			UI.Corner(sw, 4)
			UI.Stroke(sw, T.Edge, 1)
		end
		if pet.pal and pet.pal.r then
			UI.Text(palRow, "RARE COAT", 13, T.Gold, "Display", { Size = UDim2.fromOffset(110, 20), LayoutOrder = 9 })
		end
		local lk = sp.looks and PetsCfg.Looks[sp.looks]
		if lk and pet.pal then
			UI.Text(right, (lk.hatNames[pet.pal.hat or 1] or "") .. "  •  " .. (lk.neckNames[pet.pal.neck or 1] or "") .. "  •  " .. (lk.markNames[pet.pal.mark or 1] or ""), 13, T.TextSoft, "Semi", { TextXAlignment = Enum.TextXAlignment.Center })
		end
		-- evolution line: small static models (current stage highlighted), names underneath
		if UI.ModelAsset("Pets", sp.id .. "_1") then
			local evo = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 58), Parent = right })
			New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = evo })
			for st = 1, 3 do
				local cell = New("Frame", { BackgroundColor3 = st == pet.stage and sp.color or T.Panel, BackgroundTransparency = st == pet.stage and 0.55 or 0.4, Size = UDim2.fromOffset(56, 56), LayoutOrder = st * 2, Parent = evo })
				UI.Corner(cell, 10)
				local vp = UI.ModelView(cell, "Pets", sp.id .. "_" .. st, 56, false)
				if vp and st > pet.stage then
					vp.ImageColor3 = Color3.fromRGB(40, 40, 60) -- not evolved yet: silhouette
				end
				if st < 3 then
					UI.Text(evo, ">", 18, T.TextSoft, "Display", { Size = UDim2.fromOffset(18, 56), LayoutOrder = st * 2 + 1, TextXAlignment = Enum.TextXAlignment.Center })
				end
			end
		end
		UI.Text(right, table.concat(sp.stages, "  >  "), 13, T.TextSoft, "Semi", { TextXAlignment = Enum.TextXAlignment.Center })
		local need = PetsCfg.ExpToNext(pet.level)
		local bar = UI.Bar(right, T.Green, UDim2.new(1, 0, 0, 18), pet.level >= PetsCfg.MaxLevel and "MAX" or ("Lv." .. pet.level .. "  " .. pet.exp .. "/" .. need))
		bar:Set(pet.level >= PetsCfg.MaxLevel and 1 or pet.exp / need)
		local bonusKey, values = next(sp.bonus)
		local v = values[pet.stage]
		local shown = (bonusKey == "crit" or bonusKey == "flee") and ("+" .. v) or ("+" .. math.floor(v * 100 + 0.5) .. "%")
		UI.Text(right, "Bonus: " .. shown .. " " .. sp.bonusText, 15, T.Gold, "Bold", { TextXAlignment = Enum.TextXAlignment.Center })
		UI.Text(right, PetsCfg.AbilityText(sp, pet.stage), 14, T.Value, "Semi", { TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Size = UDim2.new(1, 0, 0, 34) })
		local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 150), Parent = right })
		New("UIGridLayout", { CellSize = UDim2.fromOffset(180, 44), CellPadding = UDim2.fromOffset(8, 8), Parent = row })
		local isActive = p.activePet == pet.uid
		UI.Button(row, isActive and "Unsummon" or "⭐ Summon", isActive and T.Grey or T.Green, nil, function()
			req("PetSetActive", { uid = (not isActive) and pet.uid or nil }, (not isActive) and "PetSummon" or nil) -- 0.1.391
		end)
		if pet.stage < 3 then
			local lvNeed = PetsCfg.EvolveAt[pet.stage]
			local cost = PetsCfg.EvolveCost[pet.stage]
			local beli = math.floor(cost.beli * (PetsCfg.RarityMult[sp.rarity] or 1))
			local ready = pet.level >= lvNeed
			UI.Button(row, ready and "✨ Evolve" or ("Evolve at Lv." .. lvNeed), ready and T.Purple or T.Grey, nil, function()
				if not ready then
					return
				end
				UI.Confirm("Evolve into " .. sp.stages[pet.stage + 1] .. "?\nCost: " .. UI.Format(beli) .. " Doubloons + " .. cost.material .. "x " .. (ItemDB.Get(sp.material) and ItemDB.Get(sp.material).name or sp.material), function()
					req("PetEvolve", { uid = pet.uid }, "LevelUp")
				end, nil, "Evolve", "Cancel")
			end)
		end
		-- name: the first one is free, later renames cost Doubloons (server checks + filters it)
		UI.Button(row, pet.named and "Rename" or "Name it", T.Orange, nil, function()
			local cost = pet.named and ("\nRenaming costs " .. UI.Format(PetsCfg.RenameCost) .. " Doubloons.") or "\nThe first name is free."
			UI.AskText("Name", "Name your " .. sp.stages[pet.stage] .. " (up to " .. PetsCfg.NameMax .. " characters)." .. cost, pet.name or "", PetsCfg.NameMax, function(t)
				req("PetRename", { uid = pet.uid, name = t })
			end, pet.named and "Rename" or "Name")
		end)
		if sp.mount and pet.stage >= sp.mount.stage then
			UI.Button(row, "Ride (soon)", T.Grey, nil, function() end)
		end
		if not isActive then
			UI.Button(row, "Release", T.Red, nil, function()
				UI.Confirm("Release " .. sp.stages[pet.stage] .. " back into the sea? This cannot be undone.", function()
					selected = nil
					req("PetRelease", { uid = pet.uid })
				end, nil, "Release", "Keep")
			end)
		end
	end
	render()
	onProfile(win, render)
end

-- ===================== HATCH REVEAL (v0.25.12) =====================
-- One window for 1..10 eggs: each voxel egg wobbles, then pops into its companion (model or icon) in rarity color.
function Panels.HatchReveal(eggId, species)
	local n = #species
	if n == 0 then
		return
	end
	local cols = math.min(n, 5)
	local cell = 150
	local win = UI.Window("HatchReveal", n > 1 and ("Hatched x" .. n) or "Hatched!", UDim2.fromOffset(cols * (cell + 10) + 40, math.ceil(n / cols) * (cell + 40) + 120), T.Gold, "🥚")
	local grid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = win.body })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(cell, cell + 30), CellPadding = UDim2.fromOffset(10, 10), HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = grid })
	for i, id in ipairs(species) do
		local sp = PetsCfg.ById[id]
		local tier = Rarity.Get(sp and sp.rarity or "Common")
		local card = UI.Card(grid, nil, T.Panel)
		card.LayoutOrder = i
		local egg, tilt = UI.VoxelEgg(card, eggId, cell - 20, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6) })
		local delay0 = 0.35 + (i - 1) * 0.22
		task.delay(delay0, function()
			local t0 = os.clock()
			while os.clock() - t0 < 0.7 and egg.Parent do
				local k = (os.clock() - t0) / 0.7
				tilt(math.sin(k * 30) * 0.25 * k)
				task.wait()
			end
			if not card.Parent then
				return
			end
			egg:Destroy()
			card:FindFirstChild("CardGradient").Color = ColorSequence.new(tier.color:Lerp(Color3.new(1, 1, 1), 0.15), tier.color:Lerp(T.Panel, 0.5))
			local key = id .. "_1"
			if not (UI.ModelAsset("Pets", key) and UI.ModelView(card, "Pets", key, cell - 30, 0.8, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8) })) then
				UI.Icon(card, sp and sp.icon or "🥚", cell - 50, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 18) })
			end
			UI.Text(card, sp and sp.stages[1] or id, 14, T.Text, "Display", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 4, 1, -6), Size = UDim2.new(1, -8, 0, 34), TextXAlignment = Enum.TextXAlignment.Center })
			Audio.Play(tier.rank >= 3 and ("Rarity" .. tier.id) or "BlkPouch")
		end)
	end
end

-- ===================== PEARL SHOP =====================
-- Store (v0.24.0): GEMS (the Gem shop + Robux Gem packs) | BENEFITS | BOOSTS (Config/Store). Every benefit and boost
-- costs Gems or Robux and can be bought FOR ME or as a GIFT for a player in this server.
local storeTab = "Gems"
local function buyFor(it, currency, after)
	local Players = game:GetService("Players")
	local me = Players.LocalPlayer
	local others = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= me then
			table.insert(others, pl)
		end
	end
	local function go(toUserId)
		local res
		if currency == "gems" then
			res = req("StoreBuyGems", { id = it.id, to = toUserId }, "Purchase")
		else
			res = req("StoreBuyRobux", { id = it.id, to = toUserId })
		end
		if after then
			after(res)
		end
	end
	-- the chooser: for me / gift to someone
	local win = UI.Window("StoreGift", it.name, UDim2.fromOffset(420, math.min(560, 200 + #others * 46)), T.Purple, it.icon or "🎁")
	local body = win.body
	UI.List(body, nil, 8, Enum.HorizontalAlignment.Center)
	local priceText = UI.Text(body, (currency == "gems" and (PearlsCfg.Icon .. " " .. it.gems) or ("R$ " .. it.robux)) .. "  -  who is it for?", 15, T.Gold, "Display", { TextXAlignment = Enum.TextXAlignment.Center })
	if currency ~= "gems" then
		Prices.Apply(it.productId, it.robux, function(r)
			priceText.Text = "R$ " .. r .. "  -  who is it for?"
		end)
	end
	UI.Button(body, "FOR ME", T.Green, UDim2.fromOffset(300, 44), function()
		UI.CloseWindow("StoreGift")
		go(nil)
	end)
	UI.Text(body, #others > 0 and "GIFT TO A PLAYER:" or "No one else is in this server to gift", 12, T.TextSoft, "Semi", { TextXAlignment = Enum.TextXAlignment.Center })
	local list = UI.Scroll(body, UDim2.new(1, 0, 0, math.min(320, #others * 46)))
	UI.List(list, nil, 6, Enum.HorizontalAlignment.Center)
	for _, pl in ipairs(others) do
		UI.Button(list, "🎁 " .. pl.DisplayName, T.Purple, UDim2.fromOffset(300, 40), function()
			UI.CloseWindow("StoreGift")
			go(pl.UserId)
		end)
	end
end

-- v0.25.9 (owner reference): big item cards on the left, a large preview + description + big BUY buttons on the
-- right, currency pill next to the tabs. One shape for every entry: { icon, name, desc, color, kind, ... }.
local storePick = nil -- the picked card (entry id), kept while the window is reopened
function Panels.PearlShop(args)
	if args and args.tab then
		storeTab = args.tab
	end
	local win = UI.Window("PearlShop", "Store", UDim2.fromOffset(820, 580), T.Ocean, "🛍️", { fullscreen = true })
	local body = win.body
	local StoreCfg = require(ReplicatedStorage.Shared.Config.Store)
	local TokiCfg = require(Shared.Config.Toki)
	-- v0.25.73 (owner reference: one long store): every category in ONE scroll, a section title above each; the tabs
	-- jump to their section and light up as you scroll past it. Picking a card only redraws the detail panel (the
	-- whole grid used to rebuild = the scroll jumped back to the top), and the card size follows the scroll's real
	-- width whenever it changes (it was measured once while the window was still opening = only 2 columns).
	local TABS = { { "Gems", "💎", "GEMS", T.Ocean }, { "Benefits", "🎟️", "BENEFITS", T.Purple }, { "Boosts", "⚡", "BOOSTS", T.Orange } }
	local render

	local info, d = { boosts = {}, tokens = {}, gems = 0 }, nil
	local function fetch()
		local res = Net.Request("StoreInfo")
		if res.ok then
			info = res.data
		end
		local pr = Net.Request("PearlInfo")
		if pr.ok then
			d = pr.data
		end
	end

	-- the sections, top to bottom: { tab, title, icon, color, entries }
	local function sections()
		local p = State.profile
		local packs, shop, benefits, boosts = {}, {}, {}, {}
		for i, prod in ipairs(d and d.products or {}) do
			local cfg = PearlsCfg.Products[i] or {}
			table.insert(packs, { kind = "pack", id = "pack" .. prod.productId, icon = cfg.icon or "💎", name = cfg.name or prod.name, sub = "Gems", desc = PearlsCfg.Icon .. " " .. prod.pearls .. " Gems. Robux Gems are shop-only (not tradable).", prod = prod, color = T.Ocean })
		end
		for _, it in ipairs(PearlsCfg.Shop) do
			table.insert(shop, { kind = "gemshop", id = it.id, icon = it.icon, name = it.name, sub = "Gem Shop", desc = it.desc, it = it, owned = it.once and d and d.perks and d.perks[it.perk], color = Color3.fromRGB(40, 170, 160),
				egg = it.item and PetsCfg.Eggs[it.item] and it.item })
		end
		for _, pair in ipairs({ { StoreCfg.Benefits, benefits, T.Purple, "Benefit" }, { StoreCfg.Boosts, boosts, T.Orange, "Boost" } }) do
			for _, it in ipairs(pair[1]) do
				local active = it.boost and info.boosts and (info.boosts[it.boost] or 0) > os.time()
				local owned = it.tokiColor and p and p.tokiColorPick and p.tokiColorPick[it.tokiColor]
				table.insert(pair[2], { kind = "store", id = it.id, icon = it.icon, name = it.name, sub = pair[4], desc = it.desc, it = it, color = pair[3], owned = owned,
					active = active and math.ceil(((info.boosts[it.boost] or 0) - os.time()) / 60), tokens = info.tokens and info.tokens[it.id] or 0 })
			end
		end
		return {
			{ tab = "Gems", title = "Gem Packs", icon = "💎", color = T.Ocean, list = packs },
			{ tab = "Gems", title = "Gem Shop", icon = "🥚", color = Color3.fromRGB(40, 170, 160), list = shop },
			{ tab = "Benefits", title = "Benefits", icon = "🎟️", color = T.Purple, list = benefits },
			{ tab = "Boosts", title = "Boosts", icon = "⚡", color = T.Orange, list = boosts },
		}
	end

	local function bigButton(parent, text, color, onClick)
		local btn = UI.Button(parent, text, color, UDim2.new(1, 0, 0, 46), onClick)
		UI.Shine(btn, math.random())
		return btn
	end

	local function detail(panel, e)
		clear(panel)
		UI.Pad(panel, 20) -- v0.25.101: inside the bevel ring
		UI.List(panel, nil, 10, Enum.HorizontalAlignment.Center)
		-- frameless stage (owner reference): the item floats in a soft color glow with twinkles (v0.25.41: no rays)
		-- v0.25.101 (owner: buttons + notes fell out of the frame): the stage takes whatever height is left (flex fill),
		-- everything under it keeps its own height, so the panel always fits
		local stage = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = panel })
		New("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill, Parent = stage })
		New("ImageLabel", { BackgroundTransparency = 1, Image = Tex.glow, ImageColor3 = e.color:Lerp(Color3.new(1, 1, 1), 0.35), ImageTransparency = 0.25, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.15, 1.15), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = stage })
		UI.Sparkles(stage, Color3.new(1, 1, 1), 12, { star = 0.8 })
		if e.egg then
			UI.VoxelEgg(stage, e.egg, 150, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.9, 0.9), SizeConstraint = Enum.SizeConstraint.RelativeYY })
		elseif not UI.VoxelIcon(stage, e.icon, 150, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.85, 0.85), SizeConstraint = Enum.SizeConstraint.RelativeYY }) then
			UI.Icon(stage, e.icon, 150, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.75, 0.75), SizeConstraint = Enum.SizeConstraint.RelativeYY })
		end
		UI.Text(panel, e.sub, 13, e.color:Lerp(Color3.new(1, 1, 1), 0.45), "Display", { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 16) })
		UI.Text(panel, e.name, 24, T.Text, "Display", { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 34) })
		local status = e.active and ("ACTIVE: " .. e.active .. " min left (buying adds time)") or (e.owned and "Owned") or nil
		UI.Text(panel, e.desc .. (status and ("\n" .. status) or ""), 14, status and T.Green or T.TextSoft, "Semi", { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
		if e.kind == "store" and e.it.tokiColor and e.owned then
			-- v0.25.73 (owner: "where do I change it again?"): bought once = change it here (or Stats -> palette)
			bigButton(panel, "CHANGE COLOR", T.Gold, function()
				Panels.TokiColor({ kind = e.it.tokiColor })
			end)
		elseif e.kind == "store" then
			local it = e.it
			bigButton(panel, "BUY  " .. PearlsCfg.Icon .. " " .. it.gems, T.Green, function()
				buyFor(it, "gems", function(r)
					if r and r.ok then
						render()
					end
				end)
			end)
			local onSale = it.productId and it.productId ~= 0
			local rb = bigButton(panel, "BUY  R$ " .. it.robux, onSale and T.Green or T.Grey, function()
				if not onSale then
					UI.Toast("Robux purchase coming soon (use Gems)", "info")
					return
				end
				buyFor(it, "robux")
			end)
			Prices.Apply(it.productId, it.robux, function(r)
				rb.Text = "BUY  R$ " .. r
			end)
			if e.tokens > 0 then
				bigButton(panel, "USE (" .. e.tokens .. ")", T.Gold, function()
					if req("StoreUseToken", { id = it.id }).ok then
						render()
					end
				end)
			end
		elseif e.kind == "gemshop" and e.it.bulk then
			-- v0.25.12 (owner): buy 1 / 10 / 30 at a time
			local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 66), Parent = panel })
			New("UIGridLayout", { CellSize = UDim2.new(1 / #e.it.bulk, -6, 0, 60), CellPadding = UDim2.fromOffset(8, 0), Parent = row })
			for _, q in ipairs(e.it.bulk) do
				UI.Button(row, "x" .. q .. "\n" .. PearlsCfg.Icon .. " " .. (e.it.price * q), q == 1 and T.Green or q == 10 and T.Orange or T.Purple, UDim2.new(1, 0, 1, 0), function()
					if req("PearlShopBuy", { id = e.it.id, qty = q }, "Purchase").ok then
						render()
					end
				end)
			end
		elseif e.kind == "gemshop" then
			bigButton(panel, e.owned and "OWNED" or ("BUY  " .. PearlsCfg.Icon .. " " .. e.it.price), e.owned and T.Grey or T.Green, function()
				if not e.owned and req("PearlShopBuy", { id = e.it.id }, "Purchase").ok then
					render()
				end
			end)
		else
			local onSale = e.prod.productId ~= 0
			local bb = bigButton(panel, onSale and "BUY" or "COMING SOON", onSale and T.Green or T.Grey, function()
				if onSale then
					req("PearlBuyProduct", { productId = e.prod.productId })
				else
					UI.Toast("Coming soon", "info")
				end
			end)
			if onSale then
				Prices.Apply(e.prod.productId, nil, function(r)
					if r then
						bb.Text = "BUY  R$ " .. r
					end
				end)
			end
		end
		if d and (e.kind == "pack" or e.kind == "gemshop") then
			UI.Text(panel, string.format("Tradable %s • Shop-only %s\nEarned today %d / %d", UI.Format(d.pearls), UI.Format(d.bound), d.earnedToday, d.cap)
				.. (d.canTrade and "" or ("\n🔒 " .. (d.tradeWhy or ""))), 12, T.TextSoft, "Semi", { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
		end
	end

	-- one card (reference style): a vivid gradient that darkens toward the bottom where the name sits, a bright rim,
	-- a glow + drifting particles behind the item, a moving shine; ACTIVE / OWNED badge in the corner
	local function card(parent, e, order)
		local c = e.color
		local f = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1), LayoutOrder = order, Parent = parent })
		UI.Corner(f, 12)
		-- 0.1.150 UI cleanup: the category color tints a navy card (the vivid sky-blue / teal fills shouted), thin rim
		New("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, T.PanelTop:Lerp(c, 0.42)), ColorSequenceKeypoint.new(0.5, T.PanelTop:Lerp(c, 0.22)), ColorSequenceKeypoint.new(1, T.PanelDeep) }), Parent = f })
		local rim = UI.Stroke(f, c:Lerp(Color3.new(1, 1, 1), 0.3), 1.5)
		rim.Transparency = 0.35
		New("ImageLabel", { BackgroundTransparency = 1, Image = Tex.glow, ImageColor3 = Color3.new(1, 1, 1), ImageTransparency = 0.6, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.95, 0.95), SizeConstraint = Enum.SizeConstraint.RelativeXX, Parent = f })
		UI.Sparkles(f, Color3.new(1, 1, 1), 5, { star = 0.8, float = true })
		UI.Shine(f, order * 0.13)
		-- v0.25.101 (owner: the item sat high with an empty gap above the name): icon + name + sub + price are one
		-- centred column in the middle of the card
		local col = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -16, 1, -16), Parent = f })
		UI.List(col, nil, 2, Enum.HorizontalAlignment.Center).VerticalAlignment = Enum.VerticalAlignment.Center
		if e.egg then
			UI.VoxelEgg(col, e.egg, 90, { Size = UDim2.fromScale(0.66, 0.66), SizeConstraint = Enum.SizeConstraint.RelativeXX, LayoutOrder = 1 })
		else
			UI.Icon(col, e.icon, 90, { Size = UDim2.fromScale(0.62, 0.62), SizeConstraint = Enum.SizeConstraint.RelativeXX, LayoutOrder = 1 })
		end
		New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 6), LayoutOrder = 2, Parent = col })
		UI.Text(col, e.name, 15, T.Text, "Display", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 3 })
		UI.Text(col, e.sub, 11, Color3.new(1, 1, 1), "Semi", { Size = UDim2.new(1, 0, 0, 14), TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 4 }).TextTransparency = 0.3
		local price = e.kind == "pack" and "R$" or e.kind == "gemshop" and (e.owned and "Owned" or (PearlsCfg.Icon .. " " .. e.it.price)) or (PearlsCfg.Icon .. " " .. e.it.gems)
		if e.kind == "store" and e.owned then
			price = "Owned" -- (no ✓ in the pixel font)
		end
		local priceLbl = UI.Text(col, e.active and "ACTIVE" or price, 14, (e.active or e.owned) and T.Green or T.Gold, "Display", { Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, LayoutOrder = 5 })
		if e.kind == "pack" and e.prod.productId ~= 0 then
			Prices.Apply(e.prod.productId, nil, function(r)
				if r and priceLbl.Parent then
					priceLbl.Text = "R$ " .. r
				end
			end)
		end
		return f, rim
	end

	local cards = {} -- id -> { frame, rim, color }
	local scroll, panel, tabRefs, sectionY
	local function highlight(id)
		for cid, ref in pairs(cards) do
			local on = cid == id
			ref.rim.Color = on and T.Focus or ref.color:Lerp(Color3.new(1, 1, 1), 0.3)
			ref.rim.Thickness = on and 3 or 1.5
			ref.rim.Transparency = on and 0 or 0.35
		end
	end
	local function showTab(tab)
		for id, ref in pairs(tabRefs or {}) do
			ref.line.Visible = id == tab
			UI.SetButtonColor(ref.btn, id == tab and "gold" or T.Grey) -- 0.1.150: the open tab is gold, like every TabBar
		end
	end

	render = function(refetch)
		if refetch ~= false then
			fetch()
		end
		if not win.frame.Parent then
			return
		end
		local keepY = scroll and scroll.CanvasPosition.Y or nil
		clear(body)
		cards = {}
		-- top: category tabs (jump to their section) + the Gems pill
		local top = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), Parent = body })
		local tabBar = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.7, 0, 1, 0), Parent = top })
		UI.List(tabBar, Enum.FillDirection.Horizontal, 8)
		tabRefs = {}
		for i, t in ipairs(TABS) do
			local btn, h = UI.Button(tabBar, t[2] .. " " .. t[3], T.Grey, UDim2.fromOffset(170, 42), function()
				storeTab = t[1]
				showTab(t[1])
				local y = sectionY and sectionY[t[1]]
				if y and scroll then
					game:GetService("TweenService"):Create(scroll, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { CanvasPosition = Vector2.new(0, y) }):Play()
				end
			end)
			h.LayoutOrder = i
			local line = New("Frame", { BackgroundColor3 = T.Gold, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 6), Size = UDim2.new(0.7, 0, 0, 4), Visible = false, ZIndex = btn.ZIndex + 2, Parent = h })
			tabRefs[t[1]] = { btn = btn, line = line, color = t[4] }
		end
		local pill = New("Frame", { BackgroundColor3 = T.Inset, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 4), Size = UDim2.fromOffset(190, 42), Parent = top })
		UI.Stroke(pill, Color3.fromRGB(150, 225, 255), 1.5).Transparency = 0.4 -- 0.1.150: inset pill, thin gem-blue rim
		UI.Icon(pill, "💎", 34, { Position = UDim2.fromOffset(6, 4) })
		-- v0.25.63: the live "Pearls" attribute (set by the server the moment it spends)
		local gemsText = UI.Text(pill, "", 20, T.Text, "Display", { Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -52, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center, TextWrapped = false })
		local function showGems()
			gemsText.Text = UI.Format(Players.LocalPlayer:GetAttribute("Pearls") or (d and (d.pearls + d.bound)) or info.gems or 0)
		end
		showGems()
		local gemConn = Players.LocalPlayer:GetAttributeChangedSignal("Pearls"):Connect(showGems)
		gemsText.Destroying:Connect(function()
			gemConn:Disconnect()
		end)
		-- left: every section in one scroll; right: the detail of the picked card
		local split = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 60), Size = UDim2.new(1, 0, 1, -60), Parent = body })
		scroll = UI.Scroll(split, UDim2.new(0.62, -8, 1, 0))
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
		panel = UI.Card(split, UDim2.new(0.38, 0, 1, 0), T.Panel)
		panel.AnchorPoint = Vector2.new(1, 0)
		panel.Position = UDim2.fromScale(1, 0)
		local secs = sections()
		local blocks = {} -- { header, grid, layout, n }
		local pickedEntry
		for si, sec in ipairs(secs) do
			if #sec.list > 0 then
				local header = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 46), Parent = scroll })
				UI.Icon(header, sec.icon, 30, { Position = UDim2.fromOffset(4, 8) })
				UI.Text(header, sec.title, 24, T.Text, "Display", { Position = UDim2.fromOffset(42, 6), Size = UDim2.new(1, -50, 0, 32), TextYAlignment = Enum.TextYAlignment.Center })
				-- a glowing streak behind the title (reference)
				local streak = New("Frame", { BackgroundColor3 = sec.color, BorderSizePixel = 0, Position = UDim2.fromOffset(36, 34), Size = UDim2.new(0.6, 0, 0, 4), Parent = header })
				New("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = streak })
				local grid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 10), Parent = scroll })
				local layout = New("UIGridLayout", { CellSize = UDim2.fromOffset(180, 220), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
				for i, e in ipairs(sec.list) do
					local f, rim = card(grid, e, si * 100 + i)
					cards[e.id] = { frame = f, rim = rim, color = e.color }
					f.Activated:Connect(function()
						storePick = e.id
						storeTab = sec.tab
						highlight(e.id)
						detail(panel, e)
					end)
					if e.id == storePick then
						pickedEntry = e
					end
				end
				table.insert(blocks, { tab = sec.tab, header = header, grid = grid, layout = layout, n = #sec.list })
			end
		end
		-- size every section from the scroll's real width (again whenever it changes). A 100-px probe tells how much the
		-- UIScales above (screen + full-screen window) magnify offsets
		local probe = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(100, 1), Position = UDim2.fromOffset(0, -10), Parent = scroll })
		local function relayout()
			local W = 500
			pcall(function()
				local k = probe.AbsoluteSize.X / 100
				if k > 0 and scroll.AbsoluteSize.X > 0 then
					W = scroll.AbsoluteSize.X / k
				end
			end)
			W -= 24
			local perRow = math.max(2, math.floor((W + 10) / 190))
			local cellW = math.floor((W - (perRow - 1) * 10) / perRow)
			local cellH = math.floor(cellW * 1.2)
			local y = 0
			sectionY = {}
			for _, b in ipairs(blocks) do
				sectionY[b.tab] = sectionY[b.tab] or y
				b.header.Position = UDim2.fromOffset(4, y)
				y += 50
				local rows = math.ceil(b.n / perRow)
				b.layout.CellSize = UDim2.fromOffset(cellW, cellH)
				b.grid.Position = UDim2.fromOffset(4, y)
				b.grid.Size = UDim2.new(1, -12, 0, rows * (cellH + 10))
				y += rows * (cellH + 10) + 12
			end
			scroll.CanvasSize = UDim2.fromOffset(0, y + 20)
		end
		relayout()
		scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
		-- the tab of the section you are looking at lights up
		local function syncTab()
			local cy = scroll.CanvasPosition.Y + 30
			local cur = TABS[1][1]
			for _, t in ipairs(TABS) do
				if sectionY and sectionY[t[1]] and sectionY[t[1]] <= cy then
					cur = t[1]
				end
			end
			showTab(cur)
		end
		scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(syncTab)
		if keepY then
			scroll.CanvasPosition = Vector2.new(0, keepY)
		elseif args and args.tab and sectionY[args.tab] then
			scroll.CanvasPosition = Vector2.new(0, sectionY[args.tab])
		end
		syncTab()
		pickedEntry = pickedEntry or (secs[1].list[1] or secs[3].list[1])
		if pickedEntry then
			highlight(pickedEntry.id)
			detail(panel, pickedEntry)
		end
	end
	render()
end

-- ===================== TOKI COLOR (v0.25.72, owner) =====================
-- Pick your own color for a Toki you have (color wheel + brightness + the Toki palette), once its Store unlock is bought
-- (p.tokiColorPick[kind]; Gems or Robux right here). Saved with "SetTokiColor"; the Roar FX and the Stats label use it.
local tokiColorKind
function Panels.TokiColor(args)
	local TokiCfg = require(Shared.Config.Toki)
	local UIImages = require(Shared.Config.UIImages)
	local UIS = game:GetService("UserInputService")
	local GuiService = game:GetService("GuiService")
	local win = UI.Window("TokiColor", SN.Text("Toki Color"), UDim2.fromOffset(640, 560), T.Gold, "👑")
	if args and args.kind then
		tokiColorKind = args.kind
	end
	local pending -- the color being tried (hex), before SAVE
	local hsv = { 0, 0, 1 }
	local conns = {}
	win.frame.Destroying:Connect(function()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
	end)
	local render
	render = function()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		table.clear(conns)
		clear(win.body)
		local p = State.profile
		if not p then
			return
		end
		local owned = {}
		for _, k in ipairs(TokiCfg.Kinds) do
			if type(p.toki) == "table" and p.toki[k.id] then
				table.insert(owned, { k.id, k.icon, k.name, TokiCfg.ColorOf(p.toki[k.id]) })
			end
		end
		if #owned == 0 then
			UI.Text(win.body, SN.Text("You have no Toki yet. Conqueror Toki is born with 1 in 1000 characters; Armament and Observation come in the second sea."), 16, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 60) })
			return
		end
		local valid = false
		for _, o in ipairs(owned) do
			valid = valid or o[1] == tokiColorKind
		end
		if not valid then
			tokiColorKind = owned[1][1]
		end
		local kind = tokiColorKind
		UI.TabBar(win.body, owned, kind, function(id)
			tokiColorKind = id
			pending = nil
			render()
		end)
		local unlocked = p.tokiColorPick and p.tokiColorPick[kind]
		local current = p.toki[kind].color or TokiCfg.Colors[2]
		local shown = pending or current
		local col = TokiCfg.ColorOf({ color = shown })
		-- left: the preview
		local left = UI.Card(win.body, UDim2.new(0.38, -8, 1, -56), T.PanelDeep)
		left.Position = UDim2.fromOffset(0, 50)
		local sw = New("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 20), Size = UDim2.fromOffset(150, 150), BackgroundColor3 = col, Parent = left })
		UI.Corner(sw, 18)
		UI.Stroke(sw, Color3.new(1, 1, 1), 4)
		UI.Icon(sw, "crown", 80, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
		UI.Text(left, TokiCfg.ById[kind].name, 18, col:Lerp(Color3.new(1, 1, 1), 0.35), "Display", { Position = UDim2.fromOffset(10, 184), Size = UDim2.new(1, -20, 0, 24), TextXAlignment = Enum.TextXAlignment.Center })
		UI.Text(left, shown .. (pending and "  (not saved)" or ""), 14, T.TextSoft, "Semi", { Position = UDim2.fromOffset(10, 212), Size = UDim2.new(1, -20, 0, 20), TextXAlignment = Enum.TextXAlignment.Center })
		if unlocked then
			local _, sh = UI.Button(left, "SAVE", pending and T.Green or T.Grey, UDim2.new(1, -24, 0, 50), function()
				if pending then
					local res = req("SetTokiColor", { kind = kind, color = pending }, "Equip")
					if res.ok then
						pending = nil
					end
				end
			end)
			sh.AnchorPoint = Vector2.new(0.5, 1)
			sh.Position = UDim2.new(0.5, 0, 1, -12)
		else
			-- locked: buy the color choice here (same Store item)
			local it
			for _, e in ipairs(require(Shared.Config.Store).Benefits) do
				if e.tokiColor == kind then
					it = e
				end
			end
			UI.Text(left, "Random color. Unlock the color choice to pick your own, forever.", 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(12, 240), Size = UDim2.new(1, -24, 0, 40), TextXAlignment = Enum.TextXAlignment.Center })
			if it then
				local _, gh = UI.Button(left, PearlsCfg.Icon .. " " .. it.gems, T.Ocean, UDim2.new(1, -24, 0, 46), function()
					req("StoreBuyGems", { id = it.id }, "Purchase")
				end)
				gh.AnchorPoint = Vector2.new(0.5, 1)
				gh.Position = UDim2.new(0.5, 0, 1, -66)
				local rb, rh = UI.Button(left, "R$ " .. it.robux, T.Green, UDim2.new(1, -24, 0, 46), function()
					req("StoreBuyRobux", { id = it.id })
				end)
				rh.AnchorPoint = Vector2.new(0.5, 1)
				rh.Position = UDim2.new(0.5, 0, 1, -12)
				Prices.Apply(it.productId, it.robux, function(r)
					if rb.Parent then
						rb.Text = "R$ " .. r
					end
				end)
			end
		end
		-- right: wheel + brightness + the Toki palette
		local right = UI.Card(win.body, UDim2.new(0.62, 0, 1, -56), T.PanelDeep)
		right.Position = UDim2.new(0.38, 0, 0, 50)
		local wheel = New("ImageButton", { Image = UIImages.colorwheel or "", BackgroundTransparency = 1, AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(220, 220), ImageTransparency = unlocked and 0 or 0.7, Parent = right })
		wheel:SetAttribute("PxKeep", true)
		local slider = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 246), Size = UDim2.fromOffset(240, 16), Parent = right })
		New("UIGradient", { Color = ColorSequence.new(Color3.new(0, 0, 0), Color3.fromHSV(hsv[1], hsv[2], 1)), Parent = slider })
		local presets = New("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 14, 0, 276), Size = UDim2.new(1, -28, 0, 80), Parent = right })
		New("UIGridLayout", { CellSize = UDim2.fromOffset(40, 34), CellPadding = UDim2.fromOffset(6, 6), Parent = presets })
		local function try(hex)
			if not unlocked then
				UI.Toast("Unlock the color choice first", "bad")
				return
			end
			pending = hex
			render()
		end
		for _, hex in ipairs(TokiCfg.Colors) do
			local b = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = TokiCfg.ColorOf({ color = hex }), Parent = presets })
			UI.Stroke(b, hex == shown and Color3.new(1, 1, 1) or T.Edge, hex == shown and 3 or 2)
			UI.Tactile(b, true)
			b.Activated:Connect(function()
				try(hex)
			end)
		end
		local function screenPoint(input)
			return Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
		end
		local drag
		local function pick(input)
			if drag == "wheel" then
				local c = wheel.AbsolutePosition + wheel.AbsoluteSize / 2
				local d = (screenPoint(input) - c) / (wheel.AbsoluteSize.X / 2)
				hsv[1] = (math.atan2(-d.Y, d.X) / (2 * math.pi)) % 1
				hsv[2] = math.min(1, d.Magnitude)
				if hsv[3] < 0.08 then
					hsv[3] = 1
				end
			elseif drag == "slider" then
				hsv[3] = math.clamp((screenPoint(input).X - slider.AbsolutePosition.X) / math.max(1, slider.AbsoluteSize.X), 0, 1)
			end
			pending = "#" .. Color3.fromHSV(hsv[1], hsv[2], hsv[3]):ToHex():upper()
		end
		for _, o in ipairs({ { wheel, "wheel" }, { slider, "slider" } }) do
			o[1].InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					if not unlocked then
						UI.Toast("Unlock the color choice first", "bad")
						return
					end
					drag = o[2]
					pick(input)
				end
			end)
		end
		table.insert(conns, UIS.InputChanged:Connect(function(input)
			if drag and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				pick(input)
				sw.BackgroundColor3 = TokiCfg.ColorOf({ color = pending })
			end
		end))
		table.insert(conns, UIS.InputEnded:Connect(function(input)
			if drag and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				drag = nil
				render()
			end
		end))
		UI.Text(right, unlocked and "Drag on the wheel, set the brightness, or tap a swatch. Then SAVE." or "Locked: buy the color choice (left).", 13, T.TextSoft, "Semi", { Position = UDim2.new(0, 14, 1, -40), Size = UDim2.new(1, -28, 0, 30), TextXAlignment = Enum.TextXAlignment.Center })
	end
	render()
	onProfile(win, render)
end

-- ===================== INDEX (v0.25.127, owner: docs/Plan-Weapons-v2.md) =====================
-- Blade Ledger (every blade: stats, where it comes from, found yet) + Monsters + Bosses (how many you defeated).
-- p.index = { blades = { [id] = true }, kills = { [monsterId] = n } } (InventoryService / MonsterService).
local BLADE_LEDGER = {
	{ "Fathom", SN.Text("Forty Fathoms"), "Sword shop in " .. SN.Text("Epilogue Town") .. " (Mystery Blade), monsters Lv.8+" },
	{ "Tide", SN.Text("Twenty Tides"), "Mystery Blade (rare), MVP bosses" },
	{ "Awakened", SN.Text("Twenty Tides, Awakened"), "Coming soon" },
}
local indexTab = "Blades"
local Types = require(Shared.Config.DamageTypes)
function Panels.Index()
	local win = UI.Window("Index", "Index", UDim2.fromOffset(980, 600), T.Gold, "📖", { fullscreen = true })
	local body = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = win.body })
	local render
	render = function()
		clear(body)
		local p = State.profile
		if not p then
			return
		end
		local ix = p.index or {}
		local kills = ix.kills or {}
		local have = {}
		for id in pairs(ix.blades or {}) do
			have[id] = true
		end
		for _, e in ipairs(p.inventory or {}) do
			have[e.id] = true -- blades owned before the Index existed
		end
		UI.TabBar(body, { { "Sets", "🛡️", "Boss Gear" }, { "Blades", "⚔️", "Blades" }, { "Monsters", "💀", "Monsters" }, { "Bosses", "👑", "Bosses" } }, indexTab, function(t)
			indexTab = t
			render()
		end)
		local sc = UI.Scroll(body, UDim2.new(1, 0, 1, -50))
		sc.Position = UDim2.fromOffset(0, 50)
		UI.List(sc, nil, 10)
		New("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10), Parent = sc })
		local order = 0
		local function section(title, sub, count)
			order += 1
			local head = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = order, Parent = sc })
			UI.Text(head, title, 20, T.Gold, "Display", { Size = UDim2.new(1, -140, 0, 26), TextXAlignment = Enum.TextXAlignment.Left })
			UI.Text(head, sub, 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, -140, 0, 18), TextXAlignment = Enum.TextXAlignment.Left })
			UI.Text(head, count, 16, T.Text, "Number", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 4), Size = UDim2.fromOffset(140, 22), TextXAlignment = Enum.TextXAlignment.Right })
			order += 1
			local grid = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = sc })
			New("UIGridLayout", { CellSize = UDim2.fromOffset(150, 196), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
			return grid
		end
		local function cell(grid, i, rarity, lit)
			local c = New("Frame", { BackgroundColor3 = T.PanelDeep, LayoutOrder = i, Parent = grid })
			UI.Corner(c, 10)
			if lit and rarity then
				UI.RarityStyle(c, rarity)
			else
				UI.Stroke(c, T.Edge, 2)
			end
			return c
		end
		local function line(c, y, text, size, color, kind)
			return UI.Text(c, text, size, color, kind or "Semi", { Position = UDim2.fromOffset(6, y), Size = UDim2.new(1, -12, 0, size + 6), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
		end
		if indexTab == "Sets" then
			-- R4 boss farm: each boss's 3-piece set, what you own / wear, the set bonus, and the seal trade
			local worn = {}
			for _, uid in pairs(p.equipment or {}) do
				for _, e in ipairs(p.inventory or {}) do
					if e.uid == uid then
						worn[e.id] = true
					end
				end
			end
			local seals = p.bossSeals or {}
			for _, set in ipairs(GearSets.List) do
				local boss = MonstersCfg[set.boss]
				local nOwn = 0
				for _, id in ipairs(set.pieces) do
					nOwn += have[id] and 1 or 0
				end
				local sealN = seals[set.boss] or 0
				local grid = section(set.name, "Lv." .. set.level .. "  •  " .. (boss and boss.name or set.boss) .. "  •  " .. math.floor(set.chance * 100) .. "% each  •  Seals " .. sealN .. " / " .. GearSets.SealCost,
					nOwn .. " / 3")
				for i, id in ipairs(set.pieces) do
					local def = ItemDB.Get(id)
					local got = have[id]
					local c = cell(grid, i, def.rarity, got)
					if not UI.AccessoryView(c, id, 92, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2), ZIndex = 4 }) then
						UI.Icon(c, UI.ItemIconName(def), 80, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), ZIndex = 4 })
					end
					local nm = line(c, 96, def.name, 13, T.Text)
					UI.RarityText(nm, def.rarity)
					line(c, 116, def.kind .. "  Lv." .. (def.reqLevel or 1), 12, T.TextSoft)
					line(c, 134, worn[id] and "WEARING" or (got and "OWNED" or "NOT OWNED"), 12, worn[id] and T.Gold or (got and T.Green or T.TextSoft), "Display")
					local can = sealN >= GearSets.SealCost
					local _, h = UI.Button(c, GearSets.SealCost .. " SEALS", can and T.Green or T.PanelDeep, UDim2.new(1, -16, 0, 30), function()
						if not can then
							UI.Toast("Defeat " .. (boss and boss.name or set.boss) .. " for Boss Seals (" .. sealN .. " / " .. GearSets.SealCost .. ")", "bad")
							return
						end
						local res = req("SealTrade", { set = set.id, item = id }, "Purchase")
						if res.ok then
							task.delay(0.3, render)
						end
					end)
					h.AnchorPoint = Vector2.new(0.5, 1)
					h.Position = UDim2.new(0.5, 0, 1, -6)
					h.ZIndex = 5
				end
			end
		elseif indexTab == "Blades" then
			for _, tier in ipairs(BLADE_LEDGER) do
				local ids = ItemDB.Blades[tier[1]] or {}
				local n = 0
				for _, id in ipairs(ids) do
					n += have[id] and 1 or 0
				end
				local grid = section(tier[2], tier[3], n .. " / " .. #ids)
				for i, id in ipairs(ids) do
					local def = ItemDB.Get(id)
					local got = have[id]
					local c = cell(grid, i, def.rarity, got)
					-- v0.25.128 (owner): each blade's own block model; not found yet = a black silhouette, no stats
					UI.WeaponView(c, def, 96, false, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), ImageColor3 = got and Color3.new(1, 1, 1) or Color3.new(0, 0, 0), ZIndex = 4 })
					local nm = line(c, 96, got and def.name or "???", 14, T.Text)
					if got then
						UI.RarityText(nm, def.rarity)
						line(c, 118, "ATK " .. def.atk .. "  " .. (def.typeLabel or "Sword"), 12, T.TextSoft)
						line(c, 136, Formulas.StatLine(def, " "), 12, T.TextSoft)
					end
					line(c, 166, got and "FOUND" or "NOT FOUND", 13, got and T.Green or T.TextSoft, "Display")
				end
			end
		else
			local bosses = indexTab == "Bosses"
			for _, isl in ipairs(Islands.List) do
				local ids = {}
				if bosses then
					if isl.boss then
						table.insert(ids, isl.boss.id)
					end
				else
					for _, sp in ipairs(isl.spawns or {}) do
						if not table.find(ids, sp.monster) then
							table.insert(ids, sp.monster)
						end
					end
				end
				local defs = {}
				for _, id in ipairs(ids) do
					local d = MonstersCfg[id]
					if d then
						table.insert(defs, d)
					end
				end
				if #defs > 0 then
					local n = 0
					for _, d in ipairs(defs) do
						n += (kills[d.id] or 0) > 0 and 1 or 0
					end
					local lv = isl.levels and ("Lv." .. isl.levels[1] .. "-" .. isl.levels[2]) or ""
					local grid = section(ChartsView.Name(isl), lv, n .. " / " .. #defs)
					for i, d in ipairs(defs) do
						local k = kills[d.id] or 0
						local c = cell(grid, i, bosses and "Epic" or "Common", k > 0)
						if k > 0 then
							UI.MonsterView(c, d.id, 96, false, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2), ZIndex = 4 })
						else
							line(c, 26, "?", 44, T.TextSoft, "Display")
						end
						line(c, 100, k > 0 and d.name or "???", 14, T.Text)
						-- remake: weak (+) / resist (-) damage types once you have met it (Config/DamageTypes)
						local res, weak = Types.Pair(d.id)
						local tl = line(c, 122, "Lv." .. d.level .. ((k > 0 and weak) and ("  +" .. string.upper(weak) .. " -" .. string.upper(res)) or ""), 12, T.TextSoft)
						tl.TextColor3 = T.TextSoft
						line(c, 144, string.rep("★", d.stars or 1), 12, T.Gold)
						line(c, 166, k > 0 and ("Defeated " .. UI.Format(k)) or "Not met yet", 12, k > 0 and T.Green or T.TextSoft, "Display")
					end
				end
			end
		end
	end
	render()
end

function Panels.Open(name, args)
	local f = Panels[name]
	if f then
		f(args)
	end
end

function Panels.Toggle(name)
	local id = windowIds[name] or name
	if UI.IsOpen(id) then
		UI.CloseWindow(id)
		return
	end
	if IS_PAGE[name] then -- 0.1.68: Y / T / K while another page is open flip the window to that page
		for other in pairs(IS_PAGE) do
			if UI.IsOpen(other) then
				Panels.SwapPage(other, name)
				return
			end
		end
	end
	Panels.Open(name)
end
Panels.Blacksmith = Panels.Refine
Panels.Talents = TalentsUI.Open
Panels.TalentPick = TalentsUI.Pick
Panels.Cook = CookUI.Open
Panels.Sailors = function() -- CR1 (UI/CrewPanel), the Sailors tab of the Crew window since GUI v2 phase C
	Panels.Crew({ tab = "sailors" })
end

return Panels
