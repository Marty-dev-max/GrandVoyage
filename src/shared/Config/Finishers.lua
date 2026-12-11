-- Secret finishers (U8 Legends, docs/Plan-Legends.md sec 3): 11, one per island that can be Trusted (the 7 main
-- islands + the 4 Origin islands; Whetstone has no main story so it never reaches Trusted), taught by that island's Guide once the
-- island TRUSTS you (Island Affinity tier 2: its story + one of its Unique Scenarios done). Any weapon can use them.
-- p.finishers = { [skillId] = true } (learned), p.finisher = the one in your BASIC set (talk to another Trusted
-- island's Guide to switch). Cast through CastSkill at level 1 (CombatService: `finisher` skills). class = "Finisher".
-- Kinds and FX are the shared ones (Melee / AoE / Dash), so they need no new animation: `heavy` Melee picks the
-- heavy clip of the weapon in hand (AnimClips.HeavyFor), like Heavy Attack.
local F = { List = {}, ById = {}, ByIsland = {} }

local function add(island, sk)
	sk.id = "Fin_" .. sk.id
	sk.class = "Finisher"
	sk.finisher = island
	sk.maxLevel = 1
	table.insert(F.List, sk)
	F.ById[sk.id] = sk
	F.ByIsland[island] = sk
end

add("Daybreak", { id = "SunriseBreaker", name = "Sunrise Breaker", heavy = true, kind = "Melee", sp = 18, cd = 10, range = 9, mult = 3.2, stun = 1.0, fx = "Smash",
	desc = "Daybreak's secret: wind up like the sun coming over the jungle and break whatever is in front of you. Stuns." })
add("ConchBay", { id = "TidewallRush", name = "Tidewall Rush", kind = "Dash", sp = 16, cd = 9, range = 22, mult = 2.4, fx = "Burst",
	desc = "Conch Bay's secret: charge like the tide hitting the harbor wall, through everything in your way." })
add("Marmalade", { id = "GrandFinale", name = "Grand Finale", kind = "Melee", sp = 18, cd = 10, range = 9, mult = 0.8, hits = 5, hitEvery = 0.1, fx = "CrossSlash",
	desc = "Marmalade's secret: five quick strikes, timed like the last act of the show." })
add("Honeyslope", { id = "HoneytrapSweep", name = "Honeytrap Sweep", kind = "AoE", sp = 20, cd = 11, range = 0, radius = 12, mult = 1.6, stun = 0.6, fx = "Tornado",
	desc = "Honeyslope's secret: a low sweeping circle that leaves everyone around you stuck in place for a moment." })
add("Barracuda", { id = "KitchenWhirl", name = "Kitchen Whirl", kind = "AoE", sp = 20, cd = 10, range = 0, radius = 11, mult = 0.75, hits = 3, hitEvery = 0.18, fx = "Tornado",
	desc = "The Barracuda's secret: spin like a galley cook on a busy night. Three hits around you." })
add("Mikan", { id = "RindSplitter", name = "Rind Splitter", kind = "Dash", sp = 16, cd = 8, range = 18, mult = 2.2, fx = "Burst",
	desc = "Mikan's secret: slip between the orange rows and split whoever stands at the end of them." })
add("Epilogue", { id = "LastChapter", name = "Last Chapter", heavy = true, kind = "Melee", sp = 24, cd = 14, range = 9, mult = 3.6, fx = "Smash",
	desc = "Epilogue's secret: the blow that closes the story. Slow to come back, very hard to stand up from." })
add("BastionRock", { id = "DrillSergeant", name = "Drill Sergeant", kind = "Melee", sp = 18, cd = 10, range = 9, mult = 1.1, hits = 3, hitEvery = 0.15, stun = 0.8, fx = "CrossSlash",
	desc = "Bastion Rock's secret: three strikes by the book, and the last one stuns." })
add("SmugglersHollow", { id = "BackAlleyShove", name = "Back-Alley Shove", kind = "Dash", sp = 14, cd = 7, range = 16, mult = 1.8, fx = "Burst",
	desc = "Smuggler's Hollow's secret: a dirty shoulder-charge from the shadows. Quick to come back." })
add("ShackleReef", { id = "Chainbreaker", name = "Chainbreaker", kind = "AoE", sp = 20, cd = 11, range = 0, radius = 13, mult = 2.0, stun = 0.8, fx = "Explosion",
	desc = "Shackle Reef's secret: break loose like a prisoner throwing off his chains. A shockwave that dazes." })
add("InkwellIsle", { id = "InkEclipse", name = "Ink Eclipse", kind = "AoE", sp = 22, cd = 12, range = 0, radius = 15, mult = 0.6, hits = 4, hitEvery = 0.2, fx = "Tornado",
	desc = "Inkwell Isle's secret: a swirl of black ink round you, four hits wide." })

-- the finisher in your BASIC set (nil = none learned)
function F.Active(p)
	local id = p and p.finisher
	local sk = id and F.ById[id]
	if sk and type(p.finishers) == "table" and p.finishers[id] then
		return sk
	end
	return nil
end

-- 0.1.368 source-story display names in every sentence (Config/StoryNames)
require(script.Parent.StoryNames).Deep(F)

return F
