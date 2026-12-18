-- ItemModels (0.1.373-remake, owner: "เรื่องของใน Inventory ไม่อยากได้เป็น Icon แล้ว อยากได้เป็นโมเดลเลย ... ให้ของค่อยๆหมุน"):
-- every item is a small 3D model in its Bag cell and in the inspector, slowly turning. This module builds that model
-- from data, no upload: voxels painted on a grid (Canvas: box / ellipsoid / cylinder / tube / torus) and merged into as
-- few blocks as possible (greedy mesh, like FineVox.Mesh). Pure Instance code, so Lune builds the same models for
-- tools/item_models.luau (the contact sheet).
-- Reuses what already exists: swords / axes / jitte = BladeModel (def.blade), worn pieces = Config/Accessories blocks
-- (the same blocks the character wears) on a faint ghost limb. Fruits use the Assets.Fruits meshes on the client
-- (UI.ItemModel); FRUIT here is only their fallback.
-- Frame: the front faces -Z (the inspector camera sits at -Z), +Y up. Model attribute "Spin" = "sway" for flat things
-- (cards, posters, maps) that should rock instead of turning edge-on.
local Config = script.Parent.Parent.Config

local IM = {}
IM.VOX = 0.2 -- studs per voxel

local C = Color3.fromRGB
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local function lit(c, k)
	if k >= 0 then
		return c:Lerp(WHITE, k)
	end
	return c:Lerp(BLACK, -k)
end
local function hash(x, y, z, s)
	local h = math.sin(x * 12.9898 + y * 78.233 + z * 37.719 + (s or 0) * 3.17) * 43758.5453
	return h - math.floor(h)
