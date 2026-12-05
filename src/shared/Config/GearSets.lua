-- GearSets (R4 boss farm, 0.1.52-remake, owner): every big boss wears a SET of three pieces (Head = headgear,
-- Body = armor, Trinket = accessory). Each piece drops from that boss for every player who did enough damage
-- (MonsterService rewards: personal loot), and every such kill also pays Boss Seals of that boss, traded for a
-- piece of its set (InventoryService "SealTrade") so a long run of bad luck still ends in a piece.
-- Wearing 2 / 3 pieces of one set adds its bonus (keys Formulas.Compute reads: VIT .. FRU, hpPct, atkPct, defPct,
-- crit, flee, aspd, dmgVsBoss, dmgSlash/Blunt/Pierce/Element, staminaPct, speedPct, blockCut, postureCut ...).
-- Sets climb with the bosses' levels: farm the boss of your level band, move up when you outgrow it.
local S = {}

S.SealCost = 10 -- Boss Seals for one chosen piece of that boss's set
S.MinShare = 0.05 -- damage share of the boss's max HP you need for loot + a seal
S.MvpDropMult = 1.25 -- the top damager's drop chances x this

S.List = {
	-- 0.1.71 (backlog: nothing under Lv12): the Daybreak elite, so a fresh character has a set to chase (mini boss:
	-- MonsterService gives set minis the same personal loot + seals as big bosses, no MVP banner)
	{ id = "Ragmaw", name = "Ragmaw Set", boss = "BanditChief", level = 10, chance = 0.12, color = Color3.fromRGB(150, 105, 65),
		pieces = { "RagmawWarCap", "BanditHideJerkin", "ChiefFurMantle" },
		bonus = { [2] = { hpPct = 0.05, VIT = 2 }, [3] = { atkPct = 0.04, staminaPct = 0.08, dmgVsBoss = 0.04 } } },
	{ id = "Tidecaller", name = "Tidecaller Set", boss = "BaySerpent", level = 12, chance = 0.18, color = Color3.fromRGB(70, 190, 170),
		pieces = { "SerpentHood", "SerpentVest", "SerpentFangCharm" },
		bonus = { [2] = { hpPct = 0.06, END = 2 }, [3] = { staminaPct = 0.12, dmgVsBoss = 0.06 } } },
	{ id = "Garrison", name = "Garrison Set", boss = "AxeCaptain", level = 22, chance = 0.15, color = Color3.fromRGB(80, 120, 220),
		pieces = { "MarineCap", "MarineCoat", "CapeNavy" },
		bonus = { [2] = { defPct = 0.06, VIT = 3 }, [3] = { blockCut = 0.1, postureCut = 0.15, dmgVsBoss = 0.06 } } },
	{ id = "BigTop", name = "Big Top Set", boss = "CaptainConfetti", level = 32, chance = 0.13, color = Color3.fromRGB(170, 80, 240),
		pieces = { "ConfettiWig", "ConfettiJacket", "CapePurple" },
		bonus = { [2] = { WIL = 4, dodgeAdd = 0.04 }, [3] = { aspd = 0.06, crit = 5, dmgVsBoss = 0.08 } } },
	{ id = "Nightstalker", name = "Nightstalker Set", boss = "SilentClaw", level = 42, chance = 0.12, color = Color3.fromRGB(110, 90, 150),
		pieces = { "HushglassSpecs", "StalkerGarb", "CapeShadow" },
		bonus = { [2] = { flee = 10, speedPct = 0.04 }, [3] = { crit = 8, dmgSlash = 0.1, dmgVsBoss = 0.08 } } },
	{ id = "IronArmada", name = "Iron Armada Set", boss = "ArmadaAdmiral", level = 52, chance = 0.1, color = Color3.fromRGB(230, 190, 70),
		pieces = { "AdmiralCrown", "ArmadaPlate", "CapeCrimson" },
		bonus = { [2] = { atkPct = 0.06, VIT = 4 }, [3] = { defPct = 0.1, cannonDamage = 0.1, dmgVsBoss = 0.1 } } },
	{ id = "Sawtooth", name = "Sawtooth Set", boss = "SawtoothOverlord", level = 62, chance = 0.09, color = Color3.fromRGB(90, 130, 220),
		pieces = { "SawfinHelm", "SharkscaleMail", "SharkToothNecklace" },
		bonus = { [2] = { atkPct = 0.08, dmgBlunt = 0.08 }, [3] = { hpPct = 0.1, dmgVsSeafolk = 0.15, dmgVsBoss = 0.1 } } },
	{ id = "Mistborne", name = "Mistborne Set", boss = "MistCommodore", level = 72, chance = 0.08, color = Color3.fromRGB(200, 205, 225),
		pieces = { "MistTricorn", "MistGreatcoat", "CapeSlate" },
		bonus = { [2] = { WIL = 6, hpPct = 0.08 }, [3] = { atkPct = 0.1, defPct = 0.1, dmgVsBoss = 0.12 } } },
}

S.ById, S.ByBoss, S.OfItem = {}, {}, {}
for _, set in ipairs(S.List) do
	S.ById[set.id] = set
	S.ByBoss[set.boss] = set
	for _, item in ipairs(set.pieces) do
		assert(not S.OfItem[item], "GearSets: " .. item .. " is in two sets")
		S.OfItem[item] = set
	end
end

-- how a bonus reads to players
local LABEL = {
	hpPct = "Max HP %", atkPct = "ATK %", defPct = "DEF %", crit = "Crit", flee = "Flee", aspd = "Attack speed %",
	dmgVsBoss = "Damage to bosses %", dmgVsSeafolk = "Damage to sea folk %", dmgSlash = "Slash damage %", dmgBlunt = "Blunt damage %",
	dmgPierce = "Pierce damage %", dmgElement = "Element damage %", staminaPct = "Stamina %", speedPct = "Move speed %",
	blockCut = "Block cut %", postureCut = "Posture cut %", dodgeAdd = "Dodge %", cannonDamage = "Cannon damage %",
}
function S.Text(bonus)
	local parts = {}
	for k, v in pairs(bonus or {}) do
		local pct = string.sub(LABEL[k] or "", -1) == "%"
		local name = LABEL[k] and string.gsub(LABEL[k], " %%$", "") or k
		table.insert(parts, "+" .. (pct and math.floor(v * 100 + 0.5) .. "% " or v .. " ") .. name)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

-- { [setId] = pieces worn } from the equipped item ids
function S.Worn(itemIds)
	local n = {}
	for _, id in ipairs(itemIds) do
		local set = S.OfItem[id]
		if set then
			n[set.id] = (n[set.id] or 0) + 1
		end
	end
	return n
end

-- summed set bonus for the equipped item ids (2-piece bonus, plus the 3-piece one on top)
function S.Bonus(itemIds)
	local out = {}
	if true then return out end -- 0.1.81 (owner): no set bonuses, every piece only gives its own stats
	for setId, n in pairs(S.Worn(itemIds)) do
		local set = S.ById[setId]
		for need, bonus in pairs(set.bonus) do
			if n >= need then
				for k, v in pairs(bonus) do
					out[k] = (out[k] or 0) + v
				end
			end
		end
	end
	return out
end

return S
