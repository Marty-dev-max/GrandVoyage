-- MenuWheel (client, 0.1.68-remake, owner GPO-style reference): M opens a honeycomb of hexagon buttons round a
-- middle hex: the 6 you use most in the inner ring, the rest in the outer ring. Click / tap one = open that window;
-- the middle hex, M again, Esc or a click outside = close. Replaces the old MENU hub window (Panels.MenuHub calls it).
-- Hexagons are drawn as 3 rectangles turned 0 / 60 / 120 degrees (no image needed), the rim a slightly bigger one.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local UI = require(script.Parent.UIKit)

local MenuWheel = {}
local T = UI.Theme
local player = Players.LocalPlayer
local S = 66 -- hex radius (middle to corner), px before the screen scale
local GAP = 1.07
local INNER = { "Inventory", "Skills", "Quests", "Crew", "Pets", "PearlShop" } -- the inner ring, clockwise from the top

local gui, scale, closing
local open = false

local function hex(parent, r, color, z)
	local h = Instance.new("Frame")
	h.BackgroundTransparency = 1
	h.AnchorPoint = Vector2.new(0.5, 0.5)
	h.Position = UDim2.fromScale(0.5, 0.5)
	h.Size = UDim2.fromOffset(2 * r, 2 * r)
	h.ZIndex = z
	for _, a in ipairs({ 0, 60, 120 }) do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.fromOffset(r, r * math.sqrt(3))
		f.Rotation = a
		f.ZIndex = z
		f.Parent = h
	end
	h.Parent = parent
	return h
end

