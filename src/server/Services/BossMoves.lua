-- BossMoves (Combat v4 C3, 0.1.91-remake): runs the named boss moves of Config/BossMoves (frame data, color tells,
-- punish window). Not a service: MonsterService requires it and calls BM.Try when a boss's special is due.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cfg = require(ReplicatedStorage.Shared.Config.BossMoves)
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Anim = require(ReplicatedStorage.Shared.Modules.Anim)
local Reach = require(ReplicatedStorage.Shared.Modules.Reach)
local Fighter = require(script.Parent.MobFighter)

local BM = {}
BM.Cfg = Cfg
local R, MS
local OPTS = { ["break"] = { breaks = true }, dodge = { unparryable = true } } -- normal = nil (block / parry)
local down = RaycastParams.new()
down.FilterType = Enum.RaycastFilterType.Include

function BM.Init(registry, ms)
	R, MS = registry, ms
end

function BM.Has(mob)
	return Cfg.Sets[mob.def.id] ~= nil and mob.hum ~= nil and not mob.sea and not mob.chain
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- a spot at the boss's feet height (big voxel bosses have their root 20 studs up): telegraphs + hit checks use it
local function feet(mob, pos)
	local ok, cf, size = pcall(mob.model.GetBoundingBox, mob.model)
	local y = ok and (cf.Position.Y - size.Y / 2) or (mob.root.Position.Y - 3)
	return Vector3.new(pos.X, y + 0.1, pos.Z)
end

local function say(mob, text)
	local p = mob.root.Position
	Net.FX("Miss", { pos = p + Vector3.new(0, 5, 0), text = text }, p, 200)
end

-- weighted pick among the moves that fit the gap and are off cooldown (never the same move twice in a row)
local function pick(mob, gap, now)
	local ready = mob.moveReady or {}
	mob.moveReady = ready
	local pool, total = {}, 0
	for _, m in ipairs(Cfg.Sets[mob.def.id]) do
		if now >= (ready[m.id] or 0) and gap <= m.reach and gap >= (m.minReach or 0) and m.id ~= mob.lastMove then
			table.insert(pool, m)
			total += m.weight or 1
		end
	end
	local r = math.random() * total
	for _, m in ipairs(pool) do
		r -= m.weight or 1
		if r <= 0 then
			return m
		end
	end
	return nil
end

local function playersIn(center, radius)
	local out = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root and flat(root.Position - center).Magnitude <= radius + 1.5 and math.abs(root.Position.Y - center.Y) < 16 then
			table.insert(out, pl)
		end
	end
	return out
end

local function telegraph(move, d, at, time)
	d.time = time
	d.dodge = move.color == "dodge" or nil
	d.tell = move.color -- client VFX tcolors: normal = yellow, break = red, dodge = purple
	Net.FX("Telegraph", d, at, 300)
end

-- the boss's attack clip slowed so its strike frame lands `t` seconds from now (the wind-up reads as one motion)
-- 0.1.347: a humanoid boss winds up its weapon's skill clip instead (MobFighter: hold at the top, fast release)
local SHAPE_KIND = { front = "Melee", spin = "AoE", leap = "AoE", line = "Melee", dashes = "Dash" }
local function windupClip(mob, t, move)
	if not mob.walkTrack then
		return
	end
	local kind = move and (move.dash and "Dash" or SHAPE_KIND[move.shape]) or "Melee"
	if Fighter.SkillClip(mob, kind) then
		Fighter.Windup(mob, Fighter.SkillClip(mob, kind), t)
		mob.comboN = nil
		return
	end
	local clip = mob.attackClip or "Mon_Attack"
	local strike = Anim.Strike(clip)
	local tr = Anim.Play(mob.hum, clip, { fade = 0.1 })
	if tr and strike > 0 and t > strike then
		tr:AdjustSpeed(strike / t)
		task.delay(t, function()
			if tr.IsPlaying then
				tr:AdjustSpeed(1)
			end
		end)
	end
