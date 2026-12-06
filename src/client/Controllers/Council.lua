-- Council (client, 0.1.129-remake, docs/Plan-Council.md): your own council state (Push "Council" from CouncilService:
-- role "sovereign" | "elder" | nil, seat, shown = unmasked / robed, cooldowns) for Settings -> Council, and the
-- unmasking ceremony (reliable FX SovereignRise): every sky turns to a dark-gold eclipse for a few seconds
-- (Atmos.SetEclipse), a low bell, a banner. The aura and the crown are built on the server (everyone sees them).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Cfg = require(Shared.Config.Council)
local Textures = require(Shared.Config.Textures)
local Atmos = require(script.Parent.Atmos)
local Audio = require(script.Parent.Audio)
local UI = require(script.Parent.Parent.UI.UIKit)

local Council = {}
Council.State = {} -- { role, seat, shown, ann, ev, at }
local listeners = {}

-- the role before the server's push arrives: only the ruler's own account (or Studio) can guess it locally
function Council.Role()
	local s = Council.State
	if s.at then
		return s.role
	end
	local me = Players.LocalPlayer
	if me and (me.UserId == Cfg.SovereignId or RunService:IsStudio()) then
		return "sovereign"
	end
	return nil
end

-- seconds left on a cooldown pushed by the server ("ann" / "ev")
function Council.Left(key)
	local s = Council.State
	return math.max(0, math.ceil((s[key] or 0) - (os.clock() - (s.at or os.clock()))))
end

function Council.OnChange(fn)
	table.insert(listeners, fn)
	return function()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
end

local ceremonyAt = 0
local function ceremony(d)
	local e = Cfg.Sovereign.eclipse
	local start = os.clock()
	ceremonyAt = start
	Audio.Play("Bell", { pitch = 0.32, volume = 1 })
	task.delay(0.5, function()
		Audio.Play("ThunderCrack", { pitch = 0.5, volume = 0.6 })
	end)
	task.delay(e.rise * 0.6, function()
		UI.Banner(string.upper(tostring(d.name or Cfg.Sovereign.title)), "walks among you", Cfg.Sovereign.color, "Secret")
	end)
	local conn
	conn = RunService.Heartbeat:Connect(function()
		if ceremonyAt ~= start then
			conn:Disconnect() -- a newer ceremony took over
			return
		end
		local t = os.clock() - start
		local k
		if t < e.rise then
			k = t / e.rise
		elseif t < e.rise + e.hold then
			k = 1
		else
			k = 1 - (t - e.rise - e.hold) / e.fall
		end
		k = math.clamp(k, 0, 1)
		Atmos.SetEclipse(k * k * (3 - 2 * k))
		if t >= e.rise + e.hold + e.fall then
			Atmos.SetEclipse(0)
			conn:Disconnect()
		end
	end)
end

-- ===== the Crimson Wall Ward (Services/WallWardService, Plan-Council sec 7) =====
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local WARD = Cfg.WallWard.color
local BLACK = Color3.fromRGB(8, 4, 12)

local function fxPart(pos, size, shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = size or Vector3.one
	p.Shape = shape or Enum.PartType.Block
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace
	return p
end

local function burst(parent, props, n)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	e:Emit(n)
	return e
end

-- the spark gathers: dark-violet motes drawn in from a sphere to a black core, a growing violet glow, a low hum
local function wardCharge(d)
	if typeof(d.origin) ~= "Vector3" then
		return
	end
	local t = math.clamp(tonumber(d.t) or 0.6, 0.1, 2)
	local shell = fxPart(d.origin, Vector3.new(12, 12, 12), Enum.PartType.Ball)
	local e = Instance.new("ParticleEmitter")
	e.Texture = Textures.px_sparkle or Textures.sparkle
	e.Shape = Enum.ParticleEmitterShape.Sphere
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	e.Speed = NumberRange.new(14, 20)
	e.Lifetime = NumberRange.new(0.3, 0.45)
	e.Rate = 90
	e.LightEmission = 0.6
	e.Color = ColorSequence.new(WARD, BLACK)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.1) })
	e.Parent = shell
	local core = fxPart(d.origin, Vector3.new(0.4, 0.4, 0.4), Enum.PartType.Ball)
	core.Transparency = 0
	core.Material = Enum.Material.SmoothPlastic
	core.Color = BLACK
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range = WARD, 0, 4
	light.Parent = core
	local info = TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(core, info, { Size = Vector3.new(3, 3, 3) }):Play()
	TweenService:Create(light, info, { Brightness = 4, Range = 22 }):Play()
	Audio.Play("ChargeUp", { pos = d.origin, pitch = 0.4, volume = 0.9 })
	Audio.Play("FruitHum", { pos = d.origin, pitch = 0.45, volume = 0.7 })
	Debris:AddItem(shell, t + 0.05)
	Debris:AddItem(core, t + 0.05)
