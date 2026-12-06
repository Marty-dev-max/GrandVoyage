-- Island events (U5 Legends, docs/Plan-Legends.md sec 4): like Sea Events, but on land. Every few minutes an island
-- that has players on it may be raided: bandits at the shop, beasts out of their grounds, raiders at the docks.
-- Beat every raider before the time runs out = the island is defended: every player who hurt a raider gets EXP,
-- Doubloons, Island Affinity (Config/Affinity Gain.Defend), Townsfolk standing, and the NPC REMEMBERS them
-- (p.saved["<island>:<role>"] = times; first time = a gift; a remembered shopkeeper sells cheaper on that island).
-- Saving merchants also counts for the Unique Scenario "The Merchant You Saved" (Legends kind "Defend").
-- Server: Services/IslandEventService. Client: Controllers/IslandEvents (light column + tag + banner).
local E = {}

E.FirstAfter = { 4 * 60, 7 * 60 } -- seconds after the server starts (per island, random in this range)
E.Every = { 12 * 60, 18 * 60 } -- then again after this long (only while players stand on the island)
E.Duration = 180 -- seconds to beat every raider
E.MaxAtOnce = 3 -- island events running at the same time on the server
E.Count = { base = 3, perPlayer = 1, max = 7 } -- raiders = base + perPlayer x (players on the island - 1)
E.HpMult = 1.2 -- raiders are a little tougher than the field monsters they are taken from
E.ExpMult = 1.5 -- reward EXP = the raiders' own EXP added up x this (on top of the kills themselves)
E.BeliPer = 120 -- reward Doubloons = this x the average raider level
E.Town = 2 -- Townsfolk standing for each defender
E.MemoryDiscount = 0.95 -- a shopkeeper you saved sells 5% cheaper on that island (on top of Affinity / Townsfolk)

-- kind -> name, the NPC role that remembers you, where it happens, which monsters raid (pick = "humanoid" | "beast")
E.Kinds = {
	ShopRaid = { name = "Raid on the Shop", role = "Shop", at = "npc", pick = "humanoid", radius = 18,
		start = "Bandits are raiding the shop!", saved = "The shop is safe!", lost = "The raiders made off with the shop's takings.",
		gift = { { "BigFeast", 3 } }, line = "You again! The one who saved my stall! For you, a little off everything." },
	FarmRaid = { name = "Beasts in the Fields", role = "Guide", at = "spawn", pick = "beast", radius = 22,
		start = "Beasts broke out of their grounds!", saved = "The fields are safe again!", lost = "The beasts trampled the fields and ran off.",
		gift = { { "SteelOre", 2 } }, line = "There's the one who drove the beasts off our fields! Good to see you." },
	DockRaid = { name = "Raiders at the Docks", role = "Shipwright", at = "dock", pick = "humanoid", radius = 20,
		start = "Raiders are looting the supply ship at the docks!", saved = "The supply ship is safe!", lost = "The raiders got away with the cargo.",
		gift = { { "RepairKit", 3 } }, line = "The dock hero! Your hull gets the good planks from now on." },
}
E.Order = { "ShopRaid", "FarmRaid", "DockRaid" }

return E
