-- VFXTemplates (shared, 0.1.213-remake, owner: "skill VFX I can edit in Studio with my VFX plugin"): every skill
-- effect (Config/Classes + Config/Fruits `fx = "<Name>"`) can be a TEMPLATE in ReplicatedStorage.VFXTemplates.<Name>.
-- That folder is NOT managed by Rojo (ReplicatedStorage has no $path in default.project.json, so Rojo leaves unknown
-- children alone): edit the emitters in Studio, save the place, and the game plays your version
-- (Controllers/VFXKit). A template that is missing is built from the defaults below (so the game never needs the
-- folder); `VFXTemplates.Seed()` (Studio command bar) copies every default into the folder to start editing from.
-- How to edit (Thai): docs/VFX-Templates.md.
--
-- Layout of one template:
--   VFXTemplates/<Name>            Folder. Attributes: Replace (true = the old code effect is skipped; false = it is
--                                  played on top of the code effect), BaseRadius (the skill radius the template was
--                                  made for: a skill with a bigger radius scales sizes + speeds up)
--     Cast    Part  played at the caster when the skill starts (faces the target): the anticipation
--     Impact  Part  played where the skill lands, on the strike frame (+ flight time): the hit + follow-through
--     Aura    Part  follows the caster's body for Duration (attribute, s): buffs
--   Each Part: invisible, anchored. Attribute Offset (Vector3, the part's own frame: 0,-2.5,0 = at the feet).
--   Inside a Part (directly or in Attachments): ParticleEmitter, Beam, Trail, PointLight.
--   ParticleEmitter attributes (the usual VFX-plugin names):
--     EmitCount     how many particles to burst (default 10)
--     EmitDelay     seconds to wait first (default 0): stagger layers so nothing pops at once
--     EmitDuration  instead of a burst: Enabled for this many seconds at its Rate
--   PointLight / Beam attributes: Duration (s, default 0.4); a light fades out over it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local T = {}
T.FolderName = "VFXTemplates"

local Tex = {}
do
	local raw = require(ReplicatedStorage.Shared.Config.Textures)
	for k, v in pairs(raw) do
		Tex[k] = raw["px_" .. k] or v
	end
end

local function NS(...)
	local a = { ... }
	if #a == 2 and type(a[1]) == "number" then
		return NumberSequence.new(a[1], a[2])
	end
	local kps = {}
	for _, p in ipairs(a) do
		table.insert(kps, NumberSequenceKeypoint.new(p[1], p[2]))
	end
	return NumberSequence.new(kps)
end
-- fade in quickly, hold, fade out: no particle ever pops on or off
local function fade(peak, hold)
	return NS({ 0, 1 }, { 0.08, peak or 0 }, { hold or 0.6, (peak or 0) + 0.15 }, { 1, 1 })
end
-- grow from nothing, ease to the size, shrink a little at the end
local function grow(s, endK)
	return NS({ 0, 0 }, { 0.15, s * 0.8 }, { 0.6, s }, { 1, s * (endK or 0.6) })
end
local function CS(a, b)
	return ColorSequence.new(a, b or a)
end
local WHITE = Color3.new(1, 1, 1)
local function tint(c, k)
	return c:Lerp(WHITE, k)
end

local function host(name, offset)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	if offset then
		p:SetAttribute("Offset", offset)
	end
	return p
end

-- one emitter; props = ParticleEmitter properties, a = { count, delay, duration }
local function emitter(parent, name, props, a)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Rate = props.Rate or 0
	e.Enabled = false
	e.LightInfluence = 0
	e.LightEmission = 1
	e.ZOffset = 1
	e.RotSpeed = NumberRange.new(0)
	e.Rotation = NumberRange.new(0)
	for k, v in pairs(props) do
		e[k] = v
	end
	e:SetAttribute("EmitCount", a[1] or 10)
	e:SetAttribute("EmitDelay", a[2] or 0)
	if a[3] then
		e:SetAttribute("EmitDuration", a[3])
	end
	e.Parent = parent
	return e
end

local FLAT = { Orientation = Enum.ParticleOrientation.VelocityPerpendicular, EmissionDirection = Enum.NormalId.Top, Speed = NumberRange.new(0.01), SpreadAngle = Vector2.new(0, 0) }
local function flat(props)
	for k, v in pairs(FLAT) do
		props[k] = v
	end
	return props
end

local function light(parent, c, brightness, range, duration)
	local l = Instance.new("PointLight")
	l.Color = c
	l.Brightness = brightness
	l.Range = range
	l.Shadows = false
	l:SetAttribute("Duration", duration)
	l.Parent = parent
	return l
end

-- ===== building blocks (each = layers with their own timing: anticipation -> hit -> follow-through) =====

-- a gathering of motes pulled IN toward the hand / body before the hit (anticipation)
local function gather(p, c, r, delay)
	emitter(p, "Gather", { Texture = Tex.glow, Color = CS(tint(c, 0.5), c), Size = NS({ 0, 0.2 }, { 0.5, 0.5 * r }, { 1, 0 }), Transparency = fade(0.2, 0.7),
		Lifetime = NumberRange.new(0.22, 0.3), Speed = NumberRange.new(-3 * r, -2 * r), Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface, ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward, Drag = 2 }, { 14, delay or 0 })
end
-- the hit: a soft glow swelling, a sharp star a beat later, a ring on the ground, sparks flung out
local function hit(p, c, r, delay)
	delay = delay or 0
	emitter(p, "Glow", { Texture = Tex.glow, Color = CS(c), Size = NS({ 0, 0.5 * r }, { 0.25, 2 * r }, { 1, 2.5 * r }), Transparency = NS({ 0, 0.5 }, { 0.2, 0.15 }, { 1, 1 }),
		Lifetime = NumberRange.new(0.38), Speed = NumberRange.new(0) }, { 1, delay })
	emitter(p, "Star", { Texture = Tex.burst, Color = CS(tint(c, 0.6), c), Size = NS({ 0, 0.3 * r }, { 0.3, 1.3 * r }, { 1, 1.5 * r }), Transparency = NS({ 0, 0 }, { 0.5, 0.2 }, { 1, 1 }),
		Lifetime = NumberRange.new(0.22), Speed = NumberRange.new(0) }, { 1, delay + 0.02 })
	emitter(p, "Sparks", { Texture = Tex.sparkle, Color = CS(tint(c, 0.5)), Size = NS({ 0, 0.3 }, { 0.2, 1.2 }, { 1, 0 }), Transparency = NS(0, 0.4),
		Lifetime = NumberRange.new(0.3, 0.55), Speed = NumberRange.new(r * 1.6, r * 3), SpreadAngle = Vector2.new(180, 180), Drag = 4, Acceleration = Vector3.new(0, -18, 0) }, { 12, delay + 0.02 })
end
local function ring(p, c, r, delay, life)
	emitter(p, "Ring", flat({ Texture = Tex.ring, Color = CS(tint(c, 0.3), c), Size = NS({ 0, 0.4 * r }, { 0.35, 1.7 * r }, { 1, 2.3 * r }), Transparency = NS({ 0, 0.1 }, { 0.6, 0.35 }, { 1, 1 }),
		Lifetime = NumberRange.new(life or 0.45) }), { 1, delay or 0 })
end
-- dust rolling out along the ground and hanging in the air after the hit (follow-through)
local function dust(p, c, r, delay)
	emitter(p, "Dust", { Texture = Tex.smoke, Color = CS(c), Size = grow(1.3 * r * 0.5 + 1.5, 1.3), Transparency = fade(0.35, 0.5),
		Lifetime = NumberRange.new(0.8, 1.3), Speed = NumberRange.new(r * 0.8, r * 1.4), SpreadAngle = Vector2.new(80, 5), EmissionDirection = Enum.NormalId.Front,
		Shape = Enum.ParticleEmitterShape.Disc, Drag = 3, Acceleration = Vector3.new(0, 2, 0), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-30, 30), LightEmission = 0, LightInfluence = 1 }, { 10, delay or 0.05 })
