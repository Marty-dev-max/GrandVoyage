-- HeldMap (client, 0.1.68-remake, owner): the sea chart, held up in front of you like a real paper map.
-- Used from the BASIC skill set ("Sea Chart", Config/Classes HeldMap; M now opens the menu wheel instead).
--  * a parchment sheet folded in 4 (two creases, each panel catches the light differently), held by two hands at the
--    bottom of the screen; it comes up folded and opens out with a paper sound, folds away the same way
--  * it moves with the wind: sways, the panels flap and a ripple of light runs over it, harder while you run or sail;
--    paper flutters play as it catches the wind
--  * the Azure East laid out as it is in the world (WorldShape box): islands at their real spots, your ship, you
--    (with your heading), the running sea event; legend, wax seal, scale bar, compass, title cartouche
--  * the sea you have not been to is under cloud (UIImages.mapfog, sepia satellite-style cloud blobs): a 16 x 8 grid
--    of cells, cleared around islands you have visited and every cell you have passed through (remembered in
--    Settings.Values.mapSeen as a hex bit string, saved with your settings)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Islands = require(Shared.Config.Islands)
local SN = require(Shared.Config.StoryNames) -- 0.1.476 the sea's display name (Azure East -> East Blue)
local UIImages = require(Shared.Config.UIImages)
local WS = require(Shared.Modules.WorldShape)
local State = require(script.Parent.Parent.State)
local Audio = require(script.Parent.Audio)
local Settings = require(script.Parent.Settings)
local ChartsView = require(script.Parent.ChartsView)
local UI = require(script.Parent.Parent.UI.UIKit)
local BountyHunt = require(script.Parent.BountyHunt)

local HeldMap = {}
local player = Players.LocalPlayer

-- the chart box (world studs): the Crimson Wall to the east edge, the north edge down past the Doldrums
local X0, X1, Z0, Z1 = WS.West, WS.East, WS.North, WS.BandN
local GX, GY = 16, 8 -- fog cells
local PASP = 2 -- paper width / height
local CPOS, CSIZE = Vector2.new(0.035, 0.06), Vector2.new(0.93, 0.88) -- the chart inside the paper's border
local CASP = PASP * CSIZE.X / CSIZE.Y -- chart width / height
local INK = Color3.fromRGB(62, 42, 24)
local SEA = Color3.fromRGB(122, 156, 164)
local FONT = Font.fromEnum(Enum.Font.Antique)
local SEEN_REVEAL = 900 -- studs around you that count as seen
local ISLAND_REVEAL = 1000 -- studs past a visited island's shore that are cleared

local function mapXY(x, z)
	return (x - X0) / (X1 - X0), (z - Z0) / (Z1 - Z0)
end

local function hash(a, b)
	local h = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
	return h - math.floor(h)
end

-- every instance opts out of PixelUI (it would square the round seal and swap the chart's ink font for the pixel font)
local function new(class, props, parent)
	local o = Instance.new(class)
	o:SetAttribute("PxKeep", true)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function frame(parent, props)
	props.BorderSizePixel = 0
	if props.BackgroundTransparency == nil then
		props.BackgroundTransparency = 0
	end
	return new("Frame", props, parent)
end

local function round(o)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, o)
	return o
end

local function text(parent, str, props)
	props.Text = str
	props.BackgroundTransparency = 1
	props.FontFace = props.FontFace or FONT
	props.TextColor3 = props.TextColor3 or INK
	props.TextScaled = true
	return new("TextLabel", props, parent)
end

-- a square of `s` (chart-width scale) centered on chart point (u, v)
local function square(u, v, s)
	return { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(u, v), Size = UDim2.fromScale(s, s * CASP) }
end

