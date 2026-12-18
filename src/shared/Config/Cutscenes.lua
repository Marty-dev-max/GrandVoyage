-- Origin intro cutscenes (Plan-OriginCutscenes, C1). Played on the client by Controllers/Cutscene, once per new
-- character (OriginService: p.seenIntro) and again from Quests -> Legends -> Memories. The shot list follows the
-- approved C0 storyboards (docs/storyboards/shots.json + README): same frames, anchors, cameras and lines.
--
-- Time is counted in FRAMES at 24 FPS. Spider-Verse pacing (owner, Plan 1.1): the camera moves on ones (smooth,
-- every screen frame), actors + props hold each pose for two frames (`pace = "twos"`) except inside `ones` ranges,
-- `impact` frames flash a 2-frame black-and-white hit with a shake.
--
-- Places: `frame` = the island's layout frame (x, z = its centre in world studs; world = island centre + Ry(yaw) * (anchor * scale + offset)), the same
-- transform the storyboard renderer uses. Offsets are studs. A point is on the ground under it unless `abs` (then
-- y is relative to the anchor's ground: the raycast at the anchor, or `anchorY`; sea shots use `sea = true` = 0).
-- `on = "<prop id>"` puts a point in that prop's own frame (it rocks with the ship). Camera points are raw unless `snap`.
--
-- Actors: `player = true` = a copy of YOUR character (look + weapon, owner rule); `npc = "<name>"` = a copy of that NPC
-- from the map. `clips = { { f, "Clip" [, speed] } }` (Config/AnimClips, Cut_*), `path = { { f, {x, y, z} } }` moves
-- them, `rot` tilts them (prone), `hold = { R = "lantern" }`.
-- `expr = { { f, "Surprised" } }` = the face from that frame on (0.1.224, owner: "bring the facial expressions"): played by
-- the face module of Fruits v3 F7 when it lands (Controllers/Cutscene faceHook; does nothing before). Names: Neutral,
-- Determined, Focused, Surprised, Fear, Pain, Dazed, Angry, Grim, Smirk, Smile, PuffCheeks, Gasp, Drowning (any Faces.EXPR).
local CS = {}

CS.FPS = 24
-- 0.1.389 (owner, 11 Dec: "make the cutscene animation smoother, it sometimes looks stuck on a frame"): actors and
-- props now move on every screen frame; `pace = "twos"` / `ones` are kept in the shots but only count with Twos = true.
-- Impacts still hold 2 frames. Clips are resampled smooth (Modules/AnimBuild.Smooth) and one-shot clips breathe
-- once over ("<clip>_Hold", Config/AnimClips).
CS.Twos = false
-- cutscenes v3: spoken dialogue. "tts" = Roblox AudioTextToSpeech reads each shot's line with the voice in
-- def.voices[who] (no upload); false = subtitles only.
-- 0.1.450 (owner: ElevenLabs for every character): true = the voiced take in Config/Sounds S.CutLines (keyed by the
-- exact line text), else Roblox TTS as above. Rewriting a line drops its take until it is voiced again.
CS.Voice = true
CS.Order = { "Castaway", "MarineCadet", "BountyHunter", "Outlaw", "RelicSeeker" }

local DAYBREAK = { x = 0, z = 0, yaw = 180, scale = 1.5 }
local SEA = { -420, -160 } -- open sea east of Daybreak (storyboard anchor)
local BEACH = { -213, -97 } -- the Daybreak beach the castaway washes up on

CS.List = {}

-- cutscenes v3 (owner 12 Dec, Castaway): the ship sails INTO frame; a wave rises on the far side, a real mass of water
-- (Controllers/CutsceneSea Wave), curls and smashes onto the main mast, which snaps; you are THROWN overboard by the
-- water (tumbling, not jumping); the ship capsizes; you hit the sea and go under, roll face-up and drift down into the
-- deep, the pendant slips up past your face and you catch it; then a real washed-ashore pose on the dawn beach.
-- SL(x, y, z) = a point given in the ship's own frame (x = starboard, z = aft, y = up from its deck) while it lies at
-- { 0, 3, 0 } yaw SHIP_YAW, as an abs anchor offset: things that must not ride the ship's rocking (the wave, the hero
-- falling clear of it) use it.
local SHIP_YAW = 35
local function SL(x, y, z)
	local r = math.rad(SHIP_YAW)
	return { x * math.cos(r) + z * math.sin(r), y + 3, -x * math.sin(r) + z * math.cos(r) }
end
local function SHIP_AT(d) -- d studs along the bow line from where it lies (negative = astern)
	local r = math.rad(SHIP_YAW)
	return { -math.sin(r) * d, 3, -math.cos(r) * d }
end
-- the breaking wave: one shared spec, so every shot sees the same water at the same frame; it rolls in from starboard
local function WAVE(path)
	return { kind = "wavewall", path = path, abs = true, yaw = SHIP_YAW + 90,
		opt = { length = 96, height = 23, step = 5, rise = { 30, 196 }, curl = { 146, 198 }, crash = { 194, 244 }, spray = 1.2 } }
end
local function WAVE_SL(x)
	local p = SL(x, 0, 4)
	return { p[1], 0, p[3] }
end

CS.List.Castaway = {
	origin = "Castaway",
	title = "CASTAWAY",
	line = "Nobody knows where you came from. Not even you.",
	frames = 778,
	frame = DAYBREAK,
	-- 0.1.197 (owner: "the spawn after character creation should follow the story"): where the first spawn lands, = where
	-- the last shot leaves the hero. Anchor units like the shots; look = a direction in the same frame, or lookNpc =
	-- an NPC role on the island to face (OriginService.SpawnCFrame)
	land = { at = { -213, -97 }, lookNpc = "Guide" }, -- on the beach where Rowan found you, facing his camp
	card = { from = 730 },
	whoColor = { Rowan = Color3.fromRGB(255, 214, 90) },
	voices = { Rowan = { voice = "3", pitch = 0.92, speed = 0.95 } },
	-- the score (Config/Sounds Cut*: APM): the storm, the deep (piano + harp), a hopeful dawn
	music = { { 0, "CutMusicStorm", 1, 2 }, { 336, "CutMusicDeep", 1, 2.5 }, { 470, false, 1, 1.5 }, { 492, "CutMusicDawn", 1, 3 } },
	shots = {
		{ -- 1: a merchant ship sails into frame through a black storm, lightning; far behind it the sea heaves up
			n = 1, from = 0, to = 120, pace = "twos", ones = {}, impact = { 40 },
			anchor = SEA, sea = true, clock = 23, storm = 1, rain = 700, flashes = { 40, 92 },
			props = {
				{ id = "ship", kind = "ship", path = { { 0, SHIP_AT(-104) }, { 120, SHIP_AT(0) } }, linear = true, abs = true, yaw = SHIP_YAW,
					rot = { 9, 0, 20 }, rock = { 4, 7, 60 }, opt = { hull = "4A3428", wake = 1 } },
				WAVE({ { 0, WAVE_SL(160) }, { 120, WAVE_SL(100) } }),
			},
			cam = { { 0, { -66, 12, 46 }, { 10, 9, 14 }, 42 }, { 120, { -58, 10.5, 39 }, { 0, 8.5, 0 }, 40 } },
			beds = { { "CutBedStormSurf", 1 } },
			sounds = { { 0, "WindGust", 0.8 }, { 6, "ShipCreak", 0.6 }, { 40, "CutThunder", 1 }, { 60, "CutHullGroan", 0.5 },
				{ 92, "ThunderCrack", 0.7 }, { 100, "CutRopeCreak", 0.6 } },
		},
		{ -- 2: on deck you hug the main mast; across the ship a wall of water climbs over the far rail
			n = 2, from = 120, to = 200, pace = "twos", ones = {}, impact = {},
			anchor = SEA, sea = true, clock = 23, storm = 1, rain = 700, flashes = { 140 },
			props = {
				{ id = "ship", kind = "ship", at = { 0, 3, 0 }, abs = true, yaw = SHIP_YAW, rot = { 9, 0, 20 }, rock = { 4, 7, 60 }, opt = { hull = "4A3428", torn = true } },
				WAVE({ { 120, WAVE_SL(100) }, { 200, WAVE_SL(24) } }),
			},
			actors = {
				{ id = "hero", expr = { { 120, "Fear" }, { 176, "Surprised" } }, player = true, on = "ship", at = { -1.3, 0.2, 5 }, yaw = -90,
					clips = { { 120, "Cut_GripRail" } } },
			},
			cam = { { 120, { -8.5, 4.2, 9.6 }, { 10, 10, 3 }, 62, on = "ship" }, { 200, { -7.6, 3.4, 9.0 }, { 10, 15.5, 3 }, 58, on = "ship" } },
			beds = { { "CutBedStormSurf", 1 } },
			sounds = { { 122, "CutRopeCreak", 0.8 }, { 140, "CutThunder", 0.7 }, { 150, "CutHullGroan", 0.7 }, { 168, "CutWaveRoar", 1 } },
		},
		{ -- 3: IMPACT (slow motion): the lip smashes onto the deck, the mast snaps, the water throws you over the port rail
			n = 3, from = 200, to = 262, pace = "twos", ones = { { 200, 240 } }, impact = { 208 },
			anchor = SEA, sea = true, clock = 23, storm = 1, rain = 700,
			props = {
				{ id = "ship", kind = "ship", at = { 0, 3, 0 }, abs = true, yaw = SHIP_YAW, rot = { 9, 0, 20 }, rock = { 4, 7, 60 },
					opt = { hull = "4A3428", breakAt = 208, breakTo = 228, fall = -1, torn = true } },
				WAVE({ { 200, WAVE_SL(24) }, { 208, WAVE_SL(9) }, { 236, WAVE_SL(-8) }, { 262, WAVE_SL(-24) } }),
			},
			actors = {
				{ id = "hero", expr = { { 200, "Fear" }, { 208, "Pain" } }, player = true, on = "ship", yaw = -90,
					clips = { { 200, "Cut_GripRail" }, { 208, "Cut_Thrown", 0.8 }, { 220, "Cut_Flail" } },
					path = { { 200, { -1.3, 0.2, 5 } }, { 208, { -1.3, 0.2, 5 } }, { 214, { -3.6, 3.4, 5.4 } }, { 228, { -9.5, 6.6, 6.0 } },
						{ 246, { -15, 4.2, 6.6 } }, { 262, { -18.5, 0.5, 7 } } },
					spin = { { 200, { 0, 0, 0 } }, { 208, { 0, 0, 0 } }, { 228, { -30, 20, 60 } }, { 262, { -140, 40, 150 } } } },
			},
			fx = { { 206, "splash", on = "ship", at = { 5, 2, 4 }, n = 90 }, { 208, "wood", on = "ship", at = { 0, 13, 5 }, n = 50 },
				{ 210, "splash", on = "ship", at = { 0, 10, 5 }, n = 70 }, { 214, "splash", on = "ship", at = { -5, 2, 6 }, n = 60 } },
			cam = { { 200, { -27, 9.5, -30 }, { 2, 9, 4 }, 56, on = "ship" }, { 262, { -25, 6.5, -26 }, { -8, 4, 6 }, 58, on = "ship", roll = -6 } },
			beds = { { "CutBedStormSurf", 1 } },
			sounds = { { 200, "CutWaveRoar", 1 }, { 205, "CutWaveCrash", 1 }, { 208, "CutMastCrack", 1 }, { 209, "CutWoodSplinter", 1 },
				{ 214, "ImpactThump", 0.7 }, { 222, "CutHullGroan", 0.9 }, { 232, "WindGust", 0.6 } },
		},
		{ -- 4: you hit the sea in the foreground; behind you the ship rolls over and goes down
			n = 4, from = 262, to = 336, pace = "twos", ones = {}, impact = {},
			anchor = SEA, sea = true, clock = 23, storm = 1, rain = 700, flashes = { 300 },
			props = {
				{ id = "ship", kind = "ship", at = { 0, 3, 0 }, abs = true, yaw = SHIP_YAW, rot = { 9, 0, 20 }, rock = { 4, 7, 60 },
					opt = { hull = "4A3428", broken = true, torn = true, capsize = { 266, 336, 150, 10 } } },
				WAVE({ { 262, WAVE_SL(-24) }, { 336, WAVE_SL(-70) } }),
				{ kind = "debris", at = SL(-14, -3, 9), abs = true, opt = { seed = 4, n = 6 } },
			},
			actors = {
				{ id = "hero", expr = { { 262, "Pain" } }, player = true, abs = true, yaw = SHIP_YAW - 90,
					clips = { { 262, "Cut_Flail" }, { 274, "Cut_Sink" } },
					path = { { 262, SL(-18.5, 0.5, 7) }, { 274, SL(-21, -3.2, 7.4) }, { 300, SL(-22, -8, 7.6) }, { 336, SL(-22.4, -10, 7.6) } },
					spin = { { 262, { -140, 40, 150 } }, { 274, { -190, 50, 180 } }, { 336, { -230, 60, 200 } } } },
			},
			fx = { { 274, "plunge", abs = true, at = SL(-21, -3, 7.4), power = 2.2 }, { 276, "bubbles", abs = true, at = SL(-21, -5, 7.4), n = 50 },
				{ 300, "splash", abs = true, at = SL(-6, -3, 5), n = 80 }, { 318, "splash", abs = true, at = SL(0, -3, -6), n = 60 } },
			cam = { { 262, { -24, 1.6, 26 }, { -6, 2, 8 }, 52 }, { 336, { -23, 1.0, 24.5 }, { -5, 0.5, 7 }, 54 } },
			beds = { { "CutBedStormSurf", 1 } },
			sounds = { { 264, "CutHullGroan", 1 }, { 274, "CutBodySplash", 1 }, { 276, "Splash", 0.6 }, { 290, "CutWoodSplinter", 0.7 },
				{ 300, "CutDebrisSplash", 0.9 }, { 300, "ThunderCrack", 0.6 }, { 318, "CutWaveRoar", 0.6 } },
		},
		{ -- 5: under: you roll face-up and drift down into the deep, shafts of light above, the last air leaving
			n = 5, from = 336, to = 410, pace = "twos", ones = {}, impact = {},
			anchor = SEA, sea = true, clock = 23, underwater = true, fadeIn = { 336, 342 },
			props = {
				{ kind = "rays", at = { 0, -0.6, 0 }, abs = true, opt = { n = 11, spread = 26, seed = 5 } },
			},
			actors = {
				{ id = "hero", expr = { { 336, "Gasp" }, { 352, "PuffCheeks" }, { 372, "Drowning" }, { 398, "PuffCheeks" } },
					player = true, abs = true, yaw = 0, clips = { { 336, "Cut_Sink" }, { 362, "Cut_DriftUp" } },
					path = { { 336, { 0.2, -4, 2.6 } }, { 410, { 0.2, -11.5, 2.6 } } },
					spin = { { 336, { 40, 0, -30 } }, { 360, { 70, 0, 18 } }, { 386, { 92, 0, 0 } }, { 410, { 94, 0, 2 } } } },
			},
			fx = { { 338, "bubbles", abs = true, at = { 0.2, -4, 2.6 }, n = 60 }, { 350, "breath", actor = "hero", n = 24 },
				{ 372, "breath", actor = "hero", n = 8 }, { 396, "breath", actor = "hero", n = 10 } },
			cam = { { 336, { -6.5, -23, -8 }, { 0.2, -5, 2.6 }, 56 }, { 410, { -5.2, -25, -6 }, { 0.2, -11, 2.6 }, 50 } },
			beds = { { "CutBedUnderwater", 1 } },
			sounds = { { 337, "CutGlugs", 1 }, { 350, "CutBubbles", 0.9 }, { 380, "CutBubbles", 0.5 } },
		},
		{ -- 6: close on your face: drowning, then the pendant slips up past it; your hand closes on it; black
			n = 6, from = 410, to = 490, pace = "twos", ones = { { 446, 466 } }, impact = {},
			anchor = SEA, sea = true, clock = 23, underwater = true, fadeOut = { 468, 490 },
			props = {
				{ kind = "rays", at = { 0, -0.6, 0 }, abs = true, opt = { n = 9, spread = 20, seed = 8 } },
				{ id = "pendant", kind = "pendant", abs = true, yaw = 20, rot = { 20, 0, 10 },
					path = { { 410, { 0.3, -10.6, 2.3 } }, { 450, { 0.6, -11.9, 2.0 } }, { 462, { 0.6, -12.3, 2.0 } } }, grabAt = { 462, "hero", "RightHand" } },
			},
			actors = {
				{ id = "hero", expr = { { 410, "Drowning" }, { 446, "Determined" } }, player = true, abs = true, yaw = 0,
					clips = { { 410, "Cut_DriftUp" }, { 448, "Cut_SwimReach" } },
					path = { { 410, { 0.2, -11.5, 2.6 } }, { 490, { 0.2, -15.5, 2.6 } } },
					spin = { { 410, { 94, 0, 2 } }, { 490, { 96, 0, 6 } } } },
			},
			fx = { { 418, "breath", actor = "hero", n = 16 }, { 436, "breath", actor = "hero", n = 6 } },
			cam = { { 410, { -2.4, -7.6, 6.4 }, { 0.3, -11.6, 3.6 }, 46 }, { 490, { -2.1, -11.4, 6.1 }, { 0.3, -15.4, 3.6 }, 40 } }, -- above the face, looking down at it
			beds = { { "CutBedUnderwater", 1 } },
			sounds = { { 418, "CutBubbles", 0.8 }, { 462, "Bell", 0.25 } },
		},
		{ -- 7: dawn on the Daybreak beach: you lie washed up, the surf running over your legs, a gull walks over to look
			n = 7, from = 490, to = 586, pace = "twos", ones = {}, impact = {},
			anchor = BEACH, clock = 6.4, fadeIn = { 490, 512 },
			props = {
				{ kind = "gull", at = { -1.6, 0, 3.0 }, face = { 1.5, 1.2 }, scale = 0.75, hop = true },
				{ kind = "debris", at = { -6, 0, -6 }, opt = { seed = 2, n = 5 } },
				{ kind = "surf", at = { -4.2, 0.05, -4.2 }, face = { 10, 10 }, opt = { width = 34, reach = 5.5, period = 110 } },
			},
			actors = {
				{ id = "hero", expr = { { 490, "Dazed" } }, player = true, at = { 0, 0, 0 }, face = { 10, 10 }, rot = { -90, 0, 0 }, lift = 0.7, clips = { { 490, "Cut_WashedUp" } } },
			},
			cam = { { 490, { -24, 9, -12 }, { 2, 1.5, 2 }, 40 }, { 586, { -20.5, 7.6, -9.5 }, { 2, 1.4, 2 }, 38 } },
			beds = { { "CutBedShore", 1 }, { "CutBedGulls", 1 } },
			sounds = { { 520, "CutGullSquawk", 0.6 }, { 560, "CutGullSquawk", 0.4 } },
		},
		{ -- 8: low angle from the sand: Rowan's boots and lantern walk in, he bends down
			n = 8, from = 586, to = 706, pace = "twos", ones = {}, impact = {},
			anchor = BEACH, clock = 6.4,
			who = "Rowan", line = "Still breathing? Then the sea isn't done with you yet.", lineFrom = 646,
			props = {
				{ kind = "gull", at = { -1.6, 0, 3.0 }, face = { 1.5, 1.2 }, scale = 0.75 },
				{ kind = "surf", at = { -4.2, 0.05, -4.2 }, face = { 10, 10 }, opt = { width = 34, reach = 5.5, period = 110 } },
			},
			actors = {
				{ id = "hero", expr = { { 586, "Dazed" } }, player = true, at = { 0, 0, 0 }, face = { 10, 10 }, rot = { -90, 0, 0 }, lift = 0.7, clips = { { 586, "Cut_WashedUp" } } },
				{ id = "rowan", expr = { { 586, "Focused" } }, npc = "Rowan", face = { 2.2, 2.2 }, hold = { R = "lantern" },
					clips = { { 586, "Loco_Walk" }, { 638, "Cut_LeanLook" } },
					path = { { 586, { 13, 0, 13 } }, { 638, { 5.6, 0, 5.6 } } } },
			},
			-- run 4: a step back + aimed higher (Rowan filled the frame, a sand bank behind him read as a wall)
			cam = { { 586, { -0.5, 0.9, 11.0 }, { 5.0, 4.4, 5.0 }, 62, snap = true }, { 706, { -0.1, 1.0, 10.4 }, { 5.0, 5.2, 5.0 }, 58, snap = true } },
			beds = { { "CutBedShore", 1 }, { "CutBedGulls", 0.8 } },
			sounds = { { 592, "StepSand", 0.7 }, { 604, "StepSand", 0.7 }, { 616, "StepSand", 0.7 }, { 628, "StepSand", 0.7 }, { 638, "StepSand", 0.5 } },
		},
		{ -- 9: through the hero's eyes, blurry then sharp: Rowan holds out a hand -> title card
			n = 9, from = 706, to = 778, pace = "twos", ones = {}, impact = {},
			anchor = BEACH, clock = 6.4, blur = { 706, 730, 24 },
			actors = {
				{ id = "rowan", expr = { { 706, "Smile" } }, npc = "Rowan", at = { 4.8, 0, 4.8 }, face = { 2.0, 2.0 }, hold = { L = "lantern" }, clips = { { 706, "Cut_OfferHand" } } },
			},
			cam = { { 706, { 1.2, 1.0, 1.2 }, { 3.9, 4.2, 3.9 }, 64, snap = true }, { 778, { 1.3, 1.3, 1.3 }, { 4.0, 4.4, 4.0 }, 60, snap = true } }, -- run 3: a step further back
			beds = { { "CutBedShore", 0.8 }, { "CutBedGulls", 0.6 } },
			sounds = { { 730, "RewardLegend", 0.6 } },
		},
	},
}

