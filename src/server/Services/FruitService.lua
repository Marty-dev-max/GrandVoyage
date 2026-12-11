-- FruitService: Cursed Fruits (Config/Fruits). Drops, the natural fruit spawn, eating, Fruit Mastery and Seastone.
-- Uneaten fruits are normal inventory items ("Fruit_<id>") so they can be stored, traded and sold in stalls.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local EAT_SECONDS = Fruits.EatSeconds or 2.9
local Islands = require(Shared.Config.Islands)
local Rarity = require(Shared.Modules.Rarity)
local Formulas = require(Shared.Modules.Formulas)
local ItemDB = require(Shared.Modules.ItemDB)
local Net = require(Shared.Modules.Net)

local FS = {}
local R
local M = Fruits.Mastery

local function profile(player)
	return R.PlayerService.Profile(player)
end

-- ===== mastery =====
function FS.NeedFor(level)
	return Fruits.NeedFor(level)
end

-- 0.1.221 Fruits v3 F2: an older save keeps what it had open under the old table (skill 3 at Mastery 25, the Space
-- passive from Mastery 1); every fruit keeps its own Mastery on a shelf (p.fruitShelf[id]) when you eat another
-- 0.1.366 (SaveVersion 4, Bounce v2): Balloon Body left the Bounce kit and Bounce Axe took its Mastery 35 slot. An
-- unlock the old save kept for Balloon carries over to the Axe, and the Fruit Points spent on Balloon's Skill Tree
-- nodes come back (the Axe starts with none; node M cost 2, the rest 1, as Config/SkillTree). Old ids never stay.
local function bounceV2(f)
	if f.id ~= "Bounce" then
		return
	end
	if type(f.keep) == "table" and f.keep.F_BalloonBody then
		f.keep.F_BalloonBody = nil
		f.keep.F_BounceAxe = true
	end
	if type(f.nodes) == "table" and type(f.nodes.F_BalloonBody) == "table" then
		local refund = 0
		for id, on in pairs(f.nodes.F_BalloonBody) do
			if on then
				refund += id == "M" and 2 or 1
			end
		end
		f.nodes.F_BalloonBody = nil
		f.spent = math.max(0, (f.spent or 0) - refund)
	end
end
FS.BounceV2 = bounceV2 -- (tools/test.luau)

local function migrate(p)
	local f = p.fruit
	if f and (f.v or 1) < M.SaveVersion then
		if (f.v or 1) < 3 then
			f.keep = type(f.keep) == "table" and f.keep or {}
			local def = Fruits.ById[f.id]
			for _, s in ipairs(def and def.skills or {}) do
				if s.mastery == 30 and (f.mastery or 0) >= 25 then
					f.keep[s.id] = true
				end
			end
			f.keep.Space = true
		end
		bounceV2(f)
		f.v = M.SaveVersion
	end
end
FS.Migrate = migrate

local function setAttrs(player, p)
	migrate(p)
	player:SetAttribute("Fruit", p.fruit and p.fruit.id or nil)
	player:SetAttribute("FruitMastery", p.fruit and p.fruit.mastery or nil)
	player:SetAttribute("FruitExp", p.fruit and math.floor(p.fruit.exp or 0) or nil) -- the HUD Mastery gauge
	player:SetAttribute("FruitSpace", (p.fruit and Fruits.SkillOpen(p.fruit, "Space")) or nil) -- clients gate the Space passive
	player:SetAttribute("FruitPoints", p.fruit and Fruits.FruitPoints(p.fruit) or nil) -- 0.1.222: the Skills badge counts them
	-- 0.1.234 F5a Sea's Favor: an old save that ever ate a fruit (held or shelved) lost it already
	if p.seaFavor == nil and (p.fruit or (type(p.fruitShelf) == "table" and next(p.fruitShelf))) then
		p.seaFavor = false
	end
	player:SetAttribute("SeaFavor", Fruits.HasFavor(p) or nil) -- Swim / Stamina / Panels read it
end
FS.SetAttributes = setAttrs

-- put the current fruit's progress on the shelf (it comes back if you eat that fruit again)
local function shelve(p)
	if p.fruit and p.fruit.id then
		p.fruitShelf = type(p.fruitShelf) == "table" and p.fruitShelf or {}
		p.fruitShelf[p.fruit.id] = p.fruit
	end
end

