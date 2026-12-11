-- Pets (client): draws every player's active pet from the "Pet" attribute ("Species:stage:level:palette", pets v3)
-- and its filtered name from "PetName", and makes it follow its owner with a little hop. Purely local (no network
-- traffic per frame). Palette colours (Config/Pets PaletteColors) tint the model: voxel model parts carry a "Slot"
-- attribute (1 main coat, 2 second coat / markings, 3 accent); placeholder bodies use slot 1 + 3.
-- Low-poly placeholder bodies built from parts until ReplicatedStorage.Assets.Pets/<Species>_<stage> loads.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PetsCfg = require(ReplicatedStorage.Shared.Config.Pets)

local PetsCtl = {}
local folder = Instance.new("Folder")
folder.Name = "PetsFX"
folder.Parent = workspace
local active = {} -- player -> { model, key, pos }

local function part(m, shape, size, color, offset, material)
	local p = Instance.new("Part")
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	p:SetAttribute("Offset", offset)
	p.Parent = m
	return p
end

local function eyes(m, s, z, y, x)
	for _, side in ipairs({ -1, 1 }) do
		part(m, Enum.PartType.Ball, Vector3.new(0.35, 0.35, 0.35) * s, Color3.new(1, 1, 1), CFrame.new(side * x * s, y * s, z * s))
		part(m, Enum.PartType.Ball, Vector3.new(0.18, 0.18, 0.18) * s, Color3.new(0.05, 0.05, 0.08), CFrame.new(side * x * s, y * s, (z - 0.12) * s))
	end
end

local builders = {
	crab = function(m, sp, s)
		part(m, Enum.PartType.Ball, Vector3.new(2.2, 1.3, 1.8) * s, sp.color, CFrame.new())
		part(m, Enum.PartType.Ball, Vector3.new(1.6, 1.4, 1.5) * s, sp.accent, CFrame.new(0, 0.7 * s, 0.3 * s)) -- shell
		for _, side in ipairs({ -1, 1 }) do
			part(m, Enum.PartType.Ball, Vector3.new(0.8, 0.6, 0.6) * s, sp.color, CFrame.new(side * 1.3 * s, 0.1 * s, -0.8 * s))
		end
		eyes(m, s, -0.9, 0.6, 0.35)
	end,
	boar = function(m, sp, s)
		part(m, Enum.PartType.Ball, Vector3.new(1.8, 1.5, 2.6) * s, sp.color, CFrame.new())
		part(m, Enum.PartType.Ball, Vector3.new(1.2, 1.1, 1.1) * s, sp.color, CFrame.new(0, 0.2 * s, -1.4 * s))
		for _, side in ipairs({ -1, 1 }) do
			part(m, Enum.PartType.Block, Vector3.new(0.15, 0.15, 0.6) * s, sp.accent, CFrame.new(side * 0.35 * s, -0.1 * s, -2 * s) * CFrame.Angles(0.5, 0, 0))
		end
		eyes(m, s, -1.85, 0.45, 0.3)
	end,
	bird = function(m, sp, s)
		part(m, Enum.PartType.Ball, Vector3.new(1.3, 1.2, 1.7) * s, sp.color, CFrame.new())
		part(m, Enum.PartType.Block, Vector3.new(0.3, 0.25, 0.6) * s, sp.accent, CFrame.new(0, 0.1 * s, -1.05 * s))
		for _, side in ipairs({ -1, 1 }) do
			part(m, Enum.PartType.Block, Vector3.new(1.4, 0.12, 0.8) * s, sp.color:Lerp(Color3.new(0.6, 0.6, 0.65), 0.3), CFrame.new(side * 1.1 * s, 0.2 * s, 0.1 * s)):SetAttribute("Wing", side)
		end
		eyes(m, s, -0.7, 0.35, 0.3)
	end,
	puffer = function(m, sp, s)
		part(m, Enum.PartType.Ball, Vector3.new(1.8, 1.8, 1.8) * s, sp.color, CFrame.new())
		for i = 0, 9 do
			local a = i / 10 * math.pi * 2
			part(m, Enum.PartType.Block, Vector3.new(0.18, 0.18, 0.6) * s, sp.accent, CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -1 * s) * CFrame.Angles(0, 0, 0))
		end
		eyes(m, s, -0.85, 0.3, 0.4)
	end,
	lantern = function(m, sp, s)
		part(m, Enum.PartType.Ball, Vector3.new(1.4, 1.3, 2) * s, sp.color, CFrame.new())
		part(m, Enum.PartType.Block, Vector3.new(0.08, 0.08, 1) * s, sp.color, CFrame.new(0, 1 * s, -0.7 * s) * CFrame.Angles(0.8, 0, 0))
		local lure = part(m, Enum.PartType.Ball, Vector3.new(0.45, 0.45, 0.45) * s, sp.accent, CFrame.new(0, 1.3 * s, -1.2 * s), Enum.Material.Neon)
		local light = Instance.new("PointLight")
		light.Color = sp.accent
		light.Range = 10
		light.Parent = lure
		eyes(m, s, -0.95, 0.3, 0.35)
	end,
	serpent = function(m, sp, s)
		for i = 0, 4 do
			local k = 1 - i * 0.14
			part(m, Enum.PartType.Ball, Vector3.new(1.2, 1.2, 1.2) * s * k, i % 2 == 0 and sp.color or sp.color:Lerp(sp.accent, 0.25), CFrame.new(0, 0, i * 0.9 * s)):SetAttribute("Seg", i)
		end
		eyes(m, s, -0.55, 0.3, 0.3)
	end,
}

