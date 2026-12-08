-- World Firsts (0.1.101, owner pick A; docs/Plan-Legends.md 9c, list in Config/WorldFirsts). Counted across the WHOLE
-- game: one DataStore key per feat holds the first Keep players { u, n, t }. Rank 1 = title "World First: <x>" (Mythic)
-- + a banner in every server (MessagingService), ranks 2..Keep = "Pioneer: <x>" (Epic). Show only, no power.
-- Save: p.worldFirsts = { [key] = rank } (0 = list was full, so we never ask the store again for that feat).
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Cfg = require(Shared.Config.WorldFirsts)
local Net = require(Shared.Modules.Net)

local WF = {}
local R
local STORE = "GV_WorldFirst_r1" .. (RunService:IsStudio() and "_studio" or "")
local TOPIC = "GV_WorldFirst_r1"
local store
local board = {} -- [key] = list from the store (refreshed every few minutes)

local function getStore()
	if not store then
		local ok, s = pcall(DataStoreService.GetDataStore, DataStoreService, STORE)
		store = ok and s or nil
	end
	return store
end

-- pure: put uid in list; returns rank (0 = full) and whether the list changed
function WF.Insert(list, uid, name, now)
	for i, e in ipairs(list) do
		if e.u == uid then
			return i, false
		end
	end
	if #list >= Cfg.Keep then
		return 0, false
	end
	table.insert(list, { u = uid, n = name, t = now })
	return #list, true
end

local function announce(name, label)
	Net.PushAll("WorldFirst", { name = name, label = label })
end

local function reward(player, key, rank)
	local e = Cfg.ById[key]
	if rank == 1 then
		R.TitleService.Grant(player, "WF_" .. key)
		local msg = { name = player.DisplayName, label = e.label }
		if not pcall(MessagingService.PublishAsync, MessagingService, TOPIC, msg) then
			announce(msg.name, msg.label) -- this server at least
		end
	elseif rank > 1 then
		R.TitleService.Grant(player, "PI_" .. key)
	end
	local p = R.PlayerService.Profile(player)
	if p then
		R.TitleService.SetAttributes(player, p)
	end
end

-- called by the feat's owner system (LegendService ending, boss kill, max level, Mythic card)
function WF.Claim(player, key)
	local p = R.PlayerService.Profile(player)
	if not (p and Cfg.ById[key]) then
		return
	end
	p.worldFirsts = p.worldFirsts or {}
	if p.worldFirsts[key] ~= nil then
		return
	end
	local s = getStore()
	if not s then
		return
	end
	p.worldFirsts[key] = -1 -- in flight: a second event can't claim twice
	task.spawn(function()
		local rank
		local ok, list = pcall(s.UpdateAsync, s, key, function(old)
			local l = type(old) == "table" and old or {}
			local changed
			rank, changed = WF.Insert(l, player.UserId, player.DisplayName, os.time())
			return changed and l or nil
		end)
		if not ok or rank == nil then
			p.worldFirsts[key] = nil -- store down: try again on the next event
			warn("[WorldFirst] " .. key .. ": " .. tostring(list))
			return
		end
		if type(list) == "table" then
			board[key] = list
		end
		p.worldFirsts[key] = rank
		R.PlayerService.MarkDirty(player)
		if player.Parent then
			reward(player, key, rank)
			if rank == 1 then
				pcall(R.RecruitService.Ideal, player, "WorldFirst") -- N6 (Glory): the very first in the world
			end
		end
	end)
end

-- for the Hall of Firsts board + Quests -> Legends: holder of each feat, then how many Pioneers
function WF.View()
	local out = {}
	for _, e in ipairs(Cfg.List) do
		local l = board[e.key] or {}
		table.insert(out, { key = e.key, label = e.label, kind = e.kind, holder = l[1] and l[1].n, n = #l })
	end
	return out
end

local function refreshBoard()
	local s = getStore()
	if not s then
		return
	end
	for _, e in ipairs(Cfg.List) do
		local ok, l = pcall(s.GetAsync, s, e.key)
		if ok and type(l) == "table" then
			board[e.key] = l
		end
		task.wait(0.5)
	end
end

function WF.Init(registry)
	R = registry
end

function WF.Start()
	pcall(MessagingService.SubscribeAsync, MessagingService, TOPIC, function(m)
		local d = m.Data
		if type(d) == "table" and type(d.name) == "string" and type(d.label) == "string" then
			announce(d.name, d.label)
		end
	end)
	task.spawn(function()
		while true do
			refreshBoard()
			task.wait(300)
		end
	end)
	Net.Handle("WorldFirsts", function()
		return true, nil, WF.View()
	end, 2)
end

-- Dev tab (Studio store only): wipe every list + your own claims
function WF.Clear(player)
	if not RunService:IsStudio() then
		return false, "Studio only"
	end
	local s = getStore()
	for _, e in ipairs(Cfg.List) do
		if s then
			pcall(s.RemoveAsync, s, e.key)
		end
		board[e.key] = nil
	end
	local p = R.PlayerService.Profile(player)
	if p then
		p.worldFirsts = {}
		for _, e in ipairs(Cfg.List) do
			if p.titles then
				p.titles["WF_" .. e.key], p.titles["PI_" .. e.key] = nil, nil
			end
		end
		R.TitleService.SetAttributes(player, p)
		R.PlayerService.MarkDirty(player)
	end
	return true
end

return WF
