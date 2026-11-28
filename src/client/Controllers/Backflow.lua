-- Backflow (0.1.32, owner: the falls up Backflow Peak must look like rushing water, the wall wrapped in soft mist):
--  * foam streaks: a pool of white blocks racing UP the canyon falls (from the sea to the summit pass) along the
--    invisible ReverseWater ramp part WorldBuilder leaves tagged, only while the camera is near the mountain;
--  * wall mist: every WallMist anchor part (WorldBuilder, along the Crimson Wall + round Backflow Peak) gets a few
--    soft mist sprites on BillboardGuis that drift slowly along the wall.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Textures = require(ReplicatedStorage.Shared.Config.Textures)

local Backflow = {}

local POOL = 110
local NEAR = 4200 -- camera distance to the ramp middle that runs the streaks
local FOAM = { Color3.fromRGB(244, 252, 255), Color3.fromRGB(214, 240, 252), Color3.fromRGB(176, 224, 246) }

local folder
local streaks = {}
local ramp -- the ReverseWater part
local parked = false

-- the wall mist: soft sprites on BillboardGuis (camera-facing, any distance) spread along each WallMist anchor part
local mists = {} -- { gui, base = Vector3 offset, phase, sway }
local function dressMist(p)
	if not p:IsA("BasePart") or p:GetAttribute("Dressed") then
		return
	end
	p:SetAttribute("Dressed", true)
	local rnd = Random.new(p:GetAttribute("Seed") or 1)
	local l = p.Size.X
	local along, out = p.CFrame.RightVector, p.CFrame.LookVector
	local n = math.max(2, math.floor(l / 140))
	for i = 1, n do
		local g = Instance.new("BillboardGui")
		g.Name = "MistSprite"
		local w = rnd:NextNumber(540, 830) -- tested in Play: smaller sprites read as specks from the sea
		g.Size = UDim2.new(w, 0, w * rnd:NextNumber(0.45, 0.6), 0)
		g.LightInfluence = 0.6
		g.MaxDistance = math.huge
		g.AlwaysOnTop = false
		g.Adornee = p
		local base = along * ((i - 0.5) / n - 0.5) * l + Vector3.new(0, rnd:NextNumber(-35, 45), 0) + out * rnd:NextNumber(-70, 70)
		g.StudsOffsetWorldSpace = base
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.Image = Textures.mist_blob
		img.ImageTransparency = rnd:NextNumber(0.13, 0.33)
		img.ImageColor3 = Color3.fromRGB(255, 255, 255):Lerp(Color3.fromRGB(214, 226, 242), rnd:NextNumber(0, 0.6))
		img.Rotation = rnd:NextNumber(-8, 8)
		img.Parent = g
		g.Parent = p
		table.insert(mists, { gui = g, base = base, along = along, phase = rnd:NextNumber(0, 6.28), sway = rnd:NextNumber(20, 50) })
	end
end

local function build()
	folder = Instance.new("Folder")
	folder.Name = "GVBackflow"
	folder.Parent = workspace
	for i = 1, POOL do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = FOAM[(i % #FOAM) + 1]
		p.Size = Vector3.new(math.random(6, 14), math.random(15, 30) / 10, math.random(30, 80))
		p.CFrame = CFrame.new(0, -5000, 0)
		p.Parent = folder
		streaks[i] = { part = p, t = math.random(), v = math.random() * 2 - 1, speed = math.random(90, 150), lift = math.random(25, 40) / 10 }
	end
end

local function step(dt)
	if not ramp or not ramp.Parent then
		return
	end
	local cam = workspace.CurrentCamera
	local mid = ramp.Position
	if (cam.CFrame.Position - mid).Magnitude > NEAR then
		if not parked then
			parked = true
			local parts, cfs = {}, {}
			for _, s in ipairs(streaks) do
				table.insert(parts, s.part)
				table.insert(cfs, CFrame.new(0, -5000, 0))
			end
			workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end
		return
	end
	parked = false
	local len = ramp.Size.Z
	local half = ramp.Size.X / 2 - 8
	local cf = ramp.CFrame
	local parts, cfs = {}, {}
	for _, s in ipairs(streaks) do
		s.t += s.speed * dt / len
		if s.t > 1 then
			s.t -= 1
			s.v = math.random() * 2 - 1
		end
		-- local -Z runs up the ramp (its CFrame looks at the summit end)
		table.insert(parts, s.part)
		table.insert(cfs, cf * CFrame.new(s.v * half, s.lift, len / 2 - s.t * len))
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

function Backflow.Start()
	build()
	local function onRamp(p)
		if p:IsA("BasePart") then
			ramp = p
		end
	end
	for _, p in ipairs(CollectionService:GetTagged("ReverseWater")) do
		onRamp(p)
	end
	CollectionService:GetInstanceAddedSignal("ReverseWater"):Connect(onRamp)
	for _, p in ipairs(CollectionService:GetTagged("WallMist")) do
		dressMist(p)
	end
	CollectionService:GetInstanceAddedSignal("WallMist"):Connect(dressMist)
	RunService.Heartbeat:Connect(step)
	-- slow drift along the wall (5 Hz is plenty for fog)
	task.spawn(function()
		while true do
			task.wait(0.2)
			local t = os.clock()
			for i = #mists, 1, -1 do
				local m = mists[i]
				if m.gui.Parent then
					m.gui.StudsOffsetWorldSpace = m.base + m.along * math.sin(t * 0.04 + m.phase) * m.sway
				else
					table.remove(mists, i)
				end
			end
		end
	end)
end

return Backflow
