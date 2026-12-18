-- UIKit: anime-RPG style UI toolkit (dark glass panels, chunky outlined display font, rarity gradients,
-- bouncy hover/press motion with sounds). Every panel in the game is built from these helpers.
-- Fonts: Fredoka One for display text, Builder Sans Heavy for body text.
-- If you design the UI in Figma, map your tokens onto UI.Theme and UI.Fonts here.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rarity = require(ReplicatedStorage.Shared.Modules.Rarity)
local Audio = require(script.Parent.Parent.Controllers.Audio)

local UI = {}
-- GUI v2 phase D (0.1.310): tilted 3D windows (UI/Tilt)
local Tilt = require(script.Parent.Tilt)
local BarGloss = require(script.Parent.BarGloss)
UI.Tilt = Tilt
UI.Rarity = Rarity

-- v0.25.28 (owner reference "Pixel UI & Icons"): 16-bit fantasy RPG frames: deep indigo panels, a dark outer edge,
-- a light lavender bevel line inside it, gold trim and rivets, glowing icon tiles, hue-shifted gradient bars
-- 0.1.141 (owner: "make the whole UI clean and easy to read"): navy + gold design tokens. Rules every window follows:
--   * surfaces: window Panel -> Card (a shade darker) -> Inset (darkest: grid cells, slots, wells). No black outline
--     between them: a THIN LIGHT Line (1 px) at most; bold strokes only for focus / selection (Focus gold).
--   * text: Title (pixel, big) > Heading (pixel) > Body (readable font, TextBody grey) > Meta (small, TextMeta);
--     numbers in the pixel font, bright Positive green / Info blue; requirements TextReq yellow (Red when unmet).
--   * buttons: ONE "primary" per group, the rest "secondary" (slate) or "danger" (dark, red text, red on hover).
--   * grids: icon + badges only (equipped E, count, refine, rarity edge); names live in the tooltip / details pane.
-- GUI v2 (0.1.305, owner; docs/Plan-UI-v2.md): the navy + gold look is replaced by a Cube-World-style pixel UI:
--   * every window / panel = UI.CubeFrame: black outer edge 2 px, a thin white line just inside it, a near-black fill
--     at ~90 % opacity, corners 4 px. Bright colour only on status bars, skill icons and rarity.
--   * text white, values cyan (T.Value); selection / hover = white L-shaped corner brackets (UI.Brackets), not a gold rim.
--   * buttons: dark with white text; "primary" = the one light button of a group (near-white fill, black text).
--   * spacing: UI.Gap (6 px) between slots and to the window edge.
UI.Theme = {
	Panel = Color3.fromRGB(20, 20, 25),
	PanelTop = Color3.fromRGB(30, 30, 37),
	PanelDeep = Color3.fromRGB(12, 12, 16),
	Edge = Color3.fromRGB(0, 0, 0),
	Bevel = Color3.fromRGB(232, 232, 238), -- the white line inside the black edge
	Inset = Color3.fromRGB(11, 11, 14), -- slots, grid cells, wells
	InsetHover = Color3.fromRGB(36, 36, 44),
	Card = Color3.fromRGB(28, 28, 34), -- a card on a window: a shade lighter than the panel
	Line = Color3.fromRGB(200, 200, 212), -- thin light borders / dividers (use with ~0.5 transparency)
	Focus = Color3.fromRGB(255, 255, 255), -- selection / focus (corner brackets)
	TextBody = Color3.fromRGB(222, 224, 232), -- descriptions
	TextMeta = Color3.fromRGB(150, 152, 168), -- small print: value, hints, counts
	TextReq = Color3.fromRGB(255, 226, 140), -- requirements (Red when not met)
	Positive = Color3.fromRGB(118, 236, 148), -- stat numbers, bonuses
	Info = Color3.fromRGB(110, 224, 255),
	Value = Color3.fromRGB(110, 224, 255), -- GUI v2: values next to white labels (image 5: RACE  UNDEAD)
	Secondary = Color3.fromRGB(38, 38, 46), -- secondary button fill
	Trim = Color3.fromRGB(232, 232, 238), -- plaque trim / headings (was gold)
	Accent = Color3.fromRGB(156, 84, 255),
	AccentHot = Color3.fromRGB(230, 90, 255),
	Text = Color3.fromRGB(255, 255, 255),
	TextSoft = Color3.fromRGB(214, 212, 236), -- v0.25.6: brighter (owner: hard to read)
	Ocean = Color3.fromRGB(56, 168, 255),
	OceanDark = Color3.fromRGB(36, 104, 196),
	Orange = Color3.fromRGB(255, 142, 50),
	Gold = Color3.fromRGB(255, 202, 46),
	Red = Color3.fromRGB(255, 60, 84),
	Green = Color3.fromRGB(64, 222, 110),
	Blue = Color3.fromRGB(80, 140, 255),
	Purple = Color3.fromRGB(156, 84, 255),
	Pink = Color3.fromRGB(255, 92, 170),
	Grey = Color3.fromRGB(96, 96, 124),
	Marine = Color3.fromRGB(70, 140, 255),
	Pirate = Color3.fromRGB(240, 64, 74),
	Shadow = Color3.fromRGB(0, 0, 0),
}
local T = UI.Theme

-- v0.24.0 (owner): the whole game uses the pixel font Press Start 2P (Enum.Font.Arcade); UI/PixelUI scales fixed
-- text sizes for it and squares every corner
-- v0.25.28 (owner: the pixel font does not suit every text): pixel font for titles, labels, buttons and numbers;
-- descriptions, dialog and long text ("Semi") use Builder Sans (Roblox's UI font) at its real size: easy to read
local PIXEL_FONT = Font.fromEnum(Enum.Font.Arcade)
local BODY_FONT = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
UI.Fonts = {
	Display = PIXEL_FONT,
	Bold = PIXEL_FONT,
	Semi = BODY_FONT,
	Body = BODY_FONT,
	Number = PIXEL_FONT,
}
UI.BodyFamily = BODY_FONT.Family
local F = UI.Fonts

UI.IsMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "GrandVoyageUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")
UI.Root = gui

local rootScale = Instance.new("UIScale")
rootScale.Parent = gui
Tilt.Init(UI)
-- GUI v2 phase D: the overlay ScreenGui (tooltips, and flat windows opened while a tilted one hides the HUD gui)
local overGui = Instance.new("ScreenGui")
overGui.Name = "GrandVoyageOverlay"
overGui.ResetOnSpawn = false
overGui.IgnoreGuiInset = true
overGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
overGui.DisplayOrder = 60
overGui.Parent = gui.Parent
local overScale = Instance.new("UIScale")
overScale.Parent = overGui
rootScale:GetPropertyChangedSignal("Scale"):Connect(function()
	overScale.Scale = rootScale.Scale
end)
UI.Overlay = overGui
-- a ScreenGui always draws over SurfaceGuis: while a tilted window is open the HUD gui hides (UI/Tilt calls this)
-- (0.1.322: per reason, "tilt" = a tilted window is open, "wheel" = the menu wheel on a phone; any one hides it)
local hudHiddenBy = {}
function UI.SetHudHidden(on, why)
	hudHiddenBy[why or "tilt"] = on and true or nil
	gui.Enabled = next(hudHiddenBy) == nil
end
-- the offline harness has no layout sizes (and no camera to tilt against)
local function headless()
	local ok, vp = pcall(function()
		return gui.AbsoluteSize
	end)
	return not ok or not vp or vp.X < 10
end
UI.UserScale = 1
local function rescale()
	local cam = workspace.CurrentCamera
	local h = cam and cam.ViewportSize.Y or 720
	rootScale.Scale = math.clamp(h / 860, 0.55, 1.25) * UI.UserScale
end
UI.Rescale = rescale
function UI.GetScale()
	return rootScale.Scale
end

-- 0.1.472 (owner: "the open menu hint goes in the same spot, bottom middle, like the first tutorial hints"): every
-- tutorial / guide hint sits in ONE spot, bottom centre above the hotbar (where the training card was first).
-- A hint registers with an order (lower = nearer the hotbar); UI.HintBottomPx(frame) says how far its bottom edge goes
-- above the screen bottom (pixels): the visible hints with a lower order stack under it, so two never overlap.
-- In UI.Root (scaled) set Position = UDim2.new(0.5, 0, 1, -px / UI.GetScale()); in an unscaled ScreenGui use -px.
UI.HINT_BOTTOM = 178 -- UI.Root units from the screen bottom to the lowest hint (clears the hotbar + the HP / SP bars)
UI.HINT_GAP = 8
local hintFrames = {}
function UI.RegisterHint(frame, order)
	table.insert(hintFrames, { f = frame, order = order or 50 })
	table.sort(hintFrames, function(a, b)
		return a.order < b.order
	end)
end
local function hintShown(f)
	if not (f.Parent and f.Visible) then
		return false
	end
	local sg = f:FindFirstAncestorWhichIsA("LayerCollector")
	return not sg or sg.Enabled
end
local function hintHeight(f, s)
	local ok, abs = pcall(function()
		return f.AbsoluteSize
	end)
	if ok and abs and abs.Y > 0 then
		return abs.Y
	end
	-- (the offline harness has no layout: offset height x the root scale x its own UIScale)
	local sc = f:FindFirstChildOfClass("UIScale")
	local inRoot = f:IsDescendantOf(gui) or f:IsDescendantOf(overGui)
	return f.Size.Y.Offset * (sc and sc.Scale or 1) * (inRoot and s or 1)
end
function UI.HintBottomPx(frame)
	local s = rootScale.Scale
	local px = UI.HINT_BOTTOM * s
	for _, h in ipairs(hintFrames) do
		if h.f == frame then
			break
		end
		if hintShown(h.f) then
			px += hintHeight(h.f, s) + UI.HINT_GAP * s
		end
	end
	return px
end
rescale()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
end

function UI.New(class, props, children)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = inst
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end
local New = UI.New

function UI.Tween(inst, t, props, style, dir)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local Tween = UI.Tween

-- GUI v2 spacing token: between slots and to a window's edge
UI.Gap = 6
UI.CORNER = 4

function UI.Corner(parent, _r)
	-- voxel UI (v0.24.0): square corners everywhere; GUI v2 (0.1.305): a small 4 px round on every frame
	return New("UICorner", { CornerRadius = UDim.new(0, UI.CORNER), Parent = parent })
end

-- 0.1.141: true when obj sits inside a window (UI.Window frames are named Win_<id>; other panels can set the
-- attribute UIWin). Window content gets light lines instead of black outlines; HUD pieces over the 3D world keep a
-- (thinner) dark edge so they still separate from the scene.
local function inWindow(obj)
	local a = obj
	for _ = 1, 40 do
		if not a then
			return false
		end
		if (a:IsA("GuiObject") and string.sub(a.Name, 1, 4) == "Win_") or a:GetAttribute("UIWin") then
			return true
		end
		a = a.Parent
	end
	return false
end
UI.InWindow = inWindow

function UI.Stroke(parent, color, thick, mode)
	color, thick = color or T.Edge, thick or 2.5
	local s = New("UIStroke", { Color = color, Thickness = thick, ApplyStrokeMode = mode or Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter })
	-- 0.1.141 (owner: "too many thick black borders"): the default black outline of a box becomes a thin light line
	-- inside windows and a thinner dark edge on the HUD. Colored strokes (rarity rims, focus, selection) stay as asked.
	if color == T.Edge and s.ApplyStrokeMode == Enum.ApplyStrokeMode.Border then
		if parent and inWindow(parent) then
			s.Color, s.Thickness, s.Transparency = T.Line, 1, 0.45
		else
			s.Thickness = math.min(thick, 2)
			s.Transparency = 0.15
		end
	end
	s.Parent = parent
	return s
end

function UI.Pad(parent, px)
	px = px or 10
	return New("UIPadding", { PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px), PaddingTop = UDim.new(0, px), PaddingBottom = UDim.new(0, px), Parent = parent })
end

-- idempotent: re-renders reuse the existing layout
function UI.List(parent, dir, padding, align)
	local l = parent:FindFirstChildOfClass("UIListLayout") or New("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = parent })
	l.FillDirection = dir or Enum.FillDirection.Vertical
	l.Padding = UDim.new(0, padding or 8)
	l.HorizontalAlignment = align or Enum.HorizontalAlignment.Left
	return l
end

-- rich-text color helpers (v0.25.2, owner: names of classes, stats, guilds in their own colors)
function UI.Colored(text, c)
	return string.format('<font color="#%02X%02X%02X">%s</font>', math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5), text)
end
-- remake attributes (Formulas.StatNames); the old STR..LUK colors stay for monster-type badges
UI.StatColor = {
	VIT = Color3.fromRGB(110, 230, 120), END = Color3.fromRGB(255, 200, 80), WIL = Color3.fromRGB(170, 140, 255),
	WPN = Color3.fromRGB(255, 120, 90), MAR = Color3.fromRGB(255, 160, 60), FRU = Color3.fromRGB(255, 110, 200),
	STR = Color3.fromRGB(255, 110, 80), AGI = Color3.fromRGB(110, 230, 120),
	INT = Color3.fromRGB(150, 130, 255), DEX = Color3.fromRGB(90, 210, 255), LUK = Color3.fromRGB(255, 220, 80),
}

function UI.Gradient(parent, a, b, rot)
	return New("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rot or 90, Parent = parent })
end

-- Outlined text. kind: "Display" | "Bold" | "Semi" | "Number"
function UI.Text(parent, text, size, color, kind, props)
	size = size or 18
	if UI.IsMobile and size < 13 then
		size = 13 -- the whole UI is scaled down on phones; anything smaller becomes unreadable
	end
	local t = New("TextLabel", {
		BackgroundTransparency = 1,
		Text = text or "",
		TextSize = size,
		TextColor3 = color or T.Text,
		FontFace = F[kind or "Bold"] or F.Bold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		RichText = true,
		Size = UDim2.new(1, 0, 0, size + 6),
		Parent = parent,
	})
	-- 0.1.141: text on a window's panel needs no black outline (it made small text muddy); a soft shadow-like edge on
	-- the pixel font only. Text over the 3D world (HUD) keeps its outline.
	local win = parent and inWindow(parent)
	if kind == "Semi" or kind == "Body" then
		t.TextSize = math.floor(size * 0.95 + 0.5) -- the body font reads at its own size (PixelUI leaves it alone)
		t.LineHeight = 1.08
		if not win then
			UI.Stroke(t, T.Edge, 1.2, Enum.ApplyStrokeMode.Contextual).Transparency = 0.35
		end
	elseif win then
		UI.Stroke(t, T.Edge, 1, Enum.ApplyStrokeMode.Contextual).Transparency = 0.5
	else
		UI.Stroke(t, T.Edge, math.max(1.2, size / 9), Enum.ApplyStrokeMode.Contextual)
	end
	if props then
		for k, v in pairs(props) do
			t[k] = v
		end
	end
	return t
end

-- pixel-art "hue shifting": highlights drift warm and lighter, shadows drift cool and darker (never plain lerps to
-- white / black), which is what makes the reference bars and icons look rich instead of flat
function UI.Shade(c, k)
	local h, sat, v = c:ToHSV()
	if k > 0 then
		return Color3.fromHSV((h - 0.035 * k) % 1, math.clamp(sat * (1 - 0.35 * k), 0, 1), math.clamp(v + (1 - v) * 0.6 * k + 0.12 * k, 0, 1))
	end
	k = -k
	return Color3.fromHSV((h + 0.045 * k) % 1, math.clamp(sat * (1 + 0.15 * k), 0, 1), math.clamp(v * (1 - 0.5 * k), 0, 1))
end
function UI.RichFill(c)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, UI.Shade(c, 0.75)),
		ColorSequenceKeypoint.new(0.18, UI.Shade(c, 0.3)),
		ColorSequenceKeypoint.new(0.55, c),
		ColorSequenceKeypoint.new(1, UI.Shade(c, -0.55)),
	})
end

-- two-tone pixel frame: dark outer edge (UIStroke) + light bevel line just inside (child frame)
function UI.Bevel(frame, color, inset, transparency)
	-- v0.25.42: inside a Folder, so a UIListLayout / UIGridLayout on the frame does not lay the rim out as its first
	-- item (it pushed a card's whole content below the card: the Guild window "fell down")
	local holder = frame:FindFirstChild("BevelHolder") or New("Folder", { Name = "BevelHolder", Parent = frame })
	local b = New("Frame", { Name = "Bevel", BackgroundTransparency = 1, Position = UDim2.fromOffset(inset or 2, inset or 2), Size = UDim2.new(1, -(inset or 2) * 2, 1, -(inset or 2) * 2), ZIndex = frame.ZIndex, Parent = holder })
	-- 0.1.141: inside windows the bevel ring is a faint 1 px line (a second outline next to every box was noise)
	local inWin = inWindow(frame)
	local st = UI.Stroke(b, color or T.Bevel, inWin and 1 or 1.5)
	st.Transparency = math.max(transparency or 0.2, inWin and 0.7 or 0)
	return b
end

-- GUI v2 (0.1.305): the Cube-World frame every window / panel / button is built on. 3 layers:
--   outer black edge (UIStroke, `edge` px, default 2), a light line just inside it (`line` px, default 1, colour
--   `lineColor`, transparency `lineT`), the dark fill (`fill`, BackgroundTransparency `alpha`, default 0.1); corner 4 px.
-- The light line is a child frame inside a Folder ("CubeHolder") so list / grid layouts never lay it out; a UIPadding
-- on the frame is compensated (UIPadding moves child frames too). Calling it again restyles the same frame.
-- A copy of the frame ships in StarterGui.UITemplates.CubeFrame for laying out UI in Studio.
function UI.CubeFrame(f, opts)
	opts = opts or {}
	if opts.fill ~= false then
		f.BackgroundColor3 = opts.fill or T.Panel
		f.BackgroundTransparency = opts.alpha or 0.1
	end
	f.BorderSizePixel = 0
	local corner = f:FindFirstChildOfClass("UICorner") or New("UICorner", { Parent = f })
	corner.CornerRadius = UDim.new(0, opts.corner or UI.CORNER)
	local edge = f:FindFirstChild("CubeEdge") or f:FindFirstChild("Edge")
	if not (edge and edge:IsA("UIStroke")) then
		edge = nil
		-- one UIStroke per object renders: an older Border stroke on the frame becomes the cube edge
		for _, s in ipairs(f:GetChildren()) do
			if s:IsA("UIStroke") and s.ApplyStrokeMode == Enum.ApplyStrokeMode.Border then
				edge = s
				break
			end
		end
		edge = edge or New("UIStroke", { Parent = f })
		if edge.Name ~= "Edge" then -- (UI.Button's "Edge" keeps its name: SetButtonColor looks it up)
			edge.Name = "CubeEdge"
		end
	end
	edge.Color = opts.edgeColor or Color3.new(0, 0, 0)
	edge.Thickness = opts.edge or 2
	edge.Transparency = opts.edgeT or 0
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.LineJoinMode = Enum.LineJoinMode.Round
	edge.Enabled = (opts.edge or 2) > 0
	local holder = f:FindFirstChild("CubeHolder") or New("Folder", { Name = "CubeHolder", Parent = f })
	local inner = holder:FindFirstChild("CubeInner")
	if not inner then
		inner = New("Frame", { Name = "CubeInner", BackgroundTransparency = 1, Active = false, ZIndex = f.ZIndex, Parent = holder })
		New("UICorner", { CornerRadius = UDim.new(0, math.max(0, (opts.corner or UI.CORNER) - 1)), Parent = inner })
		New("UIStroke", { Name = "CubeLine", ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Round, Parent = inner })
		local function fit()
			local p = f:FindFirstChildOfClass("UIPadding")
			local l, r, t, b = 0, 0, 0, 0
			if p then
				l, r, t, b = p.PaddingLeft.Offset, p.PaddingRight.Offset, p.PaddingTop.Offset, p.PaddingBottom.Offset
			end
			local w = inner:GetAttribute("W") or 1
			inner.Position = UDim2.fromOffset(w - l, w - t)
			inner.Size = UDim2.new(1, l + r - 2 * w, 1, t + b - 2 * w)
		end
		inner:SetAttribute("W", opts.line or 1)
		fit()
		f.ChildAdded:Connect(function(c)
			if c:IsA("UIPadding") then
				fit()
				for _, prop in ipairs({ "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" }) do
					c:GetPropertyChangedSignal(prop):Connect(fit)
				end
			end
		end)
	end
	local line = inner.CubeLine
	line.Color = opts.lineColor or T.Bevel
	line.Thickness = opts.line or 1
	line.Transparency = opts.lineT or 0.15
	line.Enabled = (opts.line or 1) > 0
	inner.ZIndex = f.ZIndex
	return f
end

-- GUI v2 (0.1.305): white L-shaped brackets on the 4 corners of a slot / button / tab (image 5: the selected slot).
-- UI.Brackets(obj, true) shows them (snapping in from a little further out), false hides them. `color` optional.
function UI.Brackets(obj, on, color)
	local holder = obj:FindFirstChild("BracketHolder")
	local br = holder and holder:FindFirstChild("Brackets")
	if not on then
		if br then
			br.Visible = false
		end
		return br
	end
	if not br then
		holder = holder or New("Folder", { Name = "BracketHolder", Parent = obj })
		br = New("Frame", { Name = "Brackets", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 8, 1, 8), ZIndex = obj.ZIndex + 6, Parent = holder })
		br:SetAttribute("PxKeep", true)
		local ARM, W = 9, 3
		for _, c in ipairs({ Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) }) do
			for _, sz in ipairs({ UDim2.fromOffset(ARM, W), UDim2.fromOffset(W, ARM) }) do
				local arm = New("Frame", { Name = "Arm", BackgroundColor3 = color or T.Focus, BorderSizePixel = 0, AnchorPoint = c, Position = UDim2.fromScale(c.X, c.Y), Size = sz, ZIndex = obj.ZIndex + 6, Parent = br })
				New("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.2, Parent = arm })
			end
		end
	end
	for _, a in ipairs(br:GetChildren()) do
		if a:IsA("Frame") then
			a.BackgroundColor3 = color or T.Focus
			a.ZIndex = obj.ZIndex + 6
		end
	end
	if not br.Visible or not br:GetAttribute("Shown") then
		br.Size = UDim2.new(1, 18, 1, 18)
		Tween(br, 0.12, { Size = UDim2.new(1, 8, 1, 8) }, Enum.EasingStyle.Back)
	end
	br:SetAttribute("Shown", true)
	br.Visible = true
	return br
end

-- 0.1.371 (owner: newbie guide): marks a button / slot the quest guide may point at (Controllers/QuestGuide draws the
-- flashing yellow frame on it). `id` = the guide id ("MenuOrb", "Page:Stats", "Item:Bandana" ...); nil / "" untags.
-- A tag + an attribute (never a custom field on the Instance). Extra attributes for the guide go through `attrs`.
local CollectionService = game:GetService("CollectionService")
function UI.GuideTag(obj, id, attrs)
	if not obj then
		return obj
	end
	if id == nil or id == "" then
		CollectionService:RemoveTag(obj, "GuideTarget")
		obj:SetAttribute("Guide", nil)
		return obj
	end
	obj:SetAttribute("Guide", id)
	for k, v in pairs(attrs or {}) do
		obj:SetAttribute(k, v)
	end
	CollectionService:AddTag(obj, "GuideTarget")
	return obj
end

-- ===== animated gradients (rarity shine / rainbow) =====
local shines = {}
local rainbows = {}
local pulses = {} -- v0.25.36: ImageLabel -> base transparency (rarity aura breathing in and out)
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for img, base in pairs(pulses) do
		if img.Parent then
			img.ImageTransparency = base + 0.18 * (0.5 + 0.5 * math.sin(t * 2.6))
		else
			pulses[img] = nil
		end
	end
	for g in pairs(shines) do
		if g.Parent then
			g.Offset = Vector2.new(((t * 0.6 + (g:GetAttribute("Phase") or 0)) % 2) - 1, 0)
		else
			shines[g] = nil
		end
	end
	for g in pairs(rainbows) do
		if g.Parent then
			g.Rotation = (t * 60) % 360
		else
			rainbows[g] = nil
		end
	end
end)

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
	ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 60)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(90, 230, 110)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(70, 180, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(190, 100, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 80, 80)),
})
UI.RainbowSequence = RAINBOW
-- Mythic: bright pastel rainbow (prismatic) for backgrounds; spins slowly so it shimmers
local PRISM = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 170, 200)),
	ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 226, 150)),
	ColorSequenceKeypoint.new(0.34, Color3.fromRGB(170, 250, 180)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(150, 236, 255)),
	ColorSequenceKeypoint.new(0.67, Color3.fromRGB(170, 180, 255)),
	ColorSequenceKeypoint.new(0.84, Color3.fromRGB(230, 170, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 170, 200)),
})
UI.PrismaticSequence = PRISM
-- keep a UIGradient turning (rainbow / prismatic shimmer)
function UI.SpinGradient(g)
	rainbows[g] = true
	return g
