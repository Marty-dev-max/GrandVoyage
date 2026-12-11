-- CutsceneSea (cutscenes v3, owner 12 Dec: "the wave must be a real mass of water, not a flat effect"): animated sea
-- props for Controllers/Cutscene, built from Parts every shot and moved each screen frame by the prop's `update`.
--
--   Wave(folder, o)    a breaking wall of water: a solid body (opaque columns under a glossy glass skin), a crest
--                      that curls into a lip, foam on top and spray off the lip. o.length, o.height, o.step, o.rise /
--                      o.curl / o.crash = { fromFrame, toFrame } windows. The break peels along the wave (one end first).
--                      Local frame: X = along the wave, Y up, the face (and the curl) toward -Z, y 0 = sea level.
--   Rays(folder, o)    god rays slanting down from the surface (underwater shots), swaying slowly.
--   Surf(folder, o)    a beach wash: a thin sheet of water + a foam edge that runs up the sand and slides back.
--                      Local frame: the sea toward +Z, the beach toward -Z; o.reach = how far up it runs, o.period frames.
--   Wake(ship, o)      foam + spray emitters at a ship's bow and along its sides (a ship under way).
--
-- Every builder returns (model, update) where update(fq, cf) places the parts for pose frame fq with the prop at cf.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Textures = require(Shared.Config.Textures)

local Sea = {}

local V3 = Vector3.new
local rad = math.rad

local function clamp01(x)
	return math.clamp(x, 0, 1)
end
local function ease(a)
	return a * a * (3 - 2 * a)
end
local function prog(win, f)
	if not win then
		return 0
	end
	return ease(clamp01((f - win[1]) / math.max(1e-3, win[2] - win[1])))
end

local function newPart(parent, color, mat, transp)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = V3(0.2, 0.2, 0.2)
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Transparency = transp or 0
	p.Parent = parent
	return p
end

local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	return e
end

local DEEP = Color3.fromRGB(12, 52, 72)
local MID = Color3.fromRGB(20, 92, 114)
local LIGHT = Color3.fromRGB(52, 152, 170)
local CREST = Color3.fromRGB(140, 214, 222)
local FOAM = Color3.fromRGB(236, 250, 252)
local GLASS = Enum.Material.Glass
local PLAIN = Enum.Material.SmoothPlastic
local DEPTH = 5 -- columns reach this far under the sea line (no bottom edge in view)
local TINY = V3(0.05, 0.05, 0.05)

-- a segment from (u0, y0) to (u1, y1) in a slice at x (u = forward = -Z), `thick` across, `w` wide
local function segCF(x, u0, y0, u1, y1)
	local du, dy = u1 - u0, y1 - y0
	local len = math.sqrt(du * du + dy * dy)
	return CFrame.new(x, (y0 + y1) / 2, -(u0 + u1) / 2) * CFrame.Angles(math.atan2(dy, du), 0, 0), len
end

