-- Main story quests ("Azure East Saga"). One linear chain: the Daybreak tutorial, then a short chapter per island.
--
-- goal.kind:
--   Talk     target = NPC role on the step's island ("Guide", "Shipwright", "Tavern", "Blacksmith", ...)
--   Kill     target = monster id (nil = any monster), count
--   Skill    use any skill, count
--   Auto     switch Auto Battle on (unused in the remake)
--   Guard    block or parry a monster hit
--   Stat     spend stat points, count
--   Equip    equip any item
--   Refine   attempt a refine at the Blacksmith
--   Buy      buy something at the General Store
--   Hire     hire crew at the Tavern
--   Launch   uncork / launch your ship
--   Sink     sink NPC ships at sea, count
--   Dungeon  clear a dungeon (target = dungeon id)
--   Reach    discover an island (target = island id)            [checked from player state]
--   JobLevel reach Job Lv.count                                  [checked from player state]
--   Level    reach Base Lv.count                                 [checked from player state]
--   Class    pick a class at the Job Master                      [checked from player state]
--   Talent   own count Talent cards (remake: replaces the Job Master visit) [checked from player state]
--   Arrive   stand on island `target` (QuestService checks every 2 s)    [checked from player state]
--   Tut      C3 Tutorial, a move the client reports (target "Jump" | "Climb"; QuestService "Tut" request, checked)
--   Dash     dash (the Dash request), count
--   Combo    a 3-hit combo on the training dummy (TutorialService)
--   Parry    parry a blow (GuardService)
--   Ship     own a ship (0.1.394: new characters buy their first, the Dinghy, from a Shipwright) [checked from player state]
--
-- at (where the quest marker points): { npc = role } | { spawn = monsterId } (island spawns + minis) | { island = id }
--   | { sea = true } | { prop = "wall" | "dummy" | "sparring" } (C3 training props, TutorialService)
-- reward: { beli, exp, job, items = { { id, qty } } }
-- C3 step flags: tut = plan step number (training), tutEnd = no death until this step is done (TutorialService),
-- kit = completing it hands over the Sea Chart (new characters start without it, p.kitPending). 0.1.394 (owner): the
-- chart now comes with the first step of every chain (TutorialService.OnStepDone); the Ship in a Bottle comes with the
-- first ship you buy (a "Ship" step, ShipyardService BuyShipPreset)
-- speaker: who says the dialog (default: the island's Guide). originDialog[originId]: lines that replace `dialog`
-- for players of that Origin (Quests.DialogFor).
local BOSS = require(script.Parent.BossNames) -- display names still open with the owner
local Q = {}

Q.Guide = {
	Daybreak = "Rowan", -- v0.25.112 (owner): short and easy to remember (was Old Salt Rowan)
	ConchBay = "Lieutenant Pell",
	Marmalade = "Mayor Biscuit",
	Honeyslope = "Nanny Clove",
	Barracuda = "Head Chef Gusto",
	Mikan = "Granny Rind",
	Epilogue = "Harbor Master Vane",
	-- R5 Origin home islands
	BastionRock = "Instructor Halyard",
	SmugglersHollow = "Old Gaff",
	ShackleReef = "Rattle Jack",
	InkwellIsle = "Professor Quill", -- 0.1.128 (owner): a sea-going scholar, was "Sage Quill"
}

local SHIP_HINT = "Walk to the Shipwright and press T, then BUY A SHIP and BUY under the Dinghy. Follow the flashing yellow frame."
local SHIP_HINT_TOUCH = "Walk to the Shipwright and tap Talk, then BUY A SHIP and BUY under the Dinghy. Follow the flashing yellow frame."

Q.Main = {
	-- ========== Daybreak Island: tutorial ==========
	-- Route: jungle camp (spawn) -> monkey grove -> tiger den -> windmill village (Job Master) -> boar meadow
	--        -> bandit windmill hill -> harbor (Shipwright) -> sea.
	{
		id = "T01", island = "Daybreak", title = "Ahoy, Greenhorn!",
		dialog = { "Easy now, you washed up half-drowned. Name's Rowan. Thirty years at sea, and this jungle camp is where I fish strays out of the surf.", "Want to sail the Azure East? Then you'll need muscle, a crew and a ship. Talk to me and we'll get you started." },
		originDialog = {
			MarineCadet = { "A cadet from Bastion Rock! Name's Rowan. Your Instructor sent word you'd be coming.", "Before the Marines hand you a ship, they want you blooded. Talk to me and we'll get you started." },
			BountyHunter = { "Old Gaff sent you, eh? Name's Rowan. That Bandit Chief poster won't collect itself.", "But a hunter needs muscle, a crew and a ship first. Talk to me and we'll get you started." },
			Outlaw = { "Shackle Reef, you say? Then I never saw you. Name's Rowan, and this camp asks no questions.", "Want to stay free? You'll need muscle, a crew and a ship. Talk to me and we'll get you started." },
			RelicSeeker = { "Professor Quill's student! Name's Rowan. So that old tide-script points under Daybreak, does it?", "Ruins or not, you'll need muscle, a crew and a ship to go digging. Talk to me and we'll get you started." },
		},
		goal = { kind = "Talk", target = "Guide" }, text = "Talk to Rowan",
		hint = "Walk up to the glowing NPC by the campfire and press T (tap Talk on phones).",
		at = { npc = "Guide" }, reward = { beli = 100, exp = 20, job = 10 },
	},
	{
		id = "T02", island = "Daybreak", title = "Monkey Business",
		dialog = { "Forest Monkeys raided my camp and ran off with the supplies. They're in the grove just south of the fire.", "Walk up to a monkey and click to punch it (hold to keep swinging). Hold F to block their swipes." },
		goal = { kind = "Kill", target = "ForestMonkey", count = 5 }, text = "Defeat Forest Monkeys",
		hint = "Walk close, then click or tap the attack button. Hold to keep swinging.",
		at = { spawn = "ForestMonkey" }, reward = { beli = 150, exp = 60, job = 40, items = { { "MeatOnBone", 5 } } },
	},
	{
		id = "T03", island = "Daybreak", title = "Show Some Technique",
		dialog = { "Swinging wildly won't cut it. Use a skill! Press 3 for your Basic set, then E (or tap the first slot of the top row)." },
		goal = { kind = "Skill", count = 2 }, text = "Use a skill",
		hint = "Keys 1-6 pick a skill set, E R F Z X C use its skills (or tap them). Skills cost SP (blue bar).",
		at = { spawn = "ForestMonkey" }, reward = { beli = 100, exp = 40, job = 40 },
	},
	{
		id = "T04", island = "Daybreak", title = "Guard Up",
		dialog = { "Tigers hit hard. Hold F to raise your guard and take the blows on your arms.", "Tap F just before a hit lands and you parry it: the beast is left dazed. Your guard cracks if you hold it too long." },
		goal = { kind = "Guard", count = 3 }, text = "Block or parry hits",
		hint = "Face the monster and hold F (or the BLOCK button). Tap F right before it strikes to parry.",
		at = { spawn = "JungleTiger" }, reward = { beli = 100, exp = 30, job = 20 },
	},
	{
		id = "T05", island = "Daybreak", title = "Stripes in the Grass",
		dialog = { "Jungle Tigers prowl the den north of camp, down by the old stones. Bigger than monkeys, so keep your guard up and use your skills." },
		goal = { kind = "Kill", target = "JungleTiger", count = 6 }, text = "Defeat Jungle Tigers",
		hint = "Follow the path south of the camp to the Tiger Den. Block their swipes, then hit back.",
		at = { spawn = "JungleTiger" }, reward = { beli = 200, exp = 120, job = 80, items = { { "Bandana", 1 } } },
	},
	{
		id = "T06", island = "Daybreak", title = "Train Your Body",
		dialog = { "You've earned stat points. Vitality keeps you alive, Endurance fuels your dashes and climbs, Willpower steadies the mind. Weaponry, Martial Arts and Fruit Mastery decide how you fight.", "You can't master everything: 300 points is the most any body can hold. Open the menu (tap your Level orb, bottom left, or press M) and follow the flashing yellow frame to Stats." },
		goal = { kind = "Stat", count = 3 }, text = "Spend stat points",
		hint = "Level orb (or M), Skills, STATS tab, press + 3 times, then Apply. Follow the flashing yellow frame.",
		hintTouch = "Tap your Level orb, Skills, STATS, + 3 times, then Apply. Follow the flashing yellow frame.",
		reward = { beli = 100, exp = 40, job = 30 },
	},
	{
		id = "T07", island = "Daybreak", title = "Dress the Part",
		dialog = { "Here, take my old bandana. Open the menu (your Level orb or M), then the Bag, and equip it: the yellow frame shows the way.", "Then follow the trail west out of the jungle: the windmill village is just past the hills." },
		goal = { kind = "Equip" }, text = "Equip the Bandana",
		hint = "Level orb (or M), Bag, the Bandana, then Equip. Follow the flashing yellow frame.",
		hintTouch = "Tap your Level orb, Bag, the Bandana, then Equip. Follow the flashing yellow frame.",
		reward = { beli = 150, exp = 40, job = 30 },
	},
	{
		id = "T08", island = "Daybreak", title = "Ready for a Calling",
		dialog = { "Keep at those tigers until your weapon arts reach Lv.5. Whatever you hold, fists or blade, learns with you.", "Learn new skills with K whenever you have skill points." },
		goal = { kind = "JobLevel", count = 5 }, text = "Reach Arts Lv.5",
		hint = "Fight Jungle Tigers in the den. Every weapon keeps its own Arts level.",
		at = { spawn = "JungleTiger" }, reward = { beli = 300, exp = 150, items = { { "TangerineJuice", 5 } } },
	},
	{
		id = "T09", island = "Daybreak", title = "Find Your Calling",
		-- remake 0.1.10 (owner): no Job Master; this step teaches the Talent cards instead (same slot, no save shift)
		dialog = { "Every time you level up, the sea offers you a Talent card. Open the menu (Level orb or M), Skills, then the TALENTS tab, and keep one of three.", "Repairing, cooking, steering, healing and gunnery all grow too: check the Mastery tab." },
		goal = { kind = "Talent", count = 1 }, text = "Pick a Talent card",
		hint = "Level orb (or M), Skills, TALENTS tab, PICK A CARD, then keep 1 of the 3. Follow the flashing yellow frame.",
		hintTouch = "Tap your Level orb, Skills, TALENTS, PICK A CARD, then keep 1 of the 3. Follow the flashing yellow frame.",
		reward = { beli = 500, exp = 200, job = 100 },
	},
	{
		-- v3 (owner, v0.25.4): class first at Job Lv.5, THEN the boars (they were the Job Lv.10 grind before)
		id = "T09B", island = "Daybreak", title = "Boar Hunt",
		dialog = { "Wild Boars trample the farm meadow south of the village. Try your weapon arts on them!" },
		goal = { kind = "Kill", target = "WildBoar", count = 6 }, text = "Defeat Wild Boars",
		hint = "The boar meadow is south of the village. Use your weapon arts (K opens the skill tree).",
		at = { spawn = "WildBoar" }, reward = { beli = 350, exp = 220, job = 140, items = { { "MeatOnBone", 5 } } },
	},
	{
		id = "T10", island = "Daybreak", title = "Bandit Hill",
		dialog = { "Mountain Bandits have taken the windmill hill behind the village and raid the mills every night. Test your new class on them before you set sail." },
		goal = { kind = "Kill", target = "MountainBandit", count = 6 }, text = "Defeat Mountain Bandits",
		hint = "Climb the stairs up Bandit Hill, west of the village. Try your new class skills (K opens the skill tree).",
		at = { spawn = "MountainBandit" }, reward = { beli = 400, exp = 300, job = 200, items = { { "SteelOre", 3 } } },
	},
	{
		-- 0.1.394 (owner): no free ship at the start; buy the Dinghy before leaving Daybreak (save v4 inserted it here)
		id = "T10S", island = "Daybreak", title = "A Ship of Your Own", ship = true,
		dialog = { "You're ready for the sea, but the sea wants a boat. The Shipwright sells a little Dinghy, and the Doubloons you earned on this island cover it.", "Buy it and it comes corked in a bottle, ready to uncork on open water." },
		goal = { kind = "Ship" }, text = "Buy a Dinghy from the Shipwright",
		hint = SHIP_HINT, hintTouch = SHIP_HINT_TOUCH,
		at = { npc = "Shipwright" }, reward = { exp = 60, job = 30 },
	},
	-- 0.1.430 (owner, 12 Dec): "Set Sail!" (Uncork your ship) and "The Serpent at the Gate" left the chain (save v5).
	-- After the Dinghy the quest is straight "Reach Conch Bay"; the Bay Serpent fight is an in-the-moment quest
	-- (Q.Events.BaySerpent) that pops up when the first-sail serpent rises. Rowan hands over the Echo Conch here
	-- (QuestService.GiveConch): the dialog below is its intro, so new players hear it with the step.
	{
		id = "T13", island = "Daybreak", title = "Next Port: Conch Bay",
		dialog = {
			"You're ready for the sea. One last gift before you go: this Echo Conch. The little crab inside can ring a shop for you from anywhere. Pick it on your hotbar and open SHOP.",
			"It orders from the General Store and the crab charges a bit for delivery. If the townsfolk ever turn on you and the shops won't serve you, it rings the Black Market instead: they still deliver, by cargo gull, but they charge more.",
			"Now your ship: pick the Ship in a Bottle on your hotbar and click open water to uncork it. Steer with A/D, raise sails with W.",
			"Sail west and follow the quest mark on your compass. Keep north of the dark, still water far to the south: that is the Doldrums, no wind and Leviathans. And keep your fists ready past the harbor.",
		},
		goal = { kind = "Reach", target = "ConchBay" }, text = "Reach Conch Bay",
		hint = "Pick the Ship in a Bottle, click open water, then follow the dotted line west. Dock with T near the pier.",
		at = { island = "ConchBay" }, reward = { beli = 800, exp = 400, job = 200 },
	},

	-- ========== Conch Bay: Marine Outpost ==========
	{
		id = "C01", island = "ConchBay", title = "Under the Axe",
		dialog = { "A pirate? A Marine? Nobody's decided yet, eh. Lieutenant Pell. This outpost is run by a brute with an axe for an arm.", "Before we talk business, thin out the rowdy recruits on the training grounds." },
		goal = { kind = "Talk", target = "Guide" }, text = "Talk to Lieutenant Pell",
		at = { npc = "Guide" }, reward = { beli = 200, exp = 200, job = 100 },
	},
	{
		id = "C02", island = "ConchBay", title = "Drill Sergeant",
		dialog = { "Ten recruits. Don't hurt them too badly." },
		goal = { kind = "Kill", target = "MarineRecruit", count = 10 }, text = "Defeat Marine Recruits",
		at = { spawn = "MarineRecruit" }, reward = { beli = 600, exp = 900, job = 500 },
	},
	{
		id = "C03", island = "ConchBay", title = "Hands on Deck",
		dialog = { "One ship, two cannons, one crewman? Each cannon needs a hand to fire. Sailors looking for a ship hang around the Tavern: talk to one and recruit them." },
		goal = { kind = "Hire" }, text = "Recruit a sailor at the Tavern",
		hint = "More crew = more cannons fire per volley.",
		at = { npc = "Tavern" }, reward = { beli = 500, exp = 300, job = 150 },
	},
	{
		id = "C04", island = "ConchBay", title = "Guard Dogs",
		dialog = { "The guard wolves broke loose again. Round them up." },
		goal = { kind = "Kill", target = "GuardWolf", count = 8 }, text = "Defeat Guard Wolves",
		at = { spawn = "GuardWolf" }, reward = { beli = 800, exp = 1300, job = 700, items = { { "SteelOre", 5 } } },
	},
	{
		id = "C05", island = "ConchBay", title = "Baptism of Fire",
		dialog = { "Real sailors fight at sea. Sail out and sink an enemy ship. Click the water to fire, F fires at the nearest target." },
		goal = { kind = "Sink", count = 1 }, text = "Sink an NPC ship",
		hint = "Green firing arcs = cannons ready. Lead moving ships.",
		at = { sea = true }, reward = { beli = 1500, exp = 1600, job = 800, items = { { "IronIngot", 4 }, { "Gunpowder", 4 } } },
	},
	{
		id = "C06", island = "ConchBay", title = "Riflemen on the Wall",
		dialog = { "Last job: the riflemen on the garrison wall are getting trigger-happy." },
		goal = { kind = "Kill", target = "MarineRifleman", count = 10 }, text = "Defeat Marine Riflemen",
		at = { spawn = "MarineRifleman" }, reward = { beli = 1200, exp = 2200, job = 1100 },
	},
	{
		-- G1 (0.1.477, Brief B): each island's own boss is the climax of its chapter (party damage counts: every
		-- contributor gets the Kill event in MonsterService rewards()); it drops a Sea Chart Piece + a Sealed Order
		id = "C06B", island = "ConchBay", title = "The Axe Comes Down",
		dialog = { "That's the last of the riflemen. Only the Axe-Arm Captain is left, in the garrison yard. He answers to nobody. Let's change that." },
		goal = { kind = "Kill", target = "AxeCaptain", count = 1 }, text = "Defeat the Axe-Arm Captain",
		hint = "He swings slow and hard: dash out when the axe glows. Party damage counts. He comes back 8 min after he falls.",
		at = { boss = "ConchBay" }, reward = { beli = 1200, exp = 2640, job = 1320, items = { { "SeaChartPiece", 1 } } },
	},
	{
		id = "C07", island = "ConchBay", title = "Circus Lights",
		dialog = { "Word is a circus gang took over Marmalade Town to the south-west. Go see what's happening." },
		goal = { kind = "Reach", target = "Marmalade" }, text = "Reach Marmalade Town",
		at = { island = "Marmalade" }, reward = { beli = 2000, exp = 2500, job = 1200 },
	},

	-- ========== Marmalade Town ==========
	{
		id = "M01", island = "Marmalade", title = "Empty Streets",
		dialog = { "Shh! Mayor Biscuit. The whole town is hiding from Captain Confetti's circus. Help us, will you?" },
		goal = { kind = "Talk", target = "Guide" }, text = "Talk to Mayor Biscuit",
		at = { npc = "Guide" }, reward = { beli = 500, exp = 1500, job = 700 },
	},
	{
		id = "M02", island = "Marmalade", title = "Send in the Clowns",
		dialog = { "Clown grunts everywhere. Twelve should send a message." },
		goal = { kind = "Kill", target = "ClownGrunt", count = 12 }, text = "Defeat Clown Grunts",
		at = { spawn = "ClownGrunt" }, reward = { beli = 1500, exp = 5000, job = 2500 },
	},
	{
		id = "M03", island = "Marmalade", title = "Sharpen Up",
		dialog = { "Your gear's looking dull. The Blacksmith can refine it: +1 to +4 never fails." },
		goal = { kind = "Refine" }, text = "Refine a piece of gear",
		hint = "Talk to the Blacksmith, pick an item, press Refine.",
		at = { npc = "Blacksmith" }, reward = { beli = 1000, exp = 2000, job = 1000, items = { { "SteelOre", 8 } } },
	},
	{
		id = "M04", island = "Marmalade", title = "Acrobatics",
		dialog = { "The acrobats jump between the rooftops. Knock them down." },
		goal = { kind = "Kill", target = "CircusAcrobat", count = 10 }, text = "Defeat Circus Acrobats",
		at = { spawn = "CircusAcrobat" }, reward = { beli = 2000, exp = 6500, job = 3200 },
	},
	{
		id = "M05", island = "Marmalade", title = "Lion Tamer",
		dialog = { "And the lions. Of course there are lions." },
		goal = { kind = "Kill", target = "CircusLion", count = 8 }, text = "Defeat Circus Lions",
		at = { spawn = "CircusLion" }, reward = { beli = 2500, exp = 8000, job = 4000, items = { { "TidecoreShard", 1 } } },
	},
	{
		id = "M05B", island = "Marmalade", title = "Curtain Call",
		dialog = { "The lions are back in their cages. Captain Confetti is still in the Big Top, taking bows nobody asked for. Bring the curtain down." },
		goal = { kind = "Kill", target = "CaptainConfetti", count = 1 }, text = "Defeat Captain Confetti",
		hint = "He splits apart and comes back together: hit the biggest piece. Party damage counts. He comes back 9 min after he falls.",
		at = { boss = "Marmalade" }, reward = { beli = 2500, exp = 9600, job = 4800, items = { { "SeaChartPiece", 1 } } },
	},
	{
		id = "M06", island = "Marmalade", title = "Up the Slope",
		dialog = { "Thank you, sailor! North-west of here there's a quiet village on a hill. Too quiet, some say." },
		goal = { kind = "Reach", target = "Honeyslope" }, text = "Reach Honeyslope Village",
		at = { island = "Honeyslope" }, reward = { beli = 3000, exp = 9000, job = 4500 },
	},

	-- ========== Honeyslope Village ==========
	{
		id = "H01", island = "Honeyslope", title = "Nanny's Worry",
		dialog = { "Oh dear, a visitor. I'm Nanny Clove, I look after the manor. Strange cat-eyed pirates prowl at night." },
		goal = { kind = "Talk", target = "Guide" }, text = "Talk to Nanny Clove",
		at = { npc = "Guide" }, reward = { beli = 1000, exp = 5000, job = 2500 },
	},
	{
		id = "H02", island = "Honeyslope", title = "Night Prowlers",
		dialog = { "They come down the slope by the dozen." },
		goal = { kind = "Kill", target = "NightCatPirate", count = 12 }, text = "Defeat Night Cat Pirates",
		at = { spawn = "NightCatPirate" }, reward = { beli = 3000, exp = 14000, job = 7000 },
	},
	{
		id = "H03", island = "Honeyslope", title = "Snap Out of It",
		dialog = { "Some of the villagers were hypnotized into joining them!" },
		goal = { kind = "Kill", target = "HypnoThug", count = 10 }, text = "Defeat Hypno Thugs",
		at = { spawn = "HypnoThug" }, reward = { beli = 3500, exp = 17000, job = 8500 },
	},
	{
		id = "H04", island = "Honeyslope", title = "Sharp Claws",
		dialog = { "The claw-cats guard the cliffs behind the manor. Be careful." },
		goal = { kind = "Kill", target = "ClawCat", count = 8 }, text = "Defeat Claw Cats",
		at = { spawn = "ClawCat" }, reward = { beli = 4000, exp = 20000, job = 10000, items = { { "TidecoreShard", 2 } } },
	},
	{
		id = "H04B", island = "Honeyslope", title = "Quiet as Fog",
		dialog = { "The claw-cats are gone, but their captain is not. Silent Claw Captain walks the manor cliffs at night. Please, stop him." },
		goal = { kind = "Kill", target = "SilentClaw", count = 1 }, text = "Defeat Silent Claw Captain",
		hint = "He strikes from behind: keep moving and watch for the glow. Party damage counts. He comes back 10 min after he falls.",
		at = { boss = "Honeyslope" }, reward = { beli = 4000, exp = 24000, job = 12000, items = { { "SeaChartPiece", 1 } } },
	},
	{
		id = "H05", island = "Honeyslope", title = "Smell of Dinner",
		dialog = { "Sailors say there's a restaurant floating out at sea, shaped like a giant fish." },
		goal = { kind = "Reach", target = "Barracuda" }, text = "Reach Barracuda Bistro",
		at = { island = "Barracuda" }, reward = { beli = 5000, exp = 24000, job = 12000 },
	},

	-- ========== Barracuda Bistro ==========
	{
		id = "B01", island = "Barracuda", title = "Table for One",
		dialog = { "Welcome to the Barracuda! Head Chef Gusto. Sit, eat... and maybe help us with the pirates banging on the doors." },
		goal = { kind = "Talk", target = "Guide" }, text = "Talk to Head Chef Gusto",
		at = { npc = "Guide" }, reward = { beli = 2000, exp = 12000, job = 6000 },
	},
	{
		id = "B02", island = "Barracuda", title = "No Shoes, No Service",
		dialog = { "Raiders from the Iron Armada. Throw them out." },
		goal = { kind = "Kill", target = "ArmadaRaider", count = 12 }, text = "Defeat Armada Raiders",
		at = { spawn = "ArmadaRaider" }, reward = { beli = 5000, exp = 32000, job = 16000 },
	},
	{
		id = "B03", island = "Barracuda", title = "Hungry Pirates",
		dialog = { "The starving ones are the worst. They eat the furniture." },
		goal = { kind = "Kill", target = "StarvedPirate", count = 10 }, text = "Defeat Starved Pirates",
		at = { spawn = "StarvedPirate" }, reward = { beli = 6000, exp = 38000, job = 19000 },
	},
	{
		id = "B04", island = "Barracuda", title = "Armada at Sea",
		dialog = { "Their fleet is circling the restaurant. Sink a few ships." },
		goal = { kind = "Sink", count = 3 }, text = "Sink NPC ships",
		at = { sea = true }, reward = { beli = 9000, exp = 45000, job = 22000, items = { { "TreasureMap", 1 } } },
	},
	{
		-- (B04 is a Sink step: the rewards follow B03, the last Kill step, as the brief says)
		id = "B04B", island = "Barracuda", title = "Pride of the Armada",
		dialog = { "Three ships down, and " .. BOSS.ArmadaAdmiral.full .. " himself is out there on his flagship, shouting at the sea. Sink his pride, sailor. The kitchen is counting on you." },
		goal = { kind = "Kill", target = "ArmadaAdmiral", count = 1 }, text = "Defeat " .. BOSS.ArmadaAdmiral.full,
		hint = "He fights at sea by the restaurant: fight from your deck. Party damage counts. He comes back 12 min after he falls.",
		at = { boss = "Barracuda" }, reward = { beli = 6000, exp = 45600, job = 22800, items = { { "SeaChartPiece", 1 } } },
	},
	{
		id = "B05", island = "Barracuda", title = "Tangerine Breeze",
		dialog = { "You've a good appetite for trouble. The Mikan Isles are next. Watch out for the sharkfolk." },
		goal = { kind = "Reach", target = "Mikan" }, text = "Reach the Mikan Isles",
		at = { island = "Mikan" }, reward = { beli = 10000, exp = 50000, job = 25000 },
	},

	-- ========== Mikan Isles ==========
	{
		id = "K01", island = "Mikan", title = "The Grove Keeper",
		dialog = { "Granny Rind, I tend the tangerine groves. The sharkfolk from Sawtooth Park take a 'tax' every month. I'm tired of paying." },
		goal = { kind = "Talk", target = "Guide" }, text = "Talk to Granny Rind",
		at = { npc = "Guide" }, reward = { beli = 3000, exp = 25000, job = 12000 },
	},
	{
		id = "K02", island = "Mikan", title = "Fin Collectors",
		dialog = { "Start with the brawlers by the windmill." },
		goal = { kind = "Kill", target = "SharkfolkBrawler", count = 12 }, text = "Defeat Sharkfolk Brawlers",
		at = { spawn = "SharkfolkBrawler" }, reward = { beli = 9000, exp = 65000, job = 32000 },
	},
	{
		id = "K03", island = "Mikan", title = "Sawteeth",
		dialog = { "Then the saw-nosed raiders." },
		goal = { kind = "Kill", target = "SawfolkRaider", count = 10 }, text = "Defeat Sawfolk Raiders",
		at = { spawn = "SawfolkRaider" }, reward = { beli = 10000, exp = 75000, job = 37000 },
	},
	{
		id = "K04", island = "Mikan", title = "Eight Arms",
		dialog = { "The octopus brutes guard the park gate." },
		goal = { kind = "Kill", target = "OctofolkBrute", count = 8 }, text = "Defeat Octofolk Brutes",
		at = { spawn = "OctofolkBrute" }, reward = { beli = 12000, exp = 85000, job = 42000, items = { { "TidecoreShard", 3 } } },
	},
	{
		id = "K04B", island = "Mikan", title = "The Last Tax",
		dialog = { "The gate is open. Sawtooth sits in his palace counting our tangerines. Today he pays us back." },
		goal = { kind = "Kill", target = "SawtoothOverlord", count = 1 }, text = "Defeat Sawtooth",
		hint = "Stay out of his charge line, then hit him while he turns. Party damage counts. He comes back 13 min after he falls.",
		at = { boss = "Mikan" }, reward = { beli = 12000, exp = 102000, job = 50400, items = { { "SeaChartPiece", 1 } } },
	},
	{
		id = "K05", island = "Mikan", title = "Last Harbor",
		dialog = { "Every pirate's last stop before the Crimson Wall is Epilogue Town. Go, and don't forget us." },
		goal = { kind = "Reach", target = "Epilogue" }, text = "Reach Epilogue Town",
		at = { island = "Epilogue" }, reward = { beli = 15000, exp = 100000, job = 50000 },
	},

	-- ========== Epilogue Town ==========
	{
		id = "E01", island = "Epilogue", title = "Town of Beginnings and Ends",
		dialog = { "Harbor Master Vane. Everyone who's anyone passed through this harbor. Bounty hunters too, and they're looking at you." },
		goal = { kind = "Talk", target = "Guide" }, text = "Talk to Harbor Master Vane",
		at = { npc = "Guide" }, reward = { beli = 5000, exp = 50000, job = 25000 },
	},
	{
		id = "E02", island = "Epilogue", title = "Hunted",
		dialog = { "Turn the tables on the bounty hunters." },
		goal = { kind = "Kill", target = "BountyHunter", count = 12 }, text = "Defeat Bounty Hunters",
		at = { spawn = "BountyHunter" }, reward = { beli = 15000, exp = 140000, job = 70000 },
	},
	{
		id = "E03", island = "Epilogue", title = "Elite Patrol",
		dialog = { "Marine elites patrol the plaza. Show them you're ready." },
		goal = { kind = "Kill", target = "MarineElite", count = 10 }, text = "Defeat Marine Elites",
		at = { spawn = "MarineElite" }, reward = { beli = 18000, exp = 160000, job = 80000 },
	},
	{
		id = "E04", island = "Epilogue", title = "Into the Mist",
		dialog = { "The mist soldiers came with the fog. Nobody knows who leads them." },
		goal = { kind = "Kill", target = "MistSoldier", count = 10 }, text = "Defeat Mist Soldiers",
		at = { spawn = "MistSoldier" }, reward = { beli = 20000, exp = 180000, job = 90000, items = { { "PureTidecore", 1 } } },
	},
	{
		id = "E05", island = "Epilogue", title = "The Crimson Wall",
		-- O1 (owner, 7 Dec 2026, docs/Plan-Origins-v2.md 1.1): a board of trials instead of "reach Lv.70" (Q.Trials below)
		dialog = { "Beyond this town stands the Crimson Wall, and water that flows uphill. Only the strong climb Backflow Peak.", "Strength is not a number on a sheet, Captain. Prove it: take on the Trials of the Wild Current, in any order you like.", "Pass every trial and reach Lv.70, and the way to the Grand Current is yours." },
		goal = { kind = "Trials", count = 6, level = 70 }, text = "Trials of the Wild Current + Lv.70",
		hint = "Open Quests -> Story to see the trials board. Each trial pays a big EXP reward on its own.",
		at = { island = "Epilogue" }, reward = { beli = 50000, items = { { "TreasureWood", 1 } } },
	},
	-- ===== G2 (0.1.478, Brief B phase 2): the saga's finale on Epilogue, after the Trials =====
	-- Your Origin's mentor is held on the platform of the Mist Commodore's square on a sealed order (Q.Mentors). The
	-- Commodore is the honest wall: he loses a fair fight, reads the order again and frees them himself. Kid-safe: the
	-- mentor only stands there in Seastone cuffs (Controllers/FinaleMentor, client-local), the player is never on the
	-- platform. E09 is a Talk to the mentor (FinaleTalk -> Cutscenes "Finale_<origin>" -> FinaleDone, QuestService).
	{
		id = "E06", island = "Epilogue", title = "A Name on the Platform",
		dialog = { "Captain. The Mist Commodore posted a notice at dawn. Someone you know is held on the platform in the square, on a sealed order." },
		goal = { kind = "Talk", target = "Guide" }, text = "Talk to Harbor Master Vane",
		reward = { beli = 15000, exp = 60000, job = 30000 },
	},
	{
		id = "E07", island = "Epilogue", title = "Clear the Square",
		dialog = { "His mist soldiers ring the square. Thin them out, then face him. He won't run." },
		goal = { kind = "Kill", target = "MistSoldier", count = 8 }, text = "Defeat Mist Soldiers",
		hint = "Your compass marks their post. Party damage counts.",
		at = { spawn = "MistSoldier" }, reward = { beli = 20000, exp = 150000, job = 75000 },
	},
	{
		id = "E08", island = "Epilogue", title = "The Honest Wall", speaker = "Mist Commodore",
		dialog = { "I don't like this order either. But an order stands until someone beats me. Try." },
		goal = { kind = "Kill", target = "MistCommodore", count = 1 }, text = "Defeat the Mist Commodore",
		hint = "Party damage counts. He comes back 15 min after he falls.",
		at = { boss = "Epilogue" }, reward = { beli = 20000, exp = 216000, job = 108000 },
	},
	{
		id = "E09", island = "Epilogue", title = "Climb, Then", speaker = "Mist Commodore",
		dialog = {}, -- (filled per Origin below: the cutscene's lines, shown as a dialog if the cutscene cannot play)
		goal = { kind = "Talk", target = "Mentor" }, text = "Talk to your mentor on the platform",
		hint = "The platform stands at the north end of the Commodore's square.",
		at = { npc = "Mentor" },
		-- (E04 x1.5 for beli / exp / job; the 6th piece + the chart swap + the title are paid by QuestService.finale)
		reward = { beli = 30000, exp = 270000, job = 135000, items = { { "SeaChartPiece", 1 } } },
	},
}

-- G2 (0.1.478): who waits on the platform, by Origin (`teacher` of Config/Tutorial.Origins = the NPC's map name).
-- `held` = why (Vane's second line in E06), `freed` = their line once the cuffs are off (E09 cutscene).
Q.Mentors = {
	Castaway = { name = "Rowan", held = "It's Rowan. Sailed all night from Daybreak to find you and walked straight into the Commodore's men.",
		freed = "Told you I'd catch up. ...Fine. You caught up to me." },
	MarineCadet = { name = "Instructor Halyard", held = "It's Instructor Halyard. Charged with asking too many questions about missing powder.",
		freed = "Late again, cadet. ...This once, I'll allow it." },
	BountyHunter = { name = "Old Gaff", held = "It's Old Gaff. Held for 'selling names to the wrong side.' Gaff says he never sold yours.",
		freed = "Never sold your name, kid. Not for any price. Now let's go." },
	Outlaw = { name = "Rattle Jack", held = "It's Rattle Jack. Caught on the docks with a Rumhold mark and no ship to run to.",
		freed = "Knew you'd come. Rumhold looks after its own." },
	RelicSeeker = { name = "Professor Quill", held = "It's Professor Quill. They want the tide-script pages he carries. He won't give them up.",
		freed = "The pages are safe, and so am I. Thank you, my friend." },
}
Q.MentorDefault = "Castaway" -- (no Origin / an unknown one)
function Q.MentorOf(origin)
	return Q.Mentors[origin or ""] or Q.Mentors[Q.MentorDefault]
end
Q.FinaleLines = {
	first = "You won fair. So I read the order again. No name. Only a ring seal, three waves.",
	unlock = "I don't hold people for a wax seal. Unlock them.",
	climb = "That order came from past the Crimson Wall. Climb, then. Find out who signs these.",
	last = "The Wall is open to you, Captain. The rest of the sea is waiting.", -- (Vane, after the cutscene)
}
-- the platform, from the island boss spot in island-local studs (World/Epilogue bossSquare: z - 26)
Q.FinalePlatform = Vector2.new(0, -26)
Q.FinaleChart = "FirstSeaChart" -- the 6 Sea Chart Pieces turn into this once E09 is done
Q.FinaleTitle = "BreakerOfSeals"
do
	local byId = {}
	for _, s in ipairs(Q.Main) do
		byId[s.id] = s
	end
	local e06, e09 = byId.E06, byId.E09
	e06.originDialog, e09.originDialog = {}, {}
	for origin, m in pairs(Q.Mentors) do
		e06.originDialog[origin] = { e06.dialog[1], m.held }
		e09.originDialog[origin] = { Q.FinaleLines.first, Q.FinaleLines.unlock, m.name .. ": \"" .. m.freed .. "\"", Q.FinaleLines.climb }
	end
	e06.dialog = e06.originDialog[Q.MentorDefault]
	e09.dialog = e09.originDialog[Q.MentorDefault]
end

-- G1/G2 (0.1.477, Brief B, Story Bible sec 6): every island boss carried a Sealed Order: no signature, only a wax ring
-- seal with three waves (never a crown). Keyed by the boss step that hands it over. Each one opens the next "Reach"
-- step's dialog (SealedShow: boss step -> that step), then the island guide reacts (SealedReact), then the step's own
-- lines. Phase 2 lists the same strings in Quests -> Story.
Q.SealedOrders = {
	C06B = "SEALED ORDER: Sell the outpost's spare powder to the bearer. Ask no names. Payment by gull.",
	M05B = "SEALED ORDER: Keep the town in its tent and the Marines busy chasing clowns. No ship leaves Marmalade.",
	H04B = "SEALED ORDER: Buy the hill, buy the harbor. Old charts found in the manor go to the bearer, unread.",
	B04B = "SEALED ORDER: Powder for the Armada, paid in full. In return, sink any ship that carries tide-script charts.",
	K04B = "SEALED ORDER: The grove tax goes to the bearer each month. The patrol has been paid to look the other way.",
	-- G2 (0.1.478): the sixth, read by the Mist Commodore after the fight (E09); it is not prepended to any dialog
	E09 = "SEALED ORDER: Hold the bearer's friend on the platform until the chart they carry is surrendered.",
}
Q.SealedOrderList = { "C06B", "M05B", "H04B", "B04B", "K04B", "E09" } -- (in story order; Quests -> Story lists each one once its step is done)
Q.SealedPieces = { "C06B", "M05B", "H04B", "B04B", "K04B" } -- (the boss steps that pay a Sea Chart Piece before the finale)
Q.SealedShow = { C06B = "C07", M05B = "M06", H04B = "H05", B04B = "B05", K04B = "K05" }
Q.SealedReact = {
	C06B = "No signature. Just a ring of wax with three waves in it. Whoever pays in that seal, it isn't the Marines. Keep it.",
	M05B = "He was PAID to scare us? ...The same ring seal. Three waves. Take it, I never want to see it again.",
	H04B = "I know that seal. I saw it on a ship long ago, before I kept house. ...Don't ask me more. Not yet.",
	B04B = "Who pays a warlord to drown MAPS? Three waves again. Something stinks worse than my fish stock.",
	K04B = "Five islands, one seal. Somebody big is buying this whole sea, one bully at a time.", -- (the pattern beat: last)
}
do
	local byId = {}
	for _, s in ipairs(Q.Main) do
		byId[s.id] = s
	end
	for boss, show in pairs(Q.SealedShow) do
		local s = byId[show]
		local lines = { "(" .. Q.SealedOrders[boss] .. ")", Q.SealedReact[boss] }
		for _, l in ipairs(s.dialog) do
			table.insert(lines, l)
		end
		s.dialog = lines
	end
end

-- 0.1.477 (v6 save migration, by step id): the chain as it was in SaveVersion 5, before the G1 boss steps went in.
-- QuestService.questOf maps a v5 q.step to the same id in today's Q.Main. Never edit this list.
Q.MainIdsV5 = {
	"T01", "T02", "T03", "T04", "T05", "T06", "T07", "T08", "T09", "T09B", "T10", "T10S", "T13",
	"C01", "C02", "C03", "C04", "C05", "C06", "C07",
	"M01", "M02", "M03", "M04", "M05", "M06",
	"H01", "H02", "H03", "H04", "H05",
	"B01", "B02", "B03", "B04", "B05",
	"K01", "K02", "K03", "K04", "K05",
	"E01", "E02", "E03", "E04", "E05",
}
-- 0.1.478 (v7): the chain in SaveVersion 6 (with the G1 boss steps), before the G2 finale E06-E09. Never edit.
Q.MainIdsV6 = {
	"T01", "T02", "T03", "T04", "T05", "T06", "T07", "T08", "T09", "T09B", "T10", "T10S", "T13",
	"C01", "C02", "C03", "C04", "C05", "C06", "C06B", "C07",
	"M01", "M02", "M03", "M04", "M05", "M05B", "M06",
	"H01", "H02", "H03", "H04", "H04B", "H05",
	"B01", "B02", "B03", "B04", "B04B", "B05",
	"K01", "K02", "K03", "K04", "K04B", "K05",
	"E01", "E02", "E03", "E04", "E05",
}

-- R5 (0.1.27): a short prologue on each Origin's home island (World/OriginIslands), played before the Daybreak
-- tutorial. Saved as quest.pro = { origin, i, v } (OriginService.Apply starts it).
-- C3 (0.1.219, docs/Plan-OriginCutscenes.md 3.3): it now opens with the Tutorial (Config/Tutorial: 7 training steps
-- with the Origin's teacher, the island's Kill step = the test, the island mini boss = the final test), then the
-- teacher hands over the Sea Chart + Ship in a Bottle (`kit`) and you sail to Daybreak. The Castaway trains on
-- Daybreak with Rowan, then goes on with the main chain (T01 is skipped: you met Rowan already).
-- pro.v = Q.ProVersion; older saves are moved by step id (QuestService.questOf, Q.ProOld).
local Tutorial = require(script.Parent.Tutorial)
local SAIL_HINT = "Pick the Ship in a Bottle on your hotbar (its number key, or tap it), aim at open water, uncork. Then row or sail toward the arrow."
local function sailLines(teacher)
	return { teacher .. ": Your new ship is corked in its bottle. Uncork it at the shore, on open water.", "Daybreak lies west. Follow the arrow." }
end
local LETTER = { Castaway = "C", MarineCadet = "M", BountyHunter = "B", Outlaw = "O", RelicSeeker = "R" }
Q.TutLetter = LETTER

-- the 7 training steps of one Origin (Config/Tutorial Steps + that teacher's lines)
local function training(origin)
	local o = Tutorial.Origins[origin]
	local lines = Tutorial.Lines[origin]
	local out = {}
	for _, st in ipairs(Tutorial.Steps) do
		local dialog = lines[st.n]
		if st.n == 2 then -- the greeting is heard when you reach the teacher (step 1 completes -> step 2 speaks)
			dialog = table.clone(lines[1])
			for _, l in ipairs(lines[2]) do
				table.insert(dialog, l)
			end
		end
		table.insert(out, {
			id = "TU" .. st.n .. LETTER[origin], island = o.island, title = st.title, tut = st.n,
			dialog = dialog,
			goal = { kind = st.kind, target = st.kind == "Talk" and "Guide" or st.target, count = st.count },
			text = st.n == 1 and string.format(st.text, o.teacher) or st.text,
			hint = st.hint or ("Walk up to " .. o.teacher .. " and press T (tap Talk on phones)."),
			-- 0.1.432 (owner: no "talk to NPC" before the training is done): no step points at the teacher any more;
			-- a prop step points at its prop, the rest at nothing (you train where you stand)
			at = st.prop and { prop = st.prop } or (st.kind == "Talk" and { npc = "Guide" } or nil),
			reward = st.n == 1 and { beli = 100, exp = 20, job = 10 } or { beli = 20, exp = 15, job = 10 },
		})
	end
	return out
end

-- the final test: the island's mini boss
local function bossStep(origin, title, dialog, name, hint)
	local o = Tutorial.Origins[origin]
	return {
		id = "TU9" .. LETTER[origin], island = o.island, title = title, tut = 9, tutEnd = true,
		dialog = dialog,
		goal = { kind = "Kill", target = o.boss, count = 1 }, text = "Defeat " .. name,
		hint = hint .. " Its big blows glow first: dash away or parry.",
		at = { spawn = o.boss }, reward = { beli = 250, exp = 120, job = 80 },
	}
end

-- 0.1.394 (owner): no free ship; before sailing to Daybreak, buy the Dinghy from the home island's Shipwright
-- (pro v3 inserted it after the kit step; Q.ProOld2 moves v2 saves by step id)
local function shipStep(origin)
	local o = Tutorial.Origins[origin]
	return {
		id = "PS" .. LETTER[origin], island = o.island, title = "A Ship of Your Own", ship = true,
		dialog = { "One more thing before you sail: you need a boat. The Shipwright by the docks sells a little Dinghy, and what you earned here covers it.", "Buy it and it comes corked in a bottle." },
		goal = { kind = "Ship" }, text = "Buy a Dinghy from the Shipwright",
		hint = SHIP_HINT, hintTouch = SHIP_HINT_TOUCH,
		at = { npc = "Shipwright" }, reward = { exp = 30, job = 20 },
	}
end

local function chain(origin, story)
	local out = training(origin)
	for _, s in ipairs(story) do
		table.insert(out, s)
	end
	return out
end

Q.Prologue = {
	Castaway = training("Castaway"),
	MarineCadet = chain("MarineCadet", {
		{
			id = "PM2", island = "BastionRock", title = "Thieves in the Stores",
			dialog = { "Good. Now some real work, cadet. Gull Thieves keep raiding our supply sheds on the far shore. Shameful, on an academy island.", "Clear them out. Block their clubs, parry when they glint, then hit back." },
			goal = { kind = "Kill", target = "GullThief", count = 5 }, text = "Defeat Gull Thieves",
			hint = "The supply sheds are past the drill yard. Click to attack, hold F to block.",
			at = { spawn = "GullThief" }, reward = { beli = 150, exp = 60, job = 40, items = { { "MeatOnBone", 3 } } },
		},
		bossStep("MarineCadet", "The Gull Boss", { "Their leader just showed himself: Squall, the Gull Boss, between the raided sheds. He whistles for help, so finish him fast." }, "Squall the Gull Boss",
			"Squall waits between the raided sheds."),
		{
			id = "PM3", island = "BastionRock", title = "Your First Posting", kit = true,
			dialog = { "Squall down! Not bad for a greenhorn. Report to me in front of the academy.", "Your posting is Daybreak Island, just west of here. Old Rowan there trains every new sailor in these waters." },
			goal = { kind = "Talk", target = "Guide" }, text = "Report to Instructor Halyard",
			hint = "Instructor Halyard stands in front of the academy. Then buy your first ship from the Shipwright.",
			at = { npc = "Guide" }, reward = { beli = 100, exp = 30, job = 20 },
		},
		shipStep("MarineCadet"),
		{
			id = "PM4", island = "BastionRock", title = "Posted to Daybreak",
			dialog = sailLines("Instructor Halyard"),
			goal = { kind = "Arrive", target = "Daybreak" }, text = "Reach Daybreak Island",
			hint = SAIL_HINT,
			at = { island = "Daybreak" }, reward = { beli = 200, exp = 50, job = 30, items = { { "TangerineJuice", 3 } } },
		},
	}),
	BountyHunter = chain("BountyHunter", {
		{
			id = "PB1", island = "SmugglersHollow", title = "Fresh Paper",
			dialog = { "Not bad, kid. Now go read the Bounty Board by the wanted wall. That's where every hunter's money starts." },
			goal = { kind = "Talk", target = "BossBoard" }, text = "Read the Bounty Board",
			hint = "The Bounty Board stands by the wanted wall. Walk up and press T.",
			at = { npc = "BossBoard" }, reward = { beli = 100, exp = 20, job = 10 },
		},
		{
			id = "PB2", island = "SmugglersHollow", title = "Rats on the Wharf",
			dialog = { "(The board reads: WANTED, Ragmaw, Bandit Chief of Daybreak. 200 Doubloons. Under it, in charcoal: 'Small jobs pay rent.')", "Here's a small job for you. Dock Rats cut purses all along the wharf. Thin them out and I'll pay." },
			goal = { kind = "Kill", target = "DockRat", count = 5 }, text = "Defeat Dock Rats",
			hint = "The Dock Rats loiter at the far end of the wharf town. Click to attack, hold F to block.",
			at = { spawn = "DockRat" }, reward = { beli = 150, exp = 60, job = 40, items = { { "MeatOnBone", 3 } } },
		},
		bossStep("BountyHunter", "King of the Back Wharf", { "The rats have a king: Wharf King Nibbs, at the far end of the back wharf. He charges like a bull. Bring him down and the wharf is quiet." }, "Wharf King Nibbs",
			"Nibbs holds the far end of the back wharf."),
		{
			id = "PB3", island = "SmugglersHollow", title = "Small Jobs Pay Rent", kit = true,
			dialog = { "Nibbs, down? Ha! Come get your pay.", "And that Ragmaw poster: you're not ready for him. Not yet. Go to Daybreak. Rowan trains every greenhorn in these waters." },
			goal = { kind = "Talk", target = "Guide" }, text = "Collect your pay from Old Gaff",
			hint = "Old Gaff waits on the wharf street. Then buy your first ship from the Shipwright.",
			at = { npc = "Guide" }, reward = { beli = 100, exp = 30, job = 20 },
		},
		shipStep("BountyHunter"),
		{
			id = "PB4", island = "SmugglersHollow", title = "The Hunt Begins",
			dialog = sailLines("Old Gaff"),
			goal = { kind = "Arrive", target = "Daybreak" }, text = "Reach Daybreak Island",
			hint = SAIL_HINT,
			at = { island = "Daybreak" }, reward = { beli = 200, exp = 50, job = 30, items = { { "TangerineJuice", 3 } } },
		},
	}),
	Outlaw = chain("Outlaw", {
		{
			id = "PO2", island = "ShackleReef", title = "The Jailers Still Walk",
			dialog = { "Good. The Hulk Jailers lived through the wreck and they still count heads. They come for us at night.", "Push them back to their hulk. Block their blows, parry when they glow." },
			goal = { kind = "Kill", target = "HulkJailer", count = 5 }, text = "Defeat Hulk Jailers",
			hint = "The jailers guard the wrecked hulk on the rocky shore. Click to attack, hold F to block.",
			at = { spawn = "HulkJailer" }, reward = { beli = 150, exp = 60, job = 40, items = { { "MeatOnBone", 3 } } },
		},
		bossStep("Outlaw", "The Warden", { "Warden Grimbolt still stands guard in front of the hulk, keys on his belt. He slams the ground: get out of the way." }, "Warden Grimbolt",
			"Grimbolt stands on the sand in front of the hulk."),
		{
			id = "PO3", island = "ShackleReef", title = "A Price on Your Head", kit = true,
			dialog = { "You beat the Warden! Come back to the fire.", "But your face is on a poster now. Go to Daybreak. Old Rowan there asks no questions." },
			goal = { kind = "Talk", target = "Guide" }, text = "Report to Rattle Jack",
			hint = "Back to the camp fire. Then buy your first ship from the Shipwright.",
			at = { npc = "Guide" }, reward = { beli = 100, exp = 30, job = 20 },
		},
		shipStep("Outlaw"),
		{
			id = "PO4", island = "ShackleReef", title = "Slip Away",
			dialog = sailLines("Rattle Jack"),
			goal = { kind = "Arrive", target = "Daybreak" }, text = "Reach Daybreak Island",
			hint = SAIL_HINT,
			at = { island = "Daybreak" }, reward = { beli = 200, exp = 50, job = 30, items = { { "TangerineJuice", 3 } } },
		},
	}),
	RelicSeeker = chain("RelicSeeker", {
		{
			id = "PR2", island = "InkwellIsle", title = "Stolen Archive",
			dialog = { "Good. Now listen: that was the Marines. No flag, sealed orders from the World Government above them. They want this history gone.", "They are crating the books at their camp below the library hill. Take them back before their ship comes. They fight in drill: block, and parry when they glow." },
			goal = { kind = "Kill", target = "NavyRaider", count = 5 }, text = "Defeat Marine Raiders",
			hint = "Their camp is on the flat ground below the library hill. Click to attack, hold F to block.",
			at = { spawn = "NavyRaider" }, reward = { beli = 150, exp = 60, job = 40, items = { { "MeatOnBone", 3 } } },
		},
		bossStep("RelicSeeker", "The Digger", { "One more: Old Mott the Digger is tearing up the old dig for whatever the Marines missed. He calls his robbers when he's in trouble." }, "Old Mott the Digger",
			"Old Mott digs in the middle of the dig site."),
		{
			id = "PR3", island = "InkwellIsle", title = "Under Daybreak", kit = true,
			dialog = { "The dig is safe. Bring me what you found.", "With your notes and the books back, the old tide-script lines up: the ruins lie under Daybreak." },
			goal = { kind = "Talk", target = "Guide" }, text = "Bring the books to Professor Quill",
			hint = "Professor Quill waits by the path below the library. Then buy your first ship from the Shipwright.",
			at = { npc = "Guide" }, reward = { beli = 100, exp = 30, job = 20 },
		},
		shipStep("RelicSeeker"),
		{
			id = "PR4", island = "InkwellIsle", title = "Follow the Map",
			dialog = sailLines("Professor Quill"),
			goal = { kind = "Arrive", target = "Daybreak" }, text = "Reach Daybreak Island",
			hint = SAIL_HINT,
			at = { island = "Daybreak" }, reward = { beli = 200, exp = 50, job = 30, items = { { "TangerineJuice", 3 } } },
		},
	}),
}
-- C3: the prologue save version, and the step ids of the chains before it (an old save's pro.i is moved by id; a
-- step that no longer exists lands on the first story step after the training)
Q.ProVersion = 3 -- v3 (0.1.394): the Ship step after the kit step (Q.ProOld2)
Q.ProOld = {
	MarineCadet = { "PM1", "PM2", "PM3", "PM4" },
	BountyHunter = { "PB1", "PB2", "PB3", "PB4" },
	Outlaw = { "PO1", "PO2", "PO3", "PO4" },
	RelicSeeker = { "PR1", "PR2", "PR3", "PR4" },
}

Q.TutorialEnd = 12 -- steps 1..12 are the Daybreak tutorial (skippable; 0.1.394: +1 for "A Ship of Your Own";
-- 0.1.430: -2, Set Sail + the Bay Serpent left the chain)
-- quest save version: v2 inserted T12 (Bay Serpent) before "Next Port: Conch Bay" (QuestService migrates old saves)
Q.SaveVersion = 7 -- v2: Bay Serpent step inserted at 12; v3: Boar Hunt inserted at 10; v4: Buy a ship at 12 (0.1.394);
-- v5 (0.1.430): steps 13 (Set Sail) + 14 (Bay Serpent) removed: a save on either lands on "Reach Conch Bay" (13)
-- v6 (0.1.477): 5 island boss steps (C06B M05B H04B B04B K04B) inserted; saves move by step id (Q.MainIdsV5), a
-- finished chain stays finished, boss steps already passed are owed their Sea Chart Piece (quest.chartBack)
-- v7 (0.1.478): the finale E06-E09 appended after E05; a v6 save that had finished the chain goes to E06 (progress 0,
-- quest.oldEnd = true keeps the "Story" achievement), everything else keeps its step by id (Q.MainIdsV6)

-- 0.1.430 (owner): in-the-moment quests that pop up over the current step and give it back when they end. Not in
-- Q.Main, not saved (QuestService keeps them per session). BaySerpent = the first-sail serpent (BossService
-- firstSpawn): won when it dies, dropped when it dives away; the chain then goes on where it was.
Q.EventMaxTime = 600 -- s: an event quest still open after this ends without a reward (a beast lost some other way)
Q.Events = {
	BaySerpent = {
		id = "EV_BaySerpent", island = "Daybreak", title = "The Serpent at the Gate", event = true,
		dialog = { "(The Echo Conch rings: it's Rowan!) Hold fast, that's the Bay Serpent! Fight it from your deck: punch it when it comes close, fire your cannons if you have them.", "Watch the water: red lines show where it lunges and spits. Keep an eye on your hull, or outsail it if it's too much." },
		goal = { kind = "Kill", target = "BaySerpent", count = 1 }, text = "Defeat the Bay Serpent",
		hint = "Fight it from your deck, or sail away from it. Red lines on the water show its next attack.",
		won = { "(The Echo Conch rings again) Ha! The serpent's done for. Now on to Conch Bay: west, follow the quest mark on your compass." },
		lost = "The Bay Serpent dove back into the deep. Back on course: Conch Bay.",
		reward = { beli = 600, exp = 500, job = 250, items = { { "MeatOnBone", 5 } } },
	},
}

-- v2 prologue ids (before the Ship step): pro.i of a v2 save -> step id -> new index (QuestService.migratePro)
Q.ProOld2 = {}
for origin, ch in pairs(Q.Prologue) do
	local ids = {}
	for _, s in ipairs(ch) do
		if not s.ship then
			table.insert(ids, s.id)
		end
	end
	Q.ProOld2[origin] = ids
end

Q.ById = {}
for i, s in ipairs(Q.Main) do
	s.index = i
	Q.ById[s.id] = s
end
for origin, chain in pairs(Q.Prologue) do
	for i, s in ipairs(chain) do
		s.index = i
		s.prologue = origin
		Q.ById[s.id] = s
	end
end
for _, s in pairs(Q.Events) do
	Q.ById[s.id] = s -- (no index: never a chain step)
end

-- O1 Trials of the Wild Current (owner, 7 Dec 2026, docs/Plan-Origins-v2.md 1.1): the board of main step E05.
-- Any order; each trial pays its own reward the moment it is done (QuestService, saved in p.trials). Progress only
-- counts once the board is open (the player is on E05 or past it), so bosses beaten during the story do not count;
-- Legends count every story you ever finished. E05 itself completes when every trial that is not `soon` is done
-- and the player is Lv `goal.level`.
--   kind = "Boss"     defeat these bosses (`targets`; you count if you hurt it, damage share), `distinct` = different ones
--          "Legends"  finish this many Unique Scenarios (p.legend.done)
--          "SeaEvent" win a Sea Event (defend a convoy / loot a wreck / raze a camp / rob a convoy)
--          "Any"      any one of the `any` sub-goals: { kind = "Bounty" (collect a WANTED notice) | "HardHunt"
--                     (finish a Hunt on a monster of Lv >= Q.HardHuntLevel), count }
--          "Origin"   chapter 3 of your Origin (O6, 0.1.298: Config/OriginChapters.FinalDone)
-- reward = { exp (Job EXP = exp x Q.TrialJobShare), beli, items }
Q.HardHuntLevel = 45
Q.TrialJobShare = 0.6
Q.Trials = {
	{ id = "IronTide", name = "Iron Tide", icon = "⚓", kind = "Boss", targets = { "ArmadaAdmiral", "DepthsWarden", "SawtoothOverlord" }, distinct = true, count = 2,
		text = "Defeat 2 of the great Lv 50+ bosses: " .. BOSS.ArmadaAdmiral.full .. " of the Iron Armada, Depths Warden, Sawtooth. A share of the damage counts.",
		reward = { exp = 300000, beli = 25000, items = { { "SteelOre", 6 } } } },
	{ id = "StormBreaker", name = "Storm Breaker", icon = "⛈️", kind = "Boss", targets = { "MistCommodore" }, count = 1,
		text = "Bring down the Mist Commodore (Lv 72), master of the fog over Epilogue Town.",
		reward = { exp = 450000, beli = 40000, items = { { "SeaEgg", 1 } } } },
	{ id = "LegendsOfTheSea", name = "Legends of the Sea", icon = "⭐", kind = "Legends", count = 8,
		text = "Finish 8 Unique Scenarios. Nobody tells you where they are: listen to the rumors.",
		reward = { exp = 250000, beli = 20000, items = { { "TidecoreShard", 3 } } } },
	{ id = "SeaLordsToll", name = "Sea Lord's Toll", icon = "🌊", kind = "SeaEvent", count = 5,
		text = "Win 5 Sea Events: save or rob a convoy, loot a wreck, raze a pirate camp.",
		reward = { exp = 200000, beli = 20000, items = { { "RepairKit", 5 } } } },
	{ id = "HuntersMark", name = "Hunter's Mark", icon = "🎯", kind = "Any", count = 1,
		any = { { kind = "Bounty", count = 3, label = "WANTED notices collected" }, { kind = "HardHunt", count = 5, label = "Hunts of Lv 45+ monsters" } },
		text = "Collect 3 WANTED bounties, OR finish 5 Hunts on Lv 45+ monsters.",
		reward = { exp = 200000, beli = 20000, items = { { "SteelOre", 4 } } } },
	{ id = "OriginsCall", name = "Origin's Call", icon = "🧭", kind = "Origin", count = 1, -- O6 (0.1.298): open now
		text = "Finish chapter 3 of your Origin's own story (Quests -> Legends -> Your Origin). It opens at Lv 45.",
		reward = { exp = 300000, beli = 30000 } },
}
Q.TrialById = {}
for _, t in ipairs(Q.Trials) do
	Q.TrialById[t.id] = t
end
-- the board's goal = every trial that is open now (Origin's Call joins it in phase O6)
do
	local n = 0
	for _, t in ipairs(Q.Trials) do
		n += t.soon and 0 or 1
	end
	Q.ById.E05.goal.count = n
end

-- the lines a step's speaker says to this player (Origin-specific greetings on Daybreak)
function Q.DialogFor(step, origin)
	return step and (step.originDialog and origin and step.originDialog[origin] or step.dialog) or nil
end

function Q.SpeakerOf(step)
	return step and (step.speaker or Q.Guide[step.island]) or "Guide"
end

-- 0.1.368 source-story display names in every sentence (Config/StoryNames)
require(script.Parent.StoryNames).Deep(Q)

return Q
