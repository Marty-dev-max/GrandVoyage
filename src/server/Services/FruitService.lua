-- FruitService: Cursed Fruits (Config/Fruits). Drops, the natural fruit spawn, eating, Fruit Mastery and Seastone.
-- Uneaten fruits are normal inventory items ("Fruit_<id>") so they can be stored, traded and sold in stalls.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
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
local function migrate(p)
	local f = p.fruit
	if f and (f.v or 1) < M.SaveVersion then
		f.keep = type(f.keep) == "table" and f.keep or {}
		local def = Fruits.ById[f.id]
		for _, s in ipairs(def and def.skills or {}) do
			if s.mastery == 30 and (f.mastery or 0) >= 25 then
				f.keep[s.id] = true
			end
		end
		f.keep.Space = true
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

-- Marine hits in PvP may seal a fruit user's powers, if the Marine wears Seastone gear (v0.24.14, Items `seastone`)
function FS.TrySeastone(attacker, victim)
	if attacker:GetAttribute("Faction") ~= "Marine" or not victim:GetAttribute("Fruit") then
		return
	end
	local p = R.PlayerService.Profile(attacker)
	local chance, seconds = 0, 0
	for _, uid in pairs(p and p.equipment or {}) do
		local entry = Formulas.FindItem(p, uid)
		local def = entry and ItemDB.ForEntry(entry)
		if def and def.seastone and def.seastone[1] > chance then
			chance, seconds = def.seastone[1], def.seastone[2]
		end
	end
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
	Net.Push(player, "Banner", { title = "Cursed Fruit!", subtitle = f.name })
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
function FS.SpawnTreeFruit()
	if spawned and spawned.Parent then
		spawned:Destroy()
	end
	local island = Islands.List[math.random(1, #Islands.List)]
	local pos
	for _ = 1, 30 do
		local a, d = math.random() * math.pi * 2, island.radius * (0.25 + math.random() * 0.5)
		pos = groundAt(island.x + math.cos(a) * d, (island.z or 0) + math.sin(a) * d)
		if pos then
			break
		end
	end
	if not pos then
		return
	end
	local f = pickFruit()
	local m, prompt = fruitModel(f, pos)
	spawned = m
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
			Net.Push(pl, "Announce", { text = "🍎 A strange fruit has appeared somewhere in the sea...", rarity = "Epic" })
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
			return false, "That is not a Cursed Fruit"
		end
		if player:GetAttribute("Vending") then
			return false, "Close your stall first"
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
		-- 0.1.221 F2 (owner: Mastery kept per fruit): the old fruit's progress goes on the shelf, and a fruit you had
		-- before comes back at the Mastery you left it
		shelve(p)
		local back = type(p.fruitShelf) == "table" and p.fruitShelf[f.id]
		if back then
			p.fruitShelf[f.id] = nil
		end
		p.fruit = back or { id = f.id, mastery = 1, exp = 0, v = M.SaveVersion }
		addToBar(p)
		setAttrs(player, p)
		R.PlayerService.Recompute(player)
		local root = R.PlayerService.Root(player)
		if root then
			Net.FX("JobChange", { pos = root.Position, color = f.color }, root.Position, 300)
		end
		Net.PushAll("Announce", { text = player.DisplayName .. " ate the " .. f.name .. "!", rarity = f.rarity })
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
			return false, "That is not a Cursed Fruit"
		end
		clearHeld(player)
		local m = holdModel(f)
		m.Name = "HeldFruit"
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