end

function UI.Shine(frame, phase)
	local overlay = New("Frame", { Name = "Shine", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0, Size = UDim2.fromScale(1, 1), ZIndex = (frame.ZIndex or 1) + 2, Parent = frame })
	local corner = frame:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = overlay
	end
	local g = New("UIGradient", {
		Rotation = 20,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 1), NumberSequenceKeypoint.new(0.5, 0.55), NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1) }),
		Parent = overlay,
	})
	g:SetAttribute("Phase", phase or math.random())
	shines[g] = true
	return overlay
end

-- Background + border styled by rarity tier
-- v0.25.28 (owner reference "Pixel UI & Icons"): an item tile is a DARK slot tinted by its rarity, with a bright
-- rarity rim and a soft aura of that color behind the icon, so the icon itself is what glows (no flat bright fills)
function UI.RarityStyle(frame, rarityId, strong)
	local tier = Rarity.Get(rarityId)
	-- v0.25.36 (owner: Secret looked plain gray): every tier has its own look and motion, climbing with the rank
	--   Common/Uncommon flat · Rare + sheen sweep · Epic + breathing aura + glowing rim · Legendary + pixel particles
	--   Mythic prismatic · Secret dark violet with a holographic foil that drifts + rainbow rim
	local secret = tier.id == "Secret" or tier.rainbow
	frame.BackgroundColor3 = tier.prismatic and Color3.fromRGB(110, 100, 170) or Color3.new(1, 1, 1)
	local g = frame:FindFirstChild("RarityGradient") or New("UIGradient", { Name = "RarityGradient", Rotation = 90, Parent = frame })
	g.Color = tier.prismatic and PRISM
		or (secret and ColorSequence.new(Color3.fromRGB(92, 40, 140), Color3.fromRGB(14, 8, 30)))
		or ColorSequence.new(T.PanelTop:Lerp(tier.color, 0.24), T.PanelDeep:Lerp(tier.color, 0.07)) -- 0.1.141: calmer tint
	if tier.prismatic then
		rainbows[g] = true
	end
	if secret and not frame:FindFirstChild("Foil") then
		local foil = New("Frame", { Name = "Foil", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.78, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = frame.ZIndex, Parent = frame })
		local corner = frame:FindFirstChildOfClass("UICorner")
		if corner then
			corner:Clone().Parent = foil
		end
		rainbows[New("UIGradient", { Color = RAINBOW, Parent = foil })] = true
	end
	if not frame:FindFirstChild("RarityAura") then
		local okT, texCfg = pcall(require, ReplicatedStorage.Shared.Config.Textures)
		if okT and texCfg.glow then
			New("ImageLabel", { Name = "RarityAura", BackgroundTransparency = 1, Image = texCfg.glow, ImageTransparency = 0.4, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromScale(1.05, 1.05), ZIndex = frame.ZIndex, Parent = frame })
		end
	end
	local aura = frame:FindFirstChild("RarityAura")
	if aura then
		aura.ImageColor3 = (tier.prismatic or secret) and Color3.fromRGB(255, 230, 255) or UI.Shade(tier.color, 0.25)
		aura.ImageTransparency = tier.rank <= 1 and 0.85 or (0.72 - math.min(tier.rank, 5) * 0.04) -- 0.1.141: softer glow
		if tier.rank >= 4 then
			pulses[aura] = aura.ImageTransparency
		end
	end
	-- 0.1.141 UI cleanup (owner: too many thick borders): a thin rim, half-see-through below Epic
	local st = frame:FindFirstChild("RarityStroke") or UI.Stroke(frame, tier.color, strong and 2.5 or 1.5)
	st.Name = "RarityStroke"
	st.Thickness = strong and 2.5 or 1.5
	st.Transparency = tier.rank >= 4 and 0 or 0.3
	st.Color = (tier.rainbow or tier.prismatic or tier.rank >= 4) and Color3.new(1, 1, 1) or UI.Shade(tier.color, 0.15)
	if tier.rainbow or tier.prismatic then
		local sg = st:FindFirstChild("Rainbow") or New("UIGradient", { Name = "Rainbow", Color = RAINBOW, Parent = st })
		rainbows[sg] = true
	elseif tier.rank >= 4 and not st:FindFirstChild("Glow") then
		-- animated border glow: a bright highlight runs round the rim
		local c = UI.Shade(tier.color, 0.1)
		rainbows[New("UIGradient", { Name = "Glow", Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, c), ColorSequenceKeypoint.new(0.45, c), ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(0.55, c), ColorSequenceKeypoint.new(1, c) }), Parent = st })] = true
	end
	if tier.rank >= 4 and not frame:FindFirstChild("Shine") then -- 0.1.141: sheen from Epic up (was Rare)
		UI.Shine(frame)
	end
	if tier.rank >= 5 and not frame:FindFirstChild("Sparkles") then
		UI.Sparkles(frame, secret and Color3.new(1, 1, 1) or UI.Shade(tier.color, 0.3), strong and 10 or 5, { float = true, star = 0.6, color2 = secret and Color3.fromRGB(255, 150, 230) or nil })
	end
	return tier
end

-- selection frame of a UI.ItemSlot: bright gold 2.5 px when on, its rarity rim when off
function UI.SlotSelect(b, on)
	local rim = b and b:FindFirstChild("SlotRim")
	if not rim then
		return
	end
	-- GUI v2 (0.1.305): selected = white corner brackets + a white rim (was a gold rim)
	b:SetAttribute("Selected", on and true or nil)
	UI.Brackets(b, on)
	if on then
		rim.Color, rim.Thickness, rim.Transparency = T.Focus, 1.5, 0.1
	else
		rim.Color, rim.Thickness, rim.Transparency = b:GetAttribute("RimColor") or T.Line, 1, b:GetAttribute("RimT") or 0.6
	end
end

-- 0.1.141 item slot (owner: "no names in the grid, no black borders"): a dark inset cell with the icon big in the
-- middle on a soft glow of its rarity, a rarity edge along the bottom, and only the key badges: +refine (top left),
-- E = equipped (top right), xN count (bottom right). The name lives in the tooltip and the details pane.
-- opts: size (84), selected, equipped, qty, refine, hint (icon drawn faded when def is nil), onClick, tooltip (fn
-- returning text, color), icon (override drawer: function(slot, iconSize) -> GuiObject)
function UI.ItemSlot(parent, def, opts)
	opts = opts or {}
	local S = opts.size or 84
	local b = New("TextButton", { Name = "ItemSlot", Text = "", AutoButtonColor = false, BackgroundColor3 = T.Inset, Size = UDim2.fromOffset(S, S), Parent = parent })
	UI.Corner(b, 10)
	local tier = def and Rarity.Get(def.rarity)
	local rim = New("UIStroke", { Name = "SlotRim", Thickness = 1, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
	if tier then
		rim.Color, rim.Transparency = tier.color, tier.rank >= 3 and 0.35 or 0.6
	else
		rim.Color, rim.Transparency = T.Line, 0.6
	end
	b:SetAttribute("RimColor", rim.Color)
	b:SetAttribute("RimT", rim.Transparency)
	UI.SlotSelect(b, opts.selected)
	if tier then
		-- soft glow of the rarity color behind the icon (stronger for the high tiers)
		local okT, texCfg = pcall(require, ReplicatedStorage.Shared.Config.Textures)
		if okT and texCfg.glow then
			local aura = New("ImageLabel", { Name = "RarityAura", BackgroundTransparency = 1, Image = texCfg.glow, ImageColor3 = (tier.prismatic or tier.rainbow) and Color3.fromRGB(255, 230, 255) or tier.color,
				ImageTransparency = tier.rank <= 1 and 0.82 or math.max(0.5, 0.78 - tier.rank * 0.06), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromScale(0.95, 0.95), ZIndex = b.ZIndex, Parent = b })
			if tier.rank >= 4 then
				pulses[aura] = aura.ImageTransparency
			end
		end
		-- rarity edge: a 3 px bar along the bottom (rainbow for the top tiers)
		local edge = New("Frame", { Name = "RarityEdge", BackgroundColor3 = (tier.prismatic or tier.rainbow) and Color3.new(1, 1, 1) or tier.color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 3), ZIndex = b.ZIndex + 1, Parent = b })
		if tier.prismatic or tier.rainbow then
			rainbows[New("UIGradient", { Color = tier.prismatic and PRISM or RAINBOW, Parent = edge })] = true
		end
	end
	local iconSize = math.floor(S * 0.7)
	local icon = opts.icon and opts.icon(b, iconSize)
	if not icon and def then
		local id = UI.ItemIconId(def)
		-- 0.1.373 (owner): every item is its 3D model, turning (UI.ItemModelView); the 2D icon is only the fallback
		if opts.model ~= false then
			icon = UI.ItemModelView(b, def, math.floor(S * 0.86), { host = b, props = { ZIndex = 4 } })
		end
		if not icon and id then
			icon = New("ImageLabel", { BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(iconSize, iconSize), ZIndex = 4, Parent = b })
		elseif not icon then
			icon = UI.Text(b, def.icon or "?", math.floor(S * 0.4), T.Text, "Display", { Size = UDim2.fromOffset(iconSize, iconSize), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
		end
	elseif not icon and opts.hint then
		icon = UI.Icon(b, opts.hint, math.floor(S * 0.56), { ZIndex = 4 })
		if icon:IsA("ImageLabel") then
			icon.ImageTransparency = 0.75
		else
			icon.TextTransparency = 0.75
		end
	end
	if icon then
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.47)
	end
	local function badge(text, color, size, anchor, pos)
		return UI.Text(b, text, size, color, "Number", { AnchorPoint = anchor, Position = pos, Size = UDim2.fromOffset(S - 8, size + 4), TextXAlignment = anchor.X > 0.5 and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left, TextWrapped = false, ZIndex = 6 })
	end
	if (opts.refine or 0) > 0 then
		badge("+" .. opts.refine, T.Gold, 14, Vector2.new(0, 0), UDim2.fromOffset(5, 4))
	end
	if (opts.qty or 1) > 1 then
		badge("x" .. (opts.qty >= 10000 and UI.Short(opts.qty) or opts.qty), Color3.new(1, 1, 1), 13, Vector2.new(1, 1), UDim2.new(1, -5, 1, -6))
	end
	if opts.equipped then
		local e = New("Frame", { Name = "Equipped", BackgroundColor3 = Color3.fromRGB(56, 168, 88), BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(18, 18), ZIndex = 6, Parent = b })
		UI.Corner(e, 4)
		New("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "E", FontFace = F.Number, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), ZIndex = 7, Parent = e })
	end
	-- hover: the cell lights up a little (plus the usual hop)
	b.MouseEnter:Connect(function()
		b.BackgroundColor3 = T.InsetHover
		UI.Brackets(b, true) -- GUI v2: hover = the corner brackets too
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundColor3 = T.Inset
		if not b:GetAttribute("Selected") then
			UI.Brackets(b, false)
		end
	end)
	UI.Tactile(b)
	if opts.tooltip then
		UI.Tooltip(b, opts.tooltip)
	end
	if opts.onClick then
		b.Activated:Connect(opts.onClick)
	end
	return b
end

-- v0.25.36 (owner): a fruit's tile / stage gets pixel particles shaped like its power (rubber swirls, flames, smoke...)
local FRUIT_PT = { Bounce = "pt_swirl", Blaze = "pt_flame", Haze = "pt_cloud", Ward = "pt_hex", Split = "pt_slice", Slick = "pt_drop" }
function UI.FruitFx(frame, fruitId, n)
	local icon = FRUIT_PT[fruitId or ""]
	if not icon or frame:FindFirstChild("FruitFx") then
		return
	end
	local layer = UI.Sparkles(frame, Color3.new(1, 1, 1), n or 6, { float = true, icons = { icon }, iconFrac = 0.8, iconMin = 10, iconMax = 20, star = 0.5 })
	if layer then
		layer.Name = "FruitFx"
	end
end

-- rainbow text for the top tiers (item names / rarity labels); text has no background, so the gradient tints it
function UI.RarityText(label, rarityId)
	local tier = Rarity.Get(rarityId)
	if tier.rainbow or tier.prismatic then
		label.TextColor3 = Color3.new(1, 1, 1)
		rainbows[New("UIGradient", { Color = tier.prismatic and PRISM or RAINBOW, Parent = label })] = true
	end
end

-- ===== motion helpers =====
local function scaleOf(obj)
	return obj:FindFirstChild("MotionScale") or New("UIScale", { Name = "MotionScale", Parent = obj })
end
function UI.Pop(obj, from)
	local s = scaleOf(obj)
	s.Scale = from or 0.6
	Tween(s, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
end
function UI.Bounce(obj)
	local s = scaleOf(obj)
	Tween(s, 0.08, { Scale = 1.15 }).Completed:Connect(function()
		Tween(s, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
end

-- Make any GuiButton feel tactile. Hover = a little "jump" (hop up, then hover slightly raised) + sound,
-- press = squash down, release = spring back + click. Objects placed by a UIListLayout/UIGridLayout cannot move,
-- so they hop with scale instead.
local function layoutControlled(obj)
	local p = obj.Parent
	return p ~= nil and (p:FindFirstChildOfClass("UIListLayout") ~= nil or p:FindFirstChildOfClass("UIGridLayout") ~= nil)
end
function UI.Tactile(btn, noSound)
	local s = scaleOf(btn)
	local base = btn.Position
	local lifted = false
	local hovering = false
	local function move(y, t, style)
		if not layoutControlled(btn) then
			return Tween(btn, t, { Position = base + UDim2.fromOffset(0, y) }, style)
		end
		return nil
	end
	btn.MouseEnter:Connect(function()
		hovering = true
		if not lifted then
			base = btn.Position
			lifted = true
		end
		local hop = move(-10, 0.09, Enum.EasingStyle.Quad)
		if hop then
			hop.Completed:Connect(function(state)
				if hovering and state == Enum.PlaybackState.Completed then
					move(-4, 0.35, Enum.EasingStyle.Bounce)
				end
			end)
			Tween(s, 0.12, { Scale = 1.04 }, Enum.EasingStyle.Back)
		else
			Tween(s, 0.09, { Scale = 1.14 }, Enum.EasingStyle.Quad).Completed:Connect(function(state)
				if hovering and state == Enum.PlaybackState.Completed then
					Tween(s, 0.3, { Scale = 1.06 }, Enum.EasingStyle.Bounce)
				end
			end)
		end
		if not noSound then
			Audio.Play("UIHover")
		end
	end)
	btn.MouseLeave:Connect(function()
		hovering = false
		local back = move(0, 0.18, Enum.EasingStyle.Quad)
		if back then
			back.Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed and not hovering then
					lifted = false
				end
			end)
		end
		Tween(s, 0.15, { Scale = 1 })
	end)
	btn.MouseButton1Down:Connect(function()
		move(3, 0.05)
		Tween(s, 0.06, { Scale = 0.93 })
	end)
	btn.MouseButton1Up:Connect(function()
		move(hovering and -4 or 0, 0.25, Enum.EasingStyle.Back)
		Tween(s, 0.25, { Scale = hovering and 1.04 or 1 }, Enum.EasingStyle.Back)
	end)
	btn.Activated:Connect(function()
		if not noSound then
			Audio.Play("UIClick")
		end
	end)
end

-- 0.1.141 button variants (see the design rules above UI.Theme)
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
-- GUI v2 (0.1.305): every button is a small Cube frame (black edge + light inner line). `line` = the inner line
-- colour, `lineT` its transparency. primary = the ONE light button of a group (near-white, black text); gold = a dark
-- button with gold text (an important second action / the open tab); secondary = dark, white text; danger = dark,
-- red text (red fill on hover); ghost = no fill.
local VARIANT = {
	primary = { fill = Color3.fromRGB(236, 236, 240), text = Color3.fromRGB(14, 14, 18), edge = BLACK, tstroke = WHITE, tstrokeT = 1, line = WHITE, lineT = 0.2, flat = true },
	gold = { fill = Color3.fromRGB(40, 36, 26), text = Color3.fromRGB(255, 214, 100), edge = BLACK, tstroke = BLACK, tstrokeT = 0.4, line = Color3.fromRGB(255, 214, 100), lineT = 0.35, flat = true },
	secondary = { fill = T.Secondary, text = Color3.fromRGB(238, 238, 244), edge = BLACK, tstroke = BLACK, tstrokeT = 0.5, line = T.Bevel, lineT = 0.55, flat = true },
	danger = { fill = Color3.fromRGB(44, 22, 26), text = Color3.fromRGB(255, 116, 126), edge = BLACK, tstroke = BLACK, tstrokeT = 0.5, line = Color3.fromRGB(255, 116, 126), lineT = 0.6, flat = true },
	ghost = { fill = T.Panel, text = T.TextBody, edge = BLACK, tstroke = BLACK, tstrokeT = 0.6, line = T.Line, lineT = 0.7, flat = true },
}
UI.ButtonVariants = VARIANT
local function buttonLook(c)
	if type(c) == "string" then
		return VARIANT[c] or VARIANT.secondary
	end
	if c == T.Grey then
		return VARIANT.secondary -- grey = inactive / not available: the calm slate look
	end
	return { fill = c, text = WHITE, edge = BLACK, tstroke = c:Lerp(BLACK, 0.62), line = WHITE, lineT = 0.55 }
end
UI.ButtonLook = buttonLook

-- Recolor a button made by UI.Button (Roblox Instances cannot carry custom methods). c = a Color3 or a variant name
function UI.SetButtonColor(btn, c)
	-- 0.1.150 UI cleanup phase 2: inside windows the legacy loud colors become variants, so every window reads the
	-- same way: green = primary, orange = gold, red = danger (dark, red text; red only on hover). HUD buttons keep theirs.
	if typeof(c) == "Color3" and inWindow(btn) then
		if c == T.Green then
			c = "primary"
		elseif c == T.Orange or c == T.Gold then -- 0.1.301: raw T.Gold too (Fence / chest / informant buttons)
			c = "gold"
		elseif c == T.Red then
			c = "danger"
		else
			-- GUI v2 (0.1.305): bright colour only on bars and skill icons: every other legacy colour is a calm button
			c = "secondary"
		end
	end
	local look = buttonLook(c)
	btn:SetAttribute("Variant", type(c) == "string" and c or nil)
	local fill = btn:FindFirstChild("Fill")
	if fill then
		fill.Color = ColorSequence.new(look.fill:Lerp(WHITE, look.flat and 0.06 or 0.24), look.fill:Lerp(BLACK, 0.12))
	end
	btn.TextColor3 = look.text
	btn.TextStrokeColor3 = look.tstroke
	btn.TextStrokeTransparency = look.tstrokeT or (look.flat and 0.65 or 0.1)
	local edge = btn:FindFirstChild("Edge")
	if edge and edge:IsA("UIStroke") then
		edge.Color = look.edge
		edge.Transparency = 0
	end
	local inner = btn:FindFirstChild("CubeHolder") and btn.CubeHolder:FindFirstChild("CubeInner")
	if inner and inner:FindFirstChild("CubeLine") then
		inner.CubeLine.Color = look.line or WHITE
		inner.CubeLine.Transparency = look.lineT or 0.5
	end
	local shadow = btn.Parent and btn.Parent:FindFirstChild("Shadow")
	if shadow then
		shadow.BackgroundColor3 = look.fill:Lerp(BLACK, 0.62)
	end
end

-- Button. color = a Color3 (legacy) or a variant: "primary" (THE main action, bright green), "gold" (a main action in
-- gold), "secondary" (slate: every other action), "danger" (dark with red text, red only on hover: Sell / Delete /
-- Reset), "ghost" (no fill, thin line: minor actions). Returns (button, holder)
function UI.Button(parent, text, color, size, onClick, props)
	color = color or T.Ocean
	local holder = New("Frame", { BackgroundTransparency = 1, Size = size or UDim2.fromOffset(150, 48), Parent = parent })
	-- GUI v2: flat cube buttons, no drop shadow (kept invisible: callers look it up)
	local shadow = New("Frame", { Name = "Shadow", BackgroundColor3 = BLACK, BackgroundTransparency = 1, Visible = false, Size = UDim2.new(1, 0, 1, 0), Position = UDim2.fromOffset(0, 4), Parent = holder })
	UI.Corner(shadow, 14)
	local btn = New("TextButton", {
		BackgroundColor3 = WHITE,
		Size = UDim2.new(1, 0, 1, 0),
		Text = text,
		TextColor3 = WHITE,
		FontFace = F.Display,
		TextScaled = true,
		AutoButtonColor = false,
		Parent = holder,
	})
	UI.Corner(btn, 14)
	New("UIGradient", { Name = "Fill", Rotation = 90, Parent = btn })
	-- 0.1.141: the edge is a darker shade of the button's own color (no black outline); the label outline uses the
	-- built-in text stroke (only one UIStroke per object renders)
	New("UIStroke", { Name = "Edge", Thickness = 2, LineJoinMode = Enum.LineJoinMode.Round, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = btn })
	-- GUI v2: the cube frame's light inner line (UI.CubeFrame keeps the fill; SetButtonColor colours the line)
	UI.CubeFrame(btn, { fill = false })
	-- (the old gloss / lip bevel stays as hidden frames: older code looks them up)
	New("Frame", { Name = "Gloss", BackgroundColor3 = WHITE, BackgroundTransparency = 1, Visible = false, BorderSizePixel = 0, Size = UDim2.new(1, -4, 0, 2), Position = UDim2.fromOffset(2, 2), ZIndex = btn.ZIndex + 1, Parent = btn })
	New("Frame", { Name = "Lip", BackgroundColor3 = BLACK, BackgroundTransparency = 1, Visible = false, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Size = UDim2.new(1, 0, 0, 3), Position = UDim2.fromScale(0, 1), ZIndex = btn.ZIndex + 1, Parent = btn })
	UI.SetButtonColor(btn, color)
	if color == "ghost" then
		btn.BackgroundTransparency = 1
		shadow.Visible = false
		btn.Lip.Visible = false
		btn.Gloss.Visible = false
	else
		-- danger: red only while the pointer is on it, so a destructive action never shouts next to the main one
		-- (hooked on every button: a red button inside a window becomes danger in SetButtonColor)
		btn.MouseEnter:Connect(function()
			if btn:GetAttribute("Variant") == "danger" then
				btn.Fill.Color = ColorSequence.new(T.Red:Lerp(WHITE, 0.12), T.Red:Lerp(BLACK, 0.18))
				btn.TextColor3 = WHITE
			end
		end)
		btn.MouseLeave:Connect(function()
			if btn:GetAttribute("Variant") == "danger" then
				UI.SetButtonColor(btn, "danger")
			end
		end)
	end
	New("UITextSizeConstraint", { MaxTextSize = 24, MinTextSize = 9, Parent = btn })
	New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), Parent = btn })
	UI.Tactile(btn)
	-- v0.25.3 (owner: no emoji): "<emoji> Label" draws the emoji's pixel icon at the left instead
	local first, rest = string.match(text or "", "^(%S+)%s+(.+)$")
	if first and not string.match(first, "^[%w%p]+$") and UI.IconId(first) then -- emoji only, never a word
		btn.Text = rest
		local ic = UI.Icon(btn, first, 26, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -26, 0.5, 0), ZIndex = btn.ZIndex + 2 }) -- v0.25.100: x is inside the 30 px left padding (it sat on the first letter)
		New("UIAspectRatioConstraint", { Parent = ic })
		ic.Size = UDim2.new(0, 26, 0.9, 0)
		local pad = btn:FindFirstChildOfClass("UIPadding")
		if pad then
			pad.PaddingLeft = UDim.new(0, 30)
		end
	end
	-- v0.25.99: UIPadding also moves child frames, so the bevel lines are pushed back out by the padding (on short
	-- buttons like PARTY the lip sat across the text)
	local function fitBevel()
		local p = btn:FindFirstChildOfClass("UIPadding")
		local l, r, t, b = p.PaddingLeft.Offset, p.PaddingRight.Offset, p.PaddingTop.Offset, p.PaddingBottom.Offset
		btn.Gloss.Position = UDim2.fromOffset(2 - l, 2 - t)
		btn.Gloss.Size = UDim2.new(1, l + r - 4, 0, 2)
		btn.Lip.Position = UDim2.new(0, -l, 1, b)
		btn.Lip.Size = UDim2.new(1, l + r, 0, 4)
	end
	fitBevel()
	local pad = btn:FindFirstChildOfClass("UIPadding")
	for _, prop in ipairs({ "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" }) do
		pad:GetPropertyChangedSignal(prop):Connect(fitBevel)
	end
	if onClick then
		btn.Activated:Connect(onClick)
	end
	if props then
		for k, v in pairs(props) do
			holder[k] = v
		end
	end
	return btn, holder
