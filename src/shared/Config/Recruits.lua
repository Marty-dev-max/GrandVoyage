-- Recruits (v0.25.142, owner): crew are PEOPLE you recruit, not a number you buy. Sailors of every race hang around
-- the taverns (they stroll about); talk to one to size them up, then give them what they ask for (some want
-- Doubloons, some want an item) and they join your crew: they stand on your ship at their post and help.
-- Everything about a candidate comes from one seed, so the server and the client build the same person.
-- v0.25.148 (owner): 5 TIERS (Deckhand .. Legend), every look random (job shows on the tag, not the clothes), random
-- stats (Skill 80-125% on the job effect + a Trait = a small bonus of another job), new sailors every Rotate seconds
-- (the windows count down), and a recruit can be written into a Crew Contract item to sell / buy in stalls.
local Looks = require(script.Parent.Looks)

local R = {}

R.Rotate = 600 -- s: each tavern's sailors move on and new ones come in (windows show the countdown)
R.PerTavern = 4
R.WanderRadius = 2.5 -- studs around their spot (client side, Controllers/RecruitLife)
R.TalkRange = 22 -- server: how close you must be to the sailor's spot to recruit
R.TraitShare = 0.35 -- a trait is worth this much of a same-tier recruit of that job

-- what each job does on YOUR ship (per tier, x Skill, summed over the crew, capped)
R.Professions = {
	Gunner = { name = "Gunner", icon = "💣", desc = "Mans a cannon. Your cannons reload faster.", stat = "reload", per = 0.04, fmt = "-%d%% reload" },
	Rower = { name = "Rower", icon = "🚣", desc = "Pulls an oar. Your ship sails faster.", stat = "speed", per = 0.025, fmt = "+%d%% ship speed" },
	Carpenter = { name = "Carpenter", icon = "🔨", desc = "Patches the hull while you sail.", stat = "repair", per = 0.002, fmt = "+%.1f%% hull / s" },
	Cook = { name = "Cook", icon = "🍖", desc = "Feeds everyone aboard: heals HP over time.", stat = "heal", per = 0.006, fmt = "+%.1f%% HP / s" },
}
R.ProfOrder = { "Gunner", "Rower", "Carpenter", "Cook" }
R.Caps = { reload = 0.4, speed = 0.3, repair = 0.02, heal = 0.04 }

