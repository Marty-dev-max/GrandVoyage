local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")

local place = roblox.deserializePlace(fs.readFile(process.args[1] or "build/GrandVoyage.rbxlx"))
local RS = place:GetService("ReplicatedStorage")
local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] then return cache[key] end
	local env = setmetatable({ script = mod, require = req, game = place,
		Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, Color3 = roblox.Color3, CFrame = roblox.CFrame,
		UDim2 = roblox.UDim2, Enum = roblox.Enum, Instance = roblox.Instance,
		-- Roblox Random (tools/RobloxRandom.luau, same as tools/bake.luau) (0.1.289: Config/Recruits picks Ideals / favourite dishes from the seed)
		Random = require("./RobloxRandom") }, { __index = getfenv() })
	local fn = luau.load(mod.Source, { debugName = mod:GetFullName(), environment = env })
	local r = fn()
	cache[key] = r
	return r
end
local Shared = RS.Shared
local GameConfig = req(Shared.Config.GameConfig)
local Islands = req(Shared.Config.Islands)
local Monsters = req(Shared.Config.Monsters)
local ItemDB = req(Shared.Modules.ItemDB)
local F = req(Shared.Modules.Formulas)
local ShipStats = req(Shared.Modules.ShipStats)
local SeaZones = req(Shared.Modules.SeaZones)
local NPCShips = req(Shared.Config.NPCShips)
local Classes = req(Shared.Config.Classes)

local errors = 0
local function check(cond, msg) if not cond then errors += 1; print("FAIL: " .. msg) end end

-- 1) every drop / card references a real item
for id, m in pairs(Monsters) do
	for _, d in ipairs(m.drops or {}) do check(ItemDB.Get(d[1]) ~= nil, id .. " drop missing " .. d[1]) end
	if not m.isCore then check(ItemDB.Get(m.card) ~= nil, id .. " has no card def " .. tostring(m.card)) end
end
for id, s in pairs(NPCShips.Ships) do
	for _, d in ipairs(s.drops) do check(ItemDB.Get(d[1]) ~= nil, id .. " ship drop missing " .. d[1]) end
end
for _, isl in ipairs(Islands.List) do
	for _, sp in ipairs(isl.spawns) do check(Monsters[sp.monster] ~= nil, "spawn monster missing " .. sp.monster) end
	if isl.boss then -- R5 Origin home islands have no boss
		check(Monsters[isl.boss.id] ~= nil, "boss missing " .. isl.boss.id)
	end
	for _, sp in ipairs(isl.spawns) do
		local d = sp.offset.Magnitude + sp.radius
		check(d <= isl.radius - 5, isl.id .. " spawn zone off island: " .. sp.monster .. " " .. d .. ">" .. isl.radius)
	end
end
for _, id in ipairs(ItemDB.Shop) do check(ItemDB.Get(id) ~= nil, "shop item missing " .. id) end
local Dungeons = req(Shared.Config.Dungeons)
for id, d in pairs(Dungeons) do
	check(Monsters[d.boss] ~= nil, "dungeon boss missing " .. id)
	for _, w in ipairs(d.waves) do for _, g in ipairs(w) do check(Monsters[g[1]] ~= nil, "dungeon mob missing " .. g[1]) end end
end
for cid, c in pairs(Classes.Classes) do
	-- 0.1.57: DualSword / TriSword are sword STYLES (Config/SwordStyles), fought with any Sword item
	local styleTypes = {}
	for _, st in pairs(req(Shared.Config.SwordStyles).Styles) do styleTypes[st.wtype] = st.wtype ~= "Sword" end
	for _, w in ipairs(c.weapons) do check(styleTypes[w] or ItemDB.Get(w .. "_Plain") ~= nil, cid .. " weapon missing " .. w) end
end

-- 2) stat formulas
local profile = { class = "Swordsman", baseLevel = 30, stats = { VIT = 30, END = 20, WIL = 5, WPN = 35, MAR = 0, FRU = 0 },
	inventory = { { uid = "w", id = "Sword_Keen", qty = 1, refine = 7, cards = { "WildBoarCard" } }, { uid = "a", id = "MarineCoat", qty = 1, refine = 4, cards = {} } },
	equipment = { weapon = "w", armor = "a" } }
local d = F.Compute(profile, {})
print(string.format("Swordsman Lv30: HP %d SP %d ATK %d DEF %d HIT %d FLEE %d CRIT %.1f interval %.2f", d.maxHp, d.maxSp, d.atk, d.def, d.hit, d.flee, d.crit, d.attackInterval))
local mob = Monsters.NightCatPirate
local dmg = F.Damage(d.atk, mob.def, 1, 0)
print("  dmg vs NightCatPirate (hp " .. mob.hp .. "): ~" .. dmg .. " => hits to kill " .. math.ceil(mob.hp / dmg))
local mdmg = F.Damage(mob.atk, d.def, 1, 0)
print("  NightCatPirate hits player for ~" .. mdmg .. " (" .. math.floor(d.maxHp / mdmg) .. " hits to die)")
for lv = 1, 70, 10 do
	print(string.format("  Lv%d -> next %d exp", lv, F.BaseExpToNext(lv)))
end