-- ===== seen cells (Settings.Values.mapSeen: GX*GY bits as hex) =====
-- shortcut: the bits live in client settings (a cheat only uncovers clouds on your own map); move them to the
-- profile if the map ever gates anything
local function decodeSeen(s, into)
	for i = 0, GX * GY - 1 do
		local nib = tonumber(string.sub(s, i // 4 + 1, i // 4 + 1), 16) or 0
		if bit32.btest(nib, bit32.lshift(1, i % 4)) then
			into[i] = true
		end
	end
	return into
end

local function encodeSeen(t)
	local parts = {}
	for n = 0, GX * GY / 4 - 1 do
		local nib = 0
		for b = 0, 3 do
			if t[n * 4 + b] then
				nib += bit32.lshift(1, b)
			end
		end
		parts[n + 1] = string.format("%x", nib)
	end
	return table.concat(parts)
end
do -- self-check of the round trip
	local back = decodeSeen(encodeSeen({ [0] = true, [5] = true, [GX * GY - 1] = true }), {})
	assert(back[0] and back[5] and back[GX * GY - 1] and not back[1], "HeldMap mapSeen round trip")
end

local seen = {}
local seenLoaded, saveQueued = nil, false
local function loadSeen()
	local s = Settings.Values.mapSeen or ""
	if s ~= seenLoaded then
		seenLoaded = s
		decodeSeen(s, seen) -- merges: cells seen before the profile arrived stay seen
	end
end

local function saveSeen()
	seenLoaded = encodeSeen(seen)
	Settings.Set("mapSeen", seenLoaded)
end

local function cellCenter(cx, cy)
	return X0 + (cx + 0.5) / GX * (X1 - X0), Z0 + (cy + 0.5) / GY * (Z1 - Z0)
end

-- mark the cells around a world point; true when one is new
local function markSeen(pos)
	loadSeen()
	local fresh = false
	for cy = 0, GY - 1 do
		for cx = 0, GX - 1 do
			local i = cy * GX + cx
			if not seen[i] then
				local x, z = cellCenter(cx, cy)
				if (Vector2.new(x, z) - Vector2.new(pos.X, pos.Z)).Magnitude <= SEEN_REVEAL then
					seen[i] = true
					fresh = true
				end
			end
		end
	end
	if fresh and not saveQueued then
		saveQueued = true
		task.delay(5, function()
			saveQueued = false
			saveSeen()
		end)
	end
	return fresh
end

local function cellClear(cx, cy)
	if seen[cy * GX + cx] then
		return true
	end
	local x, z = cellCenter(cx, cy)
	local p = State.profile
	for _, isl in ipairs(Islands.List) do
		if p and p.unlocked and p.unlocked[isl.id] and (Vector2.new(x, z) - Vector2.new(isl.x, isl.z or 0)).Magnitude <= (isl.radius or 200) + ISLAND_REVEAL then
			return true
		end
	end
	return false
end

-- ===== the sheet =====
local gui, arm, paper, content, fogLayer, markLayer, panels, sheen, hands
local fogCells = {}
local youMark, youArrow, shipMark, eventPin, huntMark
local open, busy = false, false

local function skinColor()
	local c = player.Character
	if c then
		for _, n in ipairs({ "VoxelHead", "LeftHand", "Head", "RightHand" }) do
			local part = c:FindFirstChild(n, true)
			if part and part:IsA("BasePart") and part.Transparency < 1 then
				return part.Color
			end
		end
	end
	return Color3.fromRGB(224, 172, 128)
end

local function buildSheet()
	gui = new("ScreenGui", { Name = "HeldMap", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = -1, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))
	-- the arm: what rises and sways; the paper inside it unfolds from a quarter to the full sheet
	arm = frame(gui, { Name = "Arm", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1.8), Size = UDim2.fromScale(0.82, 0.82) })
	new("UIAspectRatioConstraint", { AspectRatio = PASP }, arm)
	paper = frame(arm, { Name = "Paper", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(232, 212, 168), ClipsDescendants = true })
	new("UIStroke", { Color = Color3.fromRGB(120, 88, 50), Thickness = 3 }, paper)
	new("ImageLabel", { BackgroundTransparency = 1, Image = UIImages.mapparch or "", ImageColor3 = Color3.fromRGB(240, 222, 182), ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(384, 384), Size = UDim2.fromScale(1, 1), ZIndex = 1 }, paper)
	-- the sheet's edges are browned and worn
	for i, e in ipairs({ { Vector2.new(0, 0), Vector2.new(1, 0.06), 90 }, { Vector2.new(0, 0.94), Vector2.new(1, 0.06), -90 }, { Vector2.new(0, 0), Vector2.new(0.035, 1), 0 }, { Vector2.new(0.965, 0), Vector2.new(0.035, 1), 180 } }) do
		local f = frame(paper, { Name = "Edge" .. i, Position = UDim2.fromScale(e[1].X, e[1].Y), Size = UDim2.fromScale(e[2].X, e[2].Y), BackgroundColor3 = Color3.fromRGB(150, 104, 56), BackgroundTransparency = 0.45, ZIndex = 2 })
		new("UIGradient", { Rotation = e[3], Transparency = NumberSequence.new(0, 1) }, f)
	end
	content = frame(paper, { Name = "Chart", Position = UDim2.fromScale(CPOS.X, CPOS.Y), Size = UDim2.fromScale(CSIZE.X, CSIZE.Y), BackgroundColor3 = SEA, BackgroundTransparency = 0.45, ClipsDescendants = true, ZIndex = 3 })
	new("UIStroke", { Color = INK, Thickness = 2, Transparency = 0.2 }, content)
	-- the creases: a vertical and a horizontal fold; each of the 4 panels is shaded toward its folds
	panels = {}
	local quads = { { 0, 0, 45 }, { 0.5, 0, 135 }, { 0, 0.5, -45 }, { 0.5, 0.5, -135 } }
	for i, q in ipairs(quads) do
		local f = frame(paper, { Name = "Panel" .. i, Position = UDim2.fromScale(q[1], q[2]), Size = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(40, 24, 8), BackgroundTransparency = 0.8, ZIndex = 20 })
		new("UIGradient", { Rotation = q[3], Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.75, 0.75), NumberSequenceKeypoint.new(1, 0.35) }) }, f)
		panels[i] = f
	end
	frame(paper, { Name = "CreaseV", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0, 2, 1, 0), BackgroundColor3 = Color3.fromRGB(70, 44, 20), BackgroundTransparency = 0.45, ZIndex = 21 })
	frame(paper, { Name = "CreaseVLit", Position = UDim2.new(0.5, 1, 0, 0), Size = UDim2.new(0, 2, 1, 0), BackgroundColor3 = Color3.fromRGB(255, 244, 220), BackgroundTransparency = 0.55, ZIndex = 21 })
	frame(paper, { Name = "CreaseH", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = Color3.fromRGB(70, 44, 20), BackgroundTransparency = 0.45, ZIndex = 21 })
	frame(paper, { Name = "CreaseHLit", Position = UDim2.new(0, 0, 0.5, 1), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = Color3.fromRGB(255, 244, 220), BackgroundTransparency = 0.6, ZIndex = 21 })
	-- worn spots where the folds meet the edge
	for i, p in ipairs({ Vector2.new(0.5, 0), Vector2.new(0.5, 1), Vector2.new(0, 0.5), Vector2.new(1, 0.5), Vector2.new(0.5, 0.5) }) do
		local f = frame(paper, { Name = "Wear" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(p.X, p.Y), Size = UDim2.fromScale(0.03, 0.03 * PASP), BackgroundColor3 = Color3.fromRGB(150, 110, 64), BackgroundTransparency = 0.55, ZIndex = 21 })
		round(f)
	end
	-- a band of light that runs over the sheet as the wind ripples it
	sheen = frame(paper, { Name = "Sheen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 250, 235), BackgroundTransparency = 0.55, ZIndex = 22 })
	new("UIGradient", { Rotation = 75, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 1), NumberSequenceKeypoint.new(0.5, 0.55), NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1) }) }, sheen)

	-- title cartouche (top middle)
	local title = frame(paper, { Name = "Title", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.075), Size = UDim2.fromScale(0.24, 0.085), BackgroundColor3 = Color3.fromRGB(238, 222, 186), BackgroundTransparency = 0.1, ZIndex = 30 })
	new("UIStroke", { Color = INK, Thickness = 2 }, title)
	text(title, string.upper(SN.Text(Islands.SeaName)), { Size = UDim2.fromScale(0.9, 0.8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 31 })

	-- legend (top left)
	local legend = frame(paper, { Name = "Legend", Position = UDim2.fromScale(0.05, 0.085), Size = UDim2.fromScale(0.16, 0.3), BackgroundColor3 = Color3.fromRGB(238, 222, 186), BackgroundTransparency = 0.08, ZIndex = 30 })
	new("UIStroke", { Color = INK, Thickness = 2 }, legend)
	text(legend, "LEGEND", { Position = UDim2.fromScale(0.08, 0.03), Size = UDim2.fromScale(0.84, 0.15), ZIndex = 31 })
	frame(legend, { Position = UDim2.fromScale(0.08, 0.19), Size = UDim2.new(0.84, 0, 0, 1), BackgroundColor3 = INK, ZIndex = 31 })
	local rows = {
		{ "Island", function(f)
			frame(f, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.55), BackgroundColor3 = Color3.fromRGB(150, 170, 96), ZIndex = 32 })
		end },
		{ "Unexplored", function(f)
			new("ImageLabel", { BackgroundTransparency = 1, Image = UIImages.mapfog or "", ImageRectSize = Vector2.new(256, 256), Size = UDim2.fromScale(1, 1), ZIndex = 32 }, f)
		end },
		{ "You", function(f)
			round(frame(f, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.6, 0.6), BackgroundColor3 = Color3.fromRGB(200, 40, 30), ZIndex = 32 }))
		end },
		{ "Your ship", function(f)
			new("ImageLabel", { BackgroundTransparency = 1, Image = UI.IconId("ship") or "", ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromScale(1, 1), ZIndex = 32 }, f)
		end },
		{ "Charted", function(f)
			text(f, "?", { Size = UDim2.fromScale(1, 1), TextColor3 = Color3.fromRGB(170, 30, 24), ZIndex = 32 })
		end },
	}
	for i, r in ipairs(rows) do
		local y = 0.22 + (i - 1) * 0.152
		local sw = frame(legend, { BackgroundTransparency = 1, Position = UDim2.fromScale(0.08, y), Size = UDim2.fromScale(0.2, 0.13), ZIndex = 32 })
		r[2](sw)
		text(legend, r[1], { Position = UDim2.fromScale(0.34, y + 0.01), Size = UDim2.fromScale(0.6, 0.11), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 32 })
	end

	-- wax seal (top right): a red blob with a darker rim and the anchor pressed in
	local seal = round(frame(paper, { Name = "Seal", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.925, 0.15), Size = UDim2.fromScale(0.07, 0.07 * PASP), BackgroundColor3 = Color3.fromRGB(168, 26, 30), Rotation = -12, ZIndex = 30 }))
	new("UIStroke", { Color = Color3.fromRGB(110, 14, 18), Thickness = 3 }, seal)
	new("UIGradient", { Rotation = 35, Color = ColorSequence.new(Color3.fromRGB(255, 150, 140), Color3.fromRGB(150, 110, 110)) }, seal)
	round(frame(seal, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.68, 0.68), BackgroundColor3 = Color3.fromRGB(140, 18, 24), ZIndex = 31 }))
	new("ImageLabel", { BackgroundTransparency = 1, Image = UI.IconId("anchor") or "", ImageColor3 = Color3.fromRGB(90, 10, 14), ImageTransparency = 0.15, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.5), ZIndex = 32 }, seal)

	-- scale bar (bottom left): 4 alternating blocks = 4000 studs
	local SPAN = 4000
	local barW = SPAN / (X1 - X0) * CSIZE.X
	local bar = frame(paper, { Name = "Scale", BackgroundTransparency = 1, Position = UDim2.fromScale(0.14, 0.86), Size = UDim2.fromScale(barW, 0.07), ZIndex = 30 })
	for k = 0, 3 do
		local b = frame(bar, { Position = UDim2.fromScale(k / 4, 0.55), Size = UDim2.fromScale(0.25, 0.22), BackgroundColor3 = k % 2 == 0 and INK or Color3.fromRGB(240, 226, 192), ZIndex = 31 })
		new("UIStroke", { Color = INK, Thickness = 1 }, b)
	end
	text(bar, "0", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(0.2, 0.45), ZIndex = 31 })
	text(bar, "2000", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.3, 0.45), ZIndex = 31 })
	text(bar, "4000 studs", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.6, 0.45), ZIndex = 31 })

	-- compass rose (bottom right)
	local rose = frame(paper, { Name = "Compass", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.915, 0.8), Size = UDim2.fromScale(0.08, 0.08 * PASP), ZIndex = 30 })
	for _, a in ipairs({ 0, 90, 45, 135 }) do
		local long = a % 90 == 0
		frame(rose, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(long and 1 or 0.6, 0, 0, long and 3 or 2), Rotation = a, BackgroundColor3 = INK, BackgroundTransparency = long and 0 or 0.35, ZIndex = 31 })
	end
	frame(rose, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 7, 0.5, 0), BackgroundColor3 = Color3.fromRGB(170, 30, 24), ZIndex = 32 })
	round(frame(rose, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.16, 0.16), BackgroundColor3 = Color3.fromRGB(240, 226, 192), ZIndex = 33 }))
	text(rose, "N", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, -0.02), Size = UDim2.fromScale(0.4, 0.3), ZIndex = 33 })

	-- the two hands holding the bottom corners (thumbs over the sheet), in your skin colour
	hands = {}
	for i, x in ipairs({ 0.07, 0.93 }) do
		local palm = frame(arm, { Name = "Hand" .. i, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(x, 0.9), Size = UDim2.fromScale(0.075, 0.24), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 40 })
		new("UIStroke", { Color = Color3.fromRGB(60, 36, 20), Thickness = 2, Transparency = 0.4 }, palm)
		local thumb = frame(palm, { Name = "Thumb", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(i == 1 and 0.62 or 0.38, 0.12), Size = UDim2.fromScale(0.42, 0.38), BackgroundColor3 = Color3.new(1, 1, 1), Rotation = i == 1 and 18 or -18, ZIndex = 41 })
		new("UIStroke", { Color = Color3.fromRGB(60, 36, 20), Thickness = 2, Transparency = 0.4 }, thumb)
		hands[i] = { palm, thumb }
	end
