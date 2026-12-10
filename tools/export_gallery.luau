-- Model gallery export (0.1.346, owner: "send me every NPC and monster model"): every voxel character the game
-- builds, as block lists for tools/render_gallery.py (Pillow only, no Blender needed).
--   lune run tools/export_gallery.luau build/GrandVoyage.rbxl out.json
-- Groups:
--   monsters  humanoid monsters (Config/MonsterLooks, built like ModelFactory.VoxelMonster: VoxelChar + accessories +
--             held weapon); creature monsters (no look) are listed with their GLB (Mon_<Id>) for the renderer
--   npcs      every NPC baked into workspace.World of the place (deduped by look, islands listed), plus the
--             runtime ones: Informant (Config/NpcTalk) and Garrison Guard (Config/LivingWorld)
--   extras    cutscene extras (Config/Cutscenes.Extras, built like Controllers/Cutscene makeExtra + hatBlocks)
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")

local place = roblox.deserializePlace(fs.readFile(process.args[1]))
local RS = place:GetService("ReplicatedStorage")
local RobloxRandom = require("./RobloxRandom")

local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] then
		return cache[key]
	end
	local env = setmetatable({
		script = mod, require = req, game = place, workspace = place:GetService("Workspace"), Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
		Color3 = roblox.Color3, CFrame = roblox.CFrame, UDim2 = roblox.UDim2, UDim = roblox.UDim, Enum = roblox.Enum,
		Instance = roblox.Instance, Random = { new = RobloxRandom.new }, warn = function() end,
		table = setmetatable({ clone = function(t) local o = {} for k, v in t do o[k] = v end return o end }, { __index = table }),
	}, { __index = getfenv() })
	local fn = luau.load(mod.Source, { debugName = key, environment = env })
	local r = fn()
	cache[key] = r
	return r
end

local VC = req(RS.Shared.Modules.VoxelChar)
local Looks = req(RS.Shared.Config.Looks)
local ML = req(RS.Shared.Config.MonsterLooks)
local Acc = req(RS.Shared.Modules.Accessory)
local Monsters = req(RS.Shared.Config.Monsters)