end
-- slow motes drifting up where it happened (the last thing to fade)
local function motes(p, c, _r, delay, count)
	emitter(p, "Motes", { Texture = Tex.sparkle, Color = CS(tint(c, 0.4), c), Size = NS({ 0, 0 }, { 0.2, 0.45 }, { 1, 0 }), Transparency = fade(0.1, 0.6),
		Lifetime = NumberRange.new(0.8, 1.4), Speed = NumberRange.new(1, 3), SpreadAngle = Vector2.new(40, 40), Shape = Enum.ParticleEmitterShape.Cylinder,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume, Acceleration = Vector3.new(0, 3, 0), Drag = 1 }, { count or 10, delay or 0.15 })
end

-- ===== the default templates =====
local D = {}

-- Bounce / generic burst: pink pressure wave
D.Burst = function()
	local c = Color3.fromRGB(255, 120, 200)
	local cast = host("Cast")
	gather(cast, c, 2)
	local imp = host("Impact")
	hit(imp, c, 4, 0)
	motes(imp, c, 4, 0.12, 8)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", true)
	f:SetAttribute("BaseRadius", 10)
	return f, { cast, imp }
end

-- heavy ground smash: anticipation dust at the feet, then a crater ring, a slam flash, rocks of dust rolling out
D.Smash = function()
	local c = Color3.fromRGB(255, 205, 130)
	local cast = host("Cast", Vector3.new(0, -2.5, 0))
	emitter(cast, "Brace", { Texture = Tex.smoke, Color = CS(Color3.fromRGB(205, 190, 160)), Size = grow(2, 1.2), Transparency = fade(0.5, 0.5),
		Lifetime = NumberRange.new(0.35, 0.5), Speed = NumberRange.new(4, 7), SpreadAngle = Vector2.new(80, 3), EmissionDirection = Enum.NormalId.Front,
		Shape = Enum.ParticleEmitterShape.Disc, Drag = 4, LightEmission = 0, LightInfluence = 1 }, { 6, 0 })
	local imp = host("Impact", Vector3.new(0, -2, 0))
	hit(imp, c, 4.5, 0)
	ring(imp, c, 5, 0.02, 0.5)
	ring(imp, tint(c, 0.4), 3.5, 0.1, 0.4)
	dust(imp, Color3.fromRGB(200, 182, 150), 6, 0.04)
	motes(imp, c, 4, 0.2, 6)
	light(imp, c, 3, 16, 0.35)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", true)
	f:SetAttribute("BaseRadius", 9)
	return f, { cast, imp }
