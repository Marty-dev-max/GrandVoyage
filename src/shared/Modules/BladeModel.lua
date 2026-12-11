-- BladeModel (v0.25.104, owner: every sword is a real model in many colors): swords built from blocks at runtime from a
-- spec in Items.lua (def.blade), so a new color is one line of config and no upload.
-- Same frame as the old Wep_Sword mesh (WeaponService offsets stay valid): length along Z, tip at -Z, cutting edge -Y,
-- the flats face +-X, pivot on the grip ("drawn"); "sheathed" (blade in its scabbard) and "scabbard" (empty) pivot on
-- their center like the old SwordSheathed / Scabbard meshes.
-- spec = { form = "Katana" | "Cutlass" | "Wooden" | "Axe" | "Claw" | "Saw" (0.1.88) | "Maul" | "Jitte" (0.1.238), shape?, hilt?, blade, edge, guard, wrap, wrap2?, pommel?, scabbard?, glow? }
-- (colors hex; shape = SHAPES key; hilt = guard style: Katana square|round|flower|oval|bar|cross, Cutlass bow|basket|shell|cross|ring)
-- 0.1.399 story names (Plan-Story-Names D2): hamon = hex of a wavy temper line above the edge (Kitetsu), fur = hex of a
-- fur ring round the scabbard mouth (Kikoku), shape "nodachi", Jitte lenMul (Nanashaku Jitte), form "Cross" (Yoru:
-- black cross-hilted greatsword, item Blade_Nightfall)
local BladeModel = {}

local hex = Color3.fromHex
local A = CFrame.Angles