end
local function hexOf(c)
	return string.format("%02x%02x%02x", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

-- ===== palette =====
local P = {
	wood = C(160, 108, 62), woodD = C(116, 74, 42), woodL = C(196, 146, 92),
	iron = C(146, 154, 168), ironD = C(92, 98, 112), steel = C(196, 206, 218),
	gold = C(246, 196, 64), goldD = C(196, 140, 40), brass = C(216, 172, 86),
	bone = C(242, 234, 214), meat = C(178, 78, 54), meatL = C(214, 112, 72), roast = C(140, 70, 38),
	leather = C(134, 84, 50), leatherD = C(96, 58, 34), paper = C(238, 224, 188), paperD = C(206, 186, 142),
	red = C(212, 54, 54), white = C(244, 242, 236), black = C(42, 42, 50), rope = C(204, 172, 112),
	skin = C(232, 178, 132), glass = C(196, 232, 244), orange = C(246, 140, 40), green = C(84, 170, 76),
	teal = C(52, 176, 176), blue = C(64, 120, 210), navy = C(40, 60, 130), purple = C(140, 84, 196),
}
IM.Palette = P

-- ===== canvas =====
local Canvas = {}
Canvas.__index = Canvas
local OFF, SPAN = 128, 256
local function key(x, y, z)
	return (x + OFF) + (y + OFF) * SPAN + (z + OFF) * SPAN * SPAN
end
function IM.Canvas()
	return setmetatable({ cells = {}, looks = {}, x0 = 1e9, y0 = 1e9, z0 = 1e9, x1 = -1e9, y1 = -1e9, z1 = -1e9, ox = 0, oy = 0, oz = 0 }, Canvas)
end
local function colAt(c, x, y, z)
	if type(c) == "function" then
		return c(x, y, z)
	end
	return c
end
function Canvas:set(x, y, z, c, mat)
	x, y, z = math.floor(x + self.ox + 0.5), math.floor(y + self.oy + 0.5), math.floor(z + self.oz + 0.5)
	local k = key(x, y, z)
	if c == nil then
		return -- (a colour function said "nothing here")
	elseif c == false then
		self.cells[k] = nil -- erase
		return
	end
	local lk = hexOf(c) .. (mat or "")
	if not self.looks[lk] then
		self.looks[lk] = { c, mat }
	end
	self.cells[k] = lk
	self.x0, self.y0, self.z0 = math.min(self.x0, x), math.min(self.y0, y), math.min(self.z0, z)
	self.x1, self.y1, self.z1 = math.max(self.x1, x), math.max(self.y1, y), math.max(self.z1, z)
end
function Canvas:get(x, y, z)
	local lk = self.cells[key(math.floor(x + self.ox + 0.5), math.floor(y + self.oy + 0.5), math.floor(z + self.oz + 0.5))]
	return lk and self.looks[lk][1] or nil
end
function Canvas:at(dx, dy, dz)
	self.ox, self.oy, self.oz = dx or 0, dy or 0, dz or 0
	return self
end
-- inclusive voxel box
function Canvas:box(x0, y0, z0, x1, y1, z1, c, mat)
	for x = math.min(x0, x1), math.max(x0, x1) do
		for y = math.min(y0, y1), math.max(y0, y1) do
			for z = math.min(z0, z1), math.max(z0, z1) do
				self:set(x, y, z, colAt(c, x, y, z), mat)
			end
		end
	end
end
-- generic filled region: inside(x, y, z) -> bool over a bounding box
function Canvas:fill(x0, y0, z0, x1, y1, z1, inside, c, mat)
	for x = math.floor(x0), math.ceil(x1) do
		for y = math.floor(y0), math.ceil(y1) do
			for z = math.floor(z0), math.ceil(z1) do
				if inside(x, y, z) then
					self:set(x, y, z, colAt(c, x, y, z), mat)
				end
			end
		end
	end
end
function Canvas:ell(cx, cy, cz, rx, ry, rz, c, mat)
	self:fill(cx - rx, cy - ry, cz - rz, cx + rx, cy + ry, cz + rz, function(x, y, z)
		local a, b, d = (x - cx) / rx, (y - cy) / ry, (z - cz) / rz
		return a * a + b * b + d * d <= 1.02
	end, c, mat)
end
function Canvas:ball(cx, cy, cz, r, c, mat)
	self:ell(cx, cy, cz, r, r, r, c, mat)
end
-- cylinder along axis ("x" | "y" | "z") through (cx, cy, cz) from a0 to a1 on that axis; r may be a function(t) of the
-- axis coordinate (barrels, bottles)
function Canvas:cyl(axis, cx, cy, cz, r, a0, a1, c, mat)
	local R = type(r) == "number" and r or 0
	if type(r) == "function" then
		for t = a0, a1 do
			R = math.max(R, r(t))
		end
	end
	local function rad(t)
		return type(r) == "function" and r(t) or r
	end
	if axis == "y" then
		self:fill(cx - R, a0, cz - R, cx + R, a1, cz + R, function(x, y, z)
			local q = rad(y) + 0.35
			return (x - cx) ^ 2 + (z - cz) ^ 2 <= q * q
		end, c, mat)
	elseif axis == "x" then
		self:fill(a0, cy - R, cz - R, a1, cy + R, cz + R, function(x, y, z)
			local q = rad(x) + 0.35
			return (y - cy) ^ 2 + (z - cz) ^ 2 <= q * q
		end, c, mat)
	else
		self:fill(cx - R, cy - R, a0, cx + R, cy + R, a1, function(x, y, z)
			local q = rad(z) + 0.35
			return (x - cx) ^ 2 + (y - cy) ^ 2 <= q * q
		end, c, mat)
	end
end
-- capsule from a to b, radius r
function Canvas:tube(ax, ay, az, bx, by, bz, r, c, mat)
	local dx, dy, dz = bx - ax, by - ay, bz - az
	local L2 = dx * dx + dy * dy + dz * dz
	self:fill(math.min(ax, bx) - r, math.min(ay, by) - r, math.min(az, bz) - r, math.max(ax, bx) + r, math.max(ay, by) + r, math.max(az, bz) + r, function(x, y, z)
		local t = L2 > 0 and math.clamp(((x - ax) * dx + (y - ay) * dy + (z - az) * dz) / L2, 0, 1) or 0
		local px, py, pz = ax + dx * t - x, ay + dy * t - y, az + dz * t - z
		return px * px + py * py + pz * pz <= (r + 0.3) ^ 2
	end, c, mat)
end
-- a path of tubes through points { {x,y,z}, ... }
function Canvas:path(pts, r, c, mat)
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		self:tube(a[1], a[2], a[3], b[1], b[2], b[3], r, c, mat)
	end
end
-- ring around axis (the hole along the axis), big radius R, tube radius r
function Canvas:torus(axis, cx, cy, cz, R, r, c, mat)
	local e = R + r
	self:fill(cx - e, cy - e, cz - e, cx + e, cy + e, cz + e, function(x, y, z)
		local u, v, w
		if axis == "x" then
			u, v, w = y - cy, z - cz, x - cx
		elseif axis == "y" then
			u, v, w = x - cx, z - cz, y - cy
		else
			u, v, w = x - cx, y - cy, z - cz
		end
		local q = math.sqrt(u * u + v * v) - R
		return q * q + w * w <= (r + 0.3) ^ 2
	end, c, mat)
end
-- recolor what is there: fn(x, y, z, color) -> color | false (erase) | nil (keep). Colours given to the painters
-- may be functions of (x, y, z) too: nil = leave that voxel alone, false = erase it.
function Canvas:paint(fn)
	local ox, oy, oz = self.ox, self.oy, self.oz
	self.ox, self.oy, self.oz = 0, 0, 0
	local todo = {}
	for k, lk in pairs(self.cells) do
		local x = k % SPAN - OFF
		local y = math.floor(k / SPAN) % SPAN - OFF
		local z = math.floor(k / (SPAN * SPAN)) - OFF
		local look = self.looks[lk]
		local nc = fn(x, y, z, look[1], look[2])
		if nc == false then
			table.insert(todo, { x, y, z, false })
		elseif nc then
			table.insert(todo, { x, y, z, nc, look[2] })
		end
	end
	for _, t in ipairs(todo) do
		self:set(t[1], t[2], t[3], t[4], t[5])
	end
	self.ox, self.oy, self.oz = ox, oy, oz
end
function Canvas:erase(x0, y0, z0, x1, y1, z1)
	self:box(x0, y0, z0, x1, y1, z1, false)
end
-- shading helpers: three bands from dark (bottom) to light (top) so blocks still merge
function IM.Grad(c, y0, y1, amt)
	amt = amt or 0.22
	return function(_, y)
		local t = math.clamp((y - y0) / math.max(1, y1 - y0), 0, 1)
		local band = t < 0.34 and -1 or (t < 0.7 and 0 or 1)
		return lit(c, band * amt * 0.6)
	end
end
-- greedy mesh -> Model of anchored blocks (pose = CFrame applied to every block, about the origin)
function Canvas:model(name, pose)
	local m = Instance.new("Model")
	m.Name = name or "Item"
	local cells, used, V = self.cells, {}, IM.VOX
	pose = pose or CFrame.new()
	for Z = self.z0, self.z1 do
		for Y = self.y0, self.y1 do
			for X = self.x0, self.x1 do
				local k = key(X, Y, Z)
				local v = cells[k]
				if v and not used[k] then
					local xe = X
					while xe < self.x1 and cells[key(xe + 1, Y, Z)] == v and not used[key(xe + 1, Y, Z)] do
						xe += 1
					end
					local ye = Y
					while ye < self.y1 do
						local ok = true
						for x = X, xe do
							local kk = key(x, ye + 1, Z)
							if cells[kk] ~= v or used[kk] then
								ok = false
								break
							end
						end
						if not ok then
							break
						end
						ye += 1
					end
					local ze = Z
					while ze < self.z1 do
						local ok = true
						for y = Y, ye do
							for x = X, xe do
								local kk = key(x, y, ze + 1)
								if cells[kk] ~= v or used[kk] then
									ok = false
									break
								end
							end
							if not ok then
								break
							end
						end
						if not ok then
							break
						end
						ze += 1
					end
					for z = Z, ze do
						for y = Y, ye do
							for x = X, xe do
								used[key(x, y, z)] = true
							end
						end
					end
					local look = self.looks[v]
					local p = Instance.new("Part")
					p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
					p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
					p.Size = Vector3.new(xe - X + 1, ye - Y + 1, ze - Z + 1) * V
					p.CFrame = pose * CFrame.new((X + xe) / 2 * V, (Y + ye) / 2 * V, (Z + ze) / 2 * V)
					p.Color = look[1]
					p.Material = look[2] and Enum.Material[look[2]] or Enum.Material.SmoothPlastic
					p.Parent = m
				end
			end
		end
	end
	return m
end

-- ===== recipes: R.<name>(V, o) paints the item on canvas V; may return a pose CFrame and a spin mode =====
local R = {}
local rad = math.rad
local TILT = CFrame.Angles(0, 0, rad(-32)) -- long things lean like a weapon rack

-- small gold sparkle (cooked 2-3 star dishes)
local function stars(V, n, top)
	for i = 1, n do
		local x = (i - (n + 1) / 2) * 5
		V:box(x - 1, top + 2, -1, x + 1, top + 2, -1, P.gold, "Neon")
		V:box(x, top + 1, -1, x, top + 3, -1, P.gold, "Neon")
	end
end

-- food
function R.meat(V, o)
	local meat = o.raw and C(214, 92, 92) or (o.roast and P.roast or P.meat)
	V:tube(-8, 0, 0, 8, 0, 0, 1, P.bone)
	for _, sx in ipairs({ -8, 8 }) do
		V:ball(sx + (sx > 0 and 0.5 or -0.5), 1.2, 0, 1.5, P.bone)
		V:ball(sx + (sx > 0 and 0.5 or -0.5), -1.2, 0, 1.5, P.bone)
	end
	local s = o.big and 1.25 or 1
	V:ell(-1, 0, 0, 5.5 * s, 4 * s, 3.6 * s, IM.Grad(meat, -4 * s, 4 * s, 0.3))
	if o.raw then
		V:paint(function(x, y, z, c)
			if c ~= P.bone and (x + y) % 5 == 0 then
				return C(246, 226, 222) -- fat marbling
			end
		end)
	else
		V:box(-3, 3, -2, -1, 3, -2, lit(meat, 0.35)) -- glossy highlight
		if o.roast then
			V:paint(function(x, y, z, c)
				if c ~= P.bone and z <= -2 and (x - y) % 4 == 0 then
					return lit(meat, -0.4) -- grill / char lines
				end
			end)
		end
	end
end
function R.fish(V, o)
	local body = o.cooked and C(214, 150, 70) or C(92, 150, 204)
	local belly = o.cooked and C(240, 196, 120) or C(226, 236, 240)
	V:ell(0, 0, 0, 7, 3.4, 2, function(x, y)
		return y < -1 and belly or lit(body, y > 1 and 0.12 or 0)
	end)
	V:fill(6, -4, -1, 10, 4, 1, function(x, y)
		return math.abs(y) <= (x - 5) * 0.9 and math.abs(y) >= (x - 7) * 0.5
	end, lit(body, -0.15)) -- tail fan
	V:fill(-2, 3, 0, 3, 6, 0, function(x, y)
		return y - 3 <= (x + 2) * 0.6
	end, lit(body, -0.2)) -- dorsal fin
	V:box(-5, 1, -2, -5, 1, -2, P.black)
	V:box(-5, 1, 2, -5, 1, 2, P.black)
	if o.cooked then
		V:paint(function(x, y, z, c)
			if math.abs(z) >= 1 and (x + y) % 4 == 0 and x < 6 then
				return C(90, 50, 26)
			end
		end)
		V:tube(-12, -1, 0, 12, 1, 0, 0.5, P.woodL) -- the skewer through it
	end
end
function R.feast(V, o)
	V:cyl("y", 0, 0, 0, 9, -4, -3, IM.Grad(o.plate or P.steel, -4, -3))
	V:cyl("y", 0, 0, 0, 7.5, -3, -3, lit(o.plate or P.steel, 0.15))
	if o.leviathan then
		V:at(0, 1, 0)
		V:ell(0, 0, 0, 7, 3.5, 3.5, IM.Grad(C(46, 140, 150), -3, 3))
		V:paint(function(x, y, z, c)
			if y >= 2 and (x + z) % 3 == 0 and y < 5 then
				return C(110, 220, 210) -- scale sheen
			end
		end)
		V:fill(6, -3, -1, 10, 3, 1, function(x, y) return math.abs(y) <= (x - 5) end, C(36, 110, 120))
		V:at(-4, -1, -4)
		V:ball(0, 0, 0, 1.6, C(250, 220, 70))
		V:at()
	else
		V:at(0, 1, 1)
		R.meat(V, { roast = true })
		V:at(-5, -1, -5)
		V:ball(0, 0, 0, 2, P.orange)
		V:at(5, -1, -5)
		V:ball(0, 0, 0, 2, C(226, 60, 60))
		V:at()
	end
	V:box(-7, -2, 4, -5, -1, 6, P.green)
	V:box(5, -2, 4, 7, -1, 5, P.green)
end
function R.skewer(V, o)
	V:tube(0, -10, 0, 0, 11, 0, 0.5, P.woodL)
	local cols = { C(220, 50, 40), P.roast, C(80, 170, 60), P.meat, C(240, 200, 60) }
	for i, y in ipairs({ -6, -2, 2, 6 }) do
		local c = cols[(i - 1) % #cols + 1]
		V:box(-2, y - 1, -2, 2, y + 1, 2, IM.Grad(c, y - 1, y + 1))
	end
end
function R.stew(V, o)
	V:fill(-7, -5, -7, 7, 0, 7, function(x, y, z)
		local r = 7 * math.sqrt(math.max(0, 1 - ((y - 0) / 5.6) ^ 2))
		return x * x + z * z <= (r + 0.4) ^ 2
	end, IM.Grad(P.woodD, -5, 0))
	V:cyl("y", 0, 0, 0, 5.6, 0, 0, C(220, 120, 52))
	for _, p in ipairs({ { -2, -2 }, { 2, 1 }, { -1, 3 }, { 3, -3 } }) do
		V:box(p[1], 1, p[2], p[1] + 1, 1, p[2], P.white)
	end
	V:box(1, 1, -1, 1, 1, -1, P.green)
	V:box(-3, 1, 1, -3, 1, 1, P.green)
	V:tube(2, 1, 2, 9, 7, 6, 0.6, P.woodL) -- spoon
end
-- see-through glass is faked: the liquid colours the glass wall up to its level, glass tint above it
local function glassFill(fill, level)
	local g = IM.Grad(fill, -8, level, 0.3)
	return function(x, y, z)
		if y <= level then
			return (x + y) % 7 == 0 and lit(fill, 0.35) or g(x, y, z)
		end
		return P.glass
	end
end
function R.glass(V, o)
	V:cyl("y", 0, 0, 0, 3.6, -6, 4, glassFill(o.juice or P.orange, 1))
	V:cyl("y", 0, 0, 0, 2.6, 2, 4, false)
	V:cyl("y", 0, 0, 0, 2.6, 1, 1, lit(o.juice or P.orange, 0.15))
	V:box(-3, -4, -4, -3, 0, -4, lit(o.juice or P.orange, 0.5)) -- shine
	V:tube(1, 0, 0, 4, 9, -1, 0.5, function(x, y) return y % 3 == 0 and P.white or P.red end) -- straw
	V:cyl("z", 3.5, 4, 0, 2.2, -1, 0, P.orange)
	V:cyl("z", 3.5, 4, 0, 1.2, -1, -1, C(255, 210, 120))
end
function R.tankard(V, o)
	V:cyl("y", 0, 0, 0, 4.2, -6, 3, function(x, y, z)
		return (y == -4 or y == 2) and P.iron or ((math.floor(math.atan2(z, x) * 3) % 2 == 0) and P.wood or P.woodD)
	end)
	V:cyl("y", 0, 0, 0, 3.2, 3, 3, C(176, 112, 40))
	V:ell(0, 5, 0, 4.4, 2, 4.4, P.white) -- foam
	V:ball(-3, 6, -2, 1.5, P.white)
	V:path({ { 4, 1, 0 }, { 7, 1, 0 }, { 7, -4, 0 }, { 4, -4, 0 } }, 0.8, P.woodD) -- handle
end
function R.keg(V, o)
	V:cyl("x", 0, 0, 0, function(x) return 5 - (x * x) / 30 end, -6, 6, function(x, y, z)
		if math.abs(x) == 4 then
			return o.band or P.brass
		end
		return (math.floor(math.atan2(z, y) * 3) % 2 == 0) and P.wood or P.woodD
	end)
	V:cyl("x", 0, 0, 0, 3, 7, 7, P.woodL)
	V:tube(0, -2, -5, 0, -2, -7, 0.6, P.brass) -- tap
	V:box(0, -4, -7, 0, -3, -7, P.brass)
	V:box(-1, -6, -5, 1, -5, 5, P.woodD) -- cradle
end
function R.fruitball(V, o)
	V:ball(0, 0, 0, 5, IM.Grad(o.color or P.orange, -5, 5, 0.3))
	V:box(-1, 3, -4, 0, 4, -4, lit(o.color or P.orange, 0.4))
	V:tube(0, 5, 0, 0, 6, 0, 0.5, P.woodD)
	V:ell(2, 6, 0, 2.5, 0.8, 1.2, P.green)
end
function R.jar(V, o)
	local f = o.fill or C(210, 60, 40)
	V:cyl("y", 0, 0, 0, 4, -6, 2, function(x, y, z)
		if y > 0 then
			return P.glass
		end
		return hash(math.floor(x / 2), y, math.floor(z / 2)) > 0.5 and f or lit(f, -0.25) -- flakes
	end)
	V:cyl("y", 0, 0, 0, 2.6, 3, 4, P.woodL)
	V:box(-2, -4, -4, 2, -2, -4, P.paper) -- label
	V:box(-1, -3, -5, 1, -3, -5, P.red)
end
function R.flask(V, o)
	V:ball(0, -2, 0, 4.4, glassFill(o.fill or P.green, -1))
	V:cyl("y", 0, 0, 0, 1.5, 2, 5, P.glass)
	V:cyl("y", 0, 0, 0, 1.6, 6, 7, P.woodL)
	V:box(-2, -1, -4, -1, 0, -4, P.white) -- glint
	if o.cross then
		V:box(-1, -4, -5, 1, -4, -5, P.white)
		V:box(0, -5, -5, 0, -3, -5, P.white)
	end
end
function R.bandage(V, o)
	V:cyl("x", 0, 0, 0, 4.5, -4, 4, function(x, y, z)
		if math.abs(x) == 4 then
			return (y * y + z * z) % 5 == 0 and C(214, 206, 190) or C(236, 232, 222) -- the wound layers on the ends
		end
		return P.white
	end)
	V:cyl("x", 0, 0, 0, 1.2, -4, 4, C(150, 140, 120))
	V:box(-3, -10, -5, 3, -2, -5, P.white) -- the loose end hangs down the front
	V:box(-1, -7, -6, 1, -5, -6, P.red)
	V:box(0, -8, -6, 0, -4, -6, P.red)
end

-- tools / ship gear
function R.toolbox(V, o)
	V:box(-7, -4, -4, 7, 2, 4, IM.Grad(P.red, -4, 2))
	V:box(-7, 2, -4, 7, 3, 4, lit(P.red, -0.25))
	V:box(-1, -1, -5, 1, 0, -5, P.iron) -- latch
	V:path({ { -3, 3, 0 }, { -3, 6, 0 }, { 3, 6, 0 }, { 3, 3, 0 } }, 0.7, P.ironD)
	V:tube(4, 3, 2, 8, 9, 2, 0.8, P.steel) -- wrench sticking out
	V:torus("z", 8.5, 10, 2, 1.6, 0.6, P.steel)
	V:box(6, 4, -1, 9, 7, 1, P.woodL) -- a plank end
end
function R.planks(V, o)
	for i, z in ipairs({ -3, 0, 3 }) do
		local y = (i - 2) * 2
		local c = i % 2 == 0 and P.wood or P.woodL
		V:box(-8, y, z - 1, 8, y + 1, z + 1, c)
		V:box(-6, y + 1, z, -6, y + 1, z, P.ironD)
		V:box(6, y + 1, z, 6, y + 1, z, P.ironD)
	end
	V:box(-3, 3, -4, -2, 4, 4, P.woodD) -- cross batten
end
function R.hammerTool(V, o)
	V:tube(0, -10, 0, 0, 4, 0, 0.8, function(x, y) return y < -6 and P.leather or P.wood end)
	V:box(-5, 4, -1, 2, 7, 1, IM.Grad(P.ironD, 4, 7))
	V:tube(2, 6, 0, 6, 8, 0, 0.8, P.ironD) -- claw
	V:tube(2, 5, 0, 6, 3, 0, 0.8, P.ironD)
	V:box(-6, 4, -1, -6, 7, 1, P.steel) -- striking face
	return TILT
end
function R.charm(V, o)
	local g = o.metal or P.gold
	V:cyl("z", 0, 0, 0, 4.4, -1, 1, IM.Grad(g, -4, 4))
	V:cyl("z", 0, 0, 0, 3, -2, 0, o.gem or P.red, o.glow and "Neon" or nil)
	V:box(-1, 1, -2, -1, 1, -2, WHITE)
	V:torus("z", 0, 6.5, 0, 1.8, 0.6, g)
	V:path({ { 0, 8, 0 }, { -4, 13, 0 } }, 0.4, P.leatherD)
	V:path({ { 0, 8, 0 }, { 4, 13, 0 } }, 0.4, P.leatherD)
end
function R.book(V, o)
	V:box(-5, -7, -2, 5, 7, 2, o.cover or P.leather)
	V:box(-4, -6, -1, 5, 6, 1, P.paper) -- pages show on 3 sides
	V:box(-5, -7, -2, -5, 7, 2, lit(o.cover or P.leather, -0.3)) -- spine
	V:box(-1, -3, -3, 1, 3, -3, P.gold) -- anchor emblem
	V:box(-3, -3, -3, 3, -2, -3, P.gold)
	V:box(-2, 2, -3, 2, 2, -3, P.gold)
	V:box(-3, -2, -3, -3, -1, -3, P.gold)
	V:box(3, -2, -3, 3, -1, -3, P.gold)
	V:box(5, -1, -3, 6, 1, 3, P.leatherD) -- strap
end
function R.baitTin(V, o)
	V:cyl("y", 0, 0, 0, 4.5, -5, 0, function(x, y) return y == -1 and P.red or P.steel end)
	V:cyl("y", 0, 0, 0, 3.6, 0, 0, C(96, 60, 36))
	for i, a in ipairs({ { -2, -1, 3 }, { 1, 2, -2 }, { 2, -2, 2 } }) do
		V:path({ { a[1], 0, a[2] }, { a[1], a[3] + 3, a[2] }, { a[1] + 2, a[3] + 5, a[2] } }, 0.7, C(232, 126, 140))
	end
	V:cyl("z", 5, 3, 5, 4.5, 0, 0, P.steel) -- open lid
end
function R.bomb(V, o)
	V:ball(0, -1, 0, 5.5, IM.Grad(P.black, -6, 4, 0.35))
	V:box(-3, 1, -5, -2, 2, -5, C(120, 120, 140))
	V:cyl("y", 0, 0, 0, 1.8, 4, 5, C(80, 80, 92))
	V:path({ { 0, 5, 0 }, { 1, 8, 0 }, { 3, 9, 0 } }, 0.4, P.rope)
	V:ball(3.5, 9.5, 0, 1.2, C(255, 200, 60), "Neon")
end
function R.barrel(V, o)
	V:cyl("y", 0, 0, 0, function(y) return 5.2 - (y * y) / 26 end, -7, 7, function(x, y, z)
		if math.abs(y) == 5 then
			return P.black
		end
		if o.mark and z < -2 and math.abs(y) <= 2 and math.abs(x) <= 2 and (math.abs(x - y) <= 0 or math.abs(x + y) <= 0) then
			return P.red
		end
		return (math.floor(math.atan2(z, x) * 3) % 2 == 0) and P.wood or P.woodD
	end)
	V:cyl("y", 0, 0, 0, 3.5, 8, 8, P.woodL)
	if o.fuse then
		V:path({ { 0, 8, 0 }, { 1, 10, 0 }, { 3, 11, 0 } }, 0.4, P.rope)
		V:ball(3.5, 11.5, 0, 1, C(255, 200, 60), "Neon")
	end
end
function R.scroll(V, o)
	V:cyl("x", 0, 0, 0, 3, -7, 7, IM.Grad(P.paper, -3, 3))
	V:cyl("x", 0, 0, 0, 1.6, -9, -8, P.woodD)
	if o.torn then
		-- G1 (0.1.477): a torn chart piece: no right roller, a ragged paper edge, tide-script lines in ink
		for i, y in ipairs({ -3, -1, 1, 3 }) do
			V:box(8, y - 1, -1, 8 + (i % 2) * 2, y, 1, P.paperD)
		end
		V:box(-5, 3, -1, 5, 3, -1, function(x)
			return x % 3 ~= 0 and C(60, 60, 90) or nil
		end)
	else
		V:cyl("x", 0, 0, 0, 1.6, 8, 9, P.woodD)
	end
	V:cyl("x", 0, 0, 0, 3.2, -1, 1, o.ribbon or P.red)
	V:cyl("z", 0, -1, -4, 1.8, -4, -3, C(170, 30, 36)) -- wax seal
	V:box(-1, -5, -3, 0, -3, -3, o.ribbon or P.red)
end
function R.sheet(V, o)
	V:box(-7, -9, 0, 7, 9, 0, P.paper)
	V:paint(function(x, y, z, c)
		if math.abs(x) == 7 or math.abs(y) == 9 then
			return P.paperD
		end
	end)
	if o.map then
		V:cyl("x", 0, 9, -1, 1.5, -7, 7, P.paperD)
		V:cyl("x", 0, -9, -1, 1.5, -7, 7, P.paperD)
		V:fill(-6, -7, -1, 6, 7, -1, function(x, y) return (x + 1) ^ 2 / 16 + (y - 1) ^ 2 / 22 <= 1 end, C(110, 170, 90))
		V:fill(-6, -7, -1, 6, 7, -1, function(x, y) return (x - 3) ^ 2 + (y + 5) ^ 2 <= 4 end, C(110, 170, 90))
		V:path({ { -5, -6, -1 }, { -2, -1, -1 }, { 0, 3, -1 } }, 0.2, function(x, y) return (x + y) % 2 == 0 and P.woodD or nil end)
		V:box(-1, 2, -2, 1, 4, -2, function(x, y) return (x == y - 3 or x == 3 - y) and P.red or nil end)
	else
		V:box(-5, -1, -1, 5, 6, -1, C(150, 140, 126)) -- the face box
		V:ell(0, 2, -2, 2.5, 3, 0.5, C(90, 80, 70))
		V:box(-5, 7, -1, 5, 8, -1, P.black) -- WANTED band
		for _, y in ipairs({ -3, -5, -7 }) do
			V:box(-5, y, -1, 5 - (y == -7 and 4 or 0), y, -1, C(110, 96, 80))
		end
		V:box(0, 8, -2, 0, 8, -2, P.ironD) -- nail
	end
	return CFrame.new(), "sway"
end
function R.badge(V, o)
	V:fill(-6, -8, -1, 6, 6, 1, function(x, y)
		local w = y >= -2 and 6 or 6 - (-2 - y) * 0.95
		return math.abs(x) <= w
	end, function(x, y)
		local w = y >= -2 and 6 or 6 - (-2 - y) * 0.95
		return (math.abs(x) >= w - 1 or y >= 5) and P.white or o.color or P.navy
	end)
	V:box(-1, -4, -2, 1, 3, -2, P.gold) -- gold anchor
	V:box(-3, 2, -2, 3, 2, -2, P.gold)
	V:box(-3, -4, -2, 3, -4, -2, P.gold)
	V:box(-3, -3, -2, -3, -3, -2, P.gold)
	V:box(3, -3, -2, 3, -3, -2, P.gold)
	return CFrame.new(), "sway"
end
function R.compass(V, o)
	local metal = o.metal or P.brass
	V:cyl("z", 0, 0, 0, 6, -1, 1, IM.Grad(metal, -6, 6))
	V:cyl("z", 0, 0, 0, 4.6, -2, -2, o.face or P.paper)
	V:tube(-3, -3, -3, 0, 0, -3, 0.5, P.blue)
	V:tube(0, 0, -3, 3, 3, -3, 0.5, P.red)
	V:box(0, 0, -4, 0, 0, -4, metal)
	V:torus("z", 0, 8, 0, 1.6, 0.6, metal)
	if o.cracked then
		V:path({ { -3, 4, -3 }, { -1, 1, -3 }, { -2, -1, -3 } }, 0.2, C(60, 56, 50))
	end
end
function R.conch(V, o)
	for i = 0, 10 do
		local r = 5.2 - i * 0.45
		V:torus("x", -5 + i, 0, 0, math.max(0.6, r - 1.2), 1.3, function(x, y, z)
			local a = math.atan2(z, y)
			return (math.floor(a * 1.6 + i * 0.9) % 3 == 0) and C(210, 150, 120) or C(246, 222, 196)
		end)
	end
	V:ell(-6, 0, 0, 2, 4.5, 3.5, C(250, 170, 170)) -- the mouth
	V:ell(-7, 0, 0, 1, 3, 2.2, C(236, 120, 140))
	V:tube(5, 0, 0, 8, 0, 0, 0.8, C(226, 196, 170))
end
function R.sack(V, o)
	V:ell(0, -2, 0, 5, 6, 5, IM.Grad(o.color or C(186, 160, 110), -8, 4))
	V:cyl("y", 0, 0, 0, 1.8, 4, 5, P.rope)
	V:ell(0, 7, 0, 2.5, 1.5, 2.5, o.color or C(186, 160, 110))
	if o.powder then
		V:box(-2, -3, -5, 2, 1, -5, P.black) -- a black skull-ish mark
		V:box(-1, -2, -5, -1, -2, -5, C(186, 160, 110))
		V:box(1, -2, -5, 1, -2, -5, C(186, 160, 110))
		for i = 0, 5 do
			V:box(-4 + i * 1.5, -8, -6 - i % 2, -4 + i * 1.5, -8, -6 - i % 2, C(30, 30, 34))
		end
	end
	if o.coins then
		V:path({ { 1, 2, -5 }, { 3, -1, -5 } }, 0.3, P.leatherD) -- the slit
		for i, p in ipairs({ { 4, -5, -5 }, { 6, -8, -4 }, { 3, -8, -6 } }) do
			V:cyl("z", p[1], p[2], p[3], 1.4, 0, 0, P.gold)
		end
	end
end
function R.log(V, o)
	local bark = o.gold and C(222, 170, 60) or C(120, 80, 48)
	V:cyl("x", 0, 0, 0, 4, -8, 8, function(x, y, z)
		if math.abs(x) == 8 then
			return ((y * y + z * z) > 6 and (y * y + z * z) < 10) and lit(P.woodL, -0.2) or P.woodL
		end
		return (math.floor(math.atan2(z, y) * 2.5) % 2 == 0) and bark or lit(bark, -0.2)
	end)
	V:tube(-3, 3, 0, -3, 6, -1, 0.7, bark) -- a stub
	if o.gold then
		for _, p in ipairs({ { -5, 4, -1 }, { 2, -3, -4 }, { 6, 2, -3 } }) do
			V:box(p[1], p[2], p[3], p[1], p[2], p[3], C(255, 246, 170), "Neon")
		end
	end
	return CFrame.Angles(0, 0, rad(12))
end
function R.cloth(V, o)
	V:cyl("x", 0, 0, 0, 4, -7, 7, function(x, y, z) return (y + z) % 5 == 0 and P.paperD or C(244, 240, 226) end)
	for _, x in ipairs({ -4, 4 }) do
		V:cyl("x", 0, 0, 0, 4.4, x, x, P.rope)
	end
	V:box(7, -6, -4, 7, 0, 3, C(244, 240, 226)) -- the end flaps out
end
function R.ore(V, o)
	V:ell(0, -1, 0, 6, 4.5, 5, function(x, y, z) return hash(math.floor(x / 2), math.floor(y / 2), math.floor(z / 2)) > 0.5 and C(122, 110, 100) or C(100, 92, 86) end)
	for _, p in ipairs({ { -2, 3, -3 }, { 3, 2, -2 }, { 0, 4, 2 }, { 4, -1, -4 } }) do
		V:tube(p[1], p[2] - 1, p[3], p[1] + (p[1] > 0 and 1 or -1), p[2] + 2, p[3], 1, o.crystal or C(150, 186, 224), o.glow and "Neon" or nil)
	end
end
function R.ingot(V, o)
	for y = 0, 3 do
		V:box(-6 + y, y - 2, -3 + y * 0.5, 6 - y, y - 2, 3 - y * 0.5, y == 3 and lit(o.color or P.iron, 0.25) or (o.color or P.iron))
	end
	V:box(-2, 2, -2, 2, 2, -2, lit(o.color or P.iron, 0.45))
	return CFrame.Angles(0, rad(20), 0)
end
function R.crystal(V, o)
	local c = o.color or C(90, 220, 230)
	-- diamond-section prisms with a pointed top: two lit facets, two dark ones (reads as cut crystal)
	local function spike(cx, cz, h, w, lean, mat)
		V:fill(cx - w - 4, -6, cz - w, cx + w + 4, h, cz + w, function(x, y, z)
			local t = (y + 6) / (h + 6)
			local r = w * (t < 0.72 and 1 or (1 - t) / 0.28)
			local ox = cx + lean * (y + 6) / 4
			return math.abs(x - ox) + math.abs(z - cz) <= r + 0.4
		end, function(x, y, z)
			local ox = cx + lean * (y + 6) / 4
			if x - ox < 0 and z - cz <= 0 then
				return lit(c, 0.35)
			end
			return (x - ox) >= 0 and (z - cz) > 0 and lit(c, -0.3) or c
		end, mat)
	end
	spike(0, 0, 8, 3, 0, o.glow and "Neon" or nil)
	spike(-4, 1, 1, 2, -1)
	spike(4, -1, 3, 2, 1)
	if o.big then
		spike(-2, -3, -1, 1.6, -0.5)
		spike(2, 3, 0, 1.6, 0.6)
	end
	V:ell(0, -6, 0, 5, 1.5, 4, C(96, 88, 104)) -- rock base
end
function R.runeStone(V, o)
	V:ell(0, 0, 0, 6, 6, 2.5, IM.Grad(o.stone or C(116, 124, 146), -6, 6))
	local glow = o.rune or C(90, 230, 255)
	V:path({ { 0, 4, -3 }, { 0, -4, -3 } }, 0.3, glow, "Neon")
	V:path({ { -3, 1, -3 }, { 0, 4, -3 }, { 3, 1, -3 } }, 0.3, glow, "Neon")
	V:path({ { -2, -2, -3 }, { 2, -2, -3 } }, 0.3, glow, "Neon")
	return CFrame.new(), "sway"
end
function R.relic(V, o)
	V:fill(-6, -6, -2, 6, 6, 2, function(x, y, z)
		return x + y < 7 and x - y > -9 and y > -6 + math.abs(x) * 0.3 and hash(x, y, 0) > 0.06
	end, function(x, y, z) return (x + y * 2) % 7 == 0 and P.gold or (z < 0 and C(122, 96, 150) or C(96, 76, 120)) end)
end
function R.shell(V, o)
	V:fill(-7, 0, -6, 7, 5, 6, function(x, y, z) return (x / 7) ^ 2 + (y / 5) ^ 2 + (z / 6) ^ 2 <= 1.02 end, function(x, y, z)
		return (x * x + z * z) % 9 == 0 and C(246, 220, 200) or IM.Grad(C(214, 70, 52), 0, 5)(x, y, z)
	end)
	V:box(-6, -1, -5, 6, -1, 5, C(170, 50, 40))
	for _, x in ipairs({ -6, -3, 3, 6 }) do
		V:tube(x, 1, -5, x * 1.2, 2, -7, 0.6, C(240, 130, 100)) -- rim spikes
	end
end
function R.tuft(V, o)
	local c = o.color or C(130, 84, 50)
	for i = -3, 3 do
		V:path({ { 0, -6, 0 }, { i * 1.2, 0, (i % 2) * 2 - 1 }, { i * 2.2, 5 + (i % 3), (i % 2) * 3 - 1.5 } }, 1, lit(c, (i % 2) * 0.15 - 0.05))
	end
	V:cyl("y", 0, 0, 0, 2.2, -6, -4, P.rope)
end
function R.pelt(V, o)
	V:box(-8, -1, -6, 8, 0, 6, function(x, y, z)
		if math.abs(z) >= 5 then
			return P.white
		end
		return ((x + math.floor(z / 2)) % 4 == 0) and P.black or (y == 0 and C(236, 140, 40) or C(200, 110, 30))
	end)
	V:box(-8, 1, -6, -3, 2, 6, C(236, 140, 40)) -- folded over
	V:paint(function(x, y, z, c)
		if y >= 1 and (x + z) % 4 == 0 then
			return P.black
		end
	end)
	V:box(7, 0, -6, 9, 1, -4, C(200, 110, 30)) -- a paw
end
function R.tusk(V, o)
	local pts = {}
	for i = 0, 8 do
		local a = i / 8 * 1.9
		table.insert(pts, { -6 + math.sin(a) * 8, -6 + (1 - math.cos(a)) * 9, 0 })
	end
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local r = 2.2 * (1 - i / #pts) + 0.4
		V:tube(a[1], a[2], a[3], b[1], b[2], b[3], r, function(x, y)
			if o.stripes and i <= 3 and y % 3 == 0 then
				return C(214, 120, 40)
			end
			return i == 1 and C(170, 140, 100) or P.bone
		end)
	end
end
function R.paintPot(V, o)
	V:cyl("y", 0, 0, 0, 4, -5, 1, P.white)
	V:cyl("y", 0, 0, 0, 3.2, 1, 2, C(230, 40, 50))
	V:box(-4, -2, -4, -3, 0, -4, C(230, 40, 50)) -- drips
	V:box(2, -3, -4, 2, 0, -4, C(230, 40, 50))
	V:tube(1, 1, 0, 6, 10, 1, 0.6, P.woodL) -- brush
	V:box(0, 0, -1, 2, 2, 1, C(230, 40, 50))
end
function R.claws(V, o)
	V:ell(0, -4, 0, 5, 2.5, 3, C(70, 60, 78))
	for i = -1, 1 do
		V:path({ { i * 3, -3, 0 }, { i * 3.5, 3, -1 }, { i * 4.5, 7, -3 } }, 1 - math.abs(i) * 0.1, function(x, y) return y > 4 and C(240, 240, 250) or C(40, 36, 48) end)
	end
end
function R.rivet(V, o)
	V:fill(-4, 2, -4, 4, 5, 4, function(x, y, z) return x * x + z * z <= (4.3 - (y - 2) * 0.9) ^ 2 end, IM.Grad(P.iron, 2, 5))
	V:cyl("y", 0, 0, 0, 1.6, -6, 2, P.ironD)
	V:box(-2, -6, -2, 2, -6, 2, P.ironD)
	V:box(-1, 4, -3, 0, 4, -3, P.steel)
end
function R.fin(V, o)
	V:fill(-8, -6, -1, 8, 8, 1, function(x, y, z)
		local t = (y + 6) / 14
		local lead = -6 + t * 9
		local trail = 7 - t * t * 2
		return x >= lead and x <= trail and (math.abs(z) <= (t < 0.8 and 1 or 0))
	end, function(x, y) return (x + y) % 6 == 0 and C(150, 170, 186) or IM.Grad(C(96, 122, 150), -6, 8)(x, y) end)
	V:box(-7, -7, -2, 7, -6, 2, C(214, 214, 220))
end
function R.scale(V, o)
	V:fill(-6, -7, -1, 6, 7, 1, function(x, y, z)
		local w = 6 * math.sqrt(math.max(0, 1 - ((y + 1) / 7) ^ 2)) * (y > 3 and 0.8 or 1)
		return math.abs(x) <= w and (math.abs(z) < 1 or math.abs(x) < w - 1.5)
	end, function(x, y, z)
		return (math.abs(x) == y % 4) and C(140, 240, 226) or IM.Grad(C(40, 150, 150), -7, 7)(x, y)
	end)
	V:box(-1, -6, -2, 0, 4, -2, C(160, 250, 236), "Neon")
	return CFrame.new(), "sway"
end
function R.feather(V, o)
	V:tube(0, -10, 0, 0, 9, 0, 0.4, P.paperD)
	V:fill(-4, -6, 0, 4, 10, 0, function(x, y)
		local t = (y + 6) / 16
		local w = 4 * math.sin(math.pi * math.min(1, t * 1.1))
		return math.abs(x) <= w and x ~= 0
	end, function(x, y) return y > 6 and C(110, 116, 128) or (y % 3 == 0 and C(226, 230, 236) or P.white) end)
	return CFrame.Angles(0, 0, rad(-25)), "sway"
end
function R.shackle(V, o)
	local c = o.color or C(150, 86, 50)
	V:torus("z", 0, 2, 0, 4.5, 1.2, function(x, y, z) return hash(x, y, z) > 0.6 and C(196, 110, 50) or c end)
	V:box(-2, -4, -2, 2, -1, 2, lit(c, -0.2)) -- the lock block
	for i = 0, 2 do
		V:torus(i % 2 == 0 and "z" or "x", 0, -6 - i * 3, 0, 1.5, 0.6, lit(c, -0.1))
	end
	if o.pair then
		V:at(10, 0, 0)
		V:torus("z", 0, 2, 0, 4.5, 1.2, c)
		V:box(-2, -4, -2, 2, -1, 2, lit(c, -0.2))
		V:at()
		V:path({ { 0, -2, 0 }, { 5, -5, 0 }, { 10, -2, 0 } }, 0.6, lit(c, 0.2))
	end
end
function R.egg(V, o)
	local base, spot = o.base or C(245, 236, 212), o.spot or C(70, 170, 230)
	V:fill(-5, -7, -5, 5, 7, 5, function(x, y, z)
		local t = y / 7
		local r = 5 * math.sqrt(math.max(0, 1 - t * t)) * (1 - 0.16 * t)
		return x * x + z * z <= (r + 0.3) ^ 2
	end, function(x, y, z)
		if o.band and (y == -1 or y == 0) then
			return (y == -1 and (x + z) % 4 == 0) and C(255, 80, 110) or o.band
		end
		if hash(math.floor(x / 2), math.floor(y / 2), math.floor(z / 2)) > 0.72 then
			return spot
		end
		return IM.Grad(base, -7, 7, 0.25)(x, y)
	end)
	V:box(1, 3, -5, 2, 4, -5, WHITE)
end
function R.fruit(V, o)
	local c = o.color or P.purple
	V:ball(0, 0, 0, 5.5, function(x, y, z)
		local a = math.atan2(z, x)
		return (math.floor(a * 2 + y * 0.6) % 3 == 0) and lit(c, -0.3) or lit(c, y > 2 and 0.15 or 0)
	end)
	V:path({ { 0, 5, 0 }, { 0, 7, 0 }, { 2, 8, 0 } }, 0.6, o.stem or C(70, 130, 60))
	V:ell(-2, 7, 0, 2, 0.8, 1.2, o.stem or C(70, 130, 60))
end
function R.pellets(V, o)
	local c = o.color or C(120, 124, 134)
	local pts = { { -2.5, -1, 0 }, { 2.5, -1, 0 }, { 0, -1, -3.5 }, { 0, 2.5, -1.2 } }
	for _, p in ipairs(pts) do
		if o.needle then
			V:tube(p[1] - 1, p[2] - 4, p[3], p[1] + 1, p[2] + 4, p[3], 0.4, c)
			V:box(p[1] + 1, p[2] + 4, p[3], p[1] + 1, p[2] + 5, p[3], P.white)
		elseif o.star then
			V:box(p[1] - 2, p[2], p[3], p[1] + 2, p[2], p[3], c, "Neon")
			V:box(p[1], p[2] - 2, p[3], p[1], p[2] + 2, p[3], c, "Neon")
			V:box(p[1] - 1, p[2] - 1, p[3], p[1] + 1, p[2] + 1, p[3], c, "Neon")
		else
			V:ball(p[1], p[2], p[3], o.r or 2, IM.Grad(c, p[2] - 2, p[2] + 2, 0.35), o.glow and "Neon" or nil)
			V:box(p[1] - 1, p[2] + 1, p[3] - 1, p[1] - 1, p[2] + 1, p[3] - 1, lit(c, 0.5))
		end
	end
	if o.fuse then
		V:path({ { 0, 4.5, -1 }, { 1, 6, -1 } }, 0.3, P.rope)
		V:box(1, 7, -1, 1, 7, -1, C(255, 200, 60), "Neon")
	end
end
-- small worn pieces: drawn as the object itself (the worn blocks only read on a body)
local function cordV(V, c)
	V:path({ { -6, 10, 1 }, { -4, 2, 0 }, { 0, -2, -1 }, { 4, 2, 0 }, { 6, 10, 1 } }, 0.45, c or P.leatherD)
end
function R.necklace(V, o)
	cordV(V, o.cord)
	if o.pend == "teeth" then
		for i, x in ipairs({ -3, 0, 3 }) do
			local y = i == 2 and -3 or -1
			V:tube(x, y, -1, x, y - 4 - (i == 2 and 1 or 0), -1, 0.9, function(_, yy) return yy < y - 3 and C(250, 250, 240) or P.bone end)
		end
	elseif o.pend == "fang" then
		V:path({ { 0, -2, -1 }, { 0, -6, -1 }, { 1, -10, -2 } }, 1.2, function(_, y) return y > -4 and C(70, 150, 110) or P.bone end)
	else -- a glowing shell
		V:fill(-4, -9, -2, 4, -1, 0, function(x, y) return (x / 4) ^ 2 + ((y + 5) / 4) ^ 2 <= 1 end, function(x, y)
			return (x % 2 == 0) and C(250, 236, 200) or C(236, 210, 170)
		end)
		V:ball(0, -5, -2, 1.8, o.glow or C(120, 240, 255), "Neon")
	end
end
function R.cuff(V, o)
	local c = o.color or C(60, 110, 116)
	V:cyl("y", 0, 0, 0, 5, -3, 3, function(x, y, z) return math.abs(y) == 2 and lit(c, -0.3) or (hash(x, y, z) > 0.8 and lit(c, 0.2) or c) end)
	V:cyl("y", 0, 0, 0, 3.6, -4, 4, false)
	V:box(-1, -1, -6, 1, 1, -5, o.stud or P.steel)
	return CFrame.Angles(rad(-25), 0, 0)
end
function R.keyring(V, o)
	V:torus("z", 0, 5, 0, 3.5, 0.6, P.ironD)
	for i, a in ipairs({ -0.5, 0, 0.5 }) do
		local x0, y0 = math.sin(a) * 3, 5 - math.cos(a) * 3
		local x1, y1 = x0 + math.sin(a) * 9, y0 - math.cos(a) * 9
		local c = i == 2 and P.brass or P.iron
		V:torus("z", x0 + math.sin(a) * 1.5, y0 - math.cos(a) * 1.5, 0, 1.4, 0.5, c)
		V:tube(x0 + math.sin(a) * 3, y0 - math.cos(a) * 3, 0, x1, y1, 0, 0.5, c)
		V:box(x1 - 1, y1, 0, x1 + (a >= 0 and 1 or -1), y1 + 2, 0, c) -- the bit
	end
end
function R.epaulets(V, o)
	for _, sx in ipairs({ -6, 6 }) do
		V:at(sx, 0, 0)
		V:ell(0, 2, 0, 4.5, 1.2, 3.5, IM.Grad(o.color or P.navy, 1, 3))
		V:box(-3, 3, -1, 3, 3, 1, P.gold)
		for x = -4, 4, 2 do
			V:box(x, -3, -3, x, 1, -3, P.gold) -- fringe
		end
	end
	V:at()
	V:box(-1, 3, -3, 1, 5, -3, P.gold) -- the 167 badge between them
end
function R.hoop(V, o)
	V:torus("z", 0, -2, 0, 4.5, 0.8, IM.Grad(P.gold, -7, 3))
	V:ball(0, 4, 0, 1.4, P.gold)
	V:ball(0, -7, -1, 1.5, o.gem or C(220, 40, 60), "Neon")
end
function R.whip(V, o)
	for i = 0, 2 do
		V:torus("y", 0, -3 + i * 1.6, 0, 5 - i * 0.4, 0.7, i % 2 == 0 and P.leather or P.leatherD)
	end
	V:tube(3, 1, -3, 7, 8, -4, 1, P.woodD) -- handle
	V:box(6, 8, -5, 8, 9, -3, P.gold)
	V:path({ { -5, -3, 0 }, { -8, -6, -2 }, { -7, -9, -4 } }, 0.4, P.leather) -- the lash end
end
function R.anklet(V, o)
	V:torus("y", 0, 0, 0, 5, 0.7, o.color or P.red)
	for i, a in ipairs({ -1.9, -1.2, -0.5 }) do
		local x, z = math.cos(a) * 5, math.sin(a) * 5
		V:ball(x, -2.5, z, 1.6, P.gold)
		V:box(x, -3, z - 2, x, -3, z - 2, P.goldD)
	end
end
function R.bangle(V, o)
	V:torus("z", 0, 2, 0, 5, 1, IM.Grad(o.color or P.steel, -3, 7))
	V:at(0, -6, -1)
	V:box(0, -3, 0, 0, 3, 0, P.gold) -- a little anchor hanging off it
	V:box(-2, 2, 0, 2, 2, 0, P.gold)
	V:box(-2, -3, 0, 2, -3, 0, P.gold)
	V:box(-2, -2, 0, -2, -2, 0, P.gold)
	V:box(2, -2, 0, 2, -2, 0, P.gold)
	V:at()
	V:path({ { 0, -3, 0 }, { 0, -3, -1 } }, 0.3, P.gold)
end
function R.watch(V, o)
	V:cyl("z", 0, 0, 0, 5.5, -1, 1, IM.Grad(o.metal or P.steel, -6, 6))
	V:cyl("z", 0, 0, 0, 4.4, -2, -2, P.white)
	V:box(0, 0, -3, 0, 3, -3, P.black)
	V:box(0, 0, -3, 2, 0, -3, P.black)
	for _, p in ipairs({ { 0, 4 }, { 4, 0 }, { 0, -4 }, { -4, 0 } }) do
		V:box(p[1], p[2], -3, p[1], p[2], -3, P.ironD)
	end
	V:cyl("y", 0, 0, 0, 1, 6, 7, o.metal or P.steel)
	V:torus("z", 0, 9, 0, 1.6, 0.5, o.metal or P.steel)
	V:path({ { 1, 10, 0 }, { 5, 9, 1 }, { 8, 5, 2 }, { 9, 1, 2 } }, 0.35, o.metal or P.steel) -- the chain
end
-- a pin: draw another recipe and stick a pin through it
function R.pin(V, o)
	local pose = R[o.base](V, o)
	V:tube(-6, -2, 2, 6, 2, 2, 0.4, P.gold)
	V:ball(-6, -2, 2, 1, P.gold)
	return pose, "sway"
end
function R.card(V, o)
	local rim = o.rim or P.gold
	V:box(-7, -10, 0, 7, 10, 0, function(x, y)
		return (math.abs(x) >= 6 or math.abs(y) >= 9) and rim or (o.face or C(60, 56, 84))
	end)
	V:box(-5, -8, 1, 5, 8, 1, lit(rim, -0.35))
	V:ell(0, 2, -1, 3.5, 4, 0.4, lit(o.face or C(60, 56, 84), 0.25)) -- the art plate
	return CFrame.new(), "sway"
end

-- ===== weapons without a blade spec: one shape per type, coloured per item =====
local function gradeOf(def)
	return ({ Plain = 1, Keen = 2, Master = 3, Grand = 4, Supreme = 5 })[def.grade or "Plain"] or 1
end
local WEAPON = {} -- per item id: colours / extras
WEAPON.Hammer_Plain = { head = P.woodL, band = P.woodD, size = 0.9 }
WEAPON.Hammer_Keen = { head = P.iron, band = P.woodD }
WEAPON.Hammer_Rivet = { head = P.iron, band = P.brass, rivets = true }
WEAPON.Hammer_Keel = { head = P.ironD, band = P.red, spike = true }
WEAPON.Hammer_Master = { head = C(70, 74, 86), band = P.red, size = 1.15, spike = true }
WEAPON.Hammer_Grand = { head = C(176, 110, 60), band = P.gold, size = 1.2, rivets = true }
WEAPON.Hammer_Supreme = { head = P.gold, band = C(60, 200, 220), size = 1.35, spike = true, glow = true }
WEAPON.Knuckles_Plain = { wrap = C(244, 240, 228), tape = C(206, 52, 52) }
WEAPON.Knuckles_Keen = { wrap = C(160, 164, 176), tape = P.ironD, studs = P.steel }
WEAPON.Knuckles_Rope = { wrap = P.rope, tape = P.woodD }
WEAPON.Knuckles_Barnacle = { wrap = C(226, 220, 200), tape = C(60, 140, 140), studs = C(236, 230, 214) }
WEAPON.Knuckles_Master = { wrap = C(86, 96, 120), tape = P.white, teeth = true }
WEAPON.Knuckles_Grand = { wrap = C(50, 50, 70), tape = C(255, 220, 60), sparks = C(255, 236, 90) }
WEAPON.Knuckles_Supreme = { wrap = C(60, 40, 30), tape = P.gold, studs = P.gold, sparks = C(255, 180, 60) }
WEAPON.MedKit_Plain = { cloth = C(150, 186, 110), puff = C(200, 240, 170) }
WEAPON.MedKit_Keen = { cloth = C(110, 150, 200), puff = C(200, 226, 255) }
WEAPON.MedKit_Mint = { cloth = C(80, 196, 160), puff = C(190, 255, 230) }
WEAPON.MedKit_Salt = { cloth = C(220, 220, 226), puff = C(255, 255, 255) }
WEAPON.MedKit_Master = { cloth = C(130, 80, 170), puff = C(220, 190, 255) }
WEAPON.MedKit_Grand = { cloth = C(220, 80, 90), puff = C(255, 200, 210), clasp = P.gold }
WEAPON.MedKit_Supreme = { cloth = C(245, 236, 210), puff = C(255, 240, 150), clasp = P.gold, glow = true }
WEAPON.Shoes_Plain = { wrap = C(236, 226, 204) }
WEAPON.Shoes_Keen = { wrap = C(220, 70, 60) }
WEAPON.Shoes_Gale = { wrap = C(150, 210, 240), ribbons = true }
WEAPON.Shoes_Anchor = { wrap = C(50, 70, 130), guard = P.iron, anchor = true }
WEAPON.Shoes_Master = { wrap = C(90, 96, 110), guard = P.iron }
WEAPON.Shoes_Grand = { wrap = C(60, 40, 40), flame = C(255, 140, 40) }
WEAPON.Shoes_Supreme = { wrap = P.white, guard = P.gold, cloud = true }
WEAPON.Slingshot_Plain = { frame = P.woodL, band = C(160, 120, 80) }
WEAPON.Slingshot_Keen = { frame = P.brass, band = C(80, 60, 50) }
WEAPON.Slingshot_Master = { frame = P.woodD, band = C(90, 60, 50), feathers = true }
WEAPON.Slingshot_Grand = { frame = C(60, 90, 170), band = C(40, 40, 60), gem = C(255, 236, 120) }
WEAPON.Slingshot_Supreme = { frame = P.gold, band = C(40, 120, 200), gem = C(140, 230, 255), wings = true }
-- 0.1.428 (owner): every Slingshot is a real slingshot (the Gull / Reed muskets are gone) and every StormBaton a
-- wooden staff (Plain = the plain Wooden Staff, no bamboo; the Clima-Tact grades are hardwood with their fittings)
WEAPON.Slingshot_Gull = { frame = P.wood, band = C(70, 70, 90), gull = true }
WEAPON.Slingshot_Reed = { frame = C(176, 160, 96), band = C(120, 90, 50) }
WEAPON.StormBaton_Plain = { shaft = C(124, 92, 62), staff = true }
WEAPON.StormBaton_Keen = { shaft = P.wood, cap = P.iron, grip = P.rope }
WEAPON.StormBaton_Kelp = { shaft = C(70, 130, 80), cap = C(40, 90, 60), grip = C(120, 170, 90) }
WEAPON.StormBaton_Compass = { shaft = P.woodD, cap = P.brass, compass = true }
WEAPON.StormBaton_Master = { shaft = C(92, 62, 40), cap = P.ironD, segments = true }
WEAPON.StormBaton_Grand = { shaft = C(120, 84, 54), cap = C(120, 220, 240), orb = C(120, 220, 255) }
WEAPON.StormBaton_Supreme = { shaft = C(84, 56, 36), cap = P.gold, orb = C(140, 240, 255), grip = C(40, 60, 130) }
IM.WEAPON = WEAPON

function R.Hammer(V, o, g)
	local s = o.size or (0.9 + g * 0.08)
	V:tube(0, -12, 0, 0, 5, 0, 0.9, function(x, y) return y < -8 and P.leather or P.wood end)
	local hx, hy = math.floor(6 * s), math.floor(3.5 * s)
	V:box(-hx, 5, -hy, hx, 5 + hy * 2, hy, function(x, y)
		return (math.abs(x) == hx - 1) and (o.band or P.woodD) or IM.Grad(o.head, 5, 5 + hy * 2)(x, y)
	end, o.glow and nil)
	if o.rivets then
		for _, x in ipairs({ -hx + 2, hx - 2 }) do
			V:box(x, 5 + hy, -hy - 1, x, 5 + hy, -hy - 1, P.steel)
		end
	end
	if o.spike then
		V:tube(0, 5 + hy * 2, 0, 0, 9 + hy * 2, 0, 1, o.band or P.ironD)
	end
	if o.glow then
		V:box(-1, 5 + hy, -hy - 1, 1, 5 + hy + 1, -hy - 1, C(120, 240, 255), "Neon")
	end
	return TILT
end
function R.Knuckles(V, o)
	local SKIN = P.skin
	V:box(-5, -4, -1, 5, 4, 4, SKIN) -- back of the hand
	for i, x in ipairs({ -4, -1, 2, 5 }) do
		V:box(x - 1, -3, -5, x, 3, -2, i % 2 == 0 and SKIN or lit(SKIN, -0.08)) -- curled fingers
		V:box(x - 1, 3, -6, x, 4, -4, lit(SKIN, 0.12))
		if o.studs then
			V:box(x - 1, 3, -7, x, 3, -7, o.studs)
		end
		if o.teeth then
			V:tube(x - 0.5, 3, -6, x - 0.5, 6, -7, 0.4, P.white)
		end
	end
	V:box(-6, 0, -6, 6, 1, -5, o.wrap) -- tape over the knuckles
	V:box(-7, -3, -3, -5, 0, 0, SKIN) -- thumb
	V:box(-5, -4, -6, -1, -3, -5, SKIN)
	V:box(-6, -1, 0, 6, 1, 5, o.wrap)
	V:box(-4, -4, 5, 4, 4, 9, o.wrap) -- wrist wrap
	V:box(-4, -4, 6, 4, 4, 6, o.tape)
	V:box(-4, -4, 8, 4, 4, 8, o.tape)
	V:box(-3, -3, 10, 3, 3, 12, SKIN)
	if o.sparks then
		for _, p in ipairs({ { -7, 5, -6 }, { 7, 2, -7 }, { 2, 7, -5 } }) do
			V:box(p[1], p[2], p[3], p[1], p[2] + 1, p[3], o.sparks, "Neon")
		end
	end
	return CFrame.Angles(rad(40), rad(25), 0) -- knuckles forward, wrist down
end
function R.MedKit(V, o)
	V:ell(0, -2, 0, 6, 6, 5, IM.Grad(o.cloth, -8, 4))
	V:fill(-6, -1, -6, 6, 4, -4, function(x, y) return y >= 3 - math.abs(x) * 0.2 end, lit(o.cloth, -0.25)) -- flap
	V:cyl("y", 0, 0, 0, 2, 4, 5, P.rope)
	V:ell(0, 7, 0, 3, 1.6, 3, o.cloth)
	V:path({ { 2, 5, -2 }, { 5, 3, -5 } }, 0.4, P.rope)
	V:box(-1, -1, -6, 1, 1, -6, o.clasp or P.white)
	for i, p in ipairs({ { -5, 7, -3 }, { 6, 9, -1 }, { -2, 11, 2 } }) do
		V:ball(p[1], p[2], p[3], 1.5 + (i % 2), o.puff, o.glow and "Neon" or nil) -- powder puffs
	end
end
function R.Shoes(V, o)
	V:cyl("y", 0, 0, 0, 2.6, -2, 12, P.skin) -- shin
	V:box(-3, -6, -7, 3, -2, 3, P.skin) -- foot
	V:box(-3, -6, -8, 3, -4, -7, lit(P.skin, -0.08))
	for _, y in ipairs({ -1, 2, 5, 8 }) do
		V:cyl("y", 0, 0, 0, 3, y, y + 1, o.wrap)
	end
	V:box(-3.5, -4, -4, 3.5, -3, 0, o.wrap)
	if o.guard then
		V:box(-3, 0, -4, 3, 10, -3, IM.Grad(o.guard, 0, 10))
	end
	if o.anchor then
		V:box(0, 3, -5, 0, 8, -5, P.white)
		V:box(-2, 7, -5, 2, 7, -5, P.white)
		V:box(-2, 3, -5, 2, 3, -5, P.white)
	end
	if o.ribbons then
		V:path({ { 3, 6, 0 }, { 7, 8, 2 }, { 10, 6, 4 } }, 0.5, P.white)
		V:path({ { 3, 2, 0 }, { 7, 3, 3 }, { 9, 0, 5 } }, 0.5, P.white)
	end
	if o.flame then
		for _, p in ipairs({ { -3, 4, -3 }, { 3, 7, -2 }, { 0, 10, -3 }, { 2, -4, -8 } }) do
			V:tube(p[1], p[2], p[3], p[1], p[2] + 3, p[3], 0.9, o.flame, "Neon")
		end
	end
	if o.cloud then
		for _, p in ipairs({ { -3, -6, 4 }, { 1, -7, 5 }, { 4, -5, 3 } }) do
			V:ball(p[1], p[2], p[3], 2, P.white)
		end
	end
	return CFrame.Angles(0, rad(-60), 0)
end
function R.Slingshot(V, o)
	if o.musket then
		V:box(-12, -3, -1, -4, 1, 1, IM.Grad(o.stock, -3, 1)) -- stock
		V:box(-4, -1, -1, 4, 1, 1, o.stock)
		V:cyl("x", 0, 2, 0, 1, -4, 14, o.barrel)
		V:box(-3, 2, -2, -1, 4, 0, P.ironD) -- lock
		V:box(-1, -3, 0, 0, -1, 0, P.ironD) -- trigger
		V:box(13, 3, 0, 13, 4, 0, o.barrel)
		return CFrame.Angles(0, 0, rad(25))
	end
	V:tube(0, -11, 0, 0, -2, 0, 1, o.frame)
	V:tube(0, -2, 0, -4, 5, 0, 0.9, o.frame)
	V:tube(0, -2, 0, 4, 5, 0, 0.9, o.frame)
	V:cyl("y", 0, 0, 0, 1.4, -9, -5, P.leather) -- grip wrap
	V:path({ { -4, 5, 0 }, { -1, 3, 3 }, { 1, 3, 3 }, { 4, 5, 0 } }, 0.35, o.band) -- band + pouch
	V:box(-1, 2, 3, 1, 4, 4, P.leatherD)
	if o.feathers then
		V:path({ { 4, 5, 0 }, { 6, 1, -1 } }, 0.6, P.white)
		V:path({ { -4, 5, 0 }, { -6, 1, -1 } }, 0.6, C(120, 90, 70))
	end
	if o.gull then -- Gullsight: a white gull feather on each fork tip
		V:path({ { 4, 5, 0 }, { 6, 2, -1 } }, 0.6, P.white)
		V:path({ { -4, 5, 0 }, { -6, 2, -1 } }, 0.6, P.white)
	end
	if o.gem then
		V:ball(0, -2, -1.2, 1.4, o.gem, "Neon")
	end
	if o.wings then
		V:fill(-10, 2, 0, -4, 9, 0, function(x, y) return y - 2 <= (-(x + 4)) * 1.1 and y >= 2 + (-(x + 4)) * 0.3 end, P.white)
		V:fill(4, 2, 0, 10, 9, 0, function(x, y) return y - 2 <= (x - 4) * 1.1 and y >= 2 + (x - 4) * 0.3 end, P.white)
	end
end
function R.StormBaton(V, o)
	if o.staff then -- the plain Wooden Staff: one long straight pole, rounded ends, faint grain
		V:cyl("y", 0, 0, 0, 1.1, -14, 14, function(_, y) return (y % 7 == 3) and lit(o.shaft, -0.12) or o.shaft end)
		V:ball(0, -14.5, 0, 1.1, o.shaft)
		V:ball(0, 14.5, 0, 1.1, o.shaft)
		return TILT
	end
	if o.segments then -- hardwood with iron bands at the thirds
		V:cyl("y", 0, 0, 0, 1.2, -13, 12, o.shaft)
		V:cyl("y", 0, 0, 0, 1.5, -5, -4, o.cap)
		V:cyl("y", 0, 0, 0, 1.5, 4, 5, o.cap)
	else
		V:cyl("y", 0, 0, 0, 1.2, -13, 12, o.shaft)
	end
	V:cyl("y", 0, 0, 0, 1.8, -14, -12, o.cap)
	V:cyl("y", 0, 0, 0, 1.8, 12, 13, o.cap)
	if o.grip then
		V:cyl("y", 0, 0, 0, 1.5, -4, 3, function(_, y) return y % 2 == 0 and o.grip or lit(o.grip, -0.2) end)
	end
	if o.compass then
		V:cyl("z", 0, 15, 0, 3, -1, 1, P.brass)
		V:cyl("z", 0, 15, 0, 2, -2, -2, P.paper)
		V:box(0, 14, -3, 0, 16, -3, P.red)
	end
	if o.orb then
		V:ball(0, 16, 0, 2.6, o.orb, "Neon")
		V:path({ { -2, 13, 0 }, { -3, 16, 0 }, { -1, 18, 0 } }, 0.4, o.cap)
		V:path({ { 2, 13, 0 }, { 3, 16, 0 }, { 1, 18, 0 } }, 0.4, o.cap)
	end
	return TILT
end

-- ===== which recipe draws which item =====
local RECIPE = {
	MeatOnBone = { "meat", {} }, RoastShank = { "meat", { roast = true, big = true } }, RawMeat = { "meat", { raw = true } },
	BigFeast = { "feast", {} }, LeviathanFeast = { "feast", { leviathan = true, plate = P.gold } },
	GrilledFish = { "fish", { cooked = true } }, FreshFish = { "fish", {} }, PepperSkewer = { "skewer", {} },
	FishStew = { "stew", {} }, TangerineJuice = { "glass", {} }, SeaGrog = { "tankard", {} }, CaptainsKeg = { "keg", {} },
	Tangerine = { "fruitball", { color = P.orange } }, Spice = { "jar", { fill = C(214, 70, 40) } },
	Antidote = { "flask", { fill = C(90, 200, 90), cross = true } }, Bandage = { "bandage", {} },
	RepairKit = { "toolbox", {} }, PatchPlanks = { "planks", {} }, CarpenterHammer = { "hammerTool", {} },
	RefineGuard = { "charm", { gem = C(255, 90, 120), glow = true } }, CaptainsLog = { "book", {} },
	SeaBait = { "baitTin", {} }, PowderBomb = { "bomb", {} }, PowderKeg = { "barrel", { mark = true, fuse = true } },
	CrewContract = { "scroll", {} }, TreasureMap = { "sheet", { map = true } }, SeaChartPiece = { "scroll", { ribbon = C(60, 140, 165), torn = true } }, FirstSeaChart = { "scroll", { ribbon = C(60, 140, 165) } }, WantedPoster = { "sheet", {} },
	MarineBadge = { "badge", {} }, SeaCompass = { "compass", {} }, RowanCompass = { "compass", { metal = C(112, 150, 120), face = C(214, 204, 170), cracked = true } },
	EchoConch = { "conch", {} }, Gunpowder = { "sack", { powder = true, color = C(150, 140, 120) } }, CutPurse = { "sack", { coins = true, color = P.leather } },
	Wood = { "log", {} }, TreasureWood = { "log", { gold = true } }, SailCloth = { "cloth", {} },
	SteelOre = { "ore", {} }, IronIngot = { "ingot", {} },
	TidecoreShard = { "crystal", { color = C(70, 210, 230) } }, PureTidecore = { "crystal", { color = C(170, 250, 255), big = true, glow = true } },
	SeastoneShard = { "crystal", { color = C(40, 120, 120) } }, RelicShard = { "relic", {} }, TideRune = { "runeStone", {} },
	CrabShell = { "shell", {} }, MonkeyFur = { "tuft", {} }, TigerPelt = { "pelt", {} }, BoarTusk = { "tusk", {} },
	StripedFang = { "tusk", { stripes = true } }, ClownPaint = { "paintPot", {} }, CatClaw = { "claws", {} }, ArmorRivet = { "rivet", {} },
	SharkfolkFin = { "fin", {} }, LeviathanScale = { "scale", {} }, GullFeather = { "feather", {} },
	RustyShackle = { "shackle", {} }, SeastoneCuffs = { "shackle", { pair = true, color = C(60, 110, 116) } },
	SeaEgg = { "egg", {} }, GoldenEgg = { "egg", { base = C(255, 188, 50), spot = C(255, 240, 160), band = C(196, 112, 30) } },
	Ammo_Musket = { "pellets", { color = C(110, 114, 124), r = 2.2 } }, Ammo_Blast = { "pellets", { color = C(214, 70, 40), fuse = true } },
	Ammo_Ember = { "pellets", { color = C(255, 130, 40), glow = true } }, Ammo_Frost = { "pellets", { color = C(150, 220, 255) } },
	Ammo_Needle = { "pellets", { color = P.steel, needle = true } }, Ammo_Spark = { "pellets", { color = C(255, 230, 70), glow = true } },
	Ammo_Star = { "pellets", { color = C(255, 214, 80), star = true } },
	-- small worn pieces (Config/Accessories has their on-body blocks; the Bag shows the object)
	CompassCharm = { "compass", { metal = P.gold } }, TangerinePin = { "pin", { base = "fruitball", color = P.orange } },
	QuillfeatherPin = { "pin", { base = "feather" } }, SharkToothNecklace = { "necklace", { pend = "teeth" } },
	SerpentFangCharm = { "necklace", { pend = "fang", cord = C(40, 90, 70) } }, LanternShellNecklace = { "necklace", { pend = "shell", glow = C(255, 220, 120) } },
	SeastoneBracer = { "cuff", {} }, SeastoneShackle = { "shackle", { color = C(60, 110, 116) } }, WardenKeyRing = { "keyring", {} },
	Branch167Epaulets = { "epaulets", {} }, BlackLedgerCharm = { "book", { cover = C(36, 34, 42) } }, RumholdEarring = { "hoop", {} },
	TamerWhip = { "whip", {} }, TumblerAnklet = { "anklet", {} }, AnchorBangle = { "bangle", {} }, StillhandWatch = { "watch", {} },
}
IM.RECIPE = RECIPE
local FRUIT_COLOR = {
	Blaze = { C(236, 90, 40), C(255, 200, 60) }, Bounce = { C(150, 70, 190), C(80, 150, 60) }, Haze = { C(190, 196, 210), C(110, 120, 140) },
	Ward = { C(90, 160, 230), C(60, 110, 70) }, Split = { C(230, 70, 110), C(70, 130, 60) }, Slick = { C(250, 220, 90), C(90, 160, 80) },
}
local KIND_FALLBACK = { Consumable = { "flask", { fill = C(230, 90, 120) } }, Material = { "ore", {} }, Ammo = { "pellets", {} } }

-- the id the built model is cached under (cooked dishes = their plain dish + stars)
function IM.Key(def)
	return def and def.id or "?"
end

local function accessoryModel(def)
	local okA, Accessory = pcall(require, script.Parent.Accessory)
	local okV, VC = pcall(require, script.Parent.VoxelChar)
	if not okA or not okV or not Accessory.Has(def.id) then
		return nil
	end
	local m = Instance.new("Model")
	local used = {}
	local function block(sz, cf, color, material, ghost)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size, p.CFrame, p.Color = sz, cf, color
		p.Material = material or Enum.Material.SmoothPlastic
		if ghost then
			p.Name = "Ghost"
			p.Transparency = 0.72 -- a faint stand-in limb so a hat / cape reads, the item itself stays the star
		end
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
	Accessory.Build(def.id, limbOf, function(sz, cf, color, material)
		block(sz, cf, color, material)
	end)
	for limb in pairs(used) do
		local cf, sz = limbOf(limb)
		if cf then
			block(sz * 0.97, cf, Color3.fromRGB(150, 160, 186), nil, true)
		end
	end
	return m
end

-- the card face: its monster type picture (Config/Icons card_<mtype>) as a decal on the front
local function cardModel(def)
	local okR, Rarity = pcall(require, script.Parent.Rarity)
	local tier = okR and Rarity.Get(def.rarity)
	local V = IM.Canvas()
	local pose, spin = R.card(V, { rim = tier and tier.color or P.gold })
	local m = V:model("Card", pose)
	local okI, Icons = pcall(require, Config.Icons)
	local img = okI and def.mtype and Icons["card_" .. def.mtype]
	if img then
		local face = Instance.new("Part")
		face.Name = "Face"
		face.Anchored, face.CanCollide, face.CanQuery, face.CanTouch, face.CastShadow = true, false, false, false, false
		face.Transparency = 1
		face.Size = Vector3.new(11, 15, 0.1) * IM.VOX
		face.CFrame = CFrame.new(0, 0.3 * IM.VOX, -0.56 * IM.VOX)
		local d = Instance.new("Decal")
		d.Face = Enum.NormalId.Front
		d.Texture = img
		d.Parent = face
		face.Parent = m
	end
	m:SetAttribute("Spin", spin)
	return m
end

-- Build(def) -> Model (front = -Z) or nil. Never cached here (the client keeps one copy per item in
-- ReplicatedStorage.ItemModels, UI.ItemModel).
function IM.Build(def)
	if not def then
		return nil
	end
	if def.blade then
		local ok, BM = pcall(require, script.Parent.BladeModel)
		if ok then
			local okB, m = pcall(BM.Build, def.blade, "preview")
			if okB and m then
				-- swords lie along Z (tip at -Z): stand them up on a slant so the blade faces the camera
				-- (moved part by part around the parts' own box centre: Lune has no Model:GetBoundingBox / PivotTo)
				local lo, hi = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") then
						local a, b = p.CFrame.Position - p.Size / 2, p.CFrame.Position + p.Size / 2
						lo = Vector3.new(math.min(lo.X, a.X), math.min(lo.Y, a.Y), math.min(lo.Z, a.Z))
						hi = Vector3.new(math.max(hi.X, b.X), math.max(hi.Y, b.Y), math.max(hi.Z, b.Z))
					end
				end
				local T = CFrame.Angles(0, 0, rad(-35)) * CFrame.Angles(0, rad(90), 0) * CFrame.Angles(rad(90), 0, 0) * CFrame.new(-(lo + hi) / 2)
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") then
						p.CFrame = T * p.CFrame
					end
				end
				return m
			end
		end
	end
	if def.kind == "Card" then
		return cardModel(def)
	end
	if (def.kind == "Armor" or def.kind == "Headgear" or def.kind == "Accessory") and not RECIPE[def.id] then
		local m = accessoryModel(def)
		if m then
			return m
		end
	end
	local V = IM.Canvas()
	local pose, spin
	local base = def.cookedFrom or def.id
	local rec = RECIPE[base]
	if def.weaponType and R[def.weaponType] then
		local w = WEAPON[def.id] or WEAPON[def.weaponType .. "_" .. (def.grade or "Plain")] or WEAPON[def.weaponType .. "_Plain"] or {}
		pose, spin = R[def.weaponType](V, w, gradeOf(def))
	elseif def.kind == "Fruit" or def.fruit then
		local fc = FRUIT_COLOR[def.fruit or ""] or { P.purple, P.green }
		pose, spin = R.fruit(V, { color = fc[1], stem = fc[2] })
	elseif rec then
		pose, spin = R[rec[1]](V, rec[2])
	else
		local fb = KIND_FALLBACK[def.kind or ""] or { "charm", {} }
		pose, spin = R[fb[1]](V, fb[2])
	end
	if def.cookedFrom then
		stars(V, def.stars or (string.sub(def.id, -2) == "_3" and 2 or 1), V.y1)
	end
	local m = V:model(def.id, pose)
	if spin then
		m:SetAttribute("Spin", spin)
	end
	return m
end

-- ===== held food (0.1.407, owner: "เวลากินเนื้อเติมเลือด เราให้หยิบเนื้อขึ้นมากินตามขนาดของเนื้อที่กิน") =====
-- The eat scene (InventoryService eatScene + client Controllers/FoodEat) puts the item's own voxel model in the right
-- fist. Per base food: recipe (the Bag one unless a feast, which you cannot hold: a giant bone-in meat / a giant fish
-- instead), tier = clip size (Food_Eat_S / _M / _L in Config/AnimClips), len = longest side in studs, grip = the
-- voxel the fist closes on, axis = from the grip towards the food (it ends up pointing out of the thumb), keep =
-- colours that are never eaten (bone, stick, bowl), topOnly = only blocks above this voxel height (the stew).
local HELD = {
	MeatOnBone = { tier = "S", len = 1.7, grip = Vector3.new(8.5, 0, 0), axis = Vector3.new(-1, 0, 0) },
	RoastShank = { tier = "M", len = 2.3, recipe = { "meat", { roast = true, big = true } }, grip = Vector3.new(8.5, 0, 0), axis = Vector3.new(-1, 0, 0) },
	BigFeast = { tier = "L", len = 3.7, recipe = { "meat", { roast = true, big = true } }, grip = Vector3.new(8.5, 0, 0), axis = Vector3.new(-1, 0, 0) },
	GrilledFish = { tier = "S", len = 2.1, grip = Vector3.new(11, 0.9, 0), axis = Vector3.new(-1, 0, 0) },
	LeviathanFeast = { tier = "L", len = 3.9, recipe = { "fish", { cooked = true } }, grip = Vector3.new(11, 0.9, 0), axis = Vector3.new(-1, 0, 0) },
	PepperSkewer = { tier = "S", len = 1.9, grip = Vector3.new(0, -9, 0), axis = Vector3.new(0, 1, 0) },
	FishStew = { tier = "M", len = 1.6, grip = Vector3.new(0, -5, 0), axis = Vector3.new(0, 1, 0), topOnly = 0, bowl = true },
}
IM.HELD = HELD
local KEEP = { P.bone, P.woodL }
-- RightHand CFrame * HAND_MOUNT = the grip: the bone / stick runs through the fist front to back, the food points
-- across the palm towards the body and a little forward: in the bite pose it lies across the mouth (checked in
-- tools/export_pose.luau renders, "./ItemId" spec); a bowl sits on the palm
IM.HAND_MOUNT = CFrame.new(0, -0.2, 0.3) * CFrame.Angles(0, math.rad(40), math.rad(90))
IM.BOWL_MOUNT = CFrame.new(0, -0.1, -0.35) * CFrame.Angles(math.rad(-60), 0, 0)

-- Held(def) -> the HELD entry of this food (cooked "_2" / "_3" dishes use their plain one) or nil
function IM.Held(def)
	if not def or not def.heal or def.healSp then
		return nil
	end
	return HELD[def.cookedFrom or def.id]
end

local function nearColor(a, b)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.02
end

-- BuildHeld(def) -> Model, entry: the pivot is the grip (origin), the food points up +Y from it, longest side = len.
-- Edible blocks carry attribute Bite = 1..bites (1 = eaten first: the far end); the rest is the bone / stick / bowl.
function IM.BuildHeld(def, bites)
	local h = IM.Held(def)
	if not h then
		return nil
	end
	local V = IM.Canvas()
	local rec = h.recipe or RECIPE[def.cookedFrom or def.id]
	R[rec[1]](V, rec[2])
	local m = V:model("EatingFood")
	-- turn the axis to +Y about the grip, then scale so the longest side is len
	local a = h.axis.Unit
	local rot = a:Dot(Vector3.new(0, 1, 0)) > 0.999 and CFrame.new() or CFrame.fromAxisAngle(a:Cross(Vector3.new(0, 1, 0)).Unit, math.acos(math.clamp(a:Dot(Vector3.new(0, 1, 0)), -1, 1)))
	local T = rot * CFrame.new(-h.grip * IM.VOX)
	local lo, hi = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
	local parts = {}
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			local cf = T * p.CFrame
			-- the box of a turned block: the axis turns are multiples of 90 degrees here, so its size swaps axes
			local s = cf:VectorToWorldSpace(p.Size)
			s = Vector3.new(math.abs(s.X), math.abs(s.Y), math.abs(s.Z))
			lo = Vector3.new(math.min(lo.X, cf.Position.X - s.X / 2), math.min(lo.Y, cf.Position.Y - s.Y / 2), math.min(lo.Z, cf.Position.Z - s.Z / 2))
			hi = Vector3.new(math.max(hi.X, cf.Position.X + s.X / 2), math.max(hi.Y, cf.Position.Y + s.Y / 2), math.max(hi.Z, cf.Position.Z + s.Z / 2))
			table.insert(parts, { p = p, cf = cf })
		end
	end
	local ext = hi - lo
	local k = h.len / math.max(ext.X, ext.Y, ext.Z, 0.01)
	local edible = {}
	for _, e in ipairs(parts) do
		local p, cf = e.p, e.cf
		p.Size = p.Size * k
		p.CFrame = CFrame.new(cf.Position * k) * cf.Rotation
		p.Massless = true
		local keep = false
		for _, c in ipairs(KEEP) do
			keep = keep or nearColor(p.Color, c)
		end
		if h.topOnly and cf.Position.Y < (h.topOnly - h.grip.Y) * IM.VOX - 0.01 then
			keep = true
		end
		if not keep then
			table.insert(edible, { p = p, d = cf.Position.Magnitude })
		end
	end
	-- the far end goes first; each bite takes an equal share of the edible blocks
	table.sort(edible, function(x, y)
		return x.d > y.d
	end)
	bites = math.max(1, bites or 3)
	for i, e in ipairs(edible) do
		e.p:SetAttribute("Bite", math.min(bites, math.floor((i - 1) / #edible * bites) + 1))
	end
	m:SetAttribute("Tier", h.tier)
	return m, h
end

-- every id this module knows how to draw (the contact sheet / tests)
IM.Recipes = R
return IM
