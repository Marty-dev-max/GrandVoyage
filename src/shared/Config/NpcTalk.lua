-- Living NPCs (U7 Legends, docs/Plan-Legends.md sec 7). Server: Services/NpcTalkService. Client: Controllers/NpcTalk
-- (offer card + speech bubbles, Informant window, treasure X) and Controllers/NpcLife (profession idle gestures).
--  * Offers: walk past an NPC while something about you fits (low HP, an Epic+ weapon in hand, a high bounty, a
--    battered ship) and it calls out with an offer: a speech bubble + a small card with a button. One offer at a time,
--    each one rests Cooldown seconds per player. `when` names the checks in NpcTalkService.Check (all must pass).
--  * Rumors: the bar keepers (and the Informant) talk about what really happened on this server: who killed the last
--    boss (real name), Veterans still alive, World Firsts. Friendly+ islands add the clearer Scenario hints (LegendService).
--  * Informant: one per big island (next to its Tavern, else its Shop), spawned at server start. Sells Treasure Charts
--    (a dig spot on that island, Beli), decodes your Treasure Map items (better chest), and whispers Scenario hints
--    (Beli) or clear clues (Gems).
local T = {}

T.Range = 16 -- studs: an NPC this close may call out an offer
T.Tick = 1 -- seconds between two checks per player
T.Gap = 25 -- seconds between two offers for one player (any NPC)
T.Show = 14 -- seconds the offer card stays (and the server keeps it open)

-- when keys (NpcTalkService.Check): hpBelow (0..1 of max HP), rarityAtLeast (equipped weapon tier rank,
-- Rarity.Tiers rank: 4 = Epic), bountyAtLeast, shipBelow (your ship's HP share, ship within 250 studs),
-- levelAtMost, noHealItems (no food that heals in the bag), once (a flag: the offer is made only once per save)
T.Offers = {
	{
		id = "Patch",
		roles = { "Shop", "Tavern" },
		when = { hpBelow = 0.35 },
		lines = { "You're bleeding on my floor! Roast Shanks, half price, eat up.", "Easy there, friend. Something hot to eat? Half price." },
		button = "Buy 2 Roast Shanks",
		item = "RoastShank", qty = 2, priceMult = 0.5,
		cooldown = 180,
	},
	{
		id = "Freebie",
		roles = { "Shop", "Tavern" },
		when = { levelAtMost = 12, noHealItems = true, once = true },
		lines = { "First voyage? Nothing to eat in that bag... Here, on the house." },
		button = "Take 3 Meat on the Bone",
		item = "MeatOnBone", qty = 3, priceMult = 0,
		cooldown = 600,
	},
	{
		id = "MasterTouch",
		roles = { "Blacksmith" },
		when = { rarityAtLeast = 4 },
		lines = { "Now THAT is a blade. Bring me 3 Steel Ore and I'll give it a master's touch.", "Haven't seen steel like that in years. Let me tune it: 3 Steel Ore, and the next forge is safer." },
		button = "Give 3 Steel Ore + 1,500",
		cost = { beli = 1500, SteelOre = 3 },
		refineBonus = 0.12, -- + success on the next Forge of that weapon (once, within TouchSeconds)
		cooldown = 300,
	},
	{
		id = "Wanted",
		roles = { "Marine", "Guide" },
		when = { bountyAtLeast = 5000 },
		lines = { "Keep your head down, %s. Your face is on every Marine wall from here to the Line.", "A word of advice, %s: the Marines doubled the reward on you. Watch the harbor." },
		cooldown = 400, -- no button: a warning
	},
	{
		id = "Hull",
		roles = { "Shipwright" },
		when = { shipBelow = 0.6 },
		lines = { "That hull's taking water. Quick patch? Half her planks, right now.", "She's limping, captain. I can patch half of it before you blink." },
		button = "Patch 50% of the hull",
		shipPatch = 0.5, beliPerHp = 1.5,
		cooldown = 240,
	},
}
T.TouchSeconds = 900

-- world rumors (who says them, how often). %s fields are filled by NpcTalkService.rumor
T.Rumor = {
	Roles = { Tavern = true, Shop = true, Informant = true },
	Cooldown = 30, -- seconds per player
	BossFresh = 3600, -- a boss kill counts as news this long
	Lines = {
		Boss = { "Word is %s brought down %s on %s. Drinks were on them.", "%s took %s's head on %s. The whole harbor heard it." },
		Veteran = { "A %s on %s took down %s and walked away. Stay clear of it.", "That %s on %s? It's got %s's blood on it. Nobody's beaten it yet." },
		First = { "They say %s was the first to %s. First of anyone on this sea.", "Heard of %s? First on this sea to %s, and they never let us forget it." },
		Quiet = { "Quiet seas lately. Too quiet, if you ask me.", "Nothing new. Ships come, ships go." },
	},
}

-- the Informant
T.Informant = {
	Name = "Informant",
	Color = Color3.fromRGB(70, 60, 80),
	Hat = "bandana",
	Offset = 10, -- studs beside its Tavern / Shop
	ChartPrice = 400, -- Beli x island level^0.6 (a bought chart: a Silver chest)
	ChartTier = "Silver",
	MapTier = "Golden", -- decoding a Treasure Map item from your bag: a Golden chest
	LevelBoost = 1.3, -- dig rewards = Chests tier at the island level x this
	DigRange = 9, -- studs from the X
	DigSeconds = 1.5, -- hold to dig (client prompt)
	SpotTries = 40,
	SpotFromTown = 45, -- studs from any NPC
	SpotMaterials = { "Grass", "Sand", "Ground", "LeafyGrass", "Mud", "Pebble", "Rock", "Slate" },
	HintBeli = 600, -- a Scenario hint (half-told)
	ClueGems = 15, -- a clear clue (Gems; bound Gems allowed)
	Lines = { "Information's my trade. Maps, whispers... what'll it be?", "Psst. You look like someone who digs." },
}

-- O2 0.1.129: what the Rumhold haven NPCs say when you talk to them, until their shops open (phase O3, lane S3:
-- Black Market + Fence stock and prices by Pirates standing). Role -> lines (one picked at random, a speech bubble).
T.Haven = {
	BlackMarket = {
		"Gunpowder, bombs, things the Marines would rather you didn't own. Cheaper for friends of Rumhold.",
		"No questions asked, no receipts given.",
	},
	Fence = {
		"Plunder? I pay better than any town clerk. Show me what you took.",
		"Cargo, jewels, a captain's spyglass... I don't ask whose it was.",
	},
	Commissary = {
		"Rations, shot, bandages, Seastone. Marine prices for those the Marines trust.",
		"Sign for it, cadet. Every crate is counted.",
	},
	PirateChief = {
		"So the reef spat out another runaway. Rumhold takes anyone who pulls their weight.",
		"This bay is ours. Marines who sail in leave as driftwood. Mind you don't give me a reason.",
	},
}

return T
