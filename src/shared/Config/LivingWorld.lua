-- R6 Living World, the last four pieces (0.1.298-remake, docs/Plan-LivingWorld.md sec L5). Numbers + lines live here.
--   1. Aid: Marine / Pirate NPC ships and fort guns (CoastBatteryService) fire on whoever attacks a player they like.
--      Server: ShipService npcThink (Ship.AidTarget) + CoastBatteryService stepFort.
--   2. Gates: town guards shut a walled town's gate at night and to wanted players. Server: Services/TownGateService
--      (builds the gate leaves + guards at runtime, checks who crosses). Client: Controllers/TownGates (swings the
--      leaves locally, local collision for you).
--   3. Shanty: the crew plays a real shanty (a licensed track on the ship + lyric bubbles), a Cook leads on the fiddle.
--      Server: Services/ShipLifeService (ShipService moraleTick asks it). Client: Controllers/ShipLife.
--   4. Chatter: sailors talk to each other and to the captain on your ship (by what is going on), NPC ship crews
--      shout to each other when you sail close. Server: ShipLifeService.Tick. Client: Controllers/ShipLife bubbles.
-- Every name and line here is our own.
local LW = {}

-- ===== 1. Aid =====
LW.Aid = {
	Tier = 1, -- RepTier_<faction> at or above this (Friendly) = that faction's ships and forts take your side
	ShipRange = 650, -- studs from a helper NPC ship to the player's ship under attack
	Recent = 10, -- s: a ship that hit yours this recently counts as "attacking you" (as does one aiming at your ship)
	Chase = 900, -- a helper keeps after the attacker until it is this far (ordinary NPC chases drop at 520)
	AnnounceEvery = 60, -- s per helper per player between two "coming to help" toasts
	FortRecent = 12, -- s: a fort fires on a ship that hit a friend's ship this recently (inside its FireZone)
	Lines = {
		Marine = {
			"Hold fast, Captain! Coming about to help!",
			"Marine ship to your flank! Leave the brigands to us!",
			"Run out the guns, lads! A friend of the Marines is under fire!",
		},
		Pirate = {
			"Oi! Nobody sinks a friend of ours!",
			"We've got your back, mate! Broadside ready!",
			"Hah! Room for one more in this brawl!",
		},
		Town = { "Hang on, we'll draw their fire!" },
	},
	FortLine = "%s's guns cover you! (they fire on the ship that attacked you)",
}

