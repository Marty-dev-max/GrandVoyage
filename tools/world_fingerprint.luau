-- usage: lune run tools/world_fingerprint.luau [build/GrandVoyage.rbxl] [island] [cell]
-- Prints, per child of workspace.World: BasePart count + an order-free hash of every part (class, position, size,
-- material, name, rounded to whole studs: Lune 0.8.9 stores positions a few millionths off, so finer rounding flips on .x5 edges). The same FP function runs in Studio (paste it into execute_luau on the Server after a
-- Play built the map) so the Lune bake can be checked against the map the server really builds (0.1.341).
-- Runtime-only dressing is skipped: World.Greenery, World.MobZones, EnvProp models, EnvPart parts, the Env_* meshes
-- AssetService.DressWorld swaps in and the Informant NPC NpcTalkService adds to every island.
-- With an island name it prints that island's parts per <cell>-stud column instead (default 128), to find a gap.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

-- ===== FP (keep this block identical to the Studio copy) =====
local function FP(world, only, cell)
	local SKIP = { Greenery = true, MobZones = true }
	local function sig(p)
		local c = p.CFrame.Position
		local s = p.Size
		return string.format("%s|%s|%.0f|%.0f|%.0f|%.0f|%.0f|%.0f|%s", p.ClassName, p.Name, c.X, c.Y, c.Z, s.X, s.Y, s.Z, p.Material.Name)
	end
	local function h(str)
		local x = 0
		for i = 1, #str do
			x = (x * 31 + string.byte(str, i)) % 2147483647
		end
		return x
	end
	local function walk(inst, fn)
		for _, c in inst:GetChildren() do
			if c:HasTag("EnvProp") or c:HasTag("EnvPart") or string.sub(c.Name, 1, 4) == "Env_" or c.Name == "Informant" then
				continue
			end
			if c:IsA("BasePart") then
				fn(c)
			end
			walk(c, fn)
		end
	end
	local out = {}
	for _, top in world:GetChildren() do
		if SKIP[top.Name] or (only and top.Name ~= only) then
			continue
		end
		local n, sum, cells = 0, 0, {}
		local function add(p)
			local hv = h(sig(p))
			n += 1
			sum = (sum + hv) % 2147483647
			if only then
				local c = p.CFrame.Position
				local k = math.floor(c.X / cell) .. "," .. math.floor(c.Z / cell)
				local e = cells[k] or { 0, 0 }
				e[1] += 1
				e[2] = (e[2] + hv) % 2147483647
				cells[k] = e
			end
		end
		if top:IsA("BasePart") then
			add(top)
		end
		walk(top, add)
		table.insert(out, string.format("%s %d %d", top.Name, n, sum))
		if only then
			for k, e in cells do
				table.insert(out, string.format("  %s %d %d", k, e[1], e[2]))
			end
		end
	end
	table.sort(out)
	return table.concat(out, "\n")
end
-- ===== end FP =====

local place = roblox.deserializePlace(fs.readFile(process.args[1] or "build/GrandVoyage.rbxl"))
local world = place:GetService("Workspace"):FindFirstChild("World")
assert(world, "no World in the place")
print("WorldVersion", world:GetAttribute("WorldVersion"))
print(FP(world, process.args[2], tonumber(process.args[3]) or 128))
