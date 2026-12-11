-- BossKit: dresses a humanoid boss with its uploaded model kit (Config/BossModels, tools/blender/voxel_bosses.py).
-- A kit is ReplicatedStorage.Assets.Bosses.<MonsterId> (AssetService, unscaled): MeshParts named K_<Limb>__<Layer>
-- (Limb = an R15 body part, Layer = Skin / Hair / Shirt / Coat / Weapon ...) built in the R15 REST pose (VoxelChar
-- Rest: feet at y = 0, facing -Z, right hand at +X), plus three marker cubes GV_O (feet center), GV_X (+1 stud right),
-- GV_Y (+1 stud up). The markers undo whatever rotation / scale the GLB import applied, so the meshes land exactly
-- where they were modelled. Each mesh is then placed on its live limb the same way VoxelChar.Apply places its blocks
-- (rest offset x the limb's size ratio) and welded to it, so the R15 animations move it.
-- Names other systems rely on: the meshes live in the char's "VoxelBody" model, the head skin is "VoxelHead";
-- Weapon-layer meshes go in their own Model per limb with attribute GVWeapon (SwingTrails draws blade trails off it).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BossModels = require(ReplicatedStorage.Shared.Config.BossModels)
local VoxelChar = require(ReplicatedStorage.Shared.Modules.VoxelChar)

local BossKit = {}

local REST = VoxelChar.Rest

-- the loaded kit model of a monster id, or nil (not listed / not uploaded / not loaded yet)
-- (found by the kit's asset name, so two monster ids can share one kit: IronreedPhantom wears Boss_IronreedTwin)
function BossKit.Kit(id)
	local kitName = BossModels.KitName(id)
	local key = kitName and string.match(kitName, "^Boss_(%w+)$")
	if not key then
		return nil
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Bosses")
	return folder and folder:FindFirstChild(key) or nil
end

-- the kit's rest frame from its markers: frame (rest space -> kit space, rotation only) and scale (kit studs per
-- rest stud); nil when a marker is missing or degenerate
local function frameOf(kit)
	local o, x, y = kit:FindFirstChild("GV_O"), kit:FindFirstChild("GV_X"), kit:FindFirstChild("GV_Y")
	if not (o and x and y and o:IsA("BasePart") and x:IsA("BasePart") and y:IsA("BasePart")) then
		return nil
	end
	local ex, ey = x.Position - o.Position, y.Position - o.Position
	local s = ex.Magnitude
	if s < 1e-4 or ey.Magnitude < 1e-4 or math.abs(ex.Unit:Dot(ey.Unit)) > 0.05 then
		return nil
	end
	return CFrame.fromMatrix(o.Position, ex.Unit, ey.Unit), s
end

-- every kit mesh with its limb, layer, rest CFrame and rest size: { part, limb, layer, cf, size }
function BossKit.Pieces(kit)
	local frame, s = frameOf(kit)
	if not frame then
		return nil, "kit markers missing"
	end
	local out = {}
	for _, p in ipairs(kit:GetDescendants()) do
		if p:IsA("BasePart") then
			local limb, layer = string.match(p.Name, "^K_(%w+)__(%w+)$")
			if limb and REST[limb] then
				local rel = frame:ToObjectSpace(p.CFrame)
				table.insert(out, { part = p, limb = limb, layer = layer, cf = CFrame.new(rel.Position / s) * rel.Rotation, size = p.Size / s })
			end
		end
	end
	if #out == 0 then
		return nil, "kit has no K_ meshes"
	end
	return out
end

local function pieceName(limb, layer)
	if limb == "Head" and layer == "Skin" then
		return "VoxelHead"
	end
	return limb .. "_" .. layer
end

local function prep(b)
	b.Anchored = false
	b.CanCollide = false
	b.CanTouch = false
	b.CanQuery = false
	b.Massless = true
	b.CastShadow = true
end

-- dress a live R15 character (after VoxelChar.Apply hid its body): its VoxelBody blocks and worn accessories are
-- replaced by the kit. Returns the new VoxelBody, or nil + reason (the char is left untouched then).
function BossKit.Apply(char, kit)
	local pieces, err = BossKit.Pieces(kit)
	if not pieces then
		return nil, err
	end
	local limbs = {}
	for _, pc in ipairs(pieces) do
		local lp = char:FindFirstChild(pc.limb)
		if not (lp and lp:IsA("BasePart")) then
			return nil, "char has no " .. pc.limb
		end
		limbs[pc.limb] = lp
	end
	for _, c in ipairs(char:GetChildren()) do
		if c:IsA("Model") and (c.Name == "VoxelBody" or c:GetAttribute("GVOutfit") or c:GetAttribute("GVWeapon")) then
			c:Destroy()
		end
	end
	local body = Instance.new("Model")
	body.Name = "VoxelBody"
	body:SetAttribute("BossKit", kit.Name)
	local weapons = {}
	for _, pc in ipairs(pieces) do
		local lp, r = limbs[pc.limb], REST[pc.limb]
		local k = (lp.Size.X / r[1].X + lp.Size.Y / r[1].Y + lp.Size.Z / r[1].Z) / 3
		local rel = CFrame.new(r[2]):ToObjectSpace(pc.cf)
		local b = pc.part:Clone()
		b.Name = pieceName(pc.limb, pc.layer)
		prep(b)
		b.Size = pc.size * k
		b.CFrame = lp.CFrame * CFrame.new(rel.Position * k) * rel.Rotation
		local w = Instance.new("WeldConstraint")
		w.Part0 = lp
		w.Part1 = b
		w.Parent = b
		if pc.layer == "Weapon" then
			local wm = weapons[pc.limb]
			if not wm then
				wm = Instance.new("Model")
				wm.Name = "BossWeapon_" .. pc.limb
				wm:SetAttribute("GVWeapon", "Boss")
				weapons[pc.limb] = wm
			end
			b.Parent = wm
		else
			b.Parent = body
		end
	end
	body.Parent = char
	for _, wm in pairs(weapons) do
		wm.Parent = char
	end
	return body
end

-- a still copy of the kit in the rest pose (feet at y = 0, facing -Z) for ViewportFrames (UI.MonsterModel)
function BossKit.Preview(kit)
	local pieces = BossKit.Pieces(kit)
	if not pieces then
		return nil
	end
	local m = Instance.new("Model")
	m.Name = "BossPreview"
	for _, pc in ipairs(pieces) do
		local b = pc.part:Clone()
		b.Name = pieceName(pc.limb, pc.layer)
		prep(b)
		b.Anchored = true
		b.Size = pc.size
		b.CFrame = pc.cf
		b.Parent = m
	end
	m.WorldPivot = CFrame.new()
	return m
end

return BossKit
