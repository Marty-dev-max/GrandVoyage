-- Hitbox (0.1.365-remake): the shapes attacks hit with, as pure maths on bounding boxes (Config/Hitboxes has the sizes).
-- A box is tested against the target model's BODY bounding box (Model:GetBoundingBox, the same box Reach.Gap uses)
-- with the separating-axis test, plus a sea serpent's body points (BodyPts / BodyRadius, Modules/SerpentChain).
-- Why not workspace:GetPartBoundsInBox: voxel monster bodies and avatar blocks are partly CanQuery = false (clicks and
-- ground rays pass through them), so an overlap query would miss them; the model's own box never does.
-- No CFrame.lookAt in here (Lune's is wrong, see CLAUDE.md): boxes are built with CFrame.fromMatrix.
local Hitbox = {}

local UP = Vector3.new(0, 1, 0)

-- flat unit direction (y dropped), or nil
function Hitbox.Flat(v)
	if typeof(v) ~= "Vector3" then
		return nil
	end
	local f = Vector3.new(v.X, 0, v.Z)
	local m = f.Magnitude
	if m < 0.05 or m ~= m or m == math.huge then
		return nil
	end
	return f / m
end

-- a CFrame at `pos` looking along the unit `dir` (dir may tilt; up stays world up when it can)
function Hitbox.Look(pos, dir)
	local back = -dir
	local right = UP:Cross(back)
	if right.Magnitude < 1e-3 then
		right = Vector3.new(1, 0, 0)
	end
	right = right.Unit
	local up = back:Cross(right).Unit
	return CFrame.fromMatrix(pos, right, up, back)
end

-- the frontal box: from `pos` along `dir` (flat), size = width x height x length, starting `back` studs behind pos
function Hitbox.Front(pos, dir, size, back)
	back = back or 0
	local cf = Hitbox.Look(pos, dir) * CFrame.new(0, 0, -(size.Z / 2 - back))
	return cf, size
end

-- separating-axis test of two oriented boxes
function Hitbox.BoxBox(cfA, sA, cfB, sB)
	local a = { cfA.RightVector, cfA.UpVector, cfA.LookVector }
	local b = { cfB.RightVector, cfB.UpVector, cfB.LookVector }
	local ea = { sA.X / 2, sA.Y / 2, sA.Z / 2 }
	local eb = { sB.X / 2, sB.Y / 2, sB.Z / 2 }
	local t = cfB.Position - cfA.Position
	local function separated(L)
		if L.Magnitude < 1e-6 then
			return false
		end
		local ra = ea[1] * math.abs(a[1]:Dot(L)) + ea[2] * math.abs(a[2]:Dot(L)) + ea[3] * math.abs(a[3]:Dot(L))
		local rb = eb[1] * math.abs(b[1]:Dot(L)) + eb[2] * math.abs(b[2]:Dot(L)) + eb[3] * math.abs(b[3]:Dot(L))
		return math.abs(t:Dot(L)) > ra + rb
	end
	for i = 1, 3 do
		if separated(a[i]) or separated(b[i]) then
			return false
		end
	end
	for i = 1, 3 do
		for j = 1, 3 do
			if separated(a[i]:Cross(b[j])) then
				return false
			end
		end
	end
	return true
end

-- the point of a box closest to p
local function closestInBox(cf, size, p)
	local rel = cf:PointToObjectSpace(p)
	local h = size / 2
	return cf:PointToWorldSpace(Vector3.new(math.clamp(rel.X, -h.X, h.X), math.clamp(rel.Y, -h.Y, h.Y), math.clamp(rel.Z, -h.Z, h.Z)))
end
Hitbox.Closest = closestInBox

-- a model's body: its bounding box (pcall: a model with no parts has none)
function Hitbox.Body(model)
	if typeof(model) ~= "Instance" then
		return nil
	end
	local ok, cf, size = pcall(model.GetBoundingBox, model)
	if ok then
		return cf, size
	end
	local p = model:IsA("BasePart") and model or model.PrimaryPart
	if p then
		return p.CFrame, p.Size
	end
	return nil
end

-- a serpent's body points (Reach.lua parses the same attribute)
local function bodyPts(model)
	local s = model:GetAttribute("BodyPts")
	if type(s) ~= "string" or s == "" then
		return nil
	end
	local pts = {}
	for x, y, z in string.gmatch(s, "([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)") do
		table.insert(pts, Vector3.new(tonumber(x), tonumber(y), tonumber(z)))
	end
	return pts, model:GetAttribute("BodyRadius") or 5
end

-- does the box (cf, size) touch the model's body?
function Hitbox.Touches(cf, size, model)
	local mcf, msize = Hitbox.Body(model)
	if not mcf then
		return false
	end
	if Hitbox.BoxBox(cf, size, mcf, msize) then
		return true
	end
	local pts, r = bodyPts(model)
	if pts then
		for _, p in ipairs(pts) do
			if (closestInBox(cf, size, p) - p).Magnitude <= r then
				return true
			end
		end
	end
	return false
end

-- an upright cylinder (AoEZone): `radius` across the ground from `center`, `height` tall centred on center.Y
function Hitbox.InCylinder(center, radius, height, model)
	local mcf, msize = Hitbox.Body(model)
	if not mcf then
		return false
	end
	-- vertical: the body's world-space height span overlaps the cylinder's
	local h = msize / 2
	local ySpan = math.abs(mcf.RightVector.Y) * h.X + math.abs(mcf.UpVector.Y) * h.Y + math.abs(mcf.LookVector.Y) * h.Z
	if math.abs(mcf.Position.Y - center.Y) > ySpan + height / 2 then
		return false
	end
	-- across the ground: the body's closest point to the centre (taken at the body's own height)
	local q = closestInBox(mcf, msize, Vector3.new(center.X, mcf.Position.Y, center.Z))
	local flat = Vector3.new(q.X - center.X, 0, q.Z - center.Z).Magnitude
	if flat <= radius then
		return true
	end
	local pts, r = bodyPts(model)
	if pts then
		for _, p in ipairs(pts) do
			if Vector3.new(p.X - center.X, 0, p.Z - center.Z).Magnitude <= radius + r and math.abs(p.Y - center.Y) <= height / 2 + r then
				return true
			end
		end
	end
	return false
end

-- how far along a path (from `from`, unit `dir`) the model's body starts: its closest point projected on the path
function Hitbox.Along(from, dir, model)
	local mcf, msize = Hitbox.Body(model)
	if not mcf then
		return math.huge
	end
	-- the body point nearest the path's start, projected (clamped to >= 0)
	local q = closestInBox(mcf, msize, from)
	return math.max(0, (q - from):Dot(dir))
end

-- a box swept along a straight path (a projectile's whole flight): width x height, `length` long, from `from` along
-- the unit `dir` (may tilt)
function Hitbox.Path(from, dir, length, width, height)
	local cf = Hitbox.Look(from, dir) * CFrame.new(0, 0, -length / 2)
	return cf, Vector3.new(width, height or width, length)
end

-- the radius of a sphere that holds the box (for picking candidates near it)
function Hitbox.Reach(size)
	return size.Magnitude / 2
end

return Hitbox
