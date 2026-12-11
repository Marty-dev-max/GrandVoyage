-- StoreService (v0.24.0, owner): BENEFITS + BOOSTS (Config/Store), paid with Gems (PearlService.Spend) or Robux
-- (developer products, PearlService's ProcessReceipt hands them here), for yourself or as a gift to a player in this
-- server. A Robux gift is registered first (StoreBuyRobux stores the recipient), then the receipt grants it; receipts
-- are recorded in the buyer's profile so a purchase is never granted twice. v0.24.9: cancelled prompts drop the gift
-- target, Boss Respawn cannot be bought while every boss is up (kept as a token if that changes mid-purchase).
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local StoreCfg = require(Shared.Config.Store)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names

local Store = {}
local R
local byId, byProduct = {}, {}
for _, list in ipairs({ StoreCfg.Benefits, StoreCfg.Boosts }) do
	for _, it in ipairs(list) do
		byId[it.id] = it
		if it.productId and it.productId ~= 0 then
			byProduct[it.productId] = it
		end
	end
end
local pendingGift = {} -- buyer -> { id, to (Player), t }
-- 0.1.349-remake: Boss Respawn bought from a boss's respawn board targets that boss (buyer -> { boss = islandId, t })
local pendingBoss = {}

local BOOST_ATTR = { exp = "BoostExp", drop = "BoostDrop", fruit = "BoostFruit" }

function Store.Init(registry)
	R = registry
end

-- boosts belong to the ACCOUNT (every character slot), v0.24.14 (DataService.Boosts / AddBoost)
local function boosts(player)
	return R.DataService.Boosts(player.UserId)
end

function Store.BoostActive(player, kind)
	return (boosts(player)[kind] or 0) > os.time()
end

-- saves from before v0.24.14 kept boosts on the character: move what is left to the account
local function migrate(player)
	local p = R.DataService.Get(player)
	if p and p.boosts then
		for kind, untilT in pairs(p.boosts) do
			local left = (tonumber(untilT) or 0) - os.time()
			if left > 0 then
				R.DataService.AddBoost(player.UserId, kind, left)
			end
		end
		p.boosts = nil
		R.PlayerService.MarkDirty(player)
	end
end

function Store.SetAttributes(player)
	for kind, attr in pairs(BOOST_ATTR) do
		local untilT = boosts(player)[kind] or 0
		player:SetAttribute(attr, untilT > os.time() and untilT or nil)
	end
end

-- refund every spent stat point (Reset Stats)
local function resetStats(player, p)
	local Formulas = require(ReplicatedStorage.Shared.Modules.Formulas)
	local refund = 0
	for _, stat in ipairs(Formulas.StatNames) do
		refund += p.stats[stat] or 0 -- remake: 1 point per +1, attributes start at 0
		p.stats[stat] = 0
	end
	p.statPoints += refund
	R.PlayerService.Recompute(player)
	return refund
end

-- apply an item to `to`. Returns ok, message for the recipient. `boss` = island id when Boss Respawn came from
-- that boss's respawn board (only that boss comes back)
local function grant(to, it, fromName, boss)
	local p = R.DataService.Get(to)
	if not p then
		return false, "Player is not in the game"
	end
	p.storeTokens = p.storeTokens or {}
	local msg
	if it.boost then
		R.DataService.AddBoost(to.UserId, it.boost, it.minutes * 60)
		msg = it.name .. " active on every character!"
	elseif it.id == "ResetStats" then
		msg = "Stats reset: " .. resetStats(to, p) .. " points refunded"
	elseif it.id == "ResetTalents" then
		local n = #(p.talents or {})
		if R.TalentService.Reset(to) then
			msg = "Talents reset: " .. n .. " cards back to pick (press T)"
		else
			-- nothing to reset by the time the receipt came: keep it for later
			p.storeTokens.ResetTalents = (p.storeTokens.ResetTalents or 0) + 1
			msg = "Talent Reset saved for later"
		end
	elseif it.id == "LegendRewind" then
		-- U1: a token, spent on the story you pick in Quests -> Legends (LegendService "LegendRewind")
		p.storeTokens.LegendRewind = (p.storeTokens.LegendRewind or 0) + 1
		msg = "Legend Rewind ready (" .. p.storeTokens.LegendRewind .. "): pick a finished story in Quests -> Legends"
		if R.LegendService and R.LegendService.Refresh then
			R.LegendService.Refresh(to)
		end
	elseif it.id == "FruitRemover" then
		if p.fruit and R.FruitService.RemoveFruit then
			R.FruitService.RemoveFruit(to)
			msg = SN.Text("Your Cursed Fruit is gone: you can eat a new one")
		else
			p.storeTokens.FruitRemover = (p.storeTokens.FruitRemover or 0) + 1
			msg = "Fruit Remover saved: use it from the Store when you have a fruit"
		end
	elseif it.tokiColor then
		-- v0.25.72: the color picker for that Toki is yours (Panels.TokiColor -> TokiService "SetTokiColor")
		p.tokiColorPick = p.tokiColorPick or {}
		p.tokiColorPick[it.tokiColor] = true
		msg = it.name .. " unlocked: pick it in Stats (palette button)"
		Net.Push(to, "OpenPanel", { name = "TokiColor", args = { kind = it.tokiColor } })
	elseif it.id == "BossRespawn" and boss then
		local name = R.BossService.NameOf(boss)
		if R.BossService.RespawnNow(boss) then
			Net.PushAll("Announce", { text = "👑 " .. to.DisplayName .. " called " .. name .. " back!", rarity = "Legendary" })
			msg = name .. " is back!"
		else
			-- it respawned between the prompt and the receipt: keep it for later (Store -> Benefits)
			p.storeTokens.BossRespawn = (p.storeTokens.BossRespawn or 0) + 1
			msg = name .. " is already up: Boss Respawn saved, use it from the Store later"
		end
	elseif it.id == "BossRespawn" then
		local n = R.BossService.RespawnAllNow and R.BossService.RespawnAllNow() or 0
		if n > 0 then
			Net.PushAll("Announce", { text = "👑 " .. to.DisplayName .. " called the bosses back! (" .. n .. ")", rarity = "Legendary" })
			msg = "Bosses respawning: " .. n
		else
			-- every boss was already up (it respawned between the prompt and the receipt): keep it for later
			p.storeTokens.BossRespawn = (p.storeTokens.BossRespawn or 0) + 1
			msg = "Every boss is up: Boss Respawn saved, use it from the Store later"
		end
	end
	Store.SetAttributes(to)
	R.PlayerService.MarkDirty(to)
	if fromName then
		R.PlayerService.Notify(to, "🎁 " .. fromName .. " gifted you " .. it.name .. "! " .. (msg or ""), "good")
	else
		R.PlayerService.Notify(to, "🛍️ " .. (msg or it.name), "good")
	end
	return true, msg
end

-- an item that would do nothing right now (v0.24.9: Boss Respawn with every boss alive wasted the purchase)
local function uselessNow(it, to, boss)
	if it.id == "BossRespawn" and boss and not R.BossService.IsDown(boss) then
		return R.BossService.NameOf(boss) .. " is already up"
	end
	if it.id == "BossRespawn" and R.BossService.DownCount and R.BossService.DownCount() == 0 then
		return "Every boss is already up: buy it when one is defeated"
	end
	if it.id == "ResetTalents" and to then
		local p = R.DataService.Get(to)
		if not p or #(p.talents or {}) == 0 then
			return "No Talent cards to reset yet"
		end
	end
	if it.id == "LegendRewind" and to then
		local p = R.DataService.Get(to)
		if not p or not (R.LegendService and R.LegendService.CanRewindAny(p)) then
			return "No finished Unique Scenario with a choice yet (Quests -> Legends)"
		end
	end
	-- a Toki color needs that Toki, and only once
	if it.tokiColor and to then
		local p = R.DataService.Get(to)
		if not p or not R.TokiService.Has(p, it.tokiColor) then
			return (to.DisplayName or "They") .. " does not have the " .. it.tokiColor .. SN.Text(" Toki")
		end
		if p.tokiColorPick and p.tokiColorPick[it.tokiColor] then
			return "Already unlocked: pick the color in Stats"
		end
	end
	return nil
end

-- data.boss (respawn board): an island id with a boss, only for Boss Respawn. nil = none given, false = invalid
local function bossOf(it, data)
	if data.boss == nil then
		return nil
	end
	if it.id ~= "BossRespawn" or type(data.boss) ~= "string" or #data.boss > 40 or R.BossService.IsDown(data.boss) == nil then
		return false
	end
	return data.boss
end

local function recipientOf(player, toUserId)
	if toUserId == nil or tonumber(toUserId) == player.UserId then
		return player
	end
	local to = Players:GetPlayerByUserId(tonumber(toUserId) or 0)
	if not to or not R.DataService.Get(to) then
		return nil
	end
	return to
end

-- PearlService.processReceipt asks here first; returns a decision or nil (not a store product)
function Store.Receipt(info)
	local it = byProduct[info.ProductId]
	if not it then
		return nil
	end
	local buyer = Players:GetPlayerByUserId(info.PlayerId)
	local p = buyer and R.DataService.Get(buyer)
	if not p then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	p.receipts = p.receipts or {}
	if p.receipts[info.PurchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local pend = pendingGift[buyer]
	local to = buyer
	if pend and pend.id == it.id and os.clock() - pend.t < 600 and pend.to.Parent and R.DataService.Get(pend.to) then
		to = pend.to
	end
	pendingGift[buyer] = nil
	local pb = pendingBoss[buyer]
	local boss = it.id == "BossRespawn" and to == buyer and pb and os.clock() - pb.t < 600 and pb.boss or nil
	pendingBoss[buyer] = nil
	p.receipts[info.PurchaseId] = true
	local ok = grant(to, it, to ~= buyer and buyer.DisplayName or nil, boss)
	if not ok and to ~= buyer then
		grant(buyer, it)
	end
	if to ~= buyer then
		R.PlayerService.Notify(buyer, "🎁 Gift sent to " .. to.DisplayName .. ": " .. it.name, "good")
	end
	if to ~= buyer then
		pcall(R.DataService.Save, to)
	end
	-- the item is already applied, so the receipt mark stays in memory either way: if the save failed, Roblox retries
	-- and this session answers Granted without granting twice (the autosave / leave save writes it later)
	if R.DataService.Save(buyer) == false then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function Store.Start()
	R.DataService.Loaded:Connect(function(player)
		migrate(player)
		Store.SetAttributes(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		pendingGift[player] = nil
		pendingBoss[player] = nil
	end)
	-- a cancelled Robux prompt must not leave the gift target behind (the next own purchase would go to them)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, purchased)
		local buyer = Players:GetPlayerByUserId(userId)
		local pend = buyer and pendingGift[buyer]
		if pend and not purchased and byProduct[productId] and byProduct[productId].id == pend.id then
			pendingGift[buyer] = nil
		end
		if buyer and not purchased and byProduct[productId] and byProduct[productId].id == "BossRespawn" then
			pendingBoss[buyer] = nil
		end
	end)
	-- boost timers run out: clear the attributes (the HUD timer reads them)
	task.spawn(function()
		while true do
			task.wait(15)
			for _, pl in ipairs(Players:GetPlayers()) do
				pcall(Store.SetAttributes, pl)
			end
		end
	end)

	Net.Handle("StoreInfo", function(player)
		local p = R.DataService.Get(player)
		return true, nil, { boosts = boosts(player), tokens = p.storeTokens or {}, gems = (p.pearls or 0) + (p.pearlsBound or 0) }
	end, 0.5)

	Net.Handle("StoreBuyGems", function(player, data)
		local it = byId[data.id]
		if not it or not it.gems then
			return false, "Unknown item"
		end
		local boss = bossOf(it, data)
		if boss == false then
			return false, "Unknown boss"
		end
		local to = boss and player or recipientOf(player, data.to)
		if not to then
			return false, "That player is not here"
		end
		local why = uselessNow(it, to, boss)
		if why then
			return false, why
		end
		if not R.PearlService.Spend(player, it.gems, "store:" .. it.id .. (boss and (":" .. boss) or "") .. (to ~= player and (":gift:" .. to.UserId) or ""), true) then
			return false, "Not enough Gems"
		end
		local ok, msg = grant(to, it, to ~= player and player.DisplayName or nil, boss)
		if to ~= player then
			return ok, "🎁 Gift sent to " .. to.DisplayName
		end
		return ok, msg
	end, 0.6)

	Net.Handle("StoreBuyRobux", function(player, data)
		local it = byId[data.id]
		if not it then
			return false, "Unknown item"
		end
		if not it.productId or it.productId == 0 then
			return false, "Robux purchase coming soon (use Gems)"
		end
		local boss = bossOf(it, data)
		if boss == false then
			return false, "Unknown boss"
		end
		local to = boss and player or recipientOf(player, data.to)
		if not to then
			return false, "That player is not here"
		end
		local why = uselessNow(it, to, boss)
		if why then
			return false, why
		end
		pendingGift[player] = to ~= player and { id = it.id, to = to, t = os.clock() } or nil
		pendingBoss[player] = boss and { boss = boss, t = os.clock() } or nil
		MarketplaceService:PromptProductPurchase(player, it.productId)
		return true
	end, 1)

	Net.Handle("StoreUseToken", function(player, data)
		local p = R.DataService.Get(player)
		local it = byId[data.id]
		p.storeTokens = p.storeTokens or {}
		if not it or (p.storeTokens[it.id] or 0) <= 0 then
			return false, "You have none"
		end
		if it.id == "FruitRemover" and not p.fruit then
			return false, SN.Text("You have no Cursed Fruit")
		end
		local why = uselessNow(it, player)
		if why then
			return false, why
		end
		p.storeTokens[it.id] -= 1
		return grant(player, it)
	end, 1)
end

return Store
