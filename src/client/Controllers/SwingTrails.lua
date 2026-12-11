-- SwingTrails (0.1.44; rebuilt 0.1.122, owner: "trails must follow each weapon's real swing, basic attacks AND skills,
-- come from the weapon itself, and look layered and premium"). Watches every character's Animator (players, humanoid
-- monsters, crew; other players' replicated tracks too). When an attack clip starts, Shared/Modules/SwingPlan says what
-- strikes (the blade in the hand, or the fist / foot for Fist Style, Leg Style and fruits) and the clip-time windows of
-- the CUTS (wind-up and recovery draw nothing; spins and flurries draw every pass). Each frame the track's
-- TimePosition is read, so hitstop, swing speed and crossfades all stay in sync with the real animation.
-- Layers per cut:
--   1. a thin white-hot core trail on the edge, 2. the slash color trail (the WEAPON MODEL's own color: its blade spec
--   accent / most colorful part; class color for fists and feet), 3. a soft wide haze, 4. pixel sparks shed by the tip,
--   5. an ARC FLASH when the cut ends: a crescent (white core + colored rim) drawn along the exact path the tip took,
--   that blooms and fades, 6. a GROUND WAVE on heavy hits and finishers (SwingPlan `wave`, heavy / AoE skills): a shock
--   ring on the floor + a dust wave in the ground's own color + kicked-up blocks.
-- Shots keep VFX's own ball trails (`trail = false` clips).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local Anim = require(ReplicatedStorage.Shared.Modules.Anim)
local Plan = require(ReplicatedStorage.Shared.Modules.SwingPlan)
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local ItemDB = require(ReplicatedStorage.Shared.Modules.ItemDB)
local Ids = require(ReplicatedStorage.Shared.Config.Animations)
local ClassesCfg = require(ReplicatedStorage.Shared.Config.Classes)
local Settings = require(script.Parent.Settings)
local Voxels = require(script.Parent.Voxels)

local SwingTrails = {}
local Clips = Anim.Clips
local RANGE = 160 -- studs from the camera
SwingTrails.Stats = { swings = 0, cuts = 0, arcs = 0, waves = 0, last = "-" }
-- 0.1.237 hit feedback: the way each character's last swing was moving at its strike frame (Controllers/HitFX cuts
-- the sword slash through the target along it). char -> { dir = unit world vector, color, blade, at = os.clock(), tip }
local lastCut = setmetatable({}, { __mode = "k" })
function SwingTrails.LastCut(char, maxAge)
	local c = char and lastCut[char]
	if c and os.clock() - c.at <= (maxAge or 0.45) then
		return c
	end
	return nil
end

-- pixel twins of the VFX textures (v0.24 voxel / pixel FX), like Controllers/VFX
local Tex = {}
do
	local raw = require(ReplicatedStorage.Shared.Config.Textures)
	for k, v in pairs(raw) do
		Tex[k] = raw["px_" .. k] or v
	end
end

local nameById = {}
for name, id in pairs(Ids) do
	nameById[tostring(id)] = name
end

-- fist / foot / fruit color by the clip's family (prefix before "_"); weapons use the model's own color
local COLORS = {
	Brawler = Color3.fromRGB(255, 170, 110), Fists = Color3.fromRGB(255, 190, 140), Cook = Color3.fromRGB(255, 200, 90),
	Sword = Color3.fromRGB(170, 220, 255), Dual = Color3.fromRGB(140, 255, 220), Hammer = Color3.fromRGB(255, 210, 120), Baton = Color3.fromRGB(200, 150, 255),
	Doctor = Color3.fromRGB(255, 130, 200), Med = Color3.fromRGB(150, 235, 170), Bounce = Color3.fromRGB(255, 120, 120), Blaze = Color3.fromRGB(255, 130, 50),
	Haze = Color3.fromRGB(220, 220, 230), Shield = Color3.fromRGB(140, 230, 255), Split = Color3.fromRGB(200, 170, 255),
	Slick = Color3.fromRGB(255, 220, 120), Heavy = Color3.fromRGB(255, 235, 200), Skill = Color3.fromRGB(235, 240, 255),
}
local DEFAULT = Color3.fromRGB(235, 240, 255)
local WHITE = Color3.new(1, 1, 1)

