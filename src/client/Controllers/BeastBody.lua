-- BeastBody (client, Sea Beasts v2, docs/Plan-SeaBeasts.md): draws the WHOLE sea beast boss on this client.
-- The server (Services/SeaBeastService) only moves one invisible root Part (the head's hitbox) and sets attributes;
-- here every client builds the same beast from the same seed:
--   * pieces Assets.SeaBeasts/<Species>_<Head|Seg|Tail> (tools/blender/sea_beasts.py, loaded by AssetService), or
--     plain blocks named by color zone when the meshes are not uploaded yet
--   * look = BeastLook.Roll(species, LookSeed): pattern / teeth / pupil variants pruned, zones tinted from the palette,
--     repainted when Phase changes (enraged colors)
--   * head = the root's CFrame; jaw parts (Jaw_*) turn round the JawHinge marker by the Jaw attribute (client-side
--     CFrames, no Motor6D posing); body + tail follow the head's trail (Shared/Modules/SerpentChain, the same math as
--     the server's BodyPts), with a slither, sea-serpent humps, the neck curling up when the head rears
--   * BeastFX moves: Coil (a loop of body rises and crashes down), Lure (glow builds, flash), Gulp (water rings),
--     Wave / Roar (rings + shake), Enrage, Exposed highlight; hit flash from HP drops; Dead = sinks; Gone = dived
-- Every body part carries SerpentOf = MobUid so clicks on it target the beast (Combat.mobModel).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SB = require(ReplicatedStorage.Shared.Config.SeaBeasts)
local Vox = require(ReplicatedStorage.Shared.Config.SeaBeastVox)
local Chain = require(ReplicatedStorage.Shared.Modules.SerpentChain)
local Look = require(ReplicatedStorage.Shared.Modules.BeastLook)
local Net = require(ReplicatedStorage.Shared.Modules.Net)

local BeastBody = {}
local active = {} -- model -> state
local UP = Vector3.yAxis

local function vfx()
	local ok, m = pcall(require, script.Parent.VFX)
	return ok and m or nil
end
local function audio(name, pos, volume)
	pcall(function()
		require(script.Parent.Audio).Play(name, { pos = pos, volume = volume })
	end)
end

local function vec(t, k)
	return t and Vector3.new(t[1], t[2], t[3]) * k or Vector3.zero
end

local function template(id, piece)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local f = assets and assets:FindFirstChild("SeaBeasts")
	return f and f:FindFirstChild(id .. "_" .. piece)
end

