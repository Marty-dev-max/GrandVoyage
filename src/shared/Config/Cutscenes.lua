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
local CS = {}

CS.FPS = 24
CS.Order = { "Castaway", "MarineCadet", "BountyHunter", "Outlaw", "RelicSeeker" }

local DAYBREAK = { x = 0, z = 0, yaw = 180, scale = 1.5 }
local SEA = { -420, -160 } -- open sea east of Daybreak (storyboard anchor)
local BEACH = { -213, -97 } -- the Daybreak beach the castaway washes up on

CS.List = {}

CS.List.Castaway = {
	origin = "Castaway",
	title = "CASTAWAY",
	line = "Nobody knows where you came from. Not even you.",
	frames = 648,
	frame = DAYBREAK,
	card = { from = 600 },
	whoColor = { Rowan = Color3.fromRGB(255, 214, 90) },
	shots = {
		{ -- 1: a merchant ship rolls in a black storm, lightning
			n = 1, from = 0, to = 96, pace = "twos", ones = {}, impact = { 40 },
			anchor = SEA, sea = true, clock = 23, storm = 1, rain = 700, flashes = { 40, 76 },
			props = {
				{ id = "ship", kind = "ship", at = { 0, 3, 0 }, abs = true, yaw = 35, rot = { 9, 0, 20 }, rock = { 4, 7, 60 }, opt = { hull = "4A3428" } },
				{ kind = "wave", at = { 8, -1, -34 }, abs = true, yaw = 20, opt = { length = 60 } },
			},
			cam = { { 0, { -66, 12, 46 }, { 0, 9, 0 }, 42 }, { 96, { -57, 10.5, 39 }, { 0, 8.5, 0 }, 40 } },
			sounds = { { 0, "WindGust", 0.8 }, { 2, "ShipCreak", 0.6 }, { 42, "ThunderCrack", 1 }, { 78, "ThunderCrack", 0.7 } },
		},
		{ -- 2: the hero clings to the rail, the main mast cracks
			n = 2, from = 96, to = 168, pace = "twos", ones = { { 128, 140 } }, impact = { 132 },
			anchor = SEA, sea = true, clock = 23, storm = 1, rain = 700, flashes = { 110 },
			props = {
				{ id = "ship", kind = "ship", at = { 0, 3, 0 }, abs = true, yaw = 35, rot = { 9, 0, 20 }, rock = { 4, 7, 60 }, opt = { hull = "4A3428", breakAt = 130, breakTo = 142, torn = true } },
			},
			actors = {
				{ id = "hero", player = true, on = "ship", at = { 4.6, 0.2, 2 }, yaw = -90, clips = { { 96, "Cut_GripRail" } } },
			},
			cam = { { 96, { 10.5, 4.6, -3.5 }, { 3.0, 7.0, 3.5 }, 55, on = "ship" }, { 168, { 9.6, 4.2, -2.4 }, { 3.0, 7.8, 3.5 }, 52, on = "ship" } },
			sounds = { { 98, "ShipCreak", 0.9 }, { 112, "ThunderCrack", 0.6 }, { 130, "ShipHit", 1 }, { 134, "HammerThud", 0.8 } },
		},
		{ -- 3: a wave throws the hero overboard (slow motion)
			n = 3, from = 168, to = 240, pace = "twos", ones = { { 168, 200 } }, impact = { 176 },
			anchor = SEA, sea = true, clock = 23, storm = 1, rain = 700,
			props = {
				{ id = "ship", kind = "ship", at = { 0, 3, 0 }, abs = true, yaw = 35, rot = { 9, 0, 20 }, rock = { 4, 7, 60 }, opt = { hull = "4A3428", broken = true, torn = true } },
			},
			actors = {
				{ id = "hero", player = true, on = "ship", yaw = -90, clips = { { 168, "Cut_Thrown", 0.5 } },
					path = { { 168, { 10.5, 1.5, 1.5 } }, { 186, { 13.5, 3.2, 2.0 } }, { 210, { 17.0, -2.5, 2.6 } }, { 240, { 18.0, -9.0, 2.8 } } } },
			},
			fx = { { 174, "splash", on = "ship", at = { 9.5, 0, 1.5 }, n = 40 }, { 206, "splash", on = "ship", at = { 17, -3.5, 2.6 }, n = 60 } },
			cam = { { 168, { 26, 4.5, -14 }, { 12.5, 2.5, 1.5 }, 56, on = "ship", roll = -8 }, { 240, { 27, 2.0, -13 }, { 17.0, -3.0, 2.6 }, 58, on = "ship", roll = -4 } }, -- run 3: pulled back (was cropped)
			sounds = { { 170, "WaterGush", 1 }, { 176, "ImpactThump", 0.8 }, { 206, "Splash", 1 }, { 210, "WaterPlunge", 1 } },
		},
		{ -- 4: under water, the compass pendant slips off and sinks, the hand catches it, fade to black
			n = 4, from = 240, to = 360, pace = "twos", ones = { { 300, 316 } }, impact = {},
			anchor = SEA, sea = true, clock = 23, underwater = true, fadeOut = { 330, 356 },
			props = {
				{ id = "pendant", kind = "pendant", abs = true, yaw = 20, rot = { 20, 0, 10 },
					path = { { 240, { 0.6, -7.2, -1.0 } }, { 300, { 0.6, -10.6, -1.3 } }, { 312, { 0.6, -11.0, -1.4 } } }, grabAt = { 312, "hero", "RightHand" } },
			},
			actors = {
				{ id = "hero", player = true, abs = true, yaw = 0, clips = { { 240, "Cut_Sink" }, { 300, "Cut_SwimReach" } },
					path = { { 240, { 0.2, -8.0, 2.6 } }, { 360, { 0.2, -10.2, 2.4 } } } },
			},
			fx = { { 242, "bubbles", abs = true, at = { 0.2, -9, 2.4 }, n = 40 } },
			cam = { { 240, { -1.5, -17.5, -3.5 }, { 0.4, -9.5, 0.6 }, 60 }, { 360, { -1.2, -16.0, -2.6 }, { 0.4, -10.4, 0.2 }, 56 } },
			sounds = {}, -- the plunge + muffled ambience come from Controllers/Underwater (the camera is under the sea)
		},
		{ -- 5: dawn on the Daybreak beach, the hero lies face down, a gull walks over to look
			n = 5, from = 360, to = 456, pace = "twos", ones = {}, impact = {},
			anchor = BEACH, clock = 6.4, fadeIn = { 360, 380 },
			props = {
				{ kind = "gull", at = { -1.6, 0, 3.0 }, face = { 1.5, 1.2 }, scale = 0.75, hop = true },
				{ kind = "debris", at = { -6, 0, -6 }, opt = { seed = 2, n = 5 } },
			},
			actors = {
				{ id = "hero", player = true, at = { 0, 0, 0 }, face = { 10, 10 }, rot = { -90, 0, 0 }, lift = 0.7, clips = { { 360, "Cut_Prone" } } },
			},
			cam = { { 360, { -24, 9, -12 }, { 2, 1.5, 2 }, 40 }, { 456, { -20.5, 7.6, -9.5 }, { 2, 1.4, 2 }, 38 } },
			sounds = { { 364, "WaterSurface", 0.5 }, { 420, "WaterSurface", 0.4 } },
		},
		{ -- 6: low angle from the sand: Rowan's boots and lantern walk in, he bends down
			n = 6, from = 456, to = 576, pace = "twos", ones = {}, impact = {},
			anchor = BEACH, clock = 6.4,
			who = "Rowan", line = "Still breathing? Then the sea isn't done with you yet.", lineFrom = 516,
			props = {
				{ kind = "gull", at = { -1.6, 0, 3.0 }, face = { 1.5, 1.2 }, scale = 0.75 },
			},
			actors = {
				{ id = "hero", player = true, at = { 0, 0, 0 }, face = { 10, 10 }, rot = { -90, 0, 0 }, lift = 0.7, clips = { { 456, "Cut_Prone" } } },
				{ id = "rowan", npc = "Rowan", face = { 2.2, 2.2 }, hold = { R = "lantern" },
					clips = { { 456, "Loco_Walk" }, { 508, "Cut_LeanLook" } },
					path = { { 456, { 13, 0, 13 } }, { 508, { 5.6, 0, 5.6 } } } },
			},
			cam = { { 456, { 1.0, 0.8, 9.0 }, { 5.0, 2.8, 5.0 }, 62, snap = true }, { 576, { 1.4, 0.9, 8.4 }, { 5.0, 3.6, 5.0 }, 58, snap = true } },
			sounds = { { 462, "StepSand", 0.7 }, { 474, "StepSand", 0.7 }, { 486, "StepSand", 0.7 }, { 498, "StepSand", 0.7 }, { 508, "StepSand", 0.5 } },
		},
		{ -- 7: through the hero's eyes, blurry then sharp: Rowan holds out a hand -> title card
			n = 7, from = 576, to = 648, pace = "twos", ones = {}, impact = {},
			anchor = BEACH, clock = 6.4, blur = { 576, 600, 24 },
			actors = {
				{ id = "rowan", npc = "Rowan", at = { 4.8, 0, 4.8 }, face = { 2.0, 2.0 }, hold = { L = "lantern" }, clips = { { 576, "Cut_OfferHand" } } },
			},
			cam = { { 576, { 1.2, 1.0, 1.2 }, { 3.9, 4.2, 3.9 }, 64, snap = true }, { 648, { 1.3, 1.3, 1.3 }, { 4.0, 4.4, 4.0 }, 60, snap = true } }, -- run 3: a step further back
			sounds = { { 600, "RewardLegend", 0.6 } },
		},
	},
}

