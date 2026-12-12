-- Trees (client, 0.1.470-remake): the look of tree chopping (Services/TreeService owns the rules, GameConfig.Trees).
--   TreeHit  { model, pos, dir, k?, safe? }  shake (GrassField.Kick), wood chips toward the chopper, falling leaves, chop
--   TreeFell { model, base, dir, h }         a local copy of the tree topples toward `dir` (eases in like a real fall),
--                                            thuds, bursts into voxel blocks and fades; the server already hid the real one
--   TreeGrow { model, base, h }              a local copy grows out of the stump (overshoot), then the real one shows
--   LogPick  { pos }                         a little puff where a log was picked up
-- Log pickups (server parts tagged "LogDrop") are dressed with the Log item's own voxel model (Modules/ItemModels),
-- kept on the physics body every frame; the plain body is hidden locally.
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local ItemDB = require(Shared.Modules.ItemDB)
local ItemModels = require(Shared.Modules.ItemModels)
local Voxels = require(script.Parent.Voxels)
local Audio = require(script.Parent.Audio)
local GrassField = require(script.Parent.GrassField)

local Trees = {}

local UP = Vector3.yAxis
local BARK = { Color3.fromRGB(120, 80, 48), Color3.fromRGB(150, 104, 64), Color3.fromRGB(222, 182, 128) }
local LEAF = {
	BroadTree = { Color3.fromRGB(96, 160, 70), Color3.fromRGB(70, 130, 58) },
	Pine = { Color3.fromRGB(52, 110, 70), Color3.fromRGB(40, 90, 60) },
	Palm = { Color3.fromRGB(110, 170, 70), Color3.fromRGB(150, 190, 80) },
}

local fx = workspace:FindFirstChild("GVTreeFX")

local function folder()
	if not fx or not fx.Parent then
		fx = Instance.new("Folder")
		fx.Name = "GVTreeFX"
		fx.Parent = workspace
	end
	return fx
end

local function leafOf(model)
	return LEAF[model and model:GetAttribute("Kind") or ""] or LEAF.BroadTree
end

-- the tree's own parts (not the stump), each with the look it had standing
local function treeParts(model)
	local out = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "TreeStump" and not d:IsDescendantOf(model:FindFirstChild("TreeStump") or d) then
			table.insert(out, d)
		end
	end
	return out
end

-- a local, anchored, non-colliding copy of the visible tree parts (look from GVTr when the server already hid them)
local function copyTree(model)
	local m = Instance.new("Model")
	m.Name = "TreeCopy"
	local parts = {}
	for _, p in ipairs(treeParts(model)) do
		local tr = p:GetAttribute("GVTr")
		if tr == nil then
			tr = p.Transparency
		end
		if tr < 0.99 then
			local ok, c = pcall(function()
				return p:Clone()
			end)
			if ok and c then
				for _, ch in ipairs(c:GetChildren()) do
					if not (ch:IsA("Decal") or ch:IsA("Texture") or ch:IsA("SurfaceAppearance") or ch:IsA("SpecialMesh")) then
						ch:Destroy()
					end
				end
				c.Transparency = tr
				c.Anchored = true
				c.CanCollide = false
				c.CanQuery = false
				c.CanTouch = false
				c:SetAttribute("GVTr", nil)
				c:SetAttribute("GVCc", nil)
				c.Parent = m
				table.insert(parts, c)
			end
		end
	end
	if #parts == 0 then
		m:Destroy()
		return nil
	end
	m.Parent = folder()
	return m, parts
end

local function setLocalHidden(model, hidden)
	for _, p in ipairs(treeParts(model)) do
		p.LocalTransparencyModifier = hidden and 1 or 0
	end
end

