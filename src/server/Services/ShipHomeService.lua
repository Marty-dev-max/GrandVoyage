-- ShipHomeService (0.1.281, owner: Ship Home H3, docs/Plan-Ships-v3.md sec 11): the Treasure Chest in a Captain's
-- Cabin. One chest per ship slot: p.shipChests["<slot>"] = { beli = n, items = { bag entries } }. Whole bag entries
-- move (refine, cards, ascend steps, crew contracts kept). Only the captain, aboard their own ship, beside the chest.
-- A sunk ship spills SpillPct of it into floating crates anyone can sail or swim through (SeaEventService.Spill); the
-- rest stays in the chest.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local ItemDB = require(Shared.Modules.ItemDB)
local GameConfig = require(Shared.Config.GameConfig)

local SH = {}
local R
local cfg = GameConfig.ShipHome

function SH.Init(registry)
	R = registry
end

local function chestOf(p, slot, make)
	if type(p.shipChests) ~= "table" then
		if not make then
			return nil
		end
		p.shipChests = {}
	end
	local key = tostring(slot)
	local c = p.shipChests[key]
	if type(c) ~= "table" and make then
		c = { beli = 0, items = {} }
		p.shipChests[key] = c
	end
	if type(c) == "table" then
		c.beli = math.max(0, math.floor(tonumber(c.beli) or 0))
		c.items = type(c.items) == "table" and c.items or {}
	end
	return c
end
SH.ChestOf = chestOf

-- the captain beside the chest of the ship they sail: returns the ship and its chest, or nil + why
local function atChest(player)
	local ship = R.ShipService.GetShipOf(player)
	if not ship or not ship.slot or ship.sinking or not (ship.model and ship.model.Parent) then
		return nil, nil, "Board your own ship first"
	end
	local part = ship.model:FindFirstChild("TreasureChest", true)
	local root = R.PlayerService.Root(player)
	if not part or not root then
		return nil, nil, "This ship has no Captain's Cabin"
	end
	if (root.Position - part.Position).Magnitude > cfg.ChestReach then
		return nil, nil, "Walk to the Treasure Chest"
	end
	local p = R.DataService.Get(player)
	if not p then
		return nil, nil, "Still loading"
	end
	return ship, chestOf(p, ship.slot, true)
end

-- the chest prompt (ShipService): the captain opens it
function SH.Open(player, ship)
	if ship.owner ~= player then
		R.PlayerService.Notify(player, "Only the captain opens the Treasure Chest", "bad")
		return
	end
	local _, chest, why = atChest(player)
	if not chest then
		R.PlayerService.Notify(player, why, "bad")
		return
	end
	R.PlayerService.MarkDirty(player)
	Net.Push(player, "OpenPanel", { name = "ShipChest", args = { slot = ship.slot, name = ship.model:GetAttribute("ShipName") } })
end

local function stacks(def)
	return ItemDB.IsStackable(def)
end

local function store(player, data)
	if type(data) ~= "table" or type(data.uid) ~= "string" then
		return false, "bad request"
	end
	local _, chest, why = atChest(player)
	if not chest then
		return false, why
	end
	local p = R.DataService.Get(player)
	local idx, e
	for i, x in ipairs(p.inventory) do
		if x.uid == data.uid then
			idx, e = i, x
			break
		end
	end
	if not e then
		return false, "Not in your bag"
	end
	if R.InventoryService.IsEquipped(p, e.uid) then
		return false, "Take it off first"
	end
	local def = ItemDB.Get(e.id)
	if not def then
		return false, "Unknown item"
	end
	local have = e.qty or 1
	local qty = math.clamp(math.floor(tonumber(data.qty) or have), 1, have)
	local into
	if stacks(def) then
		for _, c in ipairs(chest.items) do
			if c.id == e.id then
				into = c
				break
			end
		end
	end
	if not into and #chest.items >= cfg.ChestStacks then
		return false, "The chest is full (" .. cfg.ChestStacks .. " stacks)"
	end
	if qty >= have then
		table.remove(p.inventory, idx)
		if into then
			into.qty = (into.qty or 1) + have
		else
			table.insert(chest.items, e)
		end
	else
		e.qty = have - qty
		if into then
			into.qty = (into.qty or 1) + qty
		else
			table.insert(chest.items, { uid = R.DataService.NewUid(), id = e.id, qty = qty, got = e.got })
		end
	end
	R.PlayerService.MarkDirty(player)
	return true, "Stored " .. qty .. "x " .. def.name
end

