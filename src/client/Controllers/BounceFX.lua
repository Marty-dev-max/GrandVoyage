-- BounceFX (client, 0.1.366-remake, owner 11 Dec 2026 "Bounce fruit v2"): the rubber moves drawn on the player's REAL
-- limbs through Controllers/LimbRig (no fake arms, no fading box parts), plus the Gear look on every Bounce user:
--   Bounce Pistol  = the right forearm grows to the target, the hand rides out on the wrist joint, a faint wrist Trail
--   Bounce Gatling = both arms in turn while the server holds the flurry (char attribute HoldSkill), one impact a punch
--   Bounce Bazooka = both arms pull back, then the two palms shoot out together (Gear 2: a rush at the enemy first)
--   Bounce Axe     = the right leg stretches up into the sky and slams down along a long thin line (cracks)
--   Bounce Rifle   = the arm twists as it flies (the hand spins round the forearm), a spiral wind drill that pierces
--   Gear 2         = blood-pump pose, pink skin + steam (tint in proportion, colours restored), pink dash afterimage
--   Gear 3         = round balloon torso (EasingStyle.Back); a move used meanwhile takes the air into its limb (giant)
-- Every limb shape has a hard end in LimbRig (death and respawn clear them), the server never resizes the character.
-- Timings follow the server's fxData: strike (the clip's strike frame / speed), travel (Ranged flight), rushT (Gear 2
-- Bazooka), giant + inflate (Gear 3). FruitFX.Play dispatches here (BounceFX.Handlers).
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local B = require(Shared.Config.Bounce)
local Textures = require(Shared.Config.Textures)
local LR = require(script.Parent.LimbRig)
local Voxels = require(script.Parent.Voxels)

local BX = {}
local G = B.Gear3.Giant

local WHITE = Color3.new(1, 1, 1)
local PINK = B.Gear2.Pink
local SOFT_PINK = Color3.fromRGB(255, 200, 215)
local AIR = Color3.fromRGB(235, 248, 255)
local LILAC = Color3.fromRGB(215, 170, 255)
local DUST = Color3.fromRGB(150, 130, 105)

local function V()
	return require(script.Parent.VFX)
end

-- ===== small helpers =====
local function quartOut(k)
	k = math.clamp(k, 0, 1)
	return 1 - (1 - k) ^ 4
end
local function backOut(k)
	k = math.clamp(k, 0, 1)
	local c1 = 1.70158
	return 1 + (c1 + 1) * (k - 1) ^ 3 + c1 * (k - 1) ^ 2
end
-- the rubber reach of one punch, 0..1 (nil = over): shoots out (quart), holds, snaps back with a little wobble
local function reach(t, t0, out, hold, back)
	local u = t - t0
	if u <= 0 then
		return 0
	end
	if u < out then
		return quartOut(u / out)
	end
	u -= out
	if u < hold then
		return 1
	end
	u -= hold
	if u < back then
		local k = u / back
		return math.max(0, (1 - k) ^ 2 + math.sin(k * math.pi * 2) * 0.06 * (1 - k))
	end
	return nil
end
-- 0.1.379 rubber (Config/Bounce Stretch.Rubber): shooting out overshoots a little and settles (a band, not a rod)
local function elasticOut(u)
	u = math.clamp(u, 0, 1)
	return quartOut(u) + B.Stretch.Rubber.Overshoot * math.sin(u * math.pi) * (1 - u * 0.35)
end
-- the wobble left ringing `since` seconds after a catch / a let-go (0..1)
local function wobble(since)
	return since >= 0 and math.exp(-since * B.Stretch.Rubber.WobDecay) or 0
end
local function flat(v)
	v = Vector3.new(v.X, 0, v.Z)
	return v.Magnitude > 0.01 and v.Unit or nil
end
local skillCache = {}
local function skillOf(id)
	if skillCache[id] == nil then
		local Fruits = require(Shared.Config.Fruits)
		local f = Fruits.ById and Fruits.ById.Bounce
		skillCache[id] = false
		for _, s in ipairs(f and f.skills or {}) do
			if s.id == id then
				skillCache[id] = s
			end
		end
	end
	return skillCache[id] or nil
end
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local function groundAt(pos)
	local ignore = {}
	for _, n in ipairs({ "FruitFX", "Monsters", "VFX" }) do
		local f = workspace:FindFirstChild(n)
		if f then
			table.insert(ignore, f)
		end
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		table.insert(ignore, pl.Character)
	end
	rayParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), rayParams)
	return hit and hit.Position or (pos - Vector3.new(0, 2.6, 0))
end
-- the shoulder / hip point in world space and the length of the whole limb
local function rootOf(g)
	return g.upper.CFrame:PointToWorldSpace(g.upperPivot)
end
local function limbLen(g)
	return g.upperLen + g.len + 0.6
end
-- both segments of a limb turn so it points along `dir` (world), by w
local function aimLimb(pose, g, dir, w)
	pose.aims = pose.aims or {}
	table.insert(pose.aims, { part = g.upper.Name, axis = g.upperDir, dir = dir, w = w })
	table.insert(pose.aims, { part = g.lower.Name, axis = g.dir, dir = dir, w = w })
end
local function shake(at, amount, radius)
	local me = Players.LocalPlayer.Character
	local r = me and me:FindFirstChild("HumanoidRootPart")
	if r and (r.Position - at).Magnitude < (radius or 45) then
		pcall(function()
			require(script.Parent.CharAnim).Shake(amount)
		end)
	end
end
local function boing(pos, size)
	Voxels.Pixels(pos, { count = 18 + math.floor(size * 4), colors = { WHITE, PINK, LILAC }, size = 0.35, speed = 10 + size * 2, gravity = 0, life = 0.4, glow = 0.6, spread = 1 })
