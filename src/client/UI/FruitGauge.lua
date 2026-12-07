-- FruitGauge (0.1.221 Fruits v3 F2, owner 8 Dec): your Fruit Mastery, bottom-right of the HUD.
-- A voxel tube (square corners like the rest of the UI) filled with liquid in the fruit's own colors, as far as this
-- level's EXP goes: the liquid springs to its new level, a row of pixel blocks bobs on its surface and bubbles rise.
-- The Mastery level sits on top of the tube; hovering it shows "EXP x / y". Hidden while you have no fruit.
-- Reads the player attributes Fruit / FruitMastery / FruitExp (FruitService.SetAttributes), so it fills live.
-- HUD.Layout places it (FruitGauge.Place).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UI = require(script.Parent.UIKit)
local FruitsCfg = require(ReplicatedStorage.Shared.Config.Fruits)

local T = UI.Theme
local New = UI.New
local player = Players.LocalPlayer

local G = {}
local TUBE_W, TUBE_H = 34, 78
local frame, tube, fill, grad, surface, level, icon, flash
local scale
local baseScale = 1
local blocks = {}
local shown, vel, target = 0, 0, 0
local lastLevel = nil

local function need(lv)
	return FruitsCfg.NeedFor(lv)
end

local function bubble(color)
	if not tube or shown < 0.08 then
		return
	end
	local s = math.random(3, 5)
	local b = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(math.random(20, 80) / 100, 0, 1, -3), Size = UDim2.fromOffset(s, s), BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.6), BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 4, Parent = tube })
	local d = 0.6 + math.random() * 0.5
	UI.Tween(b, d, { Position = UDim2.new(b.Position.X.Scale, 0, 1 - shown + 0.04, 0), BackgroundTransparency = 0.85 })
	task.delay(d, function()
		b:Destroy()
	end)
end

-- level up: the tube flashes, the number pops, the liquid drops and refills from the bottom
local function levelUp()
	flash.BackgroundTransparency = 0
	UI.Tween(flash, 0.35, { BackgroundTransparency = 1 })
	scale.Scale = baseScale * 1.18
	UI.Tween(scale, 0.4, { Scale = baseScale }, Enum.EasingStyle.Back)
	shown, vel = 0, 0
end

local function refresh()
	local fid = player:GetAttribute("Fruit")
	local f = fid and FruitsCfg.ById[fid]
	frame.Visible = f ~= nil
	if not f then
		lastLevel = nil
		return
	end
	local lv = player:GetAttribute("FruitMastery") or 1
	local exp = player:GetAttribute("FruitExp") or 0
	local max = lv >= FruitsCfg.Mastery.Max
	target = max and 1 or math.clamp(exp / math.max(1, need(lv)), 0, 1)
	level.Text = max and "MAX" or tostring(lv)
	level.TextSize = max and 18 or (lv >= 100 and 20 or 24)
	grad.Color = ColorSequence.new(f.swirl or f.color, f.color:Lerp(Color3.new(0, 0, 0), 0.2))
	for _, b in ipairs(blocks) do
		b.BackgroundColor3 = (f.swirl or f.color):Lerp(Color3.new(1, 1, 1), 0.25)
	end
	local id = UI.IconId("fruit_" .. string.lower(fid))
	if id then
		icon.Image = id
	end
	if lastLevel and lv > lastLevel then
		levelUp()
	end
	lastLevel = lv
end

function G.Build()
	frame = New("Frame", { Name = "FruitGauge", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(TUBE_W + 24, TUBE_H + 44), BackgroundTransparency = 1, Visible = false, Parent = UI.Root })
	scale = New("UIScale", { Parent = frame })
	-- the tube
	tube = New("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.fromOffset(TUBE_W, TUBE_H), BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.15, ClipsDescendants = true, ZIndex = 2, Parent = frame })
	UI.Corner(tube)
	UI.Stroke(tube, T.Edge, 2)
	fill = New("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Parent = tube })
	grad = New("UIGradient", { Rotation = 90, Parent = fill })
	-- a row of pixel blocks bobbing on the surface of the liquid
	surface = New("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 4), BackgroundTransparency = 1, ZIndex = 4, Parent = tube })
	local n = 6
	for i = 1, n do
		local b = New("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new((i - 0.5) / n, 0, 1, 0), Size = UDim2.new(1 / n, 1, 0, 4), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 4, Parent = surface })
		table.insert(blocks, b)
	end
	-- glossy stripe + quarter ticks
	New("Frame", { Position = UDim2.new(0, 4, 0, 5), Size = UDim2.new(0, 3, 1, -10), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.65, BorderSizePixel = 0, ZIndex = 5, Parent = tube })
	for i = 1, 3 do
		New("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, i / 4, 0), Size = UDim2.new(0.3, 0, 0, 2), BackgroundColor3 = T.Edge, BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 5, Parent = tube })
	end
	flash = New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 6, Parent = tube })
	-- the fruit icon caps the tube; the Mastery level sits on top of it; the word under the tube
	icon = New("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ZIndex = 7, Parent = frame })
	level = UI.Text(frame, "1", 24, Color3.new(1, 1, 1), "Number", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 22), Size = UDim2.fromOffset(TUBE_W + 24, 26), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 8 })
	New("UIStroke", { Color = Color3.fromRGB(15, 18, 32), Thickness = 2, Parent = level })
	UI.Text(frame, "MASTERY", 10, T.TextSoft, "Display", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(TUBE_W + 40, 12), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 3 })
	-- hover: the EXP of this level
	local hit = New("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = frame })
	UI.Tooltip(hit, function()
		local fid = player:GetAttribute("Fruit")
		local f = fid and FruitsCfg.ById[fid]
		if not f then
			return nil
		end
		local lv = player:GetAttribute("FruitMastery") or 1
		if lv >= FruitsCfg.Mastery.Max then
			return "<b>" .. f.name .. "</b>\nFruit Mastery MAX", f.color
		end
		return "<b>" .. f.name .. "</b>  Mastery " .. lv .. "\nEXP " .. UI.Format(player:GetAttribute("FruitExp") or 0) .. " / " .. UI.Format(need(lv)), f.color
	end)
	for _, a in ipairs({ "Fruit", "FruitMastery", "FruitExp" }) do
		player:GetAttributeChangedSignal(a):Connect(refresh)
	end
	refresh()
	-- the liquid springs to its level (overshoots and settles), blocks bob, bubbles rise now and then
	local t, nextBubble = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		if not frame.Visible then
			return
		end
		dt = math.min(dt, 0.05)
		t += dt
		vel += (target - shown) * 90 * dt
		vel *= math.exp(-9 * dt)
		shown = math.clamp(shown + vel * dt, 0, 1)
		fill.Size = UDim2.fromScale(1, shown)
		surface.Position = UDim2.new(0, 0, 1 - shown, 0)
		surface.Visible = shown > 0.02 and shown < 0.99
		for i, b in ipairs(blocks) do
			b.Position = UDim2.new((i - 0.5) / #blocks, 0, 1, math.floor(math.sin(t * 3 + i * 1.1) * 1.5 + 0.5))
		end
		if t >= nextBubble then
			nextBubble = t + 0.5 + math.random() * 0.9
			local f = FruitsCfg.ById[player:GetAttribute("Fruit") or ""]
			if f then
				bubble(f.swirl or f.color)
			end
		end
	end)
	return frame
end

-- HUD.Layout: bottom-right corner (on touch screens left of the attack button)
function G.Place(pos, s)
	if frame then
		frame.Position = pos
		baseScale = s or 1
		scale.Scale = baseScale
	end
end

return G
