-- HitboxDebug (0.1.96, Combat v4 backlog: a hitbox view for testing). Not a service: CombatService / MonsterService
-- call it on their strike frames; Dev tab -> Hitboxes (Admin cmd "hitbox" on|off) turns it on for the whole server.
-- 0.1.365: draws the real hit shapes too (HD.Box frontal boxes + projectile paths, HD.Cylinder AoE zones; green = hit)
-- and sets workspace attribute HitboxDebug, which brings back the players' aim lines + skill range rings (Dev only).
-- Every check uses Reach.Gap = distance from a point to a model's bounding box, so it is drawn as:
--   * the body box (hurtbox, see-through yellow)
--   * the reach ball around the attacker's point: green = it touched the box (hit), red = it did not (miss).
--   * monsters: the strike zone = their body box grown by their reach (orange) + the player's point (green/red ball).
local HD = {}
HD.On = false
local LIFE = 0.6

local function folder()
	local f = workspace:FindFirstChild("HitboxDebug")
	if not f then
		f = Instance.new("Folder")
		f.Name = "HitboxDebug"
		f.Parent = workspace
	end
	return f
end

local function part(shape, cf, size, color)
	local p = Instance.new("Part")
	p.Shape = shape
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.ForceField
	p.Transparency = 0.15
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Parent = folder()
	task.delay(LIFE, function()
		p:Destroy()
	end)
end

local YELLOW, GREEN, RED, ORANGE = Color3.fromRGB(255, 220, 60), Color3.fromRGB(60, 255, 120), Color3.fromRGB(255, 60, 60), Color3.fromRGB(255, 150, 40)

-- a player's (or anyone's) point attack: `from` must come within `reach` of the model's box
function HD.Point(from, reach, model, hit)
	if not HD.On or not model or not model.Parent then
		return
	end
	local ok, cf, size = pcall(model.GetBoundingBox, model)
	if ok then
		part(Enum.PartType.Block, cf, size, YELLOW)
	end
	local r = math.min(reach, 60) * 2
	part(Enum.PartType.Ball, CFrame.new(from), Vector3.new(r, r, r), hit and GREEN or RED)
end

-- a monster's strike: its box grown by reach (the zone the player's root must be in) + the player's root
function HD.Zone(model, reach, at, hit)
	if not HD.On or not model or not model.Parent then
		return
	end
	local ok, cf, size = pcall(model.GetBoundingBox, model)
	if ok then
		part(Enum.PartType.Block, cf, size + Vector3.new(reach, reach, reach) * 2, ORANGE)
	end
	if at then
		part(Enum.PartType.Ball, CFrame.new(at), Vector3.new(1.4, 1.4, 1.4), hit and GREEN or RED)
	end
end

-- 0.1.365: an attack's hitbox (Config/Hitboxes): a frontal box / a projectile's path. Green = it touched a body, red = not
function HD.Box(cf, size, hit)
	if not HD.On then
		return
	end
	part(Enum.PartType.Block, cf, size, hit and GREEN or RED)
end

-- 0.1.365: an AoEZone cylinder (radius across the ground, `height` tall)
function HD.Cylinder(center, radius, height, hit)
	if not HD.On then
		return
	end
	-- a Roblox cylinder lies along X: turn it upright
	part(Enum.PartType.Cylinder, CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(height, radius * 2, radius * 2), hit and GREEN or RED)
end

function HD.Set(on)
	HD.On = on
	workspace:SetAttribute("HitboxDebug", on or nil) -- the clients show the aim lines / skill range rings too (Dev only)
	if not on then
		local f = workspace:FindFirstChild("HitboxDebug")
		if f then
			f:Destroy()
		end
	end
end

return HD
