-- LoadingScreen (0.1.456, owner: "a Loading Screen that loads the characters, scenes and cutscenes, then PRESS ANY KEY,
-- then the character slots"; 0.1.461 v2, owner: a detailed pixel scene instead of the night sea). Lives in
-- ReplicatedFirst, so it runs on the client's first frame, before anything else has replicated: it may NOT require
-- UIKit or other client modules (they arrive later). Everything is built from plain Instances.
--   LoadingScreen.Build(parent, opts) -> view  : the screen only (the UI harness snapshots it)
--   LoadingScreen.Run()                        : Loading.client.lua: build, preload in batches, title, hand over
-- Scene (v2): we stand on a ship's deck sailing toward an island at golden hour, a sparkling star over the island.
-- Four pixel layers (tools/gen_loading_layers.py; painted with the ElevenLabs image tool from our own prompts, snapped
-- to a 680 x 384 pixel grid, drawn with ResampleMode Pixelated): sky, sea (cut into strips that sway), island, deck
-- (rolls + pitches like a ship under way, the world moves the other way a little). Overlays: the sun star pulses,
-- glitter twinkles on the sun path, foam sprays at the bow. Loading UI = only a spinner arc bottom right.
-- Flow: weighted preload stages (each with a time cap, never blocks forever) -> the title builds in front of the scene
-- (LARPTALES slams down: squash, screen shake, dust puff; VOXEL SEAS slams; the ship's wheel drops and spins, then
-- settles; the saga line is revealed by blowing dust) -> PRESS ANY KEY (TAP TO START / PRESS ANY BUTTON) blinks ->
-- (0.1.469, owner) the key sails us in: the title flies off, the scene zooms toward the island (sea + deck faster than
-- the sky: parallax), fade to black -> ScreenGui attribute "Done" (UI/Menu waits for it and fades in on the slots).
-- A key / tap during loading skips the rest once the essentials (game loaded + ReplicatedStorage.Shared) are in; a
-- key during the title jumps to its end.
local LoadingScreen = {}

local PIXEL = Font.fromEnum(Enum.Font.Arcade)

local C = {
	edge = Color3.fromRGB(8, 8, 16),
	cream = Color3.fromRGB(250, 240, 214),
	sun = Color3.fromRGB(255, 246, 214),
	gold = Color3.fromRGB(255, 214, 120),
	dust = Color3.fromRGB(196, 160, 118),
	foam = Color3.fromRGB(246, 250, 255),
	dusk = Color3.fromRGB(46, 40, 70),
}

-- uploaded Image ids (Studio MCP open_cloud_invoke, creator 1527424396). 0 = not uploaded: that layer is skipped.
LoadingScreen.IMAGES = {
	sky = 120496612938049, sea = 74415648333576, island = 111267818283221, deck = 94144618309115, -- assets/ui/ls_*.png
	logoTop = 135911135892697, logoBottom = 117737811111502, logoWheel = 78150807448648, logoSaga = 127100783373588, -- assets/logo
}
-- layer rects on the 680 x 384 grid (gen_loading_layers.py prints them)
local SCENE = { w = 680, h = 384, horizon = 198, island = { x = 160, y = 148, w = 184, h = 54 }, sun = { x = 340, y = 120 } }
-- logo pieces in logo pixels (gen_logo.py --parts prints them)
local LOGO = {
	w = 208, h = 93,
	top = { x = 13, y = 2, w = 188, h = 25 },
	bottom = { x = 1, y = 50, w = 205, h = 26 },
	wheel = { x = 93, y = 25, w = 29, h = 29 },
	saga = { x = 57, y = 81, w = 93, h = 10 },
}
-- sea strips (grid rows from the horizon down, near rows are taller and sway more)
local STRIPS = { 6, 8, 10, 12, 16, 20, 26, 32, 56 }
-- the title sequence (seconds after the load ends)
local TITLE = { top = 0, bottom = 0.7, wheel = 1.4, saga = 2.4, prompt = 3.5, drop = 0.3 }
LoadingScreen.TITLE = TITLE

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

local function img(id)
	return "rbxassetid://" .. tostring(id)
end

local function pxImage(parent, id, props)
	local l = new("ImageLabel", { BackgroundTransparency = 1, BorderSizePixel = 0, Image = img(id), ResampleMode = Enum.ResamplerMode.Pixelated, Parent = parent })
	for k, v in pairs(props) do
		l[k] = v
	end
	return l
end

local function grid(x, y)
	return UDim2.fromScale(x / SCENE.w, y / SCENE.h)
end

local function easeOutBack(x)
	local c1 = 1.70158
	local c3 = c1 + 1
	return 1 + c3 * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end

-- opts: { phone = bool, aspect = number (root width / height, else read from AbsoluteSize) }
function LoadingScreen.Build(parent, opts)
	opts = opts or {}
	local phone = opts.phone == true
	local view = { t = 0, mode = "loading", phone = phone, aspect = opts.aspect, shake = 0, fx = {} }
	local root = new("Frame", { Name = "LoadingRoot", BackgroundColor3 = C.dusk, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = parent })
	view.root = root
	-- UI/PixelUI (which watches all of PlayerGui) must not refit these texts: sizes here are final, in design pixels
	root:SetAttribute("PxKeep", true)
	local I = LoadingScreen.IMAGES

	-- ===== the scene: a 16:9 frame that covers the screen (sized in Step), every layer in grid units =====
	local scene = new("Frame", { Name = "Scene", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = root })
	view.scene = scene
	local world = new("Frame", { Name = "World", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = scene })
	view.world = world
	if I.sky ~= 0 then
		pxImage(world, I.sky, { Name = "Sky", Size = grid(SCENE.w, SCENE.horizon + 2), ZIndex = 1 })
	end
	view.strips = {}
	local y0 = 0
	for i, h in ipairs(STRIPS) do
		if I.sea ~= 0 then
			local s = pxImage(world, I.sea, {
				Name = "Sea" .. i, ImageRectOffset = Vector2.new(0, y0), ImageRectSize = Vector2.new(SCENE.w, h),
				AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, (SCENE.horizon + y0) / SCENE.h),
				Size = UDim2.fromScale(1.05, (h + 0.6) / SCENE.h), ZIndex = 2,
			})
			table.insert(view.strips, { f = s, y = (SCENE.horizon + y0) / SCENE.h, h = (h + 0.6) / SCENE.h, amp = 0.6 + i * 0.55, sp = 0.8 + i * 0.07, ph = i * 0.9 })
		end
		y0 += h
	end
	local isl = SCENE.island
	if I.island ~= 0 then
		view.island = pxImage(world, I.island, { Name = "Island", Position = grid(isl.x, isl.y), Size = grid(isl.w, isl.h), ZIndex = 3 })
	end
	-- the sun star: pulsing long rays + a soft core over the painted star, a few twinkles around it
	local sun = new("Frame", { Name = "SunStar", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = grid(SCENE.sun.x, SCENE.sun.y), Size = grid(1, 1), ZIndex = 4, Parent = world })
	view.sun = sun
	view.rays = {}
	for i, r in ipairs({ { 0, 150, 2 }, { 90, 110, 2 }, { 45, 60, 1 }, { 135, 60, 1 } }) do
		local ray = new("Frame", {
			Name = "Ray" .. i, BackgroundColor3 = C.sun, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(0, r[2] * 2, 0, r[3] * 2), Rotation = r[1], BackgroundTransparency = 0.5, ZIndex = 4, Parent = sun,
		})
		new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }), Parent = ray })
		table.insert(view.rays, { f = ray, len = r[2] * 2, th = r[3] * 2, ph = i })
	end
	local core = new("Frame", { Name = "Core", BackgroundColor3 = C.sun, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 0.35, ZIndex = 4, Parent = sun })
	new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = core })
	view.core = core
	local rng = Random.new(11)
	view.twinkles = {}
	for i = 1, 9 do
		local tw = new("Frame", { Name = "Twinkle" .. i, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = grid(SCENE.sun.x + rng:NextNumber(-70, 70), SCENE.sun.y + rng:NextNumber(-55, 45)), Size = UDim2.fromOffset(10, 10), ZIndex = 4, Parent = world })
		new("Frame", { BackgroundColor3 = C.sun, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 2), Parent = tw })
		new("Frame", { BackgroundColor3 = C.sun, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 2, 1, 0), Parent = tw })
		table.insert(view.twinkles, { f = tw, ph = rng:NextNumber(0, 6.28), sp = rng:NextNumber(1.2, 2.6) })
	end
	-- glitter on the sun path: tiny squares that flash in a cone from the island toward the viewer
	view.glitter = {}
	for i = 1, 46 do
		local d = rng:NextNumber(0, 1) ^ 1.5 -- more near the horizon
		local gy = SCENE.horizon + 2 + d * 150
		local half = 10 + d * 70
		local gx = SCENE.sun.x - 18 + d * -10 + rng:NextNumber(-half, half)
		local s = rng:NextInteger(2, 3) + math.floor(d * 2)
		local g = new("Frame", { Name = "Glitter" .. i, BackgroundColor3 = i % 3 == 0 and C.gold or C.foam, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = grid(gx, gy), Size = UDim2.fromOffset(s * 2, s), BackgroundTransparency = 1, ZIndex = 3, Parent = world })
		table.insert(view.glitter, { f = g, x = gx, y = gy, ph = rng:NextNumber(0, 6.28), sp = rng:NextNumber(1.5, 3.5), row = 1 + math.floor(d * (#STRIPS - 1)) })
	end
	-- the deck (foreground, rolls + pitches) and the foam at its bow
	if I.deck ~= 0 then
		view.deck = pxImage(scene, I.deck, { Name = "Deck", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.52, 0.53), Size = UDim2.fromScale(1.08, 1.08), ZIndex = 6 })
	end
	view.foam = {}
	for i = 1, 26 do
		local s = rng:NextInteger(3, 7)
		local f = new("Frame", { Name = "Foam" .. i, BackgroundColor3 = C.foam, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(s, s), BackgroundTransparency = 1, ZIndex = 5, Parent = scene })
		table.insert(view.foam, { f = f, life = rng:NextNumber(0, 1.4), dur = rng:NextNumber(0.9, 1.4), rng = rng:NextNumber(0, 1), rng2 = rng:NextNumber(0, 1) })
	end

	-- ===== loading UI: only a spinner arc, bottom right =====
	local SP = phone and 96 or 70
	local spin = new("Frame", { Name = "Spinner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -32, 1, -30), Size = UDim2.fromOffset(SP, SP), ZIndex = 20, Parent = root })
	-- a soft dark disc behind it so it reads on the bright deck planks
	local disc = new("Frame", { Name = "Disc", BackgroundColor3 = C.edge, BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = spin })
	new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = disc })
	view.spinner, view.spinDots = spin, {}
	local N = 12
	local ds = phone and 12 or 9
	for i = 1, N do
		local a = (i - 1) / N * math.pi * 2
		local pos = UDim2.fromScale(0.5 + math.cos(a) * 0.34, 0.5 + math.sin(a) * 0.34)
		local sh = new("Frame", { BackgroundColor3 = C.edge, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(ds, ds), Position = pos + UDim2.fromOffset(2, 2), ZIndex = 21, Parent = spin })
		local d = new("Frame", { BackgroundColor3 = C.cream, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(ds, ds), Position = pos, ZIndex = 22, Parent = spin })
		view.spinDots[i] = { f = d, sh = sh }
	end

	-- ===== the title (hidden until the load ends) =====
	local S = phone and 4.2 or 3.6 -- design px per logo pixel
	local logo = new("Frame", { Name = "Logo", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, phone and 0.3 or 0.27), Size = UDim2.fromOffset(LOGO.w * S, LOGO.h * S), Visible = false, ZIndex = 10, Parent = root })
	view.logo, view.S, view.logoY = logo, S, phone and 0.3 or 0.27
	view.parts = {}
	for _, key in ipairs({ "top", "bottom", "wheel", "saga" }) do
		local r = LOGO[key]
		local id = I["logo" .. string.upper(string.sub(key, 1, 1)) .. string.sub(key, 2)]
		local cx, cy = (r.x + r.w / 2) / LOGO.w, (r.y + r.h / 2) / LOGO.h
		local holder = new("Frame", { Name = "Part_" .. key, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(cx, cy), Size = UDim2.fromOffset(r.w * S, r.h * S), Visible = false, ZIndex = key == "wheel" and 11 or 12, Parent = logo })
		local pic
		if id ~= 0 then
			pic = pxImage(holder, id, { Name = "Pic", Size = UDim2.fromScale(1, 1), ZIndex = holder.ZIndex })
		end
		view.parts[key] = { f = holder, pic = pic, cx = cx, cy = cy, w = r.w * S, h = r.h * S }
	end
	-- the saga line is revealed left to right behind the blowing dust: its picture sits in a clipping frame
	local sg = view.parts.saga
	if sg.pic then
		local clip = new("Frame", { Name = "Reveal", BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromScale(0, 1), ZIndex = sg.f.ZIndex, Parent = sg.f })
		sg.pic.Parent = clip
		sg.pic.Size = UDim2.fromOffset(sg.w, sg.h)
		sg.clip = clip
	end
	-- PRESS ANY KEY
	local k = phone and 1.4 or 1
	local prompt = new("TextLabel", {
		Name = "Prompt", BackgroundTransparency = 1, Text = "PRESS ANY KEY", TextSize = 28 * k, TextColor3 = C.cream, FontFace = PIXEL,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), Size = UDim2.fromOffset(700, 44 * k), TextTransparency = 1, Visible = false, ZIndex = 15, Parent = root,
	})
	view.promptStroke = new("UIStroke", { Color = C.edge, Thickness = 3, LineJoinMode = Enum.LineJoinMode.Miter, Transparency = 1, Parent = prompt })
	view.prompt = prompt

	-- the black fade at the end of the sail-in (0.1.469, was a block wipe)
	view.black = new("Frame", { Name = "Black", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 40, Parent = root })
	view.sailT = nil
	return view
end

-- kept for the runtime's stage calls: the bar and the stage line are gone (owner: only a spinner), so this only
-- remembers the value
function LoadingScreen.SetProgress(view, p)
	view.progress = math.max(view.progress or 0, math.clamp(p, 0, 1))
end

function LoadingScreen.SetPrompt(view, kind)
	view.prompt.Text = (kind == "touch" and "TAP TO START") or (kind == "pad" and "PRESS ANY BUTTON") or "PRESS ANY KEY"
end

-- the load is done: hide the spinner, start the title sequence. `instant` = show the finished title at once.
-- `onBeat(name)` is called on each beat ("slam", "wheel", "dust") for sounds.
function LoadingScreen.ShowPress(view, instant, onBeat)
	view.mode = "title"
	view.titleT = instant and (view.t - TITLE.prompt - 1) or view.t
	view.onBeat = onBeat
	view.beats = {}
	view.spinner.Visible = false
	view.logo.Visible = true
end

-- jump the title sequence to its end (a key pressed while it plays)
function LoadingScreen.FinishTitle(view)
	if view.titleT and view.t - view.titleT < TITLE.prompt then
		view.titleT = view.t - TITLE.prompt
		view.beats = { slam1 = true, slam2 = true, wheel = true, dust = true }
	end
end

function LoadingScreen.TitleDone(view)
	return view.titleT ~= nil and view.t - view.titleT >= TITLE.prompt
end

-- the key was pressed: sail in toward the island, then fade to black (Step returns true once black has held)
function LoadingScreen.StartSailIn(view)
	view.mode = "sail"
	view.sailT = view.t
end

-- sail-in timeline (seconds after the key): title out, zoom (ease-in), black fade, hold
LoadingScreen.SAIL = { titleOut = 0.25, zoom0 = 0.05, zoom = 1.45, fade0 = 1.15, fade = 0.4, hold = 0.25, k = 2.6 }
-- where the island sits on the 680 x 384 grid (zoom focus) and the horizon (the sea scales from there, so no gap)
local FOCUS = Vector2.new((SCENE.island.x + SCENE.island.w * 0.45) / SCENE.w, (SCENE.island.y + SCENE.island.h * 0.55) / SCENE.h)

-- a puff of pixel dust (impact) or a sweep (saga reveal), animated in Step
local function dust(view, x, y, n, sweep)
	local rng = view.rng or Random.new(3)
	view.rng = rng
	for _ = 1, n do
		local s = rng:NextInteger(sweep and 5 or 8, sweep and 11 or 20)
		local f = new("Frame", { BackgroundColor3 = C.dust:Lerp(C.cream, rng:NextNumber(0, 0.5)), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(s, s), ZIndex = 13, Parent = view.logo })
		local p = {
			f = f, t0 = view.t, life = rng:NextNumber(0.5, 0.9) * (sweep and 1.5 or 1),
			x = x + (sweep and rng:NextNumber(-60, 0) or rng:NextNumber(-0.45, 0.45) * view.logo.Size.X.Offset),
			y = y + (sweep and rng:NextNumber(-24, 24) or rng:NextNumber(-6, 6)),
			vx = sweep and rng:NextNumber(380, 620) or rng:NextNumber(-260, 260),
			vy = sweep and rng:NextNumber(-30, 20) or rng:NextNumber(-170, -50),
		}
		table.insert(view.fx, p)
	end
end

-- per-frame motion; returns true once the sail-in has faded to black and held
function LoadingScreen.Step(view, dt)
	view.t += dt
	local t = view.t
	-- cover-fit the 16:9 scene (+5% overscan so the rocking never shows an edge)
	local aspect = view.aspect or 1300 / 820
	if not view.aspect then -- live: read the real size (the UI harness passes opts.aspect: no AbsoluteSize there)
		local abs = view.root.AbsoluteSize
		if abs.Y > 0 then
			aspect = abs.X / abs.Y
		end
	end
	local sa = SCENE.w / SCENE.h
	local sx, sy = 1, 1
	if aspect > sa then
		sy = aspect / sa
	else
		sx = sa / aspect
	end
	-- the ship under way: slow roll + pitch + a small bob; the world drifts the other way (parallax)
	local roll = math.sin(t * 0.55) * 1.1 + math.sin(t * 1.27) * 0.3
	local pitch = math.sin(t * 0.55 + 1.2) * 0.011 + math.sin(t * 1.7) * 0.003
	local shake = 0
	if view.shake > 0 then
		view.shake = math.max(0, view.shake - dt)
		shake = view.shake
	end
	local shx = shake > 0 and math.sin(t * 90) * 9 * shake / 0.35 or 0
	local shy = shake > 0 and math.cos(t * 77) * 7 * shake / 0.35 or 0
	view.scene.Size = UDim2.fromScale(sx * 1.05, sy * 1.05)
	view.scene.Position = UDim2.new(0.5, shx, 0.5, shy)
	-- sail-in zoom (0.1.469): z eases in from 1; the world (sky, island, sun) scales by z around the island while the
	-- island drifts toward the middle, the sea scales a bit more from the horizon and the deck much more (parallax:
	-- near things rush past), so it reads as sailing in
	local z, q = 1, 0
	local SA = LoadingScreen.SAIL
	if view.sailT then
		q = math.clamp((t - view.sailT - SA.zoom0) / SA.zoom, 0, 1)
		z = 1 + (SA.k - 1) * q * q
	end
	view.zoom, view.zoomQ = z, q
	local fx = FOCUS.X + (0.5 - FOCUS.X) * q * q * 0.8
	local fy = FOCUS.Y + (0.47 - FOCUS.Y) * q * q * 0.8
	view.world.Size = UDim2.fromScale(z, z)
	view.world.Position = UDim2.fromScale(fx - FOCUS.X * z, fy - FOCUS.Y * z - pitch * 0.35 * z)
	if view.deck then
		local kd = z ^ 2.2
		view.deck.Rotation = roll * (1 + q)
		view.deck.Size = UDim2.fromScale(1.08 * kd, 1.08 * kd)
		view.deck.Position = UDim2.fromScale(fx + (0.52 - fx) * kd, fy + (0.53 + pitch - fy) * kd)
	end
	-- sea strips sway (near rows more), glitter flashes on the sun path
	local hz = SCENE.horizon / SCENE.h
	local ks = z ^ 0.6 -- extra sea scale inside the world, from the horizon down (the sky edge never opens a gap)
	for _, s in ipairs(view.strips) do
		local off = math.floor(math.sin(t * s.sp + s.ph) * s.amp + 0.5) / SCENE.w
		if ks == 1 then
			s.f.Position = UDim2.fromScale(0.5 + off, s.y)
		else
			s.f.Position = UDim2.fromScale(FOCUS.X + (0.5 + off - FOCUS.X) * ks, hz + (s.y - hz) * ks)
			s.f.Size = UDim2.fromScale(1.05 * ks, s.h * ks)
		end
	end
	for _, g in ipairs(view.glitter) do
		local v = math.sin(t * g.sp + g.ph)
		g.f.BackgroundTransparency = v > 0.55 and (1 - (v - 0.55) / 0.45) * 0.6 or 1
		local st = view.strips[g.row]
		local off = st and (math.sin(t * st.sp + st.ph) * st.amp) or 0
		g.f.Position = grid(g.x + off, g.y)
	end
	if view.island then
		view.island.Position = grid(SCENE.island.x + math.floor(math.sin(t * 0.21) * 1.5 + 0.5), SCENE.island.y)
	end
	-- sun star: rays breathe, the core pulses, twinkles flash
	for _, r in ipairs(view.rays) do
		local b = 0.5 + 0.5 * math.sin(t * 1.6 + r.ph)
		r.f.Size = UDim2.fromOffset(r.len * (0.85 + 0.25 * b), r.th)
		r.f.BackgroundTransparency = 0.55 - 0.3 * b
	end
	view.sun.Rotation = math.sin(t * 0.3) * 4
	local cb = 0.5 + 0.5 * math.sin(t * 2.1)
	view.core.Size = UDim2.fromOffset(14 + cb * 8, 14 + cb * 8)
	view.core.BackgroundTransparency = 0.5 - cb * 0.25
	for _, tw in ipairs(view.twinkles) do
		local v = math.sin(t * tw.sp + tw.ph)
		tw.f.Visible = v > 0.2
		local s = 6 + math.floor(math.max(0, v) * 8)
		tw.f.Size = UDim2.fromOffset(s, s)
	end
	-- bow foam: bursts out along the hull, drifts back and fades (moves with the deck's pitch)
	for _, f in ipairs(view.foam) do
		f.life += dt
		if f.life > f.dur then
			f.life -= f.dur
			f.rng, f.rng2 = math.random(), math.random()
		end
		local a = f.life / f.dur
		local fx = 0.385 - f.rng * 0.05 - a * (0.07 + f.rng2 * 0.06)
		local fy = 0.93 + f.rng2 * 0.06 - math.sin(a * math.pi) * (0.03 + f.rng * 0.04) + pitch
		f.f.Position = UDim2.fromScale(fx, fy)
		f.f.BackgroundTransparency = math.clamp(0.1 + a * 0.9, 0, 1)
	end
	-- spinner: a bright head with a fading tail running round
	if view.spinner.Visible then
		local n = #view.spinDots
		local head = math.floor(t * 14) % n
		for i, d in ipairs(view.spinDots) do
			local back = (head - (i - 1)) % n
			d.f.BackgroundTransparency = back < 7 and back / 8 or 1
			d.f.BackgroundColor3 = back == 0 and C.gold or C.cream
			d.sh.BackgroundTransparency = back < 7 and 0.3 + back / 10 or 1
		end
	end
	-- the title sequence
	if view.titleT then
		local tt = t - view.titleT
		local function slam(key, at, beat)
			local p = view.parts[key]
			local u = tt - at
			p.f.Visible = u >= 0
			if u < 0 then
				return
			end
			local yOff, sxm, sym = 0, 1, 1
			if u < TITLE.drop then
				local q = u / TITLE.drop
				yOff = -(1 - q * q) * 520
				sym = 1.12
				sxm = 0.92
			else
				local v = u - TITLE.drop
				if not view.beats[beat] then
					view.beats[beat] = true
					view.shake = 0.35
					dust(view, p.cx * view.logo.Size.X.Offset, p.cy * view.logo.Size.Y.Offset + p.h * 0.5 + 6, 24, false)
					if view.onBeat then
						view.onBeat("slam")
					end
				end
				-- impact squash: wide + flat, springs back
				local k2 = math.exp(-v * 9) * math.cos(v * 26)
				sxm = 1 + 0.16 * k2
				sym = 1 - 0.24 * k2
			end
			p.f.Size = UDim2.fromOffset(p.w * sxm, p.h * sym)
			p.f.Position = UDim2.new(p.cx, 0, p.cy, yOff + p.h * (1 - sym) * 0.5)
		end
		slam("top", TITLE.top, "slam1")
		slam("bottom", TITLE.bottom, "slam2")
		-- the wheel drops in spinning and settles with a little wobble
		local w = view.parts.wheel
		local u = tt - TITLE.wheel
		w.f.Visible = u >= 0
		if u >= 0 then
			if not view.beats.wheel then
				view.beats.wheel = true
				if view.onBeat then
					view.onBeat("wheel")
				end
			end
			local q = math.clamp(u / 0.55, 0, 1)
			local y = -(1 - easeOutBack(q)) * 300
			local rot
			if u < 0.55 then
				rot = (1 - q) ^ 2 * 900
			else
				local v = u - 0.55
				rot = math.exp(-v * 5) * math.sin(v * 16) * 14
			end
			w.f.Position = UDim2.new(w.cx, 0, w.cy, y)
			w.f.Rotation = rot
		end
		-- the saga line: a gust of dust sweeps left to right and leaves the words behind it
		local sg = view.parts.saga
		u = tt - TITLE.saga
		sg.f.Visible = u >= 0
		if u >= 0 then
			if not view.beats.dust then
				view.beats.dust = true
				dust(view, (sg.cx * view.logo.Size.X.Offset) - sg.w * 0.6, sg.cy * view.logo.Size.Y.Offset, 34, true)
				if view.onBeat then
					view.onBeat("dust")
				end
			end
			local q = math.clamp(u / 0.8, 0, 1)
			if sg.clip then
				sg.clip.Size = UDim2.fromScale(q, 1)
			end
		end
		-- PRESS ANY KEY: fades in, then a slow blink + breathe
		u = tt - TITLE.prompt
		view.prompt.Visible = u >= 0
		if u >= 0 then
			view.prompt.TextTransparency = u < 0.5 and (1 - u / 0.5) or (math.sin(u * 2.6) > -0.5 and 0 or 0.75)
			view.promptStroke.Transparency = view.prompt.TextTransparency
			view.prompt.Position = UDim2.new(0.5, 0, 0.6, math.floor(math.sin(u * 1.8) * 3))
		end
		-- the whole title bobs gently once it stands
		view.logo.Position = UDim2.new(0.5, 0, view.logoY, tt > TITLE.prompt and math.floor(math.sin(tt * 1.1) * 3) or 0)
	end
	-- sail-in: the title flies up + fades, sun-path glitter and bow foam go (they do not follow the zoom), then black
	if view.sailT then
		local u = t - view.sailT
		local o = math.clamp(u / SA.titleOut, 0, 1)
		view.logo.Position = UDim2.new(0.5, 0, view.logoY, -o * o * 140)
		for _, p in pairs(view.parts) do
			if p.pic then
				p.pic.ImageTransparency = o
			end
		end
		view.prompt.TextTransparency = math.max(view.prompt.TextTransparency, o)
		view.promptStroke.Transparency = view.prompt.TextTransparency
		view.prompt.Visible = o < 1
		view.logo.Visible = o < 1
		for _, g in ipairs(view.glitter) do
			g.f.Visible = false
		end
		for _, f in ipairs(view.foam) do
			f.f.Visible = false
		end
		view.spinner.Visible = false
		local b = math.clamp((u - SA.fade0) / SA.fade, 0, 1)
		view.black.BackgroundTransparency = 1 - b
		return u >= SA.fade0 + SA.fade + SA.hold
	end
	-- dust particles (impact puffs + the saga gust)
	for i = #view.fx, 1, -1 do
		local p = view.fx[i]
		local a = (t - p.t0) / p.life
		if a >= 1 then
			p.f:Destroy()
			table.remove(view.fx, i)
		else
			local e = t - p.t0
			p.f.Position = UDim2.fromOffset(p.x + p.vx * e, p.y + p.vy * e + 60 * e * e)
			p.f.BackgroundTransparency = a * a
		end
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

-- the title beats (slam thuds, the wheel whoosh, the dust gust) + the sea under the scene
local TITLE_SOUNDS = { HammerThud = true, FinisherBoom = true, Whoosh = true, WindGust = true, AmbienceSea = true }

local function soundList(RS)
	local ok, Sounds = pcall(require, RS.Shared.Config.Sounds)
	local list = {}
	if ok and type(Sounds) == "table" then
		for name, def in pairs(Sounds) do
			if type(def) == "table" and (string.sub(name, 1, 3) == "Cut" or string.sub(name, 1, 5) == "Music" or string.sub(name, 1, 3) == "Blk" or TITLE_SOUNDS[name]) then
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
	-- 0.1.462 (owner: "my jazz from the moment you enter until the character is made"): the owner's jazz track starts
	-- on the first frame, before Config/Sounds has replicated, so its id is written here (keep it equal to
	-- Sounds.MusicJazz). Controllers/Audio adopts this same Sound (SoundService.GVMenuJazz) for the menu music channel,
	-- so it plays on through PRESS ANY KEY, the slots, Origin pick and the creator without a restart.
	pcall(function()
		local SoundService = game:GetService("SoundService")
		if not SoundService:FindFirstChild("GVMenuJazz") then
			local jazz = Instance.new("Sound")
			jazz.Name = "GVMenuJazz"
			jazz.SoundId = "rbxassetid://78909647577056"
			jazz.Looped = true
			jazz.Volume = 0.086 -- = Sounds.MusicJazz 0.24 x menu gain 0.6 x the default Music slider 0.6
			jazz.Parent = SoundService
			jazz:Play()
		end
	end)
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
	local sailed = false
	local conn = RunService.RenderStepped:Connect(function(dt)
		if LoadingScreen.Step(view, math.min(dt, 0.1)) and not sailed then
			sailed = true
		end
	end)

local function onInput(input)
		local t = input.UserInputType
		local isPress = t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch
			or (string.sub(t.Name, 1, 7) == "Gamepad" and input.KeyCode ~= Enum.KeyCode.Thumbstick1 and input.KeyCode ~= Enum.KeyCode.Thumbstick2)
		if not isPress then
			return
		end
		if view.mode == "title" then
			if LoadingScreen.TitleDone(view) then
				pressed = true
			else
				LoadingScreen.FinishTitle(view)
			end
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
	local Sounds, seaSound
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
						if cfg then
							cfg:WaitForChild("GameConfig", 5)
						end
					end
					essentials = true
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
					-- the sea under the scene, soft
					local amb = Sounds and Sounds.AmbienceSea
					local aid = amb and (amb.id ~= "" and amb.id or amb.fallback)
					if aid and aid ~= "" then
						-- 0.1.468 (owner: the sea slammed in at game start): soft (0.25 -> 0.1) and faded in over 3 s
						seaSound = new("Sound", { SoundId = aid, Volume = 0, Looped = true, Parent = gui })
						seaSound:Play()
						local snd = seaSound
						task.spawn(function()
							local t0 = os.clock()
							while snd.Parent and not pressed and os.clock() - t0 < 3 do
								snd.Volume = 0.1 * (os.clock() - t0) / 3
								task.wait(0.05)
							end
							if snd.Parent and not pressed then
								snd.Volume = 0.1
							end
						end)
					end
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
	local function sfx(name, vol, pitch)
		local d = Sounds and Sounds[name]
		local id = d and (d.id ~= "" and d.id or d.fallback)
		if id and id ~= "" then
			local snd = new("Sound", { SoundId = id, Volume = vol, PlaybackSpeed = pitch or 1, Parent = gui })
			snd:Play()
			snd.Ended:Connect(function()
				snd:Destroy()
			end)
		end
	end
	if not wantSkip then
		task.wait(0.2)
		local slams = 0
		LoadingScreen.ShowPress(view, false, function(beat)
			if beat == "slam" then
				slams += 1
				sfx("HammerThud", 0.7, slams == 1 and 0.9 or 1.05)
				sfx("FinisherBoom", 0.35, 0.8)
			elseif beat == "wheel" then
				sfx("Whoosh", 0.6, 0.85)
			elseif beat == "dust" then
				sfx("WindGust", 0.55, 1.1)
			end
		end)
		while not pressed do
			task.wait(0.03)
		end
	end
	-- the confirm blip + a soft whoosh as we sail in; the sea bed fades out with the picture
	sfx("BlkClick", 0.6)
	sfx("Whoosh", 0.35, 0.6)
	if seaSound then
		game:GetService("TweenService"):Create(seaSound, TweenInfo.new(1.5), { Volume = 0 }):Play()
	end
	inConn:Disconnect()
	LoadingScreen.StartSailIn(view)
	while not sailed do
		task.wait()
	end
	if seaSound then
		seaSound:Destroy()
	end
	-- black: hand over to the title menu (it shows the character slots and fades in from black)
	gui:SetAttribute("Done", true)
	player:SetAttribute("GVLoadingDone", true) -- UI/Menu opened later than this still starts on the slots
	-- 0.1.462: if no menu took the jazz over (TitleMenu off), let it go instead of looping forever
	task.delay(20, function()
		local j = game:GetService("SoundService"):FindFirstChild("GVMenuJazz")
		if j then
			j:Destroy()
		end
	end)
	view.root.BackgroundTransparency = 1
	conn:Disconnect()
	for _, ch in ipairs(view.root:GetChildren()) do
		if ch.Name ~= "Black" then
			ch.Visible = false
		end
	end
	task.wait(0.15)
	-- lift the black (the menu fades its slots in from its own black under it)
	local t0 = os.clock()
	while os.clock() - t0 < 0.5 do
		view.black.BackgroundTransparency = (os.clock() - t0) / 0.5
		task.wait()
	end
	gui:Destroy()
end

return LoadingScreen
