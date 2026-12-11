-- LimbRig (client, 0.1.366-remake, owner 11 Dec 2026: "no fake arm: stretch the player's REAL arm"): cosmetic shapes on
-- the REAL limbs of any character on this client (rubber stretch, Gear 3 balloon torso, giant fist / leg). Every client
-- draws them for everyone from the skill FX / the Gear attributes; the server never resizes the replicated character
-- (hit boxes, Reach.Gap and the replicated parts stay exactly as they are).
--
-- HOW (the only proven way on these rigs, see Controllers/Lean): R15 joints are AnimationConstraints (Avatar Joint
-- Upgrade), so C0 / RigAttachment edits do nothing. A JOINT moves by multiplying an offset (translation and / or
-- rotation, in the joint's own frame) onto `joint.Transform` in RunService.PreSimulation, after the Animator wrote
-- this frame's pose; PreAnimation puts the plain Transform back first, so nothing accumulates and the clips keep
-- playing underneath. The hand rides out along the forearm on the WRIST joint (the shoulder never moves).
-- The VISIBLE body is the VoxelBody blocks welded (WeldConstraint) to the invisible R15 parts. A block of a limb being
-- shaped gets a local Weld (C0 = its weld offset) and its WeldConstraint is switched off on this client only; each
-- frame C0 + Size follow the shape (scaled along the limb from the elbow / knee, or round a centre), and once no shape
-- touches the part they go back to the saved offset and size (the Weld then simply stands in for the WeldConstraint).
-- Nothing replicates: other clients and the server keep the untouched character.
--
-- Safety (owner: "no stuck arms, also on death or interrupt"): every shape has a hard end time; death, a respawn and
-- LimbRig.Clear(char) end them at once and the next frame puts every block back to its saved size and offset.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BounceCfg = require(ReplicatedStorage.Shared.Config.Bounce)

local LR = {}
local RIG = BounceCfg.Rig

-- char -> { joints = { [childName] = jointState }, blocks = { [part] = { block entries } }, layers = { ... },
--           shaped = { [part] = true }, geo = { [limb] = geometry }, dead = bool }
local states = {}

-- ===== 3x3 linear maps (3 column Vector3s): the shape of a part's blocks round its pivot =====
local I3 = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
local function mApply(m, v)
	return m[1] * v.X + m[2] * v.Y + m[3] * v.Z
end
local function mMul(a, b) -- a after b
	return { mApply(a, b[1]), mApply(a, b[2]), mApply(a, b[3]) }
end
-- `along` x along the unit axis, `side` x across it
local function mAxis(axis, along, side)
	local d = along - side
	return {
		Vector3.xAxis * side + axis * (d * axis.X),
		Vector3.yAxis * side + axis * (d * axis.Y),
		Vector3.zAxis * side + axis * (d * axis.Z),
	}
end
local function mScale(v)
	return { Vector3.xAxis * v.X, Vector3.yAxis * v.Y, Vector3.zAxis * v.Z }
end
LR.Axis, LR.Scale = mAxis, mScale

-- ===== joints =====
-- the joint whose child (Part1) is `child`, either kind; returns state { joint, kind, c0, c1 }
local function findJoint(char, child)
	for _, d in ipairs(child:GetChildren()) do
		if d:IsA("Motor6D") and d.Part1 == child then
			return { joint = d, kind = "motor" }
		end
	end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("AnimationConstraint") then
			local a1 = d.Attachment1
			if a1 and a1.Parent == child and d.Attachment0 then
				return { joint = d, kind = "constraint" }
			end
		elseif d:IsA("Motor6D") and d.Part1 == child then
			return { joint = d, kind = "motor" }
		end
	end
	return nil
end
-- the joint frame in Part0 space (c0) and in Part1 space (c1), and Part0
local function frames(js)
	local j = js.joint
	if js.kind == "motor" then
		return j.C0, j.C1, j.Part0
	end
	local a0, a1 = j.Attachment0, j.Attachment1
	return a0 and a0.CFrame or CFrame.identity, a1 and a1.CFrame or CFrame.identity, a0 and a0.Parent
end
local function jointOf(s, childName)
	local js = s.joints[childName]
	if js and js.joint and js.joint.Parent then
		return js
	end
	local child = s.char:FindFirstChild(childName)
	if not child then
		return nil
	end
	js = findJoint(s.char, child)
	s.joints[childName] = js or false
	return js or nil
end

-- ===== limb geometry (lower-part space): where the elbow / knee and the wrist / ankle joints sit =====
local LIMBS = {
	RightArm = { RIG.Arms.Right.upper, RIG.Arms.Right.lower, RIG.Arms.Right.hand },
	LeftArm = { RIG.Arms.Left.upper, RIG.Arms.Left.lower, RIG.Arms.Left.hand },
	RightLeg = { RIG.Legs.Right.upper, RIG.Legs.Right.lower, RIG.Legs.Right.foot },
	LeftLeg = { RIG.Legs.Left.upper, RIG.Legs.Left.lower, RIG.Legs.Left.foot },
}
LR.Limbs = LIMBS
local function getState(char)
	if typeof(char) ~= "Instance" or not char.Parent then
		return nil
	end
	local s = states[char]
	if not s then
		s = { char = char, joints = {}, blocks = {}, layers = {}, shaped = {}, geo = {}, tints = nil }
		states[char] = s
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Died:Connect(function()
				LR.Clear(char)
			end)
		end
	end
	return s
end

-- { upper, lower, tip = parts; mid = the lower part's joint (elbow / knee) point and tipAt = the wrist / ankle point,
--   both in lower space; dir = unit mid -> tipAt; len; tipPivot = the wrist / ankle point in tip space; upperAt = the
--   shoulder / hip point in the parent's (torso's) space; upperDir = shoulder -> elbow in upper space; upperLen }
function LR.Geo(char, limb)
	local s = getState(char)
	local names = LIMBS[limb]
	if not s or not names then
		return nil
	end
	local g = s.geo[limb]
	if g and g.lower.Parent then
		return g
	end
	local upper, lower, tip = char:FindFirstChild(names[1]), char:FindFirstChild(names[2]), char:FindFirstChild(names[3])
	local jU, jL, jT = upper and jointOf(s, names[1]), lower and jointOf(s, names[2]), tip and jointOf(s, names[3])
	if not (jU and jL and jT) then
		return nil
	end
	local u0, u1 = frames(jU)
	local l0, l1 = frames(jL)
	local t0, t1 = frames(jT)
	local mid, tipAt = l1.Position, t0.Position
	local dir = tipAt - mid
	if dir.Magnitude < 0.05 then
		dir = Vector3.new(0, -lower.Size.Y, 0)
	end
	local up = l0.Position - u1.Position -- shoulder -> elbow in upper space
	g = { upper = upper, lower = lower, tip = tip, names = names, mid = mid, tipAt = tipAt, dir = dir.Unit, len = dir.Magnitude,
		tipPivot = t1.Position, shoulderAt = u0.Position, upperPivot = u1.Position, upperDir = up.Magnitude > 0.05 and up.Unit or Vector3.new(0, -1, 0),
		upperLen = up.Magnitude, width = math.max(lower.Size.X, lower.Size.Z) }
	s.geo[limb] = g
	return g
