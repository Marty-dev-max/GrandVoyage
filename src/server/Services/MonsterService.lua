-- MonsterService: spawning, AI, damage, EXP, loot and card drops
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Reach = require(Shared.Modules.Reach)
local Monsters = require(Shared.Config.Monsters)
local DamageTypes = require(Shared.Config.DamageTypes)
local GameConfig = require(Shared.Config.GameConfig)
local TokiGain = require(Shared.Config.Toki).Mastery.Gain -- F9 Toki Mastery EXP
local Islands = require(Shared.Config.Islands)
local ItemDB = require(Shared.Modules.ItemDB)
local WeaponInfo = require(Shared.Modules.WeaponInfo)
local WeaponSkills = require(Shared.Config.WeaponSkills)
local Net = require(Shared.Modules.Net)
local BossCine = require(Shared.Config.BossCine)
local Anim = require(Shared.Modules.Anim)
local SerpentChain = require(Shared.Modules.SerpentChain)
local ModelFactory = require(script.Parent.Parent.World.ModelFactory)
local Brain = require(script.Parent.MobBrain) -- remake R6: senses, allies, guard, morale
local Nav = require(script.Parent.MobNav) -- remake: shortcut / path / stuck / separation (recast-navigation skill)
local Tac = require(script.Parent.MobTactics) -- U2: guard break, feint, leap, deflect, pack turns
local Life = require(script.Parent.MobLife) -- U6 Legends: camp routines, alarm whistle, Elite Commander, skirmishes
local Moves = require(script.Parent.BossMoves) -- C3: named boss moves with frame data (Config/BossMoves)
local Fighter = require(script.Parent.MobFighter) -- 0.1.347: humanoids swing player combos, stance, skill wind-ups
local HitboxDebug = require(script.Parent.HitboxDebug) -- 0.1.96: Dev tab Hitboxes
local Hitbox = require(Shared.Modules.Hitbox) -- 0.1.365 Combat NPCs (MobFighter) strike with a frontal box
local HitboxCfg = require(Shared.Config.Hitboxes)
local Shots = require(script.Parent.Shots) -- 0.1.133: ranged attacks fly real projectiles (stop on walls)
local ProjCfg = require(Shared.Config.Projectiles)
-- 0.1.87 color cues: the specials (charges, slams, sweeps, bites) are PURPLE = dodge only (no parry, no block)
local UNPARRY = { unparryable = true }
local ST = GameConfig.Stance

local MS = {}
local R
local mobs = {} -- uid -> mob
local byModel = {} -- model -> mob
local nextUid = 0
local folder

function MS.Init(registry)
	R = registry
	Brain.Init(registry, MS, mobs)
	Tac.Init(registry, Brain, mobs)
	Moves.Init(registry, MS)
	Life.Init(registry, MS, mobs, Brain)
	MS.Life = Life
	Nav.Init(mobs)
	folder = Instance.new("Folder")
	folder.Name = "Monsters"
	folder.Parent = workspace
end

local function groundAt(x, z, fromY)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace:FindFirstChild("World") }
	local hit = workspace:Raycast(Vector3.new(x, fromY or 400, z), Vector3.new(0, -800, 0), params)
	return hit and hit.Position or Vector3.new(x, 8, z)
end
MS.GroundAt = groundAt

-- v0.25.137 (owner reference clip): bosses publish their drop table + the focus type as model attributes; the HUD
-- target panel shows them with the live DAMAGE PROGRESS (damage each player dealt / max HP, attribute DmgShare)
local function bossAttrs(mob)
	local def = mob.def
	local lines = {}
	for _, d in ipairs(def.drops or {}) do
		local it = ItemDB.Get(d[1])
		if it then
			table.insert(lines, { it.name, d[2] })
		end
	end
	if def.card and def.cardChance and def.cardChance > 0 and ItemDB.Get(def.card) then
		table.insert(lines, { "Card: " .. def.name, def.cardChance })
	end
	local bd = GameConfig.BladeDrop
	if bd and bd.BossChance then
		table.insert(lines, { "Mystery Blade", bd.BossChance })
	end
	table.sort(lines, function(x, y)
		return x[2] > y[2]
	end)
	while #lines > 6 do
		table.remove(lines, 1) -- keep the rare ones, they are what players hunt for
	end
	local parts = {}
	for _, l in ipairs(lines) do
		table.insert(parts, (l[1]:gsub("[|;]", "")) .. "|" .. l[2])
	end
	mob.model:SetAttribute("BossDrops", table.concat(parts, ";"))
	-- remake: the damage type this boss is weak to (Config/DamageTypes)
	local _, weak = DamageTypes.Pair(def.id)
	mob.model:SetAttribute("BossFocus", weak)
end

