-- VoxelIsland: turns a VoxelTerrain map (Shared/Modules/VoxelTerrain, the Veloren-style generator) into blocks.
--
-- Columns that share the same top height + surface (kind, shade) are merged into rectangles (greedy meshing), and
-- each rectangle becomes at most 3 parts: the surface cap (one height step), a soil band under it where the ground
-- drops away, and a stone body down to the lowest neighbour (Veloren block.rs: grass_depth of turf over stone).
-- Rivers / lakes = merged see-through water sheets (no collision). Trees, bushes and boulders are Kit EnvProps, so
-- AssetService.DressWorld swaps them for the voxel env meshes like the rest of the map; they use their own Random
-- (Kit.WithRng), the shared Kit.rng is never touched.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VT = require(ReplicatedStorage.Shared.Modules.VoxelTerrain)
local Kit = require(script.Parent.Kit)

local VI = {}
local M = Enum.Material
local K = VT.Kind

local MATERIAL = {
	[K.Grass] = M.Grass,
	[K.Sand] = M.Sand,
	[K.Rock] = M.Rock,
	[K.Snow] = M.Snow,
	[K.Dirt] = M.Ground,
	[K.Pad] = M.Grass,
	[K.Water] = M.Sand, -- river / lake bed
}

local function rgb(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- greedy rectangles over an N x N grid of keys (nil = skip); calls emit(i0, j0, w, d, key)
local function greedy(N, keyAt, emit, yield)
	local used = table.create(N * N, false)
	for j = 0, N - 1 do
		for i = 0, N - 1 do
			local idx = j * N + i + 1
			local key = not used[idx] and keyAt(idx)
			if key then
				local w = 1
				while i + w < N and not used[idx + w] and keyAt(idx + w) == key do
					w += 1
				end
				local d = 1
				while j + d < N do
					local ok = true
					local row = (j + d) * N + i + 1
					for u = 0, w - 1 do
						if used[row + u] or keyAt(row + u) ~= key then
							ok = false
							break
						end
					end
					if not ok then
						break
					end
					d += 1
				end
				for v = 0, d - 1 do
					local row = (j + v) * N + i + 1
					for u = 0, w - 1 do
						used[row + u] = true
					end
				end
				emit(i, j, w, d, key)
			end
		end
		if yield and j % 32 == 0 then
			yield()
		end
	end
end

-- map = VT.Generate(...); center = world position of the island centre at sea level; returns the Model + stats
function VI.Build(map, center: Vector3, parent: Instance, opts)
	opts = opts or {}
	local yield = opts.yield
	local N, cell, step, x0 = map.N, map.cell, map.step, map.x0
	local H, KIND, SHADE, WATER = map.H, map.KIND, map.SHADE, map.WATER
	local o = map.opts
	local floorQ = math.floor((o.floorY - o.seaY) / step)
	local pal = VT.Palette
	local model = Instance.new("Model")
	model.Name = opts.name or "VoxelIsland"
	local ground = Instance.new("Folder")
	ground.Name = "Ground"
	ground.Parent = model
	local nParts = 0

	local function part(size: Vector3, pos: Vector3, color: Color3, mat: Enum.Material, name: string, par: Instance)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = size
		p.CFrame = CFrame.new(pos)
		p.Color = color
		p.Material = mat
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Name = name
		p.Parent = par
		nParts += 1
		return p
	end

	-- the lowest neighbouring top (4 sides) = how far the column's sides are visible
	local function hAt(i, j)
		if i < 0 or j < 0 or i >= N or j >= N then
			return floorQ
		end
		return H[j * N + i + 1]
	end
	local low = table.create(N * N, 0)
	for j = 0, N - 1 do
		for i = 0, N - 1 do
			local idx = j * N + i + 1
			local h = H[idx]
			low[idx] = math.max(math.min(h, hAt(i - 1, j), hAt(i + 1, j), hAt(i, j - 1), hAt(i, j + 1)), floorQ)
		end
	end

	-- deep sea columns are left to the game's own sea floor; shallows near the coast are drawn
	-- (0.1.336: the sand ramps are drawn all the way down to the sea floor, map.rampFloorQ)
	local deepQ = math.floor(-14 / step)
	local RAMP, rampFloorQ = map.RAMP or {}, map.rampFloorQ
	local function keyAt(idx)
		local h = H[idx]
		if RAMP[idx] and rampFloorQ then
			if h <= rampFloorQ then
				return nil
			end
		elseif h < deepQ then
			return nil
		end
		return h * 64 + KIND[idx] * 4 + SHADE[idx]
	end

	local ox, oz, oy = center.X + x0 - cell / 2, center.Z + x0 - cell / 2, center.Y
	greedy(N, keyAt, function(i, j, w, d)
		local idx = j * N + i + 1
		local h, kind, shade = H[idx], KIND[idx], SHADE[idx]
		local bottom = h - 1
		for v = 0, d - 1 do
			for u = 0, w - 1 do
				bottom = math.min(bottom, low[(j + v) * N + i + u + 1] - 1)
			end
		end
		local sx, sz = w * cell, d * cell
		local TURF = 2
		local cx, cz = ox + (i + w / 2) * cell, oz + (j + d / 2) * cell
		local top = oy + h * step
		local floor = oy + bottom * step
		local surf = rgb(pal[kind][shade])
		-- turf: the surface colour runs down the sides for up to TURF steps (Veloren grass_depth), stone below that
		local turfBottom = math.max(floor, top - TURF * step)
		local cap = part(Vector3.new(sx, top - turfBottom, sz), Vector3.new(cx, (top + turfBottom) / 2, cz), surf, MATERIAL[kind], "Top", ground)
		if RAMP[idx] and h < 0 then
			-- 0.1.336: the sand ramp under the sea casts no shadow and fires no touches (thousands of small blocks)
			cap.CastShadow = false
			cap.CanTouch = false
		end
		if floor < turfBottom - 0.01 then
			local bodyColor, bodyMat
			if kind == K.Sand or kind == K.Water then
				bodyColor, bodyMat = rgb(pal[K.Sand][1]):Lerp(Color3.new(0.45, 0.38, 0.3), 0.25), M.Sand
			elseif kind == K.Grass or kind == K.Pad or kind == K.Dirt then
				bodyColor, bodyMat = rgb(pal.stone), M.Rock
			else
				bodyColor, bodyMat = rgb(pal[K.Rock][shade]):Lerp(rgb(pal.stone), 0.4), M.Rock
			end
			part(Vector3.new(sx, turfBottom - floor, sz), Vector3.new(cx, (turfBottom + floor) / 2, cz), bodyColor, bodyMat, "Stone", ground)
		end
	end, yield)

	-- rivers + lakes: one sheet per merged rectangle of equal water level, from the lowest bed up to the surface
	local waterFolder = Instance.new("Folder")
	waterFolder.Name = "Water"
	waterFolder.Parent = model
	local waterColor = rgb(pal.water)
	greedy(N, function(idx)
		return WATER[idx]
	end, function(i, j, w, d, wl)
		local bed = wl
		for v = 0, d - 1 do
			for u = 0, w - 1 do
				bed = math.min(bed, H[(j + v) * N + i + u + 1])
			end
		end
		local topY = oy + wl * step - 0.3
		local botY = oy + bed * step
		if topY - botY > 0.1 then
			local p = part(Vector3.new(w * cell, topY - botY, d * cell), Vector3.new(ox + (i + w / 2) * cell, (topY + botY) / 2, oz + (j + d / 2) * cell), waterColor, M.Glass, "RiverWater", waterFolder)
			p.Transparency = 0.35
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
		end
	end, yield)

	-- trees, bushes, boulders (Kit EnvProps on their own Random)
	local props = Instance.new("Model")
	props.Name = "Props"
	props.Parent = model
	local nProps = 0
	local prev = Kit.parent
	Kit.parent = props
	Kit.WithRng(Random.new(o.seed * 101 + 7), function()
		for _, p in ipairs(map.props) do
			local pos = Vector3.new(center.X + p.x, oy + p.y, center.Z + p.z)
			local s = p.size
			if p.kind == "Pine" then
				Kit.PineTree(pos, s)
			elseif p.kind == "Broad" then
				Kit.RoundTree(pos, s)
			elseif p.kind == "Palm" then
				Kit.Palm(pos, 16 * s)
			elseif p.kind == "Bush" then
				Kit.Bush(pos, 3.5 * s)
			elseif p.kind == "Boulder" then
				Kit.Rock(pos + Vector3.new(0, 1.2 * s, 0), 4 * s)
			end
			nProps += 1
		end
	end)
	Kit.parent = prev

	model:SetAttribute("VoxelTerrain", true)
	model:SetAttribute("Seed", o.seed)
	model.Parent = parent
	return model, { parts = nParts, props = nProps, columns = N * N }
end

-- Generate + build in one go (Admin "vterrain"): the map is returned too (heights for spawning / pads)
function VI.Make(genOpts, center: Vector3, parent: Instance, opts)
	local map = VT.Generate(genOpts)
	local model, stats = VI.Build(map, center, parent, opts)
	return model, map, stats
end

return VI