local function nameTag(m, name)
	local anchor = m:FindFirstChild("Body") or m:FindFirstChildWhichIsA("BasePart")
	if not anchor or not name or name == "" then
		return
	end
	local _, size = m:GetBoundingBox()
	local bb = Instance.new("BillboardGui")
	bb.Name = "PetName"
	bb.Size = UDim2.fromOffset(160, 22)
	bb.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.5 + 1, 0)
	bb.MaxDistance = 70
	bb.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.35
	t.Text = name
	t.Parent = bb
	bb.Parent = anchor
end

local function build(key)
	local species, stage, _, palStr = string.match(key, "^(%w+):(%d+):?(%d*):?([%d%.]*)")
	local sp = PetsCfg.ById[species or ""]
	if not sp then
		return nil
	end
	stage = tonumber(stage) or 1
	local cols = PetsCfg.PaletteColors(sp.id, PetsCfg.DecodePalette(palStr))
	local m = Instance.new("Model")
	m.Name = sp.id
	local custom = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("Pets")
	custom = custom and custom:FindFirstChild(sp.id .. "_" .. stage)
	if custom then
		local c = custom:Clone()
		m:SetAttribute("HalfHeight", c:GetAttribute("HalfHeight"))
		local pal = PetsCfg.DecodePalette(palStr)
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") then
				local keep, name = PetsCfg.LookPart(p.Name, pal) -- Duck: only the rolled hat / neckwear / face
				if keep then
					p.Name = name
				else
					p:Destroy()
				end
			end
		end
		-- pets v3: one voxel part can be several meshes (fixed colours + one per palette slot, same Name), so the
		-- hinge is taken from the box around every mesh of that part (else the pieces of a leg swing apart)
		local pivot = c:GetPivot()
		local box = {}
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") then
				local lo, hi = box[p.Name] and box[p.Name][1], box[p.Name] and box[p.Name][2]
				for _, sx in ipairs({ -0.5, 0.5 }) do
					for _, sy in ipairs({ -0.5, 0.5 }) do
						for _, sz in ipairs({ -0.5, 0.5 }) do
							local q = pivot:PointToObjectSpace((p.CFrame * CFrame.new(p.Size * Vector3.new(sx, sy, sz))).Position)
							lo = lo and lo:Min(q) or q
							hi = hi and hi:Max(q) or q
						end
					end
				end
				box[p.Name] = { lo, hi }
			end
		end
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanCollide = false
				p:SetAttribute("Offset", pivot:ToObjectSpace(p.CFrame))
				-- joint for the voxel part animation (see place): hip/shoulder at the top, wing root on the inner edge...
				local b = box[p.Name]
				local size, n = b[2] - b[1], p.Name
				local centre = (b[1] + b[2]) / 2
				local hinge = Vector3.zero
				if string.sub(n, 1, 3) == "Leg" or string.sub(n, 1, 3) == "Arm" then
					hinge = Vector3.new(0, size.Y / 2, 0)
				elseif string.sub(n, 1, 4) == "Wing" then
					local side = centre.X
					hinge = Vector3.new(side > 0 and -size.X / 2 or size.X / 2, 0, 0)
				elseif n == "Tail" then
					hinge = Vector3.new(0, 0, -size.Z / 2)
				end
				-- hinge was measured from the part's box centre; store it relative to this mesh
				p:SetAttribute("Hinge", p.CFrame:PointToObjectSpace(pivot:PointToWorldSpace(centre + hinge)))
				local slot = p:GetAttribute("Slot")
				if slot and cols[slot] then
					p.Color = cols[slot]
				end
				p.Parent = m
			end
		end
	else
		local s = 0.8 + (stage - 1) * 0.35
		builders[sp.shape](m, { color = cols[1], accent = cols[3] }, s)
	end
	m.Parent = folder
	return m, sp
