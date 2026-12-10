-- VoxelBase (0.1.39-remake, owner: "the first terrain looked odd: round cliff blobs, stairs stuck on, flat grass
-- everywhere; I want mountains and environments with depth"): the ground of every sea-1 island is a Veloren-style
-- voxel landscape (Shared/Modules/VoxelTerrain + World/VoxelIsland) instead of World/IslandShape + mesas.
--
-- How it fits the hand-laid islands without moving anything:
--  * WorldBuilder calls Begin before an island's real build and Finish after it (the rng burns of older islands
--    run outside, so the shared Kit.rng stream is untouched).
--  * While active, Kit.Mesa builds into a scratch model (same rng draws, nothing kept) and records the mesa;
--    L.Mesa skips its stairs, Daybreak skips its ramps / hill rims, buildBase skips IslandShape.
--  * Finish: every built structure (anything not a tree, plant, rock or foam) marks flat ground at the height it
--    was laid on, each mesa becomes a hill whose flat top keeps the old height, and the terrain fills the rest
--    (mountain ranges, valleys, rivers, beaches) with the island outline as its coast. Layout trees and rocks are
--    lifted onto the new ground.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VT = require(ReplicatedStorage.Shared.Modules.VoxelTerrain)
local Outline = require(ReplicatedStorage.Shared.Modules.IslandOutline)
local VI = require(script.Parent.VoxelIsland)
local Kit = require(script.Parent.Kit)

local VB = {}

VB.GROUND = 7.5 -- walk height every layout builds on (IslandShape TOP)
VB.STEP = 4 / 3 -- height step before the x1.5 world scale = 2 studs in game (auto step-up climbs it)
VB.CELL = 4 -- column size before the scale = 6 studs in game
VB.LIFT = 0.5 -- terrain y = generator y - LIFT: GROUND lands exactly on a step (8 / STEP = 6)
local STRUCT_MARGIN = 3 -- flat ground around a building's footprint
local STRUCT_BLEND = 16 -- slope from a building's ground into the wild terrain
local NPC_CLEAR = 14 -- raw radius of flat ground round each NPC (recruits stand ~10 out)
local MESA_BLEND = 0.75 -- x mesa radius: how far a hill's slope runs

-- per island look (raw studs): peak = highest mountain, temp / humid = climate (forest belts, palms, snow)
VB.Islands = {
	Daybreak = { seed = 101, peak = 60, temp = 0.75, humid = 0.75, nRanges = 2 }, -- jungle west, green hills
	ConchBay = { seed = 202, peak = 70, temp = 0.6, humid = 0.45, nRanges = 2 }, -- rocky garrison isle
	Marmalade = { seed = 303, peak = 55, temp = 0.65, humid = 0.6, nRanges = 1 }, -- forest hill behind the town
	Honeyslope = { seed = 404, peak = 65, temp = 0.55, humid = 0.6, nRanges = 2 }, -- farm valley, manor hill, cliffs
	Mikan = { seed = 505, peak = 50, temp = 0.85, humid = 0.8, nRanges = 1 }, -- tropical, palms
	Epilogue = { seed = 606, peak = 60, temp = 0.7, humid = 0.4, nRanges = 2 }, -- dry harbour city, lighthouse cliffs
	BastionRock = { seed = 707, peak = 45, temp = 0.5, humid = 0.4, nRanges = 1 },
	SmugglersHollow = { seed = 808, peak = 45, temp = 0.7, humid = 0.7, nRanges = 1 },
	ShackleReef = { seed = 909, peak = 46, temp = 0.68, humid = 0.55, nRanges = 1 }, -- 0.1.129 Rumhold (radius 260): a taller spine
	InkwellIsle = { seed = 1010, peak = 45, temp = 0.55, humid = 0.65, nRanges = 1 },
	Whetstone = { seed = 1111, peak = 50, temp = 0.5, humid = 0.7, nRanges = 1 }, -- 0.1.57 sword dojo: green hills, bamboo
}

local function on()
	local ok, cfg = pcall(function()
		return require(ReplicatedStorage.Shared.Config.GameConfig)
	end)
	return not ok or cfg.VoxelIslands ~= false
end

