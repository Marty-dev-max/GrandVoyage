-- DeFlicker (v0.25.112, owner: "fix every flicker in the game"): runs once over a freshly built World, after Voxelize.
-- Two blocks whose faces lie in the same plane, point the same way and overlap z-fight (paths on the ground, beams on
-- walls, dock planks, awning stripes, NPC outfit pieces). For every such stack the bigger face stays and each smaller
-- one is lifted off it along the face normal by STEP per level (a piece over two others goes two steps out): the
-- lifted face moves out and the part grows (0.1.204). Bottom faces count too. Deterministic, no rng, so the Lune bake and runtime builds match.
local D = {}

local STEP0 = 0.04 -- studs per level; enough for the depth buffer at ~150 studs, too small to see as a lip
local MAX_LIFT0 = 0.32 -- deep stacks (plaza paths over paths over grass) need room
local GAP0 = 0.12 -- v0.25.115: faces closer than this along the normal belong to one stack (lifts can reach them)
local CELL, BIG = 64, 64 -- plane grid cell (studs); a face covering more cells than BIG is checked against all
-- (16-stud cells meant 2M cell entries and a 21 s pass; 64 brings it to a fraction)

local function q(x, s)
	-- + 0 turns a -0 into 0: "-0" and "0" in a key would split one direction into two buckets (the audit tool lost
	-- every opposite contact to that before 0.1.204)
	return math.floor(x / s + 0.5) + 0
end

-- v0.25.112: the first (slow) pass hit the server script timeout and aborted Init. It runs in ~1 s now; this yield is
-- only a safety net (each task.wait during server start can take seconds, so it must not fire normally)
local lastYield = 0
local function breathe()
	if os.clock() - lastYield > 2 then
		-- 0.1.204: the Lune bake has no `task`; a pass over 2 s used to throw there and the bake shipped NO DeFlicker at all
		if task then
			task.wait()
		end
		lastYield = os.clock()
	end
end

-- two face rectangles in one plane overlap by more than 0.02 on every separating axis (their own edge directions)
local function sat(A, B)
	local dc = B.c - A.c
	for _, w in ipairs({ A.w1, A.w2, B.w1, B.w2 }) do
		local r = math.abs(A.e1:Dot(w)) + math.abs(A.e2:Dot(w)) + math.abs(B.e1:Dot(w)) + math.abs(B.e2:Dot(w))
		if r - math.abs(dc:Dot(w)) <= 0.02 then
			return false
		end
	end
	return true
end

-- the part of face A that an opposite-facing face C in the same plane covers, as { x0, x1, y0, y1 } in A's own frame
-- (rectangles turned alike; a turned one covers nothing)
local CC = 32 -- contact grid cell (studs)
local function coverRect(A, C)
	if A.l1 <= 0 or A.l2 <= 0 or (math.abs(A.w1:Dot(C.w1)) < 0.999 and math.abs(A.w1:Dot(C.w2)) < 0.999) then
		return nil
	end
	local t = C.c - A.c
	local tx, ty = t:Dot(A.w1), t:Dot(A.w2)
	local rx = math.abs(C.e1:Dot(A.w1)) + math.abs(C.e2:Dot(A.w1))
	local ry = math.abs(C.e1:Dot(A.w2)) + math.abs(C.e2:Dot(A.w2))
	local x0, x1 = math.max(-A.l1, tx - rx), math.min(A.l1, tx + rx)
	local y0, y1 = math.max(-A.l2, ty - ry), math.min(A.l2, ty + ry)
	if x1 <= x0 or y1 <= y0 then
		return nil
	end
	return { x0, x1, y0, y1 }
end

