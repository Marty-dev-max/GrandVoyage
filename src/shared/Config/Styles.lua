-- Fighting styles (0.1.437-remake, owner 12 Dec 2026: "progression by travel, like the source story"). A style = one
-- Weapon Arts line (Config/Classes tier-1 class). You start with the ONE style you picked at character creation
-- (Config/Origins weapon pick; picking Fists = bare fists, no Street Fists item) and learn the others from a trainer
-- NPC on their island (role "Trainer", attribute Style = the style id; the sword style = the Whetstone dojo master,
-- role "SwordMaster"). Shops no longer sell weapons. The skills (Arts) of a style you have not learned are locked:
-- SkillSets hides them, CombatService refuses them, LearnSkill refuses them. You may still swing any weapon you own
-- (basic attacks), and a famous weapon's own 2 signature skills (Config/WeaponSkills) stay usable without the lesson.
-- Saved on the profile: p.styles = { [styleId] = true } (learned), p.styleGifts = { [styleId] = true } (the trainer
-- already handed you the style's starter weapon), p.stylesV = 1. Old saves keep every style they had a weapon or
-- Arts progress for (S.Migrate, DataService). Server: Services/StyleService ("LearnStyle"), client: Panels.Trainer.
local S = {}

-- style id = the Weapon Arts (class) id it opens
S.Order = { "Brawler", "Swordsman", "Sniper", "Cook", "Navigator", "Shipwright", "Doctor" }
S.List = {
	Brawler = { name = "Fist Style", item = "Knuckles_Plain", origin = "Fists", island = "Daybreak", wtypes = { "Fists", "Knuckles" }, icon = "knuckles" },
	Swordsman = { name = "Sword Style", item = "Sword_Plain", origin = "Katana", island = "Whetstone", wtypes = { "Sword", "DualSword", "TriSword" }, icon = "sword" },
	Sniper = { name = "Slingshot Style", item = "Slingshot_Plain", origin = "Musket", island = "Honeyslope", wtypes = { "Slingshot" }, icon = "pick_slingshot" },
	Cook = { name = "Leg Style", item = "Shoes_Plain", origin = "Kicks", island = "Barracuda", wtypes = { "Shoes" }, icon = "w_Shoes_Plain" },
	Navigator = { name = "Staff Style", item = "StormBaton_Plain", origin = "Baton", island = "Mikan", wtypes = { "StormBaton" }, icon = "pick_staff" },
	Shipwright = { name = "Hammer Style", item = "Hammer_Plain", origin = "Hammer", island = "ConchBay", wtypes = { "Hammer" }, icon = "w_Hammer_Plain" },
	Doctor = { name = "Powder Medicine", item = "MedKit_Plain", origin = "Powders", island = "Epilogue", wtypes = { "MedKit" }, icon = "w_MedKit_Plain" },
}
for id, st in pairs(S.List) do
	st.id = id
end

-- the trainers. ONE table for every name a player reads (IP rule, CLAUDE.md: NPC names stay original; their looks may
-- resemble the source characters, World/ModelFactory NPC_LOOK by `look`). To use other names, change `name` here only.
-- `look` = the NPC_LOOK key (stable), `lines` = what they say: greet (you do not know the style), teach (the lesson),
-- gift (you knew the style but never got its weapon from them), done (afterwards).
S.Trainers = {
	Brawler = {
		name = "Mugi Strawcap", look = "TrainerFist", sub = "Fist Style Trainer",
		lines = {
			greet = "\"Hey! You wanna punch harder? Fists are the best! No sword, no gun, just you and your knuckles!\"",
			teach = "\"Plant your feet, swing from the hip, and never let go of what you want. Here, wear these: they're Street Fists!\"",
			gift = "\"You already fight with your fists? Good! Then take these Street Fists, they hit way harder.\"",
			done = "\"I'm gonna be the strongest on every sea. You too, right? Then keep punching!\"",
		},
	},
	Swordsman = {
		name = "Master Ironreed", look = "Master Ironreed", sub = "Sword Dojo",
		lines = {
			greet = "\"A blade is not a stick to wave. Kneel, and I will show you the first cut.\"",
			teach = "\"Breathe in, draw, cut, breathe out. One blade first. Take this katana and practise until it sings.\"",
			gift = "\"You know the first cut already. A swordsman should still carry steel: take this one.\"",
			done = "\"Every blade starts as one. Master it, and I will teach you to carry more.\"",
		},
	},
	Sniper = {
		name = "Fibb Longnose", look = "TrainerSling", sub = "Slingshot Trainer",
		lines = {
			greet = "\"Halt! You stand before the great Fibb Longnose, captain of a thousand fearless men! ...Fine, it's three kids. Wanna learn to shoot?\"",
			teach = "\"Pull, aim a hair above, let go. The trick is to never miss, and to brag only when you hit. Take this Twig Slingshot!\"",
			gift = "\"You shoot already? Then you deserve a proper slingshot. A gift from the bravest warrior of the sea!\"",
			done = "\"I once hit a sea king in the eye from two islands away. True story. Mostly.\"",
		},
	},
	Cook = {
		name = "Sanzo Curlbrow", look = "TrainerLeg", sub = "Leg Style Trainer",
		lines = {
			greet = "\"A cook never fights with his hands: they're for the food. You want to learn to fight with your legs?\"",
			teach = "\"Balance on one foot, turn the hip, snap the kick. Heavy, light, heavy. These are a Deckhand's boots, wear them.\"",
			gift = "\"You kick already? Not bad. Take these boots, they hold up better in a brawl.\"",
			done = "\"Come back hungry. A fighter who skips meals loses to one who doesn't.\"",
		},
	},
	Navigator = {
		name = "Nemi Tangerine", look = "TrainerStaff", sub = "Staff Trainer",
		lines = {
			greet = "\"You want my lessons? They're not free... oh, alright, the first one is. Know anything about a staff?\"",
			teach = "\"Tap, twist, vault. A staff is about timing and reading the wind. Here's a Wooden Staff, don't lose it.\"",
			gift = "\"You twirl a staff already? Then take a better one. You owe me a tangerine.\"",
			done = "\"I'm drawing a map of every sea. Bring me news of an island I don't know yet.\"",
		},
	},
	Shipwright = {
		name = "Rivet Mallory", look = "TrainerHammer", sub = "Hammer Trainer",
		lines = {
			greet = "\"Swinging a hammer is half a carpenter's trade and half a brawler's. Want to learn the brawler half?\"",
			teach = "\"Let the head do the work. Lift high, drop heavy, never in a hurry. This Wooden Mallet is yours.\"",
			gift = "\"Know your way round a hammer, eh? Then take a proper mallet from my bench.\"",
			done = "\"A good hammer fixes a hull in the morning and breaks a skull at night.\"",
		},
	},
	Doctor = {
		name = "Doc Tonic", look = "TrainerDoctor", sub = "Medicine Trainer",
		lines = {
			greet = "\"Herbs heal, and the right dust in the wrong eyes stops a fight. Shall I teach you a doctor's way to fight?\"",
			teach = "\"Grind, measure, throw. Never breathe in your own powder. This Herb Pouch will get you started.\"",
			gift = "\"You know your powders. Take a fresh pouch from my shelf.\"",
			done = "\"Come back if you get poisoned. Or if you poison someone by mistake.\"",
		},
	},
}

-- the Rogue Town sword shop (role "BladeShop": the only place the Mystery Blade is sold now)
S.BladeShop = {
	name = "Onepine", sub = "Sword Shop", look = "BladeShopKeeper", island = "Epilogue",
	line = "\"Welcome! Blades from every sea. Pay a little and I'll open the chest: most are good plain steel, a few are famous. Can you tell which?\"",
}

-- Arts (class) id -> style id (the sword styles' Twin Blades / Phantom Edge Arts belong to the sword style)
S.ByArts = { DualBlade = "Swordsman", TriBlade = "Swordsman" }
-- weapon type -> style id
S.ByWeaponType = {}
-- Origins weapon pick -> style id
S.ByOrigin = {}
for id, st in pairs(S.List) do
	S.ByArts[id] = id
	for _, w in ipairs(st.wtypes) do
		S.ByWeaponType[w] = id
	end
	S.ByOrigin[st.origin] = id
end

-- the style of a class / Arts id (nil = not a style: Common, Fruit, Toki, signature skills ...)
function S.OfArts(classId)
	return S.ByArts[classId or ""]
end

-- learned? An unmigrated profile (p.styles nil, e.g. read before the load migration) counts every style as learned.
function S.Learned(p, styleId)
	if not p or not styleId or not S.List[styleId] then
		return true
	end
	if type(p.styles) ~= "table" then
		return true
	end
	return p.styles[styleId] == true
end

-- may this profile use the skills of Arts `classId`? (classes that are no style are always open)
function S.ArtsOpen(p, classId)
	local id = S.OfArts(classId)
	return id == nil or S.Learned(p, id)
end

-- "Learn the Leg Style from Sanzo Curlbrow (Baratie)" for a locked Arts; islandName = function(islandId) -> name
function S.LockText(classId, islandName)
	local st = S.List[S.OfArts(classId) or ""]
	local tr = st and S.Trainers[st.id]
	if not st or not tr then
		return "Learn this style from its trainer first"
	end
	return "Learn the " .. st.name .. " from " .. tr.name .. (islandName and (" (" .. islandName(st.island) .. ")") or "")
end

-- DataService load migration (once, p.stylesV): an old save keeps every style it could fight with before 0.1.437 =
-- bare fists, the styles of every weapon it owns, and every Arts it has progress in. weaponTypeOf(itemId) -> type|nil.
function S.Migrate(p, weaponTypeOf, classes)
	if not p or p.stylesV == 1 then
		return
	end
	p.stylesV = 1
	local styles = type(p.styles) == "table" and p.styles or {}
	styles.Brawler = true
	local gifts = type(p.styleGifts) == "table" and p.styleGifts or {}
	for _, e in ipairs(type(p.inventory) == "table" and p.inventory or {}) do
		local t = type(e) == "table" and type(e.id) == "string" and weaponTypeOf(e.id)
		local id = t and S.ByWeaponType[t]
		if id then
			styles[id] = true
			gifts[id] = true
		end
	end
	local function arts(classId)
		local id = S.OfArts(classId)
		if id then
			styles[id] = true
		end
	end
	arts(p.class)
	for c in pairs(type(p.classProgress) == "table" and p.classProgress or {}) do
		arts(c)
	end
	-- a learned Arts skill counts too
	for skillId, lv in pairs(type(p.skills) == "table" and p.skills or {}) do
		local sk = classes and classes.SkillById[skillId]
		if sk and (tonumber(lv) or 0) > 0 then
			arts(sk.class)
		end
	end
	p.styles = styles
	p.styleGifts = gifts
end

return S
