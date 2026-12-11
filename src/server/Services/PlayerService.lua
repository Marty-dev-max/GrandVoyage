-- PlayerService: levels, EXP, stats, skills, job change, characters, client sync
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage.Shared
local Accessory = require(game:GetService("ReplicatedStorage").Shared.Modules.Accessory)
local GameConfig = require(Shared.Config.GameConfig)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local ClassesCfg = require(Shared.Config.Classes)
local SkillTree = require(Shared.Config.SkillTree)
local Islands = require(Shared.Config.Islands)
local FruitsCfg = require(Shared.Config.Fruits)
local Formulas = require(Shared.Modules.Formulas)
local Net = require(Shared.Modules.Net)
local VoxelAvatar = require(script.Parent.VoxelAvatar)
local VoxelChar = require(Shared.Modules.VoxelChar)
local Looks = require(Shared.Config.Looks)

local Classes = ClassesCfg.Classes
local PS = {}
local rejoined = {} -- 0.1.61: players whose first character of this session already spawned (rejoin = last spot only once)
local R
local ItemDB = require(Shared.Modules.ItemDB)
local WeaponInfo = require(Shared.Modules.WeaponInfo)
local SwordStyles = require(Shared.Config.SwordStyles)

-- ===== skill bar (12 fixed slots, "" = empty) =====
-- can this profile put this skill on its bar right now? (learned + its class, Common, or an unlocked fruit skill)
local function usableSkill(p, id)
	local sk = ClassesCfg.SkillById[id]
	if not sk then
		return R.FruitService.CanSlot(p, id) == true
	end
	if sk.fruit then
		return R.FruitService.CanSlot(p, id) == true
	end
	if sk.toki then
		return R.TokiService.CanSlot(p, id) == true
	end
	return (p.skills[id] or 0) > 0 and (sk.class == p.class or sk.class == "Common")
end
PS.UsableSkill = usableSkill

-- drop trailing empty slots (keeps the saved profile small; gaps in the middle stay where the player put them)
local function trimBar(bar)
	local n = #bar
	while n > 0 and (bar[n] == "" or bar[n] == nil) do
		bar[n] = nil
		n -= 1
	end
	for i = 1, n do
		bar[i] = bar[i] or ""
	end
	return bar
end
PS.TrimBar = trimBar

-- ===== auto stat upgrade (Stats window toggle): spend points in the build that suits the class =====
-- 0.1.141 (owner): RETIRED. The Stats window no longer has the Auto upgrade toggle, so a save that still carries
-- settings.autoStats = true must not keep spending points with no way to turn it off: the flag is cleared and nothing
-- is spent. (Kept as a function so old callers stay harmless.)
PS.AUTO_STATS_RETIRED = true
function PS.AutoStats(player)
	local p = PS.Profile(player)
	if p and p.settings and p.settings.autoStats ~= nil then
		p.settings.autoStats = nil
	end
	if PS.AUTO_STATS_RETIRED or not p or not (p.settings and p.settings.autoStats) then
		return
	end
	local build = (Classes[p.class] and Classes[p.class].build) or { VIT = 3, END = 2, MAR = 4 } -- Config/Classes build
	local spent = 0
	for _ = 1, 400 do
		if Formulas.Spent(p.stats) >= Formulas.MaxTotal then
			break
		end
		-- the stat furthest behind its share of the build
		local best, bestRatio
		for stat, w in pairs(build) do
			local v = p.stats[stat]
			if w > 0 and v and v < Formulas.MaxStat then
				local ratio = (v + 1) / w
				if not bestRatio or ratio < bestRatio then
					best, bestRatio = stat, ratio
				end
			end
		end
		if not best then
			break
		end
		local cost = Formulas.StatCost(p.stats[best])
		if cost > p.statPoints then
			break
		end
		p.statPoints -= cost
		p.stats[best] += 1
		spent += 1
	end
	if spent > 0 then
		PS.Recompute(player)
		if R.QuestService then
			R.QuestService.Event(player, "Stat", nil, spent)
		end
	end
end

-- put a skill in the first free slot (no-op if it is already on the bar or the bar is full)
function PS.BarAdd(p, id)
	if table.find(p.skillBar, id) then
		return true
	end
	for i = 1, GameConfig.SkillBarSize do
		if p.skillBar[i] == nil or p.skillBar[i] == "" then
			for j = #p.skillBar + 1, i - 1 do
				p.skillBar[j] = ""
			end
			p.skillBar[i] = id
			return true
		end
	end
	return false
end

-- empty every slot whose skill matches `drop(id)` (slots keep their positions)
function PS.BarRemoveIf(p, drop)
	for i, id in ipairs(p.skillBar) do
		if id ~= "" and drop(id) then
			p.skillBar[i] = ""
		end
	end
	trimBar(p.skillBar)
end

-- remake R3 WEAPON ARTS (no Job classes): the weapon in your hands picks which old class's skills and Job level you
-- use. Each class owns one weapon type (Config/Classes weapons[1]); bare hands = Brawler. Progress stays per class
-- (classProgress), so going back to a weapon resumes its arts. No Job Master, no cost, no level gate.
local WEAPON_CLASS = {}
for id, c in pairs(Classes) do
	if c.tier == 1 then
		for _, w in ipairs(c.weapons) do
			WEAPON_CLASS[w] = id
		end
	end
end
WEAPON_CLASS.Fists = "Brawler"

function PS.ArtsOf(p)
	return WEAPON_CLASS[WeaponInfo.TypeOf(p)] or "Brawler" -- 0.1.57: a sword's arts follow the sword style in use
end

function PS.FollowWeapon(player, quiet)
	local p = PS.Profile(player)
	if not p then
		return
	end
	local target = PS.ArtsOf(p)
	if target == p.class or not Classes[target] then
		return
	end
	p.classProgress = p.classProgress or {}
	local oldClass = p.class
	p.classProgress[oldClass] = { jobLevel = p.jobLevel, jobExp = p.jobExp }
	local saved = p.classProgress[target]
	p.class = target
	p.jobLevel = saved and saved.jobLevel or 1
	p.jobExp = saved and saved.jobExp or 0
	if not saved then
		p.skillPoints += 1 -- the first skill point of a new weapon's arts
	end
	-- each arts keeps its own bar (same as the old class switch)
	p.classBars = p.classBars or {}
	p.classBars[oldClass] = table.clone(p.skillBar)
	local bar = {}
	for i, id in ipairs(p.classBars[target] or p.skillBar) do
		bar[i] = (id ~= "" and usableSkill(p, id)) and id or ""
	end
	p.skillBar = trimBar(bar)
	for _, sk in ipairs(Classes[target].skills) do
		if (p.skills[sk.id] or 0) > 0 then
			PS.BarAdd(p, sk.id)
		end
	end
	PS.Recompute(player)
	if not quiet then
		PS.Notify(player, "Weapon Arts: " .. Classes[target].name .. " (Arts Lv." .. p.jobLevel .. ")", "info")
	end
end
local derived = {}
local dirty = {}

function PS.Init(registry)
	R = registry
	Players.RespawnTime = GameConfig.RespawnTime
	if GameConfig.TitleMenu then
		-- v0.24.0: nobody spawns until they pick a character slot and press Play on the title menu
		Players.CharacterAutoLoads = false
		Net.SetGate(function(player)
			return R.DataService.Get(player) ~= nil
		end)
	end
end

-- the blank R15 body every custom character is built on (the look itself is VoxelChar blocks)
local function blankDescription()
	local desc = Instance.new("HumanoidDescription")
	desc.HeightScale, desc.WidthScale, desc.DepthScale, desc.HeadScale = 1, 1, 1, 1
	desc.BodyTypeScale, desc.ProportionScale = 0, 0
	return desc
end