-- dev / testing: lose the fruit power (skills leave the bar), back to a normal swimmer
function FS.RemoveFruit(player)
	local p = R.PlayerService.Profile(player)
	if not p or not p.fruit then
		return false
	end
	R.PlayerService.BarRemoveIf(p, function(id)
		return string.match(id, "^F_") ~= nil
	end)
	shelve(p) -- 0.1.221: its Mastery waits on the shelf
	p.fruit = nil
	setAttrs(player, p)
	R.PlayerService.Recompute(player)
	R.PlayerService.MarkDirty(player)
	return true
end

local function unlockedSkills(p)
	local out = {}
	local def = p.fruit and Fruits.ById[p.fruit.id]
	if def then
		for _, s in ipairs(def.skills) do
			if Fruits.SkillOpen(p.fruit, s) then
				table.insert(out, s)
			end
		end
	end
	return out
end

local function addToBar(p)
	for _, s in ipairs(unlockedSkills(p)) do
		R.PlayerService.BarAdd(p, s.id)
	end
end

function FS.GainMastery(player, amount)
	local p = profile(player)
	if not p or not p.fruit then
		return
	end
	local f = p.fruit
	if f.mastery >= M.Max then
		return
	end
	f.exp += amount
	local leveled = false
	while f.mastery < M.Max and f.exp >= FS.NeedFor(f.mastery) do
		f.exp -= FS.NeedFor(f.mastery)
		f.mastery += 1
		leveled = true
		local def = Fruits.ById[f.id]
		for _, s in ipairs(def.skills) do
			if s.mastery == f.mastery and not (f.keep and f.keep[s.id]) then
				Net.Push(player, "Banner", { title = "New Fruit Skill!", subtitle = s.name .. "  •  " .. def.name })
			end
		end
		if f.mastery == M.SpaceAt and not (f.keep and f.keep.Space) then
			Net.Push(player, "Banner", { title = "Fruit Power Unlocked!", subtitle = "Space passive  •  " .. def.name })
		end
	end
	if leveled then
		addToBar(p)
		Net.Push(player, "Toast", { text = "Fruit Mastery Lv." .. f.mastery, kind = "good" })
	end
	setAttrs(player, p) -- every gain: the HUD gauge fills live (FruitExp)
	R.PlayerService.MarkDirty(player)
end

-- Skill level used by CombatService for a fruit skill, or nil (with a reason) if it cannot be used now
function FS.SkillLevel(player, skill)
	local p = profile(player)
	if not p or not p.fruit or p.fruit.id ~= skill.fruit then
		return nil, "You have not eaten that fruit"
	end
	if not Fruits.SkillOpen(p.fruit, skill) then
		return nil, "Needs Fruit Mastery " .. skill.mastery
	end
	if (player:GetAttribute("SeastoneUntil") or 0) > os.clock() then
		return nil, "Seastone! Your fruit powers are sealed"
	end
	-- mastery adds damage: +1% per level (mult is scaled by CombatService with 1 + 0.1 * (lv - 1))
	return 1 + p.fruit.mastery * M.DamagePerLevel * 10
end

function FS.CanSlot(p, skillId)
	for _, s in ipairs(unlockedSkills(p)) do
		if s.id == skillId then
			return true
		end
	end
	return false
end

local lastCast = {}
local castHits = {} -- 0.1.221: landed hits that paid EXP since the last cast
function FS.OnCast(player)
	lastCast[player] = os.clock()
	castHits[player] = 0 -- 0.1.221 F2: casting gives nothing by itself, the hits that land do (FS.OnHit)
	R.QuestService.Event(player, "FruitSkill")
end
Players.PlayerRemoving:Connect(function(player)
	lastCast[player], castHits[player] = nil, nil
end)

-- a fruit skill landed on a target: kind = "mob" / "boss" / "player", gap = your level - the monster's
function FS.OnHit(player, kind, gap)
	if not lastCast[player] or os.clock() - lastCast[player] > 6 or (castHits[player] or 0) >= M.HitsPerCast then
		return
	end
	castHits[player] = (castHits[player] or 0) + 1
	FS.GainMastery(player, Fruits.HitExp(kind, gap))
end

-- kills count toward mastery if a fruit skill was used in the last 4 seconds
function FS.OnKill(player)
	if lastCast[player] and os.clock() - lastCast[player] < 4 then
		FS.GainMastery(player, M.ExpPerKill)
	end
end

