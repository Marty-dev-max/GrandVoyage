-- Island Affinity (U4 Legends, docs/Plan-Legends.md sec 3): how much ONE island trusts you (Factions = the whole sea).
-- Saved as p.affinity[islandId] = 0..100, p.affinityMarks["<island>:<mark>"] = true (story / legend / mini / boss...).
-- Tiers: Hostile (the Townsfolk standing is Hostile or worse: Config/Factions, shops refuse at Hated as before),
--        Neutral 0, Friendly 40, Trusted 100.
-- Trusted needs the island's main story finished AND one Unique Scenario of that island finished: without both the
-- score stops at TrustedCap, with both it jumps to 100.
-- Server: Services/AffinityService. Client: Talents -> Standing (island rows), Shop prices (attribute IslandMult).
local A = {}

A.Max = 100
A.TrustedCap = 99 -- the most you can have before both Trusted marks are met

A.Tiers = { -- from the top: the first one whose `at` you reach (Hostile comes from the Townsfolk standing, not the score)
	{ id = "Trusted", at = 100, tier = 2, color = Color3.fromRGB(255, 215, 90) },
	{ id = "Friendly", at = 40, tier = 1, color = Color3.fromRGB(110, 220, 120) },
	{ id = "Neutral", at = 0, tier = 0, color = Color3.fromRGB(200, 200, 210) },
}
A.Hostile = { id = "Hostile", tier = -1, color = Color3.fromRGB(240, 140, 60) }
A.TierById = {}
for _, t in ipairs(A.Tiers) do
	A.TierById[t.tier] = t
end
A.TierById[-1] = A.Hostile

function A.TierOf(score)
	for _, t in ipairs(A.Tiers) do
		if (score or 0) >= t.at then
			return t
		end
	end
	return A.Tiers[#A.Tiers]
end

-- points per deed on THAT island (marks = once per island ever)
A.Gain = {
	QuestStep = 4, -- a main story step of that island done
	StoryDone = 20, -- the island's last story step done (mark "story", half of Trusted)
	Legend = 25, -- an ending of one of that island's Unique Scenarios (mark "legend", the other half)
	MiniFirst = 20, -- the island's mini boss, first kill (mark "mini")
	BossFirst = 15, -- the island's MVP boss, first kill (mark "boss")
	Deliver = 3, -- a trade with the island's Trader (home islands)
	DeliverPerDay = 5, -- ...counted at most this many times a day per island
	Spare = 2, -- you spared a monster that gave up there
	Ruthless = -15, -- you cut down a monster that had surrendered there
	Defend = 15, -- island events (U5): you defended the island
	Villager = -30, -- you hurt a villager (U5)
}

-- what each tier gives (Standing tab)
A.PriceMult = { [2] = 0.85, [1] = 0.85 } -- shop + sunk-ship repair on that island (on top of the Townsfolk price)
A.Effects = {
	[2] = "15% off shops + ship repair here, clear hints, home port (respawn here), secret stock in the shop.",
	[1] = "15% off shops + ship repair here. The locals tell you clearer hints about the island's secrets.",
	[0] = "They trade with you like any stranger. Finish their story, beat their mini boss, help them out.",
	[-1] = "The Townsfolk distrust you: prices are higher until your standing recovers.",
}
A.TrustedNeeds = "Trusted needs: the island's story done + one of its Unique Scenarios done."

-- Trusted only: the secret stock of that island's shop (accessories and wearables found nowhere else in a shop),
-- bought in the Shop window at the item's own price (Doubloons) with the island's discount. Ids = Config/Items.
A.SecretCommon = { "CompassCharm", "EchoConch" }
-- U5: pieces of the secret stock that cost Gems instead of Doubloons (the Echo Conch, docs/Plan-Legends.md sec 5)
A.SecretGems = { EchoConch = 400 }
A.Secret = {
	Daybreak = { "BeardDark", "ChiefFurMantle" },
	ConchBay = { "CapeNavy", "SunHat" },
	Marmalade = { "CapeGold", "CapePurple" },
	Honeyslope = { "BeardBrown", "TamerWhip" },
	Barracuda = { "SharkToothNecklace", "CapeCrimson" },
	Mikan = { "TangerinePin" },
	Epilogue = { "CapeSlate", "BeardGrey" },
	BastionRock = { "CapeNavy" },
	SmugglersHollow = { "CapeShadow" },
	ShackleReef = { "WardenKeyRing" },
	InkwellIsle = { "BeardBrown" },
	Whetstone = { "BeardDark" },
}

function A.SecretList(islandId)
	local out = {}
	for _, id in ipairs(A.SecretCommon) do
		table.insert(out, id)
	end
	for _, id in ipairs(A.Secret[islandId or ""] or {}) do
		if not table.find(out, id) then
			table.insert(out, id)
		end
	end
	return out
end

return A
