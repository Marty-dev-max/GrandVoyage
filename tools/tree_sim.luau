-- Headless check of Services/TreeService (0.1.470): index a fake tree, chop it with boxes / zones until it falls,
-- check stump, hidden parts, log count, daily cap, regrow. Stubs stand in for the engine services Lune lacks.
-- lune run tools/tree_sim.luau build/GrandVoyage.rbxlx
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")
local task = require("@lune/task")

local place = roblox.deserializePlace(fs.readFile(process.args[1] or "build/GrandVoyage.rbxlx"))
local RS = place:GetService("ReplicatedStorage")
local SSS = place:GetService("ServerScriptService")
local V3, CF = roblox.Vector3, roblox.CFrame
-- Lune's CFrame.lookAt is wrong (CLAUDE.md): nothing here uses it
local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] then
		return cache[key]
	end
	local env = setmetatable({ script = mod, require = req, game = place, Vector3 = V3, Vector2 = roblox.Vector2,
		Color3 = roblox.Color3, CFrame = CF, UDim2 = roblox.UDim2, Enum = roblox.Enum, Instance = roblox.Instance }, { __index = getfenv() })
	local r = luau.load(mod.Source, { debugName = key, environment = env })()
	cache[key] = r
	return r
end

local errors = 0
local function check(ok, what)
	if not ok then
		errors += 1
		print("  FAIL: " .. what)
	end
end

local fxLog, pushes, notes = {}, {}, {}
local tagged = { EnvProp = {}, LogDrop = {} }
local heart
local clock = 1000
local delayed = {}
local function signal()
	return { Connect = function() return { Disconnect = function() end } end }
end
local ws = place:GetService("Workspace")
local world = ws:FindFirstChild("World") or roblox.Instance.new("Folder")
world.Name = "World"
world.Parent = ws
local stubs = {
	Players = { GetPlayers = function() return {} end, PlayerRemoving = signal() },
	CollectionService = {
		GetTagged = function(_, t) return tagged[t] or {} end,
		AddTag = function(_, inst, t)
			tagged[t] = tagged[t] or {}
			table.insert(tagged[t], inst)
		end,
		GetInstanceAddedSignal = function() return signal() end,
		GetInstanceRemovedSignal = function() return signal() end,
	},
	RunService = { Heartbeat = { Connect = function(_, fn) heart = fn end } },
	ReplicatedStorage = setmetatable({ GetAttribute = function() return true end }, { __index = RS }),
}
local fakeGame = setmetatable({ GetService = function(_, n) return stubs[n] or place:GetService(n) end }, { __index = place })
local fakeTask = {
	wait = function() end,
	spawn = function(fn, ...) fn(...) end,
	defer = function(fn, ...) fn(...) end,
	delay = function(t, fn, ...) table.insert(delayed, { t = t, fn = fn, args = { ... } }) end,
}
local fakeOs = setmetatable({ clock = function() return clock end }, { __index = os })
local svc = SSS:FindFirstChild("TreeService", true)
local TS = luau.load(svc.Source, { debugName = "TreeService", environment = setmetatable({
	script = svc, game = fakeGame, workspace = ws, task = fakeTask, os = fakeOs,
	Vector3 = V3, Vector2 = roblox.Vector2, Color3 = roblox.Color3, CFrame = CF, Enum = roblox.Enum,
	Instance = roblox.Instance, PhysicalProperties = { new = function() return nil end },
	require = function(m)
		if m.Name == "Net" then
			return {
				FX = function(kind, data) table.insert(fxLog, { kind = kind, data = data }) end,
				Push = function(pl, kind, data) table.insert(pushes, { pl = pl, kind = kind, data = data }) end,
			}
		end
		return req(m)
	end,
}, { __index = getfenv() }) })()

-- one fake player + profile
local player = { Name = "Tester", DisplayName = "Tester", UserId = 1, Parent = true }
local root = { Position = V3.new(0, 3, 6) }
local profile = { inventory = {} }
local given = 0
TS.Init({
	PlayerService = { Root = function() return root end, Notify = function(_, t) table.insert(notes, t) end },
	DataService = { Get = function() return profile end },
	InventoryService = { AddItem = function(_, id, q) given += q return id == "Wood" end },
	PvPService = { SafeZones = function() return { { center = roblox.Vector2.new(500, 500), radius = 40 } } end },
})

-- a tree: model tagged EnvProp, Kind BroadTree, Base at the origin, Height 16, a trunk collider + a crown
local function tree(at, h)
	local m = roblox.Instance.new("Model")
	m.Name = "BroadTree"
	m:SetAttribute("Kind", "BroadTree")
	m:SetAttribute("Base", at)
	m:SetAttribute("Height", h)
	local trunk = roblox.Instance.new("Part")
	trunk.Size = V3.new(1.6, 7, 1.6)
	trunk.CFrame = CF.new(at + V3.new(0, 3.5, 0))
	trunk.Transparency = 1
	trunk.CanCollide = true
	trunk:SetAttribute("Collider", true)
	trunk.Parent = m
	local crown = roblox.Instance.new("Part")
	crown.Size = V3.new(9, 9, 9)
	crown.CFrame = CF.new(at + V3.new(0, 9, 0))
	crown.CanCollide = false
	crown.Parent = m
	m.Parent = world
	table.insert(tagged.EnvProp, m)
	return m, trunk, crown
