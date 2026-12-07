-- FineVox (0.1.237, owner: "hair and beards in smaller, finer voxel blocks so they read as a shape"; "add facial hair
-- and scars in Edit Character"). The head cube's detail grid at HALF the old hair cell: 16 cells per head side
-- (FV.N). VoxelChar uses it for:
--  * hair: the old 8-grid styles are refined onto this grid (each cell split in 2x2x2, outer edges / corners bevelled,
--    hanging ends jagged into strand tips, strand streaks + highlights per fine column) and the new styles
--    (Looks.Hair 29+) are drawn on it directly (FV.HAIR)
--  * facial hair (Looks.Beards, FV.BEARDS): fine blocks on the jaw, chin and upper lip, never inside the hair
--  * scars + stubble (Looks.Scars, FV.SCARS): thin plates on a 32-grid over the face, in front of the face decals
-- Cells: X 0..15 left -> right as seen from the FRONT (screen-left = model +X), Y 0..15 bottom -> top, Z 0..15 front
-- -> back; the head cube fills 0..15 on every axis. FV.Mesh merges same-colored cells into as few boxes as it can.
local FV = {}

FV.N = 16

local function hash(a, b, c)
	local h = (a * 73856093 + b * 19349663 + c * 83492791) % 1000
	return h / 1000
end
FV.Hash = hash

-- numeric cell keys (X, Z -24..39, Y -40..87)
local function key(X, Y, Z)
	return (X + 24) + (Y + 40) * 64 + (Z + 24) * 8192
end
FV.Key = key

local function inHead(X, Y, Z)
	return X >= 0 and X <= 15 and Y >= 0 and Y <= 15 and Z >= 0 and Z <= 15
end
FV.InHead = inHead

-- ===== a cell set: put / get + bounds =====
function FV.Set()
	return { cells = {}, x0 = 99, x1 = -99, y0 = 99, y1 = -99, z0 = 99, z1 = -99 }
end
function FV.Put(s, X, Y, Z, v)
	s.cells[key(X, Y, Z)] = v
	if v then
		s.x0, s.x1 = math.min(s.x0, X), math.max(s.x1, X)
		s.y0, s.y1 = math.min(s.y0, Y), math.max(s.y1, Y)
		s.z0, s.z1 = math.min(s.z0, Z), math.max(s.z1, Z)
	end
end
function FV.Get(s, X, Y, Z)
	return s.cells[key(X, Y, Z)]
end

-- greedy box merge: emitBox(X0, X1, Y0, Y1, Z0, Z1, v) for each box of one value
function FV.Mesh(s, emitBox)
	local cells, used = s.cells, {}
	for Z = s.z0, s.z1 do
		for Y = s.y0, s.y1 do
			for X = s.x0, s.x1 do
				local k = key(X, Y, Z)
				local v = cells[k]
				if v and not used[k] then
					local xe = X
					while xe < s.x1 do
						local kk = key(xe + 1, Y, Z)
						if cells[kk] ~= v or used[kk] then
							break
						end
						xe += 1
					end
					local ye = Y
					while ye < s.y1 do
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
					while ze < s.z1 do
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
					emitBox(X, xe, Y, ye, Z, ze, v)
				end
			end
		end
	end
end

-- ===== old 8-grid hair -> fine cells =====
-- coarse(x, y, z) = the style value of that 8-grid cell (nil = empty). Every coarse cell becomes 2x2x2 fine cells;
-- a fine cell on an outer edge or corner is cut (bevel: open on 2+ sides that have hair or head behind them), the
-- lowest fine row of a hanging end is cut in some columns (strand tips), and hanging hair gets darker streaks.
function FV.FromCoarse(coarse, out)
	local memo = {}
	local function solid(x, y, z)
		if x >= 0 and x <= 7 and y >= 0 and y <= 7 and z >= 0 and z <= 7 then
			return true
		end
		local k = key(x, y, z)
		local m = memo[k]
		if m == nil then
			m = coarse(x, y, z) or false
			memo[k] = m
		end
		return m ~= false
	end
	for z = -3, 11 do
		for y = -5, 20 do
			for x = -3, 10 do
				if not (x >= 0 and x <= 7 and y >= 0 and y <= 7 and z >= 0 and z <= 7) then
					local v = coarse(x, y, z)
					if v then
						local hangEnd = y <= 7 and not solid(x, y - 1, z) and solid(x, y + 1, z)
						for dz = 0, 1 do
							for dy = 0, 1 do
								for dx = 0, 1 do
									local sx, sy, sz = dx * 2 - 1, dy * 2 - 1, dz * 2 - 1
									local open = 0
									if not solid(x + sx, y, z) and solid(x - sx, y, z) then
										open += 1
									end
									if not solid(x, y + sy, z) and solid(x, y - sy, z) then
										open += 1
									end
									if not solid(x, y, z + sz) and solid(x, y, z - sz) then
										open += 1
									end
									local X, Y, Z = x * 2 + dx, y * 2 + dy, z * 2 + dz
									local cut = open >= 2 or (hangEnd and dy == 0 and hash(X, 3, Z) < 0.45)
									if not cut and hangEnd and dy == 0 and hash(X, 5, Z) < 0.3 then
										FV.Put(out, X, Y - 1, Z, v) -- a strand point hanging one cell lower
									end
									if not cut then
										local fv = v
										if v == 1 and y <= 7 and hash(X, 0, Z) < 0.16 then
											fv = 4 -- strand streak (a whole fine column on hanging hair)
										end
										FV.Put(out, X, Y, Z, fv)
									end
								end
							end
						end
					end
				end
			end
		end
	end
	return out
end

-- an anime shine band: the top layer of plain hair in two rows across the crown turns highlight (3)
function FV.Shine(s)
	for k, v in pairs(s.cells) do
		if v == 1 then
			local X = k % 64 - 24
			local Y = (k // 64) % 128 - 40
			local Z = k // 8192 - 24
			if Y >= 16 and (Z == 4 or Z == 5) and not s.cells[key(X, Y + 1, Z)] and hash(X, 1, 2) < 0.8 then
				s.cells[k] = 3
			end
		end
	end
end

-- ===== new fine hair styles =====
-- shell(X, Y, Z, o): hair around the head. o.t = thickness on top, o.ts sides, o.tb back (cells); o.side(Z),
-- o.back(X), o.front(X) = the lowest Y the hair reaches there (front = bangs; nil = none). Corners are rounded.
local function clampN(v, a, b)
	return math.max(a, math.min(b, v))
end
local function shellDist(X, Y, Z)
	local dx = X < 0 and -X or (X > 15 and X - 15 or 0)
	local dy = Y > 15 and Y - 15 or 0
	local dz = Z < 0 and -Z or (Z > 15 and Z - 15 or 0)
	return dx, dy, dz
end
local function shell(X, Y, Z, o)
	if inHead(X, Y, Z) then
		return false
	end
	local dx, dy, dz = shellDist(X, Y, Z)
	if dx == 0 and dy == 0 and dz == 0 then
		return false -- under the head
	end
	local t
	if dy > 0 then
		t = o.t or 2
	elseif Z > 15 then
		local bottom = o.back and o.back(clampN(X, 0, 15)) or 6
		if Y < bottom then
			return false
		end
		t = o.tb or o.ts or 2
	elseif X < 0 or X > 15 then
		local bottom = o.side and o.side(Z) or 8
		if Y < bottom then
			return false
		end
		t = o.ts or 2
	else
		if not o.front then
			return false
		end
		local bottom = o.front(clampN(X, 0, 15))
		if not bottom or Y < bottom then
			return false
		end
		t = o.tf or 1
	end
	return dx * dx + dy * dy + dz * dz <= t * t + 0.6
end
-- distance from P to the segment A-B (3D)
local function segDist(px, py, pz, a, b)
	local vx, vy, vz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
	local wx, wy, wz = px - a[1], py - a[2], pz - a[3]
	local len = vx * vx + vy * vy + vz * vz
	local t = len > 0 and math.clamp((wx * vx + wy * vy + wz * vz) / len, 0, 1) or 0
	local cx, cy, cz = a[1] + vx * t - px, a[2] + vy * t - py, a[3] + vz * t - pz
	return math.sqrt(cx * cx + cy * cy + cz * cz), t
end
-- a tube along points (each { x, y, z, radius }); returns along (0..1 over the whole path) when inside, else nil
local function tube(X, Y, Z, pts)
	local px, py, pz = X + 0.5, Y + 0.5, Z + 0.5
	local n = #pts
	for i = 1, n - 1 do
		local d, t = segDist(px, py, pz, pts[i], pts[i + 1])
		local r = pts[i][4] + (pts[i + 1][4] - pts[i][4]) * t
		if d <= r then
			return (i - 1 + t) / (n - 1)
		end
	end
	return nil
end
local function ball(X, Y, Z, cx, cy, cz, r)
	local dx, dy, dz = X + 0.5 - cx, Y + 0.5 - cy, Z + 0.5 - cz
	return dx * dx + dy * dy + dz * dz <= r * r
end

-- index = Looks.Hair index. f(X, Y, Z) -> nil | 1 (Color 1) | 2 (Color 2) | 3 (highlight) | 4 (streak)
FV.HAIR = {
	-- 29 Layered Bob: jaw-length, the outer layer shorter than the inner one, choppy bangs
	[29] = function(X, Y, Z)
		local o = {
			t = 2, ts = (Y >= 3 and Y <= 10) and 3 or 2, tb = (Y >= 3 and Y <= 10) and 3 or 2, -- a rounded bell
			side = function(z)
				return z < 4 and 2 or 0
			end,
			back = function()
				return -1
			end,
			front = function(x)
				return 11 + (x % 3 == 0 and 1 or 0)
			end,
		}
		if not shell(X, Y, Z, o) then
			return nil
		end
		local dx, dy, dz = shellDist(X, Y, Z)
		local d = math.max(dx, dz)
		if dy == 0 and d >= 2 and Y < 4 then
			return nil -- outer layer stops higher: the layers show
		end
		if dy == 0 and Y <= (d >= 2 and 4 or 1) then
			return 2
		end
		return (hash(X, 0, Z) < 0.18 and dy == 0) and 4 or 1
	end,
	-- 30 Long Waves: long to the back, waves in and out down its length, face-framing locks
	[30] = function(X, Y, Z)
		local wave = (math.floor(Y / 3) % 2 == 0) and 1 or 0
		local o = {
			t = 2, ts = 1 + (Y < 8 and wave or 0), tb = 1 + (Y < 8 and wave or 0),
			side = function(z)
				return z < 3 and -4 or -8
			end,
			back = function()
				return -12
			end,
			front = function(x)
				return (x <= 3 or x >= 12) and 6 or (x <= 5 or x >= 10) and 12 or 14
			end,
		}
		if not shell(X, Y, Z, o) then
			return nil
		end
		if Y <= -6 then
			return 2
		end
		local _, dy = shellDist(X, Y, Z)
		return (dy == 0 and hash(X, 0, Z) < 0.2) and 4 or 1
	end,
	-- 31 Spiky Top: short sides, a crown of fine spikes leaning forward
	[31] = function(X, Y, Z)
		local o = { t = 1, ts = 1, tb = 1, side = function()
			return 9
		end, back = function()
			return 7
		end, front = function(x)
			return (x % 4 == 1) and 13 or 14
		end }
		if shell(X, Y, Z, o) then
			return 1
		end
		local spikes = { { 3, 3, 8 }, { 8, 2, 9 }, { 13, 3, 8 }, { 2, 8, 7 }, { 7, 7, 10 }, { 12, 8, 8 }, { 4, 13, 7 }, { 10, 12, 8 }, { 15, 12, 5 }, { 0, 3, 5 } }
		for _, s in ipairs(spikes) do
			local h = s[3]
			local dy = Y - 16
			if dy >= 0 and dy < h then
				local k = dy / h
				local w = 2.8 * (1 - k)
				local cx, cz = s[1] + 0.5, s[2] + 0.5 - dy * 0.35 -- leans toward the face
				if math.abs(X + 0.5 - cx) <= w and math.abs(Z + 0.5 - cz) <= w then
					return k > 0.66 and 2 or (k > 0.4 and 3 or 1)
				end
			end
		end
		return nil
	end,
	-- 32 Slick Back: close to the head, combed lines on top, a small flip at the back
	[32] = function(X, Y, Z)
		local o = { t = Z > 8 and 2 or 1, ts = 1, tb = 2, side = function()
			return 8
		end, back = function()
			return 3
		end }
		if shell(X, Y, Z, o) then
			if Y > 15 and X % 3 == 1 then
				return 4 -- comb grooves
			end
			return 1
		end
		if Z == 18 and Y >= 3 and Y <= 4 and X >= 1 and X <= 14 then
			return 2 -- the flip at the nape
		end
		return nil
	end,
	-- 33 Side Swept: a long fringe swept to one side over one eye
	[33] = function(X, Y, Z)
		local o = { t = 2, ts = 2, tb = 2, side = function(z)
			return z < 6 and 3 or 4
		end, back = function()
			return 2
		end, front = function(x)
			return clampN(5 + math.floor(x * 0.6), 5, 14)
		end, tf = Y >= 12 and 2 or 1 }
		if not shell(X, Y, Z, o) then
			return nil
		end
		local _, dy, dz = shellDist(X, Y, Z)
		if Z < 0 and Y <= 7 then
			return 2 -- the tips of the fringe
		end
		return (dy == 0 and dz == 0 and hash(X, 0, Z) < 0.2) and 4 or 1
	end,
	-- 34 Messy Curls: a curly mop, bumpy all over
	[34] = function(X, Y, Z)
		local o = { t = 2, ts = 2, tb = 2, side = function()
			return 4
		end, back = function()
			return 2
		end, front = function(x)
			return 11 + (x % 2)
		end, tf = 2 }
		local inShell = shell(X, Y, Z, o)
		if not inShell and not inHead(X, Y, Z) then
			-- curls: 2x2x2 blobs one layer further out
			local o2 = { t = 3, ts = 3, tb = 3, side = o.side, back = o.back, front = o.front, tf = 3 }
			if shell(X, Y, Z, o2) and hash(X // 2, Y // 2, Z // 2) < 0.5 then
				return hash(X // 2, Y // 2 + 9, Z // 2) < 0.25 and 2 or 1
			end
			return nil
		end
		if not inShell then
			return nil
		end
		return hash(X // 2, Y // 2 + 9, Z // 2) < 0.2 and 2 or 1
	end,
	-- 35 High Ponytail: pulled back tight, a tail from the crown that arcs back and falls
	[35] = function(X, Y, Z)
		local o = { t = 1, ts = 1, tb = 1, side = function()
			return 8
		end, back = function()
			return 5
		end, front = function(x)
			return (x >= 2 and x <= 13) and 14 or 15
		end }
		if shell(X, Y, Z, o) then
			return Y > 15 and X % 4 == 2 and 4 or 1
		end
		local a = tube(X, Y, Z, { { 8, 17, 13, 2.0 }, { 8, 20, 16, 2.4 }, { 8, 18, 21, 2.6 }, { 8, 11, 23, 2.2 }, { 8, 3, 22, 1.6 }, { 8, -2, 20, 0.9 } })
		if a then
			if a < 0.06 then
				return 2 -- the tie
			end
			return hash(X, 0, Z) < 0.22 and 4 or 1
		end
		return nil
	end,
	-- 36 Twin Buns: two round buns on top, wrapped at the base
	[36] = function(X, Y, Z)
		local o = { t = 2, ts = 2, tb = 2, side = function()
			return 6
		end, back = function()
			return 5
		end, front = function(x)
			return x % 4 == 0 and 11 or 12
		end }
		if shell(X, Y, Z, o) then
			return 1
		end
		for _, c in ipairs({ { 2.5, 19, 9 }, { 13.5, 19, 9 } }) do
			if ball(X, Y, Z, c[1], c[2], c[3], 3.4) then
				return (Y <= 16) and 2 or 1
			end
		end
		return nil
	end,
	-- 37 Faux Hawk: buzzed sides in Color 2, a tall ridge down the middle
	[37] = function(X, Y, Z)
		if shell(X, Y, Z, { t = 1, ts = 1, tb = 1, side = function()
			return 7
		end, back = function()
			return 5
		end }) then
			return (Y > 15 and X >= 5 and X <= 10) and 1 or 2
		end
		local dy = Y - 16
		if dy >= 0 and Z >= -1 and Z <= 14 then
			local h = 7 - math.abs(Z - 4) * 0.45
			if dy < h then
				local w = 2.6 - dy * 0.28
				if math.abs(X + 0.5 - 8) <= w then
					return dy >= h - 1.5 and 3 or 1
				end
			end
		end
		return nil
	end,
	-- 38 Hime Cut: thick blunt bangs, blunt cheek-length side locks, long straight back
	[38] = function(X, Y, Z)
		local o = { t = 2, ts = 1, tb = 2, side = function(z)
			return z <= 3 and 1 or -8
		end, back = function()
			return -12
		end, front = function()
			return 11
		end, tf = 2 }
		if not shell(X, Y, Z, o) then
			return nil
		end
		if (Z <= 3 and Y <= 2) or Y <= -10 then
			return 2 -- blunt tips
		end
		local _, dy = shellDist(X, Y, Z)
		return (dy == 0 and hash(X, 0, Z) < 0.18) and 4 or 1
	end,
	-- 39 Shaggy Bangs: choppy layers, bangs of uneven length
	[39] = function(X, Y, Z)
		local o = { t = 2, ts = 2, tb = 2, side = function(z)
			return 2 + math.floor(hash(z, 1, 2) * 4)
		end, back = function(x)
			return math.floor(hash(x, 3, 4) * 4) - 1
		end, front = function(x)
			return 8 + math.floor(hash(x, 5, 7) * 5)
		end, tf = Y >= 12 and 2 or 1 }
		if not shell(X, Y, Z, o) then
			return nil
		end
		local _, dy = shellDist(X, Y, Z)
		if dy == 0 and hash(X, 0, Z) < 0.22 then
			return 4
		end
		return 1
	end,
	-- 40 Crown Braid: a braid wrapped around the head like a crown (Color 2 = the plait shadows)
	[40] = function(X, Y, Z)
		if shell(X, Y, Z, { t = 1, ts = 1, tb = 1, side = function()
			return 6
		end, back = function()
			return 4
		end, front = function()
			return 14
		end }) then
			return 1
		end
		if Y >= 11 and Y <= 14 and not inHead(X, Y, Z) then
			local dx, _, dz = shellDist(X, Y, Z)
			local d = math.max(dx, dz)
			if d >= 1 and d <= 3 and dx * dx + dz * dz <= 9.6 then
				return ((X + Z + Y) // 2) % 2 == 0 and 2 or 1
			end
		end
		return nil
	end,
}

-- the coarse (8-grid) stand-in of a fine style: a coarse cell has hair if any of its 8 fine cells has
function FV.Coarse(fine)
	local memo = {}
	return function(x, y, z)
		local k = key(x, y, z)
		local m = memo[k]
		if m == nil then
			m = false
			for i = 0, 7 do
				local v = fine(x * 2 + i % 2, y * 2 + (i // 2) % 2, z * 2 + i // 4)
				if v then
					m = v == 2 and 2 or 1
					break
				end
			end
			memo[k] = m
		end
		return m or nil
	end
end

-- ===== facial hair =====
-- face layout on this grid (VoxelChar faceLayer boxes): the mouth line at Y 3..4 (X 6..9), eyes X 2..6 / 9..13 from
-- Y 5.4 up; the mustache row is Y 4
local function hole(X, Y)
	return X >= 6 and X <= 9 and Y >= 2 and Y <= 3
end
local function sideAt(X)
	return X == -1 or X == 16
end
-- values: 1 = beard color, 2 = darker, 3 = lighter, 5 = gold bead
local function shade(X, Y, Z, v)
	if v ~= 1 then
		return v
	end
	local h = hash(X // 2, Y // 2, Z // 2) -- (2x2 specks: fewer blocks)
	return h < 0.12 and 2 or 1
end
local function mustache(X, Y, Z, x0, x1)
	return Z == -1 and Y == 4 and X >= x0 and X <= x1
end
local function fullBeard(X, Y, Z, thick)
	if Z == -1 then
		if Y >= 0 and Y <= 3 and X >= 0 and X <= 15 and not hole(X, Y) then
			return true
		end
		if Y == 4 and (X <= 1 or X >= 14 or (X >= 5 and X <= 10)) then
			return true
		end
	end
	if Z <= -2 and Z >= -(thick or 2) and Y >= 0 and Y <= 1 and X >= 1 and X <= 14 then
		return true
	end
	if sideAt(X) and Z >= 0 and ((Y >= 0 and Y <= 4 and Z <= 10) or (Y >= 5 and Y <= 10 and Z <= 4)) then
		return true
	end
	if Y == -1 and X >= 0 and X <= 15 and Z >= -2 and Z <= 9 then
		return true
	end
	if Y == -2 and X >= 1 and X <= 14 and Z >= -2 and Z <= 6 then
		return true
	end
	if Y == -3 and X >= 3 and X <= 12 and Z >= -2 and Z <= 2 then
		return true
	end
	return false
end

-- index = Looks.Beards index (1 = none, 2 = Stubble is painted: see FV.STUBBLE)
FV.BEARDS = {
	-- 3 Pencil Mustache: one thin line with a parting in the middle
	[3] = function(X, Y, Z)
		return (mustache(X, Y, Z, 4, 11) and X ~= 7 and X ~= 8) and 1 or nil
	end,
	-- 4 Curled Mustache: full across, ends curling up and out
	[4] = function(X, Y, Z)
		if mustache(X, Y, Z, 3, 12) then
			return (X >= 6 and X <= 9) and 1 or 2
		end
		if Z == -2 and Y == 4 and X >= 5 and X <= 10 then
			return 1
		end
		if Z == -1 and ((Y == 5 and (X == 2 or X == 13)) or (Y == 6 and (X == 1 or X == 14)) or (Y == 7 and (X == 1 or X == 14))) then
			return 2
		end
		return nil
	end,
	-- 5 Bushy Mustache: thick, drooping over the corners of the mouth
	[5] = function(X, Y, Z)
		if Z >= -2 and Z <= -1 and Y >= 3 and Y <= 4 and X >= 4 and X <= 11 then
			return shade(X, Y, Z, (Y == 4 and Z == -2) and 2 or 1)
		end
		if Z == -1 and Y >= 1 and Y <= 2 and (X == 4 or X == 5 or X == 10 or X == 11) then
			return Y == 2 and 2 or 1
		end
		return nil
	end,
	-- 6 Goatee: a pointed tuft on the chin
	[6] = function(X, Y, Z)
		if Z == -1 and Y >= 0 and Y <= 2 and X >= 6 and X <= 9 then
			return shade(X, Y, Z, 1)
		end
		if Z == -2 and Y >= 0 and Y <= 1 and X >= 6 and X <= 9 then
			return 1
		end
		if Y == -1 and X >= 6 and X <= 9 and Z >= -2 and Z <= 1 then
			return 1
		end
		if (Y == -2 or Y == -3) and X >= 7 and X <= 8 and Z >= -2 and Z <= (Y == -2 and 0 or -1) then
			return Y == -3 and 2 or 1
		end
		return nil
	end,
	-- 7 Circle Beard: mustache joined to a chin beard around the mouth
	[7] = function(X, Y, Z)
		if mustache(X, Y, Z, 5, 10) then
			return 1
		end
		if Z == -1 and ((Y >= 2 and Y <= 3 and (X == 5 or X == 10)) or (Y >= 0 and Y <= 1 and X >= 5 and X <= 10)) then
			return shade(X, Y, Z, 1)
		end
		if Y == -1 and X >= 5 and X <= 10 and Z >= -1 and Z <= 2 then
			return 1
		end
		return nil
	end,
	-- 8 Full Beard
	[8] = function(X, Y, Z)
		return fullBeard(X, Y, Z) and shade(X, Y, Z, 1) or nil
	end,
	-- 9 Long Beard: the full beard falling to the chest in a taper
	[9] = function(X, Y, Z)
		if fullBeard(X, Y, Z) then
			return shade(X, Y, Z, 1)
		end
		if Y <= -4 and Y >= -11 and Z >= -2 and Z <= 0 then
			local half = 6.5 - (-Y - 3) * 0.6
			if math.abs(X + 0.5 - 8) <= half then
				return Y <= -10 and 2 or shade(X, Y, Z, 1)
			end
		end
		return nil
	end,
	-- 10 Mutton Chops: big side whiskers down to the jaw, joined by the mustache, a bare chin
	[10] = function(X, Y, Z)
		if sideAt(X) and Z >= 0 and Z <= 6 and Y >= 1 and Y <= 10 then
			return shade(X, Y, Z, 1)
		end
		if (X == -2 or X == 17) and Z >= 0 and Z <= 4 and Y >= 1 and Y <= 5 then
			return 1
		end
		if Z == -1 and Y >= 1 and Y <= 4 and (X <= 3 or X >= 12) then
			return shade(X, Y, Z, 1)
		end
		if mustache(X, Y, Z, 4, 11) then
			return 1
		end
		return nil
	end,
	-- 11 Chin Strap: a thin line along the jaw from ear to ear
	[11] = function(X, Y, Z)
		if Z == -1 and ((Y == 0 and X >= 0 and X <= 15) or (Y == 1 and (X <= 1 or X >= 14))) then
			return 1
		end
		if sideAt(X) and Z >= 0 and Z <= 9 then
			local c = Z * 0.9
			if Y >= c - 0.5 and Y <= c + 1.2 then
				return 1
			end
		end
		if Y == -1 and X >= 0 and X <= 15 and Z >= -1 and Z <= 0 then
			return 1
		end
		return nil
	end,
	-- 12 Braided Beard: chin beard ending in one long braid with a gold bead
	[12] = function(X, Y, Z)
		if mustache(X, Y, Z, 4, 11) then
			return 1
		end
		if Z == -1 and ((Y >= 2 and Y <= 3 and (X == 5 or X == 10)) or (Y >= 0 and Y <= 1 and X >= 4 and X <= 11)) then
			return shade(X, Y, Z, 1)
		end
		if Y == -1 and X >= 5 and X <= 10 and Z >= -2 and Z <= 2 then
			return 1
		end
		if Y <= -2 and Y >= -10 and X >= 7 and X <= 8 and Z >= -2 and Z <= -1 then
			if Y == -7 or Y == -8 then
				return 5
			end
			return ((Y + X + Z) % 2 == 0) and 2 or 1
		end
		if Y == -11 and X >= 6 and X <= 9 and Z == -2 then
			return 1
		end
		return nil
	end,
	-- 13 Soul Patch: a little tuft under the lip
	[13] = function(X, Y, Z)
		return (Z == -1 and Y >= 1 and Y <= 2 and X >= 7 and X <= 8) and 1 or nil
	end,
	-- 14 Dagger Beard: thin upturned mustache, a long pointed chin beard
	[14] = function(X, Y, Z)
		if mustache(X, Y, Z, 4, 11) or (Z == -1 and Y == 5 and (X == 3 or X == 12)) then
			return 1
		end
		if Z == -1 and Y >= 0 and Y <= 1 and X >= 5 and X <= 10 then
			return shade(X, Y, Z, 1)
		end
		local w = ({ [-1] = { 6, 9 }, [-2] = { 6, 9 }, [-3] = { 7, 8 }, [-4] = { 7, 8 }, [-5] = { 7, 8 } })[Y]
		if w and X >= w[1] and X <= w[2] and Z >= -2 and Z <= -1 then
			return Y <= -4 and 2 or 1
		end
		return nil
	end,
	-- 15 Wild Beard: a big untamed beard, thick and ragged
	[15] = function(X, Y, Z)
		if fullBeard(X, Y, Z, 3) then
			return shade(X, Y, Z, 1)
		end
		if Y <= -1 and Y >= -7 and Z >= -3 and Z <= 2 then
			local half = 7 - (-Y - 1) * 0.55 + (hash(X, Y, 1) - 0.5) * 2
			if math.abs(X + 0.5 - 8) <= half then
				return shade(X, Y, Z, 1)
			end
		end
		if Z == -3 and Y >= 0 and Y <= 3 and X >= 1 and X <= 14 and not hole(X, Y) and hash(X, Y, 3) < 0.6 then
			return 2
		end
		return nil
	end,
}

-- ===== painted marks on a 32-grid (scars, stubble) =====
-- cells: P 0..31 left -> right (facing the head), Q 0..31 bottom -> top. Eyes ~ (8.6 | 23.4, 15.8), mouth (16, 7.8).
local function line(out, x0, y0, x1, y1, w, v)
	local n = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
	for i = 0, n do
		local t = n > 0 and i / n or 0
		local x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
		for a = 0, w - 1 do
			local px, py = math.floor(x + 0.5), math.floor(y + 0.5)
			if math.abs(x1 - x0) >= math.abs(y1 - y0) then
				py += a
			else
				px += a
			end
			if px >= 0 and px <= 31 and py >= 0 and py <= 31 then
				local k = px + py * 32
				if out[k] ~= 2 then
					out[k] = v
				end
			end
		end
	end
end
-- stitches: short ticks across the line every `every` cells
local function stitches(out, x0, y0, x1, y1, every)
	local n = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
	local len = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
	local nx, ny = -(y1 - y0) / len, (x1 - x0) / len
	for i = every, n - every // 2, every do
		local t = i / n
		local x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
		line(out, x - nx * 1.5, y - ny * 1.5, x + nx * 2.5, y + ny * 2.5, 1, 2)
	end
end
local function mirror(out)
	local m = {}
	for k, v in pairs(out) do
		local px, py = k % 32, k // 32
		m[(31 - px) + py * 32] = v
	end
	return m
end
-- index = Looks.Scars index -> { [P + Q * 32] = 1 (scar) | 2 (dark) }
local SCAR_L = {
	[2] = function(o) -- Eye Slash: a straight cut down through the eye
		line(o, 7, 28, 11, 5, 2, 1)
	end,
	[4] = function(o) -- Cheek Cut
		line(o, 3, 11, 10, 8, 2, 1)
	end,
	[6] = function(o) -- Cross Scar on the cheek
		line(o, 3, 10, 9, 4, 2, 1)
		line(o, 3, 4, 9, 10, 2, 1)
	end,
	[8] = function(o) -- Stitched: a long cut from the brow down across the eye, sewn shut
		line(o, 4, 29, 13, 6, 2, 1)
		stitches(o, 4, 29, 13, 6, 4)
	end,
	[10] = function(o) -- Claw Marks: three parallel rakes on the cheek
		line(o, 1, 17, 4, 5, 1, 1)
		line(o, 4, 18, 7, 5, 1, 1)
		line(o, 7, 17, 10, 6, 1, 1)
	end,
}
FV.SCARS = {}
for i, fn in pairs(SCAR_L) do
	local o = {}
	fn(o)
	FV.SCARS[i] = o
	FV.SCARS[i + 1] = mirror(o) -- the (R) entry right after the (L) one
end
do
	local o = {}
	line(o, 11, 14, 20, 17, 2, 1) -- Nose Bridge
	FV.SCARS[12] = o
	o = {}
	line(o, 17, 5, 15, 0, 2, 1) -- Chin Nick
	FV.SCARS[13] = o
	o = {}
	line(o, 19, 12, 18, 5, 1, 1) -- Lip Scar
	line(o, 20, 12, 19, 5, 1, 2)
	FV.SCARS[14] = o
	o = {}
	line(o, 8, 26, 15, 24, 2, 1) -- Forehead Scar (a jagged line)
	line(o, 15, 24, 23, 26, 2, 1)
	FV.SCARS[15] = o
end

-- stubble: a shadow over the jaw (front + both sides), the lips kept clear, a soft ragged top edge
function FV.Stubble()
	local front, side = {}, {}
	for q = 0, 12 do
		for p = 0, 31 do
			local top = (p <= 5 or p >= 26) and 11 or 9
			top += (hash(p, 7, 1) < 0.4) and 1 or 0
			local dx, dy = (p + 0.5 - 16) / 6.5, (q + 0.5 - 7.8) / 3.4
			if q <= top and dx * dx + dy * dy > 1 then
				front[p + q * 32] = 1
			end
		end
	end
	-- sides: P = depth from the front (0) back, the jaw line rising toward the ear
	for q = 0, 14 do
		for p = 0, 20 do
			if q <= 4 + p * 0.45 and q >= p * 0.45 - 6 + (hash(p, q, 3) < 0.3 and 1 or 0) then
				side[p + q * 32] = 1
			end
		end
	end
	return front, side
end

-- 2D greedy rectangles of a 32-grid mark: fn(p0, p1, q0, q1, v)
function FV.Rects(cells, fn)
	local used = {}
	for q = 0, 31 do
		for p = 0, 31 do
			local k = p + q * 32
			local v = cells[k]
			if v and not used[k] then
				local pe = p
				while pe < 31 and cells[pe + 1 + q * 32] == v and not used[pe + 1 + q * 32] do
					pe += 1
				end
				local qe = q
				while qe < 31 do
					local ok = true
					for x = p, pe do
						local kk = x + (qe + 1) * 32
						if cells[kk] ~= v or used[kk] then
							ok = false
							break
						end
					end
					if not ok then
						break
					end
					qe += 1
				end
				for y = q, qe do
					for x = p, pe do
						used[x + y * 32] = true
					end
				end
				fn(p, pe, q, qe, v)
			end
		end
	end
end

return FV
