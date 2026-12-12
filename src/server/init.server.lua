-- Server bootstrap: require every service, then Init -> Start in order
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)

local Services = script.Services
local registry = {
	WorldBuilder = require(script.World.WorldBuilder),
}
local order = {
	"AssetService",
	"DataService",
	"PlayerService",
	"OriginService",
	"StyleService", -- 0.1.437: style trainers teach fighting styles (Config/Styles)
	"MasteryService",
	"TalentService",
	"InventoryService",
	"CookService",
	"CombatService",
	"TreeService", -- 0.1.470: trees fall to hits, drop Logs (GameConfig.Trees)
	"KnockdownService",
	"HitStunService", -- 0.1.436: short stun on a landed blow (diminishing, poise break)
	"ExecuteService", -- 0.1.436: carry (V) + execute (B) downed players, per-weapon execute animations (Config/Executions)
	"GuardService",
	"MoveGuard",
	"WeaponService",
	"MonsterService",
	"PartyService",
	"PvPService",
	"RepService",
	"BossService",
	"SecretBossService", -- 0.1.417: secret duel bosses (Config/SecretBosses), e.g. the Peerless Hawk at Baratie
	"DungeonService",
	"GuildService",
	"GuildWarService",
	"ShipyardService",
	"ShipService",
	"ShipLifeService", -- R6 L5 (0.1.298): shanties + crew chatter aboard (Config/LivingWorld)
	"SeaBeastService", -- Sea Beasts v2: Doldrums boss beasts (Config/SeaBeasts)
	"RecruitService",
	"SeaEventService",
	"ShipHomeService", -- 0.1.281 Ship Home H3: the Treasure Chest in a Captain's Cabin (+ spill when sunk)
	"CoastBatteryService", -- O8: fort guns of Bastion Rock / Shackle Reef shell unwelcome ships (Config/CoastBatteries)
	"TownGateService", -- R6 L5 (0.1.298): guards shut walled towns' gates at night / to wanted players (Config/LivingWorld)
	"RangeService", -- 0.1.178: the Firing Drill target shooting on Navy Branch 167 (Config/FiringRange)
	"BountyService",
	"MarketService",
	"QuestService",
	"ChestService",
	"FruitService",
	"TokiService",
	"StatusService", -- Ships v3 N1 (0.1.263): Burn / Poison / Bleed / Blind on players (Shared/Modules/Status)
	"PearlService",
	"StoreService",
	"PetService",
	"ProgressService",
	"TitleService",
	"WorldFirstService",
	"PowerBoardService", -- 0.1.433: global all-time TOP 50 POWER board (OrderedDataStore)
	"LegendService",
	"OriginChapterService", -- O4 / O6 (0.1.298): chapters 2 + 3 of each Origin's story (Config/OriginChapters)
	"VeteranService", -- U3 (0.1.105): monsters that took a player down + the Red Tide
	"AffinityService", -- U4 (0.1.110): Island Affinity (Config/Affinity)
	"IslandEventService", -- U5: raids on islands + NPCs who remember you (Config/IslandEvents)
	"EchoConchService", -- U5: the Echo Conch (whispers + remote shop, Config/EchoConch)
	"NpcTalkService", -- U7: NPC offers, bar rumors, the Informant + treasure digs (Config/NpcTalk)
	"WelcomeService", -- O7: outsiders landing on Rumhold / Bastion Rock meet a gang (Config/Welcome)
	"TutorialService", -- C3 (0.1.219): the Tutorial on the Origin islands (Config/Tutorial)
	"MarineService",
	"HuntService", -- 0.1.397: Marines hunt a Relic Seeker on sight (Config/Origins RelicSeeker.hunt)
	"WallWardService", -- the Crimson Wall Ward (Config/Council WallWard, docs/Plan-Council.md sec 7)
	"CouncilService", -- 0.1.129: the Tidecrown Sovereign + the Elder Tides (Config/Council, docs/Plan-Council.md)
}
for _, name in ipairs(order) do
	registry[name] = require(Services[name])
end

Net.Get("Request") -- creates remotes
local t0 = os.clock()
registry.WorldBuilder.Init(registry)
print(string.format("[GrandVoyage] world built in %.2fs", os.clock() - t0))
for _, name in ipairs(order) do
	registry[name].Init(registry)
end
Net.StartServer()
-- 0.1.282: yield after every Start. Studio's script timeout counts one non-yielding run of this thread, and the Start
-- chain of ~50 services never yielded: with a big world (rebuilt at Play) it ran out of time after RecruitService, so
-- every later service (SeaEventService, CoastBatteryService, QuestService, ChestService, ...) never started.
for _, name in ipairs(order) do
	local t = os.clock()
	local ok, err = pcall(registry[name].Start)
	if not ok then
		warn("[GrandVoyage] " .. name .. ".Start failed: " .. tostring(err))
	end
	local dt = os.clock() - t
	if dt > 1 then
		print(string.format("[GrandVoyage] %s.Start took %.1fs", name, dt))
	end
	task.wait()
end
print("[GrandVoyage] server ready  v" .. require(ReplicatedStorage.Shared.Config.GameConfig).Version)
