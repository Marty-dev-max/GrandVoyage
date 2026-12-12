-- Looks (v0.24.0, owner): the character creator. A look is data: style numbers + free colors (hex "RRGGBB"),
-- validated on the server (Looks.Sanitize) and built into blocks by Shared/Modules/VoxelChar for real characters and
-- the menu preview alike.
--  * Hair, shirt, pants, shoes: voxel styles, each painted with Color 1 + Color 2 (picked on a color wheel)
--  * Eyes: anime-style images (tools/gen_faces.py -> Config/FaceImages) in layers; the iris takes Color 1 + Color 2
--  * Mouth: a finished image (no colors). Skin: one free color.
-- All styles and names are this game's own.
local Eyes = require(script.Parent.Eyes)
local L = {}

L.Slots = 3 -- character slots per Roblox account (slot 1 = the old single save, so nobody loses progress)
L.Spins = 3 -- Heritage spins a new character gets

-- quick-pick swatches under the color wheel
L.Presets = {
	"1C1A22", "462C1E", "7A4A28", "C48646", "ECC878", "F6ECCE", "F4F4F4", "96989F", "545662", "C42A2E", "EC5A3C", "F6962E",
	"FAD63C", "A0DE46", "3EAA50", "1C6840", "3CD2AA", "46CEEC", "3880EC", "243A96", "181F46", "7850DC", "BA78F6", "F078C8",
	"FAAABE", "961E46", "60181E", "8C6E46", "6E8C5A", "5A8296",
}
L.SkinPresets = {
	"FFE2C4", "F6D0AA", "EABE96", "D6A478", "BE8860", "A06C48", "7C5236", "5C3C28", "FAECDE", "E2C8AA", "C8E6FA", "B4E6C8",
}

L.Hair = {
	"Messy", "Spiky", "Short", "Long", "Ponytail", "Bowl", "Crest", "Bun", "Swept", "Twin Tails", "Fluffy", "Undercut",
	"Side Part", "Long Straight", "Wolf Cut", "Pompadour", "Buzz", "Hero Spikes", "Eye Cover", "Braids", "Topknot", "Afro",
	"Curtain Bangs", "Princess Cut", "Mullet", "Locs", "Shaggy Long", "Bald",
	-- 0.1.237 (owner: more styles, smaller blocks): drawn on the fine half-size grid (VoxelChar FINE_HAIR)
	"Layered Bob", "Long Waves", "Spiky Top", "Slick Back", "Side Swept", "Messy Curls", "High Ponytail", "Twin Buns",
	"Faux Hawk", "Hime Cut", "Shaggy Bangs", "Crown Braid",
}
L.BALD = 28 -- (Random never picks it)
L.Shirts = {
	"Tee", "Tank", "Long Sleeve", "Sailor Stripes", "Open Vest", "Captain Coat", "Hoodie", "Wrap Top", "Dojo Gi",
	"Open Jacket", "Polo", "Belted Tunic", "Scarf Tee", "Armor Vest", "Bandage Wrap", "Cook Apron",
}
L.Pants = {
	"Long Pants", "Shorts", "Rolled Cuffs", "Baggy", "Sash Pants", "Skirt", "Cargo", "Side Stripe", "Wide Hakama",
	"Knee Pads", "Overalls", "Capri",
}
L.Shoes = { "Sandals", "Boots", "Sneakers", "Barefoot", "Tall Boots", "Wraps", "Slippers", "Clogs", "Buckle Boots", "Sock Sandals" }

-- face images (Config/FaceImages: eye<N>_white|iris|iris2|over, mouth<N>)
L.Eyes = {
	"Bright", "Gentle", "Sharp", "Fierce", "Sleepy", "Sparkle", "Cat", "Calm", "Happy", "Wink", "Tired", "Starry",
	"Lovestruck", "Determined", "Shy", "Cool", "Spiral", "Shocked", "Closed", "Round",
	"Thug", "Stern", "Beady", "Crazed", "Feral", -- v0.25.91: monster eyes (players may pick them too)
	"Doe", "Narrow", "Upturned", "Droopy", "Hooded", "Sly", "Glare", "Teary", "Dot", "Squint", "Gem", "Wide", -- 0.1.237
}
-- 0.1.471: ink eye styles (Config/Eyes, tools/gen_eyes.py) in look.eyeStyle; Classic = the anime images above
L.EyeStyles = Eyes.Styles
L.Mouths = {
	"Smile", "Grin", "Smirk", "Open", "Flat", "Frown", "Cat", "Fang", "Shout", "Tongue", "Small Smile", "Nervous",
	"Toothy", "Pout", "Laugh", "Clench", "Happy",
	"Snarl", "Scowl", "Painted",
	"Buck Teeth", "Lip Bite", "Wide Grin", "Pucker", "Sneer", "Gap Tooth", "Smug", "Sad", "Whistle", "Drool",
	"Twin Fangs", "Jagged", -- 0.1.237
}

