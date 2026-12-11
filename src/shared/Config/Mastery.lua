-- Field Job Mastery (remake R3, docs/Plan-Remake.md sec 4): no Job classes. Anyone can repair, cook, steer, heal and
-- shoot cannons; doing it for real raises that field's Mastery (Lv 1..Max) and unlocks passive perks at Lv 10 / 30 / 50.
-- Mastery levels also unlock "Mastery Talents" in the Talent card pool (Config/Talents `need.mastery`).
-- Perk `bonus` keys are Formulas.Compute bonus fields (fractions): repairMult, shipHp, shipSpeed, foodMult, healMult,
-- reviveHp, cannonDamage, reloadCut. They add up across tiers.
local M = {}

M.Max = 50

M.Order = { "Shipwright", "Navigator", "Cook", "Doctor", "Gunner" }

-- Mastery v2 (docs/Plan-Mastery-v2.md, owner table): Lv 10 = passive, Lv 30 = an unlock, Lv 50 = the big one.
-- `soon = true` = shown in the Mastery tab but not in the game yet (M3-M6 of the plan). Cook recipes unlock by
-- Config/Recipes `lv` (Lv 30 = L recipes + Pepper Skewer, Lv 50 = Leviathan Feast).
M.Fields = {
	Shipwright = {
		name = "Shipwright", icon = "hammer", color = Color3.fromRGB(196, 120, 70),
		how = "Repair ships at their repair points (leaks, hull, mast, helm, guns: Patch Planks / Sail Cloth + a Carpenter's Hammer) or with Repair Kits (stop the bar in the green: done at once, x1.5)",
		perks = {
			{ lv = 10, name = "Sturdy Patch", text = "Repairs +30%, 25% chance to keep the planks", bonus = { repairMult = 0.3, plankSave = 0.25 } },
			{ lv = 30, name = "Emergency Repair", text = "Skill (Basic set / ship card): patch 45% of the hull and plug every leak at once" },
			{ lv = 50, name = "Reinforced Hull", text = "Ships you sail have +20% hull HP", bonus = { shipHp = 0.2 } },
		},
	},
	Navigator = {
		name = "Navigator", icon = "compass", color = Color3.fromRGB(150, 110, 230),
		how = "Sail a ship from the helm (moving). Riding a sea current with the flow trains faster",
		perks = {
			{ lv = 10, name = "Wind Reader", text = "Up to +15% speed running with the wind, and you see sea currents round your ship", bonus = { windReader = 0.15 } },
			{ lv = 30, name = "Storm Sense", text = "Warned of storms and whirlpools before you reach them; storms, whirlpools and sea currents on the map" },
			{ lv = 50, name = "Master Helmsman", text = "Weather hurts your ship 50% less + Hard Turn (skill: swing 90 degrees at once, breaks free of a whirlpool)", bonus = { weatherCut = 0.5 } },
		},
	},
	Cook = {
		name = "Cook", icon = "meat_m", color = Color3.fromRGB(240, 150, 60),
		how = "Cook at any campfire (press T there). Better timing = tastier food",
		perks = {
			{ lv = 10, name = "Good Seasoning", text = "Food and drinks heal you +30%. Unlocks M recipes", bonus = { foodMult = 0.3 } },
			{ lv = 30, name = "Combat Cuisine", text = "Unlocks L recipes + the Pepper Skewer (damage buff)" },
			{ lv = 50, name = "Leviathan Feast", text = "Unlocks the Leviathan Feast: a buff for the whole party" },
		},
	},
	Doctor = {
		name = "Doctor", icon = "medkit", color = Color3.fromRGB(230, 90, 170),
		how = "Heal others (Bandages, healing skills) and revive downed players",
		perks = {
			{ lv = 10, name = "Steady Hands", text = "Your heals +20%, healing items ready 25% sooner", bonus = { healMult = 0.2, itemCdCut = 0.25 } },
			{ lv = 30, name = "Adrenaline Revive", text = "Revive 2x faster; they stand up with +20% HP and +50% DEF for 8 s", bonus = { reviveHp = 0.2 } },
			{ lv = 50, name = "Miracle Mist", text = "Skill (Basic set): a mist that heals your party within 35 studs 40% HP" },
		},
	},
	Gunner = {
		name = "Gunner", icon = "gunpowder", color = Color3.fromRGB(110, 170, 230),
		how = "Hit enemy ships with your cannons (fire from the helm). F in the green while reloading = perfect reload",
		perks = {
			{ lv = 10, name = "Quick Loader", text = "Cannons reload 25% faster", bonus = { reloadCut = 0.25 } },
			{ lv = 30, name = "Chain & Bomb Shot", text = "Z at the helm picks Chain Shot (slows ships) or Bomb Shot (wide blast)" },
			{ lv = 50, name = "Full Broadside", text = "C at the helm: every gun fires at once, even while reloading, x1.3" },
		},
	},
}