-- ===================================================================================================================
-- C2: the other four Origins. Their home islands face Daybreak (World/WorldBuilder turns each one toward the
-- world centre), scaled 1.5 like every island: the same frame tools/blender/storyboard.py used for the C0 stills.
-- x / z are the RAW numbers of Config/Islands: the built island centre is x WorldScale (0.1.166 fix: the C2 frames sat
-- at the raw spot, a third of the way toward Daybreak, so the shot 1 camera was under the sea)
local WORLD_SCALE = require(script.Parent.GameConfig).WorldScale or 1
local function originFrame(x, z)
	return { x = x * WORLD_SCALE, z = z * WORLD_SCALE, yaw = math.deg(math.atan2(-x, -z)), scale = 1.5 }
end

-- extras = people who are not on the map (Controllers/Cutscene builds them with VoxelChar like World/ModelFactory
-- builds NPCs). Look names from Config/Looks; colours are hex; hat = marine | hood | bandana | helmet.
CS.Extras = {
	cadet = {
		shirt = "Sailor Stripes", pants = "Long Pants", shoes = "Boots", hat = "marine", hair = "Short", eyes = "Determined",
		mouth = "Flat", shirt1 = "F4F4F0", shirt2 = "2C468C", pants1 = "F4F4F0", pants2 = "F4F4F0", shoes1 = "1C1A22",
		shoes2 = "1C1A22", hair1 = "462C1E", hair2 = "462C1E", skin = "E0AA84",
	},
	-- Smuggler's Hollow night market: hooded buyers and sellers
	folk1 = { shirt = "Hoodie", pants = "Baggy", shoes = "Boots", hat = "hood", hatColor = "3A3440", shirt1 = "3A3440", shirt2 = "4A4450",
		pants1 = "2A2630", pants2 = "2A2630", skin = "D6A478", eyes = "Sharp", mouth = "Smirk" },
	folk2 = { shirt = "Hoodie", pants = "Cargo", shoes = "Boots", hat = "hood", hatColor = "4A2E26", shirt1 = "4A2E26", shirt2 = "5A3A30",
		pants1 = "2A2220", pants2 = "2A2220", skin = "A06C48", eyes = "Tired", mouth = "Flat" },
	folk3 = { shirt = "Open Jacket", pants = "Long Pants", shoes = "Buckle Boots", hat = "bandana", hatColor = "2E3A2A", shirt1 = "2E3A2A",
		shirt2 = "6A5A3A", pants1 = "2A2A2A", hair = "Shaggy Long", hair1 = "4A3020", skin = "C89470", eyes = "Cool", mouth = "Smirk" },
	folk4 = { shirt = "Open Vest", pants = "Sash Pants", shoes = "Sandals", hat = "bandana", hatColor = "2A5A3A", shirt1 = "4A3A2A",
		shirt2 = "A89878", pants1 = "3A3A3A", skin = "B88060", eyes = "Calm", mouth = "Grin" },
}

local BASTION = originFrame(850, -1150)

