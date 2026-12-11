-- Sea Beasts v2 (docs/Plan-SeaBeasts.md, owner 7 Dec 2026): giant boss beasts of the Doldrums (and seas 2-3 later).
-- Real boss fights like the Bay Serpent but much harder: a full body (head + chained segments + tail, Modules/SerpentChain),
-- their own telegraphed kit, 3 phases, weak points, Swallow. Server: Services/SeaBeastService. Client: Controllers/BeastBody
-- draws the whole beast locally from Assets.SeaBeasts (tools/blender/sea_beasts.py) and tints it from the spawn's seed
-- (Shared/Modules/BeastLook). Player-facing name of the zone: "the Doldrums" (never "Calm Belt" / "Sea King").
-- tools/blender/sea_beasts.py parses the pal(...) lines below for its previews: keep them one per line, hex colors.
local SB = {}

-- ===== palettes: base / belly / pat(tern) / accent (+ optional pupil, mouth, eye, glow) =====
SB.Palettes = {}
SB.PaletteOrder = {}
local function pal(id, weight, colors)
	colors.id = id
	colors.weight = weight
	SB.Palettes[id] = colors
	table.insert(SB.PaletteOrder, id)
end
pal("Coral", 10, { base = "#ff8466", belly = "#ffe3c4", pat = "#c93a55", accent = "#ffd25e" })
pal("Lagoon", 10, { base = "#3fb6c4", belly = "#e6fff0", pat = "#1d5f8c", accent = "#ffe066" })
pal("Bruise", 8, { base = "#7c4fb8", belly = "#f2d9ff", pat = "#f2c94c", accent = "#4ad6b0" })
pal("Kelp", 8, { base = "#6f8f3a", belly = "#f1f0b8", pat = "#2f4a24", accent = "#e0703a" })
pal("Ember", 8, { base = "#e2483b", belly = "#ffd9a8", pat = "#6b1a2a", accent = "#ffb02e", pupil = "#2a0a0a" })
pal("Abyss", 7, { base = "#213a6b", belly = "#9fd8ff", pat = "#57f2ff", accent = "#ff5fa2", glow = "#7dfbff" })
pal("Mustard", 8, { base = "#e8b739", belly = "#fff4d0", pat = "#8a4b1c", accent = "#5bb4e5" })
pal("Mint", 8, { base = "#8fe3c0", belly = "#ffffff", pat = "#2b8f7a", accent = "#ff8fb1" })
pal("Slate", 9, { base = "#6c7b8c", belly = "#eef2f4", pat = "#2f3a48", accent = "#ffcf3f" })
pal("Tangerine", 7, { base = "#ff9a2e", belly = "#fff1c9", pat = "#3a6bd6", accent = "#ffe45e" })
pal("Rose", 7, { base = "#d65a8a", belly = "#ffe6f0", pat = "#42204f", accent = "#9fe870" })
pal("Seafoam", 7, { base = "#5fa8ff", belly = "#f0f8ff", pat = "#ffffff", accent = "#ff6b6b" })
-- rare looks (never rolled by weight: BeastLook picks them by SB.Rare)
pal("Shiny", 0, { base = "#f5c542", belly = "#fff6c8", pat = "#ffffff", accent = "#ff9f1c", pupil = "#3a2200", glow = "#fff6a0" })
pal("Albino", 0, { base = "#f7f1e8", belly = "#ffffff", pat = "#efd6d6", accent = "#f6c1c8", pupil = "#e2384d", mouth = "#b03a52" })

SB.Patterns = { "Stripes", "Bands", "Spots", "Patches", "Speckle" }
SB.Teeth = { "Peg", "Fang" }
SB.Pupils = { "Dot", "Slit", "Pin" }
-- 1 in N spawns (checked in this order)
SB.Rare = { { id = "Albino", oneIn = 128 }, { id = "Shiny", oneIn = 64 } }
SB.SizeJitter = 0.08 -- each spawn is +-8% in size

-- ===== species =====
-- voxel = studs per voxel of the generated pieces (Config/SeaBeastVox has their sizes + marker points)
-- swim / rear = head center height above the sea while circling / when it rears up to strike (studs, x size)
-- body = the SerpentChain spec in studs at size 1 (segments, spacing, shrink per segment, radius, tailLength)
-- orbit = how far from the ship's center it circles (+ the ship's radius)
-- kit = moves per phase (a move listed twice is picked twice as often); interval = seconds between moves (phase 1)
-- jawOpen = how far the jaw drops (radians); monster = Config/Monsters id (HP, ATK, drops, card)
SB.Species = {}
SB.Order = {}
local function species(id, def)
	def.id = id
	def.monster = def.monster or ("Beast" .. id)
	SB.Species[id] = def
	table.insert(SB.Order, id)
