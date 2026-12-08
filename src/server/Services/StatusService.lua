-- StatusService (Ships v3 N1, 0.1.263-remake; docs/Plan-Ships-v3.md sec 8): Burn / Poison / Bleed / Blind on players.
-- Data + formulas in Shared/Modules/Status. Sources: monster blows (CombatService.MonsterHit -> SS.FromMonster),
-- PvP hits with a dot / Haze smoke / talent bleeds (CombatService hitTarget), the deck of a burning ship (ShipService).
-- Ticks once a second through CombatService.DamagePlayer (a player source = PvP damage, else a lethal tick downs you).
-- Cures: the Antidote (InventoryService, immunity after), CombatService.Cleanse (Miracle Mist), the sea (Burn only).
-- Immune: SS.Immune(player, secs), the Leviathan Feast buff (stat statusImmune), Invulnerable / downed players.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local St = require(Shared.Modules.Status)

local SS = {}
local R

local active = {} -- [player] = { [kind] = { untilT = os.clock(), src = Player? } }
local immuneUntil = {} -- [player] = os.clock()

function SS.Init(registry)
	R = registry
end

local function sync(player)
	local list = active[player]
	local map = {}
	if list then
		local nowC, nowS = os.clock(), workspace:GetServerTimeNow()
		for kind, e in pairs(list) do
			map[kind] = nowS + math.max(0, e.untilT - nowC)
		end
	end
	if player.Parent then
		player:SetAttribute("Status", St.Encode(map))
	end
end

local function popup(player, text, color)
	local root = R.PlayerService.Root(player)
	if root then
		Net.FX("Miss", { pos = root.Position + Vector3.new(0, 4, 0), text = text, color = color }, root.Position, 200)
	end
end

local function inSea(player)
	local hum = R.PlayerService.Humanoid(player)
	return hum ~= nil and (hum:GetState() == Enum.HumanoidStateType.Swimming or hum.FloorMaterial == Enum.Material.Water)
end

function SS.IsImmune(player)
	if os.clock() < (immuneUntil[player] or 0) then
		return true
	end
	if player:GetAttribute("Invulnerable") then
		return true
	end
	return (R.CombatService.GetBuffs(player).statusImmune or 0) > 0
end

-- player gets `kind` (refreshes the timer if already on). opts.src = the player who caused it (PvP), opts.secs
-- overrides the base duration (VIT still shortens it). Returns true when it took.
function SS.Apply(player, kind, opts)
	opts = opts or {}
	local K = St.Kinds[kind]
	local hum = R.PlayerService.Humanoid(player)
	if not K or not hum or hum.Health <= 0 or R.KnockdownService.IsDowned(player) or SS.IsImmune(player) then
		return false
	end
	if K.water and inSea(player) then
		return false
	end
	local d = R.PlayerService.Derived(player)
	local secs = (opts.secs and opts.secs * (St.Duration(kind, d and d.VIT) / K.secs)) or St.Duration(kind, d and d.VIT)
	if secs <= 0 then
		return false
	end
	active[player] = active[player] or {}
	local e = active[player][kind]
	local untilT = os.clock() + secs
	if e then
		e.untilT = math.max(e.untilT, untilT)
		e.src = opts.src or e.src
	else
		active[player][kind] = { untilT = untilT, src = opts.src }
		popup(player, string.upper(K.name) .. "!", K.color)
	end
	sync(player)
	return true
end

-- a landed monster blow: roll its status (Status.Monsters / def.status)
function SS.FromMonster(mob, player)
	local kind, chance = St.ForMonster(mob and mob.def)
	if kind and math.random() < chance then
		SS.Apply(player, kind)
	end
end

function SS.Has(player, kind)
	local list = active[player]
	return list ~= nil and list[kind] ~= nil and os.clock() < list[kind].untilT
end

function SS.Any(player)
	local list = active[player]
	return list ~= nil and next(list) ~= nil
end

-- heals on a poisoned player are halved (CombatService.HealPlayer, regen, potions)
function SS.HealMult(player)
	if SS.Has(player, "Poison") then
		return St.Kinds.Poison.healK
	end
	return 1
end

-- a blinded attacker's blow misses (CombatService hitTarget)
function SS.Misses(player)
	return SS.Has(player, "Blind") and math.random() < St.Kinds.Blind.miss
end

-- remove one kind, or all (kind nil). Returns how many were removed.
function SS.Clear(player, kind)
	local list = active[player]
	if not list then
		return 0
	end
	local n = 0
	for k in pairs(list) do
		if kind == nil or k == kind then
			list[k] = nil
			n += 1
		end
	end
	if next(list) == nil then
		active[player] = nil
	end
	if n > 0 then
		sync(player)
	end
	return n
end

function SS.Immune(player, secs)
	immuneUntil[player] = math.max(immuneUntil[player] or 0, os.clock() + (secs or 0))
end

-- Antidote / Miracle Mist: clear everything (+ immunity for `immune` seconds). Returns how many were removed.
function SS.Cure(player, immune)
	local n = SS.Clear(player)
	if immune and immune > 0 then
		SS.Immune(player, immune)
	end
	if n > 0 then
		popup(player, "CURED!", Color3.fromRGB(140, 255, 200))
	end
	return n
end

local function moving(player)
	local root = R.PlayerService.Root(player)
	if not root then
		return false
	end
	local v = root.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude > St.Kinds.Bleed.fastSpeed
end

local function step()
	local now = os.clock()
	for player, list in pairs(active) do
		local hum = player.Parent and R.PlayerService.Humanoid(player)
		if not hum or hum.Health <= 0 or R.KnockdownService.IsDowned(player) then
			active[player] = nil
			if player.Parent then
				sync(player)
			end
			continue
		end
		local changed = false
		for kind, e in pairs(list) do
			local K = St.Kinds[kind]
			if now >= e.untilT then
				list[kind] = nil
				changed = true
			elseif K.water and inSea(player) then
				list[kind] = nil
				changed = true
				popup(player, "FIRE'S OUT", Color3.fromRGB(150, 210, 255))
			elseif K.pct then
				local src = e.src
				if src and not (src.Parent and src ~= player and R.PvPService.CanFight(src, player)) then
					src = nil
				end
				R.CombatService.DamagePlayer(player, St.TickDamage(kind, hum.MaxHealth, kind == "Bleed" and moving(player)), { killer = src, kind = K.fx })
			end
		end
		if next(list) == nil then
			active[player] = nil
		end
		if changed then
			sync(player)
		end
	end
end

function SS.Start()
	Players.PlayerRemoving:Connect(function(player)
		active[player] = nil
		immuneUntil[player] = nil
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			if active[player] then
				SS.Clear(player)
			end
		end)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		player.CharacterAdded:Connect(function()
			if active[player] then
				SS.Clear(player)
			end
		end)
	end
	task.spawn(function()
		while true do
			task.wait(St.Tick)
			local ok, err = pcall(step)
			if not ok then
				warn("[StatusService] " .. tostring(err))
			end
		end
	end)
end

return SS