-- 0.1.238 F5a-2: what Seastone a player carries. seal = { chance, seconds } of the best equipped piece (a non-Marine
-- capped at Fruits.Seastone.Anyone, owner answer 8); edge = the weapon in hand passes Logia bodies (a Seastone Edge,
-- or the Jitte); pierce = it passes EVERY fruit body (the Seastone Jitte). Fruit users get none of it (0.1.253: they may hold the Jitte, but it is a plain baton in their hand).
function FS.SeastoneOf(player)
	local p = R.PlayerService.Profile(player)
	local out = { seal = nil, edge = false, pierce = false }
	if not p or p.fruit then
		return out
	end
	local chance, seconds = 0, 0
	for slot, uid in pairs(p.equipment or {}) do
		local entry = Formulas.FindItem(p, uid)
		local def = entry and ItemDB.ForEntry(entry)
		if def then
			if def.seastone and def.seastone[1] > chance then
				chance, seconds = def.seastone[1], def.seastone[2]
			end
			if slot == "weapon" then
				out.pierce = def.seastonePierce == true
				out.edge = out.pierce or entry.seaEdge == true
			end
		end
	end
	if chance > 0 then
		if player:GetAttribute("Faction") ~= "Marine" then
			local cap = Fruits.Seastone.Anyone
			chance, seconds = math.min(chance, cap[1]), math.min(seconds, cap[2])
		end
		out.seal = { chance, seconds }
	end
	return out
end

-- PvP hits may seal a fruit user's powers if the attacker wears Seastone gear (v0.24.14 Marines only; 0.1.238 anyone
-- without a fruit, Marines stronger: FS.SeastoneOf)
function FS.TrySeastone(attacker, victim)
	if not victim:GetAttribute("Fruit") then
		return
	end
	local seal = FS.SeastoneOf(attacker).seal
	local chance, seconds = seal and seal[1] or 0, seal and seal[2] or 0
	if chance > 0 and math.random() < chance and (victim:GetAttribute("SeastoneUntil") or 0) < os.clock() then
		victim:SetAttribute("SeastoneUntil", os.clock() + seconds)
		Net.Push(victim, "Toast", { text = "⛓️ Seastone! Fruit powers sealed for " .. seconds .. "s", kind = "bad" })
		Net.Push(attacker, "Toast", { text = "⛓️ Seastone sealed " .. victim.DisplayName .. "'s fruit for " .. seconds .. "s", kind = "good" })
		Net.FX("SeastoneSeal", { char = victim.Character, seconds = seconds }, R.PlayerService.Root(victim) and R.PlayerService.Root(victim).Position, 200)
	end
end