end
local m, trunk, crown = tree(V3.new(0, 0, 0), 16)
local safeTree = tree(V3.new(500, 0, 500), 16)
local landmark = tree(V3.new(-200, 0, 0), 60)
TS.Start()
check(TS.Count() == 3, "3 trees indexed (got " .. TS.Count() .. ")")
local CFG = req(RS.Shared.Config.GameConfig).Trees
local hp = math.clamp(math.floor(16 / CFG.HpPerChop + 0.5), CFG.HpMin, CFG.HpMax)

-- an M1 box in front of the player (facing -Z, toward the tree)
local Hitbox = req(RS.Shared.Modules.Hitbox)
local box, size = Hitbox.Front(root.Position, V3.new(0, 0, -1), V3.new(6, 8, 9), 1)
local hits = 0
for _ = 1, 40 do
	clock += 0.3
	TS.HitBox(player, box, size, CFG.M1Chop)
	hits += 1
	if m:GetAttribute("Felled") then
		break
	end
end
check(hits == hp, "an M1 fells the tree after HP chops (" .. hits .. " vs " .. hp .. ")")
check(m:FindFirstChild("TreeStump") ~= nil, "stump left")
check(crown.Transparency == 1 and crown:GetAttribute("GVTr") == 0 and not trunk.CanCollide, "tree hidden, look kept in GVTr")
local fell = 0
for _, f in ipairs(fxLog) do
	if f.kind == "TreeFell" then
		fell += 1
	end
end
check(fell == 1, "one TreeFell FX")
-- hits on a felled tree do nothing
local n0 = #fxLog
TS.HitBox(player, box, size, 2)
check(#fxLog == n0, "a felled tree takes no hits")
-- logs reserved for the day, spawned by the delayed task (spawnLog needs the engine; just check the count)
check(profile.treeLogs and profile.treeLogs.n >= CFG.LogsSmall[1] and profile.treeLogs.n <= CFG.LogsSmall[2], "logs counted toward the day (" .. tostring(profile.treeLogs and profile.treeLogs.n) .. ")")
-- regrow: run the respawn delay
for _, d in ipairs(delayed) do
	if d.t == CFG.Respawn then
		d.fn(table.unpack(d.args))
	end
end
check(m:GetAttribute("Felled") == nil and m:FindFirstChild("TreeStump") == nil, "regrown, stump gone")
check(crown.Transparency == 0 and trunk.Transparency == 1 and trunk.CanCollide and crown:GetAttribute("GVTr") == nil, "look restored")
-- skills chop harder; zones hit too
local zHits = 0
for _ = 1, 40 do
	clock += 0.3
	TS.HitZone(player, V3.new(4, 2, 0), 6, 14, nil)
	zHits += 1
	if m:GetAttribute("Felled") then
		break
	end
end
check(zHits == math.ceil(hp / CFG.SkillChop), "a skill zone fells it in HP / SkillChop hits (" .. zHits .. ")")
-- HitGap: two chops at once count once
for _, d in ipairs(delayed) do
	if d.t == CFG.Respawn then
		d.fn(table.unpack(d.args))
	end
end
local before = #fxLog
TS.HitBox(player, box, size, 1)
TS.HitBox(player, box, size, 1)
check(#fxLog == before + 1, "HitGap: one chop per player per tree per gap")
-- safe zone + landmark never fall
for _ = 1, 30 do
	clock += 0.3
	TS.HitZone(player, V3.new(500, 2, 500), 6, 14, 5)
	TS.HitZone(player, V3.new(-200, 2, 0), 6, 14, 5)
end
check(not safeTree:GetAttribute("Felled") and not landmark:GetAttribute("Felled"), "town + landmark trees stay")
-- daily cap: no logs once used up
profile.treeLogs = { d = math.floor(os.time() / 86400), n = CFG.DailyLogs }
clock += 100
for _ = 1, 40 do
	clock += 0.3
	TS.HitBox(player, box, size, 3)
	if m:GetAttribute("Felled") then
		break
	end
end
check(m:GetAttribute("Felled") ~= nil and profile.treeLogs.n == CFG.DailyLogs, "felled at the cap: no logs")
local tired = false
for _, t in ipairs(notes) do
	tired = tired or string.find(t, "tired", 1, true) ~= nil
end
check(tired, "told the arms are tired")
print(errors == 0 and "TREE SIM PASSED" or ("TREE SIM ERRORS: " .. errors))
if errors > 0 then
	process.exit(1)
end
