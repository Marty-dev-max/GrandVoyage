-- TokiBars (0.1.271, owner 8 Dec 2026, tasks 2 + 4; owner's ref: three icons Observation / Armament / Evasive in a row):
-- one tile per thing you have, each with its bar under it, bottom-right of the HUD (above the Mastery tubes; on touch
-- screens above the attack button, where they are the touch buttons too):
--   Observation (eye, key G)  bar = dodges left (each blow it reads drains it; refills while off)
--   Armament (fist, key J)    bar = seconds left on (drains while on, refills while off)
--   Evasive (a figure leaning away, Ctrl)  a cooldown shade + seconds instead of a bar
-- Bars are in that Toki's own color (TokiColor_<Kind>). Armament has no colored rim when on (owner: "Armament Toki v2").
-- Reads TokiBar_<Kind> / TokiMax_<Kind> / TokiOn_<Kind> / Evasive / EvasiveReadyAt (TokiService). HUD.Layout places it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UI = require(script.Parent.UIKit)
local TokiCfg = require(ReplicatedStorage.Shared.Config.Toki)
local SN = require(ReplicatedStorage.Shared.Config.StoryNames) -- 0.1.368 source-story display names

local T = UI.Theme
local New = UI.New
local player = Players.LocalPlayer

local B = {}
local TILE = 46
local frame, scale, listLayout
local baseAnchor = Vector2.new(0.5, 1)
local tiles = {} -- id -> { frame, btn, fill, shade, cd, key, icon, shown }
local basePos, baseScale = UDim2.new(1, -16, 1, -130), 1
local ORDER = { "Observation", "Armament", "Evasive" }
local KEY = { Observation = "Observation", Armament = "Armament", Evasive = "Slide" }
local DEFAULT_COLOR = { Observation = Color3.fromRGB(120, 240, 255), Armament = Color3.fromRGB(176, 150, 255), Evasive = Color3.fromRGB(140, 210, 255) }

local function controls()
	return require(script.Parent.Parent.Controllers.TokiControls)
end
local function hotkeys()
	local ok, H = pcall(require, script.Parent.Parent.Controllers.Hotkeys)
	return ok and H or nil
end

local function owns(kind)
	local list = player:GetAttribute("Toki")
	return type(list) == "string" and string.find("," .. list .. ",", "," .. kind .. ",", 1, true) ~= nil
end

local function has(id)
	if id == "Evasive" then
		return player:GetAttribute("Evasive") == true
	end
	return owns(id)
end

-- the Toki's own color; very dark picks are lifted a little so the bar still reads on the dark HUD
local function colorOf(id)
	local hex = player:GetAttribute("TokiColor_" .. (id == "Evasive" and "Observation" or id))
	local ok, c = pcall(Color3.fromHex, hex or "")
	c = ok and c or DEFAULT_COLOR[id]
	local _, _, v = c:ToHSV()
	if v < 0.45 then
		c = c:Lerp(Color3.new(1, 1, 1), 0.45 - v)
	end
	return c
end

-- the Evasive icon: a little pixel figure leaning back out of a blow, with two motion streaks (no uploaded image yet)
local FIGURE = {
	"..##......",
	"..##......",
	"...##...#.",
	"....####..",
	".....##...",
	".....##...",
	"....#..#..",
	"...#....#.",
	"..#.....#.",
	".##.....##",
}
local function figure(parent, size)
	local holder = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, ZIndex = 4, Parent = parent })
	local px = size / 10
	for y, row in ipairs(FIGURE) do
		for x = 1, #row do
			if string.sub(row, x, x) == "#" then
				New("Frame", { Position = UDim2.fromOffset(math.floor((x - 1) * px), math.floor((y - 1) * px)), Size = UDim2.fromOffset(math.ceil(px), math.ceil(px)), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 4, Parent = holder })
			end
		end
	end
	for i, y in ipairs({ 3.2, 5.2 }) do -- motion streaks to the right (it moved away from there)
		New("Frame", { Position = UDim2.fromOffset(math.floor(px * (6.8 + i * 0.6)), math.floor(px * y)), Size = UDim2.fromOffset(math.floor(px * 2.4), math.max(1, math.floor(px * 0.6))), BackgroundColor3 = Color3.fromRGB(150, 215, 255), BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 4, Parent = holder })
	end
	return holder
