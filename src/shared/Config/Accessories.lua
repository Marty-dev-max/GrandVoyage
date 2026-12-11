-- Accessories (v0.25.32, owner): ONE library of voxel accessory models, shared by players and monsters.
-- A humanoid monster wears these blocks (Config/MonsterLooks); the same id is an item (Config/Items) that drops from it
-- or is sold, and wearing that item puts the very same model on your character (WeaponService -> Modules/Accessory).
--
-- An accessory = a list of blocks { limb, size, offset, color [, material] }:
--   limb   = an R15 part name ("Head" means the voxel head cube),
--   size   = Vector3 multiplied by the limb's size, offset = Vector3 multiplied by the limb's size (from its center;
--            0.5 = that face: +Y up, -Z = the front / face side), so it fits any scaled character.
--   Hands hang down in the rest pose: a held weapon points along -Z (forward) from the hand.
local C = Color3.fromRGB
local V = Vector3.new
local M = Enum.Material

local A = {}

-- ===== worn gear that existed before (moved from WeaponService.OUTFIT) =====
A.Bandana = { { "Head", V(1.32, 0.2, 1.32), V(0, 0.22, 0), C(210, 50, 55) }, { "Head", V(0.26, 0.26, 0.26), V(0, 0.2, 0.7), C(190, 40, 45) }, { "Head", V(0.12, 0.42, 0.08), V(0.1, -0.05, 0.72), C(190, 40, 45) } }
A.SunHat = { { "Head", V(1.9, 0.08, 1.9), V(0, 0.62, 0), C(240, 234, 214) }, { "Head", V(1.05, 0.32, 1.05), V(0, 0.8, 0), C(240, 234, 214) }, { "Head", V(1.08, 0.1, 1.08), V(0, 0.7, 0), C(70, 150, 220) }, { "Head", V(0.2, 0.2, 0.2), V(0.45, 0.74, -0.42), C(255, 120, 170) } }
A.MarineCap = { { "Head", V(1.3, 0.28, 1.3), V(0, 0.68, 0), C(245, 245, 250) }, { "Head", V(1.32, 0.1, 1.32), V(0, 0.58, 0), C(40, 60, 130) }, { "Head", V(0.9, 0.06, 0.45), V(0, 0.56, -0.75), C(40, 60, 130) }, { "Head", V(0.2, 0.14, 0.05), V(0, 0.68, -0.66), C(255, 200, 60) } }
A.ClownNose = { { "Head", V(0.22, 0.22, 0.22), V(0, -0.05, -0.56), C(240, 40, 40) } }
A.SailorVest = { { "UpperTorso", V(0.42, 1.02, 1.08), V(-0.3, 0, 0), C(60, 110, 200) }, { "UpperTorso", V(0.42, 1.02, 1.08), V(0.3, 0, 0), C(60, 110, 200) }, { "UpperTorso", V(1.06, 0.12, 1.1), V(0, 0.46, 0), C(245, 245, 250) } }
A.MarineCoat = { { "UpperTorso", V(1.08, 1.04, 1.1), Vector3.zero, C(240, 240, 245) }, { "UpperTorso", V(0.12, 1.05, 0.06), V(0, 0, -0.54), C(40, 60, 130) }, { "UpperTorso", V(0.3, 0.08, 0.4), V(0.42, 0.52, 0), C(255, 200, 60) }, { "UpperTorso", V(0.3, 0.08, 0.4), V(-0.42, 0.52, 0), C(255, 200, 60) }, { "LowerTorso", V(1.0, 2.6, 0.12), V(0, -0.9, 0.55), C(240, 240, 245) } }
A.CaptainCoat = { { "UpperTorso", V(1.08, 1.04, 1.1), Vector3.zero, C(165, 38, 45) }, { "UpperTorso", V(0.1, 1.05, 0.06), V(-0.12, 0, -0.54), C(255, 200, 60) }, { "UpperTorso", V(0.1, 1.05, 0.06), V(0.12, 0, -0.54), C(255, 200, 60) }, { "UpperTorso", V(0.32, 0.1, 0.42), V(0.42, 0.52, 0), C(255, 200, 60) }, { "UpperTorso", V(0.32, 0.1, 0.42), V(-0.42, 0.52, 0), C(255, 200, 60) }, { "LowerTorso", V(1.0, 2.8, 0.12), V(0, -1.0, 0.55), C(150, 32, 40) } }
A.SharkscaleMail = { { "UpperTorso", V(1.06, 1.03, 1.08), Vector3.zero, C(90, 120, 150) }, { "UpperTorso", V(1.07, 0.1, 1.09), V(0, 0.2, 0), C(60, 85, 110) }, { "UpperTorso", V(1.07, 0.1, 1.09), V(0, -0.15, 0), C(60, 85, 110) }, { "UpperTorso", V(1.07, 0.1, 1.09), V(0, -0.4, 0), C(130, 165, 195) } }
A.CompassCharm = { { "UpperTorso", V(0.22, 0.22, 0.06), V(0.25, 0.15, -0.56), C(255, 200, 60) } }
A.TangerinePin = { { "UpperTorso", V(0.2, 0.2, 0.06), V(-0.28, 0.25, -0.56), C(255, 150, 40) } }
A.SharkToothNecklace = { { "UpperTorso", V(0.1, 0.16, 0.06), V(-0.2, 0.38, -0.56), C(250, 248, 235) }, { "UpperTorso", V(0.1, 0.2, 0.06), V(0, 0.36, -0.56), C(250, 248, 235) }, { "UpperTorso", V(0.1, 0.16, 0.06), V(0.2, 0.38, -0.56), C(250, 248, 235) } }
A.SeastoneBracer = { { "RightLowerArm", V(1.15, 0.45, 1.15), Vector3.zero, C(60, 70, 90) } }
A.SeastoneShackle = { { "RightLowerArm", V(1.18, 0.5, 1.18), Vector3.zero, C(50, 58, 78) }, { "LeftLowerArm", V(1.18, 0.5, 1.18), Vector3.zero, C(50, 58, 78) } }

-- ===== monster accessories (v0.25.32): the signature look of each humanoid monster, wearable as items =====
-- Clown wig: two big puffs over the ears and a tuft on top (Clown Grunt, Circus Acrobat, Captain Confetti)
local function wig(c)
	return {
		{ "Head", V(0.42, 0.55, 0.85), V(-0.66, 0.12, 0.1), c }, { "Head", V(0.42, 0.55, 0.85), V(0.66, 0.12, 0.1), c },
		{ "Head", V(0.3, 0.32, 0.6), V(-0.8, 0.42, 0.12), c:Lerp(Color3.new(1, 1, 1), 0.2) }, { "Head", V(0.3, 0.32, 0.6), V(0.8, 0.42, 0.12), c:Lerp(Color3.new(1, 1, 1), 0.2) },
		{ "Head", V(0.55, 0.28, 0.55), V(0, 0.66, 0.08), c }, { "Head", V(0.3, 0.2, 0.3), V(0.08, 0.86, 0.05), c:Lerp(Color3.new(1, 1, 1), 0.25) },
	}