local function quality()
	local q = Settings.Values and Settings.Values.quality
	return (q == "Low" and 0.35) or (q == "Medium" and 0.7) or (q == "Ultra" and 1.3) or 1
end

-- ===== weapon color: the weapon model's own color, pushed bright enough to glow =====
local function glowify(c, minSat)
	local h, s, v = c:ToHSV()
	if s < 0.04 then
		h = 0.58 -- plain gray steel: a cool steel glow
	end
	return Color3.fromHSV(h, math.clamp(s * 1.3, minSat or 0.18, 0.85), math.max(v, 0.95))
end

-- the most colorful of a set of colors (dark ones and grays lose), else nil
local function mostColorful(list)
	local best, bestScore
	for _, e in ipairs(list) do
		local _, s, v = e[1]:ToHSV()
		local score = (s >= 0.22 and v >= 0.3) and s * (0.4 + v) * (e[2] or 1) or nil
		if score and (not bestScore or score > bestScore) then
			best, bestScore = e[1], score
		end
	end
	return best
end

local function hex(h)
	local ok, c = pcall(Color3.fromHex, tostring(h or ""))
	return ok and c or nil
end

local colorCache = setmetatable({}, { __mode = "k" })
local function weaponColor(char, model)
	if model and colorCache[model] then
		return colorCache[model]
	end
	local c
	-- swords are built from the item's blade spec: its accent (wrap / guard / pommel / glowing edge) is its color
	local id = char:GetAttribute("WeaponItem")
	local def = id and id ~= "" and ItemDB.Get(id)
	local spec = def and def.blade
	if spec then
		local pick = mostColorful({
			{ hex(spec.wrap), 1.2 }, { hex(spec.guard), 1 }, { hex(spec.pommel), 0.8 },
			{ hex(spec.edge), spec.glow and 1.6 or 0.7 }, { hex(spec.blade), 0.9 }, { hex(spec.wrap2), 0.6 },
		})
		c = glowify(pick or hex(spec.edge) or hex(spec.blade) or DEFAULT, pick and 0.35 or 0.18)
	elseif model then
		-- a template model (hammer, baton...): its most colorful sizeable block, else its biggest one
		local list, biggest, bigV = {}, nil, 0
		for _, p in ipairs(model:GetDescendants()) do
			if p:IsA("BasePart") and p.Transparency < 0.9 then
				local vol = p.Size.X * p.Size.Y * p.Size.Z
				table.insert(list, { p.Color, math.sqrt(vol) * (p.Material == Enum.Material.Neon and 3 or 1) })
				if vol > bigV then
					biggest, bigV = p.Color, vol
				end
			end
		end
		local pick = mostColorful(list)
		c = glowify(pick or biggest or DEFAULT, pick and 0.35 or 0.18)
	end
	c = c or DEFAULT
	if model then
		colorCache[model] = c
	end
	return c
end

-- ===== the weapon in a hand (WeaponService mounts GVWeapon_<name> models welded to the hand) =====
local function heldWeapon(char, limb)
	local best, bestD
	for _, c in ipairs(char:GetChildren()) do
		local tag = c:GetAttribute("GVWeapon")
		if c:IsA("Model") and tag and not tostring(tag):find("Scabbard") and not tostring(tag):find("Sheathed") and tag ~= "SwordF" then
			local ok, cf, size = pcall(c.GetBoundingBox, c)
			local d = ok and (cf.Position - limb.Position).Magnitude
			if d and d < size.Magnitude * 0.75 + 0.5 and (not bestD or d < bestD) then
				best, bestD = c, d
			end
		end
	end
	return best
end

