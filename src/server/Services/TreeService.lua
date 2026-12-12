-- TreeService (0.1.470-remake, owner: "ทำให้ต้นไม้แต่ละอันพังได้ด้วยสกิลแล้วมันจะdropเป็นlog เก็บมาจะได้ไม้ที่ไว้ทำเรือกับซ่อมเรือ"
-- = every tree breaks under skills, drops logs, logs build and repair ships). Numbers: GameConfig.Trees.
--   * Trees = Kit EnvProp models (Kind BroadTree / Pine / Palm, attrs Base + Height), dressed by AssetService. They are
--     indexed once in a grid of Trees.Cell studs (+ EnvProp added / removed later), never scanned per hit.
--   * Hits come only from the server's own hit shapes: CombatService boxTargets / zoneTargets / pathTargets call
--     TS.HitBox / TS.HitZone with the same box or cylinder that hit the monsters (basic attacks M1Chop, skills
--     SkillChop). A tree's body = an upright box around the trunk (radius from its height) up into the crown.
--   * Felled (HP 0): every part hidden (Transparency / CanCollide kept in GVTr / GVCc), a stump part inside the
--     model, FX TreeFell (Controllers/Trees: a local copy topples toward the blow, thuds, breaks into blocks);
--     Trees.Respawn s later the parts come back (FX TreeGrow: the local copy grows from the stump). Runtime only.
--   * Logs = item "Wood" (shown as "Log"): LogDrop parts tagged "LogDrop" bounce out of the falling tree (server
--     physics, anchored once they settle), walk over them (PickRadius) or press their prompt. Only the top chopper
--     may take them for OwnerLock s. Trees.DailyLogs per player per UTC day (p.treeLogs = { d, n }); never Gems.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Net = require(Shared.Modules.Net)
local Hitbox = require(Shared.Modules.Hitbox)

local TS = {}
local R
local CFG = GameConfig.Trees
local LOG_ID = "Wood"

local trees = {} -- model -> entry
local grid = {} -- "cx,cz" -> { entry, ... }
local logs = {} -- part -> { owner, untilOwner, gone, settleAt }
local ready = false -- hits count once the world is dressed (a felled placeholder must not get dressed again)
local nagged = {} -- player -> os.clock() of the last "protected tree" note
local fullUntil = {} -- player -> os.clock() until which walk-over pickups wait (their bag was full)

local function cellKey(x, z)
	return math.floor(x / CFG.Cell) .. "," .. math.floor(z / CFG.Cell)
end

local function today()
	return math.floor(os.time() / 86400)
end

local function inSafe(pos)
	local ok, zones = pcall(function()
		return R.PvPService.SafeZones()
	end)
	if not ok or type(zones) ~= "table" then
		return false
	end
	local here = Vector2.new(pos.X, pos.Z)
	for _, z in ipairs(zones) do
		if (here - z.center).Magnitude <= z.radius then
			return true
		end
	end
	return false
end

-- ===== index =====
local function index(m)
	if trees[m] or not m:IsA("Model") or not CFG.Kinds[m:GetAttribute("Kind") or ""] then
		return
	end
	local base, h = m:GetAttribute("Base"), m:GetAttribute("Height")
	if typeof(base) ~= "Vector3" or type(h) ~= "number" or h <= 0 then
		return
	end
	local hp = math.clamp(math.floor(h / CFG.HpPerChop + 0.5), CFG.HpMin, CFG.HpMax)
	local e = {
		model = m,
		base = base,
		h = h,
		kind = m:GetAttribute("Kind"),
		r = math.clamp(h * 0.06, 1.1, 3) + 0.6, -- trunk half-width (+ slack: the voxel trunks are chunky)
		maxHp = hp,
		hp = hp,
		lastHit = 0,
		last = {}, -- player -> os.clock() of their last chop
		dmg = {}, -- player -> chops dealt
		landmark = h > CFG.MaxHeight,
		seq = 0,
	}
	e.safe = inSafe(base)
	-- the body: from the foot up into the lower crown
	e.boxH = h * 0.8
	e.cf = CFrame.new(base + Vector3.new(0, e.boxH / 2, 0))
	e.size = Vector3.new(e.r * 2, e.boxH, e.r * 2)
	trees[m] = e
	local k = cellKey(base.X, base.Z)
	grid[k] = grid[k] or {}
	table.insert(grid[k], e)
end

local function unindex(m)
	local e = trees[m]
	if not e then
		return
	end
	trees[m] = nil
	local list = grid[cellKey(e.base.X, e.base.Z)]
	for i = #(list or {}), 1, -1 do
		if list[i] == e then
			table.remove(list, i)
		end
	end
