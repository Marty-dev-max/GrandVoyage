-- Knockdown (v0.25.14, owner): lethal MONSTER damage does not kill at once. The player collapses (0.1.436: kneels,
-- ExecuteService.PoseDowned; the old ragdoll)
-- (character attribute Downed = time it happened; 0.1.464 (owner): no getting up by itself any more: a Knockdown.Seconds
-- countdown runs (character attribute DownedLeft, paused while carried) and the player presses T / GET UP (request
-- GetUp) at the moment they pick, after Knockdown.Lock s: 0.1.467 one roll of KD.GetUpChance per press, the chance
-- climbing as the countdown runs (attribute GetUpChance); countdown out = Knockdown.OnTimeout, bled out by default). A monster that attacks a downed
-- player winds up an EXECUTE (red circle) and kills them when it lands. Another player hitting that monster during
-- the wind-up interrupts it (the monster turns on them); any other player can hold the Revive prompt to bring the
-- downed player back. Alone, nobody breaks the execute: you die. PvP kills keep the old rules (duels, bounties).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local KD = {}
local R
local CFG = GameConfig.Knockdown

function KD.Init(registry)
	R = registry
end

function KD.IsDowned(player)
	local char = player.Character
	return char ~= nil and char:GetAttribute("Downed") ~= nil
end

local function kill(player, text)
	local hum = R.PlayerService.Humanoid(player)
	local root = R.PlayerService.Root(player)
	if hum and hum.Health > 0 then
		if root and text then
			Net.FX("Miss", { pos = root.Position + Vector3.new(0, 3, 0), text = text }, root.Position, 200)
		end
		hum.Health = 0
	end
end

local function standUp(player, hpRatio)
	if not KD.IsDowned(player) then
		return
	end
	local char = player.Character
	local hum = R.PlayerService.Humanoid(player)
	local root = R.PlayerService.Root(player)
	if not char or not hum or not root then
		return
	end
	R.ExecuteService.OnStandUp(player) -- 0.1.436: off a carrier's shoulder / out of an execution, the kneel let go
	char:SetAttribute("Downed", nil)
	char:SetAttribute("DownedLeft", nil)
	char:SetAttribute("GetUpChance", nil)
	hum.PlatformStand = false
	hum.Health = math.max(hum.Health, hum.MaxHealth * hpRatio)
	root.CFrame = CFrame.new(root.Position + Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, select(2, root.CFrame:ToEulerAnglesYXZ()), 0)
	local prompt = root:FindFirstChild("RevivePrompt")
	if prompt then
		prompt:Destroy()
	end
	Net.Push(player, "Downed", { downed = false })
end

-- WILL POWER (0.1.464): the HP you get up with, WIL raises it (0.1.467: the press is a roll again, KD.GetUpChance)
function KD.GetUpHp(player)
	local d = R.PlayerService.Derived(player)
	local wil = d and d.WIL or 0
	return math.min(CFG.GetUpHpMax, CFG.GetUpHp + wil * CFG.GetUpHpPerWil)
end

-- 0.1.467 (owner: "bring the random % back"): the chance of one T press, climbing with the countdown (GameConfig)
function KD.GetUpChance(player)
	local char = player.Character
	local left = char and char:GetAttribute("DownedLeft")
	if typeof(left) ~= "number" then
		return 0
	end
	local span = math.max(0.01, CFG.Seconds - CFG.Lock)
	local p = math.clamp((CFG.Seconds - left - CFG.Lock) / span, 0, 1)
	local d = R.PlayerService.Derived(player)
	local wil = d and d.WIL or 0
	local C = CFG.Chance
	return math.min(C.Max, C.Base + wil * C.PerWil + C.Climb * p ^ C.Curve)
end

-- why the downed player cannot get up right now (nil = they can)
function KD.GetUpBlock(player)
	local char = player.Character
	local stamp = char and char:GetAttribute("Downed")
	if stamp == nil then
		return "not downed"
	end
	if os.clock() - stamp < CFG.Lock then
		return "dazed"
	end
	if char:GetAttribute("CarriedBy") ~= nil then
		return "carried"
	end
	if char:GetAttribute("BeingExecuted") ~= nil then
		return "executed" -- a finisher that has started still wins
	end
	return nil
end

-- called by CombatService.DamagePlayer when a monster hit would bring HP to 0
KD.StandUp = function(player, hpRatio)
	standUp(player, hpRatio)
end

