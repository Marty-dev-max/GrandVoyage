-- ExecuteService (0.1.436-remake, owner 12 Dec 2026, Deepwoken-style knocked state): what happens to a DOWNED player.
--   Pose: KnockdownService.Down calls ES.PoseDowned: the body kneels (Downed_Idle, played by the server so everyone sees
--     it) with the root held on the ground: anchored on solid ground, welded to a moving deck (ships), left alone in
--     water (the old Physics fall). R15 joints are AnimationConstraints, so the old Motor6D ragdoll never worked.
--   Carry (V, request "Carry"): lift a downed player within Carry.Reach onto your right shoulder (Weld root -> root at
--     Executions.CarryOffsetCF, the victim's parts massless + no collision, Carry_Hold upper body on you, Carried_Limp
--     on them); "Carry" again drops them in front of you (kneeling again). Allowed on your party, or on anyone you
--     could fight right now (PvP rules, not in their safe zone). You cannot attack, cast or dash while carrying; the
--     carry ends if you go down, die, sit, swim or start an execution, or when they get up / leave.
--   Execute (B, request "Execute"): only a target you could fight (PvPService.CanFight), neither of you in a safe
--     zone. The executor's weapon type picks the set (Config/Executions: animation pair, placement, blows, kill time).
--     The executor is welded to the victim at the set's spot; a hit taken before the kill frame breaks it
--     (Execute.CancelOnHit). On the kill frame: "Executed" push (YOU DIED screen) + PvPService.OnPlayerKilled.
--   Monsters: KnockdownService.TryExecute plays the same pairs (R15 humanoid fighters by their weapon, beasts rear up
--     with Mon_Execute) on the last seconds of the wind-up: ES.MobExecute / ES.MobCancel.
-- Character attributes: DownedPose (posed), Carrying (victim UserId), CarriedBy (carrier UserId), Executing (on the
-- executor), BeingExecuted (on the victim). Clients read them (Controllers/CarryExecute, Combat, Sprint, Parkour).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Anim = require(Shared.Modules.Anim)
local GameConfig = require(Shared.Config.GameConfig)
local Exec = require(Shared.Config.Executions)
local WeaponInfo = require(Shared.Modules.WeaponInfo)
local Projectiles = require(Shared.Config.Projectiles)

local ES = {}
local R
local CC = GameConfig.Carry
local EC = GameConfig.Execute

local carries = {} -- carrier -> { victim, weld, saved = { [part] = { massless, collide } } }
local carriedBy = {} -- victim -> carrier
local execs = {} -- victim -> { executor (player | nil), mob, set, token, weld, killed }
local execBy = {} -- executor player -> victim

function ES.Init(registry)
	R = registry
end

local function charOf(p)
	return p and p.Character
end
local function rootOf(p)
	local c = charOf(p)
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function humOf(p)
	local c = charOf(p)
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function downed(p)
	local c = charOf(p)
	return c ~= nil and c:GetAttribute("Downed") ~= nil
end
local function alive(p)
	local h = humOf(p)
	return h ~= nil and h.Health > 0 and not downed(p)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false
local function groundUnder(pos)
	local list = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(list, pl.Character)
		end
	end
	rayParams.FilterDescendantsInstances = list
	local hit = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), rayParams)
	if not hit or hit.Material == Enum.Material.Water then
		return nil
	end
	return hit
end

local function standHeight(hum, root)
	return root.Size.Y / 2 + (hum.HipHeight > 0 and hum.HipHeight or 2)
end

local function unpose(char)
	if not char then
		return
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	if root then
		root.Anchored = false
		local w = root:FindFirstChild("DownedWeld")
		if w then
			w:Destroy()
		end
	end
	char:SetAttribute("DownedPose", nil)
end

