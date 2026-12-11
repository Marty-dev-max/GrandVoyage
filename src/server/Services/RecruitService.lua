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
local SN = require(ReplicatedStorage.Shared.Config.StoryNames) -- 0.1.368 source-story display names
local ShipStats = require(ReplicatedStorage.Shared.Modules.ShipStats)
local ItemDB = require(ReplicatedStorage.Shared.Modules.ItemDB)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local VoxelChar = require(ReplicatedStorage.Shared.Modules.VoxelChar)
local ModelFactory = require(script.Parent.Parent.World.ModelFactory)
local CrewBody = require(script.Parent.CrewBody) -- 0.1.431: followers are real R15 rigs that fight like players
local Formulas = require(ReplicatedStorage.Shared.Modules.Formulas)
local Reach = require(ReplicatedStorage.Shared.Modules.Reach)
local Islands = require(ReplicatedStorage.Shared.Config.Islands)
local Charts = require(ReplicatedStorage.Shared.Modules.Charts)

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
	CrewBody.R = registry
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
	ModelFactory.PlateOver(bb, m, 0.4) -- 0.1.266: over the head, not across it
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

-- one tick per second: Carpenters patch your ship, Cooks heal everyone aboard it (CR1: only the sailors aboard work)
local function crewTick()
	for _, player in ipairs(Players:GetPlayers()) do
		local p = R.DataService.Get(player)
		if p and p.recruits and #p.recruits > 0 then
			local ship = R.ShipService.GetShipOf(player)
			local b = Recruits.Bonus(ship and ship.recruitsAboard or {}) -- CR1: Guard Ship + followers who boarded
			pcall(RS.LoyaltyClock, player, p, ship) -- N6: Voyage / Idle deeds, grumbles
			if ship and not ship.sinking and ship.root then
				-- Ships v3 N3: a Carpenter works the leaks first (one every ShipDamage.Leak.CarpenterEvery s), then the hull
				local busy = b.repair > 0 and R.ShipService.CarpenterTick(ship)
				if b.repair > 0 and not busy and ship.hp and ship.maxHp and ship.hp < ship.maxHp then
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
-- On land your followers walk behind you (formation spots) and fight the monsters that fight you
-- (their blows count as yours: MS.Damage with you as the attacker). Aboard your own ship they are at their posts
-- (ShipService.addRecruits), so the land followers go; swim far out and they wait, then catch up on the next shore.
-- The server only keeps a logical spot: model attribute "At" (+ "Face"); Controllers/RecruitLife walks the models to
-- it on every client (anchored models, never moved here after spawning). 0.1.49: they have HP (vitals, kept per
-- seed while you board / land), monsters they hit may turn on them (foe.crewTaunt, MonsterService.Swing), at 0 HP they
-- lie knocked out (model attr Down) for Crew.DownTime, and they walk round walls (stepTarget: clear line or a path).
-- CR1 crew orders (0.1.144, owner, docs/Plan-CrewOrders.md): every sailor has an ORDER (p.recruits[i].order)
--   follow = walks with you (max Crew.Follow, the player picks who), guard = stays on your ship (deck defence,
--   Gunners man the guns while you are ashore), hold = stands at a spot (holdAt) and fights there, rest = at the
--   tavern (nowhere in the world, heals fast, no ship bonus)
-- and a STANCE (.stance): aggressive (also what the captain hits + hostile monsters near), defensive (default = the
-- old rule: only what attacks the captain or the sailor), passive (never attacks; a hurt one falls back to you).
-- Old saves: the first Crew.Follow recruits follow, the rest guard (= the old behaviour). Quick commands
-- (CrewCommand): attack (focus), fallback, hold, standdown, helpup.
local CREW = GameConfig.Crew
local FORM = {
	Vector3.new(-3.5, 0, 4), Vector3.new(3.5, 0, 4), Vector3.new(-6, 0, 8.5), Vector3.new(6, 0, 8.5),
	Vector3.new(-9, 0, 4), Vector3.new(9, 0, 4), Vector3.new(-3, 0, 12), Vector3.new(3, 0, 12),
	Vector3.new(-9, 0, 12), Vector3.new(9, 0, 12),
}
local ORDERS = { follow = true, guard = true, hold = true, rest = true, errand = true } -- errand: CR3 (CrewErrand only)
local STANCES = { aggressive = true, defensive = true, passive = true }
local followFolder
local followers = {} -- player -> { [seed] = { model, pos, r, kind, nextHit, bar, path, wi, pathGoal, pathAt } } (land: follow + hold)
local deck = {} -- player -> { [seed] = { model = ship figure, pos, r, nextHit, guard = true } } (aboard their ship)
-- 0.1.49: HP per sailor survives boarding / landing (followers are rebuilt each time): player -> seed -> state
local vitals = {} -- { hp, max, downUntil, lastFight, hurtAt }
local weak = { __mode = "k" }
local focus = setmetatable({}, weak) -- player -> { mob, untilT } (CrewCommand attack)
local fallUntil = setmetatable({}, weak) -- player -> os.clock() (CrewCommand fallback)
local calmUntil = setmetatable({}, weak) -- player -> os.clock() (CrewCommand standdown = everyone passive)
local helpUntil = setmetatable({}, weak) -- player -> os.clock() (CrewCommand helpup)
-- N7: player -> a mutiny in progress { phase = "warn" | "fight", ship, list, seeds, mobs, subdued, endsAt, tried }
local mutiny = setmetatable({}, weak)
-- CR2: player -> the boarding party across { enemy = NPC ship, units = { [seed] = boarder } }
local boarding = setmetatable({}, weak)

-- fills in order / stance for old saves and new hires; keeps the follow cap. Returns true when it changed anything.
local function normalize(p)
	local list = p and p.recruits
	if type(list) ~= "table" then
		return false
	end
	local changed, n = false, 0
	local single = {}
	for _, r in ipairs(list) do
		if r.order == "hold" and not (type(r.holdAt) == "table" and type(r.holdAt[1]) == "number") then
			r.order = nil
		end
		-- CR3: an errand needs its record (kind, minutes, end time)
		if r.order == "errand" and not (type(r.errand) == "table" and Recruits.Errands[r.errand.kind] and type(r.errand.endsAt) == "number") then
			r.order, r.errand = nil, nil
			changed = true
		end
		-- CR2: ship post ("auto" = by job); Helmsman and Lookout take one sailor each
		if not Recruits.Posts[r.post] or (Recruits.Posts[r.post].one and single[r.post]) then
			r.post = "auto"
			changed = true
		end
		if Recruits.Posts[r.post].one then
			single[r.post] = true
		end
		if r.order == "follow" then
			n += 1
			if n > CREW.Follow then
				r.order = "guard"
				changed = true
			end
		end
	end
	for _, r in ipairs(list) do
		if not ORDERS[r.order] then
			r.order = n < CREW.Follow and "follow" or "guard"
			n += r.order == "follow" and 1 or 0
			changed = true
		end
		if not STANCES[r.stance] then
			r.stance = "defensive"
			changed = true
		end
		if type(r.loyalty) ~= "number" then -- N6: old saves start at the new-hire value
			r.loyalty = Recruits.LoyaltyOf(r)
			changed = true
		end
	end
	return changed
end

local function holdPos(r)
	local h = r.holdAt
	return type(h) == "table" and type(h[1]) == "number" and Vector3.new(h[1], h[2] or 0, h[3] or 0) or nil
end

local function crewMax(player, r)
	local lvl = player:GetAttribute("Level") or 1
	return math.floor((CREW.HpBase + lvl * CREW.HpPerLevel) * (1 + (r.stars or 1) * CREW.StarK))
end

local function vitalOf(player, r)
	vitals[player] = vitals[player] or {}
	local v = vitals[player][r.seed]
	local max = crewMax(player, r)
	if not v then
		v = { hp = max, max = max, downUntil = 0, lastFight = 0, hurtAt = 0 }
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
		f.bar.BackgroundColor3 = Color3.fromRGB(64, 150, 240) -- 0.1.360 (owner): crew = blue (was green, red when low)
	end
	local down = os.clock() < v.downUntil
	f.model:SetAttribute("Down", down or nil)
	if f.prompt then
		f.prompt.Enabled = down
	end
end

-- HP bar (0.1.49). 0.1.431 (owner: "only the name and job show"): it hung under the name tag, outside the tag's own
-- box, so it never drew. Now its own billboard in the gap between the head and the name tag, fixed pixels like the
-- monster bars, seen from further away than the name (110 studs). Followers and ship deck figures both get one.
-- Returns the fill frame (paintHp sizes it).
function RS.CrewBar(m)
	local old = m:FindFirstChild("CrewBar")
	if old then
		old:Destroy()
	end
	local hb = Instance.new("BillboardGui")
	hb.Name = "CrewBar"
	hb.Adornee = m.PrimaryPart
	hb.Size = UDim2.fromOffset(92, 9)
	hb.MaxDistance = 110
	hb.LightInfluence = 0
	local cfTop, sizeTop = m:GetBoundingBox()
	hb.StudsOffsetWorldSpace = Vector3.new(0, cfTop.Position.Y + sizeTop.Y / 2 - m.PrimaryPart.Position.Y + 0.4, 0)
	hb.Parent = m
	local back = Instance.new("Frame")
	back.Name = "CrewHp"
	back.AnchorPoint = Vector2.new(0.5, 0.5)
	back.Position = UDim2.fromScale(0.5, 0.5)
	back.Size = UDim2.new(1, -4, 1, -3)
	back.BackgroundColor3 = Color3.fromRGB(12, 24, 44) -- 0.1.360 (owner): crew bars are blue, square (client adds the gloss)
	back.BorderSizePixel = 0
	back.Parent = hb
	local bar = Instance.new("Frame")
	bar.Name = "Fill"
	bar.BackgroundColor3 = Color3.fromRGB(64, 150, 240)
	bar.BorderSizePixel = 0
	bar.Size = UDim2.fromScale(1, 1)
	bar.Parent = back
	return bar
end

local function spawnFollower(player, r, pos)
	-- 0.1.431 (owner: "fight like a player"): a real R15 rig (Services/CrewBody); the old block preview if that fails
	local okRig, m = pcall(CrewBody.Build, r)
	if not okRig or not m then
		warn("[RecruitService] crew rig failed, block preview used: " .. tostring(m))
		m = VoxelChar.Preview(Recruits.Look(r), r.race, r.variant, nil, { lite = true })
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
	end
	m.Name = r.name
	local bbCF, bbSize = m:GetBoundingBox()
	local footDrop = m.PrimaryPart.Position.Y - (bbCF.Position.Y - bbSize.Y / 2)
	m:PivotTo(CFrame.new(pos + Vector3.new(0, footDrop, 0)))
	m:SetAttribute("Owner", player.UserId)
	m:SetAttribute("CrewSeed", r.seed)
	m:SetAttribute("FootDrop", footDrop)
	m:SetAttribute("At", pos)
	local prof = Recruits.Professions[r.prof]
	local bb = ModelFactory.Billboard(m.PrimaryPart, r.name, prof.icon .. " " .. prof.name, Recruits.Tier(r).color, 5.2)
	bb.Size = UDim2.new(6, 0, 1.6, 0)
	bb.MaxDistance = 45
	ModelFactory.PlateOver(bb, m, 0.75) -- 0.1.266: over the head, not across it
	local bar = RS.CrewBar(m) -- HP bar over the head (0.1.49; its own billboard since 0.1.431)
	m.Parent = followFolder
	CollectionService:AddTag(m, "CrewFollower")
	local f = { model = m, pos = pos, r = r, nextHit = 0, bar = bar }
	if m:GetAttribute("CrewRig") then
		local okSet, why = pcall(CrewBody.Setup, f) -- loops, profession weapon, its clips
		if not okSet then
			warn("[RecruitService] crew body setup: " .. tostring(why))
		end
	end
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

