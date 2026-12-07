-- Faces controller (Fruits v3 F7, 0.1.248): brings the voxel faces near the camera to life with Shared/Modules/Faces.
-- Every model VoxelChar builds is tagged "VoxelFace" (players, humanoid monsters, NPCs, crew, cutscene actors).
-- ~10 times a second, for the closest MAX faces within RANGE studs:
--   * blink every 2-5.5 s (sometimes twice)
--   * glance: at another face nearby, at the spot your camera looks at (your own character), a random side, or ahead
--   * hurt: a health drop = Hurt, a big one (>= 12% max HP) = Pain
--   * state faces: Dead, Drowning (fruit user in the sea), HoldBreath (head under water), Dazed (stunned), Fear (cowed),
--     Weak (under 25% HP)
--   * Happy on a level up next to you; Shout when a character casts a skill
-- A cutscene's held face (Faces.Set hold) wins over all of this.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Faces = require(Shared.Modules.Faces)
local Net = require(Shared.Modules.Net)
local GameConfig = require(Shared.Config.GameConfig)

local Ctl = {}

local RANGE = 90
local MAX = 24
local TICK = 0.1

local info = {} -- face owner model -> per-face timers

local function ownerOf(tagged)
	if tagged.Name == "VoxelBody" and tagged.Parent and tagged.Parent:IsA("Model") then
		return tagged.Parent
	end
	return tagged
end

local function headOf(m)
	return m:FindFirstChild("Head") or m:FindFirstChild("VoxelHead", true)
end

local function track(tagged)
	local m = ownerOf(tagged)
	if info[m] then
		return
	end
	info[m] = { nextBlink = os.clock() + math.random() * 3, nextLook = os.clock() + math.random() * 2, look = Vector2.zero, goal = Vector2.zero }
end

-- the face model closest to a world point (within r studs)
local function faceNear(pos, r)
	local best, bd = nil, r
	for m in pairs(info) do
		local h = m.Parent and headOf(m)
		if h then
			local d = (h.Position - pos).Magnitude
			if d < bd then
				best, bd = m, d
			end
		end
	end
	return best
end

local function stateFace(m, hum, head)
	local player = Players:GetPlayerFromCharacter(m)
	local srvNow = workspace:GetServerTimeNow()
	if hum and hum.Health <= 0 then
		return "Dead"
	end
	if player and player:GetAttribute("Drowning") then
		return "Drowning"
	end
	if head.Position.Y < GameConfig.SeaLevel - 0.4 and m:FindFirstChild("HumanoidRootPart") then
		return "HoldBreath"
	end
	if (hum and hum:GetAttribute("Stunned")) or (m:GetAttribute("DazedUntil") or 0) > srvNow then
		return "Dazed"
	end
	if (m:GetAttribute("FearUntil") or 0) > srvNow then
		return "Fear"
	end
	if hum and hum.MaxHealth > 0 and hum.Health / hum.MaxHealth < 0.25 then
		return "Weak"
	end
	return nil
end

local function step()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local cpos = cam.CFrame.Position
	local me = Players.LocalPlayer.Character
	-- the closest faces only
	local near = {}
	for m, i in pairs(info) do
		if not m.Parent then
			info[m] = nil
		elseif m:IsDescendantOf(workspace) then
			local h = headOf(m)
			local d = h and (h.Position - cpos).Magnitude
			if d and d < RANGE then
				table.insert(near, { m, i, h, d })
			end
		end
	end
	table.sort(near, function(a, b)
		return a[4] < b[4]
	end)
	local t = os.clock()
	for k = 1, math.min(MAX, #near) do
		local m, i, head = near[k][1], near[k][2], near[k][3]
		local hum = m:FindFirstChildOfClass("Humanoid")
		-- hurt
		if hum then
			local hp = hum.Health
			if i.hp and hp < i.hp - 0.5 and hp > 0 then
				local big = hum.MaxHealth > 0 and (i.hp - hp) >= hum.MaxHealth * 0.12
				Faces.Set(m, big and "Pain" or "Hurt")
			end
			i.hp = hp
		end
		Faces.SetAuto(m, stateFace(m, hum, head))
		-- blink
		if t >= i.nextBlink then
			Faces.Blink(m, 0.13)
			i.nextBlink = t + (math.random() < 0.15 and 0.3 or 2 + math.random() * 3.5)
		end
		-- glance
		if t >= i.nextLook then
			i.nextLook = t + 1.2 + math.random() * 2.8
			local r = math.random()
			i.target = nil
			if m == me and r < 0.5 then
				i.target = "camera"
			elseif r < 0.55 then
				-- the nearest other face within 25 studs
				local best, bd = nil, 25
				for _, o in ipairs(near) do
					if o[1] ~= m then
						local d = (o[3].Position - head.Position).Magnitude
						if d < bd then
							best, bd = o[3], d
						end
					end
				end
				i.target = best
			end
			if not i.target then
				i.goal = r < 0.75 and Vector2.new(math.random() * 2 - 1, math.random() - 0.5) or Vector2.zero
			end
		end
		if i.target then
			local at = i.target == "camera" and (cpos + cam.CFrame.LookVector * 60) or (typeof(i.target) == "Instance" and i.target.Parent and i.target.Position)
			if at then
				local v = head.CFrame:VectorToObjectSpace(at - head.Position)
				local len = v.Magnitude
				if len > 0.1 and v.Z < 0 then -- (only things in front of the face)
					i.goal = Vector2.new(math.clamp(v.X / len * 2.2, -1, 1), math.clamp(v.Y / len * 2.2, -1, 1))
				else
					i.goal = Vector2.zero
				end
			else
				i.target = nil
			end
		end
		-- eyes move in quick darts (saccades), not a slow slide
		i.look = i.look:Lerp(i.goal, 0.55)
		Faces.Look(m, i.look.X, i.look.Y)
		Faces.Step(m)
	end
end

function Ctl.Start()
	for _, x in ipairs(CollectionService:GetTagged("VoxelFace")) do
		track(x)
	end
	CollectionService:GetInstanceAddedSignal("VoxelFace"):Connect(track)
	Net.OnFX(function(kind, d)
		if type(d) ~= "table" then
			return
		end
		if kind == "LevelUp" and typeof(d.pos) == "Vector3" then
			local m = faceNear(d.pos, 6)
			if m then
				Faces.Set(m, "Happy")
			end
		elseif kind == "Skill" and typeof(d.char) == "Instance" and info[d.char] then
			Faces.Set(d.char, "Shout")
		end
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			local ok, err = pcall(step)
			if not ok then
				warn("[Faces]", err)
				task.wait(2)
			end
		end
	end)
end

return Ctl
