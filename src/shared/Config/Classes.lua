-- Classes: sea-faring jobs (different from Ragnarok: each one maps to a role aboard a ship)
-- hpMod/spMod = HP/SP multipliers, weapons = usable weapon types
-- skill.kind: Melee | Ranged | AoE | GroundAoE | Heal | PartyHeal | Buff | PartyBuff | ShipBuff | ShipRepair
local Classes = {
	-- Basic sailor skills every class can learn and use (not a selectable class)
	Common = {
		name = "Sailor Basics",
		tier = -1,
		hidden = true,
		hpMod = 1.0,
		spMod = 1.0,
		weapons = {},
		color = Color3.fromRGB(220, 220, 220),
		icon = "⚓",
		skills = {
			{ id = "FirstAid", name = "First Aid", kind = "Heal", sp = 5, cd = 6, range = 0, power = 30, maxLevel = 3, desc = "Patch yourself up." },
			-- v0.24.0 (owner): the starter attack skill. A heavy punch for every class, a heavy kick for kick fighters
			-- (Sea Cook / Shoes); `heavy` picks the clip by weapon (AnimClips.HeavyFor). id stays "Bash" for old saves.
			{ id = "Bash", name = "Heavy Attack", heavy = true, kind = "Melee", sp = 6, cd = 3, range = 9, mult = 1.6, maxLevel = 5, fx = "Smash", desc = "A heavy blow: a big punch, or a big kick for kick fighters." },
		},
	},
	-- Everyone starts as a Brawler. At Job Lv.10 you may switch class at a Job Master, or stay a Brawler for good.
	Brawler = {
		name = "Brawler",
		desc = "Fists and knuckles. Fast combos up close. Every voyage starts here, and true fighters never leave.",
		tier = 1,
		starter = true,
		hpMod = 1.2,
		spMod = 0.9,
		weapons = { "Knuckles" },
		color = Color3.fromRGB(235, 85, 70), -- v0.25.37: the color of its type (Config/MonsterTypes)
		mtype = "STR", role = "Street Fighter", build = { MAR = 5, VIT = 3, END = 3 },
		icon = "👊",
		skills = {
			{ id = "JabRush", name = "Jab Rush", anim = "Brawler_Flurry", kind = "Melee", sp = 8, cd = 2.5, range = 9, width = 6, mult = 1.9, hold = { tick = 0.15, sp = 1, max = 3, dmg = 0.24 }, maxLevel = 10, fx = "Burst", desc = "Hold: a flurry of quick jabs for as long as you hold the key (up to 3 s, drains SP)." },
			{ id = "RisingUppercut", name = "Rising Uppercut", anim = "Brawler_Uppercut", kind = "Melee", sp = 14, cd = 4.5, range = 9, mult = 2.6, maxLevel = 10, fx = "Smash", desc = "Launch the enemy skyward." },
			{ id = "GroundPound", name = "Ground Pound", kind = "AoE", sp = 18, cd = 7, range = 0, radius = 12, mult = 1.7, maxLevel = 10, fx = "Explosion", desc = "Punch the ground: shockwave around you." },
			{ id = "IronFist", name = "Iron Fist", kind = "Buff", sp = 22, cd = 25, duration = 15, buff = { atk = 0.2, aspd = 0.15 }, maxLevel = 5, fx = "AuraFire", desc = "ATK and attack speed up." },
		},
	},
	Swordsman = {
		name = "Swordsman",
		desc = "Front-line melee. Tough, high damage, can cut at range with blade waves.",
		tier = 1,
		hpMod = 1.35,
		spMod = 0.8,
		weapons = { "Sword" },
		color = Color3.fromRGB(90, 200, 120), -- v0.25.37: the color of its type (Config/MonsterTypes)
		mtype = "AGI", role = "Blade Dancer", build = { WPN = 5, VIT = 3, END = 2 },
		ringColor = Color3.fromRGB(60, 215, 235), -- Job EXP ring half (green is taken by Base EXP)
		icon = "⚔️",
		skills = {
			{ id = "OniSlash", name = "Demon Cross", split = "v", kind = "Melee", sp = 12, cd = 4, range = 10, mult = 2.4, maxLevel = 10, fx = "CrossSlash", desc = "Two crossing cuts." },
			{ id = "TornadoCut", name = "Tornado Cut", split = "h", kind = "AoE", sp = 20, cd = 8, range = 0, radius = 14, mult = 1.7, maxLevel = 10, fx = "Tornado", desc = "Spin and slash everything nearby." },
			{ id = "FlyingSlash", name = "Flying Slash", split = "h", kind = "Ranged", sp = 15, cd = 5.5, range = 40, mult = 1.9, line = 6, pierce = true, maxLevel = 10, fx = "WaveSlash", desc = "Launch a wide blade wave that flies its full range and cuts through everyone in its path." },
			{ id = "IronBody", name = "Iron Body", kind = "Buff", sp = 25, cd = 30, duration = 15, buff = { def = 0.35 }, maxLevel = 5, fx = "AuraGreen", desc = "Harden your body: DEF up." },
		},
	},
	-- remake R1 (0.1.56, Plan-Movement-Combat-v3 C5): Dual Katana = its own weapon type with its own arts
	DualBlade = {
		name = "Twin Blades",
		desc = "Two katanas: fast alternating cuts, light on its feet.",
		tier = 1,
		hpMod = 1.15,
		spMod = 0.9,
		weapons = { "DualSword" },
		color = Color3.fromRGB(60, 205, 175),
		ringColor = Color3.fromRGB(175, 225, 60), -- 0.1.361 (owner): Arts orb lime, the teal was too close to the Swordsman cyan
		mtype = "AGI", role = "Twin Edge", build = { WPN = 5, END = 3, VIT = 2 },
		icon = "⚔️",
		skills = {
			{ id = "TwinRush", name = "Twin Rush", anim = "Dual_Flurry", kind = "Melee", sp = 10, cd = 3, range = 9, mult = 0.7, hits = 4, hitEvery = 0.11, maxLevel = 10, fx = "CrossSlash", desc = "Four quick cuts, left and right." },
			{ id = "CrossWind", name = "Cross Wind", anim = "Dual_Cross", kind = "Ranged", sp = 15, cd = 6, range = 36, mult = 1.8, line = 6, pierce = true, maxLevel = 10, fx = "WaveSlash", desc = "Cross both blades and send an X-shaped wave through everyone in its path." },
			{ id = "WhirlingPair", name = "Whirling Pair", anim = "Skill_Spin", kind = "AoE", sp = 18, cd = 8, range = 0, radius = 12, mult = 0.75, ticks = 3, tickEvery = 0.22, maxLevel = 10, fx = "Tornado", desc = "Spin with both blades out: three cuts on everything around you." },
			{ id = "ShadowStep", name = "Shadow Step", anim = "Dual_Cross", kind = "Dash", sp = 12, cd = 5, range = 18, mult = 1.5, maxLevel = 10, fx = "Burst", desc = "Dash through the enemy line, cutting as you pass." },
		},
	},
	-- 0.1.57 (owner): the third sword style, taught by the Whetstone sword master (Config/SwordStyles). Two blades in hand
	-- + a phantom blade floating at the shoulder (never held in the mouth)
	TriBlade = {
		name = "Phantom Edge",
		desc = "Two blades in hand and a phantom third at your shoulder: wide, heavy cuts.",
		tier = 1,
		hpMod = 1.25,
		spMod = 0.9,
		weapons = { "TriSword" },
		color = Color3.fromRGB(150, 120, 230),
		ringColor = Color3.fromRGB(190, 200, 225), -- 0.1.362 (owner): Arts orb ghost silver, the violet was too close to the Navigator
		mtype = "AGI", role = "Three Edges", build = { WPN = 5, VIT = 3, END = 2 },
		icon = "⚔️",
		skills = {
			{ id = "PhantomRush", name = "Phantom Rush", anim = "Dual_Flurry", kind = "Melee", sp = 14, cd = 4, range = 10, mult = 0.6, hits = 6, hitEvery = 0.1, maxLevel = 10, fx = "CrossSlash", desc = "Six cuts: both hands, then the phantom blade." },
			{ id = "TriWave", name = "Three-Edge Wave", anim = "Dual_Cross", kind = "Ranged", sp = 20, cd = 7, range = 44, mult = 2.2, line = 9, pierce = true, maxLevel = 10, fx = "WaveSlash", desc = "Three crossing cuts fly out as one wide wave through everyone in its path." },
			{ id = "EdgeStorm", name = "Edge Storm", anim = "Skill_Spin", kind = "AoE", sp = 22, cd = 9, range = 0, radius = 15, mult = 0.7, ticks = 4, tickEvery = 0.2, maxLevel = 10, fx = "Tornado", desc = "Spin with all three blades out: four cuts on everything around you." },
			{ id = "PhantomLunge", name = "Phantom Lunge", anim = "Dual_Cross", kind = "Dash", sp = 14, cd = 6, range = 22, mult = 1.8, maxLevel = 10, fx = "Burst", desc = "The phantom blade pulls you through the enemy line." },
		},
	},
	Sniper = {
		name = "Sharpshooter",
		desc = "Long-range crits. Born to man the cannons.",
		tier = 1,
		hpMod = 0.95,
		spMod = 1.0,
		weapons = { "Slingshot" },
		color = Color3.fromRGB(70, 185, 240), -- v0.25.38: DEX (sky blue; Sea Cook is the deeper blue)
		ringColor = Color3.fromRGB(40, 190, 110), -- 0.1.362 (owner): Arts orb emerald, the sky blue was too close to the Swordsman cyan
		mtype = "DEX", role = "Deadeye", build = { WPN = 5, END = 3, WIL = 1 },
		icon = "🎯",
		passive = { cannonDamage = 0.15 },
		skills = {
			{ id = "LeadPellet", name = "Lead Pellet", kind = "Ranged", sp = 8, cd = 2, range = 55, mult = 1.7, travel = 0.12, maxLevel = 10, fx = "Musket", desc = "A fast, heavy musket ball." },
			{ id = "BlazeShot", name = "Blaze Shot", kind = "Ranged", sp = 22, cd = 6, range = 60, mult = 2.6, travel = 0.15, splash = 10, maxLevel = 10, fx = "MusketBlast", desc = "A heavy musket ball packed with powder: it blows up where it hits and hurts everything close." },
			{ id = "SmokePellet", name = "Smoke Pellet", kind = "GroundAoE", sp = 18, cd = 9, range = 45, radius = 15, mult = 1.3, stun = 2.5, smoke = 5, delay = 0.25, maxLevel = 10, fx = "MusketSmoke", desc = "Dazes everything inside (2.5 s) and the smoke hangs for 5 s (monsters in it miss half their blows). Choking cloud on the ground." },
			{ id = "EagleEye", name = "Eagle Eye", kind = "Buff", sp = 25, cd = 28, duration = 20, buff = { crit = 20 }, maxLevel = 5, fx = "AuraYellow", desc = "CRIT up." },
		},
	},
	Cook = {
		name = "Sea Cook",
		desc = "A kick-fighting cook: kicks only, plus meals that heal and buff the crew.",
		tier = 1,
		hpMod = 1.15,
		spMod = 1.0,
		weapons = { "Shoes" },
		color = Color3.fromRGB(80, 120, 230), -- v0.25.37: the color of its type (Config/MonsterTypes)
		mtype = "DEX", role = "Kick Chef", build = { MAR = 5, END = 3, VIT = 2 },
		icon = "🍳",
		skills = {
			{ id = "HookKick", name = "Hook Kick", kind = "Melee", sp = 10, cd = 3, range = 9, mult = 2.1, maxLevel = 10, fx = "Kick", desc = "A snapping kick to the neck." },
			{ id = "BanquetKick", name = "Banquet Spin", kind = "AoE", sp = 18, cd = 6.5, range = 0, radius = 13, mult = 1.6, maxLevel = 10, fx = "SpinKick", desc = "Handstand spin kick." },
			-- v0.25.77 (owner): id kept (saves), now "Tabletop Tempest": a handstand spin that sweeps everything around, hit after hit
			{ id = "HeatedLeg", name = "Tabletop Tempest", anim = "Cook_Tempest", kind = "AoE", sp = 20, cd = 8, radius = 12, mult = 0.5, ticks = 8, tickEvery = 0.1, maxLevel = 10, fx = "Tempest", desc = "Drop onto your hands and spin your legs round like a blade: 8 fast hits on everything around you." },
			{ id = "HeartyMeal", name = "Hearty Meal", kind = "PartyBuff", sp = 25, cd = 60, radius = 30, duration = 180, buff = { foodHeal = 0.5 }, maxLevel = 5, fx = "Food", desc = "Cook a feast for the crew around you: for 3 minutes, food and drinks heal 50% more (more with each level)." },
		},
	},
	Navigator = {
		name = "Navigator",
		-- v0.25.51 (owner: too strong for a first job, storms from day one + a mid-range basic attack): a sailor who
		-- fights up close with the folding baton and tricks; the storms come back with the Storm Caller second job
		desc = "Reads the sea and wind. Fights up close with a folding baton and tricks. Speeds up your ship.",
		tier = 1,
		hpMod = 0.95,
		spMod = 1.15,
		weapons = { "StormBaton" },
		color = Color3.fromRGB(150, 90, 240), -- v0.25.37: the color of its type (Config/MonsterTypes)
		mtype = "INT", role = "Trickster", build = { WPN = 5, WIL = 3, VIT = 2 }, -- v0.25.52: INT again (owner: matches its type)
		icon = "🧭",
		passive = { shipSpeed = 0.1 },
		skills = {
			{ id = "BatonFlurry", name = "Baton Flurry", anim = "Baton_Twirl", kind = "Melee", sp = 10, cd = 3, range = 10, mult = 0.75, hits = 3, hitEvery = 0.22, slow = 0.6, magic = true, maxLevel = 10, fx = "Burst", desc = "Whirl the baton round you three times: three hits, and the target is dazed (slowed)." },
			{ id = "TrickVault", name = "Trick Vault", anim = "Baton_Vault", kind = "Dash", sp = 12, cd = 5, range = 18, mult = 1.6, magic = true, maxLevel = 10, fx = "Burst", desc = "Plant the baton and vault forward, kicking through everything in your way." },
			{ id = "MirageVeil", name = "Mirage Veil", kind = "Buff", sp = 20, cd = 25, duration = 15, buff = { flee = 40 }, maxLevel = 5, fx = "AuraBlue", desc = "FLEE up." },
			{ id = "Tailwind", name = "Tailwind", kind = "ShipBuff", sp = 30, cd = 60, duration = 30, buff = { shipSpeed = 0.25 }, maxLevel = 5, fx = "Wind", desc = "Ship speed +25%." },
		},
	},
	Doctor = {
		name = "Doctor",
		desc = "Healer and party buffer who throws medicinal powders: healing dust for friends, stinging dust for foes.",
		tier = 1,
		hpMod = 1.0,
		spMod = 1.3,
		weapons = { "MedKit" },
		color = Color3.fromRGB(214, 96, 214), -- v0.25.37: the color of its type (Config/MonsterTypes)
		mtype = "INT", role = "Field Medic", build = { WPN = 4, WIL = 4, VIT = 2 },
		icon = "💉",
		skills = {
			{ id = "Heal", name = "Field Medicine", kind = "PartyHeal", sp = 18, cd = 5, radius = 35, power = 160, maxLevel = 10, fx = "Heal", desc = "Heal nearby crew." },
			{ id = "Scalpel", name = "Scalpel Toss", kind = "Ranged", sp = 8, cd = 2.5, range = 40, mult = 1.5, maxLevel = 10, fx = "Bullet", desc = "Throw a scalpel." },
			{ id = "Adrenaline", name = "Adrenaline Shot", kind = "PartyBuff", anim = "Med_Toss", syringe = true, sp = 35, cd = 40, radius = 35, duration = 30, buff = { aspd = 0.2, atk = 0.1 }, maxLevel = 5, fx = "AuraPink", desc = "Party attack speed and ATK up." },
			{ id = "BurstTonic", name = "Burst Tonic", kind = "GroundAoE", range = 40, anim = "Med_Toss", delay = 0.3, sp = 25, cd = 9, radius = 12, mult = 1.8, maxLevel = 10, fx = "Tonic", desc = "Throw an explosive flask at the spot you pick: it bursts in a cloud of stinging powder." },
		},
	},
	Shipwright = {
		name = "Shipwright",
		desc = "Utility crafter. Repairs ships mid-battle, bigger stalls, better refine odds.",
		tier = 1,
		hpMod = 1.25,
		spMod = 0.9,
		weapons = { "Hammer" },
		color = Color3.fromRGB(214, 112, 58), -- v0.25.37: the color of its type (Config/MonsterTypes)
		mtype = "STR", role = "Hammer Smith", build = { WPN = 4, VIT = 4, END = 2 },
		ringColor = Color3.fromRGB(225, 160, 95),
		icon = "🔨",
		passive = { refineBonus = 0.05, stallSlots = true, cannonDamage = 0.05 },
		skills = {
			{ id = "HammerSmash", name = "Hammer Smash", kind = "Melee", sp = 12, cd = 5, range = 9, mult = 2.8, maxLevel = 10, fx = "Smash", desc = "A crushing overhead blow." },
			{ id = "CannonDrop", name = "Cannonball Drop", kind = "GroundAoE", anim = "Blaze_BallThrow", delay = 0.35, sp = 22, cd = 9, range = 40, radius = 13, mult = 2.2, maxLevel = 10, fx = "CannonThrow", desc = "Heave a live cannonball with both hands at the spot you pick: it explodes where it lands." },
			{ id = "FieldRepair", name = "Field Repair", kind = "ShipRepair", sp = 30, cd = 20, power = 0.12, maxLevel = 5, fx = "Repair", desc = "Repair the ship you stand on." },
			{ id = "SteelFrame", name = "Steel Frame", kind = "Buff", sp = 25, cd = 30, duration = 20, buff = { def = 0.25, atk = 0.1 }, maxLevel = 5, fx = "AuraGreen", desc = "DEF and ATK up." },
		},
	},
}