local function shareUpdate(mob)
	-- throttled: "Name|UserId|share;..." best first, at most 8 players
	local now = os.clock()
	if now - (mob.shareAt or 0) < 0.2 then
		return
	end
	mob.shareAt = now
	local total, list = 0, {}
	for pl, dmg in pairs(mob.damageBy) do
		if pl.Parent then
			total += dmg
			table.insert(list, { pl, dmg })
		end
	end
	table.sort(list, function(x, y)
		return x[2] > y[2]
	end)
	local parts = {}
	for i = 1, math.min(8, #list) do
		local pl = list[i][1]
		-- v0.25.139 (owner): progress = damage dealt / the boss's max HP (grows as you hit, not a 100% share)
		table.insert(parts, (pl.DisplayName:gsub("[|;]", "")) .. "|" .. pl.UserId .. "|" .. string.format("%.4f", math.min(1, list[i][2] / math.max(1, mob.maxHp))))
	end
	mob.model:SetAttribute("DmgShare", table.concat(parts, ";"))
end

local function makeBar(mob)
	if mob.def.isBoss then
		pcall(bossAttrs, mob)
	end
	local root = mob.root
	local elite = mob.def.mini ~= nil -- v0.25.148 mini boss: gold ELITE plate, no boss intro / music
	local bb = ModelFactory.Billboard(root, mob.def.name, (elite and "ELITE  " or "") .. "Lv." .. mob.def.level .. "  " .. string.rep("★", mob.def.stars or 1),
		mob.def.isBoss and Color3.fromRGB(255, 90, 90) or elite and Color3.fromRGB(255, 205, 70) or Color3.new(1, 1, 1), 3 + (mob.def.style.scale or 1) * 2.5)
	-- 0.1.357 (owner: "no emoji"): the weak / resist damage-type chips (fist / blade icons above the name) are gone
	-- the plate grows a row on top for the chips (a BillboardGui clips everything outside its box); 0.1.107 (S2 QA):
	-- the bottom BAR_ROOM px belong to the HP + stance bars (CreatureAnim moves the HP bar to -15, stance at -4), the
	-- name and "Lv." stay above them (the bar used to cover the level line)
	local BAR_ROOM = 17
	local top = 0
	local title, sub = bb:FindFirstChild("Title"), bb:FindFirstChild("Subtitle")
	if title then
		title.Position = UDim2.fromScale(0, top)
		title.Size = UDim2.new(1, 0, 0.55 * (1 - top), -BAR_ROOM * 0.55)
	end
	if sub then
		sub.Position = UDim2.new(0, 0, top + 0.55 * (1 - top), -BAR_ROOM * 0.55)
		sub.Size = UDim2.new(1, 0, 0.4 * (1 - top), -BAR_ROOM * 0.4)
	end
	bb.Size = UDim2.fromOffset(mob.def.isBoss and 260 or elite and 210 or 170, math.floor((68 + BAR_ROOM) / (1 - top)))
	bb.MaxDistance = mob.def.isBoss and 260 or elite and 160 or 110
	local back = Instance.new("Frame")
	back.Name = "HPBack"
	back.Size = UDim2.new(0.8, 0, 0, 5)
	back.Position = UDim2.new(0.1, 0, 1, -12)
	back.BackgroundColor3 = Color3.fromRGB(40, 14, 18)
	back.BorderSizePixel = 0
	back.Parent = bb
	-- 0.1.357 (owner, Cube World reference): square corners, thin (was rounded green / gold). 0.1.360 (owner): red for
	-- every monster / enemy person; blue is only for your crew's sailors (RecruitService "CrewHp")
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(232, 52, 52)
	fill.BorderSizePixel = 0
	fill.Parent = back
	mob.hpFill = fill
	-- 0.1.87 Stance (yellow, under the HP bar, hidden while empty): full = STAGGERED (MS.AddStance)
	local sback = Instance.new("Frame")
	sback.Name = "StanceBack"
	sback.Size = UDim2.new(0.7, 0, 0, 4)
	sback.Position = UDim2.new(0.15, 0, 1, -4)
	sback.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	sback.BorderSizePixel = 0
	sback.Visible = false
	sback.Parent = bb
	local sfill = Instance.new("Frame")
	sfill.Name = "Fill"
	sfill.Size = UDim2.fromScale(0, 1)
	sfill.BackgroundColor3 = Color3.fromRGB(255, 205, 50)
	sfill.BorderSizePixel = 0
	sfill.Parent = sback
	mob.stanceFill = sfill
end

local function stanceBar(mob)
	if mob.stanceFill then
		local q = math.floor(math.clamp((mob.stance or 0) / ST.Max, 0, 1) * 25 + 0.5) / 25 -- steps: fewer replications
		if q ~= mob.stanceShown then
			mob.stanceShown = q
			mob.stanceFill.Size = UDim2.fromScale(q, 1)
			mob.stanceFill.Parent.Visible = q > 0
		end
	end
end

-- 0.1.87 Stance: flat (a parry's share) or from a player hit (damage, the attacker's postureDmg, riposte / heavy opts)
function MS.AddStance(mob, flat, player, dmg, opts)
	if mob.dead or not mob.root or mob.sea or mob.chain or mob.def.static or mob.opts.static then
		return
	end
	local now = os.clock()
	if mob.staggerUntil and now < mob.staggerUntil then
		return
	end
	local add = flat
	if not add then
		local d = player and R.PlayerService.Derived(player)
		add = (ST.Hit + (dmg or 0) / math.max(1, mob.maxHp) * ST.K) * (1 + (d and d.postureDmg or 0))
		if opts and opts.riposte then
			add += ST.Riposte
		end
		if opts and (opts.knockPower or 0) >= 2 then
			add *= ST.Heavy
		end
	end
	if mob.def.isBoss or mob.def.mini then
		add *= ST.BossK
	end
	if mob.openUntil and now < mob.openUntil then
		add *= Moves.Cfg.OpenStance -- C3 punish window after a named move
	end
	mob.stance = (mob.stance or 0) + add
	mob.stanceAt = now
	if mob.stance >= ST.Max then
		mob.stance = 0
		mob.staggerUntil = now + ST.Stagger
		mob.knockUntil = math.max(mob.knockUntil or 0, now + ST.Stagger)
		if mob.hum then
			mob.hum:MoveTo(mob.root.Position)
		end
		local at = mob.root.Position + Vector3.new(0, 3, 0)
		Net.FX("Guard", { kind = "break", pos = at }, at, 200)
		Net.FX("Miss", { pos = at + Vector3.new(0, 1.5, 0), text = "STAGGERED!" }, at, 200)
	end
	stanceBar(mob)
end

local function updateBar(mob)
	if mob.hpFill then
		mob.hpFill.Size = UDim2.new(math.clamp(mob.hp / mob.maxHp, 0, 1), 0, 1, 0)
	end
	mob.model:SetAttribute("HP", mob.hp)
end
MS.UpdateBar = updateBar -- U3 VeteranService (HP changes on promote / demote)

-- opts: { zone = {center=Vector3, radius}, onDeath = fn(mob, killer), noRespawn = bool, parent = Instance, hpMult = n,
--   def = a ready definition (ship crew scale theirs), model = a ready model already placed (ship crew figures) }
-- Roblox's own R15 idle / walk animations (free for every game) for the voxel humanoid monsters
local R15_LOOPS = { Idle = "rbxassetid://507766388", Walk = "rbxassetid://507777826" }
local function r15Loop(hum, key, weight)
	local animator = Anim.Animator(hum)
	if not animator then
		return nil
	end
	local a = Instance.new("Animation")
	a.Name = "Mob" .. key
	a.AnimationId = R15_LOOPS[key]
	local ok, tr = pcall(animator.LoadAnimation, animator, a)
	if not ok then
		return nil
	end
	tr.Looped = true
	tr.Priority = Enum.AnimationPriority.Core
	tr:Play(0, weight)
	return tr
end

-- voxel monsters animate with real animations played here on the server (they replicate to every client):
-- an idle loop underneath, a walk loop whose weight follows the speed, attack + hit one-shots.
-- 0.1.340: also called by wake(); sleep() stops every track (172 sleeping monsters kept 529 loops playing)
function MS.StartLoops(mob)
	local model, hum = mob.model, mob.hum
	if mob.dead or mob.dormant or not hum or not model.Parent or not model:GetAttribute("RealModel") then
		return
	end
	if model:GetAttribute("R15Mob") then
		-- voxel humanoids (v0.25.32): Roblox's default R15 idle / walk, a player clip to attack, Hurt when hit
		r15Loop(hum, "Idle", 1)
		mob.walkTrack = r15Loop(hum, "Walk", 0.01)
		mob.walkRate = 14
		-- 0.1.327: backpedal while backing off facing the player (the player's Shift Lock back-walk, legs only)
		if Anim.Playable("Loco_Back") then
			mob.backTrack = Anim.Play(hum, "Loco_Back", { fade = 0, weight = 0.01 })
			mob.backRate = 10
		end
		mob.attackClip = model:GetAttribute("AttackClip")
		mob.hitClip = "Hurt"
		Fighter.Setup(mob) -- 0.1.347: melee humanoids fight with their weapon's player combo + stance
		-- 0.1.185: a carry loop over the upper body (rifle monsters hold the musket at port arms)
		local hold = model:GetAttribute("HoldClip")
		if hold then
			Anim.Play(hum, hold, { fade = 0 })
		end
	else
		Anim.Play(hum, "Mon_Idle", { fade = 0 })
		mob.walkTrack = Anim.Play(hum, "Mon_Walk", { fade = 0, weight = 0.01 })
		-- 0.1.327: a wary backpedal while backing off facing the player (runtime build in Studio until uploaded)
		if Anim.Playable("Mon_StepBack") then
			mob.backTrack = Anim.Play(hum, "Mon_StepBack", { fade = 0, weight = 0.01 })
			mob.backRate = 6
		end
	end
	mob.walkW = 0
end

function MS.Spawn(monsterId, position, opts)
	opts = opts or {}
	local def = opts.def or Monsters[monsterId]
	if not def then
		warn("unknown monster", monsterId)
		return nil
	end
	nextUid += 1
	local model = opts.model or ModelFactory.Monster(def)
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	local hum = model:FindFirstChildOfClass("Humanoid")
	local mob = {
		uid = nextUid,
		def = def,
		model = model,
		root = root,
		hum = hum,
		hp = math.floor(def.hp * (opts.hpMult or 1)),
		maxHp = math.floor(def.hp * (opts.hpMult or 1)),
		home = position,
		zone = opts.zone,
		opts = opts,
		damageBy = {},
		lastAttack = 0,
		lastMove = 0,
		nextWander = os.clock() + math.random() * 5,
		nextSpecial = os.clock() + 8,
	}
	model:SetAttribute("MobUid", mob.uid)
	model:SetAttribute("MonsterId", def.id)
	model:SetAttribute("Level", def.level)
	model:SetAttribute("MaxHP", mob.maxHp)
	model:SetAttribute("Boss", def.isBoss == true)
	model:SetAttribute("Elite", def.mini ~= nil)
	if not opts.model then
		model:PivotTo(CFrame.new(position + Vector3.new(0, 4 + (def.style.scale or 1) * 2, 0)) * CFrame.Angles(0, math.random() * 6.28, 0))
	end
	if hum then
		hum.WalkSpeed = def.moveSpeed
		hum.MaxHealth = 1e9 -- real HP lives in mob.hp (Humanoid is only used for walking)
		hum.Health = 1e9
		hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
		hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
		hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	end
	if not opts.model then
		model.Parent = opts.parent or folder
	end
	if root and root:IsDescendantOf(workspace) and not opts.model then
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end
	makeBar(mob)
	updateBar(mob)
	-- voxel monsters animate with real animations played here on the server (they replicate to every client):
	-- an idle loop underneath, a walk loop whose weight follows the speed, attack + hit one-shots
	if hum and model:GetAttribute("RealModel") then
		task.defer(function()
			MS.StartLoops(mob)
		end)
	end
	Brain.Setup(mob)
	mobs[mob.uid] = mob
	byModel[model] = mob
	-- v0.25.1: clients near by see it assemble out of blocks (MobSpawn FX)
	Net.FX("MobSpawn", { model = model, pos = position }, position, 180)
	-- 0.1.398 (owner): opts.cine = { player, id } plays the boss intro cinematic (Config/BossCine) for that one player
	-- (model attributes CineFor = their UserId + CineId, read by the client's BossIntro instead of its plain intro);
	-- the boss holds its attacks for `freeze` s from now (every attack gate checks mob.noAttackUntil)
	local cine = opts.cine
	if cine and cine.player and cine.player.Parent then
		local c = BossCine.Get(cine.id or def.id)
		mob.noAttackUntil = os.clock() + c.freeze
		model:SetAttribute("CineId", cine.id or def.id)
		model:SetAttribute("CineFor", cine.player.UserId)
	end
	return mob
end

function MS.FromInstance(inst)
	if typeof(inst) ~= "Instance" then
		return nil
	end
	local m = inst
	while m and m ~= workspace do
		if byModel[m] then
			return byModel[m]
		end
		m = m.Parent
	end
	return nil
end

function MS.InRadius(pos, radius)
	local out = {}
	for _, mob in pairs(mobs) do
		if not mob.dead and mob.root and Reach.Gap(pos, mob.model) <= radius then
			table.insert(out, mob)
		end
	end
	return out
end

-- remake R2: what kind of foe this was, for the Origin reward perks (OriginService.RewardMult)
local function rewardSrcOf(def)
	return { kind = def.isBoss and "boss" or "mob", human = R.OriginService.IsHuman(def) }
end

local function rollDrops(player, def, mult, pos)
	local d = R.PlayerService.Derived(player)
	if R.StoreService and R.StoreService.BoostActive(player, "drop") then
		mult = (mult or 1) * 2 -- Store 2x Drop
	end
	local got = {}
	for _, drop in ipairs(def.drops or {}) do
		local id, chance, mn, mx = drop[1], drop[2], drop[3] or 1, drop[4] or 1
		if math.random() < chance * (mult or 1) then
			local qty = math.random(mn, mx)
			if R.InventoryService.AddItem(player, id, qty) then
				table.insert(got, { id = id, qty = qty })
			end
		end
	end
	-- v0.25.124 blades (GameConfig.BladeDrop): bosses roll a Twenty Tides blade, other monsters a Forty Fathoms one
	local bd = GameConfig.BladeDrop
	local tier = def.isBoss and "Tide" or ((def.level or 0) >= bd.MobLevel and "Fathom")
	local list = tier and ItemDB.Blades[tier]
	if list and math.random() < (def.isBoss and bd.BossChance or bd.MobChance) * (mult or 1) then
		local id = list[math.random(#list)]
		if R.InventoryService.AddItem(player, id, 1) then
			table.insert(got, { id = id, qty = 1 })
			if def.isBoss then
				Net.PushAll("Announce", { text = "⚔️ " .. player.DisplayName .. " found " .. ItemDB.Get(id).name .. "!", kind = "card", rarity = ItemDB.Get(id).rarity })
			end
		end
	end
	-- Cards (remake: no luck attribute, the plain chance)
	local luk = 0
	if def.card and ItemDB.Get(def.card) and math.random() < def.cardChance * (1 + luk * 0.003) then
		if R.InventoryService.AddItem(player, def.card, 1) then
			table.insert(got, { id = def.card, qty = 1, card = true })
			Net.PushAll("Announce", { text = "✨ " .. player.DisplayName .. " obtained " .. ItemDB.Get(def.card).name .. "!", kind = "card", rarity = ItemDB.Get(def.card).rarity })
			if ItemDB.Get(def.card).rarity == "Mythic" then
				R.WorldFirstService.Claim(player, "MythicCard")
			end
		end
	end
	local beli = def.beli and math.random(def.beli[1], def.beli[2]) or 0
	if beli > 0 then
		beli = math.floor(beli * (1 + (d and d.beliPct or 0)) * R.OriginService.RewardMult(R.PlayerService.Profile(player), rewardSrcOf(def), "beli"))
		if d and (d.doubleBeli or 0) > 0 and math.random() < d.doubleBeli then
			beli *= 2 -- 0.1.83 talents Midas Grip / Golden Wake
		end
		R.PlayerService.AddBeli(player, beli)
	end
	-- pos: where the loot bursts out on the client before flying into the HUD
	Net.Push(player, "Loot", { items = got, beli = beli, pos = pos })
	return got
end
MS.RollDrops = rollDrops

local function respawnLater(mob)
	local def = mob.def
	if mob.zone and not mob.opts.noRespawn then
		task.delay(def.respawn, function()
			local z = mob.zone
			local a = math.random() * math.pi * 2
			local r = math.random() * z.radius
			local pos = groundAt(z.center.X + math.cos(a) * r, z.center.Z + math.sin(a) * r)
			MS.Spawn(def.id, pos, mob.opts)
		end)
	end
end

-- EXP (shared by damage), quest kill events, the Index and the loot. o (remake R6 surrender): { to = the player
-- who gets the loot (a robbed monster), noDrops = true (a spared one: EXP only) }. Returns the top damager.
-- R4 boss farm: a Boss Seal of this boss for everyone who earned its loot (Config/GearSets: SealCost buys a piece)
local GearSets = require(Shared.Config.GearSets)
local function sealFor(pl, def)
	local set = GearSets.ByBoss[def.id]
	local p = set and R.PlayerService.Profile(pl)
	if p then
		p.bossSeals = p.bossSeals or {}
		p.bossSeals[def.id] = (p.bossSeals[def.id] or 0) + 1
		R.PlayerService.MarkDirty(pl)
		R.PlayerService.Notify(pl, string.format("+1 %s Seal (%d / %d for a %s piece)", def.name, p.bossSeals[def.id], GearSets.SealCost, set.name), "good")
	end
end

-- 0.1.81 (owner): tougher monsters pay more EXP, weaker ones less (GameConfig.CombatExp)
local CE = GameConfig.CombatExp
local function levelMult(pl, def)
	local p = R.PlayerService.Profile(pl)
	local gap = (def.level or 1) - (p and p.baseLevel or 1)
	return math.clamp(1 + gap * CE.LevelStep, CE.MinMult, 1 + CE.MaxBonus)
end

-- EXP paid per hit (by the share of its HP the hit took); fractions carry over so small hits still add up
local function hitExp(mob, pl, dealt)
	if dealt <= 0 or not mob.def.exp then
		return
	end
	local m = levelMult(pl, mob.def) * math.min(dealt, mob.maxHp) / mob.maxHp * CE.HitShare
	mob.hitExp = mob.hitExp or {}
	local acc = (mob.hitExp[pl] or { 0, 0 })
	acc[1] += mob.def.exp * m
	acc[2] += (mob.def.jobExp or 0) * m
	local b, j = math.floor(acc[1]), math.floor(acc[2])
	if b > 0 or j > 0 then
		acc[1] -= b
		acc[2] -= j
		R.PlayerService.GiveExp(pl, b, j, mob.root and mob.root.Position, rewardSrcOf(mob.def))
	end
	mob.hitExp[pl] = acc
end

local function rewards(mob, o)
	o = o or {}
	local def = mob.def
	local rewardSrc = rewardSrcOf(def) -- remake R2: Origin perks (boss / monster, humanoid or not)
	-- EXP is shared by damage contribution
	local top, topDmg = nil, 0
	for pl, dmg in pairs(mob.damageBy) do
		if pl.Parent then
			local share = math.clamp(dmg / mob.maxHp, 0, 1) * (1 - CE.HitShare) * levelMult(pl, def) -- the rest came per hit
			R.PartyService.ShareExp(pl, def.exp * share, def.jobExp * share, mob.root.Position, rewardSrc)
			R.QuestService.Event(pl, "Kill", def.id)
			R.LegendService.Event(pl, "Kill", def.id, { flawless = not (mob.hurt and mob.hurt[pl]), since = mob.fightAt and mob.fightAt[pl], level = def.level, secret = def.secret }) -- U1 Legends (U8: since + level + secret mini boss)
			local pp = R.PlayerService.Profile(pl) -- v0.25.127 Index: defeated count per monster
			local wid = pp and WeaponInfo.WeaponId(pp)
			if wid and WeaponSkills.ByWeapon[wid] then -- 0.1.102: kills with a boss weapon open its second skill
				pp.weaponKills = pp.weaponKills or {}
				pp.weaponKills[wid] = (pp.weaponKills[wid] or 0) + 1
				if pp.weaponKills[wid] == WeaponSkills.Unlock then
					R.PlayerService.Notify(pl, "New skill: " .. WeaponSkills.ByWeapon[wid][2].name .. " (Arts set)", "good")
					R.PlayerService.MarkDirty(pl)
				end
			end
			if pp then
				pp.index = pp.index or {}
				pp.index.kills = pp.index.kills or {}
				pp.index.kills[def.id] = (pp.index.kills[def.id] or 0) + 1
			end
			if def.isBoss then
				local pd = R.PlayerService.Derived(pl)
				if pd and (pd.trophy or 0) > 0 then
					R.CombatService.AddTrophy(pl) -- 0.1.83 talent Trophy Wall
				end
			end
			if dmg > topDmg then
				top, topDmg = pl, dmg
			end
		end
	end
	if top then
		if def.isBoss then
			R.WorldFirstService.Claim(top, "Boss_" .. def.id) -- 0.1.101: the MVP of the first kill in the whole game
		end
		if not o.noDrops then
			if (def.isBoss or GearSets.ByBoss[def.id]) and not o.to then -- 0.1.71: set mini bosses too
				-- R4 boss farm: PERSONAL loot. Everyone with GearSets.MinShare of its HP rolls the whole table (set
				-- pieces included) and gets a Boss Seal; the MVP rolls x MvpDropMult
				for pl, dmg in pairs(mob.damageBy) do
					if pl.Parent and (pl == top or dmg / mob.maxHp >= GearSets.MinShare) then
						rollDrops(pl, def, pl == top and GearSets.MvpDropMult or 1, mob.root and mob.root.Position)
						sealFor(pl, def)
					end
				end
			else
				rollDrops(o.to or top, mob.veteran and R.VeteranService.DropDef(def) or def, 1, mob.root and mob.root.Position) -- U3: Veterans loot better
			end
		end
		if def.isBoss then
			Net.PushAll("Announce", { text = "👑 MVP! " .. top.DisplayName .. " defeated " .. def.name .. "!", kind = "mvp" })
			R.PlayerService.GiveExp(top, def.exp * 0.3, def.jobExp * 0.3, mob.root.Position, rewardSrc)
		end
		R.PvPService.OnMobKilled(top, def)
		R.FruitService.OnKill(top)
		if def.isBoss then
			-- 0.1.228 Fruits v3 F4: personal fruit roll for everyone who earned a share, chance by the boss level
			local fruitChance = require(Shared.Config.Fruits).BossChance(def.level)
			for pl, dmg in pairs(mob.damageBy or {}) do
				if not o.noDrops and pl.Parent and (pl == top or dmg / mob.maxHp >= GearSets.MinShare) then
					R.FruitService.RollDrop(pl, fruitChance, (pl == top and "MVP " or "") .. def.name)
				end
			end
			R.PearlService.Earn(top, require(Shared.Config.Pearls).Sources.MVP, "mvp")
			R.QuestService.Event(top, "Boss", def.id)
		end
	end
	return top
end

local function die(mob, killer)
	if mob.dead then
		return
	end
	mob.dead = true
	local def = mob.def
	if mob.state == "surrender" and killer then
		Brain.Deed(killer, "ruthless", def) -- cut down after it gave up (remake R6: faction memory reads these later)
	end
	local top = rewards(mob)
	if mob.veteran then
		pcall(R.VeteranService.OnKilled, mob, top) -- U3 Legends: Veteran kill events + grudges
	end
	pcall(Brain.OnDeath, mob, top or killer)
	pcall(Life.OnDeath, mob, top) -- U6: ground clears (Elite Commander), skirmish sides
	if top and not mob.opts.model and not mob.opts.noRep then -- O7: a welcome gang is a brawl, not a crime
		pcall(R.RepService.OnKill, top, def) -- remake R6 L2: the faction remembers (ship crew count with the ship)
	end
	Net.FX("MobDeath", { pos = mob.root.Position, color = def.style.color, boss = def.isBoss, model = mob.model, split = mob.splitKill, splitDir = mob.splitDir }, mob.root.Position, 300)
	if mob.opts.onDeath then
		task.spawn(mob.opts.onDeath, mob, top)
	end
	mobs[mob.uid] = nil
	byModel[mob.model] = nil
	local model = mob.model
	if mob.opts.model then
		-- ship crew are welded to their ship: cut them loose first, anchoring them would freeze the whole ship
		for _, w in ipairs(model:GetDescendants()) do
			if w:IsA("WeldConstraint") or w:IsA("JointInstance") then
				w:Destroy()
			end
		end
	end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
		end
	end
	-- v0.24.0 (owner): the body stays a moment: clients topple it to the ground, it lies there, then breaks into
	-- voxel blocks + pixel dust (CreatureAnim.deathFall). Nothing can target it meanwhile (removed from mobs above).
	model:SetAttribute("Dead", true)
	for _, g in ipairs(model:GetDescendants()) do
		if g:IsA("BillboardGui") then
			g.Enabled = false -- name + HP bar go away at once
		end
	end
	task.delay(def.isBoss and 3.6 or 2.6, function()
		model:Destroy()
	end)
	respawnLater(mob)
end

-- remake R6: a monster that ran off (spared, gave up and left) is gone in a puff and comes back after its respawn time
function MS.Vanish(mob)
	if mob.dead then
		return
	end
	mob.dead = true
	if mob.root then
		Net.FX("MobDeath", { pos = mob.root.Position, color = mob.def.style.color }, mob.root.Position, 300)
	end
	mobs[mob.uid] = nil
	byModel[mob.model] = nil
	mob.model:Destroy()
	respawnLater(mob)
end

-- remake R6 surrender: the player who answered the prompt robs it (EXP + the loot, to them) or spares it (EXP only);
-- what it still had left of its HP counts as their damage, then it runs off (MobBrain.Leave -> MS.Vanish)
-- F5b: rob = "arrest" (a Marine's answer, MarineService): EXP only like a spare, merit + Marine standing, the monster
-- is cuffed where it knelt and taken off to the jail (stands still, gone in a puff when its leave timer ends)
function MS.Yield(mob, player, rob, quiet)
	if mob.dead or mob.state ~= "surrender" then
		return false
	end
	if rob == "arrest" and player:GetAttribute("Faction") ~= "Marine" then
		rob = true -- only Marines arrest
	end
	-- O7: a welcome gang answers as one (WelcomeService); quiet = that call itself, no per-monster deed
	if mob.opts.onYield and not quiet then
		local r = mob.opts.onYield(mob, player, rob)
		if r ~= nil then
			return r
		end
	end
	local arrest = rob == "arrest"
	mob.damageBy[player] = (mob.damageBy[player] or 0) + math.max(0, mob.hp)
	hitExp(mob, player, math.max(0, mob.hp))
	Brain.Leave(mob, player, rob) -- state "leave" first: no second answer
	if arrest then
		if mob.hum then
			mob.hum.WalkSpeed = 0
		end
		if not quiet then
			pcall(R.MarineService.ArrestMob, mob, player)
		end
	end
	rewards(mob, (rob and not arrest) and { to = player } or { noDrops = true })
	if not quiet then
		Brain.Deed(player, arrest and "arrested" or rob and "robbed" or "spared", mob.def)
	end
	return true
end
MS.Tac = Tac
MS.Brain = Brain -- O7 WelcomeService: Surrender / Leave a whole gang
-- CombatService.hitTarget, before the damage: a swatted ranged hit (U2 Deflect) = 0 + "deflect", else MobBrain's guard
function MS.Guard(mob, attacker, dmg, heavy)
	-- 0.1.417: a boss's own guard first (SecretBossService: counter stance + front parries); nil = carry on
	if mob.opts.guard then
		local okG, gd, gk = pcall(mob.opts.guard, mob, attacker, dmg, heavy)
		if okG and gk then
			return gd, gk
		end
	end
	local ok, swatted = pcall(Tac.Deflect, mob, attacker)
	if ok and swatted then
		return 0, "deflect"
	end
	local okD, dodged = pcall(Tac.Dodge, mob, attacker, heavy)
	if okD and dodged then
		return 0, "dodge"
	end
	return Brain.Guard(mob, attacker, dmg, heavy)
end

-- Attacked (hit or miss) while not fighting anyone: the monster startles ("!" pops over its head with a gasp, MobAlert FX),
-- snaps around to face the attacker and charges in at double speed for a moment, then fights as usual (owner, v0.22.3).
local CHARGE_TIME, CHARGE_SPEED = 1.6, 2
-- 0.1.113 dormancy (GameConfig.MobAI.Dormant): far from every player a monster stops simulating
local DORM = GameConfig.MobAI.Dormant
local function canSleep(mob)
	return not (mob.dead or mob.sea or mob.chain or mob.def.static or mob.opts.static or not mob.hum or mob.target
		or (mob.knockUntil and os.clock() < mob.knockUntil) or (mob.nav and mob.nav.climbing) or Brain.Busy(mob))
end

local function sleep(mob)
	local root = mob.root
	if mob.dormant or not root or not root.Parent then
		return
	end
	mob.dormant = true
	Nav.Halt(mob)
	mob.wanderGoal = nil
	mob.hum:MoveTo(root.Position)
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	Brain.FaceFree(mob)
	-- 0.1.340 (owner: lag while sailing / playing): a sleeping monster plays nothing. Its idle / walk / carry loops
	-- kept every rig's joints updating on the server AND on every client ("Apply Joint Transforms", ~31 ms of worker
	-- time per frame for 172 sleepers). wake() starts them again (MS.StartLoops).
	local animator = Anim.Animator(mob.hum)
	if animator then
		for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
			tr:Stop(0)
		end
	end
	mob.walkTrack, mob.backTrack = nil, nil
	mob.walkW, mob.backW = 0, 0
end

local function wake(mob)
	if not mob.dormant then
		return
	end
	mob.dormant = false
	local root = mob.root
	if root and root.Parent and not mob.dead then
		root.Anchored = false
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end
	mob.nextWander = os.clock() + math.random() * 3
	MS.StartLoops(mob)
end
MS.Wake = wake

function MS.Provoke(mob, player)
	wake(mob)
	if mob.dead or not player or mob.target ~= nil or not mob.root then
		return
	end
	if mob.opts.canDamage and not mob.opts.canDamage(player) then
		return
	end
	if Brain.Busy(mob) then
		return -- surrendering / fleeing / leaving: hits do not turn it back into a fighter
	end
	mob.target = player
	pcall(Brain.OnProvoke, mob, player)
	if mob.sea then
		return -- the sea serpent wakes and moves on its own (seaStep)
	end
	local proot = R.PlayerService.Root(player)
	Net.FX("MobAlert", { model = mob.model }, mob.root.Position, 250)
	if mob.def.static or mob.opts.static or not proot then
		return
	end
	local look = Vector3.new(proot.Position.X, mob.root.Position.Y, proot.Position.Z)
	if (look - mob.root.Position).Magnitude > 0.5 then
		mob.root.CFrame = CFrame.lookAt(mob.root.Position, look)
	end
	if mob.hum then
		mob.hum.WalkSpeed = mob.def.moveSpeed * CHARGE_SPEED
		mob.hum:MoveTo(proot.Position)
		mob.lastMove = os.clock()
		-- ready to swing as soon as it arrives
		mob.lastAttack = math.min(mob.lastAttack, os.clock() - mob.def.attackSpeed * 0.6)
		local hum = mob.hum
		task.delay(CHARGE_TIME, function()
			if hum.Parent and not mob.dead then
				hum.WalkSpeed = mob.def.moveSpeed
			end
		end)
	end
end

-- kind (optional) colors the number on clients: fire, burn, poison, ice, shock, pierce, pet, cannon
-- match = "weak" / "resist" from Config/DamageTypes (CombatService hitTarget): a tag over the number
function MS.Damage(mob, amount, player, crit, kind, match)
	if mob.dead then
		return
	end
	wake(mob)
	if mob.opts.canDamage and player and not mob.opts.canDamage(player) then
		Net.FX("Miss", { pos = mob.root.Position + Vector3.new(0, 4, 0), text = "IMMUNE" }, mob.root.Position, 200)
		return
	end
	-- 0.1.43: the rest of a combo / AoE ticks landing right after it yielded neither hurt it nor count as ruthless
	if mob.state == "surrender" and os.clock() - (mob.surrenderAt or 0) < GameConfig.MobAI.Surrender.Grace then
		return
	end
	if mob.opts.onDamage then
		-- Sea Beasts v2 (SeaBeastService): exposed head / lure weak point multipliers, escape + stagger counters
		local ok, v = pcall(mob.opts.onDamage, mob, amount, player, kind)
		if ok and type(v) == "number" then
			amount = v
		end
	end
	amount = math.floor(amount)
	local dealt = math.clamp(amount, 0, math.max(0, mob.hp))
	mob.hp -= amount
	if player then
		mob.damageBy[player] = (mob.damageBy[player] or 0) + amount
		mob.fightAt = mob.fightAt or {} -- U8 Legends: when this player first hurt it (KillUnder / noPotion fights)
		mob.fightAt[player] = mob.fightAt[player] or os.clock()
		hitExp(mob, player, dealt)
		R.TokiService.OnHit(player) -- F9: Armament Mastery EXP (throttled)
		if mob.def.isBoss then
			shareUpdate(mob)
		end
		R.KnockdownService.OnMobHit(mob, player)
		MS.Provoke(mob, player)
		pcall(Brain.Noise, mob, player) -- monsters of other groups near by hear the fight
	end
	-- 0.1.43: a killing blow may make a humanoid yield instead (MobBrain.LastBreath, once per life)
	if mob.hp <= 0 and player then
		local ok, yielded = pcall(Brain.LastBreath, mob, player)
		if ok and yielded then
			mob.hp = math.max(1, math.floor(mob.maxHp * 0.05))
		end
	end
	Net.FX("Damage", { pos = mob.root.Position + Vector3.new(0, 3, 0), amount = amount, crit = crit, kind = kind, match = match, src = player and player.UserId or 0, model = mob.model }, mob.root.Position, 250)
	if mob.walkTrack and os.clock() - (mob.hitAnimAt or 0) > 0.35 then
		mob.hitAnimAt = os.clock()
		Anim.Play(mob.hum, mob.hitClip or "Mon_Hit", { fade = 0.03 })
	end
	updateBar(mob)
	if mob.hp <= 0 then
		die(mob, player)
	end
end

-- Knockback (v0.24.12, owner): a strong hit shoves the monster back a few studs, it skids (clients draw dust lines at
-- its feet: Knockback FX) and its AI pauses for the skid. power = how hard the hit was (combo finisher 1, Heavy Attack
-- 2, skills = their damage multiplier). Bosses and huge monsters only budge for power >= BOSS_POWER, and less far.
local BOSS_POWER = 2.4
local knockParams = RaycastParams.new()
knockParams.FilterType = Enum.RaycastFilterType.Exclude
-- durOverride (v0.25.77): a longer slide for long pulls (Smoke Grip), so the speed stays sane
-- 0.1.244 Fruits v3 F6 Sky Hurl: lift a monster `height` studs (0.35 s), hang it a beat, then slam it down. Bosses,
-- big, static, sea and chained monsters are too heavy (false). The skill's second hit lands on the slam.
function MS.Hurl(mob, height)
	wake(mob)
	if mob.dead or not mob.root or not mob.hum or mob.sea or mob.chain or mob.def.static or mob.opts.static then
		return false
	end
	if mob.def.isBoss or (mob.def.style and (mob.def.style.scale or 1) >= 2) then
		return false
	end
	local root = mob.root
	local up, hang, down = 0.35, 0.25, 0.35
	mob.knockUntil = os.clock() + up + hang + down + 0.25
	mob.hum:MoveTo(root.Position)
	local att = Instance.new("Attachment")
	att.Name = "HurlAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = math.huge
	lv.VectorVelocity = Vector3.new(0, height / up, 0)
	lv.Parent = root
	task.spawn(function()
		task.wait(up)
		if lv.Parent then
			lv.VectorVelocity = Vector3.zero
		end
		task.wait(hang)
		if lv.Parent then
			lv.VectorVelocity = Vector3.new(0, -height / down * 1.2, 0)
		end
		task.wait(down)
		lv:Destroy()
		att:Destroy()
	end)
	return true
end

function MS.Knockback(mob, fromPos, dist, power, durOverride)
	wake(mob)
	if mob.dead or not mob.root or not mob.hum or mob.sea or mob.chain or mob.def.static or mob.opts.static then
		return
	end
	local big = mob.def.isBoss or (mob.def.style and (mob.def.style.scale or 1) >= 2)
	if big then
		if (power or 1) < BOSS_POWER then
			return
		end
		dist *= 0.45
	end
	local root = mob.root
	local dir = Vector3.new(root.Position.X - fromPos.X, 0, root.Position.Z - fromPos.Z)
	if dir.Magnitude < 0.1 then
		dir = -root.CFrame.LookVector
	end
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	-- stop at walls / trees, and never shove a monster off a cliff or into the sea
	knockParams.FilterDescendantsInstances = { mob.model, workspace:FindFirstChild("Monsters") }
	local wall = workspace:Raycast(root.Position, dir * (dist + 1.5), knockParams)
	if wall then
		dist = math.max(0, wall.Distance - 1.5)
	end
	local to = root.Position + dir * dist
	local ground = workspace:Raycast(to + Vector3.new(0, 3, 0), Vector3.new(0, -14, 0), knockParams)
	if not ground or ground.Material == Enum.Material.Water then
		dist *= 0.3
	end
	if dist < 0.6 then
		return
	end
	local dur = durOverride or 0.24
	mob.knockUntil = os.clock() + dur + 0.12
	mob.hum:MoveTo(root.Position)
	local att = Instance.new("Attachment")
	att.Name = "KnockAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	-- v0.25.77 (owner: Smoke Grip threw monsters into the sky): the full velocity is driven, and the vertical part is
	-- never allowed upward (the plane mode left Y free: an unlimited sideways force on a slope or into a body climbed)
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = math.huge
	local speed = dist / dur * 1.35 -- starts fast, eases out below
	lv.VectorVelocity = dir * speed
	lv.Parent = root
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < dur and lv.Parent do
			local k = (os.clock() - t0) / dur
			lv.VectorVelocity = dir * speed * (1 - k) * 1.3 + Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
			task.wait()
		end
		lv:Destroy()
		att:Destroy()
	end)
	Net.FX("Knockback", { model = mob.model, dir = dir, dist = dist, dur = dur, big = big == true }, root.Position, 220)
	return root.Position + dir * dist -- 0.1.103: where it ends up (MobTactics.Dodge sends it to the roll FX)
end

-- drop a monster whose model is already gone (ship crew when their ship sinks): no rewards, no death FX
function MS.Forget(mob)
	mob.dead = true
	mobs[mob.uid] = nil
	byModel[mob.model] = nil
end

-- Remove a monster without rewards but keep its spawn point alive (used by pet capture)
function MS.Remove(mob)
	if mob.dead then
		return
	end
	mob.damageBy = {}
	mob.hurt = nil
	mob.fightAt = nil
	die(mob, nil)
end

-- swap placeholder-bodied mobs for the real (voxel) models once AssetService has loaded them;
-- only mobs nobody is fighting, so nothing is lost
function MS.RefreshModels()
	local n = 0
	for uid, mob in pairs(mobs) do
		if mob.zone and not mob.def.isBoss and not mob.dead and not mob.model:GetAttribute("RealModel") and next(mob.damageBy) == nil and mob.target == nil then
			mob.dead = true
			mobs[uid] = nil
			mob.model:Destroy()
			MS.Spawn(mob.def.id, mob.home, mob.opts)
			n += 1
		end
	end
	return n
end

function MS.Kill(mob)
	mob.opts.noRespawn = true
	mob.damageBy = {}
	mob.hurt = nil
	mob.fightAt = nil
	die(mob, nil)
end

local function validTarget(mob, pl)
	if not pl or not pl.Parent then
		return false
	end
	local root = R.PlayerService.Root(pl)
	local hum = R.PlayerService.Humanoid(pl)
	if not root or not hum or hum.Health <= 0 then
		return false
	end
	local leash = mob.zone and (mob.zone.radius + 70) or 140
	if (root.Position - mob.home).Magnitude > leash then
		return false
	end
	return true, root
end

-- v0.25.70 Conqueror Toki: monsters far weaker than you (by Power) do not dare to start a fight
local TokiCfg = require(Shared.Config.Toki)
local Formulas = require(Shared.Modules.Formulas)
-- remake R6 L2: this monster's faction's view of the player (-2 Hated .. 2 Honored, RepService / Config/Factions)
local FactionsCfg = require(Shared.Config.Factions)
local function repTier(mob, pl)
	local f = FactionsCfg.Of[mob.def.id]
	return f and (pl:GetAttribute("RepTier_" .. f) or 0) or 0
end
MS.RepTier = repTier
local function cowedBy(mob, pl)
	if not mob.def.isBoss and repTier(mob, pl) >= 1 then
		return true -- Friendly: its fighters never start a fight with you
	end
	if repTier(mob, pl) <= -1 then
		return false -- 0.1.43 (owner): a grudge (Hostile / Hated) beats Conqueror fear: they come for you anyway
	end
	local t = pl:GetAttribute("Toki")
	if not t or not string.find(t, "Conqueror", 1, true) or mob.def.isBoss then
		return false
	end
	mob.power = mob.power or Formulas.MonsterPower(mob.def)
	return mob.power < (pl:GetAttribute("Power") or 0) * TokiCfg.Conqueror.Calm
end
MS.ValidTarget = validTarget
MS.CowedBy = cowedBy
-- v0.25.77: dazed for `seconds` (Smoke Pellet): stands still, "DAZED"
function MS.Stun(mob, seconds)
	if mob.dead or not mob.root then
		return
	end
	mob.knockUntil = math.max(mob.knockUntil or 0, os.clock() + seconds)
	if mob.hum then
		mob.hum:MoveTo(mob.root.Position)
	end
	if mob.model then -- 0.1.248 F7: Controllers/Faces shows a dazed face until then
		mob.model:SetAttribute("DazedUntil", workspace:GetServerTimeNow() + seconds)
	end
	Net.FX("Miss", { pos = mob.root.Position + Vector3.new(0, 4, 0), text = "DAZED" }, mob.root.Position, 200)
end
-- Conqueror's Roar: frozen in fear for `seconds`, forgets its target
function MS.Cow(mob, seconds)
	if mob.dead or not mob.root then
		return
	end
	mob.knockUntil = os.clock() + seconds
	mob.target = nil
	if mob.hum then
		mob.hum:MoveTo(mob.root.Position)
	end
	if mob.model then -- 0.1.248 F7: a frightened face (Controllers/Faces)
		mob.model:SetAttribute("FearUntil", workspace:GetServerTimeNow() + seconds)
	end
	Net.FX("Miss", { pos = mob.root.Position + Vector3.new(0, 4, 0), text = "COWED!" }, mob.root.Position, 200)
end

local function findAggroTarget(mob)
	local best, bestD = nil, mob.def.aggroRadius or (mob.def.isBoss and 45 or 26)
	for _, pl in ipairs(Players:GetPlayers()) do
		local ok, root = validTarget(mob, pl)
		if ok and not cowedBy(mob, pl) then
			local d = (root.Position - mob.root.Position).Magnitude
			if d < bestD then
				best, bestD = pl, d
			end
		end
	end
	return best
end

local function playersInLine(from, to, width)
	local out = {}
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local len = d.Magnitude
	if len < 0.1 then
		return out
	end
	d = d.Unit
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root then
			local rel = root.Position - from
			local along = rel.X * d.X + rel.Z * d.Z
			local side = math.abs(rel.X * d.Z - rel.Z * d.X)
			if along >= -3 and along <= len + 2 and side <= width / 2 + 1.5 and math.abs(rel.Y) < 16 then
				table.insert(out, pl)
			end
		end
	end
	return out
end

MS.PlayersInLine = playersInLine

local function bossCharge(mob, troot)
	-- v0.25.1: a telegraphed charge along a line at the target (alternates with the slam)
	local center = mob.root.Position
	local flat = Vector3.new(troot.Position.X - center.X, 0, troot.Position.Z - center.Z)
	if flat.Magnitude < 1 then
		return false
	end
	local dir = flat.Unit
	local len = math.clamp(flat.Magnitude + 12, 24, 60)
	local width = 8 + (mob.def.style.scale or 1) * 2
	local to = center + dir * len
	knockParams.FilterDescendantsInstances = { mob.model, workspace:FindFirstChild("Monsters") }
	local wall = workspace:Raycast(center, dir * len, knockParams)
	if wall then
		len = math.max(8, wall.Distance - 4)
		to = center + dir * len
	end
	Net.FX("Telegraph", { dodge = true, kind = "line", from = center - Vector3.new(0, 2.5, 0), to = to - Vector3.new(0, 2.5, 0), width = width, time = 1.1 }, center, 300)
	Net.FX("MobAlert", { model = mob.model }, center, 250)
	mob.knockUntil = os.clock() + 1.6 -- hold still while winding up and running
	mob.root.CFrame = CFrame.lookAt(center, center + dir)
	Fighter.Skill(mob, "Dash", 1.1) -- 0.1.347: humanoids crouch into the dash clip, released as the run starts
	task.delay(1.1, function()
		if mob.dead or not mob.root then
			return
		end
		local from = mob.root.Position
		local dur = 0.4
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
		for _, pl in ipairs(playersInLine(from, from + dir * len, width)) do
			R.CombatService.MonsterHit(mob, pl, 1.6, UNPARRY)
		end
	end)
	return true
end

local function bossSlam(mob, radius, mult)
	local center = mob.root.Position
	Net.FX("Telegraph", { dodge = true, pos = center, radius = radius, time = 1.2, model = mob.model }, center, 300)
	Fighter.Skill(mob, "AoE", 1.2) -- 0.1.347: humanoids wind up their weapon's AoE clip onto the slam
	task.delay(1.2, function()
		if mob.dead then
			return
		end
		Net.FX("Slam",{ pos = mob.root.Position, radius = radius }, center, 300)
		for _, pl in ipairs(Players:GetPlayers()) do
			local root = R.PlayerService.Root(pl)
			if root and Reach.Gap(root.Position, mob.model) <= radius then
				R.CombatService.MonsterHit(mob, pl, mult, UNPARRY)
			end
		end
	end)
end

-- v0.25.148 (owner): Captain Confetti fights like a Split-fruit user. The pieces fly on every client through
-- FruitFX (FX "BossFruit" = FruitFX.Play with the boss model as the caster); hits land here when they arrive.
local function confettiSpecial(mob, troot)
	local center = mob.root.Position
	if mob.specialN % 3 == 1 and troot then
		-- Rocket Forearm: the forearm shoots along a telegraphed line and punches whoever stands in it
		local flat = Vector3.new(troot.Position.X - center.X, 0, troot.Position.Z - center.Z)
		if flat.Magnitude < 1 then
			flat = mob.root.CFrame.LookVector
		end
		local dir = flat.Unit
		local len = math.clamp(flat.Magnitude + 10, 20, 54)
		local to = center + dir * len
		Net.FX("Telegraph", { dodge = true, kind = "line", from = center - Vector3.new(0, 2.5, 0), to = to - Vector3.new(0, 2.5, 0), width = 7, time = 0.9 }, center, 300)
		mob.knockUntil = os.clock() + 1.4 -- stands still while the arm is away
		mob.root.CFrame = CFrame.lookAt(center, center + dir)
		task.delay(0.9, function()
			if mob.dead or not mob.root then
				return
			end
			local travel = 0.35
			Net.FX("BossFruit", { skill = "F_SplitCannon", char = mob.model, from = mob.root.Position, to = to, strike = 0, travel = travel }, center, 300)
			task.delay(travel, function()
				if not mob.dead then
					for _, pl in ipairs(playersInLine(center, to, 7)) do
						R.CombatService.MonsterHit(mob, pl, 1.7, UNPARRY)
					end
				end
			end)
		end)
		return
	end
	if mob.specialN % 3 == 2 then
		-- Scatter Storm: the body comes apart and whirls around him, 4 hits on everyone inside the ring
		local radius = 16
		Net.FX("Telegraph", { dodge = true, pos = center, radius = radius, time = 1.0, model = mob.model }, center, 300)
		mob.knockUntil = os.clock() + 3.6
		task.delay(1.0, function()
			if mob.dead or not mob.root then
				return
			end
			Net.FX("BossFruit", { skill = "F_SplitFestival", char = mob.model, from = mob.root.Position, radius = radius, strike = 0 }, center, 300)
			for i = 1, 4 do
				task.delay(0.3 + i * 0.45, function()
					if mob.dead then
						return
					end
					for _, pl in ipairs(Players:GetPlayers()) do
						local root = R.PlayerService.Root(pl)
						if root and Reach.Gap(root.Position, mob.model) <= radius then
							R.CombatService.MonsterHit(mob, pl, 0.6, UNPARRY)
						end
					end
				end)
			end
		end)
		return
	end
	if not (troot and bossCharge(mob, troot)) then
		bossSlam(mob, 20 + (mob.def.style.scale or 1) * 3, 1.8)
	end
end

local function bossSpecial(mob)
	local radius = 20 + (mob.def.style.scale or 1) * 3
	mob.specialN = (mob.specialN or 0) + 1
	local ok, troot = validTarget(mob, mob.target)
	if mob.def.id == "CaptainConfetti" and mob.hum then
		confettiSpecial(mob, ok and troot or nil)
		return
	end
	if mob.specialN % 2 == 0 and ok and troot and mob.hum and not mob.chain and not mob.sea then
		if bossCharge(mob, troot) then
			return
		end
	end
	bossSlam(mob, radius, 1.8)
end

-- v0.25.148 mini bosses (Config/Monsters `mini`): one telegraphed special each, weaker than a boss's
local function miniSpecial(mob)
	local ok, troot = validTarget(mob, mob.target)
	local kind = mob.def.mini
	if kind == "charge" and ok and troot and bossCharge(mob, troot) then
		return
	end
	if kind == "summon" then
		-- whistles up to 2 helpers (def.summon, default lions from the cages; they never respawn)
		mob.helpers = mob.helpers or {}
		for i = #mob.helpers, 1, -1 do
			if mob.helpers[i].dead then
				table.remove(mob.helpers, i)
			end
		end
		if #mob.helpers < 2 then
			Net.FX("MobAlert", { model = mob.model }, mob.root.Position, 250)
			local a = math.random() * math.pi * 2
			local p = mob.root.Position + Vector3.new(math.cos(a) * 8, 0, math.sin(a) * 8)
			local helper = MS.Spawn(mob.def.summon or "CircusLion", groundAt(p.X, p.Z), { noRespawn = true, hpMult = 0.5 })
			if helper then
				helper.target = mob.target
				table.insert(mob.helpers, helper)
			end
			return
		end
	end
	bossSlam(mob, 10 + (mob.def.style.scale or 1) * 3, 1.5)
end

-- ===== full-length serpents (v0.22.5: Bay Serpent) =====
-- The head walks with its Humanoid; the body + tail follow its trail (Modules/SerpentChain). Every 0.2 s the body's
-- piece centers go out as the BodyPts attribute: Reach measures hits against the whole body, and clients draw it.
-- Attacks are telegraphed on the deck first (red line / circle that fills up), then land:
--   lunge bite (close): the head darts along a 28-stud line;  water spit (far): a 50-stud jet;  tail slam: a circle
--   around the tail. Every third attack is a tail slam.
local function serpentAnchor(mob)
	return mob.root.CFrame:PointToWorldSpace(mob.neckOffset)
end

local function serpentInit(mob)
	local spec = mob.def.serpent
	local cf, ext = mob.model:GetBoundingBox()
	local rel = mob.root.CFrame:PointToObjectSpace(cf.Position)
	-- the neck end: back (+Z) of the head model, at body height above its lowest point
	mob.neckOffset = rel + Vector3.new(0, -ext.Y / 2 + spec.radius, ext.Z / 2 - 1.5)
	mob.headHalf = ext.Z / 2
	mob.headHalfY = ext.Y / 2
	mob.model:SetAttribute("NeckOffset", mob.neckOffset)
	mob.model:SetAttribute("BodyRadius", spec.radius)
	mob.chain = SerpentChain.New(spec)
	SerpentChain.Reset(mob.chain, serpentAnchor(mob), -mob.root.CFrame.LookVector)
end

local function serpentBody(mob)
	local anchor = serpentAnchor(mob)
	if mob.bodyY then
		-- at sea the body swims along the water line; only the neck rises when the head rears up (client lifts it)
		anchor = Vector3.new(anchor.X, math.min(anchor.Y, mob.bodyY), anchor.Z)
	end
	SerpentChain.Push(mob.chain, anchor)
	mob.pieces = SerpentChain.Pieces(mob.chain, anchor)
	mob.model:SetAttribute("BodyPts", SerpentChain.Pack(mob.pieces))
end


local function serpentAttack(mob, troot, now)
	local def, root, hum = mob.def, mob.root, mob.hum
	local gy = mob.home.Y + 0.25
	local head = root.Position
	local flat = Vector3.new(troot.Position.X - head.X, 0, troot.Position.Z - head.Z)
	local dir = flat.Magnitude > 0.5 and flat.Unit or root.CFrame.LookVector
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	hum:MoveTo(root.Position)
	root.CFrame = CFrame.lookAt(head, head + dir)
	mob.attackN = (mob.attackN or 0) + 1
	local from = Vector3.new(head.X, gy, head.Z)
	if mob.attackN % 3 == 0 and mob.pieces then
		-- TAIL SLAM: the tail rises and crashes down
		local tail = mob.pieces[#mob.pieces].pos
		local center = Vector3.new(tail.X, gy, tail.Z)
		local radius = 15
		mob.busyUntil = now + 1.6
		Net.FX("Telegraph", { dodge = true, kind = "circle", pos = center, radius = radius, time = 1.1 }, center, 320)
		Net.FX("SerpentTail", { model = mob.model, time = 1.1 }, center, 320)
		task.delay(1.1, function()
			if mob.dead then
				return
			end
			Net.FX("Slam", { pos = center + Vector3.new(0, 2.5, 0), radius = radius }, center, 320)
			for _, pl in ipairs(Players:GetPlayers()) do
				local r = R.PlayerService.Root(pl)
				if r and (Vector3.new(r.Position.X, 0, r.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude <= radius + 1 and math.abs(r.Position.Y - center.Y) < 14 then
					R.CombatService.MonsterHit(mob, pl, 1.5, UNPARRY)
				end
			end
		end)
	elseif flat.Magnitude <= 26 then
		-- LUNGE BITE along a line
		local to = from + dir * 28
		mob.busyUntil = now + 1.8
		Net.FX("Telegraph", { dodge = true, kind = "line", from = from, to = to, width = 9, time = 0.85 }, head, 320)
		task.delay(0.6, function()
			if not mob.dead then
				Anim.Play(hum, "Mon_SerpentBite", { fade = 0.05 })
			end
		end)
		task.delay(0.85, function()
			if mob.dead then
				return
			end
			hum.WalkSpeed = 80
			hum:MoveTo(to)
			Net.FX("SerpentBite", { from = from, to = to }, head, 320)
			task.delay(0.15, function()
				if not mob.dead then
					for _, pl in ipairs(playersInLine(from, to, 9)) do
						R.CombatService.MonsterHit(mob, pl, 1.7, UNPARRY)
					end
				end
			end)
			task.delay(0.5, function()
				if not mob.dead and hum.Parent then
					hum.WalkSpeed = def.moveSpeed
					hum:MoveTo(root.Position)
				end
			end)
		end)
	else
		-- WATER SPIT: a long jet along a line
		local to = from + dir * 50
		mob.busyUntil = now + 1.9
		Net.FX("Telegraph", { dodge = true, kind = "line", from = from, to = to, width = 7, time = 1.1 }, head, 320)
		task.delay(0.6, function()
			if not mob.dead then
				Anim.Play(hum, "Mon_SerpentSpit", { fade = 0.05 })
			end
		end)
		task.delay(1.1, function()
			if mob.dead then
				return
			end
			local mouth = root.CFrame * Vector3.new(0, 1.5, -(mob.headHalf or 10) + 1)
			Net.FX("SerpentSpit", { from = mouth, to = to + Vector3.new(0, 1.2, 0) }, head, 320)
			for _, pl in ipairs(playersInLine(from, to, 7)) do
				R.CombatService.MonsterHit(mob, pl, 1.3, UNPARRY)
			end
		end)
	end
end

local function serpentStep(mob, troot, now)
	if mob.busyUntil and now < mob.busyUntil then
		return
	end
	local head = mob.root.Position
	local flat = Vector3.new(troot.Position.X - head.X, 0, troot.Position.Z - head.Z)
	if flat.Magnitude > 18 and now - mob.lastMove > 0.35 then
		mob.lastMove = now
		mob.hum:MoveTo(troot.Position)
	elseif flat.Magnitude <= 18 then
		mob.hum:MoveTo(mob.root.Position)
	end
	if now - mob.lastAttack >= mob.def.attackSpeed and flat.Magnitude <= 48 and now >= (mob.noAttackUntil or 0) then
		mob.lastAttack = now
		serpentAttack(mob, troot, now)
	end
end

-- ===== sea serpent (v0.23.0, owner): no arena. It lies under the water at its spawn point and rises when a player
-- comes within wakeRadius (usually sailing past). It swims around its target's ship, rears its neck high before every
-- attack (the client curls the body up after the head), spits a water jet / lunges and bites / slams its tail; hits
-- damage the ship and break planks off it (ShipService.Smash). With nobody near it dives back and heals.
local SEA = GameConfig.SeaLevel
local Chase = require(Shared.Config.SeaBeasts).Chase -- 0.1.370 no-leash chase numbers (shared with the Doldrums beasts)

local function seaInit(mob)
	local root, hum = mob.root, mob.hum
	hum.PlatformStand = true
	hum.WalkSpeed = 0
	for _, p in ipairs(mob.model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanTouch = false
			if p ~= root then
				p.Massless = true
			end
		end
	end
	root.Anchored = false
	local att = Instance.new("Attachment")
	att.Name = "SeaAttach"
	att.Parent = root
	local ap = Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.MaxForce = 1e9
	ap.MaxVelocity = 30
	ap.Responsiveness = 18
	ap.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.MaxTorque = 1e9
	ao.Responsiveness = 10
	ao.Parent = root
	local half = mob.headHalfY or 10
	mob.bodyY = SEA - 1
	mob.swimY = SEA - 3 + half
	mob.hiddenY = SEA - half * 2 - 10
	mob.model:SetAttribute("BodyY", mob.bodyY)
	mob.model:SetAttribute("SeaState", "hidden")
	mob.sea = { state = "hidden", rear = 0, until_ = 0, angle = math.random() * math.pi * 2, look = -root.CFrame.LookVector }
	ap.Position = Vector3.new(mob.home.X, mob.hiddenY, mob.home.Z)
	ao.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(1, 0, 0))
	root.CFrame = CFrame.new(ap.Position)
	mob.ap, mob.ao = ap, ao
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	-- 0.1.370 first sail (BossService.FirstSailTick): opts.wakeNow = the player it comes for, it rises at once
	local pl = mob.opts.wakeNow
	if pl and pl.Parent then
		mob.target = pl
		mob.sea.state = "rising"
		mob.sea.until_ = os.clock() + 1.8
		mob.model:SetAttribute("SeaState", "rising") -- client BossIntro
		local up = Vector3.new(mob.home.X, SEA, mob.home.Z)
		Net.FX("SerpentRise", { pos = up }, up, 700)
		Net.FX("MobAlert", { model = mob.model }, up, 700)
	end
end

local function flatDist(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function seaPlayers(mob, radius, from)
	local best, bestD = nil, radius
	for _, pl in ipairs(Players:GetPlayers()) do
		local r = R.PlayerService.Root(pl)
		local h = R.PlayerService.Humanoid(pl)
		if r and h and h.Health > 0 then
			local d = flatDist(r.Position, from)
			if d < bestD then
				best, bestD = pl, d
			end
		end
	end
	return best
end

-- damage the ships a strike crosses, and break planks off them where it lands
local function hitShips(list, mob, mult, smashAt, pieces)
	for _, ship in ipairs(list) do
		local tune = mob.opts.tune -- 0.1.396 first-sail serpent: gentler on the starter Dinghy
		R.ShipService.DamageShip(ship, mob.def.atk * 6 * mult * (tune and tune.shipDmg or 1), nil, nil)
		R.ShipService.Smash(ship, smashAt and smashAt(ship) or ship.root.Position, pieces)
	end
end

local function seaAttack(mob, troot, now)
	local root, sea = mob.root, mob.sea
	local head = root.Position
	local tpos = troot.Position
	local flat = Vector3.new(tpos.X - head.X, 0, tpos.Z - head.Z)
	local dir = flat.Magnitude > 0.5 and flat.Unit or root.CFrame.LookVector
	sea.look = dir
	mob.attackN = (mob.attackN or 0) + 1
	local wy = SEA + 0.4
	local from = Vector3.new(head.X, wy, head.Z)
	-- 0.1.396: opts.tune.telegraph stretches every wind-up (the first-sail serpent: longer red warnings)
	local tg = mob.opts.tune and mob.opts.tune.telegraph or 1
	-- rear up first: the head climbs high above the water, the neck curls up behind it
	sea.rear = 22
	local function settle(t)
		task.delay(t, function()
			if not mob.dead then
				sea.rear = 0
				mob.ap.MaxVelocity = mob.def.moveSpeed * 1.6
			end
		end)
	end
	if mob.attackN % 3 == 0 and mob.pieces then
		local tail = mob.pieces[#mob.pieces].pos
		local center = Vector3.new(tail.X, wy, tail.Z)
		local radius = 18
		sea.until_ = now + 1.8 + 1.2 * (tg - 1)
		Net.FX("Telegraph", { dodge = true, kind = "circle", pos = center, radius = radius, sea = true, time = 1.2 * tg }, center, 500)
		Net.FX("SerpentTail", { model = mob.model, time = 1.2 * tg }, center, 500)
		task.delay(1.2 * tg, function()
			if mob.dead then
				return
			end
			Net.FX("Slam", { pos = center + Vector3.new(0, 2, 0), radius = radius }, center, 500)
			Net.FX("Splash", { pos = center }, center, 500)
			for _, pl in ipairs(Players:GetPlayers()) do
				local r = R.PlayerService.Root(pl)
				if r and flatDist(r.Position, center) <= radius + 1 and math.abs(r.Position.Y - center.Y) < 18 then
					R.CombatService.MonsterHit(mob, pl, 1.4, UNPARRY)
				end
			end
			hitShips(R.ShipService.InCircle(center, radius), mob, 1.2, function()
				return center + Vector3.new(0, 3, 0)
			end, 4)
		end)
		settle(1.6 + 1.2 * (tg - 1))
	elseif flat.Magnitude <= 40 then
		-- LUNGE: rear, then the head dives along the line onto the ship and bites
		local to = from + dir * math.min(flat.Magnitude + 8, 46)
		sea.until_ = now + 2.1 + 0.9 * (tg - 1)
		Net.FX("Telegraph", { dodge = true, kind = "line", from = from, to = to, width = 11, sea = true, time = 0.9 * tg }, head, 500)
		task.delay(0.9 * tg - 0.25, function()
			if not mob.dead then
				Anim.Play(mob.hum, "Mon_SerpentBite", { fade = 0.05 })
			end
		end)
		task.delay(0.9 * tg, function()
			if mob.dead then
				return
			end
			sea.rear = 4
			sea.lunge = to
			mob.ap.MaxVelocity = 110
			Net.FX("SerpentBite", { from = from, to = to }, head, 500)
			task.delay(0.2, function()
				if mob.dead then
					return
				end
				for _, pl in ipairs(playersInLine(from, to, 11)) do
					R.CombatService.MonsterHit(mob, pl, 1.7, UNPARRY)
				end
				hitShips(R.ShipService.InLine(from, to, 11), mob, 1.5, function(ship)
					return ship.root.Position:Lerp(from, 0.25) + Vector3.new(0, 3, 0)
				end, 5)
			end)
			task.delay(0.7, function()
				sea.lunge = nil
			end)
		end)
		settle(1.7 + 0.9 * (tg - 1))
	else
		-- WATER SPIT: rear high and blast a jet along the line
		local to = from + dir * math.min(flat.Magnitude + 10, 70)
		sea.until_ = now + 2.0 + 1.1 * (tg - 1)
		Net.FX("Telegraph", { dodge = true, kind = "line", from = from, to = to, width = 8, sea = true, time = 1.1 * tg }, head, 500)
		task.delay(1.1 * tg - 0.5, function()
			if not mob.dead then
				Anim.Play(mob.hum, "Mon_SerpentSpit", { fade = 0.05 })
			end
		end)
		task.delay(1.1 * tg, function()
			if mob.dead then
				return
			end
			local mouth = root.CFrame * Vector3.new(0, 1.5, -(mob.headHalf or 10) + 1)
			Net.FX("SerpentSpit", { from = mouth, to = to + Vector3.new(0, 2, 0) }, head, 500)
			for _, pl in ipairs(playersInLine(from, to, 8)) do
				R.CombatService.MonsterHit(mob, pl, 1.3, UNPARRY)
			end
			hitShips(R.ShipService.InLine(from, to, 8), mob, 1.0, function(ship)
				return ship.root.Position:Lerp(from, 0.3) + Vector3.new(0, 3, 0)
			end, 3)
		end)
		settle(1.6 + 1.1 * (tg - 1))
	end
end

local function seaStep(mob, now)
	local sea, root, def = mob.sea, mob.root, mob.def
	local home = mob.home
	local wake = (mob.zone and mob.zone.radius) or 150
	local pos = root.Position
	local target = Vector3.new(home.X, mob.hiddenY, home.Z)
	if sea.state == "hidden" then
		local pl = seaPlayers(mob, wake, home)
		if pl then
			mob.target = pl
			sea.state = "rising"
			mob.model:SetAttribute("SeaState", "rising") -- client BossIntro
			sea.until_ = now + 1.8
			local up = Vector3.new(home.X, SEA, home.Z)
			Net.FX("SerpentRise", { pos = up }, up, 700)
			Net.FX("MobAlert", { model = mob.model }, up, 700)
		end
	elseif sea.state == "rising" then
		target = Vector3.new(home.X, mob.swimY + 8, home.Z)
		mob.ap.MaxVelocity = 26
		if now >= sea.until_ then
			sea.state = "fight"
			mob.model:SetAttribute("SeaState", "fight") -- client BossIntro
			mob.ap.MaxVelocity = def.moveSpeed * 1.6
		end
	elseif sea.state == "fight" then
		-- 0.1.370 (owner): no leash to its spot. It hunts its target wherever it sails while the target is alive and at
		-- sea; only land (Config/SeaBeasts Chase.LandGrace), death, leaving or Chase.MaxDist away ends it (then the
		-- nearest other player at sea within reach of the serpent itself takes over)
		sea.landT = sea.landT or {}
		local troot = R.SeaBeastService.StillPrey(mob.target, sea.landT, now) and R.PlayerService.Root(mob.target)
		if troot and flatDist(troot.Position, pos) > Chase.MaxDist then
			troot = nil
		end
		if not troot then
			mob.target = nil
			local best, bestD = nil, wake + 60
			for _, pl in ipairs(Players:GetPlayers()) do
				local r = R.SeaBeastService.StillPrey(pl, sea.landT, now) and R.PlayerService.Root(pl)
				if r and flatDist(r.Position, pos) < bestD then
					best, bestD = pl, flatDist(r.Position, pos)
				end
			end
			mob.target = best
			troot = best and R.PlayerService.Root(best)
		end
		if not troot then
			sea.state = "diving"
			mob.model:SetAttribute("SeaState", "diving") -- client BossIntro
			sea.until_ = now + 3
			sea.rear = 0
		else
			if sea.lunge then
				target = Vector3.new(sea.lunge.X, mob.swimY + sea.rear, sea.lunge.Z)
			else
				-- circle the target at a standoff distance, then attack
				sea.angle += 0.06
				local standoff = mob.opts.tune and mob.opts.tune.standoff or 30
				local desired = troot.Position + Vector3.new(math.cos(sea.angle), 0, math.sin(sea.angle)) * standoff
				if now < sea.until_ then
					desired = pos -- hold still while winding up
				end
				target = Vector3.new(desired.X, mob.swimY + sea.rear, desired.Z)
				local move = Vector3.new(desired.X - pos.X, 0, desired.Z - pos.Z)
				-- far behind a fleeing ship / swimmer: sprint at Chase.CatchUp x its speed
				local base = def.moveSpeed * 1.6
				if move.Magnitude > Chase.CatchUpFrom then
					local v = troot.AssemblyLinearVelocity
					base = math.max(base, Vector2.new(v.X, v.Z).Magnitude * Chase.CatchUp)
				end
				mob.ap.MaxVelocity = base
				if now >= sea.until_ and move.Magnitude > 2 then
					sea.look = move.Unit
				else
					local t = Vector3.new(troot.Position.X - pos.X, 0, troot.Position.Z - pos.Z)
					if t.Magnitude > 1 then
						sea.look = t.Unit
					end
				end
				if now >= sea.until_ and now - mob.lastAttack >= def.attackSpeed and now >= (mob.noAttackUntil or 0) then
					mob.lastAttack = now
					seaAttack(mob, troot, now)
				end
			end
		end
	elseif sea.state == "diving" then
		target = Vector3.new(pos.X, mob.hiddenY, pos.Z)
		if now >= sea.until_ and mob.opts.oneShot then
			-- 0.1.370: a first-sail serpent does not stay behind at a random spot at sea: it is gone (no rewards)
			MS.Forget(mob)
			if mob.opts.onGone then
				task.spawn(mob.opts.onGone, mob)
			end
			mob.model:Destroy()
			return
		elseif now >= sea.until_ then
			sea.state = "hidden"
			mob.model:SetAttribute("SeaState", "hidden") -- client BossIntro
			mob.hp = mob.maxHp
			mob.damageBy = {}
			mob.hurt = nil
			mob.fightAt = nil
			mob.target = nil
			updateBar(mob)
			root.CFrame = CFrame.new(home.X, mob.hiddenY, home.Z)
		end
	end
	mob.ap.Position = target
	mob.ao.CFrame = CFrame.lookAt(Vector3.zero, sea.look or Vector3.new(1, 0, 0))
	-- no name plate floating over empty water while it lies hidden
	local bb = root:FindFirstChildWhichIsA("BillboardGui")
	if bb then
		bb.Enabled = sea.state ~= "hidden"
	end
end

local function syncTarget(mob)
	local id = mob.target and mob.target.UserId or 0
	if mob.lastTargetId ~= id then
		mob.lastTargetId = id
		mob.model:SetAttribute("TargetId", id)
	end
end

-- one attack: swing clip + MobAttack FX, `onStrike` runs on the clip's strike frame (if the monster still lives).
-- delay (U2 guard break / feint): the wind-up plays slower so the strike lands `delay` s later
-- targetModel (ranged, 0.1.133): the body the shot flies at (traced against walls); nil = at toPos
function MS.Swing(mob, toPos, onStrike, delay, targetModel)
	local ranged = mob.def.attackRange > 15
	delay = not ranged and delay or 0
	-- 0.1.347: humanoid fighters swing their weapon's player combo (Services/MobFighter); the FX names the clip + speed
	-- so every client times the impact on the same strike frame
	local clip, speed, n = Fighter.Pick(mob, delay > 0 and "break" or nil)
	Net.FX("MobAttack", { model = mob.model, to = toPos, ranged = ranged, from = mob.root.Position, delay = delay > 0 and delay or nil,
		clip = clip, speed = speed ~= 1 and speed or nil, combo = n, fin = n ~= nil and n >= #mob.fighter.list or nil }, mob.root.Position, 200)
	local strike
	if mob.fighter then
		strike = Fighter.Play(mob, clip, speed, delay) -- seconds to the strike frame (delay included)
		delay = 0
	else
		strike = Anim.Strike(clip)
		if mob.walkTrack then
			local tr = Anim.Play(mob.hum, clip, { fade = 0.05 })
			if tr and delay > 0 and strike > 0 then
				tr:AdjustSpeed(strike / (strike + delay))
				task.delay(strike + delay, function()
					if tr.IsPlaying then
						tr:AdjustSpeed(1)
					end
				end)
			end
		end
	end
	mob.swingStrike = strike + delay -- MobBrain.AfterSwing: the back-step starts after this
	mob.swingUntil = os.clock() + strike + delay + 0.15 -- MobBrain.Guard: no reflex guard mid-swing
	if ranged then
		-- 0.1.133: a monster's shot is a real projectile too (Services/Shots): it leaves 0.3 s in, flies toward the
		-- target's body as it is THEN, and stops on the first wall (no hit through walls); the client draws MobShot
		task.delay(0.3, function()
			if mob.dead or not mob.root then
				return
			end
			local aim = targetModel and targetModel.Parent and Shots.BodyAim(targetModel) or toPos
			local from = mob.root.Position + Vector3.new(0, 1, 0)
			local shot = Shots.Fire(from, aim, ProjCfg.Types.Mob, { bodies = targetModel and { { model = targetModel } } or nil, skip = mob.model })
			Net.FX("MobShot", { o = shot.from, vel = shot.vel, g = shot.g, t = shot.t, to = shot.pos, wall = shot.kind == "wall" and shot.normal or nil, hit = shot.kind == "body" or nil }, from, 220)
			if shot.kind == "body" or (not targetModel and shot.kind == "none") then
				task.delay(shot.t, function()
					if not mob.dead then
						onStrike()
					end
				end)
			end
		end)
		return
	end
	local swungAt = os.clock()
	task.delay(strike + delay, function()
		-- 0.1.436 hit-stun (HitStunService.Mob): a blow taken during the wind-up cancels this swing
		if not mob.dead and not ((mob.flinchAt or 0) > swungAt) then
			onStrike()
		end
	end)
end

-- remake R6 L3: a monster hits another monster (factions clash, MobBrain.FoeStep); the victim fights back if free
function MS.MobHit(att, victim)
	if victim.dead or not victim.root then
		return
	end
	MS.Damage(victim, (Formulas.Damage(att.def.atk, victim.def.def or 0, 1, 0)), nil, false)
	if not victim.dead and victim.target == nil and victim.foe == nil and Brain.Uses(victim) and not Brain.Busy(victim) then
		victim.foe = att
	end
end

local function step(mob, now)
	if mob.dead or not mob.root or not mob.root.Parent or mob.def.static or mob.opts.static then
		return
	end
	if (mob.stance or 0) > 0 and now - (mob.stanceAt or 0) > ST.DrainDelay then
		mob.stance = math.max(0, mob.stance - ST.Drain * 0.2) -- one AI step = 0.2 s
		stanceBar(mob)
	end
	Brain.FaceStep(mob, now) -- 0.1.327: a back-off / circling monster keeps its face on the player, then lets go
	if mob.knockUntil and now < mob.knockUntil then
		return -- skidding back from a knockback (MS.Knockback)
	end
	local def = mob.def
	syncTarget(mob)
	-- walk cycle: blend in with the speed, play faster when running
	if mob.walkTrack then
		local v = mob.root.AssemblyLinearVelocity
		local flatV = Vector3.new(v.X, 0, v.Z)
		local speed = flatV.Magnitude
		local w = math.clamp(speed / math.max(4, def.moveSpeed * 0.6), 0, 1)
		-- 0.1.327: moving backward under the face lock plays the step-back loop instead of the walk
		local back = mob.backTrack ~= nil and mob.faceUntil ~= nil and speed > 1 and flatV:Dot(mob.root.CFrame.LookVector) < -0.5 * speed
		local fw, bw = back and 0 or w, back and w or 0
		if math.abs(fw - mob.walkW) > 0.08 or math.abs(bw - (mob.backW or 0)) > 0.08 then
			mob.walkW, mob.backW = fw, bw
			mob.walkTrack:AdjustWeight(math.max(0.01, fw), 0.2)
			mob.walkTrack:AdjustSpeed(math.clamp(speed / (mob.walkRate or 8), 0.6, 2))
			if mob.backTrack then
				mob.backTrack:AdjustWeight(math.max(0.01, bw), 0.15)
				mob.backTrack:AdjustSpeed(math.clamp(speed / (mob.backRate or 6), 0.6, 2))
			end
		end
	end
	if mob.fighter then
		Fighter.Step(mob, Brain.Busy(mob)) -- 0.1.347: weapon stance while it has a target
	end
	-- remake R6: surrendering / fleeing / leaving monsters only do that
	if Brain.Busy(mob) then
		Brain.BusyStep(mob, now)
		return
	end
	local ok, troot = validTarget(mob, mob.target)
	if not ok then
		mob.target = nil
		if Brain.FoeStep(mob, now) then
			return -- remake R6 L3: fighting a monster of an enemy faction (or helping a friendly player)
		end
		if Brain.Uses(mob) then
			-- remake R6: sight cone + line of sight, hearing, a "?" look before the charge (MobBrain.Sense)
			local seen = Brain.Sense(mob, now)
			if seen then
				MS.Provoke(mob, seen)
				ok, troot = validTarget(mob, mob.target)
			end
		elseif def.aggro then
			mob.target = findAggroTarget(mob)
			ok, troot = validTarget(mob, mob.target)
		end
	end
	-- 0.1.398: a Marine hunting a Relic Seeker gives up once it lost sight of them long enough (MobBrain.HuntStep)
	if ok and troot and mob.huntOf and not Brain.HuntStep(mob, troot, now) then
		mob.target = nil
		ok, troot = false, nil
		if mob.hum then
			Nav.Halt(mob)
		end
	end
	if def.serpent and not mob.chain and mob.hum then
		serpentInit(mob)
		if mob.opts.seaBoss then
			seaInit(mob)
		end
	end
	if mob.sea then
		seaStep(mob, now)
		if mob.dead then
			return -- a one-shot serpent dived away for good
		end
		serpentBody(mob)
		return
	end
	if mob.chain then
		serpentBody(mob)
		if ok and troot and mob.hum then
			serpentStep(mob, troot, now)
			return
		end
	end
	if ok and troot and Brain.Fight(mob, troot, now) then
		return -- remake R6: breaking (surrender / flee), running to an ally, stepping back or holding a guard
	end
	if ok and troot and Tac.Pack(mob, troot, mob.target, now) then
		return -- U2 pack: waiting for a turn (circling) or flanking to the player's back
	end
	if ok and troot then
		-- measured to the monster's body, so huge bosses can bite players standing at their feet
		local dist = Reach.Gap(troot.Position, mob.model)
		local reach = def.attackRange
		if dist > reach then
			if Tac.Leap(mob, troot, mob.target, dist, now) then
				return -- U2 gap closer: leaps at a kiting / shooting player
			end
			if mob.hum then
				-- 0.1.44 (owner: monsters felt slow): a chase runs faster than a stroll
				local run = def.moveSpeed * GameConfig.MobAI.ChaseMult
				if math.abs(mob.hum.WalkSpeed - def.moveSpeed) < 0.01 then
					mob.hum.WalkSpeed = run
				end
				Nav.Go(mob, troot.Position, now, true)
			end
		else
			if mob.hum then
				Nav.Halt(mob)
			end
			local look = Vector3.new(troot.Position.X, mob.root.Position.Y, troot.Position.Z)
			if (look - mob.root.Position).Magnitude > 0.5 then
				mob.root.CFrame = CFrame.lookAt(mob.root.Position, look)
			end
			if now - mob.lastAttack >= Fighter.Gap(mob, def.attackSpeed) and now >= (mob.noAttackUntil or 0) then -- 0.1.347: quick strings, rest after the finisher
				mob.lastAttack = now
				local target = mob.target
				-- U2: a player turtling behind a guard gets a guard break, one parrying everything gets a feint
				local sw = Tac.SwingFor(mob, Tac.Pick(mob, target, now))
				if not sw and (def.isBoss or def.mini) then
					-- 0.1.87 color cue: a plain blow of a boss / elite glints YELLOW + energy; every other swing glows yellow
					-- on the client from its MobAttack FX (VFX tellGlow, 0.1.93)
					Net.FX("MobTell", { model = mob.model, kind = "normal", time = 0 }, mob.root.Position, 200)
				end
				MS.Swing(mob, troot.Position, function()
					-- 0.1.87: only lands if the target is still in reach on the strike frame (stepped / dashed out = miss)
					local tr = target and R.PlayerService.Root(target)
					local inReach = false
					if tr and mob.fighter and def.attackRange <= 15 and mob.root and target.Character then
						-- 0.1.365 Combat NPCs (MobFighter) swing like players: a frontal box (Config/Hitboxes, by their weapon)
						-- from where they face, reaching past their own body; the player's body must be in it
						local ok, _, msz = pcall(mob.model.GetBoundingBox, mob.model)
						local half = ok and math.max(msz.X, msz.Z) / 2 or 2
						local base = HitboxCfg.Weapon[mob.fighter.w] or HitboxCfg.Default
						local size = Vector3.new(base.X + 1, math.max(base.Y, ok and msz.Y or 8), half + def.attackRange + 3)
						local cf = Hitbox.Front(mob.root.Position, Hitbox.Flat(mob.root.CFrame.LookVector) or Vector3.new(0, 0, -1), size, 1)
						inReach = Hitbox.Touches(cf, size, target.Character)
						HitboxDebug.Box(cf, size, inReach)
					elseif tr then
						inReach = def.attackRange > 15 or Reach.Gap(tr.Position, mob.model) <= def.attackRange + 3
						if def.attackRange <= 15 then
							HitboxDebug.Zone(mob.model, def.attackRange + 3, tr.Position, inReach)
						end
					end
					if tr and inReach then
						R.CombatService.MonsterHit(mob, target, sw and sw.mult or 1, sw and sw.hit)
					elseif tr then
						Net.FX("Miss", { pos = tr.Position + Vector3.new(0, 3, 0) }, tr.Position, 150)
						if R.TokiService.IsOn(target, "Observation") then
							R.TokiService.Gain(target, "Observation", TokiGain.ObservationDodge) -- F9: read the blow (0.1.271: switched on)
						end
					end
				end, sw and sw.delay, target and target.Character)
				if sw and sw.delay then
					mob.lastAttack = now + sw.delay -- the slow swing counts toward the next one
				end
				if Fighter.StringDone(mob) then -- 0.1.347: never in the middle of a combo string
					pcall(Brain.AfterSwing, mob, troot, now) -- remake R6: humanoids step back or raise a guard
				end
			end
		end
		if def.isBoss and now >= mob.nextSpecial and Moves.Has(mob) then
			-- C3: a named move that fits the gap, else look again in a second
			mob.nextSpecial = now + (Moves.Try(mob, troot, now) and Moves.Cfg.Every or 1)
		elseif def.isBoss and now >= mob.nextSpecial then
			mob.nextSpecial = now + 9
			bossSpecial(mob)
		elseif def.mini and now >= mob.nextSpecial then
			mob.nextSpecial = now + 11
			miniSpecial(mob)
		end
	else
		-- Wander inside the zone; heal when back home
		if mob.hp < mob.maxHp and (mob.root.Position - mob.home).Magnitude < 20 then
			mob.hp = math.min(mob.maxHp, mob.hp + mob.maxHp * 0.05)
			mob.damageBy = {}
			mob.hurt = nil
			mob.fightAt = nil
			updateBar(mob)
		end
		Brain.Calm(mob, now) -- morale comes back, the low-HP retreat may happen again once healed
		if mob.state == "suspect" then
			return -- turned toward a noise, looking (MobBrain.Sense)
		end
		if mob.hum and math.abs(mob.hum.WalkSpeed - def.moveSpeed * GameConfig.MobAI.ChaseMult) < 0.01 then
			mob.hum.WalkSpeed = def.moveSpeed -- back to a stroll
		end
		if Life.Idle(mob, now) then
			return -- U6: a camp routine (patrol, rest, train, chat, sleep) or a skirmish squad marching
		end
		-- the walk goes through MobNav (around walls / houses, stuck = give up and pick another spot)
		if mob.hum and mob.wanderGoal and Nav.Go(mob, mob.wanderGoal, now) ~= "moving" then
			mob.wanderGoal = nil
		end
		if mob.hum and now >= mob.nextWander then
			mob.nextWander = now + 4 + math.random() * 5
			local center = mob.zone and mob.zone.center or mob.home
			local radius = mob.zone and mob.zone.radius or 10
			if (mob.root.Position - center).Magnitude > radius + 15 then
				mob.wanderGoal = mob.home
			else
				mob.wanderGoal = Nav.GroundPoint(center, radius, mob.root.Position.Y)
			end
		end
	end
end

function MS.SpawnIslandMobs()
	-- v0.25.143: dress each monster area first (clearing, border, lair) so it reads from the map
	local ok, err = pcall(require(script.Parent.Parent.World.MobZones).Build)
	if not ok then
		warn("[MobZones]", err)
	end
	for _, island in ipairs(Islands.List) do
		for _, sp in ipairs(island.spawns) do
			local cx, cz = island.x + sp.offset.X, (island.z or 0) + sp.offset.Y
			local center = groundAt(cx, cz)
			local zone = { center = center, radius = sp.radius }
			for _ = 1, sp.count do
				local a = math.random() * math.pi * 2
				local r = math.random() * sp.radius
				MS.Spawn(sp.monster, groundAt(cx + math.cos(a) * r, cz + math.sin(a) * r), { zone = zone })
			end
		end
		for _, sp in ipairs(island.minis or {}) do -- v0.25.148: one elite each, respawns from def.respawn
			local center = groundAt(island.x + sp.offset.X, (island.z or 0) + sp.offset.Y)
			MS.Spawn(sp.monster, center, { zone = { center = center, radius = sp.radius } })
		end
	end
end

function MS.Start()
	-- remake R6: the answer to a surrendered monster's prompt (MobBrain puts the prompt on it)
	Net.Handle("YieldChoice", function(player, data)
		if type(data) ~= "table" or type(data.uid) ~= "number" then
			return false
		end
		local mob = mobs[data.uid]
		local root = R.PlayerService.Root(player)
		if not mob or mob.dead or mob.state ~= "surrender" or not root or not mob.root then
			return false, "It already left"
		end
		if (root.Position - mob.root.Position).Magnitude > GameConfig.MobAI.Surrender.Reach then
			return false, "Too far"
		end
		-- F5b: { arrest = true } from a Marine (Yield turns it into a rob for anyone else)
		return MS.Yield(mob, player, data.arrest == true and "arrest" or data.rob == true)
	end, 0.5)
	MS.SpawnIslandMobs()
	Life.Start()
	task.spawn(function()
		local wake2, sleep2 = DORM.Wake * DORM.Wake, DORM.Sleep * DORM.Sleep
		local spots = {}
		while true do
			local now = os.clock()
			table.clear(spots)
			for _, pl in ipairs(Players:GetPlayers()) do
				local ch = pl.Character
				local pr = ch and ch.PrimaryPart
				if pr then
					table.insert(spots, pr.Position)
				end
			end
			for _, mob in pairs(mobs) do
				local root = mob.root
				if root and not mob.dead then
					local best = math.huge
					local p = root.Position
					for _, s in ipairs(spots) do
						local d = p - s
						local d2 = d.X * d.X + d.Y * d.Y + d.Z * d.Z
						if d2 < best then
							best = d2
						end
					end
					if mob.dormant then
						if best < wake2 then
							wake(mob)
						end
					elseif best > sleep2 and canSleep(mob) then
						sleep(mob)
					end
				end
				if not mob.dormant then
					local ok, err = pcall(step, mob, now)
					if not ok then
						warn("[MonsterService]", err)
					end
				end
			end
			task.wait(0.2)
		end
	end)
end

return MS