end

-- ===== voxel blocks of a part =====
local function blocksOf(s, part)
	local list = s.blocks[part]
	if list then
		return list
	end
	list = {}
	local body = s.char:FindFirstChild(RIG.Body)
	if body then
		for _, b in ipairs(body:GetChildren()) do
			if b:IsA("BasePart") then
				local wc = b:FindFirstChildOfClass("WeldConstraint")
				local own = b:FindFirstChild("GVLimbWeld")
				if (own and own.Part0 == part) or (wc and (wc.Part0 == part or wc.Part1 == part)) then
					table.insert(list, { b = b, wc = wc, weld = own, rel = own and own.C0 or part.CFrame:ToObjectSpace(b.CFrame), size = own and b:GetAttribute("GVSize0") or b.Size })
				end
			end
		end
	end
	s.blocks[part] = list
	return list
end
-- the near end of a part's VISIBLE blocks along `axis` (part space): the lowest rel . axis minus the half extent.
-- The hidden R15 part is not the block: on VoxelChar the forearm block hangs 1.3 studs off its part centre (0.1.415).
local function blockTop(part, axis, fallback)
	local s = getState(part.Parent)
	local top
	for _, e in ipairs(s and blocksOf(s, part) or {}) do
		local r, sz = e.rel, e.size
		if typeof(sz) == "Vector3" then
			local ext = math.abs(r.RightVector:Dot(axis)) * sz.X + math.abs(r.UpVector:Dot(axis)) * sz.Y + math.abs(r.LookVector:Dot(axis)) * sz.Z
			local t = r.Position:Dot(axis) - ext / 2
			top = top and math.min(top, t) or t
		end
	end
	return top or fallback