end

-- the bolt: a black core beam with a violet-red rim from the spark into the player, then one explosion
local function wardBlast(d)
	if typeof(d.origin) ~= "Vector3" or typeof(d.pos) ~= "Vector3" then
		return
	end
	local a = fxPart(d.origin)
	local b = fxPart(d.pos)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = a, b
	local function beam(width, color, transp, light, tex)
		local bm = Instance.new("Beam")
		bm.Attachment0, bm.Attachment1 = a0, a1
		bm.Width0, bm.Width1 = width, width * 0.7
		bm.Color = ColorSequence.new(color)
		bm.Transparency = NumberSequence.new(transp)
		bm.LightEmission = light
		bm.FaceCamera = true
		bm.Segments = 12
		bm.CurveSize0, bm.CurveSize1 = math.random(-3, 3), math.random(-3, 3)
		if tex then
			bm.Texture = tex
			bm.TextureSpeed = 4
			bm.TextureLength = 6
		end
		bm.Parent = a
		return bm
	end
	local rim = beam(4.2, WARD, 0.25, 1, Textures.px_lightning or Textures.lightning)
	local core = beam(1.6, BLACK, 0, 0)
	-- the explosion where it lands
	burst(b, { Texture = Textures.px_smoke or Textures.smoke, Color = ColorSequence.new(BLACK, Color3.fromRGB(40, 10, 40)), LightEmission = 0,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 11) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.6, 1), Speed = NumberRange.new(10, 22), SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-90, 90) }, 26)
	burst(b, { Texture = Textures.px_sparkle or Textures.sparkle, Color = ColorSequence.new(WARD, Color3.fromRGB(255, 80, 120)), LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(30, 60), SpreadAngle = Vector2.new(180, 180), Drag = 4 }, 40)
	local ring = fxPart(d.pos, Vector3.new(2, 2, 2), Enum.PartType.Ball)
	ring.Material = Enum.Material.Neon
	ring.Color = WARD
	ring.Transparency = 0.2
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { Size = Vector3.new(24, 24, 24), Transparency = 1 }):Play()
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range = WARD, 6, 30
	light.Parent = b
	TweenService:Create(light, TweenInfo.new(0.6), { Brightness = 0 }):Play()
	TweenService:Create(rim, TweenInfo.new(0.35), { Width0 = 0, Width1 = 0 }):Play()
	TweenService:Create(core, TweenInfo.new(0.35), { Width0 = 0, Width1 = 0 }):Play()
	Audio.Play("ThunderCrack", { pos = d.pos, pitch = 0.75, volume = 0.9 })
	Audio.Play("Explosion", { pos = d.pos, pitch = 0.6, volume = 1 })
	if d.char == Players.LocalPlayer.Character then
		UI.Notice(Cfg.WallWard.message, Color3.fromRGB(150, 40, 120))
	end
	Debris:AddItem(a, 1.2)
	Debris:AddItem(b, 1.2)
	Debris:AddItem(ring, 0.5)
end

function Council.Start()
	Net.OnPush("Council", function(d)
		Council.State = { role = d.role, seat = d.seat, shown = d.shown == true, ann = tonumber(d.ann) or 0, ev = tonumber(d.ev) or 0, at = os.clock() }
		for _, fn in ipairs(table.clone(listeners)) do
			task.spawn(fn)
		end
	end)
	Net.OnFX(function(kind, data)
		if kind == "SovereignRise" then
			ceremony(type(data) == "table" and data or {})
		elseif kind == "WallWard" and type(data) == "table" then
			if data.phase == "charge" then
				wardCharge(data)
			elseif data.phase == "blast" then
				wardBlast(data)
			end
		end
	end)
	task.spawn(Net.Request, "Council", { op = "state" })
end

return Council
