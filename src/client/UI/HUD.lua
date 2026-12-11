-- HUD: player card, currencies, side menu, skill bar + AUTO, target frame, loot feed
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local ClassesCfg = require(Shared.Config.Classes)
local Monsters = require(Shared.Config.Monsters)
local DamageTypes = require(Shared.Config.DamageTypes)
local ItemDB = require(Shared.Modules.ItemDB)
local Rarity = require(Shared.Modules.Rarity)
local FruitsCfg = require(Shared.Config.Fruits)
local PearlsCfg = require(Shared.Config.Pearls)
local PetsCfg = require(Shared.Config.Pets)
local GameConfig = require(Shared.Config.GameConfig)
local Net = require(Shared.Modules.Net)
local UI = require(script.Parent.UIKit)
local CardReveal = require(script.Parent.CardReveal)
local ItemReveal = require(script.Parent.ItemReveal)
local Orbs = require(script.Parent.Orbs) -- GUI v2 phase B: Level orb + Mastery orbs (replace FruitGauge / TokiGauge tubes)
local TokiBars = require(script.Parent.TokiBars) -- 0.1.271: Observation (G) / Armament (J) / Evasive (Ctrl) tiles + bars
local Panels = require(script.Parent.Panels)
local PartyColors = require(script.Parent.PartyColors) -- GUI v2 phase C
local State = require(script.Parent.Parent.State)
local Combat = require(script.Parent.Parent.Controllers.Combat)
local Hotkeys = require(script.Parent.Parent.Controllers.Hotkeys)
local Audio = require(script.Parent.Parent.Controllers.Audio)
local Readability = require(script.Parent.Parent.Controllers.Readability)
local SkillSets = require(Shared.Modules.SkillSets)
local Hotbar = require(Shared.Modules.Hotbar) -- 0.1.207 Roblox-style hotbar (keys 1-0)
local StatusFx = require(Shared.Modules.Status) -- Ships v3 N1 (0.1.263): Burn / Poison / Bleed / Blind chips
local IconIds = require(Shared.Config.Icons)
local Backpack = require(script.Parent.Backpack)

local HUD = {}
local player = Players.LocalPlayer
local T = UI.Theme
local New = UI.New
local Classes = ClassesCfg.Classes

local bars, money, bounty, pointsBtn, skillSlots, autoBtn, targetFrame, lootFeed, buffRow
local statusCard, menuFrame, menuScale, attackHolder, rocketHolder

local function glass(parent, size, pos, anchor)
	local f = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = size, Position = pos, AnchorPoint = anchor or Vector2.zero, Parent = parent })
	UI.Corner(f, 18)
	New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.PanelDeep), Rotation = 90, Parent = f })
	-- 0.1.141 UI cleanup: one thin dark edge (readable over the world) instead of a thick black frame
	local s = UI.Stroke(f, T.Edge, 1.5)
	s.Transparency = 0.25
	return f
end

-- v0.24.6 (owner): the status card and the currency row are soft fades now, not hard grey boxes: a dark panel that
-- melts away toward its open side (fadeTo = "right" | "left"), no outline
local function softPanel(parent, size, pos, anchor, fadeTo)
	local f = New("Frame", { BackgroundColor3 = Color3.fromRGB(12, 12, 22), BackgroundTransparency = 0.25, BorderSizePixel = 0, Size = size, Position = pos, AnchorPoint = anchor or Vector2.zero, Parent = parent })
	f:SetAttribute("PxKeep", true)
	New("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, fadeTo == "left" and 1 or 0.15),
			NumberSequenceKeypoint.new(0.55, 0.35),
			NumberSequenceKeypoint.new(1, fadeTo == "left" and 0.15 or 1),
		}),
		Parent = f,
	})
	return f
end

-- swap a pill's icon (rendered image or emoji text)
local function setPillIcon(obj, icon)
	if obj:IsA("ImageLabel") then
		obj.Image = UI.IconId(icon) or ""
	else
		obj.Text = icon
	end
end

local function pill(parent, pos, icon, color)
	local f = glass(parent, UDim2.fromOffset(240, 44), pos, Vector2.new(1, 0))
	local ic = UI.Icon(f, icon, 46, { Position = UDim2.fromOffset(0, -2), Name = "PillIcon" })
	local label = UI.Text(f, "0", 24, color, "Number", { Size = UDim2.new(1, -56, 1, 0), Position = UDim2.fromOffset(46, 0), TextXAlignment = Enum.TextXAlignment.Right })
	local _ = ic
	return f, label
end

-- ===== Level ring: left half = Base EXP (green), right half = Job EXP (class color) =====
-- Both halves fill from the bottom up to the top. Built from chunky rotated segments (no image assets needed).
local SEGMENTS = 13
local RING_SIZE = 148
local ring -- { frame, scale, base = {segs}, job = {segs}, shown = {base, job}, target = {base, job}, hold, jobColor }
local vitals -- remake HUD: { frame, hp, sp, exp, badge, lvl } (buildVitals)

local function buildRing(parent, pos)
	local frame = New("Frame", { Size = UDim2.fromOffset(RING_SIZE, RING_SIZE), Position = pos, BackgroundTransparency = 1, ZIndex = 3, Parent = parent })
	local sc = New("UIScale", { Parent = frame })
	-- v0.24.12 (owner): the dark disc behind the ring is a soft fade now (no hard grey plate / thick outline)
	local disc = New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(12, 12, 22), BackgroundTransparency = 0.25, ZIndex = 3, Parent = frame })
	disc:SetAttribute("PxKeep", true)
	disc.Visible = false -- v0.25.30 (owner): no dark fade behind the portrait, it read as a box
	UI.Corner(disc, RING_SIZE)
	New("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0.6) }),
		Parent = disc,
	})
	-- v0.25.113 (owner drew it): the ring is a SQUARE frame of segments around the square portrait. Each half runs
	-- from the level badge (bottom middle) along the bottom edge, up its side and along the top to the middle.
	local c, h = RING_SIZE / 2, RING_SIZE / 2 - 18 -- v0.25.122 (owner): cells hug the gold portrait frame
	-- v0.25.121 (owner: uneven ticks, jumbled corners): equal square cells on one pitch, a cell ON each corner, so the
	-- column and the rows join into one closed square. Per half: 1 bottom cell beside the badge, bottom corner, 7 up
	-- the side, top corner, 3 along the top (gap at the top middle) = SEGMENTS
	local pitch = 2 * h / 8
	local cells = { { c - h + pitch, c + h } }
	for k = 0, 8 do
		table.insert(cells, { c - h, c + h - k * pitch })
	end
	for k = 1, 3 do
		table.insert(cells, { c - h + k * pitch, c - h })
	end
	assert(#cells == SEGMENTS, "level ring: wrong cell count")
	local segs = { base = {}, job = {} }
	for _, half in ipairs({ "base", "job" }) do
		for i = 1, SEGMENTS do
			local x, y = cells[i][1], cells[i][2]
			if half == "job" then
				x = 2 * c - x
			end
			local seg = New("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(x, y),
				Size = UDim2.fromOffset(12, 12),
				BackgroundColor3 = T.PanelDeep,
				ZIndex = 4,
				Parent = frame,
			})
			UI.Corner(seg, 3)
			UI.Stroke(seg, T.Edge, 1.5)
			segs[half][i] = seg
		end
	end
	-- portrait
	local face = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(RING_SIZE - 58, RING_SIZE - 58), BackgroundColor3 = T.Ocean, ZIndex = 5, Parent = frame })
	UI.Corner(face, RING_SIZE)
	local faceStroke = UI.Stroke(face, T.Gold, 3.5)
	-- v0.25.113 (owner reference): pixel halftone burst in the class color behind the head
	local _, setFaceFx = UI.Halftone(face, T.Purple, { z = 5, cells = 9, size = UDim2.fromScale(1.1, 1.1) })
	face.ClipsDescendants = true
	local img = New("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 1, -6), Position = UDim2.fromOffset(3, 3), ZIndex = 6, Parent = face })
	UI.Corner(img, RING_SIZE)
	task.spawn(function()
		local ok, url = pcall(Players.GetUserThumbnailAsync, Players, player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		if ok then
			img.Image = url
		end
	end)
	-- level badge at the bottom of the ring
	local badge = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(72, 34), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 8, Parent = frame })
	UI.Corner(badge, 17)
	UI.Gradient(badge, T.Gold:Lerp(Color3.new(1, 1, 1), 0.45), T.Orange, 90)
	UI.Stroke(badge, T.Edge, 3)
	local lvl = UI.Text(badge, "1", 26, Color3.new(1, 1, 1), "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 9 })
	ring = {
		frame = frame,
		scale = sc,
		segs = segs,
		face = face,
		faceStroke = faceStroke,
		setFaceFx = setFaceFx,
		lvl = lvl,
		shown = { base = 0, job = 0 },
		target = { base = 0, job = 0 },
		hold = 0,
		jobColor = T.Purple,
	}
	UI.Tooltip(frame, function()
		return string.format("<b>Base Lv.%d</b>  <font color=\"#40DE6E\">EXP %.1f%%</font>\n<b>Arts Lv.%d</b>  ARTS EXP %.1f%%", player:GetAttribute("Level") or 1, ring.target.base * 100, player:GetAttribute("JobLevel") or 1, ring.target.job * 100), T.Green
	end)
	return ring
end

local function paintHalf(half, ratio, color)
	local segs = ring.segs[half]
	local filled = ratio * SEGMENTS
	for i, seg in ipairs(segs) do
		local f = math.clamp(filled - (i - 1), 0, 1)
		if f >= 1 then
			seg.BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), (i == math.floor(filled)) and 0.35 or 0)
		elseif f > 0 then
			seg.BackgroundColor3 = T.PanelDeep:Lerp(color, 0.35 + f * 0.5)
		else
			seg.BackgroundColor3 = T.PanelDeep:Lerp(T.Panel, 0.6)
		end
	end
end

-- point (in UI space, before the root UIScale) of the ring's current fill tip for a half
local function ringTip(half)
	if vitals then
		-- remake HUD: EXP orbs fly into the tip of the EXP bar's fill
		local ok, p = pcall(function()
			if half == "job" and vitals.arts then
				return vitals.arts:Tip() -- 0.1.357: ARTS EXP flies into the Arts orb
			end
			return vitals.exp.Tip() -- GUI v2: the Level orb's liquid surface
		end)
		if ok and p then
			return p
		end
	end
	local i = math.clamp(math.floor(ring.target[half] * SEGMENTS) + 1, 1, SEGMENTS)
	local seg = ring.segs[half][i]
	local o = ring.frame.Position
	return Vector2.new(o.X.Offset + seg.Position.X.Offset, o.Y.Offset + seg.Position.Y.Offset)
end

local function updateRing(dt)
	if not ring then
		return
	end
	for _, half in ipairs({ "base", "job" }) do
		local tgt, cur = ring.target[half], ring.shown[half]
		if os.clock() >= ring.hold then
			if tgt < cur - 0.001 then
				cur = tgt -- level up wrapped the bar
			else
				cur = math.min(tgt, cur + math.max(0.004, (tgt - cur) * math.min(1, dt * 6)))
			end
		end
		ring.shown[half] = cur
		paintHalf(half, cur, half == "base" and T.Green or ring.jobColor)
	end
	if vitals then
		vitals.exp:Show(ring.shown.base) -- already eased here (GUI v2: the Level orb's liquid)
	end
end

-- ===== EXP orbs: fly from the monster to the ring =====
local orbLayer
local orbs = {}
local function orbCount(n)
	if n <= 0 then
		return 0
	end
	return math.clamp(2 + math.floor(math.log10(n + 1) * 1.5), 2, 8)
end

local function floatLabel(text, color, at)
	local t = UI.Text(orbLayer, text, 24, color, "Display", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(at.X, at.Y), Size = UDim2.fromOffset(200, 28), TextWrapped = false, ZIndex = 52 })
	UI.Pop(t, 0.4)
	UI.Tween(t, 1.1, { Position = UDim2.fromOffset(at.X, at.Y - 36), TextTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(1.15, function()
		t:Destroy()
	end)
end

function HUD.ExpGain(d)
	if not ring or not orbLayer then
		return
	end
	local sc = UI.GetScale()
	local cam = workspace.CurrentCamera
	local from
	local src = d.pos
	if not src then
		local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		src = r and r.Position
	end
	if src and cam then
		local v, onScreen = cam:WorldToViewportPoint(src)
		if onScreen then
			from = Vector2.new(v.X, v.Y) / sc
		end
	end
	if not from then
		local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
		from = Vector2.new(vp.X * 0.5, vp.Y * 0.55) / sc
	end
	ring.hold = os.clock() + 0.75
	local now = os.clock()
	local groups = {
		{ half = "base", n = orbCount(d.base or 0), color = T.Green, label = "+" .. UI.Format(d.base or 0) .. " EXP" },
		{ half = "job", n = (vitals and not vitals.arts) and 0 or orbCount(d.job or 0), color = ring.jobColor, label = "+" .. UI.Format(d.job or 0) .. (vitals and " ARTS" or " JOB") },
	}
	for gi, g in ipairs(groups) do
		local to = ringTip(g.half)
		for i = 1, g.n do
			local o = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(from.X, from.Y), BackgroundColor3 = g.color:Lerp(Color3.new(1, 1, 1), 0.35), ZIndex = 50, Parent = orbLayer })
			UI.Corner(o, 8)
			UI.Stroke(o, Color3.new(1, 1, 1), 2)
			local glow = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = g.color, BackgroundTransparency = 0.6, ZIndex = 49, Parent = o })
			UI.Corner(glow, 15)
			local ang = math.random() * math.pi * 2
			local burst = from + Vector2.new(math.cos(ang), math.sin(ang)) * (40 + math.random() * 50)
			-- control point bows the path outward so the orbs swoop instead of moving in a straight line
			local mid = (burst + to) / 2 + Vector2.new((gi == 1 and -1 or 1) * (80 + math.random() * 80), -60 - math.random() * 60)
			table.insert(orbs, { o = o, p0 = from, p1 = burst, c = mid, p2 = to, t0 = now + (i - 1) * 0.045 + (gi - 1) * 0.08, half = g.half, color = g.color, last = i == g.n, label = g.label })
		end
	end
end

local function updateOrbs()
	local now = os.clock()
	for i = #orbs, 1, -1 do
		local it = orbs[i]
		local t = now - it.t0
		if t >= 0 then
			local pos
			if t < 0.2 then
				local k = 1 - (1 - t / 0.2) ^ 2 -- burst out
				pos = it.p0:Lerp(it.p1, k)
			else
				local k = math.clamp((t - 0.2) / 0.5, 0, 1)
				k = k * k -- accelerate into the ring
				local a = it.p1:Lerp(it.c, k)
				local b = it.c:Lerp(it.p2, k)
				pos = a:Lerp(b, k)
				it.o.Size = UDim2.fromOffset(16 - 6 * k, 16 - 6 * k)
				if k >= 1 then
					it.o:Destroy()
					table.remove(orbs, i)
					ring.hold = 0
					UI.Bounce(vitals and vitals.badge or ring.frame)
					Audio.Play("Coin", { pitch = it.half == "base" and 0.95 or 1.08, volume = 0.22 })
					if it.last then
						floatLabel(it.label, it.color, it.p2 + Vector2.new(vitals and 16 or (it.half == "base" and -150 or 18), it.half == "base" and -10 or 10))
					end
					continue
				end
			end
			it.o.Position = UDim2.fromOffset(pos.X, pos.Y)
		end
	end
end

local SkillLook = require(script.Parent.SkillLook)
local AmmoCfg = require(Shared.Config.Ammo)
local skillIconId, skillColor = SkillLook.IconId, SkillLook.Color

