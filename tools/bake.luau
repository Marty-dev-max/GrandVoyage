local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")

-- usage: lune run tools/bake.luau <input.rbxlx> <output.rbxl>
-- Runs WorldBuilder outside Studio to bake the map into Workspace (visible and editable on open)
local placePath = process.args[1]
local outPath = process.args[2] or placePath
roblox.implementMethod("Model", "GetPivot", function(self)
	return self.PrimaryPart and self.PrimaryPart.CFrame or roblox.CFrame.new()
end)
roblox.implementMethod("Model", "PivotTo", function(self, cf)
	local pp = self.PrimaryPart
	if not pp then return end
	local inv = pp.CFrame:Inverse()
	for _, d in self:GetDescendants() do
		if d:IsA("BasePart") then d.CFrame = cf * (inv * d.CFrame) end
	end
end)
local place = roblox.deserializePlace(fs.readFile(placePath))
local RS = place:GetService("ReplicatedStorage")
local SSS = place:GetService("ServerScriptService")
local ws = place:GetService("Workspace")
local tagged = {} -- tag -> instances (Lune has no CollectionService: placeIsland needs GetTagged)
local collection = {
	AddTag = function(_, inst, tag)
		inst:AddTag(tag)
		tagged[tag] = tagged[tag] or {}
		table.insert(tagged[tag], inst)
	end,
	HasTag = function(_, inst, tag) return inst:HasTag(tag) end,
	GetTagged = function(_, tag)
		local out = {}
		for _, inst in ipairs(tagged[tag] or {}) do
			local ok, par = pcall(function() return inst.Parent end) -- destroyed instances throw in Lune
			if ok and par then table.insert(out, inst) end
		end
		return out
	end,
}
local gameProxy = setmetatable({}, { __index = function(_, k)
	if k == "GetService" then
		return function(_, name)
			if name == "CollectionService" then return collection end
			return place:GetService(name)
		end
	end
	return place[k]
end })
-- workspace proxy: Raycast -> nil
local wsProxy = setmetatable({ Raycast = function() return nil end }, { __index = function(_, k)
	local v = ws[k]
	if type(v) == "function" then return function(_, ...) return v(ws, ...) end end
	return v
end, __newindex = function(_, k, v) ws[k] = v end })

-- Lune's CFrame.lookAt points the wrong way along Z (lookAt(0, (0,0,-1)).LookVector = (0,0,1)), which turned every
-- lookAt-placed part of the baked map (path segments, quay blocks, houses, signs, docks) the wrong way round (fixed
-- v0.22.5). Build the frame ourselves, exactly like Roblox does.
local CFrameFixed = setmetatable({
	lookAt = function(at, target, up)
		up = up or roblox.Vector3.new(0, 1, 0)
		local look = target - at
		if look.Magnitude < 1e-6 then
			return roblox.CFrame.new(at.X, at.Y, at.Z)
		end
		look = look.Unit
		local right = look:Cross(up)
		if right.Magnitude < 1e-6 then
			right = look:Cross(roblox.Vector3.new(0, 0, 1))
		end
		right = right.Unit
		return roblox.CFrame.fromMatrix(at, right, right:Cross(look))
	end,
}, { __index = roblox.CFrame })

-- Roblox's Random = PCG32 (tools/RobloxRandom.luau, checked against Studio). The stand-in used here before 0.1.341
-- was a Lehmer generator, so every Random.new(seed) piece (hand-laid layouts, island shapes, islets, Kit.rng) baked
-- differently from the map the server builds at runtime.
local RobloxRandom = require("./RobloxRandom")
-- Roblox names a new WedgePart "Wedge" (CornerWedgePart "CornerWedge", TrussPart "Truss"); Lune names it after its class.
-- Voxelize copies the name into its step blocks ("Wedge_Step"), so the bake read "WedgePart_Step" where the runtime map
-- says "Wedge_Step" (0.1.341 bake vs runtime check).
local DEFAULT_NAME = { WedgePart = "Wedge", CornerWedgePart = "CornerWedge", TrussPart = "Truss", UnionOperation = "Union" }
local InstanceFixed = setmetatable({
	new = function(className, parent)
		local inst = roblox.Instance.new(className)
		local name = DEFAULT_NAME[className]
		if name then
			inst.Name = name
		end
		if parent then
			inst.Parent = parent
		end
		return inst
	end,
}, { __index = roblox.Instance })
-- Lune's GetDescendants lists breadth-first (A B C A1 B1 A11), Roblox's depth-first (A A1 A11 B B1 C), and world code
-- leans on that order (VoxelBase pad marks keep the first blend of a tie, Voxelize / DeFlicker visit parts in it).
-- implementMethod cannot replace a built-in method, so every `x:GetDescendants()` in a loaded module is rewritten
-- to this depth-first walk (0.1.341: the sand ramps and pads of the bake differed from the runtime map).
local function descendantsDFS(inst)
	local out = {}
	local function walk(o)
		for _, c in o:GetChildren() do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(inst)
	return out
end
local function patchSource(src)
	return (string.gsub(src, "([%a_][%w_%.]*):GetDescendants%(%)", "__GV_DFS(%1)"))
end
local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] then return cache[key] end
	local env = setmetatable({ script = mod, require = req, game = gameProxy, workspace = ws, __GV_DFS = descendantsDFS,
		Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, Color3 = roblox.Color3, CFrame = CFrameFixed,
		UDim2 = roblox.UDim2, UDim = roblox.UDim, Enum = roblox.Enum, Instance = InstanceFixed, Random = RobloxRandom,
		Font = roblox.Font,
		ColorSequence = roblox.ColorSequence, NumberSequence = roblox.NumberSequence, NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		NumberRange = roblox.NumberRange, PhysicalProperties = roblox.PhysicalProperties }, { __index = getfenv() })
	local fn = luau.load(patchSource(mod.Source), { debugName = mod:GetFullName(), environment = env })
	local r = fn()
	cache[key] = r
	return r
end
local WB = req(SSS.Server.World.WorldBuilder)
local world = WB.Build()
local n = 0
for _ in world:GetDescendants() do n += 1 end
print("baked instances:", n)
fs.writeFile(outPath, roblox.serializePlace(place))