end

-- two crossing slashes: a glint on the blade first, then the X flashes and leaves fine green sparks behind
D.CrossSlash = function()
	local c = Color3.fromRGB(120, 255, 150)
	local cast = host("Cast", Vector3.new(0, 0.5, -1.5))
	emitter(cast, "Glint", { Texture = Tex.sparkle, Color = CS(WHITE, c), Size = NS({ 0, 0 }, { 0.4, 2.2 }, { 1, 0 }), Transparency = NS(0, 0.3), Lifetime = NumberRange.new(0.2), Speed = NumberRange.new(0) }, { 1, 0 })
	local imp = host("Impact")
	hit(imp, c, 3, 0)
	motes(imp, c, 3, 0.1, 12)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", false) -- the code still draws the two slash blades; the template adds the light
	return f, { cast, imp }
end

-- the flying wave: wind gathering at the blade, then a wide spray where the wave ends
D.WaveSlash = function()
	local c = Color3.fromRGB(150, 255, 180)
	local cast = host("Cast", Vector3.new(0, 0, -2))
	gather(cast, c, 1.5)
	emitter(cast, "Streaks", { Texture = Tex.speedline, Color = CS(tint(c, 0.6)), Size = NS({ 0, 0 }, { 0.3, 1.4 }, { 1, 0 }), Transparency = NS(0.1, 1), Lifetime = NumberRange.new(0.25),
		Speed = NumberRange.new(30, 45), SpreadAngle = Vector2.new(8, 25), EmissionDirection = Enum.NormalId.Front, Orientation = Enum.ParticleOrientation.VelocityParallel }, { 10, 0.08 })
	local imp = host("Impact")
	hit(imp, c, 3, 0)
	motes(imp, c, 3, 0.1, 8)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", false)
	return f, { cast, imp }
end