-- Second jobs (Grand Current update)
local SecondJobs = { -- planned paths (docs/Plan-Job2.md, owner picks 22 Nov 2026); shown in Skills -> Next
	Brawler = { "IronChampion", "StormFist" },
	Swordsman = { "BladeSaint", "TwinFang" },
	Sniper = { "Deadeye", "TrickShooter" },
	Cook = { "EmberKicker", "BarrelRoller" },
	Navigator = { "StormCaller", "TideDancer" },
	Doctor = { "MiracleDoctor", "Alchemist" },
	Shipwright = { "Ironclad", "SilentChisel" },
}

local skillById = {}
for classId, c in pairs(Classes) do
	c.id = classId
	for _, s in ipairs(c.skills) do
		s.class = classId
		skillById[s.id] = s
	end
end

-- fruit skills live in Config/Fruits but share the skill table (class = "Fruit")
local Fruits = require(script.Parent.Fruits)
for _, f in ipairs(Fruits.List) do
	for _, s in ipairs(f.skills) do
		skillById[s.id] = s
	end
end

-- Toki skills (v0.25.70, Config/Toki, class = "Toki")
for _, s in ipairs(require(script.Parent.Toki).Skills) do
	skillById[s.id] = s
end

-- 0.1.48-remake (owner): Ship in a Bottle = first slot of the BASIC set for everyone. Use it, click open water = the
-- active ship uncorks there; use it again while the ship is out = back into the bottle (client Controllers/ShipBottle,
-- server ShipService "SummonShip"). Never cast through CastSkill.
local ShipBottle = { id = "ShipBottle", name = "Ship in a Bottle", kind = "ShipBottle", class = "Basic", sp = 0, cd = 2, range = 0, maxLevel = 1, desc = "Uncork your ship onto the water you click. Use it again to bottle the ship up." }
skillById[ShipBottle.id] = ShipBottle
-- 0.1.68-remake (owner): the sea chart moved off the M key into the BASIC set: use it = hold the folded map up in front of
-- you (client Controllers/HeldMap), use it again = put it away. Never cast through CastSkill.
local HeldMap = { id = "HeldMap", name = "Sea Chart", kind = "HeldMap", class = "Basic", sp = 0, cd = 0.6, range = 0, maxLevel = 1, desc = "Hold your sea chart up to read it. Islands you have found are drawn; the rest of the sea is under cloud." }
skillById[HeldMap.id] = HeldMap
-- U5 (Legends): the Echo Conch joins the BASIC set while you carry the item: use it = the talk / shop window
-- (client Controllers/EchoConch, server EchoConchService). Never cast through CastSkill.
local EchoConch = { id = "EchoConch", name = "Echo Conch", kind = "EchoConch", class = "Basic", sp = 0, cd = 0.5, range = 0, maxLevel = 1, desc = "Talk to one sailor anywhere on this sea, or call a shop for potions and ammo." }
skillById[EchoConch.id] = EchoConch