end
A.ClownWig = wig(C(255, 96, 60))
-- mini boss pieces (v0.25.148)
A.ChiefFurMantle = {
	{ "UpperTorso", V(1.16, 0.3, 1.18), V(0, 0.42, 0), C(96, 72, 52) }, { "UpperTorso", V(0.36, 0.36, 1.22), V(-0.44, 0.38, 0), C(130, 100, 72) },
	{ "UpperTorso", V(0.36, 0.36, 1.22), V(0.44, 0.38, 0), C(130, 100, 72) }, { "UpperTorso", V(0.9, 0.42, 0.16), V(0, 0.3, 0.62), C(84, 62, 44) },
	{ "UpperTorso", V(0.16, 0.16, 0.08), V(0, 0.36, -0.62), C(235, 225, 200) },
}
A.PamperedShades = {
	{ "Head", V(0.36, 0.17, 0.06), V(-0.22, 0.08, -0.57), C(40, 30, 60) }, { "Head", V(0.36, 0.17, 0.06), V(0.22, 0.08, -0.57), C(40, 30, 60) },
	{ "Head", V(0.12, 0.05, 0.05), V(0, 0.13, -0.57), C(255, 205, 70) }, { "Head", V(0.05, 0.06, 0.52), V(-0.51, 0.12, -0.3), C(255, 205, 70) },
	{ "Head", V(0.05, 0.06, 0.52), V(0.51, 0.12, -0.3), C(255, 205, 70) }, { "Head", V(0.1, 0.05, 0.03), V(-0.28, 0.12, -0.61), C(200, 190, 255), M.Neon },
}
-- R5 0.1.28 home-island mini bosses
A.GullFeatherCap = {
	{ "Head", V(1.36, 0.36, 1.36), V(0, 0.74, 0), C(74, 84, 104) }, { "Head", V(1.1, 0.08, 0.62), V(0, 0.56, -0.86), C(56, 64, 80) },
	{ "Head", V(1.4, 0.12, 1.4), V(0, 0.6, 0), C(200, 60, 50) },
	{ "Head", V(0.12, 0.7, 0.24), V(0.6, 1.02, 0.34), C(245, 245, 240) }, { "Head", V(0.12, 0.22, 0.24), V(0.6, 1.47, 0.34), C(110, 116, 128) },
}
A.TinCrown = {
	{ "Head", V(1.3, 0.24, 1.3), V(0, 0.6, 0), C(190, 196, 206), M.Metal },
	{ "Head", V(0.22, 0.24, 0.22), V(-0.54, 0.84, -0.54), C(205, 210, 220), M.Metal }, { "Head", V(0.22, 0.24, 0.22), V(0.54, 0.84, -0.54), C(205, 210, 220), M.Metal },
	{ "Head", V(0.22, 0.24, 0.22), V(-0.54, 0.84, 0.54), C(205, 210, 220), M.Metal }, { "Head", V(0.22, 0.24, 0.22), V(0.54, 0.84, 0.54), C(205, 210, 220), M.Metal },
	{ "Head", V(0.2, 0.34, 0.2), V(0, 0.88, -0.56), C(205, 210, 220), M.Metal }, { "Head", V(0.16, 0.12, 0.06), V(0, 0.6, -0.67), C(210, 40, 50), M.Neon },
}
A.WardenKeyRing = {
	{ "LowerTorso", V(0.1, 0.42, 0.42), V(-0.58, -0.08, 0), C(80, 80, 90), M.Metal }, { "LowerTorso", V(0.12, 0.24, 0.24), V(-0.59, -0.08, 0), C(40, 36, 34) },
	{ "LowerTorso", V(0.08, 0.36, 0.1), V(-0.6, -0.42, -0.12), C(200, 160, 70), M.Metal }, { "LowerTorso", V(0.08, 0.3, 0.1), V(-0.6, -0.4, 0.1), C(180, 140, 60), M.Metal },
	{ "LowerTorso", V(0.08, 0.1, 0.18), V(-0.6, -0.58, -0.08), C(200, 160, 70), M.Metal },
}
-- O6 (0.1.298) Origin chapter 3 keepsakes (Config/OriginChapters)
A.LanternShellNecklace = {
	{ "UpperTorso", V(0.08, 0.08, 0.05), V(-0.24, 0.42, -0.56), C(120, 90, 60) }, { "UpperTorso", V(0.08, 0.08, 0.05), V(0.24, 0.42, -0.56), C(120, 90, 60) },
	{ "UpperTorso", V(0.08, 0.12, 0.05), V(-0.13, 0.3, -0.56), C(120, 90, 60) }, { "UpperTorso", V(0.08, 0.12, 0.05), V(0.13, 0.3, -0.56), C(120, 90, 60) },
	{ "UpperTorso", V(0.24, 0.22, 0.08), V(0, 0.15, -0.58), C(250, 236, 210) }, { "UpperTorso", V(0.12, 0.1, 0.03), V(0, 0.15, -0.63), C(150, 255, 190), M.Neon },
}
A.Branch167Epaulets = {
	{ "UpperTorso", V(0.36, 0.1, 0.5), V(0.42, 0.53, 0), C(255, 205, 70), M.Metal }, { "UpperTorso", V(0.36, 0.1, 0.5), V(-0.42, 0.53, 0), C(255, 205, 70), M.Metal },
	{ "UpperTorso", V(0.06, 0.06, 0.5), V(0.6, 0.5, 0), C(255, 230, 140) }, { "UpperTorso", V(0.06, 0.06, 0.5), V(-0.6, 0.5, 0), C(255, 230, 140) },
	{ "UpperTorso", V(0.14, 0.14, 0.05), V(-0.28, 0.25, -0.56), C(40, 60, 130) },
}
A.BlackLedgerCharm = {
	{ "LowerTorso", V(0.1, 0.46, 0.36), V(0.58, -0.1, 0), C(30, 28, 32) }, { "LowerTorso", V(0.11, 0.48, 0.06), V(0.58, -0.1, -0.16), C(150, 150, 160), M.Metal },
	{ "LowerTorso", V(0.11, 0.06, 0.38), V(0.58, 0.1, 0), C(150, 150, 160), M.Metal }, { "LowerTorso", V(0.04, 0.12, 0.12), V(0.64, -0.08, 0.04), C(200, 40, 40) },
}
A.RumholdEarring = {
	{ "Head", V(0.06, 0.14, 0.06), V(-0.54, -0.12, 0), C(255, 205, 70), M.Metal }, { "Head", V(0.06, 0.18, 0.18), V(-0.54, -0.28, 0), C(255, 205, 70), M.Metal },
	{ "Head", V(0.07, 0.08, 0.08), V(-0.54, -0.28, 0), C(200, 40, 40), M.Neon },
}
A.QuillfeatherPin = {
	{ "UpperTorso", V(0.12, 0.12, 0.05), V(0.28, 0.3, -0.56), C(255, 205, 70), M.Metal },
	{ "UpperTorso", V(0.08, 0.5, 0.05), V(0.36, 0.52, -0.57), C(240, 236, 225) }, { "UpperTorso", V(0.12, 0.3, 0.04), V(0.4, 0.62, -0.58), C(90, 170, 120) },
}
A.DustGoggles = {
	{ "Head", V(1.3, 0.14, 1.3), V(0, 0.42, 0), C(92, 64, 40) },
	{ "Head", V(0.4, 0.32, 0.12), V(-0.23, 0.44, -0.62), C(70, 60, 50), M.Metal }, { "Head", V(0.4, 0.32, 0.12), V(0.23, 0.44, -0.62), C(70, 60, 50), M.Metal },
	{ "Head", V(0.28, 0.2, 0.06), V(-0.23, 0.44, -0.69), C(240, 180, 70), M.Glass }, { "Head", V(0.28, 0.2, 0.06), V(0.23, 0.44, -0.69), C(240, 180, 70), M.Glass },
}
A.TamerWhip = {
	{ "LowerTorso", V(0.12, 0.56, 0.56), V(0.58, -0.12, 0), C(110, 70, 40) }, { "LowerTorso", V(0.14, 0.32, 0.32), V(0.59, -0.12, 0), C(70, 44, 26) },
	{ "LowerTorso", V(0.1, 0.62, 0.12), V(0.6, -0.5, -0.24), C(150, 110, 70) }, { "LowerTorso", V(0.13, 0.08, 0.14), V(0.6, -0.2, -0.24), C(255, 205, 70) },
}
A.ConfettiWig = wig(C(150, 70, 230)) -- Captain Confetti's purple wig
A.CatEars = {
	{ "Head", V(0.3, 0.34, 0.18), V(-0.32, 0.66, 0.06), C(40, 34, 48) }, { "Head", V(0.3, 0.34, 0.18), V(0.32, 0.66, 0.06), C(40, 34, 48) },
	{ "Head", V(0.14, 0.18, 0.05), V(-0.32, 0.64, -0.04), C(240, 150, 175) }, { "Head", V(0.14, 0.18, 0.05), V(0.32, 0.64, -0.04), C(240, 150, 175) },
}
A.IronHelmet = {
	{ "Head", V(1.14, 0.44, 1.14), V(0, 0.44, 0), C(150, 150, 162), M.Metal }, { "Head", V(1.18, 0.12, 1.18), V(0, 0.26, 0), C(100, 100, 112), M.Metal },
	{ "Head", V(0.12, 0.46, 0.08), V(0, 0.08, -0.58), C(120, 120, 132), M.Metal }, { "Head", V(0.16, 0.22, 0.16), V(0, 0.74, 0), C(200, 60, 60) },
}
A.HypnoGoggles = {
	{ "Head", V(1.1, 0.14, 1.1), V(0, 0.12, 0), C(40, 30, 50) },
	{ "Head", V(0.36, 0.36, 0.08), V(-0.24, 0.1, -0.56), C(200, 110, 240), M.Neon }, { "Head", V(0.36, 0.36, 0.08), V(0.24, 0.1, -0.56), C(200, 110, 240), M.Neon },
	{ "Head", V(0.16, 0.16, 0.05), V(-0.24, 0.1, -0.61), C(250, 245, 255) }, { "Head", V(0.16, 0.16, 0.05), V(0.24, 0.1, -0.61), C(250, 245, 255) },
}
A.GlowVisor = { { "Head", V(0.94, 0.14, 0.07), V(0, 0.12, -0.56), C(255, 210, 60), M.Neon }, { "Head", V(1.1, 0.1, 1.1), V(0, 0.22, 0), C(30, 24, 40) } }
A.RingmasterHat = {
	{ "Head", V(1.45, 0.08, 1.45), V(0, 0.56, 0), C(30, 24, 34) }, { "Head", V(0.92, 0.8, 0.92), V(0, 0.98, 0), C(30, 24, 34) },
	{ "Head", V(0.95, 0.15, 0.95), V(0, 0.66, 0), C(220, 40, 60) }, { "Head", V(0.2, 0.2, 0.05), V(0.3, 0.68, -0.48), C(255, 200, 60), M.Neon },
}
A.AdmiralCrown = {
	{ "Head", V(1.14, 0.38, 1.14), V(0, 0.42, 0), C(200, 170, 70), M.Metal }, { "Head", V(1.02, 0.22, 1.02), V(0, 0.7, 0), C(255, 205, 70) },
	{ "Head", V(0.16, 0.24, 0.16), V(-0.42, 0.9, -0.42), C(255, 205, 70) }, { "Head", V(0.16, 0.24, 0.16), V(0.42, 0.9, -0.42), C(255, 205, 70) },
	{ "Head", V(0.16, 0.24, 0.16), V(-0.42, 0.9, 0.42), C(255, 205, 70) }, { "Head", V(0.16, 0.24, 0.16), V(0.42, 0.9, 0.42), C(255, 205, 70) },
	{ "Head", V(0.18, 0.18, 0.06), V(0, 0.7, -0.53), C(220, 40, 60), M.Neon },
}
-- beards: chin block + sideburns (a few hair colors)
local function beard(c)
	return { { "Head", V(0.86, 0.32, 0.3), V(0, -0.42, -0.42), c }, { "Head", V(0.18, 0.4, 0.62), V(-0.46, -0.18, -0.2), c }, { "Head", V(0.18, 0.4, 0.62), V(0.46, -0.18, -0.2), c }, { "Head", V(0.5, 0.12, 0.1), V(0, -0.12, -0.54), c:Lerp(Color3.new(0, 0, 0), 0.15) } }