-- the blade's grip end and striking end in the HAND's space (the end farther from the hand strikes)
local function bladeLine(limb, model)
	local ok, wcf, wsize = pcall(model.GetBoundingBox, model)
	if not ok then
		return nil
	end
	local axis = wsize.X >= wsize.Y and wsize.X >= wsize.Z and wcf.RightVector * wsize.X
		or (wsize.Y >= wsize.Z and wcf.UpVector * wsize.Y or wcf.LookVector * wsize.Z)
	local p1, p2 = wcf.Position + axis / 2, wcf.Position - axis / 2
	if (p1 - limb.Position).Magnitude < (p2 - limb.Position).Magnitude then
		p1, p2 = p2, p1
	end
	return limb.CFrame:PointToObjectSpace(p2), limb.CFrame:PointToObjectSpace(p1)
end

-- before the server's draw has replicated (the first swing): where the weapon will be (WeaponService DRAWN: hand
-- * (0, -0.15, 0) * 35 deg tilt, long axis -Z), sized like the holstered copy on the body if there is one
local DRAWN_CF = CFrame.new(0, -0.15, 0) * CFrame.Angles(math.rad(-35), 0, 0)
local function guessLine(char)
	local len = 3.6
	for _, c in ipairs(char:GetChildren()) do
		if c:IsA("Model") and c:GetAttribute("GVWeapon") then
			local ok, _, size = pcall(c.GetBoundingBox, c)
			if ok then
				len = math.clamp(math.max(size.X, size.Y, size.Z), 1.5, 7)
			end
			break
		end
	end
	return DRAWN_CF.Position, (DRAWN_CF * CFrame.new(0, 0, -len)).Position
end

-- ===== instances =====
local function attach(parent, pos)
	local a = Instance.new("Attachment")
	a.Name = "GVSwing"
	a.Position = pos
	a.Parent = parent
	return a
end

local function trail(a0, a1, colors, life, transp, faceCam, tail)
	local t = Instance.new("Trail")
	t.Name = "GVSwingTrail"
	t.Attachment0, t.Attachment1 = a0, a1
	t.Color = colors
	-- eased fade: holds bright, then falls off (no hard cut)
	t.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, transp), NumberSequenceKeypoint.new(0.35, transp + (1 - transp) * 0.25), NumberSequenceKeypoint.new(1, 1),
	})
	t.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, tail) })
	t.Lifetime = life
	t.LightEmission = 1
	t.LightInfluence = 0
	t.FaceCamera = faceCam
	t.MinLength = 0.02
	t.Enabled = false
	pcall(function()
		t.Brightness = 1.6
	end)
	t.Parent = a0 -- cleaned up with its attachments (0.1.122: parented to the limb before, they piled up)
	return t
end

