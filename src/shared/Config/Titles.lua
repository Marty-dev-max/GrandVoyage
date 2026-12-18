-- Titles: names shown above your head and in chat, in the color of their tier. Equip one in the Bag.
-- Built to grow with the world. A voyage climbs through ladders that mirror how a sea story escalates:
--   Voyage   - how far you have come (base level), sea by sea (Azure East now; Grand Current / Far Horizon later)
--   Pirate   - your bounty (unknown deckhand -> wanted rookie -> ... -> king of the endless sea)
--   Marine   - your merit, through a navy ladder (Recruit -> Fleet Admiral)
--   Class    - mastering a job (Job Lv.40) and, later, second jobs
--   Fruit    - mastering your Cursed Fruit
--   Feats    - achievements (Config/Achievements)
--   Special  - granted by events, the founders' playtest, seasons (never earned by grinding)
-- Tier = rarity id (Modules/Rarity): Common < Uncommon < Rare < Epic < Legendary < Mythic < Secret. The tier sets the color,
-- Legendary+ shimmer, Secret cycles colors. `soon = true` marks a title of a sea that is not out yet (shown locked).
-- Every name is original (no franchise terms).
--
-- need = { level = n } | { bounty = n } | { merit = n } | { job = n, class = id } | { mastery = n, fruit = id }
--      | { achievement = id } | { granted = true }
local BOSS = require(script.Parent.BossNames) -- display names still open with the owner
local T = { List = {}, ById = {} }

local function add(id, name, tier, category, need, desc, extra)
	local t = { id = id, name = name, tier = tier, category = category, need = need, desc = desc }
	for k, v in pairs(extra or {}) do
		t[k] = v
	end
	table.insert(T.List, t)
	T.ById[id] = t
end

T.Categories = { "Voyage", "Pirate", "Marine", "Class", "Fruit", "Feats", "Special", "Firsts" }
T.Default = "Greenhorn"

-- ===== Voyage (base level, sea by sea) =====
add("Greenhorn", "Larper", "Common", "Voyage", { level = 1 }, "Every voyage starts somewhere.")
add("Deckhand", "Deckhand", "Common", "Voyage", { level = 10 }, "Reach Base Lv.10.")
add("SeaRookie", "Sea Rookie", "Uncommon", "Voyage", { level = 20 }, "Reach Base Lv.20.")
add("SaltedSailor", "Salted Sailor", "Uncommon", "Voyage", { level = 35 }, "Reach Base Lv.35.")
add("Voyager", "Voyager", "Rare", "Voyage", { level = 50 }, "Reach Base Lv.50.")
add("WallClimber", "Wall Climber", "Epic", "Voyage", { level = 70 }, "Reach Base Lv.70: ready to climb the Crimson Wall.")
add("CurrentRider", "Current Rider", "Epic", "Voyage", { level = 90 }, "Reach Base Lv.90 in the Grand Current.", { soon = true })
add("StormVeteran", "Storm Veteran", "Legendary", "Voyage", { level = 120 }, "Reach Base Lv.120 in the Grand Current.", { soon = true })
add("HorizonSeeker", "Horizon Seeker", "Mythic", "Voyage", { level = 150 }, "Reach Base Lv.150 beyond the Far Horizon.", { soon = true })