-- ===== hit =====
local function onHit(d)
	local model, pos, dir = d.model, d.pos, d.dir
	if typeof(pos) ~= "Vector3" then
		return
	end
	dir = typeof(dir) == "Vector3" and dir or Vector3.new(0, 0, -1)
	if model and model.Parent then
		GrassField.Kick(model, dir, d.safe and 0.025 or 0.07)
	end
	local h = model and model:GetAttribute("Height") or 14
	local base = model and model:GetAttribute("Base")
	local crown = typeof(base) == "Vector3" and base + UP * h * 0.72 or pos + UP * 8
	Voxels.Pixels(crown, { count = d.safe and 6 or 14, colors = leafOf(model), size = 0.45, speed = 5, gravity = 5, drag = 1.6, life = 1.6, spread = math.max(4, h * 0.35) })
	if d.safe then
		Audio.Play3D("TreeRustle", crown)
		return
	end
	Voxels.Blocks(pos, { count = 6, colors = BARK, size = { 0.22, 0.45 }, speed = 7, up = 9, dir = -dir * 9, life = 0.8, material = Enum.Material.Wood })
	Audio.Play3D("TreeChop", pos)
	if math.random() < 0.5 then
		Audio.Play3D("TreeRustle", crown)
	end
end

-- ===== fall =====
local function onFell(d)
	local model, base, dir, h = d.model, d.base, d.dir, d.h or 14
	if not model or typeof(base) ~= "Vector3" then
		return
	end
	dir = typeof(dir) == "Vector3" and Vector3.new(dir.X, 0, dir.Z) or Vector3.new(0, 0, -1)
	dir = dir.Magnitude > 0.05 and dir.Unit or Vector3.new(0, 0, -1)
	local copy, parts = copyTree(model)
	Audio.Play3D("TreeCrack", base + UP * 3)
	if not copy then
		return
	end
	setLocalHidden(model, true)
	local pivot = CFrame.new(base)
	local rel = table.create(#parts)
	for i, p in ipairs(parts) do
		rel[i] = pivot:ToObjectSpace(p.CFrame)
	end
	local axis = UP:Cross(dir).Unit
	local FALL, MAX = 1.3, math.rad(84)
	local t0 = os.clock()
	local landed = false
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - t0
		local ang
		if t < FALL then
			local s = t / FALL
			ang = MAX * s * s * s -- slow lean, then it goes
		elseif t < FALL + 0.35 then
			if not landed then
				landed = true
				local mid = base + dir * h * 0.5 + UP * 1.5
				Audio.Play3D("TreeThud", mid)
				Audio.Play3D("TreeRustle", base + dir * h * 0.8)
				for i = 0, 3 do
					local at = base + dir * h * (0.15 + i * 0.25) + UP * 1
					Voxels.Pixels(at, { count = 10, colors = { Color3.fromRGB(170, 150, 120), Color3.fromRGB(140, 120, 95) }, size = 0.6, speed = 7, gravity = 3, drag = 2.5, life = 1.1, spread = 2 })
				end
				Voxels.Pixels(base + dir * h * 0.75 + UP * 2, { count = 22, colors = leafOf(model), size = 0.5, speed = 9, gravity = 4, drag = 2, life = 1.6, spread = h * 0.3 })
			end
			local s = (t - FALL) / 0.35
			ang = MAX - math.rad(6) * math.sin(s * math.pi) -- a small bounce
		else
			-- the trunk breaks apart into blocks along its length and the copy goes
			conn:Disconnect()
			for i = 0, 4 do
				local at = base + dir * h * (0.1 + i * 0.2) + UP * 1.2
				Voxels.Blocks(at, { count = 4, colors = BARK, size = { 0.45, 0.9 }, speed = 6, up = 7, life = 1.1, material = Enum.Material.Wood })
			end
			Voxels.Blocks(base + dir * h * 0.8 + UP * 2, { count = 8, colors = leafOf(model), size = { 0.5, 1 }, speed = 8, up = 6, life = 1.2, material = Enum.Material.Grass })
			copy:Destroy()
			setLocalHidden(model, false) -- the server keeps them hidden until the tree grows back
			return
		end
		local spin = pivot * CFrame.fromAxisAngle(axis, ang)
		local cfs = table.create(#parts)
		for i = 1, #parts do
			cfs[i] = spin * rel[i]
		end
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

-- ===== grow back =====
local function onGrow(d)
	local model, base = d.model, d.base
	if not model or not model.Parent or typeof(base) ~= "Vector3" then
		return
	end
	task.wait() -- let the server's un-hide land
	local copy, parts = copyTree(model)
	if not copy then
		return
	end
	setLocalHidden(model, true)
	local pivot = CFrame.new(base)
	local rel, size = {}, {}
	for i, p in ipairs(parts) do
		rel[i] = pivot:ToObjectSpace(p.CFrame)
		size[i] = p.Size
	end
	local DUR = 1.2
	local t0 = os.clock()
	Audio.Play3D("TreeRustle", base + UP * 4)
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local s = math.clamp((os.clock() - t0) / DUR, 0, 1)
		-- ease out back: overshoot a little, then settle
		local c1 = 1.4
		local k = 1 + (c1 + 1) * (s - 1) ^ 3 + c1 * (s - 1) ^ 2
		k = math.max(0.04, k)
		for i, p in ipairs(parts) do
			local r = rel[i]
			p.Size = size[i] * k
			p.CFrame = pivot * CFrame.new(r.Position * k) * r.Rotation
		end
		if s >= 1 then
			conn:Disconnect()
			copy:Destroy()
			setLocalHidden(model, false)
			Voxels.Pixels(base + UP * (d.h or 14) * 0.7, { count = 12, colors = leafOf(model), size = 0.4, speed = 4, gravity = 3, drag = 1.5, life = 1.2, spread = 4 })
		end
	end)
end

-- ===== log pickups =====
local logDef = ItemDB.Get("Wood")
local dressed = {} -- body part -> { model, tilt }

local function dressLog(body)
	if dressed[body] or not body:IsA("BasePart") then
		return
	end
	local ok, m = pcall(ItemModels.Build, logDef)
	if not ok or not m then
		return
	end
	local okB, cf = pcall(m.GetBoundingBox, m)
	if okB then
		m.WorldPivot = CFrame.new(cf.Position)
	end
	m:ScaleTo(1.05)
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
	m.Parent = folder()
	body.LocalTransparencyModifier = 1
	dressed[body] = { model = m, tilt = CFrame.Angles(0, 0, math.rad(-12)) } -- undo the recipe's display lean
	m:PivotTo(body.CFrame * dressed[body].tilt)
end

local function undressLog(body)
	local e = dressed[body]
	if e then
		dressed[body] = nil
		e.model:Destroy()
	end
end

local function onPick(d)
	if typeof(d.pos) == "Vector3" then
		Voxels.Pixels(d.pos, { count = 10, colors = { Color3.fromRGB(255, 230, 150), BARK[2] }, size = 0.35, speed = 6, gravity = -4, drag = 3, life = 0.6, spread = 1.5 })
	end
end

function Trees.Start()
	Net.OnFX(function(kind, d)
		if type(d) ~= "table" then
			return
		end
		if kind == "TreeHit" then
			onHit(d)
		elseif kind == "TreeFell" then
			task.spawn(onFell, d)
		elseif kind == "TreeGrow" then
			task.spawn(onGrow, d)
		elseif kind == "LogPick" then
			onPick(d)
		end
	end)
	for _, b in ipairs(CollectionService:GetTagged("LogDrop")) do
		dressLog(b)
	end
	CollectionService:GetInstanceAddedSignal("LogDrop"):Connect(dressLog)
	CollectionService:GetInstanceRemovedSignal("LogDrop"):Connect(undressLog)
	RunService.RenderStepped:Connect(function()
		for body, e in pairs(dressed) do
			if body.Parent then
				local cf = body.CFrame
				if cf ~= e.last then -- a settled (anchored) log stops costing anything
					e.last = cf
					e.model:PivotTo(cf * e.tilt)
				end
			else
				undressLog(body)
			end
		end
	end)
end

return Trees
