-- Origins + starting weapons (remake R2, docs/Plan-Remake.md sec 6). Picked once when a character is created
-- (title menu: look -> ORIGIN -> WEAPON), saved as p.origin. R5 (0.1.26): every Origin but the Castaway starts on a
-- home island of its own (Config/Islands `origin`, World/OriginIslands), beside an NPC (`npc` role); the Castaway
-- washes up on Daybreak as before. Perks are plain numbers read by Origins.Mult (server: PlayerService.GiveExp,
-- MonsterService drops, ChestService, CombatService damage).
local O = {}

O.Order = { "Castaway", "MarineCadet", "BountyHunter", "Outlaw", "RelicSeeker" }
O.List = {
	Castaway = {
		name = "Castaway",
		icon = "compass",
		color = Color3.fromRGB(120, 200, 140),
		story = "Washed up on Daybreak with nothing but the clothes on your back.",
		perk = "Free path: join the Marines or the pirates whenever you like",
		limit = "No starting bonus",
		island = "Daybreak",
		npc = nil, -- the island spawn (camp fire)
	},
	MarineCadet = {
		name = "Marine Cadet",
		icon = "anchor",
		color = Color3.fromRGB(110, 160, 240),
		story = "Your last day at the Bastion Rock cadet academy. The Registrar has your first orders.",
		perk = "Starts in the Marines: salary by rank + a Seastone Bracer to arrest pirates",
		limit = "Marine ships and Marines are your side: you can never attack them",
		island = "BastionRock",
		npc = "Marine", -- the Marine Registrar in front of the academy
		faction = "Marine",
		kit = { { "SeastoneBracer", 1 } },
	},
	BountyHunter = {
		name = "Bounty Hunter",
		icon = "skull",
		color = Color3.fromRGB(240, 190, 80),
		story = "Smuggler's Hollow, where every wanted poster in the sea ends up. Big heads pay big.",
		perk = "Bosses give +30% EXP and Doubloons",
		limit = "Regular monsters give 20% less EXP",
		island = "SmugglersHollow",
		npc = "BossBoard",
		mult = { bossExp = 1.3, bossBeli = 1.3, mobExp = 0.8 },
	},
	Outlaw = {
		name = "Outlaw",
		icon = "flag",
		color = Color3.fromRGB(230, 90, 80),
		story = "The prison hulk ran aground on Shackle Reef in the storm. You walked out of your cell.",
		perk = "+20% EXP and Doubloons from humanoid enemies",
		limit = "Starts as a pirate with a bounty: Marines can arrest you",
		island = "ShackleReef",
		npc = "Guide", -- Rattle Jack at the escapees' camp
		faction = "Pirate",
		bounty = 5000,
		mult = { humanExp = 1.2, humanBeli = 1.2 },
	},
	RelicSeeker = {
		name = "Relic Seeker",
		icon = "book",
		color = Color3.fromRGB(190, 140, 240),
		story = "You read the old tide-script at the Inkwell archive, until a Marine raid, on orders from the World Government, took every book in it.",
		perk = "Chests and dungeons give +30% EXP and Doubloons",
		limit = "HUNTED: Marines who see you attack on sight (break their line of sight to lose them; safe on Inkwell Isle until Lv.10 and in town plazas). Deals 10% less damage until Lv.20",
		island = "InkwellIsle",
		npc = "Shop", -- the Librarian inside the Inkwell library
		mult = { chestExp = 1.3, chestBeli = 1.3, damage = 0.9, damageUntil = 20 },
		-- 0.1.397 (owner: "Origin Relic Seeker must have a drawback: the Marines hunt you when they see you").
		-- Read by Services/HuntService (+ MobBrain senses, ShipService NPC targets, TownGateService). Any Origin may
		-- carry a `hunt` table; only this one does. Rules (docs/Version-Notes.md 0.1.397):
		--   * Who hunts: land fighters of `faction` (Config/Factions.Of: Navy Raiders, Hulk Jailers, rogue + elite
		--     Marines, Mist Squad...) and that faction's NPC ships. Bosses keep their own logic.
		--   * Seeing = the normal monster sight (cone + clear line of sight, all-round up close) x heat.sight.
		--     A hunter that sees you turns hostile even if it is normally peaceful, shouts, "!" over its head,
		--     and you get the SPOTTED warning (banner + alarm + HUD tag) while any hunter keeps you in sight.
		--   * Breaking pursuit: out of its sight (line of sight or range) for heat.lose s, out of its patrol leash,
		--     a safe zone, or a pardon. Once you hit a hunter it is a normal fight (it chases to its leash).
		--   * Level scaling: heat by your level; a hunter more than levelGap levels above you does not bother
		--     (so a Lv.1 is only chased by low Marines); the home island is safe below homeSafeUntil and during
		--     the training (TutorialService.Safe).
		--   * Pardon: Marine standing Friendly or better (RepTier_Marine >= pardonTier: arrests, sinking pirates,
		--     enlisting) or being a Marine. Disguises are planned, not built.
		--   * Bounty: separate. A bounty still lowers Marine standing (Config/Factions BountyPer); a grudge (Hostile-)
		--     chases without the lose timer. Being hunted adds no bounty; killing hunters costs standing as usual.
		hunt = {
			faction = "Marine",
			homeSafeUntil = 10, -- the Origin's home island (Inkwell Isle) is safe below this level
			levelGap = 10, -- a hunter more than this many levels above you leaves you alone
			pardonTier = 1, -- Marine standing at or above this (Friendly) ends the hunt
			spottedFor = 6, -- s the SPOTTED tag stays after the last hunter lost sight of you
			heat = { -- the last row whose `from` your level reaches. sight = x monster sight, lose = s out of sight
				-- before a hunter gives up, ship = x NPC ship spotting range (340 studs)
				{ from = 1, name = "Rumoured", sight = 1.0, lose = 4, ship = 1.0 },
				{ from = 10, name = "Sought", sight = 1.35, lose = 7, ship = 1.2 },
				{ from = 25, name = "Hunted", sight = 1.7, lose = 10, ship = 1.4 },
			},
			shouts = { "RELIC SEEKER!", "THE INKWELL READER!", "SEIZE THE SCHOLAR!", "ORDERS FROM ABOVE: TAKE THEM!" },
			lost = { "Lost them...", "Where did they go?", "Spread out!" },
		},
	},
}
for id, o in pairs(O.List) do
	o.id = id
