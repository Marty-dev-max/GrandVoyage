-- PvPService: who can fight whom, duels, arena, Bounty and Merit
-- Fights allowed when: (1) dueling (2) both in the Epilogue arena (3) Guild War inside a fort, different guilds
-- (4) open PvP: both carry the PvPOk attribute, not in one party (GameConfig.PvPOpen)
-- 0.1.136 (owner): no safe bubble around NPCs any more. PvP is a per-player choice (settings.pvp, request SetPvP):
--   * OFF -> ON at once; ON -> OFF after OffDelay s with no PvP damage dealt or taken (attr PvPOffAt = countdown end).
--   * forced ON while: bounty >= ForceBounty, a guild member in a fort zone during a war, ForceOutlaw s after robbing
--     a town (merchant convoy) or a player (PvP.MarkOutlaw), or any rule added with PvP.AddForceRule (O7 grudge...).
--   * protected (no PvP either way): RespawnProtect s after each spawn (ended by attacking), the hub plazas in
--     PvPOpen.SafeZones, an Origin home island while PvP.TutorialSource(player) says the tutorial runs.
--   Player attrs: PvPOn (effective ON: crossed swords on the nameplate), PvPWant (the saved choice), PvPOffAt and
--   PvPProtectEnd (server time), PvPForced / PvPSafe (reasons), PvPOk (ON and not protected = can fight).
-- Ships: two player ships fight only when both captains are PvPOk (Lv >= PvPMinLevel). NPC ships, coast batteries
-- and sea beasts never read the toggle.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Islands = require(Shared.Config.Islands)
local Bounties = require(Shared.Config.Bounties)
local Net = require(Shared.Modules.Net)
local OPEN = GameConfig.PvPOpen

local PvP = {}
local R
local duels = {} -- player -> opponent
local duelInvites = {} -- target -> { from, expires }
local arena
local lastPvP = setmetatable({}, { __mode = "k" }) -- player -> os.clock() of the last PvP damage dealt or taken
local protectUntil = setmetatable({}, { __mode = "k" }) -- player -> os.clock() when the respawn protection ends
local outlawUntil = setmetatable({}, { __mode = "k" }) -- player -> os.clock() when the forced ON for robbing ends
local offAt = setmetatable({}, { __mode = "k" }) -- player -> os.clock() when a requested OFF takes effect
local forceRules = {} -- { name, fn(player) -> reason }
local safeZones = {} -- { center = Vector2, radius, name }
local originIslands = {}

-- fn(player) -> true while that player is in the Origin tutorial. 0.1.424: wired to TutorialService.Safe (the
-- no-death training, p.tut.safe); it was a stub that always said false
PvP.TutorialSource = function(player)
	return R ~= nil and R.TutorialService ~= nil and R.TutorialService.Safe(player)
end

function PvP.Init(registry)
	R = registry
	local logue = Islands.ById.Epilogue
	arena = { center = Vector3.new(logue.x + logue.arena.offset.X, 0, (logue.z or 0) + logue.arena.offset.Y), radius = logue.arena.radius }
	local S = GameConfig.WorldScale or 1
	for _, z in ipairs(OPEN.SafeZones or {}) do
		local isl = Islands.ById[z.island]
		if isl then
			-- `town` is scaled at load but not turned with the island (Islands.lua): turn it by the island's yaw here
			local t, yaw = isl.town or Vector2.zero, isl.yaw or 0
			local c, sn = math.cos(yaw), math.sin(yaw)
			local off = Vector2.new(c * t.X + sn * t.Y, -sn * t.X + c * t.Y)
			table.insert(safeZones, { center = Vector2.new(isl.x, isl.z or 0) + off, radius = z.radius * S, name = isl.name })
		end
	end
	for _, isl in ipairs(Islands.List) do -- 0.1.424: the config is { List, ById } (ipairs(Islands) found none)
		if isl.origin then
			table.insert(originIslands, isl)
		end
	end
end

local function flatDist(a, b)
	return (Vector2.new(a.X, a.Z) - Vector2.new(b.X, b.Z)).Magnitude
end

