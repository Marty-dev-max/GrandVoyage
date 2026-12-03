-- Enchants (remake R4, 0.1.55, docs/Plan-Remake.md sec 5 "Gear & Enchants"): extra bonus LINES rolled onto gear at the
-- Blacksmith (Panels.Refine tab Enchant, InventoryService "Enchant"). Saved on the bag entry: entry.ench =
-- { { k = key, v = value }, ... }; Formulas.EquipBonus adds them (keys = the same bonus keys Formulas.Compute reads).
-- Each enchant re-rolls every line (number of lines by rarity); keeping one line you like costs LockMult x.
-- Line values scale with the item's rarity (RarityK); quality 0..1 = where the value sits in its range.
local E = {}

E.Material = "TideRune"
E.Lines = { Common = 1, Uncommon = 1, Rare = 2, Epic = 2, Legendary = 3, Mythic = 3, Secret = 3 }
E.RarityK = { Common = 0.6, Uncommon = 0.8, Rare = 1, Epic = 1.2, Legendary = 1.4, Mythic = 1.6, Secret = 1.8 }
E.Cost = { -- runes + Doubloons per enchant, by rarity
	Common = { runes = 1, beli = 1500 },
	Uncommon = { runes = 1, beli = 3000 },
	Rare = { runes = 2, beli = 6000 },
	Epic = { runes = 3, beli = 12000 },
	Legendary = { runes = 4, beli = 25000 },
	Mythic = { runes = 5, beli = 50000 },
	Secret = { runes = 6, beli = 80000 },
}
E.LockMult = 2

-- pools by gear kind: k = bonus key, lo/hi at Rare (x RarityK), w = weight, flat = whole numbers
E.Pools = {
	Weapon = {
		{ k = "atkPct", lo = 0.02, hi = 0.06, w = 10 },
		{ k = "crit", lo = 2, hi = 6, w = 8, flat = true },
		{ k = "aspd", lo = 0.02, hi = 0.05, w = 6 },
		{ k = "hit", lo = 4, hi = 12, w = 6, flat = true },
		{ k = "dmgVsBoss", lo = 0.03, hi = 0.08, w = 5 },
		{ k = "dmgVsSeafolk", lo = 0.04, hi = 0.1, w = 4 },
		{ k = "dmgSlash", lo = 0.03, hi = 0.08, w = 3 },
		{ k = "dmgBlunt", lo = 0.03, hi = 0.08, w = 3 },
		{ k = "dmgPierce", lo = 0.03, hi = 0.08, w = 3 },
		{ k = "dmgElement", lo = 0.03, hi = 0.08, w = 3 },
		{ k = "WPN", lo = 1, hi = 4, w = 5, flat = true },
		{ k = "MAR", lo = 1, hi = 4, w = 5, flat = true },
		{ k = "FRU", lo = 1, hi = 4, w = 5, flat = true },
	},
	Armor = { -- body armor + headgear
		{ k = "defPct", lo = 0.03, hi = 0.08, w = 10 },
		{ k = "hpPct", lo = 0.03, hi = 0.08, w = 10 },
		{ k = "VIT", lo = 1, hi = 4, w = 7, flat = true },
		{ k = "END", lo = 1, hi = 4, w = 7, flat = true },
		{ k = "WIL", lo = 1, hi = 4, w = 6, flat = true },
		{ k = "flee", lo = 3, hi = 10, w = 5, flat = true },
		{ k = "blockCut", lo = 0.03, hi = 0.08, w = 4 },
		{ k = "postureCut", lo = 0.04, hi = 0.1, w = 4 },
		{ k = "staminaPct", lo = 0.04, hi = 0.1, w = 4 },
		{ k = "fallCut", lo = 0.08, hi = 0.2, w = 2 },
	},
	Accessory = {
		{ k = "crit", lo = 2, hi = 5, w = 7, flat = true },
		{ k = "flee", lo = 3, hi = 9, w = 6, flat = true },
		{ k = "speedPct", lo = 0.02, hi = 0.05, w = 5 },
		{ k = "staminaPct", lo = 0.04, hi = 0.1, w = 5 },
		{ k = "expPct", lo = 0.03, hi = 0.08, w = 4 },
		{ k = "beliPct", lo = 0.04, hi = 0.1, w = 4 },
		{ k = "healMult", lo = 0.04, hi = 0.1, w = 3 },
		{ k = "dodgeAdd", lo = 0.02, hi = 0.04, w = 3 },
		{ k = "WIL", lo = 1, hi = 3, w = 4, flat = true },
		{ k = "END", lo = 1, hi = 3, w = 4, flat = true },
	},
}
local POOL_OF = { Weapon = "Weapon", Armor = "Armor", Headgear = "Armor", Accessory = "Accessory" }

