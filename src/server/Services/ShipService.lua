-- ShipService: sailing (wind / Doldrums / Crimson Wall), cannons, 3-tier Marine+Pirate NPC ships, Leviathans
-- Physics: ships are unanchored assemblies driven by LinearVelocity + AlignOrientation (server-owned)
-- Players can walk the deck while the ship sails
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local Islands = require(Shared.Config.Islands)
local NPCShips = require(Shared.Config.NPCShips)
local ShipParts = require(Shared.Config.ShipParts).Parts
local ShipStats = require(Shared.Modules.ShipStats)
local ShipModel = require(Shared.Modules.ShipModel)
local ShipHull = require(Shared.Modules.ShipHull)
local SeaZones = require(Shared.Modules.SeaZones)
local Wind = require(Shared.Modules.Wind) -- Mastery v2 M5: wind direction
local Currents = require(Shared.Modules.Currents) -- Mastery v2 M5: sea currents
local Weather = require(Shared.Modules.Weather) -- Mastery v2 M6: storms + whirlpools
local WorldShape = require(Shared.Modules.WorldShape) -- W1: walls, the Doldrums, Backflow Peak
local Net = require(Shared.Modules.Net)
local Recruits = require(Shared.Config.Recruits)
local MasteryCfg = require(Shared.Config.Mastery)
local Reach = require(Shared.Modules.Reach)
local SailArt = require(Shared.Config.SailArt) -- 0.1.132: NPC pirate gangs
local ShipDamage = require(Shared.Modules.ShipDamage) -- Ships v3 N2: Rig / Helm / gun HP
local CollectionService = game:GetService("CollectionService")
local ItemDB = require(Shared.Modules.ItemDB) -- Ships v3 N3: item names on the repair prompts
local SoundsCfg = require(Shared.Config.Sounds)
local Factions = require(Shared.Config.Factions) -- Ships v3 N4: standing for ROB / RELEASE / RECRUIT
local Anim = require(Shared.Modules.Anim) -- Ships v3 N4: an NPC crew's hands go up (Mob_Yield)
local LivingWorld = require(Shared.Config.LivingWorld) -- R6 L5 (0.1.298): Navy / pirate ships help a friend under fire

local Ship = {}
local R
local ships = {} -- id -> ship
local nextId = 0
local folder
local cfg = GameConfig.Ship
local G = cfg.GridSize
local lastToast = {}

function Ship.Init(registry)
	R = registry
	folder = Instance.new("Folder")
	folder.Name = "Ships"
	folder.Parent = workspace
end

local function flat(a, b)
	return (Vector2.new(a.X, a.Z) - Vector2.new(b.X, b.Z)).Magnitude
end

local function wrapAngle(a)
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function toast(player, text, kind, key)
	key = player.UserId .. (key or text)
	if lastToast[key] and os.clock() - lastToast[key] < 4 then
		return
	end
	lastToast[key] = os.clock()
	R.PlayerService.Notify(player, text, kind)
end

-- ===== Ship construction =====
-- hull paint per faction (ShipModel.DressHull)
local HULL_STYLES = {
	None = { hull = Color3.fromRGB(140, 92, 56), trim = Color3.fromRGB(88, 58, 36), stripe = Color3.fromRGB(232, 192, 80) },
	Pirate = { hull = Color3.fromRGB(70, 50, 40), trim = Color3.fromRGB(38, 28, 24), stripe = Color3.fromRGB(196, 44, 44) },
	Marine = { hull = Color3.fromRGB(240, 240, 246), trim = Color3.fromRGB(60, 100, 190), stripe = Color3.fromRGB(232, 192, 80) },
}

-- R5 (remake): every ship is GameConfig.WorldScale bigger than its design (the world grew x1.5 with it). The design,
-- the shipyard editor and ShipHull stay in design studs; the built model is scaled around the waterline point under
-- the root (so the waterline stays at sea level and the draft grows), and its speed / cannon range grow the same.
local SCALE = GameConfig.WorldScale or 1
local function scaleShipModel(model, pivot, S)
	if S == 1 then
		return
	end
	local parts, targets = {}, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local rel = pivot:ToObjectSpace(d.CFrame)
			table.insert(parts, d)
			table.insert(targets, pivot * (rel.Rotation + rel.Position * S))
		end
	end
	for _, part in ipairs(parts) do
		part.Size *= S
		for _, c in ipairs(part:GetChildren()) do
			if c:IsA("Attachment") then
				c.Position *= S
			elseif c:IsA("SpecialMesh") then
				c.Scale *= S
			elseif c:IsA("PointLight") or c:IsA("SpotLight") or c:IsA("SurfaceLight") then
				c.Range = math.min(60, c.Range * S)
			elseif c:IsA("JointInstance") then
				c.C0 = c.C0.Rotation + c.C0.Position * S
				c.C1 = c.C1.Rotation + c.C1.Position * S
			elseif c:IsA("SurfaceGui") and c.SizingMode == Enum.SurfaceGuiSizingMode.PixelsPerStud then
				c.PixelsPerStud /= S
			end
		end
	end
	for i, part in ipairs(parts) do
		part.CFrame = targets[i]
	end
end

-- 0.1.279 (owner: seats fixed to the boat, more seats): every Bench Seat (ShipHull thwart) gets a "Sit" prompt. The
-- Seat stays Disabled (walking over it never sits you down) except while someone is sitting on it
local function benchSeats(model)
	for _, s in ipairs(model:GetDescendants()) do
		if s:IsA("Seat") and s.Name == "BenchSeat" then
			local pp = Instance.new("ProximityPrompt")
			pp.Name = "GVSit"
			pp.ActionText = "Sit"
			pp.ObjectText = "Bench seat"
			pp.HoldDuration = 0
			pp.MaxActivationDistance = 9
			pp.RequiresLineOfSight = false
			pp.Parent = s
			pp.Triggered:Connect(function(pl)
				local hum = R.PlayerService.Humanoid(pl)
				if not hum or hum.Health <= 0 or s.Occupant or not s.Parent then
					return
				end
				if hum.SeatPart then
					hum.Sit = false -- from one seat to the next
					task.wait(0.1)
				end
				s.Disabled = false
				s:Sit(hum)
				task.delay(0.6, function()
					if not s.Occupant then
						s.Disabled = true
					end
				end)
			end)
			s:GetPropertyChangedSignal("Occupant"):Connect(function()
				pp.Enabled = s.Occupant == nil
				if not s.Occupant then
					s.Disabled = true
				end
			end)
		end
	end
end