function PvP.InArena(player)
	local root = R.PlayerService.Root(player)
	return root ~= nil and flatDist(root.Position, arena.center) <= arena.radius
end

function PvP.CanFight(a, b)
	if a == b then
		return false
	end
	if R.PartyService.Same(a, b) then
		return false
	end
	if duels[a] == b then
		return true
	end
	if PvP.InArena(a) and PvP.InArena(b) then
		return true
	end
	if R.GuildWarService.CanFight(a, b) then
		return true
	end
	if OPEN.Enabled and a:GetAttribute("PvPOk") and b:GetAttribute("PvPOk") then
		return true
	end
	return false
end

-- open-world PvP (not a duel, not the arena): a lethal blow downs instead of killing
function PvP.DownsInstead(victim, killer)
	return OPEN.Enabled and OPEN.Down and duels[victim] ~= killer and not (PvP.InArena(victim) and PvP.InArena(killer))
end

-- Player ship vs player ship
function PvP.ShipsHostile(ownerA, ownerB)
	if not ownerA or not ownerB or ownerA == ownerB then
		return false
	end
	if R.PartyService.Same(ownerA, ownerB) then
		return false
	end
	local la, lb = ownerA:GetAttribute("Level") or 1, ownerB:GetAttribute("Level") or 1
	if la < GameConfig.PvPMinLevel or lb < GameConfig.PvPMinLevel then
		return false
	end
	-- 0.1.136: both captains must have PvP ON (was: Marine vs Pirate always). A ship whose captain has PvP OFF neither
	-- shoots nor is shot by player ships; NPC ships / coast batteries / sea beasts do not go through here
	return ownerA:GetAttribute("PvPOk") == true and ownerB:GetAttribute("PvPOk") == true
end

-- ===== PvP ON / OFF (0.1.136) =====
local function clock()
	return os.clock()
end
local function serverNow()
	return workspace:GetServerTimeNow()
end

-- player-vs-player damage (CombatService.DamagePlayer, ShipService.DamageShip): keeps both in combat, so a pending
-- OFF waits OffDelay s again; the attacker's respawn protection ends
function PvP.NoteDamage(attacker, victim)
	if typeof(attacker) ~= "Instance" or typeof(victim) ~= "Instance" or attacker == victim then
		return
	end
	local now = clock()
	lastPvP[attacker] = now
	lastPvP[victim] = now
	protectUntil[attacker] = nil
	for _, pl in ipairs({ attacker, victim }) do
		if offAt[pl] then
			offAt[pl] = now + OPEN.OffDelay
		end
	end
end

-- robbing a town (merchant convoy) or a player: PvP is forced ON for `seconds` (default ForceOutlaw)
function PvP.MarkOutlaw(player, seconds)
	if typeof(player) ~= "Instance" then
		return
	end
	outlawUntil[player] = math.max(outlawUntil[player] or 0, clock() + (seconds or OPEN.ForceOutlaw))
end

-- another system can force PvP ON: fn(player) -> a reason string (or true) while it holds (O7 grudge, events...)
function PvP.AddForceRule(name, fn)
	table.insert(forceRules, { name = name, fn = fn })
end

-- why this player is forced ON (a short reason for the button), or nil
function PvP.ForcedReason(player)
	local p = R.DataService.Get(player)
	if p and (p.bounty or 0) >= (OPEN.ForceBounty or Bounties.MinBounty) then
		return "Bounty"
	end
	if OPEN.ForceGuildWar and R.GuildWarService.InWarZone(player) then
		return "Guild War"
	end
	if (outlawUntil[player] or 0) > clock() then
		return "Outlaw"
	end
	for _, rule in ipairs(forceRules) do
		local ok, why = pcall(rule.fn, player)
		if ok and why then
			return type(why) == "string" and why or rule.name
		end
	end
	return nil
end

