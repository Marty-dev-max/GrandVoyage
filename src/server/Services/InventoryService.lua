-- InventoryService: bag, equipment, consumables, card sockets, refining, NPC shop
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local Classes = require(Shared.Config.Classes).Classes
local MasteryCfg = require(Shared.Config.Mastery)
local Enchants = require(Shared.Config.Enchants)
local ItemDB = require(Shared.Modules.ItemDB)
local Formulas = require(Shared.Modules.Formulas)
local Net = require(Shared.Modules.Net)
local Affinity = require(Shared.Config.Affinity) -- U4 secret stock
local FactionShops = require(Shared.Config.FactionShops) -- O3 Black Market / Navy Commissary / Fence / Rogue Smith
local Hotbar = require(Shared.Modules.Hotbar) -- 0.1.207 Roblox-style hotbar (Hold / SetHotbar)

local Inv = {}
local R
local itemCooldowns = {}

-- 0.1.407 eat scene (owner: "เวลากินเนื้อเติมเลือด เราให้หยิบเนื้อขึ้นมากินตามขนาดของเนื้อที่กิน"): the food's own voxel
-- model (ItemModels.BuildHeld, the Bag look, feasts = a giant bone-in meat / fish) welded in the right fist; each bite
-- of its clip (AnimClips Food_Eat_S / _M / _L `bites`) takes blocks away and it is gone at the clip's end. The eater's
-- client plays the clip (it replicates); every client near adds crumbs, crunch and chewing faces (reliable FX
-- FoodEat, Controllers/FoodEat). The heal stays instant in UseItem, so this is only the show: an attack, a skill or a
-- dash puts the food away (the hand is needed), walking and being hit do not (the clip is upper body only).
local ItemModels = require(Shared.Modules.ItemModels)
local AnimClips = require(Shared.Config.AnimClips)
local eating = {} -- player -> { model }
local EAT_CANCEL = { Attack = true, Swing = true, CastSkill = true, ChannelStart = true, Dash = true }

local function stopEating(player)
	local e = eating[player]
	eating[player] = nil
	if e and e.model then
		e.model:Destroy()
	end
end

