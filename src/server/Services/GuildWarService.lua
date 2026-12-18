-- GuildWarService: guild war over sea forts (WoE-like)
-- Break a fort's Giant Signal Conch (core) and your guild takes the fort
-- During the war, players of different guilds can fight inside fort zones
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local Islands = require(Shared.Config.Islands)
local Net = require(Shared.Modules.Net)
local Formulas = require(Shared.Modules.Formulas)
local ItemDB = require(Shared.Modules.ItemDB)

local GW = {}
local R
local devFruitSpot = 0 -- Dev tab "Next Fruit Spot" (0.1.228)
local active = false
local endsAt = 0
local owners = {} -- fortId -> { guildId, guildName, faction }
local cores = {} -- fortId -> mob
local FORT_RADIUS = 130

function GW.Init(registry)
	R = registry
end

local function fortPos(fort)
	return Vector3.new(fort.x, 0, fort.z)
end

function GW.IsActive()
	return active
end

local function inFort(player)
	local root = R.PlayerService.Root(player)
	if not root then
		return false
	end
	for _, f in ipairs(Islands.Forts) do
		local d = (Vector2.new(root.Position.X, root.Position.Z) - Vector2.new(f.x, f.z)).Magnitude
		if d <= FORT_RADIUS then
			return true
		end
	end
	return false
end

-- 0.1.136: PvPService forces PvP ON for a guild member inside a fort zone while the war runs
function GW.InWarZone(player)
	return active and player:GetAttribute("GuildId") ~= nil and inFort(player)
end

function GW.CanFight(a, b)
	if not active then
		return false
	end
	local ga, gb = a:GetAttribute("GuildId"), b:GetAttribute("GuildId")
	return ga ~= nil and gb ~= nil and ga ~= gb and inFort(a) and inFort(b)
end

local function broadcast()
	local list = {}
	for _, f in ipairs(Islands.Forts) do
		local o = owners[f.id]
		table.insert(list, { id = f.id, name = f.name, owner = o and o.guildName or "-", faction = o and o.faction or "None" })
	end
	Net.PushAll("GuildWar", { active = active, endsAt = endsAt, serverTime = os.time(), forts = list })
end

local function spawnCore(fort)
	local center = R.MonsterService.GroundAt(fort.x, fort.z)
	local owner = owners[fort.id]
	cores[fort.id] = R.MonsterService.Spawn("FortCore", center, {
		noRespawn = true,
		hpMult = GameConfig.GuildWar.CoreHP / 60000,
		canDamage = function(player)
			local gid = player:GetAttribute("GuildId")
			return active and gid ~= nil and (not owner or owner.guildId ~= gid)
		end,
		onDeath = function(_, killer)
			cores[fort.id] = nil
			if not active then
				return
			end
			if killer and killer:GetAttribute("GuildId") then
				owners[fort.id] = {
					guildId = killer:GetAttribute("GuildId"),
					guildName = killer:GetAttribute("GuildName"),
					faction = killer:GetAttribute("Faction"),
				}
				Net.PushAll("Announce", { text = "🏴 " .. killer:GetAttribute("GuildName") .. " captured " .. fort.name .. "!", kind = "war" })
			end
			broadcast()
			task.delay(3, function()
				if active then
					spawnCore(fort)
				end
			end)
		end,
	})
end

function GW.StartWar()
	if active then
		return
	end
	active = true
	endsAt = os.time() + GameConfig.GuildWar.Duration
	for _, f in ipairs(Islands.Forts) do
		spawnCore(f)
	end
	Net.PushAll("Banner", { title = "GUILD WAR!", subtitle = SN.Text("The battle for the Azure East forts has begun!") })
	broadcast()
end

function GW.EndWar()
	if not active then
		return
	end
	active = false
	for id, mob in pairs(cores) do
		if not mob.dead then
			R.MonsterService.Kill(mob)
		end
		cores[id] = nil
	end
	-- Rewards: online members of each fort-holding guild
	for _, f in ipairs(Islands.Forts) do
		local o = owners[f.id]
		if o then
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl:GetAttribute("GuildId") == o.guildId then
					R.PlayerService.AddBeli(pl, 100000)
					R.InventoryService.AddItem(pl, "TidecoreShard", 3)
					R.InventoryService.AddItem(pl, "TreasureMap", 1)
					R.PlayerService.Notify(pl, "Fort reward: " .. f.name, "good")
				end
			end
		end
	end
	Net.PushAll("Banner", { title = "GUILD WAR OVER", subtitle = "The forts have been decided" })
	broadcast()
end

