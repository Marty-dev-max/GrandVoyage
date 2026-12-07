-- NpcLife (v0.25.42, owner: NPCs stood frozen): the voxel NPCs (ModelFactory.NPC = anchored VoxelChar blocks, no rig)
-- breathe in a relaxed stance (v0.25.50), now and then wave a customer over with the right arm, and turn to face you while you talk to them
-- (Quest.Dialog calls NpcLife.Face). Blocks are posed locally with BulkMoveTo, like HeritageAnim does for wings.
-- Which limb a block belongs to is read from its rest position in the root's space (VoxelChar REST layout, root 2.6
-- above the feet): right arm = x > 1 between the hand and the shoulder, everything above the hips breathes.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local NpcLife = {}

local RANGE = 90 -- studs from the camera: farther NPCs keep their rest pose
local FACE_KEEP = 14 -- v0.25.50: an NPC you talked to keeps facing you until you walk this far away
local SHOULDER_Y, ELBOW_Y, HIP_Y = 1.95, 0.94, 0.1
local HEAD = 1.75 -- VoxelChar.HEAD: most island NPCs are built x1.5 (head 2.625), so every pivot scales by head / HEAD (0.1.191)

local states = {} -- model -> state
local facing = {} -- model -> true while talking
local watched = {} -- model -> DescendantAdded connection (0.1.191)

local function build(model)
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	local head = model:FindFirstChild("VoxelHead", true)
	if not root or not head then
		return false -- not a voxel character (signs, boards...)
	end
	local rootCF = root.CFrame
	local st = { model = model, rootPart = root, root = rootCF, parts = {}, rel = {}, kind = {}, side = {}, yaw = 0, seed = math.random() * 10, nextWave = os.clock() + math.random() * 6 + 2, waveStart = -10 }
	local k = head:IsA("BasePart") and head.Size.X / HEAD or 1
	st.k = k
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= root and d.Anchored then
			local rel = rootCF:ToObjectSpace(d.CFrame)
			local p = rel.Position / k -- classified in the unscaled layout
			if p.Magnitude > 12 then
				return nil -- 0.1.40: blocks not replicated to the root's new spot yet: try again next step
			end
			-- limbs by side first (arms hang at x +-1.5 down past the hips, legs at +-0.5), then by height
			local kind, side = "body", p.X >= 0 and 1 or -1
			if d.Parent and d.Parent.Name == "NpcMusket" then
				kind, side = "fore", 1 -- 0.1.194: RangeService.ArmNavy's musket rides the right forearm (its rest spot crosses the body)
			elseif math.abs(p.X) > 1.0 and p.Y < SHOULDER_Y + 0.3 then
				kind = p.Y >= ELBOW_Y and "upper" or "fore"
			elseif p.Y < HIP_Y then
				kind = "leg"
			end
			table.insert(st.parts, d)
			table.insert(st.rel, rel)
			table.insert(st.kind, kind)
			table.insert(st.side, side)
		end
	end
	st.musket = model:GetAttribute("Musket") == true -- 0.1.188: re-read once the server adds the musket blocks
	return st
end

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- U7 Legends (docs/Plan-Legends.md sec 7): profession idle gestures by the NPC Role, looped ~7 s on / 3 s off and
-- blended in and out (none while it talks to you; the wave still comes on top). Each returns, per arm side (1 = right,
-- -1 = left), { upper pitch (+ = forward), upper roll (+ side = out), fore bend (+ = forward), fore twist } in radians,
-- plus lean (torso pitch, - = forward), yaw (glance) and bob (studs). Same block posing as the breath/wave: no rig.
local function inward(side, a)
	return -side * a
