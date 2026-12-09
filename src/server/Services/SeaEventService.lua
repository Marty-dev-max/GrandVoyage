-- SeaEventService (remake R4, 0.1.53): one sea-wide event at a time near players (numbers: Config/SeaEvents).
-- Publishes workspace attribute "SeaEvent" = "id|kind|name|x|z|endsAt|note" ("" = none) for Controllers/SeaEvents.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Waves = require(Shared.Modules.Waves)
local GameConfig = require(Shared.Config.GameConfig)
local Islands = require(Shared.Config.Islands)
local Cfg = require(Shared.Config.SeaEvents)

local SE = {}
local R
local current -- { id, kind, name, pos, tier, endsAt, ships = {}, crates = {}, ... }
local nextId = 0
local restUntil = 0 -- os.clock(): no new event before this

function SE.Init(registry)
	R = registry
end

local function publish()
	if not current then
		workspace:SetAttribute("SeaEvent", "")
		return
	end
	local p = current.pos
	workspace:SetAttribute("SeaEvent", string.format("%d|%s|%s|%d|%d|%d|%s", current.id, current.kind, current.name,
		math.floor(p.X), math.floor(p.Z), math.floor(current.endsAt), current.note or ""))
end

local function where(seg)
	local a = Islands.Route[seg]
	local b = Islands.Route[seg + 1]
	return a and (b and ("between " .. a.name .. " and " .. b.name) or ("past " .. a.name)) or "out at sea"
end

local function announce(text)
	Net.PushAll("Announce", { text = text, kind = "ship" })
end

local function finish(text)
	if not current then
		return
	end
	local ev = current
	current = nil
	ev.over = true
	restUntil = os.clock() + Cfg.Every
	if text then
		announce(text)
	end
	if ev.folder then
		-- the crates left go at once; a razed camp smoulders a little first (0.1.73)
		local folder = ev.folder
		task.delay(ev.kind == "Camp" and 20 or 0, function()
			folder:Destroy()
		end)
	end
	-- leftover event ships sail off after a beat (a sinking one despawns by itself); the camp garrison goes too
	task.delay(20, function()
		for _, mob in ipairs(ev.mobs or {}) do
			if not mob.dead then
				R.MonsterService.Remove(mob)
			end
		end
		for _, s in ipairs(ev.ships) do
			if R.ShipService.Alive(s) then
				R.ShipService.Despawn(s)
			end
		end
	end)
	publish()
end

