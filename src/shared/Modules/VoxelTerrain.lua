-- VoxelTerrain: island landscapes the way Veloren's world generator builds continents (studied from
-- veloren/world/src: sim/mod.rs, sim/erosion.rs, sim/util.rs, column.rs, block.rs, layer/tree.rs), scaled down to one
-- island on a stud grid. Pure Luau: no Instances, no math.noise, so Lune (tools/vterrain_preview.luau) makes exactly the
-- same island as the game. World/VoxelIsland.lua turns the result into blocks.
--
-- Pipeline (Veloren name in brackets):
--  1. island mask from warped radial noise, fading to 0 at the coast         [map_edge_factor]
--  2. uplift = mountain RANGES (spine polylines) x ridged noise + low hills  [alt_nz x chaos_nz (RidgedMulti)]
--     then histogram-equalised over the land cells                           [uniform_noise]
--  3. erosion on a coarse sim grid: priority-flood depression filling, steepest-descent receivers, drainage area,
--     implicit stream-power law + hillslope diffusion, repeated             [fill_sinks, get_drainage, erode]
--  4. rivers where drainage is large, width ~ Q^(3/8) S^(-3/16) (Manning)   [get_rivers, RiverKind::River]
--     lakes where the filled surface stands above the ground                 [get_lakes]
--  5. columns on the fine grid: bicubic sim height + detail noise, river valleys carved, cliff terraces on steep rock,
--     flat pads for towns                                                    [ColumnGen: river_dist, cliff_factor]
--  6. surface by temperature (falls with height) x humidity (+ near water), marble noise picks the shade
--                                                                            [column.rs colour blend, block.rs grass_depth]
--  7. trees / bushes / boulders on a jittered grid, kind by climate          [StructureGen2d, layer/tree.rs ForestKind]
local VT = {}

VT.Kind = { Water = 0, Grass = 1, Sand = 2, Rock = 3, Snow = 4, Dirt = 5, Pad = 6 }
local K = VT.Kind

-- ===================================================================== random + noise (deterministic everywhere)
local function lcg(seed)
	local s = (math.floor(math.abs(seed)) % 2147483646) + 1
	return function()
		s = (s * 48271) % 2147483647
		return s / 2147483647
	end
end
VT.Rng = lcg