function Sea.Wave(folder, o)
	local m = Instance.new("Model")
	m.Name = "CutWaveWall"
	m.Parent = folder
	local L = o.length or 80
	local H = o.height or 20
	local n = math.max(3, math.floor(L / (o.step or 5)))
	local BACK, FACE, LIP = 5, 3, 7
	local sw = L / n + 0.2
	local slices = {}
	for i = 1, n do
		local s = { x = -L / 2 + (i - 0.5) * L / n, cols = {}, skins = {}, faces = {}, fskins = {}, lip = {} }
		for k = 1, BACK do
			s.cols[k] = newPart(m, DEEP:Lerp(MID, k / BACK), PLAIN, 0)
			s.skins[k] = newPart(m, MID:Lerp(LIGHT, k / BACK), GLASS, 0.1)
			s.skins[k].Reflectance = 0.08
		end
		s.crest = newPart(m, MID, PLAIN, 0)
		for k = 1, FACE do
			s.faces[k] = newPart(m, DEEP:Lerp(MID, 0.6), PLAIN, 0)
			s.fskins[k] = newPart(m, LIGHT, GLASS, 0.15)
		end
		for k = 1, LIP do
			s.lip[k] = newPart(m, LIGHT:Lerp(CREST, k / LIP), GLASS, 0.06 + 0.1 * k / LIP)
		end
		s.foamTip = newPart(m, FOAM, PLAIN, 0)
		s.foamCap = newPart(m, FOAM, PLAIN, 0.2)
		-- whitewater: the collapsed wave rolling on as a low churning mass of foam
		s.surge = newPart(m, FOAM, PLAIN, 0.05)
		s.surge2 = newPart(m, FOAM:Lerp(LIGHT, 0.45), PLAIN, 0.25)
		if i % 2 == 1 then
			s.spray = emitter(s.foamTip, {
				Texture = Textures.mist_blob or Textures.px_smoke or Textures.smoke,
				Lifetime = NumberRange.new(0.6, 1.3),
				Speed = NumberRange.new(4, 11),
				SpreadAngle = Vector2.new(35, 35),
				EmissionDirection = Enum.NormalId.Top,
				Acceleration = V3(0, -9, 0),
				Drag = 1.2,
				Rotation = NumberRange.new(0, 360),
				RotSpeed = NumberRange.new(-60, 60),
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4.5) }),
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.6, 0.6), NumberSequenceKeypoint.new(1, 1) }),
				Color = ColorSequence.new(Color3.fromRGB(240, 252, 255)),
				LightEmission = 0.15,
			})
			s.spray.Enabled = true
			s.spray.Rate = 0
		end
		slices[i] = s
	end

	local parts, cfs = {}, {}
	local function put(p, cf, size)
		table.insert(parts, p)
		table.insert(cfs, cf)
		p.Size = size
	end

	local function update(fq, cf)
		table.clear(parts)
		table.clear(cfs)
		local r, c, b = prog(o.rise, fq), prog(o.curl, fq), prog(o.crash, fq)
		local hs = o.rise and (0.3 + 0.7 * r) or 1
		for i, s in ipairs(slices) do
			local t = (i - 0.5) / n
			local taper = math.sin(math.pi * t) ^ 0.45
			local wob = 0.86 + 0.14 * math.sin(s.x * 0.13 + fq * 0.07)
			-- the break peels from the +X end along the wave
			local peel = o.peel or 0.3
			local ci = clamp01(c * (1 + peel) - (1 - t) * peel)
			local bi = clamp01(b * (1 + peel) - (1 - t) * peel)
			-- the crash in two beats: b1 = the lip THROWS forward and plunges into the sea ahead (full height), b2 = the
			-- wave collapses into a rolling surge of whitewater
			local b1, b2 = clamp01(bi * 2), clamp01(bi * 2 - 1)
			local h = math.max(0.4, H * hs * taper * wob * (1 - 0.62 * b2))
			local x = s.x
			-- back slope: columns + a glossy skin from the trough behind up to the crest
			local backLen = 2.1 * h + 6
			local pu, py = -backLen, 0
			for k = 1, BACK do
				local tt = k / BACK
				local u1, y1 = -backLen + tt * backLen, h * (0.5 - 0.5 * math.cos(math.pi * tt)) ^ 1.15
				local uc, yc = (pu + u1) / 2, math.min(py, y1)
				put(s.cols[k], cf * CFrame.new(x, (yc - DEPTH) / 2, -uc), V3(sw, yc + DEPTH, (u1 - pu) + 0.25))
				local scf, len = segCF(x, pu, py, u1, y1)
				put(s.skins[k], cf * scf, V3(sw, 1.3, len + 0.5))
				pu, py = u1, y1
			end
			put(s.crest, cf * CFrame.new(x, (h - DEPTH) / 2 - 0.4, 0.6), V3(sw, h + DEPTH - 0.8, 2.8))
			-- the lip: an arc from the crest curling forward (and down when it breaks)
			local rl = 0.42 * h * (1 + 0.5 * b1)
			local amax = rad(ci * 155 + b1 * 40 + b2 * 10)
			local cu, cy = b1 * 0.45 * h, h - rl
			local lu, ly = cu, cy + rl
			local tipU, tipY, tipA = lu, ly, 0
			for k = 1, LIP do
				local a = amax * k / LIP
				local u1, y1 = cu + rl * math.sin(a), cy + rl * math.cos(a)
				if amax < 0.02 then
					put(s.lip[k], cf * CFrame.new(x, h, 0), TINY)
				else
					local scf, len = segCF(x, lu, ly, u1, y1)
					local thick = math.max(0.5, rl * (0.8 - 0.55 * k / LIP))
					put(s.lip[k], cf * scf * CFrame.new(0, -thick * 0.35, 0), V3(sw, thick, len + 0.6))
				end
				lu, ly, tipU, tipY, tipA = u1, y1, u1, y1, a
			end
			-- the face under the lip: lower and hollow while it curls (the tube)
			local faceLen = 0.55 * h + 2
			local ftop = h * (0.62 - 0.3 * ci) * (1 - 0.3 * b1)
			pu, py = 0, ftop
			for k = 1, FACE do
				local tt = k / FACE
				local u1, y1 = tt * faceLen, ftop * (1 - tt) ^ 1.3
				local uc, yc = (pu + u1) / 2, math.min(py, y1)
				put(s.faces[k], cf * CFrame.new(x, (yc - DEPTH) / 2, -uc), V3(sw, yc + DEPTH, (u1 - pu) + 0.25))
				local scf, len = segCF(x, pu, py, u1, y1)
				put(s.fskins[k], cf * scf, V3(sw, 1.1, len + 0.4))
				pu, py = u1, y1
			end
			-- foam: a white tip on the lip, a cap streak on the back of the crest
			local foamOn = ci + bi > 0.05
			put(s.foamTip, cf * CFrame.new(x, tipY, -tipU) * CFrame.Angles(-tipA, 0, 0), foamOn and V3(sw * 0.95, 1.0 + bi, 1.8 + 2 * bi) or TINY)
			local cu0, cy0 = -0.22 * backLen, h * (0.5 - 0.5 * math.cos(math.pi * 0.78)) ^ 1.15
			local ccf, clen = segCF(x, cu0, cy0 + 0.55, 0, h + 0.4)
			put(s.foamCap, cf * ccf, V3(sw * 0.9, 0.5, clen))
			if bi > 0.01 then
				local reach = (0.35 + 1.5 * b2) * H * taper
				local sh = (1.5 + 5 * b1) * (1 - 0.35 * b2) * taper
				local roll = math.sin(fq * 0.5 + x * 0.2) * 0.6
				put(s.surge, cf * CFrame.new(x, sh / 2 - 1 + roll * 0.3, -reach / 2), V3(sw + 0.3, sh, reach))
				put(s.surge2, cf * CFrame.new(x, sh * 0.75 + roll, -reach * 0.7) * CFrame.Angles(0.35 * roll, 0, 0), V3(sw * 0.8, sh * 0.6, reach * 0.45))
			else
				put(s.surge, cf * CFrame.new(x, -6, 0), TINY)
				put(s.surge2, cf * CFrame.new(x, -6, 0), TINY)
			end
			if s.spray then
				s.spray.Rate = (o.spray or 1) * (6 + 40 * ci + 140 * bi) * taper
				s.spray.Acceleration = cf:VectorToWorldSpace(V3(0, -9, -6 - 10 * bi))
			end
		end
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	return m, update
end