local function groundUnder(pos, ignore, up, depth)
	groundParams.FilterDescendantsInstances = ignore
	up = up or 6
	local hit = workspace:Raycast(pos + Vector3.new(0, up, 0), Vector3.new(0, -(up + (depth or 10)), 0), groundParams)
	if hit and hit.Material ~= Enum.Material.Water and hit.Position.Y > (GameConfig.SeaLevel or 0) + 0.5 then
		return hit.Position
	end
	return nil
end

-- 0.1.192 (owner: crew never warp after you; they climb what they can and wait below what they cannot): one walking
-- step from `from` to `to`. A wall taller than CREW.Climb in the way stops them; a ledge up to Climb they climb,
-- a drop down to DropMax they jump off; water / nothing under them = no step. Returns the ground point or nil.
local function lowestY(part)
	local cf, sz = part.CFrame, part.Size
	return cf.Position.Y - 0.5 * (math.abs(cf.XVector.Y) * sz.X + math.abs(cf.YVector.Y) * sz.Y + math.abs(cf.ZVector.Y) * sz.Z)
end

-- 0.1.202: the ground under a sailor's FEET (a sphere of CREW.Foot studs), not under one point: the planner's path up
-- a staircase runs along the very edge of the steps, where one ray missed the step and dropped them to the ground
-- beside it (then up, then down again, for ever). Only the height is taken from the hit.
local function footGround(pos, ignore, up, depth)
	groundParams.FilterDescendantsInstances = ignore
	local r = CREW.Foot or 0.8
	local hit = workspace:Spherecast(pos + Vector3.new(0, up + r, 0), r, Vector3.new(0, -(up + depth), 0), groundParams)
	if hit and hit.Material ~= Enum.Material.Water and hit.Position.Y > (GameConfig.SeaLevel or 0) + 0.5 then
		return Vector3.new(pos.X, hit.Position.Y, pos.Z)
	end
	return groundUnder(pos, ignore, up, depth)
end

local function stepGround(from, to, ignore, climb)
	climb = climb or CREW.Climb -- 0.1.202: JumpClimb on a path waypoint the planner marked as a jump
	groundParams.FilterDescendantsInstances = ignore
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	if d.Magnitude > 0.01 then
		-- a probe just over climbing height: a wall stops them, a canopy / lintel they walk under does not
		local hit = workspace:Raycast(from + Vector3.new(0, climb + 0.4, 0), d.Unit * (d.Magnitude + 1.2), groundParams)
		if hit and (hit.Instance:IsA("Terrain") or lowestY(hit.Instance) < from.Y + climb) then
			return nil
		end
	end
	local g = footGround(to, ignore, climb + 0.4, CREW.DropMax)
	if g and g.Y - from.Y <= climb then
		return g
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
			local wps, jumps = {}, {}
			for _, w in ipairs(path:GetWaypoints()) do
				table.insert(wps, w.Position)
				if w.Action == Enum.PathWaypointAction.Jump then
					jumps[#wps] = true
				end
			end
			f.path, f.pathJump, f.wi = wps, jumps, 2
		else
			f.path = nil -- no way round: straight (and the Leash catch-up) as before
		end
	end)
end

-- where to walk this tick: the goal itself when nothing is in the way, else the next path waypoint.
-- Second value (0.1.202): true when the planner jumps up to that waypoint. PathfindingService plans jumps of about
-- 7 studs; with only Climb 5 the sailors stood for ever beside a staircase, where the path hops onto its side.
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
			local j = f.pathJump
			return wps[f.wi], j ~= nil and (j[f.wi] or j[f.wi - 1]) == true
		end
		f.path = nil
	end
	return goal
end

-- the monster this sailor should hit (CR1: by stance), nearest first, within `radius` of `center`:
--  * the captain's focus target (CrewCommand attack), for every stance
--  * defensive / aggressive: monsters fighting the captain, or the one that turned on this sailor
--  * aggressive also: monsters the captain has hit, and hostile (aggro) monsters
--  * hold = true (Hold Here): hostile monsters coming into the radius count for defensive sailors too
local function crewFoe(player, f, from, center, radius, stance, hold)
	local fc = focus[player]
	if fc and os.clock() < fc.untilT and fc.mob and not fc.mob.dead and fc.mob.root and Reach.Gap(center, fc.mob.model) <= radius * 1.6 then
		return fc.mob
	end
	if stance == "passive" then
		return nil
	end
	local best, bestD = nil, math.huge
	for _, mob in ipairs(R.MonsterService.InRadius(center, radius)) do
		if mob.root and not mob.dead then
			local want = mob.target == player or (f and mob.crewTaunt == f)
			if not want and (stance == "aggressive" or hold) then
				want = mob.def.aggro == true and (stance == "aggressive" or mob.target ~= nil)
			end
			if not want and stance == "aggressive" then
				want = mob.damageBy ~= nil and (mob.damageBy[player] or 0) > 0
			end
			if want then
				local d = (mob.root.Position - from).Magnitude
				if d < bestD then
					best, bestD = mob, d
				end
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
	v.hurtAt = os.clock()
	Net.FX("CrewHurt", { model = f.model, amount = dmg }, f.pos, 150)
	if f.hum then
		CrewBody.Hurt(f) -- 0.1.431: the player Hurt flinch
	end
	if v.hp <= 0 then
		v.downUntil = os.clock() + CREW.DownTime
		f.path = nil
		if f.boarder then
			R.PlayerService.Notify(player, f.r.name .. " is knocked out and dragged back aboard (" .. CREW.DownTime .. " s)", "bad")
		elseif f.guard then
			-- a ship figure is welded to the hull (never PivotTo it): the aboard sync takes them below deck
			R.PlayerService.Notify(player, f.r.name .. " is knocked out and carried below deck (" .. CREW.DownTime .. " s)", "bad")
		else
			f.model:PivotTo(CFrame.new(f.pos + Vector3.new(0, f.model:GetAttribute("FootDrop") or 0, 0)))
			R.PlayerService.Notify(player, f.r.name .. " is knocked out! Help them up (hold E) or wait " .. CREW.DownTime .. " s", "bad")
		end
	end
	paintHp(f, v)
end

-- ===== 0.1.50: help up, heal, PvP, ship posts =====
local function sameSide(a, b)
	return a == b or R.PartyService.Same(a, b)
end

-- every sailor of `owner` standing in the world (land + deck), for PvP hits and heals
local function eachUnit(owner, fn)
	for _, t in ipairs({ followers[owner], deck[owner] }) do
		for _, f in pairs(t or {}) do
			fn(f)
		end
	end
end

-- 0.1.72: the player who last attacked this captain or their sailors (PvP), fought back for Crew.GrudgeTime s
local grudge = setmetatable({}, { __mode = "k" }) -- owner -> { pl, untilT }
function RS.Provoke(owner, attacker)
	if owner ~= attacker and (followers[owner] or deck[owner]) then
		grudge[owner] = { pl = attacker, untilT = os.clock() + CREW.GrudgeTime }
	end
end

-- the grudge player this captain's sailors go for: still in range of `center` and still fair game
local function crewEnemy(owner, center, radius)
	local g = grudge[owner]
	if not g or os.clock() > g.untilT or not g.pl.Parent or not R.PvPService.CanFight(owner, g.pl) then
		grudge[owner] = nil
		return nil
	end
	local hum, root = R.PlayerService.Humanoid(g.pl), R.PlayerService.Root(g.pl)
	if not (hum and root and hum.Health > 0) or (root.Position - center).Magnitude > (radius or CREW.FightRadius) then
		return nil
	end
	return g.pl, root
end

local function crewAtk(player, r)
	local lvl = player:GetAttribute("Level") or 1
	return (CREW.AtkBase + lvl * CREW.AtkPerLevel) * (1 + (r.stars or 1) * CREW.StarK) * ((r.skill or 100) / 100)
end

