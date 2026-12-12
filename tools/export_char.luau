-- Export voxel characters (Shared/Modules/VoxelChar) to JSON for an offline Blender render (tools/blender/render_parts.py)
--   lune run tools/export_char.luau build/GrandVoyage.rbxlx out.json [lineup|styles]
-- lineup: a row of random looks + each Heritage; styles: every hair / shirt / pants style in rows; races: every
-- Skyborn / Tidekin / Oni variant; npc "Name A,Name B": world NPCs as ModelFactory.NPC builds them (front + 3/4 turn)
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")

local place = roblox.deserializePlace(fs.readFile(process.args[1]))
local mode = process.args[3] or "lineup"
local RS = place:GetService("ReplicatedStorage")

local RobloxRandom = require("./RobloxRandom") -- Roblox Random (PCG32), same as tools/bake.luau
local function rng(seed)
	return RobloxRandom.new(seed)
end

local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] then
		return cache[key]
	end
	local env = setmetatable({
		script = mod, require = req, game = place, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, Color3 = roblox.Color3, CFrame = roblox.CFrame,
		UDim2 = roblox.UDim2, UDim = roblox.UDim, Enum = roblox.Enum, Instance = roblox.Instance, Random = { new = rng },
		table = setmetatable({ clone = function(t) local o = {} for k, v in t do o[k] = v end return o end }, { __index = table }),
	}, { __index = getfenv() })
	local fn = luau.load(mod.Source, { debugName = key, environment = env })
	local r = fn()
	cache[key] = r
	return r
end

local VC = req(RS.Shared.Modules.VoxelChar)
local Looks = req(RS.Shared.Config.Looks)

-- face image file of a FaceDecal (0.1.471: ink eyes live in assets/eyes)
local function imgPath(key)
	return (string.sub(key, 1, 3) == "ink" and "assets/eyes/" or "assets/faces/") .. key .. ".png"
end

local out = { parts = {} }
local function cfArr(cf)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return { x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 }
end
local function dump(model, offset)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (d.Transparency < 0.98 or d:FindFirstChild("FaceDecal")) then
			local cf = roblox.CFrame.new(offset) * d.CFrame
			local c = d.Color
			if d.Transparency < 0.98 then
				table.insert(out.parts, { shape = "Block", cf = cfArr(cf), size = { d.Size.X, d.Size.Y, d.Size.Z }, color = { c.R, c.G, c.B }, mat = "SmoothPlastic", t = 0 })
			end
			-- face layers: decals on thin plates (tools/blender/render_parts.py draws "img" parts)
			local dec = d:FindFirstChild("FaceDecal")
			if dec then
				local tc = dec.Color3
				table.insert(out.parts, { img = imgPath(dec:GetAttribute("Img")), cf = cfArr(cf * roblox.CFrame.new(0, 0, -0.012)), size = { d.Size.X, d.Size.Y, 0 }, color = { tc.R, tc.G, tc.B }, a = 1 - dec.Transparency })
			end
		end
	end
end

