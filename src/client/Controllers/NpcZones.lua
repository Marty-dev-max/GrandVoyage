-- NpcZones (v0.25.112, owner reference: a glowing ring on the ground, walk in and the window opens): every NPC with a
-- ZoneColor attribute (shop roles, WorldBuilder.ZONE_ROLES) gets a ring of neon blocks in its color around it. Stepping
-- into the ring asks the server ("ZoneEnter"), which checks the distance and opens the same window the old "Talk"
-- prompt did. Leave the ring and walk in again to reopen. Rings near the camera spin slowly and breathe.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local UI = require(script.Parent.Parent.UI.UIKit)

local NpcZones = {}

local RADIUS = 7 -- = WorldBuilder.ZONE_RADIUS
local BLOCKS = 30
local ANIM_RANGE = 140

local folder
local zones = {} -- { model, role, center, parts = {}, cfs = {}, glow }

local function build(m)
	local color = m:GetAttribute("ZoneColor")
	local role = m:GetAttribute("Role")
	if typeof(color) ~= "Color3" or type(role) ~= "string" then
		return
	end
	for _, z in ipairs(zones) do
		if z.model == m then
			return
		end
	end
	local root = m.PrimaryPart or m:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local center = root.Position - Vector3.new(0, 2.6 - 1.0, 0) -- feet + a hair above the NPC's glow disc
	local z = { model = m, role = role, center = center, root = root, rootAt = root.Position, parts = {}, inside = false }
	for i = 1, BLOCKS do
		local p = Instance.new("Part")
		p.Name = "ZoneBlock"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Size = (i % 2 == 0) and Vector3.new(0.9, 0.25, 0.9) or Vector3.new(0.55, 0.2, 0.55)
		p.Transparency = 0.15
		p.Parent = folder
		z.parts[i] = p
	end
	local glow = Instance.new("Part")
	glow.Name = "ZoneGlow"
	glow.Shape = Enum.PartType.Cylinder
	glow.Anchored, glow.CanCollide, glow.CanQuery, glow.CanTouch, glow.CastShadow = true, false, false, false, false
	glow.Material = Enum.Material.Neon
	glow.Color = color
	glow.Transparency = 0.88
	glow.Size = Vector3.new(0.08, RADIUS * 2, RADIUS * 2)
	glow.CFrame = CFrame.new(center - Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	glow.Parent = folder
	z.glow = glow
	z.place = function(t)
		local cfs = {}
		for i = 1, BLOCKS do
			local a = (i / BLOCKS) * math.pi * 2 + t * 0.35
			local pos = z.center + Vector3.new(math.cos(a) * RADIUS, 0.04 * math.sin(t * 2 + i), math.sin(a) * RADIUS)
			cfs[i] = CFrame.new(pos) * CFrame.Angles(0, -a, 0)
		end
		workspace:BulkMoveTo(z.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	z.place(0)
	table.insert(zones, z)
	m.Destroying:Connect(function()
		for i, zz in ipairs(zones) do
			if zz == z then
				table.remove(zones, i)
				break
			end
		end
		for _, p in ipairs(z.parts) do
			p:Destroy()
		end
		glow:Destroy()
	end)
end

-- 0.1.64 (owner reference: a classic RPG quest marker): quest givers (attribute QuestGiver) wear a big yellow "!"
-- over the head that bobs gently, instead of a ring on the ground
-- 0.1.79 (owner): the "!" is VOXEL now: glowing neon cubes that turn slowly, glowing pixel motes drift up from it,
-- and a PointLight inside it is the NPC's own light source (the NPC under it stays easy to see at night)
local MARK = { "XX", "XX", "XX", "XX", "XX", "..", "XX" } -- top to bottom, 2 cells wide (and 2 deep)
local CELL = 0.38
local Textures = require(game:GetService("ReplicatedStorage").Shared.Config.Textures)
local marks = {}
local function questMark(m)
	local root = m:GetAttribute("QuestGiver") and (m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart)
	if not root or marks[m] then
		return
	end
	local model = Instance.new("Model")
	model.Name = "QuestMark"
	local center = Instance.new("Part")
	center.Name = "Core"
	center.Anchored, center.CanCollide, center.CanQuery, center.CanTouch, center.CastShadow = true, false, false, false, false
	center.Transparency = 1
	center.Size = Vector3.new(CELL * 2.6, CELL * #MARK, CELL * 2.6) -- the motes rise out of this volume
	center.Parent = model
	model.PrimaryPart = center
	local h = #MARK
	for row, line in ipairs(MARK) do
		for col = 1, #line do
			if string.sub(line, col, col) == "X" then
				for d = 1, 2 do
					local p = Instance.new("Part")
					p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
					p.Material = Enum.Material.Neon
					-- pixel shading: bright top, warmer amber toward the bottom, the dot a touch deeper
					local k = (row - 1) / (h - 1)
					p.Color = Color3.fromRGB(255, 244, 150):Lerp(Color3.fromRGB(255, 170, 20), k)
					if (col + d + row) % 2 == 0 then
						p.Color = p.Color:Lerp(Color3.fromRGB(255, 255, 255), 0.12)
					end
					p.Size = Vector3.new(CELL, CELL, CELL)
					p.CFrame = CFrame.new((col - 1.5) * CELL, ((h + 1) / 2 - row) * CELL, (d - 1.5) * CELL)
					p.Parent = model
				end
			end
		end
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 210, 90)
	light.Brightness = 2.2
	light.Range = 16
	light.Shadows = false
	light.Parent = center
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = Textures.px_square
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 240, 140), Color3.fromRGB(255, 170, 30))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.05) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.7, 0.3), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(1.2, 2)
	pe.Rate = 7
	pe.Speed = NumberRange.new(0.6, 1.4)
	pe.SpreadAngle = Vector2.new(60, 60)
	pe.Acceleration = Vector3.new(0, 0.8, 0)
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	pe.Rotation = NumberRange.new(0, 0)
	pe.Parent = center
	pe.EmissionDirection = Enum.NormalId.Top
	model.Parent = folder
	marks[m] = { model = model, root = root }
	m.Destroying:Connect(function()
		marks[m] = nil
		model:Destroy()
	end)