-- ===== remake HUD 0.1.78 (owner, GPO reference screenshots): VITALS = flat horizontal bars bottom-left =====
-- Level (gold, level badge + EXP %), HP (red, pixel heart, "925 / 925"), SP (blue) stacked, and under them a row
-- of colored tab buttons (Menu / Backpack / Party / Quests) that replaces the right-hand tile row (the M wheel
-- behind "Menu" holds every window). Each bar keeps the :Set(ratio, text) / :SetColor(c) shape of UI.Bar, so
-- refresh() feeds it unchanged; vitals.exp.fill is driven by updateRing.
local VIT_W = 92 + 8 + 69 + 8 + 42 * 2 + 6 -- cluster width (GUI v2: Level orb + Arts orb (0.1.357) + 2x2 Mastery orbs)
local VIT_TOTAL = 20 + 92 -- "LV n" + the Level orb
local VIT_H = VIT_TOTAL - 40 -- (Layout adds 40, the old tube layout's badge)
local function gbar(parent, color, h, y, inset, name)
	local back = New("Frame", { Name = name, Position = UDim2.fromOffset(inset, y), Size = UDim2.new(1, -inset, 0, h), BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.1, BorderSizePixel = 0, ZIndex = 4, Parent = parent })
	UI.Stroke(back, T.Edge, 1.5).Transparency = 0.2
	local chunk = New("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(255, 235, 235), BorderSizePixel = 0, ZIndex = 5, Parent = back })
	local fill = New("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 6, Parent = back })
	local g = New("UIGradient", { Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.25), color:Lerp(Color3.new(0, 0, 0), 0.2)), Rotation = 90, Parent = fill })
	UI.Gloss(fill) -- 0.1.357: glass / gel look (replaced the plain 2 px top line)
	local txt = UI.Text(back, "", h >= 24 and 14 or 12, Color3.new(1, 1, 1), "Display", { Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -12, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, ZIndex = 8 })
	New("UIStroke", { Color = Color3.fromRGB(8, 8, 10), Thickness = 2, Parent = txt })
	local t = { back = back, fill = fill, label = txt, ratio = -1, color = color, text = "", token = 0 }
	function t:Set(r, text)
		r = math.clamp(r or 0, 0, 1)
		self.text = text or ""
		txt.Text = self.text
		if math.abs(r - self.ratio) < 0.002 then
			return
		end
		local first, down = self.ratio < 0, r < self.ratio
		self.ratio = r
		self.token += 1
		local my = self.token
		if first then
			fill.Size, chunk.Size = UDim2.fromScale(r, 1), UDim2.fromScale(r, 1)
		elseif down then
			-- the lost part flashes white then drains after a beat (same juice as UI.Bar)
			UI.Tween(fill, 0.08, { Size = UDim2.fromScale(r, 1) })
			task.delay(0.4, function()
				if self.token == my then
					UI.Tween(chunk, 0.35, { Size = UDim2.fromScale(r, 1) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
			end)
		else
			chunk.Size = UDim2.fromScale(r, 1)
			UI.Tween(fill, 0.25, { Size = UDim2.fromScale(r, 1) })
		end
	end
	function t:SetColor(c)
		if c ~= self.color then
			self.color = c
			g.Color = ColorSequence.new(c:Lerp(Color3.new(1, 1, 1), 0.25), c:Lerp(Color3.new(0, 0, 0), 0.2))
		end
	end
	return t
end

-- GUI v2 phase B (0.1.308, owner 10 Dec 2026, rules 6 + 8): the bottom-left tab row (Menu / Backpack / Party / Quests)
-- is gone (M opens the menu wheel, window keys were removed). Bottom-left = the yellow Level orb ("LV n" above, "x/y XP"
-- inside) + the 2x2 Mastery orbs (UI/Orbs). HP / SP = two bars side by side at the bottom centre, above the hotbar
-- (red / blue, ~82% opacity: they sit in a CanvasGroup). Unspent points show as a red badge on the Level orb.
local LV_ORB, M_ORB, ORB_GAP = 92, 42, 6
local ARTS_ORB = 69 -- 0.1.357: 23 x 3 px pixels (the Mastery orbs' pixel size)
local VIT_BAR_W, VIT_BAR_H = 230, 22

-- 26000 -> "26K", 1500 -> "1.5K", 2400000 -> "2.4M" (fits inside the Level orb)
local function tiny(n)
	n = math.floor(n or 0)
	for _, u in ipairs({ { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
		if n >= u[1] then
			local v = n / u[1]
			return (v >= 10 and tostring(math.floor(v)) or string.format("%.1f", math.floor(v * 10) / 10)) .. u[2]
		end
	end
	return tostring(n)
end

local function buildVitals()
	local frame = New("Frame", { Name = "Vitals", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -14), Size = UDim2.fromOffset(VIT_W, VIT_TOTAL), BackgroundTransparency = 1, ZIndex = 3, Parent = UI.Root })
	vitals = { frame = frame, tabBadges = {} }
	-- "LV n" over the orb
	vitals.lvl = UI.Text(frame, "LV 1", 16, Color3.fromRGB(255, 222, 110), "Display", { Name = "Level", Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(LV_ORB, 20), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 9 })
	New("UIStroke", { Color = T.Edge, Thickness = 2, Parent = vitals.lvl })
	local orb = Orbs.Liquid(frame, LV_ORB, Color3.fromRGB(255, 226, 90), Color3.fromRGB(214, 140, 18), { Name = "LevelOrb", Position = UDim2.fromOffset(0, VIT_TOTAL - LV_ORB) })
	orb.sub.Text = "XP"
	vitals.badge = orb.holder
	-- the EXP readout keeps the old bar's shape for updateRing / ringTip (fill + label), plus Show / Tip
	vitals.exp = { fill = orb.fill, label = orb.label, orb = orb }
	function vitals.exp.Show(_, ratio)
		orb:Set(ratio)
		local be, bn = player:GetAttribute("BaseExp") or 0, player:GetAttribute("BaseExpNext") or 1
		orb.label.Text = tiny(be) .. "/" .. tiny(bn)
	end
	function vitals.exp.Tip()
		return orb:Tip()
	end
	-- unspent stat / skill / talent points: red badge on the orb (the Menu tab carried it before)
	local b = New("Frame", { Name = "Badge", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(24, 18), BackgroundColor3 = T.Red, BorderSizePixel = 0, Visible = false, ZIndex = 12, Parent = orb.holder })
	UI.Stroke(b, T.Edge, 2)
	UI.Text(b, "", 11, Color3.new(1, 1, 1), "Number", { Name = "Label", Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 13 })
	vitals.tabBadges.MenuHub = b
	-- 0.1.316 (S2 QA, CRITICAL on phones: phase B removed the tab row, the wheel only opened with M): tapping /
	-- clicking the Level orb opens the menu wheel (where the points badge already sits); touch screens also get a
	-- MENU tag on the orb so it reads as a button
	-- (on phones the cluster is drawn at ~70 %: the tap area reaches 16 px past the orb on every side)
	local pad = UI.IsMobile and 16 or 0
	local orbBtn = New("TextButton", { Name = "MenuTap", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 2 * pad, 1, 2 * pad), ZIndex = 11, Parent = orb.holder })
	orbBtn.Activated:Connect(function()
		Panels.Toggle("MenuHub")
	end)
	UI.GuideTag(orbBtn, "MenuOrb") -- QuestGuide: first stop of every "open a window" guide
	if UI.IsMobile then
		local tag = New("Frame", { Name = "MenuTag", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, -2), Size = UDim2.fromOffset(78, 26), BackgroundColor3 = T.Panel, BorderSizePixel = 0, ZIndex = 12, Parent = orb.holder })
		UI.CubeFrame(tag, { edge = 2 })
		UI.Text(tag, "MENU", 15, Color3.new(1, 1, 1), "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 13 })
	end
	-- (0.1.323, S2 QA: on a phone the tap that opens the wheel also left this tooltip up beside it, saying "Click" /
	-- "(M)": touch screens get no tooltip here, the MENU tag says it all)
	if not UI.IsMobile then
		UI.Tooltip(orbBtn, function()
			return string.format("<b>Lv.%d</b>\n<font color=\"#FFD35A\">EXP %s / %s  (%.1f%%)</font>\nClick: menu (M)", player:GetAttribute("Level") or 1, UI.Format(player:GetAttribute("BaseExp") or 0), UI.Format(player:GetAttribute("BaseExpNext") or 1), ring and ring.target.base * 100 or 0), T.Gold
		end)
	end
	-- 0.1.357 (owner: "make Arts LV clear"): the Arts level as its own liquid orb right of the XP orb (level
	-- inside, ARTS EXP % as the liquid). Arts Lv used to be the purple half of the old level ring, hidden since GUI v2
	-- phase B (only tooltips showed it).
	local ax = LV_ORB + 8
	local arts = Orbs.Liquid(frame, ARTS_ORB, Color3.fromRGB(206, 150, 255), Color3.fromRGB(104, 44, 184), { Name = "ArtsOrb", Position = UDim2.fromOffset(ax, VIT_TOTAL - LV_ORB + math.floor((LV_ORB - ARTS_ORB) / 2)) })
	arts.sub.Text = "ARTS"
	-- (a 69 px orb: the big-orb text rows overlapped, the level sits higher and the tag under it)
	arts.label.Position = UDim2.fromScale(0.5, 0.42)
	arts.label.TextSize = 18
	arts.sub.Position = UDim2.fromScale(0.5, 0.72)
	vitals.arts = arts
	local function artsRatio()
		return math.clamp((player:GetAttribute("JobExp") or 0) / math.max(1, player:GetAttribute("JobExpNext") or 1), 0, 1)
	end
	-- 0.1.360 (owner): the liquid takes the colour of the Weapon Art in use (its class: ringColor or color, as the old
	-- ring's Arts half did); "Class" follows the equipped weapon (PlayerService.FollowWeapon)
	local function artsColor()
		local cls = Classes[player:GetAttribute("Class") or "Brawler"]
		return cls and (cls.ringColor or cls.color) or T.Purple
	end
	local function refreshArts()
		local lv = player:GetAttribute("JobLevel") or 1
		local c = artsColor()
		arts:Colors(c:Lerp(Color3.new(1, 1, 1), 0.3), c:Lerp(Color3.new(0, 0, 0), 0.45))
		arts:Set(artsRatio())
		arts.label.Text = tostring(lv)
		local cls = player:GetAttribute("Class")
		if arts.lastLv and lv > arts.lastLv and cls == arts.lastCls then -- (a weapon switch swaps the Arts level: no pop)
			arts:Pop()
		end
		arts.lastLv, arts.lastCls = lv, cls
	end
	for _, a in ipairs({ "JobLevel", "JobExp", "JobExpNext", "Class" }) do
		player:GetAttributeChangedSignal(a):Connect(refreshArts)
	end
	refreshArts()
	UI.Tooltip(arts.holder, function()
		return string.format("<b>Arts Lv.%d</b>\nARTS EXP %s / %s  (%.1f%%)", player:GetAttribute("JobLevel") or 1, UI.Format(player:GetAttribute("JobExp") or 0), UI.Format(player:GetAttribute("JobExpNext") or 1), artsRatio() * 100), artsColor()
	end)
	-- the 2x2 Mastery orbs right of it, as tall as the Level orb
	local x0 = ax + ARTS_ORB + 8
	local y0 = VIT_TOTAL - LV_ORB + math.floor((LV_ORB - (2 * M_ORB + ORB_GAP)) / 2)
	vitals.mastery = Orbs.BuildMastery(frame, {
		UDim2.fromOffset(x0, y0), UDim2.fromOffset(x0 + M_ORB + ORB_GAP, y0),
		UDim2.fromOffset(x0, y0 + M_ORB + ORB_GAP), UDim2.fromOffset(x0 + M_ORB + ORB_GAP, y0 + M_ORB + ORB_GAP),
	}, M_ORB)
	-- HP / SP bottom centre (HUD.Layout places it above the hotbar)
	local barsFrame = New("CanvasGroup", { Name = "VitalBars", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -160), Size = UDim2.fromOffset(VIT_BAR_W * 2 + 8, VIT_BAR_H), BackgroundTransparency = 1, GroupTransparency = 0.18, ZIndex = 3, Parent = UI.Root })
	vitals.bars = barsFrame
	for i, d in ipairs({ { "HP", Color3.fromRGB(215, 40, 44) }, { "SP", Color3.fromRGB(50, 120, 235) } }) do
		local hold = New("Frame", { Name = d[1] .. "Hold", Position = UDim2.fromOffset((i - 1) * (VIT_BAR_W + 8), 0), Size = UDim2.fromOffset(VIT_BAR_W, VIT_BAR_H), BackgroundTransparency = 1, Parent = barsFrame })
		local bar = gbar(hold, d[2], VIT_BAR_H, 0, 0, d[1])
		UI.Stroke(bar.back, T.Edge, 2).Transparency = 0
		UI.Text(bar.back, d[1], 12, Color3.new(1, 1, 1), "Display", { Name = "Tag", Position = UDim2.fromOffset(6, 0), Size = UDim2.new(0, 30, 1, 0), TextWrapped = false, ZIndex = 8 })
		vitals[string.lower(d[1])] = bar
	end
	return vitals
end

local function buildStatus()
	-- the card sits behind the ring; the ring overlaps its left edge
	-- v0.25.29 (owner reference): ONE framed character card: portrait + level ring, class • faction, HP / SP, EXP /
	-- JOB, boost timers (PC: bottom-left next to the hotbar; phones keep it top-left, the thumbstick is bottom-left)
	-- v0.25.119 (owner): the card tucks under the ring (ring in front), no channel between the ring and the card edge
	local card = glass(UI.Root, UDim2.fromOffset(460, 128), UDim2.fromOffset(60, 22))
	UI.Bevel(card, T.Bevel, 2, 0.3)
	statusCard = card
	buildRing(UI.Root, UDim2.fromOffset(14, 10))
	local name = UI.Text(card, player.DisplayName, 24, T.Text, "Display", { Position = UDim2.fromOffset(96, 6), Size = UDim2.new(1, -106, 0, 28), TextWrapped = false, Visible = false })
	-- v0.25.113 (owner): class • job and the EXP / JOB readouts are centered over the bars, in the pixel font
	local cls = UI.Text(card, "", 15, T.TextSoft, "Display", { Position = UDim2.fromOffset(96, 8), Size = UDim2.new(1, -108, 0, 20), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center })
	New("UIStroke", { Color = T.Edge, Thickness = 2, Parent = cls })
	local holder = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(96, 31), Size = UDim2.new(1, -108, 0, 46), Parent = card })
	UI.List(holder, nil, 5)
	bars = {
		hp = UI.Bar(holder, T.Green, UDim2.new(1, 0, 0, 22), "HP"),
		sp = UI.Bar(holder, T.Blue, UDim2.new(1, 0, 0, 18), "SP"),
		name = name,
		cls = cls,
	}
	-- EXP readouts that match the two ring halves
	local row = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(96, 80), Size = UDim2.new(1, -108, 0, 18), Parent = card })
	UI.List(row, Enum.FillDirection.Horizontal, 18, Enum.HorizontalAlignment.Center)
	bars.expText = UI.Text(row, "", 14, T.Green, "Display", { Size = UDim2.fromOffset(120, 18), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center })
	bars.jobText = UI.Text(row, "", 14, T.Purple, "Display", { Size = UDim2.fromOffset(120, 18), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center })
	New("UIStroke", { Color = T.Edge, Thickness = 2, Parent = bars.expText })
	New("UIStroke", { Color = T.Edge, Thickness = 2, Parent = bars.jobText })
	-- v0.24.12 (owner): Store boost timers (2x EXP / 2x DROP / FRUIT RADAR) sit right under the EXP readouts;
	-- Controllers/Heritage fills this row
	HUD.boostRow = New("Frame", { Name = "BoostRow", BackgroundTransparency = 1, Position = UDim2.fromOffset(96, 101), Size = UDim2.new(1, -108, 0, 20), Parent = card })
	UI.List(HUD.boostRow, Enum.FillDirection.Horizontal, 6)
	-- v0.25.113 (owner: frame too tall): the card only grows for the boost row while a boost is running
	local function fitCard()
		local any = false
		for _, ch in ipairs(HUD.boostRow:GetChildren()) do
			if ch:IsA("GuiObject") then
				any = true
			end
		end
		HUD.cardH = any and 128 or 106
		card.Size = UDim2.fromOffset(card.Size.X.Offset, HUD.cardH)
	end
	HUD.boostRow.ChildAdded:Connect(fitCard)
	HUD.boostRow.ChildRemoved:Connect(fitCard)
	fitCard()
	-- remake HUD: the vertical vitals replace the card + ring on screen (both stay built, hidden: refresh, the EXP
	-- orbs and the level readout keep working through bars / ring)
	buildVitals()
	card.Visible = false
	ring.frame.Visible = false
	bars.hp, bars.sp = vitals.hp, vitals.sp
	ring.lvl = vitals.lvl
	HUD.boostRow.Parent = UI.Root
	HUD.boostRow.AnchorPoint = Vector2.new(0, 1)
	HUD.boostRow.Size = UDim2.fromOffset(300, 20)
	buffRow = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(170, 158), Size = UDim2.fromOffset(300, 30), Parent = UI.Root })
	-- v0.24.8 (owner): the party sits right under the player card as one horizontal strip (above the quest tracker):
	-- member chips with name + HP while in a party, else a PARTY button that opens the Party window
	local partyBar = glass(UI.Root, UDim2.fromOffset(400, 36), UDim2.fromOffset(16, 156))
	UI.Bevel(partyBar, T.Bevel, 2, 0.4)
	HUD.partyBar = partyBar
	New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = partyBar })
	local partyRow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = partyBar })
	-- GUI v2 phase C (0.1.309, plan: "party list on the left, a colour dot per member"): one row per other member
	-- (dot in their PartyColors colour, name, HP + SP bars), stacked; the same dots sit on the World Map
	UI.List(partyRow, Enum.FillDirection.Vertical, 4)
	local partyHp = {} -- userId -> { hp = fill, sp = fill }
	local PARTY_W, PARTY_ROW = 210, 28
	local function renderParty()
		for _, c in ipairs(partyRow:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		partyHp = {}
		local members = State.party or {}
		-- remake R1 (owner: less clutter): no strip at all outside a party (P / the Menu hub open the Party window)
		local others = 0
		for _, m in ipairs(members) do
			if type(m) == "table" and m.userId and m.userId ~= player.UserId then
				others += 1
			end
		end
		partyBar.Visible = others > 0
		if others == 0 then
			return -- (0.1.309: no PARTY button any more, M -> Crew -> Party)
		end
		for i, m in ipairs(members) do
			if type(m) == "table" and m.userId and m.userId ~= player.UserId then
				local row = New("TextButton", { Name = "Member", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(14, 14, 22), BackgroundTransparency = 0.25, Size = UDim2.new(1, 0, 0, PARTY_ROW), LayoutOrder = i, Parent = partyRow })
				local dot = New("Frame", { Name = "Dot", BackgroundColor3 = PartyColors.Of(m.userId), BorderSizePixel = 0, Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(10, 10), Parent = row })
				UI.Stroke(dot, Color3.new(0, 0, 0), 1.5)
				UI.Text(row, (m.leader and "★" or "") .. tostring(m.name or "?"), 11, m.leader and T.Gold or T.Text, "Bold", { Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -24, 0, 14), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
				local function bar(y, h, col)
					local back = New("Frame", { BackgroundColor3 = Color3.fromRGB(30, 18, 22), BorderSizePixel = 0, Position = UDim2.new(0, 4, 0, y), Size = UDim2.new(1, -8, 0, h), Parent = row })
					local f = New("Frame", { BackgroundColor3 = col, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = back })
					UI.Gloss(f, { thin = true }) -- 0.1.357
					return f
				end
				partyHp[m.userId] = { hp = bar(15, 6, Color3.fromRGB(215, 40, 44)), sp = bar(22, 3, Color3.fromRGB(50, 120, 235)) }
				row.Activated:Connect(function()
					Panels.Open("Party")
				end)
			end
		end
	end
	-- (members: one row each, the list fits them)
	local function fitParty()
		local n = 0
		for _, c in ipairs(partyRow:GetChildren()) do
			if c:IsA("TextButton") then
				n += 1
			end
		end
		if n > 0 then
			HUD.partyWidth = PARTY_W
			partyBar.Size = UDim2.fromOffset(PARTY_W, 8 + n * (PARTY_ROW + 4))
		end
	end
	State.Changed:Connect(function(kind)
		if kind == "party" then
			renderParty()
			fitParty()
		end
	end)
	-- PC layout (v0.25.29): the party strip sits right under the quest tracker / hunt card, wherever they end
	RunService.RenderStepped:Connect(function()
		if not HUD.questFrame then
			return
		end
		local tr = HUD.questFrame
		local y = tr.Position.Y.Offset + (tr.Visible and tr.Size.Y.Offset + 8 or 60) -- 60: under the 52 px scroll button
		local hunt = UI.Root:FindFirstChild("HuntCard")
		if hunt and hunt.Visible then
			y = math.max(y, hunt.Position.Y.Offset + hunt.Size.Y.Offset + 8)
		end
		local chap = UI.Root:FindFirstChild("ChapterCard") -- (0.1.309: the Origin chapter card sits under them too)
		if chap and chap.Visible then
			y = math.max(y, chap.Position.Y.Offset + chap.Size.Y.Offset + 8)
		end
		if HUD.bottomCard then
			partyBar.Position = UDim2.fromOffset(16, y)
			return
		end
		-- 0.1.157 (S2 phone QA: the party strip sat on the quest tracker): phones stack the column right of the vitals
		-- in order: quest tracker, hunt card, party strip, buffs, boosts
		local x = tr.Position.X.Offset
		partyBar.Position = UDim2.fromOffset(x, y)
		if partyBar.Visible then
			y += partyBar.Size.Y.Offset + 8
		end
		buffRow.Position = UDim2.fromOffset(x, y)
		HUD.boostRow.Position = UDim2.fromOffset(x, y + 36)
	end)
	renderParty()
	fitParty()
	task.spawn(function()
		while true do
			task.wait(0.5)
			for uid, w in pairs(partyHp) do
				local hpK, spK = PartyColors.Vitals(uid)
				w.hp.Size = UDim2.fromScale(hpK, 1)
				w.sp.Size = UDim2.fromScale(spK, 1)
			end
		end
	end)
	UI.List(buffRow, Enum.FillDirection.Horizontal, 6)
	-- Ships v3 N1 (0.1.263): status chips (Burn / Poison / Bleed / Blind) lead the buff row: tinted icon, seconds
	-- left, a pulsing edge in the status color; tooltip says what it does and how to get rid of it
	local statusHolder = New("Frame", { Name = "Statuses", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 30), LayoutOrder = -100, Parent = buffRow })
	UI.List(statusHolder, Enum.FillDirection.Horizontal, 6)
	local statusChips = {}
	HUD.StatusChips = statusChips
	local function renderStatus()
		local map = StatusFx.Decode(player:GetAttribute("Status"))
		local now = workspace:GetServerTimeNow()
		for i, kind in ipairs(StatusFx.Order) do
			local K = StatusFx.Kinds[kind]
			local left = map[kind] and map[kind] - now
			local chip = statusChips[kind]
			if left and left > 0 then
				if not chip then
					local f = glass(statusHolder, UDim2.fromOffset(30, 30), UDim2.new())
					f.Name = kind
					f.LayoutOrder = i
					local stroke = f:FindFirstChildOfClass("UIStroke")
					if stroke then
						stroke.Color, stroke.Thickness, stroke.Transparency = K.color, 2, 0
					end
					New("ImageLabel", { BackgroundTransparency = 1, Image = IconIds[K.icon] or "", ImageColor3 = K.color, AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(20, 20), ZIndex = 2, Parent = f })
					local t = UI.Text(f, "", 10, Color3.new(1, 1, 1), "Number", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 2, 1, 3),
						Size = UDim2.fromOffset(18, 12), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, ZIndex = 3 })
					New("UIStroke", { Color = T.Edge, Thickness = 1.5, Parent = t })
					UI.Tooltip(f, function()
						return "<b>" .. K.name .. "</b>\n" .. K.text .. "\nAn Antidote cures it.", K.color
					end)
					UI.Pop(f)
					chip = { frame = f, time = t, stroke = stroke }
					statusChips[kind] = chip
				end
				chip.time.Text = tostring(math.ceil(left))
				if chip.stroke then
					chip.stroke.Transparency = 0.5 - 0.5 * math.cos(os.clock() * 6)
				end
			elseif chip then
				chip.frame:Destroy()
				statusChips[kind] = nil
			end
		end
	end
	task.spawn(function()
		while statusHolder.Parent do
			local ok, err = pcall(renderStatus)
			if not ok then
				warn("[HUD status]", err)
				task.wait(2)
			end
			task.wait(0.1)
		end
	end)

	-- one compact row of currencies (was three tall pills)
	-- v0.25.29 (owner reference): top-right = separate framed pills (coins, bounty, gems), easy to read at a glance
	local row = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 12), Size = UDim2.fromOffset(470, 42), Parent = UI.Root })
	row.Name = "CurrencyRow" -- Readability fits the compass between the MENU button and this row
	UI.List(row, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right).VerticalAlignment = Enum.VerticalAlignment.Center
	local function segment(order, icon, color, width, tip)
		local seg = glass(row, UDim2.fromOffset(width, 40), UDim2.new())
		seg.LayoutOrder = order
		local ic = UI.Icon(seg, icon, 36, { Name = "PillIcon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0) })
		local label = UI.Text(seg, "0", 20, color, "Number", { Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -46, 1, 0), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Right })
		if tip then
			UI.Tooltip(seg, tip)
		end
		return seg, label, ic
	end
	local _, ml = segment(1, UI.CurrencyIcon, T.Gold, 150, function()
		return "<b>Doubloons</b>\nEarned from monsters, ships and bosses.", T.Gold
	end)
	money = ml
	local bseg, bl, bic = segment(2, "☠", T.Pirate, 128, function()
		return "<b>Bounty / Merit</b>\nPirates earn Bounty, Marines earn Merit.", T.Pirate
	end)
	bounty = { label = bl, icon = bic, seg = bseg }
	local _, pl = segment(3, PearlsCfg.Icon, Color3.fromRGB(150, 225, 255), 120, function()
		return "<b>Gems</b>\nEarned from chests, exploring, story quests and MVP bosses. Spend them in the Gem Shop or trade them in stalls (Lv." .. PearlsCfg.Trade.MinLevel .. "+).", Color3.fromRGB(150, 225, 255)
	end)
	HUD.pearls = pl
	pointsBtn = UI.Button(UI.Root, "+ POINTS", T.Gold, UDim2.fromOffset(150, 40), function()
		Panels.Open("Stats")
	end)
	pointsBtn.Parent.AnchorPoint = Vector2.new(1, 0)
	pointsBtn.Parent.Position = UDim2.new(1, -16, 0, 64)
	-- build stamp (bottom-right): tells you which version of the code Studio is running
	UI.Text(UI.Root, "v" .. GameConfig.Version, 12, Color3.fromRGB(220, 220, 235), "Bold", { Name = "Version", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -2), Size = UDim2.fromOffset(120, 14), TextXAlignment = Enum.TextXAlignment.Right, TextTransparency = 0.35 })
	orbLayer = New("Frame", { Name = "OrbLayer", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = UI.Root })
