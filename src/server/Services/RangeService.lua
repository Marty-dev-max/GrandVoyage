-- RangeService (0.1.178-remake, owner: "make the target shooting mini-game"): the Firing Drill on Navy Branch 167's
-- firing range (Bastion Rock). Numbers + scoring: Config/FiringRange. Client: Controllers/FiringRange.
--   E "Firing Drill" on the shooting bench (a runtime prompt part, workspace.FiringRange) -> you are put at the bench
--   facing down range with a range musket in your right hand; push "RangeStart"; after the countdown targets pop up
--   out of the sand (models in workspace.FiringRange.Targets, attr Up / Kind / Id; the client tilts them up and down
--   and slides the runners). "RangeShot" { id, part } (nil id = a miss) scores on the server; "RangeStop" quits.
--   At the end: push "RangeEnd" with the score, rank, rewards (Doubloons + Gunner Mastery XP, Config/FiringRange
--   Reward), personal best p.range.best, and the TOP SHOTS board by the shed (this server's best drills).
-- One drill at a time on the range; the prompt hides while one runs. Nothing here is baked into the map (no
-- WORLD_VERSION bump): the props are built at server start on the ground the raycast finds.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local GameConfig = require(Shared.Config.GameConfig)
local Islands = require(Shared.Config.Islands)
local Batteries = require(Shared.Config.CoastBatteries)
local F = require(Shared.Config.FiringRange)
local Accessory = require(Shared.Modules.Accessory)

local RS = {}
local R

local SEA = GameConfig.SeaLevel or 0
local folder, targetsFolder, benchPart, prompt, boardLines
local island
local down -- world unit vector down range
local standCF
local drill -- the running drill (one at a time)
local nextId = 0
local top = {} -- TOP SHOTS: { { name, score, rank } } best first (this server)
local rng = Random.new()

local function now()
	return workspace:GetServerTimeNow()
end

local function world(lx, lz)
	local x, z = Batteries.WorldXZ(island, lx, lz, Islands.Scale or 1)
	return x, z
end

-- ground height under (x, z): the first solid map part (World / Handmade), our own props and trees skipped.
-- fromY: start the ray there (under the firing shed's roof, so the stand point lands on its floor, not its roof)
local function groundY(x, z, fromY)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = { folder }
	params.FilterDescendantsInstances = skip
	local roots = { workspace:FindFirstChild("World"), workspace:FindFirstChild("Handmade") }
	for _ = 1, 8 do
		local top = fromY or (SEA + 260)
		local hit = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -(top - SEA + 60), 0), params)
		if not hit then
			return nil
		end
		local p = hit.Instance
		local mapPart = false
		for _, root in ipairs(roots) do
			if root and p:IsDescendantOf(root) then
				mapPart = true
			end
		end
		local prop = p:FindFirstAncestorWhichIsA("Model")
		if mapPart and p.CanCollide and p.Transparency < 0.6 and not (prop and CollectionService:HasTag(prop, "EnvProp")) then
			return hit.Position.Y
		end
		table.insert(skip, p)
		params.FilterDescendantsInstances = skip
	end
	return nil
end

local function groundAt(lx, lz, fromY)
	local x, z = world(lx, lz)
	return Vector3.new(x, groundY(x, z, fromY) or (SEA + 11.4), z)
end

local function part(parent, size, cf, color, opts)
	opts = opts or {}
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = opts.collide == true
	p.CanTouch = false
	p.CanQuery = opts.query ~= false
	p.CastShadow = opts.shadow ~= false
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = opts.material or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if opts.shape then
		p.Shape = opts.shape
	end
	p.Name = opts.name or "Part"
	p.Parent = parent
	return p
end

-- ===== the targets (world studs; base = on the sand, -Z faces the shooter) =====
local WOOD = Color3.fromRGB(110, 78, 52)
local PLANK = Color3.fromRGB(156, 108, 70)
local SKIN = Color3.fromRGB(222, 178, 128)
local NAVY = Color3.fromRGB(44, 70, 140)
local WHITE = Color3.fromRGB(245, 242, 232)
local RED = Color3.fromRGB(206, 40, 36)
local AXIS_Z = CFrame.Angles(0, math.pi / 2, 0) -- a Cylinder part's axis is its X: turn it onto Z

