-- NpcTalkService (U7 Legends, docs/Plan-Legends.md sec 7; numbers in Config/NpcTalk)
--  * Offers: every Tick each player is checked against the NPCs within Range: the first offer whose roles + `when`
--    checks fit (and that is not resting) is pushed ("NpcOffer": speech bubble + card on the client). The button sends
--    NpcOfferTake; the server re-checks everything (still pending, still near, still fits) before it charges anything.
--  * Rumors: talking to a bar keeper / shopkeeper / the Informant (WorldBuilder.talkTo -> OnTalk) brings a line about
--    this server: the last boss kill (real name), a living Veteran, a World First. Pushed as "NpcSay" (bubble).
--  * The Informant: spawned next to each island's Tavern (else Shop) at Start, added with WorldBuilder.AddNPC. Its
--    window (push "InformantView") sells Treasure Charts, decodes Treasure Map items and sells Scenario hints.
--  * Treasure digs: one active dig per player (p.npcTalk.dig), mirrored to the player attribute TreasureDig
--    "x|y|z|tier|islandId" for the client X; TreasureDig request = dig it up (server checks the distance).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local ItemDB = require(Shared.Modules.ItemDB)
local Formulas = require(Shared.Modules.Formulas)
local Rarity = require(Shared.Modules.Rarity)
local Islands = require(Shared.Config.Islands)
local Chests = require(Shared.Config.Chests)
local T = require(Shared.Config.NpcTalk)

local NT = {}
local R

local pending = {} -- player -> { id, model, at }
local rest = {} -- player -> { [offerId] = os.clock() when it may come again, _any = ... }
local lastRumor = {} -- player -> os.clock()
local lastBoss -- { killer, boss, island, at }
NT.OfferById = {}
for _, o in ipairs(T.Offers) do
	NT.OfferById[o.id] = o
end

local function stateOf(p)
	p.npcTalk = p.npcTalk or {}
	local s = p.npcTalk
	s.once = s.once or {}
	return s
end