end

local function tooltip(id)
	if id == "Evasive" then
		local left = controls().EvasiveLeft()
		return "<b>Evasive</b>  (" .. ((hotkeys() and hotkeys().Label("Slide")) or "CTL") .. ")\nLean out of a blow: " .. TokiCfg.Evasive.IFrames .. " s untouchable\nCooldown " .. TokiCfg.Evasive.Cooldown .. " s"
			.. (left > 0 and string.format("  (ready in %.1f s)", left) or "  (ready)"), DEFAULT_COLOR.Evasive
	end
	local bar = player:GetAttribute("TokiBar_" .. id) or 0
	local max = player:GetAttribute("TokiMax_" .. id) or 0
	local on = player:GetAttribute("TokiOn_" .. id) == true
	local key = (hotkeys() and hotkeys().Label(KEY[id])) or ""
	if id == "Armament" then
		return string.format(SN.Text("<b>Armament Toki</b>  (%s)  %s\nCoats your blows: +%d%% damage, hits fruit bodies\n%.0f / %.0f s left (refills while off)"), key, on and "ON" or "OFF", math.floor(TokiCfg.Toggle.Armament.DamageBonus * 100 + 0.5), bar * max, max), colorOf(id)
	end
	return string.format(SN.Text("<b>Observation Toki</b>  (%s)  %s\nSee auras through walls, dodge blows\n%d / %d dodges left (refills while off)"), key, on and "ON" or "OFF", math.floor(bar * max + 0.01), max), colorOf(id)
end

-- GUI v2 phase B (0.1.308, owner rule 8): each tile is a ROUND icon with a ring of pixel segments around it: the ring
-- is the bar (dodges / seconds left) or, for Evasive, the cooldown filling back up. The key sits under the circle.
local SEGS = 24
local RING_R = (TILE + 14) / 2 -- segment centres, around the circle

-- 0.1.361 (owner: the white frame inside the ring was a SQUARE): PxKeep must be set BEFORE the corner is parented.
-- PixelUI squares every UICorner on DescendantAdded (synchronously, at parenting), so the attribute set afterwards
-- came too late and every "round" piece here was drawn as a 4 px rounded square. The harness pixelizes after the
-- fact, so its renders showed circles.
local function round(obj)
	local c = New("UICorner", { CornerRadius = UDim.new(1, 0) })
	c:SetAttribute("PxKeep", true)
	c.Parent = obj
	return c
end
-- a stroke on a circle: kept round too (PixelUI would mitre its joins)
local function roundStroke(props)
	local parent = props.Parent
	props.Parent = nil
	local s = New("UIStroke", props)
	s:SetAttribute("PxKeep", true)
	s.Parent = parent
	return s
end

local function paintRing(u, frac, color)
	local lit = frac * SEGS
	for i, seg in ipairs(u.segs) do
		local f = math.clamp(lit - (i - 1), 0, 1)
		if f >= 1 then
			seg.BackgroundColor3 = color
			seg.BackgroundTransparency = 0
		elseif f > 0 then
			seg.BackgroundColor3 = color
			seg.BackgroundTransparency = 1 - f * 0.8
		else
			seg.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
			seg.BackgroundTransparency = 0.2
		end
	end
end

