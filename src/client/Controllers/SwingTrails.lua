-- SwingTrails (0.1.44, owner: "attacks should leave a trail from what hits: the fist for a punch, the leg for a kick,
-- the blade for a sword; several layers so it looks good"). Watches every character's Animator (players and
-- humanoid monsters, also other players' replicated tracks): when an attack clip (Config/AnimClips with a `strike`)
-- starts, the limb that does the hitting is read from the clip data itself (the arm / leg group that turns the most
-- just before the strike frame), and three layers ride on it from the wind-up to just after the strike:
--   1. a thin white-hot core trail, 2. a wide soft trail in the attack's color, 3. pixel sparks shed by the tip.
-- A sword / hammer / baton held in that hand traces its blade instead of the fist. Shots keep VFX's own ball trails.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local Anim = require(ReplicatedStorage.Shared.Modules.Anim)
local Ids = require(ReplicatedStorage.Shared.Config.Animations)
local Textures = require(ReplicatedStorage.Shared.Config.Textures)

local SwingTrails = {}
local Clips = Anim.Clips
local RANGE = 160 -- studs from the camera

local nameById = {}
for name, id in pairs(Ids) do
	nameById[tostring(id)] = name
end

-- color by the clip's family (prefix before "_")
local COLORS = {
	Brawler = Color3.fromRGB(255, 170, 110), Fists = Color3.fromRGB(255, 190, 140), Cook = Color3.fromRGB(255, 200, 90),
	Sword = Color3.fromRGB(170, 220, 255), Dual = Color3.fromRGB(140, 255, 220), Hammer = Color3.fromRGB(255, 210, 120), Baton = Color3.fromRGB(200, 150, 255),
	Doctor = Color3.fromRGB(255, 130, 200), Bounce = Color3.fromRGB(255, 120, 120), Blaze = Color3.fromRGB(255, 130, 50),
	Haze = Color3.fromRGB(220, 220, 230), Shield = Color3.fromRGB(140, 230, 255), Split = Color3.fromRGB(200, 170, 255),
	Slick = Color3.fromRGB(120, 200, 120), Heavy = Color3.fromRGB(255, 235, 200),
}
local DEFAULT = Color3.fromRGB(235, 240, 255)

local GROUPS = {
	{ "RightHand", { RightUpperArm = 1, RightLowerArm = 0.6 } },
	{ "LeftHand", { LeftUpperArm = 1, LeftLowerArm = 0.6 } },
	{ "RightFoot", { RightUpperLeg = 1, RightLowerLeg = 0.6 } },
	{ "LeftFoot", { LeftUpperLeg = 1, LeftLowerLeg = 0.6 } },
}

local function poseAt(keys, part, t)
	local a, b = keys[1], keys[#keys]
	for i = 1, #keys - 1 do
		if keys[i].t <= t and keys[i + 1].t >= t then
			a, b = keys[i], keys[i + 1]
			break
		end
	end
	local pa = a.pose[part] or { 0, 0, 0 }
	local pb = b.pose[part] or { 0, 0, 0 }
	local k = b.t > a.t and math.clamp((t - a.t) / (b.t - a.t), 0, 1) or 0
	return pa[1] + (pb[1] - pa[1]) * k, pa[2] + (pb[2] - pa[2]) * k, pa[3] + (pb[3] - pa[3]) * k
end

-- which hand / foot lands the blow: the limb group that turns most in the 0.15 s before the strike frame
local limbCache = {}
function SwingTrails.StrikeLimb(name)
	if limbCache[name] ~= nil then
		return limbCache[name]
	end
	local clip = Clips[name]
	local best, bestV = false, 8 -- under 8 degrees of motion: nothing swings (a stance, a buff pose)
	if clip and clip.keys and #clip.keys > 1 and clip.strike then
		local t1 = clip.strike
		local t0 = math.max(0, t1 - 0.15)
		for _, g in ipairs(GROUPS) do
			local v = 0
			for part, w in pairs(g[2]) do
				local x0, y0, z0 = poseAt(clip.keys, part, t0)
				local x1, y1, z1 = poseAt(clip.keys, part, t1)
				v += (math.abs(x1 - x0) + math.abs(y1 - y0) + math.abs(z1 - z0)) * w
			end
			if v > bestV then
				best, bestV = g[1], v
			end
		end
	end
	limbCache[name] = best
	return best
end

local function attach(parentPart, pos)
	local a = Instance.new("Attachment")
	a.Name = "GVSwing"
	a.Position = pos
	a.Parent = parentPart
	return a
end

local function trail(a0, a1, color, life, transp, faceCam, width)
	local t = Instance.new("Trail")
	t.Name = "GVSwingTrail"
	t.Attachment0, t.Attachment1 = a0, a1
	t.Color = ColorSequence.new(color)
	t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, transp), NumberSequenceKeypoint.new(1, 1) })
	t.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, width or 0.25) })
	t.Lifetime = life
	t.LightEmission = 1
	t.LightInfluence = 0
	t.FaceCamera = faceCam
	t.MinLength = 0.05
	t.Enabled = false
	t.Parent = a0.Parent
	return t