-- a bag entry into a player's bag (chest -> bag, crate -> bag); false when the bag is full
function SH.GiveEntry(player, e)
	local p = R.DataService.Get(player)
	local def = p and ItemDB.Get(e.id)
	if not def then
		return false
	end
	if stacks(def) then
		return R.InventoryService.AddItem(player, e.id, e.qty or 1)
	end
	if #p.inventory >= GameConfig.InventorySlots then
		R.PlayerService.Notify(player, "Inventory full!", "bad")
		return false
	end
	local copy = table.clone(e)
	copy.uid = R.DataService.NewUid() -- crates cross between players: always a fresh uid in the new bag
	table.insert(p.inventory, copy)
	R.PlayerService.MarkDirty(player)
	return true
end

local function take(player, data)
	if type(data) ~= "table" or type(data.uid) ~= "string" then
		return false, "bad request"
	end
	local _, chest, why = atChest(player)
	if not chest then
		return false, why
	end
	local idx, e
	for i, x in ipairs(chest.items) do
		if x.uid == data.uid then
			idx, e = i, x
			break
		end
	end
	if not e then
		return false, "Not in the chest"
	end
	local def = ItemDB.Get(e.id)
	local have = e.qty or 1
	local qty = math.clamp(math.floor(tonumber(data.qty) or have), 1, have)
	local part = qty >= have and e or { uid = e.uid, id = e.id, qty = qty, got = e.got }
	if not SH.GiveEntry(player, part) then
		return false, "Your bag is full"
	end
	if qty >= have then
		table.remove(chest.items, idx)
	else
		e.qty = have - qty
	end
	R.PlayerService.MarkDirty(player)
	return true, "Took " .. qty .. "x " .. (def and def.name or e.id)
end

local function coins(player, data)
	local amount = type(data) == "table" and math.floor(tonumber(data.amount) or 0) or 0
	if amount == 0 or amount ~= amount or math.abs(amount) > 1e12 then
		return false, "bad amount"
	end
	local _, chest, why = atChest(player)
	if not chest then
		return false, why
	end
	if amount > 0 then
		if not R.PlayerService.AddBeli(player, -amount) then
			return false, "Not enough Doubloons"
		end
		chest.beli += amount
	else
		if chest.beli < -amount then
			return false, "The chest holds only " .. chest.beli
		end
		chest.beli += amount
		R.PlayerService.AddBeli(player, -amount)
	end
	R.PlayerService.MarkDirty(player)
	return true
end

-- the ship sank: SpillPct of the chest floats free in crates around the wreck (each stack loses about that share,
-- each single item goes with that chance); the rest stays in the chest for the next launch
function SH.Spill(ship)
	local owner = ship.owner
	if not (owner and owner.Parent and ship.slot) then
		return
	end
	local p = R.DataService.Get(owner)
	local chest = p and chestOf(p, ship.slot, false)
	if not chest then
		return
	end
	local rng = Random.new()
	local out = {}
	for i = #chest.items, 1, -1 do
		local e = chest.items[i]
		local def = ItemDB.Get(e.id)
		if def and stacks(def) then
			local n = math.floor((e.qty or 1) * cfg.SpillPct + rng:NextNumber())
			if n > 0 then
				table.insert(out, { uid = "", id = e.id, qty = n, got = e.got })
				e.qty = (e.qty or 1) - n
				if e.qty <= 0 then
					table.remove(chest.items, i)
				end
			end
		elseif rng:NextNumber() < cfg.SpillPct then
			table.insert(out, table.remove(chest.items, i))
		end
	end
	local beli = math.floor(chest.beli * cfg.SpillPct)
	chest.beli -= beli
	if #out == 0 and beli <= 0 then
		return
	end
	R.PlayerService.MarkDirty(owner)
	local nCrates = math.clamp(#out, cfg.SpillCrates[1], cfg.SpillCrates[2])
	local loads = {}
	for k = 1, nCrates do
		loads[k] = { beli = math.floor(beli / nCrates) + (k == 1 and beli % nCrates or 0), items = {} }
	end
	for i, e in ipairs(out) do
		table.insert(loads[(i - 1) % nCrates + 1].items, e)
	end
	local name = ship.model and ship.model:GetAttribute("ShipName") or "ship"
	pcall(R.SeaEventService.Spill, ship.root.Position, loads, name)
	R.PlayerService.Notify(owner, "💰 Part of your treasure floats free where the " .. name .. " went down: get there first!", "bad")
end

function SH.Start()
	Net.Handle("ChestStore", store, 0.15)
	Net.Handle("ChestTake", take, 0.15)
	Net.Handle("ChestCoins", coins, 0.3)
end

return SH
