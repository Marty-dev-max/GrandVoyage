-- GuardService (remake R1, docs/Plan-Movement-Combat-v3.md sec 3-4): Block / Parry / Posture, dash i-frames and
-- fall damage. Every monster blow reaches the player through CombatService.MonsterHit and every PvP hit through
-- hitTarget: both call GS.Check before any damage lands.
--   Block (hold F): blows from the front deal Guard.BlockMult and fill Posture (char attr Posture, drains after a
--     beat); a full gauge = GUARD BREAK (stunned Guard.BreakStun s, the blow lands in full).
--   Parry: a blow landing within ParryWindow (+ ParryGrace) of the F press does nothing and stuns the attacker.
--     Pressing again within ParryCooldown opens no window, so mashing F never parries.
--   Dodge: CombatService's Dash handler calls GS.OnDash; blows inside the i-frames miss ("DODGE").
--   Falls: watched on the server from the replicated root velocity (no client report to trust).
--     Parkour (Controllers/Parkour) may soften one: "grab" (a wall caught me: only counted with a wall within
--     Parkour.GrabWall studs) cancels a fall that ends within GrabGrace s; "roll" (Dash key before landing) takes
--     RollMult of the damage and raises the knock-down height by RollDownMult. Falls are judged 0.15 s late for that.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local GS = {}
local R
local G = GameConfig.Guard
local F = GameConfig.Fall
local PK = GameConfig.Parkour
local st = {} -- player -> { on, t0, lastStart, parryOpen, posture, hitAt, brokenUntil, dodgeUntil }

function GS.Init(registry)
	R = registry
end

local function S(player)
	local s = st[player]
	if not s then
		s = { posture = 0, hitAt = 0, lastStart = -99, brokenUntil = 0, dodgeUntil = 0 }
		st[player] = s
	end
	return s
end

local function publish(player, s)
	local char = player.Character
	if char then
		char:SetAttribute("Blocking", s.on or nil)
		char:SetAttribute("Posture", s.posture > 0.5 and math.floor(s.posture + 0.5) or nil)
	end
end

local function fxAt(player, kind)
	local root = R.PlayerService.Root(player)
	if root then
		local at = root.Position + root.CFrame.LookVector * 1.6 + Vector3.new(0, 1.2, 0)
		Net.FX("Guard", { kind = kind, pos = at, char = player.Character }, at, 200)
	end
end

function GS.IsBlocking(player)
	local s = st[player]
	return s ~= nil and s.on == true
end

-- U2 (MobTactics): how long the player has held Block without letting go (0 when not blocking)
function GS.HeldFor(player)
	local s = st[player]
	return (s and s.on and s.t0) and os.clock() - s.t0 or 0
end

function GS.OnDash(player)
	local s = S(player)
	local d = R.PlayerService.Derived(player) -- remake R3 talent Ghost Step (d.dodgeAdd)
	s.dodgeUntil = os.clock() + GameConfig.Dodge.IFrames + GameConfig.Dodge.Grace + (d and d.dodgeAdd or 0)
	if s.on then
		s.on = false
		publish(player, s)
	end
end

-- 0.1.271 Evasive (Ctrl, TokiService): a longer i-frame window than the Dash; its blows say "EVADED"
function GS.OnEvasive(player, secs)
	local s = S(player)
	s.dodgeUntil = math.max(s.dodgeUntil, os.clock() + secs)
	s.evadeUntil = s.dodgeUntil
	if s.on then
		s.on = false
		publish(player, s)
	end
end

local function breakGuard(player, s, now)
	s.posture = 0
	s.on = false
	s.brokenUntil = now + G.BreakStun
	publish(player, s)
	fxAt(player, "break")
	Net.Push(player, "Stun", { seconds = G.BreakStun })
	Net.Push(player, "GuardBreak", { seconds = G.BreakStun })
end

-- 0.1.87 riposte: true (once) when this player parried within G.Riposte (+ grace) s. peek = do not use it up
function GS.Riposte(player, peek)
	local s = st[player]
	if not s or not s.parryAt or os.clock() - s.parryAt > G.Riposte + G.RiposteGrace then
		return false
	end
	if not peek then
		s.parryAt = nil
	end
	return true
end