-- whirlwind: rings climbing one after another, dust sucked round, leaves of light spiralling up
D.Tornado = function()
	local c = Color3.fromRGB(200, 255, 230)
	local imp = host("Impact", Vector3.new(0, -2, 0))
	for i = 0, 4 do
		local a = Instance.new("Attachment")
		a.Name = "Ring" .. i
		a.Position = Vector3.new(0, i * 2, 0)
		a.Parent = imp
		emitter(a, "Ring", flat({ Texture = Tex.ring, Color = CS(tint(c, 0.3), c), Size = NS({ 0, 3 + i }, { 0.5, 8 + i * 1.6 }, { 1, 10 + i * 2 }), Transparency = NS({ 0, 0.6 }, { 0.2, 0.25 }, { 1, 1 }), Lifetime = NumberRange.new(0.5) }), { 1, i * 0.07 })
	end
	emitter(imp, "Swirl", { Texture = Tex.windwisp, Color = CS(tint(c, 0.4)), Size = NS({ 0, 0 }, { 0.3, 3 }, { 1, 1 }), Transparency = fade(0.3, 0.5), Lifetime = NumberRange.new(0.6, 0.9),
		Speed = NumberRange.new(10, 16), SpreadAngle = Vector2.new(15, 15), Shape = Enum.ParticleEmitterShape.Cylinder, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		Acceleration = Vector3.new(0, 12, 0), Drag = 2, Orientation = Enum.ParticleOrientation.VelocityParallel }, { 18, 0.03 })
	dust(imp, Color3.fromRGB(210, 200, 180), 7, 0.05)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", true)
	f:SetAttribute("BaseRadius", 12)
	return f, { imp }
end

-- group heal: green light gathers at the caster, a ring sweeps out, "+" signs and sparkles rise
D.Heal = function()
	local c = Color3.fromRGB(120, 255, 150)
	local cast = host("Cast")
	gather(cast, c, 2.2)
	light(cast, c, 2, 14, 0.6)
	local imp = host("Impact", Vector3.new(0, -2.5, 0))
	ring(imp, c, 10, 0, 0.7)
	emitter(imp, "Plus", { Texture = Tex.plus, Color = CS(tint(c, 0.25), c), Size = NS({ 0, 0 }, { 0.15, 0.8 }, { 0.7, 0.7 }, { 1, 0.2 }), Transparency = fade(0.1, 0.7),
		Lifetime = NumberRange.new(0.9, 1.3), Speed = NumberRange.new(3, 5), SpreadAngle = Vector2.new(30, 30), Shape = Enum.ParticleEmitterShape.Disc, Acceleration = Vector3.new(0, 2, 0), Drag = 1.5 }, { 10, 0.05 })
	motes(imp, c, 6, 0.1, 18)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", false) -- the code also lights up the caster's body (VFX.Aura)
	f:SetAttribute("BaseRadius", 25)
	return f, { cast, imp }
end

-- explosion: a dark pulse first, then the fireball, smoke rolling up and embers raining after
D.Explosion = function()
	local fire, smoke = Color3.fromRGB(255, 150, 50), Color3.fromRGB(90, 82, 80)
	local imp = host("Impact")
	emitter(imp, "Fireball", { Texture = Tex.flame, Color = CS(Color3.fromRGB(255, 235, 150), fire), Size = NS({ 0, 1 }, { 0.2, 6 }, { 1, 8 }), Transparency = NS({ 0, 0.2 }, { 0.5, 0.3 }, { 1, 1 }),
		Lifetime = NumberRange.new(0.35, 0.5), Speed = NumberRange.new(8, 16), SpreadAngle = Vector2.new(180, 180), Drag = 5, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-90, 90) }, { 14, 0 })
	hit(imp, fire, 5, 0)
	emitter(imp, "Smoke", { Texture = Tex.smoke, Color = CS(smoke), Size = grow(7, 1.4), Transparency = fade(0.25, 0.6), Lifetime = NumberRange.new(1.1, 1.6),
		Speed = NumberRange.new(4, 9), SpreadAngle = Vector2.new(60, 60), Acceleration = Vector3.new(0, 6, 0), Drag = 2, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-20, 20), LightEmission = 0, LightInfluence = 1 }, { 10, 0.08 })
	emitter(imp, "Embers", { Texture = Tex.sparkle, Color = CS(Color3.fromRGB(255, 220, 120), fire), Size = NS({ 0, 0.5 }, { 1, 0 }), Transparency = NS(0, 0.3), Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(14, 26), SpreadAngle = Vector2.new(70, 70), Acceleration = Vector3.new(0, -30, 0), Drag = 1 }, { 16, 0.04 })
	ring(imp, Color3.fromRGB(255, 200, 120), 6, 0.02, 0.45)
	light(imp, fire, 5, 24, 0.5)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", false) -- the code throws the bomb / ball and cracks the ground
	f:SetAttribute("BaseRadius", 10)
	return f, { imp }
