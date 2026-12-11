-- Cursed Fruits ("<Word> <Word> no Mi"). Original names and designs.
-- A fruit is a power layer on top of your class: eat one, then grow its Fruit Mastery (Lv1-100) by using its skills.
-- Skills unlock at Mastery 1 / 10 / 25 / 50. Damage scales with the better of your ATK and MATK, so every class can use any fruit.
-- Fruit users cannot swim. Marine attacks in PvP can apply Seastone, which shuts fruit powers off for a few seconds.
-- Skills use the normal skill format (see Config/Classes); extra fields: hits = multi-hit count, Dash kind = dash forward.
local BounceCfg = require(script.Parent.Bounce) -- 0.1.366: Bounce v2 names + numbers
local F = {}

F.List = {
	{
		id = "Bounce", name = "Bounce Bounce no Mi", line = "Body", rarity = "Secret", weight = 2,
		stats = { "VIT", "MAR" }, -- v0.25.69: main / second stat bonus, grows with Fruit Mastery (F.StatBonus)
		color = Color3.fromRGB(175, 70, 215), swirl = Color3.fromRGB(255, 120, 190), icon = "🍇", -- v0.25.33: purple, pink inside
		desc = "Your body turns to rubber: stretch, bounce, and shrug off blunt hits.",
		-- v0.25.65 (owner, docs/Plan-Fruits-v2.md): Rubber Hide reflects gunshots (CombatService fruitBody), Slingshot
		-- Launch = hold RMB to aim + hold LMB to grab, release to fling yourself
		passive = { defPct = 0.15, maxHpPct = 0.1 }, passiveText = "Rubber Hide: bullets bounce back at the shooter • Bounce Rocket: with the fruit in hand, hold left or right mouse to wind up, let go to rocket forward • Slingshot Launch: hold right mouse to aim, hold left mouse to grab, let go to fling yourself (or hold U) • +15% DEF, +10% Max HP",
		skills = {
			-- 0.1.366-remake (owner 11 Dec 2026, Bounce v2): exactly 5 moves + the Gear wheel. Names come from Config/Bounce
			-- (B.Names: one table for a rename); `pumped` = the Gear 2 version, Config/Bounce Gear3 = the giant version.
			-- Every move stretches the REAL limb (Controllers/LimbRig): no separate fake arm.
			{ id = "F_StretchPistol", name = BounceCfg.Names.Pistol, kind = "Ranged", sp = 10, cd = 3, range = 32, width = 4, mult = 2.3, travel = 0.16, charge = true, anim = "Bounce_Pistol", chargeAnim = "Bounce_Wind",
				pumped = { line = 4.5, range = 40, travel = 0.06 }, mastery = 1, fx = "None", desc = "Hold to wind the arm back, release: your real arm stretches out into a straight punch at mid-long range." },
			{ id = "F_BounceGatling", name = BounceCfg.Names.Gatling, kind = "Melee", sp = 18, cd = 6, range = 14, width = 9, mult = 0.5, hold = { tick = 0.15, sp = 2, max = 4, dmg = 0.8, fxEvery = 0.3 },
				pumped = { hold = { tick = 0.075, sp = 1.2, max = 4, dmg = 0.8, fxEvery = 0.15 } }, anim = "Bounce_Gatling", mastery = 10, fx = "None", desc = "Hold: a storm of stretching punches in front of you until you let go or run out of SP (up to 4 s). Gear 2 punches twice as fast." },
			{ id = "F_RecoilCannon", name = BounceCfg.Names.Bazooka, kind = "Ranged", sp = 24, cd = 9, range = 24, mult = 3.2, charge = true, anim = "Bounce_Cannon", chargeAnim = "Bounce_WindBoth", splash = 8, knockDist = 26, knockPower = 3,
				pumped = { splash = 12, knockDist = 34, rush = true }, mastery = 30, fx = "None", desc = "Hold to stretch both arms far back, release: a double palm strike that sends enemies flying. Gear 2: you rush the enemy in front first." },
			-- replaces Balloon Body (its Mastery 35 slot; FruitService migrates the old save keys); the balloon is Gear 3's passive now
			{ id = "F_BounceAxe", name = BounceCfg.Names.Axe, kind = "Melee", sp = 22, cd = 10, range = 26, width = 5, height = 14, mult = 3.0, stun = 0.5, knockDist = 5, knockPower = 2, anim = "Bounce_Axe",
				mastery = 35, fx = "None", desc = "Stretch one leg high into the sky, then slam it down: a long, narrow strike along a line in front of you." },
			{ id = "F_GearUp", name = BounceCfg.Names.Gear2, kind = "Buff", sp = 35, cd = 45, duration = 18, buff = { speedPct = BounceCfg.Gear2.Speed }, anim = "Bounce_Gear2", mastery = 50, fx = "None", forms = {
				-- 0.1.85 (owner: Bounce forms are picked on a wheel, hold the key, and may be called Gear). Tap = Gear 2.
				-- 0.1.366: Gear 3 = inflate (Config/Bounce Gear3): a balloon body for Seconds s, the next move goes giant
				Gear3 = { name = BounceCfg.Names.Gear3, form = "Gear3", buffId = "F_Gear3", anim = "Bounce_Inflate", mastery = 75, sp = 45, cd = 60, duration = BounceCfg.Gear3.Seconds, buff = { def = BounceCfg.Gear3.Def },
					desc = "Blow air into your body: you puff up like a balloon (DEF up, blunt blows and bullets bounce back). Your next move pushes all that air into the limb: a GIANT version, then you deflate." },
				Gear4 = { name = BounceCfg.Names.Gear4, form = "Gear4", buffId = "F_Gear4", mastery = 100, questLock = true, -- 0.1.253 (owner): locked until its unlock quest exists
					 sp = 60, cd = 90, duration = 15, buff = { atk = 0.45, def = 0.35, aspd = 0.15 }, desc = "Harden your rubber skin and bounce on the spot: hits harder and faster and shrugs blows off." },
				-- 0.1.253 (owner): Gear 5 shows on the wheel, locked; its moves come with the unlock quest (never castable yet)
				Gear5 = { name = BounceCfg.Names.Gear5, form = "Gear5", mastery = 100, questLock = true, desc = "Unlocks with a quest (coming later)." },
			}, desc = "Pump your blood: your skin flushes pink and steams. Move speed +40%, every Bounce move starts 30% sooner and cools down 30% faster. Hold the key for the Gear wheel." },
			{ id = "F_BounceRifle", name = BounceCfg.Names.Rifle, kind = "Ranged", sp = 26, cd = 11, range = 48, width = 5, line = 2.5, pierce = true, mult = 3.2, travel = 0.24, charge = true, anim = "Bounce_Pistol", chargeAnim = "Bounce_Wind",
				pumped = { range = 62, travel = 0.08 }, mastery = 75, fx = "None", desc = "Hold to twist the arm round and round, release: it spins out like a drill in a spiral of wind, piercing everyone in a long line." },
		},
	},
	{
		id = "Blaze", name = "Blaze Blaze no Mi", line = "Element", rarity = "Mythic", weight = 6,
		stats = { "FRU", "MAR" }, -- v0.25.69: main / second stat bonus, grows with Fruit Mastery (F.StatBonus)
		color = Color3.fromRGB(255, 110, 40), swirl = Color3.fromRGB(255, 220, 80), icon = "🔥",
		desc = "Become fire itself. Attacks often pass right through you.",
		passive = { flee = 25, atkPct = 0.05 }, passiveText = "Flame Body ({Element}): monsters without Toki pass right through you • Blaze Flight: hold Space • +25 FLEE, +5% ATK",
		skills = {
			{ id = "F_FireFist", name = "Blaze Fist", kind = "Ranged", sp = 14, cd = 4, range = 55, width = 9, fade = 10, mult = 2.6, charge = true, anim = "Blaze_Fist", chargeAnim = "Blaze_Wind", mastery = 1, fx = "Firebird", desc = "Hold: the arm bursts into flame. Release: a giant fist of fire." },
			{ id = "F_FlamePillar", name = "Flame Twister", kind = "GroundAoE", sp = 22, cd = 8, range = 45, radius = 14, mult = 0.6, ticks = 5, tickEvery = 0.35, anim = "Blaze_Twister", mastery = 10, fx = "Tornado", desc = "A twister of fire spins up from the ground, burning again and again." },
			{ id = "F_Emberflies", name = "Emberflies", kind = "GroundAoE", sp = 18, cd = 9, range = 40, radius = 12, mult = 0.7, ticks = 4, tickEvery = 0.18, delay = 1.0, anim = "Blaze_Ember", mastery = 30, fx = "None", desc = "Green sparks drift onto your foes, then burst into fire, hit after hit." },
			-- v0.25.77 (owner): both arms up, a giant fireball grows (hold), then hurled the way you aim; bursts into a sea of fire
			{ id = "F_Inferno", name = "Inferno", kind = "Ranged", sp = 40, cd = 20, range = 50, mult = 2.4, splash = 18, travel = 0.4, charge = true, anim = "Blaze_BallThrow", chargeAnim = "Blaze_BallCharge", mastery = 50, fx = "None", desc = "Hold: a giant fireball grows over your head. Release: hurl it, and it bursts into a sea of fire." },
			-- 0.1.244 F6 Mastery 75 (Plan-Fruits-v3 2.3): a long strip of burning ash rains down toward the spot
			{ id = "F_CinderRain", name = "Cinder Rain", kind = "GroundAoE", sp = 34, cd = 16, range = 45, radius = 6, strip = 30, mult = 0.5, ticks = 6, tickEvery = 0.3, delay = 0.45, anim = "Blaze_Ember", mastery = 75, fx = "None", desc = "Point at a spot: a long strip of burning ash rains down across it, setting everyone under it alight." },
		},
	},
	{
		id = "Haze", name = "Haze Haze no Mi", line = "Element", rarity = "Legendary", weight = 12,
		stats = { "FRU", "END" }, -- v0.25.69: main / second stat bonus, grows with Fruit Mastery (F.StatBonus)
		color = Color3.fromRGB(200, 205, 215), swirl = Color3.fromRGB(120, 125, 140), icon = "💨",
		desc = "Become smoke. Choke, blind and slip away.",
		passive = { flee = 25 }, passiveText = "Smoke Body ({Element}): monsters without Toki pass right through you • Smoke Flight: hold Space in the air • +25 FLEE",
		skills = {
			{ id = "F_SmokeFist", name = "Smoke Fist", kind = "Ranged", sp = 12, cd = 4, range = 44, mult = 2.4, charge = true, anim = "Blaze_Fist", chargeAnim = "Blaze_Wind", mastery = 1, fx = "Smoke", desc = "Hold to gather smoke in your fist, release: a heavy fist of smoke." },
			{ id = "F_SmokeScreen", name = "Smoke Screen", kind = "GroundAoE", sp = 20, cd = 9, range = 40, radius = 16, mult = 1.5, smoke = 6, delay = 0.3, anim = "Blaze_Fist", mastery = 10, fx = "None", desc = "Punch a fist of smoke at the spot you pick: it bursts into a choking cloud: for 6 s monsters inside it miss half their blows." },
			{ id = "F_SmokeGrip", name = "Smoke Grip", kind = "Ranged", sp = 16, cd = 7, range = 36, mult = 2.0, pull = true, anim = "Haze_Grip", mastery = 30, fx = "Smoke", desc = "A long arm of smoke coils around the enemy and drags it to you." },
			{ id = "F_WhiteOut", name = "White Out", kind = "AoE", sp = 38, cd = 20, radius = 18, mult = 0.55, ticks = 6, tickEvery = 0.4, vanish = 2.6, anim = "Haze_Vanish", mastery = 50, fx = "Tornado", desc = "You vanish into a whirling tornado of smoke: nothing can hit you while it spins." },
			-- 0.1.244 F6 Mastery 75: a ring of smoke closes round the spot; enemies caught inside cannot leave (bounce off the wall)
			{ id = "F_SmokeCage", name = "Smoke Cage", kind = "GroundAoE", sp = 30, cd = 18, range = 40, radius = 12, mult = 0.9, cage = 3, delay = 0.35, anim = "Haze_Grip", mastery = 75, fx = "None", desc = "A wall of smoke closes in a ring around the spot: everyone caught inside is trapped for 3 s and bounces off the wall." },
		},
	},
	{
		-- v0.25.65 (owner): renamed; id stays "Ward" (saves)
		id = "Ward", name = "Shield Shield no Mi", line = "Body", rarity = "Epic", weight = 20,
		stats = { "VIT", "WIL" }, -- v0.25.69: main / second stat bonus, grows with Fruit Mastery (F.StatBonus)
		color = Color3.fromRGB(120, 220, 255), swirl = Color3.fromRGB(230, 250, 255), icon = "🛡️",
		desc = "Create unbreakable barriers to shield your crew.",
		passive = { defPct = 0.12 }, passiveText = "Barrier Steps: jump and keep holding Space to build stairs of barrier under your feet • +12% DEF",
		skills = {
			{ id = "F_BarrierBash", name = "Ward Pistol", kind = "Ranged", sp = 10, cd = 3, range = 30, mult = 2.4, splash = 6, travel = 0.3, firstHit = true, charge = true, knockDist = 12, knockPower = 2.2, anim = "Blaze_Fist", chargeAnim = "Blaze_Wind", mastery = 1, fx = "None", desc = "Hold: a ball of barrier forms round your fist. Let go and punch it out: it bursts on the first enemy it meets (or where it stops), throwing everyone near it back." },
			-- v0.25.79 Channel skills (owner): HOLD the key = the barrier stands and SP drains each second; let go (or run out of
			-- SP / time) = it bursts outward. Auto / a tap holds it for TapHold seconds.
			{ id = "F_BarrierWall", name = "Barrier Wall", kind = "Channel", shape = "Wall", sp = 8, spPerSec = 7, maxHold = 6, cd = 10, mult = 1.8, pushRadius = 9, anim = "Shield_Hold", releaseAnim = "Bounce_Cannon", mastery = 10, fx = "None", desc = "Hold: a wall of barrier in front of you blocks every blow from that side (SP drains). Let go: it slams forward and knocks enemies back." },
			{ id = "F_GlassStairs", name = "Glass Stairway", kind = "Stairs", sp = 6, spPerStep = 1.5, cd = 12, maxSteps = 120, maxHold = 40, mult = 1.4, mastery = 30, fx = "None", desc = "Hold and drag the pointer: barrier steps build out wherever you drag (up into the sky, over the sea) for as long as your SP lasts. Steps that burst out under or into enemies hurt them. Anyone can walk on them for a while." },
			{ id = "F_BarrierDome", name = "Barrier Dome", kind = "Channel", shape = "Dome", radius = 14, sp = 12, spPerSec = 10, maxHold = 8, cd = 25, mult = 0.8, anim = "Shield_DomeHold", releaseAnim = "Skill_PowerUp", mastery = 50, fx = "None", desc = "Hold: a glass dome closes over you and your crew; nothing outside can hit anyone inside (SP drains). Let go: it bursts outward." },
			-- 0.1.244 F6 Mastery 75: a clear barrier spear flies straight through everyone in line, a small barrier wall stays where it stops
			{ id = "F_PrismLance", name = "Prism Lance", kind = "Ranged", sp = 28, cd = 14, range = 40, mult = 2.6, line = 4, pierce = true, travel = 0.3, wall = 6, anim = "Bounce_Cannon", mastery = 75, fx = "None", desc = "Hurl a lance of clear barrier: it pierces everyone in a line and leaves a small barrier wall where it stops (6 s)." },
		},
	},
	{
		id = "Split", name = "Split Split no Mi", line = "Body", rarity = "Epic", weight = 25,
		stats = { "MAR", "END" }, -- v0.25.69: main / second stat bonus, grows with Fruit Mastery (F.StatBonus)
		color = Color3.fromRGB(110, 200, 120), swirl = Color3.fromRGB(240, 240, 120), icon = "✂️",
		desc = "Split your body into pieces. Blades pass between them.",
		passive = { flee = 12, maxHpPct = 0.05 }, passiveText = "Split Body: blades, claws and axes pass between your pieces • +12 FLEE, +5% Max HP",
		skills = {
			{ id = "F_SplitCannon", name = "Rocket Forearm", kind = "Ranged", sp = 10, cd = 3, range = 40, mult = 2.2, travel = 0.25, charge = true, anim = "Bounce_Pistol", chargeAnim = "Bounce_Wind", mastery = 1, fx = "None", desc = "Hold to wind up, release: your forearm flies off and punches across the field." },
			{ id = "F_ChopRush", name = "Phantom Hand", kind = "Melee", dtype = "Pierce", sp = 16, cd = 6, range = 16, mult = 0.75, hits = 4, hitEvery = 0.18, anim = "Haze_Grip", mastery = 10, fx = "None", desc = "Your hand flies off behind you and swoops back to stab, again and again." },
			{ id = "F_SplitRunner", name = "Split Runner", kind = "Dash", sp = 18, cd = 9, range = 26, mult = 1.9, mastery = 30, fx = "None", desc = "Your legs spin off as a wheel and run down everything in the way." },
			{ id = "F_SplitFestival", name = "Scatter Storm", kind = "AoE", sp = 34, cd = 18, radius = 16, mult = 0.45, ticks = 7, tickEvery = 0.3, mastery = 50, fx = "None", desc = "Every piece of you whirls around in a wild circle, hitting over and over." },
			-- 0.1.244 F6 Mastery 75: the hand flies off, grabs, lifts the enemy into the sky and slams it down
			{ id = "F_SkyHurl", name = "Sky Hurl", kind = "Melee", sp = 30, cd = 16, range = 30, mult = 1.5, hits = 2, hitEvery = 0.95, hurl = 16, anim = "Haze_Grip", mastery = 75, fx = "None", desc = "Your hand flies off, grabs the enemy, lifts it high into the sky and slams it into the ground (bosses are too heavy to lift)." },
		},
	},
	{
		id = "Slick", name = "Slick Slick no Mi", line = "Body", rarity = "Rare", weight = 35,
		stats = { "END", "WIL" }, -- v0.25.69: main / second stat bonus, grows with Fruit Mastery (F.StatBonus)
		color = Color3.fromRGB(255, 225, 120), swirl = Color3.fromRGB(255, 255, 220), icon = "✨",
		desc = "Your skin turns slippery: attacks slide right off.",
		passive = { flee = 15 }, passiveText = "Slick Skate: jump and keep Space held to skate on a streak of oil (faster on Oil Slick) • +15 FLEE",
		skills = {
			-- v0.25.84 phase 7 (docs/Plan-Fruits-v2.md): a longer charge also slides further (CombatService: range x 0.7..1.3)
			{ id = "F_SlickSlide", name = "Slick Slide", kind = "Dash", sp = 10, cd = 5, range = 22, mult = 1.5, charge = true, anim = "Slick_SlidePunch", chargeAnim = "Slick_Crouch", mastery = 1, fx = "None", desc = "Hold to crouch down like a sprinter, release: slide forward on a streak of oil into a punch. The longer you hold, the further and harder." },
			{ id = "F_SlipAway", name = "Slip Away", kind = "Buff", sp = 18, cd = 25, duration = 12, buff = { flee = 45 }, mastery = 10, fx = "None", desc = "Your whole body turns glossy with oil: blunt blows (fists, clubs, bites) slide right off you, and FLEE goes way up. Blades, bullets and bosses still hit." },
			{ id = "F_SlickSpin", name = "Slick Spin", kind = "AoE", sp = 18, cd = 8, radius = 11, mult = 0.42, ticks = 8, tickEvery = 0.1, knockDist = 10, knockPower = 2, anim = "Slick_Spin", mastery = 30, fx = "None", desc = "Drop into a handstand and spin on a ring of oil: 8 fast kicks on everything around you, the last one sends them sliding away." },
			{ id = "F_OilSlick", name = "Oil Slick", kind = "GroundAoE", sp = 26, cd = 12, range = 40, radius = 15, mult = 1.9, delay = 0.3, oil = 7, anim = "Slick_Pour", mastery = 50, fx = "None", desc = "Fling a wave of oil at the ground: the spot turns glossy for a while. Monsters on it are slowed and slip on their own blows." },
			-- 0.1.244 F6 Mastery 75: slide into an enemy and ricochet on to the next, up to 5 in a row
			{ id = "F_RicochetSlide", name = "Ricochet Slide", kind = "Dash", sp = 28, cd = 14, range = 24, mult = 1.3, chain = 5, chainRange = 20, anim = "Slick_SlidePunch", mastery = 75, fx = "None", desc = "Slide into an enemy and ricochet off it into the next one, up to 5 in a row." },
		},
	},
}