-- one striking limb: its trails (re-anchored to the blade once the drawn weapon has replicated)
local function makeLayer(char, limb, spec, family)
	local L = { limb = limb, spec = spec, trails = {}, atts = {}, blade = spec.blade }
	function L.build(base, tip, color)
		for _, a in ipairs(L.atts) do
			a:Destroy()
		end
		L.atts, L.trails = {}, {}
		L.color = color
		local light = color:Lerp(WHITE, 0.45)
		local deep = color:Lerp(Color3.new(0, 0, 0), 0.15)
		if spec.blade then
			local dir = tip - base
			local function at(u)
				return attach(limb, base + dir * u)
			end
			-- core on the edge, the colored slash a little longer than the blade, a wide soft haze around it
			local c0, c1 = at(0.45), at(1)
			local o0, o1 = at(0.15), at(1.1)
			local h0, h1 = at(-0.05), at(1.22)
			L.atts = { c0, c1, o0, o1, h0, h1 }
			table.insert(L.trails, trail(c0, c1, ColorSequence.new(WHITE, light), 0.12, 0, false, 0.35))
			table.insert(L.trails, trail(o0, o1, ColorSequence.new(light, deep), 0.24, 0.2, false, 0.2))
			table.insert(L.trails, trail(h0, h1, ColorSequence.new(color), 0.3, 0.72, false, 0.05))
			L.tip = c1
		else
			-- fist / foot: camera-facing ribbons (a straight jab moves along the arm, so the width cannot come from it)
			local c0, c1 = attach(limb, Vector3.new(-0.3, 0, 0)), attach(limb, Vector3.new(0.3, 0, 0))
			local o0, o1 = attach(limb, Vector3.new(-0.8, 0, 0)), attach(limb, Vector3.new(0.8, 0, 0))
			local h0, h1 = attach(limb, Vector3.new(-1.35, 0, 0)), attach(limb, Vector3.new(1.35, 0, 0))
			local tipA = attach(limb, Vector3.zero)
			L.atts = { c0, c1, o0, o1, h0, h1, tipA }
			table.insert(L.trails, trail(c0, c1, ColorSequence.new(Color3.new(1, 0.97, 0.9), light), 0.11, 0.05, true, 0.3))
			table.insert(L.trails, trail(o0, o1, ColorSequence.new(light, deep), 0.22, 0.35, true, 0.08))
			table.insert(L.trails, trail(h0, h1, ColorSequence.new(color), 0.26, 0.78, true, 0.04))
			L.tip = tipA
		end
		-- pixel sparks shed along the path
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "GVSwingSparks"
		pe.Texture = Tex.px_square or Tex.sparkle
		pe.Color = ColorSequence.new(WHITE, color)
		pe.LightEmission = 1
		pe.LightInfluence = 0
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
		pe.Transparency = NumberSequence.new(0.1, 1)
		pe.Lifetime = NumberRange.new(0.18, 0.32)
		pe.Speed = NumberRange.new(1, 4)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Drag = 6
		pe.Rate = 0
		pe.Parent = L.tip
		L.sparks = pe
		if L.on then
			for _, t in ipairs(L.trails) do
				t.Enabled = true
			end
			pe.Rate = 70 * quality()
		end
	end
	-- anchor it: the blade in the hand if it is there yet, else where it will be
	function L.resolve()
		if not spec.blade then
			L.build(nil, nil, COLORS[family] or DEFAULT)
			L.real = true
			return
		end
		local model = heldWeapon(char, limb)
		if model then
			local base, tip = bladeLine(limb, model)
			if base then
				L.build(base, tip, weaponColor(char, model))
				L.real = true
				return
			end
		end
		if not L.atts[1] then
			local base, tip = guessLine(char)
			L.build(base, tip, weaponColor(char, nil))
		end
	end
	L.resolve()
	return L
end

-- ===== arc flash: a crescent along the path the tip really took =====
local function catmull(p0, p1, p2, p3, t)
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

local function smooth(points, n)
	local out = {}
	local m = #points
	for i = 0, n - 1 do
		local f = i / (n - 1) * (m - 1)
		local k = math.min(m - 1, math.floor(f) + 1)
		local t = f - (k - 1)
		local p0, p1, p2, p3 = points[math.max(1, k - 1)], points[k], points[k + 1], points[math.min(m, k + 2)]
		table.insert(out, catmull(p0, p1, p2, p3, t))
	end
	return out
end