-- why this player cannot be fought right now (respawn protection, a hub plaza, the Origin tutorial), or nil
function PvP.SafeReason(player, root)
	if (protectUntil[player] or 0) > clock() then
		return "Protected"
	end
	root = root or R.PlayerService.Root(player)
	if not root then
		return "Protected"
	end
	local here = Vector2.new(root.Position.X, root.Position.Z)
	for _, z in ipairs(safeZones) do
		if (here - z.center).Magnitude <= z.radius then
			return "Safe Zone"
		end
	end
	if OPEN.OriginTutorialSafe and #originIslands > 0 then
		local okT, inTut = pcall(PvP.TutorialSource, player)
		if okT and inTut then
			for _, isl in ipairs(originIslands) do
				if (here - Vector2.new(isl.x, isl.z or 0)).Magnitude <= isl.radius then
					return "Tutorial"
				end
			end
		end
	end
	return nil
end

function PvP.SafeZones()
	return safeZones
end

local function wants(player)
	local p = R.DataService.Get(player)
	local s = p and p.settings
	-- 0.1.434 (owner): PvP ON by default for every save. A save from before (settings.pvpV older than SaveVersion) drops
	-- its old choice once, so it starts ON like a new one; after that the player's own choice sticks
	if s and s.pvpV ~= OPEN.SaveVersion then
		s.pvp = nil
		s.pvpV = OPEN.SaveVersion
		R.PlayerService.MarkDirty(player)
	end
	local v = s and s.pvp
	if v == nil then
		return OPEN.Default == true
	end
	return v == true
end

-- 0.1.434 (owner): a player beaten by another player gets PvP OFF (they switch it back on themselves). `lostTo` is set
-- when the lethal PvP blow lands (the knockdown, or a real death); it is applied once they are no longer downed (stood
-- up, revived, or died and respawned), so the carry / execute on a downed player is not cut short.
local lostTo = setmetatable({}, { __mode = "k" }) -- victim -> killer
function PvP.OnDefeated(victim, killer)
	if not OPEN.OffOnDefeat or typeof(victim) ~= "Instance" or typeof(killer) ~= "Instance" or victim == killer then
		return
	end
	if not killer:IsA("Player") or duels[victim] == killer or (PvP.InArena(victim) and PvP.InArena(killer)) then
		return -- duels and the arena are fights you signed up for
	end
	lostTo[victim] = killer
end

local function applyDefeat(pl)
	local killer = lostTo[pl]
	lostTo[pl] = nil
	local p = R.DataService.Get(pl)
	if not p then
		return
	end
	p.settings = p.settings or {}
	if p.settings.pvp == false and not offAt[pl] then
		return
	end
	p.settings.pvp = false
	offAt[pl] = nil -- no countdown: OFF at once
	R.PlayerService.MarkDirty(pl)
	local who = killer and killer.Parent and killer.DisplayName or "Another player"
	local forced = PvP.ForcedReason(pl)
	Net.Push(pl, "Toast", {
		text = who .. " defeated you. PvP is now OFF" .. (forced and (" (still forced ON while: " .. forced .. ")") or "") .. ". Switch it on again with the PvP button.",
		kind = "pvp",
	})
end

local function setAttr(pl, k, v)
	if pl:GetAttribute(k) ~= v then
		pl:SetAttribute(k, v)
	end
end

-- recompute one player's flags (twice a second, and right after a SetPvP request)
local function refresh(pl)
	local now = clock()
	if lostTo[pl] ~= nil and not R.KnockdownService.IsDowned(pl) then
		applyDefeat(pl)
	end
	local want = wants(pl)
	if want or (offAt[pl] and now >= offAt[pl]) then
		offAt[pl] = nil
	end
	local forced = OPEN.Enabled and PvP.ForcedReason(pl) or nil
	local root = R.PlayerService.Root(pl)
	local lvOk = (pl:GetAttribute("Level") or 1) >= OPEN.MinLevel
	local on = OPEN.Enabled and lvOk and (want or offAt[pl] ~= nil or forced ~= nil)
	local safe = on and PvP.SafeReason(pl, root) or nil
	setAttr(pl, "PvPWant", want)
	setAttr(pl, "PvPOn", on or nil)
	setAttr(pl, "PvPForced", forced)
	setAttr(pl, "PvPSafe", safe)
	setAttr(pl, "PvPOffAt", offAt[pl] and math.floor((serverNow() + (offAt[pl] - now)) * 10) / 10 or nil)
	local prot = protectUntil[pl]
	setAttr(pl, "PvPProtectEnd", prot and prot > now and math.floor((serverNow() + (prot - now)) * 10) / 10 or nil)
	setAttr(pl, "PvPOk", (on and root ~= nil and safe == nil) or nil)