-- ===== drops =====
local function pickFruit()
	local total = 0
	for _, f in ipairs(Fruits.List) do
		total += f.weight
	end
	local r = math.random() * total
	for _, f in ipairs(Fruits.List) do
		r -= f.weight
		if r <= 0 then
			return f
		end
	end
	return Fruits.List[#Fruits.List]
end

function FS.Give(player, f, source)
	R.InventoryService.AddItem(player, "Fruit_" .. f.id, 1)
	Net.Push(player, "Loot", { items = { { id = "Fruit_" .. f.id, qty = 1 } } })
	Net.Push(player, "Banner", { title = SN.Text("Cursed Fruit!"), subtitle = f.name })
	if Rarity.Get(f.rarity).rank >= Fruits.Drops.AnnounceRank then
		Net.PushAll("Announce", { text = "🍎 " .. player.DisplayName .. " found the " .. f.name .. " (" .. source .. ")!", rarity = f.rarity })
	end
end

-- chance roll; returns true if a fruit dropped
function FS.RollDrop(player, chance, source)
	if math.random() >= chance then
		return false
	end
	FS.Give(player, pickFruit(), source or "drop")
	return true
end

-- ===== natural spawn: a glowing fruit appears on a random island =====
local spawned
local function fruitModel(f, pos)
	local m = Instance.new("Model")
	m.Name = "CursedFruit"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(2.4, 2.4, 2.4)
	body.Color = f.color
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CFrame = CFrame.new(pos + Vector3.new(0, 1.6, 0))
	body.Parent = m
	-- real Blender model (AssetService) when loaded; the ball stays as an invisible anchor for the prompt and light
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local custom = assets and assets:FindFirstChild("Fruits") and assets.Fruits:FindFirstChild(f.id)
	if custom then
		body.Transparency = 1
		local c = custom:Clone()
		c:PivotTo(body.CFrame)
		for _, p in ipairs(c:GetChildren()) do
			p.Parent = m
		end
		c:Destroy()
	else
		-- swirl rings: the classic "cursed fruit" look
		for i = -1, 1 do
			local ring = Instance.new("Part")
			ring.Shape = Enum.PartType.Cylinder
			ring.Size = Vector3.new(0.25, 2.5 - math.abs(i) * 0.7, 2.5 - math.abs(i) * 0.7)
			ring.Color = f.swirl
			ring.Material = Enum.Material.Neon
			ring.Anchored = true
			ring.CanCollide = false
			ring.CFrame = body.CFrame * CFrame.new(0, i * 0.6, 0) * CFrame.Angles(0, 0, math.pi / 2)
			ring.Parent = m
		end
		local stem = Instance.new("Part")
		stem.Size = Vector3.new(0.25, 0.9, 0.25)
		stem.Color = Color3.fromRGB(70, 120, 50)
		stem.Anchored = true
		stem.CanCollide = false
		stem.CFrame = body.CFrame * CFrame.new(0, 1.5, 0) * CFrame.Angles(0, 0, 0.4)
		stem.Parent = m
	end
	-- v0.25.33 (owner: the light column was too much): the fruit is its own light source in its color, a few
	-- slow pixel sparks around it, no beam
	local light = Instance.new("PointLight")
	light.Color = f.color
	light.Range = 14
	light.Brightness = 3
	light.Shadows = true
	light.Parent = body
	local Tex = require(ReplicatedStorage.Shared.Config.Textures)
	local e = Instance.new("ParticleEmitter")
	e.Texture = Tex.px_square or ""
	e.Color = ColorSequence.new(f.color, f.swirl)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.8, 1.4)
	e.Speed = NumberRange.new(0.5, 1.5)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 1.5, 0)
	e.Rate = 6
	e.Parent = body
	m.PrimaryPart = body
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Pick up"
	prompt.ObjectText = "Strange Fruit"
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	m:SetAttribute("SpawnedAt", workspace:GetServerTimeNow()) -- client FruitAlert: the map-wide beacon runs ~1 min from here
	CollectionService:AddTag(m, "CursedFruit")
	m.Parent = workspace
	return m, prompt
end

local function groundAt(x, z)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { workspace:FindFirstChild("Monsters"), workspace:FindFirstChild("Ships") }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -400, 0), params)
	return hit and hit.Position.Y > 2 and hit.Position or nil
end

-- (Dev tab "spawnfruit" too: since v0.25.61 the tester is told only if they hold the Fruit Notifier, like everyone)
-- ===== Fruit Spots (0.1.228 Fruits v3 F4, docs/Plan-Fruits-v3.md sec 6) =====
-- Config/FruitSpots (tools/fruit_spots.luau: peak / tree / shore per island) + monster dens and grove hollows that
-- MobZones builds at server start (attr FruitSpot + SpotAt). One spot is picked per spawn; its ground is re-checked
-- with a ray, a spot without ground is skipped. Tavern keepers hint where (NT.Rumor -> FS.Rumor).
local FruitSpots = require(Shared.Config.FruitSpots)
local active -- { island, spot, hint words } while a spawned fruit is out
local function spotList()
	local list = {}
	for _, isl in ipairs(Islands.List) do
		local entry = FruitSpots[isl.id]
		for _, s in ipairs(entry and entry.spots or {}) do
			table.insert(list, { id = s.id, kind = s.kind, pos = s.pos, island = isl })
		end
	end
	for i, s in ipairs(FruitSpots.Extra or {}) do
		local isl = Islands.ById[s.island]
		if isl then
			table.insert(list, { id = "Extra_" .. i, kind = s.kind or "peak", pos = s.pos, island = isl })
		end
	end
	local zones = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("MobZones")
	for _, d in ipairs(zones and zones:GetChildren() or {}) do
		local kind, at = d:GetAttribute("FruitSpot"), d:GetAttribute("SpotAt")
		if kind and typeof(at) == "Vector3" and R.AffinityService then
			local isl = Islands.ById[R.AffinityService.IslandAt(at) or ""]
			if isl then
				table.insert(list, { id = kind .. "_" .. math.floor(at.X) .. "_" .. math.floor(at.Z), kind = kind, pos = at, island = isl })
			end
		end
	end
	return list
end
FS.SpotList = spotList

