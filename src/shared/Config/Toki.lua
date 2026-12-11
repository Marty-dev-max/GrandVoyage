-- Toki (v0.25.70, owner; spec docs/Plan-Toki.md): fighting spirit, a power of the body (works with or without a fruit).
-- Our own system: in game it is ALWAYS "Toki", never the other word. Three kinds, each with a base and an advanced form:
--   Armament    base: VIT + WIL, hits Logia bodies            advanced (sea 3): Inner Break (hits pass inside = crit, ignore DEF) + WIL (remake: was LUK)
--   Observation base: END + WPN (FLEE / HIT)                  advanced (sea 3): Foresight (see blows coming, counter, dodge charges) + WIL (remake: was LUK)
--   Conqueror   base: all stats +3, the aura cows the weak    advanced (sea 3): controlled aura (picks who it hits) + coating + WIL (remake: was LUK)
-- First sea: only Conqueror exists (0.1% roll when a character is made, or granted by the developer). Armament /
-- Observation are earned in the second sea (numbers below are ready for it).
-- Profile: p.toki = { rolled = true, Conqueror = { color = "#rrggbb", advanced = false }, ... }
local T = {}

T.Kinds = {
	{ id = "Conqueror", name = "Conqueror Toki", icon = "👑", stats = "ALL", desc = "The will of a born ruler. Only the chosen have it: the weak cannot even stand before you." },
	{ id = "Armament", name = "Armament Toki", icon = "🛡️", stats = { "VIT", "WIL" }, desc = "Spirit hardened into armor. Your blows reach even bodies of fire and smoke." },
	{ id = "Observation", name = "Observation Toki", icon = "👁️", stats = { "END", "WPN" }, desc = "You feel every blow before it lands." },
}
T.ById = {}
for _, k in ipairs(T.Kinds) do
	T.ById[k.id] = k
end

-- the color your Toki shows in (random when you get it; a Store unlock lets you pick, one per kind)
T.Colors = {
	"#1A1A22", "#B0122B", "#E8C547", "#7A3CFF", "#2FD6FF", "#F4F4F8", "#2BD47D", "#FF6A1A",
	"#FF4FB4", "#3D5BFF", "#8B0F5A", "#00A6A6", "#C0C8D8", "#6B2E12", "#9EFF3D", "#FF2E2E",
}

-- stat bonuses (base / advanced). Advanced = sea 3.
T.Bonus = {
	Conqueror = { all = 3, advancedAll = 6, advancedLuk = 4 },
	Armament = { main = 5, advancedMain = 10, advancedLuk = 6 },
	Observation = { main = 5, advancedMain = 10, advancedLuk = 6 },
}

-- Conqueror Toki in the first sea
T.Conqueror = {
	Chance = 0.001, -- rolled once per character (new characters and old ones that never rolled)
	-- Power (Formulas.Power / MonsterPower) compares you with others: below Calm x yours a monster will not dare to
	-- attack you on its own; the Roar cows anyone below Cow x yours (monsters freeze, players are stunned briefly)
	Calm = 0.4,
	Cow = 0.6,
	MonsterStun = 3.0,
	PlayerStun = 1.2,
	-- 0.1.265 (owner 8 Dec 2026, Conqueror detail): the Roar is a GLARE (eyes light up, the world dims) for Wind
	-- seconds, then a black dome blasts out at Speed studs/s. Whatever the front reaches is shoved back and the weak
	-- drop right then: the closest first (TokiService.Roar stagger = Wind + distance / Speed; TokiFX draws the same)
	Wave = {
		Wind = 0.35, -- the glare before the blast
		Speed = 55, -- dome front, studs per second (Lv 25 radius 62 = 1.1 s)
		MobKnock = 11, -- studs a cowed monster is thrown back
		ResistKnock = 5, -- ... one too strong to cow still gives ground
		PlayerKnock = 70, -- Combat "Knock" push power on a rival player in PvP
	},
	-- two Conqueror Roars whose domes touch within Window seconds = a CLASH: the sky splits (TokiClash, reliable FX)
	Clash = {
		Window = 3.0,
		Slack = 12, -- studs added to the sum of both radii
		Knock = 90, -- both rivals are thrown apart
		SeeRadius = 700, -- who sees the sky split
	},
}
T.Skills = {
	{ id = "T_ConquerorRoar", name = "Conqueror's Roar", toki = "Conqueror", kind = "Roar", sp = 30, cd = 40, radius = 36, icon = "👑", fx = "Burst",
		desc = "Unleash your will: every enemy much weaker than you (by Power) freezes in fear, rivals in PvP are stunned for a moment." },
}
for _, s in ipairs(T.Skills) do
	s.class = "Toki"
	s.maxLevel = 1
