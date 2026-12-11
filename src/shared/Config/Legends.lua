-- Legends = Unique Scenarios (U1, docs/Plan-Legends.md sec 1): hidden stories with no marker. A story unlocks when
-- its secret `trigger` is met by what the player really does, then shows a gold UNIQUE SCENARIO banner and appears
-- in Quests -> Legends. Server: Services/LegendService. Everything about a story lives here.
--
-- A condition (trigger entries and step goals use the same shape):
--   kind    = "Kill" | "Parry" | "Spare" | "Rob"   (events: MonsterService kill, a parry of that monster's blow,
--             MobBrain deeds on a monster that surrendered)
--             | "Arrive" (target = a spot id in L.Spots: you walked into it; LegendService checks every 2 s)
--             | "Talk"   (target = NPC role, `island` = where: you talked to that NPC)
--             | "Veteran" (you helped kill a Veteran monster, VeteranService) | "Grudge" (that Veteran had taken you down)
--             | "Defend" (target = Convoy | ShopRaid | FarmRaid | DockRaid: you saved it, Sea / Island events)
--   target  = monster id (nil = any)        count = how many (default 1)
--   targets = a list instead of one target (any of them counts)
--   island  = only counts on that island (Talk)
--   tide    = true -> a Veteran only counts if it was raised by the Red Tide
--   flawless = true -> a Kill only counts if that monster never hurt you in the fight
--   night   = true -> only counts at night (Shared/Modules/DayClock)
--   resetOn = "Hit" | "Die" -> the count drops to 0 when a monster hurts you / when you are knocked out (streaks)
--   U8 (Kill only): weapon = "Fists" | "Sword" | ... (or a list: WeaponInfo.TypeOf at the kill), within = seconds from
--             your first hit to the kill, noPotion / noSkill = true (no item used / no skill cast since your first
--             hit), gap = n (the monster was at least n levels above you),
--             fruit = true (you have eaten a Cursed Fruit), shipHp = 0.7 (you stood on your own ship, its hull at
--             least that full)
--   U8 batch 4 events: "Sail" (every 2 s you stand on a ship: zone = SeaZones name, morale = below this),
--             "Island" (target = island id: you set foot on it), "Launch" (a real ship sets out: parts = at least
--             this many different part kinds, one of every category), "Legend" (target = a story you finished)
--   any kind: rep = { Marine = 1, Pirate = 1 } (at least that standing tier with each), bounty = n (at least),
--             merciful = true (you never cut down a monster that gave up), distinct = true (count only targets not
--             counted yet: N different islands / captains / stories)
--   U8 (0.1.156): secret = L.Secrets id (Kill step goals only: that secret mini boss, spawned for you on its spot);
--             a spot with `y` only counts with your root at least that high (world Y: the big top's tent poles)
--   | "Deliver" (step goals only): items = { { id, n } } handed over when you walk into spot `target`, or talk to NPC
--             role `target` on `island`; the items are taken from your bag
-- trigger = list of conditions, ALL needed (each keeps its own count; counts run from the first time you play).
-- steps   = in order: { text, goal = condition } or { text, choice = { { id, label, ending } } }; after the last
--           goal step with no choice, `ending` (default "done") is reached.
-- endings = { text, title = Titles id (granted, Special), items = { { id, n } }, beli, rep = { Faction = n }, flag }
-- island  = the story's island (its rumors are told there); nil = the whole sea (rumors on every island)
-- hints   = half-told rumors (never the answer): Rowan / the Tavern Keeper of that island tell one when you talk to
--           them while the story is still hidden (LegendService.OnTalk)
-- clues   = clearer rumors (optional): told instead of `hints` on an island that is Friendly or better (U4 Affinity)
-- at      = the spot where the story starts (L.Spots): Rowan's Old Compass points at it while the story is hidden
-- A story with a choice step can be chosen again with a Legend Rewind (Store, Gems): the old ending's title, flag and
-- reputation are taken back; the items / beli of an ending are paid only the first time you reach it.
local BOSS = require(script.Parent.BossNames) -- display names still open with the owner
local Islands = require(script.Parent.Islands)

local L = {}

L.Order = { "TigerOath", "MonkeyBanana", "BanditOut", "BoarParry", "RagmawMercy", "RowanCompass", "RedTide", "SeaRemembers", "MerchantSaved",
	-- U8 batch 1 (0.1.140)
	"RecruitCantShoot", "WolfKennel", "EnsignLedger", "AxeArmRematch", "LionWontPerform", "ClownWithoutPaint", "ConfettiEncore",
	"CatNeverSleeps", "NannyClove", "HypnoPendulum", "SilentClawGlove",
	-- U8 batch 2 (0.1.146)
	"StarvedLastMeal", "ChefSecretRecipe", "GunnerMisfire", "AdmiralSecondFleet", "OrangeGroveDebt", "GrannyRindMap",
	"BrawlerOfTheDeep", "OverlordSaw", "MistWalker", "BountyHunterCode", "CommodoreSeastone", "HarborMasterLedger",
	-- U8 batch 3 (0.1.151)
	"InstructorDrill", "GullThiefRing", "DesertersLetter", "WharfKingDebt", "RatTunnels", "OldGaffBottle", "Jailbreak", "WardensKeys",
	"PrisonerKnows", "InkKingTomb", "GraveRobberRegret", "DiggerDeepestHole", "RoninHundredDuels", "BladeChoseYou", "IronreedRival",
	-- U8 batch 4 (0.1.155): the whole sea
	"GhostShipDoldrums", "SerpentEgg", "Turncoat", "CaptainsMap", "GentlemanOutlaw", "ShipwrightMasterpiece", "FlawlessVoyage", "FirstSeaLegend",
	-- U8 (0.1.156): catalog #13
	"TrapezeNoNet",
}

-- hidden places, in the island's own layout numbers (World/<Island>.lua: X / Z from the center, before the island is
-- scaled and turned) so they stay on the same rock when the map moves. r = how close counts as "there".
L.Spots = {
	["Daybreak:TigerDen"] = { island = "Daybreak", x = -145, z = -100, r = 34 },
	["Daybreak:MonkeyGrove"] = { island = "Daybreak", x = -150, z = 88, r = 32 },
	["Daybreak:BoarMeadow"] = { island = "Daybreak", x = 75, z = -155, r = 36 },
	["Daybreak:BanditHill"] = { island = "Daybreak", x = -30, z = -105, r = 26 },
	-- Rowan's Old Compass: the four far corners of the island (next to the corner chests and the lighthouse rock)
	["Daybreak:Lighthouse"] = { island = "Daybreak", x = 150, z = 172, r = 26 },
	["Daybreak:NorthWoods"] = { island = "Daybreak", x = -192, z = 118, r = 22 },
	["Daybreak:SouthWoods"] = { island = "Daybreak", x = -186, z = -124, r = 22 },
	["Daybreak:FarFields"] = { island = "Daybreak", x = 140, z = -112, r = 28 },
	-- U8 (0.1.140): spots on the monster grounds of Config/Islands (the same layout numbers as their spawn offsets)
	["ConchBay:Kennel"] = { island = "ConchBay", x = -30, z = 79, r = 12 }, -- the guard wolves' street (terrace 2)
	["ConchBay:EnsignPost"] = { island = "ConchBay", x = 0, z = 79, r = 10 }, -- Velour's post between the wolves
	["ConchBay:TrainingLawn"] = { island = "ConchBay", x = -52, z = -2, r = 16 },
	["ConchBay:Courtyard"] = { island = "ConchBay", x = 24, z = 0, r = 16 }, -- the Axe-Arm Captain's yard
	["Marmalade:ClownCamp"] = { island = "Marmalade", x = 0, z = 38, r = 16 }, -- the Crew's checkpoint on the crossroads
	["Marmalade:BigTop"] = { island = "Marmalade", x = 0, z = -40, r = 22 },
	["Marmalade:LionGroves"] = { island = "Marmalade", x = 0, z = -192, r = 22 }, -- the orange groves on the hill
	["Honeyslope:CatAlley"] = { island = "Honeyslope", x = -130, z = 115, r = 30 },
	["Honeyslope:ThugHollow"] = { island = "Honeyslope", x = 125, z = 125, r = 28 },
	["Honeyslope:ClawLair"] = { island = "Honeyslope", x = 145, z = -120, r = 22 }, -- Silent Claw's lair
	["Honeyslope:Village"] = { island = "Honeyslope", x = 0, z = 165, r = 30 }, -- the shops at the top of the slope
	-- U8 batch 2 (0.1.146)
	["Barracuda:StarvedDeck"] = { island = "Barracuda", x = 84, z = 70, r = 20 },
	["Barracuda:GunDeck"] = { island = "Barracuda", x = 0, z = -100, r = 20 },
	["Mikan:SharkGrounds"] = { island = "Mikan", x = -135, z = 120, r = 30 },
	["Mikan:SawCamp"] = { island = "Mikan", x = 135, z = 120, r = 30 },
	["Mikan:OctoReef"] = { island = "Mikan", x = -90, z = -120, r = 28 },
	["Mikan:Palace"] = { island = "Mikan", x = 20, z = -140, r = 22 }, -- Sawtooth's courtyard
	["Epilogue:HunterRow"] = { island = "Epilogue", x = -160, z = 150, r = 30 },
	["Epilogue:MistGround"] = { island = "Epilogue", x = 170, z = -160, r = 30 },
	["Epilogue:BellTower"] = { island = "Epilogue", x = 0, z = 0, r = 12 }, -- the bell tower in the central square
	["Epilogue:Scaffold"] = { island = "Epilogue", x = 0, z = -215, r = 20 }, -- the old execution platform (Mist Commodore)
	-- U8 batch 3 (0.1.151): the Origin islands + Whetstone
	["BastionRock:SupplySheds"] = { island = "BastionRock", x = -82, z = 58, r = 18 },
	["BastionRock:CliffPines"] = { island = "BastionRock", x = -92, z = -46, r = 16 },
	["BastionRock:AcademyGate"] = { island = "BastionRock", x = 0, z = 120, r = 14 }, -- the foot of the academy path
	["SmugglersHollow:BackWharf"] = { island = "SmugglersHollow", x = 70, z = 52, r = 18 },
	["SmugglersHollow:Scrub"] = { island = "SmugglersHollow", x = -84, z = 34, r = 16 },
	["ShackleReef:Wreck"] = { island = "ShackleReef", x = -24, z = -176, r = 22 }, -- the prison hulk (0.1.129 Rumhold layout)
	["InkwellIsle:OldRuins"] = { island = "InkwellIsle", x = 76, z = -58, r = 20 },
	["InkwellIsle:InkWoods"] = { island = "InkwellIsle", x = -86, z = -30, r = 16 },
	["Whetstone:Glade"] = { island = "Whetstone", x = 84, z = 30, r = 18 }, -- the Duelists' Glade
	-- U8 (0.1.156) #13 Trapeze: the two pole peaks of the big top (World/Marmalade BIGTOP.p = 22, top 44 = world Y
	-- ~95.5 measured in the baked place). `y` = you only count as there with your root at least this high (world Y).
	["Marmalade:PoleWest"] = { island = "Marmalade", x = -22, z = -40, r = 4, y = 94 },
	["Marmalade:PoleEast"] = { island = "Marmalade", x = 22, z = -40, r = 4, y = 94 },
}