end
PvP.Refresh = refresh

local function endDuel(a, winner)
	local b = duels[a]
	duels[a] = nil
	if b then
		duels[b] = nil
	end
	if winner then
		Net.PushAll("Announce", { text = "⚔️ " .. winner.DisplayName .. " won the duel!" })
	end
end

-- Pirates beating Marines gain Bounty; Marines catching Pirates gain Merit + a cut of the bounty
function PvP.OnPlayerKilled(victim, killer)
	if duels[victim] == killer then
		endDuel(victim, killer)
		pcall(R.RecruitService.Ideal, killer, "PvPWin") -- N6 (Glory)
		local hum = R.PlayerService.Humanoid(victim)
		if hum then
			hum.Health = 1 -- duels are non-lethal
		end
		return
	end
	local kp, vp = R.DataService.Get(killer), R.DataService.Get(victim)
	if not kp or not vp then
		return
	end
	PvP.OnDefeated(victim, killer) -- 0.1.434: killed by a player = PvP OFF
	pcall(R.RecruitService.Ideal, killer, "PvPWin") -- N6 (Glory)
	if kp.faction == "Pirate" and vp.faction == "Marine" then
		kp.bounty += 50000 + vp.baseLevel * 2000
		R.PlayerService.Notify(killer, "Your bounty rose to 🪙" .. kp.bounty .. "!", "good")
		pcall(R.RecruitService.Ideal, killer, "Bounty")
	elseif kp.faction == "Marine" and vp.faction == "Pirate" then
		kp.merit += 10
		local reward = math.floor(vp.bounty * 0.05)
		R.PlayerService.AddBeli(killer, reward)
		R.PlayerService.Notify(killer, "Pirate apprehended! +10 Merit, 🪙" .. reward, "good")
	end
	R.PlayerService.MarkDirty(killer)
end

function PvP.OnMobKilled(player, def)
	local p = R.DataService.Get(player)
	if not p then
		return
	end
	if def.isBoss then
		pcall(R.RecruitService.Ideal, player, "Boss") -- N6 (Glory)
		if p.faction == "Pirate" then
			p.bounty += def.level * 5000
		elseif p.faction == "Marine" then
			p.merit += math.floor(def.level / 5)
		end
	end
end

function PvP.OnShipSunk(player, npcDef)
	local p = R.DataService.Get(player)
	if not p or not npcDef then
		return
	end
	pcall(R.RepService.OnShipSunk, player, npcDef) -- remake R6 L2
	local deed = npcDef.faction == "Marine" and "SinkMarine" or npcDef.faction == "Town" and "SinkMerchant" or "SinkPirate"
	pcall(R.RecruitService.Ideal, player, deed) -- N6: the crew judges who you sink
	if p.faction == "Pirate" and npcDef.faction == "Marine" then
		p.bounty += npcDef.tier * 30000
	elseif p.faction == "Marine" and npcDef.faction == "Pirate" then
		p.merit += npcDef.tier * 3
	end
	if npcDef.faction == "Town" then
		p.bounty += npcDef.tier * 15000 -- R4: robbing a merchant convoy puts a price on anyone's head
		PvP.MarkOutlaw(player) -- 0.1.136: and keeps their PvP forced ON for a while
	end
	R.PlayerService.MarkDirty(player)
end