end

-- how Armament / Observation are earned (second sea; not active yet)
T.Unlock = {
	Armament = { kills = 1000, dropChance = 0.01 }, -- kill 1000 monsters (any), then every kill has a 1% chance
	-- "reading" points: a monster misses you = 1, a monster hits you = 0.2 (fair to tanks); Logia pass-through = 0
	Observation = { points = 500, missPoints = 1, hitPoints = 0.2, missChance = 0.01, hitChance = 0.002 },
}

-- F9 Toki Mastery (owner 8 Dec 2026: "mastery of Toki for a longer range ... locked at level 25 for now"; one gauge
-- per kind): each Toki you own levels on its own (p.toki[kind].lv / .exp, attributes TokiLv_<Kind> / TokiExp_<Kind>),
-- from really using it. Every level past 1 stretches that Toki's reach (TokiService.Range): Conqueror's Roar radius
-- now; the Armament / Observation skills of the later seas read the same multiplier. Room for more skills later.
T.Mastery = {
	Max = 25, -- owner: cap 25 for now (raise it here when the new Toki skills come)
	RangePer = 0.03, -- +3% range per level: Lv 25 = x1.72 (Roar 36 -> 62 studs)
	Gain = {
		RoarBase = 3, -- Conqueror: a Roar with nobody around still trains a little (40 s cooldown keeps it slow)
		RoarCowed = 12, -- ... each monster it cowed
		RoarResisted = 4, -- ... each one too strong to cow (it still felt it)
		RoarPlayer = 15, -- ... each rival player it stunned (PvP)
		ArmamentHit = 1, -- Armament: a blow of yours lands on a monster (at most one per ArmamentEvery seconds)
		ArmamentEvery = 0.35,
		ObservationDodge = 3, -- Observation: a monster's swing finds you gone (stepped out / dashed on the strike frame)
		ObservationCounter = 5, -- ... you countered its blow
	},
	-- each kind's gauge (HUD, UI/TokiGauge) in its own colors: liquid top -> bottom
	Gauge = {
		Conqueror = { top = Color3.fromRGB(255, 214, 92), bottom = Color3.fromRGB(196, 40, 52), label = "CONQ" },
		Armament = { top = Color3.fromRGB(176, 150, 255), bottom = Color3.fromRGB(58, 40, 120), label = "ARM" },
		Observation = { top = Color3.fromRGB(120, 240, 255), bottom = Color3.fromRGB(20, 120, 170), label = "OBS" },
	},
}
-- EXP to go from `lv` to lv + 1 (Lv 1 -> 2 = 90 ... Lv 24 -> 25 = 780; about 10,400 in all)
function T.NeedFor(lv)
	return 60 + 30 * lv
end
function T.RangeMult(lv)
	return 1 + T.Mastery.RangePer * (math.clamp(lv or 1, 1, T.Mastery.Max) - 1)
end