-- ===================================================================================================================
-- C2: the other four Origins. Their home islands face Daybreak (World/WorldBuilder turns each one toward the
-- world centre), scaled 1.5 like every island: the same frame tools/blender/storyboard.py used for the C0 stills.
local function originFrame(x, z)
	return { x = x, z = z, yaw = math.deg(math.atan2(-x, -z)), scale = 1.5 }
end

-- extras = people who are not on the map (Controllers/Cutscene builds them with VoxelChar like World/ModelFactory
-- builds NPCs). Look names from Config/Looks; colours are hex; hat = marine | hood | bandana | helmet.
CS.Extras = {
	cadet = {
		shirt = "Sailor Stripes", pants = "Long Pants", shoes = "Boots", hat = "marine", hair = "Short", eyes = "Determined",
		mouth = "Flat", shirt1 = "F4F4F0", shirt2 = "2C468C", pants1 = "F4F4F0", pants2 = "F4F4F0", shoes1 = "1C1A22",
		shoes2 = "1C1A22", hair1 = "462C1E", hair2 = "462C1E", skin = "E0AA84",
	},
}

local BASTION = originFrame(850, -1150)

CS.List.MarineCadet = {
	origin = "MarineCadet",
	title = "MARINE CADET",
	line = "Order is a promise. Keep it.",
	frames = 576,
	frame = BASTION,
	island = "BastionRock",
	card = { from = 528 },
	whoColor = { Halyard = Color3.fromRGB(130, 170, 255), Cadets = Color3.fromRGB(240, 240, 240) },
	shots = {
		{ -- 1: sunrise over the academy on its rock, our anchor flag goes up the pole, a bugler sounds the morning call
			n = 1, from = 0, to = 96, pace = "twos", ones = {}, impact = {},
			anchor = { 0, -32 }, clock = 6.2,
			hide = { { at = { 0, 0, 0 }, r = 4 } }, -- the island's own flag stands here: ours replaces it
			props = {
				{ kind = "flagpole", at = { 1.5, 0, 0 }, yaw = 180, opt = { pole = 27 } },
				{ kind = "flag", yaw = 180, opt = { w = 6, h = 4 }, path = { { 6, { 1.5, 6, 0 } }, { 84, { 1.5, 26.4, 0 } } } },
			},
			actors = {
				{ id = "bugler", extra = "cadet", at = { -3, 0, 3 }, face = { 0, 40 }, hold = { R = "bugle" }, clips = { { 0, "Cut_Bugle" } } },
			},
			cam = { { 0, { 30, -12, 96 }, { 0, 12, -12 }, 40 }, { 96, { 26, -10.5, 86 }, { 0, 13.5, -12 }, 37 } },
			sounds = { { 4, "Bell", 0.7 }, { 30, "Bell", 0.5 }, { 56, "WindGust", 0.25 } },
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
				{ id = "hero", player = true, at = { 15, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 96, "Cut_DrillLate" } } },
				{ id = "halyard", npc = "Instructor Halyard", at = { -18, 0, -7 }, face = { 0, 0 }, clips = { { 96, "Cut_Inspect" } } },
			},
			cam = { { 96, { 12, 3.6, -11 }, { -9, 3.4, 0.5 }, 42 }, { 150, { 21, 3.4, -9.5 }, { 3, 3.4, 0.5 }, 40 }, { 168, { 23, 3.4, -9 }, { 4, 3.4, 0.5 }, 40 } },
			sounds = { { 104, "StepStone", 0.5 }, { 126, "ImpactThump", 0.9 }, { 130, "Whoosh", 0.5 }, { 150, "Whoosh", 0.4 } },
		},
		{ -- 3: Instructor Halyard walks the line and stops in front of the hero
			n = 3, from = 168, to = 264, pace = "twos", ones = {}, impact = {},
			anchor = { 0, 40 }, clock = 6.6,
			who = "Halyard", line = "Last day, cadet. Don't make it your worst.", lineFrom = 222,
			actors = {
				{ id = "c4", extra = "cadet", at = { 1.5, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 168, "Cut_Attention" } }, look = { skin = "A06C48" } },
				{ id = "c5", extra = "cadet", at = { 6, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 168, "Cut_Attention" } }, look = { skin = "FFE2C4" } },
				{ id = "c6", extra = "cadet", at = { 10.5, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 168, "Cut_Attention" } }, look = { skin = "D6A478" } },
				{ id = "hero", player = true, at = { 15, 0, 0 }, yaw = 0, hold = { R = "baton" }, clips = { { 168, "Cut_Attention" } } },
				{ id = "halyard", npc = "Instructor Halyard", turn = { { 206, -90 }, { 216, 180 } },
					clips = { { 168, "Loco_Walk", 0.8 }, { 210, "Cut_Inspect" } },
					path = { { 168, { 0, 0, -2.8 } }, { 210, { 15, 0, -2.8 } } } },
			},
			cam = { { 168, { 9, 5, -9 }, { 2, 4.6, -1.5 }, 42 }, { 210, { 21, 5, -6 }, { 14, 4.6, -1 }, 39 }, { 264, { 23, 5, -5 }, { 14.2, 4.6, -0.6 }, 37 } },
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
			sounds = { { 266, "BlkTalk", 0.3 }, { 300, "HammerThud", 1 } },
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
				{ id = "registrar", npc = "Marine Registrar", at = { 0, 0, -2.6 }, yaw = 180, clips = { { 336, "Cut_Give" }, { 358, "Cut_Startle" } } },
				{ id = "hero", player = true, at = { 0, 0, 2.4 }, yaw = 0, clips = { { 336, "Cut_Receive" }, { 358, "Cut_Startle" } } },
			},
			cam = { { 336, { 9.5, 5.2, 1.0 }, { 0, 4.2, 0 }, 44 }, { 384, { 9.0, 5.6, 0.6 }, { -1, 5.0, 0 }, 48 } },
			sounds = { { 346, "BlkFlap", 0.8 }, { 356, "Whoosh", 0.9 }, { 360, "MobAlert", 0.6 }, { 368, "BlkFlap", 0.6 } },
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
				{ id = "hero", player = true, face = { -26, 15 }, clips = { { 384, "Loco_Run" } },
					path = { { 384, { -2, 0, 1 } }, { 504, { -28, 0, 16 } } } },
				{ id = "halyard", npc = "Instructor Halyard", at = { 3, 0, -3 }, face = { -12, 6 }, clips = { { 384, "Cut_Facepalm" } } },
			},
			cam = { { 384, { 9, 5, -9 }, { 0, 6, 2 }, 60 }, { 398, { 9, 5, -9 }, { -18, 6.5, 10 }, 52, roll = -7 }, { 504, { 8, 5.5, -8 }, { -24, 7, 13 }, 50, roll = -4 } },
			sounds = { { 384, "Whoosh", 1 }, { 392, "BlkFlap", 0.7 }, { 400, "StepGrass", 0.6 }, { 412, "StepGrass", 0.6 }, { 424, "StepGrass", 0.6 }, { 436, "StepGrass", 0.6 } },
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
				{ id = "hero", player = true, face = { -6, 2 }, clips = { { 504, "Cut_Leap" } },
					path = { { 504, { 2.5, 0, -1 } }, { 512, { 1.4, 0.6, -0.5 } }, { 520, { 0, 3.2, 0 } } } },
			},
			cam = { { 504, { 5.5, 1.6, -8.5 }, { -1, 4.6, 0.5 }, 48 }, { 520, { 4.5, 1.4, -8 }, { -1.5, 5.6, 0.5 }, 46 }, { 576, { 4.3, 1.4, -7.6 }, { -1.5, 5.7, 0.5 }, 45 } },
			sounds = { { 506, "Whoosh", 0.6 }, { 520, "CardBass", 0.8 }, { 528, "RewardLegend", 0.6 } },
		},
	},
}

-- C2 still to build: Bounty Hunter, Outlaw, Relic Seeker. Their Origins keep p.seenIntro = false until then, so a
-- new character sees theirs the first time it exists.

function CS.Get(origin)
	return CS.List[origin or ""]
end

return CS