local function cutout(m, base, look)
	-- look = "pirate" | "navy"
	local pirate = look == "pirate"
	part(m, Vector3.new(0.5, 1.4, 0.5), base * CFrame.new(-0.8, 0.7, 0.1), WOOD, { query = false, material = Enum.Material.Wood })
	part(m, Vector3.new(0.5, 1.4, 0.5), base * CFrame.new(0.8, 0.7, 0.1), WOOD, { query = false, material = Enum.Material.Wood })
	part(m, Vector3.new(3.1, 4.2, 0.35), base * CFrame.new(0, 3.4, 0), pirate and PLANK or NAVY, { name = "Body", material = Enum.Material.WoodPlanks })
	part(m, Vector3.new(0.35, 2.3, 2.3), base * CFrame.new(0, 6.6, 0) * AXIS_Z, SKIN, { name = "Head", shape = Enum.PartType.Cylinder, material = Enum.Material.WoodPlanks })
	if pirate then
		part(m, Vector3.new(2.4, 0.7, 0.12), base * CFrame.new(0, 7.3, -0.22), RED, { query = false, material = Enum.Material.Fabric })
		part(m, Vector3.new(0.7, 0.5, 0.1), base * CFrame.new(0.45, 6.75, -0.22), Color3.fromRGB(24, 24, 28), { query = false }) -- eye patch
		part(m, Vector3.new(0.3, 3, 0.12), base * CFrame.new(1.9, 3.8, -0.22) * CFrame.Angles(0, 0, -0.5), Color3.fromRGB(220, 220, 228), { query = false, material = Enum.Material.Metal })
		part(m, Vector3.new(2.6, 0.5, 0.1), base * CFrame.new(0, 2.2, -0.22), Color3.fromRGB(60, 40, 30), { query = false }) -- belt
	else -- a Navy sailor: white collar + cap, a blue armband: do NOT shoot
		part(m, Vector3.new(3.2, 0.8, 0.1), base * CFrame.new(0, 5.1, -0.22), WHITE, { query = false })
		part(m, Vector3.new(2.5, 0.55, 0.12), base * CFrame.new(0, 7.7, -0.05), WHITE, { query = false })
		part(m, Vector3.new(2.7, 0.18, 0.5), base * CFrame.new(0, 7.45, -0.2), NAVY, { query = false })
		part(m, Vector3.new(1.4, 0.9, 0.1), base * CFrame.new(0, 3.6, -0.22), Color3.fromRGB(255, 214, 60), { query = false }) -- the badge
	end
end

local function bullseye(m, base)
	for _, sx in ipairs({ -2.3, 2.3 }) do
		part(m, Vector3.new(0.45, 5, 0.45), base * CFrame.new(sx, 2.5, 0.25), WOOD, { query = false, material = Enum.Material.Wood })
	end
	local RINGS = { WHITE, RED, WHITE, RED, Color3.fromRGB(255, 210, 60) }
	for i, col in ipairs(RINGS) do
		local d = 5.4 - (i - 1) * 1.05
		part(m, Vector3.new(0.3, d, d), base * CFrame.new(0, 4.6, -(i - 1) * 0.06) * AXIS_Z, col, { name = "Ring" .. i, shape = Enum.PartType.Cylinder, material = Enum.Material.WoodPlanks })
	end
end

local function spawnTarget(kind, laneIdx, lz, life)
	nextId += 1
	local k = F.Kinds[kind]
	local laneX = F.Lanes[laneIdx]
	local m = Instance.new("Model")
	m.Name = "RangeTarget"
	local pos = groundAt(laneX, lz)
	local base = CFrame.lookAt(pos, pos - down)
	local root = part(m, Vector3.new(1, 0.2, 1), base, WOOD, { name = "Base", query = false, shadow = false })
	root.Transparency = 1
	m.PrimaryPart = root
	if kind == "Bull" then
		bullseye(m, base)
	else
		cutout(m, base, kind == "Navy" and "navy" or "pirate")
	end
	local t = { id = nextId, kind = kind, model = m, lane = laneIdx, born = now(), life = life }
	if k.runner then
		-- slides across to the next lane (toward the middle when on an edge)
		local to = laneIdx == 1 and 2 or laneIdx == #F.Lanes and #F.Lanes - 1 or (rng:NextNumber() < 0.5 and laneIdx - 1 or laneIdx + 1)
		local b = groundAt(F.Lanes[to], lz)
		m:SetAttribute("A", pos)
		m:SetAttribute("B", Vector3.new(b.X, pos.Y, b.Z))
		m:SetAttribute("T0", t.born + 0.25)
		m:SetAttribute("Dur", life - 0.4)
		t.lane2 = to
	end
	m:SetAttribute("Id", t.id)
	m:SetAttribute("Kind", kind)
	m:SetAttribute("Up", true)
	m.Parent = targetsFolder
	return t