-- 0.1.271 (owner 8 Dec 2026, tasks 2 + 4): Armament and Observation are SWITCHES, not hotbar sets any more.
-- J = Armament on / off, G = Observation on / off (Quests moved to [ and Crew to ], both were J / G), Ctrl = Evasive.
-- Phones get three small round buttons (UI/TokiBars). The server owns both bars (TokiService) and every dodge.
T.Toggle = {
	Armament = {
		-- the bar = seconds it can stay on: Seconds at Mastery 1, + SecondsPer each level (Lv 25 = 56 s)
		Seconds = 20,
		SecondsPer = 1.5,
		Refill = 30, -- an empty bar fills again in this many seconds while it is OFF (no refill while on)
		MinOn = 0.15, -- you need this much of the bar to switch it on (no flicking it on at 1%)
		DamageBonus = 0.10, -- +10% on every blow while coated (monsters and players)
		-- a coated blow goes through fruit bodies that shrug blows off (Logia pass-through, Bounce rubber); these
		-- resistances stay even against Armament (owner: a slash still does not cut the Split fruit)
		KeepResist = { Split = { Slash = true } },
		-- the coat (Controllers/TokiCoat): glossy black with a white shine, no colored edge yet (owner: "Armament Toki v2")
		-- 0.1.275 (Studio check): Reflectance 0.5 mirrored the sky (the arms looked light blue); 0.08 stays black with a sheen
		Coat = { Color = Color3.fromRGB(10, 10, 14), Reflectance = 0.08, Grow = 1.07 },
	},
	Observation = {
		-- the bar = dodges: Dodges at Mastery 1, + DodgesPer each level (Lv 25 = 10). Every blow it reads costs 1
		-- (2 against a player coated in Armament), the bar refills RefillPer seconds per dodge while it is OFF
		Dodges = 4,
		DodgesPer = 0.25,
		RefillPer = 2.5,
		ArmamentCost = 2,
		-- seeing: everyone within Range (x Mastery range, Lv 25 = 103 studs) glows through walls, with a velocity line
		-- and a short trail of where they were. Max Highlights at once (Roblox draws at most 31)
		Range = 60,
		MaxTargets = 24,
		Lead = 0.6, -- the velocity line shows where they will be this many seconds from now
		TrailDots = 5,
		TrailEvery = 0.09,
		-- who is good and who is bad (Controllers/TokiSense):
		--   Ally    = same party, same crew (GuildId) or a Roblox friend
		--   Hostile = monsters; players who can fight you right now (both PvP ON) or WANTED (bounty >= PvPOpen.ForceBounty)
		--   Neutral = everyone else
		Colors = {
			Ally = Color3.fromRGB(70, 235, 200),
			Hostile = Color3.fromRGB(255, 60, 60),
			Boss = Color3.fromRGB(200, 40, 255),
			Neutral = Color3.fromRGB(235, 235, 245),
		},
	},
	SwitchCooldown = 0.5, -- seconds between two presses of the same switch
}
-- Evasive (Ctrl, owner 8 Dec): a quick lean-away step with a longer i-frame window than the Dash, on its own cooldown.
-- Ctrl still climbs when you face a wall and slides while running OUT of a fight; under water it still dives.
-- Unlocked from the Dev tab for now (p.evasive; an NPC teacher comes in sea 2).
T.Evasive = {
	Cooldown = 6,
	IFrames = 0.45, -- blows that land in this window (+ Grace for ping) miss ("EVADED")
	Grace = 0.1,
	Speed = 62, -- studs / s of the step
	Duration = 0.2,
	FightWindow = 6, -- Ctrl = Evasive (not a slide) within this many seconds of a fight, or while a weapon is drawn
}
function T.ArmamentSeconds(lv)
	local A = T.Toggle.Armament
	return A.Seconds + A.SecondsPer * (math.clamp(lv or 1, 1, T.Mastery.Max) - 1)
end
function T.ObservationDodges(lv)
	local O = T.Toggle.Observation
	return math.floor(O.Dodges + O.DodgesPer * (math.clamp(lv or 1, 1, T.Mastery.Max) - 1))
end

-- top-of-server titles for the beta (granted by hand): The Four Crowns (4 pirates) / Seven Sea Lords (7) / Admirals
T.TopTitles = { Crowns = "The Four Crowns", SeaLords = "Seven Sea Lords" }

function T.ColorOf(entry)
	local hex = entry and entry.color or T.Colors[2]
	local ok, c = pcall(Color3.fromHex, hex)
	return ok and c or Color3.fromRGB(176, 18, 43)
end

-- 0.1.368 source-story display names in every sentence (Config/StoryNames)
require(script.Parent.StoryNames).Deep(T)

return T
