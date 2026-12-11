-- Global Power board (0.1.433, owner: "TOP 50 POWER" counts everyone who ever played, all servers, all time).
-- One OrderedDataStore (GameConfig.PowerBoardStore, "_studio" in Studio) keyed tostring(UserId) holds each player's
-- BEST base Power (Formulas.Power without buffs, so a short buff never sticks on the board). Written on join (default),
-- when it grows (at most every WriteEvery s per player) and on leave / shutdown. Every ReadEvery s the server reads the
-- top FetchTop with GetSortedAsync (one call), looks up display names once (UserService, cached), merges the players
-- in this server (their fresh value) and pushes the list to every client (`PowerBoard` push; Controllers/PowerBoard).
-- DataStores down (Studio without API access, Lune): the list is just this server's players (global = false).
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Formulas = require(Shared.Modules.Formulas)
local Net = require(Shared.Modules.Net)

local PB = {}
local R

PB.Show = 50 -- rows on the board
PB.FetchTop = 100 -- one GetSortedAsync page: ranks 51..100 still tell a player "your rank"
PB.ReadEvery = 90
PB.WriteEvery = 120
PB.LiveEvery = 10 -- re-merge this server's players + push when something changed

local STORE = (GameConfig.PowerBoardStore or "GV_Power_r1") .. (RunService:IsStudio() and "_studio" or "")
local store, storeFailed
local sorted = {} -- last good read: { { u = userId, p = power } } best first
local global = false -- the last read worked
local names = {} -- [userId] = display name
local best = {} -- [player] = best base Power seen (stored or this session)
local written = {} -- [player] = value the store has
local lastWrite = {} -- [player] = os.clock()
local lastPushed = ""

local function getStore()
	if not store and not storeFailed then
		local ok, s = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, STORE)
		if ok and s then
			store = s
		else
			storeFailed = true
		end
	end
	return store
end

local function retry(fn, ...)
	for i = 1, 3 do
		local ok, res = pcall(fn, ...)
		if ok then
			return true, res
		end
		if i == 3 then
			return false, res
		end
		task.wait(2 * i)
	end
	return false, nil
end

-- base Power of a loaded player (no buffs), nil before the profile loads
function PB.BasePower(player)
	local p = R and R.PlayerService.Profile(player)
	if not p then
		return nil
	end
	local ok, d = pcall(Formulas.Compute, p, nil)
	if not (ok and d) then
		return nil
	end
	return math.max(0, math.floor(Formulas.Power(d, p.baseLevel or 1)))
end

-- no API access (Studio setting off, Lune): stop asking, fall back to this server's list
local function noAccess(err)
	local m = tostring(err)
	if m:find("403") or m:find("API") or m:find("Studio") then
		storeFailed, store = true, nil
		global = false
	end
end

local inflight = {}
local function write(player)
	local s = getStore()
	local v = best[player]
	if not (s and v) or written[player] == v or inflight[player] then
		return
	end
	inflight[player] = true
	lastWrite[player] = os.clock()
	local key = tostring(player.UserId)
	local stored
	local ok, res = retry(s.UpdateAsync, s, key, function(old)
		stored = tonumber(old) or 0
		if v <= stored then
			return nil -- keep the stored best
		end
		return v
	end)
	inflight[player] = nil
	if ok then
		written[player] = math.max(v, stored or 0)
		-- a returning player: the store already holds a higher best from an earlier visit
		if stored and best[player] and stored > best[player] then
			best[player] = stored
		end
	else
		warn("[PowerBoard] write " .. key .. ": " .. tostring(res))
		noAccess(res)
	end
end

-- pure: merge the stored list with this server's players (their own best wins), sorted, ties by UserId
function PB.Merge(list, live)
	local byU, out = {}, {}
	for _, e in ipairs(list) do
		local cur = byU[e.u]
		if not cur then
			cur = { u = e.u, p = e.p }
			byU[e.u] = cur
			table.insert(out, cur)
		elseif e.p > cur.p then
			cur.p = e.p
		end
	end
	for u, p in pairs(live) do
		local cur = byU[u]
		if not cur then
			cur = { u = u, p = p }
			byU[u] = cur
			table.insert(out, cur)
		elseif p > cur.p then
			cur.p = p
		end
	end
	table.sort(out, function(a, b)
		if a.p ~= b.p then
			return a.p > b.p
		end
		return a.u < b.u
	end)
	return out