end
-- take a block over with our own Weld (same offset), so its offset and size can follow the shape
local function adopt(part, e)
	if e.weld and e.weld.Parent then
		return true
	end
	if not e.b.Parent then
		return false
	end
	local w = Instance.new("Weld")
	w.Name = "GVLimbWeld"
	w.Part0 = part
	w.Part1 = e.b
	w.C0 = e.rel
	w.Parent = e.b
	e.b:SetAttribute("GVSize0", e.size) -- (a later blocksOf finds the saved size, not a shaped one)
	if e.wc then
		e.wc.Enabled = false -- this client only (the server's copy is untouched)
	end
	e.weld = w
	return true
end

-- ===== layers =====
-- LimbRig.Add(char, fn, maxSeconds) -> handle { stop(), alive() }. fn(t, char) returns a pose (or nil = finished):
--   joints = { [childPartName] = { pos = Vector3 (parent-part space), rot = CFrame (rotation, parent-part space) } }
--   parts  = { [partName] = { m = 3x3 map (LimbRig.Axis / LimbRig.Scale), pivot = Vector3 (part space),
--                             spin = radians round `axis` through the pivot, axis = Vector3 } }
--   aim    = { part = partName, axis = Vector3 (that part's space), dir = world Vector3, w = 0..1 }: turns that part's
--            joint so `axis` points along `dir` (the stretched forearm lines up with the target); aims = a list of them
--   tint   = { color = Color3, skin = 0..1, cloth = 0..1 } (skin = blocks the colour of the hand)
function LR.Add(char, fn, maxSeconds)
	local s = getState(char)
	local h = { done = false }
	if not s then
		h.done = true
	else
		local layer = { fn = fn, t0 = os.clock(), untilT = os.clock() + (maxSeconds or 5), h = h }
		table.insert(s.layers, layer)
	end
	function h.stop()
		h.done = true
	end
	function h.alive()
		return not h.done
	end
	return h
end

-- end every shape on a character now (death, respawn, a Gear ending); the next frame restores the blocks
function LR.Clear(char)
	local s = states[char]
	if s then
		for _, l in ipairs(s.layers) do
			l.h.done = true
		end
		s.layers = {}
	end
end
function LR.Busy(char)
	local s = states[char]
	return s ~= nil and #s.layers > 0
end

-- the rotation turning unit a onto unit b, by w
local function fromTo(a, b, w)
	local c = a:Cross(b)
	local dot = math.clamp(a:Dot(b), -1, 1)
	if c.Magnitude < 1e-5 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(c.Unit, math.acos(dot) * w)
end

local function skinColor(s)
	local hand = s.char:FindFirstChild(RIG.Arms.Right.hand)
	for _, e in ipairs(hand and blocksOf(s, hand) or {}) do
		return e.b:GetAttribute("GVColor0") or e.b.Color
	end
	return nil
end
local function colorDist(a, b)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
end

local function applyTint(s, tint)
	local body = s.char:FindFirstChild(RIG.Body)
	if not body then
		return
	end
	if not tint then
		if s.tinted then
			for b, c in pairs(s.tinted) do
				if b.Parent then
					b.Color = c
				end
			end
			s.tinted = nil
		end
		return
	end
	if not s.tinted then
		s.tinted = {}
		s.skin = skinColor(s)
	end
	for _, b in ipairs(body:GetChildren()) do
		if b:IsA("BasePart") then
			local c0 = s.tinted[b]
			if not c0 then
				c0 = b:GetAttribute("GVColor0") or b.Color -- (a rubber-skinned block keeps its own colour saved there)
				s.tinted[b] = c0
				b:SetAttribute("GVColor0", c0)
			end
			local isSkin = s.skin and colorDist(c0, s.skin) < 0.12
			b.Color = c0:Lerp(tint.color, isSkin and (tint.skin or 0.4) or (tint.cloth or 0.1))
		end
	end
end

-- ===== the frame =====
local function step(s, now)
	local char = s.char
	-- 1) this frame's pose from every live layer
	local joints, parts, aims, tint = {}, {}, {}, nil
	for i = #s.layers, 1, -1 do
		local l = s.layers[i]
		local pose = nil
		if not l.h.done and now <= l.untilT then
			local ok, res = pcall(l.fn, now - l.t0, char)
			if ok then
				pose = res
			elseif not LR._warned then
				LR._warned = true
				warn("[LimbRig] " .. tostring(res))
			end
		end
		if not pose then
			l.h.done = true
			table.remove(s.layers, i)
		else
			for name, j in pairs(pose.joints or {}) do
				local cur = joints[name]
				if cur then
					cur.pos = cur.pos + (j.pos or Vector3.zero)
					cur.rot = (j.rot or CFrame.identity) * cur.rot
				else
					joints[name] = { pos = j.pos or Vector3.zero, rot = j.rot or CFrame.identity }
				end
			end
			for name, p in pairs(pose.parts or {}) do
				local cur = parts[name]
				if cur then
					cur.m = mMul(p.m or I3, cur.m)
					cur.spin = cur.spin + (p.spin or 0)
					cur.axis = cur.axis or p.axis
					cur.skin = math.max(cur.skin or 0, p.skin or 0)
				else
					parts[name] = { m = p.m or I3, pivot = p.pivot or Vector3.zero, spin = p.spin or 0, axis = p.axis, round = p.round, skin = p.skin }
				end
			end
			if pose.aim then
				aims[pose.aim.part] = pose.aim
			end
			for _, a in ipairs(pose.aims or {}) do
				aims[a.part] = a
			end
			tint = pose.tint or tint
		end
	end
	-- 2) joints: an offset in the joint's own frame on top of the Animator's Transform (restored in PreAnimation), then
	-- an aim turns the child so `axis` (child space) points along aim.dir (joint frame J = Part0 x c0, Part0 as of the
	-- last frame: fine for an eased turn; the child in J = out x c1^-1)
	for name in pairs(aims) do
		joints[name] = joints[name] or { pos = Vector3.zero, rot = CFrame.identity }
	end
	for name, j in pairs(joints) do
		local js = jointOf(s, name)
		if js and (js.kind ~= "constraint" or js.joint.Enabled) then
			local c0, c1, p0 = frames(js)
			local r0 = c0.Rotation
			local base = js.joint.Transform
			local off = CFrame.new(r0:VectorToObjectSpace(j.pos)) * (r0:Inverse() * j.rot * r0)
			local out = off * base
			local a = aims[name]
			if a and p0 and typeof(a.dir) == "Vector3" then
				local J = p0.CFrame * c0
				local have = (out * c1:Inverse()).Rotation * a.axis
				local want = J.Rotation:VectorToObjectSpace(a.dir)
				if want.Magnitude > 0.01 and have.Magnitude > 0.01 then
					local rot = fromTo(have.Unit, want.Unit, math.clamp(a.w or 1, 0, 1))
					out = CFrame.new(out.Position) * rot * out.Rotation
				end
			end
			js.base, js.out = base, out
			js.joint.Transform = out
			js.applied = true
		end
	end
	-- 3) blocks: shaped parts follow their map; parts no longer shaped go back to their saved offset + size (once)
	for name, p in pairs(parts) do
		local part = char:FindFirstChild(name)
		if part then
			s.shaped[part] = true
			local R = (p.spin ~= 0 and p.axis) and CFrame.fromAxisAngle(p.axis, p.spin) or nil
			for _, e in ipairs(blocksOf(s, part)) do
				if adopt(part, e) then
					local rp = e.rel.Position - p.pivot
					local np = p.pivot + mApply(p.m, rp)
					local rot = e.rel.Rotation
					if R then
						np = p.pivot + R:VectorToWorldSpace(np - p.pivot)
						rot = R * rot
					end
					-- round = a barrel bulge (the Gear 3 balloon): blocks near the part's middle height go further out
					-- across (X / Z) than the top and bottom rows, so a scaled box reads as a round belly
					local f = 1
					if p.round and p.round ~= 0 then
						local hy = math.max(0.1, part.Size.Y * 0.5)
						f = 1 + p.round * math.max(0, 1 - (rp.Y / hy) ^ 2)
						local off = np - p.pivot
						np = p.pivot + Vector3.new(off.X * f, off.Y, off.Z * f)
					end
					e.weld.C0 = CFrame.new(np) * rot
					-- size along each of the block's own axes = how far the map stretches that direction
					local rx = mApply(p.m, e.rel.RightVector).Magnitude
					local ry = mApply(p.m, e.rel.UpVector).Magnitude
					local rz = mApply(p.m, -e.rel.LookVector).Magnitude
					e.b.Size = Vector3.new(e.size.X * rx * f, e.size.Y * ry, e.size.Z * rz * f)
				end
			end
		end
	end
	for part in pairs(s.shaped) do
		if not parts[part.Name] then
			s.shaped[part] = nil
			for _, e in ipairs(s.blocks[part] or {}) do
				if e.weld and e.weld.Parent and e.b.Parent then
					e.weld.C0 = e.rel
					e.b.Size = e.size
					if e.skinned then -- 0.1.379: its own colour back (a Gear tint repaints it anyway)
						e.skinned = false
						if not tint then
							e.b.Color = e.color0
						end
					end
				end
			end
		end
	end
	applyTint(s, tint)
	-- 0.1.379 rubber: a stretched part's blocks take on the hand (skin) colour by p.skin, over any Gear tint
	local skinC
	for name, p in pairs(parts) do
		local part = char:FindFirstChild(name)
		for _, e in ipairs(part and s.blocks[part] or {}) do
			if e.b.Parent then
				if not e.color0 then
					e.color0 = e.b:GetAttribute("GVColor0") or e.b.Color
					e.b:SetAttribute("GVColor0", e.color0)
				end
				if (p.skin or 0) > 0 then
					skinC = skinC or s.skin or skinColor(s)
					if skinC then
						e.b.Color = (tint and e.b.Color or e.color0):Lerp(skinC, p.skin)
						e.skinned = true
					end
				elseif e.skinned then
					e.skinned = false
					if not tint then
						e.b.Color = e.color0
					end
				end
			end
		end
	end
