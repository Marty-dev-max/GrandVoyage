-- VoxelChar (v0.24.0): builds a character look (Config/Looks) out of blocks.
--  * VoxelChar.Apply(char, look, heritage): on a real R15 character (server). The R15 body parts are hidden and blocks
--    are welded onto them (sizes from the parts, so animations still drive everything), plus a cube head with the
--    anime face images (Config/FaceImages: layered eyes tinted with Eyes Color 1/2, a mouth), voxel hair, clothes
--    (every piece painted with its Color 1 + Color 2) and the Heritage feature (wings / fin / ears + tail).
--  * VoxelChar.Preview(look, heritage): a standalone anchored model in the R15 rest pose (menu, creator, slot cards).
--    Its pivot is between the feet; move it with :PivotTo.
local Looks = require(script.Parent.Parent.Config.Looks)
local Eyes = require(script.Parent.Parent.Config.Eyes)
local Coplanar = require(script.Parent.Coplanar)
local FV = require(script.Parent.FineVox) -- 0.1.237: half-size hair / beard cells + scar plates
local okFaces, FaceImages = pcall(require, script.Parent.Parent.Config.FaceImages)
if not okFaces then
	FaceImages = {}
end
require(script.Parent.Parent.Config.Eyes).Merge(FaceImages) -- 0.1.471 ink eyes

local VC = {}

VC.HEAD = 1.75 -- cube head size (studs): big and chunky like the voxel reference
local G = 8 -- hair grid per head side

-- standard R15 sizes + rest centers (feet at y = 0), used by the preview
local REST = {
	LeftFoot = { Vector3.new(1, 0.3, 1), Vector3.new(-0.5, 0.15, 0) },
	RightFoot = { Vector3.new(1, 0.3, 1), Vector3.new(0.5, 0.15, 0) },
	LeftLowerLeg = { Vector3.new(1, 1.19, 1), Vector3.new(-0.5, 0.895, 0) },
	RightLowerLeg = { Vector3.new(1, 1.19, 1), Vector3.new(0.5, 0.895, 0) },
	LeftUpperLeg = { Vector3.new(1, 1.22, 1), Vector3.new(-0.5, 2.1, 0) },
	RightUpperLeg = { Vector3.new(1, 1.22, 1), Vector3.new(0.5, 2.1, 0) },
	LowerTorso = { Vector3.new(2, 0.4, 1), Vector3.new(0, 2.91, 0) },
	UpperTorso = { Vector3.new(2, 1.6, 1), Vector3.new(0, 3.91, 0) },
	LeftUpperArm = { Vector3.new(1, 1.17, 1), Vector3.new(-1.5, 4.125, 0) },
	RightUpperArm = { Vector3.new(1, 1.17, 1), Vector3.new(1.5, 4.125, 0) },
	LeftLowerArm = { Vector3.new(1, 1.05, 1), Vector3.new(-1.5, 3.015, 0) },
	RightLowerArm = { Vector3.new(1, 1.05, 1), Vector3.new(1.5, 3.015, 0) },
	LeftHand = { Vector3.new(1, 0.3, 1), Vector3.new(-1.5, 2.34, 0) },
	RightHand = { Vector3.new(1, 0.3, 1), Vector3.new(1.5, 2.34, 0) },
	Head = { Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 5.31, 0) },
}
VC.BODY_PARTS = {}
for name in pairs(REST) do
	table.insert(VC.BODY_PARTS, name)
end

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local function dark(c, k)
	return c:Lerp(BLACK, k or 0.3)
end
local function light(c, k)
	return c:Lerp(WHITE, k or 0.3)
end

-- deterministic hash noise (highlight blocks, jagged hair)
local function hash(a, b, c)
	local h = (a * 73856093 + b * 19349663 + c * 83492791) % 1000
	return h / 1000
end

-- ===== hair styles: f(x, y, z) -> nil | 1 | 2 (Color 1 / Color 2). x 0..7 left->right (facing the camera), y 0..7
-- bottom->top, z 0..7 front->back. The head cube is 0..7 on every axis; hair lives outside it.
local function cap(x, y, z)
	return y == 8 and x >= -1 and x <= 8 and z >= -1 and z <= 8 and not ((x == -1 or x == 8) and (z == -1 or z == 8))
end
local function sides(x, y, z, down)
	return (x == -1 or x == 8) and z >= 0 and z <= 8 and y >= down and y <= 7
end
local function back(x, y, z, down)
	return z == 8 and x >= -1 and x <= 8 and y >= down and y <= 7
end
local function bangs(x, y, z, cols, row)
	return z == -1 and y == (row or 7) and x >= 0 and x <= 7 and (cols == nil or cols[x] == true)
end
local function set(...)
	local t = {}
	for _, v in ipairs({ ... }) do
		t[v] = true
	end
	return t
end
local function inHead(x, z)
	return x >= 0 and x <= 7 and z >= 0 and z <= 7
end
local function base(x, y, z, sideDown, backDown, bangCols)
	return cap(x, y, z) or sides(x, y, z, sideDown) or back(x, y, z, backDown) or (bangCols ~= false and bangs(x, y, z, bangCols))
end