end

-- smoke bomb: a pop, then a thick cloud that billows out slowly and thins
D.Smoke = function()
	local c = Color3.fromRGB(215, 215, 222)
	local imp = host("Impact")
	emitter(imp, "Pop", { Texture = Tex.glow, Color = CS(WHITE), Size = NS({ 0, 1 }, { 0.3, 6 }, { 1, 7 }), Transparency = NS({ 0, 0.4 }, { 1, 1 }), Lifetime = NumberRange.new(0.25), Speed = NumberRange.new(0) }, { 1, 0 })
	emitter(imp, "Cloud", { Texture = Tex.smoke, Color = CS(c), Size = grow(8, 1.4), Transparency = fade(0.15, 0.7), Lifetime = NumberRange.new(1.6, 2.4),
		Speed = NumberRange.new(5, 10), SpreadAngle = Vector2.new(90, 30), Shape = Enum.ParticleEmitterShape.Sphere, Drag = 2.5, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-15, 15), LightEmission = 0, LightInfluence = 1 }, { 16, 0 })
	ring(imp, c, 8, 0, 0.6)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", true)
	f:SetAttribute("BaseRadius", 10)
	return f, { imp }
end

-- kicks: heat lines streaming off the leg, a fiery split where it connects
D.Kick = function()
	local c = Color3.fromRGB(255, 170, 60)
	local cast = host("Cast", Vector3.new(0, -1, 0))
	emitter(cast, "Heat", { Texture = Tex.speedline, Color = CS(Color3.fromRGB(255, 225, 160), c), Size = NS({ 0, 0 }, { 0.3, 1.6 }, { 1, 0 }), Transparency = NS(0.1, 1), Lifetime = NumberRange.new(0.25),
		Speed = NumberRange.new(25, 40), SpreadAngle = Vector2.new(10, 10), EmissionDirection = Enum.NormalId.Front, Orientation = Enum.ParticleOrientation.VelocityParallel }, { 10, 0 })
	local imp = host("Impact")
	hit(imp, c, 3.5, 0)
	motes(imp, c, 3, 0.1, 8)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", false)
	return f, { cast, imp }
end

-- spinning kick: two rings sweeping out low, dust kicked in a circle
D.SpinKick = function()
	local c = Color3.fromRGB(255, 170, 60)
	local cast = host("Cast", Vector3.new(0, -1.5, 0))
	ring(cast, c, 7, 0, 0.4)
	ring(cast, Color3.fromRGB(255, 230, 120), 5, 0.08, 0.35)
	dust(cast, Color3.fromRGB(210, 195, 170), 6, 0.03)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", true)
	f:SetAttribute("BaseRadius", 12)
	return f, { cast }
end

-- wind: gusts curling up round the caster
D.Wind = function()
	local c = Color3.fromRGB(230, 255, 255)
	local cast = host("Cast", Vector3.new(0, -2, 0))
	emitter(cast, "Gust", { Texture = Tex.windwisp, Color = CS(c), Size = NS({ 0, 0 }, { 0.3, 4 }, { 1, 2 }), Transparency = fade(0.3, 0.5), Lifetime = NumberRange.new(0.6, 0.9),
		Speed = NumberRange.new(12, 18), SpreadAngle = Vector2.new(10, 10), Shape = Enum.ParticleEmitterShape.Cylinder, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		Acceleration = Vector3.new(0, 10, 0), Orientation = Enum.ParticleOrientation.VelocityParallel }, { 16, 0 })
	ring(cast, c, 8, 0, 0.5)
	ring(cast, c, 11, 0.12, 0.5)
	local f = Instance.new("Folder")
	f:SetAttribute("Replace", true)
	f:SetAttribute("BaseRadius", 12)
	return f, { cast }
