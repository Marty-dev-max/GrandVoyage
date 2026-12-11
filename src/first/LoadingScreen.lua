-- LoadingScreen (0.1.456, owner: "a Loading Screen that loads the characters, scenes and cutscenes, then PRESS ANY KEY,
-- then the character slots"). Lives in ReplicatedFirst, so it runs on the client's first frame, before anything else
-- has replicated: it may NOT require UIKit or other client modules (they arrive later). It draws its own Cube-World
-- pixel look from plain Instances (black 2 px edge, thin white line inside, near-black fill, Arcade pixel font).
--   LoadingScreen.Build(parent, opts) -> view  : the screen only (the UI harness snapshots it)
--   LoadingScreen.Run()                        : Loading.client.lua: build, preload in batches, PRESS ANY KEY, hand over
-- Flow: real progress bar over weighted stages (each with a time cap, never blocks forever) -> PRESS ANY KEY (TAP TO
-- START on touch, PRESS ANY BUTTON on a gamepad) with idle motion -> block wipe to black -> sets the ScreenGui attribute
-- "Done" (UI/Menu waits for it, then fades in on the character slots) -> fades away. A key / tap during loading skips
-- the rest of the wait once the essentials (game loaded + ReplicatedStorage.Shared) are there (returning players).
-- Art, tips and logo are our own; the flow follows the owner's reference clips (logo forming over a live backdrop,
-- a small blinking prompt under it, a cut to black, then the slot list).
local LoadingScreen = {}

local PIXEL = Font.fromEnum(Enum.Font.Arcade)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local C = {
	edge = Color3.fromRGB(8, 8, 16),
	fill = Color3.fromRGB(14, 15, 24),
	line = Color3.fromRGB(235, 238, 250),
	cream = Color3.fromRGB(250, 240, 214),
	gold = Color3.fromRGB(255, 200, 70),
	cyan = Color3.fromRGB(110, 230, 255),
	grey = Color3.fromRGB(150, 158, 182),
	skyTop = Color3.fromRGB(10, 14, 38),
	skyLow = Color3.fromRGB(38, 52, 104),
	sea = { Color3.fromRGB(30, 62, 120), Color3.fromRGB(22, 46, 96), Color3.fromRGB(14, 30, 70) },
	foam = Color3.fromRGB(150, 200, 240),
}

-- original tips + lore (no source-story text)
LoadingScreen.TIPS = {
	"TIP: Parry right as the strike lands to stagger your foe.",
	"TIP: Fruit users sink like stones. Keep a ship under your boots.",
	"TIP: Q dashes. Dash through a swing to slip past it.",
	"TIP: Your weapon grows with its mastery. Keep swinging it.",
	"TIP: Cards from strong foes slot into your gear at the Blacksmith.",
	"TIP: Chests rattle before they open. Stand back from the trapped ones.",
	"TIP: Sea Companions can be caught with bait when the wild one is weak.",
	"TIP: Night lamps mark the safe roads between villages.",
	"LORE: Daybreak was the first island to see the sun after the Long Storm.",
	"LORE: Old sailors say the Bay Serpent sleeps under the east buoys.",
	"LORE: Every captain once started with a borrowed boat and a bad map.",
	"LORE: The Red Line is a wall of stone no ship has ever sailed through.",
}

-- a tiny pirate sloop, one character per pixel (run-length merged into frames)
local SHIP = {
	"..........w.........",
	".........ww.........",
	"........wwwf........",
	".......wwwwf..ff....",
	"......wwwwwf.fff....",
	".....wwwwwwffffff...",
	"....wwwwwwwfffffff..",
	"..........m.........",
	"bbbbbbbbbbbbbbbbbbb.",
	".hhhhhhhhhhhhhhhhh..",
	"..hhhhhhhhhhhhhhh...",
	"...ddddddddddddd....",
}
local SHIP_COL = {
	w = Color3.fromRGB(236, 232, 220), f = Color3.fromRGB(200, 70, 60), m = Color3.fromRGB(90, 60, 40),
	b = Color3.fromRGB(120, 78, 48), h = Color3.fromRGB(150, 96, 56), d = Color3.fromRGB(80, 50, 32),
}

