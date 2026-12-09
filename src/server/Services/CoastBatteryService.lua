-- CoastBatteryService (phase O8, docs/Plan-Origins-v2.md sec 3.2, owner 7 Dec 2026): shore guns of the faction
-- strongholds (Bastion Rock = Marines, Shackle Reef / Rumhold = Pirates) that shell SHIPS sailing in, by the ship's
-- faction + the captain's standing with the fort's owner (Config/CoastBatteries: numbers, spots, C.Level rules).
--   Friendly+ / same side : never fires, dips its flag
--   Neutral               : turrets track the ship, no fire
--   Unfriendly            : one warning shell into the water ahead of the bow + "Turn back", real fire inside CloseZone
--   Hostile / Hated       : real fire from FireZone
-- Only player ships whose bow points in (or that sit in the harbor) are shot; ships passing by, swimmers and people on
-- foot never are. Shells are slow lobs with a Telegraph landing marker (dodge by turning); hits go through
-- ShipService.DamageShip. Guns have HP (player cannonballs via ShipService impact(), melee via CombatService "Swing"):
-- whoever damages one is shelled for AggroSeconds; a destroyed gun costs its attackers standing and rebuilds in 10 min.
-- The guns are spawned at runtime in workspace.CoastBatteries (not baked: no WORLD_VERSION bump); the client
-- (Controllers/CoastBatteries) turns each turret toward its `Target` ObjectValue and draws muzzle flash + smoke.
-- Hook for O7 (sec 3.1, per-island grudge 1-4): CB.SetGrudgeSource(fn(player, islandId) -> 0..4) and CB.Raise.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local GameConfig = require(Shared.Config.GameConfig)
local Islands = require(Shared.Config.Islands)
local Factions = require(Shared.Config.Factions)
local C = require(Shared.Config.CoastBatteries)
local LivingWorld = require(Shared.Config.LivingWorld) -- R6 L5 (0.1.298): the guns cover a friend under fire

local CB = {}
local R

local SEA = GameConfig.SeaLevel or 0
local forts = {} -- runtime forts: { cfg, island, center, radius, owner, name, guns = {} }
local overrides = {} -- player -> forced level (Dev tab "Coast Batteries: test")
local aggro = {} -- player -> { [owner faction] = until (os.clock) }
local warned = {} -- ship id -> { [fort index] = os.clock }
local covered = {} -- player -> { [fort index] = os.clock } (R6 L5: "the guns cover you" told)
local saluted = {} -- ship id -> { [fort index] = os.clock }
local folder

-- O7 (lane S3, Services/WelcomeService): the per-island grudge step 0..4 (islandId "ShackleReef" / "BastionRock");
-- read only when that service exists, so the guns work before it lands
local function welcomeGrudge(player, islandId)
	local W = R and R.WelcomeService
	if W and type(W.Grudge) == "function" then
		return W.Grudge(player, islandId)
	end
	return 0
end
local grudgeSource = welcomeGrudge