end

-- buff auras: a flash at the feet, then a soft column of glow and motes around the body for a while
local function aura(c)
	return function()
		local cast = host("Cast", Vector3.new(0, -2.5, 0))
		ring(cast, c, 4, 0, 0.5)
		local au = host("Aura", Vector3.new(0, -2.5, 0))
		au:SetAttribute("Duration", 1.6)
		emitter(au, "Column", { Texture = Tex.glow, Color = CS(tint(c, 0.3), c), Size = NS({ 0, 0 }, { 0.3, 1.6 }, { 1, 0.4 }), Transparency = fade(0.4, 0.6), Lifetime = NumberRange.new(0.6, 0.9),
			Speed = NumberRange.new(4, 7), SpreadAngle = Vector2.new(5, 5), Shape = Enum.ParticleEmitterShape.Cylinder, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface, Rate = 30 }, { 0, 0, 1.4 })
		emitter(au, "Motes", { Texture = Tex.sparkle, Color = CS(tint(c, 0.5)), Size = NS({ 0, 0 }, { 0.2, 0.4 }, { 1, 0 }), Transparency = fade(0.1, 0.6), Lifetime = NumberRange.new(0.8, 1.2),
			Speed = NumberRange.new(2, 4), Shape = Enum.ParticleEmitterShape.Cylinder, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume, Acceleration = Vector3.new(0, 3, 0), Rate = 18 }, { 0, 0.1, 1.3 })
		light(au, c, 1.5, 10, 1.6)
		local f = Instance.new("Folder")
		f:SetAttribute("Replace", false) -- the code also makes the body glow (VFX.Aura)
		return f, { cast, au }
	end
end
D.AuraFire = aura(Color3.fromRGB(255, 120, 40))
D.AuraPink = aura(Color3.fromRGB(255, 130, 200))
D.AuraGreen = aura(Color3.fromRGB(120, 255, 150))
D.AuraYellow = aura(Color3.fromRGB(255, 230, 80))
D.AuraBlue = aura(Color3.fromRGB(120, 180, 255))

-- ===== 0.1.237 hit feedback (Controllers/HitFX): not skills, played on every hit that lands =====
-- Pieces with a `Tint` attribute take the hit's colour (element / damage kind; warm white by default): 0 = the
-- colour itself, 1 = white. The Impact part faces the way the blow travels (its front = into the target) and sits
-- on the target's body where the blow came in. k (size) grows with the damage and with a crit.