end

-- Anime-Vanguards-style menu: square colored tiles with a big icon, a label and a key hint, in two columns
-- Every window with its icon, color, hotkey and label. main = shown as a tile; the rest live in the MENU hub.
-- v0.25.29 (owner): each tile has its own color pair (bg) and a particle theme (fx) that says what it is:
-- coins in the Bag, twinkling stars in Skills, sea bubbles on the Map / Ships, paws in Pets, gems + gold coins in the
-- Store, green pluses in Stats / Party, your faction's flags in Guild, skulls + embers for Bosses, gears in Settings
local function hex(h)
	return Color3.fromHex(h)
end
local MENU = {
	{ "🎒", "Inventory", T.Ocean, "I", "Bag", main = true, fx = { icons = { "coin" }, color = hex("FFE297") } },
	{ "✨", "Skills", hex("6852AD"), "K", "Skills", main = true, bg = { hex("6852AD"), hex("352259") }, fx = { color = hex("FFF195"), star = 0.85 } },
	{ "📜", "Quests", T.Gold:Lerp(T.Orange, 0.4), "J", "Quests", main = true, fx = { icons = { "scroll" }, iconFrac = 0.35, color = hex("FFE7B0") } },
	{ "🐾", "Pets", T.Green:Lerp(T.Ocean, 0.3), "N", "Pets", main = true, fx = { icons = { "paw" }, color = hex("D8FFE0") } },
	{ "🛍️", "PearlShop", hex("846030"), "H", "Store", main = true, bg = { hex("846030"), hex("513648") }, fx = { icons = { "gem", "coin" }, color = hex("FFE297"), star = 0.2 } },
	-- 0.1.68 (owner): Stats and Talents are pages of the Skills window (Panels pageTabs); keys Y / T still open them
	{ "📊", "Stats", T.Purple, "Y", "Stats", page = true, fx = { plus = true, star = 0.9, color = hex("7DFF8E") } },
	{ "card", "Talents", hex("7A4BC8"), "T", "Talents", page = true, bg = { hex("7A4BC8"), hex("3A1F6B") }, fx = { color = hex("E8C8FF"), star = 0.7 } }, -- remake R3 Talent cards + Field Mastery
	{ "🏴", "Crew", hex("A44C64"), nil, "Crew", bg = { hex("A44C64"), hex("58293F") }, stripes = hex("FFC6A8"), fx = { icons = { "flag" }, faction = true, color = hex("FFC6A8") } },
	-- (GUI v2 phase C, 0.1.309: the Sailors and Party tiles are tabs of the Crew window now)
	{ "👑", "BossBoard", hex("AC404F"), "B", "Bosses", bg = { hex("AC404F"), hex("541E35") }, fx = { icons = { "skull" }, iconFrac = 0.35, color = hex("FF9373"), star = 0 } },
	{ "⛵", "Shipwright", T.Ocean:Lerp(T.Green, 0.25), nil, "Ships", fx = { icons = { "ship" }, iconFrac = 0.35, color = hex("C8F0FF") } }, -- 0.1.81 (owner): edit / build ships from anywhere
	{ "📖", "Index", T.Gold:Lerp(T.Orange, 0.3), nil, "Index", fx = { icons = { "book" }, iconFrac = 0.35, color = hex("FFE7B0") } }, -- v0.25.127 Blade Ledger + Monsters + Bosses
	{ "⚙️", "Settings", T.Grey, "O", "Settings", fx = { icons = { "gear" }, color = hex("D8DCEA") } },
}
HUD.Menu = MENU
Panels.MenuItems = MENU

local function menuTile(parent, it)
	local holder = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(74, 78), Parent = parent })
	local shadow = New("Frame", { Name = "Shadow", BackgroundColor3 = T.Edge, Size = UDim2.new(1, 0, 1, -4), Position = UDim2.fromOffset(0, 5), Parent = holder })
	UI.Corner(shadow, 14)
	local tile = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, 0, 1, -4), Parent = holder })
	UI.Corner(tile, 14)
	-- v0.25.28 (owner reference "Pixel UI & Icons"): a dark slot tinted by the tile's color with a colored bevel, and
	-- the icon glowing on an aura of that color (instead of a flat bright fill with stripes)
	New("UIGradient", { Name = "Fill", Color = ColorSequence.new(T.PanelTop:Lerp(it[3], 0.45), T.PanelDeep:Lerp(it[3], 0.18)), Rotation = 90, Parent = tile })
	UI.Stroke(tile, T.Edge, 3)
	UI.Bevel(tile, UI.Shade(it[3], 0.2), 2, 0.1)
	New("ImageLabel", { BackgroundTransparency = 1, Image = require(game:GetService("ReplicatedStorage").Shared.Config.Textures).glow, ImageColor3 = UI.Shade(it[3], 0.3), ImageTransparency = 0.35, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 26), Size = UDim2.fromOffset(84, 84), Parent = tile })
	-- v0.25.17 / v0.25.29 (owner): the tile's own colors + its themed floating particles + a shine sweeping across
	UI.DressMenuTile(tile, it, 7)
	UI.Shine(tile, math.random())
	UI.Icon(tile, it[1], 54, { Name = "TileIcon", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0) })
	UI.Text(tile, string.upper(it[5]), 14, Color3.new(1, 1, 1), "Display", { Name = "TileLabel", AnchorPoint = Vector2.new(0, 1), Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 1, -4), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
	if it[4] then
		local key = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = T.PanelDeep, ZIndex = 3, Parent = tile })
		UI.Corner(key, 6)
		UI.Stroke(key, T.Edge, 2)
		local cap = UI.Text(key, Hotkeys.Label(it[2]), 13, T.Gold, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
		Hotkeys.Changed.Event:Connect(function()
			cap.Text = Hotkeys.Label(it[2])
		end)
	end
	UI.Tactile(tile)
	tile.Activated:Connect(function()
		Panels.Toggle(it[2])
	end)
	-- the name lives in a tooltip (PC row menu hides the tile labels)
	UI.Tooltip(tile, function()
		local k = it[4] and Hotkeys.Label(it[2]) or ""
		return "<b>" .. it[5] .. "</b>" .. (k ~= "" and ("  [" .. k .. "]") or ""), it[3]
	end)
	-- red count badge (unspent stat / skill points)
	local badge = New("Frame", { Name = "Badge", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(28, 22), BackgroundColor3 = T.Red, Visible = false, ZIndex = 6, Parent = tile })
	UI.Corner(badge, 11)
	UI.Stroke(badge, T.Edge, 2)
	UI.Text(badge, "", 13, Color3.new(1, 1, 1), "Number", { Name = "Label", Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7 })
	HUD.badges = HUD.badges or {}
	HUD.badges[it[2]] = badge
	return tile
end

local function buildMenu()
	-- top-anchored under the currency pills so it never runs into the skill bar or the mobile attack button
	local menu = New("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 116), Size = UDim2.fromOffset(158, 344), BackgroundTransparency = 1, Parent = UI.Root })
	menuFrame = menu
	menuScale = New("UIScale", { Parent = menu })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(74, 78), CellPadding = UDim2.fromOffset(10, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right, Parent = menu })
	for _, it in ipairs(MENU) do
		if it.main then
			menuTile(menu, it)
		end
	end
	menuTile(menu, { "anchor", "MenuHub", Color3.fromRGB(70, 60, 110), "M", "Menu", fx = { icons = { "anchor" }, color = Color3.fromHex("C9D4F0") } })
	-- v0.25.21 (owner): a tab on the left of the tiles folds the whole menu column away (and back)
	local tab, tabHolder = UI.Button(UI.Root, "▶", T.PanelDeep, UDim2.fromOffset(24, 56), function() end)
	UI.Bevel(tab, T.Bevel, 2, 0.3) -- v0.25.29: kept (owner), framed like the rest
	tab.TextScaled = false
	tab.TextSize = 14
	tab.Activated:Connect(function()
		menu.Visible = not menu.Visible
		tab.Text = menu.Visible and "▶" or "◀"
	end)
	-- placed in the menu's own coordinates (the HUD root is scaled, pixel math put the tab in the wrong corner):
	-- just left of the tiles, or at the screen edge where the column was when folded
	tabHolder.AnchorPoint = Vector2.new(1, 0)
	RunService.RenderStepped:Connect(function()
		local w = menu.Size.X.Offset * menuScale.Scale
		tabHolder.Position = menu.Position + UDim2.fromOffset(menu.Visible and (-w - 6) or 0, 0)
		-- 0.1.78 (owner, GPO reference): the bottom-left tab row (Menu = M wheel with every window) replaces the tiles
		if vitals then
			menu.Visible, tabHolder.Visible = false, false
			return
		end
		-- remake HUD: no fold tab for the one-row PC menu (it is small already; the pixel font drew ▶ as an empty bar)
		if HUD.rowMenu and not menu.Visible then
			menu.Visible = true
			tab.Text = "▶"
		end
		tabHolder.Visible = not UI.AnyOpen() and not HUD.rowMenu
	end)
	-- v0.25.44: window keys come from Controllers/Hotkeys (rebindable; CAS, so the camera's I / O zoom no longer eats
	-- the Bag key)
	for _, it in ipairs(MENU) do
		if it[4] then
			Hotkeys.On(it[2], function()
				Panels.Toggle(it[2])
			end)
		end
	end
	Hotkeys.On("MenuHub", function()
		Panels.Toggle("MenuHub")
	end)
	-- 0.1.321 (S2 QA): Esc first releases a focused TextBox (TextBoxFocusReleased fires before InputBegan, and
	-- GetFocusedTextBox() is already nil there), so remember when typing stopped and let that Esc close nothing
	local typingEnded = -1
	pcall(function() -- (pcall: the headless UI harness has no such event)
		UserInputService.TextBoxFocusReleased:Connect(function()
			typingEnded = os.clock()
		end)
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		-- 0.1.320 (S2 QA): Esc comes in as processed (Roblox's own menu takes it), so it closed nothing; only a
		-- focused TextBox (typing) keeps Esc from closing the top window
		if input.KeyCode == Enum.KeyCode.Escape and not UserInputService:GetFocusedTextBox() and os.clock() - typingEnded > 0.1 then
			UI.CloseTop() -- 0.1.262: one layer at a time (the newest window first)
		end
	end)
end

-- one square slot (skills and quick items share the look): returns the parts refresh() updates
local SLOT = 62
local function makeSlot(parent, keyText, order)
	local holder = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(SLOT, SLOT + 4), LayoutOrder = order, Parent = parent })
	local base = New("Frame", { Name = "Shadow", BackgroundColor3 = T.Edge, Size = UDim2.fromOffset(SLOT, SLOT), Position = UDim2.fromOffset(0, 4), Parent = holder })
	UI.Corner(base, 12)
	local slot = New("TextButton", { Size = UDim2.fromOffset(SLOT, SLOT), BackgroundColor3 = Color3.new(1, 1, 1), Text = "", AutoButtonColor = false, Parent = holder })
	UI.Corner(slot, 12)
	local grad = New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.PanelDeep), Rotation = 90, Parent = slot })
	local stroke = UI.Stroke(slot, T.Edge, 3)
	local name = UI.Text(slot, "", 12, T.Text, "Bold", { Size = UDim2.new(1, -6, 1, -18), Position = UDim2.fromOffset(3, 14), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center })
	local keyBox = New("Frame", { BackgroundColor3 = T.PanelDeep, BackgroundTransparency = 0.15, Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(#keyText > 1 and 24 or 18, 17), ZIndex = 7, Parent = slot })
	UI.Corner(keyBox, 5)
	local key = UI.Text(keyBox, keyText, 13, T.Gold, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 8 })
	-- one line, the full slot width (v0.25.42, owner: "10 SP" wrapped onto two lines over the icon)
	local count = UI.Text(slot, "", 12, T.Text, "Number", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -3, 1, -2), Size = UDim2.new(1, -6, 0, 14), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, ZIndex = 7 })
	New("UIStroke", { Color = T.Edge, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = count })
	local cd = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, Size = UDim2.new(1, 0, 0, 0), AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), ZIndex = 5, Parent = slot })
	UI.Corner(cd, 12)
	local cdText = UI.Text(slot, "", 24, T.Text, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
	local autoDot = New("Frame", { BackgroundColor3 = T.Green, Size = UDim2.fromOffset(12, 12), Position = UDim2.new(1, -15, 0, 3), Visible = false, ZIndex = 7, Parent = slot })
	UI.Corner(autoDot, 6)
	UI.Stroke(autoDot, T.Edge, 1.5)
	UI.Tactile(slot)
	local icon = New("ImageLabel", { BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(SLOT - 14, SLOT - 14), Visible = false, ZIndex = 2, Parent = slot })
	return { slot = slot, holder = holder, icon = icon, name = name, cd = cd, cdText = cdText, auto = autoDot, sp = count, count = count, grad = grad, stroke = stroke, key = key, base = base }
end

local function row(parent, order)
	local r = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, SLOT + 4), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order, Parent = parent })
	UI.List(r, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center).VerticalAlignment = Enum.VerticalAlignment.Bottom
	return r
