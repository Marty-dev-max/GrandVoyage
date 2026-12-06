-- Council (0.1.129-remake, docs/Plan-Council.md): the world's hidden ruler (the game's owner) and the five-seat
-- Elder council (friend playtesters). Every name is original (IP rule): rename the ruler here, in one place.
-- Seats live in the global DataStore `Store` (not in player saves); powers are limited, rate-limited and logged by
-- Services/CouncilService. Elders never touch items, money, Gems, EXP, stats, kicks or bans.
local C = {}

C.Store = "GV_Council_r1" -- (+ "_studio" in Studio)
C.LogKeep = 200 -- last actions kept in the log
C.Refresh = 60 -- s between seat reloads from the store (MessagingService also pushes changes at once)

-- the ruler: one account (also every player in Studio, for tests)
C.SovereignId = 1527424396
C.Sovereign = {
	title = "The Tidecrown Sovereign", -- alternatives: "The Undertow Monarch", "Keeper of the Last Horizon", "The Drowned Crown"
	color = Color3.fromRGB(196, 146, 34), -- dark gold (nameplate, aura, announcements)
	arrive = "The Tidecrown Sovereign walks among you.",
	leave = "The Tidecrown Sovereign has vanished into the crowd.",
	ceremonyGap = 600, -- s: unmasking again within this window plays no ceremony
	eclipse = { rise = 1.4, hold = 3.6, fall = 2.4 }, -- s of the darkened sky on every client
}

C.CouncilName = "The Elder Tides"
C.Tier = "Legendary"
C.Seats = {
	{ id = "Storms", name = "Elder of Storms", color = Color3.fromRGB(70, 170, 255), icon = "⚡" },
	{ id = "Depths", name = "Elder of Depths", color = Color3.fromRGB(24, 132, 140), icon = "🌊" },
	{ id = "Iron", name = "Elder of Iron", color = Color3.fromRGB(150, 160, 174), icon = "⚓" },
	{ id = "Embers", name = "Elder of Embers", color = Color3.fromRGB(255, 132, 40), icon = "🔥" },
	{ id = "Mist", name = "Elder of Mist", color = Color3.fromRGB(204, 186, 242), icon = "🌫" },
}
C.SeatById = {}
for _, s in ipairs(C.Seats) do
	C.SeatById[s.id] = s
end

-- Elder powers
C.Announce = { cooldown = 300, maxLen = 120 } -- 1 per 5 min per Elder (the ruler: no cooldown)
C.EventCooldown = 1800 -- 1 world event per 30 min per Elder, and only while no other world event runs
C.Events = {
	{ id = "IslandRaid", name = "Island Raid", desc = "Raiders strike the island you stand on (or the busiest one)." },
	{ id = "SeaEvent", name = "Sea Event", desc = "A convoy, wreck or camp appears where most ships sail." },
	{ id = "FieldBoss", name = "Field Boss", desc = "A fallen island boss rises again now." },
	{ id = "RedTide", name = "Red Tide", desc = "Every field monster fights like a Veteran.", sovereignOnly = true },
}
C.EventById = {}
for _, e in ipairs(C.Events) do
	C.EventById[e.id] = e
end
C.TitleCooldown = 15 -- s between Special title grants
-- Special titles an Elder (or the ruler) may grant; tools/test.luau checks none of C.Forbidden is in here
C.GrantTitles = { "Founder", "TidesFavored", "CouncilChampion", "EventideVictor" }
C.Forbidden = { "Developer", "Sovereign", "FourTempests", "SevenPrivateers" } -- (+ every Elder_* seat title)

-- The Crimson Wall Ward (owner, docs/Plan-Council.md sec 7): the Sovereign's will guards the Crimson Wall and Backflow
-- Peak. Anyone high on the wall / mountain face outside the canal gets a black energy bolt in the face: one blast
-- that throws them off (Services/WallWardService, FX "WallWard"). The unmasked Sovereign and robed Elders pass.
C.WallWard = {
	tick = 0.5, -- s between checks
	minHeight = 45, -- studs above the sea: below this you may stand on the rocks at the foot
	faceMargin = 70, -- studs out from the wall / mountain face that still count as "on the wall"
	canalMargin = 40, -- studs either side of the Backflow Peak canal (half its width + this) that are always allowed
	charge = 0.6, -- s of telegraph (the spark gathers above you) before the bolt
	cooldown = 4, -- s after a blast before the ward can strike the same player again
	spawnGrace = 3, -- s after a character spawns
	damagePct = 0.4, -- of max HP (never lethal by itself: it leaves at least 1 HP, the fall does the rest)
	knock = 150, -- knockback power away from the wall (Combat "Knock" push)
	stun = 1.2, -- s
	message = "The Wall does not permit you.",
	color = Color3.fromRGB(150, 40, 120), -- the bolt's violet-red rim (core is black)
}

-- the title id of a seat / the ruler (Config/Titles adds them; shown only while robed / unmasked, never in the Bag)
function C.SeatTitleId(seatId)
	return "Elder_" .. seatId
end
C.SovereignTitleId = "Sovereign"

return C
