-- BeastLook (Sea Beasts v2): the random look of one spawned sea beast, from its seed, the same on every machine.
-- Roll(species, seed) -> { palette, pattern, teeth, pupil, rare, size }. Own Park-Miller generator (no math.random),
-- so the server, every client and the Lune tests get the same beast from the same seed.
-- Pieces are made of MeshParts named by color zone (tools/blender/sea_beasts.py):
--   [Jaw_]<Zone>[__n]   Zone = Base BaseDk Belly BellyDk Accent Fin Mouth Tongue Eye Glow
--   Pat_<pattern>  [Jaw_]Teeth_<kind>  Pupil_<kind>   (variants: only the rolled one is kept)
-- Keep(name, look) says if a part stays; ZoneOf(name) -> zone key for Colors(look, phase).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SB = require(ReplicatedStorage.Shared.Config.SeaBeasts)

local L = {}

local function rng(seed)
	local s = math.floor(math.abs(seed or 1)) % 2147483646 + 1
	return function()
		s = (s * 16807) % 2147483647
		return (s - 1) / 2147483646
	end
end
L.Rng = rng

local function pick(r, list)
	return list[math.floor(r() * #list) + 1]
end

function L.Roll(speciesId, seed)
	local sp = SB.Species[speciesId]
	local r = rng(seed)
	local look = {}
	for _, rare in ipairs(SB.Rare) do
		if r() < 1 / rare.oneIn and not look.rare then
			look.rare = rare.id
		end
	end
	if look.rare then
		look.palette = look.rare
	else
		local allowed = sp and sp.palettes or SB.PaletteOrder
		local total = 0
		for _, id in ipairs(allowed) do
			total += SB.Palettes[id].weight
		end
		local x = r() * total
		for _, id in ipairs(allowed) do
			local w = SB.Palettes[id].weight
			if w > 0 then
				x -= w
				if x <= 0 then
					look.palette = id
					break
				end
			end
		end
		look.palette = look.palette or allowed[1]
	end
	look.pattern = pick(r, sp and sp.patterns or SB.Patterns)
	look.teeth = pick(r, sp and sp.teeth or SB.Teeth)
	look.pupil = pick(r, sp and sp.pupils or SB.Pupils)
	look.size = 1 + (r() * 2 - 1) * SB.SizeJitter
	look.shade = 0.94 + r() * 0.12 -- a touch lighter / darker than the palette
	return look
end

-- "Jaw_Teeth_Fang__2" -> core "Teeth_Fang", jaw true. Blender's duplicate-name suffix (".001", ".002": the Seg and
-- Tail pieces are built in the same scene as the Head, so their uploaded parts are named "Base.001", "Pat_Bands.002")
-- is dropped too, before or after the chunk suffix.
local function core(name)
	local n = string.gsub(name, "%.%d+$", "")
	n = string.gsub(n, "__%d+$", "")
	n = string.gsub(n, "%.%d+$", "")
	local jaw = string.sub(n, 1, 4) == "Jaw_"
	if jaw then
		n = string.sub(n, 5)
	end
	return n, jaw
end
L.Core = core

function L.Keep(name, look)
	local n = core(name)
	local kind, v = string.match(n, "^(%a+)_(%a+)$")
	if kind == "Pat" then
		return v == look.pattern
	elseif kind == "Teeth" then
		return v == look.teeth
	elseif kind == "Pupil" then
		return v == look.pupil
	end
	return true
end

function L.ZoneOf(name)
	local n = core(name)
	local kind = string.match(n, "^(%a+)_%a+$")
	if kind == "Pat" or kind == "Teeth" or kind == "Pupil" then
		return kind
	end
	return n
end

function L.IsJaw(name)
	local _, jaw = core(name)
	return jaw
end

local RED = Color3.fromRGB(220, 40, 40)
local function scale(c, k)
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end

-- zone -> Color3 (the same derivation as tools/blender/sea_beasts.py zone_colors); phase 2-3 = enraged
function L.Colors(look, phase)
	local p = SB.Palettes[look.palette] or SB.Palettes.Coral
	local hex = SB.Hex
	local k = look.shade or 1
	local base, belly, acc = scale(hex(p.base), k), scale(hex(p.belly), k), hex(p.accent)
	local c = {
		Base = base, BaseDk = scale(base, 0.78), Belly = belly, BellyDk = scale(belly, 0.86), Accent = acc,
		Fin = acc:Lerp(belly, 0.45), Mouth = hex(p.mouth or "#5a1426"), Tongue = hex("#e0566e"), Eye = hex(p.eye or "#fffdf2"),
		Glow = hex(p.glow or "#fff27a"), Pat = hex(p.pat), Teeth = hex("#fff4d8"), Pupil = hex(p.pupil or "#16121f"),
	}
	phase = phase or 1
	if phase >= 2 then
		c.Base = c.Base:Lerp(Color3.new(0, 0, 0), 0.18)
		c.BaseDk = c.BaseDk:Lerp(Color3.new(0, 0, 0), 0.22)
		c.Accent = c.Accent:Lerp(RED, 0.45)
		c.Fin = c.Fin:Lerp(RED, 0.4)
		c.Glow = c.Glow:Lerp(Color3.fromRGB(255, 90, 60), 0.5)
	end
	if phase >= 3 then
		c.Pupil = Color3.fromRGB(255, 40, 30)
		c.Eye = c.Eye:Lerp(Color3.fromRGB(255, 200, 190), 0.4)
		c.Pat = c.Pat:Lerp(RED, 0.25)
	end
	return c
end

-- remove the variant parts this look does not use; returns the kept parts
function L.Prune(model, look)
	local kept = {}
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			if L.Keep(p.Name, look) then
				table.insert(kept, p)
			else
				p:Destroy()
			end
		end
	end
	return kept
end

-- tint every zone part of a model (Glow + enraged-phase pupils turn Neon)
function L.Paint(parts, look, phase)
	local cols = L.Colors(look, phase)
	for _, p in ipairs(parts) do
		if p.Parent then
			local z = L.ZoneOf(p.Name)
			local c = cols[z]
			if c then
				p.Color = c
				if z == "Glow" or (z == "Pupil" and (phase or 1) >= 3) then
					p.Material = Enum.Material.Neon
				else
					p.Material = Enum.Material.SmoothPlastic
				end
			end
		end
	end
end

return L