-- 0.1.280 (owner, Ship Home H2): a bed aboard (Bunk / Bedroll) has a "Sleep" prompt = your spawn point on this ship
-- (p.shipBed = owner + slot + item). Only the captain and their party. Ship.BedSpawn finds it after a knock-out
local function bedPrompts(ship)
	-- 0.1.281 Ship Home H3: the Treasure Chest in a Captain's Cabin (ShipHomeService; the captain only)
	local chest = ship.model:FindFirstChild("TreasureChest", true)
	if chest and chest:IsA("BasePart") then
		local cp = Instance.new("ProximityPrompt")
		cp.Name = "GVChest"
		cp.ActionText = "Open"
		cp.ObjectText = "Treasure Chest"
		cp.HoldDuration = 0
		cp.MaxActivationDistance = 9
		cp.RequiresLineOfSight = false
		cp.Parent = chest
		cp.Triggered:Connect(function(pl)
			R.ShipHomeService.Open(pl, ship)
		end)
	end
	-- 0.1.283 Ship Home H4: the Cargo Hold (hatch: Go Below, ladder: Climb Up, shelves: the ship's stores)
	local box = ship.model:FindFirstChild("HoldRoom", true)
	if box and box:IsA("BasePart") then
		ship.holdBox = box
		local function holdPrompt(partName, action, object, fn)
			local at = ship.model:FindFirstChild(partName, true)
			if at and at:IsA("BasePart") then
				local hp = Instance.new("ProximityPrompt")
				hp.Name = "GVHold"
				hp.ActionText = action
				hp.ObjectText = object
				hp.HoldDuration = 0
				hp.MaxActivationDistance = 8
				hp.RequiresLineOfSight = false
				hp.Parent = at
				hp.Triggered:Connect(fn)
			end
		end
		holdPrompt("HoldHatch", "Go Below", "Cargo Hold", function(pl)
			R.ShipHomeService.GoBelow(pl, ship)
		end)
		holdPrompt("HoldLadder", "Climb Up", "Deck", function(pl)
			R.ShipHomeService.GoUp(pl, ship)
		end)
		holdPrompt("HoldStores", "Open", "Ship's Stores", function(pl)
			R.ShipHomeService.OpenHold(pl, ship)
		end)
	end
	-- 0.1.287 Ships v3 N5: the Galley Stove cooks like a campfire (CookService: the captain and their party)
	local stove = ship.model:FindFirstChild("GalleyFire", true)
	if stove and stove:IsA("BasePart") then
		pcall(R.CookService.DressStove, stove, ship)
	end
	for _, child in ipairs(ship.model:GetChildren()) do
		local def = child:IsA("Model") and ShipParts[child.Name]
		if def and def.bed and child.PrimaryPart then
			local pp = Instance.new("ProximityPrompt")
			pp.Name = "GVSleep"
			pp.ActionText = "Sleep"
			pp.ObjectText = "Wake up here (spawn point)"
			pp.HoldDuration = 0.8
			pp.MaxActivationDistance = 9
			pp.RequiresLineOfSight = false
			pp.Parent = child.PrimaryPart
			pp.Triggered:Connect(function(pl)
				Ship.SleepAboard(pl, ship, child)
			end)
		end
	end
end

local function buildShip(design, cf, opts)
	nextId += 1
	local minV, maxV = ShipModel.Bounds(design)
	local cx, cz = (minV.X + maxV.X) / 2, (minV.Z + maxV.Z) / 2
	local width, length = (maxV.X - minV.X) * G, (maxV.Z - minV.Z) * G
	local originCf = cf * CFrame.new(-cx * G, -minV.Y * G, cz * G)
	local phys
	if design.v == 2 then
		-- v0.25.152: a free-form hull sits as deep as its weight pushes it (ShipHull.Physics draft): keel at sea level - draft
		phys = ShipHull.Physics(design)
		originCf = originCf * CFrame.new(0, G * 0.5 - phys.draft, 0)
	end
	local model = ShipModel.BuildDesign(design, originCf, opts.colorFn)
	model.Name = opts.name
	-- a real hull around the block deck (dinghy / sloop / galleon by length): NPC ships only. v0.25.150 (owner):
	-- a player ship is exactly what they built (presets give a good-looking base), nothing is added on launch
	model:SetAttribute("SizeClass", ShipModel.SizeClass(maxV.Z - minV.Z))
	if opts.dress ~= false then
		local okHull, class = pcall(ShipModel.DressHull, model, design, originCf, opts.hullStyle)
		if okHull and class then
			model:SetAttribute("SizeClass", class)
		elseif not okHull then
			warn("[ShipService] hull dressing failed:", class)
		end
	end
	scaleShipModel(model, cf * CFrame.new(0, G * 0.5, 0), SCALE)
	width, length = width * SCALE, length * SCALE

	local root = Instance.new("Part")
	root.Name = "ShipRoot"
	root.Size = Vector3.new(math.max(width, 4), 2, math.max(length, 4))
	root.CFrame = cf * CFrame.new(0, 1, 0)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.RootPriority = 10
	root.CustomPhysicalProperties = PhysicalProperties.new(2, 0.3, 0.5)
	root.Parent = model
	model.PrimaryPart = root

	local cannonParts, specialParts = {}, {}
	local partList = ShipStats.Parts(design)
	-- v0.25.153 (#24 #25): v2 cannons carry their scaled stats + firing arcs (ShipHull.Arcs); the arcs ride on the
	-- cannon model as attribute "Arcs" so the client's aim preview picks the same guns
	local arcs = design.v == 2 and ShipHull.Arcs(design) or nil
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("Model") then
			local idx = child:GetAttribute("Index")
			local pdef = idx and partList[idx] and ShipParts[partList[idx].id]
			if pdef and pdef.cannon then
				local barrel = child:FindFirstChild("Barrel", true)
				local c = { model = child, muzzle = barrel and barrel:FindFirstChild("Muzzle"), damage = pdef.cannon.damage, range = pdef.cannon.range, reload = 1, speed = 1, readyAt = 0 }
				if arcs then
					local cs = ShipHull.CannonStats(partList[idx])
					c.damage, c.range, c.reload, c.speed, c.lob = cs.damage, cs.range, cs.reload, cs.speed, cs.lob
					c.fire = arcs[idx] and arcs[idx].fire or {}
					child:SetAttribute("Arcs", ShipHull.ArcString(c.fire))
					child:SetAttribute("Face", arcs[idx] and arcs[idx].face or 0)
					child:SetAttribute("Range", math.floor(c.range))
					c.port = not c.lob and ShipHull.PortSide(design, partList[idx]) or nil -- v0.25.155 (#34)
				end
				c.range *= SCALE -- R5: bigger world, bigger ships, longer shots
				child:SetAttribute("Range", math.floor(c.range))
				c.special = pdef.cannon.special
				table.insert(c.special and specialParts or cannonParts, c)
			end
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= root then
			d.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = d
			w.Parent = d
			d.Anchored = false
		end
	end
	local att = Instance.new("Attachment")
	att.Name = "RootAttachment"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.MaxForce = math.huge
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = Vector3.zero
	lv.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Attachment0 = att
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.MaxTorque = math.huge
	ao.Responsiveness = 14
	ao.CFrame = cf.Rotation
	ao.Parent = root
	root.Anchored = false
	model.Parent = folder
	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	local _, yaw = cf:ToOrientation()
	local ship = {
		id = nextId,
		model = model,
		root = root,
		lv = lv,
		ao = ao,
		design = design,
		radius = math.max(width, length) / 2,
		width = width,
		length = length,
		yaw = yaw,
		throttle = 0,
		steer = 0,
		speed = 0,
		lastVolley = 0,
		buffs = {},
		damageBy = {},
		cannons = cannonParts,
		specials = specialParts,
		seat = model:FindFirstChild("HelmSeat", true),
		list = phys and phys.list or 0, -- static lean from an off-centre load (v2 hulls)
		trim = phys and phys.trim or 0,
		heel = phys and phys.heel or 0, -- extra lean in turns under tall sails
		calmTime = 0,
		outCalmTime = 0,
		lostParts = 0,
	}
	ships[ship.id] = ship
	benchSeats(model)
	-- Ships v3 N2 (0.1.264): part HP (Shared/Modules/ShipDamage). Rig = sails + masts, Helm = helm + rudder, each
	-- cannon its own; the part models carry attribute "Sec" (random breaks leave them alone)
	local secModels, list = { Rig = {}, Helm = {} }, {}
	for _, child in ipairs(model:GetChildren()) do
		local idx = child:IsA("Model") and child:GetAttribute("Index")
		local it = idx and partList[idx]
		local pdef = it and ShipParts[it.id]
		local sec = ShipDamage.SectionOf(pdef)
		if sec then
			child:SetAttribute("Sec", sec)
			local k = design.v == 2 and ShipHull.WeightScale(it) or 1
			if sec == "Gun" then
				for _, c in ipairs(cannonParts) do
					if c.model == child then
						c.max = ShipDamage.GunMax(pdef, k)
						c.hp = c.max
					end
				end
			else
				table.insert(secModels[sec], child)
				table.insert(list, { def = pdef, k = k })
			end
		end
	end
	local mx = ShipDamage.Maxima(list)
	ship.sec = {}
	for _, name in ipairs({ "Rig", "Helm" }) do
		if mx[name] > 0 then
			ship.sec[name] = { hp = mx[name], max = mx[name], models = secModels[name] }
		end
	end
	return ship
end

local function setAttrs(ship)
	local m = ship.model
	m:SetAttribute("HP", math.floor(ship.hp))
	m:SetAttribute("MaxHP", ship.maxHp)
	m:SetAttribute("Speed", math.floor(ship.speed))
	m:SetAttribute("MaxSpeed", math.floor(ship.maxSpeed or 0))
	m:SetAttribute("Zone", ship.zone or "Lane")
	m:SetAttribute("Wind", ship.wind or 1)
	m:SetAttribute("ReloadEnd", ship.reloadEnd or 0)
	m:SetAttribute("Cannons", #ship.cannons)
	m:SetAttribute("Manned", ship.stats and ship.stats.cannonsManned or 0)
	m:SetAttribute("Crew", ship.stats and ship.stats.crew or 0)
	-- 0.1.114 (owner): a ship with no sails (the starter rowboat) hides SAIL - / SAIL + on the helm panel
	m:SetAttribute("HasSails", (ship.stats and ship.stats.thrust or 0) > 0)
	-- v0.25.155 (Plan-Ships-v2 phase 3): water in the hull, gun-port lids, kegs, the special weapons' reload
	m:SetAttribute("Flood", math.floor(ship.flood or 0))
	-- Ships v3 N2: part health for the ship card + overhead bars (0..1, -1 = this ship has none)
	local sec = ship.sec or {}
	m:SetAttribute("Rig", sec.Rig and math.floor(sec.Rig.hp / sec.Rig.max * 100 + 0.5) / 100 or -1)
	m:SetAttribute("Helm", sec.Helm and math.floor(sec.Helm.hp / sec.Helm.max * 100 + 0.5) / 100 or -1)
	local down, guns = 0, 0
	for _, c in ipairs(ship.cannons or {}) do
		down += (c.hp and c.hp <= 0) and 1 or 0
		guns += c.max and 1 or 0
	end
	m:SetAttribute("GunsDown", down)
	m:SetAttribute("Guns", guns)
	-- Ships v3 N3: open leaks + which repair points are needed (prompts shown only then)
	m:SetAttribute("Leaks", ship.leaks and #ship.leaks or 0)
	local pts = ship.points
	if pts then
		if pts.Hull then
			pts.Hull.Enabled = ship.hp < ship.maxHp - 0.5 or #(ship.lost or {}) > 0
		end
		if pts.Mast then
			pts.Mast.Enabled = sec.Rig ~= nil and sec.Rig.hp < sec.Rig.max
		end
		if pts.Helm then
			pts.Helm.Enabled = sec.Helm ~= nil and sec.Helm.hp < sec.Helm.max
		end
		for _, c in ipairs(ship.cannons or {}) do
			if c.prompt then
				c.prompt.Enabled = (c.hp or 1) <= 0
			end
		end
	end
	m:SetAttribute("PortsOpen", os.clock() < (ship.portsUntil or 0))
	m:SetAttribute("PortShut", ship.portShut or 0)
	if ship.kegMax then
		m:SetAttribute("Kegs", ship.kegs or 0)
	end
	if ship.specials and #ship.specials > 0 then
		m:SetAttribute("SpecialEnd", ship.specialEnd or 0)
	end
	-- Mastery v2 M3: the shot loaded in the main guns and the active-reload zone ("" = no try left)
	if not ship.npc then
		m:SetAttribute("Shot", ship.shot or "Round")
		-- Mastery v2 M5: sail factor from the wind angle, and the current under the hull (along the bow, -1..1)
		m:SetAttribute("SailK", math.floor((ship.sailK or 1) * 100 + 0.5) / 100)
		m:SetAttribute("Current", math.floor((ship.curAlong or 0) * 100 + 0.5) / 100)
		m:SetAttribute("CurrentK", math.floor((ship.curK or 0) * 100 + 0.5) / 100)
		-- Mastery v2 M6: storm strength and whirlpool pull under the hull (0..1)
		m:SetAttribute("Storm", math.floor((ship.stormK or 0) * 100 + 0.5) / 100)
		m:SetAttribute("Whirl", math.floor((ship.whirlK or 0) * 100 + 0.5) / 100)
		local a = ship.activeReload
		m:SetAttribute("ReloadStart", a and a.start or 0)
		m:SetAttribute("ReloadDur", a and a.dur or 0)
		m:SetAttribute("ReloadZone", (a and not a.used) and string.format("%.3f,%.3f,%.3f,%.3f", a.green[1], a.green[2], a.yellow[1], a.yellow[2]) or "")
	end
end

-- v0.25.155 (#34): which side's gun ports are shut because that side dips toward the water (1 starboard, -1 port)
local PORT_HEEL = 0.15
-- v0.25.155 (#32): water in the hull: each second FLOOD_LEAK of it turns into hull damage, each bilge pump cuts that
-- damage (PUMP_CUT each, at most PUMP_MIN left) and drains faster. Ships v3 N3 (0.1.272): the water comes in through
-- the open leaks (ShipDamage.Leak.FlowPct of the hull a second each), no longer with every hit
local FLOOD_LEAK, PUMP_CUT, PUMP_MIN = 0.12, 0.6, 0.2
local function portShutSide(ship)
	if ship.easy then
		return 0
	end
	local roll = ship.rollNow or 0
	return roll < -PORT_HEEL and 1 or (roll > PORT_HEEL and -1 or 0)
end

-- 0.1.280 Ship Home H2: sleep aboard = spawn point here (the captain + their party)
function Ship.SleepAboard(pl, ship, bed)
	if not (ship.model and ship.model.Parent) or ship.sinking or not ship.slot or not ship.owner then
		return
	end
	local owner = ship.owner
	if pl ~= owner and not (R.PartyService.Same and R.PartyService.Same(pl, owner)) then
		R.PlayerService.Notify(pl, "Only the captain and their crew can sleep aboard", "bad")
		return
	end
	local p = R.DataService.Get(pl)
	if not p then
		return
	end
	p.shipBed = { owner = owner.UserId, slot = ship.slot, item = bed:GetAttribute("Index") }
	local name = ship.model:GetAttribute("ShipName") or "ship"
	R.PlayerService.Notify(pl, "💤 Spawn point set: you wake up aboard the " .. name .. " while she floats", "good")
	Net.FX("Miss", { pos = bed:GetPivot().Position + Vector3.new(0, 4, 0), text = "Zzz", color = Color3.fromRGB(190, 220, 255) }, bed:GetPivot().Position, 120)
end

-- the bed to wake up on after a knock-out: the ship (owner + slot) must be out at sea and afloat; nil = ashore
function Ship.BedSpawn(player, p)
	local b = p and p.shipBed
	if type(b) ~= "table" then
		return nil
	end
	for _, s in pairs(ships) do
		if s.owner and s.owner.UserId == b.owner and s.slot == b.slot and not s.sinking and s.model and s.model.Parent then
			local pick
			for _, child in ipairs(s.model:GetChildren()) do
				local def = child:IsA("Model") and ShipParts[child.Name]
				if def and def.bed and child.PrimaryPart then
					if child:GetAttribute("Index") == b.item or not pick then
						pick = child -- the bed you slept in, else any bed of that ship (the design changed)
					end
				end
			end
			if pick then
				local at = pick.PrimaryPart.Position + Vector3.new(0, 1.5, 0)
				local look = s.root.CFrame.LookVector * Vector3.new(1, 0, 1)
				look = look.Magnitude > 0.01 and look.Unit or Vector3.zAxis
				R.PlayerService.Notify(player, "You wake up aboard the " .. (s.model:GetAttribute("ShipName") or "ship"), "info")
				return CFrame.lookAt(at, at + look)
			end
		end
	end
	return nil
end

function Ship.GetShipOf(player)
	for _, s in pairs(ships) do
		if s.owner == player and not s.sinking then
			return s
		end
	end
	return nil
end

local function shipUnder(player)
	local root = R.PlayerService.Root(player)
	if not root then
		return nil
	end
	for _, s in pairs(ships) do
		if not s.sinking and s.root and flat(root.Position, s.root.Position) <= s.radius + 4 and root.Position.Y > -12 and root.Position.Y < 80 then
			return s
		end
	end
	return nil
end

function Ship.IsOnShip(player)
	return shipUnder(player) ~= nil
end
Ship.Under = shipUnder -- U8 Legends batch 4: the ship you stand on ("Sail" events read its morale)

local function playersOn(ship)
	local list = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root and flat(root.Position, ship.root.Position) <= ship.radius + 6 and root.Position.Y > -15 then
			table.insert(list, pl)
		end
	end
	return list
end

local function despawn(ship)
	ships[ship.id] = nil
	pcall(R.SeaBeastService.ShipGone, ship) -- Sea Beasts v2: its beast looks for another ship or dives away
	if ship.model then
		ship.model:Destroy()
	end
end

function Ship.DespawnShipOf(player)
	local s = Ship.GetShipOf(player)
	if s then
		despawn(s)
	end
end

-- ===== Damage / sinking =====
local function hostile(a, b)
	if a == b or a.test or b.test then
		return false -- v0.25.155 (#21): a test sail fights nobody and nobody fights it
	end
	-- Ships v3 N7: a consort fleet that betrayed its captain fights that captain's ships and remaining consorts
	if a.turnedOn or b.turnedOn then
		local t, other = a.turnedOn and a or b, a.turnedOn and b or a
		if other.owner == t.turnedOn or other.consortOf == t.turnedOn then
			return true
		end
	end
	-- Ships v3 N4: a recruited NPC ship (consort) is on its captain's side: never against the captain or the
	-- captain's other ships; against players as its captain is; against NPC ships as its captain's standing says
	if a.consortOf or b.consortOf then
		local ao, bo = a.owner or a.consortOf, b.owner or b.consortOf
		if ao and bo then
			return ao ~= bo and R.PvPService.ShipsHostile(ao, bo)
		end
		local pl, other = ao or bo, ao and b or a
		return other.npc ~= nil and (pl:GetAttribute("RepTier_" .. other.npc.faction) or 0) < 1
	end
	if a.owner and b.owner then
		return R.PvPService.ShipsHostile(a.owner, b.owner)
	end
	-- R6 L3 (0.1.47): an NPC ship whose faction likes you (Friendly+, RepService) leaves you alone and fights its
	-- enemies around you; Neutral or worse = fair game both ways (a Marine player starts Friendly with the Marines)
	if a.owner and b.npc then
		return (a.owner:GetAttribute("RepTier_" .. b.npc.faction) or 0) < 1
	end
	if a.npc and b.owner then
		return (b.owner:GetAttribute("RepTier_" .. a.npc.faction) or 0) < 1
	end
	if a.npc and b.npc then
		if a.npc.faction == "Town" or b.npc.faction == "Town" then
			return a.npc.faction == "Pirate" or b.npc.faction == "Pirate" -- merchants: only pirates prey on them
		end
		return a.npc.faction ~= b.npc.faction
	end
	return false
end

-- Ships v3 N3 (owner: the pieces that fly off must come back with repairs): the real piece hides in the ship
-- (attribute "Lost", its Transparency / CanCollide kept in GVTr / GVCc) and a loose copy flies off; hull repairs
-- (repair point "Hull", full HP) put them back
local function breakRandomParts(ship, count)
	local candidates = {}
	for _, child in ipairs(ship.model:GetChildren()) do
		if child:IsA("Model") and child.Name ~= "Helm" and child.Name ~= "Crew" and child.Name ~= "Recruits" and not child:GetAttribute("Sec") and not child:GetAttribute("Lost") then
			table.insert(candidates, child)
		end
	end
	ship.lost = ship.lost or {}
	for _ = 1, math.min(count, #candidates - 6) do
		local real = table.remove(candidates, math.random(1, #candidates))
		local m = real:Clone()
		real:SetAttribute("Lost", true)
		for _, p in ipairs(real:GetDescendants()) do
			if p:IsA("BasePart") then
				p:SetAttribute("GVTr", p.Transparency)
				p:SetAttribute("GVCc", p.CanCollide)
				p.Transparency = 1
				p.CanCollide = false
			end
		end
		table.insert(ship.lost, real)
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				for _, w in ipairs(p:GetChildren()) do
					if w:IsA("WeldConstraint") then
						w:Destroy()
					end
				end
				p.Massless = false
				p.CanCollide = false
				p.Color = p.Color:Lerp(Color3.new(0.1, 0.1, 0.1), 0.6)
				p.AssemblyLinearVelocity = Vector3.new(math.random(-20, 20), 30, math.random(-20, 20))
			end
		end
		game:GetService("Debris"):AddItem(m, 6)
		m.Parent = workspace
	end
end

local sink

-- ===== sea monsters (v0.23.0: the Bay Serpent fights ships) =====
local function shipRadius(ship)
	return ship.radius or (ship.root and math.max(ship.root.Size.X, ship.root.Size.Z) / 2) or 10
end

-- ships whose hull is crossed by a strike line (from -> to, width)
function Ship.InLine(from, to, width)
	local out = {}
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local len = d.Magnitude
	if len < 0.1 then
		return out
	end
	d = d.Unit
	for _, ship in pairs(ships) do
		if ship.root and not ship.sinking then
			local rel = ship.root.Position - from
			local along = rel.X * d.X + rel.Z * d.Z
			local side = math.abs(rel.X * d.Z - rel.Z * d.X)
			local r = shipRadius(ship)
			if along >= -r and along <= len + r and side <= width / 2 + r * 0.6 then
				table.insert(out, ship)
			end
		end
	end
	return out
end

-- v0.25.17 (owner): skills fired from a deck hit hostile ships along their path (cannons are no longer the only option)
-- v0.25.50 (owner: skills never hit NPC hulls): standing on an NPC ship (boarding) is not "your" ship, so it can be hit
local function attackerShip(player)
	local src = shipUnder(player)
	return (src and not src.npc) and src or nil
end
local function skillHitList(player, list, damage)
	local src = attackerShip(player)
	local hit = false
	local d = R.PlayerService.Derived(player)
	damage *= 1 + (d and d.shipHitMult or 0) -- remake R3 talent Hull Breaker
	for _, s in ipairs(list) do
		if s ~= src and (not src or hostile(src, s)) and (src or s.npc) then
			Ship.DamageShip(s, damage, src, player)
			hit = true
		end
	end
	return hit
end

function Ship.SkillHitCircle(player, center, radius, damage)
	return skillHitList(player, Ship.InCircle(center, radius), damage)
end

function Ship.SkillHit(player, from, to, width, damage)
	return skillHitList(player, Ship.InLine(from, to, width), damage)
end

-- v0.25.42: the NPC ship a clicked part belongs to (basic attacks and targeted skills can smash hulls)
function Ship.NpcShipOf(inst)
	for _, s in pairs(ships) do
		if s.npc and not s.sinking and s.model and inst:IsDescendantOf(s.model) then
			return s
		end
	end
	return nil
end

function Ship.InCircle(center, radius)
	local out = {}
	for _, ship in pairs(ships) do
		if ship.root and not ship.sinking then
			local p = ship.root.Position
			if (Vector2.new(p.X, p.Z) - Vector2.new(center.X, center.Z)).Magnitude <= radius + shipRadius(ship) * 0.7 then
				table.insert(out, ship)
			end
		end
	end
	return out
end

-- a heavy blow: hull planks and deck pieces near `pos` break off and tumble into the sea, wood splinters fly
function Ship.Smash(ship, pos, count)
	if not ship.model or ship.sinking then
		return
	end
	local near = {}
	for _, p in ipairs(ship.model:GetDescendants()) do
		if p:IsA("BasePart") and p ~= ship.root and p.Transparency < 0.9 then
			-- only the hull planks (ShipModel.DressHull) and bow wedges break off: never the deck you stand on,
			-- the helm, masts or cannons
			local m = p:FindFirstAncestorOfClass("Model")
			local n = m and m.Name or ""
			local hullPiece = n == "Hull" or string.find(n, "Wedge", 1, true)
			if hullPiece then
				local dd = (p.Position - pos).Magnitude
				if dd < 14 then
					table.insert(near, { p = p, d = dd })
				end
			end
		end
	end
	table.sort(near, function(a, b)
		return a.d < b.d
	end)
	for i = 1, math.min(count or 3, #near) do
		local p = near[i].p
		for _, w in ipairs(p:GetChildren()) do
			if w:IsA("WeldConstraint") then
				w:Destroy()
			end
		end
		p.Massless = false
		p.CanCollide = false
		p.Color = p.Color:Lerp(Color3.new(0.12, 0.1, 0.08), 0.35)
		p.Parent = workspace
		p.AssemblyLinearVelocity = (p.Position - pos).Unit * math.random(18, 34) + Vector3.new(0, math.random(22, 38), 0)
		p.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8))
		game:GetService("Debris"):AddItem(p, 5)
	end
	Net.FX("ShipDebris", { pos = pos }, pos, 500)
end

-- ===== Ships v3 N2 (0.1.264): part damage (Shared/Modules/ShipDamage) =====
local function partsOf(models)
	local out = {}
	for _, m in ipairs(models) do
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				table.insert(out, p)
			end
		end
	end
	return out
end
local function smokeOn(model, on)
	local main = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not main then
		return
	end
	local sm = main:FindFirstChild("GVPartSmoke")
	if on and not sm then
		sm = Instance.new("Smoke")
		sm.Name = "GVPartSmoke"
		sm.Color = Color3.fromRGB(60, 55, 50)
		sm.Opacity = 0.35
		sm.RiseVelocity = 4
		sm.Size = 2
		sm.Parent = main
	elseif not on and sm then
		sm:Destroy()
	end
end
-- the rig is shot away: each mast topples into the sea (a loose copy) and the real one hides until it is fixed
local function rigDown(ship)
	local sec = ship.sec.Rig
	for _, m in ipairs(sec.models) do
		if m.Parent and not m:GetAttribute("Down") then
			local fall = m:Clone()
			for _, d in ipairs(fall:GetDescendants()) do
				if d:IsA("WeldConstraint") or d:IsA("Weld") then
					d:Destroy()
				end
			end
			m:SetAttribute("Down", true)
			for _, p in ipairs(partsOf({ m })) do
				p:SetAttribute("GVTr", p.Transparency)
				p:SetAttribute("GVCc", p.CanCollide)
				p.Transparency = 1
				p.CanCollide = false
			end
			fall:SetAttribute("Sec", nil)
			fall.Parent = workspace
			local side = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5)
			side = side.Magnitude > 0.01 and side.Unit or Vector3.xAxis
			for _, p in ipairs(fall:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Anchored = false
					p.Massless = false
					p.CanCollide = false
					p.AssemblyLinearVelocity = side * 10 + Vector3.new(0, 6, 0)
					p.AssemblyAngularVelocity = Vector3.new(side.Z, 0, -side.X) * 1.6
				end
			end
			game:GetService("Debris"):AddItem(fall, 7)
		end
	end
	Net.FX("Miss", { pos = ship.root.Position + Vector3.new(0, 14, 0), text = "MAST DOWN!" }, ship.root.Position, 600)
	Net.FX("ShipDebris", { pos = ship.root.Position + Vector3.new(0, 8, 0) }, ship.root.Position, 500)
end
local function rigUp(ship)
	for _, m in ipairs(ship.sec.Rig.models) do
		if m:GetAttribute("Down") then
			m:SetAttribute("Down", nil)
			for _, p in ipairs(partsOf({ m })) do
				p.Transparency = p:GetAttribute("GVTr") or 0
				p.CanCollide = p:GetAttribute("GVCc") == true
				p:SetAttribute("GVTr", nil)
				p:SetAttribute("GVCc", nil)
			end
		end
	end
end
local function nearAny(models, pos, dist)
	for _, m in ipairs(models) do
		if m.Parent then
			local pv = m:GetPivot().Position
			if Vector3.new(pv.X - pos.X, 0, pv.Z - pos.Z).Magnitude <= dist then
				return true
			end
		end
	end
	return false
end

-- a hit at `pos` worth `damage` (before the hull share): the parts near it take their share by `kind`
-- (ShipDamage.Shots). Gunner XP for torn rigging, a gun knocked out, a helm shot away.
function Ship.PartHit(ship, pos, damage, kind, player)
	if not ship.sec or ship.sinking or ship.test or damage <= 0 then
		return
	end
	local near = ShipDamage.NearDist * (kind == "Bomb" and ShipDamage.BombNear or 1)
	local high = (ShipDamage.Shots[kind] or {}).high
	local G2 = MasteryCfg.Gain
	local xp = 0
	for _, name in ipairs({ "Rig", "Helm" }) do
		local s = ship.sec[name]
		local k = ShipDamage.Mult(kind, name)
		if s and s.hp > 0 and k > 0 and ((name == "Rig" and high) or nearAny(s.models, pos, near)) then
			local before = s.hp
			s.hp = math.max(0, s.hp - damage * k)
			if name == "Rig" then
				xp += (before - s.hp) * G2.CannonPerDmg * (G2.RigHitK or 1)
				if s.hp <= 0 then
					rigDown(ship)
				end
			elseif s.hp <= 0 then
				xp += G2.HelmKnock or 0
				for _, m in ipairs(s.models) do
					smokeOn(m, true)
				end
				Net.FX("Miss", { pos = ship.root.Position + Vector3.new(0, 10, 0), text = "HELM SHOT AWAY!" }, ship.root.Position, 600)
			end
		end
	end
	local gk = ShipDamage.Mult(kind, "Gun")
	if gk > 0 then
		for _, c in ipairs(ship.cannons) do
			if c.hp and c.hp > 0 and c.model.Parent and nearAny({ c.model }, pos, near) then
				c.hp = math.max(0, c.hp - damage * gk)
				if c.hp <= 0 then
					xp += G2.GunKnock or 0
					c.model:SetAttribute("Broken", true)
					smokeOn(c.model, true)
					local at = c.model:GetPivot().Position
					Net.FX("Miss", { pos = at + Vector3.new(0, 4, 0), text = "GUN DOWN!" }, at, 500)
				end
			end
		end
	end
	if player and xp > 0 then
		R.MasteryService.Add(player, "Gunner", xp)
	end
	setAttrs(ship)
end

-- repairs mend the parts too (by the same share of their max); a part back above 0 works (and shows) again.
-- N3 brings the real repair points (Plank + hammer at each part).
local function healParts(ship, pct)
	if not ship.sec or pct <= 0 then
		return
	end
	for name, s in pairs(ship.sec) do
		local was = s.hp
		s.hp = math.min(s.max, s.hp + s.max * pct)
		if was <= 0 and s.hp > 0 then
			if name == "Rig" then
				rigUp(ship)
			else
				for _, m in ipairs(s.models) do
					smokeOn(m, false)
				end
			end
		end
	end
	for _, c in ipairs(ship.cannons) do
		if c.max then
			local was = c.hp
			c.hp = math.min(c.max, c.hp + c.max * pct)
			if was <= 0 and c.hp > 0 then
				c.model:SetAttribute("Broken", nil)
				smokeOn(c.model, false)
			end
		end
	end
end
Ship.HealParts = healParts

-- ===== Ships v3 N3 (0.1.272): leaks + repair points (Shared/Modules/ShipDamage D.Leak / D.Repair) =====
local leakSeq = 0
local function itemName(id)
	local def = ItemDB.Get(id)
	return def and def.name or id
end

-- lost hull pieces back in place (n of them); the break steps follow the hull HP again
local function restorePieces(ship, n)
	local k = 0
	while k < n and ship.lost and #ship.lost > 0 do
		local m = table.remove(ship.lost)
		if m.Parent then
			m:SetAttribute("Lost", nil)
			for _, p in ipairs(m:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Transparency = p:GetAttribute("GVTr") or 0
					p.CanCollide = p:GetAttribute("GVCc") == true
					p:SetAttribute("GVTr", nil)
					p:SetAttribute("GVCc", nil)
				end
			end
			k += 1
		end
	end
	if ship.maxHp and ship.maxHp > 0 then
		ship.lostParts = math.min(ship.lostParts or 0, math.max(0, math.floor((1 - ship.hp / ship.maxHp) * 4)))
	end
	return k
end

-- a repair prompt (client Controllers/ShipRepair runs the Timing Bar and asks RepairPointStart / Finish)
local function repairPrompt(parent, kind, point, gunId)
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "GVRepair"
	pp.ActionText = ShipDamage.Repair[kind].label
	local cost, bits = ShipDamage.RepairCost(kind, gunId), {}
	for _, id in ipairs({ "PatchPlanks", "Wood", "SailCloth", "IronIngot" }) do
		if cost[id] then
			local txt = cost[id] .. " " .. itemName(id)
			if id == ShipDamage.Plank then
				txt ..= " or " .. cost[id] * ShipDamage.WoodPerPlank .. " " .. itemName(ShipDamage.Wood) -- 0.1.470
			end
			table.insert(bits, txt)
		end
	end
	if ShipDamage.Repair[kind].hammer then
		table.insert(bits, "Hammer")
	end
	pp.ObjectText = table.concat(bits, " + ")
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 12
	pp.RequiresLineOfSight = false
	pp:SetAttribute("RepairKind", kind)
	pp:SetAttribute("RepairPoint", point)
	pp.Enabled = false
	CollectionService:AddTag(pp, "GVRepair")
	pp.Parent = parent
	return pp
end

local function deckTop(ship)
	local helm = ship.model:FindFirstChild("Helm")
	local main = helm and helm:IsA("Model") and helm.PrimaryPart
	if main then
		return main.Position.Y - G * SCALE / 2
	end
	return ship.root.Position.Y + ship.root.Size.Y / 2
end

-- the walkable deck under a spot: a ray down onto the ship's solid parts (sails, rigging and see-through bits are
-- skipped); deckTop is the fallback. Studio 0.1.276: on a Dinghy (no "Helm" model) deckTop gave the keel plank, 5
-- studs under the deck, so the points sat inside the hull
local function deckAt(ship, pos)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { ship.model }
	local from = Vector3.new(pos.X, ship.root.Position.Y + 40, pos.Z)
	for _ = 1, 8 do
		local hit = workspace:Raycast(from, Vector3.new(0, -60, 0), params)
		if not hit then
			break
		end
		local p = hit.Instance
		if p.CanCollide and p.Transparency < 1 and not p:IsA("Seat") and not p:IsA("VehicleSeat") and hit.Normal.Y > 0.6 then
			return hit.Position.Y
		end
		from = hit.Position - Vector3.new(0, 0.05, 0)
	end
	return deckTop(ship)
end

-- your own ship's fixed repair points: Hull (mid deck), Mast (at the first mast), Helm (beside the helm seat, where the
-- steerer stands; Studio 0.1.276: the Dinghy's helm part is its Rudder, which hangs off the stern over the water),
-- each gun
local function makeRepairPoints(ship)
	if not ship.owner or ship.test then
		return
	end
	local root = ship.root
	ship.points = {}
	local function at(kind, pos)
		local a = Instance.new("Attachment")
		a.Name = "GVRepair" .. kind
		a.Parent = root
		a.WorldPosition = Vector3.new(pos.X, deckAt(ship, pos) + 2.5, pos.Z)
		ship.points[kind] = repairPrompt(a, kind, kind)
	end
	at("Hull", root.Position + root.CFrame.LookVector * 2)
	local rig, helm = ship.sec and ship.sec.Rig, ship.sec and ship.sec.Helm
	if rig and rig.models[1] then
		at("Mast", rig.models[1]:GetPivot().Position + root.CFrame.RightVector * 2)
	end
	if helm and helm.models[1] then
		if ship.seat then
			at("Helm", ship.seat.Position + root.CFrame.RightVector * 3)
		else
			local wheel = helm.models[1]
			for _, m in ipairs(helm.models) do
				if m.Name == "Helm" then
					wheel = m
				end
			end
			-- pulled toward the middle of the ship so it stays over the deck
			local p = wheel:GetPivot().Position
			at("Helm", p + (root.Position - p) * Vector3.new(1, 0, 1) * 0.25)
		end
	end
	for i, c in ipairs(ship.cannons) do
		local main = c.max and (c.model.PrimaryPart or c.model:FindFirstChildWhichIsA("BasePart", true))
		if main then
			c.prompt = repairPrompt(main, "Gun", tostring(i), c.model.Name)
		end
	end
end

-- a spot on the hull side just over the waterline (ray from outside toward the keel line)
local function leakSpot(ship)
	local root = ship.root
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { ship.model }
	local y = GameConfig.SeaLevel + ShipDamage.Leak.AboveWater
	local w, l = ship.width or 10, ship.length or 20
	for _ = 1, 10 do
		local side = math.random() < 0.5 and -1 or 1
		local out = (root.CFrame * CFrame.new(side * (w / 2 + 8), 0, (math.random() - 0.5) * l * 0.6)).Position
		local inward = -root.CFrame.RightVector * side
		inward = Vector3.new(inward.X, 0, inward.Z)
		if inward.Magnitude > 0.01 then
			local hit = workspace:Raycast(Vector3.new(out.X, y, out.Z), inward.Unit * (w / 2 + 8), params)
			if hit and hit.Instance.Name ~= "GVLeak" and hit.Instance.Transparency < 1 then
				return hit.Position, hit.Normal, side
			end
		end
	end
	return nil
end

local function openLeak(ship)
	ship.leaks = ship.leaks or {}
	if ship.test or ship.sinking or #ship.leaks >= ShipDamage.LeakMax(ship.model:GetAttribute("SizeClass")) then
		return false
	end
	local pos, normal, side = leakSpot(ship)
	if not pos then
		return false
	end
	leakSeq += 1
	local p = Instance.new("Part")
	p.Name = "GVLeak"
	p.Size = Vector3.new(2.4, 1.8, 0.35)
	p.Color = Color3.fromRGB(38, 26, 18)
	p.Material = Enum.Material.Wood
	p.CanCollide, p.CanTouch, p.Massless, p.Anchored = false, false, true, false
	p.CFrame = CFrame.lookAt(pos + normal * 0.12, pos + normal * 3)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = ship.root, p
	w.Parent = p
	-- water spurting out of the hole (the hull is full of it), a gurgle, a LEAK tag
	local att = Instance.new("Attachment")
	att.Position = Vector3.new(0, -0.3, -0.25)
	att.Parent = p
	local spray = Instance.new("ParticleEmitter")
	spray.Name = "LeakSpray"
	spray.Color = ColorSequence.new(Color3.fromRGB(200, 235, 255), Color3.fromRGB(120, 190, 240))
	spray.EmissionDirection = Enum.NormalId.Front
	spray.Speed = NumberRange.new(7, 12)
	spray.SpreadAngle = Vector2.new(14, 10)
	spray.Acceleration = Vector3.new(0, -35, 0)
	spray.Lifetime = NumberRange.new(0.5, 0.8)
	spray.Rate = 45
	spray.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.7) })
	spray.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	spray.LightEmission = 0.25
	spray.Parent = att
	local snd = Instance.new("Sound")
	snd.SoundId = (SoundsCfg.WaterGush and SoundsCfg.WaterGush.id) or ""
	snd.Looped = true
	snd.Volume = 0.25
	snd.PlaybackSpeed = 0.7
	snd.RollOffMaxDistance = 120
	snd.Parent = p
	snd:Play()
	local tag = Instance.new("BillboardGui")
	tag.Name = "LeakTag"
	tag.Size = UDim2.fromOffset(70, 22)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	tag.MaxDistance = 350
	tag.LightInfluence = 0
	tag.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = Color3.fromRGB(30, 26, 44)
	t.BackgroundTransparency = 0.2
	t.Text = "LEAK"
	t.TextColor3 = Color3.fromRGB(120, 200, 255)
	t.FontFace = Font.fromEnum(Enum.Font.Arcade)
	t.TextSize = 14
	t.Parent = tag
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = t
	local id = tostring(leakSeq)
	if ship.owner and not ship.test then
		repairPrompt(p, "Leak", id).Enabled = true
	end
	p.Parent = ship.model
	table.insert(ship.leaks, { id = id, part = p, side = side })
	Net.FX("Miss", { pos = pos + Vector3.new(0, 4, 0), text = "LEAK!", color = Color3.fromRGB(120, 200, 255) }, pos, 400)
	return true
end

local function plugLeak(ship, leak, text)
	for i, l in ipairs(ship.leaks or {}) do
		if l == leak then
			table.remove(ship.leaks, i)
			local pos = l.part.Position
			l.part:Destroy()
			Net.FX("Miss", { pos = pos + Vector3.new(0, 4, 0), text = text or "PLUGGED!", color = Color3.fromRGB(140, 230, 255) }, pos, 300)
			return true
		end
	end
	return false
end

local function plugLeaks(ship, n, text)
	local k = 0
	while k < n and ship.leaks and #ship.leaks > 0 do
		plugLeak(ship, ship.leaks[1], text)
		k += 1
	end
	return k
end
Ship.OpenLeak = openLeak

-- RecruitService: a Carpenter aboard plugs a leak every Leak.CarpenterEvery s (without your planks). Returns true
-- while there are leaks to work on (the Carpenter does not patch the hull meanwhile)
function Ship.CarpenterTick(ship)
	if not ship or not ship.leaks or #ship.leaks == 0 then
		if ship then
			ship.carpAt = nil
		end
		return false
	end
	local now = os.clock()
	ship.carpAt = ship.carpAt or now
	if now - ship.carpAt >= ShipDamage.Leak.CarpenterEvery then
		ship.carpAt = now
		plugLeak(ship, ship.leaks[1], "CARPENTER PATCHED IT")
		setAttrs(ship)
	end
	return true
end

-- Dev tab "Ship Parts (N2)" (Admin `shippart`): the nearest NPC ship (any distance: it is a test tool), else your
-- own ship.
-- "chain" = a Chain Shot worth a third of the rig, "helm" = the helm shot away, "gun" = a Bomb on the first working
-- gun, "fix" = every part mended, "info" = the parts' HP
function Ship.AdminParts(player, what)
	local root = R.PlayerService.Root(player)
	if not root then
		return false, "no character"
	end
	-- N4 tests: "spawn:<NPCShips id>" puts one 220 studs off your bow (or in front of you), not tied to a segment
	if string.sub(what, 1, 6) == "spawn:" then
		local id = string.sub(what, 7)
		if not NPCShips.Ships[id] then
			return false, "no NPC ship " .. id
		end
		local mine = Ship.GetShipOf(player)
		local from = mine and mine.root or root
		local fwd = mine and Vector3.new(-math.sin(mine.yaw), 0, -math.cos(mine.yaw)) or Vector3.new(from.CFrame.LookVector.X, 0, from.CFrame.LookVector.Z).Unit
		local at = from.Position + fwd * 220
		local s = Ship.SpawnNpcAt(id, Vector3.new(at.X, GameConfig.SeaLevel, at.Z))
		return s ~= nil, s and ("spawned " .. NPCShips.Ships[id].name) or "spawn failed"
	end
	local ship, best = nil, math.huge
	for _, s in pairs(ships) do
		if s.npc and not s.sinking and s.root and s.sec then
			local d = (s.root.Position - root.Position).Magnitude
			if d < best then
				ship, best = s, d
			end
		end
	end
	-- "mine:<what>" = your own ship (N3 repair tests): mine:leak opens a leak, mine:hurt = hull -35% (pieces fly off)
	-- + a Chain Shot's worth on the rig + the helm and one gun shot away
	local mine = string.sub(what, 1, 5) == "mine:"
	if mine then
		what = string.sub(what, 6)
		ship = Ship.GetShipOf(player)
	end
	ship = ship or Ship.GetShipOf(player)
	if not ship or not ship.sec then
		return false, "no ship near"
	end
	if what == "leak" then
		local ok = openLeak(ship)
		setAttrs(ship)
		return ok, ok and ("leaks: " .. #ship.leaks) or "no room for a leak"
	elseif what == "hurt" then
		Ship.DamageShip(ship, math.min(ship.hp - 1, ship.maxHp * 0.35), nil, nil, true)
		local rig0, helm0 = ship.sec.Rig, ship.sec.Helm
		if rig0 then
			Ship.PartHit(ship, ship.root.Position, rig0.max * 0.5 / ShipDamage.Mult("Chain", "Rig"), "Chain", nil)
		end
		if helm0 then
			Ship.PartHit(ship, helm0.models[1]:GetPivot().Position, helm0.max / ShipDamage.Mult("Round", "Helm") + 1, "Round", nil)
		end
		for _, c in ipairs(ship.cannons) do
			if c.max and c.hp > 0 then
				c.hp = 0
				c.model:SetAttribute("Broken", true)
				smokeOn(c.model, true)
				break
			end
		end
		setAttrs(ship)
	end
	local none = { hp = 0, max = 0, models = {} }
	local rig, helm = ship.sec.Rig or none, ship.sec.Helm or none
	local function pivotOf(models)
		for _, m in ipairs(models) do
			if m.Parent then
				return m:GetPivot().Position
			end
		end
		return ship.root.Position
	end
	if (what == "chain" and rig.max <= 0) or (what == "helm" and helm.max <= 0) then
		return false, "this ship has no " .. (what == "chain" and "rig" or "helm")
	elseif what == "chain" then
		Ship.PartHit(ship, ship.root.Position, rig.max / 3 / ShipDamage.Mult("Chain", "Rig") + 1, "Chain", player)
	elseif what == "helm" then
		Ship.PartHit(ship, pivotOf(helm.models), helm.max / ShipDamage.Mult("Round", "Helm") + 1, "Round", player)
	elseif what == "gun" then
		for _, c in ipairs(ship.cannons) do
			if c.hp and c.hp > 0 and c.model.Parent then
				Ship.PartHit(ship, c.model:GetPivot().Position, c.max / ShipDamage.Mult("Bomb", "Gun") + 1, "Bomb", player)
				break
			end
		end
	elseif what == "fix" then
		healParts(ship, 1)
		setAttrs(ship)
	elseif what == "yield" and ship.npc then
		-- N4: strike its colours now (rig shot away / hull under Yield.HullBelow)
		if rig.max > 0 then
			rig.hp = 0
			rigDown(ship)
		else
			ship.hp = math.min(ship.hp, ship.maxHp * NPCShips.Yield.HullBelow * 0.9)
		end
		ship.event = nil
		setAttrs(ship)
	elseif (what == "storm" or what == "stormsink") and ship.npc then
		-- N4: a full-strength test storm right over it; stormsink also leaves it at 3% so the storm finishes it (wreck)
		Ship.TestStorm(ship.root.Position, 160, 180)
		if what == "stormsink" then
			ship.hp = math.min(ship.hp, ship.maxHp * 0.03)
			ship.yieldDone = true -- no white flag: let the sea have it
			ship.damageBy = {}
		end
		setAttrs(ship)
	end
	local up, all = 0, 0
	for _, c in ipairs(ship.cannons) do
		if c.max then
			all += 1
			up += c.hp > 0 and 1 or 0
		end
	end
	local state = ship.yielded and "  WHITE FLAG" or ship.leaving and "  sailing off" or ship.consortOf and ("  consort of " .. ship.consortOf.Name) or ""
	if ship.tackSide then
		state ..= "  tacking"
	end
	return true, string.format("%s: rig %d/%d  helm %d/%d  guns %d/%d  hull %d%%  wind x%.2f%s", ship.npc and "NPC ship" or "your ship",
		math.floor(rig.hp), rig.max, math.floor(helm.hp), helm.max, up, all, math.floor(ship.hp / math.max(1, ship.maxHp) * 100), ship.sailK or 1, state)
end

-- noFlood = this damage is the water / fire already in the hull (it adds no more water)
function Ship.DamageShip(ship, dmg, srcShip, player, noFlood)
	if ship.sinking or ship.test then
		return
	end
	if ship.npc and srcShip and srcShip.npc and not player and not ship.consortOf and not srcShip.consortOf then
		-- 0.1.192 (owner): NPC Marines sank the gang ships in 1-2 min; NPC-on-NPC fights now drag on (both stay in sight)
		dmg *= NPCShips.NpcVsNpc or 1
	end
	if ship.braceUntil and os.clock() < ship.braceUntil then
		dmg *= Recruits.Combos.Brace.cut -- N7 Brace!: the Carpenter's crew hold the hull together
	end
	ship.hp -= dmg
	ship.lastHitAt = os.clock() -- N6: docking right after a hit on a battered hull = fleeing (Ship.Dock)
	if ship.owner and srcShip and srcShip ~= ship then
		ship.hitBy, ship.hitByAt = srcShip, ship.lastHitAt -- R6 L5: who is attacking this player's ship (Ship.AidTarget)
	end
	if ship.owner then
		pcall(R.RecruitService.ShipHit, ship, dmg) -- CR1 (owner: parked ships can sink): alert the captain who is away
	end
	-- Ships v3 N3: a hard hit (or any hit on a hull under half) may hole the side: the water comes in there
	if not noFlood and ship.maxHp and ShipDamage.OpensLeak(ship.hp / ship.maxHp, dmg, ship.maxHp, math.random()) then
		openLeak(ship)
	end
	local key = player or (srcShip and (srcShip.owner or srcShip.consortOf)) -- N4: a consort's shots count for its captain
	if key then
		ship.damageBy[key] = (ship.damageBy[key] or 0) + dmg
		if ship.owner and key ~= ship.owner then
			R.PvPService.NoteDamage(key, ship.owner) -- 0.1.136: player ship hit by a player = PvP combat for both captains
		end
	end
	if srcShip and ship.npc and (srcShip.owner or srcShip.consortOf) and not ship.target and not ship.yielded then
		ship.target = srcShip
	end
	local proot = player and ship.crew and R.PlayerService.Root(player)
	if proot and flat(proot.Position, ship.root.Position) <= ship.radius + 10 then
		ship.provoker = player -- someone on (or right by) the deck is smashing the hull: the crew drop everything
	end
	Net.FX("ShipHit", { pos = ship.root.Position, amount = math.floor(dmg) }, ship.root.Position, 500)
	local lostSteps = math.floor((1 - ship.hp / ship.maxHp) * 4)
	if lostSteps > ship.lostParts then
		ship.lostParts = lostSteps
		breakRandomParts(ship, 2 + ship.lostParts)
	end
	setAttrs(ship)
	if ship.hp <= 0 then
		sink(ship)
	end
end

sink = function(ship)
	if ship.sinking then
		return
	end
	ship.sinking = true
	local top, topD = nil, 0
	for pl, d in pairs(ship.damageBy) do
		if pl.Parent and d > topD then
			top, topD = pl, d
		end
	end
	Net.FX("ShipSink", { pos = ship.root.Position, radius = ship.radius }, ship.root.Position, 800)
	if ship.owner and ship.slot then
		pcall(R.ShipHomeService.Spill, ship) -- 0.1.281 Ship Home H3: part of the Treasure Chest floats free
		-- 0.1.280 Ship Home H2: every bed aboard goes down with her (spawn points back ashore)
		for _, pl in ipairs(Players:GetPlayers()) do
			local pp = R.DataService.Get(pl)
			local b = pp and pp.shipBed
			if type(b) == "table" and b.owner == ship.owner.UserId and b.slot == ship.slot then
				pp.shipBed = nil
				R.PlayerService.Notify(pl, "Your bed went down with the " .. (ship.model:GetAttribute("ShipName") or "ship") .. ": you wake up ashore again", "bad")
			end
		end
	end
	if ship.npc then
		local def = ship.npc
		if ship.consortOf and ship.consortOf.Parent then
			R.PlayerService.Notify(ship.consortOf, "Your consort " .. (ship.model:GetAttribute("ShipName") or def.name) .. " went down!", "bad")
			if ship.fleet then
				pcall(Ship.FleetDrop, ship.consortOf, ship.fleet.seed) -- N7: gone from the saved fleet
			end
		end
		if ship.weatherBlow and not ship.consortOf then
			-- Ships v3 N4: the storm / whirlpool sank it: its cargo floats free for anyone (SeaEventService.Wreck)
			pcall(R.SeaEventService.Wreck, ship.root.Position, def)
			top = nil
		end
		if top and ship.consortOf == top then
			top = nil -- your own consort: nothing to loot
		end
		if top then
			R.PartyService.ShareExp(top, def.exp, def.exp * 0.6, ship.root.Position)
			if not ship.robbed then -- N4: a ship you already robbed has nothing left in the hold
				R.MonsterService.RollDrops(top, { drops = def.drops, beli = def.beli }, 1)
			end
			R.PvPService.OnShipSunk(top, def)
			R.QuestService.Event(top, "Sink", nil)
			local FruitsCfg = require(Shared.Config.Fruits)
			if not ship.robbed then
				R.FruitService.RollDrop(top, FruitsCfg.Drops.Ship[def.tier] or 0, def.name)
			end
			if def.tier >= 3 then
				Net.PushAll("Announce", { text = "💥 " .. top.DisplayName .. " sank a " .. def.name .. "!", kind = "ship" })
			end
		end
	elseif ship.owner then
		local owner = ship.owner
		local p = R.DataService.Get(owner)
		if p then
			p.shipSunk = true
			R.PlayerService.MarkDirty(owner)
		end
		if top and top ~= owner then
			R.PvPService.OnPlayerKilled(owner, top)
		end
		-- v0.25.53 (owner): no warp back to the island; you stay in the water and can call the ship again on the spot
		for _, pl in ipairs(playersOn(ship)) do
			R.PlayerService.Notify(pl, pl == owner and "Your ship sank! Uncork it again: Ship in a Bottle (BASIC set)" or "The ship sank!", "bad")
		end
	end
	if ship.event and ship.event.onSink then
		local okEv, evErr = pcall(ship.event.onSink, ship, top)
		if not okEv then
			warn("[ShipService] sea event sink:", evErr)
		end
	end
	ship.lv.VectorVelocity = Vector3.new(0, -4, 0)
	ship.ao.CFrame = CFrame.Angles(0, ship.yaw, 0) * CFrame.Angles(0.5, 0, 0.3)
	ship.ao.Responsiveness = 2
	task.delay(7, function()
		despawn(ship)
	end)
end

-- ===== Cannons =====
-- is a point over a ship's deck footprint (its rotated rectangle), give or take `extra` studs?
local function overShip(sh, pos, extra)
	local l = sh.root.CFrame:PointToObjectSpace(Vector3.new(pos.X, sh.root.Position.Y, pos.Z))
	return math.abs(l.X) <= sh.width / 2 + extra and math.abs(l.Z) <= sh.length / 2 + extra
end

-- v0.25.155 (#29): what a special weapon does to a ship it hits
-- 0.1.339: a rowed boat slows down once nobody rows it; 0.1.348 (owner: "stops within 3 s"): it glides to 0 in
-- ROW_COAST seconds from whatever speed it had when the rower let go
local ROW_COAST = 2.5
local HARPOON_SLOW, HARPOON_SECONDS, FIRE_SECONDS = 0.45, 6, 8
local TEST_RADIUS = 380 -- v0.25.155 (#21): how far a test sail may go from its launch spot
local function specialHit(gun, s, damage, srcShip, player)
	if gun.special == "harpoon" then
		s.slowUntil = os.clock() + HARPOON_SECONDS -- the line holds: that ship drags at HARPOON_SLOW of its speed
		if srcShip.root and s.root then
			Net.FX("HarpoonLine", { a = srcShip.root, b = s.root, t = HARPOON_SECONDS }, s.root.Position, 600)
		end
	elseif gun.special == "firepot" then
		s.burn = { untilT = os.clock() + FIRE_SECONDS, dps = damage * 0.5, src = srcShip, player = player }
		Net.FX("Burning", { model = s.model, seconds = FIRE_SECONDS }, s.root.Position, 600)
	end
end

-- `shot` (Mastery v2 M3) = a MasteryCfg.Gunner.Shots entry for a player's main guns (Chain / Bomb), else nil
local function impact(pos, damage, srcShip, player, lock, gun, shot)
	local hitSomething = false
	local splashK = shot and shot.splash or 1
	for _, s in pairs(ships) do
		if s ~= srcShip and not s.sinking and hostile(srcShip, s) then
			-- v0.24.0: hits are measured to the ship's whole hull (not a circle around its middle), and the ship the
			-- shot was aimed at counts a wider margin (it was moving while the ball flew)
			local extra = cfg.SplashRadius * splashK * (s == lock and 0.9 or 0.5)
			if overShip(s, pos, extra) then
				local kind = ShipDamage.ShotKind(shot) -- Ships v3 N2: the hull takes its share, the parts near the hit theirs
				Ship.DamageShip(s, damage * ShipDamage.Mult(kind, "Hull"), srcShip, player)
				Ship.PartHit(s, pos, damage, kind, player)
				if player and not s.test and not (srcShip and srcShip.test) then
					R.MasteryService.Add(player, "Gunner", MasteryCfg.Gain.CannonHit + damage * MasteryCfg.Gain.CannonPerDmg) -- remake R3
				end
				if gun and gun.special and not s.sinking then
					specialHit(gun, s, damage, srcShip, player)
				end
				hitSomething = true
			end
		end
	end
	if player then
		for _, mob in ipairs(R.MonsterService.InRadius(pos, cfg.SplashRadius * splashK + 4)) do
			R.MonsterService.Damage(mob, damage * 1.5 * (shot and shot.crew or 1), player, false, gun and gun.special == "firepot" and "fire" or "cannon")
			hitSomething = true
		end
	end
	if player and R.SeaEventService.CannonHit(pos, cfg.SplashRadius * splashK, damage, player) then -- 0.1.73 camp towers
		hitSomething = true
	end
	if player and R.CoastBatteryService.CannonHit(pos, cfg.SplashRadius * splashK, damage, player) then -- O8 fort guns
		hitSomething = true
	end
	Net.FX(hitSomething and "Explosion" or "Splash", { pos = Vector3.new(pos.X, math.max(pos.Y, 0), pos.Z), radius = cfg.SplashRadius * splashK }, pos, 600)
end

-- 0.1.73 (sea event Camp): a shore gun at `from` lobs a ball at a ship (aimed where it will be); a hit holes it
function Ship.FireAt(from, ship, damage)
	if not Ship.Alive(ship) then
		return
	end
	local target = ship.root.Position
	for _ = 1, 2 do
		local tt = flat(from, target) / cfg.CannonballSpeed + 0.25
		local v = ship.root.AssemblyLinearVelocity
		target = ship.root.Position + Vector3.new(v.X, 0, v.Z) * tt
	end
	target = Vector3.new(target.X + math.random(-6, 6), 0, target.Z + math.random(-6, 6))
	local t = flat(from, target) / cfg.CannonballSpeed + 0.25
	Net.FX("Cannonball", { from = from, to = target, t = t, lob = true }, from, 700)
	task.delay(t, function()
		local hit = Ship.Alive(ship) and overShip(ship, target, cfg.SplashRadius * 0.5)
		if hit then
			Ship.DamageShip(ship, damage)
		end
		Net.FX(hit and "Explosion" or "Splash", { pos = target, radius = cfg.SplashRadius }, target, 600)
	end)
end

-- every ship on the sea (read only)
function Ship.List()
	return ships
end

-- the hostile ship a shot is aimed at (the click landed on or near it), if any
local function aimedShip(srcShip, target)
	local best, bestD
	for _, s in pairs(ships) do
		if s ~= srcShip and not s.sinking and hostile(srcShip, s) and overShip(s, target, 18) then
			local d = flat(target, s.root.Position)
			if not best or d < bestD then
				best, bestD = s, d
			end
		end
	end
	return best
end

local function fireBall(from, target, damage, range, srcShip, player, gun, shot)
	local shotSpeed = cfg.CannonballSpeed * (gun and gun.speed or 1)
	-- lead a moving target ship: aim where it will be when the ball lands (v0.24.0: shots used to land behind
	-- sailing NPC ships, so they never got hit)
	local lock = player and aimedShip(srcShip, target) or nil
	if lock then
		local off = target - lock.root.Position
		for _ = 1, 2 do
			local tt = flat(from, target) / shotSpeed + 0.25
			local v = lock.root.AssemblyLinearVelocity
			target = lock.root.Position + Vector3.new(v.X, 0, v.Z) * tt + Vector3.new(off.X, 0, off.Z) * 0.5
		end
		target = Vector3.new(target.X, 0, target.Z)
	end
	local dir = Vector3.new(target.X - from.X, 0, target.Z - from.Z)
	local dist = dir.Magnitude
	if dist < 1 then
		return
	end
	if dist > range then
		target = from + dir.Unit * range
		target = Vector3.new(target.X, 0, target.Z)
		dist = range
	end
	local t = dist / shotSpeed + 0.25
	Net.FX("Cannonball", { from = from, to = target, t = t, lob = gun and gun.lob or nil, kind = (gun and gun.special) or (shot and shot.fx) or nil }, from, 700)
	task.delay(t, impact, target, damage, srcShip, player, lock, gun, shot)
end

-- the target's bearing from a point in the ship's own frame (0 = bow, 90 = starboard), as ShipHull.Arcs counts it
local function bearingOf(ship, pos, target)
	local fwd = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local to = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
	return math.deg(math.atan2(to:Dot(right), to:Dot(fwd)))
end

-- returns fired, bearing (how many guns could bear on the target, ready or not), shut (guns behind a shut port),
-- firedGuns (the cannon tables that fired)
-- `guns` = which list (ship.cannons by default; the special weapons use ship.specials)
-- `o` (Mastery v2 M3): { shot = Gunner.Shots entry, ignoreReload = true (Full Broadside) }
local function volley(ship, target, count, damageMult, player, spread, fixedDamage, guns, o)
	o = o or {}
	local chosen = {}
	local firedGuns = {}
	local bearing, shut = 0, 0
	local now = os.clock()
	local shutSide = player and portShutSide(ship) or 0
	for _, c in ipairs(guns or ship.cannons) do
		local main = c.model.PrimaryPart
		if main and main.Parent and not (c.hp and c.hp <= 0) then -- Ships v3 N2: a gun knocked out stays silent
			local pos = c.muzzle and c.muzzle.WorldPosition or main.Position
			local to = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
			if to.Magnitude > 1 then
				local ok, score
				if c.fire then
					-- v0.25.153 (#25): v2 guns fire only inside their (unblocked) arcs, each on its own reload
					local b = bearingOf(ship, pos, target)
					ok = ShipHull.InArc(c.fire, b)
					local face = c.model:GetAttribute("Face")
					score = ok and 1 - math.abs(ShipHull.Wrap180(b - (face or b))) / 180 or 0
				else
					local face = main.CFrame.LookVector
					score = Vector3.new(face.X, 0, face.Z).Unit:Dot(to.Unit)
					ok = score > 0.25
				end
				if ok and c.port and c.port == shutSide then
					ok = false -- v0.25.155 (#34): that side heels toward the water, its ports are shut
					shut += 1
				end
				if ok then
					bearing += 1
					if not player or o.ignoreReload or (c.readyAt or 0) <= now then
						table.insert(chosen, { c = c, pos = pos, dot = score })
					end
				end
			end
		end
	end
	table.sort(chosen, function(a, b)
		return a.dot > b.dot
	end)
	local fired = 0
	local n = math.min(count, #chosen)
	-- v0.25.53 (owner): a player's broadside flies in parallel lanes (each cannon keeps its offset from the group's
	-- middle), matching the aim preview drawn by the client (Sailing); NPC ships still converge on their target
	local center = Vector3.zero
	for i = 1, n do
		center += chosen[i].pos / n
	end
	for i = 1, n do
		local item = chosen[i]
		local err = spread and Vector3.new((math.random() - 0.5) * spread, 0, (math.random() - 0.5) * spread) or Vector3.zero
		local lane = player and Vector3.new(item.pos.X - center.X, 0, item.pos.Z - center.Z) or Vector3.zero
		task.delay((i - 1) * 0.09, fireBall, item.pos, target + lane + err, fixedDamage or item.c.damage * damageMult, item.c.range, ship, player, item.c, o.shot)
		if player then
			item.c.readyAt = now + cfg.ReloadTime * (ship.reloadMult or 1) * (ship.stationReload or 1) * (item.c.reload or 1)
		end
		fired += 1
		table.insert(firedGuns, item.c)
	end
	return fired, bearing, shut, firedGuns
end

-- ===== Player ships =====
local addRecruits -- v0.25.142, defined with addCrew below
local dropKeg -- v0.25.155, defined with the kegs below
-- `at` (CFrame, optional): where the ship appears (SummonShip in open water); else the nearest dock's launch spot
-- `testDesign` (v0.25.155, #21): a TEST SAIL of the builder's unsaved design: nothing is paid, it cannot be hurt,
-- fights nobody and stays near the yard (ShipyardService TestSail)
-- 0.1.292 (Sloop / Galleon x1.5): a dock's LaunchCf sits ~90 studs off the pier's tip with the stern toward it; a
-- ship longer than that (the new Galleon is ~180) is moved out along its heading so the stern stays clear of the pier
function Ship.DockLaunchCf(design, cf)
	local ok, mn, mx = pcall(ShipModel.Bounds, design)
	if not ok or not mn then
		return cf
	end
	local half = (mx.Z - mn.Z) * G * SCALE / 2
	local extra = math.max(0, half - 70)
	return extra > 0 and cf * CFrame.new(0, 0, -extra) or cf
end

function Ship.Launch(player, slot, at, testDesign)
	local p = R.DataService.Get(player)
	local design = testDesign or p.ships[slot]
	if not design then
		return false, "No ship design in that slot"
	end
	local derived = R.PlayerService.Derived(player) or {}
	-- CR1: only the sailors who sail (Guard Ship + followers boarding with you; Hold / Rest / knocked out stay ashore)
	local aboard, aboardSig = R.RecruitService.Aboard(player, true)
	local rb = Recruits.Bonus(aboard) -- v0.25.142: Rowers add speed, Gunners cut the reload
	local stats = ShipStats.Compute(design, p.crew, { shipSpeed = (derived.shipSpeed or 0) + rb.speed, shipHp = derived.shipHp })
	if not stats.valid then
		return false, stats.problem or "A ship needs 1 helm and at least 1 sail or oar bench"
	end
	local dock = R.WorldBuilder.NearestDock(R.PlayerService.Root(player).Position)
	if not at and (not dock or dock.distance > 160) then
		return false, "Go to a dock or shipyard"
	end
	if p.shipSunk and not testDesign then
		local cost = math.floor(stats.value * cfg.SinkRepairPct) + (cfg.SinkRepairBase or 200)
		-- U4 Island Affinity: the shipwrights of a Friendly island charge less
		local ok, mult = pcall(R.AffinityService.PriceMult, player, dock and dock.islandId, "Shipwright") -- (U5: a shipwright you saved cuts more)
		cost = math.floor(cost * (ok and mult or 1))
		-- 0.1.470: Logs too (GameConfig.Ship.SinkRepairWood); the ones you lack are paid in beli
		local sw = cfg.SinkRepairWood
		local logs, have = 0, 0
		if sw then
			logs = math.clamp(math.ceil(stats.value * sw.Per), sw.Min, sw.Max)
			have = math.min(logs, R.InventoryService.Count(player, ShipDamage.Wood))
			cost += (logs - have) * sw.LogBeli
		end
		if not R.PlayerService.AddBeli(player, -cost) then
			-- (logs you lack are already in the beli: say so, so chopping trees reads as the cheaper way)
			return false, "Your ship is sunk. Repair costs 🪙" .. cost .. (have > 0 and (" + " .. have .. " Log") or "") .. (logs > have and (" (bring " .. logs .. " Log to pay less)") or "")
		end
		if have > 0 then
			R.InventoryService.RemoveItem(player, ShipDamage.Wood, have)
		end
		p.shipSunk = false
		R.PlayerService.Notify(player, "Ship repaired (🪙" .. cost .. (have > 0 and (" + " .. have .. " Log") or "") .. ")", "info")
	end
	local ship = buildShip(design, at or Ship.DockLaunchCf(design, dock.launchCf), { name = "Ship_" .. player.UserId, dress = false, colorFn = ShipModel.FactionColorFn(p and p.faction) })
	ship.owner = player
	ship.stats = stats
	ship.slot = not testDesign and slot or nil -- 0.1.280: beds aboard remember which ship they are on
	bedPrompts(ship)
	ship.reloadMult = math.max(0.4, 1 - rb.reload - (derived.reloadCut or 0)) -- remake R3: Gunner perks / talents
	ship.easy = type(p.settings) == "table" and type(p.settings.client) == "table" and p.settings.client.shipEasy == true -- #23
	ship.pumps = stats.pumps or 0
	if (stats.kegs or 0) > 0 then
		ship.kegMax, ship.kegs = stats.kegs, stats.kegs
	end
	if testDesign then
		ship.test = true
		ship.testFrom = ship.root.Position
		ship.model:SetAttribute("Test", true)
	end
	ship.model:SetAttribute("Spyglass", stats.spyglass == true)
	ship.model:SetAttribute("Specials", #ship.specials)
	ship.recruitsAboard, ship.crewSig = aboard, aboardSig
	pcall(addRecruits, ship, aboard) -- 0.1.50: knocked-out sailors stay below
	if not testDesign then -- R6 L4 sea morale: a fresh ship sets out in good spirits
		ship.morale = GameConfig.SeaMorale.Start
		ship.crewN, ship.cooks = 0, 0
		for _, r in ipairs(aboard) do -- CR1: the sailors aboard
			ship.crewN += 1
			ship.cooks += r.prof == "Cook" and 1 or 0
		end
		ship.model:SetAttribute("Morale", ship.morale)
		pcall(R.LegendService.OnLaunch, player, design) -- U8 Legends: Shipwright's Masterpiece
	end
	ship.stations = {} -- R3 Station Assignment: userId -> field (stationTick)
	ship.maxHp = stats.hp
	ship.hp = stats.hp
	pcall(makeRepairPoints, ship) -- Ships v3 N3
	ship.model:SetAttribute("OwnerId", player.UserId)
	ship.model:SetAttribute("ShipName", design.name)
	ship.model:SetAttribute("Faction", p.faction)
	task.spawn(pcall, R.GuildService.ShipFlag, ship.model, player) -- 0.1.120 (O9): crew flag on the sails + crew name
	local nameplate = Instance.new("BillboardGui")
	nameplate.Size = UDim2.fromOffset(240, 40)
	nameplate.StudsOffsetWorldSpace = Vector3.new(0, 30, 0)
	nameplate.MaxDistance = 600
	nameplate.Parent = ship.root
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.Arcade
	t.TextScaled = true
	t.TextStrokeTransparency = 0.4
	t.TextColor3 = p.faction == "Marine" and Color3.fromRGB(140, 200, 255) or (p.faction == "Pirate" and Color3.fromRGB(255, 120, 120) or Color3.new(1, 1, 1))
	t.Text = (testDesign and "TEST • " or "") .. design.name .. " • " .. player.DisplayName
	t.Parent = nameplate
	setAttrs(ship)
	task.delay(0.4, function()
		local hum = R.PlayerService.Humanoid(player)
		if ship.seat and hum then
			R.PlayerService.TeleportTo(player, ship.seat.CFrame)
			task.wait(0.15)
			ship.seat:Sit(hum)
		end
	end)
	-- 0.1.472 (owner: "when the ship is placed, zoom to the bed and say it is where you set your spawn"): the first
	-- ship a save places, once (p.tut.bedShown), the client's TrainingStage flies the camera to a bed aboard (Bunk /
	-- Bedroll, the "Sleep" prompt of bedPrompts) with a caption, then back. A ship with no bed yet does not use it up.
	if not testDesign then
		task.delay(1.4, function()
			local pk = R.DataService.Get(player)
			if not pk or not ship.model.Parent or player.Parent == nil then
				return
			end
			if type(pk.tut) == "table" and pk.tut.bedShown then
				return
			end
			for _, child in ipairs(ship.model:GetChildren()) do
				local def = child:IsA("Model") and ShipParts[child.Name]
				if def and def.bed and child.PrimaryPart then
					if type(pk.tut) ~= "table" then
						pk.tut = {}
					end
					pk.tut.bedShown = true
					Net.Push(player, "ShipBed", { bed = child, name = def.name })
					return
				end
			end
		end)
	end
	return true
end

-- CR1 crew orders (RecruitService syncDeck): the sailors standing on this ship changed (Guard Ship, followers who
-- boarded with the captain, knocked out = below deck): rebuild the figures; reload + repair / heal count only them
function Ship.SetRecruits(ship, list)
	if not (ship and ship.model and ship.model.Parent) or ship.sinking then
		return
	end
	local old = ship.model:FindFirstChild("Recruits")
	if old then
		old:Destroy()
	end
	ship.recruitsAboard = list
	pcall(addRecruits, ship, list)
	if ship.owner then
		local derived = R.PlayerService.Derived(ship.owner) or {}
		ship.reloadMult = math.max(0.4, 1 - Recruits.Bonus(list).reload - (derived.reloadCut or 0))
	end
end

-- CR1: `n` Gunners left on Guard Ship fire the guns while the captain is ashore: at the nearest hostile NPC ship
-- within `range` (wider `spread` than a player aims, damage x `mult`), else at a sea monster after this ship / its
-- captain. Never at players' ships (an unguarded ship gets no new risk, a guarded one no PvP of its own).
function Ship.GuardFire(ship, n, range, spread, mult)
	if not Ship.Alive(ship) or ship.test or n <= 0 then
		return false
	end
	local pos = ship.root.Position
	local best, bestD
	for _, s in pairs(ships) do
		if s ~= ship and s.npc and not s.sinking and s.root and hostile(ship, s) then
			local d = flat(s.root.Position, pos)
			if d <= range and (not best or d < bestD) then
				best, bestD = s, d
			end
		end
	end
	if best then
		local tv = best.root.AssemblyLinearVelocity
		local aim = best.root.Position + Vector3.new(tv.X, 0, tv.Z) * (bestD / cfg.CannonballSpeed + 0.25) * 0.85
		return volley(ship, aim, n, mult, nil, spread) > 0
	end
	local mob
	for _, m in ipairs(R.MonsterService.InRadius(pos, range)) do
		if m.root and not m.dead and (table.find(ship.seaKings, m) or (m.sea and m.target == ship.owner)) then
			mob = m
			break
		end
	end
	if not mob then
		return false
	end
	local fired = 0
	for _, c in ipairs(ship.cannons or {}) do
		local main = c.model and c.model.PrimaryPart
		if fired >= n then
			break
		end
		if main and main.Parent then
			local from = c.muzzle and c.muzzle.WorldPosition or main.Position
			local to = mob.root.Position + Vector3.new((math.random() - 0.5) * spread * 0.4, 0, (math.random() - 0.5) * spread * 0.4)
			local t = flat(from, to) / cfg.CannonballSpeed + 0.25
			Net.FX("Cannonball", { from = from, to = to, t = t }, from, 700)
			local dmg = (c.damage or 20) * mult * 1.5
			task.delay(t, function()
				if not mob.dead and mob.root and Reach.Gap(to, mob.model) <= cfg.SplashRadius + 4 then
					R.MonsterService.Damage(mob, dmg, ship.owner, false, "cannon")
				end
				Net.FX("Splash", { pos = Vector3.new(to.X, 0, to.Z), radius = cfg.SplashRadius }, to, 600)
			end)
			fired += 1
		end
	end
	return fired > 0
end

function Ship.Dock(player)
	local ship = Ship.GetShipOf(player)
	if not ship then
		return false, "You have no ship out"
	end
	local dock = R.WorldBuilder.NearestDock(ship.root.Position)
	if not dock or dock.distance > cfg.DockRange + ship.radius then
		return false, "Sail closer to a dock"
	end
	local riders = playersOn(ship)
	-- N6: docking on a battered hull right after a hit = running from a fight (Glory minds)
	local fled = ship.maxHp and ship.hp < ship.maxHp * 0.3 and os.clock() - (ship.lastHitAt or -math.huge) < 30
	despawn(ship)
	local island = Islands.ById[dock.islandId]
	for _, pl in ipairs(riders) do
		if island then
			R.PlayerService.UnlockIsland(pl, dock.islandId)
		end
		R.PlayerService.TeleportTo(pl, dock.landCf)
	end
	if fled then
		pcall(R.RecruitService.Ideal, player, "Flee")
	end
	pcall(R.RecruitService.PortCall, player) -- N6: Disloyal sailors jump ship here, for good
	pcall(Ship.FleetPortCall, player) -- N7: a consort that lost faith in you sails home
	return true, "Docked at " .. (island and island.name or "a sea fort")
end

function Ship.AddShipBuff(player, id, value, duration)
	local s = shipUnder(player)
	if not s then
		return false
	end
	s.buffs[id] = { value = value, expires = os.clock() + duration }
	Net.FX("Skill", { fx = "Wind", from = s.root.Position, to = s.root.Position, radius = s.radius }, s.root.Position, 400)
	return true
end

-- plug = true (or 1) pumps every drop of water out too, a number 0..1 that share of it (remake M4: timed repairs,
-- Emergency Repair)
function Ship.RepairNearby(player, pct, plug)
	local s = shipUnder(player)
	if not s or s.sinking or (s.owner and s.owner ~= player and not R.PartyService.Same(s.owner, player)) then
		return false
	end
	local before = s.hp
	local d = R.PlayerService.Derived(player)
	s.hp = math.min(s.maxHp, s.hp + s.maxHp * pct * (1 + (d and d.repairMult or 0))) -- remake R3: Shipwright perks
	-- Ships v3 N3: kits / skills mend the hull; the rig, helm and guns are fixed at their repair points. A Repair Kit
	-- plugs 1 leak (2 on a green stop), Emergency Repair (plug = true) every leak + the rig ShipDamage.EmergencyRig
	local cut = plug == true and 1 or math.clamp(tonumber(plug) or 0, 0, 1)
	if plug == true then
		local n = plugLeaks(s, math.huge, "PLUGGED!")
		s.flood = 0
		local rig = s.sec and s.sec.Rig
		if rig and rig.hp < rig.max then
			local was = rig.hp
			rig.hp = math.min(rig.max, rig.hp + rig.max * ShipDamage.EmergencyRig)
			if was <= 0 and rig.hp > 0 then
				rigUp(s)
			end
		end
		if n > 0 then
			Net.FX("Miss", { pos = s.root.Position + Vector3.new(0, 6, 0), text = "LEAKS PLUGGED!" }, s.root.Position, 300)
		end
	elseif cut > 0 then
		plugLeaks(s, cut >= 1 and 2 or 1, "PLUGGED!")
		s.flood = (s.flood or 0) * (1 - cut)
	end
	if s.hp >= s.maxHp then
		restorePieces(s, math.huge)
	else
		restorePieces(s, 0)
	end
	setAttrs(s)
	if not s.test and s.hp > before then
		R.MasteryService.Add(player, "Shipwright", (s.hp - before) * MasteryCfg.Gain.RepairPerHp)
	end
	Net.FX("Repair", { pos = s.root.Position, radius = s.radius, amount = math.floor(s.hp - before) }, s.root.Position, 400)
	return true
end

-- v0.25.142: a Carpenter recruit's slow patching (no FX burst)
function Ship.Patch(s, amount)
	if s and not s.sinking and s.hp then
		s.hp = math.min(s.maxHp, s.hp + amount)
		restorePieces(s, s.hp >= s.maxHp and math.huge or 0) -- Ships v3 N3: hull only (parts: repair points)
		setAttrs(s)
	end
end

-- ===== v0.25.155 (Plan-Ships-v2 phase 3) =====
-- your own ship, with you at its helm
local function helmShip(player)
	local ship = Ship.GetShipOf(player)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if ship and hum and hum.SeatPart and hum.SeatPart == ship.seat then
		return ship
	end
	return nil
end

-- Mastery v2 M6 Hard Turn (Navigator Lv 50 skill): swing HARD_TURN_ANGLE toward the side you steer (A / D held);
-- with no rudder in a whirlpool / storm it turns you away from its middle. Breaks free of whirlpool pull for a moment.
local HARD_TURN_RATE, HARD_TURN_FREE, HARD_TURN_ANGLE = 2.6, 4, math.rad(90) -- rad/s while turning, s free of pull
function Ship.HardTurn(player)
	local ship = helmShip(player)
	if not ship then
		return false, "Take the helm of your ship first"
	end
	local now = os.clock()
	local yaw
	if math.abs(ship.steer or 0) > 0.1 then
		yaw = ship.yaw - math.sign(ship.steer) * HARD_TURN_ANGLE
	else
		local c = ship.whirl or ship.storm
		if not c then
			return false, "Hold A or D to pick the side"
		end
		local away = Vector3.new(ship.root.Position.X - c.x, 0, ship.root.Position.Z - c.z)
		if away.Magnitude < 1 then
			away = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
		end
		yaw = math.atan2(-away.X, -away.Z) -- fwd = (-sin yaw, -cos yaw)
	end
	ship.hardTurn = { yaw = yaw, untilT = now + 1.4 }
	ship.whirlFree = now + HARD_TURN_FREE
	ship.speed = math.max(ship.speed, (ship.maxSpeed or 0) * 0.7) -- the turn keeps way on
	Net.FX("ShipHardTurn", { pos = ship.root.Position, ship = ship.model }, ship.root.Position, 500)
	return true
end

-- powder kegs (#30): float where they were dropped, arm after KEG_ARM s, blow up under a hostile hull
local KEG_DAMAGE, KEG_RADIUS, KEG_LIFE, KEG_ARM, KEG_MAX_OUT, KEG_REFILL = 180, 16, 90, 2, 6, 20
local kegs = {}
local kegFolder
function dropKeg(ship, pos) -- (forward-declared above Ship.Start's handlers)
	local mine = {}
	for i, k in ipairs(kegs) do
		if k.src == ship then
			table.insert(mine, i)
		end
	end
	if #mine >= KEG_MAX_OUT then
		local k = table.remove(kegs, mine[1])
		k.part:Destroy()
	end
	if not kegFolder then
		kegFolder = Instance.new("Folder")
		kegFolder.Name = "PowderKegs"
		kegFolder.Parent = workspace
	end
	local function piece(name, size, color, material, cf, parent)
		local pt = Instance.new("Part")
		pt.Name = name
		pt.Size, pt.Color, pt.Material, pt.CFrame = size, color, material, cf
		pt.Anchored, pt.CanCollide, pt.CanQuery, pt.CanTouch = true, false, false, false
		pt.Parent = parent
		return pt
	end
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.random() * 6.28, 0)
	local body = piece("PowderKeg", Vector3.new(2.6, 2.8, 2.6), Color3.fromRGB(120, 80, 48), Enum.Material.Wood, cf, nil)
	for _, y in ipairs({ -0.8, 0.8 }) do
		piece("Band", Vector3.new(2.75, 0.3, 2.75), Color3.fromRGB(40, 40, 44), Enum.Material.Metal, cf * CFrame.new(0, y, 0), body)
	end
	piece("Fuse", Vector3.new(0.4, 0.6, 0.4), Color3.fromRGB(255, 120, 40), Enum.Material.Neon, cf * CFrame.new(0, 1.7, 0), body)
	body.Parent = kegFolder
	local now = os.clock()
	table.insert(kegs, { part = body, src = ship, player = ship.owner, armAt = now + KEG_ARM, dieAt = now + KEG_LIFE })
	Net.FX("Splash", { pos = pos }, pos, 400)
end

local function kegStep(now)
	for i = #kegs, 1, -1 do
		local k = kegs[i]
		if not k.part.Parent or now > k.dieAt then
			k.part:Destroy()
			table.remove(kegs, i)
		elseif now > k.armAt then
			local pos = k.part.Position
			local boom = false
			for _, s in pairs(ships) do
				if not s.sinking and s.root and hostile(k.src, s) and overShip(s, pos, 3) then
					boom = true
					break
				end
			end
			if boom then
				for _, s in pairs(ships) do
					if not s.sinking and s.root and hostile(k.src, s) and overShip(s, pos, KEG_RADIUS * 0.6) then
						Ship.DamageShip(s, KEG_DAMAGE, k.src, k.player)
						Ship.Smash(s, pos, 3)
					end
				end
				if k.player and k.player.Parent then
					for _, mob in ipairs(R.MonsterService.InRadius(pos, KEG_RADIUS)) do
						R.MonsterService.Damage(mob, KEG_DAMAGE * 1.5, k.player, false, "cannon")
					end
				end
				Net.FX("Explosion", { pos = pos, radius = KEG_RADIUS }, pos, 700)
				k.part:Destroy()
				table.remove(kegs, i)
			end
		end
	end
end

-- once a second: water in the hull hurts it (bilge pumps cut that, #32), fire pots burn (#29), the keg rack refills
-- ===== Mastery v2 M6: weather (Shared/Modules/Weather) =====
-- storms drift across the windy sea, whirlpools open and close at fixed spots; the list goes to every client as the
-- workspace attribute "Weather" once a second. Admin `storm` adds test ones at a player's ship (`extra`).
local weatherList = {} -- what stepShip / slowTick read (W.At)
local storms = {} -- [slot] = { x, z, r, vx, vz, born, life } or { nextAt }
local whirls = {} -- [spot index] = { open, untilT }
local extra = {} -- admin test weather: { kind, x, z, r, vx, vz, untilT, born, life }
local weatherId = 0 -- every storm / test whirlpool gets a new id (clients key their clouds by it)
local function rnd(range)
	return range[1] + math.random() * (range[2] - range[1])
end

local function stormStart(now)
	-- a point in the windy sea, clear of every island
	for _ = 1, 12 do
		local x = Weather.MinX + math.random() * (Weather.MaxX - Weather.MinX)
		local z = Weather.MinZ + math.random() * (Weather.MaxZ - Weather.MinZ)
		local ok = true
		for _, isl in ipairs(Islands.List) do
			if type(isl) == "table" and isl.x and Weather.Flat(x, z, isl.x, isl.z or 0) < (isl.radius or 0) + Weather.Storm.ClearIsland + 240 then
				ok = false
				break
			end
		end
		if ok then
			local a = math.random() * math.pi * 2
			local sp = rnd(Weather.Storm.Speed)
			weatherId += 1
			return { id = weatherId, x = x, z = z, r = rnd(Weather.Storm.Radius), vx = math.cos(a) * sp, vz = math.sin(a) * sp, born = now, life = rnd(Weather.Storm.Life) }
		end
	end
	return nil
end

local function stormFade(s, now)
	local age = now - s.born
	local f = Weather.Storm.Fade
	return math.clamp(math.min(age / f, (s.life - age) / f), 0, 1)
end

-- once a second from the slow loop
local function weatherTick(now)
	local list = {}
	for i = 1, Weather.Storm.Count do
		local s = storms[i]
		if not s then
			-- first start: spread them out in time so they don't all come and go together
			storms[i] = { nextAt = now + (i - 1) * 40 }
			s = storms[i]
		end
		if s.nextAt then
			if now >= s.nextAt then
				storms[i] = stormStart(now) or { nextAt = now + 10 }
			end
		elseif now - s.born >= s.life then
			storms[i] = { nextAt = now + rnd(Weather.Storm.Gap) }
		else
			s.x += s.vx
			s.z += s.vz
			-- stay in the windy sea: turn back at the edges
			if (s.x < Weather.MinX and s.vx < 0) or (s.x > Weather.MaxX and s.vx > 0) then
				s.vx = -s.vx
			end
			if (s.z < Weather.MinZ and s.vz < 0) or (s.z > Weather.MaxZ and s.vz > 0) then
				s.vz = -s.vz
			end
			s.k = stormFade(s, now)
			table.insert(list, { kind = "S", id = s.id, x = s.x, z = s.z, r = s.r, vx = s.vx, vz = s.vz, k = s.k })
		end
	end
	for i, spot in ipairs(Weather.Spots) do
		local w = whirls[i]
		if not w then
			w = { open = math.random() < 0.5, untilT = now + math.random(20, 200), openAt = now - Weather.Whirl.Form }
			whirls[i] = w
		end
		if now >= w.untilT then
			w.open = not w.open
			w.untilT = now + rnd(w.open and Weather.Whirl.On or Weather.Whirl.Off)
			w.openAt = now
		end
		if w.open then
			-- 0.1.22: it forms over Form seconds and flattens out over the last Form seconds (k 0..1)
			local k = math.clamp(math.min(now - w.openAt, w.untilT - now) / Weather.Whirl.Form, 0, 1)
			table.insert(list, { kind = "W", id = 1000 + i, x = spot.x, z = spot.z, r = Weather.Whirl.Radius, k = k })
		end
	end
	for i = #extra, 1, -1 do
		local e = extra[i]
		if now >= e.untilT then
			table.remove(extra, i)
		else
			if e.kind == "S" then
				e.x += e.vx
				e.z += e.vz
				e.k = stormFade(e, now)
				table.insert(list, { kind = "S", id = e.id, x = e.x, z = e.z, r = e.r, vx = e.vx, vz = e.vz, k = e.k })
			else
				local k = math.clamp(math.min(now - (e.born or now - Weather.Whirl.Form), e.untilT - now) / Weather.Whirl.Form, 0, 1)
				table.insert(list, { kind = "W", id = e.id, x = e.x, z = e.z, r = e.r, k = k })
			end
		end
	end
	weatherList = list
	workspace:SetAttribute("Weather", Weather.Encode(list))
end

-- Admin `storm` (tests): "storm" / "whirl" right where the player's ship is, "clear" removes the test ones
function Ship.AdminWeather(player, what)
	if what == "clear" then
		extra = {}
		return true
	end
	local ship = Ship.GetShipOf(player)
	local root = ship and ship.root or R.PlayerService.Root(player)
	if not root then
		return false
	end
	local p = root.Position
	local now = os.clock()
	if what == "whirl" then
		-- just off the bow so the ship sails into its pull
		local bow = ship and Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw)) or Vector3.new(0, 0, -1)
		local c = p + bow * 40
		weatherId += 1
		table.insert(extra, { kind = "W", id = weatherId, x = c.X, z = c.Z, r = Weather.Whirl.Radius, born = now, untilT = now + 240 })
	else
		-- a storm that starts at full strength right over you and drifts slowly
		weatherId += 1
		table.insert(extra, { kind = "S", id = weatherId, x = p.X, z = p.Z, r = 180, vx = 2, vz = 1, born = now - Weather.Storm.Fade, life = 300 + Weather.Storm.Fade, untilT = now + 300 })
	end
	return true
end

-- Ships v3 N4 tests (AdminParts storm / stormsink): a full-strength storm of radius r over pos for life seconds
function Ship.TestStorm(pos, r, life)
	local now = os.clock()
	weatherId += 1
	table.insert(extra, { kind = "S", id = weatherId, x = pos.X, z = pos.Z, r = r, vx = 1, vz = 0.5, born = now - Weather.Storm.Fade, life = life + Weather.Storm.Fade, untilT = now + life })
end

-- the helmsman (the owner at the helm), for weather XP
local function helmsman(ship)
	local hum = ship.owner and R.PlayerService.Humanoid(ship.owner)
	return hum and ship.seat and ship.seat.Occupant == hum and ship.owner or nil
end

-- damage / XP once a second (slowTick); the forces are in stepShip
local function weatherShip(ship)
	if ship.test or ship.sinking then
		return
	end
	if ship.npc then
		-- Ships v3 N4: the same storm / lightning / whirlpool eye as yours (no toasts, no XP); a ship it sinks leaves a
		-- floating wreck (sink -> SeaEventService.Wreck)
		local p = ship.root.Position
		local nsk, _, _, nwh, nwd = Weather.At(p.X, p.Z, weatherList)
		local ndmg = 0
		if nsk > 0.05 then
			ndmg += ship.maxHp * Weather.Storm.DmgPerSec * nsk
			if nsk >= 0.4 and math.random() < Weather.Storm.Strike.Chance then
				local at = p + Vector3.new(math.random(-8, 8), 6, math.random(-8, 8))
				ndmg += ship.maxHp * Weather.Storm.Strike.Dmg
				Net.FX("Lightning", { pos = at }, at, 1200)
				Ship.Smash(ship, at, 2)
			end
		end
		if nwh and nwd < Weather.Whirl.Core then
			ndmg += ship.maxHp * Weather.Whirl.CoreDmg * (nwh.k or 1)
		end
		if ndmg >= 1 then
			ship.weatherBlow = true
			Ship.DamageShip(ship, math.floor(ndmg), nil, nil)
			ship.weatherBlow = nil
		end
		return
	end
	if not ship.owner then
		return
	end
	local pos = ship.root.Position
	local sk, _, _, wh, wd = Weather.At(pos.X, pos.Z, weatherList)
	local d = R.PlayerService.Derived(ship.owner)
	local cut = math.clamp(d and d.weatherCut or 0, 0, 0.9)
	local dmg = 0
	local G = MasteryCfg.Gain
	local helm = helmsman(ship)
	if sk > 0.05 then
		dmg += ship.maxHp * Weather.Storm.DmgPerSec * sk
		if sk >= 0.4 and math.random() < Weather.Storm.Strike.Chance then
			-- lightning: a random spot on deck, extra damage + planks fly
			local off = Vector3.new(math.random(-8, 8), 0, math.random(-8, 8))
			local at = pos + off + Vector3.new(0, 6, 0)
			dmg += ship.maxHp * Weather.Storm.Strike.Dmg
			Net.FX("Lightning", { pos = at }, at, 1200)
			Ship.Smash(ship, at, 2)
		end
		toast(ship.owner, "⛈ Storm! The hull is taking a beating: sail out of it", "bad", "storm")
		ship.stormTime = (ship.stormTime or 0) + 1
	elseif (ship.stormTime or 0) > 0 then
		if ship.stormTime >= 20 and helm then
			R.MasteryService.Add(helm, "Navigator", G.StormSurvive)
			toast(helm, "Weathered the storm!", "good", "stormout")
		end
		ship.stormTime = 0
	end
	if wh then
		if wd < Weather.Whirl.Core then
			dmg += ship.maxHp * Weather.Whirl.CoreDmg * (wh.k or 1)
			toast(ship.owner, "🌀 The whirlpool is grinding the hull!", "bad", "whirl")
		elseif wd < wh.r * Weather.Whirl.EscapeFrom then
			toast(ship.owner, "🌀 Whirlpool! Full sail away from the middle", "bad", "whirl")
		end
		if wd < wh.r * Weather.Whirl.EscapeFrom then
			ship.whirlDeep = true
		end
	elseif ship.whirlDeep then
		ship.whirlDeep = false
		if helm then
			R.MasteryService.Add(helm, "Navigator", G.WhirlEscape)
			toast(helm, "Escaped the whirlpool!", "good", "whirlout")
		end
	end
	if dmg >= 1 then
		Ship.DamageShip(ship, math.floor(dmg * (1 - cut)), nil, nil)
	end
end

-- ===== 0.1.48-remake R6 L4: sea morale (GameConfig.SeaMorale) =====
local MORALE = GameConfig.SeaMorale

local function aboardList(ship)
	local list = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if shipUnder(pl) == ship then
			table.insert(list, pl)
		end
	end
	return list
end

-- food / grog eaten aboard, a shanty...: + morale for the ship you stand on (InventoryService UseItem)
function Ship.Cheer(player, amount)
	local ship = shipUnder(player)
	if ship and ship.morale and not ship.npc then
		ship.morale = math.min(100, ship.morale + amount)
		ship.model:SetAttribute("Morale", math.floor(ship.morale))
	end
end

local function moraleTick(ship, now)
	if ship.npc or ship.test or ship.sinking or not ship.morale then
		return
	end
	local pos = ship.root.Position
	local isl, d = SeaZones.NearestIsland(pos)
	local m = ship.morale
	if isl and d <= isl.radius + MORALE.Near then
		m += MORALE.Recover
	else
		local sk, _, _, wh = Weather.At(pos.X, pos.Z, weatherList)
		local drain = MORALE.Drain + MORALE.Storm * sk + (wh and MORALE.Whirl or 0)
		if SeaZones.Get(pos) == "CalmBelt" then
			drain += MORALE.Calm
		end
		if not isl or d > isl.radius + MORALE.LostDist then
			drain += MORALE.Lost
		end
		drain *= 1 - math.min(MORALE.CrewCap, (ship.crewN or 0) * MORALE.PerRecruit)
		-- R6 L5 (0.1.298): a real shanty (Services/ShipLifeService, Config/LivingWorld.Shanty) replaces the toast-only
		-- one: a song plays on the ship, no drain while it lasts, a Cook leads on the fiddle
		local okS, gain = pcall(R.ShipLifeService.ShantyMorale, ship, now, m, aboardList(ship))
		if okS and gain then
			m += gain
			drain = 0
		end
		m += (ship.cooks or 0) * MORALE.Cook - drain
	end
	m = math.clamp(m, 0, 100)
	if m < MORALE.ShakenAt and ship.morale >= MORALE.ShakenAt then
		for _, pl in ipairs(aboardList(ship)) do
			toast(pl, "The crew is shaken: eyes play tricks out here. Eat, sing, or make for land!", "bad", "shaken")
		end
	end
	ship.morale = m
	ship.model:SetAttribute("Morale", math.floor(m))
	-- broken: the crew panics now and then and the wheel spins out of the captain's hands
	if m < MORALE.BrokenAt then
		ship.panicNext = ship.panicNext or now + math.random(MORALE.PanicEvery[1], MORALE.PanicEvery[2])
		if now >= ship.panicNext then
			ship.panicNext = now + math.random(MORALE.PanicEvery[1], MORALE.PanicEvery[2])
			ship.panicUntil = now + MORALE.PanicSeconds
			ship.panicSteer = math.random() < 0.5 and -1 or 1
			for _, pl in ipairs(aboardList(ship)) do
				toast(pl, "The crew panics! The wheel spins out of your hands!", "bad", "panic")
				Net.Push(pl, "Panic", { seconds = MORALE.PanicSeconds })
			end
		end
	else
		ship.panicNext = nil
	end
end

-- ===== R3 Station Assignment (0.1.51-remake, MasteryCfg.Stations) =====
-- ship.stations[userId] = field. A post counts while its holder is the captain or in the captain's party, alive and
-- standing aboard; it helps the whole ship by the holder's Mastery level and trains that field while the ship sails.
local ST = MasteryCfg.Stations

local function stationHolder(ship, uid)
	local pl = Players:GetPlayerByUserId(uid)
	if not pl or not (pl == ship.owner or R.PartyService.Same(ship.owner, pl)) then
		return nil, true -- gone or left the party: the post is freed
	end
	local hum = R.PlayerService.Humanoid(pl)
	if not hum or hum.Health <= 0 or R.KnockdownService.IsDowned(pl) or shipUnder(pl) ~= ship then
		return nil
	end
	return pl
end

local function stationAttr(ship)
	local parts = {}
	for uid, field in pairs(ship.stations) do
		table.insert(parts, uid .. ":" .. field)
	end
	ship.model:SetAttribute("Stations", table.concat(parts, ";"))
end

local function stationTick(ship)
	if ship.npc or not ship.stations then
		return
	end
	local speed, reload, patch, cheer = 1, 1, 0, 0
	local changed = false
	local sailing = (ship.speed or 0) >= ST.MinSpeed
	for uid, field in pairs(ship.stations) do
		local pl, gone = stationHolder(ship, uid)
		if gone then
			ship.stations[uid] = nil
			changed = true
		elseif pl then
			local lv = R.MasteryService.Level(R.PlayerService.Profile(pl), field)
			local v = MasteryCfg.StationPower(field, lv)
			if field == "Navigator" then
				speed += v
			elseif field == "Gunner" then
				reload -= v
			elseif field == "Shipwright" then
				patch += v / 100
			elseif field == "Cook" then
				cheer += v
			end
			if sailing and not ship.test then
				R.MasteryService.Add(pl, field, ST.XpPerSec)
			end
		end
	end
	ship.stationSpeed, ship.stationReload = speed, math.max(0.5, reload)
	if patch > 0 and ship.hp and ship.hp < ship.maxHp and not ship.test then
		Ship.Patch(ship, ship.maxHp * patch)
	end
	if cheer > 0 and ship.morale then
		ship.morale = math.min(100, ship.morale + cheer)
		ship.model:SetAttribute("Morale", math.floor(ship.morale))
	end
	if changed then
		stationAttr(ship)
	end
end

-- the people who can hold a post on this ship: the captain and party members aboard, plus anyone already posted
local function stationRoster(ship)
	local out, seen = {}, {}
	local function add(pl)
		if pl and not seen[pl] then
			seen[pl] = true
			local p = R.PlayerService.Profile(pl)
			local lv = {}
			for _, f in ipairs(ST.Order) do
				lv[f] = R.MasteryService.Level(p, f)
			end
			table.insert(out, { id = pl.UserId, name = pl.DisplayName, field = ship.stations[pl.UserId] or "", lv = lv, captain = pl == ship.owner, aboard = shipUnder(pl) == ship })
		end
	end
	add(ship.owner)
	for _, pl in ipairs(aboardList(ship)) do
		if R.PartyService.Same(ship.owner, pl) then
			add(pl)
		end
	end
	for uid in pairs(ship.stations) do
		add(Players:GetPlayerByUserId(uid))
	end
	return out
end

local function slowTick(ship, now)
	weatherShip(ship)
	moraleTick(ship, now)
	R.ShipHomeService.MealTick(ship, now) -- 0.1.287 N5: the crew eats from the larder
	stationTick(ship)
	pcall(R.ShipLifeService.Tick, ship, now, ship.owner and aboardList(ship) or nil) -- R6 L5: crew chatter
	-- Ships v3 N3: water pours in through the open leaks; NPC crews plug one now and then; the ship lists that way
	local nLeaks = ship.leaks and #ship.leaks or 0
	if nLeaks > 0 and ship.maxHp and not ship.sinking then
		ship.flood = (ship.flood or 0) + nLeaks * ship.maxHp * ShipDamage.Leak.FlowPct
		if ship.npc then
			ship.npcPlugAt = ship.npcPlugAt or now
			if now - ship.npcPlugAt >= ShipDamage.Leak.NpcPlugEvery then
				ship.npcPlugAt = now
				plugLeak(ship, ship.leaks[1], "PLUGGED")
			end
		end
	else
		ship.npcPlugAt = nil
	end
	local leakLean = 0
	for _, l in ipairs(ship.leaks or {}) do
		leakLean -= l.side * ShipDamage.Leak.ListPer -- starboard (+1) side down = negative roll (as ShipHull list)
	end
	ship.leakList = math.clamp(leakLean, -ShipDamage.Leak.ListMax, ShipDamage.Leak.ListMax)
	local f = ship.flood or 0
	if f < 0.5 then
		ship.flood = 0
	else
		local pumps = ship.pumps or 0
		local leak = f * FLOOD_LEAK
		ship.flood = math.max(0, f - leak * (1 + pumps * 0.5))
		local dmg = leak * math.max(PUMP_MIN, PUMP_CUT ^ pumps)
		if dmg >= 1 then
			Ship.DamageShip(ship, math.floor(dmg), nil, nil, true)
		end
	end
	local b = ship.burn
	if b then
		if now < b.untilT and not ship.sinking then
			Ship.DamageShip(ship, math.floor(b.dps), b.src, b.player, true)
			-- Ships v3 N2: the sails catch fire too
			local rig = ship.sec and ship.sec.Rig
			if rig and rig.hp > 0 then
				rig.hp = math.max(0, rig.hp - rig.max * ShipDamage.FireRigPerSec)
				if rig.hp <= 0 then
					rigDown(ship)
				end
			end
			-- N1 (0.1.263): the flames reach the deck: everyone aboard may catch fire (the sea puts it out)
			for _, pl in ipairs(aboardList(ship)) do
				if math.random() < 0.35 then
					R.StatusService.Apply(pl, "Burn")
				end
			end
		else
			ship.burn = nil
		end
	end
	if ship.kegMax and ship.kegs < ship.kegMax and now - (ship.kegRefill or now) >= KEG_REFILL then
		ship.kegs += 1
		ship.kegRefill = ship.kegs < ship.kegMax and now or nil
	end
	if ship.owner then
		local p = R.DataService.Get(ship.owner)
		ship.easy = p and type(p.settings) == "table" and type(p.settings.client) == "table" and p.settings.client.shipEasy == true
	end
end

-- #21: end a test sail (ShipyardService puts you back in the builder)
function Ship.EndTest(player)
	local ship = Ship.GetShipOf(player)
	if ship and ship.test then
		despawn(ship)
		return true
	end
	return false
end

function Ship.RepairOwned(player, pct, plug)
	local s = Ship.GetShipOf(player)
	if not s or shipUnder(player) ~= s then
		return false
	end
	return Ship.RepairNearby(player, pct, plug)
end

-- standing on (or seated in) that ship
-- 0.1.313: measured against THIS ship, not "the first ship whose circle holds you": alongside a bigger hull
-- (boarding range) the enemy's circle covers your deck too and shipUnder could return it (BOARD! then said
-- "Be aboard your ship", and the crew thought the captain had left).
function Ship.IsAboard(player, ship)
	if not ship or ship.sinking or not ship.root then
		return false
	end
	local root = R.PlayerService.Root(player)
	return root ~= nil and flat(root.Position, ship.root.Position) <= ship.radius + 4
		and root.Position.Y > -12 and root.Position.Y < 80
end

-- ===== NPC ships =====
local function npcDesign(def)
	local parts = {}
	local W, L = def.width, def.length
	local hull = def.tier >= 3 and "OakBlock" or "PlankBlock"
	for x = 0, W - 1 do
		for z = 0, L - 1 do
			table.insert(parts, { id = hull, x = x, y = 0, z = z, r = 0 })
		end
	end
	for x = 1, W - 2 do
		table.insert(parts, { id = "PlankWedge", x = x, y = 0, z = L, r = 0 })
	end
	table.insert(parts, { id = "Helm", x = math.floor(W / 2), y = 1, z = 1, r = 0 })
	if def.tier >= 2 then
		table.insert(parts, { id = "CrewCabin", x = math.floor(W / 2) - 1, y = 1, z = 2, r = 0 })
	end
	local mastId = def.mast or (def.faction == "Pirate" and "JollySail" or "MarineSail")
	if def.tier == 1 then
		mastId = "SmallMast"
	end
	for i = 1, def.masts do
		local z = math.floor(L * (i / (def.masts + 1))) + 1
		table.insert(parts, { id = mastId, x = math.floor(W / 2), y = 1, z = z, r = 0 })
	end
	local perSide = math.floor(def.cannons / 2)
	for i = 1, perSide do
		local z = math.floor((L - 2) * i / (perSide + 1)) + 1
		table.insert(parts, { id = def.tier >= 3 and "HeavyCannon" or "LightCannon", x = 0, y = 1, z = z, r = 1 })
		table.insert(parts, { id = def.tier >= 3 and "HeavyCannon" or "LightCannon", x = W - 1, y = 1, z = z, r = 3 })
	end
	return { name = def.name, parts = parts }
end

local function npcColor(def)
	return function(p)
		local pd = ShipParts[p.id]
		if pd.category ~= "Hull" then
			return nil
		end
		if def.faction == "Marine" then
			return p.y == 0 and Color3.fromRGB(245, 245, 250) or Color3.fromRGB(70, 120, 220)
		elseif def.faction == "Town" then
			return p.y == 0 and Color3.fromRGB(150, 105, 62) or Color3.fromRGB(60, 120, 90)
		end
		return Color3.fromRGB(110, 75, 50)
	end
end

-- NPC crew (v0.24.0, owner): voxel sailors on every NPC ship, a helmsman at the wheel and a gunner behind the cannons
-- (every other cannon on big ships), dressed by faction. Blocks welded to the ship root, no collisions.
local VoxelChar = require(Shared.Modules.VoxelChar)
local Looks = require(Shared.Config.Looks)
local CREW_RNG = Random.new(4242)
local function crewLook(faction)
	local look = Looks.Random(CREW_RNG)
	if faction == "Marine" then
		look.shirt = CREW_RNG:NextNumber() < 0.5 and 4 or 11 -- sailor stripes / polo
		look.shirt1, look.shirt2 = "F4F4F4", "2846A0"
		look.pants, look.pants1, look.pants2 = 1, "F4F4F4", "2846A0"
		look.shoes, look.shoes1 = 2, "1C1A22"
	else
		local tops = { 5, 8, 10, 15, 2 }
		look.shirt = tops[CREW_RNG:NextInteger(1, #tops)]
		look.pants = CREW_RNG:NextNumber() < 0.5 and 5 or 3
		look.pants1 = ({ "3A2A22", "2A2A32", "5A3A2A" })[CREW_RNG:NextInteger(1, 3)]
		look.pants2 = "C42A2E"
	end
	return look
end
-- v0.25.17 (owner): NPC crew can be fought. Each figure is a static monster riding the ship (MonsterService),
-- level = the area's island level (SeaZones segment) + 5 per ship tier; stats copied from the closest normal
-- monster of that level so balance follows the rest of the game.
local Monsters = require(Shared.Config.Monsters)
local Waves = require(Shared.Modules.Waves)
local function crewDef(shipDef, pos)
	local isl = Islands.Route[SeaZones.Segment(pos)] or Islands.Route[1]
	local level = isl.levels[2] + ((shipDef.tier or 1) - 1) * 5
	local best
	for _, m in pairs(Monsters) do
		if type(m) == "table" and m.level and not m.isBoss and not m.static and m.hp and m.atk and m.atk > 0 then
			if not best or math.abs(m.level - level) < math.abs(best.level - level) then
				best = m
			end
		end
	end
	local k = level / math.max(1, best.level)
	local d = table.clone(best)
	d.id = "ShipCrew"
	d.name = (shipDef.faction == "Marine" and "Marine Sailor" or "Pirate Deckhand") .. " Lv." .. level
	d.level = level
	d.hp = math.floor(best.hp * k)
	d.atk = math.floor(best.atk * k)
	d.exp = math.floor((best.exp or 0) * k)
	d.jobExp = math.floor((best.jobExp or 0) * k)
	d.static = true
	d.aggro = false
	d.drops = {}
	d.card = false
	d.cardChance = 0
	d.style = { shape = "humanoid", color = shipDef.faction == "Marine" and Color3.fromRGB(240, 240, 250) or Color3.fromRGB(150, 60, 50), scale = 1 }
	return d
end
Ship.CrewDef = crewDef -- N7: mutineers (RecruitService) are built on the same stat line

local function addCrew(ship, def)
	local root = ship.root
	local spots = {}
	local cannons = 0
	for _, child in ipairs(ship.model:GetChildren()) do
		local main = child:IsA("Model") and child.PrimaryPart
		if main then
			if child.Name == "Helm" then
				-- behind the wheel, facing the bow
				local at = main.Position - root.CFrame.LookVector * 3
				table.insert(spots, { pos = at, face = root.CFrame.LookVector, y = main.Position.Y - G * SCALE / 2, role = "helm" })
			elseif (ShipParts[child.Name] and ShipParts[child.Name].cannon) then
				cannons += 1
				if def.cannons <= 6 or cannons % 2 == 1 then
					local look = main.CFrame.LookVector
					local at = main.Position - Vector3.new(look.X, 0, look.Z).Unit * 3.2
					table.insert(spots, { pos = at, face = look, y = main.Position.Y - G * SCALE / 2, role = "gunner" })
				end
			end
		end
	end
	local crewFolder = Instance.new("Model")
	crewFolder.Name = "Crew"
	local figs = {}
	for _, spot in ipairs(spots) do
		local fig = VoxelChar.Preview(crewLook(def.faction), nil, nil, nil, { lite = true })
		local face = Vector3.new(spot.face.X, 0, spot.face.Z)
		face = face.Magnitude > 0.01 and face.Unit or Vector3.zAxis
		local base = Vector3.new(spot.pos.X, spot.y, spot.pos.Z)
		fig:PivotTo(CFrame.lookAt(base, base + face))
		-- v0.25.42: blocks hang off the figure's main part, which rides the ship on a Weld whose C0 (deck space) the
		-- server moves when the crew walk over to fight a boarder (crewStep)
		local main = fig.PrimaryPart
		for _, d in ipairs(fig:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.CanQuery = true -- clicks and aim rays find the crew (v0.25.17)
				d.CanTouch = false
				d.Massless = true
				if d ~= main then
					local w = Instance.new("WeldConstraint")
					w.Part0 = main
					w.Part1 = d
					w.Parent = d
				end
			end
		end
		local weld = Instance.new("Weld")
		weld.Name = "DeckWeld"
		weld.Part0 = root
		weld.Part1 = main
		weld.C0 = root.CFrame:ToObjectSpace(main.CFrame)
		weld.Parent = main
		CollectionService:AddTag(fig, "ShipCrew") -- client target lists (Combat) look here: crew are not in workspace.Monsters
		fig.Parent = crewFolder
		table.insert(figs, { fig = fig, weld = weld, home = weld.C0, role = spot.role })
	end
	crewFolder.Parent = ship.model
	if ship.npc then
		local cdef = crewDef(def, root.Position)
		ship.crew = {}
		for _, c in ipairs(figs) do
			local fig = c.fig
			local mob = R.MonsterService.Spawn("ShipCrew", fig.PrimaryPart.Position, { def = cdef, model = fig, noRespawn = true })
			if mob then
				c.mob = mob
				c.at = c.home
				table.insert(ship.crew, c)
				fig.AncestryChanged:Connect(function()
					if not fig:IsDescendantOf(game) and not mob.dead then
						R.MonsterService.Forget(mob)
					end
				end)
			end
		end
	end
end

-- v0.25.142 (owner): your recruits stand at their posts on your ship: Gunners behind cannons, Rowers at the oar
-- benches, the rest on deck (Cooks aft near the helm, Carpenters amidships). Name tag over each; not targets.
function addRecruits(ship, list) -- (forward-declared above Ship.Launch)
	if not list or #list == 0 then
		return
	end
	local root = ship.root
	-- CR2: posts by p.recruits[i].post (Config/Recruits R.Posts); "auto" = by job, as before. gunL / gunR = the
	-- cannons on each side, helm = beside the wheel, lookout = up the first mast, galley = by the stove, below = by
	-- the hatch / amidships, boarding = at the rails
	local posts = { gunL = {}, gunR = {}, oars = {}, deck = {}, helm = {}, galley = {}, below = {}, lookout = {}, boarding = {} }
	local deckY = root.Position.Y
	local right = root.CFrame.RightVector
	for _, child in ipairs(ship.model:GetChildren()) do
		local main = child:IsA("Model") and child.PrimaryPart
		if main then
			if child.Name == "Helm" then
				deckY = main.Position.Y - G * SCALE / 2
				for _, sx in ipairs({ -1, 1 }) do
					table.insert(posts.helm, { pos = main.Position + right * sx * 3.5 + root.CFrame.LookVector * 2, face = root.CFrame.LookVector, y = deckY })
				end
			elseif (ShipParts[child.Name] and ShipParts[child.Name].cannon) then
				local look = main.CFrame.LookVector
				local side = (main.Position - root.Position):Dot(right) < 0 and posts.gunL or posts.gunR
				table.insert(side, { pos = main.Position - Vector3.new(look.X, 0, look.Z).Unit * 3.2, face = look, y = main.Position.Y - G * SCALE / 2 })
			elseif child.Name == "OarBench" and not child:FindFirstChild("HelmSeat") then -- R5: the captain rows that one
				table.insert(posts.oars, { pos = main.Position, face = root.CFrame.LookVector, y = main.Position.Y - G * SCALE / 2 })
			elseif child.Name == "GalleyStove" then
				table.insert(posts.galley, { pos = main.Position - root.CFrame.LookVector * 2.5, face = root.CFrame.LookVector, y = main.Position.Y - G * SCALE / 2 })
			elseif child.Name == "Hatch" then
				table.insert(posts.below, { pos = main.Position + right * 2.5, face = -right, y = main.Position.Y })
			end
		end
	end
	local rig = ship.sec and ship.sec.Rig
	local mast = rig and rig.models and rig.models[1]
	if mast and mast.Parent then
		local cf, size = mast:GetBoundingBox()
		local top = cf.Position + Vector3.new(0, size.Y / 2 - 3, 0)
		table.insert(posts.lookout, { pos = top + root.CFrame.LookVector * 0.8, face = root.CFrame.LookVector, y = top.Y })
	end
	-- extra deck spots along the middle line, bow to stern
	-- 0.1.292 (Sloop / Galleon x1.5): spread over the deck by the ship's size, off the centre line (masts, hatch,
	-- stove stand there), and stand on whatever deck is under the spot (deckY is the helm's, on the cabin roof)
	local inWorld = ship.model:IsDescendantOf(workspace)
	local stepZ = math.max(4, (ship.length or 20) * 0.08)
	local offX = math.max(1.5, (ship.width or 6) * 0.18)
	for k = -2, 2 do
		local pos = root.Position + root.CFrame.LookVector * k * stepZ + root.CFrame.RightVector * ((k % 2 == 0) and offX or -offX)
		table.insert(posts.deck, { pos = pos, face = -root.CFrame.RightVector, y = inWorld and deckAt(ship, pos) or deckY })
	end
	-- CR2: rail spots for a boarding party (both sides, facing out), the hatch spot falls back to amidships, the
	-- galley to aft by the helm
	local railX = math.max(1.5, (ship.width or 6) / 2 - 1.2)
	for k = -1, 1 do
		for _, sx in ipairs({ -1, 1 }) do
			local pos = root.Position + root.CFrame.LookVector * k * stepZ * 1.2 + right * sx * railX
			table.insert(posts.boarding, { pos = pos, face = right * sx, y = inWorld and deckAt(ship, pos) or deckY })
		end
	end
	if #posts.below == 0 then
		local pos = root.Position + right * 0.8
		table.insert(posts.below, { pos = pos, face = -right, y = inWorld and deckAt(ship, pos) or deckY })
	end
	local function take(key)
		return table.remove(posts[key] or {}, 1)
	end
	local AUTO = { Gunner = { "gunL", "gunR" }, Rower = { "oars" } }
	local FALLBACK = { gunL = { "gunR" }, gunR = { "gunL" }, galley = { "helm" }, helm = { "deck" }, lookout = { "helm" } }
	local folder = Instance.new("Model")
	folder.Name = "Recruits"
	for i, r in ipairs(list) do
		if i > 10 then
			break
		end
		local post = Recruits.Posts[r.post] and r.post or "auto"
		local spot
		if post == "auto" then
			for _, key in ipairs(AUTO[r.prof] or {}) do
				spot = spot or take(key)
			end
		else
			spot = take(post)
			for _, key in ipairs(FALLBACK[post] or {}) do
				spot = spot or take(key)
			end
		end
		spot = spot or take("deck") or take("helm") or take("boarding")
		if not spot then
			break
		end
		local fig = VoxelChar.Preview(Recruits.Look(r), r.race, r.variant, nil, { lite = true })
		fig:SetAttribute("CrewSeed", r.seed) -- CR1: RecruitService deck guards find their figure
		local face = Vector3.new(spot.face.X, 0, spot.face.Z)
		face = face.Magnitude > 0.01 and face.Unit or Vector3.zAxis
		local base = Vector3.new(spot.pos.X, spot.y, spot.pos.Z)
		fig:PivotTo(CFrame.lookAt(base, base + face))
		local main = fig.PrimaryPart
		for _, d in ipairs(fig:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Massless = true
				if d ~= main then
					local w = Instance.new("WeldConstraint")
					w.Part0 = main
					w.Part1 = d
					w.Parent = d
				end
			end
		end
		local weld = Instance.new("Weld")
		weld.Part0 = root
		weld.Part1 = main
		weld.C0 = root.CFrame:ToObjectSpace(main.CFrame)
		weld.Parent = main
		local prof = Recruits.Professions[r.prof]
		local tag = Instance.new("BillboardGui")
		tag.Size = UDim2.fromOffset(160, 22)
		tag.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
		tag.MaxDistance = 50
		tag.Parent = main
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.Arcade
		t.TextScaled = true
		t.TextStrokeTransparency = 0.3
		t.TextColor3 = Color3.fromRGB(255, 230, 170)
		local pinfo = post ~= "auto" and Recruits.Posts[post]
		t.Text = r.name .. " - " .. (prof and prof.name or "") .. (pinfo and (" / " .. pinfo.label) or "")
		t.Parent = tag
		fig.Parent = folder
	end
	folder.Parent = ship.model
end

-- 0.1.295 N7 (Studio: a free-walking R15 mutineer fell through the moving hull to the sea floor): a mutineer is a
-- deck figure like an NPC ship's crew: the sailor's own look, welded to the root (DeckWeld), a static monster that
-- crewStep walks over the deck (C0) and swings at the captain. ship.crew holds it until Ship.MutineersOff.
function Ship.MutineerAboard(ship, r, def, at, onDeath)
	local root = ship and ship.root
	if not root or ship.sinking or not ship.model.Parent then
		return nil
	end
	local fig = VoxelChar.Preview(Recruits.Look(r), r.race, r.variant, nil, { lite = true })
	fig.Name = "Mutineer"
	local l = root.CFrame:PointToObjectSpace(at)
	local hx, hz = math.max(1, ship.width / 2 - 1.5), math.max(1, ship.length / 2 - 1.5)
	local spot = root.CFrame:PointToWorldSpace(Vector3.new(math.clamp(l.X, -hx, hx), 0, math.clamp(l.Z, -hz, hz)))
	local base = Vector3.new(spot.X, deckAt(ship, spot), spot.Z)
	local face = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	fig:PivotTo(CFrame.lookAt(base, base + (face.Magnitude > 0.01 and face.Unit or Vector3.zAxis)))
	local main = fig.PrimaryPart
	for _, d in ipairs(fig:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = true -- clicks and aim rays find them
			d.CanTouch = false
			d.Massless = true
			if d ~= main then
				local w = Instance.new("WeldConstraint")
				w.Part0 = main
				w.Part1 = d
				w.Parent = d
			end
		end
	end
	local weld = Instance.new("Weld")
	weld.Name = "DeckWeld"
	weld.Part0 = root
	weld.Part1 = main
	weld.C0 = root.CFrame:ToObjectSpace(main.CFrame)
	weld.Parent = main
	CollectionService:AddTag(fig, "ShipCrew") -- client target lists (Combat)
	fig.Parent = ship.model
	local mob = R.MonsterService.Spawn("ShipCrew", main.Position, { def = def, model = fig, noRespawn = true, noRep = true, onDeath = onDeath })
	if not mob then
		fig:Destroy()
		return nil
	end
	ship.crew = ship.crew or {}
	table.insert(ship.crew, { fig = fig, weld = weld, home = weld.C0, at = weld.C0, role = "mutineer", mob = mob })
	return mob
end

function Ship.MutineersOff(ship)
	if not (ship and ship.crew) then
		return
	end
	for i = #ship.crew, 1, -1 do
		if ship.crew[i].role == "mutineer" then
			table.remove(ship.crew, i)
		end
	end
	if #ship.crew == 0 and not ship.npc then
		ship.crew = nil
	end
end

-- 0.1.132 (owner): the pirate gang of the waters at `pos` (Config/NPCShips Gangs), nil = a free pirate
local function gangAt(pos, segment)
	if math.random() < NPCShips.FreeChance then
		return nil
	end
	local seg = segment or SeaZones.Segment(pos)
	local picks = {}
	for _, k in ipairs({ seg, seg + 1 }) do
		local isl = Islands.Route[k]
		local g = isl and NPCShips.Gangs[isl.id]
		if g and SailArt.Island[g] then
			table.insert(picks, g)
		end
	end
	return picks[1] and picks[math.random(#picks)] or nil
end

local function spawnNPC(defId, pos, segment)
	local def = NPCShips.Ships[defId]
	local gang = def.faction == "Pirate" and gangAt(pos, segment) or nil
	local gangDef = gang and SailArt.Island[gang]
	local design = npcDesign(def)
	local yaw = math.random() * math.pi * 2
	local ship = buildShip(design, CFrame.new(pos.X, GameConfig.SeaLevel - G * 0.5, pos.Z) * CFrame.Angles(0, yaw, 0), { name = "NPC_" .. defId, colorFn = npcColor(def), hullStyle = HULL_STYLES[def.faction] or HULL_STYLES.None })
	ship.npc = def
	ship.npcId = defId -- N7: the saved consort fleet respawns by it
	ship.segment = segment
	ship.maxHp = def.hp
	ship.hp = def.hp
	ship.stats = { cannonsManned = def.cannons, crew = def.cannons }
	ship.model:SetAttribute("NPC", true)
	if not def.noCrew then
		local okCrew, crewErr = pcall(addCrew, ship, def)
		if not okCrew then
			warn("[ShipService] NPC crew failed:", crewErr)
		end
	end
	ship.model:SetAttribute("Faction", def.faction)
	if def.sailColor then
		ship.model:SetAttribute("SailColor", def.sailColor)
	end
	if gangDef then -- the gang's mark on its own sail cloth, its name under the HP bar (ShipBars)
		ship.model:SetAttribute("Emblem", gang)
		ship.model:SetAttribute("SailColor", gangDef.sail)
		ship.model:SetAttribute("CrewName", gangDef.name)
	end
	ship.model:SetAttribute("Tier", def.tier)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(260, 46)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 34, 0)
	bb.MaxDistance = 700
	bb.Parent = ship.root
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.Arcade
	t.TextScaled = true
	t.TextStrokeTransparency = 0.3
	t.TextColor3 = def.faction == "Marine" and Color3.fromRGB(150, 200, 255) or def.faction == "Town" and Color3.fromRGB(255, 215, 110) or Color3.fromRGB(255, 110, 110)
	local shipName = gangDef and gangDef.ship and (def.name:gsub("^Pirate", gangDef.ship)) or def.name
	ship.model:SetAttribute("ShipName", shipName)
	t.Text = string.rep("★", def.tier) .. " " .. shipName .. " Lv." .. def.level
	t.Parent = bb
	setAttrs(ship)
	return ship
end

-- N4 tests (AdminParts spawn:<id>): an NPC ship at pos, no segment (the spawner neither counts nor replaces it)
function Ship.SpawnNpcAt(defId, pos)
	return spawnNPC(defId, pos, nil)
end

local function pickTier(weights)
	local r = math.random()
	local acc = 0
	for i, w in ipairs(weights) do
		acc += w
		if r <= acc then
			return i
		end
	end
	return 1
end

-- W1 (owner: the sea is the north-east quarter of the world, the route zigzags west): a stretch of the route = from
-- route island `seg` to the next one (the last stretch ends at the Backflow Peak canal). NPC ships spawn and wander
-- up to SPREAD studs either side of that line, clear of islands, walls, the Doldrums and a sea boss's waters
-- (v0.25.8: the Bay Serpent's spot got crowded).
local SPREAD = 1000
local function segmentEnds(seg)
	local pts = WorldShape.RoutePoints()
	seg = math.clamp(seg or 1, 1, #pts - 1)
	return pts[seg], pts[seg + 1]
end

local function segmentPoint(seg)
	local a, b = segmentEnds(seg)
	local isl = Islands.Route[seg]
	local dir = (b - a).Magnitude > 1 and (b - a).Unit or Vector2.new(1, 0)
	local side = Vector2.new(-dir.Y, dir.X)
	for _ = 1, 12 do
		local p = a:Lerp(b, 0.15 + math.random() * 0.7) + side * ((math.random() * 2 - 1) * SPREAD)
		local x, z = WorldShape.ClampSea1(p.X, p.Y, 300)
		local q = Vector3.new(x, 0, z)
		local near, d = SeaZones.NearestIsland(q)
		local ok = not (near and d < near.radius + 200)
		if ok and isl and isl.boss and isl.boss.sea and isl.boss.offset then
			ok = (Vector2.new(x, z) - (a + isl.boss.offset)).Magnitude > 520
		end
		if ok then
			return q
		end
	end
	local m = (a + b) / 2
	return Vector3.new(m.X, 0, m.Y)
end

local function npcSpawner()
	while true do
		task.wait(NPCShips.SpawnInterval)
		local counts = {}
		local byFaction = {} -- 0.1.192: [seg] = { Marine = n, Pirate = n }
		for _, s in pairs(ships) do
			if s.npc and s.segment then
				counts[s.segment] = (counts[s.segment] or 0) + 1
				local f = byFaction[s.segment] or {}
				byFaction[s.segment] = f
				f[s.npc.faction] = (f[s.npc.faction] or 0) + 1
			end
		end
		for seg = 1, #Islands.Route do
			local a, b = segmentEnds(seg)
			local near = false
			for _, pl in ipairs(Players:GetPlayers()) do
				local root = R.PlayerService.Root(pl)
				if root and WorldShape.SegDist(Vector2.new(root.Position.X, root.Position.Z), a, b) < 2600 then
					near = true
				end
			end
			if near and (counts[seg] or 0) < NPCShips.MaxPerSegment then
				local tier = pickTier(NPCShips.SegmentTierWeights[seg] or { 1 })
				-- 0.1.192 (owner: see pirates as often as Marines): the side with fewer ships on this stretch comes next
				local f = byFaction[seg] or {}
				local nm, np = f.Marine or 0, f.Pirate or 0
				local faction = nm < np and "Marine" or np < nm and "Pirate" or (math.random() < 0.5 and "Marine" or "Pirate")
				spawnNPC(faction .. tier, segmentPoint(seg), seg)
			end
		end
	end
end

-- ===== R4 Sea Events (Services/SeaEventService) =====
-- a spot on the sea near players: the route stretch with the most players close to it (else the first one).
-- Returns pos (Vector3 at y 0), the stretch, and a ship tier picked from that stretch's weights.
function Ship.EventSpot()
	local best, bestN = 1, 0
	for seg = 1, #Islands.Route do
		local a, b = segmentEnds(seg)
		local n = 0
		for _, pl in ipairs(Players:GetPlayers()) do
			local root = R.PlayerService.Root(pl)
			if root and WorldShape.SegDist(Vector2.new(root.Position.X, root.Position.Z), a, b) < 2600 then
				n += 1
			end
		end
		if n > bestN then
			best, bestN = seg, n
		end
	end
	return segmentPoint(best), best, pickTier(NPCShips.SegmentTierWeights[best] or { 1 })
end

-- an NPC ship that belongs to an event: not counted by the segment spawner, wanders within `leash` of `anchor`,
-- ev.onSink(ship, topDamager) runs when it sinks
function Ship.SpawnEventShip(defId, pos, ev, leash)
	local ship = spawnNPC(defId, pos, nil)
	ship.event, ship.anchor, ship.leash = ev, Vector3.new(pos.X, 0, pos.Z), leash or 200
	return ship
end

function Ship.Despawn(ship)
	if ships[ship.id] then
		despawn(ship)
	end
end

function Ship.Alive(ship)
	return ship ~= nil and not ship.sinking and ships[ship.id] ~= nil
end

-- ===== Ships v3 N4 (docs/Plan-Ships-v3.md sec 3 + 4): wind, storms, Dead in the Water, consorts =====
local YIELD = NPCShips.Yield
local tack, stormAway, strikeColours, yieldThink, leaveThink, consortCheck, consortFollow

-- a goal straight into the wind: sail close-hauled TackOff off the wind's eye, going about every TackEvery s
function tack(ship, pos, desired, now)
	local S = NPCShips.Sail
	local wdir = Wind.Dir(pos.X, pos.Z, workspace:GetServerTimeNow())
	if desired:Dot(wdir) > S.IntoWind then
		if ship.tackSide then
			ship.tackSide = nil
			ship.model:SetAttribute("Tacking", nil)
		end
		return desired
	end
	if not ship.tackSide or now >= (ship.tackFlip or 0) then
		local cross = desired.X * wdir.Z - desired.Z * wdir.X
		ship.tackSide = ship.tackSide and -ship.tackSide or (cross >= 0 and 1 or -1)
		ship.tackFlip = now + S.TackEvery
		ship.model:SetAttribute("Tacking", ship.tackSide)
	end
	local a = S.TackOff * ship.tackSide
	local c, sn = math.cos(a), math.sin(a)
	return Vector3.new(-wdir.X * c + wdir.Z * sn, 0, -wdir.X * sn - wdir.Z * c)
end

-- keep StormClear studs off every storm's edge
function stormAway(pos, desired)
	for _, e in ipairs(weatherList) do
		if e.kind == "S" then
			local off = Vector3.new(pos.X - e.x, 0, pos.Z - e.z)
			local m = off.Magnitude
			if m > 1 and m - e.r < NPCShips.Sail.StormClear then
				desired = (desired + off.Unit * 2.5).Unit
			end
		end
	end
	return desired
end

local function shipName(ship)
	return ship.model:GetAttribute("ShipName") or (ship.npc and ship.npc.name) or "ship"
end

local function plate(ship, text, color)
	local bb = ship.root:FindFirstChildOfClass("BillboardGui")
	local t = bb and bb:FindFirstChildOfClass("TextLabel")
	if t then
		t.Text = text
		t.TextColor3 = color
	end
end

local function crewHands(ship, up)
	for _, c in ipairs(ship.crew or {}) do
		local mob = c.mob
		if mob and not mob.dead and mob.hum then
			mob.target = nil
			if up then
				pcall(Anim.Play, mob.hum, "Mob_Yield", { fade = 0.25 })
			else
				pcall(Anim.Stop, mob.hum, "Mob_Yield", 0.2)
			end
		end
	end
end

local function dropYield(ship)
	for _, n in ipairs({ "GVWhiteFlag", "GVYieldPoint" }) do
		local x = ship.model:FindFirstChild(n, true)
		if x then
			x:Destroy()
		end
	end
	ship.model:SetAttribute("Yield", nil)
	crewHands(ship, false)
end

-- rig 0 or hull under HullBelow: the white flag goes up at the mast head, the crew put their hands up, and a prompt at
-- the helm asks the boarder: ROB, RELEASE or RECRUIT (client Prompt kind "ShipYield" -> ShipYieldChoice)
function strikeColours(ship, now)
	ship.yielded = now
	ship.target = nil
	ship.steer, ship.throttle = 0, 0
	ship.model:SetAttribute("Yield", true)
	local root = ship.root
	local deck = deckAt(ship, root.Position)
	local rig = ship.sec and ship.sec.Rig
	local top = Vector3.new(root.Position.X, deck + 12, root.Position.Z)
	local m = rig and rig.hp > 0 and rig.models and rig.models[1]
	if m and m.Parent then
		local cf, size = m:GetBoundingBox()
		top = cf.Position + Vector3.new(0, size.Y / 2 + 1, 0)
	end
	local flag = Instance.new("Model")
	flag.Name = "GVWhiteFlag"
	local function bit(size, cf, color, mat)
		local p = Instance.new("Part")
		p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.CastShadow, p.Anchored = false, false, false, true, false, false
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1, w.Parent = root, p, p
		p.Parent = flag
	end
	local rot = root.CFrame - root.Position
	bit(Vector3.new(0.5, 8, 0.5), CFrame.new(top + Vector3.new(0, 4, 0)) * rot, Color3.fromRGB(120, 86, 52), Enum.Material.Wood)
	bit(Vector3.new(0.2, 3.4, 5.5), CFrame.new(top + Vector3.new(0, 6.2, 0)) * rot * CFrame.new(0, 0, 2.9), Color3.fromRGB(246, 246, 240), Enum.Material.Plaster)
	flag.Parent = ship.model
	crewHands(ship, true)
	-- the prompt by the helm (pulled toward the middle of the deck)
	local helm = ship.sec and ship.sec.Helm
	local at = root.Position
	if helm and helm.models[1] and helm.models[1].Parent then
		local hp = helm.models[1]:GetPivot().Position
		at = hp + (root.Position - hp) * Vector3.new(1, 0, 1) * 0.25
	end
	local a = Instance.new("Attachment")
	a.Name = "GVYieldPoint"
	a.Parent = root
	a.WorldPosition = Vector3.new(at.X, deckAt(ship, at) + 3, at.Z)
	ship.yieldPoint = a
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "GVYield"
	pp.ActionText = "Rob, Release or Recruit"
	pp.ObjectText = shipName(ship) .. " (white flag)"
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 16
	pp.RequiresLineOfSight = false
	pp.Parent = a
	pp.Triggered:Connect(function(pl)
		if ship.yielded and not ship.yieldDone and not ship.sinking then
			Net.Push(pl, "Prompt", { kind = "ShipYield", id = ship.id, text = shipName(ship)
				.. " strikes its colours! ROB its hold, RELEASE it, or RECRUIT it to sail under your flag?" })
		end
	end)
	Net.FX("Miss", { pos = top + Vector3.new(0, 9, 0), text = "WHITE FLAG!", color = Color3.fromRGB(250, 250, 245) }, top, 700)
	for pl in pairs(ship.damageBy) do
		if typeof(pl) == "Instance" and pl.Parent then
			R.PlayerService.Notify(pl, "⚐ The " .. shipName(ship) .. " strikes its colours! Board her and take the helm: ROB, RELEASE or RECRUIT", "good")
		end
	end
	setAttrs(ship)
end

-- after the answer (or nobody came): it lies still LeaveAfter s, patches its rig and sails off, gone after LeaveFor s
local function sailOff(ship, delay)
	ship.yieldDone = true
	task.delay(delay or 0, function()
		if not ships[ship.id] or ship.sinking or ship.consortOf then
			return
		end
		dropYield(ship)
		ship.yielded = nil
		local rig = ship.sec and ship.sec.Rig
		if rig and rig.max > 0 and rig.hp < rig.max * YIELD.RigBack then
			local was = rig.hp
			rig.hp = rig.max * YIELD.RigBack
			if was <= 0 then
				rigUp(ship)
			end
		end
		ship.leaving = os.clock() + YIELD.LeaveFor
		ship.leaveDir = nil
		setAttrs(ship)
	end)
end

function yieldThink(ship, now)
	ship.steer, ship.throttle = 0, 0
	if not ship.yieldDone and now - ship.yielded > YIELD.Time then
		sailOff(ship, 0) -- nobody came to decide: it limps away
	end
end

-- sailing off (after ROB / RELEASE / no answer, or a consort that lost its captain): away from the nearest player ship,
-- then gone
function leaveThink(ship, now)
	if now >= ship.leaving then
		despawn(ship)
		return
	end
	local pos = ship.root.Position
	if not ship.leaveDir then
		local away, best = nil, math.huge
		for _, o in pairs(ships) do
			if o.owner and o.root and not o.sinking then
				local d = flat(o.root.Position, pos)
				if d < best and d > 1 then
					best, away = d, Vector3.new(pos.X - o.root.Position.X, 0, pos.Z - o.root.Position.Z).Unit
				end
			end
		end
		ship.leaveDir = away or Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
	end
	local desired = stormAway(pos, ship.leaveDir)
	local island, idist = SeaZones.NearestIsland(pos)
	if island and idist < island.radius + 90 then
		desired = (desired + Vector3.new(pos.X - island.x, 0, pos.Z - (island.z or 0)).Unit * 2).Unit
	end
	ship.steer = math.clamp(-wrapAngle(math.atan2(-desired.X, -desired.Z) - ship.yaw) * 2, -1, 1)
	ship.throttle = 0.8
end

-- ===== consorts (owner, N4: "besides rob / release, RECRUIT: the ship changes to our flag") =====
-- A recruited ship follows its captain's ship this voyage under the captain's colours and fights whoever fights the
-- captain (or what the captain shot at). It sails off when the captain docks, sinks or leaves. Feeding, loyalty and
-- betrayal come with N6 (an instigator turns the fleet; the sails then take that NPC's look).
local function consortsOf(player)
	local out = {}
	for _, o in pairs(ships) do
		if o.consortOf == player and not o.sinking then
			table.insert(out, o)
		end
	end
	return out
end

local function consortLeave(ship, why)
	local pl = ship.consortOf
	if pl and pl.Parent then
		R.PlayerService.Notify(pl, "Your consort " .. shipName(ship) .. " sails away (" .. why .. ")", "bad")
	end
	ship.consortOf = nil
	ship.model:SetAttribute("ConsortOf", nil)
	ship.target = nil
	ship.leaving = os.clock() + YIELD.LeaveFor
	ship.leaveDir = nil
end

-- every think: still a captain at sea? a fight to join? false = it is sailing off now
function consortCheck(ship, now)
	local pl = ship.consortOf
	local cs = pl and pl.Parent and Ship.GetShipOf(pl)
	if not cs or cs.sinking or not cs.root or cs.test then
		consortLeave(ship, pl and pl.Parent and "its captain is no longer at sea" or "its captain left")
		return false
	end
	ship.captainShip = cs
	-- 0.1.282 (Studio check): her crew keep mending the rig (RecruitRig/s of max); at RigBack 0.3 she crawled at ~5
	-- studs/s and never caught up with her captain
	local rig = ship.sec and ship.sec.Rig
	local dt = math.min(now - (ship.mendAt or now), 1)
	ship.mendAt = now
	if rig and rig.max > 0 and rig.hp < rig.max and dt > 0 then
		local was = rig.hp
		rig.hp = math.min(rig.max, rig.hp + rig.max * YIELD.RecruitRig * dt)
		if was <= 0 and rig.hp > 0 then
			rigUp(ship)
		end
		if math.floor(was / rig.max * 10) ~= math.floor(rig.hp / rig.max * 10) then
			setAttrs(ship)
		end
	end
	if ship.target and (ship.target.sinking or not ships[ship.target.id] or not hostile(ship, ship.target)) then
		ship.target = nil
	end
	if not ship.target then
		-- foes around the CAPTAIN (she may trail behind): the 360 used to be measured from the consort, so a
		-- straggler never joined the fight her captain was in
		local pos = cs.root.Position
		local best, bestD = nil, 360
		for _, o in pairs(ships) do
			if o ~= ship and not o.sinking and o.root and hostile(ship, o)
				and (o.target == cs or (o.target and o.target.consortOf == pl) or (o.damageBy[pl] or 0) > 0 or (cs.damageBy[o.owner or o] or 0) > 0) then
				local d = flat(o.root.Position, pos)
				if d < bestD then
					best, bestD = o, d
				end
			end
		end
		ship.target = best
	end
	return true
end

-- station off the captain's quarter (slot 1 = starboard, -1 = port); match the captain's speed once there
function consortFollow(ship, pos)
	local cs = ship.captainShip
	local cp = cs.root.Position
	local bow = Vector3.new(-math.sin(cs.yaw), 0, -math.cos(cs.yaw))
	local right = Vector3.new(-bow.Z, 0, bow.X)
	local slot = cp - bow * 70 + right * (ship.consortSlot or 1) * 55
	ship.waypoint = slot
	local to = Vector3.new(slot.X - pos.X, 0, slot.Z - pos.Z)
	if to.Magnitude < 30 then
		local match = math.clamp(math.abs(cs.speed or 0) / math.max(1, ship.maxSpeed or 1), 0, 1)
		return (bow + to * 0.02).Unit, match
	end
	return to.Unit, math.clamp(to.Magnitude / 90, 0.4, 1)
end

local consortPlate, fleetSave -- N7, below
local function makeConsort(ship, player, rec)
	local mine = consortsOf(player)
	-- N7: her own loyalty, captain, Ideal and colours (kept for an instigator's betrayal), saved in p.fleet
	if not ship.fleet then
		local m0 = ship.model
		local seed = rec and rec.seed or math.random(1, 2 ^ 30)
		ship.fleet = {
			seed = seed,
			loyalty = rec and tonumber(rec.loyalty) or Recruits.Fleet.Start,
			emblem = rec and rec.emblem or m0:GetAttribute("Emblem"),
			sail = rec and rec.sail or m0:GetAttribute("SailColor"),
			instigator = Recruits.FleetInstigator(seed),
			captain = Recruits.FleetCaptain(seed),
			ideal = Recruits.FleetIdeal(seed),
		}
	end
	ship.leaving = nil
	ship.turnedOn = nil
	ship.consortOf = player
	ship.consortSlot = #mine % 2 == 0 and 1 or -1
	ship.yielded = nil
	ship.yieldDone = true
	ship.segment = nil -- the segment spawner no longer counts it
	ship.anchor = nil
	ship.target = nil
	dropYield(ship)
	-- the crew patch her up enough to sail
	local rig = ship.sec and ship.sec.Rig
	if rig and rig.max > 0 and rig.hp < rig.max * YIELD.RigBack then
		local was = rig.hp
		rig.hp = rig.max * YIELD.RigBack
		if was <= 0 then
			rigUp(ship)
		end
	end
	ship.hp = math.max(ship.hp, ship.maxHp * YIELD.RecruitHull)
	plugLeaks(ship, math.huge, "PATCHED")
	ship.flood = 0
	-- your colours: crew flag (GuildService.ShipFlag) or your faction's mark, your ship's cloth colour
	local m = ship.model
	m:SetAttribute("ConsortOf", player.UserId)
	m:SetAttribute("Emblem", nil)
	m:SetAttribute("Faction", player:GetAttribute("Faction") or "Pirate")
	local cs = Ship.GetShipOf(player)
	m:SetAttribute("SailColor", cs and cs.model:GetAttribute("SailColor") or "F2EEE2")
	pcall(R.GuildService.ShipFlag, m, player)
	if not m:GetAttribute("CrewName") then
		m:SetAttribute("CrewName", player.DisplayName .. "'s fleet")
	end
	consortPlate(ship)
	fleetSave(player, ship)
	setAttrs(ship)
end

-- ===== N7: consort fleet loyalty (Config/Recruits R.Fleet) =====
local FLEET = Recruits.Fleet
function consortPlate(ship)
	local pl, fl = ship.consortOf, ship.fleet
	if not (pl and fl) then
		return
	end
	local t = Recruits.LoyaltyTier(fl.loyalty)
	plate(ship, "⚓ " .. pl.DisplayName .. "'s " .. shipName(ship) .. "  " .. Recruits.Ideals[fl.ideal].icon .. " " .. fl.loyalty, fl.loyalty < FLEET.Warn and t.color or Color3.fromRGB(130, 235, 150))
	local m = ship.model
	m:SetAttribute("FleetLoyalty", fl.loyalty)
	m:SetAttribute("FleetCaptain", fl.captain)
	m:SetAttribute("FleetIdeal", fl.ideal)
end

local function fleetList(p)
	if type(p.fleet) ~= "table" then
		p.fleet = {}
	end
	return p.fleet
end

function fleetSave(player, ship)
	local p = R.DataService.Get(player)
	local fl = ship.fleet
	if not (p and fl and ship.npcId) then
		return
	end
	local list = fleetList(p)
	local rec
	for _, o in ipairs(list) do
		if o.seed == fl.seed then
			rec = o
		end
	end
	if not rec then
		rec = { seed = fl.seed }
		table.insert(list, rec)
	end
	rec.def, rec.name, rec.loyalty, rec.emblem, rec.sail = ship.npcId, shipName(ship), fl.loyalty, fl.emblem, fl.sail
	R.PlayerService.MarkDirty(player)
end

function Ship.FleetDrop(player, seed)
	local p = R.DataService.Get(player)
	local list = p and fleetList(p) or {}
	for i = #list, 1, -1 do
		if list[i].seed == seed then
			table.remove(list, i)
			R.PlayerService.MarkDirty(player)
		end
	end
end

-- the consorts sailing with this captain right now
function Ship.FleetOf(player)
	local out = {}
	for _, o in ipairs(consortsOf(player)) do
		if o.fleet then
			table.insert(out, o)
		end
	end
	return out
end

local function fleetShip(seed)
	for _, o in pairs(ships) do
		if o.fleet and o.fleet.seed == seed and not o.sinking and not o.turnedOn then
			return o
		end
	end
	return nil
end

local betray -- below
function Ship.FleetLoyalty(ship, delta)
	local fl, pl = ship.fleet, ship.consortOf
	if not (fl and pl) or ship.sinking then
		return
	end
	delta = tonumber(delta) or 0
	local d = delta >= 0 and math.floor(delta + 0.5) or -math.floor(-delta + 0.5)
	local before = fl.loyalty
	fl.loyalty = math.clamp(before + d, 0, 100)
	consortPlate(ship)
	fleetSave(pl, ship)
	if before >= FLEET.Warn and fl.loyalty < FLEET.Warn then
		R.PlayerService.Notify(pl, "Grumbling in the fleet: " .. fl.captain .. " of the " .. shipName(ship) .. " is losing faith in you", "bad")
	end
	if fl.instigator and fl.loyalty < FLEET.Betray then
		betray(ship)
	end
end

-- a deed (RecruitService.Ideal): each consort captain feels it by their own Ideal, at FLEET.IdealK strength
function Ship.FleetIdeal(player, deed)
	local ev = Recruits.IdealEvents[deed]
	if not ev then
		return
	end
	for _, o in ipairs(Ship.FleetOf(player)) do
		local d = ev[o.fleet.ideal]
		if d and d ~= 0 then
			Ship.FleetLoyalty(o, d * FLEET.IdealK)
		end
	end
end

-- the instigator turns the whole fleet: they fly the instigator's colours and attack their old captain
function betray(inst)
	local pl = inst.consortOf
	local fl = inst.fleet
	if not (pl and fl) then
		return
	end
	local cs = Ship.GetShipOf(pl)
	local list = Ship.FleetOf(pl)
	local name = fl.captain
	for _, o in ipairs(list) do
		Ship.FleetDrop(pl, o.fleet.seed)
		o.consortOf = nil
		o.fleet = nil
		o.turnedOn = pl
		o.turnedUntil = os.clock() + 300
		o.leaving = nil
		o.target = cs and not cs.sinking and cs or nil
		local m = o.model
		m:SetAttribute("ConsortOf", nil)
		m:SetAttribute("FleetLoyalty", nil)
		m:SetAttribute("SailArt", nil)
		m:SetAttribute("Emblem", fl.emblem)
		m:SetAttribute("SailColor", fl.sail or "5A1E1E")
		m:SetAttribute("Faction", "Pirate")
		m:SetAttribute("CrewName", name .. "'s turncoats")
		plate(o, "☠ " .. name .. "'s " .. shipName(o), Color3.fromRGB(255, 110, 110))
		setAttrs(o)
		if o.root then
			Net.FX("Miss", { pos = o.root.Position + Vector3.new(0, 14, 0), text = "BETRAYAL!", color = Color3.fromRGB(255, 110, 110) }, o.root.Position, 700)
		end
	end
	R.PlayerService.Notify(pl, "BETRAYAL! " .. name .. " turned your fleet against you: " .. #list .. " ship" .. (#list == 1 and " now flies" or "s now fly")
		.. " the " .. shipName(inst) .. "'s colours!", "bad")
end
Ship.Betray = betray

-- your ship docked: a plain consort under FLEET.Desert sails home for good (an instigator stays and waits...)
function Ship.FleetPortCall(player)
	local p = R.DataService.Get(player)
	local list = p and fleetList(p) or {}
	local gone = {}
	for i = #list, 1, -1 do
		local rec = list[i]
		if (tonumber(rec.loyalty) or 0) < FLEET.Desert and not Recruits.FleetInstigator(rec.seed) then
			table.remove(list, i)
			table.insert(gone, tostring(rec.name))
			local live = fleetShip(rec.seed)
			if live then
				live.fleet = nil
			end
		end
	end
	if #gone > 0 then
		R.PlayerService.MarkDirty(player)
		R.PlayerService.Notify(player, table.concat(gone, ", ") .. " left your fleet: they had lost faith in you", "bad")
	end
	return #gone
end

-- every 2 s: the saved fleet sails out to its captain once the captain is out at sea, one ship at a time
local joinAt = setmetatable({}, { __mode = "k" })
local function joinSpot(cs)
	local cp = cs.root.Position
	local near, d = SeaZones.NearestIsland(cp)
	if near and d < near.radius + 250 then
		return nil
	end
	local bow = Vector3.new(-math.sin(cs.yaw), 0, -math.cos(cs.yaw))
	local right = Vector3.new(-bow.Z, 0, bow.X)
	for _, side in ipairs({ 1, -1 }) do
		local q = cp - bow * 170 + right * side * 70
		local n2, d2 = SeaZones.NearestIsland(q)
		if not (n2 and d2 < n2.radius + 150) then
			return q
		end
	end
	return nil
end
function Ship.FleetTick()
	local now = os.clock()
	for _, pl in ipairs(Players:GetPlayers()) do
		local p = R.DataService.Get(pl)
		local list = p and p.fleet
		local cs = type(list) == "table" and #list > 0 and now >= (joinAt[pl] or 0) and Ship.GetShipOf(pl)
		if cs and not cs.test and not cs.sinking and cs.root then
			for i = #list, 1, -1 do
				local rec = list[i]
				if not NPCShips.Ships[rec.def] then
					table.remove(list, i)
				else
					local live = fleetShip(rec.seed)
					if live and live.consortOf ~= pl and not live.consortOf then
						makeConsort(live, pl, rec)
						R.PlayerService.Notify(pl, shipName(live) .. " turns back and rejoins your fleet", "good")
						joinAt[pl] = now + FLEET.Rejoin
						break
					elseif not live and #consortsOf(pl) < YIELD.MaxConsorts then
						local pos = joinSpot(cs)
						if not pos then
							break
						end
						local s = spawnNPC(rec.def, pos, nil)
						if s then
							s.yieldDone = true
							makeConsort(s, pl, rec)
							R.PlayerService.Notify(pl, shipName(s) .. " (" .. s.fleet.captain .. ") sails out to join your fleet", "good")
							if s.fleet.instigator and s.fleet.loyalty < FLEET.Betray then
								task.delay(20, function()
									if s.consortOf == pl and s.fleet and s.fleet.loyalty < FLEET.Betray then
										betray(s)
									end
								end)
							end
						end
						joinAt[pl] = now + FLEET.Rejoin
						break
					end
				end
			end
		end
	end
end

-- ===== N7: crew combos (Config/Recruits R.Combos): a Devoted sailor of that job aboard, buttons in the ship card =====
local COMBO = Recruits.Combos

-- the ram: an enemy hull in front of the bow while Ramming Speed runs takes the blow and a hole (once per ram)
function Ship.RamCheck(ship)
	local c = COMBO.Ramming
	local pos = ship.root.Position
	local bow = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
	for _, o in pairs(ships) do
		if o ~= ship and not o.sinking and o.root and hostile(ship, o) then
			local to = Vector3.new(o.root.Position.X - pos.X, 0, o.root.Position.Z - pos.Z)
			if to.Magnitude < ((ship.radius or 20) + (o.radius or 20)) * 0.75 and (to.Magnitude < 1 or to.Unit:Dot(bow) > 0.3) then
				ship.ramUntil = nil
				local hit = pos + to * 0.5
				Ship.DamageShip(o, (o.maxHp or 1000) * c.hull + (ship.maxHp or 1000) * c.hull * 0.5, ship, ship.owner, true)
				openLeak(o)
				Ship.DamageShip(ship, (ship.maxHp or 1000) * c.own, o, nil, true)
				Net.FX("Explosion", { pos = hit + Vector3.new(0, 3, 0), radius = 6 }, hit, 600)
				Net.FX("Miss", { pos = hit + Vector3.new(0, 10, 0), text = "RAMMED!", color = Color3.fromRGB(255, 200, 90) }, hit, 600)
				return
			end
		end
	end
end

-- Crossfire: the crew's answering volley - at an enemy on the other side if there is one, else the same target
local function crossAim(ship, target)
	local pos = ship.root.Position
	local bow = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
	local right = Vector3.new(-bow.Z, 0, bow.X)
	local side = right:Dot(target - pos) >= 0 and 1 or -1
	local best, bestD = nil, 280
	for _, o in pairs(ships) do
		if o ~= ship and not o.sinking and o.root and hostile(ship, o) then
			local q = o.root.Position
			local d = flat(q, pos)
			if d < bestD and right:Dot(q - pos) * side < 0 then
				best, bestD = q, d
			end
		end
	end
	return best or target
end
function Ship.CrossfireAfter(ship, player, target, mult, shot)
	local cf = ship.crossfire
	if not cf or os.clock() > cf.untilT then
		return
	end
	ship.crossfire = nil
	task.delay(COMBO.Crossfire.delay, function()
		if not ships[ship.id] or ship.sinking then
			return
		end
		local aim = crossAim(ship, target)
		local fired = volley(ship, aim, #ship.cannons, mult * COMBO.Crossfire.mult, player, 8, nil, nil, { shot = shot, ignoreReload = true })
		if fired > 0 then
			Net.FX("Miss", { pos = ship.root.Position + Vector3.new(0, 10, 0), text = "CROSSFIRE!", color = Color3.fromRGB(255, 200, 90) }, ship.root.Position, 500)
		end
	end)
end

-- CrewCombo { id }
function Ship.CrewCombo(player, data)
	local id = type(data) == "table" and data.id
	local c = type(id) == "string" and COMBO[id]
	if not c then
		return false
	end
	local ship = Ship.GetShipOf(player)
	if not ship or ship.test or ship.sinking or not ship.root or shipUnder(player) ~= ship then
		return false, "Be aboard your own ship at sea"
	end
	if ship.mutiny then
		return false, "Not with a mutiny on deck!"
	end
	local r = R.RecruitService.Devoted(player, c.prof)
	if not r then
		return false, c.name .. " needs a Devoted " .. Recruits.Professions[c.prof].name .. " aboard (loyalty 80+)"
	end
	local left = (player:GetAttribute("ComboReady_" .. id) or 0) - workspace:GetServerTimeNow()
	if left > 0 then
		return false, string.format("%s ready in %ds", c.name, math.ceil(left))
	end
	local now = os.clock()
	local msg
	if id == "Crossfire" then
		ship.crossfire = { untilT = now + Recruits.ArmFor }
		msg = "Crossfire: fire a volley and " .. r.name .. "'s gunners answer it!"
	elseif id == "Ramming" then
		ship.ramUntil = now + c.dur
		msg = "RAMMING SPEED! Aim the bow at an enemy hull"
	elseif id == "Brace" then
		ship.braceUntil = now + c.dur
		plugLeaks(ship, 1, "BRACED!")
		msg = "BRACE! Half damage for " .. c.dur .. " s"
	elseif id == "HotMeal" then
		local fed = 0
		for _, pl in ipairs(Players:GetPlayers()) do
			local hum, root = R.PlayerService.Humanoid(pl), R.PlayerService.Root(pl)
			if hum and root and hum.Health > 0 and shipUnder(pl) == ship then
				local add = math.floor(hum.MaxHealth * c.heal)
				hum.Health = math.min(hum.MaxHealth, hum.Health + add)
				Net.Push(pl, "StaminaFull", {})
				Net.FX("Heal", { pos = root.Position + Vector3.new(0, 4, 0), amount = add }, root.Position, 200)
				fed += 1
			end
		end
		Ship.Cheer(player, c.morale)
		msg = "Hot Meal! " .. fed .. " fed, +" .. c.morale .. " morale"
	end
	player:SetAttribute("ComboReady_" .. id, workspace:GetServerTimeNow() + c.cd)
	R.RecruitService.ComboShout(player, r, c)
	Net.FX("Miss", { pos = ship.root.Position + Vector3.new(0, 12, 0), text = string.upper(c.name) .. "!", color = Color3.fromRGB(255, 225, 120) }, ship.root.Position, 500)
	return true, msg
end

local function standing(player, gain, def)
	local changes = {}
	for k, n in pairs(gain or {}) do
		local id = k == "Own" and def.faction or k
		changes[id] = (changes[id] or 0) + n
	end
	pcall(R.RepService.Add, player, changes)
end

-- ShipYieldChoice { id, choice = "rob" | "release" | "recruit" }
local function yieldChoice(player, data)
	if type(data) ~= "table" or type(data.id) ~= "number" or type(data.choice) ~= "string" then
		return false
	end
	local ship = ships[data.id]
	if not ship or not ship.npc or not ship.yielded or ship.yieldDone or ship.sinking or not ship.yieldPoint then
		return false, "She already sailed off"
	end
	local root = R.PlayerService.Root(player)
	local at = ship.yieldPoint.WorldPosition
	if not root or (root.Position - at).Magnitude > YIELD.Reach then
		return false, "Too far: board her and go to the helm"
	end
	local def = ship.npc
	local text
	if data.choice == "rob" then
		local b = def.beli or { 0, 0 }
		R.MonsterService.RollDrops(player, { drops = def.drops, beli = { math.floor(b[1] * YIELD.RobMult), math.floor(b[2] * YIELD.RobMult) } }, YIELD.RobMult, at)
		R.PartyService.ShareExp(player, def.exp, def.exp * 0.6, at)
		standing(player, Factions.Gain.Rob, def)
		pcall(R.RecruitService.Ideal, player, def.faction == "Town" and "RobMerchant" or "RobShip") -- N6
		ship.robbed = true
		text = "ROBBED!"
		sailOff(ship, YIELD.LeaveAfter)
	elseif data.choice == "release" then
		R.PlayerService.GiveExp(player, def.exp * YIELD.ReleaseExp, def.exp * YIELD.ReleaseExp * 0.6, at)
		standing(player, Factions.Gain.Spare, def)
		pcall(R.RecruitService.Ideal, player, "Release") -- N6
		text = "THANK YOU!"
		sailOff(ship, YIELD.LeaveAfter)
	elseif data.choice == "recruit" then
		local cs = Ship.GetShipOf(player)
		if not cs or cs.test or cs.sinking then
			return false, "You need your own ship at sea to lead a fleet"
		end
		if #consortsOf(player) >= YIELD.MaxConsorts then
			return false, "Your fleet is full (" .. YIELD.MaxConsorts .. " ships follow you already)"
		end
		R.PlayerService.GiveExp(player, def.exp * YIELD.ReleaseExp, def.exp * YIELD.ReleaseExp * 0.6, at)
		standing(player, YIELD.RecruitRep, def)
		makeConsort(ship, player)
		text = "AYE, CAPTAIN!"
		R.PlayerService.Notify(player, shipName(ship) .. " joins your fleet under your flag! It follows your ship and fights your enemies until you dock.", "good")
	else
		return false
	end
	Net.FX("Miss", { pos = at + Vector3.new(0, 5, 0), text = text, color = Color3.fromRGB(255, 230, 140) }, at, 400)
	return true
end
Ship.YieldChoice = yieldChoice

-- R6 L5 (0.1.298, docs/Plan-LivingWorld.md): an NPC ship helps a player its faction likes (RepTier >= Aid.Tier):
-- the ship attacking that player's ship (aiming at it, or hit it within Aid.Recent) becomes its target, if the two
-- are enemies (hostile()). Returns the attacker + the player's ship, or nil. Also used by CoastBatteryService.
function Ship.AidTarget(helper, pos, now, range, faction)
	local A = LivingWorld.Aid
	faction = faction or (helper and helper.npc and helper.npc.faction)
	if not faction then
		return nil
	end
	local best, bestD, victimOf = nil, math.huge, nil
	for _, victim in pairs(ships) do
		local owner = victim.owner
		if owner and owner.Parent and not victim.sinking and not victim.test and victim.root
			and (owner:GetAttribute("RepTier_" .. faction) or 0) >= A.Tier then
			local vd = flat(victim.root.Position, pos)
			if vd <= (range or A.ShipRange) then
				for _, foe in pairs(ships) do
					if foe ~= victim and foe ~= helper and not foe.sinking and foe.root then
						local attacking = foe.target == victim
							or (victim.hitBy == foe and now - (victim.hitByAt or -1e9) <= A.Recent)
						if attacking and (helper == nil or hostile(helper, foe)) then
							local d = flat(foe.root.Position, pos)
							if d < bestD then
								best, bestD, victimOf = foe, d, victim
							end
						end
					end
				end
			end
		end
	end
	return best, victimOf
end

local function npcThink(ship, now)
	local def = ship.npc
	local pos = ship.root.Position
	-- Ships v3 N4: a ship that is sailing off, has struck its colours, or follows a captain thinks differently
	if ship.leaving then
		leaveThink(ship, now)
		return
	end
	if ship.yielded then
		yieldThink(ship, now)
		return
	end
	if ship.consortOf and not consortCheck(ship, now) then
		return
	end
	if ship.turnedOn and now > (ship.turnedUntil or 0) then -- N7: the turncoats sail off with their prize
		ship.turnedOn = nil
		sailOff(ship, 0)
		return
	end
	local rig0 = ship.sec and ship.sec.Rig
	if not ship.event and not ship.consortOf and not ship.yieldDone and ship.maxHp
		and ((rig0 and rig0.max > 0 and rig0.hp <= 0) or ship.hp < ship.maxHp * NPCShips.Yield.HullBelow) then
		strikeColours(ship, now)
		return
	end
	-- v0.25.42 (owner): no helmsman = no sailing; boarded = gunners and helmsman leave their posts to fight
	local helmUp, gunners = true, 0
	for _, c in ipairs(ship.crew or {}) do
		if c.role == "helm" then
			helmUp = not c.mob.dead
		elseif not c.mob.dead then
			gunners += 1
		end
	end
	local manned = not ship.crew or (gunners > 0 and not ship.boarded)
	if def.passive then
		ship.target = nil -- merchants: no guns, they just keep sailing
	end
	-- Acquire target
	if ship.target and (ship.target.sinking or not ships[ship.target.id] or flat(ship.target.root.Position, pos) > (ship.aidFor and LivingWorld.Aid.Chase or 520)) then
		ship.target = nil
	end
	if not ship.target then
		ship.aidFor = nil
	end
	-- R6 L5 (0.1.298): a ship of a faction that likes a player under fire nearby turns on the attacker first
	if not def.passive and not ship.consortOf and not ship.aidFor then
		local foe, victim = Ship.AidTarget(ship, pos, now)
		if foe then
			ship.target, ship.aidFor = foe, victim
			local who = victim.owner
			ship.aidTold = ship.aidTold or {}
			if who and now - (ship.aidTold[who] or -1e9) >= LivingWorld.Aid.AnnounceEvery then
				ship.aidTold[who] = now
				local lines = LivingWorld.Aid.Lines[def.faction] or LivingWorld.Aid.Lines.Marine
				toast(who, "⚓ " .. (def.name or "A ship") .. ": " .. lines[math.random(#lines)], "good", "aid")
				pcall(function()
					R.ShipLifeService.Shout(ship, lines[math.random(#lines)])
				end)
			end
		end
	end
	if not ship.target and not def.passive and not ship.consortOf then
		local best, bestD = nil, math.huge
		for _, s in pairs(ships) do
			if s ~= ship and not s.sinking and (s.owner or s.npc) and hostile(ship, s) then
				local d = flat(s.root.Position, pos)
				-- 0.1.397: a hunted captain (Relic Seeker vs the Marines, Services/HuntService) is spotted from farther
				local range = 340
				if s.owner and R.HuntService then
					local okH, m = pcall(R.HuntService.ShipMult, s.owner, def.faction)
					range = 340 * (okH and m or 1)
				end
				if d < range and d < bestD then
					best, bestD = s, d
				end
			end
		end
		ship.target = best
	end
	-- 0.1.397: a hunted captain gets (and keeps) the SPOTTED warning while this ship is on them
	if ship.target and ship.target.owner and R.HuntService and flat(ship.target.root.Position, pos) < 520
		and R.HuntService.HuntedBy(ship.target.owner, def.faction) then
		pcall(R.HuntService.Spot, ship.target.owner, def.name or "A Marine ship")
	end
	local desired
	local throttle = 0.55
	if ship.target then
		local tp = ship.target.root.Position
		local to = Vector3.new(tp.X - pos.X, 0, tp.Z - pos.Z)
		local d = to.Magnitude
		if d > 210 then
			desired = to.Unit
			throttle = 1
		elseif d < 100 then
			desired = -to.Unit
			throttle = 1
		else
			-- Turn broadside to fire
			local perp = Vector3.new(-to.Z, 0, to.X).Unit
			local fwd = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
			desired = fwd:Dot(perp) >= 0 and perp or -perp
			throttle = 0.7
		end
		if manned and d < 270 and now - ship.lastVolley >= def.reload then
			ship.lastVolley = now
			local tv = ship.target.root.AssemblyLinearVelocity
			local flight = d / cfg.CannonballSpeed + 0.25
			local aim = tp + Vector3.new(tv.X, 0, tv.Z) * flight * 0.85
			volley(ship, aim, math.max(1, math.ceil(def.cannons / 2)), 1, nil, 34 - def.tier * 6, def.damage)
		end
	elseif ship.consortOf then
		desired, throttle = consortFollow(ship, pos)
	else
		if not ship.waypoint or flat(ship.waypoint, pos) < 60 then
			if ship.anchor then -- Sea Event ships stay around their spot
				local a = math.random() * math.pi * 2
				local r = math.random() * (ship.leash or 200)
				ship.waypoint = ship.anchor + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			else
				ship.waypoint = segmentPoint(ship.segment or SeaZones.Segment(pos))
			end
		end
		desired = Vector3.new(ship.waypoint.X - pos.X, 0, ship.waypoint.Z - pos.Z).Unit
	end
	-- Ships v3 N4: nobody to chase = keep off the storms; a long leg into the wind = beat up it on a zigzag
	if not ship.target then
		desired = stormAway(pos, desired)
	end
	local leg = ship.target and flat(ship.target.root.Position, pos) or (ship.waypoint and flat(ship.waypoint, pos) or 0)
	if (not ship.target or throttle >= 1) and leg > NPCShips.Sail.TackFrom then
		desired = tack(ship, pos, desired, now)
	elseif ship.tackSide then
		ship.tackSide = nil
		ship.model:SetAttribute("Tacking", nil)
	end
	-- Avoid the Doldrums, the walls and islands
	if pos.Z > WorldShape.BeltN - 260 then
		desired = (desired + Vector3.new(0, 0, -2)).Unit
	end
	if WorldShape.WallDist(pos.X, pos.Z) < 300 then
		local cx, cz = WorldShape.ClampSea1(pos.X, pos.Z, 700)
		desired = (desired + Vector3.new(cx - pos.X, 0, cz - pos.Z).Unit * 2).Unit
	end
	local island, idist = SeaZones.NearestIsland(pos)
	if island and idist < island.radius + 90 then
		local away = Vector3.new(pos.X - island.x, 0, pos.Z - (island.z or 0)).Unit
		desired = (desired + away * 2).Unit
	end
	local desiredYaw = math.atan2(-desired.X, -desired.Z)
	ship.steer = math.clamp(-wrapAngle(desiredYaw - ship.yaw) * 2, -1, 1)
	ship.throttle = throttle
	if not helmUp or ship.boarded then
		ship.steer, ship.throttle = 0, 0
	end
end

-- ===== NPC crew on deck (v0.25.42, owner) =====
-- Crew are static monsters (MonsterService does not move them): here they walk the deck toward whoever they fight
-- (mob.target, set by MS.Provoke when hit), swing when in reach, and walk back to their posts when nobody is left.
local CREW_SPEED = 9
local function crewStep(ship, dt, now)
	if ship.yielded then
		return -- Ships v3 N4: hands up, nobody fights
	end
	local root = ship.root
	local fight
	for _, c in ipairs(ship.crew) do
		local mob = c.mob
		local pl = mob.target
		local proot = pl and R.PlayerService.Root(pl)
		local hum = pl and R.PlayerService.Humanoid(pl)
		if pl and (not proot or not hum or hum.Health <= 0 or flat(proot.Position, root.Position) > ship.radius + 40) then
			mob.target, pl, proot = nil, nil, nil
		end
		if pl and not mob.dead then
			fight = fight or pl
		end
	end
	local caller = ship.provoker or fight
	ship.provoker = nil
	ship.boarded = caller ~= nil or ship.boarders ~= nil -- CR2: a boarding party on deck counts too
	for _, c in ipairs(ship.crew) do
		local mob = c.mob
		if not mob.dead and c.weld.Parent then
			if caller and not mob.target then
				R.MonsterService.Provoke(mob, caller) -- one is hit, they all come
			end
			local pl = mob.target
			local proot = pl and R.PlayerService.Root(pl)
			local here = c.at.Position
			local goal, faceTo = c.home.Position, nil
			-- CR2: a boarding party on deck comes first (unless the player they fight stands on this deck too)
			local onDeck = proot and flat(proot.Position, root.Position) <= (ship.radius or 20) and math.abs(proot.Position.Y - root.Position.Y) < 16
			local bd = not onDeck and ship.boarders and Ship.NearestBoarder(ship, here)
			if bd then
				local bl = bd.at.Position
				local to = Vector3.new(bl.X - here.X, 0, bl.Z - here.Z)
				local reach = (mob.def.attackRange or 5) * 0.7
				local nextPos = here
				if to.Magnitude > reach then
					nextPos = here + to.Unit * math.min(to.Magnitude - reach * 0.5, CREW_SPEED * dt)
				end
				local cf = to.Magnitude > 0.3 and CFrame.lookAt(nextPos, Vector3.new(bl.X, nextPos.Y, bl.Z)) or (c.at.Rotation + nextPos)
				c.at = cf
				c.weld.C0 = cf
				if to.Magnitude <= (mob.def.attackRange or 5) + 1 and now - (mob.lastAttack or 0) >= mob.def.attackSpeed then
					mob.lastAttack = now
					local wto = root.CFrame:PointToWorldSpace(bl)
					Net.FX("MobAttack", { model = mob.model, to = wto, ranged = false, from = mob.root.Position }, mob.root.Position, 200)
					task.delay(0.3, function()
						if not mob.dead and bd.fig.Parent then
							bd.cb.hurt(bd, mob)
						end
					end)
				end
				continue
			end
			if proot then
				local l = root.CFrame:PointToObjectSpace(proot.Position)
				local hx, hz = math.max(1, ship.width / 2 - 1.5), math.max(1, ship.length / 2 - 1.5)
				goal = Vector3.new(math.clamp(l.X, -hx, hx), here.Y, math.clamp(l.Z, -hz, hz))
				faceTo = Vector3.new(l.X, here.Y, l.Z)
			end
			local to = Vector3.new(goal.X - here.X, 0, goal.Z - here.Z)
			local stopAt = proot and mob.def.attackRange * 0.7 or 0.05
			local nextPos = here
			if to.Magnitude > stopAt then
				nextPos = here + to.Unit * math.min(to.Magnitude - stopAt * 0.5, CREW_SPEED * dt)
				faceTo = faceTo or (here + to)
			end
			local cf
			if faceTo and (faceTo - nextPos).Magnitude > 0.3 then
				cf = CFrame.lookAt(nextPos, Vector3.new(faceTo.X, nextPos.Y, faceTo.Z))
			elseif not proot and to.Magnitude <= 0.05 then
				cf = c.home -- back at the post: original facing
			else
				cf = c.at.Rotation + nextPos
			end
			c.at = cf
			c.weld.C0 = cf
			if proot and Reach.Gap(proot.Position, mob.model) <= mob.def.attackRange + 1 and now - mob.lastAttack >= mob.def.attackSpeed then
				mob.lastAttack = now
				Net.FX("MobAttack", { model = mob.model, to = proot.Position, ranged = false, from = mob.root.Position }, mob.root.Position, 200)
				task.delay(0.3, function()
					if not mob.dead and mob.target == pl then
						R.CombatService.MonsterHit(mob, pl, 1)
					end
				end)
			end
		end
	end
end

-- ===== the Doldrums =====
-- Sea Beasts v2 (owner, 7 Dec 2026): no more "a placeholder Leviathan every 4 s". After SeaBeasts.Encounter.Delay s
-- in the Doldrums ONE real sea beast boss rises for the ship (Services/SeaBeastService, roster + random look), with a
-- cooldown after it is killed or dives away.
local function calmBeltTick(ship)
	if ship.zone == "CalmBelt" then
		ship.calmTime += 1
		ship.outCalmTime = 0
		if ship.owner then
			toast(ship.owner, SN.Text("⚠️ You entered the Doldrums! No wind, and sea beasts hunt here!"), "bad", "calm")
		end
	else
		ship.calmTime = 0
	end
	local ok, err = pcall(R.SeaBeastService.CalmTick, ship)
	if not ok then
		warn("[ShipService] sea beasts:", err)
	end
end

-- ===== physics step =====
-- 0.1.32: ShipHazard rocks (WorldBuilder Backflow Peak), read once the world is built: { pos, r }
local hazards
local function hazardList()
	if not hazards then
		local list = {}
		for _, p in ipairs(CollectionService:GetTagged("ShipHazard")) do
			if p:IsA("BasePart") then
				table.insert(list, { pos = p.Position, r = p:GetAttribute("Radius") or p.Size.X / 2 })
			end
		end
		if #list == 0 then
			return list -- the world may not be built yet: look again next step
		end
		hazards = list
	end
	return hazards
end

-- 0.1.336 (owner: "ships coming in to dock slow down scraping the sand instead of running up onto the island"):
-- every voxel island stands on a sand ramp (VoxelTerrain ramp). Rays from just above the sea straight down onto the
-- islands' voxel ground (World.<Island>.Terrain.Ground) measure the water under the keel at the bow, the middle and
-- the stern. Only that ground counts: docks, piles, moored boats and the deep sea floor never do.
local SHALLOW = cfg.Shallow or {}
local shallowParams = RaycastParams.new()
shallowParams.FilterType = Enum.RaycastFilterType.Include
local shallowWorld, shallowList, shallowAt = nil, nil, -math.huge
local function shallowReady()
	local world = workspace:FindFirstChild("World")
	local now = os.clock()
	-- the map may still be building (or rebuilt): look again every 20 s until every island's ground is in
	if world ~= shallowWorld or not shallowList or now - shallowAt > 20 then
		local list = {}
		if world then
			for _, isl in ipairs(world:GetChildren()) do
				local t = isl:FindFirstChild("Terrain")
				local g = t and t:GetAttribute("VoxelTerrain") and t:FindFirstChild("Ground")
				if g then
					table.insert(list, g)
				end
			end
		end
		shallowWorld, shallowList, shallowAt = world, list, now
		shallowParams.FilterDescendantsInstances = list
	end
	return #shallowList > 0
end
-- top of the island ground under (x, z), nil = deep water (no island ground below)
local function seabedY(x, z)
	local hit = workspace:Raycast(Vector3.new(x, GameConfig.SeaLevel + 6, z), Vector3.new(0, -70, 0), shallowParams)
	return hit and hit.Position.Y or nil
end
-- refreshes ship.shoal = { bow, mid, stern = clearance (studs of water under the keel, math.huge = deep), k = 0 deep
-- .. 1 aground (the shallowest end), at = where the hull drags } every SHALLOW.Every s
local function shoalProbe(ship, pos, fwd, now)
	if ship.shoal and now - ship.shoal.t < (SHALLOW.Every or 0.1) then
		return ship.shoal
	end
	if not ship.keelOff then
		-- keel = the bottom of the ship's box below the root (measured once, on an upright hull)
		local ok, cf, size = pcall(function()
			return ship.model:GetBoundingBox()
		end)
		ship.keelOff = ok and math.max(0, pos.Y - (cf.Position.Y - size.Y / 2)) or 4
	end
	local s = ship.shoal or {}
	s.t = now
	if not shallowReady() then
		s.bow, s.mid, s.stern, s.k = math.huge, math.huge, math.huge, 0
		ship.shoal = s
		return s
	end
	local keelY = pos.Y - ship.keelOff
	local half = (ship.root.Size.Z / 2) * 0.85
	local function clear(p)
		local y = seabedY(p.X, p.Z)
		return y and keelY - y or math.huge
	end
	local bowP, sternP = pos + fwd * half, pos - fwd * half
	s.bow, s.mid, s.stern = clear(bowP), clear(pos), clear(sternP)
	local start, stop = SHALLOW.Start or 9, SHALLOW.Stop or 1.2
	local function kOf(c)
		return 1 - math.clamp((c - stop) / math.max(start - stop, 0.1), 0, 1)
	end
	local kb, km, ks = kOf(s.bow), kOf(s.mid), kOf(s.stern)
	s.k = math.max(kb, km, ks)
	s.at = (kb >= km and kb >= ks) and bowP or ((ks >= km) and sternP or pos)
	ship.shoal = s
	return s
end

-- ===== CR2 Helmsman (docs/Plan-CrewOrders.md sec 4) =====
-- A sailor posted at the helm (RecruitService sets ship.helmsman) takes the wheel while the captain is aboard but
-- not at it: ship.helmOrder = { mode = course | island | point | circle | stop, dir, pos, island, target }.
-- Same steering as NPC ships (steer = heading error x Gain), and the same care: off islands, the wall, the
-- Doldrums and rocks. Arriving = heave to (throttle 0) and tell the captain.
local HELM = Recruits.Helm
local function helmTarget(o)
	local t = o.target
	if type(t) == "table" and t.root then -- a ship
		if t.sinking or not ships[t.id] or t.yielded then
			return nil
		end
		return t.root.Position
	elseif type(t) == "table" and t.model then -- a monster (sea beast)
		if t.dead or not t.root then
			return nil
		end
		return t.root.Position
	end
	return nil
end

local function helmFindFoe(ship, pos)
	local best, bestD = nil, HELM.OrbitFind
	for _, s in pairs(ships) do
		if s ~= ship and s.npc and not s.sinking and not s.yielded and s.root and hostile(ship, s) then
			local d = flat(s.root.Position, pos)
			if d < bestD then
				best, bestD = s, d
			end
		end
	end
	if best then
		return best
	end
	for _, m in ipairs(R.MonsterService.InRadius(pos, HELM.OrbitFind)) do
		if m.root and not m.dead and (m.sea or m.seaBeast) then
			return m
		end
	end
	return nil
end

local function helmThink(ship, now)
	local o = ship.helmOrder
	local pos = ship.root.Position
	local fwd = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
	local desired, throttle = nil, ship.throttle or 0
	local function arrived(text)
		o.mode = "stop"
		toast(ship.owner, "🧭 " .. (ship.helmsman and ship.helmsman.name or "Helmsman") .. ": " .. text, "good", "helm")
	end
	if o.mode == "stop" then
		ship.steer, ship.throttle = 0, 0
		return
	elseif o.mode == "course" then
		desired = o.dir or fwd
	elseif o.mode == "island" or o.mode == "point" then
		local goal = o.pos
		local isl = o.island and Islands.ById[o.island]
		if isl then
			goal = Vector3.new(isl.x, 0, isl.z or 0)
		end
		if not goal then
			o.mode = "course"
			return helmThink(ship, now)
		end
		local d = flat(goal, pos)
		local stop = isl and (isl.radius or 200) + HELM.IslandStop or HELM.Arrive
		if d <= stop then
			arrived(isl and ("We're off " .. isl.name .. ", captain. Heaving to.") or "We're there, captain. Heaving to.")
			ship.steer, ship.throttle = 0, 0
			return
		end
		desired = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z).Unit
		throttle = math.max(HELM.Throttle, math.min(1, throttle))
	elseif o.mode == "circle" then
		local tp = helmTarget(o)
		if not tp then
			o.target = helmFindFoe(ship, pos)
			tp = helmTarget(o)
		end
		if not tp then
			o.mode, o.dir = "course", fwd
			toast(ship.owner, "🧭 Helmsman: nothing left to circle. Holding course.", "info", "helm")
			return helmThink(ship, now)
		end
		local to = Vector3.new(tp.X - pos.X, 0, tp.Z - pos.Z)
		local d = to.Magnitude
		if d < 1 then
			desired = fwd
		elseif d > HELM.Orbit + 70 then
			desired, throttle = to.Unit, 1
		elseif d < HELM.Orbit - 60 then
			desired, throttle = -to.Unit, 1
		else
			local perp = Vector3.new(-to.Z, 0, to.X).Unit
			desired = fwd:Dot(perp) >= 0 and perp or -perp
			-- pull back onto the circle
			desired = (desired + to.Unit * ((d - HELM.Orbit) / HELM.Orbit)).Unit
			throttle = HELM.OrbitThrottle
		end
	end
	desired = desired or fwd
	-- keep off the Doldrums, the wall, islands and rocks (like NPC ships)
	if pos.Z > WorldShape.BeltN - 260 then
		desired = (desired + Vector3.new(0, 0, -2)).Unit
	end
	if WorldShape.WallDist(pos.X, pos.Z) < HELM.WallPad then
		local cx, cz = WorldShape.ClampSea1(pos.X, pos.Z, 700)
		desired = (desired + Vector3.new(cx - pos.X, 0, cz - pos.Z).Unit * 2).Unit
	end
	local island, idist = SeaZones.NearestIsland(pos)
	if island and idist < island.radius + HELM.IslandPad then
		local away = Vector3.new(pos.X - island.x, 0, pos.Z - (island.z or 0)).Unit
		desired = (desired + away * 2).Unit
	end
	for _, h in ipairs(hazardList()) do
		local d = flat(h.pos, pos)
		if d < h.r + HELM.HazardPad + (ship.radius or 20) then
			desired = (desired + Vector3.new(pos.X - h.pos.X, 0, pos.Z - h.pos.Z).Unit * 2).Unit
		end
	end
	local desiredYaw = math.atan2(-desired.X, -desired.Z)
	ship.steer = math.clamp(-wrapAngle(desiredYaw - ship.yaw) * HELM.Gain, -1, 1)
	ship.throttle = throttle
end

-- HelmOrder request (Sailors window / wheel): validates and sets ship.helmOrder; returns ok, text
function Ship.HelmOrder(player, data)
	local ship = Ship.GetShipOf(player)
	if not ship or ship.sinking or not ship.root then
		return false, "You have no ship at sea"
	end
	if not ship.helmsman then
		return false, "Nobody is posted at the helm (Sailors window: POST -> HELMSMAN)"
	end
	if type(data) ~= "table" or type(data.mode) ~= "string" or not HELM.Modes[data.mode] then
		return false
	end
	local pos = ship.root.Position
	local o = { mode = data.mode }
	local who = ship.helmsman.name
	if data.mode == "course" then
		o.dir = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
		ship.helmOrder = o
		return true, who .. ": holding this course"
	elseif data.mode == "stop" then
		ship.helmOrder = o
		return true, who .. ": heaving to"
	elseif data.mode == "island" then
		local isl = type(data.island) == "string" and Islands.ById[data.island]
		local p = R.DataService.Get(player)
		if not isl or not (p and p.unlocked and p.unlocked[isl.id]) then
			return false, "Pick an island you have been to"
		end
		o.island = isl.id
		ship.helmOrder = o
		return true, who .. ": setting course for " .. isl.name
	elseif data.mode == "point" then
		local at = data.pos
		if typeof(at) ~= "Vector3" or at.X ~= at.X or at.Z ~= at.Z or flat(at, pos) > HELM.PointRange then
			return false, "Point at the sea closer than " .. HELM.PointRange .. " studs"
		end
		o.pos = Vector3.new(at.X, 0, at.Z)
		ship.helmOrder = o
		return true, who .. ": steering there"
	elseif data.mode == "circle" then
		local tgt
		if typeof(data.target) == "Instance" then
			for _, s in pairs(ships) do
				if s ~= ship and s.model and (data.target == s.model or data.target:IsDescendantOf(s.model)) then
					tgt = s
				end
			end
			if not tgt then
				local m = R.MonsterService.FromInstance(data.target)
				tgt = m and not m.dead and m.root and m or nil
			end
		end
		tgt = tgt or helmFindFoe(ship, pos)
		if not tgt or flat(tgt.root.Position, pos) > HELM.OrbitFind * 1.5 then
			return false, "Nothing to circle nearby"
		end
		o.target = tgt
		ship.helmOrder = o
		return true, who .. ": bringing her round, guns to bear"
	end
	return false
end

-- what the Sailors window shows about the helm
function Ship.HelmInfo(player)
	local ship = Ship.GetShipOf(player)
	if not ship or not ship.helmsman then
		return nil
	end
	local o = ship.helmOrder or { mode = "course" }
	local text = HELM.Modes[o.mode] or ""
	if o.mode == "island" and Islands.ById[o.island] then
		text ..= " " .. Islands.ById[o.island].name
	elseif o.mode == "circle" and type(o.target) == "table" then
		text ..= " " .. (o.target.npc and shipName(o.target) or (o.target.def and o.target.def.name) or "the target")
	end
	return { name = ship.helmsman.name, mode = o.mode, text = text }
end

-- ===== CR2 Lookout =====
-- contacts within `range` of the ship: hostile NPC ships, sea beasts / sea monsters, storms (whirlpools too).
-- { key, kind = ship | beast | storm, pos, part (to mark), name }
function Ship.LookoutScan(ship, range)
	local out = {}
	if not Ship.Alive(ship) then
		return out
	end
	local pos = ship.root.Position
	for _, s in pairs(ships) do
		if s ~= ship and s.npc and not s.sinking and not s.yielded and s.root and hostile(ship, s) and flat(s.root.Position, pos) <= range then
			table.insert(out, { key = "s" .. tostring(s.id), kind = "ship", pos = s.root.Position, part = s.root, name = shipName(s) })
		end
	end
	for _, m in ipairs(R.MonsterService.InRadius(pos, range)) do
		if m.root and not m.dead and (m.sea or m.seaBeast) then
			table.insert(out, { key = "m" .. tostring(m.uid or m.root), kind = "beast", pos = m.root.Position, part = m.root,
				name = m.def and m.def.name or "Sea beast" })
		end
	end
	for _, w in ipairs(weatherList) do
		local at = Vector3.new(w.x, pos.Y, w.z)
		if flat(at, pos) - (w.r or 0) <= range then
			table.insert(out, { key = "w" .. tostring(w.id), kind = "storm", pos = at, name = w.kind == "W" and "Whirlpool" or "Storm", r = w.r })
		end
	end
	return out
end

-- ===== CR2 Boarding Party =====
-- The captain's boarders jump onto a hostile NPC ship alongside: figures welded to HER root (like her own crew),
-- walked over her deck here (boardStep). Her crew turn on them (crewStep), damage goes through the callbacks
-- RecruitService gives (`cb.strike(b, mob)`, `cb.hurt(b, dmg)`, `cb.down(b)` -> true when knocked out).
-- All her crew down = she strikes her colours (ROB / RELEASE / RECRUIT as usual).
function Ship.BoardTarget(player)
	local ship = Ship.GetShipOf(player)
	if not Ship.Alive(ship) then
		return nil, "You have no ship at sea"
	end
	local pos = ship.root.Position
	local best, bestGap
	for _, s in pairs(ships) do
		if s ~= ship and s.npc and not s.sinking and not s.yielded and s.root and s.crew and hostile(ship, s) then
			local gap = flat(s.root.Position, pos) - (s.radius or 20) - (ship.radius or 20)
			if gap <= Recruits.Boarding.Reach and (not best or gap < bestGap) then
				best, bestGap = s, gap
			end
		end
	end
	if not best then
		return nil, "Bring your hull alongside an enemy ship first"
	end
	return best
end

function Ship.BoardersOn(enemy, owner, list, cb)
	local root = enemy and enemy.root
	if not root or enemy.sinking or not enemy.model.Parent then
		return {}
	end
	local mine = Ship.GetShipOf(owner)
	local from = mine and mine.root and mine.root.Position or root.Position
	local l = root.CFrame:PointToObjectSpace(from)
	local hx, hz = math.max(1, enemy.width / 2 - 1.5), math.max(1, enemy.length / 2 - 1.5)
	local out = {}
	enemy.boarders = enemy.boarders or {}
	for i, r in ipairs(list) do
		local fig = VoxelChar.Preview(Recruits.Look(r), r.race, r.variant, nil, { lite = true })
		fig.Name = "Boarder"
		fig:SetAttribute("BoarderOf", owner.UserId)
		local spot = Vector3.new(math.clamp(l.X, -hx, hx), 0, math.clamp(l.Z + (i - (#list + 1) / 2) * 2.4, -hz, hz))
		local world = root.CFrame:PointToWorldSpace(spot)
		local base = Vector3.new(world.X, deckAt(enemy, world), world.Z)
		local face = (root.Position - base) * Vector3.new(1, 0, 1)
		fig:PivotTo(CFrame.lookAt(base, base + (face.Magnitude > 0.01 and face.Unit or Vector3.zAxis)))
		local main = fig.PrimaryPart
		for _, d in ipairs(fig:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.Massless = false, false, false, false, true
				if d ~= main then
					local w = Instance.new("WeldConstraint")
					w.Part0, w.Part1, w.Parent = main, d, d
				end
			end
		end
		local weld = Instance.new("Weld")
		weld.Name = "DeckWeld"
		weld.Part0 = root
		weld.Part1 = main
		weld.C0 = root.CFrame:ToObjectSpace(main.CFrame)
		weld.Parent = main
		fig.Parent = enemy.model
		Net.FX("Splash", { pos = base, radius = 3 }, base, 300)
		local b = { fig = fig, weld = weld, at = weld.C0, r = r, seed = r.seed, owner = owner, cb = cb, nextHit = 0, ship = enemy }
		table.insert(enemy.boarders, b)
		table.insert(out, b)
	end
	enemy.boarded = true
	return out
end

function Ship.BoardersOff(enemy, owner, seed)
	if not (enemy and enemy.boarders) then
		return
	end
	for i = #enemy.boarders, 1, -1 do
		local b = enemy.boarders[i]
		if b.owner == owner and (seed == nil or b.seed == seed) then
			if b.fig.Parent then
				b.fig:Destroy()
			end
			table.remove(enemy.boarders, i)
		end
	end
	if #enemy.boarders == 0 then
		enemy.boarders = nil
	end
end

-- the boarders took her: she strikes her colours (ROB / RELEASE / RECRUIT prompt by her helm)
function Ship.StrikeColours(ship)
	if ship and ship.npc and not ship.yielded and not ship.yieldDone and not ship.sinking and ship.root then
		strikeColours(ship, os.clock())
		return true
	end
	return false
end

-- her crew still standing (boarders win when none are)
function Ship.CrewLeft(ship)
	local n = 0
	for _, c in ipairs(ship and ship.crew or {}) do
		n += (c.mob and not c.mob.dead) and 1 or 0
	end
	return n
end

function Ship.NearestBoarder(ship, here)
	local best, bestD
	for _, b in ipairs(ship.boarders or {}) do
		if b.fig.Parent and not b.cb.down(b) then
			local d = (b.at.Position - here) * Vector3.new(1, 0, 1)
			if not best or d.Magnitude < bestD then
				best, bestD = b, d.Magnitude
			end
		end
	end
	return best, bestD
end

local function boardStep(ship, dt, now)
	local B = Recruits.Boarding
	local root = ship.root
	for _, b in ipairs(ship.boarders) do
		if b.fig.Parent and not b.cb.down(b) then
			local here = b.at.Position
			local foe, foeAt
			local bestD = math.huge
			for _, c in ipairs(ship.crew or {}) do
				if c.mob and not c.mob.dead then
					local d = ((c.at.Position - here) * Vector3.new(1, 0, 1)).Magnitude
					if d < bestD then
						foe, foeAt, bestD = c.mob, c.at.Position, d
					end
				end
			end
			if foe then
				local to = Vector3.new(foeAt.X - here.X, 0, foeAt.Z - here.Z)
				local nextPos = here
				if to.Magnitude > B.Strike * 0.7 then
					nextPos = here + to.Unit * math.min(to.Magnitude - B.Strike * 0.5, B.Walk * dt)
				end
				local cf = (to.Magnitude > 0.3) and CFrame.lookAt(nextPos, Vector3.new(foeAt.X, nextPos.Y, foeAt.Z)) or (b.at.Rotation + nextPos)
				b.at = cf
				b.weld.C0 = cf
				if to.Magnitude <= B.Strike + 1 and now >= b.nextHit then
					b.nextHit = now + Recruits.Boarding.Every
					local wpos = root.CFrame:PointToWorldSpace(nextPos)
					Net.FX("CrewShot", { from = wpos + Vector3.new(0, 3, 0), to = foe.root and foe.root.Position or wpos }, wpos, 200)
					b.cb.strike(b, foe)
				end
			end
		end
	end
end

-- 0.1.340 (owner: lag while sailing): NPC ships far from every player were simulated every frame (7 hulls,
-- 500-2300 welded parts each, 1.8-4.4k studs away: most of the server's broadphase). Past ShipSleep studs from every
-- player character an NPC ship anchors its root and skips stepShip / npcThink / setAttrs; within ShipWake it sails on.
-- A ship that is sinking, being boarded or has a target never sleeps.
local DORM = GameConfig.MobAI.Dormant
local dormSpots = {}
local function npcDormancy()
	table.clear(dormSpots)
	for _, pl in ipairs(Players:GetPlayers()) do
		local pr = pl.Character and pl.Character.PrimaryPart
		if pr then
			table.insert(dormSpots, pr.Position)
		end
	end
	local wake2, sleep2 = DORM.ShipWake * DORM.ShipWake, DORM.ShipSleep * DORM.ShipSleep
	for _, ship in pairs(ships) do
		local root = ship.root
		if ship.npc and root and root.Parent and not ship.sinking then
			local p, best = root.Position, math.huge
			for _, s in ipairs(dormSpots) do
				local d = p - s
				best = math.min(best, d.X * d.X + d.Z * d.Z)
			end
			if ship.dormant then
				if best < wake2 then
					ship.dormant = false
					root.Anchored = false
					pcall(function()
						root:SetNetworkOwner(nil)
					end)
				end
			elseif best > sleep2 and not ship.boarders and not ship.target then
				ship.dormant = true
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				root.Anchored = true
			end
		end
	end
end

local function stepShip(ship, dt, now)
	local pos = ship.root.Position
	local zone, wind = SeaZones.Get(pos)
	wind = ship.testWind or wind -- v0.25.155 (#21): the test sail's wind slider
	ship.zone, ship.wind = zone, wind
	local buff = 0
	for id, b in pairs(ship.buffs) do
		if b.expires > now then
			buff += b.value
		else
			ship.buffs[id] = nil
		end
	end
	local maxSpeed
	local bow = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
	-- Mastery v2 M6: a storm blows harder but in gusts; whirlpool pull is added to the velocity below (Ships v3 N4: NPC
	-- ships as well)
	local sk, storm, wk, wh = 0, nil, 0, nil
	if not ship.test then
		sk, storm, wk, wh = Weather.At(pos.X, pos.Z, weatherList)
	end
	ship.stormK, ship.storm, ship.whirlK, ship.whirl = sk, storm, wk, wh
	if ship.owner and not ship.npc then -- N6: a crew that sailed through a storm (Horizon likes it)
		if sk > 0.3 then
			ship.inStorm = true
		elseif sk <= 0 and ship.inStorm then
			ship.inStorm = nil
			if not ship.sinking then
				task.defer(R.RecruitService.Ideal, ship.owner, "Storm")
			end
		end
	end
	if sk > 0 then
		wind *= 1 + ((Weather.Storm.WindK - 1) + 0.3 * math.sin(now * 1.7 + (ship.id or 0))) * sk
	end
	if ship.npc then
		-- Ships v3 N4: NPC sails draw by the angle to the wind too, and luff when pointed into it (NPCShips.Sail.NoGo):
		-- npcThink tacks instead
		local ncos = Wind.Cos(bow, pos.X, pos.Z, workspace:GetServerTimeNow())
		local nk = Wind.SailK(ncos, 0)
		if ncos < NPCShips.Sail.NoGo then
			nk *= NPCShips.Sail.NoGoK
		end
		ship.windCos, ship.sailK = ncos, nk
		maxSpeed = ship.npc.speed * math.max(wind, 0.2) * nk * ShipDamage.SailK(ship.sec and ship.sec.Rig and ship.sec.Rig.hp / ship.sec.Rig.max)
	else
		-- Mastery v2 M5: the sails draw by the angle to the wind (Shared/Modules/Wind); Wind Reader (Navigator Lv 10)
		-- adds more when running with it. The helmsman's perk counts (the owner steers).
		local cos = Wind.Cos(bow, pos.X, pos.Z, workspace:GetServerTimeNow())
		local d = ship.owner and R.PlayerService.Derived(ship.owner)
		ship.windCos = cos
		ship.sailK = Wind.SailK(cos, d and d.windReader or 0)
		-- Ships v3 N2: torn rigging cuts the sails' drive (never the oars)
		local rigK = ShipDamage.SailK(ship.sec and ship.sec.Rig and ship.sec.Rig.hp / ship.sec.Rig.max)
		maxSpeed = ShipStats.Speed(ship.stats, wind * ship.sailK * rigK, buff)
		-- sea currents (Shared/Modules/Currents): faster down a lane, slower against it
		local cdir, ck = Currents.At(pos.X, pos.Z)
		ship.curDir, ship.curK = cdir, ck
		ship.curAlong = cdir and ck * cdir:Dot(bow) or 0
		maxSpeed *= 1 + Currents.Boost * ship.curAlong
		maxSpeed *= ship.stationSpeed or 1 -- R3: a Navigator at their post
		-- Ships v3 N7: Ramming Speed (Rower combo) / a mutiny on deck (they cut the sheets: she drifts)
		if ship.ramUntil and now < ship.ramUntil then
			maxSpeed *= Recruits.Combos.Ramming.speed
			Ship.RamCheck(ship)
		end
		if ship.mutiny then
			maxSpeed = 0
		end
		-- 0.1.47 (owner): the captain leaving the helm lets go of the wheel only; the sails stay as they were
		local hum = R.PlayerService.Humanoid(ship.owner)
		if not ship.seat or not hum or ship.seat.Occupant ~= hum then
			-- CR2: a Helmsman at their post steers by the captain's helm order while the captain is aboard
			if ship.helmsman and Ship.IsAboard(ship.owner, ship) then
				ship.helmOrder = ship.helmOrder or { mode = "course", dir = bow }
				helmThink(ship, now)
			else
				ship.steer = 0
			end
		elseif ship.helmOrder then
			ship.helmOrder = nil -- the captain took the wheel back
		end
		if (ship.panicUntil or 0) > now then
			ship.steer = ship.panicSteer or 0 -- R6 L4: a panicking crew yanks the wheel
		end
	end
	if (ship.slowUntil or 0) > now then
		maxSpeed *= HARPOON_SLOW -- v0.25.155 (#29): a harpoon line drags on the hull
	end
	maxSpeed *= ShipDamage.HullK(ship.hp / math.max(1, ship.maxHp or 1)) -- Ships v3 N2: a battered hull drags
	maxSpeed *= SCALE -- R5: the ship and the sea are x WorldScale, so it covers them as fast as before
	ship.maxSpeed = maxSpeed
	local targetSpeed = ship.throttle >= 0 and ship.throttle * maxSpeed or ship.throttle * math.min(maxSpeed, 10 * SCALE)
	local accel = (targetSpeed > ship.speed and 9 or 14) * SCALE
	-- 0.1.339 (owner: "jump out while rowing and the boat slowly stops, nobody rows it"): a ship steered from an
	-- oar bench with that seat empty coasts down to a stop in ROW_COAST s (rate fixed when the rower leaves); the
	-- throttle is kept, so sitting back down rows on. Sailing ships keep their sails as before (0.1.47).
	local helmSeat = ship.seat
	if not ship.npc and helmSeat and not helmSeat.Occupant and ship.model and ship.model:GetAttribute("RowHelm") then
		ship.coastRate = ship.coastRate or math.max(math.abs(ship.speed), 2 * SCALE) / ROW_COAST
		targetSpeed = 0
		accel = ship.coastRate
	else
		ship.coastRate = nil
	end
	if ship.speed < targetSpeed then
		ship.speed = math.min(targetSpeed, ship.speed + accel * dt)
	else
		ship.speed = math.max(targetSpeed, ship.speed - accel * dt)
	end
	local turnRate = (ship.npc and 0.45 or ship.stats.turnRate) * ShipDamage.TurnK(ship.sec and ship.sec.Helm and ship.sec.Helm.hp / ship.sec.Helm.max)
	local ht = ship.hardTurn
	if ht and now < ht.untilT then
		-- Mastery v2 M6 Hard Turn (Navigator Lv 50): swing to the new heading fast, whatever the rudder says
		local diff = wrapAngle(ht.yaw - ship.yaw)
		ship.yaw += math.clamp(diff, -HARD_TURN_RATE * dt, HARD_TURN_RATE * dt)
	else
		ship.hardTurn = nil
		local grip
		if ship.npc then
			grip = math.clamp(0.35 + math.abs(ship.speed) / (40 * SCALE), 0.35, 1)
		else
			-- 0.1.296 (owner): the lower the sails, the easier she turns (GameConfig.Ship.ReefTurn); the rudder needs
			-- only a little way on (TurnGripSpeed), so taking in sail to turn is not undone by the speed it costs
			local sails = math.clamp(ship.throttle or 0, 0, 1)
			local mg = cfg.TurnMinGrip or 0.35
			grip = math.clamp(mg + (1 - mg) * math.abs(ship.speed) / ((cfg.TurnGripSpeed or 40) * SCALE), mg, 1)
			grip *= 1 + (cfg.ReefTurn or 0) * (1 - sails)
		end
		ship.yaw -= ship.steer * turnRate * dt * grip
	end
	-- 0.1.22 (owner: the bow should swing with the water going round, and the spin should fling you out): in a
	-- whirlpool the current turns the bow along the flow (round the eye, a little inward), half as hard while you
	-- steer; sailing WITH the spin gathers `sling` speed, which stays for a moment after you steer out
	-- 0.1.23: the water grips the hull (own speed x grip) and the sling is STORED while you ride the ring, then
	-- released as extra speed the moment the bow leaves the flow (steer out = off on the tangent)
	local wFlow = nil
	local grip = 1
	local wh0 = ship.whirl
	if not ship.npc and wh0 and (ship.whirlK or 0) > 0 and now >= (ship.whirlFree or 0) then
		local toC = Vector3.new(wh0.x - pos.X, 0, wh0.z - pos.Z)
		if toC.Magnitude > 1 then
			local u = toC.Unit
			wFlow = Vector3.new(-u.Z, 0, u.X)
			grip = 1 - Weather.Whirl.Grip * ship.whirlK
			if not (ht and now < ht.untilT) then
				-- a little inward outside the Orbit ring, a little outward inside it (so a ship under sail rides the ring)
				local bias = 0.35 * math.clamp((toC.Magnitude - Weather.Whirl.Orbit) / Weather.Whirl.Orbit, -1, 1)
				local flow = (wFlow + u * bias).Unit
				-- 0.1.23: the current turns the bow at least as fast as the ship goes round (speed / distance), so a
				-- ship under sail stays on the ring and gathers sling; steering lets go (SteerHold) = off on the tangent
				local need = (math.abs(ship.speed) * grip + Weather.Whirl.Swirl * (1 + Weather.Whirl.SwirlIn))
					/ math.max(toC.Magnitude, Weather.Whirl.Orbit * 0.5)
				local rate = math.min(Weather.Whirl.MaxTurn, math.max(Weather.Whirl.FlowTurn, need * 1.15)) * math.min(1, ship.whirlK * 2)
					* (ship.steer ~= 0 and Weather.Whirl.SteerHold or 1)
				ship.yaw += math.clamp(wrapAngle(math.atan2(-flow.X, -flow.Z) - ship.yaw), -rate * dt, rate * dt)
			end
		end
	end
	local fwd = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
	local vel = fwd * ship.speed * grip
	if not ship.npc then
		local along = wFlow and fwd:Dot(wFlow) or 0
		local sling = ship.sling or 0
		local riding = wFlow and along > 0.5 and ship.speed > 4
		if riding then
			sling = math.min(Weather.Whirl.Sling * math.min(1, ship.whirlK * 3), sling + Weather.Whirl.SlingGain * along * dt)
			if sling > Weather.Whirl.Sling * 0.6 and ship.owner then
				toast(ship.owner, "🌀 Riding the spin! Steer out now to slingshot away", "good", "sling")
			end
		else
			sling = math.max(0, sling - Weather.Whirl.SlingDecay * dt)
		end
		ship.sling = sling
		if not riding then
			vel += fwd * sling
		end
	end
	if not ship.npc and ship.curDir and (ship.curK or 0) > 0 then
		vel += ship.curDir * Currents.Drift * ship.curK -- Mastery v2 M5: a current carries the hull along
	end
	do -- Ships v3 N4: NPC ships are spun and pulled as well
		-- Mastery v2 M6: a storm spins ships round its eye; a whirlpool pulls them in and round (not right after a
		-- Hard Turn: that breaks free for HARD_TURN_FREE seconds)
		local st = ship.storm
		if st and (ship.stormK or 0) > 0 then
			local off = Vector3.new(pos.X - st.x, 0, pos.Z - st.z)
			if off.Magnitude > 1 then
				vel += Vector3.new(-off.Z, 0, off.X).Unit * Weather.Storm.Shove * ship.stormK
			end
		end
		local wh = ship.whirl
		if wh and (ship.whirlK or 0) > 0 and now >= (ship.whirlFree or 0) then
			local toC = Vector3.new(wh.x - pos.X, 0, wh.z - pos.Z)
			local d = toC.Magnitude
			if d > 1 then
				-- 0.1.23 (test: the pull dragged ships into the dead middle and they sat there): the pull fades out at
				-- the Orbit ring and pushes back out inside it, the swirl grows toward the eye -> ships circle the funnel
				local u = toC.Unit
				local orbit = Weather.Whirl.Orbit
				local pullK = math.clamp((d - orbit) / orbit, -0.8, 1)
				local swirlK = 1 + Weather.Whirl.SwirlIn * math.clamp(1 - d / (orbit * 2), 0, 1)
				vel += u * Weather.Whirl.Pull * ship.whirlK * pullK
					+ Vector3.new(-u.Z, 0, u.X) * Weather.Whirl.Swirl * ship.whirlK * swirlK
			else
				vel += fwd * Weather.Whirl.Pull * ship.whirlK -- out of the dead middle
			end
		end
	end
	-- Sea Beasts v2 (SeaBeastService): held in a beast's jaws (Swallow), sucked toward its mouth (Gulp), shoved by its
	-- wave / spat out. Each expires by itself.
	local bHold, bPull, bPush = ship.beastHold, ship.beastPull, ship.beastPush
	if bHold then
		if now < bHold.untilT then
			vel = Vector3.new(bHold.pos.X - pos.X, 0, bHold.pos.Z - pos.Z) * 2
			ship.speed = 0
		else
			ship.beastHold = nil
		end
	end
	if bPull then
		local to = Vector3.new(bPull.pos.X - pos.X, 0, bPull.pos.Z - pos.Z)
		if now < bPull.untilT and to.Magnitude > 3 then
			vel += to.Unit * bPull.speed * SCALE
		elseif now >= bPull.untilT then
			ship.beastPull = nil
		end
	end
	if bPush then
		if now < bPush.untilT then
			vel += bPush.dir * bPush.speed * SCALE * math.clamp((bPush.untilT - now) / (bPush.time or 1), 0, 1)
		else
			ship.beastPush = nil
		end
	end
	-- World bounds (W1): the Crimson Wall on the west, the world-edge walls north and east, Backflow Peak in the south-west
	-- corner and the Grand Current band past the Doldrums (only through Backflow Peak). Only the speed INTO a wall is
	-- taken away, so a ship can still slide along it.
	local GS = WorldShape
	local function block(n)
		local into = -vel:Dot(n)
		if into > 0 then
			vel += n * into
		end
	end
	if pos.X < GS.West + 90 then
		block(Vector3.xAxis)
	end
	if pos.X > GS.East - 90 then
		block(-Vector3.xAxis)
	end
	if pos.Z < GS.North + 90 then
		block(Vector3.zAxis)
	end
	local toPeak = Vector2.new(pos.X, pos.Z) - GS.Peak
	local atPeak = toPeak.Magnitude < GS.MountR + 90
	if atPeak then
		block(Vector3.new(toPeak.Unit.X, 0, toPeak.Unit.Y))
	end
	local atBand = pos.Z > GS.BandN - 60
	if atBand then
		block(-Vector3.zAxis)
		if ship.owner then
			toast(ship.owner, "Leviathans guard the " .. Islands.RedLine.nextSea .. ": the only way in is up " .. Islands.RedLine.peakName .. " (south-west corner)", "bad", "band")
		end
	end
	-- v0.25.155 (#21): a test sail stays within TEST_RADIUS of where it was launched
	if ship.test and ship.testFrom then
		local off = Vector3.new(pos.X - ship.testFrom.X, 0, pos.Z - ship.testFrom.Z)
		if off.Magnitude > TEST_RADIUS and vel:Dot(off) > 0 then
			vel -= off.Unit * vel:Dot(off.Unit)
			ship.speed = math.min(ship.speed, 6)
			toast(ship.owner, "Test area edge: turn back (or press BACK TO SHIPYARD)", "info", "testedge")
		end
	end
	-- Backflow Peak: the canal mouth at the mountain's north-east foot (W1); the climb opens with the Grand Current
	if (Vector2.new(pos.X, pos.Z) - GS.Mouth).Magnitude < 420 then
		ship.speed = math.min(ship.speed, 5)
		if ship.owner then
			local lvl = ship.owner:GetAttribute("Level") or 1
			if lvl < GameConfig.GrandLineLevel then
				toast(ship.owner, SN.Text("Backflow Peak: reach Lv.") .. GameConfig.GrandLineLevel .. SN.Text(" to climb to the Grand Current"), "bad", "redline")
			elseif not GameConfig.GrandLineOpen then
				toast(ship.owner, SN.Text("🌊 The Grand Current opens in the next update! Ready your ship."), "info", "redline")
			end
		end
	end
	-- 0.1.32 (owner): red rocks in Backflow Peak's canyon and off its mouth (WorldBuilder, tag ShipHazard): a hull that
	-- runs onto one is stopped, pushed off and holed (damage grows with speed, once per 1.5 s)
	for _, rk in ipairs(hazardList()) do
		local off = Vector3.new(pos.X - rk.pos.X, 0, pos.Z - rk.pos.Z)
		local reach = rk.r + (ship.radius or 10) * 0.55
		if off.Magnitude < reach and math.abs(pos.Y - rk.pos.Y) < 60 then
			local n = off.Magnitude > 0.1 and off.Unit or -bow
			block(n)
			vel += n * 6
			if now >= (ship.rockAt or 0) then
				ship.rockAt = now + 1.5
				local hit = math.max(ship.speed, 4)
				ship.speed *= 0.3
				if not ship.npc then
					Ship.DamageShip(ship, ship.maxHp * (0.03 + 0.004 * hit))
					Ship.Smash(ship, pos - n * (ship.radius or 10) * 0.5, 2)
					if ship.owner then
						toast(ship.owner, "Rocks! The hull is holed: steer clear of the red stones", "bad", "rock")
					end
				end
			end
		end
	end
	-- 0.1.336 sand ramps: shallow water drags the hull (top speed falls, speed bleeds off hard) and an end that runs
	-- aground stops there; backing off and turning still work, so a ship scrapes to a halt on the sand instead of
	-- running up onto the island
	do
		local sh = shoalProbe(ship, pos, fwd, now)
		if sh.k > 0 then
			local old = ship.speed
			local cap = maxSpeed * (1 - (1 - (SHALLOW.MinSpeedK or 0.1)) * sh.k)
			local decel = (SHALLOW.Decel or 30) * SCALE * (0.4 + sh.k) * dt
			if ship.speed > cap then
				ship.speed = math.max(cap, ship.speed - decel)
			elseif ship.speed < -cap then
				ship.speed = math.min(-cap, ship.speed + decel)
			end
			local stop = SHALLOW.Stop or 1.2
			local bowA, sternA = sh.bow <= stop, sh.stern <= stop
			-- both ends aground: the deeper end may still move off (the stern when they are level)
			local holdFwd = bowA and not (sternA and sh.bow > sh.stern)
			local holdBack = sternA and not (bowA and sh.stern >= sh.bow)
			if holdFwd and ship.speed > 0 then
				ship.speed = 0
			end
			if holdBack and ship.speed < 0 then
				ship.speed = 0
			end
			vel += fwd * (ship.speed - old) * grip
			-- nothing else (a current, a storm, the sling) shoves an aground end further onto the sand
			if holdFwd then
				block(-fwd)
			end
			if holdBack then
				block(fwd)
			end
			if sh.k > 0.15 and math.abs(old) > (SHALLOW.FxMinSpeed or 3) * SCALE and now >= (ship.scrapeAt or 0) then
				ship.scrapeAt = now + (SHALLOW.FxEvery or 0.3)
				local at = sh.at
				Net.FX("ShipScrape", {
					pos = Vector3.new(at.X, GameConfig.SeaLevel, at.Z),
					k = sh.k,
					speed = math.abs(old),
					dir = old >= 0 and fwd or -fwd,
					width = ship.root.Size.X,
				}, at, 500)
				if ship.owner and not ship.npc then
					toast(ship.owner, (holdFwd or holdBack) and "⚓ Aground on the sand! Back her off or turn away" or "🏝️ Sand under the keel: she slows in the shallows", "info", "shoal")
				end
			end
		end
	end
	-- v0.25.144: ride the shared voxel waves (Shared/Modules/Waves, same surface the clients draw): heave with the
	-- height under the hull, pitch / roll with the slope between bow-stern and port-starboard samples
	local wt = Waves.Now()
	local damp = Waves.Damp(pos.X, pos.Z)
	local fwd = Vector3.new(-math.sin(ship.yaw), 0, -math.cos(ship.yaw))
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	-- 0.1.22: a whirlpool sinks the surface into a funnel (Weather.Funnel, drawn the same way by Controllers/VoxelSea):
	-- every ship rides down into it and leans in (NPC ships too, they only skip the pull)
	local inFunnel = false
	local function hAt(v)
		local x, z = pos.X + v.X, pos.Z + v.Z
		local dip, mul = 0, 1
		if not ship.test then
			dip, mul = Weather.DipAt(x, z, weatherList)
		end
		if dip > 0 then
			inFunnel = true
		end
		return Waves.Height(x, z, wt, damp) * mul - dip
	end
	local hBow, hStern, hR, hL = hAt(fwd * 8), hAt(fwd * -8), hAt(right * 4), hAt(right * -4)
	local targetY = GameConfig.SeaLevel - G * 0.5 + 1 + (hBow + hStern + hR + hL) / 4
	local vy = math.clamp((targetY - pos.Y) * 4, -25, 25)
	ship.lv.VectorVelocity = vel + Vector3.new(0, vy, 0)
	-- v0.25.153 (#22): under sail the wind leans the ship over (heel from ShipHull.Physics, cut by keels), more with
	-- more sail out and a stronger wind
	-- v0.25.155 (#23): EASY ship physics (player setting) keeps the hull level: no wind heel, list or trim
	local heel = ship.easy and 0 or (ship.heel or 0)
	local windHeel = -heel * ((ship.sailLevel or 0) / 3) * math.clamp(wind, 0, 1.5)
	ship.heelNow = windHeel
	local lean = ship.steer * -(0.05 + heel * 0.5) * math.clamp(ship.speed / 40, 0, 1) + (ship.easy and 0 or (ship.list or 0)) + (ship.leakList or 0) + windHeel
	ship.rollNow = lean -- the steady lean (no wave rocking): gun ports shut on its low side (#34)
	local extra = inFunnel and 0.2 or 0 -- (funnel walls lean the hull further than waves do)
	local roll = math.clamp(math.atan2(hR - hL, 8) * 0.7, -0.12 - extra, 0.12 + extra) + lean
	local pitch = math.clamp(math.atan2(hBow - hStern, 16) * 0.7, -0.1 - extra, 0.1 + extra) + (ship.easy and 0 or (ship.trim or 0))
	ship.ao.CFrame = CFrame.Angles(0, ship.yaw, 0) * CFrame.Angles(pitch, 0, roll)
end

-- Ships v3 N3: repair points. Start = checks (on the ship, your crew's, near the point, items) + the Shipwright
-- Timing Bar; Finish = green: done at once, else after the point's secs (Sturdy Patch x SturdyK) counted from Start.
local repairRuns = {} -- [player] = { t0, secs }
local function repairShipOf(player)
	local s = shipUnder(player)
	if not s or s.sinking or s.test or not s.owner then
		return nil, "Stand on the ship to repair it"
	end
	if s.owner ~= player and not R.PartyService.Same(s.owner, player) then
		return nil, "Only its crew can repair this ship"
	end
	return s
end
local function repairPoint(ship, kind, point)
	if kind == "Leak" then
		for _, l in ipairs(ship.leaks or {}) do
			if l.id == point and l.part.Parent then
				return l.part.Position, l
			end
		end
		return nil
	elseif kind == "Gun" then
		local c = ship.cannons[tonumber(point) or 0]
		if c and c.max and (c.hp or 1) <= 0 and c.model.Parent then
			return c.model:GetPivot().Position, c
		end
		return nil
	end
	local pp = ship.points and ship.points[kind]
	if pp and pp.Enabled and pp.Parent and pp.Parent:IsA("Attachment") then
		return pp.Parent.WorldPosition, pp
	end
	return nil
end
local function repairCostFor(player, kind, gunId)
	return ShipDamage.RepairCost(kind, gunId, function(item)
		return R.InventoryService.Count(player, item)
	end)
end
local function repairMissing(player, kind, gunId)
	if ShipDamage.Repair[kind].hammer and R.InventoryService.Count(player, ShipDamage.Hammer) < 1 then
		return "You need a Carpenter's Hammer (General Store)"
	end
	-- 0.1.470: Patch Planks you lack are paid in Logs (ShipDamage.WoodPerPlank each)
	local planks = ShipDamage.RepairCost(kind, gunId)[ShipDamage.Plank]
	for id, n in pairs(repairCostFor(player, kind, gunId)) do
		if R.InventoryService.Count(player, id) < n then
			if id == ShipDamage.Wood and planks then
				return "You need " .. planks .. " " .. itemName(ShipDamage.Plank) .. " or " .. planks * ShipDamage.WoodPerPlank .. " " .. itemName(ShipDamage.Wood)
			end
			return "You need " .. n .. " " .. itemName(id)
		end
	end
	return nil
end
local function repairApply(player, run, q)
	local s = ships[run.ship]
	if not s or s.sinking then
		return false, "The ship is gone"
	end
	if shipUnder(player) ~= s then
		return false, "Repair stopped: you left the ship"
	end
	local pos, obj = repairPoint(s, run.kind, run.point)
	local root = R.PlayerService.Root(player)
	if not pos or not root or (root.Position - pos).Magnitude > ShipDamage.RepairReach + 4 then
		return false, "Repair stopped"
	end
	local gunId = run.kind == "Gun" and obj.model.Name or nil
	local need = repairMissing(player, run.kind, gunId)
	if need then
		return false, need
	end
	local d = R.PlayerService.Derived(player)
	for id, n in pairs(repairCostFor(player, run.kind, gunId)) do
		local take = n
		if id == ShipDamage.Plank then
			for _ = 1, n do
				if math.random() < (d and d.plankSave or 0) then
					take -= 1 -- Sturdy Patch kept a plank
				end
			end
		end
		if take > 0 then
			R.InventoryService.RemoveItem(player, id, take)
		end
	end
	local cfg = ShipDamage.Repair[run.kind]
	local mult = MasteryCfg.Repair.Mult[q] or 1
	local before = s.hp
	if run.kind == "Leak" then
		plugLeak(s, obj, "PLUGGED!")
	end
	if cfg.hull then
		s.hp = math.min(s.maxHp, s.hp + s.maxHp * cfg.hull * mult * (1 + (d and d.repairMult or 0)))
	end
	restorePieces(s, (cfg.pieces or 0) + (s.hp >= s.maxHp and math.huge or 0))
	local rig, helm = s.sec and s.sec.Rig, s.sec and s.sec.Helm
	if cfg.rig and rig then
		local was = rig.hp
		rig.hp = math.min(rig.max, rig.hp + rig.max * cfg.rig * mult)
		if was <= 0 and rig.hp > 0 then
			rigUp(s)
		end
	end
	if cfg.helm and helm then
		helm.hp = helm.max
		for _, m in ipairs(helm.models) do
			smokeOn(m, false)
		end
	end
	if cfg.gun and obj.max then
		obj.hp = obj.max
		obj.model:SetAttribute("Broken", nil)
		smokeOn(obj.model, false)
	end
	setAttrs(s)
	R.MasteryService.Add(player, "Shipwright", cfg.xp * (q >= 3 and 1.5 or 1) + math.max(0, s.hp - before) * MasteryCfg.Gain.RepairPerHp)
	Net.FX("Repair", { pos = pos - Vector3.new(0, 12, 0), radius = 4, amount = math.floor(s.hp - before) }, pos, 300)
	return true, q >= 3 and "Perfect repair!" or (q == 2 and "Good repair!" or "Repaired")
end

function Ship.Start()
	Net.Handle("RepairPointStart", function(player, data)
		if type(data) ~= "table" then
			return false
		end
		local kind, point = tostring(data.kind or ""), tostring(data.point or "")
		if not ShipDamage.Repair[kind] then
			return false
		end
		local s, why = repairShipOf(player)
		if not s then
			return false, why
		end
		local pos, obj = repairPoint(s, kind, point)
		local root = R.PlayerService.Root(player)
		if not pos or not root then
			return false, "Nothing to repair there"
		end
		if (root.Position - pos).Magnitude > ShipDamage.RepairReach then
			return false, "Get closer"
		end
		local need = repairMissing(player, kind, kind == "Gun" and obj.model.Name or nil)
		if need then
			return false, need
		end
		local run = R.MasteryService.TimingStart(player, "Shipwright", { kind = kind, point = point, ship = s.id })
		if not run then
			return false
		end
		local lv = R.MasteryService.Level(R.PlayerService.Profile(player), "Shipwright")
		local secs = ShipDamage.Repair[kind].secs * (lv >= 10 and ShipDamage.SturdyK or 1)
		repairRuns[player] = { t0 = os.clock(), secs = secs }
		run.secs = secs
		run.title = ShipDamage.Repair[kind].label .. "..."
		return { ok = true, data = run }
	end, 0.4)

	Net.Handle("ShipYieldChoice", yieldChoice, 0.5) -- Ships v3 N4: ROB / RELEASE / RECRUIT a ship that struck its colours
	Net.Handle("CrewCombo", Ship.CrewCombo, 0.5) -- Ships v3 N7
	task.spawn(function()
		while true do
			task.wait(2)
			local ok, err = pcall(Ship.FleetTick)
			if not ok then
				warn("[ShipService] fleet:", err)
			end
		end
	end)
	Net.Handle("RepairPointFinish", function(player, data)
		if type(data) ~= "table" then
			return false
		end
		local q, run = R.MasteryService.TimingFinish(player, data.token, data.t)
		local timer = repairRuns[player]
		repairRuns[player] = nil
		if not q or type(run) ~= "table" or not run.kind or not timer then
			return false, "Repair stopped"
		end
		local wait = q >= 3 and 0 or math.max(0, timer.secs - (os.clock() - timer.t0))
		if wait > 0.05 then
			task.delay(wait, function()
				local ok, msg = repairApply(player, run, q)
				if player.Parent then
					R.PlayerService.Notify(player, msg, ok and "good" or "bad")
				end
			end)
			return { ok = true, data = { wait = wait, q = q } }
		end
		local ok, msg = repairApply(player, run, q)
		return { ok = ok, msg = msg, data = { q = q } }
	end, 0.3)
	Players.PlayerRemoving:Connect(function(player)
		repairRuns[player] = nil
	end)

	Net.Handle("LaunchShip", function(player, data)
		if Ship.GetShipOf(player) then
			return false, "You already have a ship at sea"
		end
		R.ShipyardService.ExitBuild(player)
		local p = R.DataService.Get(player)
		return Ship.Launch(player, math.clamp(math.floor(tonumber(data.slot) or p.activeShip or 1), 1, 3))
	end, 2)

	-- v0.25.23 (owner): the menu's Ships button calls your active ship out or puts it away; editing is the
	-- Shipwright's job. Out: at the nearest dock (within 400), or right where you swim in open water.
	-- 0.1.48-remake (owner): the ship lives in a bottle (BASIC set "Ship in a Bottle", client Controllers/ShipBottle):
	-- uncork it onto the water you clicked (data.pos), or call it again to put it back. Without a spot: the old rules
	-- (the nearest dock within 400, or where you swim). Open water = the first thing straight down at the spot and at
	-- BottleClear around it is an Ocean tile ("Water" / "CalmWater", Glass parts): land, piers, rocks come first.
	local bottleParams = RaycastParams.new()
	bottleParams.FilterType = Enum.RaycastFilterType.Exclude
	local function openWater(pos)
		local ignore = { workspace:FindFirstChild("Ships") }
		for _, pl in ipairs(Players:GetPlayers()) do
			table.insert(ignore, pl.Character)
		end
		bottleParams.FilterDescendantsInstances = ignore
		local k = cfg.BottleClear
		for _, o in ipairs({ Vector3.zero, Vector3.new(k, 0, 0), Vector3.new(-k, 0, 0), Vector3.new(0, 0, k), Vector3.new(0, 0, -k) }) do
			local hit = workspace:Raycast(pos + o + Vector3.new(0, 80, 0), Vector3.new(0, -100, 0), bottleParams)
			local n = hit and hit.Instance.Name
			if not hit or (n ~= "Water" and n ~= "CalmWater") or hit.Position.Y > GameConfig.SeaLevel + 3 then
				return false
			end
		end
		return true
	end
	Net.Handle("SummonShip", function(player, data)
		local ship = Ship.GetShipOf(player)
		local root = R.PlayerService.Root(player)
		if not root then
			return false
		end
		local pk = R.DataService.Get(player)
		-- C3 / 0.1.394 (owner): new characters own no ship until they buy one from a Shipwright (that hands over the
		-- bottle, TutorialService.GiveBottle); an old save (tools = nil) owns both
		if pk and not ship and (not R.QuestService.HasShip(pk) or (type(pk.tools) == "table" and not pk.tools.ShipBottle)) then
			return false, "You have no ship yet: buy one from the Shipwright"
		end
		if pk and not ship and not pk.ships[pk.activeShip or 1] then
			for s = 1, 3 do -- (the active slot is empty: use the first ship you own)
				if pk.ships[s] then
					pk.activeShip = s
					break
				end
			end
		end
		local spot = type(data) == "table" and typeof(data.pos) == "Vector3" and data.pos or nil
		if spot and not ship then
			local flatD = Vector2.new(spot.X - root.Position.X, spot.Z - root.Position.Z).Magnitude
			if spot.X ~= spot.X or flatD > cfg.BottleRange then
				return false, "Too far: pick water closer to you"
			end
			if not openWater(spot) then
				return false, "Pick open water, clear of land and docks"
			end
			R.ShipyardService.ExitBuild(player)
			local p = R.DataService.Get(player)
			local away = Vector3.new(spot.X - root.Position.X, 0, spot.Z - root.Position.Z)
			local yaw = away.Magnitude > 0.01 and math.atan2(-away.X, -away.Z) or 0
			local ok, msg = Ship.Launch(player, p.activeShip or 1, CFrame.new(spot.X, GameConfig.SeaLevel - G * 0.5, spot.Z) * CFrame.Angles(0, yaw, 0))
			if ok then
				R.QuestService.Event(player, "Launch")
			end
			return ok, msg
		end
		if ship then
			local dock = R.WorldBuilder.NearestDock(ship.root.Position)
			if dock and dock.distance <= cfg.DockRange + ship.radius then
				return Ship.Dock(player)
			end
			for _, pl in ipairs(playersOn(ship)) do
				if pl == player then
					return false, "Sail to a dock (or jump off) to put your ship away"
				end
			end
			if #playersOn(ship) > 0 then
				return false, "Your crew is still aboard"
			end
			despawn(ship)
			return true, "Ship stored"
		end
		R.ShipyardService.ExitBuild(player)
		local p = R.DataService.Get(player)
		local slot = p.activeShip or 1
		local dock = R.WorldBuilder.NearestDock(root.Position)
		if dock and dock.distance <= 400 then
			return Ship.Launch(player, slot)
		end
		if root.Position.Y > GameConfig.SeaLevel + 4 then
			return false, "Go to a dock, or swim out to sea, to call your ship"
		end
		local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		local yaw = look.Magnitude > 0.01 and math.atan2(-look.X, -look.Z) or 0
		return Ship.Launch(player, slot, CFrame.new(root.Position.X, GameConfig.SeaLevel - G * 0.5, root.Position.Z) * CFrame.Angles(0, yaw, 0))
	end, 2)

	Net.Handle("SetActiveShip", function(player, data)
		local p = R.DataService.Get(player)
		local slot = math.floor(tonumber(type(data) == "table" and data.slot) or 0)
		if slot < 1 or slot > 3 or not p.ships[slot] then
			return false, "No ship in that slot"
		end
		p.activeShip = slot
		R.PlayerService.MarkDirty(player)
		return true
	end, 0.5)

	Net.Handle("DockShip", function(player)
		return Ship.Dock(player)
	end, 1)

	-- ===== main guns (F / click water; C = Full Broadside) =====
	local Gunner = MasteryCfg.Gunner
	-- the earliest gun still reloading -> ship.reloadEnd (server time) for the HUD bar
	local function reloadEndOf(ship, now)
		local nextReady = math.huge
		for _, c in ipairs(ship.cannons) do
			if (c.readyAt or 0) > now then
				nextReady = math.min(nextReady, c.readyAt)
			end
		end
		return nextReady < math.huge and nextReady - now or 0
	end

	-- the shot this volley really uses: Chain / Bomb need the Gunner level and one Gunpowder (taken after it fires).
	-- Changes nothing itself: returns def (nil = round shot), a note and `fallback` = the loaded special shot can't
	-- be used, so fireMain switches the ship back to Round only once a volley really fired (else the HUD would still
	-- say Chain while the next volley quietly fired Round).
	local function shotFor(player, ship)
		local id = ship.shot or "Round"
		local def = Gunner.Shots[id]
		local p = R.PlayerService.Profile(player)
		if not def or id == "Round" then
			return nil
		end
		if MasteryCfg.Level(p, "Gunner") < def.lv then
			return nil, "Round Shot loaded (Chain / Bomb need Gunner Mastery Lv." .. def.lv .. ")", true
		end
		-- 0.1.283 (H4): the Cargo Hold's Gunpowder counts first, then the bag
		if R.InventoryService.Count(player, "Gunpowder") + R.ShipHomeService.HoldCount(player, ship, "Gunpowder") < (def.powder or 0) then
			return nil, "Out of Gunpowder: Round Shot loaded", true
		end
		return def
	end

	local function fireMain(player, data, broadside)
		local ship = Ship.GetShipOf(player)
		if not ship or shipUnder(player) ~= ship then
			return false, "You must be aboard your own ship"
		end
		-- v0.25.53 (owner): only the captain at the helm fires; on deck you fight with your own weapons
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not (hum and hum.SeatPart and hum.SeatPart.Name == "HelmSeat") then
			return false, "Take the helm to fire the cannons"
		end
		local target = type(data) == "table" and typeof(data.target) == "Vector3" and data.target
		if not target or target.X ~= target.X or target.Z ~= target.Z then
			return false
		end
		local now = os.clock()
		if ship.stats.cannonsManned <= 0 then
			return false, "No crew to man the cannons (recruit at a tavern)"
		end
		local serverNow = workspace:GetServerTimeNow()
		if broadside then
			local p = R.PlayerService.Profile(player)
			if MasteryCfg.Level(p, "Gunner") < Gunner.Broadside.lv then
				return false, "Full Broadside needs Gunner Mastery Lv." .. Gunner.Broadside.lv
			end
			local left = (player:GetAttribute("BroadsideReady") or 0) - serverNow
			if left > 0 then
				return false, string.format("Full Broadside ready in %ds", math.ceil(left))
			end
		end
		local d = R.PlayerService.Derived(player) or {}
		local shot, note, fallback = shotFor(player, ship)
		local mult = (1 + (d.cannonDamage or 0)) * (shot and shot.dmg or 1) * (broadside and Gunner.Broadside.mult or 1)
		-- v0.25.153: every gun reloads on its own (swivels fast, mortars slow); a shot fires the ready guns that bear.
		-- Full Broadside: every gun that bears fires, reloading or not
		local count = broadside and #ship.cannons or ship.stats.cannonsManned
		local fired, bearing, shut, firedGuns = volley(ship, target, count, mult, player, 6, nil, nil, { shot = shot, ignoreReload = broadside })
		ship.portsUntil = now + 8 -- v0.25.155 (#34): the lids swing open for the broadside
		if fired == 0 then
			if bearing == 0 and shut > 0 then
				return false, "Gun ports shut: the ship heels too far (fewer sails)"
			end
			return false, bearing > 0 and "Reloading" or "Target is outside your firing arcs (turn broadside)"
		end
		if shot and shot.powder then
			local fromHold = R.ShipHomeService.HoldTake(player, ship, "Gunpowder", shot.powder)
			if fromHold < shot.powder then
				R.InventoryService.RemoveItem(player, "Gunpowder", shot.powder - fromHold)
			end
		end
		if fallback then
			ship.shot = "Round" -- back to round shot until Z picks the special one again
		end
		if broadside then
			player:SetAttribute("BroadsideReady", serverNow + Gunner.Broadside.cooldown)
			Net.FX("Explosion", { pos = ship.root.Position + Vector3.new(0, 4, 0), radius = 4 }, ship.root.Position, 600)
		end
		Ship.CrossfireAfter(ship, player, target, mult, shot) -- N7: an armed Crossfire answers this volley
		ship.lastVolley = now
		local dur = reloadEndOf(ship, now)
		ship.reloadEnd = serverNow + dur
		-- ACTIVE RELOAD (Mastery v2 M3): a green zone somewhere along this reload, wider with Gunner Mastery
		if dur > 0.6 then
			local RC = Gunner.Reload
			local gw = MasteryCfg.GreenWidth(MasteryCfg.Level(R.PlayerService.Profile(player), "Gunner"))
			local c = RC.CenterMin + math.random() * (RC.CenterMax - RC.CenterMin)
			local g = { math.max(0, c - gw / 2), math.min(1, c + gw / 2) }
			ship.activeReload = { start = serverNow, dur = dur, green = g, yellow = { math.max(0, g[1] - RC.Yellow), math.min(1, g[2] + RC.Yellow) }, guns = firedGuns }
		else
			ship.activeReload = nil
		end
		setAttrs(ship)
		local msg = broadside and ("FULL BROADSIDE!" .. (note and ("  " .. note) or "")) or note
		return { ok = true, msg = msg }
	end

	Net.Handle("FireCannons", function(player, data)
		return fireMain(player, data, false)
	end, 0.3)

	Net.Handle("Broadside", function(player, data)
		return fireMain(player, data, true)
	end, 1)

	-- F / FIRE while the reload bar runs: one try per reload; `t` = the client's server-clock time of the press
	Net.Handle("ActiveReload", function(player, data)
		local ship = helmShip(player)
		local a = ship and ship.activeReload
		if not a or a.used then
			return false
		end
		a.used = true
		local serverNow = workspace:GetServerTimeNow()
		local t = type(data) == "table" and tonumber(data.t)
		if not t or t ~= t or t > serverNow + 0.05 or t < serverNow - MasteryCfg.Timing.Lag then
			t = serverNow -- unbelievable stamp: judge by when it arrived
		end
		local x = (t - a.start) / a.dur
		local q = 1
		if x >= a.green[1] and x <= a.green[2] then
			q = 3
		elseif x >= a.yellow[1] and x <= a.yellow[2] then
			q = 2
		end
		local now = os.clock()
		if q > 1 then
			for _, c in ipairs(a.guns) do
				if (c.readyAt or 0) > now then
					c.readyAt = q == 3 and now or now + (c.readyAt - now) / 2
				end
			end
			ship.reloadEnd = serverNow + reloadEndOf(ship, now)
			if not ship.test then
				R.MasteryService.Add(player, "Gunner", q == 3 and MasteryCfg.Gain.ReloadPerfect or MasteryCfg.Gain.ReloadGood)
			end
		end
		setAttrs(ship)
		return { ok = true, data = { q = q } }
	end, 0.2)

	-- Z at the helm: Round -> Chain -> Bomb (only the unlocked ones)
	Net.Handle("SetShot", function(player, data)
		local ship = Ship.GetShipOf(player)
		local id = type(data) == "table" and data.shot
		local def = type(id) == "string" and Gunner.Shots[id]
		if not ship or not def then
			return false
		end
		if MasteryCfg.Level(R.PlayerService.Profile(player), "Gunner") < def.lv then
			return false, def.name .. " needs Gunner Mastery Lv." .. def.lv
		end
		ship.shot = id
		setAttrs(ship)
		return { ok = true, msg = def.name .. " loaded" .. (def.powder and " (1 Gunpowder per volley)" or "") }
	end, 0.2)

	-- v0.25.155 (#29): R at the helm fires the special weapons (harpoon guns, fire pots) that bear on the target
	Net.Handle("FireSpecial", function(player, data)
		local ship = helmShip(player)
		if not ship then
			return false, "Take the helm of your ship"
		end
		if #ship.specials == 0 then
			return false, "No harpoon gun or fire pot on this ship (Weapon parts)"
		end
		local target = type(data) == "table" and typeof(data.target) == "Vector3" and data.target
		if not target or target.X ~= target.X or target.Z ~= target.Z then
			return false
		end
		local d = R.PlayerService.Derived(player) or {}
		local now = os.clock()
		local fired, bearing = volley(ship, target, #ship.specials, 1 + (d.cannonDamage or 0), player, 4, nil, ship.specials)
		if fired == 0 then
			return false, bearing > 0 and "Reloading" or "Target is outside their firing arcs"
		end
		local nextReady = math.huge
		for _, c in ipairs(ship.specials) do
			nextReady = math.min(nextReady, c.readyAt or 0)
		end
		ship.specialEnd = workspace:GetServerTimeNow() + math.max(0, nextReady - now)
		setAttrs(ship)
		return true
	end, 0.3)

	-- v0.25.155 (#30): X at the helm drops a powder keg astern
	Net.Handle("DropKeg", function(player)
		local ship = helmShip(player)
		if not ship then
			return false, "Take the helm of your ship"
		end
		if not ship.kegMax then
			return false, "No Powder Keg Rack on this ship (Weapon parts)"
		end
		if (ship.kegs or 0) < 1 then
			return false, "No kegs left: the rack refills slowly"
		end
		ship.kegs -= 1
		ship.kegRefill = ship.kegRefill or os.clock()
		local at = ship.root.CFrame * CFrame.new(0, 0, ship.length / 2 + 4)
		dropKeg(ship, Vector3.new(at.X, GameConfig.SeaLevel + 0.6, at.Z))
		setAttrs(ship)
		return true
	end, 0.6)

	-- v0.25.155 (#33): lamps on your ship: "auto" (lit at night), "on", "off" for everyone who sees it
	-- R3 Station Assignment: { op = "list" } / { op = "set", id = userId, field = "Gunner" | "" } (captain only)
	Net.Handle("Stations", function(player, data)
		local ship = Ship.GetShipOf(player)
		if type(data) ~= "table" or not ship or not ship.stations then
			return false, "Call your ship first (Ship in a Bottle)"
		end
		if data.op == "set" then
			local uid, field = tonumber(data.id), data.field
			if field ~= "" and not ST[field] then
				return false
			end
			local target = uid and Players:GetPlayerByUserId(uid)
			if not target or not (target == player or R.PartyService.Same(player, target)) then
				return false, "Only you and your party can take a post"
			end
			if field ~= "" and shipUnder(target) ~= ship then
				return false, target.DisplayName .. " must be aboard to take a post"
			end
			if field ~= "" then
				for other, f in pairs(ship.stations) do
					if f == field and other ~= uid then
						ship.stations[other] = nil -- one holder per post
					end
				end
			end
			ship.stations[uid] = field ~= "" and field or nil
			stationAttr(ship)
			if field ~= "" and target ~= player then
				R.PlayerService.Notify(target, "Captain " .. player.DisplayName .. " made you the ship's " .. ST[field].name .. "!", "good")
			end
		end
		return true, nil, { roster = stationRoster(ship) }
	end, 0.2)

	Net.Handle("ShipLights", function(player, data)
		local ship = Ship.GetShipOf(player)
		local mode = type(data) == "table" and data.mode
		if not ship or (mode ~= "auto" and mode ~= "on" and mode ~= "off") then
			return false
		end
		ship.model:SetAttribute("Lights", mode)
		return true
	end, 0.3)

	-- v0.25.155 (#21): the test sail's wind (0 = dead calm .. 1.5 = a gale)
	Net.Handle("ShipTestWind", function(player, data)
		local ship = Ship.GetShipOf(player)
		local w = type(data) == "table" and tonumber(data.wind)
		if not ship or not ship.test or not w or w ~= w then
			return false
		end
		ship.testWind = math.clamp(w, 0, 1.5)
		return true
	end, 0.2)

	Net.Get("ShipInput").OnServerEvent:Connect(function(player, throttle, steer)
		local ship = Ship.GetShipOf(player)
		if not ship or type(throttle) ~= "number" or type(steer) ~= "number" then
			return
		end
		if throttle ~= throttle or steer ~= steer then
			return
		end
		ship.throttle = math.clamp(throttle, -0.4, 1)
		ship.steer = math.clamp(steer, -1, 1)
	end)

	-- physics loop
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for _, ship in pairs(ships) do
			if not ship.sinking and not ship.dormant and ship.root.Parent then
				local ok, err = pcall(stepShip, ship, dt, now)
				if not ok then
					warn("[ShipService]", err)
				end
				-- v0.25.150: sail level for every client's cloth (Controllers/SailCloth): 0 = furled, 1-3 = how far out
				local lvl = (ship.throttle or 0) > 0.01 and math.clamp(math.round(ship.throttle * 3), 1, 3) or 0
				if ship.sailLevel ~= lvl then
					ship.sailLevel = lvl
					ship.model:SetAttribute("Sails", lvl)
				end
				if ship.boarders then
					local okB, errB = pcall(boardStep, ship, dt, now)
					if not okB then
						warn("[ShipService] boarders:", errB)
					end
				end
				if ship.crew then
					local okC, errC = pcall(crewStep, ship, dt, now)
					if not okC then
						warn("[ShipService] crew:", errC)
					end
				end
			end
		end
	end)

	-- AI + attributes + Doldrums (slower tick than physics)
	task.spawn(function()
		local acc = 0
		while true do
			task.wait(0.2)
			acc += 0.2
			local now = os.clock()
			npcDormancy()
			for _, ship in pairs(ships) do
				if not ship.sinking and not ship.dormant then
					if ship.npc then
						pcall(npcThink, ship, now)
					end
					setAttrs(ship)
				end
			end
			local okK, errK = pcall(kegStep, now)
			if not okK then
				warn("[ShipService] kegs:", errK)
			end
			if acc >= 1 then
				acc = 0
				local okW, errW = pcall(weatherTick, now) -- Mastery v2 M6: move storms, open / close whirlpools
				if not okW then
					warn("[ShipService] weather:", errW)
				end
				for _, ship in pairs(ships) do
					if not ship.sinking then
						local okT, errT = pcall(slowTick, ship, now)
						if not okT then
							warn("[ShipService] tick:", errT)
						end
					end
					if not ship.sinking and not ship.test then
						if ship.owner then
							calmBeltTick(ship)
							-- Discover islands while sailing past
							local island, d = SeaZones.NearestIsland(ship.root.Position)
							if island and d < island.radius + 350 then
								for _, pl in ipairs(playersOn(ship)) do
									local p = R.DataService.Get(pl)
									if p and not p.unlocked[island.id] then
										R.PlayerService.UnlockIsland(pl, island.id)
									end
								end
							end
						end
					end
				end
			end
		end
	end)

	task.spawn(npcSpawner)
end

return Ship