-- ===== placeholder pieces (blocks named by zone) until the meshes are uploaded =====
local function block(m, name, size, cf, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = m
	return p
end

local function fallbackHead(id, k)
	local vx = Vox[id].Head
	local m = Instance.new("Model")
	local s = vec(vx.size, k)
	local marks = vx.marks
	local hinge = vec(marks.JawHinge, k)
	local mouth = vec(marks.Mouth, k)
	-- skull + snout above the hinge, belly plate under it
	block(m, "Base", Vector3.new(s.X * 0.86, s.Y * 0.5, s.Z * 0.9), CFrame.new(0, s.Y * 0.18, 0))
	block(m, "BaseDk", Vector3.new(s.X * 0.6, s.Y * 0.12, s.Z * 0.6), CFrame.new(0, s.Y * 0.47, s.Z * 0.08))
	block(m, "Pat_Stripes", Vector3.new(s.X * 0.88, s.Y * 0.08, s.Z * 0.2), CFrame.new(0, s.Y * 0.3, s.Z * 0.15))
	block(m, "Pat_Bands", Vector3.new(s.X * 0.88, s.Y * 0.4, s.Z * 0.1), CFrame.new(0, s.Y * 0.2, s.Z * 0.3))
	block(m, "Pat_Spots", Vector3.new(s.X * 0.3, s.Y * 0.06, s.X * 0.3), CFrame.new(s.X * 0.2, s.Y * 0.44, -s.Z * 0.1))
	block(m, "Pat_Patches", Vector3.new(s.X * 0.4, s.Y * 0.06, s.Z * 0.35), CFrame.new(-s.X * 0.15, s.Y * 0.44, s.Z * 0.2))
	block(m, "Pat_Speckle", Vector3.new(s.X * 0.15, s.Y * 0.05, s.X * 0.15), CFrame.new(0, s.Y * 0.44, s.Z * 0.25))
	block(m, "Belly", Vector3.new(s.X * 0.7, s.Y * 0.16, s.Z * 0.6), CFrame.new(0, hinge.Y - s.Y * 0.02, s.Z * 0.15))
	block(m, "Mouth", Vector3.new(s.X * 0.72, s.Y * 0.08, s.Z * 0.5), CFrame.new(0, hinge.Y + s.Y * 0.05, mouth.Z * 0.6))
	for _, side in ipairs({ "EyeL", "EyeR" }) do
		local e = vec(marks[side], k)
		local r = s.Y * 0.13
		block(m, "Eye", Vector3.one * r * 2, CFrame.new(e), Enum.PartType.Ball)
		local out = Vector3.new(e.X > 0 and 1 or -1, 0, -0.6).Unit
		for _, kind in ipairs(SB.Pupils) do
			local pr = kind == "Pin" and 0.35 or 0.55
			local sz = kind == "Slit" and Vector3.new(r * 0.35, r * 1.3, r * 0.35) or Vector3.one * r * pr * 2
			block(m, "Pupil_" .. kind, sz, CFrame.new(e + out * r * 0.75), kind ~= "Slit" and Enum.PartType.Ball or nil)
		end
	end
	if marks.Lure then
		local l = vec(marks.Lure, k)
		block(m, "Fin", Vector3.new(s.X * 0.04, s.X * 0.04, (l - Vector3.new(0, s.Y * 0.4, 0)).Magnitude), CFrame.lookAt((l + Vector3.new(0, s.Y * 0.4, 0)) / 2, l))
		block(m, "Glow", Vector3.one * s.X * 0.16, CFrame.new(l), Enum.PartType.Ball)
	end
	-- lower jaw (turns round the hinge) + teeth on both jaws
	local jawLen = math.abs(mouth.Z - hinge.Z) + s.Z * 0.15
	local jz = (hinge.Z + mouth.Z) / 2 - s.Z * 0.05
	block(m, "Jaw_Base", Vector3.new(s.X * 0.8, s.Y * 0.18, jawLen), CFrame.new(0, hinge.Y - s.Y * 0.1, jz))
	block(m, "Jaw_Belly", Vector3.new(s.X * 0.6, s.Y * 0.06, jawLen * 0.8), CFrame.new(0, hinge.Y - s.Y * 0.2, jz))
	block(m, "Jaw_Tongue", Vector3.new(s.X * 0.3, s.Y * 0.04, jawLen * 0.6), CFrame.new(0, hinge.Y, jz))
	for _, kind in ipairs(SB.Teeth) do
		local h = kind == "Fang" and s.Y * 0.14 or s.Y * 0.07
		for i = -2, 2 do
			local x = i * s.X * 0.15
			block(m, "Teeth_" .. kind, Vector3.new(s.X * 0.06, h, s.X * 0.06), CFrame.new(x, hinge.Y + s.Y * 0.02 - h / 2, mouth.Z * 0.75))
			block(m, "Jaw_Teeth_" .. kind, Vector3.new(s.X * 0.06, h, s.X * 0.06), CFrame.new(x * 0.9, hinge.Y + h / 2, mouth.Z * 0.7))
		end
	end
	return m
end

local function fallbackPiece(id, piece, k)
	local vx = Vox[id][piece]
	local m = Instance.new("Model")
	local s = vec(vx.size, k)
	local axis = vec(vx.marks.Axis, k)
	local r = math.min(s.X, s.Y) * 0.42
	if piece == "Seg" then
		block(m, "Base", Vector3.new(r * 2, r * 2, s.Z), CFrame.new(axis) * CFrame.Angles(0, math.pi / 2, 0), Enum.PartType.Cylinder)
		block(m, "Belly", Vector3.new(r * 1.4, r * 0.5, s.Z * 0.95), CFrame.new(axis + Vector3.new(0, -r * 0.75, 0)))
		block(m, "Fin", Vector3.new(r * 0.15, s.Y * 0.35, s.Z * 0.6), CFrame.new(axis + Vector3.new(0, r * 1.05, 0)))
		for _, kind in ipairs(SB.Patterns) do
			block(m, "Pat_" .. kind, Vector3.new(r * 2.05, r * 0.3, s.Z * 0.25), CFrame.new(axis + Vector3.new(0, r * 0.55, 0)))
		end
	else
		block(m, "Base", Vector3.new(r * 1.6, r * 1.6, s.Z * 0.7), CFrame.new(axis + Vector3.new(0, 0, -s.Z * 0.1)))
		block(m, "Fin", Vector3.new(r * 0.2, s.Y * 0.9, s.Z * 0.35), CFrame.new(axis + Vector3.new(0, 0, s.Z * 0.32)))
		block(m, "Belly", Vector3.new(r * 1.2, r * 0.4, s.Z * 0.6), CFrame.new(axis + Vector3.new(0, -r * 0.7, -s.Z * 0.1)))
	end
	return m
end

-- one piece as { parts, rel CFrames (from the piece pivot), jaw flags }
local function makePiece(id, piece, scale, look, folder, uid)
	local sp = SB.Species[id]
	local tpl = template(id, piece)
	local m
	if tpl then
		m = tpl:Clone()
		m:ScaleTo(m:GetScale() * scale)
		m:PivotTo(CFrame.new())
	else
		m = piece == "Head" and fallbackHead(id, sp.voxel * scale) or fallbackPiece(id, piece, sp.voxel * scale)
		m.WorldPivot = CFrame.new()
	end
	local kept = Look.Prune(m, look)
	local out = { parts = {}, rel = {}, jaw = {}, model = m }
	for _, p in ipairs(kept) do
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = true -- click the beast to target it
		p.CastShadow = piece ~= "Seg"
		p:SetAttribute("SerpentOf", uid)
		table.insert(out.parts, p)
		table.insert(out.rel, p.CFrame)
		table.insert(out.jaw, Look.IsJaw(p.Name))
	end
	m.Parent = folder
	return out
end

local function build(model)
	local id = model:GetAttribute("SeaBeast")
	local sp = SB.Species[id]
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	if not sp or not Vox[id] or not root then
		return
	end
	local scale = model:GetAttribute("Scale") or 1
	local look = Look.Roll(id, model:GetAttribute("LookSeed") or 1)
	local k = sp.voxel * scale
	local uid = model:GetAttribute("MobUid")
	local folder = Instance.new("Model")
	folder.Name = "GVSeaBeast"
	folder.Parent = workspace
	local spec = { segments = sp.body.segments, spacing = sp.body.spacing * scale, shrink = sp.body.shrink, radius = sp.body.radius * scale, tailLength = sp.body.tailLength * scale }
	local st = {
		model = model, root = root, id = id, sp = sp, look = look, scale = scale, k = k, folder = folder, spec = spec,
		chain = Chain.New(spec), wave = 0, moving = 0, jaw = 0, phase = model:GetAttribute("Phase") or 1, all = {},
		hinge = vec(Vox[id].Head.marks.JawHinge, k), lure = Vox[id].Head.marks.Lure and vec(Vox[id].Head.marks.Lure, k),
		lastHp = model:GetAttribute("HP"),
	}
	st.head = makePiece(id, "Head", scale, look, folder, uid)
	st.segs = {}
	local offsets = Chain.Offsets(spec)
	for _, o in ipairs(offsets) do
		local piece = o.tail and "Tail" or "Seg"
		local pc = makePiece(id, piece, scale * o.scale, look, folder, uid)
		pc.axis = vec(Vox[id][piece].marks.Axis, k * o.scale)
		pc.d = o.d
		pc.tail = o.tail
		table.insert(st.segs, pc)
	end
	for _, pc in ipairs({ st.head, table.unpack(st.segs) }) do
		for _, p in ipairs(pc.parts) do
			table.insert(st.all, p)
		end
	end
	Look.Paint(st.all, look, st.phase)
	-- hit flash / Exposed outline
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = folder
	hl.Parent = folder
	st.hl = hl
	if st.lure then
		local a = Instance.new("Part")
		a.Name = "LureLight"
		a.Transparency = 1
		a.Anchored = true
		a.CanCollide = false
		a.CanQuery = false
		a.CanTouch = false
		a.Size = Vector3.one
		a.Parent = folder
		local light = Instance.new("PointLight")
		light.Range = 30 * scale
		light.Brightness = 1.2
		light.Color = Look.Colors(look, st.phase).Glow
		light.Parent = a
		st.lurePart, st.lureLight = a, light
	end
	local neck = model:GetAttribute("NeckOffset") or Vector3.zero
	Chain.Reset(st.chain, root.CFrame:PointToWorldSpace(neck), -root.CFrame.LookVector)
	active[model] = st
	model:GetAttributeChangedSignal("Phase"):Connect(function()
		st.phase = model:GetAttribute("Phase") or 1
		Look.Paint(st.all, look, st.phase)
		if st.lureLight then
			st.lureLight.Color = Look.Colors(look, st.phase).Glow
		end
	end)
	model:GetAttributeChangedSignal("HP"):Connect(function()
		local hp = model:GetAttribute("HP") or 0
		if st.lastHp and hp < st.lastHp then
			st.flashAt = os.clock()
		end
		st.lastHp = hp
	end)
end

-- ===== per frame =====
local cfBuf, partBuf = {}, {}
local function place(pc, cf, jawCf)
	for i, p in ipairs(pc.parts) do
		table.insert(partBuf, p)
		table.insert(cfBuf, (pc.jaw[i] and jawCf or cf) * pc.rel[i])
	end
end

local function sink(st, dt)
	st.sinkT = (st.sinkT or 0) + dt
	local down = CFrame.new(0, -dt * (6 + st.sinkT * 10) * st.scale, 0)
	for _, p in ipairs(st.all) do
		if p.Parent then
			p.CFrame = down * p.CFrame
			if st.sinkT > 1.5 then
				p.Transparency = math.min(1, p.Transparency + dt * 0.6)
			end
		end
	end
	if st.sinkT > 4 then
		active[st.model] = nil
		st.folder:Destroy()
	end
end

local function update(st, dt)
	local model, root = st.model, st.root
	if st.dying or not model.Parent or not root.Parent or model:GetAttribute("Dead") then
		if not st.dying then
			st.dying = true
			if st.lurePart then
				st.lurePart:Destroy()
				st.lurePart = nil
			end
			st.hl.FillTransparency = 1
			st.hl.OutlineTransparency = 1
		end
		sink(st, dt)
		return
	end
	local now = os.clock()
	local headCf = root.CFrame
	-- jaw: eased toward the Jaw attribute (0 shut .. 1.3 gaping), turned round the hinge
	local want = model:GetAttribute("Jaw") or 0
	st.jaw += (want - st.jaw) * math.min(1, dt * (want < st.jaw and 18 or 7))
	local a = st.jaw * st.sp.jawOpen
	local jawCf = headCf * CFrame.new(st.hinge) * CFrame.Angles(-a, 0, 0) * CFrame.new(-st.hinge)
	table.clear(partBuf)
	table.clear(cfBuf)
	place(st.head, headCf, jawCf)
	-- body: trail of the neck along the water line; the neck curls up after a reared head
	local neck = model:GetAttribute("NeckOffset") or Vector3.zero
	local head = headCf:PointToWorldSpace(neck)
	local bodyY = model:GetAttribute("BodyY") or head.Y
	local anchor = Vector3.new(head.X, math.min(head.Y, bodyY), head.Z)
	local rise = math.max(0, head.Y - bodyY)
	Chain.Push(st.chain, anchor)
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	st.moving += ((speed > 3 and 1 or 0) - st.moving) * math.min(1, dt * 2)
	st.wave += dt * (1.1 + math.min(speed, 40) * 0.05)
	local pieces = Chain.Pieces(st.chain, anchor)
	local n = #pieces
	local reach = 8 * st.scale + rise * 0.75
	local radius = st.spec.radius
	local amp = (0.6 + 2.2 * st.moving) * st.scale
	local coil = st.coil
	local pos = table.create(n)
	for i, pc in ipairs(pieces) do
		local flat = Vector3.new(pc.dir.X, 0, pc.dir.Z)
		flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.new(0, 0, -1)
		local right = flat:Cross(UP)
		local fade = math.clamp(pc.d / (20 * st.scale), 0, 1)
		local side = math.sin(st.wave * 1.6 - pc.d * 0.045 / st.scale) * amp * fade
		-- sea-serpent humps: the body rolls over the water in a slow travelling wave
		local hump = math.max(0, math.sin(st.wave - pc.d * 0.03 / st.scale)) * radius * 0.55 * fade
		local p = pc.pos + right * side + UP * hump
		if rise > 0 then
			local kk = math.max(0, 1 - pc.d / reach)
			p += UP * rise * kk ^ 1.4
		end
		if coil then
			local i0, i1 = math.floor(n * 0.25), math.ceil(n * 0.75)
			if i >= i0 and i <= i1 then
				local w = math.sin(math.pi * (i - i0) / math.max(1, i1 - i0))
				local t = (now - coil.t0) / coil.time
				if t < 1 then
					local e = t * t * (3 - 2 * t)
					p += UP * w * radius * 4.5 * e + (coil.pos - p) * Vector3.new(1, 0, 1) * w * 0.45 * e
				elseif t < 1.6 then
					local e = math.max(0, 1 - (t - 1) / 0.6)
					p += (coil.pos - p) * Vector3.new(1, 0, 1) * w * 0.45 * e
				end
			end
			if now - coil.t0 > coil.time * 1.6 then
				st.coil = nil
			end
		end
		pos[i] = p
	end
	for i = 1, n do
		local pc = st.segs[i]
		if pc then
			local ahead = i == 1 and head or pos[i - 1]
			local behind = pos[i + 1] or (pos[i] - (ahead - pos[i]))
			local lk = ahead - behind
			lk = lk.Magnitude > 1e-3 and lk.Unit or Vector3.new(0, 0, -1)
			local cf = CFrame.lookAt(pos[i], pos[i] + lk) * CFrame.new(-pc.axis)
			place(pc, cf, cf)
		end
	end
	workspace:BulkMoveTo(partBuf, cfBuf, Enum.BulkMoveMode.FireCFrameChanged)
	-- lure light: grows while it charges
	if st.lurePart then
		local charge = model:GetAttribute("LureCharge") or 0
		st.lurePart.CFrame = headCf * CFrame.new(st.lure)
		st.lureLight.Range = (25 + charge * 45) * st.scale
		st.lureLight.Brightness = 1 + charge * 6 + (charge > 0 and math.sin(now * (8 + charge * 30)) * charge * 2 or 0)
	end
	-- outline / flash: Exposed pulses gold, a hit flashes white
	local hl = st.hl
	if model:GetAttribute("Exposed") then
		hl.OutlineColor = Color3.fromRGB(255, 220, 80)
		hl.OutlineTransparency = 0.2 + math.sin(now * 8) * 0.2
	elseif (model:GetAttribute("LureCharge") or 0) > 0 then
		hl.OutlineColor = Color3.fromRGB(255, 255, 200)
		hl.OutlineTransparency = 0.5
	else
		hl.OutlineTransparency = 1
	end
	local f = st.flashAt and (now - st.flashAt) or 1
	if f < 0.12 then
		hl.FillColor = Color3.new(1, 1, 1)
		hl.FillTransparency = 0.55 + f * 3
	elseif st.enrageAt and now - st.enrageAt < 1.2 then
		hl.FillColor = Color3.fromRGB(255, 50, 40)
		hl.FillTransparency = 0.4 + (now - st.enrageAt) * 0.5
	else
		hl.FillTransparency = 1
	end
end

-- ===== BeastFX moments =====
local function nearMe(pos, r)
	local char = Players.LocalPlayer.Character
	local hr = char and char:FindFirstChild("HumanoidRootPart")
	return hr and Vector2.new(hr.Position.X - pos.X, hr.Position.Z - pos.Z).Magnitude <= r, hr
end

local function shake(strength, time)
	task.spawn(function()
		local cam = workspace.CurrentCamera
		local t0 = os.clock()
		while os.clock() - t0 < time do
			local k = 1 - (os.clock() - t0) / time
			cam.CFrame = cam.CFrame * CFrame.new((math.random() - 0.5) * strength * k, (math.random() - 0.5) * strength * k, 0)
			RunService.RenderStepped:Wait()
		end
	end)
end

local function onFX(kind, d)
	if kind ~= "BeastFX" or type(d) ~= "table" or typeof(d.model) ~= "Instance" then
		return
	end
	local st = active[d.model]
	local V = vfx()
	local move = d.move
	local water = Color3.fromRGB(190, 235, 255)
	if move == "Coil" and st and typeof(d.pos) == "Vector3" then
		st.coil = { pos = d.pos, t0 = os.clock(), time = d.time or 1.3 }
		task.delay(d.time or 1.3, function()
			if V then
				V.Ring(d.pos, d.radius or 30, water, 0.6)
				V.Splash(d.pos, 30)
			end
			if nearMe(d.pos, (d.radius or 30) * 2.5) then
				shake(1.6, 0.6)
			end
		end)
	elseif move == "Roar" and typeof(d.pos) == "Vector3" then
		audio("BossRoar", d.pos, 1)
		task.delay(d.time or 1.4, function()
			if V then
				V.Ring(d.pos, d.radius or 90, Color3.fromRGB(255, 240, 220), 0.7)
				V.Ring(d.pos, (d.radius or 90) * 0.6, water, 0.5)
			end
			if nearMe(d.pos, (d.radius or 90) * 1.5) then
				shake(1.2, 0.8)
			end
		end)
	elseif move == "Wave" and typeof(d.pos) == "Vector3" then
		task.delay(d.time or 1.6, function()
			if V then
				for i = 0, 2 do
					task.delay(i * 0.15, function()
						V.Ring(d.pos, (d.radius or 110) * (0.5 + i * 0.25), water, 0.8)
					end)
				end
				V.Splash(d.pos, 40)
			end
			if nearMe(d.pos, (d.radius or 110) * 1.3) then
				shake(2, 0.7)
			end
		end)
	elseif move == "Gulp" and typeof(d.pos) == "Vector3" then
		-- rings of water rushing into the mouth
		local t = d.time or 3.5
		for i = 0, math.floor(t / 0.35) do
			task.delay(i * 0.35, function()
				if V then
					V.Ring(d.pos, (d.radius or 170) * 0.5, water, 0.45)
				end
			end)
		end
	elseif move == "LureFlash" and typeof(d.pos) == "Vector3" then
		local near, hr = nearMe(d.pos, d.radius or 70)
		if V then
			V.Flash(d.pos, Color3.fromRGB(255, 255, 220), 30)
		end
		if near and hr and V then
			local to = Vector3.new(d.pos.X - hr.Position.X, 0, d.pos.Z - hr.Position.Z)
			local cam = workspace.CurrentCamera.CFrame.LookVector
			local facing = to.Magnitude > 0.1 and Vector3.new(cam.X, 0, cam.Z).Unit:Dot(to.Unit) > 0.3
			V.ScreenFlash(Color3.new(1, 1, 0.9), facing and 0.95 or 0.3, facing and 1.4 or 0.4)
		end
	elseif move == "LureBreak" and st and st.lurePart and V then
		V.Burst(st.lurePart.Position, 12, Color3.fromRGB(255, 250, 200), 0.5)
	elseif move == "Enrage" and st then
		st.enrageAt = os.clock()
		audio("BossRoar", st.root.Position, 1)
		if nearMe(st.root.Position, 300) then
			shake(1, 1)
		end
	elseif move == "Exposed" and st and V then
		V.Splash(st.root.Position, 30)
	end
end

local function watch(m)
	if m:IsA("Model") and not active[m] and m:GetAttribute("SeaBeast") then
		task.delay(0.2, function()
			if m.Parent and not active[m] then
				local ok, err = pcall(build, m)
				if not ok then
					warn("[BeastBody] build:", err)
				end
			end
		end)
	end
end

function BeastBody.Start()
	local folder = workspace:WaitForChild("Monsters", 60)
	if not folder then
		return
	end
	for _, m in ipairs(folder:GetChildren()) do
		watch(m)
	end
	folder.ChildAdded:Connect(function(m)
		task.wait(0.2)
		watch(m)
	end)
	Net.OnFX(onFX)
	RunService.RenderStepped:Connect(function(dt)
		for model, st in pairs(active) do
			local ok, err = pcall(update, st, dt)
			if not ok then
				warn("[BeastBody]", err)
				active[model] = nil
				st.folder:Destroy()
			end
		end
	end)
end

-- Dev tab gallery / tests: the state of a beast drawn here
function BeastBody.Get(model)
	return active[model]
end

return BeastBody
