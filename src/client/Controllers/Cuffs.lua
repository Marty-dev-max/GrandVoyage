-- Cuffs (Fruits v3 F5b, owner 8 Dec 2026: "Marine handcuffs, ~20 s for friends to break them, then the nearest Navy
-- fort jail"). Client side of MarineService's cuffs, purely visual + your own slow walk:
--   * a character with attribute Cuffed (server time the rescue window ends) wears Seastone Handcuffs: two thick,
--     short barrel cuffs in dark slate with a pale inner rim round a dark hollow and a hinge pin, a side lug on each,
--     and a loose chain of chunky oval links between the lugs (re-hung every frame, sagging under its own weight);
--     a faint slow stream of bubbles + a sea shimmer off the cuffs (the owner's reference: a touch of sea water)
--   * over the head: CUFFED + the seconds left (BREAK THEM! for the others)
--   * your own cuffed body: walk at Marine.CuffWalk, no jumping, hands-together pose (clip "Cuffed", replicates)
--   * FX "Cuffed" { char, seconds, mob }: a monster arrested by a Marine wears them for `seconds` (no attribute)
--   * FX "CuffsBreak" { pos }: the cuffs burst apart (a friend held Break Cuffs); FX "JailDoor" { pos }: cell door clang
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Modules.Net)
local Anim = require(Shared.Modules.Anim)
local GameConfig = require(Shared.Config.GameConfig)
local Textures = require(Shared.Config.Textures)
local Voxels = require(script.Parent.Voxels)
local Audio = require(script.Parent.Audio)

local Cuffs = {}
local player = Players.LocalPlayer
local FONT = Font.fromEnum(Enum.Font.Arcade)

-- palette (owner's reference, our own design)
local SLATE = Color3.fromRGB(74, 78, 82) -- #4a4e52
local RIM = Color3.fromRGB(154, 158, 162) -- #9a9ea2
local HOLLOW = Color3.fromRGB(26, 27, 31)
local LINK = Color3.fromRGB(200, 200, 200) -- #c8c8c8
local LINK_D = Color3.fromRGB(120, 122, 128)
local SEA = Color3.fromRGB(150, 225, 240)
local LINKS = 9

local worn = {} -- model -> { parts = {}, cuffs = { {part, lug}, ... }, links = {}, gui, ends, mob }

local function part(size, color, mat, shape)
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = mat or Enum.Material.Metal
	if shape then
		p.Shape = shape
	end
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function weld(a, b, c0)
	local w = Instance.new("Weld")
	w.Part0 = a
	w.Part1 = b
	w.C0 = c0
	w.Parent = b
end

-- the hand a cuff closes round: the voxel body's own hands first (the R15 ones are hidden under them)
local function handOf(model, side)
	local vb = model:FindFirstChild("VoxelBody")
	local h = vb and vb:FindFirstChild(side .. "Hand", true)
	h = h or model:FindFirstChild(side .. "Hand") or model:FindFirstChild(side .. "LowerArm")
		or model:FindFirstChild(side == "Left" and "HandL" or "HandR", true) or model:FindFirstChild(side == "Left" and "ArmL" or "ArmR", true)
	return h and h:IsA("BasePart") and h or nil
end

local function bubbles(parent)
	local e = Instance.new("ParticleEmitter")
	e.Texture = Textures.px_bubble or Textures.bubble
	e.Rate = 1.6
	e.Lifetime = NumberRange.new(1.2, 2)
	e.Speed = NumberRange.new(0.4, 0.9)
	e.SpreadAngle = Vector2.new(25, 25)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, 0.8, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0.26) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.8, 0.5), NumberSequenceKeypoint.new(1, 1) })
	e.Color = ColorSequence.new(SEA)
	e.LightEmission = 0.4
	e.LockedToPart = false
	e.Parent = parent
	local s = Instance.new("ParticleEmitter")
	s.Texture = Textures.px_sparkle or Textures.sparkle
	s.Rate = 0.9
	s.Lifetime = NumberRange.new(0.5, 0.9)
	s.Speed = NumberRange.new(0, 0)
	s.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0) })
	s.Transparency = NumberSequence.new(0.3)
	s.Color = ColorSequence.new(Color3.fromRGB(200, 245, 255))
	s.LightEmission = 0.8
	s.Rotation = NumberRange.new(0, 360)
	s.Parent = parent
end