-- Timing Bar (Mastery v2 M1, shared by every field): green = perfect, yellow = good, the rest = plain
M.Timing = {
	Sweep = 0.75, -- seconds for the needle to cross the bar once (it goes back and forth)
	GreenMin = 0.08, -- green width at Lv 1 (fraction of the bar) ...
	GreenMax = 0.22, -- ... and at Lv Max
	Yellow = 0.12, -- extra width on each side of the green
	Timeout = 6, -- no press = plain result
	Lag = 0.9, -- the client's stop time may be this much older than the server's clock (ping + frame; a sanity check, not anti-cheat)
}

function M.GreenWidth(level)
	local t = math.clamp((level - 1) / (M.Max - 1), 0, 1)
	return M.Timing.GreenMin + (M.Timing.GreenMax - M.Timing.GreenMin) * t
end

-- needle position 0..1 after `t` seconds (ping-pong)
function M.Needle(t)
	local x = (t / M.Timing.Sweep) % 2
	return x <= 1 and x or 2 - x
end

-- Gunner tools (Mastery v2 M3, docs/Plan-Mastery-v2.md sec 3), all at the helm of your own ship (ShipService):
-- ACTIVE RELOAD: after a volley the reload bar shows a green (+ yellow) zone, F / FIRE once while the fill passes it:
--   green = the guns that fired are ready now, yellow = the rest of their reload is halved, else nothing (one try).
-- SHOTS (Z cycles, ship attr Shot): Chain / Bomb cost Gunpowder per VOLLEY (not per gun); out of powder = Round.
-- BROADSIDE (C): every gun that bears fires, reloading or not, damage x Mult; cooldown per player.
M.Gunner = {
	Reload = {
		CenterMin = 0.35, -- where the green zone's middle may sit along the reload bar (fraction of the bar)
		CenterMax = 0.75,
		Yellow = 0.1, -- extra on each side of the green
	},
	ShotOrder = { "Round", "Chain", "Bomb" },
	Shots = {
		Round = { name = "Round Shot", lv = 1, dmg = 1 },
		-- Ships v3 N2 (0.1.264): flies high and shreds the rigging (Rig x3, hull x0.3: Shared/Modules/ShipDamage); the
		-- sails stay torn until repaired (no more timed slow)
		Chain = { name = "Chain Shot", fx = "chain", lv = 30, dmg = 1, powder = 1,
			text = "Shreds the rigging: sails x3 damage (the ship slows down to 30% until repaired), hull x0.3" },
		Bomb = { name = "Bomb Shot", fx = "bomb", lv = 30, dmg = 1, splash = 2.2, crew = 1.6, powder = 1,
			text = "Bursts wide: hits a bigger area and deck crew take +60%" },
	},
	Broadside = { lv = 50, mult = 1.3, cooldown = 45 },
}

-- XP gains per action (MasteryService): per HP repaired / healed, per second at the helm, per cannon hit, per meal
M.Gain = {
	RepairPerHp = 0.12, -- Shipwright: 100 hull HP repaired = 12 XP
	HelmPerSec = 1, -- Navigator: per second sailing at the helm (MinSpeed studs/s or faster)
	HelmMinSpeed = 6,
	CurrentPerSec = 1, -- Navigator: extra per second at the helm while riding a current with the flow (M5)
	StormPerSec = 2, -- Navigator: extra per second at the helm inside a storm (M6)
	StormSurvive = 25, -- ... sailing out of a storm you spent 20+ s in
	WhirlEscape = 20, -- ... breaking out of a whirlpool's pull after being deep in it
	FoodUse = 2, -- Cook: eating one food / drink item (Mastery v2: cooking is the main way)
	Feast = 14, -- Cook: a party food buff (Hearty Meal)
	HealPerHp = 0.1, -- Doctor: per HP healed on others
	Cure = 6, -- Doctor (N1 0.1.263): per status cured on someone else with an Antidote
	SelfHealK = 0.25, -- healing yourself counts a quarter
	Revive = 40, -- Doctor: a revive
	CannonHit = 3, -- Gunner: per ball that hits a hostile ship
	CannonPerDmg = 0.04,
	RigHitK = 1.5, -- Ships v3 N2: rigging damage gives x1.5 the XP of the same hull damage
	GunKnock = 40, -- ... knocking out an enemy gun
	HelmKnock = 60, -- ... shooting an enemy helm away
	MusketHit = 1.5, -- ... a musket shot that lands on an island (owner, 8 Dec: muskets train Gunner too)
	ReloadPerfect = 5, -- Gunner: active reload in the green
	ReloadGood = 2, -- ... in the yellow
}

