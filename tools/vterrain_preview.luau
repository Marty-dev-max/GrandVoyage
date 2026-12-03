-- Offline preview of a Veloren-style voxel island (src/shared/Modules/VoxelTerrain.lua).
-- usage: lune run tools/vterrain_preview.luau <out.json> [seed] [radius] [key=value ...]
-- then:  python3 tools/vterrain_render.py <out.json> <out.png>
-- Same code + same seed = the same island the game builds (Admin cmd "vterrain", World/VoxelIsland.lua).
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local VT = require("../src/shared/Modules/VoxelTerrain")

local out = process.args[1] or "vterrain.json"
local opts = { seed = tonumber(process.args[2]) or 1, radius = tonumber(process.args[3]) or 300 }
for i = 4, #process.args do
	local k, v = process.args[i]:match("^(%w+)=(.+)$")
	if k then
		opts[k] = tonumber(v) or v
	end
end
local t0 = os.clock()
local map = VT.Generate(opts)
local dt = os.clock() - t0

local water = {}
for idx, w in pairs(map.WATER) do
	table.insert(water, { idx, w })
end
local rivers = {}
for _, s in ipairs(map.rivers) do
	table.insert(rivers, { s[1], s[2], s[3], s[4], s[5] })
end
fs.writeFile(out, serde.encode("json", {
	N = map.N,
	cell = map.cell,
	step = map.step,
	x0 = map.x0,
	H = map.H,
	KIND = map.KIND,
	SHADE = map.SHADE,
	water = water,
	props = map.props,
	rivers = rivers,
	palette = (function()
		local pal = {} -- string keys: JSON objects cannot mix number + string keys
		for k, v in pairs(VT.Palette) do
			pal[tostring(k)] = v
		end
		return pal
	end)(),
	opts = { seed = map.opts.seed, radius = map.opts.radius, peak = map.opts.peak },
	ms = math.floor(dt * 1000),
}))
local hmax = 0
for _, v in ipairs(map.H) do
	hmax = math.max(hmax, v)
end
print(string.format("seed %d: %dx%d columns, %d river segs, %d props, peak %d studs, %.2f s", opts.seed, map.N, map.N, #map.rivers, #map.props, hmax * map.step, dt))