end
A.BeardBrown = beard(C(110, 76, 48))
A.BeardDark = beard(C(60, 42, 30))
A.BeardGrey = beard(C(200, 200, 210))
-- capes: a panel down the back from the shoulders to the knees, gold clasps
local function cape(c)
	return {
		{ "UpperTorso", V(1.04, 1.05, 0.12), V(0, -0.02, 0.58), c }, { "LowerTorso", V(1.04, 5.4, 0.12), V(0, -2.75, 0.64), c:Lerp(Color3.new(0, 0, 0), 0.12) },
		{ "UpperTorso", V(1.06, 0.12, 1.12), V(0, 0.48, 0), c:Lerp(Color3.new(1, 1, 1), 0.15) },
		{ "UpperTorso", V(0.14, 0.14, 0.06), V(-0.3, 0.38, -0.56), C(255, 205, 70) }, { "UpperTorso", V(0.14, 0.14, 0.06), V(0.3, 0.38, -0.56), C(255, 205, 70) },
	}
end
A.CapeNavy = cape(C(40, 70, 150))
A.CapePurple = cape(C(120, 40, 200))
A.CapeShadow = cape(C(30, 24, 40))
A.CapeCrimson = cape(C(150, 30, 40))
A.CapeSlate = cape(C(90, 90, 110))
A.CapeGold = cape(C(240, 190, 60))