end

-- voxel pet parts animate by name around their joint (Hinge): legs trot while moving, wings/fins flap,
-- tails wag, claws snip
local function partPose(name, t, move)
	local pre = string.sub(name, 1, 3)
	if pre == "Leg" then
		local s = (string.sub(name, -1) == "L") ~= (string.sub(name, 4, 4) == "B") and 1 or -1
		return CFrame.Angles(math.sin(t * 13) * 0.65 * move * s, 0, 0)
	elseif pre == "Arm" then
		return CFrame.Angles(0, math.sin(t * 3) * 0.12, 0)
	elseif string.sub(name, 1, 4) == "Wing" then
		local s = string.sub(name, -1) == "L" and 1 or -1
		return CFrame.Angles(0, 0, math.sin(t * 10) * (0.35 + 0.35 * move) * s)
	elseif name == "Tail" then
		return CFrame.Angles(0, math.sin(t * 5) * 0.4, 0)
	end
	return nil
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include

local function place(m, cf, t, move)
	move = move or 0
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			local off = p:GetAttribute("Offset") or CFrame.new()
			local hinge = p:GetAttribute("Hinge")
			if hinge then
				local pose = partPose(p.Name, t, move)
				if pose then
					off = off * CFrame.new(hinge) * pose * CFrame.new(-hinge)
				end
			end
			local wing = p:GetAttribute("Wing")
			if wing then
				off = off * CFrame.Angles(0, 0, wing * math.sin(t * 14) * 0.5)
			end
			local seg = p:GetAttribute("Seg")
			if seg then
				off = CFrame.new(math.sin(t * 4 - seg) * 0.4, 0, 0) * off
			end
			p.CFrame = cf * off
		end
	end
end