function GW.Start()
	Net.Handle("GetGuildWar", function()
		broadcast()
		return true
	end, 2)
	-- Admin commands for testing (game owner or Studio only). 0.1.112: `player` = the Dev tab's target player
	-- (data.target, resolved in the handler below), `caller` = the developer who pressed the button
	local function runAdmin(player, data, caller)
		if data.cmd == "gw_start" then
			GW.StartWar()
		elseif data.cmd == "gw_end" then
			GW.EndWar()
		elseif data.cmd == "level" then
			local p = R.DataService.Get(player)
			p.baseLevel = math.clamp(tonumber(data.value) or 70, 1, GameConfig.MaxBaseLevel)
			p.jobLevel = math.max(p.jobLevel, 10)
			p.statPoints = math.max(0, Formulas.PointsAt(p.baseLevel) - Formulas.Spent(p.stats)) -- every point of the new level
			p.skillPoints += 20
			R.PlayerService.Recompute(player)
		elseif data.cmd == "talentpick" then
			-- 0.1.389 (newbie playtest): one Talent pick, as a level-up gives, to test the PICK guide chain
			R.TalentService.OnLevelUp(player, 1)
		elseif data.cmd == "resetlevel" then
			-- back to a fresh Lv 1 character (class, items, quests kept) to test early combat
			local p = R.DataService.Get(player)
			p.baseLevel, p.baseExp, p.jobLevel, p.jobExp = 1, 0, 1, 0
			p.statPoints, p.skillPoints = Formulas.PointsAt(1), 1
			p.stats = { VIT = 0, END = 0, WIL = 0, WPN = 0, MAR = 0, FRU = 0 }
			for id in pairs(p.skills) do
				p.skills[id] = 1
			end
			R.PlayerService.Recompute(player)
			return true, "Reset to Lv 1"
		elseif data.cmd == "resetdata" then
			-- 0.1.201 (owner): Reset Data (was "New Player" / resetall): the played slot becomes a brand-new character
			-- (DataService.ResetProfile keeps receipts, perks, guild + its faction, look, race and race spins), saved,
			-- then the player goes back to the title menu: no Origin = character creation again, then the intro.
			-- Cannot be undone; the Dev tab asks twice.
			local slot = R.DataService.Slot(player)
			warn(string.format("[Admin] RESET DATA by %s (%d) -> %s (%d) slot %s", caller.Name, caller.UserId, player.Name, player.UserId, tostring(slot)))
			pcall(R.ShipService.DespawnShipOf, player)
			pcall(R.MarketService.CloseStall, player)
			pcall(R.FruitService.RemoveFruit, player)
			pcall(R.CombatService.ClearBuffs, player)
			R.PearlService.DevReset(player)
			local fresh = R.DataService.ResetProfile(player)
			if fresh then
				fresh.lastPlayed = os.time() -- the title menu selects the last played slot: PLAY = this one (Origin pick)
			end
			R.PlayerService.ReturnToMenu(player)
			Net.Push(player, "ForceMenu", { reason = "reset", by = caller ~= player and caller.DisplayName or nil })
			return true, "Data reset: back to character creation"
		elseif data.cmd == "heritage" then
			-- test any heritage (+ variant) on the current character
			local Looks = require(ReplicatedStorage.Shared.Config.Looks)
			local id, var = string.match(tostring(data.value or ""), "^(%w+):?(%d*)$")
			local h = id and Looks.HeritageById[id]
			if not h then
				return false, "Unknown race"
			end
			local p = R.DataService.Get(player)
			p.heritage = id
			p.heritageVariant = tonumber(var) or 1
			p.heritageMode = "flame"
			player:SetAttribute("Heritage", id)
			player:SetAttribute("HeritageMode", "flame")
			R.PlayerService.Recompute(player)
			task.defer(function()
				if player.Parent then
					R.PlayerService.Respawn(player)
				end
			end)
			return true, "Race: " .. h.name
		elseif data.cmd == "role" then
			-- v0.25.129: "FourTempests" / "SevenPrivateers" / "none" (beta top pirates); 0.1.112: who = the Dev tab target box
			local role = string.match(tostring(data.value or ""), "^(%a+)")
			local target = player
			local tp = R.PlayerService.Profile(target)
			if not tp then
				return false, "Not loaded"
			end
			tp.titles = tp.titles or {}
			for _, id in ipairs({ "FourTempests", "SevenPrivateers" }) do
				tp.titles[id] = nil
				if tp.title == id then
					tp.title = ""
				end
			end
			if role ~= "none" then
				if role ~= "FourTempests" and role ~= "SevenPrivateers" then
					return false, "Unknown role " .. tostring(role)
				end
				R.TitleService.Grant(target, role)
				tp.title = role
			end
			R.PlayerService.MarkDirty(target)
			R.TitleService.Refresh(target, true)
			return true, "Role " .. tostring(role)
		elseif data.cmd == "toki" then
			-- v0.25.70: "Conqueror" / "none" (beta top players); 0.1.112: who = the Dev tab target box
			local kind = string.match(tostring(data.value or ""), "^(%a+)")
			if kind == "none" then
				for _, k in ipairs({ "Conqueror", "Armament", "Observation" }) do
					R.TokiService.Remove(player, k)
				end
				R.TokiService.GrantEvasive(player, false) -- 0.1.271
				return true, SN.Text("Toki + Evasive removed")
			elseif kind == "Evasive" then
				-- 0.1.271 (owner 8 Dec): Evasive (Ctrl) is unlocked here until the sea-2 teacher exists
				R.TokiService.GrantEvasive(player, true)
				return true, "Evasive learned (Ctrl)"
			elseif kind == "Three" then
				-- 0.1.271: Armament (J) + Observation (G) + Evasive (Ctrl) in one press
				R.TokiService.Grant(player, "Armament", "dev")
				R.TokiService.Grant(player, "Observation", "dev")
				R.TokiService.GrantEvasive(player, true)
				return true, "Armament (J) + Observation (G) + Evasive (Ctrl)"
			end
			if not R.TokiService.Grant(player, kind, "dev") then
				return false, SN.Text("Unknown Toki or already has it")
			end
			return true, kind .. SN.Text(" Toki given")
		elseif data.cmd == "tokilv" then
			-- F9 Toki Mastery (Dev tab): "+5" = every Toki you own up 5 levels, "1" / "25" = set them, "exp" = +200 EXP each
			local v = tostring(data.value or "")
			local TokiCfg = require(Shared.Config.Toki)
			local p = R.PlayerService.Profile(player)
			local n = 0
			for _, k in ipairs(TokiCfg.Kinds) do
				if p and R.TokiService.Has(p, k.id) then
					n += 1
					if v == "exp" then
						R.TokiService.Gain(player, k.id, 200)
					else
						local add = string.match(v, "^%+(%d+)$")
						local lv = add and R.TokiService.Level(p, k.id) + tonumber(add) or tonumber(v) or 1
						R.TokiService.SetLevel(player, k.id, lv)
					end
				end
			end
			if n == 0 then
				return false, SN.Text("No Toki to train (give one first)")
			end
			return true, SN.Text("Toki Mastery: ") .. v
		elseif data.cmd == "tokiroar" then
			-- 0.1.265 Conqueror detail (Dev tab): "" = your Roar now (no SP / cooldown); "clash" = a still copy of you
			-- 30 studs ahead roars in a rival color, then you roar 0.6 s later: the domes meet and the sky splits
			local TokiCfg = require(Shared.Config.Toki)
			local skill = TokiCfg.Skills[1]
			local p = R.PlayerService.Profile(player)
			local root = R.PlayerService.Root(player)
			if not (p and root and R.TokiService.Has(p, "Conqueror")) then
				return false, SN.Text("Give yourself the Conqueror Toki first")
			end
			if data.value == "clash" then
				local char = player.Character
				local was = char.Archivable
				char.Archivable = true
				local ok, rival = pcall(function()
					return char:Clone()
				end)
				char.Archivable = was
				if not ok or not rival then
					return false, "Could not copy your character"
				end
				for _, dsc in ipairs(rival:GetDescendants()) do
					if dsc:IsA("BaseScript") or dsc:IsA("ProximityPrompt") then
						dsc:Destroy()
					elseif dsc:IsA("BasePart") then
						dsc.Anchored = true
						dsc.CanCollide = false
					end
				end
				local hum = rival:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				end
				rival.Name = "ConquerorRival"
				local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
				local at = root.Position + look * 30
				rival:PivotTo(CFrame.lookAt(at, Vector3.new(root.Position.X, at.Y, root.Position.Z)))
				rival.Parent = workspace
				game:GetService("Debris"):AddItem(rival, 9)
				-- a rival color that reads against yours: red against blues / cyans / purples, else blue
				local ok, mine = pcall(Color3.fromHex, p.toki.Conqueror and p.toki.Conqueror.color or "")
				local h = ok and select(1, mine:ToHSV()) or 0
				local color = (h > 0.4 and h < 0.8) and "#FF2E2E" or "#3D5BFF"
				R.TokiService.RivalRoar(rival, at, R.TokiService.Range(player, "Conqueror", skill.radius), color)
				task.delay(0.6, function()
					if player.Parent then
						R.TokiService.Roar(player, skill)
					end
				end)
				return true, "Rival Conqueror roars: roar back!"
			end
			R.TokiService.Roar(player, skill)
			return true, "Conqueror's Roar"
		elseif data.cmd == "cuffme" then
			-- F5b dev check: cuff yourself (a free pair, you as the Marine), wait out the timer -> nearest jail;
			-- value "free" = serve the rest of your sentence now (released into the corridor on the next tick)
			if data.value == "free" then
				local p = R.PlayerService.Profile(player)
				if not (p and R.MarineService.Jailed(player)) then
					return false, "Not in jail"
				end
				p.jailUntil = os.time()
				return true, "Released"
			end
			R.InventoryService.AddItem(player, "SeastoneCuffs", 1)
			if not R.MarineService.Cuff(player, player) then
				return false, "Already cuffed or jailed"
			end
			return true, "Cuffed: jail in " .. tostring(GameConfig.Marine.CuffSeconds) .. " s"
		elseif data.cmd == "removefruit" then
			if not R.FruitService.RemoveFruit(player) then
				return false, "No fruit to remove"
			end
			return true, "Fruit power removed"
		elseif data.cmd == "beli" then
			R.PlayerService.AddBeli(player, tonumber(data.value) or 1000000)
		elseif data.cmd == "items" then
			for _, id in ipairs({ "IronIngot", "Gunpowder", "Wood", "SailCloth", "SteelOre", "TidecoreShard", "PureTidecore", "TreasureWood" }) do
				R.InventoryService.AddItem(player, id, 50)
			end
		elseif data.cmd == "give" then -- remake R5 tests: "ItemId:qty" (negative qty takes them away)
			local id, n = tostring(data.value or ""):match("^([%w_]+):?(%-?%d*)$") -- ids like Blade_Seafoam have "_"
			n = tonumber(n) or 1
			if not id or not ItemDB.Get(id) then
				return false, "use ItemId:qty"
			end
			if n > 0 then
				R.InventoryService.AddItem(player, id, math.min(n, 999))
			else
				R.InventoryService.RemoveItem(player, id, math.min(-n, R.InventoryService.Count(player, id)))
			end
			return true
		elseif data.cmd == "bossdrops" then -- 0.1.88: the boss signature pieces (Dev tab -> Player -> Boss Drops)
			for _, id in ipairs({ "Blade_BreakwaterAxe", "Blade_JesterKnife", "Blade_Hushclaw", "Blade_Reefgnasher", "Hammer_ArmadaMaul", "ArmadaPlate", "HushglassSpecs", "StillhandWatch", "TumblerAnklet", "AnchorBangle" }) do
				R.InventoryService.AddItem(player, id, 1)
			end
		elseif data.cmd == "weapons" then -- v0.25.105: every famed blade + green class weapon (Index / Evolve tests)
			local ItemDB = require(Shared.Modules.ItemDB)
			local list = table.clone(ItemDB.Greens)
			for _, tier in ipairs({ "Fathom", "Tide", "Awakened" }) do
				table.move(ItemDB.Blades[tier], 1, #ItemDB.Blades[tier], #list + 1, list)
			end
			for _, id in ipairs(list) do
				R.InventoryService.AddItem(player, id, 1)
			end
		-- ===== test helpers for fruits / pets / pearls / quests =====
		elseif data.cmd == "fruit" then
			local Fruits = require(Shared.Config.Fruits)
			local f = Fruits.ById[tostring(data.value)]
			if not f then
				return false, "Unknown fruit"
			end
			R.FruitService.Give(player, f, "dev")
		elseif data.cmd == "mastery" then
			R.FruitService.GainMastery(player, 5000)
		elseif data.cmd == "spawnfruit" then
			-- 0.1.228 F4: "next" = the next Fruit Spot in order, you land beside it (check every spot: not in the ground)
			if tostring(data.value) == "next" then
				local list = R.FruitService.SpotList()
				if #list == 0 then
					return false, "no Fruit Spots"
				end
				devFruitSpot = devFruitSpot % #list + 1
				local s = list[devFruitSpot]
				local m, _, spot = R.FruitService.SpawnTreeFruit(s.id)
				if m and m.PrimaryPart and player.Character then
					-- 0.1.237 (Studio check: a bare PivotTo was pulled back by MoveGuard): the proper long-jump teleport
					R.PlayerService.TeleportTo(player, CFrame.new(m.PrimaryPart.Position + Vector3.new(5, 3, 5), m.PrimaryPart.Position), true)
				end
				return true, string.format("Fruit Spot %d/%d %s (%s, %s)%s", devFruitSpot, #list, s.id, s.kind, s.island.name, spot and "" or " - NO GROUND there, fell back to a random place")
			end
			R.FruitService.SpawnTreeFruit() -- alert only if the tester holds the Fruit Notifier (v0.25.61)
		elseif data.cmd == "models" then
			local n = R.AssetService.Gallery(caller)
			local failed = {}
			for name in pairs(R.AssetService.Failed) do
				table.insert(failed, name)
			end
			return true, n .. " models" .. (#failed > 0 and ("  •  failed: " .. table.concat(failed, ", ")) or "")
		elseif data.cmd == "eggs" then
			R.InventoryService.AddItem(player, "SeaEgg", 3)
			R.InventoryService.AddItem(player, "GoldenEgg", 2)
			R.InventoryService.AddItem(player, "SeaBait", 10)
		elseif data.cmd == "petlevel" then
			local p = R.DataService.Get(player)
			local pet = p.activePet and R.PetService.Find(p, p.activePet)
			if not pet then
				return false, "Summon a pet first"
			end
			pet.level = math.min(50, pet.level + 15)
			R.PetService.SetAttributes(player, p)
			R.PlayerService.MarkDirty(player)
		elseif data.cmd == "pearls" then
			R.PearlService.Credit(player, 1000, "dev")
		elseif data.cmd == "field" then -- remake: Field Job Mastery level for tests, value "Gunner:50"
			local field, lv, xp = tostring(data.value or ""):match("^(%a+):(%d+):?(%d*)$") -- optional ":xp" (restore after tests)
			local p = R.DataService.Get(player)
			if not field or not p or not table.find({ "Shipwright", "Navigator", "Cook", "Doctor", "Gunner" }, field) then
				return false, "use Field:Level, e.g. Gunner:50"
			end
			p.mastery = p.mastery or {}
			p.mastery[field] = { lv = math.clamp(tonumber(lv), 1, 50), xp = tonumber(xp) or 0 }
			R.PlayerService.Recompute(player)
			R.PlayerService.MarkDirty(player)
		elseif data.cmd == "rep" then -- remake R6 L2 tests: "Marine:-40" sets that raw standing (Marine / Pirate / Town)
			local id, n = tostring(data.value or ""):match("^(%a+):(%-?%d+)$")
			local p = R.DataService.Get(player)
			if not id or not p or not table.find({ "Marine", "Pirate", "Town" }, id) then
				return false, "use Faction:Score, e.g. Marine:-40"
			end
			p.rep = p.rep or {}
			p.rep[id] = math.clamp(tonumber(n), -100, 100)
			R.RepService.Refresh(player, true)
			R.PlayerService.MarkDirty(player)
		elseif data.cmd == "originland" then -- 0.1.197 tests: stand where that Origin's intro ends (its first spawn)
			local cf = R.OriginService.LandCFrame(tostring(data.value or ""))
			if not cf then
				return false, "no landing spot (use an Origin id)"
			end
			R.PlayerService.TeleportTo(player, cf, true)
			return true
		elseif data.cmd == "prologue" then -- remake R5 tests: "<OriginId>" starts that prologue, "off" ends it,
			-- "talk" / "kill" do the current step's Talk / Kill goal (main quest step is never touched)
			local p = R.DataService.Get(player)
			local v = tostring(data.value or "")
			local q = p and p.quest
			if not q then
				return false, "no quest"
			end
			local Quests = require(game:GetService("ReplicatedStorage").Shared.Config.Quests)
			local s = R.QuestService.StepOf(p)
			if v == "off" then
				if q.pro and q.pro.keep then
					q.progress = q.pro.keep -- the main step's progress from before the test
				end
				q.pro = nil
				if R.TutorialService then
					R.TutorialService.Release(player) -- C3: kit back, no-death off, training props gone
				end
			elseif v == "talk" then
				if not (s and s.goal.kind == "Talk") then
					return false, "not a Talk step"
				end
				R.QuestService.OnTalk(player, s.goal.target, s.island)
				return true
			elseif v == "kill" then
				if not (s and s.goal.kind == "Kill") then
					return false, "not a Kill step"
				end
				R.QuestService.Event(player, "Kill", s.goal.target, s.goal.count or 1)
				return true
			elseif Quests.Prologue[v] then
				q.pro = { origin = v, i = 1, v = Quests.ProVersion, keep = q.pro and q.pro.keep or q.progress }
				q.progress = 0
				-- C3: like a new character (no Sea Chart / Ship until the teacher's kit step, no death); "off" undoes it
				if R.TutorialService then
					R.TutorialService.NewCharacter(p)
				end
			else
				return false, "use an Origin id, off, talk or kill"
			end
			R.PlayerService.MarkDirty(player)
			R.QuestService.Check(player)
			R.QuestService.Push(player, true)
			return true
		elseif data.cmd == "shiphurt" then -- remake M4: hole your own ship for repair tests (value = damage, adds water)
			local ship = R.ShipService.GetShipOf(player)
			if not ship then
				return false, "no ship out"
			end
			local dmg = math.clamp(math.floor(tonumber(data.value) or 300), 1, math.max(1, math.floor(ship.hp) - 1))
			R.ShipService.DamageShip(ship, dmg)
		elseif data.cmd == "meal" then -- 0.1.288 Ships v3 N5: the crew eats from the larder now (morale shown 25 first so the gain shows)
			local ship = R.ShipService.GetShipOf(player)
			if not ship or not ship.morale then
				return false, "no ship out"
			end
			if (ship.crewN or 0) <= 0 then
				return false, "no sailors aboard: nobody eats"
			end
			if tostring(data.value) == "low" then
				ship.morale = 25
				ship.model:SetAttribute("Morale", 25)
			end
			ship.mealAt = 0
			return true
		elseif data.cmd == "loyalty" then -- 0.1.289 Ships v3 N6: "+20" / "-20" every sailor, "port" = a port call, "deed:<Deed>"
			-- 0.1.290: "rehire" = this session's deserters come back; "json:{record}" = put a saved sailor record back
			local p = R.DataService.Get(player)
			local v0 = tostring(data.value)
			if v0 == "rehire" then
				return true, R.RecruitService.RehireDeserted(player)
			elseif string.sub(v0, 1, 5) == "json:" then
				local ok, rec = pcall(game:GetService("HttpService").JSONDecode, game:GetService("HttpService"), string.sub(v0, 6))
				if not ok then
					return false, "bad json"
				end
				return R.RecruitService.Rehire(player, rec)
			end
			if not (p and p.recruits and #p.recruits > 0) then
				return false, "no sailors"
			end
			local v = tostring(data.value)
			local deed = string.match(v, "^deed:(%w+)$")
			if deed then
				local liked, disliked = R.RecruitService.Ideal(player, deed)
				return true, deed .. ": " .. liked .. " liked, " .. disliked .. " didn't"
			elseif v == "port" then
				return true, R.RecruitService.PortCall(player) .. " jumped ship"
			end
			local d = tonumber(v) or 0
			for _, r in ipairs(p.recruits) do
				R.RecruitService.Loyalty(player, r, d)
			end
			return true
		elseif data.cmd == "mutiny" then -- 0.1.293 Ships v3 N7: "warn" (Quell window) / "now" (straight to the fight) / "end"
			local v = tostring(data.value)
			if v == "end" then
				return R.RecruitService.EndMutiny(player), "mutiny ended"
			end
			return R.RecruitService.ForceMutiny(player, v == "now")
		elseif data.cmd == "combo" then -- N7: "reset" = every crew combo ready now, "any" = toggle: any Devoted sailor leads every combo
			if data.value == "any" then
				local on = player:GetAttribute("ComboAnyJob") ~= true
				player:SetAttribute("ComboAnyJob", on or nil)
				return true, on and "Combos: any Devoted sailor leads every combo (test)" or "Combos: each needs its own job again"
			end
			for _, id in ipairs(require(game:GetService("ReplicatedStorage").Shared.Config.Recruits).ComboOrder) do
				player:SetAttribute("ComboReady_" .. id, nil)
			end
			return true, "combos ready"
		elseif data.cmd == "fleet" then -- N7: "+20" / "-20" every consort sailing with you, "betray" = the first one turns the fleet, "port"
			local v = tostring(data.value)
			local list = R.ShipService.FleetOf(player)
			if v == "port" then
				return true, R.ShipService.FleetPortCall(player) .. " left the fleet"
			end
			if #list == 0 then
				return false, "no consort ships with you (RECRUIT a ship that struck its colours)"
			end
			if v == "betray" then
				list[1].fleet.instigator = true
				R.ShipService.Betray(list[1])
				return true, "betrayal"
			end
			for _, o in ipairs(list) do
				R.ShipService.FleetLoyalty(o, tonumber(v) or 0)
			end
			return true, #list .. " consorts at " .. list[1].fleet.loyalty
		elseif data.cmd == "hitbox" then -- 0.1.96 Combat: strike checks drawn (HitboxDebug): body boxes, reach balls, mob strike zones
			require(script.Parent.HitboxDebug).Set(tostring(data.value) == "on")
			return true
		elseif data.cmd == "redtide" then -- U3 Legends: start / end the Red Tide now (VeteranService)
			if tostring(data.value) == "off" then
				return R.VeteranService.EndTide()
			end
			return R.VeteranService.StartTide(tonumber(data.value) or nil)
		elseif data.cmd == "veteran" then -- U3 Legends: the closest field monster acts as if it had taken you down
			local root = R.PlayerService.Root(player)
			local best, bd
			for _, mob in ipairs(root and R.MonsterService.InRadius(root.Position, 60) or {}) do
				local d = (mob.root.Position - root.Position).Magnitude
				if R.VeteranService.Eligible(mob) and (not bd or d < bd) then
					best, bd = mob, d
				end
			end
			if not best then
				return false, "no field monster within 60 studs"
			end
			return R.VeteranService.Promote(best, player)
		elseif data.cmd == "trials" then -- O1: "open" (jump the story to E05) / "pass" (finish the next open trial) / "reset"
			local p = R.PlayerService.Profile(player)
			local Quests = require(game:GetService("ReplicatedStorage").Shared.Config.Quests)
			if not p or type(p.quest) ~= "table" then
				return false, "no quest"
			end
			local v = tostring(data.value)
			local back = v:match("^step:(%w+)$") -- 0.1.303 (S2 QA): "step:T03" puts the main story back after a board test
			if back then
				if not Quests.ById[back] then
					return false, "no quest step " .. back
				end
				p.quest.step = Quests.ById[back].index
				p.quest.progress = 0
				p.quest.pro = nil
				R.PlayerService.MarkDirty(player)
				R.QuestService.Check(player)
				R.QuestService.Push(player, true)
				return true, "main story at " .. back
			end
			if v == "open" then
				p.quest.step = Quests.ById.E05.index
				p.quest.progress = 0
				p.quest.pro = nil
			elseif v == "reset" then
				p.trials = nil
			elseif v == "pass" then
				if not R.QuestService.TrialsOpen(p) then
					return false, "open the board first"
				end
				p.trials = p.trials or {}
				p.trials.n = p.trials.n or {}
				p.trials.b = p.trials.b or {}
				p.trials.done = p.trials.done or {}
				for _, t in ipairs(Quests.Trials) do
					if not t.soon and not p.trials.done[t.id] and t.kind ~= "Legends" then
						if t.kind == "Boss" and t.distinct then
							p.trials.b[t.id] = {}
							for i = 1, t.count do
								p.trials.b[t.id][t.targets[i]] = true
							end
						elseif t.kind == "Any" then
							p.trials.n[t.id .. ":" .. t.any[1].kind] = t.any[1].count
						else
							p.trials.n[t.id] = t.count
						end
						break
					end
				end
			else
				return false, "open, pass or reset"
			end
			R.PlayerService.MarkDirty(player)
			R.QuestService.Check(player)
			R.QuestService.Push(player, v == "open")
			return true
		elseif data.cmd == "welcome" then -- O7: "start" | "grudge <0-4>" | "leader" | "end"
			return R.WelcomeService.Dev(player, tostring(data.value))
		elseif data.cmd == "npctalk" then -- U7 Legends: "offer <id>" | "dig [tier]" | "rumor" | "informant" | "reset"
			return R.NpcTalkService.Dev(player, tostring(data.value))
		elseif data.cmd == "moblife" then -- U6 Legends: "day" | "night" | "clock" (camp routine), "commander" (nearest ground), "skirmish" (this island)
			return R.MonsterService.Life.Dev(player, tostring(data.value))
		elseif data.cmd == "islandevent" then -- U5 Legends: "ShopRaid" / "FarmRaid" / "DockRaid" / "random" on the island you stand on; "win" = beat it now
			local root = R.PlayerService.Root(player)
			local id = root and R.AffinityService.IslandAt(root.Position)
			if not id then
				return false, "stand on an island"
			end
			local v = tostring(data.value)
			if v == "win" then
				return R.IslandEventService.DevWin(player, id)
			end
			local ev, why = R.IslandEventService.StartEvent(id, v ~= "random" and v or nil)
			if not ev then
				return false, why
			end
			return true, ev.name .. " on " .. id .. " (" .. #ev.mobs .. " raiders)"
		elseif data.cmd == "affinity" then -- U4 Legends: Island Affinity of the island you stand on: "+n" / "-n" / "trusted" / "reset"
			local root = R.PlayerService.Root(player)
			local id = root and R.AffinityService.IslandAt(root.Position)
			local p = R.PlayerService.Profile(player)
			if not id or not p then
				return false, "stand on an island"
			end
			local v = tostring(data.value)
			if v == "trusted" then
				R.AffinityService.Mark(player, id, "story", 0)
				R.AffinityService.Mark(player, id, "legend", 0)
				R.AffinityService.Add(player, id, 100, "dev")
			elseif v == "reset" then
				p.affinity = p.affinity or {}
				p.affinity[id] = 0
				for k in pairs(p.affinityMarks or {}) do
					if k:sub(1, #id + 1) == id .. ":" then
						p.affinityMarks[k] = nil
					end
				end
				R.AffinityService.Add(player, id, 0)
			else
				R.AffinityService.Add(player, id, tonumber(v) or 0, "dev")
			end
			return true, id .. ": " .. R.AffinityService.Score(p, id)
		elseif data.cmd == "legend" then -- U8 tests: "Id" = start that story at step 1, "Id:n" = jump to step n,
			-- "Id:secret" = jump to its secret mini boss step, "Id:reset" = forget it (active and done)
			local Legends = require(Shared.Config.Legends)
			local id, arg = tostring(data.value or ""):match("^(%w+):?(%w*)$")
			local sc = id and Legends.Scenarios[id]
			local p = R.PlayerService.Profile(player)
			if not sc or not p then
				return false, "use StoryId, StoryId:2, StoryId:secret or StoryId:reset"
			end
			local s = R.LegendService.StateOf(p)
			s.done[id] = nil
			local step = tonumber(arg) or 1
			if arg == "secret" then
				step = nil
				for i, st in ipairs(sc.steps) do
					if st.goal and st.goal.secret then
						step = i
					end
				end
				if not step then
					return false, id .. " has no secret step"
				end
			end
			if arg == "reset" then
				s.active[id] = nil
			else
				s.active[id] = { step = math.clamp(step, 1, #sc.steps), n = 0 }
			end
			R.LegendService.Refresh(player)
			R.PlayerService.MarkDirty(player)
			return true, id .. (s.active[id] and (" -> step " .. s.active[id].step) or " reset")
		elseif data.cmd == "chapter" then -- 0.1.298 Origin chapters: "2" / "3" = open your Origin's chapter at step 1,
			-- "2:4" = jump to step 4, "2:last" = its last step, "2:reset" = forget it, "haven" = Haven line on / off
			local p = R.PlayerService.Profile(player)
			local v = tostring(data.value or "")
			if not (p and p.origin) then
				return false, "no Origin on this save"
			end
			if v == "haven" then
				p.conchHaven = not p.conchHaven or nil
				player:SetAttribute("ConchHaven", p.conchHaven)
				R.PlayerService.MarkDirty(player)
				return true, "Haven line " .. (p.conchHaven and "on" or "off")
			end
			local n, arg = v:match("^([123]):?(%w*)$") -- 1 = chapter 1b (0.1.304)
			if not n then
				return false, "use 1, 2, 3, 2:4, 3:last, 2:reset or haven"
			end
			local id = "Ch" .. n .. "_" .. p.origin
			if arg == "last" then
				arg = tostring(#require(Shared.Config.OriginChapters).Chapters[id].steps)
			end
			return R.OriginChapterService.AdminSet(player, id .. (arg ~= "" and (":" .. arg) or ""))
		elseif data.cmd == "origin" then -- 0.1.303 (S2 QA): switch this save's Origin (chapter tests for the other Origins)
			local p = R.PlayerService.Profile(player)
			local Origins = require(Shared.Config.Origins)
			local v = tostring(data.value or "")
			if not p then
				return false, "no profile"
			end
			if not Origins.List[v] then
				local ids = {}
				for id in pairs(Origins.List) do
					table.insert(ids, id)
				end
				table.sort(ids)
				return false, "Origin is " .. tostring(p.origin) .. "; pick one of " .. table.concat(ids, ", ")
			end
			p.origin = v
			player:SetAttribute("Origin", v)
			R.PlayerService.MarkDirty(player)
			return true, "Origin = " .. v
		elseif data.cmd == "wfclear" then -- 0.1.101: wipe the Studio World First store + your own claims
			return R.WorldFirstService.Clear(player)
		elseif data.cmd == "clearflag" then -- 0.1.120 (O9): reset a crew flag: value = crew name / id, else the target's crew
			local v = type(data.value) == "string" and data.value:sub(1, 40) or ""
			return R.GuildService.ClearFlag(v ~= "" and v or player)
		elseif data.cmd == "flagreports" then
			local list = R.GuildService.FlagReports(6)
			return true, #list == 0 and "No flag reports" or table.concat(list, "\n")
		elseif data.cmd == "secretboss" then -- 0.1.417: "spawn" | "reset" | "end" | "spot" | "status" (SecretBossService)
			return R.SecretBossService.Admin(player, data.value)
		elseif data.cmd == "coastbattery" then -- O8: "Friendly|Neutral|Unfriendly|Hostile" test standing, "real", "rebuild", "status", "sail:<IslandId>"
			return R.CoastBatteryService.Admin(player, data.value)
		elseif data.cmd == "status" then -- Ships v3 N1 (0.1.263): "Burn" | "Poison" | "Bleed" | "Blind" on yourself, "cure", "antidote" (+3)
			local v = tostring(data.value or "")
			if v == "cure" then
				return true, "Cured " .. R.StatusService.Cure(player) .. " status(es)"
			elseif v == "antidote" then
				R.InventoryService.AddItem(player, "Antidote", 3)
				return true, "+3 Antidote"
			end
			return R.StatusService.Apply(player, v, {}), v
		elseif data.cmd == "shippart" then -- Ships v3 N2 (0.1.267): "chain" | "helm" | "gun" | "fix" | "info" on the nearest NPC ship at any distance (else yours); "mine:leak" | "mine:hurt" | "mine:info" on your own (N3)
			return R.ShipService.AdminParts(player, tostring(data.value or "info"))
		elseif data.cmd == "navdebug" then -- remake: MobNav paths drawn as neon dots (blue walk, orange jump) + model attr Nav
			local Nav = require(script.Parent.MobNav)
			Nav.SetDebug(tostring(data.value) == "on")
			return true
		elseif data.cmd == "seabeast" then
			-- Sea Beasts v2 (SeaBeastService): "Bramblejaw" | "Lanternmaw" | "random" (+ ":shiny" / ":albino" / ":sea2" /
			-- ":sea3") = a real fight near your ship (or you); "gallery" = both species side by side, harmless, 2 min;
			-- "phase2" | "phase3" | "exposed" | "move:<Move>" on the nearest; "clear" removes them all
			local SBS = R.SeaBeastService
			local SBC = require(game:GetService("ReplicatedStorage").Shared.Config.SeaBeasts)
			local v = tostring(data.value or "random")
			local c = caller.Character
			local root = c and c:FindFirstChild("HumanoidRootPart")
			if not root then
				return false, "no character"
			end
			if v == "clear" then
				SBS.Clear()
				return true, "sea beasts cleared"
			end
			local near = SBS.Nearest(root.Position)
			if v == "phase2" or v == "phase3" then
				if not near then
					return false, "no sea beast"
				end
				SBS.SetPhase(near, v == "phase2" and 2 or 3)
				return true
			elseif v == "exposed" then
				if not near then
					return false, "no sea beast"
				end
				SBS.Expose(near, 6)
				return true
			end
			if v == "pack" then
				-- 0.1.393: the Doldrums pack (4-5 at once) round your ship, without sailing into the Calm Belt
				local own = R.ShipService.GetShipOf(caller)
				if not own then
					return false, "launch your ship first"
				end
				local n = SBS.SpawnPack(own)
				return n > 0, n > 0 and ("pack of " .. n) or "server sea beast cap reached"
			end
			local mv = v:match("^move:(%a+)$")
			if mv then
				if not near then
					return false, "no sea beast"
				end
				SBS.ForceMove(near, mv)
				return true, "move " .. mv
			end
			local ship = R.ShipService.GetShipOf(caller)
			local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			look = look.Magnitude > 0.01 and look.Unit or Vector3.zAxis
			local sea = Vector3.new(root.Position.X, GameConfig.SeaLevel, root.Position.Z)
			if v == "gallery" then
				local side = Vector3.new(-look.Z, 0, look.X)
				for i, id in ipairs(SBC.Order) do
					local at = sea + look * 260 + side * (i - (#SBC.Order + 1) / 2) * 320
					local b = SBS.Spawn(id, at, { display = true, focus = caller })
					if b then
						task.delay(120, function()
							if not b.dead then
								SBS.Dive(b, "silent")
							end
						end)
					end
				end
				return true, "gallery: " .. #SBC.Order .. " beasts for 2 minutes"
			end
			local id, opt = v:match("^(%a+):?(%a*)$")
			if id == "random" or not SBC.Species[id or ""] then
				id = SBS.WeightedSpecies("Doldrums")
			end
			opt = string.lower(opt or "")
			local rare = opt == "shiny" and "Shiny" or opt == "albino" and "Albino" or nil
			local tier = opt == "sea2" and "Sea2" or opt == "sea3" and "Sea3" or "Doldrums"
			local at = (ship and ship.root.Position or sea) + look * (SBC.Encounter.SpawnDist + (ship and ship.radius or 0))
			local b, err = SBS.Spawn(id, Vector3.new(at.X, GameConfig.SeaLevel, at.Z), { ship = ship, focus = caller, rare = rare, tier = tier })
			if not b then
				return false, err
			end
			return true, string.format("%s (%s, %s%s) seed %d", id, tier, b.look.palette, b.look.rare and " RARE" or "", b.seed)
		elseif data.cmd == "vterrain" then -- remake: Veloren-style voxel island test (World/VoxelIsland): "seed[:radius]" | "random" | "clear"
			local old = workspace:FindFirstChild("VoxelTerrainTest")
			if old then
				old:Destroy()
			end
			if tostring(data.value) == "clear" then
				return true
			end
			local c = caller.Character
			local root = c and c:FindFirstChild("HumanoidRootPart")
			if not root then
				return false, "no character"
			end
			local seedS, radS = tostring(data.value or ""):match("^(%d+):?(%d*)$")
			local seed = tonumber(seedS) or math.random(1, 99999)
			local rad = math.clamp(tonumber(radS) or 300, 120, 500)
			-- open sea ahead of you (or around), clear of every island
			local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			look = look.Magnitude > 0.01 and look.Unit or Vector3.zAxis
			local at
			for k = 0, 11 do
				local a = k * math.pi / 6 * (k % 2 == 0 and 1 or -1)
				local dir = CFrame.Angles(0, a, 0):VectorToWorldSpace(look)
				local p = Vector3.new(root.Position.X, GameConfig.SeaLevel, root.Position.Z) + dir * (rad + 180)
				local ok = true
				for _, isl in ipairs(Islands.List) do
					local d = (Vector3.new(isl.x, GameConfig.SeaLevel, isl.z or 0) - p).Magnitude
					if d < rad + (isl.radius or 250) + 120 then
						ok = false
						break
					end
				end
				if ok then
					at = p
					break
				end
			end
			if not at then
				return false, "no open sea near you: sail out first"
			end
			local VI = require(game:GetService("ServerScriptService").Server.World.VoxelIsland)
			local VT = require(Shared.Modules.VoxelTerrain)
			local t0 = os.clock()
			local n = 0
			local _, map, stats = VI.Make({ seed = seed, radius = rad, yield = function()
				n += 1
				if n % 2 == 0 then
					task.wait()
				end
			end }, at, workspace, { name = "VoxelTerrainTest", yield = task.wait })
			pcall(R.AssetService.DressWorld)
			-- land on the shore facing you, a bit inland
			local back = (root.Position - at) * Vector3.new(1, 0, 1)
			back = back.Magnitude > 0.01 and back.Unit or Vector3.xAxis
			for k = 9, 2, -1 do
				local lp = back * rad * k / 10
				local hgt = VT.HeightAt(map, lp.X, lp.Z)
				if hgt and hgt > 4 then
					root.CFrame = CFrame.new(at + lp + Vector3.new(0, hgt + 6, 0), at + Vector3.new(0, hgt + 6, 0))
					break
				end
			end
			return true, string.format("seed %d r %d: %d blocks, %d props, %.1f s", seed, rad, stats.parts, stats.props, os.clock() - t0)
		elseif data.cmd == "storm" then -- remake M6: "storm" / "whirl" at your ship, "clear" = remove the test ones
			local what = tostring(data.value or "storm")
			if what ~= "storm" and what ~= "whirl" and what ~= "clear" then
				return false, "storm | whirl | clear"
			end
			if not R.ShipService.AdminWeather(player, what) then
				return false, "no ship / character"
			end
		elseif data.cmd == "bounty" then -- R4 tests: set your own bounty (2-player Studio test: one posts, one hunts)
			local p = R.DataService.Get(player)
			if p then
				p.bounty = math.clamp(math.floor(tonumber(data.value) or 0), 0, 1e9)
				player:SetAttribute("Bounty", p.bounty)
				R.PlayerService.MarkDirty(player)
			end
		elseif data.cmd == "seaevent" then -- R4: "convoy" | "salvage" starts one near you now, "end" stops it
			local what = tostring(data.value or "")
			if what == "end" then
				R.SeaEventService.End()
			elseif what == "convoy" or what == "salvage" or what == "camp" then
				R.SeaEventService.Begin(what == "convoy" and "Convoy" or what == "camp" and "Camp" or "Salvage")
			else
				return false, "convoy | salvage | camp | end"
			end
		elseif data.cmd == "crew" then -- remake: deckhand count for ship tests (re-summon the ship after)
			local p = R.DataService.Get(player)
			if p then
				p.crew = math.clamp(math.floor(tonumber(data.value) or 0), 0, 40)
				R.PlayerService.MarkDirty(player)
			end
		elseif data.cmd == "joblevel" then
			local p = R.DataService.Get(player)
			p.jobLevel = math.max(p.jobLevel, 10)
			p.skillPoints += 10
			R.PlayerService.Recompute(player)
		elseif data.cmd == "questnext" then
			local p = R.DataService.Get(player)
			p.quest = p.quest or { step = 1, progress = 0 }
			p.quest.step += 1
			p.quest.progress = 0
			R.PlayerService.MarkDirty(player)
			R.QuestService.Push(player, true)
		elseif data.cmd == "wallward" then -- Crimson Wall Ward test: "top" (on the crest) | "face" (mid-air off the face)
			return R.WallWardService.Teleport(player, tostring(data.value))
		elseif data.cmd == "chestreset" then
			local p = R.DataService.Get(player)
			p.chests = {}
			R.PlayerService.MarkDirty(player)
		end
		return true, "ok"
	end
	-- commands that act on the world (or on the caller's own spot): the target box is ignored for them
	local WORLD_CMDS = { gw_start = true, gw_end = true, spawnfruit = true, models = true, hitbox = true, redtide = true,
		navdebug = true, vterrain = true, seaevent = true, seabeast = true }
	-- Dev tab target box: exact Name first, then exact DisplayName (case-insensitive), else a unique partial match
	-- (0.1.129: also GW.FindPlayer, used by CouncilService for seat / title targets)
	local function findPlayer(name)
		name = string.lower(name)
		local exact, partial = nil, {}
		for _, pl in ipairs(Players:GetPlayers()) do
			local n, d = string.lower(pl.Name), string.lower(pl.DisplayName)
			if n == name then
				return pl
			elseif d == name then
				exact = exact or pl
			elseif string.find(n, name, 1, true) or string.find(d, name, 1, true) then
				table.insert(partial, pl)
			end
		end
		if exact then
			return exact
		elseif #partial == 1 then
			return partial[1]
		elseif #partial > 1 then
			return nil, #partial .. " players match '" .. name .. "': type more of the name"
		end
		return nil, "Player not found: " .. name
	end
	GW.FindPlayer = findPlayer
	Net.Handle("Admin", function(player, data)
		if not (RunService:IsStudio() or player.UserId == game.CreatorId) then
			return false, "no permission"
		end
		if type(data) ~= "table" or type(data.cmd) ~= "string" then
			return false, "bad command"
		end
		local target = player
		if data.target ~= nil and not WORLD_CMDS[data.cmd] then
			if type(data.target) ~= "string" or #data.target > 40 then
				return false, "bad target"
			end
			local name = string.gsub(string.gsub(data.target, "^%s*@?", ""), "%s+$", "")
			if name ~= "" then
				local found, err = findPlayer(name)
				if not found then
					return false, err
				end
				if not R.DataService.Get(found) then
					return false, found.Name .. " is still loading"
				end
				target = found
			end
		end
		local ok, msg = runAdmin(target, data, player)
		if target ~= player and ok ~= false then
			-- say who received it (msg "ok" / nil = plain "Done")
			msg = ((msg and msg ~= "ok") and (tostring(msg) .. " ") or "Done ") .. "-> " .. target.DisplayName .. " (@" .. target.Name .. ")"
		end
		return ok, msg
	end, 0.5)

	task.spawn(function()
		while true do
			task.wait(20)
			local t = os.date("!*t")
			if not active then
				for _, s in ipairs(GameConfig.GuildWar.Schedule) do
					if t.wday == s.wday and t.hour == s.hour and t.min >= s.minute and t.min < s.minute + 2 then
						GW.StartWar()
					end
				end
			elseif os.time() >= endsAt then
				GW.EndWar()
			end
		end
	end)
end

return GW