-- ===== R4 boss gear sets (0.1.52-remake, Config/GearSets): the new pieces =====
local ZERO = Vector3.zero
local function vest(c, trim, band)
	return {
		{ "UpperTorso", V(1.07, 1.03, 1.09), ZERO, c }, { "UpperTorso", V(1.08, 0.12, 1.1), V(0, 0.46, 0), trim },
		{ "UpperTorso", V(1.08, 0.1, 1.1), V(0, -0.44, 0), band or trim }, { "UpperTorso", V(0.14, 0.9, 0.06), V(0, 0, -0.55), trim },
	}
end
local function coat(c, trim, tail)
	return {
		{ "UpperTorso", V(1.08, 1.04, 1.1), ZERO, c }, { "UpperTorso", V(0.1, 1.05, 0.06), V(-0.12, 0, -0.54), trim },
		{ "UpperTorso", V(0.1, 1.05, 0.06), V(0.12, 0, -0.54), trim }, { "UpperTorso", V(0.32, 0.1, 0.42), V(0.42, 0.52, 0), trim },
		{ "UpperTorso", V(0.32, 0.1, 0.42), V(-0.42, 0.52, 0), trim }, { "LowerTorso", V(1.0, 2.6, 0.12), V(0, -0.9, 0.55), tail or c },
	}
end
local function plus(list, more)
	for _, b in ipairs(more) do
		table.insert(list, b)
	end
	return list
end
-- Ragmaw (Bandit Chief, 0.1.71): a studded fur cap with a bone through the top knot, a patched hide jerkin with a belt
local HIDE, HIDE_D, FUR = C(120, 86, 58), C(84, 58, 40), C(150, 118, 86)
A.RagmawWarCap = {
	{ "Head", V(1.34, 0.34, 1.34), V(0, 0.62, 0), FUR }, { "Head", V(1.38, 0.12, 1.38), V(0, 0.46, 0), HIDE_D },
	{ "Head", V(0.12, 0.12, 0.05), V(-0.36, 0.46, -0.7), C(200, 200, 205), M.Metal }, { "Head", V(0.12, 0.12, 0.05), V(0.36, 0.46, -0.7), C(200, 200, 205), M.Metal },
	{ "Head", V(0.34, 0.3, 0.34), V(0, 0.9, 0.1), HIDE }, { "Head", V(0.9, 0.12, 0.12), V(0, 0.92, 0.1), C(240, 232, 210) },
}
A.BanditHideJerkin = plus(vest(HIDE, FUR, HIDE_D), {
	{ "UpperTorso", V(0.3, 0.26, 0.05), V(0.26, 0.12, -0.56), HIDE_D }, { "UpperTorso", V(0.22, 0.22, 0.05), V(-0.3, -0.18, -0.56), FUR },
	{ "UpperTorso", V(0.16, 0.12, 0.06), V(0, -0.44, -0.57), C(190, 160, 80), M.Metal },
})
local TEAL, TEAL_D, FIN = C(60, 160, 150), C(36, 110, 104), C(140, 230, 210)
-- Tidecaller (Bay Serpent): a scaled serpent hood with a fin crest and glowing eyes, a scale vest, a fang on a cord
A.SerpentHood = {
	{ "Head", V(1.3, 0.5, 1.32), V(0, 0.5, 0.04), TEAL }, { "Head", V(0.14, 0.7, 1.1), V(-0.66, 0.05, 0.08), TEAL_D },
	{ "Head", V(0.14, 0.7, 1.1), V(0.66, 0.05, 0.08), TEAL_D }, { "Head", V(0.12, 0.5, 0.9), V(0, 0.86, 0.15), FIN },
	{ "Head", V(1.3, 0.12, 0.2), V(0, 0.36, -0.6), TEAL_D }, { "Head", V(0.12, 0.1, 0.05), V(-0.3, 0.62, -0.67), C(255, 230, 90), M.Neon },
	{ "Head", V(0.12, 0.1, 0.05), V(0.3, 0.62, -0.67), C(255, 230, 90), M.Neon },
}
A.SerpentVest = plus(vest(TEAL, FIN, TEAL_D), {
	{ "UpperTorso", V(0.2, 0.14, 0.05), V(-0.3, 0.2, -0.56), TEAL_D }, { "UpperTorso", V(0.2, 0.14, 0.05), V(0.3, 0.2, -0.56), TEAL_D },
	{ "UpperTorso", V(0.2, 0.14, 0.05), V(-0.3, -0.15, -0.56), TEAL_D }, { "UpperTorso", V(0.2, 0.14, 0.05), V(0.3, -0.15, -0.56), TEAL_D },
})
A.SerpentFangCharm = {
	{ "UpperTorso", V(0.7, 0.06, 0.06), V(0, 0.42, -0.56), C(70, 50, 36) }, { "UpperTorso", V(0.16, 0.34, 0.08), V(0, 0.2, -0.57), C(250, 246, 230) },
	{ "UpperTorso", V(0.12, 0.12, 0.08), V(0, 0.4, -0.58), TEAL, M.Neon },
}
-- Big Top (Captain Confetti): a purple show jacket with gold trim and confetti dots
A.ConfettiJacket = plus(coat(C(130, 50, 210), C(255, 205, 70), C(110, 40, 180)), {
	{ "UpperTorso", V(0.14, 0.14, 0.05), V(-0.32, 0.15, -0.56), C(255, 230, 80) }, { "UpperTorso", V(0.14, 0.14, 0.05), V(0.33, -0.2, -0.56), C(90, 220, 240) },
	{ "UpperTorso", V(0.14, 0.14, 0.05), V(-0.28, -0.3, -0.56), C(255, 110, 170) }, { "UpperTorso", V(0.14, 0.14, 0.05), V(0.3, 0.3, -0.56), C(120, 240, 120) },
})
-- Nightstalker (Silent Claw): a dark garb with a red sash across the chest
A.StalkerGarb = plus(vest(C(36, 30, 46), C(70, 60, 90), C(24, 20, 32)), {
	{ "UpperTorso", V(0.32, 0.14, 0.06), V(-0.32, 0.3, -0.57), C(190, 40, 50) }, { "UpperTorso", V(0.32, 0.14, 0.06), V(0, 0.08, -0.57), C(190, 40, 50) },
	{ "UpperTorso", V(0.32, 0.14, 0.06), V(0.32, -0.14, -0.57), C(190, 40, 50) },
})
-- Sawtooth (boss Sawtooth): a blue steel helm with a saw fin on top and a row of teeth at the brow
local SAW = C(70, 100, 170)
A.SawfinHelm = {
	{ "Head", V(1.16, 0.46, 1.16), V(0, 0.44, 0), SAW, M.Metal }, { "Head", V(1.2, 0.1, 1.2), V(0, 0.24, 0), C(50, 70, 120), M.Metal },
	{ "Head", V(0.12, 0.3, 0.3), V(0, 0.8, -0.3), C(190, 200, 220), M.Metal }, { "Head", V(0.12, 0.42, 0.3), V(0, 0.86, 0), C(190, 200, 220), M.Metal },
	{ "Head", V(0.12, 0.34, 0.3), V(0, 0.82, 0.3), C(190, 200, 220), M.Metal }, { "Head", V(0.9, 0.1, 0.06), V(0, 0.16, -0.6), C(245, 242, 230) },
}
-- Mistborne (Mist Commodore): a slate tricorn with a silver edge and a white plume, a pale greatcoat
local SLATE = C(80, 86, 104)
A.MistTricorn = {
	{ "Head", V(1.7, 0.1, 1.5), V(0, 0.6, 0.05), SLATE }, { "Head", V(1.0, 0.36, 1.0), V(0, 0.82, 0.05), SLATE },
	{ "Head", V(0.12, 0.3, 1.2), V(-0.86, 0.72, 0.05), SLATE }, { "Head", V(0.12, 0.3, 1.2), V(0.86, 0.72, 0.05), SLATE },
	{ "Head", V(1.4, 0.3, 0.12), V(0, 0.72, 0.76), SLATE }, { "Head", V(1.72, 0.06, 1.52), V(0, 0.66, 0.05), C(210, 215, 230), M.Metal },
	{ "Head", V(0.12, 0.5, 0.5), V(0.4, 1.06, 0.1), C(250, 250, 252) },
}
A.MistGreatcoat = plus(coat(C(225, 228, 238), C(110, 120, 150), C(200, 205, 220)), {
	{ "UpperTorso", V(0.1, 0.1, 0.05), V(-0.26, 0.2, -0.56), C(200, 205, 220), M.Metal }, { "UpperTorso", V(0.1, 0.1, 0.05), V(0.26, 0.2, -0.56), C(200, 205, 220), M.Metal },
	{ "UpperTorso", V(0.1, 0.1, 0.05), V(-0.26, -0.15, -0.56), C(200, 205, 220), M.Metal }, { "UpperTorso", V(0.1, 0.1, 0.05), V(0.26, -0.15, -0.56), C(200, 205, 220), M.Metal },
})