CS.List.MarineCadet = {
	origin = "MarineCadet",
	title = "MARINE CADET",
	line = "Order is a promise. Keep it.",
	frames = 576,
	frame = BASTION,
	-- 0.1.197 (owner: "the spawn after character creation should follow the story"): where the first spawn lands, = where
	-- the last shot leaves the hero. Anchor units like the shots; look = a direction in the same frame, or lookNpc =
	-- an NPC role on the island to face (OriginService.SpawnCFrame)
	land = { at = { -58, 84 }, look = { -6, 2 } }, -- by the stores where the gull got away, still facing after it
	island = "BastionRock",
	card = { from = 528 },
	whoColor = { Halyard = Color3.fromRGB(130, 170, 255), Cadets = Color3.fromRGB(240, 240, 240) },
	voices = { Halyard = { voice = "2", pitch = 0.85, speed = 0.92 }, Cadets = { voice = "1", pitch = 1, speed = 1.1 } },
	-- cutscenes v3 score: the bugle is the dawn, the march carries the drill, the gull theft turns into a comic chase
	-- 0.1.452: the comic chase plays our ElevenLabs comedy cue MusicComedy (was the licensed CutMusicChase)
	music = { { 96, "CutMusicMarch", 1, 1.2 }, { 352, "MusicComedy", 1, 0.6 } },
	shots = {
		{ -- 1: sunrise over the academy on its rock, our anchor flag goes up the pole, a bugler sounds the morning call
			n = 1, from = 0, to = 96, pace = "twos", ones = {}, impact = {},
			anchor = { 0, -32 }, clock = 6.2,
			-- cutscenes v3 (owner: "only ONE flag, the one hoisted up the pole, and use that same flag in the game world"):
			-- the academy pole is hidden and stands again as a prop at the same spot; every other flag of the island stays
			-- hidden through the cutscene. Prop = World/Kit.Flag x 1.5 (cloth 7.5 x 4.8, Marine blue, MarineFlag emblem),
			-- the flag FlagDress puts on the academy pole in the world.
			hide = { { at = { 0, 0, 0 }, r = 4 }, { flags = true } },
			props = {
				{ kind = "flagpole", at = { 0, 0, 0 }, yaw = 180, opt = { pole = 27 } },
				{ kind = "flag", yaw = 180, opt = { w = 7.5, h = 4.8 }, path = { { 6, { 0, 6.6, 0 } }, { 84, { 0, 26.7, 0 } } } },
			},
			actors = {
				{ id = "bugler", extra = "cadet", at = { -3, 0, 3 }, face = { 0, 40 }, hold = { R = "bugle" }, clips = { { 0, "Cut_Bugle" } } },
			},
			cam = { { 0, { 30, -12, 96 }, { 0, 12, -12 }, 40 }, { 96, { 26, -10.5, 86 }, { 0, 13.5, -12 }, 37 } },
			beds = { { "CutBedShore", 0.45 }, { "CutBedGulls", 0.6 }, { "CutBedFlag", 0.8 } },
			sounds = { { 2, "CutBugleMorning", 0.8 }, { 6, "CutRopePulley", 0.6 }, { 40, "CutRopePulley", 0.5, 0.95 }, { 56, "WindGust", 0.25 },
				{ 74, "CutRopePulley", 0.4, 1.05 }, { 86, "Bell", 0.45 } },
		},
		{ -- 2: the drill line strikes in time; the hero at the end of the row is a beat late
			n = 2, from = 96, to = 168, pace = "twos", ones = { { 120, 140 } }, impact = { 126 },
			anchor = { 0, 40 }, clock = 6.4,
			who = "Cadets", line = "HUT!", lineFrom = 124,
			actors = {
				{ id = "c1", extra = "cadet", at = { -12, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 96, "Cut_DrillStrike" } }, look = { skin = "F6D0AA" } },
				{ id = "c2", extra = "cadet", at = { -7.5, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 96, "Cut_DrillStrike" } }, look = { skin = "BE8860" } },
				{ id = "c3", extra = "cadet", at = { -3, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 96, "Cut_DrillStrike" } }, look = { skin = "EABE96" } },
				{ id = "c4", extra = "cadet", at = { 1.5, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 96, "Cut_DrillStrike" } }, look = { skin = "A06C48" } },
				{ id = "c5", extra = "cadet", at = { 6, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 96, "Cut_DrillStrike" } }, look = { skin = "FFE2C4" } },
				{ id = "c6", extra = "cadet", at = { 10.5, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 96, "Cut_DrillStrike" } }, look = { skin = "D6A478" } },
				{ id = "hero", expr = { { 96, "Focused" } }, player = true, at = { 15, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 96, "Cut_DrillLate" } } },
				{ id = "halyard", expr = { { 96, "Grim" } }, npc = "Instructor Halyard", at = { -18, 0, -7 }, face = { 0, 0 }, clips = { { 96, "Cut_Inspect" } } },
			},
			cam = { { 96, { 12, 3.6, -11 }, { -9, 3.4, 0.5 }, 42 }, { 150, { 21, 3.4, -9.5 }, { 3, 3.4, 0.5 }, 40 }, { 168, { 23, 3.4, -9 }, { 4, 3.4, 0.5 }, 40 } },
			beds = { { "CutBedGulls", 0.4 }, { "CutBedShore", 0.25 } },
			sounds = { { 104, "StepStone", 0.5 }, { 118, "Whoosh", 0.5 }, { 126, "ImpactThump", 0.9 }, { 130, "Whoosh", 0.5 }, { 134, "ImpactThump", 0.4, 1.15 },
				{ 150, "Whoosh", 0.4 } },
		},
		{ -- 3: Instructor Halyard walks the line and stops in front of the hero
			n = 3, from = 168, to = 264, pace = "twos", ones = {}, impact = {},
			anchor = { 0, 40 }, clock = 6.6,
			who = "Halyard", line = "Last day, cadet. Don't make it your worst.", lineFrom = 222,
			actors = {
				{ id = "c4", extra = "cadet", at = { 1.5, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 168, "Cut_Attention" } }, look = { skin = "A06C48" } },
				{ id = "c5", extra = "cadet", at = { 6, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 168, "Cut_Attention" } }, look = { skin = "FFE2C4" } },
				{ id = "c6", extra = "cadet", at = { 10.5, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 168, "Cut_Attention" } }, look = { skin = "D6A478" } },
				{ id = "hero", expr = { { 168, "Determined" } }, player = true, at = { 15, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 168, "Cut_Attention" } } },
				{ id = "halyard", npc = "Instructor Halyard", turn = { { 206, -90 }, { 216, 180 } },
					clips = { { 168, "Loco_Walk", 0.8 }, { 210, "Cut_Inspect" } },
					path = { { 168, { 0, 0, -2.8 } }, { 210, { 15, 0, -2.8 } } } },
			},
			cam = { { 168, { 9, 5, -9 }, { 2, 4.6, -1.5 }, 42 }, { 210, { 21, 5, -6 }, { 14, 4.6, -1 }, 39 }, { 264, { 23, 5, -5 }, { 14.2, 4.6, -0.6 }, 37 } },
			beds = { { "CutBedGulls", 0.35 }, { "CutBedShore", 0.25 } },
			sounds = { { 172, "StepStone", 0.6 }, { 184, "StepStone", 0.6 }, { 196, "StepStone", 0.6 }, { 208, "StepStone", 0.7 } },
		},
		{ -- 4: the Registrar's desk: the wax seal stamped on the orders (our anchor)
			n = 4, from = 264, to = 336, pace = "twos", ones = { { 292, 304 } }, impact = { 300 },
			anchor = { -12, 64 }, clock = 8,
			props = {
				{ id = "table", kind = "table", at = { 0, 0, 0 }, yaw = 0, opt = { w = 5, d = 3 } },
				{ kind = "desk_items", on = "table", at = { 0, 2.75, 0.3 } },
				{ kind = "envelope", on = "table", at = { 0.1, 2.78, 0.2 }, yaw = 10 },
				{ kind = "seal", on = "table", at = { 0.1, 2.82, 0.3 }, show = { 300 } },
			},
			actors = {
				{ id = "registrar", npc = "Marine Registrar", at = { 0, 0, -2.0 }, yaw = 180, hold = { R = "stamp" },
					clips = { { 264, "Loco_Idle" }, { 288, "Cut_Stamp" } } },
			},
			cam = { { 264, { 2.6, 5.6, 3.8 }, { 0, 3.0, 0.2 }, 38 }, { 336, { 2.0, 5.0, 3.0 }, { 0, 3.0, 0.2 }, 34 } },
			beds = { { "CutBedGulls", 0.15 } },
			sounds = { { 266, "BlkTalk", 0.3 }, { 286, "CutPaperFlutter", 0.35 }, { 300, "HammerThud", 0.8 }, { 300, "CutEnvelopeSlam", 1 } },
		},
		{ -- 5: the orders are handed over... and a gull swoops down and steals them
			n = 5, from = 336, to = 384, pace = "twos", ones = { { 350, 372 } }, impact = { 356 },
			anchor = { -12, 64 }, clock = 8,
			who = "@player", line = "Hey!", lineFrom = 360,
			props = {
				{ id = "table", kind = "table", at = { 0, 0, -0.6 }, yaw = 0, opt = { w = 5, d = 2.4 } },
				{ id = "gull", kind = "gull", scale = 1.15, flap = true, yaw = -70, rot = { -20, 0, 25 },
					path = { { 336, { 7, 8, 5 } }, { 356, { 0.4, 4.4, 0.3 } }, { 384, { -9, 9.5, -2 } } } },
				{ kind = "envelope", attach = { { 336, "registrar", "RightHand", { 0, -0.6, -0.3 } }, { 356, "@gull", nil, { 0, 0.9, -0.9 } } } },
			},
			actors = {
				{ id = "registrar", expr = { { 336, "Neutral" }, { 358, "Surprised" } }, npc = "Marine Registrar", at = { 0, 0, -2.6 }, yaw = 180, clips = { { 336, "Cut_Give" }, { 358, "Cut_Startle" } } },
				{ id = "hero", expr = { { 336, "Determined" }, { 358, "Surprised" } }, player = true, at = { 0, 0, 2.4 }, yaw = 0, clips = { { 336, "Cut_Receive" }, { 358, "Cut_Startle" } } },
			},
			cam = { { 336, { 9.5, 5.2, 1.0 }, { 0, 4.2, 0 }, 44 }, { 384, { 9.0, 5.6, 0.6 }, { -1, 5.0, 0 }, 48 } },
			beds = { { "CutBedGulls", 0.5 } },
			sounds = { { 340, "CutGullSquawk", 0.7 }, { 346, "CutWingFlaps", 0.9 }, { 356, "Whoosh", 0.9 }, { 356, "CutPaperFlutter", 0.9 },
				{ 360, "MobAlert", 0.6 }, { 366, "CutWingBurst", 0.7 } },
		},
		{ -- 6: whip pan after the gull over the wall toward the stores, the hero gives chase, Halyard facepalms
			n = 6, from = 384, to = 504, pace = "twos", ones = { { 384, 440 } }, impact = {},
			anchor = { -40, 80 }, clock = 8,
			props = {
				{ id = "gull", kind = "gull", scale = 1.3, flap = true, rot = { 8, 0, -15 }, face = { -45, 24 },
					path = { { 384, { -4, 9, 3 } }, { 504, { -40, 15, 22 } } } },
				{ kind = "envelope", attach = { { 384, "@gull", nil, { 0, 0.9, -0.9 } } } },
			},
			actors = {
				{ id = "hero", expr = { { 384, "Determined" } }, player = true, face = { -26, 15 }, clips = { { 384, "Loco_Run" } },
					path = { { 384, { -2, 0, 1 } }, { 504, { -28, 0, 16 } } } },
				{ id = "halyard", expr = { { 384, "Grim" } }, npc = "Instructor Halyard", at = { 3, 0, -3 }, face = { -12, 6 }, clips = { { 384, "Cut_Facepalm" } } },
			},
			cam = { { 384, { 9, 5, -9 }, { 0, 6, 2 }, 60 }, { 398, { 9, 5, -9 }, { -18, 6.5, 10 }, 52, roll = -7 }, { 504, { 8, 5.5, -8 }, { -24, 7, 13 }, 50, roll = -4 } },
			beds = { { "CutBedGulls", 0.6 }, { "CutBedShore", 0.3 } },
			sounds = { { 384, "Whoosh", 1 }, { 392, "CutWingFlaps", 0.8 }, { 396, "CutGullSquawk", 0.8, 1.1 }, { 400, "StepGrass", 0.6 }, { 412, "StepGrass", 0.6 },
				{ 424, "StepGrass", 0.6 }, { 436, "StepGrass", 0.6 }, { 448, "StepGrass", 0.6 }, { 460, "StepGrass", 0.6 }, { 470, "CutPaperFlutter", 0.5 } },
		},
		{ -- 7: the hero leaps for the gull: frozen mid-air under the title card
			n = 7, from = 504, to = 576, pace = "twos", ones = { { 504, 520 } }, impact = { 520 }, freezeFrom = 520,
			anchor = { -58, 84 }, clock = 8,
			props = {
				{ id = "gull", kind = "gull", scale = 1.3, flap = true, rot = { 10, 0, 10 }, face = { -12, 4 },
					path = { { 504, { -2, 10, 1 } }, { 520, { -5, 11, 2 } } } },
				{ kind = "envelope", attach = { { 504, "@gull", nil, { 0, 0.9, -0.9 } } } },
			},
			actors = {
				{ id = "hero", expr = { { 504, "Determined" } }, player = true, face = { -6, 2 }, clips = { { 504, "Cut_Leap" } },
					path = { { 504, { 2.5, 0, -1 } }, { 512, { 1.4, 0.6, -0.5 } }, { 520, { 0, 3.2, 0 } } } },
			},
			cam = { { 504, { 5.5, 1.6, -8.5 }, { -1, 4.6, 0.5 }, 48 }, { 520, { 4.5, 1.4, -8 }, { -1.5, 5.6, 0.5 }, 46 }, { 576, { 4.3, 1.4, -7.6 }, { -1.5, 5.7, 0.5 }, 45 } },
			beds = { { "CutBedGulls", 0.5 } },
			sounds = { { 506, "Whoosh", 0.6 }, { 510, "CutWingFlaps", 0.7 }, { 520, "CardBass", 0.8 }, { 528, "RewardLegend", 0.6 } },
		},
	},
}

local HOLLOW = originFrame(1250, -420)

