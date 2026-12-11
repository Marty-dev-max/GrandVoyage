-- BountyService (remake R4, 0.1.54): WANTED notices + bounty hunting (numbers: Config/Bounties).
-- Net: BountyList -> { list, mine }, BountyTake { userId }, BountyDrop. Hunter attributes HuntTarget (UserId) +
-- HuntPos (Vector3, every PosEvery s) drive the client marker (Controllers/BountyHunt). A takedown = the hunter lands
-- the blow that knocks the target down in open-world PvP (CombatService.DamagePlayer -> BountyService.OnDowned).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local SeaZones = require(Shared.Modules.SeaZones)
local Cfg = require(Shared.Config.Bounties)

local BS = {}
local R
local hunts = {} -- hunter -> { target = Player, untilT = os.clock() }
local shield = {} -- target UserId -> os.time() until which nobody can collect on them

function BS.Init(registry)
	R = registry
end

local function setHunt(hunter, h)
	hunts[hunter] = h
	hunter:SetAttribute("HuntTarget", h and h.target.UserId or nil)
	if not h then
		hunter:SetAttribute("HuntPos", nil)
	end
end

local function sameSide(a, b)
	if R.PartyService.Same(a, b) then
		return true
	end
	local ga, gb = a:GetAttribute("GuildName"), b:GetAttribute("GuildName")
	return ga ~= nil and ga == gb
end

local function claimLeft(hp, target)
	local t = hp.bountyClaims and hp.bountyClaims[tostring(target.UserId)]
	return t and math.max(0, t + Cfg.PairCooldown - os.time()) or 0
end

-- why `hunter` may not take a notice on `target` right now (nil = fine)
local function refuse(hunter, target)
	local hp, tp = R.DataService.Get(hunter), R.DataService.Get(target)
	if not hp or not tp or target == hunter then
		return "No such notice"
	end
	if (tp.bounty or 0) < (Cfg.PosterMin or Cfg.MinBounty) then
		return "Their bounty is too small to post"
	end
	if sameSide(hunter, target) then
		return "You can't hunt your own party or crew"
	end
	if (shield[target.UserId] or 0) > os.time() then
		return "Someone collected on them recently"
	end
	if claimLeft(hp, target) > 0 then
		return "You collected on them not long ago"
	end
	return nil
end

local function nearName(target)
	local root = R.PlayerService.Root(target)
	if not root then
		return "?"
	end
	local isl, d = SeaZones.NearestIsland(root.Position)
	if isl and d < isl.radius + 120 then
		return isl.name
	end
	return isl and ("the sea near " .. isl.name) or "the open sea"
end

function BS.List(hunter)
	local list = {}
	local mine = hunts[hunter] and hunts[hunter].target
	for _, pl in ipairs(Players:GetPlayers()) do
		local p = pl ~= hunter and R.DataService.Get(pl)
		if p and (p.bounty or 0) >= (Cfg.PosterMin or Cfg.MinBounty) and not sameSide(hunter, pl) then
			table.insert(list, {
				userId = pl.UserId,
				name = pl.DisplayName,
				level = p.baseLevel,
				bounty = p.bounty,
				faction = p.faction,
				near = nearName(pl),
				hunting = mine == pl,
				shield = math.max(0, (shield[pl.UserId] or 0) - os.time()),
				cooldown = claimLeft(R.DataService.Get(hunter) or {}, pl),
				pvp = pl:GetAttribute("PvPOk") == true, -- 0.1.434: the poster shows PVP OFF (they cannot be taken down right now)
				reward = BS.Reward(p.bounty),
			})
		end
	end
	table.sort(list, function(a, b)
		return a.bounty > b.bounty
	end)
	return { list = list, mine = mine and mine.UserId or nil, min = Cfg.MinBounty }
end

-- 0.1.434: Doubloons for collecting on a bounty. Big notices (>= MinBounty) pay at least RewardMin; small posters
-- only their RewardShare (anti-farm), see Config/Bounties
function BS.Reward(bounty)
	bounty = bounty or 0
	return math.max(bounty >= Cfg.MinBounty and Cfg.RewardMin or 0, math.floor(bounty * Cfg.RewardShare))
end