local function flat(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function worldXZ(island, lx, lz)
	return C.WorldXZ(island, lx, lz, Islands.Scale or 1)
end

-- ground height under (x, z): the first solid map part (World / Handmade), trees and props skipped
local function groundY(x, z)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = { folder }
	params.FilterDescendantsInstances = skip
	local roots = { workspace:FindFirstChild("World"), workspace:FindFirstChild("Handmade") }
	local from = Vector3.new(x, SEA + 260, z)
	for _ = 1, 8 do
		local hit = workspace:Raycast(from, Vector3.new(0, -320, 0), params)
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
		local isProp = prop and CollectionService:HasTag(prop, "EnvProp")
		if mapPart and p.CanCollide and p.Transparency < 0.6 and not isProp then
			return hit.Position.Y
		end
		table.insert(skip, p)
		params.FilterDescendantsInstances = skip
	end
	return nil
end

-- ===== the guns' looks (voxel blocks, built in code like ShipModel / Kit) =====
local function part(parent, size, cf, color, mat, shape, name)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanTouch = false
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = mat or Enum.Material.Slate
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	if name then
		p.Name = name
	end
	p.Parent = parent
	return p
end

-- a disc / drum standing up (Cylinder parts lie along X)
local function drum(parent, d, h, cf, color, mat)
	return part(parent, Vector3.new(h, d, d), cf * CFrame.Angles(0, 0, math.pi / 2), color, mat, Enum.PartType.Cylinder)
end

-- a tube along local -Z (the way the turret looks)
local function tube(parent, d, len, cf, color, mat, name)
	return part(parent, Vector3.new(len, d, d), cf * CFrame.Angles(0, math.pi / 2, 0), color, mat, Enum.PartType.Cylinder, name)
end

local WHITE, WHITE_D = Color3.fromRGB(236, 234, 228), Color3.fromRGB(200, 198, 192)
local NAVY, STEEL, STEEL_D = Color3.fromRGB(44, 70, 140), Color3.fromRGB(128, 142, 158), Color3.fromRGB(58, 62, 72)
local WOOD, WOOD_D, IRON = Color3.fromRGB(118, 84, 56), Color3.fromRGB(78, 56, 40), Color3.fromRGB(46, 46, 52)
local ROCK = Color3.fromRGB(122, 112, 100)

local function flag(m, at, cloth, pirate)
	part(m, Vector3.new(0.45, 10, 0.45), CFrame.new(at + Vector3.new(0, 5, 0)), Color3.fromRGB(70, 60, 52), Enum.Material.Wood, nil, "FlagPole")
	local f = part(m, Vector3.new(0.2, 2.8, 4.2), CFrame.new(at + Vector3.new(0, 8.6, 2.2)), cloth, Enum.Material.Fabric, nil, "Flag")
	f.CanCollide = false
	local mark = part(m, Vector3.new(0.24, 1.2, 1.2), f.CFrame, Color3.fromRGB(245, 245, 240), Enum.Material.Fabric, nil, "FlagMark")
	mark.CanCollide = false
	if pirate then -- a white skull block with two dark eyes
		for _, dz in ipairs({ -0.3, 0.3 }) do
			local eye = part(m, Vector3.new(0.28, 0.3, 0.3), f.CFrame * CFrame.new(0, 0.15, dz), Color3.fromRGB(20, 20, 24), Enum.Material.Fabric, nil, "FlagMark")
			eye.CanCollide = false
		end
	end
end

-- Marine: a white stone emplacement on the harbor wall, a stepped metal dome with twin barrels
local function buildDome(m, deck, base, depth)
	local h = deck.Y - (SEA - 8)
	local wall = CFrame.new(deck.Position - Vector3.new(0, h / 2, 0)) * deck.Rotation
	part(m, Vector3.new(18, h, 13), wall, WHITE, Enum.Material.Cobblestone, nil, "Base")
	part(m, Vector3.new(19, 1.2, 14), deck * CFrame.new(0, -0.6, 0), WHITE_D, Enum.Material.Slate)
	part(m, Vector3.new(19.2, 0.8, 14.2), deck * CFrame.new(0, -2, 0), NAVY, Enum.Material.Slate)
	part(m, Vector3.new(18.4, 1.2, 13.4), CFrame.new(deck.X, SEA + 0.6, deck.Z) * deck.Rotation, Color3.fromRGB(150, 160, 150), Enum.Material.Slate) -- wet waterline
	for _, c in ipairs({ { -7.8, -5.6 }, { 7.8, -5.6 }, { -7.8, 5.6 }, { 7.8, 5.6 } }) do -- merlons
		part(m, Vector3.new(3, 2.2, 2), deck * CFrame.new(c[1], 1.1, c[2]), WHITE, Enum.Material.Cobblestone)
	end
	if base == "wall" then -- wall stubs running along the shore on both sides
		for _, sx in ipairs({ -1, 1 }) do
			part(m, Vector3.new(10, h - 2, 6), CFrame.new(deck.Position - Vector3.new(0, h / 2 + 1, 0)) * deck.Rotation * CFrame.new(sx * 13.5, 0, 2), WHITE_D, Enum.Material.Cobblestone)
			part(m, Vector3.new(10, 1.4, 6.4), deck * CFrame.new(sx * 13.5, -2.4, 2), NAVY, Enum.Material.Slate)
		end
	end
	flag(m, (deck * CFrame.new(7.2, 0, 5.2)).Position, NAVY, false)
	-- the turret (rotates on the client around its pivot; built facing local -Z)
	local t = Instance.new("Model")
	t.Name = "Turret"
	t.Parent = m
	local piv = deck
	drum(t, 9.4, 3.4, piv * CFrame.new(0, 1.7, 0), WHITE, Enum.Material.Slate)
	drum(t, 9.6, 0.7, piv * CFrame.new(0, 3.2, 0), NAVY, Enum.Material.Slate)
	local y = 3.55
	for _, s in ipairs({ { 8.4, 1.1 }, { 6.8, 1.1 }, { 4.8, 1 }, { 2.6, 0.8 } }) do -- the voxel dome
		drum(t, s[1], s[2], piv * CFrame.new(0, y + s[2] / 2, 0), STEEL, Enum.Material.Metal)
		y += s[2]
	end
	part(t, Vector3.new(1.4, 0.6, 1.4), piv * CFrame.new(0, y + 0.3, 0.4), STEEL_D, Enum.Material.Metal) -- hatch
	part(t, Vector3.new(5.4, 2.6, 2.2), piv * CFrame.new(0, 2.2, -4.3), STEEL_D, Enum.Material.Metal) -- mantlet
	local L = depth
	for i, sx in ipairs({ -1.25, 1.25 }) do
		tube(t, 1.1, L, piv * CFrame.new(sx, 2.3, -4.8 - L / 2) * CFrame.Angles(math.rad(6), 0, 0), STEEL_D, Enum.Material.Metal, "Barrel" .. i)
		tube(t, 1.5, 0.9, piv * CFrame.new(sx, 2.3 + math.sin(math.rad(6)) * L / 2, -4.6 - L) * CFrame.Angles(math.rad(6), 0, 0), IRON, Enum.Material.Metal)
	end
	t.WorldPivot = piv
	return t, 2.3 + math.sin(math.rad(6)) * L / 2, 4.8 + L
end

-- Pirate: an old ship's long gun on a wooden carriage, on a wreck chunk or a rock stack
local function buildSalvage(m, deck, base, depth)
	local h = deck.Y - (SEA - 8)
	local mid = CFrame.new(deck.Position - Vector3.new(0, h / 2, 0)) * deck.Rotation
	if base == "cliff" then
		part(m, Vector3.new(17, h, 15), mid, ROCK, Enum.Material.Rock, nil, "Base")
		part(m, Vector3.new(13, h * 0.7, 11), mid * CFrame.new(-5, -h * 0.15, 5) * CFrame.Angles(0, 0.4, 0), ROCK:Lerp(Color3.new(0, 0, 0), 0.12), Enum.Material.Rock)
		part(m, Vector3.new(8, h * 0.55, 8), mid * CFrame.new(7, -h * 0.22, -4) * CFrame.Angles(0, -0.3, 0), ROCK:Lerp(Color3.new(1, 1, 1), 0.08), Enum.Material.Rock)
		part(m, Vector3.new(13, 0.8, 11), deck * CFrame.new(0, -0.4, 0), WOOD, Enum.Material.WoodPlanks)
		for _, sx in ipairs({ -1, 1 }) do -- a log rail
			part(m, Vector3.new(0.9, 1.2, 11), deck * CFrame.new(sx * 6.1, 0.6, 0), WOOD_D, Enum.Material.Wood)
		end
	else -- a broken hull chunk run aground, its ribs sticking up, barnacles at the waterline
		part(m, Vector3.new(12, h, 17), mid * CFrame.Angles(0, 0, math.rad(4)), WOOD_D, Enum.Material.WoodPlanks, nil, "Base")
		part(m, Vector3.new(12.4, 1.6, 17.4), CFrame.new(deck.X, SEA + 0.4, deck.Z) * deck.Rotation, Color3.fromRGB(96, 110, 92), Enum.Material.Slate)
		part(m, Vector3.new(12.6, 0.9, 16), deck * CFrame.new(0, -0.45, 0), WOOD, Enum.Material.WoodPlanks)
		for k = -1, 1 do
			for _, sx in ipairs({ -1, 1 }) do
				local rib = part(m, Vector3.new(0.9, 4.5 + (k + 1) * 0.8, 0.9), deck * CFrame.new(sx * 6.4, 1.8, k * 5) * CFrame.Angles(0, 0, sx * -0.28), WOOD_D, Enum.Material.Wood)
				rib.CanCollide = false
			end
		end
		drum(m, 1.6, 6, deck * CFrame.new(-3.8, 2.2, 6.2) * CFrame.Angles(0.3, 0, 0.2), WOOD_D, Enum.Material.Wood).CanCollide = false -- mast stump
	end
	for _, c in ipairs({ { -4.5, 4.5 }, { 4.2, 5 } }) do -- powder kegs
		drum(m, 1.8, 2, deck * CFrame.new(c[1], 1, c[2]), Color3.fromRGB(110, 72, 44), Enum.Material.Wood)
	end
	flag(m, (deck * CFrame.new(5, 0, 6)).Position, Color3.fromRGB(26, 24, 28), true)
	local t = Instance.new("Model")
	t.Name = "Turret"
	t.Parent = m
	local piv = deck
	part(t, Vector3.new(4.4, 1.6, 5.8), piv * CFrame.new(0, 1.3, 0), WOOD, Enum.Material.Wood) -- carriage
	part(t, Vector3.new(4.6, 0.6, 1.2), piv * CFrame.new(0, 2.3, 1.6), WOOD_D, Enum.Material.Wood)
	for _, c in ipairs({ { -2.4, -1.9 }, { 2.4, -1.9 }, { -2.4, 1.9 }, { 2.4, 1.9 } }) do -- wheels (axle along X)
		part(t, Vector3.new(0.6, 1.9, 1.9), piv * CFrame.new(c[1], 0.95, c[2]), WOOD_D, Enum.Material.Wood, Enum.PartType.Cylinder)
	end
	local L = depth
	local tilt = math.rad(8)
	tube(t, 1.6, L, piv * CFrame.new(0, 2.6, 0.6 - L / 2) * CFrame.Angles(tilt, 0, 0), IRON, Enum.Material.Metal, "Barrel1")
	tube(t, 2.1, 0.8, piv * CFrame.new(0, 2.6 + math.sin(tilt) * L / 2, 0.9 - L) * CFrame.Angles(tilt, 0, 0), IRON, Enum.Material.Metal)
	part(t, Vector3.new(2, 2, 2), piv * CFrame.new(0, 2.6, 1.3), IRON, Enum.Material.Metal, Enum.PartType.Ball) -- breech
	t.WorldPivot = piv
	return t, 2.6 + math.sin(tilt) * L / 2, L - 0.4
end

local function hpBar(m, adornee)
	local bb = Instance.new("BillboardGui")
	bb.Name = "HP"
	bb.Size, bb.StudsOffsetWorldSpace, bb.AlwaysOnTop, bb.MaxDistance = UDim2.fromOffset(120, 12), Vector3.new(0, 11, 0), true, 520
	bb.Adornee = adornee
	bb.Enabled = false
	local back = Instance.new("Frame")
	back.Size, back.BackgroundColor3, back.BorderSizePixel = UDim2.fromScale(1, 1), Color3.fromRGB(20, 18, 22), 0
	back.Parent = bb
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size, fill.BackgroundColor3, fill.BorderSizePixel = UDim2.fromScale(1, 1), Color3.fromRGB(235, 80, 60), 0
	fill.Parent = back
	bb.Parent = m
	return bb, fill
end

local function buildGun(gun)
	if gun.model then
		gun.model:Destroy()
	end
	local fort, g, T = gun.fort, gun.cfg, gun.type
	local ground = groundY(gun.x, gun.z) or SEA
	local deckY = math.max(ground, SEA + 4) + (g.lift or 0) + 1.2
	gun.restYaw = math.atan2(-(gun.x - fort.center.X), -(gun.z - fort.center.Z)) -- the deck's -Z (look) points away from the island
	local deck = CFrame.new(gun.x, deckY, gun.z) * CFrame.Angles(0, gun.restYaw, 0)
	local m = Instance.new("Model")
	m.Name = fort.cfg.type .. "Battery"
	local turret, muzzleY, muzzleOut
	if fort.cfg.type == "Dome" then
		turret, muzzleY, muzzleOut = buildDome(m, deck, g.base, T.barrelLen)
	else
		turret, muzzleY, muzzleOut = buildSalvage(m, deck, g.base, T.barrelLen)
	end
	for _, p in ipairs(turret:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide = false -- turns on the client: never a wall that moves under someone
		end
	end
	local target = Instance.new("ObjectValue")
	target.Name = "Target"
	target.Parent = m
	m:SetAttribute("Owner", fort.owner)
	m:SetAttribute("Island", fort.island.id)
	m:SetAttribute("RestYaw", gun.restYaw)
	m:SetAttribute("Gun", gun.key)
	m.PrimaryPart = m:FindFirstChild("Base")
	m.Parent = folder
	CollectionService:AddTag(m, "CoastBattery")
	gun.model, gun.turret, gun.targetValue = m, turret, target
	gun.pivot = deck.Position
	gun.muzzleY, gun.muzzleOut = muzzleY, muzzleOut
	gun.bar, gun.fill = hpBar(m, turret:FindFirstChildWhichIsA("BasePart"))
	gun.hp, gun.max, gun.dead = T.hp, T.hp, false
	gun.hitters = {}
	gun.lastHit = 0
	gun.nextShot = os.clock() + 2
end

-- ===== who is welcome =====
-- level 0..3 (Config/CoastBatteries C.LevelNames) of this captain at a fort of `owner` (Marine / Pirate) on island `islandId`
function CB.Hostility(player, owner, islandId, shipFaction)
	local p = R.PlayerService.Profile(player)
	local a = aggro[player]
	local raised = a and a[owner] and os.clock() < a[owner] and 3 or nil
	local okG, grudge = pcall(grudgeSource, player, islandId)
	return C.Level({
		owner = owner,
		tier = player:GetAttribute("RepTier_" .. owner) or 0,
		score = p and R.RepService.Score(p, owner) or 0,
		shipFaction = shipFaction,
		enemy = Factions.Enemy[owner],
		grudge = okG and tonumber(grudge) or 0,
		raised = raised,
		test = overrides[player],
	})
end

-- O7 (sec 3.1): fn(player, islandId) -> grudge step 0..4; step 4 makes that island's guns open fire.
-- Default = WelcomeService.Grudge (above); nil puts the default back
function CB.SetGrudgeSource(fn)
	grudgeSource = type(fn) == "function" and fn or welcomeGrudge
end

-- mark a player hostile to an owner's forts for `seconds` (a battery hit, or later an O7 event)
function CB.Raise(player, owner, seconds)
	aggro[player] = aggro[player] or {}
	aggro[player][owner] = math.max(aggro[player][owner] or 0, os.clock() + (seconds or C.AggroSeconds))
end

-- ===== shooting =====
local function overShip(s, pos, extra)
	local l = s.root.CFrame:PointToObjectSpace(Vector3.new(pos.X, s.root.Position.Y, pos.Z))
	return math.abs(l.X) <= (s.width or 10) / 2 + extra and math.abs(l.Z) <= (s.length or 20) / 2 + extra
end

local function shipFwd(s)
	local yaw = s.yaw or 0
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

local function muzzle(gun, toward)
	local d = Vector3.new(toward.X - gun.pivot.X, 0, toward.Z - gun.pivot.Z)
	d = d.Magnitude > 0.1 and d.Unit or Vector3.new(-math.sin(gun.restYaw), 0, -math.cos(gun.restYaw))
	return gun.pivot + Vector3.new(0, gun.muzzleY, 0) + d * gun.muzzleOut, d
end

local function crewOf(ship)
	local list = {}
	if ship.owner then
		list[ship.owner] = true
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if R.ShipService.IsAboard and R.ShipService.IsAboard(pl, ship) then
			list[pl] = true
		end
	end
	return list
end

-- one shell from `gun` at `ship`; warn = a warning shot that lands in open water past the bow (no damage)
local function shell(gun, ship, side, warn)
	if not (ship.root and ship.root.Parent) then
		return
	end
	local T = gun.type
	local pos = ship.root.Position
	local v = ship.root.AssemblyLinearVelocity
	v = Vector3.new(v.X, 0, v.Z)
	local from, dir = muzzle(gun, pos)
	local target = pos
	local t = 0
	for _ = 1, 2 do
		t = flat(from, target) / C.ShellSpeed + 0.4
		target = pos + v * t * (warn and 1 or C.Lead)
	end
	if warn then
		target += shipFwd(ship) * ((ship.length or 20) / 2 + C.WarnAhead)
	else
		local perp = Vector3.new(-dir.Z, 0, dir.X)
		target += perp * side * 3.5 + Vector3.new((math.random() * 2 - 1) * C.Scatter, 0, (math.random() * 2 - 1) * C.Scatter)
	end
	target = Vector3.new(target.X, SEA, target.Z)
	t = flat(from, target) / C.ShellSpeed + 0.4
	local mid = (from + target) / 2
	local reach = flat(from, target) / 2 + 500
	Net.FX("Telegraph", { kind = "circle", pos = target + Vector3.new(0, 0.6, 0), radius = C.SplashRadius, time = t, dodge = true, sea = true }, mid, reach)
	Net.FX("BatteryShell", { gun = gun.model, from = from, to = target, t = t, warn = warn or nil, kind = gun.fort.cfg.type }, mid, reach)
	task.delay(t, function()
		local hit = false
		if not warn and ship.root and not ship.sinking and R.ShipService.Alive(ship) and overShip(ship, target, C.SplashRadius * 0.5) then
			hit = true
			R.ShipService.DamageShip(ship, T.damage + (T.pct or 0) * (ship.maxHp or 0))
		end
		Net.FX(hit and "Explosion" or "Splash", { pos = target, radius = C.SplashRadius }, target, 600)
	end)
end

local function volley(gun, ship, now)
	local T = gun.type
	gun.nextShot = now + T.reload * (0.9 + math.random() * 0.2)
	for i = 1, T.shells do
		local side = T.shells == 1 and 0 or (i == 1 and -1 or 1)
		task.delay((i - 1) * 0.35, function()
			if not gun.dead then
				shell(gun, ship, side, false)
			end
		end)
	end
end

local function notifyCrew(ship, text, kind)
	for pl in pairs(crewOf(ship)) do
		R.PlayerService.Notify(pl, text, kind)
	end
end

-- can this gun bear on `pos` (range + its arc around the way it faces)?
local function bears(gun, pos)
	local d = flat(gun.pivot, pos)
	if d > gun.type.range or d < 4 then
		return false, d
	end
	local rest = Vector3.new(-math.sin(gun.restYaw), 0, -math.cos(gun.restYaw))
	local to = Vector3.new(pos.X - gun.pivot.X, 0, pos.Z - gun.pivot.Z).Unit
	return rest:Dot(to) >= math.cos(math.rad(gun.type.arc)), d
end

local function stepFort(fi, fort, now)
	local best = {} -- gun -> { ship, prio, d }
	local maxZone = math.max(C.FireZone, C.WarnZone, C.SaluteZone) + 40
	for _, ship in pairs(R.ShipService.List()) do
		local owner = ship.owner
		if owner and owner.Parent and ship.root and ship.model and not ship.sinking and not ship.test then
			local pos = ship.root.Position
			local dC = flat(pos, fort.center)
			local shore = dC - fort.radius
			if shore <= maxZone then
				local level = CB.Hostility(owner, fort.owner, fort.island.id, ship.model:GetAttribute("Faction"))
				local toC = Vector3.new(fort.center.X - pos.X, 0, fort.center.Z - pos.Z)
				local coming = shore <= C.InnerZone or (toC.Magnitude > 1 and shipFwd(ship):Dot(toC.Unit) >= C.ApproachCos)
				local a = aggro[owner]
				local angry = a and a[fort.owner] and now < a[fort.owner]
				if level == 0 then
					local sl = saluted[ship.id] or {}
					saluted[ship.id] = sl
					if coming and shore <= C.SaluteZone and now - (sl[fi] or -1e9) >= C.SaluteEvery then
						sl[fi] = now
						for _, gun in ipairs(fort.guns) do
							if not gun.dead and flat(gun.pivot, pos) <= gun.type.range then
								Net.FX("BatterySalute", { gun = gun.model }, gun.pivot, 700)
							end
						end
						R.PlayerService.Notify(owner, "⚓ " .. fort.name .. " dips its flag to you: welcome in.", "good")
					end
				else
					local fire = (angry and shore <= C.FireZone)
						or (coming and level >= 3 and shore <= C.FireZone)
						or (coming and level == 2 and shore <= C.CloseZone)
					local wl = warned[ship.id] or {}
					warned[ship.id] = wl
					if not fire and level == 2 and coming and shore <= C.WarnZone and now - (wl[fi] or -1e9) >= C.WarnAgain then
						-- one warning shell from the gun that bears best
						local wGun, wD
						for _, gun in ipairs(fort.guns) do
							local ok, d = bears(gun, pos)
							if ok and not gun.dead and (not wGun or d < wD) then
								wGun, wD = gun, d
							end
						end
						if wGun then
							wl[fi] = now
							wGun.nextShot = math.max(wGun.nextShot, now + 2)
							wGun.targetValue.Value = ship.model
							shell(wGun, ship, 0, true)
							notifyCrew(ship, "💥 " .. fort.name .. ": TURN BACK! That was a warning shot. Come closer and the guns fire for real.", "bad")
						end
					end
					if fire and not (warned[ship.id].told or {})[fi] then
						warned[ship.id].told = warned[ship.id].told or {}
						warned[ship.id].told[fi] = true
						notifyCrew(ship, "🔥 " .. fort.name .. "'s guns open fire on your ship! Turn away or dodge the red circles.", "bad")
					elseif not fire and warned[ship.id].told then
						warned[ship.id].told[fi] = nil
					end
					local prio = fire and 2 or 1
					for _, gun in ipairs(fort.guns) do
						if not gun.dead then
							local ok, d = bears(gun, pos)
							if ok then
								local b = best[gun]
								if not b or prio > b.prio or (prio == b.prio and d < b.d) then
									best[gun] = { ship = ship, prio = prio, d = d }
								end
							end
						end
					end
				end
			end
		end
	end
	-- R6 L5 (0.1.298, docs/Plan-LivingWorld.md): a ship attacking a player this fort likes (level 0 = Friendly+ or
	-- the same side), near the fort's shore, is shelled too: an enemy-faction NPC ship, or a player ship whose
	-- captain is not liked here. Merchants (Town) and the fort's own side are never shot.
	local A = LivingWorld.Aid
	for _, victim in pairs(R.ShipService.List()) do
		local vo = victim.owner
		if vo and vo.Parent and victim.root and not victim.sinking and not victim.test
			and flat(victim.root.Position, fort.center) - fort.radius <= C.FireZone + 120
			and CB.Hostility(vo, fort.owner, fort.island.id, victim.model and victim.model:GetAttribute("Faction")) == 0 then
			for _, foe in pairs(R.ShipService.List()) do
				if foe ~= victim and foe.root and foe.model and not foe.sinking and not foe.test
					and (foe.target == victim or (victim.hitBy == foe and now - (victim.hitByAt or -1e9) <= A.FortRecent)) then
					local enemy
					if foe.npc then
						enemy = foe.npc.faction ~= fort.owner and foe.npc.faction ~= "Town" and not foe.consortOf
					elseif foe.owner and foe.owner.Parent then
						enemy = CB.Hostility(foe.owner, fort.owner, fort.island.id, foe.model:GetAttribute("Faction")) >= 1
					end
					local fpos = foe.root.Position
					if enemy and flat(fpos, fort.center) - fort.radius <= C.FireZone then
						for _, gun in ipairs(fort.guns) do
							if not gun.dead then
								local ok, d = bears(gun, fpos)
								local b = best[gun]
								if ok and (not b or b.prio < 2 or d < b.d) then
									best[gun] = { ship = foe, prio = 2, d = d }
								end
							end
						end
						covered[vo] = covered[vo] or {}
						if now - (covered[vo][fi] or -1e9) >= A.AnnounceEvery then
							covered[vo][fi] = now
							R.PlayerService.Notify(vo, "🏰 " .. string.format(A.FortLine, fort.name), "good")
						end
					end
				end
			end
		end
	end
	for _, gun in ipairs(fort.guns) do
		if gun.dead then
			if now >= gun.rebuildAt then
				buildGun(gun)
			end
		else
			if gun.hp < gun.max and now - gun.lastHit >= C.RegenAfter then
				gun.hp = gun.max
				gun.hitters = {}
				gun.bar.Enabled = false
				gun.fill.Size = UDim2.fromScale(1, 1)
			end
			local b = best[gun]
			local want = b and b.ship.model or nil
			if gun.targetValue.Value ~= want then
				gun.targetValue.Value = want
			end
			if b and b.prio == 2 and now >= gun.nextShot then
				volley(gun, b.ship, now)
			end
		end
	end
end

-- ===== damage to the guns =====
local function destroyGun(gun)
	gun.dead = true
	gun.rebuildAt = os.clock() + C.RebuildSeconds
	gun.targetValue.Value = nil
	gun.bar.Enabled = false
	local at = gun.pivot + Vector3.new(0, 3, 0)
	Net.FX("Explosion", { pos = at, radius = 26 }, at, 700)
	for _, p in ipairs(gun.turret:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = true
			p.AssemblyLinearVelocity = Vector3.new(math.random(-30, 30), math.random(30, 60), math.random(-30, 30))
			game:GetService("Debris"):AddItem(p, 6)
		end
	end
	for _, p in ipairs(gun.model:GetChildren()) do
		if p:IsA("BasePart") then
			p.Color = p.Color:Lerp(Color3.fromRGB(30, 26, 24), 0.45)
		end
	end
	local base = gun.model.PrimaryPart
	if base then
		local smoke = Instance.new("Smoke")
		smoke.Color, smoke.Opacity, smoke.RiseVelocity, smoke.Size = Color3.fromRGB(60, 58, 56), 0.35, 8, 6
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(0, base.Size.Y / 2 + 1, 0)
		att.Parent = base
		smoke.Parent = att
	end
	gun.model:SetAttribute("Dead", true)
	local fac = Factions.Info[gun.fort.owner]
	for pl in pairs(gun.hitters) do
		if pl.Parent then
			R.RepService.Add(pl, { [gun.fort.owner] = C.DestroyRep })
			CB.Raise(pl, gun.fort.owner, C.AggroSeconds * 2)
			R.PlayerService.Notify(pl, "💥 You wrecked a gun of " .. gun.fort.name .. ". The " .. (fac and fac.name or gun.fort.owner) .. " will remember this.", "bad")
		end
	end
end

local function hitGun(gun, damage, player)
	if gun.dead or damage <= 0 then
		return
	end
	gun.hp -= damage
	gun.lastHit = os.clock()
	local first = not gun.hitters[player]
	gun.hitters[player] = true
	local a = aggro[player]
	local wasAngry = a and a[gun.fort.owner] and os.clock() < a[gun.fort.owner]
	CB.Raise(player, gun.fort.owner, C.AggroSeconds)
	if first and not wasAngry then
		R.PlayerService.Notify(player, "⚠ You fired on " .. gun.fort.name .. "! Its guns turn on you.", "bad")
	end
	gun.bar.Enabled = true
	gun.fill.Size = UDim2.fromScale(math.clamp(gun.hp / gun.max, 0, 1), 1)
	local at = gun.pivot + Vector3.new(0, 5, 0)
	Net.FX("Damage", { pos = at, amount = math.floor(damage), kind = "cannon", src = player.UserId }, at, 600)
	if gun.hp <= 0 then
		destroyGun(gun)
	end
end

-- ShipService impact(): a player's cannonball splash at `pos` (radius r). true = it hit a battery
function CB.CannonHit(pos, r, damage, player)
	if not player then
		return false
	end
	local hit = false
	for _, fort in ipairs(forts) do
		if flat(pos, fort.center) <= fort.radius + 80 then
			for _, gun in ipairs(fort.guns) do
				if not gun.dead and flat(pos, gun.pivot) <= r * 0.6 + 9 then
					hit = true
					hitGun(gun, damage, player)
				end
			end
		end
	end
	return hit
end

-- CombatService "Swing" at the air: a player standing by a gun hits it by hand
function CB.MeleeHit(player, from, dir, range, atk)
	for _, fort in ipairs(forts) do
		if flat(from, fort.center) <= fort.radius + 60 then
			for _, gun in ipairs(fort.guns) do
				if not gun.dead then
					local to = Vector3.new(gun.pivot.X - from.X, 0, gun.pivot.Z - from.Z)
					if to.Magnitude <= range + 8 and math.abs(from.Y - gun.pivot.Y) < 12 and (to.Magnitude < 1 or to.Unit:Dot(dir) > 0.3) then
						task.delay(0.2, hitGun, gun, (atk or 0) * C.MeleeMult, player)
						return
					end
				end
			end
		end
	end
end

-- ===== Dev tab (GuildWarService runAdmin "coastbattery"): value checked against a fixed list =====
local TEST_LEVELS = { Friendly = 0, Neutral = 1, Unfriendly = 2, Hostile = 3 }
function CB.Admin(player, value)
	value = tostring(value or "")
	if #value > 40 then
		return false, "bad value"
	end
	if TEST_LEVELS[value] then
		overrides[player] = TEST_LEVELS[value]
		return true, "Coast batteries now treat you as " .. value .. " (every fort). 'Real standing' clears it"
	elseif value == "real" then
		overrides[player] = nil
		aggro[player] = nil
		warned = {}
		saluted = {}
		return true, "Coast batteries use your real standing again"
	elseif value == "rebuild" then
		for _, fort in ipairs(forts) do
			for _, gun in ipairs(fort.guns) do
				buildGun(gun)
			end
		end
		return true, "Every coast battery rebuilt"
	elseif value == "status" then
		local lines = {}
		for _, fort in ipairs(forts) do
			local alive = 0
			for _, gun in ipairs(fort.guns) do
				alive += gun.dead and 0 or 1
			end
			local ship = R.ShipService.GetShipOf(player)
			local lv = CB.Hostility(player, fort.owner, fort.island.id, ship and ship.model and ship.model:GetAttribute("Faction") or player:GetAttribute("Faction"))
			table.insert(lines, fort.name .. " (" .. fort.owner .. "): you = " .. C.LevelNames[lv] .. ", guns " .. alive .. "/" .. #fort.guns)
		end
		return true, table.concat(lines, "\n")
	end
	local id = string.match(value, "^sail:(%a+)$")
	if id then
		local fort
		for _, f in ipairs(forts) do
			if f.island.id == id then
				fort = f
			end
		end
		if not fort then
			return false, "no fort on " .. id
		end
		local p = R.DataService.Get(player)
		if not p then
			return false, "not loaded"
		end
		-- a launch spot out at sea in front of the island (+Z side, toward Daybreak), bow pointing at the island
		-- S2 QA: 300 WORLD studs past the shore (inside FireZone / WarnZone, guns in range); the old raw +330 was
		-- scaled by Islands.Scale too and put the ship 508+ studs from every Rumhold gun (range 460): nothing fired
		local sx, sz = worldXZ(fort.island, 0, fort.island.raw and fort.island.raw.radius or 150)
		local out = Vector3.new(sx - fort.center.X, 0, sz - fort.center.Z)
		out = out.Magnitude > 0.01 and out.Unit or Vector3.zAxis
		local fx, fz = sx + out.X * 300, sz + out.Z * 300
		local away = Vector3.new(fx - fort.center.X, 0, fz - fort.center.Z)
		local yaw = math.atan2(away.X, away.Z) -- the bow faces -away (fwd = (-sin yaw, -cos yaw))
		R.ShipService.DespawnShipOf(player)
		local G = GameConfig.Ship.GridSize
		return R.ShipService.Launch(player, p.activeShip or 1, CFrame.new(fx, SEA - G * 0.5, fz) * CFrame.Angles(0, yaw, 0))
	end
	return false, "Friendly | Neutral | Unfriendly | Hostile | real | rebuild | status | sail:<IslandId>"
end

function CB.Init(registry)
	R = registry
end

function CB.Start()
	folder = Instance.new("Folder")
	folder.Name = "CoastBatteries"
	folder.Parent = workspace
	for _, fc in ipairs(C.Forts) do
		local island = Islands.ById[fc.island]
		if island and Factions.Info[fc.owner] and C.Types[fc.type] then
			local fort = {
				cfg = fc, island = island, owner = fc.owner, name = fc.name or island.name, guns = {},
				center = Vector3.new(island.x, SEA, island.z or 0), radius = island.radius,
			}
			for i, g in ipairs(fc.guns) do
				local x, z = worldXZ(island, g.x, g.z)
				table.insert(fort.guns, { fort = fort, cfg = g, type = C.Types[fc.type], x = x, z = z, key = fc.island .. "_" .. i })
			end
			table.insert(forts, fort)
		else
			warn("[CoastBatteryService] bad fort", fc.island, fc.owner, fc.type)
		end
	end
	-- after the map is dressed (AssetService swaps props at start): the guns read the ground height under them
	task.delay(3, function()
		for _, fort in ipairs(forts) do
			for _, gun in ipairs(fort.guns) do
				local ok, err = pcall(buildGun, gun)
				if not ok then
					warn("[CoastBatteryService] build", gun.key, err)
				end
			end
		end
		while true do
			task.wait(C.Tick)
			local now = os.clock()
			for fi, fort in ipairs(forts) do
				local ok, err = pcall(stepFort, fi, fort, now)
				if not ok then
					warn("[CoastBatteryService]", err)
				end
			end
			local live = R.ShipService.List()
			for id in pairs(warned) do
				if not live[id] then
					warned[id] = nil
				end
			end
			for id in pairs(saluted) do
				if not live[id] then
					saluted[id] = nil
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(pl)
		overrides[pl] = nil
		aggro[pl] = nil
		covered[pl] = nil
	end)
end

return CB