local function arcFlash(points, color, blade, big)
	if #points < 2 then
		return
	end
	local len = 0
	for i = 2, #points do
		len += (points[i] - points[i - 1]).Magnitude
	end
	if len < 1.5 then
		return
	end
	if #points == 2 then
		points = { points[1], points[1]:Lerp(points[2], 0.5), points[2] }
	end
	SwingTrails.Stats.arcs += 1
	local n = math.clamp(#points * 3, 8, 22)
	local pts = smooth(points, n)
	local holder = workspace.Terrain
	local atts = {}
	for i, p in ipairs(pts) do
		local a = Instance.new("Attachment")
		a.Name = "GVArc"
		a.WorldPosition = p
		a.Parent = holder
		atts[i] = a
	end
	local width = (blade and 1.15 or 0.8) * (big and 1.35 or 1) * math.clamp(len / 6, 0.6, 1.4)
	local light = color:Lerp(WHITE, 0.5)
	-- crescent profile: thin where the cut starts, fullest past the middle, a sharp point at the end
	local function prof(u)
		return math.sin(math.pi * math.clamp(u, 0, 1) ^ 0.75)
	end
	local layers = {
		{ w = width, base = 0.25, colors = function(u) return light:Lerp(color, u) end }, -- colored rim
		{ w = width * 0.38, base = 0, colors = function(u) return WHITE:Lerp(light, u * 0.6) end }, -- white-hot core
	}
	if quality() < 0.5 then
		table.remove(layers, 1)
	end
	local beams = {}
	for _, l in ipairs(layers) do
		for i = 1, #pts - 1 do
			local u0, u1 = (i - 1) / (#pts - 1), i / (#pts - 1)
			local b = Instance.new("Beam")
			b.Name = "GVArcBeam"
			b.Attachment0, b.Attachment1 = atts[i], atts[i + 1]
			b.FaceCamera = true
			b.Segments = 2
			b.LightEmission = 1
			b.LightInfluence = 0
			b.Color = ColorSequence.new(l.colors(u0), l.colors(u1))
			b.Width0, b.Width1 = l.w * prof(u0), l.w * prof(u1)
			b.Transparency = NumberSequence.new(l.base)
			b.Parent = atts[i]
			table.insert(beams, { b = b, l = l, w0 = b.Width0, w1 = b.Width1 })
		end
	end
	-- bloom then fade, eased (quad out), the rim widening a little as it goes
	local life = big and 0.32 or 0.24
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local k = (os.clock() - t0) / life
		if k >= 1 then
			conn:Disconnect()
			for _, a in ipairs(atts) do
				a:Destroy()
			end
			return
		end
		local e = 1 - (1 - k) * (1 - k)
		local grow = 1 + 0.3 * e
		for _, x in ipairs(beams) do
			x.b.Transparency = NumberSequence.new(x.l.base + (1 - x.l.base) * e)
			x.b.Width0, x.b.Width1 = x.w0 * grow, x.w1 * grow
		end
	end)
end

-- ===== ground wave (heavy hits and finishers) =====
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local function emitAt(cf, props, count, life)
	local a = Instance.new("Attachment")
	a.WorldCFrame = cf
	a.Parent = workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.LightInfluence = 0
	e.LightEmission = 1
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = a
	e:Emit(math.max(1, math.floor(count + 0.5)))
	Debris:AddItem(a, life + 0.3)
end

local function groundWave(char, at, color, big)
	local skip = { char }
	for _, name in ipairs({ "Monsters", "ClientFX" }) do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(skip, f)
		end
	end
	rayParams.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(at + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), rayParams)
	if not hit then
		return
	end
	SwingTrails.Stats.waves += 1
	local q = quality()
	local normal = hit.Normal
	local p = hit.Position + normal * 0.12
	local water = hit.Material == Enum.Material.Water
	local ground = water and Color3.fromRGB(210, 240, 255) or (hit.Instance:IsA("BasePart") and hit.Instance.Color) or Color3.fromRGB(150, 130, 100)
	if hit.Instance == workspace.Terrain and not water then
		local ok, c = pcall(workspace.Terrain.GetMaterialColor, workspace.Terrain, hit.Material)
		ground = ok and c or ground
	end
	local dust = ground:Lerp(Color3.fromRGB(235, 225, 205), 0.4)
	local up = CFrame.lookAt(p, p + normal) * CFrame.Angles(-math.pi / 2, 0, 0) -- Y = the ground normal
	local r = big and 9 or 6.5
	local flat = { Orientation = Enum.ParticleOrientation.VelocityPerpendicular, EmissionDirection = Enum.NormalId.Top, Speed = NumberRange.new(0.01), SpreadAngle = Vector2.new(0, 0) }
	local function with(t)
		for k, v in pairs(flat) do
			t[k] = v
		end
		return t
	end
	-- 1. the shock ring in the weapon's color, eased out (fast, then settling), 2. a thin white ring ahead of it
	emitAt(up, with({ Texture = Tex.ring, Color = ColorSequence.new(color:Lerp(WHITE, 0.35), color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, r * 0.25), NumberSequenceKeypoint.new(0.25, r * 1.4), NumberSequenceKeypoint.new(1, r * 2) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.45), ZOffset = 0.5 }), 1, 0.45)
	emitAt(up, with({ Texture = Tex.ring, Color = ColorSequence.new(WHITE),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, r * 0.2), NumberSequenceKeypoint.new(0.2, r * 1.15), NumberSequenceKeypoint.new(1, r * 1.55) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.25), ZOffset = 0.6 }), 1, 0.25)
	-- 3. the dust wave: puffs rolling outward along the ground all round, in the ground's own color
	local dirs = math.max(6, math.floor(12 * q))
	for i = 1, dirs do
		local cf = up * CFrame.Angles(0, (i / dirs) * math.pi * 2 + math.random() * 0.3, 0) * CFrame.new(0, 0.4, 0)
		emitAt(cf, { Texture = Tex.smoke, Color = ColorSequence.new(dust), LightEmission = 0, LightInfluence = 1,
			EmissionDirection = Enum.NormalId.Front, SpreadAngle = Vector2.new(10, 4),
			Speed = NumberRange.new(r * 1.6, r * 2.4), Drag = 6, Acceleration = Vector3.new(0, 2.5, 0),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, big and 3.2 or 2.4) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(0.45, 0.75) }, 2, 0.75)
	end
	-- 4. blocks of the ground kicked up
	Voxels.Blocks(p + normal * 0.4, { count = big and 8 or 5, colors = { ground, ground:Lerp(Color3.new(0, 0, 0), 0.25) }, size = { 0.2, 0.45 }, speed = 10, up = 9, collide = false, life = 0.5 })
