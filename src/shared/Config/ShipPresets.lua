-- ShipPresets (v0.25.150, owner refs: a voxel dinghy, a decked sloop with stairs and rails, a big three-mast ship):
-- ready-made designs sold by every Shipwright. A preset costs exactly its blocks (ShipParts costs; materials other
-- than Wood are paid in Doubloons, MAT_BELI each), lands in one of your ship slots and is edited like any build.
local Shared = script.Parent.Parent
local ShipHull = require(Shared.Modules.ShipHull)

local P = {}
P.MAT_BELI = 150 -- Doubloons per unit of SailCloth / IronIngot / Gunpowder / ... inside a preset

-- v0.25.152 (owner: free-form building like the Shipshaper clip): presets are v2 designs (Modules/ShipHull):
-- a node hull + free items in studs (x across, y = item bottom above the main deck, z from the stern; m = mirrored)
local function new(name, nodes, hull, paint)
	local d = { v = 2, name = name, hull = { nodes = {}, bow = hull.bow, stern = hull.stern, wall = hull.wall, material = hull.material }, items = {}, paint = table.clone(ShipHull.DefaultPaint) }
	for _, nd in ipairs(nodes) do
		table.insert(d.hull.nodes, { z = nd[1], w = nd[2], d = nd[3], s = nd[4] })
	end
	for k, v in pairs(paint or {}) do
		d.paint[k] = v
	end
	function d.add(id, x, y, z, r, opts)
		opts = opts or {}
		-- R5: masts default to ShipHull.SailWidth (sail a bit wider than the hull); 0.1.296: fit = ShipHull.SailFit (wider
		-- than the hull where the mast stands)
		local sx = opts.sx or opts.s or (opts.fit and ShipHull.SailFit(d.hull, z)) or (ShipHull.IsMast(id) and ShipHull.SailWidth) or 1
		table.insert(d.items, { id = id, x = x, y = y, z = z, r = r or 0, sx = sx, sy = opts.sy or opts.s or 1, sz = opts.sz or opts.s or 1, m = opts.m })
	end
	return d
end

local function finish(d)
	d.add = nil
	ShipHull.EnsureRudder(d) -- v0.25.153: every ship needs one
	return d
end

-- Dinghy: one mast, an oar bench, two light guns (port + starboard), low rails (ref: small open rowboat)
-- R5 (owner, 28 Nov): the hull is the one the owner shaped on their own Little Dinghy (8 points, pine, plain bow), and
-- there is NO wheel: the captain sits on the oar bench and rows (ShipHull.RowStation seats them there)
-- 0.1.279: this 26-stud hull (39 in game) is the OLD one, kept only to recognise saves built from it (P.Shrink)
local OLD_HULL = {
	{ 0, 4.5, 4, "F" }, { 11, 5.5, 4.5, "U" }, { 15, 5.5, 4.5, "U" }, { 17, 4.5, 4.5, "U" },
	{ 20, 4, 4.5, "U" }, { 22, 3, 4, "U" }, { 24, 2.5, 3.5, "U" }, { 26, 1.5, 3, "V" },
}
local function oldDinghy(name)
	local d = new(name or "Dinghy", {
		{ 0, 4.5, 4, "F" }, { 11, 5.5, 4.5, "U" }, { 15, 5.5, 4.5, "U" }, { 17, 4.5, 4.5, "U" },
		{ 20, 4, 4.5, "U" }, { 22, 3, 4, "U" }, { 24, 2.5, 3.5, "U" }, { 26, 1.5, 3, "V" },
	}, { bow = 0, stern = 1, wall = 1.5, material = "Pine" })
	d.add("SmallMast", 0, 0, 12)
	d.add("OarBench", 0, 0, 17)
	d.add("LightCannon", 2.5, 0, 8, 270, { m = true })
	d.add("Barrel", -2.5, 0, 20)
	return finish(d)
end