if mode == "styles" then
	local base = Looks.Default()
	local rows = { { "hair", #Looks.Hair }, { "shirt", #Looks.Shirts }, { "pants", #Looks.Pants }, { "shoes", #Looks.Shoes } }
	local only = process.args[4]
	for r, row in rows do
		if only and only ~= row[1] then
			continue
		end
		for i = 1, row[2] do
			local look = table.clone(base)
			look[row[1]] = i
			look.hair1 = Looks.Presets[(i * 5) % #Looks.Presets + 1]
			look.shirt1 = Looks.Presets[(i * 3 + r) % #Looks.Presets + 1]
			look.pants1 = Looks.Presets[(i * 7 + r) % #Looks.Presets + 1]
			look.shoes1 = Looks.Presets[(i * 11 + r) % #Looks.Presets + 1]
			dump(VC.Preview(look, nil), roblox.Vector3.new((i - 1) * 4.2, 0, (r - 1) * 9))
		end
	end
	for i = 1, #Looks.Eyes do
		local look = table.clone(base)
		look.eyes = i
		look.mouth = ((i - 1) % #Looks.Mouths) + 1
		dump(VC.Preview(look, nil), roblox.Vector3.new((i - 1) * 4.2, 0, 4 * 9))
	end
elseif mode == "monsters" then
	-- every humanoid monster (Config/MonsterLooks) with its accessories, like MF.VoxelMonster builds them
	local ML = req(RS.Shared.Config.MonsterLooks)
	local Acc = req(RS.Shared.Modules.Accessory)
	local ids = {}
	for id in ML.ById do
		table.insert(ids, id)
	end
	table.sort(ids)
	local row = tonumber(process.args[4]) -- optional: only that row of 8 (front renders hide the rows behind)
	for i, id in ids do
		if row and math.floor((i - 1) / 8) + 1 ~= row then
			continue
		end
		print(i, id)
		local e = ML.ById[id]
		local race, variant = ML.Race(id)
		local m = VC.Preview(ML.Look(id), race, variant, nil, { lite = true })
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
		dump(m, roblox.Vector3.new(((i - 1) % 8) * 6, 0, row and 0 or math.floor((i - 1) / 8) * 9))
	end
elseif mode == "accessories" then
	-- every accessory's blocks on a rest-pose mannequin (head = the voxel head cube), for tools/gen_acc_icons.py
	local Acc = req(RS.Shared.Modules.Accessory)
	out.acc = {}
	local function limbCF(limb)
		if limb == "Head" then
			local r = VC.Rest.Head
			return roblox.CFrame.new(r[2] + roblox.Vector3.new(0, (VC.HEAD - r[1].Y) / 2, 0)), roblox.Vector3.new(VC.HEAD, VC.HEAD, VC.HEAD)
		end
		local r = VC.Rest[limb]
		return r and roblox.CFrame.new(r[2]), r and r[1]
	end
	for id in Acc.Cfg do
		local blocks, used = {}, {}
		Acc.Build(id, function(limb)
			used[limb] = true
			if limb == "Head" then
				local r = VC.Rest.Head
				return roblox.CFrame.new(r[2] + roblox.Vector3.new(0, (VC.HEAD - r[1].Y) / 2, 0)), roblox.Vector3.new(VC.HEAD, VC.HEAD, VC.HEAD)
			end
			local r = VC.Rest[limb]
			return r and roblox.CFrame.new(r[2]), r and r[1]
		end, function(size, cf, color)
			table.insert(blocks, { size = { size.X, size.Y, size.Z }, cf = cfArr(cf), color = { math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5) } })
		end)
		-- a plain stand the piece sits on (head / torso / hand), so the icon reads as "a hat", "a cape"...
		for limb in used do
			local cf, size = limbCF(limb)
			if cf then
				local gray = limb == "Head" and { 222, 200, 178 } or { 120, 126, 146 }
				table.insert(blocks, { size = { size.X, size.Y, size.Z }, cf = cfArr(cf), color = gray, stand = true })
			end
		end
		out.acc[id] = blocks
	end
elseif mode == "cinder" then
	-- v0.25.44: Cinderwing great wings folded (as built) and spread (HeritageAnim's open pose), front + back
	local r = rng(5)
	local look = Looks.Random(r)
	for i = 1, 4 do
		local m = VC.Preview(look, "Cinderwing", 1)
		local spread = i > 2
		local turn = (i % 2 == 0) and math.pi or 0
		if spread then
			local ut = m:FindFirstChild("UpperTorso", true)
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and (p.Name == "GreatWing" or p.Name == "GreatWingTip") and ut then
					local rel = ut.CFrame:ToObjectSpace(p.CFrame)
					local side = rel.Position.X >= 0 and 1 or -1
					local hinge = roblox.CFrame.new(side * 0.3, 0.6, ut.Size.Z / 2 + 0.22)
					p.CFrame = ut.CFrame * hinge * roblox.CFrame.Angles(0, 0, side * 0.35) * roblox.CFrame.Angles(0, side * 1.05, 0) * hinge:Inverse() * rel
				end
			end
		end
		if turn ~= 0 then
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					p.CFrame = roblox.CFrame.Angles(0, turn, 0) * p.CFrame
				end
			end
		end
		dump(m, roblox.Vector3.new((i - 1) * 12, 0, 0))
	end
elseif mode == "npc" then
	-- 0.1.122: NPC looks (ModelFactory.NPC = NPC_LOOK + hat kits), e.g. "Professor Quill"
	local MF = req(place:GetService("ServerScriptService").Server.World.ModelFactory)
	local names = string.split(process.args[4] or "Professor Quill", ",")
	for i, name in names do
		for row = 0, 1 do
			local m = MF.NPC(name, roblox.Color3.fromRGB(200, 200, 200))
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					p.CFrame = roblox.CFrame.Angles(0, math.rad(row == 1 and -40 or 0), 0) * p.CFrame
				end
			end
			dump(m, roblox.Vector3.new(-((i - 1) * 2 + row) * 5, 0, 0))
		end
	end
elseif mode == "body" then
	-- 0.1.80: every body type (Looks.Bodies) in the same outfit, front row and turned 3/4 behind it
	local look = Looks.Random(rng(21))
	look.shirt, look.pants = 1, 1
	for b = 1, #Looks.Bodies do
		look.body = b
		for row = 0, 1 do
			local m = VC.Preview(look, "Islander", 1)
			if row == 1 then
				for _, p in m:GetDescendants() do
					if p:IsA("BasePart") then
						p.CFrame = roblox.CFrame.Angles(0, math.rad(-50), 0) * p.CFrame
					end
				end
			end
			dump(m, roblox.Vector3.new(-(b - 1) * 6.4, 0, row * 10)) -- negative x: the front camera mirrors
		end
	end
elseif mode == "bust" then
	-- 0.1.350: every female body (Looks.Bodies 2 + the female shapes) front + side (turned 90 deg), then body 2 in a row
	-- of shirts (do the clothes still fit over the bust?): lune run tools/export_char.luau x.rbxlx out.json bust
	local look = Looks.Random(rng(21))
	look.shirt, look.pants, look.hair = 1, 1, 3
	local bodies = {}
	for b = 1, #Looks.Bodies do
		local sh = Looks.BodyShapes and Looks.BodyShapes[b]
		if b == 2 or (sh and sh.female) then
			table.insert(bodies, b)
		end
	end
	local function turned(m, deg)
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.CFrame = roblox.CFrame.Angles(0, math.rad(deg), 0) * p.CFrame
			end
		end
		return m
	end
	if process.args[4] == "close" then
		-- close-up: body 2 + the first female shape, front / side / 3/4 (render with a tall narrow frame)
		for i, b in { 2, bodies[2] } do
			look.body = b
			for j, deg in { 0, -90, -35 } do
				dump(turned(VC.Preview(look, "Islander", 1), deg), roblox.Vector3.new(-((i - 1) * 3 + j - 1) * 3.4, 0, 0))
			end
		end
	else
		for i, b in bodies do
			look.body = b
			dump(VC.Preview(look, "Islander", 1), roblox.Vector3.new(-(i - 1) * 7, 0, 0))
			dump(turned(VC.Preview(look, "Islander", 1), -90), roblox.Vector3.new(-(i - 1) * 7 - 3, 0, 0))
		end
		look.body = 2
		for s = 1, math.min(#Looks.Shirts, 12) do
			look.shirt = s
			dump(VC.Preview(look, "Islander", 1), roblox.Vector3.new(-(s - 1) * 4, -7, 0))
		end
	end
	print("bodies", table.concat(bodies, ","))
elseif mode == "scardemo" then
	-- 0.1.357: scar layers with slider settings, heads only, front + 3/4 (lune run ... out.json scardemo)
	local L = Looks.ScarLayer
	local function with(t, k)
		local s = L(t)
		for key, v in k or {} do
			s[key] = v
		end
		return s
	end
	local demos = {
		{ "F6D0AA", { L(2) } },
		{ "C68C62", { L(5), with(6, { x = -28, y = -18 }), with(9, { o = 70 }) } },
		{ "7C5236", { with(2, { x = 0, y = -5, r = 45, w = 180, l = 150 }), with(15, { x = -30, y = 30 }) } },
		{ "EABE96", { L(3), with(10, { o = 55 }), with(12, { x = 24, r = 20 }) } },
		{ "A06C48", { with(4, { x = 26, y = 26, r = 30, w = 70, l = 70 }), with(14, { o = 40 }), L(11) } },
	}
	for i, d in demos do
		local look = Looks.Default()
		look.skin, look.hair, look.hair1 = d[1], 3, "1C1A22"
		look.scars = d[2]
		for vi, yaw in { 0, 0.6 } do
			local m = VC.Preview(look, "Islander", 1)
			local drop = {}
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and p:GetAttribute("Limb") ~= "Head" and p.Name ~= "Root" then
					table.insert(drop, p)
				end
			end
			for _, p in drop do
				p:Destroy()
			end
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					p.CFrame = roblox.CFrame.Angles(0, -yaw, 0) * p.CFrame
				end
			end
			dump(m, roblox.Vector3.new(-((i - 1) * 2 + (vi - 1)) * 2.6, -4.2, 0))
		end
	end
elseif mode == "tile" then
	-- 0.1.63: one creator option tile (Menu TILE_VIEW numbers, kept in step by hand): args category, option index
	local TORSO = { UpperTorso = true, LowerTorso = true, LeftUpperArm = true, RightUpperArm = true, LeftLowerArm = true, RightLowerArm = true, LeftHand = true, RightHand = true }
	local LEGS = { LowerTorso = true, LeftUpperLeg = true, RightUpperLeg = true, LeftLowerLeg = true, RightLowerLeg = true, LeftFoot = true, RightFoot = true }
	local VIEW = { -- yaw, pitch, limbs, fit, margin (Menu TILE_VIEW, kept in step by hand)
		hair = { 0.55, 0.2, { Head = true }, nil, 1.08 }, eyes = { 0, 0.05, { Head = true }, "VoxelHead", 1.02 }, mouth = { 0, 0.05, { Head = true }, "VoxelHead", 1.02 },
		beard = { 0.35, 0.05, { Head = true }, nil, 1.04 }, scar = { 0, 0.05, { Head = true }, "VoxelHead", 1.02 },
		shirt = { 0.4, 0.12, TORSO }, pants = { 0.4, 0.12, LEGS },
		shoes = { 0.6, 0.45, { LeftLowerLeg = true, RightLowerLeg = true, LeftFoot = true, RightFoot = true } }, body = { 0.35, 0.08 },
	}
	local cat, n = process.args[4], tonumber(process.args[5])
	local v = VIEW[cat]
	local look = Looks.Random(rng(4))
	look[cat] = n
	if cat == "scar" then
		look.scars = { Looks.ScarLayer(n) }
	end
	local m = VC.Preview(look, "Islander", 1)
	if v[3] then
		local drop = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and not v[3][d:GetAttribute("Limb") or ""] then
				table.insert(drop, d)
			end
		end
		for _, d in drop do
			d:Destroy()
		end
	end
	dump(m, roblox.Vector3.new(0, 0, 0))
	local pos, at = VC.FitCamera(m, v[1], v[2], 38, v[4], v[5])
	out.camera = { pos = { pos.X, pos.Y, pos.Z }, at = { at.X, at.Y, at.Z }, fov = 38 }
elseif mode == "heads" then
	-- 0.1.237: head close-ups of one category, two views each (3/4 front + 3/4 back for hair, front + 3/4 for the
	-- face ones): lune run tools/export_char.luau x.rbxlx out.json heads hair|beard|scar|eyes|mouth [first] [last]
	-- then render_parts.py out.json out.png front <w> <h>. Prints the block count of each head.
	local cat = process.args[4] or "hair"
	local list = ({ hair = Looks.Hair, beard = Looks.Beards, scar = Looks.Scars, eyes = Looks.Eyes, mouth = Looks.Mouths, eyeStyle = Looks.EyeStyles })[cat]
	local first, last = tonumber(process.args[5]) or 1, tonumber(process.args[6]) or #list
	local COLS = 6
	local tints = { "462C1E", "1C1A22", "C48646", "C42A2E", "F4F4F4", "7A4A28", "3880EC", "96989F" }
	local skins = { "F6D0AA", "D6A478", "A06C48", "FFE2C4", "7C5236", "EABE96" }
	local views = cat == "hair" and { 0.6, math.pi + 0.6 } or { 0, 0.75 }
	local n = 0
	for i = first, last do
		n += 1
		local look = Looks.Default()
		look[cat] = i
		if cat == "scar" then -- 0.1.357: scars are layers
			look.scars = { Looks.ScarLayer(i) }
		end
		look.hair1 = tints[(i % #tints) + 1]
		look.hair2 = tints[((i + 3) % #tints) + 1]
		look.skin = skins[(i % #skins) + 1]
		if cat == "beard" or cat == "scar" then
			look.hair = 3
		end
		local col, row = (n - 1) % COLS, (n - 1) // COLS
		for vi, yaw in views do
			local m = VC.Preview(look, "Islander", 1)
			local drop = {}
			local count = 0
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") and d.Name ~= "Root" then
					if d:GetAttribute("Limb") ~= "Head" then
						table.insert(drop, d)
					elseif d.Transparency < 1 then
						count += 1
					end
				end
			end
			for _, d in drop do
				d:Destroy()
			end
			if vi == 1 then
				print(string.format("%s %d %s: %d head blocks", cat, i, list[i], count))
			end
			local at = roblox.CFrame.new(-(col * 6.4 + (vi - 1) * 2.7), 40 - row * 3.2, 0) * roblox.CFrame.Angles(0, yaw, 0) * roblox.CFrame.new(0, -5.6, 0) -- (-x: the front render mirrors x)
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") and (d.Transparency < 0.98 or d:FindFirstChild("FaceDecal")) then
					local cf = at * d.CFrame
					local c = d.Color
					if d.Transparency < 0.98 then
						table.insert(out.parts, { shape = "Block", cf = cfArr(cf), size = { d.Size.X, d.Size.Y, d.Size.Z }, color = { c.R, c.G, c.B }, mat = "SmoothPlastic", t = 0 })
					end
					local dec = d:FindFirstChild("FaceDecal")
					if dec then
						local tc = dec.Color3
						table.insert(out.parts, { img = imgPath(dec:GetAttribute("Img")), cf = cfArr(cf * roblox.CFrame.new(0, 0, -0.012)), size = { d.Size.X, d.Size.Y, 0 }, color = { tc.R, tc.G, tc.B }, a = 1 - dec.Transparency })
					end
				end
			end
		end
	end
elseif mode == "races" then
	-- every variant of the races with body parts (wings / fins / horns), seen from behind-left so backs show too
	local r = rng(11)
	local list = {}
	for _, h in Looks.Heritages do
		if h.id ~= "Islander" then
			for vi = 1, #h.variants do
				table.insert(list, { h.id, vi })
			end
		end
	end
	for i, h in list do
		dump(VC.Preview(Looks.Random(r), h[1], h[2]), roblox.Vector3.new((i - 1) * 5, 0, 0))
	end
else
	local r = rng(7)
	local hers = { { "Islander", 1 }, { "Skyborn", 1 }, { "Skyborn", 3 }, { "Tidekin", 2 }, { "Beastkin", 1 }, { "Beastkin", 2 }, { "Oni", 1 }, { "Oni", 3 }, { "Cinderwing", 1 } }
	for i, h in hers do
		local look = Looks.Random(r)
		dump(VC.Preview(look, h[1], h[2]), roblox.Vector3.new((i - 1) * 5, 0, 0))
	end
end
fs.writeFile(process.args[2], serde.encode("json", out))
print(#out.parts, "parts")