-- U8 (0.1.156) secret mini bosses: a stronger one-off of a monster that only comes out for a player whose Legend step
-- asks for it (goal `secret = id`): LegendService spawns it on its spot `at` when that player comes near (and at night
-- for `night` ones), for that player only, and takes it away when they leave. The kill reports info.secret.
-- base = Config/Monsters id (its model), levels = added to its level, hpMult / atkMult / defMult / exp = x the base,
-- scale = model size x, drops = { id, chance, min, max } like Config/Monsters.
L.Secrets = {
	OneHorn = { base = "WildBoar", name = "One-Horn, Lord of the Meadow", at = "Daybreak:BoarMeadow", levels = 10, hpMult = 16,
		atkMult = 2.4, defMult = 1.6, exp = 8, scale = 2.0, drops = { { "BoarTusk", 1, 8, 12 }, { "ChiefFurMantle", 0.5, 1, 1 }, { "SteelOre", 1, 2, 4 } } },
	StripedKing = { base = "JungleTiger", name = "The Striped King", at = "Daybreak:TigerDen", night = true, levels = 10, hpMult = 18,
		atkMult = 2.6, defMult = 1.6, exp = 8, scale = 1.9, drops = { { "TigerPelt", 1, 6, 10 }, { "BeardDark", 0.3, 1, 1 } } },
	GrabhandKing = { base = "ForestMonkey", name = "Old Grabhand, the Monkey King", at = "Daybreak:MonkeyGrove", levels = 8, hpMult = 24,
		atkMult = 3.0, defMult = 2.0, exp = 10, scale = 1.8, drops = { { "MonkeyFur", 1, 8, 12 }, { "CompassCharm", 0.25, 1, 1 }, { "MeatOnBone", 1, 3, 5 } } },
	-- O4 / O6 (0.1.298) Origin chapters (Config/OriginChapters): the same one-off mini bosses, wanted by a chapter step.
	-- Chapter 2 (~Lv 12-20): stronger cousins of the home-island monsters
	Saltjaw = { base = "MountainBandit", name = "Saltjaw the Wrecker", at = "Daybreak:Lighthouse", levels = 8, hpMult = 12,
		atkMult = 2.0, defMult = 1.5, exp = 6, scale = 1.4, drops = { { "SteelOre", 1, 2, 4 }, { "MeatOnBone", 1, 3, 5 } } },
	GulletJim = { base = "MountainBandit", name = "'Gullet' Jim, Wanted Pirate", at = "SmugglersHollow:Scrub", levels = 8, hpMult = 12,
		atkMult = 2.0, defMult = 1.5, exp = 6, scale = 1.3, drops = { { "WantedPoster", 1, 1, 1 }, { "SteelOre", 1, 2, 3 } } },
	RedLedgerRook = { base = "RoninDuelist", name = "Rook of the Red Ledger", at = "Whetstone:Glade", levels = 2, hpMult = 4,
		atkMult = 1.2, defMult = 1.3, exp = 5, scale = 1.15, drops = { { "WantedPoster", 1, 1, 1 }, { "SteelOre", 1, 2, 4 } } },
	TurnkeyBrask = { base = "HulkWarden", name = "Turnkey Brask", at = "BastionRock:SupplySheds", night = true, levels = 11, hpMult = 3,
		atkMult = 2.4, defMult = 1.8, exp = 5, scale = 1.25, drops = { { "RustyShackle", 1, 2, 3 }, { "SteelOre", 1, 2, 3 } } },
	MossbackGuardian = { base = "JungleTiger", name = "The Moss-Backed Guardian", at = "Daybreak:NorthWoods", levels = 12, hpMult = 20,
		atkMult = 3.0, defMult = 2.0, exp = 8, scale = 2.0, drops = { { "TigerPelt", 1, 4, 6 }, { "CompassCharm", 0.2, 1, 1 } } },
	-- Chapter 3 (~Lv 45-55): heads of the Origin's own story
	Hollowmere = { base = "StarvedPirate", name = "Captain Hollowmere", at = "Epilogue:Scaffold", levels = 6, hpMult = 5,
		atkMult = 1.2, defMult = 1.4, exp = 4, scale = 1.3, drops = { { "TreasureMap", 1, 1, 1 }, { "TidecoreShard", 1, 1, 2 } } },
	Brasswell = { base = "MarineRifleman", name = "Commodore Brasswell", at = "ConchBay:Courtyard", levels = 33, hpMult = 25,
		atkMult = 4.0, defMult = 3.0, exp = 4, scale = 1.3, drops = { { "MarineBadge", 1, 2, 3 }, { "TidecoreShard", 1, 1, 2 } } },
	OldVarn = { base = "HypnoThug", name = "Old Varn, Chief of Hunters", at = "SmugglersHollow:BackWharf", levels = 16, hpMult = 7,
		atkMult = 1.75, defMult = 1.5, exp = 4, scale = 1.25, drops = { { "WantedPoster", 1, 2, 3 }, { "TidecoreShard", 1, 1, 2 } } },
	QuartermasterSilt = { base = "ArmadaRaider", name = "Quartermaster Silt", at = "Barracuda:StarvedDeck", levels = 9, hpMult = 5,
		atkMult = 1.3, defMult = 1.1, exp = 4, scale = 1.3, drops = { { "CutPurse", 1, 2, 4 }, { "TidecoreShard", 1, 1, 2 } } },
	InkSentinel = { base = "OctofolkBrute", name = "The Ink Sentinel", at = "Mikan:OctoReef", levels = 2, hpMult = 2,
		atkMult = 1.05, defMult = 1.05, exp = 4, scale = 1.5, drops = { { "TreasureMap", 1, 1, 1 }, { "TidecoreShard", 1, 1, 2 } } },
}

-- world position (Vector2 x, z) + radius of a spot: island center + layout offset x WorldScale, turned like the island
function L.SpotPos(id)
	local sp = L.Spots[id]
	local isl = sp and Islands.ById[sp.island]
	if not isl then
		return nil
	end
	local S = Islands.Scale or 1
	local v = Vector2.new(sp.x, sp.z) * S
	local yaw = isl.yaw or 0
	local c, s = math.cos(yaw), math.sin(yaw)
	v = Vector2.new(c * v.X + s * v.Y, -s * v.X + c * v.Y)
	return Vector2.new(isl.x, isl.z or 0) + v, sp.r * S
end

