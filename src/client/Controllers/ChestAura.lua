-- ChestAura (0.1.63, owner: "an aura coming out of the chest in its own colour, not a ring on the ground"):
-- every unopened chest breathes a rarity-coloured aura up out of its lid: a glowing seam line under the lid, pixel
-- flame wisps and motes rising off it and a soft pulsing light. ChestShake charges it (more wisps, brighter seam);
-- the lid moment of ChestOpen bursts it into a light pillar (VFX handlers call Charge / Burst).
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Chests = require(ReplicatedStorage.Shared.Config.Chests)
local Rarity = require(ReplicatedStorage.Shared.Modules.Rarity)
local Tex = require(ReplicatedStorage.Shared.Config.Textures)

local A = {}
local live = {} -- chest model -> { host, seam, light, emitters = { name = emitter }, rates, color, k, charged }
local NEAR = 260 -- emitters run only within this distance of the camera

local function colorOf(m)
	local def = Chests.Tiers[m:GetAttribute("Tier")]
	return def and Rarity.Get(def.rarity).color or Color3.fromRGB(255, 215, 90)
end

local function ns(points)
	local kp = {}
	for _, p in ipairs(points) do
		table.insert(kp, NumberSequenceKeypoint.new(p[1], p[2]))
	end
	return NumberSequence.new(kp)
end

local function emitter(host, props)
	local e = Instance.new("ParticleEmitter")
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.EmissionDirection = Enum.NormalId.Top
	e.Rotation = NumberRange.new(0) -- pixel textures stay square
	e.RotSpeed = NumberRange.new(0)
	for key, v in pairs(props) do
		e[key] = v
	end
	e.Parent = host
	return e
end

local function block(size, cf, c, transparency, name)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = c
	p.Size = size
	p.CFrame = cf
	p.Transparency = transparency
	return p
end

local function remove(m)
	local a = live[m]
	if not a then
		return
	end
	live[m] = nil
	a.host:Destroy()
	a.seam:Destroy()
end

local function build(m)
	if live[m] or m:GetAttribute("ShownOpen") or not m.Parent then
		return
	end
	local body = m:FindFirstChild("Body") or m.PrimaryPart
	if not body then
		return
	end
	local k = body.Size.X / 3.2 -- Captain chests are built 1.35x
	local c = colorOf(m)
	local hi = c:Lerp(Color3.new(1, 1, 1), 0.45)
	-- the body is 1.9k tall around its centre, the lid trim starts right above it: the seam is its top edge
	local seamCf = body.CFrame * CFrame.new(0, 0.985 * k, 0)
	local seam = block(Vector3.new(3.42 * k, 0.07, 2.34 * k), seamCf, hi, 0.15, "AuraSeam")
	seam.Parent = m
	local host = block(Vector3.new(2.9 * k, 0.3, 1.8 * k), seamCf * CFrame.new(0, 0.45 * k, 0), c, 1, "AuraHost")
	host.Parent = m
	local em = {
		wisps = emitter(host, {
			Texture = Tex.px_flame,
			Color = ColorSequence.new(hi, c),
			Size = ns({ { 0, 0.7 * k }, { 0.35, 1.5 * k }, { 1, 0.2 } }),
			Transparency = ns({ { 0, 1 }, { 0.2, 0.3 }, { 0.7, 0.55 }, { 1, 1 } }),
			Lifetime = NumberRange.new(1.0, 1.6),
			Speed = NumberRange.new(2, 3.4),
			SpreadAngle = Vector2.new(8, 8),
			Acceleration = Vector3.new(0, 1.5, 0),
			Rate = 7,
			ZOffset = 0.4,
		}),
		haze = emitter(host, {
			Texture = Tex.px_glow,
			Color = ColorSequence.new(c),
			Size = ns({ { 0, 2.4 * k }, { 1, 4 * k } }),
			Transparency = ns({ { 0, 1 }, { 0.3, 0.72 }, { 1, 1 } }),
			Lifetime = NumberRange.new(1.4, 1.8),
			Speed = NumberRange.new(0.8, 1.3),
			Rate = 2.5,
		}),
		motes = emitter(host, {
			Texture = Tex.px_square,
			Color = ColorSequence.new(hi),
			Size = ns({ { 0, 0.28 }, { 1, 0 } }),
			Transparency = ns({ { 0, 0 }, { 1, 0.4 } }),
			Lifetime = NumberRange.new(1.8, 2.6),
			Speed = NumberRange.new(2.5, 4.5),
			SpreadAngle = Vector2.new(22, 22),
			Drag = 0.4,
			Rate = 3,
		}),
	}
	local rates = {}
	for name, e in pairs(em) do
		rates[name] = e.Rate
	end
	local light = Instance.new("PointLight")
	light.Color = c
	light.Range = 12 * k
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = host
	live[m] = { host = host, seam = seam, light = light, emitters = em, rates = rates, color = c, k = k, phase = math.random() * 6 }
