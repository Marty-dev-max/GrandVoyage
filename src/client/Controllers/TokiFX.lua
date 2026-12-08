-- TokiFX (client, v0.25.70; 0.1.265 owner detail pass): Conqueror's Roar, always in the roarer's own Toki color.
--   1 GLARE (Wave.Wind s): the roarer's eyes light up with a glint, the world goes dark and takes their color
--     (Atmos.SetDread, released by itself if this stops), focus lines flash and the camera pushes in.
--   2 PRESSURE WAVE: a black dome with a colored rim blasts out at the server's Wave.Speed (same front as the server's
--     knockback), voxel rings race over the ground, the camera pulls back out as it spreads.
--   3 BLACK LIGHTNING: jagged bolts, black with a glowing edge in the color, re-randomized every few frames, crackle
--     round the body and along the dome (pooled parts, one Heartbeat drives them all).
--   4 KNOCKOUT ORDER: a bolt drops on every cowed monster the moment the front reaches it (closest first).
--   5 CLASH (TokiClash, server-detected): two Roars meet: the sky darkens in both colors, cracks along the line between
--     the rivals, and a vertical pillar of lightning (white core, one color on each side) splits it where they meet.
--   6 CAMERA: zoom in on the glare, out with the wave; additive FOV + a push applied after Roblox's camera each frame,
--     so the player's own camera is never taken over and nothing is left changed afterwards.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local TokiCfg = require(ReplicatedStorage.Shared.Config.Toki)
local Tex = require(ReplicatedStorage.Shared.Config.Textures)
local Voxels = require(script.Parent.Voxels)
local Atmos = require(script.Parent.Atmos)

local TokiFX = {}
local folder
local FAR = CFrame.new(0, -5000, 0)
local BLACK = Color3.fromRGB(6, 4, 10)

local function colorOf(hex)
	local ok, c = pcall(Color3.fromHex, hex or "")
	return ok and c or TokiCfg.ColorOf(nil)
end

local function audio(name, opts)
	pcall(function()
		require(script.Parent.Audio).Play(name, opts)
	end)
end

-- ===== part pool (bolt segments, ring blocks): taken and given back, never left in the world =====
local free = {}
local function take(size, color, cf, transp)
	local p = table.remove(free)
	if not p then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Parent = folder
	end
	p.Size, p.Color, p.CFrame, p.Transparency = size, color, cf, transp or 0
	return p
end
local function give(p)
	if #free < 500 then
		p.Transparency = 1
		p.CFrame = FAR
		table.insert(free, p)
	else
		p:Destroy()
	end
end
-- a pooled block that fades out over `life` (rings, flecks)
local fades = {}
local function fadeBlock(size, color, cf0, cf1, life, transp0)
	local p = take(size, color, cf0, transp0 or 0)
	table.insert(fades, { p = p, cf0 = cf0, cf1 = cf1 or cf0, t0 = os.clock(), life = life, tr = transp0 or 0 })
end

-- ===== black lightning =====
-- a bolt = n segments from a to b (Vector3 or function -> Vector3, so it can ride a moving body or the growing dome):
-- a black core inside a translucent glowing edge (and an optional second edge color on the other side: the clash
-- pillar). Its kinks re-randomize every `every` s; `grow` s = it shoots out from a to b first.
local bolts = {}
local function posOf(v)
	if type(v) == "function" then
		return v()
	end
	return v
end
local function reroll(bo)
	bo.offs = {}
	for i = 1, bo.n - 1 do
		bo.offs[i] = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2
	end
end
local function addBolt(a, b, edge, life, opts)
	opts = opts or {}
	-- the black core is drawn 1.35x thicker than `w` and the edge more see-through (Studio: bloom washed a thin core out)
	local core = opts.core or BLACK
	local bo = { a = a, b = b, edge = edge, n = opts.n or 6, w = (opts.w or 0.34) * (core == BLACK and 1.35 or 1), glowW = opts.glowW or 2.1, jag = opts.jag or 0.2,
		t0 = os.clock(), life = life, every = opts.every or 0.06, nextRe = 0, segs = {}, edge2 = opts.edge2, sideVec = opts.sideVec,
		grow = opts.grow, up = opts.up, core = core, glowT = opts.glowT or 0.6 }
	for i = 1, bo.n do
		local s = { core = take(Vector3.one, bo.core, FAR, 0), glow = take(Vector3.one, edge, FAR, bo.glowT) }
		if bo.edge2 then
			s.glow2 = take(Vector3.one, bo.edge2, FAR, bo.glowT)
		end
		bo.segs[i] = s
	end
	reroll(bo)
	table.insert(bolts, bo)
	return bo