-- O1 Trials (Sea Lord's Toll): a won event counts once per player (a wreck pays per crate)
local function trialWin(pl)
	local ev = current
	if ev and pl and not (ev.trialWon and ev.trialWon[pl]) then
		ev.trialWon = ev.trialWon or {}
		ev.trialWon[pl] = true
		pcall(R.QuestService.TrialEvent, pl, "SeaEvent")
		pcall(R.LegendService.Event, pl, "SeaWin", ev.kind) -- 0.1.298: Origin chapters ("win a Sea Event")
	end
end

local function giveReward(pl, rw, pos)
	trialWin(pl)
	R.MonsterService.RollDrops(pl, { drops = rw.drops, beli = rw.beli }, 1, pos)
	if rw.exp and rw.exp > 0 then
		R.PlayerService.GiveExp(pl, rw.exp, rw.exp * 0.6, pos)
	end
end

-- ===== Convoy: defend the merchant or rob it =====
local function startConvoy(pos, seg, tier)
	local c = Cfg.Convoy
	local ev = { kind = "Convoy", name = c.name, ships = {}, raiders = {}, defenders = {} }
	ev.onSink = function(ship, top)
		if ev.over then
			return
		end
		if ship == ev.merchant then
			if top then
				trialWin(top) -- O1 Trials: a robbed convoy is a won Sea Event too
				pcall(R.LegendService.Event, top, "Raid", "Convoy") -- 0.1.298: a robbed convoy
				finish("💰 " .. top.DisplayName .. " robbed the merchant convoy! The townsfolk will remember.")
			else
				finish("🏴‍☠️ The raiders sank the merchant. The convoy is lost.")
			end
			return
		end
		for pl in pairs(ship.damageBy) do
			if pl.Parent then
				ev.defenders[pl] = true
			end
		end
		for _, r in ipairs(ev.raiders) do
			if R.ShipService.Alive(r) and r ~= ship then
				return -- raiders left
			end
		end
		-- last raider down and the merchant still floats: thanks to every defender
		local rw = c.reward[ev.tier] or c.reward[1]
		local names = {}
		for pl in pairs(ev.defenders) do
			if pl.Parent then
				giveReward(pl, rw, ev.merchant.root.Position)
				pcall(R.RepService.Add, pl, c.rep)
				R.PlayerService.Notify(pl, "The merchant thanks you for the rescue!", "good")
				pcall(R.LegendService.Event, pl, "Defend", "Convoy") -- U5: "The Merchant You Saved"
				table.insert(names, pl.DisplayName)
			end
		end
		finish("⚓ The convoy is saved" .. (#names > 0 and (" by " .. table.concat(names, ", ")) or "") .. "!")
	end
	ev.tier = tier
	ev.merchant = R.ShipService.SpawnEventShip("Merchant" .. tier, pos, ev, c.leash)
	table.insert(ev.ships, ev.merchant)
	for i = 1, c.raiders[tier] or 2 do
		local a = i / (c.raiders[tier] or 2) * math.pi * 2
		local s = R.ShipService.SpawnEventShip("Pirate" .. tier, pos + Vector3.new(math.cos(a) * 160, 0, math.sin(a) * 160), ev, c.leash)
		s.target = ev.merchant
		table.insert(ev.raiders, s)
		table.insert(ev.ships, s)
	end
	announce("🏴‍☠️ Pirates are raiding a merchant convoy " .. where(seg) .. "! Defend it... or take the cargo yourself.")
	return ev
end

-- ===== Salvage: crates on the waves =====
local CRATE_COLORS = { Color3.fromRGB(150, 104, 62), Color3.fromRGB(120, 84, 52), Color3.fromRGB(168, 124, 74) }
local function crate(pos, i)
	local barrel = i % 3 == 0
	local p = Instance.new("Part")
	p.Name = "SalvageCrate"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Material = Enum.Material.WoodPlanks
	p.Color = CRATE_COLORS[i % #CRATE_COLORS + 1]
	p.Size = barrel and Vector3.new(4, 5, 4) or Vector3.new(5, 4, 5)
	p.CFrame = CFrame.new(pos)
	for _, y in ipairs(barrel and { -1.4, 1.4 } or { 0 }) do -- iron bands / a lid strip
		local b = Instance.new("Part")
		b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch = false, false, false, false
		b.Material = Enum.Material.Metal
		b.Color = Color3.fromRGB(60, 58, 64)
		b.Size = barrel and Vector3.new(4.2, 0.5, 4.2) or Vector3.new(5.2, 0.6, 1)
		b.CFrame = p.CFrame * CFrame.new(0, y, 0)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1, w.Parent = p, b, b
		b.Parent = p
	end
	p:SetAttribute("SeaEventCrate", true)
	return p
end

local function startSalvage(pos, seg, tier)
	local c = Cfg.Salvage
	local ev = { kind = "Salvage", name = c.name, ships = {}, crates = {}, tier = tier }
	local folder = Instance.new("Folder")
	folder.Name = "SeaEventSalvage"
	local n = c.crates[tier] or 8
	for i = 1, n do
		local a = math.random() * math.pi * 2
		local r = (0.2 + 0.8 * math.sqrt(math.random())) * c.radius
		local at = Vector3.new(pos.X + math.cos(a) * r, GameConfig.SeaLevel, pos.Z + math.sin(a) * r)
		local part = crate(at, i)
		part.Parent = folder
		table.insert(ev.crates, { part = part, x = at.X, z = at.Z, spin = math.random() * 6 })
	end
	folder.Parent = workspace
	ev.folder = folder
	for _ = 1, c.guards[tier] or 1 do
		local a = math.random() * math.pi * 2
		local faction = math.random() < 0.5 and "Marine" or "Pirate"
		local s = R.ShipService.SpawnEventShip(faction .. tier, pos + Vector3.new(math.cos(a) * 200, 0, math.sin(a) * 200), ev, c.radius + 60)
		table.insert(ev.ships, s)
	end
	ev.left = n
	ev.note = n .. " crates"
	announce("📦 A wreck spilled its cargo " .. where(seg) .. "! Sail through the floating crates to haul them in.")
	return ev
end

-- who can scoop a floating crate now: sailors (from their hull, radius + pickShip) and swimmers (pickSwim)
local function crateTakers(pickSwim, pickShip)
	local takers = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root then
			local ship = R.ShipService.GetShipOf(pl)
			local reach, from = pickSwim, root.Position
			if ship and ship.root and R.ShipService.IsAboard(pl, ship) then
				reach, from = (ship.radius or 10) + pickShip, ship.root.Position
			elseif root.Position.Y > GameConfig.SeaLevel + 6 then
				from = nil -- on land / flying: no scooping
			end
			if from then
				table.insert(takers, { pl = pl, from = from, reach = reach })
			end
		end
	end
	return takers
end

local function crateTaker(takers, cr)
	for _, tk in ipairs(takers) do
		local dx, dz = tk.from.X - cr.x, tk.from.Z - cr.z
		if dx * dx + dz * dz <= tk.reach * tk.reach then
			return tk.pl
		end
	end
	return nil
end

local function bob(cr, t)
	local h = Waves.Height(cr.x, cr.z, t)
	cr.part.CFrame = CFrame.new(cr.x, GameConfig.SeaLevel + h + 1, cr.z) * CFrame.Angles(math.sin(t + cr.spin) * 0.15, cr.spin + t * 0.1, math.cos(t * 0.8 + cr.spin) * 0.15)
end

local function salvageStep(ev, t)
	local c = Cfg.Salvage
	local rw = c.crate[ev.tier] or c.crate[1]
	local takers = crateTakers(c.pickSwim, c.pickShip)
	for i = #ev.crates, 1, -1 do
		local cr = ev.crates[i]
		local got = crateTaker(takers, cr)
		if got then
			table.remove(ev.crates, i)
			local at = cr.part.Position
			cr.part:Destroy()
			giveReward(got, rw, at)
			ev.left -= 1
			ev.note = ev.left .. " crates"
			publish()
		else
			bob(cr, t)
		end
	end
	if ev.left <= 0 then
		finish("📦 Every crate of the wreck has been hauled in.")
	end
end

-- ===== Ships v3 N4: storm wrecks =====
-- An NPC ship a storm / whirlpool sank (ShipService.sink) spills Wreck.Crates[tier] crates of its own cargo; each one
-- rolls that ship's drop table at Wreck.CrateDrop and a share of its beli. Apart from the one-at-a-time Sea Event.
local NPCShipsCfg = require(Shared.Config.NPCShips)
local wrecks = {}

function SE.Wreck(pos, def)
	local W = NPCShipsCfg.Wreck
	local n = W.Crates[def.tier] or W.Crates[1]
	local folder = Instance.new("Folder")
	folder.Name = "StormWreck"
	local wr = { crates = {}, untilT = os.clock() + W.Life, def = def, n = n, folder = folder }
	for i = 1, n do
		local a = math.random() * math.pi * 2
		local r = (0.3 + 0.7 * math.sqrt(math.random())) * W.Radius
		local at = Vector3.new(pos.X + math.cos(a) * r, GameConfig.SeaLevel, pos.Z + math.sin(a) * r)
		local p = crate(at, i)
		p.Name = "WreckCrate"
		p.Parent = folder
		table.insert(wr.crates, { part = p, x = at.X, z = at.Z, spin = math.random() * 6 })
	end
	folder.Parent = workspace
	table.insert(wrecks, wr)
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root and (root.Position - pos).Magnitude <= W.Notify then
			R.PlayerService.Notify(pl, "⛈ The storm sank a " .. def.name .. "! Its cargo is floating free: sail through the crates", "good")
		end
	end
	return wr
end

-- 0.1.281 (Ship Home H3): a sunk player ship's Treasure Chest spills into crates; each crate carries its own load
-- { beli, items = { bag entries } } (ShipHomeService.Spill). Anyone can take them, the captain included
function SE.Spill(pos, loads, shipName)
	local HC = GameConfig.ShipHome
	local folder = Instance.new("Folder")
	folder.Name = "TreasureSpill"
	local wr = { crates = {}, untilT = os.clock() + HC.SpillLife, folder = folder, spill = true }
	for i, load in ipairs(loads) do
		local a = math.random() * math.pi * 2
		local r = (0.3 + 0.7 * math.sqrt(math.random())) * HC.SpillRadius
		local at = Vector3.new(pos.X + math.cos(a) * r, GameConfig.SeaLevel, pos.Z + math.sin(a) * r)
		local p = crate(at, i * 3 + 1) -- a box crate, never a barrel
		p.Name = "TreasureCrate"
		p.Color = Color3.fromRGB(150, 96, 52)
		p.Parent = folder
		table.insert(wr.crates, { part = p, x = at.X, z = at.Z, spin = math.random() * 6, load = load })
	end
	folder.Parent = workspace
	table.insert(wrecks, wr)
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root and (root.Position - pos).Magnitude <= NPCShipsCfg.Wreck.Notify then
			R.PlayerService.Notify(pl, "💰 The " .. shipName .. " went down: treasure floats free nearby!", "good")
		end
	end
	return wr
end

-- a treasure crate: its coins + items into the taker's bag; what does not fit stays in the crate (false)
local function takeLoad(pl, cr)
	local load = cr.load
	if load.beli and load.beli > 0 then
		R.PlayerService.AddBeli(pl, load.beli)
		R.PlayerService.Notify(pl, "💰 +" .. load.beli .. " Doubloons from the treasure", "good")
		load.beli = 0
	end
	for i = #load.items, 1, -1 do
		if R.ShipHomeService.GiveEntry(pl, load.items[i]) then
			table.remove(load.items, i)
		else
			return false
		end
	end
	return true
end

local function wreckStep(t)
	local W = NPCShipsCfg.Wreck
	if #wrecks == 0 then
		return
	end
	local takers = crateTakers(W.PickSwim, W.Pick)
	local now = os.clock()
	for wi = #wrecks, 1, -1 do
		local wr = wrecks[wi]
		local def = wr.def
		for i = #wr.crates, 1, -1 do
			local cr = wr.crates[i]
			local got = crateTaker(takers, cr)
			if got and cr.load then
				if takeLoad(got, cr) then
					table.remove(wr.crates, i)
					cr.part:Destroy()
				else
					bob(cr, t)
				end
			elseif got then
				table.remove(wr.crates, i)
				local at = cr.part.Position
				cr.part:Destroy()
				local b = def.beli or { 0, 0 }
				R.MonsterService.RollDrops(got, { drops = def.drops, beli = { math.floor(b[1] / wr.n), math.floor(b[2] / wr.n) } }, W.CrateDrop, at)
			else
				bob(cr, t)
			end
		end
		if #wr.crates == 0 or now >= wr.untilT then
			wr.folder:Destroy()
			table.remove(wrecks, wi)
		end
	end
end

-- ===== Camp (0.1.73): pirates dug in on a sandbar; shell their gun towers from your ship =====
local function part(parent, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanQuery, p.CanTouch = true, false, false
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = mat or Enum.Material.Wood
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local WOOD, WOOD_D = Color3.fromRGB(128, 92, 58), Color3.fromRGB(88, 62, 40)
local function buildTower(parent, at)
	local m = Instance.new("Model")
	m.Name = "CampGunTower"
	local y = at.Y
	for _, o in ipairs({ { -3, -3 }, { 3, -3 }, { -3, 3 }, { 3, 3 } }) do -- stilts
		part(m, Vector3.new(1.2, 9, 1.2), CFrame.new(at.X + o[1], y + 4.5, at.Z + o[2]), WOOD_D)
	end
	part(m, Vector3.new(9, 1, 9), CFrame.new(at.X, y + 9.5, at.Z), WOOD, Enum.Material.WoodPlanks)
	for i = 0, 3 do -- a low rail of logs
		local a = i * math.pi / 2
		part(m, Vector3.new(9, 1.4, 0.8), CFrame.new(at.X, y + 10.7, at.Z) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 4.1), WOOD_D)
	end
	local gun = part(m, Vector3.new(5, 1.6, 1.6), CFrame.new(at.X, y + 11.4, at.Z) * CFrame.Angles(0, math.random() * 6.28, 0), Color3.fromRGB(45, 45, 52), Enum.Material.Metal, Enum.PartType.Cylinder)
	gun.Name = "Gun"
	part(m, Vector3.new(1.8, 2.2, 1.8), CFrame.new(at.X + 2.6, y + 11.1, at.Z + 2.6), Color3.fromRGB(110, 70, 40), Enum.Material.Wood, Enum.PartType.Cylinder).CFrame = CFrame.new(at.X + 2.6, y + 11.1, at.Z + 2.6) * CFrame.Angles(0, 0, math.pi / 2)
	-- HP bar over the tower
	local bb = Instance.new("BillboardGui")
	bb.Size, bb.StudsOffsetWorldSpace, bb.AlwaysOnTop, bb.MaxDistance = UDim2.fromOffset(110, 12), Vector3.new(0, 15, 0), true, 450
	bb.Adornee = gun
	local back = Instance.new("Frame")
	back.Size, back.BackgroundColor3, back.BorderSizePixel = UDim2.fromScale(1, 1), Color3.fromRGB(20, 18, 22), 0
	back.Parent = bb
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size, fill.BackgroundColor3, fill.BorderSizePixel = UDim2.fromScale(1, 1), Color3.fromRGB(235, 80, 60), 0
	fill.Parent = back
	bb.Parent = m
	m.PrimaryPart = gun
	m.Parent = parent
	return m, fill, gun
end

local function startCamp(pos, seg, tier)
	local c = Cfg.Camp
	local ev = { kind = "Camp", name = c.name, ships = {}, towers = {}, hitters = {}, tier = tier }
	local folder = Instance.new("Folder")
	folder.Name = "SeaEventCamp"
	local sea = GameConfig.SeaLevel
	local r = c.sandRadius
	local center = Vector3.new(pos.X, sea, pos.Z)
	-- the sandbar: a low disc of sand with a wet rim, a palisade, two tents and a black flag
	part(folder, Vector3.new(12, 2 * r, 2 * r), CFrame.new(center + Vector3.new(0, -4, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(226, 204, 150), Enum.Material.Sand, Enum.PartType.Cylinder)
	part(folder, Vector3.new(11, 2 * r + 10, 2 * r + 10), CFrame.new(center + Vector3.new(0, -5, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(176, 156, 112), Enum.Material.Sand, Enum.PartType.Cylinder)
	local top = sea + 2
	for i = 1, 22 do
		local a = i / 22 * math.pi * 2
		if i % 7 ~= 0 then -- gaps to land a boat in
			part(folder, Vector3.new(1.4, 6 + (i % 3), 1.4), CFrame.new(center.X + math.cos(a) * (r - 4), top + 3, center.Z + math.sin(a) * (r - 4)) * CFrame.Angles(0, -a, 0.08), WOOD_D)
		end
	end
	for _, o in ipairs({ { -10, 6 }, { 9, -9 } }) do
		part(folder, Vector3.new(8, 5, 9), CFrame.new(center.X + o[1], top + 2.5, center.Z + o[2]) * CFrame.Angles(0, o[1] * 0.1, 0), Color3.fromRGB(150, 120, 90), Enum.Material.Fabric, Enum.PartType.Wedge)
	end
	part(folder, Vector3.new(0.8, 18, 0.8), CFrame.new(center.X, top + 9, center.Z), WOOD_D)
	part(folder, Vector3.new(0.2, 4, 6), CFrame.new(center.X, top + 15.5, center.Z + 3.2), Color3.fromRGB(25, 22, 26), Enum.Material.Fabric)
	local n = c.towers[tier] or 3
	for i = 1, n do
		local a = i / n * math.pi * 2 + math.random() * 0.4
		local at = Vector3.new(center.X + math.cos(a) * r * 0.62, top, center.Z + math.sin(a) * r * 0.62)
		local m, fill, gun = buildTower(folder, at)
		table.insert(ev.towers, { model = m, fill = fill, gun = gun, x = at.X, z = at.Z, hp = c.towerHp[tier], max = c.towerHp[tier], nextShot = os.clock() + 3 + i })
	end
	folder.Parent = workspace
	ev.folder = folder
	ev.mobs = {} -- 0.1.74: a garrison you can land on and fight
	for _ = 1, c.garrisonCount[tier] or 0 do
		local a = math.random() * math.pi * 2
		local at = Vector3.new(center.X + math.cos(a) * r * 0.35, top, center.Z + math.sin(a) * r * 0.35)
		local mob = R.MonsterService.Spawn(c.garrison[tier] or c.garrison[1], at, { noRespawn = true })
		if mob then
			table.insert(ev.mobs, mob)
		end
	end
	ev.left = n
	ev.note = n .. " guns"
	announce("💣 Pirates fortified a sandbar " .. where(seg) .. "! Bring a ship and shell their gun towers.")
	return ev
end

local function towerDown(ev, tw, by)
	tw.dead = true
	Net.FX("Explosion", { pos = tw.gun.Position, radius = 24 }, tw.gun.Position, 700)
	for _, p in ipairs(tw.model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = false
			p.AssemblyLinearVelocity = Vector3.new(math.random(-30, 30), math.random(30, 60), math.random(-30, 30))
		elseif p:IsA("BillboardGui") then
			p:Destroy()
		end
	end
	ev.left -= 1
	ev.note = ev.left .. " guns"
	publish()
	if ev.left > 0 then
		return
	end
	local c = Cfg.Camp
	local rw = c.reward[ev.tier] or c.reward[1]
	local names = {}
	for pl in pairs(ev.hitters) do
		if pl.Parent then
			giveReward(pl, rw, ev.pos)
			pcall(R.RepService.Add, pl, c.rep)
			R.PlayerService.Notify(pl, "The pirate camp is silenced! Its stores are yours.", "good")
			table.insert(names, pl.DisplayName)
		end
	end
	finish("💣 The pirate camp was razed" .. (#names > 0 and (" by " .. table.concat(names, ", ")) or (by and (" by " .. by.DisplayName) or "")) .. "!")
end

-- ShipService impact(): a player's cannonball splash at `pos` (radius r). true = it hit a tower
function SE.CannonHit(pos, r, damage, player)
	local ev = current
	if not ev or ev.kind ~= "Camp" or ev.over then
		return false
	end
	local c = Cfg.Camp
	local hit = false
	for _, tw in ipairs(ev.towers) do
		if not tw.dead then
			local dx, dz = pos.X - tw.x, pos.Z - tw.z
			if dx * dx + dz * dz <= (r * 0.6 + c.hitPad) ^ 2 then
				hit = true
				ev.hitters[player] = true
				tw.hp -= damage
				tw.fill.Size = UDim2.fromScale(math.max(0, tw.hp / tw.max), 1)
				Net.FX("Damage", { pos = tw.gun.Position + Vector3.new(0, 4, 0), amount = math.floor(damage), kind = "cannon", src = player.UserId }, tw.gun.Position, 600)
				if tw.hp <= 0 then
					towerDown(ev, tw, player)
					if ev.over then
						break
					end
				end
			end
		end
	end
	return hit
end

-- 0.1.74: a player who landed on the camp swings at a tower's stilts (CombatService "Swing" at the air)
function SE.MeleeHit(player, from, dir, range, atk)
	local ev = current
	if not ev or ev.kind ~= "Camp" or ev.over then
		return
	end
	for _, tw in ipairs(ev.towers) do
		if not tw.dead then
			local to = Vector3.new(tw.x - from.X, 0, tw.z - from.Z)
			if to.Magnitude <= range + 5 and (to.Magnitude < 1 or to.Unit:Dot(dir) > 0.3) then
				task.delay(0.2, function()
					if not tw.dead and not ev.over then
						SE.CannonHit(Vector3.new(tw.x, 0, tw.z), 0, atk * Cfg.Camp.meleeMult, player)
					end
				end)
				return
			end
		end
	end
end

-- the towers shell the nearest player ship in range (not friends of the pirates)
local function campStep(ev)
	local c = Cfg.Camp
	local now = os.clock()
	for _, tw in ipairs(ev.towers) do
		if not tw.dead and now >= tw.nextShot then
			tw.nextShot = now + (c.fireEvery[ev.tier] or 5) * (0.85 + math.random() * 0.3)
			local best, bestD = nil, c.fireRange
			for _, s in pairs(R.ShipService.List()) do
				if s.owner and s.root and not s.sinking and not s.test and (s.owner:GetAttribute("RepTier_Pirate") or 0) < 1 then
					local d = Vector2.new(s.root.Position.X - tw.x, s.root.Position.Z - tw.z).Magnitude
					if d < bestD then
						best, bestD = s, d
					end
				end
			end
			if best then
				local from = tw.gun.Position
				tw.gun.CFrame = CFrame.lookAt(from, Vector3.new(best.root.Position.X, from.Y, best.root.Position.Z)) * CFrame.Angles(0, math.pi / 2, 0)
				R.ShipService.FireAt(from, best, c.fireDamage[ev.tier] or 45)
			end
		end
	end
end

function SE.Begin(kind)
	if current then
		finish(nil)
	end
	local pos, seg, tier = R.ShipService.EventSpot()
	kind = kind or Cfg.Kinds[math.random(#Cfg.Kinds)]
	local ev = kind == "Convoy" and startConvoy(pos, seg, tier) or kind == "Camp" and startCamp(pos, seg, tier) or startSalvage(pos, seg, tier)
	nextId += 1
	ev.id, ev.pos, ev.endsAt = nextId, pos, workspace:GetServerTimeNow() + Cfg.Duration
	current = ev
	publish()
	return ev
end

-- 0.1.129 council: the running sea event (nil = none), so the Elder Tides call no second one
function SE.Current()
	return current
end

function SE.End()
	if current then
		finish("The sea event is over.")
		return true
	end
	return false
end

function SE.Start()
	publish()
	task.spawn(function()
		restUntil = os.clock() + Cfg.FirstAfter
		while true do
			task.wait(0.2)
			local okW, errW = pcall(wreckStep, workspace:GetServerTimeNow())
			if not okW then
				warn("[SeaEventService] wreck:", errW)
			end
			local ok, err = pcall(function()
				local ev = current
				if ev then
					local t = workspace:GetServerTimeNow()
					if ev.kind == "Salvage" then
						salvageStep(ev, t)
					elseif ev.kind == "Camp" then
						campStep(ev)
					elseif ev.kind == "Convoy" and not R.ShipService.Alive(ev.merchant) and not ev.over then
						finish(nil) -- despawned some other way
					end
					if current == ev and t >= ev.endsAt then
						finish("⌛ The " .. ev.name .. " is over.")
					end
				elseif os.clock() >= restUntil and #Players:GetPlayers() > 0 then
					SE.Begin()
				end
			end)
			if not ok then
				warn("[SeaEventService]", err)
				pcall(finish, nil)
				current = nil
				restUntil = os.clock() + 60
				publish()
			end
		end
	end)
end

return SE