function PetsCtl.Start()
	-- Blender models arrive from the server a few seconds after join (AssetService): rebuild pets that still use placeholders
	task.spawn(function()
		local assets = ReplicatedStorage:WaitForChild("Assets", 120)
		local pets = assets and assets:WaitForChild("Pets", 120)
		if pets then
			pets.ChildAdded:Connect(function()
				for pl, a in pairs(active) do
					a.model:Destroy()
					active[pl] = nil
				end
			end)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		for _, pl in ipairs(Players:GetPlayers()) do
			local key = pl:GetAttribute("Pet")
			local petName = pl:GetAttribute("PetName")
			if key and petName then
				key = key .. "|" .. petName
			end
			local a = active[pl]
			if a and a.key ~= key then
				a.model:Destroy()
				active[pl] = nil
				a = nil
			end
			local root = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
			if key and root then
				if not a then
					local m, sp = build(key)
					if m then
						place(m, root.CFrame, t, 0)
						nameTag(m, petName)
						local st = tonumber(string.match(key, "^%w+:(%d+)")) or 1
						a = { model = m, key = key, pos = root.Position, sp = sp, flyer = sp.fly and sp.fly[st] or false }
						active[pl] = a
					end
				end
				if a then
					-- v0.24.14 (playtest): lazy follow like a real pet. It waits while you are close, trots after you when you
					-- get ~7 studs away (faster the further it is), stops ~4 studs short on its own side, faces where it
					-- walks and turns to look at you when it stops. (It used to stick to a spot that swung with your facing.)
					local flyer = a.flyer
					local half = a.model:GetAttribute("HalfHeight")
					local flat = Vector3.new(a.pos.X - root.Position.X, 0, a.pos.Z - root.Position.Z)
					local dist = flat.Magnitude
					if a.moving then
						a.moving = dist > 4
					else
						a.moving = dist > 7
					end
					local side = dist > 0.05 and flat.Unit or -root.CFrame.LookVector
					local target = a.moving and (root.Position + side * 3.8) or a.pos
					local step = Vector3.new(target.X - a.pos.X, 0, target.Z - a.pos.Z)
					local ownerV = root.AssemblyLinearVelocity
					local speed = math.max(Vector3.new(ownerV.X, 0, ownerV.Z).Magnitude * 1.05, dist * 2.2, 6)
					local move = step.Magnitude > 0.01 and step.Unit * math.min(step.Magnitude, speed * dt) or Vector3.zero
					local nxt = a.pos + move
					local y
					if flyer then
						y = root.Position.Y + 2.5
					else
						groundParams.FilterDescendantsInstances = { workspace:FindFirstChild("World"), workspace:FindFirstChild("Handmade") }
						local hit = workspace:Raycast(Vector3.new(nxt.X, root.Position.Y + 8, nxt.Z), Vector3.new(0, -24, 0), groundParams)
						y = hit and (hit.Position.Y + (half or 1.2)) or (root.Position.Y + (half and (half - 2.9) or -1.6))
					end
					a.pos = Vector3.new(nxt.X, a.pos.Y + (y - a.pos.Y) * math.clamp(dt * 12, 0, 1), nxt.Z)
					if dist > 60 then
						a.pos = root.Position + side * 3.8
					end
					local walking = move.Magnitude > 0.02
					-- facing: along the walk, else toward the owner (smoothly)
					local faceDir = walking and move or Vector3.new(root.Position.X - a.pos.X, 0, root.Position.Z - a.pos.Z)
					if faceDir.Magnitude > 0.01 then
						local want = math.atan2(-faceDir.X, -faceDir.Z)
						a.yaw = a.yaw or want
						local diff = (want - a.yaw + math.pi) % (2 * math.pi) - math.pi
						a.yaw += diff * math.clamp(dt * 8, 0, 1)
					end
					local gait = walking and math.clamp(move.Magnitude / math.max(dt, 1e-3) / 8, 0.3, 1) or 0
					local hop = flyer and math.sin(t * 3) * 0.4 or math.abs(math.sin(t * 10)) * 0.5 * gait
					local cf = CFrame.new(a.pos + Vector3.new(0, hop, 0)) * CFrame.Angles(0, a.yaw or 0, 0)
					place(a.model, cf, t, gait)
				end
			end
		end
		for pl, a in pairs(active) do
			if not pl.Parent then
				a.model:Destroy()
				active[pl] = nil
			end
		end
	end)
end

return PetsCtl