end

local function land(mob, move, list)
	for _, pl in ipairs(list) do
		local res = R.CombatService.MonsterHit(mob, pl, move.mult, OPTS[move.color])
		if res == "parry" then
			if move.reflect then
				local at = mob.root.Position + Vector3.new(0, 4, 0)
				Net.FX("Miss", { pos = at, text = "REFLECTED!" }, at, 200)
				MS.Damage(mob, math.floor(mob.maxHp * move.reflect), pl, true, "parry")
			end
			-- U1 Unique Scenarios will listen for "parried this boss's named move"
			pcall(R.QuestService.Event, pl, "ParryMove", move.id)
		end
	end
end

-- a short dash along dir (plane velocity, like the old boss charge), stopped short of walls
local function dash(mob, dir, len, dur)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { mob.model, workspace:FindFirstChild("Monsters") }
	local wall = workspace:Raycast(mob.root.Position, dir * len, params)
	if wall then
		len = math.max(4, wall.Distance - 4)
	end
	local from = mob.root.Position
	Net.FX("BossCharge", { from = from, to = from + dir * len, time = dur }, from, 300)
	local att = Instance.new("Attachment")
	att.Parent = mob.root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = math.huge
	lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * (len / dur)
	lv.Parent = mob.root
	task.delay(dur, function()
		lv:Destroy()
		att:Destroy()
	end)
	return from, from + dir * len
end

-- ballistic hop onto `to` (LinearVelocity, the humanoid's own air control would eat a plain velocity)
local function hop(mob, to, air)
	local root = mob.root
	local d = flat(to - root.Position)
	local go = d / air
	local up = workspace.Gravity * air * 0.5
	local att = Instance.new("Attachment")
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = math.huge
	lv.Parent = root
	local t0 = os.clock()
	while os.clock() - t0 < air and lv.Parent and not mob.dead do
		lv.VectorVelocity = go + Vector3.new(0, up - workspace.Gravity * (os.clock() - t0), 0)
		task.wait()
	end
	lv:Destroy()
	att:Destroy()
end

-- solid ground (not water) under a spot of the map
local function groundUnder(pos)
	local world = workspace:FindFirstChild("World")
	if not world then
		return true
	end
	down.FilterDescendantsInstances = { world, workspace:FindFirstChild("Handmade") }
	local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -24, 0), down)
	return hit ~= nil and hit.Material ~= Enum.Material.Water
end

-- dead, gone or STAGGERED (stance full): the move stops there
local function broken(mob)
	return mob.dead or not mob.root or (mob.staggerUntil ~= nil and os.clock() < mob.staggerUntil)
end

