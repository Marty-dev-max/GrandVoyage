-- WaterFX (0.1.331, owner: "a splash whenever something goes into the water"). Client-only and cosmetic, so every
-- client sees every splash without a network message:
--  * a scan every SCAN s finds loose (unanchored) parts near the camera crossing the sea surface on the way down
--    (players, monsters, NPCs, crates, ship debris...), one splash per assembly (cooldown), sized by fall speed and
--    mass: VFX.Splash crown + column, a ring of wave crests (Wake.Ripple), froth, a splash / plunge sound;
--  * `WaterFX.Splash(pos, power)` for code that knows better (Swim's leap out of the water);
--  * `WaterFX.Bubbles(pos, n, spread)` = a burst of rising bubbles (Swim kicks, fruit users gulping for air).
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Tex = require(ReplicatedStorage.Shared.Config.Textures)

local WaterFX = {}

local SEA = GameConfig.SeaLevel
local SCAN = 0.06 -- seconds between scans
local NEAR = 170 -- half size of the scanned square around the camera
local BAND_UP, BAND_DOWN = 3, 7 -- scanned slab above / below the surface (fast fallers cross a lot per scan)
local MIN_FALL = 15 -- studs/s downward before anything splashes (a dive from the surface is 11)
local COOLDOWN = 1.2

local cool = setmetatable({}, { __mode = "k" }) -- assembly root part -> time it may splash again
local overlap, landRay
local overlapAt = 0
local bubblePart, bubbleAtt, bubbles
local VFX, Wake, Audio

local function excluded()
	local list = {}
	for _, name in ipairs({ "World", "Ships", "ClientFX", "VoxelFX", "GVWake", "GVHeldOars", "VoxelSea", "OceanFX", "GVUnderwaterFX", "ReadabilityFX", "GVBubbles", "Handmade", "VoxelTerrainTest" }) do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	return list
end

-- is there water here, or a beach / dock / reef just under the surface? 0.1.348 (owner: no splash when you set out
-- in a boat): a ship's deck / hull counts as "not water" too, so stepping, sitting or being placed aboard never splashes
local function openWater(x, z)
	local list = {}
	for _, name in ipairs({ "World", "Handmade", "VoxelTerrainTest", "Ships" }) do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	landRay.FilterDescendantsInstances = list
	local hit = workspace:Raycast(Vector3.new(x, SEA + 12, z), Vector3.new(0, -14, 0), landRay)
	if not hit then
		return true
	end
	local m = hit.Instance
	local ships = workspace:FindFirstChild("Ships")
	if ships and m:IsDescendantOf(ships) then
		return false
	end
	return m.Material == Enum.Material.Water or (m.Parent ~= nil and m.Parent.Name == "Ocean")
end

function WaterFX.Bubbles(pos, n, spread)
	if not bubbles then
		return
	end
	bubbleAtt.WorldPosition = pos
	bubbles.SpreadAngle = Vector2.new(spread or 60, spread or 60)
	bubbles:Emit(n or 8)
end

-- power ~0.2 (a hop in) .. 1 (a dive off a mast) .. 2 (a boulder); opts.silent = no sound (a cutscene times its own)
function WaterFX.Splash(pos, power, opts)
	power = math.clamp(power or 0.5, 0.1, 2.2)
	local at = Vector3.new(pos.X, SEA, pos.Z)
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - at).Magnitude > NEAR * 2 then
		return
	end
	VFX = VFX or require(script.Parent.VFX)
	Wake = Wake or require(script.Parent.Wake)
	Audio = Audio or require(script.Parent.Audio)
	pcall(VFX.Splash, at, 3 + power * 6)
	Wake.Ripple(at, 3 + power * 7, 0.25 + power * 0.35)
	if power > 0.7 then
		task.delay(0.22, function()
			Wake.Ripple(at, 2 + power * 4, 0.2 + power * 0.2)
		end)
	end
	Wake.Froth(at, 3 + math.floor(power * 5), 1 + power * 1.5)
	WaterFX.Bubbles(at - Vector3.new(0, 1.5 + power, 0), 6 + math.floor(power * 10), 50)
	if opts and opts.silent then
		return
	end
	Audio.Play(power > 0.75 and "WaterPlunge" or "Splash", { pos = at, volume = math.clamp(0.45 + power * 0.4, 0.4, 1.2), pitch = math.clamp(1.25 - power * 0.25, 0.75, 1.25) })
end

local function scan(now)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local c = cam.CFrame.Position
	-- 0.1.340 (lag pass): the exclude list is rebuilt every 2 s, not on each of the ~16 scans a second
	if now >= overlapAt then
		overlapAt = now + 2
		overlap.FilterDescendantsInstances = excluded()
	end
	local mid = SEA + (BAND_UP - BAND_DOWN) / 2
	local parts = workspace:GetPartBoundsInBox(CFrame.new(c.X, mid, c.Z), Vector3.new(NEAR * 2, BAND_UP + BAND_DOWN, NEAR * 2), overlap)
	local seen = {}
	for _, p in ipairs(parts) do
		if p.Anchored then
			continue
		end
		local root = p.AssemblyRootPart or p
		if seen[root] or (cool[root] and now < cool[root]) then
			continue
		end
		seen[root] = true
		local v = root.AssemblyLinearVelocity
		if v.Y > -MIN_FALL then
			continue
		end
		-- the leading edge must be at / under the surface and the centre still near it (not deep under already)
		local rp = root.Position
		if rp.Y > SEA + 4 or rp.Y < SEA - BAND_DOWN then
			continue
		end
		if not openWater(rp.X, rp.Z) then
			cool[root] = now + 0.4
			continue
		end
		cool[root] = now + COOLDOWN
		local mass = math.clamp(root.AssemblyMass, 0.2, 400)
		local fall = math.clamp((-v.Y - MIN_FALL) / 45, 0, 1.4)
		local power = (0.25 + fall) * math.clamp((mass / 12) ^ 0.35, 0.45, 1.8)
		WaterFX.Splash(rp, power)
	end
end

function WaterFX.Start()
	overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.MaxParts = 400
	landRay = RaycastParams.new()
	landRay.FilterType = Enum.RaycastFilterType.Include
	bubblePart = Instance.new("Part")
	bubblePart.Name = "GVBubbles"
	bubblePart.Anchored = true
	bubblePart.CanCollide = false
	bubblePart.CanQuery = false
	bubblePart.CanTouch = false
	bubblePart.Transparency = 1
	bubblePart.Size = Vector3.one * 0.2
	bubblePart.CFrame = CFrame.new(0, -400, 0)
	bubbleAtt = Instance.new("Attachment")
	bubbleAtt.Parent = bubblePart
	bubbles = Instance.new("ParticleEmitter")
	bubbles.Texture = Tex.bubble
	bubbles.Enabled = false
	bubbles.Rate = 0
	bubbles.Lifetime = NumberRange.new(0.7, 1.5)
	bubbles.Speed = NumberRange.new(2, 6)
	bubbles.Acceleration = Vector3.new(0, 9, 0)
	bubbles.Drag = 2.5
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(0.5, 0.32, 0.12), NumberSequenceKeypoint.new(1, 0.2) })
	bubbles.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.8, 0.3), NumberSequenceKeypoint.new(1, 1) })
	bubbles.LightEmission = 0.3
	bubbles.Parent = bubbleAtt
	bubblePart.Parent = workspace
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < SCAN then
			return
		end
		acc = 0
		scan(os.clock())
	end)
end

return WaterFX