end

-- a Trail between two attachments on a (moving) part, switched off after `seconds`
local function trail(part, color, width, life, seconds, transp, offA, offB)
	if not (part and part.Parent) then
		return nil
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "GVTrailA"
	a0.Position = offA or Vector3.new(0, width * 0.5, 0)
	local a1 = Instance.new("Attachment")
	a1.Name = "GVTrailB"
	a1.Position = offB or Vector3.new(0, -width * 0.5, 0)
	a0.Parent, a1.Parent = part, part
	local tr = Instance.new("Trail")
	tr.Attachment0, tr.Attachment1 = a0, a1
	tr.Color = typeof(color) == "ColorSequence" and color or ColorSequence.new(color)
	tr.Transparency = NumberSequence.new(transp or 0.55, 1)
	tr.WidthScale = NumberSequence.new(1, 0.15)
	tr.Lifetime = life or 0.16
	tr.LightEmission = 0.6
	tr.LightInfluence = 0
	tr.FaceCamera = true
	tr.MinLength = 0.02
	tr.Parent = part
	task.delay(seconds, function()
		tr.Enabled = false
	end)
	Debris:AddItem(tr, seconds + (life or 0.16) + 0.1)
	Debris:AddItem(a0, seconds + (life or 0.16) + 0.1)
	Debris:AddItem(a1, seconds + (life or 0.16) + 0.1)
	return tr
end
-- a white Beam from the shoulder to the hand (Gear 2 Pistol: the arm is a streak of air)
local function armBeam(g, seconds)
	local a0 = Instance.new("Attachment")
	a0.Name = "GVBeamA"
	a0.Position = g.upperPivot
	a0.Parent = g.upper
	local a1 = Instance.new("Attachment")
	a1.Name = "GVBeamB"
	a1.Parent = g.tip
	local bm = Instance.new("Beam")
	bm.Attachment0, bm.Attachment1 = a0, a1
	bm.Color = ColorSequence.new(WHITE, SOFT_PINK)
	bm.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 0.5) })
	bm.Width0, bm.Width1 = 0.9, 1.6
	bm.LightEmission = 1
	bm.LightInfluence = 0
	bm.FaceCamera = true
	bm.Segments = 2
	bm.Texture = Textures.windwisp or ""
	bm.TextureSpeed = 4
	bm.TextureLength = 3
	bm.Parent = g.upper
	task.delay(seconds, function()
		if bm.Parent then
			TweenService:Create(bm, TweenInfo.new(0.1), { Width0 = 0, Width1 = 0 }):Play()
		end
	end)
	for _, x in ipairs({ bm, a0, a1 }) do
		Debris:AddItem(x, seconds + 0.15)
	end
