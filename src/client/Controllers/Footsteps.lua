-- Footsteps (client, v0.25.1, owner: world juice): little puffs of dust at the feet of anyone running on the ground
-- (in the ground's own color, sand / dirt / grass...), and water splashes around anyone swimming at the surface.
-- Every character near the camera, a few times a second; Settings quality scales it through Controllers/Voxels.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Voxels = require(script.Parent.Voxels)
local Audio = require(script.Parent.Audio)

-- v0.25.16 (owner): footstep sounds by ground (our step replaces Roblox's default running tap)
local STEP = {
	[Enum.Material.Grass] = "StepGrass", [Enum.Material.LeafyGrass] = "StepGrass", [Enum.Material.Ground] = "StepGrass",
	[Enum.Material.Mud] = "StepGrass", [Enum.Material.Wood] = "StepWood", [Enum.Material.WoodPlanks] = "StepWood",
	[Enum.Material.Sand] = "StepSand", [Enum.Material.Sandstone] = "StepSand",
}

local FS = {}
local RANGE = 110
local last = {} -- character -> clock of the last puff (swimming / no feet)
-- 0.1.47 (owner): a step sounds when a FOOT lands (walk clip = 0.9 s a step), not on a speed timer. Each foot's
-- height in root space: armed once it rose ARM above its lowest point, then falling faster than DESC studs/s, and the
-- step is the moment the fall stops (slower than SLOW): the heel strike, not mid-stance.
local ARM, DESC, SLOW, RELAX = 0.18, 1.0, 0.35, 0.4
local feet = {} -- character -> { LeftFoot = { base, armed }, RightFoot = ... }
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local WATER1, WATER2 = Color3.fromRGB(225, 245, 255), Color3.fromRGB(140, 205, 240)

-- 0.1.391 (owner: every action has a sound): our jump / land / climb / swim-stroke sounds replace Roblox's default
-- character sounds (RbxCharacterSounds puts them in the root; muted here like Running). Heard near the mover only.
local MUTE = { Jumping = true, Landing = true, Climbing = true, Swimming = true, Splash = true }
local LAND_SPEED = 28 -- studs/s of fall before a landing makes a thud (a hop down a step stays quiet)
local hooked = {} -- character -> { fall = lowest Y velocity in this fall }
local stroke = {} -- character -> clock of the last swim stroke sound
local function mute(s)
	if s:IsA("Sound") and MUTE[s.Name] then
		s.Volume = 0
	end
end
local function hook(char, hum, root)
	local st = { fall = 0 }
	hooked[char] = st
	for _, s in ipairs(root:GetChildren()) do
		mute(s)
	end
	root.ChildAdded:Connect(mute)
	hum.StateChanged:Connect(function(old, new)
		if new == Enum.HumanoidStateType.Jumping then
			Audio.Play3D("Jump", root)
		elseif new == Enum.HumanoidStateType.Climbing then
			Audio.Play3D("ClimbRustle", root)
		elseif new == Enum.HumanoidStateType.Landed and old == Enum.HumanoidStateType.Freefall then
			local fall = st.fall
			st.fall = 0
			if fall < -LAND_SPEED then
				Audio.Play3D("Land", root, { volume = math.clamp(-fall / 60, 0.6, 1.3) })
			end
		end
	end)
end

-- one footstep at `at` (the landing foot): ground sound + a puff of dust in the ground's color
local function step(pl, char, hum, root, at, v, speed)
	if hum.FloorMaterial == Enum.Material.Air or hum.FloorMaterial == Enum.Material.Water then
		return
	end
	params.FilterDescendantsInstances = { char }
	local hit = workspace:Raycast(Vector3.new(at.X, root.Position.Y, at.Z), Vector3.new(0, -6, 0), params)
	if not hit or not hit.Instance or hit.Material == Enum.Material.Water then
		return
	end
	local running = root:FindFirstChild("Running")
	if running and running:IsA("Sound") then
		running.Volume = 0
	end
	Audio.Play(STEP[hit.Material] or "StepStone", { pos = hit.Position, volume = pl == Players.LocalPlayer and 1 or 0.6 })
	local c = hit.Instance.Color:Lerp(Color3.fromRGB(235, 225, 200), 0.4)
	local back = speed > 0.1 and Vector3.new(-v.X, 0, -v.Z).Unit * 0.8 or Vector3.zero
	Voxels.Pixels(hit.Position + back + Vector3.new(0, 0.25, 0), { count = speed > 22 and 6 or 3, colors = { c, c:Lerp(Color3.new(1, 1, 1), 0.25) }, size = 0.32, speed = 2.5, up = 1.5, gravity = 3, life = 0.45, glow = 0, spread = 0.9 })
end

function FS.Start()
	RunService.Heartbeat:Connect(function()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local now = os.clock()
		local dt = now - (FS.lastTick or now)
		FS.lastTick = now
		for _, pl in ipairs(Players:GetPlayers()) do
			local char = pl.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if root and hum and hum.Health > 0 and (root.Position - cam.CFrame.Position).Magnitude < RANGE then
				local v = root.AssemblyLinearVelocity
				local speed = Vector3.new(v.X, 0, v.Z).Magnitude
				local swimming = hum:GetState() == Enum.HumanoidStateType.Swimming
				local hk = hooked[char]
				if not hk then
					hook(char, hum, root)
					hk = hooked[char]
				end
				if v.Y < hk.fall then
					hk.fall = v.Y -- fastest fall so far (reset on landing)
				end
				if swimming and speed > 6 and now - (stroke[char] or 0) > 0.9 then
					stroke[char] = now
					Audio.Play3D("SwimStroke", Vector3.new(root.Position.X, (GameConfig.SeaLevel or 0) + 0.3, root.Position.Z), { volume = pl == Players.LocalPlayer and 1 or 0.6 })
				end
				local lf, rf = char:FindFirstChild("LeftFoot"), char:FindFirstChild("RightFoot")
				if swimming or not (lf and rf) then
					local gap = swimming and 0.28 or math.clamp(3.2 / math.max(speed, 1), 0.16, 0.35)
					if speed > 10 and now - (last[char] or 0) > gap then
						last[char] = now
						if swimming then
							local y = GameConfig.SeaLevel or 0
							local at = Vector3.new(root.Position.X, y + 0.3, root.Position.Z) - v.Unit * 1.2
							Voxels.Pixels(at, { count = 7, colors = { WATER1, WATER2 }, size = 0.3, speed = 5, up = 6, gravity = 22, life = 0.5, glow = 0.2, spread = 1.4 })
						else
							step(pl, char, hum, root, root.Position, v, speed)
						end
					end
				else
					local st = feet[char]
					if not st then
						st = {}
						feet[char] = st
					end
					for _, foot in ipairs({ lf, rf }) do
						local y = root.CFrame:PointToObjectSpace(foot.Position).Y
						local f = st[foot.Name]
						if not f then
							f = { base = y, y = y, vy = 0 }
							st[foot.Name] = f
						end
						if dt > 0 then
							f.vy = f.vy * 0.5 + (y - f.y) / dt * 0.5
						end
						f.y = y
						f.base = math.min(f.base + RELAX * dt, y) -- lowest point, drifting up slowly (crouch, slopes)
						if y > f.base + ARM then
							f.armed = true
						end
						if f.armed and f.vy < -DESC then
							f.falling = true
						elseif f.falling and f.vy > -SLOW then
							f.armed, f.falling = false, false
							if speed > 4 then
								step(pl, char, hum, root, foot.Position, v, speed)
							end
						end
					end
				end
			end
		end
		for char in pairs(feet) do
			if not char.Parent then
				feet[char] = nil
			end
		end
		for char in pairs(last) do
			if not char.Parent then
				last[char] = nil
			end
		end
		for char in pairs(hooked) do
			if not char.Parent then
				hooked[char], stroke[char] = nil, nil
			end
		end
	end)
end

return FS