end

species("Bramblejaw", {
	name = "Bramblejaw", voxel = 0.75, weight = 10, tiers = { "Doldrums", "Sea2" },
	swim = 26, rear = 62, orbit = 95, jawOpen = 0.55,
	body = { segments = 14, spacing = 15, shrink = 0.03, radius = 9.4, tailLength = 55 },
	kit = { { "Bite", "Bite", "Coil" }, { "Bite", "Coil", "Roar", "Crush" }, { "Bite", "Roar", "Crush", "Swallow", "Swallow" } },
	interval = 6.5,
	blurb = "A long eel with a crooked underbite. After a lunge its head is stuck on the water: hit it then.",
})
species("Lanternmaw", {
	name = "Lanternmaw", voxel = 0.85, weight = 8, tiers = { "Doldrums", "Sea2", "Sea3" },
	swim = 34, rear = 50, orbit = 110, jawOpen = 0.6, lure = true,
	body = { segments = 5, spacing = 29, shrink = 0.1, radius = 23, tailLength = 65 },
	kit = { { "Bite", "Lure", "Lure" }, { "Bite", "Lure", "Gulp", "Wave" }, { "Gulp", "Wave", "Barrage", "Swallow", "Lure" } },
	interval = 7,
	blurb = "A head as big as a house. Its glowing lure is its weak point: break the glow to stagger it.",
})

-- size / strength per tier; Sea2 / Sea3 are for the next seas (world lane S6)
SB.Tiers = {
	Doldrums = { size = 1, hp = 1, atk = 1 },
	Sea2 = { size = 1.3, hp = 2.2, atk = 1.6 },
	Sea3 = { size = 1.65, hp = 4, atk = 2.4 },
}

-- phase thresholds (HP fraction), attack interval x speed, ship damage x ship
SB.Phases = {
	{ at = 1, speed = 1, ship = 1 },
	{ at = 0.6, speed = 0.8, ship = 1.15 },
	{ at = 0.3, speed = 0.65, ship = 1.3 },
}
SB.ExposedMult = 2 -- damage taken while Exposed (head stuck on the water / staggered)

-- moves (studs and seconds at size 1; hit = x the beast's ATK on players; ship = fraction of the ship's max HP)
SB.Moves = {
	Bite = { tele = 1.2, length = 80, width = 20, hit = 1.8, ship = 0.1, exposed = 2.5 },
	Coil = { tele = 1.3, radius = 30, hit = 1.5, ship = 0.07 },
	Roar = { tele = 1.4, radius = 150, stun = 1.5 }, -- reaches the ship it circles (orbit ~95 + its radius)
	-- Crush: it swims round the ship `tele` s (the body wraps it), then squeezes; breakFree x max HP dealt meanwhile = free
	Crush = { tele = 3, hit = 1.3, ship = 0.14, slow = 6, breakFree = 0.01, exposed = 2.5 },
	-- Swallow: ships up to maxRadius (x size) are held in the jaws `hold` s, gnaw x ship max HP every `tick`; deal
	-- escape x the beast's max HP to break out (it is Exposed after), else the ship loses `fail`. Bigger ships: chomp.
	Swallow = { tele = 2.4, maxRadius = 40, hold = 9, escape = 0.02, gnaw = 0.012, tick = 0.6, fail = 0.4, chomp = 0.16, exposed = 4 },
	-- Lure: damage taken while it charges x weakMult; stagger x max HP of it = broken (Exposed); else a flash that
	-- stuns everyone in `radius` who is looking at it
	Lure = { tele = 1.8, radius = 70, stun = 2, weakMult = 1.8, stagger = 0.015, exposed = 3 },
	Gulp = { tele = 3.5, pull = 170, pullSpeed = 26, radius = 34, hit = 2, ship = 0.16 },
	-- Wave: knock = how hard players are thrown (off the deck); push = ships shoved away (studs/s)
	Wave = { tele = 1.6, radius = 110, hit = 1.2, ship = 0.06, push = 40, knock = 120 },
	Barrage = { tele = 1.6, count = 3, radius = 22, hit = 1.4, ship = 0.05 },
}
-- how each move is countered (Dev tab blurbs, the plan doc, tests: every kit move needs one)
SB.Counter = {
	Bite = "The line shows where it lunges. Its head then lies on the water: x2 damage.",
	Coil = "The body slams down on the circle: get to the other side of the deck.",
	Roar = "A shockwave across the water: jump as the ring closes.",
	Crush = "It wraps round your ship: hit it hard to break free before it squeezes.",
	Swallow = "Sail out of the circle! Caught: hit it hard to break out of the jaws.",
	Lure = "Break the glowing lure (x1.8 damage) or turn your back before it flashes.",
	Gulp = "It sucks ships in: sail away from the mouth.",
	Wave = "The near side of the deck is washed off: move to the far side.",
	Barrage = "Spit lands on the circles, one after the other: keep moving.",
}