end

-- (re)draw what is on the chart: sea furniture, islands, fog, markers
local function drawChart()
	content:ClearAllChildren()
	new("UIStroke", { Color = INK, Thickness = 2, Transparency = 0.2 }, content)
	loadSeen()
	local p = State.profile
	-- faint grid every 2000 studs
	for x = math.ceil(X0 / 2000) * 2000, X1, 2000 do
		local u = mapXY(x, 0)
		frame(content, { Position = UDim2.fromScale(u, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = INK, BackgroundTransparency = 0.82, ZIndex = 2 })
	end
	for z = math.ceil(Z0 / 2000) * 2000, Z1, 2000 do
		local _, v = mapXY(0, z)
		frame(content, { Position = UDim2.fromScale(0, v), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = INK, BackgroundTransparency = 0.82, ZIndex = 2 })
	end
	-- wave marks scattered on the sea
	for i = 1, 60 do
		text(content, "~", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(hash(i, 1), hash(i, 2) * 0.88), Size = UDim2.fromScale(0.018, 0.035), TextColor3 = Color3.fromRGB(70, 96, 104), TextTransparency = 0.35, ZIndex = 2 })
	end
	-- the Crimson Wall down the west edge and the Doldrums along the bottom
	local wall = frame(content, { Name = "Wall", Size = UDim2.fromScale(0.022, 1), BackgroundColor3 = Color3.fromRGB(150, 58, 40), BackgroundTransparency = 0.1, ZIndex = 3 })
	for k = 0, 23 do
		frame(wall, { Position = UDim2.fromScale(0, k / 24), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Color3.fromRGB(80, 26, 18), ZIndex = 3 })
	end
	text(content, string.upper(Islands.RedLine.name), { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.037, 0.4), Size = UDim2.fromScale(0.36, 0.022), Rotation = -90, TextColor3 = Color3.fromRGB(120, 30, 20), ZIndex = 4 })
	local _, belt = mapXY(0, WS.BeltN)
	local dol = frame(content, { Name = "Doldrums", Position = UDim2.fromScale(0.022, belt), Size = UDim2.fromScale(0.978, 1 - belt), BackgroundColor3 = Color3.fromRGB(70, 92, 100), BackgroundTransparency = 0.45, ZIndex = 3 })
	for k = 1, 30 do
		frame(dol, { Position = UDim2.fromScale(hash(k, 8), 0.2 + hash(k, 9) * 0.6), Size = UDim2.fromScale(0.02, 0.04), BackgroundColor3 = INK, BackgroundTransparency = 0.7, ZIndex = 3 })
	end
	text(dol, "THE " .. string.upper(Islands.CalmName) .. "  -  no wind", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.4, 0.55), TextColor3 = Color3.fromRGB(40, 56, 64), ZIndex = 4 })

	-- islands at their real spots, sized by their shore
	for _, isl in ipairs(Islands.List) do
		local u, v = mapXY(isl.x, isl.z or 0)
		local s = math.max(0.045, (isl.radius or 200) * 2.6 / (X1 - X0))
		local img = new("ImageLabel", square(u, v, s), content)
		img.BackgroundTransparency = 1
		img.Image = UI.IconId("isl_" .. isl.id) or ""
		img.ScaleType = Enum.ScaleType.Fit
		img.ZIndex = 4
		img.ImageColor3 = (p and p.unlocked and p.unlocked[isl.id]) and Color3.fromRGB(255, 246, 226) or Color3.fromRGB(200, 190, 170)
		text(content, ChartsView.Name(isl), { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(u, v + s * CASP * 0.42), Size = UDim2.fromScale(0.2, 0.035), TextStrokeColor3 = Color3.fromRGB(240, 228, 200), TextStrokeTransparency = 0.4, ZIndex = 5 })
	end

	-- fog: one cloud blob per hidden cell, a bit bigger than the cell so they overlap into soft scalloped edges
	fogLayer = frame(content, { Name = "Fog", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 10 })
	fogCells = {}
	for cy = 0, GY - 1 do
		for cx = 0, GX - 1 do
			if not cellClear(cx, cy) then
				local k = math.floor(hash(cx + 3, cy + 7) * 4)
				local u = (cx + 0.5 + (hash(cx, cy) - 0.5) * 0.3) / GX
				local v = (cy + 0.5 + (hash(cy, cx) - 0.5) * 0.3) / GY
				local img = new("ImageLabel", square(u, v, 1.9 / GX), fogLayer)
				img.BackgroundTransparency = 1
				img.Image = UIImages.mapfog or ""
				img.ImageRectSize = Vector2.new(256, 256)
				img.ImageRectOffset = Vector2.new((k % 2) * 256, (k // 2) * 256)
				img.Rotation = hash(cx + 11, cy + 5) * 360
				img.ZIndex = 10
				fogCells[cy * GX + cx] = img
			end
		end
	end
	-- charted islands still under cloud: a red "?" where your compass says it lies
	for _, isl in ipairs(Islands.List) do
		local u, v = mapXY(isl.x, isl.z or 0)
		local cx, cy = math.clamp(math.floor(u * GX), 0, GX - 1), math.clamp(math.floor(v * GY), 0, GY - 1)
		if fogCells[cy * GX + cx] and ChartsView.Known(isl.id) then
			text(content, "?", square(u, v, 0.03)).TextColor3 = Color3.fromRGB(170, 30, 24)
		end
	end

	markLayer = frame(content, { Name = "Marks", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20 })
	shipMark = new("ImageLabel", square(0, 0, 0.04), markLayer)
	shipMark.BackgroundTransparency = 1
	shipMark.Image = UI.IconId("ship") or ""
	shipMark.ScaleType = Enum.ScaleType.Fit
	shipMark.Visible = false
	shipMark.ZIndex = 21
	-- you: a red dot with a heading needle (the pivot frame turns, the needle points right of its middle)
	youMark = round(frame(markLayer, square(0, 0, 0.016)))
	youMark.BackgroundColor3 = Color3.fromRGB(200, 40, 30)
	youMark.ZIndex = 23
	new("UIStroke", { Color = Color3.fromRGB(255, 240, 220), Thickness = 2 }, youMark)
	youArrow = frame(markLayer, square(0, 0, 0.05))
	youArrow.BackgroundTransparency = 1
	youArrow.ZIndex = 22
	frame(youArrow, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.5, 0, 0, 3), BackgroundColor3 = Color3.fromRGB(200, 40, 30), ZIndex = 22 })
	-- 0.1.434 (owner): the player you hunt (Bounty Board poster) = a red pixel skull + their name, like a quest pin
	local hp = square(0, 0, 0.034)
	hp.Name, hp.Visible, hp.ZIndex = "HuntSkull", false, 25
	huntMark = UI.PixelGlyph(markLayer, "skull", BountyHunt.RED, hp)
	text(huntMark, "", { Name = "Who", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 1.05), Size = UDim2.fromScale(7, 0.75), TextColor3 = Color3.fromRGB(170, 30, 24), ZIndex = 25 })
	eventPin = nil
