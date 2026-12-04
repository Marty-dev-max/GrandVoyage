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
local INNER = { "Inventory", "Skills", "Quests", "Guild", "Pets", "PearlShop" } -- the inner ring, clockwise from the top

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
	TweenService:Create(dim, TweenInfo.new(0.15), { BackgroundTransparency = 0.45 }):Play()
	local wheel = Instance.new("Frame")
	wheel.Name = "Wheel"
	wheel.BackgroundTransparency = 1
	wheel.AnchorPoint = Vector2.new(0.5, 0.5)
	wheel.Position = UDim2.fromScale(0.5, 0.5)
	wheel.Size = UDim2.fromOffset(0, 0)
	wheel.Parent = gui
	scale = Instance.new("UIScale")
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	scale.Scale = math.clamp(math.min(vp.X / 700, vp.Y / 600), 0.5, 1.4)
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

	local center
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
		local col = it and it[3] or T.PanelDeep
		hex(b, S, T.Edge, 2)
		local fill = hex(b, S - 5, T.PanelDeep:Lerp(col, 0.4), 3)
		hex(b, S - 14, T.PanelTop:Lerp(col, 0.55), 4)
		b.Parent = wheel
		TweenService:Create(sc, TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, delay), { Scale = 1 }):Play()
		local base = 1
		b.MouseEnter:Connect(function()
			TweenService:Create(sc, TweenInfo.new(0.12), { Scale = 1.1 }):Play()
			for _, f in ipairs(fill:GetChildren()) do
				f.BackgroundColor3 = T.PanelDeep:Lerp(col, 0.7)
			end
			if it and center then
				center.Label.Text = string.upper(it[5])
			end
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(sc, TweenInfo.new(0.12), { Scale = base }):Play()
			for _, f in ipairs(fill:GetChildren()) do
				f.BackgroundColor3 = T.PanelDeep:Lerp(col, 0.4)
			end
			if center then
				center.Label.Text = "MENU"
			end
		end)
		return b
	end

	center = button(Vector2.zero, nil, 0)
	UI.Text(center, "MENU", 16, T.Gold, "Display", { Name = "Label", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(S * 1.5, 22), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
	UI.Text(center, "[" .. require(script.Parent.Parent.Controllers.Hotkeys).Label("MenuHub") .. "] close", 11, T.TextSoft, "Display", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.66), Size = UDim2.fromOffset(S * 1.5, 14), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
	center.Activated:Connect(close)

	local Hotkeys = require(script.Parent.Parent.Controllers.Hotkeys)
	for i, it in ipairs(order) do
		local at = slots[i]
		if not at then
			break
		end
		local b = button(at, it, 0.03 * i)
		UI.Icon(b, it[1], 50, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), ZIndex = 6 })
		UI.Text(b, string.upper(it[5]), 12, Color3.new(1, 1, 1), "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.68), Size = UDim2.fromOffset(S * 1.4, 16), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 6 })
		local key = it[4] and Hotkeys.Label(it[2]) or ""
		if key ~= "" then
			UI.Text(b, key, 11, T.Gold, "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.06), Size = UDim2.fromOffset(30, 14), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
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
