-- TokiCoat (0.1.271, owner 8 Dec 2026, task 4): Armament Toki's coat. While a player's Armament is switched on
-- (character attribute TokiArmament, TokiService) every client draws a glossy black shell with a white shine over what
-- that player fights with (owner's ref: a black-coated arm with white highlights):
--   swords (and the bladed hammers / batons)  = the blade parts (BladeModel "Blade" / "Edge")
--   other melee weapons                         = the whole weapon in hand
--   Fist Style / bare hands                     = both forearms + hands
--   Leg Style                                   = both shins + feet
--   ranged weapons                              = the shots (Controllers/VFX coats the shot parts while VFX.coatShots)
-- No colored edge yet (owner: that comes with "Armament Toki v2"). Shells are local, anchored copies that follow their
-- part every frame (BulkMoveTo); they hide with the part (first person). The weapon models are re-mounted by the
-- server (WeaponService) when drawn / holstered: ChildAdded / ChildRemoved rebuild the coat.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TokiCfg = require(ReplicatedStorage.Shared.Config.Toki)
local Tex = require(ReplicatedStorage.Shared.Config.Textures)

local Coat = {}
local C = TokiCfg.Toggle.Armament.Coat
local ARMS = { "RightHand", "RightLowerArm", "LeftHand", "LeftLowerArm" }
local LEGS = { "RightFoot", "RightLowerLeg", "LeftFoot", "LeftLowerLeg" }
local RANGED = { Slingshot = true, MedKit = true }
local BLADE_PART = { Blade = true, Edge = true }

local folder
local coats = {} -- char -> { shells = { { src, shell } }, pending }

local function clear(char)
	local c = coats[char]
	if c then
		for _, s in ipairs(c.shells) do
			s[2]:Destroy()
		end
		c.shells = {}
	end
end

local function shellOf(src)
	local s
	if src:IsA("MeshPart") then
		s = src:Clone()
		s:ClearAllChildren()
		pcall(function()
			s.TextureID = ""
		end)
	else
		s = Instance.new("Part")
		if src:IsA("Part") then
			s.Shape = src.Shape
		end
	end
	s.Name = "ArmamentCoat"
	s.Anchored = true
	s.CanCollide, s.CanQuery, s.CanTouch, s.CastShadow = false, false, false, false
	s.Massless = true
	s.Size = src.Size * C.Grow
	s.CFrame = src.CFrame
	s.Material = Enum.Material.SmoothPlastic
	s.Reflectance = C.Reflectance
	s.Color = Color3.new(1, 1, 1) -- hardens from white to black (Coat.Build tweens it)
	s.Transparency = 0.2
	s.TopSurface, s.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	return s
end

-- the part a block is welded to (WeldConstraint / Weld / Motor6D inside it)
local function weldTarget(p)
	for _, w in ipairs(p:GetChildren()) do
		if w:IsA("WeldConstraint") or w:IsA("JointInstance") then
			local o = (w.Part0 == p) and w.Part1 or w.Part0
			if o then
				return o
			end
		end
	end
	return nil
end

-- what to coat on this character for its weapon type
local function targets(char)
	local list = {}
	local wType = char:GetAttribute("Weapon")
	local drawn = false
	for _, m in ipairs(char:GetChildren()) do
		if m:IsA("Model") and string.sub(m.Name, 1, 9) == "GVWeapon_" and not string.find(m.Name, "Scabbard", 1, true) and not string.find(m.Name, "Sheathed", 1, true) then
			drawn = true
			if not RANGED[wType] then
				local blades = {}
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") and BLADE_PART[p.Name] then
						table.insert(blades, p)
					end
				end
				if #blades == 0 then
					for _, p in ipairs(m:GetDescendants()) do
						if p:IsA("BasePart") and p.Transparency < 0.9 then
							table.insert(blades, p)
						end
					end
				end
				for _, p in ipairs(blades) do
					table.insert(list, p)
				end
			end
		end
	end
	-- bare hands / Fist Style coat the forearms, Leg Style the shins (also a gunner's fists when nothing is drawn)
	local limbs = (wType == "Shoes") and LEGS or ((wType == nil or wType == "Fists" or wType == "Knuckles" or not drawn) and ARMS or nil)
	if not limbs then
		return list
	end
	-- 0.1.274 (Studio check): voxel avatars hide the R15 limbs (Transparency 1) and draw welded blocks over them
	-- (VoxelBody arms / thumbs / boots, outfit pieces): coat whatever visible block is welded to those limbs
	local set = {}
	for _, n in ipairs(limbs) do
		set[n] = true
	end
	local found = false
	for _, p in ipairs(char:GetDescendants()) do
		if p:IsA("BasePart") and p.Parent ~= char and p.Transparency < 0.9 then
			local m = p:FindFirstAncestorWhichIsA("Model")
			if not (m and string.sub(m.Name, 1, 9) == "GVWeapon_") then
				local t = weldTarget(p)
				if t and t.Parent == char and set[t.Name] then
					table.insert(list, p)
					found = true
				end
			end
		end
	end
	if not found then
		for _, n in ipairs(limbs) do
			local p = char:FindFirstChild(n)
			if p and p:IsA("BasePart") then
				table.insert(list, p)
			end
		end
	end
	return list
end

local function glint(shell)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = Tex.sparkle or Tex.px_sparkle or ""
	pe.Color = ColorSequence.new(Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.55), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new(0.1, 0.6)
	pe.Lifetime = NumberRange.new(0.25, 0.4)
	pe.Speed = NumberRange.new(0)
	pe.Rotation = NumberRange.new(0, 90)
	pe.Rate = 2.5
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	pe.Parent = shell
end

function Coat.Build(char)
	clear(char)
	if not char.Parent or char:GetAttribute("TokiArmament") ~= true then
		return
	end
	local c = coats[char]
	local fresh = not c.was
	c.was = true
	for i, src in ipairs(targets(char)) do
		local s = shellOf(src)
		s.Parent = folder
		if i % 2 == 1 then
			glint(s)
		end
		table.insert(c.shells, { src, s })
		if fresh then
			-- the hardening: white-hot for a blink, then the gloss black spreads (a beat later on the farther parts)
			TweenService:Create(s, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.03 * i), { Color = C.Color, Transparency = 0 }):Play()
		else
			s.Color, s.Transparency = C.Color, 0
		end
	end
end

local function schedule(char)
	local c = coats[char]
	if not c or c.pending then
		return
	end
	c.pending = true
	task.delay(0.05, function()
		c.pending = false
		if coats[char] then
			if char:GetAttribute("TokiArmament") ~= true then
				c.was = false
			end
			Coat.Build(char)
		end
	end)
end

local function watch(char)
	if coats[char] then
		return
	end
	coats[char] = { shells = {} }
	char:GetAttributeChangedSignal("TokiArmament"):Connect(function()
		schedule(char)
	end)
	char:GetAttributeChangedSignal("Weapon"):Connect(function()
		schedule(char)
	end)
	char.ChildAdded:Connect(function(ch)
		if ch:IsA("Model") then
			schedule(char)
		end
	end)
	char.ChildRemoved:Connect(function(ch)
		if ch:IsA("Model") then
			schedule(char)
		end
	end)
	char.AncestryChanged:Connect(function()
		if not char.Parent then
			clear(char)
			coats[char] = nil
		end
	end)
	schedule(char)
end

function Coat.Start()
	folder = Instance.new("Folder")
	folder.Name = "ArmamentCoats"
	folder.Parent = workspace
	local function hook(pl)
		pl.CharacterAdded:Connect(watch)
		if pl.Character then
			watch(pl.Character)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, pl in ipairs(Players:GetPlayers()) do
		hook(pl)
	end
	-- follow: every shell sits on its part each frame
	local parts, cfs = {}, {}
	RunService.RenderStepped:Connect(function()
		table.clear(parts)
		table.clear(cfs)
		for _, c in pairs(coats) do
			for _, s in ipairs(c.shells) do
				local src, shell = s[1], s[2]
				if src.Parent then
					table.insert(parts, shell)
					table.insert(cfs, src.CFrame)
					local hidden = src.LocalTransparencyModifier > 0.5 or src.Transparency > 0.9
					shell.LocalTransparencyModifier = hidden and 1 or 0
				end
			end
		end
		if #parts > 0 then
			workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

-- Controllers/VFX: a shot part fired by a coated player
function Coat.Shot(p)
	p.Color = C.Color
	p.Material = Enum.Material.SmoothPlastic
	p.Reflectance = C.Reflectance
end

return Coat
