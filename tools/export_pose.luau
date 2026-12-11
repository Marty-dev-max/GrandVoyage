-- Pose previews (v0.25.66): a voxel character posed by clips from Config/AnimClips, for checking a strike frame
-- before uploading the animation (nobody can watch them play here).
--   lune run tools/export_pose.luau build/GrandVoyage.rbxlx out.json Bounce_Wind@0 Bounce_Pistol@0.08 ...
--   python3 tools/render_pose.py out.json out.png        (side + front views of every pose, in a row)
-- Forward kinematics on the R15 rest layout of VoxelChar (VC.Rest): part = parent * joint * Transform * joint^-1,
-- with the pose value read exactly like AnimBuild (offset, then Angles(rx, ry, rz) in degrees). Keys are linearly
-- interpolated between the two keyframes around t (Roblox eases them Cubic InOut; close enough for a check).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")

local place = roblox.deserializePlace(fs.readFile(process.args[1]))
local RS = place:GetService("ReplicatedStorage")
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] then
		return cache[key]
	end
	local env = setmetatable({
		script = mod, require = req, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, Color3 = roblox.Color3, CFrame = roblox.CFrame,
		UDim2 = roblox.UDim2, UDim = roblox.UDim, Enum = roblox.Enum, Instance = roblox.Instance,
		table = setmetatable({ clone = function(t) local o = {} for k, v in t do o[k] = v end return o end }, { __index = table }),
	}, { __index = getfenv() })
	local r = luau.load(mod.Source, { debugName = key, environment = env })()
	cache[key] = r
	return r
end
local VC = req(RS.Shared.Modules.VoxelChar)
local Looks = req(RS.Shared.Config.Looks)
local Clips = req(RS.Shared.Config.AnimClips)
local AnimBuild = req(RS.Shared.Modules.AnimBuild)
local ItemModels = req(RS.Shared.Modules.ItemModels)
local Items = req(RS.Shared.Config.Items).Items
local PARENT = AnimBuild.R15_PARENT
local REST = VC.Rest

-- joint pivots in rest (world) space: where each part hangs from its parent
local JOINT = {
	LowerTorso = Vector3.new(0, 2.91, 0), UpperTorso = Vector3.new(0, 3.11, 0), Head = Vector3.new(0, 4.71, 0),
	RightUpperArm = Vector3.new(1.5, 4.5, 0), RightLowerArm = Vector3.new(1.5, 3.54, 0), RightHand = Vector3.new(1.5, 2.49, 0),
	LeftUpperArm = Vector3.new(-1.5, 4.5, 0), LeftLowerArm = Vector3.new(-1.5, 3.54, 0), LeftHand = Vector3.new(-1.5, 2.49, 0),
	RightUpperLeg = Vector3.new(0.5, 2.71, 0), RightLowerLeg = Vector3.new(0.5, 1.49, 0), RightFoot = Vector3.new(0.5, 0.3, 0),
	LeftUpperLeg = Vector3.new(-0.5, 2.71, 0), LeftLowerLeg = Vector3.new(-0.5, 1.49, 0), LeftFoot = Vector3.new(-0.5, 0.3, 0),
}
local ROOT = Vector3.new(0, 2.91, 0) -- HumanoidRootPart centre

