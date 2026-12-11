-- Orbs (GUI v2 phase B, 0.1.308, owner 10 Dec 2026, rules 6 + "mastery tubes -> 4 small liquid orbs"):
-- round glass orbs filled with liquid, bottom-left of the HUD.
--   Orbs.Liquid(parent, size, top, bottom)  one orb: { holder, label, sub, :Set(ratio), :Colors(), :Dim(), :Pop(), :Tip() }
--   Orbs.BuildMastery(parent, origin)       the 2x2 Mastery orbs (ARM / OBS / CONQ / MASTERY) next to the Level orb,
--                                           fed by the same attributes the old tubes read (TokiLv_ / TokiExp_ <Kind>,
--                                           Fruit / FruitMastery / FruitExp); an orb you do not have yet stays empty + dim.
-- Each orb is pixel art drawn from Frames (see the pixel-art section below); the liquid springs to its level (one
-- RenderStepped for every orb) and the orb repaints only when the level moves a whole pixel.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UI = require(script.Parent.UIKit)
local TokiCfg = require(ReplicatedStorage.Shared.Config.Toki)
local SN = require(ReplicatedStorage.Shared.Config.StoryNames) -- 0.1.368 source-story display names
local FruitsCfg = require(ReplicatedStorage.Shared.Config.Fruits)

local T = UI.Theme
local New = UI.New
local player = Players.LocalPlayer

local Orbs = {}
local live = {} -- every orb, animated by one RenderStepped
local stepping = false


local function step(dt)
	dt = math.min(dt, 0.05)
	for _, o in ipairs(live) do
		if o.holder.Parent and o.holder.Visible then
			-- critically damped-ish spring toward the target level
			local acc = (o.target - o.shown) * 60 - o.vel * 12
			o.vel += acc * dt
			o.shown = math.clamp(o.shown + o.vel * dt, 0, 1)
			if o.flashT > 0 then
				o.flashT = math.max(0, o.flashT - dt / 0.35)
			end
			o:Paint()
		end
	end
end

-- ===== pixel-art orb (owner's reference 10 Dec 2026: a pixel ball with a dark outline, a shaded body, a wavy
-- surface line, a gloss arc top-left and a little sparkle lower-left) =====
-- The orb is a grid of N x N "pixels". Each row is painted as runs of one color (one Frame per run, pooled), so a
-- 23 x 23 orb costs ~80 frames and repaints only when its liquid moves a whole pixel (or flashes / changes color).
local OUTLINE = Color3.fromRGB(14, 12, 20)
local GLASS = Color3.fromRGB(26, 26, 34)
local GLASS_DEEP = Color3.fromRGB(16, 16, 22)
local WHITE = Color3.new(1, 1, 1)

local function grey(c)
	local v = c.R * 0.3 + c.G * 0.59 + c.B * 0.11
	return Color3.new(v, v, v):Lerp(GLASS, 0.45)
end