-- ===== Doldrums encounter (replaces the old "a placeholder Leviathan every 4 s") =====
SB.Encounter = {
	Delay = 10, -- seconds a player ship must stay in the Doldrums before a beast comes
	KillCooldown = 300, -- no new beast for that ship this long after killing one
	FleeCooldown = 120, -- ... or after one dived away
	MaxServer = 15, -- 0.1.370: whole packs (3 ships x 5)
	Pack = { 4, 5 }, -- 0.1.370 (owner): a pack of 4-5 beasts comes at once
	PackRise = 0.7, -- seconds between the beasts of a pack breaking the surface
	MoveGap = 2.2, -- at least this long between two pack moves on the same ship (readable, still brutal)
	SpawnDist = 140,
	GiveUp = 20, -- no ship near for this long = dive away (and heal)
	Range = 420, -- a ship this close can be its target
}

-- 0.1.370 (owner): sea monsters (these beasts AND the Bay Serpent) never swim back to their spot while their prey is
-- alive and at sea. They give up only when it docks / stands on land for LandGrace s, dies, leaves, or gets more than
-- MaxDist studs away (a teleport, or a ship that truly outran it). Far behind, they swim at CatchUp x the prey speed.
SB.Chase = {
	MaxDist = 900,
	LandGrace = 4,
	CatchUp = 1.3,
	CatchUpFrom = 90, -- studs beyond its circling ring before it sprints
}

-- 0.1.370 (owner): the first time a player sails out of Daybreak, a Bay Serpent rises next to their ship Delay s after
-- they leave the island (once per player, saved as p.firstSerpent). One per ship; MaxLive at once on a server.
SB.FirstSail = {
	Island = "Daybreak",
	Monster = "BaySerpent",
	Delay = 3,
	Margin = 60, -- studs beyond the island radius = "left the island"
	Leave = 80, -- 0.1.393: ... and this far from where the ship was launched (the Daybreak dock is beyond radius + Margin)
	GiveUpDist = 1500, -- beyond island radius + this the moment is gone (flag set, nothing spawns)
	Ahead = 70, -- spawn this far ahead of the ship (along its heading)
	MaxLive = 3,
	-- 0.1.396 (owner: "ให้ bay serpent ครั้งแรกเบาลงหน่อย ลดเลือดด้วยก็ได้"): the first-sail serpent is a gentler copy so a new
	-- player in the starter Dinghy can fight it off or outsail it (Dinghy lasts 90 s+, no 1 HP in the first exchange).
	-- Only this spawn: the island's own Bay Serpent and the sea kings keep Config/Monsters numbers.
	Tune = {
		hp = 1000, -- Monsters.BaySerpent 4800
		atk = 18, -- 46: hits on players (lunge x1.7 = ~30 instead of ~78)
		shipDmg = 0.22, -- x on its ship damage (atk x 6 x move mult): lunge ~36 instead of ~414
		attackSpeed = 6.5, -- s between attacks (4.2)
		telegraph = 1.5, -- x on every wind-up (red line / circle shows longer)
		standoff = 22, -- circles closer than 30, so a sword / fists can reach its neck when it holds still
		exp = 300, -- reward for beating it (a Lv1 jumps about 2 levels; the island serpent gives 1500)
		jobExp = 200,
		beli = { 300, 500 },
		drops = { { "LeviathanScale", 1, 1, 1 } }, -- one scale for sure (no Keen sword / Sun Hat / card from this one)
		cardChance = 0,
	},
}

SB.AI = {
	RiseTime = 2.4,
	CircleSpeed = 0.16, -- radians per second around the ship
	MaxVelocity = 46, -- AlignPosition cap while circling (studs/s); a lunge goes faster
	DiveTime = 3,
}

function SB.Hex(h)
	h = string.gsub(h, "#", "")
	return Color3.fromRGB(tonumber(string.sub(h, 1, 2), 16), tonumber(string.sub(h, 3, 4), 16), tonumber(string.sub(h, 5, 6), 16))
end

-- species that can appear in a tier
function SB.Roster(tier)
	local list = {}
	for _, id in ipairs(SB.Order) do
		local s = SB.Species[id]
		for _, t in ipairs(s.tiers) do
			if t == tier then
				table.insert(list, s)
				break
			end
		end
	end
	return list
end

-- the phase for an HP fraction
function SB.PhaseAt(frac)
	local p = 1
	for i, ph in ipairs(SB.Phases) do
		if frac <= ph.at then
			p = i
		end
	end
	return p
end

return SB
