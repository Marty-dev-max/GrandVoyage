-- Outsider welcome (O7, docs/Plan-Origins-v2.md sec 3.1, owner 7 Dec 2026). Server: Services/WelcomeService.
-- Client: Controllers/Welcome (floating ROB / RELEASE buttons, grudge banner, the ransom card).
--  * Everyone may land on Rumhold (island id ShackleReef) and Bastion Rock, but an OUTSIDER is "welcomed" first: a gang
--    of locals surrounds them (dock toughs / academy guards). Outsider = not of the island's Origin and below Friendly
--    with the island's faction. Once per visit (leaving the island ends the visit).
--  * Beat the gang's leader and the rest yield. Then ROB (their purses + loot, the faction's standing drops, the
--    island's grudge against you goes up a level) or RELEASE (a little respect; a held grudge drops a level = the
--    apology). The grudge also fades a level per in-game day without robbing there, or can be paid off (ransom) when
--    the gang meets you on the dock.
--  * Grudge levels: 1 the same gang, 2 a bigger gang with gunners, 3 + a Veteran leader (Legends U3), 4 + every
--    fighter of that faction on the island hunts you and the coast batteries fire at your ship (O8 reads
--    WelcomeService.Grudge(player, islandId) >= Hunt).
local W = {}

W.Islands = {
	ShackleReef = {
		name = "Rumhold",
		faction = "Pirate", -- whose standing counts / drops
		origin = "Outlaw", -- this Origin is a local: never welcomed
		member = { look = "DockRat", name = "Dock Tough" },
		gunner = { look = "ArmoredGunner", name = "Wharf Gunner" },
		leader = { look = "WharfKing", name = "Dock Boss" },
		lines = { "Well, well. Fresh meat off the boat.", "Nobody walks into Rumhold without paying the toll.", "Get 'em, boys!" },
		yield = "Alright, alright! You're one of us now... sort of.",
	},
	BastionRock = {
		name = "Bastion Rock",
		faction = "Marine",
		origin = "MarineCadet",
		member = { look = "MarineRecruit", name = "Bastion Guard" },
		gunner = { look = "MarineRifleman", name = "Bastion Rifleman" },
		leader = { look = "MarineElite", name = "Guard Sergeant" },
		lines = { "Halt! Civilians are not allowed past the gate.", "You. Hands where we can see them.", "Seize the intruder!" },
		yield = "Stand down, men! ...You fight like a Marine. Go on through.",
	},
}

W.FriendlyTier = 1 -- RepTier_<faction> at or above this = a local, no welcome
W.Delay = 3 -- seconds after stepping on the island before the gang shows up
W.SpawnRing = { 18, 26 } -- studs around the player where the gang appears
W.LeaveAfter = 12 -- seconds off the island (on the sea or elsewhere) = the visit ended
W.GiveUp = 150 -- seconds: an unfinished welcome (you ran into town, died...) packs up and goes home
W.ChoiceSeconds = 40 -- the gang stays on its knees this long for your answer

-- the gang per grudge level (level 0 = never robbed them = like level 1)
W.Gangs = {
	[0] = { members = { 2, 4 }, gunners = 0 },
	[1] = { members = { 2, 4 }, gunners = 0 },
	[2] = { members = { 3, 4 }, gunners = 2 },
	[3] = { members = { 3, 4 }, gunners = 2, veteran = true },
	[4] = { members = { 4, 5 }, gunners = 3, veteran = true, hunt = true },
}
W.Hunt = 4 -- this grudge level and up: the whole island and its batteries go after you
W.HuntRadius = 220 -- studs: island fighters of that faction this close are set on you
W.Max = 4

-- strength: the gang copies the numbers of the strongest ordinary humanoid monster at or under your level
W.LeaderMult = { hp = 2.2, atk = 1.15, exp = 3, scale = 1.2 }
W.GunnerRange = 30

-- answers
W.Rob = {
	Rep = -6, -- with the island's faction (on top of nothing else: the per-monster Rob deed is not counted)
	Town = -2,
	PurseLevel = 25, -- extra Beli per gang member x your level
}
W.Release = { Rep = 2 } -- "respect for the strong"
W.DecayDays = 1 -- in-game days (GameConfig.DayNight.CycleMinutes) per grudge level that fades
W.RansomPerLevel = 400 -- Beli x grudge level x max(1, your level / 5)

return W