local function rnd(list)
	return list[math.random(#list)]
end

-- ===== offer checks (pure: tools/test.luau calls it with a made-up ctx) =====
-- ctx = { hp = 0..1, rarity = rank of the equipped weapon (0 = none), bounty, ship = 0..1 or nil, level, healItems,
-- once = { [offerId] = true } }
function NT.Check(offer, ctx)
	local w = offer.when or {}
	if w.hpBelow and not (ctx.hp and ctx.hp < w.hpBelow) then
		return false
	end
	if w.rarityAtLeast and (ctx.rarity or 0) < w.rarityAtLeast then
		return false
	end
	if w.bountyAtLeast and (ctx.bounty or 0) < w.bountyAtLeast then
		return false
	end
	if w.shipBelow and not (ctx.ship and ctx.ship < w.shipBelow) then
		return false
	end
	if w.levelAtMost and (ctx.level or 1) > w.levelAtMost then
		return false
	end
	if w.noHealItems and (ctx.healItems or 0) > 0 then
		return false
	end
	if w.once and ctx.once and ctx.once[offer.id] then
		return false
	end
	return true
end

local function weaponEntry(p)
	local uid = p.equipment and p.equipment.weapon
	return uid and Formulas.FindItem(p, uid)
end

local function shipNear(player, pos)
	local s = R.ShipService and R.ShipService.GetShipOf(player)
	if s and s.root and s.maxHp and (s.root.Position - pos).Magnitude < 250 then
		return s
	end
	return nil
end

local function ctxFor(player, p, pos)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local entry = weaponEntry(p)
	local def = entry and ItemDB.ForEntry(entry)
	local heal = 0
	for _, e in ipairs(p.inventory or {}) do
		local d = ItemDB.Get(e.id)
		if d and d.heal then
			heal += e.qty or 1
		end
	end
	local s = shipNear(player, pos)
	return {
		hp = hum and hum.Health > 0 and hum.Health / math.max(1, hum.MaxHealth) or nil,
		rarity = def and Rarity.Get(def.rarity).rank or 0,
		bounty = player:GetAttribute("Bounty") or p.bounty or 0,
		ship = s and s.hp / math.max(1, s.maxHp) or nil,
		level = p.baseLevel or 1,
		healItems = heal,
		once = stateOf(p).once,
	}
end

local function priceOf(player, offer)
	if offer.item then
		local def = ItemDB.Get(offer.item)
		return math.floor(R.RepService.Price(player, (def and def.price or 0) * (offer.priceMult or 1)) * (offer.qty or 1))
	end
	return 0
end

local function offerText(player, offer)
	if offer.item and (offer.priceMult or 1) > 0 then
		return offer.button .. " (" .. priceOf(player, offer) .. ")"
	end
	return offer.button
end

local function tryOffer(player, p, pos, now)
	local r = rest[player]
	if not r then
		r = {}
		rest[player] = r
	end
	if (r._any or 0) > now or (pending[player] and now - pending[player].at < T.Show) then
		return
	end
	if (player:GetAttribute("RepTier_Town") or 0) <= -2 then
		return -- Hated: nobody calls you over
	end
	local ctx
	for _, n in ipairs(R.WorldBuilder.NPCs()) do
		if n.model.Parent and (n.pos - pos).Magnitude <= T.Range then
			for _, o in ipairs(T.Offers) do
				if table.find(o.roles, n.role) and (r[o.id] or 0) <= now then
					ctx = ctx or ctxFor(player, p, pos)
					if NT.Check(o, ctx) then
						NT.Offer(player, o, n)
						return
					end
				end
			end
		end
	end
end

function NT.Offer(player, o, n)
	local now = os.clock()
	local r = rest[player] or {}
	rest[player] = r
	r[o.id] = now + (o.cooldown or 120)
	r._any = now + T.Gap
	local line = rnd(o.lines)
	if string.find(line, "%s", 1, true) then
		line = string.format(line, player.DisplayName)
	end
	if o.button then
		pending[player] = { id = o.id, model = n.model, at = now }
	end
	Net.Push(player, "NpcOffer", { model = n.model, id = o.id, text = line, button = o.button and offerText(player, o), seconds = T.Show })
end

local function take(player, data)
	local p = R.PlayerService.Profile(player)
	local pend = pending[player]
	local o = pend and type(data) == "table" and data.id == pend.id and NT.OfferById[pend.id]
	if not p or not o then
		return false, "That offer is gone"
	end
	if os.clock() - pend.at > T.Show + 2 then
		pending[player] = nil
		return false, "That offer is gone"
	end
	local root = R.PlayerService.Root(player)
	if not root or not pend.model.Parent or (pend.model:GetPivot().Position - root.Position).Magnitude > T.Range + 10 then
		return false, "Walk back to them first"
	end
	local ctx = ctxFor(player, p, root.Position)
	if not NT.Check(o, ctx) then
		pending[player] = nil
		return false, "Not any more"
	end
	local s = stateOf(p)
	if o.item then
		local price = priceOf(player, o)
		if price > 0 and not R.PlayerService.AddBeli(player, -price) then
			return false, "Not enough Doubloons"
		end
		R.InventoryService.AddItem(player, o.item, o.qty or 1)
	elseif o.cost then
		local entry = weaponEntry(p)
		if not entry then
			return false, "No weapon in hand"
		end
		local ok, msg = R.InventoryService.Pay(player, o.cost)
		if not ok then
			return false, msg
		end
		s.touch = { uid = entry.uid, untilT = os.time() + T.TouchSeconds, bonus = o.refineBonus or 0.1 }
	elseif o.shipPatch then
		local ship = shipNear(player, root.Position)
		if not ship then
			return false, "Your ship is not here"
		end
		local hp = math.min(ship.maxHp - ship.hp, ship.maxHp * o.shipPatch)
		local price = math.floor(R.RepService.Price(player, hp * (o.beliPerHp or 1)))
		if hp <= 0 then
			return false, "She's fine"
		end
		if not R.PlayerService.AddBeli(player, -price) then
			return false, "Not enough Doubloons"
		end
		R.ShipService.Patch(ship, hp)
		Net.FX("Repair", { pos = ship.root.Position, radius = 10, amount = math.floor(hp) }, ship.root.Position, 400)
	end
	if o.when and o.when.once then
		s.once[o.id] = true
	end
	pending[player] = nil
	R.PlayerService.MarkDirty(player)
	if o.cost then
		return true, "Master's touch: your next Forge of that weapon is safer (" .. math.floor(T.TouchSeconds / 60) .. " min)"
	end
	return true, "Deal!"
end

-- InventoryService Refine: + success for the weapon the Blacksmith tuned (used up by one Forge)
function NT.RefineBonus(player, entry)
	local p = R and R.PlayerService.Profile(player)
	local t = p and p.npcTalk and p.npcTalk.touch
	if not t or not entry or t.uid ~= entry.uid then
		return 0
	end
	p.npcTalk.touch = nil
	if os.time() > (t.untilT or 0) then
		return 0
	end
	return t.bonus or 0
end

-- ===== rumors =====
-- MobLife.OnDeath: the last boss (or mini boss) somebody brought down on this server
function NT.NoteKill(mob, top)
	local d = mob and mob.def
	if not d or not (d.isBoss or d.mini) or typeof(top) ~= "Instance" or not top:IsA("Player") then
		return
	end
	local island = mob.root and R.AffinityService.IslandAt(mob.root.Position)
	local isl = island and Islands.ById[island]
	lastBoss = { killer = top.DisplayName, boss = d.name, island = isl and isl.name or "the open sea", at = os.clock() }
end

local function names(list)
	if #list == 1 then
		return list[1]
	elseif #list == 2 then
		return list[1] .. " and " .. list[2]
	end
	return list[1] .. ", " .. list[2] .. " and " .. (#list - 2) .. " more"
end

local DEED = { Legend = "finish \"%s\"", Boss = "beat %s", Level = "reach %s", Card = "find a %s" }

-- one world line (or nil): the freshest kind of news first, the rest at random
function NT.Rumor()
	local L = T.Rumor.Lines
	local pool = {}
	if lastBoss and os.clock() - lastBoss.at < T.Rumor.BossFresh then
		table.insert(pool, string.format(rnd(L.Boss), lastBoss.killer, lastBoss.boss, lastBoss.island))
		table.insert(pool, pool[1]) -- fresh news is the talk of the bar
	end
	local vets = R.VeteranService and R.VeteranService.List and R.VeteranService.List() or {}
	if #vets > 0 then
		local v = rnd(vets)
		table.insert(pool, string.format(rnd(L.Veteran), v.name, v.island, names(v.names)))
	end
	local firsts = {}
	for _, e in ipairs(R.WorldFirstService and R.WorldFirstService.View() or {}) do
		if e.holder then
			table.insert(firsts, e)
		end
	end
	if #firsts > 0 then
		local e = rnd(firsts)
		table.insert(pool, string.format(rnd(L.First), e.holder, string.format(DEED[e.kind] or "do %s", e.label)))
	end
	if #pool == 0 then
		return rnd(L.Quiet)
	end
	return rnd(pool)
end

local function say(player, model, text, delay)
	task.delay(delay or 0.6, function()
		if player.Parent then
			Net.Push(player, "NpcSay", { model = model, text = text })
		end
	end)
end

-- ===== Informant =====
local function islandLevel(islandId)
	local isl = Islands.ById[islandId]
	return isl and isl.levels and isl.levels[1] or 1
end

local function chartPrice(player, islandId)
	return math.floor(R.RepService.Price(player, T.Informant.ChartPrice * islandLevel(islandId) ^ 0.6))
end

local function view(player, islandId)
	local p = R.PlayerService.Profile(player)
	if not p then
		return
	end
	local s = stateOf(p)
	local dig = s.dig
	local isl = Islands.ById[islandId]
	Net.Push(player, "InformantView", {
		island = islandId,
		islandName = isl and isl.name or islandId,
		chart = chartPrice(player, islandId),
		maps = R.InventoryService.Count(player, "TreasureMap"),
		dig = dig and { island = dig.island, islandName = Islands.ById[dig.island] and Islands.ById[dig.island].name or dig.island, tier = dig.tier } or nil,
		hint = R.RepService.Price(player, T.Informant.HintBeli),
		clue = T.Informant.ClueGems,
		line = rnd(T.Informant.Lines),
	})
end

local params
local function groundHit(x, z)
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
	end
	local roots = {}
	for _, n in ipairs({ "World", "Handmade" }) do
		local f = workspace:FindFirstChild(n)
		if f then
			table.insert(roots, f)
		end
	end
	params.FilterDescendantsInstances = roots
	return workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0), params)
end

-- a random open spot on the island: real ground (grass, sand, rock...), above the sea, away from the town NPCs
function NT.DigSpot(islandId)
	local isl = Islands.ById[islandId]
	if not isl then
		return nil
	end
	local I = T.Informant
	for _ = 1, I.SpotTries do
		local a, d = math.random() * math.pi * 2, isl.radius * (0.2 + 0.65 * math.sqrt(math.random()))
		local x, z = isl.x + math.cos(a) * d, (isl.z or 0) + math.sin(a) * d
		local hit = groundHit(x, z)
		if hit and hit.Position.Y > 3 and hit.Normal.Y > 0.8 and table.find(I.SpotMaterials, hit.Material.Name) then
			local clear = true
			for _, n in ipairs(R.WorldBuilder.NPCs()) do
				if (n.pos - hit.Position).Magnitude < I.SpotFromTown then
					clear = false
					break
				end
			end
			if clear then
				return hit.Position
			end
		end
	end
	return nil
end

local function syncDig(player, p)
	local dig = p and p.npcTalk and p.npcTalk.dig
	player:SetAttribute("TreasureDig", dig and string.format("%d|%d|%d|%s|%s", dig.x, dig.y, dig.z, dig.tier, dig.island) or "")
end

local function setDig(player, p, islandId, tier)
	local pos = NT.DigSpot(islandId)
	if not pos then
		return false
	end
	stateOf(p).dig = { island = islandId, x = math.floor(pos.X), y = math.floor(pos.Y), z = math.floor(pos.Z), tier = tier }
	syncDig(player, p)
	R.PlayerService.MarkDirty(player)
	return true
end

local function nearInformant(player)
	local ok, n = R.WorldBuilder.NearNPC(player, "Informant", 16)
	return ok and n
end

local function digReward(player, dig)
	local tier = Chests.Tiers[dig.tier] or Chests.Tiers.Silver
	local level = math.max(1, islandLevel(dig.island))
	local k = T.Informant.LevelBoost
	local beli = math.floor(tier.beli * level ^ 0.8 * k)
	local exp = math.floor(Formulas.BaseExpToNext(level) * tier.expPct * k)
	local items = {}
	for _, it in ipairs(tier.items or {}) do
		if it[1] ~= "TreasureMap" and math.random() < it[3] then
			table.insert(items, { id = it[1], qty = it[2] })
		end
	end
	local src = { kind = "chest" } -- talents / Relic Seeker count digs like chests
	local cd = R.PlayerService.Derived(player)
	local ck = 1 + (cd and cd.chestPct or 0)
	beli = math.floor(beli * ck * R.OriginService.RewardMult(R.PlayerService.Profile(player), src, "beli"))
	exp = math.floor(exp * ck)
	return beli, exp, items, src
end

-- ===== dev =====
function NT.Dev(player, cmd)
	local p = R.PlayerService.Profile(player)
	local root = R.PlayerService.Root(player)
	if not p or not root then
		return false, "no character"
	end
	local word, arg = string.match(cmd or "", "^(%S+)%s*(%S*)")
	if word == "offer" then
		local o = NT.OfferById[arg]
		if not o then
			return false, "offer: Patch | Freebie | MasterTouch | Wanted | Hull"
		end
		local best, bd
		for _, n in ipairs(R.WorldBuilder.NPCs()) do
			local d = (n.pos - root.Position).Magnitude
			if table.find(o.roles, n.role) and (not bd or d < bd) then
				best, bd = n, d
			end
		end
		if not best then
			return false, "no " .. table.concat(o.roles, "/") .. " NPC"
		end
		pending[player] = nil
		NT.Offer(player, o, best)
		return true, o.id .. " from " .. best.role .. " (" .. math.floor(bd) .. " studs; the button still checks the real condition)"
	elseif word == "dig" then
		local id = R.AffinityService.IslandAt(root.Position)
		if not id then
			return false, "stand on an island"
		end
		if not setDig(player, p, id, arg ~= "" and Chests.Tiers[arg] and arg or "Silver") then
			return false, "no open ground found"
		end
		return true, "Treasure X placed on " .. id
	elseif word == "rumor" then
		local line = NT.Rumor()
		R.PlayerService.Notify(player, "Rumor: " .. line, "info")
		return true, line
	elseif word == "informant" then
		local best, bd
		for _, n in ipairs(R.WorldBuilder.NPCs()) do
			local d = (n.pos - root.Position).Magnitude
			if n.role == "Informant" and (not bd or d < bd) then
				best, bd = n, d
			end
		end
		if not best then
			return false, "no Informant"
		end
		player.Character:PivotTo(CFrame.new(best.pos + best.model:GetPivot().LookVector * 6 + Vector3.new(0, 1, 0)))
		return true, "next to the Informant on " .. tostring(best.island)
	elseif word == "reset" then
		p.npcTalk = nil
		rest[player] = nil
		syncDig(player, p)
		return true, "offers + digs reset"
	end
	return false, "offer <id> | dig [tier] | rumor | informant | reset"
end

-- ===== talk =====
function NT.OnTalk(player, entry)
	if type(entry) ~= "table" then
		return
	end
	if entry.role == "Informant" then
		view(player, entry.island)
		return
	end
	local haven = T.Haven and T.Haven[entry.role] -- O2: Rumhold's Black Market / Fence / chief (shops = O3)
	if haven then
		say(player, entry.model, haven[math.random(1, #haven)], 0.3)
		return
	end
	if not T.Rumor.Roles[entry.role] then
		return
	end
	local now = os.clock()
	if lastRumor[player] and now - lastRumor[player] < T.Rumor.Cooldown then
		return
	end
	lastRumor[player] = now
	-- 0.1.228 Fruits v3 F4: while a strange fruit is out, the tavern keeper talks of where it grows
	local fruitLine = entry.role == "Tavern" and R.FruitService and R.FruitService.Rumor(player, entry.island)
	say(player, entry.model, fruitLine or NT.Rumor(), 0.8)
end

-- the Informant: beside each island's Tavern (else its Shop), facing the same way, on the ground found there
local function placeInformants()
	local MF = require(script.Parent.Parent.World.ModelFactory)
	local I = T.Informant
	local done = {}
	local anchors = {}
	for _, n in ipairs(R.WorldBuilder.NPCs()) do
		if n.island and (n.role == "Tavern" or (n.role == "Shop" and not anchors[n.island])) then
			if not anchors[n.island] or n.role == "Tavern" then
				anchors[n.island] = n
			end
		end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	for island, n in pairs(anchors) do
		if not done[island] then
			local cf = n.model:GetPivot()
			local feet = cf.Position.Y - 2.6
			local spot
			rp.FilterDescendantsInstances = { n.model, workspace:FindFirstChild("Monsters") }
			for _, dir in ipairs({ cf.RightVector, -cf.RightVector, (cf.RightVector - cf.LookVector).Unit, (-cf.RightVector - cf.LookVector).Unit }) do
				local at = cf.Position + dir * I.Offset
				local hit = workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -12, 0), rp)
				local wall = workspace:Raycast(cf.Position, dir * I.Offset, rp)
				if hit and not wall and math.abs(hit.Position.Y - feet) < 1.6 then
					spot = Vector3.new(at.X, hit.Position.Y + 2.6, at.Z)
					break
				end
			end
			if spot then
				local m = MF.NPC(I.Name, I.Color, I.Hat)
				m:PivotTo(CFrame.lookAt(spot, spot + cf.LookVector))
				m:SetAttribute("Role", "Informant")
				m:SetAttribute("Island", island)
				m:SetAttribute("SubTitle", "Maps & Whispers")
				MF.Billboard(m.PrimaryPart, I.Name, "Maps & Whispers", Color3.fromRGB(255, 230, 120), 5.5)
				local prompt = Instance.new("ProximityPrompt")
				prompt.ActionText = "Talk"
				prompt.ObjectText = I.Name
				prompt.HoldDuration = 0
				prompt.MaxActivationDistance = 12
				prompt.RequiresLineOfSight = false
				prompt.Parent = m.PrimaryPart
				CollectionService:AddTag(m, "NPC")
				m.Parent = n.model.Parent
				R.WorldBuilder.AddNPC(m)
				done[island] = true
			else
				warn("[NpcTalk] no room for the Informant on", island)
			end
		end
	end
end

function NT.Init(registry)
	R = registry
	Net.Handle("NpcOfferTake", take, 0.5)
	Net.Handle("NpcOfferSkip", function(player)
		pending[player] = nil
		return true
	end, 0.3)
	Net.Handle("InfoChart", function(player)
		local n = nearInformant(player)
		local p = R.PlayerService.Profile(player)
		if not n or not p then
			return false, "Stand near the Informant"
		end
		if stateOf(p).dig then
			return false, "Dig up the treasure you already have first"
		end
		local price = chartPrice(player, n.island)
		if not R.PlayerService.AddBeli(player, -price) then
			return false, "Not enough Doubloons"
		end
		if not setDig(player, p, n.island, T.Informant.ChartTier) then
			R.PlayerService.AddBeli(player, price)
			return false, "No safe ground to mark today"
		end
		view(player, n.island)
		return true, "Treasure Chart: an X is marked on this island"
	end, 0.8)
	Net.Handle("InfoDecode", function(player)
		local n = nearInformant(player)
		local p = R.PlayerService.Profile(player)
		if not n or not p then
			return false, "Stand near the Informant"
		end
		if stateOf(p).dig then
			return false, "Dig up the treasure you already have first"
		end
		if R.InventoryService.Count(player, "TreasureMap") < 1 then
			return false, "You have no Treasure Map"
		end
		if not setDig(player, p, n.island, T.Informant.MapTier) then
			return false, "No safe ground to mark today"
		end
		R.InventoryService.RemoveItem(player, "TreasureMap", 1)
		view(player, n.island)
		return true, "Map decoded: a rich X is marked on this island"
	end, 0.8)
	Net.Handle("InfoHint", function(player, data)
		local n = nearInformant(player)
		local p = R.PlayerService.Profile(player)
		if not n or not p then
			return false, "Stand near the Informant"
		end
		local clear = type(data) == "table" and data.clear == true
		local hint = R.LegendService.NextHint(R.LegendService.StateOf(p), n.island, clear)
		if not hint then
			return false, "\"Nothing left on this island I could sell you.\""
		end
		if clear then
			if not R.PearlService.Spend(player, T.Informant.ClueGems, "informant_clue", true) then
				return false, "Not enough Gems"
			end
		elseif not R.PlayerService.AddBeli(player, -R.RepService.Price(player, T.Informant.HintBeli)) then
			return false, "Not enough Doubloons"
		end
		say(player, n.model, hint, 0.1)
		return { ok = true, msg = clear and "A clear clue" or "A whisper", data = { hint = hint } }
	end, 1)
	Net.Handle("TreasureDig", function(player)
		local p = R.PlayerService.Profile(player)
		local dig = p and p.npcTalk and p.npcTalk.dig
		local root = R.PlayerService.Root(player)
		if not dig or not root then
			return false, "No treasure marked"
		end
		local spot = Vector3.new(dig.x, dig.y, dig.z)
		if (root.Position - spot).Magnitude > T.Informant.DigRange + 4 then
			return false, "Not here: find the X"
		end
		p.npcTalk.dig = nil
		syncDig(player, p)
		local beli, exp, items, src = digReward(player, dig)
		R.PlayerService.AddBeli(player, beli)
		R.PlayerService.GiveExp(player, exp, math.floor(exp * 0.5), nil, src)
		for _, it in ipairs(items) do
			R.InventoryService.AddItem(player, it.id, it.qty)
		end
		R.PlayerService.MarkDirty(player)
		Net.FX("TreasureUp", { pos = spot, tier = dig.tier }, spot, 200)
		Net.Push(player, "Loot", { beli = beli, items = items, pos = spot })
		pcall(R.QuestService.Event, player, "Treasure", dig.island)
		return true, "Treasure!"
	end, 1)
end

function NT.Start()
	task.spawn(function()
		local ok, err = pcall(placeInformants)
		if not ok then
			warn("[NpcTalk] informants:", err)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		pending[player], rest[player], lastRumor[player] = nil, nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(T.Tick)
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				local p = R.PlayerService.Profile(player)
				local root = R.PlayerService.Root(player)
				if p and player:GetAttribute("TreasureDig") == nil then
					syncDig(player, p) -- first tick after the save loaded: show a dig left from last time
				end
				if p and root then
					local ok, err = pcall(tryOffer, player, p, root.Position, now)
					if not ok then
						warn("[NpcTalk]", err)
					end
				end
			end
		end
	end)
end

return NT