local function cfArr(cf)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return { x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 }
end
-- blocks of a model in the space of `base` (base = the model's own frame: facing -Z, up +Y)
local function blocks(model, base)
	local inv = base:Inverse()
	local list = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and (d.Transparency < 0.98 or d:FindFirstChild("FaceDecal")) then
			local cf = inv * d.CFrame
			local c = d.Color
			if d.Transparency < 0.98 then
				table.insert(list, { cf = cfArr(cf), size = { d.Size.X, d.Size.Y, d.Size.Z }, color = { c.R, c.G, c.B } })
			end
			for _, dec in d:GetChildren() do
				if dec.Name == "FaceDecal" and dec:GetAttribute("Img") then
					local tc = dec.Color3
					table.insert(list, { img = "assets/faces/" .. dec:GetAttribute("Img") .. ".png", cf = cfArr(cf * roblox.CFrame.new(0, 0, -d.Size.Z / 2 - 0.012)),
						size = { d.Size.X, d.Size.Y, 0 }, color = { tc.R, tc.G, tc.B } })
				end
			end
		end
	end
	return list
end

local out = { models = {} }

-- ===== monsters =====
for id, def in Monsters do
	if type(def) ~= "table" or def.id ~= id then
		continue
	end
	local e = ML.ById[id]
	local entry = {
		id = id, name = def.name, level = def.level, scale = def.style and def.style.scale or 1,
		group = (def.isLeviathan or def.seaBeast or def.isCore) and "sea" or def.isBoss and "boss" or def.mini and "mini" or "mob",
		isBoss = def.isBoss == true, mini = def.mini,
	}
	if e then
		local race, variant = ML.Race(id)
		local m = VC.Preview(ML.Look(id), race, variant, nil, nil)
		local list = table.clone(e.acc or {})
		if e.held then
			table.insert(list, e.held)
		end
		for _, a in list do
			Acc.Build(a, function(limb)
				if limb == "Head" then
					local h = m:FindFirstChild("VoxelHead", true)
					return h and h.CFrame, h and h.Size
				end
				local r = VC.Rest[limb]
				return r and roblox.CFrame.new(r[2]), r and r[1]
			end, function(size, cf, color)
				local p = roblox.Instance.new("Part")
				p.Size = size
				p.CFrame = cf
				p.Color = color
				p.Transparency = 0
				p.Parent = m
			end)
		end
		entry.kind = "vox"
		entry.race = race
		entry.parts = blocks(m, roblox.CFrame.new())
	else
		entry.kind = "glb"
		entry.glb = "Mon_" .. id
	end
	table.insert(out.models, entry)
end

-- ===== NPCs baked into the map =====
local seen = {}
local function sig(parts)
	local s = {}
	for _, p in parts do
		if p.img then
			table.insert(s, p.img)
		else
			-- coarse keys: baked coordinates carry float noise (0.35 vs 0.36 on two copies of one NPC)
			local function q(v, k)
				return math.floor(v * k + 0.5)
			end
			table.insert(s, string.format("%d,%d,%d|%d,%d,%d", q(p.size[1], 2), q(p.size[2], 2), q(p.size[3], 2), q(p.color[1], 20), q(p.color[2], 20), q(p.color[3], 20)))
		end
	end
	table.sort(s)
	return table.concat(s, ";")
end
local ws = place:GetService("Workspace")
local npcs = {}
for _, d in ws:GetDescendants() do
	if d:IsA("Model") and d:GetAttribute("Role") ~= nil and d.PrimaryPart then
		table.insert(npcs, d)
	end
end
table.sort(npcs, function(a, b)
	local ia, ib = tostring(a:GetAttribute("Island")), tostring(b:GetAttribute("Island"))
	if ia ~= ib then
		return ia < ib
	end
	return a.Name < b.Name
end)
for _, m in npcs do
	local root = m.PrimaryPart.CFrame
	local parts = blocks(m, roblox.CFrame.new(root.Position) * root.Rotation)
	local hasBody = false
	for _, p in parts do
		if p.img then
			hasBody = true
		end
	end
	local key = m.Name .. "#" .. sig(parts)
	local island = tostring(m:GetAttribute("Island"))
	if seen[key] then
		table.insert(seen[key].islands, island)
	else
		local entry = { id = m.Name, name = m.Name, role = m:GetAttribute("Role"), islands = { island }, group = hasBody and "npc" or "npcprop", kind = "vox", parts = parts }
		seen[key] = entry
		table.insert(out.models, entry)
	end
end

-- ===== runtime NPCs =====
local MF = req(place:GetService("ServerScriptService").Server.World.ModelFactory)
local Talk = req(RS.Shared.Config.NpcTalk)
local LW = req(RS.Shared.Config.LivingWorld)
local function runtime(name, color, hat, role, where)
	local m = MF.NPC(name, color, hat)
	table.insert(out.models, { id = name, name = name, role = role, islands = { where }, group = "npc", kind = "vox", parts = blocks(m, m.PrimaryPart.CFrame) })
end
runtime(Talk.Informant.Name, Talk.Informant.Color, Talk.Informant.Hat, "Informant", "big islands (spawned)")
local guardDone = {}
for _, g in LW do
	if type(g) == "table" then
		for _, t in g do
			if type(t) == "table" and type(t.guard) == "table" and t.guard.name and not guardDone[t.guard.name] then
				guardDone[t.guard.name] = true
				runtime(t.guard.name, roblox.Color3.fromRGB(60, 90, 160), t.guard.hat, "Gate guard", "walled towns (spawned)")
			end
		end
	end
end

-- ===== cutscene extras (Controllers/Cutscene makeExtra + hatBlocks, kept in step by hand) =====
local CS = req(RS.Shared.Config.Cutscenes)
local function hexc(h)
	return roblox.Color3.fromRGB(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16))
