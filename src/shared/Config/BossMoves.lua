-- BossMoves (Combat v4 C3, 0.1.91-remake, owner: boss move sets with frame data). Each land boss gets named moves.
-- Frame data in seconds: windup = the telegraph + color tell (the boss holds still, the clip runs slowed so its
-- strike frame lands on the hit), hits = extra hits after the first (seconds after it), recovery = the boss stands
-- open afterward: hits on it fill its stance x OpenStance (punish window, "OPENING!").
-- color: "normal" = yellow, block or parry | "break" = red, breaks a raised guard (parry or dodge it) |
--        "dodge" = purple, block and parry do nothing (dodge or leave the marked area)
-- shape: "front" (circle in front, range) | "spin" (around the boss, radius) | "line" (thrust from the boss, len x
--        width; dash = the boss runs along it) | "leap" (jumps onto the target's spot, radius; air = flight time) |
--        "dashes" (count quick dashes at the target, gap s apart, each re-aimed: parry 1-2-3 by the sound)
--        0.1.417 (secret boss, owner: hit shapes, never a dome):
--        "box" (frontal box from the boss's feet: width x len, height; cutFx = an extra FX kind on the strike) |
--        "wave" (flying slash: a projectile path len long at speed studs/s, width; angles = several at once, e.g. an X) |
--        "counter" (a stance for `window` s: a hit inside it is parried and cut back with `riposte` {width, len, mult})
-- phase = only in that phase (number or list) of a phased boss (Config/SecretBosses phases)
-- reach / minReach = the gap to the target (studs, to the body) the move may be picked at; cooldown = per move.
-- reflect = a parry on the strike hits the boss back for that share of its max HP.
-- Bosses without a set keep their old specials (Captain Confetti = Split fruit, sea bosses).
local B = {}

B.OpenStance = 2
B.Every = 7 -- seconds between moves (on top of the plain swings)

B.Sets = {
	AxeCaptain = {
		{ id = "AxeSweep", name = "Axe Sweep", color = "normal", shape = "front", range = 16, windup = 0.7, recovery = 0.9, mult = 1.4, weight = 3, reach = 14 },
		{ id = "LeapCleave", name = "Leaping Cleave", color = "break", shape = "leap", radius = 10, windup = 0.9, air = 0.55, recovery = 1.4, mult = 2.0, weight = 2, minReach = 6, reach = 40, reflect = 0.03, cooldown = 10 },
		{ id = "IronWhirl", name = "Iron Whirl", color = "dodge", shape = "spin", radius = 17, windup = 1.1, hits = { 0.35, 0.7 }, recovery = 1.2, mult = 0.7, weight = 2, reach = 16, cooldown = 12 },
	},
	SilentClaw = {
		{ id = "CrossClaw", name = "Cross Claw", color = "normal", shape = "front", range = 15, windup = 0.55, recovery = 0.8, mult = 1.3, weight = 3, reach = 13 },
		{ id = "SilentSteps", name = "Silent Steps", color = "break", shape = "dashes", count = 3, gap = 0.55, len = 22, width = 6, windup = 1.0, recovery = 1.6, mult = 1.0, weight = 3, reach = 30, cooldown = 11 },
		{ id = "ShadowRing", name = "Shadow Ring", color = "dodge", shape = "spin", radius = 16, windup = 1.0, hits = { 0.3 }, recovery = 1.0, mult = 0.9, weight = 1, reach = 14, cooldown = 12 },
	},
	ArmadaAdmiral = { -- fights on a deck: no running moves
		{ id = "LanceThrust", name = "Lance Thrust", color = "normal", shape = "line", len = 30, width = 6, windup = 0.8, recovery = 1.0, mult = 1.5, weight = 3, reach = 28 },
		{ id = "BulwarkSlam", name = "Bulwark Slam", color = "break", shape = "front", range = 20, windup = 1.0, recovery = 1.6, mult = 1.9, weight = 2, reach = 18, reflect = 0.02, cooldown = 10 },
		{ id = "CannonRain", name = "Cannon Rain", color = "dodge", shape = "spin", radius = 24, windup = 1.3, recovery = 1.0, mult = 1.8, weight = 1, reach = 24, cooldown = 14 },
	},
	SawtoothOverlord = {
		{ id = "SawSweep", name = "Saw Sweep", color = "normal", shape = "front", range = 18, windup = 0.75, recovery = 1.0, mult = 1.5, weight = 3, reach = 16 },
		{ id = "ReefBreaker", name = "Reef Breaker", color = "break", shape = "leap", radius = 12, windup = 1.0, air = 0.6, recovery = 1.5, mult = 2.1, weight = 2, minReach = 6, reach = 40, reflect = 0.03, cooldown = 10 },
		{ id = "GnashingSpin", name = "Gnashing Spin", color = "dodge", shape = "spin", radius = 19, windup = 1.0, hits = { 0.3, 0.6, 0.9 }, recovery = 1.4, mult = 0.55, weight = 2, reach = 17, cooldown = 12 },
	},
	MistCommodore = {
		{ id = "MistJab", name = "Mist Jab", color = "normal", shape = "front", range = 15, windup = 0.5, recovery = 0.8, mult = 1.3, weight = 3, reach = 13 },
		{ id = "FogLunge", name = "Fog Lunge", color = "break", shape = "line", dash = true, len = 34, width = 7, windup = 0.9, recovery = 1.4, mult = 1.8, weight = 2, reach = 30, cooldown = 9 },
		{ id = "SmokeCrush", name = "Smoke Crush", color = "dodge", shape = "spin", radius = 20, windup = 1.2, hits = { 0.5 }, recovery = 1.2, mult = 1.0, weight = 1, reach = 18, cooldown = 12 },
	},
	-- 0.1.417 secret duel boss (Config/SecretBosses): phase 1 = the pendant knife, 2 = Yoru drawn, 3 = his strongest cuts.
	-- Huge slow cuts with long tells, flying slash waves, a counter stance. Frontal boxes + projectile paths only.
	PeerlessHawk = {
		{ id = "PendantThrust", name = "Pendant Knife", phase = 1, color = "normal", shape = "box", width = 5, len = 18, height = 10, windup = 0.55, recovery = 0.8, mult = 1.1, weight = 3, reach = 15 },
		{ id = "IdleParry", name = "Too Slow", phase = { 1, 2 }, color = "dodge", shape = "counter", window = 2.2, windup = 0.3, recovery = 1.0, mult = 1.6, weight = 2, reach = 18, cooldown = 9,
			counterText = "TOO SLOW.", riposte = { width = 9, len = 20, mult = 1.6, color = "dodge" } },
		{ id = "HawkDowncut", name = "Downcut", phase = { 2, 3 }, color = "break", shape = "box", width = 10, len = 34, height = 16, windup = 1.4, recovery = 1.6, mult = 2.6, weight = 3, reach = 30, cooldown = 6, reflect = 0.02, cutFx = "HawkCut" },
		{ id = "HawkSweep", name = "Wide Sweep", phase = { 2, 3 }, color = "dodge", shape = "box", width = 34, len = 16, height = 10, back = 4, windup = 1.1, recovery = 1.3, mult = 1.8, weight = 2, reach = 14, cooldown = 8 },
		{ id = "FlyingCut", name = "Flying Slash", phase = { 2, 3 }, color = "normal", shape = "wave", width = 9, len = 80, speed = 75, windup = 1.0, recovery = 1.1, mult = 1.7, weight = 3, minReach = 10, reach = 70, cooldown = 7, reflect = 0.02 },
		{ id = "CrossWaves", name = "Cross Waves", phase = 3, color = "break", shape = "wave", angles = { -16, 16 }, width = 9, len = 80, speed = 70, windup = 1.3, recovery = 1.3, mult = 1.6, weight = 2, minReach = 8, reach = 70, cooldown = 10 },
		{ id = "BlackBlade", name = "Black Blade", phase = 3, color = "dodge", shape = "box", width = 14, len = 90, height = 20, windup = 2.2, recovery = 2.2, mult = 3.6, weight = 2, reach = 60, cooldown = 18, cutFx = "HawkCut" },
	},
}

-- sanity (runs wherever this is required): every move has the numbers the runner reads
for boss, set in pairs(B.Sets) do
	for _, m in ipairs(set) do
		assert(m.id and m.windup and m.recovery and m.mult and m.reach, "BossMoves " .. boss .. ": incomplete move")
		assert(B.Sets[boss] and ({ normal = 1, ["break"] = 1, dodge = 1 })[m.color], "BossMoves " .. m.id .. ": bad color")
		assert(({ front = 1, spin = 1, line = 1, leap = 1, dashes = 1, box = 1, wave = 1, counter = 1 })[m.shape], "BossMoves " .. m.id .. ": bad shape")
	end
end

-- 0.1.368 source-story display names in every sentence (Config/StoryNames)
require(script.Parent.StoryNames).Deep(B)

return B
