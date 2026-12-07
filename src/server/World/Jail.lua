-- Jail (Fruits v3 F5b, owner 8 Dec 2026: "Navy forts become enterable, with many cells"): a walk-in Navy cell block.
-- Jail.Build(cf, name, opts): cf = a ground point, its LookVector = the front (the open doorway). People-size
-- (Kit.Human: keeps its size when the island is scaled). Inside: a corridor along the front wall lit by three ceiling
-- lamps, then a row of CELLS cells behind iron bars (a barred door with a padlock each, a cot and a bucket, divider
-- walls up to the roof). Each cell's floor carries an invisible part tagged JailCell (attributes Jail = name,
-- Cell = 1..n; its LookVector faces the bars), which MarineService fills with arrested pirates.
-- opts: wall, trim, roof (Color3), sign (text over the door), cells (default 6).
local CollectionService = game:GetService("CollectionService")
local Kit = require(script.Parent.Kit)
local P = Kit.P
local M = Enum.Material

local Jail = {}

local IRON = Color3.fromRGB(58, 62, 72)
local FLOOR = Color3.fromRGB(122, 116, 106)
local COT = Color3.fromRGB(120, 86, 56)
local BLANKET = Color3.fromRGB(90, 104, 132)

local function build(cf, name, opts)
	local wall = opts.wall or Color3.fromRGB(226, 220, 208)
	local trim = opts.trim or Color3.fromRGB(44, 70, 140)
	local roof = opts.roof or Color3.fromRGB(70, 74, 86)
	local cells = opts.cells or 6
	local CW = 6 -- cell width
	local W = cells * CW + 2 -- outer width (x)
	local D = 18 -- outer depth (z): front wall -9..-8, corridor -8..-1.5, bars at -1.5, cells -1.5..8, back wall 8..9
	local H = 10 -- wall height above the floor
	local FY = 1 -- floor top
	local BARS = -1.5
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z) -- local +z = toward the back (cf -LookVector side); the doorway is at -z
	end
	-- the plinth + floor (reaches 5 below the ground for slopes), a step at the door
	P(Vector3.new(W, FY + 5, D), FLOOR, at(0, (FY - 5) / 2, 0), { material = M.Cobblestone })
	P(Vector3.new(7, 0.5, 2), FLOOR:Lerp(Color3.new(1, 1, 1), 0.1), at(0, 0.25, -D / 2 - 1), { material = M.Cobblestone })
	-- walls: back, both sides, the front with a 5 x 8 doorway in the middle
	local wy = FY + H / 2
	P(Vector3.new(W, H, 1), wall, at(0, wy, D / 2 - 0.5), { material = M.Brick })
	for _, sx in ipairs({ -1, 1 }) do
		P(Vector3.new(1, H, D - 2), wall, at(sx * (W / 2 - 0.5), wy, 0), { material = M.Brick })
		local segW = W / 2 - 2.5
		P(Vector3.new(segW, H, 1), wall, at(sx * (2.5 + segW / 2), wy, -D / 2 + 0.5), { material = M.Brick })
	end
	P(Vector3.new(5, H - 8, 1), wall, at(0, FY + 8 + (H - 8) / 2, -D / 2 + 0.5), { material = M.Brick })
	-- door frame + a navy band round the outside, the flat roof with a low parapet
	for _, sx in ipairs({ -1, 1 }) do
		P(Vector3.new(0.6, 8.4, 1.3), trim, at(sx * 2.8, FY + 4.2, -D / 2 + 0.5), { material = M.Wood })
	end
	P(Vector3.new(6.2, 0.6, 1.3), trim, at(0, FY + 8.3, -D / 2 + 0.5), { material = M.Wood })
	for _, sz in ipairs({ -1, 1 }) do -- the band: four strips on the outside faces only (never across the inside)
		P(Vector3.new(W + 0.3, 0.9, 0.2), trim, at(0, FY + H - 1.2, sz * (D / 2 + 0.05)), Kit.decor({ material = M.Slate }))
		P(Vector3.new(0.2, 0.9, D + 0.3), trim, at(sz * (W / 2 + 0.05), FY + H - 1.2, 0), Kit.decor({ material = M.Slate }))
	end
	P(Vector3.new(W + 1, 1, D + 1), roof, at(0, FY + H + 0.5, 0), { material = M.Slate })
	for _, sx in ipairs({ -1, 1 }) do
		P(Vector3.new(0.8, 1.2, D + 1), roof, at(sx * (W / 2 + 0.1), FY + H + 1.6, 0), Kit.decor({ material = M.Slate }))
	end
	P(Vector3.new(W + 1, 1.2, 0.8), roof, at(0, FY + H + 1.6, D / 2 + 0.1), Kit.decor({ material = M.Slate }))
	P(Vector3.new(W + 1, 1.2, 0.8), roof, at(0, FY + H + 1.6, -D / 2 - 0.1), Kit.decor({ material = M.Slate }))
	-- small barred windows high in the front wall, either side of the door
	for _, sx in ipairs({ -1, 1 }) do
		for k = 1, 2 do
			local x = sx * (5 + k * (W / 2 - 6) / 2.4)
			P(Vector3.new(2.4, 1.4, 1.1), Color3.fromRGB(20, 22, 28), at(x, FY + 7.4, -D / 2 + 0.5), Kit.decor({ material = M.Slate }))
			for b = -1, 1 do
				P(Vector3.new(0.2, 1.4, 0.2), IRON, at(x + b * 0.6, FY + 7.4, -D / 2 - 0.08), Kit.decor({ material = M.Metal }))
			end
		end
	end
	if opts.sign then
		Kit.Sign(opts.sign, at(0, FY + 9.6, -D / 2 - 0.45) * CFrame.Angles(0, math.pi, 0), Vector2.new(9, 1.6), Color3.fromRGB(255, 255, 255), trim)
	end
	-- corridor lamps (always lit: no windows worth the name)
	for _, x in ipairs({ -W / 3, 0, W / 3 }) do
		local lamp = P(Vector3.new(1.2, 0.5, 1.2), Color3.fromRGB(255, 214, 140), at(x, FY + H - 0.25, (-D / 2 + 1 + BARS) / 2), Kit.decor({ material = M.Neon, collide = false }))
		local light = Instance.new("PointLight")
		light.Range = 16
		light.Brightness = 0.9
		light.Color = Color3.fromRGB(255, 210, 150)
		light.Shadows = false
		light.Parent = lamp
	end
	-- the cells
	local x0 = -W / 2 + 1
	for i = 1, cells do
		local a, b = x0 + (i - 1) * CW, x0 + i * CW
		local mid = (a + b) / 2
		local depth = (D / 2 - 1) - BARS -- bars to the back wall
		local cz = BARS + depth / 2
		if i > 1 then -- divider wall up to the roof
			P(Vector3.new(0.6, H, depth), wall:Lerp(Color3.new(0, 0, 0), 0.08), at(a, wy, cz), { material = M.Brick })
		end
		-- the bars: posts at the cell's edges, bars every 0.75, two rails, the door's lock box
		for _, x in ipairs({ a + 0.45, b - 0.45 }) do
			P(Vector3.new(0.5, H, 0.5), IRON, at(x, wy, BARS), { material = M.Metal })
		end
		local n = math.floor((CW - 1.2) / 0.75)
		for k = 1, n do
			local x = a + 0.7 + k * (CW - 1.4) / (n + 1)
			P(Vector3.new(0.28, H, 0.28), IRON, at(x, wy, BARS), { material = M.Metal })
		end
		for _, y in ipairs({ FY + 1.2, FY + H - 1.6 }) do
			P(Vector3.new(CW - 0.9, 0.35, 0.42), IRON, at(mid, y, BARS), Kit.decor({ material = M.Metal }))
		end
		P(Vector3.new(0.6, 0.8, 0.7), Color3.fromRGB(150, 120, 60), at(mid + 1.2, FY + 4, BARS), Kit.decor({ material = M.Metal }))
		-- a number over the door
		Kit.Sign(tostring(i), at(mid, FY + H - 0.9, BARS - 0.3) * CFrame.Angles(0, math.pi, 0), Vector2.new(1.2, 0.9), Color3.fromRGB(255, 240, 190), IRON, nil)
		-- a cot along the side wall, a bucket in the corner
		P(Vector3.new(1.8, 0.5, 4.2), COT, at(b - 1.4, FY + 1.2, D / 2 - 3.4), { material = M.Wood })
		P(Vector3.new(1.6, 0.2, 3.4), BLANKET, at(b - 1.4, FY + 1.55, D / 2 - 3.2), Kit.decor({ material = M.Fabric }))
		for _, z in ipairs({ D / 2 - 5.2, D / 2 - 1.6 }) do
			P(Vector3.new(0.3, 0.95, 0.3), COT, at(b - 0.65, FY + 0.47, z), Kit.decor({ material = M.Wood }))
			P(Vector3.new(0.3, 0.95, 0.3), COT, at(b - 2.15, FY + 0.47, z), Kit.decor({ material = M.Wood }))
		end
		Kit.Cyl(0.9, 0.9, Color3.fromRGB(110, 96, 80), (at(a + 1.1, FY + 0.45, D / 2 - 2)).Position, Kit.decor({ material = M.Wood }))
		-- the spot MarineService uses (invisible, no collision): its LookVector faces the bars (front)
		local spot = P(Vector3.new(CW - 1.6, 0.2, depth - 2), FLOOR, at(mid, FY + 0.1, cz), { transparency = 1, collide = false, name = "JailCell" })
		spot.CanQuery = false
		spot.CanTouch = false
		spot.CastShadow = false
		spot:SetAttribute("Jail", name)
		spot:SetAttribute("Cell", i)
		CollectionService:AddTag(spot, "JailCell")
	end
end

function Jail.Build(cf, name, opts)
	return Kit.Human(cf.Position, build, cf, name, opts or {})
end

return Jail