end

-- Hotbar (0.1.207-remake, owner: Roblox-style): main row = race mode, Dash, the 10 hotbar slots (keys 1-0,
-- Shared/Modules/Hotbar; was the 6 skill-set buttons), potions F1 F2, ammo; the row above = E R V Z X C, the skills of
-- the thing in your hands (SkillSets.ForHeld).
local itemSlots, barRows
local SKILL_ROW_W, SKILL_ROW_H = 230, 48 -- GUI v2: one row of the left skill list
-- GUI v2 phase B: put the skill slots in the left list (on) or back in the row above the hotbar (off)
function HUD.SetSkillList(on)
	if not HUD.skillList or not skillSlots then
		return
	end
	HUD.skillListOn = on
	HUD.skillList.Visible = on
	barRows.second.Visible = not on -- (its spacers would keep an empty row over the hotbar)
	for _, s in ipairs(skillSlots) do
		if s.row then
			s.rowScale.Scale = on and (SKILL_ROW_H - 4) / (SLOT + 4) or 1
			s.holder.Parent = on and s.row or barRows.second
			-- 0.1.309 (owner: "put the skill bar on the right"): the slot sits at the row's right end, the name left of it
			s.holder.Position = on and UDim2.fromOffset(SKILL_ROW_W - math.floor((SLOT + 4) * s.rowScale.Scale), 2) or UDim2.fromOffset(0, 2)
		end
	end
end
local setSlots = {} -- the hotbar slots (name kept from the set buttons)

-- a drawn bullet (round pellet with a shine): ammo has no rendered icons
function HUD.Pellet(parent, color, size)
	local f = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(size, size), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 4, Parent = parent })
	UI.Corner(f, size)
	local g = New("UIGradient", { Name = "Tint", Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.45), color:Lerp(Color3.new(0, 0, 0), 0.35)), Rotation = 60, Parent = f })
	UI.Stroke(f, T.Edge, 2.5)
	local shine = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.25, Position = UDim2.fromScale(0.2, 0.16), Size = UDim2.fromScale(0.3, 0.22), ZIndex = 5, Parent = f })
	UI.Corner(shine, size)
	local _ = g
	return f
end
local function tintPellet(f, color)
	local g = f:FindFirstChild("Tint")
	if g then
		g.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.45), color:Lerp(Color3.new(0, 0, 0), 0.35))
	end
end

local function ammoCount(p, a)
	if not a.item then
		return math.huge
	end
	local n = 0
	for _, e in ipairs(p.inventory or {}) do
		if e.id == a.item then
			n += e.qty or 1
		end
	end
	return n
end

-- the ammo picker pops up above the bullet button: every kind with how many you carry; tap one, then "Load"
local picker
function HUD.ToggleAmmoPicker()
	if picker then
		picker:Destroy()
		picker = nil
		return
	end
	local p = State.profile
	if not p then
		return
	end
	local chosen = p.ammo or AmmoCfg.Default
	-- pops up right above the bullet button (it used to open at the right edge, on top of the menu)
	local pos = UDim2.new(1, -16, 1, -(SLOT * 2 + 34))
	local anchor = Vector2.new(1, 1)
	pcall(function()
		local b = HUD.ammo.btn
		local sc = UI.GetScale()
		local cx = (b.AbsolutePosition.X + b.AbsoluteSize.X / 2) / sc
		local top = b.AbsolutePosition.Y / sc
		local canvasW = UI.Root.AbsoluteSize.X / sc
		cx = math.clamp(cx, 200, canvasW - 200)
		pos = UDim2.fromOffset(cx, top - 10)
		anchor = Vector2.new(0.5, 1)
	end)
	picker = New("Frame", { AnchorPoint = anchor, Position = pos, Size = UDim2.fromOffset(380, 330), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 30, Parent = UI.Root })
	UI.Corner(picker, 16)
	New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.PanelDeep), Rotation = 90, Parent = picker })
	UI.Stroke(picker, T.Edge, 3)
	UI.Pop(picker)
	local function draw()
		for _, c in ipairs(picker:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		UI.Text(picker, "AMMO", 20, T.Gold, "Display", { Position = UDim2.fromOffset(14, 8), Size = UDim2.fromOffset(200, 24), ZIndex = 31 })
		local grid = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 38), Size = UDim2.new(1, -28, 0, 160), ZIndex = 31, Parent = picker })
		New("UIGridLayout", { CellSize = UDim2.fromOffset(78, 76), CellPadding = UDim2.fromOffset(8, 8), Parent = grid })
		for _, a in ipairs(AmmoCfg.List) do
			local n = ammoCount(p, a)
			local isSel = a.id == chosen
			local cell = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = isSel and T.Gold:Lerp(T.Panel, 0.5) or T.Panel, ZIndex = 32, Parent = grid })
			UI.Corner(cell, 12)
			UI.Stroke(cell, isSel and T.Gold or T.Edge, isSel and 4 or 2.5)
			local pel = HUD.Pellet(cell, a.color, 34)
			pel.ZIndex = 33
			UI.Text(cell, n == math.huge and "∞" or tostring(n), 13, n == 0 and T.Red or T.Text, "Number", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -2), Size = UDim2.fromOffset(40, 14), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 34 })
			if a.id == (p.ammo or AmmoCfg.Default) then
				UI.Text(cell, "IN USE", 10, T.Green, "Display", { Position = UDim2.fromOffset(4, 2), Size = UDim2.fromOffset(50, 12), ZIndex = 34 })
			end
			UI.Tactile(cell)
			cell.Activated:Connect(function()
				chosen = a.id
				draw()
			end)
		end
		local a = AmmoCfg.ById[chosen]
		UI.Text(picker, a.name, 18, a.color:Lerp(Color3.new(1, 1, 1), 0.3), "Display", { Position = UDim2.fromOffset(14, 210), Size = UDim2.new(1, -28, 0, 22), ZIndex = 31 })
		UI.Text(picker, a.desc .. (a.item and ("\nBuy at the General Store (" .. UI.CurrencyIcon .. " " .. a.price .. " each).") or ""), 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(14, 234), Size = UDim2.new(1, -28, 0, 36), ZIndex = 31 })
		local inUse = a.id == (p.ammo or AmmoCfg.Default)
		local _, h = UI.Button(picker, inUse and "In use" or "Load", inUse and T.Grey or T.Green, UDim2.fromOffset(160, 44), function()
			if inUse then
				return
			end
			task.spawn(function()
				local res = Net.Request("SetAmmo", { id = a.id })
				if res.msg then
					UI.Toast(res.msg, res.ok and "good" or "bad")
				end
				if res.ok then
					p.ammo = a.id
					Audio.Play("Equip")
					if picker then
						draw()
					end
				end
			end)
		end)
		h.AnchorPoint = Vector2.new(0.5, 1)
		h.Position = UDim2.new(0.5, 0, 1, -10)
		h.ZIndex = 32
	end
	draw()
end
HUD.TintPellet = tintPellet
HUD.AmmoCount = ammoCount

