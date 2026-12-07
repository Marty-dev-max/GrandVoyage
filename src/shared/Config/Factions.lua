-- Factions (remake R6 L2, docs/Plan-LivingWorld.md): who remembers what you did.
-- Standing per faction = p.rep[id] (-100..100) + the player's own side (JoinBonus) - a Marine's view of your bounty.
-- Tiers: Hated / Hostile / Neutral / Friendly / Honored (tier number -2..2, player attribute RepTier_<id>).
--   Friendly+ : that faction's monsters never start a fight with you and greet you ("AHOY!")
--   Hostile-  : they spot you from farther and attack even if they are normally passive ("IT'S YOU!")
--   Town      : shop prices (ShopMult), Hated = shops, smiths and taverns refuse you (WorldBuilder talkTo, L3)
-- Server: Services/RepService. Edit the numbers and the monster lists here only.
local F = {}

F.Order = { "Marine", "Pirate", "Town" }
F.Info = {
	Marine = { name = "Marines", icon = "anchor", color = Color3.fromRGB(90, 150, 230) },
	Pirate = { name = "Pirates & Outlaws", icon = "skull", color = Color3.fromRGB(220, 80, 70) },
	Town = { name = "Townsfolk", icon = "shop", color = Color3.fromRGB(235, 190, 90) },
}

F.Min, F.Max = -100, 100
F.JoinBonus = 40 -- a Marine player starts Friendly with the Marines, a Pirate player with the pirates
F.BountyPer = 2500 -- Marines think 1 point worse of you per this much bounty...
F.BountyMax = 40 -- ...at most this much
F.ForgiveEvery = 300 -- seconds online: every bad standing creeps 1 point back toward 0 (never above 0)

F.Tiers = { -- from the top: the first one whose `at` you reach
	{ id = "Honored", at = 60, tier = 2, color = Color3.fromRGB(255, 215, 90) },
	{ id = "Friendly", at = 25, tier = 1, color = Color3.fromRGB(110, 220, 120) },
	{ id = "Neutral", at = -24, tier = 0, color = Color3.fromRGB(200, 200, 210) },
	{ id = "Hostile", at = -59, tier = -1, color = Color3.fromRGB(240, 140, 60) },
	{ id = "Hated", at = -math.huge, tier = -2, color = Color3.fromRGB(235, 60, 60) },
}

-- what each standing does (shown in the Standing tab)
F.Effects = {
	[2] = "Their fighters greet you and never start a fight.",
	[1] = "Their fighters leave you alone unless you strike first.",
	[0] = "They treat you like any stranger.",
	[-1] = "They know your face: spotted from farther, attacked on sight.",
	[-2] = "Wanted by them: spotted from far away, attacked on sight.",
}
F.TownEffects = {
	[2] = "Shops sell to you 15% cheaper.",
	[1] = "Shops sell to you 7% cheaper.",
	[0] = "Normal shop prices.",
	[-1] = "Shopkeepers charge you 25% more.",
	[-2] = "Shops, smiths and taverns will not serve you at all.",
}
F.ShopMult = { [2] = 0.85, [1] = 0.93, [0] = 1, [-1] = 1.25, [-2] = 1.6 }
F.SightMult = { [-1] = 1.35, [-2] = 1.7 } -- hostile tiers: how much farther their fighters see you
F.Enemy = { Marine = "Pirate", Pirate = "Marine" } -- R6 L3: their monsters fight each other, NPC ships too
F.GreetEvery = 60 -- seconds between "AHOY!" greetings from the same monster

-- what each deed is worth (L1 records spared / robbed / ruthless; kills + sunk ships come from MonsterService / PvP)
F.Gain = {
	Kill = { Marine = { Marine = -3, Pirate = 1 }, Pirate = { Pirate = -2, Marine = 1, Town = 1 },
		Rogue = { Marine = 1, Town = 1 } }, -- owner (4 Dec 2026): putting down corrupt Marines pleases the honest ones
	Spare = { Town = 3, Own = 2 }, -- Own = the faction of the monster you spared
	Rob = { Town = -2, Own = -1 },
	Arrest = { Marine = 3, Town = 2, Own = -2 }, -- F5b: a Marine player arrests one that gave up (no loot)
	Ruthless = { Town = -8, Own = -5 }, -- cut down a monster that had surrendered
	Ship = { Marine = { Marine = -6, Pirate = 3 }, Pirate = { Pirate = -5, Marine = 3, Town = 2 }, Town = { Town = -10, Marine = -3, Pirate = 2 } }, -- Town = a robbed merchant (Sea Events)
}

-- monster id -> faction (beasts, sea monsters and mercenaries belong to nobody)
F.Of = {}
-- corrupt Marines (Conch Bay's rogue garrison): still Marine-side in fights (they clash with pirates, a Marine-friendly
-- player is left alone), but killing them counts as Gain.Kill.Rogue, not as attacking the Marines
F.Rogue = { MarineRecruit = true, MarineRifleman = true, SpoiledEnsign = true, AxeCaptain = true, NavyRaider = true } -- NavyRaider: an off-the-books squad (Relic Seeker)
for _, id in ipairs({ "MarineRecruit", "MarineRifleman", "SpoiledEnsign", "MarineElite", "MistSoldier", "MistCommodore", "AxeCaptain", "HulkJailer", "HulkWarden", "NavyRaider" }) do
	F.Of[id] = "Marine"
end
for _, id in ipairs({ "MountainBandit", "BanditChief", "GullThief", "GullBoss", "DockRat", "WharfKing", "TombRobber", "TombDigger", "ClownGrunt", "CircusAcrobat", "BeastTamer", "RingMaster", "CaptainConfetti", "NightCatPirate", "HypnoThug", "ClawCat", "SilentClaw", "ArmadaRaider", "StarvedPirate", "ArmoredGunner", "ArmadaAdmiral", "SharkfolkBrawler", "SawfolkRaider", "OctofolkBrute", "SawtoothOverlord" }) do
	F.Of[id] = "Pirate"
end

function F.TierOf(score)
	for _, t in ipairs(F.Tiers) do
		if score >= t.at then
			return t
		end
	end
	return F.Tiers[#F.Tiers]
end

F.TierById = {}
for _, t in ipairs(F.Tiers) do
	F.TierById[t.tier] = t
end

return F
