-- RecruitService (v0.25.142, owner): sailors hang around every Tavern Keeper (inside the Daybreak tavern, by the
-- harbor elsewhere). Talk to one ("Talk" prompt -> push OpenPanel Recruit) to see who they are, what they do and what
-- they want; give it (`RecruitCrew` { key }) and they join: p.recruits (saved) + p.crew. They then stand at their
-- post on your ship (ShipService.addRecruits) and help (Config/Recruits Bonus: reload, speed, hull repair, healing).
-- The sailors at a tavern change every Recruits.Rotate seconds. Models are anchored at their spot on the server; the
-- client (Controllers/RecruitLife) walks them around it.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Recruits = require(ReplicatedStorage.Shared.Config.Recruits)
local ShipStats = require(ReplicatedStorage.Shared.Modules.ShipStats)
local ItemDB = require(ReplicatedStorage.Shared.Modules.ItemDB)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local VoxelChar = require(ReplicatedStorage.Shared.Modules.VoxelChar)
local ModelFactory = require(script.Parent.Parent.World.ModelFactory)
local Formulas = require(ReplicatedStorage.Shared.Modules.Formulas)
local Reach = require(ReplicatedStorage.Shared.Modules.Reach)

local RS = {}
local R
local taverns = {} -- { key, cf, folder, list = { [slot] = { c, model, home } } }
local rotation = -1

-- spots around the keeper, in the keeper's space (-Z = the way the keeper faces): outside its 7-stud walk-in ring,
-- v0.25.148 spread so the sailors (and their tags) never bunch up
local SPOTS = { Vector3.new(-9, 0, -6), Vector3.new(9, 0, -6), Vector3.new(-5, 0, -14), Vector3.new(5, 0, -14) }
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude

function RS.Init(registry)
	R = registry
end

local function keyOf(t, slot)
	return t.key .. "#" .. slot .. "#" .. rotation
end

local function public(t, slot, player)
	local e = t.list[slot]
	local c = e.c
	local p = R.DataService.Get(player)
	local have = false
	for _, r in ipairs(p and p.recruits or {}) do
		if r.seed == c.seed then
			have = true
		end
	end
	return {
		key = keyOf(t, slot), seed = c.seed, name = c.name, race = c.race, variant = c.variant, prof = c.prof,
		stars = c.stars, skill = c.skill, trait = c.trait, want = c.want, line = c.line, have = have, model = e.model,
	}
end

local function buildModel(t, slot, c)
	local m = VoxelChar.Preview(Recruits.Look(c), c.race, c.variant, nil, { lite = true })
	m.Name = c.name
	local root = m.PrimaryPart
	root.Name = "HumanoidRootPart"
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p:SetAttribute("NoVoxel", true)
		end
	end
	local home = t.cf * CFrame.new(SPOTS[slot])
	-- v0.25.148 (owner: they floated): stand the feet on the floor under the spot (the keeper's pivot is not the floor)
	local bbCF, bbSize = m:GetBoundingBox()
	local footDrop = root.Position.Y - (bbCF.Position.Y - bbSize.Y / 2) -- root height above the soles
	local ignore = { t.folder }
	for _, n in ipairs(CollectionService:GetTagged("NPC")) do
		table.insert(ignore, n)
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(ignore, pl.Character)
		end
	end
	groundParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(home.Position + Vector3.new(0, 3, 0), Vector3.new(0, -14, 0), groundParams)
	if hit then
		home = CFrame.new(home.Position.X, hit.Position.Y + footDrop, home.Position.Z) * home.Rotation
	end
	m:PivotTo(home * CFrame.Angles(0, math.rad((slot * 77) % 360), 0))
	m:SetAttribute("RecruitKey", keyOf(t, slot))
	m:SetAttribute("Home", home.Position)
	local prof = Recruits.Professions[c.prof]
	local tier = Recruits.Tier(c)
	local bb = ModelFactory.Billboard(root, c.name, prof.icon .. " " .. prof.name .. "  " .. string.rep("*", c.stars), tier.color, 5.2)
	-- sized in studs (shrinks with distance) and only near: fixed-pixel tags piled on top of each other
	bb.Size = UDim2.new(6, 0, 1.6, 0)
	bb.MaxDistance = 45
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Talk"
	prompt.ObjectText = c.name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(player)
		if t.list[slot] and t.list[slot].c == c then
			Net.Push(player, "OpenPanel", { name = "Recruit", args = public(t, slot, player) })
		end
	end)
	CollectionService:AddTag(m, "Recruit")
	m.Parent = t.folder
	return m, home
