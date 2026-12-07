--!nocheck
-- Z-fight audit (0.1.204-remake): finds every pair of visible parts in the baked World whose faces lie in one plane,
-- point the same way and overlap (they flicker), grouped by island / model path / part names so each cluster can be
-- traced to the World/*.lua code that built it.
--
-- usage: lune run tools/zfight_audit.luau [build/GrandVoyage.rbxl] [report.txt] [near=0.1] [fight=0.02]
--                                         [area=0.05] [top=60] [detail=3] [fail=N]   (Lune eats --flags: use name=value;
--                                         negative numbers go after `--`)
--   detail=N : print the two parts of the first example for the N biggest groups
--   (also reads .rbxlx; with no World baked in, it builds one first like tools/bake.luau)
--   x=.. z=.. r=.. : only parts within r studs (flat) of x, z (debugging one spot)
--   fail=N : exit 1 when more than N flicker pairs are found (for CI-style checks)
--
-- Faces: Part blocks (6 faces), WedgePart (bottom, back, slope + both triangles), CornerWedgePart (bounding box).
-- Ball / Cylinder Parts and MeshParts / Unions are counted, not checked (no flat faces we can read).
-- Categories:
--   FLICKER   same-facing, gap < fight, different look (material or color differ): visible z-fighting
--   SAME-LOOK same-facing, gap < fight, same material + color: the depth test still picks a random part per pixel,
--             so material textures that do not line up shimmer too (listed apart; usually harmless)
--   UNDER     a FLICKER pair on a face that points down (only seen from below)
--   SLIVER    the overlap is under 0.1 stud wide (sliver=..): sub-pixel unless the camera is on top of it
--   HIDDEN    under 3% of the overlap can be seen (7 x 7 samples): a solid part sits flush on it, or (FLICKER / UNDER
--             candidates only) the overlap lies inside a third solid block, e.g. a wall top inside the roof-line trim
--   NEAR      same-facing, fight <= gap < near: fine up close, may shimmer far away (histogram only)
--   SOLID     opposite-facing faces in one plane (two parts touching): never drawn, counted and skipped
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local Enum = roblox.Enum

local args = {}
local opt = { near = 0.1, fight = 0.02, area = 0.05, top = 60, fail = -1 }
do
	local i = 1
	while i <= #process.args do
		local a = process.args[i]
		local name, val = a:match("^(%w+)=([%d%.%-]+)$")
		if name then
			opt[name] = tonumber(val)
			i += 1
		else
			table.insert(args, a)
			i += 1
		end
	end
end
local placePath = args[1] or "build/GrandVoyage.rbxl"
local reportPath = args[2]

local t0 = os.clock()
local place = roblox.deserializePlace(fs.readFile(placePath))
local ws = place:GetService("Workspace")
local world = ws:FindFirstChild("World")
if not world then
	-- an unbaked .rbxlx: bake it in memory the same way tools/bake.luau does (lookAt shim included)
	print("no World in the place: building it (tools/bake.luau path)")
	local tmp = placePath .. ".audit.rbxl"
	local res = process.spawn("lune", { "run", "tools/bake.luau", placePath, tmp }, { stdio = "inherit" })
	if not res.ok then
		error("bake failed")
	end
	place = roblox.deserializePlace(fs.readFile(tmp))
	fs.removeFile(tmp)
	ws = place:GetService("Workspace")
	world = ws:FindFirstChild("World")
end
print(string.format("loaded %s in %.1fs (World v%s)", placePath, os.clock() - t0, tostring(world:GetAttribute("WorldVersion"))))

-- ===== collect faces =====
local parts = {} -- index -> { inst, look }
local faces = {} -- list of { pi, nx, ny, nz, key, pts = { {x,y,z}... } }
local skipped = { round = 0, mesh = 0, hidden = 0, other = 0 }

local function q(x, s)
	return math.floor(x / s + 0.5)
end

local function addFace(pi, c, loc, nl)
	-- c = 12 CFrame components; loc = local corner list; nl = local normal
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = table.unpack(c)
	local nx = r00 * nl[1] + r01 * nl[2] + r02 * nl[3]
	local ny = r10 * nl[1] + r11 * nl[2] + r12 * nl[3]
	local nz = r20 * nl[1] + r21 * nl[2] + r22 * nl[3]
	local len = math.sqrt(nx * nx + ny * ny + nz * nz)
	nx, ny, nz = nx / len, ny / len, nz / len
	local pts = {}
	for _, p in ipairs(loc) do
		table.insert(pts, {
			x + r00 * p[1] + r01 * p[2] + r02 * p[3],
			y + r10 * p[1] + r11 * p[2] + r12 * p[3],
			z + r20 * p[1] + r21 * p[2] + r22 * p[3],
		})
	end
	table.insert(faces, { pi = pi, nx = nx, ny = ny, nz = nz, pts = pts })
end

local function boxFaces(pi, c, hx, hy, hz)
	addFace(pi, c, { { hx, -hy, -hz }, { hx, hy, -hz }, { hx, hy, hz }, { hx, -hy, hz } }, { 1, 0, 0 })
	addFace(pi, c, { { -hx, -hy, -hz }, { -hx, -hy, hz }, { -hx, hy, hz }, { -hx, hy, -hz } }, { -1, 0, 0 })
	addFace(pi, c, { { -hx, hy, -hz }, { -hx, hy, hz }, { hx, hy, hz }, { hx, hy, -hz } }, { 0, 1, 0 })
	addFace(pi, c, { { -hx, -hy, -hz }, { hx, -hy, -hz }, { hx, -hy, hz }, { -hx, -hy, hz } }, { 0, -1, 0 })
	addFace(pi, c, { { -hx, -hy, hz }, { hx, -hy, hz }, { hx, hy, hz }, { -hx, hy, hz } }, { 0, 0, 1 })
	addFace(pi, c, { { -hx, -hy, -hz }, { -hx, hy, -hz }, { hx, hy, -hz }, { hx, -hy, -hz } }, { 0, 0, -1 })
end

local function wedgeFaces(pi, c, hx, hy, hz)
	-- bottom -Y, tall back face +Z, slope from (y=+h, z=+d) down to (y=-h, z=-d), triangles at +-X
	addFace(pi, c, { { -hx, -hy, -hz }, { hx, -hy, -hz }, { hx, -hy, hz }, { -hx, -hy, hz } }, { 0, -1, 0 })
	addFace(pi, c, { { -hx, -hy, hz }, { hx, -hy, hz }, { hx, hy, hz }, { -hx, hy, hz } }, { 0, 0, 1 })
	addFace(pi, c, { { -hx, -hy, -hz }, { -hx, hy, hz }, { hx, hy, hz }, { hx, -hy, -hz } }, { 0, 2 * hz, -2 * hy })
	addFace(pi, c, { { hx, -hy, -hz }, { hx, -hy, hz }, { hx, hy, hz } }, { 1, 0, 0 })
	addFace(pi, c, { { -hx, -hy, -hz }, { -hx, hy, hz }, { -hx, -hy, hz } }, { -1, 0, 0 })
end

local roots = { world }
local hm = ws:FindFirstChild("Handmade")
if hm then
	table.insert(roots, hm)
end
local nParts = 0
for _, root in ipairs(roots) do
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and (not opt.r or (function()
			local p = d.CFrame.Position
			return (p.X - opt.x) ^ 2 + (p.Z - opt.z) ^ 2 < opt.r ^ 2
		end)()) then
			nParts += 1
			local cls = d.ClassName
			if d.Transparency >= 1 then
				skipped.hidden += 1
			elseif cls == "MeshPart" or cls == "UnionOperation" or cls == "PartOperation" or cls == "IntersectOperation" or cls == "NegateOperation" then
				skipped.mesh += 1
			else
				local shape = (cls == "Part" or cls == "SpawnLocation" or cls == "Seat") and d.Shape or nil
				if shape and shape ~= Enum.PartType.Block and tostring(shape) ~= "Enum.PartType.Block" then
					skipped.round += 1
				else
					local c = { d.CFrame:GetComponents() }
					local s = d.Size
					local col = d.Color
					local pi = #parts + 1
					parts[pi] = {
						inst = d,
						look = string.format("%s%d,%d,%d", d.Material.Name, math.floor(col.R * 255 + 0.5), math.floor(col.G * 255 + 0.5), math.floor(col.B * 255 + 0.5)),
						opaque = d.Transparency < 0.05,
					}
					if cls == "WedgePart" then
						wedgeFaces(pi, c, s.X / 2, s.Y / 2, s.Z / 2)
					else
						-- Part / TrussPart / Seat / SpawnLocation / CornerWedgePart (box: conservative)
						if parts[pi].opaque and cls ~= "CornerWedgePart" then
							parts[pi].box = { c = c, hx = s.X / 2, hy = s.Y / 2, hz = s.Z / 2 }
						end
						boxFaces(pi, c, s.X / 2, s.Y / 2, s.Z / 2)
						if cls == "CornerWedgePart" then
							skipped.other += 1
						end
					end
				end
			end
		end
	end
end
print(string.format("parts %d (checked %d, hidden %d, round %d, mesh/union %d), faces %d  [%.1fs]", nParts, #parts, skipped.hidden, skipped.round, skipped.mesh, #faces, os.clock() - t0))

-- ===== bucket by direction (canonical axis: a direction and its opposite share one plane basis) =====
local buckets = {} -- key -> { nx, ny, nz, list }
for _, f in ipairs(faces) do
	local kx, ky, kz = q(f.nx, 0.01), q(f.ny, 0.01), q(f.nz, 0.01)
	local sign = 1
	if kx < 0 or (kx == 0 and (ky < 0 or (ky == 0 and kz < 0))) then
		sign = -1
		kx, ky, kz = 0 - kx + 0, 0 - ky + 0, 0 - kz + 0 -- (+ 0: no "-0" in the key)
	end
	local key = kx .. "," .. ky .. "," .. kz
	local b = buckets[key]
	if not b then
		-- the exact normal of the first face (islands are turned by any angle: a rounded normal put faces of one plane
		-- up to 0.1 stud apart in d)
		local nx, ny, nz = f.nx * sign, f.ny * sign, f.nz * sign
		local l = math.sqrt(nx * nx + ny * ny + nz * nz)
		nx, ny, nz = nx / l, ny / l, nz / l
		-- plane basis: u = n x up (or n x X for near-vertical normals), v = n x u
		local ux, uy, uz
		if math.abs(ny) < 0.9 then
			ux, uy, uz = -nz, 0, nx -- n x (0,1,0) = (ny*0 - nz*1, nz*0 - nx*0, nx*1 - ny*0)
		else
			ux, uy, uz = 0, nz, -ny -- n x (1,0,0)
		end
		local ul = math.sqrt(ux * ux + uy * uy + uz * uz)
		ux, uy, uz = ux / ul, uy / ul, uz / ul
		local vx, vy, vz = ny * uz - nz * uy, nz * ux - nx * uz, nx * uy - ny * ux
		b = { nx = nx, ny = ny, nz = nz, u = { ux, uy, uz }, v = { vx, vy, vz }, list = {} }
		buckets[key] = b
	end
	f.sign = sign
	f.b = b
	-- signed plane distance along the canonical normal (same plane = same d for both directions)
	-- centroid: exact plane distances between two faces use it with a face's own normal (the bucket normal is rounded)
	local cx, cy, cz = 0, 0, 0
	for _, pt in ipairs(f.pts) do
		cx, cy, cz = cx + pt[1], cy + pt[2], cz + pt[3]
	end
	cx, cy, cz = cx / #f.pts, cy / #f.pts, cz / #f.pts
	f.cx, f.cy, f.cz = cx, cy, cz
	f.d = cx * b.nx + cy * b.ny + cz * b.nz
	local poly = {}
	local u0, u1, v0, v1 = math.huge, -math.huge, math.huge, -math.huge
	for _, pt in ipairs(f.pts) do
		local u = pt[1] * b.u[1] + pt[2] * b.u[2] + pt[3] * b.u[3]
		local v = pt[1] * b.v[1] + pt[2] * b.v[2] + pt[3] * b.v[3]
		table.insert(poly, { u, v })
		u0, u1, v0, v1 = math.min(u0, u), math.max(u1, u), math.min(v0, v), math.max(v1, v)
	end
	f.poly, f.u0, f.u1, f.v0, f.v1 = poly, u0, u1, v0, v1
	f.pts = nil
	table.insert(b.list, f)
end

-- ===== convex polygon overlap (Sutherland-Hodgman) =====
local function signedArea(poly)
	local a = 0
	for i = 1, #poly do
		local p, r = poly[i], poly[i % #poly + 1]
		a += p[1] * r[2] - r[1] * p[2]
	end
	return a / 2
end
local function clipArea(subject, clip)
	local ccw = signedArea(clip) > 0
	local out = subject
	for i = 1, #clip do
		if #out == 0 then
			return 0
		end
		local a, b = clip[i], clip[i % #clip + 1]
		local ex, ey = b[1] - a[1], b[2] - a[2]
		local function inside(p)
			local cr = ex * (p[2] - a[2]) - ey * (p[1] - a[1])
			if ccw then
				return cr >= -1e-9
			end
			return cr <= 1e-9
		end
		local function cross(p, r)
			-- intersection of segment p-r with the infinite edge line a-b
			local d1 = ex * (p[2] - a[2]) - ey * (p[1] - a[1])
			local d2 = ex * (r[2] - a[2]) - ey * (r[1] - a[1])
			local t = d1 / (d1 - d2)
			return { p[1] + (r[1] - p[1]) * t, p[2] + (r[2] - p[2]) * t }
		end
		local inp = out
		out = {}
		for j = 1, #inp do
			local cur, prev = inp[j], inp[(j - 2) % #inp + 1]
			local ci, pin = inside(cur), inside(prev)
			if ci then
				if not pin then
					table.insert(out, cross(prev, cur))
				end
				table.insert(out, cur)
			elseif pin then
				table.insert(out, cross(prev, cur))
			end
		end
	end
	if #out < 3 then
		return 0, 0, out
	end
	local a = math.abs(signedArea(out))
	-- thinnest width of the overlap: its area over its longest edge-to-edge reach
	local reach = 0
	for i = 1, #out do
		for j = i + 1, #out do
			reach = math.max(reach, math.sqrt((out[i][1] - out[j][1]) ^ 2 + (out[i][2] - out[j][2]) ^ 2))
		end
	end
	return a, reach > 0 and a / reach or 0, out
end

-- ===== pair search =====
local CELL = 8
local BIGCELLS = 400
local pairsFound = {} -- { a, b, gap, area, cat }
local nearHist = {} -- gap bin -> count
local solid = 0
local nTests = 0

local function consider(A, B)
	if A.pi == B.pi then
		return
	end
	if math.abs(A.d - B.d) >= opt.near + 0.05 then
		return
	end
	if math.min(A.u1, B.u1) - math.max(A.u0, B.u0) <= 0.01 or math.min(A.v1, B.v1) - math.max(A.v0, B.v0) <= 0.01 then
		return
	end
	-- same plane needs the real normals parallel too (the bucket is 0.01 wide)
	local dot = A.nx * B.nx + A.ny * B.ny + A.nz * B.nz
	if math.abs(dot) < 0.9995 then
		return
	end
	nTests += 1
	local area, thin, poly = clipArea(A.poly, B.poly)
	if area <= 0 then
		return
	end
	-- gap measured where they overlap: the point of A's plane under the overlap's centre, its distance to B's plane
	local cu, cv = 0, 0
	for _, p in ipairs(poly) do
		cu, cv = cu + p[1], cv + p[2]
	end
	cu, cv = cu / #poly, cv / #poly
	local bk = A.b
	local wx = cu * bk.u[1] + cv * bk.v[1]
	local wy = cu * bk.u[2] + cv * bk.v[2]
	local wz = cu * bk.u[3] + cv * bk.v[3]
	local nn = A.nx * bk.nx + A.ny * bk.ny + A.nz * bk.nz
	local t = ((A.cx - wx) * A.nx + (A.cy - wy) * A.ny + (A.cz - wz) * A.nz) / nn
	wx, wy, wz = wx + t * bk.nx, wy + t * bk.ny, wz + t * bk.nz
	local gap = math.abs((wx - B.cx) * B.nx + (wy - B.cy) * B.ny + (wz - B.cz) * B.nz)
	if gap >= opt.near then
		return
	end
	if dot < 0 then
		-- a solid part sitting flush on a face covers it there (both faces of the contact are never drawn)
		if gap < 0.03 and area > 0 then
			if parts[B.pi].opaque then
				A.contacts = A.contacts or {}
				table.insert(A.contacts, poly)
			end
			if parts[A.pi].opaque then
				B.contacts = B.contacts or {}
				table.insert(B.contacts, poly)
			end
			if gap < opt.fight and area > opt.area then
				solid += 1
			end
		end
		return
	end
	if area <= opt.area then
		return
	end
	if gap >= opt.fight then
		local bin = math.floor(gap / 0.01) * 0.01
		nearHist[bin] = (nearHist[bin] or 0) + 1
		return
	end
	table.insert(pairsFound, { a = A, b = B, gap = gap, area = area, thin = thin, poly = poly })
end
-- point inside a convex polygon (either winding)
local function inside(poly, x, y)
	local s = 0
	for i = 1, #poly do
		local a, b = poly[i], poly[i % #poly + 1]
		local cr = (b[1] - a[1]) * (y - a[2]) - (b[2] - a[2]) * (x - a[1])
		if cr > 1e-9 then
			if s < 0 then
				return false
			end
			s = 1
		elseif cr < -1e-9 then
			if s > 0 then
				return false
			end
			s = -1
		end
	end
	return true
end
-- solid boxes on a coarse grid: a point of the overlap that lies inside a third solid block is never seen (a house's
-- wall top and its corner posts both end inside the roof-line trim band)
local ECELL, BCELL = 16, 512
local egrid, ebig = nil, {}
local function buildEnclosers()
	egrid = {}
	for pi, pt in ipairs(parts) do
		local bx = pt.box
		if bx then
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = table.unpack(bx.c)
			local ex = math.abs(r00) * bx.hx + math.abs(r01) * bx.hy + math.abs(r02) * bx.hz
			local ey = math.abs(r10) * bx.hx + math.abs(r11) * bx.hy + math.abs(r12) * bx.hz
			local ez = math.abs(r20) * bx.hx + math.abs(r21) * bx.hy + math.abs(r22) * bx.hz
			local i0, i1 = math.floor((x - ex) / ECELL), math.floor((x + ex) / ECELL)
			local j0, j1 = math.floor((y - ey) / ECELL), math.floor((y + ey) / ECELL)
			local k0, k1 = math.floor((z - ez) / ECELL), math.floor((z + ez) / ECELL)
			if (i1 - i0 + 1) * (j1 - j0 + 1) * (k1 - k0 + 1) > 512 then
				for i = math.floor((x - ex) / BCELL), math.floor((x + ex) / BCELL) do
					for j = math.floor((y - ey) / BCELL), math.floor((y + ey) / BCELL) do
						for k = math.floor((z - ez) / BCELL), math.floor((z + ez) / BCELL) do
							local key = i .. "," .. j .. "," .. k
							ebig[key] = ebig[key] or {}
							table.insert(ebig[key], pi)
						end
					end
				end
			else
				for i = i0, i1 do
					for j = j0, j1 do
						for k = k0, k1 do
							local key = i .. "," .. j .. "," .. k
							local cell = egrid[key]
							if not cell then
								cell = {}
								egrid[key] = cell
							end
							table.insert(cell, pi)
						end
					end
				end
			end
		end
	end
end
local function insideBox(pi, px, py, pz)
	local bx = parts[pi].box
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = table.unpack(bx.c)
	local dx, dy, dz = px - x, py - y, pz - z
	local m = 0.01
	return math.abs(dx * r00 + dy * r10 + dz * r20) < bx.hx - m and math.abs(dx * r01 + dy * r11 + dz * r21) < bx.hy - m
		and math.abs(dx * r02 + dy * r12 + dz * r22) < bx.hz - m
end
local function encased(px, py, pz, skipA, skipB)
	if not egrid then
		buildEnclosers()
	end
	local function check(pi)
		return pi ~= skipA and pi ~= skipB and insideBox(pi, px, py, pz)
	end
	for _, pi in ipairs(ebig[math.floor(px / BCELL) .. "," .. math.floor(py / BCELL) .. "," .. math.floor(pz / BCELL)] or {}) do
		if check(pi) then
			return true
		end
	end
	local cell = egrid[math.floor(px / ECELL) .. "," .. math.floor(py / ECELL) .. "," .. math.floor(pz / ECELL)]
	if cell then
		for _, pi in ipairs(cell) do
			if check(pi) then
				return true
			end
		end
	end
	return false
end
-- share of the overlap that no solid part covers: one sitting flush on either face, or a third block the overlap
-- lies inside (7 x 7 samples)
local function visibleShare(pr, deep)
	local cs = {}
	for _, f in ipairs({ pr.a, pr.b }) do
		for _, c in ipairs(f.contacts or {}) do
			table.insert(cs, c)
		end
	end
	local A = pr.a
	local bk = A.b
	local nn = A.nx * bk.nx + A.ny * bk.ny + A.nz * bk.nz
	local u0, u1, v0, v1 = math.huge, -math.huge, math.huge, -math.huge
	for _, p in ipairs(pr.poly) do
		u0, u1, v0, v1 = math.min(u0, p[1]), math.max(u1, p[1]), math.min(v0, p[2]), math.max(v1, p[2])
	end
	local n, seen = 0, 0
	for i = 0, 6 do
		for j = 0, 6 do
			local x, y = u0 + (u1 - u0) * (i + 0.5) / 7, v0 + (v1 - v0) * (j + 0.5) / 7
			if inside(pr.poly, x, y) then
				n += 1
				local covered = false
				for _, c in ipairs(cs) do
					if inside(c, x, y) then
						covered = true
						break
					end
				end
				if not covered and deep then
					-- the sample on A's own plane (the bucket normal is rounded)
					local wx = x * bk.u[1] + y * bk.v[1]
					local wy = x * bk.u[2] + y * bk.v[2]
					local wz = x * bk.u[3] + y * bk.v[3]
					local t = ((A.cx - wx) * A.nx + (A.cy - wy) * A.ny + (A.cz - wz) * A.nz) / nn
					covered = encased(wx + t * bk.nx, wy + t * bk.ny, wz + t * bk.nz, A.pi, pr.b.pi)
				end
				if not covered then
					seen += 1
				end
			end
		end
	end
	return n > 0 and seen / n or 0
end
-- categories once every contact is known
local function classify(pr)
	local A, B = pr.a, pr.b
	pr.vis = visibleShare(pr)
	if pr.vis < 0.03 then
		return "HIDDEN"
	elseif pr.thin < (opt.sliver or 0.1) then
		return "SLIVER"
	elseif parts[A.pi].look == parts[B.pi].look then
		return "SAME-LOOK"
	end
	-- (slow) the real candidates also look for a third solid block around the overlap
	pr.vis = visibleShare(pr, true)
	if pr.vis < 0.03 then
		return "HIDDEN"
	elseif A.ny < -0.5 then
		return "UNDER"
	end
	return "FLICKER"
end

for _, b in pairs(buckets) do
	local list = b.list
	table.sort(list, function(x, y)
		return x.d < y.d
	end)
	local i = 1
	while i <= #list do
		-- a run of faces whose planes lie within --near of the previous one
		local j = i
		while j < #list and list[j + 1].d - list[j].d < opt.near + 0.05 do
			j += 1
		end
		local n = j - i + 1
		if n > 1 then
			if n <= 24 then
				for a = i, j - 1 do
					for c = a + 1, j do
						consider(list[a], list[c])
					end
				end
			else
				local grid, big, seen = {}, {}, {}
				for a = i, j do
					local A = list[a]
					local c0u, c1u, c0v, c1v = math.floor(A.u0 / CELL), math.floor(A.u1 / CELL), math.floor(A.v0 / CELL), math.floor(A.v1 / CELL)
					local wide = (c1u - c0u + 1) * (c1v - c0v + 1) > BIGCELLS
					local mark = {}
					for _, B in ipairs(big) do
						mark[B] = true
						consider(A, B)
					end
					if wide then
						for k = i, a - 1 do
							local B = list[k]
							if not mark[B] then
								mark[B] = true
								consider(A, B)
							end
						end
						table.insert(big, A)
					else
						for cu = c0u, c1u do
							for cv = c0v, c1v do
								local key = cu * 1000003 + cv
								local cell = grid[key]
								if cell then
									for _, B in ipairs(cell) do
										if not mark[B] then
											mark[B] = true
											consider(A, B)
										end
									end
								else
									cell = {}
									grid[key] = cell
								end
								table.insert(cell, A)
							end
						end
					end
				end
				local _ = seen
			end
		end
		i = j + 1
	end
end
print(string.format("pair tests %d  [%.1fs]", nTests, os.clock() - t0))
for _, pr in ipairs(pairsFound) do
	pr.cat = classify(pr)
end

-- ===== report =====
local lines = {}
local function out(s)
	print(s)
	table.insert(lines, s)
end

local infoCache = {}
local function info(pi)
	local c = infoCache[pi]
	if c then
		return c
	end
	local inst = parts[pi].inst
	local chain = {}
	local p = inst.Parent
	while p and p ~= world and p.Parent ~= nil and p.ClassName ~= "Workspace" do
		table.insert(chain, 1, p.Name)
		p = p.Parent
	end
	local island = chain[1] or "?"
	if p ~= world then
		island = "Handmade/" .. island
	end
	-- model path below the island, up to 3 levels (numbers stripped so House1/House2 group together)
	local sub = {}
	for k = 2, math.min(#chain, 4) do
		table.insert(sub, (chain[k]:gsub("%d+$", "#")))
	end
	c = { island = island, path = table.concat(sub, "/"), name = (inst.Name:gsub("%d+$", "#")), inst = inst }
	infoCache[pi] = c
	return c
end

local counts = { FLICKER = 0, ["SAME-LOOK"] = 0, UNDER = 0, SLIVER = 0, HIDDEN = 0 }
for _, pr in ipairs(pairsFound) do
	counts[pr.cat] += 1
end
out(string.format("== z-fight audit: %s (World v%s) ==", placePath, tostring(world:GetAttribute("WorldVersion"))))
out(string.format("FLICKER %d   UNDER %d   SLIVER %d   SAME-LOOK %d   HIDDEN %d   SOLID(skipped) %d   (gap < %.3f, area > %.2f, sliver < %.2f wide)", counts.FLICKER, counts.UNDER, counts.SLIVER, counts["SAME-LOOK"], counts.HIDDEN, solid, opt.fight, opt.area, opt.sliver or 0.1))
local hist = {}
for bin, n in pairs(nearHist) do
	table.insert(hist, { bin, n })
end
table.sort(hist, function(x, y)
	return x[1] < y[1]
end)
local hs = {}
for _, h in ipairs(hist) do
	table.insert(hs, string.format("%.2f:%d", h[1], h[2]))
end
out("NEAR gaps (bin:count): " .. table.concat(hs, " "))

local function groupBy(cat, keyFn, title)
	local g, order = {}, {}
	for _, pr in ipairs(pairsFound) do
		if pr.cat == cat then
			local k = keyFn(pr)
			local e = g[k]
			if not e then
				e = { key = k, n = 0, area = 0, ex = pr }
				g[k] = e
				table.insert(order, e)
			end
			e.n += 1
			e.area += pr.area
		end
	end
	table.sort(order, function(x, y)
		return x.n > y.n
	end)
	out("")
	out(string.format("-- %s by %s (%d groups) --", cat, title, #order))
	for k = 1, math.min(#order, opt.top) do
		local e = order[k]
		local pos = parts[e.ex.a.pi].inst.CFrame.Position
		out(string.format("%5d  %7.1f sq  %s   e.g. at (%.0f, %.0f, %.0f) gap %.3f", e.n, e.area, e.key, pos.X, pos.Y, pos.Z, e.ex.gap))
		if (opt.detail or 0) > 0 and k <= opt.detail then
			for _, f in ipairs({ e.ex.a, e.ex.b }) do
				local inst = parts[f.pi].inst
				local s = inst.Size
				local p = inst.CFrame.Position
				out(string.format("         %s [%s %s] size (%.2f, %.2f, %.2f) at (%.2f, %.2f, %.2f) n (%.2f, %.2f, %.2f) d %.3f (overlap %.0f%% in view)", inst:GetFullName(), inst.ClassName, parts[f.pi].look, s.X, s.Y, s.Z, p.X, p.Y, p.Z, f.nx, f.ny, f.nz, f.d, 100 * (e.ex.vis or 1)))
			end
		end
	end
end
local function pairKey(pr)
	local A, B = info(pr.a.pi), info(pr.b.pi)
	local sa = (A.path ~= "" and A.path .. "/" or "") .. A.name
	local sb = (B.path ~= "" and B.path .. "/" or "") .. B.name
	if sa > sb then
		sa, sb = sb, sa
	end
	return A.island .. ": " .. sa .. "  |  " .. sb
end
for _, cat in ipairs({ "FLICKER", "UNDER", "SLIVER", "SAME-LOOK" }) do
	if counts[cat] > 0 then
		groupBy(cat, function(pr)
			return info(pr.a.pi).island
		end, "island")
		groupBy(cat, pairKey, "island + part pair")
	end
end
if reportPath then
	fs.writeFile(reportPath, table.concat(lines, "\n") .. "\n")
	print("report written to " .. reportPath)
end
print(string.format("done in %.1fs", os.clock() - t0))
if opt.fail >= 0 and counts.FLICKER > opt.fail then
	process.exit(1)
end