end

local function updateMarks()
	if not markLayer then
		return
	end
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if r then
		if markSeen(r.Position) then
			for i, img in pairs(fogCells) do
				if seen[i] then -- passed through while holding the map: the cloud thins away
					fogCells[i] = nil
					TweenService:Create(img, TweenInfo.new(1.2), { ImageTransparency = 1 }):Play()
				end
			end
		end
		local u, v = mapXY(r.Position.X, r.Position.Z)
		youMark.Position = UDim2.fromScale(u, v)
		youArrow.Position = youMark.Position
		local look = r.CFrame.LookVector
		youArrow.Rotation = math.deg(math.atan2(look.Z, look.X))
	end
	local ships = workspace:FindFirstChild("Ships")
	local ship = ships and ships:FindFirstChild("Ship_" .. player.UserId)
	shipMark.Visible = ship ~= nil
	if ship then
		local pos = ship:GetPivot().Position
		local u, v = mapXY(pos.X, pos.Z)
		shipMark.Position = UDim2.fromScale(u, v)
	end
	local huntPos, huntName = BountyHunt.Target()
	huntMark.Visible = huntPos ~= nil
	if huntPos then
		local u, v = mapXY(huntPos.X, huntPos.Z)
		huntMark.Position = UDim2.fromScale(math.clamp(u, 0, 1), math.clamp(v, 0, 1))
		huntMark.Who.Text = string.upper(huntName or "")
	end
	-- the running sea event (Controllers/SeaEvents)
	local ok, ev = pcall(function()
		return require(script.Parent.SeaEvents).Current()
	end)
	ev = ok and ev or nil
	if eventPin and (not ev or eventPin:GetAttribute("Key") ~= (ev.kind .. ev.x .. ev.z)) then
		eventPin:Destroy()
		eventPin = nil
	end
	if ev and not eventPin then
		local u, v = mapXY(ev.x, ev.z)
		eventPin = text(markLayer, "!", square(u, v, 0.03))
		eventPin.TextColor3 = Color3.fromRGB(170, 30, 24)
		eventPin.ZIndex = 24
		eventPin:SetAttribute("Key", ev.kind .. ev.x .. ev.z)
		text(eventPin, string.upper(ev.name or ev.kind), { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(6, 0.7), TextColor3 = Color3.fromRGB(170, 30, 24), ZIndex = 24 })
	end