-- (re)spawn the player's character: their custom look when the title menu is on, else their Roblox avatar
function PS.Respawn(player)
	if not player.Parent or not R.DataService.Get(player) then
		return
	end
	if GameConfig.TitleMenu then
		local ok, err = pcall(function()
			player:LoadCharacterWithHumanoidDescription(blankDescription())
		end)
		if not ok then
			warn("[PlayerService] spawn with description failed, plain spawn:", err)
			pcall(player.LoadCharacter, player)
		end
	else
		player:LoadCharacter()
	end
end

function PS.Profile(player)
	return R.DataService.Get(player)
end

function PS.Derived(player)
	return derived[player]
end

function PS.Root(player)
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

function PS.Humanoid(player)
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

-- Recompute derived stats (after gear, buffs or level changes)
function PS.Recompute(player)
	local profile = PS.Profile(player)
	if not profile then
		return
	end
	local d = Formulas.Compute(profile, R.CombatService.GetBuffs(player))
	derived[player] = d
	local hum = PS.Humanoid(player)
	if hum and hum.Health > 0 then
		local ratio = hum.Health / math.max(1, hum.MaxHealth)
		hum.MaxHealth = d.maxHp
		hum.Health = math.clamp(d.maxHp * ratio, 1, d.maxHp)
		if not player:GetAttribute("Vending") then
			hum.WalkSpeed = d.moveSpeed
			player:SetAttribute("BaseSpeed", d.moveSpeed) -- Controllers/Sprint runs at a multiple of it
		end
	end
	-- v0.25.70: Power (Formulas.Power) for nameplates / Stats / Conqueror Toki comparisons
	player:SetAttribute("Power", Formulas.Power(d, profile.baseLevel))
	local sp = player:GetAttribute("SP") or d.maxSp
	player:SetAttribute("MaxSP", d.maxSp)
	player:SetAttribute("MaxStamina", d.maxStamina) -- Endurance (Controllers/Stamina)
	player:SetAttribute("StaminaRegen", d.staminaRegen)
	-- 0.1.234 Sea's Favor cards Deep Lungs / Tidewalker / Long Swell (Controllers/Swim + the server swim check)
	player:SetAttribute("BreathBonus", (d.breathPct or 0) > 0 and d.breathPct or nil)
	player:SetAttribute("SwimBonus", (d.swimPct or 0) > 0 and d.swimPct or nil)
	player:SetAttribute("SeaTimeBonus", (d.seaTimePct or 0) > 0 and d.seaTimePct or nil)
	player:SetAttribute("DashCut", d.dashCut) -- 0.1.92 C2 Agile (Controllers/Combat dash cooldown)
	player:SetAttribute("SP", math.min(sp, d.maxSp))
	PS.MarkDirty(player)
	-- remake R3: a Talent pick waiting for a card to unlock gets its offer once the stats / mastery qualify
	if (profile.talentPicks or 0) > 0 and not profile.talentOffer and R.TalentService then
		task.defer(R.TalentService.Refresh, player)
	end
	return d
end

function PS.SetAttributes(player)
	local p = PS.Profile(player)
	if not p then
		return
	end
	local cls = Classes[p.class]
	player:SetAttribute("Class", p.class)
	player:SetAttribute("ClassName", cls and cls.name or p.class)
	player:SetAttribute("Level", p.baseLevel)
	player:SetAttribute("JobLevel", p.jobLevel)
	player:SetAttribute("BaseExp", p.baseExp)
	player:SetAttribute("BaseExpNext", Formulas.BaseExpToNext(p.baseLevel))
	player:SetAttribute("JobExp", p.jobExp)
	player:SetAttribute("JobExpNext", Formulas.JobExpToNext(p.jobLevel))
	player:SetAttribute("Beli", p.beli)
	player:SetAttribute("Faction", p.faction)
	player:SetAttribute("Bounty", p.bounty)
	player:SetAttribute("Merit", p.merit)
	player:SetAttribute("StatPoints", p.statPoints)
	player:SetAttribute("SkillPoints", p.skillPoints)
	-- 0.1.234 F5a: Sea's Favor + its points (1 every 10 levels) for Swim / Stamina / the Skills window
	player:SetAttribute("SeaFavor", FruitsCfg.HasFavor(p) or nil)
	player:SetAttribute("FavorPoints", FruitsCfg.HasFavor(p) and FruitsCfg.FavorPoints(p) or nil)
	player:SetAttribute("Crew", p.crew)
	-- set here (on load) so the HUD shows Pearls right away instead of 0 until the first purchase
	player:SetAttribute("Pearls", (p.pearls or 0) + (p.pearlsBound or 0))
	player:SetAttribute("PearlsTradable", p.pearls or 0)
	if R and R.FruitService then
		R.FruitService.SetAttributes(player, p)
	end
	if R and R.PetService then
		R.PetService.SetAttributes(player, p)
	end
	if R and R.ProgressService then
		R.ProgressService.SetAttributes(player, p)
	end
end

function PS.MarkDirty(player)
	dirty[player] = true
end