-- 0.1.102 boss weapon signature skills (Config/WeaponSkills, class = "Signature")
for _, s in ipairs(require(script.Parent.WeaponSkills).List) do
	skillById[s.id] = s
end

-- U8 Legends secret finishers (Config/Finishers, class = "Finisher": taught by a Trusted island's Guide)
for _, s in ipairs(require(script.Parent.Finishers).List) do
	skillById[s.id] = s
end

-- Mastery skills (remake M4, Config/Mastery, class = "Mastery": unlocked by a field's Mastery level)
for _, s in ipairs(require(script.Parent.Mastery).Skills) do
	skillById[s.id] = s
end

-- 0.1.368 source-story display names (Config/StoryNames; ids stay)
do
	local SN = require(script.Parent.StoryNames)
	if SN.On then
		for id, c in pairs(Classes) do
			c.name = SN.Classes[id] or c.name
			for _, s in ipairs(c.skills or {}) do
				s.name = SN.Skills[s.id] or s.name
			end
		end
		SN.Deep(Classes)
		SN.Deep({ ShipBottle, HeldMap, EchoConch })
	end
end

return {
	Classes = Classes,
	SecondJobs = SecondJobs,
	SkillById = skillById,
	ShipBottle = ShipBottle,
	HeldMap = HeldMap,
	EchoConch = EchoConch,
	FirstJobs = { "Brawler", "Swordsman", "Sniper", "Cook", "Navigator", "Doctor", "Shipwright" },
	StarterClass = "Brawler",
}