end

local function drop(t)
	if t.dropped then
		return
	end
	t.dropped = true
	if drill then
		drill.active[t.id] = nil
	end
	t.model:SetAttribute("Up", false)
	task.delay(0.6, function()
		t.model:Destroy()
	end)
end

-- ===== the musket in the shooter's hand =====
local function giveMusket(char)
	-- 0.1.185 (owner): the same flintlock the rifle monsters carry (Config/Accessories HeldRifle), held with the
	-- Rifle_Aim / Rifle_Fire clips; its muzzle block (farthest along the barrel) is named Muzzle for the tracer
	local hand = char:FindFirstChild("RightHand")
	if not hand or not Accessory.Has("HeldRifle") then
		return nil
	end
	local m = Accessory.Wear(char, "HeldRifle", "RangeMusket")
	local fwd = hand.CFrame.LookVector
	local best, bestD
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			local d = (p.Position - hand.Position):Dot(fwd)
			if not bestD or d > bestD then
				best, bestD = p, d
			end
		end
	end
	if best then
		best.Name = "Muzzle"
	end
	return m
end

-- ===== the TOP SHOTS board =====
local function refreshBoard()
	if not boardLines then
		return
	end
	for i, lbl in ipairs(boardLines) do
		local e = top[i]
		lbl.Text = e and string.format("%d. %s  %d  %s", i, e.name, e.score, e.rank) or (i .. ".  ---")
	end
end

local function noteTop(player, score, rank)
	if score < F.Reward.MinScore then
		return
	end
	local name = player.DisplayName
	for i = #top, 1, -1 do
		if top[i].userId == player.UserId then
			if top[i].score >= score then
				return
			end
			table.remove(top, i)
		end
	end
	table.insert(top, { userId = player.UserId, name = name, score = score, rank = rank })
	table.sort(top, function(a, b)
		return a.score > b.score
	end)
	while #top > F.BoardSize do
		table.remove(top)
	end
	refreshBoard()
end

local function buildBoard()
	local p = groundAt(F.Board.x, F.Board.z)
	local face = CFrame.lookAt(p, p - down) -- the front faces back up the path (away from the lanes)
	for _, sx in ipairs({ -3.6, 3.6 }) do
		part(folder, Vector3.new(0.6, 8.5, 0.6), face * CFrame.new(sx, 4.25, 0.3), WOOD, { material = Enum.Material.Wood, collide = true })
	end
	local board = part(folder, Vector3.new(9, 6, 0.4), face * CFrame.new(0, 6.2, 0), NAVY, { material = Enum.Material.WoodPlanks, collide = true, name = "TopShots" })
	part(folder, Vector3.new(9.6, 0.5, 0.8), face * CFrame.new(0, 9.4, 0), WHITE, { material = Enum.Material.Wood })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0.4
	sg.Parent = board
	local function label(text, y, h, size, color)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(1, -24, 0, h)
		t.Position = UDim2.fromOffset(12, y)
		t.Font = Enum.Font.FredokaOne
		t.TextSize = size
		t.TextColor3 = color
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.Text = text
		t.Parent = sg
		return t
	end
	local title = label("TOP SHOTS", 8, 46, 40, Color3.fromRGB(255, 214, 80))
	title.TextXAlignment = Enum.TextXAlignment.Center
	label("Firing Drill: best this voyage", 54, 26, 20, Color3.fromRGB(200, 210, 240)).TextXAlignment = Enum.TextXAlignment.Center
	boardLines = {}
	for i = 1, F.BoardSize do
		boardLines[i] = label("", 84 + (i - 1) * 30, 28, 24, Color3.fromRGB(255, 255, 255))
	end
	refreshBoard()
end

-- ===== the drill =====
local function profile(player)
	return R.PlayerService.Profile(player)
end