-- the ground under a spot (nil = gone: the map changed under it)
local function inProp(inst)
	local a = inst
	while a and a ~= workspace do
		if CollectionService:HasTag(a, "EnvProp") or CollectionService:HasTag(a, "Greenery") then
			return true
		end
		a = a.Parent
	end
	return false
end
-- the ground at or near a spot: straight under it first (a den roof is 6 up); else (0.1.235, Studio check: the
-- game builds its own coastlines, a few baked shore / tree spots stood over open water) look down from high up and
-- step toward the island middle until real ground above the sea turns up, skipping tree canopies
local function spotGround(pos, middle)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = { workspace:FindFirstChild("Monsters"), workspace:FindFirstChild("Ships") }
	for _, pl in ipairs(Players:GetPlayers()) do
		table.insert(skip, pl.Character)
	end
	params.FilterDescendantsInstances = skip
	params.RespectCanCollide = true
	local function good(hit)
		return hit and hit.Material ~= Enum.Material.Water and hit.Position.Y > 1.5
	end
	local hit = workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -12, 0), params)
	if good(hit) then
		return hit.Position
	end
	local flat = middle and Vector3.new(middle.X - pos.X, 0, middle.Z - pos.Z)
	local inward = flat and flat.Magnitude > 1 and flat.Unit or Vector3.zero
	for step = 0, 14 do
		local from = pos + inward * (step * 6) + Vector3.new(0, 80, 0)
		for _ = 1, 4 do
			local h = workspace:Raycast(from, Vector3.new(0, -160, 0), params)
			if not h then
				break
			end
			if inProp(h.Instance) then
				from = h.Position - Vector3.new(0, 0.2, 0) -- through the canopy
			elseif good(h) and h.Position.Y < pos.Y + 25 then
				return h.Position
			else
				break
			end
		end
	end
	return nil
end

local DIRS = { "east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east" }
local function compass(from, to)
	local d = to - from
	if Vector2.new(d.X, d.Z).Magnitude < 1 then
		return "middle"
	end
	-- +x = east, -z = north
	local a = math.atan2(d.Z, d.X)
	return DIRS[(math.floor(a / (math.pi / 4) + 0.5) % 8) + 1]
end

-- where the fruit is, in words: "on the lonely west beach of Conch Bay" (island = its name or "an island")
function FS.SpotWords(kind, dir, island)
	local W = Fruits.SpotWords[kind] or Fruits.SpotWords.peak
	return (string.gsub(string.gsub(W, "{dir}", dir), "{island}", island))
end

