-- RecruitLife (v0.25.142, owner): the sailors looking for a ship (RecruitService, tag "Recruit") stroll around their
-- spot in the tavern: walk to a random point (legs and arms swing), stand a few seconds, walk again. When you come
-- close they stop and turn to you (press E to talk). Everything is local: the server keeps them anchored at home.
-- 0.1.47: crew that FOLLOW their captain (tag "CrewFollower", RecruitService followTick) use the same walk: they go to
-- the model's "At" attribute (the server's spot for them), face "Face" while fighting, punch on the "CrewSwing" FX.
-- 0.1.49: attr "Down" = knocked out (lie on the back), FX "CrewHurt" = red flash.
-- 0.1.431: followers are real R15 rigs (attr "CrewRig", Services/CrewBody): only their anchored root is glided here,
-- the server's clips (run, stance, combo, skills, dash, climb, Hurt) move the limbs through the Animator.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Recruits = require(ReplicatedStorage.Shared.Config.Recruits)
local Net = require(ReplicatedStorage.Shared.Modules.Net)

local RecruitLife = {}

local RANGE = 110 -- studs from the camera
local SPEED = 3.2
-- 0.1.67 (owner: the crew just float after you): the models are VoxelChar previews with the root at the FEET, so
-- the old hip/shoulder heights matched nothing and every block moved as one. Blocks are sorted by their Limb
-- attribute now and swing at the R15 rest joints: hips, knees (bend on the back swing), shoulders, elbows
local HIP, KNEE = 2.7, 1.49
local SHOULDER, ELBOW = 4.6, 3.55
local LIMB = {
	LeftUpperLeg = "thigh", RightUpperLeg = "thigh", LeftLowerLeg = "shin", RightLowerLeg = "shin", LeftFoot = "shin", RightFoot = "shin",
	LeftUpperArm = "arm", RightUpperArm = "arm", LeftLowerArm = "fore", RightLowerArm = "fore", LeftHand = "fore", RightHand = "fore",
}
local states = {}

local function build(model)
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	local home = model:GetAttribute("Home") or model:GetAttribute("At")
	if not root or typeof(home) ~= "Vector3" then
		return nil
	end
	local cf = root.CFrame
	local _, yaw = cf:ToEulerAnglesYXZ()
	local st = { model = model, root = root, parts = {}, rel = {}, kind = {}, side = {}, pos = cf.Position, yaw = yaw,
		home = Vector3.new(home.X, cf.Position.Y, home.Z), waitUntil = os.clock() + math.random() * 3, phase = 0,
		follow = CollectionService:HasTag(model, "CrewFollower"), swingAt = 0, rig = model:GetAttribute("CrewRig") == true }
	if st.rig then
		return st
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local rel = cf:ToObjectSpace(d.CFrame)
			local limb = d:GetAttribute("Limb") or ""
			local kind = d == root and "root" or LIMB[limb] or "body"
			table.insert(st.parts, d)
			table.insert(st.rel, rel)
			table.insert(st.kind, kind)
			table.insert(st.side, string.sub(limb, 1, 4) == "Left" and -1 or 1)
		end
	end
	return st
end