end

-- ===== heavy skills: the Skill FX tells everyone, the next strike of that character waves =====
local heavyUntil = setmetatable({}, { __mode = "k" })
local HEAVY_FX = { Smash = true, Explosion = true, Tornado = true, Quake = true }

-- ===== one attack track =====
local function windowAt(windows, t)
	for i, w in ipairs(windows) do
		if t >= w[1] and t <= w[2] then
			return i
		end
	end
	return nil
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
	local cam = workspace.CurrentCamera
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root or not cam or (cam.CFrame.Position - root.Position).Magnitude > RANGE then
		return
	end
	-- the weapon type: players carry it as an attribute; a humanoid mob with a blade in its hand swings it like a sword
	local wType = char:GetAttribute("Weapon")
	if not wType then
		local hand = char:FindFirstChild("RightHand")
		wType = hand and heldWeapon(char, hand) and "Sword" or "Fists"
	end
	local plan = Plan.For(name, wType)
	if not plan then
		return
	end
	SwingTrails.Stats.swings += 1
	SwingTrails.Stats.last = name .. " / " .. tostring(wType)
	local family = string.match(name, "^(%a+)_") or ""
	local layers = {}
	for _, spec in ipairs(plan.layers) do
		local limb = char:FindFirstChild(spec.limb)
		if limb and #spec.windows > 0 then
			table.insert(layers, makeLayer(char, limb, spec, family))
		end
	end
	if #layers == 0 then
		return
	end
	local lastEnd = 0
	for _, L in ipairs(layers) do
		for _, w in ipairs(L.spec.windows) do
			lastEnd = math.max(lastEnd, w[2])
		end
	end
	local struck = false
	local conn
	local hist = {} -- layer -> its tip's last few positions { pos, t } (the cut direction at the strike frame)
	local function open(L)
		L.on = true
		L.samples = { L.tip.WorldPosition }
		for _, t in ipairs(L.trails) do
			t:Clear()
			t.Enabled = true
		end
		L.sparks.Rate = 70 * quality()
		SwingTrails.Stats.cuts += 1
	end
	local function close(L)
		L.on = false
		for _, t in ipairs(L.trails) do
			t.Enabled = false
		end
		L.sparks.Rate = 0
		L.sparks:Emit(math.max(2, math.floor(6 * quality())))
		table.insert(L.samples, L.tip.WorldPosition)
		arcFlash(L.samples, L.color, L.blade, plan.wave)
	end
	local function finish()
		if conn then
			conn:Disconnect()
			conn = nil
		end
		for _, L in ipairs(layers) do
			if L.on then
				close(L)
			end
			for _, a in ipairs(L.atts) do
				Debris:AddItem(a, 0.45) -- the trails and sparks are children: they fade out first
			end
		end
	end
	conn = RunService.RenderStepped:Connect(function()
		if not char.Parent or not track.IsPlaying then
			finish()
			return
		end
		local t = track.TimePosition
		for _, L in ipairs(layers) do
			if not L.real and L.atts[1] then
				L.resolve() -- the drawn weapon arrived (first swing after the draw): move onto the real blade
			end
			local w = windowAt(L.spec.windows, t)
			if w ~= L.cur then
				if L.cur then
					close(L)
				end
				if w then
					open(L)
				end
				L.cur = w
			end
			if L.on then
				table.insert(L.samples, L.tip.WorldPosition)
			end
			local h = hist[L] or {}
			hist[L] = h
			table.insert(h, { L.tip.WorldPosition, os.clock() })
			if #h > 6 then
				table.remove(h, 1)
			end
		end
		if not struck and t >= plan.strike then
			struck = true
			local L = layers[1]
			-- the cut: the tip that travelled farthest over the last ~0.08 s (a twin cut picks the blade that swung)
			local best, bestLen = nil, 0.05
			for _, l2 in ipairs(layers) do
				local h = hist[l2]
				if h and #h >= 2 then
					local now, from = h[#h], h[1]
					for i = #h - 1, 1, -1 do
						from = h[i]
						if now[2] - h[i][2] >= 0.08 then
							break
						end
					end
					local mv = now[1] - from[1]
					if mv.Magnitude > bestLen then
						best, bestLen = { dir = mv.Unit, color = l2.color, blade = l2.blade, at = os.clock(), tip = now[1] }, mv.Magnitude
					end
				end
			end
			if best then
				lastCut[char] = best
			end
			-- a glint on the edge at the moment of impact
			emitAt(CFrame.new(L.tip.WorldPosition), { Texture = Tex.sparkle, Color = ColorSequence.new(WHITE, L.color),
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(0.3, L.blade and 2.6 or 1.8), NumberSequenceKeypoint.new(1, 0) }),
				Transparency = NumberSequence.new(0, 1), Lifetime = NumberRange.new(0.14), Speed = NumberRange.new(0), ZOffset = 2 }, 1, 0.14)
			local heavy = heavyUntil[char] and heavyUntil[char] > os.clock()
			if plan.wave or heavy then
				heavyUntil[char] = nil
				groundWave(char, L.tip.WorldPosition, L.color, clip.wave == true or heavy == true)
			end
		end
		if t > lastEnd + 0.02 then
			finish()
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
				local ok, err = pcall(onTrack, char, track)
				if not ok then
					SwingTrails.Stats.last = "error: " .. tostring(err)
				end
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
	Net.OnFX(function(kind, d)
		if kind == "Skill" and type(d) == "table" and typeof(d.char) == "Instance" then
			local sk = ClassesCfg.SkillById[d.skill or ""]
			if sk and (sk.heavy or sk.kind == "AoE" or HEAVY_FX[sk.fx or ""] or (sk.mult or 0) >= 2.5) then
				heavyUntil[d.char] = os.clock() + 1.5
			end
		end
	end)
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
	-- 0.1.431: your crew's sailors swing player combos too (Services/CrewBody rigs)
	local function crew(m)
		task.delay(0.5, function()
			if m.Parent and m:GetAttribute("CrewRig") then
				watch(m)
			end
		end)
	end
	for _, m in ipairs(CollectionService:GetTagged("CrewFollower")) do
		crew(m)
	end
	CollectionService:GetInstanceAddedSignal("CrewFollower"):Connect(crew)
end

return SwingTrails
