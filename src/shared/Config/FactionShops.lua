-- O3 (0.1.147-remake, docs/Plan-Origins-v2.md sec 3): the faction shops on the two Origin home islands.
--   Black Market (Rumhold, role BlackMarket): General Store goods minus Seastone, plus pirate goods (powder bombs,
--     powder kegs, the Captain's Log), Gunpowder 20% off. Priced by your PIRATES standing, not the townsfolk's, so
--     a player the towns hate (Town: Hated) still shops here.
--   Navy Commissary (Bastion Rock, role Commissary): General Store goods plus Marine supplies (the Seastone Shackle
--     Charm, cheaper musket shot / bandages / repair kits). Priced by your MARINES standing.
--   The Fence (Rumhold, role Fence): buys plunder at a better rate than a town shop (town = 50%).
--   Rogue Smith (Rumhold's Blacksmith): refine / enchant Doubloons x SmithMult.
-- Standing tier (-2..2, Config/Factions): Hated = the Commissary and the Fence refuse you; the rest set the price.
-- 0.1.465 (owner: "ใน Black Market ต่อให้ Pirates Hated หรือใคร Hated ก็ตามก็จะยังซื้อได้อยู่"): the Black Market
-- (open = true) never refuses on standing: Hated pays the Hostile price. Same for every conch line that sells its
-- stock (the Haven tab and the SHOP fallback, Config/EchoConch). The Fence (it buys, not sells) keeps its gate.
-- Server: InventoryService (FactionBuy / FenceSell, Refine / Enchant) . Client: Panels.FactionShop / Panels.Fence.
local S = {}

S.Shops = {
	BlackMarket = {
		name = "Black Market",
		island = "ShackleReef",
		faction = "Pirate",
		icon = "💀",
		color = Color3.fromRGB(200, 70, 60),
		drop = { "SeastoneBracer" }, -- no Seastone in a pirate den
		extra = { "PowderBomb", "PowderKeg", "CaptainsLog" },
		mult = { Gunpowder = 0.8 },
		open = true, -- 0.1.465 (owner): sells to anyone, Hated pays the Hostile price (TierMult[-1])
		refuse = "Not to you. Get off my island.", -- (unused while open; was said when your standing is Hated, 0.1.176)
	},
	Commissary = {
		name = "Marine Commissary",
		island = "BastionRock",
		faction = "Marine",
		icon = "⚓",
		color = Color3.fromRGB(70, 120, 220),
		drop = {},
		extra = { "SeastoneShackle", "SeastoneCuffs", "CaptainsLog" }, -- F5b: handcuffs for arrests
		mult = { Ammo_Musket = 0.8, Bandage = 0.8, RepairKit = 0.85, PatchPlanks = 0.85 },
		refuse = "Marine stores are for friends of the Marines. Move along.", -- 0.1.176: was the pirate line
	},
}

-- price x by standing with the shop's faction (Honored -15% ... Hostile +25%); Hated (-2) = refused, except at an
-- open shop (the Black Market), where Hated pays the Hostile rate
S.TierMult = { [2] = 0.85, [1] = 0.93, [0] = 1, [-1] = 1.25 }

-- The Fence pays this share of an item's price (a town shop pays 0.5), by Pirates standing; Hated = refused.
-- Only plunder that no shop sells is listed (a shop item here would be buy-low / sell-high money).
S.Fence = {
	island = "ShackleReef",
	faction = "Pirate",
	rate = { [2] = 0.85, [1] = 0.8, [0] = 0.75, [-1] = 0.6 },
	goods = {
		"CutPurse", "WantedPoster", "MarineBadge", "TreasureMap", "IronIngot", "TidecoreShard", "TreasureWood",
		"GullFeather", "RustyShackle", "ArmorRivet", "ClownPaint",
	},
}

-- the Blacksmith on these islands charges x this many Doubloons (refine / enchant; materials unchanged)
S.SmithMult = { ShackleReef = 1.1 }

local stockCache = {}
-- the full list a shop sells: General Store goods (ItemDB.Shop order) minus `drop`, then `extra`
function S.Stock(shopId, generalStore)
	local shop = S.Shops[shopId]
	if not shop then
		return {}
	end
	if stockCache[shopId] then
		return stockCache[shopId]
	end
	local out = {}
	for _, id in ipairs(generalStore) do
		if not table.find(shop.drop, id) then
			table.insert(out, id)
		end
	end
	for _, id in ipairs(shop.extra) do
		if not table.find(out, id) then
			table.insert(out, id)
		end
	end
	stockCache[shopId] = out
	return out
end

-- the price multiplier for a standing at this shop; nil = refused (Hated at a shop that is not open)
function S.Mult(shopId, tier)
	local shop = S.Shops[shopId]
	if not shop then
		return nil
	end
	local k = S.TierMult[tier or 0]
	if not k and shop.open then
		k = S.TierMult[-1] -- 0.1.465: the Black Market sells to Hated players at the Hostile price
	end
	return k
end

-- Doubloons per unit; nil = refused (Hated)
function S.Unit(shopId, def, tier)
	local shop = S.Shops[shopId]
	local k = S.Mult(shopId, tier)
	if not shop or not k then
		return nil
	end
	return math.max(1, math.ceil((def.price or 0) * (shop.mult[def.id] or 1) * k))
end

-- Doubloons the Fence pays per unit; nil = not plunder / refused
function S.FenceUnit(def, tier)
	local r = S.Fence.rate[tier or 0]
	if not r or not table.find(S.Fence.goods, def.id) then
		return nil
	end
	return math.max(1, math.floor((def.price or 0) * r))
end

return S
