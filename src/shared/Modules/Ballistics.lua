-- Ballistics (0.1.133): the path of a shot under gravity, shared by the server (Services/Shots traces it against
-- walls and bodies) and the client (VFX draws the same path), so what you see is what hit. Pure math: the caller
-- passes its own raycast / body test, so Lune tests run it too.
--   pos(t) = from + vel * t + (0, -g t^2 / 2, 0)
local B = {}

local UP = Vector3.new(0, 1, 0)

function B.Pos(from: Vector3, vel: Vector3, g: number, t: number): Vector3
	return from + vel * t - Vector3.new(0, 0.5 * g * t * t, 0)
end

function B.Vel(vel: Vector3, g: number, t: number): Vector3
	return vel - Vector3.new(0, g * t, 0)
end

-- the launch velocity from `from` toward the aim point for a profile (Config/Projectiles):
-- flat shots keep their speed and pick the LOW angle that lands on the aim (out of reach = straight along the aim,
-- the drop takes it from there); lobs keep their angle (raised for a high aim) and pick the speed
function B.Solve(from: Vector3, aim: Vector3, cfg): Vector3
	local d = aim - from
	local flat = Vector3.new(d.X, 0, d.Z)
	local x, y, g = flat.Magnitude, d.Y, cfg.gravity or 0
	local straight = d.Magnitude > 0.01 and d.Unit or Vector3.new(0, 0, -1)
	if x < 0.5 then
		return straight * cfg.speed
	end
	local h = flat.Unit
	if cfg.lob and g > 0 then
		local th = math.rad(cfg.angle or 45)
		local need = math.atan2(y, x) + math.rad(12) -- throwing up a ledge needs a steeper throw
		if need > th then
			th = math.min(need, math.rad(80))
		end
		local c, tn = math.cos(th), math.tan(th)
		local den = 2 * c * c * (x * tn - y)
		local v = den > 0 and math.sqrt(g * x * x / den) or cfg.speed
		v = math.clamp(v, cfg.minSpeed or 6, cfg.speed)
		return (h * c + UP * math.sin(th)) * v
	end
	local v = cfg.speed
	if g <= 0 or x > (cfg.range or math.huge) then
		return straight * v
	end
	local v2 = v * v
	local disc = v2 * v2 - g * (g * x * x + 2 * y * v2)
	if disc < 0 then
		return straight * v
	end
	local th = math.atan((v2 - math.sqrt(disc)) / (g * x))
	return (h * math.cos(th) + UP * math.sin(th)) * v
end

-- longest flight: flat shots vanish after `range` studs, lobs fly until they land (capped)
function B.MaxTime(cfg): number
	if cfg.lob then
		return cfg.maxTime or 3
	end
	return math.min(cfg.maxTime or 3, (cfg.range or 60) / math.max(1, cfg.speed))
end

-- step the shot until it hits a body, a wall, or runs out.
-- opts.raycast(a, b) -> (hitPos, normal, instance) | nil   (the wall test of one segment)
-- opts.bodies = { { c = center, r = radius, ... } }; opts.gap(point, body) -> studs to its body
-- returns { kind = "body" | "wall" | "none", pos, t, body?, normal?, inst? }
function B.Trace(from: Vector3, vel: Vector3, cfg, opts)
	local g = cfg.gravity or 0
	local dt = opts.dt or 1 / 30
	local maxT = opts.maxTime or B.MaxTime(cfg)
	local slack = cfg.hitRadius or 1
	local bodies = opts.bodies or {}
	local t, p0 = 0, from
	while t < maxT - 1e-6 do
		local t1 = math.min(maxT, t + dt)
		local p1 = B.Pos(from, vel, g, t1)
		local seg = p1 - p0
		local len = math.max(seg.Magnitude, 1e-3)
		local wall, normal, inst
		if opts.raycast then
			wall, normal, inst = opts.raycast(p0, p1)
		end
		local wallK = wall and math.min(1, (wall - p0).Magnitude / len) or 2
		-- bodies near this segment, then sample it (about one test per 1.5 studs) up to the wall
		local mid = p0 + seg / 2
		local near = {}
		for _, b in ipairs(bodies) do
			if (b.c - mid).Magnitude <= b.r + len / 2 + slack then
				table.insert(near, b)
			end
		end
		if #near > 0 then
			local n = math.max(1, math.ceil(len / 1.5))
			for i = 1, n do
				local k = i / n
				if k > wallK + 1e-3 then
					break
				end
				local q = p0 + seg * k
				for _, b in ipairs(near) do
					if opts.gap(q, b) <= slack then
						return { kind = "body", body = b, pos = q, t = t + (t1 - t) * k }
					end
				end
			end
		end
		if wall then
			return { kind = "wall", pos = wall, normal = normal, inst = inst, t = t + (t1 - t) * wallK }
		end
		t, p0 = t1, p1
	end
	return { kind = "none", pos = p0, t = t }
end

return B