local function step(st, dt, me)
	local now = os.clock()
	local moving = false
	local near = me and (Vector2.new(me.X - st.pos.X, me.Z - st.pos.Z).Magnitude < 8)
	if st.follow then
		near = false
		local at = st.model:GetAttribute("At")
		if typeof(at) == "Vector3" then
			local goal = at + Vector3.new(0, st.model:GetAttribute("FootDrop") or 0, 0)
			local d = goal - st.pos
			if d.Magnitude > 30 then
				st.pos = goal -- far behind (a catch-up jump on the server): no long slide
			elseif Vector3.new(d.X, 0, d.Z).Magnitude > 0.3 then
				moving = true
				local stepLen = math.min(d.Magnitude, math.max(SPEED, d.Magnitude * 4) * dt)
				st.pos += d.Unit * stepLen
				local want = math.atan2(-d.X, -d.Z)
				st.yaw += math.atan2(math.sin(want - st.yaw), math.cos(want - st.yaw)) * math.min(1, dt * 8)
			end
			local face = st.model:GetAttribute("Face")
			if typeof(face) == "Vector3" and not moving then
				local f = face - st.pos
				local want = math.atan2(-f.X, -f.Z)
				st.yaw += math.atan2(math.sin(want - st.yaw), math.cos(want - st.yaw)) * math.min(1, dt * 8)
			end
		end
	elseif near then
		-- stop and look at the player walking up to talk
		local d = me - st.pos
		local want = math.atan2(-d.X, -d.Z)
		st.yaw += math.atan2(math.sin(want - st.yaw), math.cos(want - st.yaw)) * math.min(1, dt * 6)
		st.target = nil
	elseif not st.follow and now >= st.waitUntil then
		if not st.target then
			local a, r = math.random() * math.pi * 2, math.random() * Recruits.WanderRadius
			st.target = st.home + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		end
		local d = st.target - st.pos
		d = Vector3.new(d.X, 0, d.Z)
		if d.Magnitude < 0.2 then
			st.target = nil
			st.waitUntil = now + 2 + math.random() * 4
		else
			moving = true
			local stepLen = math.min(d.Magnitude, SPEED * dt)
			st.pos += d.Unit * stepLen
			local want = math.atan2(-d.X, -d.Z)
			st.yaw += math.atan2(math.sin(want - st.yaw), math.cos(want - st.yaw)) * math.min(1, dt * 8)
		end
	end
	st.phase = moving and (st.phase + dt * 9) or (st.phase * math.max(0, 1 - dt * 6))
	local swing = math.sin(st.phase) * (moving and 0.55 or 0)
	local bob = moving and math.abs(math.cos(st.phase)) * 0.12 or math.sin(now * 2 + st.home.X) * 0.03
	local rootCF = CFrame.new(st.pos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, st.yaw, 0)
	if st.follow and st.model:GetAttribute("Down") then
		-- 0.1.49: knocked out = lying on the back where they fell (feet as the pivot), no swing
		local drop = st.model:GetAttribute("FootDrop") or 2.6
		swing = 0
		rootCF = CFrame.new(st.pos - Vector3.new(0, drop - 0.6, 0)) * CFrame.Angles(0, st.yaw, 0) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.new(0, drop, 0)
	end
	if st.rig then
		-- the limbs are animated by the server's clips: move the anchored root only (no bob, no hand-made swing)
		if not (st.follow and st.model:GetAttribute("Down")) then
			rootCF = CFrame.new(st.pos) * CFrame.Angles(0, st.yaw, 0)
		end
		st.root.CFrame = rootCF
		return
	end
	local punch = math.clamp(1 - math.abs((now - st.swingAt) / 0.18 - 1), 0, 1) -- 0 -> 1 -> 0 over 0.36 s
	local walk = moving and 1 or 0
	-- torso leans into the walk a touch; legs swing at the hips, the trailing leg bends at the knee; arms swing
	-- opposite with a soft elbow (a bit more bent on the forward swing)
	local body = rootCF * CFrame.new(0, HIP, 0) * CFrame.Angles(-0.06 * walk, 0, 0) * CFrame.new(0, -HIP, 0)
	local cfs = table.create(#st.parts)
	for i, rel in ipairs(st.rel) do
		local k, side = st.kind[i], st.side[i]
		if k == "thigh" or k == "shin" then
			local a = swing * side -- + = leg forward (the model faces -Z: +X rotation swings a hanging limb to -Z)
			local hip = CFrame.new(side * 0.5, HIP, 0)
			local cf = rootCF * hip * CFrame.Angles(a, 0, 0) * hip:Inverse()
			if k == "shin" then
				local knee = CFrame.new(side * 0.5, KNEE, 0)
				cf = cf * knee * CFrame.Angles(-math.max(0, -a) * 1.3 - 0.08 * walk, 0, 0) * knee:Inverse()
			end
			cfs[i] = cf * rel
		elseif k == "arm" or k == "fore" then
			local a = -swing * side * 0.8
			if side > 0 and punch > 0 then
				a = 1.5 * punch -- right arm thrown forward (CrewSwing; was -1.5 = backward)
			end
			local sh = CFrame.new(side * 1.5, SHOULDER, 0)
			local cf = body * sh * CFrame.Angles(a, 0, 0) * sh:Inverse()
			if k == "fore" then
				local el = CFrame.new(side * 1.5, ELBOW, 0)
				cf = cf * el * CFrame.Angles(0.25 * walk + math.max(0, a) * 0.5, 0, 0) * el:Inverse()
			end
			cfs[i] = cf * rel
		elseif k == "root" then
			cfs[i] = rootCF * rel
		else
			cfs[i] = body * rel
		end
	end
	workspace:BulkMoveTo(st.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

function RecruitLife.Start()
	-- CR1 (0.1.144): the Sailors window key + quick command wheel live in Controllers/CrewOrders (started here so
	-- init.client.lua stays untouched)
	task.spawn(function()
		local ok, err = pcall(function()
			require(script.Parent.CrewOrders).Start()
		end)
		if not ok then
			warn("[RecruitLife] CrewOrders failed to start: " .. tostring(err))
		end
	end)
	CollectionService:GetInstanceRemovedSignal("Recruit"):Connect(function(m)
		states[m] = nil
	end)
	CollectionService:GetInstanceRemovedSignal("CrewFollower"):Connect(function(m)
		states[m] = nil
	end)
	Net.OnFX(function(kind, d)
		if kind == "CrewSwing" and type(d) == "table" and d.model and states[d.model] then
			states[d.model].swingAt = os.clock()
		elseif kind == "CrewShot" and type(d) == "table" and typeof(d.from) == "Vector3" and typeof(d.to) == "Vector3" then
			-- CR1: a deck guard fires from their post at a boarder (ship figures are welded: no walk, no punch)
			local ok, VFX = pcall(require, script.Parent.VFX)
			if ok and VFX.Projectile then
				if d.sling then
					-- 0.1.431: a following Gunner's slingshot pebble (bigger on its skill shot)
					local flight = (d.to - d.from).Magnitude / Recruits.Fight.ShotSpeed
					VFX.Projectile(d.from, d.to, Color3.fromRGB(190, 180, 165), d.big and 1.1 or 0.55, flight, 0.4)
				else
					VFX.Projectile(d.from, d.to, Color3.fromRGB(255, 230, 120), 0.6, 0.16, 0.5)
				end
			end
		elseif kind == "CrewHurt" and type(d) == "table" and typeof(d.model) == "Instance" and d.model.Parent then
			-- 0.1.49: a monster hit a following sailor: quick red flash
			local h = Instance.new("Highlight")
			h.FillColor, h.FillTransparency, h.OutlineTransparency = Color3.fromRGB(255, 60, 60), 0.35, 1
			h.Parent = d.model
			game:GetService("Debris"):AddItem(h, 0.15)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local char = Players.LocalPlayer.Character
		local me = char and char:FindFirstChild("HumanoidRootPart")
		me = me and me.Position
		local list = CollectionService:GetTagged("Recruit")
		for _, m in ipairs(CollectionService:GetTagged("CrewFollower")) do
			table.insert(list, m)
		end
		for _, m in ipairs(list) do
			local st = states[m]
			if st == nil then
				st = build(m) or false
				states[m] = st
			end
			-- followers always step (few of them): measured from their last spot, one left behind by a teleport / fast
			-- travel was out of RANGE and never caught up (Studio check 0.1.150: stuck on Daybreak while you were on Marmalade)
			if st and st.root.Parent and (st.follow or (cam.CFrame.Position - st.pos).Magnitude < RANGE) then
				step(st, math.min(dt, 0.1), me)
			end
		end
	end)
end

return RecruitLife
