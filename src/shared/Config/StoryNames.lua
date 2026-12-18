-- StoryNames (0.1.368-remake, owner 11 Dec 2026, docs/Plan-Story-Names.md): the source-story display names.
-- Owner, after the takedown-risk warning: "เรื่องชื่อ ผล สกิลแล้วก็โมเดลอาวุธเปลี่ยนทั้งหมด ใช้ตามเรื่องไปเลย ถ้าจะโดนค่อยเปลี่ยนกลับ"
-- (+ islands; monsters / bosses keep original names, only Silent Claw Captain and Mist Commodore got the owner's picks).
--
-- DISPLAY NAMES ONLY. Ids, save keys, DataStore fields, asset ids and anim clip names never change: every config keeps
-- its own original strings and calls the Apply* functions below at load (bottom of Config/Fruits, Classes, Items,
-- Islands, ...). ROLLBACK = set S.On = false (or edit one table): every name and every sentence goes back to the source.
--
-- Two kinds of table:
--   by id  (S.Fruits, S.Skills, S.Items, S.Islands, S.Monsters, ...): the `name` field of that entry
--   S.Phrases: old phrase -> new phrase, run over every player-facing sentence (descs, quests, dialogue, notices).
--     Case-sensitive, whole words only, longest first, one pass (a new name is never renamed again).
--     S.WeaponPhrases (the musket line became Usopp-style slingshots) run only where the player's own weapon is meant,
--     never on the Navy's muskets (Firing Drill, Branch 167 sentries, rifle monsters).
-- The Gomu Gomu kit (Config/Bounce B.Names, lane bounce-fruit-v2) is renamed by S.ApplyBounce at the end of Config/Bounce.
local S = {}

S.On = true

-- ===== Fruits (Config/Fruits F.List[].name) =====
S.Fruits = {
	Bounce = "Gomu Gomu no Mi",
	Blaze = "Mera Mera no Mi",
	Haze = "Moku Moku no Mi",
	Ward = "Bari Bari no Mi",
	Split = "Bara Bara no Mi",
	Slick = "Sube Sube no Mi",
}
-- the Gomu Gomu fruit shows this name while Gear 5 is on (owner)
S.Gear5Fruit = "Hito Hito no Mi, Model: Nika"


-- ===== Gomu Gomu kit (Config/Bounce B.Names; owner: the FULL "Gomu Gomu no <move>" form) =====
-- Gear 2 moves become "Gomu Gomu no Jet <move>", Gear 3 moves "Gomu Gomu no Gigant <move>" (owner exception 11 Dec 2026).
S.BouncePrefix = "Gomu Gomu no "
S.BounceMoves = { Pistol = "Pistol", Gatling = "Gatling", Bazooka = "Bazooka", Axe = "Axe", Rifle = "Rifle" }
S.BounceExtra = { Rocket = "Gomu Gomu no Rocket", Pachinko = "Gomu Gomu no Pachinko", Cannonball = "Gomu Gomu no Gigant Cannonball", Gear2Dash = "Soru" }
S.BounceGear = { Gear2 = "Jet", Gear3 = "Gigant" }

-- called by Config/Bounce before it returns: B.Names + B.NameOf + B.Names.Gear5Fruit
function S.ApplyBounce(B)
	if not S.On then
		return
	end
	for key, move in pairs(S.BounceMoves) do
		if B.Names[key] then
			B.Names[key] = S.BouncePrefix .. move
		end
	end
	B.Names.Gear5Fruit = S.Gear5Fruit
	-- 0.1.372 (bounce lane): the grab passive + the Gear 2 dash (owner picks 11 Dec 2026)
	for key, name in pairs(S.BounceExtra) do
		B.Names[key] = name
	end
	local plain = B.NameOf
	function B.NameOf(skillId, gear)
		local key = B.MoveKey[skillId]
		local move = key and S.BounceMoves[key]
		if not move then
			return plain(skillId, gear)
		end
		local word = gear and S.BounceGear[gear]
		return S.BouncePrefix .. (word and (word .. " ") or "") .. move
	end
end

-- ===== Skills by id (fruit skills, weapon arts, boss-weapon signatures, Toki) =====
S.Skills = {
	-- Mera Mera (Ace)
	F_FireFist = "Hiken",
	F_FlamePillar = "Hibashira",
	F_Emberflies = "Hotarubi",
	F_Inferno = "Dai Enkai: Entei",
	F_CinderRain = "Higan",
	-- Moku Moku (Smoker)
	F_SmokeFist = "White Blow",
	F_SmokeGrip = "White Snake",
	F_SmokeCage = "White Out",
	F_WhiteOut = "White Vine",
	-- Bari Bari (Bartolomeo)
	F_BarrierBash = "Bari Bari no Pistol",
	F_BarrierWall = "Barrier Bulls",
	F_BarrierDome = "Barrier Ball",
	F_PrismLance = "Barrier Crash",
	F_GlassStairs = "Barrierbility: Stairs",
	-- Bara Bara (Buggy)
	F_SplitCannon = "Bara Bara Ho",
	F_SplitFestival = "Bara Bara Festival",
	F_SplitRunner = "Bara Bara Car",
	F_ChopRush = "Bara Bara Ho: Kirihanashi",
	-- Sube Sube (Alvida)
	F_SlickSlide = "Sube Sube Spur",
	-- Swords (Zoro): Ittoryu / Nitoryu / Santoryu
	OniSlash = "Oni Giri",
	TornadoCut = "Tatsumaki",
	FlyingSlash = "36 Pound Phoenix",
	IronBody = "Tekkai",
	CrossWind = "72 Pound Cannon",
	WhirlingPair = "Nitoryu: Taka Nami",
	ShadowStep = "Nitoryu: Rashomon",
	PhantomRush = "Rengoku Oni Giri",
	TriWave = "108 Pound Phoenix",
	EdgeStorm = "Santoryu: Tatsumaki",
	PhantomLunge = "Santoryu: Oni Giri",
	-- Kicks (Sanji)
	HookKick = "Collier Shoot",
	BanquetKick = "Party Table Kick Course",
	HeatedLeg = "Diable Jambe: Flambage Shot",
	-- Slingshot (Usopp)
	LeadPellet = "Lead Star",
	BlazeShot = "Flame Star",
	SmokePellet = "Smoke Star",
	EagleEye = "Sniper King",
	-- Baton (Nami)
	MirageVeil = "Mirage Tempo",
	-- Powders (Chopper) / Hammer (Franky) / Fists (Garp)
	Adrenaline = "Rumble Ball",
	HammerSmash = "Strong Hammer",
	IronFist = "Fist of Love",
	-- boss-weapon signatures (Config/WeaponSkills, ids get the W_ prefix there)
	W_SilentSteps = "Shakushi",
	W_SharkDash = "Shark on Darts",
	W_GnashingSpin = "Shark on Tooth",
}

-- ===== Sword styles (Config/SwordStyles) + the arts classes that carry the same names (Config/Classes) =====
S.Styles = { Single = "Ittoryu", Dual = "Nitoryu", Triple = "Santoryu" }
-- owner 11 Dec 2026: Santoryu holds the third sword in the MOUTH (WeaponService, the Bag statue, VFX colour).
-- false = the old Phantom Edge look (a see-through violet blade floating at the right shoulder)
S.SantoryuMouth = true
S.Classes = { DualBlade = "Nitoryu", TriBlade = "Santoryu" }

-- ===== Weapons + items by item id (Config/Items) =====
S.Items = {
	-- Usopp's slingshots (the whole gun line is slingshots now, owner)
	Slingshot_Grand = "Kabuto",
	Slingshot_Supreme = "Kuro Kabuto",
	Slingshot_Reed = "Reedline Slingshot",
	Slingshot_Gull = "Gullsight Slingshot",
	-- Nami's Clima-Tact
	StormBaton_Master = "Clima-Tact",
	StormBaton_Grand = "Perfect Clima-Tact",
	StormBaton_Supreme = "Sorcery Clima-Tact",
	-- famed swords
	Blade_Whitevow = "Wado Ichimonji",
	Blade_CrimsonThread = "Sandai Kitetsu",
	Blade_Coralvein = "Shusui",
	Blade_IndigoRain = "Shigure",
	Blade_Kelpwhisper = "Kikoku",
	Blade_Gullwing = "Enma",
	Blade_Saltfang = "Gryphon",
	Blade_Seafoam = "Yubashiri",
	-- boss weapons (the bosses keep their names)
	Blade_Hushclaw = "Neko no Te",
	Blade_Reefgnasher = "Kiribachi",
	SeastoneJitte = "Nanashaku Jitte",
	Blade_Nightfall = "Yoru", -- 0.1.399 gold-tier greatsword (Plan D2)
}
-- typeLabel per weapon type (the line's label on every item of that type)
S.TypeLabels = { Shoes = "Black Leg Style" }

-- ===== Ammo by ammo id (Config/Ammo; the item names follow) =====
S.Ammo = { Musket = "Lead Star", Ember = "Flame Star", Blast = "Exploding Star", Star = "Firebird Star" }

-- ===== Origin weapon picks (Config/Origins O.Weapons[id].name) =====
S.OriginWeapons = { Musket = "Slingshot" }
-- per-item weapon models (0.1.372; tools/blender/voxel_weapons.py Wep_<model>): Items `model` = Assets.Weapons/<model>
-- 0.1.376 famed swords (Plan D2): BladeModel spec fields merged over Items[id].blade (runtime blocks, no upload)
S.Blades = {
	Blade_Whitevow = { guard = "D9B850", pommel = "D9B850", wrap = "FFFFFF", wrap2 = "E8E8F0", scabbard = "F6F6FA", glow = false }, -- Wado Ichimonji
	Blade_CrimsonThread = { guard = "B8913A", wrap = "2A1416", wrap2 = "B0202A", scabbard = "B0202A", pommel = "B8913A", hamon = "F4EEE0" }, -- Sandai Kitetsu (0.1.399 hamon)
	Blade_Coralvein = { blade = "2A2A32", edge = "707080", guard = "1A1A1E", wrap = "1E1E26", wrap2 = "6A1020", pommel = "B8913A", scabbard = "4A0E16", glow = false }, -- Shusui
	Blade_Kelpwhisper = { shape = "nodachi", hilt = "cross", fur = "F2EEE6", blade = "D8DEE6", edge = "FFFFFF", guard = "C9A441", wrap = "1E1E26", wrap2 = "F0EEE6", pommel = "C9A441", scabbard = "1E1E26", glow = false }, -- Kikoku
	Blade_Gullwing = { hilt = "flower", guard = "C9A441", wrap = "3A2A5A", wrap2 = "1A1424", pommel = "C9A441", scabbard = "2A1A3A", glow = false }, -- Enma
	Blade_Saltfang = { blade = "C9CFD8", edge = "F0F4F8", guard = "D9A441", wrap = "3A2418", pommel = "D9A441", scabbard = "2A1A12", glow = false }, -- Gryphon
	SeastoneJitte = { lenMul = 1.35 }, -- 0.1.399 Nanashaku Jitte (seven shaku: longer rod)
	Blade_Seafoam = { blade = "DDE2EA", edge = "FFFFFF", guard = "B8BCC8", wrap = "F4F4F6", wrap2 = "C8CCD4", pommel = "B8BCC8", scabbard = "E8E8EC" }, -- Yubashiri
}
-- 0.1.399 model looks (Plan B18 / G2 M16): AssetService loads the right-hand asset under the left-hand name
-- 0.1.400 (owner, after the before/after sheets: "เอา bay serpent กับ lion circus แบบเดิม"): the Sea King serpent and the
-- big-maned lion are NOT used; both keep their original look. Their builders stay (serpent.py --story, voxel_monsters.py
-- CircusLionSK) but the SK GLBs are never uploaded. Table kept empty for later swaps: { Mon_X = "Mon_XSK" }.
S.ModelSwap = {}
S.ItemModels = { Slingshot_Grand = "Kabuto", Slingshot_Supreme = "KuroKabuto",
	-- 0.1.399 Clima-Tact line (each has its own folded <model>Pack worn at the hip when calm)
	StormBaton_Master = "ClimaTact", StormBaton_Grand = "PerfectClimaTact", StormBaton_Supreme = "SorceryClimaTact" }

-- ===== Islands (Config/Islands: island name + the world names) =====
S.Islands = {
	Daybreak = "Dawn Island",
	ConchBay = "Shells Town",
	Marmalade = "Orange Town",
	Honeyslope = "Syrup Village",
	Barracuda = "Baratie",
	Mikan = "Conomi Islands",
	Epilogue = "Loguetown",
	InkwellIsle = "Ohara",
	Whetstone = "Shimotsuki Village",
}
S.World = { RedLine = "Red Line", Peak = "Reverse Mountain", NextSea = "Grand Line", Calm = "Calm Belt" }

-- ===== Monsters + bosses by monster id (Config/Monsters): only the owner's two picks =====
-- ===== Boss looks (0.1.372, owner: "แต่รูปลักษณ์อยากให้เหมือนๆ"): fields merged over Config/MonsterLooks (false = remove) =====
S.Looks = {
	AxeCaptain = { hair = "Spiky Top", hair1 = "F0D060", mark = false, acc = { "JawPlate", "CapeNavy" }, held = "HeldAxeHand" },
	CaptainConfetti = { hair = "Twin Tails", hair1 = "3A6AD8", shirt1 = "E8502C", shirt2 = "FFFFFF", acc = { "BigClownNose", "SkullCaptainHat", "CapeCrimson" },
		held = "HeldKnives", attack = "Sword_Slash" },
	SilentClaw = { hair = "Slick Back", hair1 = "1C1A22", eyes = "Calm", mouth = "Flat", mark = false, shirt = "Open Jacket", shirt1 = "1E1E26", shirt2 = "F0F0F0",
		pants1 = "1E1E26", shoes = "Buckle Boots", acc = { "HushglassSpecs" }, held = "HeldLongClaws" },
	ArmadaAdmiral = { hair = "Buzz", hair1 = "1C1A20", acc = { "ArmadaPlate", "CapeCrimson" }, held = "HeldGreatLance", attack = "Hammer_Smash" },
	SawtoothOverlord = { acc = { "SawNose", "SharkToothNecklace" }, shirt = "Open Vest", shirt1 = "F2F0E8", shirt2 = "4A7A3A", held = "HeldSawSword", attack = "Sword_Slash" },
	MistCommodore = { hair = "Slick Back", hair1 = "E8E8EE", eyes = "Stern", mouth = "Flat", mark = false, shirt = "Open Jacket", shirt1 = "EBEBF5", shirt2 = "E2C8AA",
		acc = { "TwinCigars", "FurCollar" }, held = "HeldLongJitte", attack = "Hammer_Smash" },
	-- 0.1.375: the other humanoid bosses (docs/Plan-Story-Names.md G1)
	BanditChief = { hair = "Messy", hair1 = "1A1614", acc = { "BeardDark", "ChiefFurMantle", "CapeBrown" } },
	SpoiledEnsign = { hair = "Bowl", mouth = "Smug" },
	BeastTamer = { hair = "Fluffy", acc = { "BearEarHair", "TamerWhip" }, shirt1 = "8A6A48", shirt2 = "D8C8A0", mark = false },
	RingMaster = { hair = "Slick Back", hair1 = "3A2A20", mark = false, shirt1 = "2E5A3A", shirt2 = "E0C060", acc = { "LongScarf" },
		held = "HeldCutlass", attack = "Sword_Slash" },
	DepthsWarden = { hair = "Bald", skin = "2E3446", shirt = "Dojo Gi", shirt1 = "F0EEE6", shirt2 = "E0DCD0", pants1 = "F0EEE6", shoes = "Barefoot",
		acc = { "MantaHead", "BlackBelt" }, held = false, attack = "Brawler_Hook" },
	IronreedTwin = { hair = "Ponytail", acc = { "HushglassSpecs" }, mark = false },
}

S.Monsters = { SilentClaw = "Captain Kurou", MistCommodore = "Commodore Smokar",
	PeerlessHawk = "Hawk Eye" } -- owner 11 Dec 2026: the secret duel boss (id PeerlessHawk, own name "Peerless Hawk")

-- ===== Phrases for sentences (see the header). Longest first is sorted for you. =====
S.Phrases = {
	-- Devil Fruits
	{ "Cursed Fruits", "Devil Fruits" }, { "Cursed Fruit", "Devil Fruit" }, { "cursed fruits", "devil fruits" },
	{ "cursed fruit", "devil fruit" }, { "CURSED FRUIT", "DEVIL FRUIT" },
	{ "Bounce Bounce no Mi", "Gomu Gomu no Mi" }, { "Blaze Blaze no Mi", "Mera Mera no Mi" },
	{ "Haze Haze no Mi", "Moku Moku no Mi" }, { "Shield Shield no Mi", "Bari Bari no Mi" }, { "Ward Ward no Mi", "Bari Bari no Mi" },
	{ "Split Split no Mi", "Bara Bara no Mi" }, { "Slick Slick no Mi", "Sube Sube no Mi" },
	-- Haki (the English Armament / Observation / Conqueror stay, owner)
	{ "Toki", "Haki" }, { "TOKI", "HAKI" }, { "toki", "haki" },
	-- islands + world
	{ "Daybreak Island", "Dawn Island" }, { "Daybreak", "Dawn Island" }, { "Conch Bay", "Shells Town" },
	{ "Marmalade Town", "Orange Town" }, { "Marmalade", "Orange Town" },
	{ "Honeyslope Village", "Syrup Village" }, { "Honeyslope", "Syrup Village" },
	{ "Barracuda Bistro", "Baratie" }, { "Barracuda", "Baratie" },
	{ "Mikan Isles", "Conomi Islands" }, { "Mikan", "Conomi" },
	{ "Epilogue Town", "Loguetown" }, { "Epilogue", "Loguetown" },
	{ "Inkwell Isle", "Ohara" }, { "Inkwell", "Ohara" },
	{ "Whetstone Isle", "Shimotsuki Village" }, { "Whetstone", "Shimotsuki Village" },
	{ "Azure East", "East Blue" }, -- 0.1.476 Brief A2 (owner 19 Dec 2026): the sea name, next to the SagaName "East Blue Saga"
	{ "Crimson Wall", "Red Line" }, { "Backflow Peak", "Reverse Mountain" }, { "Doldrums", "Calm Belt" },
	{ "Grand Current", "Grand Line" }, { "Wild Current", "Grand Line" },
	-- bosses (owner's picks)
	{ "Silent Claw Captain", "Captain Kurou" }, { "Mist Commodore", "Commodore Smokar" },
	-- sword styles, leg style, sword grades
	{ "Phantom Edge", "Santoryu" }, { "Twin Blades", "Nitoryu" }, { "One Blade", "Ittoryu" },
	-- Santoryu bites the third sword (S.SantoryuMouth)
	{ "a third that floats at your shoulder and cuts on its own", "a third held in your mouth" },
	{ "a phantom third at your shoulder", "a third held in your mouth" }, { "then the phantom blade", "then the blade in your mouth" },
	{ "The phantom blade pulls you", "The blade in your mouth pulls you" }, { "(two swords + a floating third)", "(two swords + a third in the mouth)" },
	{ "Leg Style", "Black Leg Style" },
	{ "Forty Fathoms", "Ryo Wazamono" }, { "Twenty Tides", "O Wazamono" }, { "Seven Crowns", "Saijo O Wazamono" },
	-- weapons
	{ "Whitevow", "Wado Ichimonji" }, { "Crimson Thread", "Sandai Kitetsu" }, { "Coralvein", "Shusui" },
	{ "Indigo Rain", "Shigure" }, { "Kelpwhisper", "Kikoku" }, { "Gullwing", "Enma" }, { "Saltfang", "Gryphon" },
	{ "Seafoam Katana", "Yubashiri" }, { "Silent Claws", "Neko no Te" }, { "Shark Saw", "Kiribachi" },
	{ "Seastone Jitte", "Nanashaku Jitte" }, { "Stardrop Sling", "Kabuto" }, { "Skybreaker", "Kuro Kabuto" },
	{ "Folding Baton", "Clima-Tact" }, { "Tide Baton", "Perfect Clima-Tact" }, { "Mariner's Rod", "Sorcery Clima-Tact" },
	{ "Reedline Musket", "Reedline Slingshot" }, { "Gullsight Musket", "Gullsight Slingshot" },
	{ "Ember Shot", "Flame Star" }, { "Blast Shot", "Exploding Star" }, { "Star Shot", "Firebird Star" },
	-- skill names inside other sentences
	{ "Blaze Fist", "Hiken" }, { "Flame Twister", "Hibashira" }, { "Emberflies", "Hotarubi" }, { "Cinder Rain", "Higan" },
	{ "Smoke Fist", "White Blow" }, { "Smoke Grip", "White Snake" }, { "Smoke Cage", "White Out" }, { "White Out", "White Vine" },
	{ "Smoke Flight", "White Launcher" },
	{ "Ward Pistol", "Bari Bari no Pistol" }, { "Barrier Wall", "Barrier Bulls" }, { "Barrier Dome", "Barrier Ball" },
	{ "Prism Lance", "Barrier Crash" }, { "Glass Stairway", "Barrierbility: Stairs" },
	{ "Rocket Forearm", "Bara Bara Ho" }, { "Scatter Storm", "Bara Bara Festival" }, { "Split Runner", "Bara Bara Car" },
	{ "Phantom Hand", "Bara Bara Ho: Kirihanashi" }, { "Slick Slide", "Sube Sube Spur" },
	{ "Demon Cross", "Oni Giri" }, { "Tornado Cut", "Tatsumaki" }, { "Flying Slash", "36 Pound Phoenix" },
	{ "Iron Body", "Tekkai" }, { "Cross Wind", "72 Pound Cannon" }, { "Whirling Pair", "Nitoryu: Taka Nami" },
	{ "Shadow Step", "Nitoryu: Rashomon" }, { "Phantom Rush", "Rengoku Oni Giri" }, { "Three-Edge Wave", "108 Pound Phoenix" },
	{ "Edge Storm", "Santoryu: Tatsumaki" }, { "Phantom Lunge", "Santoryu: Oni Giri" },
	{ "Hook Kick", "Collier Shoot" }, { "Banquet Spin", "Party Table Kick Course" },
	{ "Tabletop Tempest", "Diable Jambe: Flambage Shot" },
	{ "Lead Pellet", "Lead Star" }, { "Blaze Shot", "Flame Star" }, { "Smoke Pellet", "Smoke Star" }, { "Eagle Eye", "Sniper King" },
	{ "Mirage Veil", "Mirage Tempo" }, { "Adrenaline Shot", "Rumble Ball" }, { "Hammer Smash", "Strong Hammer" },
	{ "Iron Fist", "Fist of Love" }, { "Silent Steps", "Shakushi" }, { "Shark Dash", "Shark on Darts" },
	{ "Gnashing Spin", "Shark on Tooth" },
}

-- the player's gun line became slingshots: only where the player's own weapon / ammo is meant
S.WeaponPhrases = {
	{ "Musket Balls", "Lead Stars" }, { "Musket Ball", "Lead Star" }, { "musket balls", "lead stars" },
	{ "musket ball", "lead star" }, { "Muskets", "Slingshots" }, { "Musket", "Slingshot" },
	{ "muskets", "slingshots" }, { "musket", "slingshot" },
}

-- ===== engine =====
local function compile(list)
	local out = {}
	for _, pair in ipairs(list) do
		local old = pair[1]
		local pat = string.gsub(old, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
		-- whole words: a frontier before a leading word char and after a trailing one
		if string.find(old, "^[%w]") then
			pat = "%f[%w]" .. pat
		end
		if string.find(old, "[%w]$") then
			pat = pat .. "%f[%W]"
		end
		table.insert(out, { old = old, pat = pat, new = pair[2] })
	end
	table.sort(out, function(a, b)
		return #a.old > #b.old
	end)
	return out
end
local PHRASES = compile(S.Phrases)
local WEAPON_PHRASES = compile(S.WeaponPhrases)

local function run(s, list)
	if not string.find(s, "%a") then
		return s
	end
	local slots = nil
	for i, ph in ipairs(list) do
		if string.find(s, ph.old, 1, true) then
			local n
			s, n = string.gsub(s, ph.pat, "\1" .. i .. "\2")
			if n > 0 then
				slots = true
			end
		end
	end
	if slots then
		s = string.gsub(s, "\1(%d+)\2", function(i)
			return list[tonumber(i)].new
		end)
	end
	return s
end

-- one sentence -> the story names (returns s unchanged when off)
function S.Text(s, weapon)
	if not S.On or type(s) ~= "string" then
		return s
	end
	s = run(s, PHRASES)
	if weapon then
		s = run(s, WEAPON_PHRASES)
	end
	return s
end

-- keys whose single-word strings are display text too (a sentence always has a space; ids never sit under these keys)
local DISPLAY_KEYS = { name = true, title = true, label = true, typeLabel = true, subtitle = true, full = true, short = true }

-- every player-facing string of a config table, in place (ids = no space, not under a display key, are left alone)
function S.Deep(t, weapon, seen)
	if not S.On or type(t) ~= "table" then
		return t
	end
	seen = seen or {}
	if seen[t] then
		return t
	end
	seen[t] = true
	for k, v in pairs(t) do
		if type(v) == "string" then
			if string.find(v, " ", 1, true) or DISPLAY_KEYS[k] then
				local nv = S.Text(v, weapon)
				if nv ~= v then
					t[k] = nv
				end
			end
		elseif type(v) == "table" then
			S.Deep(v, weapon, seen)
		end
	end
	return t
end

-- set `name` of entries found by id in a map or list: S.Names(byIdTable, S.Skills)
function S.Names(byId, names)
	if not S.On then
		return
	end
	for id, nm in pairs(names) do
		local e = byId[id]
		if type(e) == "table" then
			e.name = nm
		end
	end
end

return S
