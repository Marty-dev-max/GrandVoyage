-- Sail emblem designer (0.1.120-remake, O9): draws the default emblems and the Crew Flag templates from shapes
-- (ellipses, bones, blades, 8-neighbour outlines) on a 32 x 32 grid, writes their rows into
-- src/shared/Config/SailArt.lua (between the GENERATED markers) and renders PNG previews.
-- usage: lune run tools/sailart.luau [outdir]      (default docs/screenshots; writes sailart_sheet.png)
--        lune run tools/sailart.luau --render-only  (only re-render what SailArt.lua holds)
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")

local N = 32
local SRC = "src/shared/Config/SailArt.lua"
local renderOnly = process.args[1] == "--render-only"
local outDir = (not renderOnly and process.args[1]) or "docs/screenshots"

-- ===== canvas =====
local function canvas(fill)
	local c = {}
	for i = 1, N * N do
		c[i] = fill or "0"
	end
	return c
end
local function inside(x, y)
	return x >= 0 and x < N and y >= 0 and y < N
end
local function set(c, x, y, v)
	if inside(x, y) then
		c[y * N + x + 1] = v
	end
end
local function get(c, x, y)
	return inside(x, y) and c[y * N + x + 1] or "0"
end
-- a mask from a predicate on pixel centres
local function mask(fn)
	local m = {}
	for y = 0, N - 1 do
		for x = 0, N - 1 do
			m[y * N + x + 1] = fn(x + 0.5, y + 0.5) and true or false
		end
	end
	return m
end
local function union(...)
	local ms = { ... }
	local m = {}
	for i = 1, N * N do
		for _, o in ipairs(ms) do
			if o[i] then
				m[i] = true
				break
			end
		end
		m[i] = m[i] or false
	end
	return m
end
local function minus(a, b)
	local m = {}
	for i = 1, N * N do
		m[i] = a[i] and not b[i]
	end
	return m
end
-- grow by d pixels (8 neighbours: bold square-ish cartoon outline)
local function grow(a, d)
	local m = a
	for _ = 1, d or 1 do
		local n = {}
		for y = 0, N - 1 do
			for x = 0, N - 1 do
				local on = m[y * N + x + 1]
				if not on then
					for dy = -1, 1 do
						for dx = -1, 1 do
							if inside(x + dx, y + dy) and m[(y + dy) * N + x + dx + 1] then
								on = true
							end
						end
					end
				end
				n[y * N + x + 1] = on
			end
		end
		m = n
	end
	return m
end
local function paint(c, m, v)
	for i = 1, N * N do
		if m[i] then
			c[i] = v
		end
	end
end
-- paint a shape with its outline (outline drawn first, under the shape)
local function inked(c, m, fillV, lineV, d)
	paint(c, minus(grow(m, d or 1), m), lineV or "1")
	paint(c, m, fillV)
end

-- ===== shapes (pixel-centre predicates) =====
local function ellipse(cx, cy, rx, ry)
	return function(px, py)
		local dx, dy = (px - cx) / rx, (py - cy) / ry
		return dx * dx + dy * dy <= 1
	end
end
local function rect(x0, y0, x1, y1) -- inclusive pixel coords
	return function(px, py)
		return px > x0 and px < x1 + 1 and py > y0 and py < y1 + 1
	end
end
local function seg(x0, y0, x1, y1, r)
	return function(px, py)
		local vx, vy = x1 - x0, y1 - y0
		local t = math.clamp(((px - x0) * vx + (py - y0) * vy) / (vx * vx + vy * vy), 0, 1)
		local dx, dy = px - (x0 + vx * t), py - (y0 + vy * t)
		return dx * dx + dy * dy <= r * r
	end
end
local function any(...)
	local fs_ = { ... }
	return function(px, py)
		for _, f in ipairs(fs_) do
			if f(px, py) then
				return true
			end
		end
		return false
	end
end
-- a bone from (x0,y0) to (x1,y1): shaft + two round knobs at each end
local function bone(x0, y0, x1, y1, shaft, knob, spread)
	local dx, dy = x1 - x0, y1 - y0
	local l = math.sqrt(dx * dx + dy * dy)
	local ux, uy = dx / l, dy / l
	local nx, ny = -uy, ux
	local parts = { seg(x0, y0, x1, y1, shaft) }
	for _, e in ipairs({ { x0, y0, 1 }, { x1, y1, -1 } }) do
		for _, s in ipairs({ -1, 1 }) do
			table.insert(parts, ellipse(e[1] + nx * spread * s - ux * 0.4 * e[3], e[2] + ny * spread * s - uy * 0.4 * e[3], knob, knob))
		end
	end
	return mask(any(table.unpack(parts)))