end

local function refresh()
	local rot = math.floor(os.time() / Recruits.Rotate)
	if rot == rotation then
		return
	end
	rotation = rot
	for _, t in ipairs(taverns) do
		for _, e in pairs(t.list) do
			e.model:Destroy()
		end
		t.list = {}
		for slot = 1, math.min(Recruits.PerTavern, #SPOTS) do
			local c = Recruits.Candidate(Recruits.Seed(t.key, slot, rot))
			local ok, model, home = pcall(buildModel, t, slot, c)
			if ok then
				t.list[slot] = { c = c, model = model, home = home }
			else
				warn("[RecruitService]", model)
			end
		end
	end
end

local function findCandidate(key)
	for _, t in ipairs(taverns) do
		for slot, e in pairs(t.list) do
			if keyOf(t, slot) == key then
				return e, t, slot
			end
		end
	end
end

-- one tick per second: Carpenters patch your ship, Cooks heal everyone aboard it
local function crewTick()
	for _, player in ipairs(Players:GetPlayers()) do
		local p = R.DataService.Get(player)
		if p and p.recruits and #p.recruits > 0 then
			local b = Recruits.Bonus(p.recruits)
			local ship = R.ShipService.GetShipOf(player)
			if ship and not ship.sinking and ship.root then
				if b.repair > 0 and ship.hp and ship.maxHp and ship.hp < ship.maxHp then
					R.ShipService.Patch(ship, ship.maxHp * b.repair)
				end
				if b.heal > 0 then
					for _, other in ipairs(Players:GetPlayers()) do
						local hum = R.PlayerService.Humanoid(other)
						local root = R.PlayerService.Root(other)
						if hum and root and hum.Health > 0 and hum.Health < hum.MaxHealth and not (hum.Parent and hum.Parent:GetAttribute("Downed")) then
							local d = root.Position - ship.root.Position
							if Vector2.new(d.X, d.Z).Magnitude <= (ship.radius or 20) + 4 and math.abs(d.Y) < 25 then
								hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * b.heal)
							end
						end
					end
				end
			end
		end
	end
end

-- ===== Crew that follows you (0.1.47, owner) =====
-- On land your first Crew.Follow recruits walk behind you (formation spots) and fight the monsters that fight you
-- (their blows count as yours: MS.Damage with you as the attacker). Aboard your own ship they are at their posts
-- (ShipService.addRecruits), so the land followers go; swim far out and they wait, then catch up on the next shore.
-- The server only keeps a logical spot: model attribute "At" (+ "Face"); Controllers/RecruitLife walks the models to
-- it on every client (anchored models, never moved here after spawning). 0.1.49: they have HP (vitals, kept per
-- seed while you board / land), monsters they hit may turn on them (foe.crewTaunt, MonsterService.Swing), at 0 HP they
-- lie knocked out (model attr Down) for Crew.DownTime, and they walk round walls (stepTarget: clear line or a path).
local CREW = GameConfig.Crew
local FORM = { Vector3.new(-3.5, 0, 4), Vector3.new(3.5, 0, 4), Vector3.new(-6, 0, 8.5), Vector3.new(6, 0, 8.5) }
local followFolder
local followers = {} -- player -> { [seed] = { model, pos, r, nextHit, bar, path, wi, pathGoal, pathAt } }
-- 0.1.49: HP per sailor survives boarding / landing (followers are rebuilt each time): player -> seed -> state
local vitals = {} -- { hp, max, downUntil, lastFight }

local function crewMax(player, r)
	local lvl = player:GetAttribute("Level") or 1
	return math.floor((CREW.HpBase + lvl * CREW.HpPerLevel) * (1 + (r.stars or 1) * CREW.StarK))
end

