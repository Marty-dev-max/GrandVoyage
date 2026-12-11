-- Talent cards (remake R3, docs/Plan-Remake.md sec 4; v2 0.1.83, docs/Plan-Talents-v2.md). Separate from the monster
-- cards that go into gear slots. Every base level up gives one pick: the server offers 3 cards (TalentService,
-- weighted by rarity, one leaning to your top Path) from the ones you qualify for, you keep 1. Kept for good; the
-- Store sells a Talent Reset (all picks back).
-- Groups: path (8 build Paths, ranks at 3/6/9 cards give a Path bonus, the Keystone needs rank 6), origin (only that
-- Origin, OriginLeak = rare offer for others, never the Oath), weapon (Weapon Arts: their bonus counts only while that
-- weapon type is equipped), mastery (Field Mastery cards).
-- need = { stats = { VIT = 10 }, any = { WPN = 15, MAR = 15 } (one of them), mastery = { Cook = 10 }, level = 10,
--   path = { Ironwall = 6 } } (stats are TOTAL attributes like the Stats window's TOTAL column).
-- bonus keys = Formulas.Compute bonus fields (fractions unless noted):
--   hpPct atkPct defPct aspd expPct beliPct dmgVsBoss shipSpeed shipHp cannonDamage reloadCut repairMult healMult
--   foodMult staminaPct staminaRegenPct speedPct itemCdCut weatherCut, flat: flee crit hit maxSp maxHp mdef matk FRU,
--   guard: blockCut postureCut parryAdd (s) fallCut dodgeAdd (s), damage types: dmgSlash dmgBlunt dmgPierce dmgElement,
--   specials: lastStand (under 30% HP), shipHitMult, burnKick, reviveHp,
--   v2 hooks (CombatService / MonsterService / StoreService...): firstHit (first hit on a target), mark (first hit marks
--   it 6 s, your hits on it +), execute (target under 20% HP), vsStronger (monster above your level), killshot (crit on a
--   target under 30% HP x(1+v)), bleedOnHit (chance to bleed 3 s), dotPct (your burns / bleeds / poisons +),
--   openVeins (foes with your DoT on them take +), twinHit (every 5th hit lands twice), bossSlow (hits slow bosses),
--   noMercy (fleeing / surrendering / downed foes take +), cheatDeath (cards; a lethal hit leaves 1 HP, once per
--   150 s / count), reflectBlock (blocked blow hurts the attacker), freeCast (cards; every (5 - n)th skill is free and
--   hits +25%), doubleBeli (chance a kill pays Doubloons twice), chestPct (chest EXP + Doubloons), trophy (per boss
--   kill ATK +v for 10 min, max 5), arrestDmg (vs players with a bounty), islandStack (ATK + DEF per island found,
--   max 15%), bountyAtk (ATK +1% per 10k bounty, max 12%).
-- Names are our own (never another game's talent / card names). Icons: each talent has its own `tal_<Id>` icon
-- (tools/gen_talent_icons.py); `icon` = the fallback until that one is uploaded.
local T = {}
local FruitsCfg = require(script.Parent.Fruits) -- 0.1.223 fruit cards (line names, Fruit Mastery)
local BounceNames = require(script.Parent.Bounce).Names -- 0.1.366: Bounce move names live in one table

T.Rarity = {
	Common = { weight = 70, color = Color3.fromRGB(205, 210, 220) },
	Rare = { weight = 25, color = Color3.fromRGB(80, 160, 255) },
	Epic = { weight = 7, color = Color3.fromRGB(190, 100, 255) },
	Legendary = { weight = 3, color = Color3.fromRGB(255, 196, 38) },
}
T.RarityOrder = { "Common", "Rare", "Epic", "Legendary" }

T.Offer = 3 -- cards per pick
T.MaxKeystones = 2 -- Legendary Path cards you may hold
T.MaxOaths = 1 -- Origin Legendary cards you may hold
T.OriginLeak = 0.05 -- chance per pick that one card comes from ANOTHER Origin's pool (never its Oath)
T.TrophyTime, T.TrophyMax = 600, 5
T.CheatDeathCd = 150

-- the 8 build Paths: rank = cards of that Path held; bonus at rank 3 / 6 / 9 (the value at that rank, not summed)
T.PathRanks = { 3, 6, 9 }
T.KeystoneRank = 6
T.Paths = {
	{ id = "Ironwall", name = "Ironwall", color = Color3.fromRGB(150, 170, 190), icon = "armor", desc = "Tank: HP, block, posture", key = "defPct", ranks = { 0.03, 0.06, 0.1 }, label = "DEF" },
	{ id = "Quickstep", name = "Quickstep", color = Color3.fromRGB(110, 220, 200), icon = "dash", desc = "Tempo: attack speed, dash, stamina", key = "aspd", ranks = { 0.02, 0.04, 0.07 }, label = "Attack speed" },
	{ id = "Deadeye", name = "Deadeye", color = Color3.fromRGB(240, 210, 90), icon = "crown", desc = "Precision: crits, HIT, big targets", key = "crit", ranks = { 2, 4, 7 }, label = "Crit", flat = true },
	{ id = "Bloodtide", name = "Bloodtide", color = Color3.fromRGB(220, 70, 80), icon = "flame", desc = "Bleeds, burns, poisons and fury", key = "dotPct", ranks = { 0.05, 0.1, 0.18 }, label = "Damage over time" },
	{ id = "Tidecaller", name = "Tidecaller", color = Color3.fromRGB(80, 150, 255), icon = "tide_rune", desc = "Element, Fruit and SP", key = "dmgElement", ranks = { 0.03, 0.06, 0.1 }, label = "Element damage" },
	{ id = "Lifeline", name = "Lifeline", color = Color3.fromRGB(120, 220, 120), icon = "medkit", desc = "Heals, food, second chances", key = "healMult", ranks = { 0.05, 0.1, 0.18 }, label = "Healing" },
	{ id = "Seafarer", name = "Seafarer", color = Color3.fromRGB(70, 190, 230), icon = "ship", desc = "Ships, cannons and crew", key = "shipHp", ranks = { 0.04, 0.08, 0.14 }, label = "Ship HP" },
	{ id = "Fortune", name = "Fortune", color = Color3.fromRGB(255, 190, 60), icon = "coin", desc = "Doubloons, EXP and chests", key = "beliPct", ranks = { 0.04, 0.08, 0.14 }, label = "Doubloons" },
}
T.PathById = {}
for _, pth in ipairs(T.Paths) do
	T.PathById[pth.id] = pth
end

T.List = {}
local function add(group, gid, list)
	for _, t in ipairs(list) do
		t[group] = gid
		table.insert(T.List, t)
	end
end
local function key(pathId)
	return { level = 25, path = { [pathId] = T.KeystoneRank } }
end

-- ===================== PATHS (8 x 10) =====================
add("path", "Ironwall", {
	{ id = "ThickHide", name = "Thick Hide", rarity = "Common", icon = "armor", need = { stats = { VIT = 8 } }, bonus = { hpPct = 0.06 }, text = "Max HP +6%" },
	{ id = "IronSkin", name = "Iron Skin", rarity = "Common", icon = "armor", need = { stats = { VIT = 6 } }, bonus = { defPct = 0.05 }, text = "DEF +5%" },
	{ id = "BulwarkBreath", name = "Bulwark Breath", rarity = "Common", icon = "armor", need = { stats = { END = 6 } }, bonus = { staminaRegenPct = 0.12, blockCut = 0.05 }, text = "Stamina refills 12% faster, blocked blows -5%" },
	{ id = "SteadyFooting", name = "Steady Footing", rarity = "Common", icon = "boots", need = {}, bonus = { postureCut = 0.1 }, text = "Posture fills 10% slower when you block" },
	{ id = "ShieldArm", name = "Shield Arm", rarity = "Rare", icon = "armor", need = { stats = { VIT = 15 } }, bonus = { blockCut = 0.2 }, text = "Blocked blows hurt 20% less" },
	{ id = "RootedStance", name = "Rooted Stance", rarity = "Rare", icon = "armor", need = { stats = { END = 18 } }, bonus = { postureCut = 0.25 }, text = "Posture fills 25% slower when you block" },
	{ id = "ToughAsNails", name = "Tough as Nails", rarity = "Rare", icon = "armor", need = { stats = { VIT = 20 } }, bonus = { defPct = 0.08, hpPct = 0.04 }, text = "DEF +8%, Max HP +4%" },
	{ id = "Unshaken", name = "Unshaken", rarity = "Epic", icon = "charm", need = { stats = { WIL = 25, VIT = 15 } }, bonus = { postureCut = 0.2, blockCut = 0.15 }, text = "Posture -20%, blocked blows -15%" },
	{ id = "Thornhide", name = "Thornhide", rarity = "Epic", icon = "armor", need = { stats = { VIT = 25 } }, bonus = { reflectBlock = 0.1, defPct = 0.04 }, text = "A monster you block takes 10% of its blow back, DEF +4%" },
	{ id = "LivingFortress", name = "Living Fortress", rarity = "Legendary", icon = "armor", need = key("Ironwall"), bonus = { reflectBlock = 0.2, blockCut = 0.1 }, text = "KEYSTONE: blocked blows hurt 10% less and 20% of them go back to the attacker" },
})
add("path", "Quickstep", {
	{ id = "SeaLegs", name = "Sea Legs", rarity = "Common", icon = "boots", need = {}, bonus = { speedPct = 0.04 }, text = "Move speed +4%" },
	{ id = "IronLungs", name = "Iron Lungs", rarity = "Common", icon = "dash", need = { stats = { END = 8 } }, bonus = { staminaPct = 0.15 }, text = "Stamina +15%" },
	{ id = "SecondWind", name = "Second Wind", rarity = "Common", icon = "dash", need = { stats = { END = 14 } }, bonus = { staminaRegenPct = 0.2 }, text = "Stamina refills 20% faster" },
	{ id = "LightStep", name = "Light Step", rarity = "Common", icon = "boots", need = { stats = { END = 12 } }, bonus = { flee = 8 }, text = "FLEE +8" },
	{ id = "FastHands", name = "Fast Hands", rarity = "Rare", icon = "knuckles", need = { any = { MAR = 18, WPN = 18 } }, bonus = { aspd = 0.06 }, text = "Attack speed +6%" },
	{ id = "SharpReflex", name = "Sharp Reflex", rarity = "Rare", icon = "charm", need = { stats = { WIL = 14 } }, bonus = { parryAdd = 0.06 }, text = "Parry window +0.06 s" },
	{ id = "Windmill", name = "Windmill", rarity = "Rare", icon = "dash", need = { stats = { END = 16 } }, bonus = { aspd = 0.04, speedPct = 0.03 }, text = "Attack speed +4%, move speed +3%" },
	{ id = "GhostStep", name = "Ghost Step", rarity = "Epic", icon = "dash", need = { stats = { END = 25 } }, bonus = { dodgeAdd = 0.08 }, text = "Dash dodges stay open 0.08 s longer" },
	{ id = "RapidsRhythm", name = "Rapids Rhythm", rarity = "Epic", icon = "dash", need = { stats = { END = 22 }, any = { MAR = 20, WPN = 20 } }, bonus = { aspd = 0.08, staminaRegenPct = 0.1 }, text = "Attack speed +8%, Stamina refills 10% faster" },
	{ id = "FlurryEngine", name = "Flurry Engine", rarity = "Legendary", icon = "knuckles", need = key("Quickstep"), bonus = { twinHit = 1 }, text = "KEYSTONE: every 5th hit you land strikes twice" },
})
add("path", "Deadeye", {
	{ id = "SteadyHand", name = "Steady Hand", rarity = "Common", icon = "crown", need = {}, bonus = { hit = 8 }, text = "HIT +8" },
	{ id = "CalmBreath", name = "Calm Breath", rarity = "Common", icon = "crown", need = { stats = { WIL = 6 } }, bonus = { crit = 2, hit = 4 }, text = "Crit +2, HIT +4" },
	{ id = "HuntersPatience", name = "Hunter's Patience", rarity = "Common", icon = "skull", need = { level = 6 }, bonus = { vsStronger = 0.05 }, text = "+5% damage to monsters above your level" },
	{ id = "KeenEye", name = "Keen Eye", rarity = "Rare", icon = "crown", need = { any = { WPN = 14, MAR = 14 } }, bonus = { crit = 4 }, text = "Critical chance +4" },
	{ id = "BigGameHunter", name = "Big Game Hunter", rarity = "Rare", icon = "skull", need = { level = 12 }, bonus = { dmgVsBoss = 0.1 }, text = "+10% damage to bosses" },
	{ id = "WeakSpot", name = "Weak Spot", rarity = "Rare", icon = "crown", need = { any = { WPN = 16, MAR = 16 } }, bonus = { crit = 3, atkPct = 0.03 }, text = "Crit +3, ATK +3%" },
	{ id = "SteadyAim", name = "Steady Aim", rarity = "Rare", icon = "musket_ball", need = { stats = { WPN = 14 } }, bonus = { dmgPierce = 0.08, hit = 6 }, text = "Pierce damage +8%, HIT +6" },
	{ id = "ArmsMaster", name = "Arms Master", rarity = "Epic", icon = "sword", need = { stats = { WPN = 40 } }, bonus = { atkPct = 0.08, crit = 3 }, text = "ATK +8%, critical chance +3" },
	{ id = "PerfectRead", name = "Perfect Read", rarity = "Epic", icon = "crown", need = { any = { WPN = 28, MAR = 28 } }, bonus = { crit = 6, execute = 0.1 }, text = "Crit +6, +10% damage to foes under 20% HP" },
	{ id = "Killshot", name = "Killshot", rarity = "Legendary", icon = "skull", need = key("Deadeye"), bonus = { killshot = 1 }, text = "KEYSTONE: crits on foes under 30% HP deal double" },
})
add("path", "Bloodtide", {
	{ id = "Serrated", name = "Serrated", rarity = "Common", icon = "sword", need = {}, bonus = { bleedOnHit = 0.08 }, text = "8% of your hits make the foe bleed for 3 s" },
	{ id = "Festering", name = "Festering", rarity = "Common", icon = "flame", need = { level = 5 }, bonus = { dotPct = 0.1 }, text = "Your bleeds, burns and poisons +10%" },
	{ id = "RedMist", name = "Red Mist", rarity = "Common", icon = "flame", need = { level = 4 }, bonus = { atkPct = 0.03, crit = 1 }, text = "ATK +3%, crit +1" },
	{ id = "HotBlood", name = "Hot Blood", rarity = "Rare", icon = "flame", need = { level = 8 }, bonus = { atkPct = 0.05 }, text = "ATK +5%" },
	{ id = "EdgeDiscipline", name = "Edge Discipline", rarity = "Rare", icon = "sword", need = { stats = { WPN = 14 } }, bonus = { dmgSlash = 0.08 }, text = "Slash damage +8%" },
	{ id = "Bloodhound", name = "Bloodhound", rarity = "Rare", icon = "skull", need = { level = 10 }, bonus = { bleedOnHit = 0.12, dotPct = 0.05 }, text = "12% of hits bleed, DoT +5%" },
	{ id = "VenomEdge", name = "Venom Edge", rarity = "Rare", icon = "gunpowder", need = { level = 12 }, bonus = { dotPct = 0.15 }, text = "Your bleeds, burns and poisons +15%" },
	{ id = "Frenzy", name = "Frenzy", rarity = "Epic", icon = "flame", need = { level = 20 }, bonus = { aspd = 0.05, atkPct = 0.05 }, text = "Attack speed +5%, ATK +5%" },
	{ id = "Hemorrhage", name = "Hemorrhage", rarity = "Epic", icon = "skull", need = { level = 22 }, bonus = { bleedOnHit = 0.15, dotPct = 0.1 }, text = "15% of hits bleed, DoT +10%" },
	{ id = "OpenVeins", name = "Open Veins", rarity = "Legendary", icon = "skull", need = key("Bloodtide"), bonus = { openVeins = 0.12 }, text = "KEYSTONE: foes bleeding, burning or poisoned by you take +12% from all your hits" },
})
add("path", "Tidecaller", {
	{ id = "StubbornMind", name = "Stubborn Mind", rarity = "Common", icon = "charm", need = { stats = { WIL = 8 } }, bonus = { maxSp = 20, mdef = 5 }, text = "Max SP +20, MDEF +5" },
	{ id = "DeepWell", name = "Deep Well", rarity = "Common", icon = "tide_rune", need = { stats = { WIL = 6 } }, bonus = { maxSp = 35 }, text = "Max SP +35" },
	{ id = "SaltSpark", name = "Salt Spark", rarity = "Common", icon = "tide_rune", need = {}, bonus = { dmgElement = 0.04, FRU = 2 }, text = "Element damage +4%, Fruit Mastery +2" },
	{ id = "TideSense", name = "Tide Sense", rarity = "Common", icon = "charm", need = { stats = { WIL = 10 } }, bonus = { mdef = 8, maxSp = 10 }, text = "MDEF +8, Max SP +10" },
	{ id = "Attuned", name = "Attuned", rarity = "Rare", icon = "flame", need = { any = { FRU = 14, WPN = 14 } }, bonus = { dmgElement = 0.08 }, text = "Element damage +8%" },
	{ id = "CurrentFlow", name = "Current Flow", rarity = "Rare", icon = "tide_rune", need = { stats = { WIL = 16 } }, bonus = { dmgElement = 0.06, maxSp = 20 }, text = "Element damage +6%, Max SP +20" },
	{ id = "Riptide", name = "Riptide", rarity = "Rare", icon = "tide_rune", need = { stats = { FRU = 14 } }, bonus = { FRU = 5, dmgElement = 0.04 }, text = "Fruit Mastery +5, element damage +4%" },
	{ id = "StormHeart", name = "Storm Heart", rarity = "Epic", icon = "flame", need = { any = { FRU = 28, WIL = 28 } }, bonus = { dmgElement = 0.12 }, text = "Element damage +12%" },
	{ id = "Maelstrom", name = "Maelstrom", rarity = "Epic", icon = "tide_rune", need = { stats = { FRU = 25 } }, bonus = { FRU = 8, maxSp = 40 }, text = "Fruit Mastery +8, Max SP +40" },
	{ id = "Undertow", name = "Undertow", rarity = "Legendary", icon = "tide_rune", need = key("Tidecaller"), bonus = { freeCast = 1 }, text = "KEYSTONE: every 4th skill costs no SP and hits +25%" },
})
add("path", "Lifeline", {
	{ id = "QuickMend", name = "Quick Mend", rarity = "Common", icon = "medkit", need = {}, bonus = { healMult = 0.1 }, text = "Heals on you and by you +10%" },
	{ id = "HeartyEater", name = "Hearty Eater", rarity = "Common", icon = "meat", need = {}, bonus = { foodMult = 0.15 }, text = "Food heals +15%" },
	{ id = "Bandager", name = "Bandager", rarity = "Common", icon = "medkit", need = { level = 4 }, bonus = { itemCdCut = 0.1 }, text = "Healing items recharge 10% faster" },
	{ id = "CatLanding", name = "Cat Landing", rarity = "Common", icon = "boots", need = { stats = { END = 6 } }, bonus = { fallCut = 0.4 }, text = "Fall damage -40%" },
	{ id = "FieldDressing", name = "Field Dressing", rarity = "Rare", icon = "medkit", need = { level = 10 }, bonus = { healMult = 0.12, reviveHp = 0.1 }, text = "Heals +12%, players you revive +10% HP" },
	{ id = "StubbornHeart", name = "Stubborn Heart", rarity = "Rare", icon = "armor", need = { stats = { VIT = 14 } }, bonus = { maxHp = 150, hpPct = 0.03 }, text = "Max HP +150 and +3%" },
	{ id = "Lifebloom", name = "Lifebloom", rarity = "Rare", icon = "potion", need = { level = 12 }, bonus = { healMult = 0.1, foodMult = 0.1 }, text = "Heals +10%, food +10%" },
	{ id = "LastStand", name = "Last Stand", rarity = "Epic", icon = "skull", need = { stats = { VIT = 25 } }, bonus = { lastStand = 0.2 }, text = "Below 30% HP you deal +20% damage" },
	{ id = "SecondLife", name = "Second Life", rarity = "Epic", icon = "potion", need = { stats = { VIT = 22 } }, bonus = { cheatDeath = 1 }, text = "Once every 150 s a blow that would down you leaves you at 1 HP" },
	{ id = "Unbroken", name = "Unbroken", rarity = "Legendary", icon = "potion", need = key("Lifeline"), bonus = { cheatDeath = 1, healMult = 0.2 }, text = "KEYSTONE: heals +20%; survive a downing blow at 1 HP (cooldown halves with Second Life)" },
})
add("path", "Seafarer", {
	{ id = "Deckhand", name = "Deckhand", rarity = "Common", icon = "ship", need = {}, bonus = { shipSpeed = 0.03 }, text = "Your ships sail 3% faster" },
	{ id = "PatchUp", name = "Patch Up", rarity = "Common", icon = "repairkit", need = {}, bonus = { repairMult = 0.15 }, text = "Ship repairs +15%" },
	{ id = "GunDeck", name = "Gun Deck", rarity = "Common", icon = "gunpowder", need = {}, bonus = { cannonDamage = 0.05 }, text = "Cannon damage +5%" },
	{ id = "SaltHull", name = "Salt Hull", rarity = "Common", icon = "ship", need = { level = 5 }, bonus = { shipHp = 0.05 }, text = "Ship hull HP +5%" },
	{ id = "Broadsider", name = "Broadsider", rarity = "Rare", icon = "gunpowder", need = { level = 12 }, bonus = { cannonDamage = 0.08, reloadCut = 0.05 }, text = "Cannon damage +8%, reload -5%" },
	{ id = "Weatherwise", name = "Weatherwise", rarity = "Rare", icon = "compass", need = { level = 10 }, bonus = { weatherCut = 0.2 }, text = "Storms and whirlpools hurt your hull 20% less" },
	{ id = "BoardingParty", name = "Boarding Party", rarity = "Rare", icon = "hammer", need = { level = 10 }, bonus = { shipHitMult = 0.3, speedPct = 0.02 }, text = "Your hits on ships +30%, move speed +2%" },
	{ id = "FleetHeart", name = "Fleet Heart", rarity = "Epic", icon = "ship", need = { level = 22 }, bonus = { shipHp = 0.1, shipSpeed = 0.05 }, text = "Ship HP +10%, ships 5% faster" },
	{ id = "ThunderRack", name = "Thunder Rack", rarity = "Epic", icon = "gunpowder", need = { level = 24 }, bonus = { cannonDamage = 0.12, reloadCut = 0.08 }, text = "Cannon damage +12%, reload -8%" },
	{ id = "AdmiralsWill", name = "Admiral's Will", rarity = "Legendary", icon = "anchor", need = key("Seafarer"), bonus = { shipHp = 0.1, cannonDamage = 0.15, reviveHp = 0.2 }, text = "KEYSTONE: ship HP +10%, cannons +15%, crew and friends you revive +20% HP" },
})
add("path", "Fortune", {
	{ id = "LuckyDoubloon", name = "Lucky Doubloon", rarity = "Common", icon = "coin", need = {}, bonus = { beliPct = 0.08 }, text = "Doubloons from monsters +8%" },
	{ id = "QuickLearner", name = "Quick Learner", rarity = "Common", icon = "book", need = {}, bonus = { expPct = 0.05 }, text = "EXP +5%" },
	{ id = "ChestNose", name = "Chest Nose", rarity = "Common", icon = "chest", need = {}, bonus = { chestPct = 0.1 }, text = "Chests give +10% EXP and Doubloons" },
	{ id = "CoinSense", name = "Coin Sense", rarity = "Common", icon = "coin", need = { level = 4 }, bonus = { beliPct = 0.05, expPct = 0.02 }, text = "Doubloons +5%, EXP +2%" },
	{ id = "GoldenTouch", name = "Golden Touch", rarity = "Rare", icon = "coin", need = { level = 10 }, bonus = { beliPct = 0.1 }, text = "Doubloons +10%" },
	{ id = "Studious", name = "Studious", rarity = "Rare", icon = "book", need = { level = 10 }, bonus = { expPct = 0.08 }, text = "EXP +8%" },
	{ id = "TreasureHunter", name = "Treasure Hunter", rarity = "Rare", icon = "chest", need = { level = 8 }, bonus = { chestPct = 0.2 }, text = "Chests give +20% EXP and Doubloons" },
	{ id = "MidasGrip", name = "Midas Grip", rarity = "Epic", icon = "coin", need = { level = 20 }, bonus = { beliPct = 0.15, doubleBeli = 0.03 }, text = "Doubloons +15%, 3% of kills pay double" },
	{ id = "SagesPath", name = "Sage's Path", rarity = "Epic", icon = "book", need = { level = 20 }, bonus = { expPct = 0.12 }, text = "EXP +12%" },
	{ id = "GoldenWake", name = "Golden Wake", rarity = "Legendary", icon = "coin", need = key("Fortune"), bonus = { doubleBeli = 0.08, beliPct = 0.05 }, text = "KEYSTONE: 8% of kills pay Doubloons twice, Doubloons +5%" },
})

-- ===================== ORIGIN CARDS (5 x 8; the Legendary = that Origin's Oath, Lv.20) =====================
local OATH = { level = 20 }
add("origin", "Castaway", {
	{ id = "DriftwoodPaddler", name = "Driftwood Paddler", rarity = "Common", icon = "compass", need = {}, bonus = { staminaPct = 0.1, speedPct = 0.03 }, text = "Stamina +10%, move speed +3%" },
	{ id = "CoconutCracker", name = "Coconut Cracker", rarity = "Common", icon = "meat", need = {}, bonus = { foodMult = 0.15 }, text = "Food heals +15%" },
	{ id = "SunbakedSkin", name = "Sunbaked Skin", rarity = "Common", icon = "armor", need = {}, bonus = { hpPct = 0.05, mdef = 4 }, text = "Max HP +5%, MDEF +4" },
	{ id = "Beachcomber", name = "Beachcomber", rarity = "Rare", icon = "chest", need = { level = 6 }, bonus = { chestPct = 0.15 }, text = "Chests give +15% EXP and Doubloons" },
	{ id = "WreckSurvivor", name = "Wreck Survivor", rarity = "Rare", icon = "ship", need = { level = 8 }, bonus = { shipHp = 0.06, repairMult = 0.1 }, text = "Ship HP +6%, repairs +10%" },
	{ id = "WildForager", name = "Wild Forager", rarity = "Rare", icon = "meat", need = { level = 8 }, bonus = { staminaRegenPct = 0.15, foodMult = 0.1 }, text = "Stamina refills 15% faster, food +10%" },
	{ id = "StubbornPulse", name = "Stubborn Pulse", rarity = "Epic", icon = "potion", need = { level = 16 }, bonus = { cheatDeath = 1 }, text = "Once every 150 s a blow that would down you leaves you at 1 HP" },
	{ id = "RisingTide", name = "Rising Tide", rarity = "Legendary", icon = "map", need = OATH, bonus = { islandStack = 0.01 }, text = "OATH: ATK and DEF +1% for every island you have found (max +15%)" },
})
add("origin", "MarineCadet", {
	{ id = "DrillHall", name = "Drill Hall", rarity = "Common", icon = "anchor", need = {}, bonus = { postureCut = 0.1 }, text = "Posture fills 10% slower when you block" },
	{ id = "PolishedBoots", name = "Polished Boots", rarity = "Common", icon = "boots", need = {}, bonus = { staminaPct = 0.08, speedPct = 0.02 }, text = "Stamina +8%, move speed +2%" },
	{ id = "RationPack", name = "Ration Pack", rarity = "Common", icon = "medkit", need = {}, bonus = { itemCdCut = 0.08, healMult = 0.05 }, text = "Healing items recharge 8% faster, heals +5%" },
	{ id = "Formation", name = "Formation", rarity = "Rare", icon = "armor", need = { level = 6 }, bonus = { defPct = 0.06, blockCut = 0.08 }, text = "DEF +6%, blocked blows -8%" },
	{ id = "ArrestWarrant", name = "Arrest Warrant", rarity = "Rare", icon = "poster", need = { level = 8 }, bonus = { arrestDmg = 0.15 }, text = "+15% damage to players with a bounty" },
	{ id = "SeastoneDrill", name = "Seastone Drill", rarity = "Rare", icon = "rusty_shackle", need = { level = 8 }, bonus = { parryAdd = 0.05, hit = 6 }, text = "Parry window +0.05 s, HIT +6" },
	{ id = "IronDiscipline", name = "Iron Discipline", rarity = "Epic", icon = "anchor", need = { level = 16 }, bonus = { postureCut = 0.3, blockCut = 0.1 }, text = "Posture -30%, blocked blows -10%" },
	{ id = "BastionOath", name = "Bastion Oath", rarity = "Legendary", icon = "anchor", need = OATH, bonus = { reflectBlock = 0.15, defPct = 0.05 }, text = "OATH: DEF +5%; 15% of every blow you block goes back to the attacker" },
})
add("origin", "BountyHunter", {
	{ id = "TrackersPace", name = "Tracker's Pace", rarity = "Common", icon = "boots", need = {}, bonus = { speedPct = 0.05 }, text = "Move speed +5%" },
	{ id = "HeadCount", name = "Head Count", rarity = "Common", icon = "poster", need = {}, bonus = { dmgVsBoss = 0.04, beliPct = 0.04 }, text = "Bosses +4% damage, Doubloons +4%" },
	{ id = "PunchingUp", name = "Punching Up", rarity = "Common", icon = "skull", need = {}, bonus = { vsStronger = 0.08 }, text = "+8% damage to monsters above your level" },
	{ id = "MarkedPrey", name = "Marked Prey", rarity = "Rare", icon = "skull", need = { level = 6 }, bonus = { mark = 0.1 }, text = "Your first hit marks a foe: +10% damage to it for 6 s" },
	{ id = "BigGameNerve", name = "Big Game Nerve", rarity = "Rare", icon = "skull", need = { level = 8 }, bonus = { dmgVsBoss = 0.06, crit = 2 }, text = "Bosses +6% damage, crit +2" },
	{ id = "SnareLine", name = "Snare Line", rarity = "Rare", icon = "rusty_shackle", need = { level = 10 }, bonus = { bossSlow = 0.12 }, text = "Your hits slow bosses 12% for 2 s" },
	{ id = "TrophyWall", name = "Trophy Wall", rarity = "Epic", icon = "crown", need = { level = 16 }, bonus = { trophy = 0.01 }, text = "Each boss you help defeat: ATK +1% for 10 min (max 5)" },
	{ id = "DeadOrAlive", name = "Dead or Alive", rarity = "Legendary", icon = "poster", need = OATH, bonus = { execute = 0.3 }, text = "OATH: +30% damage to foes under 20% HP" },
})
add("origin", "Outlaw", {
	{ id = "LightFingers", name = "Light Fingers", rarity = "Common", icon = "cut_purse", need = {}, bonus = { beliPct = 0.07 }, text = "Doubloons +7%" },
	{ id = "CheapShot", name = "Cheap Shot", rarity = "Common", icon = "knuckles", need = {}, bonus = { firstHit = 0.15 }, text = "+15% damage on your first hit on a foe" },
	{ id = "HiddenShiv", name = "Hidden Shiv", rarity = "Common", icon = "sword", need = {}, bonus = { crit = 3 }, text = "Crit +3" },
	{ id = "Slippery", name = "Slippery", rarity = "Rare", icon = "dash", need = { level = 6 }, bonus = { flee = 6, dodgeAdd = 0.05 }, text = "FLEE +6, dash dodges +0.05 s" },
	{ id = "DirtyFighting", name = "Dirty Fighting", rarity = "Rare", icon = "skull", need = { level = 8 }, bonus = { bleedOnHit = 0.1 }, text = "10% of your hits make the foe bleed for 3 s" },
	{ id = "Jailbreaker", name = "Jailbreaker", rarity = "Rare", icon = "rusty_shackle", need = { level = 8 }, bonus = { postureCut = 0.15, staminaRegenPct = 0.1 }, text = "Posture -15%, Stamina refills 10% faster" },
	{ id = "PriceOnMyHead", name = "Price on My Head", rarity = "Epic", icon = "poster", need = { level = 16 }, bonus = { bountyAtk = 1 }, text = "ATK +1% for every 10,000 bounty on you (max +12%)" },
	{ id = "NoMercy", name = "No Mercy", rarity = "Legendary", icon = "skull", need = OATH, bonus = { noMercy = 0.4 }, text = "OATH: +40% damage to foes that flee, surrender or are down" },
})
add("origin", "RelicSeeker", {
	{ id = "NightScholar", name = "Night Scholar", rarity = "Common", icon = "book", need = {}, bonus = { expPct = 0.06 }, text = "EXP +6%" },
	{ id = "RuneReader", name = "Rune Reader", rarity = "Common", icon = "tide_rune", need = {}, bonus = { maxSp = 25 }, text = "Max SP +25" },
	{ id = "LockpickKit", name = "Lockpick Kit", rarity = "Common", icon = "chest", need = {}, bonus = { chestPct = 0.12 }, text = "Chests give +12% EXP and Doubloons" },
	{ id = "AncientScript", name = "Ancient Script", rarity = "Rare", icon = "scroll", need = { level = 6 }, bonus = { dmgElement = 0.1 }, text = "Element damage +10%" },
	{ id = "TreasureSense", name = "Treasure Sense", rarity = "Rare", icon = "map", need = { level = 8 }, bonus = { chestPct = 0.15, beliPct = 0.04 }, text = "Chests +15%, Doubloons +4%" },
	{ id = "RuinWalker", name = "Ruin Walker", rarity = "Rare", icon = "relic_shard", need = { level = 10 }, bonus = { dmgVsBoss = 0.06, mdef = 6 }, text = "Bosses +6% damage, MDEF +6" },
	{ id = "InkwellWard", name = "Inkwell Ward", rarity = "Epic", icon = "book", need = { level = 16 }, bonus = { mdef = 12, hpPct = 0.04 }, text = "MDEF +12, Max HP +4%" },
	{ id = "EchoOfTheDeep", name = "Echo of the Deep", rarity = "Legendary", icon = "relic_shard", need = OATH, bonus = { freeCast = 1 }, text = "OATH: every 4th skill costs no SP and hits +25%" },
})

-- ===================== WEAPON ARTS (7 x 4; count only while that weapon type is equipped) =====================
-- weapon = Formulas.EquipBonus weaponType ("Fists" also matches Knuckles)
add("weapon", "Knuckles", {
	{ id = "BoneBreaker", name = "Bone Breaker", rarity = "Rare", icon = "knuckles", need = { stats = { MAR = 14 } }, bonus = { dmgBlunt = 0.08 }, text = "Fists: blunt damage +8%" },
	{ id = "JabCadence", name = "Jab Cadence", rarity = "Rare", icon = "knuckles", need = { stats = { MAR = 16 } }, bonus = { aspd = 0.06 }, text = "Fists: attack speed +6%" },
	{ id = "StoneKnuckles", name = "Stone Knuckles", rarity = "Epic", icon = "knuckles", need = { stats = { MAR = 40 } }, bonus = { dmgBlunt = 0.12, aspd = 0.04 }, text = "Fists: blunt damage +12%, attack speed +4%" },
	{ id = "KnockoutArtist", name = "Knockout Artist", rarity = "Legendary", icon = "knuckles", need = { stats = { MAR = 50 }, level = 30 }, bonus = { execute = 0.15, crit = 4 }, text = "Fists: +15% damage to foes under 20% HP, crit +4" },
})
add("weapon", "Shoes", {
	{ id = "LongShin", name = "Long Shin", rarity = "Rare", icon = "boots", need = { stats = { MAR = 14 } }, bonus = { dmgBlunt = 0.06, speedPct = 0.02 }, text = "Kicks: blunt damage +6%, move speed +2%" },
	{ id = "WhipKick", name = "Whip Kick", rarity = "Rare", icon = "boots", need = { stats = { MAR = 16 } }, bonus = { aspd = 0.05 }, text = "Kicks: attack speed +5%" },
	{ id = "IronHeel", name = "Iron Heel", rarity = "Epic", icon = "boots", need = { stats = { MAR = 32 } }, bonus = { atkPct = 0.08, postureCut = 0.1 }, text = "Kicks: ATK +8%, posture -10%" },
	{ id = "SkyfallHeel", name = "Skyfall Heel", rarity = "Legendary", icon = "boots", need = { stats = { MAR = 50 }, level = 30 }, bonus = { crit = 6, execute = 0.1 }, text = "Kicks: crit +6, +10% damage to foes under 20% HP" },
})
add("weapon", "Sword", {
	{ id = "CleanDraw", name = "Clean Draw", rarity = "Rare", icon = "sword", need = { stats = { WPN = 14 } }, bonus = { firstHit = 0.2 }, text = "Swords: +20% on your first hit on a foe" },
	{ id = "WideArc", name = "Wide Arc", rarity = "Rare", icon = "sword", need = { stats = { WPN = 16 } }, bonus = { dmgSlash = 0.06 }, text = "Swords: slash damage +6%" },
	{ id = "SwallowGuard", name = "Swallow Guard", rarity = "Epic", icon = "sword", need = { stats = { WPN = 30 } }, bonus = { parryAdd = 0.08 }, text = "Swords: parry window +0.08 s" },
	{ id = "OneBreathCut", name = "One Breath Cut", rarity = "Legendary", icon = "sword", need = { stats = { WPN = 50 }, level = 30 }, bonus = { killshot = 0.5, dmgSlash = 0.08 }, text = "Swords: slash +8%; crits on foes under 30% HP x1.5" },
})
add("weapon", "Slingshot", {
	{ id = "QuickRamrod", name = "Quick Ramrod", rarity = "Rare", icon = "musket_ball", need = { stats = { WPN = 14 } }, bonus = { aspd = 0.06 }, text = "Musket: fires 6% faster" },
	{ id = "LongBarrel", name = "Long Barrel", rarity = "Rare", icon = "slingshot", need = { stats = { WPN = 16 } }, bonus = { hit = 10, dmgPierce = 0.05 }, text = "Musket: HIT +10, pierce +5%" },
	{ id = "HollowPoint", name = "Hollow Point", rarity = "Epic", icon = "musket_ball", need = { stats = { WPN = 30 } }, bonus = { dmgPierce = 0.12 }, text = "Musket: pierce damage +12%" },
	{ id = "Deadfall", name = "Deadfall", rarity = "Legendary", icon = "slingshot", need = { stats = { WPN = 50 }, level = 30 }, bonus = { crit = 8, vsStronger = 0.1 }, text = "Musket: crit +8, +10% to monsters above your level" },
})
add("weapon", "StormBaton", {
	{ id = "TapRhythm", name = "Tap Rhythm", rarity = "Rare", icon = "staff", need = { stats = { WPN = 14 } }, bonus = { aspd = 0.06 }, text = "Baton: attack speed +6%" },
	{ id = "ChargedTip", name = "Charged Tip", rarity = "Rare", icon = "staff", need = { stats = { WPN = 16 } }, bonus = { matk = 15 }, text = "Baton: MATK +15" },
	{ id = "VaultMaster", name = "Vault Master", rarity = "Epic", icon = "staff", need = { stats = { WPN = 30 } }, bonus = { dodgeAdd = 0.06, speedPct = 0.04 }, text = "Baton: dash dodges +0.06 s, move speed +4%" },
	{ id = "LightningRod", name = "Lightning Rod", rarity = "Legendary", icon = "staff", need = { stats = { WPN = 50 }, level = 30 }, bonus = { dmgElement = 0.15, bossSlow = 0.1 }, text = "Baton: element +15%, hits slow bosses 10%" },
})
add("weapon", "Hammer", {
	{ id = "HeavySwing", name = "Heavy Swing", rarity = "Rare", icon = "hammer", need = { stats = { WPN = 14 } }, bonus = { dmgBlunt = 0.08 }, text = "Hammer: blunt damage +8%" },
	{ id = "GroundShaker", name = "Ground Shaker", rarity = "Rare", icon = "hammer", need = { stats = { WPN = 16 } }, bonus = { bossSlow = 0.1 }, text = "Hammer: hits slow bosses 10% for 2 s" },
	{ id = "AnvilArms", name = "Anvil Arms", rarity = "Epic", icon = "hammer", need = { stats = { WPN = 30 } }, bonus = { atkPct = 0.08, hpPct = 0.04 }, text = "Hammer: ATK +8%, Max HP +4%" },
	{ id = "Worldsplitter", name = "Worldsplitter", rarity = "Legendary", icon = "hammer", need = { stats = { WPN = 50 }, level = 30 }, bonus = { execute = 0.2, firstHit = 0.15 }, text = "Hammer: +20% to foes under 20% HP, +15% first hit" },
})
add("weapon", "MedKit", {
	{ id = "FineGrind", name = "Fine Grind", rarity = "Rare", icon = "medkit", need = { stats = { WPN = 14 } }, bonus = { dotPct = 0.1 }, text = "Powders: DoT +10%" },
	{ id = "WindToss", name = "Wind Toss", rarity = "Rare", icon = "medkit", need = { stats = { WPN = 16 } }, bonus = { hit = 8, dmgElement = 0.04 }, text = "Powders: HIT +8, element +4%" },
	{ id = "Apothecary", name = "Apothecary", rarity = "Epic", icon = "potion", need = { stats = { WPN = 30 } }, bonus = { healMult = 0.15, dotPct = 0.08 }, text = "Powders: heals +15%, DoT +8%" },
	{ id = "PlagueCloud", name = "Plague Cloud", rarity = "Legendary", icon = "gunpowder", need = { stats = { WPN = 50 }, level = 30 }, bonus = { openVeins = 0.08, dotPct = 0.1 }, text = "Powders: DoT +10%; poisoned foes take +8% from you" },
})

-- ===================== FIELD MASTERY CARDS =====================
add("mastery", true, {
	{ id = "HullBreaker", name = "Hull Breaker", rarity = "Rare", icon = "hammer", need = { mastery = { Shipwright = 10 } }, bonus = { shipHitMult = 0.5, dmgVsBoss = 0.04 }, text = "Your hits on ships +50%, bosses +4%" },
	{ id = "EmberKick", name = "Ember Kick", rarity = "Rare", icon = "flame", need = { mastery = { Cook = 10 }, stats = { MAR = 12 } }, bonus = { burnKick = 0.3 }, text = "Kicks set the target on fire (30%)" },
	{ id = "FieldMedic", name = "Field Medic", rarity = "Rare", icon = "medkit", need = { mastery = { Doctor = 10 } }, bonus = { healMult = 0.15, reviveHp = 0.1 }, text = "Heals +15%, revived players +10% HP" },
	{ id = "Tailwind", name = "Tailwind Captain", rarity = "Rare", icon = "compass", need = { mastery = { Navigator = 10 } }, bonus = { shipSpeed = 0.05, speedPct = 0.03 }, text = "Ships +5% faster, you +3%" },
	{ id = "PowderMonkey", name = "Powder Monkey", rarity = "Rare", icon = "gunpowder", need = { mastery = { Gunner = 10 } }, bonus = { cannonDamage = 0.1, reloadCut = 0.05 }, text = "Cannon damage +10%, reload -5%" },
	{ id = "IronHull", name = "Iron Hull", rarity = "Epic", icon = "ship", need = { mastery = { Shipwright = 30 } }, bonus = { shipHp = 0.15 }, text = "Your ships have +15% hull HP" },
	{ id = "StormRider", name = "Storm Rider", rarity = "Epic", icon = "compass", need = { mastery = { Navigator = 30 } }, bonus = { shipSpeed = 0.1 }, text = "Your ships sail +10% faster" },
	{ id = "GalleyFeast", name = "Galley Feast", rarity = "Epic", icon = "meat_m", need = { mastery = { Cook = 30 } }, bonus = { foodMult = 0.3, staminaRegenPct = 0.1 }, text = "Food heals +30%, Stamina refills 10% faster" },
	{ id = "MiracleWorker", name = "Miracle Worker", rarity = "Epic", icon = "medkit", need = { mastery = { Doctor = 30 } }, bonus = { healMult = 0.25 }, text = "Heals +25%" },
	{ id = "BroadsideAce", name = "Broadside Ace", rarity = "Epic", icon = "gunpowder", need = { mastery = { Gunner = 30 } }, bonus = { cannonDamage = 0.15 }, text = "Cannon damage +15%" },
})

-- ===================== FRUIT CARDS (0.1.223 Fruits v3 F3, docs/Plan-Fruits-v3.md sec 5) =====================
-- group fruit = <fruit id>: offered only while you have eaten that fruit, at its Fruit Mastery `need.fruitMastery`.
-- group fruitLine = Body / Element: any fruit of that line. Eat another fruit = these cards SLEEP (kept, no effect),
-- like Weapon Arts without their weapon. `mod = { [skillId] = { field = delta } }` adds to that fruit skill's own
-- fields when it is cast (T.FruitMods; CombatService after the Skill Tree nodes): range / radius / ticks / hits /
-- duration / splash / stun / slow / smoke / vanish / oil / knockDist / maxSteps / pushRadius / mult.
-- Names are ours; Pincer + Zoan-line cards wait for sea 2 (no Zoan fruit in sea 1, owner 8 Dec).
add("fruit", "Blaze", {
	{ id = "ScorchedPath", name = "Scorched Path", rarity = "Common", icon = "fruit_blaze", need = { fruitMastery = 5 }, mod = { F_FireFist = { splash = 6 } }, text = "Blaze Fist bursts where it lands: everyone within 6 studs burns too" },
	{ id = "WanderingTwister", name = "Wandering Twister", rarity = "Rare", icon = "fruit_blaze", need = { fruitMastery = 15 }, mod = { F_FlamePillar = { ticks = 2, radius = 2 } }, text = "Flame Twister spins 2 more times and 2 studs wider" },
	{ id = "Swarmlight", name = "Swarmlight", rarity = "Rare", icon = "fruit_blaze", need = { fruitMastery = 30 }, mod = { F_Emberflies = { ticks = 3, radius = 3 } }, text = "Emberflies: 3 more bursts over a wider patch" },
	{ id = "KindledHeart", name = "Kindled Heart", rarity = "Epic", icon = "fruit_blaze", need = { fruitMastery = 50 }, mod = { F_Inferno = { splash = 6, mult = 0.4 } }, text = "Inferno hits harder (x+0.4) and its sea of fire spreads 6 studs further" },
})
add("fruit", "Haze", {
	{ id = "ChokingFist", name = "Choking Fist", rarity = "Common", icon = "fruit_haze", need = { fruitMastery = 5 }, mod = { F_SmokeFist = { slow = 0.6 } }, text = "Smoke Fist leaves the target choking: slowed to 60% for 2 s" },
	{ id = "LingeringFog", name = "Lingering Fog", rarity = "Rare", icon = "fruit_haze", need = { fruitMastery = 15 }, mod = { F_SmokeScreen = { smoke = 3, radius = 3 } }, text = "Smoke Screen lasts 3 s longer and spreads 3 studs wider" },
	{ id = "LongGrip", name = "Long Grip", rarity = "Rare", icon = "fruit_haze", need = { fruitMastery = 30 }, mod = { F_SmokeGrip = { range = 12 } }, text = "Smoke Grip reaches 12 studs further" },
	{ id = "VanishingAct", name = "Vanishing Act", rarity = "Epic", icon = "fruit_haze", need = { fruitMastery = 50 }, mod = { F_WhiteOut = { vanish = 1.5, ticks = 2 } }, text = "White Out: you stay vanished 1.5 s longer and it spins 2 more times" },
})
add("fruit", "Bounce", {
	{ id = "LongArm", name = "Long Arm", rarity = "Common", icon = "fruit_bounce", need = { fruitMastery = 5 }, mod = { F_StretchPistol = { range = 13 } }, text = BounceNames.Pistol .. " reaches 13 studs further" },
	{ id = "Snapback", name = "Snapback", rarity = "Rare", icon = "fruit_bounce", need = { fruitMastery = 30 }, mod = { F_RecoilCannon = { stun = 0.6 } }, text = BounceNames.Bazooka .. " leaves normal monsters dazed for 0.6 s" },
	{ id = "HardRubber", name = "Hard Rubber", rarity = "Rare", icon = "fruit_bounce", need = { fruitMastery = 35 }, mod = { F_BounceAxe = { range = 6 } }, text = BounceNames.Axe .. " reaches 6 studs further" }, -- 0.1.366: was Balloon Body (removed),
	{ id = "Overpump", name = "Overpump", rarity = "Epic", icon = "fruit_bounce", need = { fruitMastery = 50 }, mod = { F_GearUp = { duration = 5 } }, text = BounceNames.Gear2 .. " lasts 5 s longer" },
})
add("fruit", "Ward", {
	{ id = "RicochetWard", name = "Ricochet Ward", rarity = "Common", icon = "fruit_ward", need = { fruitMastery = 5 }, mod = { F_BarrierBash = { splash = 4, knockDist = 6 } }, text = "Ward Pistol bursts 4 studs wider and throws foes 6 studs further" },
	{ id = "MirrorWall", name = "Mirror Wall", rarity = "Rare", icon = "fruit_ward", need = { fruitMastery = 15 }, mod = { F_BarrierWall = { pushRadius = 4, mult = 0.5 } }, text = "Barrier Wall's slam reaches 4 studs further and hits harder" },
	{ id = "LongStair", name = "Long Stair", rarity = "Rare", icon = "fruit_ward", need = { fruitMastery = 30 }, mod = { F_GlassStairs = { maxSteps = 80 } }, text = "Glass Stairway builds up to 80 more steps" },
	{ id = "ShatterDome", name = "Shatter Dome", rarity = "Epic", icon = "fruit_ward", need = { fruitMastery = 50 }, mod = { F_BarrierDome = { radius = 4, mult = 0.5 } }, text = "Barrier Dome covers 4 studs more and bursts harder" },
})
add("fruit", "Split", {
	{ id = "FarFlung", name = "Far Flung", rarity = "Common", icon = "fruit_split", need = { fruitMastery = 5 }, mod = { F_SplitCannon = { range = 12 } }, text = "Rocket Forearm flies 12 studs further" },
	{ id = "ManyBlades", name = "Many Blades", rarity = "Rare", icon = "fruit_split", need = { fruitMastery = 15 }, mod = { F_ChopRush = { hits = 2 } }, text = "Phantom Hand stabs 2 more times" },
	{ id = "SpokedRunner", name = "Spoked Runner", rarity = "Rare", icon = "fruit_split", need = { fruitMastery = 30 }, mod = { F_SplitRunner = { stun = 0.5 } }, text = "Split Runner leaves normal monsters dazed for 0.5 s" },
	{ id = "LoosePieces", name = "Loose Pieces", rarity = "Epic", icon = "fruit_split", need = { fruitMastery = 50 }, mod = { F_SplitFestival = { ticks = 3, radius = 3 } }, text = "Scatter Storm whirls 3 more times over a wider circle" },
})
add("fruit", "Slick", {
	{ id = "LongSlide", name = "Long Slide", rarity = "Common", icon = "fruit_slick", need = { fruitMastery = 5 }, mod = { F_SlickSlide = { range = 11 } }, text = "Slick Slide goes 50% further" },
	{ id = "GlossCoat", name = "Gloss Coat", rarity = "Rare", icon = "fruit_slick", need = { fruitMastery = 15 }, mod = { F_SlipAway = { duration = 6 } }, text = "Slip Away lasts 6 s longer" },
	{ id = "LongSpin", name = "Long Spin", rarity = "Rare", icon = "fruit_slick", need = { fruitMastery = 30 }, mod = { F_SlickSpin = { ticks = 4, knockDist = 4 } }, text = "Slick Spin kicks 4 more times and sends foes further" },
	{ id = "WideSpill", name = "Wide Spill", rarity = "Epic", icon = "fruit_slick", need = { fruitMastery = 50 }, mod = { F_OilSlick = { oil = 4, radius = 4 } }, text = "Oil Slick lasts 4 s longer and spreads 4 studs wider" },
})
-- line cards: any fruit of that line (names shown with Fruits.LineNames)
add("fruitLine", "Body", {
	{ id = "IronFlesh", name = "Iron Flesh", rarity = "Rare", icon = "armor", need = { fruitMastery = 20 }, bonus = { defPct = 0.06, hpPct = 0.04 }, text = "{Body} fruit: DEF +6%, Max HP +4%" },
	{ id = "SecondSkin", name = "Second Skin", rarity = "Epic", icon = "armor", need = { fruitMastery = 40 }, bonus = { fruitBody = 0.1, postureCut = 0.1 }, text = "{Body} fruit: your body shrugs off its blow type 10% more often against players; posture -10%" },
})
add("fruitLine", "Element", {
	{ id = "Kindling", name = "Kindling", rarity = "Rare", icon = "flame", need = { fruitMastery = 20 }, bonus = { dotPct = 0.25 }, text = "{Element} fruit: your burns and other damage over time +25%" },
	{ id = "Formless", name = "Formless", rarity = "Epic", icon = "tide_rune", need = { fruitMastery = 40 }, bonus = { fruitBody = 0.1, dmgElement = 0.05 }, text = "{Element} fruit: player blows pass through you 10% more often; Element damage +5%" },
})
-- 0.1.234 Fruits v3 F5a: Sea's Favor cards (docs/Plan-Fruits-v3.md sec 7): offered, and working, only while you never
-- ate a Cursed Fruit (Fruits.HasFavor; eat one = they sleep for good, like a line card without its fruit)
add("favor", "Sea", {
	{ id = "DeepLungs", name = "Deep Lungs", rarity = "Common", icon = "tide_rune", need = {}, bonus = { breathPct = 0.5 }, text = "Sea's Favor: hold your breath 50% longer under water" },
	{ id = "Tidewalker", name = "Tidewalker", rarity = "Common", icon = "anchor", need = {}, bonus = { swimPct = 0.15 }, text = "Sea's Favor: swim and dive 15% faster" },
	{ id = "LongSwell", name = "Long Swell", rarity = "Rare", icon = "compass", need = { level = 15 }, bonus = { seaTimePct = 0.5 }, text = "Sea's Favor: swim on the surface 50% longer before the waves carry you back" },
	{ id = "ClearMind", name = "Clear Mind", rarity = "Rare", icon = "tide_rune", need = { level = 10 }, bonus = { clearMind = 0.25 }, text = "Sea's Favor: your Willpower counts 25% more against fruit powers" },
	{ id = "SaltBlood", name = "Salt Blood", rarity = "Rare", icon = "crabshell", need = { level = 20 }, bonus = { vsFruit = 0.1 }, text = "Sea's Favor: +10% damage to fruit users" },
	{ id = "FruitBreaker", name = "Fruit Breaker", rarity = "Epic", icon = "anchor", need = { level = 30 }, bonus = { fruitBreaker = 0.5 }, text = "Sea's Favor: a fruit user's body tricks (rubber, smoke, slick, split) stop your blows half as often" },
})

T.ById = {}
for _, t in ipairs(T.List) do
	assert(not T.ById[t.id], "duplicate talent " .. t.id)
	assert(T.Rarity[t.rarity], "talent rarity " .. t.id)
	assert(t.path == nil or T.PathById[t.path], "talent path " .. t.id)
	-- 0.1.223: fruit line names come from Fruits.LineNames ({Body} / {Element} in the text)
	t.text = string.gsub(t.text, "{(%a+)}", function(k)
		return FruitsCfg.LineNames[k] or k
	end)
	T.ById[t.id] = t
end

function T.IsKeystone(t)
	return t.path ~= nil and t.rarity == "Legendary"
end
function T.IsOath(t)
	return t.origin ~= nil and t.rarity == "Legendary"
end

-- { Ironwall = 4, ... } cards of each Path a profile holds
function T.PathCounts(profile)
	local out = {}
	for _, id in ipairs(profile and profile.talents or {}) do
		local t = T.ById[id]
		if t and t.path then
			out[t.path] = (out[t.path] or 0) + 1
		end
	end
	return out
end

-- rank 0..3 of a Path with n cards, and the bonus value at it
function T.PathRank(pathId, n)
	local pth, rank = T.PathById[pathId], 0
	for i, need in ipairs(T.PathRanks) do
		if n >= need then
			rank = i
		end
	end
	return rank, rank > 0 and pth.ranks[rank] or 0
end

-- ctx = { stats = { VIT = 12, ... } (totals), mastery = { Cook = 3 }, level = 5, paths = PathCounts }
-- 0.1.223: ctx.fruit = the eaten fruit's state { id, mastery } (fruit cards need it, at need.fruitMastery)
function T.FruitAwake(t, fruit, favor)
	if t.favor then
		return favor == true -- 0.1.234 Sea's Favor cards: only while you never ate a fruit
	end
	if not t.fruit and not t.fruitLine then
		return true
	end
	local f = fruit and FruitsCfg.ById[fruit.id or ""]
	if not f then
		return false
	end
	return (t.fruit == nil or t.fruit == f.id) and (t.fruitLine == nil or t.fruitLine == f.line)
end
function T.Meets(t, ctx)
	local n = t.need or {}
	if n.level and (ctx.level or 1) < n.level then
		return false
	end
	if not T.FruitAwake(t, ctx.fruit, ctx.favor) or (n.fruitMastery and ((ctx.fruit and ctx.fruit.mastery) or 0) < n.fruitMastery) then
		return false
	end
	for k, v in pairs(n.stats or {}) do
		if (ctx.stats[k] or 0) < v then
			return false
		end
	end
	if n.any then
		local ok = false
		for k, v in pairs(n.any) do
			if (ctx.stats[k] or 0) >= v then
				ok = true
			end
		end
		if not ok then
			return false
		end
	end
	for k, v in pairs(n.mastery or {}) do
		if ((ctx.mastery or {})[k] or 1) < v then
			return false
		end
	end
	for k, v in pairs(n.path or {}) do
		if ((ctx.paths or {})[k] or 0) < v then
			return false
		end
	end
	return true
end

-- "VIT 10, Cook Mastery 10, Ironwall 6 cards" for the card's requirement line
function T.NeedText(t)
	local n, out = t.need or {}, {}
	if n.level then
		table.insert(out, "Lv." .. n.level)
	end
	for k, v in pairs(n.stats or {}) do
		table.insert(out, k .. " " .. v)
	end
	if n.any then
		local parts = {}
		for k, v in pairs(n.any) do
			table.insert(parts, k .. " " .. v)
		end
		table.sort(parts)
		table.insert(out, table.concat(parts, " or "))
	end
	for k, v in pairs(n.mastery or {}) do
		table.insert(out, k .. " Mastery " .. v)
	end
	for k, v in pairs(n.path or {}) do
		table.insert(out, v .. " " .. k .. " cards")
	end
	if t.fruit or t.fruitLine then
		local who = t.fruit and (FruitsCfg.ById[t.fruit] and FruitsCfg.ById[t.fruit].name or t.fruit) or ((FruitsCfg.LineNames[t.fruitLine] or t.fruitLine) .. " fruit")
		table.insert(out, who .. (n.fruitMastery and (" Mastery " .. n.fruitMastery) or ""))
	end
	if t.favor then
		table.insert(out, "Sea's Favor (never ate a Cursed Fruit)")
	end
	return #out > 0 and table.concat(out, ", ") or "Anyone"
end

local FIST = { Knuckles = true, Fists = true }
-- summed bonuses of the talents a profile holds + its Path rank bonuses. weaponType (Formulas.EquipBonus) gates the
-- Weapon Arts; nil = count none of them.
function T.Bonus(profile, weaponType)
	local out = {}
	for _, id in ipairs(profile and profile.talents or {}) do
		local t = T.ById[id]
		local on = t ~= nil and (t.weapon == nil or t.weapon == weaponType or (t.weapon == "Knuckles" and FIST[weaponType or ""] == true))
			and T.FruitAwake(t, profile.fruit, FruitsCfg.HasFavor(profile)) -- 0.1.223: fruit cards sleep while you hold another fruit (or none); 0.1.234 favor cards once you ate one
		if on then
			for k, v in pairs(t.bonus or {}) do
				out[k] = (out[k] or 0) + v
			end
		end
	end
	for pathId, n in pairs(T.PathCounts(profile)) do
		local _, v = T.PathRank(pathId, n)
		if v > 0 then
			local k = T.PathById[pathId].key
			out[k] = (out[k] or 0) + v
		end
	end
	return out
end

-- 0.1.223: the fields the held, awake fruit cards add to a fruit skill when it is cast (nil = none). Deltas: each
-- value is added to the skill's own field (missing = 0). CombatService wraps the skill: setmetatable(mods, skill).
local MOD_FIELDS = { range = true, radius = true, ticks = true, hits = true, duration = true, splash = true, stun = true, slow = true,
	smoke = true, vanish = true, oil = true, knockDist = true, maxSteps = true, pushRadius = true, mult = true }
T.ModFields = MOD_FIELDS
function T.FruitMods(profile, skill)
	if not profile or not skill or not skill.fruit then
		return nil
	end
	local out
	for _, id in ipairs(profile.talents or {}) do
		local t = T.ById[id]
		local m = t and t.mod and t.mod[skill.id]
		if m and T.FruitAwake(t, profile.fruit) then
			out = out or {}
			for k, v in pairs(m) do
				out[k] = (out[k] or skill[k] or 0) + v
			end
		end
	end
	return out
end

-- assert-based self-check: 8 Paths x 10 with exactly one Keystone each, 5 Origins x 8 with one Oath each
do
	local perPath, keys, perOrigin, oaths = {}, {}, {}, {}
	for _, t in ipairs(T.List) do
		if t.path then
			perPath[t.path] = (perPath[t.path] or 0) + 1
			keys[t.path] = (keys[t.path] or 0) + (T.IsKeystone(t) and 1 or 0)
		elseif t.origin then
			perOrigin[t.origin] = (perOrigin[t.origin] or 0) + 1
			oaths[t.origin] = (oaths[t.origin] or 0) + (T.IsOath(t) and 1 or 0)
		end
		assert(type(t.text) == "string" and (next(t.bonus or {}) ~= nil or next(t.mod or {}) ~= nil), "talent text / bonus " .. t.id)
	end
	for _, pth in ipairs(T.Paths) do
		assert(perPath[pth.id] == 10 and keys[pth.id] == 1, "path " .. pth.id .. " needs 10 cards, 1 keystone")
	end
	for _, o in ipairs({ "Castaway", "MarineCadet", "BountyHunter", "Outlaw", "RelicSeeker" }) do
		assert(perOrigin[o] == 8 and oaths[o] == 1, "origin " .. o .. " needs 8 cards, 1 oath")
	end
	-- 3 Ironwall cards = rank 1 (DEF +3% on top of Iron Skin's 5%); a Sword Art counts only with a sword
	local b = T.Bonus({ talents = { "ThickHide", "IronSkin", "BulwarkBreath", "CleanDraw" } }, "Fists")
	assert(math.abs(b.defPct - 0.08) < 1e-9 and b.firstHit == nil, "talent bonus self-test")
	assert(T.Bonus({ talents = { "CleanDraw", "BoneBreaker" } }, "Fists").dmgBlunt == 0.08, "fist art self-test")
end

-- 0.1.368 source-story display names in every sentence (Config/StoryNames)
require(script.Parent.StoryNames).Deep(T, true)

return T