-- one barrel cuff round `hand`: slate barrel, pale rim + dark hollow showing at both ends, hinge pin, side lug
local function cuff(hand, side, folder)
	local d = math.max(hand.Size.X, hand.Size.Z) + 0.28
	local len = math.clamp(d * 0.62, 0.5, 0.8)
	-- cylinder axis (part X) along the hand's up axis, a little up the wrist
	local base = CFrame.new(0, hand.Size.Y * 0.35, 0) * CFrame.Angles(0, 0, math.pi / 2)
	local barrel = part(Vector3.new(len, d, d), SLATE, Enum.Material.Metal, Enum.PartType.Cylinder)
	barrel.Name = "CuffBarrel"
	barrel.Reflectance = 0.08
	barrel.Parent = folder
	weld(hand, barrel, base)
	local rim = part(Vector3.new(len + 0.06, d * 0.8, d * 0.8), RIM, Enum.Material.Metal, Enum.PartType.Cylinder)
	rim.Parent = folder
	weld(hand, rim, base)
	local hole = part(Vector3.new(len + 0.1, d * 0.6, d * 0.6), HOLLOW, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	hole.Parent = folder
	weld(hand, hole, base)
	-- the hinge pin on the back of the wrist, the lug on the inner side (toward the other hand: local -X for Right)
	local inward = side == "Right" and -1 or 1
	local pin = part(Vector3.new(len + 0.16, 0.14, 0.14), RIM, Enum.Material.Metal, Enum.PartType.Cylinder)
	pin.Parent = folder
	weld(hand, pin, CFrame.new(0, hand.Size.Y * 0.35, d / 2) * CFrame.Angles(0, 0, math.pi / 2))
	local lug = part(Vector3.new(0.22, 0.34, 0.3), SLATE, Enum.Material.Metal)
	lug.Name = "CuffLug"
	lug.Parent = folder
	weld(hand, lug, CFrame.new(inward * (d / 2 + 0.08), hand.Size.Y * 0.35, 0))
	bubbles(barrel)
	return lug
end

local function overhead(model, mob)
	local head = model:FindFirstChild("Head") or model.PrimaryPart
	if not head or mob then
		return nil
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "CuffTimer"
	bb.Adornee = head
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(170, 44)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 3.6, 0)
	bb.MaxDistance = 140
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.FontFace = FONT
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(170, 225, 255)
	t.Text = "CUFFED"
	t.Parent = bb
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(10, 20, 40)
	st.Thickness = 2
	st.Parent = t
	bb.Parent = player:FindFirstChildOfClass("PlayerGui")
	return bb
end

local function build(model, ends, mob)
	if worn[model] then
		worn[model].ends = ends
		return
	end
	local l, r = handOf(model, "Left"), handOf(model, "Right")
	if not l or not r then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "SeastoneCuffs"
	local chain = Instance.new("Folder") -- anchored links live outside the body (never part of its assembly)
	chain.Name = "CuffChain"
	local w = { folder = folder, chain = chain, ends = ends, mob = mob, links = {} }
	w.lugs = { cuff(l, "Left", folder), cuff(r, "Right", folder) }
	for i = 1, LINKS do
		-- a chunky oval link: a flat rounded block, every other one turned a quarter round the chain
		local k = part(Vector3.new(0.34, 0.2, 0.13), i % 2 == 0 and LINK or LINK:Lerp(LINK_D, 0.25), Enum.Material.Metal)
		k.Anchored = true
		k.Parent = chain
		w.links[i] = k
	end
	folder.Parent = model
	chain.Parent = workspace
	w.gui = overhead(model, mob)
	worn[model] = w
	Audio.Play("AnvilClang", { pos = l.Position, pitch = 1.6, volume = 0.5 })
end

local function drop(model)
	local w = worn[model]
	worn[model] = nil
	if w then
		w.folder:Destroy()
		w.chain:Destroy()
		if w.gui then
			w.gui:Destroy()
		end
	end
end

