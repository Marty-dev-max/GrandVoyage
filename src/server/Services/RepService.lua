-- RepService (remake R6 L2, docs/Plan-LivingWorld.md): faction memory. Saved as p.rep = { Marine, Pirate, Town }.
-- Fed by MonsterService (kills), MobBrain.Deed (spared / robbed / ruthless) and PvPService.OnShipSunk (NPC ships).
-- Read by MonsterService / MobBrain through the player attributes RepTier_<faction> (-2..2) and by the shops through
-- RepService.Price (player attribute ShopMult for the client's price tags). Numbers + monster lists: Config/Factions.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local F = require(ReplicatedStorage.Shared.Config.Factions)

local RS = {}
local R

function RS.Init(registry)
	R = registry
end

local function repOf(p)
	p.rep = p.rep or {}
	for _, id in ipairs(F.Order) do
		p.rep[id] = tonumber(p.rep[id]) or 0
	end
	return p.rep
end

-- the standing that counts: own side bonus, a Marine's view of your bounty
function RS.Score(p, id)
	local s = repOf(p)[id]
	if id == "Marine" then
		if p.faction == "Marine" then
			s += F.JoinBonus
		end
		s -= math.min(F.BountyMax, math.floor((p.bounty or 0) / F.BountyPer))
	elseif id == "Pirate" and p.faction == "Pirate" then
		s += F.JoinBonus
	end
	return math.clamp(s, F.Min, F.Max)
end

-- sets RepTier_<id> + ShopMult; `say` = toast tier changes
function RS.Refresh(player, say)
	local p = R.PlayerService.Profile(player)
	if not p then
		return
	end
	for _, id in ipairs(F.Order) do
		local t = F.TierOf(RS.Score(p, id))
		local old = player:GetAttribute("RepTier_" .. id)
		if old ~= t.tier then
			player:SetAttribute("RepTier_" .. id, t.tier)
			if say and old ~= nil then
				R.PlayerService.Notify(player, F.Info[id].name .. " now see you as " .. string.upper(t.id), t.tier > old and "good" or "bad")
			end
		end
	end
	player:SetAttribute("ShopMult", F.ShopMult[player:GetAttribute("RepTier_Town") or 0] or 1)
end

-- changes = { Marine = n, Pirate = n, Town = n, Own = n }, own = the faction "Own" means
local function apply(player, changes, own)
	local p = R.PlayerService.Profile(player)
	if not p or not changes then
		return
	end
	local rep = repOf(p)
	for k, n in pairs(changes) do
		local id = k == "Own" and own or k
		if id and rep[id] then
			rep[id] = math.clamp(rep[id] + n, F.Min, F.Max)
		end
	end
	R.PlayerService.MarkDirty(player)
	RS.Refresh(player, true)
end

-- R4 Sea Events: a plain change { Town = n, Marine = n, Pirate = n }
function RS.Add(player, changes)
	apply(player, changes)
end

function RS.OnKill(player, def)
	local f = def and F.Of[def.id]
	if f then
		apply(player, F.Rogue[def.id] and F.Gain.Kill.Rogue or F.Gain.Kill[f])
	end
end

-- kind = "spared" | "robbed" | "arrested" (F5b, a Marine's answer) | "ruthless" (MobBrain.Deed)
function RS.OnDeed(player, kind, def)
	local g = kind == "spared" and F.Gain.Spare or kind == "robbed" and F.Gain.Rob or kind == "arrested" and F.Gain.Arrest
		or kind == "ruthless" and F.Gain.Ruthless
	if g then
		apply(player, g, def and F.Of[def.id])
	end
	if R.AffinityService then
		pcall(R.AffinityService.OnDeed, player, kind) -- U4: the island you stand on remembers it too
	end
end

function RS.OnShipSunk(player, npcDef)
	local f = npcDef and npcDef.faction
	if f and F.Gain.Ship[f] then
		apply(player, F.Gain.Ship[f])
	end
end

-- shop price per unit for this player (Town standing)
function RS.Price(player, base)
	return math.max(1, math.ceil((base or 0) * (player:GetAttribute("ShopMult") or 1)))
end

function RS.State(p)
	local out = { deeds = p.deeds or {}, list = {} }
	for _, id in ipairs(F.Order) do
		local s = RS.Score(p, id)
		table.insert(out.list, { id = id, raw = repOf(p)[id], score = s, tier = F.TierOf(s).tier })
	end
	return out
end

function RS.Start()
	R.DataService.Loaded:Connect(function(player)
		RS.Refresh(player)
	end)
	Net.Handle("RepState", function(player)
		local p = R.PlayerService.Profile(player)
		if not p then
			return false
		end
		return { ok = true, data = RS.State(p) }
	end, 0.3)
	-- faction / bounty change elsewhere (Marine Registrar, PvP): picked up here; bad standings slowly fade
	task.spawn(function()
		local forgive = {}
		while true do
			task.wait(10)
			for _, pl in ipairs(Players:GetPlayers()) do
				local p = R.PlayerService.Profile(pl)
				if p then
					forgive[pl] = (forgive[pl] or 0) + 10
					if forgive[pl] >= F.ForgiveEvery then
						forgive[pl] = 0
						local rep = repOf(p)
						for _, id in ipairs(F.Order) do
							if rep[id] < 0 then
								rep[id] = math.min(0, rep[id] + 1)
							end
						end
					end
					RS.Refresh(pl, true)
				end
			end
			for pl in pairs(forgive) do
				if not pl.Parent then
					forgive[pl] = nil
				end
			end
		end
	end)
end

return RS