end
local V3 = roblox.Vector3.new
local function hatBlocks(m, kind, color)
	local top = 6.45
	local hc = color and hexc(color) or nil
	local function blk(size, c, pos)
		local p = roblox.Instance.new("Part")
		p.Size = size
		p.CFrame = roblox.CFrame.new(pos)
		p.Color = c
		p.Transparency = 0
		p.Parent = m
	end
	if kind == "marine" then
		blk(V3(2.0, 0.45, 2.0), hc or roblox.Color3.new(1, 1, 1), V3(0, top + 0.2, 0))
		blk(V3(2.05, 0.2, 2.05), hc or hexc("285ac8"), V3(0, top + 0.05, 0))
		blk(V3(1.0, 0.12, 0.6), hc or hexc("1e326e"), V3(0, top - 0.02, -1.2))
	elseif kind == "hood" then
		local c = hc or hexc("4a3c30")
		blk(V3(2.1, 0.5, 2.1), c, V3(0, top + 0.15, 0.05))
		blk(V3(2.1, 1.8, 0.35), c, V3(0, top - 0.8, 0.95))
		for _, sx in { -1, 1 } do
			blk(V3(0.3, 1.6, 2.0), c, V3(sx * 1.0, top - 0.75, 0.05))
		end
	elseif kind == "bandana" then
		blk(V3(1.95, 0.5, 1.95), hc or hexc("dc3c3c"), V3(0, top + 0.05, 0))
		blk(V3(0.35, 0.35, 0.5), (hc or hexc("dc3c3c")):Lerp(roblox.Color3.new(0, 0, 0), 0.15), V3(0, top - 0.25, 1.15))
	elseif kind == "helmet" then
		blk(V3(2.05, 0.8, 2.05), hexc("9696a0"), V3(0, top + 0.1, 0))
	end
end
local extraIds = {}
for id, spec in CS.Extras or {} do
	if type(spec) == "table" then
		table.insert(extraIds, id)
	end
end
table.sort(extraIds)
for _, id in extraIds do
	local spec = CS.Extras[id]
	local function at(list, v, dflt)
		return table.find(list, v or dflt) or table.find(list, dflt) or 1
	end
	local look = {
		hair = at(Looks.Hair, spec.hair, "Short"), eyes = at(Looks.Eyes, spec.eyes, "Calm"),
		mouth = at(Looks.Mouths, spec.mouth, "Flat"), shirt = at(Looks.Shirts, spec.shirt, "Tee"),
		pants = at(Looks.Pants, spec.pants, "Long Pants"), shoes = at(Looks.Shoes, spec.shoes, "Boots"),
		hair1 = "1C1A22", hair2 = "1C1A22", eyes1 = "5A6A80", eyes2 = "181F46", shirt1 = "C8C8C8", shirt2 = "F4F4F4",
		pants1 = "545662", pants2 = "181F46", shoes1 = "462C1E", shoes2 = "1C1A22", skin = "D6A478",
	}
	for k, v in spec do
		if type(v) == "string" and (k == "skin" or k:match("^%a+%d$")) then
			look[k] = v
		end
	end
	local ok, m = pcall(VC.Preview, Looks.Sanitize(look), spec.race, spec.variant or 1, nil, { lite = true })
	if ok and m then
		hatBlocks(m, spec.hat, spec.hatColor)
		local parts = blocks(m, roblox.CFrame.new())
		if spec.flat then
			for _, p in parts do
				p.color = { 0.02, 0.02, 0.03 }
				if p.img then
					p.skip = true
				end
			end
		end
		table.insert(out.models, { id = id, name = id, group = "extra", kind = "vox", flat = spec.flat == true, parts = parts })
	else
		print("extra failed", id, m)
	end
end

local counts = {}
for _, e in out.models do
	counts[e.group] = (counts[e.group] or 0) + 1
end
for g, n in counts do
	print(g, n)
end
fs.writeFile(process.args[2], serde.encode("json", out))
