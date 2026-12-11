-- Pets v3 (docs/Plan-Pets-v3.md, owner OK 11 Dec 2026): six everyday animals with a pirate-sea job, 3 stages each.
-- Get them by HATCHING eggs (Dragon: Golden Egg only) or CAPTURING (Sea Bait below 35% HP: Cat from Jungle Tigers,
-- Monkey from Forest Monkeys). The active pet follows you (or perches on you while small), attacks what you attack,
-- gives a passive bonus per stage and has one ability (data below). Stage 3 Duck / Monkey / Parrot / Dragon are mounts.
-- Every pet rolls a colour palette when obtained (pal = { a, b, c [, r] [, hat, neck, mark] }: indices into the
-- pools below; r = Rare Coat) and can be named (TextService filtered, PetService).
-- bonus keys (Formulas.Compute): defPct, hpPct, atkPct, crit, flee, beliPct (one value per stage)
local P = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- palette pools per species: [1] main coat (Duck: body + head), [2] second coat / markings, [3] accent (collar,
-- saddle, sails; Duck: hat / neckwear). Mirrors PALETTES in tools/blender/voxel_pets3.py (keep them in step).
P.Palettes = {
	Cat = {
		{ rgb(226, 150, 86), rgb(150, 150, 160), rgb(56, 52, 62), rgb(236, 214, 170), rgb(150, 108, 70), rgb(112, 126, 152), rgb(246, 246, 246) },
		{ rgb(250, 246, 236), rgb(238, 222, 190), rgb(206, 206, 212), rgb(250, 190, 120), rgb(90, 84, 92) },
		{ rgb(210, 50, 56), rgb(40, 70, 150), rgb(30, 150, 140), rgb(230, 180, 40), rgb(130, 70, 170) },
	},
	Rabbit = {
		{ rgb(226, 200, 158), rgb(248, 248, 248), rgb(140, 118, 102), rgb(60, 56, 62), rgb(112, 80, 60), rgb(186, 186, 198), rgb(230, 150, 90) },
		{ rgb(252, 250, 244), rgb(244, 230, 200), rgb(214, 214, 220), rgb(250, 214, 214) },
		{ rgb(40, 60, 140), rgb(210, 50, 56), rgb(30, 150, 140), rgb(236, 180, 40), rgb(60, 60, 70) },
	},
	Duck = {
		{ rgb(248, 246, 238), rgb(240, 226, 196), rgb(180, 180, 188), rgb(150, 108, 74), rgb(74, 70, 80), rgb(246, 214, 116), rgb(124, 138, 166), rgb(190, 110, 66) },
		{ rgb(92, 62, 42), rgb(46, 44, 52), rgb(248, 248, 248), rgb(30, 130, 130), rgb(196, 92, 52), rgb(52, 110, 74), rgb(120, 70, 150) },
		{ rgb(206, 46, 50), rgb(40, 62, 140), rgb(30, 140, 130), rgb(246, 196, 34), rgb(120, 60, 160), rgb(56, 120, 60), rgb(54, 50, 60), rgb(246, 246, 246), rgb(240, 120, 40) },
	},
	Monkey = {
		{ rgb(134, 88, 56), rgb(204, 154, 72), rgb(132, 132, 138), rgb(58, 52, 52), rgb(172, 92, 50), rgb(222, 204, 164) },
		{ rgb(238, 204, 166), rgb(242, 190, 160), rgb(214, 190, 166), rgb(246, 232, 212) },
		{ rgb(206, 46, 50), rgb(40, 64, 140), rgb(30, 140, 130), rgb(120, 60, 160), rgb(50, 48, 56) },
	},
	Parrot = {
		{ rgb(38, 170, 160), rgb(212, 52, 52), rgb(42, 92, 204), rgb(122, 192, 62), rgb(242, 190, 40), rgb(132, 82, 192), rgb(246, 246, 246) },
		{ rgb(250, 122, 92), rgb(40, 60, 170), rgb(250, 210, 50), rgb(40, 150, 80), rgb(56, 52, 64), rgb(190, 30, 60) },
		{ rgb(246, 232, 202), rgb(252, 252, 252), rgb(246, 200, 70), rgb(250, 170, 190), rgb(150, 210, 250) },
	},
	Dragon = {
		{ rgb(58, 60, 146), rgb(170, 40, 52), rgb(46, 40, 58), rgb(232, 232, 242), rgb(110, 120, 142), rgb(232, 120, 50), rgb(112, 60, 162), rgb(30, 112, 152) },
		{ rgb(242, 216, 150), rgb(246, 236, 214), rgb(200, 206, 222), rgb(250, 170, 150), rgb(180, 226, 250) },
		{ rgb(252, 110, 90), rgb(246, 196, 60), rgb(200, 36, 50), rgb(40, 200, 200), rgb(250, 250, 250), rgb(255, 160, 40) },
	},
}
-- 1% "Rare Coat": the main coat comes from this set instead (sparkle tag in the Pets window)
P.RareCoats = { rgb(246, 204, 80), rgb(236, 240, 250), rgb(30, 28, 40), rgb(250, 150, 200) }
P.RareCoatChance = 0.01

