-- Item model export (0.1.373-remake, owner: Bag items as spinning 3D models): builds every item's model with
-- Shared/Modules/ItemModels exactly as the game does and writes the blocks for tools/render_items.py (contact sheet).
--   lune run tools/item_models.luau build/GrandVoyage.rbxlx out.json
-- Prints the part count per item and fails (exit 1) when an item has no model or a build errors.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")

local place = roblox.deserializePlace(fs.readFile(process.args[1]))
local RS = place:GetService("ReplicatedStorage")
local RobloxRandom = require("./RobloxRandom")

-- Lune's CFrame.lookAt flips Z (see CLAUDE.md): same fromMatrix shim as tools/bake.luau
local CF = setmetatable({
	lookAt = function(at, target, up)
		up = up or roblox.Vector3.new(0, 1, 0)
		local look = (target - at).Unit
		local right = look:Cross(up).Unit
		local up2 = right:Cross(look)
		return roblox.CFrame.fromMatrix(at, right, up2, -look)
	end,
}, { __index = roblox.CFrame })

local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] then
		return cache[key]
	end
	local env = setmetatable({
		script = mod, require = req, game = place, workspace = place:GetService("Workspace"), Vector3 = roblox.Vector3, Vector2 = roblox.Vector2,
		Color3 = roblox.Color3, CFrame = CF, UDim2 = roblox.UDim2, UDim = roblox.UDim, Enum = roblox.Enum,
		Instance = roblox.Instance, Random = { new = RobloxRandom.new }, warn = function() end,
		table = setmetatable({ clone = function(t) local o = {} for k, v in t do o[k] = v end return o end }, { __index = table }),
	}, { __index = getfenv() })
	local fn = luau.load(mod.Source, { debugName = key, environment = env })
	local r = fn()
	cache[key] = r
	return r
end

local IM = req(RS.Shared.Modules.ItemModels)
local ItemDB = req(RS.Shared.Modules.ItemDB)
local Items = req(RS.Shared.Config.Items).Items
local Cards = req(RS.Shared.Config.Cards)
local Rarity = req(RS.Shared.Modules.Rarity)

local function cfArr(cf)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return { x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 }
end

-- every item, sorted by kind then id; one card per monster type (they share a shape, only the face differs)
local KIND_ORDER = { Weapon = 1, Armor = 2, Headgear = 3, Accessory = 4, Fruit = 5, Consumable = 6, Ammo = 7, Material = 8, Egg = 9, Card = 10 }
local defs = {}
for _, d in Items do
	table.insert(defs, d)
end
local seenType = {}
for id in Cards do
	local d = ItemDB.Get(id)
	local k = (d.mtype or "?") .. (d.rarity or "")
	if d and not seenType[k] then
		seenType[k] = true
		table.insert(defs, d)
	end
end
table.sort(defs, function(a, b)
	local ka, kb = KIND_ORDER[a.kind or ""] or 99, KIND_ORDER[b.kind or ""] or 99
	if ka ~= kb then
		return ka < kb
	end
	if (a.weaponType or "") ~= (b.weaponType or "") then
		return (a.weaponType or "") < (b.weaponType or "")
	end
	return a.id < b.id
end)

local out, fails, total, maxN, maxId = {}, 0, 0, 0, ""
for _, d in defs do
	local ok, m = pcall(IM.Build, d)
	if not ok or not m then
		print("FAIL", d.id, ok and "no model" or m)
		fails += 1
	else
		local list = {}
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 0.98 then
				local c = p.Color
				table.insert(list, { cf = cfArr(p.CFrame), size = { p.Size.X, p.Size.Y, p.Size.Z }, color = { c.R, c.G, c.B }, neon = p.Material == roblox.Enum.Material.Neon, ghost = p.Transparency >= 0.5 })
			end
		end
		total += #list
		if #list > maxN then
			maxN, maxId = #list, d.id
		end
		local tier = Rarity.Get(d.rarity)
		table.insert(out, { id = d.id, name = d.name, kind = d.kind, rarity = d.rarity, rim = { tier.color.R, tier.color.G, tier.color.B }, spin = m:GetAttribute("Spin"), parts = list })
	end
end
fs.writeFile(process.args[2] or "build/item_models.json", serde.encode("json", out))
for _, e in out do if #e.parts > 110 then print("BIG", e.id, #e.parts) end end
print(string.format("%d models, %d fails, %d blocks (avg %.1f, max %d = %s)", #out, fails, total, total / math.max(1, #out), maxN, maxId))
if fails > 0 then
	process.exit(1)
end