-- 0.1.113 (owner: lag with 2-3 players): the whole profile (7.7 KB JSON for a fresh character, more with a big Bag)
-- went out up to 4x a second while fighting (every hit's EXP marks it dirty). Now only the top-level fields whose JSON
-- changed since the last push are sent (`partial`, plus `cleared` for fields that became nil); the first push after a
-- load / slot switch is whole. The client merges partial pushes into State.profile (init.client Profile).
local sentJson = {} -- player -> { ref = profile table, keys = { key -> json }, derived = json }
local function encode(v)
	local ok, s = pcall(HttpService.JSONEncode, HttpService, v)
	return ok and s or nil
end

local function sync(player)
	local p = PS.Profile(player)
	if not p then
		return
	end
	PS.SetAttributes(player)
	local full = {
		class = p.class,
		baseLevel = p.baseLevel,
		jobLevel = p.jobLevel,
		statPoints = p.statPoints,
		skillPoints = p.skillPoints,
		stats = p.stats,
		skills = p.skills,
		skillNodes = p.skillNodes or {}, -- 0.1.84 Skill Tree
		seaFavor = FruitsCfg.HasFavor(p), -- 0.1.234 F5a (the client view has no fruit shelf: the flag says it all)
		favorSpent = p.favorSpent,
		skillBar = p.skillBar,
		itemBar = p.itemBar,
		titles = p.titles,
		ammo = p.ammo,
		autoSkills = p.autoSkills,
		inventory = p.inventory,
		index = p.index,
		weaponKills = p.weaponKills, -- 0.1.102 boss weapon signature skill 2
		bossSeals = p.bossSeals, -- R4 boss farm (Index > Sets)
		equipment = p.equipment,
		beli = p.beli,
		faction = p.faction,
		guildId = p.guildId,
		bounty = p.bounty,
		ships = p.ships,
		activeShip = p.activeShip,
		shipSunk = p.shipSunk,
		crew = p.crew,
		recruits = p.recruits,
		unlocked = p.unlocked,
		scouted = p.scouted, -- CR3: islands crew Scout errands charted (Shared/Modules/Charts)
		chests = p.chests,
		classProgress = p.classProgress,
		fruit = p.fruit,
		toki = p.toki,
		tokiColorPick = p.tokiColorPick,
		pets = R.PetService and R.PetService.ClientPets(player, p) or p.pets, -- pets v3: filtered names only
		activePet = p.activePet,
		perks = p.perks,
		daily = p.daily,
		hunt = p.hunt,
		ach = p.ach,
		title = p.title,
		pearls = p.pearls,
		pearlsBound = p.pearlsBound,
		expBoostUntil = p.expBoostUntil,
		classSwitches = p.classSwitches,
		mastery = p.mastery, -- Mastery v2: the Cook window reads the Cook level
		finishers = p.finishers, -- U8 Legends: secret finishers learned (Config/Finishers)
		finisher = p.finisher, -- ...and the one in the BASIC set
		swordStyle = p.swordStyle, -- 0.1.57: WeaponInfo.TypeOf on the client (sword style) + Panels.SwordMaster
		swordStyles = p.swordStyles,
		-- 0.1.457 (Studio check of 0.1.437/438): the styles you know + trainer gifts + the martial weapon of the Fists slot
		-- (Config/Styles, Hotbar.MartialEntry); without them the client saw every style as learned (Trainer panel had no
		-- LEARN / TAKE button, Skills showed locked Arts as open) and the Fists slot kept the first martial weapon's icon
		styles = p.styles,
		styleGifts = p.styleGifts,
		martial = p.martial,
		swordTrials = p.swordTrials,
		settings = p.settings,
		hotbar = p.hotbar, -- 0.1.207 Roblox-style hotbar (Shared/Modules/Hotbar)
		hotbarHidden = p.hotbarHidden,
		held = p.held,
		shipChests = p.shipChests, -- 0.1.281 Ship Home H3: Treasure Chest per ship slot (ShipHomeService)
		shipHolds = p.shipHolds, -- 0.1.283 Ship Home H4: Cargo Hold stores per ship slot
		tools = p.tools, -- C3: the Sea Chart + Ship in a Bottle you were given (Shared/Modules/Hotbar.HasTool)
		kitPending = p.kitPending, -- C3: the teacher has not handed them over yet
	}
	local last = sentJson[player]
	local now = { ref = p, keys = {}, derived = encode(derived[player]) }
	for k, v in pairs(full) do
		now.keys[k] = encode(v)
	end
	sentJson[player] = now
	if not last or last.ref ~= p then
		Net.Push(player, "Profile", { profile = full, derived = derived[player] })
	else
		local changed, cleared, any = {}, {}, false
		for k, v in pairs(full) do
			local j = now.keys[k]
			if j == nil or j ~= last.keys[k] then
				changed[k] = v
				any = true
			end
		end
		for k in pairs(last.keys) do
			if full[k] == nil then
				table.insert(cleared, k)
				any = true
			end
		end
		local dj = now.derived == nil or now.derived ~= last.derived
		if any or dj then -- else nothing the client shows changed (quest / progress checks below still run)
			Net.Push(player, "Profile", {
				partial = true,
				profile = changed,
				cleared = #cleared > 0 and cleared or nil,
				derived = dj and derived[player] or nil,
			})
		end
	end
	if R.QuestService then
		task.spawn(R.QuestService.Check, player)
	end
	if R.ProgressService then
		task.spawn(R.ProgressService.Check, player)
	end
end

function PS.AddBeli(player, amount)
	local p = PS.Profile(player)
	if not p then
		return false
	end
	if amount < 0 and p.beli + amount < 0 then
		return false
	end
	p.beli = math.floor(p.beli + amount)
	player:SetAttribute("Beli", p.beli)
	PS.MarkDirty(player)
	return true
end

function PS.Notify(player, text, kind)
	Net.Push(player, "Toast", { text = text, kind = kind or "info" })
end

-- ===== EXP / Level =====
local function jobCap(p)
	local cls = Classes[p.class]
	if cls and cls.tier == 0 then
		return GameConfig.JobChangeLevel
	end
	return GameConfig.MaxJobLevel
end

-- pos (optional): world position the EXP came from; the client flies EXP orbs from there into the level ring
-- src (optional, remake R2): { kind = "mob" | "boss" | "chest" | "dungeon", human = bool } for the Origin perks
function PS.GiveExp(player, base, job, pos, src)
	local p = PS.Profile(player)
	local d = derived[player]
	if not p then
		return
	end
	local mult = 1 + (d and d.expPct or 0) + ((p.expBoostUntil or 0) > os.time() and 0.5 or 0)
		+ ((R.StoreService and R.StoreService.BoostActive(player, "exp")) and 1 or 0) -- Store 2x EXP (account-wide)
	mult *= R.OriginService.RewardMult(p, src, "exp")
	base = math.floor(base * mult)
	job = math.floor(job * mult)
	if base > 0 or job > 0 then
		Net.Push(player, "ExpGain", { base = base, job = job, pos = pos })
		if R.PetService then
			R.PetService.OnBaseExp(player, base)
		end
	end
	local leveled = false
	local levelBefore = p.baseLevel
	if p.baseLevel < GameConfig.MaxBaseLevel then
		p.baseExp += base
		while p.baseLevel < GameConfig.MaxBaseLevel and p.baseExp >= Formulas.BaseExpToNext(p.baseLevel) do
			p.baseExp -= Formulas.BaseExpToNext(p.baseLevel)
			p.baseLevel += 1
			p.statPoints = math.max(0, Formulas.PointsAt(p.baseLevel) - Formulas.Spent(p.stats)) -- never past MaxTotal
			leveled = true
		end
		if p.baseLevel >= GameConfig.MaxBaseLevel then
			p.baseExp = 0
			if leveled then
				R.WorldFirstService.Claim(player, "MaxLevel") -- 0.1.101
			end
		end
	end
	if leveled then
		task.defer(PS.AutoStats, player)
		task.defer(R.TalentService.OnLevelUp, player, p.baseLevel - levelBefore) -- remake R3: one Talent pick per level
	end
	local jobLeveled = false
	local cap = jobCap(p)
	if p.jobLevel < cap then
		p.jobExp += job
		while p.jobLevel < cap and p.jobExp >= Formulas.JobExpToNext(p.jobLevel) do
			p.jobExp -= Formulas.JobExpToNext(p.jobLevel)
			p.jobLevel += 1
			p.skillPoints += 1
			jobLeveled = true
		end
		if p.jobLevel >= cap then
			p.jobExp = 0
		end
	end
	if leveled or jobLeveled then
		local d2 = PS.Recompute(player)
		local hum = PS.Humanoid(player)
		if hum and d2 and leveled then
			hum.Health = d2.maxHp
			player:SetAttribute("SP", d2.maxSp)
		end
		local root = PS.Root(player)
		if root then
			Net.FX("LevelUp", { pos = root.Position, job = not leveled }, root.Position, 300)
		end
		if leveled then
			PS.Notify(player, "LEVEL UP! Base Lv." .. p.baseLevel, "level")
		else
			PS.Notify(player, "Job Lv." .. p.jobLevel .. " (+1 Skill Point)", "level")
		end
	end
	PS.MarkDirty(player)
end

-- ===== Spawn / characters =====
function PS.SpawnCFrame(islandId)
	return R.WorldBuilder.GetSpawn(islandId)
end

function PS.TeleportTo(player, cf, far)
	local char = player.Character
	if char then
		-- 0.1.60 `far`: a long jump (spawn on an Origin island, fast travel) can land before the client has the ground
		-- there and fall through into the sea: ask for the area first and hold the body still for a moment.
		-- (Never for a seat / deck teleport: an anchored root would anchor the ship it gets welded to.)
		if far then
			pcall(function()
				player:RequestStreamAroundAsync(cf.Position, 3)
			end)
		end
		char:PivotTo(cf + Vector3.new(0, 3, 0))
		local root = char:FindFirstChild("HumanoidRootPart")
		if far and root and not root.Anchored then
			root.Anchored = true
			task.delay(0.8, function()
				if root.Parent then
					root.Anchored = false
				end
			end)
		end
	end
end

-- every avatar gets the same R15 body (owner decision): classic proportions and default body parts, so attack
-- poses and class outfits fit everyone; face, hair, accessories and clothing stay the player's own
local function normalizeAvatar(hum)
	if not GameConfig.NormalizeAvatars or hum.RigType ~= Enum.HumanoidRigType.R15 then
		return true
	end
	local ok, desc = pcall(function()
		return hum:GetAppliedDescription()
	end)
	if not ok or not desc then
		return false
	end
	desc.HeightScale, desc.WidthScale, desc.DepthScale, desc.HeadScale = 1, 1, 1, 1
	desc.BodyTypeScale, desc.ProportionScale = 0, 0
	desc.Torso, desc.LeftArm, desc.RightArm, desc.LeftLeg, desc.RightLeg = 0, 0, 0, 0, 0
	if GameConfig.VoxelAvatars then
		-- voxel style (v0.22.6): the plain head (we put a cube with the face on it) and no layered 3D clothing
		desc.Head = 0
		pcall(function()
			local keep = {}
			for _, a in ipairs(desc:GetAccessories(true)) do
				if not a.IsLayered then
					table.insert(keep, a)
				end
			end
			desc:SetAccessories(keep, true)
		end)
	end
	local applied = pcall(function()
		hum:ApplyDescription(desc)
	end)
	return applied
end

local function onCharacter(player, char)
	local hum = char:WaitForChild("Humanoid")
	char:WaitForChild("HumanoidRootPart")
	-- every spawn (also after dying): wait until Roblox has put the avatar's look on, then reset the body;
	-- applying too early was silently undone by the appearance loader
	task.spawn(function()
		if GameConfig.TitleMenu then
			-- custom character (title menu creator): blocks built from the slot's look
			task.wait(0.15)
			local prof = PS.Profile(player)
			if char.Parent and prof then
				local ok, err = pcall(VoxelChar.Apply, char, prof.look, prof.heritage, prof.heritageVariant, prof.heritageMode)
				if not ok then
					warn("[PlayerService] voxel character failed:", err)
				end
				if prof.heritage == "Skyborn" or prof.heritage == "Cinderwing" then
					hum.UseJumpPower = true
					hum.JumpPower = 50 * 1.15
				end
			end
			return
		end
		if not player:HasAppearanceLoaded() then
			player.CharacterAppearanceLoaded:Wait()
		end
		for _ = 1, 4 do
			task.wait(0.2)
			if not char.Parent or player.Character ~= char then
				return
			end
			if normalizeAvatar(hum) then
				if GameConfig.VoxelAvatars then
					task.wait(0.3) -- let the re-applied accessories attach
					if char.Parent then
						local ok, err = pcall(VoxelAvatar.Apply, char)
						if not ok then
							warn("[PlayerService] voxel avatar failed:", err)
						end
					end
				end
				return
			end
		end
	end)
	local p = PS.Profile(player)
	if not p then
		return
	end
	hum.BreakJointsOnDeath = false
	task.defer(function()
		-- 0.1.61 (owner): the first spawn of a session puts you back where you logged out (p.lastPos), if that
		-- spot is still solid dry ground; else, remake R2: on its home island at its Origin's spot (Config/Origins)
		local cf = not rejoined[player] and not p.originSpawn and PS.LastPosCFrame(p, char) or nil
		-- 0.1.280 Ship Home H2: after a knock-out, a bed aboard a ship that still floats out at sea comes first
		if rejoined[player] and p.shipBed and not p.originSpawn then
			local ok, bedCf = pcall(R.ShipService.BedSpawn, player, p)
			if ok and bedCf then
				PS.TeleportTo(player, bedCf) -- not `far`: an anchored root on a moving deck gets left behind
				return
			end
		end
		-- U4 Island Affinity: after a knock-out you wake up at your home port (a Trusted island you picked)
		local home = rejoined[player] and R.AffinityService and R.AffinityService.HomeIsland(p) or nil
		rejoined[player] = true
		cf = cf or (not home and R.OriginService.SpawnCFrame(p)) or nil
		p.originSpawn = nil
		PS.TeleportTo(player, cf or PS.SpawnCFrame(home or p.lastIsland), true)
	end)
	local d = PS.Recompute(player)
	if d then
		hum.MaxHealth = d.maxHp
		hum.Health = d.maxHp
		player:SetAttribute("SP", d.maxSp)
	end
	hum.Died:Connect(function()
		pcall(R.LegendService.Event, player, "Die") -- U1 Legends: streaks break
		-- Death penalty: lose 1% EXP (Ragnarok-style)
		local loss = math.floor(Formulas.BaseExpToNext(p.baseLevel) * 0.01)
		p.baseExp = math.max(0, p.baseExp - loss)
		PS.MarkDirty(player)
		R.CombatService.ClearBuffs(player)
		R.MarketService.CloseStall(player)
		PS.Notify(player, "You were knocked out... respawning at " .. Islands.ById[R.AffinityService and R.AffinityService.HomeIsland(p) or p.lastIsland].name, "bad")
		if not Players.CharacterAutoLoads then
			task.delay(Players.RespawnTime, function()
				if player.Character == char then
					PS.Respawn(player)
				end
			end)
		end
	end)
end

local function enterGame(player, slot)
	local p = R.DataService.Load(player, slot)
	if not p then
		return nil
	end
	p.lastPlayed = os.time()
	-- 0.1.84 Skill Tree: skills have no levels any more (upgrade nodes instead): refund the old extra levels
	for id, lv in pairs(p.skills or {}) do
		if type(lv) == "number" and lv > 1 then
			p.skillPoints += lv - 1
			p.skills[id] = 1
		end
	end
	player:SetAttribute("Slot", slot)
	player:SetAttribute("Heritage", p.heritage)
	player:SetAttribute("HeritageMode", p.heritageMode)
	player:SetAttribute("Origin", p.origin)
	player:SetAttribute("IntroOrigin", p.seenIntro == false and p.origin or nil) -- C1: Controllers/Cutscene plays it once
	PS.FollowWeapon(player, true) -- remake R3: the weapon in hand picks the Weapon Arts
	PS.SetAttributes(player)
	R.GuildService.OnPlayerJoin(player)
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
	PS.MarkDirty(player)
	R.DataService.FireLoaded(player)
	return p
end

local function onPlayerAdded(player)
	if GameConfig.TitleMenu then
		R.DataService.PrefetchSlots(player) -- ready by the time the client's menu asks (MenuSlots)
		return -- waits on the title menu (MenuPlay)
	end
	enterGame(player, 1)
end

-- save + unload the character being played (the client then shows the title menu). Used by the MENU button and,
-- 0.1.201, by the Dev tab Reset Data (the wiped slot has no Origin, so the menu sends them through character creation)
function PS.ReturnToMenu(player)
	for _, fn in ipairs({ R.MarketService.CloseStall, R.ShipService.DespawnShipOf, R.ShipyardService.ExitBuild, R.PartyService.Leave }) do
		pcall(fn, player)
	end
	local char = player.Character
	player.Character = nil
	if char then
		char:Destroy()
	end
	R.DataService.Release(player) -- saves (and frees the session lock)
	derived[player] = nil
	dirty[player] = nil
	sentJson[player] = nil
	for _, a in ipairs({ "Slot", "Heritage", "HeritageMode", "BoostExp", "BoostDrop", "BoostFruit", "Origin", "IntroOrigin" }) do
		player:SetAttribute(a, nil)
	end
end

-- ===== title menu: character slots (open requests, allowed before the player is in the game) =====
local entering = {}
local function setupMenuHandlers()
	local function validSlot(n)
		n = tonumber(n)
		if not n or n ~= math.floor(n) or n < 1 or n > Looks.Slots then
			return nil
		end
		return n
	end
	Net.Handle("MenuSlots", function(player)
		local list, err = R.DataService.ListSlots(player)
		if not list then
			return false, err
		end
		local locked = {}
		for i = 1, Looks.Slots do
			locked[i] = not R.DataService.SlotUnlocked(player.UserId, i)
		end
		return true, nil, { slots = list, locked = locked, bank = R.DataService.BankSpins(player.UserId), inGame = R.DataService.Get(player) ~= nil }
	end, 1, true)
	-- save a slot's look (creates the slot if it is empty)
	local function slotOpen(player, slot)
		return R.DataService.SlotUnlocked(player.UserId, slot)
	end
	Net.Handle("MenuSaveLook", function(player, data)
		local slot = validSlot(data.slot)
		if not slot then
			return false, "Invalid slot"
		end
		if not slotOpen(player, slot) then
			return false, "Unlock this slot first"
		end
		local look = Looks.Sanitize(data.look)
		-- remake R2: a character without an Origin takes the picked Origin + starting weapon (once, never changed)
		local origin = type(data.origin) == "string" and data.origin or nil
		local weapon = type(data.weapon) == "string" and data.weapon or nil
		local originErr
		local sum, err = R.DataService.EditSlot(player, slot, function(d)
			d.look = look
			if origin and not d.origin then
				local ok, why = R.OriginService.Apply(d, origin, weapon)
				if not ok then
					originErr = why
				end
			end
		end)
		if not sum then
			return false, err
		end
		if originErr then
			return false, originErr, sum
		end
		return true, "Character saved", sum
	end, 0.5, true)
	-- Heritage spin: rolled here, never on the client. The slot's own spins go first, then the account's bought ones.
	Net.Handle("MenuSpin", function(player, data)
		local slot = validSlot(data.slot)
		if not slot then
			return false, "Invalid slot"
		end
		if not slotOpen(player, slot) then
			return false, "Unlock this slot first"
		end
		local look = data.look and Looks.Sanitize(data.look)
		local function roll(useBank)
			local rolled, noSpins
			local sum, err = R.DataService.EditSlot(player, slot, function(d)
				if look then
					d.look = look
				end
				if not useBank then
					if (d.spins or 0) <= 0 then
						noSpins = true
						return
					end
					d.spins -= 1
				end
				rolled = Looks.RollHeritage()
				d.heritage = rolled
				d.heritageVariant = Looks.RollVariant(rolled)
				d.heritageMode = "flame"
			end)
			return sum, err, rolled, noSpins
		end
		local sum, err, rolled, noSpins = roll(false)
		if sum and noSpins then
			if not R.DataService.TakeBankSpin(player.UserId) then
				return false, "No spins left", sum
			end
			sum, err, rolled = roll(true)
			if not sum then
				R.DataService.RefundBankSpin(player.UserId)
			end
		end
		if not sum then
			return false, err
		end
		local h = Looks.HeritageById[rolled]
		if h and h.chance <= 2 then
			Net.PushAll("Announce", { text = "✨ " .. player.DisplayName .. " rolled the " .. h.chance .. "% " .. h.name .. " race!", rarity = h.chance <= 0.5 and "Mythic" or "Legendary" })
		end
		return true, nil, { summary = sum, heritage = rolled, variant = sum.variant, bank = R.DataService.BankSpins(player.UserId) }
	end, 0.45, true)
	-- Cinderwing: switch FLAME (hits harder) <-> CALM (moves faster)
	Net.Handle("HeritageMode", function(player)
		local p = PS.Profile(player)
		local h = p and Looks.HeritageById[p.heritage or ""]
		if not h or not h.modes then
			return false, "Your race has no modes"
		end
		p.heritageMode = p.heritageMode == "calm" and "flame" or "calm"
		player:SetAttribute("HeritageMode", p.heritageMode)
		if player.Character then
			VoxelChar.SetFlame(player.Character, p.heritageMode ~= "calm")
			local root = PS.Root(player)
			if root then
				Net.FX("HeritageMode", { char = player.Character, mode = p.heritageMode, pos = root.Position }, root.Position, 250)
			end
		end
		PS.Recompute(player)
		return true, p.heritageMode == "calm" and "CALM mode: faster" or "FLAME mode: stronger"
	end, 1.5)
	Net.Handle("MenuPlay", function(player, data)
		local slot = validSlot(data.slot) or 1
		if R.DataService.Get(player) then
			return false, "Already in game"
		end
		if not slotOpen(player, slot) then
			return false, "Unlock this slot first"
		end
		if entering[player] then
			return false, "Loading..."
		end
		-- remake R2: every character starts from an Origin (the menu asks for one first)
		local list = R.DataService.ListSlots(player)
		local s = list and list[slot]
		if not s or not s.origin then
			return false, "Pick an Origin first"
		end
		entering[player] = true
		local ok, p = pcall(enterGame, player, slot)
		entering[player] = nil
		if not ok or not p then
			warn("[PlayerService] MenuPlay failed:", p)
			return false, "Could not load this character, try again"
		end
		task.spawn(PS.Respawn, player)
		return true
	end, 2, true)
	-- unlock a locked slot (Config/Spins.SlotUnlock developer product)
	Net.Handle("MenuUnlockSlot", function(player)
		local SpinsCfg = require(Shared.Config.Spins)
		local su = SpinsCfg.SlotUnlock
		if not su or not su.productId or su.productId == 0 then
			return false, "Slot unlock is coming soon"
		end
		local all = true
		for _, slot in ipairs(su.slots) do
			all = all and R.DataService.SlotUnlocked(player.UserId, slot)
		end
		if all then
			return false, "This slot is already unlocked"
		end
		game:GetService("MarketplaceService"):PromptProductPurchase(player, su.productId)
		return true
	end, 1, true)
	-- in-game MENU button: save + unload this character and go back to the title menu (pick / edit a slot)
	Net.Handle("MenuReturn", function(player)
		if not R.DataService.Get(player) then
			return false, "Not in game"
		end
		PS.ReturnToMenu(player)
		return true
	end, 3)
	Players.PlayerRemoving:Connect(function(player)
		entering[player] = nil
	end)
end

-- ===== Request handlers =====
local function setupHandlers()
	Net.Handle("GetState", function(player)
		PS.MarkDirty(player)
		return true
	end, 1)

	Net.Handle("AllocateStat", function(player, data)
		local p = PS.Profile(player)
		local stat = data.stat
		local amount = math.clamp(math.floor(tonumber(data.amount) or 1), 1, 10)
		if not p.stats[stat] then
			return false, "Invalid stat"
		end
		for _ = 1, amount do
			local cur = p.stats[stat]
			local cost = Formulas.StatCost(cur)
			if cur >= Formulas.MaxStat or p.statPoints < cost or Formulas.Spent(p.stats) >= Formulas.MaxTotal then
				break
			end
			p.statPoints -= cost
			p.stats[stat] = cur + 1
		end
		PS.Recompute(player)
		return true
	end, 0.05)

	-- the Stats window's "Apply": several stats at once, { add = { VIT = 3, MAR = 2 } }; all-or-nothing on the cost
	Net.Handle("AllocateStats", function(player, data)
		local p = PS.Profile(player)
		if type(data.add) ~= "table" then
			return false
		end
		local plan, total = {}, 0
		for _, stat in ipairs(Formulas.StatNames) do
			local n = math.floor(tonumber(data.add[stat]) or 0)
			if n < 0 or n > 200 then
				return false, "Invalid amount"
			end
			local cur = p.stats[stat]
			for k = 0, n - 1 do
				if cur + k >= Formulas.MaxStat then
					return false, stat .. " is already at the maximum"
				end
				total += Formulas.StatCost(cur + k)
			end
			plan[stat] = n
		end
		local planned = 0
		for _, n in pairs(plan) do
			planned += n
		end
		if Formulas.Spent(p.stats) + planned > Formulas.MaxTotal then
			return false, "Over the " .. Formulas.MaxTotal .. " point cap"
		end
		if total == 0 then
			return false, "Nothing to apply"
		end
		if total > p.statPoints then
			return false, "Not enough stat points"
		end
		local raised = 0
		for stat, n in pairs(plan) do
			p.stats[stat] += n
			raised += n
		end
		p.statPoints -= total
		PS.Recompute(player)
		-- "Train Your Body" counts stat points raised (the Stats window applies a whole plan in one request)
		if R.QuestService then
			R.QuestService.Event(player, "Stat", nil, raised)
		end
		return true, "Stats raised"
	end, 0.3)

	-- 0.1.75: the master spars with you (st.trial.mob next to you); beat him alone in st.trial.seconds = trial passed
	local trials = {} -- player -> mob
	function PS.SwordTrial(player, p, id, st)
		if not (R.WorldBuilder and R.WorldBuilder.NearNPC(player, SwordStyles.Master)) then
			return false, "Talk to the sword master first."
		end
		local ok, why, kind = SwordStyles.CanLearn(p, id)
		if ok or kind ~= "trial" then
			return false, ok and "You already passed that trial." or why
		end
		if trials[player] and not trials[player].dead then
			return false, "Your trial is already on."
		end
		local root = PS.Root(player)
		if not root then
			return false, "No character"
		end
		local at = root.Position + root.CFrame.LookVector * 10 - Vector3.new(0, 3, 0)
		local mob = R.MonsterService.Spawn(st.trial.mob, at, { noRespawn = true, onDeath = function(_, top)
			trials[player] = nil
			if top == player and player.Parent then
				p.swordTrials = type(p.swordTrials) == "table" and p.swordTrials or {}
				p.swordTrials[id] = true
				PS.MarkDirty(player)
				PS.Notify(player, "Trial passed! Master Ironreed will teach you " .. st.name .. ".", "good")
			elseif player.Parent then
				PS.Notify(player, "Trial failed. Come back when you are ready.", "bad")
			end
		end })
		if not mob then
			return false, "The master is not ready."
		end
		trials[player] = mob
		task.spawn(function()
			local ends = os.clock() + st.trial.seconds
			while not mob.dead do
				task.wait(0.5)
				local hum, r = PS.Humanoid(player), PS.Root(player)
				if os.clock() > ends or not player.Parent or not hum or hum.Health <= 0 or not r or (r.Position - at).Magnitude > 90 then
					R.MonsterService.Remove(mob) -- time up / you fell / you left: no pass
					break
				end
			end
		end)
		return true, "Trial: defeat Master Ironreed within " .. st.trial.seconds .. " s!"
	end

	-- 0.1.57 sword styles (Config/SwordStyles): learn one from the sword master, or switch to a learned one anywhere
	Net.Handle("SwordStyle", function(player, data)
		local p = PS.Profile(player)
		local id = type(data) == "table" and data.style
		local st = type(id) == "string" and SwordStyles.Styles[id]
		if not p or not st then
			return false, "Unknown style"
		end
		if data.op == "trial" then
			return PS.SwordTrial(player, p, id, st)
		elseif data.op == "learn" then
			if not (R.WorldBuilder and R.WorldBuilder.NearNPC(player, SwordStyles.Master)) then
				return false, "Only the sword master can teach that."
			end
			local ok, why = SwordStyles.CanLearn(p, id)
			if not ok then
				return false, why
			end
			PS.AddBeli(player, -st.need.beli)
			p.swordStyles = type(p.swordStyles) == "table" and p.swordStyles or {}
			p.swordStyles[id] = true
		elseif data.op ~= "use" or not SwordStyles.Learned(p, id) then
			return false, "You have not learned that style."
		end
		p.swordStyle = id
		PS.FollowWeapon(player, true)
		PS.Recompute(player)
		return true, (data.op == "learn" and "Learned " or "Style: ") .. st.name
	end, 0.5)

	Net.Handle("LearnSkill", function(player, data)
		local p = PS.Profile(player)
		local skill = ClassesCfg.SkillById[data.skillId]
		if not skill then
			return false, "Skill not found"
		end
		if skill.class ~= p.class and skill.class ~= "Common" then
			return false, "Your class cannot learn this skill"
		end
		if not require(Shared.Config.Styles).ArtsOpen(p, skill.class) then -- 0.1.437: learn the style from its trainer first
			return false, require(Shared.Config.Styles).LockText(skill.class, function(id)
				return Islands.ById[id] and Islands.ById[id].name or id
			end)
		end
		local lv = p.skills[skill.id] or 0
		if lv >= 1 then
			return false, "Already learned: buy its upgrade nodes" -- 0.1.84 Skill Tree
		end
		if p.skillPoints < 1 then
			return false, "Not enough skill points"
		end
		p.skillPoints -= 1
		p.skills[skill.id] = lv + 1
		if lv == 0 then
			PS.BarAdd(p, skill.id)
		end
		PS.MarkDirty(player)
		return true
	end, 0.05)

	-- 0.1.84 Skill Tree: buy one upgrade node of a learned skill (Config/SkillTree)
	Net.Handle("BuySkillNode", function(player, data)
		local p = PS.Profile(player)
		local skill = type(data) == "table" and ClassesCfg.SkillById[data.skillId]
		local node = skill and type(data.node) == "string" and SkillTree.Node(skill, data.node)
		if not p or not node then
			return false, "Unknown node"
		end
		-- 0.1.222 Fruits v3 F2b: fruit skill nodes are paid with Fruit Points and kept in the fruit's own state
		if skill.fruit then
			local f = p.fruit
			if not f or f.id ~= skill.fruit or not FruitsCfg.SkillOpen(f, skill) then
				return false, "Unlock the skill with Fruit Mastery first"
			end
			f.nodes = type(f.nodes) == "table" and f.nodes or {}
			local fowned = f.nodes[skill.id] or {}
			if fowned[node.id] then
				return false, "Already bought"
			end
			if not SkillTree.CanBuy(skill, node.id, fowned) then
				return false, "Buy the node before it first"
			end
			if FruitsCfg.FruitPoints(f) < node.cost then
				return false, "Needs " .. node.cost .. " Fruit Point" .. (node.cost > 1 and "s" or "") .. " (1 every " .. FruitsCfg.Points.Every .. " Fruit Mastery)"
			end
			f.spent = (f.spent or 0) + node.cost
			fowned[node.id] = true
			f.nodes[skill.id] = fowned
			R.FruitService.SetAttributes(player, p)
			PS.SetAttributes(player)
			PS.MarkDirty(player)
			return true, skill.name .. ": " .. node.name
		end
		if (p.skills[skill.id] or 0) < 1 then
			return false, "Learn the skill first"
		end
		p.skillNodes = p.skillNodes or {}
		local owned = p.skillNodes[skill.id] or {}
		if owned[node.id] then
			return false, "Already bought"
		end
		if not SkillTree.CanBuy(skill, node.id, owned) then
			return false, "Buy the node before it first"
		end
		if node.favor then
			-- 0.1.234 F5a: the Sea's Favor nodes cost Favor Points (1 every 10 levels) while you still have the Favor
			if not FruitsCfg.HasFavor(p) then
				return false, SN.Text("Sea's Favor is gone (you ate a Cursed Fruit)")
			end
			if FruitsCfg.FavorPoints(p) < node.cost then
				return false, "Needs " .. node.cost .. " Favor Point" .. (node.cost > 1 and "s" or "") .. " (1 every " .. FruitsCfg.Favor.PointEvery .. " levels)"
			end
			p.favorSpent = (p.favorSpent or 0) + node.cost
		elseif p.skillPoints < node.cost then
			return false, "Needs " .. node.cost .. " skill point" .. (node.cost > 1 and "s" or "")
		else
			p.skillPoints -= node.cost
		end
		owned[node.id] = true
		p.skillNodes[skill.id] = owned
		PS.SetAttributes(player)
		PS.MarkDirty(player)
		return true, skill.name .. ": " .. node.name
	end, 0.1)

	-- the whole bar, slot by slot ("" = empty slot); a skill may sit in one slot only
	Net.Handle("SetSkillBar", function(player, data)
		local p = PS.Profile(player)
		if type(data.bar) ~= "table" then
			return false
		end
		local bar, seen = {}, {}
		for i = 1, GameConfig.SkillBarSize do
			local id = data.bar[i]
			local okId = type(id) == "string" and id ~= "" and not seen[id] and usableSkill(p, id)
			bar[i] = okId and id or ""
			if okId then
				seen[id] = true
			end
		end
		p.skillBar = trimBar(bar)
		PS.MarkDirty(player)
		return true
	end)

	-- slingshot ammo pick (Config/Ammo); the shot itself checks you still have some
	Net.Handle("SetAmmo", function(player, data)
		local p = PS.Profile(player)
		local AmmoCfg = require(Shared.Config.Ammo)
		local a = type(data.id) == "string" and AmmoCfg.ById[data.id]
		if not a then
			return false
		end
		if a.item and R.InventoryService.Count(player, a.item) <= 0 then
			return false, "You have no " .. a.name .. " (buy some at the General Store)"
		end
		p.ammo = a.id
		PS.MarkDirty(player)
		return true, a.name .. " loaded"
	end, 0.2)

	-- quick item slots F1-F8: consumable item ids ("" = empty)
	Net.Handle("SetItemBar", function(player, data)
		local p = PS.Profile(player)
		if type(data.bar) ~= "table" then
			return false
		end
		local bar = {}
		for i = 1, GameConfig.ItemBarSize do
			local id = data.bar[i]
			local def = type(id) == "string" and id ~= "" and ItemDB.Get(id)
			bar[i] = (def and def.kind == "Consumable" and not def.special) and id or ""
		end
		p.itemBar = trimBar(bar)
		PS.MarkDirty(player)
		return true
	end)

	Net.Handle("SetAutoSettings", function(player, data)
		local p = PS.Profile(player)
		if type(data.autoSkills) == "table" then
			local a = {}
			for id, v in pairs(data.autoSkills) do
				if type(id) == "string" and (p.skills[id] or R.FruitService.CanSlot(p, id) or R.TokiService.CanSlot(p, id)) and v == true then
					a[id] = true
				end
			end
			p.autoSkills = a
		end
		-- v0.25.71: which skill sets (1-6, Shared/Modules/SkillSets) Auto Battle may use
		if type(data.autoSets) == "table" then
			local a = {}
			for i = 1, 6 do
				a[i] = data.autoSets[i] ~= false
			end
			p.settings.autoSets = a
		end
		-- v0.25.55: F1 HP / F2 SP potion slots: which item ("Auto" or a consumable of that kind) + auto drink below %
		for _, kind in ipairs({ "hp", "sp" }) do
			local item = data[kind .. "Item"]
			if type(item) == "string" then
				local def = ItemDB.Get(item)
				if item == "Auto" or (def and def.kind == "Consumable" and not def.special and (kind == "hp" and def.heal or def.healSp)) then
					p.settings[kind .. "Item"] = item
				end
			end
			if tonumber(data[kind .. "Pct"]) then
				p.settings[kind .. "Pct"] = math.clamp(math.floor(data[kind .. "Pct"]), 0, 95)
			end
		end
		-- v0.25.36: vanity per worn piece { id = itemId, show = bool } (only items that have an accessory model)
		if type(data.gearVisible) == "table" and type(data.gearVisible.id) == "string" and Accessory.Has(data.gearVisible.id) then
			p.settings.hiddenGear = p.settings.hiddenGear or {}
			p.settings.hiddenGear[data.gearVisible.id] = (data.gearVisible.show == false) or nil
			p.settings.hideGear = nil -- the old all-or-nothing switch is gone
			task.defer(R.WeaponService.RefreshOutfit, player)
		end
		if data.autoStats ~= nil then
			p.settings.autoStats = nil -- 0.1.141: Auto upgrade is retired (see PS.AutoStats)
		end
		if tonumber(data.autoRadius) then
			local ab = GameConfig.AutoBattle
			p.settings.autoRadius = math.clamp(math.floor(data.autoRadius), ab.MinRadius, ab.SearchRadius)
		end
		PS.MarkDirty(player)
		return true
	end)

	Net.Handle("SaveClientSettings", function(player, data)
		local p = PS.Profile(player)
		if type(data.settings) ~= "table" then
			return false
		end
		local clean = {}
		local n = 0
		for k, v in pairs(data.settings) do
			-- "keys" = rebound hotkeys, a longer "Action=Key;..." string (client Controllers/Hotkeys)
			if type(k) == "string" and #k <= 24 and (type(v) == "number" or type(v) == "boolean" or (type(v) == "string" and #v <= ((k == "keys" or k == "mapSeen") and 600 or 16))) then
				clean[k] = v
				n += 1
				if n >= 32 then -- 0.1.452: 21 client keys now (voice slider), room to grow
					break
				end
			end
		end
		p.settings.client = clean
		return true
	end, 1)

	-- Switch class at a Job Master. Progress is saved per class, so switching back resumes where you left off.
	-- First switch: needs Job Lv.10 and is free. Later switches cost Base Lv x ClassSwitchCostPerLevel Doubloons.
	Net.Handle("ChangeJob", function(player, data)
		-- remake R3: no Job classes. The weapon you hold picks your Weapon Arts (PS.FollowWeapon); the old switch is off.
		if GameConfig.WeaponArts then
			return false, "No classes any more: equip a weapon to use its arts"
		end
		local p = PS.Profile(player)
		local target = Classes[data.class]
		if not target or target.tier ~= 1 then
			return false, "Invalid class"
		end
		if data.class == p.class then
			return false, "You already are a " .. target.name
		end
		if not R.WorldBuilder.NearNPC(player, "JobMaster") then
			return false, "Talk to a Job Master"
		end
		p.classProgress = p.classProgress or {}
		p.classSwitches = p.classSwitches or 0
		if p.classSwitches == 0 and p.jobLevel < GameConfig.JobChangeLevel then
			return false, "Reach Job Lv." .. GameConfig.JobChangeLevel .. " first"
		end
		local cost = p.classSwitches == 0 and 0 or p.baseLevel * GameConfig.ClassSwitchCostPerLevel
		local usedVoucher = false
		if cost > 0 and p.perks and (p.perks.freeSwitch or 0) > 0 then
			p.perks.freeSwitch -= 1 -- Class Switch Voucher from the Pearl Shop
			cost = 0
			usedVoucher = true
		end
		if cost > 0 and not PS.AddBeli(player, -cost) then
			return false, "Switching costs " .. cost .. " Doubloons"
		end
		local _ = usedVoucher
		-- save the current class, load (or start) the target class
		local oldClass = p.class
		p.classProgress[p.class] = { jobLevel = p.jobLevel, jobExp = p.jobExp }
		local saved = p.classProgress[data.class]
		local fresh = saved == nil
		p.class = data.class
		p.jobLevel = saved and saved.jobLevel or 1
		p.jobExp = saved and saved.jobExp or 0
		p.classSwitches += 1
		if fresh then
			p.skillPoints += 1
			R.InventoryService.AddItem(player, target.weapons[1] .. "_Plain", 1)
		end
		-- unequip a weapon the new class cannot use
		local wEntry = p.equipment.weapon and Formulas.FindItem(p, p.equipment.weapon)
		if wEntry then
			local def = require(Shared.Modules.ItemDB).Get(wEntry.id)
			if def and not table.find(target.weapons, def.weaponType) then
				p.equipment.weapon = nil
			end
		end
		-- then hand them the best weapon of the new class that they own (highest grade, then refine); the player can
		-- change it afterwards (owner: switching class auto-equips the class weapon)
		if not p.equipment.weapon then
			local best, bestScore
			for _, e in ipairs(p.inventory) do
				local def = ItemDB.ForEntry(e)
				if def and def.kind == "Weapon" and table.find(target.weapons, def.weaponType) and (def.reqLevel or 1) <= p.baseLevel then
					local g = ItemDB.Grade(def)
					local score = (g and g.rank or 1) * 100 + (e.asc or 0) * 60 + (e.refine or 0)
					if not bestScore or score > bestScore then
						best, bestScore = e, score
					end
				end
			end
			if best then
				p.equipment.weapon = best.uid
			end
		end
		-- each class keeps its own bar: save the old one, restore (or build) the new one. Skills of other classes stay
		-- learned but cannot be used here; Common and fruit skills come along. Every learned skill of the class gets a slot.
		p.classBars = p.classBars or {}
		p.classBars[oldClass] = table.clone(p.skillBar)
		local bar = {}
		for i, id in ipairs(p.classBars[p.class] or p.skillBar) do
			bar[i] = (id ~= "" and usableSkill(p, id)) and id or ""
		end
		p.skillBar = trimBar(bar)
		for _, sk in ipairs(target.skills) do
			if (p.skills[sk.id] or 0) > 0 then
				PS.BarAdd(p, sk.id)
			end
		end
		PS.Recompute(player)
		local root = PS.Root(player)
		if root then
			Net.FX("JobChange", { pos = root.Position, color = target.color }, root.Position, 400)
		end
		if fresh then
			Net.PushAll("Announce", { text = player.DisplayName .. " became a " .. target.name .. "!" })
		end
		return true, (fresh and "You are now a " or "Welcome back, ") .. target.name .. (cost > 0 and ("  (-" .. cost .. " Doubloons)") or "")
	end, 1)

end

-- the saved logout spot as a spawn CFrame, or nil when it is gone / in the water / no longer standable
function PS.LastPosCFrame(p, char)
	local lp = p.lastPos
	if type(lp) ~= "table" or type(lp[1]) ~= "number" or type(lp[2]) ~= "number" or type(lp[3]) ~= "number" then
		return nil
	end
	local at = Vector3.new(lp[1], lp[2], lp[3])
	if at.Y < GameConfig.SeaLevel + 1 then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local hit = workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), params)
	if not hit or hit.Material == Enum.Material.Water or hit.Instance.Name == "Water" or hit.Instance.Name == "CalmWater" then
		return nil
	end
	return CFrame.new(hit.Position + Vector3.new(0, 3, 0))