local function buildSkillBar()
	-- remake HUD: a CanvasGroup so the whole bar can fade when calm (GroupTransparency); 24 px of head room keeps
	-- the hover "jump" of the top row inside the group (a CanvasGroup clips what pokes out)
	local bar = New("CanvasGroup", { Name = "Hotbar", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.fromOffset(1100, 2 * (SLOT + 4) + 8 + 24), BackgroundTransparency = 1, Parent = UI.Root })
	HUD.hotbar = bar
	local vlist = UI.List(bar, Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center)
	vlist.VerticalAlignment = Enum.VerticalAlignment.Bottom
	vlist.SortOrder = Enum.SortOrder.LayoutOrder
	local second = row(bar, 1)
	local main = row(bar, 2)
	barRows = { main = main, second = second }
	for _, r in ipairs({ second, main }) do
		r:FindFirstChildOfClass("UIListLayout").SortOrder = Enum.SortOrder.LayoutOrder
	end

	-- Dash (Q) opens the bar; AUTO sits at the far end (after the ammo button for slingshot users)
	local dash = makeSlot(main, Hotkeys.Label("Dash"), 0)
	dash.name.Text = "DASH"
	dash.name.TextSize = 13
	UI.Icon(dash.slot, "dash", 34, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), ZIndex = 3 })
	dash.name.Position = UDim2.new(0, 3, 1, -20)
	dash.name.Size = UDim2.new(1, -6, 0, 16)
	dash.name.TextWrapped = false -- 0.1.157 (S2 phone QA): one line, the scaled text shrinks to fit instead of wrapping
	dash.grad.Color = ColorSequence.new(T.PanelTop:Lerp(T.Ocean, 0.45), T.PanelDeep) -- 0.1.141: tinted, not a bright fill
	dash.slot.Activated:Connect(function()
		Combat.Dash()
	end)
	UI.Tooltip(dash.slot, function()
		return "<b>Dash</b>  [" .. Hotkeys.Label("Dash") .. "]\nA quick burst the way you move (or face). " .. GameConfig.Dash.Cooldown .. "s cooldown.", T.Ocean
	end)
	HUD.dashSlot = dash
	-- the second row starts where the skills start (under it sits the Dash button)
	New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(SLOT, SLOT), LayoutOrder = 0, Parent = second })
	-- heritage mode (Cinderwing FLAME / CALM, the Race key: 7 since R1 gave V to skill 3; G is the Guild window): a fire
	-- slot left of Dash, lit or dark; hidden for other heritages. 0.1.107: key caps follow Hotkeys (they said V / Q fixed)
	local her = makeSlot(main, Hotkeys.Label("Race"), -1)
	Hotkeys.Changed.Event:Connect(function()
		her.key.Text = Hotkeys.Label("Race")
		dash.key.Text = Hotkeys.Label("Dash")
	end)
	her.name.Text = "FLAME"
	her.name.TextSize = 12
	her.name.Position = UDim2.new(0, 3, 1, -20)
	her.name.Size = UDim2.new(1, -6, 0, 16)
	her.name.TextWrapped = false -- 0.1.157: "FLAME" wrapped onto 2 lines on phones
	local herIcon = UI.Icon(her.slot, "flame", 34, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), ZIndex = 3 })
	local herSpacer = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(SLOT, SLOT), LayoutOrder = -1, Parent = second })
	local LooksCfg = require(Shared.Config.Looks)
	local function refreshHeritage()
		local h = LooksCfg.HeritageById[player:GetAttribute("Heritage") or ""]
		local show = h ~= nil and h.modes == true
		her.holder.Visible = show
		herSpacer.Visible = show
		local lit = player:GetAttribute("HeritageMode") ~= "calm"
		her.name.Text = lit and "FLAME" or "CALM"
		if herIcon:IsA("ImageLabel") then
			herIcon.ImageTransparency = lit and 0 or 0.35
		else
			herIcon.TextTransparency = lit and 0 or 0.55
		end
		if herIcon:IsA("ImageLabel") then
			herIcon.Image = UI.IconId(lit and "flame" or "calm") or ""
		end
		her.grad.Color = lit and ColorSequence.new(Color3.fromRGB(255, 150, 60), Color3.fromRGB(150, 40, 20)) or ColorSequence.new(T.PanelTop, T.PanelDeep)
	end
	her.slot.Activated:Connect(function()
		task.spawn(function()
			local res = Net.Request("HeritageMode")
			if res.msg then
				UI.Toast(res.msg, res.ok and "good" or "bad")
			end
		end)
	end)
	UI.Tooltip(her.slot, function()
		return "<b>Race mode</b>  [" .. Hotkeys.Label("Race") .. "]\nFLAME: +25% ATK/MATK.  CALM: +20% speed, +10% FLEE.", T.Orange
	end)
	player:GetAttributeChangedSignal("Heritage"):Connect(refreshHeritage)
	player:GetAttributeChangedSignal("HeritageMode"):Connect(refreshHeritage)
	refreshHeritage()
	HUD.heritageSlot = her

	-- 0.1.136 PvP ON / OFF -> 0.1.215 (owner: "put the PvP setting in Settings, not here"): the switch moved off the
	-- bar into Settings > General (Panels.PvPStatus); key L still toggles it. A small pill under the compass shows PvP
	-- only while it matters in a fight (ON, the OFF countdown, FORCED); plain OFF shows nothing.
	local function togglePvP()
		local turnOn = player:GetAttribute("PvPWant") ~= true -- also cancels a running OFF countdown
		task.spawn(function()
			local res = Net.Request("SetPvP", { on = turnOn })
			if res and res.msg then
				UI.Toast(res.msg, turnOn and "pvp" or (res.ok and "info" or "bad"))
			end
		end)
	end
	Hotkeys.On("PvP", togglePvP)
	-- (0.1.342, owner: the boss HP panel covered it: y 78 -> 56, right under the compass ornament (ends at 54) and clear
	-- of the target / boss bar that starts at 88)
	local pvpPill = New("Frame", { Name = "PvPPill", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 56), Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Color3.fromRGB(150, 32, 38), BackgroundTransparency = 0.08, Visible = false, Parent = UI.Root })
	UI.Corner(pvpPill, 12)
	UI.Stroke(pvpPill, Color3.fromRGB(70, 10, 14), 2)
	New("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = pvpPill })
	local pvpPillText = UI.Text(pvpPill, "", 13, Color3.new(1, 1, 1), "Display", { Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, TextWrapped = false })
	UI.Tooltip(pvpPill, function()
		return "<b>PvP</b>  [" .. Hotkeys.Label("PvP") .. "]\n" .. (Panels.PvPStatus()) .. "\nSwitch it in Settings.", T.Red
	end)
	HUD.pvpPill, HUD.pvpPillText = pvpPill, pvpPillText

	skillSlots = {}
	Hotkeys.Changed.Event:Connect(function()
		for i, s in ipairs(skillSlots) do
			s.key.Text = Combat.SKILL_KEY_LABELS[i]
		end
		for n, s in ipairs(setSlots) do
			s.key.Text = Hotkeys.Label("Slot" .. n)
		end
	end)
	-- 0.1.207 (owner: a normal Roblox hotbar, Shared/Modules/Hotbar): 10 slots, keys 1-0. A slot = what you can
	-- hold (fists, a weapon, the fruit, a Toki, Ship in a Bottle, the Sea Chart, the Echo Conch); gold = in hand.
	-- Empty slots show only while the Backpack (`) is open, so you can drop things onto them.
	local hotFrames = {}
	for n = 1, Hotbar.Size do
		local s = makeSlot(main, Hotkeys.Label("Slot" .. n), n)
		setSlots[n] = s
		hotFrames[n] = s.slot
		s.name.Position = UDim2.new(0, 3, 1, -18)
		s.name.Size = UDim2.new(1, -6, 0, 15)
		s.name.TextSize = 10
		s.name.ZIndex = 4
		s.icon.Size = UDim2.fromOffset(SLOT - 22, SLOT - 22)
		s.sp.TextXAlignment = Enum.TextXAlignment.Center
		s.sp.AnchorPoint = Vector2.new(0.5, 1)
		s.sp.Position = UDim2.new(0.5, 0, 1, -2)
		s.sp.TextSize = 10
		s.icon.Position = UDim2.fromScale(0.5, 0.42)
		-- 0.1.262 (owner): a strip in the section's color (Weapons / Martial Arts / Fruit / Toki / Tools, Hotbar.SECTIONS)
		s.secBar = New("Frame", { Name = "Section", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.new(1, -10, 0, 3), BorderSizePixel = 0, Visible = false, ZIndex = 5, Parent = s.slot })
		UI.Corner(s.secBar, 2)
		if n == 8 then
			-- a small gap: tools live at the right end (8 9 0), fighting things from 1
			New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(4, 4), LayoutOrder = n, Name = "ToolGap", Parent = main })
		end
		s.slot.Activated:Connect(function()
			if Backpack.IsOpen() then
				return -- (dragging / arranging)
			end
			Combat.PressSlot(n)
		end)
		s.slot.InputBegan:Connect(function(input)
			-- touch: hold a sword slot = the sword style wheel (was the Basic set button)
			if input.UserInputType == Enum.UserInputType.Touch and not Backpack.IsOpen() then
				task.delay(0.35, function()
					local r = State.profile and Hotbar.Resolve(State.profile, Hotbar.Layout(State.profile)[n] or "")
					if r and (r.kind == "weapon" or r.kind == "fists") and (input.UserInputState == Enum.UserInputState.Begin or input.UserInputState == Enum.UserInputState.Change) then
						Combat.SwordWheel(nil, input)
					end
				end)
			end
		end)
		UI.Tooltip(s.slot, function()
			local p = State.profile
			local key = p and Hotbar.Layout(p)[n] or ""
			local r = p and Hotbar.Resolve(p, key)
			if not r then
				return "Empty slot  [" .. Hotkeys.Label("Slot" .. n) .. "]\nDrag something here from the Backpack [`].", T.TextSoft
			end
			local lines = {}
			for _, e in ipairs((SkillSets.ForHeld(p, key))) do
				table.insert(lines, (e.ready and "" or "(locked) ") .. e.skill.name)
			end
			local what = r.kind == "tool" and (r.skill.desc or "") or (#lines > 0 and ("Skills: " .. table.concat(lines, " • ")) or "")
			return "<b>" .. r.name .. "</b>  [" .. Hotkeys.Label("Slot" .. n) .. "]\n" .. what .. "\nPress again to put it away.", T.Gold
		end)
	end
	Backpack.Bind(hotFrames, function(i)
		return State.profile and Hotbar.Layout(State.profile)[i] or ""
	end)
	-- the skills of the picked set on the row above (E R F Z X C)
	for i = 1, GameConfig.SkillBarSize do
		local s = makeSlot(second, Combat.SKILL_KEY_LABELS[i], i)
		skillSlots[i] = s
		HUD.skillSlots = skillSlots -- C3 Controllers/TutorialHints pulses the first one on touch screens
		-- v0.25.50 (owner): on touch, hold the skill button and drag to aim (manual mode), lift to cast
		local touchAimed = false
		s.slot.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			touchAimed = false -- (a drag that ended off the button never got its Activated)
			local id = Combat.BarId(i)
			local sk = id and ClassesCfg.SkillById[id]
			if sk and sk.forms then
				-- 0.1.85: hold the Gear skill = the Gear wheel; a quick tap still casts it (Activated)
				task.delay(0.35, function()
					if input.UserInputState == Enum.UserInputState.Begin or input.UserInputState == Enum.UserInputState.Change then
						touchAimed = Combat.GearWheel(nil, input)
					end
				end)
				return
			end
			if id and id ~= "" and Combat.HoldSkill(id) then
				-- 0.1.365 hold skills (Jab Rush, Bounce Gatling): punch while the finger stays on the button
				touchAimed = Combat.TouchHold(id, input)
			elseif id and id ~= "" and Combat.AimableSkill(id) then
				touchAimed = Combat.TouchAim(id, i, input)
			end
		end)
		s.slot.Activated:Connect(function()
			if touchAimed then
				touchAimed = false -- the aim casts it when the finger lifts
				return
			end
			local id = Combat.BarId(i)
			local e = (Combat.HeldSkills())[i]
			if id and id ~= "" then
				Combat.CastSkill(id)
			elseif e then
				UI.Toast(e.skill.fruit and ("Needs Fruit Mastery " .. (e.skill.mastery or 1)) or (e.skill.name .. ": learn it in the Skills window"), "bad")
			else
				Panels.Open("Skills", { tab = "Sets" })
			end
		end)
		s.slot.MouseEnter:Connect(function()
			local id = Combat.BarId(i)
			Readability.HoverSkill = (id and id ~= "") and id or nil
		end)
		s.slot.MouseLeave:Connect(function()
			Readability.HoverSkill = nil
		end)
		UI.Tooltip(s.slot, function()
			local p = State.profile
			local e = (Combat.HeldSkills())[i]
			local sk = e and e.skill
			if not sk then
				return "Empty: nothing in hand has a skill here", T.TextSoft
			end
			local lvText = sk.fruit and ("Mastery " .. (p.fruit and p.fruit.mastery or 0)) or ("Lv." .. (p.skills[sk.id] or 0))
			return string.format("<b>%s</b>  %s\n%s\nSP %d  •  Cooldown %ss", sk.name, lvText, sk.desc or "", sk.sp, sk.cd), skillColor(sk)
		end)
	end
	-- GUI v2 phase B (owner rule 9): on PC the skills leave the row above the hotbar and stack in a list (0.1.309, owner:
	-- on the RIGHT edge, mirrored: name plate then the slot):
	-- the slot (icon, key cap, cooldown) at 70% + the skill's name on a dark plate. HUD.Layout moves the holders between
	-- the row (phones / small windows) and this list (HUD.SetSkillList).
	local list = New("Frame", { Name = "SkillList", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -24), Size = UDim2.fromOffset(SKILL_ROW_W, 1), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false, Parent = UI.Root })
	local ll = UI.List(list, Enum.FillDirection.Vertical, 4)
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.VerticalAlignment = Enum.VerticalAlignment.Bottom
	HUD.skillList = list
	for i, s in ipairs(skillSlots) do
		local r = New("Frame", { Name = "Skill" .. i, LayoutOrder = i, Size = UDim2.fromOffset(SKILL_ROW_W, SKILL_ROW_H), BackgroundTransparency = 1, Visible = false, Parent = list })
		local plate = New("Frame", { Name = "Plate", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -(SKILL_ROW_H - 6), 0.5, 1), Size = UDim2.new(1, -(SKILL_ROW_H - 6), 0, SKILL_ROW_H - 16), BackgroundColor3 = T.Panel, BackgroundTransparency = 0.12, BorderSizePixel = 0, Parent = r })
		UI.CubeFrame(plate, { fill = false, edge = 2 })
		s.listName = UI.Text(plate, "", 12, Color3.new(1, 1, 1), "Display", { Name = "SkillName", Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -16, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4 })
		-- 0.1.369 story names: long names ("Gomu Gomu no Jet Gatling") wrap onto 2 lines and shrink to fit the row (Studio:
		-- the 117 px label cut them off at one line); short names keep size 12 on one line
		s.listName.TextScaled = true
		s.listName.TextWrapped = true
		s.listName.TextTruncate = Enum.TextTruncate.None
		New("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 1, Parent = s.listName })
		s.row = r
		s.rowScale = New("UIScale", { Scale = 1, Parent = s.holder })
	end
	-- a little gap between skills and items
	New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(8, 4), LayoutOrder = 50, Parent = main })
	New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(8, 4), LayoutOrder = 50, Parent = second })
	-- v0.25.55 (owner reference): F1 = HP potion, F2 = SP potion. A gear on each slot opens the picker (which potion +
	-- auto drink below %), the threshold sits above the slot
	itemSlots = {}
	for i = 1, 2 do
		local kind = i == 1 and "hp" or "sp"
		local s = makeSlot(main, "F" .. i, 100 + i)
		s.kind = kind
		itemSlots[i] = s
		s.pct = UI.Text(s.holder, "", 10, T.Gold, "Number", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 0, -1), Size = UDim2.new(1, -14, 0, 12), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false }) -- v0.25.99: left of the gear (centered it ran under it)
		New("UIStroke", { Color = T.Edge, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = s.pct })
		local gear = New("ImageButton", { BackgroundColor3 = T.PanelDeep, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -3, 0, 3), Size = UDim2.fromOffset(20, 20), ZIndex = 9, Parent = s.holder })
		UI.Corner(gear, 10)
		UI.Stroke(gear, T.Edge, 1.5)
		UI.Icon(gear, "gear", 16, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 10 })
		gear.Activated:Connect(function()
			Panels.Open("Potion", { kind = kind })
		end)
		s.slot.Activated:Connect(function()
			Combat.UsePotion(kind)
		end)
		UI.Tooltip(s.slot, function()
			local _, show = Combat.PotionPick(kind)
			local def = ItemDB.Get(show or "")
			return "<b>" .. (kind == "hp" and "HP potion" or "SP potion") .. "</b>  [F" .. i .. "]\n" .. (def and def.name or "") .. "\nGear: pick the potion and when it drinks by itself", kind == "hp" and T.Red or T.Ocean
		end)
	end
	-- the skill row stays lined up over the set buttons: spacers for the potion slots
	for i = 1, 2 do
		New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(SLOT, SLOT), LayoutOrder = 100 + i, Parent = second })
	end

	-- v0.25.3 (owner): reads AUTO or MANUAL (not "AUTO ON"), with a pixel icon above the word
	-- v0.25.28 (owner reference: a switch): dark plate, the word on the left, a sliding switch on the right
	autoBtn = UI.Button(main, "MANUAL", T.PanelTop, UDim2.fromOffset(132, SLOT), function()
		Combat.ToggleAuto()
	end)
	autoBtn.Parent.LayoutOrder = 220
	autoBtn.TextXAlignment = Enum.TextXAlignment.Left
	local pad = autoBtn:FindFirstChildOfClass("UIPadding")
	if pad then
		pad.PaddingRight = UDim.new(0, 50)
	end
	local track = New("Frame", { Name = "SwitchTrack", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 44, 0.5, 0), Size = UDim2.fromOffset(40, 22), BackgroundColor3 = T.Grey, ZIndex = autoBtn.ZIndex + 2, Parent = autoBtn })
	UI.Stroke(track, T.Edge, 2)
	New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), ZIndex = autoBtn.ZIndex + 3, Parent = track })
	local knob = New("Frame", { Name = "Knob", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = Color3.fromRGB(246, 234, 204), ZIndex = autoBtn.ZIndex + 4, Parent = track })
	UI.Stroke(knob, T.Edge, 2)
	New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromOffset(5, 5), Position = UDim2.fromOffset(2, 2), ZIndex = autoBtn.ZIndex + 5, Parent = knob })
	HUD.autoSwitch = { track = track, knob = knob }
	UI.Tooltip(autoBtn, function()
		return State.auto and "<b>AUTO</b>  [" .. Hotkeys.Label("Auto") .. "]\nFights monsters within your search range (gear button), uses ticked skills and eats food. Tap for MANUAL."
			or "<b>MANUAL</b>  [" .. Hotkeys.Label("Auto") .. "]\nYou aim and attack yourself. Tap for AUTO.", T.Green
	end)
	New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(132, SLOT), LayoutOrder = 220, Parent = second })
	-- v0.25.44 (owner): a gear right of the switch opens the Auto Battle settings (search range, eat below)
	local gearBtn, gh = UI.Button(main, "", T.PanelTop, UDim2.fromOffset(40, SLOT), function()
		Panels.Toggle("AutoBattle")
	end)
	gh.LayoutOrder = 221
	UI.Icon(gearBtn, "gear", 30, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = gearBtn.ZIndex + 1 })
	UI.Tooltip(gearBtn, function()
		return "<b>Auto Battle settings</b>\nSearch range and when to eat", T.Green
	end)
	New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(40, SLOT), LayoutOrder = 221, Parent = second })
	if GameConfig.AutoBattle.Enabled == false then
		-- remake (owner): no Auto Battle, so no AUTO / MANUAL switch or its gear (and no spacers above them)
		autoBtn.Parent.Visible = false
		gh.Visible = false
		for _, ch in ipairs(second:GetChildren()) do
			if ch:IsA("Frame") and (ch.LayoutOrder == 220 or ch.LayoutOrder == 221) then
				ch.Visible = false
			end
		end
	end

	-- ammo (slingshot classes): the loaded bullet, tap to pick another kind
	local ammoHolder = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(SLOT, SLOT + 4), LayoutOrder = 210, Visible = false, Parent = main })
	local ammoSpacer = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(SLOT, SLOT), LayoutOrder = 210, Visible = false, Parent = second })
	local ammoBtn = New("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(SLOT, SLOT), BackgroundColor3 = Color3.new(1, 1, 1), Parent = ammoHolder })
	UI.Corner(ammoBtn, SLOT)
	New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.PanelDeep), Rotation = 90, Parent = ammoBtn })
	UI.Stroke(ammoBtn, T.Gold, 3)
	UI.Tactile(ammoBtn)
	local ammoIcon = HUD.Pellet(ammoBtn, Color3.new(1, 1, 1), 34)
	local ammoCount = UI.Text(ammoBtn, "", 13, T.Text, "Number", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -1), Size = UDim2.fromOffset(50, 14), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
	HUD.ammo = { holder = ammoHolder, spacer = ammoSpacer, btn = ammoBtn, icon = ammoIcon, count = ammoCount }
	-- v0.25.81 (owner): one ammo only (Musket Ball): the button just shows how many are left
	ammoBtn.Activated:Connect(function()
		local p = State.profile
		local a = AmmoCfg.ById[AmmoCfg.Default]
		UI.Toast((p and ammoCount(p, a) or 0) .. " " .. a.name .. "s left. Buy more at the General Store; bandits and gunners drop them.", "info")
	end)
	UI.Tooltip(ammoBtn, function()
		local a = AmmoCfg.ById[AmmoCfg.Default]
		return "<b>" .. a.name .. "s</b>\n" .. a.desc .. "\nGeneral Store, or dropped by bandits and gunners.", Color3.fromRGB(200, 200, 210)
	end)

	if UI.IsMobile then
		-- 0.1.216 (owner): with a slingshot in hand the button CHARGES: hold to stretch, let go = shoot at your target
		-- or the nearest monster (Combat.SlingButtonAim, the ring follows it); a quick tap is still the plain shot
		local SlingCharge = require(script.Parent.Parent.Controllers.SlingCharge)
		local slingTouch, slingShotAt = nil, 0
		-- the press that began a charge ends it (Activated or the input's own end, whichever comes first)
		local function slingLetGo()
			slingTouch = nil
			if SlingCharge.Charging() then
				slingShotAt = os.clock()
				SlingCharge.Release()
			end
		end
		local atk = UI.Button(UI.Root, "⚔️", T.Red, UDim2.fromOffset(110, 110), function()
			if slingTouch then
				return slingLetGo()
			end
			if os.clock() - slingShotAt < 0.3 or SlingCharge.TouchShotJustFired() then
				return -- this press was a charged shot
			end
			Combat.AttackNearest()
		end)
		atk.InputBegan:Connect(function(io)
			if io.UserInputType ~= Enum.UserInputType.Touch and io.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			-- 0.1.217: a press that already ended (its end event got lost) no longer blocks the button
			local held = slingTouch and slingTouch.UserInputState
			if held and held ~= Enum.UserInputState.End and held ~= Enum.UserInputState.Cancel then
				return
			end
			slingTouch = nil
			if SlingCharge.Ready() then
				SlingCharge.Cancel() -- a stretch left over from another finger: the button takes the band over
				slingTouch = io
				SlingCharge.Begin(io)
				SlingCharge.SetAim(Combat.SlingButtonAim)
			end
		end)
		-- the finger may slide off the button before it lets go: listen to the input itself, not the button
		UserInputService.InputEnded:Connect(function(io)
			if slingTouch and io == slingTouch then
				slingLetGo()
			end
		end)
		atk.Parent.AnchorPoint = Vector2.new(1, 1)
		atk.Parent.Position = UDim2.new(1, -24, 1, -180) -- (0.1.323, S2 QA: at -130 it sat 18 px over Roblox's Jump button)
		attackHolder = atk.Parent
		HUD.attackBtn = atk -- C3 Controllers/TutorialHints pulses it
		-- 0.1.324 (S2 QA phone check: the attack button moved up over the LOCK button): the touch LOCK (ShiftLock) and
		-- BLOCK (Guard) buttons live in their own ScreenGuis at fixed pixels; stack them above the attack button from
		-- its real screen box, right edges lined up: BLOCK -> LOCK -> attack -> Jump
		local function stackSide()
			local okA, top, right = pcall(function()
				return atk.AbsolutePosition.Y, atk.AbsolutePosition.X + atk.AbsoluteSize.X
			end)
			local cam = workspace.CurrentCamera
			if not okA or not cam or atk.AbsoluteSize.Y < 1 then
				return
			end
			local vp = cam.ViewportSize
			-- (0.1.325, S2 QA: the Haki row sits right above the attack button on touch: LOCK / BLOCK go above it)
			local toki = UI.Root:FindFirstChild("TokiBars")
			if toki and toki.Visible and toki.AbsoluteSize.Y > 0 then
				-- (0.1.326, S2 QA: the TokiBars frame is ~60 px taller than its rings, BLOCK went up into the currency
				-- row: use the top of the visible ring frames inside it)
				for _, c in ipairs(toki:GetChildren()) do
					if c:IsA("GuiObject") and c.Visible and c.AbsoluteSize.Y > 0 then
						top = math.min(top, c.AbsolutePosition.Y)
					end
				end
			end
			-- (0.1.328, S2 QA: the stack sat 65 px too high: AbsolutePosition is in GUI space (top-bar inset excluded,
			-- even in IgnoreGuiInset guis), so the distance to the screen bottom is (viewport - inset) - top)
			local inset = 0
			pcall(function()
				inset = GuiService:GetGuiInset().Y
			end)
			local y = vp.Y - inset - top + 8
			for _, name in ipairs({ "ShiftLockButton", "GuardButton" }) do
				local g = player.PlayerGui:FindFirstChild(name)
				local holder = g and g:FindFirstChildWhichIsA("GuiObject")
				if holder then
					holder.AnchorPoint = Vector2.new(1, 1)
					holder.Position = UDim2.new(1, -math.max(4, vp.X - right), 1, -y)
					y += holder.AbsoluteSize.Y + 8
				end
			end
		end
		atk:GetPropertyChangedSignal("AbsolutePosition"):Connect(stackSide)
		atk:GetPropertyChangedSignal("AbsoluteSize"):Connect(stackSide)
		task.spawn(function()
			local toki = UI.Root:WaitForChild("TokiBars", 20)
			if toki then
				toki:GetPropertyChangedSignal("Visible"):Connect(stackSide)
				toki:GetPropertyChangedSignal("AbsolutePosition"):Connect(stackSide)
				toki:GetPropertyChangedSignal("AbsoluteSize"):Connect(stackSide)
				local function watch(c) -- (a ring showing / hiding moves the row's top)
					if c:IsA("GuiObject") then
						c:GetPropertyChangedSignal("Visible"):Connect(stackSide)
						c:GetPropertyChangedSignal("AbsolutePosition"):Connect(stackSide)
					end
				end
				for _, c in ipairs(toki:GetChildren()) do
					watch(c)
				end
				toki.ChildAdded:Connect(watch)
			end
		end)
		task.spawn(function()
			for _, name in ipairs({ "ShiftLockButton", "GuardButton" }) do
				player.PlayerGui:WaitForChild(name, 20)
			end
			task.wait(0.2)
			stackSide()
		end)
		atk.TextScaled = false
		atk.TextSize = 46
		-- 0.1.227 (owner): the Bounce Rocket on touch. With the Bounce fruit in hand a ROCKET button shows by the attack
		-- button; the arms grab the spot at the screen centre (the pink marker): tap = pulled there, hold = soar past
		local Rocket = require(script.Parent.Parent.Controllers.BounceRocket)
		local rk = UI.Button(UI.Root, "ROCKET", T.Pink, UDim2.fromOffset(84, 84), function() end)
		rk.TextScaled = false
		rk.TextSize = 13
		rk.Parent.AnchorPoint = Vector2.new(1, 1)
		rk.Parent.Position = UDim2.new(1, -214, 1, -130)
		rk.Parent.Visible = false
		rocketHolder = rk.Parent
		HUD.rocketBtn = rk
		local rkTouch
		rk.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
				rkTouch = io
				Rocket.Begin("T", io)
			end
		end)
		UserInputService.InputEnded:Connect(function(io)
			if rkTouch and io == rkTouch then
				rkTouch = nil
				Rocket.Release("T")
			end
		end)
		RunService.Heartbeat:Connect(function()
			local want = Rocket.Ready()
			if rocketHolder.Visible ~= want then
				rocketHolder.Visible = want
			end
		end)
	end
end

function HUD.NewHighlight()
	-- 0.1.88b (owner): no red target outline/fill on the monster, it hid the parry tells (the target bar shows who)
	return New("Highlight", { Enabled = false, FillTransparency = 1, FillColor = T.Red, OutlineColor = T.Red, OutlineTransparency = 1, DepthMode = Enum.HighlightDepthMode.Occluded })
end

-- the highlight dies with a monster model that gets destroyed; recreate it when that happens
local function setHighlight(model)
	if HUD.highlight.Parent == model then
		return
	end
	local ok = pcall(function()
		HUD.highlight.Parent = model
	end)
	if not ok then
		HUD.highlight = HUD.NewHighlight()
		HUD.highlight.Parent = model
	end
end

local function pctText(v)
	v *= 100
	return (v >= 10 and string.format("%d%%", math.floor(v + 0.5))) or (v >= 1 and string.format("%.1f%%", v)) or string.format("%.2f%%", v)
end

function HUD.updateBossPanel(tgt, underIntro)
	local bf = HUD.bossFrame
	if not bf then
		return
	end
	local isBoss = tgt and tgt:GetAttribute("Boss")
	bf.Visible = isBoss and true or false
	if not isBoss then
		return
	end
	local focus = tgt:GetAttribute("BossFocus")
	local ty = focus and DamageTypes.Info[focus]
	HUD.bossFocus.Text = ty and ("WEAK TO: " .. string.upper(ty.name) .. " x" .. string.format("%.1f", DamageTypes.Weak)) or ""
	HUD.bossFocus.TextColor3 = ty and ty.color or T.Text
	local share = {}
	for entry in string.gmatch(tgt:GetAttribute("DmgShare") or "", "[^;]+") do
		local name, uid, v = string.match(entry, "^(.-)|(%d+)|([%d%.]+)$")
		if name then
			table.insert(share, { name, tonumber(uid), tonumber(v) })
		end
	end
	local drops = {}
	for entry in string.gmatch(tgt:GetAttribute("BossDrops") or "", "[^;]+") do
		local name, v = string.match(entry, "^(.-)|([%d%.e%-]+)$")
		if name then
			table.insert(drops, { name, tonumber(v) or 0 })
		end
	end
	-- you always show: your row takes the 6th line when you are further down
	for i, s in ipairs(share) do
		if s[2] == player.UserId and i > 6 then
			share[6] = s
		end
	end
	for i, row in ipairs(HUD.bossRows) do
		local s, d = share[i], drops[i]
		local me = s and s[2] == player.UserId
		row.n.Text = s and (s[1]) or ""
		row.p.Text = s and pctText(s[3]) or ""
		row.n.TextColor3 = me and Color3.fromRGB(255, 215, 90) or T.Text
		row.p.TextColor3 = row.n.TextColor3
		row.dn.Text = d and d[1] or ""
		row.dp.Text = d and pctText(d[2]) or ""
		row.dp.TextColor3 = (d and d[2] < 0.05) and Color3.fromRGB(255, 200, 80) or Color3.fromRGB(150, 230, 150)
	end
	local n = math.max(#drops, math.min(6, #share), 1)
	bf.Size = UDim2.fromOffset(bf.Size.X.Offset, 48 + n * 19)
	-- under the boss intro bar (its box ends at 192 in its own scaled frame) or under the HUD target bar
	-- (0.1.345: on phones the boss intro bar moves right of the quest tracker by UI.BossShift screen px: follow it)
	local shift = (underIntro and UI.BossShift or 0) / math.max(0.01, UI.GetScale and UI.GetScale() or 1)
	bf.Position = underIntro and UDim2.new(0.5, shift, 0, 200) or UDim2.new(0.5, 0, 0, targetFrame.Position.Y.Offset + targetFrame.Size.Y.Offset + 6)
end

local function buildTarget()
	targetFrame = glass(UI.Root, UDim2.fromOffset(380, 70), UDim2.new(0.5, 0, 0, 88), Vector2.new(0.5, 0))
	targetFrame.Visible = false
	UI.Pad(targetFrame, 8)
	-- 🪤 Capture: shows when the target can be tamed, is below the HP threshold, and you carry Sea Bait
	local cap, capHolder = UI.Button(UI.Root, "🪤 Capture", T.Green, UDim2.fromOffset(150, 40), function()
		local t = State.target
		if t then
			local res = Net.Request("CapturePet", { target = t })
			UI.Toast(res.msg or (res.ok and "Tamed!" or "Failed"), res.ok and "good" or "bad")
			if res.ok then
				Audio.Play("PetCapture") -- 0.1.391: the bait bag snaps shut
			end
		end
	end)
	capHolder.AnchorPoint = Vector2.new(0.5, 0)
	capHolder.Visible = false
	HUD.captureBtn = capHolder
	local _ = cap
	HUD.targetName = UI.Text(targetFrame, "", 20, T.Text, "Display", { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 24) })
	local hp = UI.Bar(targetFrame, T.Red, UDim2.new(1, 0, 0, 20), "")
	hp.back.Position = UDim2.fromOffset(0, 30)
	HUD.targetHp = hp
	-- v0.25.137 (owner reference): boss panel under the target bar: DAMAGE PROGRESS (share per player, yours gold)
	-- left, ITEM DROPS (chance) right, focus type on top
	-- v0.25.138 (owner): no panel, just text floating over the game like the reference (dark outline for contrast)
	local bf = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(560, 150), Position = UDim2.new(0.5, 0, 0, 164), AnchorPoint = Vector2.new(0.5, 0), Visible = false, Parent = UI.Root })
	HUD.bossFrame = bf
	HUD.bossFocus = UI.Text(bf, "", 13, T.Text, "Display", { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 16) })
	UI.Text(bf, "DAMAGE PROGRESS", 13, Color3.fromRGB(255, 220, 120), "Display", { Position = UDim2.fromOffset(0, 20), Size = UDim2.new(0.48, 0, 0, 16) })
	UI.Text(bf, "ITEM DROPS", 13, Color3.fromRGB(255, 220, 120), "Display", { Position = UDim2.new(0.52, 0, 0, 20), Size = UDim2.new(0.48, 0, 0, 16), TextXAlignment = Enum.TextXAlignment.Right })
	HUD.bossRows = {}
	for i = 1, 6 do
		local y = 22 + i * 19
		HUD.bossRows[i] = {
			n = UI.Text(bf, "", 14, T.Text, "Display", { Position = UDim2.fromOffset(0, y), Size = UDim2.new(0.34, 0, 0, 17), TextTruncate = Enum.TextTruncate.AtEnd }),
			p = UI.Text(bf, "", 14, T.Text, "Number", { Position = UDim2.new(0.34, 0, 0, y), Size = UDim2.new(0.14, 0, 0, 17), TextXAlignment = Enum.TextXAlignment.Right }),
			dn = UI.Text(bf, "", 14, T.Text, "Display", { Position = UDim2.new(0.52, 0, 0, y), Size = UDim2.new(0.34, 0, 0, 17), TextTruncate = Enum.TextTruncate.AtEnd }),
			dp = UI.Text(bf, "", 14, T.Text, "Number", { Position = UDim2.new(0.86, 0, 0, y), Size = UDim2.new(0.14, 0, 0, 17), TextXAlignment = Enum.TextXAlignment.Right }),
		}
	end
	for _, d in ipairs(bf:GetDescendants()) do
		if d:IsA("TextLabel") then
			d.TextStrokeTransparency = 0.15
			d.TextStrokeColor3 = Color3.fromRGB(10, 8, 20)
		end
	end
	-- Enabled only while there is a target: a Highlight with no Adornee outlines its Parent (the whole workspace!)
	-- Lives INSIDE the target model (so it can only ever outline that model) and is unparented when there is no target.
	-- Parented to workspace with no Adornee, a Highlight outlines the entire map.
	HUD.highlight = HUD.NewHighlight()