local MOON = {
	"....oooooo....",
	"..oommmmmmoo..",
	".ommmmmmmmmmo.",
	".ommcmmmmmmmo.",
	"ommccmmmmmmmmo",
	"ommmmmmmmcmmmo",
	"ommmmmmmmmmmmo",
	"ommmmmcmmmmmmo",
	"ommmmmccmmmmmo",
	".ommmmmmmmcmo.",
	".ommmmmmmmmmo.",
	"..oommmmmmoo..",
	"....oooooo....",
}
local MOON_COL = { o = Color3.fromRGB(200, 196, 170), m = Color3.fromRGB(250, 244, 220), c = Color3.fromRGB(222, 214, 186) }
local CLOUD = {
	"......wwww..........",
	"....wwwwwwww..www...",
	"..wwwwwwwwwwwwwwwww.",
	"wwwwwwwwwwwwwwwwwwww",
	".ssssssssssssssssss.",
}
local CLOUD_COL = { w = Color3.fromRGB(70, 84, 140), s = Color3.fromRGB(46, 56, 104) }

local function new(class, props)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	if props.Parent then
		o.Parent = props.Parent
	end
	return o
end

-- pixel art from rows of characters (one per pixel), run-length merged into frames
local function sprite(parent, rows, colors, px, z)
	local f = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(#rows[1] * px, #rows * px), ZIndex = z, Parent = parent })
	for y, row in ipairs(rows) do
		local x = 1
		while x <= #row do
			local ch = string.sub(row, x, x)
			local j = x
			while j < #row and string.sub(row, j + 1, j + 1) == ch do
				j += 1
			end
			if colors[ch] then
				new("Frame", { BackgroundColor3 = colors[ch], BorderSizePixel = 0, Position = UDim2.fromOffset((x - 1) * px, (y - 1) * px), Size = UDim2.fromOffset((j - x + 1) * px, px), ZIndex = z, Parent = f })
			end
			x = j + 1
		end
	end
	return f
end

-- the GUI v2 cube frame: black outer edge, thin white line inside it, near-black fill (UIKit.CubeFrame look)
local function cube(parent, props)
	local f = new("Frame", { BackgroundColor3 = C.fill, BackgroundTransparency = 0.1, BorderSizePixel = 0, Parent = parent })
	for k, v in pairs(props) do
		f[k] = v
	end
	new("UICorner", { CornerRadius = UDim.new(0, 4), Parent = f })
	new("UIStroke", { Color = C.edge, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
	local inner = new("Frame", { Name = "Line", BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4), ZIndex = f.ZIndex, Parent = f })
	new("UICorner", { CornerRadius = UDim.new(0, 3), Parent = inner })
	new("UIStroke", { Color = C.line, Thickness = 1, Transparency = 0.25, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = inner })
	return f
end

local function text(parent, str, size, color, props)
	local t = new("TextLabel", {
		BackgroundTransparency = 1, Text = str, TextSize = size, TextColor3 = color, FontFace = PIXEL,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, Size = UDim2.new(1, 0, 0, size + 6),
		TextWrapped = true, Parent = parent,
	})
	for k, v in pairs(props or {}) do
		t[k] = v
	end
	return t
end

-- opts: { phone = bool, version = string, logo = { "LARPTALES", "VOXEL SEAS" }, saga = string }
function LoadingScreen.Build(parent, opts)
	opts = opts or {}
	local phone = opts.phone == true
	local k = phone and 1.45 or 1 -- text grows on phones
	local view = { t = 0, shown = 0, target = 0, tipAt = 0, tip = 1, mode = "loading" }
	local root = new("Frame", { Name = "LoadingRoot", BackgroundColor3 = C.skyTop, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = parent })
	view.root = root
	-- UI/PixelUI (which watches all of PlayerGui) must not refit these texts: sizes here are final, in design pixels
	root:SetAttribute("PxKeep", true)
	-- backdrop: a banded night sky (hard pixel steps), twinkling stars, a round pixel moon, drifting pixel clouds,
	-- three scrolling pixel wave bands and a bobbing sloop
	local sky = new("Frame", { Name = "Backdrop", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = root })
	for i = 0, 6 do
		new("Frame", { BackgroundColor3 = C.skyTop:Lerp(C.skyLow, i / 6), BorderSizePixel = 0, Position = UDim2.fromScale(0, i * 0.1), Size = UDim2.fromScale(1, 0.1 + 0.002), Parent = sky })
	end
	view.stars = {}
	local rng = Random.new(7)
	for i = 1, 46 do
		local s = rng:NextInteger(2, 4)
		local st = new("Frame", { BackgroundColor3 = i % 7 == 0 and C.gold or C.line, BorderSizePixel = 0, Size = UDim2.fromOffset(s, s), Position = UDim2.fromScale(rng:NextNumber(0.02, 0.98), rng:NextNumber(0.03, 0.55)), Parent = sky })
		table.insert(view.stars, { f = st, p = rng:NextNumber(0, 6.28), sp = rng:NextNumber(0.8, 2.4) })
	end
	local moon = sprite(sky, MOON, MOON_COL, 7, 1)
	moon.Name = "Moon"
	moon.AnchorPoint = Vector2.new(0.5, 0.5)
	moon.Position = UDim2.fromScale(0.82, 0.19)
	view.clouds = {}
	for i, c in ipairs({ { 0.1, 0.16, 8 }, { 0.55, 0.46, 6 }, { 0.92, 0.36, 5 } }) do
		local cl = sprite(sky, CLOUD, CLOUD_COL, c[3], 2)
		cl.Name = "Cloud" .. i
		cl.AnchorPoint = Vector2.new(0.5, 0.5)
		table.insert(view.clouds, { f = cl, x = c[1], y = c[2], sp = 0.004 + i * 0.002 })
	end
	view.bands = {}
	local W = 24
	for b = 1, 3 do
		local band = new("Frame", { Name = "Waves" .. b, BackgroundColor3 = C.sea[b], BorderSizePixel = 0, Position = UDim2.new(0, 0, 0.6 + b * 0.1, 0), Size = UDim2.new(1, 0, 1, 0), ZIndex = 3 + b, Parent = sky })
		local cols = {}
		for x = 0, 150 do
			local c = new("Frame", { BackgroundColor3 = C.sea[b], BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromOffset(x * W, 0), Size = UDim2.fromOffset(W, 12), ZIndex = 3 + b, Parent = band })
			local crest = new("Frame", { BackgroundColor3 = C.foam, BackgroundTransparency = 0.1 + b * 0.2, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 6), ZIndex = 3 + b, Parent = c })
			cols[x] = { f = c, crest = crest }
		end
		view.bands[b] = { cols = cols, speed = 14 + b * 10, amp = 26 - b * 6, freq = 0.32 + b * 0.05, w = W }
	end
	local ship = sprite(sky, SHIP, SHIP_COL, 10, 3)
	ship.Name = "Ship"
	ship.AnchorPoint = Vector2.new(0.5, 1)
	view.ship = ship

	-- logo: chunky pixel letters with a hard drop shadow (like the title menu's text logo)
	local logo = new("Frame", { Name = "Logo", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromOffset(900, 190), ZIndex = 10, Parent = root })
	view.logo = logo
	view.logoParts = {}
	for i, word in ipairs(opts.logo or { "LARPTALES", "VOXEL SEAS" }) do
		local size = (i == 1 and 70 or 56) * (phone and 1.15 or 1)
		local y = i == 1 and 0 or 84 * (phone and 1.15 or 1)
		local sh = text(logo, word, size, Color3.fromRGB(10, 14, 40), { TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(7, y + 7), Size = UDim2.new(1, 0, 0, size + 8), ZIndex = 10, TextWrapped = false })
		local t = text(logo, word, size, i == 1 and C.cream or C.gold, { TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, size + 8), ZIndex = 11, TextWrapped = false })
		new("UIStroke", { Color = C.edge, Thickness = 4, LineJoinMode = Enum.LineJoinMode.Miter, Parent = t })
		table.insert(view.logoParts, sh)
		table.insert(view.logoParts, t)
	end
	local saga = text(logo, string.upper(opts.saga or "Azure East Saga"), 14 * k, Color3.fromRGB(190, 220, 255), { TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -6), Size = UDim2.new(1, 0, 0, 20 * k), ZIndex = 11 })
	table.insert(view.logoParts, saga)

	-- bottom panel: stage label + percent, the segmented bar, the rotating tip
	local panelW = phone and 1000 or 760
	local panel = cube(root, { Name = "Panel", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, phone and -40 or -56), Size = UDim2.fromOffset(panelW, phone and 190 or 122), ZIndex = 20 })
	view.panel = panel
	local stage = text(panel, "CHARTING THE SEAS...", 16 * k, C.cream, { Name = "Stage", Position = UDim2.fromOffset(18, 14), Size = UDim2.new(1, -140, 0, 22 * k), ZIndex = 21 })
	local pct = text(panel, "0%", 16 * k, C.cyan, { Name = "Pct", TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 14), Size = UDim2.fromOffset(110, 22 * k), ZIndex = 21 })
	local barY = 14 + 22 * k + 8
	local bar = new("Frame", { Name = "Bar", BackgroundColor3 = Color3.fromRGB(4, 5, 10), BorderSizePixel = 0, Position = UDim2.fromOffset(18, barY), Size = UDim2.new(1, -36, 0, 22), ZIndex = 21, Parent = panel })
	new("UIStroke", { Color = C.line, Thickness = 1, Transparency = 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = bar })
	local segs = {}
	local nSeg = 32
	for i = 1, nSeg do
		local s = new("Frame", { BackgroundColor3 = C.cyan, BorderSizePixel = 0, BackgroundTransparency = 1, Position = UDim2.new((i - 1) / nSeg, 2, 0, 3), Size = UDim2.new(1 / nSeg, -3, 1, -6), ZIndex = 22, Parent = bar })
		new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(170, 245, 255), Color3.fromRGB(40, 150, 220)), Rotation = 90, Parent = s })
		segs[i] = s
	end
	local tip = new("TextLabel", {
		Name = "Tip", BackgroundTransparency = 1, Text = LoadingScreen.TIPS[1], TextSize = 17 * k, FontFace = BODY, TextColor3 = C.grey,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true,
		Position = UDim2.fromOffset(18, barY + 22 + 12), Size = UDim2.new(1, -36, 0, 44 * k), ZIndex = 21, Parent = panel,
	})
	local skip = text(root, phone and "TAP TO SKIP" or "PRESS ANY KEY TO SKIP", 11 * k, C.grey, { Name = "Skip", TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -14), Size = UDim2.fromOffset(400, 18 * k), Visible = false, ZIndex = 21 })
	text(root, opts.version and ("VERSION " .. opts.version) or "", 11 * k, C.grey, { Name = "Version", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -14), Size = UDim2.fromOffset(400, 18 * k), ZIndex = 21 })
	view.stage, view.pct, view.segs, view.tipLabel, view.skip = stage, pct, segs, tip, skip

	-- PRESS ANY KEY (hidden until the bar is full)
	local press = new("Frame", { Name = "Press", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromOffset(700, 90), Visible = false, ZIndex = 20, Parent = root })
	local prompt = text(press, "PRESS ANY KEY", 30 * k, C.cream, { Name = "Prompt", TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 40 * k), ZIndex = 21, TextWrapped = false })
	new("UIStroke", { Color = C.edge, Thickness = 3, LineJoinMode = Enum.LineJoinMode.Miter, Parent = prompt })
	-- white L-shaped corner brackets around the prompt (the GUI v2 selection look)
	for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
		local holder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(c[1], c[2]), Position = UDim2.new(c[1], c[1] == 0 and 100 or -100, 0, c[2] == 0 and -6 or 40 * k + 6), Size = UDim2.fromOffset(14, 14), ZIndex = 21, Parent = press })
		new("Frame", { BackgroundColor3 = C.line, BorderSizePixel = 0, Position = UDim2.fromScale(0, c[2]), AnchorPoint = Vector2.new(0, c[2]), Size = UDim2.new(1, 0, 0, 3), ZIndex = 21, Parent = holder })
		new("Frame", { BackgroundColor3 = C.line, BorderSizePixel = 0, Position = UDim2.fromScale(c[1], 0), AnchorPoint = Vector2.new(c[1], 0), Size = UDim2.new(0, 3, 1, 0), ZIndex = 21, Parent = holder })
	end
	text(press, "YOUR VOYAGE AWAITS", 12 * k, C.grey, { TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 40 * k + 18), Size = UDim2.new(1, 0, 0, 18 * k), ZIndex = 21 })
	view.press, view.prompt = press, prompt

	-- the block wipe (hidden until the hand-over)
	local wipe = new("Frame", { Name = "Wipe", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 40, Parent = root })
	view.wipe = {}
	local GX, GY = 16, 9
	for gx = 0, GX - 1 do
		for gy = 0, GY - 1 do
			local cell = new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale((gx + 0.5) / GX, (gy + 0.5) / GY), Size = UDim2.new(0, 0, 0, 0), ZIndex = 40, Parent = wipe })
			table.insert(view.wipe, { f = cell, d = (gx + gy) / (GX + GY - 2), gx = GX, gy = GY })
		end
	end
	view.wipeT = nil
	return view