end

function PS.UnlockIsland(player, islandId)
	local p = PS.Profile(player)
	if p and not p.unlocked[islandId] then
		p.unlocked[islandId] = true
		local island = Islands.ById[islandId]
		Net.Push(player, "IslandDiscovered", { id = islandId, name = island.name, subtitle = island.subtitle })
		PS.MarkDirty(player)
		-- 0.1.81 (owner): exploring pays EXP (a share of your current level's bar, so it matters at every level)
		local exp = math.floor(Formulas.BaseExpToNext(p.baseLevel) * GameConfig.CombatExp.IslandShare)
		task.defer(PS.GiveExp, player, exp, math.floor(exp * 0.5), nil, { kind = "explore" })
		if R.RecruitService then
			task.defer(R.RecruitService.Ideal, player, "Discover") -- N6 (Horizon)
		end
	end
	if p then
		p.lastIsland = islandId
	end
end

function PS.Start()
	setupHandlers()
	setupMenuHandlers()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, pl in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, pl)
	end
	Players.PlayerRemoving:Connect(function(player)
		R.MarketService.CloseStall(player)
		R.ShipService.DespawnShipOf(player)
		R.ShipyardService.ExitBuild(player)
		R.PartyService.Leave(player)
		R.DataService.Release(player)
		derived[player] = nil
		dirty[player] = nil
		sentJson[player] = nil
	end)
	-- Debounced profile sync to the client
	task.spawn(function()
		while true do
			task.wait(0.25)
			for player in pairs(dirty) do
				dirty[player] = nil
				if player.Parent then
					sync(player)
				end
			end
		end
	end)
	-- Overboard: sinking below the sea, or swimming longer than your breath lasts, washes you back ashore.
	-- (The client floats you at the surface; this check is the authority, so a modified client cannot swim forever.)
	local swimTime = {}
	local SWIM = GameConfig.Swim
	local function nearIsland(pos)
		for _, isl in ipairs(Islands.List) do
			local d = (Vector2.new(pos.X - isl.x, pos.Z - (isl.z or 0))).Magnitude
			if d < isl.radius + 8 then
				return true
			end
		end
		return false
	end
	local underTime = {}
	local seaBreath, gulpAt = {}, {} -- fruit users in the sea (0.1.331)
	Players.PlayerRemoving:Connect(function(pl)
		swimTime[pl] = nil
		underTime[pl] = nil
		seaBreath[pl] = nil
		gulpAt[pl] = nil
		rejoined[pl] = nil
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.5 then
			return
		end
		acc = 0
		for _, player in ipairs(Players:GetPlayers()) do
			local root = PS.Root(player)
			local hum = PS.Humanoid(player)
			local onShip = root and R.ShipService.IsOnShip(player)
			local inSea = root and hum and hum.Health > 0 and not onShip and root.Position.Y < GameConfig.SeaLevel + 0.5 and not nearIsland(root.Position)
			-- 0.1.61: remember the last spot you STOOD on an island (rejoin puts you back there; saved with the profile)
			if root and hum and hum.Health > 0 and not onShip and not inSea and nearIsland(root.Position) then
				local fm = hum.FloorMaterial
				local p = fm ~= Enum.Material.Air and fm ~= Enum.Material.Water and PS.Profile(player)
				if p then
					local at = root.Position
					p.lastPos = { math.floor(at.X * 10) / 10, math.floor(at.Y * 10) / 10, math.floor(at.Z * 10) / 10 }
				end
			end
			-- 0.1.339 (owner): swim time and breath come back gradually (GameConfig.Swim.Recover), as on the client
			local REC = SWIM.Recover
			swimTime[player] = inSea and (swimTime[player] or 0) + 0.5 or math.max(0, (swimTime[player] or 0) - REC.SeaLand * 0.5)
			-- diving (v0.22.4): breath only drains with the head under water, and refills fast at the surface
			local under = inSea and root.Position.Y < GameConfig.SeaLevel - SWIM.SurfaceOffset - 2
			underTime[player] = under and (underTime[player] or 0) + 0.5 or math.max(0, (underTime[player] or 0) - (inSea and REC.BreathSurface or REC.BreathLand) * 0.5)
			local sank = root and hum and hum.Health > 0 and root.Position.Y < GameConfig.SeaLevel - SWIM.MaxDepth - 12 and not onShip
			-- Cursed Fruit users cannot swim: the sea drags them under and they DROWN (HP drains) until they get out or die
			local drowning = player:GetAttribute("Fruit") ~= nil and inSea and root.Position.Y < GameConfig.SeaLevel - 1 and swimTime[player] >= FruitsCfg.SinkSeconds
			-- 0.1.331 (owner): the sea drains a fruit user's breath in gulps (1/Chunks every ChunkEvery s, player
			-- attribute SeaBreath 0..1 drawn by Controllers/Swim); HP only drains once the breath is gone
			local DR = FruitsCfg.Drown
			if drowning then
				local b = seaBreath[player] or 1
				gulpAt[player] = (gulpAt[player] or 0) + 0.5
				if gulpAt[player] >= DR.ChunkEvery and b > 0 then
					gulpAt[player] = 0
					b = math.max(0, b - 1 / DR.Chunks)
					if b < 1e-3 then
						b = 0
					end
				end
				seaBreath[player] = b
				player:SetAttribute("SeaBreath", b)
				if b <= 0 then
					hum.Health = math.max(0, hum.Health - hum.MaxHealth * FruitsCfg.DrownPerSecond * 0.5)
				end
				if not player:GetAttribute("Drowning") then
					player:SetAttribute("Drowning", true)
					PS.Notify(player, SN.Text("You're drowning! Cursed Fruit users can't swim - get out of the water!"), "bad")
				end
			else
				player:SetAttribute("Drowning", nil)
				gulpAt[player] = 0
				local b = seaBreath[player]
				if b then
					b = (hum and hum.Health > 0) and math.min(1, b + DR.RefillPerSecond * 0.5) or 1 -- full again after a respawn
					seaBreath[player] = b < 1 and b or nil
					player:SetAttribute("SeaBreath", b < 1 and b or nil)
				end
			end
			if not drowning and (sank or swimTime[player] > SWIM.SeaSeconds * (1 + (player:GetAttribute("SeaTimeBonus") or 0)) + 3 or (underTime[player] or 0) > SWIM.BreathSeconds * (player:GetAttribute("Heritage") == "Tidekin" and 1.6 or 1) * (player:GetAttribute("SeaFavor") and FruitsCfg.Favor.Breath or 1) * (1 + (player:GetAttribute("BreathBonus") or 0)) + 3) then
				local p = PS.Profile(player)
				if p then
					swimTime[player] = 0
					underTime[player] = 0
					hum.Health = math.max(1, hum.Health - hum.MaxHealth * 0.1)
					PS.TeleportTo(player, PS.SpawnCFrame(p.lastIsland), true)
					PS.Notify(player, "Out of breath! The waves washed you ashore... (sail a ship to cross the sea)", "bad")
				end
			end
		end
	end)
end

return PS