-- shafts of light from the surface into the deep, each a long faint slab that sways
function Sea.Rays(folder, o)
	local m = Instance.new("Model")
	m.Name = "CutRays"
	m.Parent = folder
	local rnd = Random.new(o.seed or 5)
	local rays = {}
	for _ = 1, o.n or 9 do
		local p = newPart(m, Color3.fromRGB(190, 245, 240), Enum.Material.Neon, 0.9)
		p.Transparency = rnd:NextNumber(0.88, 0.94)
		table.insert(rays, {
			p = p,
			x = rnd:NextNumber(-1, 1) * (o.spread or 26),
			z = rnd:NextNumber(-1, 1) * (o.spread or 26),
			w = rnd:NextNumber(1.2, 3.6),
			len = rnd:NextNumber(30, 46),
			ph = rnd:NextNumber(0, 6.28),
		})
	end
	local parts, cfs = {}, {}
	local function update(fq, cf)
		table.clear(parts)
		table.clear(cfs)
		for _, r in ipairs(rays) do
			local sway = math.sin(fq * 0.05 + r.ph) * 6
			local top = cf * CFrame.new(r.x, 0, r.z)
			local tilt = CFrame.Angles(rad(12 + sway * 0.5), 0, rad(sway))
			r.p.Size = V3(r.w, r.len, 0.2)
			table.insert(parts, r.p)
			table.insert(cfs, top * tilt * CFrame.new(0, -r.len / 2, 0))
		end
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	return m, update
end

