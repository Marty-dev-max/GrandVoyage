-- WorldCull (client, v0.24.14, mobile pass): the baked voxel map is ~41,000 parts and islands sit 1,800 studs apart,
-- so this client unloads the plain map pieces of islands far from the camera (parent = nil locally) and brings them
-- back as you come closer. Only untagged, anchored scenery is touched: NPCs, chests, docks, plots, spawns, prompts and
-- anything else carrying a CollectionService tag (or inside a tagged model) always stays, so quests, markers and
-- interactions keep working everywhere. The server is never affected (it is a local view change).
-- v0.25.50: scenery tags (EnvProp/EnvPart) are culled too, and the sea-wide models (forts, islets, Red Line,
-- sea floor) hide in 600-stud chunks.
-- Distances follow the graphics preset (Settings.Knobs: cull), with a little hysteresis; work is spread over frames.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Islands = require(ReplicatedStorage.Shared.Config.Islands)
local Settings = require(script.Parent.Settings)
local Outline = require(ReplicatedStorage.Shared.Modules.IslandOutline)

local WC = {}
local BATCH = 500 -- parts moved per frame
-- 0.1.33 (owner: from the sea you saw everything in the map, the view should reach about as far as the voxel sea):
-- islands unload a lot closer (distance to the island's edge), inside GameConfig.ViewFog where they are already faint
-- 0.1.88 (owner: nearby islands still floated far away on the horizon, show about as far as the water is drawn):
-- the voxel sea's coarse tier reaches ~290 studs, so islands now unload ~350-480 studs past their edge
-- 0.1.93 (owner: neighbour islands still in view; reach about the voxel sea's ~290 studs, fog beyond): closer cut
local CULL = { Low = 260, Medium = 280, High = 300, Ultra = 340 }
local IMPOSTORS = false -- 0.1.33: no far stand-ins any more (an island past the cull distance is simply out of sight)
local zones = {} -- { model, center, radius, hidden = bool, stash = { {part, parent} }, busy }
WC.Stats = { hidden = 0 }

-- v0.25.50 (owner: phones felt like the whole sea up to the Red Line was drawn): pure scenery tags may be culled too
-- (trees, bushes, boulders, cliff slabs, decor props were all kept before, so far islands stayed mostly visible)
-- 0.1.33: Decor + Foam (shore surf) too: they were the white specks of far islands left on the horizon
-- (Settings still hides Decor per preset; a part it already hid is not in the island any more, so nothing clashes)
local SCENERY = { EnvProp = true, EnvPart = true, Decor = true, Foam = true }
-- big models spread over the whole sea are cut into square chunks that hide one by one
-- W1: not "RedLine": the walls + Backflow Peak are the world's edge (seen from far) and their parts are up to 2000
-- studs long, so a chunk by part centre hid a wall whose face was right next to you
local CHUNKED = { "Forts", "Islets", "SeaFloor" }
local CHUNK = 600

-- v0.25.135 (owner: far islands should still show faintly): while an island's scenery is culled, a light stand-in
-- takes its place: the same organic outline (Shared IslandOutline) at 24-stud cells, rock body + grass cap, beaches,
-- tree clumps and a few roofs. Atmosphere haze makes it read as a faint silhouette on the horizon.
local impostorFolder
local function impostor(isl)
	local r = isl.radius
	local pal = isl.palette or {}
	local grass = pal.grass or Color3.fromRGB(120, 200, 90)
	local sand = pal.sand or Color3.fromRGB(240, 220, 170)
	local rockC = Color3.fromRGB(140, 128, 116)
	local base = CFrame.new(isl.x, 0, isl.z or 0) * CFrame.Angles(0, isl.yaw or 0, 0)
	local m = Instance.new("Model")
	m.Name = "Far_" .. isl.id
	local function part(size, lcf, color, mat)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = size
		p.CFrame = base * lcf
		p.Color = color
		p.Material = mat
		p.Parent = m
	end
	local CELL = 24
	local ext = math.ceil((r * 1.3 + 30) / CELL)
	for iz = -ext, ext do
		local cur, from = nil, nil
		local function flush(to)
			if cur then
				local x0, x1 = (from - 0.5) * CELL, (to + 0.5) * CELL
				local w, cx, z = x1 - x0, (x0 + x1) / 2, iz * CELL
				if cur == 1 then
					part(Vector3.new(w, 11, CELL), CFrame.new(cx, 1, z), rockC, Enum.Material.Rock)
					part(Vector3.new(w, 1, CELL), CFrame.new(cx, 7, z), grass, Enum.Material.Grass)
				else
					part(Vector3.new(w, 6, CELL), CFrame.new(cx, 0.6, z), sand, Enum.Material.Sand)
				end
			end
		end
		for ix = -ext, ext + 1 do
			local k = nil
			if ix <= ext then
				local x, z = ix * CELL, iz * CELL
				local d, a = math.sqrt(x * x + z * z), math.atan2(z, x)
				local R = Outline.Radius(isl, r, a)
				if d <= R then
					k = 1
				elseif d <= R + Outline.Beach(isl, r, a) then
					k = 2
				end
			end
			if k ~= cur then
				flush(ix - 1)
				cur, from = k, ix
			end
		end
	end
	-- tree clumps and roofs (deterministic per island)
	local rnd = Random.new(Outline.Hash(isl.id) + 7)
	for _ = 1, 46 do
		local a = rnd:NextNumber(0, math.pi * 2)
		local d = math.sqrt(rnd:NextNumber()) * (Outline.Radius(isl, r, a) - 18)
		local s = rnd:NextNumber(12, 26)
		local h = rnd:NextNumber(10, 22)
		local x, z = math.cos(a) * d, math.sin(a) * d
		if d < r * 0.42 and rnd:NextNumber() < 0.6 then
			part(Vector3.new(s * 0.6, h * 0.45, s * 0.5), CFrame.new(x, 7.5 + h * 0.22, z) * CFrame.Angles(0, a, 0), pal.wall or Color3.fromRGB(245, 235, 215), Enum.Material.SmoothPlastic)
			part(Vector3.new(s * 0.66, 3, s * 0.56), CFrame.new(x, 7.5 + h * 0.45 + 1.5, z) * CFrame.Angles(0, a, 0), pal.accent or Color3.fromRGB(220, 100, 70), Enum.Material.SmoothPlastic)
		else
			part(Vector3.new(s, h, s), CFrame.new(x, 7.5 + h / 2, z) * CFrame.Angles(0, a, 0), grass:Lerp(Color3.fromRGB(30, 90, 40), rnd:NextNumber(0.25, 0.45)), Enum.Material.Grass)
		end
	end
	return m
end

local function protected(inst, root)
	-- tagged itself or inside a tagged model (other than plain scenery), or something the player interacts with
	local a = inst
	while a and a ~= root do
		for _, tag in ipairs(CollectionService:GetTags(a)) do
			if not SCENERY[tag] then
				return true
			end
		end
		a = a.Parent
	end
	return inst:FindFirstChildWhichIsA("ProximityPrompt", true) ~= nil
end

-- 0.1.90 (owner: NPC houses, grass, lamps of far islands still floated over the sea): a sweep stashes every plain
-- piece, draws interactive pieces invisible (LocalTransparencyModifier) and switches off what glows (lights, signs,
-- particles). Hidden islands are swept again every few seconds, so pieces that arrive or come back later (the
-- server dressing trees, other scripts re-parenting) are caught too.
local GLOW = { "Light", "BillboardGui", "SurfaceGui", "ParticleEmitter", "Beam", "Trail", "Fire", "Smoke", "Sparkles" }
local function sweep(z, list)
	for _, d in ipairs(z.parts or z.model:GetDescendants()) do
		if d:IsA("BasePart") then
			if not protected(d, z.model) then
				if d.Anchored and d.Parent then
					table.insert(list, d)
				end
			elseif d.LocalTransparencyModifier < 1 then
				d.LocalTransparencyModifier = 1
				table.insert(z.ghost, d)
			end
		else
			for _, c in ipairs(GLOW) do
				if d:IsA(c) then
					if d.Enabled then
						d.Enabled = false
						table.insert(z.off, d)
					end
					break
				end
			end
		end
	end
end

local function hide(z)
	z.busy = true
	z.stash, z.ghost, z.off = {}, {}, {}
	local list = {}
	sweep(z, list)
	for i, p in ipairs(list) do
		if p.Parent then
			table.insert(z.stash, { p, p.Parent })
			p.Parent = nil
		end
		if i % BATCH == 0 then
			task.wait()
		end
	end
	WC.Stats.hidden += #z.stash
	z.hidden = true
	z.busy = false
	if z.far then
		z.far.Parent = impostorFolder
	end
	if not z.parts then -- islands only (the Output shows the cull is running)
		print(string.format("[WorldCull] %s out of view: %d parts stashed, %d kept invisible, %d glows off", z.model.Name, #z.stash, #z.ghost, #z.off))
	end
end

local function resweep(z)
	local list = {}
	sweep(z, list)
	for _, p in ipairs(list) do
		table.insert(z.stash, { p, p.Parent })
		p.Parent = nil
	end
	WC.Stats.hidden += #list
end

-- now = true: everything at once (you are standing on it: a teleport, a respawn), else spread over frames, the
-- pieces nearest to the camera first
local function show(z, now, at)
	z.busy = true
	for _, d in ipairs(z.ghost or {}) do
		d.LocalTransparencyModifier = 0
	end
	for _, d in ipairs(z.off or {}) do
		pcall(function()
			d.Enabled = true
		end)
	end
	z.ghost, z.off = nil, nil
	if z.far then
		z.far.Parent = nil
	end
	local stash = z.stash or {}
	z.stash = nil
	if at then
		table.sort(stash, function(a, b)
			return (a[1].Position - at).Magnitude < (b[1].Position - at).Magnitude
		end)
	end
	for i, e in ipairs(stash) do
		local p, parent = e[1], e[2]
		if parent.Parent or parent == z.model then
			-- v0.25.83: a stashed part can be destroyed meanwhile (AssetService swapping a placeholder): its Parent
			-- is locked, so skip it instead of erroring out halfway through the island
			pcall(function()
				p.Parent = parent
			end)
		end
		if not now and i % BATCH == 0 then
			task.wait()
		end
	end
	WC.Stats.hidden -= #stash
	z.hidden = false
	z.busy = false
end

-- 0.1.166 (S7 cutscenes): a cutscene films an island far from the character. Reveal brings the zones round a point
-- back at once (the cutscene measures the ground right after), Pin keeps them from being culled till Pin(nil).
local pinned = nil
local function nearPoint(z, at)
	return at and Vector3.new(at.X - z.center.X, 0, at.Z - z.center.Z).Magnitude - z.radius < 120
end
function WC.Reveal(at)
	for _, z in ipairs(zones) do
		if nearPoint(z, at) then
			while z.busy do -- a hide / show in progress: let it finish, then undo it
				task.wait()
			end
			if z.hidden then
				show(z, true)
			end
		end
	end
end
function WC.Pin(at)
	pinned = at
end

local curWorld
local function setup(world)
	curWorld = world
	zones = {}
	task.wait(4) -- let the map finish streaming in / being dressed
	-- 0.1.42-remake: the finished world arrives in one piece but a big one: wait (up to 30 s) until every island is here
	for _ = 1, 60 do
		local all = true
		for _, isl in ipairs(Islands.List) do
			all = all and world:FindFirstChild(isl.id) ~= nil
		end
		if all then
			break
		end
		task.wait(0.5)
	end
	if not impostorFolder then
		impostorFolder = Instance.new("Folder")
		impostorFolder.Name = "FarIslands"
		impostorFolder.Parent = workspace
	end
	for _, isl in ipairs(Islands.List) do
		local m = world:FindFirstChild(isl.id)
		if m and m:IsA("Model") then
			local ok, cf, size = pcall(m.GetBoundingBox, m)
			if ok then
				local okF, far = false, nil
				if IMPOSTORS then
					okF, far = pcall(impostor, isl)
				end
				local z = { model = m, center = Vector3.new(cf.Position.X, 0, cf.Position.Z), radius = math.max(size.X, size.Z) / 2, hidden = false, far = okF and far or nil }
				table.insert(zones, z)
			end
		end
	end
	for _, name in ipairs(CHUNKED) do
		local m = world:FindFirstChild(name)
		if m then
			local cells = {}
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					local p = d.Position
					local key = math.floor(p.X / CHUNK) .. ":" .. math.floor(p.Z / CHUNK)
					local c = cells[key]
					if not c then
						c = { model = m, parts = {}, center = Vector3.new((math.floor(p.X / CHUNK) + 0.5) * CHUNK, 0, (math.floor(p.Z / CHUNK) + 0.5) * CHUNK), radius = CHUNK * 0.71, hidden = false }
						cells[key] = c
						table.insert(zones, c)
					end
					table.insert(c.parts, d)
				end
			end
		end
	end
end

function WC.Start()
	local world = workspace:WaitForChild("World", 600)
	if not world then
		return
	end
	setup(world)
	local acc, sweepAcc, sweepAt, resetting = 0, 0, 0, false
	local player = game:GetService("Players").LocalPlayer
	RunService.Heartbeat:Connect(function(dt)
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		-- every frame (cheap): standing on / right next to a hidden island (teleport, respawn) -> bring it back NOW
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		for _, z in ipairs(zones) do
			if z.hidden and not z.busy then
				for _, at in ipairs({ cam.Focus.Position, root and root.Position or pinned, pinned }) do
					if at and Vector3.new(at.X - z.center.X, 0, at.Z - z.center.Z).Magnitude - z.radius < 120 then
						show(z, true)
						break
					end
				end
			end
		end
		-- one hidden zone re-swept every 0.2 s (each about every 3 s)
		sweepAcc += dt
		if sweepAcc >= 0.2 and #zones > 0 then
			sweepAcc = 0
			sweepAt = sweepAt % #zones + 1
			local z = zones[sweepAt]
			if z.hidden and not z.busy and z.stash then
				resweep(z)
			end
		end
		acc += dt
		if acc < 1 then
			return
		end
		acc = 0
		-- 0.1.90: the server may replace the whole World (a baked map of an older version is rebuilt at start):
		-- start over on the new one, the old zones point at destroyed models
		if not resetting and curWorld.Parent ~= workspace then
			local w = workspace:FindFirstChild("World")
			if w then
				resetting = true
				task.spawn(function()
					setup(w)
					resetting = false
				end)
			end
			return
		end
		local at = cam.Focus.Position
		local far = CULL[Settings.Values.quality] or CULL.High
		for _, z in ipairs(zones) do
			if not z.busy then
				local d = Vector3.new(at.X - z.center.X, 0, at.Z - z.center.Z).Magnitude - z.radius
				-- 0.1.134 (S2 QA): never hide the island the character stands next to. The per-frame check above shows
				-- it again at once (root within 120), so a camera far from the character (cutscene, fly-over,
				-- spectating) hid + re-showed it every second: ~3,900 parts stashed per flip on Bastion Rock.
				local near = root and Vector3.new(root.Position.X - z.center.X, 0, root.Position.Z - z.center.Z).Magnitude - z.radius < 120
				near = near or nearPoint(z, pinned)
				if not z.hidden and d > far and not near then
					task.spawn(hide, z)
				elseif z.hidden and d < far - 70 then
					task.spawn(show, z, false, at)
				end
			end
		end
	end)
end

return WC