-- 0.1.237 (owner: "facial hair and scars in Edit Character"): voxel blocks on the fine grid (VoxelChar BEARDS / SCARS).
-- Facial hair takes its own color (beard1); a look without one follows Hair Color 1. Scars: see L.Scars below
-- (face images in layers since 0.1.357).
L.Beards = {
	"None", "Stubble", "Pencil Mustache", "Curled Mustache", "Bushy Mustache", "Goatee", "Circle Beard", "Full Beard",
	"Long Beard", "Mutton Chops", "Chin Strap", "Braided Beard", "Soul Patch", "Dagger Beard", "Wild Beard",
}
-- 0.1.357 (owner: "scars too geometric and too few; organic shapes, more distinct types, and sliders to place
-- each one"): scars are face images (tools/gen_scars.py), up to L.ScarLayers of them per look in `look.scars`
-- = { { t = type, x, y = centre (% of the face, x to the viewer's right, y up), r = angle (degrees clockwise),
-- w, l = width / length (% of the type's base plate), o = opacity (%) }, ... }. The creator's SCARS tab picks the
-- type of the selected layer; its sliders set the rest (L.ScarSliders). An old save's single `look.scar` (the
-- 0.1.237 list with (L) / (R) entries) is turned into one layer (L.OldScars).
L.Scars = {
	"None", "Slash", "Jagged Slash", "Cross Scar", "Stitched Wound", "Claw Marks", "Twin Cuts", "Chin Nick", "Burn Patch",
	"Scrape", "Split Lip", "Brow Notch", "Hook Scar", "Forehead Gash", "Puncture",
}
-- per type: default x, y, r (face fractions, degrees clockwise) and the base plate bw x bl (face widths; the images
-- are drawn on that aspect, keep in step with gen_scars.py PLATES)
L.ScarTypes = {
	[2] = { -0.22, 0.02, -12, 0.2, 0.72 }, [3] = { 0, -0.08, 72, 0.22, 0.62 }, [4] = { -0.3, -0.24, 8, 0.32, 0.32 },
	[5] = { 0.24, 0.04, 14, 0.3, 0.74 }, [6] = { -0.28, -0.16, -14, 0.36, 0.46 }, [7] = { 0.32, -0.22, -58, 0.22, 0.3 },
	[8] = { 0.05, -0.42, 12, 0.1, 0.16 }, [9] = { 0.27, -0.2, 0, 0.36, 0.34 }, [10] = { -0.3, -0.24, -24, 0.28, 0.26 },
	[11] = { 0.08, -0.26, -6, 0.08, 0.2 }, [12] = { -0.24, 0.2, -18, 0.08, 0.16 }, [13] = { 0.3, -0.14, 0, 0.2, 0.36 },
	[14] = { 0, 0.34, 90, 0.16, 0.56 }, [15] = { 0.3, -0.16, 0, 0.16, 0.16 },
}
L.ScarLayers = 3
L.ScarSliders = {
	{ key = "x", label = "POS X", min = -50, max = 50 }, { key = "y", label = "POS Y", min = -50, max = 50 },
	{ key = "r", label = "ANGLE", min = 0, max = 359, unit = "deg" }, { key = "w", label = "WIDTH", min = 25, max = 250, unit = "%" },
	{ key = "l", label = "LENGTH", min = 25, max = 250, unit = "%" }, { key = "o", label = "OPACITY", min = 10, max = 100, unit = "%" },
}
-- a layer of type t at its default place
function L.ScarLayer(t)
	local d = L.ScarTypes[t]
	if not d then
		return nil
	end
	return { t = t, x = math.floor(d[1] * 100 + 0.5), y = math.floor(d[2] * 100 + 0.5), r = d[3] % 360, w = 100, l = 100, o = 100 }
end
-- the 0.1.237 list -> { type, mirrored }
L.OldScars = { [2] = { 2 }, [3] = { 2, true }, [4] = { 7, true }, [5] = { 7 }, [6] = { 4 }, [7] = { 4, true }, [8] = { 5, true },
	[9] = { 5 }, [10] = { 6 }, [11] = { 6, true }, [12] = { 3 }, [13] = { 8 }, [14] = { 11 }, [15] = { 14 } }
local function cleanScars(look)
	local out = {}
	if type(look.scars) == "table" then
		for i = 1, math.min(#look.scars, L.ScarLayers) do
			local s = look.scars[i]
			local t = type(s) == "table" and tonumber(s.t)
			if t and L.ScarTypes[math.floor(t)] then
				local layer = L.ScarLayer(math.floor(t))
				for _, sl in ipairs(L.ScarSliders) do
					local v = tonumber(s[sl.key])
					if v and v == v then
						layer[sl.key] = math.clamp(math.floor(v + 0.5), sl.min, sl.max)
					end
				end
				table.insert(out, layer)
			end
		end
	else
		local old = L.OldScars[tonumber(look.scar) or 1]
		if old then
			local layer = L.ScarLayer(old[1])
			if old[2] then
				layer.x, layer.r = -layer.x, (360 - layer.r) % 360
			end
			out[1] = layer
		end
	end
	return out
end

-- Heritages (the game's own peoples): rolled with spins on the server. Each has looks VARIANTS rolled with it
-- (weights; rarer variants exist) and small perks (Formulas.Compute). Cinderwing (0.1%) is special: its look is
-- locked (dark brown skin, white hair, big black wings + a flame on the back) and it switches between two modes:
-- FLAME (hits much harder) and CALM (moves much faster). Winged heritages can glide (hold Jump in the air).
-- remake R2: `stats` = bonus attribute points from the race (outside the 300 cap, like gear: Formulas.Compute / StatSources)
L.Heritages = {
	{ id = "Islander", name = "Islander", chance = 69.9, color = Color3.fromRGB(236, 220, 190),
		desc = "Born on the Azure islands. Steady and balanced.", perk = "+5% max HP, +5% EXP", stats = { VIT = 2, WIL = 2 },
		variants = { { name = "Islander", weight = 1 } } },
	{ id = "Skyborn", name = "Skyborn", chance = 15, color = Color3.fromRGB(150, 220, 255),
		desc = "Folk of the high clouds, with small feathered wings.", perk = "Glide, +15% jump, +5% speed, +5% FLEE", glide = true, stats = { END = 3, WPN = 1 },
		-- v0.25.8 (owner): variants differ by wing SHAPE (VoxelChar WING_SHAPES), not only color
		variants = {
			{ name = "Sparrow Wings", weight = 60, shape = "sparrow", wing = "F8F8FF", tip = "BEE6FF" },
			{ name = "Swallow Wings", weight = 25, shape = "swallow", wing = "3C4664", tip = "F0F0FA" },
			{ name = "Owl Wings", weight = 12, shape = "owl", wing = "B48C64", tip = "F0E1C8" },
			{ name = "Angel Wings", weight = 3, shape = "angel", wing = "FFFFFF", tip = "FFE6A0" },
		} },
	{ id = "Tidekin", name = "Tidekin", chance = 10, color = Color3.fromRGB(60, 210, 190),
		-- 0.1.61 (owner): these three peoples pick their skin from their own palette only (Looks.SkinFor)
		skins = { "C8E6FA", "A8D8EE", "8CC8DC", "B4E6C8", "86CDBE", "E6F0F0", "7FA8D6", "5E8CB4" },
		desc = "Children of the reef, with a fin crest.", perk = "+60% breath, +8% max SP, +5% DEF", stats = { VIT = 2, END = 2 },
		-- v0.25.8 (owner): fins sit where that kind of fish has them
		variants = {
			{ name = "Reef Fin", weight = 55, fins = "reef", fin = "3CC8BE" }, -- head crest + ear fins
			{ name = "Shark Fin", weight = 25, fins = "shark", fin = "5A6E8C" }, -- tall dorsal fin on the back
			{ name = "Lionfish Fins", weight = 15, fins = "lionfish", fin = "F07864" }, -- spines on the back + forearms
			{ name = "Manta Fins", weight = 5, fins = "manta", fin = "2846A0" }, -- wide flat fins from the shoulders
		} },
	{ id = "Beastkin", name = "Beastkin", chance = 3, color = Color3.fromRGB(246, 170, 60),
		skins = { "F6DCB8", "ECC494", "D8A872", "C08A58", "A06C44", "7E5234", "5E3C26", "E8D0B0" },
		desc = "Wild folk with sharp ears and a tail.", perk = "+5% ATK, +5% speed", stats = { MAR = 3, END = 1 },
		variants = {
			{ name = "Cat Ears", weight = 40, ears = "cat" },
			{ name = "Rabbit Ears", weight = 25, ears = "rabbit" },
			{ name = "Bear Ears", weight = 20, ears = "bear" },
			{ name = "Fox Ears", weight = 15, ears = "fox" },
		} },
	{ id = "Oni", name = "Oni", chance = 2, color = Color3.fromRGB(240, 70, 60),
		skins = { "E8786A", "D2504A", "B43A3C", "8E9EE0", "6A7CC0", "4E5C9A", "B8B6C2", "8A8896" },
		desc = "Horned mountain folk of old island tales.", perk = "+8% ATK, +6% DEF", stats = { VIT = 2, WPN = 2 },
		variants = {
			{ name = "Twin Horns", weight = 50, horns = "twin", horn = "F0E6D2" },
			{ name = "Crimson Horn", weight = 30, horns = "single", horn = "C82832" },
			{ name = "Black Curved Horns", weight = 20, horns = "curved", horn = "28242C" },
		} },
	{ id = "Cinderwing", name = "Cinderwing", chance = 0.1, color = Color3.fromRGB(255, 120, 40), mythic = true,
		desc = "A near-lost people: great black wings and a living flame on the back.",
		perk = "Free flight, +10% HP. FLAME: +25% ATK/MATK. CALM: +20% speed, +10% FLEE, flies 25% faster", glide = true, fly = true, modes = true, stats = { END = 2, WIL = 2, FRU = 2 },
		lock = { skin = "6E4630", hair1 = "F4F4F4", hair2 = "D2D4DE" },
		variants = { { name = "Cinderwing", weight = 1 } } },
}
L.HeritageById = {}
for _, h in ipairs(L.Heritages) do
	L.HeritageById[h.id] = h
end

-- roll a variant index for a heritage (server)
function L.RollVariant(id, rng)
	local h = L.HeritageById[id]
	if not h or not h.variants then
		return 1
	end
	rng = rng or Random.new()
	local total = 0
	for _, v in ipairs(h.variants) do
		total += v.weight
	end
	local r = rng:NextNumber() * total
	for i, v in ipairs(h.variants) do
		r -= v.weight
		if r <= 0 then
			return i
		end
	end
	return 1
end

-- the skin a heritage may wear: its own palette (Tidekin / Beastkin / Oni), else anything; off-palette -> the first one
function L.SkinFor(heritage, hex)
	local h = L.HeritageById[heritage or ""]
	if h and h.skins and not table.find(h.skins, hex) then
		return h.skins[1]
	end
	return hex
end

function L.Variant(id, index)
	local h = L.HeritageById[id or ""]
	return h and h.variants and (h.variants[index or 1] or h.variants[1]) or nil
end

-- 0.1.62 (owner): body shape picked in the creator (VoxelChar: 2 = narrower waist, wider hips, a bust)
-- 0.1.80 (owner, body-type reference I Y X H A Q O): BODY TYPES instead of a gender pick. 1 / 2 keep the old Male /
-- Female shapes (saves unchanged). Each type scales part WIDTH / DEPTH only (lengths stay, so rigs + animations fit):
-- torso / lower = { width, depth }, arm / fore / leg = width = depth of the limb; VoxelChar moves arms and legs out
-- to stay on a wider torso. Random looks (NPC crews) pick any of them.
L.Bodies = { "Average", "Curvy", "Lean", "Athletic", "Muscle", "Stocky", "Pear", "Round", "Heavy",
	"Lean (F)", "Athletic (F)", "Muscle (F)", "Stocky (F)", "Round (F)", "Heavy (F)" }
L.BodyShapes = {
	[3] = { torso = { 0.8, 0.78 }, lower = { 0.78, 0.78 }, arm = 0.7, fore = 0.7, leg = 0.74 }, -- Lean (I)
	[4] = { torso = { 1.24, 1.1 }, lower = { 0.88, 0.92 }, arm = 1.22, fore = 1.08, leg = 0.96 }, -- Athletic (Y)
	[5] = { torso = { 1.45, 1.3 }, lower = { 1.0, 1.05 }, arm = 1.65, fore = 1.45, leg = 1.18 }, -- Muscle (X)
	[6] = { torso = { 1.26, 1.2 }, lower = { 1.26, 1.2 }, arm = 1.22, fore = 1.18, leg = 1.24 }, -- Stocky (H)
	[7] = { torso = { 0.92, 1.0 }, lower = { 1.45, 1.25 }, arm = 0.92, fore = 0.92, leg = 1.32 }, -- Pear (A)
	[8] = { torso = { 1.36, 1.6 }, lower = { 1.42, 1.6 }, arm = 1.26, fore = 1.18, leg = 1.24 }, -- Round (Q)
	[9] = { torso = { 1.62, 1.95 }, lower = { 1.66, 1.9 }, arm = 1.42, fore = 1.32, leg = 1.38 }, -- Heavy (O)
}
-- 0.1.82 (owner: few female shapes): 10-15 = the female build (bust, waist, hips like Curvy) of Lean, Athletic,
-- Muscle, Stocky, Round, Heavy: a little narrower in the shoulders and arms than the male one
for i, from in ipairs({ 3, 4, 5, 6, 8, 9 }) do
	local b = L.BodyShapes[from]
	L.BodyShapes[9 + i] = { torso = { b.torso[1] * 0.9, b.torso[2] }, lower = { b.lower[1] * 1.06, b.lower[2] }, arm = b.arm * 0.84, fore = b.fore * 0.84, leg = b.leg * 0.96, female = true }
end

-- the categories the creator shows (style list + which colors it takes)
L.Categories = {
	{ key = "hair", label = "HAIR", list = L.Hair, colors = { "hair1", "hair2" } },
	{ key = "eyeStyle", label = "EYE STYLE", list = L.EyeStyles, colors = {} }, -- 0.1.471 ink eyes (brows take Hair Color 1)
	{ key = "eyes", label = "EYES", list = L.Eyes, colors = { "eyes1", "eyes2" } }, -- (picking one = Classic eye style)
	{ key = "mouth", label = "MOUTH", list = L.Mouths, colors = {} },
	{ key = "beard", label = "BEARD", list = L.Beards, colors = { "beard1" } },
	{ key = "scar", label = "SCARS", list = L.Scars, colors = {} },
	{ key = "shirt", label = "SHIRT", list = L.Shirts, colors = { "shirt1", "shirt2" } },
	{ key = "pants", label = "PANTS", list = L.Pants, colors = { "pants1", "pants2" } },
	{ key = "shoes", label = "SHOES", list = L.Shoes, colors = { "shoes1", "shoes2" } },
	{ key = "body", label = "BODY", list = L.Bodies, colors = { "skin" } },
}
L.ColorKeys = { "hair1", "hair2", "eyes1", "eyes2", "shirt1", "shirt2", "pants1", "pants2", "shoes1", "shoes2", "skin", "beard1" }
L.ColorLabels = {
	hair1 = "HAIR 1", hair2 = "HAIR 2", eyes1 = "EYES 1", eyes2 = "EYES 2", shirt1 = "SHIRT 1", shirt2 = "SHIRT 2",
	pants1 = "PANTS 1", pants2 = "PANTS 2", shoes1 = "SHOES 1", shoes2 = "SHOES 2", skin = "SKIN", beard1 = "BEARD",
}

local STYLE_LIMITS = { body = #L.Bodies, hair = #L.Hair, eyes = #L.Eyes, mouth = #L.Mouths, shirt = #L.Shirts, pants = #L.Pants, shoes = #L.Shoes }
-- 0.1.237: beard (1 = none) is kept apart so Random's draw order (seeded recruits) stays the same; scars are
-- layers (look.scars, cleanScars) since 0.1.357
L.Limits = table.clone(STYLE_LIMITS)
L.Limits.beard = #L.Beards
L.Limits.eyeStyle = #L.EyeStyles -- 0.1.471 (not in STYLE_LIMITS: Random's draw order stays the same)

-- the ink eye style closest to a classic eye (index into L.Eyes) -> index into L.EyeStyles
function L.InkFor(eyes)
	local name = Eyes.InkOf[L.Eyes[tonumber(eyes) or 1] or ""] or "Hero"
	return table.find(L.EyeStyles, name) or 1
end

function L.Default()
	return {
		body = 1, hair = 1, eyes = 1, mouth = 1, shirt = 1, pants = 1, shoes = 1, beard = 1, scars = {}, eyeStyle = 1,
		hair1 = "462C1E", hair2 = "7A4A28", eyes1 = "3880EC", eyes2 = "243A96", shirt1 = "F4F4F4", shirt2 = "243A96",
		pants1 = "243A96", pants2 = "181F46", shoes1 = "462C1E", shoes2 = "1C1A22", skin = "F6D0AA",
	}
end

-- ===== colors =====
function L.Hex(c)
	return string.format("%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end
function L.FromHex(h)
	if type(h) ~= "string" or not string.match(h, "^%x%x%x%x%x%x$") then
		return nil
	end
	return Color3.fromRGB(tonumber(string.sub(h, 1, 2), 16), tonumber(string.sub(h, 3, 4), 16), tonumber(string.sub(h, 5, 6), 16))
end
function L.Color(look, key)
	if key == "beard1" and not L.FromHex(look.beard1) then
		key = "hair1" -- no beard color picked yet: it follows the hair
	end
	return L.FromHex(look[key]) or L.FromHex(L.Default()[key]) or Color3.new(1, 1, 1)
end

-- older test saves (palette numbers) -> hex
local OLD = { hair1 = "hair1", hair2 = "hair2", eyes_c = "eyes1", shirt_c = "shirt1", pants_c = "pants1", shoes_c = "shoes1" }

-- any table from a client -> a clean look (unknown keys dropped, numbers clamped, colors must be hex)
function L.Sanitize(look)
	local out = L.Default()
	if type(look) ~= "table" then
		return out
	end
	for k, max in pairs(L.Limits) do
		local n = tonumber(look[k])
		if n and n == n then
			out[k] = math.clamp(math.floor(n), 1, max)
		end
	end
	for _, k in ipairs(L.ColorKeys) do
		local v = look[k]
		if type(v) == "string" then
			v = string.upper(v)
			if L.FromHex(v) then
				out[k] = v
			end
		end
	end
	for old, new in pairs(OLD) do
		local n = tonumber(look[old])
		if n and L.Presets[n] and type(look[new]) ~= "string" then
			out[new] = L.Presets[n]
		end
	end
	out.scars = cleanScars(look)
	-- 0.1.471: a look from before eye styles (or an NPC / monster look naming only a classic eye) gets the
	-- closest ink style; new characters start on Hero (L.Default)
	if tonumber(look.eyeStyle) == nil then
		out.eyeStyle = L.InkFor(out.eyes)
	end
	return out
end

-- a random look (new slots start from one, and the creator's dice button). classic = only the styles that existed
-- before 0.1.237, drawn in the old order (Recruits: a hired sailor keeps the look his seed gave him)
local CLASSIC = { hair = 28, eyes = 25, mouth = 20 }
function L.Random(rng, classic)
	rng = rng or Random.new()
	local look = {}
	for k, max in pairs(STYLE_LIMITS) do
		look[k] = rng:NextInteger(1, classic and CLASSIC[k] or max)
	end
	look.hair = rng:NextInteger(1, (classic and CLASSIC.hair or #L.Hair) - 1) -- no bald by chance
	if not classic and look.hair >= L.BALD then
		look.hair += 1
	end
	for _, k in ipairs(L.ColorKeys) do
		if k ~= "beard1" then
			look[k] = L.Presets[rng:NextInteger(1, #L.Presets)]
		end
	end
	look.skin = L.SkinPresets[rng:NextInteger(1, 7)]
	-- hair 2 a shade of hair 1 most of the time, so random hair looks natural
	if rng:NextNumber() < 0.7 then
		look.hair2 = L.Hex(L.FromHex(look.hair1):Lerp(Color3.new(1, 1, 1), 0.25))
	end
	-- 0.1.237: now and then a beard (in the hair color) or a scar
	look.beard, look.scars = 1, {}
	look.eyeStyle = L.InkFor(look.eyes) -- 0.1.471 (no draw: seeded recruits keep their looks)
	if not classic then
		if rng:NextNumber() < 0.3 then
			look.beard = rng:NextInteger(2, #L.Beards)
		end
		if rng:NextNumber() < 0.15 then
			look.scars = { L.ScarLayer(rng:NextInteger(2, #L.Scars)) }
		end
	end
	return look
end

function L.RollHeritage(rng)
	rng = rng or Random.new()
	local total = 0
	for _, h in ipairs(L.Heritages) do
		total += h.chance
	end
	local r = rng:NextNumber() * total
	for _, h in ipairs(L.Heritages) do
		r -= h.chance
		if r <= 0 then
			return h.id
		end
	end
	return L.Heritages[1].id
end

return L