end

function LR.Start()
	-- before the Animator: our joint offsets come off again (a joint no clip writes this frame keeps its own pose)
	RunService.PreAnimation:Connect(function()
		for char, s in pairs(states) do
			for _, js in pairs(s.joints) do
				if js and js.applied then
					js.applied = false
					if js.joint.Parent and js.out and js.joint.Transform == js.out then
						js.joint.Transform = js.base
					end
				end
			end
			if not char.Parent then
				states[char] = nil
			end
		end
	end)
	-- after the Animator wrote this frame's pose: shape on top of it
	RunService.PreSimulation:Connect(function()
		local now = os.clock()
		for char, s in pairs(states) do
			if char.Parent and (#s.layers > 0 or next(s.shaped) or s.tinted) then
				-- a rebuilt VoxelBody (outfit change, respawn): forget the old blocks
				local body = char:FindFirstChild(RIG.Body)
				if body ~= s.body then
					s.body = body
					s.blocks, s.shaped, s.tinted = {}, {}, nil
				end
				local ok, err = pcall(step, s, now)
				if not ok and not LR._warned then
					LR._warned = true
					warn("[LimbRig] " .. tostring(err))
				end
			end
		end
	end)
end

-- ===== pose helpers (FruitFX builds every Bounce shape from these) =====
-- the rubber stretch of a limb by `studs` (forearm / shin grows from the elbow / knee, the hand / foot rides out on the
-- wrist / ankle joint). opts.thick = thickness x, opts.spin = radians round the limb (Rifle), into `pose`.
-- 0.1.379 rubber look (Config/Bounce Stretch.Rubber): the forearm necks down as it lengthens, the skin shows through,
-- and opts.wob (0..1, the caller's wobble envelope) ripples its thickness and sways the hand sideways; opts.neck = false
-- keeps the full thickness (Gear 3 giant arms).
function LR.Stretch(pose, g, studs, opts)
	opts = opts or {}
	pose.joints = pose.joints or {}
	pose.parts = pose.parts or {}
	studs = math.max(0, studs)
	local RB = BounceCfg.Stretch.Rubber
	local k = (g.len + studs) / math.max(0.1, g.len)
	-- 0.1.414/415: scale from the forearm block's TOP end, not the elbow point (which sits inside the block: the bit above it
	-- grew backward by the same factor and stuck out behind the arm); k still puts the wrist exactly `studs` further out
	local topAlong = blockTop(g.lower, g.dir, g.mid:Dot(g.dir))
	local span = math.max(0.1, g.tipAt:Dot(g.dir) - topAlong)
	k = (span + studs) / span
	local neck = opts.neck == false and 1 or math.max(RB.MinThick, (1 / k) ^ RB.Neck) -- (Gear 3 giant arms stay fat)
	local wob = math.clamp(opts.wob or 0, 0, 1)
	local ph = os.clock() * RB.WobHz * 2 * math.pi
	local thick = (opts.thick or 1) * neck * (1 + wob * RB.WobThick * math.sin(ph))
	local skin = RB.Skin * math.clamp((studs - RB.SkinFrom) / math.max(0.1, RB.SkinFull - RB.SkinFrom), 0, 1)
	pose.parts[g.lower.Name] = { m = mAxis(g.dir, k, thick), pivot = g.dir * topAlong + (g.mid - g.dir * g.mid:Dot(g.dir)), spin = opts.spin, axis = g.dir, skin = skin > 0 and skin or nil }
	-- the wrist point (mid + dir x len) moves to mid + dir x len x k: exactly `studs` out along the forearm
	local j = pose.joints[g.tip.Name] or {}
	j.pos = (j.pos or Vector3.zero) + g.dir * studs
	if wob > 0 and studs > 0.5 then
		local side = g.dir:Cross(Vector3.zAxis)
		if side.Magnitude < 0.1 then
			side = g.dir:Cross(Vector3.xAxis)
		end
		j.pos += side.Unit * (wob * RB.WobSway * math.min(1, studs / 6) * math.sin(ph + 1.3))
	end
	if opts.spin and opts.spin ~= 0 then
		j.rot = CFrame.fromAxisAngle(g.dir, opts.spin) * (j.rot or CFrame.identity)
	end
	pose.joints[g.tip.Name] = j
	return pose
end
-- 0.1.405 the ROPE reach (owner: "the rubber arm looks small, rushed, not elastic", target = the 0.1.224 rubber arms): the
-- whole limb, upper AND lower, stretches from the shoulder to the world point `target` (k = 0..1 of the way past its
-- natural length); the elbow sits at the middle and SAGS like a rope (opts.sag studs, perpendicular to the reach,
-- downward), opts.wob (0..1) bounces it (the sag swings + the elbow sways sideways) and the fist swells
-- (Stretch.Rubber.Fist). Both segments are aimed through the elbow point, so the arm reads as a drooping band.
-- Into `pose`; returns the hand point it reaches (world).
function LR.Rope(pose, g, target, k, opts)
	opts = opts or {}
	local RB = BounceCfg.Stretch.Rubber
	pose.joints = pose.joints or {}
	pose.parts = pose.parts or {}
	pose.aims = pose.aims or {}
	local S = g.upper.CFrame:PointToWorldSpace(g.upperPivot)
	local D = target - S
	local dist = D.Magnitude
	if dist < 0.3 then
		return S
	end
	local u = D.Unit
	local L0 = g.upperLen + g.len + 0.6
	local R = math.max(0, dist - L0) * math.clamp(k, 0, 1.3) + math.min(dist, L0)
	local P = S + u * R
	-- the sag: downward across the reach, deeper for a longer band (a short punch barely droops)
	local down = Vector3.new(0, -1, 0) - u * (-u.Y)
	down = down.Magnitude > 0.05 and down.Unit or u:Cross(Vector3.xAxis).Unit
	local side = u:Cross(down)
	side = side.Magnitude > 0.05 and side.Unit or Vector3.xAxis
	local stretch = math.max(0, R - L0)
	local wob = math.clamp(opts.wob or 0, 0, 1)
	local ph = os.clock() * RB.WobHz * 2 * math.pi
	local sag = (opts.sag or math.min(RB.SagMax, stretch * RB.Sag)) * (1 + wob * RB.WobSag * math.sin(ph))
	local E = S + u * (R * 0.5) + down * sag + side * (wob * RB.WobSway * math.min(1, stretch / 6) * math.sin(ph + 1.3))
	local thick = (opts.thick or 1) * (opts.neck == false and 1 or math.max(RB.MinThick, (L0 / math.max(L0, R)) ^ RB.Neck))
	local skin = RB.Skin * math.clamp((stretch - RB.SkinFrom) / math.max(0.1, RB.SkinFull - RB.SkinFrom), 0, 1)
	-- upper: shoulder -> elbow, stretched along the part's own long axis (the shoulder point sits off to the side of
	-- the elbow on these rigs, so upperDir is diagonal: scaling along it smeared the sleeve into a wide slab, Studio 12 Dec)
	local ax = g.upperDir
	local aa = Vector3.new(math.abs(ax.X), math.abs(ax.Y), math.abs(ax.Z))
	local uA = (aa.Y >= aa.X and aa.Y >= aa.Z) and Vector3.new(0, math.sign(ax.Y), 0)
		or (aa.X >= aa.Z and Vector3.new(math.sign(ax.X), 0, 0) or Vector3.new(0, 0, math.sign(ax.Z)))
	local su = math.max(0, (E - S).Magnitude - g.upperLen)
	-- scaled from the block's top end (0.1.413: the shoulder point sits inside the block, the bit above it grew backward)
	local uTop = blockTop(g.upper, uA, g.upperPivot:Dot(uA))
	local uSpan = math.max(0.1, (g.upperPivot + g.upperDir * g.upperLen):Dot(uA) - uTop)
	local ku = (uSpan + su) / uSpan
	pose.parts[g.upper.Name] = { m = mAxis(uA, ku, thick), pivot = uA * uTop, skin = skin > 0 and skin or nil }
	local ej = pose.joints[g.lower.Name] or {}
	ej.pos = (ej.pos or Vector3.zero) + uA * su
	pose.joints[g.lower.Name] = ej
	-- lower: elbow -> hand (LR.Stretch does the forearm + wrist; its own neck / wobble off, the rope did them)
	local sl = math.max(0, (P - E).Magnitude - g.len - 0.3)
	LR.Stretch(pose, g, sl, { thick = thick, neck = false, spin = opts.spin })
	local low = pose.parts[g.lower.Name]
	if low and skin > 0 then
		low.skin = math.max(low.skin or 0, skin)
	end
	local w = opts.w or 1
	table.insert(pose.aims, { part = g.upper.Name, axis = uA, dir = (E - S).Unit, w = w })
	table.insert(pose.aims, { part = g.lower.Name, axis = g.dir, dir = (P - E).Magnitude > 0.1 and (P - E).Unit or u, w = w })
	-- the fist swells with the stretch (the big rubber fist of the old arms)
	local fk = math.clamp(stretch / 4, 0, 1)
	if fk > 0 and not opts.noFist then
		local f = 1 + (RB.Fist - 1) * fk
		local tp = pose.parts[g.tip.Name]
		if not tp then
			pose.parts[g.tip.Name] = { m = mScale(Vector3.one * f), pivot = g.tipPivot }
			local tj = pose.joints[g.tip.Name] or {}
			tj.pos = (tj.pos or Vector3.zero) + g.dir * (g.width * 0.5 * (f - 1) * 0.55)
			pose.joints[g.tip.Name] = tj
		end
	end
	return P
