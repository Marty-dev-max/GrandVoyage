-- NPCShips: Marine and Pirate NPC ships in 3 tiers, each with different drops
-- Layouts are generated from length/width/masts/cannons in ShipService
-- 0.1.292 (owner: Sloop / Galleon x1.5 next to the characters): every sloop- and galleon-sized hull (length > 7) is x1.5
-- (tier 1 Dinghies keep 6 x 3); hp / damage / speed unchanged
local Ships = {
	-- Marines: drop shipbuilding materials (iron, gunpowder, badges)
	Marine1 = { faction = "Marine", tier = 1, name = "Marine Patrol Sloop", level = 15,
		length = 6, width = 3, masts = 1, cannons = 2, hp = 900, damage = 40, speed = 30, reload = 4.5,
		beli = { 800, 1500 }, exp = 600,
		drops = { { "IronIngot", 0.6, 1, 3 }, { "Gunpowder", 0.6, 1, 3 }, { "MarineBadge", 0.8, 2, 5 }, { "SteelOre", 0.4, 1, 2 }, { "FreshFish", 0.5, 1, 3 } } },
	Marine2 = { faction = "Marine", tier = 2, name = "Marine Frigate", level = 35,
		length = 16, width = 7, masts = 2, cannons = 6, hp = 3600, damage = 70, speed = 34, reload = 4,
		beli = { 3000, 6000 }, exp = 3500,
		drops = { { "IronIngot", 0.9, 3, 6 }, { "Gunpowder", 0.9, 3, 6 }, { "MarineBadge", 1, 5, 10 }, { "TidecoreShard", 0.25, 1, 2 }, { "MarineCoat", 0.05, 1, 1 }, { "FreshFish", 0.6, 2, 4 } } },
	Marine3 = { faction = "Marine", tier = 3, name = "Marine Battleship", level = 60,
		length = 25, width = 11, masts = 3, cannons = 12, hp = 12000, damage = 110, speed = 32, reload = 3.5,
		beli = { 12000, 22000 }, exp = 14000,
		drops = { { "IronIngot", 1, 6, 12 }, { "TidecoreShard", 0.6, 1, 3 }, { "PureTidecore", 0.06, 1, 1 }, { "MarineCaptainCard", 0.01, 1, 1 }, { "SeastoneShackle", 0.03, 1, 1 }, { "Hammer_Master", 0.01, 1, 1 } } },
	-- Pirates: drop lots of Beli, treasure and maps
	Pirate1 = { faction = "Pirate", tier = 1, name = "Pirate Dinghy", level = 15,
		length = 6, width = 3, masts = 1, cannons = 2, hp = 800, damage = 45, speed = 34, reload = 4.5,
		beli = { 1500, 2800 }, exp = 600,
		drops = { { "Wood", 0.8, 3, 6 }, { "SailCloth", 0.6, 1, 3 }, { "MeatOnBone", 0.6, 2, 4 }, { "FreshFish", 0.5, 1, 3 }, { "Spice", 0.4, 1, 2 } } },
	Pirate2 = { faction = "Pirate", tier = 2, name = "Pirate Brigantine", level = 35,
		length = 15, width = 7, masts = 2, cannons = 6, hp = 3200, damage = 75, speed = 38, reload = 4,
		beli = { 6000, 11000 }, exp = 3500,
		drops = { { "Wood", 1, 6, 10 }, { "SailCloth", 0.9, 3, 6 }, { "TreasureMap", 0.15, 1, 1 }, { "TidecoreShard", 0.2, 1, 1 }, { "FreshFish", 0.6, 2, 4 }, { "Spice", 0.5, 1, 3 } } },
	Pirate3 = { faction = "Pirate", tier = 3, name = "Pirate Galleon", level = 60,
		length = 24, width = 11, masts = 3, cannons = 12, hp = 11000, damage = 120, speed = 34, reload = 3.5,
		beli = { 25000, 45000 }, exp = 14000,
		drops = { { "TreasureMap", 0.6, 1, 2 }, { "TreasureWood", 0.25, 1, 1 }, { "PureTidecore", 0.06, 1, 1 }, { "PirateCaptainCard", 0.01, 1, 1 }, { "Sword_Master", 0.01, 1, 1 } } },
	-- R4 Sea Events (Config/SeaEvents Convoy): merchants (faction Town) carry no guns and no crew; sinking one = robbing
	-- its cargo (the Town remembers: Factions.Gain.Ship.Town). Never spawned by the segment spawner.
	Merchant1 = { faction = "Town", tier = 1, name = "Merchant Cog", level = 15, passive = true, noCrew = true, mast = "SmallMast", sailColor = "E8D8B0",
		length = 12, width = 6, masts = 1, cannons = 0, hp = 3000, damage = 0, speed = 20, reload = 99,
		beli = { 5000, 8000 }, exp = 800,
		drops = { { "Spice", 1, 3, 6 }, { "SailCloth", 1, 2, 5 }, { "Tangerine", 0.8, 3, 6 }, { "TreasureMap", 0.3, 1, 1 } } },
	Merchant2 = { faction = "Town", tier = 2, name = "Merchant Carrack", level = 35, passive = true, noCrew = true, mast = "SmallMast", sailColor = "E8D8B0",
		length = 18, width = 7, masts = 2, cannons = 0, hp = 12000, damage = 0, speed = 22, reload = 99,
		beli = { 16000, 26000 }, exp = 4000,
		drops = { { "Spice", 1, 5, 9 }, { "IronIngot", 1, 3, 6 }, { "TidecoreShard", 0.6, 1, 2 }, { "TreasureMap", 0.5, 1, 1 } } },
	Merchant3 = { faction = "Town", tier = 3, name = "Treasure Galleon", level = 60, passive = true, noCrew = true, mast = "SmallMast", sailColor = "F0D890",
		length = 24, width = 11, masts = 3, cannons = 0, hp = 60000, damage = 0, speed = 22, reload = 99,
		beli = { 60000, 90000 }, exp = 16000,
		drops = { { "TreasureMap", 1, 1, 2 }, { "TreasureWood", 0.4, 1, 1 }, { "PureTidecore", 0.15, 1, 1 }, { "TidecoreShard", 1, 2, 4 } } },
}

