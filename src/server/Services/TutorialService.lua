-- TutorialService (C3, docs/Plan-OriginCutscenes.md 3.3; numbers + lines in Config/Tutorial, steps in Config/Quests).
--   * Training props per player, built next to the Origin's teacher while a training step needs them (folder
--     workspace.TutorialYards/<UserId>): a climbing wall, a straw dummy that never hits back (3-hit combo -> quest
--     event "Combo") and a sparring dummy that swings slowly with the yellow tell (parry it -> GuardService "Parry").
--     Spots: rings around the teacher, flat dry ground with room (raycasts + a box check), so World/* is untouched.
--   * No death during the tutorial: p.tut.safe -> CombatService.DamagePlayer leaves 1 HP. Ends when the step in
--     Tutorial.SafeUntil (Castaway) or the mini boss step (tutEnd) is done.
--   * The mini boss step: the island's own one, or a personal copy near its spot when that one is dead.
--   * The kit (owner 8 Dec): new characters start without the Sea Chart + Ship in a Bottle (p.tools = {} for
--     Hotbar.HasTool, p.kitPending = still to hand over; ShipService refuses to summon); a `kit` step hands them over (GiveKit).
--     0.1.394 (owner): the chart comes when the FIRST quest step of a chain is done (QuestGuide then points at it), and
--     new characters own NO ship: they buy the Dinghy from a Shipwright, which hands over the bottle (GiveBottle).
--   * Skip: an account that finished the training once (acct record tutDone) is offered "Skip the training?".
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Tutorial = require(Shared.Config.Tutorial)
local Quests = require(Shared.Config.Quests)
local Islands = require(Shared.Config.Islands)
local Monsters = require(Shared.Config.Monsters)
local GameConfig = require(Shared.Config.GameConfig)
local ClassesCfg = require(Shared.Config.Classes)
local WeaponInfo = require(Shared.Modules.WeaponInfo)

local TS = {}
local R
local Y = Tutorial.Yard

local yardRoot -- workspace.TutorialYards
local yards = {} -- player -> { folder, center, wall, dummy, sparring, spar loop flag, boss }
local combo = {} -- player -> { n, at }

local function profileOf(player)
	return R.DataService.Get(player)
end

local function tutOf(p)
	if type(p.tut) ~= "table" then
		p.tut = {}
	end
	return p.tut
end

-- ===== no death =====
function TS.Safe(player)
	local p = profileOf(player)
	return p ~= nil and type(p.tut) == "table" and p.tut.safe == true
end

local function endSafe(player, p)
	local t = tutOf(p)
	if t.safe then
		t.safe = nil
		player:SetAttribute("TutorialSafe", nil)
		R.PlayerService.MarkDirty(player)
		R.PlayerService.Notify(player, "Training is over: from now on a lethal blow knocks you down.", "info")
	end
end

-- ===== the kit =====
function TS.GiveKit(player, quiet)
	local p = profileOf(player)
	if not p or not p.kitPending then
		return false
	end
	p.kitPending = nil
	-- Hotbar.HasTool: a table = only the tools set true; they take the next free hotbar slot by themselves
	-- (0.1.394: the chart only; the bottle comes with your first ship, GiveBottle)
	if type(p.tools) == "table" then
		p.tools.SeaChart = true
	end
	R.PlayerService.MarkDirty(player)
	if not quiet then
		Net.Push(player, "Banner", { title = "🧭 Sea Chart", subtitle = "It is on your hotbar now: pick it to look at the map." })
	end
	return true
end

-- 0.1.394: the Ship in a Bottle, with the first ship you own (ShipyardService BuyShipPreset, or the quest's Ship step
-- for a save that had its ship already). true = handed over now.
function TS.GiveBottle(player, quiet)
	local p = profileOf(player)
	if not p or type(p.tools) ~= "table" or p.tools.ShipBottle then
		return false
	end
	p.tools.ShipBottle = true
	R.PlayerService.MarkDirty(player)
	if not quiet then
		Net.Push(player, "Banner", { title = "⛵ Ship in a Bottle", subtitle = "Your ship is corked in a bottle on your hotbar: pick it and uncork it on open water." })
	end
	return true
end

-- ===== props =====
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

local function exclusions()
	local ex = { workspace:FindFirstChild("Monsters"), workspace:FindFirstChild("TutorialYards") }
	for _, pl in ipairs(Players:GetPlayers()) do
		table.insert(ex, pl.Character)
	end
	return ex
end

-- ground height at x, z (nil = water / nothing / below the sea)
local function groundAt(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), params)
	if not hit then
		return nil
	end
	local inst = hit.Instance
	if inst.Material == Enum.Material.Water or inst.Name == "Water" or inst.Name == "CalmWater" then
		return nil
	end
	if hit.Position.Y <= (GameConfig.SeaLevel or 0) + 0.5 then
		return nil
	end
	return hit.Position.Y
end

-- a flat, dry, free footprint of `size` (x, z) at (x, z): returns the ground y
local function footprint(x, z, sx, sz, h)
	local ys = {}
	for _, o in ipairs({ { 0, 0 }, { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		local y = groundAt(x + o[1] * sx / 2, z + o[2] * sz / 2)
		if not y then
			return nil
		end
		table.insert(ys, y)
	end
	local lo, hi = math.huge, -math.huge
	for _, y in ipairs(ys) do
		lo, hi = math.min(lo, y), math.max(hi, y)
	end
	if hi - lo > 1.2 then
		return nil
	end
	local box = OverlapParams.new()
	box.FilterType = Enum.RaycastFilterType.Exclude
	box.FilterDescendantsInstances = params.FilterDescendantsInstances
	-- room above the ground (+ a margin around it to walk up to it)
	local parts = workspace:GetPartBoundsInBox(CFrame.new(x, ys[1] + 0.6 + h / 2, z), Vector3.new(sx + 3, h, sz + 3), box)
	for _, part in ipairs(parts) do
		if part.CanCollide then
			return nil
		end
	end
	return ys[1]
end

-- the first free spot on rings around `center` (deterministic order, skips `taken` spots and spots within
-- Y.avoid studs of an `avoid` point)
local function findSpot(center, sx, sz, h, taken, avoid)
	params.FilterDescendantsInstances = exclusions()
	for r = Y.near, Y.far, 4 do
		local n = math.max(8, math.floor(r * 0.8))
		for i = 0, n - 1 do
			local a = (i / n) * math.pi * 2
			local x, z = center.X + math.cos(a) * r, center.Z + math.sin(a) * r
			local clear = true
			for _, t in ipairs(taken) do
				if (Vector2.new(t.X, t.Z) - Vector2.new(x, z)).Magnitude < 10 then
					clear = false
					break
				end
			end
			for _, t in ipairs(clear and avoid or {}) do
				if (Vector2.new(t.X, t.Z) - Vector2.new(x, z)).Magnitude < Y.avoid then
					clear = false
					break
				end
			end
			if clear then
				local y = footprint(x, z, sx, sz, h)
				if y then
					return Vector3.new(x, y, z)
				end
			end
		end
	end
	return nil
end

local function part(parent, name, size, cf, color, mat)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.Color = color
	p.Material = mat or Enum.Material.WoodPlanks
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local WOOD, DARK, STRAW = Color3.fromRGB(150, 105, 65), Color3.fromRGB(95, 65, 40), Color3.fromRGB(215, 185, 110)

-- a plank wall on two posts, facing the teacher
local function buildWall(folder, at, face)
	local m = Instance.new("Model")
	m.Name = "TutWall"
	local s = Y.wall.size
	local cf = CFrame.lookAt(at, Vector3.new(face.X, at.Y, face.Z)) * CFrame.new(0, s.Y / 2, 0)
	part(m, "Wall", s, cf, WOOD, Enum.Material.WoodPlanks)
	for _, x in ipairs({ -s.X / 2 - 0.4, s.X / 2 + 0.4 }) do
		part(m, "Post", Vector3.new(0.9, s.Y + 1.2, 0.9), cf * CFrame.new(x, 0.6, 0), DARK, Enum.Material.Wood)
	end
	part(m, "Cap", Vector3.new(s.X + 1.8, 0.5, s.Z + 0.6), cf * CFrame.new(0, s.Y / 2 + 0.25, 0), DARK, Enum.Material.Wood)
	m:SetAttribute("TutProp", "wall")
	m.Parent = folder
	return m
end

-- a straw dummy model a monster can be made of (HumanoidRootPart + Humanoid; MonsterService opts.model)
local function dummyModel(folder, at, face, kind)
	local m = Instance.new("Model")
	m.Name = kind == "sparring" and "SparringDummy" or "StrawDummy"
	local base = CFrame.lookAt(at, Vector3.new(face.X, at.Y, face.Z))
	local root = part(m, "HumanoidRootPart", Vector3.new(2, 2, 1), base * CFrame.new(0, 3, 0), STRAW, Enum.Material.Fabric)
	root.Transparency = 1
	root.CanCollide = false
	local body = {
		part(m, "Post", Vector3.new(0.6, 5.2, 0.6), base * CFrame.new(0, 2.6, 0), DARK, Enum.Material.Wood),
		part(m, "Arms", Vector3.new(4.2, 0.5, 0.5), base * CFrame.new(0, 4.4, 0), DARK, Enum.Material.Wood),
		part(m, "Sack", Vector3.new(1.9, 2.5, 1.3), base * CFrame.new(0, 3.6, 0), STRAW, Enum.Material.Fabric),
		part(m, "Head", Vector3.new(1.3, 1.3, 1.3), base * CFrame.new(0, 5.6, 0), STRAW, Enum.Material.Fabric),
		part(m, "Base", Vector3.new(2.4, 0.4, 2.4), base * CFrame.new(0, 0.2, 0), DARK, Enum.Material.Wood),
	}
	if kind == "sparring" then
		-- a padded club on its right arm + a red sash: this one hits back
		table.insert(body, part(m, "Club", Vector3.new(0.6, 0.6, 2.6), base * CFrame.new(2.2, 4.4, -0.9), DARK, Enum.Material.Wood))
		table.insert(body, part(m, "Sash", Vector3.new(2, 0.5, 1.4), base * CFrame.new(0, 3.2, 0), Color3.fromRGB(190, 50, 45), Enum.Material.Fabric))
	end
	for _, b in ipairs(body) do
		b.Anchored = false
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = root, b
		w.Parent = b
	end
	local hum = Instance.new("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	m.PrimaryPart = root
	root.Anchored = true
	m:SetAttribute("TutProp", kind)
	-- in workspace.Monsters: the client picks attack targets there (Combat)
	m.Parent = workspace:FindFirstChild("Monsters") or folder
	return m
end

local function dummyDef(kind)
	local spar = kind == "sparring"
	return {
		id = spar and "SparringDummy" or "StrawDummy",
		name = spar and "Sparring Dummy" or "Straw Dummy",
		level = 1, hp = 100000, atk = spar and Y.sparring.atk or 0, def = 0, exp = 0, jobExp = 0, beli = { 0, 0 },
		moveSpeed = 0, attackSpeed = spar and Y.sparring.every or 99, attackRange = spar and Y.sparring.reach or 6,
		static = true, aggro = false, aggroRadius = 0, drops = {}, cardChance = 0,
		style = { shape = "humanoid", color = STRAW, scale = 1 },
	}
end

local function onDummyHit(player)
	return function(mob, amount, pl)
		if pl ~= player then
			return 0 -- someone else's dummy: no damage numbers for them to farm
		end
		-- 3 blows in a row with no long gap = a combo (any blows: clicks, skills)
		-- 0.1.298: "no long gap" follows the weapon's own tempo (WeaponInfo.M1): a new character's Hammer swings
		-- every ~1.3 s (quick 0.85 x attack interval ~1.5), which a fixed 1.4 s window barely let through
		local p = profileOf(player)
		local d = R.PlayerService.Derived(player)
		local m = WeaponInfo.M1Of(WeaponInfo.TypeOf(p))
		local window = math.max(1.4, (d and d.attackInterval or 1.5) * m.quick + 0.6, m.reset + 0.35)
		local c = combo[player] or { n = 0, at = 0 }
		local now = os.clock()
		c.n = (now - c.at <= window) and c.n + 1 or 1
		c.at = now
		combo[player] = c
		if c.n >= 3 then
			c.n = 0
			R.QuestService.Event(player, "Combo")
		end
		task.defer(function()
			if not mob.dead then
				mob.hp = mob.maxHp -- straw does not run out
			end
		end)
		return amount
	end
end

local function spawnDummy(player, y, kind, at, face)
	local model = dummyModel(y.folder, at, face, kind)
	local mob = R.MonsterService.Spawn(nil, at, {
		def = dummyDef(kind), model = model, static = true, noRep = true, noRespawn = true,
		onDamage = onDummyHit(player),
	})
	if mob then
		mob.model:SetAttribute("TutOf", player.UserId)
	end
	return mob
end

-- the sparring dummy's slow, telegraphed swings while its trainee stands in reach
local function sparLoop(player, y)
	local S = Y.sparring
	task.spawn(function()
		while y.sparring and not y.sparring.dead and player.Parent and yards[player] == y do
			local mob = y.sparring
			local root = R.PlayerService.Root(player)
			if root and mob.root and (root.Position - mob.root.Position).Magnitude <= S.reach + 3 then
				local look = Vector3.new(root.Position.X, mob.root.Position.Y, root.Position.Z)
				mob.root.CFrame = CFrame.lookAt(mob.root.Position, look)
				Net.FX("MobTell", { model = mob.model, kind = "normal", time = 0 }, mob.root.Position, 200)
				R.MonsterService.Swing(mob, root.Position, function()
					local tr = R.PlayerService.Root(player)
					if tr and mob.root and (tr.Position - mob.root.Position).Magnitude <= S.reach + 2 then
						R.CombatService.MonsterHit(mob, player, 1)
					end
				end, S.windup, player.Character)
				task.wait(S.every)
			else
				task.wait(0.5)
			end
		end
	end)
end

local function clearYard(player)
	local y = yards[player]
	yards[player] = nil
	if not y then
		return
	end
	for _, k in ipairs({ "dummy", "sparring", "boss" }) do
		local mob = y[k]
		if mob and not mob.dead then
			pcall(R.MonsterService.Vanish, mob)
		end
		if mob and mob.model and mob.model.Parent then
			mob.model:Destroy()
		end
	end
	if y.folder then
		y.folder:Destroy()
	end
end

local function teacherPos(o)
	local n = R.WorldBuilder.FindNPC("Guide", o.island)
	return n and n.model and n.model.Parent and n.model:GetPivot().Position or (n and n.pos)
end

-- 0.1.298: what a prop must keep away from (Y.avoid): every NPC but the teacher (another Talk prompt would take E,
-- Skill 1, and a shop's walk-in ring opens its window: Bounty Board, Marine Registrar, traders, Rowan's neighbours)
-- and any other prompt holder near the yard (chests ...). The teacher's own prompt is off on the client during the
-- training (TutorialHints).
local function avoidPoints(center, island)
	local out = {}
	local reach = Y.far + Y.avoid
	for _, n in ipairs(R.WorldBuilder.NPCs()) do
		local pos = n.model and n.model.Parent and n.model:GetPivot().Position or n.pos
		if pos and not (n.role == "Guide" and n.island == island) and (pos - center).Magnitude <= reach then
			table.insert(out, pos)
		end
	end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = exclusions()
	for _, part in ipairs(workspace:GetPartBoundsInRadius(center, reach, op)) do
		local pr = part:FindFirstChildWhichIsA("ProximityPrompt")
		if pr and pr.Enabled and (part.Position - center).Magnitude > 6 then -- (> 6: not the teacher himself)
			table.insert(out, part.Position)
		end
	end
	return out
end

local function ensureYard(player, origin)
	local y = yards[player]
	if y then
		return y
	end
	local o = Tutorial.Origins[origin]
	local center = o and teacherPos(o)
	if not center then
		return nil
	end
	if not yardRoot or not yardRoot.Parent then
		yardRoot = Instance.new("Folder")
		yardRoot.Name = "TutorialYards"
		yardRoot.Parent = workspace
	end
	local folder = Instance.new("Folder")
	folder.Name = tostring(player.UserId)
	folder.Parent = yardRoot
	y = { folder = folder, center = center, origin = origin }
	yards[player] = y
	local taken = {}
	local avoid = avoidPoints(center, o.island)
	-- a spot clear of the other NPCs / prompts, else any free spot (a prop must stand somewhere)
	local function spot(sx, sz, h)
		return findSpot(center, sx, sz, h, taken, avoid) or findSpot(center, sx, sz, h, taken)
	end
	local s = Y.wall.size
	local wallAt = spot(s.X + 2, s.Z + 5, s.Y)
	if wallAt then
		table.insert(taken, wallAt)
		y.wall = buildWall(folder, wallAt, center)
	end
	local dAt = spot(4, 4, 7)
	if dAt then
		table.insert(taken, dAt)
		y.dummy = spawnDummy(player, y, "dummy", dAt, center)
	end
	local sAt = spot(4, 4, 7)
	if sAt then
		y.sparring = spawnDummy(player, y, "sparring", sAt, center)
		sparLoop(player, y)
	end
	return y
end

-- ===== the mini boss step =====
local function bossAlive(island, bossId)
	local isl = Islands.ById[island]
	if not isl then
		return false
	end
	for _, mob in ipairs(R.MonsterService.InRadius(Vector3.new(isl.x, 10, isl.z or 0), (isl.radius or 200) + 60)) do
		if mob.def.id == bossId and not mob.dead then
			return true
		end
	end
	return false
end

local function bossSpot(island, bossId)
	local isl = Islands.ById[island]
	for _, m in ipairs(isl and isl.minis or {}) do
		if m.monster == bossId then
			return isl.x + m.offset.X, (isl.z or 0) + m.offset.Y
		end
	end
	return nil
end

local function ensureBoss(player, y, step)
	if y.bossCheck then
		return
	end
	y.bossCheck = true
	task.spawn(function()
		local waited = 0
		while player.Parent and yards[player] == y do
			local p = profileOf(player)
			local s = p and R.QuestService.StepOf(p)
			if not s or s.id ~= step.id then
				break
			end
			if bossAlive(step.island, step.goal.target) then
				waited = 0
			else
				waited += 1
				if waited >= Tutorial.BossWait and not (y.boss and not y.boss.dead) then
					local x, z = bossSpot(step.island, step.goal.target)
					local pos = x and R.MonsterService.GroundAt(x, z)
					local def = Monsters[step.goal.target]
					if pos and def then
						local d = table.clone(def)
						d.respawn = nil
						y.boss = R.MonsterService.Spawn(step.goal.target, pos, { def = d, noRespawn = true, noRep = true })
						if y.boss then
							y.boss.model:SetAttribute("TutOf", player.UserId)
						end
					end
				end
			end
			task.wait(1)
		end
		y.bossCheck = nil
	end)
end

-- ===== skip offer =====
local offered = {}
local function maybeOffer(player, s)
	if offered[player] or not s.tut or s.tut > 2 then
		return
	end
	offered[player] = true
	task.spawn(function()
		local acc = R.DataService.Account(player.UserId)
		if acc and acc.tutDone and player.Parent then
			Net.Push(player, "TutorialOffer", {})
		end
	end)
end

local function markAccount(player)
	pcall(R.DataService.MarkAccount, player.UserId, "tutDone", true)
end

-- 0.1.298 step 7 (any Origin): a new character has not learned any weapon art yet (its free skill point is unspent),
-- and Combat.BarId skips a dim skill, so Skill 1 / Skill 2 did nothing; the Hammer's 7 arts even pushed Heavy
-- Attack and First Aid off the 6-skill row. The teacher teaches the first art of the weapon in hand (paid with the
-- free skill point when there is one), so Skill 1 casts. Nothing happens if one of those arts is learned already.
local function teachFirstArt(player, p, origin)
	local cls = ClassesCfg.Classes[p.class or ""]
	local first = cls and cls.skills and cls.skills[1]
	if not first or p.class == "Common" or type(p.skills) ~= "table" then
		return
	end
	for _, sk in ipairs(cls.skills) do
		if (p.skills[sk.id] or 0) > 0 then
			return
		end
	end
	if (p.skillPoints or 0) >= 1 then
		p.skillPoints -= 1
	end
	p.skills[first.id] = 1
	R.PlayerService.BarAdd(p, first.id)
	R.PlayerService.MarkDirty(player)
	local o = Tutorial.Origins[origin or ""]
	R.PlayerService.Notify(player, (o and o.teacher or "Your teacher") .. " taught you " .. (first.name or first.id) .. ": your first technique (Skill 1).", "info")
end

-- QuestService push: the current step decides what stands in the yard
function TS.Sync(player, s)
	local p = profileOf(player)
	if not p then
		return
	end
	if type(p.tut) == "table" and p.tut.safe then
		player:SetAttribute("TutorialSafe", true)
	end
	local origin = s and s.prologue
	local training = s and s.tut and s.tut >= 2 and s.tut <= 7
	if training then
		ensureYard(player, origin)
		if s.tut == 7 then
			teachFirstArt(player, p, origin)
		end
	elseif s and s.tutEnd then
		local y = ensureYard(player, origin)
		if y then
			ensureBoss(player, y, s)
		end
	elseif yards[player] then
		local y = yards[player]
		if not y.cleaning then
			y.cleaning = true
			task.delay(Y.cleanAfter, function()
				local pp = profileOf(player)
				local cur = pp and R.QuestService.StepOf(pp)
				if yards[player] == y and not (cur and (cur.tut or cur.tutEnd)) then
					clearYard(player)
				elseif yards[player] == y then
					y.cleaning = nil
				end
			end)
		end
	end
	if s then
		maybeOffer(player, s)
	end
end

-- QuestService complete(): a step is done
function TS.OnStepDone(player, s)
	local p = profileOf(player)
	if not p or not s then
		return
	end
	if s.kit or s.tut == 1 or s.id == "T01" then -- 0.1.394 (owner): the map after the first quest step
		TS.GiveKit(player)
	end
	if s.tut == 7 then
		tutOf(p).done = true
		R.PlayerService.MarkDirty(player)
		markAccount(player)
	end
	if s.tutEnd or Tutorial.SafeUntil[p.origin or ""] == s.id then
		endSafe(player, p)
	end
end

-- a new character (OriginService.Apply)
function TS.NewCharacter(d)
	d.kitPending = true
	d.tools = {} -- no Sea Chart / Ship in a Bottle until GiveKit / GiveBottle (Shared/Modules/Hotbar.HasTool)
	-- 0.1.394 (owner: "ยังไม่ต้องได้เรือตั้งแต่แรก ซื้อปุ๊บถึงค่อยได้ขวดเรือเข้ามา"): no free starter boat; the first ship is
	-- bought from a Shipwright (quest step "A Ship of Your Own", ShipPresets Dinghy price)
	d.ships = {}
	d.tut = { safe = true }
end

-- the whole tutorial is skipped (Daybreak "skip tutorial", Admin): nothing stays locked
function TS.Release(player)
	local p = profileOf(player)
	if not p then
		return
	end
	TS.GiveKit(player, true)
	if R.QuestService.HasShip(p) then
		TS.GiveBottle(player, true)
	end
	tutOf(p).done = true
	endSafe(player, p)
	clearYard(player)
end

function TS.Init(registry)
	R = registry
end

function TS.Start()
	-- Jump / Climb (client reports; Controllers/TutorialHints): only counts toward a Tut step of that kind
	local last = {}
	local wallRays = {}
	for i = 0, 7 do
		local a = i * math.pi / 4
		table.insert(wallRays, Vector3.new(math.cos(a), 0, math.sin(a)) * 3.5)
	end
	Net.Handle("Tut", function(player, data)
		if type(data) ~= "table" or (data.kind ~= "Jump" and data.kind ~= "Climb") then
			return false
		end
		local now = os.clock()
		if now - (last[player] or 0) < 0.35 then
			return false
		end
		last[player] = now
		local p = profileOf(player)
		local s = p and R.QuestService.StepOf(p)
		if not s or s.goal.kind ~= "Tut" or s.goal.target ~= data.kind then
			return false
		end
		local root = R.PlayerService.Root(player)
		if not root then
			return false
		end
		if data.kind == "Climb" then
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = { player.Character }
			rp.RespectCanCollide = true
			local wall = false
			for _, yOff in ipairs({ 0, 1.5, -1 }) do
				for _, dir in ipairs(wallRays) do
					local hit = workspace:Raycast(root.Position + Vector3.new(0, yOff, 0), dir, rp)
					if hit and math.abs(hit.Normal.Y) < 0.4 then
						wall = true
					end
				end
			end
			if not wall then
				return false
			end
		end
		R.QuestService.Event(player, "Tut", data.kind)
		return true
	end, 0.2)
	-- "skip the training?" (accounts that finished it once): the training steps pass, the fights stay
	Net.Handle("TutorialSkip", function(player)
		local p = profileOf(player)
		local q = p and type(p.quest) == "table" and p.quest
		local pro = q and type(q.pro) == "table" and q.pro
		local chain = pro and Quests.Prologue[pro.origin or ""]
		if not chain then
			return false, "No training to skip"
		end
		local cur = chain[pro.i or 1]
		if not cur or not cur.tut or cur.tut > 7 then
			return false, "The training is already over"
		end
		local i = pro.i or 1
		while chain[i] and chain[i].tut and chain[i].tut <= 7 do
			i += 1
		end
		pro.i = i
		q.progress = 0
		-- 0.1.298: the Castaway's chain is only the training (on Daybreak, with Rowan): skipping it ends the prologue,
		-- and like finishing it (QuestService complete) the main chain goes on after T01 ("Talk to Rowan")
		if not chain[i] and cur.island == "Daybreak" and (q.step or 1) == 1 then
			q.step = 2
		end
		tutOf(p).done = true
		R.PlayerService.MarkDirty(player)
		R.QuestService.Check(player)
		R.QuestService.Push(player, true)
		return true, "Training skipped"
	end, 2)
	Players.PlayerRemoving:Connect(function(player)
		clearYard(player)
		combo[player] = nil
		offered[player] = nil
		last[player] = nil
	end)
end

return TS