end

-- every indexed tree whose foot lies within `radius` (flat) of pos
local function near(pos, radius)
	local out = {}
	local c = CFG.Cell
	local x0, x1 = math.floor((pos.X - radius) / c), math.floor((pos.X + radius) / c)
	local z0, z1 = math.floor((pos.Z - radius) / c), math.floor((pos.Z + radius) / c)
	if (x1 - x0 + 1) * (z1 - z0 + 1) > 64 then
		return out -- a shape bigger than ~300 studs is not a chop
	end
	for cx = x0, x1 do
		for cz = z0, z1 do
			for _, e in ipairs(grid[cx .. "," .. cz] or {}) do
				local dx, dz = e.base.X - pos.X, e.base.Z - pos.Z
				if dx * dx + dz * dz <= radius * radius then
					table.insert(out, e)
				end
			end
		end
	end
	return out
end

-- ===== logs =====
local function profileOf(player)
	local ok, p = pcall(function()
		return R.DataService.Get(player)
	end)
	return ok and p or nil
end

-- how many more logs this player may get today
local function logsLeft(player)
	local p = profileOf(player)
	if not p then
		return 0
	end
	local d = today()
	if type(p.treeLogs) ~= "table" or p.treeLogs.d ~= d then
		p.treeLogs = { d = d, n = 0 }
	end
	return math.max(0, CFG.DailyLogs - (p.treeLogs.n or 0))
end

local function countLogs(player, n)
	local p = profileOf(player)
	if p and type(p.treeLogs) == "table" then
		p.treeLogs.n = (p.treeLogs.n or 0) + n
	end
end

local function removeLog(part)
	logs[part] = nil
	if part.Parent then
		part:Destroy()
	end
end

local function giveLog(player, part)
	local l = logs[part]
	if not l or l.taken then
		return false
	end
	if l.owner and l.owner ~= player and os.clock() < l.untilOwner then
		return false
	end
	if (fullUntil[player] or 0) > os.clock() then
		return false
	end
	if not R.InventoryService.AddItem(player, LOG_ID, 1) then
		fullUntil[player] = os.clock() + 4 -- bag full (AddItem says so): not again every tick while you stand there
		return false
	end
	l.taken = true
	local pos = part.Position
	removeLog(part)
	Net.Push(player, "Loot", { items = { { id = LOG_ID, qty = 1 } }, pos = pos })
	Net.FX("LogPick", { pos = pos }, pos, 120)
	return true
end

local function spawnLog(at, vel, owner)
	local p = Instance.new("Part")
	p.Name = "LogDrop"
	p.Size = Vector3.new(3.4, 1.5, 1.5)
	p.Color = Color3.fromRGB(120, 80, 48)
	p.Material = Enum.Material.Wood
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CFrame = CFrame.new(at) * CFrame.Angles(0, math.random() * 6.28, math.random() * 0.6)
	p.CanTouch = false
	p.CanQuery = false -- mob ground rays and pointer clicks pass through
	p.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.6, 0.35)
	p:SetAttribute("Owner", owner and owner.UserId or 0)
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "GVLogPick"
	pp.ActionText = "Pick up"
	pp.ObjectText = "Log"
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 10
	pp.RequiresLineOfSight = false
	pp.Parent = p
	local folder = workspace:FindFirstChild("LogDrops")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "LogDrops"
		folder.Parent = workspace
	end
	p.Parent = folder
	pcall(function()
		p:SetNetworkOwner(nil)
	end)
	p.AssemblyLinearVelocity = vel
	p.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 6
	CollectionService:AddTag(p, "LogDrop")
	logs[p] = { owner = owner, untilOwner = os.clock() + CFG.OwnerLock, gone = os.clock() + CFG.LogLife, settleAt = os.clock() + 3 }
	pp.Triggered:Connect(function(player)
		local root = R.PlayerService.Root(player)
		if root and p.Parent and (root.Position - p.Position).Magnitude <= pp.MaxActivationDistance + 4 then
			if not giveLog(player, p) and logs[p] and logs[p].owner and logs[p].owner ~= player then
				R.PlayerService.Notify(player, "Not yet: " .. logs[p].owner.DisplayName .. " felled this tree", "info")
			end
		end
	end)
	return p
end

-- ===== fall / regrow =====
local function hideParts(m)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "TreeStump" then
			if d:GetAttribute("GVTr") == nil then
				d:SetAttribute("GVTr", d.Transparency)
				d:SetAttribute("GVCc", d.CanCollide)
			end
		end
	end
