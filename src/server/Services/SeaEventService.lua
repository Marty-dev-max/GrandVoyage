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
		ev.folder:Destroy() -- the crates left
	end
	-- leftover event ships sail off after a beat (a sinking one despawns by itself)
	task.delay(20, function()
		for _, s in ipairs(ev.ships) do
			if R.ShipService.Alive(s) then
				R.ShipService.Despawn(s)
			end
		end
	end)
	publish()
end

local function giveReward(pl, rw, pos)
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

local function salvageStep(ev, t)
	local c = Cfg.Salvage
	local rw = c.crate[ev.tier] or c.crate[1]
	local takers = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root then
			local ship = R.ShipService.GetShipOf(pl)
			local reach, from = c.pickSwim, root.Position
			if ship and ship.root and R.ShipService.IsAboard(pl, ship) then
				reach, from = (ship.radius or 10) + c.pickShip, ship.root.Position
			elseif root.Position.Y > GameConfig.SeaLevel + 6 then
				from = nil -- on land / flying: no scooping
			end
			if from then
				table.insert(takers, { pl = pl, from = from, reach = reach })
			end
		end
	end
	for i = #ev.crates, 1, -1 do
		local cr = ev.crates[i]
		local got
		for _, tk in ipairs(takers) do
			local dx, dz = tk.from.X - cr.x, tk.from.Z - cr.z
			if dx * dx + dz * dz <= tk.reach * tk.reach then
				got = tk.pl
				break
			end
		end
		if got then
			table.remove(ev.crates, i)
			local at = cr.part.Position
			cr.part:Destroy()
			giveReward(got, rw, at)
			ev.left -= 1
			ev.note = ev.left .. " crates"
			publish()
		else
			local h = Waves.Height(cr.x, cr.z, t)
			cr.part.CFrame = CFrame.new(cr.x, GameConfig.SeaLevel + h + 1, cr.z) * CFrame.Angles(math.sin(t + cr.spin) * 0.15, cr.spin + t * 0.1, math.cos(t * 0.8 + cr.spin) * 0.15)
		end
	end
	if ev.left <= 0 then
		finish("📦 Every crate of the wreck has been hauled in.")
	end
end

function SE.Begin(kind)
	if current then
		finish(nil)
	end
	local pos, seg, tier = R.ShipService.EventSpot()
	kind = kind or Cfg.Kinds[math.random(#Cfg.Kinds)]
	local ev = kind == "Convoy" and startConvoy(pos, seg, tier) or startSalvage(pos, seg, tier)
	nextId += 1
	ev.id, ev.pos, ev.endsAt = nextId, pos, workspace:GetServerTimeNow() + Cfg.Duration
	current = ev
	publish()
	return ev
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
			local ok, err = pcall(function()
				local ev = current
				if ev then
					local t = workspace:GetServerTimeNow()
					if ev.kind == "Salvage" then
						salvageStep(ev, t)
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
