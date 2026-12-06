-- Crew Flag (0.1.120-remake, Plan-Origins-v2 sec 3.3 / O9): the crew leader paints the flag every crewmate's ship
-- flies on its sails (Config/SailArt: 32 x 32, 15 colours + see-through). Crew window -> "Flag" tab:
--  * the grid (tap / click / drag paints, phone friendly), tools Pencil / Fill / Eraser + Mirror (left-right),
--  * palette, templates (Config/SailArt Templates), Clear, Save ("SetCrewFlag", leader only), a live sail preview.
-- CF.ViewWindow(id) shows another crew's flag with a Report button ("ReportCrewFlag").
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SailArt = require(ReplicatedStorage.Shared.Config.SailArt)
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local UI = require(script.Parent.UIKit)

local CF = {}
local T = UI.Theme
local New = UI.New
local player = Players.LocalPlayer
local N = SailArt.Size
local SAIL = Color3.fromRGB(246, 241, 226)
local SAIL2 = Color3.fromRGB(226, 219, 198) -- checker for see-through cells

-- editor state, kept while the game runs (switching tabs keeps your work)
local draft, draftFor
local color, tool, mirror = 2, "pencil", false

local function req(action, payload)
	local res = Net.Request(action, payload)
	if res.msg and not res.throttled then
		UI.Toast(res.msg, res.ok and "good" or "bad")
	end
	return res
end

-- an emblem as merged Frames filling its parent
function CF.ArtView(parent, art)
	local holder = New("Frame", { Name = "Art", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = parent })
	art = SailArt.Norm(art)
	if art then
		for _, r in ipairs(SailArt.Rects(art)) do
			New("Frame", {
				BorderSizePixel = 0,
				BackgroundColor3 = SailArt.Palette[r[5]],
				Position = UDim2.fromScale(r[1] / N, r[2] / N),
				Size = UDim2.fromScale(r[3] / N, r[4] / N),
				Parent = holder,
			})
		end
	end
	return holder
end

-- a small sail under a yard with the emblem in the middle; returns the sail and a setter for the art
function CF.SailView(parent, size, art)
	local sail = New("Frame", { Name = "Sail", BackgroundColor3 = SAIL, BorderSizePixel = 0, Size = size, Parent = parent })
	UI.Stroke(sail, T.Edge, 2)
	New("Frame", { Name = "Yard", BackgroundColor3 = Color3.fromRGB(110, 72, 44), BorderSizePixel = 0, Size = UDim2.new(1, 16, 0, 7), Position = UDim2.new(0, -8, 0, -6), Parent = sail })
	New("Frame", { Name = "Foot", BackgroundColor3 = Color3.fromRGB(214, 206, 184), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 5), Position = UDim2.new(0, 0, 1, -5), Parent = sail })
	local slot = New("Frame", { Name = "Slot", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.62, 0.62), Parent = sail })
	New("UIAspectRatioConstraint", { AspectRatio = 1, Parent = slot })
	local view = CF.ArtView(slot, art)
	local function set(a)
		view:Destroy()
		view = CF.ArtView(slot, a)
	end
	return sail, set
end

local function hexOf(i)
	return string.format("%x", i)
end