end

local function regrow(e)
	local m = e.model
	e.felled, e.hp, e.dmg, e.last = false, e.maxHp, {}, {}
	if not m.Parent then
		return
	end
	local stump = m:FindFirstChild("TreeStump")
	if stump then
		stump:Destroy()
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("GVTr") ~= nil then
			d.Transparency = d:GetAttribute("GVTr")
			d.CanCollide = d:GetAttribute("GVCc") == true
			d:SetAttribute("GVTr", nil)
			d:SetAttribute("GVCc", nil)
		end
	end
	m:SetAttribute("Felled", nil)
	Net.FX("TreeGrow", { model = m, base = e.base, h = e.h }, e.base, 500)
end

local function fell(e, by, dir)
	local m = e.model
	e.felled = true
	e.seq += 1
	local seq = e.seq
	-- the top chopper owns the logs (ties: the one who landed the last chop)
	local top, best = by, e.dmg[by] or 0
	for pl, n in pairs(e.dmg) do
		if pl.Parent and n > best then
			top, best = pl, n
		end
	end
	hideParts(m) -- GVTr first: the client copies the look from it even when the hide arrives before the FX
	Net.FX("TreeFell", { model = m, base = e.base, dir = dir, h = e.h }, e.base, 500)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "TreeStump" then
			d.Transparency = 1
			d.CanCollide = false
		end
	end
	m:SetAttribute("Felled", os.time())
	-- the stump: a short block of trunk with a pale cut face
	local w = math.max(1.2, (e.r - 0.6) * 1.7)
	local stump = Instance.new("Part")
	stump.Name = "TreeStump"
	stump.Anchored = true
	stump.Size = Vector3.new(w, 1.4, w)
	stump.CFrame = CFrame.new(e.base + Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, math.random() * 6.28, 0)
	stump.Color = e.kind == "Palm" and Color3.fromRGB(140, 100, 62) or Color3.fromRGB(104, 70, 44)
	stump.Material = Enum.Material.Wood
	stump.TopSurface, stump.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	local cut = Instance.new("Part")
	cut.Name = "Cut"
	cut.Anchored = true
	cut.CanCollide = false
	cut.CanQuery = false
	cut.Size = Vector3.new(w * 0.78, 0.12, w * 0.78)
	cut.CFrame = stump.CFrame * CFrame.new(0, 0.72, 0)
	cut.Color = Color3.fromRGB(222, 182, 128)
	cut.Material = Enum.Material.SmoothPlastic
	cut.Parent = stump
	stump.Parent = m
	-- logs bounce out where the trunk lands (after the topple)
	local left = top and logsLeft(top) or 0
	local span = e.h >= CFG.BigHeight and CFG.LogsBig or CFG.LogsSmall
	local n = math.min(left, math.random(span[1], span[2]))
	if top and left <= 0 then
		R.PlayerService.Notify(top, "Your arms are tired: no more logs from trees today", "info")
	end
	if n > 0 then
		countLogs(top, n)
		task.delay(1.25, function()
			for i = 1, n do
				local along = e.h * (0.25 + 0.5 * (i - 0.5) / n)
				local at = e.base + dir * along + Vector3.new(0, 2.5, 0)
				local side = Vector3.new(-dir.Z, 0, dir.X) * (math.random() - 0.5) * 10
				spawnLog(at, dir * 4 + side + Vector3.new(0, 16 + math.random() * 8, 0), top)
			end
		end)
	end
	task.delay(CFG.Respawn, function()
		if e.seq == seq and e.felled then
			regrow(e)
		end
	end)
end

-- one chop of `chop` on tree e by `attacker`, landing at hitPos
local function chopTree(attacker, e, chop, hitPos)
	if e.felled or chop <= 0 then
		return
	end
	local root = R.PlayerService.Root(attacker)
	local from = root and root.Position or hitPos
	local dir = Hitbox.Flat(e.base - from) or Vector3.new(0, 0, -1)
	if e.safe or e.landmark then
		local now = os.clock()
		Net.FX("TreeHit", { model = e.model, pos = hitPos, dir = dir, safe = true }, e.base, 200)
		if e.safe and (not nagged[attacker] or now - nagged[attacker] > 20) then
			nagged[attacker] = now
			R.PlayerService.Notify(attacker, "Town trees cannot be felled", "info")
		end
		return
	end
	local now = os.clock()
	if e.last[attacker] and now - e.last[attacker] < CFG.HitGap then
		return
	end
	if now - e.lastHit > CFG.HealAfter then
		e.hp, e.dmg = e.maxHp, {}
	end
	e.last[attacker] = now
	e.lastHit = now
	e.hp -= chop
	e.dmg[attacker] = (e.dmg[attacker] or 0) + chop
	Net.FX("TreeHit", { model = e.model, pos = hitPos, dir = dir, k = math.max(0, e.hp) / e.maxHp }, e.base, 220)
	if e.hp <= 0 then
		fell(e, attacker, dir)
	end
