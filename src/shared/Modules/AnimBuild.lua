-- AnimBuild: turns a clip from Config/AnimClips into a KeyframeSequence.
-- Pure: the caller passes `env` = { Instance = ..., CFrame = ..., Enum = ... } so the same code runs in Roblox
-- (Shared/Modules/Anim.lua, fallback when a clip has no uploaded id) and in Lune (tools/build_anims.luau).
local AnimBuild = {}

-- Pose tree: every pose sits under the pose of the part its joint hangs from
local R15_PARENT = {
	LowerTorso = "HumanoidRootPart", UpperTorso = "LowerTorso", Head = "UpperTorso",
	RightUpperArm = "UpperTorso", RightLowerArm = "RightUpperArm", RightHand = "RightLowerArm",
	LeftUpperArm = "UpperTorso", LeftLowerArm = "LeftUpperArm", LeftHand = "LeftLowerArm",
	RightUpperLeg = "LowerTorso", RightLowerLeg = "RightUpperLeg", RightFoot = "RightLowerLeg",
	LeftUpperLeg = "LowerTorso", LeftLowerLeg = "LeftUpperLeg", LeftFoot = "LeftLowerLeg",
}
AnimBuild.R15_PARENT = R15_PARENT

local function parentOf(rig, name)
	if rig == "R15" then
		return R15_PARENT[name]
	end
	return name ~= "HumanoidRootPart" and "HumanoidRootPart" or nil -- monsters: every part hangs off the root
end

-- 0.1.389 (owner: "smoother cutscene animation, it sometimes looks stuck on a frame"): Cubic InOut between every pair
-- of keys brings each part to a dead stop on every key, so a 3-key gesture read as move-stop-move-stop. A smooth clip
-- is resampled into dense Linear keys (every STEP s) along a Hermite curve through its keys: a key in the middle of a
-- movement keeps its speed (Catmull-Rom tangent), a key where a value turns back (an extreme: the pose the clip was
-- drawn for) or a held key (same pose twice) stops there, and the ends ease in / out (a loop wraps around). A key
-- with its own `ease = "Linear"` stays a straight segment. All Cut_* clips are smooth (clip.smooth = false opts out).
local STEP = 1 / 30
local function vecOf(key, animated)
	local out = {}
	for part in pairs(animated) do
		local v = (key.pose or {})[part] or {}
		out[part] = { v[1] or 0, v[2] or 0, v[3] or 0, v[4] or 0, v[5] or 0, v[6] or 0 }
	end
	return out
end
local function sameVec(a, b)
	for part, va in pairs(a) do
		local vb = b[part]
		for c = 1, 6 do
			if math.abs(va[c] - vb[c]) > 1e-4 then
				return false
			end
		end
	end
	return true