end
local function star(cx, cy, R, r, rot)
	-- point-in-polygon on the 10 corners of a 5-point star
	local pts = {}
	for i = 0, 9 do
		local a = math.rad((rot or -90) + i * 36)
		local rr = i % 2 == 0 and R or r
		table.insert(pts, { cx + math.cos(a) * rr, cy + math.sin(a) * rr })
	end
	return function(px, py)
		local inn = false
		local j = #pts
		for i = 1, #pts do
			local xi, yi, xj, yj = pts[i][1], pts[i][2], pts[j][1], pts[j][2]
			if (yi > py) ~= (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi then
				inn = not inn
			end
			j = i
		end
		return inn
	end
end

-- palette indices (Config/SailArt): 1 black 2 white 3 gold 4 navy 5 red 6 orange 7 green 8 sky 9 purple
-- a pink b brown c grey d pale yellow e teal f wine
local CX = 16 -- symmetric designs are mirrored about x = 16 (pixels 15 | 16)

-- the cartoon skull (owner ref 7 Dec): round cranium a bit wider at the top, two big round eye sockets, a small
-- nose, a short jaw of grid teeth (2 rows of 5), thick black outline. Generic: no hat, scarf or scar.
local function skull(c, opts)
	opts = opts or {}
	local oy = opts.dy or 0
	local cran = mask(any(ellipse(CX, 11.4 + oy, 9.2, 8.4), ellipse(CX, 15.2 + oy, 7.7, 5.2)))
	local jaw = mask(rect(CX - 7, 20 + oy, CX + 6, 25 + oy))
	local head = union(cran, jaw)
	paint(c, minus(grow(head, 1), head), "1")
	paint(c, head, "2")
	-- eye sockets
	paint(c, mask(ellipse(CX - 4.4, 13.0 + oy, 3.25, 3.35)), "1")
	paint(c, mask(ellipse(CX + 4.4, 13.0 + oy, 3.25, 3.35)), "1")
	-- nose: a little point-up triangle
	set(c, 15, 17 + oy, "1")
	set(c, 16, 17 + oy, "1")
	for x = 14, 17 do
		set(c, x, 18 + oy, "1")
	end
	-- teeth: the jaw block split by black lines into 2 rows of 5 (the upper row grows out of the face: no lip line)
	for x = CX - 7, CX + 6 do
		set(c, x, 23 + oy, "1") -- between the rows
	end
	for _, x in ipairs({ 11, 14, 17, 20 }) do
		for y = 21, 25 do
			set(c, x, y + oy, "1")
		end
	end
	if opts.highlight ~= false then
		-- a white glint in each socket: cute, reads as round from afar
		set(c, CX - 6, 11 + oy, "2")
		set(c, CX + 3, 11 + oy, "2")
	end
	return head
end

local function crossbones(c, opts)
	opts = opts or {}
	local a = bone(4.6, 4.6, 27.4, 27.4, opts.shaft or 1.75, opts.knob or 2.2, opts.spread or 1.75)
	local b = bone(27.4, 4.6, 4.6, 27.4, opts.shaft or 1.75, opts.knob or 2.2, opts.spread or 1.75)
	local both = union(a, b)
	paint(c, minus(grow(both, 1), both), "1")
	paint(c, both, opts.color or "2")
end

-- a cutlass from the hilt (hx, hy) toward (tx, ty), blade curving a little
local function cutlass(c, hx, hy, tx, ty, flip)
	local dx, dy = tx - hx, ty - hy
	local l = math.sqrt(dx * dx + dy * dy)
	local ux, uy = dx / l, dy / l
	local nx, ny = -uy * flip, ux * flip
	local blade = {}
	local steps = 8
	for i = 0, steps - 1 do
		local t0, t1 = i / steps, (i + 1) / steps
		local b0 = math.sin(t0 * math.pi * 0.9) * 1.3
		local b1 = math.sin(t1 * math.pi * 0.9) * 1.3
		local w = 1.8 - 1.0 * t1
		table.insert(blade, seg(hx + dx * t0 + nx * b0, hy + dy * t0 + ny * b0, hx + dx * t1 + nx * b1, hy + dy * t1 + ny * b1, w))
	end
	local bm = mask(any(table.unpack(blade)))
	local gx, gy = hx + ux * 0.5, hy + uy * 0.5
	local guard = mask(seg(gx - nx * 2.6, gy - ny * 2.6, gx + nx * 2.6, gy + ny * 2.6, 0.85))
	local grip = mask(seg(hx - ux * 3.6, hy - uy * 3.6, hx, hy, 0.95))
	local pommel = mask(ellipse(hx - ux * 4.6, hy - uy * 4.6, 1.3, 1.3))
	local all = union(bm, guard, grip, pommel)
	paint(c, minus(grow(all, 1), all), "1")
	paint(c, bm, "2")
	-- a bright edge along the blade's back
	for i = 1, N * N do
		local x, y = (i - 1) % N, (i - 1) // N
		if bm[i] then
			local px, py = x + 0.5 - hx, y + 0.5 - hy
			local side = px * nx + py * ny
			local t = (px * ux + py * uy) / l
			if side > math.sin(math.clamp(t, 0, 1) * math.pi * 0.9) * 1.3 + 0.05 then
				c[i] = "c"
			end
		end
	end
	paint(c, guard, "3")
	paint(c, grip, "b")
	paint(c, pommel, "3")
end

local function blackField()
	local c = canvas("1")
	return c
end

-- ===== designs =====
local designs = {}
local order = {}
local function add(id, c)
	designs[id] = c
	table.insert(order, id)
end

do -- default pirate Jolly Roger
	local c = blackField()
	crossbones(c)
	skull(c, { dy = 1 })
	add("Pirate", c)
end

do -- skull + bandana (a plain red scarf tied at the side: generic)
	local c = blackField()
	crossbones(c)
	local head = skull(c)
	local band = mask(function(px, py)
		return ellipse(CX, 11.4, 9.2, 8.4)(px, py) and py < 8.2 - (px - CX) * 0.08
	end)
	paint(c, band, "5")
	-- white dots on the scarf
	for _, p in ipairs({ { 11, 5 }, { 15, 4 }, { 19, 5 }, { 13, 7 }, { 21, 7 }, { 9, 7 }, { 17, 6 } }) do
		if band[p[2] * N + p[1] + 1] then
			set(c, p[1], p[2], "2")
		end
	end
	-- the scarf's lower edge line + knot and tails on the right
	for x = 0, N - 1 do
		local y = math.floor(8.2 - (x + 0.5 - CX) * 0.08)
		if head[y * N + x + 1] and band[(y - 1) * N + x + 1] then
			set(c, x, y, "1")
		end
	end
	local knot = mask(any(ellipse(26.2, 7.2, 1.7, 1.6), seg(26.5, 7.5, 29.3, 11.2, 0.9), seg(26.8, 7.3, 30.0, 8.6, 0.9)))
	inked(c, knot, "5")
	add("Bandana", c)
end

do -- skull over two crossed cutlasses
	local c = blackField()
	cutlass(c, 6.5, 26.5, 28.6, 2.6, 1)
	cutlass(c, 25.5, 26.5, 3.4, 2.6, -1)
	skull(c, { dy = -1 })
	add("Swords", c)
end

do -- crossbones only, big
	local c = blackField()
	local a = bone(5.2, 5.2, 26.8, 26.8, 2.0, 2.7, 2.2)
	local b = bone(26.8, 5.2, 5.2, 26.8, 2.0, 2.7, 2.2)
	local both = union(a, b)
	paint(c, minus(grow(both, 1), both), "1")
	paint(c, both, "2")
	add("Crossbones", c)
end

do -- a gold star
	local c = blackField()
	local s = mask(star(CX, 16.8, 14.2, 5.9))
	paint(c, minus(grow(s, 1), s), "1")
	paint(c, s, "3")
	-- a lighter face on the upper-left half of each arm
	local hi = mask(function(px, py)
		return star(CX, 16.8, 14.2, 5.9)(px, py) and (px - CX) * 0.55 + (py - 16.8) < -2.5
	end)
	paint(c, hi, "d")
	add("Star", c)
end

do -- the Marines' own mark: a navy anchor under a gold star (white sails, so no field)
	local c = canvas("0")
	local st = mask(star(CX, 5.3, 5.4, 2.3))
	paint(c, minus(grow(st, 1), st), "4")
	paint(c, st, "3")
	local ring = mask(function(px, py)
		local d = math.sqrt((px - CX) ^ 2 + (py - 13.2) ^ 2)
		return d <= 2.6 and d >= 1.2
	end)
	local shank = mask(seg(CX, 15.4, CX, 28.2, 1.15))
	local stock = mask(any(seg(CX - 6.2, 17.6, CX + 6.2, 17.6, 0.95), ellipse(CX - 6.4, 17.6, 1.3, 1.3), ellipse(CX + 6.4, 17.6, 1.3, 1.3)))
	local arms = mask(function(px, py)
		local dx, dy = px - CX, py - 19.6
		local d = math.sqrt(dx * dx + dy * dy)
		return dy > 1.4 and d >= 8.2 and d <= 10.3
	end)
	local fl = mask(any(
		function(px, py) -- left fluke: a barb pointing up-out
			return py > 21.2 and py < 26 and px > CX - 11.6 and px < CX - 7.3 and (py - 21.2) > -(px - (CX - 9.5)) * 1.1 - 0.4 and (py - 21.2) > (px - (CX - 9.5)) * 1.6 - 0.4
		end,
		function(px, py)
			local qx = 2 * CX - px
			return py > 21.2 and py < 26 and qx > CX - 11.6 and qx < CX - 7.3 and (py - 21.2) > -(qx - (CX - 9.5)) * 1.1 - 0.4 and (py - 21.2) > (qx - (CX - 9.5)) * 1.6 - 0.4
		end
	))
		local crown = mask(ellipse(CX, 28.3, 1.8, 1.2))
	local anchor = union(ring, shank, stock, arms, fl, crown)
	paint(c, anchor, "4")
	add("Marine", c)
	-- island flagpoles: the same mark in white on the Marines' blue cloth, outlined so it reads at a distance
	local f = canvas("0")
	paint(f, minus(grow(st, 1), st), "4")
	paint(f, st, "3")
	paint(f, minus(grow(anchor, 1), anchor), "4")
	paint(f, anchor, "2")
	add("MarineFlag", f)
end

-- ===== island pirate flags (0.1.126): one mark per group, no field (the flag cloth shows through) =====

do -- Mountain Bandits (Daybreak camp + Bandit Hill): a skull masked by a red kerchief over two crossed hatchets (blades at the bottom corners)
	local c = canvas("0")
	local function hatchet(hx, hy, tx, ty, side)
		local dx, dy = tx - hx, ty - hy
		local l = math.sqrt(dx * dx + dy * dy)
		local ux, uy = dx / l, dy / l
		local nx, ny = -uy * side, ux * side
		local handle = mask(seg(hx, hy, tx, ty, 1.05))
		-- 0.1.138 (owner via S2: the round heads read as bear ears): a fan-shaped blade with a flat back on the
		-- handle and a wide curved edge facing out of the flag, the handle's tip poking past it. Short
		-- hatchets out of the bottom corners, handles hidden behind the skull (anything at the top corners beside the
		-- cranium read as ears or horns)
		local px, py = tx - ux * 2.6, ty - uy * 2.6
		local head = mask(function(qx, qy)
			local a = (qx - px) * nx + (qy - py) * ny -- outward from the handle
			local b = (qx - px) * ux + (qy - py) * uy -- along the handle
			return a > 0.2 and a < 4.6 and math.abs(b) <= 1.3 + a * 0.62 and a * a + b * b < 4.9 * 4.9
		end)
		local all = union(handle, head)
		paint(c, minus(grow(all, 1), all), "1")
		paint(c, handle, "b")
		paint(c, head, "c")
		-- the bright cutting edge
		for i = 1, N * N do
			local x, y = (i - 1) % N + 0.5, (i - 1) // N + 0.5
			local a = (x - px) * nx + (y - py) * ny
			local b = (x - px) * ux + (y - py) * uy
			if head[i] and (a > 3.4 or a * a + b * b > 3.9 * 3.9) then
				c[i] = "2"
			end
		end
	end
	hatchet(21.0, 15.0, 3.0, 29.4, 1)
	hatchet(11.0, 15.0, 29.0, 29.4, -1)
	local head = skull(c)
	-- kerchief tied over the nose and mouth: a red triangle down to a point under the chin, white dots
	local kerchief = mask(function(px, py)
		return py > 16.2 and py < 28 and math.abs(px - CX) <= 9.3 - math.max(0, py - 19.5) * 1.05
	end)
	paint(c, minus(grow(kerchief, 1), union(kerchief, minus(head, kerchief))), "1")
	paint(c, kerchief, "5")
	for _, d in ipairs({ { 12, 18 }, { 16, 18 }, { 20, 18 }, { 10, 20 }, { 14, 21 }, { 18, 21 }, { 22, 20 }, { 16, 24 }, { 12, 23 }, { 20, 23 } }) do
		if kerchief[d[2] * N + d[1] + 1] then
			set(c, d[1], d[2], "2")
		end
	end
	for x = 0, N - 1 do -- the top hem
		if kerchief[16 * N + x + 1] then
			set(c, x, 16, "f")
		end
	end
	add("Bandits", c)
end

do -- the Confetti Crew (Marmalade's circus pirates): a clown skull in a tall striped top hat, confetti all round
	local c = canvas("0")
	local head = skull(c, { dy = 3 })
	local crown = mask(rect(CX - 5, 0, CX + 4, 6))
	local brim = mask(rect(CX - 8, 6, CX + 7, 7))
	local hat = union(crown, brim)
	paint(c, minus(grow(hat, 1), hat), "1")
	paint(c, hat, "3")
	for y = 0, 6 do -- red stripes up the crown
		for _, x in ipairs({ CX - 4, CX - 1, CX + 2 }) do
			set(c, x, y, "5")
		end
	end
	for x = CX - 5, CX + 4 do -- band
		set(c, x, 5, "9")
	end
	-- red clown nose over the little nose
	local nose = mask(ellipse(CX, 20.0, 1.9, 1.7))
	paint(c, minus(grow(nose, 1), nose), "1")
	paint(c, nose, "5")
	set(c, CX - 1, 19, "a")
	-- confetti: little 2-pixel bits in party colours
	local bits = { { 2, 3, "a", 1, 0 }, { 5, 9, "8", 0, 1 }, { 3, 15, "7", 1, 0 }, { 6, 21, "3", 0, 1 }, { 2, 26, "a", 1, 1 }, { 7, 29, "6", 1, 0 },
		{ 28, 2, "8", 1, 0 }, { 25, 8, "7", 0, 1 }, { 28, 14, "a", 1, 1 }, { 25, 21, "6", 1, 0 }, { 29, 25, "3", 0, 1 }, { 23, 29, "8", 1, 0 },
		{ 10, 2, "6", 0, 1 }, { 21, 1, "a", 1, 0 }, { 13, 30, "7", 1, 0 }, { 18, 30, "3", 0, 1 } }
	for _, b in ipairs(bits) do
		if not head[b[2] * N + b[1] + 1] and get(c, b[1], b[2]) == "0" then
			set(c, b[1], b[2], b[3])
			if get(c, b[1] + b[4], b[2] + b[5]) == "0" then
				set(c, b[1] + b[4], b[2] + b[5], b[3])
			end
		end
	end
	add("Confetti", c)
end

do -- Shackle Reef (the escaped prisoners of the wrecked prison hulk): the skull over a chain snapped wide open in the
	-- middle (sparks), an open iron cuff at each end. 0.1.138 (owner via S2): the old chain sagged up against the jaw,
	-- hid its break there and read as a moustache; now the skull sits higher and the chain runs straight and low.
	local c = canvas("0")
	local links, bars = {}, {}
	local y = 28.4
	for _, sgn in ipairs({ -1, 1 }) do
		for k = 0, 3 do
			local x = CX + sgn * (13.0 - k * 2.5) - (sgn < 0 and 0 or 0)
			if k % 2 == 1 then -- a link face-on: an oval ring
				table.insert(links, function(px, py)
					local o = ((px - x) / 1.9) ^ 2 + ((py - y) / 1.5) ^ 2
					local i = ((px - x) / 0.85) ^ 2 + ((py - y) / 0.5) ^ 2
					return o <= 1 and i > 1
				end)
			else -- side-on: a short bar
				table.insert(bars, seg(x - 1.5, y, x + 1.5, y, 0.6))
			end
		end
	end
	local chain = union(mask(any(table.unpack(links))), mask(any(table.unpack(bars))))
	local function cuff(cx, cy)
		return mask(function(px, py)
			local d = math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
			return d >= 1.8 and d <= 3.4 and py > cy - 0.8 -- a U open at the top
		end)
	end
	local cuffs = union(cuff(2.4, 26.6), cuff(29.6, 26.6))
	local all = union(chain, cuffs)
	paint(c, minus(grow(all, 1), all), "1")
	paint(c, all, "c")
	skull(c, { dy = -3 })
	-- the cuffs' rims, sparks where the chain snapped
	set(c, 1, 27, "2")
	set(c, 30, 27, "2")
	for _, p in ipairs({ { 15, 27 }, { 16, 29 }, { 14, 30 }, { 17, 30 }, { 13, 28 }, { 18, 27 } }) do
		if get(c, p[1], p[2]) == "0" then
			set(c, p[1], p[2], "3")
		end
	end
	add("Shackles", c)
end

-- ===== NPC pirate gangs at sea (0.1.132): the same skull family, each gang its own mark =====

-- a stroke that tapers to points at both ends (claw marks)
local function taper(x0, y0, x1, y1, w)
	local parts = {}
	local steps = 10
	for i = 0, steps - 1 do
		local t0, t1 = i / steps, (i + 1) / steps
		local r = math.max(0.35, w * math.sin((t0 + t1) * 0.5 * math.pi))
		table.insert(parts, seg(x0 + (x1 - x0) * t0, y0 + (y1 - y0) * t0, x0 + (x1 - x0) * t1, y0 + (y1 - y0) * t1, r))
	end
	return mask(any(table.unpack(parts)))
end

do -- the Night Cat Pirates (Honeyslope): cat-eyed skull with whiskers, three claw gouges raked across the cranium
	local c = canvas("0")
	local head = skull(c, { highlight = false })
	-- three bold gouges raked down-right over the cranium (2 px wide, 1 px of bone between)
	for k = 0, 2 do
		for t = 0, 6 do
			for w = 0, 1 do
				local x, y = 13 + k * 3 + t + w, 3 + t
				if head[y * N + x + 1] and y < 10 then
					set(c, x, y, "1")
				end
			end
		end
	end
	-- whiskers: three a side, fanning out from the cheeks past the cranium
	local wh = mask(any(
		seg(7.6, 17.6, 1.2, 15.6, 0.5), seg(7.6, 19.0, 1.0, 19.4, 0.5), seg(7.8, 20.4, 1.6, 23.0, 0.5),
		seg(24.4, 17.6, 30.8, 15.6, 0.5), seg(24.4, 19.0, 31.0, 19.4, 0.5), seg(24.2, 20.4, 30.4, 23.0, 0.5)))
	wh = minus(wh, head)
	paint(c, minus(grow(wh, 1), union(wh, head)), "1")
	paint(c, wh, "2")
	-- glowing cat eyes: gold irises with a slit pupil
	for _, sx in ipairs({ -1, 1 }) do
		local px = math.floor(CX + sx * 4.4)
		paint(c, mask(ellipse(px + 0.5, 13.0, 1.9, 2.5)), "3")
		for y = 11, 15 do
			set(c, px, y, "1")
		end
		set(c, px + (sx < 0 and -1 or 1), 11, "d") -- glint
	end
	add("NightCats", c)
end

do -- the Armada (Barracuda): a skull in a riveted iron helmet over two crossed bronze cannons
	local c = canvas("0")
	local function cannon(bx, by, mx, my)
		local dx, dy = mx - bx, my - by
		local l = math.sqrt(dx * dx + dy * dy)
		local ux, uy = dx / l, dy / l
		local nx, ny = -uy, ux
		local barrel = mask(any(seg(bx, by, mx, my, 2.0), ellipse(bx - ux * 1.2, by - uy * 1.2, 2.2, 2.2)))
		local ring = mask(seg(mx - ux * 0.8 - nx * 2.6, my - uy * 0.8 - ny * 2.6, mx - ux * 0.8 + nx * 2.6, my - uy * 0.8 + ny * 2.6, 0.9))
		local knob = mask(ellipse(bx - ux * 3.4, by - uy * 3.4, 1.1, 1.1))
		local all = union(barrel, ring, knob)
		paint(c, minus(grow(all, 1), all), "1")
		paint(c, barrel, "c")
		paint(c, ring, "3")
		paint(c, knob, "3")
		-- a shine along the barrel + the dark bore at the muzzle
		for t = 0.05, 0.95, 0.08 do
			local x, y = bx + dx * t - nx * 1.0, by + dy * t - ny * 1.0
			if get(c, math.floor(x), math.floor(y)) == "c" then
				set(c, math.floor(x), math.floor(y), "2")
			end
		end
		paint(c, mask(ellipse(mx + ux * 0.2, my + uy * 0.2, 1.15, 1.15)), "1")
	end
	cannon(8.0, 26.0, 27.0, 4.5)
	cannon(24.0, 26.0, 5.0, 4.5)
	local head = skull(c, { dy = 2 })
	-- the helmet: an iron dome over the cranium top, a wide brim and a comb ridge, rivets along the band
	local dome = mask(function(px, py)
		return ellipse(CX, 11.4, 9.6, 8.6)(px, py) and py < 9.2
	end)
	local brim = mask(rect(CX - 12, 8, CX + 11, 9))
	local comb = mask(rect(CX - 1, 0, CX, 3))
	local helm = union(dome, brim, comb)
	paint(c, minus(grow(helm, 1), helm), "1")
	paint(c, helm, "c")
	for x = CX - 9, CX + 8 do -- band
		set(c, x, 7, "1")
	end
	for _, x in ipairs({ CX - 8, CX - 4, CX + 3, CX + 7 }) do
		set(c, x, 6, "2")
	end
	set(c, CX - 5, 3, "2") -- shine
	set(c, CX - 6, 4, "2")
	add("Armada", c)
end

do -- the Sawtooth Raiders (Mikan Isles). 0.1.138 owner ref "this feel": no skull, white crossbones corner to corner
	-- under one bold orange tribal mark. Ours is a curling wave whose crest is a row of saw teeth (original: no shark, no animal head; the Mikan IP note).
	local c = canvas("0")
	crossbones(c)
	local cx, cy = 16.4, 16.6
	local a0, T = math.rad(125), math.rad(300) -- from the lower-left tail, over the top, down and curling in
	local R0, R1 = 11.6, 5.6
	local function spiral(px, py)
		local r = math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
		local a = math.atan2(py - cy, px - cx)
		for n = 0, 1 do
			local t = (a - a0) % (2 * math.pi) + n * 2 * math.pi
			if t <= T then
				local f = t / T
				local rad = R0 + (R1 - R0) * f
				local w = 0.3 + 1.9 * math.sin(math.pi * math.min(1, f * 1.1)) ^ 0.8
				if math.abs(r - rad) <= w then
					return true
				end
			end
		end
		return false
	end
	local wave = mask(spiral)
	-- saw teeth standing out of the crest (outer edge, over the top)
	local teeth = {}
	for deg = 215, 305, 30 do
		local a = math.rad(deg)
		local f = ((a - a0) % (2 * math.pi)) / T
		local rad = R0 + (R1 - R0) * f
		local w = 0.3 + 1.9 * math.sin(math.pi * math.min(1, f * 1.1)) ^ 0.8
		-- a triangular tooth leaning back along the wave (toward lower angles)
		local function pt(aa, rr)
			return cx + math.cos(aa) * rr, cy + math.sin(aa) * rr
		end
		local ax, ay = pt(a - 0.26, rad + w - 0.6)
		local bx, by = pt(a + 0.14, rad + w - 0.6)
		local tx, ty = pt(a - 0.30, rad + w + 4.2)
		table.insert(teeth, function(px, py)
			local function side(x1, y1, x2, y2)
				return (x2 - x1) * (py - y1) - (y2 - y1) * (px - x1)
			end
			local d1, d2, d3 = side(ax, ay, bx, by), side(bx, by, tx, ty), side(tx, ty, ax, ay)
			return not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0))
		end)
	end
	-- spray flicks: two tapered strokes off the wave
	local function flick(x0, y0, x1, y1, w)
		local parts = {}
		for i = 0, 7 do
			local t0, t1 = i / 8, (i + 1) / 8
			table.insert(parts, seg(x0 + (x1 - x0) * t0, y0 + (y1 - y0) * t0, x0 + (x1 - x0) * t1, y0 + (y1 - y0) * t1, math.max(0.4, w * (1 - t1))))
		end
		return any(table.unpack(parts))
	end
	local mark = union(wave, mask(any(table.unpack(teeth))))
	paint(c, minus(grow(mark, 1), mark), "1")
	paint(c, mark, "6")
	add("Sawtooth", c)