end

-- ===== the hit shapes (CombatService) =====
-- a box (cf, size) that hit for `chop` (basic attack: M1Chop, skill: SkillChop)
function TS.HitBox(attacker, cf, size, chop)
	if not ready or typeof(cf) ~= "CFrame" then
		return
	end
	chop = chop or CFG.SkillChop
	for _, e in ipairs(near(cf.Position, Hitbox.Reach(size) + 4)) do
		if not e.felled and e.model.Parent and Hitbox.BoxBox(cf, size, e.cf, e.size) then
			local at = Hitbox.Closest(e.cf, e.size, cf.Position)
			chopTree(attacker, e, chop, at)
		end
	end
end

-- an upright cylinder (AoE zones)
function TS.HitZone(attacker, center, radius, height, chop)
	if not ready or typeof(center) ~= "Vector3" then
		return
	end
	chop = chop or CFG.SkillChop
	for _, e in ipairs(near(center, radius + 4)) do
		if not e.felled and e.model.Parent then
			local flat = Vector3.new(e.base.X - center.X, 0, e.base.Z - center.Z).Magnitude
			local y0, y1 = e.base.Y, e.base.Y + e.boxH
			if flat <= radius + e.r and center.Y + height / 2 >= y0 and center.Y - height / 2 <= y1 then
				local at = Vector3.new(e.base.X, math.clamp(center.Y, y0 + 1, y1), e.base.Z)
				chopTree(attacker, e, chop, at)
			end
		end
	end
end

-- dev / tests: how many trees are indexed
function TS.Count()
	local n = 0
	for _ in pairs(trees) do
		n += 1
	end
	return n
end

function TS.Init(registry)
	R = registry
end

function TS.Start()
	-- pickups: walk over them, settle (anchor) once still, vanish after LogLife
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 or not next(logs) then
			return
		end
		acc = 0
		local now = os.clock()
		local roots = {}
		for _, pl in ipairs(Players:GetPlayers()) do
			local root = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
			local hum = pl.Character and pl.Character:FindFirstChildOfClass("Humanoid")
			if root and hum and hum.Health > 0 then
				table.insert(roots, { pl = pl, root = root })
			end
		end
		for part, l in pairs(logs) do
			if not part.Parent or now > l.gone or part.Position.Y < -200 then
				removeLog(part)
			else
				if not part.Anchored and now > l.settleAt and part.AssemblyLinearVelocity.Magnitude < 1.5 then
					part.Anchored = true
				end
				for _, r in ipairs(roots) do
					if (r.root.Position - part.Position).Magnitude <= CFG.PickRadius then
						if giveLog(r.pl, part) then
							break
						end
					end
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(pl)
		nagged[pl], fullUntil[pl] = nil, nil
		for _, e in pairs(trees) do
			e.last[pl], e.dmg[pl] = nil, nil
		end
		for _, l in pairs(logs) do
			if l.owner == pl then
				l.owner = nil
			end
		end
	end)
	task.spawn(function()
		-- (the World is built before any service starts) wait for the world dressing (AssetService flags AssetsLoaded, then DressWorld runs in the same thread)
		local t0 = os.clock()
		while not ReplicatedStorage:GetAttribute("AssetsLoaded") and os.clock() - t0 < 60 do
			task.wait(0.5)
		end
		task.wait(2)
		local n = 0
		for _, m in ipairs(CollectionService:GetTagged("EnvProp")) do
			if m:IsDescendantOf(workspace) then
				index(m)
				n += 1
				if n % 400 == 0 then
					task.wait()
				end
			end
		end
		CollectionService:GetInstanceAddedSignal("EnvProp"):Connect(function(m)
			task.defer(function()
				if m:IsDescendantOf(workspace) then
					index(m)
				end
			end)
		end)
		CollectionService:GetInstanceRemovedSignal("EnvProp"):Connect(unindex)
		ready = true
		print(string.format("[TreeService] %d trees can be felled", TS.Count()))
	end)
end

return TS