end

-- 0.1.301 UI polish: cap a UI.Button's scaled label (every button of a row gets the same cap, so a long label
-- like "GUARD SHIP" and a short one like "REST" read at one size instead of a tiny word next to a huge one)
function UI.ButtonTextMax(btn, size)
	local c = btn:FindFirstChildOfClass("UITextSizeConstraint")
	if c then
		c.MaxTextSize = math.max(size, c.MinTextSize)
	end
end
-- the text cap that fits the longest label of a row of buttons innerWidth px wide (pixel font: about 1 px per px)
function UI.RowTextMax(labels, innerWidth, max)
	local long = 1
	for _, l in ipairs(labels) do
		long = math.max(long, utf8.len(l) or #l)
	end
	return math.clamp(math.floor(innerWidth / long), 9, max or 24)
end

-- 0.1.301: the small red count badge (unspent points, new things) on a corner of a button or tile; n <= 0 hides it
function UI.CountBadge(parent, n, z)
	local b = parent:FindFirstChild("CountBadge")
	if not b then
		b = New("Frame", { Name = "CountBadge", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -6, 0, 2), Size = UDim2.fromOffset(24, 18), BackgroundColor3 = T.Red, BorderSizePixel = 0, ZIndex = z or 40, Parent = parent })
		UI.Corner(b, 9)
		UI.Text(b, "", 11, Color3.new(1, 1, 1), "Number", { Name = "Label", Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = (z or 40) + 1 })
	end
	b.Visible = (n or 0) > 0
	b.Label.Text = (n or 0) > 99 and "99+" or tostring(n or 0)
	-- 0.1.302 (S2 combined test): "99+" did not fit the 24 px pill (TextFits false, the "+" was cut): widen for 3 chars
	b.Size = UDim2.fromOffset(#b.Label.Text >= 3 and 34 or 24, 18)
	return b
end

-- 0.1.357 (owner, Cube World "Glossy Gradient"): glass / clear gel look on a bar fill (UI/BarGloss)
UI.Gloss = BarGloss.Apply

-- start (optional): the ratio it starts at (progress bars pass 0 so they fill up instead of draining in red)
function UI.Bar(parent, color, size, label, start)
	local back = New("Frame", { BackgroundColor3 = T.PanelDeep:Lerp(Color3.new(0, 0, 0), 0.35), Size = size or UDim2.new(1, 0, 0, 16), Parent = parent })
	UI.Corner(back, 8)
	UI.Stroke(back, T.Edge, 2)
	-- inner shadow along the top of the empty track
	New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 2), Parent = back })
	local ghost = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.35, Size = UDim2.new(start or 1, 0, 1, 0), Parent = back })
	UI.Corner(ghost, 8)
	local fill = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(start or 1, 0, 1, 0), Parent = back })
	UI.Corner(fill, 8)
	local g = New("UIGradient", { Color = UI.RichFill(color), Rotation = 90, Parent = fill })
	local hi = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 2), Position = UDim2.fromOffset(0, 2), Parent = fill }) -- (1,-4 on an empty bar = a stray 4 px dash)
	UI.Corner(hi, 6)
	UI.Gloss(fill)
	-- segment ticks (every 10%) give the bar its "gauge" detail
	for i = 1, 9 do
		New("Frame", { BackgroundColor3 = T.Edge, BackgroundTransparency = 0.7, BorderSizePixel = 0, Position = UDim2.new(i / 10, 0, 0, 3), Size = UDim2.new(0, 1, 1, -6), ZIndex = 2, Parent = back })
	end
	local txt = New("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 1, 0),
		Position = UDim2.fromOffset(4, 0),
		Text = label or "",
		TextColor3 = Color3.new(1, 1, 1),
		FontFace = F.Number,
		TextScaled = true,
		ZIndex = 3,
		Parent = back,
	})
	UI.Stroke(txt, T.Edge, 1.6, Enum.ApplyStrokeMode.Contextual)
	local pop = New("UIScale", { Parent = back })
	local bar = { back = back, fill = fill, text = txt, ratio = start or 1, token = 0 }
	function bar:Set(ratio, text)
		ratio = math.clamp(ratio, 0, 1)
		if math.abs(ratio - self.ratio) > 0.0005 then
			self.token += 1
			local token = self.token
			if ratio < self.ratio then
				-- damage: the bar drops fast, the lost part stays as a red chunk for a beat, then drains away;
				-- a big hit also punches the bar and flashes it white
				local lost = self.ratio - ratio
				ghost.BackgroundColor3 = Color3.fromRGB(255, 70, 70)
				ghost.BackgroundTransparency = 0.05
				Tween(fill, 0.12, { Size = UDim2.new(ratio, 0, 1, 0) })
				task.delay(0.28, function()
					if self.token == token then
						Tween(ghost, 0.45, { Size = UDim2.new(ratio, 0, 1, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
					end
				end)
				if lost > 0.02 then
					pop.Scale = 1 + math.min(0.12, lost * 0.6)
					Tween(pop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
					hi.BackgroundTransparency = 0.1
					Tween(hi, 0.2, { BackgroundTransparency = 0.75 })
				end
			else
				-- healing: a pale band leads, the fill catches up smoothly
				ghost.BackgroundColor3 = Color3.fromRGB(200, 255, 210)
				ghost.BackgroundTransparency = 0.35
				ghost.Size = UDim2.new(ratio, 0, 1, 0)
				Tween(fill, 0.35, { Size = UDim2.new(ratio, 0, 1, 0) })
			end
			self.ratio = ratio
		end
		if text then
			txt.Text = text
		end
	end
	function bar:SetColor(c)
		g.Color = UI.RichFill(c)
	end
	return bar
end

-- Card: a surface on a window, a shade darker than the panel (0.1.141: thin light line, no black outline, no bevel
-- ring). color: T.Panel / nil = the standard card, T.PanelDeep = the darker inset well, any other color tints it.
function UI.Card(parent, size, color)
	local f = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = size or UDim2.new(1, 0, 0, 60), Parent = parent })
	UI.Corner(f, 12)
	-- GUI v2 (0.1.305): a card is a flat dark tile (a tinted card keeps only a hint of its colour) with one thin light
	-- line; the window around it carries the black + white cube frame
	local base = (color == nil or color == T.Panel) and T.Card or (color == T.PanelDeep and T.Inset or color:Lerp(T.Card, 0.8))
	New("UIGradient", { Name = "CardGradient", Color = ColorSequence.new(base, base), Rotation = 90, Parent = f })
	New("UIStroke", { Name = "CardLine", Color = T.Line, Thickness = 1, Transparency = 0.7, LineJoinMode = Enum.LineJoinMode.Round, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
	return f
end

-- 0.1.141 text styles: UI.Label(parent, text, style, props). Styles: Title (pixel, big, white), Heading (pixel, gold),
-- Body (readable font, soft grey), Meta (small, muted), Number (pixel, white), Positive (pixel, green number)
UI.Styles = {
	Title = { 22, "Display", "Text" },
	Heading = { 16, "Display", "Trim" },
	Label = { 14, "Bold", "TextBody" },
	Body = { 16, "Semi", "TextBody" },
	Meta = { 13, "Semi", "TextMeta" },
	Number = { 18, "Number", "Text" },
	Positive = { 18, "Number", "Positive" },
}
function UI.Label(parent, text, style, props)
	local s = UI.Styles[style or "Body"] or UI.Styles.Body
	return UI.Text(parent, text, s[1], T[s[3]], s[2], props)
end

-- 0.1.432 (owner's pixel-art reference, tutorial v2): a square pixel check box. kind "ok" = green with a white pixel
-- tick, "no" = red with a white pixel X, "todo" = an empty dark box. Dark 2 px outline, a lighter strip along the
-- top and left edges (the highlight), glyph drawn from square pixels (scale sizes: any `size` stays crisp-ish).
-- Returns the Frame; UI.SetPixelCheck(frame, kind) switches it later.
local CHECK_GLYPH = {
	ok = { "......#", ".....##", "#...##.", "##.##..", ".###...", "..#....", "......." },
	no = { "#.....#", "##...##", ".##.##.", "..###..", ".##.##.", "##...##", "#.....#" },
}
local CHECK_FILL = {
	ok = { Color3.fromRGB(70, 178, 78), Color3.fromRGB(140, 222, 130) },
	no = { Color3.fromRGB(206, 62, 56), Color3.fromRGB(240, 128, 112) },
	todo = { Color3.fromRGB(34, 36, 44), Color3.fromRGB(62, 66, 78) },
}
function UI.SetPixelCheck(box, kind)
	local fills = CHECK_FILL[kind] or CHECK_FILL.todo
	local fill = box:FindFirstChild("Fill")
	if not fill then
		return
	end
	fill.BackgroundColor3 = fills[1]
	for _, n in ipairs({ "HiTop", "HiLeft" }) do
		local h = fill:FindFirstChild(n)
		if h then
			h.BackgroundColor3 = fills[2]
		end
	end
	local g = fill:FindFirstChild("Glyph")
	if g then
		g:ClearAllChildren()
		local rows = CHECK_GLYPH[kind]
		if rows then
			local n = #rows
			for y, row in ipairs(rows) do
				-- one frame per run of pixels in a row
				local x = 1
				while x <= #row do
					if string.sub(row, x, x) == "#" then
						local x2 = x
						while string.sub(row, x2 + 1, x2 + 1) == "#" do
							x2 += 1
						end
						New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromScale((x - 1) / n, (y - 1) / n), Size = UDim2.fromScale((x2 - x + 1) / n, 1 / n), ZIndex = g.ZIndex, Parent = g })
						x = x2 + 1
					else
						x += 1
					end
				end
			end
		end
	end
	box:SetAttribute("Check", kind)
end

function UI.PixelCheck(parent, kind, size, props)
	size = size or 22
	local edge = size >= 20 and 3 or 2
	local z = (props and props.ZIndex) or (parent:IsA("GuiObject") and parent.ZIndex + 1) or 1
	local box = New("Frame", { Name = "PixelCheck", BackgroundColor3 = Color3.fromRGB(14, 14, 18), BorderSizePixel = 0, Size = UDim2.fromOffset(size, size), ZIndex = z, Parent = parent })
	local fill = New("Frame", { Name = "Fill", BorderSizePixel = 0, Position = UDim2.fromOffset(edge, edge), Size = UDim2.new(1, -edge * 2, 1, -edge * 2), ZIndex = z, Parent = box })
	local hi = math.max(1, math.floor(size / 10))
	New("Frame", { Name = "HiTop", BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, hi), ZIndex = z, Parent = fill })
	New("Frame", { Name = "HiLeft", BorderSizePixel = 0, Size = UDim2.new(0, hi, 1, 0), ZIndex = z, Parent = fill })
	local pad = math.max(2, math.floor(size * 0.14))
	New("Frame", { Name = "Glyph", BackgroundTransparency = 1, Position = UDim2.fromOffset(pad - edge + hi, pad - edge + hi), Size = UDim2.new(1, -(pad - edge) * 2 - hi, 1, -(pad - edge) * 2 - hi), ZIndex = z + 1, Parent = fill })
	UI.SetPixelCheck(box, kind)
	for k, v in pairs(props or {}) do
		box[k] = v
	end
	return box
end

-- 0.1.434 (owner: the bounty target is a RED SKULL, pixel style): small pixel-art glyphs drawn with Frames placed by
-- scale, so the holder can take any size (compass strip, sea chart, billboards). "X" = filled cell, "." = empty.
-- An empty cell touching the shape becomes a dark outline (that is what draws the eye sockets and teeth gaps); a
-- filled cell with nothing above it gets a lighter rim. The holder carries PxKeep so PixelUI never rounds it.
local GLYPHS = {
	skull = {
		"...XXXXX...",
		".XXXXXXXXX.",
		"XXXXXXXXXXX",
		"XX...X...XX",
		"XX...X...XX",
		"XXX.XXX.XXX",
		"XXXXX.XXXXX",
		".XXXXXXXXX.",
		"..XXXXXXX..",
		"..X.X.X.X..",
		"..XXXXXXX..",
	},
}
UI.GLYPHS = GLYPHS
function UI.PixelGlyph(parent, name, color, props)
	local rows = GLYPHS[name]
	local z = (props and props.ZIndex) or (parent and parent:IsA("GuiObject") and parent.ZIndex + 1) or 1
	local holder = New("Frame", { Name = "PixelGlyph", BackgroundTransparency = 1, Size = UDim2.fromOffset(22, 22), ZIndex = z, Parent = parent })
	holder:SetAttribute("PxKeep", true)
	holder:SetAttribute("Glyph", name)
	if rows then
		local h, w = #rows, #rows[1]
		local W, H = w + 2, h + 2
		local function at(x, y)
			return y >= 1 and y <= h and x >= 1 and x <= w and string.sub(rows[y], x, x) ~= "."
		end
		local function kind(x, y)
			if at(x, y) then
				return at(x, y - 1) and "f" or "l"
			end
			if at(x - 1, y) or at(x + 1, y) or at(x, y - 1) or at(x, y + 1) then
				return "o"
			end
			-- a hole inside the shape (fill on both sides of the row) is ink too, never see-through
			local l, r = false, false
			for i = 1, x - 1 do
				l = l or at(i, y)
			end
			for i = x + 1, w do
				r = r or at(i, y)
			end
			return (l and r) and "o" or nil
		end
		local dark = Color3.fromRGB(14, 10, 12)
		local light = color:Lerp(Color3.new(1, 1, 1), 0.35)
		for y = 0, h + 1 do
			local x = 0
			while x <= w + 1 do
				local k = kind(x, y)
				local x2 = x
				while x2 + 1 <= w + 1 and kind(x2 + 1, y) == k do
					x2 += 1
				end
				if k then
					-- a hair taller than one cell so rows never leave a seam at odd pixel sizes
					New("Frame", { Name = k == "o" and "Ink" or "Fill", BorderSizePixel = 0, BackgroundColor3 = k == "o" and dark or (k == "l" and light or color),
						Position = UDim2.fromScale(x / W, y / H), Size = UDim2.fromScale((x2 - x + 1) / W, 1.04 / H), ZIndex = z, Parent = holder })
				end
				x = x2 + 1
			end
		end
	end
	for k, v in pairs(props or {}) do
		holder[k] = v
	end
	return holder
end

-- a thin divider line (1 px, light) across the parent
function UI.Divider(parent, props)
	local d = New("Frame", { Name = "Divider", BackgroundColor3 = T.Line, BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), Parent = parent })
	for k, v in pairs(props or {}) do
		d[k] = v
	end
	return d
end

-- rich-text helper for detail panes: the key numbers of a PLAIN description (20%, +5, 3 s, x1.5) in a highlight
-- color. Only for text without tags (a hex color inside a tag would be split).
function UI.Highlight(text, color)
	if string.find(text, "<", 1, true) then
		return text
	end
	local hex = (color or T.Gold):ToHex()
	return (string.gsub(text, "([%+x]?%d+%.?%d*%%?)", '<font color="#' .. hex .. '">%1</font>'))
end

-- ===== 3D-rendered icon pack (tools/blender/render_icons.py -> Config/Icons) =====
-- Code can keep passing emoji: the ones below map to rendered icons automatically, anything else stays text.
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
UI.Icons = Icons
local EMOJI_ICON = {
	["🎒"] = "bag", ["📊"] = "stats", ["✨"] = "skills", ["⚓"] = "anchor", ["🏴"] = "flag", ["👥"] = "party",
	["🗺️"] = "map", ["👑"] = "crown", ["📜"] = "scroll", ["🐾"] = "paw", ["💎"] = "gem", ["⚙️"] = "gear",
	["🪙"] = "coin", ["☠"] = "skull", ["☠️"] = "skull", ["🏳"] = "whiteflag", ["🔨"] = "hammer", ["🃏"] = "card",
	["🥚"] = "egg", ["🪺"] = "golden_egg", ["🪤"] = "bait", ["🧰"] = "chest", ["📘"] = "book", ["⛵"] = "ship",
	["🧿"] = "charm", ["🍖"] = "meat", ["🪵"] = "wood", ["⚔️"] = "sword", ["👊"] = "knuckles", ["🛍️"] = "shop", ["🏪"] = "stall",
	["🏆"] = "crown", ["📅"] = "scroll", ["🎁"] = "chest", ["📖"] = "book", ["🧑‍✈️"] = "party", ["🎓"] = "book",
	["🛡️"] = "armor", ["💉"] = "medkit", ["🧭"] = "map", ["🎯"] = "slingshot", ["🍳"] = "boots",
	-- v0.25.3 pixel pack additions
	["💨"] = "dash", ["🔥"] = "flame", ["🌙"] = "calm", ["🖥️"] = "graphics", ["🔊"] = "audio", ["🤖"] = "autobattle", ["⌨️"] = "keyboard",
	["🛠️"] = "developer", ["🪟"] = "interface", ["💰"] = "coin", ["🧪"] = "potion", ["🏅"] = "merit", ["🗡️"] = "sword", ["🧢"] = "hat",
	["🎩"] = "hat", ["🪝"] = "bait", ["🧱"] = "ore", ["🔩"] = "rivet", ["📡"] = "compass", ["🐚"] = "crabshell",
}
function UI.IconId(icon)
	if type(icon) ~= "string" or icon == "" then
		return nil
	end
	if string.sub(icon, 1, 13) == "rbxassetid://" then
		return icon
	end
	return Icons[EMOJI_ICON[icon] or icon]
end

-- icon name for an item definition (Config/Items)
local ITEM_ICON = {
	MeatOnBone = "meat_s", RoastShank = "meat_m", BigFeast = "meat_l", TangerineJuice = "grog_s", SeaGrog = "grog_m", CaptainsKeg = "grog_l", RepairKit = "repairkit", PatchPlanks = "wood", CarpenterHammer = "hammer", Bandage = "medkit", Antidote = "potion", RefineGuard = "charm",
	RawMeat = "meat", FreshFish = "fish", Tangerine = "juice", Spice = "flame", GrilledFish = "meat_s", FishStew = "potion", PepperSkewer = "meat_m", LeviathanFeast = "meat_l",
	CaptainsLog = "book", SeaEgg = "egg", GoldenEgg = "golden_egg", SeaBait = "bait", Wood = "wood", TreasureWood = "wood_gold",
	SailCloth = "cloth", SteelOre = "ore", TidecoreShard = "shard", PureTidecore = "shard_pure",
	TreasureMap = "map", SeaChartPiece = "map", FirstSeaChart = "map", WantedPoster = "poster", MarineBadge = "badge", CompassCharm = "charm",
	TangerinePin = "charm", SharkToothNecklace = "charm",
	Ammo_Musket = "musket_ball", -- v0.25.112 (owner): the lead block ball you fire
	-- v0.25.3: monster materials get their own pixel icons
	CrabShell = "crabshell", MonkeyFur = "monkeyfur", TigerPelt = "tigerpelt", BoarTusk = "boartusk", ClownPaint = "clownpaint",
	CatClaw = "catclaw", ArmorRivet = "rivet", SharkfolkFin = "sharkfin", IronIngot = "ingot", Gunpowder = "gunpowder",
	LeviathanScale = "scale", SeaCompass = "compass", RowanCompass = "compass", EchoConch = "crabshell", SeastoneBracer = "charm", SeastoneShackle = "charm",
	GullFeather = "gull_feather", CutPurse = "cut_purse", RustyShackle = "rusty_shackle", RelicShard = "relic_shard", -- R5 0.1.28
	TideRune = "tide_rune", -- R4 0.1.55
	SeastoneShard = "relic_shard", -- 0.1.238 F5a-2 (stand-in until its own icon is rendered)
	SeastoneCuffs = "seastone_cuffs", -- F5b
	StripedFang = "striped_fang", -- 0.1.108 (was the ore fallback)
}
local WEAPON_ICON = { Sword = "sword", Knuckles = "knuckles", Slingshot = "musket", Shoes = "boots", StormBaton = "staff", MedKit = "medkit", Hammer = "hammer", DualSword = "dual_swords", TriSword = "tri_swords" }
-- 0.1.372 story names: the gun line is Usopp-style slingshots, so its type icon is the slingshot, not the musket
if require(ReplicatedStorage.Shared.Config.StoryNames).On then
	WEAPON_ICON.Slingshot = "slingshot"
end
local KIND_ICON = { Armor = "armor", Headgear = "hat", Accessory = "charm", Card = "card", Egg = "egg", Consumable = "potion", Material = "ore" }
function UI.ItemIconName(def)
	if not def then
		return nil
	end
	-- v0.25.36: worn pieces show themselves (tools/gen_acc_icons.py draws acc_<id> from Config/Accessories)
	if Icons["acc_" .. def.id] then
		return "acc_" .. def.id
	end
	if def.kind == "Card" and def.mtype and Icons["card_" .. def.mtype] then
		return "card_" .. def.mtype
	end
	-- 0.1.207 (owner): a Slingshot-line item that fires pellets (its name is no musket / gun) = a Y slingshot icon
	if def.weaponType == "Slingshot" and def.grade and Icons["w_Sling_" .. def.grade]
		and require(ReplicatedStorage.Shared.Config.Projectiles).Kind("Slingshot", def.name) == "Sling" then
		return "w_Sling_" .. def.grade
	end
	-- v0.25.97: every weapon grade has its own pixel icon (tools/gen_pixel_icons.py WEAPON_GRADE_ICONS)
	local wIcon = def.weaponType and def.grade and ("w_" .. def.weaponType .. "_" .. def.grade)
	if wIcon and Icons[wIcon] then
		return wIcon
	end
	return ITEM_ICON[def.id]
		or (def.cookedFrom and ITEM_ICON[def.cookedFrom]) -- Mastery v2: 2-3 star dishes look like their plain one
		or (def.fruit and ("fruit_" .. string.lower(def.fruit)))
		or (def.weaponType and WEAPON_ICON[def.weaponType])
		or KIND_ICON[def.kind]
end
function UI.ItemIconId(def)
	local name = UI.ItemIconName(def)
	return name and Icons[name] or nil
end

-- v0.25.14 (owner: voxel item previews): the pixel icon extruded into blocks (Config/IconVoxels, made by
-- tools/gen_icon_voxels.py) in a ViewportFrame, turning slowly. icon = icon name or emoji. nil when there is no data.
local IconVoxels = require(ReplicatedStorage.Shared.Config.IconVoxels)
function UI.VoxelIcon(parent, icon, size, props)
	local data = IconVoxels[EMOJI_ICON[icon] or icon]
	if not data then
		return nil
	end
	local vp = New("ViewportFrame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Ambient = Color3.fromRGB(110, 105, 135),
		LightColor = Color3.fromRGB(255, 248, 230), LightDirection = Vector3.new(0.6, -0.8, 0.7), Parent = parent })
	for k, v in pairs(props or {}) do
		vp[k] = v
	end
	local m = Instance.new("Model")
	local cols = {}
	for i, hex in ipairs(data.pal) do
		cols[i] = Color3.fromHex(hex)
	end
	local ALPHA = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ!#$%&()*+,/:;<=>?@[]^_`{|}~"
	for y, row in ipairs(data.rows) do
		local x, i = 0, 1
		while i <= #row do
			local ch = string.sub(row, i, i)
			i += 1
			local j = i
			while j <= #row and string.find(string.sub(row, j, j), "%d") do
				j += 1
			end
			local n = j > i and tonumber(string.sub(row, i, j - 1)) or 1
			i = j
			if ch ~= "." then
				local c = cols[string.find(ALPHA, ch, 1, true)]
				New("Part", { Anchored = true, Size = Vector3.new(n, 1, 2), Color = c, Material = Enum.Material.SmoothPlastic,
					CFrame = CFrame.new(-(x + n / 2 - 16), 16 - (y - 0.5), 0), Parent = m })
			end
			x += n
		end
	end
	m.Parent = vp
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 0, -62), Vector3.zero)
	cam.Parent = vp
	vp.CurrentCamera = cam
	local yaw = math.rad(-20)
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		if not vp.Parent then
			conn:Disconnect()
			return
		end
		yaw += dt * 0.8
		m:PivotTo(CFrame.Angles(0, math.sin(yaw) * 0.6, 0))
	end)
	return vp