-- dmg = what the blow would deal; fromPos = where it comes from (the attacker's root).
-- returns (damage to deal or nil, kind) with kind "dodge" | "parry" | "block" | "break" | nil (nothing guarded)
-- opts: boss (fills posture faster), breaks (red: a block from the front breaks at once, a parry still wins),
-- unparryable (purple: AoE / charge / grab: neither parry nor block helps, only a dodge or being out of it)
-- 0.1.271: opts.attacker = the player throwing it (PvP); Observation Toki (switched on, not blocking) reads the blow
-- and steps out of it ("sense", TokiService.Sense pays from its bar)
function GS.Check(player, fromPos, dmg, opts)
	local s = st[player]
	local now = os.clock()
	local root = R.PlayerService.Root(player)
	if s and now < s.dodgeUntil then
		if root then
			Net.FX("Miss", { pos = root.Position + Vector3.new(0, 3, 0), text = now < (s.evadeUntil or 0) and "EVADED" or "DODGE" }, root.Position, 150)
		end
		return nil, "dodge"
	end
	if not (s and s.on) and R.TokiService.Sense(player, opts and opts.attacker) then
		return nil, "sense"
	end
	if not s then
		return dmg
	end
	if not s.on or now < s.brokenUntil or not root or not fromPos or (opts and opts.unparryable) then
		return dmg
	end
	local to = (fromPos - root.Position) * Vector3.new(1, 0, 1)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if to.Magnitude < 0.1 or look.Magnitude < 0.1 or to.Unit:Dot(look.Unit) < G.FrontDot then
		return dmg -- from the side / behind: the guard does nothing
	end
	local d = R.PlayerService.Derived(player) or {} -- remake R3 talents: parryAdd, postureCut, blockCut
	if s.parryOpen and now - s.t0 <= G.ParryWindow + G.ParryGrace + (d.parryAdd or 0) then
		s.parryOpen = false -- one parry per press
		s.parried, s.parryAt = true, now -- 0.1.87: no whiff; a basic attack soon after = riposte
		Net.Push(player, "Riposte", { window = G.Riposte })
		s.posture = math.max(0, s.posture - G.ParryHeal)
		publish(player, s)
		fxAt(player, "parry")
		R.QuestService.Event(player, "Guard")
		R.QuestService.Event(player, "Parry") -- C3 Tutorial step 6
		return nil, "parry"
	end
	local hum = R.PlayerService.Humanoid(player)
	local maxHp = hum and math.max(1, hum.MaxHealth) or 100
	local k = (opts and opts.boss) and G.PostureBoss or 1
	s.posture += (G.PostureFlat + dmg / maxHp * 100 * G.PostureK) * k * (1 - (d.postureCut or 0))
	if opts and opts.breaks then
		s.posture = G.PostureMax
	end
	s.hitAt = now
	if s.posture >= G.PostureMax then
		breakGuard(player, s, now)
		return dmg, "break"
	end
	publish(player, s)
	fxAt(player, "block")
	R.QuestService.Event(player, "Guard")
	return math.max(1, math.floor(dmg * G.BlockMult * (1 - (d.blockCut or 0)))), "block"
end

-- a fall of `drop` studs: lethal falls knock down (CombatService.DamagePlayer without a killer), DownAt always does
local function fallHit(player, drop)
	local hum = R.PlayerService.Humanoid(player)
	if not hum or hum.Health <= 0 or player.Character:GetAttribute("Invulnerable") then
		return
	end
	local s = st[player]
	local now = os.clock()
	if s and now - (s.grabAt or -99) < PK.GrabGrace then
		return -- caught a wall / ledge (Parkour)
	end
	local rolled = s ~= nil and now - (s.rollAt or -99) < PK.RollWindow + 0.25
	local fd = R.PlayerService.Derived(player) -- remake R3 talent Cat Landing (d.fallCut)
	local k = math.min(F.Max, (drop - F.Safe) * F.PerStud) * (rolled and PK.RollMult or 1) * (1 - (fd and fd.fallCut or 0))
	local dmg = math.max(1, math.floor(hum.MaxHealth * k))
	local root = R.PlayerService.Root(player)
	if root then
		Net.FX("Guard", { kind = "land", pos = root.Position - Vector3.new(0, 2.6, 0), char = player.Character, k = k, roll = rolled or nil }, root.Position, 200)
	end
	R.CombatService.DamagePlayer(player, dmg, nil)
	if drop >= F.DownAt * (rolled and PK.RollDownMult or 1) and not R.KnockdownService.IsDowned(player) and hum.Health > 0 then
		R.KnockdownService.Down(player)
	end
end

function GS.Start()
	Net.Handle("Guard", function(player, data)
		if type(data) ~= "table" then
			return false
		end
		local s = S(player)
		local now = os.clock()
		if data.on == true then
			local hum = R.PlayerService.Humanoid(player)
			if now < s.brokenUntil or now < (s.whiffUntil or 0) or not hum or hum.Health <= 0 or R.KnockdownService.IsDowned(player) then
				return false
			end
			if not s.on then
				s.on = true
				s.t0 = now
				s.parried = false
				s.parryOpen = now - s.lastStart >= G.ParryCooldown
				s.lastStart = now
			end
		else
			-- 0.1.87 whiff: a quick tap that parried nothing leaves the guard down for G.Whiff s (no parry spam)
			if s.on and not s.parried and now - s.t0 < G.WhiffTap then
				s.whiffUntil = now + G.Whiff
				local root = R.PlayerService.Root(player)
				if root then
					Net.FX("Miss", { pos = root.Position + Vector3.new(0, 3, 0), text = "WHIFF" }, root.Position, 150)
				end
			end
			s.on = false
		end
		publish(player, s)
		return true
	end, 0.02)

	-- Parkour reports: "grab" = a wall stopped my fall (verified: a wall near the root), "roll" = landing roll armed
	local wallRays = {}
	for i = 0, 7 do
		local a = i * math.pi / 4
		table.insert(wallRays, Vector3.new(math.cos(a), 0, math.sin(a)) * PK.GrabWall)
	end
	Net.Handle("Parkour", function(player, data)
		if type(data) ~= "table" then
			return false
		end
		local s = S(player)
		local root = R.PlayerService.Root(player)
		if not root then
			return false
		end
		if data.kind == "roll" then
			s.rollAt = os.clock()
			return true
		elseif data.kind == "grab" then
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = { player.Character }
			rp.RespectCanCollide = true
			for _, y in ipairs({ 0, 1.5, -1 }) do
				for _, dir in ipairs(wallRays) do
					local hit = workspace:Raycast(root.Position + Vector3.new(0, y, 0), dir, rp)
					if hit and math.abs(hit.Normal.Y) < 0.4 then
						s.grabAt = os.clock()
						return true
					end
				end
			end
			return false
		end
		return false
	end, 0.1)

	Players.PlayerRemoving:Connect(function(player)
		st[player] = nil
	end)

	-- posture drains a beat after the last blocked blow
	task.spawn(function()
		while true do
			local now = os.clock()
			for player, s in pairs(st) do
				-- 0.1.87: holding the guard wears it down by itself; it only recovers once lowered
				if s.on and now - s.t0 > G.HoldGrace and now >= s.brokenUntil then
					s.posture += G.HoldRate * 0.1
					if s.posture >= G.PostureMax then
						breakGuard(player, s, now)
					else
						publish(player, s)
					end
				elseif s.posture > 0 and not s.on and now - s.hitAt > G.DrainDelay then
					s.posture = math.max(0, s.posture - G.PostureDrain * 0.1)
					publish(player, s)
				end
				if s.on and R.KnockdownService.IsDowned(player) then
					s.on = false
					publish(player, s)
				end
			end
			task.wait(0.1)
		end
	end)

	-- falls: a drop starts when the root falls faster than FallVel and ends when it stops; teleports, flight,
	-- seats, swimming, the downed ragdoll and rubber (Bounce) bodies reset it
	local falls = {} -- player -> { peak, minV, last }
	local safeV = math.sqrt(2 * workspace.Gravity * F.Safe) * 0.7
	local SEA = GameConfig.SeaLevel or 0
	RunService.Heartbeat:Connect(function()
		for _, player in ipairs(Players:GetPlayers()) do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if root and hum and hum.Health > 0 then
				local f = falls[player]
				local p = root.Position
				if not f or f.char ~= char then
					f = { last = p, char = char }
					falls[player] = f
				end
				if (p - f.last).Magnitude > 60 then
					f.peak = nil -- teleported (fast travel, respawn, summon)
				end
				f.last = p
				local vy = root.AssemblyLinearVelocity.Y
				local state = hum:GetState()
				if char:GetAttribute("Flying") or char:GetAttribute("Downed") or hum.Sit or root.Anchored
					or state == Enum.HumanoidStateType.Swimming or player:GetAttribute("Fruit") == "Bounce" then
					f.peak = nil
				elseif vy < -F.FallVel then
					if not f.peak then
						f.peak, f.minV = p.Y, vy
					end
					f.minV = math.min(f.minV, vy)
				elseif f.peak then
					local drop, impact = f.peak - p.Y, -f.minV
					f.peak = nil
					if drop > F.Safe and impact > safeV and p.Y > SEA + 3 then
						task.delay(0.15, fallHit, player, drop) -- a beat late: a Parkour grab / roll report may still be on its way
					end
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		falls[player] = nil
	end)
end

return GS