-- the hit spark: a white flash, a sharp star, streaks thrown THROUGH the target and a few embers falling off
D.HitSpark = function()
	local imp = host("Impact")
	emitter(imp, "Flash", { Texture = Tex.glow, Color = CS(WHITE), Size = NS({ 0, 0.4 }, { 0.2, 1.6 }, { 1, 2 }), Transparency = NS({ 0, 0.35 }, { 0.4, 0.6 }, { 1, 1 }),
		Lifetime = NumberRange.new(0.12), Speed = NumberRange.new(0), ZOffset = 2 }, { 1, 0 }):SetAttribute("Tint", 0.75)
	emitter(imp, "Star", { Texture = Tex.burst, Color = CS(WHITE), Size = NS({ 0, 0.3 }, { 0.25, 1.6 }, { 1, 1.9 }), Transparency = NS({ 0, 0.05 }, { 0.5, 0.25 }, { 1, 1 }),
		Lifetime = NumberRange.new(0.1), Speed = NumberRange.new(0), Rotation = NumberRange.new(0, 360), ZOffset = 2.5 }, { 1, 0 }):SetAttribute("Tint", 0.45)
	emitter(imp, "Streaks", { Texture = Tex.speedline, Color = CS(WHITE), Size = NS({ 0, 0.5 }, { 1, 0 }), Transparency = NS(0, 0.6),
		Lifetime = NumberRange.new(0.1, 0.18), Speed = NumberRange.new(30, 48), SpreadAngle = Vector2.new(55, 55), EmissionDirection = Enum.NormalId.Front,
		Orientation = Enum.ParticleOrientation.VelocityParallel, Squash = NS(2, 2), Drag = 9, ZOffset = 2 }, { 8, 0 }):SetAttribute("Tint", 0.25)
	emitter(imp, "Back", { Texture = Tex.speedline, Color = CS(WHITE), Size = NS({ 0, 0.35 }, { 1, 0 }), Transparency = NS(0.1, 0.7),
		Lifetime = NumberRange.new(0.08, 0.14), Speed = NumberRange.new(18, 30), SpreadAngle = Vector2.new(70, 70), EmissionDirection = Enum.NormalId.Back,
		Orientation = Enum.ParticleOrientation.VelocityParallel, Squash = NS(2, 2), Drag = 9, ZOffset = 2 }, { 4, 0 }):SetAttribute("Tint", 0.4)
	emitter(imp, "Embers", { Texture = Tex.sparkle, Color = CS(WHITE), Size = NS({ 0, 0.35 }, { 0.3, 0.5 }, { 1, 0 }), Transparency = NS(0, 0.3),
		Lifetime = NumberRange.new(0.25, 0.45), Speed = NumberRange.new(8, 16), SpreadAngle = Vector2.new(75, 75), EmissionDirection = Enum.NormalId.Front,
		Drag = 3, Acceleration = Vector3.new(0, -30, 0) }, { 6, 0.02 }):SetAttribute("Tint", 0.1)
	light(imp, WHITE, 1.4, 7, 0.14):SetAttribute("Tint", 0.5)
	local f = Instance.new("Folder")
	return f, { imp }
end

-- the sword slash: a thin bright line drawn across the target along the blade's real path (the Impact part's
-- +X = the way the blade was moving), a coloured glow under it, a glint in the middle and sparks flung along the cut
local function beam(parent, name, a0, a1, props)
	local b = Instance.new("Beam")
	b.Name = name
	b.Attachment0, b.Attachment1 = a0, a1
	b.FaceCamera = true
	b.LightEmission, b.LightInfluence = 1, 0
	b.TextureMode = Enum.TextureMode.Stretch
	b.Segments = 2
	b.ZOffset = 0
	for k, v in pairs(props) do
		b[k] = v
	end
	b.Parent = parent
	return b
end
D.HitSlash = function()
	local imp = host("Impact")
	local a0 = Instance.new("Attachment")
	a0.Name, a0.Position, a0.Parent = "From", Vector3.new(-3.6, 0, 0), imp
	local a1 = Instance.new("Attachment")
	a1.Name, a1.Position, a1.Parent = "To", Vector3.new(3.6, 0, 0), imp
	local core = beam(imp, "Core", a0, a1, { Texture = Tex.speedline, Color = CS(WHITE), Width0 = 0.32, Width1 = 0.32, Transparency = NS(0, 0) })
	core:SetAttribute("Sweep", 0.05)
	core:SetAttribute("Duration", 0.07)
	core:SetAttribute("FadeOut", 0.14)
	local glow = beam(imp, "Glow", a0, a1, { Texture = Tex.speedline, Color = CS(WHITE), Width0 = 1.3, Width1 = 1.3, Transparency = NS(0.35, 0.35) })
	glow:SetAttribute("Sweep", 0.05)
	glow:SetAttribute("Duration", 0.05)
	glow:SetAttribute("FadeOut", 0.2)
	glow:SetAttribute("Tint", 0.2)
	emitter(imp, "Glint", { Texture = Tex.sparkle, Color = CS(WHITE), Size = NS({ 0, 0 }, { 0.3, 2.6 }, { 1, 0 }), Transparency = NS(0, 0.2),
		Lifetime = NumberRange.new(0.14), Speed = NumberRange.new(0), ZOffset = 3 }, { 1, 0.03 }):SetAttribute("Tint", 0.7)
	emitter(imp, "CutSparks", { Texture = Tex.speedline, Color = CS(WHITE), Size = NS({ 0, 0.4 }, { 1, 0 }), Transparency = NS(0, 0.6),
		Lifetime = NumberRange.new(0.1, 0.2), Speed = NumberRange.new(26, 42), SpreadAngle = Vector2.new(22, 22), EmissionDirection = Enum.NormalId.Right,
		Orientation = Enum.ParticleOrientation.VelocityParallel, Squash = NS(2, 2), Drag = 8, ZOffset = 2 }, { 7, 0.03 }):SetAttribute("Tint", 0.3)
	local f = Instance.new("Folder")
	return f, { imp }