-- 0.1.279 (owner: "make the Dinghy smaller", "3 people sitting looks packed", "seats fixed to the boat"): a real
-- rowboat size, 11.5 studs (17 in game) and 4.8 across: a bench seat at the stern, the oar bench (captain rows) in the
-- middle, a bench seat at the bow = 3 aboard, knees touching. Benches span the hull (conform "thwart")
local SMALL_HULL = { { 0, 2.1, 2.8, "F" }, { 3.5, 2.7, 3, "U" }, { 7, 2.6, 3, "U" }, { 9.5, 1.9, 2.8, "U" }, { 11.5, 0.8, 2.4, "V" } }
-- the bought Dinghy: a little longer and beamier for its mast and a swivel gun on the bow, same three seats
local DINGHY_HULL = { { 0, 3.2, 3.2, "F" }, { 4, 4, 3.4, "U" }, { 8.5, 3.8, 3.4, "U" }, { 11.5, 2.8, 3.2, "U" }, { 13.5, 1, 2.8, "V" } }
local function dinghy(name)
	local d = new(name or "Dinghy", DINGHY_HULL, { bow = 0, stern = 1, wall = 1.5, material = "Pine" })
	d.add("Bedroll", 0, 0, 0.7) -- 0.1.280 H2: sleep aboard (spawn point), against the transom under the stern seat
	d.add("SeatBench", 0, 0, 2.2)
	d.add("Swivel", 0, 1.5, 12.4) -- a bow chaser on the stem
	d.add("OarBench", 0, 0, 6)
	d.add("SmallMast", 0, 0, 8.6, 0, { sx = 1, sy = 0.8 }) -- a short rig: a tall one tips a boat this small
	d.add("SeatBench", 0, 0, 10.6)
	return finish(d)
end

-- Sloop: raised stern deck (helm) up a stair, main + fore mast, four guns, a ram at the waterline
-- 0.1.285 (owner, Ship Home H5: "the ship is a home": the deck plans with sleeping rooms + a captain's room): the stern
-- deck is now the roof of the Captain's Cabin (Treasure Chest, desk, the captain's bunk) with the helm on top, reached by
-- a stair up each side (two flights: one step = 0.8, under the 2.3 a character steps up); a Cargo Hold hatch midships,
-- Crew Quarters forward with a bunk each side; rope coils by the mainmast
local CABIN_TOP = 4.85 -- the cabin roof (1.125 x 4 high + its 0.35 deck)
local function sternCabin(d, bunkX, len, stairX, frontRail, railX)
	d.add("CaptainCabin", 0, 0, len / 2, 0, { sz = len / 8 })
	-- the captain's bed beside the chest (the desk stands on the other side); a Bunk's pillow is at its -Z, which faces the
	-- bow at r 0, so r 180 = head against the stern wall (0.1.286, seen in Studio)
	d.add("Bunk", bunkX, 0, len / 2 - 1, 180)
	d.add("Helm", 0, CABIN_TOP, len / 2 - 1.5)
	d.add("Lantern", railX - 0.6, CABIN_TOP, 1, 0, { m = true })
	d.add("Railing", railX, CABIN_TOP, len / 2, 90, { sx = len / 4, m = true })
	d.add("Railing", 0, CABIN_TOP, len - 0.2, 0, { sx = frontRail })
	-- the stair: a lower flight onto a step block, an upper flight onto the roof (both climb toward the stern)
	d.add("PlankBlock", stairX, 0, len + 2, 0, { sx = 0.75, sy = 0.6, sz = 1, m = true })
	d.add("Stairs", stairX, 2.4, len + 2, 0, { sx = 0.75, sy = 0.6125, m = true })
	d.add("Stairs", stairX, 0, len + 6, 0, { sx = 0.75, sy = 0.6, m = true })
end