end

-- progress 0..1 (never goes back) + the stage line
function LoadingScreen.SetProgress(view, p, label)
	view.target = math.max(view.target, math.clamp(p, 0, 1))
	if label then
		view.stage.Text = label
	end
end

function LoadingScreen.SetPrompt(view, kind)
	view.prompt.Text = (kind == "touch" and "TAP TO START") or (kind == "pad" and "PRESS ANY BUTTON") or "PRESS ANY KEY"
end

function LoadingScreen.ShowPress(view)
	view.mode = "press"
	view.pressT = view.t
	view.target, view.shown = 1, 1
	view.panel.Visible = false
	view.skip.Visible = false
	view.press.Visible = true
end

function LoadingScreen.StartWipe(view)
	view.mode = "wipe"
	view.wipeT = view.t
end

-- seconds the wipe takes to cover the screen
LoadingScreen.WIPE = 0.55

-- per-frame motion; returns true once the wipe has covered the screen
function LoadingScreen.Step(view, dt)
	view.t += dt
	local t = view.t
	-- the bar eases toward the real progress (quick catch-up, never backwards)
	view.shown += (view.target - view.shown) * math.min(1, dt * 6)
	if view.target - view.shown < 0.002 then
		view.shown = view.target
	end
	local lit = math.floor(view.shown * #view.segs + 0.0001)
	for i, s in ipairs(view.segs) do
		s.BackgroundTransparency = i <= lit and 0 or (i == lit + 1 and (0.55 + 0.35 * math.sin(t * 8)) or 1)
	end
	view.pct.Text = string.format("%d%%", math.floor(view.shown * 100 + 0.5))
	for _, s in ipairs(view.stars) do
		s.f.BackgroundTransparency = 0.15 + 0.7 * (0.5 + 0.5 * math.sin(t * s.sp + s.p))
	end
	-- waves: each column bobs on a sine, quantised to 3 px steps (pixel look), the band scrolls sideways
	for _, b in ipairs(view.bands) do
		local shift = (t * b.speed) % b.w
		for x, c in pairs(b.cols) do
			local h = 12 + math.floor((b.amp * (0.5 + 0.5 * math.sin(x * b.freq - t * 1.6))) / 4) * 4
			c.f.Size = UDim2.fromOffset(b.w, h)
			c.f.Position = UDim2.fromOffset(x * b.w - shift, 0)
		end
	end
	for _, c in ipairs(view.clouds) do
		c.f.Position = UDim2.fromScale(((c.x + t * c.sp + 0.15) % 1.3) - 0.15, c.y)
	end
	view.ship.Rotation = math.floor(math.sin(t * 1.3) * 3 + 0.5)
	view.ship.Position = UDim2.new(0.24, math.floor(math.sin(t * 0.25) * 30), 0.69, math.floor(math.sin(t * 1.3 + 1) * 2) * 2)
	-- logo: forms out of the dark over the first second, then a slow idle bob
	local a = math.clamp(t / 1.1, 0, 1)
	for _, l in ipairs(view.logoParts) do
		l.TextTransparency = 1 - a
	end
	view.logo.Position = UDim2.new(0.5, 0, 0.3, math.floor(math.sin(t * 1.1) * 4) + (1 - a) * 18)
	-- tips rotate every 4.5 s with a quick fade
	if view.mode == "loading" then
		local slot = math.floor(t / 4.5)
		local phase = t - slot * 4.5
		view.tip = slot % #LoadingScreen.TIPS + 1
		view.tipLabel.Text = LoadingScreen.TIPS[view.tip]
		view.tipLabel.TextTransparency = phase < 0.3 and (1 - phase / 0.3) or (phase > 4.2 and (phase - 4.2) / 0.3 or 0)
	elseif view.mode == "press" then
		-- the prompt blinks slowly and breathes
		local p = t - (view.pressT or t)
		view.prompt.TextTransparency = p < 0.5 and (1 - p / 0.5) or (math.sin(p * 3) > -0.6 and 0 or 0.7)
		view.press.Position = UDim2.new(0.5, 0, 0.56, math.floor(math.sin(p * 2) * 3))
	end
	if view.wipeT then
		local w = (t - view.wipeT) / LoadingScreen.WIPE
		local done = true
		for _, c in ipairs(view.wipe) do
			local f = math.clamp((w - c.d * 0.6) / 0.4, 0, 1)
			if f < 1 then
				done = false
			end
			c.f.Size = UDim2.new(1 / c.gx * f + 0.002, 0, 1 / c.gy * f + 0.002, 0)
		end
		return done
	end
	return false
end

-- ===================== runtime (ReplicatedFirst) =====================
-- weighted stages; each has a time cap so a stuck asset never blocks the game
local STAGES = {
	{ id = "game", w = 0.15, cap = 25, label = "CHARTING THE SEAS..." },
	{ id = "shared", w = 0.05, cap = 20, label = "UNROLLING THE MAPS..." },
	{ id = "assets", w = 0.3, cap = 14, label = "WAKING THE CREW AND THE BEASTS..." },
	{ id = "cutscenes", w = 0.15, cap = 10, label = "REHEARSING THE TALES..." },
	{ id = "sounds", w = 0.15, cap = 10, label = "TUNING THE FIDDLES..." },
	{ id = "icons", w = 0.1, cap = 8, label = "PAINTING THE SAILS..." },
	{ id = "world", w = 0.1, cap = 10, label = "RAISING THE ISLANDS..." },
}
-- the title stage pier (UI/Menu STAGE_CF): stream + preload the scenery around it
local MENU_STAGE = Vector3.new(-430, 3.2, 26)
local WORLD_RADIUS = 360

-- PreloadAsync in the background with a per-item callback; waits until done or the cap, then moves on
local function preload(list, cap, onFrac)
	local CP = game:GetService("ContentProvider")
	local n = #list
	if n == 0 then
		onFrac(1)
		return
	end
	local done, finished = 0, false
	task.spawn(function()
		pcall(function()
			CP:PreloadAsync(list, function()
				done += 1
				onFrac(done / n)
			end)
		end)
		finished = true
	end)
	local t0 = os.clock()
	while not finished and os.clock() - t0 < cap do
		task.wait(0.05)
	end
	onFrac(1)
end

local function soundList(RS)
	local ok, Sounds = pcall(require, RS.Shared.Config.Sounds)
	local list = {}
	if ok and type(Sounds) == "table" then
		for name, def in pairs(Sounds) do
			if type(def) == "table" and (string.sub(name, 1, 3) == "Cut" or string.sub(name, 1, 5) == "Music" or string.sub(name, 1, 3) == "Blk") then
				local id = def.id ~= "" and def.id or def.fallback
				if type(id) == "string" and id ~= "" then
					table.insert(list, new("Sound", { SoundId = id }))
				end
			end
		end
	end
	return list, ok and Sounds or nil
end

local function cutList(RS)
	local ok, Anims = pcall(require, RS.Shared.Config.Animations)
	local list = {}
	if ok and type(Anims) == "table" then
		for name, id in pairs(Anims) do
			if string.sub(name, 1, 4) == "Cut_" and tonumber(id) then
				table.insert(list, new("Animation", { AnimationId = "rbxassetid://" .. id }))
			end
		end
	end
	return list
end

local function iconList(RS)
	local list = {}
	for _, cfg in ipairs({ "Icons", "Textures" }) do
		local m = RS.Shared.Config:FindFirstChild(cfg)
		local ok, t = pcall(require, m)
		if ok and type(t) == "table" then
			for _, id in pairs(t) do
				if type(id) == "string" and string.find(id, "rbxassetid://", 1, true) then
					table.insert(list, new("ImageLabel", { Image = id }))
				end
			end
		end
	end
	return list
end

-- textured / meshed scenery within WORLD_RADIUS of the title pier (walked in chunks so a huge map never stalls a frame)
local function worldList()
	local world = workspace:FindFirstChild("World")
	local list = {}
	if not world then
		return list
	end
	local r2 = WORLD_RADIUS * WORLD_RADIUS
	for i, d in ipairs(world:GetDescendants()) do
		if d:IsA("MeshPart") or d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance") then
			local part = d:IsA("BasePart") and d or d.Parent
			if part and part:IsA("BasePart") then
				local v = part.Position - MENU_STAGE
				if v.X * v.X + v.Z * v.Z < r2 then
					table.insert(list, d)
				end
			end
		end
		if i % 4000 == 0 then
			task.wait()
		end
	end
	return list
end

function LoadingScreen.Run()
	local Players = game:GetService("Players")
	local RS = game:GetService("ReplicatedStorage")
	local RunService = game:GetService("RunService")
	local UIS = game:GetService("UserInputService")
	local ReplicatedFirst = game:GetService("ReplicatedFirst")
	pcall(function()
		ReplicatedFirst:RemoveDefaultLoadingScreen()
	end)
	local player = Players.LocalPlayer
	local pg = player:WaitForChild("PlayerGui")
	-- MenuKeep: UI/Menu hides every other ScreenGui while it is open, but not this one
	local gui = new("ScreenGui", { Name = "GVLoading", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 200, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
	gui:SetAttribute("MenuKeep", true)
	gui:SetAttribute("Done", false)
	local scaleObj = new("UIScale", { Parent = gui })
	local holder = new("Frame", { Name = "Design", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1300, 820), Parent = gui })
	local cam = workspace.CurrentCamera
	local function vp()
		return cam and cam.ViewportSize or Vector2.new(1300, 820)
	end
	local v0 = vp()
	local s0 = math.clamp(math.min(v0.Y / 820, v0.X / 1300), 0.42, 1.3)
	local phone = UIS.TouchEnabled and not UIS.KeyboardEnabled or s0 < 0.6
	local view = LoadingScreen.Build(holder, { phone = phone })
	local function fit()
		local v = vp()
		local s = math.clamp(math.min(v.Y / 820, v.X / 1300), 0.42, 1.3)
		scaleObj.Scale = s
		holder.Size = UDim2.fromOffset(v.X / s, v.Y / s)
	end
	fit()
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
	local inputKind = UIS.TouchEnabled and not UIS.KeyboardEnabled and "touch" or (UIS.GamepadEnabled and not UIS.KeyboardEnabled and "pad" or "key")
	LoadingScreen.SetPrompt(view, inputKind)

	local essentials, finished, wantSkip, pressed = false, false, false, false
	local wiped = false
	local conn = RunService.RenderStepped:Connect(function(dt)
		if LoadingScreen.Step(view, math.min(dt, 0.1)) and not wiped then
			wiped = true
		end
	end)

	local clickId
	local function onInput(input)
		local t = input.UserInputType
		local isPress = t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch
			or (string.sub(t.Name, 1, 7) == "Gamepad" and input.KeyCode ~= Enum.KeyCode.Thumbstick1 and input.KeyCode ~= Enum.KeyCode.Thumbstick2)
		if not isPress then
			return
		end
		if view.mode == "press" then
			pressed = true
		elseif view.mode == "loading" and essentials then
			wantSkip = true
		end
	end
	local inConn = UIS.InputBegan:Connect(onInput)

	-- stages
	local base = 0
	local function stageRun(st, fn)
		LoadingScreen.SetProgress(view, base, st.label)
		local ok, err = pcall(fn, function(f)
			LoadingScreen.SetProgress(view, base + st.w * math.clamp(f, 0, 1))
		end, st.cap)
		if not ok then
			warn("[Loading] " .. st.id .. ": " .. tostring(err))
		end
		base += st.w
		LoadingScreen.SetProgress(view, base)
	end
	local Sounds
	task.spawn(function()
		local t0 = os.clock()
		for _, st in ipairs(STAGES) do
			if wantSkip then
				break
			end
			stageRun(st, function(frac, cap)
				if st.id == "game" then
					local s = os.clock()
					while not game:IsLoaded() and os.clock() - s < cap do
						frac((os.clock() - s) / cap * 0.9)
						task.wait(0.1)
					end
				elseif st.id == "shared" then
					local shared = RS:WaitForChild("Shared", cap)
					if shared then
						local cfg = shared:WaitForChild("Config", cap)
						local gc = cfg and cfg:WaitForChild("GameConfig", 5)
						local ok, G = pcall(require, gc)
						if ok and type(G) == "table" then
							local vl = view.root:FindFirstChild("Version")
							if vl then
								vl.Text = "VERSION " .. tostring(G.Version)
							end
						end
					end
					essentials = true
					view.skip.Visible = true
				elseif st.id == "assets" then
					local assets = RS:WaitForChild("Assets", 6)
					if assets then
						preload({ assets }, cap, frac)
					end
				elseif st.id == "cutscenes" then
					preload(cutList(RS), cap, frac)
				elseif st.id == "sounds" then
					local list
					list, Sounds = soundList(RS)
					preload(list, cap, frac)
				elseif st.id == "icons" then
					preload(iconList(RS), cap, frac)
				elseif st.id == "world" then
					if workspace.StreamingEnabled then
						pcall(function()
							player:RequestStreamAroundAsync(MENU_STAGE, cap * 0.5)
						end)
					end
					frac(0.3)
					preload(worldList(), cap * 0.5, function(f)
						frac(0.3 + 0.7 * f)
					end)
				end
			end)
		end
		finished = true
		print(string.format("[Loading] %.1f s%s", os.clock() - t0, wantSkip and " (skipped)" or ""))
	end)

	-- wait for the stages (or a skip once the essentials are in)
	while not finished and not wantSkip do
		task.wait(0.05)
	end
	if not wantSkip then
		task.wait(0.35) -- let the bar reach 100%
		LoadingScreen.ShowPress(view)
		while not pressed do
			task.wait(0.03)
		end
	end
	-- the confirm blip
	if Sounds and Sounds.BlkClick then
		local d = Sounds.BlkClick
		clickId = d.id ~= "" and d.id or d.fallback
	end
	if clickId then
		local snd = new("Sound", { SoundId = clickId, Volume = 0.6, Parent = gui })
		snd:Play()
	end
	inConn:Disconnect()
	LoadingScreen.StartWipe(view)
	while not wiped do
		task.wait()
	end
	-- black: hand over to the title menu (it shows the character slots and fades in from black)
	gui:SetAttribute("Done", true)
	player:SetAttribute("GVLoadingDone", true) -- UI/Menu opened later than this still starts on the slots
	view.root.BackgroundTransparency = 1
	for _, ch in ipairs(view.root:GetChildren()) do
		if ch.Name ~= "Wipe" then
			ch.Visible = false
		end
	end
	task.wait(0.15)
	-- fade the black cells away
	local t0 = os.clock()
	while os.clock() - t0 < 0.5 do
		local a = (os.clock() - t0) / 0.5
		for _, c in ipairs(view.wipe) do
			c.f.BackgroundTransparency = a
		end
		task.wait()
	end
	conn:Disconnect()
	gui:Destroy()
end

return LoadingScreen