end

-- a fat (inflated) limb: upper + lower x `thick` across, the hand / foot x `tip` round the wrist / ankle (pushed out so
-- it never sinks into the forearm), the shoulder / hip pushed out by the extra thickness. k = 0..1 blend.
function LR.Inflate(pose, g, thick, tip, k, side)
	pose.joints = pose.joints or {}
	pose.parts = pose.parts or {}
	local th = 1 + (thick - 1) * k
	local tp = 1 + (tip - 1) * k
	local upper = pose.parts[g.upper.Name]
	if upper then -- (0.1.405: a rope stretch on top keeps its own along)
		upper.m = mMul(upper.m, mAxis(g.upperDir, 1, th))
	else
		pose.parts[g.upper.Name] = { m = mAxis(g.upperDir, 1, th), pivot = g.upperPivot }
	end
	local lower = pose.parts[g.lower.Name]
	local mLow = mAxis(g.dir, 1, th)
	if lower then
		lower.m = mMul(lower.m, mLow) -- (a stretch on top keeps its own along)
	else
		pose.parts[g.lower.Name] = { m = mLow, pivot = g.mid }
	end
	pose.parts[g.tip.Name] = { m = mScale(Vector3.one * tp), pivot = g.tipPivot }
	local tipJ = pose.joints[g.tip.Name] or {}
	tipJ.pos = (tipJ.pos or Vector3.zero) + g.dir * (g.width * 0.5 * (tp - 1) * 0.55)
	pose.joints[g.tip.Name] = tipJ
	-- the shoulder / hip slides out by the extra half thickness (side = +1 right, -1 left)
	local upJ = pose.joints[g.upper.Name] or {}
	upJ.pos = (upJ.pos or Vector3.zero) + Vector3.new((side or 1) * g.width * 0.5 * (th - 1), 0, 0)
	pose.joints[g.upper.Name] = upJ
	return pose