-- start a move at the current target; false = none fits right now (try again soon)
function BM.Try(mob, troot, now)
	if not troot or not mob.root then
		return false
	end
	local gap = Reach.Gap(troot.Position, mob.model)
	local move = pick(mob, gap, now)
	if not move then
		return false
	end
	local center = mob.root.Position
	local dir = flat(troot.Position - center)
	dir = dir.Magnitude > 0.5 and dir.Unit or flat(mob.root.CFrame.LookVector).Unit
	local hitAt = move.windup -- seconds from now to the first strike
	local leapTo
	if move.shape == "leap" then
		leapTo = troot.Position - dir * 3
		if not groundUnder(leapTo) then
			mob.moveReady[move.id] = now + 2
			return false
		end
		hitAt = move.windup + (move.air or 0.5)
	end
	local last = 0 -- seconds after the first strike when the last one lands
	if move.hits then
		last = move.hits[#move.hits]
	elseif move.shape == "dashes" then
		last = (move.count - 1) * move.gap
	end
	mob.lastMove = move.id
	mob.moveReady[move.id] = now + (move.cooldown or 0)
	local total = hitAt + last + move.recovery
	mob.knockUntil = math.max(mob.knockUntil or 0, now + total)
	mob.lastAttack = now + total
	mob.hum:MoveTo(center)
	mob.root.CFrame = CFrame.lookAt(center, center + dir)
	say(mob, move.name)
	Net.FX("MobTell", { model = mob.model, kind = move.color, time = hitAt }, center, 300)
	windupClip(mob, hitAt, move)

	local function front()
		local reach = move.range or 14
		return feet(mob, mob.root.Position + dir * (reach * 0.5)), reach * 0.5 + 2
	end
	if move.shape == "front" then
		local c, r = front()
		telegraph(move, { kind = "circle", pos = c, radius = r }, center, hitAt)
	elseif move.shape == "spin" then
		telegraph(move, { kind = "circle", pos = feet(mob, center), radius = move.radius }, center, hitAt)
	elseif move.shape == "line" then
		local f = feet(mob, center)
		telegraph(move, { kind = "line", from = f, to = f + dir * move.len, width = move.width }, center, hitAt)
	elseif move.shape == "leap" then
		telegraph(move, { kind = "circle", pos = feet(mob, leapTo), radius = move.radius }, center, hitAt)
	end

	task.spawn(function()
		if move.shape == "dashes" then
			task.wait(move.windup - move.gap)
			for i = 1, move.count do
				if broken(mob) then
					return
				end
				-- each dash re-aims at the target's spot: a red line + a tell for the next strike
				local tr = mob.target and R.PlayerService.Root(mob.target)
				local p = mob.root.Position
				local d = tr and flat(tr.Position - p) or dir
				d = d.Magnitude > 0.5 and d.Unit or dir
				local len = math.min(move.len, (tr and flat(tr.Position - p).Magnitude or move.len) + 6)
				local f = feet(mob, p)
				telegraph(move, { kind = "line", from = f, to = f + d * len, width = move.width }, p, move.gap)
				if i > 1 then
					Net.FX("MobTell", { model = mob.model, kind = move.color, time = move.gap }, p, 300)
					windupClip(mob, move.gap, move) -- 0.1.347: every dash gets its own wind-up + strike
				end
				task.wait(move.gap)
				if broken(mob) then
					return
				end
				mob.root.CFrame = CFrame.lookAt(mob.root.Position, mob.root.Position + d)
				local from, to = dash(mob, d, len, 0.18)
				land(mob, move, MS.PlayersInLine(feet(mob, from), feet(mob, to), move.width))
			end
		else
			if move.shape == "leap" then
				task.wait(move.windup)
				if broken(mob) then
					return
				end
				hop(mob, leapTo, move.air or 0.5)
			else
				task.wait(hitAt)
			end
			local times = { 0 }
			for _, t in ipairs(move.hits or {}) do
				table.insert(times, t)
			end
			local t0 = os.clock()
			for _, t in ipairs(times) do
				task.wait(math.max(0, t - (os.clock() - t0)))
				if broken(mob) then
					return
				end
				local list
				if move.shape == "front" then
					local c, r = front()
					list = playersIn(c, r)
					Net.FX("Slam", { pos = c, radius = r }, c, 300)
				elseif move.shape == "spin" or move.shape == "leap" then
					local r = move.radius
					local c = feet(mob, mob.root.Position)
					list = playersIn(c, r)
					Net.FX("Slam", { pos = c, radius = r }, c, 300)
				else -- line
					local from = mob.root.Position
					local to = from + dir * move.len
					if move.dash then
						from, to = dash(mob, dir, move.len, 0.35)
					end
					list = MS.PlayersInLine(feet(mob, from), feet(mob, to), move.width)
				end
				land(mob, move, list)
			end
		end
		-- the punish window: the boss stands open, hits fill its stance faster
		if broken(mob) then
			return
		end
		mob.openUntil = os.clock() + move.recovery
		local at = mob.root.Position + Vector3.new(0, 5, 0)
		Net.FX("Miss", { pos = at, text = "OPENING!" }, at, 200)
	end)
	return true
end

return BM