-- v0.25.69 (owner): every fruit adds to two attributes (the Bonus column of Stats), the main one up to +Main and the
-- second up to +Second: +1 per MainPer / SecondPer levels of Fruit Mastery (rounded up, so Mastery 1 already gives +1).
-- Damage still scales with max(ATK, MATK): the bonus only makes a fruit that suits your build stronger.
F.StatBonus = { Main = 10, MainPer = 10, Second = 5, SecondPer = 20 }
function F.StatsFor(fruitId, mastery)
	local f = F.ById[fruitId or ""]
	local out = {}
	if not f or not f.stats then
		return out
	end
	local m = math.max(0, mastery or 0)
	local B = F.StatBonus
	out[f.stats[1]] = math.min(B.Main, math.ceil(m / B.MainPer))
	out[f.stats[2]] = (out[f.stats[2]] or 0) + math.min(B.Second, math.ceil(m / B.SecondPer))
	return out
end

-- 0.1.220 Fruits v3 F1 (docs/Plan-Fruits-v3.md): every fruit belongs to a line. Code uses the ids Body / Element /
-- Beast; the names players see live ONLY here (owner, 8 Dec: "the names from the story"). These three are One Piece
-- words, waiting on the owner's IP exception: a rename is this one table.
F.LineNames = { Body = "Paramecia", Element = "Logia", Beast = "Zoan" }
-- what each line does (shown on the fruit's card), its damage type for the fruit's skills (a skill's own dtype wins)
F.Lines = {
	Body = { trait = "the body resists one kind of blow (monsters and players)", weakness = "takes +10% Element damage", dtype = "Blunt" },
	Element = { trait = "blows pass through the body: always from monsters without Toki, by chance from players", weakness = "Seastone, Toki, and the sea", dtype = "Element" },
	Beast = { trait = "turns into a beast", weakness = "no weapons in full beast form", dtype = "Blunt" },
}
-- per fruit: the damage type of its skills when it differs from the line's (Split cuts)
F.FruitDtype = { Split = "Slash" }
-- Body fruits: the player blow types their body shrugs off in PvP (by the Willpower chance below). Bounce: shots
-- always, blunt only puffed up (Balloon Body); Slick: blunt during Slip Away; the Shield wall blocks from the front.
F.BodyGuard = {
	Bounce = { Pierce = true, BluntBuff = "F_Gear3" }, -- 0.1.366: the balloon body is Gear 3 now
	Split = { Slash = true },
	Slick = { BluntBuff = "F_SlipAway" },
}
F.LineWeakness = { Body = { Element = 0.10 } } -- extra damage a line takes from that type

-- Willpower against fruit powers (owner OK 8 Dec). d = victim's WIL - the fruit user's FRU (TOTAL stats).
--   damage: fruit skill damage cut by min(DmgMax, d x DmgPer) when d > 0
--   control (pull / knock / slow / stun / smoke): time and distance x (1 - min(CCMax, d x CCPer)); d >= Immune = none
--   Element body in PvP: chance a player's blow passes through = clamp((FRU victim - WIL attacker) x BodyPer, 0, BodyMax)
--     (0 when the attacker has Armament Toki or a Seastone weapon, or the victim stands in the sea)
--   bosses always shrug off half of a fruit's control (BossCC)
F.Will = { DmgPer = 0.006, DmgMax = 0.30, CCPer = 0.012, CCMax = 0.60, Immune = 60, BodyPer = 0.008, BodyMax = 0.40, BossCC = 0.5, ShowAt = 0.10 }
function F.WillDamageCut(wil, fru)
	local d = (wil or 0) - (fru or 0)
	return d > 0 and math.min(F.Will.DmgMax, d * F.Will.DmgPer) or 0
end
-- 1 = full control, 0 = unmoved
function F.WillControl(wil, fru)
	local d = (wil or 0) - (fru or 0)
	if d >= F.Will.Immune then
		return 0
	end
	return d > 0 and 1 - math.min(F.Will.CCMax, d * F.Will.CCPer) or 1
end
function F.BodyChance(victimFru, attackerWil)
	return math.clamp(((victimFru or 0) - (attackerWil or 0)) * F.Will.BodyPer, 0, F.Will.BodyMax)
end

F.ById = {}
for _, f in ipairs(F.List) do
	F.ById[f.id] = f
	f.line = f.line or "Body"
	f.lineName = F.LineNames[f.line] or f.line
	f.passiveText = f.passiveText:gsub("{(%a+)}", function(k)
		return F.LineNames[k] or k
	end)
	if f.stats then
		f.passiveText = f.passiveText .. " • +" .. f.stats[1] .. " / +" .. f.stats[2] .. " (grow with Mastery, up to +" .. F.StatBonus.Main .. " / +" .. F.StatBonus.Second .. ")"
	end
	for _, s in ipairs(f.skills) do
		s.fruit = f.id
		s.class = "Fruit"
		s.dtype = s.dtype or F.FruitDtype[f.id] or (F.Lines[f.line] and F.Lines[f.line].dtype) or "Element"
		s.maxLevel = 1
	end
end

-- Mastery: EXP needed for the next level = Base + PerLevel * level.
-- 0.1.221 Fruits v3 F2 (owner OK 8 Dec): EXP only from skills that LAND: ExpPerHit per target, at most HitsPerCast
-- targets per cast; a kill with a fruit skill = ExpPerKill; bosses and players x BossMult / PvPMult; a monster
-- LowMobGap+ levels under you gives LowMobMult. Casting into the air gives nothing. Unlocks: skills at their own
-- `mastery` (1 / 10 / 30 / 50, Bounce Balloon 35), the Space passive (flight, barrier steps, skate, slingshot) at
-- SpaceAt. Every fruit keeps its own Mastery (p.fruitShelf[id]): eat it again later and carry on.
F.Mastery = { Max = 100, ExpPerHit = 1, HitsPerCast = 3, ExpPerKill = 6, BossMult = 2, PvPMult = 2, LowMobGap = 10, LowMobMult = 0.25,
	Base = 20, PerLevel = 4, DamagePerLevel = 0.01, SpaceAt = 20, SaveVersion = 4 } -- 4 = 0.1.366 Bounce v2 (Balloon -> Axe)

-- 0.1.222 Fruits v3 F2b (owner OK 8 Dec): Fruit Points buy the Skill Tree nodes of fruit skills (Config/SkillTree
-- makes 4-6 per skill like weapon skills). One point every Every levels of Fruit Mastery (20 at Mastery 100) and a
-- fruit's 5 skills need ~30, so each player picks which moves to grow. Points + nodes live in the fruit's own state
-- (p.fruit.spent, p.fruit.nodes[skillId]) and ride the shelf with it.
F.Points = { Every = 5 }
function F.FruitPoints(state)
	if not state then
		return 0
	end
	return math.max(0, math.floor((state.mastery or 0) / F.Points.Every) - (state.spent or 0))
end

function F.NeedFor(level)
	return F.Mastery.Base + F.Mastery.PerLevel * level
end

-- is this fruit skill (or "Space" = the Space passive) open for a fruit state { id, mastery, keep }? `keep` holds what
-- an older save had already unlocked (the 0.1.221 table moved skill 3 from 25 to 30 and Space from 1 to 20)
function F.SkillOpen(state, skill)
	if not state then
		return false
	end
	local id = type(skill) == "table" and skill.id or skill
	local need = type(skill) == "table" and (skill.mastery or 1) or (skill == "Space" and F.Mastery.SpaceAt or 1)
	return (state.mastery or 0) >= need or (type(state.keep) == "table" and state.keep[id] == true)
end
-- Mastery EXP for one landed fruit hit (target: "mob" / "boss" / "player"; gap = your level - the monster's)
function F.HitExp(kind, gap)
	local M = F.Mastery
	local e = M.ExpPerHit
	if kind == "boss" then
		e *= M.BossMult
	elseif kind == "player" then
		e *= M.PvPMult
	elseif (gap or 0) >= M.LowMobGap then
		e *= M.LowMobMult
	end
	return e
end

-- Drop chances (per event) and the natural fruit-tree spawn
F.Drops = {
	Ship = { [1] = 0.001, [2] = 0.003, [3] = 0.01 }, -- NPC ship sunk, by tier
	CaptainChest = 0.005,
	Boss = 0.02, -- (old MVP-only roll; 0.1.228 uses BossByLevel below)
	-- 0.1.228 Fruits v3 F4: every player with a share of the boss (GearSets.MinShare, the MVP always) rolls their own
	-- chance by the boss level: Lv < 30 = 1%, 30-49 = 2%, 50+ = 3%
	BossByLevel = { { below = 30, chance = 0.01 }, { below = 50, chance = 0.02 }, { chance = 0.03 } },
	TreeInterval = 60 * 60, -- 0.1.250 (owner 8 Dec: every 1 hour, was 45 min): a fruit appears on a hidden Fruit Spot (Config/FruitSpots) this often (per server)
	TreeLifetime = 15 * 60,
	WitherFor = 3 * 60, -- its last minutes it withers (darker, shrinks, its light sputters): about to vanish
	AnnounceRank = 5, -- Legendary and above are announced server-wide
}
-- 0.1.234 Fruits v3 F5a: Sea's Favor (docs/Plan-Fruits-v3.md sec 7). Everyone starts with it; the first fruit eaten
-- takes it away for good (p.seaFavor = false; old saves that held a fruit lost it already). While you have it: swim and
-- dive x SwimSpeed, breath x Breath, stamina refills x SwimStamina in the water, 1 Favor Point every PointEvery levels
-- (pays for the 2 Sea's Favor nodes of weapon skills, SkillTree FV1 / FV2), the Favor Talent cards.
F.Favor = { SwimSpeed = 1.2, Breath = 1.5, SwimStamina = 1.5, PointEvery = 10 }
function F.HasFavor(p)
	-- a fruit user (or anyone with a shelved fruit: ate one before) never has it, old save or not
	return type(p) == "table" and p.seaFavor ~= false and p.fruit == nil and not (type(p.fruitShelf) == "table" and next(p.fruitShelf) ~= nil)
end
function F.FavorPoints(p)
	if not F.HasFavor(p) then
		return 0
	end
	return math.max(0, math.floor((p.baseLevel or 1) / F.Favor.PointEvery) - (p.favorSpent or 0))
end

-- 0.1.228 F4: where a spot is, in words ({dir} = compass side of the island, {island} = its name / "an island to the
-- west" / "this island"), and the tavern keeper's lines around it (FruitService.Rumor)
F.SpotWords = {
	peak = "up on the highest rocks of {island}",
	tree = "under the roots of the tallest tree on {island}",
	shore = "on a lonely {dir} beach of {island}",
	den = "at the mouth of a beast's den on {island}",
	hollow = "inside a hollow stump on {island}",
}
F.SpotRumor = {
	"A sweet smell's been drifting from %s. Something strange is growing there.",
	"Gulls keep circling %s. A glowing fruit, if you ask me.",
	"A fisherman swears he saw a light %s last night. Hummed like a bee, he said.",
}
function F.BossChance(level)
	for _, b in ipairs(F.Drops.BossByLevel) do
		if not b.below or (level or 1) < b.below then
			return b.chance
		end
	end
	return 0
end

-- Slingshot Launch (Bounce passive, v0.25.66): hold right mouse to aim a spot, hold left mouse = both arms stretch out
-- and grab it, let go = fling yourself there (Controllers/Slingshot; server CombatService "Sling" checks it)
F.Channel = { TapHold = 2.5 } -- Channel skills cast from Auto Battle / a tap stand this long
-- Barrier Steps (Shield passive): one step under your feet each time you top out a jump with Space held, at most MaxSteps
-- before you touch the ground again; each fades after Life seconds
F.BarrierSteps = { MaxSteps = 14, Life = 3.5 }
-- v0.25.84 Slick Skate (Slick passive): jump and keep Space held; once you land you skate on a streak of oil, steered
-- with the move keys, until you let go (FruitFX skateLoop; others see it through the char attribute Skating).
-- Oil Slick zones (CombatService): monsters standing in one walk at OilSlow and miss OilSlip of their blows.
F.SlickSkate = { Speed = 34, OilSpeed = 46, Accel = 5, Turn = 4, HoldDelay = 0.3, OilSlow = 0.45, OilSlip = 0.4 }
-- v0.25.80 Glass Stairway (F_GlassStairs): one step every Run studs along the drag, each rising at most Rise; they last Life s
F.GlassStairs = { Run = 2.4, Rise = 1.3, Width = 5, Life = 12, Reach = 90 }
-- 0.1.212 Bounce Rocket (Bounce passive, owner): with the Fruit slot held, hold left or right mouse to wind up
-- (WindTime s for a full wind-up; shorter than MinHold = a tap, not a launch), let go to rocket forward where the
-- camera looks: MinDist..MaxDist studs at MinSpeed..MaxSpeed studs/s on a low arc peaking Lift studs up; Lines = wind
-- lines round the body; Cooldown s between launches (the server allows a little less for ping)
-- 0.1.219 (owner): hold = both arms latch onto the aimed spot (Range, at least GrabMin away; HoldMax s at most), let go =
-- yanked at it at MinSpeed..MaxSpeed and soaring MinOver..MaxOver studs PAST it (climbing at most SoarUp studs/s as you
-- pass, then Gravity studs/s^2), by the charge (WindTime = full); past that reach, still in the air, the forward speed
-- bleeds off at Glide /s while you arc down. The server clamps the travel to that envelope + Slack (glide included).
F.BounceRocket = { WindTime = 0.9, MinHold = 0.22, Range = 90, GrabMin = 6, HoldMax = 6, MinSpeed = 70, MaxSpeed = 135,
	MinOver = 25, MaxOver = 80, SoarUp = 34, Gravity = 60, Glide = 4, Slack = 45, Cooldown = 2.5, Lines = 8 }
F.Slingshot = { Range = 70, MinDist = 8, Cooldown = 2.5, Speed = 95, GrabSeconds = 4,
	-- pumped (Pump Up running, v0.25.69): a straight rocket at PumpSpeed that ends PumpLift studs above the spot (so you
	-- do not slam into it) and keeps flying a little; everything in the way takes PumpMult x your attack
	PumpSpeed = 170, PumpLift = 5, PumpMult = 1.6, PumpCooldownMult = 0.5 }

-- Fruit users sink: they last this long in the sea before the waves drag them ashore
F.SinkSeconds = 1.5
F.DrownPerSecond = 0.07 -- fraction of max HP a fruit user loses every second once its breath is gone (no wash-ashore)
-- 0.1.331 (owner: "drain strength, sink slowly, the breath bar drops in gulps, THEN the HP"): a fruit user in the sea
-- loses its strength (WalkSpeed x Strength, no swimming) and sinks at SinkSpeed studs/s; its breath (PlayerService,
-- player attribute SeaBreath 0..1) drops by 1/Chunks every ChunkEvery seconds, and only at 0 does DrownPerSecond
-- start. Out of the sea the breath comes back at RefillPerSecond (fraction of full per second).
F.Drown = { Chunks = 5, ChunkEvery = 1.6, RefillPerSecond = 0.35, SinkSpeed = 3.2, Strength = 0.25 }
-- Seastone: Marine PvP hits have this chance to disable fruit skills for this long
-- 0.1.248 F7: eating a fruit plays a short scene (bite -> chew -> bitter -> throw up, Controllers/FruitEat + clip
-- Fruit_Eat); the power flare + server-wide announcement wait this long
F.EatSeconds = 2.9
F.Seastone = { Chance = 0.2, Seconds = 3,
	-- 0.1.238 F5a-2 (owner answer 8): a non-Marine wearing Seastone seals at most this { chance, seconds }
	-- (a Marine uses the piece's own numbers)
	Anyone = { 0.15, 2 },
	-- Seastone Edge (Blacksmith, InventoryService "SeastoneEdge"): that weapon's blows always pass Logia bodies
	Edge = { shards = 3, beli = 20000 },
}

-- 0.1.259 Fruits v3 F8a Awakening (docs/Plan-Fruits-v3.md sec 3, owner OK 8 Dec). A fruit at Mastery Need.mastery on
-- a character of Need.level grows a Seed of the Heart (key item); planted at the Heart Hollow (Shrine) it calls up a
-- Fruit Shade: a shadow of you that fights with your own fruit's moves. Beat it = that fruit is Awakened for good
-- (p.fruit.awakened, rides the shelf with the fruit). An Awakened fruit fills a gauge (0..Gauge.Max) from its moves that
-- land and from the blows you take; full = pick AWAKEN on the fruit wheel (hold the fruit's hotbar key; Bounce: Gear 4 on
-- the Gear wheel) = the form for Mode.Seconds (cooldown Mode.Cooldown from the start): a stronger passive (`buff`),
-- every move in its awakened shape, and ONE finisher per mode. F8a = Bounce / Blaze / Haze; F8b adds the rest.
F.Awaken = {
	Need = { mastery = 100, level = 60 },
	Gauge = { Max = 100, PerHit = 2.5, HurtPer = 60 }, -- a landed fruit hit / taking 100% of your Max HP fills HurtPer
	Mode = { Seconds = 20, Cooldown = 120 },
	Seed = "SeedOfHeart",
	-- the Heart Hollow: a ring of old stones on Smuggler's Hollow's high rocks (built at server start, not baked)
	Shrine = { pos = Vector3.new(1874, 120, -566), arena = 70 },
	Shade = { HpMult = 5, AtkMult = 0.55, DefMult = 0.8, MoveEvery = { 4.5, 7 }, Telegraph = 0.9, MoveMult = 1.6, TimeLimit = 240, Color = Color3.fromRGB(22, 16, 34) },
	Forms = {
		Bounce = { name = "Gear 4", form = "Gear4", buff = { atk = 0.45, def = 0.35, aspd = 0.15 }, shrug = 0.6,
			desc = "Hardened rubber, bouncing on the spot: hits harder and faster, and light blows (not bosses) bounce off for 60% less.",
			finisher = { name = "Titan Rebound", radius = 18, ahead = 10, mult = 7, knock = 30, desc = "Both fists balloon to giant size and slam down ahead of you." } },
		Blaze = { name = "Sunborn", buff = { atk = 0.3, flee = 25 }, splitFist = { count = 2, cone = 40, mult = 0.6 }, burnBack = { 0.12, 4 },
			desc = "A body of living sun: Blaze Fist splits into 3, anyone who strikes you up close catches fire, your flight leaves a trail of flame.",
			finisher = { name = "Sunfall", radius = 22, mult = 6, burn = { 0.15, 5 }, delay = 0.8, desc = "Call down a small sun on the spot you aim at." } },
		Haze = { name = "Fogbank", buff = { flee = 40, matk = 0.2 }, fog = { radius = 18, miss = 0.3, hide = 40 },
			desc = "A bank of fog follows you: monsters inside it miss 30% of their blows, and nothing farther than 40 studs can see you.",
			finisher = { name = "Smother", radius = 26, mult = 4.5, stun = 2.5, desc = "The fog collapses on everyone around you: they choke, take damage and freeze." } },
	},
}
function F.CanAwaken(p)
	local A = F.Awaken
	return type(p) == "table" and p.fruit ~= nil and A.Forms[p.fruit.id] ~= nil and (p.fruit.mastery or 0) >= A.Need.mastery and (p.baseLevel or 1) >= A.Need.level
end

-- 0.1.368 source-story display names (Config/StoryNames; ids stay)
do
	local SN = require(script.Parent.StoryNames)
	if SN.On then
		for _, f in ipairs(F.List) do
			f.name = SN.Fruits[f.id] or f.name
			for _, sk in ipairs(f.skills or {}) do
				sk.name = SN.Skills[sk.id] or sk.name
			end
		end
		SN.Deep(F)
	end
end

return F