end
-- the giant slam's flat shockwave ring: a torus mesh lying on the ground, growing and fading
local RING_MESH = "rbxassetid://3270017"
local function ringMesh(pos, radius, color, t)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size = Vector3.new(1, 1, 1)
	p.Transparency = 0.15
	p.Color = color or WHITE
	p.Material = Enum.Material.Neon
	p.CFrame = CFrame.new(pos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(math.rad(90), 0, 0)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.FileMesh
	m.MeshId = RING_MESH
	m.Scale = Vector3.new(1, 1, 2)
	m.Parent = p
	p.Parent = workspace:FindFirstChild("FruitFX") or workspace
	t = t or 0.55
	TweenService:Create(m, TweenInfo.new(t, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Scale = Vector3.new(radius, radius, 1) }):Play()
	TweenService:Create(p, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	Debris:AddItem(p, t + 0.05)
end
-- puffs of air out of the mouth (Gear 3 blow, giant inflation)
local function mouthPuff(char, n)
	local head = char:FindFirstChild("Head")
	if head then
		local at = head.Position + head.CFrame.LookVector * 0.8 - Vector3.new(0, 0.2, 0)
		Voxels.Pixels(at, { count = n or 10, colors = { WHITE, AIR, SOFT_PINK }, size = 0.4, speed = 7, gravity = -2, life = 0.45, glow = 0.1, spread = 0.4 })
	end
end
local function giantImpact(at, dir, size)
	local VX = V()
	VX.ImpactSplit(at, dir, WHITE, size)
	VX.Shockwave(at, dir, PINK, size * 1.6)
	local floor = groundAt(at)
	ringMesh(floor, size * 2.2, WHITE, 0.6)
	VX.Ring(floor, size * 1.8, PINK, 0.55)
	VX.Smoke(floor, DUST, 10, size * 0.6)
	Voxels.Blocks(at, { count = 26, colors = { PINK, WHITE, LILAC }, size = { 0.4, 0.9 }, speed = 30, up = 10, neon = true, collide = false, life = 0.7, spread = 2.5 })
	boing(at, 6)
	shake(at, G.Shake, 60)
end
-- the giant limb's inflation phase (G.Charge): smoke from the mouth and the arm, the fist grows on Back easing
local function inflatePuffs(char, tips, charge)
	for i = 0, 3 do
		task.delay(charge * i / 4, function()
			if char.Parent then
				mouthPuff(char, 8)
				for _, tip in ipairs(tips) do
					if tip.Parent then
						Voxels.Pixels(tip.Position, { count = 6, colors = { WHITE, AIR }, size = 0.45, speed = 4, gravity = -4, life = 0.5, glow = 0.1, spread = 0.8 })
					end
				end
			end
		end)
	end
end

-- ===== Bounce Pistol / Bounce Rifle (one right-arm punch; rifle = the spinning drill) =====
local function punch(d, rifle)
	local char = d.char
	local g = typeof(char) == "Instance" and LR.Geo(char, "RightArm")
	if not g then
		return
	end
	local to = d.to or d.from
	local sh0 = rootOf(g)
	local dir = to - sh0
	if dir.Magnitude < 1 then
		return
	end
	local giant, pumped = d.giant == true, d.pumped == true
	local strike = math.max(0.02, d.strike or 0.1)
	local travel = math.max(0.05, d.travel or 0.2)
	local hold = giant and 0.12 or B.Stretch.Hold
	local back = giant and 0.32 or (pumped and 0.09 or B.Stretch.Back)
	local studs = math.clamp(dir.Magnitude - limbLen(g), 0, 95)
	local over = strike + travel + hold + back
	local spinRate = rifle and (pumped and 55 or 40) or 0
	-- trails: the faint wrist line (always); Gear 2 = white Beam + pink wind; Rifle = two helix lines off the spinning hand
	task.delay(math.max(0, strike - 0.04), function()
		if not g.tip.Parent then
			return
		end
		local sec = travel + hold + back * 0.5
		trail(g.tip, B.Stretch.Trail, 0.5, 0.14, sec, 0.65)
		if rifle then
			local r = 0.9 * (giant and 2.2 or 1)
			trail(g.tip, ColorSequence.new(WHITE, AIR), 0.35, 0.3, sec, 0.35, Vector3.new(r, 0.18, 0), Vector3.new(r, -0.18, 0))
			trail(g.tip, ColorSequence.new(pumped and PINK or AIR, WHITE), 0.35, 0.3, sec, 0.35, Vector3.new(-r, 0.18, 0), Vector3.new(-r, -0.18, 0))
		end
		if pumped then
			armBeam(g, travel + hold)
			trail(g.tip, ColorSequence.new(WHITE, PINK), 1.2, 0.22, sec, 0.45)
		end
		if giant then
			trail(g.tip, ColorSequence.new(WHITE, AIR), 4.5, 0.35, sec, 0.4) -- the big wind trail of the giant fist
		end
	end)
	if giant then
		inflatePuffs(char, { g.tip }, math.min(G.Charge, strike))
	end
	LR.Add(char, function(t)
		local k = reach(t, strike, travel, hold, back)
		local pose = {}
		if k == nil then
			if giant and t < over + B.Gear3.Deflate then -- deflating after the smash
				LR.Inflate(pose, g, G.Arm, G.Fist, 1 - (t - over) / B.Gear3.Deflate, 1)
				return pose
			end
			return nil
		end
		-- aim: eases in over the 0.12 s before the strike, eases out with the snap back
		local w = math.clamp((t - (strike - 0.12)) / 0.12, 0, 1)
		if t > strike + travel + hold then
			w *= k
		end
		-- 0.1.404 the rope reach: the whole arm stretches, the elbow droops + bounces, the fist swells
		local live = to - rootOf(g)
		if live.Magnitude > 0.5 then
			LR.Rope(pose, g, rootOf(g) + live.Unit * (studs + limbLen(g)), k, { spin = rifle and (t * spinRate) or nil, thick = rifle and 0.9 or 1, wob = wobble(t - strike - travel), neck = not giant, w = w })
		end
		if giant then
			LR.Inflate(pose, g, G.Arm, G.Fist, backOut(t / math.max(0.05, math.min(G.Charge, strike))), 1)
		end
		return pose
	end, over + 0.6)
	-- the sonic boom (Gear 2) / the drill (Rifle) on the way, the impact at the end (none when it faded in the air)
	if pumped then
		task.delay(strike, function()
			local VX = V()
			VX.Shockwave(sh0 + dir.Unit * 2.5, dir, WHITE, 7)
			VX.Shockwave(sh0 + dir.Unit * 5, dir, SOFT_PINK, 5)
			VX.SpeedLines(sh0, to, WHITE, 10)
		end)
	end
	if rifle then
		local n = math.clamp(math.floor(dir.Magnitude / 5), 3, 12)
		for i = 1, n do
			task.delay(strike + travel * i / n, function()
				local at = sh0:Lerp(to, i / n)
				V().Shockwave(at, dir, i % 2 == 0 and (pumped and PINK or AIR) or WHITE, (giant and 7 or 3.2) + i * 0.15)
			end)
		end
	end
	task.delay(strike + travel, function()
		if d.fade then
			return
		end
		local VX = V()
		if giant then
			giantImpact(to, dir, 9)
		elseif rifle then
			VX.ImpactSplit(to, dir, AIR, 6)
			VX.Shockwave(to, dir, WHITE, 9)
			VX.SpeedLines(to, to + dir.Unit * 14, WHITE, 10) -- it goes through
			boing(to, 3)
		elseif pumped then
			VX.ImpactSplit(to, dir, AIR, 6.5)
			VX.Shockwave(to, dir, PINK, 8)
			boing(to, 3)
		else
			VX.ImpactSplit(to, dir, PINK, 5)
			boing(to, 2)
		end
	end)
end

-- ===== Bounce Gatling (Channeling hold): both real arms in turn while the server holds the flurry =====
local holds = setmetatable({}, { __mode = "k" })
local function gatling(d)
	local char = d.char
	if typeof(char) ~= "Instance" then
		return
	end
	local st = holds[char]
	if st and st.h and st.h.alive() then
		st.to = d.to or st.to
		st.last = os.clock()
		st.pumped = d.pumped == true
		return
	end
	local gR, gL = LR.Geo(char, "RightArm"), LR.Geo(char, "LeftArm")
	if not (gR and gL) then
		return
	end
	local skill = skillOf("F_BounceGatling")
	local every = (d.pumped and skill and skill.pumped and skill.pumped.hold and skill.pumped.hold.fxEvery) or (skill and skill.hold and skill.hold.fxEvery) or 0.3
	st = { to = d.to or d.from, last = os.clock(), pumped = d.pumped == true, giant = d.giant == true, hit = {}, every = every }
	st.start = (d.giant and d.inflate) and d.inflate or 0 -- the giant flurry waits for its fists to blow up
	holds[char] = st
	if st.giant then
		inflatePuffs(char, { gR.tip, gL.tip }, st.start > 0 and st.start or G.Charge)
	end
	local arms = { { g = gR, side = 1, ph = 0 }, { g = gL, side = -1, ph = 0.5 } }
	local trails = {}
	local function dressTrails()
		for _, a in ipairs(arms) do
			table.insert(trails, trail(a.g.tip, ColorSequence.new(WHITE, st.pumped and PINK or WHITE), st.giant and 3 or 0.5, 0.12, 8, st.pumped and 0.45 or 0.65))
		end
	end
	task.delay(st.start, dressTrails)
	local hum = char:FindFirstChildOfClass("Humanoid")
	st.h = LR.Add(char, function(t)
		local live = char:GetAttribute("HoldSkill") == "F_BounceGatling" or os.clock() - st.last < st.every + 0.15
		if hum and hum.Health <= 0 then
			return nil
		end
		if not live then
			st.endT = st.endT or t
		end
		local kEnd = 1
		if st.endT then
			kEnd = 1 - (t - st.endT) / (st.giant and B.Gear3.Deflate + 0.1 or 0.18)
			if kEnd <= 0 then
				for _, tr in ipairs(trails) do
					if tr then
						tr.Enabled = false
					end
				end
				return nil
			end
		end
		local period = st.giant and 0.22 or (st.pumped and 0.085 or 0.13)
		local pose = {}
		for i, a in ipairs(arms) do
			local g = a.g
			if st.giant then
				LR.Inflate(pose, g, G.Arm, G.Fist * 0.8, backOut(t / math.max(0.05, st.start > 0 and st.start or G.Charge)) * kEnd, a.side)
			end
			if t >= st.start then
				local ph = (t - st.start) / period + a.ph
				local cyc = math.floor(ph)
				local f = ph - cyc
				local amt = f < 0.4 and quartOut(f / 0.4) or (1 - (f - 0.4) / 0.6) ^ 2
				local rnd = Random.new(cyc * 7 + i)
				local spread = st.giant and 2.6 or 1.7
				local target = st.to + Vector3.new(rnd:NextNumber(-1, 1), rnd:NextNumber(-0.6, 0.6), rnd:NextNumber(-1, 1)) * spread
				local dv = target - rootOf(g)
				if dv.Magnitude > 0.5 then
					aimLimb(pose, g, dv.Unit, 0.92 * math.min(1, (t - st.start) / 0.08) * kEnd)
					LR.Stretch(pose, g, math.clamp(dv.Magnitude - limbLen(g), 0, 45) * amt * kEnd)
				end
				-- one impact per punch, at its peak
				if f >= 0.4 and st.hit[i] ~= cyc and not st.endT then
					st.hit[i] = cyc
					task.spawn(function()
						local VX = V()
						if st.giant then
							VX.ImpactSplit(target, dv, WHITE, 5.5)
							VX.Shockwave(target, dv, PINK, 7)
							shake(target, 0.18, 45)
						elseif st.pumped then
							-- the light fist: a flash of white air on each blow
							VX.ImpactSplit(target, dv, AIR, 3)
							Voxels.Pixels(target, { count = 8, colors = { WHITE, SOFT_PINK }, size = 0.4, speed = 9, gravity = 0, life = 0.25, glow = 1, spread = 0.6 })
						else
							VX.ImpactSplit(target, dv, PINK, 2.6)
						end
					end)
				end
			end
		end
		return pose
	end, 12)
end

-- ===== Bounce Bazooka: both arms pull back, then the two palms shoot out together =====
local function bazooka(d)
	local char = d.char
	local gR = typeof(char) == "Instance" and LR.Geo(char, "RightArm")
	local gL = gR and LR.Geo(char, "LeftArm")
	if not (gR and gL) then
		return
	end
	local to = d.to or d.from
	local fwd = flat(to - d.from)
	if not fwd then
		return
	end
	local giant, pumped = d.giant == true, d.pumped == true
	local strike = math.max(0.03, d.strike or 0.1)
	local travel = math.max(0.04, d.travel or 0.2)
	local hold, back = giant and 0.14 or 0.12, giant and 0.32 or (pumped and 0.2 or 0.28)
	local over = strike + travel + hold + back
	local side = fwd:Cross(Vector3.yAxis).Unit
	local arms = { { g = gR, s = 1 }, { g = gL, s = -1 } }
	if d.rush and d.rush > 0.5 then
		-- Gear 2: the rush at the enemy (pink afterimages + wind lines along it)
		V().Afterimages(char, (d.rushT or 0.15) + 0.05, 0.025, B.Gear2.Dash.Ghost)
		V().SpeedLines(d.from, d.from + fwd * d.rush, PINK, 12)
	end
	if giant then
		inflatePuffs(char, { gR.tip, gL.tip }, math.min(G.Charge, strike))
	end
	task.delay(math.max(0, strike - 0.03), function()
		for _, a in ipairs(arms) do
			trail(a.g.tip, ColorSequence.new(WHITE, pumped and PINK or WHITE), giant and 4 or 0.7, giant and 0.3 or 0.16, travel + hold, 0.55)
		end
	end)
	LR.Add(char, function(t)
		local pose = {}
		local k = reach(t, strike, travel, hold, back)
		if k == nil then
			if giant and t < over + B.Gear3.Deflate then
				for _, a in ipairs(arms) do
					LR.Inflate(pose, a.g, G.Arm, G.Fist, 1 - (t - over) / B.Gear3.Deflate, a.s)
				end
				return pose
			end
			return nil
		end
		local center = to
		for _, a in ipairs(arms) do
			local g = a.g
			if t < strike then
				-- the pull-back: arms reach behind and down, stretching a little (the rubber winds up)
				local wk = quartOut(t / strike)
				local bdir = (-fwd + side * a.s * 0.35 - Vector3.yAxis * 0.25).Unit
				aimLimb(pose, g, bdir, 0.85 * wk)
				LR.Stretch(pose, g, (giant and 1.5 or 2.6) * wk, { neck = not giant })
			else
				local target = center + side * a.s * (giant and 2.2 or 1.1) + Vector3.new(0, 0.6, 0)
				local dv = target - rootOf(g)
				local w = t > strike + travel + hold and k or 1
				if dv.Magnitude > 0.5 then
					aimLimb(pose, g, dv.Unit, w)
					LR.Stretch(pose, g, math.clamp(dv.Magnitude - limbLen(g), 0, 60) * k, { neck = not giant })
				end
			end
			if giant then
				LR.Inflate(pose, g, G.Arm, G.Fist, backOut(t / math.max(0.05, math.min(G.Charge, strike))), a.s)
			end
		end
		return pose
	end, over + 0.6)
	-- the shove: a dust ring at your feet, then the blast where the palms land
	task.delay(strike, function()
		local r = char:FindFirstChild("HumanoidRootPart")
		local at = r and r.Position or d.from
		V().Ring(groundAt(at), pumped and 9 or 6, WHITE, 0.35)
	end)
	task.delay(strike + travel, function()
		local VX = V()
		local dir = to - d.from
		if giant then
			giantImpact(to, dir, 12)
			return
		end
		VX.Shockwave(to, dir, WHITE, pumped and 18 or 13)
		VX.ImpactSplit(to, dir, pumped and AIR or PINK, pumped and 10 or 8)
		VX.Ring(groundAt(to), pumped and 24 or 16, PINK, 0.5)
		Voxels.Blocks(to, { count = pumped and 24 or 16, colors = { PINK, WHITE, LILAC }, size = { 0.3, 0.7 }, speed = pumped and 30 or 22, up = 8, neon = true, collide = false, life = 0.6, spread = 2 })
		boing(to, pumped and 6 or 4)
		shake(to, pumped and 0.3 or 0.2, 40)
	end)
end

-- ===== Bounce Axe: the right leg goes up into the sky, then slams down along a long thin line =====
local function axe(d)
	local char = d.char
	local g = typeof(char) == "Instance" and LR.Geo(char, "RightLeg")
	if not g then
		return
	end
	local fwd = flat((d.to or d.from) - d.from)
	if not fwd then
		local r = char:FindFirstChild("HumanoidRootPart")
		fwd = r and flat(r.CFrame.LookVector) or Vector3.new(0, 0, -1)
	end
	local giant, pumped = d.giant == true, d.pumped == true
	local skill = skillOf("F_BounceAxe")
	local range = (skill and skill.range or 26) * (giant and G.Range or 1)
	local landDist = math.clamp(((d.to or d.from) - d.from).Magnitude, 8, range)
	local land = groundAt(d.from + fwd * landDist)
	local strike = math.max(0.1, d.strike or 0.62)
	local upEnd, downStart = strike * 0.5, strike * 0.68
	local hold, back = 0.1, giant and 0.35 or 0.25
	local over = strike + hold + back
	local high = math.max(8, range * 0.5)
	task.delay(math.max(0, downStart - 0.05), function()
		if g.tip.Parent then
			local c = pumped and ColorSequence.new(WHITE, PINK) or ColorSequence.new(WHITE)
			trail(g.tip, c, giant and 5 or (pumped and 1.6 or 0.8), pumped and 0.3 or 0.2, strike - downStart + hold, pumped and 0.35 or 0.6)
		end
	end)
	if giant then
		inflatePuffs(char, { g.tip }, G.Charge)
	end
	LR.Add(char, function(t)
		local pose = {}
		local hip = rootOf(g)
		local upDir = (Vector3.yAxis + fwd * 0.18).Unit
		local downV = land - hip
		local downDir = downV.Magnitude > 0.5 and downV.Unit or fwd
		local dirNow, studs, w
		if t < upEnd then
			local k = quartOut(t / upEnd)
			dirNow, studs, w = upDir, high * k, math.min(1, t / 0.12)
		elseif t < downStart then
			dirNow, studs, w = upDir, high + math.sin((t - upEnd) * 30) * 0.25, 1 -- quivers at the top
		elseif t < strike then
			local k = ((t - downStart) / (strike - downStart)) ^ 2 -- accelerating chop
			dirNow = upDir:Lerp(downDir, k)
			dirNow = dirNow.Magnitude > 0.05 and dirNow.Unit or fwd
			studs, w = high + (math.max(0, downV.Magnitude - limbLen(g)) - high) * k, 1
		else
			local k = reach(t, strike, 0.001, hold, back)
			if k == nil then
				if giant and t < over + B.Gear3.Deflate then
					LR.Inflate(pose, g, G.Leg, G.Foot, 1 - (t - over) / B.Gear3.Deflate, 1)
					return pose
				end
				return nil
			end
			dirNow, studs, w = downDir, math.max(0, downV.Magnitude - limbLen(g)) * k, k
		end
		aimLimb(pose, g, dirNow, w)
		LR.Stretch(pose, g, math.max(0, studs), { thick = 0.95 })
		if giant then
			LR.Inflate(pose, g, G.Leg, G.Foot, backOut(t / G.Charge), 1)
		end
		return pose
	end, over + 0.6)
	-- the slam: cracks run along the line from your feet to the heel, dust, a ring where it lands
	task.delay(strike, function()
		local VX = V()
		local start = groundAt(d.from + fwd * 2)
		local n = math.clamp(math.floor((land - start).Magnitude / 3.5), 3, 14)
		for i = 1, n do
			task.delay(i * 0.012, function()
				local at = start:Lerp(land, i / n)
				VX.Crack(at, giant and 3.2 or 1.8)
				Voxels.Blocks(at + Vector3.new(0, 0.4, 0), { count = giant and 4 or 2, colors = { DUST, DUST:Lerp(WHITE, 0.3) }, size = { 0.3, 0.6 }, speed = 10, up = 14, neon = false, collide = false, life = 0.6, spread = 0.8 })
			end)
		end
		if giant then
			giantImpact(land + Vector3.new(0, 1, 0), Vector3.yAxis, 11)
			return
		end
		VX.Ring(land, pumped and 14 or 11, pumped and PINK or WHITE, 0.45)
		VX.Shockwave(land + Vector3.new(0, 0.6, 0), Vector3.yAxis, WHITE, pumped and 12 or 9)
		VX.Smoke(land, DUST, 8, 4)
		boing(land + Vector3.new(0, 1, 0), 3)
		shake(land, pumped and 0.4 or 0.32, 45)
	end)
end

-- ===== Gear entries (the F_GearUp cast) =====
local function gearUp(d)
	local char = d.char
	local r = typeof(char) == "Instance" and char:FindFirstChild("HumanoidRootPart")
	if not r then
		return
	end
	if d.form == "Gear3" then
		-- the thumb blow: puffs of air into the thumb, the torso balloons (watcher, from Gear3Until) on the clip's puff
		for i = 0, 3 do
			task.delay(0.1 + i * 0.09, function()
				if char.Parent then
					local hand = char:FindFirstChild("RightHand")
					mouthPuff(char, 6)
					if hand then
						Voxels.Pixels(hand.Position, { count = 4, colors = { WHITE, AIR }, size = 0.3, speed = 2, gravity = 0, life = 0.3, glow = 0.1, spread = 0.3 })
					end
				end
			end)
		end
		task.delay(0.45, function()
			if r.Parent then
				V().Ring(groundAt(r.Position), 8, SOFT_PINK, 0.4)
				boing(r.Position + Vector3.new(0, 0.5, 0), 4)
			end
		end)
		return
	end
	if d.form then
		return -- Gear 4 / Gear 5 are locked behind quests (no look yet)
	end
	-- Gear 2: the blood pump (0.4 s, clip Bounce_Gear2), then a burst of steam + a pink pulse ring
	for i = 0, 2 do
		task.delay(i * B.Gear2.PumpPose / 3, function()
			if r.Parent then
				V().Ring(groundAt(r.Position), 3 + i * 1.5, PINK, 0.25)
			end
		end)
	end
	task.delay(B.Gear2.PumpPose, function()
		if not r.Parent then
			return
		end
		V().Ring(groundAt(r.Position), 10, PINK, 0.45)
		Voxels.Pixels(r.Position + Vector3.new(0, 1, 0), { count = 46, colors = { B.Gear2.Steam, WHITE, SOFT_PINK }, size = 0.5, speed = 12, gravity = -12, life = 1, glow = 0.2, spread = 2.5 })
	end)
end

-- ===== Gear 2 dash (Q): flicker to 0.8, a pink afterimage stays, a faster warp (Combat.Dash speeds it) =====
-- ===== the grab passive (0.1.368: Controllers/BounceRocket + Slingshot, also other players' grabs) =====
-- both REAL arms reach out to `to` (a Vector3, or a function returning one each frame: a moving enemy) and hold on
-- until release(t). opts: tOut (s to reach), giant (Gear 3: inflated arms + fists), taut (fn -> 0..1: the held launch
-- creaks thinner as it winds), max (s, hard end). Returns { release(t), alive() }.
function BX.ArmsHold(char, to, opts)
	opts = opts or {}
	local h = { releasedAt = nil, back = 0.18 }
	function h.release(t)
		if not h.releasedAt then
			h.releasedAt = os.clock()
			h.back = math.max(0.05, t or 0.18)
		end
	end
	local gR = typeof(char) == "Instance" and LR.Geo(char, "RightArm")
	local gL = gR and LR.Geo(char, "LeftArm")
	if not (gR and gL) then
		function h.alive()
			return false
		end
		return h
	end
	local tOut = math.max(0.04, opts.tOut or B.Stretch.Rubber.GrabOut)
	local giant = opts.giant == true
	local arms = { { g = gR, s = 1 }, { g = gL, s = -1 } }
	local last = typeof(to) == "Vector3" and to or nil
	if giant then
		inflatePuffs(char, { gR.tip, gL.tip }, tOut)
	end
	local layer = LR.Add(char, function(t)
		-- 0.1.379 rubber: shoots out past the hold and settles, rings when it latches, snaps back with a rebound
		local k, wob
		if h.releasedAt then
			local u = (os.clock() - h.releasedAt) / h.back
			if u >= 1 then
				return nil
			end
			k = math.max(0, (1 - u) ^ 2 + math.sin(u * math.pi * 2.5) * 0.14 * (1 - u))
			wob = 1 - u * 0.6
		else
			k = elasticOut(t / tOut)
			wob = wobble(t - tOut)
		end
		local target = to
		if type(to) == "function" then
			local ok, p = pcall(to)
			target = ok and typeof(p) == "Vector3" and p or nil
		end
		target = target or last
		if not target then
			return nil
		end
		last = target
		local r = char:FindFirstChild("HumanoidRootPart")
		local fwd = r and flat(target - r.Position)
		local side = fwd and fwd:Cross(Vector3.yAxis).Unit or Vector3.xAxis
		local taut = opts.taut and math.clamp(opts.taut(), 0, 1) or 0
		local pose = {}
		for _, a in ipairs(arms) do
			local g = a.g
			local aim = target + side * a.s * (giant and 2 or 0.7)
			local dv = aim - rootOf(g)
			if dv.Magnitude > 0.5 then
				-- 0.1.404 the rope reach (upper + lower stretch, the elbow sagging and bouncing, the fist swelling);
				-- taut: the band draws thinner and quivers as the slingshot winds up
				local quiver = taut > 0.95 and math.sin(os.clock() * 70) * 0.04 or 0
				local far = math.min(dv.Magnitude, 140 + limbLen(g))
				LR.Rope(pose, g, rootOf(g) + dv.Unit * far, k, { thick = 1 - 0.2 * taut + quiver, wob = math.max(wob, taut > 0.95 and 0.3 or 0), neck = not giant, w = math.min(1, k * 2.5), sag = taut > 0 and (1 - taut) * math.min(B.Stretch.Rubber.SagMax, dv.Magnitude * B.Stretch.Rubber.Sag) or nil })
			end
			if giant then
				LR.Inflate(pose, g, G.Arm, G.Fist, k, a.s)
			end
		end
		return pose
	end, opts.max or 10)
	function h.alive()
		return layer.alive() and not (h.releasedAt and os.clock() - h.releasedAt > h.back)
	end
	-- a faint wind line off each wrist while the arms fly out
	for _, a in ipairs(arms) do
		trail(a.g.tip, ColorSequence.new(WHITE, giant and SOFT_PINK or WHITE), giant and 2.4 or 0.5, 0.14, tOut + 0.1, 0.6)
	end
	-- 0.1.379: the wrist lines again on the snap back
	local rel = h.release
	function h.release(t)
		if not h.releasedAt then
			for _, a in ipairs(arms) do
				if a.g.tip.Parent then
					trail(a.g.tip, ColorSequence.new(WHITE, giant and SOFT_PINK or WHITE), giant and 2.4 or 0.5, 0.12, math.max(0.05, t or 0.18) + 0.05, 0.6)
				end
			end
		end
		rel(t)
	end
	return h
end

-- 0.1.379 the fists flatten on an impact (Stretch.Squash): both hands squash wide + flat for a beat, then spring back
function BX.FistSquash(char)
	local gR = typeof(char) == "Instance" and LR.Geo(char, "RightArm")
	local gL = gR and LR.Geo(char, "LeftArm")
	if not (gR and gL) then
		return
	end
	local S = B.Stretch.Squash
	LR.Add(char, function(t)
		local u = t / S.Time
		if u >= 1 then
			return nil
		end
		local e = math.sin(u * math.pi) * (1 - u * 0.3)
		local pose = { parts = {} }
		for _, g in ipairs({ gR, gL }) do
			pose.parts[g.tip.Name] = { m = LR.Axis(g.dir, 1 + (S.Flat - 1) * e, 1 + (S.Wide - 1) * e), pivot = g.tipPivot }
		end
		return pose
	end, S.Time + 0.1)
end

-- the grab-slam landing (the Rocket into an enemy; Gear 3 = Gigant Cannonball: the balloon body hits, a wide blast)
function BX.SlamImpact(at, dir, giant, gear2, char)
	dir = flat(dir or Vector3.zAxis) or Vector3.zAxis
	if char then
		BX.FistSquash(char)
	end
	if giant then
		giantImpact(at, dir, 14)
		local floor = groundAt(at)
		ringMesh(floor, B.Rocket.Cannonball.Radius * 1.1, PINK, 0.7)
		return
	end
	local VX = V()
	VX.ImpactSplit(at, dir, gear2 and PINK or WHITE, 8)
	VX.Shockwave(at, dir, gear2 and PINK or WHITE, 12)
	VX.Ring(groundAt(at), 10, PINK, 0.45)
	boing(at, 4)
	shake(at, 0.22, 40)
end

-- airborne on the grab passive in Gear 2: a white trail off the torso + pink afterimages (owner spec)
function BX.Gear2Air(char, seconds)
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart")
	if torso then
		trail(torso, ColorSequence.new(WHITE, SOFT_PINK), 1.6, 0.25, seconds, 0.4, Vector3.new(0, 0.9, 0), Vector3.new(0, -0.9, 0))
	end
	V().Afterimages(char, seconds, 0.04, B.Gear2.Dash.Ghost)
end

function BX.Gear2Dash(char, from, dir)
	if typeof(char) ~= "Instance" then
		return
	end
	local D = B.Gear2.Dash
	V().Afterimages(char, 0.2, 0.03, D.Ghost)
	if typeof(dir) == "Vector3" and dir.Magnitude > 0.1 and typeof(from) == "Vector3" then
		V().SpeedLines(from, from + dir.Unit * 16, PINK, 12)
		Voxels.Pixels(from, { count = 14, colors = { PINK, WHITE }, size = 0.4, speed = 8, gravity = -3, life = 0.4, glow = 0.4, spread = 1 })
	end
	local body = char:FindFirstChild(B.Rig.Body)
	if not body then
		return
	end
	local blocks, was = {}, {}
	for _, b in ipairs(body:GetChildren()) do
		if b:IsA("BasePart") then
			table.insert(blocks, b)
			was[b] = b.LocalTransparencyModifier -- (some blocks are hidden by other systems: give back their own value)
		end
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local done = os.clock() - t0 >= D.FadeTime or not char.Parent
		for _, b in ipairs(blocks) do
			if b.Parent then
				b.LocalTransparencyModifier = done and (was[b] or 0) or math.max(was[b] or 0, D.Fade)
			end
		end
		if done then
			conn:Disconnect()
		end
	end)
end

-- ===== the Gear look on every Bounce user (Gear 2 pink + steam, Gear 3 balloon torso) =====
local looks = setmetatable({}, { __mode = "k" })
local function steamOn(part, rate)
	local e = Instance.new("ParticleEmitter")
	e.Name = "GVGear2Steam"
	e.Texture = Textures.smoke or Textures.px_smoke or ""
	e.Color = ColorSequence.new(B.Gear2.Steam, SOFT_PINK)
	e.LightEmission, e.LightInfluence = 0.25, 0.6
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.8) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.6, 1)
	e.Speed = NumberRange.new(1, 2.5)
	e.SpreadAngle = Vector2.new(35, 35)
	e.Acceleration = Vector3.new(0, 5, 0)
	e.Drag = 1.5
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Rotation = NumberRange.new(0, 360)
	e.Rate = rate
	e.Parent = part
	return e