-- kneel the downed player at `at` (a world position, default where they are), facing `look` (default their facing)
function ES.PoseDowned(player, at, look)
	local char, hum, root = charOf(player), humOf(player), rootOf(player)
	if not char or not hum or not root or not downed(player) then
		return
	end
	local seat = hum.SeatPart
	if seat then
		hum.Sit = false
		local sw = seat:FindFirstChild("SeatWeld")
		if sw then
			sw:Destroy()
		end
	end
	unpose(char)
	local pos = at or root.Position
	local hit = groundUnder(pos)
	if hit then
		local dir = look or root.CFrame.LookVector
		dir = Vector3.new(dir.X, 0, dir.Z)
		if dir.Magnitude < 0.05 then
			dir = Vector3.new(0, 0, -1)
		end
		local p = hit.Position + Vector3.new(0, standHeight(hum, root), 0)
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.lookAt(p, p + dir.Unit)
		local base = hit.Instance
		if base:IsA("BasePart") and not base.AssemblyRootPart.Anchored and not base:IsDescendantOf(workspace.Terrain) then
			local w = Instance.new("WeldConstraint") -- a moving deck: ride along with it
			w.Name = "DownedWeld"
			w.Part0, w.Part1 = root, base
			w.Parent = root
		else
			root.Anchored = true
		end
		char:SetAttribute("DownedPose", true)
	end
	Anim.Play(hum, Exec.DownedClip, { fade = 0.3 })
end

-- KnockdownService.standUp: they get up (revive, will power, recovery)
function ES.OnStandUp(player)
	local carrier = carriedBy[player]
	if carrier then
		ES.Drop(carrier, true)
	end
	local ex = execs[player]
	if ex then
		ES.CancelExecution(player, nil)
	end
	local hum = humOf(player)
	if hum then
		Anim.Stop(hum, Exec.DownedClip, 0.3)
	end
	unpose(charOf(player))
end

-- ===== Carry =====
local function relationOk(a, b)
	if R.PartyService.Same(a, b) then
		return true
	end
	return R.PvPService.CanFight(a, b) and R.PvPService.SafeReason(b) == nil
end

local function busy(p)
	local c = charOf(p)
	return c == nil or c:GetAttribute("Carrying") ~= nil or c:GetAttribute("Executing") ~= nil or p:GetAttribute("Cuffed") ~= nil
		or p:GetAttribute("Vending") ~= nil or (humOf(p) and humOf(p).SeatPart ~= nil) or R.HitStunService.Stunned(p)
end

-- the closest downed player within reach that `filter(victim)` accepts
local function nearestDowned(player, reach, filter)
	local r = rootOf(player)
	if not r then
		return nil
	end
	local best, bestD = nil, reach
	for _, v in ipairs(Players:GetPlayers()) do
		if v ~= player and downed(v) then
			local vr = rootOf(v)
			local d = vr and (vr.Position - r.Position).Magnitude
			if d and d <= bestD and filter(v) then
				best, bestD = v, d
			end
		end
	end
	return best
end

local function setCarryBody(victim, on, saved)
	local char = charOf(victim)
	if not char then
		return
	end
	for _, p in ipairs(char:GetDescendants()) do
		if p:IsA("BasePart") then
			if on then
				saved[p] = { p.Massless, p.CanCollide }
				p.Massless = true
				p.CanCollide = false
			elseif saved[p] then
				p.Massless, p.CanCollide = saved[p][1], saved[p][2]
			end
		end
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	if root then
		root.RootPriority = on and -10 or 0
	end
end

function ES.Carry(player, victim)
	local cr, vr, vh, ch = rootOf(player), rootOf(victim), humOf(victim), humOf(player)
	if not cr or not vr or not vh or not ch then
		return false
	end
	if carriedBy[victim] or execs[victim] then
		return false, "Someone else has them"
	end
	unpose(charOf(victim))
	Anim.Stop(vh, Exec.DownedClip, 0.15)
	local saved = {}
	setCarryBody(victim, true, saved)
	vh.PlatformStand = true
	local off = Exec.CarryOffsetCF(CFrame)
	vr.CFrame = cr.CFrame * off
	local w = Instance.new("Weld")
	w.Name = "CarryWeld"
	w.Part0, w.Part1 = cr, vr
	w.C0 = off
	w.Parent = cr
	carries[player] = { victim = victim, weld = w, saved = saved }
	carriedBy[victim] = player
	charOf(player):SetAttribute("Carrying", victim.UserId)
	charOf(victim):SetAttribute("CarriedBy", player.UserId)
	local prompt = vr:FindFirstChild("RevivePrompt")
	if prompt then
		prompt.Enabled = false
	end
	Anim.Play(vh, Exec.Carry.victim, { fade = 0.2 })
	Anim.Play(ch, Exec.Carry.carrier, { fade = 0.2 })
	Net.FX("Carry", { a = charOf(player), v = charOf(victim), on = true }, cr.Position, 200)
	R.PlayerService.Notify(victim, player.DisplayName .. " is carrying you.", R.PartyService.Same(player, victim) and "good" or "bad")
	return true