end

-- ===== wind on the paper =====
local windConn
local flutterAt = 0
local function windStrength()
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if not r then
		return 0.1
	end
	local speed = Vector3.new(r.AssemblyLinearVelocity.X, 0, r.AssemblyLinearVelocity.Z).Magnitude
	local w = math.clamp(speed / 45, 0, 1) * 0.8
	-- out at sea there is always a breeze
	local nearLand = false
	for _, isl in ipairs(Islands.List) do
		if (Vector2.new(r.Position.X, r.Position.Z) - Vector2.new(isl.x, isl.z or 0)).Magnitude < (isl.radius or 200) + 60 then
			nearLand = true
			break
		end
	end
	return math.clamp(w + (nearLand and 0.12 or 0.35), 0, 1)
end

local function startWind()
	local t0 = os.clock()
	local w = 0.2
	local nextMarks = 0
	windConn = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - t0
		w += (windStrength() - w) * math.min(1, dt * 2)
		if not busy then
			-- sway + a walking bob; harder gusts in the wind
			local gust = 0.5 + 0.5 * math.sin(t * 1.3) * math.sin(t * 0.37)
			arm.Rotation = math.sin(t * 0.9) * 1.1 + w * gust * math.sin(t * 7.3) * 1.8
			arm.Position = UDim2.new(0.5, 0, 0.99 + w * 0.006 * math.sin(t * 9), 0)
			-- the panels flap: each catches the light at its own rhythm, the free top-right corner the most
			for i, f in ipairs(panels) do
				local amp = (i == 2 and 1.6 or 1) * (0.15 + w)
				f.BackgroundTransparency = math.clamp(0.8 - 0.12 * amp * (0.5 + 0.5 * math.sin(t * (2.2 + i * 0.9) * (1 + w * 2.5) + i * 1.7)), 0.5, 0.92)
			end
			paper.Size = UDim2.fromScale(1, 1 - w * 0.012 * (0.5 + 0.5 * math.sin(t * 6.1)))
			-- a ripple of light runs across the sheet
			local g = sheen:FindFirstChildOfClass("UIGradient")
			g.Offset = Vector2.new(((t * (0.25 + w * 1.4)) % 2.4) - 1.2, 0)
			sheen.BackgroundTransparency = 0.75 - 0.2 * w
			-- the paper catches the wind: a flutter now and then, more often the stronger it blows
			if w > 0.25 and os.clock() > flutterAt then
				flutterAt = os.clock() + (1.2 + math.random() * 2.5) / (0.4 + w)
				Audio.Play(math.random() < 0.5 and "MapFlutter" or "MapFlutter2", { volume = 0.35 + 0.65 * w })
			end
		end
		if os.clock() > nextMarks then
			nextMarks = os.clock() + 0.25
			updateMarks()
		end
	end)