-- Tier weights per sea segment (index of the island just passed)
-- segment 1 = Daybreak -> Conch Bay ... segment 7 = after Epilogue Town
local SegmentTierWeights = {
	{ 1, 0, 0 },
	{ 0.85, 0.15, 0 },
	{ 0.6, 0.4, 0 },
	{ 0.3, 0.6, 0.1 },
	{ 0.15, 0.6, 0.25 },
	{ 0.05, 0.5, 0.45 },
	{ 0, 0.4, 0.6 },
}

-- 0.1.132 (owner): pirate ships fly the flag of the gang whose waters they sail in. Route island id -> a
-- Config/SailArt Island id; a ship on stretch i belongs to the gang of island i or i + 1 (picked at random), and
-- FreeChance of them are free pirates under the plain Jolly Roger (also every stretch with no gang near).
local Gangs = { Daybreak = "Bandits", Marmalade = "Confetti", Honeyslope = "NightCats", Barracuda = "Armada", Mikan = "Sawtooth" }

return {
	Ships = Ships,
	SegmentTierWeights = SegmentTierWeights,
	Gangs = Gangs,
	FreeChance = 0.2,
	-- 0.1.192 (owner): damage an NPC ship's cannons do to another NPC ship (Marines vs pirates, pirates vs merchants);
	-- 1 sank the gang ships in 1-2 min, so the duels now last several minutes. Players' shots are never scaled.
	NpcVsNpc = 0.2,
	MaxPerSegment = 3,
	SpawnInterval = 25,
	-- Ships v3 N4 (docs/Plan-Ships-v3.md sec 3): NPC sails draw by the wind like yours (Shared/Modules/Wind) but can't
	-- point into it: closer than NoGo (cos of bow vs wind) the sails luff to NoGoK. So a ship whose goal lies upwind
	-- beats toward it on a zigzag: close-hauled TackOff off the wind's eye, going about every TackEvery s. It tacks only
	-- when the goal is further than TackFrom. With no one to chase, they keep StormClear studs off a storm's edge.
	Sail = { NoGo = -0.75, NoGoK = 0.4, IntoWind = -0.6, TackOff = math.rad(50), TackEvery = 14, TackFrom = 150, StormClear = 120 },
	-- Ships v3 N4 sec 4 Dead in the Water: rig shot to 0 or the hull under HullBelow = the NPC ship strikes its colours
	-- (white flag, crew hands up, no more shots). At its helm: ROB (loot x RobMult, beli x RobMult, full EXP; Town / own
	-- faction standing down = Factions.Gain.Rob) or RELEASE (EXP x ReleaseExp, standing up = Factions.Gain.Spare).
	-- After the answer it lies still LeaveAfter s, then patches its rig (RigBack) and sails off for LeaveFor s and is
	-- gone. Nobody answers within Time s = the same. Sinking it is still allowed (normal loot, none after a ROB).
	-- Sea Event ships (convoys, guards) never yield.
	-- RECRUIT (owner, N4): the ship joins your fleet this voyage under your colours (crew flag / your faction's mark):
	-- hull patched to RecruitHull, rig to RigBack, EXP x ReleaseExp, its old side resents it (RecruitRep). At most
	-- MaxConsorts follow you; they sail off when you dock / sink / leave. Upkeep, loyalty and betrayal = N6.
	Yield = { HullBelow = 0.15, RobMult = 1.5, ReleaseExp = 0.5, Reach = 30, Time = 120, LeaveAfter = 15, RigBack = 0.3, LeaveFor = 45,
		MaxConsorts = 2, RecruitHull = 0.5, RecruitRig = 0.025, RecruitRep = { Own = -3 } },
	-- Ships v3 N4: an NPC ship a storm / whirlpool sinks leaves floating cargo (Crates by tier) for Life s; sail (Pick
	-- studs past your hull) or swim (PickSwim) through a crate for a share of that ship's drops + beli
	Wreck = { Crates = { 3, 4, 6 }, Life = 180, Pick = 14, PickSwim = 8, Radius = 45, Notify = 1500, CrateDrop = 0.5 },
}
