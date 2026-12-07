-- TokiGauge (0.1.257 Fruits v3 F9 Toki Mastery, owner 8 Dec: "separate gauges for Armament, Observation, Conqueror"):
-- one small liquid tube per Toki you own, each in its own colors (Config/Toki Mastery.Gauge), bottom-right of the
-- HUD, left of the Fruit Mastery tube (UI/FruitGauge). Same look: voxel tube, the liquid springs to this level's EXP,
-- pixel blocks bob on its surface, bubbles rise; the level sits on top, hovering shows EXP + the range bonus.
-- Reads the player attributes Toki ("Conqueror,Armament"), TokiLv_<Kind>, TokiExp_<Kind> (TokiService.SetAttributes).
-- HUD.Layout places it (TokiGauge.Place).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UI = require(script.Parent.UIKit)
local TokiCfg = require(ReplicatedStorage.Shared.Config.Toki)

local T = UI.Theme
local New = UI.New
local player = Players.LocalPlayer

local G = {}
local TUBE_W, TUBE_H = 24, 60
local UNIT_W = TUBE_W + 18
local FRUIT_W = 58 -- FruitGauge frame width (TUBE_W + 24 there): we sit left of it while you have a fruit
local frame, scale
local basePos, baseScale = UDim2.new(1, -16, 1, -18), 1
local stackUp = false -- touch screens: above the Fruit Mastery tube (the rocket button is left of it)
local tubes = {} -- kind -> unit

local function owned(kind)
	local list = player:GetAttribute("Toki")
	return type(list) == "string" and string.find("," .. list .. ",", "," .. kind .. ",", 1, true) ~= nil
end

local function bubble(u)
	if u.shown < 0.08 then
		return
	end
	local s = math.random(2, 4)
	local b = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(math.random(20, 80) / 100, 0, 1, -3), Size = UDim2.fromOffset(s, s), BackgroundColor3 = u.colors.top:Lerp(Color3.new(1, 1, 1), 0.6), BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 4, Parent = u.tube })
	local d = 0.6 + math.random() * 0.5
	UI.Tween(b, d, { Position = UDim2.new(b.Position.X.Scale, 0, 1 - u.shown + 0.04, 0), BackgroundTransparency = 0.85 })
	task.delay(d, function()
		b:Destroy()
	end)
end