end
local function gear2Look(pl, char, st)
	st.g2 = LR.Add(char, function(t)
		local on = B.Gear2On(pl)
		if on then
			st.g2off = nil
		else
			st.g2off = st.g2off or t
		end
		local kin = math.clamp((t - B.Gear2.PumpPose) / 0.3, 0, 1)
		local kout = st.g2off and (1 - (t - st.g2off) / 0.4) or 1
		if kout <= 0 then
			return nil
		end
		local k = kin * kout
		if k > 0.5 and not st.steam then
			st.steam = {}
			for _, n in ipairs({ B.Rig.Torso.upper, B.Rig.Arms.Right.upper, B.Rig.Arms.Left.upper }) do
				local p = char:FindFirstChild(n)
				if p then
					table.insert(st.steam, steamOn(p, n == B.Rig.Torso.upper and 14 or 8))
				end
			end
		end
		return { tint = { color = PINK, skin = B.Gear2.SkinTint * k, cloth = B.Gear2.ClothTint * k } }
	end, 3600)
end
local function steamOff(st)
	for _, e in ipairs(st.steam or {}) do
		e.Enabled = false
		Debris:AddItem(e, 1.2)
	end
	st.steam = nil
end
local function gear3Look(pl, char, st)
	local T = B.Gear3
	local torsoKids = { B.Rig.Torso.head, B.Rig.Arms.Right.upper, B.Rig.Arms.Left.upper }
	local lowerKids = { B.Rig.Legs.Right.upper, B.Rig.Legs.Left.upper }
	local delayIn = 0.35 -- the thumb blow's puff (Bounce_Inflate strike 0.45)
	st.g3 = LR.Add(char, function(t)
		local on = B.Gear3Inflated(pl)
		if on then
			st.g3off = nil
		elseif not st.g3off then
			st.g3off = t
			st.g3k = st.g3k or 0
			task.spawn(mouthPuff, char, 18) -- the air rushes out
		end
		local k
		if st.g3off then
			k = (st.g3k or 0) * (1 - (t - st.g3off) / T.Deflate)
			if k <= 0 then
				return nil
			end
		else
			k = backOut((t - delayIn) / T.Inflate)
			if t < delayIn then
				k = 0
			end
			k = math.max(0, k + math.sin(t * 4.5) * 0.02 * math.min(1, k)) -- a slow breathing wobble
			st.g3k = k
		end
		local pose = {}
		LR.Swell(pose, char, B.Rig.Torso.upper, Vector3.one:Lerp(T.Torso, k), torsoKids, 0.22 * k)
		LR.Swell(pose, char, B.Rig.Torso.lower, Vector3.one:Lerp(T.LowerTorso, k), lowerKids, 0.12 * k)
		return pose
	end, T.Seconds + 5)