CS.List.BountyHunter = {
	origin = "BountyHunter",
	title = "BOUNTY HUNTER",
	line = "Every face on the wall has a price.",
	frames = 600,
	frame = HOLLOW,
	-- 0.1.197 (owner: "the spawn after character creation should follow the story"): where the first spawn lands, = where
	-- the last shot leaves the hero. Anchor units like the shots; look = a direction in the same frame, or lookNpc =
	-- an NPC role on the island to face (OriginService.SpawnCFrame)
	land = { at = { 0, 78.7 }, look = { 0, 1 } }, -- down the wharf street, the poster in hand, walking on
	island = "SmugglersHollow",
	card = { from = 552 },
	whoColor = { ["Old Gaff"] = Color3.fromRGB(255, 190, 90) },
	voices = { ["Old Gaff"] = { voice = "4", pitch = 0.8, speed = 0.9 } },
	-- cutscenes v3: the hunter's theme carries the whole intro; the cave, the market and the wharf are layered beds
	music = { { 0, "CutMusicBounty", 1, 2.5 } },
	shots = {
		{ -- 1: from the stern of a rowboat: through a sea cave lit by hanging lanterns
			n = 1, from = 0, to = 96, pace = "twos", ones = {}, impact = {},
			anchor = { 40, 262 }, sea = true, clock = 21, fill = 0.9, -- run 4: the full night fill blew out the rower
			props = {
				{ id = "cave", kind = "sea_cave", at = { 0, 0, 0 }, abs = true, face = { -40, -160 }, opt = { length = 64 } },
				-- cutscenes v3 (owner: "actually rowing, with a stroke rhythm and oars hitting the water"): the oars follow
				-- the rower's hands (oars = "hero", Cut_Row's 24-frame cycle), each catch splashes, the boat surges per stroke
				{ id = "boat", kind = "rowboat", on = "cave", yaw = 0, rock = { 2, 3, 48 }, opt = { lantern = true }, oars = "hero", oarPeriod = 24,
					surge = { period = 24, amp = 0.55, pitch = 1.4, phase = 6 }, linear = true,
					path = { { 0, { 0, 0.4, -14 } }, { 96, { 0, 0.4, -34 } } } },
			},
			actors = {
				{ id = "hero", expr = { { 0, "Focused" } }, player = true, on = "boat", at = { 0, 0.2, 1.2 }, yaw = 180, clips = { { 0, "Cut_Row" } } },
			},
			cam = { { 0, { 0.6, 4, -3 }, { 0, 2.8, -38 }, 50, on = "cave" }, { 96, { 0.6, 4, -22 }, { 0, 2.8, -57 }, 50, on = "cave" } },
			beds = { { "CutBedCave", 1 }, { "CutBedRowboat", 0.9 } },
			sounds = { { 0, "AmbienceNight", 0.25 }, { 20, "CutRopeCreak", 0.35 }, { 68, "CutRopeCreak", 0.3, 1.1 } }, -- oar catches play from the oars
		},
		{ -- 2: the black market on the wharf street: hooded folk haggling, the hero walks in
			n = 2, from = 96, to = 168, pace = "twos", ones = {}, impact = {},
			anchor = { 0, 88 }, clock = 21,
			actors = {
				{ id = "buyer1", extra = "folk1", at = { -16, 0, -6 }, face = { -24, -6 }, clips = { { 96, "Cut_Haggle" } } },
				{ id = "seller1", extra = "folk4", at = { -25, 0, -6 }, face = { -16, -6 }, clips = { { 96, "Cut_Point" } } },
				{ id = "buyer2", extra = "folk3", at = { 16, 0, 4 }, face = { 25, 4 }, clips = { { 96, "Cut_ArmsCrossed" } } },
				{ id = "seller2", extra = "folk2", at = { 24, 0, 4 }, face = { 16, 4 }, clips = { { 96, "Cut_Haggle", 1.3 } } },
				{ id = "pair1", extra = "folk2", at = { 3, 0, -8 }, face = { 6, -11 }, clips = { { 96, "Cut_ArmsCrossed", 0.8 } }, look = { skin = "EABE96" } },
				{ id = "pair2", extra = "folk1", at = { 6, 0, -11 }, face = { 3, -8 }, clips = { { 96, "Cut_Haggle", 0.8 } }, look = { skin = "7C5236" } },
				-- cutscenes v3 (owner: "when walking in, the player carries a sack holding someone's head; Roblox-safe: a tied
				-- sack with a round bulge, no gore"): the catch of the night hangs from the right fist; heads turn
				{ id = "hero", expr = { { 96, "Neutral" } }, player = true, face = { 0, -10 }, hold = { R = "headsack" }, clips = { { 96, "Loco_Walk" } },
					path = { { 96, { -1, 0, 16 } }, { 168, { -1, 0, 6 } } } },
			},
			cam = { { 96, { -2, 13, 36 }, { -1, 3, -12 }, 52 }, { 168, { -2, 11.5, 31 }, { -1, 3, -12 }, 50 } },
			beds = { { "CutBedMarket", 1 }, { "CutBedShore", 0.3 } },
			sounds = { { 98, "BlkTalk", 0.25 }, { 108, "StepWood", 0.4 }, { 120, "Coin", 0.3 }, { 122, "StepWood", 0.4 }, { 136, "BlkTalk", 0.2 },
				{ 136, "StepWood", 0.4 }, { 150, "StepWood", 0.4 }, { 164, "StepWood", 0.4 } },
		},
		{ -- 3: a slow pan across the wanted board: our own captains' faces, some still in shadow (future targets)
			n = 3, from = 168, to = 288, pace = "twos", ones = {}, impact = {},
			anchor = { 30, 28 }, clock = 21,
			hide = { { at = { 0, 0, 0 }, r = 13, max = 24 } }, -- the island's own wanted wall: our board stands there
			props = {
				{ id = "board", kind = "board", at = { -0.6, 0, 1.0 }, face = { -20, 32 }, opt = { w = 20, h = 10 } },
				{ kind = "poster", on = "board", at = { -7.5, 9.6, -0.1 }, opt = { face = "captain", amount = "12,000" } },
				{ kind = "poster", on = "board", at = { -4.5, 9.8, -0.1 }, opt = { dark = true } },
				{ kind = "poster", on = "board", at = { -1.5, 9.5, -0.1 }, opt = { target = "BanditChief", amount = "8,000" } },
				{ kind = "poster", on = "board", at = { 1.5, 9.7, -0.1 }, opt = { face = "captain", amount = "800" } },
				{ kind = "poster", on = "board", at = { 4.5, 9.6, -0.1 }, opt = { dark = true } },
				{ kind = "poster", on = "board", at = { 7.5, 9.5, -0.1 }, opt = { face = "red", amount = "2,000" } },
				{ kind = "poster", on = "board", at = { -6.0, 6.0, -0.1 }, opt = { face = "red", amount = "1,500" } },
				{ kind = "poster", on = "board", at = { -3.0, 6.2, -0.1 }, opt = { face = "captain", amount = "40,000" } },
				{ kind = "poster", on = "board", at = { 0.0, 5.9, -0.1 }, opt = { dark = true } },
				{ kind = "poster", on = "board", at = { 3.0, 6.1, -0.1 }, opt = { face = "captain", amount = "5,500" } },
				{ kind = "poster", on = "board", at = { 6.0, 6.0, -0.1 }, opt = { face = "red", amount = "950" } },
				{ kind = "poster", on = "board", at = { -4.5, 2.6, -0.1 }, opt = { dark = true } },
				{ kind = "poster", on = "board", at = { -1.5, 2.6, -0.1 }, opt = { face = "red", amount = "700" } },
				{ kind = "poster", on = "board", at = { 1.5, 2.6, -0.1 }, opt = { face = "captain", amount = "9,000" } },
				{ kind = "poster", on = "board", at = { 4.5, 2.6, -0.1 }, opt = { face = "red", amount = "2,200" } },
			},
			actors = {
				{ id = "hero", expr = { { 168, "Focused" } }, player = true, on = "board", at = { -5.5, 0, -5.5 }, yaw = 165, clips = { { 168, "Loco_Idle" } } },
			},
			cam = { { 168, { -8.5, 8.4, -12.5 }, { -5, 6.4, 0 }, 46, on = "board" }, { 288, { -6, 8.2, -13 }, { 4.5, 6, 0 }, 44, on = "board" } }, -- run 4: higher (the hero's head filled a corner)
			beds = { { "CutBedMarket", 0.55 }, { "CutBedShore", 0.25 } },
			sounds = { { 176, "MapFlutter", 0.4 }, { 236, "MapFlutter2", 0.35 } },
		},
		{ -- 4: Old Gaff counts coins at his table, the hero's heavy bag drops in: coins fly
			n = 4, from = 288, to = 360, pace = "twos", ones = { { 310, 330 } }, impact = { 318 },
			anchor = { 12, 50 }, clock = 21,
			props = {
				{ id = "table", kind = "table", at = { 0, 0, 0 }, yaw = 0 },
				{ kind = "stool", at = { 0, 0, -2.4 } },
				{ kind = "coins", on = "table", at = { -1.2, 2.75, -0.4 }, opt = { stacks = 6 } },
				-- the bounty delivered: the tied sack thumps down on the counting table and the stacks jump
				{ kind = "headsack", on = "table", rot = { 20, 0, 15 }, show = { 306 },
					path = { { 306, { 0.6, 9.6, 0.6 } }, { 318, { 0.6, 4.75, 0.3 } } } },
				{ kind = "lantern", on = "table", at = { 2.0, 4.2, -0.8 } },
			},
			actors = {
				{ id = "gaff", expr = { { 288, "Smirk" } }, npc = "Old Gaff", at = { 0, 0, -2.4 }, yaw = 180, clips = { { 288, "Cut_CountCoins" } } },
			},
			fx = { { 318, "coins", on = "table", at = { 0.6, 3.0, 0.3 }, n = 26 } },
			cam = { { 288, { 3.2, 5.0, 3.0 }, { 0.2, 3.0, 0 }, 40 }, { 360, { 2.8, 4.7, 2.6 }, { 0.2, 3.0, 0 }, 37 } },
			beds = { { "CutBedMarket", 0.35 } },
			sounds = { { 292, "Coin", 0.35 }, { 300, "Coin", 0.35 }, { 318, "CutSackThud", 1 }, { 318, "ImpactThump", 0.6 }, { 320, "Coin", 0.7 }, { 324, "Coin", 0.5, 1.1 } },
		},
		{ -- 5: over the hero's shoulder: Gaff's grin
			n = 5, from = 360, to = 456, pace = "twos", ones = {}, impact = {},
			anchor = { 12, 50 }, clock = 21,
			who = "Old Gaff", line = "Small fry. Big heads pay big.", lineFrom = 372,
			props = {
				{ id = "table", kind = "table", at = { 0, 0, 0 }, yaw = 0 },
				{ kind = "stool", at = { 0, 0, -2.4 } },
				{ kind = "coins", on = "table", at = { -1.2, 2.75, -0.4 }, opt = { stacks = 6 } },
				{ kind = "headsack", on = "table", at = { -0.7, 3.7, 0.3 }, rot = { 0, 0, 80 } },
				{ kind = "lantern", on = "table", at = { 2.0, 4.2, -0.8 } },
			},
			actors = {
				{ id = "gaff", expr = { { 360, "Smirk" } }, npc = "Old Gaff", at = { 0, 0, -2.4 }, yaw = 180, clips = { { 360, "Cut_Grin" } } },
				{ id = "hero", expr = { { 360, "Neutral" } }, player = true, at = { -0.4, 0, 2.3 }, yaw = 0, clips = { { 360, "Loco_Idle" } } },
			},
			cam = { { 360, { -3.5, 5.4, 4.0 }, { 0, 4.6, -2.4 }, 38 }, { 456, { -3.1, 5.3, 3.4 }, { 0, 4.7, -2.4 }, 34 } },
			beds = { { "CutBedMarket", 0.35 } },
			sounds = { { 372, "BlkTalk", 0.4 }, { 400, "Coin", 0.4 } },
		},
		{ -- 6: Gaff nails a fresh poster to the board, the hero pulls it straight off
			n = 6, from = 456, to = 528, pace = "twos", ones = { { 462, 474 } }, impact = { 470 },
			anchor = { 30, 28 }, clock = 21,
			hide = { { at = { 0, 0, 0 }, r = 13, max = 24 } },
			props = {
				{ id = "board", kind = "board", at = { -0.6, 0, 1.0 }, face = { -20, 32 }, opt = { w = 20, h = 10 } },
				{ kind = "poster", on = "board", at = { -4.5, 6.0, -0.1 }, opt = { face = "captain", amount = "40,000" } },
				{ kind = "poster", on = "board", at = { 4.5, 6.1, -0.1 }, opt = { dark = true } },
				{ kind = "poster", on = "board", at = { -4.0, 2.6, -0.1 }, opt = { face = "red", amount = "700" } },
				{ kind = "poster", on = "board", at = { 3.5, 2.6, -0.1 }, opt = { face = "captain", amount = "9,000" } },
				{ kind = "poster", on = "board", at = { -0.4, 5.4, -0.35 }, rot = { 0, 0, 6 }, opt = { target = "BanditChief", amount = "8,000" },
					attach = { { 494, "hero", "LeftHand", { 0, -0.7, -0.6 }, { -70, 0, 10 } } } },
			},
			actors = {
				{ id = "gaff", npc = "Old Gaff", on = "board", at = { -2.6, 0, -2.2 }, yaw = 160, hold = { R = "hammer" }, clips = { { 456, "Cut_Hammer" } } },
				{ id = "hero", expr = { { 456, "Neutral" }, { 482, "Smirk" } }, player = true, on = "board", at = { 2.4, 0, -2.6 }, yaw = 215, clips = { { 456, "Loco_Idle" }, { 482, "Cut_TakePoster" } } },
			},
			cam = { { 456, { 0.8, 6.4, -12.5 }, { -0.2, 4.8, 0 }, 44, on = "board" }, { 528, { 0.6, 6.2, -11.0 }, { -0.2, 4.9, 0 }, 41, on = "board" } },
			beds = { { "CutBedMarket", 0.5 }, { "CutBedShore", 0.25 } },
			sounds = { { 470, "CutHammerNail", 1 }, { 470, "ImpactThump", 0.4 }, { 494, "CutPaperTear", 0.9 }, { 498, "MapFlutter", 0.6 } },
		},
		{ -- 7: the hero walks off down the wharf street, the poster in hand -> title card
			n = 7, from = 528, to = 600, pace = "twos", ones = {}, impact = {},
			anchor = { 0, 72 }, clock = 21,
			actors = {
				{ id = "hero", expr = { { 528, "Smirk" } }, player = true, yaw = 180, hold = { L = "poster_item" }, holdOpt = { L = { target = "BanditChief", amount = "8,000", tilt = 10 } },
					clips = { { 528, "Loco_Walk" } }, path = { { 528, { 0, 0, 0 } }, { 600, { 0, 0, 10 } } } },
			},
			cam = { { 528, { 3.5, 4.4, -10.5 }, { -0.2, 3.2, 4 }, 46 }, { 600, { 3.0, 4.6, -5 }, { -0.2, 3.4, 12 }, 44 } },
			beds = { { "CutBedShore", 0.45 }, { "CutBedMarket", 0.25 } },
			sounds = { { 532, "MapFlutter2", 0.4 }, { 540, "StepStone", 0.5 }, { 556, "StepStone", 0.5 }, { 552, "RewardLegend", 0.6 }, { 562, "MapFlutter", 0.3 },
				{ 572, "StepStone", 0.45 }, { 588, "StepStone", 0.45 } },
		},
	},
}

-- C2 Outlaw (Plan-OriginCutscenes 2.4, owner 7 Dec): the Navy prison ship wrecks on Shackle Reef at Rumhold's far tip;
-- the hero breaks out on their own, Rattle Jack waves them in. Rumhold since O2 0.1.129: x 1180, radius 260, the town
-- bay in front (+Z), the Marine hulk on the reef at the tip (-Z, local -30, -222), Rattle Jack's camp at (16, -102).
-- Shots 2-4 are a closed hold set built high above the open sea (anchorY), so nothing of the map shows in there.
local RUMHOLD = originFrame(1180, 420)
local OFF_TIP = { -40, -330 } -- open sea past the reef
CS.Extras.jailer = {
	shirt = "Open Jacket", pants = "Long Pants", shoes = "Boots", hat = "marine", hair = "Short", eyes = "Sharp", mouth = "Smirk",
	shirt1 = "2C3E78", shirt2 = "E8E8E0", pants1 = "1C1A22", pants2 = "1C1A22", shoes1 = "1C1A22", shoes2 = "1C1A22",
	hair1 = "2A2018", hair2 = "2A2018", skin = "C89470",
}
local MARINE_SHIP = { hull = "E8E8E4", band = "2850B4", sail = "F4F2EA", emblem = "MarineFlag", flag = "MarineFlag", wake = 1 }
local WRECK = { hull = "D8D8D2", band = "2850B4", sail = "E0DDD2", emblem = "MarineFlag", flag = "MarineFlag", flagTorn = true, broken = true, torn = true }
local CELL = { id = "cell", kind = "cell", at = { 0, 0, 0 }, abs = true, yaw = 0 }
local HOLD_Y = 260 -- the hold set's floor (world y)

CS.List.Outlaw = {
	origin = "Outlaw",
	title = "OUTLAW",
	line = "The law threw away the key. You found it.",
	frames = 720,
	frame = RUMHOLD,
	-- 0.1.197 (owner: "the spawn after character creation should follow the story"): where the first spawn lands, = where
	-- the last shot leaves the hero. Anchor units like the shots; look = a direction in the same frame, or lookNpc =
	-- an NPC role on the island to face (OriginService.SpawnCFrame)
	land = { at = { 10, -128 }, look = { -60, -141 } }, -- the camp's south edge, facing the hulk on the reef
	island = "ShackleReef",
	card = { from = 672 },
	whoColor = { ["Marine Jailer"] = Color3.fromRGB(130, 170, 255), ["Rattle Jack"] = Color3.fromRGB(255, 170, 80) },
	voices = { ["Marine Jailer"] = { voice = "2", pitch = 0.85, speed = 0.95 }, ["Rattle Jack"] = { voice = "4", pitch = 1.05, speed = 1.05 } },
	-- cutscenes v3: the storm score through the prison ship and the break-out, the outlaw theme from the wreck on
	music = { { 0, "CutMusicStorm", 0.8, 2 }, { 336, "CutMusicOutlaws", 1, 2.5 } },
	shots = {
		{ -- 1: wide, a night storm: the Navy prison ship (anchor + star sails, the navy flag) sails into frame broadside,
			-- ploughing through the swell with a white wake (cutscenes v3, owner: "the ship sails into frame")
			n = 1, from = 0, to = 96, pace = "twos", ones = {}, impact = {},
			anchor = OFF_TIP, sea = true, clock = 23, storm = 1, rain = 700, flashes = { 30, 74 },
			props = {
				-- along its heading (to 40, 160) from 140 studs back: the bow pokes in at the right edge, the hull crosses
				{ id = "ship", kind = "ship", abs = true, face = { 40, 160 }, rot = { 7, 0, -15 }, rock = { 4, 7, 60 }, linear = true,
					path = { { 0, { -33.6, 3, -135.8 } }, { 96, { 0, 3, 0 } } },
					opt = MARINE_SHIP },
			},
			-- side-on to the course, the lens pans with the ship as it comes in
			cam = { { 0, { -58, 13, 15 }, { -10, 8, -30 }, 42 }, { 96, { -54, 12, 13 }, { 0, 8, 0 }, 40 } },
			beds = { { "CutBedStormSurf", 1 }, { "CutBedRain", 0.6 } },
			sounds = { { 0, "WindGust", 0.8 }, { 2, "ShipCreak", 0.6 }, { 32, "CutThunder", 1 }, { 44, "CutHullGroan", 0.5 }, { 60, "CutRopeCreak", 0.5 },
				{ 76, "ThunderCrack", 0.7 } },
		},
		{ -- 2: in the hold, over the jailer's shoulder: the hero chained in the cell, the jailer points his baton
			n = 2, from = 96, to = 192, pace = "twos", ones = {}, impact = {},
			anchor = OFF_TIP, anchorY = HOLD_Y, clock = 23, fill = 0.4,
			who = "Marine Jailer", line = "Enjoy the ride. Next stop's the gallows.", lineFrom = 140,
			props = {
				CELL,
				{ kind = "cell_door", on = "cell", at = { -1.6, 0, -3 }, yaw = 0 },
				{ kind = "lantern", on = "cell", at = { -4.6, 6.6, -5 } }, -- off the camera line (it hid the hero)
			},
			actors = {
				{ id = "hero", expr = { { 96, "Dazed" }, { 150, "Angry" } }, player = true, on = "cell", at = { 0.9, 0, 6.4 }, yaw = 0, hold = { L = "shackle", R = "shackle" },
					clips = { { 96, "Cut_SitChained" }, { 150, "Cut_SitGlare" } } },
				{ id = "jailer", extra = "jailer", on = "cell", face = { 0.9, 6.4 }, hold = { R = "baton" },
					clips = { { 96, "Loco_Walk" }, { 132, "Cut_Point" } },
					path = { { 96, { -5.5, 0, -9 } }, { 132, { -0.6, 0, -5.6 } } } },
			},
			-- run 4: from the right (as the storyboard): the jailer on the left third, the hero behind the bars in view
			cam = { { 96, { 4.6, 5.4, -12.6 }, { 0.2, 3.0, 3.0 }, 50, on = "cell" }, { 192, { 4.0, 5.2, -11.6 }, { 0.4, 3.2, 3.4 }, 47, on = "cell" } },
			beds = { { "CutBedRain", 0.3 }, { "CutBedStormSurf", 0.35 } }, -- the storm through the hull
			sounds = { { 98, "StepWood", 0.5 }, { 104, "CutHullGroan", 0.4 }, { 110, "StepWood", 0.5 }, { 122, "StepWood", 0.5 }, { 140, "BlkTalk", 0.35 },
				{ 150, "CutChainRattle", 0.7 }, { 170, "CutRopeCreak", 0.35 } },
		},
		{ -- 3: the ship hits the reef: the whole set lurches, everything slides, the jailer cracks his head on the bars
			n = 3, from = 192, to = 240, pace = "twos", ones = {}, impact = { 196 },
			anchor = OFF_TIP, anchorY = HOLD_Y, clock = 23, fill = 0.4,
			props = {
				CELL,
				{ kind = "cell_door", on = "cell", at = { -1.6, 0, -3 }, yaw = 0 },
				{ kind = "keyring", on = "cell", at = { -0.4, 0.06, -4.2 }, yaw = 30, show = { 206 } },
				{ kind = "lantern", on = "cell", at = { 5.4, 1.6, -14 } }, -- slid to the far corner (it sat between the lens and the fight)
			},
			actors = {
				{ id = "hero", expr = { { 192, "Pain" } }, player = true, on = "cell", yaw = 0, hold = { L = "shackle", R = "shackle" }, clips = { { 192, "Cut_Thrown" } },
					path = { { 192, { 0.9, 0, 6.4 } }, { 206, { -1.2, 0, -1.4 } } } },
				{ id = "jailer", extra = "jailer", on = "cell", yaw = 160, hold = { R = "baton" }, clips = { { 192, "Cut_FallBack" } },
					path = { { 192, { -0.6, 0, -5.6 } }, { 204, { 1.8, 0, -4.4 } } } },
			},
			cam = { { 192, { 4.6, 4.2, 1.5 }, { -0.8, 3.0, -4 }, 54, on = "cell", roll = 17 }, { 240, { 4.4, 4.0, 1.2 }, { -0.8, 2.6, -4 }, 56, on = "cell", roll = 12 } },
			beds = { { "CutBedRain", 0.3 }, { "CutBedStormSurf", 0.5 } },
			sounds = { { 194, "ShipHit", 1 }, { 194, "CutWoodSplinter", 0.8 }, { 196, "CutHullGroan", 0.9 }, { 198, "CutChainRattle", 0.9, 0.9 },
				{ 204, "HammerThud", 0.8 }, { 206, "CutKeysJingle", 0.7 }, { 208, "StepWood", 0.5 } },
		},
		{ -- 4: the keys slid close: the hero hooks them, unlocks the cell; the jailer gets up and swings -> duck + uppercut
			n = 4, from = 240, to = 336, pace = "twos", ones = { { 300, 330 } }, impact = { 318 },
			anchor = OFF_TIP, anchorY = HOLD_Y, clock = 23, fill = 0.4,
			props = {
				CELL,
				{ kind = "cell_door", on = "cell", at = { -1.6, 0, -3 }, yaw = 0, show = { 240, 280 } },
				{ kind = "cell_door", on = "cell", at = { -1.6, 0, -3 }, yaw = -100, show = { 280 } },
				{ kind = "keyring", attach = { { 256, "hero", "RightHand", { 0, -0.5, -0.2 } } }, at = { -0.4, 0.06, -4.2 }, on = "cell", yaw = 30 },
				{ kind = "lantern", on = "cell", at = { 5.4, 1.6, -14 } }, -- slid to the far corner (it sat between the lens and the fight)
			},
			actors = {
				{ id = "hero", expr = { { 240, "Focused" }, { 300, "Angry" } }, player = true, on = "cell", yaw = 0, hold = { L = "shackle", R = "shackle" },
					clips = { { 240, "Cut_ReachKeys" }, { 262, "Cut_Unlock" }, { 282, "Loco_Walk" }, { 300, "Cut_Counter" } },
					path = { { 240, { -0.6, 0, -1.8 } }, { 262, { -0.6, 0, -1.8 } }, { 266, { 0.6, 0, -2.2 } }, { 282, { 0.6, 0, -2.2 } }, { 300, { 0.3, 0, -5.9 } } } },
				{ id = "jailer", extra = "jailer", on = "cell", hold = { R = "baton" },
					clips = { { 240, "Cut_SitFallen" }, { 266, "Cut_GetUp" }, { 296, "Cut_BatonSwing" }, { 318, "Cut_Knocked" } },
					turn = { { 240, 160 }, { 286, 180 } },
					path = { { 240, { 1.8, 0, -4.4 } }, { 286, { 1.8, 0, -4.4 } }, { 296, { 0.4, 0, -8.8 } }, { 318, { 0.4, 0, -8.8 } }, { 330, { 0.6, 0, -11.0 } } } },
			},
			-- run 4: from the left at floor level (from the right the lens sat inside the fallen jailer)
			cam = { { 240, { -7.0, 1.6, -9.6 }, { -0.4, 0.8, -3.4 }, 56, on = "cell" }, { 262, { -7.2, 3.4, -11.6 }, { 0.2, 2.4, -3.0 }, 56, on = "cell" },
				{ 296, { 7.2, 4.2, -7.4 }, { 0.3, 3.0, -7.4 }, 70, on = "cell" }, { 336, { 7.2, 4.0, -8.2 }, { 0.3, 2.6, -8.4 }, 66, on = "cell" } }, -- side profile for the fight (wide: the hold is only 16 studs across)
			beds = { { "CutBedRain", 0.3 }, { "CutBedStormSurf", 0.35 } },
			sounds = { { 246, "CutChainRattle", 0.6 }, { 256, "CutKeysJingle", 0.9 }, { 264, "CutKeysJingle", 0.6, 1.15 }, { 276, "CutCellDoor", 0.9 },
				{ 286, "StepWood", 0.5 }, { 296, "StepWood", 0.5 }, { 304, "Whoosh", 0.8 }, { 318, "PunchHeavy", 1 }, { 320, "CutChainRattle", 0.7 },
				{ 326, "HammerThud", 0.7 } },
		},
		{ -- 5: up on the tilted deck of the wreck, rain, the torn navy flag; across the reef the lights of Rumhold
			n = 5, from = 336, to = 456, pace = "twos", ones = {}, impact = {},
			anchor = { -70, -275 }, sea = true, clock = 23, storm = 1, rain = 700, flashes = { 380, 430 }, fill = 0.6,
			props = {
				{ id = "ship", kind = "ship", at = { 0, 1.5, 0 }, abs = true, face = { 24, 138 }, rot = { 6, 0, 13 }, opt = WRECK },
				{ kind = "town_lights", at = { 24, 0, 138 }, face = { 0, 0 }, opt = { n = 9 } },
			},
			actors = {
				{ id = "hero", expr = { { 336, "Determined" } }, player = true, on = "ship", yaw = 0, hold = { L = "shackle", R = "shackle" },
					clips = { { 336, "Loco_Walk" }, { 376, "Cut_LookOut" } },
					path = { { 336, { 3.4, -3.2, 11 } }, { 360, { 3.4, 0.25, 9.5 } }, { 376, { 3.4, 0.25, 8 } } } },
			},
			cam = { { 336, { 7.5, 6.5, 19 }, { 3.2, 2.4, 6 }, 48, on = "ship" }, { 376, { 9.0, 10, 27 }, { 0.5, 4.5, -24 }, 46, on = "ship" }, -- run 4: further back
				{ 456, { 9.5, 11, 29 }, { 0.5, 5.0, -24 }, 44, on = "ship" } },
			beds = { { "CutBedStormSurf", 1 }, { "CutBedRain", 0.8 } },
			sounds = { { 336, "WindGust", 0.7 }, { 340, "StepWood", 0.5 }, { 352, "StepWood", 0.5 }, { 362, "CutHullGroan", 0.6 }, { 382, "CutThunder", 0.9 },
				{ 404, "CutRopeCreak", 0.4 }, { 432, "ThunderCrack", 0.6 } },
		},
		{ -- 6: low angle: Rattle Jack on a wet rock, lantern up, waving the hero over
			n = 6, from = 456, to = 576, pace = "twos", ones = {}, impact = {},
			anchor = { 16, -102 }, clock = 23, storm = 1, rain = 600,
			who = "Rattle Jack", line = "Lookin' for a way out? Rumhold takes anyone the law won't.", lineFrom = 480,
			props = {
				{ kind = "rock", at = { 0, 2.6, 0 }, yaw = 0, opt = { size = 6, seed = 11 } },
			},
			actors = {
				{ id = "jack", expr = { { 456, "Smile" } }, npc = "Rattle Jack", at = { 0, 2.6, 0 }, face = { -3.6, 9.5 }, hold = { R = "lantern" }, clips = { { 456, "Cut_LanternWave" } } },
			},
			cam = { { 456, { -3.6, 1.6, 9.5 }, { 0, 7.8, 0 }, 50, snap = true }, { 576, { -3.2, 1.8, 8.6 }, { 0, 8.0, 0 }, 47, snap = true } },
			beds = { { "CutBedRain", 0.8 }, { "CutBedShore", 0.6 } },
			sounds = { { 458, "WindGust", 0.5 }, { 482, "BlkTalk", 0.35 } },
		},
		{ -- 7: a wet WANTED poster (the navy seal, the hero's face, 5,000) slaps onto a post; the hero tears it off
			n = 7, from = 576, to = 648, pace = "twos", ones = {}, impact = {},
			anchor = { 4, -86 }, clock = 23, storm = 1, rain = 800, fill = 0.8, -- run 4: in the camp clearing (40, -110 was against a slope)
			props = {
				{ id = "post", kind = "post", at = { 0, 0, 0 }, yaw = 0 },
				{ kind = "poster", on = "post", at = { 0.1, 3.3, -0.6 }, rot = { 0, 0, -9 }, show = { 576, 616 },
					opt = { seal = true, amount = "5,000", target = "hero", paper = "D8C8A0" } }, -- your own face, your own name
				{ kind = "poster_item", attach = { { 616, "hero", "LeftHand", { 0, -0.4, -0.2 } } }, show = { 616 },
					opt = { seal = true, amount = "5,000", target = "hero", paper = "D8C8A0", tilt = 6 } },
				{ kind = "lantern", on = "post", at = { -0.9, 6.4, -0.6 } },
			},
			actors = {
				{ id = "hero", expr = { { 576, "Neutral" }, { 604, "Smirk" } }, player = true, on = "post", at = { 2.3, 0, -1.9 }, face = { 0.1, -0.6 }, hold = { R = "shackle" }, clips = { { 576, "Loco_Idle" }, { 604, "Cut_TakePoster" } } },
			},
			cam = { { 576, { -2.6, 5.0, -14.0 }, { 0.9, 3.4, -1.0 }, 44, on = "post" }, { 648, { -2.0, 5.0, -13.0 }, { 1.0, 3.4, -1.0 }, 42, on = "post" } }, -- 0.1.172: 13 studs back (the hero filled the frame)
			beds = { { "CutBedRain", 1 }, { "CutBedShore", 0.4 } },
			sounds = { { 580, "CutPaperFlutter", 0.6 }, { 604, "CutChainRattle", 0.4 }, { 616, "CutPaperTear", 0.9 }, { 624, "CutPaperFlutter", 0.4 } },
		},
		{ -- 8: the hero crumples it and hurls it into the sea, the wrecked hulk on the reef behind -> title card
			n = 8, from = 648, to = 720, pace = "twos", ones = { { 650, 662 } }, impact = {},
			anchor = { 10, -128 }, clock = 23, storm = 1, rain = 700, fill = 0.8, -- the camp's south edge, the hulk ahead
			props = {
				{ kind = "paper_ball", attach = { { 648, "hero", "RightHand", { 0, -0.5, -0.2 } } }, show = { 648, 662 } },
				{ kind = "paper_ball", show = { 662 }, linear = true, path = { { 662, { -3.1, 6.6, -7.4 } }, { 672, { -6.6, 8.5, -15.6 } }, { 700, { -14.8, -2, -35 } } } },
			},
			actors = {
				{ id = "hero", expr = { { 648, "Grim" } }, player = true, at = { 0, 0, 0 }, face = { -60, -141 }, hold = { L = "shackle" }, clips = { { 648, "Cut_Throw" } } },
			},
			cam = { { 648, { 9.5, 7.5, 10.0 }, { -5.5, 3.6, -12.9 }, 48, snap = true }, { 720, { 9.8, 7.7, 10.5 }, { -5.5, 3.8, -12.9 }, 46, snap = true } }, -- 0.1.171: further back (the head filled the frame)
			beds = { { "CutBedRain", 0.8 }, { "CutBedStormSurf", 0.6 } },
			sounds = { { 650, "CutPaperCrumple", 0.9 }, { 662, "Whoosh", 0.7 }, { 672, "RewardLegend", 0.6 }, { 700, "Splash", 0.3 } },
		},
	},
}

-- C2 Relic Seeker (Plan-OriginCutscenes 2.5, owner 7 Dec): the hero is a student of the old tide-script at the Inkwell
-- library; Professor Quill (green afro, white beard) shows them a mark is a tide, not a word; the Navy (0.1.182) raids the
-- library and take every book and rubbing; Quill saved one thing, the hero's notebook. The library stands on the
-- hill tier at Inkwell local (0, -44), its door facing +Z. Shots 2-5 and 7 are a closed reading-room set built high
-- above the island (anchorY), like the Outlaw hold.
local INKWELL = originFrame(850, 1150)
local LIBRARY = { 0, -44 }
local LIB_FRONT = { 0, -26 } -- the hill top in front of the library door
local LIB_Y = 300 -- the reading-room set's floor (world y)
-- 0.1.182 (owner): the raiders are Navy, sent by the World Government (0.1.186, owner: the power above the Navy) to take every record of the old history
CS.Extras.navy1 = { -- officer in the navy coat
	shirt = "Open Jacket", pants = "Long Pants", shoes = "Boots", hat = "marine", hair = "Short", eyes = "Sharp", mouth = "Scowl",
	shirt1 = "2C3E78", shirt2 = "E8E8E0", pants1 = "1C1A22", pants2 = "1C1A22", shoes1 = "1C1A22", shoes2 = "1C1A22", hair1 = "2A2018", skin = "C89470",
}
CS.Extras.navy2 = { -- ratings in sailor stripes
	shirt = "Sailor Stripes", pants = "Long Pants", shoes = "Boots", hat = "marine", hair = "Short", eyes = "Stern", mouth = "Flat",
	shirt1 = "F4F4F0", shirt2 = "2C468C", pants1 = "F4F4F0", pants2 = "F4F4F0", shoes1 = "1C1A22", shoes2 = "1C1A22", hair1 = "1C1A22", skin = "A06C48",
}
CS.Extras.navy3 = {
	shirt = "Sailor Stripes", pants = "Long Pants", shoes = "Boots", hat = "marine", hair = "Messy", eyes = "Thug", mouth = "Snarl",
	shirt1 = "F4F4F0", shirt2 = "2C468C", pants1 = "F4F4F0", pants2 = "F4F4F0", shoes1 = "1C1A22", shoes2 = "1C1A22", hair1 = "462C1E", skin = "D6A478",
}
CS.Extras.silhouette = { -- pure black against the moon / the night window
	shirt = "Hoodie", pants = "Baggy", shoes = "Boots", hat = "hood", hatColor = "050507", hair = "Short", eyes = "Closed", mouth = "Flat",
	shirt1 = "050507", shirt2 = "050507", pants1 = "050507", pants2 = "050507", shoes1 = "050507", shoes2 = "050507",
	hair1 = "050507", hair2 = "050507", eyes1 = "050507", eyes2 = "050507", skin = "050507",
}
CS.Extras.navy_sil = { -- the same, with a Navy cap's flat top + brim (Relic Seeker shots 4 and 6); flat = unlit black (0.1.189)
	flat = true, shirt = "Open Jacket", pants = "Long Pants", shoes = "Boots", hat = "marine", hatColor = "050507", hair = "Short", eyes = "Closed", mouth = "Flat",
	shirt1 = "050507", shirt2 = "050507", pants1 = "050507", pants2 = "050507", shoes1 = "050507", shoes2 = "050507",
	hair1 = "050507", hair2 = "050507", eyes1 = "050507", eyes2 = "050507", skin = "050507",
}
local function room(o)
	return { id = "room", kind = "library_room", at = { 0, 0, 0 }, abs = true, yaw = 0, opt = o, show = o and o.show }
end
local BLACK_SACK = { R = { color = "050507" } }
local SIL_SACK = { R = { color = "040406", flat = true, shoulder = true } } -- 0.1.189: unlit, slung over the shoulder

CS.List.RelicSeeker = {
	origin = "RelicSeeker",
	title = "RELIC SEEKER",
	line = "The sea remembers what people forget.",
	frames = 576,
	frame = INKWELL,
	-- 0.1.197 (owner: "the spawn after character creation should follow the story"): where the first spawn lands, = where
	-- the last shot leaves the hero. Anchor units like the shots; look = a direction in the same frame, or lookNpc =
	-- an NPC role on the island to face (OriginService.SpawnCFrame)
	land = { at = { 0, -21.3 }, look = { 0, 1 } }, -- outside the library door, running on down the hill
	island = "InkwellIsle",
	card = { from = 528 },
	whoColor = { ["Professor Quill"] = Color3.fromRGB(130, 230, 140), ["Marine Officer"] = Color3.fromRGB(130, 170, 255) },
	voices = { ["Professor Quill"] = { voice = "1", pitch = 0.85, speed = 0.9 }, ["Marine Officer"] = { voice = "2", pitch = 0.9, speed = 0.95 } },
	-- cutscenes v3: a quiet mystery score for the study, dead silence when the candles go out, the chase cue for the
	-- raid, then the hopeful dawn theme when Quill hands the notebook over
	music = { { 0, "CutMusicMystery", 1, 2.5 }, { 240, false, 1, 0.6 }, { 288, "CutMusicChase", 1, 0.3 }, { 480, "CutMusicDawn", 1, 2.5 } },
	shots = {
		{ -- 1: wide, dusk: the library on its hill under an ink-blue sky, warm lamplight in the windows
			n = 1, from = 0, to = 72, pace = "twos", ones = {}, impact = {},
			anchor = LIBRARY, clock = 18.7, -- 0.1.175: sunset, not night blue
			-- cutscenes v3: two gulls glide home across the frame, so the wide shot is never a still
			props = {
				{ kind = "gull", scale = 2.4, flap = true, rot = { 0, 0, 14 }, face = { -220, 10 }, linear = true,
					path = { { 0, { 30, 16, 62 } }, { 72, { -14, 21, 52 } } } },
				{ kind = "gull", scale = 2.1, flap = true, rot = { 0, 0, -10 }, face = { -220, 30 }, linear = true,
					path = { { 0, { 40, 20, 70 } }, { 72, { -2, 24, 62 } } } },
			},
			cam = { { 0, { 62, 26, 118 }, { 0, -2, 0 }, 40, snap = true }, { 72, { 56, 24, 108 }, { 0, -1, 0 }, 38, snap = true } }, -- 0.1.175: the whole library + open door (was cut by the hill)
			beds = { { "CutBedShore", 0.6 }, { "CutBedCrickets", 0.6 } },
			sounds = { { 0, "WindGust", 0.45 }, { 10, "CutGullSquawk", 0.35 }, { 18, "Bell", 0.22 }, { 50, "Bell", 0.16 } },
		},
		{ -- 2: close on the reading table: the hero with a glass over a stone rubbing, then writing the reading down
			n = 2, from = 72, to = 168, pace = "twos", ones = {}, impact = {},
			anchor = LIBRARY, anchorY = LIB_Y, clock = 21, interior = true,
			props = {
				room(),
				{ kind = "books", on = "room" },
				{ kind = "window_glass", on = "room" },
				{ kind = "lib_door", on = "room" },
				{ kind = "wall_chart", on = "room", at = { -3.75, 6.6, 7.85 } },
				{ id = "table", kind = "table", on = "room", at = { -3, 0, 0 }, yaw = 0, opt = { w = 5, d = 3.2 } },
				{ kind = "stool", on = "table", at = { 0, 0, 2.4 } },
				{ kind = "rubbing", on = "table", at = { -0.4, 2.76, 0 }, yaw = 180, opt = { seed = 5 } },
				{ kind = "notebook_open", on = "table", at = { 1.5, 2.76, 0.8 }, yaw = 165 },
				{ kind = "candle", on = "table", at = { -2.0, 2.75, -0.9 } },
				{ kind = "quill", on = "table", at = { 1.9, 2.8, 0.2 }, rot = { 0, 0, 84 }, show = { 72, 120 } },
				{ kind = "quill", attach = { { 120, "hero", "RightHand", { 0, -0.3, 0 }, { -40, 0, 0 } } }, show = { 120 } },
				{ kind = "magnifier", attach = { { 72, "hero", "RightHand", { 0, -0.35, -0.1 }, { -80, 0, 0 } } }, show = { 72, 120 } },
				{ kind = "magnifier", on = "table", at = { -0.9, 2.8, -0.7 }, rot = { 90, 0, 0 }, show = { 120 } },
			},
			actors = {
				{ id = "hero", expr = { { 72, "Focused" } }, player = true, on = "table", at = { 0, 0, 2.4 }, yaw = 0, clips = { { 72, "Cut_Study" }, { 120, "Cut_Write" } } },
			},
			cam = { { 72, { 13.0, 6.6, -3.6 }, { -0.2, 2.9, 0.9 }, 33, on = "table" }, { 168, { 11.8, 6.0, -3.0 }, { -0.2, 3.0, 0.9 }, 30, on = "table" } }, -- 0.1.175: across the room (the voxel head filled a close lens)
			beds = { { "CutBedCrickets", 0.25 } },
			sounds = { { 76, "CutPageTurn", 0.6 }, { 122, "CutScribble", 0.6 }, { 146, "CutScribble", 0.5, 1.08 } },
		},
		{ -- 3: over Professor Quill's shoulder: he taps one mark, it glows, and the route on the wall chart lights up
			n = 3, from = 168, to = 240, pace = "twos", ones = {}, impact = {},
			anchor = LIBRARY, anchorY = LIB_Y, clock = 21, interior = true,
			who = "Professor Quill", line = "That mark is a tide, not a word. Read it again.", lineFrom = 178,
			props = {
				room(),
				{ kind = "books", on = "room" },
				{ kind = "window_glass", on = "room" },
				{ kind = "lib_door", on = "room" },
				{ kind = "wall_chart", on = "room", at = { -3.75, 6.6, 7.85 }, show = { 168, 210 } },
				{ kind = "wall_chart", on = "room", at = { -3.75, 6.6, 7.85 }, opt = { glow = true }, show = { 210 } },
				{ id = "table", kind = "table", on = "room", at = { -3, 0, 0 }, yaw = 0, opt = { w = 5, d = 3.2 } },
				{ kind = "stool", on = "table", at = { 0, 0, 2.4 } },
				{ kind = "rubbing", on = "table", at = { -0.4, 2.76, 0 }, yaw = 180, opt = { seed = 5 }, show = { 168, 204 } },
				{ kind = "rubbing", on = "table", at = { -0.4, 2.76, 0 }, yaw = 180, opt = { seed = 5, glow = true }, show = { 204 } },
				{ kind = "notebook_open", on = "table", at = { 1.5, 2.76, 0.8 }, yaw = 165 },
				{ kind = "candle", on = "table", at = { -2.0, 2.75, -0.9 } },
				{ kind = "quill", attach = { { 168, "hero", "RightHand", { 0, -0.3, 0 }, { -40, 0, 0 } } } },
				{ kind = "magnifier", on = "table", at = { -0.9, 2.8, -0.7 }, rot = { 90, 0, 0 } },
			},
			actors = {
				{ id = "prof", expr = { { 168, "Focused" } }, npc = "Professor Quill", on = "table", at = { 1.6, 0, -2.3 }, face = { -0.4, 0 }, clips = { { 168, "Cut_PointDown" } } },
				{ id = "hero", expr = { { 168, "Focused" }, { 204, "Surprised" } }, player = true, on = "table", at = { 0, 0, 2.4 }, yaw = 0, clips = { { 168, "Cut_Write" }, { 204, "Cut_SitSurprised" } } },
			},
			cam = { { 168, { -2.6, 8.4, -10.8 }, { 0, 4.4, 2.4 }, 38, on = "table" }, { 240, { -2.5, 8.4, -10.6 }, { 0, 4.5, 2.5 }, 37, on = "table" } }, -- 0.1.175: Quill + hero + the chart behind
			beds = { { "CutBedCrickets", 0.25 } },
			sounds = { { 170, "CutScribble", 0.4 }, { 180, "BlkTalk", 0.35 }, { 204, "CardChime", 0.6 }, { 210, "MagicCast", 0.4 } },
		},
		{ -- 4: the window: the candles gutter out, shadows of several men slide across the glass. Not a sound.
			n = 4, from = 240, to = 288, pace = "twos", ones = {}, impact = {},
			anchor = LIBRARY, anchorY = LIB_Y, clock = 21, interior = true,
			props = {
				room({ show = { 240, 256 } }),
				room({ dark = true, show = { 256 } }),
				{ kind = "books", on = "room" },
				{ kind = "window_glass", on = "room" },
				{ id = "desk", kind = "desk_small", on = "room", at = { 10.1, 0, -1 } },
				{ kind = "candle", on = "desk", at = { 0, 1.9, 0.8 }, show = { 240, 256 } },
				{ kind = "candle", on = "desk", at = { 0, 1.9, -1.0 }, show = { 240, 256 } },
				{ kind = "candle", on = "desk", at = { 0, 1.9, 0.8 }, opt = { out = true }, show = { 256 } },
				{ kind = "candle", on = "desk", at = { 0, 1.9, -1.0 }, opt = { out = true }, show = { 256 } },
			},
			actors = {
				{ id = "sh1", extra = "navy_sil", on = "room", yaw = 0, clips = { { 240, "Loco_Walk" } },
					path = { { 240, { 14.5, 0, 3.5 } }, { 288, { 14.5, 0, -1.5 } } } },
				-- cutscenes v3: the whole file slides past the glass, not one walker and two statues
				{ id = "sh2", extra = "navy_sil", on = "room", yaw = 0, clips = { { 240, "Loco_Walk", 0.95 } },
					path = { { 240, { 15.2, 0, 1.0 } }, { 288, { 15.2, 0, -4.2 } } } },
				{ id = "sh3", extra = "navy_sil", on = "room", yaw = 0, hold = { R = "sack" }, holdOpt = BLACK_SACK, clips = { { 240, "Loco_Walk", 1.05 } },
					path = { { 240, { 15.6, 0, 6.5 } }, { 288, { 15.6, 0, 1.6 } } } },
			},
			cam = { { 240, { 3.5, 2.6, -6.5 }, { 11, 4.4, -1.0 }, 46, on = "room" }, { 288, { 4.2, 2.8, -6.0 }, { 11, 4.3, -1.0 }, 44, on = "room" } }, -- 0.1.174: lower (the candles were cut off)
			beds = { { "CutBedCrickets", 0.5 } }, -- the score stops dead: only the night outside
			sounds = { { 254, "CutCandleOut", 0.9 }, { 258, "CutCandleOut", 0.6, 1.1 }, { 262, "WindGust", 0.3 }, { 268, "StepStone", 0.15 }, { 278, "StepStone", 0.15 } },
		},
		{ -- 5: CRASH: a Navy raid (0.1.182, was Tomb Robbers) through the window and the door, shelves swept into sacks; the hero is shoved down,
			-- Quill stands his ground in front of the table with the hero's notebook clutched to his chest
			n = 5, from = 288, to = 408, pace = "twos", ones = { { 292, 360 } }, impact = { 296 },
			anchor = LIBRARY, anchorY = LIB_Y, clock = 21, interior = true, fill = 0.6, -- 0.1.178: warm fill (the lamp alone left the fight in the dark)
			props = {
				room(),
				{ kind = "books", on = "room", show = { 288, 372 } },
				{ kind = "books", on = "room", opt = { few = true, n = 12 }, show = { 372 } },
				{ kind = "window_glass", on = "room", show = { 288, 296 } },
				{ kind = "lib_door", on = "room", show = { 288, 300 } },
				{ kind = "lib_door", on = "room", opt = { open = true }, show = { 300 } },
				{ id = "desk", kind = "desk_small", on = "room", at = { 10.1, 0, -1 } },
				{ kind = "candle", on = "desk", at = { 0, 1.9, 0.8 }, opt = { out = true } },
				{ kind = "wall_chart", on = "room", at = { -3.75, 6.6, 7.85 } },
				{ id = "table", kind = "table", on = "room", at = { -3, 0, 0 }, yaw = 0, opt = { w = 5, d = 3.2 } },
				{ kind = "stool", on = "table", at = { 0, 0, 2.4 }, show = { 288, 332 } },
				{ kind = "stool", on = "table", at = { -0.6, 0.3, 3.6 }, rot = { 90, 0, 20 }, show = { 332 } },
				{ kind = "rubbing", on = "table", at = { -0.4, 2.76, 0 }, yaw = 180, opt = { seed = 5 }, show = { 288, 352 } },
				{ kind = "notebook_open", on = "table", at = { 1.5, 2.76, 0.8 }, yaw = 165, show = { 288, 300 } },
				{ kind = "notebook", attach = { { 300, "prof", "LeftHand", { 0, -0.4, -0.2 } } }, show = { 300 } },
				{ kind = "candle", on = "table", at = { -2.0, 2.75, -0.9 }, opt = { out = true } },
				{ kind = "papers_floor", on = "room", at = { -1, 0, -2 }, opt = { n = 14, r = 6 }, show = { 344 } },
			},
			actors = {
				{ id = "rob1", extra = "navy1", on = "room", hold = { L = "sack" }, turn = { { 288, 90 }, { 306, 90 }, { 318, 180 } },
					clips = { { 288, "Cut_Leap" }, { 306, "Loco_Run" }, { 320, "Cut_Sweep" } },
					path = { { 288, { 16, 1.6, -1 } }, { 296, { 12.4, 2.4, -1 } }, { 306, { 8.6, 0, -1 } }, { 320, { 6.8, 0, 5.4 } } } },
				{ id = "rob2", extra = "navy2", on = "room", hold = { L = "sack" }, turn = { { 288, 180 }, { 300, 180 }, { 312, 120 }, { 326, 90 } },
					clips = { { 288, "Loco_Idle" }, { 300, "Loco_Run" }, { 326, "Cut_Sweep" } },
					path = { { 288, { 4.5, 0, -16 } }, { 300, { 4.5, 0, -15 } }, { 312, { 0, 0, -9 } }, { 326, { -7.4, 0, -7 } } } },
				-- 0.1.189 (owner: he ran straight through Quill): round the table end, a shove that knocks Quill aside, out the door
				{ id = "rob3", extra = "navy3", on = "room", hold = { R = "sack" },
					turn = { { 288, 180 }, { 306, 180 }, { 318, 145 }, { 336, 145 }, { 350, 300 }, { 356, 360 }, { 364, 360 }, { 370, 342 } },
					clips = { { 288, "Loco_Idle" }, { 306, "Loco_Run" }, { 328, "Cut_Give" }, { 340, "Loco_Idle" }, { 352, "Cut_CarrySack" },
						{ 357, "Cut_Give" }, { 366, "Cut_CarrySack" } },
					path = { { 288, { 4.6, 0, -17 } }, { 306, { 4.6, 0, -15 } }, { 328, { -1.6, 0, 1.6 } }, { 352, { -1.4, 0, 1.2 } },
						{ 358, { 0.6, 0, 0.5 } }, { 364, { 0.5, 0, -0.4 } }, { 408, { 4.5, 0, -13.5 } } } },
				{ id = "hero", expr = { { 288, "Focused" }, { 298, "Surprised" }, { 332, "Pain" }, { 346, "Dazed" } }, player = true, on = "room", turn = { { 288, 0 }, { 300, 0 }, { 306, 120 } },
					clips = { { 288, "Cut_Study" }, { 298, "Cut_Startle" }, { 332, "Cut_Thrown" }, { 346, "Cut_SitFallen" } },
					path = { { 288, { -3, 0, 2.4 } }, { 298, { -3, 0, 2.4 } }, { 304, { -3, 0, 3.6 } }, { 332, { -3, 0, 3.6 } }, { 344, { -7.2, 0, 1.4 } } } }, -- 0.1.174: lands beside the table (was hidden behind it)
				{ id = "prof", expr = { { 288, "Fear" } }, npc = "Professor Quill", on = "room", turn = { { 288, 140 }, { 300, 120 }, { 360, 120 }, { 368, 150 } },
					clips = { { 288, "Cut_PointDown" }, { 300, "Cut_Shield" }, { 361, "Cut_Startle" }, { 374, "Cut_Shield" } },
					path = { { 288, { -1.4, 0, -2.3 } }, { 300, { -1.4, 0, -2.3 } }, { 310, { 0.2, 0, -1.6 } }, { 361, { 0.2, 0, -1.6 } },
						{ 368, { 3.4, 0, -1.0 } } } }, -- 0.1.189: shoved aside to the left of the frame, the notebook still clutched
			},
			fx = {
				{ 296, "shards", on = "room", at = { 10.6, 4.8, -1 }, n = 46 },
				{ 316, "books", on = "room", at = { 6.8, 5.5, 6.6 }, n = 18 },
				{ 320, "papers", on = "room", at = { 6, 4, 4 }, n = 12 },
				{ 330, "books", on = "room", at = { -8.6, 5, -7 }, n = 18 },
				{ 340, "papers", on = "room", at = { -2, 3.5, 2 }, n = 14 },
				{ 366, "papers", on = "room", at = { -7, 5, -4 }, n = 10 },
			},
			cam = { { 288, { -3.0, 5.6, -11.5 }, { 3.0, 3.6, 1.5 }, 58, on = "room", roll = -10 }, { 312, { -2.6, 7.4, -11.3 }, { -0.2, 2.9, 2.0 }, 57, on = "room", roll = -6 },
				{ 332, { -2.0, 9.0, -11.0 }, { -1.6, 2.4, 2.4 }, 56, on = "room", roll = -3 }, { 408, { -1.8, 8.6, -10.4 }, { -1.4, 2.6, 2.2 }, 54, on = "room", roll = -2 } }, -- 0.1.180: rises over Quill for the shove (he hid it)
			sounds = { { 296, "CutGlassBreak", 1 }, { 296, "ImpactThump", 0.8 }, { 300, "CutDoorKick", 1 }, { 302, "CutYells", 0.6 },
				{ 316, "CutBooksFall", 0.9 }, { 330, "CutBooksFall2", 0.9 }, { 344, "CutPaperDrop", 0.7 }, { 316, "MapFlutter", 0.6 },
				{ 330, "PunchHit", 0.6 }, { 361, "PunchHit", 0.5 }, { 366, "StepWood", 0.5 }, { 332, "MapFlutter2", 0.5 }, { 344, "ImpactThump", 0.6 }, { 366, "MapFlutter", 0.4 }, { 376, "StepWood", 0.5 }, { 392, "StepWood", 0.5 } },
		},
		{ -- 6: low angle, the full moon: the Navy raiders in black silhouette (caps), sacks on their shoulders, file over the hill
			n = 6, from = 408, to = 480, pace = "twos", ones = {}, impact = {},
			anchor = LIB_FRONT, clock = 22.5, fill = 0, -- 0.1.189: no camera fill (it lit the silhouettes blue)
			who = "Marine Officer", line = "Orders from the World Government: every page, every rubbing. This history never happened.", lineFrom = 414,
			props = {
				{ kind = "moon", at = { -4, 30, 170 }, abs = true, yaw = 0, opt = { r = 26 } },
			},
			actors = {
				{ id = "sh1", extra = "navy_sil", yaw = 90, hold = { R = "sack" }, holdOpt = SIL_SACK, clips = { { 408, "Cut_CarrySack" } },
					path = { { 408, { 2, 0, 23 } }, { 480, { -16, 0, 23 } } } },
				{ id = "sh2", extra = "navy_sil", yaw = 90, hold = { R = "sack" }, holdOpt = SIL_SACK, clips = { { 408, "Cut_CarrySack", 1.1 } },
					path = { { 408, { 6.5, 0, 24 } }, { 480, { -11.5, 0, 24 } } } },
				{ id = "sh3", extra = "navy_sil", yaw = 90, hold = { R = "sack" }, holdOpt = SIL_SACK, clips = { { 408, "Cut_CarrySack", 0.95 } },
					path = { { 408, { 11, 0, 25 } }, { 480, { -7, 0, 25 } } } },
			},
			cam = { { 408, { 1.0, 0.8, -4.0 }, { -4, 6.0, 40 }, 44, snap = true }, { 480, { 0.6, 0.9, -3.6 }, { -5, 6.2, 40 }, 44, snap = true } },
			beds = { { "CutBedCrickets", 0.6 } },
			sounds = { { 410, "WindGust", 0.4 }, { 420, "StepStone", 0.3 }, { 432, "StepStone", 0.28 }, { 444, "StepStone", 0.25 }, { 456, "StepStone", 0.22 },
				{ 468, "StepStone", 0.2 } },
		},
		{ -- 7: the empty reading room: Quill on one knee holds out the only thing left, the hero's notebook
			n = 7, from = 480, to = 528, pace = "twos", ones = {}, impact = {},
			anchor = LIBRARY, anchorY = LIB_Y, clock = 21, interior = true, fill = 0.5,
			who = "Professor Quill", line = "They took every book. Not what's in your head. Go get the rest back.", lineFrom = 484,
			props = {
				room(),
				{ kind = "books", on = "room", opt = { few = true, n = 12 } },
				{ kind = "lib_door", on = "room", opt = { open = true } },
				{ id = "desk", kind = "desk_small", on = "room", at = { 10.1, 0, -1 } },
				{ kind = "wall_chart", on = "room", at = { -3.75, 6.6, 7.85 } },
				{ id = "table", kind = "table", on = "room", at = { -3, 0, 0 }, yaw = 0, opt = { w = 5, d = 3.2 } },
				{ kind = "stool", on = "table", at = { -0.6, 0.3, 3.6 }, rot = { 90, 0, 20 } },
				{ kind = "papers_floor", on = "room", at = { -1, 0, -2 }, opt = { n = 18, r = 7 } },
			},
			actors = {
				{ id = "prof", expr = { { 480, "Determined" } }, npc = "Professor Quill", on = "room", at = { 1.5, 0, 1.6 }, yaw = 0, hold = { R = "notebook" }, clips = { { 480, "Cut_KneelOffer" } } },
				{ id = "hero", expr = { { 480, "Grim" }, { 500, "Determined" } }, player = true, on = "room", at = { 1.5, 0, -1.8 }, yaw = 180, clips = { { 480, "Loco_Idle" }, { 500, "Cut_Receive" } } },
			},
			cam = { { 480, { 9.4, 7.6, 5.6 }, { 1.2, 3.4, -0.8 }, 46, on = "room" }, { 528, { 9.0, 7.2, 5.0 }, { 1.2, 3.6, -0.9 }, 42, on = "room" } }, -- 0.1.175: over Quill onto the hero's face
			beds = { { "CutBedCrickets", 0.3 } },
			sounds = { { 482, "WindGust", 0.3 }, { 486, "BlkTalk", 0.35 }, { 506, "CutPageTurn", 0.5 } },
		},
		{ -- 8: out of the library door at a run, the notebook in hand, loose pages swirling -> title card
			n = 8, from = 528, to = 576, pace = "twos", ones = { { 530, 545 } }, impact = {},
			anchor = LIB_FRONT, clock = 22.5,
			actors = {
				{ id = "hero", expr = { { 528, "Determined" } }, player = true, yaw = 180, hold = { L = "notebook" }, clips = { { 528, "Loco_Run" } },
					path = { { 528, { 0, 0, -10 } }, { 576, { 0, 0, 7 } } } },
			},
			fx = { { 530, "papers", at = { 0, 3, -8 }, n = 16 } },
			cam = { { 528, { 3.4, 3.6, 17 }, { 0, 4.2, 0 }, 40, snap = true }, { 576, { 3.6, 3.8, 18 }, { 0, 4.4, 2 }, 40, snap = true } },
			beds = { { "CutBedCrickets", 0.5 } },
			sounds = { { 530, "Whoosh", 0.5 }, { 530, "CutPaperFlutter", 0.6 }, { 532, "StepStone", 0.5 }, { 534, "RewardLegend", 0.6 }, { 540, "StepStone", 0.5 },
				{ 548, "StepStone", 0.5 }, { 556, "StepStone", 0.45 } },
		},
	},
}

-- ===== G2 (0.1.478, Brief B phase 2): the East Blue Saga finale, "Climb, Then" (Config/Quests E09) =====
-- Played by Controllers/FinaleMentor when you talk to your Origin's mentor on the platform of the Mist Commodore's
-- square (World/Epilogue bossSquare: the platform 26 studs north of the boss spot, deck 18 x 12, 8 up, stairs toward
-- the square). Frame = Epilogue turned like the island (anchors are island-local studs, scale 1). Kid-safe: the
-- Commodore gets up after a fair fight, the mentor only stands in cuffs, a Marine unlocks them, nobody kneels.
-- One cutscene per Origin ("Finale_<origin>"): only the mentor and their line change. Lines come from Config/Quests
-- (Q.FinaleLines, Q.Mentors), so the dialog fallback and the film say the same words. No voiced takes yet: TTS.
CS.Extras.commodore = {
	shirt = "Captain Coat", pants = "Long Pants", shoes = "Boots", hair = "Short", eyes = "Sharp", mouth = "Flat",
	shirt1 = "F4F4F0", shirt2 = "D8D8D8", pants1 = "2A2A30", pants2 = "2A2A30", shoes1 = "1C1A22", shoes2 = "1C1A22",
	hair1 = "D8D8DC", hair2 = "D8D8DC", skin = "D6A478",
}
do
	local Quests = require(script.Parent.Quests)
	local Islands = require(script.Parent.Islands)
	local SNames = require(script.Parent.StoryNames)
	local isl = Islands.ById.Epilogue
	local boss = isl and isl.localOffsets and isl.localOffsets.boss
	if boss then
		local EPI = { x = isl.x, z = isl.z or 0, yaw = math.deg(isl.yaw or 0), scale = 1 }
		local deck = boss + Quests.FinalePlatform
		local DECK = { deck.X, deck.Y } -- the platform's middle (its deck is the ground there)
		local SQ = { boss.X, boss.Y + 3 } -- the square in front of the stairs
		local CMD = SNames.Text("Mist Commodore")
		for origin, m in pairs(Quests.Mentors) do
			CS.List["Finale_" .. origin] = {
				title = "BREAKER OF SEALS",
				line = "Six pieces, one chart. The roads run past the Crimson Wall.",
				frames = 470,
				frame = EPI,
				island = "Epilogue",
				card = { from = 404 },
				whoColor = { [CMD] = Color3.fromRGB(200, 210, 230), [m.name] = Color3.fromRGB(255, 200, 90) },
				voices = { [CMD] = { voice = "2", pitch = 0.8, speed = 0.9 }, [m.name] = { voice = "4", pitch = 1, speed = 1 } },
				shots = {
					{ -- 1: the square, after the fight: the Commodore gets up, the order in his hand
						n = 1, from = 0, to = 110, pace = "twos", ones = {}, impact = {},
						anchor = SQ, clock = 17.4,
						who = CMD, line = Quests.FinaleLines.first, lineFrom = 40,
						actors = {
							{ id = "cmd", extra = "commodore", expr = { { 0, "Pain" }, { 48, "Grim" } }, at = { 0, 0, -3 }, face = { 0, 4 },
								hold = { R = "envelope" }, clips = { { 0, "Cut_GetUp" }, { 48, "Loco_Idle" } } },
							{ id = "hero", player = true, expr = { { 0, "Determined" } }, at = { 0.5, 0, 4 }, face = { 0, -3 }, clips = { { 0, "Loco_Idle" } } },
						},
						cam = { { 0, { 5, 4, 9 }, { 0, 3, -3 }, 45 }, { 110, { 4, 4.2, 7.5 }, { 0, 3.6, -3 }, 40 } },
						beds = { { "CutBedGulls", 0.3 } },
						sounds = { { 4, "StepStone", 0.5 }, { 30, "CutPaperFlutter", 0.4 } },
					},
					{ -- 2: the platform: "Unlock them." A Marine opens the Seastone cuffs
						n = 2, from = 110, to = 220, pace = "twos", ones = {}, impact = {},
						anchor = DECK, clock = 17.4,
						who = CMD, line = Quests.FinaleLines.unlock, lineFrom = 118,
						actors = {
							{ id = "mentor", npc = m.name, expr = { { 110, "Neutral" } }, at = { 0, 0, 0 }, face = { 0, 10 },
								hold = { L = "shackle", R = "shackle" }, clips = { { 110, "Loco_Idle" } } },
							{ id = "marine", extra = "cadet", at = { 2.2, 0, 0.8 }, face = { 0, 0 }, hold = { R = "keyring" },
								clips = { { 110, "Loco_Idle" }, { 150, "Cut_Unlock" } } },
							{ id = "cmd", extra = "commodore", expr = { { 110, "Grim" } }, at = { -4, 0, 3.5 }, face = { 0, 0 },
								clips = { { 110, "Loco_Idle" } } },
						},
						cam = { { 110, { 6, 5, 9 }, { 0, 4, 0 }, 42 }, { 220, { 4.5, 4.5, 7 }, { 0, 4, 0 }, 38 } },
						beds = { { "CutBedGulls", 0.25 } },
						sounds = { { 160, "CutRopePulley", 0.3, 1.4 }, { 176, "AnvilClang", 0.5, 1.5 } },
					},
					{ -- 3: free: the mentor's own line (by Origin)
						n = 3, from = 220, to = 320, pace = "twos", ones = {}, impact = {},
						anchor = DECK, clock = 17.4,
						who = m.name, line = m.freed, lineFrom = 232,
						actors = {
							{ id = "mentor", npc = m.name, expr = { { 220, "Smile" } }, at = { 0, 0, 0 }, face = { 0, 10 }, clips = { { 220, "Cut_Grin" } } },
						},
						cam = { { 220, { 1.5, 4.5, 6 }, { 0, 4.3, 0 }, 36 }, { 320, { 1.2, 4.4, 5 }, { 0, 4.3, 0 }, 32 } },
						beds = { { "CutBedGulls", 0.25 } },
					},
					{ -- 4: the Commodore points past the town, toward the Crimson Wall -> title card
						n = 4, from = 320, to = 470, pace = "twos", ones = {}, impact = {},
						anchor = SQ, clock = 17.4,
						who = CMD, line = Quests.FinaleLines.climb, lineFrom = 330,
						actors = {
							{ id = "cmd", extra = "commodore", expr = { { 320, "Determined" } }, at = { 0, 0, -2 }, face = { -8, 0 },
								clips = { { 320, "Cut_Point" } } },
							{ id = "hero", player = true, expr = { { 320, "Focused" } }, at = { 2, 0, 3 }, face = { 0, -2 }, clips = { { 320, "Loco_Idle" } } },
						},
						cam = { { 320, { 6, 3.5, 6 }, { -1, 4, -2 }, 44 }, { 470, { 5, 4, 5 }, { -2, 4.5, -2 }, 40 } },
						beds = { { "CutBedGulls", 0.3 } },
					},
				},
			}
		end
	end
end

function CS.Get(origin)
	return CS.List[origin or ""]
end

return CS
