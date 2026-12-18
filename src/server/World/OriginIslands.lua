-- Origin home islands (R5, owner 28 Nov 2026: every Origin starts on an island of its own). Small Lv 1-5 islands
-- west of Daybreak (Config/Islands, `origin`). Coordinates are local and unturned: +Z = the front, which faces
-- Daybreak once the island turns, so every island has its jetty + spawn on the +Z side. Docks stay at local +-x and
-- the shipyard group (Shipwright, Tavern Keeper, Courier Gull Post) is placed and turned by WorldBuilder.
--   Bastion Rock      (Marine Cadet)   Navy Branch 167 (0.1.163): the walled harbor (sea wall, gun bastions, sea gate,
--                                      signal tower, frigates at the pier), HQ + barracks, the cadet academy on its plateau
--   Smuggler's Hollow (Bounty Hunter)  a cave in a sea cliff over a wharf town: the Rusty Hook bar + a wanted wall
--   Rumhold           (Outlaw)         the pirate haven (0.1.129 O2, id ShackleReef): a bay town of lashed ships and
--                                      stilt houses; the Marine prison hulk on Shackle Reef at the tip, the escapees' camp
--   Inkwell Isle      (Relic Seeker)   a library on a hill with a reading tower, old ruins looted by tomb robbers
-- Our own places and names.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Kit = require(script.Parent.Kit)
local Jail = require(script.Parent.Jail)
local L = require(script.Parent.IslandLayouts)
local Outline = require(ReplicatedStorage.Shared.Modules.IslandOutline)
local P, Cyl, Ball = Kit.P, Kit.Cyl, Kit.Ball
local M = Enum.Material

local OI = {}

local GROUND = 7.6
local SOUTH = math.pi / 2 -- stairs angle toward +Z (the front)
local WOOD = Color3.fromRGB(150, 108, 70)
local DARK = Color3.fromRGB(84, 60, 44)
local IRON = Color3.fromRGB(70, 68, 66)
local STRAW = Color3.fromRGB(222, 186, 104)

local function v(x, z)
	return Vector2.new(x, z)
end

local decor = Kit.decor

-- a dirt / sand path through points (x, z); alternating heights so bends never share a top face
local pathK = 0
local function path(ctx, pts, width, color, mat)
	for i = 2, #pts do
		local a, b = ctx.at(pts[i - 1].X, pts[i - 1].Y), ctx.at(pts[i].X, pts[i].Y)
		local y = math.max(a.Y, b.Y)
		a, b = Vector3.new(a.X, y, a.Z), Vector3.new(b.X, y, b.Z)
		pathK += 1
		local dy = 0.1 + (pathK % 3) * 0.04
		local mid, len = (a + b) / 2, (b - a).Magnitude
		P(Vector3.new(width or 8, 0.3, len + (width or 8) * 0.6), color or Color3.fromRGB(184, 140, 96), CFrame.lookAt(mid + Vector3.new(0, dy, 0), b + Vector3.new(0, dy, 0)), { material = mat or M.Ground })
		ctx.reserve((pts[i - 1].X + pts[i].X) / 2, (pts[i - 1].Y + pts[i].Y) / 2, len / 2 + 3)
	end
end

-- the front jetty on posts, out from the beach toward Daybreak, with a rowboat
local function jetty(ctx)
	local r = ctx.r
	local z0, z1 = r - 6, r + 46
	P(Vector3.new(10, 0.8, z1 - z0), WOOD, CFrame.new(ctx.c + Vector3.new(0, GROUND - 1.2, (z0 + z1) / 2)), { material = M.WoodPlanks })
	for z = z0 + 4, z1, 8 do
		for _, sx in ipairs({ -1, 1 }) do
			P(Vector3.new(1.2, GROUND + 4, 1.2), DARK, CFrame.new(ctx.c + Vector3.new(sx * 5.4, (GROUND + 4) / 2 - 2.6, z)), { material = M.Wood })
		end
	end
	Kit.Rowboat(CFrame.new(ctx.c + Vector3.new(-10, 0.4, z1 - 12)) * CFrame.Angles(0, 0.2, 0), Color3.fromRGB(110, 150, 190))
	Kit.Lamp(ctx.c + Vector3.new(4.5, GROUND - 0.8, z1 - 2))
	ctx.reserve(0, r - 20, 14)
end

local function campfire(ctx, x, z)
	local c = ctx.at(x, z)
	Cyl(0.6, 6, Color3.fromRGB(120, 116, 110), c + Vector3.new(0, 0.3, 0), { material = M.Slate })
	for i = 0, 4 do
		P(Vector3.new(0.9, 0.9, 4), DARK, CFrame.new(c + Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, i * math.pi / 5, 0.25), decor({ material = M.Wood, collide = false }))
	end
	local flame = Ball(1.8, Color3.fromRGB(255, 160, 60), c + Vector3.new(0, 1.8, 0), decor({ material = M.Neon, collide = false, transparency = 0.15 }))
	local f = Instance.new("Fire")
	f.Size = 5
	f.Heat = 8
	f.Parent = flame
	local light = Instance.new("PointLight")
	light.Range = 26
	light.Brightness = 2
	light.Color = Color3.fromRGB(255, 180, 100)
	light.Parent = flame
	-- log seats round it
	for i = 0, 2 do
		local a = i / 3 * math.pi * 2 + 0.5
		P(Vector3.new(5, 1.4, 1.4), WOOD, CFrame.new(c + Vector3.new(math.cos(a) * 6, 0.7, math.sin(a) * 6)) * CFrame.Angles(0, -a + math.pi / 2, 0), { material = M.Wood })
	end
	ctx.reserve(x, z, 9)
end

local function spawnPoint(ctx, x, z)
	local spawnPart = P(Vector3.new(8, 1, 8), Color3.fromRGB(255, 240, 160), CFrame.new(ctx.at(x, z) + Vector3.new(0, 0.2, 0)), { name = "SpawnPoint", material = M.Neon, transparency = 1, collide = false, shadow = false })
	spawnPart:SetAttribute("Island", ctx.island.id)
	CollectionService:AddTag(spawnPart, "IslandSpawn")
end

-- trees, bushes and flowers on whatever is still free
local function greenery(ctx, trees, kind)
	local rng = Kit.rng
	local r = ctx.r
	for _ = 1, trees do
		local x, z = rng:NextNumber(-r, r), rng:NextNumber(-r, r)
		if ctx.free(x, z, 7) then
			if kind == "palm" then
				Kit.Palm(ctx.at(x, z))
			elseif kind == "pine" or (kind == "mixed" and rng:NextNumber() > 0.6) then
				Kit.PineTree(ctx.at(x, z), rng:NextNumber(0.8, 1.2))
			else
				Kit.RoundTree(ctx.at(x, z), rng:NextNumber(0.85, 1.25))
			end
			ctx.reserve(x, z, 6)
		end
	end
	for _ = 1, math.floor(trees * 0.6) do
		local x, z = rng:NextNumber(-r, r), rng:NextNumber(-r, r)
		if ctx.free(x, z, 3) then
			if rng:NextNumber() > 0.55 then
				Kit.Flowers(ctx.at(x, z), 4, 6)
			else
				Kit.Bush(ctx.at(x, z), rng:NextNumber(2.5, 4))
			end
		end
	end
end

local function shoreRocks(ctx, n, skip)
	local rng = Kit.rng
	local r = ctx.r
	for i = 1, n do
		local a = i / n * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
		local d = r + rng:NextNumber(-8, 16)
		local x, z = math.cos(a) * d, math.sin(a) * d
		local front = z > r - 40 and math.abs(x) < 30
		local docks = math.abs(z) < 30 and math.abs(x) > r - 50
		local bay = Outline.InBay(ctx.island, a) > 0 -- 0.1.129: Rumhold's bay stays open water
		if not front and not docks and not bay and not (skip and skip(x, z)) then
			if i % 3 == 0 then
				Kit.RockCluster(ctx.c + Vector3.new(x, -0.5, z), rng:NextNumber(6, 10))
			else
				Kit.Rock(ctx.c + Vector3.new(x, -0.5, z), rng:NextNumber(5, 10))
			end
		end
	end
end

-- a training dummy: post, crossbar arms, straw body and head
local function dummy(cf)
	P(Vector3.new(0.6, 6, 0.6), DARK, cf * CFrame.new(0, 3, 0), { material = M.Wood })
	P(Vector3.new(4.5, 0.5, 0.5), DARK, cf * CFrame.new(0, 4.6, 0), decor({ material = M.Wood }))
	P(Vector3.new(2.2, 2.6, 1.6), STRAW, cf * CFrame.new(0, 4, 0), decor({ material = M.Plaster }))
	P(Vector3.new(1.6, 1.6, 1.6), STRAW, cf * CFrame.new(0, 6.2, 0), decor({ material = M.Plaster }))
end

local function guide(ctx, api, x, z, face, extra)
	local Quests = require(ReplicatedStorage.Shared.Config.Quests)
	local e = { SubTitle = "📜 Quests" }
	for k, val in pairs(extra or {}) do
		e[k] = val
	end
	api.npc(ctx, "Guide", Quests.Guide[ctx.island.id] or "Guide", Color3.fromRGB(255, 200, 90), nil, x, z, e, face)
end

-- R5 0.1.28: the island's Trader (Config/IslandTrades) swaps its monster material for goods
local function trader(ctx, api, x, z, face)
	local t = require(ReplicatedStorage.Shared.Config.IslandTrades).ByIsland[ctx.island.id]
	if t then
		api.npc(ctx, "Trader", t.name, Color3.fromRGB(120, 210, 160), nil, x, z, { SubTitle = "🔁 Trades" }, face)
	end
end

-- ===================================================================================================================
-- Smuggler's Hollow (Bounty Hunter): a cliff with a cave mouth at the back, the wharf town in front of it
local function smugglersHollow(ctx, api)
	local ROCKC = Color3.fromRGB(120, 112, 104)
	L.Tiers(ctx, { { x = 0, z = -74, r = 60, h = 24, force = true, cap = { dx = 0, dz = -10, r = 34, h = 12 } } })
	-- the cave mouth in the cliff face: dark hollow, timber frame, lanterns
	local mouth = ctx.c + Vector3.new(0, GROUND, -74 + 61)
	P(Vector3.new(16, 14, 4), Color3.fromRGB(26, 22, 22), CFrame.new(mouth + Vector3.new(0, 7, -1)), { material = M.Slate })
	for _, sx in ipairs({ -1, 1 }) do
		P(Vector3.new(1.6, 15, 1.6), DARK, CFrame.new(mouth + Vector3.new(sx * 8.6, 7.5, 2.4)), { material = M.Wood })
		Kit.Lamp(mouth + Vector3.new(sx * 11, 0, 4))
	end
	P(Vector3.new(19, 1.6, 1.8), DARK, CFrame.new(mouth + Vector3.new(0, 15, 2.4)), { material = M.Wood })
	Kit.Sign("THE HOLLOW", CFrame.new(mouth + Vector3.new(0, 17.6, 2.8)), Vector2.new(14, 3), Color3.fromRGB(255, 220, 150), Color3.fromRGB(60, 44, 34))
	-- rails + crates running into the cave (smuggled cargo)
	for k = 0, 5 do
		P(Vector3.new(6, 0.3, 1), DARK, CFrame.new(mouth + Vector3.new(0, 0.2, 6 + k * 4)), decor({ material = M.Wood }))
	end
	for _, sx in ipairs({ -1.6, 1.6 }) do
		P(Vector3.new(0.3, 0.3, 24), IRON, CFrame.new(mouth + Vector3.new(sx, 0.5, 16)), decor({ material = M.Metal }))
	end
	Kit.CrateStack(mouth + Vector3.new(-7, 0, 10))
	Kit.Barrel(mouth + Vector3.new(7, 0.5, 12))
	ctx.reserve(0, -2, 14)
	-- the Rusty Hook (bar + general store inside)
	local barAt = ctx.at(-34, 30)
	local face = ctx.at(0, 52)
	Kit.House(CFrame.lookAt(barAt, Vector3.new(face.X, barAt.Y, face.Z)), 24, 18, Color3.fromRGB(150, 110, 78), Color3.fromRGB(96, 62, 48), {
		floors = 1, floorHeight = 11, hollow = "tavern", sign = "RUSTY HOOK", trim = DARK, timber = true,
	})
	ctx.reserve(-34, 30, 16)
	local dirIn = (v(-34, 30) - v(0, 52)).Unit
	local spot = v(-34, 30) + dirIn * Kit.InteriorSpot(18)
	api.npc(ctx, "Shop", "Rusty Hook Bar", Color3.fromRGB(240, 170, 80), "bandana", spot.X, spot.Y, { SubTitle = "Shop", Lift = barAt.Y + 1.4 - GROUND }, v(0, 52))
	-- the wanted wall: a plank wall full of posters, the Bounty Board stands in front of it (Bounty Hunters start here)
	local wall = CFrame.lookAt(ctx.at(30, 28), ctx.at(10, 60))
	P(Vector3.new(16, 9, 1), WOOD, wall * CFrame.new(0, 4.5, 0), { material = M.WoodPlanks })
	local rng = Kit.rng
	for k = 0, 9 do
		local px, py = -6 + (k % 5) * 3, 2.6 + math.floor(k / 5) * 3.6
		P(Vector3.new(2.2, 2.8, 0.12), Color3.fromRGB(240, 226, 190):Lerp(Color3.fromRGB(220, 200, 150), rng:NextNumber()), wall * CFrame.new(px, py, -0.56) * CFrame.Angles(0, 0, rng:NextNumber(-0.1, 0.1)), decor({ material = M.SmoothPlastic, collide = false }))
	end
	ctx.reserve(30, 28, 10)
	api.npc(ctx, "BossBoard", "Bounty Board", Color3.fromRGB(255, 220, 120), nil, 22, 42, { SubTitle = "Bosses & Bounties" }, v(10, 80))
	guide(ctx, api, -4, 60, v(0, 100))
	trader(ctx, api, -24, 102, v(0, 102))
	-- market stalls + lamps along the wharf street
	Kit.Stall(CFrame.lookAt(ctx.at(-14, 84), ctx.at(0, 84)), Color3.fromRGB(200, 150, 60))
	Kit.Stall(CFrame.lookAt(ctx.at(14, 90), ctx.at(0, 90)), Color3.fromRGB(150, 70, 60))
	for _, l in ipairs({ v(-8, 70), v(8, 104), v(-8, 120) }) do
		Kit.Lamp(ctx.at(l.X, l.Y))
	end
	path(ctx, { v(0, 134), v(0, 100), v(0, 60), v(0, 14) }, 9, Color3.fromRGB(150, 130, 110), M.WoodPlanks)
	path(ctx, { v(12, 56), v(44, 56), v(60, 52) }, 6)
	campfire(ctx, 56, 86)
	jetty(ctx)
	spawnPoint(ctx, 0, 116)
	-- rocky scrub: boulders and few trees
	for _ = 1, 14 do
		local x, z = rng:NextNumber(-140, 140), rng:NextNumber(-140, 140)
		if ctx.free(x, z, 6) then
			Kit.Rock(ctx.at(x, z), rng:NextNumber(5, 9), ROCKC)
		end
	end
	greenery(ctx, 40, "mixed")
	shoreRocks(ctx, 44)