end

local function buildLoot()
	lootFeed = New("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -24), Size = UDim2.fromOffset(340, 260), BackgroundTransparency = 1, Parent = UI.Root })
	UI.List(lootFeed, nil, 5, Enum.HorizontalAlignment.Left).VerticalAlignment = Enum.VerticalAlignment.Bottom
end

-- ===== loot that flies =====
local function bump(gui)
	if not gui then
		return
	end
	local sc = gui:FindFirstChild("LootPop") or New("UIScale", { Name = "LootPop", Parent = gui })
	sc.Scale = 1.25
	UI.Tween(sc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
end

function HUD.FlyLoot(data)
	-- 3D first: the drops hop out of the monster and fly into you (VFX.LootMagnet), then the HUD flight below
	pcall(function()
		local VFXc = require(script.Parent.Parent.Controllers.VFX)
		local n = ((data.beli and data.beli > 0) and 5 or 0) + #(data.items or {}) * 2
		if n > 0 and typeof(data.pos) == "Vector3" then
			VFXc.LootMagnet(data.pos, n, { Color3.fromRGB(255, 205, 70), Color3.fromRGB(255, 240, 150), Color3.fromRGB(170, 230, 255) })
		end
	end)
	-- v0.25.8 (owner): drops fly into the character only (no more flight to the money counter / Bag tile);
	-- the sounds play as they reach you
	task.delay(0.55, function()
		if data.beli and data.beli > 0 then
			Audio.Play("Coin", { volume = 0.7, pitch = 0.95 + math.random() * 0.1 })
			if money then
				bump(money)
			end
		end
		if data.items and #data.items > 0 then
			Audio.Play("Pickup", { volume = 0.6 })
		end
	end)
end

function HUD.Loot(data)
	pcall(HUD.FlyLoot, data)
	local function add(text, rarityId, quiet, def)
		local tier = Rarity.Get(rarityId)
		local f = New("Frame", { Size = UDim2.fromOffset(0, 34), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Color3.new(1, 1, 1), Parent = lootFeed })
		UI.Corner(f, 12)
		UI.RarityStyle(f, rarityId)
		UI.Pad(f, 6)
		-- 0.1.373 (owner: items are 3D models): the item turning at the front of its loot line
		local pic = def and UI.ItemModelView(f, def, 32, { always = true, speed = 2, props = { Position = UDim2.fromOffset(-2, -5), ZIndex = f.ZIndex + 1 } })
		UI.Text(f, text, 17, T.Text, "Bold", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), Position = UDim2.fromOffset(pic and 34 or 0, 0), TextWrapped = false })
		UI.Pop(f, 0.5)
		if tier.rank >= 4 and not quiet then
			Audio.Play("Rarity" .. tier.id)
		end
		task.delay(3, function()
			UI.Tween(f, 0.3, { BackgroundTransparency = 1 })
			task.wait(0.3)
			f:Destroy()
		end)
	end
	if data.beli and data.beli > 0 then
		-- gold style only: the Legendary jingle on every coin drop was the shrill "ping" the owner heard (v0.24.12)
		add("+" .. UI.Format(data.beli) .. " " .. UI.CurrencyIcon, "Legendary", true)
		-- kill combo: each loot within 4 s of the last plays the coin a little higher (resets when you stop)
		local now = os.clock()
		HUD.killStreak = (now - (HUD.lastLootAt or 0) < 4) and math.min((HUD.killStreak or 0) + 1, 12) or 0
		HUD.lastLootAt = now
		if not data.pos then
			Audio.Play("Coin", { pitch = 0.85 + math.min(HUD.killStreak, 5) * 0.02, volume = 0.7 })
		end
	end
	for _, it in ipairs(data.items or {}) do
		local def = ItemDB.Get(it.id)
		local reveal = not it.card and ItemReveal.Worth(def) -- v0.25.92: Rare+ items get the full-screen GET! moment
		add((it.card and "🃏 " or "") .. (def and def.name or it.id) .. "  x" .. it.qty, def and def.rarity or "Common", reveal, def)
		if reveal then
			ItemReveal.Play(def)
		end
		if it.card then
			if def then
				CardReveal.Play(def)
			else
				Audio.Play("CardDrop")
				UI.Banner("Card Drop!", it.id, Rarity.Get().color)
			end
		end
	end
	local frames = {}
	for _, c in ipairs(lootFeed:GetChildren()) do
		if c:IsA("Frame") then
			table.insert(frames, c)
		end
	end
	for i = 1, #frames - 4 do
		frames[i]:Destroy()
	end
end