-- 3) ships
local starter = ShipStats.StarterDesign()
local st = ShipStats.Compute(starter, 2, {})
print(string.format("Starter ship: parts %d weight %d hp %d thrust %d cannons %d crewCap %d valid %s", st.partCount, st.weight, st.hp, st.thrust, #st.cannons, st.crewCap, tostring(st.valid)))
print(string.format("  speed lane %.1f edge50%% %.1f calm %.1f  turn %.2f", ShipStats.Speed(st, 1), ShipStats.Speed(st, 0.5), ShipStats.Speed(st, 0), st.turnRate))
check(st.valid, "starter ship invalid")
-- 0.1.111: a brand-new player has crew 0 (no recruits yet): the captain alone must still row the starter
local st0 = ShipStats.Compute(starter, 0, {})
print(string.format("  starter with crew 0: speed lane %.1f", ShipStats.Speed(st0, 1)))
check(ShipStats.Speed(st0, 1) > 0, "starter rowboat cannot move with crew 0")
-- occupancy overlap check (v1 grid designs only: the v2 starter is a free-form hull with items, no grid cells)
local occ = {}
for _, p in ipairs(starter.parts or {}) do
	for _, c in ipairs(ShipStats.Cells(p)) do
		local k = ShipStats.CellKey(c)
		check(not occ[k], "starter overlap at " .. k)
		occ[k] = true
		check(c.X >= 0 and c.Y >= 0 and c.Z >= 0 and c.X < GameConfig.Ship.PlotSize.X and c.Y < GameConfig.Ship.PlotSize.Y and c.Z < GameConfig.Ship.PlotSize.Z, "starter out of plot " .. k)
	end
end
-- big ship
local big = { parts = {} }
for x = 0, 8 do for z = 0, 20 do table.insert(big.parts, { id = "OakBlock", x = x, y = 0, z = z, r = 0 }) end end
table.insert(big.parts, { id = "Helm", x = 4, y = 1, z = 2 })
for i = 1, 3 do table.insert(big.parts, { id = "LargeMast", x = 4, y = 1, z = i * 5 }) end
for i = 1, 8 do table.insert(big.parts, { id = "HeavyCannon", x = 0, y = 1, z = i * 2, r = 1 }) end
for i = 1, 3 do table.insert(big.parts, { id = "CrewCabin", x = 1, y = 1, z = 2 + i * 5 }) end
local bs = ShipStats.Compute(big, 14, {})
print(string.format("Big galleon: weight %d hp %d speed lane %.1f calm %.1f cannons %d manned %d turn %.2f", bs.weight, bs.hp, ShipStats.Speed(bs, 1), ShipStats.Speed(bs, 0), #bs.cannons, bs.cannonsManned, bs.turnRate))

-- 4) sea zones
for _, z in ipairs({ 0, 400, 560, 620, 700, 2000 }) do
	local zone, wind = SeaZones.Get(roblox.Vector3.new(2500, 0, z))
	print(string.format("  z=%d -> %s wind %.2f", z, zone, wind))
end
print("  x=12700 ->", SeaZones.Get(roblox.Vector3.new(12700, 0, 0)))
-- 5) 0.1.102 boss weapon signature skills join the Arts set after the 4 sword moves (skill 2 locked until Unlock kills)
do
	local SkillSets = req(Shared.Modules.SkillSets)
	local WS = req(Shared.Config.WeaponSkills)
	local p = { class = "Swordsman", skills = {}, inventory = { { uid = "w1", id = "Blade_Hushclaw" } }, equipment = { weapon = "w1" }, settings = {} }
	local set = SkillSets.Skills(p, 1)
	-- 0.1.394 (owner): a skill you have not unlocked is hidden (was a dim slot)
	-- (the 4 unlearned class skills are hidden too: only the ready Silent Steps is listed)
	local ok = #set == 1 and set[1].skill.id == "W_SilentSteps" and set[1].ready
	p.weaponKills = { Blade_Hushclaw = WS.Unlock }
	local after = SkillSets.Skills(p, 1)
	ok = ok and #after == 2 and after[2].ready == true
	for _, sk in ipairs(WS.List) do
		ok = ok and Classes.SkillById[sk.id] == sk
	end
	print("  signature skills in Arts set:", ok)
	if not ok then
		errors += 1
	end
end
-- 6) U1 Legends (Config/Legends asserts its own shape when required): rewards point at real things, the hidden spots lie
-- on their island, and the story state machine (LegendService.Apply / Choose / Rewind / Leads) runs offline
do
	local Legends = req(Shared.Config.Legends)
	local Titles = req(Shared.Config.Titles)
	for id, sc in pairs(Legends.Scenarios) do
		for eid, e in pairs(sc.endings) do
			check(e.title == nil or Titles.ById[e.title] ~= nil, "Legends " .. id .. "." .. eid .. ": unknown title " .. tostring(e.title))
			for _, it in ipairs(e.items or {}) do
				check(ItemDB.Get(it[1]) ~= nil, "Legends " .. id .. "." .. eid .. ": unknown item " .. tostring(it[1]))
			end
		end
	end
	for spotId, sp in pairs(Legends.Spots) do
		local pos = Legends.SpotPos(spotId)
		local isl = Islands.ById[sp.island]
		local d = (pos - roblox.Vector2.new(isl.x, isl.z or 0)).Magnitude
		check(d < isl.radius, "Legends spot " .. spotId .. " is off its island (" .. math.floor(d) .. " > " .. isl.radius .. ")")
	end
	-- the service is server code: give it a stand-in Net / DayClock so only the pure state machine is exercised
	local SSS = place:GetService("ServerScriptService")
	local svc = SSS:FindFirstChild("LegendService", true)
	local ok, LS = pcall(function()
		local stub = { Handle = function() end, Push = function() end }
		local env = setmetatable({ script = svc, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
			require = function(m)
				if m.Name == "Net" then return stub end
				if m.Name == "DayClock" then return { IsNight = function() return false end } end
				return req(m)
			end }, { __index = getfenv() })
		return luau.load(svc.Source, { debugName = "LegendService", environment = env })()
	end)
	check(ok, "LegendService does not load offline: " .. tostring(LS))
	if ok then
		local s = { counters = {}, active = {}, done = {}, flags = {}, paid = {} }
		local spots = { "Daybreak:Lighthouse", "Daybreak:NorthWoods", "Daybreak:SouthWoods" }
		for _, sp in ipairs(spots) do
			LS.Apply(s, "Arrive", sp, nil, false)
		end
		check(s.active.RowanCompass == nil, "RowanCompass unlocked before the 4th corner")
		local out = LS.Apply(s, "Arrive", "Daybreak:FarFields", nil, false)
		check(out[1] and out[1][1] == "unlock" and out[1][2] == "RowanCompass", "RowanCompass did not unlock on the 4th corner")
		LS.Apply(s, "Talk", "Guide", { island = "ConchBay" }, false)
		check(s.active.RowanCompass ~= nil, "talking to another island's guide finished RowanCompass")
		out = LS.Apply(s, "Talk", "Guide", { island = "Daybreak" }, false)
		check(s.done.RowanCompass == "done" and out[1] and out[1][1] == "ending", "telling Rowan did not end RowanCompass")
		local leads = LS.Leads(s)
		local want = 0 -- every story still hidden with a starting spot (U8 added more islands)
		for _, id in ipairs(Legends.Order) do
			if Legends.Scenarios[id].at and not s.done[id] and not s.active[id] then
				want += 1
			end
		end
		check(#leads == want, "compass leads: expected one per hidden story with a spot (" .. want .. "), got " .. #leads)
		-- a story with a choice: BanditOut (spare 5 bandits), choose, rewind, choose the other way
		for _ = 1, 5 do
			LS.Apply(s, "Spare", "MountainBandit", nil, false)
		end
		check(s.active.BanditOut ~= nil, "BanditOut did not unlock after 5 spares")
		check(LS.Choose(s, "BanditOut", "harbor") == "harbor" and s.done.BanditOut == "harbor", "BanditOut choice failed")
		check(LS.Rewind(s, "BanditOut") == "harbor" and s.active.BanditOut and s.paid["BanditOut:harbor"], "Legend Rewind did not reopen BanditOut")
		check(LS.Choose(s, "BanditOut", "train") == "train", "BanditOut second choice failed")
		check(LS.Rewind(s, "RowanCompass") == nil, "a story without a choice must not rewind")
		local hint = LS.NextHint(s, "Daybreak")
		check(type(hint) == "string", "no rumor for Daybreak's hidden stories")
		-- U3: only Red Tide veterans count for RedTide; three grudges + a choice end SeaRemembers
		for _ = 1, 6 do
			LS.Apply(s, "Veteran", "WildBoar", { tide = false }, false)
		end
		check(s.active.RedTide == nil, "a plain Veteran counted for the Red Tide")
		for _ = 1, 5 do
			LS.Apply(s, "Veteran", "WildBoar", { tide = true }, false)
		end
		check(s.active.RedTide ~= nil, "RedTide did not unlock after 5 tide Veterans")
		for _ = 1, 15 do
			LS.Apply(s, "Veteran", "JungleTiger", { tide = true }, false)
		end
		check(s.done.RedTide == "done", "RedTide did not end after 15 more")
		for _ = 1, 3 do
			LS.Apply(s, "Grudge", "JungleTiger", nil, false)
		end
		check(s.active.SeaRemembers and s.active.SeaRemembers.step == 2, "SeaRemembers did not reach its choice after 3 grudges")
		check(LS.Choose(s, "SeaRemembers", "peace") == "peace", "SeaRemembers choice failed")
		-- U5: only merchant saves count for MerchantSaved (beasts in the fields do not); 2 unlock it, the 3rd ends it
		for _ = 1, 3 do
			LS.Apply(s, "Defend", "FarmRaid", nil, false)
		end
		check(s.active.MerchantSaved == nil and s.done.MerchantSaved == nil, "FarmRaid counted for MerchantSaved")
		LS.Apply(s, "Defend", "Convoy", nil, false)
		LS.Apply(s, "Defend", "ShopRaid", nil, false)
		check(s.active.MerchantSaved ~= nil, "MerchantSaved did not unlock after 2 merchant saves")
		LS.Apply(s, "Defend", "DockRaid", nil, false)
		check(s.done.MerchantSaved == "done", "MerchantSaved did not end on the 3rd save")
		-- Veteran loot table: accessories x DropMult x AccessoryMult, the rest x DropMult, never above 1
		local VC = req(Shared.Config.Veterans)
		local vsvc = SSS:FindFirstChild("VeteranService", true)
		local okV, VS = pcall(function()
			local env = setmetatable({ script = vsvc, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
				require = function(m)
					if m.Name == "Net" then return { Push = function() end, PushAll = function() end, FX = function() end } end
					return req(m)
				end }, { __index = getfenv() })
			return luau.load(vsvc.Source, { debugName = "VeteranService", environment = env })()
		end)
		check(okV, "VeteranService does not load offline: " .. tostring(VS))
		if okV then
			local def = { id = "T", drops = { { "CompassCharm", 0.01 }, { "TigerPelt", 0.4 }, { "SteelOre", 0.9 } }, beli = { 10, 20 } }
			local d2 = VS.DropDef(def)
			check(math.abs(d2.drops[1][2] - 0.01 * VC.DropMult * VC.AccessoryMult) < 1e-9, "Veteran accessory chance")
			check(math.abs(d2.drops[2][2] - 0.4 * VC.DropMult) < 1e-9 and d2.drops[3][2] == 1, "Veteran drop chances")
			check(d2.beli[2] == 20 * VC.BeliMult and def.drops[2][2] == 0.4, "Veteran beli / original table untouched")
		end
		print("  legends state machine:", errors == 0)
	end
end
-- 7) U4 Island Affinity: the secret stock is real wearables; story + a legend = Trusted, story alone stops below 100,
-- Friendly price, Townsfolk Hostile wins, daily delivery cap, backfill of old saves (AffinityService offline)
do
	local Aff = req(Shared.Config.Affinity)
	for _, isl in ipairs(Islands.List) do
		for _, id in ipairs(Aff.SecretList(isl.id)) do
			local def = ItemDB.Get(id)
			if Aff.SecretGems[id] then -- U5: a key item sold for Gems (the Echo Conch)
				check(def ~= nil and def.key, "Affinity gem stock " .. id .. " is not a key item")
				continue
			end
			check(def ~= nil and (def.slot == "accessory" or def.slot == "headgear" or def.slot == "armor"), "Affinity secret stock " .. isl.id .. ": " .. id .. " is not a wearable item")
		end
	end
	for id in pairs(Aff.Secret) do
		check(Islands.ById[id] ~= nil, "Affinity.Secret: unknown island " .. id)
	end
	local SSS = place:GetService("ServerScriptService")
	local asvc = SSS:FindFirstChild("AffinityService", true)
	local ok, AS = pcall(function()
		local env = setmetatable({ script = asvc, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
			require = function(m)
				if m.Name == "Net" then return { Handle = function() end, Push = function() end } end
				return req(m)
			end }, { __index = getfenv() })
		return luau.load(asvc.Source, { debugName = "AffinityService", environment = env })()
	end)
	check(ok, "AffinityService does not load offline: " .. tostring(AS))
	if ok then
		local town = 0
		local function newPlayer(p)
			local attrs = {}
			local pl = { p = p }
			function pl:GetAttribute(k) return attrs[k] end
			function pl:SetAttribute(k, v) attrs[k] = v end
			return pl
		end
		AS.Init({
			PlayerService = { Profile = function(pl) return pl.p end, MarkDirty = function() end, Notify = function() end, Root = function() return nil end },
			RepService = { Score = function() return town end },
		})
		local Quests = req(Shared.Config.Quests)
		local Legends = req(Shared.Config.Legends)
		local p = { unlocked = { Daybreak = true, ConchBay = true } }
		local pl = newPlayer(p)
		for _, s in ipairs(Quests.Main) do
			if s.island == "Daybreak" then
				AS.OnQuestStep(pl, s)
			end
		end
		check(AS.Marked(p, "Daybreak", "story"), "Daybreak story mark missing after its last step")
		check(AS.Tier(p, "Daybreak") == 1 and AS.Score(p, "Daybreak") < 100, "Daybreak story alone should be Friendly, got " .. AS.Score(p, "Daybreak"))
		check(AS.PriceMult(pl, "Daybreak") == Aff.PriceMult[1], "Friendly price")
		check(AS.HomeIsland({ home = "Daybreak", affinity = p.affinity, affinityMarks = p.affinityMarks }) == nil, "home port before Trusted")
		AS.OnLegend(pl, "TigerOath")
		check(AS.Score(p, "Daybreak") == 100 and AS.Tier(p, "Daybreak") == 2, "story + a legend should be Trusted")
		AS.OnLegend(pl, "RedTide") -- a sea-wide story counts for no island
		p.home = "Daybreak"
		check(AS.HomeIsland(p) == "Daybreak", "Trusted home port")
		-- ConchBay: every story step + mini boss + boss, no legend -> capped below Trusted
		for _, s in ipairs(Quests.Main) do
			if s.island == "ConchBay" then
				AS.OnQuestStep(pl, s)
			end
		end
		for mon, isl in pairs(AS.MINI) do
			if isl == "ConchBay" then AS.Event(pl, "Kill", mon) end
		end
		for mon, isl in pairs(AS.BOSS) do
			if isl == "ConchBay" then AS.Event(pl, "Kill", mon) end
		end
		AS.Add(pl, "ConchBay", 500, "test")
		check(AS.Score(p, "ConchBay") == Aff.TrustedCap and AS.Tier(p, "ConchBay") == 1, "no legend: capped at TrustedCap")
		-- deliveries: only DeliverPerDay count
		local before = AS.Score(p, "Daybreak")
		AS.Add(pl, "Daybreak", -60)
		local mid = AS.Score(p, "Daybreak")
		for _ = 1, Aff.Gain.DeliverPerDay + 3 do
			AS.OnDeliver(pl, "Daybreak")
		end
		check(AS.Score(p, "Daybreak") == math.min(100, mid + Aff.Gain.Deliver * Aff.Gain.DeliverPerDay), "delivery daily cap (" .. before .. " -> " .. mid .. " -> " .. AS.Score(p, "Daybreak") .. ")")
		town = -40
		check(AS.Tier(p, "Daybreak") == -1 and AS.HomeIsland(p) == nil, "Townsfolk Hostile must win over the island")
		town = 0
		-- an old save past the Daybreak story gets it credited once
		local old = { quest = { step = 20, progress = 0 }, legend = { done = { BoarParry = "done" } }, unlocked = { Daybreak = true } }
		local opl = newPlayer(old)
		AS.Backfill(opl)
		local s1 = AS.Score(old, "Daybreak")
		AS.Backfill(opl)
		check(s1 == 100 and AS.Score(old, "Daybreak") == 100 and old.affinityV == 1, "backfill of an old save (" .. s1 .. ")")
		local st = AS.State(p)
		check(#st.list == 2 and st.list[1].id == "Daybreak" and (st.list[1].tier >= 2) == (st.list[1].secret ~= nil) and st.hidden == #Islands.List - 2, "AffinityState rows")
		print("  island affinity:", errors == 0, "Daybreak", AS.Score(p, "Daybreak"), "ConchBay", AS.Score(p, "ConchBay"))
	end
end
-- 8) O1 Trials of the Wild Current (QuestService offline): nothing counts before the board opens, each trial pays
-- once, distinct bosses, hard hunts only, E05 needs every open trial + its level
do
	local Quests = req(Shared.Config.Quests)
	for _, t in ipairs(Quests.Trials) do
		for _, it in ipairs(t.reward.items or {}) do
			check(ItemDB.Get(it[1]) ~= nil, "Trial " .. t.id .. ": unknown item " .. it[1])
		end
		for _, id in ipairs(t.targets or {}) do
			check(Monsters[id] ~= nil and Monsters[id].isBoss, "Trial " .. t.id .. ": " .. id .. " is not a boss")
		end
	end
	local SSS = place:GetService("ServerScriptService")
	local qsvc = SSS:FindFirstChild("QuestService", true)
	local pushed = {}
	local ok, QS = pcall(function()
		local stub = { Handle = function() end, AfterHandle = function() end, Push = function(_, kind, d) table.insert(pushed, { kind, d }) end }
		local env = setmetatable({ script = qsvc, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
			task = { defer = function() end, delay = function() end, spawn = function() end, wait = function() end },
			require = function(m)
				if m.Name == "Net" then return stub end
				return req(m)
			end }, { __index = getfenv() })
		return luau.load(qsvc.Source, { debugName = "QuestService", environment = env })()
	end)
	check(ok, "QuestService does not load offline: " .. tostring(QS))
	if ok then
		local exp = 0
		local p = { quest = { step = 5, progress = 0, v = 3 }, baseLevel = 69, legend = { done = {} }, unlocked = {} }
		local pl = { Parent = true }
		QS.Init({
			PlayerService = { Profile = function() return p end, MarkDirty = function() end, GiveExp = function(_, e) exp += e end, AddBeli = function() return true end },
			InventoryService = { AddItem = function() end, Count = function() return 1 end },
			PearlService = { Earn = function() end },
			AffinityService = { OnQuestStep = function() end, Event = function() end },
		})
		QS.TrialEvent(pl, "Kill", "ArmadaAdmiral")
		check(p.trials == nil or next(p.trials.b or {}) == nil, "a boss counted before the board opened")
		local E05 = Quests.ById.E05
		p.quest.step = E05.index
		QS.TrialEvent(pl, "Kill", "ArmadaAdmiral")
		QS.TrialEvent(pl, "Kill", "ArmadaAdmiral")
		check(not p.trials.done.IronTide, "the same boss twice passed Iron Tide")
		QS.TrialEvent(pl, "Kill", "SawtoothOverlord")
		check(p.trials.done.IronTide and exp == Quests.TrialById.IronTide.reward.exp, "Iron Tide did not pay once (" .. exp .. ")")
		QS.TrialEvent(pl, "Kill", "MistCommodore")
		for _ = 1, 5 do
			QS.TrialEvent(pl, "Hunt", "WildBoar", { level = 6 })
		end
		check(not p.trials.done.HuntersMark, "easy hunts counted for Hunter's Mark")
		for _ = 1, 5 do
			QS.TrialEvent(pl, "Hunt", "MistSoldier", { level = 60 })
			QS.TrialEvent(pl, "SeaEvent")
		end
		check(p.trials.done.HuntersMark and p.trials.done.SeaLordsToll and p.trials.done.StormBreaker, "hunts / sea events / storm breaker")
		for i = 1, 8 do
			p.legend.done["L" .. i] = "done"
		end
		QS.Check(pl)
		check(p.trials.done.LegendsOfTheSea ~= nil, "Legends of the Sea did not pay from Check")
		check(not p.trials.done.OriginsCall, "Origin's Call passed before chapter 3")
		-- O6 (0.1.298): chapter 3 of your Origin = the trial Origin's Call
		p.origin = p.origin or "Castaway"
		p.chapters = { done = { ["Ch3_" .. p.origin] = "done" } }
		QS.Check(pl)
		check(p.trials.done.OriginsCall ~= nil, "Origin's Call did not pay after chapter 3")
		check(p.quest.step == E05.index and p.quest.progress == E05.goal.count, "E05 should wait for Lv." .. E05.goal.level)
		local before = exp
		p.baseLevel = 70
		QS.Check(pl)
		check(p.quest.step == E05.index + 1, "E05 did not complete with every trial + Lv.70")
		QS.TrialEvent(pl, "Kill", "MistCommodore")
		check(exp - before < 100000, "a passed trial paid twice")
		local last
		for _, e in ipairs(pushed) do
			if e[1] == "Quest" then last = e[2] end
		end
		check(last and last.trials and #last.trials == #Quests.Trials, "Quest push carries the trials board")
		print("  trials board:", errors == 0, "EXP paid", exp)

		-- 0.1.430 (owner): Set Sail + the Bay Serpent left the chain (save v5), the serpent is an event quest, and the
		-- Echo Conch comes once when Daybreak's story is done (also to saves already past it)
		local e0 = errors
		local T13 = Quests.ById.T13
		check(Quests.ById.T11 == nil and Quests.ById.T12 == nil, "T11 / T12 still in the chain")
		check(T13.index == Quests.ById.T10S.index + 1 and Quests.TutorialEnd == Quests.ById.T10S.index, "T13 should follow T10S, TutorialEnd = T10S")
		check(Quests.SaveVersion >= 5, "quest SaveVersion should be 5 or later")
		local function mig(step, v)
			return QS.QuestOf({ quest = { step = step, progress = 3, v = v } }).step
		end
		check(mig(12, 4) == 12, "v4 step 12 (Ship) moved")
		check(mig(13, 4) == T13.index and mig(14, 4) == T13.index, "v4 Set Sail / Serpent should land on T13")
		check(mig(15, 4) == T13.index, "v4 T13 (15) should be 13")
		check(mig(16, 4) == Quests.ById.C01.index, "v4 C01 (16) should move down two")
		check(mig(13, 5) == 13, "a v5 save moved again")
		check(QS.QuestOf({ quest = { step = 14, progress = 2, v = 4 } }).progress == 0, "T13 landing keeps old progress")
		-- old (v1) save on the old T13 = old index 12 before v2 -> +1 +1 +1 = 15 -> v5 13
		check(mig(12, nil) == T13.index, "v1 save on Next Port should land on T13")
		-- the Echo Conch: once, at T13 or past it, not in the prologue / before T13
		local bag = {}
		local dialogs = 0
		local cp = { quest = { step = T13.index - 1, progress = 0, v = 5 }, unlocked = {} }
		QS.Init({
			PlayerService = { Profile = function() return cp end, MarkDirty = function() end, GiveExp = function() end, AddBeli = function() return true end, Notify = function() end },
			InventoryService = { AddItem = function(_, id, n) bag[id] = (bag[id] or 0) + n end, Count = function(_, id) return bag[id] or 0 end },
			PearlService = { Earn = function() end },
			AffinityService = { OnQuestStep = function() end, Event = function() end },
		})
		check(not QS.GiveConch(pl, cp, true) and not bag.EchoConch, "conch given before Daybreak was done")
		cp.quest.step = T13.index
		cp.quest.pro = { origin = "MarineCadet", i = 1, v = Quests.ProVersion }
		check(not QS.GiveConch(pl, cp, true), "conch given in the prologue")
		cp.quest.pro = nil
		check(QS.GiveConch(pl, cp, true) and bag.EchoConch == 1 and bag.SeaCompass == 1 and cp.conchGift, "conch not given at T13")
		check(not QS.GiveConch(pl, cp, true) and bag.EchoConch == 1, "conch given twice")
		local old = { quest = { step = 30, progress = 0, v = 5 }, unlocked = {} }
		bag.EchoConch = nil
		check(QS.GiveConch(pl, old, false) and bag.EchoConch == 1, "a save past Daybreak did not get the conch")
		-- the Bay Serpent event quest: shown in place of the step, won = reward, gone = nothing, then the step is back
		table.clear(pushed)
		check(QS.StartEvent(pl, "BaySerpent", 0) and QS.EventOf(pl) == "BaySerpent", "event quest did not start")
		local evPush = pushed[#pushed] and pushed[#pushed][2]
		check(evPush and evPush.id == Quests.Events.BaySerpent.id and evPush.event, "event quest not pushed in place of the step")
		check(Quests.ById[Quests.Events.BaySerpent.id] ~= nil, "event step missing from Quests.ById (client tracker)")
		local stepBefore = old.quest.step
		check(QS.EndEvent(pl, "BaySerpent", false) and QS.EventOf(pl) == nil, "event quest did not end (gone)")
		check(old.quest.step == stepBefore, "ending the event moved the chain")
		local back = pushed[#pushed] and pushed[#pushed][2]
		check(back and back.id ~= Quests.Events.BaySerpent.id, "the chain step did not come back after the event")
		check(not QS.EndEvent(pl, "BaySerpent", true), "an ended event ended twice")
		print("  quest v5 + conch + event:", errors == e0)

		-- 0.1.477 (Brief B G1): 5 island boss steps, Sealed Orders, Sea Chart Piece, v6 migration by step id
		local e6 = errors
		local V5 = Quests.MainIdsV5
		check(Quests.SaveVersion >= 6, "quest SaveVersion should be 6 or later")
		local bossAfter = { C06B = "C06", M05B = "M05", H04B = "H04", B04B = "B04", K04B = "K04" }
		local bossOf = { C06B = "AxeCaptain", M05B = "CaptainConfetti", H04B = "SilentClaw", B04B = "ArmadaAdmiral", K04B = "SawtoothOverlord" }
		for id, after in pairs(bossAfter) do
			local s = Quests.ById[id]
			check(s and s.index == Quests.ById[after].index + 1, id .. " should come right after " .. after)
			check(s and s.goal.kind == "Kill" and s.goal.target == bossOf[id] and s.goal.count == 1, id .. " should be a boss kill")
			check(s and s.at and s.at.boss == s.island and Islands.ById[s.island].boss.id == bossOf[id], id .. " quest mark should point at its island's boss")
			local got = false
			for _, it in ipairs(s and s.reward.items or {}) do
				got = got or (it[1] == "SeaChartPiece" and it[2] == 1)
			end
			check(got, id .. " should pay a Sea Chart Piece")
			check(Monsters[bossOf[id]] ~= nil, id .. " boss monster missing")
			local nx = Quests.Main[s.index + 1]
			check(nx and nx.id == Quests.SealedShow[id] and nx.goal.kind == "Reach", id .. " Sealed Order should open the next Reach step")
			check(nx and nx.dialog[1] == "(" .. Quests.SealedOrders[id] .. ")" and nx.dialog[2] == Quests.SealedReact[id], id .. " Sealed Order lines not prepended")
			check(not string.find(string.lower(Quests.SealedOrders[id]), "crown"), id .. " seal must never be a crown")
		end
		check(#Quests.SealedOrderList == 6 and #Quests.SealedPieces == 5, "6 Sealed Orders, 5 boss chart pieces")
		local piece = ItemDB.Get("SeaChartPiece")
		check(piece and piece.key and piece.stack and (piece.price or 0) == 0, "SeaChartPiece should be a stackable key item")
		local IM = req(Shared.Modules.ItemModels)
		check(IM.RECIPE.SeaChartPiece ~= nil, "SeaChartPiece has no ItemModels recipe")
		-- every v5 step (and v5 finished) lands on the same id, keeps progress, and owes one piece per boss step passed
		for step = 1, #V5 + 1 do
			local q = QS.QuestOf({ quest = { step = step, progress = 2, v = 5 } })
			local want = V5[step] and Quests.ById[V5[step]].index or Quests.ById.E06.index -- (v7: finished -> the finale)
			check(q.step == want and q.v == Quests.SaveVersion, "v5 step " .. step .. " moved to " .. tostring(q.step) .. ", want " .. want)
			check(q.progress == (V5[step] and 2 or 0), "v5 step " .. step .. " progress")
			local owed = 0
			for id in pairs(bossAfter) do
				if Quests.ById[id].index < want then
					owed += 1
				end
			end
			check((q.chartBack or 0) == owed, "v5 step " .. step .. " chartBack " .. tostring(q.chartBack) .. ", want " .. owed)
		end
		check(QS.QuestOf({ quest = { step = Quests.ById.C06B.index, progress = 0, v = Quests.SaveVersion } }).chartBack == nil, "a v6 save got a backfill")
		-- the backfill pays pieces once
		local done5 = { quest = { step = #V5 + 1, progress = 0, v = 5 }, unlocked = {} }
		QS.QuestOf(done5)
		local bag6 = {}
		QS.Init({
			PlayerService = { Profile = function() return done5 end, MarkDirty = function() end, GiveExp = function() end, AddBeli = function() return true end, Notify = function() end },
			InventoryService = { AddItem = function(_, id, n) bag6[id] = (bag6[id] or 0) + n end, Count = function(_, id) return bag6[id] or 0 end },
			PearlService = { Earn = function() end },
			AffinityService = { OnQuestStep = function() end, Event = function() end },
		})
		check(QS.PayChartBack(pl, done5) and bag6.SeaChartPiece == 5 and done5.quest.chartBack == nil, "finished v5 save should get 5 pieces")
		check(not QS.PayChartBack(pl, done5) and bag6.SeaChartPiece == 5, "chart backfill paid twice")
		print("  quest v6 boss steps + sealed orders + migration:", errors == e6)

		-- 0.1.478 (Brief B G2): the finale E06-E09 after E05, mentors by Origin, v7 migration, the finale reward
		local e7 = errors
		local V6 = Quests.MainIdsV6
		check(Quests.SaveVersion >= 7, "quest SaveVersion should be 7 or later")
		check(#V6 == #V5 + 5, "MainIdsV6 = v5 + the 5 boss steps")
		local fin = { "E05", "E06", "E07", "E08", "E09" }
		for i = 2, #fin do
			check(Quests.ById[fin[i]] and Quests.ById[fin[i]].index == Quests.ById[fin[i - 1]].index + 1, fin[i] .. " should follow " .. fin[i - 1])
		end
		check(Quests.ById.E09.index == #Quests.Main, "E09 should end the chain")
		check(Quests.ById.E07.goal.target == "MistSoldier" and Quests.ById.E07.goal.count == 8, "E07 = 8 Mist Soldiers")
		check(Quests.ById.E08.goal.target == "MistCommodore" and Quests.ById.E08.at.boss == "Epilogue", "E08 = the Commodore at his spot")
		check(Quests.ById.E09.goal.kind == "Talk" and Quests.ById.E09.goal.target == "Mentor" and Quests.ById.E09.at.npc == "Mentor", "E09 = talk to the mentor")
		for _, o in ipairs({ "Castaway", "MarineCadet", "BountyHunter", "Outlaw", "RelicSeeker" }) do
			local m = Quests.Mentors[o]
			check(m and m.name and m.held and m.freed, "mentor missing for " .. o)
			local d6 = Quests.DialogFor(Quests.ById.E06, o)
			check(d6 and #d6 == 2 and d6[2] == m.held, "E06 dialog for " .. o)
			local d9 = Quests.DialogFor(Quests.ById.E09, o)
			check(d9 and #d9 == 4 and string.find(d9[3], m.freed, 1, true) ~= nil, "E09 dialog for " .. o)
			check(req(Shared.Config.Cutscenes).Get("Finale_" .. o) ~= nil, "finale cutscene missing for " .. o)
		end
		check(Quests.MentorOf(nil).name == Quests.Mentors.Castaway.name and Quests.MentorOf("Nope").name == "Rowan", "mentor fallback should be Rowan")
		for _, s in ipairs(fin) do
			for _, l in ipairs(Quests.ById[s].dialog) do
				local low = string.lower(l)
				for _, bad in ipairs({ "kill", "execut", "blood", "hang", "navy" }) do
					check(not string.find(low, bad, 1, true), s .. " dialog says " .. bad)
				end
			end
		end
		check(ItemDB.Get("FirstSeaChart") and ItemDB.Get("FirstSeaChart").key, "FirstSeaChart should be a key item")
		check(IM.RECIPE.FirstSeaChart ~= nil, "FirstSeaChart has no ItemModels recipe")
		local TitlesCfg = req(Shared.Config.Titles)
		check(TitlesCfg.ById.BreakerOfSeals and TitlesCfg.ById.BreakerOfSeals.category == "Special", "title Breaker of Seals missing")
		-- v7: every v6 step keeps its id; a finished v6 chain lands on E06 with oldEnd
		for step = 1, #V6 + 1 do
			local q = QS.QuestOf({ quest = { step = step, progress = 4, v = 6 } })
			local want = V6[step] and Quests.ById[V6[step]].index or Quests.ById.E06.index
			check(q.step == want and q.v == Quests.SaveVersion, "v6 step " .. step .. " moved to " .. tostring(q.step) .. ", want " .. want)
			check(q.progress == (V6[step] and 4 or 0), "v6 step " .. step .. " progress")
			check((q.oldEnd == true) == (V6[step] == nil), "v6 step " .. step .. " oldEnd")
		end
		-- the finale reward: 6 pieces -> the First Sea Chart, the title, once
		local fp = { quest = { step = Quests.ById.E09.index, progress = 0, v = Quests.SaveVersion }, unlocked = {} }
		local bag7, titles7 = { SeaChartPiece = 5 }, {}
		QS.Init({
			PlayerService = { Profile = function() return fp end, MarkDirty = function() end, GiveExp = function() end, AddBeli = function() return true end, Notify = function() end },
			InventoryService = { AddItem = function(_, id, n) bag7[id] = (bag7[id] or 0) + n end, Count = function(_, id) return bag7[id] or 0 end,
				RemoveItem = function(_, id, n) if (bag7[id] or 0) < n then return false end bag7[id] -= n return true end },
			PearlService = { Earn = function() end },
			AffinityService = { OnQuestStep = function() end, Event = function() end },
			TitleService = { Grant = function(_, id) titles7[id] = true end },
		})
		QS.Event(pl, "Talk", "Mentor")
		check(fp.quest.step == #Quests.Main + 1, "E09 did not complete on Talk Mentor")
		check((bag7.SeaChartPiece or 0) == 0 and bag7.FirstSeaChart == 1, "6 pieces should become the First Sea Chart")
		check(titles7.BreakerOfSeals, "E09 should grant Breaker of Seals")
		check(typeof(QS.FinaleSpot()) == "Vector3", "FinaleSpot")
		print("  quest v7 finale + mentors + migration:", errors == e7)
	end
end
-- 9) U5 island events + Echo Conch: config items exist, raiders come from the island's own grounds, a saved
-- shopkeeper remembers you (IslandEventService offline)
do
	local IEC = req(Shared.Config.IslandEvents)
	local ECC = req(Shared.Config.EchoConch)
	for _, kind in ipairs(IEC.Order) do
		local k = IEC.Kinds[kind]
		check(k ~= nil and k.role and k.at and k.pick and k.line, "IslandEvents kind " .. kind .. " incomplete")
		for _, it in ipairs(k and k.gift or {}) do
			check(ItemDB.Get(it[1]) ~= nil, "IslandEvents " .. kind .. ": unknown gift " .. it[1])
		end
	end
	-- 0.1.430: the conch's SHOP = the General Store stock; Townsfolk Hated = the Black Market, pricier
	for _, id in ipairs(ItemDB.Shop) do
		local def = ItemDB.Get(id)
		check(def ~= nil and (def.price or 0) > 0, "EchoConch / General Store stock: " .. id .. " missing or has no price")
	end
	check(ECC.LineOf(0) == "General" and ECC.LineOf(-1) == "General" and ECC.LineOf(-2) == "BlackMarket", "EchoConch LineOf tiers")
	check(ECC.BlackExtra(false) > ECC.ExtraPrice and ECC.BlackExtra(true) == ECC.HavenExtra, "Black Market by conch should cost more than the General Store line")
	check(ItemDB.Get("EchoConch") ~= nil, "no EchoConch item")
	-- 0.1.465 (owner): the Black Market (stall, conch fallback, Haven line) sells to every Pirates standing, Hated too
	do
		local FSx = req(Shared.Config.FactionShops)
		for _, id in ipairs(FSx.Stock("BlackMarket", ItemDB.Shop)) do
			local def = ItemDB.Get(id)
			for tier = -2, 2 do
				check(def ~= nil and FSx.Unit("BlackMarket", def, tier) ~= nil, "Black Market refuses " .. id .. " at Pirates tier " .. tier)
			end
		end
	end
	local SSS = place:GetService("ServerScriptService")
	local isvc = SSS:FindFirstChild("IslandEventService", true)
	local ok, IE = pcall(function()
		local env = setmetatable({ script = isvc, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
			require = function(m)
				if m.Name == "Net" then return { Handle = function() end, Push = function() end } end
				return req(m)
			end }, { __index = getfenv() })
		return luau.load(isvc.Source, { debugName = "IslandEventService", environment = env })()
	end)
	check(ok, "IslandEventService does not load offline: " .. tostring(IE))
	if ok then
		local db = Islands.ById.Daybreak
		local hum, beast = IE.RaidersOf(db, "humanoid"), IE.RaidersOf(db, "beast")
		check(#hum > 0 and #beast > 0, "Daybreak raiders: " .. #hum .. " humanoid, " .. #beast .. " beast")
		for _, def in ipairs(hum) do
			check(not def.isBoss, "a boss raids the shop: " .. def.id)
		end
		local p = { saved = { ["Daybreak:Shop"] = 1 } }
		check(IE.MemoryMult(p, "Daybreak", "Shop") == IEC.MemoryDiscount and IE.MemoryMult(p, "ConchBay", "Shop") == 1 and IE.MemoryMult({}, "Daybreak", "Shop") == 1, "MemoryMult")
		print("  island events:", errors == 0, "Daybreak raiders", hum[1] and hum[1].id, beast[1] and beast[1].id)
	end
end
-- 10) U6 living monsters (MobLife offline): config items + squad models exist, the commander is tougher and
-- whistles its own kind, a squad wears the enemy's look with the camp's numbers and no loot
do
	local ML = req(Shared.Config.MobLife)
	local Fac = req(Shared.Config.Factions)
	for _, id in ipairs(ML.Escalate.Accessories) do
		local def = ItemDB.Get(id)
		check(def ~= nil and def.slot == "accessory", "MobLife commander accessory " .. id .. " is not an accessory")
	end
	for f, sq in pairs(ML.Skirmish.Squads) do
		check(Monsters[sq.model] ~= nil and Fac.Of[sq.model] == f, "MobLife squad " .. f .. ": " .. sq.model .. " missing or of another faction")
	end
	local SSS = place:GetService("ServerScriptService")
	local lsvc = SSS:FindFirstChild("MobLife", true)
	local ok, Life = pcall(function()
		local env = setmetatable({ script = lsvc, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
			require = function(m)
				if m.Name == "Net" then return { Handle = function() end, Push = function() end, FX = function() end } end
				if m.Name == "MobNav" then return {} end
				return req(m)
			end }, { __index = getfenv() })
		return luau.load(lsvc.Source, { debugName = "MobLife", environment = env })()
	end)
	check(ok, "MobLife does not load offline: " .. tostring(Life))
	if ok then
		local base = Monsters.MountainBandit
		local c = Life.CommanderDef(base)
		check(c.hp == base.hp * ML.Escalate.HpMult and c.level == base.level + ML.Escalate.LevelAdd and c.mini == "summon" and c.summon == base.id, "CommanderDef numbers")
		check(c.name == "Mountain Bandit Commander" and Life.CommanderDef(Monsters.WildBoar).name == "Alpha Wild Boar", "CommanderDef names")
		check(#c.drops == #base.drops + 1 and #base.drops == #Monsters.MountainBandit.drops and base.mini == nil, "CommanderDef must not touch the base def")
		local acc = c.drops[#c.drops][1]
		check(ItemDB.Get(acc) and (ItemDB.Get(acc).reqLevel or 1) <= c.level + 5, "commander accessory too high: " .. tostring(acc))
		local sq = Life.SquadDef(base, "Marine")
		check(sq and sq.id == "MarineElite" and sq.level == base.level and sq.hp == base.hp and #sq.drops == 0 and sq.card == nil and not sq.aggro, "SquadDef")
		check(Monsters.MarineElite.level ~= base.level and #Monsters.MarineElite.drops > 0, "SquadDef must not touch the template")
		print("  living monsters:", errors == 0, c.name, "drop", acc)
	end
end
-- 11) O9 sail emblems: every default + template is 32 x 32 of palette characters, an old 16 x 16 string still reads
-- (2x), SetCrewFlag's check refuses bad strings, Rects cover exactly the painted pixels
do
	local SA = req(Shared.Config.SailArt)
	check(SA.Size == 32 and SA.Len == 1024, "SailArt.Size is 32")
	local all = { Pirate = SA.Pirate, Marine = SA.Marine }
	for _, t in ipairs(SA.Templates) do
		all["template " .. t.id] = t.art
	end
	for id, d in pairs(SA.Island) do -- 0.1.126 island flagpoles (World/FlagDress)
		all["island " .. id] = d.art
		check(typeof(d.cloth) == "Color3" and type(d.name) == "string", "SailArt.Island " .. id .. " needs name + cloth")
	end
	for id, art in pairs(all) do
		check(SA.ValidNew(art) and not SA.IsBlank(art), "SailArt " .. id .. " is not a valid 32x32 emblem")
		local area = 0
		for _, r in ipairs(SA.Rects(art)) do
			area += r[3] * r[4]
		end
		local painted = 0
		for x = 0, 31 do
			for y = 0, 31 do
				painted += SA.Index(art, x, y) > 0 and 1 or 0
			end
		end
		check(area == painted, "SailArt.Rects " .. id .. " covers " .. area .. " of " .. painted .. " pixels")
	end
	local old = string.rep("0", 16) .. "1" .. string.rep("0", 14) .. "2" .. string.rep("3", 256 - 32)
	check(SA.Valid(old) and not SA.ValidNew(old), "old 16x16 string: Valid but not saveable")
	local up = SA.Norm(old)
	check(up and #up == 1024, "old 16x16 string scales to 1024")
	check(up and SA.Index(up, 0, 2) == 1 and SA.Index(up, 1, 3) == 1 and SA.Index(up, 2, 2) == 0 and SA.Index(up, 30, 3) == 2 and SA.Index(up, 31, 2) == 2, "2x upscale puts pixels in place")
	check(SA.Index(old, 1, 3) == 1 and SA.Index(old, 31, 2) == 2, "SailArt.Index reads 16x16 strings on the 32 grid")
	check(not SA.ValidNew(string.rep("g", 1024)) and not SA.ValidNew(string.rep("0", 1023)) and not SA.ValidNew(nil) and not SA.ValidNew(string.rep("A", 1024)), "ValidNew refuses bad strings")
	check(SA.IsBlank(SA.Blank) and SA.Norm(SA.Blank) == SA.Blank, "blank flag")
	-- 0.1.132 NPC pirate gangs: every gang island is on the route, its mark exists with a ship word + a hex sail
	local NS = req(Shared.Config.NPCShips)
	local onRoute = {}
	for _, isl in ipairs(Islands.Route) do
		onRoute[isl.id] = true
	end
	for islId, g in pairs(NS.Gangs) do
		local d = SA.Island[g]
		check(onRoute[islId] == true, "NPCShips.Gangs: " .. islId .. " is not a route island")
		check(d ~= nil and type(d.ship) == "string" and type(d.sail) == "string" and #d.sail == 6 and not d.sail:find("[^0-9A-Fa-f]"), "NPCShips.Gangs " .. islId .. ": SailArt.Island " .. tostring(g) .. " needs ship + sail hex")
	end
	check(type(NS.FreeChance) == "number" and NS.FreeChance >= 0 and NS.FreeChance < 1, "NPCShips.FreeChance in [0, 1)")
	-- 0.1.192: NPC-vs-NPC damage scale; crew walk limits (no warping: climb / drop / cut-off distances)
	check(type(NS.NpcVsNpc) == "number" and NS.NpcVsNpc > 0 and NS.NpcVsNpc <= 1, "NPCShips.NpcVsNpc in (0, 1]")
	local CR = GameConfig.Crew
	check(CR.Leash == nil and CR.Climb > 0 and CR.Climb < 8 and CR.DropMax > CR.Climb, "Crew.Climb / DropMax (Leash is gone)")
	check(CR.Lost > CR.FightRadius and CR.FarAway > CR.Lost and CR.LostStuck > 0, "Crew.Lost < FarAway, LostStuck > 0")
	print("  sail art:", errors == 0, #SA.Templates .. " templates")
end
-- 12) U7 living NPCs (NpcTalkService offline): offer items + costs exist, the `when` checks fire on the right state
-- only, chest tiers of the Informant exist, rumor lines take the right number of fields
do
	local NTC = req(Shared.Config.NpcTalk)
	local Chests = req(Shared.Config.Chests)
	local seen = {}
	for _, o in ipairs(NTC.Offers) do
		check(not seen[o.id], "NpcTalk offer id twice: " .. o.id)
		seen[o.id] = true
		check(type(o.roles) == "table" and #o.roles > 0 and #o.lines > 0, "NpcTalk offer " .. o.id .. " needs roles + lines")
		check(o.item == nil or ItemDB.Get(o.item) ~= nil, "NpcTalk offer item missing: " .. tostring(o.item))
		for k in pairs(o.cost or {}) do
			check(k == "beli" or ItemDB.Get(k) ~= nil, "NpcTalk offer cost item missing: " .. k)
		end
		check((o.item or o.cost or o.shipPatch) == nil or o.button ~= nil, "NpcTalk offer " .. o.id .. " sells something without a button")
	end
	check(Chests.Tiers[NTC.Informant.ChartTier] and Chests.Tiers[NTC.Informant.MapTier], "Informant chest tiers")
	check(ItemDB.Get("TreasureMap") ~= nil, "TreasureMap item")
	for kind, n in pairs({ Boss = 3, Veteran = 3, First = 2 }) do
		for _, line in ipairs(NTC.Rumor.Lines[kind]) do
			local _, c = string.gsub(line, "%%s", "")
			check(c == n, "rumor line " .. kind .. " wants " .. n .. " fields: " .. line)
		end
	end
	local SSS = place:GetService("ServerScriptService")
	local svc = SSS:FindFirstChild("NpcTalkService", true)
	local ok, NT = pcall(function()
		local env = setmetatable({ script = svc, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
			require = function(m)
				if m.Name == "Net" then return { Handle = function() end, Push = function() end, FX = function() end } end
				return req(m)
			end }, { __index = getfenv() })
		return luau.load(svc.Source, { debugName = "NpcTalkService", environment = env })()
	end)
	check(ok, "NpcTalkService does not load offline: " .. tostring(NT))
	if ok then
		local O = NT.OfferById
		local calm = { hp = 0.9, rarity = 2, bounty = 0, level = 30, healItems = 4, once = {} }
		for id, o in pairs(O) do
			check(not NT.Check(o, calm), "offer " .. id .. " fires on a calm, healthy player")
		end
		check(NT.Check(O.Patch, { hp = 0.2 }) and not NT.Check(O.Patch, { hp = nil }), "Patch at low HP (not when dead / no hum)")
		check(NT.Check(O.MasterTouch, { rarity = 4 }) and not NT.Check(O.MasterTouch, { rarity = 3 }), "MasterTouch at Epic+")
		check(NT.Check(O.Wanted, { bounty = 9000 }), "Wanted at a high bounty")
		check(NT.Check(O.Hull, { ship = 0.3 }) and not NT.Check(O.Hull, { ship = nil }), "Hull only with a ship nearby")
		check(NT.Check(O.Freebie, { level = 3, healItems = 0, once = {} }) and not NT.Check(O.Freebie, { level = 3, healItems = 0, once = { Freebie = true } }), "Freebie only once")
		print("  living NPCs:", errors == 0, #NTC.Offers, "offers")
	end
end
-- 13) O8 coast batteries: every fort's island exists, its owner is a real faction with an enemy, gun types + bases are
-- known, the guns sit near the shore; the island-local -> world transform matches Islands' own turned offsets;
-- the hostility table (Friendly+/same side never fires, Neutral tracks, Unfriendly warns, Hostile fires)
do
	local CBC = req(Shared.Config.CoastBatteries)
	local Fac = req(Shared.Config.Factions)
	local nGuns = 0
	for _, f in ipairs(CBC.Forts) do
		local isl = Islands.ById[f.island]
		check(isl ~= nil, "CoastBatteries: island " .. tostring(f.island) .. " does not exist")
		check(Fac.Info[f.owner] ~= nil and Fac.Enemy[f.owner] ~= nil and f.owner ~= "Town", "CoastBatteries " .. tostring(f.island) .. ": owner " .. tostring(f.owner) .. " is not Marine / Pirate")
		local T = CBC.Types[f.type]
		check(T ~= nil and T.hp > 0 and T.damage > 0 and T.shells >= 1 and T.reload > 0 and T.range > CBC.CloseZone, "CoastBatteries " .. tostring(f.island) .. ": bad type " .. tostring(f.type))
		check(#f.guns > 0, "CoastBatteries " .. tostring(f.island) .. " has no guns")
		for i, g in ipairs(f.guns) do
			nGuns += 1
			check(g.base == "wall" or g.base == "bastion" or g.base == "wreck" or g.base == "cliff", "CoastBatteries " .. f.island .. " gun " .. i .. ": base " .. tostring(g.base))
			if isl and isl.raw then
				local d = math.sqrt(g.x * g.x + g.z * g.z)
				check(d > isl.raw.radius * 0.8 and d < isl.raw.radius * 1.25, "CoastBatteries " .. f.island .. " gun " .. i .. " is not by the shore (" .. math.floor(d) .. ")")
			end
		end
		if isl and isl.localOffsets and isl.localOffsets.spawns[1] then
			local raw = isl.raw.spawns[1].offset
			local wx, wz = CBC.WorldXZ(isl, raw.X, raw.Y, Islands.Scale)
			local want = isl.spawns[1].offset
			check(math.abs(wx - isl.x - want.X) < 0.01 and math.abs(wz - (isl.z or 0) - want.Y) < 0.01, "CoastBatteries.WorldXZ disagrees with Islands' turned offsets on " .. f.island)
		end
	end
	local L = CBC.Level
	check(L({ owner = "Marine", tier = 1, score = 30 }) == 0, "Friendly standing: no fire")
	check(L({ owner = "Marine", tier = -2, score = -90, shipFaction = "Marine" }) == 0, "same side: never fires")
	check(L({ owner = "Marine", tier = 0, score = 0 }) == 1, "Neutral: tracks only")
	check(L({ owner = "Marine", tier = 0, score = -15 }) == 2, "low Neutral = Unfriendly: warning shot")
	check(L({ owner = "Marine", tier = -1, score = -40 }) == 3 and L({ owner = "Marine", tier = -2, score = -80 }) == 3, "Hostile / Hated: fire")
	check(L({ owner = "Pirate", tier = 0, score = 0, shipFaction = "Marine", enemy = "Pirate" }) == 1, "enemy flag only counts for the fort's enemy")
	check(L({ owner = "Pirate", tier = 0, score = 0, shipFaction = "Marine", enemy = "Marine" }) == 2, "Neutral ship under the enemy flag is warned")
	check(L({ owner = "Pirate", tier = 1, score = 30, shipFaction = "Marine", enemy = "Marine" }) == 0, "Friendly+ never fires, flag or not")
	check(L({ owner = "Pirate", tier = 0, score = 0, grudge = 4 }) == 3 and L({ owner = "Pirate", tier = 0, score = 0, grudge = 3 }) == 1, "O7 grudge step 4 = fire")
	check(L({ owner = "Pirate", tier = 1, score = 30, raised = 3 }) == 3, "attacking a battery makes it fire back")
	check(L({ owner = "Pirate", tier = -2, score = -90, test = 1 }) == 1, "Dev tab override wins")
	print("  coast batteries:", errors == 0, #CBC.Forts .. " forts, " .. nGuns .. " guns")
end
-- 0.1.178 Firing Drill (Config/FiringRange): the island exists, kinds have points, scoring / streak / rank / reward
do
	local FR = req(Shared.Config.FiringRange)
	local Isl = req(Shared.Config.Islands)
	local before = errors
	check(Isl.ById[FR.Island] ~= nil, "FiringRange: island " .. tostring(FR.Island))
	check(#FR.Lanes == 4 and FR.NearZ > FR.FarZ and FR.Seconds > 10 and FR.ShotGap > 0.2, "FiringRange: lanes / zone / timing")
	for _, id in ipairs(FR.KindOrder) do
		check(FR.Kinds[id] ~= nil and FR.Kinds[id].weight > 0, "FiringRange kind " .. id)
	end
	local p, st = FR.Points("Bull", "Ring5", 0)
	check(p == 50 and st == 1, "bullseye centre 50, streak 1")
	p, st = FR.Points("Pirate", "Head", 10)
	check(p == 120 and st == 11, "pirate head at x2 = 120")
	p, st = FR.Points("Pirate", "Head", 25)
	check(p == 120, "streak bonus caps at StreakMax")
	p, st = FR.Points("Navy", "Body", 6)
	check(p < 0 and st == 0, "Navy cut-out: penalty, streak reset")
	p, st = FR.Points("Bull", "Post", 3)
	check(p == 0 and st == 3, "unknown part scores nothing")
	check(FR.RankOf(0) == "D" and FR.RankOf(1000) == "S" and FR.RankOf(5000) == "SS", "ranks")
	check(FR.PickKind(0) == FR.KindOrder[1] and FR.PickKind(0.9999) == FR.KindOrder[#FR.KindOrder], "kind roll ends")
	local a, b = FR.PaceAt(0), FR.PaceAt(1)
	check(a.gap > b.gap and a.life > b.life and a.max <= b.max and b.max <= #FR.Lanes, "pace gets harder, never more targets than lanes")
	local r = FR.RewardFor(10, 0, false)
	check(r.beli == 0 and r.xp == 0, "too low a score pays nothing")
	r = FR.RewardFor(99999, 0, false)
	check(r.beli == FR.Reward.BeliCap and r.xp == FR.Reward.XpCap, "rewards capped")
	local late = FR.RewardFor(900, FR.Reward.FullRuns, false)
	check(late.late and late.beli < FR.RewardFor(900, 0, false).beli, "late drills pay less")
	check(FR.RewardFor(900, 0, true).beli == FR.RewardFor(900, 0, false).beli + FR.Reward.BestBonus, "new best bonus")
	print("  firing range:", errors == before)
end
-- 0.1.185 musket (owner reference: navy flintlock): one HeldRifle model for the rifle monsters + the drill, Rifle_* clips
do
	local Acc = req(Shared.Config.Accessories)
	local Clips = req(Shared.Config.AnimClips)
	local ML = req(Shared.Config.MonsterLooks)
	local before = errors
	check(Acc.HeldRifle ~= nil and #Acc.HeldRifle >= 10, "HeldRifle: detailed flintlock blocks")
	local fwd = 0
	for _, b in ipairs(Acc.HeldRifle) do
		check(b[1] == "RightHand", "HeldRifle blocks sit on the right hand")
		fwd = math.min(fwd, b[3].Z - b[2].Z / 2)
	end
	check(fwd < -3, "HeldRifle barrel reaches past 3 studs ahead of the hand")
	for _, n in ipairs({ "Rifle_Ready", "Rifle_Shoot", "Rifle_Aim", "Rifle_Fire" }) do
		check(Clips[n] and Clips[n].keys and #Clips[n].keys >= 2, "clip " .. n)
	end
	check(Clips.Rifle_Shoot.strike and Clips.Rifle_Fire.strike, "rifle clips have a strike")
	local n = 0
	for id, look in pairs(ML.ById) do
		if look.held == "HeldRifle" then
			n += 1
			check(look.attack == "Rifle_Shoot" and look.hold == "Rifle_Ready", id .. " uses the rifle clips")
		end
	end
	check(n >= 3, "rifle monsters found")
	print("  musket:", errors == before, n .. " rifle looks")
end
-- 0.1.129 council (Config/Council, docs/Plan-Council.md): seats unique with titles, the grant whitelist holds only
-- real Special titles and none of the restricted ones (Developer, the ruler, the Elder seats, the two big roles)
do
	local Council = req(Shared.Config.Council)
	local Titles = req(Shared.Config.Titles)
	local before = errors
	check(#Council.Seats == 5, "council has 5 seats")
	local seen = {}
	for _, s in ipairs(Council.Seats) do
		check(type(s.id) == "string" and not seen[s.id], "council seat id unique: " .. tostring(s.id))
		seen[s.id] = true
		local t = Titles.ById[Council.SeatTitleId(s.id)]
		check(t ~= nil and t.tier == Council.Tier and t.hidden == true, "seat title " .. s.id .. " exists, " .. Council.Tier .. ", hidden")
		check(typeof(s.color) == "Color3", "seat color " .. s.id)
	end
	local sov = Titles.ById[Council.SovereignTitleId]
	check(sov ~= nil and sov.name == Council.Sovereign.title and sov.hidden == true, "Sovereign title from config, hidden")
	local banned = { Developer = true, FourTempests = true, SevenPrivateers = true, [Council.SovereignTitleId] = true }
	for _, id in ipairs(Council.Forbidden) do
		banned[id] = true
	end
	for _, s in ipairs(Council.Seats) do
		banned[Council.SeatTitleId(s.id)] = true
	end
	for _, id in ipairs(Council.GrantTitles) do
		local t = Titles.ById[id]
		check(t ~= nil and t.category == "Special" and t.need.granted == true, "council grant title " .. id .. " is a granted Special title")
		check(not banned[id], "council grant whitelist holds restricted title " .. id)
		check(string.sub(id, 1, 6) ~= "Elder_", "council grant whitelist holds a seat title " .. id)
	end
	local evSeen = {}
	for _, e in ipairs(Council.Events) do
		check(not evSeen[e.id], "council event id unique: " .. e.id)
		evSeen[e.id] = true
	end
	check(Council.Announce.cooldown >= 300 and Council.EventCooldown >= 1800, "council cooldowns at least 5 / 30 min")
	-- IP rule: none of the franchise's terms in any council name
	local names = { Council.Sovereign.title, Council.CouncilName, Council.Sovereign.arrive }
	for _, s in ipairs(Council.Seats) do
		table.insert(names, s.name)
	end
	for _, n in ipairs(names) do
		local low = string.lower(n)
		for _, bad in ipairs({ "imu", "gorosei", "five elders", "empty throne", "hollow throne", "celestial dragon", "mary geoise", "mariejois" }) do
			check(not string.find(low, bad, 1, true), "council name '" .. n .. "' uses a franchise term (" .. bad .. ")")
		end
	end
	-- the Crimson Wall Ward (Shared/Modules/WallWard): which spots it strikes
	local Ward = req(Shared.Modules.WallWard)
	local G = req(Shared.Modules.WorldShape)
	local V3 = roblox.Vector3.new
	check(not Ward.Check(V3(0, 120, 0)), "ward: open sea 1 (Daybreak) is free")
	check(not Ward.Check(V3(G.West + 10, 20, 0)), "ward: the rocks at the wall's foot are free")
	local hit, dir = Ward.Check(V3(G.West + 10, 300, 0))
	check(hit and dir and dir.X > 0.9, "ward: climbing the wall face is struck, pushed east")
	check((Ward.Check(V3(G.West - 40, 2060, 0))), "ward: standing on the wall's crest is struck")
	check(not Ward.Check(V3(G.West + 400, 300, 0)), "ward: flying high well off the wall is free")
	local mid = G.Peak + G.MouthDir * (G.MountR * 0.6)
	check(not Ward.Check(V3(mid.X, 900, mid.Y)), "ward: the Backflow Peak canal is always free")
	local side = G.Peak + roblox.Vector2.new(-G.MouthDir.Y, G.MouthDir.X) * (G.MountR - 20)
	check((Ward.Check(V3(side.X, 900, side.Y))), "ward: the mountain face beside the canal is struck")
	local W = Council.WallWard
	check(W.damagePct > 0 and W.damagePct < 1 and W.knock > 0 and W.charge > 0 and W.cooldown >= W.charge, "ward tuning sane")
	print("  council:", errors == before, #Council.Seats .. " seats, " .. #Council.GrantTitles .. " grantable titles, wall ward")
end
-- 14) O7 outsider welcome (WelcomeService offline): looks exist with the right faction, outsider rule, gang numbers
-- follow the player's level, the grudge fades one level per game day
do
	local WC = req(Shared.Config.Welcome)
	local Fac = req(Shared.Config.Factions)
	local Origins = req(Shared.Config.Origins)
	for id, c in pairs(WC.Islands) do
		check(Islands.ById[id] ~= nil, "Welcome island missing: " .. id)
		for _, role in ipairs({ "member", "gunner", "leader" }) do
			local look = c[role].look
			check(Monsters[look] ~= nil and Monsters[look].style.shape == "humanoid", "Welcome " .. id .. " " .. role .. " look " .. look)
			check(Fac.Of[look] == c.faction, "Welcome " .. id .. " " .. role .. " look " .. look .. " is not " .. c.faction)
		end
		check(table.find(Origins.Order, c.origin) ~= nil, "Welcome " .. id .. " origin " .. c.origin)
	end
	for lv = 0, WC.Max do
		check(WC.Gangs[lv] ~= nil, "Welcome gang for grudge " .. lv)
	end
	local SSS = place:GetService("ServerScriptService")
	local svc = SSS:FindFirstChild("WelcomeService", true)
	local ok, WS = pcall(function()
		local env = setmetatable({ script = svc, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
			require = function(m)
				if m.Name == "Net" then return { Handle = function() end, Push = function() end, FX = function() end } end
				return req(m)
			end }, { __index = getfenv() })
		return luau.load(svc.Source, { debugName = "WelcomeService", environment = env })()
	end)
	check(ok, "WelcomeService does not load offline: " .. tostring(WS))
	if ok then
		check(WS.IsOutsider({ origin = "Castaway" }, 0, "ShackleReef") and not WS.IsOutsider({ origin = "Outlaw" }, 0, "ShackleReef"), "Rumhold outsider = not Outlaw")
		check(not WS.IsOutsider({ origin = "Castaway" }, 1, "ShackleReef") and WS.IsOutsider({ origin = "Outlaw" }, -1, "BastionRock"), "Friendly = local; Outlaw at Bastion = outsider")
		check(not WS.IsOutsider({ origin = "MarineCadet" }, -2, "BastionRock") and not WS.IsOutsider({ origin = "Castaway" }, 0, "Daybreak"), "Cadet at Bastion / other islands")
		local s1, s30 = WS.StatsFor(1), WS.StatsFor(30)
		check(s1 and s30 and s30.level > s1.level and s30.level <= 30, "StatsFor follows the level")
		local d = WS.GangDef("DockRat", "Dock Tough", 30, "member")
		local l = WS.GangDef("WharfKing", "Dock Boss", 30, "leader")
		check(d and d.level == s30.level and d.id == "DockRat" and d.card == nil and d.name == "Dock Tough", "GangDef member")
		check(l and l.hp > d.hp and l.style.scale > Monsters.WharfKing.style.scale and Monsters.WharfKing.mini ~= nil and l.mini == nil, "GangDef leader (template untouched)")
		local day = req(Shared.Config.GameConfig).DayNight.CycleMinutes * 60 * WC.DecayDays
		check(WS.LevelOf({ lv = 3, at = 1000 }, 1000 + day * 0.5) == 3 and WS.LevelOf({ lv = 3, at = 1000 }, 1000 + day * 2.1) == 1 and WS.LevelOf({ lv = 2, at = 0 }, day * 9) == 0 and WS.LevelOf(nil) == 0, "grudge fades per game day")
		check(WS.RansomPrice(2, 10) > WS.RansomPrice(1, 10), "ransom grows with the grudge")
		print("  outsider welcome:", errors == 0, "Lv30 gang stats from", s30.id)
	end
end
-- 0.1.136 PvP ON / OFF (GameConfig.PvPOpen, Services/PvPService): no NPC safe bubbles, a few hub plazas only
do
	local P = GameConfig.PvPOpen
	local B = req(Shared.Config.Bounties)
	check(P.SafeRadius == nil, "PvPOpen.SafeRadius is gone (no safe bubble around every NPC)")
	check(type(P.Default) == "boolean", "PvPOpen.Default must be a boolean")
	check(P.Default == true, "0.1.434 (owner): every character starts with PvP ON")
	check(type(P.SaveVersion) == "number" and P.SaveVersion >= 2, "PvPOpen.SaveVersion >= 2 (old saves drop their old OFF once)")
	check(P.OffOnDefeat == true, "0.1.434 (owner): a player beaten by another player gets PvP OFF")
	check(type(B.PosterMin) == "number" and B.PosterMin >= 1 and B.PosterMin <= B.MinBounty, "0.1.434: Bounties.PosterMin in 1..MinBounty (every player with a price on their head gets a poster)")
	local BG = GameConfig.BoardGuide
	check(type(BG) == "table" and BG.ZoomRange > 0 and BG.Fly > 0 and BG.Hold > 0 and BG.Back > 0, "0.1.435: GameConfig.BoardGuide (pin + camera glance at the Bounty Board)")
	check(type(P.OffDelay) == "number" and P.OffDelay > 0 and P.OffDelay <= 60, "PvPOpen.OffDelay 1..60 s")
	check(type(P.RespawnProtect) == "number" and P.RespawnProtect >= 0 and P.RespawnProtect <= 30, "PvPOpen.RespawnProtect 0..30 s")
	check(type(P.ForceOutlaw) == "number" and P.ForceOutlaw > 0, "PvPOpen.ForceOutlaw > 0")
	check(type(P.ForceBounty) == "number" and P.ForceBounty <= B.MinBounty, "PvPOpen.ForceBounty <= Bounties.MinBounty (a WANTED target must be huntable)")
	check(type(P.SafeZones) == "table" and #P.SafeZones <= 4, "PvPOpen.SafeZones: at most a few hub plazas")
	for i, z in ipairs(P.SafeZones or {}) do
		local isl = Islands.ById[z.island]
		check(isl ~= nil, "PvPOpen.SafeZones[" .. i .. "] names a missing island " .. tostring(z.island))
		check(isl == nil or (not isl.origin and type(z.radius) == "number" and z.radius > 0 and z.radius * (GameConfig.WorldScale or 1) < isl.radius * 0.5), "PvPOpen.SafeZones[" .. i .. "] must be a small plaza on a route island")
	end
	-- the PvP key: bound, and no other default hotkey takes it (Controllers/Hotkeys, read as text: it needs the client)
	local sps = place:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
	local hkMod = sps and sps:FindFirstChild("Hotkeys", true)
	check(hkMod ~= nil, "Controllers/Hotkeys not found in the place")
	if hkMod then
		local seen, pvpKey = {}, nil
		for id, key in string.gmatch(hkMod.Source, '{%s*"(%w+)",%s*"[^"]*",%s*"(%w+)"%s*}') do
			check(seen[key] == nil, "hotkey " .. key .. " is the default of both " .. tostring(seen[key]) .. " and " .. id)
			seen[key] = id
			if id == "PvP" then
				pvpKey = key
			end
		end
		check(pvpKey ~= nil, "Hotkeys has no PvP action")
	end
	print("  pvp toggle:", errors == 0, #(P.SafeZones or {}) .. " safe plazas")
end
-- Sea Beasts v2 (docs/Plan-SeaBeasts.md): every species has generated pieces, a monster def + Mythic card, valid
-- palettes, a kit made of real moves (each with a counter), and BeastLook rolls the same look from the same seed
do
	local SB = req(Shared.Config.SeaBeasts)
	local Vox = req(Shared.Config.SeaBeastVox)
	local Look = req(Shared.Modules.BeastLook)
	local Chain = req(Shared.Modules.SerpentChain)
	local Cards = req(Shared.Config.Cards)
	check(#SB.Order >= 2, "sea beasts: fewer than 2 species")
	for _, id in ipairs(SB.PaletteOrder) do
		local p = SB.Palettes[id]
		for _, key in ipairs({ "base", "belly", "pat", "accent" }) do
			check(type(p[key]) == "string" and string.match(p[key], "^#%x%x%x%x%x%x$") ~= nil, "sea beast palette " .. id .. "." .. key .. " not #rrggbb")
		end
	end
	for _, r in ipairs(SB.Rare) do
		check(SB.Palettes[r.id] ~= nil and SB.Palettes[r.id].weight == 0, "rare look " .. r.id .. " needs a weight-0 palette")
	end
	for _, id in ipairs(SB.Order) do
		local sp = SB.Species[id]
		local m = Monsters[sp.monster]
		check(m ~= nil and m.isBoss and m.seaBeast and m.static, "sea beast " .. id .. " needs a static boss monster def " .. sp.monster)
		check(m == nil or (m.hp >= 4 * (Monsters.BaySerpent and Monsters.BaySerpent.hp or 0)), "sea beast " .. id .. " must be much tougher than the Bay Serpent")
		check(Cards == nil or ItemDB.Get(m and m.card or "") ~= nil, "sea beast " .. id .. " has no card")
		for _, piece in ipairs({ "Head", "Seg", "Tail" }) do
			check(Vox[id] and Vox[id][piece] and #Vox[id][piece].size == 3, "SeaBeastVox missing " .. id .. "." .. piece)
		end
		local marks = Vox[id] and Vox[id].Head.marks or {}
		for _, mk in ipairs({ "Neck", "JawHinge", "Mouth", "EyeL", "EyeR" }) do
			check(marks[mk] ~= nil, "SeaBeastVox " .. id .. " head has no " .. mk .. " marker")
		end
		check(not sp.lure or marks.Lure ~= nil, id .. " has a lure but no Lure marker")
		check(#sp.kit == #SB.Phases, id .. " needs one kit per phase")
		local moves = {}
		for ph, list in ipairs(sp.kit) do
			check(#list >= 3, id .. " phase " .. ph .. " kit too small")
			for _, mv in ipairs(list) do
				check(SB.Moves[mv] ~= nil, id .. " kit move " .. mv .. " is not in SeaBeasts.Moves")
				check(SB.Counter[mv] ~= nil, id .. " kit move " .. mv .. " has no counter text")
				moves[mv] = true
			end
		end
		local count = 0
		for _ in pairs(moves) do
			count += 1
		end
		check(count >= 3 and count <= 6, id .. " should have 3-6 signature moves, has " .. count)
		check(#SB.Roster(sp.tiers[1]) > 0, id .. " tier roster empty")
		-- far bigger than the Bay Serpent: the reared head and the body length
		local headH = Vox[id] and Vox[id].Head.size[2] * sp.voxel or 0
		local len = Chain.Length({ segments = sp.body.segments, spacing = sp.body.spacing, shrink = sp.body.shrink, radius = sp.body.radius, tailLength = sp.body.tailLength })
		check(headH >= 25 and len >= 180, string.format("%s too small (head %.0f, length %.0f)", id, headH, len))
		-- the same seed = the same beast; different seeds vary
		local a, b = Look.Roll(id, 12345), Look.Roll(id, 12345)
		check(a.palette == b.palette and a.pattern == b.pattern and a.teeth == b.teeth and a.pupil == b.pupil and a.size == b.size, id .. " look roll not deterministic")
		local seen = {}
		for s = 1, 200 do
			local l = Look.Roll(id, s * 7919)
			seen[l.palette] = true
			check(SB.Palettes[l.palette] ~= nil, id .. " rolled an unknown palette " .. tostring(l.palette))
			check(math.abs(l.size - 1) <= SB.SizeJitter + 1e-6, id .. " size jitter out of range")
		end
		local nPal = 0
		for _ in pairs(seen) do
			nPal += 1
		end
		check(nPal >= 6, id .. " looks barely vary (" .. nPal .. " palettes in 200 rolls)")
		print(string.format("  sea beast %s: HP %d, head %.0f studs, body %.0f studs, %d moves, %d palettes seen", id, m and m.hp or 0, headH, len, count, nPal))
	end
	check(SB.PhaseAt(1) == 1 and SB.PhaseAt(0.59) == 2 and SB.PhaseAt(0.29) == 3, "sea beast phases at 60% / 30%")
	check(Look.Keep("Pat_Spots__2", { pattern = "Spots" }) and not Look.Keep("Pat_Bands", { pattern = "Spots" }), "BeastLook.Keep pattern variants")
	check(Look.Keep("Jaw_Teeth_Fang__1", { teeth = "Fang" }) and not Look.Keep("Jaw_Teeth_Peg", { teeth = "Fang" }), "BeastLook.Keep teeth variants")
	check(Look.ZoneOf("Jaw_BellyDk__3") == "BellyDk" and Look.IsJaw("Jaw_Base") and not Look.IsJaw("Base__1"), "BeastLook.ZoneOf / IsJaw")
	-- uploaded Seg / Tail parts carry Blender's ".001" / ".002" suffix
	check(Look.ZoneOf("Base.001") == "Base" and Look.ZoneOf("BellyDk__2.002") == "BellyDk" and Look.Keep("Pat_Bands.002", { pattern = "Bands" }) and not Look.Keep("Pat_Spots.001", { pattern = "Bands" }), "BeastLook drops Blender .00n suffixes")
	-- 0.1.370 (owner): packs of 4-5 in the Doldrums, no-leash chase, the first-sail Bay Serpent
	local E = SB.Encounter
	check(E.Pack and E.Pack[1] == 4 and E.Pack[2] == 5 and E.MaxServer >= E.Pack[2] and E.MoveGap > 0, "sea beast pack 4-5 (MaxServer room, MoveGap)")
	check(E.FollowOut == nil, "sea beasts no longer give up when their ship leaves the Doldrums")
	local C = SB.Chase
	check(C and C.MaxDist >= 600 and C.MaxDist <= 1024 and C.LandGrace > 0 and C.CatchUp >= 1, "SeaBeasts.Chase sane (MaxDist 600..1024)")
	local F = SB.FirstSail
	check(F and req(Shared.Config.Islands).ById[F.Island] ~= nil and req(Shared.Config.Monsters)[F.Monster] ~= nil and F.Delay == 3 and F.MaxLive >= 1, "SeaBeasts.FirstSail island / monster / 3 s delay")
	-- 0.1.396 (owner): the first-sail serpent is gentler than the island one (only that spawn)
	local T, base = F.Tune, req(Shared.Config.Monsters)[F.Monster]
	check(T and T.hp < base.hp and T.atk < base.atk and T.attackSpeed > base.attackSpeed and T.exp < base.exp
		and T.shipDmg > 0 and T.shipDmg < 1 and T.telegraph > 1, "SeaBeasts.FirstSail.Tune gentler than Monsters.BaySerpent")
	for _, dr in ipairs(T.drops or {}) do
		check(ItemDB.Get(dr[1]) ~= nil, "FirstSail.Tune drop exists: " .. tostring(dr[1]))
	end
	-- 0.1.398 (owner): the first-sail serpent opens with the boss cinematic (bars, zoom, name) and holds attacks 3 s
	local Cine = req(Shared.Config.BossCine).Get(F.Monster)
	check(Cine.freeze == 3 and Cine.nameAt < Cine.freeze and Cine.zoomIn > 0 and Cine.bars > 0 and Cine.bars < 0.25, "BossCine for the first-sail serpent: 3 s hold, name before the fight")
	local navC = req(Shared.Config.GameConfig).MobAI.Nav
	check(navC.CastLen and navC.CastLen > 0 and navC.CastLen < 1024, "MobNav CastLen under the 1024-stud Spherecast limit")
end
-- 15) U8 Legends (batch 1 - 4): the new fight conditions (weapon / within / noPotion / noSkill / gap) and Deliver goals run
-- through the pure state machine, and every story of the batch can unlock
do
	local Legends = req(Shared.Config.Legends)
	local SSS = place:GetService("ServerScriptService")
	local svc = SSS:FindFirstChild("LegendService", true)
	local ok, LS = pcall(function()
		local stub = { Handle = function() end, Push = function() end, AfterHandle = function() end }
		local env = setmetatable({ script = svc, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
			require = function(m)
				if m.Name == "Net" then return stub end
				if m.Name == "DayClock" then return { IsNight = function() return false end } end
				return req(m)
			end }, { __index = getfenv() })
		return luau.load(svc.Source, { debugName = "LegendService", environment = env })()
	end)
	check(ok, "LegendService (U8) does not load offline: " .. tostring(LS))
	if ok then
		local M = LS.Matches
		check(M({ kind = "Kill", target = "MarineRifleman", weapon = "Fists" }, "Kill", "MarineRifleman", { weapon = "Fists" }, false), "weapon match")
		check(not M({ kind = "Kill", weapon = "Fists" }, "Kill", "MarineRifleman", { weapon = "Sword" }, false), "a sword is not fists")
		check(M({ kind = "Kill", weapon = { "Sword", "DualSword" } }, "Kill", "X", { weapon = "DualSword" }, false), "weapon list")
		check(M({ kind = "Kill", within = 60 }, "Kill", "X", { secs = 59 }, false) and not M({ kind = "Kill", within = 60 }, "Kill", "X", { secs = 61 }, false), "within")
		check(not M({ kind = "Kill", within = 60 }, "Kill", "X", {}, false), "within needs a fight start")
		check(M({ kind = "Kill", noPotion = true, gap = 3 }, "Kill", "X", { noPotion = true, gap = 4 }, false), "noPotion + gap")
		check(not M({ kind = "Kill", gap = 3 }, "Kill", "X", { gap = 2 }, false) and not M({ kind = "Kill", noSkill = true }, "Kill", "X", { noSkill = false }, false), "gap / noSkill refuse")
		check(M({ kind = "Kill", fruit = true }, "Kill", "X", { fruit = "Blaze" }, false) and not M({ kind = "Kill", fruit = true }, "Kill", "X", {}, false), "fruit filter")
		local dEpi = { kind = "Defend", targets = { "DockRaid", "ShopRaid" }, island = "Epilogue" }
		check(M(dEpi, "Defend", "ShopRaid", { island = "Epilogue" }, false) and not M(dEpi, "Defend", "ShopRaid", { island = "Mikan" }, false), "Defend island filter")
		check(M({ kind = "Talk", target = "Guide", island = "Mikan", night = true }, "Talk", "Guide", { island = "Mikan" }, true)
			and not M({ kind = "Talk", target = "Guide", island = "Mikan", night = true }, "Talk", "Guide", { island = "Mikan" }, false), "night Talk")
		-- Deliver: WolfKennel unlocks at night on its spot, its Deliver step counts the "Deliver" event of that spot
		local s = { counters = {}, active = {}, done = {}, flags = {}, paid = {} }
		LS.Apply(s, "Arrive", "ConchBay:Kennel", nil, false)
		check(s.active.WolfKennel == nil, "WolfKennel unlocked by day")
		LS.Apply(s, "Arrive", "ConchBay:Kennel", nil, true)
		check(s.active.WolfKennel ~= nil, "WolfKennel did not unlock at night")
		local dl = LS.DeliverGoals(s)
		check(#dl == 1 and dl[1].id == "WolfKennel" and dl[1].goal.items[1][1] == "MeatOnBone", "WolfKennel deliver goal listed")
		LS.Apply(s, "Deliver", "Marmalade:ClownCamp", nil, false)
		check(s.active.WolfKennel.step == 1, "a Deliver at another spot counted")
		LS.Apply(s, "Deliver", "ConchBay:Kennel", nil, false)
		check(s.active.WolfKennel.step == 2, "the kennel Deliver did not count")
		check(LS.Choose(s, "WolfKennel", "free") == "free", "WolfKennel choice")
		-- every U8 story (Order after the 9 of U1-U5) can unlock from its trigger alone (info that satisfies every filter)
		for i = 10, #Legends.Order do
			local id = Legends.Order[i]
			local st = { counters = {}, active = {}, done = {}, flags = {}, paid = {} }
			for _, c in ipairs(Legends.Scenarios[id].trigger) do
				local good = { weapon = type(c.weapon) == "table" and c.weapon[1] or c.weapon or "Fists", secs = 5, noPotion = true,
					noSkill = true, gap = 9, flawless = true, fruit = "Blaze", island = c.island,
					zone = c.zone, morale = 0, shipHp = 1, bounty = 1e9, merciful = true, kinds = 99, allCats = true,
					rep = { Marine = 2, Pirate = 2, Town = 2 } }
				for k = 1, c.count or 1 do
					local t = c.target or (c.targets and c.targets[c.distinct and k or 1])
					LS.Apply(st, c.kind, t or (c.distinct and "T" .. k) or nil, good, true)
				end
			end
			check(st.active[id] ~= nil, "U8 story " .. id .. " does not unlock from its own trigger")
		end
		-- U8 batch 4: distinct counts, Sail / Island / Launch / Legend events, standing filters
		check(M({ kind = "Talk", target = "Marine", island = "BastionRock", rep = { Marine = 1, Pirate = 1 } }, "Talk", "Marine", { island = "BastionRock", rep = { Marine = 1, Pirate = 0 } }, false) == false, "rep filter: Pirate tier 0 is not Friendly")
		check(M({ kind = "Sail", zone = "CalmBelt", morale = 30 }, "Sail", nil, { zone = "CalmBelt", morale = 12 }, false)
			and not M({ kind = "Sail", zone = "CalmBelt", morale = 30 }, "Sail", nil, { zone = "CalmBelt", morale = 45 }, false), "Sail morale filter")
		check(not M({ kind = "Kill", bounty = 20000, merciful = true }, "Kill", "X", { bounty = 30000, merciful = false }, false), "a ruthless outlaw is no gentleman")
		check(not M({ kind = "Launch", parts = 20 }, "Launch", nil, { kinds = 25, allCats = false }, false), "parts needs every category")
		local fv = { counters = {}, active = {}, done = {}, flags = {}, paid = {} }
		for _, isl in ipairs({ "Daybreak", "Daybreak", "ConchBay" }) do
			LS.Apply(fv, "Island", isl, {}, false)
		end
		check(fv.active.FlawlessVoyage == nil, "FlawlessVoyage counted the same island twice")
		LS.Apply(fv, "Die", nil, nil, false)
		LS.Apply(fv, "Island", "Marmalade", {}, false)
		LS.Apply(fv, "Island", "Honeyslope", {}, false)
		check(fv.active.FlawlessVoyage == nil, "FlawlessVoyage kept its count after a knockout")
		LS.Apply(fv, "Island", "Mikan", {}, false)
		check(fv.active.FlawlessVoyage ~= nil, "FlawlessVoyage did not unlock on 3 new islands")
		for _, isl in ipairs({ "Daybreak", "ConchBay", "Marmalade", "Honeyslope", "Barracuda", "Mikan", "Mikan" }) do
			LS.Apply(fv, "Island", isl, {}, false)
		end
		check(fv.active.FlawlessVoyage ~= nil, "FlawlessVoyage ended without Epilogue")
		LS.Apply(fv, "Island", "Epilogue", {}, false)
		check(fv.done.FlawlessVoyage == "done", "FlawlessVoyage did not end on the seventh island")
		local fl = { counters = {}, active = {}, done = {}, flags = {}, paid = {} }
		for k = 1, 14 do
			LS.Apply(fl, "Legend", "Story" .. k, {}, false)
		end
		LS.Apply(fl, "Legend", "Story1", {}, false)
		check(fl.active.FirstSeaLegend == nil, "FirstSeaLegend counted a story twice")
		LS.Apply(fl, "Legend", "Story15", {}, false)
		check(fl.active.FirstSeaLegend ~= nil, "FirstSeaLegend did not unlock on 15 stories")
		-- U8 (0.1.156): secret mini bosses, secret finishers, the Trapeze's high spots
		for sid, sd in pairs(Legends.Secrets) do
			check(Monsters[sd.base] ~= nil, "secret " .. sid .. " base monster missing")
			for _, d in ipairs(sd.drops or {}) do
				check(ItemDB.Get(d[1]) ~= nil, "secret " .. sid .. " drops unknown item " .. tostring(d[1]))
			end
			local def = LS.SecretDef(sid)
			check(def and def.secret == sid and def.level > Monsters[sd.base].level and def.atk > Monsters[sd.base].atk, "SecretDef " .. sid)
			check(Monsters[sd.base].secret == nil and Monsters[sd.base].name ~= sd.name, "SecretDef must not change the base monster " .. sd.base)
		end
		check(M({ kind = "Kill", target = "WildBoar", secret = "OneHorn" }, "Kill", "WildBoar", { secret = "OneHorn" }, false)
			and not M({ kind = "Kill", target = "WildBoar", secret = "OneHorn" }, "Kill", "WildBoar", {}, false), "secret filter")
		local bp = { counters = {}, active = { BoarParry = { step = 2, n = 0 } }, done = {}, flags = {}, paid = {} }
		LS.Apply(bp, "Kill", "WildBoar", {}, false)
		check(bp.active.BoarParry ~= nil, "BoarParry ended on a plain boar")
		LS.Apply(bp, "Kill", "WildBoar", { secret = "OneHorn" }, false)
		check(bp.done.BoarParry == "done", "BoarParry did not end on One-Horn")
		local FinCfg = req(Shared.Config.Finishers)
		local Quests = req(Shared.Config.Quests)
		local SkillSets = req(Shared.Modules.SkillSets)
		check(#FinCfg.List == 11, "11 secret finishers (one per island that can be Trusted)")
		for _, sk in ipairs(FinCfg.List) do
			check(Islands.ById[sk.finisher] ~= nil and Quests.Guide[sk.finisher] ~= nil, sk.id .. ": island without a Guide")
			check(Classes.SkillById[sk.id] == sk and (sk.kind == "Melee" or sk.kind == "AoE" or sk.kind == "Dash") and sk.sp > 0 and sk.cd > 0, sk.id .. ": bad finisher skill")
		end
		local fp = { skills = { Bash = 1 }, inventory = {}, finishers = { Fin_SunriseBreaker = true }, finisher = "Fin_SunriseBreaker" }
		local basicHas = false
		for _, e in ipairs(SkillSets.Skills(fp, 3)) do
			basicHas = basicHas or (e.skill.id == "Fin_SunriseBreaker" and e.ready)
		end
		check(basicHas, "the active finisher is not in the BASIC set")
		check(FinCfg.Active({ finisher = "Fin_SunriseBreaker", finishers = {} }) == nil, "an unlearned finisher must not be active")
		for _, id in ipairs({ "Marmalade:PoleWest", "Marmalade:PoleEast" }) do
			check(Legends.Spots[id].y and Legends.Spots[id].y > 60 and Legends.SpotPos(id) ~= nil, id .. " needs a height")
		end
		local tz = { counters = {}, active = {}, done = {}, flags = {}, paid = {} }
		LS.Apply(tz, "Arrive", "Marmalade:PoleWest", {}, false)
		LS.Apply(tz, "Arrive", "Marmalade:PoleWest", {}, false)
		check(tz.active.TrapezeNoNet and tz.active.TrapezeNoNet.step == 1, "Trapeze: one pole twice must not cross the roof")
		LS.Apply(tz, "Arrive", "Marmalade:PoleEast", {}, false)
		check(tz.active.TrapezeNoNet.step == 2, "Trapeze: both poles did not cross the roof")
		LS.Apply(tz, "Arrive", "Marmalade:PoleEast", {}, true)
		check(tz.done.TrapezeNoNet == "done", "Trapeze: a pole top at night did not end it")
		local kill = { secs = 30, noPotion = true }
		local st = { counters = {}, active = {}, done = {}, flags = {}, paid = {} }
		LS.Apply(st, "Kill", "AxeCaptain", { noPotion = true, gap = 1 }, false)
		check(st.active.AxeArmRematch == nil, "AxeArmRematch unlocked against a weaker captain")
		LS.Apply(st, "Kill", "AxeCaptain", { noPotion = true, gap = 3 }, false)
		LS.Apply(st, "Kill", "AxeCaptain", { noPotion = true, secs = 200 }, false)
		check(st.active.AxeArmRematch ~= nil, "the slow rematch should not finish it")
		LS.Apply(st, "Kill", "AxeCaptain", kill, false)
		check(st.done.AxeArmRematch == "done", "AxeArmRematch rematch inside 3 min did not end it")
		print("  legends U8:", errors == 0, #Legends.Order .. " stories")
		-- O4 / O6 (0.1.298): Origin chapters 2 + 3 on the Legends engine (Config/OriginChapters)
		local OC = req(Shared.Config.OriginChapters)
		local Quests = req(Shared.Config.Quests)
		local TitlesCfg = req(Shared.Config.Titles)
		local ocSvc = SSS:FindFirstChild("OriginChapterService", true)
		local OCS = luau.load(ocSvc.Source, { debugName = "OriginChapterService", environment = setmetatable({ script = ocSvc, game = place,
			require = function(m)
				if m.Name == "Net" then return { Handle = function() end, Push = function() end } end
				return req(m)
			end }, { __index = getfenv() }) })()
		local e0 = errors
		check(#OC.Order == 15, "15 Origin chapters (5 Origins x 1b / 2 / 3)")
		local function has(list, id)
			return table.find(list, id) ~= nil
		end
		local M01 = Quests.ById.M01.index
		local cp = { origin = "Outlaw", baseLevel = 12, quest = { step = M01 - 1 } }
		check(not has(OCS.Unlocks(cp), "Ch2_Outlaw"), "chapter 2 opened before Marmalade")
		check(cp.chapters.active.Ch1_Outlaw ~= nil, "chapter 1b did not open at Lv 12 after Daybreak's training")
		cp.quest.step = M01
		cp.quest.pro = { step = 1 }
		check(not has(OCS.Unlocks(cp), "Ch2_Outlaw"), "chapter 2 opened in the prologue")
		cp.quest.pro = nil
		cp.baseLevel = 11
		check(not has(OCS.Unlocks(cp), "Ch2_Outlaw"), "chapter 2 opened under Lv 12")
		local c9 = { origin = "Outlaw", baseLevel = 9, quest = { step = M01 } }
		check(#OCS.Unlocks(c9) == 0, "chapter 1b opened under Lv 10")
		c9.baseLevel = 10
		c9.quest.pro = { step = 1 }
		check(#OCS.Unlocks(c9) == 0, "chapter 1b opened in the prologue")
		cp.baseLevel = 50
		local op = OCS.Unlocks(cp)
		check(#op == 1 and op[1] == "Ch2_Outlaw", "Lv 50 Outlaw at Marmalade opens only Ch2_Outlaw (" .. table.concat(op, ",") .. ")")
		local st = cp.chapters
		local function ev(kind, target, info)
			return LS.Apply(st, kind, target, info or {}, false, OC.Book)
		end
		check(#ev("Talk", "PirateChief", { island = "BastionRock" }) == 0, "Talk on the wrong island moved the chapter")
		check(#ev("Talk", "PirateChief", { island = "ShackleReef" }) == 1 and st.active.Ch2_Outlaw.step == 2, "Ch2_Outlaw step 1")
		ev("SeaWin", "Wreck")
		check(st.active.Ch2_Outlaw.step == 3, "SeaWin did not move Ch2_Outlaw")
		for _ = 1, 6 do
			ev("Kill", "MarineRecruit")
		end
		ev("Kill", "HulkWarden")
		check(st.active.Ch2_Outlaw.step == 4, "a plain Hulk Warden counted as Turnkey Brask")
		ev("Kill", "HulkWarden", { secret = "TurnkeyBrask" })
		local r = ev("Talk", "PirateChief", { island = "ShackleReef" })
		check(r[1] and r[1][1] == "ending" and st.done.Ch2_Outlaw ~= nil, "Ch2_Outlaw did not end")
		check(st.done.Ch2_Outlaw and OC.Chapters.Ch2_Outlaw.endings[st.done.Ch2_Outlaw].haven, "Ch2_Outlaw ending turns on the Haven line")
		check(#LS.Apply({ counters = {}, active = {}, done = {}, flags = {}, paid = {} }, "Talk", "PirateChief", { island = "ShackleReef" }, false, OC.Book) == 0, "a chapter opened by itself on the Legends engine")
		check(not OC.FinalDone(cp), "FinalDone before chapter 3")
		cp.baseLevel = 44
		check(#OCS.Unlocks(cp) == 0, "chapter 3 opened under Lv 45")
		cp.baseLevel = 45
		check(OCS.Unlocks(cp)[1] == "Ch3_Outlaw", "chapter 3 did not open at Lv 45 after chapter 2")
		-- 0.1.314: with 1b still open the view (HUD tracker = active[1]) leads with the newest chapter
		local had1b = st.active.Ch1_Outlaw
		st.active.Ch1_Outlaw = st.active.Ch1_Outlaw or { step = 1, n = 0 }
		local ov = OCS.View(cp)
		check(ov.active[1] and ov.active[1].id == "Ch3_Outlaw" and ov.active[#ov.active].id == "Ch1_Outlaw", "chapter view does not lead with the newest chapter")
		st.active.Ch1_Outlaw = had1b
		st.done.Ch3_Outlaw = "done"
		st.active.Ch3_Outlaw = nil
		check(OC.FinalDone(cp), "FinalDone after chapter 3")
		-- chapter 1b walked to its end (the Outlaw homecoming)
		ev("Talk", "Guide", { island = "ShackleReef" })
		for _ = 1, 8 do
			ev("Kill", "HulkJailer")
		end
		ev("Arrive", "ShackleReef:Wreck")
		ev("Talk", "BlackMarket", { island = "ShackleReef" })
		ev("Talk", "PirateChief", { island = "ShackleReef" })
		check(st.done.Ch1_Outlaw == "done", "Ch1_Outlaw did not end (" .. tostring(st.active.Ch1_Outlaw and st.active.Ch1_Outlaw.step) .. ")")
		-- the Castaway's choice + every chapter's secret / title / item
		local cw = { origin = "Castaway", chapters = { active = { Ch2_Castaway = { step = #OC.Chapters.Ch2_Castaway.steps, n = 0 } }, done = {}, counters = {}, paid = {} } }
		local cst = cw.chapters.active.Ch2_Castaway
		check(OC.Chapters.Ch2_Castaway.steps[cst.step].choice ~= nil, "Ch2_Castaway ends on a choice")
		check(OCS.Choose(cw, "Ch2_Castaway", "nope") == nil and OCS.Choose(cw, "Ch2_Castaway", "pirate") ~= nil and cw.chapters.done.Ch2_Castaway, "Ch2_Castaway choice")
		for _, id in ipairs(OC.Order) do
			local ch = OC.Chapters[id]
			for _, e in pairs(ch.endings) do
				check(e.title == nil or TitlesCfg.ById[e.title] ~= nil, id .. ": unknown title " .. tostring(e.title))
				for _, it in ipairs(e.items or {}) do
					check(ItemDB.Get(it[1]) ~= nil, id .. ": unknown item " .. tostring(it[1]))
				end
			end
			for _, s2 in ipairs(ch.steps) do
				local g = s2.goal
				if g and g.secret then
					local d = LS.SecretDef(g.secret)
					check(d and d.level >= (ch.unlock.level or 0), id .. ": secret " .. g.secret .. " is below the chapter level (" .. tostring(d and d.level) .. ")")
				end
			end
		end
		print("  origin chapters O4-O6:", errors == e0, #OC.Order .. " chapters")
	end
end
-- 0.1.144 CR1 crew orders: config numbers + the Sailors window / wheel modules are in the place
do
	local C = GameConfig.Crew
	for _, k in ipairs({ "Follow", "HoldRange", "HoldRadius", "HoldKeep", "PassiveFlee", "RestRegen", "FocusTime", "FallBackTime", "StandDownTime", "HelpTime", "HelpHold", "GuardReach", "GuardFireEvery", "GuardRange", "GuardSpread", "GuardDamage", "AlertEvery", "AlertLow" }) do
		check(type(C[k]) == "number" and C[k] > 0, "GameConfig.Crew." .. k .. " missing")
	end
	local client = place:GetService("StarterPlayer").StarterPlayerScripts.Client
	check(client.UI:FindFirstChild("CrewPanel") ~= nil, "UI/CrewPanel missing")
	check(client.Controllers:FindFirstChild("CrewOrders") ~= nil, "Controllers/CrewOrders missing")
	print("  crew orders:", errors == 0, "follow cap " .. tostring(C.Follow))
end
-- O3 (0.1.147-remake): faction shops (Config/FactionShops): stock is real, Seastone stays out of the Black Market,
-- tier prices go the right way, no Fence good is sold anywhere (buy low / fence high), bombs are sane
do
	local FS = req(Shared.Config.FactionShops)
	local Aff = req(Shared.Config.Affinity)
	for sid, shop in pairs(FS.Shops) do
		check(Islands.ById[shop.island] ~= nil, "FactionShops." .. sid .. " island missing")
		check(shop.faction == "Pirate" or shop.faction == "Marine", "FactionShops." .. sid .. " faction")
		for _, id in ipairs(FS.Stock(sid, ItemDB.Shop)) do
			local def = ItemDB.Get(id)
			check(def ~= nil and (def.price or 0) > 0, "FactionShops." .. sid .. " sells unknown / free item " .. id)
			if def then
				local hon, hos = FS.Unit(sid, def, 2), FS.Unit(sid, def, -1)
				check(hon ~= nil and hos ~= nil and hon <= FS.Unit(sid, def, 0) and FS.Unit(sid, def, 0) <= hos, "FactionShops." .. sid .. " " .. id .. ": price must rise from Honored to Hostile")
				-- 0.1.465 (owner): the Black Market (open) sells to Hated at the Hostile price; other shops refuse Hated
				if shop.open then
					check(FS.Unit(sid, def, -2) == hos, "FactionShops." .. sid .. ": open shop must sell to Hated at the Hostile price")
				else
					check(FS.Unit(sid, def, -2) == nil, "FactionShops." .. sid .. ": Hated must be refused")
				end
				local fu = FS.FenceUnit(def, 2)
				check(fu == nil, "Fence buys " .. id .. " which " .. sid .. " sells")
			end
		end
		for id, k in pairs(shop.mult) do
			check(table.find(FS.Stock(sid, ItemDB.Shop), id) ~= nil and k > 0 and k <= 1, "FactionShops." .. sid .. ".mult " .. id .. " not in stock or above 1")
		end
	end
	check(table.find(FS.Stock("BlackMarket", ItemDB.Shop), "SeastoneBracer") == nil, "Black Market must not sell Seastone")
	for _, id in ipairs(FS.Fence.goods) do
		local def = ItemDB.Get(id)
		check(def ~= nil and (def.price or 0) > 0, "Fence good " .. id .. " missing / no price")
		check(not table.find(ItemDB.Shop, id), "Fence good " .. id .. " is sold in the General Store")
		for _, isl in ipairs(Islands.List or {}) do
			check(not table.find(Aff.SecretList(isl.id), id), "Fence good " .. id .. " is Affinity secret stock")
		end
		if def then
			check(FS.FenceUnit(def, 2) >= FS.FenceUnit(def, -1) and FS.FenceUnit(def, 0) > math.floor(def.price * 0.5), "Fence " .. id .. ": must beat the town rate and rise with standing")
			check(FS.FenceUnit(def, -2) == nil, "Fence: Hated must be refused")
		end
	end
	for _, id in ipairs({ "PowderBomb", "PowderKeg" }) do
		local def = ItemDB.Get(id)
		local b = def and def.bomb
		check(b ~= nil and def.kind == "Consumable" and not def.special and b.radius > 0 and b.radius <= 20 and b.mult > 0 and b.reach > 0 and b.fuse > 0 and b.fuse <= 1.5, id .. " bomb data")
		check(def ~= nil and (def.cd or 0) >= 3, id .. " needs a cooldown")
		check(not table.find(ItemDB.Shop, id), id .. " is Black Market only")
	end
	for isl, k in pairs(FS.SmithMult) do
		check(Islands.ById[isl] ~= nil and k >= 1 and k <= 1.5, "FactionShops.SmithMult " .. isl)
	end
	print("  faction shops:", errors == 0)
end
-- 0.1.220 Fruits v3 F1: lines, line names in one spot, damage types per skill, Willpower curve
do
	local Fr = req(Shared.Config.Fruits)
	local DT = req(Shared.Config.DamageTypes)
	for _, f in ipairs(Fr.List) do
		check(f.type == nil, f.id .. ": use line, not type")
		check(Fr.Lines[f.line] ~= nil and Fr.LineNames[f.line] ~= nil and f.lineName == Fr.LineNames[f.line], f.id .. " line " .. tostring(f.line))
		check(not string.find(f.passiveText, "{", 1, true), f.id .. " passiveText has an unfilled {line}")
		for _, s in ipairs(f.skills) do
			check(DT.Info[s.dtype] ~= nil, s.id .. " damage type " .. tostring(s.dtype))
		end
		local item = ItemDB.Get("Fruit_" .. f.id)
		check(item ~= nil and string.find(item.desc, f.lineName, 1, true) ~= nil, f.id .. " item card must name its line")
	end
	-- the One Piece line words live only in Fruits.LineNames (owner's IP exception pending): nowhere else in Config
	for _, mod in ipairs(Shared.Config:GetChildren()) do
		if mod:IsA("ModuleScript") and mod.Name ~= "Fruits" then
			for _, w in ipairs({ "Paramecia", "Logia", "Zoan" }) do
				check(not string.find(mod.Source, '"' .. w, 1, true), "Config/" .. mod.Name .. " shows the line word " .. w .. " outside Fruits.LineNames")
			end
		end
	end
	check(Fr.ById.Split.skills[1].dtype == "Slash" and Fr.ById.Blaze.skills[1].dtype == "Element" and Fr.ById.Bounce.skills[1].dtype == "Blunt", "fruit damage types by line")
	local W = Fr.Will
	check(math.abs(Fr.WillDamageCut(80, 40) - 0.24) < 1e-6 and Fr.WillDamageCut(10, 40) == 0 and Fr.WillDamageCut(300, 0) == W.DmgMax, "WillDamageCut")
	check(Fr.WillControl(100, 30) == 0 and Fr.WillControl(20, 40) == 1 and Fr.WillControl(300, 280) < 1, "WillControl")
	check(Fr.BodyChance(90, 30) == W.BodyMax and Fr.BodyChance(30, 90) == 0, "BodyChance")
	print("  fruits v3 F1:", errors == 0)
	-- F2 (0.1.221): unlock table, keep-what-you-had, hit EXP
	local M = Fr.Mastery
	for _, f in ipairs(Fr.List) do
		local seen = {}
		for i, s in ipairs(f.skills) do
			-- 0.1.244 F6: a 5th move at Mastery 75 (Bounce: Gear 3, a form of Pump Up)
			check(s.mastery == ({ 1, 10, 30, 50, 75 })[i] or (f.id == "Bounce" and ((i == 4 and s.mastery == 35) or (i == 5 and s.mastery == 50) or (i == 6 and s.mastery == 75))), f.id .. " skill " .. i .. " unlock " .. tostring(s.mastery))
			seen[s.mastery] = true
		end
		check(not seen[25] and not seen[M.SpaceAt], f.id .. ": nothing unlocks at 25 / SpaceAt any more")
	end
	local s3 = Fr.ById.Blaze.skills[3]
	check(not Fr.SkillOpen({ mastery = 25 }, s3) and Fr.SkillOpen({ mastery = 25, keep = { [s3.id] = true } }, s3) and Fr.SkillOpen({ mastery = 30 }, s3), "SkillOpen + keep")
	check(not Fr.SkillOpen({ mastery = 19 }, "Space") and Fr.SkillOpen({ mastery = 20 }, "Space") and Fr.SkillOpen({ mastery = 1, keep = { Space = true } }, "Space"), "Space at SpaceAt")
	check(Fr.HitExp("mob", 0) == M.ExpPerHit and Fr.HitExp("boss", 0) == M.ExpPerHit * M.BossMult and Fr.HitExp("player") == M.ExpPerHit * M.PvPMult and Fr.HitExp("mob", M.LowMobGap) == M.ExpPerHit * M.LowMobMult, "HitExp")
	local total = 0
	for lv = 1, M.Max - 1 do
		total += Fr.NeedFor(lv)
	end
	check(total > 15000 and total < 30000, "Mastery 1->100 total EXP " .. total)
	print("  fruits v3 F2:", errors == 0, "EXP to 100 =", total)
	-- F2b (0.1.222): Fruit Points + fruit skill nodes
	local ST = req(Shared.Config.SkillTree)
	local cost = 0
	for _, s in ipairs(Fr.ById.Blaze.skills) do
		local nodes = ST.NodesFor(s)
		check(#nodes >= 4 and #nodes <= 6, s.id .. " has " .. #nodes .. " fruit nodes")
		for _, n in ipairs(nodes) do
			cost += n.cost
		end
	end
	check(Fr.FruitPoints({ mastery = 100 }) == 20 and Fr.FruitPoints({ mastery = 4 }) == 0 and Fr.FruitPoints({ mastery = 50, spent = 7 }) == 3, "FruitPoints")
	check(cost > Fr.FruitPoints({ mastery = 100 }), "fruit nodes must cost more than the 20 Fruit Points (pick a build): " .. cost)
	local fist = Fr.ById.Blaze.skills[1]
	local prof = { skillPoints = 9, skillNodes = { [fist.id] = { P1 = true } }, fruit = { id = "Blaze", mastery = 40, spent = 1, nodes = { [fist.id] = { H1 = true } } } }
	check(ST.Owned(prof, fist).H1 == true and ST.Owned(prof, fist).P1 == nil and ST.Points(prof, fist) == 7 and ST.Effects(prof, fist).cd ~= nil, "fruit nodes live in the fruit")
	check(ST.Owned({ fruit = { id = "Haze", mastery = 40, nodes = { [fist.id] = { H1 = true } } } }, fist) == nil, "another fruit's nodes do not count")
	print("  fruits v3 F2b:", errors == 0, "Blaze nodes cost", cost)
	-- F3 (0.1.223): 24 fruit cards + 4 line cards; mods point at that fruit's own skills and fields the cast reads
	local TC = req(Shared.Config.Talents)
	local GENERIC = { splash = true, slow = true, stun = true } -- read by every damage skill in CombatService.CastSkill
	local nFruit, nLine = 0, 0
	for _, t in ipairs(TC.List) do
		if t.fruit then
			nFruit += 1
			local f = Fr.ById[t.fruit]
			check(f ~= nil and t.need and t.need.fruitMastery, t.id .. ": fruit card needs a real fruit + fruitMastery")
			check(t.mod ~= nil, t.id .. ": fruit card without mod")
			for sid, m in pairs(t.mod or {}) do
				local sk
				for _, s in ipairs(f and f.skills or {}) do
					if s.id == sid then
						sk = s
					end
				end
				check(sk ~= nil, t.id .. ": mod names " .. sid .. ", not a " .. tostring(t.fruit) .. " skill")
				for k in pairs(m) do
					check(TC.ModFields[k] and (sk == nil or sk[k] ~= nil or GENERIC[k]), t.id .. ": mod field " .. k .. " is not read by " .. sid)
				end
			end
		elseif t.fruitLine then
			nLine += 1
			check(Fr.Lines[t.fruitLine] ~= nil and not string.find(t.text, "{", 1, true), t.id .. ": line card line / text token")
		end
	end
	check(nFruit == 24 and nLine == 4, "fruit cards " .. nFruit .. " + line cards " .. nLine)
	local blaze = { id = "Blaze", mastery = 60 }
	check(TC.FruitAwake(TC.ById.ScorchedPath, blaze) and not TC.FruitAwake(TC.ById.ScorchedPath, { id = "Haze" }) and not TC.FruitAwake(TC.ById.ScorchedPath, nil), "FruitAwake by fruit")
	check(TC.FruitAwake(TC.ById.Kindling, blaze) and not TC.FruitAwake(TC.ById.Kindling, { id = "Ward" }) and TC.FruitAwake(TC.ById.ThickHide, nil), "FruitAwake by line")
	check(TC.Meets(TC.ById.ScorchedPath, { stats = {}, level = 1, fruit = blaze }) and not TC.Meets(TC.ById.KindledHeart, { stats = {}, level = 1, fruit = { id = "Blaze", mastery = 10 } }), "Meets fruitMastery")
	local fist3 = Fr.ById.Blaze.skills[1]
	local mods = TC.FruitMods({ talents = { "ScorchedPath" }, fruit = blaze }, fist3)
	check(mods ~= nil and mods.splash == 6 and TC.FruitMods({ talents = { "ScorchedPath" }, fruit = { id = "Haze" } }, fist3) == nil, "FruitMods sleep with another fruit")
	local tw = TC.FruitMods({ talents = { "WanderingTwister" }, fruit = blaze }, Fr.ById.Blaze.skills[2])
	check(tw ~= nil and tw.ticks == Fr.ById.Blaze.skills[2].ticks + 2, "FruitMods adds to the skill's own field")
	print("  fruits v3 F3:", errors == 0, nFruit, "fruit cards +", nLine, "line cards")
	-- F4 (0.1.228): hidden Fruit Spots for every island (tools/fruit_spots.luau), boss chance by level, hint words
	local Spots = req(Shared.Config.FruitSpots)
	local IslandsCfg = req(Shared.Config.Islands)
	local ids, nSpots = {}, 0
	for _, isl in ipairs(IslandsCfg.List) do
		local e = Spots[isl.id]
		check(e ~= nil and #e.spots >= 3 and #e.spots <= 5, isl.id .. " needs 3-5 Fruit Spots (re-run tools/fruit_spots.luau)")
		for _, s in ipairs(e and e.spots or {}) do
			check(not ids[s.id] and Fr.SpotWords[s.kind] ~= nil and s.pos.Y > 1.5, "Fruit Spot " .. s.id)
			ids[s.id] = true
			nSpots += 1
			local d = math.sqrt((s.pos.X - isl.x) ^ 2 + (s.pos.Z - (isl.z or 0)) ^ 2)
			check(d < isl.radius * 2.5, s.id .. " is " .. math.floor(d) .. " studs from " .. isl.id .. "'s middle (wrong island?)")
		end
	end
	for _, k in ipairs({ "peak", "tree", "shore", "den", "hollow" }) do
		check(Fr.SpotWords[k] ~= nil, "SpotWords." .. k)
	end
	check(Fr.BossChance(10) == 0.01 and Fr.BossChance(30) == 0.02 and Fr.BossChance(49) == 0.02 and Fr.BossChance(80) == 0.03, "BossChance by level")
	print("  fruits v3 F4:", errors == 0, nSpots, "Fruit Spots")
	-- F5a-1 (0.1.234): Sea's Favor
	check(Fr.HasFavor({}) and not Fr.HasFavor({ seaFavor = false }) and not Fr.HasFavor({ fruit = { id = "Blaze" } }) and not Fr.HasFavor({ fruitShelf = { Haze = {} } }), "HasFavor")
	check(Fr.FavorPoints({ baseLevel = 35 }) == 3 and Fr.FavorPoints({ baseLevel = 35, favorSpent = 2 }) == 1 and Fr.FavorPoints({ baseLevel = 60, seaFavor = false }) == 0, "FavorPoints")
	local Classes5 = req(Shared.Config.Classes)
	local wsk
	for _, s in pairs(Classes5.SkillById) do
		if not s.fruit and not s.toki and not s.mastery and s.mult then
			wsk = s
			break
		end
	end
	local fv = wsk and ST.Node(wsk, "FV1")
	check(fv ~= nil and fv.favor and ST.Node(wsk, "FV2") ~= nil, "weapon skills get the 2 Sea's Favor nodes")
	check(ST.Node(Fr.ById.Blaze.skills[1], "FV1") == nil, "fruit skills have no Sea's Favor nodes")
	if wsk then
		local own = { skillNodes = { [wsk.id] = { P1 = true, P2 = true, FV1 = true } }, baseLevel = 30 }
		check(ST.Effects(own, wsk).dmg > 0.3 - 1e-6 and #ST.NodesOf(own, wsk) == #ST.NodesFor(wsk), "Favor node counts with the Favor")
		own.seaFavor = false
		check(math.abs(ST.Effects(own, wsk).dmg - 0.2) < 1e-6 and #ST.NodesOf(own, wsk) == #ST.NodesFor(wsk) - 2, "Favor nodes sleep once a fruit was eaten")
		check(ST.Points(own, wsk, fv) == 0 and ST.Points({ baseLevel = 20 }, wsk, fv) == 2, "Favor nodes paid with Favor Points")
	end
	local nFavor = 0
	for _, t in ipairs(TC.List) do
		if t.favor then
			nFavor += 1
			check(TC.FruitAwake(t, nil, true) and not TC.FruitAwake(t, { id = "Blaze" }, false), t.id .. " favor gating")
		end
	end
	check(nFavor == 6 and not TC.Meets(TC.ById.DeepLungs, { stats = {}, level = 1, favor = false }) and TC.Meets(TC.ById.DeepLungs, { stats = {}, level = 1, favor = true }), "6 Favor cards, offered only with the Favor")
	print("  fruits v3 F5a-1:", errors == 0, nFavor, "Favor cards")
	-- F5a-2 (0.1.238): Seastone for anyone without a fruit, the Seastone Jitte, Seastone Edge
	local jit, br, sh = ItemDB.Get("SeastoneJitte"), ItemDB.Get("SeastoneBracer"), ItemDB.Get("SeastoneShard")
	check(jit ~= nil and jit.slot == "weapon" and jit.weaponType == "StormBaton" and jit.seastonePierce and jit.blade and jit.blade.form == "Jitte", "Seastone Jitte: a baton with the Jitte model")
	check(br ~= nil and br.faction == nil and ItemDB.Get("SeastoneShackle").faction == nil, "Seastone gear is no longer Marines-only")
	check(sh ~= nil and sh.kind == "Material" and Fr.Seastone.Edge.shards > 0 and Fr.Seastone.Anyone[1] < br.seastone[1], "Seastone Shard + Edge cost + the non-Marine cap")
	check(ItemDB.IsSeastone({ id = "SeastoneBracer" }) and ItemDB.IsSeastone({ id = "SeastoneJitte" }) and ItemDB.IsSeastone({ id = "Sword_Plain", seaEdge = true })
		and not ItemDB.IsSeastone({ id = "Sword_Plain" }) and not ItemDB.IsSeastone(nil), "IsSeastone")
	local MonsCfg = req(Shared.Config.Monsters)
	local eliteShard = false
	for _, dr in ipairs(MonsCfg.MarineElite and MonsCfg.MarineElite.drops or (MonsCfg.ById and MonsCfg.ById.MarineElite and MonsCfg.ById.MarineElite.drops) or {}) do
		eliteShard = eliteShard or dr[1] == "SeastoneShard"
	end
	check(eliteShard, "Elite Marines drop Seastone Shards")
	local BladeModel = req(Shared.Modules.BladeModel)
	local jm = BladeModel.Build(jit.blade, "drawn")
	local nParts = 0
	for _, d in ipairs(jm:GetDescendants()) do
		if d:IsA("BasePart") then
			nParts += 1
		end
	end
	check(nParts >= 12, "the Jitte model builds (" .. nParts .. " blocks)")
	print("  fruits v3 F5a-2:", errors == 0, "Jitte", nParts, "blocks")
	-- F6 (0.1.244): the Mastery 75 moves and the fields the server reads for them
	local m75 = {}
	for _, f in ipairs(Fr.List) do
		for _, s in ipairs(f.skills) do
			if s.mastery == 75 then
				m75[s.id] = s
			end
		end
	end
	check(m75.F_CinderRain and m75.F_CinderRain.strip and m75.F_CinderRain.kind == "GroundAoE", "Cinder Rain: a strip")
	check(m75.F_SmokeCage and m75.F_SmokeCage.cage and m75.F_SmokeCage.kind == "GroundAoE", "Smoke Cage: a cage")
	check(m75.F_PrismLance and m75.F_PrismLance.wall and m75.F_PrismLance.pierce and m75.F_PrismLance.kind == "Ranged", "Prism Lance: pierce + wall")
	check(m75.F_SkyHurl and m75.F_SkyHurl.hurl and m75.F_SkyHurl.hits == 2, "Sky Hurl: lift + slam")
	check(m75.F_RicochetSlide and m75.F_RicochetSlide.chain and m75.F_RicochetSlide.kind == "Dash", "Ricochet Slide: a chain")
	check(Fr.ById.Bounce.skills[5].forms and Fr.ById.Bounce.skills[5].forms.Gear3 and Fr.ById.Bounce.skills[5].forms.Gear3.mastery == 75, "Bounce: Gear 3 at 75")
	check(Fr.ById.Bounce.skills[5].forms.Gear4.questLock and Fr.ById.Bounce.skills[5].forms.Gear5 and Fr.ById.Bounce.skills[5].forms.Gear5.questLock, "Bounce: Gear 4 + Gear 5 quest-locked (0.1.253)")
	local n75 = 0
	for id, s in pairs(m75) do
		n75 += 1
		local nodes = ST.NodesFor(s)
		check(#nodes >= 4 and #nodes <= 6, id .. " gets fruit nodes")
	end
	print("  fruits v3 F6:", errors == 0, n75, "Mastery 75 moves")
	-- F7 (0.1.248): the face system (every face = Edit Character eyes / mouths that exist as images) + the eating scene
	local Faces = req(Shared.Modules.Faces)
	local LooksCfg = req(Shared.Config.Looks)
	local FaceImg = req(Shared.Config.FaceImages)
	local nFaces = 0
	for name, e in pairs(Faces.EXPR) do
		nFaces += 1
		local ei, mi = e.eyes and table.find(LooksCfg.Eyes, e.eyes), e.mouth and table.find(LooksCfg.Mouths, e.mouth)
		check(e.eyes == nil or (ei and FaceImg["eye" .. ei .. "_white"] and FaceImg["eye" .. ei .. "_over"]), "face " .. name .. ": eyes " .. tostring(e.eyes))
		check(e.mouth == nil or (mi and FaceImg["mouth" .. mi]), "face " .. name .. ": mouth " .. tostring(e.mouth))
	end
	-- every `expr` a cutscene asks for is a face
	local seen = {}
	local function walk(t)
		if type(t) ~= "table" or seen[t] then
			return
		end
		seen[t] = true
		if type(t.expr) == "table" then
			for _, k in ipairs(t.expr) do
				check(type(k) == "table" and Faces.EXPR[k[2]] ~= nil, "cutscene face " .. tostring(type(k) == "table" and k[2]))
			end
		end
		for _, v in pairs(t) do
			walk(v)
		end
	end
	walk(req(Shared.Config.Cutscenes))
	local Clips = req(Shared.Config.AnimClips)
	check(Clips.Fruit_Eat and Clips.Fruit_Eat.strike < Fr.EatSeconds and Clips.Fruit_Eat.keys[#Clips.Fruit_Eat.keys].t <= Fr.EatSeconds + 0.1, "Fruit_Eat clip fits Fruits.EatSeconds")
	for _, k in ipairs({ "Bite", "Chew", "Bitter", "Gag", "Vomit", "Queasy", "Blink", "Hurt", "Pain", "Drowning", "Dead" }) do
		check(Faces.EXPR[k] ~= nil, "face " .. k)
	end
	print("  fruits v3 F7:", errors == 0, nFaces, "faces")
end
-- 0.1.407 eating food: every food that heals has a held model (ItemModels.BuildHeld) and a Food_Eat clip whose bites
-- each take blocks away, all before the clip ends
do
	local IM = req(Shared.Modules.ItemModels)
	local Clips = req(Shared.Config.AnimClips)
	local n = 0
	for id, def in pairs(req(Shared.Config.Items).Items) do
		if def.kind == "Consumable" and def.heal and not def.healSp then
			local h = IM.Held(def)
			check(h ~= nil, "held food model for " .. id)
			local clip = h and Clips["Food_Eat_" .. h.tier]
			check(h == nil or (clip and clip.bites and #clip.bites >= 2), "Food_Eat clip with bites for " .. id)
			if clip and clip.bites then
				local ok, m = pcall(IM.BuildHeld, def, #clip.bites)
				check(ok and m ~= nil, "BuildHeld " .. id .. ": " .. tostring(m))
				if ok and m then
					local bitten = {}
					for _, p in m:GetChildren() do
						local b = p:GetAttribute("Bite")
						if b then
							bitten[b] = true
						end
					end
					for i = 1, #clip.bites do
						check(bitten[i] == true, id .. " bite " .. i .. " takes blocks")
					end
				end
				check(clip.bites[#clip.bites] < clip.keys[#clip.keys].t, "Food_Eat bites inside the clip (" .. id .. ")")
				n += 1
			end
		end
	end
	print("  eating food:", errors == 0, n, "foods")
end
-- Fruits v3 F5b: Marine handcuffs + Navy jails + ARREST / SPARE
do
	local M = GameConfig.Marine
	local cuffDef = ItemDB.Get(M.CuffItem)
	check(cuffDef ~= nil and cuffDef.stack == true and (cuffDef.price or 0) > 0, "F5b: Seastone Handcuffs item")
	local FS = req(Shared.Config.FactionShops)
	check(table.find(FS.Shops.Commissary.extra, M.CuffItem) ~= nil, "F5b: the Navy Commissary sells the handcuffs")
	check(table.find(FS.Shops.BlackMarket.extra, M.CuffItem) == nil, "F5b: no handcuffs in the Black Market")
	check(M.CuffSeconds >= 10 and M.CuffSeconds <= 30 and M.RescueHold > 0 and M.CuffWalk > 0, "F5b: cuff window numbers")
	check(M.ArrestMobMerit > 0 and M.ArrestGangMerit > 0 and type(M.ArrestGangRep) == "table", "F5b: arrest rewards")
	local Fac = req(Shared.Config.Factions)
	check(Fac.Gain.Arrest and Fac.Gain.Arrest.Marine > 0, "F5b: Factions.Gain.Arrest pleases the Marines")
	local Clips = req(Shared.Config.AnimClips)
	check(Clips.Cuffed ~= nil and Clips.Cuffed.loop == true, "F5b: Cuffed clip")
	local Icons = req(Shared.Config.Icons)
	check(type(Icons.seastone_cuffs) == "string", "F5b: handcuffs icon")
	local netSrc = Shared.Modules.Net.Source -- (Net needs RunService: read its source)
	check(string.find(netSrc, "Cuffed = true, CuffsBreak = true, JailDoor = true", 1, true) ~= nil, "F5b: cuff FX are reliable")
	print("  fruits v3 F5b:", errors == 0)
end
-- F9 (0.1.257-remake): Toki Mastery, three separate tracks, cap Lv 25, range per level, one gauge each
do
	local Toki = req(Shared.Config.Toki)
	local M = Toki.Mastery
	check(M and M.Max == 25, "F9: Toki Mastery cap must be 25 (owner)")
	check(Toki.RangeMult(1) == 1 and Toki.RangeMult(M.Max) > 1.5 and Toki.RangeMult(M.Max + 10) == Toki.RangeMult(M.Max), "F9: range grows per level and stops at the cap")
	local total = 0
	for lv = 1, M.Max - 1 do
		check(Toki.NeedFor(lv) > 0 and Toki.NeedFor(lv + 1) > Toki.NeedFor(lv), "F9: EXP need must rise")
		total += Toki.NeedFor(lv)
	end
	check(total > 5000 and total < 30000, "F9: Lv 25 total EXP " .. total)
	for _, k in ipairs(Toki.Kinds) do
		local g = M.Gauge[k.id]
		check(g and typeof(g.top) == "Color3" and typeof(g.bottom) == "Color3" and type(g.label) == "string", "F9: gauge colors for " .. k.id)
	end
	for _, key in ipairs({ "RoarBase", "RoarCowed", "RoarResisted", "RoarPlayer", "ArmamentHit", "ArmamentEvery", "ObservationDodge", "ObservationCounter" }) do
		check(type(M.Gain[key]) == "number" and M.Gain[key] > 0, "F9: Gain." .. key)
	end
	-- GUI v2 phase B (0.1.308): the Mastery tubes became the HUD's Mastery orbs (UI/Orbs)
	local gauge = place:GetService("StarterPlayer").StarterPlayerScripts.Client.UI:FindFirstChild("Orbs")
	check(gauge ~= nil, "F9: UI/Orbs module (Mastery orbs)")
	print("  fruits v3 F9 Toki Mastery:", errors == 0)
end
-- 0.1.268-remake: Conqueror detail (glare, dome wave + staggered knockout, black lightning, clash, camera)
do
	local before = errors
	local Toki = req(Shared.Config.Toki)
	local W, C = Toki.Conqueror.Wave, Toki.Conqueror.Clash
	check(W and W.Wind > 0 and W.Wind < 1 and W.Speed >= 20 and W.MobKnock > W.ResistKnock and W.PlayerKnock > 0, "Conqueror: Wave numbers")
	check(C and C.Window > 0 and C.Window <= 5 and C.Slack >= 0 and C.Knock > 0 and C.SeeRadius >= 200, "Conqueror: Clash numbers")
	local netSrc = Shared.Modules.Net.Source
	check(string.find(netSrc, "TokiRoar = true, TokiClash = true", 1, true) ~= nil, "Conqueror: TokiRoar / TokiClash are reliable FX")
	local SSS = place:GetService("ServerScriptService")
	local ts = SSS:FindFirstChild("TokiService", true).Source
	check(string.find(ts, "function TS.RivalRoar", 1, true) ~= nil and string.find(ts, "\"TokiClash\"", 1, true) ~= nil, "Conqueror: clash check + dev rival")
	local fx = place:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.TokiFX.Source
	check(string.find(fx, "Atmos.SetDread", 1, true) ~= nil and string.find(fx, "UnbindFromRenderStep(\"GVTokiCam\")", 1, true) ~= nil, "Conqueror: TokiFX dims through Atmos and lets the camera go")
	check(string.find(SSS:FindFirstChild("GuildWarService", true).Source, "\"tokiroar\"", 1, true) ~= nil, "Conqueror: Admin tokiroar")
	print("  conqueror detail:", errors == before)
end
-- C3 (0.1.223-remake): the Tutorial on the Origin islands (Config/Tutorial + the prologue chains in Config/Quests)
do
	local Q = req(Shared.Config.Quests)
	local Tut = req(Shared.Config.Tutorial)
	local Mon = req(Shared.Config.Monsters)
	local ids = {}
	for origin, o in pairs(Tut.Origins) do
		local chain = Q.Prologue[origin]
		check(chain ~= nil, "Tutorial: no prologue chain for " .. origin)
		check(Q.Guide[o.island] ~= nil, "Tutorial: no teacher (Guide) on " .. o.island)
		check(Tut.Lines[origin] ~= nil and #Tut.Lines[origin] >= 7, "Tutorial: lines missing for " .. origin)
		local training, kitAt, arriveAt, bossAt = 0, nil, nil, nil
		for i, s in ipairs(chain or {}) do
			check(not ids[s.id], "Tutorial: step id used twice " .. s.id)
			ids[s.id] = true
			check(s.island == o.island, "Tutorial: " .. s.id .. " not on " .. o.island)
			check(type(s.dialog) == "table" and #s.dialog > 0, "Tutorial: " .. s.id .. " has no dialog")
			if s.tut and s.tut <= 7 then
				training += 1
				check(s.tut == i, "Tutorial: training step " .. s.id .. " out of order")
			end
			if s.kit then
				kitAt = i
			end
			if s.goal.kind == "Arrive" then
				arriveAt = i
			end
			if s.tutEnd then
				bossAt = i
				check(s.goal.kind == "Kill" and s.goal.target == o.boss and Mon[o.boss] ~= nil, "Tutorial: " .. s.id .. " must kill the island mini boss")
				local isl = Islands.ById[o.island]
				local found = false
				for _, m in ipairs(isl and isl.minis or {}) do
					found = found or m.monster == o.boss
				end
				check(found, "Tutorial: " .. o.boss .. " is not a mini boss of " .. o.island)
			end
		end
		check(training == 7, "Tutorial: " .. origin .. " needs 7 training steps, has " .. training)
		if origin ~= "Castaway" then
			check(bossAt ~= nil and kitAt ~= nil and arriveAt ~= nil and bossAt < kitAt and kitAt < arriveAt, "Tutorial: " .. origin .. " must go boss -> kit -> sail")
			for _, old in ipairs(Q.ProOld[origin] or {}) do
				check(Q.ById[old] ~= nil or old:sub(-1) == "1", "Tutorial: old step " .. old .. " vanished (only the first may go)")
			end
		else
			check(Tut.SafeUntil.Castaway and Q.ById[Tut.SafeUntil.Castaway] ~= nil, "Tutorial: Castaway SafeUntil step missing")
		end
	end
	for id in pairs(Tut.AutoPass) do
		check(Q.ById[id] ~= nil and not Q.ById[id].prologue, "Tutorial.AutoPass " .. id .. " is not a main step")
	end
	-- a new character has no ship / chart on the hotbar until the kit step
	local Hb = req(Shared.Modules.Hotbar)
	local pNew = { kitPending = true, tools = {}, inventory = {}, hotbar = {} }
	check(Hb.Resolve(pNew, "ShipBottle") == nil and Hb.Resolve(pNew, "SeaChart") == nil, "Hotbar: a new character has no bottle + chart")
	local pKit = { tools = { ShipBottle = true, SeaChart = true }, inventory = {}, hotbar = {} }
	check(Hb.Resolve(pKit, "ShipBottle") ~= nil and table.find(Hb.Layout(pKit), "ShipBottle") ~= nil, "Hotbar: the bottle must show once the kit is given")
	-- 0.1.437 (owner): martial styles ride the Fists slot; weapon styles keep their own slot
	local pM = { inventory = { { uid = "k1", id = "Knuckles_Plain" }, { uid = "s1", id = "Sword_Plain" } }, equipment = {}, styles = { Brawler = true, Swordsman = true }, hotbar = { "w:k1", "w:s1", "", "", "", "", "", "", "", "" }, held = "w:k1" }
	local rf = Hb.Resolve(pM, "Fists")
	check(rf and rf.def and rf.def.id == "Knuckles_Plain", "Hotbar: the Fists slot shows the learned martial style (Street Fists)")
	local lay = Hb.Layout(pM)
	check(lay[1] == "Fists" and table.find(lay, "w:k1") == nil and table.find(lay, "w:s1") ~= nil, "Hotbar: a martial weapon key turns into the Fists slot, a sword keeps its slot")
	check(Hb.Held(pM) == "Fists", "Hotbar: holding a martial weapon = holding Fists")
	local san = Hb.Sanitize(pM, { "w:k1", "w:s1" })
	check(san[1] == "Fists" and san[2] == "w:s1", "Hotbar: Sanitize maps a dragged martial weapon to Fists")
	pM.styles = { Swordsman = true }
	check(Hb.Resolve(pM, "Fists").def == nil, "Hotbar: an unlearned martial style does not take the Fists slot")
	pM.styles, pM.martial = { Brawler = true }, ""
	check(Hb.Resolve(pM, "Fists").def == nil, "Hotbar: p.martial = '' = plain bare fists")
	check(place:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers:FindFirstChild("TutorialHints") ~= nil, "Controllers/TutorialHints missing")
	print("  tutorial C3:", errors == 0)
end
-- 0.1.227 cutscenes: every actor clip exists, every face key is a known expression, looped Cut_* clips are seamless
do
	local CSs = req(Shared.Config.Cutscenes)
	local Clips = req(Shared.Config.AnimClips)
	local EXPR = { Neutral = true, Determined = true, Focused = true, Surprised = true, Fear = true, Pain = true, Dazed = true, Angry = true, Grim = true, Smirk = true, Smile = true }
	-- 0.1.389: any face of Shared/Modules/Faces (PuffCheeks, Gasp, Drowning ... for the drowning beat) counts too
	local okF, FacesMod = pcall(req, Shared.Modules.Faces)
	if okF and type(FacesMod) == "table" and type(FacesMod.EXPR) == "table" then
		for name in pairs(FacesMod.EXPR) do
			EXPR[name] = true
		end
	end
	for id, def in pairs(CSs.List) do
		for _, shot in ipairs(def.shots) do
			for _, a in ipairs(shot.actors or {}) do
				for _, c in ipairs(a.clips or {}) do
					check(Clips[c[2]] ~= nil, "Cutscene " .. id .. " shot " .. tostring(shot.n) .. ": no clip " .. tostring(c[2]))
				end
				for _, e in ipairs(a.expr or {}) do
					check(EXPR[e[2]] == true and e[1] >= shot.from - 1 and e[1] <= shot.to, "Cutscene " .. id .. " shot " .. tostring(shot.n) .. ": face key " .. tostring(e[2]) .. "@" .. tostring(e[1]))
				end
			end
		end
	end
	for name, c in pairs(Clips) do
		if string.sub(name, 1, 4) == "Cut_" and c.loop then
			local a, b = c.keys[1].pose, c.keys[#c.keys].pose
			local same = true
			for k, v in pairs(a) do
				local w = b[k]
				for i = 1, #v do
					same = same and w ~= nil and math.abs(v[i] - (w[i] or 0)) < 0.01
				end
			end
			for k in pairs(b) do
				same = same and a[k] ~= nil
			end
			check(same, name .. " loops but its last key is not its first (it jumps every loop)")
		end
	end
	print("  cutscene clips + faces:", errors == 0)
end
-- Ships v3 N1 (0.1.263): status effects (Shared/Modules/Status) + the Antidote
do
	local St = req(Shared.Modules.Status)
	local before = errors
	check(math.abs(St.Duration("Burn", 0) - 4) < 1e-6, "Status: Burn at VIT 0 should last 4 s")
	check(math.abs(St.Duration("Poison", 50) - 8 * 0.75) < 1e-6, "Status: Poison at VIT 50 should last 6 s (-25%)")
	check(math.abs(St.Duration("Bleed", 100) - 2.5) < 1e-6, "Status: Bleed at VIT 100 should last 2.5 s (cap -50%)")
	check(math.abs(St.Duration("Bleed", 300) - 2.5) < 1e-6, "Status: VIT 300 still capped at -50%")
	check(St.TickDamage("Bleed", 1000, true) == 2 * St.TickDamage("Bleed", 1000, false), "Status: Bleed doubles while moving fast")
	check(St.TickDamage("Burn", 10, false) >= St.MinTick, "Status: a tick is at least MinTick")
	check(St.TickDamage("Blind", 1000, false) == 0, "Status: Blind deals no damage")
	for _, kind in ipairs(St.Order) do
		check(St.Kinds[kind] ~= nil, "Status: Order has unknown kind " .. kind)
	end
	for id, s in pairs(St.Monsters) do
		check(Monsters[id] ~= nil, "Status.Monsters: no monster " .. id)
		check(St.Kinds[s[1]] ~= nil and s[2] > 0 and s[2] <= 1, "Status.Monsters: bad entry for " .. id)
	end
	local map = St.Decode(St.Encode({ Burn = 12.5, Blind = 99 }))
	check(map.Burn == 12.5 and map.Blind == 99 and map.Poison == nil, "Status: Encode / Decode round trip")
	local anti = ItemDB.Get("Antidote")
	check(anti ~= nil and anti.kind == "Consumable" and anti.cure == true, "Antidote item missing or not a cure")
	local sold = false
	for _, id in ipairs(req(Shared.Config.Items).Shop) do
		sold = sold or id == "Antidote"
	end
	check(sold, "Antidote is not sold at the General Store")
	print("  status effects + antidote:", errors == before)
end
-- Ships v3 N2 (0.1.264): part damage (Shared/Modules/ShipDamage) + the Chain Shot
do
	local D = req(Shared.Modules.ShipDamage)
	local Parts = req(Shared.Config.ShipParts).Parts
	local Presets = req(Shared.Config.ShipPresets)
	local Hull = req(Shared.Modules.ShipHull)
	local Mast = req(Shared.Config.Mastery)
	local before = errors
	check(D.SailK(nil) == 1 and D.SailK(1) == 1 and math.abs(D.SailK(0) - D.SailMin) < 1e-6, "ShipDamage.SailK ends")
	check(D.SailK(0.5) > D.SailK(0.2), "ShipDamage.SailK grows with the rig")
	check(D.TurnK(0) == D.HelmBroken and D.TurnK(0.01) == 1 and D.TurnK(nil) == 1, "ShipDamage.TurnK")
	check(D.HullK(0.4) == D.HullSlow and D.HullK(0.6) == 1, "ShipDamage.HullK")
	check(D.Mult("Chain", "Rig") > D.Mult("Round", "Rig") and D.Mult("Chain", "Hull") < 1, "Chain Shot should favour the rig")
	check(D.ShotKind({ fx = "chain" }) == "Chain" and D.ShotKind({ fx = "bomb" }) == "Bomb" and D.ShotKind(nil) == "Round", "ShipDamage.ShotKind")
	local chain
	for _, sh in pairs(Mast.Gunner.Shots or {}) do
		if sh.fx == "chain" then
			chain = sh
		end
	end
	check(chain ~= nil and chain.dmg == 1, "Mastery Gunner: Chain Shot (fx chain, dmg 1) missing")
	for _, key in ipairs({ "RigHitK", "GunKnock", "HelmKnock", "MusketHit" }) do
		check(type(Mast.Gain[key]) == "number", "Mastery.Gain." .. key .. " missing")
	end
	for _, e in ipairs(Presets.List) do
		local list, guns = {}, 0
		for _, it in ipairs(e.design.items) do
			local def = Parts[it.id]
			if def then
				table.insert(list, { def = def, k = Hull.WeightScale(it) })
				if D.SectionOf(def) == "Gun" then
					guns += 1
					check(D.GunMax(def, Hull.WeightScale(it)) > 0, "ShipDamage: gun with no HP on preset " .. e.id)
				end
			end
		end
		local mx = D.Maxima(list)
		check(mx.Rig > 0, "ShipDamage: preset " .. e.id .. " has no rig HP")
		check(mx.Helm > 0, "ShipDamage: preset " .. e.id .. " has no helm HP")
		check(guns > 0, "ShipDamage: preset " .. e.id .. " has no guns")
	end
	print("  ship part damage + chain shot:", errors == before)
end
-- 0.1.271-remake: Armament (J) / Observation (G) switches with server bars, Evasive (Ctrl), coat, Observation aura
do
	local before = errors
	local Toki = req(Shared.Config.Toki)
	local A, O, E = Toki.Toggle.Armament, Toki.Toggle.Observation, Toki.Evasive
	check(A.Seconds > 0 and A.SecondsPer >= 0 and A.Refill > 0 and A.MinOn > 0 and A.MinOn < 1, "Toki switch: Armament numbers")
	check(Toki.ArmamentSeconds(Toki.Mastery.Max) > Toki.ArmamentSeconds(1), "Toki switch: Armament lasts longer with Mastery")
	check(Toki.ObservationDodges(Toki.Mastery.Max) > Toki.ObservationDodges(1) and Toki.ObservationDodges(1) >= 1, "Toki switch: Observation dodges more with Mastery")
	check(O.RefillPer > 0 and O.ArmamentCost >= 1 and O.Range > 0 and O.MaxTargets <= 31, "Toki switch: Observation numbers (<= 31 Highlights)")
	for _, k in ipairs({ "Ally", "Hostile", "Boss", "Neutral" }) do
		check(typeof(O.Colors[k]) == "Color3", "Toki switch: Observation color " .. k)
	end
	check(A.KeepResist.Split and A.KeepResist.Split.Slash == true, "Toki switch: a slash still does not cut the Split fruit")
	check(E.Cooldown > 0 and E.IFrames > 0 and E.Speed > 0 and E.Duration > 0, "Toki switch: Evasive numbers")
	-- the hotbar keeps only Conqueror; Armament / Observation saves drop off
	local Hotbar = req(Shared.Modules.Hotbar)
	local p = { toki = { Armament = { color = "#FFFFFF" }, Observation = { color = "#FFFFFF" }, Conqueror = { color = "#FFFFFF" } }, inventory = {}, equipment = {}, hotbar = { "Toki:Armament", "Toki:Observation" } }
	check(Hotbar.Resolve(p, "Toki:Armament") == nil and Hotbar.Resolve(p, "Toki:Observation") == nil and Hotbar.Resolve(p, "Toki:Conqueror") ~= nil, "Toki switch: hotbar holds only Conqueror")
	-- keys: J / G are the switches and no other action keeps them
	local hk = place:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers.Hotkeys.Source
	local seen, dup = {}, nil
	for key in string.gmatch(hk, "{ \"%w+\", \"[^\"]*\", \"(%w+)\" }") do
		if seen[key] then
			dup = key
		end
		seen[key] = true
	end
	check(dup == nil, "Toki switch: two actions share the key " .. tostring(dup))
	check(string.find(hk, "{ \"Armament\", SN.Text(\"Armament Toki on / off\"), \"J\" }", 1, true) ~= nil and string.find(hk, "{ \"Observation\", SN.Text(\"Observation Toki on / off\"), \"G\" }", 1, true) ~= nil, "Toki switch: J / G keys")
	local SSS = place:GetService("ServerScriptService")
	local ts = SSS:FindFirstChild("TokiService", true).Source
	check(string.find(ts, "Net.Handle(\"TokiSwitch\"", 1, true) ~= nil and string.find(ts, "Net.Handle(\"Evasive\"", 1, true) ~= nil, "Toki switch: server handlers")
	check(string.find(SSS:FindFirstChild("GuardService", true).Source, "R.TokiService.Sense(", 1, true) ~= nil, "Toki switch: GuardService asks Observation")
	local ctl = place:GetService("StarterPlayer").StarterPlayerScripts.Client.Controllers
	check(ctl:FindFirstChild("TokiControls") and ctl:FindFirstChild("TokiCoat") and ctl:FindFirstChild("TokiSense"), "Toki switch: client controllers")
	check(place:GetService("StarterPlayer").StarterPlayerScripts.Client.UI:FindFirstChild("TokiBars") ~= nil, "Toki switch: UI/TokiBars")
	check(string.find(Shared.Modules.Net.Source, "TokiSwitch = true", 1, true) ~= nil, "Toki switch: TokiSwitch is a reliable FX")
	print("  toki switches + evasive:", errors == before)
end
-- Ships v3 N3 (0.1.272): leaks + repair points
do
	local D = req(Shared.Modules.ShipDamage)
	local before = errors
	check(D.OpensLeak(0.9, 100, 1000, 0) == true, "N3: a hit worth 10% of the hull always opens a leak")
	check(D.OpensLeak(0.9, 10, 1000, 0) == false, "N3: a small hit on a sound hull opens none")
	check(D.OpensLeak(0.4, 10, 1000, 0.1) == true and D.OpensLeak(0.4, 10, 1000, 0.9) == false, "N3: hull under half = Chance per hit")
	check(D.LeakMax("Dinghy") == 2 and D.LeakMax("Sloop") == 4 and D.LeakMax("Galleon") == 6 and D.LeakMax(nil) == D.Leak.MaxDefault, "N3: LeakMax by size")
	check(D.RepairCost("Gun", "LongGun").IronIngot == 1 and D.RepairCost("Gun", "LightCannon").IronIngot == nil, "N3: heavy guns need an Iron Ingot")
	for _, kind in ipairs(D.RepairOrder) do
		local r = D.Repair[kind]
		check(r ~= nil and type(r.label) == "string" and r.secs > 0 and r.xp > 0, "N3: repair point " .. kind .. " incomplete")
		for id in pairs(D.RepairCost(kind, "LongGun")) do
			check(ItemDB.Get(id) ~= nil, "N3: repair cost item missing: " .. id)
		end
	end
	check(ItemDB.Get(D.Hammer) ~= nil and ItemDB.Get(D.Plank) ~= nil, "N3: hammer / plank items missing")
	check(ItemDB.Get(D.Plank).kind == "Material", "N3: Patch Planks should be a material now")
	local shop = {}
	for _, id in ipairs(req(Shared.Config.Items).Shop) do
		shop[id] = true
	end
	check(shop[D.Hammer] and shop[D.Plank] and shop.SailCloth, "N3: General Store must sell the hammer, planks and sail cloth")
	print("  leaks + repair points:", errors == before)
end
-- Ships v3 N4: NPC wind / tacking, white flag, consorts, storm wrecks
do
	local before = errors
	local N = req(Shared.Config.NPCShips)
	local Wind = req(Shared.Modules.Wind)
	local S, Y, W = N.Sail, N.Yield, N.Wreck
	check(S and Y and W, "N4: NPCShips.Sail / Yield / Wreck missing")
	local tackCos = -math.cos(S.TackOff) -- bow vs wind on a tack
	check(tackCos > S.NoGo, "N4: the tack heading must be outside the no-go zone")
	local straight = Wind.SailK(-1, 0) * S.NoGoK
	check(Wind.SailK(tackCos, 0) * math.cos(S.TackOff) > straight, "N4: tacking must beat sailing straight into the wind")
	check(S.IntoWind > S.NoGo and S.IntoWind < 0, "N4: IntoWind sits between the no-go zone and a beam reach")
	check(Y.HullBelow > 0 and Y.HullBelow < 0.5 and Y.RobMult >= 1 and Y.ReleaseExp > 0 and Y.MaxConsorts >= 1, "N4: Yield numbers")
	check(type(Y.RecruitRep) == "table", "N4: Yield.RecruitRep")
	local F = req(Shared.Config.Factions)
	check(F.Gain.Rob and F.Gain.Spare, "N4: Factions.Gain.Rob / Spare (ship ROB / RELEASE standing)")
	for _, tier in ipairs({ 1, 2, 3 }) do
		check((W.Crates[tier] or 0) > 0, "N4: Wreck.Crates tier " .. tier)
	end
	print("  npc ships + white flag:", errors == before)
end
-- 0.1.279 ship home H1: the small Dinghy (3 seats in the hull, rows at 30-35 on the ship card)
do
	local before = errors
	local P = req(Shared.Config.ShipPresets)
	local Hull = req(Shared.Modules.ShipHull)
	local cfgS = GameConfig.Ship
	for _, e in ipairs({ { "Little Dinghy", P.Starter() }, { "Dinghy", P.ById.Dinghy.design } }) do
		local st = ShipStats.Compute(e[2], 0)
		check(st.valid, "H1: " .. e[1] .. " must float and sail: " .. tostring(st.problem))
		check(st.phys.length <= cfgS.SmallRowLength, "H1: " .. e[1] .. " is longer than SmallRowLength")
		local seats = 0
		for _, it in ipairs(Hull.Expand(e[2])) do
			seats += (it.id == "SeatBench" or it.id == "OarBench") and 1 or 0
		end
		check(seats == 3, "H1: " .. e[1] .. " seats 3 (stern seat, oar bench, bow seat), got " .. seats)
	end
	local row = ShipStats.Speed(ShipStats.Compute(P.Starter(), 0), 1) * GameConfig.WorldScale
	check(row >= 30 and row <= 35, "H1: the rowboat rows at 30-35 on the ship card, got " .. row)
	-- an untouched rowboat on the old 26-stud hull becomes the small one (name, paint kept); a customised one stays
	local old = { v = 2, name = "My Boat", hull = { nodes = {}, bow = 0, stern = 1, wall = 1.5, material = "Pine" }, paint = { hull = "#112233" },
		items = { { id = "OarBench", x = 0, y = 0, z = 6 }, { id = "Barrel", x = -2, y = 0, z = 19 }, { id = "Rudder", x = 0, y = -3, z = 0 } }, paid = { beli = 5 } }
	for _, nd in ipairs({ { 0, 4.5, 4 }, { 11, 5.5, 4.5 }, { 15, 5.5, 4.5 }, { 17, 4.5, 4.5 }, { 20, 4, 4.5 }, { 22, 3, 4 }, { 24, 2.5, 3.5 }, { 26, 1.5, 3 } }) do
		table.insert(old.hull.nodes, { z = nd[1], w = nd[2], d = nd[3], s = "U" })
	end
	local small = P.Shrink(old)
	check(small and small.name == "My Boat" and small.paint.hull == "#112233" and small.paid.beli == 5, "H1: Shrink keeps name / paint / paid")
	check(small and ShipStats.Compute(small, 0).phys.length <= cfgS.SmallRowLength, "H1: Shrink gives the small hull")
	table.insert(old.items, { id = "Lantern", x = 0, y = 0, z = 10 })
	check(P.Shrink(old) == nil, "H1: a customised boat is not shrunk")
	print("  small dinghy (H1):", errors == before)
end
-- 0.1.280 ship home H2: beds (spawn point aboard)
do
	local before = errors
	local P = req(Shared.Config.ShipPresets)
	local Parts = req(Shared.Config.ShipParts).Parts
	check(Parts.Bunk and Parts.Bunk.bed and Parts.Bedroll and Parts.Bedroll.bed, "H2: Bunk + Bedroll parts with bed = true")
	local function beds(d)
		local n = 0
		for _, it in ipairs(d.items) do
			n += (Parts[it.id] and Parts[it.id].bed) and 1 or 0
		end
		return n
	end
	check(beds(P.Starter()) == 1 and beds(P.ById.Dinghy.design) == 1, "H2: the rowboat and the Dinghy sleep one aboard (Bedroll)")
	-- a 0.1.279 small rowboat (no bed) gets one, once
	local d = P.Starter()
	table.remove(d.items, 1)
	check(beds(d) == 0, "H2: test setup")
	check(P.AddBed(d) == true and beds(d) == 1 and P.AddBed(d) == false, "H2: AddBed adds one Bedroll once")
	check(ShipStats.Compute(d, 0).valid, "H2: the rowboat still floats with its Bedroll")
	print("  ship beds (H2):", errors == before)
end
-- 0.1.281 ship home H3: Captain's Cabin + Treasure Chest
do
	local before = errors
	local P = req(Shared.Config.ShipPresets)
	local Hull = req(Shared.Modules.ShipHull)
	local Parts = req(Shared.Config.ShipParts).Parts
	local HC = GameConfig.ShipHome
	check(Parts.CaptainCabin and Parts.CaptainCabin.conform == "cabin" and Parts.CaptainCabin.max == 1, "H3: CaptainCabin part (conform cabin, one per ship)")
	check(HC and HC.ChestStacks > 0 and HC.SpillPct > 0 and HC.SpillPct < 1 and HC.SpillCrates[1] <= HC.SpillCrates[2], "H3: GameConfig.ShipHome numbers")
	-- a Sloop with a cabin on its stern deck still sails, and the built cabin has the chest + a door gap
	local d = Hull.Clone(P.ById.Sloop.design)
	table.insert(d.items, { id = "CaptainCabin", x = 0, y = 0, z = 9, r = 0, sx = 1, sy = 1, sz = 1 })
	local st = ShipStats.Compute(d, 0)
	check(st.valid, "H3: a Sloop with a Captain's Cabin must stay valid: " .. tostring(st.problem))
	local okB, model = pcall(Hull.Build, d, roblox.CFrame.new(), nil, req(Shared.Modules.ShipModel).BuildPart)
	check(okB, "H3: building a ship with a cabin failed: " .. tostring(model))
	if okB then
		local cabin = model:FindFirstChild("CaptainCabin")
		local chest = cabin and cabin:FindFirstChild("TreasureChest")
		check(chest ~= nil, "H3: the cabin carries a TreasureChest part")
		local light = cabin and cabin:FindFirstChildWhichIsA("PointLight", true)
		check(light ~= nil, "H3: the cabin has its lantern")
	end
	print("  captain's cabin (H3):", errors == before)
end
-- 0.1.283 ship home H4: Cargo Hold (room cut into the hull, stores shelves)
do
	local before = errors
	local P = req(Shared.Config.ShipPresets)
	local Hull = req(Shared.Modules.ShipHull)
	local Parts = req(Shared.Config.ShipParts).Parts
	local ItemDB = req(Shared.Modules.ItemDB)
	local HC = GameConfig.ShipHome
	check(Parts.CargoHold and Parts.CargoHold.hold and Parts.CargoHold.max == 1, "H4: CargoHold part (one per ship)")
	check(HC.Hold and HC.Hold.food > 0 and HC.Hold.powder > 0 and HC.Hold.arms > 0, "H4: GameConfig.ShipHome.Hold shelves")
	check(ItemDB.HoldCategory("Gunpowder") == "powder" and ItemDB.HoldCategory("MeatOnBone") == "food" and ItemDB.HoldCategory("RawMeat") == "food"
		and ItemDB.HoldCategory("PowderKeg") == "powder" and ItemDB.HoldCategory("Wood") == nil, "H4: ItemDB.HoldCategory shelves")
	local weapon
	for id, def in pairs(req(Shared.Config.Items).Items) do
		if def.kind == "Weapon" then
			weapon = id
			break
		end
	end
	check(weapon == nil or ItemDB.HoldCategory(weapon) == "arms", "H4: weapons go on the Arms shelf")
	-- a Sloop takes one midships, a Dinghy can't (too shallow)
	local d = Hull.Clone(P.ById.Sloop.design)
	for i = #d.items, 1, -1 do -- 0.1.292: the preset carries its own hold (H5); test a fresh one in its place
		if d.items[i].id == "CargoHold" then table.remove(d.items, i) end
	end
	local hold = { id = "CargoHold", x = 0, y = 0, z = 23.5, r = 0, sx = 1, sy = 1, sz = 1 }
	table.insert(d.items, hold)
	local st = ShipStats.Compute(d, 0)
	check(st.valid, "H4: a Sloop with a Cargo Hold must stay valid: " .. tostring(st.problem))
	local room = Hull.HoldRoom(d, hold)
	check(room ~= nil and room.hw >= Hull.Hold.MinHw, "H4: the Sloop's hold room fits: " .. tostring(room and room.hw))
	local dd = Hull.Clone(P.ById.Dinghy.design)
	local dh = { id = "CargoHold", x = 0, y = 0, z = 6, r = 0, sx = 1, sy = 1, sz = 1 }
	local noRoom, why = Hull.HoldRoom(dd, dh)
	check(noRoom == nil and tostring(why):find("Cargo Hold") ~= nil, "H4: a Dinghy is too shallow for a Cargo Hold")
	table.insert(dd.items, dh)
	check(not ShipStats.Compute(dd, 0).valid, "H4: a Dinghy with a Cargo Hold is not valid")
	local okB, model = pcall(Hull.Build, d, roblox.CFrame.new(), nil, req(Shared.Modules.ShipModel).BuildPart)
	check(okB, "H4: building a ship with a hold failed: " .. tostring(model))
	if okB and room then
		local m = model:FindFirstChild("CargoHold")
		for _, name in ipairs({ "HoldHatch", "HoldLadder", "HoldStores", "HoldRoom" }) do
			check(m and m:FindFirstChild(name) ~= nil, "H4: the hold has its " .. name)
		end
		check(m and m:FindFirstChildWhichIsA("PointLight", true) ~= nil, "H4: the hold has its lantern")
		-- no hull block left inside the room, and none over the hatch opening
		local blocked = 0
		for _, p in ipairs(model:FindFirstChild("Shell"):GetChildren()) do
			if p:IsA("BasePart") and p.CanCollide then
				local c, s = p.CFrame.Position, p.Size / 2
				local x0, x1, y0, y1, z0, z1 = c.X - s.X, c.X + s.X, c.Y - s.Y, c.Y + s.Y, -c.Z - s.Z, -c.Z + s.Z
				local inRoom = x1 > -room.hw + 0.01 and x0 < room.hw - 0.01 and y1 > room.yF + 0.01 and y0 < room.yC - 0.01 and z1 > room.z0 + 0.01 and z0 < room.z1 - 0.01
				local inHatch = x1 > room.hx - room.hh + 0.01 and x0 < room.hx + room.hh - 0.01 and y1 > room.yC + 0.01 and z1 > room.zc - room.hh + 0.01 and z0 < room.zc + room.hh - 0.01
				if inRoom or inHatch then
					blocked += 1
				end
			end
		end
		check(blocked == 0, "H4: hull blocks left inside the room / hatch: " .. blocked)
	end
	print("  cargo hold (H4):", errors == before)
end
-- 0.1.285 ship home H5: the Sloop / Galleon presets are homes (cabin + quarters with bunks + cargo hold)
do
	local before = errors
	local P = req(Shared.Config.ShipPresets)
	local Hull = req(Shared.Modules.ShipHull)
	local Parts = req(Shared.Config.ShipParts).Parts
	local G = GameConfig.Ship.GridSize
	check(Parts.Quarters and Parts.Quarters.conform == "cabin" and Parts.Quarters.quarters and (Parts.Quarters.crew or 0) > 0, "H5: Quarters part (cabin room, crew)")
	local probs = P.Check()
	check(#probs == 0, "H5: presets: " .. table.concat(probs, "; "))
	for id, want in pairs({ Sloop = 3, Galleon = 5 }) do
		local d = P.ById[id].design
		local n, cabin, hold, quarters, helm = 0, nil, nil, {}, nil
		for _, it in ipairs(Hull.Expand(d)) do
			local def = Parts[it.id]
			n += (def and def.bed) and 1 or 0
			if it.id == "CaptainCabin" then cabin = it end
			if it.id == "CargoHold" then hold = it end
			if it.id == "Quarters" then table.insert(quarters, it) end
			if it.id == "Helm" then helm = it end
		end
		check(n == want, "H5: " .. id .. " sleeps " .. want .. ", got " .. n)
		check(cabin and hold and #quarters > 0, "H5: " .. id .. " has a cabin, a hold and quarters")
		check(hold and Hull.HoldRoom(d, hold) ~= nil, "H5: " .. id .. " hold room fits")
		-- the helm stands on the cabin roof, the upper stair flight ends at the roof
		local roof = cabin and cabin.y + Parts.CaptainCabin.size.Y * G * (cabin.sy or 1) + 0.35
		check(helm and roof and math.abs(helm.y - roof) < 0.05, "H5: " .. id .. " helm on the cabin roof")
		local topStair = 0
		for _, it in ipairs(Hull.Expand(d)) do
			if it.id == "Stairs" then
				topStair = math.max(topStair, it.y + G * (it.sy or 1))
			end
		end
		check(roof and math.abs(topStair - roof) < 0.05, "H5: " .. id .. " stairs reach the roof: " .. topStair .. " vs " .. tostring(roof))
		-- every bunk inside a room stays clear of its side walls (0.4) and inside its length
		for _, it in ipairs(Hull.Expand(d)) do
			if it.id == "Bunk" then
				local sx, sz = Parts.Bunk.size.X * G, Parts.Bunk.size.Z * G
				if (it.r or 0) % 180 == 90 then sx, sz = sz, sx end
				local inRoom = false
				for _, room in ipairs({ cabin, table.unpack(quarters) }) do
					local rows = Hull.ConformRows(d, room)
					local z0, z1 = rows[1].z0, rows[#rows].z1
					if it.z > z0 and it.z < z1 then
						inRoom = true
						check(it.z - sz / 2 >= z0 + 0.39 and it.z + sz / 2 <= z1 - 0.39, "H5: " .. id .. " bunk z " .. it.z .. " pokes through the end walls")
						for _, r in ipairs(rows) do
							if r.z1 > it.z - sz / 2 and r.z0 < it.z + sz / 2 then
								check(math.abs(it.x) + sx / 2 <= r.hw - 0.39, "H5: " .. id .. " bunk at x " .. it.x .. " z " .. it.z .. " pokes through the side wall (hw " .. r.hw .. ")")
							end
						end
					end
				end
				check(inRoom, "H5: " .. id .. " bunk at z " .. it.z .. " is in a room")
			end
		end
		local okB, model = pcall(Hull.Build, d, roblox.CFrame.new(), nil, req(Shared.Modules.ShipModel).BuildPart)
		check(okB, "H5: building the " .. id .. " failed: " .. tostring(model))
		if okB then
			local chests = 0
			for _, x in ipairs(model:GetDescendants()) do
				if x.Name == "TreasureChest" then chests += 1 end
			end
			check(chests == 1, "H5: " .. id .. " has exactly one Treasure Chest (quarters carry none): " .. chests)
			local q = model:FindFirstChild("Quarters")
			check(q and q:FindFirstChildWhichIsA("PointLight", true) ~= nil and q.PrimaryPart ~= nil, "H5: " .. id .. " quarters lit")
		end
		local st = ShipStats.Compute(d, 0)
		print(string.format("    %s: weight %d thrust %d hp %d crew cap %d beds %d", id, st.weight or -1, st.thrust or -1, st.hp or -1, st.crewCap or -1, n))
	end
	print("  ship homes (H5):", errors == before)
end
-- 0.1.287 Ships v3 N5: Galley Stove (cook at sea) + Larder (crew meals)
do
	local before = errors
	local P = req(Shared.Config.ShipPresets)
	local Hull = req(Shared.Modules.ShipHull)
	local Parts = req(Shared.Config.ShipParts).Parts
	local G = GameConfig.Ship.GridSize
	local GC = GameConfig.Galley
	local S = Parts.GalleyStove
	check(S and S.stove and S.max == 1 and S.category == "Utility", "N5: GalleyStove part (stove, one per ship)")
	check(GC and GC.CookGreen > 1 and GC.MealEvery > 0 and GC.Hungry >= 0
		and GC.MealMorale[1] > 0 and GC.MealMorale[1] < GC.MealMorale[2] and GC.MealMorale[2] < GC.MealMorale[3], "N5: GameConfig.Galley numbers")
	-- a Dinghy is too small for a stove
	local dd = Hull.Clone(P.ById.Dinghy.design)
	table.insert(dd.items, { id = "GalleyStove", x = 0, y = 0, z = 4, r = 0 })
	local dst = ShipStats.Compute(dd, 0)
	local why = Hull.Compute(dd).holdWhy
	check(not dst.valid and tostring(why):find("Galley Stove") ~= nil, "N5: a Dinghy with a Galley Stove is not valid: " .. tostring(why))
	local function rect(it)
		local def = Parts[it.id]
		local sx, sz = def.size.X * G * (it.sx or 1), def.size.Z * G * (it.sz or 1)
		if (it.r or 0) % 180 == 90 then
			sx, sz = sz, sx
		end
		return it.x - sx / 2, it.x + sx / 2, it.z - sz / 2, it.z + sz / 2
	end
	for _, id in ipairs({ "Sloop", "Galleon" }) do
		local d = P.ById[id].design
		local stoves, stove = 0, nil
		for _, it in ipairs(Hull.Expand(d)) do
			if it.id == "GalleyStove" then
				stoves += 1
				stove = it
			end
		end
		check(stoves == 1, "N5: " .. id .. " has one Galley Stove: " .. stoves)
		check(ShipStats.Compute(d, 0).valid, "N5: " .. id .. " still valid with its stove")
		if stove then
			-- the hearth (0.25 past the body) clears every other deck item that is not a room
			local x0, x1, z0, z1 = rect(stove)
			x0, x1, z0, z1 = x0 - 0.25, x1 + 0.25, z0 - 0.25, z1 + 0.25
			for _, it in ipairs(Hull.Expand(d)) do
				local def = Parts[it.id]
				if not (it.id == stove.id and it.x == stove.x and it.z == stove.z) and def and not def.conform and math.abs((it.y or 0) - stove.y) < 2 and def.size then
					local a0, a1, b0, b1 = rect(it)
					check(not (a1 > x0 and a0 < x1 and b1 > z0 and b0 < z1), "N5: " .. id .. " stove overlaps " .. it.id .. " at x " .. it.x .. " z " .. it.z)
				end
			end
			-- inside a room: clear of its walls
			for _, room in ipairs(Hull.Expand(d)) do
				if Parts[room.id].conform == "cabin" then
					local rows = Hull.ConformRows(d, room)
					local r0, r1 = rows[1].z0, rows[#rows].z1
					if stove.z > r0 and stove.z < r1 then
						check(z0 >= r0 + 0.39 and z1 <= r1 - 0.39, "N5: " .. id .. " stove pokes through the " .. room.id .. " end walls")
						for _, r in ipairs(rows) do
							if r.z1 > z0 and r.z0 < z1 then
								check(math.max(math.abs(x0), math.abs(x1)) <= r.hw - 0.39, "N5: " .. id .. " stove pokes through the " .. room.id .. " side wall")
							end
						end
					end
				end
			end
		end
		local okB, model = pcall(Hull.Build, d, roblox.CFrame.new(), nil, req(Shared.Modules.ShipModel).BuildPart)
		check(okB, "N5: building the " .. id .. " failed: " .. tostring(model))
		if okB then
			local fire = model:FindFirstChild("GalleyFire", true)
			check(fire ~= nil and fire:FindFirstChildWhichIsA("Fire") ~= nil, "N5: " .. id .. " stove has a GalleyFire part with a Fire")
			local sm = model:FindFirstChild("GalleyStove")
			check(sm and sm:FindFirstChildWhichIsA("PointLight", true) ~= nil and sm:FindFirstChildWhichIsA("Smoke", true) ~= nil, "N5: " .. id .. " stove glows and smokes")
		end
	end
	print("  galley stove + larder (N5):", errors == before)
end
-- CR2 / CR3 crew orders: ship posts, Helmsman, Lookout, Boarding Party, errands (Config/Recruits)
do
	local before = errors
	local Rc = req(Shared.Config.Recruits)
	local IDB = req(Shared.Modules.ItemDB)
	local Ch = req(Shared.Modules.Charts)
	local Isl = req(Shared.Config.Islands)
	local seen, ones = 0, {}
	for _, id in ipairs(Rc.PostOrder) do
		local p = Rc.Posts[id]
		check(p and type(p.label) == "string" and type(p.icon) == "string" and type(p.desc) == "string", "CR2: post " .. tostring(id))
		seen += 1
		if p and p.one then
			table.insert(ones, id)
		end
	end
	local n = 0
	for _ in pairs(Rc.Posts) do
		n += 1
	end
	check(seen == n and Rc.Posts.auto ~= nil, "CR2: PostOrder lists every post (and auto)")
	check(#ones == 2 and table.find(ones, "helm") and table.find(ones, "lookout"), "CR2: only Helmsman + Lookout are one-sailor posts")
	for _, m in ipairs({ "course", "island", "point", "circle", "stop" }) do
		check(type(Rc.Helm.Modes[m]) == "string", "CR2: helm mode " .. m)
	end
	check(Rc.Helm.Orbit > 0 and Rc.Helm.OrbitFind > Rc.Helm.Orbit and Rc.Helm.Arrive > 0 and Rc.Helm.PointRange > 0, "CR2: helm numbers")
	check(Rc.Lookout.Range > Rc.Lookout.Near and Rc.Lookout.Every > 0 and Rc.Lookout.Repeat > Rc.Lookout.Every, "CR2: lookout numbers")
	check(Rc.Boarding.Reach > 0 and Rc.Boarding.Return > Rc.Boarding.Reach and Rc.Boarding.Every > 0 and Rc.Boarding.Walk > 0, "CR2: boarding numbers")
	check(Rc.IdealEvents.Boarding ~= nil, "CR2: Boarding deed")
	local kinds = 0
	for _ in pairs(Rc.Errands) do
		kinds += 1
	end
	check(kinds == #Rc.ErrandOrder, "CR3: ErrandOrder lists every errand")
	local c = { seed = 7, prof = "Carpenter", stars = 2, skill = 100, loyalty = 60 }
	for _, kind in ipairs(Rc.ErrandOrder) do
		local e = Rc.Errands[kind]
		check(e and type(e.label) == "string" and type(e.icon) == "string" and (e.loot or e.coins), "CR3: errand " .. kind)
		for _, l in ipairs(e and e.loot or {}) do
			check(IDB.Get(l.id) ~= nil and l.per > 0, "CR3: errand loot item " .. tostring(l.id))
		end
		if e and e.prof then
			check(Rc.Professions[e.prof] ~= nil, "CR3: errand job " .. e.prof)
		end
		for _, m in ipairs(Rc.ErrandTimes) do
			check(Rc.ErrandUnits(c, kind, m) > 0 and Rc.ErrandPreview(c, kind, m) ~= "", "CR3: errand " .. kind .. " " .. m .. " min")
			if kind == "scout" then
				check(type(e.chance[m]) == "number", "CR3: scout chance for " .. m .. " min")
			end
		end
	end
	check(Rc.ErrandUnits(c, "forage", 15) > Rc.ErrandUnits(c, "hunt", 15), "CR3: a fitting job brings more")
	check(Rc.ErrandUnits(c, "forage", 60) > Rc.ErrandUnits(c, "forage", 15), "CR3: longer errands bring more")
	local far = Isl.Route[#Isl.Route]
	check(far and not Ch.Known(far.id, {}, 1) and Ch.Known(far.id, {}, 1, { [far.id] = true }), "CR3: scouted islands count as charted")
	print("  crew orders CR2 / CR3:", errors == before)
end
-- 0.1.431: crew sailors fight like players (Services/CrewBody): every profession carries a player weapon type
do
	local before = errors
	local Rc = req(Shared.Config.Recruits)
	local Clips = req(Shared.Config.AnimClips)
	for _, prof in ipairs(Rc.ProfOrder) do
		local w = Rc.ProfWeapon[prof]
		check(w ~= nil, "crew weapon: none for " .. prof)
		local cfg = w and Clips.Weapons[w.type]
		check(cfg ~= nil and cfg.combo ~= nil and #cfg.combo >= 2, "crew weapon: no player combo for " .. prof)
		for _, c in ipairs(cfg and cfg.combo or {}) do
			check(Clips[c] ~= nil, "crew weapon: missing clip " .. c)
		end
		check(not w.ranged or (w.range or 0) > 10, "crew weapon: ranged " .. prof .. " needs a range")
		check(w.type ~= "Sword" or w.blade ~= nil, "crew weapon: a Sword needs a blade spec (" .. prof .. ")")
	end
	check(Rc.WeaponOf({ prof = "Nope" }) ~= nil, "crew weapon: unknown profession falls back")
	local F = Rc.Fight
	check(F and F.SkillEvery > 0 and F.SkillMult > 1 and F.DashSpeed > 1 and F.Holster > 0, "crew fight numbers")
	check((F.ClimbAt or 0) > 2.3, "crew climb clip only above the 2.3 auto step (0.1.453)")
	for _, c in ipairs({ "Hurt", "Parkour_Climb", "Loco_SprintStart", "Loco_Run" }) do
		check(Clips[c] ~= nil, "crew body: missing clip " .. c)
	end
	print("  crew fight like players (0.1.431):", errors == before)
end
-- 0.1.289 Ships v3 N6: crew loyalty (food + Ideals, no wages)
do
	local before = errors
	local Rc = req(Shared.Config.Recruits)
	local Recipes = req(Shared.Config.Recipes)
	local L = Rc.Loyalty
	check(L and L.Start > L.Desert and L.ContractStart > L.Desert and L.LegendStart > L.Desert and L.Hungry < 0 and L.Favorite > 0
		and L.Star[1] > 0 and L.Star[1] <= L.Star[2] and L.Star[2] <= L.Star[3], "N6: Recruits.Loyalty numbers")
	-- tiers: sorted high to low, Disloyal works for nothing, Desert sits at the Disloyal line
	local prev = math.huge
	for _, t in ipairs(Rc.LoyaltyTiers) do
		check(t.min < prev and typeof(t.color) == "Color3" and type(t.mood) == "string", "N6: tier " .. t.id)
		prev = t.min
	end
	check(Rc.LoyaltyTier(100).id == "Devoted" and Rc.LoyaltyTier(60).id == "Content" and Rc.LoyaltyTier(25).id == "Grumbling"
		and Rc.LoyaltyTier(0).id == "Disloyal" and Rc.LoyaltyTier(0).mult == 0, "N6: LoyaltyTier")
	check(Rc.LoyaltyTier(L.Desert).id ~= "Disloyal" and Rc.LoyaltyTier(L.Desert - 1).id == "Disloyal", "N6: Desert = the Disloyal line")
	-- effects follow the tier
	local base = { seed = 1, prof = "Gunner", stars = 3, skill = 100, trait = "Rower" }
	local function reload(v)
		local c = table.clone(base)
		c.loyalty = v
		return Rc.Effects(c).reload or 0
	end
	check(math.abs(reload(90) - reload(60) * 1.2) < 1e-9 and math.abs(reload(30) - reload(60) * 0.5) < 1e-9 and reload(5) == 0, "N6: Effects x tier mult")
	check(Rc.LoyaltyOf({ stars = 5 }) == L.LegendStart and Rc.LoyaltyOf({ stars = 2 }) == L.Start and Rc.LoyaltyOf({ loyalty = 140 }) == 100, "N6: LoyaltyOf defaults / clamp")
	check(Rc.Record({ seed = 3, name = "A", prof = "Cook", stars = 1 }).loyalty == L.Start, "N6: Record carries loyalty")
	-- Ideals: every deed names real Ideals, every Ideal has lines; seed picks are stable and valid
	for deed, ev in pairs(Rc.IdealEvents) do
		for ideal, d in pairs(ev) do
			check(Rc.Ideals[ideal] ~= nil and d ~= 0, "N6: deed " .. deed .. " -> " .. tostring(ideal))
		end
	end
	for _, id in ipairs(Rc.IdealOrder) do
		local i = Rc.Ideals[id]
		check(i and #i.yes > 0 and #i.no > 0 and i.like and i.hate and i.icon, "N6: Ideal " .. id)
	end
	local seen, favs = {}, {}
	for s = 1, 400 do
		local c = { seed = s * 7919 }
		local a = Rc.IdealOf(c)
		check(a == Rc.IdealOf(c), "N6: IdealOf stable")
		seen[a] = true
		local f = Rc.FavDish(c)
		check(Recipes.ById[f] ~= nil and Recipes.ById[f].tier ~= "Feast", "N6: FavDish is a cookable dish")
		favs[f] = true
	end
	local n = 0
	for _ in pairs(seen) do
		n += 1
	end
	check(n == #Rc.IdealOrder, "N6: all Ideals show up across seeds")
	print("  crew loyalty (N6):", errors == before)
end
-- 0.1.292 (owner): Sloop / Galleon x1.5 next to the characters, furniture keeps its size, old saves grow
do
	local before = errors
	local P = req(Shared.Config.ShipPresets)
	local Hull = req(Shared.Modules.ShipHull)
	local SM = req(Shared.Modules.ShipModel)
	local Parts = req(Shared.Config.ShipParts).Parts
	for _, id in ipairs({ "Sloop", "Galleon" }) do
		local new, old = P.ById[id].design, P.OldDesign(id)
		local nn, on = new.hull.nodes, old.hull.nodes
		local k = nn[#nn].z / on[#on].z
		check(math.abs(k - 1.5) < 0.01, "x1.5: " .. id .. " length x" .. k)
		local nw, ow, ndp, odp = 0, 0, 0, 0
		for _, n in ipairs(nn) do nw = math.max(nw, n.w); ndp = math.max(ndp, n.d) end
		for _, n in ipairs(on) do ow = math.max(ow, n.w); odp = math.max(odp, n.d) end
		check(nw / ow > 1.4 and nw / ow < 1.6 and ndp / odp > 1.4 and ndp / odp < 1.6, "x1.5: " .. id .. " beam / depth")
		-- furniture keeps its size: same sy / sz on bunks, stove, guns, helm, stairs; cabins are longer, not taller
		for _, it in ipairs(new.items) do
			if it.id == "Bunk" or it.id == "GalleyStove" or it.id == "Helm" or it.id == "Stairs" or (Parts[it.id] and Parts[it.id].cannon) then
				check((it.sy or 1) == 1 or it.id == "Stairs", "x1.5: " .. id .. " " .. it.id .. " keeps its height")
			end
			if it.id == "CaptainCabin" or it.id == "Quarters" then
				check((it.sy or 1) == 1 and (it.sz or 1) > 1.4, "x1.5: " .. id .. " " .. it.id .. " longer, same height")
			end
		end
		local mn, mx = SM.Bounds(new)
		check(SM.SizeClass(mx.Z - mn.Z) == id, "x1.5: " .. id .. " size class " .. SM.SizeClass(mx.Z - mn.Z))
		-- an untouched old save grows into the new preset (name, paint kept, the extra hull is a gift); a customised one stays
		local save = Hull.Clone(old)
		save.name, save.paint.hull = "My " .. id, "#1E1E24"
		save.paid = Hull.Cost(old)
		save.gift = {}
		local big = P.Grow(save)
		check(big ~= nil and big.name == "My " .. id and big.paint.hull == "#1E1E24" and big.hull.nodes[#big.hull.nodes].z == nn[#nn].z, "x1.5: an old " .. id .. " save grows")
		if big then
			local pay = Hull.Delta(Hull.Cost(big), big.paid, big.gift)
			local owe = 0
			for _, v in pairs(pay) do owe += math.max(0, v) end
			check(owe == 0, "x1.5: growing an old " .. id .. " bills nothing on SAVE")
			local clean = Hull.Sanitize(big, "None")
			check(clean and #Hull.Expand(clean) == #Hull.Expand(big), "x1.5: the grown " .. id .. " survives sanitize")
		end
		local stoveless = Hull.Clone(old)
		for i = #stoveless.items, 1, -1 do
			if stoveless.items[i].id == "GalleyStove" then table.remove(stoveless.items, i) end
		end
		check(P.Grow(stoveless) ~= nil, "x1.5: an old " .. id .. " bought before the stove (0.1.285) grows too")
		local custom = Hull.Clone(old)
		table.insert(custom.items, { id = "LightCannon", x = 4, y = 0, z = 10, r = 270, sx = 1, sy = 1, sz = 1 })
		check(P.Grow(custom) == nil, "x1.5: a customised old " .. id .. " (an extra gun) is left alone")
		-- 0.1.297 (owner): an older preset (before the H1 - H5 rooms: no Quarters / Stairs / Stove / Lantern / rails,
		-- one Bunk, a Barrel on deck; the owner's slot 2 Sloop) grows too
		local older = Hull.Clone(old)
		local drop = { Quarters = true, Stairs = true, GalleyStove = true, Lantern = true, Railing = true, RopeCoil = true, PlankBlock = true }
		local bunks = 0
		for i = #older.items, 1, -1 do
			local it = older.items[i]
			if it.id == "Bunk" then bunks += 1 end
			if drop[it.id] or (it.id == "Bunk" and bunks > 1) then table.remove(older.items, i) end
		end
		table.insert(older.items, { id = "Barrel", x = -2, y = 0, z = 12, r = 0, sx = 1, sy = 1, sz = 1 })
		local og = P.Grow(older)
		check(og ~= nil and og.hull.nodes[#og.hull.nodes].z == nn[#nn].z, "x1.5: an older (pre-0.1.280) " .. id .. " grows too")
		if og then
			local pay = Hull.Delta(Hull.Cost(og), og.paid, og.gift)
			local owe = 0
			for _, v in pairs(pay) do owe += math.max(0, v) end
			check(owe == 0, "x1.5: growing an older " .. id .. " bills nothing on SAVE")
		end
		check(P.Grow(Hull.Clone(new)) == nil, "x1.5: the new " .. id .. " does not grow again")
	end
	check(P.Grow(Hull.Clone(P.ById.Dinghy.design)) == nil, "x1.5: the Dinghy is not touched")
	check(Hull.Hold.Len == 10 and Hull.HoldLen(P.ById.Sloop.design.hull) == 15 and Hull.HoldLen(P.OldDesign("Sloop").hull) == 10, "x1.5: hold room length grows with the hull")
	check(SM.SizeClass(7) == "Dinghy" and SM.SizeClass(16) == "Sloop" and SM.SizeClass(24) == "Galleon", "x1.5: size classes (NPC 6 / 15-18 / 24-25 rows)")
	for sid, s in pairs(NPCShips.Ships) do
		check(s.length <= 7 or s.length >= 12, "x1.5: NPC " .. sid .. " sloop / galleon hulls are x1.5 (" .. s.length .. ")")
	end
	print("  sloop / galleon x1.5:", errors == before)
end
-- 0.1.296 (owner): sails a little wider than the hull, the Galleon faster than the Sloop, lower sails = easier turning
do
	local before = errors
	local P = req(Shared.Config.ShipPresets)
	local Hull = req(Shared.Modules.ShipHull)
	local sp = {}
	for _, id in ipairs({ "Sloop", "Galleon" }) do
		local d = P.ById[id].design
		local wMax = 0
		for _, nd in ipairs(d.hull.nodes) do wMax = math.max(wMax, nd.w) end
		local widest = 0
		for _, it in ipairs(d.items) do
			if Hull.IsMast(it.id) then
				local sail = Hull.SailUnit * it.sx
				widest = math.max(widest, sail)
				check(sail >= 2 * wMax * Hull.SailOver * Hull.SailMinOfMax - 0.6, "sails: " .. id .. " " .. it.id .. " sail is ship-sized (" .. sail .. ")")
				check(it.sx <= Hull.ScaleRule(it.id).max, "sails: " .. id .. " mast width within the scale limit")
			end
		end
		check(widest > 2 * wMax and widest < 2 * wMax * 1.25, string.format("sails: %s widest sail %.1f is a little wider than the beam %.1f", id, widest, 2 * wMax))
		local san = Hull.Sanitize(Hull.Clone(d), "None")
		for i, it in ipairs(d.items) do
			check(san.items[i] and math.abs((san.items[i].sx or 1) - (it.sx or 1)) < 0.01, "sails: " .. id .. " mast widths survive Sanitize")
		end
		sp[id] = ShipStats.Speed(ShipStats.Compute(d, 30), 1)
		-- a ship grown in 0.1.292 - 0.1.295 (masts at 1.8) gets the fitted sails, as a gift
		local mid = Hull.Clone(d)
		for _, it in ipairs(mid.items) do
			if Hull.IsMast(it.id) then it.sx = 1.8 end
		end
		mid.paid = Hull.Cost(mid)
		local g = P.Grow(mid)
		check(g ~= nil, "sails: a 0.1.292 " .. id .. " gets the wider sails")
		if g then
			for i, it in ipairs(g.items) do
				check(math.abs((it.sx or 1) - (d.items[i].sx or 1)) < 0.01, "sails: the widened " .. id .. " matches the preset")
			end
			local pay = Hull.Delta(Hull.Cost(g), g.paid, g.gift)
			local owe = 0
			for _, v in pairs(pay) do owe += math.max(0, v) end
			check(owe == 0, "sails: widening bills nothing on SAVE")
		end
	end
	check(sp.Galleon > sp.Sloop * 1.08, string.format("speed: Galleon %.1f faster than the Sloop %.1f", sp.Galleon, sp.Sloop))
	check(ShipStats.Speed(ShipStats.Compute(P.ById.Dinghy.design, 2), 1) > 60, "speed: the Dinghy keeps its pace (hull speed only adds)")
	local C = GameConfig.Ship
	check(C.ReefTurn >= 1 and C.TurnMinGrip > 0.35 and C.TurnGripSpeed < 40, "turn: lower sails turn easier (ReefTurn) and the rudder bites at low speed")
	print(string.format("  sails / speed / turn (0.1.296): %s  Sloop %.1f  Galleon %.1f", tostring(errors == before), sp.Sloop, sp.Galleon))
end
-- 0.1.293 Ships v3 N7: crew combos, mutiny, consort fleet loyalty
do
	local before = errors
	local Rc = req(Shared.Config.Recruits)
	for _, id in ipairs(Rc.ComboOrder) do
		local c = Rc.Combos[id]
		check(c and Rc.Professions[c.prof] and c.cd >= 60 and c.cd <= 90 and c.name and c.desc and c.icon, "N7: combo " .. id)
	end
	local profs = {}
	for _, id in ipairs(Rc.ComboOrder) do
		profs[Rc.Combos[id].prof] = true
	end
	for _, p in ipairs(Rc.ProfOrder) do
		check(profs[p], "N7: every job has a combo (" .. p .. ")")
	end
	check(Rc.Combos.Ramming.speed == 1.8 and Rc.Combos.Brace.cut == 0.5 and Rc.Combos.HotMeal.heal == 0.25, "N7: combo numbers from the plan")
	check(Rc.CoverMe.cd == 45, "N7: Cover Me cooldown 45 s")
	local M = Rc.Mutiny
	check(M.PurseShare == 0.5, "N7: a lost mutiny costs half the ship purse (owner)")
	check(M.QuellLoyalty >= Rc.Loyalty.Desert and M.WinLoyalty >= Rc.Loyalty.Desert, "N7: quelled / beaten mutineers do not desert at once")
	check(M.QuellBase + 60 * M.QuellPerWil <= M.QuellMax and M.QuellMax < 1, "N7: Quell is a roll, never certain")
	local F = Rc.Fleet
	check(F.Betray < F.Warn and F.Desert < F.Warn and F.Start > F.Warn, "N7: fleet thresholds in order")
	local inst, ideals = 0, {}
	for s = 1, 500 do
		local seed = s * 104729
		check(Rc.FleetIdeal(seed) == Rc.FleetIdeal(seed) and Rc.Ideals[Rc.FleetIdeal(seed)] ~= nil, "N7: FleetIdeal stable + valid")
		check(Rc.FleetInstigator(seed) == Rc.FleetInstigator(seed), "N7: FleetInstigator stable")
		check(string.sub(Rc.FleetCaptain(seed), 1, 6) == "Capt. ", "N7: captain name")
		ideals[Rc.FleetIdeal(seed)] = true
		inst += Rc.FleetInstigator(seed) and 1 or 0
	end
	check(inst > 100 and inst < 200, "N7: about 30% of consort captains are instigators (" .. inst .. "/500)")
	local n = 0
	for _ in pairs(ideals) do
		n += 1
	end
	check(n == #Rc.IdealOrder, "N7: every Ideal among fleet captains")
	print("  combos / mutiny / fleet (N7):", errors == before)
end
-- R6 L5 (0.1.298) Living World: gates on real islands, the barring rule, shanty songs, chatter topics + lines
do
	local before = errors
	local LWc = req(Shared.Config.LivingWorld)
	local IslC = req(Shared.Config.Islands)
	local Fac = req(Shared.Config.Factions)
	for _, g in ipairs(LWc.Gates) do
		check(IslC.ById[g.island] ~= nil, "LivingWorld gate " .. tostring(g.id) .. ": island " .. tostring(g.island) .. " does not exist")
		check(Fac.Info[g.faction] ~= nil, "LivingWorld gate " .. tostring(g.id) .. ": faction " .. tostring(g.faction))
		check(g.width > 4 and g.height > 4 and g.guard and type(g.guard.name) == "string", "LivingWorld gate " .. tostring(g.id) .. ": size / guard")
	end
	local B = LWc.GateBarred
	check(B({}) == nil, "gate: a neutral player by day passes")
	check(B({ night = true }) == "night", "gate: a neutral player at night is shut out")
	check(B({ night = true, tier = 1 }) == nil, "gate: Friendly passes at night")
	check(B({ night = true, member = true }) == nil, "gate: the gate's own faction passes at night")
	check(B({ wanted = true, tier = 2 }) == "wanted", "gate: wanted beats standing")
	check(B({ wanted = true, member = true }) == nil, "gate: own faction is never turned away")
	check(B({ tier = -1 }) == "hostile", "gate: Hostile is shut out by day")
	for reason in pairs({ wanted = 1, hostile = 1, night = 1, open = 1 }) do
		check(type(LWc.GateLines[reason]) == "table" and #LWc.GateLines[reason] > 0, "gate lines: " .. reason)
	end
	check(#LWc.Shanty.Songs >= 3, "shanty: songs")
	for _, s in ipairs(LWc.Shanty.Songs) do
		check(type(s.name) == "string" and #s.lines >= 2, "shanty song lines: " .. tostring(s.name))
	end
	local Snd = req(Shared.Config.Sounds)
	check(Snd[LWc.Shanty.Music] ~= nil, "shanty music is in Config/Sounds")
	-- 0.1.329 sound system: ids are "" (built-in fallback), a real rbxassetid, or the "rbxassetid://0" placeholder
	-- the owner fills from docs/Sound-Keywords.md; every placeholder says what to search for (`use` 2D / 3D)
	for key, def in pairs(Snd) do
		if type(def) == "table" then
			local id = def.id or ""
			check(id == "" or string.match(id, "^rbxassetid://%d+$") ~= nil, "sound id format: " .. key .. " = " .. tostring(id))
			if id == "rbxassetid://0" then
				check(def.use == "2D" or def.use == "3D", "placeholder sound has use 2D/3D: " .. key)
			end
		end
	end
	for _, key in ipairs({ "ParryClash", "FruitCharge", "FireRelease", "IceRelease", "LightningRelease", "LightRelease", "GroundSlam", "Dash", "SkyStep", "FruitEat" }) do
		check(Snd[key] ~= nil, "sound key exists: " .. key)
	end
	local topics = {}
	for _, o in ipairs({ { enemy = true }, { hpShare = 0.2 }, { storm = 0.8 }, { morale = 10 }, { nearLand = true }, { night = true }, {} }) do
		for _, roll in ipairs({ 0.1, 0.9 }) do
			local t = LWc.Topic(o, roll)
			check(type(LWc.Talk[t]) == "table" and #LWc.Talk[t] > 0, "chatter topic has lines: " .. tostring(t))
			topics[t] = true
		end
	end
	check(LWc.Topic({ enemy = true, storm = 1 }) == "Enemy", "chatter: enemy talk comes first")
	for fac, set in pairs(LWc.NpcTalk) do
		check(#set.Idle > 0 and #set.Battle > 0, "npc chatter lines: " .. fac)
	end
	for topic, lines in pairs(LWc.Talk) do
		for _, l in ipairs(lines) do
			check(type(l[1]) == "string" and #l <= 2, "chatter line shape: " .. topic)
		end
	end
	print("  living world L5 (gates / shanty / chatter):", errors == before)
end
-- 0.1.327-remake: monsters back off facing the player (MobBrain face lock + step-back clip)
do
	local before = errors
	local BS = GameConfig.MobAI.BackStep
	check(BS and BS.Speed > 0 and BS.Speed < 1 and BS.Time > 0 and BS.Hold >= 0 and BS.Turn > 0, "BackStep numbers")
	local Clips = req(Shared.Config.AnimClips)
	local sb = Clips.Mon_StepBack
	check(sb and sb.rig == "Mon" and sb.loop == true and sb.priority == Clips.Mon_Walk.priority, "Mon_StepBack: a Mon movement loop like Mon_Walk")
	check(sb and sb.keys[#sb.keys].t == sb.length, "Mon_StepBack: last key at its length (seamless loop)")
	check(Clips.Loco_Back ~= nil and Clips.Loco_Back.rig == "R15", "Loco_Back (R15 mobs backpedal)")
	local brainSrc = place:GetService("ServerScriptService"):FindFirstChild("MobBrain", true).Source
	check(string.find(brainSrc, "function B.FaceLock", 1, true) ~= nil and string.find(brainSrc, "AutoRotate = true", 1, true) ~= nil, "MobBrain face lock gives AutoRotate back")
	print("  back-off facing the player (0.1.327):", errors == before)
end
-- 0.1.365-remake: frontal-box hitboxes + skill archetypes (Config/Hitboxes, Modules/Hitbox)
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
do
	local before = errors
	local HB = req(Shared.Config.Hitboxes)
	local Hit = req(Shared.Modules.Hitbox)
	local C = req(Shared.Config.Classes)
	local body = Vector3.new(2, 5, 1.5) -- a man-sized body box
	local function hits(wType, at)
		local size = HB.Weapon[wType] + HB.Slack
		local cf = Hit.Front(Vector3.zero, Vector3.new(0, 0, -1), size, HB.Back)
		return Hit.BoxBox(cf, size, CFrame.new(at), body)
	end
	check(hits("Fists", Vector3.new(0, 0, -6)), "fists hit a body 6 studs in front")
	check(not hits("Fists", Vector3.new(0, 0, 4)), "fists never hit behind")
	check(not hits("Sword", Vector3.new(0, 0, 4)), "sword never hits behind")
	check(not hits("Fists", Vector3.new(5, 0, -4)), "fists are narrow: 5 studs to the side is a miss")
	check(hits("Sword", Vector3.new(5, 0, -4)), "a sword sweeps wide: 5 studs to the side is a hit")
	check(not hits("Fists", Vector3.new(0, 0, -12)), "fists are short: 12 studs ahead is a miss")
	check(hits("Sword", Vector3.new(0, 0, -11)), "a sword reaches 11 studs ahead")
	check(hits("Fists", Vector3.new(0, 0, -0.5)), "a body hugging you is hit")
	-- a huge boss: its body box is close although its root is 20 studs up
	check(hits("Fists", Vector3.new(0, 10, -8)) == false and Hit.BoxBox(Hit.Front(Vector3.zero, Vector3.new(0, 0, -1), HB.Weapon.Fists, HB.Back), HB.Weapon.Fists, CFrame.new(0, 12, -12), Vector3.new(20, 40, 20)), "the box meets a big boss body, not its root")
	for w, s in pairs(HB.Weapon) do
		check(s.X > 0 and s.Y > 0 and s.Z > 0, "weapon box size: " .. w)
	end
	check(HB.Weapon.Fists.X < HB.Weapon.Sword.X and HB.Weapon.Fists.Z < HB.Weapon.Sword.Z, "fists narrow + short, swords wide + long")
	-- every damage skill maps onto an archetype; hold skills are Channeling with sane numbers
	local n = 0
	for id, sk in pairs(C.SkillById) do
		if sk.kind == "Melee" or sk.kind == "Ranged" or sk.kind == "Dash" or sk.kind == "AoE" or sk.kind == "GroundAoE" or sk.kind == "Channel" then
			check(HB.Archetype(sk) ~= nil, "skill has an archetype: " .. id)
			n += 1
		end
		if sk.hold then
			local h = HB.HoldOf(sk)
			check(HB.Archetype(sk) == "Channeling" and h.tick >= 0.05 and h.max >= 1 and h.max <= 6 and h.sp >= 0, "hold numbers: " .. id)
		end
	end
	check(n > 20, "archetype skills found: " .. n)
	check(C.SkillById.JabRush.hold ~= nil and C.SkillById.F_BounceGatling.hold ~= nil, "Jab Rush + Bounce Gatling are hold skills")
	check(C.SkillById.F_BounceGatling.pumped.hold.tick < HB.HoldOf(C.SkillById.F_BounceGatling).tick, "Gear 2 speeds the gatling tick up")
	local ff = C.SkillById.F_FireFist
	check(ff.range == 55 and ff.width == 9 and ff.fade == 10, "Blaze Fist: 55 studs, 9 wide, fades over the last 10")
	-- 0.1.366 Bounce v2 (owner 11 Dec 2026): exactly 5 moves + the Gear skill, names from Config/Bounce, Balloon gone
	do
		local BC = req(Shared.Config.Bounce)
		local SN = req(Shared.Config.StoryNames)
		local Fr = req(Shared.Config.Fruits)
		local ids = {}
		for _, s in ipairs(Fr.ById.Bounce.skills) do
			table.insert(ids, s.id)
		end
		check(table.concat(ids, ",") == "F_StretchPistol,F_BounceGatling,F_RecoilCannon,F_BounceAxe,F_GearUp,F_BounceRifle", "Bounce v2 kit order: " .. table.concat(ids, ","))
		for _, m in ipairs(BC.Moves) do
			check(C.SkillById[m.id] ~= nil and C.SkillById[m.id].name == BC.Names[m.key], "Bounce move name from Config/Bounce: " .. m.id)
			-- 0.1.368: Config/StoryNames (owner 11 Dec 2026) turns them into "Gomu Gomu no <move>", Jet / Gigant in Gear 2 / 3
			if SN.On then
				local mv = SN.BounceMoves[m.key]
				check(BC.Names[m.key] == "Gomu Gomu no " .. mv and BC.NameOf(m.id, "Gear2") == "Gomu Gomu no Jet " .. mv and BC.NameOf(m.id, "Gear3") == "Gomu Gomu no Gigant " .. mv, "Gomu Gomu name + Jet / Gigant: " .. m.id)
			else
				check(BC.NameOf(m.id, "Gear2") == "Gear 2: " .. BC.Names.Short[m.key] and BC.NameOf(m.id, "Gear3") == "Gear 3: " .. BC.Names.Short[m.key], "Gear name prefix: " .. m.id)
			end
			check(BC.Gear3.Limbs[m.id] ~= nil, "Gear 3 giant limb listed: " .. m.id)
		end
		check(C.SkillById.F_BalloonBody == nil, "Balloon Body left the kit")
		check(C.SkillById.F_RecoilCannon.pumped and C.SkillById.F_RecoilCannon.pumped.rush == true, "Gear 2 Bazooka rushes")
		check(C.SkillById.F_BounceRifle.range > C.SkillById.F_StretchPistol.range and C.SkillById.F_BounceRifle.pierce, "Rifle: longer than Pistol, pierces")
		local banned = { "gomu", "gigant", "soru", "jet ", "hiken", "mera" }
		local function clean(text)
			text = string.lower(tostring(text or ""))
			for _, w in ipairs(banned) do
				if string.find(text, w, 1, true) then
					return false
				end
			end
			return true
		end
		-- the source names show only through Config/StoryNames (owner 11 Dec 2026): the descs never carry them, and the
		-- names carry them only while StoryNames is on (S.On = false = the plain rollback names)
		for _, s in ipairs(Fr.ById.Bounce.skills) do
			check(clean(s.desc) and (SN.On or clean(s.name)), "IP-safe Bounce text: " .. s.id)
		end
		if not SN.On then
			for k, v in pairs(BC.Names) do
				check(clean(v), "IP-safe Bounce name: " .. k)
			end
		end
		-- 0.1.372 grab passive names: plain in Config/Bounce, the source names through StoryNames (S.On)
		for _, k in ipairs({ "Rocket", "Pachinko", "Cannonball", "Gear2Dash", "Gear5Fruit" }) do
			check(type(BC.Names[k]) == "string" and BC.Names[k] ~= "", "Bounce name set: " .. k)
		end
		if SN.On then
			check(BC.Names.Rocket == "Gomu Gomu no Rocket" and BC.Names.Pachinko == "Gomu Gomu no Pachinko" and BC.Names.Cannonball == "Gomu Gomu no Gigant Cannonball" and BC.Names.Gear2Dash == "Soru" and BC.Names.Gear5Fruit == "Hito Hito no Mi, Model: Nika", "Rocket / Pachinko / Cannonball / Soru / Nika story names")
		end
		-- the save migration: a Balloon unlock becomes the Axe, its Skill Tree points come back
		local svc = place:GetService("ServerScriptService"):FindFirstChild("FruitService", true)
		local ok, FSv = pcall(function()
			local stub = { Handle = function() end, Push = function() end, FX = function() end, AfterHandle = function() end }
			-- Players / CollectionService stand-ins: the service hooks events at load (only Migrate is exercised)
			local sigs = setmetatable({}, { __index = function(_, k)
				if k == "GetPlayers" or k == "GetTagged" then
					return function() return {} end
				end
				return { Connect = function() end }
			end })
			local fakeGame = setmetatable({ GetService = function(_, n)
				if n == "Players" or n == "CollectionService" or n == "RunService" then return sigs end
				return place:GetService(n)
			end }, { __index = function(_, k) return place[k] end })
			local env = setmetatable({ script = svc, game = fakeGame, require = function(m)
				if m.Name == "Net" then return stub end
				return req(m)
			end }, { __index = getfenv() })
			return luau.load(svc.Source, { debugName = "FruitService", environment = env })()
		end)
		check(ok, "FruitService does not load offline: " .. tostring(FSv))
		if ok then
			local p = { fruit = { id = "Bounce", v = 3, mastery = 60, spent = 5, keep = { F_BalloonBody = true }, nodes = { F_BalloonBody = { M = true, A = true }, F_StretchPistol = { A = true } } } }
			FSv.Migrate(p)
			local f = p.fruit
			check(f.v == Fr.Mastery.SaveVersion and f.keep.F_BounceAxe == true and f.keep.F_BalloonBody == nil, "Bounce v2 migration: Balloon keep -> Axe")
			check(f.nodes.F_BalloonBody == nil and f.nodes.F_StretchPistol.A == true and f.spent == 2, "Bounce v2 migration: Balloon nodes refunded (" .. tostring(f.spent) .. ")")
			local again = table.clone(f)
			FSv.Migrate(p)
			check(p.fruit.spent == again.spent, "Bounce v2 migration runs once")
			local other = { fruit = { id = "Blaze", v = 3, mastery = 10, keep = { Space = true } } }
			FSv.Migrate(other)
			check(other.fruit.v == Fr.Mastery.SaveVersion and other.fruit.keep.Space == true, "other fruits only get the version bump")
		end
	end
	print("  frontal hitboxes + skill archetypes (0.1.365):", errors == before)
end
-- 0.1.397-remake: Marines hunt a Relic Seeker on sight (Config/Origins RelicSeeker.hunt, Services/HuntService)
do
	local before = errors
	local Origins = req(Shared.Config.Origins)
	local Fac = req(Shared.Config.Factions)
	local LW = req(Shared.Config.LivingWorld)
	local hunted = 0
	for id, o in pairs(Origins.List) do
		local h = o.hunt
		if h then
			hunted += 1
			check(Fac.Info[h.faction] ~= nil, "hunt faction exists: " .. id)
			check(type(h.homeSafeUntil) == "number" and type(h.levelGap) == "number" and type(h.pardonTier) == "number" and h.spottedFor > 0, "hunt numbers: " .. id)
			check(#h.heat >= 1 and h.heat[1].from == 1, "hunt heat starts at Lv.1: " .. id)
			for i, row in ipairs(h.heat) do
				check(row.sight >= 1 and row.lose > 0 and row.ship >= 1 and type(row.name) == "string", "hunt heat row " .. i .. ": " .. id)
				if i > 1 then
					local prev = h.heat[i - 1]
					check(row.from > prev.from and row.sight >= prev.sight and row.lose >= prev.lose, "hunt heat grows with level: " .. id)
				end
			end
			check(#h.shouts > 0 and #h.lost > 0, "hunt lines: " .. id)
			check(Islands.ById[o.island] ~= nil and Islands.ById[o.island].origin == id, "hunt home island: " .. id)
			check(string.find(o.limit, "HUNTED", 1, true) ~= nil, "the Origin card states the hunt: " .. id)
			local hunters = 0
			for _, f in pairs(Fac.Of) do
				if f == h.faction then
					hunters += 1
				end
			end
			check(hunters > 0, "the hunt faction has land fighters: " .. id)
		end
	end
	check(Origins.List.RelicSeeker.hunt ~= nil and hunted == 1, "only the Relic Seeker is hunted")
	check(LW.GateBarred({ hunted = true }) == "hunted" and LW.GateBarred({ hunted = true, member = true }) == nil, "gates bar the hunted (not members)")
	check(LW.GateLines.hunted ~= nil and #LW.GateLines.hunted > 0, "gate lines for the hunted")
	print("  Relic Seeker hunt (0.1.397):", errors == before)
end
-- 0.1.433 global Power board: the service loads offline (no DataStores = this server only) and merges right
do
	local before = errors
	local SSS = place:GetService("ServerScriptService")
	local svc = SSS:FindFirstChild("PowerBoardService", true)
	check(svc ~= nil, "PowerBoardService exists")
	local ok, PB = pcall(function()
		local stubs = {
			RunService = { IsStudio = function() return true end },
			DataStoreService = { GetOrderedDataStore = function() error("403 Studio access to API Services off") end },
			Players = { GetPlayers = function() return {} end },
		}
		local fakeGame = setmetatable({ GetService = function(_, n) return stubs[n] or place:GetService(n) end,
			BindToClose = function() end }, { __index = place })
		local env = setmetatable({ script = svc, game = fakeGame, Vector3 = roblox.Vector3, Color3 = roblox.Color3,
			require = function(m)
				if m.Name == "Net" then return { Handle = function() end, PushAll = function() end } end
				return req(m)
			end }, { __index = getfenv() })
		return luau.load(svc.Source, { debugName = "PowerBoardService", environment = env })()
	end)
	check(ok, "PowerBoardService does not load offline: " .. tostring(PB))
	if ok then
		check(GameConfig.PowerBoardStore and string.find(GameConfig.PowerBoardStore, "_r1$") ~= nil, "Power board store is a remake (_r1) store")
		local m = PB.Merge({ { u = 1, p = 50 }, { u = 2, p = 40 }, { u = 3, p = 40 } }, { [2] = 60, [9] = 45, [3] = 10 })
		check(#m == 4, "merge keeps one row per player")
		check(m[1].u == 2 and m[1].p == 60, "a live player's higher Power wins")
		check(m[2].u == 1 and m[3].u == 9 and m[4].u == 3 and m[4].p == 40, "merge sorts best first, a lower live value never lowers the stored best")
		local t = PB.Merge({ { u = 7, p = 5 }, { u = 4, p = 5 } }, {})
		check(t[1].u == 4, "ties go to the lower UserId")
		local v = PB.View()
		check(v.global == false and #v.rows == 0, "no DataStores: an empty in-server list, not an error")
		check(PB.Show == 50 and PB.FetchTop >= PB.Show, "board shows 50, fetches at least that many")
	end
	print("  global Power board (0.1.433):", errors == before)
end
-- 0.1.470 trees: config sane, Logs (item Wood) stand in for missing Patch Planks, the service + client exist
do
	local before = errors
	local T = GameConfig.Trees
	check(T and T.Kinds.BroadTree and T.Kinds.Pine and T.Kinds.Palm, "tree kinds")
	check(T.HpMin >= 1 and T.HpMax >= T.HpMin and T.HpPerChop > 0 and T.SkillChop >= T.M1Chop and T.M1Chop >= 0, "tree HP / chops")
	check(T.Respawn > 0 and T.HitGap > 0 and T.DailyLogs > 0 and T.Cell >= 16, "tree timers / cap / grid")
	check(T.LogsSmall[1] >= 1 and T.LogsSmall[2] >= T.LogsSmall[1] and T.LogsBig[2] <= 3 and T.LogsBig[1] >= 1, "1-3 logs per tree")
	local wood = ItemDB.Get("Wood")
	check(wood and wood.kind == "Material" and wood.name == "Log" and wood.stack, "Log = the Wood material item")
	local SD = req(Shared.Modules.ShipDamage)
	local function have(n)
		return function(id)
			return id == "PatchPlanks" and n or 0
		end
	end
	local a = SD.RepairCost("Hull", nil, have(5))
	check(a.PatchPlanks == 1 and a.Wood == nil, "planks used when you have them")
	local b = SD.RepairCost("Helm", nil, have(0))
	check(b.PatchPlanks == nil and b.Wood == 2 * SD.WoodPerPlank, "logs stand in for missing planks")
	check(SD.RepairCost("Gun", "LongGun").Wood == 1 and SD.RepairCost("Gun", "LongGun").IronIngot == 1, "gun fix takes a log (+ ingot for heavy guns)")
	check(SD.RepairCost("Hull").PatchPlanks == 1, "no count = the plain cost")
	local sw = GameConfig.Ship.SinkRepairWood
	check(sw and sw.Min >= 1 and sw.Max >= sw.Min and sw.LogBeli > 0, "sunk repair takes logs")
	local SSS = place:GetService("ServerScriptService")
	check(SSS:FindFirstChild("TreeService", true) ~= nil, "TreeService exists")
	local SP = place:GetService("StarterPlayer")
	check(SP:FindFirstChild("Trees", true) ~= nil, "client Trees controller exists")
	print("  trees + logs (0.1.470):", errors == before)
end
-- 0.1.476 Brief A (owner 19 Dec 2026): East Blue through StoryNames, Chief Harrow Brine, no "Navy" in player text
do
	local before = errors
	local SN = req(Shared.Config.StoryNames)
	if SN.On then
		check(SN.Text("sail the Azure East") == "sail the East Blue", "Azure East -> East Blue (StoryNames phrase)")
	end
	local OC = req(Shared.Config.OriginChapters)
	local seen = {}
	local function scan(t)
		if seen[t] then return end
		seen[t] = true
		for _, v in pairs(t) do
			if type(v) == "string" then
				check(not v:find("Harrow Vane"), "no Chief Harrow Vane left: " .. v:sub(1, 40))
				check(not v:find("%f[%w]Navy%f[%W]"), "no Navy in player text: " .. v:sub(1, 40))
			elseif type(v) == "table" then
				scan(v)
			end
		end
	end
	scan(OC)
	check(ItemDB.Get("RumholdEarring").desc:find("Harrow Brine") ~= nil, "earring desc names Chief Harrow Brine")
	print("  naming debt (0.1.476):", errors == before)
end
print(errors == 0 and "ALL CHECKS PASSED" or ("ERRORS: " .. errors))
if errors > 0 then
	process.exit(1)
end