local function build(id, order)
	local u = { id = id, shown = 1, last = nil, color = DEFAULT_COLOR[id] }
	local box = TILE + 20
	u.frame = New("Frame", { Name = id, LayoutOrder = order, Size = UDim2.fromOffset(box, box + 12), BackgroundTransparency = 1, Visible = false, Parent = frame })
	u.btn = New("TextButton", { Name = "Tile", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(box / 2, box / 2), Size = UDim2.fromOffset(TILE, TILE), BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.1, ZIndex = 2, Parent = u.frame })
	round(u.btn)
	u.stroke = roundStroke({ Color = T.Edge, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = u.btn })
	local inner = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -4, 1, -4), BackgroundTransparency = 1, ZIndex = 3, Parent = u.btn })
	round(inner)
	roundStroke({ Color = T.Bevel, Thickness = 1, Transparency = 0.25, Parent = inner })
	u.glow = New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 2, Parent = u.btn })
	round(u.glow)
	if id == "Evasive" then
		u.icon = figure(u.btn, 26)
	else
		u.icon = UI.Icon(u.btn, id == "Armament" and "toki_arm" or "toki_obs", 34, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 4 })
	end
	-- "spent" / cooldown shade over the circle
	u.shade = New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 8, 12), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Parent = u.btn })
	round(u.shade)
	u.cd = UI.Text(u.btn, "", 16, Color3.new(1, 1, 1), "Number", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 6 })
	New("UIStroke", { Color = T.Edge, Thickness = 2, Parent = u.cd })
	-- the ring: SEGS small blocks around the circle, filled clockwise from the top
	u.segs = {}
	for i = 1, SEGS do
		local ang = (i - 0.5) / SEGS * math.pi * 2
		local seg = New("Frame", { Name = "Seg", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(box / 2 + math.sin(ang) * RING_R, box / 2 - math.cos(ang) * RING_R), Size = UDim2.fromOffset(5, 5), Rotation = math.deg(ang), BackgroundColor3 = Color3.fromRGB(40, 40, 48), BorderSizePixel = 0, ZIndex = 3, Parent = u.frame })
		u.segs[i] = seg
	end
	-- the key under the circle (PC) + ON tag
	u.key = UI.Text(u.frame, "", 11, Color3.new(1, 1, 1), "Display", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(box, 12), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 7 })
	New("UIStroke", { Color = T.Edge, Thickness = 2, Parent = u.key })
	u.onTag = UI.Text(u.btn, "ON", 9, Color3.new(1, 1, 1), "Display", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -3), Size = UDim2.fromOffset(20, 10), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 7, Visible = false })
	New("UIStroke", { Color = T.Edge, Thickness = 1.5, Parent = u.onTag })
	u.btn.Activated:Connect(function()
		if id == "Evasive" then
			controls().Evasive()
		else
			controls().Switch(id)
		end
	end)
	UI.Tooltip(u.btn, function()
		return tooltip(id)
	end)
	u.scale = New("UIScale", { Parent = u.btn })
	tiles[id] = u
	paintRing(u, 1, u.color)
	return u
end