-- area of the union of rectangles (slabs between their x edges, merged y spans): neighbours that overlap each other
-- must not count twice (a summed cover called half-covered river banks hidden)
local function unionArea(rects)
	if #rects == 1 then
		local r = rects[1]
		return (r[2] - r[1]) * (r[4] - r[3])
	end
	local xs = {}
	for _, r in ipairs(rects) do
		table.insert(xs, r[1])
		table.insert(xs, r[2])
	end
	table.sort(xs)
	local total = 0
	for i = 1, #xs - 1 do
		local w = xs[i + 1] - xs[i]
		if w > 1e-6 then
			local xm = (xs[i] + xs[i + 1]) / 2
			local spans = {}
			for _, r in ipairs(rects) do
				if r[1] <= xm and r[2] >= xm then
					table.insert(spans, r)
				end
			end
			table.sort(spans, function(a, b)
				return a[3] < b[3]
			end)
			local len, s0, s1 = 0, nil, nil
			for _, r in ipairs(spans) do
				if s1 and r[3] <= s1 then
					s1 = math.max(s1, r[4])
				else
					if s1 then
						len += s1 - s0
					end
					s0, s1 = r[3], r[4]
				end
			end
			if s1 then
				len += s1 - s0
			end
			total += w * len
		end
	end
	return total
end