function PvP.Start()
	Net.Handle("DuelRequest", function(player, data)
		local target = Players:GetPlayerByUserId(tonumber(data.userId) or 0)
		if not target or target == player or duels[target] or duels[player] then
			return false, "Cannot duel right now"
		end
		duelInvites[target] = { from = player, expires = os.clock() + 20 }
		Net.Push(target, "Prompt", { kind = "Duel", text = player.DisplayName .. " challenges you to a duel!", from = player.UserId })
		return true, "Challenge sent"
	end, 2)

	Net.Handle("DuelRespond", function(player, data)
		local inv = duelInvites[player]
		duelInvites[player] = nil
		if not inv or os.clock() > inv.expires or not inv.from.Parent then
			return false, "Challenge expired"
		end
		if not data.accept then
			return true
		end
		duels[player] = inv.from
		duels[inv.from] = player
		for _, pl in ipairs({ player, inv.from }) do
			Net.Push(pl, "Toast", { text = "Duel start! 3..2..1", kind = "pvp" })
		end
		task.delay(120, function()
			if duels[player] == inv.from then
				endDuel(player, nil)
			end
		end)
		return true
	end, 0.5)

	-- 0.1.136: PvP ON / OFF. ON at once; OFF after OffDelay s without PvP damage (asking ON again while it counts
	-- down cancels it). Forced ON (bounty / war / outlaw) keeps PvP ON whatever the choice, and says why.
	Net.Handle("SetPvP", function(player, data)
		if type(data) ~= "table" or type(data.on) ~= "boolean" then
			return false, "Bad request"
		end
		local p = R.DataService.Get(player)
		if not p then
			return false, "Not loaded yet"
		end
		p.settings = p.settings or {}
		local now = clock()
		if data.on then
			p.settings.pvp = true
			offAt[player] = nil
			R.PlayerService.MarkDirty(player)
			refresh(player)
			return true, "PvP ON: players with PvP ON can attack you (and your ship)"
		end
		if not wants(player) then
			return true -- already OFF (or counting down)
		end
		p.settings.pvp = false
		R.PlayerService.MarkDirty(player)
		offAt[player] = math.max(now, lastPvP[player] or 0) + OPEN.OffDelay
		refresh(player)
		local forced = PvP.ForcedReason(player)
		if forced then
			return true, "PvP stays ON while: " .. forced
		end
		return true, "PvP turns OFF in " .. math.ceil(offAt[player] - now) .. " s (no PvP damage meanwhile)"
	end, 0.5)

	-- attacking ends your respawn protection (any attack request, not only a hit on a player)
	local ATTACKS = { Attack = true, Swing = true, CastSkill = true, Sling = true, ChannelStart = true, StairsStart = true, FireCannons = true, FireSpecial = true }
	Net.AfterHandle(function(player, action)
		if ATTACKS[action] and protectUntil[player] then
			protectUntil[player] = nil
			refresh(player)
		end
	end)

	-- O7 (WelcomeService): standing on a gang island whose grudge against you is at the Hunt level (its batteries
	-- fire at you too) forces PvP ON there. Robbing the welcome party counts as robbing (WS.Choose -> MarkOutlaw).
	local okW, W = pcall(require, Shared.Config.Welcome)
	if okW and type(W) == "table" and type(W.Islands) == "table" then
		PvP.AddForceRule("Grudge", function(pl)
			local WS = R.WelcomeService
			local root = WS and R.PlayerService.Root(pl)
			if not root then
				return nil
			end
			for id in pairs(W.Islands) do
				local isl = Islands.ById[id]
				if isl and (Vector2.new(root.Position.X, root.Position.Z) - Vector2.new(isl.x, isl.z or 0)).Magnitude <= isl.radius
					and WS.Grudge(pl, id) >= (W.Hunt or W.Max or 4) then
					return "Grudge (" .. (W.Islands[id].name or id) .. ")"
				end
			end
			return nil
		end)
	end

	local function watch(pl)
		pl.CharacterAdded:Connect(function()
			protectUntil[pl] = clock() + OPEN.RespawnProtect
			lastPvP[pl] = nil
		end)
		if pl.Character then
			protectUntil[pl] = clock() + OPEN.RespawnProtect
		end
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		watch(pl)
	end
	Players.PlayerAdded:Connect(watch)

	-- flags refreshed twice a second: the client reads PvPOk to offer players as targets, CanFight trusts it
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, pl in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(refresh, pl)
				if not ok then
					warn("[PvP] " .. tostring(err))
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(pl)
		if duels[pl] then
			endDuel(pl, duels[pl])
		end
		duelInvites[pl] = nil
	end)
end

return PvP