-- a wash running up the beach and back: water sheet + foam lip, a beat of rest between washes
function Sea.Surf(folder, o)
	local m = Instance.new("Model")
	m.Name = "CutSurf"
	m.Parent = folder
	local W = o.width or 30
	local reach = o.reach or 9
	local per = o.period or 96
	local sheet = newPart(m, Color3.fromRGB(80, 170, 180), GLASS, 0.35)
	sheet.Reflectance = 0.12
	local wet = newPart(m, Color3.fromRGB(120, 100, 70), Enum.Material.Sand, 0.55) -- dark wet sand the wash leaves
	local foam = {}
	local rnd = Random.new(o.seed or 3)
	for i = 1, 10 do
		foam[i] = { p = newPart(m, FOAM, PLAIN, 0.1), x = -W / 2 + (i - 0.5) * W / 10, j = rnd:NextNumber(-0.8, 0.8) }
	end
	local parts, cfs = {}, {}
	local function update(fq, cf)
		table.clear(parts)
		table.clear(cfs)
		local ph = (fq % per) / per
		-- 0..0.45 runs up (fast then slowing), 0.45..0.9 slides back, 0.9..1 rests
		local k
		if ph < 0.45 then
			k = math.sin(ph / 0.45 * math.pi / 2)
		elseif ph < 0.9 then
			k = 1 - ease((ph - 0.45) / 0.45)
		else
			k = 0
		end
		local front = -reach * k -- the beach is toward -Z
		local len = math.max(0.3, reach * k + 2)
		sheet.Size = V3(W, 0.12, len)
		table.insert(parts, sheet)
		table.insert(cfs, cf * CFrame.new(0, 0.06, front + len / 2))
		local wlen = math.max(0.3, reach + 1)
		wet.Size = V3(W, 0.05, wlen)
		table.insert(parts, wet)
		table.insert(cfs, cf * CFrame.new(0, 0.02, -reach + wlen / 2))
		for _, f in ipairs(foam) do
			local back = ph >= 0.45 and ph < 0.9
			f.p.Size = V3(W / 10 + 0.4, 0.22, back and 0.5 or 1.1)
			f.p.Transparency = k < 0.05 and 1 or (back and 0.45 or 0.1)
			table.insert(parts, f.p)
			table.insert(cfs, cf * CFrame.new(f.x, 0.16, front + f.j * k))
		end
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	return m, update
end

-- foam + spray off a moving ship: a bow wave on both sides and a trail along the hull (parented to ship parts)
function Sea.Wake(ship, o)
	local L = o.length or 46
	local function at(cf, size)
		local p = newPart(ship, FOAM, PLAIN, 1)
		p.CFrame = ship:GetPivot() * cf
		p.Size = size
		return p
	end
	local bow = at(CFrame.new(0, -2.5, -L / 2 - 1), V3(6, 1, 3))
	local sides = at(CFrame.new(0, -2.8, 0), V3(14, 1, L))
	local spray = emitter(bow, {
		Texture = Textures.mist_blob or Textures.px_smoke or Textures.smoke,
		Rate = 40 * (o.power or 1),
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new(6, 14),
		SpreadAngle = Vector2.new(60, 25),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = V3(0, -20, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 3.2) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(Color3.fromRGB(240, 252, 255)),
	})
	local froth = emitter(sides, {
		Texture = Textures.mist_blob or Textures.px_smoke or Textures.smoke,
		Rate = 30 * (o.power or 1),
		Lifetime = NumberRange.new(1.2, 2.2),
		Speed = NumberRange.new(0.5, 2),
		SpreadAngle = Vector2.new(80, 80),
		EmissionDirection = Enum.NormalId.Top,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 3.4) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(Color3.fromRGB(232, 248, 250)),
		Orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
	})
	spray.Enabled = true
	froth.Enabled = true
	return { spray, froth }
end

return Sea