-- the Flag tab of the Crew window. area = an empty frame; g = State.guild
function CF.Tab(area, g)
	local saved = SailArt.ValidNew(g.flag) and g.flag or nil
	local faction = player:GetAttribute("Faction") or "None"
	if g.leader ~= player.UserId then
		UI.List(area, nil, 10)
		UI.Text(area, "🏴 The flag of " .. g.name, 22, T.Gold, "Display", { Size = UDim2.new(1, 0, 0, 30), TextWrapped = false })
		local s = CF.SailView(area, UDim2.fromOffset(300, 250), saved or (faction ~= "Marine" and SailArt.Pirate) or nil)
		s.LayoutOrder = 2
		UI.Text(area, saved and "Every crewmate's ship flies this flag (Marines keep the fleet's mark)." or "No crew flag yet: ships fly the default colours.", 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 3 })
		UI.Text(area, "Only the crew leader can paint the crew flag.", 15, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 4 })
		return
	end
	if draftFor ~= g.id or not draft then
		draftFor = g.id
		draft = {}
		local src = saved or SailArt.Pirate
		for i = 1, SailArt.Len do
			draft[i] = src:sub(i, i)
		end
	end

	-- ===== the grid =====
	local box = New("Frame", { Name = "CanvasBox", BackgroundTransparency = 1, Size = UDim2.fromScale(0.47, 1), Parent = area })
	local canvas = New("TextButton", {
		Name = "FlagCanvas", Text = "", AutoButtonColor = false, BackgroundColor3 = T.Edge, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(1, 1), Parent = box,
	})
	New("UIAspectRatioConstraint", { AspectRatio = 1, Parent = canvas })
	UI.Stroke(canvas, T.Edge, 3)
	local cells = table.create(SailArt.Len)
	local function cellColor(i)
		local v = tonumber(draft[i], 16) or 0
		if v == 0 then
			local x, y = (i - 1) % N, (i - 1) // N
			return (x + y) % 2 == 0 and SAIL or SAIL2
		end
		return SailArt.Palette[v]
	end
	for i = 1, SailArt.Len do
		local x, y = (i - 1) % N, (i - 1) // N
		cells[i] = New("Frame", {
			BorderSizePixel = 0, BackgroundColor3 = cellColor(i),
			Position = UDim2.fromScale(x / N, y / N), Size = UDim2.fromScale(1 / N, 1 / N), Parent = canvas,
		})
	end

	-- ===== right column =====
	local side = UI.Scroll(area, UDim2.new(0.51, 0, 1, 0))
	side.Position = UDim2.fromScale(0.49, 0)
	UI.List(side, nil, 8)

	-- live preview (redrawn a beat after the last stroke)
	local prevRow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 150), LayoutOrder = 1, Parent = side })
	local _, setPreview = CF.SailView(prevRow, UDim2.fromOffset(170, 140), table.concat(draft))
	-- Save / Undo all / Clear beside the preview (always in view, the column below scrolls)
	local btns = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(184, 0), Size = UDim2.new(1, -184, 1, 0), Parent = prevRow })
	UI.List(btns, nil, 6)
	local dirtyToken = 0
	local function dirty()
		dirtyToken += 1
		local token = dirtyToken
		task.delay(0.15, function()
			if token == dirtyToken and prevRow.Parent then
				setPreview(table.concat(draft))
			end
		end)
	end

	local function setCell(x, y, ch)
		local i = y * N + x + 1
		if draft[i] ~= ch then
			draft[i] = ch
			cells[i].BackgroundColor3 = cellColor(i)
			dirty()
		end
	end
	local function flood(x, y, ch)
		local i0 = y * N + x + 1
		local from = draft[i0]
		if from == ch then
			return
		end
		local stack = { { x, y } }
		while #stack > 0 do
			local p = table.remove(stack)
			local px, py = p[1], p[2]
			if px >= 0 and px < N and py >= 0 and py < N and draft[py * N + px + 1] == from then
				setCell(px, py, ch)
				table.insert(stack, { px + 1, py })
				table.insert(stack, { px - 1, py })
				table.insert(stack, { px, py + 1 })
				table.insert(stack, { px, py - 1 })
			end
		end
	end
	local function apply(x, y)
		local ch = tool == "eraser" and "0" or hexOf(color)
		if tool == "fill" then
			flood(x, y, ch)
			if mirror then
				flood(N - 1 - x, y, ch)
			end
		else
			setCell(x, y, ch)
			if mirror then
				setCell(N - 1 - x, y, ch)
			end
		end
	end
	-- screen point -> grid cell. 0.1.122 (S2 QA, checked in Studio): InputObject.Position and AbsolutePosition share one
	-- space (both below the top bar) even in an IgnoreGuiInset ScreenGui, so NO GuiInset here: adding it painted every
	-- stroke 58 px below the cursor. (The inset matters only for camera rays: Camera:ViewportPointToRay.)
	local function cellAt(pos)
		local ok, cx, cy = pcall(function()
			local rel = Vector2.new(pos.X, pos.Y) - canvas.AbsolutePosition
			local s = canvas.AbsoluteSize
			return math.floor(rel.X / s.X * N), math.floor(rel.Y / s.Y * N)
		end)
		if ok and cx and cx >= 0 and cx < N and cy >= 0 and cy < N then
			return cx, cy
		end
		return nil
	end
	local painting, lastX, lastY = false, nil, nil
	local function strokeTo(x, y)
		-- fill the gap between two drag samples (fast mouse / finger)
		if lastX then
			local steps = math.max(math.abs(x - lastX), math.abs(y - lastY))
			for s = 1, steps - 1 do
				apply(math.floor(lastX + (x - lastX) * s / steps + 0.5), math.floor(lastY + (y - lastY) * s / steps + 0.5))
			end
		end
		apply(x, y)
		lastX, lastY = x, y
	end
	local function isPress(input)
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	canvas.InputBegan:Connect(function(input)
		if isPress(input) then
			local x, y = cellAt(input.Position)
			if x then
				painting = tool ~= "fill"
				lastX, lastY = nil, nil
				strokeTo(x, y)
			end
		end
	end)
	local conns = {}
	table.insert(conns, UserInputService.InputChanged:Connect(function(input)
		if painting and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local x, y = cellAt(input.Position)
			if x and (x ~= lastX or y ~= lastY) then
				strokeTo(x, y)
			end
		end
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		if isPress(input) then
			painting = false
		end
	end))
	pcall(function()
		area.Destroying:Connect(function()
			for _, c in ipairs(conns) do
				c:Disconnect()
			end
		end)
	end)

	-- palette: see-through + the 15 colours
	UI.Section(side, "🎨", "Colours", T.Orange).LayoutOrder = 2
	local pal = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 84), LayoutOrder = 3, Parent = side })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(36, 36), CellPadding = UDim2.fromOffset(6, 6), Parent = pal })
	local swatches = {}
	local toolButtons = {}
	local function refreshTools()
		for i, s in pairs(swatches) do
			s.stroke.Color = (i == color and tool ~= "eraser") and T.Gold or T.Edge
			s.stroke.Thickness = (i == color and tool ~= "eraser") and 4 or 2
		end
		for id, b in pairs(toolButtons) do
			local on = (id == "mirror" and mirror) or id == tool
			UI.SetButtonColor(b, on and T.Orange or T.Grey)
		end
	end
	for i = 0, #SailArt.Palette do
		local sw = New("TextButton", {
			Text = i == 0 and "X" or "", AutoButtonColor = false, FontFace = UI.Fonts.Bold, TextSize = 16, TextColor3 = T.Red,
			BackgroundColor3 = i == 0 and SAIL or SailArt.Palette[i], BorderSizePixel = 0, LayoutOrder = i, Parent = pal,
		})
		local stroke = UI.Stroke(sw, T.Edge, 2)
		swatches[i] = { btn = sw, stroke = stroke }
		pcall(UI.Tactile, sw, true)
		sw.MouseButton1Click:Connect(function()
			if i == 0 then
				tool = "eraser"
			else
				color = i
				if tool == "eraser" then
					tool = "pencil"
				end
			end
			refreshTools()
		end)
	end

	-- tools
	UI.Section(side, "✏️", "Tools", T.Orange).LayoutOrder = 4
	local tools = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 44), LayoutOrder = 5, Parent = side })
	UI.List(tools, Enum.FillDirection.Horizontal, 6)
	for n, def in ipairs({ { "pencil", "Pencil" }, { "fill", "Fill" }, { "eraser", "Eraser" }, { "mirror", "Mirror" } }) do
		local b, h = UI.Button(tools, def[2], T.Grey, UDim2.fromOffset(92, 40), function()
			if def[1] == "mirror" then
				mirror = not mirror
			else
				tool = def[1]
			end
			refreshTools()
		end)
		h.LayoutOrder = n
		toolButtons[def[1]] = b
	end

	-- templates
	UI.Section(side, "☠️", "Templates", T.Orange).LayoutOrder = 6
	local temps = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 70), LayoutOrder = 7, Parent = side })
	UI.List(temps, Enum.FillDirection.Horizontal, 8)
	local function load(art)
		for i = 1, SailArt.Len do
			draft[i] = art:sub(i, i)
			cells[i].BackgroundColor3 = cellColor(i)
		end
		dirty()
	end
	-- clear / revert / save
	local _, h1 = UI.Button(btns, "Clear", T.Red, UDim2.new(1, 0, 0, 40), function()
		load(SailArt.Blank)
	end)
	h1.LayoutOrder = 3
	local _, h2 = UI.Button(btns, "Undo all", T.Grey, UDim2.new(1, 0, 0, 40), function()
		load(saved or SailArt.Pirate)
	end)
	h2.LayoutOrder = 2
	local _, h3 = UI.Button(btns, "Save", T.Green, UDim2.new(1, 0, 0, 52), function()
		local art = table.concat(draft)
		if SailArt.IsBlank(art) then
			UI.Confirm("Save an empty flag? Your crew's ships go back to the default colours.", function()
				req("SetCrewFlag", { art = art })
			end, nil, "Save", "Cancel")
		else
			req("SetCrewFlag", { art = art })
		end
	end)
	h3.LayoutOrder = 1
	for n, t in ipairs(SailArt.Templates) do
		local b = New("TextButton", { Name = "Template_" .. t.id, Text = "", AutoButtonColor = false, BackgroundColor3 = T.PanelDeep, BorderSizePixel = 0, Size = UDim2.fromOffset(64, 64), LayoutOrder = n, Parent = temps })
		UI.Stroke(b, T.Edge, 2)
		local inner = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.84, 0.84), Parent = b })
		CF.ArtView(inner, t.art)
		pcall(UI.Tactile, b, true)
		b.MouseButton1Click:Connect(function()
			load(t.art)
		end)
	end

	UI.Text(side, "Keep it clean: rude words or other people's logos get reported and wiped by a moderator.", 13, T.TextSoft, "Semi", { Size = UDim2.new(1, -12, 0, 40), LayoutOrder = 9 })
	refreshTools()
end

-- another crew's flag, with a Report button
function CF.ViewWindow(id)
	local res = Net.Request("CrewFlag", { id = id })
	if not (res.ok and res.data) then
		UI.Toast(res.msg or "Crew not found", "bad")
		return
	end
	local d = res.data
	local win = UI.Window("CrewFlagView", d.name, UDim2.fromOffset(440, 420), T.Purple, "🏴")
	UI.List(win.body, nil, 10, Enum.HorizontalAlignment.Center)
	local s = CF.SailView(win.body, UDim2.fromOffset(260, 220), d.art)
	s.LayoutOrder = 1
	if d.art and player:GetAttribute("GuildId") ~= d.id then -- 0.1.124: no Report on your own crew's flag
		local _, h = UI.Button(win.body, "Report flag", T.Red, UDim2.fromOffset(220, 46), function()
			UI.Confirm("Report the flag of " .. d.name .. "? (rude words, someone else's logo)", function()
				req("ReportCrewFlag", { id = d.id })
			end, nil, "Report", "Cancel")
		end)
		h.LayoutOrder = 2
	else
		UI.Text(win.body, "This crew has no flag yet.", 16, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2 })
	end
end

return CF