local buffIcons = { IronBody = "🛡", EagleEye = "🦅", HeatedLeg = "🔥", MirageVeil = "🌫", Adrenaline = "💉", SteelFrame = "🔩", Food = "🍖", Cuisine = "🌶", Feast = "🍗" }
local lastBuffs
local function refresh()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		local r = hum.Health / math.max(1, hum.MaxHealth)
		bars.hp:Set(r, UI.Format(hum.Health) .. " / " .. UI.Format(hum.MaxHealth))
		if not vitals then -- GUI v2: HP stays red (rule 2: red / blue bars)
			bars.hp:SetColor(r < 0.3 and T.Red or (r < 0.6 and T.Gold or T.Green))
		end
	end
	local sp, maxSp = player:GetAttribute("SP") or 0, player:GetAttribute("MaxSP") or 1
	bars.sp:Set(sp / maxSp, UI.Format(sp) .. " / " .. UI.Format(maxSp))
	local be, bn = player:GetAttribute("BaseExp") or 0, player:GetAttribute("BaseExpNext") or 1
	local je, jn = player:GetAttribute("JobExp") or 0, player:GetAttribute("JobExpNext") or 1
	ring.target.base = math.clamp(be / math.max(1, bn), 0, 1)
	ring.target.job = math.clamp(je / math.max(1, jn), 0, 1)
	ring.lvl.Text = (vitals and "LV " or "") .. tostring(player:GetAttribute("Level") or 1)
	local faction = player:GetAttribute("Faction") or "None"
	local clsId = player:GetAttribute("Class") or "Brawler"
	local cls = Classes[clsId]
	local fruitId = player:GetAttribute("Fruit")
	local fruitDef = fruitId and FruitsCfg.ById[fruitId]
	local guild = player:GetAttribute("GuildName")
	local guildColor = faction == "Marine" and T.Marine or (faction == "Pirate" and T.Pirate or T.Gold)
	bars.cls.RichText = true
	bars.cls.Text = (fruitDef and (fruitDef.icon .. " ") or "") .. (cls and cls.icon or "") .. " " .. UI.Colored(player:GetAttribute("ClassName") or "", cls and cls.color or T.Text)
		.. "  •  Arts Lv." .. (player:GetAttribute("JobLevel") or 1) .. (guild and ("  •  " .. UI.Colored(guild, guildColor)) or "")
	ring.jobColor = cls and (cls.ringColor or cls.color) or T.Purple
	ring.face.BackgroundColor3 = (cls and cls.color or T.Ocean):Lerp(Color3.fromRGB(10, 10, 20), 0.6)
	ring.setFaceFx(cls and cls.color or T.Ocean)
	bars.expText.Text = string.format("EXP %.1f%%", ring.target.base * 100)
	bars.jobText.Text = string.format("JOB %.1f%%", ring.target.job * 100)
	bars.jobText.TextColor3 = ring.jobColor
	ring.faceStroke.Color = faction == "Marine" and T.Marine or (faction == "Pirate" and T.Pirate or T.Gold)
	local beliNow = player:GetAttribute("Beli") or 0
	money.Text = beliNow >= 1000000 and UI.Short(beliNow) or UI.Format(beliNow)
	-- attribute (live) or the synced profile, whichever arrives first
	local prof = State.profile
	local pearls = player:GetAttribute("Pearls") or (prof and ((prof.pearls or 0) + (prof.pearlsBound or 0))) or 0
	HUD.pearls.Text = UI.Format(pearls)
	if faction == "Pirate" then
		setPillIcon(bounty.icon, "☠")
		bounty.label.Text = UI.Short(player:GetAttribute("Bounty") or 0)
		bounty.label.TextColor3 = T.Pirate
	elseif faction == "Marine" then
		setPillIcon(bounty.icon, "⚓")
		bounty.label.Text = UI.Format(player:GetAttribute("Merit") or 0) .. " Merit"
		bounty.label.TextColor3 = T.Marine
	else
		setPillIcon(bounty.icon, "🏳")
		bounty.label.Text = "Civilian"
		bounty.label.TextColor3 = T.TextSoft
	end
	-- remake R1: the pill only shows once you have picked a side (Civilian = nothing to show)
	bounty.seg.Visible = faction == "Pirate" or faction == "Marine"
	local pts = (player:GetAttribute("StatPoints") or 0) + (player:GetAttribute("SkillPoints") or 0)
	-- unspent points show as red badges on the Stats / Skills tiles (the long "+ POINTS" button is gone)
	pointsBtn.Parent.Visible = false
	local _ = pts
	-- 0.1.68: one badge on the Skills tile for all three pages (Skills / Stats / Talents)
	for panel, n in pairs({ Skills = (player:GetAttribute("StatPoints") or 0) + (player:GetAttribute("SkillPoints") or 0) + (player:GetAttribute("TalentPicks") or 0) + (player:GetAttribute("FruitPoints") or 0) + (player:GetAttribute("FavorPoints") or 0) }) do
		-- 0.1.78: the right tile row is hidden; the GPO "Menu" tab carries the same badge
		for _, badge in ipairs({ HUD.badges and HUD.badges[panel] or false, vitals and vitals.tabBadges.MenuHub or false }) do
			if not badge then
				continue
			end
			badge.Visible = n > 0
			local lbl = badge:FindFirstChild("Label")
			if lbl then
				lbl.Text = n > 99 and "99+" or tostring(n)
			end
		end
	end
	-- buffs
	local buffs = player:GetAttribute("Buffs") or ""
	if buffs ~= lastBuffs then
		lastBuffs = buffs
		for _, c in ipairs(buffRow:GetChildren()) do
			if c:IsA("GuiObject") and c.Name ~= "Statuses" then
				c:Destroy()
			end
		end
		for id in string.gmatch(buffs, "[^,]+") do
			local b = glass(buffRow, UDim2.fromOffset(30, 30), UDim2.new())
			UI.Text(b, buffIcons[id] or "✨", 18, T.Text, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
			UI.Pop(b)
		end
	end
	-- 0.1.207 hotbar slots: the thing in hand lit gold; tools tinted sea blue; empty slots only with the Backpack open
	local p = State.profile
	local layout = p and Hotbar.Layout(p) or {}
	local held = Combat.Held()
	local bpOpen = Backpack.IsOpen()
	for n, s in ipairs(setSlots) do
		local key = layout[n] or ""
		local r = p and key ~= "" and Hotbar.Resolve(p, key) or nil
		local img = r and Backpack.IconOf(r)
		local iconKey = key .. "|" .. tostring(img)
		if s.lastIcon ~= iconKey then
			s.lastIcon = iconKey
			s.icon.Image = img or ""
			s.icon.Visible = img ~= nil
			s.name.Text = (r and not img) and r.name or ""
		end
		local on = r ~= nil and key == held
		-- QuestGuide: "Hotbar:<key>" (the Ship in a Bottle for the sail steps), GuideHeld = it is in your hands
		if s.guideKey ~= key then
			s.guideKey = key
			UI.GuideTag(s.slot, key ~= "" and ("Hotbar:" .. key) or nil)
		end
		if s.slot:GetAttribute("GuideHeld") ~= on then
			s.slot:SetAttribute("GuideHeld", on)
		end
		s.sp.Text = r and ((r.kind == "weapon" or r.def) and "" or string.upper(r.kind == "fists" and "FISTS" or r.kind == "fruit" and "FRUIT" or r.kind == "toki" and string.sub(r.toki, 1, 4) or "")) or ""
		local sec = Hotbar.Section(r)
		s.sp.TextColor3 = on and T.Gold or (sec and sec.color:Lerp(T.TextSoft, 0.35) or T.TextSoft)
		if s.secBar then
			s.secBar.Visible = sec ~= nil
			s.secBar.BackgroundColor3 = sec and sec.color or T.Edge
		end
		local tool = r and r.kind == "tool"
		local top = tool and T.PanelTop:Lerp(T.Ocean, 0.4) or T.PanelTop
		s.grad.Color = on and ColorSequence.new(T.PanelTop:Lerp(T.Gold, 0.35), T.PanelDeep:Lerp(T.Gold, 0.12)) or ColorSequence.new(r and top or T.PanelDeep, T.PanelDeep)
		s.stroke.Color = on and T.Focus or T.Edge
		s.stroke.Thickness = on and 2.5 or 2
		s.stroke.Transparency = on and 0 or 0.15
		s.auto.Visible = false
		s.slot.BackgroundTransparency = r and 0 or 0.5
		local show = r ~= nil or bpOpen
		if s.holder.Visible ~= show then
			s.holder.Visible = show
		end
	end
	-- the skills of the picked set (E R F Z X C)
	local now = os.clock()
	local setList = Combat.HeldSkills()
	for i, s in ipairs(skillSlots) do
		local entry = setList[i]
		local id = entry and entry.skill.id
		local skill = entry and entry.skill or nil
		local iconId = skill and skillIconId(skill)
		s.icon.Image = iconId or ""
		s.icon.Visible = iconId ~= nil
		-- skill icons are full tiles already (gen_skill_icons.py): they fill the slot, no second frame inside it
		s.icon.Size = UDim2.fromScale(1, 1)
		-- with an icon the name moves to the tooltip; without one it stays as text
		s.name.Text = (skill and not iconId) and skill.name or ""
		s.sp.Text = skill and (skill.sp .. "SP") or ""
		s.sp.TextColor3 = Color3.fromRGB(150, 200, 255)
		local c = skillColor(skill)
		-- 0.1.141 UI cleanup: the skill's color tints the navy slot (bright fills competed with the icons)
		s.grad.Color = skill and ColorSequence.new(T.PanelTop:Lerp(c, 0.45), T.PanelDeep:Lerp(c, 0.15)) or ColorSequence.new(T.PanelTop, T.PanelDeep)
		s.slot.BackgroundTransparency = skill and 0 or 0.35
		local left = skill and ((State.cooldowns[id] or 0) - now) or 0
		s.cd.Size = UDim2.new(1, 0, skill and left > 0 and math.clamp(left / skill.cd, 0, 1) or 0, 0)
		s.cdText.Text = (skill and left > 0) and string.format(left < 1 and "%.1f" or "%d", left) or ""
		s.auto.Visible = false
		s.icon.ImageTransparency = (entry and not entry.ready) and 0.65 or 0
		local short = skill and (player:GetAttribute("SP") or 0) < skill.sp
		s.stroke.Color = short and T.Red or T.Edge
		s.stroke.Transparency = short and 0 or 0.15
		-- remake R1: empty skill slots are hidden (the slot keeps its key cap, so E R V... still read right)
		if s.holder.Visible ~= (skill ~= nil) then
			s.holder.Visible = skill ~= nil
		end
		if s.row then -- GUI v2 left skill list: the name, dimmed while on cooldown
			s.row.Visible = skill ~= nil
			-- 0.1.366 Bounce v2: a move while a Gear runs reads "Gomu Gomu no Jet Pistol" / "... Gigant ..." (Config/Bounce names)
			local shown = skill and skill.name or ""
			if skill and skill.fruit == "Bounce" then
				local BC = require(Shared.Config.Bounce)
				shown = BC.NameOf(skill.id, (BC.Gear3Inflated(player) and "Gear3") or (BC.Gear2On(player) and "Gear2") or nil) or shown
			end
			s.listName.Text = shown
			s.listName.TextTransparency = (left > 0 or (entry and not entry.ready)) and 0.45 or 0
		end
	end
	-- 0.1.215 PvP pill under the compass: only while PvP matters (FORCED, the OFF countdown, ON); blue in a safe plaza
	if HUD.pvpPill then
		local _, tone, short = Panels.PvPStatus()
		local show = tone ~= nil
		if HUD.pvpPill.Visible ~= show then
			HUD.pvpPill.Visible = show
		end
		if show and HUD.pvpPillText.Text ~= short then
			HUD.pvpPillText.Text = short
			HUD.pvpPill.BackgroundColor3 = tone == "safe" and Color3.fromRGB(40, 92, 150) or (tone == "off" and Color3.fromRGB(110, 60, 40) or Color3.fromRGB(150, 32, 38))
		end
	end
	-- dash cooldown sweep
	if HUD.dashSlot then
		local left = Combat.dashReadyAt - now
		HUD.dashSlot.cd.Size = UDim2.new(1, 0, left > 0 and math.clamp(left / Combat.DashCooldown(), 0, 1) or 0, 0)
		HUD.dashSlot.cdText.Text = left > 0 and string.format("%.1f", left) or ""
	end
	-- potion slots (v0.25.55): the potion it would drink now, how many are left, the auto-drink threshold
	for _, s in ipairs(itemSlots or {}) do
		local _, show = Combat.PotionPick(s.kind)
		local def = show and ItemDB.Get(show) or nil
		local _, byId = Combat.PotionsOwned(s.kind)
		local qty = def and byId[def.id] and byId[def.id].qty or 0
		local img = def and UI.ItemIconId(def)
		s.icon.Image = img or ""
		s.icon.Visible = img ~= nil
		s.icon.ImageTransparency = qty == 0 and 0.6 or 0
		s.name.Text = (def and not img) and def.name or ""
		s.count.Text = tostring(qty)
		s.count.TextColor3 = qty > 0 and T.Text or T.Red
		local pct = (p and p.settings and p.settings[s.kind .. "Pct"]) or Combat.POTION_PCT[s.kind]
		s.pct.Text = pct > 0 and ("<" .. pct .. "%") or "OFF"
		local c = s.kind == "hp" and T.Red or T.Ocean
		s.grad.Color = ColorSequence.new(T.PanelTop:Lerp(c, 0.4), T.PanelDeep:Lerp(c, 0.12)) -- 0.1.141: tinted, not a full fill
		s.stroke.Color = UI.Shade(c, -0.25)
		s.stroke.Transparency = 0
		s.slot.BackgroundTransparency = 0
	end
	-- ammo button: only for slingshot users
	if HUD.ammo and p then
		local wType = require(Shared.Modules.WeaponInfo).TypeOf(p)
		local shoots = AmmoCfg.Weapons[wType or ""] == true
		HUD.ammo.holder.Visible = shoots
		HUD.ammo.spacer.Visible = shoots
		if shoots then
			local a = AmmoCfg.ById[AmmoCfg.Default]
			tintPellet(HUD.ammo.icon, a.color)
			local n = ammoCount(p, a)
			HUD.ammo.count.Text = tostring(n)
			HUD.ammo.count.TextColor3 = n == 0 and T.Red or T.Text
		elseif picker then
			picker:Destroy()
			picker = nil
		end
	end
	autoBtn.Text = State.auto and "AUTO" or "MANUAL"
	autoBtn.TextColor3 = State.auto and Color3.fromRGB(150, 255, 150) or Color3.fromRGB(225, 222, 245)
	local sw = HUD.autoSwitch
	if sw and sw.on ~= State.auto then
		sw.on = State.auto
		UI.Tween(sw.knob, 0.15, { Position = State.auto and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0) }, Enum.EasingStyle.Back)
		UI.Tween(sw.track, 0.15, { BackgroundColor3 = State.auto and Color3.fromRGB(96, 196, 86) or T.Grey })
	end
	-- target
	-- v0.25.6 (owner): the target bar only while fighting it (its HP moved in the last 6 s) or for bosses, not
	-- whenever something is merely selected
	local tgt = State.target
	if tgt and tgt.Parent then
		local hpNow = tgt:GetAttribute("HP")
		if tgt ~= HUD.tgtSeen or hpNow ~= HUD.tgtHp then
			if tgt == HUD.tgtSeen then
				HUD.tgtHitAt = os.clock()
			end
			HUD.tgtSeen, HUD.tgtHp = tgt, hpNow
		end
	end
	local fighting = tgt and (tgt:GetAttribute("Boss") or os.clock() - (HUD.tgtHitAt or 0) < 6)
	-- v0.25.139 (owner): a monster you walked away from drops its bar (and the selection) instead of following you
	local myRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if tgt and tgt.Parent and tgt.PrimaryPart and myRoot then
		local d = (tgt.PrimaryPart.Position - myRoot.Position) * Vector3.new(1, 0, 1)
		if d.Magnitude > (tgt:GetAttribute("Boss") and 170 or 70) then
			fighting = false
			if d.Magnitude > (tgt:GetAttribute("Boss") and 220 or 90) then
				State.target = nil
				State.Fire("target")
			end
		end
	end
	-- the boss intro bar stays at the top while that boss lives (BossIntro): no second bar for it
	local bossBar = State.bossBar and State.bossBar.Parent and State.bossBar or nil
	if bossBar and tgt == bossBar then
		fighting = false
	end
	HUD.updateBossPanel(bossBar or (fighting and tgt and tgt.Parent and tgt:GetAttribute("Boss") and tgt) or nil, bossBar ~= nil)
	if tgt and tgt.Parent and tgt.PrimaryPart and fighting then
		targetFrame.Visible = true
		local mon = Monsters[tgt:GetAttribute("MonsterId") or ""]
		local lvl = tgt:GetAttribute("Level") or 1
		HUD.targetName.Text = (tgt:GetAttribute("Boss") and "👑 " or "") .. (mon and mon.name or tgt.Name) .. "  Lv." .. lvl
		HUD.targetName.TextColor3 = Rarity.LevelColor(player:GetAttribute("Level") or 1, lvl)
		local hp, max = tgt:GetAttribute("HP") or 0, tgt:GetAttribute("MaxHP") or 1
		HUD.targetHp:Set(hp / max, UI.Format(hp) .. " / " .. UI.Format(max))
		local tameable = PetsCfg.ByMonster[tgt:GetAttribute("MonsterId") or ""] ~= nil
		local hasBait = false
		for _, e in ipairs(p and p.inventory or {}) do
			if e.id == PetsCfg.Capture.BaitItem then
				hasBait = true
			end
		end
		HUD.captureBtn.Visible = tameable and hasBait and hp / max <= PetsCfg.Capture.MaxHpRatio
		HUD.captureBtn.Position = UDim2.new(0.5, 0, 0, targetFrame.Position.Y.Offset + targetFrame.Size.Y.Offset + 8)
		setHighlight(tgt)
	else
		targetFrame.Visible = false
		HUD.captureBtn.Visible = false
		setHighlight(tgt and tgt.Parent and tgt or nil) -- still outlined while selected
	end
end