end

-- ===== 0.1.246 ranged hit marker (Controllers/HitMarker): a 2D template (a GUI Frame), not a 3D effect =====
-- When YOUR shot lands (the server confirms it, so it never shows on a miss) an X of four short bars flashes around
-- the crosshair, pops in and fades, with a soft tick. Edit the Marker frame (bar sizes, the dark rim UIStroke) and the
-- folder attributes: Duration / KillDuration (s), Pop (start scale), CritScale / KillScale, CritColor / KillColor /
-- HeadColor (a headshot, if it is ever tracked), BlockedTransparency (the hit was blocked: fainter), Sound / Pitch /
-- Volume (a Config/Sounds name). Pieces with the attribute Tint = true take the colour (white on a plain hit).
D.HitMarker = function()
	local f = Instance.new("Folder")
	f:SetAttribute("Duration", 0.22)
	f:SetAttribute("KillDuration", 0.38)
	f:SetAttribute("Pop", 1.45)
	f:SetAttribute("CritScale", 1.15)
	f:SetAttribute("KillScale", 1.3)
	f:SetAttribute("CritColor", Color3.fromRGB(255, 96, 72))
	f:SetAttribute("KillColor", Color3.fromRGB(255, 36, 36))
	f:SetAttribute("HeadColor", Color3.fromRGB(255, 214, 80))
	f:SetAttribute("BlockedTransparency", 0.5)
	f:SetAttribute("Sound", "BlkTick")
	f:SetAttribute("Pitch", 1.35)
	f:SetAttribute("Volume", 0.5)
	local m = Instance.new("Frame")
	m.Name = "Marker"
	m.AnchorPoint = Vector2.new(0.5, 0.5)
	m.Size = UDim2.fromOffset(36, 36)
	m.BackgroundTransparency = 1
	for i = 1, 4 do
		local a = (i - 0.5) * math.pi / 2 -- 45, 135, 225, 315 degrees: an X with an open middle (the ring shows through)
		local bar = Instance.new("Frame")
		bar.Name = "Arm" .. i
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.new(0.5, math.round(math.cos(a) * 13), 0.5, math.round(math.sin(a) * 13))
		bar.Size = UDim2.fromOffset(8, 2)
		bar.Rotation = math.deg(a)
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = WHITE
		bar:SetAttribute("Tint", true)
		local s = Instance.new("UIStroke")
		s.Thickness = 1.5
		s.Color = Color3.fromRGB(12, 10, 20) -- the same dark rim as the crosshair ring
		s.Transparency = 0.35
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = bar
		bar.Parent = m
	end
	return f, { m }
end

T.Defaults = D

-- a fresh copy of the default template `name` (nil when there is no default)
function T.Build(name)
	local mk = D[name]
	if not mk then
		return nil
	end
	local f, parts = mk()
	f.Name = name
	for _, p in ipairs(parts) do
		p.Parent = f
	end
	return f
end

-- Studio command bar: copy every default that is not in ReplicatedStorage.VFXTemplates yet into it (your edits are
-- never overwritten; pass true to rebuild all of them from the defaults)
function T.Seed(overwrite)
	local folder = ReplicatedStorage:FindFirstChild(T.FolderName)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = T.FolderName
		folder.Parent = ReplicatedStorage
	end
	local made = {}
	for name in pairs(D) do
		local old = folder:FindFirstChild(name)
		if old and overwrite then
			old:Destroy()
			old = nil
		end
		if not old then
			T.Build(name).Parent = folder
			table.insert(made, name)
		end
	end
	table.sort(made)
	return folder, made
end

return T
