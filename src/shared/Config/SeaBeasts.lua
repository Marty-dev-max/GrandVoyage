-- Sea Beasts v2 (docs/Plan-SeaBeasts.md): giant sea monsters of the Doldrums (and seas 2-3 later).
-- Models: tools/blender/sea_beasts.py -> Beast_<Id>.glb, one untextured MeshPart per color zone, tinted per spawn by
-- Shared/Modules/BeastLook from a seed (palette + pattern + teeth + pupils + rare Shiny / Albino).
-- Player-facing name of the zone is "the Doldrums"; never "Calm Belt" / "Sea King" on screen.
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
-- rare looks (never rolled by weight: BeastLook picks them by Rare chances)
pal("Shiny", 0, { base = "#f5c542", belly = "#fff6c8", pat = "#ffffff", accent = "#ff9f1c", pupil = "#3a2200", glow = "#fff6a0" })
pal("Albino", 0, { base = "#f7f1e8", belly = "#ffffff", pat = "#efd6d6", accent = "#f6c1c8", pupil = "#e2384d", mouth = "#b03a52" })

SB.Patterns = { "Stripes", "Bands", "Spots", "Patches", "Speckle" }
SB.Teeth = { "Peg", "Fang" }
SB.Pupils = { "Dot", "Slit", "Pin" }
-- 1 in N spawns (checked in this order)
SB.Rare = { { id = "Albino", oneIn = 128 }, { id = "Shiny", oneIn = 64 } }
SB.SizeJitter = 0.08 -- each spawn is +-8% in size

-- ===== species =====
-- height = studs above the water when standing (Doldrums tier); tiers multiply it.
-- moves: Bite (lunge bite) / Tail (slam circle on deck) / Spit (water jet) / Roar (stun everyone in a big ring)
-- patterns / teeth / pupils = what this species may roll (nil = all); palettes = allowed palette ids (nil = all common)
-- monster = the Config/Monsters id (HP, ATK, drops); model = Config/Models name
SB.Species = {}
SB.Order = {}
local function species(id, def)
	def.id = id
	def.model = def.model or ("Beast_" .. id)
	def.monster = def.monster or ("Beast" .. id)
	SB.Species[id] = def
	table.insert(SB.Order, id)
end

species("Bramblejaw", { name = "Bramblejaw", height = 90, weight = 10, tiers = { "Doldrums", "Sea2" },
	moves = { "Bite", "Bite", "Tail", "Roar" }, teeth = { "Fang", "Peg" },
	blurb = "A long eel with a crooked underbite. Its lower teeth stand outside its lips." })
species("Lanternmaw", { name = "Lanternmaw", height = 75, weight = 8, tiers = { "Doldrums", "Sea2", "Sea3" },
	moves = { "Bite", "Spit", "Roar" }, glow = true,
	blurb = "A head as big as a house, a glowing lure and the widest mouth in the Doldrums." })
species("Grumblehulk", { name = "Grumblehulk", height = 80, weight = 9, tiers = { "Doldrums", "Sea2" },
	moves = { "Bite", "Spit", "Spit", "Tail" }, patterns = { "Stripes", "Bands", "Spots", "Speckle" }, teeth = { "Peg" },
	blurb = "A block-headed whale with a checkerboard grin and barnacles for a hat." })
species("Crownshell", { name = "Crownshell Drake", height = 88, weight = 7, tiers = { "Doldrums", "Sea2", "Sea3" },
	moves = { "Bite", "Tail", "Tail", "Roar" },
	blurb = "An armored sea drake with a crown of horns and two pincers as big as ships." })
species("Frillfin", { name = "Frillfin Wyrm", height = 100, weight = 7, tiers = { "Doldrums", "Sea3" },
	moves = { "Spit", "Bite", "Roar", "Spit" },
	blurb = "A towering sea dragon that fans out a frill of spines before it roars." })

-- size per tier (x height); Sea2 / Sea3 are for the next seas (world lane S6)
SB.Tiers = {
	Doldrums = { size = 1, hp = 1, atk = 1 },
	Sea2 = { size = 1.3, hp = 2.2, atk = 1.6 },
	Sea3 = { size = 1.65, hp = 4, atk = 2.4 },
}

-- ===== behaviour numbers (SeaBeastService) =====
SB.AI = {
	RiseTime = 2.4, -- bubbles + shadow, then it climbs out of the sea
	Standoff = 1.15, -- circles the ship at standoff x (ship radius + its own half width)
	CircleSpeed = 0.18, -- radians per second
	AttackEvery = { 5.5, 8 }, -- seconds between moves (random in range)
	TelegraphTime = 1.3,
	BiteWidth = 18,
	TailRadius = 26,
	SpitWidth = 12,
	RoarRadius = 70,
	RoarStun = 1.5,
	ShipDamage = 90, -- per hit before the move multiplier (grows with time spent in the Doldrums: ShipService)
	DiveTime = 3,
	TickRate = 30, -- pose updates per second
}

function SB.Hex(h)
	h = string.gsub(h, "#", "")
	return Color3.fromRGB(tonumber(string.sub(h, 1, 2), 16), tonumber(string.sub(h, 3, 4), 16), tonumber(string.sub(h, 5, 6), 16))
end

-- species that can appear in a tier, with their weights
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

return SB