local HAIR = {
	-- 1 Messy
	function(x, y, z)
		if base(x, y, z, 5, 4, set(0, 1, 2, 4, 5, 7)) or (y == 6 and z == -1 and (x == 0 or x == 7)) then
			return 1
		end
		if y == 9 and inHead(x, z) and hash(x, y, z) < 0.5 then
			return hash(x, y + 3, z) < 0.25 and 2 or 1
		end
	end,
	-- 2 Spiky
	function(x, y, z)
		if base(x, y, z, 6, 5, set(1, 3, 4, 6)) then
			return 1
		end
		if inHead(x, z) then
			if (x % 3 == 1) and (z % 3 == 1) and (y == 9 or y == 10) then
				return y == 10 and 2 or 1
			end
			if x >= 3 and x <= 4 and z >= 3 and z <= 4 and y >= 9 and y <= 11 then
				return y == 11 and 2 or 1
			end
		end
	end,
	-- 3 Short
	function(x, y, z)
		if base(x, y, z, 6, 5, set(0, 1, 2)) then
			return 1
		end
	end,
	-- 4 Long
	function(x, y, z)
		if cap(x, y, z) or sides(x, y, z, 1) or bangs(x, y, z) or (y == 6 and z == -1 and (x == 0 or x == 7)) then
			return 1
		end
		if z == 8 and x >= -1 and x <= 8 and y >= -2 and y <= 7 then
			return y <= 0 and 2 or 1
		end
	end,
	-- 5 Ponytail
	function(x, y, z)
		if base(x, y, z, 6, 5, set(0, 1, 6, 7)) then
			return 1
		end
		if (z == 9 or z == 10) and x >= 3 and x <= 4 and y >= 1 and y <= 7 then
			return y == 6 and 2 or 1
		end
	end,
	-- 6 Bowl
	function(x, y, z)
		if base(x, y, z, 4, 3, nil) or (y == 6 and z == -1 and x >= 0 and x <= 7) then
			return 1
		end
	end,
	-- 7 Crest
	function(x, y, z)
		if x >= 3 and x <= 4 and z >= -1 and z <= 8 and y >= 8 and y <= 10 then
			if y == 10 and (z <= 0 or z >= 8) then
				return nil
			end
			return y == 10 and 2 or 1
		end
		if sides(x, y, z, 6) and z >= 3 then
			return 1
		end
	end,
	-- 8 Bun
	function(x, y, z)
		if base(x, y, z, 5, 4, set(0, 1, 6, 7)) then
			return 1
		end
		if x >= 2 and x <= 5 and z >= 3 and z <= 6 and (y == 9 or y == 10) and not ((x == 2 or x == 5) and (z == 3 or z == 6)) then
			return y == 9 and 2 or 1
		end
	end,
	-- 9 Swept
	function(x, y, z)
		if base(x, y, z, 6, 5, set(0, 1, 2, 3, 4, 5)) or (y == 6 and z == -1 and x >= 0 and x <= 2) then
			return 1
		end
		if y == 9 and x >= -1 and x <= 3 and z >= -1 and z <= 6 then
			return x <= 0 and 2 or 1
		end
	end,
	-- 10 Twin Tails
	function(x, y, z)
		if base(x, y, z, 5, 4, nil) then
			return 1
		end
		if (x == -2 or x == 9) and z >= 3 and z <= 4 and y >= 0 and y <= 7 then
			return y <= 1 and 2 or 1
		end
	end,
	-- 11 Fluffy
	function(x, y, z)
		if y < 3 then
			return nil
		end
		local cx, cy, cz = x - 3.5, y - 4.5, z - 3.8
		if cx * cx / 30 + cy * cy / 34 + cz * cz / 30 > 1 or (z < 0 and y < 7) then
			return nil
		end
		return hash(x, y, z) < 0.18 and 2 or 1
	end,
	-- 12 Undercut: a long top swept forward, shaved sides
	function(x, y, z)
		if y >= 8 and y <= 9 and x >= 0 and x <= 7 and z >= -1 and z <= 6 then
			return (y == 9 and z <= 0) and 2 or 1
		end
		if sides(x, y, z, 7) or back(x, y, z, 6) then
			return 2
		end
	end,
	-- 13 Side Part
	function(x, y, z)
		if base(x, y, z, 5, 4, set(0, 1, 2, 3, 4)) or (y == 6 and z == -1 and x <= 2 and x >= 0) then
			return 1
		end
		if y == 9 and z >= -1 and z <= 5 and x >= 0 and x <= 4 then
			return 1
		end
	end,
	-- 14 Long Straight
	function(x, y, z)
		if cap(x, y, z) or bangs(x, y, z) then
			return 1
		end
		if (x == -1 or x == 8) and z >= -1 and z <= 8 and y >= -1 and y <= 7 then
			return y <= 0 and 2 or 1
		end
		if z == 8 and x >= -1 and x <= 8 and y >= -4 and y <= 7 then
			return y <= -2 and 2 or 1
		end
	end,
	-- 15 Wolf Cut: shaggy jagged layers
	function(x, y, z)
		if cap(x, y, z) then
			return 1
		end
		if (sides(x, y, z, 2) or back(x, y, z, 1)) and (y >= 5 or hash(x, y, z) < 0.62) then
			return y <= 3 and 2 or 1
		end
		if z == -1 and x >= 0 and x <= 7 and (y == 7 or (y == 6 and x % 2 == 0)) then
			return 1
		end
	end,
	-- 16 Pompadour
	function(x, y, z)
		if base(x, y, z, 6, 5, false) then
			return 1
		end
		if x >= 0 and x <= 7 and z >= -2 and z <= 2 and (y == 9 or y == 10) and not (y == 10 and (x == 0 or x == 7)) then
			return (y == 10 and z <= -1) and 2 or 1
		end
		if z == -2 and y == 8 and x >= 1 and x <= 6 then
			return 1
		end
	end,
	-- 17 Buzz
	function(x, y, z)
		if y == 8 and inHead(x, z) then
			return 1
		end
		if (x == -1 or x == 8) and z >= 1 and z <= 7 and y == 7 then
			return 1
		end
		if z == 8 and x >= 0 and x <= 7 and y >= 6 and y <= 7 then
			return 1
		end
	end,
	-- 18 Hero Spikes: big anime-style spikes
	function(x, y, z)
		if base(x, y, z, 5, 4, false) then
			return 1
		end
		if z == -1 and ((x == 1 and y >= 6) or (x == 4 and y >= 5) or (x == 6 and y >= 6)) and y <= 8 then
			return 1
		end
		local roots = { { 1, 1, 3 }, { 5, 1, 4 }, { 3, 4, 5 }, { 0, 5, 3 }, { 6, 5, 3 }, { 3, 7, 3 } }
		for _, r in ipairs(roots) do
			local h = r[3]
			local dy = y - 8
			if dy >= 1 and dy <= h then
				local w = dy <= h - 2 and 1 or 0
				if math.abs(x - r[1]) <= w and math.abs(z - r[2]) <= w then
					return dy >= h - 1 and 2 or 1
				end
			end
		end
	end,
	-- 19 Eye Cover: a long fringe over one eye
	function(x, y, z)
		if base(x, y, z, 4, 3, false) then
			return 1
		end
		if z == -1 and x >= 0 and x <= 3 and y >= 3 and y <= 7 then
			return y <= 3 and 2 or 1
		end
		if z == -1 and y == 7 and x >= 4 and x <= 7 then
			return 1
		end
	end,
	-- 20 Braids
	function(x, y, z)
		if base(x, y, z, 5, 4, set(0, 1, 6, 7)) then
			return 1
		end
		if (x == -2 or x == 9) and z >= 1 and z <= 2 and y >= -4 and y <= 6 then
			return (y % 3 == 0) and 2 or 1
		end
	end,
	-- 21 Topknot
	function(x, y, z)
		if cap(x, y, z) or sides(x, y, z, 6) or back(x, y, z, 5) then
			return 1
		end
		if x >= 3 and x <= 4 and z >= 4 and z <= 5 and y >= 9 and y <= 11 then
			return y == 9 and 2 or 1
		end
	end,
	-- 22 Afro
	function(x, y, z)
		if y < 2 then
			return nil
		end
		local cx, cy, cz = x - 3.5, y - 5.5, z - 4
		if cx * cx / 42 + cy * cy / 40 + cz * cz / 42 > 1 or (z < 0 and y < 7) then
			return nil
		end
		return hash(x, y, z) < 0.12 and 2 or 1
	end,
	-- 23 Curtain Bangs
	function(x, y, z)
		if base(x, y, z, 4, 3, set(0, 1, 2, 5, 6, 7)) or (y == 6 and z == -1 and (x <= 1 or x >= 6) and x >= 0 and x <= 7) then
			return 1
		end
		if y == 5 and z == -1 and (x == 0 or x == 7) then
			return 2
		end
	end,
	-- 24 Princess Cut: blunt bangs, cheek-length side locks, long back
	function(x, y, z)
		if cap(x, y, z) or bangs(x, y, z) or (y == 6 and z == -1 and x >= 0 and x <= 7) then
			return 1
		end
		if (x == -1 or x == 8) and z >= -1 and z <= 1 and y >= 2 and y <= 7 then
			return y == 2 and 2 or 1
		end
		if sides(x, y, z, 1) or (z == 8 and x >= -1 and x <= 8 and y >= -3 and y <= 7) then
			return y <= -2 and 2 or 1
		end
	end,
	-- 25 Mullet
	function(x, y, z)
		if base(x, y, z, 6, 4, set(0, 1, 2, 5, 6, 7)) then
			return 1
		end
		if z == 8 and x >= 0 and x <= 7 and y >= -3 and y <= 3 then
			return y <= -2 and 2 or 1
		end
	end,
	-- 26 Locs
	function(x, y, z)
		if cap(x, y, z) then
			return 1
		end
		local strand = ((x == -1 or x == 8) and z >= 0 and z <= 8 and z % 2 == 0) or (z == 8 and x >= -1 and x <= 8 and x % 2 == 1)
		if strand and y >= -3 + (x + z) % 3 and y <= 7 then
			return y <= -1 + (x + z) % 3 and 2 or 1
		end
		if z == -1 and y == 7 and x % 2 == 0 and x >= 0 and x <= 7 then
			return 1
		end
	end,
	-- 27 Shaggy Long
	function(x, y, z)
		if cap(x, y, z) then
			return 1
		end
		if (sides(x, y, z, -1) or (z == 8 and x >= -1 and x <= 8 and y >= -3 and y <= 7)) and (y >= 4 or hash(x, y, z) < 0.7) then
			return y <= 0 and 2 or 1
		end
		if z == -1 and x >= 0 and x <= 7 and (y == 7 or (y == 6 and hash(x, y, z) < 0.5)) then
			return 1
		end
	end,
	-- 28 Bald
	function()
		return nil
	end,
}
local NO_LUMP = { [7] = true, [12] = true, [17] = true, [28] = true }

-- ===== block helpers =====
local function newBlock(size, color, name)
	local p = Instance.new("Part")
	p.Name = name or "Vox"
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	return p
end