-- Duck looks (owner: head = body colour, random accessories + face marking). Indices are saved on the pet.
P.Looks = {
	Duck = {
		hat = { "none", "tricorn", "beanie", "bandana", "goggles", "captain", "sou'wester" },
		neck = { "none", "scarf", "shells", "rope" },
		mark = { "plain", "eyestripe", "mask", "spots", "blaze", "cheeks", "eyering" },
		hatNames = { "No Hat", "Tricorn", "Knit Beanie", "Bandana", "Diving Goggles", "Captain's Cap", "Sou'wester" },
		neckNames = { "Bare Neck", "Scarf", "Shell Necklace", "Rope Collar" },
		markNames = { "Plain Face", "Eye Stripe", "Mask Band", "Spots", "Blaze", "Cheek Patches", "Eye Rings" },
	},
}

-- shape = placeholder body (client Controllers/Pets) until the voxel models load; fly = per stage
-- perch[stage] = where a small pet rides on its owner (Plan sec 3b); mount = stage 3 ride (Plan sec 3)
P.Species = {
	{
		id = "Cat", rarity = "Common", icon = "🐱", shape = "boar",
		stages = { "Bilgekit", "Deckmouser", "Rigging Lynx" }, bonus = { beliPct = { 0.05, 0.10, 0.16 } }, bonusText = "Doubloons",
		capture = { monster = "JungleTiger", chance = 0.15 }, material = "CrabShell",
		ability = { id = "LuckyWhiskers", name = "Lucky Whiskers", kind = "lootRoll", chance = { 0.04, 0.07, 0.10 },
			text = "%d%% chance a kill drops its loot twice", show = "chance" },
		attack = { archetype = "MeleeBox", hits = 1, text = "pounce + claw swipe" },
		perch = { { spot = "Head" }, { spot = "Drape" } },
		mount = nil, -- later (owner): Rigging Lynx ground mount, pounce leap
	},
	{
		id = "Rabbit", rarity = "Uncommon", icon = "🐰", shape = "boar",
		stages = { "Dunebun", "Tidehopper", "Gale Hare" }, bonus = { flee = { 3, 6, 10 } }, bonusText = "FLEE",
		material = "BoarTusk",
		ability = { id = "FleetFoot", name = "Fleet Foot", kind = "ownerSpeed", pct = { 0.03, 0.06, 0.10 },
			text = "Your walk speed +%d%%", show = "pct" },
		attack = { archetype = "MeleeBox", hits = 2, text = "forepaw jab-jab" },
		perch = { { spot = "ShoulderL" } },
		mount = nil, -- later (owner): Gale Hare ground mount, double hop
	},
	{
		id = "Duck", rarity = "Rare", icon = "🦆", shape = "bird", looks = "Duck",
		stages = { "Puddlebill", "Wakewader", "Galleon Drake" }, bonus = { defPct = { 0.04, 0.08, 0.14 } }, bonusText = "DEF",
		material = "SailCloth",
		ability = { id = "DownCoat", name = "Down Coat", kind = "waterRun", fromStage = 3,
			text = "As a mount it runs on the sea surface" },
		attack = { archetype = "MeleeBox", hits = 1, knockback = 6, text = "bill peck + wing buffet" },
		perch = { { spot = "Head" } },
		mount = { stage = 3, kind = "ground", speed = 30, waterRun = true },
	},
	{
		id = "Monkey", rarity = "Epic", icon = "🐒", shape = "boar",
		stages = { "Powderpip", "Fusehand", "Kegback" }, bonus = { atkPct = { 0.04, 0.08, 0.13 } }, bonusText = "ATK",
		capture = { monster = "ForestMonkey", chance = 0.02 }, material = "SharkfolkFin",
		ability = { id = "PowderToss", name = "Powder Toss", kind = "splash", radius = { 5, 7, 9 },
			text = "Its hits are powder bombs (splash %d studs)", show = "radius" },
		attack = { archetype = "LinearProjectile", splash = true, text = "thrown powder bomb" },
		perch = { { spot = "Back" }, { spot = "Back" } },
		mount = { stage = 3, kind = "ground", speed = 30, jump = 1.6 },
	},
	{
		id = "Parrot", rarity = "Legendary", icon = "🦜", shape = "bird", fly = { false, true, true },
		stages = { "Squawklet", "Chartwing", "Compass Macaw" }, bonus = { crit = { 3, 6, 10 } }, bonusText = "CRIT",
		material = "TidecoreShard",
		ability = { id = "Lookout", name = "Lookout", kind = "chestPing", every = 20, range = { 80, 120, 160 },
			text = "Every 20 s marks the nearest chest within %d studs", show = "range" },
		attack = { archetype = "LinearProjectile", firstHit = true, text = "dive peck" },
		perch = { { spot = "ShoulderL" }, { spot = "ShoulderL" } },
		mount = { stage = 3, kind = "fly", speed = 58 },
	},
	{
		id = "Dragon", rarity = "Mythic", icon = "🐉", shape = "serpent", fly = { false, true, true }, goldenOnly = true,
		stages = { "Saltling", "Squallwyrm", "Typhoon Sailwyrm" }, bonus = { atkPct = { 0.08, 0.14, 0.22 } }, bonusText = "ATK",
		material = "LeviathanScale",
		ability = { id = "SquallBreath", name = "Squall Breath", kind = "breath", every = 8, mult = { 2, 2.5, 3 }, width = 4, length = 30,
			text = "Every 8 s a breath line for %sx a pet hit", show = "mult" },
		attack = { archetype = "LinearProjectile", width = 4, text = "breath line" },
		perch = { { spot = "Back" } },
		mount = { stage = 3, kind = "fly", speed = 72 },
	},
}