end
local GESTURES = {
	Blacksmith = function(t) -- hammer on the anvil: slow lift, fast strike
		local ph = (t % 1.1) / 1.1
		local a = ph < 0.6 and smooth(ph / 0.6) or (ph < 0.7 and 1 - (ph - 0.6) / 0.1 or 0)
		return { [1] = { 0.6 + 1.9 * a, 0.08, 0.4 + 0.6 * a, 0 }, [-1] = { 0.7, inward(-1, 0.1), 0.9, 0 }, lean = -0.06 - 0.06 * (1 - a), bob = ph >= 0.7 and ph < 0.78 and -0.04 or 0 }
	end,
	Shop = function(t) -- wipe the counter in circles
		local w = t * 4
		return { [1] = { 0.95 + 0.12 * math.sin(w), 0.05 + 0.22 * math.cos(w), 0.8, 0 }, [-1] = { 0.5, -0.1, 0.6, 0 }, lean = -0.07 }
	end,
	Tavern = function(t) -- polish a mug
		return { [1] = { 0.75, inward(1, 0.2), 1.2 + 0.25 * math.sin(t * 7), 0.3 * math.cos(t * 7) }, [-1] = { 0.7, inward(-1, 0.25), 1.35, 0 }, lean = -0.04 }
	end,
	Lookout = function(t) -- spyglass to the eye, sweeping the horizon
		return { [1] = { 1.75, inward(1, 0.25), 1.75, 0 }, [-1] = { 1.3, inward(-1, 0.2), 1.2, 0 }, yaw = 0.45 * math.sin(t * 0.6) }
	end,
	Shipwright = function(t) -- haul a rope hand over hand
		local a, b = math.sin(t * 3), math.sin(t * 3 + math.pi)
		return { [1] = { 0.9 + 0.45 * a, 0.05, 0.7 - 0.3 * a, 0 }, [-1] = { 0.9 + 0.45 * b, -0.05, 0.7 - 0.3 * b, 0 }, lean = -0.1 }
	end,
	Informant = function(t) -- arms crossed, quick glances over the shoulder
		return { [1] = { 0.55, inward(1, 0.3), 1.7, 0 }, [-1] = { 0.6, inward(-1, 0.3), 1.65, 0 }, yaw = 0.55 * math.sin(t * 0.9) ^ 3 }
	end,
	Trader = function(t) -- count coins
		return { [1] = { 0.75, inward(1, 0.12), 1.25 + 0.2 * math.max(0, math.sin(t * 8)), 0 }, [-1] = { 0.75, inward(-1, 0.12), 1.25, 0 }, lean = -0.05 }
	end,
	SwordMaster = function() -- hands clasped low behind, standing tall
		return { [1] = { -0.45, inward(1, 0.22), 0.2, 0 }, [-1] = { -0.45, inward(-1, 0.22), 0.2, 0 }, lean = 0.03 }
	end,
	Dungeon = function(t) -- juggle
		local a, b = math.max(0, math.sin(t * 5)), math.max(0, math.sin(t * 5 + math.pi))
		return { [1] = { 0.8 + 0.35 * a, 0.1, 1.1 + 0.6 * a, 0 }, [-1] = { 0.8 + 0.35 * b, -0.1, 1.1 + 0.6 * b, 0 }, bob = 0.05 * math.abs(math.sin(t * 5)) }
	end,
}
GESTURES.Guide = GESTURES.Lookout
GESTURES.Marine = GESTURES.Lookout
-- 0.1.188 (owner): Branch 167's Navy NPCs hold the musket (RangeService.ArmNavy, model attribute Musket) at port arms:
-- right hand at the right hip (the musket is set in it with a wrist turn, RangeService NPC_WRIST, so it runs from the
-- hip up past the left shoulder, muzzle left of the face), the left hand on the barrel at chest height (0.1.194 re-solve). Angles solved offline from this file's arm math; a slow
-- breath moves both arms together so the hands stay on the gun. Always on (no 7 s cycle, no wave).
GESTURES.Sentry = function(t)
	local b = 0.025 * math.sin(t * 1.3)
	return { [1] = { 0.57 + b, 0.11, 0.06, -0.99 }, [-1] = { 1.5 + b, -0.16, 0.36, 1.47 }, lean = 0.02 }
end
NpcLife.Gestures = GESTURES

-- talking: the whole NPC turns toward your character (and back when the talk ends)
function NpcLife.Face(model, on)
	if model then
		facing[model] = on and true or nil
	end
end