end
O.Default = "Castaway"

-- starting weapons: anyone can pick any of them (remake: no class locks). `item` = the Plain grade of that line.
O.WeaponOrder = { "Fists", "Kicks", "Katana", "Baton", "Musket", "Hammer", "Powders" }
O.Weapons = {
	-- 0.1.437 (owner): bare = you start with bare fists, no item (Street Fists are taught on Dawn Island, Config/Styles);
	-- `item` stays for the pick card's look and the Apply check
	Fists = { name = "Fists", item = "Knuckles_Plain", bare = true, dtype = "Blunt", stat = "MAR", icon = "w_Knuckles_Plain", desc = "Fast jabs, big finisher" },
	Kicks = { name = "Kicks", item = "Shoes_Plain", dtype = "Blunt", stat = "MAR", icon = "w_Shoes_Plain", desc = "Long reach, heavy kicks" },
	Katana = { name = "Katana", item = "Sword_Plain", dtype = "Slash", stat = "WPN", icon = "w_Sword_Plain", desc = "One blade. A sword master teaches two and three" },
	Baton = { name = "Wooden Staff", item = "StormBaton_Plain", dtype = "Blunt", stat = "WPN", icon = "pick_staff", desc = "A long wooden staff: quick taps, tricks and a vault" }, -- 0.1.58: the Navigator's weapon; 0.1.427 (owner): shown as "Wooden Staff"
	Musket = { name = "Musket", item = "Slingshot_Plain", dtype = "Pierce", stat = "WPN", icon = "pick_slingshot", desc = "Shoots from afar, needs Musket Balls" },
	Hammer = { name = "Hammer", item = "Hammer_Plain", dtype = "Blunt", stat = "WPN", icon = "w_Hammer_Plain", desc = "Slow, crushing blows" },
	Powders = { name = "Powders", item = "MedKit_Plain", dtype = "Element", stat = "WPN", icon = "w_MedKit_Plain", desc = "Thrown medicine dust, hits from range" },
}
O.DefaultWeapon = "Fists"

-- multiplier for one kind of reward / damage: kind = mobExp | bossExp | humanExp | humanBeli | bossBeli | chestExp |
-- chestBeli | damage. level is needed for "damage" (damageUntil).
function O.Mult(originId, kind, level)
	local o = O.List[originId or ""]
	local m = o and o.mult
	if not m or not m[kind] then
		return 1
	end
	if kind == "damage" and m.damageUntil and (level or 1) >= m.damageUntil then
		return 1
	end
	return m[kind]
end

-- 0.1.368 source-story display names (Config/StoryNames; ids stay): the Musket pick is a slingshot now
do
	local SN = require(script.Parent.StoryNames)
	if SN.On then
		SN.Names(O.Weapons, SN.OriginWeapons)
		SN.Deep(O, true)
	end
end

return O