local function block(m, name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = m
	return p
end

-- form shape numbers: blade start (z, toward the tip), blade length, width at the guard / at the tip, curve (tip rises
-- toward the spine), grip length
local FORMS = {
	Katana = { z0 = -0.5, len = 3.5, w0 = 0.22, w1 = 0.2, curve = 0.2, grip = 0.95, thick = 0.07 },
	Cutlass = { z0 = -0.45, len = 3.3, w0 = 0.3, w1 = 0.42, curve = 0.32, grip = 0.85, thick = 0.08 },
	Wooden = { z0 = -0.5, len = 3.4, w0 = 0.24, w1 = 0.22, curve = 0.14, grip = 0.95, thick = 0.12 },
}
-- owner (v0.25.104): blades of a form differ by blade shape, guard style and the colors of grip + scabbard
-- shape = multipliers on the form's numbers (len, w0, w1, curve)
local SHAPES = {
	straight = { curve = 0.25 },
	deep = { curve = 1.8 },
	slim = { w0 = 0.8, w1 = 0.75, len = 1.06 },
	broad = { w0 = 1.25, w1 = 1.35 },
	long = { len = 1.15, w1 = 0.9 },
	hooked = { curve = 2.1, w1 = 1.1 },
	falchion = { w0 = 1.1, w1 = 1.6, curve = 0.6 },
	dagger = { len = 0.4, w0 = 0.95, w1 = 0.75, curve = 0.4, grip = 0.75 }, -- 0.1.88 knives (Captain Confetti)
	nodachi = { len = 1.32, w0 = 0.95, w1 = 0.85, curve = 0.7, grip = 1.3 }, -- 0.1.399 Kikoku: long field sword, long grip
}
local SEG = 8

-- the blade: SEG blocks following the curve, a bright edge strip on the -Y side, a short angled tip
local function blade(m, f, spec)
	local bladeC = hex(spec.blade)
	local edgeC = hex(spec.edge or spec.blade)
	local wood = spec.form == "Wooden"
	local mat = wood and Enum.Material.Wood or Enum.Material.SmoothPlastic
	local segLen = f.len / SEG
	local function at(t)
		return f.curve * t * t -- y offset of the spine line at t (0 = guard, 1 = tip)
	end
	-- voxel steps: axis-aligned blocks touching end to end (rotated, overlapping blocks z-fought and looked like
	-- stacked plates), the curve = a small rise per block; the last two blocks narrow to the point along the spine
	local glow = spec.glow and Enum.Material.Neon or nil
	local lastTop, lastW = 0, 0
	for i = 0, SEG - 1 do
		local tm = (i + 0.5) / SEG
		local w = f.w0 + (f.w1 - f.w0) * tm
		local y, z = at(tm), f.z0 - (i + 0.5) * segLen
		if i == SEG - 1 then
			w = w * 0.62
			y = y + w * 0.3
		end
		local cf = CFrame.new(0, y, z)
		lastTop, lastW = y + w / 2, w
		block(m, "Blade", Vector3.new(f.thick, w, segLen), cf, bladeC, mat)
		if not wood then
			block(m, "Edge", Vector3.new(f.thick + 0.012, 0.07, segLen), cf * CFrame.new(0, -w / 2 + 0.03, 0), edgeC, glow)
			if spec.hamon then
				-- wavy temper line: a thin stripe that steps up and down from block to block
				block(m, "Hamon", Vector3.new(f.thick + 0.01, 0.035, segLen), cf * CFrame.new(0, -w / 2 + 0.1 + (i % 2) * 0.04, 0), hex(spec.hamon))
			end
		end
	end
	local tw = lastW * 0.5
	local tcf = CFrame.new(0, lastTop - tw / 2, f.z0 - f.len - segLen * 0.25)
	block(m, "Blade", Vector3.new(f.thick, tw, segLen * 0.5), tcf, wood and bladeC or edgeC, wood and mat or glow)
	if spec.form == "Katana" then
		-- the collar (gold) where the blade meets the guard
		block(m, "Collar", Vector3.new(f.thick + 0.06, f.w0 + 0.06, 0.1), CFrame.new(0, 0, f.z0 + 0.02), hex(spec.pommel or "D9A441"))
	end
end

local function hilt(m, f, spec)
	local guardC = hex(spec.guard)
	local wrapC = hex(spec.wrap)
	local wrap2 = hex(spec.wrap2 or spec.wrap):Lerp(Color3.new(), spec.wrap2 and 0 or 0.25)
	local pommelC = hex(spec.pommel or spec.guard)
	local zg = f.z0 + 0.08 -- guard plane
	local light = guardC:Lerp(Color3.new(1, 1, 1), 0.22)
	local dark = guardC:Lerp(Color3.new(), 0.2)
	local function g(size, y, z, c)
		block(m, "Guard", size, CFrame.new(0, y, zg + (z or 0)), c or guardC)
	end
	local style = spec.hilt
	if spec.form == "Wooden" then
		block(m, "Guard", Vector3.new(0.34, 0.4, 0.08), CFrame.new(0, 0, zg), guardC, Enum.Material.Wood)
	elseif spec.form == "Cutlass" then
		local bow = function() -- knuckle bow on the edge side from the guard down to the pommel
			g(Vector3.new(0.1, 0.12, f.grip + 0.1), -0.32, (f.grip + 0.1) / 2)
			g(Vector3.new(0.1, 0.18, 0.1), -0.24, f.grip + 0.08)
		end
		if style == "basket" then
			-- plates closing around the hand on both sides
			g(Vector3.new(0.12, 0.66, 0.1), -0.05, 0)
			bow()
			for _, x in ipairs({ -0.16, 0.16 }) do
				block(m, "Guard", Vector3.new(0.05, 0.36, 0.5), CFrame.new(x, -0.16, zg + 0.27), dark)
				block(m, "Guard", Vector3.new(0.06, 0.06, 0.5), CFrame.new(x * 1.15, -0.02, zg + 0.27), light)
			end
		elseif style == "shell" then
			-- a big round shell over the hand + bow
			g(Vector3.new(0.12, 0.5, 0.1), -0.05, 0)
			bow()
			g(Vector3.new(0.44, 0.36, 0.06), -0.12, 0.07, dark)
			g(Vector3.new(0.34, 0.46, 0.06), -0.12, 0.07, dark)
			g(Vector3.new(0.18, 0.18, 0.08), -0.12, 0.08, light)
		elseif style == "cross" then
			-- open crossbar, quillons curled toward the tip, no bow
			g(Vector3.new(0.12, 0.74, 0.1), 0, 0)
			g(Vector3.new(0.12, 0.1, 0.16), 0.36, -0.1, light)
			g(Vector3.new(0.12, 0.1, 0.16), -0.36, -0.1, light)
		elseif style == "ring" then
			-- bow + a thumb ring loop on the spine side
			g(Vector3.new(0.12, 0.58, 0.1), -0.05, 0)
			bow()
			g(Vector3.new(0.08, 0.06, 0.26), 0.3, 0.1, light)
			g(Vector3.new(0.08, 0.22, 0.06), 0.3, 0.22, light)
		else -- "bow" (default): crossbar + knuckle bow + small shell
			g(Vector3.new(0.12, 0.62, 0.1), -0.05, 0)
			bow()
			g(Vector3.new(0.3, 0.3, 0.06), -0.1, 0.07, dark)
		end
	else -- Katana tsuba styles
		if style == "round" then
			-- stepped disc (two crossed bars + a core)
			g(Vector3.new(0.5, 0.34, 0.08), 0)
			g(Vector3.new(0.34, 0.54, 0.08), 0)
			g(Vector3.new(0.44, 0.46, 0.08), 0)
			g(Vector3.new(0.24, 0.3, 0.1), 0, 0, light)
		elseif style == "flower" then
			-- four lobes
			g(Vector3.new(0.3, 0.34, 0.08), 0)
			for _, o in ipairs({ { 0, 0.22 }, { 0, -0.22 }, { 0.2, 0 }, { -0.2, 0 } }) do
				block(m, "Guard", Vector3.new(0.16, 0.16, 0.08), CFrame.new(o[1], o[2], zg), light)
			end
		elseif style == "oval" then
			-- long in the blade's plane, thin across
			g(Vector3.new(0.3, 0.62, 0.08), 0)
			g(Vector3.new(0.22, 0.5, 0.1), 0, 0, light)
		elseif style == "cross" then
			-- 0.1.399 Kikoku: a cross-shaped guard (tall + wide arms, a light core)
			g(Vector3.new(0.16, 0.66, 0.08), 0)
			g(Vector3.new(0.56, 0.18, 0.08), 0)
			g(Vector3.new(0.2, 0.22, 0.1), 0, 0, light)
		elseif style == "bar" then
			-- a plain slim bar, almost no guard
			g(Vector3.new(0.2, 0.36, 0.06), 0)
		else -- "square" (default) with a lighter inner plate
			g(Vector3.new(0.46, 0.5, 0.08), 0)
			g(Vector3.new(0.36, 0.4, 0.1), 0, 0, light)
		end
	end
	-- grip: alternating wrap bands, then the pommel cap
	local n = 6
	local seg = f.grip / n
	for i = 0, n - 1 do
		local z = zg + 0.04 + seg * (i + 0.5)
		local big = i % 2 == 0
		block(m, "Grip", Vector3.new(big and 0.22 or 0.19, big and 0.26 or 0.23, seg + 0.01), CFrame.new(0, 0, z), big and wrapC or wrap2, Enum.Material.Fabric)
	end
	block(m, "Pommel", Vector3.new(0.25, 0.29, 0.12), CFrame.new(0, 0, zg + 0.04 + f.grip + 0.05), pommelC)
end

local function scabbard(m, f, spec)
	local c = hex(spec.scabbard or "3A2A22")
	local trim = hex(spec.pommel or spec.guard)
	local len = f.len + 0.08
	local zc = f.z0 - len / 2
	block(m, "Scabbard", Vector3.new(f.thick + 0.12, math.max(f.w0, f.w1) + 0.12, len), CFrame.new(0, f.curve * 0.3, zc) * A(math.rad(-3), 0, 0), c)
	block(m, "Scabbard", Vector3.new(f.thick + 0.16, math.max(f.w0, f.w1) + 0.16, 0.14), CFrame.new(0, 0.02, f.z0 - 0.1), trim) -- mouth
	block(m, "Scabbard", Vector3.new(f.thick + 0.16, math.max(f.w0, f.w1) + 0.12, 0.18), CFrame.new(0, f.curve * 0.62, f.z0 - len + 0.1), trim) -- chape
	if spec.fur then
		-- 0.1.399 Kikoku: a shaggy fur ring a little below the mouth (two offset blocks = tufts)
		local fc = hex(spec.fur)
		local w = math.max(f.w0, f.w1)
		block(m, "Scabbard", Vector3.new(f.thick + 0.34, w + 0.3, 0.3), CFrame.new(0, 0.02, f.z0 - 0.42), fc, Enum.Material.Fabric)
		block(m, "Scabbard", Vector3.new(f.thick + 0.26, w + 0.38, 0.2), CFrame.new(0, 0.02, f.z0 - 0.5), fc:Lerp(Color3.new(), 0.12), Enum.Material.Fabric)
	end
end

-- ===== 0.1.88 boss forms (owner): built whole, same frame (grip at the pivot, head / blades toward -Z, edge -Y) =====
local function bands(m, spec, z0, z1, n)
	local wrapC = hex(spec.wrap2 or spec.wrap)
	local seg = (z1 - z0) / n
	for i = 0, n - 1 do
		if i % 2 == 0 then
			block(m, "Grip", Vector3.new(0.22, 0.25, seg), CFrame.new(0, 0, z0 + seg * (i + 0.5)), wrapC, Enum.Material.Fabric)
		end
	end
end

-- bearded axe: long wooden haft, dark socket, a blade that flares down and back toward the hand, a short poll
local function axe(m, spec)
	local steel, edgeC, dark = hex(spec.blade), hex(spec.edge or spec.blade), hex(spec.guard)
	local glow = spec.glow and Enum.Material.Neon or nil
	block(m, "Grip", Vector3.new(0.17, 0.2, 3.1), CFrame.new(0, 0, -0.75), hex(spec.wrap), Enum.Material.Wood)
	bands(m, spec, -0.1, 0.75, 5)
	block(m, "Pommel", Vector3.new(0.24, 0.27, 0.14), CFrame.new(0, 0, 0.86), hex(spec.pommel or spec.guard))
	block(m, "Guard", Vector3.new(0.27, 0.34, 0.56), CFrame.new(0, 0, -2.02), dark) -- socket
	block(m, "Guard", Vector3.new(0.23, 0.27, 0.07), CFrame.new(0, 0, -1.68), dark) -- collar ring
	block(m, "Guard", Vector3.new(0.21, 0.22, 0.3), CFrame.new(0, 0.27, -2.02), dark) -- poll
	-- head rows from the socket down: { y, near-tip z, near-hand z }; each row reaches further back (the beard)
	local rows = { { -0.27, -2.28, -1.78 }, { -0.47, -2.32, -1.6 }, { -0.67, -2.36, -1.38 }, { -0.87, -2.4, -1.14 } }
	for _, r in ipairs(rows) do
		block(m, "Blade", Vector3.new(0.08, 0.2, r[3] - r[2]), CFrame.new(0, r[1], (r[2] + r[3]) / 2), steel)
	end
	block(m, "Edge", Vector3.new(0.09, 0.12, 1.5), CFrame.new(0, -1.03, -1.67), edgeC, glow)
	block(m, "Edge", Vector3.new(0.09, 0.62, 0.1), CFrame.new(0, -0.7, -2.44), edgeC, glow) -- the toe of the edge
	for _, x in ipairs({ -0.05, 0.05 }) do
		block(m, "Guard", Vector3.new(0.02, 0.09, 0.09), CFrame.new(x, -0.3, -2.02), dark) -- rivets
	end
end

-- claw gauntlet: a fist-sized glove, knuckle plate, four thin blades that hook down at the tips (cat claws)
local function claw(m, spec)
	local steel, edgeC = hex(spec.blade), hex(spec.edge or spec.blade)
	local glow = spec.glow and Enum.Material.Neon or nil
	block(m, "Grip", Vector3.new(0.36, 0.42, 0.7), CFrame.new(0, 0, 0.12), hex(spec.wrap), Enum.Material.Fabric)
	block(m, "Grip", Vector3.new(0.38, 0.44, 0.12), CFrame.new(0, 0, 0.42), hex(spec.wrap2 or spec.wrap), Enum.Material.Fabric) -- cuff
	block(m, "Guard", Vector3.new(0.42, 0.5, 0.16), CFrame.new(0, 0, -0.26), hex(spec.guard), Enum.Material.Metal)
	local segs, len = 6, 2.3
	for k, y in ipairs({ 0.18, 0.06, -0.06, -0.18 }) do
		local l = len * (k == 1 and 0.9 or k == 4 and 0.85 or 1)
		local sl = l / segs
		for i = 0, segs - 1 do
			local t = (i + 0.5) / segs
			local dy = -0.42 * t * t * t -- straight, then hooks down near the tip
			local last = i == segs - 1
			block(m, last and "Edge" or "Blade", Vector3.new(0.05, last and 0.05 or 0.07, sl + 0.01), CFrame.new(0, y + dy, -0.34 - sl * (i + 0.5)), last and edgeC or steel, last and glow or nil)
		end
	end
end

-- saw blade: long wrapped grip with gold rings, a broad bar, big triangular teeth along the edge, a gold spine strip,
-- three dark rivets, and a fin-shaped tip that rises (our own shape: no straight hammerhead end)
local function saw(m, spec)
	local steel, edgeC, gold = hex(spec.blade), hex(spec.edge or spec.blade), hex(spec.pommel or spec.guard)
	block(m, "Grip", Vector3.new(0.21, 0.24, 1.35), CFrame.new(0, 0, 0.45), hex(spec.wrap), Enum.Material.Fabric)
	for _, z in ipairs({ -0.12, 0.45, 1.05 }) do
		block(m, "Guard", Vector3.new(0.27, 0.3, 0.1), CFrame.new(0, 0, z), gold, Enum.Material.Metal) -- rings
	end
	block(m, "Pommel", Vector3.new(0.26, 0.3, 0.14), CFrame.new(0, 0, 1.18), gold, Enum.Material.Metal)
	block(m, "Guard", Vector3.new(0.3, 0.58, 0.12), CFrame.new(0, 0.05, -0.22), hex(spec.guard), Enum.Material.Metal)
	local z0, len, w, n = -0.3, 3.8, 0.44, 9
	local seg = len / n
	for i = 0, n - 1 do
		local t = (i + 0.5) / n
		local y = 0.18 * t * t -- slight rise toward the tip
		local z = z0 - seg * (i + 0.5)
		block(m, "Blade", Vector3.new(0.09, w, seg + 0.01), CFrame.new(0, y, z), steel)
		block(m, "Guard", Vector3.new(0.1, 0.06, seg + 0.01), CFrame.new(0, y + w / 2 - 0.03, z), gold) -- spine
		-- a tooth: three stacked steps getting shorter, leaning toward the grip
		local by = y - w / 2
		block(m, "Edge", Vector3.new(0.08, 0.1, seg * 0.85), CFrame.new(0, by - 0.05, z + seg * 0.05), edgeC)
		block(m, "Edge", Vector3.new(0.08, 0.1, seg * 0.5), CFrame.new(0, by - 0.15, z + seg * 0.2), edgeC)
		block(m, "Edge", Vector3.new(0.08, 0.08, seg * 0.2), CFrame.new(0, by - 0.24, z + seg * 0.33), edgeC)
		if i == 2 or i == 4 or i == 6 then
			block(m, "Guard", Vector3.new(0.11, 0.1, 0.1), CFrame.new(0, y, z), hex(spec.wrap)) -- rivet
		end
	end
	-- the fin tip: rises above the spine and slants back
	local ty = 0.18
	block(m, "Blade", Vector3.new(0.09, w + 0.2, seg * 0.6), CFrame.new(0, ty + 0.1, z0 - len - seg * 0.3), steel)
	block(m, "Edge", Vector3.new(0.09, 0.24, seg * 0.35), CFrame.new(0, ty + w / 2 + 0.2, z0 - len - seg * 0.2), edgeC)
end

-- 0.1.97 Armada Siege Maul: a long iron-collared haft, an eight-sided steel head (stacked crosswise blocks) with gold
-- bands, a broad striking plate underneath (-Y) and a small anchor crown on top (our own Armada mark)
local function maul(m, spec)
	local steel, edgeC, gold, dark = hex(spec.blade), hex(spec.edge or spec.blade), hex(spec.pommel or spec.guard), hex(spec.guard)
	block(m, "Grip", Vector3.new(0.24, 0.26, 4.2), CFrame.new(0, 0, -1.2), hex(spec.wrap), Enum.Material.Wood)
	bands(m, spec, -0.1, 0.8, 5)
	block(m, "Pommel", Vector3.new(0.34, 0.36, 0.2), CFrame.new(0, 0, 0.95), gold, Enum.Material.Metal)
	for _, z in ipairs({ -2.35, -2.95 }) do
		block(m, "Guard", Vector3.new(0.34, 0.36, 0.14), CFrame.new(0, 0, z), dark, Enum.Material.Metal) -- iron collars
	end
	local hz = -3.6
	block(m, "Blade", Vector3.new(0.95, 1.9, 0.95), CFrame.new(0, 0, hz), steel, Enum.Material.Metal)
	block(m, "Blade", Vector3.new(1.12, 1.5, 0.66), CFrame.new(0, 0, hz), steel, Enum.Material.Metal) -- chamfers: eight sides
	block(m, "Blade", Vector3.new(0.66, 1.5, 1.12), CFrame.new(0, 0, hz), steel, Enum.Material.Metal)
	for _, y in ipairs({ -0.5, 0.5 }) do
		block(m, "Guard", Vector3.new(1.16, 0.14, 1.16), CFrame.new(0, y, hz), gold, Enum.Material.Metal)
	end
	block(m, "Edge", Vector3.new(1.08, 0.2, 1.08), CFrame.new(0, -1.02, hz), edgeC, Enum.Material.Metal) -- striking plate
	block(m, "Guard", Vector3.new(0.7, 0.12, 0.7), CFrame.new(0, 1.0, hz), gold, Enum.Material.Metal) -- top cap
	block(m, "Guard", Vector3.new(0.16, 0.42, 0.16), CFrame.new(0, 1.27, hz), gold, Enum.Material.Metal) -- anchor shank
	block(m, "Guard", Vector3.new(0.62, 0.12, 0.14), CFrame.new(0, 1.42, hz), gold, Enum.Material.Metal) -- anchor stock
	for _, x in ipairs({ -1, 1 }) do
		block(m, "Guard", Vector3.new(0.12, 0.2, 0.14), CFrame.new(x * 0.27, 1.27, hz), gold, Enum.Material.Metal) -- flukes
		for _, y in ipairs({ -0.2, 0.2 }) do
			block(m, "Guard", Vector3.new(0.08, 0.12, 0.12), CFrame.new(x * 0.58, y, hz), dark) -- rivets
		end
	end
end

-- 0.1.238 Seastone Jitte (Fruits v3 F5a-2): a short wrapped grip with a brass ring pommel, an iron collar, an
-- eight-sided Seastone rod (two crossed blocks, a pale tip cap) and the side hook on the spine (+Y): a stem off the
-- rod, then a prong running back up beside it toward the tip. Grip at the pivot like every drawn weapon.
local function jitte(m, spec)
	local stone, pale, iron, brass = hex(spec.blade), hex(spec.edge or spec.blade), hex(spec.guard), hex(spec.pommel or spec.guard)
	block(m, "Grip", Vector3.new(0.22, 0.22, 0.95), CFrame.new(0, 0, 0.1), hex(spec.wrap), Enum.Material.Fabric)
	bands(m, spec, -0.32, 0.52, 5)
	block(m, "Pommel", Vector3.new(0.3, 0.3, 0.12), CFrame.new(0, 0, 0.62), brass, Enum.Material.Metal)
	block(m, "Pommel", Vector3.new(0.08, 0.28, 0.08), CFrame.new(0, 0, 0.76), brass, Enum.Material.Metal) -- cord ring
	block(m, "Guard", Vector3.new(0.3, 0.3, 0.16), CFrame.new(0, 0, -0.44), iron, Enum.Material.Metal)
	local z0, len = -0.52, 2.05 * (spec.lenMul or 1) -- 0.1.399 lenMul: Nanashaku Jitte (seven shaku) is longer
	block(m, "Blade", Vector3.new(0.17, 0.17, len), CFrame.new(0, 0, z0 - len / 2), stone, Enum.Material.Slate)
	block(m, "Blade", Vector3.new(0.12, 0.21, len), CFrame.new(0, 0, z0 - len / 2), stone, Enum.Material.Slate) -- eight sides
	block(m, "Blade", Vector3.new(0.21, 0.12, len), CFrame.new(0, 0, z0 - len / 2), stone, Enum.Material.Slate)
	block(m, "Edge", Vector3.new(0.14, 0.14, 0.16), CFrame.new(0, 0, z0 - len - 0.06), pale, Enum.Material.Metal) -- tip cap
	for _, z in ipairs({ -1.0, z0 - len + 0.2 }) do
		block(m, "Edge", Vector3.new(0.22, 0.22, 0.06), CFrame.new(0, 0, z), pale, Enum.Material.Metal) -- pale Seastone rings
	end
	-- the hook: collar on the rod, a stem out to the spine side, the prong back toward the tip
	local hz = -0.68
	block(m, "Guard", Vector3.new(0.25, 0.25, 0.14), CFrame.new(0, 0, hz), brass, Enum.Material.Metal)
	block(m, "Guard", Vector3.new(0.1, 0.3, 0.1), CFrame.new(0, 0.24, hz), iron, Enum.Material.Metal)
	block(m, "Guard", Vector3.new(0.1, 0.1, 0.6), CFrame.new(0, 0.36, hz - 0.25), iron, Enum.Material.Metal)
	block(m, "Guard", Vector3.new(0.08, 0.08, 0.08), CFrame.new(0, 0.33, hz - 0.58), iron, Enum.Material.Metal) -- prong tip bends in
end

-- 0.1.399 Yoru (Plan D2, owner's ref: Mihawk's sword): a huge black greatsword with a pale-gold CROSS hilt. A very long
-- crossguard (wider than the blade is long at the hilt end), a long gold spine piece running down the blade's base to a
-- diamond, blue gems on the guard, a long pale wrapped grip with a blue ball pommel; the blade widens toward a clipped
-- tip and rises gently toward the spine (+Y), black with a teal sheen along the edge.
local function cross(m, spec)
	local steel, edgeC, gold, wrapC = hex(spec.blade), hex(spec.edge or spec.blade), hex(spec.guard), hex(spec.wrap)
	local wrap2 = hex(spec.wrap2 or spec.wrap)
	local jewel = hex(spec.jewel or "2E5BD8")
	local pale = gold:Lerp(Color3.new(1, 1, 1), 0.25)
	local glow = spec.glow and Enum.Material.Neon or nil
	-- grip: long, pale wrap with dark cross bands, blue ball pommel on a gold cap
	block(m, "Grip", Vector3.new(0.19, 0.21, 1.45), CFrame.new(0, 0, 0.66), wrapC, Enum.Material.Fabric)
	for i = 0, 6 do
		block(m, "Grip", Vector3.new(0.21, 0.23, 0.07), CFrame.new(0, 0, 0.05 + i * 0.2), wrap2, Enum.Material.Fabric)
	end
	block(m, "Pommel", Vector3.new(0.24, 0.26, 0.1), CFrame.new(0, 0, 1.43), gold, Enum.Material.Metal)
	block(m, "Pommel", Vector3.new(0.3, 0.3, 0.26), CFrame.new(0, 0, 1.6), jewel, Enum.Material.Glass)
	block(m, "Pommel", Vector3.new(0.2, 0.36, 0.16), CFrame.new(0, 0, 1.6), jewel, Enum.Material.Glass)
	-- crossguard along the blade's width (Y): long arms, a knob + a blue gem near each end, a raised centre
	local zg = -0.1
	block(m, "Guard", Vector3.new(0.2, 2.3, 0.16), CFrame.new(0, 0, zg), gold, Enum.Material.Metal)
	block(m, "Guard", Vector3.new(0.12, 2.2, 0.06), CFrame.new(0.1, 0, zg), pale, Enum.Material.Metal) -- bevel line
	for _, sy in ipairs({ -1, 1 }) do
		block(m, "Guard", Vector3.new(0.26, 0.2, 0.24), CFrame.new(0, sy * 1.18, zg), gold, Enum.Material.Metal)
		block(m, "Guard", Vector3.new(0.28, 0.12, 0.12), CFrame.new(0, sy * 0.88, zg), jewel, Enum.Material.Glass)
		block(m, "Guard", Vector3.new(0.28, 0.12, 0.12), CFrame.new(0, sy * 0.45, zg), jewel, Enum.Material.Glass)
	end
	block(m, "Guard", Vector3.new(0.3, 0.34, 0.3), CFrame.new(0, 0, zg), gold, Enum.Material.Metal)
	block(m, "Guard", Vector3.new(0.32, 0.16, 0.16), CFrame.new(0, 0, zg), jewel, Enum.Material.Glass)
	-- the cross's long arm: a gold spine piece down the blade's base, ending in a diamond
	block(m, "Guard", Vector3.new(0.2, 0.18, 1.5), CFrame.new(0, 0.04, zg - 0.83), gold, Enum.Material.Metal)
	block(m, "Guard", Vector3.new(0.21, 0.08, 1.4), CFrame.new(0, 0.04, zg - 0.83), pale, Enum.Material.Metal)
	block(m, "Guard", Vector3.new(0.22, 0.3, 0.2), CFrame.new(0, 0.04, zg - 1.62), gold, Enum.Material.Metal)
	block(m, "Guard", Vector3.new(0.23, 0.14, 0.12), CFrame.new(0, 0.04, zg - 1.62), jewel, Enum.Material.Glass)
	-- blade: wide, black, widening toward the tip, rising gently toward the spine; teal sheen on the edge side
	local z0, len, n = -0.2, 5.0, 10
	local seg = len / n
	local lastTop, lastW = 0, 0
	for i = 0, n - 1 do
		local t = (i + 0.5) / n
		local w = 0.5 + 0.22 * t
		local y = 0.16 * t * t
		if i == n - 1 then
			w = w * 0.7
			y = y + w * 0.22
		end
		local cf = CFrame.new(0, y, z0 - (i + 0.5) * seg)
		lastTop, lastW = y + w / 2, w
		block(m, "Blade", Vector3.new(0.12, w, seg), cf, steel)
		block(m, "Edge", Vector3.new(0.13, 0.1, seg), cf * CFrame.new(0, -w / 2 + 0.05, 0), edgeC, glow)
		block(m, "Edge", Vector3.new(0.125, 0.05, seg), cf * CFrame.new(0, -w / 2 + 0.15, 0), steel:Lerp(edgeC, 0.5))
	end
	local tw = lastW * 0.5
	block(m, "Edge", Vector3.new(0.12, tw, seg * 0.55), CFrame.new(0, lastTop - tw / 2, z0 - len - seg * 0.27), edgeC, glow) -- clipped point
end

local CUSTOM = { Axe = axe, Claw = claw, Saw = saw, Maul = maul, Jitte = jitte, Cross = cross }

-- mode: "drawn" (default) | "sheathed" | "scabbard" | "preview" (drawn, framed diagonally with the flat to the camera)
function BladeModel.Build(spec, mode)
	local custom = CUSTOM[spec.form]
	if custom then
		-- no scabbard: holstered = the weapon itself hung at the hip, the empty scabbard = nothing
		local m = Instance.new("Model")
		m.Name = "Blade"
		if mode ~= "scabbard" then
			custom(m, spec)
		end
		if mode == "sheathed" then
			m.WorldPivot = CFrame.new((m:GetBoundingBox()).Position)
		elseif mode == "preview" then
			m.WorldPivot = (A(0, 0, math.rad(-45)) * A(0, math.rad(90), 0)):Inverse()
		else
			m.WorldPivot = CFrame.new() -- 0.1.92: never left unset (Roblox then pivots on the bounding-box centre = mid-haft)
		end
		return m
	end
	local base = FORMS[spec.form] or FORMS.Katana
	local f = table.clone(base)
	for k, v in pairs(SHAPES[spec.shape] or {}) do
		f[k] = base[k] * v
	end
	local m = Instance.new("Model")
	m.Name = "Blade"
	hilt(m, f, spec)
	if mode == "sheathed" or mode == "scabbard" then
		scabbard(m, f, spec)
	else
		blade(m, f, spec)
	end
	if mode == "sheathed" or mode == "scabbard" then
		-- same pivot for both, so the empty scabbard hangs exactly where the sheathed sword did
		local cf = m:GetBoundingBox()
		m.WorldPivot = CFrame.new(cf.Position)
		if mode == "scabbard" then
			for _, p in ipairs(m:GetChildren()) do
				if p.Name ~= "Scabbard" then
					p:Destroy()
				end
			end
		end
	elseif mode == "preview" then
		-- ViewportFrames look down +Z: turn the flat to the camera and stand the blade on a diagonal
		m.WorldPivot = (A(0, 0, math.rad(-45)) * A(0, math.rad(90), 0)):Inverse()
	else
		m.WorldPivot = CFrame.new()
	end
	return m
end

return BladeModel
