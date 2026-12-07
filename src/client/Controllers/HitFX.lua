-- HitFX (client, 0.1.237-remake, owner: "every hit gets a hit spark, a sword cuts a slash through what it hits along
-- the swing, and a little screen shake"): played by VFX's Damage handler on the frame a hit connects (player ->
-- monster, player -> player, monster -> player). Cosmetic only (the Damage FX rides the unreliable channel).
--   HitSpark  on the target's body where the blow came in (the side facing the attacker), sized by damage and crit,
--             coloured by the damage kind (fire, ice, shock...; warm white for plain hits)
--   HitSlash  blades only (Sword / DualSword / TriSword wielders, bladed monsters, any rig holding a blade): a line
--             cut through the target along the way the blade was really moving at its strike frame
--             (SwingTrails.LastCut; a level cut across the blow when there is no trail to read)
-- Both are owner-editable templates in ReplicatedStorage.VFXTemplates (Shared/Modules/VFXTemplates, docs/VFX-Templates.md).
local Players = game:GetService("Players")

local Kit = require(script.Parent.VFXKit)
local SwingTrails = require(script.Parent.SwingTrails)
local Settings = require(script.Parent.Settings)

local HitFX = {}
HitFX.Stats = { sparks = 0, slashes = 0, last = "-" }

local RANGE = 220 -- studs from the camera
local BLADES = { Sword = true, DualSword = true, TriSword = true }
local TICKS = { burn = true, poison = true, bleed = true }
local WARM = Color3.fromRGB(255, 226, 170)
local HURT = Color3.fromRGB(255, 150, 120) -- a blow on a player
local CRIT = Color3.fromRGB(255, 120, 80)

local function charOf(userId)
	local pl = type(userId) == "number" and userId ~= 0 and Players:GetPlayerByUserId(userId)
	return pl and pl.Character or nil
end

local function rootOf(m)
	return m and (m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart)
end

-- where a ray from `from` toward `to` enters the box (cf, size); nil when it misses (then the caller uses `to`)
local function entry(cf, size, from, to)
	local o = cf:PointToObjectSpace(from)
	local dv = cf:VectorToObjectSpace(to - from)
	local h = size / 2
	local tmin, tmax = 0, 1
	for _, ax in ipairs({ "X", "Y", "Z" }) do
		local oa, da, ha = o[ax], dv[ax], h[ax]
		if math.abs(da) < 1e-6 then
			if oa < -ha or oa > ha then
				return nil
			end
		else
			local t1, t2 = (-ha - oa) / da, (ha - oa) / da
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tmin, tmax = math.max(tmin, t1), math.min(tmax, t2)
			if tmin > tmax then
				return nil
			end
		end
	end
	return from + (to - from) * tmin
end

-- the attacker's model for a Damage payload: by (monster / PvP attacker), else the player behind src
local function attackerOf(d)
	if typeof(d.by) == "Instance" and d.by.Parent then
		return d.by
	end
	return charOf(d.src)
end

local function isBlade(d, atk)
	if d.cut then
		return true
	end
	if not atk then
		return false
	end
	if BLADES[atk:GetAttribute("Weapon") or ""] then
		return true
	end
	local cut = SwingTrails.LastCut(atk, 0.5)
	return cut ~= nil and cut.blade == true
end