local function step(now, dt)
	local cam = workspace.CurrentCamera
	local char = Players.LocalPlayer.Character
	local myRoot = char and char:FindFirstChild("HumanoidRootPart")
	if not cam then
		return
	end
	for _, model in ipairs(CollectionService:GetTagged("NPC")) do
		local st = states[model]
		-- 0.1.40 (owner: talkable NPCs vanished): a client that saw the NPC while the server was still placing the
		-- island (raw spot, before the move + x1.5) kept pulling the blocks back there; re-read the rest layout
		-- whenever the server moves the root
		if st and (st.rootPart.CFrame.Position - st.root.Position).Magnitude > 0.05 then
			st = nil
		elseif st and (st.dirty or st.musket ~= (model:GetAttribute("Musket") == true)) then
			-- 0.1.191: blocks added after the layout was read (the runtime musket reaches a joining client after the
			-- baked body): put the posed blocks back at rest first, so the re-read sees the rest layout, not a pose
			NpcLife.Rest(model)
			st = nil
		end
		if st == nil and model.Parent and model:IsA("Model") then
			st = build(model)
			states[model] = st
			if st and not watched[model] then
				watched[model] = model.DescendantAdded:Connect(function(d)
					local s2 = states[model]
					if s2 and d:IsA("BasePart") then
						s2.dirty = true
					end
				end)
			end
		end
		if st and model.Parent and (st.root.Position - cam.CFrame.Position).Magnitude < RANGE then
			-- body yaw toward the player while talking (released once you walk away)
			local goalYaw = 0
			if facing[model] and myRoot and (myRoot.Position - st.root.Position).Magnitude > FACE_KEEP then
				facing[model] = nil
			end
			if facing[model] and myRoot then
				local to = st.root:PointToObjectSpace(myRoot.Position)
				goalYaw = math.atan2(-to.X, -to.Z) -- the NPC looks down its -Z
			end
			st.yaw += (goalYaw - st.yaw) * math.min(1, dt * 6)
			-- U7: the profession gesture fades in and out (7 s on, 3 s off), off while talking
			local sentry = model:GetAttribute("Musket") == true
			local gfn = sentry and GESTURES.Sentry or GESTURES[model:GetAttribute("Role") or ""]
			local gGoal = sentry and 1 or (gfn and not facing[model] and ((now + st.seed * 3) % 10) < 7 and 1 or 0)
			if sentry then
				st.waveStart = -10 -- the right hand holds the musket: no wave
				st.nextWave = now + 5
			end
			st.gk = (st.gk or 0) + (gGoal - (st.gk or 0)) * math.min(1, dt * 2.5)
			local gk = st.gk
			local gest = gfn and gk > 0.01 and gfn(now + st.seed) or nil
			-- a wave every few seconds, more often with someone close (not while talking: they look at you instead)
			if now >= st.nextWave then
				st.waveStart = (facing[model] or gk > 0.3) and -10 or now
				local near = myRoot and (myRoot.Position - st.root.Position).Magnitude < 30
				st.nextWave = now + (near and 4 or 7) + math.random() * 5
			end
			local w = now - st.waveStart
			local env = w < 2.2 and (smooth(w / 0.35) * smooth((2.2 - w) / 0.35)) or 0
			-- v0.25.50 (owner: they stood stiff and straight): a relaxed stance like a player's idle: arms a little
			-- out with soft elbows, feet apart, a slow weight shift side to side, chest rising with each breath
			local t = now + st.seed
			local breath = math.sin(t * 2.1)
			local shift = math.sin(t * 0.7) * 0.035
			local base = st.root * CFrame.Angles(0, st.yaw + (gest and gest.yaw or 0) * gk, 0)
			local k = st.k
			local torso = base * CFrame.new(0, HIP_Y * k, 0) * CFrame.Angles(0.02 * breath + (gest and gest.lean or 0) * gk, 0, shift) * CFrame.new(0, (-HIP_Y + 0.04 * breath + (gest and gest.bob or 0) * gk) * k, 0)
			local limb = {}
			for _, side in ipairs({ -1, 1 }) do
				local wave = side == 1 and env or 0
				local shoulder = Vector3.new(side * 1.5, SHOULDER_Y, 0) * k
				local elbow = Vector3.new(side * 1.5, ELBOW_Y, 0) * k
				local hip = Vector3.new(side * 0.5, HIP_Y, 0) * k
				local swing = 0.04 * math.sin(t * 2.1 + side) -- arms drift a touch with the breath
				-- rest pose, blended toward the gesture, then the wave on top (wave = 0 on the left arm)
				local ux, uz, fx, fz = swing, side * 0.13, 0.3, 0
				local g = gest and gest[side]
				if g then
					ux += (g[1] - ux) * gk
					uz += (g[2] - uz) * gk
					fx += (g[3] - fx) * gk
					fz += ((g[4] or 0) - fz) * gk
				end
				ux += (swing - ux) * wave
				uz += (side * 2.63 - uz) * wave
				fx -= fx * wave
				fz += (math.sin(now * 9) * 0.45 - fz) * wave
				local upper = torso * CFrame.new(shoulder) * CFrame.Angles(ux, 0, uz) * CFrame.new(-shoulder)
				local fore = upper * CFrame.new(elbow) * CFrame.Angles(fx, 0, fz) * CFrame.new(-elbow)
				-- the leg on the side the weight moves to stays straight, the other one eases out
				local leg = base * CFrame.new(hip) * CFrame.Angles(0, 0, side * (0.06 + shift * side * 0.8)) * CFrame.new(-hip)
				limb[side] = { upper = upper, fore = fore, leg = leg }
			end
			local cfs = table.create(#st.parts)
			for i, rel in ipairs(st.rel) do
				local k = st.kind[i]
				local L = limb[st.side[i]]
				cfs[i] = (k == "body" and torso or L[k]) * rel
			end
			workspace:BulkMoveTo(st.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
	for m in pairs(states) do
		if not m.Parent then
			states[m] = nil
			facing[m] = nil
			if watched[m] then
				watched[m]:Disconnect()
				watched[m] = nil
			end
		end
	end
end

-- v0.25.106: put an NPC back in its rest layout right now (UI/ForgeScene clones it and poses the copy itself)
function NpcLife.Rest(model)
	local st = states[model]
	if st then
		local cfs = table.create(#st.parts)
		for i, rel in ipairs(st.rel) do
			cfs[i] = st.root * rel
		end
		workspace:BulkMoveTo(st.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function NpcLife.Start()
	-- v0.25.50 (owner: only some NPCs turned): every NPC prompt (shops, Job Master...) turns its NPC toward you,
	-- not only quest dialogs
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
		local m = prompt:FindFirstAncestorWhichIsA("Model")
		while m and not CollectionService:HasTag(m, "NPC") do
			m = m.Parent and m.Parent:FindFirstAncestorWhichIsA("Model")
		end
		if m then
			facing[m] = true
		end
	end)
	local acc, last = 0, os.clock()
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		acc += now - last
		last = now
		if acc < 1 / 30 then
			return
		end
		local dt = acc
		acc = 0
		local ok, err = pcall(step, now, dt)
		if not ok then
			warn("[NpcLife]", err)
		end
	end)
end

return NpcLife