-- ===== weapons in hand (monsters only for now; players draw their own weapons) =====
local STEEL, WOOD, DARK, GOLD = C(200, 206, 218), C(120, 82, 50), C(50, 52, 60), C(255, 200, 60)
A.HeldClub = { { "RightHand", V(0.3, 0.9, 2.4), V(0, 0, -1.2), WOOD }, { "RightHand", V(0.6, 2.2, 1.1), V(0, 0, -2.7), WOOD:Lerp(Color3.new(0, 0, 0), 0.15) } }
A.HeldCutlass = { { "RightHand", V(0.6, 1.1, 0.14), V(0, 0, -0.32), GOLD }, { "RightHand", V(0.14, 0.6, 3.4), V(0, 0, -2.05), STEEL, M.Metal }, { "RightHand", V(0.16, 0.9, 0.5), V(0, -0.3, -3.6), STEEL, M.Metal } }
-- 0.1.185 (owner, reference pictures of a navy flintlock): a long full-stock flintlock musket. Red-brown stock with a
-- brass butt plate, the iron barrel on top running past the wood, three steel bands, a ramrod underneath, the lock
-- (plate, cock, frizzen, brass pan) on the right just ahead of the hand, a brass trigger guard. Written in studs for an
-- R15 hand of (1, 0.3, 1) (y is divided by the hand's 0.3 below). The hand grips the wrist of the stock: the barrel
-- runs through the hand centre along -Z, the butt sticks out behind it. The musket's muzzle is the block farthest
-- along -Z (RangeService looks it up that way). Held by the rifle monsters and the Firing Drill musket; their clips
-- (Rifle_* in Config/AnimClips) turn the hand so the barrel lies level when aiming.
local RWOOD, RWOOD_D, IRON, BRASS = C(122, 66, 38), C(92, 50, 30), C(62, 64, 72), C(214, 170, 74)
local function gun(sx, sy, sz, px, py, pz, color, mat)
	return { "RightHand", V(sx, sy / 0.3, sz), V(px, py / 0.3, pz), color, mat }
end
A.HeldRifle = {
	gun(0.3, 0.58, 0.8, 0, -0.18, 0.9, RWOOD_D), -- butt
	gun(0.32, 0.6, 0.06, 0, -0.18, 1.32, BRASS, M.Metal), -- butt plate
	gun(0.24, 0.12, 0.5, 0, 0.06, 0.66, RWOOD), -- comb
	gun(0.24, 0.26, 1.0, 0, -0.03, 0, RWOOD), -- wrist (in the hand)
	gun(0.28, 0.24, 2.4, 0, 0.02, -1.7, RWOOD), -- forestock
	gun(0.15, 0.15, 3.6, 0, 0.17, -1.4, IRON, M.Metal), -- barrel
	gun(0.31, 0.37, 0.07, 0, 0.07, -1.3, STEEL, M.Metal), -- bands
	gun(0.31, 0.37, 0.07, 0, 0.07, -2.1, STEEL, M.Metal),
	gun(0.31, 0.37, 0.07, 0, 0.07, -2.85, STEEL, M.Metal),
	gun(0.05, 0.05, 2.3, 0, -0.14, -1.9, STEEL, M.Metal), -- ramrod
	gun(0.04, 0.15, 0.42, 0.15, 0.06, -0.72, STEEL, M.Metal), -- lock plate
	gun(0.05, 0.2, 0.08, 0.16, 0.2, -0.55, IRON, M.Metal), -- cock
	gun(0.05, 0.15, 0.06, 0.16, 0.19, -0.88, IRON, M.Metal), -- frizzen
	gun(0.06, 0.04, 0.1, 0.15, 0.13, -0.8, BRASS, M.Metal), -- pan
	gun(0.07, 0.05, 0.4, 0, -0.2, -0.5, BRASS, M.Metal), -- trigger guard
	gun(0.04, 0.06, 0.06, 0, 0.27, -3.1, BRASS, M.Metal), -- front sight
	gun(0.19, 0.19, 0.1, 0, 0.17, -3.24, DARK, M.Metal), -- muzzle
}
A.HeldPistol = { { "RightHand", V(0.24, 0.9, 1.3), V(0, 0.5, -0.7), DARK, M.Metal }, { "RightHand", V(0.3, 1.4, 0.4), V(0, -0.1, -0.05), WOOD } }
local function claws(hand)
	return { { hand, V(0.08, 0.5, 0.9), V(-0.3, -0.2, -0.85), STEEL, M.Metal }, { hand, V(0.08, 0.5, 1.05), V(0, -0.2, -0.95), STEEL, M.Metal }, { hand, V(0.08, 0.5, 0.9), V(0.3, -0.2, -0.85), STEEL, M.Metal } }
end
A.HeldClaws = claws("RightHand")
for _, b in ipairs(claws("LeftHand")) do
	table.insert(A.HeldClaws, b)
end
A.HeldBattleAxe = { { "RightHand", V(0.26, 0.9, 3.6), V(0, 0, -1.6), WOOD }, { "RightHand", V(0.2, 5.4, 1.6), V(0, 1.6, -3.1), STEEL, M.Metal }, { "RightHand", V(0.22, 5.6, 0.2), V(0, 1.6, -3.95), C(240, 244, 250), M.Metal } }
-- Depths Warden's trident (shaft along -Z, crossbar + three prongs)
local TIDE = C(90, 200, 200)
A.HeldTrident = { { "RightHand", V(0.2, 0.7, 6.2), V(0, 0, -1.6), C(60, 90, 110), M.Metal }, { "RightHand", V(1.3, 0.7, 0.22), V(0, 0, -4.7), TIDE, M.Metal },
	{ "RightHand", V(0.18, 0.7, 1.2), V(-0.55, 0, -5.35), TIDE, M.Metal }, { "RightHand", V(0.2, 0.7, 1.5), V(0, 0, -5.5), TIDE, M.Metal }, { "RightHand", V(0.18, 0.7, 1.2), V(0.55, 0, -5.35), TIDE, M.Metal } }

-- 0.1.88 (owner): boss signature pieces
-- Iron Armada: gilded plate, big pauldrons, a dark ridge down the breastplate, rivets, plated upper arms
local GILT, GILT_D = C(230, 190, 70), C(150, 112, 40)
A.ArmadaPlate = {
	{ "UpperTorso", V(1.1, 1.06, 1.12), Vector3.zero, GILT, M.Metal }, { "UpperTorso", V(0.14, 0.92, 0.06), V(0, 0, -0.57), GILT_D, M.Metal },
	{ "UpperTorso", V(0.5, 0.24, 0.64), V(-0.62, 0.5, 0), GILT, M.Metal }, { "UpperTorso", V(0.5, 0.24, 0.64), V(0.62, 0.5, 0), GILT, M.Metal },
	{ "UpperTorso", V(0.52, 0.08, 0.66), V(-0.62, 0.38, 0), GILT_D, M.Metal }, { "UpperTorso", V(0.52, 0.08, 0.66), V(0.62, 0.38, 0), GILT_D, M.Metal },
	{ "UpperTorso", V(0.1, 0.1, 0.06), V(-0.3, 0.3, -0.58), C(90, 80, 70) }, { "UpperTorso", V(0.1, 0.1, 0.06), V(0.3, 0.3, -0.58), C(90, 80, 70) },
	{ "UpperTorso", V(0.1, 0.1, 0.06), V(-0.3, -0.25, -0.58), C(90, 80, 70) }, { "UpperTorso", V(0.1, 0.1, 0.06), V(0.3, -0.25, -0.58), C(90, 80, 70) },
	{ "LeftUpperArm", V(1.15, 0.55, 1.15), V(0, 0.15, 0), GILT, M.Metal }, { "RightUpperArm", V(1.15, 0.55, 1.15), V(0, 0.15, 0), GILT, M.Metal },
	{ "LowerTorso", V(1.08, 0.5, 1.1), V(0, 0.1, 0), GILT_D, M.Metal },
}
-- Silent Claw: round thin frames (octagon rings) with clear glass lenses that catch the light (Accessory: Glass =
-- see-through + reflective), sitting on the face picture's eye line, a bridge and arms back to the ears
local FRAME, LENS = C(40, 34, 30), C(225, 240, 250)
local function lensRing(x, y)
	local r, t, list = 0.15, 0.035, {}
	local function b(sx, sy, ox, oy, c, m)
		table.insert(list, { "Head", V(sx, sy, c == LENS and 0.03 or 0.04), V(x + ox, y + oy, c == LENS and -0.515 or -0.525), c, m })
	end
	b(0.16, t, 0, r, FRAME)
	b(0.16, t, 0, -r, FRAME)
	b(t, 0.16, -r, 0, FRAME)
	b(t, 0.16, r, 0, FRAME)
	for _, d in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
		b(0.06, 0.06, d[1] * 0.104, d[2] * 0.104, FRAME)
	end
	b(0.27, 0.18, 0, 0, LENS, M.Glass)
	b(0.18, 0.27, 0, 0, LENS, M.Glass)
	-- 0.1.92: a small white glint in the upper corner (the light catching the lens, the eye stays visible)
	table.insert(list, { "Head", V(0.04, 0.04, 0.02), V(x - 0.07, y + 0.07, -0.53), C(255, 255, 255), M.Neon })
	return list
end
A.HushglassSpecs = plus(plus(lensRing(-0.22, 0.02), lensRing(0.22, 0.02)), {
	{ "Head", V(0.12, 0.035, 0.04), V(0, 0.06, -0.525), FRAME },
	{ "Head", V(0.04, 0.035, 0.6), V(-0.51, 0.06, -0.25), FRAME }, { "Head", V(0.04, 0.035, 0.6), V(0.51, 0.06, -0.25), FRAME },
})
-- 0.1.92 Agile: a braided purple band round the right ankle with three gold bells
A.TumblerAnklet = {
	{ "RightLowerLeg", V(1.08, 0.16, 1.08), V(0, -0.45, 0), C(120, 60, 170), M.Fabric }, { "RightLowerLeg", V(1.1, 0.05, 1.1), V(0, -0.38, 0), C(240, 200, 80), M.Metal },
	{ "RightLowerLeg", V(0.14, 0.14, 0.14), V(-0.25, -0.58, -0.56), C(250, 205, 70), M.Metal }, { "RightLowerLeg", V(0.14, 0.14, 0.14), V(0.2, -0.58, -0.56), C(250, 205, 70), M.Metal },
	{ "RightLowerLeg", V(0.14, 0.14, 0.14), V(0.56, -0.58, 0), C(250, 205, 70), M.Metal },
}
-- 0.1.92 Heavy: a thick iron band on the right forearm, an anchor link hanging from it
A.AnchorBangle = {
	{ "RightLowerArm", V(1.12, 0.3, 1.12), V(0, -0.15, 0), C(70, 74, 82), M.Metal }, { "RightLowerArm", V(1.14, 0.06, 1.14), V(0, -0.02, 0), C(150, 110, 60), M.Metal },
	{ "RightLowerArm", V(0.08, 0.3, 0.2), V(0.6, -0.4, 0), C(70, 74, 82), M.Metal }, { "RightLowerArm", V(0.08, 0.08, 0.36), V(0.6, -0.58, 0), C(70, 74, 82), M.Metal },
}
-- the stopped pocket watch: gold case on the belt, white face with its two hands, a chain to the waist
A.StillhandWatch = {
	{ "LowerTorso", V(0.26, 0.26, 0.06), V(-0.3, 0.05, -0.56), C(235, 195, 80), M.Metal }, { "LowerTorso", V(0.18, 0.18, 0.07), V(-0.3, 0.05, -0.565), C(248, 244, 230) },
	{ "LowerTorso", V(0.025, 0.09, 0.08), V(-0.3, 0.08, -0.57), C(30, 26, 36) }, { "LowerTorso", V(0.07, 0.025, 0.08), V(-0.27, 0.05, -0.57), C(30, 26, 36) },
	{ "LowerTorso", V(0.08, 0.06, 0.06), V(-0.3, 0.21, -0.56), C(235, 195, 80), M.Metal }, { "LowerTorso", V(0.34, 0.03, 0.04), V(-0.1, 0.28, -0.56), C(220, 180, 70), M.Metal },
}

-- ===== 0.1.372 story names (owner 11 Dec 2026): boss looks toward the source characters (Config/StoryNames S.Looks) =====
local SN_STEEL, SN_EDGE, SN_IRON = C(200, 206, 218), C(240, 244, 250), C(70, 74, 84)
-- Axe-Arm Captain: a steel plate over the lower jaw, riveted, strapped to the ears
A.JawPlate = {
	{ "Head", V(0.86, 0.3, 0.1), V(0, -0.3, -0.53), SN_STEEL, M.Metal }, { "Head", V(0.88, 0.05, 0.11), V(0, -0.16, -0.535), SN_IRON, M.Metal },
	{ "Head", V(0.07, 0.07, 0.04), V(-0.32, -0.3, -0.585), SN_IRON, M.Metal }, { "Head", V(0.07, 0.07, 0.04), V(0.32, -0.3, -0.585), SN_IRON, M.Metal },
	{ "Head", V(0.06, 0.12, 0.5), V(-0.48, -0.25, -0.28), SN_IRON, M.Metal }, { "Head", V(0.06, 0.12, 0.5), V(0.48, -0.25, -0.28), SN_IRON, M.Metal },
}
-- the axe IS the right hand: an iron socket over the fist, a short neck, a broad blade
A.HeldAxeHand = {
	{ "RightHand", V(1.35, 1.35, 1.35), Vector3.zero, SN_IRON, M.Metal }, { "RightHand", V(0.5, 0.7, 1.7), V(0, 0, -1.3), SN_IRON, M.Metal },
	{ "RightHand", V(0.22, 5.0, 2.3), V(0, 0.5, -2.9), SN_STEEL, M.Metal }, { "RightHand", V(0.24, 5.2, 0.22), V(0, 0.5, -4.1), SN_EDGE, M.Metal },
}
-- Captain Confetti: a big round nose, a red captain hat with a white skull + crossbones
A.BigClownNose = { { "Head", V(0.34, 0.32, 0.3), V(0, -0.06, -0.64), C(235, 35, 40) }, { "Head", V(0.08, 0.06, 0.03), V(-0.07, 0.02, -0.795), C(255, 170, 170) } }
A.SkullCaptainHat = {
	{ "Head", V(1.5, 0.1, 1.45), V(0, 0.6, 0), C(150, 30, 40) }, { "Head", V(1.12, 0.48, 1.08), V(0, 0.86, 0), C(175, 36, 46) },
	{ "Head", V(1.14, 0.09, 1.1), V(0, 0.68, 0), C(255, 200, 60) },
	{ "Head", V(0.28, 0.22, 0.04), V(0, 0.92, -0.56), C(250, 250, 245) }, { "Head", V(0.06, 0.06, 0.03), V(-0.06, 0.93, -0.585), C(30, 26, 34) },
	{ "Head", V(0.06, 0.06, 0.03), V(0.06, 0.93, -0.585), C(30, 26, 34) }, { "Head", V(0.5, 0.06, 0.03), V(0, 0.8, -0.575), C(250, 250, 245) },
}
-- Hawk Eye (secret duel boss) drop: a wide black cavalier hat, brim turned up at the sides, white plume at the back-left
A.HawkPlumedHat = {
	{ "Head", V(2.1, 0.08, 1.85), V(0, 0.6, 0.02), C(22, 20, 26) }, { "Head", V(0.32, 0.08, 1.7), V(-1.12, 0.7, 0.02), C(22, 20, 26) },
	{ "Head", V(0.32, 0.08, 1.7), V(1.12, 0.7, 0.02), C(22, 20, 26) }, { "Head", V(1.1, 0.5, 1.08), V(0, 0.88, 0.03), C(22, 20, 26) },
	{ "Head", V(1.12, 0.1, 1.1), V(0, 0.7, 0.03), C(52, 46, 54) },
	{ "Head", V(0.2, 0.46, 0.24), V(-0.5, 0.98, 0.2), C(246, 244, 238) }, { "Head", V(0.2, 0.26, 0.42), V(-0.56, 1.22, 0.48), C(246, 244, 238) },
	{ "Head", V(0.16, 0.2, 0.34), V(-0.44, 1.24, 0.82), C(220, 216, 210) },
}
-- a throwing knife in each hand
A.HeldKnives = {
	{ "RightHand", V(0.22, 0.3, 0.6), Vector3.zero, C(60, 40, 30) }, { "RightHand", V(0.09, 0.3, 1.7), V(0, 0, -1.1), SN_STEEL, M.Metal },
	{ "LeftHand", V(0.22, 0.3, 0.6), Vector3.zero, C(60, 40, 30) }, { "LeftHand", V(0.09, 0.3, 1.7), V(0, 0, -1.1), SN_STEEL, M.Metal },
}
-- Captain Kurou: five long cat-claw blades on each hand
A.HeldLongClaws = {}
for _, hand in ipairs({ "RightHand", "LeftHand" }) do
	table.insert(A.HeldLongClaws, { hand, V(1.1, 0.5, 0.5), V(0, -0.1, -0.3), C(40, 36, 44), M.Metal })
	for i = -2, 2 do
		table.insert(A.HeldLongClaws, { hand, V(0.07, 0.36, 2.6), V(i * 0.2, -0.2, -1.8 + math.abs(i) * 0.15), SN_STEEL, M.Metal })
	end
end
-- Don Kriex: a giant lance (gold guard, stepped steel cone)
A.HeldGreatLance = {
	{ "RightHand", V(0.42, 0.42, 7.2), V(0, 0, -1.8), C(60, 50, 40), M.Metal }, { "RightHand", V(1.9, 1.9, 0.3), V(0, 0, -5.4), C(230, 190, 70), M.Metal },
	{ "RightHand", V(1.3, 1.3, 1.0), V(0, 0, -6.1), SN_STEEL, M.Metal }, { "RightHand", V(0.85, 0.85, 1.0), V(0, 0, -7.1), SN_STEEL, M.Metal },
	{ "RightHand", V(0.42, 0.42, 1.0), V(0, 0, -8.1), SN_EDGE, M.Metal },
}
-- Sawtooth: a long serrated saw nose
A.SawNose = { { "Head", V(0.22, 0.18, 1.5), V(0, -0.04, -1.25), C(90, 130, 180) } }
for k = 0, 4 do
	table.insert(A.SawNose, { "Head", V(0.08, 0.1, 0.1), V(-0.15, -0.04, -0.75 - k * 0.24), C(240, 240, 235) })
	table.insert(A.SawNose, { "Head", V(0.08, 0.1, 0.1), V(0.15, -0.04, -0.75 - k * 0.24), C(240, 240, 235) })
end
-- a long saw-sword (the Kiribachi look): a broad bar with big teeth along the top
A.HeldSawSword = { { "RightHand", V(0.26, 0.32, 1.1), V(0, 0, 0.1), C(50, 40, 34) }, { "RightHand", V(0.16, 1.1, 5.2), V(0, 0.25, -3.1), SN_STEEL, M.Metal } }
for k = 0, 6 do
	table.insert(A.HeldSawSword, { "RightHand", V(0.13, 0.4, 0.36), V(0, 0.95, -1.0 - k * 0.68), SN_EDGE, M.Metal })
end
-- Commodore Smokar: two cigars, a fur collar, a long jitte
A.TwinCigars = {
	{ "Head", V(0.08, 0.08, 0.46), V(-0.13, -0.3, -0.7), C(110, 70, 40) }, { "Head", V(0.08, 0.08, 0.46), V(0.13, -0.3, -0.7), C(110, 70, 40) },
	{ "Head", V(0.09, 0.09, 0.06), V(-0.13, -0.3, -0.95), C(255, 120, 40), M.Neon }, { "Head", V(0.09, 0.09, 0.06), V(0.13, -0.3, -0.95), C(255, 120, 40), M.Neon },
}
A.FurCollar = { { "UpperTorso", V(1.2, 0.26, 1.2), V(0, 0.5, 0), C(236, 230, 214), M.Fabric }, { "LowerTorso", V(1.16, 0.2, 1.16), V(0, -0.45, 0), C(236, 230, 214), M.Fabric } }
A.HeldLongJitte = {
	{ "RightHand", V(0.42, 0.42, 1.2), V(0, 0, 0.2), C(40, 36, 30) }, { "RightHand", V(0.34, 0.34, 5.4), V(0, 0, -3.0), C(60, 66, 76), M.Metal },
	{ "RightHand", V(0.2, 0.2, 1.3), V(0.38, 0, -1.4), C(60, 66, 76), M.Metal }, { "RightHand", V(0.2, 0.2, 0.2), V(0.25, 0, -0.85), C(60, 66, 76), M.Metal },
	{ "RightHand", V(0.46, 0.46, 0.7), V(0, 0, -5.9), C(40, 60, 70), M.Metal },
}

-- Ragmaw: a long brown travel cloak
A.CapeBrown = cape(C(96, 64, 40))
-- Bristle: hair tied up into two round bear ears
A.BearEarHair = {
	{ "Head", V(0.42, 0.4, 0.26), V(-0.4, 0.98, 0), C(240, 238, 230) }, { "Head", V(0.42, 0.4, 0.26), V(0.4, 0.98, 0), C(240, 238, 230) },
	{ "Head", V(0.2, 0.2, 0.04), V(-0.4, 0.96, -0.14), C(200, 170, 150) }, { "Head", V(0.2, 0.2, 0.04), V(0.4, 0.96, -0.14), C(200, 170, 150) },
}
-- Circus Ringmaster (the acrobat swordsman): a long scarf, one tail flying back
A.LongScarf = {
	{ "UpperTorso", V(1.24, 0.3, 1.24), V(0, 0.46, 0), C(230, 200, 60), M.Fabric },
	{ "UpperTorso", V(0.3, 0.16, 1.6), V(0.25, 0.42, 0.9), C(230, 200, 60), M.Fabric },
	{ "UpperTorso", V(0.3, 0.9, 0.12), V(-0.25, 0.05, -0.62), C(230, 200, 60), M.Fabric },
}
-- Depths Warden (the manta-ray fish-man): broad flat head wings + a black belt on the gi
A.MantaHead = {
	{ "Head", V(1.9, 0.18, 1.0), V(0, 0.38, 0.05), C(40, 46, 60) }, { "Head", V(0.5, 0.14, 0.6), V(-1.05, 0.32, 0.15), C(40, 46, 60) },
	{ "Head", V(0.5, 0.14, 0.6), V(1.05, 0.32, 0.15), C(40, 46, 60) }, { "Head", V(0.16, 0.12, 0.3), V(-0.55, 0.2, -0.55), C(40, 46, 60) },
	{ "Head", V(0.16, 0.12, 0.3), V(0.55, 0.2, -0.55), C(40, 46, 60) },
}
A.BlackBelt = {
	{ "LowerTorso", V(1.06, 0.2, 1.06), V(0, 0.2, 0), C(24, 22, 26), M.Fabric },
	{ "LowerTorso", V(0.14, 0.5, 0.06), V(-0.18, -0.1, -0.54), C(24, 22, 26), M.Fabric }, { "LowerTorso", V(0.14, 0.5, 0.06), V(0.12, -0.12, -0.54), C(24, 22, 26), M.Fabric },
}

return A