end
local function watch()
	for _, pl in ipairs(Players:GetPlayers()) do
		local char = pl.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if char and hum and hum.Health > 0 then
			local st = looks[char]
			if not st then
				st = {}
				looks[char] = st
			end
			if B.Gear2On(pl) and not (st.g2 and st.g2.alive()) then
				st.g2off = nil
				gear2Look(pl, char, st)
			end
			if st.steam and not (st.g2 and st.g2.alive() and B.Gear2On(pl)) then
				steamOff(st)
			end
			if B.Gear3Inflated(pl) and not (st.g3 and st.g3.alive()) then
				st.g3off, st.g3k = nil, nil
				gear3Look(pl, char, st)
			end
		elseif char and looks[char] then
			steamOff(looks[char])
		end
	end
end

BX.Handlers = {
	F_StretchPistol = function(d)
		punch(d, false)
	end,
	F_BounceRifle = function(d)
		punch(d, true)
	end,
	F_BounceGatling = gatling,
	F_RecoilCannon = bazooka,
	F_BounceAxe = axe,
	F_GearUp = gearUp,
}

local started = false
function BX.Start()
	if started then
		return
	end
	started = true
	LR.Start()
	task.spawn(function()
		while true do
			local ok, err = pcall(watch)
			if not ok and not BX._warned then
				BX._warned = true
				warn("[BounceFX] " .. tostring(err))
			end
			task.wait(0.15)
		end
	end)
end

return BX