end

-- the build-up before the lid pops (ChestShake, t seconds)
function A.Charge(m, t)
	local a = live[m]
	if not a then
		return
	end
	a.charged = os.clock()
	a.chargeTime = t
	for name, e in pairs(a.emitters) do
		e.Rate = a.rates[name] * (name == "haze" and 3 or 4)
	end
	a.emitters.wisps.Speed = NumberRange.new(3.5, 6)
	TweenService:Create(a.light, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = 4, Range = 18 * a.k }):Play()
end

-- the lid moment of ChestOpen: the aura bursts up into a pillar of light and the chest goes quiet.
-- mine = false (someone else looted it): their lid closes again and the aura comes back for this player
function A.Burst(m, mine)
	local a = live[m]
	local body = m and (m:FindFirstChild("Body") or m.PrimaryPart)
	if not body then
		return
	end
	local k = a and a.k or body.Size.X / 3.2
	local c = a and a.color or colorOf(m)
	local hi = c:Lerp(Color3.new(1, 1, 1), 0.5)
	local base = body.CFrame * CFrame.new(0, 1 * k, 0)
	if a then
		for _, e in pairs(a.emitters) do
			e.Speed = NumberRange.new(10, 18)
			e:Emit(e == a.emitters.wisps and 26 or 10)
			e.Enabled = false
		end
		a.seam.Transparency = 1
		TweenService:Create(a.light, TweenInfo.new(1.4), { Brightness = 0 }):Play()
		live[m] = nil
		Debris:AddItem(a.host, 3)
		Debris:AddItem(a.seam, 0.1)
	end
	-- pillar: a column of light shoots up out of the open chest, then thins and fades
	local fx = workspace:FindFirstChild("ClientFX") or workspace
	local core = block(Vector3.new(1.6 * k, 1, 1.2 * k), base, hi, 0.05, "ChestPillar")
	core.Parent = fx
	local shell = block(Vector3.new(2.8 * k, 1, 2.2 * k), base, c, 0.5, "ChestPillar")
	shell.Parent = fx
	local h = 30 * k
	for _, p in ipairs({ core, shell }) do
		local w = p.Size
		TweenService:Create(p, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(w.X, h, w.Z), CFrame = base * CFrame.new(0, h / 2, 0) }):Play()
		task.delay(0.3, function()
			TweenService:Create(p, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(0.1, h * 1.15, 0.1), CFrame = base * CFrame.new(0, h * 0.6, 0), Transparency = 1 }):Play()
		end)
		Debris:AddItem(p, 1.4)
	end
	if not mine then
		task.delay(4, function()
			if m.Parent and not m:GetAttribute("ShownOpen") then
				build(m)
			end
		end)
	end
end

function A.Start()
	for _, m in ipairs(CollectionService:GetTagged("Chest")) do
		task.spawn(build, m)
	end
	CollectionService:GetInstanceAddedSignal("Chest"):Connect(function(m)
		task.defer(build, m)
	end)
	CollectionService:GetInstanceRemovedSignal("Chest"):Connect(remove)
	-- breathe: seam + light pulse, wisps only near the camera, opened chests (Quest.paintChests) drop their aura
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.05 then
			return
		end
		acc = 0
		local cam = workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position or Vector3.zero
		local now = os.clock()
		for m, a in pairs(live) do
			if not m.Parent or m:GetAttribute("ShownOpen") then
				remove(m)
			else
				local near = (a.host.Position - camPos).Magnitude < NEAR
				for _, e in pairs(a.emitters) do
					e.Enabled = near
				end
				local s = 0.5 + 0.5 * math.sin(now * 2.2 + a.phase)
				if a.charged then
					local q = math.clamp((now - a.charged) / (a.chargeTime or 0.85), 0, 1)
					a.seam.Transparency = 0.15 * (1 - q) + 0.1 * s * (1 - q)
					if now - a.charged > 3 then -- the open never came (too far, already looted): settle back
						a.charged = nil
						for name, e in pairs(a.emitters) do
							e.Rate = a.rates[name]
						end
						a.emitters.wisps.Speed = NumberRange.new(2, 3.4)
						a.light.Brightness, a.light.Range = 1.2, 12 * a.k
					end
				else
					a.seam.Transparency = 0.1 + 0.35 * s
					a.light.Brightness = 0.9 + 0.6 * s
				end
			end
		end
	end)
end

return A
