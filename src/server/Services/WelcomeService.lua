-- WelcomeService (O7, docs/Plan-Origins-v2.md sec 3.1; numbers in Config/Welcome)
-- Outsiders who land on Rumhold (ShackleReef) or Bastion Rock get a "welcome": a gang of locals walks up and attacks.
--  * tick (0.5 s): each player standing on land on one of those islands starts a visit; after Delay s an outsider
--    (not that island's Origin, below Friendly with its faction) meets the gang sized by their grudge level there
--    (Config/Welcome Gangs). Once per visit: off the island LeaveAfter s = the visit is over.
--  * the gang: MonsterService.Spawn with a cloned def (look of a local monster, numbers of the strongest ordinary
--    humanoid at or under your level), no zone (no respawn), opts.noRep (kills cost no standing), opts.onYield (one
--    answer for the whole gang), provoked at once. Grudge 3+: the leader is a real Veteran (VeteranService.Promote).
--    Grudge 4: island fighters of that faction within HuntRadius join in, and CoastBattery reads Grudge() >= Hunt.
--  * the leader falls -> every member still standing yields (MobBrain.Surrender) and the client gets floating
--    ROB / RELEASE buttons (push "WelcomeChoice"); answering there or through a member's own yield prompt
--    (MonsterService.Yield -> onYield) settles it: ROB = their purses + loot, standing drops, grudge +1;
--    RELEASE = a little respect, a held grudge drops one (the apology). Ransom (push "WelcomeStart" carries the
--    price while you hold a grudge) pays it off and sends the gang home.
--  * saved: p.welcome[islandId] = { lv, at } (at = os.time of the last change; lv fades 1 per DecayDays game days)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Monsters = require(Shared.Config.Monsters)
local GameConfig = require(Shared.Config.GameConfig)
local W = require(Shared.Config.Welcome)
local Factions = require(Shared.Config.Factions)

local WS = {}
local R

local visits = {} -- player -> { island, landAt, lastOn, welcomed }
local gangs = {} -- player -> { island, cfg, leader, members = {mob}, state = "fight" | "yield", at, yieldAt, grudge }
local seen = {} -- player -> true after the first tick (spawning on the island is not a landing)

local function daySeconds()
	return (GameConfig.DayNight and GameConfig.DayNight.CycleMinutes or 20) * 60 * W.DecayDays
end

-- ===== grudge =====
-- pure: record { lv, at } -> current level at time `now`
function WS.LevelOf(rec, now)
	if type(rec) ~= "table" then
		return 0
	end
	local faded = math.floor(math.max(0, (now or os.time()) - (rec.at or 0)) / daySeconds())
	return math.clamp((rec.lv or 0) - faded, 0, W.Max)
end

local function profileOf(player)
	return R and R.PlayerService.Profile(player)
end

-- O8 coast batteries + anything else: how much this island holds against the player (0..4)
function WS.Grudge(player, islandId)
	local p = typeof(player) == "Instance" and profileOf(player)
	local rec = p and p.welcome and p.welcome[islandId]
	return WS.LevelOf(rec)
end

local function setGrudge(player, islandId, lv)
	local p = profileOf(player)
	if not p then
		return
	end
	p.welcome = p.welcome or {}
	lv = math.clamp(lv, 0, W.Max)
	p.welcome[islandId] = lv > 0 and { lv = lv, at = os.time() } or nil
	player:SetAttribute("Grudge_" .. islandId, lv)
	R.PlayerService.MarkDirty(player)
end

-- ===== who gets welcomed =====
function WS.IsOutsider(p, tier, islandId)
	local c = W.Islands[islandId]
	if not c or not p then
		return false
	end
	return p.origin ~= c.origin and (tier or 0) < W.FriendlyTier
end

-- ===== the gang =====
-- the strongest ordinary humanoid at or under `level` (its numbers, not its look)
local statsCache = {}
function WS.StatsFor(level)
	level = math.max(1, math.floor(level or 1))
	if statsCache[level] then
		return statsCache[level]
	end
	local best, low
	for _, d in pairs(Monsters) do
		if type(d) == "table" and d.style and d.style.shape == "humanoid" and not (d.isBoss or d.mini or d.static or d.serpent or d.isLeviathan) and d.level then
			if d.level <= level and (not best or d.level > best.level) then
				best = d
			end
			if not low or d.level < low.level then
				low = d
			end
		end
	end
	statsCache[level] = best or low
	return statsCache[level]
end

-- a gang def: `look` monster's id/style, the numbers of StatsFor(level), named after the role
function WS.GangDef(look, name, level, role)
	local tpl = Monsters[look]
	local st = WS.StatsFor(level)
	if not tpl or not st then
		return nil
	end
	local def = table.clone(tpl)
	for _, k in ipairs({ "level", "hp", "atk", "def", "exp", "jobExp", "beli" }) do
		def[k] = st[k]
	end
	def.name = name
	def.style = table.clone(tpl.style)
	def.card, def.cardChance = nil, 0
	def.mini, def.isBoss, def.respawn = nil, nil, nil
	def.aggro, def.aggroRadius = false, 60 -- provoked at the player it welcomes; bystanders are left alone
	if role == "gunner" then
		def.attackRange = W.GunnerRange
		def.attackSpeed = math.max(def.attackSpeed or 1.6, 2)
	elseif role == "leader" then
		local m = W.LeaderMult
		def.hp = math.floor(def.hp * m.hp)
		def.atk = math.floor(def.atk * m.atk)
		def.exp = math.floor((def.exp or 0) * m.exp)
		def.style.scale = (def.style.scale or 1) * m.scale
		def.attackRange = tpl.attackRange or 7
	else
		def.attackRange = 7
	end
	return def
end

local function vanish(mob)
	if mob and not mob.dead then
		pcall(R.MonsterService.Vanish, mob)
	end
end

local function disband(player, why)
	local g = gangs[player]
	if not g then
		return
	end
	gangs[player] = nil
	for _, m in ipairs(g.all) do
		if not m.dead then
			if why == "ransom" and m.state ~= "leave" then
				pcall(R.MonsterService.Brain.Leave, m, player, false)
			else
				vanish(m)
			end
		end
	end
	if player.Parent then
		Net.Push(player, "WelcomeEnd", { why = why })
	end
end

local function alive(m)
	return m and not m.dead and m.state ~= "leave"
end

local function spawnGang(player, islandId)
	local c = W.Islands[islandId]
	local root = R.PlayerService.Root(player)
	local p = profileOf(player)
	if not c or not root or not p then
		return
	end
	local grudge = WS.Grudge(player, islandId)
	local spec = W.Gangs[grudge] or W.Gangs[0]
	local level = p.baseLevel or 1
	local g = { island = islandId, cfg = c, members = {}, all = {}, state = "fight", at = os.clock(), grudge = grudge }
	gangs[player] = g
	local n = math.random(spec.members[1], spec.members[2])
	local list = {}
	table.insert(list, { role = "leader", look = c.leader.look, name = c.leader.name })
	for _ = 1, n do
		table.insert(list, { role = "member", look = c.member.look, name = c.member.name })
	end
	for _ = 1, spec.gunners or 0 do
		table.insert(list, { role = "gunner", look = c.gunner.look, name = c.gunner.name })
	end
	local onYield = function(_, who, rob)
		if who == player and g.state == "yield" then
			return WS.Choose(player, rob)
		end
		return nil
	end
	local base = math.random() * math.pi * 2
	for i, e in ipairs(list) do
		local def = WS.GangDef(e.look, e.name, level, e.role)
		if def then
			local a = base + (i / #list) * math.pi * 2
			local d = W.SpawnRing[1] + math.random() * (W.SpawnRing[2] - W.SpawnRing[1])
			local pos = R.MonsterService.GroundAt(root.Position.X + math.cos(a) * d, root.Position.Z + math.sin(a) * d)
			local mob = pos and R.MonsterService.Spawn(e.look, pos, { def = def, noRep = true, onYield = onYield, welcome = player })
			if mob then
				mob.model:SetAttribute("WelcomeOf", player.UserId)
				table.insert(g.all, mob)
				if e.role == "leader" then
					g.leader = mob
				else
					table.insert(g.members, mob)
				end
				task.delay(0.4 + i * 0.15, function()
					if not mob.dead then
						R.MonsterService.Provoke(mob, player)
					end
				end)
			end
		end
	end
	if not g.leader then
		disband(player, "error")
		return
	end
	if spec.veteran and R.VeteranService then
		pcall(R.VeteranService.Promote, g.leader, nil, false)
	end
	if spec.hunt then
		for _, m in ipairs(R.MonsterService.InRadius(root.Position, W.HuntRadius)) do
			local f = Factions.Of[m.def.id]
			if f == c.faction and not m.opts.welcome then
				R.MonsterService.Provoke(m, player)
			end
		end
	end
	local lv = level
	Net.Push(player, "WelcomeStart", {
		island = c.name,
		grudge = grudge,
		hunt = spec.hunt == true,
		leader = g.leader.model,
		line = c.lines[math.random(#c.lines)],
		ransom = grudge > 0 and WS.RansomPrice(grudge, lv) or nil,
	})
end

function WS.RansomPrice(grudge, level)
	return math.floor(W.RansomPerLevel * grudge * math.max(1, (level or 1) / 5))
end

-- the leader fell: the rest go down on their knees, the player gets the floating buttons
local function yieldAll(player, g)
	g.state = "yield"
	g.yieldAt = os.clock()
	local root = R.PlayerService.Root(player)
	local any
	for _, m in ipairs(g.members) do
		if alive(m) then
			if m.state ~= "surrender" then
				pcall(R.MonsterService.Brain.Surrender, m, root and root.Position)
			end
			any = any or m
		end
	end
	if not any then
		gangs[player] = nil -- nobody left to rob or spare: the welcome is over
		Net.Push(player, "WelcomeEnd", { why = "won" })
		return
	end
	Net.Push(player, "WelcomeChoice", { model = any.model, text = g.cfg.yield, seconds = W.ChoiceSeconds })
end

-- ROB or RELEASE the whole gang (floating buttons, or one member's own yield prompt)
-- F5b: rob = "arrest" from a Marine player = ARREST: every member cuffed and taken to the jail, no purse, merit +
-- Marine standing (Marine.ArrestGangRep; the gang's own side takes it like a robbery), the grudge stays where it was
function WS.Choose(player, rob)
	local arrest = rob == "arrest" and player:GetAttribute("Faction") == "Marine"
	if rob == "arrest" then
		rob = not arrest -- a non-Marine "arrest" is a rob
	end
	local g = gangs[player]
	if not g or g.state ~= "yield" then
		return false, "Nobody is waiting for your answer"
	end
	local root = R.PlayerService.Root(player)
	local near = false
	for _, m in ipairs(g.members) do
		if alive(m) and root and m.root and (m.root.Position - root.Position).Magnitude < 60 then
			near = true
		end
	end
	if not near then
		return false, "Walk back to them"
	end
	gangs[player] = nil
	local count = #g.all
	for _, m in ipairs(g.members) do
		if alive(m) and m.state == "surrender" then
			if arrest and m.model and m.root then
				Net.FX("Cuffed", { char = m.model, seconds = 2.5, mob = true }, m.root.Position, 250)
			end
			pcall(R.MonsterService.Yield, m, player, arrest and "arrest" or rob, true)
		end
	end
	local c = g.cfg
	local now = WS.Grudge(player, g.island)
	if arrest then
		local M = GameConfig.Marine
		local p = profileOf(player)
		if p then
			p.merit = (p.merit or 0) + M.ArrestGangMerit
			R.PlayerService.MarkDirty(player)
		end
		local rep = table.clone(M.ArrestGangRep)
		if c.faction ~= "Marine" then
			rep[c.faction] = (rep[c.faction] or 0) + W.Rob.Rep
		end
		R.RepService.Add(player, rep)
		R.PlayerService.Notify(player, "Arrested the welcome party: +" .. M.ArrestGangMerit .. " Merit. They're off to the Marine jail.", "good")
	elseif rob then
		local p = profileOf(player)
		local purse = W.Rob.PurseLevel * (p and p.baseLevel or 1) * count
		R.PlayerService.AddBeli(player, purse)
		R.RepService.Add(player, { [c.faction] = W.Rob.Rep, Town = W.Rob.Town })
		setGrudge(player, g.island, now + 1)
		pcall(R.PvPService.MarkOutlaw, player) -- 0.1.136: robbing = PvP forced ON for PvPOpen.ForceOutlaw s
		R.PlayerService.Notify(player, "Robbed the welcome party (+" .. purse .. "). " .. c.name .. " won't forget: grudge " .. math.min(W.Max, now + 1) .. "/" .. W.Max, "bad")
	else
		R.RepService.Add(player, { [c.faction] = W.Release.Rep })
		if now > 0 then
			setGrudge(player, g.island, now - 1)
			R.PlayerService.Notify(player, "You let them go. " .. c.name .. " calls it even: grudge " .. (now - 1) .. "/" .. W.Max, "good")
		else
			R.PlayerService.Notify(player, "You let them go. " .. c.name .. " respects that.", "good")
		end
	end
	pcall(R.LegendService.Event, player, arrest and "Arrest" or rob and "Rob" or "Spare", c.leader.look)
	Net.Push(player, "WelcomeEnd", { why = arrest and "arrest" or rob and "rob" or "release" })
	return true, arrest and "ARRESTED!" or rob and "ROBBED!" or "RELEASED"
end

-- ===== dev =====
function WS.Dev(player, cmd)
	local root = R.PlayerService.Root(player)
	if not root then
		return false, "no character"
	end
	local word, arg = string.match(cmd or "", "^(%S+)%s*(%S*)")
	local here = R.AffinityService.IslandAt(root.Position)
	local island = W.Islands[here] and here or "ShackleReef"
	if word == "start" then
		disband(player, "dev")
		if not W.Islands[here] then
			return false, "stand on Rumhold (Shackle Reef) or Bastion Rock"
		end
		spawnGang(player, island)
		return true, "welcome party on " .. W.Islands[island].name .. " (grudge " .. WS.Grudge(player, island) .. ")"
	elseif word == "grudge" then
		local lv = tonumber(arg) or 0
		setGrudge(player, island, lv)
		return true, W.Islands[island].name .. " grudge = " .. lv
	elseif word == "leader" then
		local g = gangs[player]
		if not g or not g.leader or g.leader.dead then
			return false, "no welcome leader"
		end
		R.MonsterService.Kill(g.leader)
		return true, "leader down"
	elseif word == "end" then
		disband(player, "dev")
		visits[player] = nil
		return true, "welcome ended (walk off + back on for a new visit)"
	end
	return false, "start | grudge <0-4> | leader | end"
end

-- ===== the tick =====
local function onLand(player, root)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum.SeatPart or root.Position.Y < 2 then
		return false
	end
	local fm = hum.FloorMaterial
	return fm ~= Enum.Material.Air and fm ~= Enum.Material.Water
end

local function tickPlayer(player, now)
	local root = R.PlayerService.Root(player)
	local p = profileOf(player)
	if not root or not p then
		return
	end
	local island = R.AffinityService.IslandAt(root.Position)
	local onIt = island and W.Islands[island] and onLand(player, root)
	local v = visits[player]
	if not seen[player] then
		seen[player] = true
		for id in pairs(W.Islands) do
			player:SetAttribute("Grudge_" .. id, WS.Grudge(player, id))
		end
		if onIt then
			visits[player] = { island = island, landAt = now, lastOn = now, welcomed = true } -- spawned here: no welcome
		end
		return
	end
	if onIt then
		if not v or v.island ~= island then
			v = { island = island, landAt = now, lastOn = now, welcomed = false }
			visits[player] = v
		end
		v.lastOn = now
		if not v.welcomed and now - v.landAt >= W.Delay then
			v.welcomed = true
			local tier = player:GetAttribute("RepTier_" .. W.Islands[island].faction) or 0
			if WS.IsOutsider(p, tier, island) and not gangs[player] then
				spawnGang(player, island)
			end
		end
	elseif v and now - (v.lastOn or 0) > W.LeaveAfter then
		visits[player] = nil
		if gangs[player] then
			disband(player, "left")
		end
	end
	local g = gangs[player]
	if g then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 or now - g.at > W.GiveUp + (g.yieldAt and W.ChoiceSeconds or 0) then
			disband(player, hum and hum.Health > 0 and "timeout" or "died")
		elseif g.state == "fight" and g.leader.dead then
			yieldAll(player, g)
		elseif g.state == "yield" and now - g.yieldAt > W.ChoiceSeconds then
			gangs[player] = nil -- no answer: they slip away (MobBrain's own surrender timer)
			Net.Push(player, "WelcomeEnd", { why = "timeout" })
		end
	end
end

function WS.Init(registry)
	R = registry
	Net.Handle("WelcomeChoice", function(player, data)
		return WS.Choose(player, type(data) == "table" and (data.arrest == true and "arrest" or data.rob == true))
	end, 0.5)
	Net.Handle("WelcomeRansom", function(player)
		local g = gangs[player]
		local p = profileOf(player)
		if not g or g.state ~= "fight" or not p then
			return false, "Nobody to pay"
		end
		local lv = WS.Grudge(player, g.island)
		if lv <= 0 then
			return false, "They hold nothing against you"
		end
		local price = WS.RansomPrice(lv, p.baseLevel)
		if not R.PlayerService.AddBeli(player, -price) then
			return false, "Not enough Doubloons"
		end
		setGrudge(player, g.island, 0)
		disband(player, "ransom")
		return true, "Paid " .. price .. ". " .. g.cfg.name .. " forgets the old grudge."
	end, 1)
end

function WS.Start()
	Players.PlayerRemoving:Connect(function(player)
		disband(player, "left")
		visits[player], seen[player] = nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(tickPlayer, player, now)
				if not ok then
					warn("[Welcome]", err)
				end
			end
		end
	end)
end

return WS