-- the color of pixel (x, y) (0-based) for liquid surface row `surf` (rows >= surf are liquid)
local function pixelColor(o, x, y)
	local N = o.N
	local c = N / 2
	local dx, dy = (x + 0.5 - c) / c, (y + 0.5 - c) / c
	local d = math.sqrt(dx * dx + dy * dy)
	if d > 1 then
		return nil
	end
	-- outline: a pixel whose 4-neighbour falls outside the circle
	local function inside(px, py)
		local ex, ey = (px + 0.5 - c) / c, (py + 0.5 - c) / c
		return ex * ex + ey * ey <= 1
	end
	if not (inside(x - 1, y) and inside(x + 1, y) and inside(x, y - 1) and inside(x, y + 1)) then
		return OUTLINE
	end
	local top, bottom = o.top, o.bottom
	if o.dim then
		top, bottom = grey(top), grey(bottom)
	end
	-- the surface waves: a dip in the middle, raised toward the sides (the reference's soft "V")
	local ax = math.abs(x + 0.5 - c) / c
	local surf = o.surf + (ax < 0.18 and 1 or 0) - (ax > 0.55 and 1 or 0)
	local col
	local shadeK = dx * 0.55 + dy * 0.85 -- toward the lower right
	if y >= surf and o.surf < N - 1 then
		-- liquid: light just under the surface, deeper toward the bottom, a darker crescent lower-right
		local depth = math.clamp((y - surf) / math.max(1, N - 1 - surf), 0, 1)
		col = top:Lerp(bottom, depth * 0.85)
		if y == surf then
			col = bottom:Lerp(OUTLINE, 0.25) -- the surface line reads darker (as in the reference)
		elseif y == surf + 1 then
			col = top:Lerp(WHITE, 0.25)
		end
		if shadeK > 0.62 and y ~= surf then
			col = col:Lerp(bottom:Lerp(OUTLINE, 0.45), 0.6)
		end
	else
		-- empty glass above the liquid: dark, tinted by the liquid so the orb still reads in its color, deeper lower-right
		col = GLASS:Lerp(bottom, 0.32)
		if shadeK > 0.55 then
			col = GLASS_DEEP:Lerp(bottom, 0.18)
		end
	end
	-- gloss arc (upper left) + a single bright dot
	if d > 0.55 and d < 0.8 and dx < -0.15 and dy < -0.15 and (dx + dy) < -0.75 then
		col = col:Lerp(WHITE, (y >= surf) and 0.7 or 0.35)
	end
	-- sparkle "+" in the lower left (on the liquid only)
	local sx, sy = math.floor(c - c * 0.45), math.floor(c + c * 0.38)
	if y >= surf and ((x == sx and math.abs(y - sy) <= 1) or (y == sy and math.abs(x - sx) <= 1)) then
		col = col:Lerp(WHITE, (x == sx and y == sy) and 0.9 or 0.6)
	end
	if o.flashT > 0 then
		col = col:Lerp(WHITE, o.flashT * 0.8)
	end
	return col
end

local function paint(o)
	local N = o.N
	local inner = N - 2
	local filled = math.floor(o.shown * inner + 0.5)
	o.surf = N - 1 - filled -- row index where the liquid starts (N - 1 = the outline row: empty)
	local key = o.surf .. "|" .. tostring(o.dim) .. "|" .. o.colorKey .. "|" .. math.floor(o.flashT * 8)
	if key == o.painted then
		return
	end
	o.painted = key
	local k = 0
	for y = 0, N - 1 do
		local x = 0
		while x < N do
			local col = pixelColor(o, x, y)
			if not col then
				x += 1
				continue
			end
			local x2 = x + 1
			while x2 < N do
				local c2 = pixelColor(o, x2, y)
				if not c2 or c2 ~= col then
					break
				end
				x2 += 1
			end
			k += 1
			local f = o.pool[k]
			if not f then
				f = New("Frame", { BorderSizePixel = 0, ZIndex = 2, Parent = o.pixels })
				o.pool[k] = f
			end
			f.Visible = true
			f.BackgroundColor3 = col
			f.Position = UDim2.fromOffset(x * o.px, y * o.px)
			f.Size = UDim2.fromOffset((x2 - x) * o.px, o.px)
			x = x2
		end
	end
	for i = k + 1, #o.pool do
		o.pool[i].Visible = false
	end
end

-- one liquid orb. top / bottom = the liquid's colors (light surface -> deep bottom)
function Orbs.Liquid(parent, size, top, bottom, props)
	local N = size >= 60 and 23 or 13 -- odd grids keep the ball symmetric; 4 px / 3 px "pixels"
	local px = math.max(2, math.floor(size / N))
	local real = px * N
	local holder = New("Frame", { Name = "Orb", Size = UDim2.fromOffset(real, real), BackgroundTransparency = 1, Parent = parent })
	local pixels = New("Frame", { Name = "Pixels", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2, Parent = holder })
	-- text sits above the pixels
	local big = size >= 60
	local label = UI.Text(holder, "", big and 15 or 13, Color3.new(1, 1, 1), "Display", { Name = "Value", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, big and 0.56 or 0.42), Size = UDim2.new(1, -6, 0, big and 18 or 15), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 9 })
	New("UIStroke", { Color = OUTLINE, Thickness = 2, Parent = label })
	local sub = UI.Text(holder, "", big and 10 or 8, Color3.fromRGB(235, 235, 240), "Display", { Name = "Tag", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, big and 0.78 or 0.72), Size = UDim2.new(1, -4, 0, big and 12 or 10), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 9 })
	New("UIStroke", { Color = OUTLINE, Thickness = 1.5, Parent = sub })
	local scale = New("UIScale", { Parent = holder })
	for k, v in pairs(props or {}) do
		holder[k] = v
	end
	local o = { holder = holder, pixels = pixels, pool = {}, N = N, px = px, top = top, bottom = bottom, colorKey = top:ToHex() .. bottom:ToHex(), dim = false, flashT = 0, surf = N - 1,
		label = label, sub = sub, scale = scale, target = 0, shown = 0, vel = 0 }
	o.fill = pixels -- (kept for callers that read .fill)
	function o:Set(r)
		self.target = math.clamp(r or 0, 0, 1)
	end
	function o:Colors(a, b)
		self.top, self.bottom = a, b
		self.colorKey = a:ToHex() .. b:ToHex()
	end
	function o:Dim(on)
		self.dim = on and true or false
	end
	function o:Paint()
		paint(self)
	end
	-- level up: a white flash, a pop, the liquid drains and refills from the bottom
	function o:Pop()
		self.flashT = 1
		scale.Scale = 1.18
		UI.Tween(scale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
		self.shown, self.vel = 0, 0
	end
	-- where the liquid's surface is (UI space before the root UIScale): EXP orbs fly there
	function o:Tip()
		local p, s = holder.AbsolutePosition, holder.AbsoluteSize
		return (p + Vector2.new(s.X / 2, s.Y * (1 - self.shown))) / UI.GetScale()
	end
	paint(o)
	table.insert(live, o)
	if not stepping then
		stepping = true
		RunService.RenderStepped:Connect(step)
	end
	return o
end

-- ===== the four Mastery orbs =====
local MASTERY = {
	{ id = "Armament", tag = "ARM" },
	{ id = "Observation", tag = "OBS" },
	{ id = "Conqueror", tag = "CONQ" },
	{ id = "Fruit", tag = "MAS" },
}

local function ownsToki(kind)
	local list = player:GetAttribute("Toki")
	return type(list) == "string" and string.find("," .. list .. ",", "," .. kind .. ",", 1, true) ~= nil
end

-- parent = the HUD vitals frame; cells = { UDim2 position per orb (in MASTERY order) }; size = orb size
function Orbs.BuildMastery(parent, cells, size)
	local orbs = {}
	for i, m in ipairs(MASTERY) do
		local o
		if m.id == "Fruit" then
			o = Orbs.Liquid(parent, size, Color3.fromRGB(255, 150, 210), Color3.fromRGB(150, 40, 110), { Name = "Mastery_Fruit", Position = cells[i] })
		else
			local c = TokiCfg.Mastery.Gauge[m.id]
			o = Orbs.Liquid(parent, size, c.top, c.bottom, { Name = "Mastery_" .. m.id, Position = cells[i] })
		end
		o.sub.Text = m.tag
		o.def = m
		orbs[i] = o
		UI.Tooltip(o.holder, function()
			if m.id == "Fruit" then
				local fid = player:GetAttribute("Fruit")
				local f = fid and FruitsCfg.ById[fid]
				if not f then
					return SN.Text("<b>Fruit Mastery</b>\nEat a Cursed Fruit to start it"), T.TextMeta
				end
				local lv = player:GetAttribute("FruitMastery") or 1
				return "<b>" .. f.name .. "</b>  Mastery " .. lv .. "\nEXP " .. UI.Format(player:GetAttribute("FruitExp") or 0) .. " / " .. UI.Format(FruitsCfg.NeedFor(lv)), f.color
			end
			local def = TokiCfg.ById[m.id]
			if not ownsToki(m.id) then
				return "<b>" .. (def and def.name or m.id) .. "</b>\nNot awakened yet", T.TextMeta
			end
			local lv = player:GetAttribute("TokiLv_" .. m.id) or 1
			return "<b>" .. (def and def.name or m.id) .. "</b>  Mastery " .. lv .. "\nEXP " .. UI.Format(player:GetAttribute("TokiExp_" .. m.id) or 0) .. " / " .. UI.Format(TokiCfg.NeedFor(lv)), TokiCfg.Mastery.Gauge[m.id].top
		end)
	end
	local function refresh()
		for _, o in ipairs(orbs) do
			local m = o.def
			local has, lv, ratio, max = false, 1, 0, false
			if m.id == "Fruit" then
				local fid = player:GetAttribute("Fruit")
				local f = fid and FruitsCfg.ById[fid]
				has = f ~= nil
				if f then
					lv = player:GetAttribute("FruitMastery") or 1
					max = lv >= FruitsCfg.Mastery.Max
					ratio = max and 1 or math.clamp((player:GetAttribute("FruitExp") or 0) / math.max(1, FruitsCfg.NeedFor(lv)), 0, 1)
					o:Colors(f.swirl or f.color, f.color:Lerp(Color3.new(0, 0, 0), 0.35))
				end
			else
				has = ownsToki(m.id)
				if has then
					lv = player:GetAttribute("TokiLv_" .. m.id) or 1
					max = lv >= TokiCfg.Mastery.Max
					ratio = max and 1 or math.clamp((player:GetAttribute("TokiExp_" .. m.id) or 0) / math.max(1, TokiCfg.NeedFor(lv)), 0, 1)
				end
			end
			o:Set(has and ratio or 0)
			o.label.Text = has and (max and "MAX" or tostring(lv)) or "-"
			o.label.TextTransparency = has and 0 or 0.5
			o.sub.TextTransparency = has and 0 or 0.5
			o:Dim(not has)
			if has and o.last and lv > o.last then
				o:Pop()
			end
			o.last = has and lv or nil
		end
	end
	for _, a in ipairs({ "Toki", "Fruit", "FruitMastery", "FruitExp" }) do
		player:GetAttributeChangedSignal(a):Connect(refresh)
	end
	for _, k in ipairs(TokiCfg.Kinds) do
		player:GetAttributeChangedSignal("TokiLv_" .. k.id):Connect(refresh)
		player:GetAttributeChangedSignal("TokiExp_" .. k.id):Connect(refresh)
	end
	refresh()
	return orbs
end

return Orbs
