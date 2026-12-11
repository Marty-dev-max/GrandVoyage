-- 0.1.417: the Peerless Hawk's sword FX (secret duel boss, Services/SecretBossService + BossMoves shapes "wave" / box cutFx).
--  * HawkWave { from, to, width, time }: the flying cut, a black crescent with a teal edge that sweeps from -> to in
--    `time` s (the server hits along the same path at the same speed), sea spray + a thin wake behind it.
--  * HawkCut { from, to, width }: the giant cut, a black slash slab along the line that snaps in and fades, the ground
--    split by a teal seam, a flash and a short screen hitch for those close by.
-- Both kinds are in Net.ReliableFX (the player must see them to dodge).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Audio = require(script.Parent.Audio)
local VFX = require(script.Parent.VFX)

local SBFX = {}

local BLACK = Color3.fromRGB(14, 12, 18)
local TEAL = Color3.fromRGB(80, 230, 220)

local function part(size, color, cf, material, transparency)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.CFrame = cf
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.Parent = workspace
	return p
end

local function fade(parts, t)
	for _, p in ipairs(parts) do
		TweenService:Create(p, TweenInfo.new(t), { Transparency = 1 }):Play()
	end
	task.delay(t + 0.05, function()
		for _, p in ipairs(parts) do
			p:Destroy()
		end
	end)
end

local function vec(v)
	return typeof(v) == "Vector3" and v or nil
end

-- the crescent: an arc of blocks bowed forward (local -Z = flight direction), black core + teal rim on the front
local SEGS = 11
local function crescent(width)
	local pieces = {}
	for i = 0, SEGS - 1 do
		local k = (i + 0.5) / SEGS * 2 - 1 -- -1 .. 1 across
		local x = k * width / 2
		local bow = (1 - k * k) * width * 0.22 -- the middle leads
		local thick = 0.45 + (1 - math.abs(k)) * 1.1 -- thin horns, thick middle
		local h = 1.2 + (1 - math.abs(k)) * 2.4
		local seg = width / SEGS * 1.15
		local ang = math.atan(-2 * k * width * 0.22 / (width / 2)) -- follows the bow's slope
		local local_ = CFrame.new(x, 0, -bow) * CFrame.Angles(0, ang, 0)
		table.insert(pieces, { cf = local_, size = Vector3.new(seg, h, thick), color = BLACK, mat = Enum.Material.SmoothPlastic })
		table.insert(pieces, { cf = local_ * CFrame.new(0, 0, -thick / 2 - 0.12), size = Vector3.new(seg, h * 0.8, 0.22), color = TEAL, mat = Enum.Material.Neon })
	end
	return pieces
end

local function wave(d)
	local from, to = vec(d.from), vec(d.to)
	if not from or not to then
		return
	end
	local width = math.clamp(tonumber(d.width) or 8, 2, 40)
	local time = math.clamp(tonumber(d.time) or 1, 0.1, 4)
	local dir = (to - from) * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.5 then
		return
	end
	dir = dir.Unit
	local base = from + Vector3.new(0, 2.2, 0)
	local spec = crescent(width)
	local parts = {}
	for _, s in ipairs(spec) do
		table.insert(parts, part(s.size, s.color, CFrame.new(base), s.mat, s.color == BLACK and 0.05 or 0.15))
	end
	Audio.Play("Slash", { pos = from })
	local t0 = os.clock()
	local lastPuff = 0
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local k = math.min(1, (os.clock() - t0) / time)
		local p = base:Lerp(to + Vector3.new(0, 2.2, 0), k)
		local cf = CFrame.lookAt(p, p + dir)
		for i, s in ipairs(spec) do
			parts[i].CFrame = cf * s.cf
		end
		if os.clock() - lastPuff > 0.06 then
			lastPuff = os.clock()
			VFX.Sparks(p - Vector3.new(0, 1.8, 0), TEAL, 3, 6)
		end
		if k >= 1 then
			conn:Disconnect()
			fade(parts, 0.25)
		end
	end)
end

local function cut(d)
	local from, to = vec(d.from), vec(d.to)
	if not from or not to then
		return
	end
	local width = math.clamp(tonumber(d.width) or 10, 2, 40)
	local line = to - from
	local len = line.Magnitude
	if len < 1 then
		return
	end
	local mid = from:Lerp(to, 0.5)
	local cf = CFrame.lookAt(mid, mid + line * Vector3.new(1, 0, 1))
	local parts = {
		-- the slash itself: a tall black blade of air standing along the line, its teal edge on top
		part(Vector3.new(width * 0.18, 9, len), BLACK, cf * CFrame.new(0, 4.5, 0), nil, 0.1),
		part(Vector3.new(width * 0.08, 0.5, len), TEAL, cf * CFrame.new(0, 9.1, 0), Enum.Material.Neon, 0.1),
		-- the ground split
		part(Vector3.new(width * 0.12, 0.2, len), TEAL, cf * CFrame.new(0, 0.12, 0), Enum.Material.Neon, 0.05),
	}
	parts[1].Size = Vector3.new(width * 0.18, 9, 0.5)
	TweenService:Create(parts[1], TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(width * 0.18, 9, len) }):Play()
	Audio.Play("SliceHit", { pos = mid })
	VFX.Flash(from, TEAL, 6)
	for i = 0, 4 do
		VFX.Sparks(from:Lerp(to, i / 4) + Vector3.new(0, 0.5, 0), TEAL, 4, 10)
	end
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - mid).Magnitude < len + 40 then
		pcall(VFX.ImpactFrame)
	end
	task.delay(0.35, function()
		fade(parts, 0.6)
	end)
end

function SBFX.Start()
	Net.OnFX(function(kind, d)
		if type(d) ~= "table" then
			return
		end
		if kind == "HawkWave" then
			wave(d)
		elseif kind == "HawkCut" then
			cut(d)
		end
	end)
end

return SBFX