-- opts (0.1.204): { step, maxLift, gap } for far scenery (the Crimson Wall is only ever seen from hundreds of studs)
function D.Run(root, opts)
	opts = opts or {}
	local STEP, MAX_LIFT, GAP = opts.step or STEP0, opts.maxLift or MAX_LIFT0, opts.gap or GAP0
	local t0 = os.clock()
	local buckets = {}
	local contact = {}
	lastYield = os.clock()
	for _, p in ipairs(root:GetDescendants()) do
		breathe()
		if p.ClassName == "Part" and (p.Shape == nil or p.Shape == Enum.PartType.Block) and p.Transparency < 0.9 and p.Name ~= "Water" then -- (the Lune bake leaves Shape unset = block)
			local cf, sz, name = p.CFrame, p.Size / 2, p.Name -- (Instance reads are slow: cache once per part)
			local opaque = p.Transparency < 0.05 -- only a solid part hides what it sits on (not river glass)
			local mat = p.Material
			local grass = mat == Enum.Material.Grass
			-- same material + color looks identical where it overlaps (materials map in world space): no fight to fix,
			-- and lifting one such piece (a voxelized disc's crossed halves) pushed it into the paving above
			local col = p.Color
			local look = string.format("%s%d,%d,%d", mat.Name, math.floor(col.R * 255 + 0.5), math.floor(col.G * 255 + 0.5), math.floor(col.B * 255 + 0.5))
			local axes = {
				{ cf.RightVector, sz.X, cf.UpVector * sz.Y, cf.LookVector * sz.Z },
				{ cf.UpVector, sz.Y, cf.RightVector * sz.X, cf.LookVector * sz.Z },
				{ cf.LookVector, sz.Z, cf.RightVector * sz.X, cf.UpVector * sz.Y },
			}
			for ai, a in ipairs(axes) do
				for _, sgn in ipairs({ 1, -1 }) do
					local n = a[1] * sgn
					do -- 0.1.204: bottom faces too (eaves, stilt decks, boardwalks are seen from below / from the water)
						local center = cf.Position + n * a[2]
						-- v0.25.115: bucket by direction only; the planes are split into stacks below (a fixed 0.02 grid
						-- put faces 0.01 apart in different buckets: grass ate the Daybreak plaza paving)
						local key = q(n.X, 0.01) .. "," .. q(n.Y, 0.01) .. "," .. q(n.Z, 0.01)
						local u = math.abs(n.Y) < 0.9 and n:Cross(Vector3.new(0, 1, 0)).Unit or n:Cross(Vector3.new(1, 0, 0)).Unit
						local v = n:Cross(u)
						local cu, cv = center:Dot(u), center:Dot(v)
						local hu = math.abs(a[3]:Dot(u)) + math.abs(a[4]:Dot(u))
						local hv = math.abs(a[3]:Dot(v)) + math.abs(a[4]:Dot(v))
						local b = buckets[key]
						if not b then
							b = {}
							buckets[key] = b
						end
						-- c / e1 / e2 (0.1.204): the face's real rectangle for the exact overlap test (`sat`); u/v boxes are
						-- only the broad phase (on a turned island the boxes of two side-by-side columns overlap)
						local l1, l2 = a[3].Magnitude, a[4].Magnitude
						local d = n:Dot(center)
						local F = { p = p, name = name, n = n, axis = ai, sgn = sgn, vec = a[1], d = d, grass = grass, look = look, u0 = cu - hu, u1 = cu + hu, v0 = cv - hv, v1 = cv + hv, area = l1 * l2,
							c = center, e1 = a[3], e2 = a[4], l1 = l1, l2 = l2, w1 = l1 > 0 and a[3] / l1 or a[3], w2 = l2 > 0 and a[4] / l2 or a[4], okey = q(-n.X, 0.01) .. "," .. q(-n.Y, 0.01) .. "," .. q(-n.Z, 0.01), opaque = opaque }
						table.insert(b, F)
						-- contact index: faces by direction + plane, on a CC grid (finds the part sitting flush on a face)
						local ck = key .. "|" .. q(d, 0.04)
						local idx = contact[ck]
						if not idx then
							idx = { cells = {}, big = {} }
							contact[ck] = idx
						end
						local c0u, c1u, c0v, c1v = math.floor(F.u0 / CC), math.floor(F.u1 / CC), math.floor(F.v0 / CC), math.floor(F.v1 / CC)
						if (c1u - c0u + 1) * (c1v - c0v + 1) > 64 then
							table.insert(idx.big, F)
						else
							for iu = c0u, c1u do
								for iv = c0v, c1v do
									local k = iu * 65536 + iv
									local cell = idx.cells[k]
									if not cell then
										cell = {}
										idx.cells[k] = cell
									end
									table.insert(cell, F)
								end
							end
						end
					end
				end
			end
		end
	end
	-- 0.1.204: a face that another part sits flush on (opposite face in the same plane covering it) is never seen, so it
	-- is left out. Lifting it grew its part into the one on top, and their side faces then fought along a strip as wide
	-- as the lift (Crimson Wall drums on drums, turf on stone).
	local nHidden = 0
	for _, all in pairs(buckets) do
		breathe()
		for i, A in ipairs(all) do
			if i % 256 == 0 then
				breathe()
			end
			local rects = {}
			local dq0 = q(-A.d, 0.04)
			for dq = dq0 - 1, dq0 + 1 do
				local idx = contact[A.okey .. "|" .. dq]
				if idx then
					local function try(C)
						if C.mark2 ~= A then
							C.mark2 = A
							if C.opaque and C.p ~= A.p and math.abs(C.d + A.d) < 0.03 then
								local r = coverRect(A, C)
								if r then
									table.insert(rects, r)
								end
							end
						end
					end
					for _, C in ipairs(idx.big) do
						try(C)
					end
					-- the opposite direction's plane basis has u flipped (u = n x up), v the same
					for iu = math.floor(-A.u1 / CC), math.floor(-A.u0 / CC) do
						for iv = math.floor(A.v0 / CC), math.floor(A.v1 / CC) do
							local cell = idx.cells[iu * 65536 + iv]
							if cell then
								for _, C in ipairs(cell) do
									try(C)
								end
							end
						end
					end
				end
			end
			-- (area = l1 * l2 of the half sizes) fully covered only: at 97% a house top under its roof was dropped while its
			-- uncovered corners still fought with the corner posts (84 pairs on Marmalade)
			if A.area > 0 and #rects > 0 and unionArea(rects) >= A.area * 4 * 0.999 then
				A.hidden = true
				nHidden += 1
			end
		end
	end
	contact = nil
	local tBuild = os.clock() - t0
	local moves, moved = {}, 0
	local stacks = {}
	for key, all0 in pairs(buckets) do
		breathe()
		local all = {}
		for _, F in ipairs(all0) do
			if not F.hidden then
				table.insert(all, F)
			end
		end
		buckets[key] = nil
		table.sort(all, function(x, y)
			if x.d ~= y.d then
				return x.d < y.d
			end
			return x.name < y.name
		end)
		local cur = { all[1] }
		for i = 2, #all do
			if all[i].d - all[i - 1].d > GAP then
				table.insert(stacks, cur)
				cur = {}
			end
			table.insert(cur, all[i])
		end
		table.insert(stacks, cur)
	end
	for _, b in ipairs(stacks) do
		breathe()
		if #b > 1 then
			-- ground (grass) first, then the biggest face: it stays, the pieces on it are lifted above what they cover
			table.sort(b, function(x, y)
				if x.grass ~= y.grass then
					return x.grass
				end
				if x.area ~= y.area then
					return x.area > y.area
				end
				return x.name < y.name
			end)
			-- earlier (bigger) faces are found through a CELL grid on the plane; faces wider than BIG cells go in a list
			local grid, big = {}, {}
			for i = 1, #b do
				if i % 64 == 0 then
					breathe()
				end
				local A = b[i]
				local c0u, c1u, c0v, c1v = math.floor(A.u0 / CELL), math.floor(A.u1 / CELL), math.floor(A.v0 / CELL), math.floor(A.v1 / CELL)
				local hits = {}
				local function test(B)
					if B.mark ~= A and B.p ~= A.p and B.look ~= A.look and math.min(A.u1, B.u1) - math.max(A.u0, B.u0) > 0.02 and math.min(A.v1, B.v1) - math.max(A.v0, B.v0) > 0.02 and sat(A, B) then
						table.insert(hits, B.final)
					end
					B.mark = A
				end
				for _, B in ipairs(big) do
					test(B)
				end
				local wide = (c1u - c0u + 1) * (c1v - c0v + 1) > BIG
				if not wide then
					for cu = c0u, c1u do
						for cv = c0v, c1v do
							for _, B in ipairs(grid[cu * 65536 + cv] or {}) do
								test(B)
							end
						end
					end
				else
					-- a wide face can't use the grid: test every earlier one
					for j = 1, i - 1 do
						test(b[j])
					end
				end
				-- climb past every covered face that sits within STEP of where this one would end up (sorted sweep: a
				-- lift must not land on another covered face either)
				table.sort(hits)
				local final = A.d
				for _, f in ipairs(hits) do
					if f > final - STEP + 0.001 and f < final + STEP then
						final = f + STEP
					end
				end
				A.final = math.min(final, A.d + MAX_LIFT)
				A.level = A.final - A.d
				if wide then
					table.insert(big, A)
				else
					for cu = c0u, c1u do
						for cv = c0v, c1v do
							local k = cu * 65536 + cv
							local cell = grid[k]
							if not cell then
								cell = {}
								grid[k] = cell
							end
							table.insert(cell, A)
						end
					end
				end
				if A.level > 0.001 then
					local m = moves[A.p]
					if not m then
						m = {}
						moves[A.p] = m
					end
					-- one lift per face of the part (local axis + side)
					local k = A.axis * 2 + (A.sgn > 0 and 1 or 0)
					if not m[k] or m[k].level < A.level then
						m[k] = { axis = A.axis, sgn = A.sgn, vec = A.vec, level = A.level }
					end
				end
			end
		end
	end
	local tLevel = os.clock() - t0 - tBuild
	-- 0.1.204 (z-fight audit): each lifted FACE moves out and the opposite face stays: the part grows by
	-- the lift along that axis and its centre shifts half of it. Before, the whole part was pushed along the normal, so a
	-- part fighting on both opposite faces (a post inside a pillar, both ends of a path segment, a chest's trim band, the
	-- roof trim on a voxelized wedge) was pushed +STEP and -STEP and never moved (tools/zfight_audit: ~18k pairs left).
	for p, m in pairs(moves) do
		local grow = { 0, 0, 0 }
		local off = Vector3.new(0, 0, 0)
		for _, e in pairs(m) do
			grow[e.axis] += e.level
			off += e.vec * (e.sgn * e.level / 2)
		end
		p.Size = p.Size + Vector3.new(grow[1], grow[2], grow[3])
		p.CFrame = p.CFrame + off
		moved += 1
	end
	print(string.format("[DeFlicker] %d parts lifted off coplanar faces in %.2fs (faces %.2f, levels %.2f; %d faces hidden under a flush part)", moved, os.clock() - t0, tBuild, tLevel, nHidden))
	return moved
end

return D