-- 0.1.431 (owner, 12 Dec: "crew fight like players"): the weapon each profession carries ashore (a player weapon type:
-- its combo, stance, skill clip and held model come from AnimClips.Weapons / WeaponService). ranged = keeps `range`
-- studs off and shoots; blade = a BladeModel spec for Sword types (the Cook's kitchen cleaver).
R.ProfWeapon = {
	Gunner = { type = "Slingshot", ranged = true, range = 26, label = "Slingshot" },
	Rower = { type = "StormBaton", label = "Oar Staff" },
	Carpenter = { type = "Hammer", label = "Mallet" },
	Cook = { type = "Sword", label = "Cleaver",
		blade = { form = "Cutlass", hilt = "cross", blade = "C9D0D6", edge = "F2F5F7", guard = "5A3A22", wrap = "7A5230", pommel = "5A3A22", scabbard = "4A3222" } },
}
-- how a following sailor fights (RecruitService followTick + Services/CrewBody):
--   SkillEvery s between skills (the weapon's skill clip wound up, SkillMult x damage, SkillRadius splash around the target)
--   DashFar: further than this from where they want to be = a dash (DashSpeed x walk speed for DashTime s, DashEvery cooldown)
--   Holster s without a fight = weapon back on the body; ShotSpeed studs/s for the Gunner's pebble
--   ClimbAt: a step up higher than this plays the climb clip (0.1.453; lower steps are walked like the players' auto step)
R.Fight = { SkillEvery = 9, SkillMult = 1.8, SkillRadius = 7, SkillWind = 0.55, DashFar = 22, DashSpeed = 2.6, DashTime = 0.35,
	DashEvery = 2.5, Holster = 8, ShotSpeed = 120, RunAt = 9, ClimbAt = 2.4 }
function R.WeaponOf(r)
	return R.ProfWeapon[type(r) == "table" and r.prof or ""] or R.ProfWeapon.Rower
end

-- tiers (stars): name + color, how often they turn up, what they ask
R.Tiers = {
	{ name = "Deckhand", color = Color3.fromRGB(190, 190, 200) },
	{ name = "Able Sailor", color = Color3.fromRGB(110, 220, 110) },
	{ name = "Veteran", color = Color3.fromRGB(90, 170, 255) },
	{ name = "Elite", color = Color3.fromRGB(190, 110, 255) },
	{ name = "Legend", color = Color3.fromRGB(255, 200, 60) },
}
R.StarWeights = { 50, 28, 14, 6, 2 }

-- races seen in the first sea's taverns (weighted by repeats); never Cinderwing
R.Races = { "Islander", "Islander", "Islander", "Islander", "Skyborn", "Skyborn", "Tidekin", "Tidekin", "Beastkin", "Oni" }

-- original sailor names
R.First = { "Bram", "Tilda", "Osk", "Nell", "Corvin", "Mira", "Juno", "Fenn", "Rook", "Ysa", "Dag", "Pell", "Wren", "Huck",
	"Sable", "Toma", "Kip", "Odile", "Barro", "Lune", "Gage", "Ivy", "Moss", "Rhea", "Cobb", "Edda", "Finch", "Nico",
	"Tarn", "Opal", "Quill", "Basil", "Marlo", "Sunny", "Vesk", "Pip", "Hollis", "Greta" }
R.Last = { "Saltwhistle", "Ropeburn", "Gullfeather", "Barnacle", "Tidewell", "Brinehart", "Keelson", "Driftmoor",
	"Foghorn", "Stormwick", "Mastwood", "Pebbleton", "Shellby", "Copperhook", "Ashbourne", "Wavecrest", "Tarbuckle",
	"Sprattley", "Dunmore", "Lanternby" }

-- what they ask for: Doubloons, or an item that fits their job (qty by tier)
R.Coins = { 800, 2400, 6000, 14000, 30000 }
R.ItemAsks = {
	Gunner = { { "Gunpowder", { 4, 8, 14, 22, 32 } }, { "IronIngot", { 3, 6, 10, 16, 24 } } },
	Rower = { { "SeaGrog", { 3, 6, 10, 16, 24 } }, { "MeatOnBone", { 10, 20, 35, 55, 80 } } },
	Carpenter = { { "Wood", { 30, 60, 100, 160, 240 } }, { "IronIngot", { 3, 6, 10, 16, 24 } } },
	Cook = { { "MeatOnBone", { 10, 20, 35, 55, 80 } }, { "RoastShank", { 4, 8, 14, 22, 32 } }, { "TigerPelt", { 6, 12, 20, 32, 48 } } },
}
R.Lines = {
	Gunner = { "Point me at a hull and I'll put a hole in it.", "Powder's in my blood, captain.", "I can hear a cannon cool down." },
	Rower = { "No wind? No problem. These arms don't tire.", "I rowed across the Calm Belt once. Twice, actually.", "Give me a bench and a beat." },
	Carpenter = { "A ship's only as good as her planks.", "I patch holes faster than they shoot 'em.", "Hammer, nails, and a bit of tar." },
	Cook = { "Nobody fights well on an empty belly.", "My stew has brought sailors back from the brink.", "You bring the fish, I'll bring the flavor." },
}

local function hash(s)
	local h = 7
	for i = 1, #s do
		h = (h * 31 + string.byte(s, i)) % 1000003
	end
	return h
end
R.Hash = hash

-- the seed of tavern `tavernKey` (a stable string), slot `slot`, rotation `rot`
function R.Seed(tavernKey, slot, rot)
	return (hash(tavernKey) * 131 + rot * 17 + slot * 7919) % 2147483000
end

-- seconds until the sailors change (server and client share the epoch: os.time / GetServerTimeNow)
function R.NextIn(now)
	return R.Rotate - (now % R.Rotate)
end

function R.Tier(c)
	return R.Tiers[math.clamp(c and c.stars or 1, 1, #R.Tiers)]
end

-- the candidate a seed describes
function R.Candidate(seed)
	local rng = Random.new(seed)
	local c = { seed = seed }
	c.name = R.First[rng:NextInteger(1, #R.First)] .. " " .. R.Last[rng:NextInteger(1, #R.Last)]
	c.race = R.Races[rng:NextInteger(1, #R.Races)]
	c.variant = Looks.RollVariant(c.race, rng)
	c.prof = R.ProfOrder[rng:NextInteger(1, #R.ProfOrder)]
	local total = 0
	for _, w in ipairs(R.StarWeights) do
		total += w
	end
	local roll, stars = rng:NextNumber() * total, 1
	for i, w in ipairs(R.StarWeights) do
		roll -= w
		if roll <= 0 then
			stars = i
			break
		end
	end
	c.stars = stars
	c.skill = rng:NextInteger(80, 125)
	local others = {}
	for _, id in ipairs(R.ProfOrder) do
		if id ~= c.prof then
			table.insert(others, id)
		end
	end
	c.trait = others[rng:NextInteger(1, #others)]
	if rng:NextNumber() < 0.5 then
		c.want = { kind = "coin", amount = R.Coins[stars] }
	else
		local asks = R.ItemAsks[c.prof]
		local a = asks[rng:NextInteger(1, #asks)]
		c.want = { kind = "item", id = a[1], qty = a[2][stars] }
	end
	local lines = R.Lines[c.prof]
	c.line = lines[rng:NextInteger(1, #lines)]
	return c
end

-- their look: everything random from the seed (SERVER only: Looks.Random walks pairs, so clients could differ)
function R.Look(c)
	return Looks.Sanitize(Looks.Random(Random.new(c.seed + 99), true)) -- 0.1.237: classic styles, old draw order
end

-- ===== N6 crew loyalty (Ships v3, owner 8 Dec 2026: no wages, food + Ideals only) =====
-- Every sailor has Loyalty 0-100 (p.recruits[i].loyalty). Meals from the ship's Larder (ShipHomeService.MealTick:
-- each sailor aboard eats one dish a day, their favourite first) and the captain's deeds measured against the
-- sailor's IDEAL (RecruitService.Ideal) move it. The tier sets how well they work (R.Effects x mult); a Disloyal
-- sailor (< Desert) jumps ship at the next port and is gone for good (no contract left behind).
R.Loyalty = {
	Start = 60, -- a new hire
	LegendStart = 45, -- 5-star sailors are proud: harder to win over
	ContractStart = 50, -- a contract signed by someone else than who wrote it (a sailor sold on)
	Hungry = -8, -- meal time and nothing left in the larder for them
	Star = { 1, 2, 4 }, -- a dish of n stars
	Favorite = 8, -- their favourite dish (any stars), on top of the stars
	Cooldown = 45, -- s before the same deed counts again (per captain)
	VoyageEvery = 600, -- s aboard your own ship -> a Voyage deed (Horizon likes it)
	IdleEvery = 1800, -- s off your ship -> an Idle deed (Horizon hates it)
	Desert = 20, -- below this when your ship docks: they leave for good
	SayFor = 4, -- s a reaction line floats over their head
	GrumbleEvery = 120, -- s: a Grumbling / Disloyal sailor in sight complains now and then
}
R.LoyaltyTiers = {
	{ id = "Devoted", min = 80, mult = 1.2, color = Color3.fromRGB(120, 220, 140), mood = "Would follow you into a maelstrom" },
	{ id = "Content", min = 40, mult = 1, color = Color3.fromRGB(150, 200, 255), mood = "Content with the work" },
	{ id = "Grumbling", min = 20, mult = 0.5, color = Color3.fromRGB(255, 190, 90), mood = "Grumbles about how things are run" },
	{ id = "Disloyal", min = 0, mult = 0, color = Color3.fromRGB(255, 100, 90), mood = "Talks of jumping ship at the next port" },
}
function R.LoyaltyOf(c)
	local v = c and tonumber(c.loyalty)
	if v then
		return math.clamp(math.floor(v + 0.5), 0, 100)
	end
	return (c and c.stars == #R.Tiers) and R.Loyalty.LegendStart or R.Loyalty.Start
end
function R.LoyaltyTier(v)
	for _, t in ipairs(R.LoyaltyTiers) do
		if v >= t.min then
			return t
		end
	end
	return R.LoyaltyTiers[#R.LoyaltyTiers]
end

-- Ideals: what a sailor believes in. Picked from the seed (never saved): likes / hates are deeds (R.IdealEvents)
R.Ideals = {
	Freedom = { icon = "🏴", like = "Defying the Marines, a growing bounty", hate = "Siding with the Marines",
		yes = { "Ha! No flag owns us!", "Let them chase us!", "That's the pirate life!" },
		no = { "Since when do we bow to the Marines?", "I didn't sign on to be a lapdog." } },
	Order = { icon = "⚖️", like = "Sinking pirates, sparing and arresting", hate = "Robbing honest ships, harming towns",
		yes = { "Justice is served.", "The seas are safer for it.", "Well done, Captain." },
		no = { "That was a merchant, Captain!", "Honest folk, robbed. I don't like it." } },
	Gold = { icon = "🪙", like = "Loot, chests, robbing ships, good sales", hate = "Letting a prize go for nothing",
		yes = { "Now THAT'S a haul!", "Coin, coin, coin!", "Fill the hold!" },
		no = { "We let all that loot sail away?", "Charity doesn't pay my debts." } },
	Glory = { icon = "🏆", like = "Bosses, duels won, world firsts", hate = "Running from a fight",
		yes = { "They'll sing about this one!", "What a fight!", "Glory to the crew!" },
		no = { "We ran. Cowards run.", "Turned tail... shameful." } },
	Kin = { icon = "🤝", like = "Helping crewmates up, sparing, feasts", hate = "A crewmate left behind or lost",
		yes = { "That's how a crew looks after its own.", "Family first!", "A fine table, all together." },
		no = { "We left them lying there...", "We lost one of our own." } },
	Horizon = { icon = "🧭", like = "New islands, storms, long voyages", hate = "Idling in port",
		yes = { "Land ho! Somewhere new!", "Feel that wind!", "Another league behind us." },
		no = { "When do we sail again?", "I'm rotting on this dock." } },
}
R.IdealOrder = { "Freedom", "Order", "Gold", "Glory", "Kin", "Horizon" }
function R.IdealOf(c)
	return R.IdealOrder[Random.new((c and c.seed or 0) + 7177):NextInteger(1, #R.IdealOrder)]
end
-- loyalty change per Ideal for each deed (RecruitService.Ideal(player, deed)); deeds in R.IdealOnce skip the cooldown
R.IdealEvents = {
	SinkMarine = { Freedom = 6, Order = -4 },
	SinkPirate = { Order = 6, Gold = 2, Freedom = -3 },
	SinkMerchant = { Order = -6, Gold = 3 },
	RobShip = { Freedom = 4, Gold = 5 },
	RobMerchant = { Order = -6, Gold = 5, Freedom = 2 },
	Release = { Order = 5, Kin = 2, Gold = -4 },
	Spare = { Order = 4, Kin = 4 },
	Arrest = { Order = 6, Freedom = -4 },
	Bounty = { Freedom = 3 },
	Chest = { Gold = 3 },
	Sell = { Gold = 2 },
	Boss = { Glory = 8 },
	PvPWin = { Glory = 6 },
	WorldFirst = { Glory = 10 },
	Flee = { Glory = -8 },
	Revive = { Kin = 5 },
	LeftDown = { Kin = -3 },
	CrewLost = { Kin = -6 },
	Feast = { Kin = 3 },
	Discover = { Horizon = 8 },
	Storm = { Horizon = 6 },
	Voyage = { Horizon = 2 },
	Idle = { Horizon = -4 },
	Boarding = { Glory = 5, Freedom = 2 }, -- CR2: the boarding party took a ship
}
R.IdealOnce = { Discover = true, Boss = true, WorldFirst = true, Voyage = true, Idle = true, Storm = true, Flee = true, CrewLost = true, Feast = true }

-- their favourite dish (a Recipes base id), from the seed; never the Feast tier
function R.FavDish(c)
	local Recipes = require(script.Parent.Recipes)
	local pool = {}
	for _, rc in ipairs(Recipes.List) do
		if rc.tier ~= "Feast" then
			table.insert(pool, rc.id)
		end
	end
	return pool[Random.new((c and c.seed or 0) + 5521):NextInteger(1, #pool)]
end

-- what one recruit adds: { stat = value } (job effect x tier x Skill, plus the Trait), x their loyalty tier (N6)
function R.Effects(c)
	local out = {}
	local p = R.Professions[c.prof]
	local stars = c.stars or 1
	local m = R.LoyaltyTier(R.LoyaltyOf(c)).mult
	if p then
		out[p.stat] = p.per * stars * (c.skill or 100) / 100 * m
	end
	local tp = c.trait and R.Professions[c.trait]
	if tp then
		out[tp.stat] = (out[tp.stat] or 0) + tp.per * stars * R.TraitShare * m
	end
	return out
end
local function fmt(prof, v)
	return string.format(R.Professions[prof].fmt, v * 100)
end
function R.EffectText(c)
	local p = R.Professions[c.prof]
	return p and fmt(c.prof, p.per * (c.stars or 1) * (c.skill or 100) / 100) or ""
end
function R.TraitText(c)
	local tp = c.trait and R.Professions[c.trait]
	return tp and (tp.name .. " trait: " .. fmt(c.trait, tp.per * (c.stars or 1) * R.TraitShare)) or "No trait"
end
function R.Bonus(list)
	local b = { reload = 0, speed = 0, repair = 0, heal = 0 }
	for _, c in ipairs(list or {}) do
		for stat, v in pairs(R.Effects(c)) do
			b[stat] += v
		end
	end
	for k, cap in pairs(R.Caps) do
		b[k] = math.min(b[k], cap)
	end
	return b
end

-- ===== Ships v3 N7: crew combos, mutiny, consort fleet loyalty =====
-- A Devoted sailor (R.LoyaltyTiers[1]) of that job aboard your ship unlocks its combo (ShipService "CrewCombo",
-- buttons in the ship card). Cooldowns are per captain.
R.Combos = {
	Crossfire = { prof = "Gunner", name = "Crossfire", icon = "💥", cd = 75, delay = 0.9, mult = 0.8,
		desc = "Your next volley is answered by the crew: a second one from the other side, reload or not" },
	Ramming = { prof = "Rower", name = "Ramming Speed", icon = "🚣", cd = 90, dur = 6, speed = 1.8, hull = 0.12, own = 0.05,
		desc = "x1.8 speed for 6 s; hitting an enemy ship smashes her hull and holes her" },
	Brace = { prof = "Carpenter", name = "Brace!", icon = "🔨", cd = 60, dur = 4, cut = 0.5,
		desc = "4 s: the ship takes half damage, and one leak is plugged" },
	HotMeal = { prof = "Cook", name = "Hot Meal", icon = "🍖", cd = 90, heal = 0.25, morale = 10,
		desc = "Everyone aboard: +25% HP, full stamina, crew morale +10" },
}
R.ComboOrder = { "Crossfire", "Ramming", "Brace", "HotMeal" }
R.ArmFor = 20 -- s Crossfire waits for your next volley
-- On land a Devoted follower near you steps in and takes one blow for you (RecruitService.CoverMe)
R.CoverMe = { cd = 45, range = 14, take = 1 }

-- Mutiny: at sea, when at least half the sailors aboard are Disloyal and crew morale is under MoraleBelow. The
-- captain may QUELL it once before it starts (Willpower >= QuellWil or Conqueror Toki: a roll); else the Disloyal
-- sailors take up arms on deck. Beat them all = they are tied up and come back to WinLoyalty; lose (you fall, leave
-- the ship or the time runs out) = they row off with PurseShare of the ship's Treasure Chest coins, gone for good.
R.Mutiny = {
	Check = 15, -- s between checks
	DisloyalShare = 0.5,
	MoraleBelow = 10,
	Warn = 12, -- s between the warning and the fight (the Quell window)
	QuellWil = 60,
	QuellBase = 0.35,
	QuellPerWil = 0.006, -- + per Willpower point over 0
	QuellConqueror = 0.3,
	QuellMax = 0.95,
	QuellLoyalty = 25, -- a quelled mutineer's loyalty
	QuellMorale = 15,
	WinLoyalty = 30,
	TimeLimit = 150,
	LeaveRange = 40, -- studs off the deck = you left the ship
	PurseShare = 0.5,
	HpBase = 220, HpPerStar = 160, HpPerLevel = 18, -- a mutineer's HP
	AtkBase = 14, AtkPerStar = 8, AtkPerLevel = 1.2,
	Cooldown = 600, -- s before a quelled / beaten crew can rise again
}

-- Consort fleet (recruited NPC ships, N4): each consort has its own loyalty, eats from your Larder at crew meals and
-- has a captain with an Ideal. They are saved (p.fleet) and sail out again when you launch. An INSTIGATOR captain
-- (rolled from the seed) whose loyalty falls under Betray turns the whole fleet against you: they fly the
-- instigator's colours and attack. A plain consort under Desert just sails home at the next port.
R.Fleet = {
	Start = 55,
	Fed = 4, -- a dish at crew meal time (+ its stars - 1)
	Hungry = -6,
	IdealK = 0.5, -- share of the crew deed values a consort captain feels
	Betray = 20,
	Desert = 15,
	Instigator = 0.3, -- chance from the seed
	Warn = 30, -- loyalty under this: "grumbling in the fleet"
	Rejoin = 4, -- s between ships sailing out after a launch
}
R.FleetIdeal = function(seed)
	return R.IdealOrder[Random.new((seed or 0) + 913):NextInteger(1, #R.IdealOrder)]
end
R.FleetInstigator = function(seed)
	return Random.new((seed or 0) + 4409):NextNumber() < R.Fleet.Instigator
end
R.FleetCaptain = function(seed)
	local rng = Random.new((seed or 0) + 61)
	return "Capt. " .. R.First[rng:NextInteger(1, #R.First)] .. " " .. R.Last[rng:NextInteger(1, #R.Last)]
end

-- ===== CR2 (docs/Plan-CrewOrders.md sec 4): ship posts, Helmsman, Lookout, Boarding Party =====
-- p.recruits[i].post = where the sailor stands on YOUR ship (Guard Ship sailors, and followers who board with you).
-- "auto" = by job (the old rule: Gunners at the guns, Rowers at the oars, the rest on deck). Helm and Lookout take
-- one sailor each. The job bonus (R.Effects) counts wherever they stand.
R.Posts = {
	auto = { label = "AUTO", icon = "⚓", desc = "Picks a spot by their job" },
	gunL = { label = "PORT GUNS", icon = "💣", desc = "Behind a cannon on the left (port) side" },
	gunR = { label = "STARBOARD GUNS", icon = "💣", desc = "Behind a cannon on the right (starboard) side" },
	oars = { label = "OARS", icon = "🚣", desc = "At an oar bench" },
	below = { label = "REPAIRS", icon = "🔨", desc = "Amidships by the hatch, close to the leaks" },
	galley = { label = "GALLEY", icon = "🍖", desc = "By the Galley Stove (else aft by the helm)" },
	helm = { label = "HELMSMAN", icon = "🧭", one = true,
		desc = "Takes the wheel when you leave it: holds course, sails to an island or a spot, circles a target or heaves to" },
	lookout = { label = "LOOKOUT", icon = "🔭", one = true,
		desc = "Up the mast: calls out enemy ships, sea beasts and storms long before you see them" },
	boarding = { label = "BOARDING", icon = "⚔️",
		desc = "Waits at the rail. Order BOARD! when your hull is alongside an enemy ship: they jump across and fight her crew" },
}
R.PostOrder = { "auto", "gunL", "gunR", "oars", "below", "galley", "helm", "lookout", "boarding" }

-- Helmsman orders (ShipService.AutoHelm, while the captain is away from the wheel)
R.Helm = {
	Modes = { course = "Holding course", island = "Sailing to", point = "Steering there", circle = "Circling", stop = "Hove to" },
	Throttle = 0.85, -- sails out (of 1) on the way to a spot
	Arrive = 90, -- studs from a spot = arrived (heave to)
	IslandStop = 150, -- studs outside an island's radius = arrived
	PointRange = 1600, -- how far away "Steer there" may point
	Orbit = 150, -- studs: circling radius (broadside range)
	OrbitFind = 650, -- no target given: the nearest hostile ship / sea beast this close
	OrbitThrottle = 0.7,
	Gain = 2, -- steer = heading error x Gain (like NPC ships)
	IslandPad = 90, WallPad = 300, HazardPad = 40, -- keep off islands, the wall and rocks (like NPC ships)
}

-- Lookout (RecruitService lookoutTick: ShipService.LookoutScan every Every s while you sail your ship)
R.Lookout = {
	Every = 3, -- s between scans
	Range = 650, RangePerStar = 90, -- studs
	Repeat = 75, -- s before the same contact is called again
	MarkFor = 14, -- s the marker stays over the contact (client CrewOrders)
	Near = 220, -- contacts nearer than this are not called (you can see them)
}

-- Boarding Party (RecruitService boarding: "CrewBoard" board / recall)
R.Boarding = {
	Reach = 16, -- studs between the hulls (hull radii added) to jump across
	Return = 450, -- studs: further than this from your ship = they come back (swim / boat)
	Walk = 9, -- studs/s over the enemy deck
	Strike = 5, -- studs: in reach of a deckhand
	AtkK = 1.15, -- their blows hit this much harder than on land (a short, savage fight)
	Every = 1.1, -- s between blows
}

-- ===== CR3: errands (real time, offline too) =====
-- A sailor sent on an errand leaves (no ship bonus, not in the world) and comes back after the time with loot.
-- Loot units = blocks of 15 min x (0.6 + 0.4 x stars) x Skill x loyalty tier mult, x Fit when their job suits it.
-- Owner question 4 (how much; may Scout chart "???" islands) is still open: modest amounts (a side source, not a
-- farm) and Scout charts the name of one island you have not found yet (p.scouted: the name only, no fast travel).
R.Errands = {
	forage = { label = "FORAGE", icon = "🪵", prof = "Carpenter", desc = "Cuts ship timber and sail cloth ashore",
		loot = { { id = "Wood", per = 3 }, { id = "SailCloth", per = 1 } } },
	hunt = { label = "HUNT", icon = "🍖", prof = "Cook", desc = "Hunts in the hills: meat and sea spice",
		loot = { { id = "RawMeat", per = 2 }, { id = "Spice", per = 0.5 } } },
	fish = { label = "FISH", icon = "🐟", prof = "Rower", desc = "Takes a skiff out with nets",
		loot = { { id = "FreshFish", per = 2.5 } } },
	salvage = { label = "SALVAGE", icon = "💣", prof = "Gunner", desc = "Picks over wrecks on the reefs: powder and iron",
		loot = { { id = "Gunpowder", per = 1 }, { id = "IronIngot", per = 0.35 } } },
	trade = { label = "TRADE", icon = "🪙", desc = "Sells odds and ends in port", coins = 90 },
	scout = { label = "SCOUT", icon = "🧭", desc = "Sails out to chart an island you have not found (its name shows on your maps)",
		chance = { [15] = 0.4, [30] = 0.75, [60] = 1 }, chancePerStar = 0.05, coins = 40 },
}
R.ErrandOrder = { "forage", "hunt", "fish", "salvage", "trade", "scout" }
R.ErrandTimes = { 15, 30, 60 } -- minutes
R.ErrandFit = 1.5 -- x loot when the job suits the errand
R.ErrandRefuse = 20 -- loyalty under this: "not running errands for you"
R.ErrandIdeal = { scout = "Horizon", trade = "Gold" } -- that Ideal likes being sent (+ErrandLike loyalty on return)
R.ErrandLike = 3

-- loot units for a sailor on an errand of `mins` minutes (the server rolls the item counts from it)
function R.ErrandUnits(c, kind, mins)
	local e = R.Errands[kind]
	if not e then
		return 0
	end
	local units = (mins / 15) * (0.6 + 0.4 * (c.stars or 1)) * ((c.skill or 100) / 100)
	units *= R.LoyaltyTier(R.LoyaltyOf(c)).mult
	if e.prof and e.prof == c.prof then
		units *= R.ErrandFit
	end
	return units
end

-- what the Sailors window promises (about; the server rolls the fractions). nameOf(id) -> item name (optional)
function R.ErrandPreview(c, kind, mins, nameOf)
	local e = R.Errands[kind]
	if not e then
		return ""
	end
	local u = R.ErrandUnits(c, kind, mins)
	if e.loot then
		local parts = {}
		for _, l in ipairs(e.loot) do
			table.insert(parts, "~" .. math.max(0, math.floor(l.per * u + 0.5)) .. " " .. (nameOf and nameOf(l.id) or l.id))
		end
		return table.concat(parts, ", ")
	elseif kind == "scout" then
		local ch = math.min(1, (e.chance[mins] or 0.4) + e.chancePerStar * ((c.stars or 1) - 1))
		return math.floor(ch * 100) .. "% to chart an island"
	end
	return "~" .. math.floor((e.coins or 0) * u) .. " coins"
end

-- the saved record of a recruit (p.recruits entries, Crew Contract items)
function R.Record(c)
	return { seed = c.seed, name = c.name, race = c.race, variant = c.variant, prof = c.prof, stars = c.stars, skill = c.skill, trait = c.trait,
		loyalty = R.LoyaltyOf(c) }
end
function R.ValidRecord(r)
	return type(r) == "table" and type(r.seed) == "number" and type(r.name) == "string" and R.Professions[r.prof] ~= nil
		and type(r.stars) == "number" and r.stars >= 1 and r.stars <= #R.Tiers
end

return R