local function rootOf(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return char:FindFirstChild("HumanoidRootPart")
end

local function finish(reason)
	local d = drill
	if not d then
		return
	end
	drill = nil
	for _, t in pairs(d.active) do
		drop(t)
	end
	if d.musket then
		d.musket:Destroy()
	end
	if prompt then
		prompt.Enabled = true
	end
	local player = d.player
	if not player.Parent then
		return
	end
	local p = profile(player)
	local score = d.score
	local rank, color = F.RankOf(score)
	local out = {
		score = score, rank = rank, color = color, hits = d.hits, shots = d.shots, navy = d.navy,
		bestStreak = d.bestStreak, beli = 0, xp = 0, reason = reason,
	}
	if p and reason == "done" then
		local day = math.floor(os.time() / 86400)
		local rec = type(p.range) == "table" and p.range or {}
		if rec.day ~= day then
			rec.day, rec.runs = day, 0
		end
		local newBest = score >= F.Reward.MinScore and score > (rec.best or 0)
		local reward = F.RewardFor(score, rec.runs or 0, newBest)
		if score >= F.Reward.MinScore then
			rec.runs = (rec.runs or 0) + 1
		end
		out.oldBest = rec.best or 0
		if newBest then
			rec.best = score
		end
		p.range = rec
		out.best, out.newBest, out.late = rec.best or 0, newBest, reward.late
		if reward.beli > 0 then
			R.PlayerService.AddBeli(player, reward.beli)
			out.beli = reward.beli
		end
		if reward.xp > 0 and R.MasteryService then
			R.MasteryService.Add(player, "Gunner", reward.xp)
			out.xp = reward.xp
		end
		R.PlayerService.MarkDirty(player)
		noteTop(player, score, rank)
	else
		out.best = p and type(p.range) == "table" and p.range.best or 0
	end
	Net.Push(player, "RangeEnd", out)
end

local function start(player)
	if drill then
		local left = math.max(0, math.ceil(drill.endAt - now()))
		return false, string.format("The range is in use (%s, %d s left)", drill.player.DisplayName, left)
	end
	local root = rootOf(player)
	if not root or not benchPart then
		return false, "Not now"
	end
	if (root.Position - benchPart.Position).Magnitude > F.Reach + 4 then
		return false, "Stand at the shooting bench"
	end
	local p = profile(player)
	if not p then
		return false, "Not now"
	end
	local t0 = now() + F.Countdown
	drill = {
		player = player, t0 = t0, endAt = t0 + F.Seconds, score = 0, streak = 0, bestStreak = 0, hits = 0,
		shots = 0, navy = 0, active = {}, lastShot = 0,
	}
	local d = drill
	if prompt then
		prompt.Enabled = false
	end
	R.PlayerService.TeleportTo(player, standCF)
	task.delay(0.15, function()
		if drill == d and player.Character then
			d.musket = giveMusket(player.Character)
		end
	end)
	local look = groundAt(F.Line.x, (F.NearZ + F.FarZ) / 2)
	Net.Push(player, "RangeStart", {
		t0 = t0, endAt = d.endAt, seconds = F.Seconds, stand = standCF, look = look,
		best = type(p.range) == "table" and p.range.best or 0,
	})
	task.spawn(function()
		local nextSpawn = t0
		while drill == d do
			local tNow = now()
			if tNow >= d.endAt then
				finish("done")
				break
			end
			local r = rootOf(player)
			if not player.Parent or not r then
				finish("left")
				break
			end
			local flat = Vector3.new(r.Position.X - standCF.Position.X, 0, r.Position.Z - standCF.Position.Z)
			if tNow > t0 - F.Countdown + 1 and flat.Magnitude > F.LeaveDist then
				finish("left")
				break
			end
			if tNow >= t0 then
				for _, t in pairs(d.active) do
					if tNow >= t.born + t.life then
						drop(t)
					end
				end
				local pace = F.PaceAt((tNow - t0) / F.Seconds)
				local n, busy = 0, {}
				for _, t in pairs(d.active) do
					n += 1
					busy[t.lane] = true
					if t.lane2 then
						busy[t.lane2] = true
					end
				end
				if tNow >= nextSpawn and n < pace.max and tNow + 0.8 < d.endAt then
					local free = {}
					for i = 1, #F.Lanes do
						if not busy[i] then
							table.insert(free, i)
						end
					end
					if #free > 0 then
						local kind = F.PickKind(rng:NextNumber())
						local lane = free[rng:NextInteger(1, #free)]
						if F.Kinds[kind].runner then
							local nb = lane == 1 and 2 or lane == #F.Lanes and #F.Lanes - 1 or nil
							if (nb and busy[nb]) or (not nb and busy[lane - 1] and busy[lane + 1]) then
								kind = "Pirate" -- no free lane to slide into
							end
						end
						local lz = rng:NextNumber(F.FarZ, F.NearZ)
						local life = pace.life * (F.Kinds[kind].runner and F.Kinds[kind].slide / 1.6 or 1) * rng:NextNumber(0.9, 1.1)
						local ok, t = pcall(spawnTarget, kind, lane, lz, life)
						if ok and t then
							d.active[t.id] = t
						elseif not ok then
							warn("[RangeService] spawn", t)
						end
					end
					nextSpawn = tNow + pace.gap * rng:NextNumber(0.8, 1.2)
				end
			end
			task.wait(0.1)
		end
	end)
	return true
end

local function shot(player, payload)
	local d = drill
	if not d or d.player ~= player then
		return { ok = false, msg = "No drill" }
	end
	local tNow = now()
	if tNow < d.t0 or tNow > d.endAt + 0.3 then
		return { ok = false, msg = "Wait" }
	end
	if tNow - d.lastShot < F.ShotGap - 0.06 then
		return { ok = false, msg = "Reloading" }
	end
	d.lastShot = tNow
	d.shots += 1
	local id = tonumber(payload.id)
	local t = id and d.active[id]
	local partName = type(payload.part) == "string" and string.sub(payload.part, 1, 12) or ""
	local pts, streak = 0, 0
	if t then
		pts, streak = F.Points(t.kind, partName, d.streak)
	end
	local res = { hit = false, pts = 0 }
	if t and F.Kinds[t.kind].friendly then
		d.score = math.max(0, d.score + pts)
		d.navy += 1
		d.streak = 0
		res.hit, res.pts, res.friendly = true, pts, true
		drop(t)
	elseif t and pts > 0 then
		d.score += pts
		d.hits += 1
		d.streak = streak
		d.bestStreak = math.max(d.bestStreak, streak)
		res.hit, res.pts, res.head = true, pts, partName == "Head" or partName == "Ring5"
		drop(t)
	else
		d.streak = 0
	end
	res.score, res.streak, res.mult = d.score, d.streak, F.Mult(d.streak)
	local r = rootOf(player)
	if r then
		Net.FX("RangeShot", { uid = player.UserId, hit = res.hit, id = id }, r.Position, 220)
	end
	return { ok = true, data = res }
end

function RS.Init(registry)
	R = registry
end

function RS.Start()
	island = Islands.ById[F.Island]
	if not island then
		warn("[RangeService] no island", F.Island)
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "FiringRange"
	folder.Parent = workspace
	targetsFolder = Instance.new("Folder")
	targetsFolder.Name = "Targets"
	targetsFolder.Parent = folder
	Net.Handle("RangeShot", shot, F.ShotGap - 0.1)
	Net.Handle("RangeBegin", function(player) -- the result window's Again button (same checks as the prompt)
		return start(player)
	end, 1)
	Net.Handle("RangeStop", function(player)
		if drill and drill.player == player then
			finish("stopped")
		end
		return true
	end, 0.5)
	Players.PlayerRemoving:Connect(function(player)
		if drill and drill.player == player then
			finish("left")
		end
	end)
	-- after the map is dressed: the props read the ground height under them
	task.delay(3, function()
		local ok, err = pcall(function()
			local a, b = groundAt(F.Line.x, F.Line.z), groundAt(F.Line.x, F.FarZ)
			down = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit

			-- the open sand just in front of the shed = the range's ground level; the shed floor is found from under its roof
			local ref = groundAt(F.Lanes[2], F.Line.z - 9).Y -- a lane centre (the rope posts stand on the lane edges)
			local s = groundAt(F.Stand.x, F.Stand.z, ref + 6)
			standCF = CFrame.lookAt(s, s + down)
			local bx, bz = world(F.Line.x, F.Line.z - 3.4)
			local bench = Vector3.new(bx, ref, bz)
			benchPart = part(folder, Vector3.new(6, 2, 3), CFrame.lookAt(bench + Vector3.new(0, 4.6, 0), bench + Vector3.new(0, 4.6, 0) - down), WOOD, { name = "RangeBench", query = false, shadow = false })
			benchPart.Transparency = 1
			prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Firing Drill"
			prompt.ObjectText = "Firing Range"
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = F.Reach
			prompt.RequiresLineOfSight = false
			prompt.Parent = benchPart
			prompt.Triggered:Connect(function(player)
				local started, msg = start(player)
				if not started and msg then
					R.PlayerService.Notify(player, msg, "bad")
				end
			end)
			buildBoard()
			-- two floodlights under the shed's front edge light the lanes (the drill at night was too dark to see)
			local rightV = down:Cross(Vector3.yAxis)
			for _, side in ipairs({ -1, 1 }) do
				local at = Vector3.new(bx, ref + 12.4, bz) + down * 2 + rightV * side * 10
				local aim = groundAt(F.Line.x, (F.NearZ + F.FarZ) / 2)
				local lamp = part(folder, Vector3.new(1.4, 1, 1.6), CFrame.lookAt(at, aim), Color3.fromRGB(40, 40, 44), { name = "Floodlight", query = false, material = Enum.Material.Metal })
				part(folder, Vector3.new(1.1, 0.8, 0.1), lamp.CFrame * CFrame.new(0, 0, -0.82), Color3.fromRGB(255, 240, 200), { query = false, material = Enum.Material.Neon, shadow = false })
				local spot = Instance.new("SpotLight")
				spot.Range, spot.Angle, spot.Brightness = 60, 70, 2.2
				spot.Color = Color3.fromRGB(255, 236, 200)
				spot.Shadows = true
				spot.Parent = lamp
				CollectionService:AddTag(spot, "TownLight")
			end
		end)
		if not ok then
			warn("[RangeService] build", err)
		end
		local ok2, err2 = pcall(RS.ArmNavy)
		if not ok2 then
			warn("[RangeService] navy muskets", err2)
		end
	end)
end

-- 0.1.188 (owner: "the Navy NPCs at Branch 167 hold the gun like this too"): the Navy NPCs on the Branch 167 island (NAVY_ROLES) get the
-- HeldRifle musket. NPCs are anchored VoxelChar blocks with no rig (posed by the client's Controllers/NpcLife), so the
-- musket blocks are placed at the right hand's REST spot (root + (1.5, -0.26, 0): the root stands 2.6 above the feet)
-- and NpcLife files them with the right forearm by their rest position; the attribute Musket = true makes NpcLife hold
-- them at port arms (its Sentry gesture) instead of the role gesture and the wave. Baked NPCs: done at runtime.
local NPC_HAND = CFrame.new(1.5, -0.26, 0)
-- 0.1.194: the musket sits in the hand with a wrist turn, so NpcLife's Sentry pose (hand at the right hip) holds it
-- diagonally across the chest up past the left shoulder (solved offline with NpcLife's arm math)
local NPC_WRIST = CFrame.Angles(-0.16, 0.906, 0.127)
-- only the Navy staff: the harbour's Shipwright, Informant and Tavern Keeper are civilians (seen in Studio, 0.1.191)
local NAVY_ROLES = { Guide = true, Commissary = true, Trader = true, Marine = true }
function RS.ArmNavy()
	local n = 0
	for _, m in ipairs(CollectionService:GetTagged("NPC")) do
		local root = m:IsA("Model") and (m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart)
		if root and m:GetAttribute("Island") == F.Island and NAVY_ROLES[m:GetAttribute("Role") or ""] and not m:GetAttribute("Musket") and m:FindFirstChild("VoxelHead", true) then
			-- 0.1.191: island NPCs are built x1.5 (head 2.625 vs VoxelChar.HEAD 1.75): the hand spot and the gun scale too
			local head = m:FindFirstChild("VoxelHead", true)
			local k = head:IsA("BasePart") and head.Size.X / 1.75 or 1
			local hand = root.CFrame * CFrame.new(NPC_HAND.Position * k) * NPC_WRIST
			local gun = Instance.new("Model")
			gun.Name = "NpcMusket"
			Accessory.Build("HeldRifle", function()
				return hand, Vector3.new(1, 0.3, 1) * k
			end, function(size, cf, color, material)
				local p = Instance.new("Part")
				p.Name = "Musket"
				p.Size, p.CFrame, p.Color = size, cf, color
				p.Material = material or Enum.Material.SmoothPlastic
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
				p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
				p.Parent = gun
			end)
			gun.Parent = m
			m:SetAttribute("Musket", true)
			n += 1
		end
	end
	return n
end

-- Dev / tests: the current drill's state (nil when none)
function RS.Drill()
	return drill
end

return RS