local function close()
	if not open or closing then
		return
	end
	closing = true
	for _, b in ipairs(gui.Wheel:GetChildren()) do
		local sc = b:FindFirstChildOfClass("UIScale")
		if sc then
			TweenService:Create(sc, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 }):Play()
		end
	end
	TweenService:Create(gui.Dim, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
	UI.SetHudHidden(false, "wheel")
	task.delay(0.16, function()
		gui:Destroy()
		gui, open, closing = nil, false, false
	end)
end
MenuWheel.Close = close

-- items = HUD.Menu rows { icon, id, color, key, label }; onPick(id) opens that window
function MenuWheel.Toggle(items, onPick)
	if open then
		close()
		return
	end
	open = true
	-- 0.1.322 (S2 QA phone check): on a phone the wheel's bottom hexes sat over the hotbar's skill row: the HUD hides
	-- while the wheel is open there (it comes back on close)
	if UI.IsMobile then
		UI.SetHudHidden(true, "wheel")
	end
	gui = Instance.new("ScreenGui")
	gui.Name = "MenuWheel"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local dim = Instance.new("TextButton")
	dim.Name = "Dim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.Size = UDim2.fromScale(1, 1)
	dim.Parent = gui
	dim.Activated:Connect(close)
	TweenService:Create(dim, TweenInfo.new(0.15), { BackgroundTransparency = 0.7 }):Play()
	local wheel = Instance.new("Frame")
	wheel.Name = "Wheel"
	wheel.BackgroundTransparency = 1
	wheel.AnchorPoint = Vector2.new(0.5, 0.5)
	wheel.Position = UDim2.fromScale(0.5, 0.5)
	wheel.Size = UDim2.fromOffset(0, 0)
	wheel.Parent = gui
	scale = Instance.new("UIScale")
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	scale.Scale = math.clamp(math.min(vp.X / 900, vp.Y / 780), 0.5, 1.15)
	scale.Parent = wheel

	-- ring slots: inner = flat-top neighbours (30 + 60k degrees, sqrt(3) S), outer = the spots touching two of them
	local order, rest = {}, {}
	local byId = {}
	for _, it in ipairs(items) do
		if not it.page then -- Stats / Talents live inside the Skills window
			byId[it[2]] = it
		end
	end
	for _, id in ipairs(INNER) do
		if byId[id] then
			table.insert(order, byId[id])
			byId[id] = nil
		end
	end
	for _, it in ipairs(items) do
		if byId[it[2]] then
			table.insert(rest, it)
		end
	end
	local slots = {}
	for k = 0, 5 do
		local a = math.rad(-90 + 60 * k)
		table.insert(slots, Vector2.new(math.cos(a), math.sin(a)) * math.sqrt(3) * S * GAP)
	end
	for _, deg in ipairs({ -60, 60, 120, -120, 0, 180 }) do -- diagonals first: 4 outer hexes sit evenly
		local a = math.rad(deg)
		table.insert(slots, Vector2.new(math.cos(a), math.sin(a)) * 3 * S * GAP)
	end
	for _, it in ipairs(rest) do
		table.insert(order, it)
	end

	-- 0.1.70 (owner reference: clean wheel): charcoal hexes with just a big icon on a dark disc, the name of the one
	-- you point at on a plaque above the wheel (with its key), an X in the middle
	local RIM, FILL, TOP, HOT = Color3.fromRGB(16, 16, 19), Color3.fromRGB(46, 46, 51), Color3.fromRGB(60, 60, 66), Color3.fromRGB(84, 84, 92)
	local reach = (#order > 6 and 3 or math.sqrt(3)) * S * GAP + S -- farthest hex edge from the middle
	local disc = Instance.new("Frame")
	disc:SetAttribute("PxKeep", true) -- stays round (PixelUI squares corners)
	disc.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
	disc.BackgroundTransparency = 0.2
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Size = UDim2.fromOffset(2 * reach - S * 0.6, 2 * reach - S * 0.6)
	disc.ZIndex = 1
	local dc = Instance.new("UICorner")
	dc.CornerRadius = UDim.new(0.5, 0)
	dc.Parent = disc
	disc.Parent = wheel
	local plaque = Instance.new("Frame")
	plaque.BackgroundColor3 = Color3.fromRGB(18, 18, 21)
	plaque.AnchorPoint = Vector2.new(0.5, 1)
	plaque.Position = UDim2.fromOffset(0, -(#order > 6 and 3 * S * GAP * math.sin(math.rad(60)) or math.sqrt(3) * S * GAP) - S * 0.87 - 14)
	plaque.Size = UDim2.fromOffset(260, 46)
	plaque.Rotation = -2
	plaque.ZIndex = 8
	plaque.Parent = wheel
	UI.Stroke(plaque, Color3.fromRGB(70, 70, 78), 2)
	local title = UI.Text(plaque, "Menu", 22, Color3.new(1, 1, 1), "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 9 })
	local Hotkeys = require(script.Parent.Parent.Controllers.Hotkeys)
	local function nameOf(it)
		if not it then
			return "Menu"
		end
		local key = it[4] and Hotkeys.Label(it[2]) or ""
		return it[5] .. (key ~= "" and ("  [" .. key .. "]") or "")
	end

	local function button(at, it, delay)
		local b = Instance.new("TextButton")
		b.Text = ""
		b.AutoButtonColor = false
		b.BackgroundTransparency = 1
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.Position = UDim2.fromOffset(at.X, at.Y)
		b.Size = UDim2.fromOffset(S * 1.8, S * 1.6)
		b.ZIndex = 2
		local sc = Instance.new("UIScale")
		sc.Scale = 0
		sc.Parent = b
		local rim = hex(b, S, RIM, 2)
		local fill = hex(b, S - 5, FILL, 3)
		hex(b, S - 13, TOP, 4)
		if it then
			UI.GuideTag(b, "Wheel:" .. it[2]) -- QuestGuide: the hex of the window a quest step needs
		end
		b.Parent = wheel
		TweenService:Create(sc, TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, delay), { Scale = 1 }):Play()
		local function paint(on)
			for _, f in ipairs(fill:GetChildren()) do
				f.BackgroundColor3 = on and HOT or FILL
			end
			for _, f in ipairs(rim:GetChildren()) do
				f.BackgroundColor3 = on and (it and it[3] or T.Red):Lerp(Color3.new(1, 1, 1), 0.25) or RIM
			end
		end
		b.MouseEnter:Connect(function()
			TweenService:Create(sc, TweenInfo.new(0.12), { Scale = 1.08 }):Play()
			paint(true)
			title.Text = it and nameOf(it) or "Close"
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(sc, TweenInfo.new(0.12), { Scale = 1 }):Play()
			paint(false)
			title.Text = "Menu"
		end)
		return b
	end

	-- the middle: a big dark X = close
	local center = button(Vector2.zero, nil, 0)
	for _, a in ipairs({ 45, -45 }) do
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = Color3.fromRGB(26, 26, 30)
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5, 0.5)
		bar.Size = UDim2.fromOffset(S * 1.05, S * 0.24)
		bar.Rotation = a
		bar.ZIndex = 6
		bar.Parent = center
	end
	center.Activated:Connect(close)

	local points = (player:GetAttribute("StatPoints") or 0) + (player:GetAttribute("SkillPoints") or 0) + (player:GetAttribute("TalentPicks") or 0) + (player:GetAttribute("FruitPoints") or 0) + (player:GetAttribute("FavorPoints") or 0)
	for i, it in ipairs(order) do
		local at = slots[i]
		if not at then
			break
		end
		local b = button(at, it, 0.03 * i)
		UI.Icon(b, it[1], 74, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 6 })
		if it[2] == "Skills" and points > 0 then -- unspent points: a red dot on the Skills hex
			local dot = Instance.new("Frame")
			dot.BackgroundColor3 = T.Red
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Position = UDim2.fromScale(0.78, 0.2)
			dot.Size = UDim2.fromOffset(24, 24)
			dot.ZIndex = 7
			dot.Parent = b
			UI.Stroke(dot, RIM, 2)
			UI.Text(dot, points > 99 and "99+" or tostring(points), 12, Color3.new(1, 1, 1), "Number", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 8 })
		end
		b.Activated:Connect(function()
			close()
			onPick(it[2])
		end)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
end

function MenuWheel.IsOpen()
	return open
end

UserInputService.InputBegan:Connect(function(input)
	if open and input.KeyCode == Enum.KeyCode.Escape then
		close()
	end
end)

return MenuWheel