end
local function dropBolt(bo)
	for _, s in ipairs(bo.segs) do
		give(s.core)
		give(s.glow)
		if s.glow2 then
			give(s.glow2)
		end
	end
end

local movers, cfs = {}, {}
local function stepBolts(now)
	table.clear(movers)
	table.clear(cfs)
	for i = #bolts, 1, -1 do
		local bo = bolts[i]
		local age = now - bo.t0
		local okA, a = pcall(posOf, bo.a)
		local okB, b = pcall(posOf, bo.b)
		if age >= bo.life or not okA or not okB or typeof(a) ~= "Vector3" or typeof(b) ~= "Vector3" then
			dropBolt(bo)
			table.remove(bolts, i)
		else
			if bo.grow then
				b = a:Lerp(b, math.min(1, age / bo.grow))
			end
			if now >= bo.nextRe then
				bo.nextRe = now + bo.every
				reroll(bo)
			end
			local dir = b - a
			local len = dir.Magnitude
			if len > 0.05 then
				local u = dir / len
				local up = bo.up or (math.abs(u.Y) > 0.9 and Vector3.xAxis or Vector3.yAxis)
				-- fade out over the last 40% of its life, with a flicker
				local k = math.clamp((1 - age / bo.life) / 0.4, 0, 1)
				local flick = math.random() < 0.12 and 0.5 or 0
				local prev = a
				for j = 1, bo.n do
					local p1
					if j == bo.n then
						p1 = b
					else
						local o = bo.offs[j]
						o -= u * o:Dot(u) -- sideways kinks only
						p1 = a + dir * (j / bo.n) + o * (len * bo.jag)
					end
					local s = bo.segs[j]
					local l = (p1 - prev).Magnitude
					local cf = CFrame.lookAt((prev + p1) / 2, p1, up)
					local w = bo.w
					s.core.Size = Vector3.new(w, w, l + w * 0.6)
					s.core.Transparency = 1 - k * (1 - flick)
					table.insert(movers, s.core)
					table.insert(cfs, cf)
					local gw = w * bo.glowW
					local gt = 1 - k * (1 - bo.glowT) * (1 - flick)
					if s.glow2 then
						-- two edge colors, each on its own rival's side (sideVec points from edge -> edge2)
						local sign = cf.RightVector:Dot(bo.sideVec or Vector3.xAxis) >= 0 and 1 or -1
						s.glow.Size = Vector3.new(gw * 0.6, gw, l + w)
						s.glow2.Size = s.glow.Size
						s.glow.Transparency, s.glow2.Transparency = gt, gt
						table.insert(movers, s.glow)
						table.insert(cfs, cf * CFrame.new(-sign * gw * 0.32, 0, 0))
						table.insert(movers, s.glow2)
						table.insert(cfs, cf * CFrame.new(sign * gw * 0.32, 0, 0))
					else
						s.glow.Size = Vector3.new(gw, gw, l + w)
						s.glow.Transparency = gt
						table.insert(movers, s.glow)
						table.insert(cfs, cf)
					end
					prev = p1
				end
			end
		end
	end
	for i = #fades, 1, -1 do
		local f = fades[i]
		local k = (now - f.t0) / f.life
		if k >= 1 then
			give(f.p)
			table.remove(fades, i)
		else
			table.insert(movers, f.p)
			table.insert(cfs, f.cf0:Lerp(f.cf1, k))
			f.p.Transparency = f.tr + (1 - f.tr) * k * k
		end
	end
	if #movers > 0 then
		workspace:BulkMoveTo(movers, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ===== world dread (Atmos owns Lighting; it lets go by itself when nobody refreshes it) =====
local dread = {} -- [key] = { k, color, at }
local function setDread(key, k, color)
	dread[key] = { k = k, color = color, at = os.clock() }
end
local function stepDread(now)
	local best
	for key, s in pairs(dread) do
		if now - s.at > 0.3 then
			dread[key] = nil
		elseif not best or s.k > best.k then
			best = s
		end
	end
	if best and best.k > 0.001 then
		Atmos.SetDread(best.k, best.color)
	end
end

-- ===== camera (6): zoom in on the glare, out with the wave =====
local cam0 -- { t0, wind, grow, s }
local fovApplied = 0
local function easeOut(k)
	k = math.clamp(k, 0, 1)
	return 1 - (1 - k) * (1 - k)
end
local function camStep()
	local cam = workspace.CurrentCamera
	local st = cam0
	if not st or not cam then
		RunService:UnbindFromRenderStep("GVTokiCam")
		return
	end
	local t = os.clock() - st.t0
	local fov, push, shk = 0, 0, 0
	if t < st.wind then
		local e = easeOut(t / st.wind)
		fov, push = -14 * e, 0.3 * e
	elseif t < st.wind + st.grow then
		local k = (t - st.wind) / st.grow
		local e = easeOut(k)
		fov, push, shk = -14 + 26 * e, 0.3 - 0.42 * e, 1 - k * 0.6
	else
		local k = math.clamp((t - st.wind - st.grow) / 0.9, 0, 1)
		local e = k * k * (3 - 2 * k)
		fov, push, shk = 12 * (1 - e), -0.12 * (1 - e), math.max(0, 0.4 - k)
	end
	fov, push, shk = fov * st.s, push * st.s, (shk + (st.extra or 0)) * st.s
	local done = t >= st.wind + st.grow + 0.9
	if cam.CameraType == Enum.CameraType.Custom then
		if done then
			fov = 0
		end
		cam.FieldOfView += fov - fovApplied
		fovApplied = fov
		if not done then
			local dist = (cam.CFrame.Position - cam.Focus.Position).Magnitude
			local move = math.min(push * dist, math.max(0, dist - 3))
			local sx, sy = (math.random() - 0.5) * shk, (math.random() - 0.5) * shk
			cam.CFrame = cam.CFrame * CFrame.new(sx, sy, -move)
		end
	else
		fovApplied = 0 -- a cutscene owns the camera now: it sets its own FOV, leave it be
	end
	if done then
		cam0 = nil
		RunService:UnbindFromRenderStep("GVTokiCam")
	end
end
local function camKick(wind, grow, strength, extraShake)
	local was = cam0
	cam0 = { t0 = os.clock(), wind = wind, grow = grow, s = math.clamp(strength, 0, 1.4), extra = extraShake }
	if not was then
		RunService:BindToRenderStep("GVTokiCam", Enum.RenderPriority.Camera.Value + 1, camStep)
	end
end

-- ===== screen overlays =====
local gui
local function screen()
	local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return nil
	end
	if not gui or not gui.Parent then
		gui = Instance.new("ScreenGui")
		gui.Name = "GVTokiFX"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 40
		gui.Parent = pg
	end
	return gui
end
local function screenEdge(color)
	local g = screen()
	if not g then
		return
	end
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundTransparency = 1
	f.Parent = g
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 46
	stroke.Transparency = 0.15
	stroke.Parent = f
	TweenService:Create(stroke, TweenInfo.new(0.8, Enum.EasingStyle.Quad), { Transparency = 1, Thickness = 6 }):Play()
	Debris:AddItem(f, 0.85)
end
-- anime focus lines rushing at the screen center, in the color (the glare)
local function focusLines(color, life)
	local g = screen()
	if not g then
		return
	end
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Image = Tex.focuslines
	img.ImageColor3 = color:Lerp(Color3.new(1, 1, 1), 0.25)
	img.ImageTransparency = 0.15
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(1.6, 1.6)
	img.Parent = g
	TweenService:Create(img, TweenInfo.new(life, Enum.EasingStyle.Quad), { ImageTransparency = 1, Size = UDim2.fromScale(1.05, 1.05) }):Play()
	Debris:AddItem(img, life + 0.05)
end
local function screenFlash(color, peak, life)
	local g = screen()
	if not g then
		return
	end
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1 - peak
	f.Parent = g
	TweenService:Create(f, TweenInfo.new(life, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	Debris:AddItem(f, life + 0.05)
end

-- ===== 1: the eyes light up =====
local function glareEyes(char, color, life)
	local head = char:FindFirstChild("VoxelHead") or char:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local s = head.Size.X
	local hot = color:Lerp(Color3.new(1, 1, 1), 0.55)
	local eyes = {}
	for _, x in ipairs({ -0.2, 0.2 }) do
		local core = take(Vector3.new(0.17 * s, 0.09 * s, 0.04), hot, FAR, 0)
		local halo = take(Vector3.new(0.3 * s, 0.17 * s, 0.03), color, FAR, 0.35)
		table.insert(eyes, { x = x, core = core, halo = halo })
	end
	local glint = take(Vector3.new(0.1, 0.06 * s, 0.03), hot, FAR, 0)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 10
	light.Brightness = 0
	light.Parent = head
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > life or not head.Parent then
			conn:Disconnect()
			for _, e in ipairs(eyes) do
				give(e.core)
				give(e.halo)
			end
			give(glint)
			light:Destroy()
			return
		end
		local on = math.min(1, t / 0.12) * math.clamp((life - t) / 0.35, 0, 1)
		local pulse = 0.85 + 0.15 * math.sin(t * 22)
		local face = head.CFrame * CFrame.new(0, 0.08 * s, -s / 2 - 0.03)
		for _, e in ipairs(eyes) do
			e.core.CFrame = face * CFrame.new(e.x * s, 0, 0)
			e.halo.CFrame = face * CFrame.new(e.x * s, 0, 0.01)
			e.core.Transparency = 1 - on
			e.halo.Transparency = 1 - on * 0.65 * pulse
		end
		-- the glint: a streak of light flashes across both eyes in the first moments
		local g = math.clamp(1 - math.abs(t - 0.18) / 0.18, 0, 1)
		glint.Size = Vector3.new(0.1 + g * 3.2 * s, 0.05 * s * (0.4 + g), 0.03)
		glint.CFrame = face * CFrame.new(0, 0, -0.02)
		glint.Transparency = 1 - g
		light.Brightness = on * 5 * pulse
	end)
end

-- the dome: a dark glassy sphere + a glowing rim, each twice (an inside-out copy so you see it from inside too)
local function newDome(color)
	local parts = {}
	local function sphere(col, material, transp, inward)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size = Vector3.one
		p.Color = col
		p.Material = material
		p.Transparency = transp
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
		p.Parent = folder
		table.insert(parts, { p = p, m = m, base = transp, sign = inward and -1 or 1 })
	end
	-- (Studio 0.1.268: a black SmoothPlastic sphere at 0.4 read like 0.75 and the ForceField rim alone hardly
	-- showed: darker shells + a thin Neon film of the color on top, the ForceField kept for its shimmer)
	sphere(BLACK, Enum.Material.SmoothPlastic, 0.12, false)
	sphere(BLACK, Enum.Material.SmoothPlastic, 0.3, true)
	sphere(color, Enum.Material.Neon, 0.82, false)
	sphere(color, Enum.Material.Neon, 0.86, true)
	sphere(color, Enum.Material.ForceField, 0, false)
	sphere(color, Enum.Material.ForceField, 0.2, true)
	local dome = {}
	function dome.set(center, r, fade)
		for i, s in ipairs(parts) do
			local d = r * 2 * (i > 4 and 1.03 or i > 2 and 1.015 or 1)
			s.m.Scale = Vector3.new(d, d, d) * s.sign
			s.p.CFrame = CFrame.new(center)
			s.p.Transparency = s.base + (1 - s.base) * fade
		end
	end
	function dome.destroy()
		for _, s in ipairs(parts) do
			s.p:Destroy()
		end
	end
	return dome
end

-- the ground under a body (the dome's center sits on it, so it is a half sphere on flat ground)
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function groundBelow(char, pos)
	rayParams.FilterDescendantsInstances = { char, folder }
	local hit = workspace:Raycast(pos, Vector3.new(0, -12, 0), rayParams)
	return hit and hit.Position or pos - Vector3.new(0, 3, 0)
end

local function roar(d)
	local char = d.char
	local root = typeof(char) == "Instance" and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local color = colorOf(d.color)
	local radius = math.min(tonumber(d.radius) or 36, 70) -- F9: Conqueror Mastery stretches it (Lv 25 = 62)
	local wind = math.clamp(tonumber(d.wind) or 0.35, 0, 1)
	local speed = math.max(10, tonumber(d.speed) or 55)
	local grow = radius / speed
	local AURA = 2.5 -- after the blast, the will keeps crackling at full radius
	local at = root.Position
	local feet = groundBelow(char, at)
	local key = {}
	local me = Players.LocalPlayer.Character
	local myRoot = me and me:FindFirstChild("HumanoidRootPart")
	local isMe = char == me
	local dist = myRoot and (myRoot.Position - at).Magnitude or math.huge
	local near = isMe or dist <= radius + 60
	-- the bolt edge: the color; very dark colors get a lighter rim so the black core still reads
	local lum = color.R * 0.3 + color.G * 0.59 + color.B * 0.11
	local edge = lum < 0.12 and color:Lerp(Color3.new(1, 1, 1), 0.35) or color

	-- 1 GLARE
	glareEyes(char, edge, wind + AURA + 0.4)
	audio("ZapHit", { pos = at, volume = 0.5, pitch = 0.6 })
	if near then
		camKick(wind, grow, isMe and 1 or math.clamp(1.15 - dist / (radius + 60), 0.35, 1))
		focusLines(edge, wind + 0.35)
	end
	if isMe then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			require(ReplicatedStorage.Shared.Modules.Anim).Play(hum, "Skill_PowerUp")
		end
	end
	-- a few bolts already crackle round the body while the will gathers
	for k = 0, 3 do
		task.delay(k * wind / 4, function()
			if root.Parent then
				local a = math.random() * math.pi * 2
				addBolt(function()
					return root.Position + Vector3.new(0, 0.5, 0)
				end, root.Position + Vector3.new(math.cos(a) * 4.5, math.random() * 4 - 1.5, math.sin(a) * 4.5), edge, 0.16, { n = 4, w = 0.22 })
			end
		end)
	end

	local dome = newDome(edge)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 20
	light.Brightness = 0
	light.Parent = root
	local arc
	local rim, nRim = {}, math.clamp(math.floor(radius * 1.4), 24, 80)
	local blasted = false
	local function blast()
		blasted = true
		-- every roarer has their own voice (one of 4 bursts, by UserId) + the crackle of the aura
		local owner = Players:GetPlayerFromCharacter(char)
		local variant = owner and (owner.UserId % 4) + 1 or math.random(1, 4)
		audio("RoarBurst" .. variant, { pos = at })
		audio("ThunderCrack", { pos = at, volume = 0.7 })
		audio("FinisherBoom", { pos = at })
		pcall(function()
			arc = require(script.Parent.Audio).Attach("RoarArcLoop", root, 80)
		end)
		if near then
			screenEdge(edge)
		end
		-- voxel rings race over the ground with the dome's front (linear: the server knocks on the same clock)
		for ring = 0, 2 do
			local life = grow * (1 + ring * 0.18)
			local n = 30
			for i = 1, n do
				local a = (i + ring * 0.5) / n * math.pi * 2
				local dir = Vector3.new(math.cos(a), 0, math.sin(a))
				local c0 = CFrame.new(feet + dir * 2 + Vector3.new(0, 0.3, 0))
				local c1 = CFrame.new(feet + dir * radius + Vector3.new(0, 0.3, 0))
				fadeBlock(Vector3.new(1.2, 0.5, 1.2), (i + ring) % 3 == 0 and BLACK or edge, c0, c1, life, ring * 0.25)
			end
		end
		-- bolts shoot out from the body as the dome leaves
		for _ = 1, 10 do
			local a = math.random() * math.pi * 2
			local len = radius * (0.35 + math.random() * 0.5)
			local tip = at + Vector3.new(math.cos(a) * len, (math.random() - 0.3) * 6, math.sin(a) * len)
			addBolt(at, tip, edge, 0.35, { n = 7, grow = 0.12, w = 0.4 })
		end
		Voxels.Pixels(at, { count = 40, colors = { edge, BLACK }, size = 0.35, speed = 26, gravity = 0, life = 0.5, glow = 1, spread = 2 })
		for i = 1, nRim do
			local a = i / nRim * math.pi * 2
			table.insert(rim, take(Vector3.new(1, 0.4, 1), i % 3 == 0 and BLACK or edge, CFrame.new(feet + Vector3.new(math.cos(a) * radius, 0.25, math.sin(a) * radius)), 1))
		end
		-- 4: a bolt drops on every monster that is cowed, the moment the front reaches it (closest first)
		for _, m in ipairs(type(d.cowed) == "table" and d.cowed or {}) do
			local mr = typeof(m) == "Instance" and (m.PrimaryPart or m:FindFirstChild("HumanoidRootPart"))
			if mr then
				local flat = Vector3.new(mr.Position.X - at.X, 0, mr.Position.Z - at.Z).Magnitude
				task.delay(flat / speed, function()
					if mr.Parent then
						local p = mr.Position
						addBolt(p + Vector3.new(math.random() * 4 - 2, 10, math.random() * 4 - 2), function()
							return mr.Position
						end, edge, 0.3, { n = 5, grow = 0.06, w = 0.36 })
						Voxels.Pixels(p, { count = 14, colors = { edge, BLACK }, size = 0.3, speed = 14, gravity = -20, life = 0.5, glow = 1, spread = 1.4 })
					end
				end)
			end
		end
	end

	-- one driver for the whole roar: dread, dome, rim, shocks, sound envelope; everything is cleaned up on the way out
	local t0 = os.clock()
	local nextShock, nextDome = 0.15, 0
	local conn
	local function finish()
		conn:Disconnect()
		dome.destroy()
		light:Destroy()
		for _, b in ipairs(rim) do
			give(b)
		end
		if arc then
			TweenService:Create(arc, TweenInfo.new(0.4), { Volume = 0 }):Play()
			Debris:AddItem(arc, 0.45)
		end
	end
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - t0
		if t > wind + AURA or not root.Parent then
			finish()
			return
		end
		-- the world sinks into the color while the will lasts
		if near then
			local up = math.min(1, t / 0.25)
			local out = math.clamp((wind + AURA - t) / 0.6, 0, 1)
			setDread(key, up * out * (isMe and 0.78 or 0.68), color) -- (Studio: 0.9 was near-night)
		end
		if t < wind then
			light.Brightness = t / wind * 3
			return
		end
		if not blasted then
			blast()
		end
		local tb = t - wind
		local c = groundBelow(char, root.Position)
		-- 2: the dome front (linear, the server's clock), fading as it reaches the rim
		local front = math.min(1, tb / grow)
		dome.set(feet, math.max(2, radius * front), math.clamp(tb / (grow + 0.45), 0, 1))
		-- 3: bolts crawl over the dome while it grows
		if tb < grow + 0.2 and tb >= nextDome then
			nextDome = tb + 0.05
			for _ = 1, 2 do
				local a = math.random() * math.pi * 2
				local e = math.rad(10 + math.random() * 60)
				local da = (math.random() - 0.5) * 0.9
				local de = (math.random() - 0.5) * 0.5
				local function onDome(az, el)
					return function()
						local r = radius * math.min(1, (os.clock() - t0 - wind) / grow)
						return feet + Vector3.new(math.cos(az) * math.cos(el), math.sin(el), math.sin(az) * math.cos(el)) * r
					end
				end
				addBolt(onDome(a, e), onDome(a + da, math.clamp(e + de, 0.05, 1.4)), edge, 0.2, { n = 5, w = 0.38, jag = 0.18 })
			end
		end
		local fadeK = t > wind + AURA - 0.5 and (wind + AURA - t) / 0.5 or 1
		local env = (0.55 + 0.45 * math.sin(t * 5.5)) * (0.75 + 0.25 * math.sin(t * 1.7 + 1)) * fadeK
		light.Brightness = 1 + env * 4
		if arc then
			arc.Volume = 0.15 + env * 0.55
			arc.PlaybackSpeed = 0.85 + env * 0.35
		end
		-- the rim shows once the front has passed, and keeps flickering at the full radius
		if tb > grow then
			for i, b in ipairs(rim) do
				local a = i / nRim * math.pi * 2
				b.CFrame = CFrame.new(c + Vector3.new(math.cos(a) * radius, 0.25 + math.max(0, math.sin(t * 14 + i)) * 0.4 * env, math.sin(a) * radius))
				b.Transparency = 1 - (0.35 + env * 0.6) * fadeK
			end
		end
		if tb >= nextShock then
			nextShock = tb + 0.18 + math.random() * 0.1
			-- a shock across the whole area: bolts from the body to the front + arcs along the rim
			local reach = radius * front
			for _ = 1, 4 do
				local a = math.random() * math.pi * 2
				addBolt(function()
					return root.Position + Vector3.new(0, 0.5, 0)
				end, Vector3.new(c.X + math.cos(a) * reach, c.Y + 0.5 + math.random() * 2, c.Z + math.sin(a) * reach), edge, 0.18, { n = 7, w = 0.32 })
			end
			for _ = 1, 2 do
				local a = math.random() * math.pi * 2
				local a2 = a + 0.4 + math.random() * 0.4
				addBolt(Vector3.new(c.X + math.cos(a) * reach, c.Y + 0.6, c.Z + math.sin(a) * reach), Vector3.new(c.X + math.cos(a2) * reach, c.Y + 0.6, c.Z + math.sin(a2) * reach), edge, 0.16, { n = 5, w = 0.3 })
			end
			audio("ZapHit", { pos = root.Position, volume = 0.25 + env * 0.4, pitch = 0.8 + math.random() * 0.5 })
		end
		if math.random() < 0.6 * fadeK then
			Voxels.Pixels(root.Position - Vector3.new(0, 2, 0), { count = 3, colors = { edge, BLACK }, size = 0.3, speed = 2, gravity = -14, life = 0.6, glow = 1, spread = 1.6 })
		end
	end)
end

-- 5: two Conqueror Roars meet (TokiService clashCheck): the sky splits
local function clash(d)
	local pa, pb = d.pa, d.pb
	if typeof(pa) ~= "Vector3" or typeof(pb) ~= "Vector3" then
		return
	end
	local ca, cb = colorOf(d.ca), colorOf(d.cb)
	local mix = ca:Lerp(cb, 0.5)
	local mid = (pa + pb) / 2
	local flat = Vector3.new(pb.X - pa.X, 0, pb.Z - pa.Z)
	local dir = flat.Magnitude > 0.1 and flat.Unit or Vector3.xAxis
	local side = dir:Cross(Vector3.yAxis).Unit
	local key = {}
	local wind = TokiCfg.Conqueror.Wave.Wind
	local LIFE = 3.4
	local me = Players.LocalPlayer.Character
	local myRoot = me and me:FindFirstChild("HumanoidRootPart")
	local dist = myRoot and (myRoot.Position - mid).Magnitude or math.huge
	local close = dist < 160
	-- the two wills grind against each other between the rivals while they gather
	local function chestOf(m, fallback)
		local r = typeof(m) == "Instance" and m:FindFirstChild("HumanoidRootPart")
		return function()
			return r and r.Parent and r.Position + Vector3.new(0, 1, 0) or fallback
		end
	end
	for k = 0, 5 do
		task.delay(k * 0.07, function()
			addBolt(chestOf(d.a, pa), mid + Vector3.new(0, 2 + math.random() * 3, 0), ca, 0.3, { n = 8, w = 0.4, jag = 0.12 })
			addBolt(chestOf(d.b, pb), mid + Vector3.new(0, 2 + math.random() * 3, 0), cb, 0.3, { n = 8, w = 0.4, jag = 0.12 })
		end)
	end
	local ground = groundBelow(folder, mid)
	local skyY = ground.Y + 130
	task.delay(wind + 0.12, function()
		-- the pillar: a white-hot bolt from the ground into the sky, one rival's color on each side
		addBolt(ground, ground + Vector3.new(0, 260, 0), ca, LIFE - wind, { n = 16, w = 2.2, glowW = 2.2, jag = 0.018, every = 0.05,
			edge2 = cb, sideVec = dir, up = side, core = Color3.new(1, 1, 1), glowT = 0.2, grow = 0.18 })
		-- the sky cracks along the line between them, out from the top of the pillar both ways
		for _, sgn in ipairs({ -1, 1 }) do
			local top = Vector3.new(mid.X, skyY, mid.Z)
			addBolt(top, top + dir * sgn * 420 + Vector3.new(0, math.random() * 30 - 10, 0), mix, LIFE - wind, { n = 22, w = 1.6, glowW = 3.2,
				jag = 0.045, every = 0.35, grow = 0.45, glowT = 0.35 })
			for _ = 1, 3 do
				local from = top + dir * sgn * (60 + math.random() * 260)
				addBolt(from, from + (side * (math.random() < 0.5 and -1 or 1) + dir * sgn * 0.5).Unit * (40 + math.random() * 60), mix, LIFE - wind - 0.3,
					{ n = 7, w = 0.9, jag = 0.1, every = 0.3, grow = 0.6 })
			end
		end
		-- where the domes meet: a crackling wall of light across the line, and the ground gives
		for k = 0, 8 do
			task.delay(k * 0.22, function()
				for _ = 1, 3 do
					local h = math.random() * 26
					local o = side * (math.random() - 0.5) * 50
					addBolt(ground + o + Vector3.new(0, h, 0), ground + o * 0.4 + Vector3.new(0, h + math.random() * 14 - 4, 0), math.random() < 0.5 and ca or cb, 0.2, { n = 5, w = 0.45 })
				end
			end)
		end
		for i = 1, 36 do
			local a = i / 36 * math.pi * 2
			local v = Vector3.new(math.cos(a), 0, math.sin(a))
			fadeBlock(Vector3.new(1.6, 0.8, 1.6), i % 2 == 0 and ca or cb, CFrame.new(ground + v * 3), CFrame.new(ground + v * 40 + Vector3.new(0, 1.5, 0)), 0.7)
		end
		Voxels.Pixels(ground + Vector3.new(0, 2, 0), { count = 60, colors = { ca, cb, Color3.new(1, 1, 1) }, size = 0.45, speed = 40, gravity = -10, life = 0.9, glow = 1, spread = 3 })
		audio("ThunderCrack", { pos = mid, volume = 1 })
		audio("FinisherBoom", { pos = mid, volume = 1 })
		if dist <= TokiCfg.Conqueror.Clash.SeeRadius then
			screenFlash(Color3.new(1, 1, 1), close and 0.75 or 0.4, 0.35)
			camKick(0.05, 0.9, close and 1.2 or 0.6, close and 1.4 or 0.5)
		end
	end)
	-- the whole sky sinks into both colors while it lasts (stronger than one Roar)
	local t0 = os.clock()
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - t0
		if t > LIFE + 0.6 then
			conn:Disconnect()
			return
		end
		local up = math.min(1, t / 0.3)
		local out = math.clamp((LIFE + 0.6 - t) / 0.8, 0, 1)
		setDread(key, up * out, mix)
	end)
end

function TokiFX.Start()
	folder = Instance.new("Folder")
	folder.Name = "TokiFX"
	folder.Parent = workspace
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if #bolts > 0 or #fades > 0 then
			stepBolts(now)
		end
		if next(dread) then
			stepDread(now)
		end
	end)
	Net.OnFX(function(kind, d)
		if type(d) ~= "table" then
			return
		end
		local fn = kind == "TokiRoar" and roar or kind == "TokiClash" and clash or nil
		if fn then
			local ok, err = pcall(fn, d)
			if not ok then
				warn("[TokiFX]", err)
			end
		end
	end)
end

return TokiFX