-- Responsive layout: keeps the top-left cluster under Roblox's own top-bar buttons and switches to a compact
-- arrangement on small screens (phones in landscape). Re-run whenever the screen or the top bar changes.
function HUD.Layout()
	if not statusCard then
		return
	end
	local sc = UI.GetScale()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1600, 900)
	local canvas = vp / sc
	local compact = canvas.Y < 760 or canvas.X < 1300
	HUD.compact = compact
	local inset = 0
	pcall(function()
		inset = GuiService.TopbarInset.Max.Y
	end)
	local topY = math.floor(inset / sc) + 4
	-- v0.25.29 (owner reference): PC = quest + party top-left, the character card bottom-left beside the hotbar,
	-- currencies top-right. Phones / small windows keep the card on top (thumbstick bottom-left, no room for both).
	local rowW = 1080
	local okW, absW = pcall(function()
		return barRows.main.AbsoluteSize.X
	end)
	if okW and absW and absW > 0 then
		rowW = absW / sc
	end
	-- remake HUD: PC = vitals tubes bottom-left, hotbar centered (shifted right only when the screen is too narrow);
	-- phones / small windows = vitals top-left (the thumbstick is bottom-left), quest + party right of them
	local bottomCard = not compact and not UI.IsMobile
	HUD.bottomCard = bottomCard
	statusCard.Visible = false
	ring.frame.Visible = false
	local vh = VIT_H + 40
	local vf = vitals and vitals.frame
	-- GUI v2 phase B: the orb cluster shrinks on phones / small windows, HP / SP ride above the hotbar's rows
	local vScale = bottomCard and 1 or 0.75
	if vf then
		local us = vf:FindFirstChildOfClass("UIScale") or New("UIScale", { Parent = vf })
		us.Scale = vScale
	end
	local vw = VIT_W * vScale
	HUD.SetSkillList(bottomCard) -- (first: it decides whether the hotbar keeps its skill row)
	-- 0.1.320 (S2 QA: at the helm the SHIP panel covered the list's top rows): skills do not fire from the helm, so the
	-- list hides there like the hotbar does
	if HUD.atHelm and HUD.skillList then
		HUD.skillList.Visible = false
	end
	-- 0.1.322 (S2 QA phone check, owner): on touch screens the slots drew ~34 px (UI scale 0.55): the hotbar is
	-- scaled up 1.3x there (~44 px, a fingertip) and everything above it reads its real height below
	local hotScale = UI.IsMobile and 1.3 or 1
	if HUD.hotbar then
		local hs = HUD.hotbar:FindFirstChild("TouchScale") or New("UIScale", { Name = "TouchScale", Parent = HUD.hotbar })
		hs.Scale = hotScale
	end
	local barsUp = 12 + ((bottomCard and 1 or 2) * (SLOT + 4) + (bottomCard and 0 or 6)) * hotScale + 16 -- hotbar foot + its rows + a gap (clears the potion "<50%" labels)
	pcall(function()
		local h = HUD.hotbar:FindFirstChildOfClass("UIListLayout").AbsoluteContentSize.Y / sc
		if h > 0 then
			barsUp = 12 + h + 16
		end
	end)
	-- 0.1.315 (S2 QA: at sea HP / SP sat on the ship's HELM bar): at the helm the hotbar hides and the HELM bar
	-- (Sailing "ShipHelm", bottom centre on PC) takes its place: HP / SP (and the Haki icons on them) go above it
	local helmBar = HUD.atHelm and UI.Root:FindFirstChild("ShipHelm")
	if helmBar and helmBar.Visible and helmBar.AnchorPoint.Y == 1 and helmBar.AbsoluteSize.Y > 0 then
		barsUp = 14 + helmBar.AbsoluteSize.Y / sc + 12
	end
	if vitals and vitals.bars then
		local us = vitals.bars:FindFirstChildOfClass("UIScale") or New("UIScale", { Parent = vitals.bars })
		us.Scale = bottomCard and 1 or 0.68
		vitals.bars.Position = UDim2.new(0.5, 0, 1, -barsUp)
	end
	HUD.vitalsTop = barsUp + VIT_BAR_H * (bottomCard and 1 or 0.68) -- the Haki icons sit on top of HP / SP
	-- the skill list (PC) stands in the bottom-right corner (0.1.309, owner; it was over the orb cluster on the left)
	if HUD.skillList then
		HUD.skillList.Position = UDim2.new(1, -16, 1, -24)
	end
	if bottomCard then
		if vf then
			vf.AnchorPoint = Vector2.new(0, 1)
			vf.Position = UDim2.new(0, 16, 1, -14)
		end
		buffRow.AnchorPoint = Vector2.new(0, 1)
		buffRow.Position = UDim2.new(0, 16, 1, -(14 + vh + 10))
		HUD.boostRow.AnchorPoint = Vector2.new(0, 1)
		HUD.boostRow.Position = UDim2.new(0, 16, 1, -(14 + vh + 46))
		if HUD.hotbar then
			local left = 16 + VIT_W + 20
			local list = HUD.hotbar:FindFirstChildOfClass("UIListLayout")
			if canvas.X / 2 - rowW / 2 >= left then
				HUD.hotbar.AnchorPoint = Vector2.new(0.5, 1)
				HUD.hotbar.Position = UDim2.new(0.5, 0, 1, -12)
				list.HorizontalAlignment = Enum.HorizontalAlignment.Center
			else
				HUD.hotbar.AnchorPoint = Vector2.new(0, 1)
				HUD.hotbar.Position = UDim2.new(0, left, 1, -12)
				list.HorizontalAlignment = Enum.HorizontalAlignment.Left
			end
		end
	else
		if vf then
			vf.AnchorPoint = Vector2.zero
			vf.Position = UDim2.fromOffset(16, topY)
		end
		buffRow.AnchorPoint = Vector2.zero
		buffRow.Position = UDim2.fromOffset(16 + vw + 12, topY + 92)
		HUD.boostRow.AnchorPoint = Vector2.zero
		HUD.boostRow.Position = UDim2.fromOffset(16 + vw + 12, topY + 128)
		if HUD.hotbar then
			HUD.hotbar.AnchorPoint = Vector2.new(0.5, 1)
			HUD.hotbar.Position = UDim2.new(0.5, 0, 1, -12)
			HUD.hotbar:FindFirstChildOfClass("UIListLayout").HorizontalAlignment = Enum.HorizontalAlignment.Center
		end
	end
	if HUD.partyBar then
		HUD.partyBar.Position = UDim2.fromOffset(bottomCard and 16 or 16 + vw + 12, topY + 48)
		-- (0.1.309: its height follows the member rows, set by fitParty)
	end
	-- target frame: narrower on small screens so it clears the status card
	targetFrame.Size = UDim2.fromOffset(compact and 300 or 380, 70)
	-- menu: 3 small columns on phones, 2 big columns elsewhere
	local grid = menuFrame:FindFirstChildOfClass("UIGridLayout")
	-- remake R1 (owner: "make it easier to read, less cluttered"): on PC the menu is ONE row of icon tiles under the
	-- currency pills (labels in the tooltip, keys on the tiles) instead of a 2 x 4 column down the right side
	local rowMenu = not compact
	HUD.rowMenu = rowMenu
	if compact then
		-- 4 small columns x 3 rows so the menu ends well above the mobile attack button
		menuScale.Scale = 0.8
		menuFrame.Size = UDim2.fromOffset(326, 166)
		menuFrame.Position = UDim2.new(1, -16, 0, 116)
	else
		menuScale.Scale = 0.8
		local tiles = 1 -- the MENU hub tile + every main tile (remake R3 added Talents)
		for _, it in ipairs(MENU) do
			tiles += it.main and 1 or 0
		end
		menuFrame.Size = UDim2.fromOffset(tiles * 62 + (tiles - 1) * 6, 62)
		menuFrame.Position = UDim2.new(1, -16, 0, 62)
	end
	if grid then
		grid.HorizontalAlignment = Enum.HorizontalAlignment.Right
		grid.CellSize = rowMenu and UDim2.fromOffset(62, 62) or UDim2.fromOffset(74, 78)
		grid.CellPadding = rowMenu and UDim2.fromOffset(6, 6) or UDim2.fromOffset(10, 8)
	end
	for _, d in ipairs(menuFrame:GetDescendants()) do
		if d.Name == "TileLabel" then
			d.Visible = not rowMenu
		elseif d.Name == "TileIcon" then
			d.AnchorPoint = rowMenu and Vector2.new(0.5, 0.5) or Vector2.new(0.5, 0)
			d.Position = rowMenu and UDim2.fromScale(0.5, 0.5) or UDim2.new(0.5, 0, 0, 0)
			d.Size = UDim2.fromOffset(rowMenu and 48 or 54, rowMenu and 48 or 54)
		end
	end
	-- quest tracker sits under the player card
	if HUD.questFrame then
		HUD.questFrame.Position = UDim2.fromOffset(bottomCard and 16 or 16 + vw + 12, topY + 8)
		HUD.questFrame.Size = UDim2.fromOffset(compact and 320 or 400, HUD.questFrame.Size.Y.Offset) -- 0.1.61: wider, two lines
	end
	-- loot feed: bottom-left on PC; on touch screens the thumbstick lives there, so stack it under the tracker
	local list = lootFeed:FindFirstChildOfClass("UIListLayout")
	if UI.IsMobile then
		lootFeed.AnchorPoint = Vector2.new(0, 0)
		lootFeed.Position = UDim2.fromOffset(16, topY + 366)
		if list then
			list.VerticalAlignment = Enum.VerticalAlignment.Top
		end
	else
		lootFeed.AnchorPoint = Vector2.new(0, 1)
		-- GUI v2: on PC the loot lines stack over the orb cluster, under the party list (0.1.309: the skill list moved
		-- to the right edge)
		lootFeed.Position = bottomCard and UDim2.new(0, 16, 1, -(14 + vh + 76)) or UDim2.new(0, 16, 1, -24)
		if list then
			list.VerticalAlignment = Enum.VerticalAlignment.Bottom
		end
	end
	-- toasts sit just left of the menu column (they used to slide under the currency pills)
	local menuW = (compact and not vitals) and 326 * 0.8 or 0 -- (PC: the menu is a row along the top now; 0.1.78: tiles hidden)
	UI.ToastHolder.Position = UDim2.new(1, -(menuW + 32), 0, 222)
	-- the style meter (vertical tube) stands middle-right: left of the menu column, or under the small phone menu
	if compact then
		UI.PlaceStyleMeter(UDim2.new(1, -96, 0.46, 0), 0.6) -- v0.25.2: above the touch attack button (it sat behind it)
	else
		-- (0.1.309: higher, the skill list fills the bottom-right corner under it)
		UI.PlaceStyleMeter(UDim2.new(1, -(menuW + 30), HUD.skillListOn and 0.3 or 0.5, 0), 1)
	end
	if attackHolder then
		attackHolder.Size = UDim2.fromOffset(compact and 120 or 110, compact and 120 or 110)
	end
	-- GUI v2 phase B: the Mastery orbs live in the vitals cluster (no tubes bottom-right any more). Haki icons
	-- (UI/TokiBars) sit centred just above HP / SP; touch screens keep them above the attack button (touch buttons)
	if UI.IsMobile and attackHolder then
		-- (0.1.325: the attack button's foot moved from -130 to -180 in 0.1.323; these followed the old number)
		TokiBars.Place(UDim2.new(1, -24, 1, -(180 + attackHolder.Size.Y.Offset + 12)), 0.95, Vector2.new(1, 1)) -- 0.1.271: touch buttons above the attack button
		if rocketHolder then
			-- left of the attack button, level with its foot
			rocketHolder.Position = UDim2.new(1, -(24 + attackHolder.Size.X.Offset + 10), 1, -180)
		end
	else
		TokiBars.Place(UDim2.new(0.5, 0, 1, -(HUD.vitalsTop + 6)), compact and 0.85 or 1, Vector2.new(0.5, 1))
	end
	-- 0.1.342 (owner: "IN COMBAT covers the Toki bar"): the tag rides above the Haki rings on PC (they sit on HP / SP),
	-- above HP / SP on touch screens (the rings are on the right there); it was fixed at 80 % height
	HUD.combatTagY = UI.IsMobile and (HUD.vitalsTop + 8) or (HUD.vitalsTop + 6 + (46 + 32) * (compact and 0.85 or 1) + 6)
	if HUD.combatTag then
		HUD.combatTag.Position = UDim2.new(0.5, 0, 1, -HUD.combatTagY)
	end
end

function HUD.Start()
	buildStatus()
	buildMenu()
	buildSkillBar()
	buildTarget()
	buildLoot()
	pcall(TokiBars.Build) -- 0.1.271 (GUI v2: round Haki icons above HP / SP)
	HUD.Layout()
	-- remake HUD (owner): the hotbar fades away after HotbarFade.Calm quiet seconds and comes back on a fight
	-- (State.lastCombat), a click, any non-movement key, the pointer near the bottom, blocking or low HP.
	-- Touch screens only fade it part way (their thumbs need to find the buttons).
	local fadeCfg = GameConfig.HotbarFade or { Calm = 5, Touch = 0.55 }
	local MOVE_KEYS = {
		[Enum.KeyCode.W] = true, [Enum.KeyCode.A] = true, [Enum.KeyCode.S] = true, [Enum.KeyCode.D] = true,
		[Enum.KeyCode.Up] = true, [Enum.KeyCode.Down] = true, [Enum.KeyCode.Left] = true, [Enum.KeyCode.Right] = true,
		[Enum.KeyCode.Space] = true, [Enum.KeyCode.LeftShift] = true, [Enum.KeyCode.RightShift] = true,
	}
	local lastActive = os.clock()
	HUD.WakeHotbar = function()
		lastActive = os.clock()
	end
	UserInputService.InputBegan:Connect(function(io)
		local t = io.UserInputType
		if t == Enum.UserInputType.MouseButton1 or (t == Enum.UserInputType.Keyboard and not MOVE_KEYS[io.KeyCode]) or (t.Name:sub(1, 7) == "Gamepad" and io.KeyCode ~= Enum.KeyCode.Thumbstick1 and io.KeyCode ~= Enum.KeyCode.Thumbstick2) then
			lastActive = os.clock()
		end
	end)
	local fade = 0
	RunService.RenderStepped:Connect(function(dt)
		local bar = HUD.hotbar
		if not bar or not bar:IsA("CanvasGroup") then
			return
		end
		-- 0.1.115: at the helm the ship's HELM bar takes the bottom centre (skills do not fire from the helm anyway)
		local seat = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		seat = seat and seat.SeatPart
		local atHelm = seat ~= nil and seat.Name == "HelmSeat"
		if bar.Visible == atHelm then
			bar.Visible = not atHelm
		end
		-- 0.1.315: HP / SP step above the HELM bar while it shows (re-laid out when it appears, goes or changes height)
		local helmBar = atHelm and UI.Root:FindFirstChild("ShipHelm")
		local helmKey = (helmBar and helmBar.Visible) and math.floor(helmBar.AbsoluteSize.Y) or -1
		if helmKey ~= HUD.helmKey then
			HUD.helmKey = helmKey
			HUD.atHelm = atHelm
			pcall(HUD.Layout)
		end
		local now = os.clock()
		local awake = now - math.max(lastActive, State.lastCombat or -99) < fadeCfg.Calm or State.blocking
			or now - (bar:GetAttribute("GuideAwake") or -99) < 0.5 -- 0.1.379: QuestGuide points at a slot
		if not awake and not UI.IsMobile then
			local ok, near = pcall(function()
				local cam = workspace.CurrentCamera
				return UserInputService:GetMouseLocation().Y > cam.ViewportSize.Y - 190 * UI.GetScale()
			end)
			awake = ok and near
		end
		if not awake then
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			awake = hum ~= nil and hum.Health < hum.MaxHealth * 0.35
		end
		local goal = awake and 0 or (UI.IsMobile and fadeCfg.Touch or 1)
		-- quick to come back, slow to leave
		fade = goal < fade and math.max(goal, fade - dt * 8) or math.min(goal, fade + dt * 1.6)
		if math.abs(bar.GroupTransparency - fade) > 0.001 then
			bar.GroupTransparency = fade
		end
	end)
	-- 0.1.44 (owner): "IN COMBAT" at the bottom while you hit or get hit (monsters or players; VFX sets State.lastCombat)
	local combatTag = UI.Text(UI.Root, "IN COMBAT", 20, Color3.fromRGB(255, 90, 80), "Display", {
		Name = "InCombat", AnchorPoint = Vector2.new(0.5, 1), Position = HUD.combatTagY and UDim2.new(0.5, 0, 1, -HUD.combatTagY) or UDim2.new(0.5, 0, 0.8, 0),
		Size = UDim2.fromOffset(260, 26), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false,
		TextTransparency = 1, ZIndex = 40,
	})
	HUD.combatTag = combatTag -- (HUD.Layout places it above the Haki rings)
	local combatStroke = combatTag:FindFirstChildOfClass("UIStroke")
	local combatShown = 0
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local on = now - (State.lastCombat or -99) < 6 and not UI.AnyOpen()
		combatShown += ((on and 1 or 0) - combatShown) * (1 - math.exp(-dt * (on and 12 or 3)))
		local t = 1 - combatShown * (0.8 + 0.2 * math.sin(now * 5))
		combatTag.TextTransparency = t
		if combatStroke then
			combatStroke.Transparency = t
		end
		combatTag.Visible = combatShown > 0.01
	end)
	-- the hotbar's width is only known after it rendered once (the bottom card needs it): lay out again then,
	-- and whenever it changes (slots added, ammo button)
	pcall(function()
		barRows.main:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			task.defer(HUD.Layout)
		end)
	end)
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(HUD.Layout)
	end)
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			task.defer(HUD.Layout)
		end)
	end
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		local ok2, err2 = pcall(function()
			updateRing(dt)
			updateOrbs()
		end)
		if not ok2 then
			warn("[HUD]", err2)
		end
		acc += dt
		if acc > 0.08 then
			acc = 0
			local ok, err = pcall(refresh)
			if not ok then
				warn("[HUD]", err)
			end
		end
	end)
end

return HUD