end

-- ===== open / close =====
local token = 0
function HeldMap.Toggle()
	if busy then
		return true
	end
	if open then
		HeldMap.Close()
	else
		HeldMap.Open()
	end
	return true
end

function HeldMap.IsOpen()
	return open
end

function HeldMap.Open()
	if open then
		return
	end
	if not gui then
		buildSheet()
	end
	open, busy = true, true
	token += 1
	local my = token
	if not Settings.Values.mapTried then
		Settings.Set("mapTried", true) -- 0.1.394: QuestGuide's "OPEN YOUR MAP" frame is done
	end
	drawChart()
	local skin = skinColor()
	for _, h in ipairs(hands) do
		h[1].BackgroundColor3 = skin
		h[2].BackgroundColor3 = skin:Lerp(Color3.new(1, 1, 1), 0.08)
	end
	-- comes up folded in four, then opens out: first the width, then the height
	arm.Position = UDim2.fromScale(0.5, 1.8)
	arm.Rotation = -8
	paper.Size = UDim2.fromScale(0.5, 0.5)
	gui.Enabled = true
	Audio.Play("MapOpen")
	TweenService:Create(arm, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromScale(0.5, 0.99), Rotation = 0 }):Play()
	task.delay(0.28, function()
		if token ~= my then
			return
		end
		Audio.Play("MapUnfold")
		TweenService:Create(paper, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1, 0.5) }):Play()
		task.wait(0.2)
		if token ~= my then
			return
		end
		TweenService:Create(paper, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1, 1) }):Play()
		task.wait(0.22)
		if token == my then
			busy = false
		end
	end)
	if not windConn then
		startWind()
	end
end

function HeldMap.Close()
	if not open then
		return
	end
	open, busy = false, true
	token += 1
	local my = token
	Audio.Play("MapClose")
	TweenService:Create(paper, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(1, 0.5) }):Play()
	task.delay(0.14, function()
		TweenService:Create(paper, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(0.5, 0.5) }):Play()
		task.wait(0.12)
		TweenService:Create(arm, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(0.5, 1.8), Rotation = 6 }):Play()
		task.wait(0.26)
		if token == my then
			busy = false
			gui.Enabled = false
			if windConn then
				windConn:Disconnect()
				windConn = nil
			end
		end
	end)
end

function HeldMap.Start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.Escape and open then
			HeldMap.Close()
		end
	end)
	player.CharacterAdded:Connect(function()
		if open then
			HeldMap.Close()
		end
	end)
	-- the sea you sail through is remembered even with the map put away
	task.spawn(function()
		while true do
			task.wait(2)
			local c = player.Character
			local r = c and c:FindFirstChild("HumanoidRootPart")
			if r and State.profile then
				markSeen(r.Position)
			end
		end
	end)
end

return HeldMap