-- 0.1.336 (owner: "a sand slope under every island so people in the water can climb out, and docking ships scrape
-- to a stop instead of running up onto the island"): VoxelTerrain's sand ramps, from the game's sea floor
-- (GameConfig.Swim.SeaFloorY) up to RAMP_BEACH steps above the sea in front of tall land. The ramp reaches
-- (RAMP_BEACH - floor) columns past the coast, so the column grid gets RAMP_EXTRA raw studs more sea round it.
local RAMP_BEACH = 3 -- 3 steps = the beach tops out 3.25 studs above the sea in game
local RAMP_EXTRA = 80 -- raw studs (20 columns; a multiple of CELL so no column moves)
function VB.Ramp()
	local ok, cfg = pcall(function()
		return require(ReplicatedStorage.Shared.Config.GameConfig)
	end)
	if ok and cfg.SandRamps == false then
		return nil
	end
	local S = ok and cfg.WorldScale or 1.5
	local floorY = ok and cfg.Swim and cfg.Swim.SeaFloorY or -44
	-- world y = (generator y - LIFT) x S
	return { floorY = floorY / S + VB.LIFT, beach = RAMP_BEACH, extra = RAMP_EXTRA }
end

function VB.Want(island)
	return on() and not island.floating and VB.Islands[island.id] ~= nil
end

function VB.Active()
	return Kit.Terrain ~= nil
end

function VB.Begin(island)
	Kit.Terrain = VB.Want(island) and { island = island, mesas = {} } or nil
end

-- snap a hill top to the terrain steps so things laid on it stand on the blocks
function VB.Snap(y)
	return VB.GROUND + math.floor((y - VB.GROUND) / VB.STEP + 0.5) * VB.STEP
end

-- 0.1.341: part coordinates rounded to 1/1000 stud before they pick pad cells or low-quay levels. Lune 0.8.9 (the
-- offline bake) stores Vector3 / CFrame properties a few millionths off (6.4 reads back 6.399994), so a plank whose
-- bottom sat exactly on GROUND - 1.5 marked a low quay pad in the bake and ground level in game (Inkwell jetty).
local function q(v)
	return math.round(v * 1000) / 1000
end

local function inEnv(o, f)
	if CollectionService:HasTag(o, "EnvPart") or CollectionService:HasTag(o, "Foam") then
		return true
	end
	local m = o.Parent
	while m and m ~= f do
		if m:IsA("Model") and CollectionService:HasTag(m, "EnvProp") then
			return true
		end
		-- 0.1.163: stone works standing in the water (Bastion Rock's sea wall, quay block) make no flat ground: their
		-- feet are on the sea floor, a pad there would dig the shore down
		if m:GetAttribute("NoPad") then
			return true
		end
		m = m.Parent
	end
	return false
end

-- f = the island folder (raw coords, island centre c, radius r); builds the terrain inside it
function VB.Finish(island, f, c: Vector3, r: number)
	local T = Kit.Terrain
	Kit.Terrain = nil
	if not T or T.island ~= island then
		return
	end
	local cfg = VB.Islands[island.id]
	local margin = 60
	local half = r + margin
	local G = VB.CELL
	local N = math.ceil(half * 2 / G)
	local gx0 = -N * G / 2 + G / 2
	local function cellOf(x, z)
		return math.floor((x - gx0) / G + 0.5), math.floor((z - gx0) / G + 0.5)
	end
	local function onLand(x, z)
		local a = math.atan2(z, x)
		return math.sqrt(x * x + z * z) < Outline.Radius(island, r, a) + Outline.Beach(island, r, a) * 0.5
	end

	-- pad field: target height + blend per grid cell (nil = wild terrain)
	local padY, padB = {}, {}
	local function mark(i, j, y, blend)
		if i < 0 or j < 0 or i >= N or j >= N then
			return
		end
		local idx = j * N + i + 1
		if padY[idx] == nil or y > padY[idx] then
			padY[idx], padB[idx] = y, blend
		end
	end
	-- hills (old mesas): flat top at the snapped height, slope runs MESA_BLEND x r
	for _, m in ipairs(T.mesas) do
		local mx, mz = m.x - c.X, m.z
		local i0, j0 = cellOf(mx - m.r, mz - m.r)
		local i1, j1 = cellOf(mx + m.r, mz + m.r)
		for j = j0, j1 do
			for i = i0, i1 do
				local x, z = gx0 + i * G, gx0 + j * G
				if (x - mx) ^ 2 + (z - mz) ^ 2 <= m.r * m.r then
					mark(i, j, m.top, math.max(18, m.r * MESA_BLEND))
				end
			end
		end
	end
	local function groundAt(x, z)
		local y = VB.GROUND
		for _, m in ipairs(T.mesas) do
			if (x - (m.x - c.X)) ^ 2 + (z - m.z) ^ 2 <= m.r * m.r and m.top > y then
				y = m.top
			end
		end
		return y
	end
	-- structures: every built part that is not scenery marks flat ground at the height the layout gave it
	local nStruct = 0
	for _, o in ipairs(f:GetDescendants()) do
		if o:IsA("BasePart") and o.CanCollide and not inEnv(o, f) then
			local cf, s = o.CFrame, o.Size / 2
			local ex = math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z
			local ez = math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z
			local ey = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
			local p = cf.Position
			if q(p.Y + ey) > 4 then -- not under the sea
				nStruct += 1
				local x0, z0 = q(p.X - c.X - ex) - STRUCT_MARGIN, q(p.Z - ez) - STRUCT_MARGIN
				local x1, z1 = q(p.X - c.X + ex) + STRUCT_MARGIN, q(p.Z + ez) + STRUCT_MARGIN
				local i0, j0 = cellOf(x0, z0)
				local i1, j1 = cellOf(x1, z1)
				for j = j0, j1 do
					for i = i0, i1 do
						local x, z = gx0 + i * G, gx0 + j * G
						if onLand(x, z) then
							-- quays and docks below the ground keep their own low level
							local y = groundAt(x, z)
							local bottom = q(p.Y - ey)
							if bottom < VB.GROUND - 1.5 then
								y = math.max(1, VB.Snap(bottom))
							end
							mark(i, j, y, STRUCT_BLEND)
						end
					end
				end
			end
		end
	end
	-- gameplay spots that must stay walkable: docks, harbour, spawn point, boss
	local function disc(x, z, rr, y)
		local i0, j0 = cellOf(x - rr, z - rr)
		local i1, j1 = cellOf(x + rr, z + rr)
		for j = j0, j1 do
			for i = i0, i1 do
				local gx, gz = gx0 + i * G, gx0 + j * G
				if (gx - x) ^ 2 + (gz - z) ^ 2 <= rr * rr and onLand(gx, gz) then
					mark(i, j, y or groundAt(gx, gz), STRUCT_BLEND)
				end
			end
		end
	end
	disc(r - 14, 0, 16)
	disc(-r + 14, 0, 16)
	disc(0, r - 14, 18)
	disc(r * 0.45, 20, 10)
	if island.boss and not island.boss.atSea and not island.boss.sea then
		disc(island.boss.offset.X, island.boss.offset.Y, 22)
	end
	-- 0.1.40 (owner: NPCs got buried): open ground round every NPC; the Tavern Keeper's recruits stand up to ~10 raw
	-- studs away and are dropped onto the floor by a short ray that started inside the rising hill
	for _, m in ipairs(f:GetDescendants()) do
		if m:IsA("Model") and CollectionService:HasTag(m, "NPC") then
			local p = m:GetPivot().Position
			local foot = q(p.Y - 2.6) -- ModelFactory.NPC root sits 2.6 above the feet
			-- an NPC on a low quay keeps the quay's level (like structures do), else the ground / hill top
			disc(q(p.X - c.X), q(p.Z), NPC_CLEAR, foot < VB.GROUND - 1.5 and math.max(1, VB.Snap(foot)) or nil)
		end
	end

	-- distance from each cell to the nearest pad (two-pass chamfer, the nearest pad's height + blend carried)
	local INF = 1e9
	local dist = table.create(N * N, INF)
	local srcY, srcB = {}, {}
	for idx, y in pairs(padY) do
		dist[idx], srcY[idx], srcB[idx] = 0, y, padB[idx]
	end
	local D1, D2 = G, G * 1.4142
	local function relax(idx, n, d)
		if dist[n] + d < dist[idx] then
			dist[idx], srcY[idx], srcB[idx] = dist[n] + d, srcY[n], srcB[n]
		end
	end
	for j = 0, N - 1 do
		for i = 0, N - 1 do
			local idx = j * N + i + 1
			if i > 0 then relax(idx, idx - 1, D1) end
			if j > 0 then
				relax(idx, idx - N, D1)
				if i > 0 then relax(idx, idx - N - 1, D2) end
				if i < N - 1 then relax(idx, idx - N + 1, D2) end
			end
		end
	end
	for j = N - 1, 0, -1 do
		for i = N - 1, 0, -1 do
			local idx = j * N + i + 1
			if i < N - 1 then relax(idx, idx + 1, D1) end
			if j < N - 1 then
				relax(idx, idx + N, D1)
				if i < N - 1 then relax(idx, idx + N + 1, D2) end
				if i > 0 then relax(idx, idx + N - 1, D2) end
			end
		end
	end
	local function padAt(x, z)
		local i, j = cellOf(x, z)
		if i < 0 or j < 0 or i >= N or j >= N then
			return nil
		end
		local idx = j * N + i + 1
		if dist[idx] >= INF then
			return nil
		end
		-- generator space = world + LIFT
		return srcY[idx] + VB.LIFT, dist[idx], srcB[idx]
	end
	-- coast = the island outline (docks, harbour, ctx.free all agree with it)
	local function shape(x, z)
		local a = math.atan2(z, x)
		local edge = Outline.Radius(island, r, a) + Outline.Beach(island, r, a) * 0.6
		return (edge - math.sqrt(x * x + z * z)) / r
	end

	local yield = (typeof(task) == "table" and task.wait) and function()
		task.wait()
	end or nil
	local map = VT.Generate({
		seed = cfg.seed, radius = r, margin = margin, cell = VB.CELL, step = VB.STEP, simCell = 10,
		peak = cfg.peak, temp = cfg.temp, humid = cfg.humid, nRanges = cfg.nRanges, trees = cfg.trees or 1,
		padAt = padAt, padGrass = true, shape = shape, yield = yield, ramp = VB.Ramp(),
	})
	local model, stats = VI.Build(map, Vector3.new(c.X, -VB.LIFT, c.Z), f, { name = "Terrain", yield = yield, grass = island.palette and island.palette.grass })

	-- lift layout trees / rocks onto the new ground (drop the ones that now stand in a river or the sea)
	local function topAt(x, z)
		local h = VT.HeightAt(map, x - c.X, z)
		return h and h - VB.LIFT
	end
	local lifted = 0
	-- 0.1.336: a tree / bush / plant that stood out in the sea now lands on a sand ramp under the water (its leaves
	-- flush with the sea surface flickered): it is dropped. Rocks stay (shore rocks stand in the surf).
	local function underRamp(x, z, top)
		local i = math.floor((x - map.x0) / map.cell + 0.5)
		local j = math.floor((z - map.x0) / map.cell + 0.5)
		return top < 0 and map.RAMP and i >= 0 and j >= 0 and i < map.N and j < map.N and map.RAMP[j * map.N + i + 1] == true
	end
	local drop = {}
	for _, o in ipairs(f:GetDescendants()) do
		if o:IsDescendantOf(model) then
			continue
		end
		local isProp = o:IsA("Model") and CollectionService:HasTag(o, "EnvProp")
		local isRock = o:IsA("BasePart") and CollectionService:HasTag(o, "EnvPart")
		if isProp or isRock then
			local base = o:GetAttribute("Base")
			local at = typeof(base) == "Vector3" and base or (isRock and o.CFrame.Position) or nil
			if at then
				local top = topAt(at.X, at.Z)
				local groundWas = typeof(base) == "Vector3" and base.Y or groundAt(at.X - c.X, at.Z)
				if isProp and top and underRamp(at.X - c.X, at.Z, top) then
					table.insert(drop, o)
				elseif top and math.abs(top - groundWas) > 0.3 then
					local dy = Vector3.new(0, top - groundWas, 0)
					if isProp then
						for _, p in ipairs(o:GetDescendants()) do
							if p:IsA("BasePart") then
								p.CFrame += dy
							end
						end
						o:SetAttribute("Base", base + dy)
					else
						o.CFrame += dy
					end
					lifted += 1
				end
			end
		end
	end
	for _, o in ipairs(drop) do
		local ok, inside = pcall(function()
			return o.Parent ~= nil
		end)
		if ok and inside then
			o:Destroy()
		end
	end
	model:SetAttribute("DroppedProps", #drop)
	-- the ramp must reach the sea floor inside the grid: a ramp column on the grid's edge still above the floor would
	-- leave a wall there (raise RAMP_EXTRA)
	if map.rampFloorQ then
		local n, H, RAMP, cut = map.N, map.H, map.RAMP, 0
		for i = 0, n - 1 do
			for _, idx in ipairs({ i + 1, (n - 1) * n + i + 1, i * n + 1, i * n + n }) do
				if RAMP[idx] and H[idx] > map.rampFloorQ then
					cut += 1
				end
			end
		end
		if cut > 0 then
			warn(string.format("[VoxelBase] %s: the sand ramp is cut by the grid edge at %d columns (raise RAMP_EXTRA)", island.id, cut))
		end
		model:SetAttribute("RampCut", cut)
	end
	model:SetAttribute("Structures", nStruct)
	model:SetAttribute("Lifted", lifted)
	return model, stats
end

return VB
