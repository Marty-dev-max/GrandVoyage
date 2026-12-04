-- SeaEvents (remake R4, 0.1.53, docs/Plan-Remake.md sec 5): one event at a time somewhere on the sea near players,
-- announced in chat and marked for everyone (workspace attribute "SeaEvent", client Controllers/SeaEvents).
--   Convoy  = a merchant ship (faction Town, no guns) is chased by pirate raiders. DEFEND: sink every raider while the
--             merchant floats -> everyone who hit a raider gets the merchant's thanks (Reward) + Town standing.
--             ROB: sink the merchant yourself -> its cargo (NPCShips Merchant drops) but the Town remembers.
--   Salvage = a wreck's cargo floats on the sea (crates + barrels), guarded by a ship or two. Sail your ship through a
--             crate (or swim to it) to haul it in.
--   Camp    = (0.1.73) pirates fortified a sandbar with gun towers that shell every ship in range. Bombard it with
--             your ship's cannons: when the last tower falls everyone who hit one gets the camp's loot (Reward).
-- Server: Services/SeaEventService. Edit the numbers here only.
local E = {}

E.FirstAfter = 150 -- seconds after the server starts
E.Every = 540 -- seconds between the end of one event and the start of the next
E.Duration = 600 -- an event that nobody finishes ends by itself
E.Kinds = { "Convoy", "Salvage", "Camp" } -- picked at random

E.Convoy = {
	name = "Convoy Under Attack",
	icon = "⚓",
	raiders = { 2, 2, 3 }, -- pirate raiders per tier
	leash = 260, -- event ships wander within this many studs of the spot
	-- per tier: what every defender (anyone who damaged a raider) gets once the last raider sinks
	reward = {
		{ beli = { 2500, 4000 }, exp = 1200, drops = { { "TideRune", 0.3, 1, 1 }, { "TreasureMap", 0.2, 1, 1 }, { "Spice", 0.8, 2, 4 }, { "SailCloth", 0.8, 2, 4 } } },
		{ beli = { 8000, 14000 }, exp = 6000, drops = { { "TideRune", 0.5, 1, 1 }, { "TreasureMap", 0.4, 1, 1 }, { "TidecoreShard", 0.5, 1, 2 }, { "SailCloth", 1, 3, 6 } } },
		{ beli = { 30000, 50000 }, exp = 24000, drops = { { "TideRune", 0.8, 1, 2 }, { "TreasureMap", 0.8, 1, 2 }, { "PureTidecore", 0.1, 1, 1 }, { "TidecoreShard", 1, 2, 3 } } },
	},
	rep = { Town = 6, Marine = 2 }, -- standing for defenders
}

E.Salvage = {
	name = "Shipwreck Salvage",
	icon = "📦",
	crates = { 8, 10, 12 }, -- per tier
	radius = 140, -- crates float within this many studs of the spot
	guards = { 1, 1, 2 }, -- NPC ships (random faction) around the wreck
	pickShip = 6, -- studs past your ship's hull that still scoops a crate
	pickSwim = 9, -- studs from a swimming character
	-- per tier, one crate's contents
	crate = {
		{ beli = { 300, 700 }, drops = { { "TideRune", 0.05, 1, 1 }, { "Wood", 0.7, 2, 4 }, { "SailCloth", 0.4, 1, 2 }, { "Gunpowder", 0.4, 1, 2 }, { "FreshFish", 0.4, 1, 3 }, { "TreasureMap", 0.03, 1, 1 } } },
		{ beli = { 1200, 2400 }, drops = { { "TideRune", 0.1, 1, 1 }, { "Wood", 0.8, 3, 6 }, { "IronIngot", 0.5, 1, 3 }, { "Gunpowder", 0.5, 2, 4 }, { "TidecoreShard", 0.08, 1, 1 }, { "TreasureMap", 0.06, 1, 1 } } },
		{ beli = { 4000, 8000 }, drops = { { "TideRune", 0.2, 1, 1 }, { "IronIngot", 0.8, 2, 5 }, { "TidecoreShard", 0.25, 1, 2 }, { "TreasureWood", 0.06, 1, 1 }, { "TreasureMap", 0.12, 1, 1 } } },
	},
}

E.Camp = {
	name = "Pirate Camp Bombardment",
	icon = "💣",
	towers = { 3, 4, 5 }, -- gun towers per tier
	towerHp = { 700, 2600, 9000 }, -- about one ship of that tier each
	sandRadius = 44, -- the sandbar
	hitPad = 7, -- studs past a tower's middle that a cannonball's splash still counts
	fireRange = 230, -- towers shoot at player ships this close to them
	fireEvery = { 5.5, 4.5, 3.5 }, -- s between one tower's shots
	fireDamage = { 45, 75, 120 }, -- like that tier's pirate ships
	garrison = { "ClownGrunt", "ArmadaRaider", "SawfolkRaider" }, -- 0.1.74: pirates on the sandbar, per tier
	meleeMult = 0.5, -- a blade or fist on a tower's stilts does this x your ATK (cannons are the real way)
	garrisonCount = { 3, 4, 5 }, -- they do not respawn; land and fight them for their drops
	reward = {
		{ beli = { 3000, 5000 }, exp = 1500, drops = { { "TideRune", 0.4, 1, 1 }, { "TreasureMap", 0.3, 1, 1 }, { "Gunpowder", 1, 3, 6 }, { "IronIngot", 0.6, 1, 3 } } },
		{ beli = { 10000, 16000 }, exp = 7000, drops = { { "TideRune", 0.6, 1, 1 }, { "TreasureMap", 0.5, 1, 1 }, { "TidecoreShard", 0.6, 1, 2 }, { "Gunpowder", 1, 4, 8 } } },
		{ beli = { 34000, 56000 }, exp = 26000, drops = { { "TideRune", 0.9, 1, 2 }, { "TreasureMap", 0.9, 1, 2 }, { "PureTidecore", 0.12, 1, 1 }, { "TidecoreShard", 1, 2, 3 } } },
	},
	rep = { Marine = 6, Town = 3 }, -- standing for everyone who hit a tower
}

return E
