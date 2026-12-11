-- HitStunService (0.1.436-remake, owner 12 Dec: "a short stun when you get hit, so the victim cannot just run away
-- and the attacker can keep the combo going; no infinite stunlock"). Numbers: GameConfig.HitStun.
--   Players: CombatService calls HS.Player after a blow that landed (MonsterHit, PvP hitTarget), never for a blocked
--     blow, a dodge, a parry or a DoT tick. The victim cannot move, jump, dash, attack or cast for the stun (blocking
--     and parrying stay allowed: that is the way out of a string), and a swing they had started is cancelled if its
--     strike frame comes after the hit (HS.Since: the first blow wins a trade). Player attribute HitStunUntil (server
--     time) + Net.Push "HitStun" { seconds } (Controllers/HitStun freezes the walk speed on the victim's client).
--   Monsters: HS.Mob after a player's blow (not guarded): the AI stands still (mob.knockUntil) and a melee swing it was
--     winding up does not land (mob.flinchAt, read by MonsterService.Swing). Bosses / elites / sea / static monsters
--     never flinch (they have Stance / Stagger instead).
--   Diminishing returns, both: each hit of a chain stuns Decay x less; a chain ends after Window s with no hit; the hit
--     after MaxChain is a POISE BREAK: no stun and Immune s of immunity ("BREAK FREE!" over a player, "UNSHAKEN" over a
--     monster), so two attackers taking turns cannot lock anyone forever.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local HS = {}
local R
local CFG = GameConfig.HitStun

local chains = setmetatable({}, { __mode = "k" }) -- player or mob table -> { n, last, immune }
local stunAt = setmetatable({}, { __mode = "k" }) -- player -> os.clock() of the last stun that landed

function HS.Init(registry)
	R = registry
end

-- returns the seconds to stun for (0 = none: immune / poise break), counting the hit into the chain
local function chainStep(key, c, at)
	local now = os.clock()
	local ch = chains[key]
	if not ch or now - ch.last > c.Window then
		ch = { n = 0, last = now, immune = ch and ch.immune or 0 }
		chains[key] = ch
	end
	if now < ch.immune then
		return 0, false
	end
	ch.n += 1
	ch.last = now
	if ch.n > c.MaxChain then
		ch.n = 0
		ch.immune = now + c.Immune
		return 0, true
	end
	return at * (c.Decay ^ (ch.n - 1)), false
end

-- a blow landed on `player`. source = "pvp" | "mob"
function HS.Player(player, source)
	if not CFG.Enabled or not player.Parent then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or char:GetAttribute("Downed") ~= nil or char:GetAttribute("Executing") ~= nil then
		return
	end
	local c = CFG.Player
	local secs, broke = chainStep(player, c, source == "mob" and c.FromMob or c.Seconds)
	if broke then
		player:SetAttribute("HitStunUntil", nil)
		Net.Push(player, "HitStun", { seconds = 0 })
		Net.FX("Miss", { pos = root.Position + Vector3.new(0, 4, 0), text = "BREAK FREE!" }, root.Position, 200)
		return
	end
	if secs <= 0 then
		return
	end
	local untilT = workspace:GetServerTimeNow() + secs
	if (player:GetAttribute("HitStunUntil") or 0) < untilT then
		player:SetAttribute("HitStunUntil", untilT)
	end
	stunAt[player] = os.clock()
	Net.Push(player, "HitStun", { seconds = secs })
end

-- is the player hit-stunned right now (with a small grace for the last frames of the stun, network lag)
function HS.Stunned(player)
	local u = player:GetAttribute("HitStunUntil")
	return u ~= nil and u - CFG.Player.Grace > workspace:GetServerTimeNow()
end

-- was the player stunned between os.clock() times t0 and t1 (a swing started at t0 whose blow leaves at t1 is
-- cancelled; a shot already flying is not)
function HS.Since(player, t0, t1)
	local s = stunAt[player] or -1
	return s > t0 and s <= (t1 or math.huge)
end

-- a player's blow landed on a monster
function HS.Mob(mob, attacker)
	if not CFG.Enabled or mob.dead or not mob.root then
		return
	end
	local def = mob.def
	if def.isBoss or def.mini or mob.sea or mob.chain or def.static or (mob.opts and mob.opts.static) then
		return
	end
	local secs, broke = chainStep(mob, CFG.Mob, CFG.Mob.Seconds)
	if broke then
		local at = mob.root.Position + Vector3.new(0, 5, 0)
		Net.FX("Miss", { pos = at, text = "UNSHAKEN" }, at, 200)
		return
	end
	if secs <= 0 then
		return
	end
	local now = os.clock()
	mob.flinchAt = now
	mob.knockUntil = math.max(mob.knockUntil or 0, now + secs)
	if mob.hum then
		mob.hum:MoveTo(mob.root.Position)
	end
end

function HS.Start()
	Players.PlayerRemoving:Connect(function(pl)
		chains[pl] = nil
		stunAt[pl] = nil
	end)
end

return HS