-- build every block of a look. place(partName) -> CFrame, Size of that body part; emit(block, partName, cframe)
VC.Rest = REST -- limb rest poses (tools/export_char.luau dresses previews with Accessory.Build)
-- 0.1.357 female bust (owner: one natural form across the chest, sloping down from the collarbone, a calmer grid):
-- cell = column size, dz = depth step (studs); cx = where each side is fullest, rx = how far it rounds off past
-- that (x torso width); top / peak / bottom = where it starts under the collarbone, is fullest and ends (0 = top of
-- the UpperTorso, 1 = bottom); depth = studs out at the fullest point; slope > 1 = a longer flat start before the
-- slope; valley = how deep the dip at the sternum is (0 none, 1 down to the chest).
local BUST = { cell = 0.07, dz = 0.03, cx = 0.19, rx = 0.17, top = 0.1, peak = 0.4, bottom = 0.56, depth = 0.3, slope = 1.5, valley = 0.28 }
-- female limbs: { width scale, outward shift (studs) }
local FEMALE_LIMBS = {
	LeftUpperArm = { 0.78, -0.06 }, RightUpperArm = { 0.78, -0.06 }, LeftLowerArm = { 0.76, -0.04 }, RightLowerArm = { 0.76, -0.04 },
	LeftHand = { 0.76, -0.04 }, RightHand = { 0.76, -0.04 },
	LeftUpperLeg = { 0.92, 0 }, RightUpperLeg = { 0.92, 0 }, LeftLowerLeg = { 0.86, 0 }, RightLowerLeg = { 0.86, 0 },
	LeftFoot = { 0.86, 0 }, RightFoot = { 0.86, 0 },
}
local LITE = false -- set by VC.Preview(..., { lite = true }): fewer hair blocks (NPC crews)
local function buildBlocks(look, heritage, variant, mode, place, emit)
	local mark = type(look) == "table" and look.mark or nil
	look = Looks.Sanitize(look)
	look.mark = mark -- monsters only (MonsterLooks); Sanitize drops unknown keys
	local her = Looks.HeritageById[heritage or ""]
	look.skin = Looks.SkinFor(heritage, look.skin)
	if her and her.lock then
		-- a locked heritage look (Cinderwing): these colors cannot be changed
		for k, v in pairs(her.lock) do
			look[k] = v
		end
	end
	local shape = Looks.BodyShapes[look.body]
	if shape then
		-- 0.1.80 body types: scale each part's width / depth (Looks.BodyShapes); limbs slide out to stay on the torso
		local basePlace = place
		local _, ut0 = basePlace("UpperTorso")
		local _, lt0 = basePlace("LowerTorso")
		local PART = {
			UpperTorso = { shape.torso[1], shape.torso[2] }, LowerTorso = { shape.lower[1], shape.lower[2] },
			LeftUpperArm = { shape.arm }, RightUpperArm = { shape.arm }, LeftLowerArm = { shape.fore }, RightLowerArm = { shape.fore },
			LeftHand = { shape.fore }, RightHand = { shape.fore },
			LeftUpperLeg = { shape.leg }, RightUpperLeg = { shape.leg }, LeftLowerLeg = { shape.leg }, RightLowerLeg = { shape.leg },
			LeftFoot = { shape.leg }, RightFoot = { shape.leg },
		}
		place = function(name)
			local cf, sz = basePlace(name)
			local k = cf and PART[name]
			if not k then
				return cf, sz
			end
			local w, d = k[1], k[2] or k[1]
			local out = 0
			if string.find(name, "Arm") or string.find(name, "Hand") then
				out = (ut0 and (shape.torso[1] - 1) * ut0.X / 2 or 0) + (w - 1) * sz.X / 2
			elseif string.find(name, "Leg") or string.find(name, "Foot") then
				out = lt0 and (shape.lower[1] - 1) * lt0.X / 4 or 0
			end
			local sx = string.sub(name, 1, 4) == "Left" and -1 or 1
			return cf * CFrame.new(sx * out, 0, 0), Vector3.new(sz.X * w, sz.Y, sz.Z * d)
		end
	elseif look.body == 2 then
		-- 0.1.62 female body: slimmer limbs set a little apart, so the waist / hips / bust read in the silhouette.
		-- Every piece on a limb goes through place(), so sleeves, cuffs and shoes slim down with it.
		local basePlace = place
		place = function(name)
			local cf, s = basePlace(name)
			local slim = cf and FEMALE_LIMBS[name]
			if not slim then
				return cf, s
			end
			local sx = string.sub(name, 1, 4) == "Left" and -1 or 1
			return cf * CFrame.new(sx * slim[2], 0, 0), Vector3.new(s.X * slim[1], s.Y, s.Z * slim[1])
		end
	end
	local var = Looks.Variant(heritage, variant) or {}
	local C = function(k)
		return Looks.Color(look, k)
	end
	local skin = C("skin")
	local hair1, hair2 = C("hair1"), C("hair2")
	local s1, s2 = C("shirt1"), C("shirt2")
	local p1, p2 = C("pants1"), C("pants2")
	local f1, f2 = C("shoes1"), C("shoes2")

	local function rawBlock(partName, size, rel, color, name)
		local cf, psize = place(partName)
		if not cf then
			return nil
		end
		local b = newBlock(size, color, name)
		emit(b, partName, cf * rel, psize)
		return b
	end
	-- a block of a fine-grid sculpt (0.1.350 bust): built gap-free on its own grid, so it skips Coplanar (`true`)
	local function fineBlock(partName, size, rel, color, name)
		local cf, psize = place(partName)
		if not cf then
			return nil
		end
		local b = newBlock(size, color, name)
		emit(b, partName, cf * rel, psize, true)
		return b
	end
	local femFit -- set once the female torso is built: every later chest block follows its curve (0.1.64)
	local function block(partName, size, rel, color, name)
		if femFit and partName == "UpperTorso" then
			return femFit(size, rel, color, name)
		end
		return rawBlock(partName, size, rel, color, name)
	end
	local function sizeOf(partName)
		local _, s = place(partName)
		return s
	end
	-- a block covering a whole part (slightly inflated so the R15 mesh never peeks through)
	local function cover(partName, color, grow, name)
		local ps = sizeOf(partName)
		if not ps then
			return
		end
		grow = grow or 0.04
		return block(partName, Vector3.new(ps.X + grow, ps.Y + 0.02, ps.Z + grow), CFrame.new(), color, name or partName)
	end
	-- a band around a part at height y (part space), thickness h
	local function band(partName, y, h, color, grow, name)
		local ps = sizeOf(partName)
		if not ps then
			return
		end
		grow = grow or 0.1
		return block(partName, Vector3.new(ps.X + grow, h, ps.Z + grow), CFrame.new(0, y, 0), color, name or "Band")
	end

	local ut, lt = sizeOf("UpperTorso"), sizeOf("LowerTorso")
	local front = ut and -(ut.Z / 2) - 0.03 or -0.53 -- the chest's front face (-Z)
	local backZ = ut and (ut.Z / 2) + 0.03 or 0.53

	-- ===== shirt: region colors + extras =====
	local SH = look.shirt
	local torsoC, uArmC, lArmC = s1, s1, skin
	local lowerTorsoShirt = nil
	if SH == 2 then
		uArmC = skin
	elseif SH == 3 or SH == 6 or SH == 7 or SH == 9 or SH == 10 then
		lArmC = s1
	elseif SH == 5 or SH == 15 then
		torsoC, uArmC = skin, skin
	end
	if SH == 10 then
		torsoC = s2 -- open jacket: the shirt under it
	end
	if SH == 6 or SH == 12 then
		lowerTorsoShirt = s1
	end
	local female = look.body == 2 or (shape ~= nil and shape.female == true) -- 0.1.82: female body types
	if female and ut then
		-- 0.1.64 (owner: the bust read as a flat plate; reference: a voxel figure whose chest curves into the waist):
		-- the torso is stacked slices, shoulders -> chest -> under-bust -> narrowest waist -> flaring to the hips,
		-- and the bust is two stepped cups (a wide shell + a deeper core each) with a cleavage line between them
		local W, Hh, D = ut.X, ut.Y, ut.Z
		local PROFILE = { -- top t0, bottom t1 (0 = top), width x, depth x
			{ 0, 0.16, 0.94, 0.94 }, { 0.16, 0.5, 0.92, 0.98 }, { 0.5, 0.6, 0.83, 0.9 }, { 0.6, 0.8, 0.73, 0.86 }, { 0.8, 1, 0.8, 0.94 },
		}
		for i, r in ipairs(PROFILE) do
			local h = (r[2] - r[1]) * Hh
			block("UpperTorso", Vector3.new(W * r[3] + 0.02, h + 0.02, D * r[4] + 0.04), CFrame.new(0, Hh / 2 - (r[1] + r[2]) / 2 * Hh, 0), torsoC, i == 1 and "UpperTorso" or "Waist")
		end
		-- bust (0.1.357, owner: "not two separate blocky spheres: one natural bust that blends into the shirt, a gradual
		-- slope down from the collarbone (teardrop from the side), connected across the sternum, voxel grid like the rest
		-- of the body"): ONE form across the chest on a coarser grid than 0.1.353 (BUST.cell, closer to the body's step).
		-- From the side: it starts flat under the collarbone (BUST.top), slopes down evenly to the fullest point
		-- (BUST.peak) and rounds back under (BUST.bottom, lower under each side than at the middle). From the front: full
		-- over each side, a shallow valley at the sternum (BUST.valley, none at the collarbone), round at the outer edges.
		-- Always clothed (torsoC).
		local face = -(D / 2)
		local cx, rx = W * BUST.cx, W * BUST.rx
		local function across(x, valley, reach) -- 0..1 over the width (reach scales how far it rounds off past cx)
			local a = math.abs(x)
			if a <= cx then
				return 1 - valley * (1 - a / cx) ^ 2
			end
			local u = (a - cx) / (rx * reach)
			return u < 1 and math.sqrt(1 - u * u) or 0
		end
		local function depthAt(x, t) -- studs out of the chest at x (from the middle), t (0 = top of the UpperTorso)
			if t < BUST.top then
				return 0
			end
			if t <= BUST.peak then -- the slope from the collarbone: narrower and shallower going up
				local u = (t - BUST.top) / (BUST.peak - BUST.top)
				return BUST.depth * across(x, BUST.valley * u, 0.55 + 0.45 * u) * math.sin(u * math.pi / 2) ^ BUST.slope
			end
			-- under the fullest point each side rounds off on its own: lowest under its middle, higher at the sternum
			local side = math.abs(x) <= cx and cx or rx
			local w = math.max(0, 1 - (math.abs(math.abs(x) - cx) / side) ^ 2)
			local bottom = BUST.peak + (BUST.bottom - BUST.peak) * (0.3 + 0.7 * w)
			local v = (t - BUST.peak) / (bottom - BUST.peak)
			return v < 1 and BUST.depth * across(x, BUST.valley, 1) * math.sqrt(1 - v * v) or 0
		end
		-- a height field on BUST.cell columns: each column stands out by its own depth in BUST.dz steps; columns of the
		-- same depth merge into one box from the chest out (FV.Mesh), so the steps stay few and soft
		local BCell, dz = BUST.cell, BUST.dz
		local nx, ny = math.ceil((cx + rx) / BCell), math.ceil((BUST.bottom - BUST.top) * Hh / BCell)
		local y0 = Hh / 2 - BUST.top * Hh
		local cells = FV.Set()
		for iy = 0, ny - 1 do
			for ix = -nx, nx - 1 do
				local k = math.floor(depthAt((ix + 0.5) * BCell, BUST.top + (iy + 0.5) * BCell / Hh) / dz + 0.5)
				if k > 0 then
					FV.Put(cells, ix, iy, 0, k)
				end
			end
		end
		FV.Mesh(cells, function(X0, X1, Y0, Y1, _, _, k)
			local out = k * dz
			fineBlock("UpperTorso", Vector3.new((X1 - X0 + 1) * BCell + 0.004, (Y1 - Y0 + 1) * BCell + 0.004, out + 0.034),
				CFrame.new((X0 + X1 + 1) / 2 * BCell, y0 - (Y0 + Y1 + 1) / 2 * BCell, face + 0.03 - out / 2 - 0.002), torsoC, "Bust")
		end)
		-- the bands shirt pieces are cut at and ride on (t0, t1, depth out, width x W): one per row of the bust
		local SLABS = {}
		for iy = 0, ny - 1 do
			local t0 = BUST.top + iy * BCell / Hh
			table.insert(SLABS, { t0, t0 + BCell / Hh, depthAt(cx, t0 + 0.5 * BCell / Hh), (BUST.cx + BUST.rx) * 2 })
		end
		-- shirt pieces drawn after this (vest panels, jackets, stripes, plates, buttons...) are cut at the same slice
		-- lines: wraps shrink to the slice, side panels slide in with the side, front pieces sit on the bust
		local function slice(t)
			for _, r in ipairs(PROFILE) do
				if t < r[2] then
					return r
				end
			end
			return PROFILE[#PROFILE]
		end
		local function bustAt(t) -- how far the bust stands out at height t (0 off it)
			for _, b in ipairs(SLABS) do
				if t >= b[1] and t < b[2] then
					return b[3]
				end
			end
			return 0
		end
		local function overBust(x, w, t0, t1)
			return t1 > SLABS[1][1] and t0 < SLABS[#SLABS][2] and math.abs(x) - w / 2 < W * 0.4
		end
		local function fit(sz, pos, t0, t1, rot, color, name)
			local r = slice(math.clamp((t0 + t1) / 2, 0, 0.999))
			local bust = overBust(pos.X, sz.X, t0, t1) and bustAt((t0 + t1) / 2) or 0
			local dw, dd = W * (1 - r[3]), D * (1 - r[4])
			local x, z, w, d = pos.X, pos.Z, sz.X, sz.Z
			if math.abs(x) < 0.05 and w >= W * 0.7 then
				w = math.max(0.1, w - dw)
			elseif math.abs(x) + w / 2 > W * r[3] / 2 then
				local outer = W * r[3] / 2 + math.max(0, math.abs(x) + w / 2 - W / 2)
				x = math.sign(x) * math.max(w / 2, outer - w / 2)
			end
			if d >= D * 0.7 then
				d = math.max(0.1, d - dd) + bust -- a wrap swells over the bust at the front only
				z -= bust / 2
			elseif z ~= 0 then
				z -= math.sign(z) * dd / 2
				if z < 0 then
					z -= bust -- front pieces ride the bust slab by slab (no flat plate in front of it)
				end
			end
			return rawBlock("UpperTorso", Vector3.new(w, sz.Y, d), CFrame.new(x, pos.Y, z) * rot, color, name)
		end
		femFit = function(sz, rel, color, name)
			local pos, rot = rel.Position, rel.Rotation
			local y0, y1 = pos.Y - sz.Y / 2, pos.Y + sz.Y / 2
			local t0, t1 = (Hh / 2 - y1) / Hh, (Hh / 2 - y0) / Hh
			if rot.LookVector.Z > -0.9999 or rot.UpVector.Y < 0.9999 then -- (no FuzzyEq in Lune)
				return fit(sz, pos, t0, t1, rot, color, name) -- tilted (sash, lapels, wraps): one piece, its middle's slice
			end
			local cuts = { t0 }
			local lines = {}
			for _, r in ipairs(PROFILE) do
				table.insert(lines, r[2])
			end
			if (pos.Z < 0 or sz.Z >= D * 0.7) and overBust(pos.X, sz.X, t0, t1) then
				for _, b in ipairs(SLABS) do
					table.insert(lines, b[1])
					table.insert(lines, b[2])
				end
			end
			table.sort(lines)
			for _, c in ipairs(lines) do
				if c > cuts[#cuts] + 0.01 and c < t1 - 0.01 then
					table.insert(cuts, c)
				end
			end
			table.insert(cuts, t1)
			local first
			for i = 1, #cuts - 1 do
				local a, b = cuts[i], cuts[i + 1]
				local yTop, yBot = Hh / 2 - a * Hh, Hh / 2 - b * Hh
				local piece = fit(Vector3.new(sz.X, yTop - yBot + (#cuts > 2 and 0.01 or 0), sz.Z), Vector3.new(pos.X, (yTop + yBot) / 2, pos.Z), a, b, rot, color, name)
				first = first or piece
			end
			return first
		end
	else
		cover("UpperTorso", torsoC)
	end
	for _, side in ipairs({ "Left", "Right" }) do
		cover(side .. "UpperArm", uArmC)
		cover(side .. "LowerArm", lArmC)
		cover(side .. "Hand", skin)
		-- 0.1.65 detail: a thumb on the front edge of each hand (palms face the legs at rest)
		local hs = sizeOf(side .. "Hand")
		if hs then
			local inward = side == "Left" and 1 or -1
			block(side .. "Hand", Vector3.new(0.16, hs.Y * 0.55, 0.14), CFrame.new(inward * hs.X * 0.12, hs.Y * 0.05, -(hs.Z / 2 + 0.06)), dark(skin, 0.06), "Thumb")
		end
	end
	if ut then
		local W, Hh, D = ut.X, ut.Y, ut.Z
		if SH == 1 or SH == 13 then
			block("UpperTorso", Vector3.new(0.5, 0.2, 0.06), CFrame.new(0, Hh / 2 - 0.1, front), skin, "Neck")
			for _, side in ipairs({ "Left", "Right" }) do
				band(side .. "UpperArm", -0.45, 0.16, s2, 0.1, "SleeveHem")
			end
			if SH == 13 then
				block("UpperTorso", Vector3.new(W * 0.8, 0.32, D + 0.24), CFrame.new(0, Hh / 2 - 0.12, 0), s2, "Scarf")
				block("UpperTorso", Vector3.new(0.34, 0.9, 0.16), CFrame.new(0.45, Hh / 2 - 0.6, front - 0.08), s2, "ScarfTail")
			end
		elseif SH == 2 then
			for _, sx in ipairs({ -1, 1 }) do
				block("UpperTorso", Vector3.new(0.3, 0.14, D + 0.08), CFrame.new(sx * 0.55, Hh / 2 - 0.07, 0), s2, "Strap")
			end
			block("UpperTorso", Vector3.new(W + 0.06, 0.12, D + 0.06), CFrame.new(0, -Hh / 2 + 0.06, 0), s2, "Hem")
		elseif SH == 3 then
			for _, side in ipairs({ "Left", "Right" }) do
				local la = sizeOf(side .. "LowerArm")
				if la then
					band(side .. "LowerArm", -la.Y / 2 + 0.09, 0.18, s2, 0.1, "Cuff")
				end
			end
			block("UpperTorso", Vector3.new(0.6, 0.16, 0.06), CFrame.new(0, Hh / 2 - 0.08, front), s2, "Collar")
		elseif SH == 4 then
			for i = 0, 2 do
				block("UpperTorso", Vector3.new(W + 0.06, 0.15, D + 0.06), CFrame.new(0, -0.45 + i * 0.42, 0), s2, "Stripe")
			end
			block("UpperTorso", Vector3.new(1.1, 0.55, 0.06), CFrame.new(0, Hh / 2 - 0.28, backZ), s2, "Collar")
			for _, side in ipairs({ "Left", "Right" }) do
				band(side .. "UpperArm", 0.05, 0.14, s2, 0.1, "Stripe")
			end
		elseif SH == 5 then
			for _, sx in ipairs({ -1, 1 }) do
				block("UpperTorso", Vector3.new(0.62, Hh + 0.06, D + 0.08), CFrame.new(sx * (W / 2 - 0.3), 0, 0), s1, "Vest")
				block("UpperTorso", Vector3.new(0.1, Hh + 0.04, 0.1), CFrame.new(sx * (W / 2 - 0.62), 0, front - 0.02), s2, "Trim")
			end
			block("UpperTorso", Vector3.new(W - 1.1, Hh, 0.06), CFrame.new(0, 0, backZ), s1, "VestBack")
		elseif SH == 6 then
			for i = 0, 2 do
				block("UpperTorso", Vector3.new(0.17, 0.17, 0.08), CFrame.new(0.2, 0.42 - i * 0.42, front), s2, "Button")
			end
			block("UpperTorso", Vector3.new(0.12, Hh, 0.06), CFrame.new(0, 0, front), dark(s1, 0.35), "Seam")
			for _, side in ipairs({ "Left", "Right" }) do
				local la = sizeOf(side .. "LowerArm")
				if la then
					band(side .. "LowerArm", -la.Y / 2 + 0.12, 0.24, s2, 0.12, "Cuff")
				end
			end
		elseif SH == 7 then
			block("UpperTorso", Vector3.new(1.5, 0.65, 0.4), CFrame.new(0, Hh / 2 - 0.12, backZ + 0.16), dark(s1, 0.12), "Hood")
			block("UpperTorso", Vector3.new(1.2, 0.42, 0.06), CFrame.new(0, -0.42, front), dark(s1, 0.15), "Pocket")
			for _, sx in ipairs({ -0.25, 0.25 }) do
				block("UpperTorso", Vector3.new(0.08, 0.5, 0.06), CFrame.new(sx, Hh / 2 - 0.4, front - 0.01), s2, "String")
			end
		elseif SH == 8 then
			block("UpperTorso", Vector3.new(0.32, Hh * 1.18, D + 0.08), CFrame.new(0.1, 0, 0) * CFrame.Angles(0, 0, math.rad(32)), s2, "Sash")
		elseif SH == 9 then
			for _, sx in ipairs({ -1, 1 }) do
				block("UpperTorso", Vector3.new(0.18, Hh * 0.75, 0.06), CFrame.new(sx * 0.22, Hh * 0.12, front) * CFrame.Angles(0, 0, sx * math.rad(28)), s2, "Lapel")
			end
			block("UpperTorso", Vector3.new(0.42, 0.4, 0.05), CFrame.new(0, Hh / 2 - 0.25, front - 0.005), skin, "VNeck")
		elseif SH == 10 then
			for _, sx in ipairs({ -1, 1 }) do
				block("UpperTorso", Vector3.new(0.55, Hh + 0.06, D + 0.1), CFrame.new(sx * (W / 2 - 0.27), 0, 0), s1, "Jacket")
			end
			block("UpperTorso", Vector3.new(W - 1.0, Hh, 0.08), CFrame.new(0, 0, backZ), s1, "JacketBack")
			block("UpperTorso", Vector3.new(W + 0.14, 0.2, D + 0.14), CFrame.new(0, Hh / 2 - 0.09, 0), dark(s1, 0.2), "JacketCollar")
		elseif SH == 11 then
			for _, sx in ipairs({ -1, 1 }) do
				block("UpperTorso", Vector3.new(0.42, 0.2, 0.1), CFrame.new(sx * 0.3, Hh / 2 - 0.1, front - 0.02), s2, "Collar")
			end
			block("UpperTorso", Vector3.new(0.16, 0.55, 0.06), CFrame.new(0, Hh / 2 - 0.36, front), s2, "Placket")
		elseif SH == 12 then
			block("UpperTorso", Vector3.new(0.4, 0.3, 0.06), CFrame.new(0, Hh / 2 - 0.15, front), skin, "Neck")
		elseif SH == 14 then
			block("UpperTorso", Vector3.new(W * 0.8, Hh * 0.55, 0.14), CFrame.new(0, 0.2, front - 0.06), s2, "Plate")
			block("UpperTorso", Vector3.new(W * 0.8, Hh * 0.55, 0.14), CFrame.new(0, 0.2, backZ + 0.06), s2, "BackPlate")
			for _, side in ipairs({ "Left", "Right" }) do
				local ua = sizeOf(side .. "UpperArm")
				if ua then
					block(side .. "UpperArm", Vector3.new(1.24, 0.45, 1.24), CFrame.new(0, ua.Y / 2 - 0.18, 0), s2, "Pauldron")
				end
			end
		elseif SH == 15 then
			for i = 0, 2 do
				block("UpperTorso", Vector3.new(W * 1.1, 0.2, D + 0.08), CFrame.new(0, -0.5 + i * 0.5, 0) * CFrame.Angles(0, 0, math.rad(i % 2 == 0 and 18 or -18)), s1, "Wrap")
			end
			for _, side in ipairs({ "Left", "Right" }) do
				band(side .. "LowerArm", 0.15, 0.16, s2, 0.08, "ArmWrap")
				band(side .. "LowerArm", -0.2, 0.16, s2, 0.08, "ArmWrap")
			end
		elseif SH == 16 then
			block("UpperTorso", Vector3.new(1.3, Hh * 0.75, 0.08), CFrame.new(0, -Hh * 0.12, front - 0.02), s2, "Apron")
			for _, sx in ipairs({ -0.42, 0.42 }) do
				block("UpperTorso", Vector3.new(0.12, 0.5, 0.06), CFrame.new(sx, Hh / 2 - 0.2, front - 0.02), s2, "ApronStrap")
			end
		end
	end

	-- ===== pants =====
	local PA = look.pants
	local skirt = PA == 6
	local shorts = PA == 2
	local legGrow = (PA == 4 and 0.18) or (PA == 9 and 0.24) or 0.04
	local hip = female and 0.3 or 0 -- female hips: the pelvis block (and every belt on it) is wider and reaches down over the thighs
	if female and lt then
		block("LowerTorso", Vector3.new(lt.X + hip, lt.Y + 0.36, lt.Z + 0.12), CFrame.new(0, -0.17, 0), lowerTorsoShirt or p1, "LowerTorso")
	else
		cover("LowerTorso", lowerTorsoShirt or p1)
	end
	if lt then
		local W = lt.X + hip
		if PA == 1 or PA == 3 or PA == 4 or PA == 7 or PA == 8 or PA == 10 or PA == 12 then
			block("LowerTorso", Vector3.new(W + 0.08, 0.16, lt.Z + 0.08 + hip * 0.5), CFrame.new(0, lt.Y / 2 - 0.08, 0), p2, "Belt")
			block("LowerTorso", Vector3.new(0.24, 0.18, 0.1), CFrame.new(0, lt.Y / 2 - 0.08, -lt.Z / 2 - 0.05 - hip * 0.25), Color3.fromRGB(232, 196, 90), "Buckle")
		elseif PA == 5 then
			block("LowerTorso", Vector3.new(W + 0.12, 0.32, lt.Z + 0.12 + hip * 0.5), CFrame.new(), p2, "Sash")
			block("LowerTorso", Vector3.new(0.3, 0.7, 0.1), CFrame.new(0.6, -0.4, -lt.Z / 2 - 0.07), p2, "SashTail")
		elseif PA == 9 then
			block("LowerTorso", Vector3.new(W + 0.12, 0.26, lt.Z + 0.12 + hip * 0.5), CFrame.new(), p2, "Waist")
		end
		if skirt then
			block("LowerTorso", Vector3.new(2.2 + hip, 1.0, 1.2 + hip * 0.5), CFrame.new(0, -0.55, 0), p1, "Skirt")
			block("LowerTorso", Vector3.new(2.24 + hip, 0.14, 1.24 + hip * 0.5), CFrame.new(0, -0.99, 0), p2, "SkirtHem")
		end
		if SH == 6 then
			block("LowerTorso", Vector3.new(2.1 + hip, 1.2, 0.2), CFrame.new(0, -0.6, lt.Z / 2 + 0.1 + hip * 0.3), s1, "CoatTail")
			for _, sx in ipairs({ -1, 1 }) do
				block("LowerTorso", Vector3.new(0.2, 1.1, 1.0), CFrame.new(sx * (1.05 + hip / 2), -0.55, 0.05), s1, "CoatSide")
			end
		elseif SH == 12 then
			block("LowerTorso", Vector3.new(2.16 + hip, 0.7, 1.14 + hip * 0.5), CFrame.new(0, -0.3, 0), s1, "Tunic")
			block("LowerTorso", Vector3.new(2.2 + hip, 0.16, 1.18 + hip * 0.5), CFrame.new(0, lt.Y / 2 - 0.06, 0), s2, "TunicBelt")
		elseif SH == 16 then
			block("LowerTorso", Vector3.new(1.3, 1.0, 0.08), CFrame.new(0, -0.35, -lt.Z / 2 - 0.05 - hip * 0.25), s2, "ApronSkirt")
		end
		if PA == 11 and ut then
			-- overalls: bib + straps over the shirt
			block("UpperTorso", Vector3.new(1.3, ut.Y * 0.55, 0.08), CFrame.new(0, -ut.Y * 0.22, front - 0.03), p1, "Bib")
			for _, sx in ipairs({ -1, 1 }) do
				block("UpperTorso", Vector3.new(0.2, ut.Y + 0.04, ut.Z + 0.12), CFrame.new(sx * 0.5, 0, 0), p1, "OverallStrap")
				block("UpperTorso", Vector3.new(0.16, 0.16, 0.08), CFrame.new(sx * 0.5, ut.Y * 0.05, front - (SH == 14 and 0.17 or 0.09)), p2, "OverallButton") -- in front of an armor plate, not in its face (flicker)
			end
		end
	end
	for _, side in ipairs({ "Left", "Right" }) do
		local sx = side == "Left" and -1 or 1
		cover(side .. "UpperLeg", skirt and skin or p1, legGrow)
		local lowerC = (shorts or skirt) and skin or p1
		cover(side .. "LowerLeg", lowerC, legGrow)
		local ul, ll = sizeOf(side .. "UpperLeg"), sizeOf(side .. "LowerLeg")
		if shorts and ul then
			band(side .. "UpperLeg", -ul.Y / 2 + 0.08, 0.16, p2, 0.1, "Hem")
		elseif PA == 3 and ll then
			band(side .. "LowerLeg", -ll.Y / 2 + 0.36, 0.26, p2, 0.12, "Cuff")
		elseif PA == 7 and ul then
			block(side .. "UpperLeg", Vector3.new(0.12, 0.5, 0.6), CFrame.new(sx * (ul.X / 2 + 0.03), -0.1, 0), p2, "Pocket")
		elseif PA == 8 and ul and ll then
			block(side .. "UpperLeg", Vector3.new(0.1, ul.Y, 0.3), CFrame.new(sx * (ul.X / 2 + 0.03), 0, 0), p2, "Stripe")
			block(side .. "LowerLeg", Vector3.new(0.1, ll.Y - 0.02, 0.3), CFrame.new(sx * (ll.X / 2 + 0.03), 0, 0), p2, "Stripe")
		elseif PA == 9 and ll then
			block(side .. "LowerLeg", Vector3.new(1.45, ll.Y * 0.6, 1.45), CFrame.new(0, -ll.Y * 0.2, 0), p1, "Flare")
		elseif PA == 10 and ll then
			block(side .. "LowerLeg", Vector3.new(1.14, 0.4, 0.2), CFrame.new(0, ll.Y / 2 - 0.25, -0.55), p2, "KneePad")
		elseif PA == 12 and ll then
			block(side .. "LowerLeg", Vector3.new(1.06, ll.Y * 0.48, 1.06), CFrame.new(0, -ll.Y * 0.26, 0), skin, "Shin")
			band(side .. "LowerLeg", 0, 0.14, p2, 0.13, "Cuff")
		end

		-- ===== shoes =====
		local SO = look.shoes
		local footC = (SO == 1 or SO == 4 or SO == 6 or SO == 8) and skin or f1
		if SO == 10 then
			footC = f2 -- socks under the sandal
		end
		cover(side .. "Foot", footC, 0.06)
		local ft = sizeOf(side .. "Foot")
		if ft then
			if SO == 1 or SO == 10 then
				block(side .. "Foot", Vector3.new(1.1, 0.14, 0.3), CFrame.new(0, 0.1, -0.15), f1, "Strap")
				block(side .. "Foot", Vector3.new(1.12, 0.08, 1.12), CFrame.new(0, -ft.Y / 2 + 0.04, 0), SO == 10 and f1 or f2, "Sole")
			elseif SO == 3 then
				block(side .. "Foot", Vector3.new(1.1, 0.1, 1.1), CFrame.new(0, -ft.Y / 2 + 0.05, 0), f2, "Sole")
				block(side .. "Foot", Vector3.new(0.5, 0.06, 0.4), CFrame.new(0, ft.Y / 2 + 0.01, -0.2), light(f2, 0.3), "Laces")
			elseif SO == 2 or SO == 5 or SO == 9 then
				block(side .. "Foot", Vector3.new(1.1, 0.1, 1.1), CFrame.new(0, -ft.Y / 2 + 0.05, 0), dark(f2, 0.2), "Sole")
			elseif SO == 7 then
				block(side .. "Foot", Vector3.new(1.08, 0.12, 0.7), CFrame.new(0, 0.06, -0.15), f2, "SlipperTop")
			elseif SO == 8 then
				block(side .. "Foot", Vector3.new(1.0, 0.3, 1.1), CFrame.new(0, -ft.Y / 2 - 0.12, 0), f1, "Clog")
				block(side .. "Foot", Vector3.new(0.2, 0.14, 0.5), CFrame.new(0, 0.1, -0.2), f2, "Strap")
			end
		end
		if ll then
			if SO == 2 or SO == 9 then
				block(side .. "LowerLeg", Vector3.new(1.1, ll.Y * 0.45 + 0.04, 1.1), CFrame.new(0, -ll.Y * 0.275 - 0.02, 0), f1, "Boot")
				band(side .. "LowerLeg", -ll.Y * 0.05, 0.14, f2, 0.14, "BootCuff")
				if SO == 9 then
					block(side .. "LowerLeg", Vector3.new(0.3, 0.22, 0.1), CFrame.new(0, -ll.Y * 0.28, -0.58), f2, "Buckle")
				end
			elseif SO == 5 then
				block(side .. "LowerLeg", Vector3.new(1.1, ll.Y + 0.06, 1.1), CFrame.new(), f1, "TallBoot")
				band(side .. "LowerLeg", ll.Y / 2 - 0.09, 0.18, f2, 0.16, "BootCuff")
			elseif SO == 6 then
				for i = 0, 2 do
					band(side .. "LowerLeg", -ll.Y / 2 + 0.1 + i * 0.22, 0.12, i == 2 and f2 or f1, 0.08, "Wrap")
				end
			elseif SO == 10 then
				block(side .. "LowerLeg", Vector3.new(1.08, ll.Y * 0.35 + 0.04, 1.08), CFrame.new(0, -ll.Y * 0.325 - 0.02, 0), f2, "Sock")
			end
		end
	end

	-- ===== head: cube + face images + hair =====
	local hcf, hsize = place("Head")
	if not hcf then
		return
	end
	local H = VC.HEAD
	local headCF = hcf * CFrame.new(0, (H - hsize.Y) / 2 - 0.05, 0)
	local u = H / G
	local cube = newBlock(Vector3.new(H, H, H), skin, "VoxelHead")
	emit(cube, "Head", headCF, hsize)
	-- face: each image layer is a Decal on its own paper-thin invisible plate in front of the cube (v0.24.6: decals
	-- also render inside ViewportFrames, SurfaceGuis do not: the Bag / Stats statue and slot cards showed no face).
	-- (u, v) = top-left of the layer on the face in 0..1, (w, h) its size; layers stack outward by z.
	local function faceLayer(key, u, v, w, h, tint, z)
		local id = FaceImages[key]
		if not id then
			return
		end
		local plate = newBlock(Vector3.new(w * H, h * H, 0.02), WHITE, "FaceLayer")
		plate.Transparency = 1
		plate.CastShadow = false
		local d = Instance.new("Decal")
		d.Name = "FaceDecal"
		d.Face = Enum.NormalId.Front
		d.Texture = id
		d.Color3 = tint or WHITE
		d.ZIndex = z
		d:SetAttribute("Img", key) -- (offline preview renders read this)
		d.Parent = plate
		-- the head's front is -Z and screen-left is +X
		local lx = H / 2 - (u + w / 2) * H
		local ly = H / 2 - (v + h / 2) * H
		emit(plate, "Head", headCF * CFrame.new(lx, ly, -H / 2 - 0.012 - z * 0.004), hsize)
	end
	-- 0.1.471: the "Ink ..." eyes (Config/Eyes): base (sclera + ink), iris (Eyes Color 1, darkened), brows (Hair
	-- Color 1); the other eyes are the 4-layer anime images. Same z slots, so mouth / marks / scars keep their places.
	local inkStyle = Eyes.StyleOf(Looks.Eyes[look.eyes])
	if inkStyle then
		-- (a little bigger than the classic eyes: bold ink reads from further away)
		local k = "ink" .. inkStyle .. "_n_"
		faceLayer(k .. "base", -0.03, 0.19, 1.06, 0.53, inkStyle == "Beast" and Eyes.Sclera or nil, 1)
		faceLayer(k .. "pupil", -0.03, 0.19, 1.06, 0.53, Eyes.IrisTint(C("eyes1")), 2)
		faceLayer(k .. "brow", -0.03, 0.19, 1.06, 0.53, Eyes.BrowTint(C("hair1")), 4)
	else
		local e = "eye" .. look.eyes
		faceLayer(e .. "_white", 0.04, 0.24, 0.92, 0.46, nil, 1)
		faceLayer(e .. "_iris", 0.04, 0.24, 0.92, 0.46, C("eyes1"), 2)
		faceLayer(e .. "_iris2", 0.04, 0.24, 0.92, 0.46, C("eyes2"), 3)
		faceLayer(e .. "_over", 0.04, 0.24, 0.92, 0.46, nil, 4)
	end
	faceLayer("mouth" .. look.mouth, 0.27, 0.64, 0.46, 0.23, nil, 5)
	-- scars (0.1.350 face images; 0.1.357 layers the player places with sliders, Looks.ScarSliders): each layer is
	-- its own plate in front of the face, turned / stretched / faded as set, BEHIND the eye and mouth layers so a cut
	-- across the eye leaves the eye readable. A plate never leaves the face: one larger than the face shrinks to fit
	-- and its centre is clamped so its turned box stays on the face. The images are light: Color3 multiplies them
	-- into a muted pinkish-brown made from the skin, so they blend with every skin colour.
	local scarTint = skin:Lerp(Color3.fromRGB(198, 132, 124), 0.35)
	for i, s in ipairs(look.scars or {}) do
		local def, id = Looks.ScarTypes[s.t], FaceImages["scar" .. tostring(s.t)]
		if def and id then
			local sw, sl = def[4] * s.w / 100 * H, def[5] * s.l / 100 * H
			local a = math.rad(s.r)
			local hx = math.abs(sw / 2 * math.cos(a)) + math.abs(sl / 2 * math.sin(a))
			local hy = math.abs(sw / 2 * math.sin(a)) + math.abs(sl / 2 * math.cos(a))
			local fitS = math.min(1, H / 2 / hx, H / 2 / hy)
			sw, sl, hx, hy = sw * fitS, sl * fitS, hx * fitS, hy * fitS
			local px = math.clamp(s.x / 100 * H, -(H / 2 - hx), H / 2 - hx)
			local py = math.clamp(s.y / 100 * H, -(H / 2 - hy), H / 2 - hy)
			local plate = newBlock(Vector3.new(sw, sl, 0.02), WHITE, "FaceLayer")
			plate.Transparency = 1
			plate.CastShadow = false
			local d = Instance.new("Decal")
			d.Name = "FaceDecal"
			d.Face = Enum.NormalId.Front
			d.Texture = id
			d.Color3 = scarTint
			d.Transparency = 1 - s.o / 100
			d.ZIndex = 0
			d:SetAttribute("Img", "scar" .. s.t)
			d.Parent = plate
			-- the head's front is -Z and screen-left is +X; turning about +Z reads clockwise from the front
			emit(plate, "Head", headCF * CFrame.new(-px, py, -H / 2 - 0.0122 - i * 0.001) * CFrame.Angles(0, 0, a), hsize)
		end
	end
	if type(look.mark) == "string" then
		faceLayer("mark" .. look.mark, 0, 0, 1, 1, nil, 6) -- v0.25.91: monster face marks (scar, stubble, clown paint ...)
	end

	-- 0.1.237 (owner: smaller, finer hair blocks): hair is built on FV's half-size grid. Old styles are refined from
	-- their 8-grid shape; new ones (FV.HAIR) are drawn on it. `style` stays an 8-grid function for the race parts below.
	local fineStyle = FV.HAIR[look.hair]
	local style = fineStyle and FV.Coarse(fineStyle) or HAIR[look.hair] or HAIR[1]
	local lumpy = not fineStyle and not NO_LUMP[look.hair] and not LITE
	local function cellCF(ix, iy, iz, len)
		-- ix 0..7 is left->right as seen from the front: the front is -Z, so screen-left is +X
		local cx = (ix + len / 2) * u - H / 2
		return headCF * CFrame.new(-cx, -H / 2 + (iy + 0.5) * u, -H / 2 + (iz + 0.5) * u)
	end
	local function emitRuns(fn, colorOf, name)
		for iy = -5, 20 do
			for iz = -3, 11 do
				local ix = -3
				while ix <= 10 do
					local v = fn(ix, iy, iz)
					if v then
						local start = ix
						while ix <= 10 and fn(ix, iy, iz) == v do
							ix += 1
						end
						local len = ix - start
						local b = newBlock(Vector3.new(len * u + 0.01, u + 0.01, u + 0.01), colorOf(v, start, iy, iz), name)
						emit(b, "Head", cellCF(start, iy, iz, len), hsize)
					else
						ix += 1
					end
				end
			end
		end
	end
	local function coarseHair(x, y, z)
		if x >= 0 and x <= 7 and y >= 0 and y <= 7 and z >= 0 and z <= 7 then
			return nil -- never inside the head cube
		end
		local v = style(x, y, z)
		-- a second, lumpy layer on top of every cap so hair reads thick and chunky
		if lumpy and not v and y == 9 and inHead(x, z) and style(x, 8, z) and hash(x, 9, z) < 0.62 then
			v = 1
		end
		return v
	end
	-- the fine hair cells (also kept so facial hair never grows inside the hair)
	local hairSet = FV.Set()
	if fineStyle then
		for Z = -8, 25 do
			for Y = -26, 34 do
				for X = -8, 23 do
					if not FV.InHead(X, Y, Z) then
						local v = fineStyle(X, Y, Z)
						if v then
							FV.Put(hairSet, X, Y, Z, v)
						end
					end
				end
			end
		end
	elseif look.hair ~= Looks.BALD then
		FV.FromCoarse(coarseHair, hairSet)
	end
	local f = H / FV.N
	-- one merged box of fine cells X0..X1 / Y0..Y1 / Z0..Z1 (same axes as cellCF), kept out of Coplanar (`true`):
	-- the merge never overlaps two colors on one face, and Coplanar's pair test is too slow for hundreds of boxes
	local function fineBox(X0, X1, Y0, Y1, Z0, Z1, color, name)
		local b = newBlock(Vector3.new((X1 - X0 + 1) * f + 0.004, (Y1 - Y0 + 1) * f + 0.004, (Z1 - Z0 + 1) * f + 0.004), color, name)
		local cx = (X0 + X1 + 1) / 2 * f - H / 2
		local cy = (Y0 + Y1 + 1) / 2 * f - H / 2
		local cz = (Z0 + Z1 + 1) / 2 * f - H / 2
		emit(b, "Head", headCF * CFrame.new(-cx, cy, cz), hsize, true)
	end
	if LITE and not fineStyle then
		-- NPC crews / creator tiles of other categories: the old big blocks (far fewer parts)
		emitRuns(coarseHair, function(v)
			return v == 2 and hair2 or hair1
		end, "Hair")
	else
		FV.Shine(hairSet)
		local HAIR_COLORS = { hair1, hair2, light(hair1, 0.22), dark(hair1, 0.16) }
		FV.Mesh(hairSet, function(X0, X1, Y0, Y1, Z0, Z1, v)
			fineBox(X0, X1, Y0, Y1, Z0, Z1, HAIR_COLORS[v] or hair1, "Hair")
		end)
	end

	-- ===== 0.1.237 facial hair + scars (owner) =====
	local beard1 = C("beard1")
	local g = H / 32
	-- a painted mark on the 32-grid: face = "front" | "left" | "right" (screen-left = model +X), out = studs off the head
	local function plates(cells, face, out, colors, name)
		FV.Rects(cells, function(p0, p1, q0, q1, v)
			local w, h = (p1 - p0 + 1) * g, (q1 - q0 + 1) * g
			local a = (p0 + p1 + 1) / 2 * g - H / 2
			local y = (q0 + q1 + 1) / 2 * g - H / 2
			local size, rel
			if face == "front" then
				size, rel = Vector3.new(w, h, 0.018), CFrame.new(-a, y, -H / 2 - out)
			else
				local sx = face == "left" and 1 or -1
				size, rel = Vector3.new(0.018, h, w), CFrame.new(sx * (H / 2 + out), y, a)
			end
			local b = newBlock(size, colors[v] or colors[1], name)
			b.CastShadow = false
			emit(b, "Head", headCF * rel, hsize, true)
		end)
	end
	if look.beard == 2 then
		local front, side = FV.Stubble()
		local tone = { skin:Lerp(beard1, 0.42) }
		plates(front, "front", 0.045, tone, "Stubble")
		plates(side, "left", 0.045, tone, "Stubble")
		plates(side, "right", 0.045, tone, "Stubble")
	end
	local beardFn = FV.BEARDS[look.beard]
	if beardFn then
		local set = FV.Set()
		for Z = -4, 18 do
			for Y = -14, 16 do
				for X = -3, 18 do
					if not FV.InHead(X, Y, Z) and not FV.Get(hairSet, X, Y, Z) then
						local v = beardFn(X, Y, Z)
						if v then
							FV.Put(set, X, Y, Z, v)
						end
					end
				end
			end
		end
		local BEARD_COLORS = { beard1, dark(beard1, 0.25), light(beard1, 0.2), nil, Color3.fromRGB(232, 188, 72) }
		FV.Mesh(set, function(X0, X1, Y0, Y1, Z0, Z1, v)
			fineBox(X0, X1, Y0, Y1, Z0, Z1, BEARD_COLORS[v] or beard1, v == 5 and "BeardBead" or "Beard")
		end)
	end

	-- ===== Heritage feature (variant colors / shapes from Config/Looks) =====
	femFit = nil -- 0.1.65: wings / fins / flames keep their own shape on the female torso (femFit is for clothes)
	-- 0.1.65 (owner: race parts must read): ears, horns and crests grow out ABOVE the hair, so big styles never swallow
	-- them. hairAt mirrors the hair pass above; hairTop = the highest hair cell over a patch of columns (7 = bald)
	local function hairAt(x, y, z)
		if x >= 0 and x <= 7 and y >= 0 and y <= 7 and z >= 0 and z <= 7 then
			return false
		end
		if style(x, y, z) then
			return true
		end
		return lumpy and y == 9 and inHead(x, z) and style(x, 8, z) and hash(x, 9, z) < 0.62 or false
	end
	local function hairTop(x0, x1, z0, z1)
		local top = 7
		for x = x0, x1 do
			for z = z0, z1 do
				for y = 8, 14 do
					if hairAt(x, y, z) then
						top = math.max(top, y)
					end
				end
			end
		end
		return top
	end
	-- human ears on the sides of the head (not on Beastkin / Tidekin, they have their own), pointed for Oni
	if heritage ~= "Beastkin" and heritage ~= "Tidekin" then
		emitRuns(function(x, y, z)
			if (x == -1 or x == 8) and z >= 3 and z <= 4 and not hairAt(x, y, z) then
				if y >= 3 and y <= 4 then
					return 1
				elseif heritage == "Oni" and y == 5 and z == 4 then
					return 1
				end
			end
		end, function()
			return dark(skin, 0.05)
		end, "Ear")
	end
	-- wings: a solid stepped silhouette of blocks on the back (rows from the spine outward), tips in color 2
	local SMALL_WING = { "..XX", ".XXX", "XXX.", "XX.." }
	local GREAT_WING = { "....XXX", "...XXXX", "..XXXXX", ".XXXXX.", "XXXXX..", "XXX....", ".XX...." }
	-- Skyborn wing shapes by variant (rows top -> bottom, columns spine -> tip)
	local WING_SHAPES = {
		sparrow = SMALL_WING,
		swallow = { "......XX", "....XXXX", "..XXXXX.", "XXXX....", "XX......" }, -- long, pointed, swept back
		owl = { ".XXXX.", "XXXXXX", "XXXXXX", "XXXXX.", ".XXX..", "..X..." }, -- broad and round
		angel = { ".....X", "....XX", "...XXX", "..XXX.", ".XXXX.", "XXXX..", "XXX...", ".X...." }, -- tall, upswept
	}
	local function wings(c1, c2, big, name, shape)
		if not ut then
			return
		end
		local pattern = WING_SHAPES[shape or ""] or (big and GREAT_WING or SMALL_WING)
		local cell = big and 0.42 or 0.36
		local topY = (big and 1.9 or 0.95)
		-- v0.25.13 (owner): wings sat low and drooped; root them on the upper back (shoulder blades)
		local lift = big and 0.25 or 0.45
		for _, sx in ipairs({ -1, 1 }) do
			for r, rowStr in ipairs(pattern) do
				local i = 1
				while i <= #rowStr do
					if string.sub(rowStr, i, i) == "X" then
						local j = i
						while j + 1 <= #rowStr and string.sub(rowStr, j + 1, j + 1) == "X" do
							j += 1
						end
						local len = j - i + 1
						local tip = j == #rowStr or string.sub(rowStr, j + 1, j + 1) ~= "X"
						local xMid = 0.25 + (i - 1 + len / 2) * cell
						local y = topY - (r - 1) * cell
						-- 0.1.65: each lower feather row sweeps further back (the wing curves instead of a flat board),
						-- rows alternate shade, and a darker vane line under each row draws the feathers
						local turn = CFrame.Angles(0, sx * math.rad(-16 - (r - 1) * 3), 0)
						local z = ut.Z / 2 + 0.22 + (r - 1) * 0.03
						local rowC = r % 2 == 0 and dark(c1, 0.07) or c1
						block("UpperTorso", Vector3.new(len * cell, cell, 0.26), CFrame.new(sx * xMid, y + lift, z) * turn, rowC, name)
						block("UpperTorso", Vector3.new(len * cell - 0.04, cell * 0.22, 0.3), CFrame.new(sx * xMid, y + lift - cell * 0.39, z) * turn, dark(c1, 0.22), name)
						if tip then
							block("UpperTorso", Vector3.new(cell, cell, 0.3), CFrame.new(sx * (0.25 + (j - 0.5) * cell), y + lift, z) * turn, c2, name .. "Tip")
						end
						i = j + 1
					else
						i += 1
					end
				end
			end
		end
	end
	if heritage == "Skyborn" then
		wings(Looks.FromHex(var.wing or "F8F8FF") or WHITE, Looks.FromHex(var.tip or "BEE6FF") or WHITE, var.shape == "angel", "Wing", var.shape)
	elseif heritage == "Cinderwing" and ut then
		wings(Color3.fromRGB(26, 22, 28), Color3.fromRGB(62, 54, 70), true, "Wing")
		-- the flame on the back: neon blocks in a rising column (FLAME mode lights it, CALM mode dims it)
		local lit = mode ~= "calm"
		local flame = { { 0.9, 0.7, 0.25, Color3.fromRGB(255, 120, 30) }, { 0.7, 0.6, 0.8, Color3.fromRGB(255, 170, 40) }, { 0.5, 0.5, 1.25, Color3.fromRGB(255, 220, 90) }, { 0.3, 0.4, 1.6, Color3.fromRGB(255, 245, 190) } }
		for _, f in ipairs(flame) do
			local b = block("UpperTorso", Vector3.new(f[1], f[2], f[1] * 0.8), CFrame.new(0, f[3] - 0.2, ut.Z / 2 + 0.55), f[4], "BackFlame")
			if b then
				b.Material = Enum.Material.Neon
				b.Transparency = lit and 0.05 or 0.85
				b.CastShadow = false
			end
		end
	elseif heritage == "Tidekin" then
		local fin = Looks.FromHex(var.fin or "3CC8BE") or Color3.fromRGB(60, 200, 190)
		local kind = var.fins or "reef"
		local finL = light(fin, 0.25)
		local crestBase = hairTop(3, 4, 1, 7)
		emitRuns(function(x, y, z)
			if kind == "reef" then
				local top = math.max(8, crestBase) + ((z >= 3 and z <= 5) and 3 or (z == 1 or z == 7) and 1 or 2)
				if x >= 3 and x <= 4 and z >= 1 and z <= 7 and y >= 8 and y <= top and not hairAt(x, y, z) then
					return 1
				end
			end
			-- ear fins on every fish kind (small on sharks)
			if (x == -2 or x == 9) and y >= 3 and y <= (kind == "shark" and 4 or 5) and z >= 3 and z <= 4 then
				return 2
			end
		end, function(v)
			return v == 2 and finL or fin
		end, "Fin")
		local back = ut and ut.Z / 2 or 0.5
		if kind == "shark" and ut then
			-- one tall swept-back dorsal fin
			for i, h in ipairs({ 1.8, 1.5, 1.15, 0.8, 0.45 }) do
				block("UpperTorso", Vector3.new(0.26, h, 0.3), CFrame.new(0, 0.1 + h / 2 - 0.3, back + 0.15 + (i - 1) * 0.28), i == 1 and finL or fin, "FinBack")
			end
		elseif kind == "lionfish" and ut then
			-- a row of striped spines down the back + spines on both forearms
			for i = -2, 2 do
				block("UpperTorso", Vector3.new(0.16, 1.35 - math.abs(i) * 0.2, 0.16), CFrame.new(i * 0.32, 0.6, back + 0.3) * CFrame.Angles(math.rad(-25), 0, math.rad(-i * 8)), i % 2 == 0 and fin or WHITE, "FinBack")
			end
			for _, arm in ipairs({ "LeftLowerArm", "RightLowerArm" }) do
				local sx = arm == "LeftLowerArm" and -1 or 1
				for k = 0, 2 do
					block(arm, Vector3.new(0.75, 0.14, 0.14), CFrame.new(sx * ((sizeOf(arm) or Vector3.one).X / 2 + 0.22), 0.3 - k * 0.3, 0.2) * CFrame.Angles(0, 0, sx * math.rad(-20)), k % 2 == 0 and fin or WHITE, "FinArm")
				end
			end
		elseif kind == "manta" and ut then
			-- wide flat triangles from the shoulder blades
			for _, sx in ipairs({ -1, 1 }) do
				for i, w in ipairs({ 2.0, 1.6, 1.1, 0.6 }) do
					block("UpperTorso", Vector3.new(w, 0.3, 0.2), CFrame.new(sx * (0.6 + w / 2), 0.6 - (i - 1) * 0.3, back + 0.12) * CFrame.Angles(0, sx * math.rad(-12), 0), i <= 2 and fin or finL, "FinBack")
				end
				block("UpperTorso", Vector3.new(0.3, 0.3, 0.26), CFrame.new(sx * 2.45, 0.6, back + 0.12) * CFrame.Angles(0, sx * math.rad(-12), 0), finL, "FinBack") -- wing tip
			end
		end
	elseif heritage == "Beastkin" then
		local kind = var.ears or "cat"
		local base = math.max(hairTop(0, 1, 2, 5), hairTop(6, 7, 2, 5)) + 1
		-- 0.1.65: taller ears that stand on top of the hair (dy = rows above it): cat 3, fox 4, rabbit 6, bear round 2
		emitRuns(function(x, y, z)
			local dy = y - base
			local left = x >= 0 and x <= 1
			local right = x >= 6 and x <= 7
			if dy < 0 or not (left or right) or z < 3 or z > 4 then
				return nil
			end
			local inner = (left and x == 1) or (right and x == 6)
			if kind == "rabbit" then
				if dy <= 5 then
					return (inner and dy >= 1 and dy <= 4) and 2 or 1
				end
			elseif kind == "bear" then
				if dy <= 1 then
					return (inner and dy == 0) and 2 or 1
				end
			elseif kind == "fox" then
				if dy <= 3 and (dy < 2 or not inner) then
					return dy == 3 and 3 or ((inner and dy <= 1) and 2 or 1)
				end
			elseif dy <= 2 and (dy < 2 or not inner) then
				return (inner and dy <= 1) and 2 or 1
			end
		end, function(v)
			return v == 2 and Color3.fromRGB(246, 160, 170) or (v == 3 and Color3.fromRGB(250, 250, 250) or hair1)
		end, "Ear")
		if lt then
			local back = lt.Z / 2
			local white = Color3.fromRGB(250, 250, 250)
			if kind == "rabbit" then
				block("LowerTorso", Vector3.new(0.62, 0.62, 0.45), CFrame.new(0, -0.05, back + 0.22), white, "Tail")
				block("LowerTorso", Vector3.new(0.44, 0.44, 0.2), CFrame.new(0, -0.05, back + 0.52), light(white, 0.5), "Tail")
			elseif kind == "bear" then
				block("LowerTorso", Vector3.new(0.55, 0.5, 0.4), CFrame.new(0, -0.05, back + 0.2), hair1, "Tail")
				block("LowerTorso", Vector3.new(0.36, 0.32, 0.2), CFrame.new(0, -0.05, back + 0.48), dark(hair1, 0.15), "Tail")
			elseif kind == "fox" then
				-- a big bushy brush, white tipped
				block("LowerTorso", Vector3.new(0.5, 0.5, 0.6), CFrame.new(0, 0, back + 0.3), hair1, "Tail")
				block("LowerTorso", Vector3.new(0.66, 0.95, 0.62), CFrame.new(0, 0.45, back + 0.8), hair1, "Tail")
				block("LowerTorso", Vector3.new(0.6, 0.5, 0.56), CFrame.new(0, 1.15, back + 0.92), white, "TailTip")
			else
				-- cat: a long thin tail that rises and hooks back
				block("LowerTorso", Vector3.new(0.3, 0.3, 0.6), CFrame.new(0, 0, back + 0.3), hair1, "Tail")
				block("LowerTorso", Vector3.new(0.3, 0.95, 0.3), CFrame.new(0, 0.48, back + 0.6), hair1, "Tail")
				block("LowerTorso", Vector3.new(0.3, 0.3, 0.5), CFrame.new(0, 0.95, back + 0.85), hair1, "Tail")
				block("LowerTorso", Vector3.new(0.32, 0.32, 0.32), CFrame.new(0, 0.95, back + 1.2), hair2, "TailTip")
			end
		end
	elseif heritage == "Oni" then
		local horn = Looks.FromHex(var.horn or "F0E6D2") or WHITE
		local kind = var.horns or "twin"
		-- v0.25.9 (owner): horns grow out of the FOREHEAD and curve up. 0.1.65: they rise in front of the bangs
		-- (z -2) up to the hair's top, then step back (z -1) and stand 2-3 cells clear of it, whatever the hair
		local cols = kind == "single" and { 3, 4 } or { 1, 2, 5, 6 }
		local ht = hairTop(cols[1], cols[#cols], -3, 2)
		local T = math.max(ht + 2, 10)
		-- ram horns: a spiral at each temple in front of the hair (every cell touches the last, so it never floats)
		local RAM = { { 0, 6, 1 }, { 1, 6, 1 }, { 0, 7, 1 }, { 1, 7, 1 }, { -1, 7, 1 }, { -1, 8, 1 }, { -2, 8, 1 }, { -3, 8, 1 },
			{ -3, 7, 1 }, { -3, 6, 1 }, { -3, 5, 1 }, { -2, 5, 2 } }
		local ram = {}
		for _, c in ipairs(RAM) do
			for _, z in ipairs({ -2, -1 }) do
				if z == -2 or c[1] < 0 then -- the curl is 2 deep, the root lies flat on the brow
					ram[c[1] .. "," .. c[2] .. "," .. z] = c[3]
					ram[(7 - c[1]) .. "," .. c[2] .. "," .. z] = c[3]
				end
			end
		end
		emitRuns(function(x, y, z)
			if kind == "curved" then
				return not hairAt(x, y, z) and ram[x .. "," .. y .. "," .. z] or nil
			end
			if hairAt(x, y, z) then
				return nil
			end
			if not table.find(cols, x) then
				return nil
			end
			local outer = x == cols[1] or x == cols[#cols] or (kind == "twin" and (x == 1 or x == 6))
			if y >= 6 and y <= ht and z == -2 then
				return 1
			elseif y > ht and y < T and z == -1 then
				return 1
			elseif y == T and z == -1 and (kind == "single" or outer) then
				return 1
			elseif y == T + 1 and z == 0 and (kind == "single" and x == 3 or kind ~= "single" and outer) then
				return 2
			end
		end, function(v)
			return v == 2 and light(horn, 0.35) or horn
		end, "Horn")
	end
end

-- v0.25.149: every look is built in REST space (place() gives the rest pose), then blocks whose faces share a plane
-- with a block of another color are pushed apart (Coplanar), then emitted. Real characters scale the result (Apply).
local function buildAll(look, heritage, variant, mode, place, emit)
	local q = {}
	local grid = {} -- 0.1.237: fine hair / beard / scar blocks skip Coplanar (built gap-free on their own grid)
	buildBlocks(look, heritage, variant, mode, place, function(b, partName, cf, _, fine)
		table.insert(fine and grid or q, { b, cf, partName })
	end)
	Coplanar.Fix(q)
	for _, e in ipairs(q) do
		emit(e[1], e[3], e[2])
	end
	for _, e in ipairs(grid) do
		emit(e[1], e[3], e[2])
	end
end

-- ===== real characters (server) =====
function VC.Apply(char, look, heritage, variant, mode)
	local old = char:FindFirstChild("VoxelBody")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "VoxelBody"
	local parts = {}
	for _, name in ipairs(VC.BODY_PARTS) do
		parts[name] = char:FindFirstChild(name)
	end
	-- v0.25.149 (owner: clothes flickered on real characters only): build at the R15 rest sizes, then scale each block
	-- with its limb (avatars are ~1.06x rest). Building from the live sizes broke every gap tuned at rest sizes.
	buildAll(look, heritage, variant, mode, function(name)
		local r = REST[name]
		if not r or not parts[name] then
			return nil
		end
		return CFrame.new(r[2]), r[1]
	end, function(b, partName, cf)
		local p, r = parts[partName], REST[partName]
		local k = (p.Size.X / r[1].X + p.Size.Y / r[1].Y + p.Size.Z / r[1].Z) / 3
		local rel = CFrame.new(r[2]):ToObjectSpace(cf)
		b.Size *= k
		b.CFrame = p.CFrame * CFrame.new(rel.Position * k) * rel.Rotation
		local w = Instance.new("WeldConstraint")
		w.Part0 = parts[partName]
		w.Part1 = b
		w.Parent = b
		b.Parent = model
	end)
	pcall(function() model:AddTag("VoxelFace") end) -- 0.1.248 F7 (Controllers/Faces)
	model.Parent = char
	-- hide the R15 body under the blocks (and its face decal / any clothing images)
	for _, p in pairs(parts) do
		p.Transparency = 1
		for _, d in ipairs(p:GetChildren()) do
			if d:IsA("Decal") then
				d.Transparency = 1
			end
		end
	end
	for _, c in ipairs(char:GetChildren()) do
		if c:IsA("Shirt") or c:IsA("Pants") or c:IsA("ShirtGraphic") or c:IsA("Accessory") then
			c:Destroy()
		end
	end
	char:SetAttribute("Voxelized", true)
	return model
end

-- ===== standalone preview (client menu) =====
function VC.Preview(look, heritage, variant, mode, opts)
	LITE = opts ~= nil and opts.lite == true
	local model = Instance.new("Model")
	model.Name = "VoxelPreview"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Anchored = true
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	buildAll(look, heritage, variant, mode, function(name)
		local r = REST[name]
		if not r then
			return nil
		end
		return CFrame.new(r[2]), r[1]
	end, function(b, limb, cf)
		b.Anchored = true
		b.CFrame = cf
		b:SetAttribute("Limb", limb) -- the body part it belongs to (tools/export_pose.luau poses previews by it)
		b.Parent = model
	end)
	model.WorldPivot = CFrame.new()
	pcall(function() model:AddTag("VoxelFace") end) -- 0.1.248 F7: Controllers/Faces animates every voxel face (blink, glance, hurt ...)
	LITE = false
	return model
end

-- Cinderwing FLAME / CALM: light or dim the back flame of a built character (server, after a mode switch)
function VC.SetFlame(char, lit)
	local body = char:FindFirstChild("VoxelBody")
	if not body then
		return
	end
	for _, b in ipairs(body:GetChildren()) do
		if b.Name == "BackFlame" then
			b.Transparency = lit and 0.05 or 0.85
		end
	end
end

VC.HairCount = #HAIR
-- 0.1.64 (owner: the creator tiles were not framed right): a camera that fits a preview's parts in a square view.
-- yaw / pitch = which side it looks from, fov = vertical degrees; only = fit parts with this Name only (e.g. the head
-- cube for eyes / mouth); margin > 1 leaves a border. Returns camera position and target.
local CORNERS = { Vector3.new(-1, -1, -1), Vector3.new(1, 1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, -1, 1), Vector3.new(1, 1, -1), Vector3.new(-1, -1, 1), Vector3.new(-1, 1, -1), Vector3.new(1, -1, -1) }
function VC.FitCamera(model, yaw, pitch, fov, only, margin)
	local lo, hi
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.Name ~= "Root" and (only == nil or p.Name == only) and (only or p.Transparency < 1) then
			local h = p.Size / 2
			for _, c in ipairs(CORNERS) do
				local w = p.CFrame:PointToWorldSpace(h * c)
				lo = lo and lo:Min(w) or w
				hi = hi and hi:Max(w) or w
			end
		end
	end
	if not lo then
		return Vector3.new(0, 3, -10), Vector3.new(0, 3, 0)
	end
	local center, half = (lo + hi) / 2, (hi - lo) / 2
	local dir = Vector3.new(math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
	local right = Vector3.new(0, 1, 0):Cross(dir).Unit
	local up = dir:Cross(right).Unit
	local w, h, d = 0, 0, 0
	for _, c in ipairs(CORNERS) do
		local o = half * c
		w, h, d = math.max(w, math.abs(o:Dot(right))), math.max(h, math.abs(o:Dot(up))), math.max(d, o:Dot(dir))
	end
	local dist = math.max(w, h) * (margin or 1.12) / math.tan(math.rad(fov) / 2) + d
	return center + dir * dist, center
end

return VC