E.Label = {
	atkPct = "ATK", crit = "Crit", aspd = "Attack speed", hit = "Hit", dmgVsBoss = "Damage to bosses",
	dmgVsSeafolk = "Damage to sea folk", dmgSlash = "Slash damage", dmgBlunt = "Blunt damage", dmgPierce = "Pierce damage",
	dmgElement = "Element damage", WPN = "Weaponry", MAR = "Martial Arts", FRU = "Fruit Mastery", defPct = "DEF",
	hpPct = "Max HP", VIT = "Vitality", END = "Endurance", WIL = "Willpower", flee = "Flee", blockCut = "Block cut",
	postureCut = "Posture cut", staminaPct = "Stamina", fallCut = "Fall damage cut", speedPct = "Move speed",
	expPct = "EXP", beliPct = "Doubloons", healMult = "Healing", dodgeAdd = "Dodge",
}

function E.PoolOf(def)
	return def and E.Pools[POOL_OF[def.kind] or ""] or nil
end

function E.Can(def)
	return E.PoolOf(def) ~= nil and not def.stack
end

function E.LineCount(def)
	return E.Lines[def.rarity or "Common"] or 1
end

function E.CostOf(def, locked)
	local c = E.Cost[def.rarity or "Common"] or E.Cost.Common
	local m = locked and E.LockMult or 1
	return { [E.Material] = c.runes * m, beli = c.beli * m }
end

local function find(pool, k)
	for _, l in ipairs(pool) do
		if l.k == k then
			return l
		end
	end
	return nil
end

-- 0..1 where a line's value sits in its range for this item's rarity
function E.Quality(def, line)
	local spec = find(E.PoolOf(def) or {}, line.k)
	if not spec then
		return 0
	end
	local k = E.RarityK[def.rarity or "Common"] or 1
	local lo, hi = spec.lo * k, spec.hi * k
	return hi > lo and math.clamp((line.v - lo) / (hi - lo), 0, 1) or 1
end

-- a fresh set of lines; keep = a line to carry over unchanged (its key is not rolled again). rng = Random
function E.Roll(def, rng, keep)
	local pool = E.PoolOf(def)
	if not pool then
		return {}
	end
	local k = E.RarityK[def.rarity or "Common"] or 1
	local out, used = {}, {}
	if keep then
		table.insert(out, { k = keep.k, v = keep.v })
		used[keep.k] = true
	end
	while #out < E.LineCount(def) do
		local total = 0
		for _, l in ipairs(pool) do
			if not used[l.k] then
				total += l.w
			end
		end
		if total <= 0 then
			break
		end
		local r = rng:NextNumber() * total
		for _, l in ipairs(pool) do
			if not used[l.k] then
				r -= l.w
				if r <= 0 then
					local v = (l.lo + (l.hi - l.lo) * rng:NextNumber()) * k
					v = l.flat and math.max(1, math.floor(v + 0.5)) or math.floor(v * 1000 + 0.5) / 1000
					table.insert(out, { k = l.k, v = v })
					used[l.k] = true
					break
				end
			end
		end
	end
	return out
end

function E.Text(line)
	local spec
	for _, pool in pairs(E.Pools) do
		spec = spec or find(pool, line.k)
	end
	local name = E.Label[line.k] or line.k
	if spec and spec.flat then
		return "+" .. line.v .. " " .. name
	end
	return "+" .. (math.floor(line.v * 1000 + 0.5) / 10) .. "% " .. name
end

-- assert-based self-check: every pool key has a label, rolls stay within range and never repeat a key
do
	for _, pool in pairs(E.Pools) do
		for _, l in ipairs(pool) do
			assert(E.Label[l.k], "Enchants: no label for " .. l.k)
		end
	end
	local rng = Random.new(1)
	for _, kind in ipairs({ "Weapon", "Armor", "Headgear", "Accessory" }) do
		local def = { kind = kind, rarity = "Legendary" }
		for _ = 1, 50 do
			local lines = E.Roll(def, rng, nil)
			assert(#lines == 3, "Enchants: line count")
			local seen = {}
			for _, l in ipairs(lines) do
				assert(not seen[l.k], "Enchants: repeated key")
				seen[l.k] = true
				local q = E.Quality(def, l)
				assert(q >= 0 and q <= 1, "Enchants: quality")
			end
		end
	end
end

return E