end

function NpcZones.Start()
	folder = Instance.new("Folder")
	folder.Name = "NpcZones"
	folder.Parent = workspace
	for _, m in ipairs(CollectionService:GetTagged("NPC")) do
		build(m)
		questMark(m)
	end
	CollectionService:GetInstanceAddedSignal("NPC"):Connect(function(m)
		task.defer(build, m)
		task.defer(questMark, m)
	end)
	task.spawn(function()
		while true do
			local t = os.clock()
			for m, mk in pairs(marks) do
				if mk.root.Parent then
					-- 0.1.82 (owner: big NPCs swallowed the mark): float it 2.6 studs over the model's top (re-measured
					-- every 2 s: voxel bodies and hats arrive late), never lower than the old 7.6
					if t >= (mk.measureAt or 0) then
						mk.measureAt = t + 2
						local ok, box, size = pcall(m.GetBoundingBox, m)
						mk.lift = ok and math.clamp(box.Position.Y + size.Y / 2 - mk.root.Position.Y + 2.6, 7.6, 16) or 7.6
					end
					mk.model:PivotTo(CFrame.new(mk.root.Position + Vector3.new(0, mk.lift + math.sin(t * 2.2 + #m.Name) * 0.25, 0)) * CFrame.Angles(0, t * 1.4, 0))
				end
			end
			task.wait(1 / 30)
		end
	end)
	local busy = false
	task.spawn(function()
		while true do
			task.wait(0.05)
			local t = os.clock()
			local cam = workspace.CurrentCamera
			local char = Players.LocalPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			for _, z in ipairs(zones) do
				-- 0.1.42-remake: follow the NPC if the server moves it (a map placed after we saw it)
				if (z.root.Position - z.rootAt).Magnitude > 0.5 then
					z.rootAt = z.root.Position
					z.center = z.rootAt - Vector3.new(0, 2.6 - 1.0, 0)
					z.glow.CFrame = CFrame.new(z.center - Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2)
					z.place(t)
				end
				if cam and (cam.CFrame.Position - z.center).Magnitude < ANIM_RANGE then
					z.place(t)
					z.glow.Transparency = 0.86 + 0.06 * math.sin(t * 2.4)
				end
				local inside = false
				if root and hum and hum.Health > 0 then
					local d = root.Position - z.center
					inside = Vector2.new(d.X, d.Z).Magnitude <= RADIUS and math.abs(d.Y) < 8
				end
				if inside and not z.inside then
					z.enterAt, z.done, z.nextTry = t, false, 0
				end
				-- the server may still see us outside the ring for a moment (replication), so a refusal retries for 2 s
				if inside and not z.done and not busy and t - z.enterAt < 2 and t >= z.nextTry and not UI.AnyOpen() then
					busy, z.nextTry = true, t + 0.6
					task.spawn(function()
						local ok, res = pcall(Net.Request, "ZoneEnter", { role = z.role })
						if ok and type(res) == "table" and res.ok then
							z.done = true
						end
						busy = false
					end)
				end
				z.inside = inside
			end
		end
	end)
end

return NpcZones