local function vitalOf(player, r)
	vitals[player] = vitals[player] or {}
	local v = vitals[player][r.seed]
	local max = crewMax(player, r)
	if not v then
		v = { hp = max, max = max, downUntil = 0, lastFight = 0 }
		vitals[player][r.seed] = v
	elseif v.max ~= max then -- levelled up: keep the same share of HP
		v.hp = math.floor(v.hp * max / math.max(1, v.max))
		v.max = max
	end
	return v
end

local function dropFollowers(player)
	for _, f in pairs(followers[player] or {}) do
		f.model:Destroy()
	end
	followers[player] = nil
end

local function paintHp(f, v)
	if f.bar then
		f.bar.Size = UDim2.fromScale(math.clamp(v.hp / v.max, 0, 1), 1)
		f.bar.BackgroundColor3 = v.hp / v.max < 0.3 and Color3.fromRGB(230, 70, 60) or Color3.fromRGB(90, 220, 110)
	end
	local down = os.clock() < v.downUntil
	f.model:SetAttribute("Down", down or nil)
	if f.prompt then
		f.prompt.Enabled = down
	end
end

local function spawnFollower(player, r, pos)
	local m = VoxelChar.Preview(Recruits.Look(r), r.race, r.variant, nil, { lite = true })
	m.Name = r.name
	m.PrimaryPart.Name = "HumanoidRootPart"
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d:SetAttribute("NoVoxel", true)
		end
	end
	local bbCF, bbSize = m:GetBoundingBox()
	local footDrop = m.PrimaryPart.Position.Y - (bbCF.Position.Y - bbSize.Y / 2)
	m:PivotTo(CFrame.new(pos + Vector3.new(0, footDrop, 0)))
	m:SetAttribute("Owner", player.UserId)
	m:SetAttribute("FootDrop", footDrop)
	m:SetAttribute("At", pos)
	local prof = Recruits.Professions[r.prof]
	local bb = ModelFactory.Billboard(m.PrimaryPart, r.name, prof.icon .. " " .. prof.name, Recruits.Tier(r).color, 5.2)
	bb.Size = UDim2.new(6, 0, 1.6, 0)
	bb.MaxDistance = 45
	-- HP bar under the name tag (0.1.49)
	local back = Instance.new("Frame")
	back.Name = "CrewHp"
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.Position = UDim2.new(0.5, 0, 1, 2)
	back.Size = UDim2.new(0.7, 0, 0, 6)
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
	back.BorderSizePixel = 0
	back.Parent = bb
	local bar = Instance.new("Frame")
	bar.BorderSizePixel = 0
	bar.Size = UDim2.fromScale(1, 1)
	bar.Parent = back
	m.Parent = followFolder
	CollectionService:AddTag(m, "CrewFollower")
	local f = { model = m, pos = pos, r = r, nextHit = 0, bar = bar }
	-- 0.1.50: a knocked-out sailor can be helped up by the captain or a party member (hold E)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CrewRevivePrompt"
	prompt.ActionText = "Help up"
	prompt.ObjectText = r.name
	prompt.HoldDuration = CREW.ReviveHold
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = m.PrimaryPart
	f.prompt = prompt
	prompt.Triggered:Connect(function(helper)
		RS.ReviveCrew(helper, player, r.seed)
	end)
	paintHp(f, vitalOf(player, r))
	return f
end

local function groundUnder(pos, ignore)
	groundParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -16, 0), groundParams)
	if hit and hit.Material ~= Enum.Material.Water and hit.Position.Y > (GameConfig.SeaLevel or 0) + 0.5 then
		return hit.Position
	end
	return nil
end

-- ===== walking round walls (0.1.49) =====
-- Followers are a logical point; a straight line through a house looked like ghosts. Clear line (a ray at chest
-- height against scenery only) = walk straight; else a PathfindingService path (computed off the loop), followed
-- waypoint by waypoint, re-planned every CREW.Repath s or when the goal moved.
local PathfindingService = game:GetService("PathfindingService")
local sceneParams = RaycastParams.new()
sceneParams.FilterType = Enum.RaycastFilterType.Include
local function scene()
	local list = {}
	for _, name in ipairs({ "World", "Handmade", "VoxelTerrainTest" }) do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	sceneParams.FilterDescendantsInstances = list
	return sceneParams