function KD.Down(player)
	local char = player.Character
	local hum = R.PlayerService.Humanoid(player)
	local root = R.PlayerService.Root(player)
	if not char or not hum or not root or KD.IsDowned(player) then
		return
	end
	local stamp = os.clock()
	char:SetAttribute("Downed", stamp)
	hum.Health = 1
	R.CombatService.ClearBuffs(player)
	Net.FX("Miss", { pos = root.Position + Vector3.new(0, 3, 0), text = "DOWNED!" }, root.Position, 250)
	char:SetAttribute("DownedLeft", CFG.Seconds)
	char:SetAttribute("GetUpRetryAt", nil)
	char:SetAttribute("GetUpChance", KD.GetUpChance(player)) -- the DOWNED screen shows it (init.client)
	Net.Push(player, "Downed", { downed = true, seconds = CFG.Seconds, lock = CFG.Lock })
	-- any other player can hold E / tap to revive
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RevivePrompt"
	prompt.ActionText = "Revive"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = CFG.ReviveHold
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	R.MarineService.OnDowned(player, root) -- v0.25.129: Marines can cuff a downed Pirate
	-- 0.1.436 (owner): no ragdoll (R15 joints are AnimationConstraints: the Motor6D swap did nothing); the body kneels,
	-- held on the ground (ExecuteService.PoseDowned), so it can be carried (V) or executed (B)
	R.ExecuteService.PoseDowned(player)
	prompt.Triggered:Connect(function(helper)
		if helper == player then
			return -- 0.1.464: you get up with T / GET UP (request GetUp), not your own prompt
		end
		if helper ~= player and KD.IsDowned(player) and R.PlayerService.Humanoid(helper) and R.PlayerService.Humanoid(helper).Health > 0 and not KD.IsDowned(helper) then
			-- remake R3: the reviver's Doctor perks / talents (d.reviveHp) and Doctor Mastery for the revive
			local hd = R.PlayerService.Derived(helper)
			standUp(player, math.min(1, CFG.ReviveHp + (hd and hd.reviveHp or 0)))
			local MasteryCfg = require(ReplicatedStorage.Shared.Config.Mastery)
			-- remake M4 Adrenaline Revive (Doctor Lv 30): they stand up with a short armor buff
			local RV = MasteryCfg.Revive
			if MasteryCfg.Level(R.PlayerService.Profile(helper), "Doctor") >= RV.lv then
				R.CombatService.AddBuff(player, "Adrenaline", table.clone(RV.Buff), RV.Seconds)
				R.PlayerService.Notify(player, "Adrenaline! +" .. math.floor(RV.Buff.def * 100) .. "% DEF for " .. RV.Seconds .. " s", "good")
			end
			R.MasteryService.Add(helper, "Doctor", MasteryCfg.Gain.Revive)
			R.PlayerService.Notify(player, helper.DisplayName .. " revived you!", "good")
			R.PlayerService.Notify(helper, "You revived " .. player.DisplayName .. "!", "good")
		end
	end)
	-- 0.1.464: the countdown (no HP creep, no getting up by itself); paused on a carrier's shoulder or under an
	-- execution. Out of time = OnTimeout
	task.spawn(function()
		local left = CFG.Seconds
		while char.Parent and char:GetAttribute("Downed") == stamp and hum.Health > 0 do
			task.wait(0.25)
			if char:GetAttribute("Downed") ~= stamp or hum.Health <= 0 then
				return
			end
			if char:GetAttribute("CarriedBy") == nil and char:GetAttribute("BeingExecuted") == nil then
				left = math.max(0, left - 0.25)
				char:SetAttribute("DownedLeft", left)
				char:SetAttribute("GetUpChance", math.floor(KD.GetUpChance(player) * 100 + 0.5) / 100)
			end
			if left <= 0 then
				if CFG.OnTimeout == "stand" then
					standUp(player, CFG.GetUpHp)
					R.PlayerService.Notify(player, "You got back up!", "good")
				else
					pcall(R.VeteranService.OnGaveUp, player) -- like GIVE UP: the monster that was on you gets the credit
					kill(player, "BLED OUT")
				end
				return
			end
		end
	end)
end