-- old Sea Companions (before v3) -> new species, same rarity (PetService migrates saves once, p.petsV = 3)
P.Migrate = { Hermit = "Cat", Boarlet = "Rabbit", Gull = "Duck", Puffer = "Monkey", Lantern = "Parrot", Leviathan = "Dragon" }
P.SaveVersion = 3

P.ById = {}
P.ByMonster = {}
for _, s in ipairs(P.Species) do
	P.ById[s.id] = s
	local pools = P.Palettes[s.id]
	s.color, s.accent = pools[1][1], pools[3][1] -- default palette (placeholders, FX tints)
	if s.capture then
		P.ByMonster[s.capture.monster] = s
	end
end

-- Eggs (items "SeaEgg" / "GoldenEgg"). Weights are shown in the game (odds disclosure).
P.Eggs = {
	SeaEgg = { name = "Sea Egg", icon = "🥚", rarity = "Uncommon", weights = { Cat = 40, Rabbit = 32, Duck = 20, Monkey = 8 } },
	GoldenEgg = { name = "Golden Egg", icon = "🪺", rarity = "Epic", weights = { Duck = 38, Monkey = 34, Parrot = 25, Dragon = 3 } },
}
-- Chance to find an egg in an exploration chest, by chest tier
P.ChestEggs = {
	Wooden = { egg = "SeaEgg", chance = 0.05 },
	Silver = { egg = "SeaEgg", chance = 0.10 },
	Golden = { egg = "GoldenEgg", chance = 0.15 },
	Captain = { egg = "GoldenEgg", chance = 0.30 },
}

P.Capture = { BaitItem = "SeaBait", MaxHpRatio = 0.35, Range = 40 }
P.MaxPets = 30
P.MaxLevel = 50
P.EvolveAt = { 15, 35 } -- level needed for stage 2 / stage 3
-- evolution cost: Doubloons x rarity multiplier + species material
P.EvolveCost = { { beli = 3000, material = 10 }, { beli = 25000, material = 25 } }
P.RarityMult = { Common = 1, Uncommon = 1.5, Rare = 2, Epic = 3, Legendary = 5, Mythic = 8, Secret = 8 }
P.ExpShare = 0.5 -- the active pet gets this share of the Base EXP you earn
P.AttackEvery = 1.6 -- seconds
P.AttackScale = { base = 0.15, perLevel = 0.01 } -- pet hit = owner ATK x (base + perLevel x level)

-- names (owner: renaming costs; the first name is free). Filtered on the server (TextService).
P.NameMax = 20
P.RenameCost = 2000 -- Doubloons for every rename after the first name
P.RenameCooldown = 60 -- seconds between name submissions (per player, server-side)