end

-- where the joint of `childName` sits in its parent part's space (nil = no such joint)
function LR.JointPos(char, childName)
	local s = getState(char)
	local js = s and jointOf(s, childName)
	if not js then
		return nil
	end
	local c0 = frames(js)
	return c0.Position
end
-- a part blown up by `scale` (part space, round its centre) with its child joints pushed out to match (the head, arms
-- and legs ride on the swollen surface instead of sinking in): children = child part names. Into `pose`.
function LR.Swell(pose, char, partName, scale, children, round)
	pose.joints = pose.joints or {}
	pose.parts = pose.parts or {}
	pose.parts[partName] = { m = mScale(scale), pivot = Vector3.zero, round = round }
	local part = char:FindFirstChild(partName)
	for _, child in ipairs(children) do
		local at = LR.JointPos(char, child)
		if at then
			local j = pose.joints[child] or {}
			-- the joint rides on the swollen (and bulged) surface
			local f = 1
			if round and part then
				f = 1 + round * math.max(0, 1 - (at.Y / math.max(0.1, part.Size.Y * 0.5)) ^ 2)
			end
			local s = Vector3.new(scale.X * f, scale.Y, scale.Z * f)
			j.pos = (j.pos or Vector3.zero) + at * (s - Vector3.one)
			pose.joints[child] = j
		end
	end
	return pose
end

-- Dev / tests: how many characters have live shapes, and the block count of the shaped parts
function LR.Debug()
	local n, blocks = 0, 0
	for _, s in pairs(states) do
		if #s.layers > 0 then
			n += 1
		end
		for part in pairs(s.shaped) do
			blocks += #(s.blocks[part] or {})
		end
	end
	return n, blocks
end

return LR