-- ===== Pirate (bounty) =====
add("SmallFry", "Small Fry", "Common", "Pirate", { bounty = 1 }, "Get any bounty on your head.")
add("WantedRookie", "Wanted Rookie", "Uncommon", "Pirate", { bounty = 1000000 }, "Bounty of 1,000,000.")
add("RisingMenace", "Rising Menace", "Rare", "Pirate", { bounty = 10000000 }, "Bounty of 10,000,000.")
add("Notorious", "Notorious", "Rare", "Pirate", { bounty = 50000000 }, "Bounty of 50,000,000.")
add("SeaTerror", "Terror of the Tides", "Epic", "Pirate", { bounty = 150000000 }, "Bounty of 150,000,000.")
add("StormbornRookie", "Stormborn Rookie", "Epic", "Pirate", { bounty = 300000000 }, "Bounty of 300,000,000: one of the rookies everyone talks about.")
add("TideLord", "Tide Lord", "Legendary", "Pirate", { bounty = 1000000000 }, "Bounty of 1,000,000,000.", { soon = true })
add("SeaMonarch", "Monarch of the Sea", "Mythic", "Pirate", { bounty = 3000000000 }, "Bounty of 3,000,000,000.", { soon = true })
add("EndlessKing", "King of the Endless Sea", "Secret", "Pirate", { bounty = 5000000000 }, "The highest bounty the world has ever posted.", { soon = true })

-- ===== Marine (merit ladder) =====
add("Recruit", "Marine Recruit", "Common", "Marine", { merit = 1 }, "Earn your first merit.")
add("Seaman", "Seaman", "Common", "Marine", { merit = 50 }, "50 merit.")
add("PettyOfficer", "Petty Officer", "Uncommon", "Marine", { merit = 300 }, "300 merit.")
add("Ensign", "Ensign", "Uncommon", "Marine", { merit = 1000 }, "1,000 merit.")
add("Lieutenant", "Lieutenant", "Rare", "Marine", { merit = 3000 }, "3,000 merit.")
add("Commander", "Commander", "Rare", "Marine", { merit = 8000 }, "8,000 merit.")
add("MarineCaptain", "Marine Captain", "Epic", "Marine", { merit = 20000 }, "20,000 merit.")
add("Commodore", "Commodore", "Epic", "Marine", { merit = 50000 }, "50,000 merit.")
add("RearAdmiral", "Rear Admiral", "Legendary", "Marine", { merit = 100000 }, "100,000 merit.", { soon = true })
add("ViceAdmiral", "Vice Admiral", "Legendary", "Marine", { merit = 250000 }, "250,000 merit.", { soon = true })
add("Admiral", "Admiral", "Mythic", "Marine", { merit = 600000 }, "600,000 merit.", { soon = true })
add("FleetAdmiral", "Fleet Admiral", "Secret", "Marine", { merit = 1500000 }, "The whole navy answers to you.", { soon = true })

-- ===== Class mastery (Job Lv.40) =====
for _, c in ipairs({
	{ "Brawler", "Iron Knuckle" }, { "Swordsman", "Master Blade" }, { "Sniper", "Eagle Eye" }, { "Cook", "Kitchen Tempest" },
	{ "Navigator", "Weather Sage" }, { "Doctor", "Miracle Hands" }, { "Shipwright", "Master Builder" },
	{ "DualBlade", "Twin Storm" },
	{ "TriBlade", "Phantom Crown" },
}) do
	add("Job_" .. c[1], c[2], "Epic", "Class", { job = 40, class = c[1] }, "Reach Job Lv.40 as " .. c[1] .. ".")
end

-- ===== Cursed Fruit mastery =====
for _, f in ipairs({
	{ "Slick", "Slippery One", "Rare" }, { "Split", "Thousand Pieces", "Epic" }, { "Ward", "Living Wall", "Epic" },
	{ "Haze", "Walking Fog", "Legendary" }, { "Blaze", "Living Wildfire", "Mythic" }, { "Bounce", "Rubber Legend", "Secret" },
}) do
	add("Fruit_" .. f[1], f[2], f[3], "Fruit", { mastery = 100, fruit = f[1] }, "Reach Mastery 100 with the " .. f[1] .. " " .. f[1] .. " no Mi.")
end