-- play the hit for one Damage payload (called on the strike frame by VFX)
function HitFX.OnDamage(d)
	if type(d) ~= "table" or TICKS[d.kind or ""] or typeof(d.pos) ~= "Vector3" then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam or (cam.CFrame.Position - d.pos).Magnitude > RANGE then
		return
	end
	local victim = (typeof(d.model) == "Instance" and d.model) or (typeof(d.char) == "Instance" and d.char) or nil
	local atk = attackerOf(d)
	if atk == victim then
		atk = nil
	end
	-- the contact point: where a line from the attacker's chest to the target's body enters its bounding box
	local at, dir = d.pos - Vector3.new(0, 1.5, 0), nil
	local ok, bcf, bsize = false, nil, nil
	if victim and victim.Parent then
		ok, bcf, bsize = pcall(victim.GetBoundingBox, victim)
	end
	local aroot = rootOf(atk)
	if ok and aroot then
		local from = aroot.Position + Vector3.new(0, 1.2, 0)
		local lo, hi = bcf.Position.Y - bsize.Y / 2, bcf.Position.Y + bsize.Y / 2
		local aimY = math.clamp(from.Y, lo + math.min(1, bsize.Y * 0.3), hi - math.min(1, bsize.Y * 0.3))
		local target = Vector3.new(bcf.Position.X, aimY, bcf.Position.Z)
		local hitAt = entry(bcf, bsize, from, target)
		if (target - from).Magnitude > 0.1 then
			dir = (target - from).Unit
		end
		if hitAt and dir then
			at = hitAt - dir * 0.25 -- just in front of the skin, so it draws over the body
		elseif dir then
			at = target - dir * math.min(bsize.X, bsize.Z) * 0.4
		end
	elseif ok then
		at = bcf.Position
	end
	dir = dir or (at - cam.CFrame.Position).Unit
	-- size: grows with the damage, crits a third bigger
	local amount = tonumber(d.amount) or 1
	local k = math.clamp(0.75 + math.log10(math.max(1, amount) + 1) * 0.3, 0.75, 1.9) * (d.crit and 1.35 or 1)
	local q = Settings.Knob("vfx") or 1
	if q < 0.5 then
		k *= 0.85
	end
	local tint = (typeof(d.color) == "Color3" and d.color) or (d.kind and require(script.Parent.VFX).KindColor[d.kind]) or (d.toPlayer and HURT) or WARM
	if d.crit then
		tint = tint:Lerp(CRIT, 0.45)
	end
	local up = math.abs(dir.Y) > 0.95 and Vector3.xAxis or Vector3.yAxis
	Kit.Play("HitSpark", "Impact", CFrame.lookAt(at, at + dir, up), k, { tint = tint })
	HitFX.Stats.sparks += 1
	HitFX.Stats.last = (atk and atk.Name or "?") .. " -> " .. (victim and victim.Name or "?")
	if isBlade(d, atk) then
		-- the swing's strike frame and this Damage land within a frame or two of each other: give the trail a
		-- moment to record its cut when it has not yet
		if atk and not SwingTrails.LastCut(atk, 0.12) then
			task.delay(0.07, HitFX.Slash, atk, at, dir, k, tint, bsize)
		else
			HitFX.Slash(atk, at, dir, k, tint, bsize)
		end
	end
end

-- the cut through the target: along the blade's motion at its strike frame, flattened onto the plane facing the
-- attacker (so it reads as a line across the body, not a dot); a level cut across the blow without a trail
function HitFX.Slash(atk, at, dir, k, tint, bsize)
	local cut = atk and SwingTrails.LastCut(atk, 0.3)
	local along
	if cut then
		along = cut.dir - dir * cut.dir:Dot(dir)
		if along.Magnitude < 0.2 then
			along = nil
		else
			along = along.Unit
		end
		if cut.color then
			tint = tint:Lerp(cut.color, 0.5)
		end
	end
	if not along then
		local side = dir:Cross(Vector3.yAxis)
		side = side.Magnitude > 0.01 and side.Unit or Vector3.xAxis
		along = (side + Vector3.new(0, (math.random() - 0.5) * 0.8, 0)).Unit
	end
	-- the line spans the body: about the target's width, more on big monsters, a bit more on a crit
	local span = bsize and math.max(bsize.X, bsize.Z, bsize.Y * 0.6) or 4
	local len = math.clamp(span / 5, 0.8, 3) * (k > 1.5 and 1.15 or 1)
	local back = -dir -- the cut's face looks back at the attacker
	local up = back:Cross(along)
	if up.Magnitude < 0.01 then
		return
	end
	local cf = CFrame.fromMatrix(at - dir * 0.15, along, up.Unit, back)
	Kit.Play("HitSlash", "Impact", cf, math.clamp(k, 0.8, 1.6), { tint = tint, len = len })
	HitFX.Stats.slashes += 1
end

return HitFX