local function sample(clip, t)
	local keys = clip.keys
	local a, b = keys[1], keys[#keys]
	for i = 1, #keys - 1 do
		if t >= keys[i].t and t <= keys[i + 1].t then
			a, b = keys[i], keys[i + 1]
			break
		end
	end
	local k = b.t > a.t and math.clamp((t - a.t) / (b.t - a.t), 0, 1) or 0
	local pose = {}
	local names = {}
	for n in (a.pose or {}) do
		names[n] = true
	end
	for n in (b.pose or {}) do
		names[n] = true
	end
	for n in names do
		local va, vb = (a.pose or {})[n] or { 0, 0, 0 }, (b.pose or {})[n] or { 0, 0, 0 }
		local v = {}
		for i = 1, 6 do
			v[i] = (va[i] or 0) + ((vb[i] or 0) - (va[i] or 0)) * k
		end
		pose[n] = v
	end
	return pose
end

local rad = math.pi / 180
local function solve(pose)
	local world = { HumanoidRootPart = CFrame.new(ROOT) }
	local function get(name)
		if world[name] then
			return world[name]
		end
		local parent = PARENT[name]
		local pcf = get(parent)
		local pc = parent == "HumanoidRootPart" and ROOT or REST[parent][2]
		local jp = JOINT[name]
		local v = pose[name] or { 0, 0, 0 }
		local tr = CFrame.new(v[4] or 0, v[5] or 0, v[6] or 0) * CFrame.Angles(v[1] * rad, v[2] * rad, v[3] * rad)
		world[name] = pcf * CFrame.new(jp - pc) * tr * CFrame.new(REST[name][2] - jp)
		return world[name]
	end
	for name in REST do
		get(name)
	end
	return world
end

local function cfArr(cf)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return { x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 }
end

-- 0.1.226: ":Weapon" after a spec draws the weapon in the hand(s) as plain boxes, mounted like WeaponService DRAWN
-- (hand CFrame * mount, pivot on the grip, striking end along -Z) with AssetService.WEAPONS sizes. Box list per weapon:
-- { hand, mount, length, grip, width, thick [, head = { size x, y, z at the striking end }] }
local rad35 = CFrame.new(0, -0.15, 0) * CFrame.Angles(math.rad(-35), 0, 0)
local plain = CFrame.new(0, -0.15, 0)
local BLADE = { 0.26, 0.1 }
local WEAPONS = {
	Sword = { { "RightHand", rad35, 4.6, 0.13, BLADE[1], BLADE[2] } },
	DualSword = { { "RightHand", rad35, 4.6, 0.13, BLADE[1], BLADE[2] }, { "LeftHand", rad35, 4.6, 0.13, BLADE[1], BLADE[2] } },
	Hammer = { { "RightHand", plain, 4.8, 0.1, 0.22, 0.22, head = Vector3.new(1.1, 0.9, 1.3) } },
	StormBaton = { { "RightHand", plain, 5.4, 0.35, 0.2, 0.2 } },
	Slingshot = { { "LeftHand", plain, 1.9, 0.23, 0.18, 0.18, head = Vector3.new(0.9, 0.2, 0.5) } },
	MedKit = { { "RightHand", CFrame.new(0, -0.45, -0.1), 1.05, 0.5, 0.8, 0.6 } },
}
local WEAPON_COLOR = { 0.85, 0.86, 0.92 }
local out = { parts = {}, labels = {} }
local look = Looks.Default()
local n = 0
-- 0.1.436 pairs: "EXEC:Set@t" draws an execution of Config/Executions (executor with the set's weapon + victim, placed
-- by set.at, both at clip time t) in one tile; "CARRY@t" the carry pair (Config/Executions.Carry). Any spec may also
-- start with "&" (drawn into the previous tile) and end with "#x,y,z,ry" (offset in studs / yaw degrees).
local Exec = req(RS.Shared.Config.Executions)
local specs = {}
for i = 3, #process.args do
	local spec = process.args[i]
	local set, et = string.match(spec, "^EXEC:(%w+)@?([%d%.]*)$")
	if string.match(spec, "^CARRYV?@?") and string.match(spec, "^CARRY") then -- CARRYV = the carried victim alone
		local ct = string.match(spec, "@([%d%.]+)") or "0"
		local c = Exec.Carry
		local alone = string.sub(spec, 1, 6) == "CARRYV"
		table.insert(specs, { spec = c.carrier .. "+Loco_Idle@" .. ct, hidden = alone })
		local rootY = CFrame.new(0, 2.91, 0) -- root-relative (in game: victim root = carrier root * CarryOffsetCF)
		table.insert(specs, { spec = c.victim .. "@" .. ct, attach = true, off = rootY * Exec.CarryOffsetCF(CFrame) * rootY:Inverse() })
	elseif set then
		local s = assert(Exec.Sets[set], "no execution set " .. set)
		local tt = et ~= "" and et or tostring(s.kill)
		local at = Exec.OffsetCF(s, CFrame)
		local mid = CFrame.new(0, 0, -at.Position.Z / 2)
		table.insert(specs, { spec = s.victim .. "@" .. tt, off = mid, label = "EXEC:" .. set .. "@" .. tt, strike = math.abs((tonumber(tt) or 0) - s.kill) < 1e-3 })
		table.insert(specs, { spec = s.exec .. "@" .. tt .. (s.wep and (":" .. s.wep) or ""), attach = true, off = mid * at })
	else
		local attach = string.sub(spec, 1, 1) == "&"
		local core, o = string.match(attach and string.sub(spec, 2) or spec, "^([^#]+)#?(.*)$")
		local off
		if o ~= "" then
			local v = string.split(o, ",")
			off = CFrame.new(tonumber(v[1]) or 0, tonumber(v[2]) or 0, tonumber(v[3]) or 0) * CFrame.Angles(0, math.rad(tonumber(v[4]) or 0), 0)
		end
		table.insert(specs, { spec = core, attach = attach, off = off })
	end
end
for _, sp in specs do
	local spec = sp.spec
	if sp.attach and n > 0 then
		n -= 1 -- into the previous tile (its label stays)
	end
	-- 0.1.226: "A+B@t" layers clips (A wins, B fills the parts A leaves out: an attack over the standing legs, like the
	-- Action priority over the Idle legs in game); a label is framed gold when
	-- t is the first clip's strike frame
	local names, t, wep, food = string.match(spec, "^([%w_%+]+)@?([%d%.]*):?(%w*)/?([%w_]*)$")
	assert(names, "bad spec " .. spec)
	local list = string.split(names, "+")
	local name = list[1]
	local clip = Clips[name]
	assert(clip and clip.keys, "no clip " .. tostring(name))
	t = tonumber(t) or clip.strike or 0
	local pose = sample(clip, t)
	for k = 2, #list do
		local c2 = Clips[list[k]]
		assert(c2 and c2.keys, "no clip " .. tostring(list[k]))
		for part, v in sample(c2, math.min(t, c2.keys[#c2.keys].t)) do
			if pose[part] == nil then
				pose[part] = v
			end
		end
	end
	local world = solve(pose)
	local model = VC.Preview(look, nil)
	local off = CFrame.new(n * 7, 0, 0) * (sp.off or CFrame.new())
	for _, b in model:GetDescendants() do
		if b:IsA("BasePart") and b.Transparency < 0.98 and not sp.hidden then
			local limb = b:GetAttribute("Limb")
			local cf = b.CFrame
			if limb and world[limb] then
				cf = world[limb] * CFrame.new(REST[limb][2]):Inverse() * cf
			end
			local c = b.Color
			table.insert(out.parts, { pose = n, cf = cfArr(off * cf), size = { b.Size.X, b.Size.Y, b.Size.Z }, color = { c.R, c.G, c.B } })
		end
	end
	for _, w in (wep ~= "" and assert(WEAPONS[wep], "no weapon " .. wep) or {}) do
			local hand, mount, len, grip = w[1], w[2], w[3], w[4]
			local pivot = off * world[hand] * mount
			local mid = pivot * CFrame.new(0, 0, -(0.5 - grip) * len)
			table.insert(out.parts, { pose = n, kind = "weapon", cf = cfArr(mid), size = { w[5], w[6], len }, color = WEAPON_COLOR })
			if w.head then
				local tip = pivot * CFrame.new(0, 0, -(1 - grip) * len + w.head.Z / 2)
				table.insert(out.parts, { pose = n, kind = "weapon", cf = cfArr(tip), size = { w.head.X, w.head.Y, w.head.Z }, color = { 0.55, 0.42, 0.3 } })
			end
		end
		-- 0.1.407 "/ItemId": the food in the right fist (ItemModels.BuildHeld on IM.HAND_MOUNT), bites taken before t gone
		if food ~= "" then
			local def = assert(Items[food], "no item " .. food)
			local bites = clip.bites or {}
			local fm, h = ItemModels.BuildHeld(def, #bites)
			assert(fm, "not a held food " .. food)
			local eaten = 0
			for _, bt in bites do
				if t >= bt + 0.02 then
					eaten += 1
				end
			end
			local mount = h.bowl and ItemModels.BOWL_MOUNT or ItemModels.HAND_MOUNT
			local env = process.env.GV_MOUNT -- "x,y,z,rx,ry,rz" (studs, degrees) to try another grip
			if env and env ~= "" then
				local v = string.split(env, ",")
				mount = CFrame.new(tonumber(v[1]), tonumber(v[2]), tonumber(v[3])) * CFrame.Angles(math.rad(tonumber(v[4])), math.rad(tonumber(v[5])), math.rad(tonumber(v[6])))
			end
			local grip = off * world.RightHand * mount
			for _, b in fm:GetChildren() do
				if b:IsA("BasePart") and (b:GetAttribute("Bite") or math.huge) > eaten then
					local c = b.Color
					table.insert(out.parts, { pose = n, cf = cfArr(grip * b.CFrame), size = { b.Size.X, b.Size.Y, b.Size.Z }, color = { c.R, c.G, c.B } })
				end
			end
		end
		if not sp.attach then
			table.insert(out.labels, { x = n * 7, text = sp.label or (names .. "@" .. t), strike = sp.strike or (sp.label == nil and clip.strike ~= nil and math.abs(t - clip.strike) < 1e-3) })
		end
	n += 1
end
fs.writeFile(process.args[2], serde.encode("json", out))
print("posed " .. n .. " -> " .. process.args[2])
