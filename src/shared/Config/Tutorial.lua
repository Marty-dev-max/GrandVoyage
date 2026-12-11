-- Tutorial on the Origin islands (C3, docs/Plan-OriginCutscenes.md 3.3; owner 8 Dec 2026: "ทำ Tutorial C3 ต่อ มีสอนบอกปุ่มในเกมด้วยนะ").
-- The first part of chapter 1: the Origin's teacher trains you one mechanic at a time right where the intro left you,
-- then the island's own story (the Kill step = the test, the island mini boss = the final test), then the teacher
-- hands over the Sea Chart + Ship in a Bottle (owner: "the map and the ship come later, from the first quest giver,
-- when you head for Daybreak") and you sail.
--   * Config/Quests builds the prologue chains from `Steps` (QuestService runs them; goal kinds Talk / Tut / Dash /
--     Combo / Parry / Skill, see Quests.lua header).
--   * Services/TutorialService: training props built at run time next to the teacher (a climbing wall, a straw dummy
--     that never hits back, a sparring dummy that swings slowly with the yellow tell), no death until the mini boss
--     falls (`p.tut.safe`), the mini boss (a personal copy if the island's own one is down), the kit hand-over, the
--     "skip the training?" offer for accounts that already finished it once.
--   * Controllers/TutorialHints: the key caps for the current step (real keys from Controllers/Hotkeys, so a rebind
--     shows; touch screens get the on-screen button's name and the button itself pulses), and the Tut reports
--     (Walk / Look / Zoom / Jump / Climb) the server cannot see.
--   * 0.1.432 tutorial v2 (owner 12 Dec: "train first, no 'talk to NPC' at the start, tick each thing the moment it is
--     done"): step 1 is no longer "Walk to the teacher" (a Talk goal, so WASD / camera / zoom only counted once you
--     talked to him) but three moves ticked one by one (goal Tut "Basics", sub = Walk / Look / Zoom). Every prop pops
--     in with a smoke puff, the camera shows it and a shadow figure shows what to do (Controllers/TrainingStage), and
--     after step 7 the camera tours the island's Shipwright / Blacksmith / Tavern Keeper (T.Tour).
local T = {}

-- the teacher (quest role "Guide" on the Origin's island) and the island's mini boss = the final test
T.Origins = {
	Castaway = { island = "Daybreak", teacher = "Rowan" }, -- trains on Daybreak (its story = the main Daybreak chain)
	MarineCadet = { island = "BastionRock", teacher = "Instructor Halyard", boss = "GullBoss" },
	BountyHunter = { island = "SmugglersHollow", teacher = "Old Gaff", boss = "WharfKing" },
	Outlaw = { island = "ShackleReef", teacher = "Rattle Jack", boss = "HulkWarden" },
	RelicSeeker = { island = "InkwellIsle", teacher = "Professor Quill", boss = "TombDigger" },
}

-- one key cap = { action = Hotkeys action id } (shows the player's own binding) | { key = "literal" };
-- label = what it does. touch = the on-screen control (pulse = the GUI TutorialHints makes glow).
-- `prop` = the training prop the step uses (TutorialService builds it; the hint arrow points at it).
-- ids: "TU<n>" + the Origin letter (Quests: TU1M, TU1B, ...); `n` = the plan's step number.
T.Steps = {
	{
		-- 0.1.432: each cap with a `sub` gets its own tick the moment that move is done (TutorialHints reports it)
		n = 1, title = "Find Your Feet", kind = "Tut", target = "Basics", count = 3, text = "Walk, look around and zoom",
		keys = { { key = "W A S D", label = "Walk", sub = "Walk" }, { key = "Right-drag", label = "Look around", sub = "Look" }, { key = "Wheel", label = "Zoom", sub = "Zoom" } },
		touch = { { label = "Left thumb: walk", sub = "Walk" }, { label = "Drag the screen: look", sub = "Look" }, { label = "Pinch: zoom", sub = "Zoom" } },
		hint = "Walk with W A S D, hold the right mouse button and drag to look around, roll the wheel to zoom. Each one ticks green when done.",
	},
	{
		n = 2, title = "Run and Jump", kind = "Tut", target = "Jump", count = 3, text = "Jump 3 times",
		keys = { { key = "W W", label = "Double-tap: run" }, { key = "Space", label = "Jump" } },
		touch = { { label = "JUMP button", pulse = "jump" }, { label = "Settings > Auto Run: always run" } },
		hint = "Double-tap W to run (hold it to keep running), Space to jump. Running jumps go further.",
	},
	{
		n = 3, title = "Up the Wall", kind = "Tut", target = "Climb", count = 1, text = "Climb the training wall", prop = "wall",
		keys = { { action = "Slide", label = "Climb (face the wall)" }, { key = "Space", label = "Kick off / jump up" } },
		touch = { { label = "Walk into the wall + JUMP", pulse = "jump" } },
		hint = "Walk up to the wall and press Ctrl while facing it. Climbing burns Stamina (the yellow bar): let go before it runs out.",
	},
	{
		n = 4, title = "Quick Feet", kind = "Dash", count = 2, text = "Dash twice",
		keys = { { action = "Dash", label = "Dash (the way you move)" } },
		touch = { { label = "DASH button", pulse = "dash" } },
		hint = "Dash the way you are walking. A dash at the right moment slips through a blow.",
	},
	{
		n = 5, title = "Hit the Dummy", kind = "Combo", count = 1, text = "Land a 3-hit combo on the dummy", prop = "dummy",
		keys = { { key = "Click", label = "Attack (keep clicking = combo)" }, { key = "Hold click", label = "Keep swinging" } },
		touch = { { label = "Attack button (the swords)", pulse = "attack" } },
		hint = "Click three times in a row on the straw dummy. It never hits back.",
	},
	{
		n = 6, title = "Guard Up", kind = "Parry", count = 1, text = "Parry the sparring dummy", prop = "sparring",
		keys = { { action = "Block", label = "Hold: block" }, { action = "Block", label = "Press as it glows yellow, keep holding: PARRY" } },
		touch = { { label = "BLOCK button: hold = block, press on the yellow glow and keep holding = parry", pulse = "block" } },
		hint = "Hold F to block. When the sparring dummy glows YELLOW, press F right before it hits and keep holding through the blow: a parry (a quick tap lets go too early: WHIFF).",
	},
	{
		n = 7, title = "Show Some Technique", kind = "Skill", count = 2, text = "Use a skill twice", prop = "dummy",
		keys = { { action = "Skill1", label = "Skill 1" }, { action = "Skill2", label = "Skill 2" }, { action = "Slot1", label = "Hotbar: what is in your hands" } },
		touch = { { label = "Tap a skill above the hotbar", pulse = "skill" } },
		-- 0.1.298: the teacher teaches the first art of your weapon when this step starts (TutorialService), and the card
		-- shows the keys of the skills you can cast with what is in your hands (TutorialHints); these caps are the fallback
		hint = "Your teacher just taught you your first technique: Skill 1 casts it. Skills cost SP (the blue bar). Keys 1-0 pick what is in your hands: each weapon has its own skills.",
	},
}

-- the lines of each teacher, per step (step 1 = the greeting when you reach them)
T.Lines = {
	Castaway = {
		[1] = { "Easy now, you washed up half-drowned. Name's Rowan. Thirty years at sea, and this beach is where I fish strays out of the surf.", "Before you go wandering my island, let's see if your legs still work. I'll walk you through it." },
		[2] = { "Run a little, jump a little. The sand won't bite." },
		[3] = { "See that wall I put up for the young ones? Face it and climb. Mind your Stamina: hang on too long and you drop." },
		[4] = { "Monkeys swing fast. Dash out of the way, twice, so I know it wasn't luck." },
		[5] = { "Now hit the straw dummy. Three blows in a row, don't stop between them." },
		[6] = { "This one swings back, slow. Hold your guard... and when it glows yellow, raise it right before the hit and hold. That's a parry." },
		[7] = { "Last trick: your skills. They cost spirit, the blue bar, so pick your moment.", "Here, I'll show you your first one. Watch... now you try it. Twice." },
	},
	MarineCadet = {
		[1] = { "Cadet! Instructor Halyard. Your papers are signed, but nobody leaves this academy without one last drill.", "Fall in. We start with the basics, and we finish when I say so." },
		[2] = { "Double time! Run, and clear the obstacles. Jump!" },
		[3] = { "The wall, cadet. Face it, climb it. Watch your Stamina or you'll be scraping yourself off the ground." },
		[4] = { "A Marine who cannot dodge is a dead Marine. Dash. Twice." },
		[5] = { "The straw dummy. Three strikes, one breath. Go!" },
		[6] = { "The sparring dummy swings back. Guard up! When it glints yellow, raise your guard at the last moment and hold it: parry." },
		[7] = { "Now your techniques. Skills burn spirit, so don't waste them.", "I will show you your first technique once. Then you do it twice. Go!" },
	},
	BountyHunter = {
		[1] = { "Old Gaff. You're the new face asking about work? Fine. First I see if you can walk without tripping over a crate.", "Every hunter I ever trained started right here on this wharf." },
		[2] = { "Run. Jump. Rats don't wait for you to catch your breath." },
		[3] = { "Climb that wall. Rooftops are a hunter's best friend. Mind your Stamina, kid." },
		[4] = { "Dash! Quick feet keep a hunter's head on his shoulders. Twice." },
		[5] = { "Hit the dummy. Three in a row. Don't stop to admire it." },
		[6] = { "That one hits back. Block, and when it flashes yellow, raise your guard right before the blow and hold. Parry." },
		[7] = { "Now show me your tricks. Skills cost spirit: spend it on the ones that matter.", "No tricks yet? Here's one on the house. Use it twice." },
	},
	Outlaw = {
		[1] = { "Another one walked out of that wreck? Ha! Name's Rattle Jack. The storm cracked the hulk open, and half the cells with it.", "Your legs are stiff from the irons. Let's loosen them before the jailers come counting." },
		[2] = { "Run! Jump! Free legs, use them." },
		[3] = { "That wall's how we got over the stockade. Face it and climb. Don't let your Stamina run dry halfway." },
		[4] = { "Jailers swing heavy and slow. Dash out of the way. Twice." },
		[5] = { "Beat on that straw jailer. Three in a row. Feels good, don't it?" },
		[6] = { "This one swings back. Block it, and when it glows yellow, raise your guard just before and hold it: parry. Leaves them wide open." },
		[7] = { "Got any tricks? Use your skills. They cost spirit, the blue bar.", "None? Learn one off me, then. Now use it twice." },
	},
	RelicSeeker = {
		[1] = { "You made it out! Professor Quill. They took everything, but they did not take you, or your notebook.", "We'll get the books back. But first, you have spent four years at a desk. Let us wake those legs up." },
		[2] = { "Run, jump! Field work is mostly running and jumping, I'm afraid." },
		[3] = { "Ruins are built of walls. Face this one and climb. Your Stamina will tell you when to stop." },
		[4] = { "A quick step saves more scholars than any book. Dash, twice." },
		[5] = { "Strike the dummy. Three times, in one flowing motion. Yes, really." },
		[6] = { "This one strikes back, gently. Hold your guard, and when it glows yellow, raise it just before the blow and hold: a parry." },
		[7] = { "And your techniques. Skills draw on your spirit, the blue bar. Use them wisely.", "Allow me to show you your first one. Then try it twice, please." },
	},
}

-- after the training (step 7): Daybreak steps that teach the same thing pass by themselves (Quests ids)
T.AutoPass = { T03 = true, T04 = true }

-- no death until this step is done (HP stops at 1, CombatService). Castaway: the first real Daybreak fights.
-- The 4 other Origins: their island's mini boss (the prologue step id "TU9<letter>")
T.SafeUntil = { Castaway = "T05" }

-- props: studs from the teacher (TutorialService searches outward for flat, dry, free ground)
T.Yard = {
	near = 10, far = 40, -- search ring around the teacher (0.1.432: 40, room for the bigger wall)
	avoid = 20, -- 0.1.298: studs a prop keeps from any other NPC / prompt (Talk range 12 + where you stand to hit it)
	-- climbing wall (one stamina bar climbs it with room to spare: ClimbStart 8 + 16/s at 11 studs/s = ~32 of 100).
	-- 0.1.432 (owner: "taller and wider"): 10 x 11 -> 16 x 16
	wall = { size = Vector3.new(16, 16, 2.5) },
	dummy = { atk = 0 },
	-- 0.1.432 (owner: "too slow next to a real monster, and you cannot see the swing"): a living wooden figure with a
	-- smiley face that raises its club (Mon_Attack, slowed over the windup) and slams it down, every 1.9 s like a mob
	sparring = { atk = 6, every = 1.9, windup = 0.42, reach = 8 },
	cleanAfter = 20, -- s after the training is over
}

-- the boss step: a personal copy if the island's own mini boss is dead / far away for this long
T.BossWait = 6

-- 0.1.432: after the training (step 7 done) the camera shows the island's key NPCs, found at run time by their Role
-- (CollectionService tag "NPC", nearest one to you within `range`), so moved NPCs are still found
T.Tour = {
	range = 700, hold = 2.6, fly = 1.1,
	stops = {
		{ role = "Shipwright", title = "SHIPWRIGHT", text = "Buys and builds ships. Your first boat comes from here." },
		{ role = "Blacksmith", title = "BLACKSMITH", text = "Forges and upgrades your weapons and gear." },
		{ role = "Tavern", title = "TAVERN KEEPER", text = "Food, rumours, and sailors looking for a crew." },
	},
}

-- 0.1.368 source-story display names in every sentence (Config/StoryNames)
require(script.Parent.StoryNames).Deep(T)

return T
