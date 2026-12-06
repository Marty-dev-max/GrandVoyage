-- Living monsters (U6 Legends, docs/Plan-Legends.md sec 6). Server: Services/MobLife (a plain module MonsterService
-- and MobBrain call). Client: Controllers/MobLife (speech bubbles, Zzz, the alarm whistle).
--  * Routine: humanoid camps (bandits, marines, clowns...) live by the clock. By day each one picks something to do for
--    a while: walk the camp's patrol ring, rest by the campfire, train on the dummy, or chat (speech bubbles). At night
--    they sleep around the fire (they see and hear you much later: sneak in) and one sentry keeps walking the ring.
--  * Alarm: a camp member that starts a fight whistles first (it stands still for WindUp seconds). Kill it before it
--    finishes and nobody comes. Otherwise its camp mates come ONE AT A TIME, a few seconds apart, not all at once.
--  * Escalation: clear the same monster ground (kill as many as its group is big) Clears times inside Window seconds and the next
--    wave brings an Elite Commander (a bigger, tougher one of that kind that whistles up helpers and can drop an
--    accessory).
--  * Skirmish: now and then a squad of the enemy faction marches on a faction camp (Marines on bandits, raiders on
--    Marines). Help a side: when the fight ends, everyone who helped the winners gets EXP + standing with them.
local L = {}

L.Routine = {
	ActFor = { 14, 26 }, -- seconds one activity lasts
	Weights = { patrol = 3, rest = 3, train = 2, chat = 2 },
	PatrolPoints = 5, -- points on the patrol ring (radius x PatrolRing around the camp)
	PatrolRing = 0.85,
	SeatRing = 6, -- studs from the campfire where they sit / sleep
	TrainEvery = 1.7, -- seconds between practice swings at the dummy
	TalkEvery = { 6, 11 }, -- seconds between two lines while chatting / resting
	Drowsy = 0.4, -- asleep: sight + hearing x this
	Sentries = 1, -- awake at night per camp
	Lines = {
		"Heard the Marines lost a whole ship last week.",
		"My sword's got more nicks than my teeth.",
		"Who ate the last biscuit? I'm asking nicely.",
		"Quiet night. Too quiet.",
		"Boss says we split the loot even. Boss can't count.",
		"I dreamt of a sea made of grog.",
		"Did you hear that? ...Nah, just the wind.",
		"One more raid and I'm buying a boat.",
		"Keep your voice down, the Captain's sleeping.",
		"Ever seen a sea king? Me neither. Don't want to.",
		"My feet hurt. Your turn to walk the fence.",
		"That greenhorn with the fists again? Bah.",
	},
	TrainLines = { "Hah!", "Take that!", "Again!", "Hyah!" },
	RestLines = { "*yawn*", "Ahh, warm fire.", "Pass the rum." },
}

L.Alarm = {
	WindUp = 1.8, -- seconds the caller stands whistling (kill it in time = nobody comes)
	Gap = { 1.5, 3 }, -- seconds between two camp mates arriving
	MaxHelpers = 6,
	Hold = 25, -- seconds the camp stays alarmed (one whistle per fight)
}

L.Escalate = {
	Clears = 3, -- clear the same ground this many times...
	Window = 600, -- ...within this many seconds
	Delay = 6, -- seconds after the last clear: the commander walks in
	HpMult = 4,
	AtkMult = 1.4,
	ExpMult = 6,
	BeliMult = 5,
	CardMult = 3,
	LevelAdd = 3,
	Scale = 1.3,
	AccessoryChance = 0.35,
	-- accessories a commander may drop: the highest few whose reqLevel fits the camp (level + 5)
	Accessories = { "CompassCharm", "BeardDark", "BeardBrown", "CapeNavy", "TangerinePin", "CapeShadow", "SharkToothNecklace" },
}

L.Skirmish = {
	FirstAfter = { 5 * 60, 9 * 60 }, -- seconds after the server starts (per island)
	Every = { 15 * 60, 25 * 60 },
	Duration = 240,
	Squad = { base = 3, perPlayer = 1, max = 6 },
	StartOut = 35, -- studs outside the camp's edge where the squad appears
	-- the side that marches on a camp of each faction: look (monster id) + name; numbers come from the camp's monster
	Squads = {
		Marine = { model = "MarineElite", name = "Marine Trooper" }, -- marches on a pirate camp
		Pirate = { model = "ArmadaRaider", name = "Pirate Raider" }, -- marches on a Marine camp
	},
	ExpShare = 1, -- helpers of the winners: the EXP of every fallen fighter x this
	Rep = 3, -- + standing with the winners
}

return L
