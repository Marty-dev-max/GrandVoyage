-- ShipHomeService (0.1.281, owner: Ship Home H3 + H4, docs/Plan-Ships-v3.md sec 11): the ship's own stores.
-- H3 Treasure Chest (Captain's Cabin): p.shipChests["<slot>"] = { beli = n, items = { bag entries } }, ChestStacks
-- stacks of anything. A sunk ship spills SpillPct of it into floating crates anyone can sail or swim through
-- (SeaEventService.Spill); the rest stays in the chest.
-- H4 Cargo Hold (0.1.283): p.shipHolds["<slot>"] = { items = { bag entries } }, three shelves by ItemDB.HoldCategory
-- (food = the N5 Larder, powder = Gunpowder / ammo / bombs, arms = weapons), GameConfig.ShipHome.Hold stacks each.
-- Never spills. Chain / Bomb Shot take their Gunpowder from here first (ShipService fireMain: HoldCount / HoldTake).
-- Who is below deck: the character attribute InHold (set here; Swim / Underwater skip the sea while it is on).
-- Whole bag entries move (refine, cards, ascend steps, crew contracts kept). Only the captain, aboard their own ship.
-- 0.1.287 (Ships v3 N5) the Larder = the hold's Provisions shelf, on EVERY ship (no Cargo Hold needed): the captain
-- opens it anywhere aboard (LARDER button by the morale bar -> "OpenLarder"; HoldStore / HoldTake with larder = true
-- move food only). SH.MealTick (ShipService slowTick): the crew (recruits aboard) eats the best cooked dish from it
-- every GameConfig.Galley.MealEvery s: morale + MealMorale[stars]; a bare larder = -Hungry. Ship attrs Larder (dishes
-- aboard) and MealAt (workspace:GetServerTimeNow() of the next meal; nil without crew) feed Controllers/SeaMorale.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local ItemDB = require(Shared.Modules.ItemDB)
local GameConfig = require(Shared.Config.GameConfig)
local Recipes = require(Shared.Config.Recipes)
local Recruits = require(Shared.Config.Recruits)

local SH = {}
local R
local cfg = GameConfig.ShipHome

local SHELF_NAME = { food = "Provisions", powder = "Powder & Shot", arms = "Arms" }

function SH.Init(registry)
	R = registry
end

-- which = "chest" (default) or "hold"
local function chestOf(p, slot, make, which)
	local key = which == "hold" and "shipHolds" or "shipChests"
	if type(p[key]) ~= "table" then
		if not make then
			return nil
		end
		p[key] = {}
	end
	local k = tostring(slot)
	local c = p[key][k]
	if type(c) ~= "table" and make then
		c = { beli = 0, items = {} }
		p[key][k] = c
	end
	if type(c) == "table" then
		c.beli = math.max(0, math.floor(tonumber(c.beli) or 0))
		c.items = type(c.items) == "table" and c.items or {}
	end
	return c
end
SH.ChestOf = chestOf

-- N7: a lost mutiny - the mutineers row off with this share of the ship's Treasure Chest coins. Returns how many.
function SH.TakePurse(player, ship, share)
	local p = R.DataService.Get(player)
	local chest = p and ship and ship.slot and chestOf(p, ship.slot, false)
	if not chest or chest.beli <= 0 then
		return 0
	end
	local n = math.floor(chest.beli * math.clamp(share or 0, 0, 1))
	chest.beli -= n
	R.PlayerService.MarkDirty(player)
	return n
end

local function holdBox(ship)
	local box = ship and ship.holdBox
	return box and box.Parent and box or nil
end

-- inside the room box (a little slack at the walls; up to the ceiling, not the deck above it)
local function insideBox(box, pos, pad)
	local rel = box.CFrame:PointToObjectSpace(pos)
	local s = box.Size / 2
	return math.abs(rel.X) <= s.X + pad and math.abs(rel.Z) <= s.Z + pad and rel.Y >= -s.Y - 3 and rel.Y <= s.Y + 0.5
end

-- the captain beside the chest / down in the hold of the ship they sail: returns the ship and its store, or nil + why
local function atBox(player, which)
	local ship = R.ShipService.GetShipOf(player)
	if not ship or not ship.slot or ship.sinking or not (ship.model and ship.model.Parent) then
		return nil, nil, "Board your own ship first"
	end
	local root = R.PlayerService.Root(player)
	local p = R.DataService.Get(player)
	if not root or not p then
		return nil, nil, "Still loading"
	end
	if which == "larder" then
		if R.ShipService.Under(player) ~= ship then
			return nil, nil, "Board your own ship first"
		end
		return ship, chestOf(p, ship.slot, true, "hold")
	elseif which == "hold" then
		local box = holdBox(ship)
		if not box then
			return nil, nil, "This ship has no Cargo Hold"
		end
		if not insideBox(box, root.Position, 1) then
			return nil, nil, "Go below deck to the stores"
		end
	else
		local part = ship.model:FindFirstChild("TreasureChest", true)
		if not part then
			return nil, nil, "This ship has no Captain's Cabin"
		end
		if (root.Position - part.Position).Magnitude > cfg.ChestReach then
			return nil, nil, "Walk to the Treasure Chest"
		end
	end
	return ship, chestOf(p, ship.slot, true, which)
end

local function openBox(player, ship, which)
	if ship.owner ~= player then
		R.PlayerService.Notify(player, which == "hold" and "Only the captain opens the ship's stores" or "Only the captain opens the Treasure Chest", "bad")
		return
	end
	local _, chest, why = atBox(player, which)
	if not chest then
		R.PlayerService.Notify(player, why, "bad")
		return
	end
	R.PlayerService.MarkDirty(player)
	Net.Push(player, "OpenPanel", { name = which == "hold" and "ShipHold" or "ShipChest", args = { slot = ship.slot, name = ship.model:GetAttribute("ShipName") } })
end

-- the chest prompt (ShipService): the captain opens it
function SH.Open(player, ship)
	openBox(player, ship, "chest")
end

-- the stores prompt down in the Cargo Hold
function SH.OpenHold(player, ship)
	openBox(player, ship, "hold")
end

local function stacks(def)
	return ItemDB.IsStackable(def)
end

local function store(player, data, which)
	if type(data) ~= "table" or type(data.uid) ~= "string" then
		return false, "bad request"
	end
	local _, chest, why = atBox(player, which)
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
	local cat = which ~= "chest" and ItemDB.HoldCategory(e.id)
	if which == "hold" and not cat then
		return false, "That isn't ship's stores: keep it in the Treasure Chest"
	elseif which == "larder" and cat ~= "food" then
		return false, "Only food goes in the larder"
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
	if not into then
		if cat then
			local used = 0
			for _, c in ipairs(chest.items) do
				if ItemDB.HoldCategory(c.id) == cat then
					used += 1
				end
			end
			if used >= (cfg.Hold[cat] or 0) then
				return false, "The " .. SHELF_NAME[cat] .. " shelf is full (" .. cfg.Hold[cat] .. " stacks)"
			end
		elseif #chest.items >= cfg.ChestStacks then
			return false, "The chest is full (" .. cfg.ChestStacks .. " stacks)"
		end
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

local function take(player, data, which)
	if type(data) ~= "table" or type(data.uid) ~= "string" then
		return false, "bad request"
	end
	local _, chest, why = atBox(player, which)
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
	if not e or (which == "larder" and ItemDB.HoldCategory(e.id) ~= "food") then
		return false, which == "chest" and "Not in the chest" or "Not in the hold"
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
	local _, chest, why = atBox(player, "chest")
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

-- ===== the Cargo Hold's powder (ShipService fireMain) =====
local function holdOf(player, ship)
	if not (ship and ship.owner == player and ship.slot) then
		return nil
	end
	local p = R.DataService.Get(player)
	return p and chestOf(p, ship.slot, false, "hold")
end

function SH.HoldCount(player, ship, id)
	local hold = holdOf(player, ship)
	local n = 0
	for _, e in ipairs(hold and hold.items or {}) do
		if e.id == id then
			n += e.qty or 1
		end
	end
	return n
end

-- takes up to `want` of id out of the hold; returns how many it took
function SH.HoldTake(player, ship, id, want)
	local hold = holdOf(player, ship)
	local got = 0
	if not hold then
		return 0
	end
	for i = #hold.items, 1, -1 do
		local e = hold.items[i]
		if got >= want then
			break
		end
		if e.id == id then
			local n = math.min(e.qty or 1, want - got)
			got += n
			e.qty = (e.qty or 1) - n
			if e.qty <= 0 then
				table.remove(hold.items, i)
			end
		end
	end
	if got > 0 then
		R.PlayerService.MarkDirty(player)
	end
	return got
end

-- ===== 0.1.287 N5: the Larder =====
local GC = GameConfig.Galley

-- 1-3 for a cooked dish (Config/Recipes: <id> / <id>_2 / <id>_3), nil for anything else (raw food is for the stove)
local function dishStars(id)
	local base, st = string.match(id, "^(.-)_(%d)$")
	if base and Recipes.ById[base] then
		return math.clamp(tonumber(st) or 1, 1, 3)
	end
	return Recipes.ById[id] and 1 or nil
end
SH.DishStars = dishStars

-- dishes in the larder, and the best one (most stars)
local function larderDishes(hold)
	local n, best, bestStars = 0, nil, 0
	for _, e in ipairs(hold and hold.items or {}) do
		local st = dishStars(e.id)
		if st then
			n += e.qty or 1
			if st > bestStars then
				best, bestStars = e, st
			end
		end
	end
	return n, best, bestStars
end

function SH.OpenLarder(player)
	local ship = R.ShipService.GetShipOf(player)
	if not ship or not ship.slot or ship.sinking then
		return false, "Launch your ship first"
	end
	local _, chest, why = atBox(player, "larder")
	if not chest then
		return false, why
	end
	R.PlayerService.MarkDirty(player)
	Net.Push(player, "OpenPanel", { name = "ShipHold", args = { slot = ship.slot, name = ship.model:GetAttribute("ShipName"), larder = true } })
	return true
end

local function tellAboard(ship, text, kind)
	for _, pl in ipairs(Players:GetPlayers()) do
		if R.ShipService.Under(pl) == ship then
			R.PlayerService.Notify(pl, text, kind)
		end
	end
end

-- take one dish out of the larder: the sailor's favourite (base id) if there is one, else the best; nil when bare
local function takeDish(hold, fav)
	local pick, pickStars, isFav = nil, 0, false
	for _, e in ipairs(hold.items) do
		local st = dishStars(e.id)
		if st then
			local base = string.match(e.id, "^(.-)_%d$") or e.id
			local f = fav ~= nil and base == fav
			if (f and not isFav) or (f == isFav and st > pickStars) then
				pick, pickStars, isFav = e, st, f
			end
		end
	end
	if not pick then
		return nil
	end
	pick.qty = (pick.qty or 1) - 1
	if pick.qty <= 0 then
		table.remove(hold.items, table.find(hold.items, pick))
	end
	return pick.id, pickStars, isFav
end

-- N6 meal time: each sailor on the ship eats one dish (favourite first) -> loyalty (Recruits.Loyalty Star / Favorite,
-- Hungry when the larder ran out). Old unnamed deckhands share one dish. Returns dishes eaten, best stars, how many
-- went hungry, names who got their favourite, and whether a 3-star dish was served (a Feast deed).
function SH.ServeMeal(owner, hold)
	local L = Recruits.Loyalty
	local eaters = R.RecruitService.Aboard(owner, true)
	local eaten, top, hungry, favs, feast = 0, 0, 0, {}, false
	for _, r in ipairs(eaters) do
		local id, st, fav = takeDish(hold, Recruits.FavDish(r))
		if id then
			eaten += 1
			top = math.max(top, st)
			feast = feast or st >= 3
			R.RecruitService.Loyalty(owner, r, (L.Star[st] or 1) + (fav and L.Favorite or 0))
			if fav then
				table.insert(favs, r.name)
			end
		else
			hungry += 1
			R.RecruitService.Loyalty(owner, r, L.Hungry)
		end
	end
	if #eaters == 0 then
		local id, st = takeDish(hold, nil)
		if id then
			eaten, top = 1, st
		end
	end
	if eaten > 0 or hungry > 0 then
		R.PlayerService.MarkDirty(owner)
	end
	return eaten, top, hungry, favs, feast
end

-- N7: the consort fleet eats at the same table: one dish per ship (any, best first) -> that ship's loyalty
-- (Recruits.Fleet Fed + stars - 1, Hungry when the larder ran out). Returns fed, hungry.
function SH.FleetMeal(owner, hold)
	local F = Recruits.Fleet
	local fed, hungry = 0, 0
	for _, cs in ipairs(R.ShipService.FleetOf(owner)) do
		local id, st = takeDish(hold, nil)
		if id then
			fed += 1
			R.ShipService.FleetLoyalty(cs, F.Fed + st - 1)
		else
			hungry += 1
			R.ShipService.FleetLoyalty(cs, F.Hungry)
		end
	end
	if fed + hungry > 0 then
		R.PlayerService.MarkDirty(owner)
	end
	return fed, hungry
end

-- once a second per launched ship (ShipService slowTick)
function SH.MealTick(ship, now)
	if ship.npc or ship.test or ship.sinking or not ship.morale or not ship.slot or not ship.owner then
		return
	end
	local hold = holdOf(ship.owner, ship)
	local n = larderDishes(hold)
	if (ship.crewN or 0) <= 0 then
		ship.mealAt = nil
	else
		if not ship.mealAt then
			ship.mealAt = now + GC.MealEvery
			ship.model:SetAttribute("MealAt", workspace:GetServerTimeNow() + GC.MealEvery)
		end
		if now >= ship.mealAt then
			ship.mealAt = now + GC.MealEvery
			ship.model:SetAttribute("MealAt", workspace:GetServerTimeNow() + GC.MealEvery)
			local eaten, top, hungry, favs, feast = SH.ServeMeal(ship.owner, hold or { items = {} })
			n = larderDishes(hold)
			if eaten > 0 then
				local gain = (GC.MealMorale[top] or GC.MealMorale[1]) - (hungry > 0 and GC.Hungry or 0)
				ship.morale = math.clamp(ship.morale + gain, 0, 100)
				ship.model:SetAttribute("Morale", math.floor(ship.morale))
				tellAboard(ship, "The crew sits down to supper: " .. eaten .. (eaten == 1 and " dish" or " dishes") .. " eaten ("
					.. (gain >= 0 and "+" or "") .. gain .. " morale)" .. (#favs > 0 and ("  " .. table.concat(favs, ", ") .. " got their favourite!") or "")
					.. (hungry > 0 and ("  " .. hungry .. " went hungry") or ""), hungry > 0 and "info" or "good")
				if feast then
					R.RecruitService.Ideal(ship.owner, "Feast")
				end
			else
				ship.morale = math.max(0, ship.morale - GC.Hungry)
				ship.model:SetAttribute("Morale", math.floor(ship.morale))
				tellAboard(ship, "The larder is bare: the crew goes hungry (-" .. GC.Hungry .. " morale). Stock it with cooked food.", "bad")
			end
			local fed, starved = SH.FleetMeal(ship.owner, hold or { items = {} })
			n = larderDishes(hold)
			if fed + starved > 0 then
				tellAboard(ship, "Your fleet: " .. fed .. " ship" .. (fed == 1 and "" or "s") .. " fed from the larder"
					.. (starved > 0 and (", " .. starved .. " went hungry") or ""), starved > 0 and "bad" or "good")
			end
		end
	end
	if ship.model:GetAttribute("Larder") ~= n then
		ship.model:SetAttribute("Larder", n)
	end
	if not ship.mealAt and ship.model:GetAttribute("MealAt") then
		ship.model:SetAttribute("MealAt", nil)
	end
end

-- ===== below deck =====
local function setInHold(char, on)
	if char and (char:GetAttribute("InHold") == true) ~= on then
		char:SetAttribute("InHold", on or nil)
	end
end

-- the hatch prompt: down the ladder (anyone aboard; only the captain opens the stores)
function SH.GoBelow(player, ship)
	local box = holdBox(ship)
	local root = R.PlayerService.Root(player)
	if not box or ship.sinking or not root or R.ShipService.Under(player) ~= ship then
		return
	end
	if insideBox(box, root.Position, 1) then
		return SH.GoUp(player, ship)
	end
	local ladder = ship.model:FindFirstChild("HoldLadder", true)
	local cf = box.CFrame -- ship-aligned: local -Z = toward the bow
	local rel = ladder and cf:PointToObjectSpace(ladder.Position) or Vector3.zero
	local y = -box.Size.Y / 2 + 3
	local pos = cf:PointToWorldSpace(Vector3.new(rel.X, y, rel.Z + 2.2))
	R.PlayerService.TeleportTo(player, CFrame.lookAt(pos, cf:PointToWorldSpace(Vector3.new(rel.X, y, rel.Z + 8))))
	setInHold(player.Character, true)
end

-- the ladder prompt: back up through the hatch, on deck just astern of it
function SH.GoUp(player, ship)
	local box = holdBox(ship)
	local hatch = ship.model and ship.model:FindFirstChild("HoldHatch", true)
	if not box or not hatch then
		return
	end
	local cf = box.CFrame
	local h = cf:PointToObjectSpace(hatch.Position)
	local pos = cf:PointToWorldSpace(Vector3.new(h.X, h.Y + 3.2, h.Z + hatch.Size.Z / 2 + 2.2))
	R.PlayerService.TeleportTo(player, CFrame.lookAt(pos, pos + cf:VectorToWorldSpace(Vector3.new(0, 0, 1))))
	setInHold(player.Character, false)
end

-- the ship sank: SpillPct of the chest floats free in crates around the wreck (each stack loses about that share,
-- each single item goes with that chance); the rest stays in the chest for the next launch. The hold never spills.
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
	Net.Handle("ChestStore", function(pl, d)
		return store(pl, d, "chest")
	end, 0.15)
	Net.Handle("ChestTake", function(pl, d)
		return take(pl, d, "chest")
	end, 0.15)
	Net.Handle("ChestCoins", coins, 0.3)
	Net.Handle("HoldStore", function(pl, d)
		return store(pl, d, type(d) == "table" and d.larder == true and "larder" or "hold")
	end, 0.15)
	Net.Handle("HoldTake", function(pl, d)
		return take(pl, d, type(d) == "table" and d.larder == true and "larder" or "hold")
	end, 0.15)
	Net.Handle("OpenLarder", function(pl)
		return SH.OpenLarder(pl)
	end, 0.5)
	-- who is below deck (InHold): Swim / Underwater leave them dry even though the room sits under the waterline
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		for _, pl in ipairs(Players:GetPlayers()) do
			local char = pl.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root then
				local ship = R.ShipService.Under(pl)
				local box = holdBox(ship)
				setInHold(char, box ~= nil and not ship.sinking and insideBox(box, root.Position, 0.5))
			end
		end
	end)
end

return SH