end

-- An icon that is a rendered image when one exists, emoji text otherwise. Returns the GuiObject.
function UI.Icon(parent, icon, size, props)
	local id = UI.IconId(icon)
	local o
	if id then
		o = New("ImageLabel", { BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(size, size), Parent = parent })
	else
		o = UI.Text(parent, icon or "", math.floor(size * 0.8), Color3.new(1, 1, 1), "Display", { Size = UDim2.fromOffset(size, size), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
	end
	if props then
		for k, v in pairs(props) do
			o[k] = v
		end
	end
	return o
end

-- Rounded square icon chip (gradient + outline), the building block of section headers and tabs
function UI.IconChip(parent, icon, color, size)
	size = size or 34
	color = color or T.Accent
	-- v0.25.28: an icon tile like the reference sheet: dark tile tinted by the color, a rim in that color, and a soft
	-- aura of the same color behind the icon (the "each item glows" look)
	local chip = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(size, size), Parent = parent })
	UI.Corner(chip, math.floor(size * 0.3))
	UI.Gradient(chip, T.PanelTop:Lerp(color, 0.35), T.PanelDeep:Lerp(color, 0.15), 90)
	-- 0.1.141: one thin rim in the chip's own color (was a black outline + a bevel ring)
	New("UIStroke", { Color = UI.Shade(color, 0.2), Thickness = 1.5, Transparency = 0.25, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = chip })
	local texOk, texCfg = pcall(require, ReplicatedStorage.Shared.Config.Textures)
	if texOk and texCfg.glow then
		New("ImageLabel", { Name = "Aura", BackgroundTransparency = 1, Image = texCfg.glow, ImageColor3 = UI.Shade(color, 0.35), ImageTransparency = 0.35, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.25, 1.25), ZIndex = chip.ZIndex, Parent = chip })
	end
	if UI.IconId(icon) then
		-- rendered icons pop slightly out of the chip (Anime Vanguards style)
		UI.Icon(chip, icon, math.floor(size * 1.12), { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.47), ZIndex = (chip.ZIndex or 1) + 1 })
	else
		UI.Text(chip, icon or "", math.floor(size * 0.62), Color3.new(1, 1, 1), "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
	end
	return chip
end

-- 3D model from ReplicatedStorage.Assets.<folder>.<key> (Blender models loaded by the server's AssetService) in a
-- ViewportFrame, slowly turning (Anime Vanguards style inventory). Returns nil when that model is not loaded, so
-- callers fall back to the 2D icon.
function UI.ModelAsset(folder, key)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local f = assets and assets:FindFirstChild(folder)
	return f and f:FindFirstChild(key)
end

-- v0.25.94 (owner: Street Fist looked like a boxing glove; Brawlers fight bare-fisted): a clenched bare fist with
-- tape wraps, built from blocks (knuckles face -Z = the camera in ModelViewOf).
function UI.FistModel()
	local m = Instance.new("Model")
	local SKIN, WRAP, TAPE = Color3.fromRGB(232, 176, 128), Color3.fromRGB(244, 240, 228), Color3.fromRGB(206, 52, 52)
	local function b(sx, sy, sz, x, y, z, c)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CastShadow = true, false, false
		p.Material = Enum.Material.SmoothPlastic
		p.Size, p.CFrame, p.Color = Vector3.new(sx, sy, sz), CFrame.new(x, y, z), c
		p.Parent = m
	end
	b(1.0, 0.9, 0.9, 0, 0.05, 0.15, SKIN) -- back of the hand
	for i, x in ipairs({ -0.375, -0.125, 0.125, 0.375 }) do
		local c = i % 2 == 0 and SKIN or SKIN:Lerp(Color3.new(0, 0, 0), 0.08)
		b(0.24, 0.62, 0.34, x, -0.02, -0.4, c) -- curled fingers
		b(0.22, 0.16, 0.2, x, 0.3, -0.47, SKIN:Lerp(Color3.new(1, 1, 1), 0.12)) -- knuckle bumps
	end
	b(1.04, 0.16, 0.38, 0, 0.12, -0.42, WRAP) -- tape across the knuckles
	b(0.26, 0.32, 0.42, -0.52, -0.16, -0.22, SKIN) -- thumb base
	b(0.52, 0.22, 0.26, -0.16, -0.26, -0.62, SKIN) -- thumb across the fingers
	b(1.06, 0.3, 0.96, 0, 0.05, 0.22, WRAP) -- wrap around the palm
	b(0.8, 0.8, 0.5, 0, 0, 0.82, WRAP) -- wrist wrap
	b(0.84, 0.84, 0.09, 0, 0, 0.7, TAPE)
	b(0.84, 0.84, 0.09, 0, 0, 0.96, TAPE)
	b(0.68, 0.68, 0.3, 0, 0, 1.2, SKIN) -- forearm
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	return m
end

function UI.ModelView(parent, folder, key, size, spin, props)
	if folder == "Weapons" and key == "Knuckles" then
		return UI.ModelViewOf(parent, UI.FistModel(), size, spin, props)
	end
	if folder == "Weapons" and key == "Shoes" then
		return nil -- v0.25.97: Leg Style is bare legs (no boot mesh): callers fall back to the w_Shoes_<grade> voxel icon
	end
	local src = UI.ModelAsset(folder, key)
	if not src then
		return nil
	end
	local m = src:Clone()
	if folder == "Pets" then
		UI.TintPet(m, string.match(key, "^(%w+)_"), nil) -- species default palette (Index, gallery)
	end
	return UI.ModelViewOf(parent, m, size, spin, props)
end

-- pets v3: palette slot meshes (attribute Slot, set by AssetService) take the pet's palette colour
function UI.TintPet(m, speciesId, pal)
	local PetsCfg = require(ReplicatedStorage.Shared.Config.Pets)
	local cols = PetsCfg.PaletteColors(speciesId or "", pal)
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			local keep, name = PetsCfg.LookPart(p.Name, pal) -- Duck: only the rolled hat / neckwear / face
			if not keep then
				p:Destroy()
			else
				p.Name = name
				local s = p:GetAttribute("Slot")
				if s and cols[s] then
					p.Color = cols[s]
				end
			end
		end
	end
end

-- one owned pet (its stage + rolled palette), spinning
function UI.PetView(parent, pet, size, spin, props)
	local src = UI.ModelAsset("Pets", (pet.species or "") .. "_" .. (pet.stage or 1))
	if not src then
		return nil
	end
	local m = src:Clone()
	UI.TintPet(m, pet.species, pet.pal)
	return UI.ModelViewOf(parent, m, size, spin, props)
end

-- v0.25.98 (owner: every grade looked the same): weapon previews = the grade's own voxel icon (w_<Type>_<Grade>),
-- the shared Wep_ mesh only when a weapon has no grade icon
function UI.WeaponView(parent, def, size, spin, props)
	-- v0.25.104: swords are real block models (Shared/Modules/BladeModel), framed on a diagonal
	if def.blade then
		return UI.ModelViewOf(parent, require(ReplicatedStorage.Shared.Modules.BladeModel).Build(def.blade, "preview"), size, spin, props)
	end
	local icon = def.weaponType and def.grade and ("w_" .. def.weaponType .. "_" .. def.grade)
	return (icon and UI.VoxelIcon(parent, icon, size, props))
		or (def.weaponType and UI.ModelView(parent, "Weapons", def.weaponType, size, spin, props))
end

-- v0.25.36: a worn accessory as 3D blocks on a plain stand (same blocks as on the character), spinning
function UI.AccessoryView(parent, id, size, props)
	local Accessory = require(ReplicatedStorage.Shared.Modules.Accessory)
	local VC = require(ReplicatedStorage.Shared.Modules.VoxelChar)
	if not Accessory.Has(id) then
		return nil
	end
	local m = Instance.new("Model")
	local used = {}
	local function block(sz, cf, color, material)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = sz
		p.CFrame = cf
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Parent = m
	end
	local function limbOf(limb)
		used[limb] = true
		if limb == "Head" then
			local r = VC.Rest.Head
			return CFrame.new(r[2] + Vector3.new(0, (VC.HEAD - r[1].Y) / 2, 0)), Vector3.new(VC.HEAD, VC.HEAD, VC.HEAD)
		end
		local r = VC.Rest[limb]
		return r and CFrame.new(r[2]), r and r[1]
	end
	Accessory.Build(id, limbOf, function(sz, cf, color, material)
		block(sz, cf, color, material)
	end)
	for limb in pairs(used) do
		local cf, sz = limbOf(limb)
		if cf then
			block(sz * 0.98, cf, limb == "Head" and Color3.fromRGB(222, 200, 178) or Color3.fromRGB(120, 126, 146))
		end
	end
	local cf = m:GetBoundingBox()
	m.WorldPivot = CFrame.new(cf.Position)
	return UI.ModelViewOf(parent, m, size, 0.8, props)
end

-- v0.25.90: a monster as players see it in the world: humanoid ones are voxel characters (Config/MonsterLooks, the
-- same look + accessories + held weapon ModelFactory.VoxelMonster builds on the server), others the Assets mesh.
function UI.MonsterModel(id)
	local MonsterLooks = require(ReplicatedStorage.Shared.Config.MonsterLooks)
	local look = MonsterLooks.Look(id or "")
	if not look then
		local src = UI.ModelAsset("Monsters", id or "")
		return src and src:Clone()
	end
	-- boss model kits (Config/BossModels) once AssetService has loaded them
	local BossKit = require(ReplicatedStorage.Shared.Modules.BossKit)
	local kit = BossKit.Kit(id)
	local kitted = kit and BossKit.Preview(kit)
	if kitted then
		kitted.WorldPivot = CFrame.new((kitted:GetBoundingBox()).Position)
		return kitted
	end
	local VC = require(ReplicatedStorage.Shared.Modules.VoxelChar)
	local Accessory = require(ReplicatedStorage.Shared.Modules.Accessory)
	local race, variant = MonsterLooks.Race(id)
	local m = VC.Preview(look, race, variant)
	local function limbOf(limb)
		local r = VC.Rest[limb == "Head" and "Head" or limb]
		if not r then
			return nil
		end
		if limb == "Head" then
			return CFrame.new(r[2] + Vector3.new(0, (VC.HEAD - r[1].Y) / 2, 0)), Vector3.new(VC.HEAD, VC.HEAD, VC.HEAD)
		end
		return CFrame.new(r[2]), r[1]
	end
	local e = MonsterLooks.ById[id]
	local list = table.clone(e.acc or {})
	if e.held then
		table.insert(list, e.held)
	end
	for _, a in ipairs(list) do
		Accessory.Build(a, limbOf, function(sz, cf, color, material)
			New("Part", { Anchored = true, Size = sz, CFrame = cf, Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = m })
		end)
	end
	m.WorldPivot = CFrame.new((m:GetBoundingBox()).Position)
	return m
end
function UI.MonsterView(parent, id, size, spin, props)
	local m = UI.MonsterModel(id)
	return m and UI.ModelViewOf(parent, m, size, spin, props)
end

function UI.ModelViewOf(parent, m, size, spin, props)
	local vp = New("ViewportFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Ambient = Color3.fromRGB(170, 170, 190),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(-0.6, -1, -0.8),
		Parent = parent,
	})
	for k, v in pairs(props or {}) do
		vp[k] = v
	end
	m:PivotTo(CFrame.new())
	m.Parent = vp
	local box, ext = m:GetBoundingBox()
	local mid = CFrame.new(-box.Position) -- v0.25.126 (owner): spin around the middle (blades pivot at the grip)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	local dist = math.max(ext.X, ext.Y, ext.Z) * 0.62 / math.tan(math.rad(15))
	cam.CFrame = CFrame.lookAt(Vector3.new(0, ext.Y * 0.12, -dist), Vector3.zero)
	cam.Parent = vp
	vp.CurrentCamera = cam
	local yaw = math.rad(-25)
	m:PivotTo(CFrame.Angles(0, yaw, 0) * mid)
	if spin ~= false then
		local conn
		conn = RunService.RenderStepped:Connect(function(dt)
			if not vp.Parent then
				conn:Disconnect()
				return
			end
			yaw += dt * (tonumber(spin) or 0.8)
			m:PivotTo(CFrame.Angles(0, yaw, 0) * mid)
		end)
	end
	return vp
end

-- ===== 3D item models (0.1.373-remake, owner: "เรื่องของใน Inventory ไม่อยากได้เป็น Icon แล้ว อยากได้เป็นโมเดลเลย
-- ... ให้ของค่อยๆหมุน") =====
-- UI.ItemModel(def): a fresh copy of the item's model from ReplicatedStorage.ItemModels/<item id>. A model the owner
-- puts in that folder in Studio wins; otherwise the client builds one once (Shared/Modules/ItemModels; fruits = the
-- Assets.Fruits meshes) and keeps it there for the next cell.
-- UI.ItemModelView(parent, def, size, opts): a ViewportFrame with its own Camera fitted to the model's box (centred,
-- 18 degrees from above), bright Ambient + a key light. ONE RenderStepped turns every live view: the camera orbits
-- and the light turns with it, so it reads as the item turning while no part moves (cheap with many cells).
-- Settings "Item Spin" (UI.ItemSpin): "All" = every visible cell turns (at most UI.ItemSpinMax at once), "Hover" =
-- only the cell under the pointer or the selected one (tap on phones). Views off screen, hidden, or scrolled out of
-- their list hold still (a ViewportFrame that does not change is not redrawn).
-- opts: host (the slot button: hover + its Selected attribute), inspect (the inspector: always turns, drag with mouse
-- or finger to rotate, it picks the auto spin up again 1.5 s after you let go), always (turns whatever the setting:
-- reveals, loot toasts), speed (rad/s), props (frame props)
UI.ItemSpin = "All"
UI.ItemSpinMax = 40
local ItemModelsMod = require(ReplicatedStorage.Shared.Modules.ItemModels)
local function itemModelFolder()
	local f = ReplicatedStorage:FindFirstChild("ItemModels")
	if not f then
		f = Instance.new("Folder")
		f.Name = "ItemModels"
		f.Parent = ReplicatedStorage
	end
	return f
end
function UI.ItemModel(def)
	if not def then
		return nil
	end
	local folder = itemModelFolder()
	local key = ItemModelsMod.Key(def)
	local src = folder:FindFirstChild(key)
	if not src then
		-- uploaded meshes first: fruits (Assets.Fruits) and weapons with their own model (def.model, e.g. Kabuto)
		local wantsAsset = def.kind == "Fruit" or def.model ~= nil
		local fruit = (def.kind == "Fruit" and def.fruit and UI.ModelAsset("Fruits", def.fruit)) or (def.model and UI.ModelAsset("Weapons", def.model))
		local ok, m = pcall(function()
			return fruit and fruit:Clone() or ItemModelsMod.Build(def)
		end)
		if not ok or not m then
			return nil
		end
		if wantsAsset and not fruit then
			return m -- (the mesh may still be loading: do not keep the voxel stand-in)
		end
		m.Name = key
		m.Parent = folder
		src = m
	end
	return src:Clone()
end

-- world-axis box of every visible block (the model's own pivot may be turned)
local function itemBox(m)
	local lo, hi = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 0.98 then
			local cf, h = p.CFrame, p.Size / 2
			for _, s in ipairs({ Vector3.new(-1, -1, -1), Vector3.new(1, -1, -1), Vector3.new(-1, 1, -1), Vector3.new(1, 1, -1), Vector3.new(-1, -1, 1), Vector3.new(1, -1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, 1, 1) }) do
				local w = cf * (h * s)
				lo = Vector3.new(math.min(lo.X, w.X), math.min(lo.Y, w.Y), math.min(lo.Z, w.Z))
				hi = Vector3.new(math.max(hi.X, w.X), math.max(hi.Y, w.Y), math.max(hi.Z, w.Z))
			end
		end
	end
	if lo.X > hi.X then
		return Vector3.zero, Vector3.one
	end
	return (lo + hi) / 2, hi - lo, lo, hi
end

-- is this frame really on screen? (visible chain, enabled gui, inside every clipping / scrolling ancestor)
local function viewOnScreen(vp)
	local ap, as = vp.AbsolutePosition, vp.AbsoluteSize
	if as.X < 2 or as.Y < 2 then
		return false
	end
	local node = vp
	while node do
		if node:IsA("LayerCollector") then
			if not node.Enabled then
				return false
			end
			break
		elseif node:IsA("GuiObject") then
			if not node.Visible then
				return false
			end
			if node ~= vp and (node.ClipsDescendants or node:IsA("ScrollingFrame")) then
				local p, s = node.AbsolutePosition, node.AbsoluteSize
				if ap.X + as.X < p.X or ap.Y + as.Y < p.Y or ap.X > p.X + s.X or ap.Y > p.Y + s.Y then
					return false
				end
			end
		end
		node = node.Parent
	end
	if not node then
		return false
	end
	local cam = workspace.CurrentCamera
	local vs = cam and cam.ViewportSize
	if vs and vs.X > 0 and node:IsA("ScreenGui") and (ap.X > vs.X or ap.Y > vs.Y or ap.X + as.X < 0 or ap.Y + as.Y < -80) then
		return false
	end
	return true
end

local itemViews = {} -- ViewportFrame -> state
local itemSpinConn
local TAU, ITEM_REST, ITEM_TILT = math.pi * 2, math.rad(-25), math.rad(18)
local ITEM_LIGHT = Vector3.new(0.6, -1, 0.7).Unit -- from the upper left, in front (camera at -Z)
local function stepItemViews(dt)
	local now = os.clock()
	local hoverOnly = UI.ItemSpin == "Hover"
	local budget = UI.ItemSpinMax
	for vp, s in pairs(itemViews) do
		if not vp.Parent then
			itemViews[vp] = nil
			continue
		end
		if now >= s.check then
			s.check = now + 0.3 + math.random() * 0.2
			local ok, on = pcall(viewOnScreen, vp) -- (the headless UI harness has no layout for some frames)
			s.vis = not ok or on
		end
		if s.vis then
			local active = s.inspect or s.always or s.hover or (s.host ~= nil and s.host:GetAttribute("Selected") == true)
			local want = active
			if not want and not hoverOnly and budget > 0 then
				want = true
				budget -= 1
			end
			if s.dragging or now < s.holdUntil then
				-- (held by the hand)
			elseif want then
				s.phase += dt * s.speed
				s.rest = false
				s.place()
			elseif not s.rest then -- ease back to the rest angle so a still cell shows its good side
				local period = s.sway and math.pi or TAU
				local target = math.floor(s.phase / period + 0.5) * period
				s.phase += (target - s.phase) * math.min(1, dt * 6)
				if math.abs(target - s.phase) < 0.01 then
					s.phase, s.rest = target, true
				end
				s.place()
			end
		end
	end
	if next(itemViews) == nil and itemSpinConn then
		itemSpinConn:Disconnect()
		itemSpinConn = nil
	end
end

function UI.ItemModelView(parent, def, size, opts)
	opts = opts or {}
	local m = UI.ItemModel(def)
	if not m then
		return nil
	end
	local vp = New("ViewportFrame", {
		Name = "ItemModel",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Ambient = Color3.fromRGB(205, 202, 215), -- owner: bright, so the colours read
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = ITEM_LIGHT,
		Parent = parent,
	})
	for k, v in pairs(opts.props or {}) do
		vp[k] = v
	end
	m.Parent = vp
	local center, ext = itemBox(m)
	-- fit: the widest the model gets while it turns (its radius round the Y axis) and its height seen from above
	local rh = 0
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 0.98 then
			local pp = p.CFrame.Position
			local d = Vector2.new(pp.X - center.X, pp.Z - center.Z).Magnitude + p.Size.Magnitude / 2
			rh = math.max(rh, d)
		end
	end
	rh = math.min(rh, math.sqrt(ext.X * ext.X + ext.Z * ext.Z) / 2)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.Parent = vp
	vp.CurrentCamera = cam
	local fill = opts.inspect and 0.8 or 0.86
	local s = { host = opts.host, inspect = opts.inspect, always = opts.always, speed = opts.speed or (opts.inspect and 0.7 or 0.9), phase = 0, drag = 0,
		pitch = ITEM_TILT, check = 0, vis = true, holdUntil = 0, sway = m:GetAttribute("Spin") == "sway", rest = false }
	function s.place()
		local t = s.pitch
		local half = math.max(rh, (ext.Y / 2) * math.cos(t) + rh * math.sin(t))
		local dist = half / (math.tan(math.rad(15)) * fill) + rh * 0.5
		local yaw = (s.sway and math.sin(s.phase) * 0.75 or s.phase) + s.drag - ITEM_REST
		local rot = CFrame.Angles(0, yaw, 0)
		local pos = center + rot:VectorToWorldSpace(Vector3.new(0, math.sin(t), -math.cos(t)) * dist)
		cam.CFrame = CFrame.lookAt(pos, center)
		vp.LightDirection = rot:VectorToWorldSpace(ITEM_LIGHT)
	end
	s.place()
	itemViews[vp] = s
	if not itemSpinConn then
		itemSpinConn = RunService.RenderStepped:Connect(stepItemViews)
	end
	if opts.host then
		opts.host.MouseEnter:Connect(function()
			s.hover = true
		end)
		opts.host.MouseLeave:Connect(function()
			s.hover = false
		end)
	end
	if opts.inspect then
		-- drag to rotate (mouse or finger): left / right turns it, up / down tips it. pcall: the headless harness has
		-- no input events
		vp.Active = true
		local last
		pcall(function()
			vp.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					s.dragging, last = true, input.Position
				end
			end)
			local c1 = UserInputService.InputChanged:Connect(function(input)
				if s.dragging and last and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
					local d = input.Position - last
					last = input.Position
					s.drag -= d.X * 0.012
					s.pitch = math.clamp(s.pitch + d.Y * 0.008, math.rad(-35), math.rad(75))
					s.place()
				end
			end)
			local c2 = UserInputService.InputEnded:Connect(function(input)
				if s.dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
					s.dragging = false
					s.holdUntil = os.clock() + 1.5
				end
			end)
			vp.Destroying:Connect(function()
				c1:Disconnect()
				c2:Disconnect()
			end)
		end)
	end
	return vp
end

-- the item as its turning 3D model, or its 2D icon when it has none; props are set on whichever comes back
function UI.ItemPicture(parent, def, size, props, opts)
	local o = table.clone(opts or {})
	o.props = props
	local v = def and UI.ItemModelView(parent, def, size, o)
	if v then
		return v
	end
	local id = def and UI.ItemIconId(def)
	if not id then
		return nil
	end
	local img = New("ImageLabel", { BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(size, size), Parent = parent })
	for k, val in pairs(props or {}) do
		img[k] = val
	end
	return img
end

-- v0.25.13 (owner: windows looked flat): a layer of pixel particles inside `frame`: little squares that drift up
-- and fade, plus 4-point twinkle stars. opts: float (rise + wrap), z (ZIndex, default frame.ZIndex), star (0..1 share
-- of stars). One throttled RenderStepped per layer, disconnected when the frame goes away.
-- v0.25.113 (owner reference: a halftone dot burst behind a portrait / combo counter, but in solid pixel squares):
-- an N x N grid of squares, big in the middle and shrinking outward, with a slow wave rolling out from the center.
-- Returns the holder and set(color). Fills its parent (size it with opts.size / opts.pos).
function UI.Halftone(parent, color, opts)
	opts = opts or {}
	local n = opts.cells or 9
	local holder = New("Frame", { Name = "Halftone", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = opts.pos or UDim2.fromScale(0.5, 0.5), Size = opts.size or UDim2.fromScale(1, 1), ZIndex = opts.z or parent.ZIndex, Parent = parent })
	local cells = {}
	local mid = (n + 1) / 2
	for x = 1, n do
		for y = 1, n do
			local d = math.sqrt((x - mid) ^ 2 + (y - mid) ^ 2) / mid -- 0 center .. ~1.4 corner
			if d <= 1.05 then
				local f = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale((x - 0.5) / n, (y - 0.5) / n), Size = UDim2.fromScale(0, 0), BorderSizePixel = 0, BackgroundColor3 = color, ZIndex = holder.ZIndex, Parent = holder })
				table.insert(cells, { f = f, d = d })
			end
		end
	end
	local acc, t = 0, 0
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		if not holder.Parent then
			conn:Disconnect()
			return
		end
		acc += dt
		if acc < 1 / 20 or not holder.Visible then
			return
		end
		t += acc
		acc = 0
		for _, c in ipairs(cells) do
			local k = math.clamp(1 - c.d * 0.85 + 0.22 * math.sin(t * 3 - c.d * 7), 0, 1)
			c.f.Size = UDim2.fromScale(0.8 * k / n, 0.8 * k / n)
		end
	end)
	return holder, function(c)
		for _, cell in ipairs(cells) do
			cell.f.BackgroundColor3 = c
		end
	end
