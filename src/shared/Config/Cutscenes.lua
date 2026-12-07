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

-- C2 (not built yet): the storyboards are approved (docs/storyboards), the in-game shots come next. Their Origins
-- keep p.seenIntro = false until then, so a new Marine Cadet / Bounty Hunter / Outlaw / Relic Seeker sees theirs
-- the first time it exists.

function CS.Get(origin)
	return CS.List[origin or ""]
end

return CS
