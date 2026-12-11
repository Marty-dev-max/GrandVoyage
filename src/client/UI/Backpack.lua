-- Backpack (0.1.207-remake, owner: "like Roblox's Backpack"): the ` key opens a panel above the hotbar with everything
-- you could hold (Shared/Modules/Hotbar Entries: fists, every weapon in the bag, your fruit, Toki, the tools).
-- Drag a tile onto a hotbar slot to put it there (a slot that had something swaps it), drag a hotbar slot onto another
-- to swap, drag a slot off the bar (or onto this panel) to take it off. Tap a tile = first empty slot / off the bar.
-- The layout goes to the server (SetHotbar) and comes back as p.hotbar / p.hotbarHidden.
-- UI/HUD builds the slots and calls Backpack.Bind(slotFrames, onDrop) so this module never requires the HUD.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Hotbar = require(Shared.Modules.Hotbar)
local Net = require(Shared.Modules.Net)
local UI = require(script.Parent.UIKit)
local SkillLook = require(script.Parent.SkillLook)
local ItemDB = require(Shared.Modules.ItemDB)
local State = require(script.Parent.Parent.State)

local Backpack = {}
local T = UI.Theme
local New = UI.New
local player = Players.LocalPlayer

local panel, grid, ghost
local slotFrames = {} -- [i] = the hotbar slot buttons (HUD)
local drag -- { key, fromSlot, start, moved }
Backpack.Changed = Instance.new("BindableEvent")

-- the image for a resolved hotbar entry (Hotbar.Resolve): weapons by item, tools by their skill icon
function Backpack.IconOf(r)
	if not r then
		return nil
	end
	if r.kind == "weapon" or (r.kind == "fists" and r.def) then -- 0.1.437: the Fists slot shows your martial style
		return UI.ItemIconId(r.def)
	elseif r.kind == "tool" then
		return SkillLook.IconId(r.skill)
	end
	return r.icon and UI.IconId(r.icon) or nil
end

function Backpack.IsOpen()
	return panel ~= nil and panel.Visible
end

local function pointer(input)
	if input and input.UserInputType == Enum.UserInputType.Touch then
		return Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
	end
	return UserInputService:GetMouseLocation()
end

local function inside(obj, pt)
	if not obj or not obj.Parent or not obj:IsDescendantOf(game) then
		return false
	end
	local a, s = obj.AbsolutePosition, obj.AbsoluteSize
	return pt.X >= a.X and pt.X <= a.X + s.X and pt.Y >= a.Y and pt.Y <= a.Y + s.Y
end

local function slotAt(pt)
	for i, f in pairs(slotFrames) do
		if f.Visible ~= false and inside(f, pt) then
			return i
		end
	end
	return nil
end

-- send a new layout (optimistic: the bar redraws at once)
local function save(slots, hidden)
	local p = State.profile
	if not p then
		return
	end
	p.hotbar = slots
	p.hotbarHidden = hidden
	State.Fire("cooldown")
	Backpack.Changed:Fire()
	task.spawn(function()
		local ok, res = Net.Request("SetHotbar", { slots = slots, hidden = hidden })
		if ok and type(res) == "table" then
			p.hotbar = res.hotbar
			p.hotbarHidden = res.hidden
		end
		State.Fire("cooldown")
		Backpack.Changed:Fire()
	end)
end

local function current()
	local p = State.profile
	local hidden = table.clone(p and type(p.hotbarHidden) == "table" and p.hotbarHidden or {})
	return Hotbar.Layout(p), hidden
end

-- put `key` in slot i (from slot `from` = a move / swap); i = nil = take it off the bar
function Backpack.Place(key, i, from)
	local slots, hidden = current()
	local was = table.find(slots, key)
	-- 0.1.437 (owner bug: swapping a weapon in the Backpack did not update the hotbar slot right away): when the new
	-- thing replaces the slot of what is in your hands, it goes into your hands too (gear, arts, skill row follow)
	local Combat = require(script.Parent.Parent.Controllers.Combat)
	local held = Combat.Held()
	local fromBag = i ~= nil and was == nil and held ~= "" and key ~= held -- (a move along the bar keeps hands)
	if i == nil then
		if was then
			slots[was] = ""
		end
		hidden[key] = true
	else
		local old = slots[i]
		slots[i] = key
		if was and was ~= i then
			slots[was] = old -- swap
		elseif old ~= "" and old ~= key then
			hidden[old] = true -- pushed off the bar by a tile from the bag
		end
		hidden[key] = nil
		-- 0.1.227 (owner): one melee + one ranged weapon on the bar: this one swaps out the one of its kind
		local _, dropped = Hotbar.OneEach(State.profile, slots, i)
		for _, k in ipairs(dropped) do
			hidden[k] = true
		end
	end
	local _ = from
	save(slots, hidden)
	-- (what was in hand left the bar: it was in slot i, or the new weapon of its kind pushed it off)
	if fromBag and not table.find(slots, held) then
		local r = Hotbar.Resolve(State.profile, key)
		if r and r.kind ~= "tool" then -- (a tool would be USED: the Sea Chart opens, the bottle uncorks)
			Combat.Hold(key)
		end
	end
end

local function tapTile(key)
	local slots = current()
	if table.find(slots, key) then
		Backpack.Place(key, nil)
		return
	end
	-- 0.1.227: a weapon of a kind already on the bar takes that one's slot (the other goes back to the Backpack)
	local cat = Hotbar.CatOf(State.profile, key)
	if cat then
		for i, k in ipairs(slots) do
			if k ~= "" and Hotbar.CatOf(State.profile, k) == cat then
				Backpack.Place(key, i)
				return
			end
		end
	end
	local free = table.find(slots, "")
	if free then
		Backpack.Place(key, free)
	else
		UI.Toast("The hotbar is full: drag it onto a slot", "info")
	end
end

local function endDrag(input)
	local d = drag
	drag = nil
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	if not d then
		return
	end
	if not d.moved then
		if not d.fromSlot then
			tapTile(d.key)
		end
		return
	end
	local pt = pointer(input)
	local i = slotAt(pt)
	if i then
		if i ~= d.fromSlot then
			Backpack.Place(d.key, i, d.fromSlot)
		end
	elseif d.fromSlot then
		Backpack.Place(d.key, nil) -- dragged off the bar
	end
end

local function startDrag(key, fromSlot, input)
	drag = { key = key, fromSlot = fromSlot, start = pointer(input), moved = false, input = input }
end

-- HUD hands us its slot buttons; a slot can be dragged only while the Backpack is open
function Backpack.Bind(frames, keyOf)
	slotFrames = frames
	for i, f in pairs(frames) do
		f.InputBegan:Connect(function(input)
			if not Backpack.IsOpen() then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				local key = keyOf(i)
				if key and key ~= "" then
					startDrag(key, i, input)
				end
			end
		end)
	end
end

UserInputService.InputChanged:Connect(function(input)
	if not drag then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	local pt = pointer(input)
	if not drag.moved and (pt - drag.start).Magnitude > 8 then
		drag.moved = true
		local r = Hotbar.Resolve(State.profile, drag.key)
		ghost = New("ImageLabel", { Name = "BackpackGhost", BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.2, Image = Backpack.IconOf(r) or "", ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(56, 56), ZIndex = 50, Parent = UI.Root })
		UI.Corner(ghost, 10)
		UI.Stroke(ghost, T.Gold, 2)
	end
	if ghost then
		local k = UI.GetScale()
		ghost.Position = UDim2.fromOffset(pt.X / k, pt.Y / k)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if drag and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		endDrag(input)
	end
end)

-- 0.1.262 (owner): the Backpack is split into sections (Hotbar.SECTIONS: Weapons / Martial Arts / Fruit / Toki /
-- Tools), each a header + its own grid; inside a section what you hold / have on the bar comes first, then by rarity
local function tileFor(parent, r, n, slots)
	local at = table.find(slots, r.key)
	local sec = Hotbar.Section(r)
	local tile = New("TextButton", { Name = r.key, Text = "", AutoButtonColor = false, BackgroundColor3 = T.PanelTop:Lerp(sec and sec.color or T.Ocean, 0.12), LayoutOrder = n, Parent = parent })
	UI.Corner(tile, 10)
	UI.Stroke(tile, at and T.Gold or T.Edge, at and 2.5 or 2)
	local img = Backpack.IconOf(r)
	New("ImageLabel", { BackgroundTransparency = 1, Image = img or "", ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(46, 46), Parent = tile })
	UI.Text(tile, r.name, 11, T.Text, "Bold", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -3), Size = UDim2.new(1, -6, 0, 26), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Bottom })
	if r.def then
		-- rarity: a thin bar along the bottom edge in the rarity color
		local ok, rar = pcall(ItemDB.Rarity, r.def)
		if ok and rar and rar.color then
			local bar = New("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -1), Size = UDim2.new(1, -14, 0, 3), BackgroundColor3 = rar.color, BorderSizePixel = 0, ZIndex = 3, Parent = tile })
			UI.Corner(bar, 2)
		end
	end
	if at then
		local cap = New("Frame", { BackgroundColor3 = T.PanelDeep, Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(18, 17), ZIndex = 3, Parent = tile })
		UI.Corner(cap, 5)
		UI.Text(cap, at == 10 and "0" or tostring(at), 12, T.Gold, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
	end
	tile.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			startDrag(r.key, nil, input)
		end
	end)
	UI.Tooltip(tile, function()
		return "<b>" .. r.name .. "</b>  (" .. (sec and sec.name or "") .. ")\n" .. (at and ("On the hotbar (" .. (at == 10 and "0" or at) .. "). Drag it off or tap to take it off.") or "Drag onto a hotbar slot (or tap: first empty slot)."), T.Gold
	end)
end

local function rank(r)
	if not r.def then
		return 0
	end
	local ok, rar = pcall(ItemDB.Rarity, r.def)
	return ok and rar and rar.rank or 0
end

local function render()
	if not grid then
		return
	end
	for _, c in ipairs(grid:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local p = State.profile
	if not p then
		return
	end
	local slots = Hotbar.Layout(p)
	local held = Hotbar.Held(p)
	local bySec = {}
	for n, r in ipairs(Hotbar.Entries(p)) do
		local sec = Hotbar.Section(r) or Hotbar.SECTION_BY_ID.tools
		bySec[sec.id] = bySec[sec.id] or {}
		r.n = n
		table.insert(bySec[sec.id], r)
	end
	local order = 0
	for _, sec in ipairs(Hotbar.SECTIONS) do
		local list = bySec[sec.id]
		if list and #list > 0 then
			table.sort(list, function(a, b)
				local ha, hb = a.key == held, b.key == held
				if ha ~= hb then
					return ha
				end
				local ba, bb = table.find(slots, a.key) ~= nil, table.find(slots, b.key) ~= nil
				if ba ~= bb then
					return ba
				end
				local ra, rb = rank(a), rank(b)
				if ra ~= rb then
					return ra > rb
				end
				return a.n < b.n
			end)
			order += 1
			local head = New("Frame", { Name = "Head_" .. sec.id, BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 26), LayoutOrder = order, Parent = grid })
			New("Frame", { BackgroundColor3 = sec.color, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 4), Size = UDim2.fromOffset(4, 18), Parent = head })
			UI.Icon(head, sec.icon, 20, { Position = UDim2.fromOffset(10, 3) })
			UI.Text(head, string.upper(sec.name) .. "  (" .. #list .. ")", 13, sec.color, "Display", { Position = UDim2.fromOffset(36, 3), Size = UDim2.new(1, -40, 0, 20), TextWrapped = false })
			New("Frame", { AnchorPoint = Vector2.new(0, 1), BackgroundColor3 = sec.color, BackgroundTransparency = 0.7, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 1), Parent = head })
			order += 1
			local box = New("Frame", { Name = "Grid_" .. sec.id, BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = grid })
			New("UIGridLayout", { CellSize = UDim2.fromOffset(84, 92), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = box })
			for k, r in ipairs(list) do
				tileFor(box, r, k, slots)
			end
		end
	end
end

local function build()
	panel = New("Frame", { Name = "Backpack", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -170), Size = UDim2.fromOffset(720, 380), BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.08, Visible = false, ZIndex = 1, Parent = UI.Root })
	UI.Corner(panel, 14)
	UI.Stroke(panel, T.Gold, 2.5)
	UI.Text(panel, "BACKPACK", 16, T.Gold, "Display", { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(0.5, 0, 0, 22) })
	UI.Text(panel, "Drag onto the hotbar  •  drag a slot off to remove  •  [`] close", 10, T.TextSoft, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 12), Size = UDim2.new(0.62, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Right })
	local scroll = New("ScrollingFrame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 38), Size = UDim2.new(1, -20, 1, -46), ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = panel })
	New("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = scroll })
	grid = scroll
	State.Changed:Connect(function(kind)
		if kind == "profile" and Backpack.IsOpen() then
			render()
		end
	end)
	Backpack.Changed.Event:Connect(function()
		if Backpack.IsOpen() then
			render()
		end
	end)
	-- fit small screens: never taller / wider than the space above the hotbar
	local function fit()
		local vs = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		local k = UI.GetScale()
		panel.Size = UDim2.fromOffset(math.min(720, vs.X / k - 40), math.clamp(vs.Y / k - 240, 200, 380))
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
end

function Backpack.Open()
	if not panel then
		build()
	end
	render()
	panel.Visible = true
	UI.Pop(panel)
	State.Fire("cooldown") -- the HUD shows the empty slots too while this is open
end

function Backpack.Close()
	if panel then
		panel.Visible = false
	end
	drag = nil
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	State.Fire("cooldown")
end

function Backpack.Toggle()
	if Backpack.IsOpen() then
		Backpack.Close()
	else
		Backpack.Open()
	end
end

local _ = player
return Backpack