end

function UI.Sparkles(frame, color, n, opts)
	opts = opts or {}
	color = color or Color3.new(1, 1, 1)
	local z = opts.z or frame.ZIndex
	local holder = New("Frame", { Name = "Sparkles", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, ZIndex = z, Parent = frame })
	local parts = {}
	local rnd = Random.new()
	-- v0.25.29 (owner): themed particles: opts.icons = pixel icon names that float up among the sparks (coins in the
	-- Bag, paws in Pets, skulls for Bosses...), opts.iconFrac = share of them, opts.iconColor = optional tint,
	-- opts.plus = plus signs instead of stars, opts.bubble = hollow rising bubbles (sea), opts.color2 = second spark color
	local iconIds = {}
	for _, nm in ipairs(opts.icons or {}) do
		local id = UI.IconId(nm)
		if id then
			table.insert(iconIds, id)
		end
	end
	for i = 1, n do
		local isIcon = #iconIds > 0 and rnd:NextNumber() < (opts.iconFrac or 0.5)
		local star = not isIcon and rnd:NextNumber() < (opts.star or 0.35)
		local sz = isIcon and rnd:NextInteger(opts.iconMin or 12, opts.iconMax or 18) or (star and rnd:NextInteger(9, 16) or rnd:NextInteger(4, 7))
		local p = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(rnd:NextNumber(), rnd:NextNumber()), Size = UDim2.fromOffset(sz, sz), ZIndex = z, Parent = holder })
		local bits = {}
		local c = (opts.color2 and rnd:NextNumber() < 0.5) and opts.color2 or color
		if isIcon then
			local img = New("ImageLabel", { BackgroundTransparency = 1, Image = iconIds[rnd:NextInteger(1, #iconIds)], ImageColor3 = opts.iconColor or Color3.new(1, 1, 1), ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromScale(1, 1), Rotation = rnd:NextInteger(-15, 15), ZIndex = z, Parent = p })
			table.insert(bits, img)
		elseif star and opts.plus then
			table.insert(bits, New("Frame", { BorderSizePixel = 0, BackgroundColor3 = c, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 3, 1, 0), ZIndex = z, Parent = p }))
			table.insert(bits, New("Frame", { BorderSizePixel = 0, BackgroundColor3 = c, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 3), ZIndex = z, Parent = p }))
		elseif opts.bubble and not star then
			local bub = New("Frame", { BackgroundColor3 = c, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = p })
			UI.Stroke(bub, c, 1.5)
			p.Size = UDim2.fromOffset(sz + 3, sz + 3)
			table.insert(bits, bub:FindFirstChildOfClass("UIStroke"))
		elseif star then
			table.insert(bits, New("Frame", { BorderSizePixel = 0, BackgroundColor3 = c, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 2, 1, 0), ZIndex = z, Parent = p }))
			table.insert(bits, New("Frame", { BorderSizePixel = 0, BackgroundColor3 = c, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 2), ZIndex = z, Parent = p }))
		else
			table.insert(bits, New("Frame", { BorderSizePixel = 0, BackgroundColor3 = c, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = p }))
		end
		parts[i] = { f = p, bits = bits, ph = rnd:NextNumber(0, 6.28), sp = rnd:NextNumber(1.2, 3), vy = opts.float and rnd:NextNumber(0.015, 0.05) or 0, max = rnd:NextNumber(0.5, 0.95) * (opts.alpha or 1) } -- opts.alpha (0.1.141): fainter motes
	end
	local acc, t = 0, 0
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		if not holder.Parent then
			conn:Disconnect()
			return
		end
		acc += dt
		if acc < 1 / 30 then
			return
		end
		t += acc
		local step = acc
		acc = 0
		for _, q in ipairs(parts) do
			local tw = (math.sin(t * q.sp + q.ph) + 1) / 2
			for _, b in ipairs(q.bits) do
				if b:IsA("ImageLabel") then
					b.ImageTransparency = 1 - tw * q.max
				elseif b:IsA("UIStroke") then
					b.Transparency = 1 - tw * q.max
				else
					b.BackgroundTransparency = 1 - tw * q.max
				end
			end
			if q.vy > 0 then
				local pos = q.f.Position
				local y = pos.Y.Scale - q.vy * step
				if y < -0.05 then
					q.f.Position = UDim2.fromScale(rnd:NextNumber(), 1.05)
				else
					q.f.Position = UDim2.fromScale(pos.X.Scale, y)
				end
			end
		end
	end)
	return holder
end

-- v0.25.12 (owner): voxel eggs (Sea Egg / Golden Egg) built from blocks in a ViewportFrame, slowly turning.
-- Returns the frame and setTilt(radians) for hatch wobbles.
local EGG_LOOK = {
	SeaEgg = { base = Color3.fromRGB(245, 236, 212), spot = Color3.fromRGB(70, 170, 230), shine = Color3.fromRGB(255, 255, 255) },
	GoldenEgg = { base = Color3.fromRGB(255, 188, 50), spot = Color3.fromRGB(255, 240, 160), shine = Color3.fromRGB(255, 255, 220), sparkle = true,
		band = Color3.fromRGB(196, 112, 30), jewels = { Color3.fromRGB(255, 70, 90), Color3.fromRGB(80, 200, 255), Color3.fromRGB(120, 255, 140) } },
}
function UI.VoxelEgg(parent, eggId, size, props)
	local look = EGG_LOOK[eggId] or EGG_LOOK.SeaEgg
	-- v0.25.13 (owner: "flat, only colors"): low ambient + strong key light so faces shade, per-block tone jitter,
	-- a bright highlight patch top-left, darker belly, neon glints on the golden egg; only surface blocks are built
	local vp = New("ViewportFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Ambient = Color3.fromRGB(95, 90, 120),
		LightColor = Color3.fromRGB(255, 245, 225),
		LightDirection = Vector3.new(0.7, -0.9, 0.6),
		Parent = parent,
	})
	for k, v in pairs(props or {}) do
		vp[k] = v
	end
	local m = Instance.new("Model")
	local R, H = 5, 13 -- grid: 10 wide, 13 tall
	local function inside(x, y, z)
		if x < 0 or z < 0 or y < 0 or x >= 2 * R or z >= 2 * R or y >= H then
			return false
		end
		local t = (y + 0.5) / H * 2 - 1 -- -1 bottom .. 1 top
		local r = R * math.sqrt(math.max(0, 1 - t * t)) * (1 - 0.16 * t) + 0.35
		local dx, dz = x + 0.5 - R, z + 0.5 - R
		return dx * dx + dz * dz <= r * r
	end
	local function hash(x, y, z, k)
		local h = math.sin(x * 12.9898 + y * 78.233 + z * 37.719 + k) * 43758.5453
		return h - math.floor(h)
	end
	local function colorAt(x, y, z)
		-- spots are 2x2x2 blobs; the golden egg gets a darker band set with neon jewels
		if look.band and (y == 5 or y == 6) then
			if y == 5 and (x + z) % 4 == 0 then
				return look.jewels[(x + z) % 3 + 1], true
			end
			return look.band, false
		end
		local c = hash(math.floor(x / 2), math.floor(y / 2), math.floor(z / 2), 0) > 0.72 and look.spot or look.base
		local shade = 0.78 + 0.3 * (y / H) + (hash(x, y, z, 7) - 0.5) * 0.12
		-- highlight patch on the upper front-left
		if y >= H * 0.62 and y <= H * 0.85 and x >= R + 1 and z <= 2 then
			return c:Lerp(look.shine, 0.55), false
		end
		if look.sparkle and hash(x, y, z, 3) > 0.93 then
			return look.shine, true
		end
		return Color3.new(math.min(1, c.R * shade), math.min(1, c.G * shade), math.min(1, c.B * shade)), false
	end
	for y = 0, H - 1 do
		for z = 0, 2 * R - 1 do
			for x = 0, 2 * R - 1 do
				local surface = inside(x, y, z) and not (inside(x + 1, y, z) and inside(x - 1, y, z) and inside(x, y + 1, z)
					and inside(x, y - 1, z) and inside(x, y, z + 1) and inside(x, y, z - 1))
				if surface then
					local c, glint = colorAt(x, y, z)
					New("Part", { Anchored = true, Size = Vector3.new(1.01, 1.01, 1.01), Color = c,
						Material = glint and Enum.Material.Neon or Enum.Material.SmoothPlastic, CFrame = CFrame.new(x + 0.5 - R, y - H / 2 + 0.5, z + 0.5 - R), Parent = m })
				end
			end
		end
	end
	-- twinkling pixel sparkles over the egg
	UI.Sparkles(vp, look.shine, 7, { star = 0.7 })
	m.Parent = vp
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 2, -H * 0.62 / math.tan(math.rad(15))), Vector3.zero)
	cam.Parent = vp
	vp.CurrentCamera = cam
	local yaw, tilt = 0, 0
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		if not vp.Parent then
			conn:Disconnect()
			return
		end
		yaw += dt * 0.7
		m:PivotTo(CFrame.new(0, -H / 2, 0) * CFrame.Angles(0, 0, tilt) * CFrame.new(0, H / 2, 0) * CFrame.Angles(0, yaw, 0))
	end)
	return vp, function(a)
		tilt = a
	end
end

-- Your own character in a ViewportFrame (Bag / Stats): a still copy of the avatar holding the weapon you have equipped
-- (weaponType -> Assets.Weapons model in the right hand). Drag left/right to turn it. Returns the frame and refresh(weaponType).
-- opts (v0.25.39, Job Master): zoom = mouse wheel zooms; water = a true mirror reflection under the feet + ripple
-- rings, lit in the color passed to refresh(weaponType, tint); shiftX = put the statue that far left (-) / right (+)
-- of the viewport's center (fraction of its width); onFrame(horizon) = the water line, fraction of the height
function UI.CharacterView(parent, props, opts)
	opts = opts or {}
	local vp = New("ViewportFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(175, 175, 195),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(-0.5, -0.8, -1),
		Parent = parent,
	})
	for k, v in pairs(props or {}) do
		vp[k] = v
	end
	local world = New("WorldModel", { Parent = vp })
	local cam = Instance.new("Camera")
	cam.FieldOfView = 26
	cam.Parent = vp
	vp.CurrentCamera = cam
	local yaw = math.rad(-18) -- face the camera (it sits on the -Z side), turned a little for a 3/4 look
	local model, mirror, mirrorPairs, feetY
	local zoom, frameCF, frameExt = opts.zoomStart or 1, nil, nil
	local function frameCam()
		if not frameCF then
			return
		end
		local tan = math.tan(math.rad(13))
		local dist = frameExt.Y * 0.62 / tan * zoom
		local aspect = 1.8
		pcall(function()
			aspect = vp.AbsoluteSize.X / math.max(1, vp.AbsoluteSize.Y)
		end)
		-- the camera looks along +Z, so screen right is world -X: shifting the aim right moves the statue left
		-- shiftY (> 0) lifts the statue: aim lower by that share of the view height
		local side = Vector3.new((opts.shiftX or 0) * 2 * dist * tan * aspect, -(opts.shiftY or 0) * 2 * dist * tan, 0)
		local target = frameCF.Position + side
		cam.CFrame = CFrame.lookAt(target + Vector3.new(0, frameExt.Y * 0.04, -dist), target)
		if opts.onFrame then
			-- the horizon of a flat sea sits at eye height: a little above the middle (the camera looks slightly down)
			opts.onFrame(0.5 - (frameExt.Y * 0.04 / dist) / (2 * tan))
		end
	end
	-- a true mirror image (v0.25.40, owner: the flipped copy swapped left and right): every block reflected on its own
	-- across the water plane, rotation S*R*S with S = diag(1, -1, 1)
	local function reflect(cf)
		local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
		return CFrame.new(x, 2 * feetY - y, z, r00, -r01, r02, -r10, r11, -r12, r20, -r21, r22)
	end
	local function place()
		if model then
			model:PivotTo(CFrame.Angles(0, yaw, 0))
		end
		if mirrorPairs and feetY then
			for _, pr in ipairs(mirrorPairs) do
				pr[2].CFrame = reflect(pr[1].CFrame)
			end
		end
	end
	local lastType, watched, watchConns = nil, nil, {}
	local refresh
	-- v0.25.36 (owner: equip showed only after reopening the Bag): re-copy the statue as soon as worn pieces or the
	-- held fruit change on the real character
	local function watch(char)
		if watched == char then
			return
		end
		for _, c in ipairs(watchConns) do
			c:Disconnect()
		end
		watchConns, watched = {}, char
		local pending = false
		local function changed(child)
			if child:IsA("Model") and (child:GetAttribute("GVOutfit") or child.Name == "HeldFruit") and not pending and vp.Parent then
				pending = true
				task.delay(0.1, function()
					pending = false
					if vp.Parent then
						refresh(lastType)
					end
				end)
			end
		end
		table.insert(watchConns, char.ChildAdded:Connect(changed))
		table.insert(watchConns, char.ChildRemoved:Connect(changed))
		-- v0.25.104: another blade equipped -> the statue holds the new one
		table.insert(watchConns, char:GetAttributeChangedSignal("WeaponItem"):Connect(function()
			if vp.Parent then
				refresh(lastType)
			end
		end))
	end
	pcall(function()
		vp.Destroying:Connect(function()
			for _, c in ipairs(watchConns) do
				c:Disconnect()
			end
		end)
	end)
	local lastTint = opts.tint
	refresh = function(weaponType, tint)
		lastType = weaponType
		tint = tint or lastTint
		lastTint = tint
		if player.Character then
			pcall(watch, player.Character)
		end
		if model then
			model:Destroy()
			model = nil
		end
		local char = player.Character
		if not char then
			return
		end
		local was = char.Archivable
		char.Archivable = true
		local ok, copy = pcall(function()
			return char:Clone()
		end)
		char.Archivable = was
		if not ok or not copy then
			return
		end
		-- a still statue: no scripts, no physics, no live weapon models (we add the equipped one below)
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or (d:IsA("Model") and d:GetAttribute("GVWeapon")) then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		local hum = copy:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
		local root = copy:FindFirstChild("HumanoidRootPart")
		copy:PivotTo(CFrame.new())
		if root then
			copy.PrimaryPart = root
		end
		-- framed on the body alone (v0.25.39: weapons stick out differently, every class stood at another size)
		frameCF, frameExt = copy:GetBoundingBox()
		feetY = frameCF.Position.Y - frameExt.Y / 2
		-- the statue holds its weapon the way WeaponService draws it in a fight
		local A = CFrame.Angles
		local HOLD = {
			Sword = { { "RightHand", CFrame.new(0, -0.15, 0) * A(math.rad(-35), 0, 0) } },
			DualSword = { { "RightHand", CFrame.new(0, -0.15, 0) * A(math.rad(-35), 0, 0) }, { "LeftHand", CFrame.new(0, -0.15, 0) * A(math.rad(-35), 0, 0) } },
			TriSword = { { "RightHand", CFrame.new(0, -0.15, 0) * A(math.rad(-35), 0, 0) }, { "LeftHand", CFrame.new(0, -0.15, 0) * A(math.rad(-35), 0, 0) }, { "UpperTorso", CFrame.new(1.7, 1.3, 0.9) * A(0, 0, math.rad(-25)) * A(math.rad(90), 0, 0) } },
			Slingshot = { { "LeftHand", CFrame.new(0, -0.15, 0) } },
			MedKit = { { "RightHand", CFrame.new(0, -0.45, -0.1) } },
			Knuckles = {}, -- bare fists / bare legs
			Shoes = {},
			Fists = {},
		}
		-- 0.1.372 Santoryu: the statue bites the third blade too (WeaponService DRAWN.TriSword)
		local SN = require(ReplicatedStorage.Shared.Config.StoryNames)
		if SN.On and SN.SantoryuMouth then
			HOLD.TriSword[3] = { "Head", require(ReplicatedStorage.Shared.Config.SwordStyles).MouthGrip }
		end
		local tpl = weaponType and UI.ModelAsset("Weapons", weaponType)
		-- v0.25.104: hold the same blade the character carries (WeaponService sets WeaponItem)
		local heldDef = (weaponType == "Sword" or weaponType == "DualSword" or weaponType == "TriSword" or weaponType == "Hammer") and require(ReplicatedStorage.Shared.Modules.ItemDB).Get(char:GetAttribute("WeaponItem") or "")
		if heldDef and heldDef.blade then
			tpl = require(ReplicatedStorage.Shared.Modules.BladeModel).Build(heldDef.blade, "drawn")
		end
		-- 0.1.372: an item with its own model (Kabuto, Kuro Kabuto) is held instead of its type's model
		local ownDef = weaponType and require(ReplicatedStorage.Shared.Modules.ItemDB).Get(char:GetAttribute("WeaponItem") or "")
		local own = ownDef and ownDef.model and ownDef.weaponType == weaponType and UI.ModelAsset("Weapons", ownDef.model)
		if own then
			tpl = own
		end
		for _, h in ipairs(tpl and (HOLD[weaponType] or { { "RightHand", CFrame.new(0, -0.15, 0) } }) or {}) do
			local limb = copy:FindFirstChild(h[1])
			if limb then
				local w = tpl:Clone()
				w:PivotTo(limb.CFrame * h[2])
				w.Parent = copy
			end
		end
		copy.Parent = world
		model = copy
		if mirror then
			mirror:Destroy()
			mirror = nil
		end
		local oldWater = world:FindFirstChild("GVWater")
		if oldWater then
			oldWater:Destroy()
		end
		if opts.water then
			local c = tint or Color3.fromRGB(150, 120, 230)
			-- opts.plainLight (v0.25.68, Bag / Stats): the character keeps its own colors, only the water shows the tint
			if not opts.plainLight then
				vp.LightColor = c:Lerp(Color3.new(1, 1, 1), 0.45)
				vp.Ambient = c:Lerp(Color3.fromRGB(180, 180, 200), 0.55)
			end
			mirror = copy:Clone()
			mirrorPairs = {}
			local src, dst = copy:GetDescendants(), mirror:GetDescendants() -- a clone keeps the same order
			for i, d in ipairs(dst) do
				if d:IsA("BasePart") then
					d.Transparency = 1 - (1 - d.Transparency) * 0.42
					d.Color = d.Color:Lerp(c, 0.4)
					table.insert(mirrorPairs, { src[i], d })
				elseif d:IsA("Decal") then
					d.Transparency = 1 - (1 - d.Transparency) * 0.42
				end
			end
			mirror.Parent = world
			local water = Instance.new("Model")
			water.Name = "GVWater"
			-- ripples where the feet touch the water: rings of small white blocks (v0.25.41: a cylinder is a solid disc
			-- that washed the legs white). The water itself is drawn by the window behind the viewport.
			local RING_N = 22
			for i = 1, 2 do
				local ring = Instance.new("Model")
				ring.Name = "Ripple"
				ring:SetAttribute("Phase", (i - 1) * 0.5)
				for _ = 1, RING_N do
					local b = Instance.new("Part")
					b.Anchored = true
					b.Size = Vector3.new(0.35, 0.05, 0.35)
					b.Color = Color3.new(1, 1, 1)
					b.Material = Enum.Material.SmoothPlastic
					b.Parent = ring
				end
				ring.Parent = water
			end
			water.Parent = world
			local conn
			conn = RunService.RenderStepped:Connect(function()
				if not water.Parent then
					conn:Disconnect()
					return
				end
				for _, r in ipairs(water:GetChildren()) do
					local k = (os.clock() * 0.45 + r:GetAttribute("Phase")) % 1
					local rad = 1.2 + k * 3.2
					local blocks = r:GetChildren()
					for j, b in ipairs(blocks) do
						local a = j / #blocks * math.pi * 2
						b.CFrame = CFrame.new(math.cos(a) * rad, feetY + 0.02, math.sin(a) * rad) * CFrame.Angles(0, -a, 0)
						b.Transparency = 0.3 + k * 0.7
					end
				end
			end)
		else
			mirrorPairs = nil
		end
		frameCam()
		place()
	end
	pcall(function()
		vp:GetPropertyChangedSignal("AbsoluteSize"):Connect(frameCam)
	end)
	if opts.zoom then
		pcall(function()
			vp.InputChanged:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseWheel then
					zoom = math.clamp(zoom * (input.Position.Z > 0 and 0.9 or 1.1), 0.45, (opts.zoomStart or 1) * 1.4)
					frameCam()
				end
			end)
		end)
	end
	-- drag to turn: press on the statue, then follow the pointer anywhere (works with touch too; the viewport is
	-- Active so a drag does not also spin the camera). pcall: the headless UI harness has no input events.
	vp.Active = true
	local dragging, lastX = false, 0
	pcall(function()
		vp.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging, lastX = true, input.Position.X
			end
		end)
		local c1 = UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				yaw += (input.Position.X - lastX) * 0.012
				lastX = input.Position.X
				place()
			end
		end)
		local c2 = UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
		vp.Destroying:Connect(function()
			c1:Disconnect()
			c2:Disconnect()
		end)
	end)
	return vp, refresh