end

local function clearLine(a, b)
	local up = Vector3.new(0, 2.5, 0)
	local d = (b + up) - (a + up)
	if d.Magnitude < 0.5 then
		return true
	end
	return workspace:Raycast(a + up, d, scene()) == nil
end

local function planPath(f, goal, now)
	if f.planning or (f.pathAt and now - f.pathAt < CREW.Repath and f.pathGoal and (f.pathGoal - goal).Magnitude < 6) then
		return
	end
	f.planning, f.pathAt, f.pathGoal = true, now, goal
	task.spawn(function()
		local path = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, Costs = { Water = math.huge } })
		local ok = pcall(function()
			path:ComputeAsync(f.pos + Vector3.new(0, 2, 0), goal + Vector3.new(0, 2, 0))
		end)
		f.planning = false
		if ok and path.Status == Enum.PathStatus.Success then
			local wps = {}
			for _, w in ipairs(path:GetWaypoints()) do
				table.insert(wps, w.Position)
			end
			f.path, f.wi = wps, 2
		else
			f.path = nil -- no way round: straight (and the Leash catch-up) as before
		end
	end)
end

-- where to walk this tick: the goal itself when nothing is in the way, else the next path waypoint
local function stepTarget(f, goal, now)
	if clearLine(f.pos, goal) then
		f.path = nil
		return goal
	end
	planPath(f, goal, now)
	local wps = f.path
	if wps then
		while wps[f.wi] and Vector3.new(wps[f.wi].X - f.pos.X, 0, wps[f.wi].Z - f.pos.Z).Magnitude < 1.5 do
			f.wi += 1
		end
		if wps[f.wi] then
			return wps[f.wi]
		end
		f.path = nil
	end
	return goal
end

-- the monster this sailor should hit: nearest one fighting its captain, close to the captain
local function crewFoe(player, from, center)
	local best, bestD = nil, math.huge
	for _, mob in ipairs(R.MonsterService.InRadius(center, CREW.FightRadius)) do
		if mob.target == player and mob.root and not mob.dead then
			local d = (mob.root.Position - from).Magnitude
			if d < bestD then
				best, bestD = mob, d
			end
		end
	end
	return best
end