local function oldSloop() -- 0.1.292: the pre-x1.5 Sloop, kept only to recognise saves bought from it (P.Grow)
	local d = new("Sloop", { { 0, 6.5, 5, "F" }, { 14, 8, 6, "U" }, { 30, 7.5, 5.5, "U" }, { 44, 1.5, 4, "V" } }, { bow = 5, stern = 1, wall = 2 },
		{ stripe = "#B83A32" })
	sternCabin(d, -3.5, 8, 4, 0.6, 5.4) -- cabin z 0..8, stairs z 8..16
	d.add("CargoHold", 0, 0, 17)
	d.add("LargeMast", 0, 0, 22)
	d.add("LightCannon", 5, 0, 18.5, 270, { m = true })
	d.add("LightCannon", 5, 0, 22.5, 270, { m = true })
	d.add("RopeCoil", 2.6, 0, 20.4, 0, { m = true })
	d.add("OarBench", 0, 0, 26)
	d.add("Quarters", 0, 0, 32) -- z 28..36, the door toward the mainmast
	-- 0.1.287 N5: bunks along the side walls (heads against the hull, like the Galleon's) so the galley stove fits at
	-- the bow end of the quarters, its firebox door facing the aisle
	d.add("Bunk", 3.5, 0, 30, 270, { m = true })
	d.add("GalleyStove", 0, 0, 33.9, 180)
	d.add("SmallMast", 0, 0, 38)
	d.add("RamHead", 0, -2.5, 47)
	d.add("Jib", 0, 0, 42) -- v0.25.153: power part on the bow
	return finish(d)
end

-- Galleon: stern castle + forecastle with stairs and rails, two big masts and a fore mast, 8 guns, crew cabins,
-- a lion figurehead (ref: big three-mast voxel ship)
-- 0.1.285 (H5): the stern castle is the Captain's Cabin (12 long) under the quarterdeck + helm, a stair each side; the
-- Cargo Hold hatch sits between the two crew cabins; the forecastle is Crew Quarters (4 bunks, rug, lantern) with the
-- fore mast on its roof
local function oldGalleon() -- 0.1.292: the pre-x1.5 Galleon (P.Grow)
	local d = new("Galleon", { { 0, 9, 6, "F" }, { 16, 12, 7.5, "U" }, { 44, 12, 7.5, "U" }, { 62, 8, 6, "U" }, { 72, 2, 4.5, "V" } }, { bow = 8, stern = 2, wall = 2.5 },
		{ hull = "#5C3C26", stripe = "#E8C050", rail = "#3A2A20" })
	sternCabin(d, -6.5, 12, 6, 1, 8) -- cabin z 0..12, stairs z 12..20
	d.add("Crate", 2.6, 0, 21.2, 0, { m = true })
	d.add("OarBench", 0, 0, 23.5)
	d.add("LargeMast", 0, 0, 30, 0, { sy = 1.2 })
	d.add("RopeCoil", 3, 0, 27, 0, { m = true })
	d.add("LargeMast", 0, 0, 46, 0, { sy = 1.1 })
	d.add("CrewCabin", 6, 0, 40, 0, { m = true })
	d.add("CargoHold", 0, 0, 40)
	d.add("GalleyStove", 0, 0, 34) -- 0.1.287 N5: on the main deck between the mainmast and the hatch
	d.add("HeavyCannon", 9.5, 0, 25, 270, { m = true })
	d.add("HeavyCannon", 9.5, 0, 34, 270, { m = true })
	d.add("LightCannon", 8.5, 0, 49, 270, { m = true })
	d.add("LightCannon", 7.5, 0, 53.5, 270, { m = true })
	d.add("OarBench", 0, 0, 51)
	d.add("Quarters", 0, 0, 60, 0, { sz = 1.25 }) -- z 55..65
	d.add("Bunk", 4, 0, 57, 270, { m = true }) -- heads against the side walls, feet to the rug
	d.add("Bunk", 4, 0, 60.7, 270, { m = true })
	d.add("SmallMast", 0, CABIN_TOP, 61)
	d.add("LionHead", 0, 0, 79)
	d.add("Jib", 0, 0, 70, 0, { sy = 1.2 })
	d.add("Keel", 0, -9.5, 22, 0, { sz = 1.6 }) -- ballast keel under the midships (v0.25.153)
	d.hull.material = "Oak"
	return finish(d)
end

-- 0.1.292 (owner: "the Sloop and the Galleon look too small for the characters, scale them ~1.5x"): the hulls (length,
-- beam, depth, bow / stern rake) and the masts, figureheads, keel and rudder are x1.5; furniture keeps its size (doors,
-- bunks, stove, cannons, helm, stairs, cabin height), so the rooms are longer and wider and the deck has room to walk.
-- Guns, bunks and railings keep their distance to the hull side; the stair keeps its two 0.8-step flights.
local function bigRudder(d)
	for _, it in ipairs(d.items) do
		if it.id == "Rudder" then
			it.sy, it.sz = 1.5, 1.5
		end
	end
	return d
end

local function sloop()
	local d = new("Sloop", { { 0, 10, 7.5, "F" }, { 21, 12, 9, "U" }, { 45, 11, 8.5, "U" }, { 66, 2.5, 6, "V" } }, { bow = 8, stern = 2, wall = 2 },
		{ stripe = "#B83A32" })
	sternCabin(d, -7, 12, 7.5, 2.35, 8.75) -- cabin z 0..12, stairs z 12..20
	d.add("CargoHold", 0, 0, 23.5) -- hatch z 22..25, the room under it 18.5..28.5
	d.add("LargeMast", 0, 0, 33, 0, { fit = true, sy = 1.5 })
	d.add("LightCannon", 9, 0, 28, 270, { m = true })
	d.add("LightCannon", 9, 0, 37, 270, { m = true })
	d.add("RopeCoil", 3, 0, 30.5, 0, { m = true })
	d.add("OarBench", 0, 0, 40)
	d.add("Quarters", 0, 0, 48, 0, { sz = 1.5 }) -- z 42..54, the door toward the mainmast
	d.add("Bunk", 7.5, 0, 45, 270, { m = true }) -- heads against the side walls
	d.add("GalleyStove", 0, 0, 51.75, 180) -- at the bow end of the quarters, its firebox door facing the aisle
	d.add("SmallMast", 0, 0, 57, 0, { fit = true, sy = 1.5 })
	d.add("RamHead", 0, -3.75, 70.5, 0, { s = 1.5 })
	d.add("Jib", 0, 0, 63, 0, { sy = 1.5 })
	return bigRudder(finish(d))
end

local function galleon()
	local d = new("Galleon", { { 0, 13.5, 9, "F" }, { 24, 18, 11.5, "U" }, { 66, 18, 11.5, "U" }, { 93, 12, 9, "U" }, { 108, 3, 7, "V" } }, { bow = 12, stern = 3, wall = 2.5 },
		{ hull = "#5C3C26", stripe = "#E8C050", rail = "#3A2A20" })
	sternCabin(d, -11.5, 18, 11.25, 4, 12.75) -- cabin z 0..18, stairs z 18..26
	d.add("Crate", 4, 0, 27.5, 0, { m = true })
	d.add("OarBench", 0, 0, 31)
	d.add("LargeMast", 0, 0, 45, 0, { fit = true, sy = 1.8 })
	d.add("RopeCoil", 3.5, 0, 41.5, 0, { m = true })
	d.add("LargeMast", 0, 0, 69, 0, { fit = true, sy = 1.65 })
	d.add("CrewCabin", 10, 0, 60, 0, { sx = 1.5, sz = 1.5, m = true })
	d.add("CargoHold", 0, 0, 60)
	d.add("GalleyStove", 0, 0, 51) -- on the main deck between the mainmast and the hatch
	d.add("HeavyCannon", 15.5, 0, 37.5, 270, { m = true })
	d.add("HeavyCannon", 15.5, 0, 51, 270, { m = true })
	d.add("LightCannon", 14.5, 0, 73.5, 270, { m = true })
	d.add("LightCannon", 13.5, 0, 80.25, 270, { m = true })
	d.add("OarBench", 0, 0, 77)
	d.add("Quarters", 0, 0, 90.5, 0, { sz = 1.9 }) -- z 82.9..98.1
	d.add("Bunk", 10.5, 0, 85, 270, { m = true }) -- heads against the side walls, feet to the rug
	d.add("Bunk", 10.5, 0, 89, 270, { m = true })
	d.add("SmallMast", 0, CABIN_TOP, 91.5, 0, { fit = true, sy = 1.5 })
	d.add("LionHead", 0, 0, 118.5, 0, { s = 1.5 })
	d.add("Jib", 0, 0, 105, 0, { sy = 1.8 })
	d.add("Keel", 0, -13.5, 33, 0, { sz = 2.4 }) -- ballast keel under the midships
	d.hull.material = "Oak"
	return bigRudder(finish(d))
end

P.List = {
	-- 0.1.394 (owner: "ราคาเรือ Dinghy ไม่ต้องแพงมาก ให้ซื้อได้หลังจากจบเควสเกาะแรก"): new characters start without a ship and
	-- buy this one as their first; a flat price (no Wood) that every Origin's first island pays for (P.PriceOf)
	{ id = "Dinghy", name = "Dinghy", desc = "A nimble little boat for one or two sailors.", design = dinghy(), price = { beli = 1500 } },
	{ id = "Sloop", name = "Sloop", desc = "A decked sloop: captain's cabin under the helm, cargo hold, crew quarters with a galley stove, four guns, two masts.", design = sloop() },
	{ id = "Galleon", name = "Galleon", desc = "A war galleon: captain's cabin, crew quarters with four bunks, galley stove, cargo hold, eight guns, three masts.", design = galleon() },
}
P.ById = {}
for _, e in ipairs(P.List) do
	P.ById[e.id] = e
end

-- the free starter boat. v0.25.154: paid = its cost but all of it a gift (before, paid = {} billed the WHOLE boat on
-- the first SAVE after adding one part); taking it apart still refunds nothing (ShipHull.Delta)
-- 0.1.100 (owner): the first boat is a plain rowboat: no sail, no guns, the oar bench at the stern (you add a mast and
-- guns at the Shipwright later). The bought Dinghy preset keeps them.
local function oldRowboat(name)
	local d = new(name or "Little Dinghy", OLD_HULL, { bow = 0, stern = 1, wall = 1.5, material = "Pine" })
	d.add("OarBench", 0, 0, 6)
	d.add("Barrel", -2, 0, 19)
	return finish(d)
end
local function rowboat(name)
	local d = new(name or "Little Dinghy", SMALL_HULL, { bow = 0, stern = 1, wall = 1.5, material = "Pine" })
	d.add("Bedroll", 0, 0, 0.7) -- 0.1.280 H2: sleep aboard (spawn point)
	d.add("SeatBench", 0, 0, 2.3)
	d.add("OarBench", 0, 0, 5.9)
	d.add("SeatBench", 0, 0, 8.8)
	return finish(d)
end

function P.Starter(name)
	local d = rowboat(name)
	d.paid = ShipHull.Cost(d)
	d.gift = table.clone(d.paid)
	return d
end

-- a starter saved before 0.1.100, never changed by its owner (exactly the old dinghy's items): DataService swaps it
local OLD_STARTER = oldDinghy()
function P.IsOldStarter(d)
	if type(d) ~= "table" or d.v ~= 2 or type(d.items) ~= "table" or #d.items ~= #OLD_STARTER.items then
		return false
	end
	for i, it in ipairs(OLD_STARTER.items) do
		local o = d.items[i]
		if type(o) ~= "table" or o.id ~= it.id or o.x ~= it.x or o.z ~= it.z then
			return false
		end
	end
	return true
end

-- 0.1.279 (owner: smaller Dinghy): a save still on the old 26-stud hull with exactly the old rowboat's or the old Dinghy
-- preset's parts (never customised) becomes the new small one: same name, paint and what was paid. Customised boats
-- are left alone (their parts would not fit the smaller hull); returns nil when it does not apply
local function idsOf(d)
	local t = {}
	for _, it in ipairs(d.items or {}) do
		if type(it) == "table" and it.id ~= "Rudder" then
			table.insert(t, tostring(it.id))
		end
	end
	table.sort(t)
	return table.concat(t, ",")
end
local OLD_ROW_IDS, OLD_DINGHY_IDS = idsOf(oldRowboat()), idsOf(oldDinghy())
function P.Shrink(d)
	if type(d) ~= "table" or d.v ~= 2 or type(d.hull) ~= "table" or type(d.hull.nodes) ~= "table" or #d.hull.nodes ~= #OLD_HULL then
		return nil
	end
	for i, nd in ipairs(OLD_HULL) do
		local o = d.hull.nodes[i]
		if type(o) ~= "table" or o.z ~= nd[1] or o.w ~= nd[2] or o.d ~= nd[3] then
			return nil
		end
	end
	local ids = idsOf(d)
	local nd
	if ids == OLD_ROW_IDS then
		nd = rowboat(d.name)
	elseif ids == OLD_DINGHY_IDS then
		nd = dinghy(d.name)
	else
		return nil
	end
	nd.name = type(d.name) == "string" and d.name or nd.name
	nd.hull.material = d.hull.material or nd.hull.material
	if type(d.paint) == "table" then
		nd.paint = table.clone(d.paint)
	end
	local cost = ShipHull.Cost(nd)
	nd.gift = table.clone(d.gift or cost)
	nd.paid = table.clone(d.paid or cost)
	return nd
end

-- 0.1.292 (owner: Sloop / Galleon x1.5): a bought Sloop / Galleon still on the old hull with the old preset's parts
-- (or those minus the 0.1.287 Galley Stove: bought on 0.1.285 / 0.1.286) becomes the new big one: same name, paint,
-- hull material and what was paid; whatever the bigger ship costs on top (more hull, the stove) is a gift, so SAVE
-- never bills it and taking it apart never pays it out. Customised ships are left alone (still load, old size).
local OLD_BIG = {}
local OLD_PROPS = { Barrel = 2, Crate = 2 } -- 0.1.297: loose deck props of the presets before 0.1.280
for _, f in ipairs({ { "Sloop", oldSloop }, { "Galleon", oldGalleon } }) do
	local d = f[2]()
	local count = {}
	for _, it in ipairs(d.items) do
		if it.id ~= "Rudder" then
			count[it.id] = (count[it.id] or 0) + 1
		end
	end
	table.insert(OLD_BIG, { id = f[1], nodes = d.hull.nodes, count = count })
end
function P.OldDesign(id) -- the pre-x1.5 preset (tests, P.Grow)
	return id == "Sloop" and oldSloop() or id == "Galleon" and oldGalleon() or nil
end
function P.Grow(d)
	if type(d) ~= "table" or d.v ~= 2 or type(d.hull) ~= "table" or type(d.hull.nodes) ~= "table" or type(d.items) ~= "table" then
		return nil
	end
	for _, old in ipairs(OLD_BIG) do
		local same = #d.hull.nodes == #old.nodes
		for i, nd in ipairs(old.nodes) do
			local o = d.hull.nodes[i]
			same = same and type(o) == "table" and o.z == nd.z and o.w == nd.w and o.d == nd.d
		end
		if same then
			local count = {}
			for _, it in ipairs(d.items) do
				if type(it) == "table" and it.id ~= "Rudder" then
					count[it.id] = (count[it.id] or 0) + 1
				end
			end
			-- 0.1.297 (owner: "grow the older ones too"): a Sloop / Galleon bought before the H1 - H5 rooms (no Quarters /
			-- Stairs / Stove, one Bunk, a Barrel) grows as well: every part on it must be one the old preset has (no more of
			-- it than the preset), or a loose deck prop the older presets carried (OLD_PROPS). Extra guns / masts / other
			-- parts = a ship the player built up themselves: left alone.
			local match = true
			for id, n in pairs(count) do
				if n > math.max(old.count[id] or 0, OLD_PROPS[id] or 0) then
					match = false
				end
			end
			if not match then
				return nil
			end
			local nd = ShipHull.Clone(P.ById[old.id].design)
			nd.name = type(d.name) == "string" and d.name or nd.name
			nd.hull.material = d.hull.material or nd.hull.material
			if type(d.paint) == "table" then
				nd.paint = table.clone(d.paint)
			end
			local was, cost = ShipHull.Cost(d), ShipHull.Cost(nd)
			nd.paid = table.clone(d.paid or was)
			nd.gift = table.clone(d.gift or {})
			for k, v in pairs(cost) do
				local extra = v - (was[k] or 0)
				if extra > 0 then
					nd.paid[k] = (nd.paid[k] or 0) + extra
					nd.gift[k] = (nd.gift[k] or 0) + extra
				end
			end
			return nd, old.id
		end
	end
	-- 0.1.296 (owner: sails a little wider than the hull): a Sloop / Galleon from 0.1.292 - 0.1.295 (the x1.5 hull, masts
	-- still at width 1.8) gets the new fitted sail width on those masts; anything else on it is left as it is. The
	-- wider canvas costs more: the extra is a gift, as above.
	for _, id in ipairs({ "Sloop", "Galleon" }) do
		local nodes = P.ById[id].design.hull.nodes
		local same = #d.hull.nodes == #nodes
		for i, nd in ipairs(nodes) do
			local o = d.hull.nodes[i]
			same = same and type(o) == "table" and o.z == nd.z and o.w == nd.w and o.d == nd.d
		end
		if same then
			local nd = ShipHull.Clone(d)
			local widened = false
			for _, it in ipairs(nd.items) do
				if type(it) == "table" and ShipHull.IsMast(it.id) and type(it.z) == "number" and math.abs((it.sx or 1) - 1.8) < 0.01 then
					it.sx = ShipHull.SailFit(nd.hull, it.z)
					widened = true
				end
			end
			if not widened then
				return nil
			end
			local was, cost = ShipHull.Cost(d), ShipHull.Cost(nd)
			nd.paid = table.clone(d.paid or was)
			nd.gift = table.clone(d.gift or {})
			for k, v in pairs(cost) do
				local extra = v - (was[k] or 0)
				if extra > 0 then
					nd.paid[k] = (nd.paid[k] or 0) + extra
					nd.gift[k] = (nd.gift[k] or 0) + extra
				end
			end
			return nd, id
		end
	end
	return nil
end

-- 0.1.280 (Ship Home H2): a small rowboat / Dinghy saved on 0.1.279 (no bed yet) gets its Bedroll, as a gift
function P.AddBed(d)
	if type(d) ~= "table" or d.v ~= 2 or type(d.hull) ~= "table" or type(d.hull.nodes) ~= "table" or type(d.items) ~= "table" then
		return false
	end
	for _, hull in ipairs({ SMALL_HULL, DINGHY_HULL }) do
		local same = #d.hull.nodes == #hull
		for i, nd in ipairs(hull) do
			local o = d.hull.nodes[i]
			same = same and type(o) == "table" and o.z == nd[1] and o.w == nd[2] and o.d == nd[3]
		end
		if same then
			local Parts = require(Shared.Config.ShipParts).Parts
			for _, it in ipairs(d.items) do
				if type(it) == "table" and Parts[it.id] and Parts[it.id].bed then
					return false
				end
			end
			table.insert(d.items, 1, { id = "Bedroll", x = 0, y = 0, z = 0.7, r = 0, sx = 1, sy = 1, sz = 1 })
			for k, v in pairs(Parts.Bedroll.cost) do
				d.gift = d.gift or {}
				d.paid = d.paid or {}
				d.gift[k] = (d.gift[k] or 0) + v
				d.paid[k] = (d.paid[k] or 0) + v
			end
			return true
		end
	end
	return false
end

-- v0.25.154 (owner: "rebuild the ships we have"): old grid ships (v1) and the lumpy hulls fitted from them
-- (ShipHull.FromV1: every point "U", no bulwark, no stern rake) become the preset of their length. The new ship is a
-- gift; whatever the old one was worth beyond it stays refundable.
-- loose = the one-time pass on load: any hull without a bulwark counts (FromV1 never gave one; presets and new hulls do)
function P.IsOld(design, loose)
	if type(design) ~= "table" then
		return false
	end
	if design.v ~= 2 then
		return true
	end
	if loose ~= true or type(design.hull) ~= "table" then
		return false
	end
	if (design.hull.wall or 0) <= 0 then
		return true
	end
	-- the bare hull an empty slot used to start with ("Ship 2": helm + rudder, nothing to move it)
	if type(design.name) == "string" and design.name:match("^Ship %d+$") then
		local Parts = require(Shared.Config.ShipParts).Parts
		for _, it in ipairs(design.items or {}) do
			local def = Parts[it.id]
			if def and (def.thrust or def.oar) then
				return false
			end
		end
		return true
	end
	return false
end

function P.Rebuild(old)
	local fitted = old.v == 2 and old or ShipHull.FromV1(old)
	local n = fitted.hull.nodes
	local rows = n[#n].z / 4 + 1 -- old grid rows (4-stud cells), same size classes as before: Dinghy <= 7, Sloop <= 16 (v1 rows, before x1.5)
	local id = rows <= 7 and "Dinghy" or rows <= 16 and "Sloop" or "Galleon"
	local d = ShipHull.Clone(P.ById[id].design)
	d.name = type(old.name) == "string" and old.name or d.name
	local was = old.paid
	if old.name == "Little Dinghy" then
		was = {} -- the old free starter: nothing in it was paid for
	elseif not was then
		was = {}
		local Parts = require(Shared.Config.ShipParts).Parts
		for _, part in ipairs(old.parts or {}) do
			for k, v in pairs(Parts[part.id] and Parts[part.id].cost or {}) do
				was[k] = (was[k] or 0) + v
			end
		end
	end
	local cost = ShipHull.Cost(d)
	d.gift = table.clone(cost)
	d.paid = table.clone(cost)
	for k, v in pairs(was) do
		d.paid[k] = (d.paid[k] or 0) + v -- the old ship's real worth sits on top of the free new hull
	end
	for k, v in pairs(old.gift or {}) do
		d.paid[k] = math.max((d.paid[k] or 0) - v, d.gift[k] or 0) -- a free starter stays free
	end
	return d, id
end

-- what a design costs to buy outright: { beli = n, Wood = n } (other materials paid in Doubloons)
function P.Cost(design)
	local raw = ShipHull.Cost(design)
	local beli, wood = 0, 0
	for k, v in pairs(raw) do
		if k == "beli" then
			beli += v
		elseif k == "Wood" then
			wood += v
		else
			beli += v * P.MAT_BELI
		end
	end
	return { beli = beli, Wood = wood }
end

-- what a preset sells for at the Shipwright: its flat price (Dinghy), else its blocks
function P.PriceOf(e)
	return e.price and table.clone(e.price) or P.Cost(e.design)
end

-- self-check: every preset survives the server's sanitize, floats, stays upright and can sail
function P.Check()
	local ShipStats = require(Shared.Modules.ShipStats)
	local problems = {}
	for _, e in ipairs(P.List) do
		local clean, msg = ShipHull.Sanitize(e.design, "None")
		if not clean then
			table.insert(problems, e.id .. ": " .. tostring(msg))
		else
			if #ShipHull.Expand(clean) ~= #ShipHull.Expand(e.design) then
				table.insert(problems, e.id .. ": sanitize dropped items")
			end
			local st = ShipStats.Compute(clean, 0)
			if not st.valid then
				table.insert(problems, e.id .. ": " .. (st.problem or "not valid"))
			end
		end
	end
	return problems
end

return P