-- one blow at a player (0.1.72): PvP damage through block / dodge / parry, killer = the captain
-- 0.1.431: delay = the swing's strike frame (CrewBody), mult = a skill's extra damage
local function hitPlayer(player, f, enemy, delay, mult)
	local atk = crewAtk(player, f.r) * (mult or 1)
	task.delay(delay or 0.25, function()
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

local function hitMob(player, f, foe, delay, mult, splash)
	local atk = crewAtk(player, f.r) * (mult or 1)
	if math.random() < CREW.Taunt then
		foe.crewTaunt = f -- this one turns on the sailor for a while
	end
	task.delay(delay or 0.25, function()
		if not foe.dead then
			R.MonsterService.Damage(foe, (Formulas.Damage(atk, foe.def.def or 0, 1, 5)), player, false)
		end
		-- 0.1.431: a skill also hits the monsters standing round the target (splash studs from its body)
		if splash and foe.root then
			for _, mob in ipairs(R.MonsterService.InRadius(foe.root.Position, splash)) do
				if mob ~= foe and not mob.dead and mob.target ~= nil then
					R.MonsterService.Damage(mob, (Formulas.Damage(atk * 0.6, mob.def.def or 0, 1, 5)), player, false)
				end
			end
		end
	end)
end

-- stand a knocked-out sailor up (help prompt, Help Up command)
local function standUp(f, v, share)
	v.downUntil = 0
	v.hp = math.floor(v.max * math.min(1, share))
	v.lastFight = os.clock()
	paintHp(f, v)
	Net.FX("Miss", { pos = f.pos + Vector3.new(0, 4, 0), text = "BACK UP!" }, f.pos, 200)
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
	standUp(f, v, CREW.ReviveHp + (hd and hd.reviveHp or 0))
	R.MasteryService.Add(helper, "Doctor", CREW.ReviveXP)
	RS.Ideal(owner, "Revive") -- N6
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
		eachUnit(m, function(f)
			local v = vitals[m] and vitals[m][f.r.seed]
			if v and os.clock() >= v.downUntil and v.hp < v.max - 0.5 and (f.pos - pos).Magnitude <= radius then
				table.insert(list, { f = f, v = v })
			end
		end)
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
-- (CR1: the deck guards of their ship too)
function RS.HitInArc(attacker, from, dir, range, atk)
	local hits = 0
	for owner in pairs(vitals) do
		if owner ~= attacker and owner.Parent and R.PvPService.CanFight(attacker, owner) then
			eachUnit(owner, function(f)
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
			end)
		end
	end
	return hits
end

-- the sailors standing at ship posts: knocked-out ones stay below deck until they are back up
function RS.Standing(player, list)
	local out = {}
	local mut = mutiny[player]
	for _, r in ipairs(list or {}) do
		local v = vitals[player] and vitals[player][r.seed]
		if not (v and os.clock() < v.downUntil) and not (mut and mut.seeds[r.seed]) then -- N7: mutineers are off their posts
			table.insert(out, r)
		end
	end
	return out
end

-- CR1: who is on the ship (posts + Config/Recruits Bonus): Guard Ship sailors, plus the followers when they board
-- with the captain (`withFollowers`); never Hold / Rest, never knocked out. Returns the list and a signature.
function RS.Aboard(player, withFollowers)
	local p = R.DataService.Get(player)
	if not p then
		return {}, ""
	end
	normalize(p)
	local list = {}
	local across = boarding[player] and boarding[player].units or {}
	for _, r in ipairs(p.recruits or {}) do
		if (r.order == "guard" or (withFollowers and r.order == "follow")) and not across[r.seed] then
			table.insert(list, r)
		end
	end
	list = RS.Standing(player, list)
	local seeds = {}
	for _, r in ipairs(list) do
		table.insert(seeds, tostring(r.seed))
	end
	return list, table.concat(seeds, ",")
end

-- CR1 (owner 7 Dec: a parked ship with nobody aboard and no Guard Ship sailor CAN be sunk by NPC pirates, forts and
-- sea beasts; players only when PvP.CanFight allows, as before): ShipService.DamageShip calls this on every hit of a
-- player ship. The captain is told when it happens while they are away (once per Crew.AlertEvery s, again when the
-- hull drops under Crew.AlertLow), with how many sailors guard it.
function RS.ShipHit(ship, dmg)
	local owner = ship.owner
	if not owner or not owner.Parent or dmg <= 0 or R.ShipService.IsAboard(owner, ship) then
		return
	end
	local now = os.clock()
	local share = ship.maxHp and ship.maxHp > 0 and math.max(0, ship.hp) / ship.maxHp or 1
	local low = share < CREW.AlertLow and not ship.alertedLow
	if not low and now - (ship.alertAt or -math.huge) < CREW.AlertEvery then
		return
	end
	ship.alertAt = now
	ship.alertedLow = ship.alertedLow or low
	local guards = #(RS.Aboard(owner, false))
	local text = (low and "Your ship is sinking! Hull " .. math.floor(share * 100) .. "%" or "Your ship is under attack!")
		.. (guards > 0 and ("  " .. guards .. " sailor" .. (guards == 1 and "" or "s") .. " guarding it") or "  Nobody guards it")
	R.PlayerService.Notify(owner, text, "bad")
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

-- ===== CR1: the ship's figures as deck guards =====
-- Keeps the figures (ShipService.addRecruits, attr CrewSeed) in step with RS.Aboard, then lets them fight
-- boarders: monsters on the deck, and players who may fight the captain (PvP.CanFight: PvP off = nobody) standing
-- on it. The figures are welded to the hull, so they shoot / swing from their posts (Crew.GuardReach). While the
-- captain is ashore, Gunners on Guard Ship fire the ship's guns at hostile NPC ships / sea monsters (ShipService.GuardFire).
local function syncDeck(player, ship, captainAboard)
	local list, sig = RS.Aboard(player, captainAboard)
	-- CR2: posts change where they stand (the signature carries them)
	local posts = {}
	local helm, look
	for _, r in ipairs(list) do
		table.insert(posts, r.post or "auto")
		helm = helm or (r.post == "helm" and r or nil)
		look = look or (r.post == "lookout" and r or nil)
	end
	sig ..= "|" .. table.concat(posts, ",")
	if ship.helmsman and not helm then
		ship.helmOrder = nil
	end
	ship.helmsman, ship.lookout = helm, look
	if ship.crewSig ~= sig then
		ship.crewSig = sig
		R.ShipService.SetRecruits(ship, list)
	end
	local folder = ship.model and ship.model:FindFirstChild("Recruits")
	local mine, old = {}, deck[player] or {}
	local bySeed = {}
	for _, r in ipairs(list) do
		bySeed[r.seed] = r
	end
	for _, fig in ipairs(folder and folder:GetChildren() or {}) do
		local seed = fig:GetAttribute("CrewSeed")
		local r = seed and bySeed[seed]
		if r and fig.PrimaryPart then
			local g = old[seed]
			if not g or g.model ~= fig then
				g = { model = fig, r = r, nextHit = 0, guard = true }
				-- 0.1.431 (owner: an HP bar over every crew NPC): deck figures too
				local fill = fig:FindFirstChild("CrewBar") and fig.CrewBar:FindFirstChild("Fill", true)
				g.bar = fill or RS.CrewBar(fig)
			end
			g.r = r
			g.pos = fig.PrimaryPart.Position
			if g.bar then
				local gv = vitalOf(player, r)
				g.bar.Size = UDim2.fromScale(math.clamp(gv.hp / gv.max, 0, 1), 1)
			end
			mine[seed] = g
		end
	end
	deck[player] = next(mine) and mine or nil
	return list
end

local function deckTick(player, ship, list, captainAboard, now)
	local units = deck[player]
	local center = ship.root.Position
	local radius = (ship.radius or 20) + 3
	local calm = now < (calmUntil[player] or 0)
	if units then
		local mobsOn = {}
		for _, mob in ipairs(R.MonsterService.InRadius(center, radius)) do
			if not mob.sea and mob.root and math.abs(mob.root.Position.Y - center.Y) < 14 then
				table.insert(mobsOn, mob)
			end
		end
		local playersOn = {}
		for _, pl in ipairs(Players:GetPlayers()) do
			local pr, ph = R.PlayerService.Root(pl), R.PlayerService.Humanoid(pl)
			if pl ~= player and pr and ph and ph.Health > 0 and not sameSide(pl, player) then
				local d = pr.Position - center
				if Vector2.new(d.X, d.Z).Magnitude <= radius and math.abs(d.Y) < 14 and R.PvPService.CanFight(player, pl) then
					table.insert(playersOn, { pl = pl, root = pr })
				end
			end
		end
		for _, g in pairs(units) do
			local v = vitalOf(player, g.r)
			if now < v.downUntil then
				continue
			end
			for _, mob in ipairs(mobsOn) do
				mobStrikes(player, g, v, mob, now)
			end
			if calm or g.r.stance == "passive" or now < g.nextHit then
				continue
			end
			local best, bestD, isMob = nil, CREW.GuardReach, false
			for _, mob in ipairs(mobsOn) do
				local d = Reach.Gap(g.pos, mob.model)
				if d < bestD then
					best, bestD, isMob = mob, d, true
				end
			end
			for _, e in ipairs(playersOn) do
				local d = (e.root.Position - g.pos).Magnitude
				if d < bestD then
					best, bestD, isMob = e, d, false
				end
			end
			if best then
				g.nextHit = now + CREW.AttackEvery
				v.lastFight = now
				local to = best.root.Position
				Net.FX("CrewShot", { from = g.pos + Vector3.new(0, 4, 0), to = to }, g.pos, 200)
				if isMob then
					hitMob(player, g, best)
				else
					RS.Provoke(player, best.pl)
					hitPlayer(player, g, best.pl)
				end
			end
		end
	end
	-- Gunners on Guard Ship man the guns while the captain is away
	if not captainAboard and not ship.test and now >= (ship.guardFireAt or 0) then
		local n = 0
		for _, r in ipairs(list) do
			n += (r.order == "guard" and r.prof == "Gunner") and 1 or 0
		end
		if n > 0 then
			ship.guardFireAt = now + CREW.GuardFireEvery
			R.ShipService.GuardFire(ship, n, CREW.GuardRange, CREW.GuardSpread, CREW.GuardDamage)
		end
	end
end

-- the land units this tick: followers while the captain is ashore and up, Hold Here sailors whose spot is near enough
local function landList(p, onLand, rootPos)
	local out = {}
	local nf = 0
	for _, r in ipairs(p.recruits or {}) do
		if r.order == "follow" and onLand and nf < CREW.Follow then
			nf += 1
			table.insert(out, r)
		elseif r.order == "hold" and rootPos then
			local h = holdPos(r)
			if h and (h - rootPos).Magnitude < CREW.HoldKeep then
				table.insert(out, r)
			end
		end
	end
	return out
end

-- CR2 / CR3 ticks (defined with the orders below)
local lookoutTick, boardTick, errandTick, endBoarding

-- 0.1.431 (owner: crew fight like players): one blow of a following sailor. Rigs (CrewBody) swing their profession
-- weapon's player combo (damage on the clip's strike frame), a skill every Fight.SkillEvery s (wound-up skill clip,
-- SkillMult x damage + a splash), the Gunner's pebble flies to the target. The old block preview keeps its punch.
local FIGHT = Recruits.Fight
local function crewBlow(player, f, now, foe, enemy, enemyRoot)
	local wpn = f.wpn
	local at = foe and foe.root.Position or enemyRoot.Position
	local t, skill, mult = 0.25, false, 1
	if f.hum then
		f.foeKey = foe or enemy
		f.skillAt = f.skillAt or now + FIGHT.SkillEvery * 0.4
		skill = now >= f.skillAt
		if skill then
			f.skillAt = now + FIGHT.SkillEvery
			CrewBody.Skill(f)
			t = FIGHT.SkillWind
			f.nextHit = now + FIGHT.SkillWind + CREW.AttackEvery
		else
			t = CrewBody.Swing(f, now)
			local gap = CrewBody.Gap(f)
			f.nextHit = now + gap
			mult = gap / CREW.AttackEvery -- quick string hits hit softer, the finisher harder: same damage a second as before
		end
	else
		f.nextHit = now + CREW.AttackEvery
		Net.FX("CrewSwing", { model = f.model }, f.pos, 150)
	end
	if wpn and wpn.ranged then
		local from = f.pos + Vector3.new(0, 4.2, 0)
		local flight = (at - from).Magnitude / FIGHT.ShotSpeed
		task.delay(t, function()
			if f.model.Parent then
				Net.FX("CrewShot", { from = from, to = at, sling = true, big = skill or nil }, f.pos, 200)
			end
		end)
		t += flight
	end
	if skill then
		task.delay(t, function()
			Net.FX("Slam", { pos = at, radius = FIGHT.SkillRadius }, at, 160)
		end)
	end
	if foe then
		hitMob(player, f, foe, t, skill and FIGHT.SkillMult or mult, skill and FIGHT.SkillRadius or nil)
	else
		hitPlayer(player, f, enemy, t, skill and FIGHT.SkillMult or mult)
	end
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
	for player in pairs(deck) do
		if not player.Parent then
			deck[player] = nil
		end
	end
	for player in pairs(vitals) do
		if not player.Parent then
			vitals[player] = nil
		end
	end
	for player, st in pairs(boarding) do
		if not player.Parent then
			boarding[player] = nil
			R.ShipService.BoardersOff(st.enemy, player)
		end
	end
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local p = R.DataService.Get(player)
		if p and normalize(p) then
			R.PlayerService.MarkDirty(player)
		end
		local root = R.PlayerService.Root(player)
		local hum = R.PlayerService.Humanoid(player)
		local ship = R.ShipService.GetShipOf(player)
		local list = p and p.recruits or {}
		-- healing goes on wherever the sailor is (aboard too); resting at the tavern heals fast (CR1)
		for _, r in ipairs(list) do
			local v = vitalOf(player, r)
			if r.order == "rest" then
				v.downUntil = 0
				v.hp = math.min(v.max, v.hp + v.max * CREW.RestRegen * dt)
			elseif now >= v.downUntil and v.downUntil > 0 then
				v.downUntil = 0
				v.hp = math.max(v.hp, math.floor(v.max * 0.5))
				task.defer(RS.Ideal, player, "LeftDown") -- N6: nobody helped them up (Kin minds)
			elseif now >= v.downUntil and now - v.lastFight > CREW.CalmAfter and v.hp < v.max then
				v.hp = math.min(v.max, v.hp + v.max * CREW.Regen * dt)
			end
		end
		local captainAboard = ship and R.ShipService.IsAboard(player, ship) or false
		if ship and ship.model and ship.root and p then
			local ok, err = pcall(function()
				local aboard = syncDeck(player, ship, captainAboard)
				deckTick(player, ship, aboard, captainAboard, now)
				if captainAboard then
					lookoutTick(player, ship, now) -- CR2
				end
			end)
			if not ok then
				warn("[RecruitService] deck:", err)
			end
		else
			deck[player] = nil
		end
		if boarding[player] then
			local okB, errB = pcall(boardTick, player, ship, now)
			if not okB then
				warn("[RecruitService] boarding:", errB)
				endBoarding(player)
			end
		end
		if p then
			errandTick(player, p, now) -- CR3
		end
		-- 0.1.192: a captain who goes down keeps the crew where they are (they no longer vanish and reappear by the new
		-- spawn); after the respawn they walk back to you
		local captainDown = hum and hum.Health <= 0
		local onLand = root and hum and not captainAboard
		local land = (p and root) and landList(p, onLand, root.Position) or {}
		if #land == 0 then
			dropFollowers(player)
		else
			local mine = followers[player] or {}
			followers[player] = mine
			local calm = now < (calmUntil[player] or 0)
			local falling = now < (fallUntil[player] or 0)
			-- Help Up: the nearest standing sailor walks to each knocked-out one
			local helping = {}
			if now < (helpUntil[player] or 0) then
				local any = false
				for _, d in pairs(mine) do
					local dv = vitals[player] and vitals[player][d.r.seed]
					if dv and now < dv.downUntil then
						any = true
						local best, bestD = nil, math.huge
						for _, u in pairs(mine) do
							local uv = vitals[player][u.r.seed]
							if u ~= d and uv and now >= uv.downUntil and not helping[u] then
								local dd = (u.pos - d.pos).Magnitude
								if dd < bestD then
									best, bestD = u, dd
								end
							end
						end
						if best then
							helping[best] = d
						end
					end
				end
				if not any then
					helpUntil[player] = nil
				end
			end
			local keep = {}
			local holdN = 0
			for i, r in ipairs(land) do
				keep[r.seed] = true
				local f = mine[r.seed]
				local v = vitalOf(player, r)
				local down = now < v.downUntil
				local isHold = r.order == "hold"
				local stance = calm and "passive" or r.stance
				local spotWant = (root.CFrame * CFrame.new(FORM[math.min(i, #FORM)])).Position
				local home, center, radius = spotWant, root.Position, CREW.FightRadius
				if isHold then
					holdN += 1
					local h = holdPos(r)
					local a = holdN * 2.4
					home = h + (holdN > 1 and Vector3.new(math.cos(a), 0, math.sin(a)) * 3.5 or Vector3.zero)
					center, radius = h, CREW.HoldRadius
					-- passive on a spot: hurt = run back to the captain for a while
					if stance == "passive" and now - (v.hurtAt or 0) < CREW.PassiveFlee then
						home, center, radius = spotWant, root.Position, CREW.FightRadius
					end
				end
				if falling then
					home = spotWant
				end
				if captainDown and f then
					home, center = f.pos, f.pos -- the captain is down: stay put (and still defend yourselves)
				end
				local helpTarget = f and helping[f]
				local busy = down or falling or helpTarget ~= nil
				local foe = not busy and crewFoe(player, f, f and f.pos or home, center, radius, stance, isHold) or nil
				local enemy, enemyRoot -- 0.1.72: no monster -> the player who attacked them (PvP)
				if not foe and not busy and stance ~= "passive" then
					enemy, enemyRoot = crewEnemy(player, center, radius)
				end
				local goal = helpTarget and helpTarget.pos or foe and foe.root.Position or enemyRoot and enemyRoot.Position or home
				if not f then
					-- (a captain in the air, e.g. jumping off the deck: they step ashore on the ground below)
					local at = not captainDown and (groundUnder(home, ignore) or groundUnder(home, ignore, 2, 400))
					if at then
						f = spawnFollower(player, r, at)
						mine[r.seed] = f
					end
				else
					f.r = r
					local from = f.pos
					local reach = (f.wpn and f.wpn.ranged) and f.wpn.range or CREW.Reach -- 0.1.431: the Gunner keeps off and shoots
					-- 0.1.192 (owner): the spot to walk to is on the ground. A captain flying = they run along the ground
					-- under you; a captain up a roof or a cliff = they climb what they can and wait at the foot of it.
					if not (foe or enemy or helpTarget) then
						goal = groundUnder(goal, ignore, 2, 400) or goal
					end
					local d0 = goal - f.pos
					local flat0 = Vector3.new(d0.X, 0, d0.Z).Magnitude
					f.stuckAt = f.stuckAt or now
					-- no more warping after you (owner): never while knocked out, never up to a high place. Only a sailor
					-- truly cut off (fast travel FarAway off, or across water: Lost off with no step for LostStuck s)
					-- turns up again, on the ground a little behind you.
					local cutOff = not down and not captainDown and root and (flat0 > CREW.FarAway or (flat0 > CREW.Lost and now - f.stuckAt > CREW.LostStuck))
					local back = cutOff and groundUnder((root.CFrame * CFrame.new(0, 0, 14)).Position, ignore, 2, 60)
					if back and math.abs(back.Y - (root.Position.Y - 3)) < 6 then
						f.pos, f.path, f.stuckAt = back, nil, now
					elseif not down then
						local to, jump = stepTarget(f, goal, now)
						local d = to - f.pos
						local flat = Vector3.new(d.X, 0, d.Z)
						local stop = ((foe or enemy) and to == goal) and reach or (helpTarget and to == goal) and 2.5 or (to == goal and 0.5 or 0)
						local move = math.max(0, flat.Magnitude - stop)
						local speed = CREW.Speed * (flat0 > 20 and 1.6 or 1)
						-- 0.1.431: far behind = a dash burst like the player's Q (afterimages + speed lines), on a cooldown
						if f.hum and move > FIGHT.DashFar and now >= (f.dashReady or 0) then
							f.dashUntil, f.dashReady = now + FIGHT.DashTime, now + FIGHT.DashEvery
							CrewBody.Dash(f)
							local lift = Vector3.new(0, f.model:GetAttribute("FootDrop") or 3, 0)
							local len = math.min(move, CREW.Speed * FIGHT.DashSpeed * FIGHT.DashTime)
							Net.FX("Dash", { char = f.model, from = f.pos + lift, to = f.pos + lift + flat.Unit * len }, f.pos, 200)
						end
						if now < (f.dashUntil or 0) then
							speed = CREW.Speed * FIGHT.DashSpeed
						end
						local stepped = move <= 0
						if move > 0 then
							-- 0.1.196: walk the tick's distance in short hops (SubStep studs). One long step (up to
							-- 6.7 studs at 1.6x) sent the wall probe 2-3 stairs ahead, so a stair higher than Climb
							-- above the feet read as a wall and a sailor stood stuck beside a staircase (S2 QA).
							local left = math.min(move, speed * dt)
							local dir = flat.Unit
							while left > 1e-3 do
								local hop = math.min(left, CREW.SubStep or 1.5)
								local g = stepGround(f.pos, f.pos + dir * hop, ignore, jump and CREW.JumpClimb or nil)
								if not g then
									break
								end
								-- 0.1.453: only a real ledge (Fight.ClimbAt, above the players' 2.3 auto step); 2-stud ground
								-- steps played the climb clip all the time in Studio
								if f.hum and g.Y - f.pos.Y > Recruits.Fight.ClimbAt and now - (f.climbAt or 0) > 0.6 then
									f.climbAt = now -- 0.1.431: a pull up the ledge (the player's climb clip)
									CrewBody.Climb(f)
								end
								f.pos = g
								stepped = true
								left -= hop
							end
						end
						if stepped then
							f.stuckAt = now
						end
					else
						f.stuckAt = now
					end
					f.model:SetAttribute("At", f.pos)
					if helpTarget then
						f.model:SetAttribute("Face", helpTarget.pos)
						local hv = vitals[player][helpTarget.r.seed]
						if (helpTarget.pos - f.pos).Magnitude < 4 then
							f.helpT = (f.helpT or 0) + dt
							if f.helpT >= CREW.HelpHold and hv and now < hv.downUntil then
								f.helpT = 0
								standUp(helpTarget, hv, CREW.ReviveHp)
							end
						else
							f.helpT = 0
						end
					elseif foe then
						v.lastFight = now
						f.model:SetAttribute("Face", foe.root.Position)
						mobStrikes(player, f, v, foe, now)
						if now >= f.nextHit and Reach.Gap(f.pos, foe.model) <= reach + 1 then
							crewBlow(player, f, now, foe)
						end
					elseif enemy then
						v.lastFight = now
						f.model:SetAttribute("Face", enemyRoot.Position)
						local gap = enemyRoot.Position - f.pos
						if now >= f.nextHit and Vector3.new(gap.X, 0, gap.Z).Magnitude <= reach + 1.5 and math.abs(gap.Y) < 6 then
							crewBlow(player, f, now, nil, enemy, enemyRoot)
						end
					else
						f.model:SetAttribute("Face", nil)
					end
					paintHp(f, v)
					if f.hum then
						local moved = Vector3.new(f.pos.X - from.X, 0, f.pos.Z - from.Z).Magnitude
						CrewBody.Step(f, moved / math.max(dt, 0.05), (foe or enemy) ~= nil, now < v.downUntil, now)
					end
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

-- ===== CR1: orders, stances, quick commands, status (Sailors window, Controllers/CrewOrders) =====
local function recruitOf(p, seed)
	seed = tonumber(seed)
	for i, r in ipairs(p.recruits or {}) do
		if r.seed == seed then
			return r, i
		end
	end
	return nil
end

-- ===== N6 crew loyalty (Ships v3, owner 8 Dec 2026; Config/Recruits R.Loyalty / R.Ideals) =====
local LOY = Recruits.Loyalty
local deedAt = setmetatable({}, weak) -- player -> { [deed] = os.clock() }
local timers = setmetatable({}, weak) -- player -> { sea = s aboard, idle = s ashore, grumble = os.clock() }
local deserted = setmetatable({}, weak) -- player -> records that jumped ship this session (Admin "loyalty rehire" undoes a test)

local function modelOf(player, seed)
	local f = followers[player] and followers[player][seed]
	if f and f.model and f.model.Parent then
		return f.model
	end
	local g = deck[player] and deck[player][seed]
	return g and g.model and g.model.Parent and g.model or nil
end

-- a short line over a sailor's head (server-made BillboardGui: everyone near sees the crew react)
local function sayOver(model, text, color)
	local part = model and (model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart"))
	if not part then
		return
	end
	local old = model:FindFirstChild("CrewSay")
	if old then
		old:Destroy()
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "CrewSay"
	bb.Adornee = part
	bb.Size = UDim2.fromOffset(220, 34)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 8, 0) -- 0.1.290 (Studio check): above their nameplate, not on it
	bb.MaxDistance = 90
	bb.AlwaysOnTop = true -- the captain usually stands between the camera and a follower
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(16, 24, 44)
	lbl.BackgroundTransparency = 0.2
	lbl.TextColor3 = color or Color3.new(1, 1, 1)
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
	lbl.Text = text
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 4), UDim.new(0, 4)
	pad.Parent = lbl
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = lbl
	lbl.Parent = bb
	bb.Parent = model
	task.delay(LOY.SayFor, function()
		if bb.Parent then
			bb:Destroy()
		end
	end)
end
RS.SayOver = sayOver

-- change one sailor's loyalty; tells the captain when the tier changes. Returns the new value.
function RS.Loyalty(player, r, delta)
	local before = Recruits.LoyaltyOf(r)
	local after = math.clamp(before + math.floor(tonumber(delta) or 0), 0, 100)
	r.loyalty = after
	local t0, t1 = Recruits.LoyaltyTier(before), Recruits.LoyaltyTier(after)
	if t0 ~= t1 then
		if t1.id == "Disloyal" then
			R.PlayerService.Notify(player, r.name .. " is Disloyal: they will jump ship at the next port unless things change", "bad")
		else
			R.PlayerService.Notify(player, r.name .. " is now " .. t1.id .. " (works x" .. t1.mult .. ")", t1.min > t0.min and "good" or "bad")
		end
		local ship = R.ShipService.GetShipOf(player)
		if ship then
			ship.crewSig = nil -- syncDeck re-applies the bonus (reload) with the new tier on its next tick
		end
	end
	if after ~= before then
		R.PlayerService.MarkDirty(player)
	end
	return after
end

-- the captain did something (a deed in Recruits.IdealEvents): every sailor not resting at the tavern reacts by
-- their Ideal; the ones you can see say so. Returns how many liked / disliked it.
function RS.Ideal(player, deed)
	local ev = Recruits.IdealEvents[deed]
	local p = ev and player and player.Parent and R.DataService.Get(player)
	if not p then
		return 0, 0
	end
	local hasFleet = type(p.fleet) == "table" and #p.fleet > 0
	if not ((p.recruits and #p.recruits > 0) or hasFleet) then
		return 0, 0
	end
	if not Recruits.IdealOnce[deed] then
		local at = deedAt[player] or {}
		deedAt[player] = at
		local now = os.clock()
		if now - (at[deed] or -math.huge) < LOY.Cooldown then
			return 0, 0
		end
		at[deed] = now
	end
	if hasFleet then
		pcall(R.ShipService.FleetIdeal, player, deed) -- N7: the consort captains feel it too
	end
	local liked, disliked = 0, 0
	for _, r in ipairs(p.recruits or {}) do
		if r.order ~= "rest" and r.order ~= "errand" then
			local ideal = Recruits.IdealOf(r)
			local d = ev[ideal]
			if d and d ~= 0 then
				RS.Loyalty(player, r, d)
				local info = Recruits.Ideals[ideal]
				local lines = d > 0 and info.yes or info.no
				local m = modelOf(player, r.seed)
				if m then
					sayOver(m, info.icon .. " " .. lines[math.random(1, #lines)] .. (d > 0 and " +" or " ") .. d,
						d > 0 and Color3.fromRGB(150, 240, 160) or Color3.fromRGB(255, 150, 130))
				end
				if d > 0 then
					liked += 1
				else
					disliked += 1
				end
			end
		end
	end
	if liked + disliked > 0 then
		local parts = {}
		if liked > 0 then
			table.insert(parts, liked .. " liked it")
		end
		if disliked > 0 then
			table.insert(parts, disliked .. " didn't")
		end
		R.PlayerService.Notify(player, "Crew: " .. table.concat(parts, ", "), liked >= disliked and "info" or "bad")
	end
	return liked, disliked
end

-- your ship docked at a port: Disloyal sailors (< Desert) leave for good (owner: no contract left behind)
function RS.PortCall(player)
	local p = player and R.DataService.Get(player)
	if not (p and p.recruits) then
		return 0
	end
	local gone = {}
	for i = #p.recruits, 1, -1 do
		local r = p.recruits[i]
		if Recruits.LoyaltyOf(r) < LOY.Desert then
			table.remove(p.recruits, i)
			p.crew = math.max(0, (p.crew or 1) - 1)
			if vitals[player] then
				vitals[player][r.seed] = nil
			end
			local m = modelOf(player, r.seed)
			if m then
				sayOver(m, "I'm done with this ship. Farewell!", Color3.fromRGB(255, 150, 130))
			end
			table.insert(gone, r.name)
			deserted[player] = deserted[player] or {}
			table.insert(deserted[player], r)
		end
	end
	if #gone > 0 then
		player:SetAttribute("Crew", p.crew)
		R.PlayerService.MarkDirty(player)
		local ship = R.ShipService.GetShipOf(player)
		if ship then
			ship.crewSig = nil
		end
		R.PlayerService.Notify(player, table.concat(gone, ", ") .. " jumped ship at port and won't be back", "bad")
		RS.Ideal(player, "CrewLost")
	end
	return #gone
end

-- once a second (crewTick): Voyage / Idle deeds and the odd grumble from an unhappy sailor in sight
local function loyaltyClock(player, p, ship)
	local t = timers[player]
	if not t then
		t = { sea = 0, idle = 0, grumble = os.clock() }
		timers[player] = t
	end
	if ship and R.ShipService.IsAboard(player, ship) then
		t.idle = 0
		t.sea += 1
		if t.sea >= LOY.VoyageEvery then
			t.sea = 0
			RS.Ideal(player, "Voyage")
		end
	else
		t.idle += 1
		if t.idle >= LOY.IdleEvery then
			t.idle = 0
			RS.Ideal(player, "Idle")
		end
	end
	pcall(RS.MutinyStep, player, p, ship) -- N7
	-- N7: which crew combos a Devoted sailor aboard unlocks (the ship card shows those buttons)
	local combos = {}
	if ship and not ship.test and R.ShipService.IsAboard(player, ship) then
		for _, id in ipairs(Recruits.ComboOrder) do
			if RS.Devoted(player, Recruits.Combos[id].prof) then
				table.insert(combos, id)
			end
		end
	end
	local cs = #combos > 0 and table.concat(combos, ",") or nil
	if player:GetAttribute("CrewCombos") ~= cs then
		player:SetAttribute("CrewCombos", cs)
	end
	if os.clock() - t.grumble >= LOY.GrumbleEvery then
		t.grumble = os.clock()
		local sour = {}
		for _, r in ipairs(p.recruits) do
			if Recruits.LoyaltyOf(r) < 40 and modelOf(player, r.seed) then
				table.insert(sour, r)
			end
		end
		if #sour > 0 then
			local r = sour[math.random(1, #sour)]
			local info = Recruits.Ideals[Recruits.IdealOf(r)]
			sayOver(modelOf(player, r.seed), info.icon .. " " .. info.no[math.random(1, #info.no)], Color3.fromRGB(255, 190, 90))
		end
	end
end
RS.LoyaltyClock = loyaltyClock

-- dev only (Admin "loyalty" rehire / json:): put a sailor record back in the crew (loyalty reset to Start)
function RS.Rehire(player, rec)
	local p = R.DataService.Get(player)
	if not (p and Recruits.ValidRecord(rec)) then
		return false, "bad record"
	end
	p.recruits = p.recruits or {}
	for _, o in ipairs(p.recruits) do
		if o.seed == rec.seed then
			return false, rec.name .. " already sails with you"
		end
	end
	local r = Recruits.Record(rec)
	r.loyalty = math.max(Recruits.Loyalty.Start, tonumber(rec.loyalty) or 0)
	r.order, r.stance = rec.order, rec.stance
	table.insert(p.recruits, r)
	normalize(p)
	p.crew = (p.crew or 0) + 1
	player:SetAttribute("Crew", p.crew)
	R.PlayerService.MarkDirty(player)
	return true, r.name .. " is back"
end
function RS.RehireDeserted(player)
	local list = deserted[player] or {}
	deserted[player] = nil
	local names = {}
	for _, r in ipairs(list) do
		if RS.Rehire(player, r) then
			table.insert(names, r.name)
		end
	end
	return #names > 0 and (table.concat(names, ", ") .. " came back") or "nobody to bring back"
end

-- ===== N7 (Ships v3): crew combos, Cover Me, mutiny (Config/Recruits R.Combos / R.CoverMe / R.Mutiny) =====
local MUT = Recruits.Mutiny
local COVER = Recruits.CoverMe
local mutinyCd = setmetatable({}, weak) -- player -> os.clock() before which no new mutiny starts
local mutinyAt = setmetatable({}, weak) -- player -> next check
local coverAt = setmetatable({}, weak) -- player -> Cover Me ready again

local function isDevoted(r)
	return Recruits.LoyaltyTier(Recruits.LoyaltyOf(r)).id == "Devoted"
end

-- the most loyal Devoted sailor of that job aboard (posts + followers who boarded), or nil
-- (Dev Admin "combo any" sets player attr ComboAnyJob: any Devoted sailor leads every combo, for tests)
function RS.Devoted(player, prof)
	local best
	local anyJob = player:GetAttribute("ComboAnyJob") == true
	for _, r in ipairs((RS.Aboard(player, true))) do
		if (anyJob or r.prof == prof) and isDevoted(r) and (not best or Recruits.LoyaltyOf(r) > Recruits.LoyaltyOf(best)) then
			best = r
		end
	end
	return best
end

-- the sailor who leads a combo calls it out
function RS.ComboShout(player, r, combo)
	local m = r and modelOf(player, r.seed)
	if m then
		sayOver(m, combo.icon .. " " .. string.upper(combo.name) .. "!", Color3.fromRGB(255, 225, 120))
	end
end

-- on land a Devoted follower near you takes one blow for you (CombatService.DamagePlayer). true = absorbed.
function RS.CoverMe(player, amount)
	local now = os.clock()
	local units = followers[player]
	local root = units and R.PlayerService.Root(player)
	if not root or amount <= 0 or now < (coverAt[player] or 0) then
		return false
	end
	local best, bestD
	for _, f in pairs(units) do
		local v = vitals[player] and vitals[player][f.r.seed]
		if v and now >= v.downUntil and isDevoted(f.r) and f.model.Parent then
			local d = (f.pos - root.Position).Magnitude
			if d <= COVER.range and (not bestD or d < bestD) then
				best, bestD = f, d
			end
		end
	end
	if not best then
		return false
	end
	coverAt[player] = now + COVER.cd
	-- they throw themselves in front of you (the clients walk the model to its new spot)
	local spot = root.Position + root.CFrame.LookVector * 2.5
	best.pos = Vector3.new(spot.X, best.pos.Y, spot.Z)
	best.model:SetAttribute("At", best.pos)
	hurtCrew(player, best, vitals[player][best.r.seed], math.max(1, math.floor(amount * COVER.take)))
	sayOver(best.model, "🛡️ I've got you, Captain!", Color3.fromRGB(150, 240, 160))
	Net.FX("Miss", { pos = root.Position + Vector3.new(0, 4, 0), text = "COVERED!", color = Color3.fromRGB(150, 240, 160) }, root.Position, 200)
	return true
end

-- the Quell roll: 0 = may not try (Willpower under QuellWil and no Conqueror Toki)
local function quellChance(player)
	local p = R.DataService.Get(player)
	local d = R.PlayerService.Derived(player)
	local wil = d and d.WIL or 0
	local conq = p ~= nil and R.TokiService.Has(p, "Conqueror")
	if wil < MUT.QuellWil and not conq then
		return 0
	end
	return math.min(MUT.QuellMax, MUT.QuellBase + wil * MUT.QuellPerWil + (conq and MUT.QuellConqueror or 0))
end
RS.QuellChance = quellChance

local function mutinyAttrs(player, st)
	player:SetAttribute("Mutiny", st and st.phase or nil)
	player:SetAttribute("MutinyEnds", st and (workspace:GetServerTimeNow() + (st.endsAt - os.clock())) or nil)
	local left = 0
	if st then
		for _, r in ipairs(st.list) do
			left += st.subdued[r.seed] and 0 or 1
		end
	end
	player:SetAttribute("MutinyLeft", st and left or nil)
	player:SetAttribute("MutinyQuell", st and st.phase == "warn" and not st.tried and math.floor(quellChance(player) * 100) or nil)
end

local function mutinyEnd(player, st)
	st.over = true
	if mutiny[player] == st then
		mutiny[player] = nil
	end
	mutinyCd[player] = os.clock() + MUT.Cooldown
	mutinyAttrs(player, nil)
	if st.ship then
		st.ship.mutiny = nil
		st.ship.crewSig = nil -- the sailors who are still aboard go back to their posts
	end
	for _, mob in pairs(st.mobs) do
		if not mob.dead then
			R.MonsterService.Vanish(mob) -- Vanish, not Remove: Remove would run onDeath (= "tied up")
		end
	end
	if st.ship then
		pcall(R.ShipService.MutineersOff, st.ship)
	end
end

local RED = Color3.fromRGB(255, 120, 100)
local function mutinyStart(player, ship, list)
	local st = { phase = "warn", ship = ship, list = list, seeds = {}, mobs = {}, subdued = {}, endsAt = os.clock() + MUT.Warn }
	mutiny[player] = st
	mutinyAttrs(player, st)
	local lines = { "Enough! This ship is ours now!", "We've starved long enough!", "Your days as captain are over!" }
	for _, r in ipairs(list) do
		local m = modelOf(player, r.seed)
		if m then
			sayOver(m, "⚔️ " .. lines[math.random(1, #lines)], RED)
		end
	end
	local quell = quellChance(player) > 0 and " QUELL them now or fight!" or " Get ready to fight!"
	R.PlayerService.Notify(player, "MUTINY! " .. #list .. " sailor" .. (#list > 1 and "s are" or " is") .. " about to rise up." .. quell, "bad")
end

local function mutinyLose(player, p, st, why)
	local gone = {}
	for _, r in ipairs(st.list) do
		if not st.subdued[r.seed] then
			local _, i = recruitOf(p, r.seed)
			if i then
				table.remove(p.recruits, i)
				p.crew = math.max(0, (p.crew or 1) - 1)
				if vitals[player] then
					vitals[player][r.seed] = nil
				end
				table.insert(gone, r.name)
				deserted[player] = deserted[player] or {}
				table.insert(deserted[player], r)
			end
		end
	end
	local purse = 0
	if st.ship and #gone > 0 then
		purse = R.ShipHomeService.TakePurse(player, st.ship, MUT.PurseShare)
		if st.ship.root then
			Net.FX("Miss", { pos = st.ship.root.Position + Vector3.new(0, 10, 0), text = "THE MUTINEERS ROW AWAY!", color = RED }, st.ship.root.Position, 400)
		end
	end
	mutinyEnd(player, st)
	player:SetAttribute("Crew", p.crew)
	R.PlayerService.MarkDirty(player)
	if #gone > 0 then
		R.PlayerService.Notify(player, why .. " " .. table.concat(gone, ", ") .. " rowed off in the jolly boat with "
			.. purse .. " Doubloons from the ship's chest, gone for good", "bad")
		RS.Ideal(player, "CrewLost")
	end
end

-- a mutineer at 0 HP is tied up, not killed: back in the crew at WinLoyalty (raised to it, never lowered: a Dev
-- mutiny can take a loyal sailor)
local function subdue(player, st, r)
	if st.over or st.subdued[r.seed] then
		return
	end
	st.subdued[r.seed] = true
	local p = R.DataService.Get(player)
	local rec = p and recruitOf(p, r.seed)
	if rec and Recruits.LoyaltyOf(rec) < MUT.WinLoyalty then
		RS.Loyalty(player, rec, MUT.WinLoyalty - Recruits.LoyaltyOf(rec))
	end
	local left = 0
	for _, o in ipairs(st.list) do
		left += st.subdued[o.seed] and 0 or 1
	end
	if left > 0 then
		R.PlayerService.Notify(player, r.name .. " is tied to the mast (" .. left .. " mutineer" .. (left > 1 and "s" or "") .. " left)", "info")
		mutinyAttrs(player, st)
		return
	end
	mutinyEnd(player, st)
	R.ShipService.Cheer(player, MUT.QuellMorale)
	R.PlayerService.Notify(player, "Mutiny crushed! The mutineers are tied up and back at work (loyalty " .. MUT.WinLoyalty .. ")", "good")
end

-- a mutineer on deck: the sailor's own voxel look, riding the deck like an NPC ship's crew (ShipService.MutineerAboard:
-- welded, crewStep walks it and swings), aimed at the captain
local function mutineerMob(player, st, r, at)
	local lvl = player:GetAttribute("Level") or 1
	local def = R.ShipService.CrewDef({ faction = "Pirate", tier = 1 }, at)
	def.name = "Mutineer " .. r.name
	def.level = lvl
	def.hp = math.floor(MUT.HpBase + MUT.HpPerStar * (r.stars or 1) + MUT.HpPerLevel * lvl)
	def.atk = math.floor(MUT.AtkBase + MUT.AtkPerStar * (r.stars or 1) + MUT.AtkPerLevel * lvl)
	def.exp, def.jobExp, def.beli = 0, 0, nil -- no reward for beating your own crew (no farming)
	if st.over then
		return
	end
	local mob = R.ShipService.MutineerAboard(st.ship, r, def, at, function()
		subdue(player, st, r)
	end)
	if not mob then
		return
	end
	st.mobs[r.seed] = mob
	R.MonsterService.Provoke(mob, player)
end

local function mutinyFight(player, st)
	st.phase = "fight"
	st.endsAt = os.clock() + MUT.TimeLimit
	local ship = st.ship
	local spots = {}
	for _, r in ipairs(st.list) do
		local m = modelOf(player, r.seed)
		spots[r.seed] = m and m:GetPivot().Position or (ship.root.Position + Vector3.new(math.random(-6, 6), 3, math.random(-6, 6)))
		st.seeds[r.seed] = true
	end
	ship.mutiny = true -- they cut the sheets: the ship drifts while they fight (ShipService.stepShip)
	ship.crewSig = nil -- their figures leave the posts
	mutinyAttrs(player, st)
	R.PlayerService.Notify(player, "The mutineers take up arms! Beat them all (" .. MUT.TimeLimit .. " s) or they take the ship's chest", "bad")
	for _, r in ipairs(st.list) do
		task.spawn(mutineerMob, player, st, r, spots[r.seed])
	end
end

-- QUELL (once, in the warning window): a Willpower / Conqueror roll
function RS.Quell(player)
	local st = mutiny[player]
	if not st or st.phase ~= "warn" then
		return false, "No mutiny to quell"
	end
	if st.tried then
		return false, "You already tried: they won't listen now"
	end
	local chance = quellChance(player)
	if chance <= 0 then
		return false, "Quelling a mutiny takes Willpower " .. MUT.QuellWil .. SN.Text(" or Conqueror Toki")
	end
	st.tried = true
	local root = R.PlayerService.Root(player)
	if math.random() < chance then
		for _, r in ipairs(st.list) do
			local p = R.DataService.Get(player)
			local rec = p and recruitOf(p, r.seed)
			if rec and Recruits.LoyaltyOf(rec) < MUT.QuellLoyalty then
				RS.Loyalty(player, rec, MUT.QuellLoyalty - Recruits.LoyaltyOf(rec))
			end
			local m = modelOf(player, r.seed)
			if m then
				sayOver(m, "...Aye, Captain. Aye.", Color3.fromRGB(255, 190, 90))
			end
		end
		mutinyEnd(player, st)
		R.ShipService.Cheer(player, MUT.QuellMorale)
		if root then
			Net.FX("Miss", { pos = root.Position + Vector3.new(0, 5, 0), text = "QUELLED!", color = Color3.fromRGB(255, 225, 120) }, root.Position, 300)
		end
		return true, "Quelled! One look and they lower their blades (" .. math.floor(chance * 100) .. "% roll)"
	end
	if root then
		Net.FX("Miss", { pos = root.Position + Vector3.new(0, 5, 0), text = "THEY WON'T BACK DOWN!", color = RED }, root.Position, 300)
	end
	mutinyFight(player, st)
	return true, "They won't back down! Fight!"
end

-- every second (loyaltyClock): run the mutiny in progress, or check whether one starts
function RS.MutinyStep(player, p, ship)
	local now = os.clock()
	local st = mutiny[player]
	if st then
		if st.phase == "warn" then
			if now >= st.endsAt then
				mutinyFight(player, st)
			end
			return
		end
		local s = st.ship
		local hum, root = R.PlayerService.Humanoid(player), R.PlayerService.Root(player)
		local why
		if not s.root or s.sinking or not s.model.Parent then
			why = "The ship is lost."
		elseif not hum or hum.Health <= 0 or R.KnockdownService.IsDowned(player) then
			why = "You fell."
		elseif now >= st.endsAt then
			why = "Time ran out."
		elseif root then
			local d = root.Position - s.root.Position
			if Vector2.new(d.X, d.Z).Magnitude > (s.radius or 20) + MUT.LeaveRange then
				why = "You left the ship."
			end
		end
		if why then
			mutinyLose(player, p, st, why)
		end
		return
	end
	if now < (mutinyAt[player] or 0) or now < (mutinyCd[player] or 0) then
		return
	end
	mutinyAt[player] = now + MUT.Check
	if not ship or ship.test or ship.sinking or not ship.root or not R.ShipService.IsAboard(player, ship) then
		return
	end
	local list = RS.Aboard(player, true)
	local bad = {}
	for _, r in ipairs(list) do
		if Recruits.LoyaltyTier(Recruits.LoyaltyOf(r)).id == "Disloyal" then
			table.insert(bad, r)
		end
	end
	if #list > 0 and #bad > 0 and #bad >= math.ceil(#list * MUT.DisloyalShare) and (ship.morale or 100) < MUT.MoraleBelow then
		mutinyStart(player, ship, bad)
	end
end

-- dev (Admin "mutiny"): start one now with every sailor aboard (now = straight to the fight)
function RS.ForceMutiny(player, now)
	local ship = R.ShipService.GetShipOf(player)
	if not ship or ship.test or not R.ShipService.IsAboard(player, ship) then
		return false, "Be aboard your own ship at sea"
	end
	local old = mutiny[player]
	if old then
		mutinyEnd(player, old)
	end
	local list = RS.Aboard(player, true)
	if #list == 0 then
		return false, "No sailors aboard"
	end
	mutinyCd[player] = 0
	mutinyStart(player, ship, list)
	if now then
		mutinyFight(player, mutiny[player])
	end
	return true, #list .. " sailors rise up"
end
function RS.EndMutiny(player)
	local st = mutiny[player]
	if st then
		mutinyEnd(player, st)
		return true
	end
	return false
end

-- a Hold Here spot: the picked point if it is close to the captain and on the ground, else in front of them
local function holdSpot(player, pos)
	local root = R.PlayerService.Root(player)
	if not root then
		return nil
	end
	local ignore = { followFolder }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	if typeof(pos) == "Vector3" and pos.X == pos.X and pos.Y == pos.Y and pos.Z == pos.Z and (pos - root.Position).Magnitude <= CREW.HoldRange then
		local g = groundUnder(pos, ignore)
		if g then
			return g
		end
	end
	return groundUnder((root.CFrame * CFrame.new(0, 0, -6)).Position, ignore)
end

local function setHold(r, at)
	r.order = "hold"
	r.holdAt = { math.floor(at.X * 10) / 10, math.floor(at.Y * 10) / 10, math.floor(at.Z * 10) / 10 }
end

local function followCount(p, except)
	local n = 0
	for _, r in ipairs(p.recruits or {}) do
		if r ~= except and r.order == "follow" then
			n += 1
		end
	end
	return n
end

-- ===== CR2: Lookout, Boarding Party (docs/Plan-CrewOrders.md sec 4) =====
local LOOK = Recruits.Lookout
local BOARD = Recruits.Boarding
local lookoutAt = setmetatable({}, weak) -- player -> os.clock() of the next scan
local called = setmetatable({}, weak) -- player -> { [contact key] = os.clock() }

-- "off the port bow" etc.: where `pos` lies seen from the ship (root LookVector = the bow)
local function bearing(ship, pos)
	local l = ship.root.CFrame:PointToObjectSpace(pos)
	local a = math.deg(math.atan2(l.X, -l.Z))
	local side = a < 0 and "port" or "starboard"
	a = math.abs(a)
	if a < 20 then
		return "dead ahead"
	elseif a > 160 then
		return "astern"
	elseif a < 70 then
		return "off the " .. side .. " bow"
	elseif a < 110 then
		return "on the " .. side .. " beam"
	end
	return "off the " .. side .. " quarter"
end
RS.Bearing = bearing

local KIND_TEXT = { ship = "Sail ho! ", beast = "Something big in the water! ", storm = "Storm brewing! " }
function lookoutTick(player, ship, now)
	local r = ship.lookout
	if not r or now < (lookoutAt[player] or 0) then
		return
	end
	lookoutAt[player] = now + LOOK.Every
	local range = LOOK.Range + LOOK.RangePerStar * ((r.stars or 1) - 1)
	local seen = called[player] or {}
	called[player] = seen
	local n = 0
	for _, c in ipairs(R.ShipService.LookoutScan(ship, range)) do
		local d = ((c.pos - ship.root.Position) * Vector3.new(1, 0, 1)).Magnitude - (c.r or 0)
		if n < 2 and d > LOOK.Near and now - (seen[c.key] or -math.huge) >= LOOK.Repeat then
			seen[c.key] = now
			n += 1
			local text = KIND_TEXT[c.kind] .. c.name .. " " .. bearing(ship, c.pos) .. ", " .. math.floor(d) .. " studs"
			R.PlayerService.Notify(player, "🔭 " .. r.name .. ": " .. text, c.kind == "storm" and "info" or "bad")
			Net.Push(player, "Lookout", { part = c.part, pos = c.pos, kind = c.kind, text = c.name, t = LOOK.MarkFor })
			local m = modelOf(player, r.seed)
			if m then
				RS.SayOver(m, "🔭 " .. KIND_TEXT[c.kind], Color3.fromRGB(255, 230, 150))
			end
		end
	end
end

function endBoarding(player, text, kind)
	local st = boarding[player]
	if not st then
		return
	end
	boarding[player] = nil
	R.ShipService.BoardersOff(st.enemy, player)
	local ship = R.ShipService.GetShipOf(player)
	if ship then
		ship.crewSig = nil -- they stand at their posts again
	end
	if text then
		R.PlayerService.Notify(player, text, kind or "info")
	end
end
RS.EndBoarding = endBoarding

local function boardCallbacks(player)
	local cb = {}
	function cb.down(b)
		local v = vitals[player] and vitals[player][b.seed]
		return v ~= nil and os.clock() < v.downUntil
	end
	function cb.strike(b, mob)
		local atk = crewAtk(player, b.r) * BOARD.AtkK
		task.delay(0.2, function()
			if not mob.dead then
				R.MonsterService.Damage(mob, (Formulas.Damage(atk, mob.def.def or 0, 1, 5)), player, false)
			end
		end)
		local v = vitalOf(player, b.r)
		v.lastFight = os.clock()
	end
	function cb.hurt(b, mob)
		local lvl = player:GetAttribute("Level") or 1
		local def = CREW.DefBase + lvl * CREW.DefPerLevel
		local f = { model = b.fig, pos = b.fig.PrimaryPart and b.fig.PrimaryPart.Position or Vector3.zero, r = b.r, boarder = true }
		hurtCrew(player, f, vitalOf(player, b.r), (Formulas.Damage(mob.def.atk, def, 1, 0)))
	end
	return cb
end

function boardTick(player, ship, now)
	local st = boarding[player]
	if not st then
		return
	end
	local enemy = st.enemy
	if not enemy.root or not enemy.root.Parent or enemy.sinking then
		return endBoarding(player, "⚔️ She's going down! The boarders swim back aboard", "info")
	end
	if enemy.yielded then
		return endBoarding(player, "⚔️ The boarders come back aboard", "good")
	end
	if not ship or ship.sinking or not ship.root or ((ship.root.Position - enemy.root.Position) * Vector3.new(1, 0, 1)).Magnitude > BOARD.Return then
		return endBoarding(player, "⚔️ Your ship left them behind: the boarders swim back", "bad")
	end
	local standing = 0
	for seed, b in pairs(st.units) do
		local v = vitals[player] and vitals[player][seed]
		if v and now < v.downUntil then
			R.ShipService.BoardersOff(enemy, player, seed) -- knocked out: dragged back to your ship
			st.units[seed] = nil
			ship.crewSig = nil
		elseif b.fig.Parent then
			standing += 1
		end
	end
	if standing == 0 then
		return endBoarding(player, "⚔️ The boarding party was beaten back!", "bad")
	end
	if R.ShipService.CrewLeft(enemy) == 0 then
		R.ShipService.StrikeColours(enemy)
		task.defer(RS.Ideal, player, "Boarding")
		return endBoarding(player, "⚔️ Your boarders took her! She strikes her colours", "good")
	end
end

-- CrewBoard request: { cmd = "board" | "recall" }
local function boardOrder(player, data)
	local cmd = type(data) == "table" and data.cmd
	if cmd == "recall" then
		if not boarding[player] then
			return false, "No boarding party is across"
		end
		endBoarding(player, "⚔️ Boarders, back aboard!", "info")
		return true
	elseif cmd ~= "board" then
		return false
	end
	if boarding[player] then
		return false, "The boarding party is already across"
	end
	local ship = R.ShipService.GetShipOf(player)
	if not ship or not R.ShipService.IsAboard(player, ship) then
		return false, "Be aboard your ship to order a boarding"
	end
	if mutiny[player] then
		return false, "Not with a mutiny on deck!"
	end
	local list = {}
	for _, r in ipairs((RS.Aboard(player, true))) do
		if r.post == "boarding" then
			table.insert(list, r)
		end
	end
	if #list == 0 then
		return false, "Nobody is posted to the boarding party (Sailors: POST -> BOARDING)"
	end
	local enemy, why = R.ShipService.BoardTarget(player)
	if not enemy then
		return false, why
	end
	local units = R.ShipService.BoardersOn(enemy, player, list, boardCallbacks(player))
	if #units == 0 then
		return false
	end
	local st = { enemy = enemy, units = {} }
	for _, b in ipairs(units) do
		st.units[b.seed] = b
	end
	boarding[player] = st
	ship.crewSig = nil
	Net.FX("Miss", { pos = enemy.root.Position + Vector3.new(0, 14, 0), text = "BOARD!", color = Color3.fromRGB(255, 200, 90) }, enemy.root.Position, 500)
	return true, "⚔️ Boarders away! (" .. #units .. ")"
end

-- ===== CR3: errands (real time; they come back even while you are offline: the next login settles it) =====
local errandAt = setmetatable({}, weak)

-- a Scout errand charts the first island along the route you do not know yet
local function scoutIsland(p)
	for _, isl in ipairs(Islands.Route or {}) do
		if not Charts.Known(isl.id, p.unlocked, p.quest and p.quest.step, p.scouted) then
			return isl
		end
	end
	return nil
end

local function errandReturn(player, p, r)
	local e = r.errand
	local def = Recruits.Errands[e.kind]
	local units = Recruits.ErrandUnits(r, e.kind, e.mins)
	local got = {}
	if def.loot then
		for _, l in ipairs(def.loot) do
			local n = math.floor(l.per * units + math.random())
			if n > 0 and R.InventoryService.AddItem(player, l.id, n) then
				local idef = ItemDB.Get(l.id)
				table.insert(got, n .. " " .. (idef and idef.name or l.id))
			end
		end
	end
	if def.coins then
		local c = math.floor(def.coins * units)
		if c > 0 then
			R.PlayerService.AddBeli(player, c)
			table.insert(got, c .. " coins")
		end
	end
	if e.kind == "scout" then
		local ch = math.min(1, (def.chance[e.mins] or 0.4) + def.chancePerStar * ((r.stars or 1) - 1))
		local isl = math.random() < ch and scoutIsland(p)
		if isl then
			p.scouted = type(p.scouted) == "table" and p.scouted or {}
			p.scouted[isl.id] = true
			table.insert(got, "charted " .. isl.name)
		end
	end
	if Recruits.ErrandIdeal[e.kind] == Recruits.IdealOf(r) then
		RS.Loyalty(player, r, Recruits.ErrandLike)
	end
	-- back to what they did before (Follow only if there is room)
	local back = e.from
	if back == "follow" and followCount(p, r) >= CREW.Follow then
		back = "guard"
	end
	r.order = (back == "follow" or back == "guard" or back == "rest") and back or "guard"
	r.errand = nil
	R.PlayerService.MarkDirty(player)
	R.PlayerService.Notify(player, def.icon .. " " .. r.name .. " is back from " .. def.label:lower() .. ": "
		.. (#got > 0 and table.concat(got, ", ") or "came back empty-handed"), #got > 0 and "good" or "info")
end

function errandTick(player, p, now)
	if now < (errandAt[player] or 0) then
		return
	end
	errandAt[player] = now + 2
	local t = os.time()
	for _, r in ipairs(p.recruits or {}) do
		if r.order == "errand" and r.errand and t >= r.errand.endsAt then
			local ok, err = pcall(errandReturn, player, p, r)
			if not ok then
				warn("[RecruitService] errand:", err)
				r.order, r.errand = "guard", nil
			end
		end
	end
end

-- CrewErrand request: { seed, kind, mins } sends a sailor off; { seed, cmd = "recall" } calls them back early (no loot)
local function errandOrder(player, data)
	local p = R.DataService.Get(player)
	normalize(p)
	local r = type(data) == "table" and recruitOf(p, data.seed)
	if not r then
		return false
	end
	if data.cmd == "recall" then
		if r.order ~= "errand" then
			return false
		end
		r.order = (r.errand and r.errand.from == "rest") and "rest" or "guard"
		r.errand = nil
		R.PlayerService.MarkDirty(player)
		return true, r.name .. " drops the errand and comes back (nothing brought)"
	end
	local def = Recruits.Errands[data.kind]
	local mins = tonumber(data.mins)
	if not def or not mins or not table.find(Recruits.ErrandTimes, mins) then
		return false
	end
	if r.order == "errand" then
		return false, r.name .. " is already out on an errand"
	end
	if Recruits.LoyaltyOf(r) < Recruits.ErrandRefuse then
		return false, r.name .. " won't run errands for you (loyalty too low)"
	end
	local v = vitalOf(player, r)
	if os.clock() < v.downUntil then
		return false, r.name .. " is knocked out"
	end
	if boarding[player] and boarding[player].units[r.seed] then
		return false, r.name .. " is across with the boarding party"
	end
	if data.kind == "scout" and not scoutIsland(p) then
		return false, "There is nothing left to chart"
	end
	r.errand = { kind = data.kind, mins = mins, endsAt = os.time() + mins * 60, from = r.order }
	r.order = "errand"
	r.holdAt = nil
	R.PlayerService.MarkDirty(player)
	return true, def.icon .. " " .. r.name .. " sets off to " .. def.label:lower() .. " (" .. mins .. " min)"
end

local ORDER_TEXT = { follow = "follows you", guard = "guards your ship", hold = "holds that spot", rest = "rests at the tavern", errand = "is out on an errand" }

-- what the Sailors window shows: every sailor with order, stance, HP and where they are now
local function status(player)
	local p = R.DataService.Get(player)
	normalize(p)
	local ship = R.ShipService.GetShipOf(player)
	local out = {}
	for _, r in ipairs(p.recruits or {}) do
		local v = vitalOf(player, r)
		local down = os.clock() < v.downUntil
		local f = followers[player] and followers[player][r.seed]
		if f and r.order ~= "follow" and r.order ~= "hold" then
			f = nil -- (just ordered away: the land unit leaves on the next follow tick)
		end
		local where
		local errand
		if r.order == "errand" and r.errand then
			local e = Recruits.Errands[r.errand.kind]
			errand = { kind = r.errand.kind, mins = r.errand.mins, left = math.max(0, r.errand.endsAt - os.time()) }
			where = (e and e.label or "Errand") .. ": back in " .. math.ceil(errand.left / 60) .. " min"
		elseif boarding[player] and boarding[player].units[r.seed] then
			where = "Across with the boarding party!"
		elseif r.order == "rest" then
			where = "Resting at the tavern"
		elseif down then
			where = "Knocked out (" .. math.ceil(v.downUntil - os.clock()) .. " s)"
		elseif f then
			where = r.order == "hold" and "Holding a spot" or "Following you"
		elseif deck[player] and deck[player][r.seed] then
			where = "Aboard your ship"
		elseif r.order == "guard" then
			where = ship and "Below deck" or "Waits for your ship"
		elseif r.order == "hold" then
			where = "Holding a spot (far away)"
		else
			where = "Waits for you ashore"
		end
		table.insert(out, {
			seed = r.seed, name = r.name, race = r.race, prof = r.prof, stars = r.stars, skill = r.skill, trait = r.trait,
			order = r.order, stance = r.stance, hp = math.floor(v.hp), max = v.max, down = down, where = where,
			loyalty = Recruits.LoyaltyOf(r), ideal = Recruits.IdealOf(r), fav = Recruits.FavDish(r), variant = r.variant,
			look = Recruits.Look(r), -- N6: the Sailors window draws their face (Look walks pairs: server only)
			model = f and f.model or nil,
			post = r.post or "auto", errand = errand, -- CR2 / CR3
		})
	end
	local guards = ship and #RS.Aboard(player, false) or 0
	local aboard = ship and R.ShipService.IsAboard(player, ship) or false
	-- N6 (owner): Crew Contracts in the bag show in the Sailors window too, as cards with the sailor's face
	local contracts = {}
	for _, e in ipairs(p.inventory or {}) do
		local r = e.id == "CrewContract" and e.recruit
		if Recruits.ValidRecord(r) then
			local mine = r.from == player.UserId
			table.insert(contracts, {
				uid = e.uid, seed = r.seed, name = r.name, race = r.race, variant = r.variant, prof = r.prof, stars = r.stars,
				skill = r.skill, trait = r.trait, ideal = Recruits.IdealOf(r), fav = Recruits.FavDish(r), look = Recruits.Look(r),
				loyalty = mine and Recruits.LoyaltyOf(r) or Recruits.Loyalty.ContractStart, mine = mine,
			})
		end
	end
	-- N7: the saved consort fleet (captain, Ideal, loyalty; an instigator is never shown as one)
	local fleet = {}
	for _, rec in ipairs(type(p.fleet) == "table" and p.fleet or {}) do
		local ideal = Recruits.FleetIdeal(rec.seed)
		table.insert(fleet, { seed = rec.seed, name = tostring(rec.name), captain = Recruits.FleetCaptain(rec.seed), ideal = ideal,
			icon = Recruits.Ideals[ideal].icon, like = Recruits.Ideals[ideal].like, hate = Recruits.Ideals[ideal].hate,
			loyalty = math.floor(tonumber(rec.loyalty) or Recruits.Fleet.Start) })
	end
	return { cap = CREW.Follow, list = out, ship = ship ~= nil, guards = guards, aboard = aboard, contracts = contracts, fleet = fleet,
		hull = ship and ship.maxHp and math.floor(100 * math.max(0, ship.hp) / math.max(1, ship.maxHp)) or nil,
		helm = R.ShipService.HelmInfo(player), boarding = boarding[player] ~= nil, -- CR2
		lookout = ship and ship.lookout and ship.lookout.name or nil }
end

local function bindOrders()
	Net.Handle("CrewStatus", function(player)
		return true, nil, status(player)
	end, 0.4)

	Net.Handle("CrewOrder", function(player, data)
		local p = R.DataService.Get(player)
		normalize(p)
		local r = recruitOf(p, data.seed)
		local order = data.order
		if not r or type(order) ~= "string" or not ORDERS[order] or order == "errand" then
			return false
		end
		if r.order == "errand" then
			return false, r.name .. " is out on an errand (RECALL them first)"
		end
		if order == "follow" and r.order ~= "follow" and followCount(p, r) >= CREW.Follow then
			return false, "Only " .. CREW.Follow .. " sailors can follow you. Set one of them to Guard Ship or Rest first."
		end
		if order == "hold" then
			local at = holdSpot(player, data.pos)
			if not at then
				return false, "Stand on solid ground to pick a spot"
			end
			setHold(r, at)
		else
			r.order = order
			r.holdAt = nil
		end
		R.PlayerService.MarkDirty(player)
		return true, r.name .. " " .. ORDER_TEXT[r.order], status(player)
	end, 0.25)

	-- CR2: where a sailor stands on your ship (Config/Recruits R.Posts); Helmsman / Lookout move the one there before
	Net.Handle("CrewPost", function(player, data)
		local p = R.DataService.Get(player)
		normalize(p)
		local r = recruitOf(p, data.seed)
		local post = data.post
		if not r or type(post) ~= "string" or not Recruits.Posts[post] then
			return false
		end
		local moved
		if Recruits.Posts[post].one then
			for _, o in ipairs(p.recruits) do
				if o ~= r and o.post == post then
					o.post = "auto"
					moved = o.name
				end
			end
		end
		r.post = post
		R.PlayerService.MarkDirty(player)
		local ship = R.ShipService.GetShipOf(player)
		if ship then
			ship.crewSig = nil
		end
		local info = Recruits.Posts[post]
		return true, r.name .. ": " .. info.label .. (moved and (" (" .. moved .. " goes back to AUTO)") or ""), status(player)
	end, 0.25)

	Net.Handle("CrewBoard", function(player, data)
		local ok, text = boardOrder(player, data)
		return ok, text, status(player)
	end, 0.5)

	Net.Handle("HelmOrder", function(player, data)
		local ok, text = R.ShipService.HelmOrder(player, data)
		return ok, text, status(player)
	end, 0.3)

	-- CR3
	Net.Handle("CrewErrand", function(player, data)
		local ok, text = errandOrder(player, data)
		return ok, text, status(player)
	end, 0.3)

	Net.Handle("CrewStance", function(player, data)
		local p = R.DataService.Get(player)
		normalize(p)
		local r = recruitOf(p, data.seed)
		if not r or type(data.stance) ~= "string" or not STANCES[data.stance] then
			return false
		end
		r.stance = data.stance
		R.PlayerService.MarkDirty(player)
		return true, nil, status(player)
	end, 0.25)

	Net.Handle("CrewCommand", function(player, data)
		local p = R.DataService.Get(player)
		normalize(p)
		local cmd = data.cmd
		local root = R.PlayerService.Root(player)
		if type(cmd) ~= "string" or not root then
			return false
		end
		local now = os.clock()
		local mine = followers[player]
		if cmd == "attack" then
			local mob = R.MonsterService.FromInstance(data.target)
			if mob and (mob.dead or not mob.root or Reach.Gap(root.Position, mob.model) > CREW.FightRadius * 2) then
				mob = nil
			end
			if not mob then
				-- no valid pick: the nearest monster the captain fights or has hit
				local bestD = math.huge
				for _, m in ipairs(R.MonsterService.InRadius(root.Position, CREW.FightRadius)) do
					if m.root and (m.target == player or (m.damageBy and (m.damageBy[player] or 0) > 0)) then
						local d = (m.root.Position - root.Position).Magnitude
						if d < bestD then
							mob, bestD = m, d
						end
					end
				end
			end
			local pl = typeof(data.target) == "Instance" and Players:GetPlayerFromCharacter(data.target) or nil
			if not mob and pl and pl ~= player and R.PvPService.CanFight(player, pl) then
				grudge[player] = { pl = pl, untilT = now + CREW.FocusTime }
				calmUntil[player] = nil
				fallUntil[player] = nil
				return true, "Crew: get " .. pl.DisplayName .. "!"
			end
			if not mob then
				return false, "No target: hit or point at a monster first"
			end
			focus[player] = { mob = mob, untilT = now + CREW.FocusTime }
			calmUntil[player] = nil
			fallUntil[player] = nil
			return true, "Crew: attack!"
		elseif cmd == "fallback" then
			fallUntil[player] = now + CREW.FallBackTime
			focus[player] = nil
			grudge[player] = nil
			return true, "Crew: fall back!"
		elseif cmd == "standdown" then
			calmUntil[player] = now + CREW.StandDownTime
			focus[player] = nil
			grudge[player] = nil
			return true, "Crew: stand down (" .. CREW.StandDownTime .. " s)"
		elseif cmd == "helpup" then
			local any = false
			for _, f in pairs(mine or {}) do
				local v = vitals[player] and vitals[player][f.r.seed]
				any = any or (v ~= nil and now < v.downUntil)
			end
			if not any then
				return false, "Nobody is knocked out"
			end
			helpUntil[player] = now + CREW.HelpTime
			return true, "Crew: help them up!"
		elseif cmd == "hold" then
			local at = holdSpot(player, data.pos)
			if not at then
				return false, "Stand on solid ground to pick a spot"
			end
			local n = 0
			for _, r in ipairs(p.recruits or {}) do
				if r.order == "follow" then
					setHold(r, at)
					n += 1
				end
			end
			if n == 0 then
				return false, "Nobody is following you"
			end
			R.PlayerService.MarkDirty(player)
			return true, "Crew: hold here! (" .. n .. ")"
		end
		return false
	end, 0.3)
end

function RS.Start()
	bindOrders() -- CR1 CrewStatus / CrewOrder / CrewStance / CrewCommand
	-- N7: QUELL button (ship card / mutiny bar); a captain who logs off mid-mutiny leaves no mutineers behind
	Net.Handle("MutinyQuell", function(player)
		local ok, msg = RS.Quell(player)
		return { ok = ok, msg = msg }
	end, 1)
	Players.PlayerRemoving:Connect(function(player)
		local st = mutiny[player]
		if st then
			st.over = true
			for _, mob in pairs(st.mobs) do
				if not mob.dead then
					R.MonsterService.Vanish(mob)
				end
			end
			if st.ship then
				st.ship.mutiny = nil
				pcall(R.ShipService.MutineersOff, st.ship)
			end
			mutiny[player] = nil
		end
	end)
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
				local rec = table.clone(r)
				rec.from = player.UserId -- N6: signed back by the same captain = loyalty kept
				rec.loyalty = Recruits.LoyaltyOf(r)
				p.inventory[#p.inventory].recruit = rec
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
		local rec = Recruits.Record(r)
		-- N6: a sailor sold on starts over with the new captain; your own contract keeps their loyalty
		rec.loyalty = (r.from == player.UserId and Recruits.LoyaltyOf(r)) or Recruits.Loyalty.ContractStart
		table.insert(p.recruits, rec)
		p.crew += 1
		player:SetAttribute("Crew", p.crew)
		R.PlayerService.MarkDirty(player)
		return true, r.name .. " joined your crew!"
	end, 0.5)
end

return RS