end

-- ===== write SailArt.lua =====
local function rowsOf(c)
	local rows = {}
	for y = 0, N - 1 do
		local r = {}
		for x = 0, N - 1 do
			r[x + 1] = c[y * N + x + 1]
		end
		rows[y + 1] = table.concat(r)
	end
	return rows
end

local src = fs.readFile(SRC)
if not renderOnly then
	local out = { "-- BEGIN GENERATED (tools/sailart.luau)" }
	for _, id in ipairs(order) do
		table.insert(out, "Gen." .. id .. " = art({")
		for _, r in ipairs(rowsOf(designs[id])) do
			table.insert(out, '\t"' .. r .. '",')
		end
		table.insert(out, "})")
	end
	table.insert(out, "-- END GENERATED")
	local a, b = src:find("%-%- BEGIN GENERATED.-%-%- END GENERATED")
	assert(a, "SailArt.lua has no GENERATED markers")
	src = src:sub(1, a - 1) .. table.concat(out, "\n") .. src:sub(b + 1)
	fs.writeFile(SRC, src)
	print("wrote " .. #order .. " designs into " .. SRC)
end

-- ===== render (reads the module back, so the PNG shows exactly what ships) =====
local env = setmetatable({ Color3 = roblox.Color3 }, { __index = getfenv() })
local A = luau.load(src, { debugName = "SailArt", environment = env })()

-- PNG writer (RGB, zlib via serde)
local crcTable = {}
for i = 0, 255 do
	local cc = i
	for _ = 1, 8 do
		cc = bit32.band(cc, 1) == 1 and bit32.bxor(0xEDB88320, bit32.rshift(cc, 1)) or bit32.rshift(cc, 1)
	end
	crcTable[i] = cc
end
local function crc32(s)
	local cc = 0xFFFFFFFF
	for i = 1, #s do
		cc = bit32.bxor(crcTable[bit32.band(bit32.bxor(cc, s:byte(i)), 0xFF)], bit32.rshift(cc, 8))
	end
	return bit32.bxor(cc, 0xFFFFFFFF)
end
local function chunk(kind, data)
	return string.pack(">I4", #data) .. kind .. data .. string.pack(">I4", crc32(kind .. data))
end
local function writePng(path, w, h, px) -- px(x, y) -> r, g, b (0..255)
	local rows = table.create(h)
	for y = 0, h - 1 do
		local r = table.create(w * 3 + 1)
		r[1] = "\0"
		for x = 0, w - 1 do
			local cr, cg, cb = px(x, y)
			r[x + 2] = string.char(cr, cg, cb)
		end
		rows[y + 1] = table.concat(r)
	end
	local idat = serde.compress("zlib", table.concat(rows))
	fs.writeFile(path, "\137PNG\r\n\26\n" .. chunk("IHDR", string.pack(">I4I4BBBBB", w, h, 8, 2, 0, 0, 0)) .. chunk("IDAT", idat) .. chunk("IEND", ""))
end

local SAIL = { 246, 241, 226 }
local function colorAt(art, x, y)
	local col = A.At(art, x, y)
	if col then
		return math.floor(col.R * 255 + 0.5), math.floor(col.G * 255 + 0.5), math.floor(col.B * 255 + 0.5)
	end
	return nil
end

-- sheet: every design big (12 px per pixel, see-through = sail cream), and the same at 3 px and 1.5 px (afar)
local list = {}
for _, id in ipairs({ "Pirate", "Marine" }) do
	table.insert(list, { id, A[id] })
end
for _, id in ipairs({ "Bandits", "Confetti", "Shackles", "NightCats", "Armada", "Sawtooth", "MarineFlag" }) do
	table.insert(list, { id, A.Island[id].art, A.Island[id].cloth })
end
for _, t in ipairs(A.Templates) do
	if t.id ~= "Pirate" then
		table.insert(list, { t.id, t.art })
	end
end
local BIG, MID, SMALL, PAD = 12, 3, 1.5, 16
local cellW = N * BIG + PAD
local W = #list * cellW + PAD
local H = PAD + N * BIG + PAD + N * MID + PAD + math.ceil(N * SMALL) + PAD
writePng(outDir .. "/sailart_sheet.png", W, H, function(x, y)
	local i = (x - PAD) // cellW
	local lx = (x - PAD) - i * cellW
	local item = list[i + 1]
	if item and lx >= 0 and lx < N * BIG then
		local rows = {
			{ PAD, BIG },
			{ PAD + N * BIG + PAD, MID },
			{ PAD + N * BIG + PAD + N * MID + PAD, SMALL },
		}
		for _, r in ipairs(rows) do
			local y0, s = r[1], r[2]
			if y >= y0 and y < y0 + N * s and lx < N * s then
				local gx, gy = math.floor(lx / s), math.floor((y - y0) / s)
				local cr, cg, cb = colorAt(item[2], gx, gy)
				if cr then
					return cr, cg, cb
				end
				if item[3] then
					return math.floor(item[3].R * 255 + 0.5), math.floor(item[3].G * 255 + 0.5), math.floor(item[3].B * 255 + 0.5)
				end
				return SAIL[1], SAIL[2], SAIL[3]
			end
		end
	end
	return 70, 110, 150 -- sea
end)
print("rendered " .. outDir .. "/sailart_sheet.png  (" .. table.concat((function()
	local t = {}
	for _, it in ipairs(list) do
		table.insert(t, it[1])
	end
	return t
end)(), ", ") .. ")")