end

local function lookupNames(ids)
	local need = {}
	for _, u in ipairs(ids) do
		if not names[u] then
			local pl = Players:GetPlayerByUserId(u)
			if pl then
				names[u] = pl.DisplayName
			elseif u > 0 then
				table.insert(need, u)
			end
		end
	end
	if #need == 0 then
		return
	end
	local ok, infos = pcall(function()
		return game:GetService("UserService"):GetUserInfosByUserIdsAsync(need)
	end)
	if ok and type(infos) == "table" then
		for _, info in ipairs(infos) do
			if type(info) == "table" and info.Id then
				names[info.Id] = info.DisplayName or info.Username
			end
		end
	end
	for _, u in ipairs(need) do
		if not names[u] then
			local ok2, n = pcall(Players.GetNameFromUserIdAsync, Players, u)
			names[u] = (ok2 and n) or nil
		end
	end
end

function PB.View()
	local live = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if best[pl] then
			live[pl.UserId] = best[pl]
			names[pl.UserId] = pl.DisplayName
		end
	end
	local merged = PB.Merge(global and sorted or {}, live)
	local rows = {}
	for i, e in ipairs(merged) do
		if i > PB.FetchTop then
			break
		end
		-- names only for the shown rows (rank 51+ only matters to that player: "your rank")
		rows[i] = { u = e.u, p = e.p, n = i <= PB.Show and (names[e.u] or ("Sailor " .. e.u)) or nil }
	end
	return { global = global, rows = rows }
end

local function push()
	local v = PB.View()
	local sig = tostring(v.global)
	for _, e in ipairs(v.rows) do
		sig ..= "|" .. e.u .. ":" .. e.p .. ":" .. (e.n or "")
	end
	if sig ~= lastPushed then
		lastPushed = sig
		Net.PushAll("PowerBoard", v)
	end
end

local function read()
	local s = getStore()
	if not s then
		global = false
		return
	end
	local ok, page = retry(function()
		return s:GetSortedAsync(false, PB.FetchTop):GetCurrentPage()
	end)
	if not (ok and type(page) == "table") then
		global = false
		noAccess(page)
		return
	end
	local list = {}
	for _, item in ipairs(page) do
		local u, p = tonumber(item.key), tonumber(item.value)
		if u and p then
			table.insert(list, { u = u, p = p })
		end
	end
	local ids = {}
	for i = 1, math.min(PB.Show, #list) do
		ids[i] = list[i].u
	end
	lookupNames(ids)
	sorted, global = list, true
end

-- refresh this server's players: their best grows with them; write it when due
local function tick()
	for _, pl in ipairs(Players:GetPlayers()) do
		local v = PB.BasePower(pl)
		if v then
			if not best[pl] then
				best[pl] = v
				task.spawn(write, pl) -- the join write: everyone who played is on the board
			elseif v > best[pl] then
				best[pl] = v
			end
			if best[pl] ~= written[pl] and os.clock() - (lastWrite[pl] or 0) >= PB.WriteEvery then
				task.spawn(write, pl)
			end
		end
	end
	push()
end

function PB.Init(registry)
	R = registry
end

function PB.Start()
	Players.PlayerRemoving:Connect(function(pl)
		local v = PB.BasePower(pl)
		if v and best[pl] and v > best[pl] then
			best[pl] = v
		end
		local t0 = os.clock()
		while inflight[pl] and os.clock() - t0 < 10 do
			task.wait(0.2)
		end
		write(pl)
		best[pl], written[pl], lastWrite[pl] = nil, nil, nil
		task.defer(push)
	end)
	game:BindToClose(function()
		if RunService:IsStudio() and not getStore() then
			return
		end
		local left = 0
		for _, pl in ipairs(Players:GetPlayers()) do
			left += 1
			task.spawn(function()
				write(pl)
				left -= 1
			end)
		end
		local t0 = os.clock()
		while left > 0 and os.clock() - t0 < 20 do
			task.wait(0.2)
		end
	end)
	Net.Handle("PowerBoard", function()
		return true, nil, PB.View()
	end, 2)
	task.spawn(function()
		task.wait(5) -- profiles first
		local nextRead = 0
		while true do
			if os.clock() >= nextRead then
				nextRead = os.clock() + PB.ReadEvery
				pcall(read)
			end
			pcall(tick)
			task.wait(PB.LiveEvery)
		end
	end)
end

return PB