end

-- ===================================================================================================================
-- Rumhold (Outlaw; O2 0.1.129, owner 7 Dec 2026, docs/Plan-Origins-v2.md sec 3): Shackle Reef grew into the pirate
-- haven. Front (+Z, toward Daybreak) = the bay town: a bay cut into the cliffs (Islands `bay` -> IslandOutline), three
-- old ships lashed together as docks, stilt houses over the water, red lanterns, the haven's skull flags and the NPC
-- spots (Black Market, Fence, Smith, Tavern, the chief's hall on a rise). Back (-Z) = Shackle Reef: the wrecked Marine
-- prison hulk (white hull, blue stripe, the Marine sail), the escapees' camp where Rattle Jack stands (Outlaw spawn),
-- a coral reef. Shop contents are phase O3 (lane S3); the coast guns spawn at runtime from Config/CoastBatteries (O8).
local RED = Color3.fromRGB(200, 40, 36)
local FLAG_BLACK = Color3.fromRGB(32, 30, 34)
local MARINE_BLUE = Color3.fromRGB(40, 90, 180)
local PLANK = Color3.fromRGB(150, 110, 74)

-- a flagpole whose cloth Controllers/SailCloth paints with a SailArt.Island emblem (tagged here, so FlagDress skips it)
local function emblemFlag(pos, height, emblem, cloth, k)
	k = k or 1
	P(Vector3.new(0.6, height, 0.6), DARK, CFrame.new(pos + Vector3.new(0, height / 2, 0)), { material = M.Wood })
	P(Vector3.new(1, 1, 1), IRON, CFrame.new(pos + Vector3.new(0, height + 0.4, 0)), decor({ material = M.Metal }))
	local f = P(Vector3.new(5 * k, 3.2 * k, 0.15), cloth or FLAG_BLACK, CFrame.new(pos + Vector3.new(2.5 * k + 0.3, height - 1.8 * k, 0)), decor({ material = M.Fabric, collide = false }))
	f:SetAttribute("Emblem", emblem or "Pirate")
	CollectionService:AddTag(f, "IslandFlag")
	return f
end

-- a red paper lantern hanging from pos (its cord top); light = a red glow at night (Atmos switches TownLight)
local function redLantern(pos, light)
	P(Vector3.new(0.15, 0.8, 0.15), DARK, CFrame.new(pos - Vector3.new(0, 0.4, 0)), decor({ collide = false, shadow = false }))
	P(Vector3.new(1.5, 0.25, 1.5), DARK, CFrame.new(pos - Vector3.new(0, 0.9, 0)), decor({ collide = false }))
	local b = P(Vector3.new(1.3, 1.6, 1.3), RED, CFrame.new(pos - Vector3.new(0, 1.85, 0)), decor({ material = M.Neon, collide = false }))
	P(Vector3.new(1.5, 0.25, 1.5), DARK, CFrame.new(pos - Vector3.new(0, 2.8, 0)), decor({ collide = false }))
	if light then
		local l = Instance.new("PointLight")
		l.Range = 16
		l.Brightness = 1.4
		l.Color = Color3.fromRGB(255, 96, 70)
		l.Parent = b
		CollectionService:AddTag(l, "TownLight")
	end
end

-- a rope between two points with red lanterns hanging along its sag
local function lanternLine(a, b, every)
	local len = (b - a).Magnitude
	local n = math.max(2, math.floor(len / (every or 6)))
	local sag = math.min(3, len * 0.08)
	local prev = a
	for i = 1, n do
		local t = i / n
		local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * sag, 0)
		local mid = (prev + p) / 2
		P(Vector3.new(0.12, 0.12, (p - prev).Magnitude), Color3.fromRGB(60, 46, 36), CFrame.lookAt(mid, p), decor({ collide = false, shadow = false }))
		if i < n then
			redLantern(p, i % 2 == 1)
		end
		prev = p
	end
end

-- a wooden post with a red lantern on an arm; returns the post top (for lantern lines)
local function lanternPost(pos, h)
	h = h or 7
	P(Vector3.new(0.7, h, 0.7), DARK, CFrame.new(pos + Vector3.new(0, h / 2, 0)), { material = M.Wood })
	P(Vector3.new(0.5, 0.5, 2.4), DARK, CFrame.new(pos + Vector3.new(0, h - 0.4, 1)), decor({ material = M.Wood }))
	redLantern(pos + Vector3.new(0, h - 0.6, 2), true)
	return pos + Vector3.new(0, h - 0.2, 0)
end

-- an old ship moored for good as a dock: cf = deck centre at deck height, -Z = the bow. Stepped hull blocks taper to
-- bow and stern, a stern castle, stub masts with furled / torn sails. Returns the mast tops (lantern lines).
local function oldShip(cf, n, beam, hull, band, opts)
	opts = opts or {}
	local seg = 6
	for k = -n, n do
		local t = math.abs(k) / (n + 0.6)
		local w = beam * (1 - t * t * 0.6)
		local c = cf * CFrame.new(0, 0, k * seg)
		P(Vector3.new(w, 9, seg + 0.05), hull:Lerp(Color3.fromRGB(58, 44, 34), (k % 2) * 0.18), c * CFrame.new(0, -5, 0), { material = M.WoodPlanks })
		P(Vector3.new(w + 0.3, 1, seg + 0.1), band, c * CFrame.new(0, -1.4, 0), decor({ material = M.WoodPlanks }))
		P(Vector3.new(w + 0.2, 1.6, seg + 0.1), Color3.fromRGB(84, 98, 82), c * CFrame.new(0, -8.4, 0), decor({ material = M.Slate })) -- weed + barnacles
		P(Vector3.new(w - 1.4, 0.5, seg), Color3.fromRGB(176, 134, 90):Lerp(Color3.fromRGB(150, 110, 74), (k % 2) * 0.5), c * CFrame.new(0, -0.25, 0), { material = M.WoodPlanks })
		for _, sx in ipairs({ -1, 1 }) do
			P(Vector3.new(0.7, 1.4, seg + 0.05), hull:Lerp(Color3.new(0, 0, 0), 0.2), c * CFrame.new(sx * (w / 2 - 0.35), 0.7, 0), { material = M.Wood })
		end
	end
	-- prow + bowsprit
	local bow = cf * CFrame.new(0, 0, -(n + 0.5) * seg - 1.5)
	P(Vector3.new(beam * 0.3, 10, 3), hull, bow * CFrame.new(0, -4, 0), { material = M.WoodPlanks })
	P(Vector3.new(1.2, 1.2, 14), DARK, bow * CFrame.new(0, 2, -5) * CFrame.Angles(math.rad(18), 0, 0), decor({ material = M.Wood }))
	-- stern castle with a door, windows and a lantern (castle = false: a flush deck, boarded from the stern)
	local sternZ = (n - 0.6) * seg
	local sw = beam * 0.72
	if opts.castle ~= false then
	P(Vector3.new(sw, 4.6, 9), hull:Lerp(Color3.fromRGB(120, 86, 56), 0.4), cf * CFrame.new(0, 2.3, sternZ), { material = M.WoodPlanks })
	P(Vector3.new(sw + 1, 0.6, 10), DARK, cf * CFrame.new(0, 4.9, sternZ), { material = M.Wood })
	P(Vector3.new(2.6, 3.4, 0.3), Color3.fromRGB(40, 30, 26), cf * CFrame.new(0, 1.7, sternZ - 4.6), decor({ collide = false }))
	for _, sx in ipairs({ -1, 1 }) do
		P(Vector3.new(1.8, 1.4, 0.3), Color3.fromRGB(255, 190, 120), cf * CFrame.new(sx * sw * 0.3, 2.8, sternZ + 4.6), decor({ material = M.Neon, collide = false }))
	end
	redLantern((cf * CFrame.new(sw / 2 - 0.6, 5.2, sternZ - 4.8)).Position, false)
	end
	-- masts
	local tops = {}
	for i, mz in ipairs(opts.masts or { -seg }) do
		local h = (opts.broken and i == 1) and 9 or 20
		local foot = (cf * CFrame.new(0, 0, mz)).Position
		Cyl(h, 1.5, Color3.fromRGB(110, 80, 56), foot + Vector3.new(0, h / 2, 0), { material = M.Wood })
		if h > 10 then
			local yard = cf * CFrame.new(0, h - 4, mz)
			P(Vector3.new(beam + 2, 0.7, 0.7), DARK, yard, decor({ material = M.Wood }))
			-- a furled sail along the yard, a torn one below it
			P(Vector3.new(beam, 1.4, 1.4), Color3.fromRGB(214, 200, 170), yard * CFrame.new(0, -0.9, 0), decor({ material = M.Fabric, collide = false }))
			P(Vector3.new(beam * 0.55, 6, 0.2), Color3.fromRGB(200, 186, 156), yard * CFrame.new(-beam * 0.18, -4.6, 0) * CFrame.Angles(0, 0, 0.08), decor({ material = M.Fabric, collide = false }))
		end
		table.insert(tops, foot + Vector3.new(0, h - 1, 0))
	end
	return tops
end

