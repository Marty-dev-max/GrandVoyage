--!strict
-- v0.25.134: the organic island outline (grass edge radius + beach width per local angle), shared by the server map
-- builder (World/IslandShape) and the client's far-island silhouettes (Controllers/WorldCull). Pure math per island id.
local O = {}

function O.Hash(s: string): number
	local h = 7
	for i = 1, #s do
		h = (h * 31 + string.byte(s, i)) % 2147483647
	end
	return h
end

local cache = {}
local function phases(island)
	local p = cache[island.id]
	if not p then
		local rnd = Random.new(O.Hash(tostring(island.id)))
		p = {}
		for i = 1, 6 do
			p[i] = rnd:NextNumber(0, math.pi * 2)
		end
		cache[island.id] = p
	end
	return p
end

-- 1 at angle b, 0 beyond w radians
function O.Near(a: number, b: number, w: number): number
	local d = math.abs(math.atan2(math.sin(a - b), math.cos(a - b)))
	return math.clamp(1 - d / w, 0, 1)
end

-- grass edge radius at local angle a (atan2(z, x)); never below r - 14, docks (+-x) and the south harbor kept at r
function O.Radius(island, r: number, a: number): number
	if island.floating then
		return r
	end
	local p = phases(island)
	local bump = 0.075 * math.sin(3 * a + p[1]) + 0.05 * math.sin(5 * a + p[2]) + 0.04 * math.sin(2 * a + p[3]) + 0.035
	local R = r - 14 + r * math.max(0, bump)
	local eastW = island.id == "Daybreak" and 1.05 or 0.35 -- Daybreak's stone quay spans +-0.5 rad
	local keep = math.max(O.Near(a, 0, eastW), O.Near(a, math.pi, 0.35), O.Near(a, math.pi / 2, 0.6))
	R = math.max(R, (r - 14) + 14 * math.min(1, keep * 2))
	-- 0.1.129 (O2 Rumhold): island.bay = { angle, width (rad), depth (x r) } cuts a round-bottomed bay into the coast
	local bay = island.bay
	if bay then
		local t = O.Near(a, bay.angle, bay.width)
		if t > 0 then
			local u = 1 - t -- 0 on the bay axis, 1 at its edge
			R -= r * bay.depth * (1 - u * u * u) ^ 0.8
		end
	end
	return R
end

-- 0.1.129: how far into an island's bay angle a is (1 on the axis, 0 outside), for beaches and cliffs
function O.InBay(island, a: number): number
	local bay = island.bay
	return bay and O.Near(a, bay.angle, bay.width) or 0
end

-- sand beach width beyond the grass edge (0 = cliff straight into the sea)
function O.Beach(island, r: number, a: number): number
	if island.floating then
		return 0
	end
	local p = phases(island)
	local w = math.max(0, 26 * math.sin(4 * a + p[4]) + 10 * math.sin(7 * a + p[5]) - 4)
	local bay = island.bay
	if bay then
		-- cliffs straight into the water round the bay and its two headlands, a strip of sand at its head
		local t = O.Near(a, bay.angle, bay.width * 1.6)
		w *= 1 - math.min(1, t * 1.6)
		w += 8 * O.Near(a, bay.angle, bay.width * 0.35)
	end
	return w
end

return O
