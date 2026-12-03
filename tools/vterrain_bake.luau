-- Build a Veloren-style voxel island (World/VoxelIsland.lua) outside Studio: counts the parts and writes a .rbxm the
-- owner can drag into Studio (Workspace) to look at it without Play.
-- usage: lune run tools/vterrain_bake.luau build/GrandVoyage.rbxlx <out.rbxm> [seed] [radius] [key=value ...]
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")

local place = roblox.deserializePlace(fs.readFile(process.args[1] or "build/GrandVoyage.rbxlx"))
local out = process.args[2] or "build/VoxelIsland.rbxm"
local opts = { seed = tonumber(process.args[3]) or 1, radius = tonumber(process.args[4]) or 300 }
for i = 5, #process.args do
	local k, v = process.args[i]:match("^(%w+)=(.+)$")
	if k then
		opts[k] = tonumber(v) or v
	end
end
local RS = place:GetService("ReplicatedStorage")
local SSS = place:GetService("ServerScriptService")
local ws = place:GetService("Workspace")
local collection = { AddTag = function(_, inst, tag) inst:AddTag(tag) end }
local gameProxy = setmetatable({}, { __index = function(_, k)
	if k == "GetService" then
		return function(_, name)
			if name == "CollectionService" then return collection end
			return place:GetService(name)
		end
	end
	return place[k]
end })
-- same Random shim + fixed lookAt as tools/bake.luau (Lune's lookAt flips Z)
local CFrameFixed = setmetatable({
	lookAt = function(at, target, up)
		up = up or roblox.Vector3.new(0, 1, 0)
		local look = target - at
		if look.Magnitude < 1e-6 then return roblox.CFrame.new(at.X, at.Y, at.Z) end
		look = look.Unit
		local right = look:Cross(up)
		if right.Magnitude < 1e-6 then right = look:Cross(roblox.Vector3.new(0, 0, 1)) end
		right = right.Unit
		return roblox.CFrame.fromMatrix(at, right, right:Cross(look))
	end,
}, { __index = roblox.CFrame })
local RandomShim = { new = function(seed) local s = (math.floor(math.abs(seed or 1)) % 2147483646) + 1; local function nxt() s = (s * 48271) % 2147483647; return s / 2147483647 end; return { NextNumber = function(_, a, b) a = a or 0; b = b or 1; return a + nxt() * (b - a) end, NextInteger = function(_, a, b) return a + math.min(b - a, math.floor(nxt() * (b - a + 1))) end } end }
local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] then return cache[key] end
	local env = setmetatable({ script = mod, require = req, game = gameProxy, workspace = ws,
		Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, Color3 = roblox.Color3, CFrame = CFrameFixed,
		UDim2 = roblox.UDim2, UDim = roblox.UDim, Enum = roblox.Enum, Instance = roblox.Instance, Random = RandomShim,
		Font = roblox.Font, ColorSequence = roblox.ColorSequence, NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint, NumberRange = roblox.NumberRange,
		PhysicalProperties = roblox.PhysicalProperties }, { __index = getfenv() })
	local fn = luau.load(mod.Source, { debugName = mod:GetFullName(), environment = env })
	local r = fn()
	cache[key] = r
	return r
end

local VI = req(SSS.Server.World.VoxelIsland)
local t0 = os.clock()
local model, map, stats = VI.Make(opts, roblox.Vector3.new(0, 0, 0), ws)
local dt = os.clock() - t0
local tagged = 0
for _, d in model:GetDescendants() do
	if #d:GetTags() > 0 then tagged += 1 end
end
print(string.format("seed %d r %d: %d ground/water parts, %d props (%d tagged), %d columns, %.2f s", opts.seed, opts.radius, stats.parts, stats.props, tagged, stats.columns, dt))
fs.writeFile(out, roblox.serializeModel({ model }))
print("wrote " .. out)
local byName = {}
for _, d in model:GetDescendants() do
	if d:IsA("BasePart") and d.Parent and (d.Parent.Name == "Ground" or d.Parent.Name == "Water") then
		byName[d.Name] = (byName[d.Name] or 0) + 1
	end
end
for k, v in byName do print("  " .. k, v) end