local function pop(u, big)
	if not u then
		return
	end
	u.scale.Scale = big and 1.18 or 0.9
	UI.Tween(u.scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	u.glow.BackgroundTransparency = 0.35
	UI.Tween(u.glow, 0.3, { BackgroundTransparency = 1 })
end

local function refresh()
	local any = false
	local mobile = UI.IsMobile
	local H = hotkeys()
	for _, id in ipairs(ORDER) do
		local u = tiles[id]
		local yes = has(id)
		u.frame.Visible = yes
		any = any or yes
		if yes then
			local c = colorOf(id)
			u.color = c
			u.key.Text = (not mobile and H) and H.Label(KEY[id]) or ""
			u.key.Visible = u.key.Text ~= ""
			if id ~= "Evasive" then
				local on = player:GetAttribute("TokiOn_" .. id) == true
				u.onTag.Visible = on
				if on then
					-- on: Observation lights up in its color; Armament turns glossy black (no colored rim yet)
					u.btn.BackgroundColor3 = id == "Armament" and Color3.fromRGB(12, 12, 18) or c:Lerp(T.PanelDeep, 0.55)
					u.stroke.Color = id == "Armament" and Color3.fromRGB(235, 235, 245) or c
					u.stroke.Thickness = 2
					u.stroke.Transparency = 0
				else
					u.btn.BackgroundColor3 = T.PanelDeep
					u.stroke.Color = T.Edge
					u.stroke.Transparency = 0.15
				end
				if u.last ~= nil and u.last ~= on then
					pop(u, on)
				end
				u.last = on
			end
		end
	end
	frame.Visible = any
end

function B.Build()
	frame = New("Frame", { Name = "TokiBars", AnchorPoint = baseAnchor, Position = basePos, Size = UDim2.fromOffset((TILE + 20) * 3 + 16, TILE + 32), BackgroundTransparency = 1, Visible = false, Parent = UI.Root })
	scale = New("UIScale", { Parent = frame })
	listLayout = New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = frame })
	for i, id in ipairs(ORDER) do
		build(id, i)
	end
	for _, a in ipairs({ "Toki", "Evasive", "TokiOn_Armament", "TokiOn_Observation", "TokiColor_Armament", "TokiColor_Observation" }) do
		player:GetAttributeChangedSignal(a):Connect(refresh)
	end
	local H = hotkeys()
	if H and H.Changed then
		H.Changed.Event:Connect(refresh)
	end
	pcall(function()
		controls().Changed.Event:Connect(function(what)
			if what == "Evasive" or what == "EvasiveWait" then
				pop(tiles.Evasive, what == "Evasive")
			elseif what == "Sense" then
				pop(tiles.Observation, true)
			elseif tiles[what] then
				local u = tiles[what]
				u.scale.Scale = 0.92
				UI.Tween(u.scale, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end)
	end)
	refresh()
	RunService.RenderStepped:Connect(function(dt)
		if not frame.Visible then
			return
		end
		dt = math.min(dt, 0.05)
		for _, id in ipairs(ORDER) do
			local u = tiles[id]
			if u.frame.Visible then
				if id == "Evasive" then
					local left = controls().EvasiveLeft()
					local k = math.clamp(left / TokiCfg.Evasive.Cooldown, 0, 1)
					u.shade.BackgroundTransparency = k > 0 and 0.4 or 1
					u.cd.Text = left > 0.05 and string.format(left >= 1 and "%d" or "%.1f", left >= 1 and math.ceil(left) or left) or ""
					paintRing(u, 1 - k, u.color)
				else
					local target = player:GetAttribute("TokiBar_" .. id) or 0
					u.shown += (target - u.shown) * math.min(1, dt * 10)
					paintRing(u, math.clamp(u.shown, 0, 1), u.color)
					-- spent: too little to switch on (Armament MinOn, Observation < 1 dodge) and off = dimmed
					local max = player:GetAttribute("TokiMax_" .. id) or 1
					local spent = player:GetAttribute("TokiOn_" .. id) ~= true and (id == "Armament" and target < TokiCfg.Toggle.Armament.MinOn or (id == "Observation" and target * max < 1))
					u.shade.BackgroundTransparency = spent and 0.4 or 1
					u.cd.Text = ""
				end
			end
		end
	end)
	return frame
end

-- HUD.Layout
-- anchor (GUI v2): (0.5, 1) = centred above HP / SP (PC), (1, 1) = right-aligned above the touch attack button
function B.Place(pos, s, anchor)
	basePos, baseScale, baseAnchor = pos, s or 1, anchor or baseAnchor
	if frame then
		frame.Position = basePos
		frame.AnchorPoint = baseAnchor
		scale.Scale = baseScale
		listLayout.HorizontalAlignment = baseAnchor.X >= 1 and Enum.HorizontalAlignment.Right or Enum.HorizontalAlignment.Center
	end
end

return B