local function eatScene(player, def)
	local h = ItemModels.Held(def)
	local clipName = h and ("Food_Eat_" .. h.tier)
	local clip = clipName and AnimClips[clipName]
	local char = player.Character
	local hand = char and char:FindFirstChild("RightHand")
	if not (clip and hand) then
		return
	end
	stopEating(player)
	local bites = clip.bites or {}
	local m = ItemModels.BuildHeld(def, #bites)
	if not m then
		return
	end
	local grip = hand.CFrame * (h.bowl and ItemModels.BOWL_MOUNT or ItemModels.HAND_MOUNT)
	local vol, best = {}, nil -- the crumbs take the colour most of the food is
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			p.CFrame = grip * p.CFrame
			p.Anchored = false
			p.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = hand, p
			w.Parent = p
			if p:GetAttribute("Bite") then
				local k = p.Color:ToHex()
				vol[k] = (vol[k] or 0) + p.Size.X * p.Size.Y * p.Size.Z
				if not best or vol[k] > vol[best] then
					best = k
				end
			end
		end
	end
	m.Parent = char
	local e = { model = m }
	eating[player] = e
	for i, t in ipairs(bites) do
		task.delay(t, function()
			if eating[player] ~= e then
				return
			end
			for _, p in ipairs(m:GetChildren()) do
				if p:GetAttribute("Bite") == i then
					p:Destroy()
				end
			end
		end)
	end
	task.delay(clip.keys[#clip.keys].t, function()
		if eating[player] == e then
			stopEating(player)
		end
	end)
	Net.FX("FoodEat", { char = char, clip = clipName, bites = bites, color = best and Color3.fromHex(best) or nil }, hand.Position, 200)
end

function Inv.Init(registry)
	R = registry
end

local function profile(player)
	return R.DataService.Get(player)
end

function Inv.Count(player, id)
	local p = profile(player)
	local n = 0
	for _, e in ipairs(p.inventory) do
		if e.id == id then
			n += e.qty or 1
		end
	end
	return n
end

function Inv.AddItem(player, id, qty, extra)
	local p = profile(player)
	local def = ItemDB.Get(id)
	if not p or not def then
		return false
	end
	qty = qty or 1
	if ItemDB.IsStackable(def) then
		for _, e in ipairs(p.inventory) do
			if e.id == id then
				e.qty += qty
				e.got = os.time() -- trade lock for Pearl stalls restarts
				R.PlayerService.MarkDirty(player)
				return true
			end
		end
		if #p.inventory >= GameConfig.InventorySlots then
			R.PlayerService.Notify(player, "Inventory full!", "bad")
			return false
		end
		table.insert(p.inventory, { uid = R.DataService.NewUid(), id = id, qty = qty, got = os.time() })
	else
		for _ = 1, qty do
			if #p.inventory >= GameConfig.InventorySlots then
				R.PlayerService.Notify(player, "Inventory full!", "bad")
				return false
			end
			local entry = { uid = R.DataService.NewUid(), id = id, qty = 1, refine = 0, cards = {}, got = os.time() }
			if extra then
				entry.refine = extra.refine or 0
				entry.cards = extra.cards or {}
			end
			table.insert(p.inventory, entry)
		end
		if def.blade then -- v0.25.127 Index: the Blade Ledger remembers every blade you ever got
			p.index = p.index or {}
			p.index.blades = p.index.blades or {}
			p.index.blades[id] = true
		end
	end
	R.PlayerService.MarkDirty(player)
	return true
end

function Inv.IsEquipped(p, uid)
	for _, u in pairs(p.equipment) do
		if u == uid then
			return true
		end
	end
	return false
end

-- Remove by uid (never removes equipped items)
function Inv.RemoveUid(player, uid, qty)
	local p = profile(player)
	qty = qty or 1
	for i, e in ipairs(p.inventory) do
		if e.uid == uid then
			if Inv.IsEquipped(p, uid) then
				return false
			end
			if (e.qty or 1) < qty then
				return false
			end
			e.qty = (e.qty or 1) - qty
			if e.qty <= 0 then
				table.remove(p.inventory, i)
			end
			R.PlayerService.MarkDirty(player)
			return true
		end
	end
	return false
end

function Inv.RemoveItem(player, id, qty)
	if Inv.Count(player, id) < qty then
		return false
	end
	local p = profile(player)
	local left = qty
	for i = #p.inventory, 1, -1 do
		local e = p.inventory[i]
		if e.id == id and not Inv.IsEquipped(p, e.uid) then
			local take = math.min(left, e.qty or 1)
			e.qty = (e.qty or 1) - take
			left -= take
			if e.qty <= 0 then
				table.remove(p.inventory, i)
			end
			if left <= 0 then
				break
			end
		end
	end
	R.PlayerService.MarkDirty(player)
	return left <= 0
end

-- cost = { beli = 100, Wood = 2, ... }
function Inv.CanPay(player, cost)
	local p = profile(player)
	for k, v in pairs(cost) do
		if k == "beli" then
			if p.beli < v then
				return false, "Not enough Doubloons"
			end
		elseif Inv.Count(player, k) < v then
			local def = ItemDB.Get(k)
			return false, "Missing material: " .. (def and def.name or k)
		end
	end
	return true
end

function Inv.Pay(player, cost, mult)
	mult = mult or 1
	local ok, msg = Inv.CanPay(player, cost)
	if not ok then
		return false, msg
	end
	for k, v in pairs(cost) do
		if k == "beli" then
			R.PlayerService.AddBeli(player, -math.floor(v * mult))
		else
			Inv.RemoveItem(player, k, math.floor(v * mult))
		end
	end
	return true
end

-- 0.1.199-remake (owner): the Shipwright orders the materials you are short of (GameConfig.Ship.MaterialOrder).
-- quote = { lines = { { id, name, qty, unit, total } }, order = Doubloons for the ordered items, beli = the cost's own
-- Doubloons, total = both, have = your Doubloons, markup, blocked = name of an item that cannot be ordered }.
-- Prices come from the server's ItemDB only; the island is the one you stand on (OnIsland, set by AffinityService).
function Inv.OrderQuote(player, cost)
	local p = profile(player)
	local oc = GameConfig.Ship.MaterialOrder
	local island = player:GetAttribute("OnIsland")
	local ok, mult = pcall(R.AffinityService.PriceMult, player, island, "Shipwright")
	mult = ok and tonumber(mult) or 1
	local q = { lines = {}, order = 0, beli = math.max(0, math.floor(cost.beli or 0)), have = p and p.beli or 0, markup = oc.Markup }
	local keys = {}
	for k in pairs(cost) do
		if k ~= "beli" then
			table.insert(keys, k)
		end
	end
	table.sort(keys)
	for _, k in ipairs(keys) do
		local need = math.floor(cost[k]) - Inv.Count(player, k)
		if need > 0 then
			local def = ItemDB.Get(k)
			if not def or (def.price or 0) <= 0 or oc.NoOrder[k] then
				q.blocked = q.blocked or (def and def.name or k)
			else
				local unit = math.max(1, math.ceil(def.price * (1 + oc.Markup) * mult))
				table.insert(q.lines, { id = k, name = def.name, qty = need, unit = unit, total = unit * need })
				q.order += unit * need
			end
		end
	end
	q.total = q.beli + q.order
	return q
end

-- pay `cost`, ordering what is missing (one Doubloon total). maxOrder = the order total the player was shown: a
-- higher price now (moved to another island, standing changed) asks again instead of charging more.
function Inv.PayOrdered(player, cost, maxOrder)
	local q = Inv.OrderQuote(player, cost)
	if q.blocked then
		return false, q.blocked .. " cannot be ordered: you have to find it yourself", q
	end
	if maxOrder and q.order > maxOrder then
		return false, "The Shipwright's prices changed: check the new total", q
	end
	if q.have < q.total then
		return false, "Not enough Doubloons: you need " .. q.total .. " (you have " .. q.have .. ")", q
	end
	for k, v in pairs(cost) do
		if k ~= "beli" then
			local take = math.min(math.floor(v), Inv.Count(player, k))
			if take > 0 and not Inv.RemoveItem(player, k, take) then
				return false, "Could not take your materials", q -- (equipped copies only: nothing paid yet)
			end
		end
	end
	if q.total > 0 then
		R.PlayerService.AddBeli(player, -q.total)
	end
	return true, nil, q
end

function Inv.Refund(player, cost)
	for k, v in pairs(cost) do
		if k == "beli" then
			R.PlayerService.AddBeli(player, v)
		else
			Inv.AddItem(player, k, v)
		end
	end
end

local function setup()
	-- can this entry go on? (shared by EquipItem and the hotbar's Hold)
	local function canEquip(player, p, entry)
		local def = entry and ItemDB.ForEntry(entry)
		if not def or not def.slot then
			return false, "Cannot equip"
		end
		if (def.reqLevel or 1) > p.baseLevel then
			return false, "Requires Lv." .. def.reqLevel
		end
		if def.faction and player:GetAttribute("Faction") ~= def.faction then
			return false, def.faction .. "s only"
		end
		if p.fruit and ItemDB.FruitBanned(entry) then -- 0.1.238 Seastone Edge weapons; 0.1.253 the Jitte is allowed (owner)
			return false, SN.Text("Seastone drains Cursed Fruit users: you cannot wear it")
		end
		if player:GetAttribute("Vending") then
			return false, "Close your stall first"
		end
		return true, def
	end

	-- 0.1.207 hotbar (Shared/Modules/Hotbar): keys 1-0 pick what is in your hands. Fists = the weapon goes away
	-- (bare-hand arts), a weapon slot = equip that weapon, fruit / Toki / tools change no gear. "" = empty hands.
	Net.Handle("Hold", function(player, data)
		local p = profile(player)
		local key = type(data) == "table" and data.key
		if not p or type(key) ~= "string" or #key > 48 then
			return false
		end
		p.hotbar = Hotbar.Layout(p) -- keep what the bar shows before the gear changes
		if Hotbar.IsMartialKey(p, key) then
			-- 0.1.437 (owner): a martial style weapon (Fist / Leg Style line) is held through the Fists slot
			p.martial = string.sub(key, 3)
			key = "Fists"
		end
		if key ~= "" then
			local r = Hotbar.Resolve(p, key)
			if not r then
				return false, "You do not have that any more"
			end
			-- 0.1.437: the Fists slot fights with your martial style weapon (Street Fists, Deckhand Leg ...) when you have one
			if (r.kind == "weapon" or (r.kind == "fists" and r.entry)) and p.equipment.weapon ~= r.entry.uid then
				local ok, why = canEquip(player, p, r.entry)
				if not ok then
					return false, why
				end
				p.equipment.weapon = r.entry.uid
				R.PlayerService.Recompute(player)
				R.WeaponService.RefreshOutfit(player)
				R.PlayerService.FollowWeapon(player)
			elseif r.kind == "fists" and not r.entry and p.equipment.weapon then
				if player:GetAttribute("Vending") then
					return false, "Close your stall first"
				end
				p.equipment.weapon = nil
				R.PlayerService.Recompute(player)
				R.WeaponService.RefreshOutfit(player)
				R.PlayerService.FollowWeapon(player)
			end
		end
		p.held = key
		player:SetAttribute("Held", key)
		return true, { held = key, hotbar = p.hotbar }
	end, 0.12)

	-- the layout from the Backpack (drag in / out / swap); hidden = keys dragged out, so they stay out
	Net.Handle("SetHotbar", function(player, data)
		local p = profile(player)
		if not p or type(data) ~= "table" then
			return false
		end
		-- 0.1.437: a martial weapon dragged onto the bar becomes the Fists slot's style
		if type(data.slots) == "table" then
			for i = 1, Hotbar.Size do
				local k = data.slots[i]
				if type(k) == "string" and #k <= 48 and Hotbar.IsMartialKey(p, k) then
					p.martial = string.sub(k, 3)
				end
			end
		end
		local slots, dropped = Hotbar.Sanitize(p, data.slots)
		p.hotbar = slots
		local hidden, n = {}, 0
		if type(data.hidden) == "table" then
			for k, v in pairs(data.hidden) do
				if type(k) == "string" and #k <= 48 and v == true and n < 40 then
					hidden[k] = true
					n += 1
				end
			end
		end
		for _, k in ipairs(dropped) do
			hidden[k] = true -- 0.1.227: a second weapon of a kind goes back to the Backpack
		end
		for _, k in ipairs(p.hotbar) do
			hidden[k] = nil
		end
		p.hotbarHidden = hidden
		return true, { hotbar = p.hotbar, hidden = p.hotbarHidden }
	end, 0.3)

	R.DataService.Loaded:Connect(function(player)
		local p = profile(player)
		Hotbar.Migrate(p) -- 0.1.219: tools out of the 9 / 0 spots; 0.1.227: one weapon of each kind
		if p and type(p.hotbar) ~= "table" then
			p.hotbar = Hotbar.Layout(p)
		end
		if p then
			player:SetAttribute("Held", Hotbar.Held(p))
		end
	end)

	Net.Handle("EquipItem", function(player, data)
		local p = profile(player)
		local entry = Formulas.FindItem(p, data.uid)
		local def = entry and ItemDB.ForEntry(entry)
		if not def or not def.slot then
			return false, "Cannot equip"
		end
		if def.slot == "weapon" then
			p.hotbar = Hotbar.Layout(p) -- the weapon in hand so far keeps its hotbar slot
		end
		if (def.reqLevel or 1) > p.baseLevel then
			return false, "Requires Lv." .. def.reqLevel
		end
		if def.faction and player:GetAttribute("Faction") ~= def.faction then
			return false, def.faction .. "s only"
		end
		if p.fruit and ItemDB.FruitBanned(entry) then -- 0.1.238 Seastone Edge weapons; 0.1.253 the Jitte is allowed (owner)
			return false, SN.Text("Seastone drains Cursed Fruit users: you cannot wear it")
		end
		-- remake: any character can use any weapon (no class locks)
		-- 0.1.457 (Studio check): a martial weapon IS a style (it fights in the Fists slot), so an unlearned one (Deckhand Leg
		-- found before Baratie) is refused with its trainer, instead of silently falling back to the learned Street Fists
		if Hotbar.IsMartial(def) then
			local Styles = require(Shared.Config.Styles)
			local style = Styles.ByWeaponType[def.weaponType]
			if style and not Styles.Learned(p, style) then
				local Islands = require(Shared.Config.Islands)
				return false, Styles.LockText(style, function(id)
					return Islands.ById[id] and Islands.ById[id].name or id
				end)
			end
		end
		if player:GetAttribute("Vending") then
			return false, "Close your stall first"
		end
		p.equipment[def.slot] = entry.uid
		R.PlayerService.Recompute(player)
		R.WeaponService.RefreshOutfit(player)
		if def.slot == "weapon" then
			-- 0.1.437 (owner bug: a swapped weapon did not show on the hotbar): the new weapon takes the bar slot of the
			-- weapon of its kind (melee / ranged) at once; the old one goes back to the Backpack
			local key = "w:" .. entry.uid
			local martial = Hotbar.IsMartial(def) -- 0.1.437: a martial style weapon becomes the Fists slot's style
			if martial then
				p.martial = entry.uid
			end
			p.hotbarHidden = type(p.hotbarHidden) == "table" and p.hotbarHidden or {}
			p.hotbarHidden[key] = nil
			if not martial and type(p.hotbar) == "table" and not table.find(p.hotbar, key) then
				local cat = Hotbar.CatOf(p, key)
				for i = 1, Hotbar.Size do
					local k = p.hotbar[i]
					if cat and type(k) == "string" and k ~= "" and Hotbar.CatOf(p, k) == cat then
						p.hotbar[i] = key
						p.hotbarHidden[k] = true
						break
					end
				end
			end
			R.PlayerService.FollowWeapon(player) -- remake R3 Weapon Arts
			local h = Hotbar.Held(p) -- 0.1.207: fists / a weapon in hand -> this weapon is in hand now
			if h == "Fists" or string.sub(h, 1, 2) == "w:" or h == "" then
				p.held = martial and "Fists" or ("w:" .. entry.uid)
				player:SetAttribute("Held", p.held)
			end
		end
		return true
	end)

	Net.Handle("UnequipItem", function(player, data)
		local p = profile(player)
		if type(data.slot) == "string" then
			local was = data.slot == "weapon" and p.equipment.weapon
			if was and Hotbar.IsMartialKey(p, "w:" .. was) then
				p.martial = "" -- 0.1.437: took the martial style weapon off = plain bare fists in the Fists slot
			end
			p.equipment[data.slot] = nil
		end
		R.PlayerService.Recompute(player)
		R.WeaponService.RefreshOutfit(player)
		if data.slot == "weapon" then
			R.PlayerService.FollowWeapon(player) -- remake R3: bare hands = Brawler arts
			if string.sub(Hotbar.Held(p), 1, 2) == "w:" then
				p.held = "Fists" -- 0.1.207 hotbar
				player:SetAttribute("Held", p.held)
			end
		end
		return true
	end)

	-- remake M4: can a Patch Plank / Repair Kit be used on your ship right now?
	local function repairCheck(player)
		local ship = R.ShipService.GetShipOf(player)
		if not ship or not R.ShipService.IsAboard(player, ship) then
			return false, "You must be aboard your own ship"
		end
		if ship.hp and ship.maxHp and ship.hp >= ship.maxHp and (ship.flood or 0) < 0.5 and not (ship.leaks and #ship.leaks > 0) then
			return false, "Your ship is not damaged"
		end
		return true
	end

	-- remake M4 (Shipwright): start the Timing Bar for a repair item; UseItem { uid, token, t } finishes it
	Net.Handle("RepairStart", function(player, data)
		local p = profile(player)
		local entry = type(data) == "table" and Formulas.FindItem(p, data.uid)
		local def = entry and ItemDB.ForEntry(entry)
		if not def or not def.shipRepair then
			return false, "Cannot use"
		end
		local key = player.UserId .. def.id
		if itemCooldowns[key] and os.clock() < itemCooldowns[key] then
			return false, "On cooldown"
		end
		local ok, why = repairCheck(player)
		if not ok then
			return false, why
		end
		local run = R.MasteryService.TimingStart(player, "Shipwright", { uid = entry.uid })
		if not run then
			return false
		end
		return { ok = true, data = run }
	end, 0.5)

	Net.Handle("UseItem", function(player, data)
		local p = profile(player)
		local entry = Formulas.FindItem(p, data.uid)
		if not entry and data.id then
			for _, e in ipairs(p.inventory) do
				if e.id == data.id then
					entry = e
					break
				end
			end
		end
		local def = entry and ItemDB.ForEntry(entry)
		if not def or def.kind ~= "Consumable" or def.special then
			return false, "Cannot use"
		end
		local key = player.UserId .. (def.cookedFrom or def.id) -- star dishes share their plain one's cooldown
		if itemCooldowns[key] and os.clock() < itemCooldowns[key] then
			return false, "On cooldown"
		end
		local hum = R.PlayerService.Humanoid(player)
		if not hum or hum.Health <= 0 then
			return false
		end
		if def.shipRepair then
			local ok, why = repairCheck(player)
			if not ok then
				return false, why
			end
			-- remake M4: a timed repair (RepairStart -> Timing Bar) brings its token; no token = a plain repair
			local q = 1
			if data.token then
				local got, run = R.MasteryService.TimingFinish(player, data.token, data.t)
				if got and run and run.uid == entry.uid then
					q = got
				end
			end
			local RC = MasteryCfg.Repair
			if not R.ShipService.RepairOwned(player, def.shipRepair * RC.Mult[q], RC.FloodCut[q]) then
				return false, "You must be aboard your own ship"
			end
			if q > 1 then
				R.PlayerService.Notify(player, q == 3 and "Perfect repair! x" .. RC.Mult[3] .. ", no more leaks" or "Good repair! x" .. RC.Mult[2], "good")
			end
		end
		-- Ships v3 N1 (0.1.263) Antidote: yourself if you carry a status, else the nearest party member within 20 studs
		-- who does. Clears every status + immunity (Status.Antidote.immune, longer with Doctor healMult: Steady Hands).
		if def.cure then
			local Status = require(ReplicatedStorage.Shared.Modules.Status)
			local myRoot = R.PlayerService.Root(player)
			local target = R.StatusService.Any(player) and player or nil
			if not target and myRoot then
				local bestD = 20
				for _, m in ipairs(R.PartyService.Members(player)) do
					local mr = R.PlayerService.Root(m)
					local mh = R.PlayerService.Humanoid(m)
					if m ~= player and mr and mh and mh.Health > 0 and R.StatusService.Any(m) and (mr.Position - myRoot.Position).Magnitude <= bestD then
						target, bestD = m, (mr.Position - myRoot.Position).Magnitude
					end
				end
			end
			if not target then
				return false, "Nobody near you is burning, poisoned, bleeding or blinded"
			end
			local cd0 = R.PlayerService.Derived(player)
			local n = R.StatusService.Cure(target, Status.Antidote.immune * (1 + (cd0 and cd0.healMult or 0)))
			if target ~= player then
				R.MasteryService.Add(player, "Doctor", n * (MasteryCfg.Gain.Cure or 0))
				R.PlayerService.Notify(target, player.DisplayName .. " cured you!", "good")
			end
		end
		-- remake 0.1.11 Bandage: the most hurt party member within reach (never a downed one: that is a revive), else
		-- yourself. Goes through CombatService.HealPlayer with you as the healer = healMult + Doctor Mastery XP.
		if def.allyHeal then
			local myRoot = R.PlayerService.Root(player)
			local function hurt(m)
				local mh = R.PlayerService.Humanoid(m)
				local mr = R.PlayerService.Root(m)
				if not (mh and mr and myRoot) or mh.Health <= 0 or R.KnockdownService.IsDowned(m) then
					return nil
				end
				if (mr.Position - myRoot.Position).Magnitude > 20 then
					return nil
				end
				local ratio = mh.Health / math.max(1, mh.MaxHealth)
				return ratio < 0.999 and ratio or nil
			end
			-- others first (the most hurt), yourself only when nobody else needs it
			local best, bestRatio = nil, 1
			for _, m in ipairs(R.PartyService.Members(player)) do
				local ratio = m ~= player and hurt(m)
				if ratio and ratio < bestRatio then
					best, bestRatio = m, ratio
				end
			end
			if not best and hurt(player) then
				best = player
			end
			if not best then
				-- 0.1.50: no hurt player near you: patch up the most hurt sailor of your crew / party instead
				if not (myRoot and R.RecruitService.HealCrew(player, myRoot.Position, 20, def.allyHeal, true) > 0) then
					return false, "Nobody near you is hurt"
				end
			end
			local bh = best and R.PlayerService.Humanoid(best)
			if bh then
				R.CombatService.HealPlayer(best, bh.MaxHealth * def.allyHeal, player)
			end
			if best and best ~= player then
				R.PlayerService.Notify(best, player.DisplayName .. " patched you up!", "good")
			end
		end
		-- O3 Black Market bombs: lobbed at the closest monster in reach (else ahead), burst after the fuse
		if def.bomb then
			local root = R.PlayerService.Root(player)
			if not root then
				return false
			end
			local b = def.bomb
			local at, best = nil, math.huge
			for _, mob in ipairs(R.MonsterService.InRadius(root.Position, b.reach)) do
				local dd = (mob.root.Position - root.Position).Magnitude
				if not mob.dead and dd < best then
					at, best = mob.root.Position, dd
				end
			end
			at = at or (root.Position + root.CFrame.LookVector * 14 - Vector3.new(0, 2, 0))
			Net.FX("PowderBomb", { from = root.Position + Vector3.new(0, 2, 0), to = at, radius = b.radius, fuse = b.fuse }, at, 400)
			task.delay(b.fuse, function()
				if player.Parent then
					R.CombatService.Blast(player, at, b.radius, b.mult, b.burn)
				end
			end)
		end
		-- v0.25.77 Sea Cook Hearty Meal: a feast buff makes food and drinks heal more (buff stat foodHeal)
		-- remake R3: Cook Mastery perks / talents (d.foodMult) add to it, and eating trains Cook Mastery
		local dd = R.PlayerService.Derived(player)
		local foodK = 1 + (R.CombatService.GetBuffs(player).foodHeal or 0) + (dd and dd.foodMult or 0)
		if (def.heal or def.healSp) and not def.shipRepair then
			R.MasteryService.Add(player, "Cook", MasteryCfg.Gain.FoodUse)
			-- R6 L4: a meal or a grog aboard lifts the ship's morale (a cooked dish / grog more than a snack)
			local SM = GameConfig.SeaMorale
			R.ShipService.Cheer(player, (def.buff or def.healSp) and SM.Feast or SM.Food)
		end
		if def.heal then
			hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * def.heal * foodK * R.StatusService.HealMult(player)) -- N1: Poison halves it
		end
		if def.expBoost then
			p.expBoostUntil = math.max(os.time(), p.expBoostUntil or 0) + def.expBoost
			R.PlayerService.Notify(player, "📘 +50% EXP for " .. math.floor((p.expBoostUntil - os.time()) / 60) .. " minutes", "good")
		end
		if def.healSp then
			local max = player:GetAttribute("MaxSP") or 100
			player:SetAttribute("SP", math.min(max, (player:GetAttribute("SP") or 0) + max * def.healSp * foodK))
		end
		-- Mastery v2 M2: cooked dishes carry a buff (Config/Recipes); a party one reaches everyone near you
		if def.buff then
			local targets = { player }
			if def.buff.party then
				local myRoot = R.PlayerService.Root(player)
				for _, m in ipairs(R.PartyService.Members(player)) do
					local mr = R.PlayerService.Root(m)
					if m ~= player and mr and myRoot and (mr.Position - myRoot.Position).Magnitude <= 40 then
						table.insert(targets, m)
					end
				end
			end
			for _, m in ipairs(targets) do
				R.CombatService.AddBuff(m, def.buff.id or "Food", def.buff.stats, def.buff.dur or 60)
				if m ~= player then
					R.PlayerService.Notify(m, player.DisplayName .. " shared a " .. def.name .. "!", "good")
				end
			end
		end
		-- Mastery v2: Doctor Steady Hands = healing items ready sooner
		local cdK = (def.heal or def.healSp or def.allyHeal or def.cure) and (1 - (dd and dd.itemCdCut or 0)) or 1
		itemCooldowns[key] = os.clock() + (def.cd or 1) * cdK
		-- Mastery v2: Shipwright Sturdy Patch = a chance to keep the planks / kit
		if not (def.shipRepair and math.random() < (dd and dd.plankSave or 0)) then
			Inv.RemoveUid(player, entry.uid, 1)
		end
		if def.heal and ItemModels.Held(def) then
			eatScene(player, def) -- 0.1.407: take it out and eat it (the heal above is already in)
		end
		local root = R.PlayerService.Root(player)
		if root then
			Net.FX("UseItem", { pos = root.Position, id = def.id }, root.Position, 200)
		end
		return true
	end, 0.2)
	-- 0.1.407: an attack, a skill or a dash puts the food away (the hand is needed)
	Net.AfterHandle(function(player, action)
		if EAT_CANCEL[action] and eating[player] then
			stopEating(player)
		end
	end)

	Net.Handle("InsertCard", function(player, data)
		local p = profile(player)
		local cardEntry = Formulas.FindItem(p, data.cardUid)
		local target = Formulas.FindItem(p, data.targetUid)
		local cardDef = cardEntry and ItemDB.Get(cardEntry.id)
		local targetDef = target and ItemDB.ForEntry(target)
		if not cardDef or cardDef.kind ~= "Card" or not targetDef then
			return false, "Invalid request"
		end
		if targetDef.slot ~= cardDef.cardSlot then
			return false, "This card only fits: " .. cardDef.cardSlot
		end
		target.cards = target.cards or {}
		if #target.cards >= (targetDef.slots or 0) then
			return false, "No free card slot"
		end
		-- 0.1.81 (owner): cards go in from the Bag anywhere (no Blacksmith needed)
		table.insert(target.cards, cardDef.id)
		Inv.RemoveUid(player, cardEntry.uid, 1)
		R.PlayerService.Recompute(player)
		return true, "Card socketed!"
	end, 0.3)

	-- R4 0.1.55: re-roll an item's enchant lines (Config/Enchants); data.keep = index of a line to keep (x LockMult cost)
	Net.Handle("Enchant", function(player, data)
		local p = profile(player)
		local entry = type(data) == "table" and Formulas.FindItem(p, data.uid)
		local def = entry and ItemDB.ForEntry(entry)
		if not def or not Enchants.Can(def) then
			return false, "This can't be enchanted"
		end
		local nearSmith, smith = R.WorldBuilder.NearNPC(player, "Blacksmith")
		if not nearSmith then
			return false, "Stand near a Blacksmith"
		end
		local keep = entry.ench and entry.ench[tonumber(data.keep) or 0]
		local cost = Enchants.CostOf(def, keep ~= nil)
		cost.beli = math.ceil(cost.beli * (FactionShops.SmithMult[smith.island or ""] or 1)) -- O3 Rogue Smith
		local ok, msg = Inv.Pay(player, cost)
		if not ok then
			return false, msg
		end
		entry.ench = Enchants.Roll(def, Random.new(), keep)
		R.PlayerService.Recompute(player)
		R.PlayerService.MarkDirty(player)
		local root = R.PlayerService.Root(player)
		if root then
			Net.FX("RefineSuccess", { pos = root.Position }, root.Position, 200)
		end
		return { ok = true, msg = "Enchanted!", data = { ench = entry.ench } }
	end, 0.4)

	-- 0.1.238 Fruits v3 F5a-2: Seastone Edge = Seastone Shards set into a weapon's edge (entry.seaEdge): its blows always
	-- pass Logia bodies (CombatService fruitBodyPvP via FruitService.SeastoneOf). Kept through enchants and refines;
	-- a fruit user cannot have it set nor hold the weapon after.
	Net.Handle("SeastoneEdge", function(player, data)
		local p = profile(player)
		local entry = type(data) == "table" and Formulas.FindItem(p, data.uid)
		local def = entry and ItemDB.ForEntry(entry)
		if not def or def.slot ~= "weapon" then
			return false, "Only a weapon takes a Seastone Edge"
		end
		if entry.seaEdge or def.seastonePierce then
			return false, "It already bites through fruit bodies"
		end
		if p.fruit then
			return false, SN.Text("Seastone drains Cursed Fruit users: you cannot carry it")
		end
		local nearSmith, smith = R.WorldBuilder.NearNPC(player, "Blacksmith")
		if not nearSmith then
			return false, "Stand near a Blacksmith"
		end
		local edge = require(Shared.Config.Fruits).Seastone.Edge
		local cost = { SeastoneShard = edge.shards, beli = math.ceil(edge.beli * (FactionShops.SmithMult[smith.island or ""] or 1)) }
		local ok, msg = Inv.Pay(player, cost)
		if not ok then
			return false, msg
		end
		entry.seaEdge = true
		R.PlayerService.MarkDirty(player)
		local root = R.PlayerService.Root(player)
		if root then
			Net.FX("RefineSuccess", { pos = root.Position }, root.Position, 200)
		end
		return { ok = true, msg = "Seastone Edge set!" }
	end, 0.4)

	Net.Handle("Refine", function(player, data)
		local p = profile(player)
		local entry = Formulas.FindItem(p, data.uid)
		local def = entry and ItemDB.ForEntry(entry)
		if not def or not def.refinable then
			return false, "Cannot be refined"
		end
		local nearSmith, smith = R.WorldBuilder.NearNPC(player, "Blacksmith")
		if not nearSmith then
			return false, "Stand near a Blacksmith"
		end
		local cfg = GameConfig.Refine
		local cur = entry.refine or 0
		if cur >= cfg.Max then
			return false, "Already at max refine"
		end
		local canEvo, _, need = ItemDB.AscendInfo(entry)
		if canEvo and cur >= need then
			return false, "Top of its rarity: EVOLVE it" -- v0.25.106: the track ends at the evolve level
		end
		local mat, matQty, beliCost = ItemDB.RefineMaterial(cur)
		beliCost = math.ceil(beliCost * (FactionShops.SmithMult[smith.island or ""] or 1)) -- O3 Rogue Smith
		local ok, msg = Inv.Pay(player, { beli = beliCost, [mat] = matQty })
		if not ok then
			return false, msg
		end
		local guard = data.useGuard == true and Inv.Count(player, "RefineGuard") > 0
		if guard then
			Inv.RemoveItem(player, "RefineGuard", 1)
		end
		local cls = Classes[p.class]
		local chance = cfg.Chance[cur + 1] + (cls.passive and cls.passive.refineBonus or 0)
			+ (R.NpcTalkService and R.NpcTalkService.RefineBonus(player, entry) or 0) -- U7: the Blacksmith's master's touch
		local root = R.PlayerService.Root(player)
		if math.random() < chance then
			entry.refine = cur + 1
			R.PlayerService.Recompute(player)
			if root then
				Net.FX("RefineSuccess", { pos = root.Position }, root.Position, 200)
			end
			if entry.refine >= 7 then
				Net.PushAll("Announce", { text = player.DisplayName .. " refined " .. def.name .. " to +" .. entry.refine .. "!" })
			end
			return { ok = true, msg = "Success! +" .. entry.refine, data = { result = "success", refine = entry.refine } }
		end
		if root then
			Net.FX("RefineFail", { pos = root.Position }, root.Position, 200)
		end
		if cur >= cfg.BreakFrom and not guard and math.random() < cfg.BreakChance then
			for slot, uid in pairs(p.equipment) do
				if uid == entry.uid then
					p.equipment[slot] = nil
				end
			end
			for i, e in ipairs(p.inventory) do
				if e == entry then
					table.remove(p.inventory, i)
					break
				end
			end
			R.PlayerService.Recompute(player)
			return { ok = true, msg = "The item shattered...", data = { result = "broken" } }
		end
		if cur > cfg.Safe and not guard then
			entry.refine = cur - 1
		end
		R.PlayerService.Recompute(player)
		return { ok = true, msg = guard and "Failed (Willpower Charm protected it)" or "Failed... refine level dropped", data = { result = "fail", refine = entry.refine } }
	end, 0.6)

	-- v0.25.105 Ascend: a weapon refined to NeedRefine[rarity] climbs one rarity (ItemDB.ForEntry), refine resets to +0
	Net.Handle("Ascend", function(player, data)
		local p = profile(player)
		local entry = type(data) == "table" and Formulas.FindItem(p, data.uid)
		if not entry then
			return false, "Item not found"
		end
		local ok, nextR, need, cost = ItemDB.AscendInfo(entry)
		if not ok then
			return false, nextR
		end
		if not R.WorldBuilder.NearNPC(player, "Blacksmith") then
			return false, "Stand near a Blacksmith"
		end
		if (entry.refine or 0) < need then
			return false, "Refine it to +" .. need .. " first"
		end
		local paid, msg = Inv.Pay(player, cost)
		if not paid then
			return false, msg
		end
		entry.asc = (entry.asc or 0) + 1
		entry.refine = 0
		R.PlayerService.Recompute(player)
		R.PlayerService.MarkDirty(player)
		local root = R.PlayerService.Root(player)
		if root then
			Net.FX("RefineSuccess", { pos = root.Position }, root.Position, 200)
		end
		local def = ItemDB.ForEntry(entry)
		Net.PushAll("Announce", { text = player.DisplayName .. " evolved " .. def.name .. " to " .. string.upper(nextR) .. "!" })
		return { ok = true, msg = "Evolved to " .. nextR .. "!", data = { result = "evolved", rarity = nextR } }
	end, 0.6)

	Net.Handle("ShopBuy", function(player, data)
		if type(data) ~= "table" then
			return false
		end
		local def = ItemDB.Get(data.id)
		local qty = math.clamp(math.floor(tonumber(data.qty) or 1), 1, 99)
		local near, npc = R.WorldBuilder.NearNPC(player, "Shop")
		-- U4 Island Affinity: a Trusted island's shop also sells its secret stock (Config/Affinity)
		local island = near and npc and npc.island
		local secret = def and island and table.find(Affinity.SecretList(island), def.id) and R.AffinityService.Tier(profile(player), island) >= 2
		if not def or not (table.find(ItemDB.Shop, def.id) or secret) then
			return false, "Not sold here"
		end
		if not near then
			return false, "Stand near a shop"
		end
		if (player:GetAttribute("RepTier_Town") or 0) <= -2 then
			return false, "The shopkeeper won't serve you (Townsfolk: Hated). Try the Black Market at Rumhold" -- O3
		end
		if not def.stack then
			qty = 1
		end
		-- U5: secret pieces sold for Gems (the Echo Conch): one each, paid with Gems (bought or earned)
		local gems = secret and Affinity.SecretGems[def.id]
		if gems then
			if def.key and Inv.Count(player, def.id) > 0 then
				return false, "You already have one"
			end
			if not R.PearlService.Spend(player, gems, "secret_" .. def.id, true) then
				return false, "Not enough Gems"
			end
			Inv.AddItem(player, def.id, 1)
			return true, "Bought " .. def.name
		end
		-- remake R6 L2: the townsfolk's view of you sets the price (Config/Factions ShopMult)
		if not R.PlayerService.AddBeli(player, -R.RepService.Price(player, (def.price or 0) * (island and R.AffinityService.PriceMult(player, island) or 1)) * qty) then -- U4: Friendly+ island -15%
			return false, "Not enough Doubloons"
		end
		Inv.AddItem(player, def.id, qty)
		return true, "Bought " .. def.name .. " x" .. qty
	end, 0.2)

	-- O3 (0.1.147-remake): the Black Market (Rumhold) and the Navy Commissary (Bastion Rock), priced by your standing
	-- with the shop's faction (Config/FactionShops); Hated = refused. The Town standing does not count here.
	Net.Handle("FactionBuy", function(player, data)
		if type(data) ~= "table" or type(data.shop) ~= "string" then
			return false
		end
		local shop = FactionShops.Shops[data.shop]
		local def = shop and ItemDB.Get(data.id)
		if not def or not table.find(FactionShops.Stock(data.shop, ItemDB.Shop), def.id) then
			return false, "Not sold here"
		end
		local near, npc = R.WorldBuilder.NearNPC(player, data.shop)
		if not near or npc.island ~= shop.island then
			return false, "Stand near the " .. shop.name
		end
		R.RepService.Refresh(player, true) -- 0.1.158: price by the standing NOW (a bounty change lags up to 10 s otherwise)
		local unit = FactionShops.Unit(data.shop, def, player:GetAttribute("RepTier_" .. shop.faction) or 0)
		if not unit then
			return false, "\"" .. (shop.refuse or "Not to you.") .. "\" (" .. shop.faction .. "s: Hated)" -- 0.1.176: each shop its own line
		end
		local qty = def.stack and math.clamp(math.floor(tonumber(data.qty) or 1), 1, 99) or 1
		if not R.PlayerService.AddBeli(player, -unit * qty) then
			return false, "Not enough Doubloons"
		end
		Inv.AddItem(player, def.id, qty)
		return true, "Bought " .. def.name .. " x" .. qty
	end, 0.2)

	-- O3: the Fence buys plunder (FactionShops.Fence.goods) at a better rate than a town shop
	Net.Handle("FenceSell", function(player, data)
		if type(data) ~= "table" then
			return false
		end
		local p = profile(player)
		local entry = Formulas.FindItem(p, data.uid)
		local def = entry and ItemDB.ForEntry(entry)
		if not def or not table.find(FactionShops.Fence.goods, def.id) then
			return false, "\"I don't fence that.\""
		end
		local near, npc = R.WorldBuilder.NearNPC(player, "Fence")
		if not near or npc.island ~= FactionShops.Fence.island then
			return false, "Stand near the Fence"
		end
		R.RepService.Refresh(player, true) -- 0.1.158: rate by the standing NOW
		local unit = FactionShops.FenceUnit(def, player:GetAttribute("RepTier_" .. FactionShops.Fence.faction) or 0)
		if not unit then
			return false, "\"I don't deal with your kind.\" (Pirates: Hated)"
		end
		local qty = math.clamp(math.floor(tonumber(data.qty) or 1), 1, entry.qty or 1)
		if not Inv.RemoveUid(player, entry.uid, qty) then
			return false, "Cannot sell that"
		end
		R.PlayerService.AddBeli(player, unit * qty)
		return true, "Fenced " .. def.name .. " x" .. qty .. " for " .. unit * qty
	end, 0.2)

	-- v0.25.123 blade roll (GameConfig.BladeRoll): pay the fee to see one random blade, then BUY it or PASS
	local offers = {} -- [player] = { id, at }
	-- 0.1.437 (owner): only the Rogue Town sword shop (role BladeShop, Config/Styles.BladeShop) sells it now
	Net.Handle("BladeLook", function(player)
		local cfg = GameConfig.BladeRoll
		if not R.WorldBuilder.NearNPC(player, "BladeShop") then
			return false, "Only the sword shop in " .. SN.Text("Epilogue Town") .. " sells those"
		end
		if not R.PlayerService.AddBeli(player, -cfg.Fee) then
			return false, "Not enough Doubloons"
		end
		local tier = math.random() < cfg.TideChance and "Tide" or "Fathom"
		local list = ItemDB.Blades[tier]
		local id = list[math.random(#list)]
		-- 0.1.399 jackpot: the merchant's one gold blade (Nightfall / Yoru), still paid in full with Doubloons
		if cfg.CrownId and ItemDB.Get(cfg.CrownId) and math.random() < (cfg.CrownChance or 0) then
			id = cfg.CrownId
		end
		offers[player] = { id = id, at = os.clock() }
		return { ok = true, data = { id = id } }
	end, 0.8)
	Net.Handle("BladeBuy", function(player)
		local o = offers[player]
		if not o or os.clock() - o.at > GameConfig.BladeRoll.Seconds then
			offers[player] = nil
			return false, "The merchant put that blade away"
		end
		if not R.WorldBuilder.NearNPC(player, "BladeShop") then
			return false, "Stand near the sword shop"
		end
		local def = ItemDB.Get(o.id)
		if not R.PlayerService.AddBeli(player, -def.price) then
			return false, "Not enough Doubloons"
		end
		offers[player] = nil
		Inv.AddItem(player, def.id, 1)
		return true, "Bought " .. def.name
	end, 0.5)
	Net.Handle("BladePass", function(player)
		offers[player] = nil
		return true
	end, 0.2)

	-- R5 0.1.28: home-island Traders swap the island's monster material for goods (Config/IslandTrades)
	local IslandTrades = require(ReplicatedStorage.Shared.Config.IslandTrades)
	Net.Handle("IslandTrade", function(player, data)
		if type(data) ~= "table" or type(data.island) ~= "string" then
			return false
		end
		local trader = IslandTrades.ByIsland[data.island]
		local t = trader and trader.trades[math.floor(tonumber(data.i) or 0)]
		if not t then
			return false
		end
		local near, npc = R.WorldBuilder.NearNPC(player, "Trader")
		if not near or npc.island ~= data.island then
			return false, "Stand near " .. trader.name
		end
		local ok, msg = Inv.CanPay(player, t.give)
		if not ok then
			return false, msg
		end
		local get = t.get
		if get.item then
			local def = ItemDB.Get(get.item)
			local p = profile(player)
			local need = (ItemDB.IsStackable(def) and Inv.Count(player, get.item) > 0) and 0 or (ItemDB.IsStackable(def) and 1 or get.qty)
			if #p.inventory + need > GameConfig.InventorySlots then
				return false, "Inventory full"
			end
		end
		if not Inv.Pay(player, t.give) then
			return false, "Missing materials"
		end
		pcall(R.AffinityService.OnDeliver, player, data.island) -- U4: a delivery the island remembers
		if get.item then
			Inv.AddItem(player, get.item, get.qty or 1)
			local def = ItemDB.Get(get.item)
			return true, "Traded for " .. def.name .. ((get.qty or 1) > 1 and (" x" .. get.qty) or "")
		end
		R.PlayerService.AddBeli(player, get.beli)
		return true, "Traded for " .. get.beli .. " Doubloons"
	end, 0.3)
	-- R4 boss farm: GearSets.SealCost Boss Seals of a set boss -> one chosen piece of its set (anywhere)
	local GearSets = require(ReplicatedStorage.Shared.Config.GearSets)
	Net.Handle("SealTrade", function(player, data)
		local set = type(data) == "table" and GearSets.ById[data.set]
		if not set or not table.find(set.pieces, data.item) then
			return false
		end
		local p = profile(player)
		local have = p.bossSeals and p.bossSeals[set.boss] or 0
		if have < GearSets.SealCost then
			return false, string.format("Need %d seals (you have %d)", GearSets.SealCost, have)
		end
		if #p.inventory >= GameConfig.InventorySlots then
			return false, "Inventory full"
		end
		if not Inv.AddItem(player, data.item, 1) then
			return false, "Inventory full"
		end
		p.bossSeals[set.boss] = have - GearSets.SealCost
		R.PlayerService.MarkDirty(player)
		return true, "Traded seals for " .. ItemDB.Get(data.item).name
	end, 0.3)
	game:GetService("Players").PlayerRemoving:Connect(function(pl)
		offers[pl] = nil
	end)

	Net.Handle("ShopSell", function(player, data)
		local p = profile(player)
		local entry = Formulas.FindItem(p, data.uid)
		local def = entry and ItemDB.ForEntry(entry)
		if not def then
			return false
		end
		if def.key then
			return false, "You can't sell that" -- 0.1.477: story key items (Sea Compass, Echo Conch, Sea Chart Piece...)
		end
		if not R.WorldBuilder.NearNPC(player, "Shop") then
			return false, "Stand near a shop"
		end
		local qty = math.clamp(math.floor(tonumber(data.qty) or 1), 1, entry.qty or 1)
		if not Inv.RemoveUid(player, entry.uid, qty) then
			return false, "Cannot sell (unequip it first)"
		end
		R.PlayerService.AddBeli(player, math.floor(math.min((def.price or 0) * 0.5, def.sellCap or math.huge)) * qty) -- sellCap: cooked food (Config/Recipes)
		pcall(R.RecruitService.Ideal, player, "Sell") -- N6 (Gold)
		return true
	end, 0.2)
end

function Inv.Start()
	setup()
end

return Inv