end

-- the weapon model held in that hand (WeaponService mounts GVWeapon_<name> drawn in the hands; Dual Katana = one per hand)
local function heldWeapon(char, limb)
	local hand = (limb == "RightHand" or limb == "LeftHand") and char:FindFirstChild(limb)
	if not hand then
		return nil
	end
	local best, bestCf, bestSize, bestD
	for _, c in ipairs(char:GetChildren()) do
		local name = c:GetAttribute("GVWeapon")
		if c:IsA("Model") and name and not tostring(name):find("Scabbard") and not tostring(name):find("Sheathed") then
			local ok, cf, size = pcall(c.GetBoundingBox, c)
			local d = ok and (cf.Position - hand.Position).Magnitude
			if d and d < size.Magnitude and (not bestD or d < bestD) then
				best, bestCf, bestSize, bestD = c, cf, size, d
			end
		end
	end
	return best, bestCf, bestSize
end

local function onTrack(char, track)
	local anim = track.Animation
	if not anim then
		return
	end
	local name = Clips[anim.Name] and anim.Name or nameById[string.match(anim.AnimationId or "", "%d+") or ""]
	local clip = name and Clips[name]
	if not clip or not clip.strike or clip.rig ~= "R15" then
		return
	end
	local limbName = SwingTrails.StrikeLimb(name)
	local cam = workspace.CurrentCamera
	local root = char:FindFirstChild("HumanoidRootPart")
	if not limbName or not root or not cam or (cam.CFrame.Position - root.Position).Magnitude > RANGE then
		return
	end
	local limb = char:FindFirstChild(limbName)
	if not limb then
		return
	end
	local color = COLORS[string.match(name, "^(%a+)_") or ""] or DEFAULT
	task.defer(function()
		local speed = math.max(0.2, track.Speed > 0 and track.Speed or 1)
		local strikeT = clip.strike / speed
		local startT = math.max(0, strikeT - 0.17 / speed)
		local endT = strikeT + 0.07
		local made = {}
		local cores, glows = {}, {}
		local weapon, wcf, wsize = heldWeapon(char, limbName)
		local tipA
		if weapon then
			-- the blade's long axis, from a third of the way up to the tip (the end farther from the hand)
			local axis = wsize.X >= wsize.Y and wsize.X >= wsize.Z and wcf.RightVector * wsize.X
				or (wsize.Y >= wsize.Z and wcf.UpVector * wsize.Y or wcf.LookVector * wsize.Z)
			local p1, p2 = wcf.Position + axis / 2, wcf.Position - axis / 2
			if (p1 - limb.Position).Magnitude < (p2 - limb.Position).Magnitude then
				p1, p2 = p2, p1
			end
			local tip = limb.CFrame:PointToObjectSpace(p1)
			local base = limb.CFrame:PointToObjectSpace(p2:Lerp(p1, 0.3))
			local a0, a1 = attach(limb, base), attach(limb, tip)
			local g0, g1 = attach(limb, base:Lerp(tip, -0.15)), attach(limb, tip + (tip - base).Unit * 0.6)
			made = { a0, a1, g0, g1 }
			table.insert(cores, trail(a0, a1, Color3.new(1, 1, 1), 0.13, 0.05, false, 0.5))
			table.insert(glows, trail(g0, g1, color, 0.26, 0.45, false, 0.1))
			tipA = a1
		else
			-- fist / foot: camera-facing ribbons (a straight jab moves along the arm, so the width cannot come from it)
			local a0, a1 = attach(limb, Vector3.new(-0.32, 0, 0)), attach(limb, Vector3.new(0.32, 0, 0))
			local g0, g1 = attach(limb, Vector3.new(-0.85, 0, 0)), attach(limb, Vector3.new(0.85, 0, 0))
			made = { a0, a1, g0, g1 }
			table.insert(cores, trail(a0, a1, Color3.new(1, 0.97, 0.9), 0.11, 0.1, true, 0.3))
			table.insert(glows, trail(g0, g1, color, 0.22, 0.5, true, 0.05))
			tipA = attach(limb, Vector3.zero)
			table.insert(made, tipA)
		end
		-- pixel sparks shed along the path
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "GVSwingSparks"
		pe.Texture = Textures.px_square or Textures.px_sparkle
		pe.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
		pe.LightEmission = 1
		pe.LightInfluence = 0
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0) })
		pe.Transparency = NumberSequence.new(0.1, 1)
		pe.Lifetime = NumberRange.new(0.18, 0.32)
		pe.Speed = NumberRange.new(1, 4)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Drag = 6
		pe.Rate = 0
		pe.Parent = tipA
		task.wait(startT)
		if not char.Parent then
			return
		end
		for _, t in ipairs(cores) do
			t:Clear()
			t.Enabled = true
		end
		for _, t in ipairs(glows) do
			t:Clear()
			t.Enabled = true
		end
		pe.Rate = 70
		task.wait(endT - startT)
		for _, t in ipairs(cores) do
			t.Enabled = false
		end
		for _, t in ipairs(glows) do
			t.Enabled = false
		end
		pe.Rate = 0
		pe:Emit(6)
		for _, a in ipairs(made) do
			Debris:AddItem(a, 0.5) -- the trails and sparks are children: they fade out first
		end
	end)