end

-- put the carried player down in front of the carrier (kneeling again if still downed)
function ES.Drop(player, quiet)
	local c = carries[player]
	if not c then
		return false
	end
	carries[player] = nil
	local victim = c.victim
	carriedBy[victim] = nil
	if c.weld then
		c.weld:Destroy()
	end
	local pc = charOf(player)
	if pc then
		pc:SetAttribute("Carrying", nil)
	end
	local ch = humOf(player)
	if ch then
		Anim.Stop(ch, Exec.Carry.carrier, 0.2)
	end
	local vc, vh, vr, cr = charOf(victim), humOf(victim), rootOf(victim), rootOf(player)
	if vc then
		vc:SetAttribute("CarriedBy", nil)
		setCarryBody(victim, false, c.saved)
	end
	if vh then
		Anim.Stop(vh, Exec.Carry.victim, 0.2)
		vh.PlatformStand = false
	end
	if vr and cr then
		local look = cr.CFrame.LookVector
		local at = cr.Position + Vector3.new(look.X, 0, look.Z).Unit * CC.DropAhead
		vr.CFrame = CFrame.lookAt(at, at - look) -- they face the carrier
		vr.AssemblyLinearVelocity = Vector3.zero
		local prompt = vr:FindFirstChild("RevivePrompt")
		if prompt then
			prompt.Enabled = true
		end
		if downed(victim) then
			ES.PoseDowned(victim, at, -look)
		end
	end
	if not quiet and cr then
		Net.FX("Carry", { a = pc, v = vc, on = false }, cr.Position, 200)
	end
	return true
end

-- ===== Execute =====
local function setFor(player)
	local p = R.DataService.Get(player)
	local wType = WeaponInfo.TypeOf(p)
	return Exec.SetFor(wType, Projectiles.ByWeapon[wType or ""] ~= nil or WeaponInfo.ShotOf(p) ~= nil)
end

local function canExecute(player, victim)
	return R.PvPService.CanFight(player, victim) and R.PvPService.SafeReason(victim) == nil and R.PvPService.SafeReason(player) == nil
end

local function finishExecutor(ex)
	if ex.weld then
		ex.weld:Destroy()
		ex.weld = nil
	end
	local p = ex.executor
	if p then
		execBy[p] = nil
		local c, h = charOf(p), humOf(p)
		if c then
			c:SetAttribute("Executing", nil)
		end
		if h then
			Anim.Stop(h, Exec.Sets[ex.set].exec, 0.25)
			h.PlatformStand = false
		end
	end
end

-- stop an execution before the kill (the executor was hit / left / the victim got up)
function ES.CancelExecution(victim, why)
	local ex = execs[victim]
	if not ex or ex.killed then
		return
	end
	execs[victim] = nil
	ex.token = nil
	finishExecutor(ex)
	local vc, vh, vr = charOf(victim), humOf(victim), rootOf(victim)
	if vc then
		vc:SetAttribute("BeingExecuted", nil)
	end
	if vh then
		Anim.Stop(vh, Exec.Sets[ex.set].victim, 0.25)
	end
	if vr then
		local prompt = vr:FindFirstChild("RevivePrompt")
		if prompt then
			prompt.Enabled = true
		end
		if why then
			Net.FX("Miss", { pos = vr.Position + Vector3.new(0, 4, 0), text = why }, vr.Position, 250)
		end
	end
	if downed(victim) then
		ES.PoseDowned(victim)
	end
