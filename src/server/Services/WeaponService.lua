-- WeaponService: what each player carries, always visible to everyone.
--  * Holstered (calm): the class weapon rests on the body - cutlass in its scabbard at the left hip, hammer across the
--    back, the folded storm staff and the powder pouch on the belt.
--  * Drawn (fighting): attacking or casting puts it in the hands for 8 s (scabbard stays at the hip), then it goes back.
--  * Always worn: the Sharpshooter's satchel on a strap across the chest.
--  * Brawler (Knuckles = Fist Style) and Sea Cook (Shoes = Leg Style) fight bare-handed / bare-legged: nothing is mounted
--    (owner, v0.22.3: no brass knuckles, no shin guards; plain punches and kicks).
-- Models: ReplicatedStorage.Assets.Weapons/<Name> (tools/blender/voxel_weapons.py; long axis along Z, striking end -Z).
-- Character attributes: Weapon = <WeaponType>, WeaponOut = true while drawn (CharAnim plays the stance from these).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local WeaponInfo = require(ReplicatedStorage.Shared.Modules.WeaponInfo)
local Formulas = require(ReplicatedStorage.Shared.Modules.Formulas)
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local ItemDB = require(ReplicatedStorage.Shared.Modules.ItemDB)
local BladeModel = require(ReplicatedStorage.Shared.Modules.BladeModel)
local SwordStyles = require(ReplicatedStorage.Shared.Config.SwordStyles)
local StoryNames = require(ReplicatedStorage.Shared.Config.StoryNames)

local WS = {}
local R

local HOLSTER_AFTER = 8 -- seconds without attacking
local A = CFrame.Angles
local rad = math.rad
-- in the hands. Hands: -Y runs down to the fingers, -Z is forward. The cutlass tilts down a little like a real grip.
local DRAWN = {
	Sword = { { "RightHand", "Sword", CFrame.new(0, -0.15, 0) * A(rad(-35), 0, 0) }, { "LowerTorso", "Scabbard", CFrame.new(-1.1, -0.3, 0.35) * A(rad(-143), 0, 0) } },
	-- remake 0.1.56: Dual Katana = a blade in each hand, both scabbards stay on the hips
	DualSword = { { "RightHand", "Sword", CFrame.new(0, -0.15, 0) * A(rad(-35), 0, 0) }, { "LeftHand", "SwordL", CFrame.new(0, -0.15, 0) * A(rad(-35), 0, 0) },
		{ "LowerTorso", "Scabbard", CFrame.new(-1.1, -0.3, 0.35) * A(rad(-143), 0, 0) }, { "LowerTorso", "ScabbardR", CFrame.new(1.1, -0.3, 0.35) * A(rad(-143), 0, 0) } },
	-- 0.1.57 Phantom Edge: the twin blades + a third floating up behind the right shoulder, tip up (a phantom blade:
	-- see-through, violet glow; never held in the mouth)
	TriSword = { { "RightHand", "Sword", CFrame.new(0, -0.15, 0) * A(rad(-35), 0, 0) }, { "LeftHand", "SwordL", CFrame.new(0, -0.15, 0) * A(rad(-35), 0, 0) },
		{ "UpperTorso", "SwordF", CFrame.new(1.7, 1.3, 0.9) * A(0, 0, rad(-25)) * A(rad(90), 0, 0) },
		{ "LowerTorso", "Scabbard", CFrame.new(-1.1, -0.3, 0.35) * A(rad(-143), 0, 0) }, { "LowerTorso", "ScabbardR", CFrame.new(1.1, -0.3, 0.35) * A(rad(-143), 0, 0) } },
	Hammer = { { "RightHand", "Hammer", CFrame.new(0, -0.15, 0) } },
	StormBaton = { { "RightHand", "StormBaton", CFrame.new(0, -0.15, 0) } },
	Slingshot = { { "LeftHand", "Slingshot", CFrame.new(0, -0.15, 0) } },
	MedKit = { { "RightHand", "MedKit", CFrame.new(0, -0.45, -0.1) } },
	Knuckles = {},
	Shoes = {},
	Fists = {},
}
-- at rest (LowerTorso: x = right, -z = front; UpperTorso back = +z)
-- 0.1.372 Santoryu (owner, story names): the third blade between the teeth instead of the floating phantom (SwordM is
-- never named SwordF, so Controllers/PhantomBlade leaves it alone and it stays solid)
if StoryNames.On and StoryNames.SantoryuMouth then
	DRAWN.TriSword[3] = { "Head", "SwordM", SwordStyles.MouthGrip }