-- the hunter's blow knocked `victim` down (open-world PvP)
function BS.OnDowned(victim, hunter)
	local h = hunts[hunter]
	if not h or h.target ~= victim then
		return
	end
	if refuse(hunter, victim) then
		-- 0.1.434 (owner: the target clears on a kill): nothing to collect any more, but the notice is done
		setHunt(hunter, nil)
		return
	end
	local hp, vp = R.DataService.Get(hunter), R.DataService.Get(victim)
	local bounty = vp.bounty or 0
	local beli = BS.Reward(bounty)
	R.PlayerService.AddBeli(hunter, beli)
	-- small posters give EXP in proportion (bounty / MinBounty), big notices the full target level x ExpPerLevel
	local expShare = math.min(1, bounty / Cfg.MinBounty)
	R.PlayerService.GiveExp(hunter, math.floor((vp.baseLevel or 1) * Cfg.ExpPerLevel * expShare), 0, nil)
	if hp.faction == "Marine" then
		hp.merit = (hp.merit or 0) + Cfg.MarineMerit
		hunter:SetAttribute("Merit", hp.merit)
	end
	vp.bounty = math.max(0, bounty - math.floor(bounty * Cfg.Collect))
	victim:SetAttribute("Bounty", vp.bounty)
	hp.bountyClaims = hp.bountyClaims or {}
	for k, t in pairs(hp.bountyClaims) do -- keep the save small
		if os.time() - t > Cfg.PairCooldown then
			hp.bountyClaims[k] = nil
		end
	end
	hp.bountyClaims[tostring(victim.UserId)] = os.time()
	shield[victim.UserId] = os.time() + Cfg.Shield
	R.PlayerService.MarkDirty(hunter)
	R.PlayerService.MarkDirty(victim)
	setHunt(hunter, nil)
	-- anyone else hunting the same target loses the notice (it was paid)
	for other, oh in pairs(hunts) do
		if oh.target == victim then
			setHunt(other, nil)
			R.PlayerService.Notify(other, "Someone else collected that bounty.", "bad")
		end
	end
	Net.Push(hunter, "Loot", { items = {}, beli = beli })
	R.PlayerService.Notify(hunter, "Bounty collected: 🪙" .. beli .. "!", "good")
	R.PlayerService.Notify(victim, "A bounty hunter collected the price on your head.", "bad")
	if bounty >= Cfg.MinBounty then -- 0.1.434: small posters stay between the two of them
		Net.PushAll("Announce", { text = "🎯 " .. hunter.DisplayName .. " collected the bounty on " .. victim.DisplayName .. "!", kind = "ship" })
	end
	pcall(R.QuestService.Event, hunter, "Bounty", nil)
end

function BS.Start()
	Net.Handle("BountyList", function(player)
		return true, nil, BS.List(player)
	end, 1)
	Net.Handle("BountyTake", function(player, data)
		local target = type(data) == "table" and Players:GetPlayerByUserId(tonumber(data.userId) or 0)
		if not target then
			return false, "That pirate is gone"
		end
		local why = refuse(player, target)
		if why then
			return false, why
		end
		setHunt(player, { target = target, untilT = os.clock() + Cfg.Expire })
		R.PlayerService.Notify(target, "A bounty hunter took the notice on you!", "bad")
		return true, "Notice taken: " .. target.DisplayName .. " (follow the red marker)", BS.List(player)
	end, 1)
	Net.Handle("BountyDrop", function(player)
		setHunt(player, nil)
		return true, "Notice dropped", BS.List(player)
	end, 1)
	Players.PlayerRemoving:Connect(function(pl)
		setHunt(pl, nil)
		hunts[pl] = nil
		for other, h in pairs(hunts) do
			if h.target == pl then
				setHunt(other, nil)
				R.PlayerService.Notify(other, "Your target left the seas. Notice dropped.", "bad")
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Cfg.PosEvery)
			for hunter, h in pairs(hunts) do
				if os.clock() > h.untilT then
					setHunt(hunter, nil)
					R.PlayerService.Notify(hunter, "Your bounty notice expired.", "bad")
				else
					local root = R.PlayerService.Root(h.target)
					if root then
						hunter:SetAttribute("HuntPos", root.Position)
					end
				end
			end
		end
	end)
end

return BS