-- ===== Special (granted, never grinded) =====
add("Founder", "Founding Crew", "Legendary", "Special", { granted = true }, "Sailed in the first friends' playtest.")
-- v0.25.129 (owner): the beta's top pirates. Our own names (never the source's emperor / warlord titles).
add("FourTempests", "Four Tempests", "Mythic", "Special", { granted = true }, "One of the four pirates the whole sea fears.")
add("SevenPrivateers", "Seven Privateers", "Legendary", "Special", { granted = true }, "A licensed pirate: the navy looks the other way.")
add("Developer", "Shipwright of Worlds", "Secret", "Special", { granted = true }, "Built this sea.")
-- U1 Legends (Config/Legends endings): one title per hidden story ending
add("Tigerfriend", "Tigerfriend", "Epic", "Special", { granted = true }, "Spared the Striped King of Daybreak.")
add("Fangtaker", "Fangtaker", "Epic", "Special", { granted = true }, "Took the Striped King's fang.")
add("Monkeyfriend", "Monkeyfriend", "Rare", "Special", { granted = true }, "Let the Monkey King keep his banana.")
add("BananaBaron", "Banana Baron", "Rare", "Special", { granted = true }, "Took back the golden banana.")
add("SecondChances", "Second Chances", "Epic", "Special", { granted = true }, "Helped a bandit leave the gang.")
-- 0.1.417 the secret duel boss of Baratie (Config/SecretBosses)
add("HawkAcknowledged", "Acknowledged by the Hawk", "Mythic", "Special", { granted = true }, "Beat the world's greatest swordsman in a duel. He let you live.")
add("SurvivedHawk", "Survived the Hawk Eye", "Legendary", "Special", { granted = true }, "Lasted two minutes against the world's greatest swordsman.")
add("OutlawsMentor", "Outlaw's Mentor", "Epic", "Special", { granted = true }, "Taught a runaway bandit to fight.")
-- G2 (0.1.478, Brief B): the East Blue Saga finale (Config/Quests E09, QuestService.finale)
add("BreakerOfSeals", "Breaker of Seals", "Legendary", "Special", { granted = true }, "Freed a friend from a sealed order on Epilogue's platform.")
add("Boarbreaker", "Boarbreaker", "Epic", "Special", { granted = true }, "Parried the meadow herd into respect.")
-- O4 / O6 (0.1.298) Origin chapters (Config/OriginChapters): chapter 2 = Epic, chapter 3 = Legendary
-- 0.1.304 Origin chapter 1b "Homecoming" (Config/OriginChapters)
add("ShellBearer", "Shell Bearer", "Rare", "Special", { granted = true }, "Found the blanket with their shell crest in the wreck on Daybreak.")
add("AcademyGraduate", "Academy Graduate", "Rare", "Special", { granted = true }, "Passed out of the Branch 167 academy.")
add("FirstPoster", "First Poster", "Rare", "Special", { granted = true }, "Cashed in their first wanted poster on Smuggler's Hollow.")
add("RumholdNewblood", "Rumhold Newblood", "Rare", "Special", { granted = true }, "Freed the runaways and met the Chief of Rumhold.")
add("PageFinder", "Page Finder", "Rare", "Special", { granted = true }, "Brought the torn pages of the tide-script primer home.")
add("SwornToTheAnchor", "Sworn to the Anchor", "Epic", "Special", { granted = true }, "A castaway who chose the Marines' letter.")
add("UnderTheBlackFlag", "Under the Black Flag", "Epic", "Special", { granted = true }, "A castaway who chose the pirate letter.")
add("OwnCourse", "My Own Course", "Epic", "Special", { granted = true }, "A castaway who burned both letters.")
add("TideReturned", "The One the Tide Returned", "Legendary", "Special", { granted = true }, "Found the ship that left them on the rocks.")
add("Ensign167", "Ensign of Branch 167", "Epic", "Special", { granted = true }, "Passed the field exam of Branch 167.")
add("Lieutenant167", "Lieutenant of Branch 167", "Legendary", "Special", { granted = true }, "Arrested the commodore who sold the Marines' powder.")
add("LicensedHunter", "Licensed Hunter", "Epic", "Special", { granted = true }, "Brought in Rook of the Red Ledger.")
add("LedgerBurner", "Ledger Burner", "Legendary", "Special", { granted = true }, "Beat Old Varn and burned the black ledger.")
add("LedgerKeeper", "Keeper of the Black Ledger", "Legendary", "Special", { granted = true }, "Beat Old Varn and kept his ledger.")
add("SwornToRumhold", "Sworn to Rumhold", "Epic", "Special", { granted = true }, "Did three jobs for Chief Harrow Brine.")
add("RumholdsBlade", "Rumhold's Blade", "Legendary", "Special", { granted = true }, "Brought back the reef chart from the traitor Silt.")
add("TideScriptReader", "Tide-Script Reader", "Epic", "Special", { granted = true }, "Read the marker stones under Daybreak.")
add("KeeperOfPages", "Keeper of the Lost Pages", "Legendary", "Special", { granted = true }, "Opened the vault on the old map.")
add("MercifulBlade", "Merciful Blade", "Legendary", "Special", { granted = true }, "Beat Ragmaw untouched, then let him go.")
add("BountyBringer", "Bounty Bringer", "Legendary", "Special", { granted = true }, "Beat Ragmaw untouched and turned him in.")
add("Wayfarer", "Wayfarer", "Rare", "Special", { granted = true }, "Stood on every far corner of Daybreak and heard Rowan's story.")
add("TideBreaker", "Tidebreaker", "Legendary", "Special", { granted = true }, "Hunted twenty beasts of the Red Tide.")
add("GrudgeSettled", "Grudge Settled", "Epic", "Special", { granted = true }, "Went back for the monsters that beat them, three times, and kept the trophies.")
add("SeaForgives", "The Sea Forgives", "Epic", "Special", { granted = true }, "Settled three grudges and gave the trophies back to the waves.")
add("MerchantsFriend", "Merchant's Friend", "Epic", "Special", { granted = true }, "Saved three merchants from raiders and got a talking shell for it.")
-- U8 batch 1 (0.1.140): Conch Bay, Marmalade, Honeyslope stories
add("RecruitMentor", "Recruit's Mentor", "Epic", "Special", { granted = true }, "Taught a recruit to fight with bare fists.")
add("Whistleblower", "Whistleblower", "Epic", "Special", { granted = true }, "Reported the rogue squad of Conch Bay.")
add("PackFriend", "Pack Friend", "Rare", "Special", { granted = true }, "Fed the garrison wolves and broke their chains.")
add("HonestLedger", "Honest Ledger", "Epic", "Special", { granted = true }, "Handed Velour's ledger of bribes to the Marines.")
add("LedgerBroker", "Ledger Broker", "Epic", "Special", { granted = true }, "Sold Velour's ledger of bribes to smugglers.")
add("AxeArmRival", "Axe-Arm's Rival", "Legendary", "Special", { granted = true }, "Beat the Axe-Arm Captain twice without a single potion.")
add("Unchainer", "Unchainer", "Epic", "Special", { granted = true }, "Cut the old circus lion free.")
add("SadClownsFriend", "Friend of the Sad Clown", "Rare", "Special", { granted = true }, "Gave a clown his smile back.")
add("ShowStopper", "Showstopper", "Legendary", "Special", { granted = true }, "Beat Captain Confetti twice against the clock.")
add("Nightstalker", "Nightstalker", "Epic", "Special", { granted = true }, "Hunted the Night Cats without one scratch.")
add("SecretKeeper", "Keeper of Secrets", "Epic", "Special", { granted = true }, "Kept Nanny Clove's past to themself.")
add("SpellBreaker", "Spellbreaker", "Epic", "Special", { granted = true }, "Parried a hypnotist's spell apart.")
add("QuietFist", "Quiet Fist", "Legendary", "Special", { granted = true }, "Beat Silent Claw twice with no skills.")
-- U8 batch 2 (0.1.146): Barracuda, Mikan, Epilogue stories
add("MercyCook", "Mercy Cook", "Epic", "Special", { granted = true }, "Fed the starving pirates of the bistro instead of robbing them.")
add("Gourmet", "Gourmet of the Sea", "Epic", "Special", { granted = true }, "Brought Gusto the four flavours of the sea.")
add("Misfire", "Misfire", "Epic", "Special", { granted = true }, "Rushed the gun deck faster than powder burns.")
add("FleetBreaker", "Fleetbreaker", "Legendary", "Special", { granted = true }, "Beat " .. BOSS.ArmadaAdmiral.full .. " and scattered his second fleet.")
add("GroveGuardian", "Grove Guardian", "Epic", "Special", { granted = true }, "Gave the grove farmers their tribute back.")
add("TattooReader", "Tattoo Reader", "Rare", "Special", { granted = true }, "Followed the map on Granny Rind's hand.")
add("Reefbrawler", "Reefbrawler", "Epic", "Special", { granted = true }, "Beat the Sharkfolk fin against fist.")
add("Sawbreaker", "Sawbreaker", "Legendary", "Special", { granted = true }, "Parried Sawtooth's saw until it broke.")
add("MistWalker", "Mist Walker", "Epic", "Special", { granted = true }, "Walked out of the mist untouched and opened the bell tower.")
add("HuntersCode", "Hunter's Code", "Epic", "Special", { granted = true }, "Spared three bounty hunters and took the Code's payment.")
add("Unbound", "Unbound", "Mythic", "Special", { granted = true }, "Beat the Mist Commodore twice as a Cursed Fruit user.")
add("HarborWarden", "Harbor Warden", "Epic", "Special", { granted = true }, "Kept Epilogue Town's harbor safe from raiders.")
-- U8 batch 3 (0.1.151): Origin islands + Whetstone stories
add("TopCadet", "Top Cadet", "Rare", "Special", { granted = true }, "Passed Instructor Halyard's final drill.")
add("GullWhisperer", "Gull Whisperer", "Rare", "Special", { granted = true }, "Found the gull thieves' nest on Bastion Rock.")
add("RunawaysFriend", "Runaway's Friend", "Rare", "Special", { granted = true }, "Helped a cadet slip away from Bastion Rock.")
add("WharfBoss", "Wharf Boss", "Epic", "Special", { granted = true }, "Took the Wharf King's crown and his wharf.")
add("TunnelRat", "Tunnel Rat", "Rare", "Special", { granted = true }, "Followed the dock rats through their tunnel.")
add("BottleWright", "Bottlewright", "Epic", "Special", { granted = true }, "Helped Old Gaff finish his ship in a bottle.")
add("Jailbreaker", "Jailbreaker", "Epic", "Special", { granted = true }, "Opened every cell of the prison hulk.")
add("FairJudge", "Fair Judge", "Epic", "Special", { granted = true }, "Freed only the framed prisoners of the hulk.")
add("Keybreaker", "Keybreaker", "Epic", "Special", { granted = true }, "Beat the Hulk Warden twice without one chain touching them.")
add("RiddleSolver", "Riddle Solver", "Epic", "Special", { granted = true }, "Put the old prisoner's three pieces together.")
add("InkReader", "Ink Reader", "Rare", "Special", { granted = true }, "Followed the Ink King's glowing map.")
add("GraveKeeper", "Grave Keeper", "Rare", "Special", { granted = true }, "Put a stolen relic back in the Ink King's grave.")
add("PitFighter", "Pit Fighter", "Epic", "Special", { granted = true }, "Beat the Tomb Digger in thirty seconds, untouched.")
add("HundredDuels", "Hundred Duels", "Legendary", "Special", { granted = true }, "Won a hundred duels on Whetstone without a single cut.")
add("ChosenBlade", "Chosen Blade", "Legendary", "Special", { granted = true }, "Pulled the sword from the stone after five hundred parries.")
add("IronreedsSecond", "Ironreed's Second", "Epic", "Special", { granted = true }, "Stood with Master Ironreed against his old rival.")
add("StrangersBlade", "Stranger's Blade", "Epic", "Special", { granted = true }, "Stood with the stranger against Master Ironreed.")
-- U8 batch 4 (0.1.155): stories of the whole sea
add("GhostSighted", "Ghost Sighted", "Rare", "Special", { granted = true }, "Followed the phantom ship of the Doldrums to land.")
add("SerpentSitter", "Serpent Sitter", "Epic", "Special", { granted = true }, "Won the Bay Serpent's golden egg with a sound hull.")
add("TrueBlue", "True Blue", "Epic", "Special", { granted = true }, "A spy among pirates who stayed loyal to the Marines.")
add("Turncoat", "Turncoat", "Epic", "Special", { granted = true }, "A Marine spy who really worked for the pirates.")
add("CaptainBreaker", "Captain Breaker", "Legendary", "Special", { granted = true }, "Beat all six island captains without going down once.")
add("GentlemanOutlaw", "Gentleman Outlaw", "Epic", "Special", { granted = true }, "WANTED, yet never struck one who yielded.")
add("MasterShipwright", "Master Shipwright", "Epic", "Special", { granted = true }, "Launched a ship with twenty kinds of parts.")
add("FlawlessVoyager", "Flawless Voyager", "Legendary", "Special", { granted = true }, "Visited the seven main islands without being knocked out.")
add("FirstSeaLegend", "Legend of the First Sea", "Mythic", "Special", { granted = true }, "Finished fifteen legends and found the first sea's last secret.")
-- U8 (0.1.156): catalog #13
add("HighWire", "High Wire", "Epic", "Special", { granted = true }, "Crossed the big top's roof and came back when the lanterns were lit.")
-- 0.1.129 council (Config/Council): titles the Elder Tides may grant at their events
add("TidesFavored", "Favored of the Tides", "Epic", "Special", { granted = true }, "Caught the eye of the Elder Tides.")
add("CouncilChampion", "Council's Champion", "Legendary", "Special", { granted = true }, "Named champion by the Elder Tides.")
add("EventideVictor", "Eventide Victor", "Epic", "Special", { granted = true }, "Won an event the Elder Tides called.")
-- the ruler and the five seats: never owned (hidden in the Bag), shown on the nameplate only while unmasked / robed
-- (TitleService asks CouncilService)
local Council = require(script.Parent.Council)
add(Council.SovereignTitleId, Council.Sovereign.title, "Secret", "Special", { granted = true }, "Rules the sea from the shadows.", { hidden = true, color = Council.Sovereign.color })
for _, s in ipairs(Council.Seats) do
	add(Council.SeatTitleId(s.id), s.name, Council.Tier, "Special", { granted = true }, "A seat of " .. Council.CouncilName .. ".", { hidden = true, color = s.color })
end

-- ===== Feats: every achievement title (ids = achievement ids, so old saves keep their equipped title) =====
local Achievements = require(script.Parent.Achievements)
for _, a in ipairs(Achievements.List) do
	if a.title and not T.ById[a.id] then
		add(a.id, a.title, a.rarity or "Rare", "Feats", { achievement = a.id }, a.desc)
	end
end

-- ===== Firsts (0.1.101, Config/WorldFirsts): one holder in the whole game per "World First", up to Keep "Pioneers".
-- hidden = the Bag lists them only once owned (dozens of locked ones would bury the rest)
local WorldFirsts = require(script.Parent.WorldFirsts)
for _, e in ipairs(WorldFirsts.List) do
	add("WF_" .. e.key, "World First: " .. e.label, "Mythic", "Firsts", { granted = true }, "The very first in the whole sea: " .. e.label .. ".", { hidden = true })
	add("PI_" .. e.key, "Pioneer: " .. e.label, "Epic", "Firsts", { granted = true }, "Among the first " .. WorldFirsts.Keep .. " in the whole sea: " .. e.label .. ".", { hidden = true })
end

-- 0.1.368 source-story display names in every sentence (Config/StoryNames)
require(script.Parent.StoryNames).Deep(T)

return T