-- a house on stilts over the water's edge: plank deck at GROUND on posts, a small timber house, a ladder
local function stiltHouse(ctx, x, z, face, w, d, wall, roof, sign)
	local at = Vector3.new(ctx.c.X + x, GROUND, z)
	local cf = CFrame.lookAt(at, Vector3.new(ctx.c.X + face.X, GROUND, face.Y))
	P(Vector3.new(w + 5, 0.8, d + 5), PLANK, cf * CFrame.new(0, -0.4, 1), { material = M.WoodPlanks })
	for _, sx in ipairs({ -1, 0, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			P(Vector3.new(1.1, 13, 1.1), DARK, cf * CFrame.new(sx * (w / 2 + 2), -6.9, 1 + sz * (d / 2 + 2)), decor({ material = M.Wood, collide = false }))
		end
	end
	for _, sx in ipairs({ -1, 1 }) do -- a rail along the porch
		P(Vector3.new(0.4, 1.2, 0.4), DARK, cf * CFrame.new(sx * (w / 2 + 2.2), 0.6, -(d / 2 + 2.2)), decor({ material = M.Wood }))
	end
	Kit.House(cf * CFrame.new(0, 0, 1.5), w, d, wall, roof, { floors = 1, floorHeight = 9, trim = DARK, timber = true, sign = sign })
	redLantern((cf * CFrame.new(w / 2 - 0.5, 7.6, -d / 2 + 0.6)).Position, true)
	ctx.reserve(x, z, math.max(w, d) / 2 + 4)
	return cf
end

-- the smith's open forge: lean-to on posts, stone hearth with glowing coals, chimney, anvil, quench barrel
local function forge(ctx, x, z, face)
	local at = ctx.at(x, z)
	local cf = CFrame.lookAt(at, ctx.at(face.X, face.Y))
	for _, c in ipairs({ { -6, -4, 9 }, { 6, -4, 9 }, { -6, 4, 7 }, { 6, 4, 7 } }) do
		P(Vector3.new(0.9, c[3], 0.9), DARK, cf * CFrame.new(c[1], c[3] / 2, c[2]), { material = M.Wood })
	end
	P(Vector3.new(14, 0.6, 11), Color3.fromRGB(110, 46, 40), cf * CFrame.new(0, 8.2, 0) * CFrame.Angles(math.rad(-10), 0, 0), { material = M.WoodPlanks })
	P(Vector3.new(6, 3, 4), Color3.fromRGB(120, 112, 104), cf * CFrame.new(0, 1.5, 2.6), { material = M.Cobblestone })
	local coals = P(Vector3.new(4.4, 0.4, 2.8), Color3.fromRGB(255, 120, 40), cf * CFrame.new(0, 3.1, 2.6), decor({ material = M.Neon, collide = false }))
	local fire = Instance.new("Fire")
	fire.Size = 3
	fire.Heat = 6
	fire.Parent = coals
	local light = Instance.new("PointLight")
	light.Range = 20
	light.Brightness = 1.6
	light.Color = Color3.fromRGB(255, 140, 70)
	light.Parent = coals
	P(Vector3.new(2.6, 10, 2.6), Color3.fromRGB(104, 98, 92), cf * CFrame.new(0, 5, 4.4), { material = M.Cobblestone })
	P(Vector3.new(1.2, 2, 1.2), IRON, cf * CFrame.new(-3.4, 1, -1.6), { material = M.Metal })
	P(Vector3.new(3.2, 0.9, 1.4), IRON, cf * CFrame.new(-3.4, 2.4, -1.6), { material = M.Metal })
	Kit.Barrel((cf * CFrame.new(4.2, 0, -1.4)).Position)
	Kit.Sign("FORGE", cf * CFrame.new(0, 9.4, -5.8), Vector2.new(7, 1.8), Color3.fromRGB(255, 200, 140), Color3.fromRGB(60, 40, 32))
	ctx.reserve(x, z, 10)
	return cf
end

-- a wooden lookout tower (four legs, braces, a railed platform, a roof, a ladder); returns the platform centre
local function watchtower(pos, h)
	for _, c in ipairs({ { -3.2, -3.2 }, { 3.2, -3.2 }, { -3.2, 3.2 }, { 3.2, 3.2 } }) do
		P(Vector3.new(1, h + 6, 1), DARK, CFrame.new(pos + Vector3.new(c[1], (h + 6) / 2, c[2])), { material = M.Wood })
	end
	for _, y in ipairs({ h * 0.35, h * 0.7 }) do
		for _, s in ipairs({ -1, 1 }) do
			P(Vector3.new(7.4, 0.5, 0.5), WOOD, CFrame.new(pos + Vector3.new(0, y, s * 3.2)), decor({ material = M.Wood }))
			P(Vector3.new(0.5, 0.5, 7.4), WOOD, CFrame.new(pos + Vector3.new(s * 3.2, y, 0)), decor({ material = M.Wood }))
		end
	end
	P(Vector3.new(9.5, 0.8, 9.5), PLANK, CFrame.new(pos + Vector3.new(0, h, 0)), { material = M.WoodPlanks })
	for _, s in ipairs({ -1, 1 }) do
		P(Vector3.new(9.5, 1, 0.4), WOOD, CFrame.new(pos + Vector3.new(0, h + 1.4, s * 4.6)), { material = M.Wood })
		P(Vector3.new(0.4, 1, 9.5), WOOD, CFrame.new(pos + Vector3.new(s * 4.6, h + 1.4, 0)), { material = M.Wood })
	end
	P(Vector3.new(10.5, 0.7, 10.5), Color3.fromRGB(110, 46, 40), CFrame.new(pos + Vector3.new(0, h + 6.2, 0)), { material = M.WoodPlanks })
	P(Vector3.new(6, 1.4, 6), Color3.fromRGB(96, 40, 36), CFrame.new(pos + Vector3.new(0, h + 7.2, 0)), decor({ material = M.WoodPlanks }))
	for y = 1.5, h - 1, 1.6 do -- ladder rungs on the town side
		P(Vector3.new(2.4, 0.3, 0.3), DARK, CFrame.new(pos + Vector3.new(0, y, 3.8)), decor({ material = M.Wood }))
	end
	redLantern(pos + Vector3.new(4.4, h + 5.6, 4.4), true)
	return pos + Vector3.new(0, h, 0)
end

-- the boom chain across the bay mouth: iron links sagging into the water between two rock posts, wooden floats
local function boomChain(ctx, a, b)
	local pa, pb = ctx.c + Vector3.new(a.X, 3.4, a.Y), ctx.c + Vector3.new(b.X, 3.4, b.Y)
	local dir = pb - pa
	local n = math.floor(dir.Magnitude / 1.7)
	for i = 0, n do
		local t = i / n
		local p = pa:Lerp(pb, t) - Vector3.new(0, math.sin(t * math.pi) * 4.1, 0) -- (0.1.204: at 3.8 the lowest link's face lay flush with the sea surface and flickered)
		P(Vector3.new(0.45, 1, 1.9), IRON, CFrame.lookAt(p, p + dir) * CFrame.Angles(0, 0, (i % 2) * math.pi / 2), decor({ material = M.Metal, collide = false, shadow = false }))
	end
	for k = 1, 5 do
		local p = pa:Lerp(pb, k / 6)
		Cyl(2.4, 3, Color3.fromRGB(120, 80, 50), Vector3.new(p.X, 0.5, p.Z), decor({ material = M.Wood, collide = false }))
	end
	for _, p in ipairs({ pa, pb }) do
		P(Vector3.new(4, 9, 4), Color3.fromRGB(110, 104, 98), CFrame.new(Vector3.new(p.X, 1, p.Z)), { material = M.Rock })
		P(Vector3.new(1.4, 1.4, 1.4), IRON, CFrame.new(p + Vector3.new(0, 2.4, 0)), decor({ material = M.Metal }))
	end
end

-- the reef past the tip: coral heads breaking the surface and dark rocks in the shallows (plain parts: EnvPart rocks
-- would be dropped to the sea floor by VoxelBase)
local function reef(ctx)
	local rng = Kit.rng
	local CORAL = { Color3.fromRGB(214, 120, 112), Color3.fromRGB(222, 160, 96), Color3.fromRGB(164, 116, 178), Color3.fromRGB(108, 172, 164) }
	for i = 1, 16 do
		local a = -math.pi / 2 + rng:NextNumber(-0.75, 0.75)
		local d = ctx.r + rng:NextNumber(0, 46)
		local p = ctx.c + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		if i % 4 == 0 then -- a dark rock stack breaking the surface
			local s = rng:NextNumber(6, 11)
			P(Vector3.new(s, s * 0.8, s * 0.9), Color3.fromRGB(96, 92, 88):Lerp(Color3.fromRGB(70, 84, 76), rng:NextNumber()), CFrame.new(p + Vector3.new(0, s * 0.12 - 1, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), rng:NextNumber(-0.15, 0.15)), { material = M.Rock })
		else -- a coral head: a mound of knobs, mostly just under the water, a few tips above it
			local col = CORAL[rng:NextInteger(1, #CORAL)]
			for k = 1, 7 do
				local top = k <= 2 and rng:NextNumber(0.2, 1.2) or rng:NextNumber(-1.6, -0.4)
				local sx, sz = rng:NextNumber(2.4, 5), rng:NextNumber(2.4, 5)
				P(Vector3.new(sx, 4, sz), col:Lerp(Color3.fromRGB(240, 230, 210), rng:NextNumber(0, 0.2)), CFrame.new(p + Vector3.new(rng:NextNumber(-5, 5), top - 2, rng:NextNumber(-5, 5))) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), decor({ material = M.Slate, collide = false }))
			end
		end
	end
end

-- the Marine prison hulk aground on the reef (S7 cutscene: a Marine prison ship): white hull with a blue stripe lying on
-- its side, barred cell windows, the stump of the mainmast still flying the torn Marine sail, the foremast on the sand
local function hulk(ctx)
	local base = CFrame.new(ctx.at(-30, -222)) * CFrame.Angles(0, 0.5, 0) * CFrame.Angles(0, 0, 0.28)
	local WHITE, GREY, BLUE = Color3.fromRGB(232, 232, 226), Color3.fromRGB(206, 210, 206), Color3.fromRGB(44, 80, 160)
	for k = -5, 5 do
		local w = 18 - math.abs(k) * 1.15
		local c = base * CFrame.new(0, 0, k * 6)
		P(Vector3.new(w, 13, 6.2), WHITE:Lerp(GREY, (k % 2) * 0.6), c * CFrame.new(0, 4.5, 0) * CFrame.Angles(k == 5 and 0.35 or 0, 0, 0), { material = M.WoodPlanks })
		P(Vector3.new(w + 0.4, 1.4, 6.3), BLUE, c * CFrame.new(0, 8.6, 0), decor({ material = M.WoodPlanks }))
		P(Vector3.new(w + 0.3, 2.4, 6.3), Color3.fromRGB(96, 110, 92), c * CFrame.new(0, -1.2, 0), decor({ material = M.Slate }))
		if math.abs(k) <= 4 then
			for bx = -1, 1 do -- a cell window with iron bars on the high side
				P(Vector3.new(0.25, 2.6, 0.25), IRON, c * CFrame.new(w / 2 + 0.2, 5, bx * 0.8), decor({ material = M.Metal, collide = false }))
			end
			P(Vector3.new(0.3, 2.8, 2.6), Color3.fromRGB(24, 20, 20), c * CFrame.new(w / 2 + 0.05, 5, 0), decor({ collide = false }))
		end
	end
	-- the mainmast stump with its yard and the torn Marine sail (anchor + star painted by SailCloth)
	local mast = base * CFrame.new(-1, 11, 4)
	P(Vector3.new(1.7, 18, 1.7), Color3.fromRGB(120, 88, 60), mast * CFrame.new(0, 9, 0), { material = M.Wood })
	P(Vector3.new(15, 0.8, 0.8), DARK, mast * CFrame.new(0, 16.4, 0), decor({ material = M.Wood }))
	local sail = P(Vector3.new(12.5, 8, 0.2), MARINE_BLUE, mast * CFrame.new(0, 11.8, 0.6), decor({ material = M.Fabric, collide = false }))
	sail:SetAttribute("Emblem", "MarineFlag")
	CollectionService:AddTag(sail, "IslandFlag")
	-- the broken foremast across the sand, a white sail with a blue stripe dragged under it
	local fore = CFrame.new(ctx.at(6, -196)) * CFrame.Angles(0, -0.7, 0)
	P(Vector3.new(1.8, 1.8, 36), Color3.fromRGB(120, 88, 60), fore * CFrame.new(0, 1, 0), { material = M.Wood })
	P(Vector3.new(12, 0.3, 10), Color3.fromRGB(236, 234, 226), fore * CFrame.new(5, 0.3, -6) * CFrame.Angles(0, 0.3, 0), decor({ material = M.Fabric, collide = false }))
	P(Vector3.new(12.1, 0.32, 2), BLUE, fore * CFrame.new(5, 0.32, -6) * CFrame.Angles(0, 0.3, 0), decor({ material = M.Fabric, collide = false }))
	-- chains + broken shackles half in the sand
	for k = 0, 9 do
		P(Vector3.new(0.5, 1.2, 1.6), IRON, CFrame.new(ctx.at(-62 + k * 1.4, -184 + k * 0.6) + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0.4, (k % 2) * math.pi / 2), decor({ material = M.Metal, collide = false }))
	end
	ctx.reserve(-30, -222, 36)
end

-- the escapees' camp between the wreck and the town: fire, lean-tos of driftwood and sailcloth, the runaways' flag
local function camp(ctx, cx, cz)
	campfire(ctx, cx, cz)
	local rng = Kit.rng
	for _, t in ipairs({ { -20, -10 }, { 18, -12 }, { -2, -22 } }) do
		local cf = CFrame.lookAt(ctx.at(cx + t[1], cz + t[2]), ctx.at(cx, cz))
		P(Vector3.new(7, 0.4, 6), Color3.fromRGB(214, 200, 170), cf * CFrame.new(0, 2.6, 1.2) * CFrame.Angles(math.rad(48), 0, 0), { material = M.Fabric })
		for _, sx in ipairs({ -3.2, 3.2 }) do
			P(Vector3.new(0.6, 4.6, 0.6), WOOD, cf * CFrame.new(sx, 2.3, -0.6), { material = M.Wood })
		end
		ctx.reserve(cx + t[1], cz + t[2], 6)
	end
	for k = 0, 2 do
		local p = ctx.at(cx - 10 + k * 3, cz + 12)
		Cyl(0.4, 1.6, IRON, p + Vector3.new(0, 0.3, 0), decor({ material = M.Metal, collide = false }))
		P(Vector3.new(0.4, 0.4, 2.2), IRON, CFrame.new(p + Vector3.new(0.9, 0.3, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), decor({ material = M.Metal, collide = false }))
	end
	emblemFlag(ctx.at(cx - 26, cz + 4), 12, "Shackles")
	Kit.Junk(ctx.at(cx + 26, cz + 6), 5)
end

local function shackleReef(ctx, api)
	local cx = ctx.c.X
	local function at(x, z, y)
		return Vector3.new(cx + x, y or GROUND, z)
	end
	-- the rise for the chief's hall + the two headlands framing the bay (cliffs straight into the water)
	L.Tiers(ctx, {
		{ x = 16, z = 28, r = 26, h = 10, force = true },
		{ x = -140, z = 194, r = 44, h = 15, force = true, cap = { dx = -14, dz = 8, r = 25, h = 10 } },
		{ x = 140, z = 194, r = 44, h = 15, force = true, cap = { dx = 14, dz = 8, r = 25, h = 10 } },
	})

	-- ===== the town: a plank square at the bay head, the quay over the water =====
	P(Vector3.new(44, 0.5, 30), Color3.fromRGB(138, 100, 66), CFrame.new(at(0, 99, GROUND - 0.2)), { material = M.WoodPlanks })
	P(Vector3.new(60, 0.8, 32), PLANK, CFrame.new(at(0, 130, GROUND - 0.45)), { material = M.WoodPlanks })
	for x = -27, 27, 9 do
		for _, z in ipairs({ 122, 134, 145 }) do
			P(Vector3.new(1.4, 14, 1.4), DARK, CFrame.new(at(x, z, GROUND - 7.6)), decor({ material = M.Wood, collide = false }))
		end
	end
	for _, x in ipairs({ -28, -14, 14, 28 }) do -- mooring bollards on the quay edge
		Cyl(1.6, 1.4, DARK, at(x, 145, GROUND + 0.8), { material = M.Wood })
	end
	ctx.reserve(0, 112, 34)
	-- the gate arch on the quay: RUMHOLD for every ship sailing in, the haven's flag on top
	for _, sx in ipairs({ -1, 1 }) do
		P(Vector3.new(1.6, 12, 1.6), DARK, CFrame.new(at(sx * 10, 140, GROUND + 6)), { material = M.Wood })
	end
	P(Vector3.new(23, 1.4, 1.8), DARK, CFrame.new(at(0, 140, GROUND + 12.4)), { material = M.Wood })
	Kit.Sign("RUMHOLD", CFrame.new(at(0, 140.6, GROUND + 10)), Vector2.new(15, 3.2), Color3.fromRGB(255, 214, 150), Color3.fromRGB(64, 30, 28))
	emblemFlag(at(-11, 140, GROUND + 13), 8, "Pirate", nil, 1.3)
	lanternLine(at(-10, 140, GROUND + 11.6), at(-27, 146, GROUND + 7), 5)
	lanternLine(at(10, 140, GROUND + 11.6), at(27, 146, GROUND + 7), 5)
	for _, x in ipairs({ -27, 27 }) do
		lanternPost(at(x, 146), 7)
	end
	local well = at(0, 96)
	Cyl(2.6, 7, Color3.fromRGB(120, 112, 104), well + Vector3.new(0, 1.3, 0), { material = M.Cobblestone })
	Cyl(0.3, 5.6, Color3.fromRGB(40, 60, 70), well + Vector3.new(0, 2.5, 0), decor({ collide = false }))
	for _, sx in ipairs({ -1, 1 }) do
		P(Vector3.new(0.6, 6, 0.6), DARK, CFrame.new(well + Vector3.new(sx * 3.2, 3, 0)), { material = M.Wood })
	end
	P(Vector3.new(7.4, 0.6, 0.6), DARK, CFrame.new(well + Vector3.new(0, 5.8, 0)), decor({ material = M.Wood }))
	P(Vector3.new(1.2, 1.4, 1.2), Color3.fromRGB(120, 86, 56), CFrame.new(well + Vector3.new(0, 4.4, 0)), decor({ material = M.Wood, collide = false }))
	for _, b in ipairs({ { -11, 0, math.pi / 2 }, { 11, 0, math.pi / 2 }, { 0, -10, 0 } }) do
		Kit.Bench(CFrame.new(at(b[1], 96 + b[2])) * CFrame.Angles(0, b[3], 0))
	end
	local gunCf = CFrame.lookAt(at(16, 140), at(16, 200))
	P(Vector3.new(4, 1.6, 5.4), WOOD, gunCf * CFrame.new(0, 1.2, 0), { material = M.Wood })
	Kit.CylCF(8, 1.7, IRON, gunCf * CFrame.new(0, 2.6, -2.4) * CFrame.Angles(math.rad(90) + math.rad(6), 0, 0), { material = M.Metal })
	for k, o in ipairs({ { 0, 0, 0 }, { 1.1, 0, 0 }, { 0.55, 0, 0.95 }, { 0.55, 0.9, 0.32 } }) do
		Ball(1.1, Color3.fromRGB(40, 40, 44), (gunCf * CFrame.new(3.6 + o[1], 0.55 + o[2], 2 + o[3])).Position, decor({ material = M.Metal, collide = k == 1 }))
	end
	Kit.PostSign("WANTED", at(-20, 110), Vector3.new(0, 0, 1), 5)
	for _, p in ipairs({ v(-24, 120), v(22, 124), v(-18, 136), v(26, 134) }) do
		if p.X < 0 then
			Kit.CrateStack(at(p.X, p.Y))
		else
			Kit.Barrel(at(p.X, p.Y, GROUND + 0.5))
		end
	end

	-- ===== three old ships lashed together as the haven's docks =====
	local deck = GROUND + 0.1
	local shipA = CFrame.new(at(0, 178, deck)) * CFrame.Angles(0, math.pi, 0) -- bows out to sea
	local topsA = oldShip(shipA, 4, 15, Color3.fromRGB(92, 64, 46), Color3.fromRGB(150, 44, 38), { masts = { -12, 8 }, castle = false })
	local shipB = CFrame.new(at(-34, 196, deck - 0.3)) * CFrame.Angles(0, math.pi + 0.14, 0)
	local topsB = oldShip(shipB, 3, 13, Color3.fromRGB(70, 74, 82), Color3.fromRGB(196, 160, 70), { masts = { -4 }, broken = true })
	local shipC = CFrame.new(at(36, 200, deck + 0.25)) * CFrame.Angles(0, math.pi - 0.16, 0)
	local topsC = oldShip(shipC, 3, 13, Color3.fromRGB(110, 70, 50), Color3.fromRGB(40, 40, 44), { masts = { -6 } })
	-- gangplanks: quay -> ship A's stern, ship A <-> B and C (lashed with ropes)
	local function plank(a, b, w)
		local mid = (a + b) / 2
		P(Vector3.new(w or 4, 0.5, (b - a).Magnitude + 1), Color3.fromRGB(160, 120, 80), CFrame.lookAt(mid + Vector3.new(0, 0.15, 0), b + Vector3.new(0, 0.15, 0)), { material = M.WoodPlanks })
	end
	plank(at(0, 145, GROUND - 0.1), at(0, 151.5, deck), 5)
	plank(at(-6.2, 192, deck), at(-26.5, 192, deck - 0.3), 4)
	plank(at(6.2, 194, deck), at(28.5, 194, deck + 0.25), 4)
	for _, z in ipairs({ 184, 200 }) do -- lashing ropes between the hulls
		for _, sx in ipairs({ -1, 1 }) do
			local a = at(sx * 6.5, z, deck + 1)
			local b = at(sx * 27.5, z + 4, deck + 1)
			local mid = (a + b) / 2
			P(Vector3.new(0.2, 0.2, (b - a).Magnitude), Color3.fromRGB(196, 170, 120), CFrame.lookAt(mid, b), decor({ collide = false, shadow = false }))
		end
	end
	lanternLine(topsA[1], topsB[1], 6)
	lanternLine(topsA[2], topsC[1], 6)
	lanternLine(topsA[1], topsA[2], 5)
	lanternLine(at(-27, 146, GROUND + 6.6), topsA[2] - Vector3.new(0, 8, 0), 6)
	emblemFlag(topsA[1] + Vector3.new(0, 1, 0), 6, "Pirate", nil, 1.4)
	emblemFlag(topsC[1] + Vector3.new(0, 1, 0), 5, "Pirate")
	for _, p in ipairs({ v(-3, 186), v(3, 160), v(-36, 186), v(38, 210) }) do
		Kit.Barrel(at(p.X, p.Y, deck + 0.5))
	end
	Kit.CrateStack(at(-4, 170, deck))

	-- ===== stilt houses round the bay, boardwalks back to the quay =====
	local WALLS = { Color3.fromRGB(170, 128, 88), Color3.fromRGB(120, 96, 76), Color3.fromRGB(184, 160, 120), Color3.fromRGB(140, 104, 70) }
	local ROOFS = { Color3.fromRGB(150, 44, 38), Color3.fromRGB(70, 60, 64), Color3.fromRGB(110, 40, 36), Color3.fromRGB(86, 70, 58) }
	stiltHouse(ctx, -60, 166, v(0, 170), 12, 10, WALLS[1], ROOFS[1])
	stiltHouse(ctx, -80, 198, v(0, 200), 12, 10, WALLS[2], ROOFS[2])
	local fenceCf = stiltHouse(ctx, 60, 164, v(0, 168), 13, 10, WALLS[3], ROOFS[3], "FENCE")
	stiltHouse(ctx, 82, 198, v(0, 200), 11, 9, WALLS[4], ROOFS[4])
	local BOARD = Color3.fromRGB(160, 118, 78)
	path(ctx, { v(-30, 140), v(-52, 158) }, 5, BOARD, M.WoodPlanks)
	path(ctx, { v(-64, 175), v(-74, 190) }, 4, BOARD, M.WoodPlanks)
	path(ctx, { v(30, 140), v(52, 156) }, 5, BOARD, M.WoodPlanks)
	path(ctx, { v(66, 174), v(76, 190) }, 4, BOARD, M.WoodPlanks)

	-- ===== NPC spots (O2: spots, roles, talk lines; the shops themselves are phase O3) =====
	-- Tavern: hollow timber hall west of the square, the barkeep inside (recruit crew + rumors)
	local tavAt = ctx.at(-52, 98)
	Kit.House(CFrame.lookAt(tavAt, at(0, 98, tavAt.Y)), 22, 16, Color3.fromRGB(150, 110, 78), Color3.fromRGB(120, 40, 36), {
		floors = 1, floorHeight = 11, hollow = "tavern", sign = "THE DROWNED LANTERN", trim = DARK, timber = true,
	})
	ctx.reserve(-52, 98, 15)
	local tavSpot = v(-52, 98) + v(-1, 0) * Kit.InteriorSpot(16)
	api.npc(ctx, "Tavern", "Drowned Lantern Barkeep", Color3.fromRGB(200, 90, 90), "bandana", tavSpot.X, tavSpot.Y, { SubTitle = "Tavern & Crew", Lift = tavAt.Y + 1.4 - GROUND }, v(0, 98))
	-- Black Market: a dark hall east of the square (stock = O3), two stalls of contraband outside
	local bmAt = ctx.at(52, 98)
	Kit.House(CFrame.lookAt(bmAt, at(0, 98, bmAt.Y)), 22, 16, Color3.fromRGB(96, 76, 66), Color3.fromRGB(56, 40, 52), {
		floors = 1, floorHeight = 11, hollow = "shop", sign = "BLACK MARKET", trim = Color3.fromRGB(40, 30, 30), timber = true,
	})
	ctx.reserve(52, 98, 15)
	local bmSpot = v(52, 98) + v(1, 0) * Kit.InteriorSpot(16)
	api.npc(ctx, "BlackMarket", "Black Market", Color3.fromRGB(150, 90, 200), "bandana", bmSpot.X, bmSpot.Y, { SubTitle = "Contraband", Lift = bmAt.Y + 1.4 - GROUND }, v(0, 98))
	Kit.Stall(CFrame.lookAt(ctx.at(30, 82), ctx.at(0, 96)), RED)
	Kit.Stall(CFrame.lookAt(ctx.at(32, 116), ctx.at(0, 104)), Color3.fromRGB(60, 50, 60))
	-- Fence: on the porch of the east stilt house over the water (buys plunder, O3)
	local fp = (fenceCf * CFrame.new(0, 0, -5.2)).Position
	api.npc(ctx, "Fence", "The Fence", Color3.fromRGB(200, 170, 90), nil, fp.X - cx, fp.Z, { SubTitle = "Buys Plunder" }, v(0, 160))
	-- Smith: the open forge on the west shore of the bay head
	local fcf = forge(ctx, -54, 128, v(0, 120))
	local sp = (fcf * CFrame.new(0, 0, -7.5)).Position
	api.npc(ctx, "Blacksmith", "Rogue Smith", Color3.fromRGB(110, 90, 80), "bandana", sp.X - cx, sp.Z, { SubTitle = "Refine & Cards" }, v(0, 120))
	-- the chief's hall on the rise behind the square, stairs down to the town, the haven's big flag
	local top = ctx.at(16, 24)
	Kit.House(CFrame.lookAt(top, top + Vector3.new(0, 0, 1)), 26, 16, Color3.fromRGB(120, 88, 64), Color3.fromRGB(130, 36, 34), {
		floors = 2, floorHeight = 10, trim = DARK, timber = true, sign = "CHIEF'S HALL", stone = Color3.fromRGB(110, 104, 98),
	})
	local rise = top.Y - GROUND
	if rise > 0.5 then
		local run = math.ceil(rise / 1.25) * 2.3
		Kit.Stairs(at(16, 28 + 26 + 1 + run), Vector3.new(0, 0, -1), rise, 10, Color3.fromRGB(150, 120, 90))
		ctx.reserve(16, 28 + 26 + run / 2, run / 2 + 5)
	end
	api.npc(ctx, "PirateChief", "Chief Harrow Brine", Color3.fromRGB(220, 60, 50), "captain", 16, 42, { SubTitle = "Chief of Rumhold", Lift = rise }, v(16, 100))
	emblemFlag(top + Vector3.new(-17, 0, 4), 20, "Pirate", nil, 1.6)
	lanternPost(top + Vector3.new(-7, 0, 14), 6)
	lanternPost(top + Vector3.new(7, 0, 14), 6)

	-- ===== the headlands: a lookout tower west, the haven flag east, the boom chain across the bay mouth =====
	local west = ctx.at(-154, 202)
	watchtower(west, 16)
	emblemFlag(west + Vector3.new(0, 23.6, 0), 8, "Pirate", nil, 1.4)
	emblemFlag(ctx.at(154, 204), 18, "Pirate", nil, 2)
	ctx.reserve(-154, 202, 8)
	ctx.reserve(154, 204, 4)
	-- palms + scrub on the headland shelves (L.Tiers reserved them, so greenery() leaves them bare)
	local hrng = Kit.rng
	for _, sx in ipairs({ -1, 1 }) do
		for _ = 1, 7 do
			local a, d = hrng:NextNumber(0, math.pi * 2), hrng:NextNumber(8, 38)
			local x, z = sx * 140 + math.cos(a) * d, 194 + math.sin(a) * d
			local gun = (x - sx * 110) ^ 2 + (z - 212) ^ 2 < 14 * 14
			local tower = (x - sx * 154) ^ 2 + (z - 203) ^ 2 < 9 * 9
			if not gun and not tower and math.sqrt(x * x + z * z) < 238 then
				if hrng:NextNumber() < 0.6 then
					Kit.Palm(ctx.at(x, z))
				else
					Kit.Bush(ctx.at(x, z), hrng:NextNumber(3, 5))
				end
			end
		end
	end
	boomChain(ctx, v(-104, 232), v(104, 232))

	-- ===== Shackle Reef at the far tip, the escapees' camp (Rattle Jack = the Outlaw spawn), the trail to town =====
	hulk(ctx)
	reef(ctx)
	camp(ctx, 16, -122)
	guide(ctx, api, 16, -102, v(16, -40))
	trader(ctx, api, -14, -104, v(16, -112))
	local TRAIL = Color3.fromRGB(224, 200, 150)
	path(ctx, { v(16, -96), v(4, -52), v(-34, -6), v(-44, 44), v(-30, 82), v(-12, 92) }, 7, TRAIL, M.Sand)
	path(ctx, { v(10, -140), v(4, -176) }, 6, TRAIL, M.Sand)
	for _, p in ipairs({ v(10, -60), v(-30, -2), v(-36, 50) }) do
		lanternPost(ctx.at(p.X, p.Y), 7)
	end
	spawnPoint(ctx, 0, 104)
	greenery(ctx, 90, "palm")
	greenery(ctx, 40, "mixed")
	shoreRocks(ctx, 50)
end

-- ===================================================================================================================
-- Bastion Rock (Marine Cadet; owner 7 Dec 2026: "expand Bastion Rock into the Navy base, make it Branch 167",
-- docs/Plan-Origins-v2.md sec 3.2): Navy Branch 167. Front (+Z, toward Daybreak) = the walled harbor: a bay cut into
-- the coast (Islands `bay`), a white stone sea wall out from both headlands with round gun bastions (the dome guns
-- spawn there at runtime from Config/CoastBatteries), the sea gate between two square towers (open gate leaves, red /
-- green harbor lights, BRANCH 167 boards), a stone quay + pier at the bay head with two Navy frigates moored, the
-- signal tower on the west headland. Middle = the branch: HQ by the quay, barracks, the Navy Commissary (O3), the
-- drill yard. Back = the cadet academy on its rock plateau; the raided supply sheds west (quests keep their spots);
-- behind the academy (0.1.175) the powder magazine (west) and the firing range (east).
-- Our own layout (the owner's reference only gave the feel: no crescent bay with a giant dome in the middle).
local NAVY_WHITE = Color3.fromRGB(242, 240, 234)
local NAVY_BLUE = Color3.fromRGB(44, 70, 140)
local NAVY_SKY = Color3.fromRGB(70, 110, 190)
local WALL_STONE = Color3.fromRGB(232, 230, 224)
local WALL_WET = Color3.fromRGB(128, 142, 128)
local WALL_TOP = 12 -- raw y of the sea wall walk (GROUND 7.6 + 4.4)
local wallK = 0

-- one straight run of the sea wall from a to b (raw local x, z); `out` = a point on the sea side (parapet + buttresses)
local function seaWall(ctx, a, b, out)
	local cx = ctx.c.X
	local pa, pb = Vector3.new(cx + a.X, 0, a.Y), Vector3.new(cx + b.X, 0, b.Y)
	local len = (pb - pa).Magnitude
	local mid = (pa + pb) / 2
	local cf = CFrame.lookAt(mid, pb)
	-- which local x side faces the sea
	local toOut = Vector3.new(cx + out.X, 0, out.Y) - mid
	local side = toOut:Dot(cf.RightVector) >= 0 and 1 or -1
	wallK += 1
	local dy = (wallK % 3) * 0.04 -- joints overlap: never two coplanar tops
	local bottom = -12
	P(Vector3.new(10, WALL_TOP - 0.6 - bottom, len), WALL_STONE, cf * CFrame.new(0, (WALL_TOP - 0.6 + bottom) / 2, 0), { material = M.Cobblestone })
	P(Vector3.new(10.8, 0.6, len + 0.4), Color3.fromRGB(214, 210, 202), cf * CFrame.new(0, WALL_TOP - 0.3 + dy, 0), { material = M.Slate })
	P(Vector3.new(10.4, 2.2, len + 0.1), WALL_WET, cf * CFrame.new(0, 0.6, 0), decor({ material = M.Slate }))
	P(Vector3.new(10.3, 1, len + 0.05), NAVY_BLUE, cf * CFrame.new(0, WALL_TOP - 2.6, 0), decor({ material = M.Slate }))
	-- the parapet on the sea side: a low wall with merlons
	P(Vector3.new(1.4, 2, len), WALL_STONE, cf * CFrame.new(side * 4.6, WALL_TOP + 1 + dy, 0), { material = M.Cobblestone })
	local n = math.floor(len / 4)
	for k = 0, n - 1 do
		local z = -len / 2 + 2 + k * (len / n)
		if k % 2 == 0 then
			P(Vector3.new(1.6, 1.4, 2), WALL_STONE, cf * CFrame.new(side * 4.6, WALL_TOP + 2.7 + dy, z), decor({ material = M.Cobblestone }))
		end
	end
	-- buttresses on the sea face
	for k = 1, math.floor(len / 18) do
		local z = -len / 2 + k * len / (math.floor(len / 18) + 1)
		P(Vector3.new(2.4, WALL_TOP - 2 - bottom, 3), WALL_STONE:Lerp(Color3.new(0, 0, 0), 0.06), cf * CFrame.new(side * 6, (WALL_TOP - 2 + bottom) / 2, z), { material = M.Cobblestone })
	end
	-- lamps on the inner edge
	for k = 1, math.max(1, math.floor(len / 30)) do
		local z = -len / 2 + k * len / (math.max(1, math.floor(len / 30)) + 1)
		Kit.Lamp((cf * CFrame.new(-side * 4, WALL_TOP, z)).Position)
	end
end

-- a round bastion on the wall (a dome gun spawns on top at runtime when `gun`); d = diameter
local function bastion(ctx, x, z, d, top)
	local p = Vector3.new(ctx.c.X + x, 0, z)
	local bottom = -12
	top = top or WALL_TOP
	Cyl(top - bottom, d, WALL_STONE, p + Vector3.new(0, (top + bottom) / 2, 0), { material = M.Cobblestone })
	Cyl(0.7, d + 0.8, Color3.fromRGB(214, 210, 202), p + Vector3.new(0, top + 0.35, 0), { material = M.Slate })
	Cyl(1.1, d + 0.5, NAVY_BLUE, p + Vector3.new(0, top - 2.6, 0), decor({ material = M.Slate }))
	Cyl(2.2, d + 0.4, WALL_WET, p + Vector3.new(0, 0.6, 0), decor({ material = M.Slate }))
	for i = 0, 11 do -- corbels under the rim
		local a = i / 12 * math.pi * 2
		P(Vector3.new(1.6, 1.6, 1.2), WALL_STONE:Lerp(Color3.new(0, 0, 0), 0.08), CFrame.new(p + Vector3.new(math.cos(a) * d / 2, top - 1.4, math.sin(a) * d / 2)) * CFrame.Angles(0, -a + math.pi / 2, 0), decor({ material = M.Cobblestone }))
	end
end

-- a square tower of the sea gate; light = harbor light color; board = text on its sea face
local function gateTower(ctx, x, z, light, board)
	local p = Vector3.new(ctx.c.X + x, 0, z)
	local H, bottom = 30, -12
	P(Vector3.new(15, H - bottom, 15), WALL_STONE, CFrame.new(p + Vector3.new(0, (H + bottom) / 2, 0)), { material = M.Cobblestone })
	P(Vector3.new(15.4, 2.2, 15.4), WALL_WET, CFrame.new(p + Vector3.new(0, 0.6, 0)), decor({ material = M.Slate }))
	for _, y in ipairs({ WALL_TOP - 2.6, H - 3 }) do
		P(Vector3.new(15.3, 1.1, 15.3), NAVY_BLUE, CFrame.new(p + Vector3.new(0, y, 0)), decor({ material = M.Slate }))
	end
	P(Vector3.new(16.2, 0.8, 16.2), Color3.fromRGB(214, 210, 202), CFrame.new(p + Vector3.new(0, H + 0.4, 0)), { material = M.Slate })
	for i = -1, 1 do -- merlons round the roof
		for _, s in ipairs({ -1, 1 }) do
			P(Vector3.new(2.6, 2, 1.4), WALL_STONE, CFrame.new(p + Vector3.new(i * 5.4, H + 1.8, s * 7.4)), decor({ material = M.Cobblestone }))
			P(Vector3.new(1.4, 2, 2.6), WALL_STONE, CFrame.new(p + Vector3.new(s * 7.4, H + 1.8, i * 5.4)), decor({ material = M.Cobblestone }))
		end
	end
	for _, y in ipairs({ 16, 23 }) do -- arrow-slit windows on the sea face and the gate face
		P(Vector3.new(1, 3, 0.3), Color3.fromRGB(30, 34, 44), CFrame.new(p + Vector3.new(0, y, 7.6)), decor({ collide = false }))
		P(Vector3.new(0.3, 3, 1), Color3.fromRGB(30, 34, 44), CFrame.new(p + Vector3.new(-math.sign(x) * 7.6, y, 0)), decor({ collide = false }))
	end
	-- the harbor light: a lamp house with a colored glow (red to port, green to starboard)
	P(Vector3.new(4.6, 0.6, 4.6), IRON, CFrame.new(p + Vector3.new(0, H + 1.1, 0)), decor({ material = M.Metal }))
	local lamp = P(Vector3.new(3.4, 3.6, 3.4), light, CFrame.new(p + Vector3.new(0, H + 3.2, 0)), decor({ material = M.Neon, collide = false, transparency = 0.1 }))
	P(Vector3.new(4.6, 0.8, 4.6), NAVY_BLUE, CFrame.new(p + Vector3.new(0, H + 5.4, 0)), decor({ material = M.Metal }))
	P(Vector3.new(2.4, 1, 2.4), NAVY_BLUE, CFrame.new(p + Vector3.new(0, H + 6.3, 0)), decor({ material = M.Metal }))
	local l = Instance.new("PointLight")
	l.Range = 40
	l.Brightness = 2
	l.Color = light
	l.Parent = lamp
	CollectionService:AddTag(l, "TownLight")
	Kit.Sign(board, CFrame.new(p + Vector3.new(0, 19.5, 7.9)), Vector2.new(12, 3.2), Color3.fromRGB(255, 255, 255), NAVY_BLUE)
end

-- the signal tower on the west headland: a tall white round tower, a gallery, a lantern room, signal flags
local function signalTower(pos)
	local H = 40
	Kit.Tower(pos, 13, H, NAVY_WHITE, nil, { band = NAVY_BLUE, material = M.Cobblestone })
	Cyl(2, 15, NAVY_WHITE, pos + Vector3.new(0, H + 0.6, 0), { material = M.Slate }) -- the gallery floor
	Cyl(1, 15.6, NAVY_BLUE, pos + Vector3.new(0, H - 0.8, 0), decor({ material = M.Slate }))
	local glow = Cyl(5.4, 7, Color3.fromRGB(255, 226, 150), pos + Vector3.new(0, H + 4.3, 0), decor({ material = M.Neon, collide = false, transparency = 0.15 }))
	local l = Instance.new("PointLight")
	l.Range = 60
	l.Brightness = 2.4
	l.Color = Color3.fromRGB(255, 226, 160)
	l.Parent = glow
	CollectionService:AddTag(l, "TownLight")
	for i = 0, 5 do -- the lantern room's frame
		local a = i / 6 * math.pi * 2
		P(Vector3.new(0.5, 5.4, 0.5), IRON, CFrame.new(pos + Vector3.new(math.cos(a) * 3.7, H + 4.3, math.sin(a) * 3.7)), decor({ material = M.Metal }))
	end
	for i = 0, 2 do -- the stepped cap
		Cyl(1.2, 8.6 - i * 2.6, NAVY_BLUE, pos + Vector3.new(0, H + 7.6 + i * 1.2, 0), decor({ material = M.Metal }))
	end
	Ball(1.2, Color3.fromRGB(255, 210, 60), pos + Vector3.new(0, H + 10.6, 0), decor({ material = M.Metal }))
	-- the signal mast beside it: a yard with a line of colored signal flags to the tower
	local mast = pos + Vector3.new(11, 0, 4)
	P(Vector3.new(0.7, 30, 0.7), Color3.fromRGB(230, 230, 236), CFrame.new(mast + Vector3.new(0, 15, 0)), { material = M.Metal })
	P(Vector3.new(9, 0.5, 0.5), Color3.fromRGB(230, 230, 236), CFrame.new(mast + Vector3.new(0, 25, 0)), decor({ material = M.Metal }))
	local FLAGS = { Color3.fromRGB(220, 50, 46), Color3.fromRGB(255, 214, 60), NAVY_BLUE, Color3.fromRGB(245, 245, 240), Color3.fromRGB(60, 150, 80) }
	for side = -1, 1, 2 do
		local a, b = mast + Vector3.new(side * 4.4, 25, 0), pos + Vector3.new(side * 3, H + 0.6, 0)
		local dir = b - a
		for k = 1, 5 do
			local p = a:Lerp(b, (k - 0.5) / 5)
			P(Vector3.new(0.12, 1.6, 1.4), FLAGS[(k + side) % #FLAGS + 1], CFrame.lookAt(p, p + dir) * CFrame.new(0, -0.9, 0), decor({ material = M.Fabric, collide = false, shadow = false }))
		end
		local mid = (a + b) / 2
		P(Vector3.new(0.1, 0.1, dir.Magnitude), Color3.fromRGB(60, 60, 64), CFrame.lookAt(mid, b), decor({ collide = false, shadow = false }))
	end
	Kit.Flag(mast + Vector3.new(0, 30, 0), Color3.fromRGB(60, 110, 220), 4)
end

-- a Navy frigate moored for good: cf = deck centre at deck height, -Z = the bow. White upper hull, navy stripe with gun
-- ports, dark lower hull, two masts with furled white sails and the Marine pennant
local function navyShip(cf, n, beam)
	local seg = 6
	local DARKHULL = Color3.fromRGB(58, 56, 60)
	for k = -n, n do
		local t = math.abs(k) / (n + 0.6)
		local w = beam * (1 - t * t * 0.6)
		local c = cf * CFrame.new(0, 0, k * seg)
		P(Vector3.new(w, 4.4, seg + 0.05), NAVY_WHITE, c * CFrame.new(0, -2.2, 0), { material = M.WoodPlanks })
		P(Vector3.new(w - 0.5, 6.6, seg + 0.05), DARKHULL, c * CFrame.new(0, -7.6, 0), { material = M.WoodPlanks })
		P(Vector3.new(w + 0.3, 1.2, seg + 0.1), NAVY_BLUE, c * CFrame.new(0, -3.4, 0), decor({ material = M.WoodPlanks }))
		P(Vector3.new(w - 1.4, 0.5, seg), Color3.fromRGB(196, 160, 116):Lerp(Color3.fromRGB(176, 140, 98), (k % 2) * 0.5), c * CFrame.new(0, -0.25, 0), { material = M.WoodPlanks })
		for _, sx in ipairs({ -1, 1 }) do
			P(Vector3.new(0.7, 1.3, seg + 0.05), NAVY_WHITE, c * CFrame.new(sx * (w / 2 - 0.35), 0.65, 0), { material = M.Wood })
			if math.abs(k) < n then -- gun ports on the stripe
				P(Vector3.new(0.2, 0.9, 1.2), Color3.fromRGB(24, 24, 28), c * CFrame.new(sx * (w / 2 + 0.25), -3.4, 0), decor({ collide = false }))
			end
		end
	end
	local bow = cf * CFrame.new(0, 0, -(n + 0.5) * seg - 1.5)
	P(Vector3.new(beam * 0.3, 10, 3), NAVY_WHITE, bow * CFrame.new(0, -4, 0), { material = M.WoodPlanks })
	P(Vector3.new(1.1, 1.1, 14), Color3.fromRGB(110, 80, 56), bow * CFrame.new(0, 2, -5) * CFrame.Angles(math.rad(18), 0, 0), decor({ material = M.Wood }))
	-- the stern castle: white with a navy trim and lit windows
	local sternZ = (n - 0.6) * seg
	local sw = beam * 0.72
	P(Vector3.new(sw, 4.6, 9), NAVY_WHITE, cf * CFrame.new(0, 2.3, sternZ), { material = M.WoodPlanks })
	P(Vector3.new(sw + 1, 0.6, 10), NAVY_BLUE, cf * CFrame.new(0, 4.9, sternZ), { material = M.Wood })
	P(Vector3.new(2.6, 3.4, 0.3), Color3.fromRGB(40, 44, 60), cf * CFrame.new(0, 1.7, sternZ - 4.6), decor({ collide = false }))
	for _, sx in ipairs({ -1, 1 }) do
		P(Vector3.new(1.8, 1.4, 0.3), Color3.fromRGB(255, 214, 150), cf * CFrame.new(sx * sw * 0.3, 2.8, sternZ + 4.6), decor({ material = M.Neon, collide = false }))
	end
	-- masts, yards, furled sails, a crow's nest and the pennant on the main mast
	for i, mz in ipairs({ -seg * 1.6, seg * 0.6 }) do
		local h = i == 1 and 22 or 26
		local foot = (cf * CFrame.new(0, 0, mz)).Position
		Cyl(h, 1.5, Color3.fromRGB(110, 80, 56), foot + Vector3.new(0, h / 2, 0), { material = M.Wood })
		for _, yy in ipairs({ h - 5, h - 12 }) do
			local yard = cf * CFrame.new(0, yy, mz)
			local yw = beam * (yy == h - 5 and 0.85 or 1.05)
			P(Vector3.new(yw + 2, 0.6, 0.6), Color3.fromRGB(90, 66, 48), yard, decor({ material = M.Wood }))
			P(Vector3.new(yw, 1.4, 1.4), Color3.fromRGB(246, 244, 236), yard * CFrame.new(0, -0.9, 0), decor({ material = M.Fabric, collide = false }))
		end
		if i == 2 then
			Cyl(1, 4.4, Color3.fromRGB(110, 80, 56), foot + Vector3.new(0, h - 3, 0), decor({ material = M.Wood }))
		end
		emblemFlag(foot + Vector3.new(0, h, 0), 3, "MarineFlag", MARINE_BLUE, i == 2 and 1.1 or 0.8)
	end
end

-- 0.1.175 (owner: "add a shooting range and a powder magazine at the back of the island")
-- the powder magazine: a stone vault under an earth roof inside a blast wall (gap toward the path at +Z), iron door,
-- red powder flag, lightning rod, a sentry box, sand buckets, a powder cart. No lamps inside the wall (powder).
local function powderMagazine(ctx, x, z)
	local GRAY = Color3.fromRGB(168, 164, 156)
	local EARTH = Color3.fromRGB(92, 138, 74)
	local RED = Color3.fromRGB(196, 40, 36)
	local c = ctx.at(x, z)
	-- the blast wall: a thick stone bank round a 40 x 44 yard, a 10-wide gap in the +Z side
	local W, D, H = 40, 44, 4.4
	local function bank(cx, cz, sx, sz)
		P(Vector3.new(sx, H, sz), GRAY, CFrame.new(c + Vector3.new(cx, H / 2, cz)), { material = M.Cobblestone })
		P(Vector3.new(sx + 0.3, 0.5, sz + 0.3), EARTH, CFrame.new(c + Vector3.new(cx, H + 0.25, cz)), decor({ material = M.Grass }))
	end
	bank(-W / 2, 0, 3, D) -- west
	bank(W / 2, 0, 3, D) -- east
	bank(0, -D / 2, W + 3.02, 3) -- back
	bank(-(W + 10) / 4 - 0.01, D / 2, (W - 10) / 2 + 3, 3) -- front, either side of the gap
	bank((W + 10) / 4 + 0.01, D / 2, (W - 10) / 2 + 3, 3)
	-- the vault: thick stone walls, a barrel roof (stone ends show), turf on top; long axis along Z, door at +Z
	local vz = -4
	local vc = c + Vector3.new(0, 0, vz)
	P(Vector3.new(14, 7, 20), GRAY, CFrame.new(vc + Vector3.new(0, 3.5, 0)), { material = M.Cobblestone })
	P(Vector3.new(14.6, 1.2, 20.6), GRAY:Lerp(Color3.new(0, 0, 0), 0.12), CFrame.new(vc + Vector3.new(0, 0.6, 0)), decor({ material = M.Cobblestone }))
	local axisZ = CFrame.Angles(0, math.pi / 2, 0) -- a Cylinder part's axis is its X: turn it onto Z
	P(Vector3.new(20.4, 14, 14), GRAY, CFrame.new(vc + Vector3.new(0, 7, 0)) * axisZ, { shape = Enum.PartType.Cylinder, material = M.Cobblestone })
	P(Vector3.new(18.6, 15.2, 15.2), EARTH, CFrame.new(vc + Vector3.new(0, 7.1, 0)) * axisZ, decor({ shape = Enum.PartType.Cylinder, material = M.Grass }))
	-- the door: a stone frame, an iron-banded door, a red board over it
	local face = vc + Vector3.new(0, 0, 10.25)
	P(Vector3.new(6.2, 7.4, 0.6), GRAY:Lerp(Color3.new(1, 1, 1), 0.15), CFrame.new(face + Vector3.new(0, 3.7, 0)), decor({ material = M.Slate }))
	P(Vector3.new(4.4, 6, 0.4), Color3.fromRGB(70, 58, 50), CFrame.new(face + Vector3.new(0, 3, 0.4)), decor({ material = M.WoodPlanks }))
	for _, y in ipairs({ 1.2, 3, 4.8 }) do
		P(Vector3.new(4.5, 0.45, 0.3), IRON, CFrame.new(face + Vector3.new(0, y, 0.65)), decor({ material = M.Metal }))
	end
	Ball(0.5, Color3.fromRGB(190, 160, 70), face + Vector3.new(1.4, 3, 0.8), decor({ material = M.Metal }))
	Kit.Sign("POWDER", CFrame.new(face + Vector3.new(0, 8.6, 0.5)), Vector2.new(9, 2.2), Color3.fromRGB(255, 240, 220), RED)
	for _, sx in ipairs({ -1, 1 }) do -- air vents along the sides
		for k = -1, 1 do
			P(Vector3.new(0.3, 0.8, 2), Color3.fromRGB(30, 30, 34), CFrame.new(vc + Vector3.new(sx * 7.05, 2, k * 6)), decor({ collide = false }))
		end
	end
	-- the lightning rod on its own mast beside the vault, the red powder flag by the gate
	local rod = c + Vector3.new(-13, 0, -14)
	P(Vector3.new(0.6, 22, 0.6), IRON, CFrame.new(rod + Vector3.new(0, 11, 0)), { material = M.Metal })
	P(Vector3.new(0.25, 3, 0.25), Color3.fromRGB(200, 130, 70), CFrame.new(rod + Vector3.new(0, 23.5, 0)), decor({ material = M.Metal }))
	Ball(0.7, Color3.fromRGB(200, 130, 70), rod + Vector3.new(0, 22.2, 0), decor({ material = M.Metal }))
	Kit.Flag(c + Vector3.new(9, 0, D / 2 + 4), RED, 16)
	-- a navy sentry box at the gap
	local sb = c + Vector3.new(-9, 0, D / 2 + 4)
	P(Vector3.new(4, 7, 4), NAVY_WHITE, CFrame.new(sb + Vector3.new(0, 3.5, 0)), { material = M.WoodPlanks })
	P(Vector3.new(3, 5, 0.3), Color3.fromRGB(40, 44, 60), CFrame.new(sb + Vector3.new(0, 2.6, 2.02)), decor({ collide = false }))
	P(Vector3.new(5, 0.6, 5), NAVY_BLUE, CFrame.new(sb + Vector3.new(0, 7.3, 0)), { material = M.Wood })
	P(Vector3.new(4.06, 0.8, 4.06), NAVY_BLUE, CFrame.new(sb + Vector3.new(0, 6.2, 0)), decor({ material = M.Wood }))
	Kit.Sign("NO FLAME", CFrame.new(c + Vector3.new(5.6, 3.4, D / 2 + 1.6)), Vector2.new(6, 1.6), Color3.fromRGB(255, 240, 220), RED)
	-- sand buckets on a rack, a hand cart of powder kegs, kegs waiting by the door
	local rack = c + Vector3.new(9, 0, 9)
	P(Vector3.new(6, 0.4, 1.2), DARK, CFrame.new(rack + Vector3.new(0, 3.2, 0)), decor({ material = M.Wood }))
	for _, sx in ipairs({ -2.6, 2.6 }) do
		P(Vector3.new(0.4, 3.4, 0.4), DARK, CFrame.new(rack + Vector3.new(sx, 1.7, 0)), decor({ material = M.Wood }))
	end
	for k = -1, 1 do
		Cyl(1.2, 1.1, RED, rack + Vector3.new(k * 1.8, 2.4, 0.2), decor({ material = M.Metal }))
	end
	local cart = CFrame.new(c + Vector3.new(-10, 0, 10)) * CFrame.Angles(0, 0.4, 0)
	P(Vector3.new(4, 0.5, 6), WOOD, cart * CFrame.new(0, 1.8, 0), { material = M.WoodPlanks })
	for _, sx in ipairs({ -1, 1 }) do
		P(Vector3.new(0.4, 2.6, 2.6), DARK, cart * CFrame.new(sx * 2.2, 1.3, 0) * CFrame.Angles(math.pi / 4, 0, 0), decor({ material = M.Wood }))
	end
	P(Vector3.new(0.3, 0.3, 4), DARK, cart * CFrame.new(0, 1.6, 4.6), decor({ material = M.Wood }))
	for k = -1, 1, 2 do
		Kit.Barrel((cart * CFrame.new(0, 2.55, k * 1.5)).Position)
	end
	Kit.Barrel(vc + Vector3.new(4.6, 0.5, 11.6))
	Kit.Barrel(vc + Vector3.new(-4.6, 0.5, 11.8))
	ctx.reserve(x, z, 28)
end

-- the firing range: an open timber firing shed (shooting bench, musket rests), four sand lanes split by rope lines,
-- bullseye and pirate cut-out targets, an earth backstop berm with a log revetment. Firing line faces -Z.
local function firingRange(ctx, x, z)
	local SAND1, SAND2 = Color3.fromRGB(222, 202, 158), Color3.fromRGB(210, 188, 142)
	local LANES, LW, LEN = 4, 12, 66
	local c = ctx.at(x, z) -- centre of the firing line
	local half = LANES * LW / 2
	-- the shed: posts, a sloped plank roof, the shooting bench along its front edge
	local SH = 9
	for k = 0, LANES do
		for _, dz in ipairs({ -4, 4 }) do
			P(Vector3.new(1, SH + (dz > 0 and 1.2 or 0), 1), DARK, CFrame.new(c + Vector3.new(-half + k * LW, (SH + (dz > 0 and 1.2 or 0)) / 2, dz)), { material = M.Wood })
		end
	end
	P(Vector3.new(LANES * LW + 4, 0.6, 11), Color3.fromRGB(56, 80, 140), CFrame.new(c + Vector3.new(0, SH + 0.9, 0)) * CFrame.Angles(-0.15, 0, 0), { material = M.WoodPlanks })
	P(Vector3.new(LANES * LW + 4.4, 0.8, 0.8), NAVY_WHITE, CFrame.new(c + Vector3.new(0, SH + 0.1, -5.6)), decor({ material = M.Wood }))
	P(Vector3.new(LANES * LW + 1, 0.4, 9), Color3.fromRGB(176, 140, 98), CFrame.new(c + Vector3.new(0, 0.2, 0)), { material = M.WoodPlanks })
	P(Vector3.new(LANES * LW, 0.5, 2), WOOD, CFrame.new(c + Vector3.new(0, 3.2, -3.4)), { material = M.WoodPlanks })
	P(Vector3.new(LANES * LW, 2.8, 0.5), DARK, CFrame.new(c + Vector3.new(0, 1.5, -3.9)), { material = M.WoodPlanks })
	Kit.Sign("FIRING RANGE", CFrame.new(c + Vector3.new(0, SH - 0.6, 4.6)), Vector2.new(16, 2.8), Color3.fromRGB(255, 255, 255), NAVY_BLUE)
	-- each lane: muskets on the bench, a sand strip, rope lines, a target (bullseye or a pirate cut-out)
	for k = 1, LANES do
		local lx = -half + (k - 0.5) * LW
		for _, mx in ipairs({ -2.4, 2.4 }) do -- two muskets resting on forked stands
			local m = CFrame.new(c + Vector3.new(lx + mx, 3.7, -3.4)) * CFrame.Angles(0, 0.08 * mx, 0)
			P(Vector3.new(0.35, 0.35, 4.6), Color3.fromRGB(60, 60, 66), m * CFrame.new(0, 0, -0.6), decor({ material = M.Metal, collide = false }))
			P(Vector3.new(0.5, 0.6, 1.8), Color3.fromRGB(120, 78, 46), m * CFrame.new(0, -0.1, 2.2), decor({ material = M.Wood, collide = false }))
		end
		P(Vector3.new(0.3, 0.3, 0.3), IRON, CFrame.new(c + Vector3.new(lx, 3.6, -2.8)), decor({ material = M.Metal })) -- powder flask
		P(Vector3.new(LW - 0.6, 0.25, LEN), k % 2 == 0 and SAND1 or SAND2, CFrame.new(c + Vector3.new(lx, 0.1 + k * 0.015, -4 - LEN / 2)), { material = M.Sand })
		local tz = -4 - LEN + 6
		local tp = c + Vector3.new(lx, 0, tz)
		P(Vector3.new(0.6, 6, 0.6), DARK, CFrame.new(tp + Vector3.new(-2.6, 3, -0.4)), { material = M.Wood })
		P(Vector3.new(0.6, 6, 0.6), DARK, CFrame.new(tp + Vector3.new(2.6, 3, -0.4)), { material = M.Wood })
		if k % 2 == 1 then
			local disc = CFrame.new(tp + Vector3.new(0, 5.4, 0)) * CFrame.Angles(0, math.pi / 2, 0)
			local RINGS = { Color3.fromRGB(245, 242, 232), Color3.fromRGB(206, 40, 36), Color3.fromRGB(245, 242, 232), Color3.fromRGB(206, 40, 36), Color3.fromRGB(255, 210, 60) }
			for i, col in ipairs(RINGS) do
				P(Vector3.new(0.3, 6.4 - (i - 1) * 1.35, 6.4 - (i - 1) * 1.35), col, disc * CFrame.new(-(i - 1) * 0.06, 0, 0), decor({ shape = Enum.PartType.Cylinder, material = M.Wood, collide = i == 1 }))
			end
			P(Vector3.new(6, 0.5, 0.5), DARK, CFrame.new(tp + Vector3.new(0, 2.2, -0.4)), decor({ material = M.Wood }))
		else -- a pirate cut-out: plank body, round head, a bandana and a cutlass painted on
			local PLANK = Color3.fromRGB(150, 104, 68)
			P(Vector3.new(3.4, 4, 0.4), PLANK, CFrame.new(tp + Vector3.new(0, 4, 0)), { material = M.WoodPlanks })
			P(Vector3.new(0.4, 2.4, 2.4), Color3.fromRGB(222, 178, 128), CFrame.new(tp + Vector3.new(0, 7, 0)) * CFrame.Angles(0, math.pi / 2, 0), decor({ shape = Enum.PartType.Cylinder, material = M.WoodPlanks }))
			P(Vector3.new(2.5, 0.7, 0.2), Color3.fromRGB(196, 40, 36), CFrame.new(tp + Vector3.new(0, 7.8, 0.25)), decor({ material = M.Fabric, collide = false }))
			P(Vector3.new(0.3, 2.6, 0.15), Color3.fromRGB(220, 220, 228), CFrame.new(tp + Vector3.new(1.9, 4.6, 0.25)) * CFrame.Angles(0, 0, -0.5), decor({ material = M.Metal, collide = false }))
			P(Vector3.new(0.6, 0.6, 0.2), Color3.fromRGB(30, 30, 34), CFrame.new(tp + Vector3.new(0, 4.4, 0.25)), decor({ collide = false })) -- a bullet hole
			P(Vector3.new(6, 0.5, 0.5), DARK, CFrame.new(tp + Vector3.new(0, 2.2, -0.4)), decor({ material = M.Wood }))
		end
		-- distance boards along the lane
		if k == 1 then
			for _, d in ipairs({ 20, 40 }) do
				Kit.Sign(tostring(d + d // 4), CFrame.new(c + Vector3.new(-half - 2, 1.6, -4 - d * (LEN - 6) / 60)) * CFrame.Angles(0, math.pi / 2, 0), Vector2.new(3, 1.6), Color3.fromRGB(255, 255, 255), NAVY_BLUE)
			end
		end
	end
	for k = 0, LANES do -- rope lines between the lanes: short posts, a red-white rope
		local lx = -half + k * LW
		local n = 6
		for i = 0, n do
			local pz = -6 - i * (LEN - 12) / n
			P(Vector3.new(0.5, 2.4, 0.5), NAVY_WHITE, CFrame.new(c + Vector3.new(lx, 1.2, pz)), { material = M.Wood })
		end
		P(Vector3.new(0.15, 0.15, LEN - 12), Color3.fromRGB(200, 50, 46), CFrame.new(c + Vector3.new(lx, 2.1, -6 - (LEN - 12) / 2)), decor({ collide = false, shadow = false }))
	end
	-- the backstop: an earth berm (slope toward the shooters), a log revetment at its foot, sandbags
	local bz = -4 - LEN - 6
	local BW = LANES * LW + 14
	local EARTH = Color3.fromRGB(132, 104, 72)
	P(Vector3.new(BW, 10, 8), EARTH, CFrame.new(c + Vector3.new(0, 5, bz - 4)), { material = M.Sand })
	Kit.Wedge(Vector3.new(BW, 10, 9), EARTH, CFrame.new(c + Vector3.new(0, 5, bz + 4.5)) * CFrame.Angles(0, math.pi, 0), { material = M.Sand })
	P(Vector3.new(BW + 0.4, 0.6, 8.4), Color3.fromRGB(92, 138, 74), CFrame.new(c + Vector3.new(0, 10.3, bz - 4)), decor({ material = M.Grass }))
	for i = 0, 2 do -- logs along the foot
		local lg = CFrame.new(c + Vector3.new(0, 0.7 + i * 1.25, bz + 9.6 - i * 1.1))
		P(Vector3.new(BW - i * 0.6, 1.3, 1.3), Color3.fromRGB(110, 80, 56):Lerp(Color3.fromRGB(90, 64, 44), i * 0.3), lg, { shape = Enum.PartType.Cylinder, material = M.Wood })
	end
	for _, sx in ipairs({ -1, 1 }) do -- sandbag walls closing the range sides at the berm
		for i = 0, 3 do
			P(Vector3.new(2.4, 1.1, 3.4), Color3.fromRGB(196, 178, 136), CFrame.new(c + Vector3.new(sx * (half + 3), 0.55 + i * 1.05, bz + 9 + (i % 2) * 0.3)), decor({ material = M.Fabric }))
		end
	end
	-- the range flag (red = live fire) and an ammunition stack behind the shed
	Kit.Flag(c + Vector3.new(half + 4, 0, -2), Color3.fromRGB(210, 40, 36), 16)
	Kit.CrateStack(c + Vector3.new(-half - 6, 0, 8))
	Kit.Crate(c + Vector3.new(half + 5, 0, 8), 3, 0.3)
	Kit.Barrel(c + Vector3.new(half + 5, 0.5, 11.5))
	Kit.Bench(CFrame.new(c + Vector3.new(-10, 0, 9)))
	Kit.Bench(CFrame.new(c + Vector3.new(10, 0, 9)))
	Kit.Lamp(c + Vector3.new(-half - 2, 0, 3))
	Kit.Lamp(c + Vector3.new(half + 2, 0, 3))
	ctx.reserve(x, z - LEN / 2 - 4, LEN / 2 + 16)
	ctx.reserve(x - half / 2, z, 14)
	ctx.reserve(x + half / 2, z, 14)
end

local function bastionRock(ctx, api)
	local WHITE, NAVY, STONE = NAVY_WHITE, NAVY_BLUE, Color3.fromRGB(176, 172, 166)
	local cx = ctx.c.X
	local function at(x, z, y)
		return Vector3.new(cx + x, y or GROUND, z)
	end
	L.Tiers(ctx, {
		{ x = 0, z = -62, r = 48, h = 14, force = true, stairs = { SOUTH } }, -- the academy plateau
		{ x = -122, z = 170, r = 30, h = 12, force = true }, -- the west headland (signal tower)
		{ x = 124, z = 174, r = 26, h = 8, force = true }, -- the east headland (the Navy flag)
	})
	-- ===== the cadet academy (back) =====
	local top = ctx.at(0, -70)
	Kit.House(CFrame.lookAt(top, top + Vector3.new(0, 0, 1)), 34, 18, WHITE, NAVY, {
		floors = 2, floorHeight = 10, trim = NAVY, shutter = NAVY_SKY, stone = STONE, sign = "CADET ACADEMY",
	})
	for _, sx in ipairs({ -1, 1 }) do
		Kit.Tower(ctx.at(sx * 34, -48), 10, 26, WHITE, NAVY, { band = NAVY_SKY })
	end
	Kit.Flag(ctx.at(0, -32), Color3.fromRGB(60, 110, 220), 18)
	-- the drill yard: packed sand, a row of training dummies, flags on the corners
	local yard = ctx.at(0, 36)
	P(Vector3.new(46, 0.3, 30), Color3.fromRGB(226, 206, 160), CFrame.new(yard + Vector3.new(0, 0.12, 0)), { material = M.Sand })
	for _, x in ipairs({ -18, -10, 10, 18 }) do -- the middle stays open: the academy stairs come down there
		dummy(CFrame.new(ctx.at(x, 30)) * CFrame.Angles(0, math.pi, 0))
	end
	for _, c in ipairs({ v(-22, 22), v(22, 22), v(-22, 50), v(22, 50) }) do
		Kit.Flag(ctx.at(c.X, c.Y), Color3.fromRGB(60, 110, 220), 9)
	end
	ctx.reserve(0, 36, 26)
	for _, sx in ipairs({ -1, 1 }) do -- weapon racks by the yard
		local rk = CFrame.new(ctx.at(sx * 30, 36)) * CFrame.Angles(0, math.pi / 2, 0)
		P(Vector3.new(6, 0.5, 1), DARK, rk * CFrame.new(0, 3.5, 0), { material = M.Wood })
		for k = -2, 2 do
			P(Vector3.new(0.3, 5, 0.3), Color3.fromRGB(190, 190, 200), rk * CFrame.new(k * 1.1, 2.6, 0.4) * CFrame.Angles(0.15, 0, 0), decor({ material = M.Metal, collide = false }))
		end
	end
	-- supply sheds the thieves raid (west), crates spilled about
	for _, s in ipairs({ { -70, 96, 0.4 }, { -118, 30, 1.2 } }) do
		local p = ctx.at(s[1], s[2])
		Kit.House(CFrame.new(p) * CFrame.Angles(0, s[3], 0), 12, 9, Color3.fromRGB(200, 176, 140), Color3.fromRGB(120, 86, 60), { floors = 1, trim = DARK, sign = "STORES" })
		ctx.reserve(s[1], s[2], 9)
	end
	Kit.CrateStack(ctx.at(-58, 74))
	Kit.Crate(ctx.at(-96, 74), 3, 0.5)
	Kit.Barrel(ctx.at(-104, 46) + Vector3.new(0, 0.5, 0))

	-- ===== the harbor: quay + pier at the bay head (bay head ~z 140), two frigates moored =====
	-- the stone masses that stand in the water (quay block, sea wall, bastions, gate towers) are built into a model with
	-- NoPad: VoxelBase would otherwise flatten the land round their feet down to the sea floor
	local works = Instance.new("Model")
	works.Name = "HarborWorks"
	works:SetAttribute("NoPad", true)
	works.Parent = Kit.parent
	local outer = Kit.parent
	Kit.parent = works
	P(Vector3.new(100, GROUND + 10, 32), Color3.fromRGB(206, 202, 194), CFrame.new(at(0, 142, (GROUND - 10) / 2 - 0.6)), { material = M.Cobblestone })
	P(Vector3.new(100.4, 1, 32.4), NAVY, CFrame.new(at(0, 142, GROUND - 2.4)), decor({ material = M.Slate }))
	Kit.parent = outer
	P(Vector3.new(100.6, 0.6, 32.6), Color3.fromRGB(220, 216, 208), CFrame.new(at(0, 142, GROUND - 0.3)), { material = M.Slate })
	P(Vector3.new(12, 1.2, 60), Color3.fromRGB(220, 216, 208), CFrame.new(at(0, 187, GROUND - 0.9)), { material = M.Slate })
	for z = 164, 214, 10 do -- the pier's stone piles
		for _, sx in ipairs({ -1, 1 }) do
			P(Vector3.new(2.4, GROUND + 10, 2.4), Color3.fromRGB(190, 186, 178), CFrame.new(at(sx * 4.8, z, (GROUND - 10) / 2 - 1.5)), decor({ material = M.Cobblestone, collide = false }))
		end
	end
	for _, b in ipairs({ { -46, 157.6 }, { -26, 157.6 }, { 26, 157.6 }, { 46, 157.6 }, { -5, 176 }, { 5, 176 }, { -5, 200 }, { 5, 200 } }) do
		Cyl(1.4, 1.5, IRON, at(b[1], b[2], GROUND + (b[2] > 160 and 0.4 or 0.7)), { material = M.Metal })
	end
	for _, x in ipairs({ -44, -16, 16, 44 }) do
		Kit.Lamp(at(x, 132))
	end
	Kit.Lamp(at(5.2, 214, GROUND - 0.3))
	Kit.Lamp(at(-5.2, 214, GROUND - 0.3))
	ctx.reserve(0, 140, 50)
	local deck = GROUND + 0.6
	navyShip(CFrame.new(at(-21, 190, deck)) * CFrame.Angles(0, math.pi, 0), 4, 13)
	navyShip(CFrame.new(at(21, 194, deck + 0.2)) * CFrame.Angles(0, math.pi, 0), 4, 12)
	for _, g in ipairs({ { -6, -14.5, 180 }, { 6, 14.6, 186 } }) do -- gangplanks pier -> deck
		local a, b = at(g[1], g[3], GROUND - 0.2), at(g[2], g[3], deck + 0.1)
		local mid = (a + b) / 2
		P(Vector3.new(3.6, 0.4, (b - a).Magnitude + 1), Color3.fromRGB(170, 130, 88), CFrame.lookAt(mid, b), { material = M.WoodPlanks })
	end
	Kit.CrateStack(at(-36, 134))
	Kit.Barrel(at(36, 136, GROUND + 0.5))
	Kit.Barrel(at(38.5, 137.5, GROUND + 0.5))
	Kit.Rowboat(CFrame.new(at(-40, 168, 0.4)) * CFrame.Angles(0, 0.3, 0), NAVY_SKY)
	Kit.Rowboat(CFrame.new(at(44, 172, 0.4)) * CFrame.Angles(0, -0.2, 0), NAVY_SKY)

	-- ===== the sea wall: out from both headlands, round gun bastions, the sea gate in the middle =====
	-- west arm (east mirrored): headland -> corner bastion -> mid bastion -> gate tower
	local ARM = { v(-114, 186), v(-110, 244), v(-62, 258), v(-24, 266) }
	Kit.parent = works
	for _, sx in ipairs({ -1, 1 }) do
		local pts = {}
		for i, p in ipairs(ARM) do
			pts[i] = v(-p.X * sx, p.Y)
		end
		for i = 2, #pts do
			local a, b = pts[i - 1], pts[i]
			local m = (a + b) / 2
			seaWall(ctx, a, b, m + (m - v(0, 200)).Unit * 20)
		end
		bastion(ctx, pts[2].X, pts[2].Y, 26)
		bastion(ctx, pts[3].X, pts[3].Y, 24)
		gateTower(ctx, pts[4].X, pts[4].Y, sx < 0 and Color3.fromRGB(255, 70, 60) or Color3.fromRGB(80, 255, 120), sx < 0 and "BRANCH" or "167")
		-- the sea gate leaf, swung open against the inside of the wall
		local hinge = at(pts[4].X * 0.69, pts[4].Y - 9, 0)
		local leaf = CFrame.new(hinge) * CFrame.Angles(0, sx * 0.06, 0) * CFrame.new(sx * 8, 7, 0)
		P(Vector3.new(16, 18, 1.4), Color3.fromRGB(96, 70, 50), leaf, decor({ material = M.WoodPlanks, collide = false }))
		for _, y in ipairs({ -6, 0, 6 }) do
			P(Vector3.new(16.2, 1, 1.6), IRON, leaf * CFrame.new(0, y, 0), decor({ material = M.Metal, collide = false }))
		end
	end
	Kit.parent = outer
	Kit.Flag(ctx.at(124, 178), Color3.fromRGB(60, 110, 220), 22)
	signalTower(ctx.at(-126, 166))

	-- ===== Navy Branch 167: HQ by the quay, barracks east, the Commissary (O3) =====
	local hq = ctx.at(80, 116)
	Kit.House(CFrame.lookAt(hq, ctx.at(30, 140)), 30, 18, WHITE, NAVY, {
		floors = 3, floorHeight = 10, trim = NAVY, shutter = NAVY_SKY, stone = STONE, sign = "NAVY BRANCH 167",
	})
	ctx.reserve(80, 116, 20)
	local hqFlag = (CFrame.lookAt(hq, ctx.at(30, 140)) * CFrame.new(0, 0, -16)).Position
	Kit.Flag(hqFlag + Vector3.new(-7, 0, 0), Color3.fromRGB(60, 110, 220), 16)
	Kit.Flag(hqFlag + Vector3.new(7, 0, 0), Color3.fromRGB(245, 245, 240), 16)
	for _, b in ipairs({ { 132, 30 }, { 146, 78 } }) do
		local p = ctx.at(b[1], b[2])
		Kit.House(CFrame.lookAt(p, p + Vector3.new(-1, 0, 0)), 30, 12, WHITE, NAVY, { floors = 1, floorHeight = 10, trim = NAVY, stone = STONE, sign = "BARRACKS" })
		ctx.reserve(b[1], b[2], 18)
	end
	P(Vector3.new(26, 0.3, 40), Color3.fromRGB(196, 188, 170), CFrame.new(ctx.at(110, 54) + Vector3.new(0, 0.14, 0)), { material = M.Slate })
	Kit.Flag(ctx.at(110, 54), Color3.fromRGB(60, 110, 220), 14)
	ctx.reserve(110, 54, 16)
	-- O3 (0.1.147-remake): the Navy Commissary, a white supply office east of the main path (role Commissary,
	-- Config/FactionShops: General Store goods + Marine supplies, priced by your Marines standing)
	local coAt = ctx.at(60, 66)
	Kit.House(CFrame.lookAt(coAt, coAt + Vector3.new(-1, 0, 0)), 18, 14, WHITE, NAVY, {
		floors = 1, floorHeight = 10, hollow = "shop", sign = "NAVY COMMISSARY", trim = NAVY, stone = STONE,
	})
	ctx.reserve(60, 66, 13)
	local coSpot = v(60, 66) + v(1, 0) * Kit.InteriorSpot(14)
	api.npc(ctx, "Commissary", "Marine Quartermaster", Color3.fromRGB(70, 110, 200), "marine", coSpot.X, coSpot.Y, { SubTitle = "Marine Commissary", Lift = coAt.Y + 1.4 - GROUND }, v(0, 66))
	Kit.Flag(ctx.at(46, 56), Color3.fromRGB(60, 110, 220), 9)
	Kit.CrateStack(ctx.at(48, 80))
	-- F5b (owner, 8 Dec 2026: "forts you can walk into, many cells"): the Branch 167 Brig, a walk-in cell block east
	-- of the drill yard (World/Jail: corridor + 6 barred cells tagged JailCell), doorway west toward the yard
	local brig = ctx.at(70, 12)
	Jail.Build(CFrame.lookAt(brig, brig + Vector3.new(-1, 0, 0)), "Branch 167 Brig", { wall = WHITE, trim = NAVY, roof = Color3.fromRGB(70, 76, 92), sign = "NAVY BRIG" })
	ctx.reserve(70, 12, 22)

	-- ===== the back (0.1.175): the powder magazine west, the firing range east (lanes run toward the back shore) =====
	powderMagazine(ctx, -66, -130)
	firingRange(ctx, 92, -108)

	-- people: the Marine Registrar (Marine Cadets start in front of him), the instructor, the trader
	api.npc(ctx, "Marine", "Marine Registrar", Color3.fromRGB(70, 110, 200), "marine", -12, 64, { SubTitle = "Join the Marines" }, v(-12, 100))
	guide(ctx, api, 14, 64, v(14, 100))
	trader(ctx, api, 26, 84, v(0, 84))

	-- paths: quay -> academy, branch roads east, the shed trail west
	local COBBLE = Color3.fromRGB(196, 176, 140)
	path(ctx, { v(0, 126), v(0, 96), v(0, 58) }, 8, COBBLE, M.Cobblestone)
	path(ctx, { v(4, 66), v(50, 66) }, 5, COBBLE, M.Cobblestone)
	path(ctx, { v(4, 104), v(64, 108) }, 6, COBBLE, M.Cobblestone)
	path(ctx, { v(66, 70), v(96, 56), v(122, 40) }, 5, COBBLE, M.Cobblestone)
	path(ctx, { v(96, 56), v(134, 76) }, 5, COBBLE, M.Cobblestone)
	path(ctx, { v(-24, 40), v(-50, 60), v(-66, 86) }, 6)
	path(ctx, { v(-30, 132), v(-80, 140), v(-108, 150) }, 5, COBBLE, M.Cobblestone)
	path(ctx, { v(-50, 60), v(-76, 4), v(-84, -56), v(-66, -102) }, 5) -- round the academy rock to the magazine
	path(ctx, { v(122, 40), v(118, -14), v(102, -64), v(92, -96) }, 5, COBBLE, M.Cobblestone) -- barracks -> firing range
	path(ctx, { v(59, 12), v(30, 14) }, 5, COBBLE, M.Cobblestone) -- F5b: the Brig door -> the drill yard
	spawnPoint(ctx, 0, 112)
	greenery(ctx, 150, "pine")
	-- shore rocks, kept off the sea wall
	local function nearWall(x, z)
		for _, sx in ipairs({ -1, 1 }) do
			for i = 2, #ARM do
				local a, b = v(-ARM[i - 1].X * sx, ARM[i - 1].Y), v(-ARM[i].X * sx, ARM[i].Y)
				local ab, ap = b - a, v(x, z) - a
				local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
				if (a + ab * t - v(x, z)).Magnitude < 22 then
					return true
				end
			end
		end
		return false
	end
	shoreRocks(ctx, 56, nearWall)
end

-- ===================================================================================================================
-- Inkwell Isle (Relic Seeker): a hill with the library + its reading tower, a garden below, ruins east
local function inkwellIsle(ctx, api)
	local CREAM, PURPLE, STONE = Color3.fromRGB(240, 230, 210), Color3.fromRGB(110, 70, 160), Color3.fromRGB(186, 180, 170)
	L.Tiers(ctx, { { x = 0, z = -44, r = 46, h = 12, force = true, stairs = { SOUTH } } })
	local top = ctx.at(0, -44)
	local topY = top.Y
	local D = 20
	Kit.House(CFrame.lookAt(top, top + Vector3.new(0, 0, 1)), 30, D, CREAM, PURPLE, {
		floors = 2, floorHeight = 11, hollow = "shop", trim = Color3.fromRGB(70, 50, 90), shutter = Color3.fromRGB(150, 110, 200), stone = STONE, sign = "INKWELL LIBRARY",
	})
	-- the librarian sells maps + supplies inside (Relic Seekers start in front of the counter)
	api.npc(ctx, "Shop", "Librarian", Color3.fromRGB(150, 110, 200), nil, 0, -44 - Kit.InteriorSpot(D), { SubTitle = "Maps & Supplies", Lift = topY + 1.4 - GROUND }, v(0, 0))
	Kit.Tower(ctx.at(24, -62), 12, 34, CREAM, PURPLE, { band = Color3.fromRGB(150, 110, 200) })
	-- a giant quill + ink pot statue in the reading garden
	local g = ctx.at(-34, 46)
	Cyl(1.2, 14, STONE, g + Vector3.new(0, 0.6, 0), { material = M.Cobblestone })
	P(Vector3.new(5, 4, 5), Color3.fromRGB(40, 40, 60), CFrame.new(g + Vector3.new(0, 3.2, 0)), { material = M.Glass })
	P(Vector3.new(0.6, 12, 0.6), Color3.fromRGB(240, 240, 250), CFrame.new(g + Vector3.new(0.8, 9, 0)) * CFrame.Angles(0, 0, -0.25), decor({ material = M.SmoothPlastic }))
	P(Vector3.new(0.4, 6, 2.6), Color3.fromRGB(250, 250, 255), CFrame.new(g + Vector3.new(2.2, 13, 0)) * CFrame.Angles(0, 0, -0.25), decor({ material = M.SmoothPlastic, collide = false }))
	for i = 0, 3 do
		local a = i / 4 * math.pi * 2 + math.pi / 4
		Kit.Bench(CFrame.lookAt(ctx.at(-34 + math.cos(a) * 14, 46 + math.sin(a) * 14), g))
	end
	Kit.Flowers(ctx.at(-50, 58), 5, 10)
	Kit.Flowers(ctx.at(-18, 60), 5, 10)
	ctx.reserve(-34, 46, 18)
	-- the ruins (east): a ring of broken pillars + fallen blocks round the tomb robbers' dig
	local rng = Kit.rng
	local rc = v(76, -58)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		local p = ctx.at(rc.X + math.cos(a) * 30, rc.Y + math.sin(a) * 30)
		if ctx.free(rc.X + math.cos(a) * 30, rc.Y + math.sin(a) * 30, 2) then
			local h = rng:NextNumber(4, 13)
			P(Vector3.new(3, h, 3), STONE:Lerp(Color3.fromRGB(150, 160, 140), rng:NextNumber(0, 0.4)), CFrame.new(p + Vector3.new(0, h / 2, 0)), { material = M.Cobblestone })
			if i % 3 == 0 then
				P(Vector3.new(3, 3, 7), STONE, CFrame.new(p + Vector3.new(4, 1.5, 3)) * CFrame.Angles(0, a, 0.2), { material = M.Cobblestone })
			end
		end
	end
	guide(ctx, api, 14, 70, v(14, 110))
	trader(ctx, api, -18, 88, v(0, 88))
	path(ctx, { v(0, 134), v(0, 96), v(0, 30) }, 8, Color3.fromRGB(196, 186, 166), M.Cobblestone)
	path(ctx, { v(14, 20), v(44, -10), v(58, -34) }, 6)
	jetty(ctx)
	spawnPoint(ctx, 0, 112)
	greenery(ctx, 80, "mixed")
	shoreRocks(ctx, 36)
end

-- ===================================================================================================================
-- 0.1.57 Whetstone Isle (SIDE island, not an Origin): the sword dojo on a terrace (Master Ironreed inside teaches the
-- sword styles), a sand training yard with dummies + cutting posts below it, bamboo groves, the Duelists' Glade east
-- (their camp comes from MobZones)
local function bamboo(ctx, x, z, n)
	local rng = Kit.rng
	for _ = 1, n do
		local px, pz = x + rng:NextNumber(-7, 7), z + rng:NextNumber(-7, 7)
		if ctx.free(px, pz, 1) then
			local h = rng:NextNumber(14, 24)
			local g = Color3.fromRGB(116, 176, 72):Lerp(Color3.fromRGB(70, 130, 50), rng:NextNumber())
			local b = ctx.at(px, pz)
			P(Vector3.new(0.8, h, 0.8), g, CFrame.new(b + Vector3.new(0, h / 2, 0)), { material = M.Wood })
			for y = 4, h - 2, 4 do
				P(Vector3.new(1, 0.25, 1), g:Lerp(Color3.new(0, 0, 0), 0.25), CFrame.new(b + Vector3.new(0, y, 0)), decor({ collide = false }))
			end
			for k = 0, 1 do
				P(Vector3.new(4, 0.3, 1.2), Color3.fromRGB(124, 196, 84), CFrame.new(b + Vector3.new(0, h - k * 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0.3), decor({ collide = false }))
			end
		end
	end
	ctx.reserve(x, z, 9)
end

-- a cutting post: a straw roll on a stake
local function cuttingPost(pos)
	P(Vector3.new(0.5, 2, 0.5), DARK, CFrame.new(pos + Vector3.new(0, 1, 0)), { material = M.Wood })
	P(Vector3.new(1.4, 3.6, 1.4), STRAW, CFrame.new(pos + Vector3.new(0, 3.6, 0)), decor({ material = M.Plaster }))
	P(Vector3.new(1.6, 0.3, 1.6), Color3.fromRGB(150, 110, 60), CFrame.new(pos + Vector3.new(0, 3, 0)), decor({ collide = false }))
end

local function whetstone(ctx, api)
	local WHITE, RED, STONE = Color3.fromRGB(238, 230, 214), Color3.fromRGB(170, 46, 46), Color3.fromRGB(176, 170, 160)
	L.Tiers(ctx, { { x = 0, z = -52, r = 46, h = 10, force = true, stairs = { SOUTH } } })
	local top = ctx.at(0, -56)
	local topY = top.Y
	local W, D = 34, 24
	Kit.House(CFrame.lookAt(top, top + Vector3.new(0, 0, 1)), W, D, WHITE, RED, {
		floorHeight = 12, hollow = "dojo", trim = Color3.fromRGB(60, 40, 34), shutter = Color3.fromRGB(200, 80, 70), stone = STONE, sign = "WHETSTONE DOJO",
	})
	api.npc(ctx, "SwordMaster", "Master Ironreed", Color3.fromRGB(230, 90, 80), nil, 0, -56 - Kit.InteriorSpot(D), { SubTitle = "⚔️ Sword Styles", Style = "Swordsman", Lift = topY + 1.4 - GROUND }, v(0, 0))
	for _, sx in ipairs({ -1, 1 }) do
		Kit.Flag(ctx.at(sx * 22, -30), RED, 12)
		Kit.Lamp(ctx.at(sx * 6, -24))
	end
	-- the training yard below the terrace
	local yard = ctx.at(0, 22)
	P(Vector3.new(56, 0.3, 40), Color3.fromRGB(222, 206, 168), CFrame.new(yard + Vector3.new(0, 0.12, 0)), { material = M.Sand })
	for i = -2, 2 do
		dummy(CFrame.new(ctx.at(i * 10, 8)))
	end
	for i = -1, 1 do
		cuttingPost(ctx.at(i * 12, 34))
	end
	for _, sx in ipairs({ -1, 1 }) do
		Kit.Bench(CFrame.lookAt(ctx.at(sx * 32, 22), ctx.at(0, 22)))
	end
	ctx.reserve(0, 22, 30)
	bamboo(ctx, -64, -36, 12)
	bamboo(ctx, -78, 10, 10)
	bamboo(ctx, 58, -70, 10)
	bamboo(ctx, -40, 70, 8)
	path(ctx, { v(0, 140), v(0, 44) }, 8, Color3.fromRGB(196, 186, 166), M.Cobblestone)
	path(ctx, { v(28, 24), v(66, 30) }, 6)
	jetty(ctx)
	spawnPoint(ctx, 0, 112)
	greenery(ctx, 60, "mixed")
	shoreRocks(ctx, 30)
end

local BUILD = {
	Whetstone = whetstone,
	BastionRock = bastionRock,
	SmugglersHollow = smugglersHollow,
	ShackleReef = shackleReef,
	InkwellIsle = inkwellIsle,
}

-- a LAYOUTS module for one island: { Build = function(island, api) }
function OI.For(id)
	return {
		Build = function(island, api)
			local f = api.folderOf(island.id, Kit.parent)
			local prev = Kit.parent
			Kit.parent = f
			local c = Vector3.new(island.x, 0, 0)
			local r = island.radius
			api.base(island, c, r)
			-- the base's round "gentle hill" mounds read as stray green boxes: drop them (as Honeyslope does)
			for _, o in ipairs(f:GetChildren()) do
				local pos = o:IsA("Part") and o.CFrame.Position
				if pos and o.Material == M.Grass and o.Size.X >= 26 and o.Size.X == o.Size.Y and pos.Y < 0 then
					o:Destroy()
				end
			end
			local ctx = api.makeCtx(island, c, r, GROUND)
			ctx.foam = api.foam
			BUILD[id](ctx, api)
			api.dock(island, 1)
			api.dock(island, -1)
			api.shipyard(island)
			api.placeChests(ctx)
			api.banner(island, c)
			Kit.parent = prev
			return f
		end,
	}
end

return OI