end

-- kill on the set's kill frame; by = display name, level, killer player (PvP) or mob
local function killVictim(victim, by, level, killer)
	local h = humOf(victim)
	if not h or h.Health <= 0 then
		return
	end
	Net.Push(victim, "Executed", { by = by, level = level })
	local vr = rootOf(victim)
	if vr then
		Net.FX("Miss", { pos = vr.Position + Vector3.new(0, 3, 0), text = "EXECUTED" }, vr.Position, 250)
	end
	h.Health = 0
	if killer then
		pcall(R.PvPService.OnPlayerKilled, victim, killer)
	end
end

local function startPair(victim, set, executorHum, opts)
	local s = Exec.Sets[set]
	local vc, vh, vr = charOf(victim), humOf(victim), rootOf(victim)
	vc:SetAttribute("BeingExecuted", true)
	local prompt = vr:FindFirstChild("RevivePrompt")
	if prompt then
		prompt.Enabled = false
	end
	Anim.Stop(vh, Exec.DownedClip, 0.1)
	Anim.Play(vh, s.victim, { fade = 0.1 })
	if executorHum then
		Anim.Play(executorHum, s.exec, { fade = 0.1 })
	end
	Net.FX("Execute", { set = set, a = opts.model, v = vc }, vr.Position, 250)
end

function ES.Execute(player, victim)
	local set = setFor(player)
	local s = Exec.Sets[set]
	local ch, cr, vr = humOf(player), rootOf(player), rootOf(victim)
	if not ch or not cr or not vr then
		return false
	end
	-- the victim kneels where they are; the executor is welded to their spot for the set
	if not charOf(victim):GetAttribute("DownedPose") then
		ES.PoseDowned(victim)
	end
	if not charOf(victim):GetAttribute("DownedPose") then
		return false, "Not on solid ground" -- in the water: no execution
	end
	local off = Exec.OffsetCF(s, CFrame)
	cr.CFrame = vr.CFrame * off
	cr.AssemblyLinearVelocity = Vector3.zero
	local w = Instance.new("Weld")
	w.Name = "ExecuteWeld"
	w.Part0, w.Part1 = vr, cr
	w.C0 = off
	w.Parent = vr
	ch.PlatformStand = true
	local token = {}
	local ex = { executor = player, set = set, token = token, weld = w }
	execs[victim] = ex
	execBy[player] = victim
	charOf(player):SetAttribute("Executing", victim.UserId)
	startPair(victim, set, ch, { model = charOf(player) })
	R.PlayerService.Notify(victim, player.DisplayName .. " is executing you!", "bad")
	task.delay(s.kill, function()
		if ex.token ~= token or execs[victim] ~= ex then
			return
		end
		ex.killed = true
		local lvl = player:GetAttribute("Level")
		killVictim(victim, player.DisplayName, lvl, player)
	end)
	task.delay(s.length, function()
		if ex.token ~= token then
			return
		end
		ex.token = nil
		if execs[victim] == ex then
			execs[victim] = nil
		end
		finishExecutor(ex)
		local vc = charOf(victim)
		if vc then
			vc:SetAttribute("BeingExecuted", nil)
		end
	end)
	return true
end

-- CombatService.DamagePlayer: a blow on an executor before the kill frame breaks the execution
function ES.OnHurt(player)
	local victim = execBy[player]
	if victim and EC.CancelOnHit then
		ES.CancelExecution(victim, "INTERRUPTED!")
	end
end

-- ===== Monster executes (KnockdownService.TryExecute) =====
-- the set a monster uses: humanoid fighters by their weapon, every other monster rears up (Beast)
function ES.MobSet(mob)
	if mob.fighter and mob.fighter.w then
		return Exec.SetFor(mob.fighter.w, false)
	end
	return "Beast"
end