function P.ExpToNext(level)
	return math.floor(40 * level ^ 1.6)
end

-- ---- palettes ------------------------------------------------------------------------------------------------
local function near(c1, c2)
	return math.abs(c1.R - c2.R) + math.abs(c1.G - c2.G) + math.abs(c1.B - c2.B) < 0.35
end

-- roll a palette for a new pet (rand(n) -> 1..n; the server passes a Random)
P.SouwesterYellow = 4 -- Duck accessory pool index of fisherman yellow
P.SouwesterYellowChance = 65 -- percent

function P.RollPalette(speciesId, rand)
	local pools = P.Palettes[speciesId]
	if not pools then
		return nil
	end
	local pal = { a = rand(#pools[1]), b = rand(#pools[2]), c = rand(#pools[3]) }
	if rand(1000) <= P.RareCoatChance * 1000 then
		pal.r = rand(#P.RareCoats)
	end
	local sp = P.ById[speciesId]
	local lk = sp and sp.looks and P.Looks[sp.looks]
	if lk then
		pal.hat, pal.neck, pal.mark = rand(#lk.hat), rand(#lk.neck), rand(#lk.mark)
		-- owner (11 Dec): the sou'wester is fisherman yellow by default; other accessory colours still roll sometimes
		if lk.hat[pal.hat] == "sou'wester" and rand(100) <= P.SouwesterYellowChance then
			pal.c = P.SouwesterYellow
		end
		-- a marking always shows: re-pick the marking colour while it is too close to the body colour
		for _ = 1, 8 do
			if not near(P.PaletteColors(speciesId, pal)[1], pools[2][pal.b]) then
				break
			end
			pal.b = rand(#pools[2])
		end
	end
	return pal
end

-- the three slot colours of a saved palette (missing / old saves -> defaults)
function P.PaletteColors(speciesId, pal)
	local pools = P.Palettes[speciesId]
	if not pools then
		return { Color3.new(1, 1, 1), Color3.new(1, 1, 1), Color3.new(1, 1, 1) }
	end
	pal = pal or {}
	local function pick(pool, i)
		return pool[math.clamp(math.floor(tonumber(i) or 1), 1, #pool)]
	end
	local main = pal.r and P.RareCoats[pal.r] or pick(pools[1], pal.a)
	return { main, pick(pools[2], pal.b), pick(pools[3], pal.c) }
end

-- Duck look parts (tools/blender/voxel_pets3.py export_duck): every look is in the model as "<Part>_v<n>"
-- (Head = face marking, Hat = hat, Collar = neckwear; n = pal.mark / pal.hat / pal.neck, 1 = plain / bare).
-- Returns false for a variant this pet did not roll, else true and the part's real name.
local LOOK_KEY = { Head = "mark", Hat = "hat", Collar = "neck" }
function P.LookPart(name, pal)
	local base, v = string.match(name, "^(%a+)_v(%d+)$")
	local key = base and LOOK_KEY[base]
	if not key then
		return true, name
	end
	return tonumber(v) == ((pal and tonumber(pal[key])) or 1), base
end

-- palette <-> compact string for the "Pet" attribute ("a.b.c.r.hat.neck.mark", 0 = none)
function P.EncodePalette(pal)
	pal = pal or {}
	return table.concat({ pal.a or 1, pal.b or 1, pal.c or 1, pal.r or 0, pal.hat or 0, pal.neck or 0, pal.mark or 0 }, ".")
end

function P.DecodePalette(s)
	local t = {}
	for n in string.gmatch(s or "", "%d+") do
		table.insert(t, tonumber(n))
	end
	local function z(v)
		return (v and v > 0) and v or nil
	end
	return { a = t[1] or 1, b = t[2] or 1, c = t[3] or 1, r = z(t[4]), hat = z(t[5]), neck = z(t[6]), mark = z(t[7]) }
end

-- display text for a species' ability at a stage
function P.AbilityText(sp, stage)
	local ab = sp and sp.ability
	if not ab then
		return ""
	end
	if ab.fromStage and stage < ab.fromStage then
		return ab.name .. " (stage " .. ab.fromStage .. "): " .. ab.text
	end
	local v = ab.show and ab[ab.show] and ab[ab.show][stage]
	if v and ab.show ~= "mult" and v < 1 then
		v = math.floor(v * 100 + 0.5)
	end
	return ab.name .. ": " .. (v and string.format(ab.text, v) or ab.text)
end

return P