end

local watched = setmetatable({}, { __mode = "k" })
local function watch(char)
	if typeof(char) ~= "Instance" or watched[char] then
		return
	end
	watched[char] = true
	task.spawn(function()
		local hum = char:WaitForChild("Humanoid", 10)
		local animator = hum and hum:WaitForChild("Animator", 10)
		if animator then
			animator.AnimationPlayed:Connect(function(track)
				pcall(onTrack, char, track)
			end)
		end
	end)
end

function SwingTrails.Start()
	local function onPlayer(pl)
		if pl.Character then
			watch(pl.Character)
		end
		pl.CharacterAdded:Connect(watch)
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		onPlayer(pl)
	end
	Players.PlayerAdded:Connect(onPlayer)
	-- humanoid (R15) monsters swing player clips too (MonsterLooks attack clips)
	local function mob(m)
		if m:IsA("Model") and m:GetAttribute("R15Mob") then
			watch(m)
		end
	end
	task.spawn(function()
		local folder = workspace:WaitForChild("Monsters", 600)
		if not folder then
			return
		end
		for _, m in ipairs(folder:GetChildren()) do
			mob(m)
		end
		folder.ChildAdded:Connect(function(m)
			task.wait(0.5) -- attributes arrive with the model, the rig a moment later
			mob(m)
		end)
	end)
	for _, m in ipairs(CollectionService:GetTagged("ShipCrew")) do
		mob(m)
	end
end

return SwingTrails