-- start the pair; the kill itself stays with KnockdownService (it fires on the wind-up's end = s.kill from now)
function ES.MobExecute(mob, victim)
	local set = ES.MobSet(mob)
	local s = Exec.Sets[set]
	local vr = rootOf(victim)
	if not vr or not mob.root or execs[victim] or carriedBy[victim] then
		return nil
	end
	if not charOf(victim):GetAttribute("DownedPose") then
		ES.PoseDowned(victim)
	end
	mob.knockUntil = math.max(mob.knockUntil or 0, os.clock() + s.length)
	if mob.hum then
		mob.hum:MoveTo(mob.root.Position)
	end
	if s.beast then
		local look = Vector3.new(vr.Position.X, mob.root.Position.Y, vr.Position.Z)
		if (look - mob.root.Position).Magnitude > 0.5 then
			mob.root.CFrame = CFrame.lookAt(mob.root.Position, look)
		end
	else
		-- a humanoid fighter steps onto the set's spot (kept at its own root height: its hips differ from a player's)
		local cf = vr.CFrame * Exec.OffsetCF(s, CFrame)
		mob.root.CFrame = CFrame.new(cf.Position.X, mob.root.Position.Y, cf.Position.Z) * cf.Rotation
		mob.root.AssemblyLinearVelocity = Vector3.zero
	end
	local ex = { mob = mob, set = set, token = {} }
	execs[victim] = ex
	startPair(victim, set, mob.hum, { model = mob.model })
	return set
end

function ES.MobCancel(mob, victim)
	local ex = execs[victim]
	if ex and ex.mob == mob then
		if mob.hum then
			Anim.Stop(mob.hum, Exec.Sets[ex.set].exec, 0.2)
		end
		ES.CancelExecution(victim, nil)
	end
end

function ES.MobKilled(victim)
	local ex = execs[victim]
	if ex then
		ex.killed = true
		execs[victim] = nil
	end
end

function ES.Start()
	Net.Handle("Carry", function(player)
		if carries[player] then
			return ES.Drop(player)
		end
		if not alive(player) or busy(player) then
			return false
		end
		local v = nearestDowned(player, CC.Reach, function(v)
			return not carriedBy[v] and not execs[v] and relationOk(player, v)
		end)
		if not v then
			return false, "Nobody to carry"
		end
		return ES.Carry(player, v)
	end, 0.4)
	Net.Handle("Execute", function(player)
		if not alive(player) or execBy[player] then
			return false
		end
		local own = carries[player]
		if R.HitStunService.Stunned(player) or player:GetAttribute("Cuffed") ~= nil or (humOf(player) and humOf(player).SeatPart) then
			return false
		end
		local v = nearestDowned(player, GameConfig.Execute.Reach, function(v)
			return (not carriedBy[v] or (own and own.victim == v)) and not execs[v] and canExecute(player, v)
		end)
		if not v then
			return false, "Nobody you can execute here"
		end
		if own then
			ES.Drop(player, true) -- put them down first
		end
		return ES.Execute(player, v)
	end, 0.6)
	-- carries end by themselves when either side can no longer hold it
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		for carrier, c in pairs(carries) do
			local h = humOf(carrier)
			local bad = not carrier.Parent or not h or h.Health <= 0 or downed(carrier) or h.SeatPart ~= nil
				or h:GetState() == Enum.HumanoidStateType.Swimming or charOf(carrier):GetAttribute("Executing") ~= nil
			local v = c.victim
			local vh = humOf(v)
			if bad or not v.Parent or not vh or vh.Health <= 0 or not downed(v) or not c.weld.Parent then
				ES.Drop(carrier)
			end
		end
		for victim, ex in pairs(execs) do
			local vh = humOf(victim)
			local gone = not victim.Parent or not vh or vh.Health <= 0
			if not ex.killed and (gone or (ex.executor and (not ex.executor.Parent or not alive(ex.executor))) or (ex.mob and ex.mob.dead)) then
				if gone then
					execs[victim] = nil
					finishExecutor(ex)
				else
					ES.CancelExecution(victim, nil)
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(pl)
		if carries[pl] then
			ES.Drop(pl, true)
		end
		local carrier = carriedBy[pl]
		if carrier then
			ES.Drop(carrier, true)
		end
		local v = execBy[pl]
		if v then
			ES.CancelExecution(v, nil)
		end
		execs[pl] = nil
	end)
end

return ES