local function build(kind, order)
	local colors = TokiCfg.Mastery.Gauge[kind]
	local def = TokiCfg.ById[kind]
	local u = { kind = kind, colors = colors, shown = 0, vel = 0, target = 0, blocks = {}, nextBubble = math.random() }
	u.frame = New("Frame", { Name = kind, LayoutOrder = order, Size = UDim2.fromOffset(UNIT_W, TUBE_H + 42), BackgroundTransparency = 1, Visible = false, Parent = frame })
	u.scale = New("UIScale", { Parent = u.frame })
	u.tube = New("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.fromOffset(TUBE_W, TUBE_H), BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.15, ClipsDescendants = true, ZIndex = 2, Parent = u.frame })
	UI.Corner(u.tube)
	UI.Stroke(u.tube, T.Edge, 2)
	u.fill = New("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Parent = u.tube })
	New("UIGradient", { Rotation = 90, Color = ColorSequence.new(colors.top, colors.bottom), Parent = u.fill })
	u.surface = New("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 3), BackgroundTransparency = 1, ZIndex = 4, Parent = u.tube })
	local n = 4
	for i = 1, n do
		local b = New("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new((i - 0.5) / n, 0, 1, 0), Size = UDim2.new(1 / n, 1, 0, 3), BackgroundColor3 = colors.top:Lerp(Color3.new(1, 1, 1), 0.3), BorderSizePixel = 0, ZIndex = 4, Parent = u.surface })
		table.insert(u.blocks, b)
	end
	New("Frame", { Position = UDim2.new(0, 3, 0, 4), Size = UDim2.new(0, 2, 1, -8), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.65, BorderSizePixel = 0, ZIndex = 5, Parent = u.tube })
	for i = 1, 4 do -- a tick every 5 levels of the 25
		New("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, i / 5, 0), Size = UDim2.new(0.3, 0, 0, 1), BackgroundColor3 = T.Edge, BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 5, Parent = u.tube })
	end
	u.flash = New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 6, Parent = u.tube })
	-- the kind's icon caps the tube, the level on top of it, the short name under the tube
	UI.Icon(u.frame, def and def.icon or "👑", 20, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 13), ZIndex = 7 })
	u.level = UI.Text(u.frame, "1", 18, Color3.new(1, 1, 1), "Number", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 18), Size = UDim2.fromOffset(UNIT_W, 20), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 8 })
	New("UIStroke", { Color = Color3.fromRGB(15, 18, 32), Thickness = 2, Parent = u.level })
	UI.Text(u.frame, colors.label, 8, colors.top, "Display", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(UNIT_W + 6, 10), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 3 })
	local hit = New("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = u.frame })
	UI.Tooltip(hit, function()
		local lv = player:GetAttribute("TokiLv_" .. kind) or 1
		local name = def and def.name or kind
		local range = string.format("Range x%.2f", TokiCfg.RangeMult(lv))
		if lv >= TokiCfg.Mastery.Max then
			return "<b>" .. name .. "</b>\nMastery MAX  " .. range, colors.top
		end
		return "<b>" .. name .. "</b>  Mastery " .. lv .. "\nEXP " .. UI.Format(player:GetAttribute("TokiExp_" .. kind) or 0) .. " / " .. UI.Format(TokiCfg.NeedFor(lv)) .. "\n" .. range, colors.top
	end)
	tubes[kind] = u
	return u
end

local function levelUp(u)
	u.flash.BackgroundTransparency = 0
	UI.Tween(u.flash, 0.35, { BackgroundTransparency = 1 })
	u.scale.Scale = 1.2
	UI.Tween(u.scale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
	u.shown, u.vel = 0, 0
end

local function refresh()
	local any = false
	for _, k in ipairs(TokiCfg.Kinds) do
		local u = tubes[k.id]
		local has = owned(k.id)
		u.frame.Visible = has
		if has then
			any = true
			local lv = player:GetAttribute("TokiLv_" .. k.id) or 1
			local exp = player:GetAttribute("TokiExp_" .. k.id) or 0
			local max = lv >= TokiCfg.Mastery.Max
			u.target = max and 1 or math.clamp(exp / math.max(1, TokiCfg.NeedFor(lv)), 0, 1)
			u.level.Text = max and "MAX" or tostring(lv)
			u.level.TextSize = max and 13 or 18
			if u.last and lv > u.last then
				levelUp(u)
			end
			u.last = lv
		else
			u.last = nil
		end
	end
	frame.Visible = any
	-- left of the Fruit Mastery tube while you have a fruit, in the corner otherwise
	local fruit = player:GetAttribute("Fruit") ~= nil
	if stackUp then
		frame.Position = basePos + UDim2.fromOffset(0, fruit and -(TUBE_H + 52) * baseScale or 0)
		return
	end
	local shift = fruit and (FRUIT_W + 16) * baseScale or 0 -- 0.1.258: the MASTERY word hangs 8 px past the tube
	frame.Position = basePos + UDim2.fromOffset(-shift, 0)
end

function G.Build()
	frame = New("Frame", { Name = "TokiGauge", AnchorPoint = Vector2.new(1, 1), Position = basePos, Size = UDim2.fromOffset(UNIT_W * 3 + 8, TUBE_H + 42), BackgroundTransparency = 1, Visible = false, Parent = UI.Root })
	scale = New("UIScale", { Parent = frame })
	New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = frame })
	for i, k in ipairs(TokiCfg.Kinds) do
		build(k.id, ({ Armament = 1, Observation = 2, Conqueror = 3 })[k.id] or i)
	end
	player:GetAttributeChangedSignal("Toki"):Connect(refresh)
	player:GetAttributeChangedSignal("Fruit"):Connect(refresh)
	for _, k in ipairs(TokiCfg.Kinds) do
		player:GetAttributeChangedSignal("TokiLv_" .. k.id):Connect(refresh)
		player:GetAttributeChangedSignal("TokiExp_" .. k.id):Connect(refresh)
	end
	refresh()
	local t = 0
	RunService.RenderStepped:Connect(function(dt)
		if not frame.Visible then
			return
		end
		dt = math.min(dt, 0.05)
		t += dt
		for _, u in pairs(tubes) do
			if u.frame.Visible then
				u.vel += (u.target - u.shown) * 90 * dt
				u.vel *= math.exp(-9 * dt)
				u.shown = math.clamp(u.shown + u.vel * dt, 0, 1)
				u.fill.Size = UDim2.fromScale(1, u.shown)
				u.surface.Position = UDim2.new(0, 0, 1 - u.shown, 0)
				u.surface.Visible = u.shown > 0.02 and u.shown < 0.99
				for i, b in ipairs(u.blocks) do
					b.Position = UDim2.new((i - 0.5) / #u.blocks, 0, 1, math.floor(math.sin(t * 3 + i * 1.3) * 1.2 + 0.5))
				end
				if t >= u.nextBubble then
					u.nextBubble = t + 0.6 + math.random() * 1.1
					bubble(u)
				end
			end
		end
	end)
	return frame
end

-- HUD.Layout: the same corner as the Fruit Mastery tube (we shift left of it ourselves)
function G.Place(pos, s, up)
	basePos, baseScale, stackUp = pos, s or 1, up == true
	if frame then
		scale.Scale = baseScale
		refresh()
	end
end

return G