-- ===== 2. Gates =====
-- x / z = RAW island-local spot of the gate (before WorldScale and the island's turn, like Config/CoastBatteries);
-- +Z local = outside. width / height = RAW opening. faction = whose guards: its Friendly+ players pass at night,
-- its Hostile ones never pass. Add a gate only where walls close the town (else people just walk around it).
LW.Gates = {
	{
		id = "ConchGarrison", island = "ConchBay", name = "Conch Bay Garrison", faction = "Marine",
		x = 0, z = 30.5, -- World/ConchBay: the garrison's south wall (FORT[4] - 1.5), gap 16, wall 12 high
		width = 16, height = 12, depth = 3,
		guard = { name = "Garrison Guard", hat = "marine" },
	},
}
LW.Gate = {
	Near = 20, -- studs: the gate swings open for an allowed player this close (by night: the guard opens it for you)
	Shout = 30, -- a barred player this close in front of the gate: a guard calls out
	ShoutEvery = 18, -- s per player
	Check = 0.25, -- s: server crossing check
	Push = 10, -- studs a barred player is put back outside the gate line
	Lane = 4, -- extra studs on each side of the opening that still count as "through the gate"
	Swing = 1.1, -- s the leaves take to open / close
}
LW.GateLines = {
	wanted = { "HALT! Your face is on our wall, pirate. Not one step further.", "Wanted folk don't pass this gate.", "Turn around before we fetch the shackles!" },
	hostile = { "You're not welcome here. Move along.", "The garrison remembers you. Off with you!" },
	hunted = { "You! The Inkwell reader! Orders say you don't pass.", "Scholars from Inkwell are wanted by the World Government. Halt!" }, -- 0.1.397 Relic Seeker hunt
	night = { "Gates are shut for the night. Come back at dawn.", "Who goes there? ...Not at this hour, stranger.", "Curfew! Nobody gets in after dark." },
	open = { "Evening. Go on through.", "Pass, friend.", "Mind your step, it's dark." },
	push = "The guards shove you back out of the gate!",
}

-- why the guards bar this player at this gate, or nil = they let you through.
-- o = { night, wanted, tier = RepTier_<gate faction> (-2..2), member = your Faction is the gate's faction,
-- hunted = the gate's faction hunts you right now (0.1.397: Relic Seeker vs the Marines, Services/HuntService) }
function LW.GateBarred(o)
	if o.wanted and not o.member then
		return "wanted"
	end
	if o.hunted and not o.member then
		return "hunted"
	end
	if not o.member and (o.tier or 0) <= -1 then
		return "hostile"
	end
	if o.night and not o.member and (o.tier or 0) < LW.Aid.Tier then
		return "night"
	end
	return nil
end

-- ===== 3. Shanty =====
LW.Shanty = {
	Music = "MusicShanty", -- Config/Sounds (licensed track played on the ship, heard around it)
	Seconds = 32, -- one song
	Every = 100, -- s between two songs (= the old SeaMorale.ShantyEvery)
	NeedCrew = 2, -- recruits aboard to sing...
	NeedCook = 1, -- ...or one Cook (the Cook plays the fiddle and leads)
	Below = 90, -- only when morale is under this
	Gain = 10, -- morale when a song starts
	CookGain = 4, -- extra when a Cook leads
	PerSecond = 0.3, -- while singing: + per second and no drain
	CalmAfterHit = 15, -- s: no singing this soon after the ship was hit
	Range = 160, -- studs: who hears it
	Duck = 0.3, -- your music channel drops to this while a shanty plays near you
	LyricEvery = 4.5, -- s between two lyric bubbles
	Instruments = { Cook = "fiddle", Rower = "drum", Gunner = "squeezebox", Carpenter = "tin whistle" },
	-- our own songs: name + lines sung in bubbles
	Songs = {
		{ name = "Haul Away the Morning", lines = { "Haul away, the wind is high!", "Haul away, boys, haul away!", "The gulls are crying, the sails are dry!", "We'll make the harbor by the end of day!" } },
		{ name = "Salt in the Barrel", lines = { "There's salt in the barrel and rum in the cup!", "Sing low, sing high!", "When the storm comes rolling we never give up!", "Sing low, sing high!" } },
		{ name = "Roll Her Home", lines = { "Roll her home on a silver tide!", "Heave ho, and away she goes!", "With a stout old crew and the sea so wide!", "Heave ho, and away she goes!" } },
		{ name = "The Gull and the Galleon", lines = { "A gull flew down to a galleon's mast...", "...and asked where the treasure lay!", "The captain laughed and the crew sang fast:", "'Tis the crew, little bird, every day!'" } },
		{ name = "Tide Waits for None", lines = { "Up with the anchor, the tide waits for none!", "Pull, me hearties, pull!", "We'll sail past the edge of the setting sun!", "Pull, me hearties, pull!" } },
	},
}

-- ===== 4. Chatter =====
LW.Chatter = {
	Every = { 40, 75 }, -- s between two talks on your ship
	First = { 12, 25 }, -- s after launch before the first one
	Reply = 3.4, -- s before the other sailor answers
	Range = 120, -- studs: who sees the bubbles
	Seconds = 6, -- a bubble stays
	CaptainChance = 0.35, -- an idle talk is a word to the captain instead of to a shipmate
	EnemyRange = 420, -- a hostile ship this close = battle talk
	Npc = { Every = { 18, 34 }, Near = 140 }, -- NPC ship crews talk when a player ship is this close
}

-- exchanges per topic: { "line", "reply" } (a reply needs a second sailor) or { "line" }.
-- {captain} = the captain's name, {mate} = the other sailor's name.
LW.Talk = {
	Idle = {
		{ "You ever think about settling down on an island?", "And miss all this salt? Never." },
		{ "{mate}, you snore like a foghorn.", "That's the ship creaking, liar." },
		{ "Bet you a doubloon we see a sea serpent today.", "You owe me three doubloons already." },
		{ "My gran said the sea keeps what it takes.", "Your gran never sailed with {captain}." },
		{ "Who's on galley duty tonight?", "Not me. Last time you all got sick." },
		{ "Best knot you know?", "The one that holds when the captain's looking." },
		{ "Nice day for it." },
	},
	Captain = {
		{ "Steady as she goes, Captain {captain}." },
		{ "Captain! Good wind today, aye?" },
		{ "Any orders, Captain? Crew's ready." },
		{ "Captain {captain}, the lads are glad to sail with you." },
	},
	Land = {
		{ "Land ho! I can smell fresh bread from here.", "That's the bilge, {mate}." },
		{ "Shore leave, Captain? Please say shore leave.", "Dream on." },
		{ "Island off the bow!" },
	},
	Night = {
		{ "Look at all them stars...", "Keep your eyes on the water, not the sky." },
		{ "Did you hear that? Something splashed.", "Fish. Probably. Hopefully." },
		{ "Lanterns lit, Captain." },
	},
	Storm = {
		{ "Hold on to something!", "I AM holding on! To you!" },
		{ "This storm's got teeth, Captain!", "Then we bite back! Reef the sails!" },
		{ "Lash it down! Everything!" },
	},
	LowMorale = {
		{ "How long since we saw land?", "Too long. I'm starting to talk to the mast." },
		{ "Captain... the crew's restless.", "Some music might help. Or food. Mostly food." },
		{ "I keep seeing shapes in the fog..." },
	},
	Battered = {
		{ "We're taking water!", "Then bail faster!" },
		{ "Captain! The hull won't take much more!" },
		{ "Patch her up, quick!" },
	},
	Enemy = {
		{ "Enemy sails! Guns ready!", "Ready and loaded!" },
		{ "Give 'em a broadside, Captain!" },
		{ "Here they come! Brace!", "Let 'em come!" },
	},
}
LW.NpcTalk = {
	Marine = {
		Idle = { { "Eyes on the horizon, sailor!", "Aye, sir!" }, { "Another quiet patrol...", "Don't jinx it." }, { "Keep those boots polished!" } },
		Battle = { { "Pirates! Man the guns!", "Fire at will!" }, { "For justice! FIRE!" }, { "Hold the line!" } },
	},
	Pirate = {
		Idle = { { "Where's that treasure map gone?", "You were using it as a napkin." }, { "Yo ho! More rum!" }, { "Quit hogging the hammock!" } },
		Battle = { { "Fresh plunder, boys!", "Board 'em!" }, { "Load the guns! Make 'em sing!" }, { "No mercy, no quarter!" } },
	},
	Town = {
		Idle = { { "Mind the cargo, it's fragile!", "It's barrels of fish." }, { "Fair winds, friends!" } },
		Battle = { { "Pirates! Run for it!" }, { "Throw the cargo if you have to!" } },
	},
}

-- topic for a talk on a player's ship. o = { enemy, hpShare, storm (0..1), morale, nearLand, night }
function LW.Topic(o, roll)
	roll = roll or 0.5
	if o.enemy then
		return "Enemy"
	end
	if (o.hpShare or 1) < 0.4 then
		return "Battered"
	end
	if (o.storm or 0) > 0.35 then
		return "Storm"
	end
	if (o.morale or 100) < 35 then
		return "LowMorale"
	end
	if o.nearLand then
		return "Land"
	end
	if o.night and roll < 0.5 then
		return "Night"
	end
	return roll < LW.Chatter.CaptainChance and "Captain" or "Idle"
end

-- 0.1.368 source-story display names in every sentence (Config/StoryNames)
require(script.Parent.StoryNames).Deep(LW)

return LW
