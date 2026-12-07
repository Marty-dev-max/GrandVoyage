-- Coast batteries (phase O8, docs/Plan-Origins-v2.md sec 3.2, owner 7 Dec 2026): faction strongholds whose shore guns
-- shoot at SHIPS that sail in, by the ship's faction and the captain's standing with the fort's owner. No invisible
-- walls: anyone may come, but an unwelcome ship is warned, then shelled. The server decides, never the looks.
-- Server: Services/CoastBatteryService (spawns the guns at runtime, aims, fires, HP + rebuild). Client:
-- Controllers/CoastBatteries (turrets track their Target, muzzle flash + smoke, flag dip).
--
-- Gun spots are island-LOCAL, unscaled and unturned: the same frame as World/OriginIslands.lua (x, z around the island
-- center, +Z = the front that faces Daybreak, shore at about the island's raw radius: 150, Rumhold 260). WorldScale + the island's
-- yaw are applied at runtime, so O2 (Rumhold expansion, lane S6) can move a gun by editing its numbers here only.
-- Not baked into the map: WorldBuilder.WORLD_VERSION does not change when this file does.
local C = {}

-- what the battery does to an approaching ship (index = hostility level, see C.Level)
C.LevelNames = { [0] = "Friendly", [1] = "Neutral", [2] = "Unfriendly", [3] = "Hostile" }
C.UnfriendlyScore = -10 -- a Neutral standing at or below this score counts as Unfriendly (RepService tiers have no such step)

C.Tick = 0.5 -- s between AI steps
C.ApproachCos = math.cos(math.rad(55)) -- "heading in": the bow points within this angle of the island center
C.InnerZone = 60 -- studs off the shore: a ship this close counts as coming in whichever way it points (the harbor)
C.WarnZone = 400 -- studs off the shore: Unfriendly ships get one warning shot here
C.CloseZone = 150 -- studs off the shore: an Unfriendly ship that keeps coming is shelled for real from here
C.FireZone = 400 -- studs off the shore: Hostile ships are shelled from here
C.WarnAgain = 90 -- s before the same ship can be warned again (it turned back, then came in again)
C.SaluteZone = 320 -- studs off the shore: friendly ships coming in get a flag dip...
C.SaluteEvery = 120 -- ...at most this often per ship
C.ShellSpeed = 95 -- studs/s along the ground: slow arcs, the landing marker shows the whole flight
C.Lead = 0.8 -- how much of the ship's travel during the flight the gunners aim ahead (1 = perfect lead)
C.Scatter = 9 -- studs of random miss on each shell
C.SplashRadius = 15 -- a shell holes a ship whose deck lies within this of the landing spot
C.WarnAhead = 45 -- studs past the bow the warning shot lands (always in open water, never on the ship)
C.AggroSeconds = 120 -- whoever damages a battery is shelled by that island's guns this long, whatever their standing
C.RegenAfter = 120 -- s without a hit: a damaged battery is patched back to full
C.RebuildSeconds = 600 -- a destroyed battery is rebuilt after 10 min
C.DestroyRep = -12 -- standing with the fort's owner, for everyone who damaged a battery that went down
C.MeleeMult = 1.0 -- a player who lands and hits the gun by hand: ATK x this

-- gun types (voxel parts built in code by CoastBatteryService)
C.Types = {
	-- Marine: white stone emplacement on the harbor wall, a stepped metal dome turret with twin barrels
	-- damage per shell = damage + pct x the ship's max HP (a starter boat has ~1550 HP, a big galleon ~28700)
	Dome = { hp = 2400, damage = 55, pct = 0.03, shells = 2, reload = 6, range = 480, arc = 80, barrelLen = 8 },
	-- Pirate: an old ship's long gun on a wooden carriage, set on a wreck or a cliff stack
	Salvage = { hp = 1800, damage = 85, pct = 0.045, shells = 1, reload = 7, range = 460, arc = 85, barrelLen = 7 },
}

-- strongholds: island id -> owner faction (Config/Factions key), the guns' look and their spots
-- gun = { x, z (island-local raw studs), base = "wall" | "bastion" | "wreck" | "cliff", lift = extra studs up (optional) }
C.Forts = {
	{
		island = "BastionRock", owner = "Marine", name = "Bastion Rock", type = "Dome",
		-- 0.1.163 (Navy Branch 167, World/OriginIslands bastionRock, radius 230): four on the sea wall's round bastions
		-- (base "bastion" = no wall stubs: the wall is real), two on the side shores, two on the back cliffs
		guns = {
			{ x = -110, z = 244, base = "bastion" }, { x = 110, z = 244, base = "bastion" }, -- the wall's corner bastions
			{ x = -62, z = 258, base = "bastion" }, { x = 62, z = 258, base = "bastion" }, -- either side of the sea gate
			{ x = -214, z = 92, base = "wall" }, { x = 214, z = 92, base = "wall" }, -- the side shores
			{ x = -150, z = -166, base = "wall" }, { x = 150, z = -166, base = "wall" }, -- the back cliffs
		},
	},
	{
		-- Rumhold (id ShackleReef, O2 0.1.129: radius 260, the town bay in the front between two cliff headlands,
		-- World/OriginIslands): guns on the headland cliffs and on wreck chunks either side of the bay mouth (the boom
		-- chain runs between them at z 232), one on the east cliffs, one on the reef past the prison hulk at the tip
		island = "ShackleReef", owner = "Pirate", name = "Rumhold", type = "Salvage",
		guns = {
			{ x = -110, z = 212, base = "cliff" }, { x = 110, z = 212, base = "cliff" }, -- the headlands over the bay mouth
			{ x = -56, z = 256, base = "wreck" }, { x = 56, z = 256, base = "wreck" }, -- wreck chunks in the bay mouth
			{ x = 236, z = -70, base = "cliff" }, -- the east cliffs
			{ x = -64, z = -268, base = "wreck" }, -- out on the reef past the prison hulk
		},
	},
}

-- island-local raw (x, z) -> world (x, z): the transform WorldBuilder.placeIsland applies to the built island
-- (scale S = Islands.Scale around the island center, then the island's yaw; island.x / z are already scaled)
function C.WorldXZ(island, lx, lz, S)
	local yaw = island.yaw or 0
	local x, z = lx * (S or 1), lz * (S or 1)
	local c, s = math.cos(yaw), math.sin(yaw)
	return island.x + c * x + s * z, (island.z or 0) - s * x + c * z
end

-- hostility level 0..3 from the facts the server gathers (pure: tools/test.luau checks it offline)
-- o = { owner, tier = RepTier_<owner> (-2..2), score = RepService.Score, shipFaction = ship attr Faction,
--       enemy = Factions.Enemy[owner], grudge = per-island grudge 0..4 (O7, sec 3.1), raised = a forced minimum (aggro),
--       test = a Dev tab override level }
function C.Level(o)
	if o.test then
		return o.test
	end
	local level
	local ownSide = o.shipFaction ~= nil and o.shipFaction == o.owner
	if ownSide or (o.tier or 0) >= 1 then
		level = 0 -- the fort's own side, or a Friendly+ standing: never shot at
	elseif (o.tier or 0) <= -1 then
		level = 3
	else
		level = (o.score or 0) <= C.UnfriendlyScore and 2 or 1
	end
	-- a ship under the enemy's flag is trusted one step less (a Neutral Marine ship sailing on the pirate haven is warned)
	if level >= 1 and o.enemy and o.shipFaction == o.enemy then
		level = math.min(3, level + 1)
	end
	if (o.grudge or 0) >= 4 then -- O7 grudge step 4: the whole island hunts you, the guns too
		level = 3
	end
	if o.raised then
		level = math.max(level, o.raised)
	end
	return level
end

return C