-- a tavern keeper's line about the fruit out there (nil = none): the place where it grows; the island by name
-- only if you charted it, else the direction from this island
function FS.Rumor(player, islandId)
	if not active or not active.model.Parent then
		return nil
	end
	local p = profile(player)
	local Charts = require(Shared.Modules.Charts)
	local isl = active.island
	local name
	if p and Charts.Known(isl.id, p.unlocked, p.quest and p.quest.step, p.scouted) then
		name = isl.name
	else
		local here = Islands.ById[islandId or ""]
		name = here and here ~= isl and ("an island to the " .. compass(Vector3.new(here.x, 0, here.z or 0), Vector3.new(isl.x, 0, isl.z or 0)))
			or "this island"
	end
	if isl.id == islandId then
		name = "this island"
	end
	local lines = Fruits.SpotRumor
	return string.format(lines[math.random(1, #lines)], FS.SpotWords(active.kind, active.dir, name))
end

-- withering: the last Drops.WitherFor seconds the fruit darkens, shrinks and its light sputters (FruitAlert flickers)
local function wither(m, f)
	m:SetAttribute("Withering", true)
	local body = m.PrimaryPart
	local light = body and body:FindFirstChildOfClass("PointLight")
	local dark = Color3.fromRGB(70, 50, 35)
	local start, scale0 = os.clock(), m:GetScale()
	local base = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			base[d] = d.Color
		end
	end
	while m.Parent do
		local t = math.clamp((os.clock() - start) / Fruits.Drops.WitherFor, 0, 1)
		for d, c in pairs(base) do
			if d.Parent then
				d.Color = c:Lerp(dark, t * 0.75)
			end
		end
		pcall(function()
			m:ScaleTo(scale0 * (1 - 0.3 * t))
		end)
		if light then
			light.Color = f.color:Lerp(dark, t * 0.6)
		end
		task.wait(1)
	end
end

-- spotId (Dev tab): that spot, else a random one; falls back to the old random island ground when no spot is left
function FS.SpawnTreeFruit(spotId)
	if spawned and spawned.Parent then
		spawned:Destroy()
	end
	local spots = spotList()
	local spot, pos
	for _ = 1, 12 do
		local s
		if spotId then
			for _, c in ipairs(spots) do
				if c.id == spotId then
					s = c
				end
			end
		elseif #spots > 0 then
			s = spots[math.random(1, #spots)]
		end
		local mid = s and (FruitSpots[s.island.id] and FruitSpots[s.island.id].center or Vector3.new(s.island.x, 0, s.island.z or 0))
		pos = s and spotGround(s.pos, mid)
		if pos or spotId then
			spot = s
			break
		end
	end
	local island = spot and spot.island or Islands.List[math.random(1, #Islands.List)]
	if not pos then
		spot = nil
		for _ = 1, 30 do
			local a, d = math.random() * math.pi * 2, island.radius * (0.25 + math.random() * 0.5)
			pos = groundAt(island.x + math.cos(a) * d, (island.z or 0) + math.sin(a) * d)
			if pos then
				break
			end
		end
	end
	if not pos then
		return nil
	end
	local f = pickFruit()
	local m, prompt = fruitModel(f, pos)
	spawned = m
	local centerAt = FruitSpots[island.id] and FruitSpots[island.id].center or Vector3.new(island.x, 0, island.z or 0)
	active = { model = m, island = island, kind = spot and spot.kind or "peak", dir = compass(centerAt, pos) }
	m:SetAttribute("SpotKind", active.kind)
	task.delay(math.max(0, Fruits.Drops.TreeLifetime - Fruits.Drops.WitherFor), function()
		if m.Parent then
			wither(m, f)
		end
	end)
	-- Fruit Notifier holders (Store) learn the island + get a marker and the narrator (FruitAlert); never which fruit
	-- v0.25.59 (owner): only Fruit Notifier holders are told (announce + FruitAlert); nobody else hears of it
	for _, pl in ipairs(game:GetService("Players"):GetPlayers()) do
		-- v0.25.61 (owner: the chat told the island to players without the Notifier): the Dev "spawnfruit" tester no
		-- longer counts as a holder; buy the Fruit Notifier to test the alert
		-- v0.25.62 (owner): everyone reads in the chat THAT a fruit appeared; only holders learn where (+ FruitAlert)
		if R.StoreService and R.StoreService.BoostActive(pl, "fruit") then
			Net.Push(pl, "Announce", { text = "📡 A strange fruit has appeared on " .. island.name .. "!", rarity = "Epic" })
			Net.Push(pl, "FruitSpawn", { knows = true, island = island.id, name = island.name, pos = m.PrimaryPart.Position, life = Fruits.Drops.TreeLifetime })
		else
			Net.Push(pl, "Announce", { text = "🍎 A strange fruit has appeared somewhere in the sea... tavern keepers may have heard where.", rarity = "Epic" })
		end
	end
	prompt.Triggered:Connect(function(player)
		local root = R.PlayerService.Root(player)
		if not m.Parent or not root or (root.Position - m.PrimaryPart.Position).Magnitude > 16 then
			return
		end
		m:Destroy()
		FS.Give(player, f, island.name)
	end)
	task.delay(Fruits.Drops.TreeLifetime, function()
		if m.Parent then
			m:Destroy()
		end
	end)
	return m, island, spot
end

-- ===== holding a fruit (v0.25.33, owner): Use in the Bag puts it in your right hand; a click then picks
-- Eat / Store (back in the bag) / Drop (on the ground; another player may take it only under the trade rules) =====
local function clearHeld(player)
	local char = player.Character
	if char then
		local old = char:FindFirstChild("HeldFruit")
		if old then
			old:Destroy()
		end
		char:SetAttribute("HeldFruit", nil)
	end
end
FS.ClearHeld = clearHeld

local function heldEntry(player, uid)
	local p = profile(player)
	local char = player.Character
	if not p or not char or char:GetAttribute("HeldFruit") ~= uid then
		return nil
	end
	local entry = Formulas.FindItem(p, uid)
	local fid = entry and string.match(entry.id, "^Fruit_(.+)$")
	return entry, fid and Fruits.ById[fid]
end

local function holdModel(f)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local custom = assets and assets:FindFirstChild("Fruits") and assets.Fruits:FindFirstChild(f.id)
	local m
	if custom then
		m = custom:Clone()
	else
		m = Instance.new("Model")
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(2, 2, 2)
		ball.Color = f.color
		ball.Parent = m
	end
	-- v0.25.59 (owner): held at the same size as the fruit lying on the ground (no more shrinking to 1.35 studs)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	return m
end

-- the fruit model gripped in the right fist (Hold, and the eating scene of 0.1.248)
local function putInHand(char, hand, f)
	local m = holdModel(f)
	-- v0.25.36 (owner): gripped in the fist from the side (the hand covers its back), not hung by the stem
	local _, size = m:GetBoundingBox()
	m:PivotTo(hand.CFrame * CFrame.new(0, -0.3, -(math.max(size.X, size.Z) * 0.45 + 0.1)))
	local main = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			local w = Instance.new("WeldConstraint")
			w.Part0 = hand
			w.Part1 = d
			w.Parent = d
		end
	end
	if main then
		local light = Instance.new("PointLight")
		light.Color = f.color
		light.Range = 6
		light.Brightness = 1.5
		light.Parent = main
	end
	m.Parent = char
	return m
end

function FS.Init(registry)
	R = registry
end

function FS.Start()
	-- v0.25.74: the flying state of a character (client Flight), so every client can dress it (Blaze fire limbs)
	Net.Handle("FlyState", function(player, data)
		local c = player.Character
		if c and type(data) == "table" then
			c:SetAttribute("Flying", data.on == true or nil)
		end
		return true
	end, 0.1)
	-- v0.25.84 Slick Skate: the client skates itself (it owns its physics); the attribute lets everyone else draw the
	-- streak of oil and only a Slick user can raise it
	Net.Handle("SkateState", function(player, data)
		local c = player.Character
		if c and type(data) == "table" then
			c:SetAttribute("Skating", (data.on == true and player:GetAttribute("Fruit") == "Slick" and player:GetAttribute("FruitSpace") == true) or nil)
		end
		return true
	end, 0.1)
	Players.PlayerRemoving:Connect(function(player)
		lastCast[player] = nil
	end)
	R.DataService.Loaded:Connect(function(player) -- v0.24.0: once a character slot is loaded (title menu)
		task.delay(3, function()
			local p = profile(player)
			if p then
				setAttrs(player, p)
			end
		end)
	end)
	Net.Handle("EatFruit", function(player, data)
		local p = profile(player)
		local entry = p and Formulas.FindItem(p, data.uid)
		local fid = entry and string.match(entry.id, "^Fruit_(.+)$")
		local f = fid and Fruits.ById[fid]
		if not f then
			return false, SN.Text("That is not a Cursed Fruit")
		end
		if player:GetAttribute("Vending") then
			return false, "Close your stall first"
		end
		-- 0.1.238 F5a-2: Seastone drains fruit users, so it must come off first
		for _, uid in pairs(p.equipment or {}) do
			if ItemDB.FruitBanned(Formulas.FindItem(p, uid)) then
				return false, "Take off your Seastone gear first: it drains fruit users"
			end
		end
		local old = p.fruit and Fruits.ById[p.fruit.id]
		R.InventoryService.RemoveUid(player, entry.uid, 1)
		-- the old fruit's power is gone for good; strip its skills from the bar
		if old then
			R.PlayerService.BarRemoveIf(p, function(id)
				return string.match(id, "^F_") ~= nil
			end)
		end
		clearHeld(player)
		-- 0.1.248 F7: the fruit sits in the right fist for the bites and chewing (Fruit_Eat clip), then it is gone
		local ec = player.Character
		local eh = ec and ec:FindFirstChild("RightHand")
		if eh then
			local em = putInHand(ec, eh, f)
			em.Name = "EatingFruit"
			task.delay(1.45, function()
				if em.Parent then
					em:Destroy()
				end
			end)
		end
		-- 0.1.221 F2 (owner: Mastery kept per fruit): the old fruit's progress goes on the shelf, and a fruit you had
		-- before comes back at the Mastery you left it
		shelve(p)
		local back = type(p.fruitShelf) == "table" and p.fruitShelf[f.id]
		if back then
			p.fruitShelf[f.id] = nil
		end
		p.fruit = back or { id = f.id, mastery = 1, exp = 0, v = M.SaveVersion }
		-- 0.1.234 F5a: the first fruit costs the Sea's Favor for good (its nodes, Favor Points and cards sleep)
		local lostFavor = p.seaFavor ~= false
		p.seaFavor = false
		addToBar(p)
		setAttrs(player, p)
		R.PlayerService.Recompute(player)
		local root = R.PlayerService.Root(player)
		if root then
			-- 0.1.248 F7: the eating scene first (bite -> chew -> bitter -> throw up, Controllers/FruitEat on every client
			-- nearby), then the power flares up once it is down
			Net.FX("FruitEat", { char = player.Character, fruit = f.id, color = f.color, pos = root.Position }, root.Position, 300)
		end
		task.delay(EAT_SECONDS, function()
			local r = player.Parent and R.PlayerService.Root(player)
			if r then
				Net.FX("JobChange", { pos = r.Position, color = f.color }, r.Position, 300)
			end
			Net.PushAll("Announce", { text = player.DisplayName .. " ate the " .. f.name .. "!", rarity = f.rarity })
		end)
		if lostFavor then
			task.delay(EAT_SECONDS + 2.5, function()
				if player.Parent then
					Net.Push(player, "Toast", { text = "🌊 The sea turns its back on you: Sea's Favor is gone for good.", kind = "bad" })
				end
			end)
		end
		R.PlayerService.SetAttributes(player)
		return true, "You ate the " .. f.name .. "! (You can no longer swim)"
	end, 1)
	Net.Handle("HoldFruit", function(player, data)
		local p = profile(player)
		local char = player.Character
		local hand = char and char:FindFirstChild("RightHand")
		local entry = p and type(data) == "table" and Formulas.FindItem(p, data.uid)
		local fid = entry and string.match(entry.id, "^Fruit_(.+)$")
		local f = fid and Fruits.ById[fid]
		if not f or not hand then
			return false, SN.Text("That is not a Cursed Fruit")
		end
		clearHeld(player)
		local m = putInHand(char, hand, f)
		m.Name = "HeldFruit"
		char:SetAttribute("HeldFruit", entry.uid)
		return true
	end, 0.5)
	Net.Handle("StoreFruit", function(player)
		clearHeld(player)
		return true, "Put away in your Bag"
	end, 0.3)
	Net.Handle("DropFruit", function(player, data)
		local entry, f = heldEntry(player, type(data) == "table" and data.uid)
		local root = R.PlayerService.Root(player)
		if not entry or not f or not root then
			return false, "Hold the fruit first"
		end
		if player:GetAttribute("Vending") then
			return false, "Close your stall first"
		end
		local locked = R.PearlService.TradeLocked(entry)
		R.InventoryService.RemoveUid(player, entry.uid, 1)
		clearHeld(player)
		local pos = root.Position + root.CFrame.LookVector * 3 - Vector3.new(0, 2.6, 0)
		local m, prompt = fruitModel(f, pos)
		CollectionService:RemoveTag(m, "CursedFruit") -- not a natural spawn: no Fruit Notifier marker
		m.Name = "DroppedFruit"
		prompt.ObjectText = player.DisplayName .. "'s fruit"
		prompt.Triggered:Connect(function(picker)
			local proot = R.PlayerService.Root(picker)
			if not m.Parent or not proot or (proot.Position - m.PrimaryPart.Position).Magnitude > 16 then
				return
			end
			-- anyone else follows the trade rules (no moving fruits to a fresh alt)
			if picker ~= player then
				local ok, why = R.PearlService.CanTrade(picker)
				if not ok or locked then
					R.PlayerService.Notify(picker, locked and "This fruit is still trade-locked: only its owner can pick it up" or ("Picking up other players' fruits follows the trade rules: " .. tostring(why)), "bad")
					return
				end
			end
			m:Destroy()
			R.InventoryService.AddItem(picker, "Fruit_" .. f.id, 1)
			Net.Push(picker, "Loot", { items = { { id = "Fruit_" .. f.id, qty = 1 } } })
		end)
		task.delay(Fruits.DropLifetime or 120, function()
			if m.Parent then
				m:Destroy()
			end
		end)
		return true, "Dropped the fruit (it fades in 2 minutes)"
	end, 1)
	-- natural spawns
	task.spawn(function()
		task.wait(60)
		while true do
			pcall(FS.SpawnTreeFruit)
			task.wait(Fruits.Drops.TreeInterval)
		end
	end)
end

return FS