end

-- Section header: icon chip + display title + accent rule, with optional right-aligned info text.
-- Returns (frame, rightLabel)
function UI.Section(parent, icon, title, color, rightText)
	color = color or T.Gold
	local f = New("Frame", { Name = "Section", BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 40), Parent = parent })
	local chip = UI.IconChip(f, icon, color, 34)
	chip.Position = UDim2.fromOffset(0, 1)
	-- 0.1.141: heading = pixel caps in the section's color over a 1 px fading rule (was white + a 4 px bar)
	-- GUI v2 (0.1.305): white caps over a white fading rule (the icon keeps its colour)
	UI.Text(f, string.upper(title), 18, T.Text, "Display", { Position = UDim2.fromOffset(44, 4), Size = UDim2.new(1, -44, 0, 24), TextWrapped = false })
	local rule = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromOffset(44, 32), Size = UDim2.new(1, -44, 0, 1), Parent = f })
	New("UIGradient", { Color = ColorSequence.new(T.Line, T.Line), Transparency = NumberSequence.new(0.35, 1), Parent = rule })
	local right = UI.Text(f, rightText or "", 15, T.TextBody, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 6), Size = UDim2.new(0.5, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
	return f, right
end

-- Icon tab bar. tabs = { { id, icon, label, color? }, ... }. Width follows the label length so text never overflows.
function UI.TabBar(parent, tabs, current, onPick, height)
	height = height or 38
	local bar = New("Frame", { Name = "TabBar", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height + 6), Parent = parent })
	UI.List(bar, Enum.FillDirection.Horizontal, 6)
	local total = 6 * (#tabs - 1)
	for i, t in ipairs(tabs) do
		local on = t[1] == current
		-- v0.25.99 (labels were ~6 px on screen): bigger text; the pixel font is square, so a label is #text x size wide
		local tsz = math.max(9, math.floor(height * 0.42))
		local w = (t[2] ~= "" and 42 or 20) + utf8.len(t[3]) * tsz -- icon 30 + padding 8 + slack
		total += w
		-- 0.1.150 UI cleanup: the open tab is gold in every window (they each used their own loud color)
		-- GUI v2 (0.1.305): the open tab is the light one (primary) in every window, the others dark
		local btn, holder = UI.Button(bar, t[2] ~= "" and (t[2] .. " " .. t[3]) or t[3], on and "primary" or T.Grey, UDim2.fromOffset(w, height), function()
			onPick(t[1])
		end)
		holder.LayoutOrder = i
		UI.GuideTag(btn, "Tab:" .. tostring(t[1])) -- QuestGuide (0.1.394: the Shipwright's BUY A SHIP tab)
		btn.TextScaled = false
		btn.TextSize = tsz -- (pixel font: PixelUI.TEXT_SCALE, set after PixelUI ran)
		btn:SetAttribute("PxDone", true) -- (already final: PixelUI must not scale it again)
		if not on then
			btn.TextColor3 = T.TextMeta:Lerp(T.Text, 0.4)
		end
		-- 0.1.455: optional label colour t[5] (dark enough for the light open tab; lighter on the dark closed ones),
		-- e.g. the Echo Conch's red "Black Market" tab
		if typeof(t[5]) == "Color3" then
			btn.TextColor3 = on and t[5] or t[5]:Lerp(Color3.new(1, 1, 1), 0.35)
		end
	end
	-- v0.25.110 (owner: tabs ran off the panel): shrink the whole row to fit its parent's width
	local fit = New("UIScale", { Parent = bar })
	local function refit()
		pcall(function()
			local h = bar.Size.Y.Offset
			if h <= 0 or bar.AbsoluteSize.Y <= 0 then
				return
			end
			local s = bar.AbsoluteSize.Y / (h * fit.Scale) -- screen px per design px from the ancestors
			fit.Scale = math.clamp(parent.AbsoluteSize.X / (total * s), 0.5, 1)
		end)
	end
	pcall(function() -- (the Lune UI harness has no AbsoluteSize / Destroying)
		local conn = parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
		bar.Destroying:Connect(function()
			conn:Disconnect()
		end)
	end)
	task.defer(refit)
	return bar
end

-- 0.1.262 (owner: "pressing a button in a window jumps the list back to the top"): most panels clear and
-- rebuild their content after a click, which made a NEW ScrollingFrame at the top. A scroll destroyed less than
-- KEEP_FOR s ago at the same spot (parent path + size + optional key) hands its position to the new one, so a
-- re-render keeps your place; closing and reopening a window later still starts at the top.
local scrollMem = {} -- key -> { pos = Vector2, t = os.clock() }
local KEEP_FOR = 1.5

function UI.Scroll(parent, size, key)
	local sf = New("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = size or UDim2.new(1, 0, 1, 0),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = T.Line, -- GUI v2: a light grey bar (was gold)
		BorderSizePixel = 0,
		Parent = parent,
	})
	if not parent then
		return sf
	end
	local id = parent:GetFullName() .. "|" .. tostring(size or "full") .. "|" .. tostring(key or "")
	sf.Destroying:Connect(function()
		if sf.CanvasPosition.Magnitude > 0.5 then
			scrollMem[id] = { pos = sf.CanvasPosition, t = os.clock() }
		else
			scrollMem[id] = nil
		end
	end)
	local mem = scrollMem[id]
	if mem and os.clock() - mem.t < KEEP_FOR then
		scrollMem[id] = nil
		-- the canvas grows when the layout runs (AutomaticCanvasSize): set it now and again once it has grown
		local want = mem.pos
		local moved = false
		local function put()
			if not moved and sf.Parent then
				sf.CanvasPosition = want
			end
		end
		put()
		local c = sf:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(put)
		local u
		u = UserInputService.InputChanged:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.MouseWheel or io.UserInputType == Enum.UserInputType.Touch then
				moved = true -- the player scrolls themself: stop putting it back
			end
		end)
		task.defer(put)
		task.delay(0.6, function()
			put()
			c:Disconnect()
			u:Disconnect()
		end)
	end
	return sf
end

-- v0.25.29 (owner): menu tiles (HUD column + MENU window) wear their entry's own colors and particle theme:
-- it.bg = { top, bottom } gradient, it.fx = Sparkles options (+ color), it.stripes = pennant stripes (Guild)
function UI.DressMenuTile(tile, it, count)
	local fill = tile:FindFirstChild("Fill") or tile:FindFirstChildOfClass("UIGradient")
	if it.bg and fill then
		fill.Color = ColorSequence.new(it.bg[1], it.bg[2])
	end
	if it.stripes then
		for k = 0, 1 do
			New("Frame", { Name = "Pennant", BackgroundColor3 = it.stripes, BackgroundTransparency = 0.35, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.82 - k * 0.12, 0, 0.5, 0), Size = UDim2.new(0, 5, 1.6, 0), Rotation = 24, ZIndex = tile.ZIndex, Parent = tile })
		end
		tile.ClipsDescendants = true
	end
	local fx = it.fx or {}
	local opts = { float = true, star = fx.star or 0.45, icons = fx.icons, iconFrac = fx.iconFrac, iconColor = fx.iconColor, plus = fx.plus, bubble = fx.bubble, color2 = fx.color2, iconMin = fx.iconMin, iconMax = fx.iconMax }
	if fx.faction then
		local f = player:GetAttribute("Faction")
		opts.iconColor = f == "Marine" and T.Marine or (f == "Pirate" and T.Pirate or Color3.fromRGB(230, 230, 240))
	end
	return UI.Sparkles(tile, fx.color or Color3.new(1, 1, 1), count or 8, opts)
end

-- ===== Window =====
local blur = Lighting:FindFirstChild("UIBlur") or New("BlurEffect", { Name = "UIBlur", Size = 0, Parent = Lighting })
local dim = New("TextButton", { Name = "Dim", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 15, Parent = gui })
local openWindows = {}
local openCount = 0
-- 0.1.262 (owner: "with several windows open the newest one stands out, the ones behind look blurred"): windows
-- stack by the order they opened (win.seq). The top one sits at ZIndex 20 above a dark veil (19); older ones sit
-- under the veil (16..18), darkened. Clicking an older window brings it to the front again.
-- Esc closes only the top window (UI.CloseTop).
local stackSeq = 0
local veil = New("TextButton", { Name = "StackVeil", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(6, 8, 16), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 19, Parent = gui })
local function stackOrder()
	local list = {}
	for _, w in pairs(openWindows) do
		table.insert(list, w)
	end
	table.sort(list, function(a, b)
		return (a.seq or 0) < (b.seq or 0)
	end)
	return list
end
local function restack()
	local list = stackOrder()
	local n = #list
	for i, w in ipairs(list) do
		local top = i == n
		if w.frame and w.frame.Parent then
			w.frame.ZIndex = top and 20 or math.clamp(18 - (n - 1 - i), 16, 18)
		end
		Tilt.Order(w.id, i)
	end
	veil.Visible = n >= 2
	Tween(veil, 0.2, { BackgroundTransparency = n >= 2 and 0.45 or 1 })
end
veil.Activated:Connect(function()
	-- a click on a window behind the veil brings it to the front (the newest one under the pointer)
	local pt = UserInputService:GetMouseLocation()
	local list = stackOrder()
	for i = #list - 1, 1, -1 do
		local f = list[i].frame
		if f and f.Parent and Tilt.PointIn(f, pt) then -- (0.1.311: canvas space for tilted windows)
			stackSeq += 1
			list[i].seq = stackSeq
			restack()
			return
		end
	end
end)
-- 0.1.311: the veil lives in the main gui, which is off while a tilted window is open: a click on a tilted window
-- that is not the top one brings it to the front
UserInputService.InputBegan:Connect(function(io)
	if io.UserInputType ~= Enum.UserInputType.MouseButton1 or not Tilt.Any() then
		return
	end
	local f = Tilt.TopAt(UserInputService:GetMouseLocation())
	if not f then
		return
	end
	local list = stackOrder()
	for i = #list - 1, 1, -1 do
		if list[i].frame == f then
			stackSeq += 1
			list[i].seq = stackSeq
			restack()
			return
		end
	end
end)
local function refreshDim()
	openCount = 0
	for _ in pairs(openWindows) do
		openCount += 1
	end
	restack()
	dim.Visible = openCount > 0
	-- v0.25.2 (owner, phone): Roblox's jump button / thumbstick drew on top of open windows; windows are modal, so
	-- the touch controls hide while one is open
	local touch = gui.Parent and gui.Parent:FindFirstChild("TouchGui")
	if touch and touch:IsA("ScreenGui") then
		touch.Enabled = openCount == 0
	end
	-- v0.25.6 (owner): the in-game MENU button sat on top of window titles: gameplay only
	local menuGui = gui.Parent and gui.Parent:FindFirstChild("MenuButton")
	local menuBtn = menuGui and menuGui:FindFirstChildWhichIsA("GuiObject")
	if menuBtn then
		menuBtn.Visible = openCount == 0
	end
	Tween(dim, 0.2, { BackgroundTransparency = openCount > 0 and 0.55 or 1 })
	Tween(blur, 0.25, { Size = openCount > 0 and 10 or 0 })
end
-- the dim backdrop only blocks clicks: windows close with their red X (or Esc), never by a stray click (owner request)

-- (until 0.1.309 windows with opts.fullscreen opened full screen with a shrink button next to the X; GUI v2 phase D
-- dropped full screen: UI.FullPref stays only for old callers)
UI.FullPref = {}
-- a window never sticks out of the screen: offsets are capped to the visible canvas (small screens / Studio panes)
function UI.FitSize(size)
	local okSize, vp = pcall(function()
		return gui.AbsoluteSize
	end)
	if not okSize or not vp or vp.X < 10 then
		return size -- (headless UI harness: no layout sizes)
	end
	local sc = math.max(0.01, rootScale.Scale)
	local inset = 0
	pcall(function()
		inset = game:GetService("GuiService").TopbarInset.Max.Y
	end)
	-- (0.1.317: 64 = 32 px top + bottom: the title plaque / page tabs stick 20 px above the frame, the X 12 px)
	local maxW, maxH = vp.X / sc - 40, (vp.Y - inset) / sc - 64
	return UDim2.new(size.X.Scale, math.min(size.X.Offset, maxW), size.Y.Scale, math.min(size.Y.Offset, maxH))