end
local HOLSTERED = {
	Sword = { { "LowerTorso", "SwordSheathed", CFrame.new(-1.1, -0.3, 0.35) * A(rad(-143), 0, 0) } },
	DualSword = { { "LowerTorso", "SwordSheathed", CFrame.new(-1.1, -0.3, 0.35) * A(rad(-143), 0, 0) }, { "LowerTorso", "SwordSheathedR", CFrame.new(1.1, -0.3, 0.35) * A(rad(-143), 0, 0) } },
	TriSword = { { "LowerTorso", "SwordSheathed", CFrame.new(-1.1, -0.3, 0.35) * A(rad(-143), 0, 0) }, { "LowerTorso", "SwordSheathedR", CFrame.new(1.1, -0.3, 0.35) * A(rad(-143), 0, 0) },
		{ "UpperTorso", "SwordSheathedB", CFrame.new(0, 0.1, 0.75) * A(0, 0, rad(40)) * A(rad(90), 0, 0) } }, -- the third across the back
	-- hammer on the back: head down toward the ground, handle up by the right shoulder (where the right hand grabs it)
	-- 0.1.93 (owner: the long Siege Maul's head sank into the ground): `true` = lifted until its lowest block is above the thighs (0.1.97)
	Hammer = { { "UpperTorso", "Hammer", CFrame.new(0.55, 0.75, 0.7) * A(0, 0, rad(-20)) * A(rad(-90), 0, 0) * A(0, 0, rad(90)), true } },
	StormBaton = { { "LowerTorso", "StormBatonPack", CFrame.new(1.12, -0.35, 0.05) * A(rad(-90), 0, 0) } },
	MedKit = { { "LowerTorso", "MedKit", CFrame.new(1.1, -0.35, -0.15) } },
	Slingshot = {},
	Knuckles = {},
	Shoes = {},
	Fists = {},
}
-- worn the whole time for these weapon types
local WORN = {
	Slingshot = { { "LowerTorso", "SlingBag", CFrame.new(-1.15, -0.55, 0.15) * A(0, rad(90), 0) } },
}

local lastUse = {} -- player -> os.clock() of the last attack

local function template(name)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Weapons")
	return folder and folder:FindFirstChild(name)
end

local function clear(char, tag)
	for _, c in ipairs(char:GetChildren()) do
		if c:GetAttribute(tag) then
			c:Destroy()
		end
	end
end

local function weld(model, limb)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = limb
			w.Part1 = p
			w.Parent = p
		end
	end
end

-- v0.25.104: swords are block models built from the equipped item's `blade` spec (every blade its own look)
local BLADE_MODE = { Sword = "drawn", SwordSheathed = "sheathed", Scabbard = "scabbard", SwordL = "drawn", SwordSheathedR = "sheathed", ScabbardR = "scabbard", SwordF = "drawn", SwordSheathedB = "sheathed", Hammer = "drawn",
	StormBaton = "drawn", StormBatonPack = "sheathed", SwordM = "drawn" } -- Hammer: only a hammer with a blade spec (0.1.97 Siege Maul); batons: the Seastone Jitte (0.1.238)

-- the Phantom Edge floating blade: see-through, no collisions, a violet glow
local function phantom(w)
	for _, part in ipairs(w:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Transparency = math.max(part.Transparency, 0.3)
			part.CastShadow = false
		end
	end
	local core = w.PrimaryPart or w:FindFirstChildWhichIsA("BasePart", true)
	if core then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(190, 150, 255)
		light.Range = 8
		light.Brightness = 1.2
		light.Parent = core
	end
end

local function mount(char, list, tag, spec, itemModel, wType)
	for _, m in ipairs(list or {}) do
		local limb = char:FindFirstChild(m[1])
		local mode = spec and BLADE_MODE[m[2]]
		-- 0.1.372: an item with its own model (Items `model`, e.g. Kabuto) replaces its type's model
		-- 0.1.399: and its folded pack (<model>Pack, e.g. ClimaTactPack) replaces the type pack when holstered
		local tpl = not mode and ((itemModel and m[2] == wType and template(itemModel))
			or (itemModel and m[2] == wType .. "Pack" and template(itemModel .. "Pack")) or template(m[2]))
		if limb and (tpl or mode) then
			local w = mode and BladeModel.Build(spec, mode) or tpl:Clone()
			w.Name = tag .. "_" .. m[2]
			w:SetAttribute(tag, m[2])
			w:PivotTo(limb.CFrame * m[3])
			local hip = m[4] and char:FindFirstChild("LowerTorso")
			if hip then
				local low = math.huge
				for _, p in ipairs(w:GetDescendants()) do
					if p:IsA("BasePart") then
						local c, s = p.CFrame, p.Size / 2
						low = math.min(low, p.Position.Y - math.abs(c.RightVector.Y) * s.X - math.abs(c.UpVector.Y) * s.Y - math.abs(c.LookVector.Y) * s.Z)
					end
				end
				local knee = hip.Position.Y - 1.1 -- 0.1.97: upper thigh (knee height still read as low)
				if low < knee then
					w:PivotTo(w:GetPivot() + Vector3.new(0, knee - low, 0))
				end
			end
			if m[2] == "SwordF" then
				phantom(w)
			end
			weld(w, limb)
			w.Parent = char
		end
	end
end

-- the satchel strap: two thin bands over the right shoulder, diagonally across chest and back to the left hip
local function strap(char)
	local torso = char:FindFirstChild("UpperTorso")
	if not torso then
		return
	end
	local folder = Instance.new("Model")
	folder.Name = "GVGear_Strap"
	folder:SetAttribute("GVGear", "Strap")
	for _, z in ipairs({ -0.53, 0.53 }) do
		local band = Instance.new("Part")
		band.Name = "Strap"
		band.Size = Vector3.new(0.32, 2.5, 0.08)
		band.Color = Color3.fromRGB(110, 70, 42)
		band.Material = Enum.Material.Fabric
		-- one strap seen from front and back runs the same way (right shoulder -> left hip): same angle on both
		-- bands (v0.25.8, owner: the front one was mirrored and pointed away from the satchel)
		band.CFrame = torso.CFrame * CFrame.new(-0.05, -0.05, z) * A(0, 0, rad(-38))
		band.Parent = folder
	end
	weld(folder, torso)
	folder.Parent = char
end

-- the equipped weapon's item id + its blade spec (nil for non-swords)
local function equipped(player)
	local p = player and R.DataService.Get(player)
	local uid = p and p.equipment and p.equipment.weapon
	local e = uid and Formulas.FindItem(p, uid)
	local def = e and ItemDB.ForEntry(e)
	return e and e.id or "", def and def.blade, def and def.model
end

-- put the right things where they belong for this character's weapon type and state
local function dress(char, wType, out, npc)
	clear(char, "GVWeapon")
	-- 0.1.431: npc = { spec, model } for a crew sailor (Services/CrewBody): no player, no equipped item
	local id, spec, itemModel
	if npc then
		id, spec, itemModel = "", npc.spec, npc.model
	else
		id, spec, itemModel = equipped(Players:GetPlayerFromCharacter(char))
	end
	local list = out and DRAWN[wType] or HOLSTERED[wType]
	-- 0.1.90 (owner: boss weapons hung oddly at the hip): no scabbard for these forms. Claws stay worn on the hands;
	-- axes / saw blades rest across the back (a second one crosses it), like the Phantom Edge third blade
	local form = spec and spec.form
	if not out and form == "Claw" then
		list = {}
		for _, m in ipairs(DRAWN[wType] or {}) do
			if m[1] == "RightHand" or m[1] == "LeftHand" then
				table.insert(list, m)
			end
		end
	elseif not out and (form == "Axe" or form == "Saw") then
		-- 0.1.92: the last turn lays the flat against the back (it stuck out edge-first before). 0.1.99 (owner): the
		-- handle points up over the RIGHT shoulder (the head rests by the left hip), so the right hand reaches for it;
		-- a second one (Twin Blades) mirrors it over the left shoulder. Checked in back-view pose renders.
		list = { { "UpperTorso", "SwordSheathedB", CFrame.new(0, 0.1, 0.68) * A(0, 0, rad(-40)) * A(rad(-90), 0, 0) * A(0, 0, rad(-90)) } }
		if wType ~= "Sword" then
			table.insert(list, { "UpperTorso", "SwordSheathedR", CFrame.new(0, 0.1, 0.8) * A(0, 0, rad(40)) * A(rad(-90), 0, 0) * A(0, 0, rad(90)) })
		end
	elseif not out and form == "Jitte" then
		-- 0.1.238: the Seastone Jitte hangs through the belt at the right hip, tip down and back (the sword's angle, mirrored)
		list = { { "LowerTorso", "StormBatonPack", CFrame.new(1.08, -0.3, 0.3) * A(rad(-143), 0, 0) } }
	elseif not out and wType == "StormBaton" and not itemModel and not spec then
		-- 0.1.428 (owner: "it is a Wooden Staff"): a plain wooden pole cannot fold into the steel 3-piece belt pack, so it
		-- rides across the back like the third sword (centred: the pivot sits on the grip, 0.15 of its 5.4 length
		-- off centre toward the handle end, +Z), lifted above the thighs. Clima-Tacts keep their own folded packs.
		list = { { "UpperTorso", "StormBaton", CFrame.new(0, 0.1, 0.72) * A(0, 0, rad(40)) * A(rad(90), 0, 0) * CFrame.new(0, 0, 0.81), true } }
	end
	mount(char, list, "GVWeapon", spec, itemModel, wType)
	char:SetAttribute("WeaponItem", id) -- UI.CharacterView reads it to hold the same blade
	char:SetAttribute("Weapon", wType)
	char:SetAttribute("WeaponOut", out == true)
end

-- 0.1.431 (owner: crew fight like players): a crew sailor's rig carries its profession weapon the player way: drawn in
-- the hands while fighting, holstered on the body when calm, worn gear (the Gunner's sling bag) always
function WS.DressNpc(char, wType, out, npc)
	dress(char, wType, out, npc or {})
	if char:GetAttribute("GearFor") ~= wType then
		char:SetAttribute("GearFor", wType)
		mount(char, WORN[wType], "GVGear")
	end
end

local function wearGear(char, wType)
	if char:GetAttribute("GearFor") == wType then
		return
	end
	clear(char, "GVGear")
	mount(char, WORN[wType], "GVGear")
	if wType == "Slingshot" then
		strap(char)
	end
	char:SetAttribute("GearFor", wType)
end

-- v0.25.14 (owner): equipped headgear / armor / accessory show on the character as welded voxel blocks.
-- Entries: { limb, size (x limb size), offset (x limb size), color }. The voxel head is "VoxelHead" (Head is hidden);
-- hats sit above the hair (offsets > 0.5 of the head).
-- worn gear models live in Config/Accessories (v0.25.32: shared with the monsters that drop them)
local Accessory = require(ReplicatedStorage.Shared.Modules.Accessory)
local OUTFIT = Accessory.Cfg

local function wearOutfit(char, p)
	local ids = {}
	-- v0.25.36 (owner): vanity per piece (settings.hiddenGear[itemId] = true hides that one), set in its Bag detail
	local hidden = p.settings and p.settings.hiddenGear or {}
	for _, slot in ipairs({ "headgear", "armor", "accessory" }) do
		local uid = p.equipment and p.equipment[slot]
		local e = uid and Formulas.FindItem(p, uid)
		if e and OUTFIT[e.id] and not hidden[e.id] then
			table.insert(ids, e.id)
		end
	end
	local key = table.concat(ids, ",")
	if char:GetAttribute("OutfitKey") == key then
		return
	end
	clear(char, "GVOutfit")
	for _, id in ipairs(ids) do
		Accessory.Wear(char, id)
	end
	char:SetAttribute("OutfitKey", key)
end

-- rebuild the worn pieces now (equip / unequip / vanity), not on the next 1 s sync: the Bag statue copies them
function WS.RefreshOutfit(player)
	local char = player.Character
	local p = R.DataService.Get(player)
	if char and p then
		pcall(wearOutfit, char, p)
	end
end

local function typeOf(player)
	return WeaponInfo.TypeOf(R.DataService.Get(player))
end

-- called on every basic attack / skill: weapon into the hands (or swap it if the class changed)
function WS.Draw(player, wType)
	local char = player.Character
	if not char or not wType then
		return
	end
	lastUse[player] = os.clock()
	wearGear(char, WeaponInfo.ClassWeapon(R.DataService.Get(player)))
	if char:GetAttribute("WeaponOut") and char:GetAttribute("Weapon") == wType then
		return
	end
	dress(char, wType, true)
	-- the draw moment (the folded staff snaps out to full length, blades come out of the scabbard...)
	local root = char:FindFirstChild("HumanoidRootPart")
	if root then
		Net.FX("WeaponDraw", { char = char, weapon = wType, pos = root.Position }, root.Position, 150)
	end
end

function WS.Holster(player)
	lastUse[player] = nil
	local char = player.Character
	if char then
		dress(char, typeOf(player), false)
	end
end

function WS.Init(registry)
	R = registry
end

function WS.Start()
	Players.PlayerRemoving:Connect(function(p)
		lastUse[p] = nil
	end)
	-- every second: put weapons away after a calm spell, and keep holstered gear in sync with class / equipment
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for _, p in ipairs(Players:GetPlayers()) do
				local char = p.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if char and hum and hum.Health > 0 and char:FindFirstChild("LowerTorso") and R.DataService.Get(p) then
					local wType = typeOf(p)
					local t = lastUse[p]
					if t and now - t > HOLSTER_AFTER then
						lastUse[p] = nil
						dress(char, wType, false)
					elseif not t and (char:GetAttribute("Weapon") ~= wType or char:GetAttribute("WeaponOut") == nil or char:GetAttribute("WeaponItem") ~= (equipped(p))) then
						dress(char, wType, false) -- fresh character, class switch or new weapon equipped
					end
					pcall(wearGear, char, WeaponInfo.ClassWeapon(R.DataService.Get(p)))
					pcall(wearOutfit, char, R.DataService.Get(p))
				end
			end
		end
	end)
end

return WS