-- the chain hangs between the lugs: a sag that grows when the hands come together
local function hang(w)
	local a, b = w.lugs[1], w.lugs[2]
	if not a.Parent or not b.Parent then
		return
	end
	local pa, pb = a.Position, b.Position
	local span = (pb - pa).Magnitude
	local slack = math.max(0.35, 1.9 - span * 0.6)
	local prev = pa
	for i, k in ipairs(w.links) do
		local t = i / (#w.links + 1)
		local p = pa:Lerp(pb, t) - Vector3.new(0, slack * 4 * t * (1 - t), 0)
		local nxt = pa:Lerp(pb, (i + 1) / (#w.links + 1)) - Vector3.new(0, slack * 4 * ((i + 1) / (#w.links + 1)) * (1 - (i + 1) / (#w.links + 1)), 0)
		local dir = (nxt - prev)
		if dir.Magnitude < 1e-3 then
			dir = Vector3.xAxis
		end
		local cf = CFrame.lookAt(p, p + dir) * CFrame.Angles(0, math.pi / 2, 0)
		if i % 2 == 0 then
			cf = cf * CFrame.Angles(math.pi / 2, 0, 0)
		end
		k.CFrame = cf
		prev = p
	end
end

-- your own body while cuffed: slow, no jump, the hands-together pose
local mine = { on = false }
local function myStep()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local on = char ~= nil and char:GetAttribute("Cuffed") ~= nil
	if not hum then
		return
	end
	if on then
		if not mine.on then
			mine.on = true
			mine.jh, mine.jp = hum.JumpHeight, hum.JumpPower
			Anim.Play(hum, "Cuffed", { fade = 0.2 })
		end
		local cap = GameConfig.Marine.CuffWalk
		if hum.WalkSpeed > cap then
			hum.WalkSpeed = cap
		end
		hum.JumpHeight = 0
		hum.JumpPower = 0
	elseif mine.on then
		mine.on = false
		-- 0.1.255: Sprint only resets WalkSpeed after a run, so the cuff cap stuck at CuffWalk once the cuffs came off
		hum.WalkSpeed = player:GetAttribute("BaseSpeed") or 16
		hum.JumpHeight = mine.jh or 7.2
		hum.JumpPower = mine.jp or 50
		Anim.Stop(hum, "Cuffed", 0.2)
	end
end

-- G2 (0.1.478): a client-local figure in Seastone cuffs with no timer (Controllers/FinaleMentor: the mentor held on
-- Epilogue's platform). Wear = on until Remove (or the model is gone).
function Cuffs.Wear(model)
	build(model, math.huge, true)
end
function Cuffs.Remove(model)
	drop(model)
end

function Cuffs.Start()
	Net.OnFX(function(kind, d)
		if type(d) ~= "table" then
			return
		end
		if kind == "Cuffed" and typeof(d.char) == "Instance" and d.mob then
			build(d.char, workspace:GetServerTimeNow() + (tonumber(d.seconds) or 2.5), true)
		elseif kind == "CuffsBreak" and typeof(d.pos) == "Vector3" then
			Voxels.Pixels(d.pos + Vector3.new(0, 1, 0), { count = 18, colors = { SLATE, RIM, LINK, SEA }, size = 0.18, speed = 12, up = 6, gravity = 40, life = 0.8, spread = 1 })
			Audio.Play("AnvilClang", { pos = d.pos, pitch = 1.25, volume = 0.8 })
		elseif kind == "JailDoor" and typeof(d.pos) == "Vector3" then
			Audio.Play("AnvilClang", { pos = d.pos, pitch = 0.7, volume = 0.9 })
		end
	end)
	RunService.PreSimulation:Connect(function()
		pcall(myStep)
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		-- players: follow the attribute (late joiners see the cuffs too)
		acc += dt
		if acc >= 0.25 then
			acc = 0
			for _, pl in ipairs(Players:GetPlayers()) do
				local c = pl.Character
				local ends = c and c:GetAttribute("Cuffed")
				if c and ends and not worn[c] then
					build(c, ends, false)
				end
			end
		end
		local now = workspace:GetServerTimeNow()
		local cam = workspace.CurrentCamera
		for model, w in pairs(worn) do
			local alive = model.Parent ~= nil
			if alive and not w.mob and model:GetAttribute("Cuffed") == nil then
				alive = false
			end
			if alive and w.mob and now > w.ends + 1.5 then
				alive = false
			end
			if not alive then
				drop(model)
			else
				if not cam or (w.lugs[1].Position - cam.CFrame.Position).Magnitude < 150 then
					hang(w)
				end
				if w.gui then
					local left = math.max(0, math.ceil(w.ends - now))
					local lbl = w.gui:FindFirstChildOfClass("TextLabel")
					if lbl then
						local me = model == player.Character
						local isMarine = player:GetAttribute("Faction") == "Marine"
						lbl.Text = (me or isMarine) and ("CUFFED  " .. left) or ("BREAK THEM!  " .. left)
						lbl.TextColor3 = left <= 5 and Color3.fromRGB(255, 120, 110) or Color3.fromRGB(170, 225, 255)
					end
				end
			end
		end
	end)
end

return Cuffs