end
function AnimBuild.Smooth(clip)
	local keys = clip.keys
	local n = #keys
	if n < 3 then
		return clip
	end
	local animated = {}
	for _, key in ipairs(keys) do
		for part in pairs(key.pose or {}) do
			animated[part] = true
		end
	end
	local P, T = {}, {}
	for i, key in ipairs(keys) do
		P[i], T[i] = vecOf(key, animated), key.t
	end
	local len = T[n]
	local loop = clip.loop == true and sameVec(P[1], P[n])
	-- neighbour i (wraps around for a loop whose first and last keys match)
	local function nb(i)
		if i < 1 then
			return loop and P[n - 1 + i] or nil, loop and (T[n - 1 + i] - len) or nil
		elseif i > n then
			return loop and P[i - n + 1] or nil, loop and (T[i - n + 1] + len) or nil
		end
		return P[i], T[i]
	end
	local tangents = {}
	for i = 1, n do
		local pa, ta = nb(i - 1)
		local pb, tb = nb(i + 1)
		local m = {}
		local held = (pa and sameVec(pa, P[i])) or (pb and sameVec(pb, P[i]))
		for part, v in pairs(P[i]) do
			local mv = { 0, 0, 0, 0, 0, 0 }
			if pa and pb and not held and tb > ta then
				for c = 1, 6 do
					local d0, d1 = v[c] - pa[part][c], pb[part][c] - v[c]
					if d0 * d1 > 0 then -- still going the same way: keep moving through the key
						mv[c] = (pb[part][c] - pa[part][c]) / (tb - ta)
					end
				end
			end
			m[part] = mv
		end
		tangents[i] = m
	end
	local out = {}
	for i = 1, n - 1 do
		local a = keys[i]
		local d = T[i + 1] - T[i]
		local lin = a.ease == "Linear"
		local steps = math.max(1, math.ceil(d / STEP - 1e-6))
		for s = 0, steps - 1 do
			local u = s / steps
			local u2, u3 = u * u, u * u * u
			local h00, h10, h01, h11 = 2 * u3 - 3 * u2 + 1, u3 - 2 * u2 + u, -2 * u3 + 3 * u2, u3 - u2
			local pose = {}
			for part in pairs(animated) do
				local va, vb, ma, mb = P[i][part], P[i + 1][part], tangents[i][part], tangents[i + 1][part]
				local v = {}
				for c = 1, 6 do
					v[c] = lin and (va[c] + (vb[c] - va[c]) * u) or (h00 * va[c] + h10 * d * ma[c] + h01 * vb[c] + h11 * d * mb[c])
				end
				pose[part] = v
			end
			table.insert(out, { t = T[i] + d * u, ease = "Linear", pose = pose })
		end
	end
	table.insert(out, { t = len, ease = "Linear", pose = P[n] })
	local c = table.clone(clip)
	c.keys = out
	return c
end

function AnimBuild.Build(name, clip, env)
	local Instance, CFrame, Enum = env.Instance, env.CFrame, env.Enum
	if clip.smooth == true or (clip.smooth == nil and string.sub(name, 1, 4) == "Cut_") then
		clip = AnimBuild.Smooth(clip)
	end
	local kfs = Instance.new("KeyframeSequence")
	kfs.Name = name
	kfs.Loop = clip.loop == true
	kfs.Priority = Enum.AnimationPriority[clip.priority or "Action"]
	-- every part the clip ever moves gets a pose in every keyframe (missing = back to rest)
	local animated = {}
	for _, key in ipairs(clip.keys) do
		for part in pairs(key.pose or {}) do
			animated[part] = true
		end
	end
	local rad = math.pi / 180
	for _, key in ipairs(clip.keys) do
		local kf = Instance.new("Keyframe")
		kf.Time = key.t
		local poses = {}
		local function poseFor(part)
			if poses[part] then
				return poses[part]
			end
			local p = Instance.new("Pose")
			p.Name = part
			p.Weight = 0 -- container only, unless it is animated (below)
			-- Kimodo mocap clips use "Linear" (dense keys); a key may set its own `ease` (0.1.122: pass keys mid-swing)
			p.EasingStyle = Enum.PoseEasingStyle[key.ease or clip.ease or "Cubic"]
			p.EasingDirection = Enum.PoseEasingDirection[key.dir or "InOut"] -- 0.1.188: `dir = "Out"` = a snap (recoil)
			poses[part] = p
			local parent = parentOf(clip.rig, part)
			p.Parent = parent and poseFor(parent) or kf
			return p
		end
		for part in pairs(animated) do
			local v = (key.pose or {})[part] or { 0, 0, 0 }
			local p = poseFor(part)
			p.Weight = 1
			p.CFrame = CFrame.new(v[4] or 0, v[5] or 0, v[6] or 0) * CFrame.Angles(v[1] * rad, v[2] * rad, v[3] * rad)
		end
		kf.Parent = kfs
	end
	return kfs
end

-- seconds from the start to the last key (the clip's length)
function AnimBuild.Length(clip)
	return clip.keys[#clip.keys].t
end

return AnimBuild