L.Scenarios = {
	TigerOath = {
		name = "Oath of the Striped King", island = "Daybreak", tier = 2, icon = "🐯", at = "Daybreak:TigerDen",
		hints = { "They say the old tiger only shows itself to someone its claws have never touched.", "Tigers hunt by moonlight. So does whoever they fear." },
		clues = { "Beat three Jungle Tigers under the moon without one scratch, and the Striped King comes looking for you." },
		trigger = { { kind = "Kill", target = "JungleTiger", count = 3, flawless = true, night = true } },
		intro = "Three tigers fell under the moon without a single claw touching you. Somewhere in the jungle, an old king is watching.",
		steps = {
			{ text = "Prove it: defeat 5 Jungle Tigers at night without being hurt (a scratch resets it)",
				goal = { kind = "Kill", target = "JungleTiger", count = 5, flawless = true, night = true, resetOn = "Hit" } },
			-- U8 (0.1.156): the king itself comes out of the trees (secret mini boss, night only)
			{ text = "The Striped King steps out of the trees to test you: beat it in the Tiger Den, at night",
				goal = { kind = "Kill", target = "JungleTiger", secret = "StripedKing", night = true } },
			{ text = "The Striped King sinks to the ground, beaten, and bows its head before you. What do you do?", choice = {
				{ id = "spare", label = "Lower your blade", ending = "spare" },
				{ id = "claim", label = "Take its fang", ending = "claim" },
			} },
		},
		endings = {
			spare = { text = "The king slips back into the trees. The jungle feels a little friendlier.", title = "Tigerfriend", beli = 2500, rep = { Town = 5 }, items = { { "TigerPelt", 5 } } },
			claim = { text = "You take the great fang. The jungle goes quiet around you.", title = "Fangtaker", items = { { "StripedFang", 1 } }, beli = 1500, flag = "TigerSlain" },
		},
	},
	MonkeyBanana = {
		name = "The Monkey King's Banana", island = "Daybreak", tier = 1, icon = "🐒", at = "Daybreak:MonkeyGrove",
		hints = { "Those grove monkeys respect stubborn folk. Fall down out there and they forget your face.", "Somebody in that grove wears a crown of banana leaves. Only the tireless ever see him." },
		clues = { "Thirty grove monkeys without once going down. Do that and the Monkey King steals your lunch himself." },
		trigger = { { kind = "Kill", target = "ForestMonkey", count = 30, resetOn = "Die" } },
		intro = "Thirty monkeys and you never went down. A big grey monkey snatched your snacks and ran off laughing!",
		steps = {
			{ text = "Chase his band down: defeat 15 Forest Monkeys", goal = { kind = "Kill", target = "ForestMonkey", count = 15 } },
			-- U8 (0.1.156): the king drops out of the canopy himself (secret mini boss)
			{ text = "Old Grabhand, the Monkey King, drops out of the canopy in the grove: beat him",
				goal = { kind = "Kill", target = "ForestMonkey", secret = "GrabhandKing" } },
			{ text = "The Monkey King is cornered, clutching a golden banana. What now?", choice = {
				{ id = "forgive", label = "Let him keep the banana", ending = "forgive" },
				{ id = "punish", label = "Take the banana back", ending = "punish" },
			} },
		},
		endings = {
			forgive = { text = "He chatters happily and tosses you some meat he 'found'.", title = "Monkeyfriend", items = { { "MeatOnBone", 5 } }, beli = 800 },
			punish = { text = "You pry the golden banana loose. It is surprisingly heavy... it is gold!", title = "BananaBaron", beli = 2500 },
		},
	},
	BanditOut = {
		name = "The Bandit Who Wanted Out", island = "Daybreak", tier = 2, icon = "🏳️", at = "Daybreak:BanditHill",
		hints = { "Not every bandit on that hill wants to be there. Show them mercy and word gets around." },
		clues = { "Spare five of the Bandit Hill lot when they throw down their blades. The one who wants out will find you." },
		trigger = { { kind = "Spare", target = "MountainBandit", count = 5 } },
		intro = "Word spreads on the mountain: you spare those who yield. One bandit wants to leave the gang for good.",
		steps = {
			{ text = "The young bandit begs for a way out. Where do you send him?", choice = {
				{ id = "harbor", label = "Walk him to the harbor", ending = "harbor" },
				{ id = "marines", label = "Hand him to the Marines", ending = "marines" },
				{ id = "train", label = "Teach him to fight right", ending = "train" },
			} },
		},
		endings = {
			harbor = { text = "He boards a merchant ship with a grateful wave. The townsfolk heard about it.", title = "SecondChances", rep = { Town = 10 }, beli = 1000 },
			marines = { text = "The Marines pay the bounty on his head. He doesn't look at you.", rep = { Marine = 10 }, beli = 4000 },
			train = { text = "He trains with you until sunset, then swears to sail free.", title = "OutlawsMentor", rep = { Pirate = 10 }, beli = 1000 },
		},
	},
	BoarParry = {
		name = "The Boar That Never Falls", island = "Daybreak", tier = 2, icon = "🐗", at = "Daybreak:BoarMeadow",
		hints = { "A boar charge is a fine thing to turn aside, if you can keep your nerve for a long, long while." },
		clues = { "Turn aside ten boar charges in a row without getting hurt. The meadow herd will notice." },
		trigger = { { kind = "Parry", target = "WildBoar", count = 10, resetOn = "Hit" } },
		intro = "Ten boar charges turned aside in a row. The meadow herd has started to watch you warily.",
		steps = {
			{ text = "Hold your ground: parry Wild Boars 15 times in a row (getting hurt resets it)",
				goal = { kind = "Parry", target = "WildBoar", count = 15, resetOn = "Hit" } },
			-- U8 (0.1.156): the herd's leader comes down to the meadow (secret mini boss)
			{ text = "One-Horn, the herd's giant old leader, comes down to the meadow: beat it", goal = { kind = "Kill", target = "WildBoar", secret = "OneHorn" } },
		},
		endings = {
			done = { text = "One-Horn limps back into the tall grass. From now on the herd steps aside when you pass. You've earned its respect.", title = "Boarbreaker", items = { { "BoarTusk", 8 }, { "SteelOre", 3 } }, beli = 2000 },
		},
	},
	RagmawMercy = {
		name = "Ragmaw's Last Stand", island = "Daybreak", tier = 3, icon = "⚔️", at = "Daybreak:BanditHill",
		hints = { "Ragmaw has never lost a fight he could feel. Beat him clean and you might hear him laugh." },
		clues = { "Beat Ragmaw up on Bandit Hill without letting him touch you once. Then he will talk." },
		trigger = { { kind = "Kill", target = "BanditChief", flawless = true } },
		intro = "You beat Bandit Chief Ragmaw without taking a single hit. On his knees, he finally laughs: 'Who ARE you?'",
		steps = {
			{ text = "Ragmaw waits for your verdict.", choice = {
				{ id = "free", label = "Let him leave the island", ending = "free" },
				{ id = "bounty", label = "Turn him in for the bounty", ending = "bounty" },
			} },
		},
		endings = {
			free = { text = "He tips his hat and rows off into the dawn. Somewhere, outlaws tell the story.", title = "MercifulBlade", rep = { Pirate = 8, Town = 4 }, beli = 2000 },
			bounty = { text = "The Marines drag him away. Your name goes up on their board of heroes.", title = "BountyBringer", rep = { Marine = 12 }, beli = 8000 },
		},
	},
	-- catalog #4: stand on all four far corners of Daybreak, tell Rowan, get the compass that points at hidden stories
	-- (Controllers/LegendCompass draws it while you carry RowanCompass; LegendService sends the leads)
	RowanCompass = {
		name = "Rowan's Old Compass", island = "Daybreak", tier = 1, icon = "🧭",
		hints = { "Thirty years on this rock and I still haven't seen every corner of it. Have you?", "The lighthouse keeps one corner. The woods and the fields keep the other three." },
		clues = { "Stand by the lighthouse rock, in the north woods, in the south woods and out in the far fields. Then come tell me." },
		trigger = {
			{ kind = "Arrive", target = "Daybreak:Lighthouse" },
			{ kind = "Arrive", target = "Daybreak:NorthWoods" },
			{ kind = "Arrive", target = "Daybreak:SouthWoods" },
			{ kind = "Arrive", target = "Daybreak:FarFields" },
		},
		intro = "You have stood on all four far corners of Daybreak. Old Rowan will want to hear about this.",
		steps = {
			{ text = "Tell Rowan at the jungle camp what you found", goal = { kind = "Talk", target = "Guide", island = "Daybreak" }, ending = "done" },
		},
		endings = {
			done = { text = "Rowan grins and presses his old brass compass into your hand: 'It never points north. It points at stories.'", title = "Wayfarer", items = { { "RowanCompass", 1 } }, beli = 600 },
		},
	},
	-- catalog #52 (U3): the Red Tide (VeteranService, every ~3 h for 10 min) turns every field monster into a Veteran
	RedTide = {
		name = "Night of the Red Tide", tier = 3, icon = "🌕",
		hints = { "When the moon bleeds, the beasts remember every sailor they ever bit. Some folk go hunting anyway.", "Old timers say the red moon comes back every few hours. Keep your blade sharp for it." },
		trigger = { { kind = "Veteran", tide = true, count = 5 } },
		intro = "Five monsters of the Red Tide fell to your blade. Out at sea, someone is keeping count.",
		steps = {
			{ text = "Hunt 15 more Red Tide Veterans (only while the moon is red)", goal = { kind = "Veteran", tide = true, count = 15 }, ending = "done" },
		},
		endings = {
			done = { text = "Twenty beasts of the red moon. Sailors whisper your name when the sky turns crimson.", title = "TideBreaker", items = { { "TidecoreShard", 3 } }, beli = 6000 },
		},
	},
	-- catalog #53 (U3): a monster that took you down became a Veteran; you came back for it (VeteranService grudges)
	SeaRemembers = {
		name = "The Sea Remembers", tier = 2, icon = "⚓",
		hints = { "A beast that beats a sailor grows bold. Go back for it, and the sea will remember you instead.", "Lost a fight out there? The one who beat you is still waiting. They always are." },
		trigger = { { kind = "Grudge" } },
		intro = "You went back for the monster that took you down, and you won. The sea remembers who doesn't stay down.",
		steps = {
			{ text = "Settle 2 more grudges: take down Veterans that once took you down", goal = { kind = "Grudge", count = 2 } },
			{ text = "Three grudges settled. What do you keep from them?", choice = {
				{ id = "trophy", label = "Keep their trophies", ending = "trophy" },
				{ id = "peace", label = "Let the sea have them", ending = "peace" },
			} },
		},
		endings = {
			trophy = { text = "You string their teeth and tusks on a cord. Monsters seem to hesitate before you now.", title = "GrudgeSettled", items = { { "SteelOre", 6 } }, beli = 3000 },
			peace = { text = "You throw the trophies into the waves. Sailors call that luck, and the townsfolk like you for it.", title = "SeaForgives", rep = { Town = 6 }, beli = 3000 },
		},
	},
	-- catalog #47 (U5): merchants remember who saved them (a convoy at sea, a raided shop, a supply ship at the docks:
	-- SeaEventService / IslandEventService report "Defend"). The reward is the Echo Conch (Services/EchoConchService).
	MerchantSaved = {
		name = "The Merchant You Saved", tier = 2, icon = "🐚",
		hints = { "Merchants never forget who stood between them and a raider. Most pay in coin. One pays in shells.", "A trader I know swears a shell on his shoulder talks to him. Says he'd give one to whoever saves his skin." },
		trigger = { { kind = "Defend", targets = { "Convoy", "ShopRaid", "DockRaid" }, count = 2 } },
		intro = "Two merchants owe you their goods. Word travels on the trade winds: a strange trader wants to meet their savior.",
		steps = {
			{ text = "Save a merchant once more: a convoy at sea, a raided shop or a supply ship at the docks",
				goal = { kind = "Defend", targets = { "Convoy", "ShopRaid", "DockRaid" }, count = 1 }, ending = "done" },
		},
		endings = {
			done = { text = "The trader presses a little horn-shaped shell into your hands. A tiny crab peeks out and waves its claw: \"Talk into it. Someone always answers.\"", title = "MerchantsFriend", items = { { "EchoConch", 1 } }, rep = { Town = 5 }, beli = 2500 },
		},
	},
	-- ===== U8 batch 1 (0.1.140): Conch Bay, Marmalade Town, Honeyslope Village (catalog #6-12, #14-17) =====
	-- catalog #6: bare fists against the rogue riflemen
	RecruitCantShoot = {
		name = "The Recruit Who Can't Shoot", island = "ConchBay", tier = 2, icon = "🎯", at = "ConchBay:TrainingLawn",
		hints = { "A rifle is only scary until someone walks right up to it. Not many try it with empty hands.", "There's a recruit on the training lawn who still can't hit a barrel. He'd learn from anyone brave enough." },
		clues = { "Knock out six of the rogue riflemen with nothing but your fists. The recruit behind the lawn wall will be watching." },
		trigger = { { kind = "Kill", target = "MarineRifleman", count = 6, weapon = "Fists" } },
		intro = "Six riflemen dropped by bare fists. A nervous recruit behind the lawn wall saw every punch.",
		steps = {
			{ text = "Show him how it's done: beat 4 more Rogue Riflemen bare-handed (no weapon equipped)",
				goal = { kind = "Kill", target = "MarineRifleman", count = 4, weapon = "Fists" } },
			{ text = "The recruit wants to be like you. He also knows who armed the rogue squad.", choice = {
				{ id = "teach", label = "Teach him to fight", ending = "teach" },
				{ id = "expose", label = "Report the squad to the Registrar", ending = "expose" },
			} },
		},
		endings = {
			teach = { text = "He trains with you until his knuckles bleed. 'If anyone ever puts a price on your head, I owe you one.'", title = "RecruitMentor", items = { { "MarineBadge", 4 } }, rep = { Town = 6 }, beli = 1500 },
			expose = { text = "The Registrar reads the names twice. The rogue squad's paymaster is in irons by sundown.", title = "Whistleblower", rep = { Marine = 10 }, beli = 3000 },
		},
	},
	-- catalog #7: the guard wolves are starved and chained (beasts never yield, so you feed them instead)
	WolfKennel = {
		name = "Wolf Kennel at Midnight", island = "ConchBay", tier = 1, icon = "🐺", at = "ConchBay:Kennel",
		hints = { "Those garrison wolves howl all night. Nobody asks why. Hungry dogs bite, everyone knows that.", "Walk past the kennel street after dark sometime. Quietly." },
		clues = { "Go to the wolves' street on the second terrace at night. Bring meat, not a blade." },
		trigger = { { kind = "Arrive", target = "ConchBay:Kennel", night = true } },
		intro = "In the dark, the guard wolves are thin as rakes. Their chains are bolted to the wall and nobody has fed them in days.",
		steps = {
			{ text = "Bring 5 Meat on the Bone to the kennel street", goal = { kind = "Deliver", target = "ConchBay:Kennel", items = { { "MeatOnBone", 5 } } } },
			{ text = "The wolves eat from your hand. The chain bolts look rusty.", choice = {
				{ id = "free", label = "Break their chains", ending = "free" },
				{ id = "keep", label = "Leave them fed and chained", ending = "keep" },
			} },
		},
		endings = {
			free = { text = "The pack slips into the cliff woods. One looks back at you before it goes.", title = "PackFriend", items = { { "SteelOre", 2 } }, rep = { Town = 4, Marine = -4 }, beli = 800 },
			keep = { text = "The kennel master finds them fed and quiet, and pays you for the meat with a grumble.", rep = { Marine = 4 }, beli = 1500 },
		},
	},
	-- catalog #8: Velour's ledger of bribes
	EnsignLedger = {
		name = "The Ensign's Ledger", island = "ConchBay", tier = 2, icon = "📒", at = "ConchBay:EnsignPost",
		hints = { "Velour never lets anyone near his coat. Something in that pocket is worth more than his sword.", "A pampered man keeps his secrets where he sleeps. Pity he never sleeps while you're watching." },
		clues = { "Beat Ensign Velour without letting him touch you once. He'll drop more than his pride." },
		trigger = { { kind = "Kill", target = "SpoiledEnsign", flawless = true } },
		intro = "Velour fell without laying a finger on you. A small brass key slipped out of his perfumed coat.",
		steps = {
			{ text = "Come back to Velour's post after dark, when the street is empty, and open his strongbox",
				goal = { kind = "Arrive", target = "ConchBay:EnsignPost", night = true } },
			{ text = "Inside: a ledger of every bribe the garrison took. Who gets it?", choice = {
				{ id = "hq", label = "Hand it to the Marine Registrar", ending = "hq" },
				{ id = "sell", label = "Sell it to the smugglers", ending = "sell" },
			} },
		},
		endings = {
			hq = { text = "Three officers lose their stripes by morning. The honest ones salute you in the street.", title = "HonestLedger", items = { { "PamperedShades", 1 } }, rep = { Marine = 12 }, beli = 2500 },
			sell = { text = "The smugglers pay in gold and laugh all the way to their boat. The garrison will want to know who sold them out.", title = "LedgerBroker", rep = { Pirate = 10, Marine = -8 }, beli = 6000 },
		},
	},
	-- catalog #9: beat the Axe-Arm Captain while weaker and without potions; he wants a rematch
	AxeArmRematch = {
		name = "Axe-Arm's Rival", island = "ConchBay", tier = 3, icon = "🪓", at = "ConchBay:Courtyard",
		hints = { "The Captain respects only one thing: someone smaller who never needed a drink to stay standing.", "They say he still talks about the one fighter who beat him dry. Nobody's done it since." },
		clues = { "Beat the Axe-Arm Captain while he's at least three levels above you, and don't touch a single potion in the fight." },
		trigger = { { kind = "Kill", target = "AxeCaptain", noPotion = true, gap = 3 } },
		intro = "You beat the Axe-Arm Captain without one potion, and you were the smaller fighter. He spat on the stones and swore he'd remember your face.",
		steps = {
			{ text = "He wants a rematch: beat him again inside 3 minutes, still without potions",
				goal = { kind = "Kill", target = "AxeCaptain", noPotion = true, within = 180 } },
		},
		endings = {
			done = { text = "He lowers his axe and laughs like a landslide. 'Rivals, then. Don't you dare lose to anyone else.'", title = "AxeArmRival", items = { { "TidecoreShard", 2 }, { "SteelOre", 5 } }, beli = 5000 },
		},
	},
	-- catalog #10: the old lion in the groves (lions never yield: earn its trust with food)
	LionWontPerform = {
		name = "The Lion Won't Perform", island = "Marmalade", tier = 2, icon = "🦁", at = "Marmalade:LionGroves",
		hints = { "With the tamer around, those lions jump through hoops. Without her... who knows what they'd do.", "Up in the orange groves at night you can hear a chain clinking. Lions don't wear chains in the wild." },
		clues = { "Beat Beast Tamer Bristle, then climb to the orange groves after dark." },
		trigger = { { kind = "Kill", target = "BeastTamer" }, { kind = "Arrive", target = "Marmalade:LionGroves", night = true } },
		intro = "With Bristle beaten, the groves are quiet tonight. One old lion still drags a collar and a broken chain.",
		steps = {
			{ text = "Win the old lion's trust: bring 4 Meat on the Bone to the orange groves", goal = { kind = "Deliver", target = "Marmalade:LionGroves", items = { { "MeatOnBone", 4 } } } },
			{ text = "The lion lets you near the collar. The circus would pay well to have it back.", choice = {
				{ id = "wild", label = "Cut the collar off", ending = "wild" },
				{ id = "sell", label = "Lead it back to the circus", ending = "sell" },
			} },
		},
		endings = {
			wild = { text = "The collar falls in the grass. The lion pads off between the orange trees, free for the first time in years.", title = "Unchainer", items = { { "ClownPaint", 3 } }, rep = { Town = 8 }, beli = 1500 },
			sell = { text = "The ringmaster counts the coins into your palm. The lion doesn't look at you again.", rep = { Pirate = 4, Town = -3 }, beli = 5000, flag = "LionSold" },
		},
	},
	-- catalog #11: a clown with no paint, alone at night
	ClownWithoutPaint = {
		name = "Clown Without Paint", island = "Marmalade", tier = 1, icon = "🤡", at = "Marmalade:ClownCamp",
		hints = { "Not every clown in that crew laughs. One of them only comes out when the lanterns are low.", "Ever seen a clown without his face on? Sad sight. Happens at the crossroads camp, late." },
		clues = { "Thin out the clown camp at the crossroads, then come back after dark. Someone will be sitting alone." },
		trigger = { { kind = "Kill", target = "ClownGrunt", count = 10 }, { kind = "Arrive", target = "Marmalade:ClownCamp", night = true } },
		intro = "At the empty camp a clown sits on a crate, face bare, nose in his hands. 'Lost my paint, my nose and my dinner,' he sighs. 'Some clown.'",
		steps = {
			{ text = "Bring him 3 Clown Paint, 1 Clown Nose and 2 Meat on the Bone at the crossroads camp",
				goal = { kind = "Deliver", target = "Marmalade:ClownCamp", items = { { "ClownPaint", 3 }, { "ClownNose", 1 }, { "MeatOnBone", 2 } } } },
		},
		endings = {
			done = { text = "He paints a smile on, honks the nose and finally grins for real. He presses his old show wig into your hands.", title = "SadClownsFriend", items = { { "ConfettiWig", 1 } }, rep = { Town = 4 }, beli = 1200 },
		},
	},
	-- catalog #12: beat Captain Confetti in under a minute, then the encore
	ConfettiEncore = {
		name = "Confetti's Encore", island = "Marmalade", tier = 3, icon = "🎪", at = "Marmalade:BigTop",
		hints = { "Confetti hates a slow show. Finish him fast and he'll beg for another round.", "A full minute under the Big Top is a long time. The best acts never need it." },
		clues = { "Beat Captain Confetti inside sixty seconds from your first hit. He'll call for an encore." },
		trigger = { { kind = "Kill", target = "CaptainConfetti", within = 60 } },
		intro = "Sixty seconds and Captain Confetti hit the sawdust. He bounces back up, furious and delighted: 'ENCORE! Nobody leaves my show that fast!'",
		steps = {
			{ text = "The encore: beat Captain Confetti again inside 75 seconds, without drinking a potion",
				goal = { kind = "Kill", target = "CaptainConfetti", within = 75, noPotion = true } },
		},
		endings = {
			done = { text = "The crowd that isn't there roars anyway. Confetti bows to you and tosses you his favourite knife.", title = "ShowStopper", items = { { "Blade_JesterKnife", 1 }, { "TidecoreShard", 3 } }, beli = 8000 },
		},
	},
	-- catalog #14: hunt the night cats without ever being caught
	CatNeverSleeps = {
		name = "The Cat That Never Sleeps", island = "Honeyslope", tier = 2, icon = "🐈", at = "Honeyslope:CatAlley",
		hints = { "The Night Cats see everything after dark. Everything except someone who never lets them land a claw.", "Hunt cats at night if you like. Just don't let one scratch you. They talk." },
		clues = { "Take down twelve Night Cat Pirates at night, each one without it ever touching you." },
		trigger = { { kind = "Kill", target = "NightCatPirate", count = 12, night = true, flawless = true } },
		intro = "Twelve Night Cats fell in the dark and not one of them saw you coming. The alley cats have started calling you a ghost.",
		steps = {
			{ text = "Haunt them: 8 Night Cat Pirates at night without being hurt (a scratch resets it)",
				goal = { kind = "Kill", target = "NightCatPirate", count = 8, night = true, flawless = true, resetOn = "Hit" } },
		},
		endings = {
			done = { text = "The Night Cats leave a saucer of milk and a pile of stolen claws outside your door. A truce, cat style.", title = "Nightstalker", items = { { "CatClaw", 10 } }, beli = 3500 },
		},
	},
	-- catalog #15: the thugs are hypnotized villagers; Nanny Clove knows why
	NannyClove = {
		name = "Nanny Clove's Secret", island = "Honeyslope", tier = 2, icon = "🍵", at = "Honeyslope:Village",
		hints = { "Those thugs in the hollow weren't always thugs. Spare one and look into his eyes.", "Old Nanny Clove makes the best broth on the slope. Ask yourself where she learned to cook for a whole crew." },
		clues = { "Spare three of the Hypnotized Thugs when they give up. When they wake, they'll talk about Nanny Clove." },
		trigger = { { kind = "Spare", target = "HypnoThug", count = 3 } },
		intro = "The thugs you spared woke up confused: they're village farmers, hypnotized. One whispers that Nanny Clove knows who did it.",
		steps = {
			{ text = "The farmers are weak from the spell: bring 5 Roast Shanks to the village at the top of the slope",
				goal = { kind = "Deliver", target = "Honeyslope:Village", items = { { "RoastShank", 5 } } } },
			{ text = "Clove watches you feed them, then admits it: she sailed with the cats once, and she knows their captain's tricks.", choice = {
				{ id = "keep", label = "Keep her secret", ending = "keep" },
				{ id = "report", label = "Tell the Marines", ending = "report" },
			} },
		},
		endings = {
			keep = { text = "Clove squeezes your hand. The whole village seems to know you by name the next morning.", title = "SecretKeeper", rep = { Town = 10 }, beli = 2000 },
			report = { text = "The Marines pay for the tip. Clove's cottage is empty by nightfall, the stove still warm.", rep = { Marine = 8, Town = -4 }, beli = 4000, flag = "CloveFled" },
		},
	},
	-- catalog #16: parry the hypnotists' swings until the spell breaks
	HypnoPendulum = {
		name = "The Hypnotist's Pendulum", island = "Honeyslope", tier = 2, icon = "🌀", at = "Honeyslope:ThugHollow",
		hints = { "Look at the swing, not the eyes. Turn the swing aside often enough and the spell starts to wobble.", "Five clean deflections in a row and a hypnotized man blinks. Ten and he remembers his name." },
		clues = { "Parry the Hypnotized Thugs five times in a row without getting hurt." },
		trigger = { { kind = "Parry", target = "HypnoThug", count = 5, resetOn = "Hit" } },
		intro = "Five swings turned aside and the thug froze, blinking. Somewhere a pendulum stopped. The spell has a weak spot.",
		steps = {
			{ text = "Break the spell: parry Hypnotized Thugs 10 times in a row (getting hurt resets it)",
				goal = { kind = "Parry", target = "HypnoThug", count = 10, resetOn = "Hit" } },
		},
		endings = {
			done = { text = "The hollow goes quiet. On the ground lies a cracked brass pendulum, still faintly humming.", title = "SpellBreaker", items = { { "SteelOre", 4 }, { "TidecoreShard", 1 } }, beli = 3000 },
		},
	},
	-- catalog #17: beat Silent Claw with plain hits and parries only
	SilentClawGlove = {
		name = "Silent Claw's Glove", island = "Honeyslope", tier = 3, icon = "🐾", at = "Honeyslope:ClawLair",
		hints = { "Silent Claw reads every trick a fighter has. The only thing he can't read is plain, honest swinging.", "Skills are noise. Beat the Claw quietly and he might respect you." },
		clues = { "Beat Silent Claw without casting a single skill: basic attacks and parries only." },
		trigger = { { kind = "Kill", target = "SilentClaw", noSkill = true } },
		intro = "No skills, no tricks, and Silent Claw went down. He pulls off one clawed glove and studies you: 'Again. Quieter.'",
		steps = {
			{ text = "Quieter: beat Silent Claw again with no skills and no potions",
				goal = { kind = "Kill", target = "SilentClaw", noSkill = true, noPotion = true } },
		},
		endings = {
			done = { text = "He hands you the glove's twin, a blade hidden in it. 'Silence suits you.'", title = "QuietFist", items = { { "Blade_Hushclaw", 1 }, { "TidecoreShard", 3 } }, beli = 10000 },
		},
	},
	-- ===== U8 batch 2 (0.1.146): Barracuda Bistro, Mikan Isles, Epilogue Town (catalog #18-29) =====
	-- catalog #18: feed the starving pirates instead of robbing them
	StarvedLastMeal = {
		name = "Starving Pirate's Last Meal", island = "Barracuda", tier = 2, icon = "🍲", at = "Barracuda:StarvedDeck",
		hints = { "Those starved fellows on the bistro deck would trade their own mothers for a hot meal. Some trade better things.", "Rob a hungry man and you get his knife. Feed him and you get his story." },
		clues = { "Spare three of the Starved Pirates when they give up. Then bring them a real meal on their deck." },
		trigger = { { kind = "Spare", target = "StarvedPirate", count = 3 } },
		intro = "Three starving pirates threw down their knives and you let them live. The oldest one can't stop staring at your food bag.",
		steps = {
			{ text = "Feed them: bring 1 Pirate Feast and 3 Grilled Fish to the starved pirates' deck",
				goal = { kind = "Deliver", target = "Barracuda:StarvedDeck", items = { { "BigFeast", 1 }, { "GrilledFish", 3 } } } },
		},
		endings = {
			done = { text = "Between mouthfuls the old pirate scratches a map on a napkin: the warship that sank under them, and what it carried.", title = "MercyCook", items = { { "TreasureMap", 1 } }, rep = { Town = 6 }, beli = 2000 },
		},
	},
	-- catalog #19: Head Chef Gusto's secret menu, for whoever saved his kitchen
	ChefSecretRecipe = {
		name = "Chef's Secret Recipe", island = "Barracuda", tier = 2, icon = "👨‍🍳",
		hints = { "Gusto has a dish he's never served. Says he'll only cook it for someone who's fought for his kitchen.", "Raiders hit the bistro now and then. Gusto never forgets a face that chased them off." },
		clues = { "Save the Barracuda Bistro from raiders, then ask Gusto about his secret menu." },
		trigger = { { kind = "Defend", targets = { "ShopRaid", "FarmRaid", "DockRaid" }, island = "Barracuda" } },
		intro = "Gusto wipes his hands and lowers his voice: 'You saved my kitchen. Bring me the four flavours of this sea and I'll cook you the dish nobody has tasted.'",
		steps = {
			{ text = "Bring Head Chef Gusto 3 Tangerine Juice, 4 Boar Tusks, 4 Sharkfolk Fins and 5 Grilled Fish",
				goal = { kind = "Deliver", target = "Guide", island = "Barracuda", items = { { "TangerineJuice", 3 }, { "BoarTusk", 4 }, { "SharkfolkFin", 4 }, { "GrilledFish", 5 } } } },
		},
		endings = {
			done = { text = "The kitchen fills with smoke and citrus. Gusto packs you a crate of his best and kisses his fingers: 'Never tell anyone.'", title = "Gourmet", items = { { "PepperSkewer", 10 }, { "LeviathanFeast", 2 } }, rep = { Town = 6 }, beli = 2500 },
		},
	},
	-- catalog #20: rush the gunners before they can fire twice
	GunnerMisfire = {
		name = "Gunner's Misfire", island = "Barracuda", tier = 2, icon = "💥", at = "Barracuda:GunDeck",
		hints = { "An Armored Gunner needs a long breath to reload. Close the gap in that breath and he's just a man in a tin can.", "Fast hands beat slow powder. Ask anyone who's rushed the gun deck." },
		clues = { "Take down five Armored Gunners, each one inside ten seconds of your first hit." },
		trigger = { { kind = "Kill", target = "ArmoredGunner", count = 5, within = 10 } },
		intro = "Five gunners down before they could reload twice. The rest of the gun deck has started aiming at you first.",
		steps = {
			{ text = "Rush them: 6 Armored Gunners in a row, each inside 8 seconds (getting hurt resets it)",
				goal = { kind = "Kill", target = "ArmoredGunner", count = 6, within = 8, resetOn = "Hit" } },
		},
		endings = {
			done = { text = "The last gunner's powder flashes in the pan. Misfire. You keep his whole kit.", title = "Misfire", items = { { "Gunpowder", 10 }, { "IronIngot", 5 } }, beli = 4000 },
		},
	},
	-- catalog #21: the Iron Armada boss's second fleet hunts the convoys (name: Config/BossNames)
	AdmiralSecondFleet = {
		name = BOSS.ArmadaAdmiral.short .. "'s Second Fleet", island = "Barracuda", tier = 3, icon = "⚓",
		hints = { BOSS.ArmadaAdmiral.full .. " boasts he has a second fleet. Beat him clean and you'll find out if he's lying.", "Old " .. BOSS.ArmadaAdmiral.short .. " drinks his courage. So should you? Better not." },
		clues = { "Sink " .. BOSS.ArmadaAdmiral.full .. " without drinking a single potion in the fight. Then watch the merchant lanes." },
		trigger = { { kind = "Kill", target = "ArmadaAdmiral", noPotion = true } },
		intro = BOSS.ArmadaAdmiral.full .. " goes down cursing: 'My second fleet will hunt every merchant on this sea!' He wasn't lying.",
		steps = {
			{ text = BOSS.ArmadaAdmiral.short .. "'s second fleet is hunting the convoys: save 2 merchant convoys at sea",
				goal = { kind = "Defend", target = "Convoy", count = 2 } },
		},
		endings = {
			done = { text = "The second fleet scatters for good. Merchants raise a cup to you in every port.", title = "FleetBreaker", items = { { "AdmiralCrown", 1 }, { "PureTidecore", 1 } }, rep = { Town = 8 }, beli = 9000 },
		},
	},
	-- catalog #22: the grove farmers' tribute
	OrangeGroveDebt = {
		name = "Debt of the Orange Grove", island = "Mikan", tier = 2, icon = "🍊", at = "Mikan:SawCamp",
		hints = { "The Sawfolk come down the hill every week with empty sacks and go back up with full ones. Ask the farmers why.", "Granny Rind knows every coin the groves have ever paid. Ask her where they went." },
		clues = { "Beat a dozen Sawfolk Raiders. The purses they carry belong to the grove farmers." },
		trigger = { { kind = "Kill", target = "SawfolkRaider", count = 12 } },
		intro = "The Sawfolk you beat were carrying fat purses stitched with orange leaves: the grove farmers' tribute.",
		steps = {
			{ text = "Take the purses to Granny Rind", goal = { kind = "Talk", target = "Guide", island = "Mikan" } },
			{ text = "Granny counts the purses with shaking hands. They're yours if you want them.", choice = {
				{ id = "return", label = "Give it all back to the farmers", ending = "giveback" },
				{ id = "keep", label = "Keep the purses", ending = "keep" },
			} },
		},
		endings = {
			giveback = { text = "The farmers press tangerines into your arms until you can't carry more. The groves will remember.", title = "GroveGuardian", items = { { "TangerineJuice", 10 } }, rep = { Town = 12 }, beli = 1500 },
			keep = { text = "Granny says nothing. She doesn't have to. The farmers look away when you pass.", rep = { Pirate = 6, Town = -8 }, beli = 7000, flag = "GroveTithe" },
		},
	},
	-- catalog #23: the map tattooed on Granny Rind's hand
	GrannyRindMap = {
		name = "Granny Rind's Map Tattoo", island = "Mikan", tier = 1, icon = "🗺️", at = "Mikan:OctoReef",
		hints = { "Granny Rind never rolls her sleeves up in daylight. After dark is another story.", "Ever looked at the back of Granny's hand? Neither has anyone else. Visit her late." },
		clues = { "Talk to Granny Rind after dark." },
		trigger = { { kind = "Talk", target = "Guide", island = "Mikan", night = true } },
		intro = "Past midnight Granny Rind rolls up her sleeve. The back of her hand is a faded tattooed map, with an X out on the octofolk reef.",
		steps = {
			{ text = "Follow the tattoo: reach the octofolk reef while it is still dark", goal = { kind = "Arrive", target = "Mikan:OctoReef", night = true } },
		},
		endings = {
			done = { text = "Wedged between the reef rocks: a sealed tin with a waxed map inside, and a note in Granny's hand: 'Took you long enough.'", title = "TattooReader", items = { { "TreasureMap", 1 }, { "TidecoreShard", 2 } }, beli = 1500 },
		},
	},
	-- catalog #24: fists against the fishmen (underwater fights are not tracked: bare-handed instead)
	BrawlerOfTheDeep = {
		name = "Brawler of the Deep", island = "Mikan", tier = 2, icon = "🦈", at = "Mikan:SharkGrounds",
		hints = { "The Sharkfolk only respect one kind of fight: fin against fist. Bring a blade and they laugh at you.", "Punch a shark on the nose, they say. Nobody says how many times." },
		clues = { "Beat ten Sharkfolk Brawlers with your fists or your feet, no blade, no gun." },
		trigger = { { kind = "Kill", target = "SharkfolkBrawler", count = 10, weapon = { "Fists", "Knuckles", "Shoes" } } },
		intro = "Ten Sharkfolk knocked out by bare hands and feet. Their champion swims up to the shallows, grinning with every tooth.",
		steps = {
			{ text = "Fin against fist: 5 Sharkfolk Brawlers in a row, fists or feet only, without being hurt (a hit resets it)",
				goal = { kind = "Kill", target = "SharkfolkBrawler", count = 5, weapon = { "Fists", "Knuckles", "Shoes" }, flawless = true, resetOn = "Hit" } },
		},
		endings = {
			done = { text = "The champion bumps your fist with his fin and hangs a tooth on a cord around your neck.", title = "Reefbrawler", items = { { "SharkToothNecklace", 1 }, { "SharkfolkFin", 10 } }, beli = 4000 },
		},
	},
	-- catalog #25: parry Sawtooth's saw until it breaks
	OverlordSaw = {
		name = "Overlord's Saw", island = "Mikan", tier = 3, icon = "🪚", at = "Mikan:Palace",
		hints = { "Sawtooth's blade has turned aside a hundred swords. Turn it aside often enough and it might be the saw that breaks.", "Steel tires too. Ask a blacksmith." },
		clues = { "Parry Sawtooth's swings six times in a row without getting hurt." },
		trigger = { { kind = "Parry", target = "SawtoothOverlord", count = 6, resetOn = "Hit" } },
		intro = "Six of Sawtooth's swings turned aside, and there's a hairline crack in his great saw now. He saw it too.",
		steps = {
			{ text = "Break it: defeat Sawtooth without drinking a single potion", goal = { kind = "Kill", target = "SawtoothOverlord", noPotion = true } },
		},
		endings = {
			done = { text = "The saw snaps in two with a sound like a ship's keel splitting. You keep the toothed half.", title = "Sawbreaker", items = { { "Blade_Reefgnasher", 1 }, { "PureTidecore", 2 } }, beli = 12000 },
		},
	},
	-- catalog #26: through the fog to the bell tower
	MistWalker = {
		name = "Mist Walker", island = "Epilogue", tier = 2, icon = "🌫️", at = "Epilogue:MistGround",
		hints = { "The Mist Squad sees everything in their fog. Everything that lets them land a blow.", "The old bell tower's been locked for years. Some say it opens for whoever walks out of the mist untouched." },
		clues = { "Beat eight Mist Squad Soldiers at night, each one without it ever hurting you. Then go to the bell tower." },
		trigger = { { kind = "Kill", target = "MistSoldier", count = 8, night = true, flawless = true } },
		intro = "Eight soldiers of the mist fell without touching you. Somewhere in the fog, a lock clicks open.",
		steps = {
			{ text = "Walk out of the mist to the bell tower in the town square, still at night",
				goal = { kind = "Arrive", target = "Epilogue:BellTower", night = true } },
		},
		endings = {
			done = { text = "The bell tower door hangs open. Inside, dusty crates of the old garrison's pay, and the bell rings once by itself.", title = "MistWalker", items = { { "TreasureWood", 2 }, { "PureTidecore", 1 } }, beli = 5000 },
		},
	},
	-- catalog #27: spare the bounty hunters, or turn them in
	BountyHunterCode = {
		name = "Bounty Hunter's Code", island = "Epilogue", tier = 2, icon = "📜", at = "Epilogue:HunterRow",
		hints = { "Bounty hunters live by a code: a life spared is a debt. Most people never find out what they pay with.", "Beat a hunter and let him walk. Do it three times and the whole guild hears about it." },
		clues = { "Spare three Bounty Hunters when they give up." },
		trigger = { { kind = "Spare", target = "BountyHunter", count = 3 } },
		intro = "Three hunters owe you their lives. Their guild master wants a word: 'By the Code, we settle debts. How do you want paid?'",
		steps = {
			{ text = "The guild master offers you the Code's payment.", choice = {
				{ id = "code", label = "Take the Code: they stop hunting you", ending = "code" },
				{ id = "turn", label = "Sell their guild out to the Marines", ending = "turn" },
			} },
		},
		endings = {
			code = { text = "Your poster comes down from their board. They slip you the names of the hunters who won't honour it.", title = "HuntersCode", items = { { "WantedPoster", 5 } }, rep = { Pirate = 6, Town = 4 }, beli = 3000 },
			turn = { text = "The Marines raid the guild hall at dawn. The reward is fat. The hunters who got away will remember.", rep = { Marine = 10, Pirate = -6 }, beli = 9000, flag = "HuntersBetrayed" },
		},
	},
	-- catalog #28: beat the Mist Commodore as a fruit user (his seastone keeps cutting your power)
	CommodoreSeastone = {
		name = "Commodore's Seastone", island = "Epilogue", tier = 4, icon = "⛓️", at = "Epilogue:Scaffold",
		hints = { "The Commodore carries seastone. A fruit user who beats him anyway... I'd buy that one a drink.", "Power that keeps slipping away from you is still power, if you're stubborn enough." },
		clues = { "Beat the Mist Commodore while you've eaten a Cursed Fruit." },
		trigger = { { kind = "Kill", target = "MistCommodore", fruit = true } },
		intro = "You beat the Mist Commodore with a Cursed Fruit in your belly and his seastone at your throat. He wants to see it again.",
		steps = {
			{ text = "Again, fruit and all, and this time without a single potion", goal = { kind = "Kill", target = "MistCommodore", fruit = true, noPotion = true } },
		},
		endings = {
			done = { text = "The Commodore unclasps his seastone cuff and drops it at your feet. 'Keep it. It never stopped you anyway.'", title = "Unbound", items = { { "PureTidecore", 3 } }, beli = 20000 },
		},
	},
	-- catalog #29: Harbor Master Vane's ledger (the private dock is not built: a title + coin instead)
	HarborMasterLedger = {
		name = "Harbor Master's Ledger", island = "Epilogue", tier = 2, icon = "🚢",
		hints = { "Vane writes down every ship that comes in safe. He writes down who kept them safe, too.", "Raiders hit Epilogue's docks and shops sometimes. Vane's ledger has a column for heroes." },
		clues = { "Save Epilogue Town from raiders twice, then go see Harbor Master Vane." },
		trigger = { { kind = "Defend", targets = { "DockRaid", "ShopRaid", "FarmRaid" }, island = "Epilogue", count = 2 } },
		intro = "Twice you've driven raiders out of Epilogue. Harbor Master Vane has been writing your name in his ledger.",
		steps = {
			{ text = "Visit Harbor Master Vane", goal = { kind = "Talk", target = "Guide", island = "Epilogue" } },
		},
		endings = {
			done = { text = "Vane turns his ledger around: your name, in red ink, at the top of a page headed 'Keepers of the Harbor'.", title = "HarborWarden", items = { { "TreasureWood", 1 } }, rep = { Town = 8 }, beli = 6000 },
		},
	},
	-- ===== U8 batch 3 (0.1.151): the Origin islands + Whetstone Isle (catalog #30-44) =====
	-- catalog #30: Instructor Halyard's final drill (Halyard does not fight: a speed drill on the gull thieves instead)
	InstructorDrill = {
		name = "Instructor's Final Drill", island = "BastionRock", tier = 1, icon = "🎖️", at = "BastionRock:SupplySheds",
		hints = { "Halyard only says 'well done' to a cadet who beats the gull boss without one peck.", "The instructor keeps a stopwatch in his pocket. He times everything. Especially thieves." },
		clues = { "Beat the gull boss at the supply sheds without getting hurt once. Halyard will have a drill for you." },
		trigger = { { kind = "Kill", target = "GullBoss", flawless = true } },
		intro = "The gull boss went down without one peck on you. Instructor Halyard clicks his stopwatch: 'Not bad, cadet. Now the real drill.'",
		steps = {
			{ text = "The drill: beat 10 Gull Thieves, each inside 6 seconds of your first hit", goal = { kind = "Kill", target = "GullThief", count = 10, within = 6 } },
			{ text = "Report to Instructor Halyard", goal = { kind = "Talk", target = "Guide", island = "BastionRock" } },
		},
		endings = {
			done = { text = "Halyard pins a feather to your collar: 'Top of the class. Don't let it go to your head.'", title = "TopCadet", items = { { "GullFeatherCap", 1 } }, rep = { Marine = 4 }, beli = 600 },
		},
	},
	-- catalog #31: where the gulls take what they steal
	GullThiefRing = {
		name = "Gull Thief Ring", island = "BastionRock", tier = 1, icon = "🪶", at = "BastionRock:CliffPines",
		hints = { "Ever wonder where the gulls take everything they steal? They roost somewhere up in the pines.", "Beat the big gull and the rest fly home in a panic. Follow them after dark." },
		clues = { "Beat the gull boss, then go up to the cliff pines at night." },
		trigger = { { kind = "Kill", target = "GullBoss" }, { kind = "Arrive", target = "BastionRock:CliffPines", night = true } },
		intro = "Up in the dark pines the gulls are squabbling over a huge nest. It glitters: buttons, coins, a whole bandana.",
		steps = {
			{ text = "Distract them: bring 3 Raw Meat to the cliff pines", goal = { kind = "Deliver", target = "BastionRock:CliffPines", items = { { "RawMeat", 3 } } } },
		},
		endings = {
			done = { text = "While the gulls fight over the meat you empty the nest: half the academy's missing stores.", title = "GullWhisperer", items = { { "Bandana", 1 }, { "MeatOnBone", 5 }, { "GullFeather", 10 } }, beli = 800 },
		},
	},
	-- catalog #32: a letter in a bottle at the academy gate
	DesertersLetter = {
		name = "Deserter's Letter", island = "BastionRock", tier = 1, icon = "✉️", at = "BastionRock:AcademyGate",
		hints = { "Bottles wash up below the academy steps at night. Most are empty. Not all.", "Somebody in the academy wants out. They're too scared to say it aloud." },
		clues = { "Walk down to the academy gate after dark and look at what the tide brought in." },
		trigger = { { kind = "Arrive", target = "BastionRock:AcademyGate", night = true } },
		intro = "A bottle rolls against your boot at the academy gate. The letter inside is signed by a cadet: 'I can't stay. Help me get off this rock.'",
		steps = {
			{ text = "The cadet is hiding by the sheds, waiting for your answer.", choice = {
				{ id = "help", label = "Help them slip away on a boat", ending = "help" },
				{ id = "report", label = "Hand the letter to Halyard", ending = "report" },
			} },
		},
		endings = {
			help = { text = "A small boat rows out before dawn. You never learn their name, but someone out there owes you one.", title = "RunawaysFriend", rep = { Pirate = 5, Marine = -3 }, beli = 400 },
			report = { text = "Halyard reads the letter twice and sighs. 'Better here than lost at sea.' He shakes your hand.", rep = { Marine = 8 }, beli = 1000 },
		},
	},
	-- catalog #33: you robbed the Wharf King, he comes back with friends
	WharfKingDebt = {
		name = "Wharf King's Debt", island = "SmugglersHollow", tier = 2, icon = "👑", at = "SmugglersHollow:BackWharf",
		hints = { "Rob the Wharf King and you'll get his purse. You'll also get his whole crew, later.", "That tin crown never forgets who took it off his head." },
		clues = { "Beat the Wharf King and ROB him when he yields. Then watch your back on the wharf." },
		trigger = { { kind = "Rob", target = "WharfKing" } },
		intro = "You robbed the Wharf King blind. By sundown his rats are whispering on every pier: he wants it all back, with interest.",
		steps = {
			{ text = "The ambush: beat 8 Dock Rats without going down", goal = { kind = "Kill", target = "DockRat", count = 8, resetOn = "Die" } },
			{ text = "The Wharf King's crew is scattered. He offers terms.", choice = {
				{ id = "take", label = "Take over his wharf", ending = "take" },
				{ id = "square", label = "Call it square and shake on it", ending = "square" },
			} },
		},
		endings = {
			take = { text = "You put his tin crown on your own head. The dock rats bow, mostly sarcastically.", title = "WharfBoss", items = { { "TinCrown", 1 } }, rep = { Pirate = 6 }, beli = 1200 },
			square = { text = "He spits in his palm and shakes. 'You're all right. For a thief.' His rats leave you alone after that.", items = { { "CutPurse", 5 } }, rep = { Pirate = 3, Town = 4 }, beli = 800 },
		},
	},
	-- catalog #34: follow a spared dock rat into the tunnels
	RatTunnels = {
		name = "Rat Tunnels", island = "SmugglersHollow", tier = 1, icon = "🐀", at = "SmugglersHollow:BackWharf",
		hints = { "Dock rats always run the same way when they give up. Down, under the planks.", "There's a tunnel under the wharf. Only the rats know where it comes out." },
		clues = { "Spare three Dock Rats, then look for where they come out: the scrub, after dark." },
		trigger = { { kind = "Spare", target = "DockRat", count = 3 } },
		intro = "The rats you spared scurried under the wharf planks. You hear them scrabbling away, inland.",
		steps = {
			{ text = "Find where the tunnel comes out: the scrub, at night", goal = { kind = "Arrive", target = "SmugglersHollow:Scrub", night = true } },
		},
		endings = {
			done = { text = "A hatch in the scrub, and under it a smuggler's larder nobody's touched in years.", title = "TunnelRat", items = { { "Spice", 3 }, { "FreshFish", 5 } }, beli = 600 },
		},
	},
	-- catalog #35: Old Gaff's ship in a bottle
	OldGaffBottle = {
		name = "Old Gaff's Ship in a Bottle", island = "SmugglersHollow", tier = 2, icon = "🍾",
		hints = { "Old Gaff's been building one ship in a bottle for forty years. He's missing four pieces, one from each big island.", "Gaff only tells his bottle story to someone who's knocked the Wharf King down." },
		clues = { "Beat the Wharf King, then talk to Old Gaff." },
		trigger = { { kind = "Kill", target = "WharfKing" }, { kind = "Talk", target = "Guide", island = "SmugglersHollow" } },
		intro = "Old Gaff shows you a bottle with a half-built ship inside. 'Four pieces left. A badge, a dab of paint, a claw and a fin. One from each island down the route.'",
		steps = {
			{ text = "Bring Old Gaff 2 Marine Badges, 2 Clown Paint, 2 Cat Claws and 2 Sharkfolk Fins",
				goal = { kind = "Deliver", target = "Guide", island = "SmugglersHollow", items = { { "MarineBadge", 2 }, { "ClownPaint", 2 }, { "CatClaw", 2 }, { "SharkfolkFin", 2 } } } },
		},
		endings = {
			done = { text = "Gaff slides the last piece in with tweezers and laughs until he coughs. He gives you the plans for the real thing.", title = "BottleWright", items = { { "TreasureWood", 2 } }, rep = { Town = 6 }, beli = 5000 },
		},
	},
	-- catalog #36: break the prisoners out of the hulk
	Jailbreak = {
		name = "Jailbreak", island = "ShackleReef", tier = 2, icon = "🔓", at = "ShackleReef:Wreck",
		hints = { "The hulk's jailers sleep light, but they do sleep. Night is when the cells get quiet.", "Some of the prisoners in that wreck never did anything. Ask Rattle Jack." },
		clues = { "Beat ten Hulk Jailers at night. Then the warden's keys are all that stands between you and the cells." },
		trigger = { { kind = "Kill", target = "HulkJailer", count = 10, night = true } },
		intro = "Ten jailers down in the dark. From inside the wreck, hands reach through the bars: 'The warden has the keys!'",
		steps = {
			{ text = "Take the keys: beat the Hulk Warden at night", goal = { kind = "Kill", target = "HulkWarden", night = true } },
			{ text = "The keys turn. Whose cells do you open?", choice = {
				{ id = "all", label = "Open every cell", ending = "all" },
				{ id = "framed", label = "Free only the ones who were framed", ending = "framed" },
			} },
		},
		endings = {
			all = { text = "Prisoners pour out onto the sand, whooping. Every pirate on the sea will hear about this by morning.", title = "Jailbreaker", rep = { Pirate = 10, Marine = -10 }, beli = 1000 },
			framed = { text = "You read the files by lantern light and open three cells. The three walk out quietly and thank you by name.", title = "FairJudge", rep = { Town = 8 }, beli = 1000 },
		},
	},
	-- catalog #37: the warden's chains never touched you
	WardensKeys = {
		name = "Warden's Keys", island = "ShackleReef", tier = 2, icon = "🗝️", at = "ShackleReef:Wreck",
		hints = { "The warden swings his chains like a sail in a gale. Touch nothing and he'll start to respect you.", "Nobody's ever beaten the warden without a single chain-bruise. That's the whole story." },
		clues = { "Beat the Hulk Warden without letting him hurt you once." },
		trigger = { { kind = "Kill", target = "HulkWarden", flawless = true } },
		intro = "Not one chain touched you. The warden sits up in the sand, rattling with laughter: 'Again! Do that again and the keys are yours.'",
		steps = {
			{ text = "Again: beat the Hulk Warden without being hurt and without a potion", goal = { kind = "Kill", target = "HulkWarden", flawless = true, noPotion = true } },
		},
		endings = {
			done = { text = "He tosses you his great ring of keys. 'Never seen chains miss that much. They're yours.'", title = "Keybreaker", items = { { "WardenKeyRing", 1 }, { "RustyShackle", 5 } }, beli = 1200 },
		},
	},
	-- catalog #38: an old prisoner's riddle in three pieces, one on each Origin island
	PrisonerKnows = {
		name = "The Prisoner Who Knows", island = "ShackleReef", tier = 2, icon = "🧩",
		hints = { "There's an old prisoner on the hulk who talks in riddles. He only trusts people who show his jailers mercy.", "Three pieces of one secret, scattered over three little islands. That's what the old man mutters." },
		clues = { "Spare three Hulk Jailers. The old prisoner will hear of it." },
		trigger = { { kind = "Spare", target = "HulkJailer", count = 3 } },
		intro = "An old prisoner presses a scrap into your hand: 'The ruins of ink, the rats' back wharf, the gulls' sheds. Stand in all three, then come tell Rattle Jack.'",
		steps = {
			{ text = "First piece: the old ruins of Inkwell Isle", goal = { kind = "Arrive", target = "InkwellIsle:OldRuins" } },
			{ text = "Second piece: the back wharf of Smuggler's Hollow", goal = { kind = "Arrive", target = "SmugglersHollow:BackWharf" } },
			{ text = "Third piece: the supply sheds of Bastion Rock", goal = { kind = "Arrive", target = "BastionRock:SupplySheds" } },
			{ text = "Tell Rattle Jack on Shackle Reef what the three pieces say", goal = { kind = "Talk", target = "Guide", island = "ShackleReef" } },
		},
		endings = {
			done = { text = "Rattle Jack puts the three pieces together and goes pale: two treasure marks, and the old man's real name.", title = "RiddleSolver", items = { { "TreasureMap", 2 } }, beli = 2000 },
		},
	},
	-- catalog #39: torchlight in the ink tomb
	InkKingTomb = {
		name = "Tomb of the Ink King", island = "InkwellIsle", tier = 1, icon = "🕯️", at = "InkwellIsle:OldRuins",
		hints = { "The ruins' walls are covered in pictures you can only see at night, when the robbers light their torches.", "The old Ink King left a map on his tomb walls. It glows when the robbers aren't around to see it." },
		clues = { "Clear five Tomb Robbers out of the old ruins at night. The walls will show you the way." },
		trigger = { { kind = "Kill", target = "TombRobber", count = 5, night = true }, { kind = "Arrive", target = "InkwellIsle:OldRuins", night = true } },
		intro = "With the robbers gone, the ruin walls glow faintly in the dark: a painted map, pointing into the Ink Woods.",
		steps = {
			{ text = "Follow the glowing map into the Ink Woods, before dawn", goal = { kind = "Arrive", target = "InkwellIsle:InkWoods", night = true } },
		},
		endings = {
			done = { text = "Under a twisted ink tree: the Ink King's sealed coffer. Inside, relics and an old charm that hums toward secrets.", title = "InkReader", items = { { "RelicShard", 6 }, { "CompassCharm", 1 } }, beli = 800 },
		},
	},
	-- catalog #40: a robber who wants to put it back
	GraveRobberRegret = {
		name = "Grave Robber's Regret", island = "InkwellIsle", tier = 1, icon = "⚱️",
		hints = { "Not every tomb robber sleeps well. Spare a few and one of them will want to talk.", "There's a robber in the ruins who's been trying to give something back for weeks." },
		clues = { "Spare three Tomb Robbers when they yield." },
		trigger = { { kind = "Spare", target = "TombRobber", count = 3 } },
		intro = "The last robber you spared won't leave. He holds out a bundle: 'I took it from the old king's grave. It's been whispering at me every night since.'",
		steps = {
			{ text = "What do you do with the bundle?", choice = {
				{ id = "return", label = "Put it back in the grave", ending = "giveback" },
				{ id = "keep", label = "Keep it", ending = "keep" },
			} },
		},
		endings = {
			giveback = { text = "The whispering stops the moment it touches the grave. Professor Quill hears about it and beams.", title = "GraveKeeper", items = { { "DustGoggles", 1 } }, rep = { Town = 8 }, beli = 500 },
			keep = { text = "It's worth a fortune. It still whispers, though. Sometimes you think it says your name.", beli = 3000, flag = "GraveCursed" },
		},
	},
	-- catalog #41: beat the digger fast, down in his own pit
	DiggerDeepestHole = {
		name = "Digger's Deepest Hole", island = "InkwellIsle", tier = 2, icon = "⛏️", at = "InkwellIsle:OldRuins",
		hints = { "The Tomb Digger fights best in a long brawl. Finish him fast and clean and he'll show you how deep he's dug.", "Forty-five seconds. That's how long the digger says anyone's lasted in his pit." },
		clues = { "Beat the Tomb Digger inside 45 seconds without getting hurt." },
		trigger = { { kind = "Kill", target = "TombDigger", flawless = true, within = 45 } },
		intro = "Down in forty-five seconds, not a scratch on you. The digger wipes his goggles: 'Do it in thirty and I'll show you the bottom.'",
		steps = {
			{ text = "Thirty seconds: beat the Tomb Digger inside 30 seconds without getting hurt", goal = { kind = "Kill", target = "TombDigger", flawless = true, within = 30 } },
		},
		endings = {
			done = { text = "He leads you down a ladder that goes on forever. At the bottom: a chamber of relics, and his spare goggles.", title = "PitFighter", items = { { "DustGoggles", 1 }, { "RelicShard", 8 } }, beli = 1500 },
		},
	},
	-- catalog #42: a hundred duels, none of them touched you
	RoninHundredDuels = {
		name = "Ronin's Hundred Duels", island = "Whetstone", tier = 3, icon = "⚔️", at = "Whetstone:Glade",
		hints = { "The duelists in the glade keep score. A hundred wins where nobody touched you, that's the old record.", "Master Ironreed says a true duelist is never touched. Nobody believes him. Prove him right." },
		clues = { "Win twenty-five duels in the glade, each one without the Ronin Duelist ever hurting you." },
		trigger = { { kind = "Kill", target = "RoninDuelist", count = 25, flawless = true } },
		intro = "Twenty-five duels and not a single cut. The duelists have started carving tally marks for you on the glade's old post.",
		steps = {
			{ text = "Finish the hundred: 75 more Ronin Duelists, each without being hurt", goal = { kind = "Kill", target = "RoninDuelist", count = 75, flawless = true } },
		},
		endings = {
			done = { text = "One hundred marks on the post. Master Ironreed comes down to the glade himself and hands you a blade from his own rack.", title = "HundredDuels", items = { { "Sword_Master", 1 }, { "TideRune", 3 } }, beli = 8000 },
		},
	},
	-- catalog #43: the sword in the stone only answers a master of the parry
	BladeChoseYou = {
		name = "The Blade That Chose You", island = "Whetstone", tier = 3, icon = "🗡️", at = "Whetstone:Glade",
		hints = { "There's a blade stuck in a rock in the glade. Strong arms can't pull it. Patient ones can.", "Five hundred. That's how many blows you'll have turned aside before the stone lets go." },
		clues = { "Parry five hundred blows in your life as a fighter, anywhere, against anything. Then visit the stone in the glade." },
		trigger = { { kind = "Parry", count = 500 } },
		intro = "Five hundred blows turned aside. Far away on Whetstone Isle, the blade in the glade's stone hums for the first time in a century.",
		steps = {
			{ text = "Go to the stone in the Duelists' Glade on Whetstone Isle", goal = { kind = "Arrive", target = "Whetstone:Glade" } },
		},
		endings = {
			done = { text = "You close your hand on the hilt and it slides out like it was waiting for you.", title = "ChosenBlade", items = { { "Sword_Grand", 1 } }, beli = 6000 },
		},
	},
	-- catalog #44: a stranger challenges Ironreed (storms are not tracked: at night)
	IronreedRival = {
		name = "Ironreed's Rival", island = "Whetstone", tier = 2, icon = "🌩️",
		hints = { "A stranger has been asking for Master Ironreed. Only ever after dark.", "Ironreed won't talk about his old rival. Ask him at night, when he can't sleep." },
		clues = { "Win ten duels in the glade, then visit Master Ironreed at night." },
		trigger = { { kind = "Kill", target = "RoninDuelist", count = 10 }, { kind = "Talk", target = "SwordMaster", island = "Whetstone", night = true } },
		intro = "Ironreed is pacing in the dark. 'He's back. My old rival, the one who left the dojo. He wants a duel at dawn, and I'm not the man I was.'",
		steps = {
			{ text = "Prepare for dawn: beat 10 Ronin Duelists to sharpen up", goal = { kind = "Kill", target = "RoninDuelist", count = 10 } },
			{ text = "Dawn. Both swordsmen look at you. Whose side are you on?", choice = {
				{ id = "master", label = "Stand with Master Ironreed", ending = "master" },
				{ id = "stranger", label = "Stand with the stranger", ending = "stranger" },
			} },
		},
		endings = {
			master = { text = "The stranger bows out. Ironreed shows you a cut he hasn't taught anyone in twenty years.", title = "IronreedsSecond", items = { { "TideRune", 2 } }, beli = 3000 },
			stranger = { text = "Ironreed loses and laughs about it. The stranger tosses you his blade and walks off the island.", title = "StrangersBlade", items = { { "Sword_Keen", 1 } }, beli = 3000 },
		},
	},
	-- ===== U8 batch 4 (0.1.155): the whole sea (catalog #45, #46, #48-51, #54, #55) =====
	-- catalog #45: a shaken crew in the Doldrums sees a ship that is really there
	GhostShipDoldrums = {
		name = "Ghost Ship of the Doldrums", tier = 2, icon = "👻",
		hints = { "When a crew loses heart in the dead calm, they see ships in the fog. Most of them aren't there.", "An old sailor swears one of the Doldrums phantoms waved back at him. At night, with his crew half mad." },
		trigger = { { kind = "Sail", zone = "CalmBelt", morale = 30, night = true } },
		intro = "Your crew is shaken and the fog is thick. Then the lookout goes silent: a ship with green lanterns is sailing beside you. Nobody is at its wheel.",
		steps = {
			{ text = "Follow the phantom ship: keep sailing the Doldrums at night with your crew still shaken (about 40 s)",
				goal = { kind = "Sail", zone = "CalmBelt", morale = 30, night = true, count = 20 } },
			{ text = "Its lanterns point to land: set foot on any island before dawn", goal = { kind = "Island", night = true } },
		},
		endings = {
			done = { text = "The phantom fades on the beach as the sky turns gray. In the sand where its bow touched: an old sea chest with your ship's name already carved on it.", title = "GhostSighted", items = { { "TreasureMap", 1 }, { "CompassCharm", 1 } }, beli = 4000 },
		},
	},
	-- catalog #46: beat the Bay Serpent with your hull still sound
	SerpentEgg = {
		name = "Bay Serpent's Egg", tier = 2, icon = "🥚",
		hints = { "The Bay Serpent guards something under the waves. It only gives it up to a captain who isn't sinking.", "Serpent hunters come home with half a ship. The good ones come home with an egg." },
		trigger = { { kind = "Kill", target = "BaySerpent" } },
		intro = "As the Bay Serpent sinks, something round and golden bobs up in its wake, then is pulled back under. It will come up again for a captain who fights it clean.",
		steps = {
			{ text = "Beat the Bay Serpent again while standing on your own ship, its hull still above 70%",
				goal = { kind = "Kill", target = "BaySerpent", shipHp = 0.7 } },
		},
		endings = {
			done = { text = "This time the golden egg floats right up to your hull. It is warm, and something inside it knocks twice.", title = "SerpentSitter", items = { { "GoldenEgg", 1 } }, beli = 3000 },
		},
	},
	-- catalog #48: friends with the Marines AND the pirates = a two-faced spy
	Turncoat = {
		name = "Turncoat", tier = 3, icon = "🎭",
		hints = { "The Marines and the pirates both trust you? Then one of them is about to ask you for a favour.", "The Marine Registrar on Bastion Rock is looking for someone the pirates would drink with." },
		trigger = { { kind = "Talk", target = "Marine", island = "BastionRock", rep = { Marine = 1, Pirate = 1 } } },
		intro = "The Marine Registrar closes the door. 'The pirates of Rumhold trust you. So do we. We need eyes in that tavern.' A sealed letter slides across the desk.",
		steps = {
			{ text = "Meet the pirates' contact: talk to the barkeep of the Drowned Lantern on Shackle Reef at night",
				goal = { kind = "Talk", target = "Tavern", island = "ShackleReef", night = true } },
			{ text = "The barkeep has a message for 'his' Marine friend. Make the drop on Smuggler's Hollow's back wharf at night",
				goal = { kind = "Arrive", target = "SmugglersHollow:BackWharf", night = true } },
			{ text = "Report to the Marine Registrar on Bastion Rock", goal = { kind = "Talk", target = "Marine", island = "BastionRock" } },
			{ text = "Both sides think you work for them. Who really gets the truth?", choice = {
				{ id = "marine", label = "The Marines: hand over the pirates' plans", ending = "marine" },
				{ id = "pirate", label = "The pirates: feed the Marines false orders", ending = "pirate" },
			} },
		},
		endings = {
			marine = { text = "The raid on Rumhold's warehouse goes perfectly. Nobody there ever finds out who talked.", title = "TrueBlue", rep = { Marine = 15, Pirate = -15 }, beli = 6000 },
			pirate = { text = "The Marine patrol sails to an empty cove while the pirates' cargo slips past. The Drowned Lantern pours you a drink on the house, forever.", title = "Turncoat", rep = { Pirate = 15, Marine = -15 }, beli = 6000 },
		},
	},
	-- catalog #49: beat every captain of the first sea without going down
	CaptainsMap = {
		name = "Three Captains' Map", tier = 3, icon = "🗺️",
		hints = { "Each island captain carries a scrap of the same old chart. Nobody has ever held all of them at once.", "Three captains down and still standing? Then the chart starts to make sense." },
		trigger = { { kind = "Kill", targets = { "AxeCaptain", "CaptainConfetti", "SilentClaw", "ArmadaAdmiral", "SawtoothOverlord", "MistCommodore" },
			count = 3, distinct = true, resetOn = "Die" } },
		intro = "Three different captains, three scraps of the same chart, and you never went down once. Pieced together they show half a route out of this sea.",
		steps = {
			{ text = "Collect every scrap: beat all six island captains without being knocked out once",
				goal = { kind = "Kill", targets = { "AxeCaptain", "CaptainConfetti", "SilentClaw", "ArmadaAdmiral", "SawtoothOverlord", "MistCommodore" },
					count = 6, distinct = true, resetOn = "Die" } },
		},
		endings = {
			done = { text = "Six scraps, one chart: a shortcut past the Red Line that no sea map shows. You'll need a better ship to use it, one day.", title = "CaptainBreaker", items = { { "TreasureMap", 3 } }, beli = 20000, flag = "SecondSeaChart" },
		},
	},
	-- catalog #50: a big bounty, and you never cut down anyone who gave up
	GentlemanOutlaw = {
		name = "A Name Worth a Bounty", tier = 2, icon = "🎩",
		hints = { "A wanted poster says a lot. What it leaves out says more: did they ever cut down someone who gave up?", "The Drowned Lantern on Shackle Reef keeps a wall for the outlaws it respects. There's room on it." },
		trigger = { { kind = "Kill", bounty = 20000, merciful = true } },
		intro = "Your bounty is high enough to be WANTED, and yet every monster that ever begged you for mercy got it. People are starting to tell stories about you.",
		steps = {
			{ text = "Live up to the stories: spare 5 more fighters who give up", goal = { kind = "Spare", count = 5, merciful = true } },
			{ text = "Go see the barkeep of the Drowned Lantern on Shackle Reef", goal = { kind = "Talk", target = "Tavern", island = "ShackleReef", merciful = true } },
		},
		endings = {
			done = { text = "The barkeep pins your poster on the wall of honour, between two legends. Under it he writes: 'Never struck one who yielded.'", title = "GentlemanOutlaw", items = { { "CaptainCoat", 1 } }, beli = 5000, rep = { Pirate = 6, Town = 6 } },
		},
	},
	-- catalog #51: a ship with a bit of everything
	ShipwrightMasterpiece = {
		name = "Shipwright's Masterpiece", tier = 2, icon = "⛵",
		hints = { "Shipwrights talk about one kind of captain with real respect: the one who builds with every kind of part.", "Twenty different parts on one hull, a bit of every kind. Any shipwright would want to see that." },
		trigger = { { kind = "Launch", parts = 20 } },
		intro = "You launch a ship with twenty different kinds of parts, from keel to lantern. Down at the docks the shipwrights stop working to stare.",
		steps = {
			{ text = "Show it to the Shipwright on Daybreak Island", goal = { kind = "Talk", target = "Shipwright", island = "Daybreak" } },
		},
		endings = {
			done = { text = "The old shipwright walks around your plans three times, then hands you a roll of the finest cloth he owns. 'Sail it. Don't sink it.'", title = "MasterShipwright", items = { { "SailCloth", 20 }, { "TreasureWood", 6 } }, beli = 6000, flag = "SecretSail" },
		},
	},
	-- catalog #54: the seven islands, never knocked out once
	FlawlessVoyage = {
		name = "Flawless Voyage", tier = 3, icon = "🧭",
		hints = { "Seven islands make the first sea. A captain who visits all of them without falling once? I've never met one.", "Daybreak, Conch Bay, Marmalade, Honeyslope, Barracuda, Mikan, Epilogue. In one life, if you can." },
		trigger = { { kind = "Island", targets = { "Daybreak", "ConchBay", "Marmalade", "Honeyslope", "Barracuda", "Mikan", "Epilogue" },
			count = 3, distinct = true, resetOn = "Die" } },
		intro = "Three islands in a row and you haven't been knocked out once. Your crew has started counting.",
		steps = {
			{ text = "Set foot on all seven main islands (Daybreak, Conch Bay, Marmalade, Honeyslope, Barracuda, Mikan, Epilogue) without being knocked out",
				goal = { kind = "Island", targets = { "Daybreak", "ConchBay", "Marmalade", "Honeyslope", "Barracuda", "Mikan", "Epilogue" },
					count = 7, distinct = true, resetOn = "Die" } },
		},
		endings = {
			done = { text = "Seven islands, one unbroken voyage. Harbor masters across the sea start calling your ship by name.", title = "FlawlessVoyager", items = { { "TideRune", 5 } }, beli = 15000 },
		},
	},
	-- catalog #55: fifteen legends finished = the first sea's own legend
	FirstSeaLegend = {
		name = "Legend of the First Sea", tier = 3, icon = "🌊",
		hints = { "Live enough stories and the sea starts telling one about you.", "They say the first sea keeps one last secret for whoever finishes fifteen of its tales." },
		trigger = { { kind = "Legend", count = 15, distinct = true } },
		intro = "Fifteen tales finished. That night every Tavern Keeper on the sea tells the same new story, and it's about you. It ends where yours began.",
		steps = {
			{ text = "Go back to where it all began: Daybreak's lighthouse rock, at night", goal = { kind = "Arrive", target = "Daybreak:Lighthouse", night = true } },
			{ text = "The lighthouse beam points straight down: beat the Depths Warden without a single potion", goal = { kind = "Kill", target = "DepthsWarden", noPotion = true } },
		},
		endings = {
			done = { text = "Under the Warden's throne lies a chart drawn in light. It only shows itself to the legend of the first sea.", title = "FirstSeaLegend", items = { { "PureTidecore", 1 }, { "TreasureMap", 2 } }, beli = 30000, flag = "FirstSeaSecretMap" },
		},
	},
	-- ===== U8 (0.1.156): catalog #13, the last one =====
	-- catalog #13: up the big top's tent poles, no net
	TrapezeNoNet = {
		name = "Trapeze Without a Net", island = "Marmalade", tier = 2, icon = "🎪", at = "Marmalade:BigTop",
		hints = { "The old trapeze star used to say the best seat in Marmalade is on top of the big top. Nobody's been up there since.", "From the peak of the circus tent you can see the whole town. If you can get up there." },
		clues = { "Climb to the very top of one of the big top's two tent poles. Parkour, no ladder." },
		trigger = { { kind = "Arrive", targets = { "Marmalade:PoleWest", "Marmalade:PoleEast" } } },
		intro = "You stand on the peak of the big top, the whole town small below you. On the other tent pole, something glints in the wind.",
		steps = {
			{ text = "Cross the roof: stand on top of both tent poles without being knocked out",
				goal = { kind = "Arrive", targets = { "Marmalade:PoleWest", "Marmalade:PoleEast" }, count = 2, distinct = true, resetOn = "Die" } },
			{ text = "A trapeze star's old note is tied to the pole: 'My chest opens for the one who comes back when the lanterns are lit.' Stand on a pole top at night",
				goal = { kind = "Arrive", targets = { "Marmalade:PoleWest", "Marmalade:PoleEast" }, night = true } },
		},
		endings = {
			done = { text = "Under the lantern light a little chest swings open on its rope: the old star's wig, a map, and a note that says 'Never look down.'", title = "HighWire", items = { { "ConfettiWig", 1 }, { "TreasureMap", 1 } }, beli = 3000 },
		},
	},
}

-- self-test (runs wherever this is required): every story is reachable and ends
local KINDS = { Kill = true, Parry = true, Spare = true, Rob = true, Arrest = true, Arrive = true, Talk = true, Veteran = true, Grudge = true, Defend = true, Deliver = true,
	Sail = true, Island = true, Launch = true, Legend = true, -- U8 batch 4: sea events
	SeaWin = true, Raid = true } -- 0.1.298 (Origin chapters): won a Sea Event (target = Convoy | Camp | Salvage) / robbed a convoy
local WEAPONS = { Fists = true, Knuckles = true, Shoes = true, Sword = true, DualSword = true, TriSword = true, Hammer = true, StormBaton = true, Slingshot = true, MedKit = true }
local function checkCond(id, c, isStep)
	assert(KINDS[c.kind], "Legends " .. id .. ": bad kind " .. tostring(c.kind))
	if c.kind == "Arrive" then
		for _, t in ipairs(c.targets or { c.target or "" }) do
			assert(L.Spots[t], "Legends " .. id .. ": Arrive at an unknown spot " .. tostring(t))
		end
	elseif c.kind == "Talk" then
		assert(c.target and Islands.ById[c.island or ""], "Legends " .. id .. ": Talk needs an NPC role and a real island")
	elseif c.kind == "Deliver" then
		assert(isStep, "Legends " .. id .. ": Deliver is a step goal, never a trigger")
		assert(type(c.items) == "table" and #c.items > 0, "Legends " .. id .. ": Deliver needs items")
		assert(L.Spots[c.target or ""] or (c.target and Islands.ById[c.island or ""]), "Legends " .. id .. ": Deliver needs a spot, or an NPC role + island")
		assert(not (L.Spots[c.target or ""] and c.island), "Legends " .. id .. ": a Deliver spot takes no island")
	end
	if c.weapon or c.within or c.noPotion or c.noSkill or c.gap or c.fruit then
		assert(c.kind == "Kill", "Legends " .. id .. ": weapon / within / noPotion / noSkill / gap only work on a Kill")
	end
	if c.secret then -- U8 (0.1.156) secret mini bosses
		assert(c.kind == "Kill" and L.Secrets[c.secret] and L.Secrets[c.secret].base == c.target, "Legends " .. id .. ": secret " .. tostring(c.secret) .. " needs a Kill of its base monster")
		assert(isStep, "Legends " .. id .. ": a secret mini boss is a step goal (it only comes out for an active step)")
	end
	-- U8 batch 4: sea / standing conditions
	if c.kind == "Island" then
		for _, isl in ipairs(c.targets or { c.target }) do
			assert(Islands.ById[isl], "Legends " .. id .. ": Island at an unknown island " .. tostring(isl))
		end
	end
	assert(not ((c.zone or c.morale) and c.kind ~= "Sail"), "Legends " .. id .. ": zone / morale only work on a Sail")
	assert(not (c.shipHp and c.kind ~= "Kill"), "Legends " .. id .. ": shipHp only works on a Kill")
	assert(not (c.parts and c.kind ~= "Launch"), "Legends " .. id .. ": parts only works on a Launch")
	assert(not (c.distinct and (c.count or 1) < 2), "Legends " .. id .. ": distinct needs a count of 2 or more")
	for f, tier in pairs(c.rep or {}) do
		assert(type(tier) == "number" and tier >= -2 and tier <= 2, "Legends " .. id .. ": bad rep tier for " .. tostring(f))
	end
	for _, w in ipairs(type(c.weapon) == "table" and c.weapon or { c.weapon }) do
		assert(WEAPONS[w], "Legends " .. id .. ": unknown weapon type " .. tostring(w))
	end
end
for spotId, sp in pairs(L.Spots) do
	assert(Islands.ById[sp.island] and (sp.r or 0) > 0, "Legends spot " .. spotId .. ": bad island or radius")
	assert(spotId:sub(1, #sp.island + 1) == sp.island .. ":", "Legends spot " .. spotId .. ": id must start with its island")
	assert(L.SpotPos(spotId), "Legends spot " .. spotId .. ": no position")
end
for sid, sd in pairs(L.Secrets) do
	assert(L.Spots[sd.at or ""] and sd.base and sd.name, "Legends secret " .. sid .. ": needs base, name and a spot `at`")
end
local seen = {}
for _, id in ipairs(L.Order) do
	local s = L.Scenarios[id]
	assert(s and s.name and #s.trigger > 0 and #s.steps > 0, "Legends " .. id .. ": incomplete")
	assert(not seen[id], "Legends " .. id .. ": listed twice in Order")
	seen[id] = true
	assert(s.island == nil or Islands.ById[s.island], "Legends " .. id .. ": unknown island (nil = the whole sea)")
	assert(type(s.hints) == "table" and #s.hints > 0, "Legends " .. id .. ": needs at least one hint")
	for _, h in ipairs(s.hints) do
		assert(type(h) == "string" and #h > 10, "Legends " .. id .. ": empty hint")
	end
	for _, h in ipairs(s.clues or {}) do -- U4: the clearer rumor a Friendly island tells
		assert(type(h) == "string" and #h > 10 and s.island, "Legends " .. id .. ": bad clue (clues need an island)")
	end
	assert(s.at == nil or L.Spots[s.at], "Legends " .. id .. ": `at` is an unknown spot")
	for _, c in ipairs(s.trigger) do
		checkCond(id, c)
	end
	for i, st in ipairs(s.steps) do
		assert(st.text and (st.goal or st.choice), "Legends " .. id .. ": step " .. i .. " has no goal or choice")
		assert(not (st.goal and st.choice), "Legends " .. id .. ": step " .. i .. " has both a goal and a choice")
		if st.goal then
			checkCond(id, st.goal, true)
		end
		for _, c in ipairs(st.choice or {}) do
			assert(s.endings[c.ending], "Legends " .. id .. ": choice to a missing ending " .. tostring(c.ending))
		end
		if i == #s.steps and st.goal then
			assert(s.endings[st.ending or "done"], "Legends " .. id .. ": last goal step needs an ending")
		end
	end
end
for id in pairs(L.Scenarios) do
	assert(seen[id], "Legends " .. id .. ": missing from Order")
end
L.CheckCond = checkCond -- 0.1.298: Config/OriginChapters checks its steps with the same rules

-- the step index of a story's choice (nil = no choice: a Legend Rewind cannot reopen it)
function L.ChoiceStep(id)
	local sc = L.Scenarios[id]
	for i, st in ipairs(sc and sc.steps or {}) do
		if st.choice then
			return i
		end
	end
	return nil
end

-- 0.1.368 source-story display names in every sentence (Config/StoryNames)
require(script.Parent.StoryNames).Deep(L)

return L