end
-- 0.1.317 (S2 QA phone check: window tops, page tabs and the X sat in Roblox's top bar next to the chat button): a
-- window whose top would reach into GuiService.TopbarInset is centred in the space BELOW the inset instead
function UI.RestPos(frame)
	local okSize, vp = pcall(function()
		return gui.AbsoluteSize
	end)
	if not okSize or not vp or vp.X < 10 then
		return UDim2.fromScale(0.5, 0.53)
	end
	local sc = math.max(0.01, rootScale.Scale)
	local inset = 0
	pcall(function()
		inset = game:GetService("GuiService").TopbarInset.Max.Y
	end)
	local h = frame.Size.Y.Offset
	if 0.53 * vp.Y / sc - h / 2 >= inset / sc + 30 then
		return UDim2.fromScale(0.5, 0.53)
	end
	return UDim2.new(0.5, 0, 0.5, inset / (2 * sc))
end
-- 0.1.77 dark menu palette (GPO-style reference): charcoal panel, near-black edges, red OFF / green ON pills
-- 0.1.150 UI cleanup: the dark menu (Settings) wears the navy palette too (it was the only neutral-grey window)
-- GUI v2 (0.1.305): black / dark grey like every other window
local DARK = {
	panelTop = Color3.fromRGB(30, 30, 37), panel = Color3.fromRGB(20, 20, 25), edge = Color3.fromRGB(0, 0, 0), tab = Color3.fromRGB(34, 34, 42),
	line = Color3.fromRGB(110, 110, 124), text = Color3.fromRGB(240, 240, 246), soft = Color3.fromRGB(160, 162, 178), pill = Color3.fromRGB(11, 11, 14),
	on = Color3.fromRGB(58, 160, 84), off = Color3.fromRGB(150, 40, 52), track = Color3.fromRGB(90, 90, 104), knob = Color3.fromRGB(226, 226, 234),
	gold = Color3.fromRGB(255, 214, 100), x = Color3.fromRGB(120, 30, 38),
}
UI.Dark = DARK

function UI.Window(id, title, size, color, icon, opts)
	opts = opts or {}
	if openWindows[id] then
		openWindows[id]:Destroy()
	end
	color = (color or T.Accent):Lerp(T.Accent, 0.45)
	local frame = New("Frame", {
		Name = "Win_" .. id,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UI.FitSize(size or UDim2.fromOffset(560, 520)),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 20,
		Parent = gui,
	})
	UI.Corner(frame, 20)
	-- GUI v2 (0.1.305): the Cube frame: black edge 3 px, white line inside, near-black fill at 90 % (the world shows
	-- through a little); the old gold trim ring is gone (rim stays as an empty frame: full screen toggles it)
	New("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 1, 1)), Rotation = 90, Parent = frame })
	New("UIStroke", { Color = T.Edge, Thickness = 3, LineJoinMode = Enum.LineJoinMode.Round, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = frame })
	UI.CubeFrame(frame, { fill = T.Panel, alpha = 0.08, edge = 3, line = 1, lineT = 0.05 })
	local rim = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), Parent = frame, ZIndex = 20 })
	UI.Corner(rim, 18)
	local header = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = frame, ZIndex = 21 })
	-- the title plaque on the top border: its width is worked out from the text (the pixel font is ~1 em per letter)
	-- instead of AutomaticSize + UIPadding, so it is the same size everywhere (and in the offline renders)
	local TITLE_SIZE = 22
	local titleW = utf8.len(string.upper(title)) * math.floor(TITLE_SIZE * 0.88 + 0.5) + 6
	local tab = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.fromOffset(titleW + (icon and 58 or 0) + 40, 42), ZIndex = 22, Parent = header })
	UI.CubeFrame(tab, { fill = T.PanelDeep, alpha = 0, edge = 3, line = 1, lineT = 0.05 }) -- GUI v2: a solid cube plaque
	local titleLabel = New("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(icon and 66 or 20, 0),
		Size = UDim2.new(1, -(icon and 66 or 20) - 18, 1, 0),
		Text = string.upper(title),
		FontFace = F.Display,
		TextSize = TITLE_SIZE,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 23,
		Parent = tab,
	})
	New("UIStroke", { Color = T.Edge, Thickness = 2, Transparency = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = titleLabel })
	if icon then
		local chip = UI.IconChip(tab, icon, color:Lerp(T.Gold, 0.25), 44)
		chip.AnchorPoint = Vector2.new(0, 0.5)
		chip.Position = UDim2.new(0, 12, 0.5, 0)
		chip.ZIndex = 25
		for _, d in ipairs(chip:GetDescendants()) do
			if d:IsA("GuiObject") then
				d.ZIndex = 26
			end
		end
	end
	tab.ClipsDescendants = false
	-- X (and the full-screen button) live in one holder: we move the holder, never the buttons, because the hover
	-- "jump" (UI.Tactile) remembers a button's position and used to snap it back to its old place
	local ctrl = New("Frame", { Name = "WindowButtons", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 12, 0, -12), Size = UDim2.fromOffset(46, 46), ZIndex = 24, Parent = header })
	local close = New("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = Color3.fromRGB(120, 30, 38), -- GUI v2: a muted red cube (bright colour stays for bars / icons)
		Text = "X",
		FontFace = F.Display,
		TextSize = 28,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0,
		TextStrokeColor3 = T.Edge,
		AutoButtonColor = false,
		ZIndex = 24,
		Parent = ctrl,
	})
	UI.Corner(close, 8)
	UI.GuideTag(close, "WinClose", { GuideWin = id }) -- QuestGuide: "close this first" when another window is in the way
	UI.CubeFrame(close, { fill = false, edge = 2, line = 1, lineT = 0.3 })
	close.TextStrokeColor3 = Color3.new(0, 0, 0)
	UI.Tactile(close)
	if opts.dark then
		-- 0.1.77 (owner reference: GPO-style menus): a plain charcoal panel, a dark title tab on its top-left corner,
		-- no rivets / glows / sparkles. The controls that go with it: UI.DarkSection / DarkToggle / DarkSlider / DarkChoice
		frame.BackgroundColor3 = DARK.panel
		frame.BackgroundTransparency = 0.06
		rim.Visible, tab.Visible = false, false
		local dt = New("Frame", { Name = "DarkTitle", BackgroundColor3 = DARK.tab, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromOffset(-8, 10),
			Size = UDim2.fromOffset(#title * 22 + 70, 48), Rotation = -1.2, ZIndex = 22, Parent = header })
		UI.CubeFrame(dt, { fill = DARK.tab, alpha = 0, edge = 3 })
		New("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -16, 1, 0), Text = title, FontFace = F.Display, TextSize = 26,
			TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23, Parent = dt })
		close.BackgroundColor3 = DARK.x
	end
	-- GUI v2 (0.1.305): plain dark panels: the corner glows and floating motes of v0.25.13 are gone
	local body = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, opts.dark and 22 or 46), Size = UDim2.new(1, -32, 1, opts.dark and -38 or -60), Parent = frame, ZIndex = 21 })
	-- v0.25.36 (owner: full screen looked tiny): in full screen the body keeps the framed window's layout and is
	-- scaled up to fill the screen (fonts, tiles, buttons grow together)
	local bodyScale = New("UIScale", { Scale = 1, Parent = body })
	stackSeq += 1
	local win = { frame = frame, body = body, id = id, header = header, resized = Instance.new("BindableEvent"), seq = stackSeq }

	local windowSize = size or UDim2.fromOffset(560, 520)
	local restPos = UI.RestPos(frame)
	-- GUI v2 phase D (0.1.310, plan rule 4): no full-screen windows any more (opts.fullscreen is ignored: every window
	-- opens framed at its size, capped to the screen by UI.FitSize). Main menu windows tilt in 3D on PC (UI/Tilt).
	local tiltSide = Tilt.SideOf(id)
	if tiltSide and headless() then
		-- (harness: flat, at its side, with a marker tools/ui_render.luau turns into a CSS perspective)
		New("Folder", { Name = tiltSide == "left" and "TiltLeft" or "TiltRight", Parent = frame })
		local w = frame.Size.X.Offset
		restPos = tiltSide == "left" and UDim2.new(0, 20 + w / 2, 0.53, 0) or UDim2.new(1, -(20 + w / 2), 0.53, 0)
	elseif tiltSide then
		local rp = Tilt.Attach(id, frame, tiltSide, function()
			return rootScale.Scale
		end)
		if rp then
			restPos = rp
			win.tilted = tiltSide
		end
	elseif Tilt.Any() then
		frame.Parent = overGui -- (the HUD gui is hidden while a tilted window is open)
	end
	function win:Destroy()
		if openWindows[id] == win then
			openWindows[id] = nil
			if not UI.SwapOpen then
				Audio.Play("UIClose")
			end
			refreshDim()
		end
		frame:Destroy()
		win.resized:Destroy()
	end
	close.Activated:Connect(function()
		win:Destroy()
	end)
	-- UI.SwapOpen (0.1.68): a page of a merged window replaces another in place: no pop, no open/close sounds
	if not UI.SwapOpen then
		local sc = New("UIScale", { Scale = 0.8, Parent = frame })
		frame.Position = restPos + UDim2.fromScale(0, 0.09)
		Tween(sc, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		Tween(frame, 0.3, { Position = restPos }, Enum.EasingStyle.Back)
		Audio.Play("UIOpen")
	end
	openWindows[id] = win
	refreshDim()
	return win
end

function UI.CloseWindow(id)
	if openWindows[id] then
		openWindows[id]:Destroy()
	end
end

-- 0.1.262: Esc closes the window on top only (the one that opened last / was brought forward)
function UI.CloseTop()
	local list = stackOrder()
	local top = list[#list]
	if top then
		top:Destroy()
	end
end

-- 0.1.262: bring an open window to the front of the stack
function UI.RaiseWindow(id)
	local w = openWindows[id]
	if w then
		stackSeq += 1
		w.seq = stackSeq
		restack()
	end
end

function UI.AnyOpen()
	return next(openWindows) ~= nil
end

function UI.IsOpen(id)
	return openWindows[id] ~= nil
end

function UI.CloseAll()
	for _, w in pairs(openWindows) do
		w:Destroy()
	end
end

-- ===== Tooltip =====
-- 0.1.141: a dark inset card with a thin rim in the item's / button's color; readable body text (the first line is
-- usually the <b>name</b>, drawn white; the rest in the soft body grey)
local tip = New("Frame", { Name = "Tooltip", BackgroundColor3 = T.Inset, BackgroundTransparency = 0.04, Size = UDim2.fromOffset(290, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false, ZIndex = 60, Parent = overGui }) -- (0.1.310: overlay, over tilted windows too)
tip:SetAttribute("UIWin", true) -- window text rules inside (no black outline)
UI.Corner(tip, 10)
local tipStroke = New("UIStroke", { Color = T.Gold, Thickness = 1.5, Transparency = 0.15, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = tip })
New("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 10), Parent = tip })
local tipText = UI.Text(tip, "", 16, T.TextBody, "Semi", { AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), ZIndex = 61 })
local tipOwner
function UI.Tooltip(obj, fn)
	obj.MouseEnter:Connect(function()
		-- HUD buttons under an open window still get MouseEnter: no HUD tips over windows
		if next(openWindows) ~= nil then
			local a = obj
			while a and not (a:IsA("Frame") and a.Name:sub(1, 4) == "Win_") do
				a = a.Parent
			end
			if not a then
				return
			end
		end
		-- 0.1.311 (S2 QA: phantom tips): a SurfaceGui behind another can still send MouseEnter; the pointer must be
		-- over obj, and inside a tilted window that window must be the top one there
		local m = UserInputService:GetMouseLocation()
		if obj:FindFirstAncestorOfClass("SurfaceGui") then
			local top = Tilt.TopAt(m)
			if not (top and obj:IsDescendantOf(top) and Tilt.PointIn(obj, m)) then
				return
			end
		end
		local text, color = fn()
		if not text then
			return
		end
		tipText.Text = text
		tipStroke.Color = color or T.Gold
		tip.Visible = true
		tipOwner = obj
	end)
	obj.MouseLeave:Connect(function()
		tip.Visible = false
	end)
end
RunService.RenderStepped:Connect(function()
	-- a tile redrawn or a window closed under the pointer never sends MouseLeave: drop its tip
	if tip.Visible and not (tipOwner and tipOwner.Visible and tipOwner:IsDescendantOf(game)) then
		tip.Visible = false
	end
	-- a HUD tip (menu tile) stayed over the window its click opened (remake HUD row): HUD tips go when a window opens
	if tip.Visible and next(openWindows) ~= nil then
		local a = tipOwner
		while a and not (a:IsA("Frame") and a.Name:sub(1, 4) == "Win_") do
			a = a.Parent
		end
		if not a then
			tip.Visible = false
		end
	end
	if tip.Visible and tipOwner and tipOwner:FindFirstAncestorOfClass("SurfaceGui") then
		local m = UserInputService:GetMouseLocation()
		local top = Tilt.TopAt(m)
		if not (top and tipOwner:IsDescendantOf(top) and Tilt.PointIn(tipOwner, m)) then
			tip.Visible = false
		end
	end
	if tip.Visible then
		-- 0.1.311: kept on the screen (it flips to the pointer's left / up near the right / bottom edge)
		local m = UserInputService:GetMouseLocation()
		local sc = rootScale.Scale
		local scr, ts = overGui.AbsoluteSize, tip.AbsoluteSize
		local x, y = m.X + 18 * sc, m.Y - 10 * sc
		if x + ts.X > scr.X - 6 then
			x = m.X - 18 * sc - ts.X
		end
		y = math.clamp(y, 6, math.max(6, scr.Y - ts.Y - 6))
		tip.Position = UDim2.fromOffset(math.max(6, x) / sc, y / sc)
	end
end)

-- ===== Toasts (slide in from the right) =====
-- 0.1.205: toasts have their own ScreenGui, kept over the title menu (Menu hides every ScreenGui without MenuKeep:
-- "Your data was reset", "Slot unlocked!" and menu errors were never seen). Same UI scale as the main gui.
local toastGui = New("ScreenGui", { Name = "Toasts", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 70, Parent = gui.Parent })
toastGui:SetAttribute("MenuKeep", true)
local toastScale = New("UIScale", { Scale = rootScale.Scale, Parent = toastGui })
rootScale:GetPropertyChangedSignal("Scale"):Connect(function()
	toastScale.Scale = rootScale.Scale
end)
local toastHolder = New("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -96, 0, 120), Size = UDim2.fromOffset(420, 400), BackgroundTransparency = 1, Parent = toastGui })
local tl = UI.List(toastHolder, nil, 6, Enum.HorizontalAlignment.Right)
UI.ToastHolder = toastHolder
tl.VerticalAlignment = Enum.VerticalAlignment.Top
local toastColors = { info = T.Ocean, good = T.Green, bad = T.Red, level = T.Gold, pvp = T.Purple, card = T.Gold, mvp = T.Orange }
local toastIcons = { info = "💬", good = "✅", bad = "⚠️", level = "⬆️", pvp = "⚔️", card = "🃏", mvp = "👑" }
function UI.Toast(text, kind)
	kind = kind or "info"
	local color = toastColors[kind] or T.Ocean
	if kind == "bad" then
		Audio.Play("Error")
	end
	local holder = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(400, 46), Parent = toastHolder })
	local f = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(440, 0), Parent = holder })
	UI.Corner(f, 12)
	New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.PanelDeep), Rotation = 90, Parent = f })
	-- 0.1.141: a thin rim in the toast's color + its color strip; the message in the readable body font
	New("UIStroke", { Color = color, Thickness = 1.5, Transparency = 0.35, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
	local strip = New("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.new(0, 6, 1, 0), Parent = f })
	UI.Corner(strip, 4)
	local tIcon = toastIcons[kind]
	if tIcon and UI.IconId(tIcon) then
		UI.Icon(f, tIcon, 26, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.5, 0) })
	end
	UI.Text(f, text, 18, Color3.new(1, 1, 1), "Semi", { Position = UDim2.fromOffset(tIcon and UI.IconId(tIcon) and 50 or 18, 0), Size = UDim2.new(1, -(tIcon and UI.IconId(tIcon) and 58 or 26), 1, 0), TextYAlignment = Enum.TextYAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
	Tween(f, 0.3, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Back)
	task.delay(3.4, function()
		Tween(f, 0.25, { Position = UDim2.fromOffset(440, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.wait(0.26)
		holder:Destroy()
	end)
	local frames = {}
	for _, c in ipairs(toastHolder:GetChildren()) do
		if c:IsA("Frame") then
			table.insert(frames, c)
		end
	end
	if #frames > 6 then
		frames[1]:Destroy()
	end
end

-- ===== Banner (center screen punch) =====
-- Banners queue up and play one at a time (they used to stack on top of each other); a backlog plays faster.
local bannerQueue, bannerBusy = {}, false
local showBanner
function UI.Banner(title, subtitle, color, rarityId)
	table.insert(bannerQueue, { title, subtitle, color, rarityId })
	if bannerBusy then
		return
	end
	bannerBusy = true
	task.spawn(function()
		while #bannerQueue > 0 do
			local b = table.remove(bannerQueue, 1)
			showBanner(b[1], b[2], b[3], b[4], #bannerQueue > 0 and 1.3 or 2.6)
		end
		bannerBusy = false
	end)
end

showBanner = function(title, subtitle, color, rarityId, hold)
	color = color or T.Gold
	-- 0.1.64 (owner: big words in the middle of the screen were clutter): a slim strip at the top, under the compass,
	-- on a soft dark band that fades out at both ends; it slides down, holds, and slides away
	local f = New("Frame", { Name = "Banner", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(600, 72), BackgroundColor3 = Color3.fromRGB(12, 14, 26), BackgroundTransparency = 0.25, Parent = gui, ZIndex = 40 })
	New("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.22, 0), NumberSequenceKeypoint.new(0.78, 0), NumberSequenceKeypoint.new(1, 1) }), Parent = f })
	local t = New("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromScale(0, 0.06), Size = UDim2.new(1, 0, 0.56, 0), Text = string.upper(title), FontFace = F.Display, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), ZIndex = 41, Parent = f })
	local tg = New("UIGradient", { Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.55), color), Rotation = 90, Parent = t })
	UI.Stroke(t, T.Edge, 5, Enum.ApplyStrokeMode.Contextual)
	if rarityId then
		local tier = Rarity.Get(rarityId)
		if tier.rainbow or tier.prismatic then
			tg.Color = tier.prismatic and PRISM or RAINBOW
			rainbows[tg] = true
		end
		Audio.Play("Rarity" .. tier.id)
	end
	local s = New("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromScale(0, 0.64), Size = UDim2.new(1, 0, 0.28, 0), Text = subtitle or "", FontFace = F.Bold, TextScaled = true, TextColor3 = Color3.fromRGB(235, 235, 245), ZIndex = 41, Parent = f })
	UI.Stroke(s, T.Edge, 2, Enum.ApplyStrokeMode.Contextual)
	New("UITextSizeConstraint", { MaxTextSize = 34, Parent = t })
	New("UITextSizeConstraint", { MaxTextSize = 17, Parent = s })
	local sc = New("UIScale", { Scale = 1.18, Parent = f })
	f.Position = UDim2.new(0.5, 0, 0, 40)
	t.TextTransparency, s.TextTransparency, f.BackgroundTransparency = 1, 1, 1
	Tween(f, 0.3, { Position = UDim2.new(0.5, 0, 0, 70), BackgroundTransparency = 0.25 }, Enum.EasingStyle.Back)
	Tween(t, 0.2, { TextTransparency = 0 })
	Tween(s, 0.3, { TextTransparency = 0 })
	Tween(sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	task.wait(math.min(hold, 2.2))
	Tween(f, 0.25, { Position = UDim2.new(0.5, 0, 0, 52), BackgroundTransparency = 1 })
	Tween(t, 0.25, { TextTransparency = 1 })
	Tween(s, 0.25, { TextTransparency = 1 })
	task.wait(0.3)
	f:Destroy()
end

-- ===== Server announcements (top marquee) =====
local announceBar = New("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 64), Size = UDim2.fromOffset(700, 40), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, Parent = gui, ClipsDescendants = true })
UI.Corner(announceBar, 20)
local annGrad = New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.PanelDeep), Rotation = 90, Parent = announceBar })
local annStroke = UI.Stroke(announceBar, T.Gold, 2.5)
local announceText = UI.Text(announceBar, "", 19, T.Gold, "Bold", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
local announceQueue = {}
local announcing = false
-- v0.25.2 (owner): server-wide news (boss up, fruit spawned, rare rolls...) goes into the chat as a colored
-- system line instead of the banner at the top (it covered the compass and the target's HP bar). The banner is
-- only the fallback when the new chat is not available.
-- color (0.1.129 council): the line's color instead of the tier's (an Elder seat, the Sovereign's dark gold)
function UI.Announce(text, rarityId, color)
	local ok = pcall(function()
		local channels = game:GetService("TextChatService"):FindFirstChild("TextChannels")
		local general = channels and channels:FindFirstChild("RBXGeneral")
		assert(general, "no chat channel")
		local tier = rarityId and Rarity.Get(rarityId)
		local clean = tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
		general:DisplaySystemMessage(UI.Colored("📢 " .. clean, color or (tier and tier.color) or T.Gold))
	end)
	if ok then
		return
	end
	table.insert(announceQueue, { text = text, rarity = rarityId, color = color })
	if announcing then
		return
	end
	announcing = true
	task.spawn(function()
		while #announceQueue > 0 do
			local a = table.remove(announceQueue, 1)
			local tier = a.rarity and Rarity.Get(a.rarity)
			announceText.Text = "📢 " .. a.text
			announceText.TextColor3 = a.color or (tier and tier.color) or T.Gold
			annStroke.Color = a.color or (tier and tier.color) or T.Gold
			annGrad.Color = ColorSequence.new(T.PanelTop, T.PanelDeep)
			announceBar.Visible = true
			UI.Pop(announceBar, 0.8)
			task.wait(4)
		end
		announceBar.Visible = false
		announcing = false
	end)
end

function UI.Confirm(text, onYes, onNo, yesLabel, noLabel)
	local win = UI.Window("Confirm", "Confirm", UDim2.fromOffset(470, 260), T.Orange, "❓")
	UI.Text(win.body, text, 20, T.Text, "Semi", { Size = UDim2.new(1, 0, 1, -70), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center }) -- 0.1.141: sentences in the body font
	local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), Position = UDim2.new(0, 0, 1, -58), Parent = win.body })
	UI.List(row, Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Center)
	UI.Button(row, yesLabel or "Accept", "primary", UDim2.fromOffset(160, 50), function()
		win:Destroy()
		if onYes then
			onYes()
		end
	end)
	UI.Button(row, noLabel or "Decline", "secondary", UDim2.fromOffset(160, 50), function()
		win:Destroy()
		if onNo then
			onNo()
		end
	end)
end

-- Pets v3: ask for a short text (a pet name). onOk(text) runs on OK; the server checks / filters it.
function UI.AskText(title, text, initial, maxLen, onOk, okLabel)
	local win = UI.Window("AskText", title or "Name", UDim2.fromOffset(470, 270), T.Orange, "✏")
	UI.Text(win.body, text, 18, T.Text, "Semi", { Size = UDim2.new(1, 0, 0, 70), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center })
	local box = New("TextBox", { Position = UDim2.fromOffset(20, 78), Size = UDim2.new(1, -40, 0, 40), ClearTextOnFocus = false, Text = initial or "",
		PlaceholderText = "Type a name", FontFace = UI.Fonts.Body, TextSize = 22, TextColor3 = T.Text, BackgroundColor3 = T.PanelDeep, Parent = win.body })
	UI.Stroke(box, T.Edge, 2)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if maxLen and utf8.len(box.Text) and utf8.len(box.Text) > maxLen then
			box.Text = string.sub(box.Text, 1, utf8.offset(box.Text, maxLen + 1) - 1)
		end
	end)
	local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), Position = UDim2.new(0, 0, 1, -58), Parent = win.body })
	UI.List(row, Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Center)
	UI.Button(row, okLabel or "OK", "primary", UDim2.fromOffset(160, 50), function()
		local t = box.Text
		win:Destroy()
		if onOk then
			onOk(t)
		end
	end)
	UI.Button(row, "Cancel", "secondary", UDim2.fromOffset(160, 50), function()
		win:Destroy()
	end)
	return win, box
end

-- Ships v3 N4: a question with several answers. buttons = { { label, variant, fn }, ... } (variant as UI.Button:
-- "primary" / "secondary" / "danger" / "gold"); any button closes the window, then runs its fn
function UI.Choose(text, buttons)
	local n = #buttons
	local w = math.max(470, n * 176 + 40)
	local win = UI.Window("Confirm", "Confirm", UDim2.fromOffset(w, 270), T.Orange, "❓")
	UI.Text(win.body, text, 20, T.Text, "Semi", { Size = UDim2.new(1, 0, 1, -70), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center })
	local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), Position = UDim2.new(0, 0, 1, -58), Parent = win.body })
	UI.List(row, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
	for _, b in ipairs(buttons) do
		UI.Button(row, b[1], b[2] or "secondary", UDim2.fromOffset(160, 50), function()
			win:Destroy()
			if b[3] then
				b[3]()
			end
		end)
	end
end

-- 0.1.199-remake (owner): "Buy missing materials" at the Shipwright. `q` = the server's quote
-- (InventoryService.OrderQuote: lines { id, name, qty, unit, total }, order, beli, total, have, markup, blocked).
-- Lists the missing items, the build's own Doubloons and the one total; onYes(q) is called on BUY & BUILD.
function UI.OrderConfirm(title, q, onYes, yesLabel)
	local ItemDB = require(ReplicatedStorage.Shared.Modules.ItemDB)
	local n = #q.lines
	local win = UI.Window("OrderConfirm", "Shipwright Order", UDim2.fromOffset(520, 250 + n * 38 + (q.beli > 0 and 34 or 0)), T.Orange, "⚓")
	local col = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -64), Parent = win.body })
	UI.List(col, Enum.FillDirection.Vertical, 6)
	local head = UI.Text(col, title or "You are short of some materials. The Shipwright can order them for you:", 16, T.Text, "Semi", { Size = UDim2.new(1, 0, 0, 44) })
	head.TextWrapped = true
	head.LayoutOrder = 0
	local function line(order, icon, label, amount, color)
		local r = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = order, Parent = col })
		UI.Icon(r, icon, 28, { Position = UDim2.fromOffset(0, 2) })
		UI.Text(r, label, 17, T.Text, "Semi", { Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -190, 1, 0) })
		local c = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 5), Size = UDim2.fromOffset(150, 22), Parent = r })
		UI.List(c, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Right).VerticalAlignment = Enum.VerticalAlignment.Center
		UI.Icon(c, "coin", 20).LayoutOrder = 1
		UI.Text(c, UI.Format(amount), 18, color or T.Text, "Number", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), TextWrapped = false, LayoutOrder = 2 })
	end
	for i, l in ipairs(q.lines) do
		local def = ItemDB.Get(l.id)
		line(i, (def and UI.ItemIconName(def)) or "ore", string.format("%s x%s  (%s each)", l.name, UI.Format(l.qty), UI.Format(l.unit)), l.total)
	end
	if q.beli > 0 then
		line(n + 1, "anchor", "The ship's own price", q.beli)
	end
	local short = q.have < q.total
	local tot = UI.Text(col, string.format("TOTAL  %s  (materials +%d%% fee)", UI.Format(q.total), math.floor((q.markup or 0) * 100 + 0.5)), 20, T.Gold, "Display", { Size = UDim2.new(1, 0, 0, 28), LayoutOrder = n + 2 })
	tot.TextXAlignment = Enum.TextXAlignment.Right
	local haveT = UI.Text(col, short and ("Not enough Doubloons: you have " .. UI.Format(q.have)) or ("You have " .. UI.Format(q.have)), 15, short and T.Red or T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 20), LayoutOrder = n + 3 })
	haveT.TextXAlignment = Enum.TextXAlignment.Right
	if q.blocked then
		haveT.Text = q.blocked .. " cannot be ordered: find it yourself"
		haveT.TextColor3 = T.Red
	end
	local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), Position = UDim2.new(0, 0, 1, -58), Parent = win.body })
	UI.List(row, Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Center)
	local can = not short and not q.blocked
	UI.Button(row, yesLabel or "BUY & BUILD", can and "primary" or T.Grey, UDim2.fromOffset(190, 50), function()
		if not can then
			UI.Toast(q.blocked and (q.blocked .. " cannot be ordered") or "Not enough Doubloons", "bad")
			return
		end
		win:Destroy()
		onYes(q)
	end)
	UI.Button(row, "Cancel", "secondary", UDim2.fromOffset(160, 50), function()
		win:Destroy()
	end)
	return win
end

-- Floating "+123" popup at a screen position (e.g. currency gain)
function UI.FloatText(text, color, pos)
	local t = UI.Text(gui, text, 30, color or T.Gold, "Display", { AnchorPoint = Vector2.new(0.5, 0.5), Position = pos or UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(300, 40), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 50 })
	UI.Pop(t, 0.4)
	Tween(t, 1.1, { Position = t.Position - UDim2.fromOffset(0, 60), TextTransparency = 1 })
	task.delay(1.15, function()
		t:Destroy()
	end)
end

