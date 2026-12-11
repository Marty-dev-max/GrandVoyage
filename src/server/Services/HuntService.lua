-- HuntService (0.1.397-remake, owner: "Origin Relic Seeker must have a drawback: the Marines hunt you when they see
-- you"). Every number + rule lives in the Origin's `hunt` table (Config/Origins RelicSeeker.hunt); this module only
-- answers "is this player hunted right now, and how hard" for the others:
--   * MobBrain (land hunters): HS.Hunts(mob, player) in wantsFight / sees / spotted, B.HuntStep gives up a hunt
--     chase after `lose` s out of sight or when the player is safe.
--   * ShipService (NPC ships of the hunt faction): HS.ShipMult(player, faction) stretches the spotting range.
--   * TownGateService: a hunted player is barred at that faction's gates ("hunted").
-- Player attributes: Hunted = heat name ("Rumoured" / "Sought" / "Hunted") or nil (not a hunted Origin, or safe /
-- pardoned right now: HuntSafe = "safe" | "home" | "pardoned"); Spotted = server time the SPOTTED state ends.
-- Pushes to the player: "HuntSpotted" { by, heat } when a hunter first sees them, "HuntLost" when the state ends
-- (Controllers/RelicHunt draws the banner, alarm and HUD tag).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Origins = require(Shared.Config.Origins)
local Factions = require(Shared.Config.Factions)
local Islands = require(Shared.Config.Islands)
local Net = require(Shared.Modules.Net)

local HS = {}
local R

local REFRESH = 0.5 -- s between heat re-checks per player (safe zones, level, standing)
local cache = setmetatable({}, { __mode = "k" }) -- player -> { at, heat, hunt, reason }

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function huntOf(player)
	local o = Origins.List[player:GetAttribute("Origin") or ""]
	return o and o.hunt, o
end

local function heatFor(hunt, level)
	local best
	for _, h in ipairs(hunt.heat) do
		if level >= h.from then
			best = h
		end
	end
	return best
end

-- the Origin's home island (Config/Islands `origin`) contains this point
local function onHome(originId, pos)
	for _, isl in ipairs(Islands.List) do -- 0.1.422: the config is { List, ById }, not an array (Studio check)
		if isl.origin == originId then
			local d = Vector2.new(pos.X - isl.x, pos.Z - (isl.z or 0)).Magnitude
			if d <= (isl.radius or 0) then
				return true
			end
		end
	end
	return false
end

local function inSafeZone(pos)
	local ok, zones = pcall(R.PvPService.SafeZones)
	if not ok or not zones then
		return false
	end
	local here = Vector2.new(pos.X, pos.Z)
	for _, z in ipairs(zones) do
		if (here - z.center).Magnitude <= z.radius then
			return true
		end
	end
	return false
end

-- heat row, hunt table (nil when not hunted now), reason ("safe" | "home" | "pardoned" | nil = not a hunted Origin)
local function compute(player)
	local hunt, o = huntOf(player)
	if not hunt then
		return nil, nil, nil
	end
	if player:GetAttribute("Faction") == hunt.faction or (player:GetAttribute("RepTier_" .. hunt.faction) or 0) >= hunt.pardonTier then
		return nil, hunt, "pardoned"
	end
	local root = R.PlayerService.Root(player)
	if not root then
		return nil, hunt, "safe"
	end
	local level = player:GetAttribute("Level") or 1
	if onHome(o.id, root.Position) then
		local okT, tut = pcall(R.TutorialService.Safe, player)
		if level < hunt.homeSafeUntil or (okT and tut) then
			return nil, hunt, "home"
		end
	end
	if inSafeZone(root.Position) then
		return nil, hunt, "safe"
	end
	return heatFor(hunt, level), hunt, nil
end

local function state(player)
	local c = cache[player]
	local now = os.clock()
	if not c or now - c.at >= REFRESH then
		local heat, hunt, reason = compute(player)
		c = { at = now, heat = heat, hunt = hunt, reason = reason }
		cache[player] = c
		player:SetAttribute("Hunted", heat and heat.name or nil)
		player:SetAttribute("HuntSafe", reason)
	end
	return c
end

-- heat row + hunt table when this player is hunted right now (anywhere), else nil
function HS.Heat(player)
	if not player or not player.Parent then
		return nil
	end
	local c = state(player)
	return c.heat, c.hunt
end

-- does this monster hunt this player? -> heat row, hunt table
function HS.Hunts(mob, player)
	local heat, hunt = HS.Heat(player)
	if not heat or Factions.Of[mob.def.id] ~= hunt.faction then
		return nil
	end
	if (mob.def.level or 1) > (player:GetAttribute("Level") or 1) + hunt.levelGap then
		return nil -- an officer far above you does not bother with a nobody
	end
	return heat, hunt
end

-- NPC ship spotting range multiplier for a captain (1 = not hunted by that faction)
function HS.ShipMult(player, faction)
	local heat, hunt = HS.Heat(player)
	if heat and hunt.faction == faction then
		return heat.ship or 1
	end
	return 1
end

-- hunted by this faction right now (gates)
function HS.HuntedBy(player, faction)
	local heat, hunt = HS.Heat(player)
	return heat ~= nil and hunt.faction == faction
end

-- a hunter sees this player: (re)start the SPOTTED state; the warning only on the way in
function HS.Spot(player, byName)
	local heat, hunt = HS.Heat(player)
	if not heat then
		return
	end
	local now = serverNow()
	local was = (player:GetAttribute("Spotted") or 0) > now
	player:SetAttribute("Spotted", now + hunt.spottedFor)
	if not was then
		Net.Push(player, "HuntSpotted", { by = byName, heat = heat.name })
	end
end

-- a random line from the hunt table (`shouts` / `lost`)
function HS.Line(hunt, key)
	local list = hunt and hunt[key]
	if not list or #list == 0 then
		return nil
	end
	return list[math.random(#list)]
end

function HS.Init(registry)
	R = registry
end

function HS.Start()
	task.spawn(function()
		while true do
			task.wait(REFRESH)
			local now = serverNow()
			for _, pl in ipairs(Players:GetPlayers()) do
				pcall(state, pl)
				local until_ = pl:GetAttribute("Spotted")
				if until_ and (until_ <= now or not pl:GetAttribute("Hunted")) then
					pl:SetAttribute("Spotted", nil)
					Net.Push(pl, "HuntLost", { safe = pl:GetAttribute("HuntSafe") })
				end
			end
		end
	end)
end

return HS