-- a monster attacking a downed player: wind up the execute instead of a normal hit
function KD.TryExecute(mob, player)
	if mob.executing or mob.dead then
		return
	end
	local root = R.PlayerService.Root(player)
	if not root then
		return
	end
	if player.Character and (player.Character:GetAttribute("CarriedBy") ~= nil or player.Character:GetAttribute("BeingExecuted") ~= nil) then
		return -- 0.1.436: on someone's shoulder / already being executed
	end
	local token = {}
	mob.executing = { player = player, token = token }
	local pos = root.Position - Vector3.new(0, 2.5, 0)
	Net.FX("MobAlert", { model = mob.model }, mob.root.Position, 250)
	Net.FX("Telegraph", { kind = "circle", pos = pos, radius = 6, time = CFG.ExecuteWindup }, pos, 300)
	R.PlayerService.Notify(player, "A monster is about to EXECUTE you! An ally can stop it.", "bad")
	-- 0.1.436 (owner: "both when monsters kill and players kill"): the last seconds of the wind-up are the monster's
	-- execute animation pair (Config/Executions: its weapon's set, or Beast); the kill lands on its kill frame
	local ExecCfg = require(ReplicatedStorage.Shared.Config.Executions)
	local s = ExecCfg.Sets[R.ExecuteService.MobSet(mob)]
	task.delay(math.max(0, CFG.ExecuteWindup - s.kill), function()
		if mob.executing and mob.executing.token == token and not mob.dead and KD.IsDowned(player)
			and (mob.root.Position - root.Position).Magnitude < 16 then
			mob.executing.anim = R.ExecuteService.MobExecute(mob, player)
		end
	end)
	task.delay(CFG.ExecuteWindup, function()
		if mob.executing and mob.executing.token == token then
			mob.executing = nil
			if not mob.dead and KD.IsDowned(player) and (mob.root.Position - root.Position).Magnitude < 16 then
				R.ExecuteService.MobKilled(player)
				Net.Push(player, "Executed", { by = mob.def.name, level = mob.def.level })
				kill(player, "EXECUTED")
				pcall(R.VeteranService.Promote, mob, player) -- U3 Legends: the monster that killed you becomes a Veteran
			else
				R.ExecuteService.MobCancel(mob, player)
			end
		end
	end)
end

-- MonsterService.Damage: someone else's hit breaks the execute and pulls the monster onto them
function KD.OnMobHit(mob, attacker)
	local ex = mob.executing
	if not ex or not attacker or attacker == ex.player then
		return
	end
	mob.executing = nil
	R.ExecuteService.MobCancel(mob, ex.player) -- 0.1.436: the pair stops, they kneel again
	Net.FX("Miss", { pos = mob.root.Position + Vector3.new(0, 5, 0), text = "INTERRUPTED!" }, mob.root.Position, 250)
	local aroot = R.PlayerService.Root(attacker)
	if aroot then
		R.MonsterService.Knockback(mob, aroot.Position, 6, 1.5)
	end
	mob.target = nil
	R.MonsterService.Provoke(mob, attacker)
end

function KD.Start()
	-- 0.1.464 (owner): T / GET UP while downed = stand up now, at the moment the player picks (one press)
	Net.Handle("GetUp", function(player)
		local why = KD.GetUpBlock(player)
		if why then
			return false, why
		end
		local char = player.Character
		local stampDown = char:GetAttribute("Downed")
		local root = R.PlayerService.Root(player)
		-- 0.1.467: one roll per press; a fail locks T for FailLock s (or for good with OneTry)
		if char:GetAttribute("WillTried") == stampDown and CFG.OneTry then
			return false, "spent"
		end
		local retryAt = char:GetAttribute("GetUpRetryAt")
		if typeof(retryAt) == "number" and os.clock() < retryAt then
			return false, "retry", { lock = retryAt - os.clock() }
		end
		local chance = KD.GetUpChance(player)
		if math.random() >= chance then
			char:SetAttribute("WillTried", stampDown)
			char:SetAttribute("GetUpRetryAt", os.clock() + CFG.FailLock)
			if root then
				Net.FX("Miss", { pos = root.Position + Vector3.new(0, 3, 0), text = "FAILED" }, root.Position, 120)
			end
			return false, "failed", { lock = CFG.FailLock, oneTry = CFG.OneTry, chance = chance }
		end
		char:SetAttribute("WillTried", nil)
		char:SetAttribute("GetUpRetryAt", nil)
		standUp(player, KD.GetUpHp(player))
		-- a short window of invulnerability while they rise (the get-up is not a free hit)
		local stamp = os.clock()
		player:SetAttribute("Invulnerable", true)
		player:SetAttribute("GetUpAt", stamp)
		task.delay(CFG.IFrames, function()
			if player:GetAttribute("GetUpAt") == stamp then
				player:SetAttribute("GetUpAt", nil)
				player:SetAttribute("Invulnerable", nil)
			end
		end)
		if root then
			Net.FX("Miss", { pos = root.Position + Vector3.new(0, 3, 0), text = "WILL POWER!" }, root.Position, 250)
		end
		return true
	end, 0.3)
	Net.Handle("GiveUp", function(player)
		if not KD.IsDowned(player) then
			return false
		end
		pcall(R.VeteranService.OnGaveUp, player) -- U3: the monster that was on you gets the credit
		kill(player, nil)
		return true
	end, 1)
end

return KD