-- R3 Station Assignment (0.1.51-remake, Plan-Remake sec 4.4): the captain gives each player aboard (party members
-- and the captain) one post. A post helps the WHOLE ship while its holder stands aboard alive, scaled by that
-- player's Mastery level in the post's field, and trains that field while the ship sails (ShipService stationTick).
M.Stations = {
	Order = { "Navigator", "Gunner", "Shipwright", "Cook" },
	Navigator = { name = "Navigator", text = "Top speed +%d%%", pct = true, base = 0.05, per = 0.002 }, -- +15% at Lv 50
	Gunner = { name = "Master Gunner", text = "Reload -%d%%", pct = true, base = 0.05, per = 0.003 }, -- -20% at Lv 50
	Shipwright = { name = "Carpenter", text = "Patches the hull %.2f%%/s", pct = false, base = 0.1, per = 0.004 }, -- 0.3%/s
	Cook = { name = "Ship's Cook", text = "Morale +%.2f/s", pct = false, base = 0.05, per = 0.004 }, -- +0.25/s
	XpPerSec = 0.5, -- Mastery XP per second at your post while the ship moves at MinSpeed or faster
	MinSpeed = 6,
}

-- what a post does at a Mastery level (Navigator / Gunner as a share, Shipwright = % of max hull HP per s, Cook = morale/s)
function M.StationPower(field, lv)
	local st = M.Stations[field]
	return st and (st.base + st.per * math.clamp(lv or 1, 1, M.Max)) or 0
end

function M.StationText(field, lv)
	local st = M.Stations[field]
	local v = M.StationPower(field, lv)
	return st and string.format(st.text, st.pct and math.floor(v * 100 + 0.5) or v) or ""
end

-- XP for the next level
function M.ToNext(level)
	return math.floor(30 + level * 18 + level * level * 0.6)
end

-- Mastery v2 M4: Shipwright timed repairs (Patch Planks / Repair Kit through the Timing Bar), quality 1..3 -> x mult;
-- green also pumps every drop of water out of the hull. A plain Use (no bar) = quality 1.
M.Repair = { Mult = { 1, 1.2, 1.5 }, FloodCut = { 0.3, 0.5, 1 } } -- FloodCut = share of the water pumped out
-- Adrenaline Revive (Doctor Lv 30): your revive hold is this much shorter, and they get this armor buff
M.Revive = { lv = 30, HoldK = 0.5, Buff = { def = 0.5 }, Seconds = 8 }

-- Mastery skills (M4): class "Mastery", merged into Classes.SkillById, shown at the end of the BASIC set once the
-- field reaches `lv` (SkillSets). Never learned with skill points; they always cast at skill level 1.
M.Skills = {
	{ id = "EmergencyRepair", name = "Emergency Repair", mastery = "Shipwright", lv = 30, kind = "ShipRepair", sp = 25,
		cd = 150, power = 0.45, plug = true, maxLevel = 1, fx = "Repair", desc = "Patch 45% of the ship you stand on and plug every leak." },
	{ id = "MiracleMist", name = "Miracle Mist", mastery = "Doctor", lv = 50, kind = "PartyHeal", sp = 30, cd = 90,
		radius = 35, pct = 0.4, cleanse = true, statusImmune = 10, maxLevel = 1, fx = "Heal", desc = "A healing mist: your party within 35 studs gets 40% of their HP back, loses every Burn / Poison / Bleed / Blind and is immune to them for 10 s." },
	-- M6: cast at the helm (ship card button, or the Basic set off the helm keys); ShipService.HardTurn
	{ id = "HardTurn", name = "Hard Turn", mastery = "Navigator", lv = 50, kind = "ShipTurn", sp = 10, cd = 25,
		maxLevel = 1, fx = "None", desc = "At the helm: swing the ship 90 degrees toward the side you steer (A / D). With no rudder inside a storm or whirlpool it turns you away from the middle, and breaks free of whirlpool pull for 4 s." },
}
for _, s in ipairs(M.Skills) do
	s.class = "Mastery"
end

function M.Level(profile, field)
	local m = profile and profile.mastery and profile.mastery[field]
	return (m and m.lv) or 1
end

-- summed perk bonuses of every unlocked tier
function M.Bonus(profile)
	local out = {}
	for _, id in ipairs(M.Order) do
		local lv = M.Level(profile, id)
		for _, perk in ipairs(M.Fields[id].perks) do
			if lv >= perk.lv then
				for k, v in pairs(perk.bonus or {}) do
					out[k] = (out[k] or 0) + v
				end
			end
		end
	end
	return out
end

return M
