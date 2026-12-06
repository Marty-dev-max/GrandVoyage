-- SwingPlan (0.1.122, owner: "the trail must follow each weapon's real swing, basic attacks and skills, and come from
-- the weapon itself"). Pure data, no Instances (tools/swing_audit.luau runs it in Lune): reads an attack clip in
-- Config/AnimClips and says what draws the trail and WHEN, in clip time.
--   Plan.For(clipName, weaponType) -> { strike, wave, layers = { { limb, blade, windows = { {t0, t1}, ... } } } } | nil
-- * limb  = the hand / foot that lands the blow (the limb group that turns most just before the strike frame).
--   A weapon held in the hands (Sword, Hammer, StormBaton, both hands for DualSword / TriSword) always wins over a bare
--   hand: blade = true, Controllers/SwingTrails traces the model in that hand. A foot stays a foot (a kick in a staff
--   clip). Fist Style / Leg Style (and fruits) trail the fist / foot.
-- * windows = the CUTS of the swing: the key segments where that limb (with the torso turning it) moves fast in the
--   same direction as the strike. The wind-up and the recovery move the other way, so they draw nothing; a spin or a
--   flurry gives one long window or one per cut. Each window runs on a little past its last key (follow-through).
-- * wave = the clip has `wave = true` (heavy hits and finishers): a ground wave where the blow lands.
-- A clip can also say `trail = false` (a draw-and-release shot: the projectile keeps its own trail).
local Clips = require(script.Parent.Parent.Config.AnimClips)

local Plan = {}

-- weapon type -> the hands that hold a striking weapon (WeaponService DRAWN)
Plan.HAND_WEAPON = {
	Sword = { "RightHand" }, Hammer = { "RightHand" }, StormBaton = { "RightHand" },
	DualSword = { "RightHand", "LeftHand" }, TriSword = { "RightHand", "LeftHand" },
}

local GROUPS = {
	RightHand = { RightUpperArm = 1, RightLowerArm = 0.6, RightHand = 0.3 },
	LeftHand = { LeftUpperArm = 1, LeftLowerArm = 0.6, LeftHand = 0.3 },
	RightFoot = { RightUpperLeg = 1, RightLowerLeg = 0.6, RightFoot = 0.3 },
	LeftFoot = { LeftUpperLeg = 1, LeftLowerLeg = 0.6, LeftFoot = 0.3 },
}
local PARTS = {} -- the same part order every time (deltas are compared as vectors)
for g, parts in pairs(GROUPS) do
	PARTS[g] = {}
	for name in pairs(parts) do
		table.insert(PARTS[g], name)
	end
	table.sort(PARTS[g])
end
local ORDER = { "RightHand", "LeftHand", "RightFoot", "LeftFoot" }
local TORSO = { UpperTorso = 0.8, LowerTorso = 0.8 } -- a turning body swings the limb with it (spins, twists)
local FOLLOW = 0.05 -- seconds a window runs on past its last key
local FAST = 0.4 -- a cut moves at least this share of the reference cut's speed
local SAME = 0.25 -- ... and in about the same direction (cosine)

local function wrap(d)
	return (d + 180) % 360 - 180
end

local function poseAt(keys, part, t)
	local a, b = keys[1], keys[#keys]
	for i = 1, #keys - 1 do
		if keys[i].t <= t and keys[i + 1].t >= t then
			a, b = keys[i], keys[i + 1]
			break
		end
	end
	local pa = (a.pose or {})[part] or { 0, 0, 0 }
	local pb = (b.pose or {})[part] or { 0, 0, 0 }
	local k = b.t > a.t and math.clamp((t - a.t) / (b.t - a.t), 0, 1) or 0
	return pa[1] + wrap(pb[1] - pa[1]) * k, pa[2] + wrap((pb[2] or 0) - (pa[2] or 0)) * k, pa[3] + wrap((pb[3] or 0) - (pa[3] or 0)) * k
end

-- the weighted rotation delta of a limb group (+ torso) between two clip times: a flat list of numbers
local function delta(keys, group, t0, t1, withTorso)
	local v = {}
	local function add(part, w)
		local x0, y0, z0 = poseAt(keys, part, t0)
		local x1, y1, z1 = poseAt(keys, part, t1)
		table.insert(v, wrap(x1 - x0) * w)
		table.insert(v, wrap(y1 - y0) * w)
		table.insert(v, wrap(z1 - z0) * w)
	end
	for _, name in ipairs(PARTS[group]) do
		add(name, GROUPS[group][name])
	end
	if withTorso then
		add("UpperTorso", TORSO.UpperTorso)
		add("LowerTorso", TORSO.LowerTorso)
	end
	return v
end

local function norm1(v)
	local s = 0
	for _, x in ipairs(v) do
		s += math.abs(x)
	end
	return s
end

local function cosine(a, b)
	local d, na, nb = 0, 0, 0
	for i = 1, #a do
		d += a[i] * b[i]
		na += a[i] * a[i]
		nb += b[i] * b[i]
	end
	if na < 1e-6 or nb < 1e-6 then
		return 0
	end
	return d / math.sqrt(na * nb)
end

-- which hand / foot lands the blow: the limb group that turns most in the 0.15 s before the strike frame
function Plan.StrikeLimb(clip)
	local best, bestV = nil, 8 -- under 8 degrees of motion: nothing swings (a stance, a buff pose)
	if clip and clip.keys and #clip.keys > 1 and clip.strike then
		local t1 = clip.strike
		local t0 = math.max(0, t1 - 0.15)
		for _, g in ipairs(ORDER) do
			local v = norm1(delta(clip.keys, g, t0, t1, false))
			if v > bestV then
				best, bestV = g, v
			end
		end
		-- a spin with the arms held out: the limbs do not move against the body, the body carries them round
		if not best and norm1(delta(clip.keys, "RightHand", t0, t1, true)) >= 40 then
			best = "RightHand"
		end
	end
	return best
end

-- the key segments (i -> i+1) of a clip with each one's weighted delta and speed for a limb group
local function segments(clip, group)
	local out = {}
	local keys = clip.keys
	for i = 1, #keys - 1 do
		local t0, t1 = keys[i].t, keys[i + 1].t
		if t1 > t0 then
			local v = delta(keys, group, t0, t1, true)
			table.insert(out, { t0 = t0, t1 = t1, v = v, speed = norm1(v) / (t1 - t0) })
		end
	end
	return out
end

-- the cut windows of one limb: segments as fast as the reference cut and in its direction, merged
local function windows(clip, group, primary)
	local segs = segments(clip, group)
	if #segs == 0 then
		return {}, 0
	end
	local ref
	if primary and clip.strike then
		for _, s in ipairs(segs) do
			if s.t0 < clip.strike and clip.strike <= s.t1 + 1e-4 then
				ref = s
				break
			end
		end
	end
	local fastest = segs[1]
	for _, s in ipairs(segs) do
		if s.speed > fastest.speed then
			fastest = s
		end
	end
	if not ref or ref.speed < fastest.speed * 0.3 then
		ref = fastest
	end
	-- segments next to the reference cut join it when they keep its direction (a spin, a long sweep); a separate cut
	-- later or earlier in the clip must look like the same blow again (a flurry, a gatling), not a leg put back down
	local pick = {}
	for i, s in ipairs(segs) do
		if s == ref then
			pick[i] = true
		end
	end
	local function near(i)
		return pick[i - 1] or pick[i + 1]
	end
	local changed = true
	while changed do
		changed = false
		for i, s in ipairs(segs) do
			if not pick[i] and near(i) and s.speed >= ref.speed * FAST and cosine(s.v, ref.v) >= SAME then
				pick[i], changed = true, true
			end
		end
	end
	for i, s in ipairs(segs) do
		if not pick[i] and s.speed >= ref.speed * 0.5 and cosine(s.v, ref.v) >= 0.75 then
			pick[i] = true
		end
	end
	local out = {}
	for i, s in ipairs(segs) do
		if pick[i] then
			local last = out[#out]
			if last and math.abs(last[2] - s.t0) < 1e-4 then
				last[2] = s.t1
			else
				table.insert(out, { s.t0, s.t1 })
			end
		end
	end
	local length = clip.keys[#clip.keys].t
	for _, w in ipairs(out) do
		w[2] = math.min(length, w[2] + FOLLOW)
	end
	return out, ref.speed
end

local cache = {}
function Plan.For(name, weaponType)
	local key = tostring(name) .. "|" .. tostring(weaponType)
	if cache[key] ~= nil then
		return cache[key] or nil
	end
	local clip = Clips[name]
	local plan = false
	if type(clip) == "table" and clip.rig == "R15" and clip.strike and clip.keys and #clip.keys > 1 and clip.trail ~= false then
		local limb = clip.trailLimbs and clip.trailLimbs[1] or Plan.StrikeLimb(clip)
		if weaponType == "Shoes" and (limb == "RightHand" or limb == "LeftHand") then
			limb = limb == "RightHand" and "RightFoot" or "LeftFoot" -- Leg Style: the kicking leg carries the trail (a spin)
		end
		if limb then
			local layers = {}
			local hands = Plan.HAND_WEAPON[weaponType or ""]
			local foot = limb == "RightFoot" or limb == "LeftFoot"
			if clip.trailLimbs then
				-- the clip names its striking limbs (handstand spins: the feet sweep, the hands are on the floor)
				for _, l in ipairs(clip.trailLimbs) do
					table.insert(layers, { limb = l, blade = false, windows = (windows(clip, l, true)) })
				end
			elseif hands and not foot then
				-- the weapon hand that strikes: the chosen hand if it holds one, else the main (right) hand
				local main = table.find(hands, limb) and limb or hands[1]
				local w, speed = windows(clip, main, true)
				table.insert(layers, { limb = main, blade = true, windows = w })
				for _, h in ipairs(hands) do
					if h ~= main then
						local w2, speed2 = windows(clip, h, false)
						if speed2 >= speed * 0.5 then -- the other blade cuts too (an X, a spin, a flurry)
							table.insert(layers, { limb = h, blade = true, windows = w2 })
						end
					end
				end
			else
				local w, speed = windows(clip, limb, true)
				table.insert(layers, { limb = limb, blade = false, windows = w })
				-- two-fisted barrages (gatling, flurries): the other fist trails its own punches too
				local other = (limb == "RightHand" and "LeftHand") or (limb == "LeftHand" and "RightHand") or nil
				if other then
					local w2, speed2 = windows(clip, other, false)
					if speed2 >= speed * 0.6 and #w2 > 1 and #w > 1 then
						table.insert(layers, { limb = other, blade = false, windows = w2 })
					end
				end
			end
			-- the ground wave: a clip marked `wave` (heavy skills), or the last hit of this weapon's combo (the finisher)
			local w = Clips.Weapons[weaponType or ""]
			local combo = w and w.combo or {}
			local fin = #combo > 1 and combo[#combo] == name and table.find(combo, name) == #combo
			plan = { strike = clip.strike, wave = clip.wave == true or fin, layers = layers }
		end
	end
	cache[key] = plan
	return plan or nil
end

-- key checks for an attack clip: a key ON the strike frame, a wind-up before it (the striking limb actually moves into
-- the blow) and a recovery after it. Returns a list of problems ({} = fine).
function Plan.CheckKeys(name)
	local clip = Clips[name]
	local issues = {}
	if type(clip) ~= "table" or not clip.keys or not clip.strike then
		return issues
	end
	local keys = clip.keys
	local at
	for i, k in ipairs(keys) do
		if math.abs(k.t - clip.strike) < 0.005 then
			at = i
		end
	end
	if not at then
		table.insert(issues, ("no key on the strike frame %.2f"):format(clip.strike))
	elseif at == 1 then
		table.insert(issues, "strike on the first key (no wind-up)")
	elseif at == #keys then
		table.insert(issues, "strike on the last key (no recovery)")
	end
	if clip.trail ~= false then
		local limb = Plan.StrikeLimb(clip)
		if not limb then
			table.insert(issues, "nothing moves into the strike (under 8 degrees in the last 0.15 s)")
		end
	end
	for i = 2, #keys do
		if keys[i].t <= keys[i - 1].t then
			table.insert(issues, ("keys out of order at %d"):format(i))
		end
		-- a joint asked to turn more than 180 degrees between two keys: the Animator blends rotations the SHORT way, so
		-- it turns backwards (e.g. an arm from -30 to 160 swings back over the head instead of up in front).
		-- 340+ is a full turn back to rest after a spin (meant to look like no turn at all).
		local pa, pb = keys[i - 1].pose or {}, keys[i].pose or {}
		local parts = {}
		for part in pairs(pa) do
			parts[part] = true
		end
		for part in pairs(pb) do
			parts[part] = true
		end
		for part in pairs(parts) do
			local a, b = pa[part] or { 0, 0, 0 }, pb[part] or { 0, 0, 0 }
			for ax = 1, 3 do
				local d = math.abs((b[ax] or 0) - (a[ax] or 0))
				local short = ((b[ax] or 0) - (a[ax] or 0) + 180) % 360 - 180
				if d > 180 and d < 340 and math.abs(short) >= 60 then
					table.insert(issues, ("%s axis %d turns %d deg between keys %.2f and %.2f (blends the short way: backwards)"):format(part, ax, d, keys[i - 1].t, keys[i].t))
				end
			end
		end
	end
	return issues
end

return Plan