-- a monster this sailor taunted swings at the sailor instead of the captain (uses up the monster's own swing)
local function hurtCrew(player, f, v, dmg)
	if os.clock() < v.downUntil then
		return
	end
	v.hp = math.max(0, v.hp - dmg)
	v.lastFight = os.clock()
	Net.FX("CrewHurt", { model = f.model, amount = dmg }, f.pos, 150)
	if v.hp <= 0 then
		v.downUntil = os.clock() + CREW.DownTime
		f.path = nil
		f.model:PivotTo(CFrame.new(f.pos + Vector3.new(0, f.model:GetAttribute("FootDrop") or 0, 0)))
		R.PlayerService.Notify(player, f.r.name .. " is knocked out! Help them up (hold E) or wait " .. CREW.DownTime .. " s", "bad")
	end
	paintHp(f, v)
end

-- ===== 0.1.50: help up, heal, PvP, ship posts =====
local function sameSide(a, b)
	return a == b or R.PartyService.Same(a, b)
end

-- 0.1.72: the player who last attacked this captain or their sailors (PvP), fought back for Crew.GrudgeTime s
local grudge = setmetatable({}, { __mode = "k" }) -- owner -> { pl, untilT }
function RS.Provoke(owner, attacker)
	if owner ~= attacker and followers[owner] then
		grudge[owner] = { pl = attacker, untilT = os.clock() + CREW.GrudgeTime }
	end
end

-- the grudge player this captain's sailors go for: still in range of the captain and still fair game
local function crewEnemy(owner, center)
	local g = grudge[owner]
	if not g or os.clock() > g.untilT or not g.pl.Parent or not R.PvPService.CanFight(owner, g.pl) then
		grudge[owner] = nil
		return nil
	end
	local hum, root = R.PlayerService.Humanoid(g.pl), R.PlayerService.Root(g.pl)
	if not (hum and root and hum.Health > 0) or (root.Position - center).Magnitude > CREW.FightRadius then
		return nil
	end
	return g.pl, root
end

-- helper holds the prompt on owner's knocked-out sailor
function RS.ReviveCrew(helper, owner, seed)
	local f = followers[owner] and followers[owner][seed]
	local v = vitals[owner] and vitals[owner][seed]
	local hr = R.PlayerService.Root(helper)
	local hh = R.PlayerService.Humanoid(helper)
	if not (f and v and hr and hh) or hh.Health <= 0 or R.KnockdownService.IsDowned(helper) then
		return false
	end
	if os.clock() >= v.downUntil or not sameSide(helper, owner) then
		return false
	end
	if (hr.Position - f.pos).Magnitude > 14 then
		return false
	end
	local hd = R.PlayerService.Derived(helper)
	v.downUntil = 0
	v.hp = math.floor(v.max * math.min(1, CREW.ReviveHp + (hd and hd.reviveHp or 0)))
	v.lastFight = os.clock()
	paintHp(f, v)
	Net.FX("Miss", { pos = f.pos + Vector3.new(0, 4, 0), text = "BACK UP!" }, f.pos, 200)
	R.MasteryService.Add(helper, "Doctor", CREW.ReviveXP)
	if helper ~= owner then
		R.PlayerService.Notify(owner, helper.DisplayName .. " helped " .. f.r.name .. " back up", "good")
	end
	return true
end

-- heal the standing sailors of `healer` and their party within `radius` of `pos` by `frac` of max HP;
-- one = only the most hurt one (a Bandage). Returns how many were healed.
function RS.HealCrew(healer, pos, radius, frac, one)
	local list = {}
	for _, m in ipairs(R.PartyService.Members(healer)) do
		for _, f in pairs(followers[m] or {}) do
			local v = vitals[m] and vitals[m][f.r.seed]
			if v and os.clock() >= v.downUntil and v.hp < v.max - 0.5 and (f.pos - pos).Magnitude <= radius then
				table.insert(list, { f = f, v = v })
			end
		end
	end
	if one and #list > 1 then
		table.sort(list, function(a, b)
			return a.v.hp / a.v.max < b.v.hp / b.v.max
		end)
		list = { list[1] }
	end
	for _, e in ipairs(list) do
		local add = math.floor(e.v.max * frac)
		e.v.hp = math.min(e.v.max, e.v.hp + add)
		paintHp(e.f, e.v)
		Net.FX("Heal", { pos = e.f.pos + Vector3.new(0, 4, 0), amount = add }, e.f.pos, 200)
	end
	if #list > 0 then
		R.MasteryService.Add(healer, "Doctor", CREW.HealXP * #list)
	end
	return #list
end

-- open-world PvP (0.1.50): a swing that hits nobody else can still hit another captain's sailors in front of you
function RS.HitInArc(attacker, from, dir, range, atk)
	local hits = 0
	for owner, mine in pairs(followers) do
		if owner ~= attacker and owner.Parent and R.PvPService.CanFight(attacker, owner) then
			for _, f in pairs(mine) do
				local v = vitals[owner] and vitals[owner][f.r.seed]
				local to = f.pos - from
				local flat = Vector3.new(to.X, 0, to.Z)
				if v and os.clock() >= v.downUntil and flat.Magnitude <= range + 1.5 and math.abs(to.Y) < 6
					and (flat.Magnitude < 1 or flat.Unit:Dot(dir) > 0.35) then
					hits += 1
					RS.Provoke(owner, attacker)
					local lvl = owner:GetAttribute("Level") or 1
					local dmg = Formulas.Damage(atk, CREW.DefBase + lvl * CREW.DefPerLevel, 1, 5)
					task.delay(0.2, function()
						if f.model.Parent then
							hurtCrew(owner, f, v, dmg)
							Net.FX("Damage", { pos = f.pos + Vector3.new(0, 4, 0), amount = dmg, src = attacker.UserId }, f.pos, 200)
						end
					end)
				end
			end
		end
	end
	return hits
end

-- the sailors standing at ship posts: knocked-out ones stay below deck until they are back up
function RS.Standing(player, list)
	local out = {}
	for _, r in ipairs(list or {}) do
		local v = vitals[player] and vitals[player][r.seed]
		if not (v and os.clock() < v.downUntil) then
			table.insert(out, r)
		end
	end
	return out
end

local function mobStrikes(player, f, v, foe, now)
	if foe.crewTaunt ~= f or foe.dead or not foe.root then
		return
	end
	if now - (foe.lastAttack or 0) < foe.def.attackSpeed or Reach.Gap(f.pos, foe.model) > (foe.def.attackRange or 5) + 1.5 then
		return
	end
	foe.lastAttack = now
	local lvl = player:GetAttribute("Level") or 1
	local def = CREW.DefBase + lvl * CREW.DefPerLevel
	R.MonsterService.Swing(foe, f.pos, function()
		if f.model.Parent and Reach.Gap(f.pos, foe.model) <= (foe.def.attackRange or 5) + 4 then
			hurtCrew(player, f, v, (Formulas.Damage(foe.def.atk, def, 1, 0)))
		end
	end)
end

local function followTick(dt)
	local ignore = { followFolder }
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(ignore, pl.Character)
		end
	end
	local mons = workspace:FindFirstChild("Monsters")
	if mons then
		table.insert(ignore, mons)
	end
	for player in pairs(followers) do
		if not player.Parent then
			dropFollowers(player)
		end
	end
	for player in pairs(vitals) do
		if not player.Parent then
			vitals[player] = nil
		end
	end
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local p = R.DataService.Get(player)
		local root = R.PlayerService.Root(player)
		local hum = R.PlayerService.Humanoid(player)
		local ship = R.ShipService.GetShipOf(player)
		local list = p and p.recruits or {}
		-- healing goes on wherever the sailor is (aboard too)
		for _, r in ipairs(list) do
			local v = vitalOf(player, r)
			if now >= v.downUntil and v.downUntil > 0 then
				v.downUntil = 0
				v.hp = math.max(v.hp, math.floor(v.max * 0.5))
			elseif now >= v.downUntil and now - v.lastFight > CREW.CalmAfter and v.hp < v.max then
				v.hp = math.min(v.max, v.hp + v.max * CREW.Regen * dt)
			end
		end
		local onLand = root and hum and hum.Health > 0 and not (ship and R.ShipService.IsAboard(player, ship))
		if not onLand or #list == 0 then
			dropFollowers(player)
		else
			local mine = followers[player] or {}
			followers[player] = mine
			local keep = {}
			for i = 1, math.min(#list, CREW.Follow) do
				local r = list[i]
				keep[r.seed] = true
				local f = mine[r.seed]
				local v = vitalOf(player, r)
				local down = now < v.downUntil
				local spotWant = (root.CFrame * CFrame.new(FORM[i])).Position
				local foe = not down and crewFoe(player, f and f.pos or spotWant, root.Position) or nil
				local enemy, enemyRoot -- 0.1.72: no monster on the captain -> the player who attacked them (PvP)
				if not foe and not down then
					enemy, enemyRoot = crewEnemy(player, root.Position)
				end
				local goal = foe and foe.root.Position or enemyRoot and enemyRoot.Position or spotWant
				if not f then
					local at = groundUnder(spotWant, ignore)
					if at then
						mine[r.seed] = spawnFollower(player, r, at)
					end
				else
					local d0 = goal - f.pos
					if Vector3.new(d0.X, 0, d0.Z).Magnitude > CREW.Leash then
						local g = groundUnder(goal, ignore)
						if g then
							f.pos, f.path = g, nil -- left far behind (fast travel, a cliff jump): catch up at once
						end
					elseif not down then
						local to = stepTarget(f, goal, now)
						local d = to - f.pos
						local flat = Vector3.new(d.X, 0, d.Z)
						local stop = ((foe or enemy) and to == goal) and CREW.Reach or (to == goal and 0.5 or 0)
						local move = math.max(0, flat.Magnitude - stop)
						local speed = CREW.Speed * (d0.Magnitude > 20 and 1.6 or 1)
						if move > 0 then
							local nextPos = f.pos + flat.Unit * math.min(move, speed * dt)
							local g = groundUnder(nextPos, ignore)
							if g then
								f.pos = g
							end
						end
					end
					f.model:SetAttribute("At", f.pos)
					if foe then
						v.lastFight = now
						f.model:SetAttribute("Face", foe.root.Position)
						mobStrikes(player, f, v, foe, now)
						if now >= f.nextHit and Reach.Gap(f.pos, foe.model) <= CREW.Reach + 1 then
							f.nextHit = now + CREW.AttackEvery
							local lvl = player:GetAttribute("Level") or 1
							local atk = (CREW.AtkBase + lvl * CREW.AtkPerLevel) * (1 + (r.stars or 1) * CREW.StarK) * ((r.skill or 100) / 100)
							Net.FX("CrewSwing", { model = f.model }, f.pos, 150)
							if math.random() < CREW.Taunt then
								foe.crewTaunt = f -- this one turns on the sailor for a while
							end
							task.delay(0.25, function()
								if not foe.dead then
									R.MonsterService.Damage(foe, (Formulas.Damage(atk, foe.def.def or 0, 1, 5)), player, false)
								end
							end)
						end
					elseif enemy then
						v.lastFight = now
						f.model:SetAttribute("Face", enemyRoot.Position)
						local gap = enemyRoot.Position - f.pos
						if now >= f.nextHit and Vector3.new(gap.X, 0, gap.Z).Magnitude <= CREW.Reach + 1.5 and math.abs(gap.Y) < 6 then
							f.nextHit = now + CREW.AttackEvery
							local lvl = player:GetAttribute("Level") or 1
							local atk = (CREW.AtkBase + lvl * CREW.AtkPerLevel) * (1 + (r.stars or 1) * CREW.StarK) * ((r.skill or 100) / 100)
							Net.FX("CrewSwing", { model = f.model }, f.pos, 150)
							task.delay(0.25, function()
								local td = R.PlayerService.Derived(enemy)
								if not (td and f.model.Parent and R.PvPService.CanFight(player, enemy)) then
									return
								end
								local dmg = Formulas.Damage(atk, td.def or 0, CREW.PvPMult, 5)
								local guarded = R.GuardService.Check(enemy, f.pos, dmg) -- block / dodge / parry like any blow
								if guarded and guarded > 0 then
									R.CombatService.DamagePlayer(enemy, guarded, { killer = player })
								end
							end)
						end
					else
						f.model:SetAttribute("Face", nil)
					end
					paintHp(f, v)
				end
			end
			for seed, f in pairs(mine) do
				if not keep[seed] then
					f.model:Destroy()
					mine[seed] = nil
				end
			end
		end
	end
end

function RS.Start()
	followFolder = Instance.new("Folder")
	followFolder.Name = "CrewFollowers"
	followFolder.Parent = workspace
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.2)
			local now = os.clock()
			local ok, err = pcall(followTick, math.min(now - last, 0.5))
			last = now
			if not ok then
				warn("[RecruitService] follow:", err)
			end
		end
	end)
	local folder = Instance.new("Folder")
	folder.Name = "Recruits"
	folder.Parent = workspace
	for _, m in ipairs(CollectionService:GetTagged("NPC")) do
		if m:GetAttribute("Role") == "Tavern" and m.PrimaryPart then
			local cf = m:GetPivot()
			-- stable key from the island + rounded spot (the same keeper keeps the same sailors pattern per rotation)
			local key = tostring(m:GetAttribute("Island")) .. "@" .. math.floor(cf.Position.X) .. "," .. math.floor(cf.Position.Z)
			table.insert(taverns, { key = key, cf = cf, folder = folder, list = {} })
		end
	end
	refresh()
	task.spawn(function()
		while true do
			task.wait(1)
			pcall(refresh)
			pcall(crewTick)
		end
	end)

	Net.Handle("RecruitCrew", function(player, data)
		local p = R.DataService.Get(player)
		if type(data) ~= "table" or type(data.key) ~= "string" then
			return false
		end
		local e = findCandidate(data.key)
		if not e then
			return false, "They already left the tavern"
		end
		local root = R.PlayerService.Root(player)
		if not root or (root.Position - e.home.Position).Magnitude > Recruits.TalkRange then
			return false, "Walk over and talk to them"
		end
		local c = e.c
		p.recruits = p.recruits or {}
		for _, r in ipairs(p.recruits) do
			if r.seed == c.seed then
				return false, c.name .. " already sails with you"
			end
		end
		local design = p.ships[p.activeShip] or p.ships[1]
		local st = ShipStats.Compute(design, p.crew)
		if p.crew + 1 > st.crewCap then
			return false, "No bunk for them (max " .. st.crewCap .. "). Build more Crew Cabins or dismiss someone."
		end
		local w = c.want
		if w.kind == "coin" then
			if not R.PlayerService.AddBeli(player, -w.amount) then
				return false, c.name .. " wants 🪙" .. w.amount
			end
		else
			local def = ItemDB.Get(w.id)
			if not R.InventoryService.RemoveItem(player, w.id, w.qty) then
				return false, c.name .. " wants " .. w.qty .. "x " .. (def and def.name or w.id)
			end
		end
		table.insert(p.recruits, Recruits.Record(c))
		p.crew += 1
		player:SetAttribute("Crew", p.crew)
		R.PlayerService.MarkDirty(player)
		return true, c.name .. " joined your crew!"
	end, 0.5)

	Net.Handle("DismissRecruit", function(player, data)
		local p = R.DataService.Get(player)
		local seed = type(data) == "table" and tonumber(data.seed)
		-- an old unnamed deckhand (saves from before recruiting) frees a bunk too
		if type(data) == "table" and data.deckhand == true and p.crew > #(p.recruits or {}) then
			p.crew -= 1
			player:SetAttribute("Crew", p.crew)
			R.PlayerService.MarkDirty(player)
			return true, "A deckhand left your crew"
		end
		for i, r in ipairs(p.recruits or {}) do
			if r.seed == seed then
				table.remove(p.recruits, i)
				p.crew = math.max(0, p.crew - 1)
				player:SetAttribute("Crew", p.crew)
				R.PlayerService.MarkDirty(player)
				return true, r.name .. " left your crew"
			end
		end
		return false
	end, 0.5)

	-- v0.25.148 (owner: players trade crew): a recruit leaves the crew as a Crew Contract item (entry.recruit), which
	-- moves like any gear (stalls, Gem stalls with the usual trade lock); signing it puts them in the signer's crew
	Net.Handle("MakeContract", function(player, data)
		local p = R.DataService.Get(player)
		local seed = type(data) == "table" and tonumber(data.seed)
		for i, r in ipairs(p.recruits or {}) do
			if r.seed == seed then
				if #p.inventory >= GameConfig.InventorySlots then
					return false, "Your bag is full"
				end
				if not R.InventoryService.AddItem(player, "CrewContract", 1) then
					return false, "Your bag is full"
				end
				p.inventory[#p.inventory].recruit = table.clone(r)
				table.remove(p.recruits, i)
				p.crew = math.max(0, p.crew - 1)
				player:SetAttribute("Crew", p.crew)
				R.PlayerService.MarkDirty(player)
				return true, r.name .. "'s contract is in your bag"
			end
		end
		return false
	end, 0.5)

	Net.Handle("SignContract", function(player, data)
		local p = R.DataService.Get(player)
		local entry = type(data) == "table" and Formulas.FindItem(p, data.uid)
		local r = entry and entry.id == "CrewContract" and entry.recruit
		if not Recruits.ValidRecord(r) then
			return false, "That contract is blank"
		end
		p.recruits = p.recruits or {}
		for _, o in ipairs(p.recruits) do
			if o.seed == r.seed then
				return false, r.name .. " already sails with you"
			end
		end
		local design = p.ships[p.activeShip] or p.ships[1]
		local st = ShipStats.Compute(design, p.crew)
		if p.crew + 1 > st.crewCap then
			return false, "No bunk for them (max " .. st.crewCap .. "). Build more Crew Cabins or dismiss someone."
		end
		for idx, e in ipairs(p.inventory) do
			if e == entry then
				table.remove(p.inventory, idx)
				break
			end
		end
		table.insert(p.recruits, Recruits.Record(r))
		p.crew += 1
		player:SetAttribute("Crew", p.crew)
		R.PlayerService.MarkDirty(player)
		return true, r.name .. " joined your crew!"
	end, 0.5)
end

return RS
