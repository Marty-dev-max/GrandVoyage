-- GameConfig: core constants. Tune game balance here.
local GameConfig = {
	GameName = "LarpTales: Voxel Seas", -- player-facing name (v0.24.9, owner); code/files/DataStores keep the GrandVoyage names
	LogoLines = { "LARPTALES", "VOXEL SEAS" },
	LogoImage = 132601121867761, -- 0.1.461: saga line reads EAST BLUE SAGA (was 133908417032160 = AZURE EAST SAGA). v0.25.87: pixel logo board floating behind the menu character (tools/gen_logo.py); nil = text logo
	-- bump on every change: shown bottom-right in game and printed in Output, so you can tell which code is running
	Version = "0.1.470-remake",
	VoxelIslands = true, -- 0.1.39-remake: sea-1 islands stand on Veloren-style voxel terrain (World/VoxelBase); false = old flat outline
	SandRamps = true, -- 0.1.336-remake: a sand ramp from the sea floor up onto every voxel island (VoxelBase.Ramp; map change = bump WORLD_VERSION)
	SagaName = "East Blue Saga", -- 0.1.461 owner's words (was "Azure East Saga"; display string only)
	-- title menu UPDATE LOG lines (newest first, at most 6: more ran off the top of the screen, v0.25.156)
	UpdateNotes = {
		"STORY NAMES: Devil Fruits, fruit moves (Gomu Gomu no Pistol, Hiken...), sword styles (Nitoryu, Santoryu), famous swords, slingshots and islands now use the names from the story",
		"FIGHTERS FIGHT LIKE YOU: pirates, Marines and bosses swing their weapon's full 4-hit combo, stand in a fighting stance, throw their guard up when you hit them (BLOCK, break it with a heavy blow) and wind up their big moves before they let go",
		"HOTBAR: keys 1-0 pick what is in your hands (fists, weapons, fruit, Ship in a Bottle, Sea Chart), the same key puts it away. New things land in the next free slot; one melee and one ranged weapon fit on the bar (another of a kind swaps it out); press ` for the Backpack to drag things on and off the bar. PvP ON / OFF is in Settings now (key L still switches it)",
		"SKILL EFFECTS remade: a build-up before the hit, a fuller impact and dust that fades out slowly (smash, burst, heal, tornado, smoke, auras...)",
		"BOUNCE ROCKET: holding the Bounce fruit, hold right mouse to aim (pink marker), left click to grab: a quick click pulls you onto the spot, hold left to soar far past it (U = grab at the screen centre; phones: the ROCKET button)",
		"CHARGED SLINGSHOT: hold the mouse to stretch the band, let go to shoot at the crosshair. A longer stretch flies faster, straighter, farther and hits harder. On a phone: hold a finger still on the screen (or hold the attack button), let go to shoot",
		"WHETSTONE ISLE: a sword dojo north of Daybreak. Its master teaches Twin Blades and Phantom Edge (two swords + a floating third); every swordsman starts with one blade. Key = switches styles",
	},
	DataStoreName = "GV_Player_r1",
	GuildStoreName = "GV_Guild_r1",
	PowerBoardStore = "GV_Power_r1", -- 0.1.433: OrderedDataStore of every player's best Power (Services/PowerBoardService)
	AutoSaveInterval = 120,

	-- every avatar is reset to the same R15 proportions + default body parts (face/hair/clothes kept); needs the
	-- experience's Avatar type set to R15 in Game Settings
	NormalizeAvatars = true,
	-- every player's avatar in the voxel style: cube head with their face, blocky body, hair/hats rebuilt from blocks
	VoxelAvatars = true,
	-- v0.24.0 (owner): title menu with PLAY / CHARACTER, character slots and a voxel character creator
	-- (Config/Looks). Players spawn only after Play, built from their slot's look (VoxelAvatars then no longer applies).
	TitleMenu = true,

	-- ===== Day / night (client Controllers/Atmos.lua; same clock on every client via server time) =====
	DayNight = {
		CycleMinutes = 24, -- one full day
		DayShare = 0.7, -- 70% of the cycle is daytime (06:00-18:00), nights pass faster
	},
	-- 0.1.33 (owner: you could see the whole map while sailing): Atmos keeps the Atmosphere at least this thick, so the
	-- world fades out a few hundred studs away (about where the voxel sea ends); MaxHaze caps the bright horizon glow.
	-- Islands also unload past ~880 studs (Controllers/WorldCull CULL by graphics preset)
	-- (tested in Play: 0.45 already washed the far sea into a light-blue band, 0.3 keeps it deep blue to the horizon)
	ViewFog = { Density = 0.4, Offset = 0, MaxHaze = 2, MinHaze = 1 }, -- 0.1.93 (owner): thicker, things past the voxel sea melt into fog

	-- ===== Sea / sailing lane =====
	SeaLevel = 0,
	-- W1 (owner, 28 Nov 2026): where the sea, the walls and the Doldrums are = Shared/Modules/WorldShape
	Lane = {
		EdgeWidth = 160, -- edge zone north of the Doldrums, wind fades (warning)
	},
	-- v0.25.14 (owner): lethal monster hits knock you down; monsters execute, allies interrupt or revive
	-- v0.25.33 (owner): ExecuteWindup 4 s (its one-try WILL POWER chance roll was removed in 0.1.464 / 0.1.466)
	-- 0.1.464-remake (owner, 12 Dec: "when knocked down you get up with will power: one press of T is enough, but there
	-- is a countdown so the player picks the moment to get up"): no more getting up by itself and no more chance roll.
	-- Downed = a Seconds countdown (paused while carried); after Lock s (dazed) T / the GET UP button stands you up at
	-- the moment you pick, with GetUpHp (+ GetUpHpPerWil per WIL point, max GetUpHpMax) of max HP and IFrames s of
	-- invulnerability. A monster execute that has started its kill animation, being carried and being executed still
	-- win. Countdown out without a press = OnTimeout: "die" (bled out) or "stand" (the old auto get-up).
	-- 0.1.467-remake (owner: "not GET UP [T] only, bring the random % back, now getting up is too fast and too
	-- free"): T rolls Chance. Chance = Base + WIL x PerWil + Climb x p^Curve (capped at Max), p = 0 at the end of the daze
	-- .. 1 when the countdown runs out (it climbs only while the countdown runs, so not on a carrier's shoulder): wait
	-- longer = better odds, but more time for an execute or a bleed-out. WIL 0: 12 % -> 62 %. A failed roll = FAILED,
	-- still down, T locked FailLock s (OneTry = true: no second try this knockdown, the v0.25.33 rule).
	Knockdown = { Enabled = true, Seconds = 20, Lock = 1.5, OnTimeout = "die", GetUpHp = 0.2, GetUpHpPerWil = 0.002,
		GetUpHpMax = 0.5, IFrames = 1.2, ExecuteWindup = 4, ReviveHold = 3, ReviveHp = 0.3,
		Chance = { Base = 0.12, PerWil = 0.001, Climb = 0.5, Curve = 1.2, Max = 0.75 }, OneTry = false, FailLock = 3 },
	-- 0.1.436-remake (owner, 12 Dec: "a short stun when hit, so they cannot just run away and the combo goes on; no
	-- infinite stunlock"): Services/HitStunService. A landed blow (not blocked, not a DoT tick) freezes the victim's
	-- movement, jump, dash, attacks and skills for Seconds (blocking / parrying stays allowed: the way out) and cancels
	-- a swing the victim had started (its strike frame was still to come). Each further hit of the same chain stuns
	-- Decay x less; a chain ends after Window s without a hit. Hit number MaxChain + 1 = POISE BREAK: no stun, the victim
	-- is immune for Immune s ("BREAK FREE!"). Bosses / elites / sea beasts / static monsters never flinch (Stance).
	HitStun = {
		Enabled = true,
		Player = { Seconds = 0.5, FromMob = 0.3, Decay = 0.9, Window = 1.6, MaxChain = 4, Immune = 2.0, Grace = 0.08 },
		Mob = { Seconds = 0.55, Decay = 0.9, Window = 2.0, MaxChain = 5, Immune = 2.5 },
	},
	-- 0.1.436-remake (owner): downed players kneel (Downed_Idle, root held in place) instead of the ragdoll; V carries a
	-- downed player on your shoulder (V again drops), B executes one (Config/Executions: an animation pair per weapon
	-- type). Carry: your party, or anyone you could fight (PvP rules); Execute: only PvP targets, never in a safe zone.
	Carry = { Reach = 8, SpeedMult = 0.72, DropAhead = 3 },
	Execute = { Reach = 8, CancelOnHit = true },
	-- the Doldrums (internal id CalmBelt). Its sea beast bosses: Config/SeaBeasts (Encounter) + Services/SeaBeastService
	CalmBelt = {
		WindFactor = 0, -- sails do nothing in the Doldrums
	},

	-- ===== Levels =====
	MaxBaseLevel = 70, -- Azure East level cap
	MaxJobLevel = 40,
	-- M1 strings (v0.25.6, owner): every basic attack is a 4-hit string; hits 1-3 come at Quick x the attack interval,
	-- the 4th is the knockback finisher and is followed by End x the interval (same damage per second overall)
	M1 = { Hits = 4, Quick = 0.55, End = 2.0, Reset = 1.2 }, -- v0.25.8: faster strings (owner), avg 0.91x interval
	JobChangeLevel = 5, -- Job Lv needed before your first class switch (v0.25.4, owner: was 10, too grindy at Lv4)
	ClassSwitchCostPerLevel = 400, -- later switches cost Base Lv x this many Doubloons (the first one is free)
	GrandLineLevel = 70, -- level required to climb Backflow Peak
	GrandLineOpen = false, -- opens in the next update
	StartBeli = 1000,
	InventorySlots = 100,

	-- ===== Refining =====
	Refine = {
		Max = 15,
		Safe = 4,
		-- success chance going from +N to +N+1 (index = N+1)
		Chance = { 1, 1, 1, 1, 0.6, 0.5, 0.4, 0.3, 0.2, 0.15, 0.1, 0.09, 0.08, 0.06, 0.05 },
		BreakFrom = 10, -- from +10, a failure may break the item
		BreakChance = 0.35,
		AtkPerRefine = 0.06, -- +6% weapon ATK per level (multiplies grade)
		DefPerRefine = 1.5,
	},
	-- v0.25.105 Ascend (evolve) at the Blacksmith: a weapon at NeedRefine[its rarity] climbs one rarity, refine back to +0.
	-- Owner's table: green +10 -> blue, blue +12 -> purple, purple +15 -> gold, gold +15 (+ trial) -> Eclipsed.
	-- This update stops at Rare (blue); MaxRarity moves up with the next updates.
	-- v0.25.123 (owner, Plan-Weapons-v2 section 0): the General Store shows ONE random blade for a small fee, you BUY or
	-- PASS without being told its tier (only its color). Mostly Forty Fathoms (green), sometimes Twenty Tides (blue).
	-- v0.25.129 (owner): Marines are paid (Salary[rank + 1], rank = Marine titles met by merit) and cuff downed pirates
	-- with Seastone gear into the Conch Bay Brig (MarineService)
	Marine = {
		SalaryEvery = 600,
		Salary = { 300, 450, 650, 900, 1200, 1600, 2100, 2800, 3600, 4600, 6000, 8000, 10000 },
		CuffHold = 2,
		JailBase = 60, JailPerBounty = 1 / 5000, JailMax = 300, -- seconds in the Brig: 60 + bounty / 5000, max 5 min
		ArrestMerit = 25, ArrestBountyShare = 0.1,
		-- F5b (owner, 8 Dec 2026: "handcuffs + jail"): cuffing a downed Pirate takes a pair of Seastone Handcuffs
		-- (Items SeastoneCuffs, Navy Commissary); the prisoner stands cuffed for CuffSeconds (slow, no fighting) while
		-- anyone but a Marine may hold Break Cuffs (RescueHold s) to free them; else the nearest Navy jail cell.
		CuffSeconds = 20, RescueHold = 2.5, CuffWalk = 7, CuffItem = "SeastoneCuffs",
		-- a Marine answers a yielded monster with ARREST instead of ROB: EXP, no loot, merit + Marine standing
		-- (Factions.Gain.Arrest); an O7 welcome gang: merit + ArrestGangRep, no purse
		ArrestMobMerit = 4, ArrestGangMerit = 12, ArrestGangRep = { Marine = 4, Town = 2 },
	},
	BladeRoll = { Fee = 250, TideChance = 0.06, Seconds = 120, CrownChance = 0.005, CrownId = "Blade_Nightfall" }, -- 0.1.399 1 in 200 looks = Nightfall (Yoru)
	-- v0.25.124: random blade drops (Plan-Weapons-v2): green from monsters of MobLevel+, blue from MVP bosses
	BladeDrop = { MobChance = 0.002, MobLevel = 8, BossChance = 0.12 },
	Ascend = {
		From = "Uncommon",
		MaxRarity = "Rare",
		NeedRefine = { Uncommon = 10, Rare = 12, Epic = 15, Legendary = 15 },
		AtkStep = 0.6, -- +60% weapon ATK/MATK per step
		MaxSlots = 4,
		Cost = {
			Uncommon = { beli = 25000, PureTidecore = 2 },
			Rare = { beli = 120000, PureTidecore = 5 },
			Epic = { beli = 500000, PureTidecore = 12 },
			Legendary = { beli = 2000000, PureTidecore = 25 },
		},
	},

	-- ===== Ships =====
	Ship = {
		GridSize = 4,
		PlotSize = Vector3.new(9, 6, 21), -- shipyard plot cells X,Y,Z
		MaxParts = 320, -- v0.25.150: the Galleon preset is ~250 parts
		MaxSpeed = 78,
		RowMaxSpeed = 12, -- 0.1.100: oars only (studs/s, ~19 studs a 1.6 s stroke = 3/4 of the rowboat); +15% per extra manned bench
		-- 0.1.279 (owner: "make the Dinghy a bit faster, about 30-35"): a hull up to SmallRowLength design studs long
		-- rows at SmallRowMaxSpeed (x WorldScale 1.5 on the ship card = 32)
		SmallRowLength = 16,
		SmallRowMaxSpeed = 21.5,
		WeightDrag = 0.04, -- v0.25.93 (owner): speed comes mostly from sails, weight matters less
		BaseTurnRate = 0.7, -- radians/second
		-- 0.1.296 (owner: "hard to turn: the lower the sails, the easier she turns"): a player ship turns x (1 + ReefTurn x
		-- (1 - sails)), sails = throttle 0..1 (full x1, 2/3 x1.67, 1/3 x2.33, sails off x3); the rudder bites fully from
		-- TurnGripSpeed studs/s (x WorldScale) and keeps TurnMinGrip dead in the water (was 0.35 .. full at 40)
		ReefTurn = 2,
		TurnGripSpeed = 12,
		TurnMinGrip = 0.5,
		BaseCrewCapacity = 2,
		CrewCost = 800,
		ReloadTime = 3.2,
		CannonballSpeed = 180,
		SplashRadius = 16,
		SinkRepairPct = 0.12, -- 0.1.470 (tree logs): was 0.15 + 200, now 0.12 + 150 and Logs on top (SinkRepairWood)
		SinkRepairBase = 150,
		-- 0.1.470 (owner: "trees drop logs, logs build and repair ships"): raising a sunk ship also takes Logs (item id
		-- Wood): ship value x Per, clamped Min..Max; Logs you lack are paid in beli at LogBeli each (never stuck)
		SinkRepairWood = { Per = 1 / 500, Min = 4, Max = 60, LogBeli = 40 },
		DockRange = 110,
		-- 0.1.336-remake (owner: "ships coming in to dock should slow down scraping the sand, not run up onto the
		-- island"): ShipService probes the sand ramp under the bow, middle and stern (rays from the sea down onto the
		-- island Terrain). Clearance = studs of water under the keel. Below Start the hull drags (top speed falls toward
		-- MinSpeedK, speed bleeds off at Decel studs/s2 x WorldScale); at Stop that end is aground and cannot go further
		-- (the other way and turning still work). Scrape FX every FxEvery s while moving through the shallows.
		-- 0.1.338 (S2 QA: a full-speed Dinghy went from 32 to 0 in 0.5 s): Start 9 -> 22, about 60 studs of sand to slow over.
		Shallow = { Start = 22, Stop = 1.2, MinSpeedK = 0.1, Decel = 30, Every = 0.1, FxEvery = 0.3, FxMinSpeed = 3 },
		-- 0.1.48-remake: Ship in a Bottle (BASIC set): uncork onto open water within BottleRange studs (flat) of you;
		-- BottleClear = studs around the spot that must also be open water (server rays).
		BottleRange = 140,
		BottleClear = 14,
		-- 0.1.199-remake (owner): short on materials when buying a preset or saving a build? The Shipwright orders the
		-- missing ones: each item's price (Config/Items) x (1 + Markup) x the island's Shipwright price mult
		-- (AffinityService.PriceMult), all paid in Doubloons with the build in one step (InventoryService.OrderQuote /
		-- PayOrdered). NoOrder = earned tokens the Shipwright cannot get for you.
		MaterialOrder = {
			Markup = 0.25,
			NoOrder = { MarineBadge = true, TreasureMap = true },
		},
	},

	-- ===== PvP / Guild =====
	PvPMinLevel = 20,
	-- 0.1.435 (owner 12 Dec: the Bounty Hunter board quest must take you to the Bounty Board): while any "Talk to the
	-- Bounty Board" step is open (main quest or Origin chapter), Controllers/BoardGuide pins the board (gold, always on
	-- top, with the distance) + a compass mark, and once per step the camera glides over to it when you come within
	-- ZoomRange studs: Fly s there, Hold s on the board, back (any key / tap skips).
	BoardGuide = { ZoomRange = 110, Fly = 0.9, Hold = 1.8, Back = 12, Up = 3.5 },
	-- 0.1.44 (owner playtest: friends could not hit each other): OPEN PvP (remake, Deepwoken feel). A lethal open-world
	-- hit knocks the victim DOWN (KnockdownService: crewmates revive, will power) instead of killing.
	-- 0.1.136 (owner, 7 Dec: "safe zones everywhere; islands and the sea should have none, it is
	-- about turning PvP on or off"): no more safe bubble around every NPC. Each player picks PvP ON / OFF (HUD slot
	-- left of Dash, key L; saved in settings.pvp). Two players can fight only when both are PvPOk = ON, not protected,
	-- outside the few SafeZones (Services/PvPService). Duels, the arena and guild-war forts keep their own rules.
	PvPOpen = {
		Enabled = true,
		MinLevel = 1,
		Down = true, -- a lethal open-world PvP blow knocks down instead of killing (KnockdownService)
		-- 0.1.434 (owner 12 Dec): ON by default for every player, new and existing saves (SaveVersion: a save with an
		-- older settings.pvpV forgets its old choice once). Beaten by another player (knocked down or killed, not in a
		-- duel / the arena) = PvP goes OFF (OffOnDefeat, applied once they are up again or respawned) + a toast.
		Default = true,
		SaveVersion = 2,
		OffOnDefeat = true,
		OffDelay = 20, -- ON -> OFF: s with no PvP damage dealt or taken (countdown on the button); OFF -> ON is instant
		RespawnProtect = 10, -- s of protection after every spawn / respawn, ended early by attacking
		ForceBounty = 20000, -- a bounty at or above this forces PvP ON (= Bounties.MinBounty: WANTED targets are huntable)
		ForceOutlaw = 10 * 60, -- s of forced PvP ON after robbing a town (sinking a merchant convoy) or a player
		ForceGuildWar = true, -- a guild member inside a fort zone during a guild war is forced ON
		OriginTutorialSafe = true, -- hook: the Origin home islands are safe while PvPService.TutorialSource says so
		-- the only safe ground in the world: the core plaza of the main hub towns. radius in RAW studs (x WorldScale),
		-- centered on the island's town plaza (Islands `town` offset, else the island center)
		SafeZones = {
			{ island = "Daybreak", radius = 42 }, -- the windmill plaza inside the paved street ring (World/Daybreak STREET_IN)
		},
	},
	GuildCreateCost = 50000,
	GuildCreateLevel = 20,
	GuildMaxMembers = 30,
	GuildWar = {
		-- server time (UTC): Saturday 13:00 UTC
		Schedule = { { wday = 7, hour = 13, minute = 0 } },
		Duration = 45 * 60,
		CoreHP = 60000,
	},

	-- ===== Trees (0.1.470, owner: "every tree breaks under skills, drops logs, logs build and repair ships") =====
	-- Services/TreeService + Controllers/Trees. Trees = Kit EnvProp models of these Kinds (dressed by AssetService).
	-- HP in chops = Height / HpPerChop, clamped HpMin..HpMax; a skill hit takes SkillChop, a basic attack M1Chop (0 = M1
	-- never chops); one player chops one tree at most every HitGap s; a tree left alone HealAfter s is whole again.
	-- Felled: falls, leaves a stump, regrows after Respawn s (runtime only, the baked map is untouched). Logs (item Wood,
	-- shown as "Log") pop out: LogsSmall for trees under BigHeight, LogsBig above, only the top chopper may take them
	-- for OwnerLock s, gone after LogLife s; walk within PickRadius or press the prompt. DailyLogs = logs one player
	-- can get from trees per UTC day (no more drops after, no Gems ever). Trees taller than MaxHeight (landmarks) and
	-- trees inside a PvP safe zone (town plaza, PvPOpen.SafeZones) never fall.
	Trees = {
		Kinds = { BroadTree = true, Pine = true, Palm = true },
		HpPerChop = 3,
		HpMin = 4,
		HpMax = 12,
		SkillChop = 2,
		M1Chop = 1,
		HitGap = 0.25,
		HealAfter = 25,
		Respawn = 240,
		BigHeight = 22,
		LogsSmall = { 1, 2 },
		LogsBig = { 2, 3 },
		OwnerLock = 20,
		LogLife = 90,
		PickRadius = 5,
		DailyLogs = 200,
		MaxHeight = 45,
		Cell = 40, -- spatial grid (studs) for the hit look-up
	},

	-- ===== Market =====
	Market = {
		TaxRate = 0.02,
		MaxStallItems = 6,
		ShipwrightStallItems = 12,
		MaxPrice = 999999999,
	},

	-- ===== Auto Battle =====
	AutoBattle = {
		-- remake (owner): no Auto Battle (the HUD switch is gone); F1 / F2 auto potions stay. 0.1.44: was a second
		-- `AutoBattle = false` key that overwrote this table (State.SearchRadius indexed a boolean)
		Enabled = false,
		SearchRadius = 90, -- the default; each player can set their own between MinRadius and SearchRadius
		MinRadius = 15,
		LeashRadius = 160,
	},
	-- Dash (Q): a quick burst in the direction you move (or face); the server enforces the cooldown
	-- 0.1.364 (owner): procedural body lean (Controllers/Lean) on every player's Root joint, on each client.
	-- Degrees; Smooth / ReturnSmooth = lerp rate per second (higher = snappier); TurnRate = rad/s of yaw for a full
	-- turn lean; TurnShare = how much of MaxRoll a turn may take; PivotFeet 1 = tilt about the feet (0 = the hips);
	-- AirScale = lean while airborne; MaxDistance = characters farther from the camera ease upright.
	Lean = {
		Enabled = true, MaxRoll = 9, MaxPitch = 6, MaxPitchBack = 4, Smooth = 8, ReturnSmooth = 6,
		TurnRate = 4, TurnShare = 0.8, PivotFeet = 1, AirScale = 0.5, MaxDistance = 250,
	},
	Dash = { Cooldown = 1.0, Speed = 120, Duration = 0.14 }, -- v0.25.26: faster, shorter burst; remake R1: 1 s cooldown, stamina (Stamina.Dash) is the real limit
	-- v0.25.89 (owner): double-tap W to run (Controllers/Sprint): WalkSpeed = BaseSpeed x Mult while W stays held
	-- 0.1.198 (owner): Settings -> Auto Run (client setting autoRun) runs whenever you move, no double-tap (stick and
	-- joystick too); a double-tap of W then walks until you stop (sneaking: running is heard, MobAI HearSpeed).
	-- AutoFov = the gentler FOV push used with Auto Run, so the camera does not pulse at every start.
	Sprint = { Mult = 1.55, TapWindow = 0.3, Fov = 6, AutoFov = 2,
		-- 0.1.401 (owner: run looked like a fast walk; Controllers/Locomotion): moving at RunAnimFrom studs/s or faster plays
		-- the run clip without a double-tap; run tempo = speed / RunTempo clamped to RunTempoMin..RunTempoMax
		RunAnimFrom = 21, RunTempo = 18, RunTempoMin = 0.8, RunTempoMax = 1.55 },
	-- 0.1.104 anti-warp (Services/MoveGuard): the server samples every root each Every s and pulls a character back
	-- to its last good spot when it moved farther than the fastest legit move allows. BurstSpeed covers the pumped
	-- slingshot (170), dash (120), knockback and ships jumped off; falling is never limited; Slack absorbs network
	-- jitter; a frozen client's backlog counts at most MaxGap s; WindowSpeed = sustained average over WindowTime s.
	-- Server moves (fast travel, seats, jail, respawn) reset the baseline by themselves (root CFrame set on the server).
	MoveGuard = { Enabled = true, Every = 0.2, BurstSpeed = 190, UpSpeed = 130, Slack = 12, MaxGap = 1.0,
		WindowTime = 3, WindowSpeed = 110 },
	-- remake R3 (owner: no Job classes): the equipped weapon picks the old class whose skills you use (PlayerService.FollowWeapon)
	WeaponArts = true,
	-- remake HUD: the hotbar fades out after this many calm seconds (no fight, no key, no click)
	HotbarFade = { Calm = 5, Touch = 0.55 },
	-- ===== Remake R1 core feel (docs/Plan-Movement-Combat-v3.md sec 3-4; Controllers/Stamina + Guard, Services/GuardService) =====
	-- Stamina (client-side, movement only): dash, sprint, climbing / wall running later. Empty = no dash, sprint stops.
	-- 0.1.44 (owner): sprint, dash and slide cost nothing; only climbing, hanging and wall running use the bar
	Stamina = { Max = 100, Regen = 30, RegenDelay = 0.8, Dash = 0, SprintPerSec = 0 },
	-- Remake R1 attributes (Formulas.StatNames): Start points at Lv1 + PerLevel each level, 1 point per +1, one attribute
	-- caps at MaxStat, all six together at MaxTotal. Endurance adds StaminaPerEnd max Stamina and RegenPerEnd x regen.
	Stats = { Start = 6, PerLevel = 3, MaxStat = 100, MaxTotal = 300, StaminaPerEnd = 1, RegenPerEnd = 0.006 },
	-- Block (hold F): blows from the front deal BlockMult and fill Posture; full Posture = guard break (stunned).
	-- Parry: a blow landing within ParryWindow (+ ParryGrace for ping) of pressing F does nothing and stuns the
	-- attacker; pressing again within ParryCooldown gives no parry window (no spamming).
	Guard = { BlockMult = 0.3, FrontDot = 0.2, WalkMult = 0.55, ParryWindow = 0.2, ParryGrace = 0.12, ParryCooldown = 0.7,
		ParryStun = 1.0, ParryStunBoss = 0.45, ParryStunPvP = 0.6, ParryHeal = 25,
		PostureMax = 100, PostureFlat = 8, PostureK = 1.6, PostureBoss = 1.5, PostureDrain = 22, DrainDelay = 1.2,
		BreakStun = 2.0, -- 0.1.87 (owner): a broken guard = 2 s of free hits
		-- 0.1.87 skill combat (docs/Plan-Combat-v4.md): holding Block fills Posture by itself (HoldRate per s after
		-- HoldGrace s; it only drains while the guard is down); a TAP of the guard key (released within WhiffTap s)
		-- that parried nothing = WHIFF: no guard for Whiff s; a basic attack within Riposte (+ RiposteGrace for ping) s
		-- of a parry = RIPOSTE (x RiposteMult, ignores DEF, breaks a guard, big stance damage)
		HoldGrace = 1.0, HoldRate = 7, WhiffTap = 0.35, Whiff = 0.5, Riposte = 0.5, RiposteGrace = 0.15, RiposteMult = 1.8 },
	-- 0.1.87 monster Stance (yellow bar under the HP bar): every player hit fills it (Hit flat + damage / max HP x K,
	-- bosses and elites x BossK), a parried blow adds Parried, a riposte Riposte, heavy hits x Heavy; it drains Drain/s
	-- after DrainDelay s without a hit. Full = STAGGERED for Stagger s (no moves, takes x StaggerDmg).
	Stance = { Max = 100, Hit = 5, K = 120, BossK = 0.35, Heavy = 1.6, Parried = 35, Riposte = 40, Drain = 18, DrainDelay = 2, Stagger = 2, StaggerDmg = 1.25 },
	-- Dash i-frames: blows that land within IFrames (+ Grace for ping) of a dash miss ("DODGE")
	Dodge = { IFrames = 0.15, Grace = 0.12 },
	-- remake R6 L1 (docs/Plan-LivingWorld.md): monster AI states + morale (MonsterService + MobBrain).
	-- Sight = a cone in front (SightHalf degrees each side, aggroRadius x SightMult, needs a clear line); all round
	-- they only notice you within aggroRadius x Near. Sprinting players (> HearSpeed) and fights within HearRadius
	-- are heard: the monster turns and looks ("?") for SuspectTime, aggressive ones then charge if they can see you.
	-- A hit or a cry for help brings allies of the same group within CallRadius. Under RetreatHp a monster runs to an
	-- ally for RetreatTime, then fights on. Humanoids raise a guard now and then (Block: front hits x Mult, posture
	-- fills, full = GUARD BREAK; heavy hits break it at once) and step back after a swing (BackOff).
	-- Morale drops when allies / the group's elite die, at low HP and against a much stronger player (Power ratio);
	-- at 0 humanoids SURRENDER (hands up: the player may ROB = full loot or SPARE = EXP only) and beasts FLEE.
	-- Bosses, elites, ship crew and sea monsters never break.
	-- 0.1.47 (owner): recruits follow you on land and fight what fights you (RecruitService followTick). Follow = how
	-- many walk with you, Speed studs/s (x1.6 when > 20 behind). 0.1.192 (owner: no warping after you): they climb
	-- ledges up to Climb studs, jump down drops up to DropMax, wait at the foot of anything higher (or under you while
	-- you fly) and never move while knocked out. Only a sailor cut off turns up again behind you: FarAway studs off
	-- (fast travel), or Lost studs off with no step for LostStuck s (across water). FightRadius around you, Reach, one blow every AttackEvery s for (AtkBase + level x AtkPerLevel) x (1 + stars x
	-- StarK) x skill/100.
	Crew = { Follow = 4, Speed = 21, Climb = 5, JumpClimb = 7, SubStep = 1.5, Foot = 0.8, DropMax = 40, FarAway = 600, Lost = 160, LostStuck = 8, FightRadius = 32, Reach = 4, AttackEvery = 1.3, AtkBase = 6, AtkPerLevel = 1.2, StarK = 0.15,
		-- 0.1.49-remake (owner): followers have HP. A monster they hit turns on them now and then (Taunt chance per
		-- crew blow); at 0 HP they are knocked out for DownTime s, then stand at half HP. Out of a fight they heal
		-- Regen of max HP a second. Walls between them and their spot: they walk a PathfindingService path.
		HpBase = 120, HpPerLevel = 14, DefBase = 4, DefPerLevel = 0.8, Taunt = 0.45, DownTime = 40, Regen = 0.03, CalmAfter = 5,
		-- 0.1.72: a player who hits the captain or a sailor (PvP) is fought back for GrudgeTime s; their blows do
		-- PvPMult of the normal hit (like player PvP) and can be blocked / dodged / parried
		GrudgeTime = 10, PvPMult = 0.6,
		Repath = 1.5,
		-- 0.1.50: help a knocked-out sailor up (hold E: captain or party), HP share they stand with, Doctor XP for it / a heal
		ReviveHold = 2, ReviveHp = 0.35, ReviveXP = 20, HealXP = 4,
		-- 0.1.144 CR1 crew orders (docs/Plan-CrewOrders.md): Follow above = the follow cap (the player picks who).
		-- Hold Here: picked spot within HoldRange of the captain, fights hostiles within HoldRadius of it, the model
		-- exists while the captain is within HoldKeep; a passive one that gets hurt runs to the captain for PassiveFlee s.
		-- Rest: RestRegen of max HP a second. Quick wheel: Attack My Target lasts FocusTime, Fall Back FallBackTime,
		-- Stand Down StandDownTime, Help Up HelpTime (HelpHold s next to the sailor stands them up).
		-- Guard Ship: deck figures hit boarders within GuardReach of their post; Gunners fire every GuardFireEvery s
		-- at a hostile NPC ship / sea monster within GuardRange, GuardSpread studs of aim error, damage x GuardDamage.
		HoldRange = 60, HoldRadius = 26, HoldKeep = 700, PassiveFlee = 6, RestRegen = 0.12,
		FocusTime = 12, FallBackTime = 6, StandDownTime = 30, HelpTime = 20, HelpHold = 2.5,
		GuardReach = 18, GuardFireEvery = 4, GuardRange = 260, GuardSpread = 40, GuardDamage = 0.6,
		-- owner 7 Dec: unguarded parked ships can sink; the captain who is away hears of an attack once per AlertEvery s
		-- and once more when the hull drops under AlertLow
		AlertEvery = 20, AlertLow = 0.35 },
	-- 0.1.48-remake R6 L4 (docs/Plan-LivingWorld.md): SEA MORALE of a player ship (ship attr Morale 0..100, not saved:
	-- a fresh ship starts full). Out at sea it drains (more in a storm, a whirlpool, the Doldrums, far from any island);
	-- near land it recovers. Crew aboard (recruits) slow the drain, Cooks lift it, a shanty now and then, food / grog
	-- eaten aboard. Below ShakenAt everyone aboard sees things (client Controllers/SeaMorale); below BrokenAt the crew
	-- panics now and then and the wheel spins out of the captain's hands for PanicSeconds.
	SeaMorale = {
		Start = 100,
		Near = 260, -- studs past an island's radius that still count as "by land"
		Recover = 4, -- per second by land
		Drain = 0.12, -- per second at sea (100 -> 0 in ~14 min)
		Storm = 1.2, -- extra x storm strength (0..1)
		Whirl = 1.5, -- extra inside a whirlpool's pull
		Calm = 0.25, -- extra in the Doldrums
		Lost = 0.2, -- extra when no island is within LostDist
		LostDist = 1600,
		PerRecruit = 0.08, -- each recruit aboard cuts the drain 8%...
		CrewCap = 0.4, -- ...up to 40%
		Cook = 0.04, -- each Cook recruit: + per second at sea
		ShantyEvery = 100, -- s: with >= ShantyCrew recruits the crew sings (+ShantyGain) when morale is under 90
		ShantyCrew = 2,
		ShantyGain = 10,
		Food = 6, -- eating anything that heals while aboard
		Feast = 15, -- a cooked dish (buff food) or grog
		ShakenAt = 30,
		BrokenAt = 10,
		PanicEvery = { 18, 32 },
		PanicSeconds = 2.5,
	},

	-- 0.1.81 (owner): EXP while fighting + for exploring. HitShare of a monster's EXP is paid as you hit it (by damage),
	-- the rest on the kill; both scale by level gap: +LevelStep per level the monster is above you (up to +MaxBonus),
	-- -LevelStep per level below (down to MinMult). A new island pays IslandShare of your current level's EXP bar.
	CombatExp = { HitShare = 0.5, LevelStep = 0.08, MaxBonus = 1, MinMult = 0.15, IslandShare = 0.15 },
	MobAI = {
		SightHalf = 65, SightMult = 1.5, Near = 0.5, HearRadius = 32, HearSpeed = 21, SuspectTime = 1.3, LookEvery = 6,
		CallRadius = 45, RetreatHp = 0.3, RetreatTime = 4, BackOffChance = 0.35, BackOffDist = 7,
		-- 0.1.327 (owner: a monster backing off turned its back, walked off and turned round again = walked in circles):
		-- a back-off after a swing and the pack's circling keep the face on the player (MobBrain.FaceLock:
		-- AutoRotate off + an AlignOrientation, Turn = its responsiveness). The back-off backpedals at Speed x moveSpeed
		-- for Time s (clip Mon_StepBack / R15 Loco_Back), then holds its ground Hold s before it closes in again.
		-- A low-HP retreat to an ally and a broken monster's flight still turn and run.
		BackStep = { Speed = 0.6, Time = 1.0, Hold = 0.35, Turn = 18 },
		Block = { Chance = 0.3, Time = 1.2, Mult = 0.3, PostureMax = 60, PostureHit = 22, BreakStun = 1.4, Cooldown = 4, -- PostureHit: flat posture per blocked blow (3 quick blows break it)
			-- 0.1.347 (owner: NPCs block like players): a free humanoid that takes a plain front blow may throw its guard
			-- up (React chance) and block the rest of the string; heavy blows / finishers still break it
			React = 0.35 },
		-- 0.1.347 (owner: combat NPCs fight like players): Services/MobFighter. Humanoid melee monsters swing their
		-- weapon's player combo (AnimClips.Weapons) in strings: Quick x attackSpeed between hits 1-4, Rest x attackSpeed
		-- after the finisher (same average rate as before: 3 x Quick + Rest = 4). Reset = a gap longer than this x
		-- attackSpeed starts a new string. Hitstop = clip slow-down on the strike frame. Hold = share of the strike the
		-- wind-up plays before a skill's anticipation hold; Release = clip speed into the strike after the hold.
		Fighter = { Quick = 0.75, Rest = 1.75, Reset = 2.2, Hitstop = 0.06, Hold = 0.5, Release = 1.3 },
		Morale = { Start = 100, AllyDied = 30, LeaderDied = 70, LowHp = 25, Outclassed = 30, OutclassRatio = 2.2, Recover = 5, LeaderRadius = 150,
			-- 0.1.43: a blow that would kill a humanoid may make it yield instead (once per life): base chance, + when the
			-- player outclasses it (Power ratio > OutclassRatio), + when its morale is already under half
			YieldOnKill = 0.25, YieldOutclassed = 0.35, YieldLowMorale = 0.25 },
		Surrender = { Time = 40, Reach = 14, Grace = 1.2 }, -- Grace: hits right after it yields (combo, AoE ticks) do nothing
		Flee = { Time = 6, Speed = 1.5 },
		-- 0.1.44 (owner: monsters felt slow): chasing a target runs at moveSpeed x ChaseMult (wandering stays calm)
		ChaseMult = 1.3,
		-- 0.1.113 (owner: lag with 2-3 players): a monster with no player within Sleep studs goes dormant (root anchored,
		-- AI skipped, walk off): no physics, no replication, no AI cost. It wakes when a player comes within Wake studs,
		-- or the moment it is hit / provoked / knocked back. 157 of 167 monsters were simulating far from anyone.
		-- 0.1.340: a sleeping monster also stops its animation loops. ShipWake / ShipSleep = the same for NPC ships
		-- (ShipService npcDormancy): root anchored, no stepShip / npcThink, while no player is within ShipSleep studs.
		Dormant = { Wake = 330, Sleep = 420, ShipWake = 1300, ShipSleep = 1600 },
		-- R6 L3 (0.1.47): Marine and Pirate monsters fight each other on sight (SpotRadius, line of sight, scan every
		-- ScanEvery s); a faction that likes you (Friendly+) sends its fighters within AssistRadius against the enemy
		-- faction monster you fight. Leash = how far from home a monster chases a monster foe.
		Clash = { SpotRadius = 30, ScanEvery = 1.2, AssistRadius = 70, Leash = 110 },
		-- U2 adaptive AI (docs/Plan-Legends.md sec 2, Services/MobTactics): monsters read how each player fights.
		-- RangedDist: a hit from farther than this (to the mob's body) counts as ranged; Share = how much of a
		-- player's recent hits were ranged (each hit moves it ShareStep toward 0 or 1).
		Adapt = {
			RangedDist = 12, ShareStep = 0.15, Share = 0.5,
			-- Guard Break: the player held Block HoldFor s -> a slow charged blow that breaks the guard (a parry still beats it)
			Break = { Level = 15, HoldFor = 2, WindUp = 0.7, Mult = 1.4, Cooldown = 7 },
			-- Feint: Parries parries within Window s -> the next swing winds up Delay s slower (baits an early parry)
			Feint = { Level = 25, Parries = 2, Window = 8, Delay = 0.5, Chance = 0.7, Cooldown = 5 },
			-- Gap Closer: a melee monster leaps at a kiting / shooting player Min..Max studs away
			Leap = { Min = 14, Max = 40, Far = 22, Tell = 0.35, Air = 0.55, Cooldown = 6 },
			-- Deflect: humanoids Level+ swat ranged hits from the front (Chance), then stay open Cooldown s
			Deflect = { Level = 10, Chance = 0.45, Cooldown = 2.5 },
			-- 0.1.95 Dodge: field monsters Level+ hop Dist studs back out of a light melee hit (Elite = mini bosses);
			-- never within Committed s of their own swing, then not again for Cooldown s
			Dodge = { Level = 8, Chance = 0.12, Elite = 0.25, Dist = 7, Time = 0.22, Committed = 0.7, Cooldown = 4 },
			-- Pack: Min+ field monsters on one player = only Attackers swing at once (a turn lasts Hold s, then Rest s
			-- before that monster may take another), one flanker circles behind (Flank studs back), the rest circle at Ring
			Pack = { Min = 3, Attackers = 2, Hold = 3, Rest = 1.5, Flank = 5, Ring = 11, Radius = 30 },
		},
		-- MobNav (Recast/Detour ideas, .claude/skills/recast-navigation): straight line when a knee-height sphere cast is
		-- clear, else a PathfindingService path for the mob's size; stuck (< StuckDist in StuckTime) = jump + re-plan,
		-- then a SideStep, FailAfter times = give up (new wander spot). Sep x radius = crowd separation.
		Nav = {
			Arrive = 2.5, Reached = 2.2, Spacing = 4, MaxRadius = 4, MaxHeight = 14, MaxInflight = 6, NoPathWait = 2,
			DirectEvery = 0.3, CastMax = 2.5, CastLen = 300, KneeLift = 0.6, StepUp = 3, Repath = 0.9, RepathMove = 0.25,
			StuckTime = 0.7, StuckDist = 0.8, SideStep = 6, FailAfter = 4,
			-- 0.1.44 (owner: monsters climb walls like players): chasing into a wall it cannot path round (goal higher
			-- up, stuck, or no path) = climb it when the top is StepUp..ClimbMax above its feet, at ClimbSpeed studs/s.
			-- Bosses and wide mobs (radius > ClimbMaxRadius) never climb; def.noClimb = true opts a monster out.
			Climb = true, ClimbMax = 26, ClimbSpeed = 13, ClimbMaxRadius = 3, ClimbEvery = 1.2,
			Sep = 2.2, SepWeight = 1.2, Neighbors = 6,
			WanderUp = 8, WanderClimb = 4, DebugLife = 4,
		},
	},
	-- Fall damage (owner: a very high fall knocks you down, it never kills outright): drops above Safe studs cost
	-- PerStud x max HP per stud (capped at Max); DownAt or more = knocked down. Bounce (rubber) users take none.
	Fall = { Safe = 24, PerStud = 0.011, Max = 0.9, DownAt = 110, FallVel = 6 },
	-- hit edges (owner: thin red gradient, "just visible", no blood): alpha from damage / max HP, fades in Fade s
	HurtEdge = { Strongest = 0.45, Weakest = 0.85, Fade = 0.4,
		-- 0.1.208: heals flash the edges green + a heal aura on the body (Controllers/HurtEdge); smaller gains (regen) do not show
		Heal = { Color = { 70, 235, 120 }, MinRatio = 0.04, MinHp = 6, Range = 150 } },
	-- Parkour (remake R1, S1-S7 + S10; Controllers/Parkour, server checks in GuardService). Speeds in studs/s, costs in stamina.
	-- Space in the air at a wall = climb (W up, S down, A/D sideways, Space = flip off), beside a wall while running fast
	-- = wall run (Space = jump off, chain to the next wall), falling past a ledge while pushing into the wall = hang
	-- (W / Space = climb up, S = let go). Space into a low wall = vault (running into it vaults by itself).
	-- Ctrl while running = slide (Space = slide jump). Dash key just before landing a big fall = roll (less damage).
	Parkour = {
		ClimbSpeed = 11, ClimbSide = 8, ClimbPerSec = 16, ClimbStart = 8,
		WallRunTime = 1.2, WallRunPerSec = 18, WallRunUp = 7, WallRunMinSpeed = 20,
		WallJumpOut = 30, WallJumpUp = 44, WallJumpCarry = 0.35,
		HangPerSec = 4, MantleTime = 0.38,
		-- step-up (voxel terrain, Veloren-style auto step): walking into a ledge up to StepMax high hops onto it;
		-- vaults start above that (VaultMin was 1.3: every 2-stud terrain step would have played a vault)
		StepMax = 2.3, StepReach = 1.6, StepEvery = 0.22,
		VaultMin = 2.4, VaultMax = 4.8, VaultTime = 0.4, VaultDepth = 6, VaultReach = 3.2,
		SlideCost = 0, SlideTime = 0.8, SlideBoost = 1.45, SlideJump = 1.15,
		RollWindow = 0.8, RollMult = 0.35, RollDownMult = 1.6, RollNear = 18, RollLead = 0.3, RollFall = 75, RollAuto = 90, -- RollFall: landing speed (studs/s) that counts as a fall (a plain jump lands at ~56); RollAuto: running fast rolls by itself above it
		GrabGrace = 0.6, -- the server skips a fall that ends on a wall grab (checked: a wall within GrabWall studs)
		GrabWall = 4.5,
	},
	-- hotbar: 12 skill slots (keys 1-6, then 7 8 9 0 - =) and 8 quick item slots (F1-F8); empty slot = ""
	SkillBarSize = 6, -- v0.25.71: E R F Z X C = the 6 skills of the picked set (Shared/Modules/SkillSets)
	ItemBarSize = 8,

	-- ===== Swimming =====
	-- You can swim, but only so far: run out of breath and the waves carry you back ashore. Ships are still the way
	-- to cross the sea. The server enforces BreathSeconds, so exploiters cannot swim forever.
	Swim = {
		Speed = 12,
		-- v0.22.4 diving: breath only runs out UNDER the surface; swimming on top is limited by SeaSeconds instead
		-- (you still cannot swim from island to island: sail)
		BreathSeconds = 30,
		SeaSeconds = 90,
		MaxDepth = 40, -- studs below the surface
		DiveSpeed = 11,
		RiseSpeed = 13,
		Buoyancy = 2.5, -- drift back up when you let go
		SeaFloorY = -44, -- the island bases reach down to here
		SurfaceOffset = 1.4, -- root part sits this far below the sea surface (head above water)
		JumpOutVelocity = 58, -- enough to climb onto a dock
		-- 0.1.331 (owner): strokes in a rhythm, not a constant speed. Every Period s a kick: speed ramps to Peak x in
		-- 0.08 s, then glides down toward Glide x (Decay per second). Average ~0.95 x Speed. Clip SwimStroke.
		Stroke = { Period = 0.95, Peak = 1.8, Glide = 0.62, Decay = 3.6 },
		-- 0.1.339 (owner: "breath and swim come back slowly, like catching your breath"): per second, breath seconds
		-- treading water at the surface / on land, and swim (SeaSeconds) seconds on land. PlayerService mirrors it.
		Recover = { BreathSurface = 2.5, BreathLand = 4, SeaLand = 7 },
		-- 0.1.339 (owner: "Q at the surface dives under"): duck dive Depth studs at Speed studs/s, head-first, a burst
		-- ahead up to Burst x Speed fading over Time s (under water Q is just the burst kick)
		DiveDash = { Depth = 8, Speed = 24, Time = 0.55, Burst = 1.9, Cooldown = 1 },
		StrokeAccel = 90, -- 0.1.335: studs/s^2 the SwimFloat force can push sideways (kick burst / glide follow it)
		-- swim up fast (rise from LeapMinDepth or deeper) and you burst out of the water: LeapVelocity up (+ depth x
		-- LeapPerDepth, capped LeapMax) and LeapForward ahead, with a splash and a camera punch
		LeapMinDepth = 5, LeapVelocity = 34, LeapPerDepth = 0.9, LeapMax = 62, LeapForward = 16,
		ProneOffset = 0.45, -- root under the surface when lying flat (SurfaceOffset is for treading upright)
	},

	RespawnTime = 5,
}

-- R5 (remake, owner 28 Nov 2026): the world is WorldScale x bigger next to the characters. Islands (their buildings,
-- ground, trees, docks), the distances between them (the sea and its bounds) and every ship grow by it; players, NPCs,
-- monsters and human-size props (barrels, crates, lamps, benches, stalls, chests) keep their size. Island config is
-- scaled in Config/Islands, the built map in WorldBuilder.buildIsland, ships in ShipService.buildShip.
GameConfig.WorldScale = 1.5

-- 0.1.281 (owner, Ship Home H3): the Treasure Chest in a Captain's Cabin (ShipHomeService). A sunk ship spills
-- SpillPct of it (each stack about that share, each single item that chance, the coins that share) into floating
-- crates that last SpillLife s; sail or swim through one to take it (SeaEventService.Spill)
GameConfig.ShipHome = {
	ChestStacks = 24,
	ChestReach = 14,
	SpillPct = 0.3,
	SpillLife = 300,
	SpillCrates = { 2, 6 },
	SpillRadius = 30,
	-- 0.1.283 (Ship Home H4): Cargo Hold stacks per shelf (ItemDB.HoldCategory); the hold never spills
	Hold = { food = 10, powder = 6, arms = 10 },
}
-- 0.1.287 (Ships v3 N5, docs/Plan-Ships-v3.md sec 5): Galley Stove + Larder. CookGreen = the green zone x for the
-- Ship's Cook on post at the stove. The Larder (= the hold's Provisions shelf, every ship has one) feeds the crew
-- (recruits aboard): 1 cooked dish every MealEvery s (one in-game day) -> MealMorale[stars] morale; none = -Hungry
GameConfig.Galley = { CookGreen = 1.5, MealEvery = 24 * 60, MealMorale = { 5, 10, 15 }, Hungry = 5 }
-- 0.1.332 (owner): no floating screen-edge pointers (quest scroll, island, live-boss skull, ship icons that slid to
-- the screen edge with a little arrow toward an off-screen target). The top compass strip already shows the same
-- targets. true = bring them back (Controllers/Readability).
GameConfig.EdgeArrows = false
do
	local S = GameConfig.WorldScale
	GameConfig.Lane.EdgeWidth *= S
end

-- 0.1.368 source-story names in the title-menu update log (Config/StoryNames)
require(script.Parent.StoryNames).Deep(GameConfig.UpdateNotes)

return GameConfig