function UI.Format(n)
	n = math.floor(n or 0)
	local s = tostring(math.abs(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return (n < 0 and "-" or "") .. out
end

function UI.Short(n)
	n = n or 0
	if n >= 1e9 then
		return string.format("%.1fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e4 then
		return string.format("%.1fK", n / 1e3)
	end
	return UI.Format(n)
end

-- Pill toggle switch (green = on, pink = off), Anime-Vanguards settings style
function UI.Toggle(parent, label, value, onChange, desc)
	local row = New("TextButton", { Size = UDim2.new(1, -8, 0, desc and 58 or 44), BackgroundColor3 = Color3.new(1, 1, 1), Text = "", AutoButtonColor = false, Parent = parent })
	UI.Corner(row, 10)
	New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.Panel), Rotation = 90, Parent = row })
	UI.Stroke(row, T.Edge, 2)
	UI.Text(row, label, 17, T.Text, "Bold", { Position = UDim2.fromOffset(12, desc and 6 or 0), Size = UDim2.new(1, -90, 0, desc and 22 or 44) })
	if desc then
		UI.Text(row, desc, 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -90, 0, 24) })
	end
	-- v0.25.28: pixel switch (green track + cream knob when on, slate when off)
	local ON, OFF = Color3.fromRGB(96, 196, 86), T.Grey
	local track = New("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(56, 28), BackgroundColor3 = value and ON or OFF, Parent = row })
	UI.Corner(track, 14)
	UI.Stroke(track, T.Edge, 2)
	New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), Parent = track })
	local knob = New("Frame", { Size = UDim2.fromOffset(22, 22), Position = value and UDim2.fromOffset(31, 3) or UDim2.fromOffset(3, 3), BackgroundColor3 = Color3.fromRGB(246, 234, 204), Parent = track })
	UI.Corner(knob, 11)
	UI.Stroke(knob, T.Edge, 2)
	UI.Tactile(row)
	row.Activated:Connect(function()
		value = not value
		Audio.Play("BlkToggle", { pitch = value and 1.1 or 0.9 })
		Tween(knob, 0.15, { Position = value and UDim2.fromOffset(31, 3) or UDim2.fromOffset(3, 3) }, Enum.EasingStyle.Back)
		Tween(track, 0.15, { BackgroundColor3 = value and ON or OFF })
		onChange(value)
	end)
	return row
end

-- ===== 0.1.77 dark menu controls (UI.Window opts.dark) =====
-- "---- TITLE ----" centered between two thin lines
function UI.DarkSection(parent, title)
	local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 40), Parent = parent })
	UI.Text(row, string.upper(title), 18, DARK.text, "Display", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.4, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
	for _, side in ipairs({ 0, 1 }) do
		New("Frame", { BackgroundColor3 = DARK.line, BorderSizePixel = 0, AnchorPoint = Vector2.new(side, 0.5), Position = UDim2.new(side, side == 0 and 30 or -30, 0.5, 0),
			Size = UDim2.new(0.28, -30, 0, 2), Parent = row })
		New("Frame", { BackgroundColor3 = DARK.line, BorderSizePixel = 0, AnchorPoint = Vector2.new(side, 0.5), Position = UDim2.new(side, side == 0 and 8 or -8, 0.5, 0),
			Size = UDim2.fromOffset(12, 2), Parent = row })
	end
	return row
end

-- a setting row: label (+ a small grey line under it), a divider at the bottom; returns row, the right-hand slot
local function darkRow(parent, label, desc, h)
	local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, h or (desc and 64 or 54)), Parent = parent })
	UI.Text(row, label, 18, DARK.text, "Bold", { Position = UDim2.fromOffset(14, desc and 6 or 0), Size = UDim2.new(1, -170, 0, desc and 26 or (h or 54)), TextWrapped = false })
	if desc then
		UI.Text(row, desc, 13, DARK.soft, "Semi", { Position = UDim2.fromOffset(14, 32), Size = UDim2.new(1, -170, 0, 28) })
	end
	New("Frame", { BackgroundColor3 = DARK.line, BackgroundTransparency = 0.45, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, 0),
		Size = UDim2.new(1, -16, 0, 2), Parent = row })
	return row
end

-- OFF | ON pill: the side that is set lights up (red OFF, green ON); tap anywhere on the row to flip it
function UI.DarkToggle(parent, label, value, onChange, desc)
	local row = darkRow(parent, label, desc)
	local hit = New("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), Parent = row })
	local pill = New("Frame", { BackgroundColor3 = DARK.pill, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(112, 34), Parent = row })
	UI.Corner(pill, 17)
	UI.Stroke(pill, DARK.line, 2)
	local halves = {}
	for i, word in ipairs({ "OFF", "ON" }) do
		local h = New("Frame", { BackgroundColor3 = i == 1 and DARK.off or DARK.on, Position = UDim2.new((i - 1) * 0.5, 2, 0, 2), Size = UDim2.new(0.5, -4, 1, -4), Parent = pill })
		UI.Corner(h, 15)
		local t = UI.Text(h, word, 16, DARK.text, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
		halves[i] = { h, t }
	end
	local function paint()
		halves[1][1].BackgroundTransparency = value and 1 or 0
		halves[2][1].BackgroundTransparency = value and 0 or 1
		halves[1][2].TextColor3 = value and DARK.soft or DARK.text
		halves[2][2].TextColor3 = value and DARK.text or DARK.soft
	end
	paint()
	hit.Activated:Connect(function()
		value = not value
		Audio.Play("BlkToggle", { pitch = value and 1.1 or 0.9 })
		paint()
		onChange(value)
	end)
	return row
end

-- a grey track with a round knob, the value on the right of the label; drag or tap the track. value 0..1
function UI.DarkSlider(parent, label, value, onChange, fmt)
	fmt = fmt or function(v)
		return math.floor(v * 100 + 0.5) .. "%"
	end
	local row = darkRow(parent, label, nil, 70)
	row:FindFirstChildOfClass("TextLabel").Size = UDim2.new(1, -90, 0, 36)
	local num = UI.Text(row, fmt(value), 18, DARK.text, "Bold", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.fromOffset(80, 36),
		TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
	local track = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = DARK.track, Position = UDim2.new(0, 14, 0, 44), Size = UDim2.new(1, -40, 0, 10), Parent = row })
	UI.Corner(track, 5)
	local knob = New("Frame", { BackgroundColor3 = DARK.knob, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(value, 0, 0.5, 0), Size = UDim2.fromOffset(26, 26), Parent = track })
	UI.Corner(knob, 13)
	UI.Stroke(knob, DARK.edge, 2)
	local dragging
	local function setFrom(x)
		local w = math.max(1, track.AbsoluteSize.X)
		value = math.clamp(math.floor((x - track.AbsolutePosition.X) / w * 20 + 0.5) / 20, 0, 1) -- 5 % steps
		knob.Position = UDim2.new(value, 0, 0.5, 0)
		num.Text = fmt(value)
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFrom(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFrom(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			Audio.Play("BlkToggle")
			onChange(value)
		end
	end)
	return row
end

-- a pill of named choices on the right of the label (the one in use in gold)
function UI.DarkChoice(parent, label, choices, current, onPick, desc)
	local row = darkRow(parent, label, desc)
	local w = 0
	for _, c in ipairs(choices) do
		w += math.max(56, #c * 14 + 22)
	end
	local pill = New("Frame", { BackgroundColor3 = DARK.pill, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(w + 6, 34), Parent = row })
	UI.Corner(pill, 17)
	UI.Stroke(pill, DARK.line, 2)
	UI.List(pill, Enum.FillDirection.Horizontal, 0, Enum.HorizontalAlignment.Center)
	for _, c in ipairs(choices) do
		local on = c == current
		local b = New("TextButton", { Text = c, FontFace = F.Display, TextSize = 15, TextColor3 = on and DARK.gold or DARK.soft, BackgroundTransparency = 1, AutoButtonColor = false,
			Size = UDim2.fromOffset(math.max(56, #c * 14 + 22), 34), Parent = pill })
		b.Activated:Connect(function()
			Audio.Play("BlkToggle")
			onPick(c)
		end)
	end
	-- the row's label column gives up the room the pill takes
	row:FindFirstChildOfClass("TextLabel").Size = UDim2.new(1, -(w + 40), 0, desc and 26 or 54)
	return row
end

-- Wide center notice bar ("Wave Completed!" style)
local noticeHolder = New("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 168), Size = UDim2.fromOffset(620, 120), BackgroundTransparency = 1, Parent = gui })
UI.List(noticeHolder, nil, 4, Enum.HorizontalAlignment.Center)
function UI.Notice(text, color)
	color = color or T.Green
	-- keep at most 2 notices on screen
	local bars = {}
	for _, c in ipairs(noticeHolder:GetChildren()) do
		if c:IsA("Frame") then
			table.insert(bars, c)
		end
	end
	for i = 1, #bars - 1 do
		bars[i]:Destroy()
	end
	local bar = New("Frame", { Size = UDim2.fromOffset(560, 34), BackgroundColor3 = color, Parent = noticeHolder })
	New("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.15), NumberSequenceKeypoint.new(0.8, 0.15), NumberSequenceKeypoint.new(1, 1) }), Parent = bar })
	UI.Text(bar, text, 22, T.Text, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	UI.Pop(bar, 0.7)
	task.delay(2.4, function()
		Tween(bar, 0.3, { BackgroundTransparency = 1 })
		local t = bar:FindFirstChildOfClass("TextLabel")
		if t then
			Tween(t, 0.3, { TextTransparency = 1 })
		end
		task.wait(0.32)
		bar:Destroy()
	end)
end

-- Hunting-Together-style combo counter (right side)
-- ===== Combo / style meter =====
-- Every hit you land fills a style meter: ranks D C B A S SS SSS (each a full bar). It bounces on every hit, drains
-- when you stop hitting (faster at high ranks), and catches fire from S up. Shows the hit count and the total damage
-- of the current streak; the streak ends when the meter runs dry.
local RANKS = {
	{ "D", "DULL", Color3.fromRGB(170, 180, 200) },
	{ "C", "COOL", Color3.fromRGB(110, 210, 255) },
	{ "B", "BRAVO", Color3.fromRGB(120, 235, 140) },
	{ "A", "AWESOME", Color3.fromRGB(255, 214, 70) },
	{ "S", "STYLISH", Color3.fromRGB(255, 140, 50) },
	{ "SS", "SAVAGE", Color3.fromRGB(255, 70, 80) },
	{ "SSS", "SENSATIONAL", Color3.fromRGB(255, 90, 220) },
}
local PER_RANK = 100
local combo = { points = 0, hits = 0, total = 0, last = 0, rank = 0 }
-- Layout (owner, v0.21): middle-right of the screen, a VERTICAL tube that the hits push upward. The fill springs
-- (overshoots and wobbles), a glowing head rides the top of the liquid, bubbles rise inside, and the rank letter rides
-- next to the fill level. Rank-up = the tube flashes white, bursts and refills from the bottom.
local TEX = {}
pcall(function()
	TEX = require(ReplicatedStorage.Shared.Config.Textures)
end)
local BAR_H, BAR_W = 250, 26
local comboFrame = New("Frame", { Name = "StyleMeter", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -22, 0.47, 0), Size = UDim2.fromOffset(190, 300), BackgroundTransparency = 1, Visible = false, Parent = gui })
local comboScale = New("UIScale", { Parent = comboFrame })
local comboBase = 1
-- HUD.Layout places the meter next to the menu column (and shrinks it on phones)
function UI.PlaceStyleMeter(pos, scale)
	comboFrame.Position = pos
	comboBase = scale or 1
	comboScale.Scale = comboBase
end
local flames = New("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.85), Position = UDim2.fromOffset(70, 150), Size = UDim2.fromOffset(150, 150), ImageTransparency = 1, Image = TEX.flame or "", ZIndex = 1, Parent = comboFrame })
-- the tube (right side), fill grows from the bottom
local comboBar = New("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0, 160, 0, 20 + BAR_H), Size = UDim2.fromOffset(BAR_W, BAR_H), BackgroundColor3 = T.PanelDeep, ClipsDescendants = true, ZIndex = 2, Parent = comboFrame })
UI.Corner(comboBar, 13)
local barStroke = UI.Stroke(comboBar, T.Edge, 3)
local comboFill = New("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 3, Parent = comboBar })
UI.Corner(comboFill, 13)
local fillGrad = New("UIGradient", { Rotation = 90, Parent = comboFill })
UI.Gloss(comboFill, { vertical = true })
-- glossy stripe down the tube
local gloss = New("Frame", { Position = UDim2.new(0, 5, 0, 6), Size = UDim2.new(0, 5, 1, -12), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.6, ZIndex = 5, Parent = comboBar })
UI.Corner(gloss, 3)
local barFlash = New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, ZIndex = 6, Parent = comboBar })
UI.Corner(barFlash, 13)
-- tick marks every quarter
for i = 1, 3 do
	New("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, i / 4, 0), Size = UDim2.new(0.35, 0, 0, 2), BackgroundColor3 = T.Edge, BackgroundTransparency = 0.3, BorderSizePixel = 0, ZIndex = 4, Parent = comboBar })
end
-- the glowing head that rides the liquid (outside the clip so it can bloom past the tube)
local head = New("ImageLabel", { BackgroundTransparency = 1, Image = TEX.glow or "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(160, 20 + BAR_H), Size = UDim2.fromOffset(70, 40), ImageTransparency = 0.3, ZIndex = 4, Parent = comboFrame })
local barScale = New("UIScale", { Parent = comboBar })
-- rank letter + name ride beside the fill level; hits and total sit at the bottom
local letter = UI.Text(comboFrame, "D", 78, Color3.new(1, 1, 1), "Display", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(70, 150), Size = UDim2.fromOffset(140, 90), TextXAlignment = Enum.TextXAlignment.Center, Rotation = -8, ZIndex = 3, TextWrapped = false })
local letterScale = New("UIScale", { Parent = letter })
-- v0.25.113 (owner reference): a small halftone burst of pixel squares behind the letter, in the rank color
local halftone, setHalftone = UI.Halftone(comboFrame, RANKS[1][3], { size = UDim2.fromOffset(130, 130), pos = UDim2.fromOffset(70, 150), z = 1, cells = 9 })
-- v0.24.6 (owner): just the letter (no rank word); HITS sits right under its number; TOTAL DMG shares the color of its
-- number, which heats up from gold to orange to red (and a hot crimson past 5,000) as the damage grows
local rankName = UI.Text(comboFrame, "", 16, Color3.new(1, 1, 1), "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(70, 192), Size = UDim2.fromOffset(150, 18), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3, Visible = false })
local hitsText = UI.Text(comboFrame, "0", 34, Color3.new(1, 1, 1), "Number", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(136, 222), Size = UDim2.fromOffset(120, 34), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3, TextWrapped = false })
local hitsScale = New("UIScale", { Parent = hitsText })
UI.Text(comboFrame, "HITS", 12, T.TextSoft, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(136, 256), Size = UDim2.fromOffset(120, 14), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3 })
local totalText = UI.Text(comboFrame, "0", 20, T.Gold, "Number", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(136, 276), Size = UDim2.fromOffset(120, 22), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3, TextWrapped = false })
local totalLabel = UI.Text(comboFrame, "TOTAL DMG", 11, T.Gold, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(136, 299), Size = UDim2.fromOffset(120, 14), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3 })
local function damageHeat(total)
	local stops = {
		{ 0, Color3.fromRGB(255, 226, 120) },
		{ 1000, Color3.fromRGB(255, 150, 50) },
		{ 2500, Color3.fromRGB(255, 60, 50) },
		{ 5000, Color3.fromRGB(220, 20, 70) },
		{ 10000, Color3.fromRGB(255, 40, 160) },
	}
	for i = 2, #stops do
		if total <= stops[i][1] then
			local a, b = stops[i - 1], stops[i]
			return a[2]:Lerp(b[2], (total - a[1]) / (b[1] - a[1]))
		end
	end
	return stops[#stops][2]
end

local fillShown, fillVel = 0, 0 -- spring state of the liquid (0..1 of the current rank)
local letterY = 150

local function rankOf(points)
	return math.clamp(math.floor(points / PER_RANK) + 1, 1, #RANKS)
end

local function paint(rank)
	local r = RANKS[rank]
	letter.Text = r[1]
	letter.TextColor3 = r[3]
	rankName.Text = r[2]
	rankName.TextColor3 = r[3]:Lerp(Color3.new(1, 1, 1), 0.3)
	fillGrad.Color = ColorSequence.new(r[3]:Lerp(Color3.new(1, 1, 1), 0.5), r[3]:Lerp(Color3.new(0, 0, 0), 0.15))
	barStroke.Color = rank >= 4 and r[3]:Lerp(T.Edge, 0.35) or T.Edge
	head.ImageColor3 = r[3]:Lerp(Color3.new(1, 1, 1), 0.4)
	letter.TextSize = 70 + #r[1] * 4
	setHalftone(r[3]:Lerp(T.PanelDeep, 0.25))
end

-- a bubble rising inside the tube
local function bubble(color)
	local s = math.random(4, 8)
	local b = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(math.random(25, 75) / 100, 0, 1, -4), Size = UDim2.fromOffset(s, s), BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.6), BackgroundTransparency = 0.2, ZIndex = 4, Parent = comboBar })
	UI.Corner(b, s)
	local top = 1 - math.max(0.05, fillShown)
	local d = 0.35 + math.random() * 0.3
	Tween(b, d, { Position = UDim2.new(b.Position.X.Scale + (math.random() - 0.5) * 0.3, 0, top, 0), BackgroundTransparency = 0.8 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(d, function()
		b:Destroy()
	end)
end

-- rank-up: the tube flashes, a ring bursts off the top, the liquid drops and refills
local function burst(color)
	barFlash.BackgroundTransparency = 0
	Tween(barFlash, 0.3, { BackgroundTransparency = 1 })
	local ring = New("ImageLabel", { BackgroundTransparency = 1, Image = TEX.ring or "", ImageColor3 = color, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(160, 20), Size = UDim2.fromOffset(30, 30), ZIndex = 6, Parent = comboFrame })
	Tween(ring, 0.4, { Size = UDim2.fromOffset(170, 170), ImageTransparency = 1 }, Enum.EasingStyle.Quart)
	task.delay(0.42, function()
		ring:Destroy()
	end)
	comboScale.Scale = comboBase * 1.12
	Tween(comboScale, 0.35, { Scale = comboBase }, Enum.EasingStyle.Back)
	fillShown, fillVel = 0, 0
end

-- amount = damage dealt (for the total), crit adds extra style
function UI.ComboHit(amount, crit)
	local now = os.clock()
	if combo.points <= 0 then
		combo.hits, combo.total = 0, 0
		fillShown, fillVel = 0, 0
	end
	combo.hits += 1
	combo.total += tonumber(amount) or 0
	combo.last = now
	-- low ranks fill fast, high ranks need more; crits count extra
	local rank = rankOf(combo.points)
	combo.points = math.min(#RANKS * PER_RANK - 1, combo.points + (26 - rank * 2.4) + (crit and 14 or 0))
	local newRank = rankOf(combo.points)
	if newRank ~= combo.rank then
		local up = newRank > combo.rank
		combo.rank = newRank
		paint(newRank)
		if up then
			letterScale.Scale = 1.9
			Tween(letterScale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			burst(RANKS[newRank][3])
			Audio.Play("Rarity" .. ({ "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" })[newRank], { volume = 0.5 })
		end
	else
		letterScale.Scale = 1.18
		Tween(letterScale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	-- kick the liquid upward (the spring overshoots, then settles)
	fillVel += crit and 5 or 3
	for _ = 1, crit and 4 or 2 do
		bubble(RANKS[newRank][3])
	end
	hitsText.Text = tostring(combo.hits)
	totalText.Text = UI.Format(math.floor(combo.total))
	local heat = damageHeat(combo.total)
	totalText.TextColor3 = heat
	totalLabel.TextColor3 = heat
	hitsScale.Scale = crit and 1.6 or 1.35
	Tween(hitsScale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
	barScale.Scale = crit and 1.18 or 1.1
	Tween(barScale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
	barFlash.BackgroundTransparency = crit and 0.2 or 0.6
	Tween(barFlash, 0.15, { BackgroundTransparency = 1 })
	-- jolt
	letter.Rotation = -8 + math.random(-6, 6)
	Tween(letter, 0.15, { Rotation = -8 })
	if not comboFrame.Visible then
		comboFrame.Visible = true
		comboScale.Scale = comboBase * 0.6
		Tween(comboScale, 0.35, { Scale = comboBase }, Enum.EasingStyle.Back)
	end
end
RunService.RenderStepped:Connect(function(dt)
	if not comboFrame.Visible then
		return
	end
	local now = os.clock()
	-- drain after a short grace; the higher the rank, the faster it drains
	if now - combo.last > 0.9 then
		combo.points -= dt * (18 + combo.rank * 9)
	end
	if combo.points <= 0 then
		combo.points, combo.rank = 0, 0
		comboFrame.Visible = false
		return
	end
	local rank = rankOf(combo.points)
	if rank ~= combo.rank then
		-- drained down a rank: the tube is full of the lower rank again
		combo.rank = rank
		paint(rank)
		fillShown = 1
	end
	-- spring the liquid toward the target
	dt = math.min(dt, 1 / 20)
	local target = (combo.points % PER_RANK) / PER_RANK
	fillVel += ((target - fillShown) * 160 - fillVel * 14) * dt
	fillShown = math.clamp(fillShown + fillVel * dt, 0, 1.06)
	local f = math.min(fillShown, 1)
	comboFill.Size = UDim2.fromScale(1, f)
	local topY = 20 + BAR_H * (1 - f)
	head.Position = UDim2.fromOffset(160, topY)
	local pulse = 1 + math.sin(now * 10) * 0.08
	head.Size = UDim2.fromOffset(70 * pulse, 40 * pulse)
	head.ImageTransparency = f < 0.02 and 1 or 0.25
	-- the letter rides beside the liquid level (clamped so it never covers the hit counter)
	letterY += (math.clamp(topY, 60, 170) - letterY) * math.min(1, dt * 12)
	letter.Position = UDim2.fromOffset(70, letterY)
	rankName.Position = UDim2.fromOffset(70, letterY + 40)
	flames.Position = UDim2.fromOffset(70, letterY + 30)
	halftone.Position = UDim2.fromOffset(70, letterY)
	-- on fire from S up: flickering flames behind the letter (SSS flames shift color), the tube glows too
	if rank >= 5 then
		flames.ImageTransparency = 0.15 + math.random() * 0.15
		local fl = 1 + math.sin(now * 18) * 0.06 + math.random() * 0.04
		flames.Size = UDim2.fromOffset(150 * fl, (130 + (rank - 5) * 25) * fl)
		flames.ImageColor3 = rank == 7 and Color3.fromHSV((now * 0.4) % 1, 0.7, 1) or RANKS[rank][3]
		if math.random() < dt * 8 then
			bubble(RANKS[rank][3])
		end
	else
		flames.ImageTransparency = 1
	end
	if rank == 7 then
		barStroke.Color = Color3.fromHSV((now * 0.5) % 1, 0.6, 1)
	end
end)

UI.CurrencyIcon = "🪙"
return UI