-- integer hash -> 0..1 (StructureGen2d's RandomField)
local function hash2(seed, x, z)
	local h = bit32.bxor(seed * 374761393, x * 668265263, z * 2147483647 + 1442695041)
	h = bit32.band(h, 0xFFFFFFFF)
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = bit32.band(h * 1274126177, 0xFFFFFFFF)
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h / 4294967296
end
VT.Hash2 = hash2

-- 2D gradient (Perlin) noise with its own permutation table, about -1..1
local function makeNoise(seed)
	local rnd = lcg(seed)
	local p = {}
	for i = 0, 255 do
		p[i] = i
	end
	for i = 255, 1, -1 do
		local j = math.floor(rnd() * (i + 1))
		p[i], p[j] = p[j], p[i]
	end
	local perm = {}
	for i = 0, 511 do
		perm[i] = p[i % 256]
	end
	local gx, gy = {}, {}
	for i = 0, 15 do
		local a = (i + 0.5) / 16 * math.pi * 2
		gx[i], gy[i] = math.cos(a), math.sin(a)
	end
	return function(x, y)
		local x0, y0 = math.floor(x), math.floor(y)
		local fx, fy = x - x0, y - y0
		local xi, yi = x0 % 256, y0 % 256
		local function g(ix, iy, dx, dy)
			local h = perm[perm[ix] + iy] % 16
			return gx[h] * dx + gy[h] * dy
		end
		local n00 = g(xi, yi, fx, fy)
		local n10 = g((xi + 1) % 256, yi, fx - 1, fy)
		local n01 = g(xi, (yi + 1) % 256, fx, fy - 1)
		local n11 = g((xi + 1) % 256, (yi + 1) % 256, fx - 1, fy - 1)
		local u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
		local v = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
		local a = n00 + (n10 - n00) * u
		local b = n01 + (n11 - n01) * u
		return (a + (b - a) * v) * 1.41
	end
end
VT.Noise = makeNoise

local function fbm(n, x, y, oct, lac, gain)
	local sum, amp, freq, norm = 0, 1, 1, 0
	for _ = 1, oct do
		sum += n(x * freq, y * freq) * amp
		norm += amp
		amp *= gain
		freq *= lac
	end
	return sum / norm
end

-- Veloren chaos_nz = RidgedMulti: sharp crest lines, 0..1
local function ridged(n, x, y, oct)
	local sum, amp, freq, w, norm = 0, 1, 1, 1, 0
	for _ = 1, oct do
		local v = 1 - math.abs(n(x * freq, y * freq))
		v *= v
		v *= w
		w = math.clamp(v * 2, 0, 1)
		sum += v * amp
		norm += amp
		amp *= 0.5
		freq *= 2.1
	end
	return sum / norm
end

local function smooth(a, b, x)
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end
VT.Smooth = smooth

local function lerp(a, b, t)
	return a + (b - a) * t
end

-- distance from p to segment ab (2D) and the segment parameter
local function segDist(px, pz, ax, az, bx, bz)
	local dx, dz = bx - ax, bz - az
	local l2 = dx * dx + dz * dz
	local t = l2 > 0 and math.clamp(((px - ax) * dx + (pz - az) * dz) / l2, 0, 1) or 0
	local qx, qz = ax + dx * t - px, az + dz * t - pz
	return math.sqrt(qx * qx + qz * qz), t
end

-- ===================================================================== binary heap (priority flood)
local function heapPush(hk, hv, n, key, val)
	n += 1
	local i = n
	while i > 1 do
		local p = i // 2
		if hk[p] <= key then
			break
		end
		hk[i], hv[i] = hk[p], hv[p]
		i = p
	end
	hk[i], hv[i] = key, val
	return n
end

local function heapPop(hk, hv, n)
	local topK, topV = hk[1], hv[1]
	local lk, lv = hk[n], hv[n]
	hk[n], hv[n] = nil, nil
	n -= 1
	local i = 1
	while true do
		local c = i * 2
		if c > n then
			break
		end
		if c < n and hk[c + 1] < hk[c] then
			c += 1
		end
		if hk[c] >= lk then
			break
		end
		hk[i], hv[i] = hk[c], hv[c]
		i = c
	end
	if n >= 1 then
		hk[i], hv[i] = lk, lv
	end
	return topK, topV, n
end

-- ===================================================================== defaults
VT.Defaults = {
	seed = 1,
	radius = 300, -- studs from the centre to the average coast
	margin = 70, -- sea around the coast inside the grid
	cell = 6, -- column size (studs); 6 = about 9k parts for a 375-stud island (4 = 13k)
	step = 2, -- height step (studs)
	simCell = 12, -- erosion grid cell (studs)
	peak = 120, -- highest ground above the sea (studs)
	seaY = 0,
	floorY = -24, -- lowest block drawn under the sea
	ranges = nil, -- { { points = {{x, z}, ...}, width = studs, height = 0..1 } }; nil = made from the seed
	nRanges = 2,
	pads = nil, -- { { x, z, r, h, blend } } flat ground for towns / docks (h = studs above the sea)
	padAt = nil, -- function(x, z) -> y, dist, blend: flat ground from a field (World/VoxelBase: under the island's buildings)
	padGrass = false, -- pads drawn as plain grass (true) or the pale town-ground colour
	shape = nil, -- function(x, z) -> s (> 0 = land, ~0.3 inland): replaces the warped radial coast (island outline)
	temp = 0.6, -- 0 cold .. 1 hot at sea level
	sharp = 1.7, -- height curve after erosion (> 1 = flat lowlands + steep ranges)
	lapse = 0.55, -- temperature lost from the sea to the highest peak (Veloren: temp falls with altitude)
	humid = 0.55, -- 0 dry .. 1 wet
	erosion = 40, -- sim iterations
	riverArea = 26, -- sim cells draining into a cell before it is a river
	trees = 1, -- density multiplier
	yield = nil, -- function() called every so often (task.wait in game)
	-- 0.1.336 sand ramps (owner): { floorY = studs (the game's sea floor), beach = steps above the sea a ramp may climb
	-- to in front of tall land, extra = studs of sea added round the column grid (a multiple of `cell`: the column
	-- lattice does not move, so the island itself is unchanged) }; nil = off
	ramp = nil,
}

-- ===================================================================== 1-2 mask + uplift
local function autoRanges(o, rnd)
	local list = {}
	local R = o.radius
	for i = 1, o.nRanges do
		-- a spine crossing the island off-centre, bent a few times
		local a = rnd() * math.pi * 2
		local off = (rnd() - 0.5) * R * 0.7
		local nx, nz = -math.sin(a), math.cos(a)
		local len = R * (1.1 + rnd() * 0.5)
		local pts = {}
		local segs = 5
		for s = 0, segs do
			local t = s / segs - 0.5
			local bend = (rnd() - 0.5) * R * 0.28
			table.insert(pts, {
				math.cos(a) * len * t + nx * (off + bend),
				math.sin(a) * len * t + nz * (off + bend),
			})
		end
		table.insert(list, { points = pts, width = R * (0.13 + rnd() * 0.07), height = i == 1 and 1 or 0.55 + rnd() * 0.35 })
	end
	return list
end

local function rangeAt(ranges, x, z)
	local best, bestH = 0, 0
	for _, r in ipairs(ranges) do
		local pts = r.points
		for i = 1, #pts - 1 do
			local d, t = segDist(x, z, pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2])
			-- the spine's ends taper so a range has a highest middle
			local along = ((i - 1) + t) / (#pts - 1)
			local taper = 1 - math.abs(along - 0.5) * 1.1
			local v = math.exp(-(d / r.width) ^ 2) * r.height * math.clamp(taper, 0.2, 1)
			if v > best then
				best, bestH = v, r.height
			end
		end
	end
	return best, bestH
end

-- ===================================================================== generate
function VT.Generate(opts)
	local o = table.clone(VT.Defaults)
	for k, v in pairs(opts or {}) do
		o[k] = v
	end
	local yield = o.yield or function() end
	local rnd = lcg(o.seed * 7919 + 13)
	local nShape = makeNoise(o.seed + 1)
	local nAlt = makeNoise(o.seed + 2)
	local nChaos = makeNoise(o.seed + 3)
	local nTemp = makeNoise(o.seed + 4)
	local nHumid = makeNoise(o.seed + 5)
	local nMarble = makeNoise(o.seed + 6)
	local nDetail = makeNoise(o.seed + 7)
	local nCliff = makeNoise(o.seed + 8)
	local R, peak = o.radius, o.peak
	local ranges = o.ranges or autoRanges(o, rnd)
	local half = R + o.margin

	-- shape: warped distance from the centre; > 0 = land
	local function shapeAt(x, z)
		if o.shape then
			return o.shape(x, z)
		end
		local d = math.sqrt(x * x + z * z) / R
		local w = fbm(nShape, x / R * 1.6 + 11.3, z / R * 1.6 - 4.7, 4, 2, 0.5)
		return 1 - d + w * 0.32
	end

	-- ---------------- sim grid
	local sc = o.simCell
	local SN = math.ceil(half * 2 / sc) + 1
	local sx0 = -(SN - 1) * sc / 2
	local SCOUNT = SN * SN
	local edge = table.create(SCOUNT, 0) -- 0 sea .. 1 inland
	local uplift = table.create(SCOUNT, 0)
	local h = table.create(SCOUNT, 0)
	local rain = table.create(SCOUNT, 1)
	local land = {}
	for j = 0, SN - 1 do
		for i = 0, SN - 1 do
			local idx = j * SN + i + 1
			local x, z = sx0 + i * sc, sx0 + j * sc
			local s = shapeAt(x, z)
			local e = (i == 0 or j == 0 or i == SN - 1 or j == SN - 1) and 0 or smooth(0, 0.3, s)
			edge[idx] = e
			if e > 0 then
				table.insert(land, idx)
				local spine = rangeAt(ranges, x, z)
				local hills = fbm(nAlt, x / 260, z / 260, 5, 2, 0.5) * 0.5 + 0.5
				local rd = ridged(nChaos, x / (R * 0.45), z / (R * 0.45), 5)
				-- Veloren: alt = alt_base + alt_main x chaos^1.2 (mountains only where it is chaotic)
				local chaos = 0.15 + spine * 0.85
				local v = e * (0.06 + 0.22 * hills + spine * (0.4 + 0.6 * rd) * chaos ^ 0.6)
				uplift[idx] = v
				h[idx] = v * peak
				rain[idx] = 0.6 + 0.8 * (fbm(nHumid, x / 400, z / 400, 3, 2, 0.5) * 0.5 + 0.5)
			else
				h[idx] = o.floorY * (1 - e)
			end
		end
	end
	-- uniform_noise: rank the land cells, uplift = rank^2 (Veloren squares the equalised height for its uplift)
	table.sort(land, function(a, b)
		if uplift[a] == uplift[b] then
			return a < b
		end
		return uplift[a] < uplift[b]
	end)
	local nLand = #land
	for r, idx in ipairs(land) do
		local u = r / nLand
		uplift[idx] = (u * u) * edge[idx]
	end
	yield()

	-- ---------------- erosion
	local DI = { -1, 1, 0, 0, -1, 1, -1, 1 }
	local DJ = { 0, 0, -1, 1, -1, -1, 1, 1 }
	local DD = { 1, 1, 1, 1, 1.4142, 1.4142, 1.4142, 1.4142 }
	local filled = table.create(SCOUNT, 0)
	local rcv = table.create(SCOUNT, 0)
	local rdist = table.create(SCOUNT, 1)
	local area = table.create(SCOUNT, 0)
	local order = table.create(SCOUNT, 0)
	local isSea = table.create(SCOUNT, false)
	for idx = 1, SCOUNT do
		isSea[idx] = edge[idx] <= 0
	end

	local function flood()
		-- priority flood (Barnes 2014) from every sea cell; pop order = outlets first, a valid processing order
		local hk, hv, n = {}, {}, 0
		local seen = table.create(SCOUNT, false)
		for idx = 1, SCOUNT do
			if isSea[idx] then
				filled[idx] = h[idx]
				n = heapPush(hk, hv, n, h[idx], idx)
				seen[idx] = true
			end
		end
		local count = 0
		while n > 0 do
			local key, idx
			key, idx, n = heapPop(hk, hv, n)
			count += 1
			order[count] = idx
			local i, j = (idx - 1) % SN, (idx - 1) // SN
			for d = 1, 8 do
				local ni, nj = i + DI[d], j + DJ[d]
				if ni >= 0 and nj >= 0 and ni < SN and nj < SN then
					local nidx = nj * SN + ni + 1
					if not seen[nidx] then
						seen[nidx] = true
						local f = math.max(h[nidx], key + 1e-3)
						filled[nidx] = f
						n = heapPush(hk, hv, n, f, nidx)
					end
				end
			end
		end
		-- receivers: steepest descent on the filled surface
		for idx = 1, SCOUNT do
			rcv[idx] = 0
			if not isSea[idx] then
				local i, j = (idx - 1) % SN, (idx - 1) // SN
				local best, bestS, bestD = 0, 0, 1
				for d = 1, 8 do
					local ni, nj = i + DI[d], j + DJ[d]
					if ni >= 0 and nj >= 0 and ni < SN and nj < SN then
						local nidx = nj * SN + ni + 1
						local s = (filled[idx] - filled[nidx]) / DD[d]
						if s > bestS then
							best, bestS, bestD = nidx, s, DD[d]
						end
					end
				end
				rcv[idx], rdist[idx] = best, bestD * sc
			end
		end
		-- drainage area (cells x rain), from the top down
		for idx = 1, SCOUNT do
			area[idx] = rain[idx]
		end
		for k = SCOUNT, 1, -1 do
			local idx = order[k]
			local r = rcv[idx]
			if r > 0 then
				area[r] += area[idx]
			end
		end
	end

	-- implicit stream power (Braun & Willett 2013): h_i = (h_i + dt U + F h_r) / (1 + F), F = K dt A^m / dx
	local Kf, m, dt = 0.0045, 0.45, 1
	local Ku = peak * 0.018
	local kd = 0.08
	local tmp = table.create(SCOUNT, 0)
	for it = 1, o.erosion do
		flood()
		for k = 1, SCOUNT do
			local idx = order[k]
			if not isSea[idx] then
				local r = rcv[idx]
				local base = filled[idx] + dt * Ku * uplift[idx]
				if r > 0 then
					local F = Kf * dt * area[idx] ^ m / (rdist[idx] / sc)
					h[idx] = (base + F * h[r]) / (1 + F)
				else
					h[idx] = base
				end
			end
		end
		-- hillslope diffusion (rounds the crests a little; Veloren kd)
		for idx = 1, SCOUNT do
			tmp[idx] = h[idx]
		end
		for j = 1, SN - 2 do
			for i = 1, SN - 2 do
				local idx = j * SN + i + 1
				if not isSea[idx] then
					local lap = tmp[idx - 1] + tmp[idx + 1] + tmp[idx - SN] + tmp[idx + SN] - 4 * tmp[idx]
					h[idx] = tmp[idx] + kd * lap * 0.25
				end
			end
		end
		if it % 4 == 0 then
			yield()
		end
	end
	-- normalise: the coast sits at +1 above the sea, the highest cell at `peak`
	local hmax = 0
	for _, idx in ipairs(land) do
		hmax = math.max(hmax, h[idx])
	end
	for idx = 1, SCOUNT do
		if not isSea[idx] then
			-- Veloren raises alt_main to a power (^1.35): flatter lowlands, sharper ranges
			local v = (math.max(h[idx], 0) / math.max(hmax, 1e-3)) ^ o.sharp
			-- coastal shelf: land falls under the sea where the mask fades out
			-- the shore climbs from +2 to +7 over the coastal band so the lowlands stay clear of the waves (Waves.Amp 3)
			local shore = o.seaY + 2 + 5 * smooth(0.15, 0.5, edge[idx])
			h[idx] = lerp(o.seaY - 6, shore + v * (peak - (shore - o.seaY)), smooth(0, 0.18, edge[idx]))
		end
	end
	flood() -- final drainage + lakes on the normalised surface
	yield()

	-- ---------------- rivers + lakes (sim grid)
	local riverSegs = {} -- { ax, az, bx, bz, w, wa, wb } in studs
	local cellSegs = {} -- sim idx -> list of segment indices (for lookups)
	local function addCellSeg(idx, s)
		local l = cellSegs[idx]
		if not l then
			l = {}
			cellSegs[idx] = l
		end
		table.insert(l, s)
	end
	-- every sim cell has one river node jittered off its centre: chains of nodes meander instead of following the
	-- 8 grid directions (Veloren draws rivers as splines through its chunk graph)
	local seedR = o.seed * 17 + 3
	local function node(i, j)
		return sx0 + i * sc + (hash2(seedR, i, j) - 0.5) * sc * 0.8, sx0 + j * sc + (hash2(seedR + 1, i, j) - 0.5) * sc * 0.8
	end
	local maxArea = 1
	for _, idx in ipairs(land) do
		maxArea = math.max(maxArea, area[idx])
	end
	for _, idx in ipairs(land) do
		local r = rcv[idx]
		if r > 0 and area[idx] >= o.riverArea and filled[idx] > o.seaY + 0.5 then
			local i, j = (idx - 1) % SN, (idx - 1) // SN
			local ri, rj = (r - 1) % SN, (r - 1) // SN
			local slope = math.max((filled[idx] - filled[r]) / rdist[idx], 0.004)
			-- Manning: width ~ Q^(3/8) S^(-3/16)
			local q = area[idx] / o.riverArea
			local w = math.clamp(3.2 * q ^ 0.375 * slope ^ -0.1875 * 0.55, 4, 26)
			local ax, az = node(i, j)
			local bx, bz = node(ri, rj)
			local seg = { ax, az, bx, bz, w, filled[idx], math.max(filled[r], o.seaY) }
			table.insert(riverSegs, seg)
			local s = #riverSegs
			-- register the segment in the cells around both ends (lookup radius = 2 sim cells)
			for dj = -2, 2 do
				for di = -2, 2 do
					for _, c in ipairs({ { i, j }, { ri, rj } }) do
						local ni, nj = c[1] + di, c[2] + dj
						if ni >= 0 and nj >= 0 and ni < SN and nj < SN then
							addCellSeg(nj * SN + ni + 1, s)
						end
					end
				end
			end
		end
	end
	local lakeDepth = table.create(SCOUNT, 0)
	for _, idx in ipairs(land) do
		local d = filled[idx] - h[idx]
		if d > 1.2 and filled[idx] > o.seaY + 1 then
			lakeDepth[idx] = d
		end
	end

	-- bicubic (Catmull-Rom) sample of a sim field
	local function simAt(field, x, z)
		local fx, fz = (x - sx0) / sc, (z - sx0) / sc
		local i0, j0 = math.floor(fx), math.floor(fz)
		local tx, tz = fx - i0, fz - j0
		local function at(i, j)
			i = math.clamp(i, 0, SN - 1)
			j = math.clamp(j, 0, SN - 1)
			return field[j * SN + i + 1]
		end
		local function cr(p0, p1, p2, p3, t)
			return p1 + 0.5 * t * (p2 - p0 + t * (2 * p0 - 5 * p1 + 4 * p2 - p3 + t * (3 * (p1 - p2) + p3 - p0)))
		end
		local rows = {}
		for dj = -1, 2 do
			rows[dj + 2] = cr(at(i0 - 1, j0 + dj), at(i0, j0 + dj), at(i0 + 1, j0 + dj), at(i0 + 2, j0 + dj), tx)
		end
		return cr(rows[1], rows[2], rows[3], rows[4], tz)
	end
	local function simLinear(field, x, z)
		local fx, fz = (x - sx0) / sc, (z - sx0) / sc
		local i0, j0 = math.floor(fx), math.floor(fz)
		local tx, tz = fx - i0, fz - j0
		local function at(i, j)
			i = math.clamp(i, 0, SN - 1)
			j = math.clamp(j, 0, SN - 1)
			return field[j * SN + i + 1]
		end
		return lerp(lerp(at(i0, j0), at(i0 + 1, j0), tx), lerp(at(i0, j0 + 1), at(i0 + 1, j0 + 1), tx), tz)
	end
	local function simIdx(x, z)
		local i = math.clamp(math.floor((x - sx0) / sc + 0.5), 0, SN - 1)
		local j = math.clamp(math.floor((z - sx0) / sc + 0.5), 0, SN - 1)
		return j * SN + i + 1
	end

	-- ---------------- columns
	local cell, step = o.cell, o.step
	-- (sand ramps: a wider ring of sea columns; extra is a multiple of cell, so x0 moves by whole cells and every
	-- column keeps its spot. The sim grid and the prop grid keep `half`.)
	local rampExtra = o.ramp and math.floor((o.ramp.extra or 0) / cell + 0.5) * cell or 0
	local N = math.ceil(half * 2 / cell) + 2 * (rampExtra // cell)
	local x0 = -N * cell / 2 + cell / 2 -- centre of column 0
	local COUNT = N * N
	local H = table.create(COUNT, 0) -- surface height in steps (top of the column = H * step + seaY)
	local KIND = table.create(COUNT, 0)
	local SHADE = table.create(COUNT, 1) -- 1..3
	local WATER = {} -- idx -> water surface height in steps (rivers / lakes); nil = dry
	local CLIFF = table.create(COUNT, 0)
	local PAD = {}
	local pads = o.pads or {}
	local raw = table.create(COUNT, 0)
	local COAST = table.create(COUNT, 0) -- island mask at the column (0 sea .. 1 inland)
	local wet = table.create(COUNT, 0)
	for j = 0, N - 1 do
		for i = 0, N - 1 do
			local idx = j * N + i + 1
			local x, z = x0 + i * cell, x0 + j * cell
			local e = simLinear(edge, x, z)
			local y = simAt(h, x, z)
			local landK = smooth(o.seaY - 2, o.seaY + 6, y)
			-- detail: broad bumps everywhere + ridged crags where it is high
			local hi = math.clamp((y - o.seaY) / peak, 0, 1)
			y += fbm(nDetail, x / 70, z / 70, 2, 2, 0.5) * (1 + 3 * hi) * landK
			y += (ridged(nDetail, x / 30 + 7.7, z / 30 - 2.1, 3) - 0.35) * 14 * hi * hi
			-- cliffs (column.rs cliff_factor): terraces with steep risers on rocky steep ground
			local gx = simLinear(h, x + sc * 0.5, z) - simLinear(h, x - sc * 0.5, z)
			local gz = simLinear(h, x, z + sc * 0.5) - simLinear(h, x, z - sc * 0.5)
			local grad = math.sqrt(gx * gx + gz * gz) / sc
			local rocky = fbm(nCliff, x / 120, z / 120, 3, 2, 0.5) * 0.5 + 0.5
			local cliffy = smooth(0.5, 1.0, grad) * smooth(0.45, 0.7, rocky) * landK
			if cliffy > 0 and y > o.seaY + 3 then
				local T = 10 + rocky * 10
				local t = (y - o.seaY + fbm(nCliff, x / 60, z / 60, 2, 2, 0.5) * 4) / T
				local kf = math.floor(t)
				local f = t - kf
				local stepped = (kf + smooth(0.72, 0.98, f)) * T + o.seaY
				y = lerp(y, stepped, cliffy)
				CLIFF[idx] = cliffy
			end
			-- rivers: carve the valley and the bed (column.rs river_dist)
			local waterY
			local si = simIdx(x, z)
			local segs = cellSegs[si]
			if segs then
				local bestD, bestS, bestT = math.huge, nil, 0
				for _, s in ipairs(segs) do
					local sg = riverSegs[s]
					local d, t = segDist(x, z, sg[1], sg[2], sg[3], sg[4])
					d -= sg[5] * 0.5
					if d < bestD then
						bestD, bestS, bestT = d, sg, t
					end
				end
				if bestS then
					local w = bestS[5]
					local wl = lerp(bestS[6], bestS[7], bestT)
					local bank = 6 + w * 0.8
					if bestD < 0 then
						-- in the channel: bed under the water line
						local depth = 1.5 + w * 0.12
						local c = math.clamp(-bestD / (w * 0.5), 0, 1)
						y = math.min(y, wl - depth * (0.4 + 0.6 * c))
						waterY = wl
					elseif bestD < bank then
						-- banks fall toward the river (valley walls)
						local k = smooth(0, bank, bestD)
						y = math.min(y, lerp(wl + 0.6, y, k ^ 0.8))
					end
					wet[idx] = 1 - smooth(0, bank * 2.5, math.max(bestD, 0))
				end
			end
			local ld = simLinear(lakeDepth, x, z)
			if ld > 0.8 then
				local surf = simLinear(filled, x, z)
				y = math.min(y, surf - ld * 0.6)
				waterY = math.max(waterY or -math.huge, surf)
				wet[idx] = 1
			end
			-- flat pads for towns / docks
			if o.padAt then
				local py, pd, pb = o.padAt(x, z)
				if py and pd < pb then
					local k = smooth(0, pb, pd)
					y = lerp(py, y, k)
					if pd <= 0 then
						PAD[idx] = true
						waterY = nil
					elseif waterY and waterY < y + 0.5 then
						waterY = nil -- a river running into raised ground ends there
					end
				end
			end
			for _, p in ipairs(pads) do
				local d = math.sqrt((x - p.x) ^ 2 + (z - p.z) ^ 2)
				local blend = p.blend or 30
				if d < p.r + blend then
					local k = smooth(p.r, p.r + blend, d)
					y = lerp(o.seaY + p.h, y, k)
					if k < 0.02 then
						PAD[idx] = true
						waterY = nil
					end
				end
			end
			raw[idx] = y
			COAST[idx] = e
			local hq = math.floor((y - o.seaY) / step + 0.5)
			if hq < 0 then
				hq = math.floor(hq / 2) * 2 -- the shelf under the sea goes down in double steps (fewer blocks)
			end
			H[idx] = hq
			if waterY then
				local wq = math.floor((waterY - o.seaY) / step + 0.5)
				if wq > hq and wq > 0 then
					WATER[idx] = wq
				end
			end
			if e <= 0 and hq < 0 then
				-- open sea: drawn only near the coast
				H[idx] = math.max(hq, math.floor((o.floorY - o.seaY) / step))
			end
		end
		if j % 24 == 0 then
			yield()
		end
	end

	-- ---------------- sand ramps (0.1.336, owner: "a sand slope under every island so people in the water can climb
	-- out, and ships slow down on it instead of running up onto the island")
	-- Every sea column becomes part of one slope that climbs one step per column (2 studs over 6 in game: the auto
	-- step-up walks it, a sinking fruit user too) from the game's sea floor up to the coast. In front of tall land the
	-- slope keeps climbing above the sea, up to `beach` steps, so a swimmer walks out onto sand instead of a wall.
	-- R = max over land columns of (min(beach, land height) - distance in columns), a max-plus chamfer (4-neighbours 1,
	-- diagonals 1.5) in two raster passes: two 4-neighbours never differ by more than one step.
	local RAMP = {}
	local rampFloorQ = nil
	local riverStats = nil
	if o.ramp then
		rampFloorQ = math.floor((o.ramp.floorY - o.seaY) / step)
		local beach = o.ramp.beach or 3
		local NEG = -1e9
		local D1, D2 = 1, 1.5
		-- R[idx] = max over sources of (value - chamfer distance)
		local function chamfer(R)
			local function pull(idx, n, d)
				local v = R[n] - d
				if v > R[idx] then
					R[idx] = v
				end
			end
			for j = 0, N - 1 do
				for i = 0, N - 1 do
					local idx = j * N + i + 1
					if i > 0 then pull(idx, idx - 1, D1) end
					if j > 0 then
						pull(idx, idx - N, D1)
						if i > 0 then pull(idx, idx - N - 1, D2) end
						if i < N - 1 then pull(idx, idx - N + 1, D2) end
					end
				end
			end
			for j = N - 1, 0, -1 do
				for i = N - 1, 0, -1 do
					local idx = j * N + i + 1
					if i < N - 1 then pull(idx, idx + 1, D1) end
					if j < N - 1 then
						pull(idx, idx + N, D1)
						if i < N - 1 then pull(idx, idx + N + 1, D2) end
						if i > 0 then pull(idx, idx + N - 1, D2) end
					end
				end
			end
		end
		-- 0.1.338 (S2 QA: a 4-stud sand-to-grass step behind the Daybreak beach, a 2-step pit at a cliff foot): the low
		-- coastal land fills up the same way, up to `land` steps, so the walk from the water goes on one step at a time
		-- (raised only: never a pad or a river: the ground blending into a pad may rise (the pit at the Daybreak cliff foot was one); only in the coastal band COAST < 0.7)
		local landCap = o.ramp.land or 6
		local L = table.create(COUNT, NEG)
		for idx = 1, COUNT do
			if H[idx] >= 0 and not WATER[idx] then
				L[idx] = math.min(landCap, H[idx])
			end
		end
		chamfer(L)
		for idx = 1, COUNT do
			local h = H[idx]
			if h >= 0 and h < landCap and not WATER[idx] and not PAD[idx] and COAST[idx] < 0.7 then
				local v = math.floor(L[idx])
				if v > h then
					H[idx] = v
				end
			end
		end
		-- 0.1.341 (owner: "make the stream banks 2-stud steps too ... sloping down"): the ground beside rivers and lakes
		-- slopes down to the water one step per column (lowered only, never a pad): U = min over water columns of
		-- (surface - 1 + distance), so a bank column next to the water sits at the water surface. Under the water the
		-- bed slopes down from the bank the same way (raised only: the middle keeps its depth), so the first water
		-- column is one step (2 studs) deep. map.riverStats = columns lowered / beds raised, for the build log.
		local lowered, raisedBeds, maxCut = 0, 0, 0
		if o.ramp.banks ~= false then
			local V = table.create(COUNT, NEG)
			for idx, wq in pairs(WATER) do
				V[idx] = -(wq - 1)
			end
			chamfer(V)
			for idx = 1, COUNT do
				local h = H[idx]
				if not WATER[idx] and not PAD[idx] and h >= 0 and V[idx] > NEG / 2 then
					local u = math.floor(-V[idx] + 1e-6)
					if h > u then
						maxCut = math.max(maxCut, h - u)
						H[idx] = u
						lowered += 1
					end
				end
			end
			-- bed: max-plus distance from dry columns (their height, never above the surface - 1)
			local B = table.create(COUNT, NEG)
			for idx = 1, COUNT do
				if not WATER[idx] and not PAD[idx] and H[idx] >= 0 then
					B[idx] = H[idx]
				end
			end
			chamfer(B)
			for idx, wq in pairs(WATER) do
				local v = math.min(math.floor(B[idx]), wq - 1)
				if v > H[idx] then
					H[idx] = v
					raisedBeds += 1
				end
			end
			-- 0.1.346: where a stream runs out over lower ground (its mouth on a beach) the dry side sat 2+ steps under
			-- the bed: dry non-pad ground rises to the bed - 1 step per column (raised only; never above the bank cap)
			local Q = table.create(COUNT, NEG)
			for idx in pairs(WATER) do
				Q[idx] = H[idx]
			end
			chamfer(Q)
			for idx = 1, COUNT do
				local h = H[idx]
				if not WATER[idx] and not PAD[idx] and h >= 0 then
					local v = math.floor(Q[idx])
					if v > h then
						H[idx] = v
						raisedBeds += 1
					end
				end
			end
		end
		riverStats = { lowered = lowered, beds = raisedBeds, maxCut = maxCut }
		-- the sea: one slope from the sea floor up to the coast (and up to `beach` steps in front of tall land)
		local R = table.create(COUNT, NEG)
		for idx = 1, COUNT do
			-- 0.1.346: a stream bed above the sea counts too (the ramp climbs to a river mouth instead of a 2-step lip)
			if H[idx] >= 0 then
				R[idx] = math.min(beach, H[idx])
			end
		end
		chamfer(R)
		for idx = 1, COUNT do
			if H[idx] < 0 and not WATER[idx] and not PAD[idx] then
				H[idx] = math.max(math.floor(R[idx]), rampFloorQ)
				RAMP[idx] = true
			end
		end
		yield()
	end

	-- ---------------- surface (temperature x humidity, marble shade)
	local function hAt(i, j)
		if i < 0 or j < 0 or i >= N or j >= N then
			return math.floor((o.floorY - o.seaY) / step)
		end
		return H[j * N + i + 1]
	end
	for j = 0, N - 1 do
		for i = 0, N - 1 do
			local idx = j * N + i + 1
			local x, z = x0 + i * cell, x0 + j * cell
			local hq = H[idx]
			local y = hq * step
			local drop = 0
			for d = 1, 4 do
				drop = math.max(drop, hq - hAt(i + DI[d], j + DJ[d]))
			end
			-- broad patches (not per-column speckle) so equal blocks merge into big rectangles
			local marble = fbm(nMarble, x / 110, z / 110, 2, 2, 0.5) * 0.5 + 0.5
			local temp = o.temp - (y / peak) * o.lapse + fbm(nTemp, x / 300, z / 300, 3, 2, 0.5) * 0.12
			local humid = o.humid + fbm(nHumid, x / 220, z / 220, 4, 2, 0.5) * 0.3 + wet[idx] * 0.3
			local kind
			if PAD[idx] then
				kind = o.padGrass and K.Grass or K.Pad
			elseif WATER[idx] then
				kind = K.Water
			elseif RAMP[idx] or (y <= 2 or y <= 6 and COAST[idx] < 0.45) and drop <= 2 then
				-- beach and sea floor (only along the coast, not every low meadow); the sand ramps (never a pad or
				-- river column) are sand all the way
				kind = K.Sand
			elseif temp < 0.06 and drop <= 3 then
				kind = K.Snow
			elseif drop >= 3 or (CLIFF[idx] > 0.55 or y > peak * 0.55) and drop >= 2 then
				kind = K.Rock
			elseif humid < 0.25 then
				kind = temp > 0.55 and K.Sand or K.Dirt
			else
				kind = K.Grass
			end
			KIND[idx] = kind
			-- shade 1..3: Veloren lerps warm/cold/wet grass by marble noise; we keep 3 steps so blocks merge
			local s = marble + (humid - 0.5) * 0.4
			SHADE[idx] = s < 0.4 and 1 or (s < 0.62 and 2 or 3)
			if RAMP[idx] and hq < 0 then
				SHADE[idx] = 2 -- one shade under the sea: the ramp's rings merge into fewer, longer blocks
			end
		end
	end
	yield()

	-- ---------------- trees, bushes, boulders (StructureGen2d: one jittered spot per grid cell)
	local props = {}
	local FREQ, SPREAD = 14, 10
	local seedT = o.seed * 31 + 5
	local gN = math.ceil(half * 2 / FREQ)
	for gj = 0, gN - 1 do
		for gi = 0, gN - 1 do
			local x = -half + gi * FREQ + FREQ / 2 + (hash2(seedT, gi, gj) - 0.5) * SPREAD
			local z = -half + gj * FREQ + FREQ / 2 + (hash2(seedT + 1, gi, gj) - 0.5) * SPREAD
			local i = math.floor((x - x0) / cell + 0.5)
			local j = math.floor((z - x0) / cell + 0.5)
			if i >= 1 and j >= 1 and i < N - 1 and j < N - 1 then
				local idx = j * N + i + 1
				local kind = KIND[idx]
				local hq = H[idx]
				local flat = not PAD[idx] and not RAMP[idx] -- nothing grows on town ground (or on the sand ramps: the props stay where they were)
				for d = 1, 8 do
					if math.abs(hAt(i + DI[d], j + DJ[d]) - hq) > 1 then
						flat = false
					end
				end
				local y = hq * step
				local temp = o.temp - (y / peak) * o.lapse
				local humid = o.humid + fbm(nHumid, x / 220, z / 220, 4, 2, 0.5) * 0.3 + wet[idx] * 0.3
				local roll = hash2(seedT + 2, gi, gj)
				-- forest belts: density follows humidity + a forest noise (Veloren tree_density)
				local forest = fbm(nAlt, x / 140 + 40, z / 140 - 40, 3, 2, 0.5) * 0.5 + 0.5
				local density = math.clamp((humid - 0.2) * 1.2, 0, 1) * smooth(0.3, 0.65, forest) * o.trees
				local at = { x = x, z = z, y = y + o.seaY, size = 0.8 + hash2(seedT + 3, gi, gj) * 0.6 }
				if kind == K.Grass and flat and roll < density then
					at.kind = temp < 0.3 and "Pine" or (y < 14 and temp > 0.5 and "Palm" or "Broad")
					table.insert(props, at)
				elseif kind == K.Sand and flat and y >= 2 and y < 12 and temp > 0.45 and roll < 0.12 * o.trees then
					at.kind = "Palm"
					table.insert(props, at)
				elseif kind == K.Grass and roll > 0.93 and not PAD[idx] then
					at.kind = "Bush"
					table.insert(props, at)
				elseif kind == K.Rock and roll > 0.9 and flat then
					at.kind = "Boulder"
					table.insert(props, at)
				end
			end
		end
	end

	return {
		opts = o,
		N = N,
		cell = cell,
		step = step,
		x0 = x0, -- centre of column 0 (local studs, island centre = 0, 0)
		H = H,
		KIND = KIND,
		SHADE = SHADE,
		WATER = WATER,
		CLIFF = CLIFF,
		RAMP = RAMP, -- columns of the sand ramps (0.1.336)
		rampFloorQ = rampFloorQ, -- ramp columns at or under this step are left to the game's sea floor
		riverStats = riverStats, -- 0.1.341: { lowered, beds, maxCut } of the river bank pass
		props = props,
		ranges = ranges,
		rivers = riverSegs,
		sim = { N = SN, x0 = sx0, cell = sc, h = h, area = area, filled = filled },
	}
end

-- height (studs above the sea) of the ground at local x, z (nil outside the grid)
function VT.HeightAt(map, x, z)
	local i = math.floor((x - map.x0) / map.cell + 0.5)
	local j = math.floor((z - map.x0) / map.cell + 0.5)
	if i < 0 or j < 0 or i >= map.N or j >= map.N then
		return nil
	end
	return map.H[j * map.N + i + 1] * map.step
end

-- ===================================================================== palette (stylised, our own colours)
VT.Palette = {
	[K.Grass] = { { 92, 156, 72 }, { 112, 170, 78 }, { 136, 178, 84 } },
	[K.Sand] = { { 222, 204, 150 }, { 230, 212, 160 }, { 236, 222, 172 } },
	[K.Rock] = { { 128, 120, 112 }, { 142, 134, 124 }, { 156, 148, 136 } },
	[K.Snow] = { { 226, 232, 240 }, { 236, 240, 246 }, { 246, 248, 252 } },
	[K.Dirt] = { { 140, 108, 76 }, { 152, 118, 84 }, { 164, 130, 92 } },
	[K.Pad] = { { 156, 168, 96 }, { 156, 168, 96 }, { 156, 168, 96 } },
	[K.Water] = { { 120, 140, 110 }, { 120, 140, 110 }, { 120, 140, 110 } }, -- river bed under the water
	soil = { 126, 94, 66 },
	stone = { 116, 110, 104 },
	water = { 56, 140, 168 },
}

return VT
