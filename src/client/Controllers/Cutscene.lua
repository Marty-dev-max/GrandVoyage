-- Cutscene (C1, docs/Plan-OriginCutscenes.md sec 1 / 1.1 / 4): plays an Origin intro from Config/Cutscenes on the
-- client only. Everything you see is a local copy: YOUR character cloned (look + weapon), NPCs cloned from the map
-- (the real one is hidden meanwhile), props built from Parts, all in workspace.Cutscene, destroyed at the end.
--
-- Spider-Verse pacing (owner): the camera runs on ones (every screen frame, eased between keys); actors and props
-- step on twos (pose time = floor(frame / 2) * 2 at 24 FPS: clips play with track speed 0 and TimePosition set by
-- hand) except inside a shot's `ones` ranges; an `impact` frame holds the pose 2 frames, washed black-and-white with
-- a camera shake. Letterbox bars, subtitles in Fredoka One with the speaker's colour, a title card at the end, SKIP =
-- hold 1 s (button bottom-right, Space / Esc / gamepad B).
--
-- Trigger: PlayerService sets the player attribute IntroOrigin while p.seenIntro == false (OriginService.Apply sets
-- it for a new character). Once the menu is closed and the voxel character is in, the intro plays and
-- Net "IntroSeen" clears it. Quests -> Legends -> Memories and Dev -> Cutscenes replay it (Cutscene.Play).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local UIS = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cfg = require(Shared.Config.Cutscenes)
local GameConfig = require(Shared.Config.GameConfig)
local Textures = require(Shared.Config.Textures)
local Anim = require(Shared.Modules.Anim)
local Net = require(Shared.Modules.Net)
local Looks = require(Shared.Config.Looks)
local VoxelChar = require(Shared.Modules.VoxelChar)
local UI = require(script.Parent.Parent.UI.UIKit)
local State = require(script.Parent.Parent.State)
local Atmos = require(script.Parent.Atmos)
local Audio = require(script.Parent.Audio)
local Sounds = require(Shared.Config.Sounds)
local WorldCull = require(script.Parent.WorldCull)
local SeaFX = require(script.Parent.CutsceneSea)

local Cutscene = {}
Cutscene.Playing = false

local player = Players.LocalPlayer
local New, Tween = UI.New, UI.Tween
local FPS = Cfg.FPS or 24
local BLEND = 5 -- frames a new actor clip takes to blend in (0.1.224)
local SEA = GameConfig.SeaLevel or 0
local rad = math.rad
local FRED = Font.fromEnum(Enum.Font.FredokaOne)
local V3 = Vector3.new
local HOLD_SKIP = 1 -- seconds to hold SKIP
local CARD_HOLD = 2.2 -- seconds the title card stays after the last frame
-- base colour grade per mood: { saturation, contrast, brightness, tint } (Studio run 3: night + sea shots were near black)
local GRADE = {
	night = { -0.05, 0.12, 0.14, Color3.fromRGB(205, 222, 255) },
	underwater = { -0.1, 0.08, 0.22, Color3.fromRGB(170, 235, 228) },
	interior = { 0, 0.1, -0.02, Color3.fromRGB(255, 240, 220) }, -- a lamp-lit room at night (shot interior = true): warm, no blue lift
}

local function hex(s)
	return Color3.fromHex(s)
end

-- ------------------------------------------------------------------ parts
local function part(parent, cf, size, color, mat, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function cyl(parent, cf, length, d, color, mat) -- along the CFrame's Y axis
	return part(parent, cf * CFrame.Angles(0, 0, math.pi / 2), V3(length, d, d), color, mat, Enum.PartType.Cylinder)
end

local function beam(parent, a, b, t, color, mat)
	local len = (b - a).Magnitude
	return part(parent, CFrame.lookAt((a + b) / 2, b), V3(t, t, len), color, mat)
end

local function newModel(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function pivotAt(m, cf)
	m.WorldPivot = cf
end

-- R(rot) of the storyboard: Ry(y) Rx(x) Rz(z) in degrees
local function R3(r)
	return CFrame.Angles(0, rad(r[2] or 0), 0) * CFrame.Angles(rad(r[1] or 0), 0, 0) * CFrame.Angles(0, 0, rad(r[3] or 0))
end

-- ------------------------------------------------------------------ props (local frames match tools/blender/storyboard.py)
local WOOD, DARKWOOD, SAIL = hex("8a6040"), hex("3a2a1c"), hex("e6dcc0")
local Build = {}

-- merchant ship: bow toward -Z, deck at y = 0, length 46. Returns the model + the main mast's top piece (a separate
-- model hinged at the break point, so it can crack and fall)
function Build.ship(folder, o)
	local m = newModel(folder, "CutShip")
	local hull = hex(o.hull or "5a4030")
	local band = hex(o.band or "c8b080")
	local L, B = 46, 13
	local W = Enum.Material.Wood
	for i = 0, 11 do
		local z = -L / 2 + (i + 0.5) * L / 12
		local t = math.abs(z) / (L / 2)
		local w = B * (1 - t ^ 3 * 0.75)
		part(m, CFrame.new(0, -2.2, z), V3(w, 4.4, L / 12 + 0.05), hull, W)
		part(m, CFrame.new(0, -5.2, z), V3(w * 0.55, 2.2, L / 12 + 0.05), hull, W)
		part(m, CFrame.new(0, -1.0, z), V3(w + 0.1, 0.5, L / 12 + 0.06), band, W)
		for _, s in ipairs({ -1, 1 }) do
			part(m, CFrame.new(s * w / 2, 0.8, z), V3(0.4, 1.6, L / 12 + 0.05), hull, W)
		end
	end
	part(m, CFrame.new(0, 0.05, 0), V3(B - 1.2, 0.2, L - 4), hex("a88660"), Enum.Material.WoodPlanks)
	local bow = part(m, CFrame.new(0, 1.2, -L / 2 - 2.5) * CFrame.Angles(0, math.pi, 0), V3(5, 3, 6), hull, W)
	bow.Shape = Enum.PartType.Wedge
	beam(m, V3(0, 2.5, -L / 2 - 2), V3(0, 5.5, -L / 2 - 11), 0.6, DARKWOOD, W)
	part(m, CFrame.new(0, 2.0, L / 2 - 4), V3(B - 2, 4, 8), hull, W)
	part(m, CFrame.new(0, 4.2, L / 2 - 4), V3(B - 1.5, 0.4, 8.5), DARKWOOD, W)
	for _, zz in ipairs({ L / 2 - 6, L / 2 - 2 }) do
		for _, s in ipairs({ 1, -1 }) do
			part(m, CFrame.new(s * (B / 2 - 1), 2.2, zz), V3(0.2, 1.2, 1.2), hex("ffd27a"), Enum.Material.Neon)
		end
	end
	local lamp = part(m, CFrame.new(0, 6.5, L / 2 - 1), V3(0.7, 1, 0.7), hex("ffd27a"), Enum.Material.Neon)
	New("PointLight", { Color = hex("ffbe6e"), Range = 22, Brightness = 2.5, Parent = lamp })

	local function rig(mz, top, into)
		for _, s in ipairs({ 1, -1 }) do
			beam(into, V3(0, top, mz), V3(s * (B / 2 - 0.5), 0.8, mz + 6), 0.12, hex("3a3020"))
		end
	end
	local function sails(into, mz, mh)
		for ri, r_ in ipairs({ { mh * 0.45, 15, 8 }, { mh * 0.75, 12, 6 } }) do
			local row = ri
			local yy, w_, h_ = r_[1], r_[2], r_[3]
			part(into, CFrame.new(0, yy + 0.8, mz), V3(w_ + 1, 0.4, 0.4), DARKWOOD, W)
			local sp = part(into, CFrame.new(0, yy - h_ / 2 + 0.8, mz - 0.6) * CFrame.Angles(rad(-8), 0, 0), V3(w_, h_, 0.15), o.sail and hex(o.sail) or (o.torn and hex("d6ccb0") or SAIL), Enum.Material.Fabric)
			if o.emblem and row == 1 then -- Controllers/SailCloth paints it (e.g. MarineFlag = anchor + star)
				sp:SetAttribute("Emblem", o.emblem)
				CollectionService:AddTag(sp, "IslandFlag")
			end
			if o.torn then
				part(into, CFrame.new(3, yy - h_ / 2 + 0.2, mz - 0.75) * CFrame.Angles(0, 0, rad(35)), V3(3.5, 3.5, 0.2), hex("2a2a2a"), Enum.Material.Fabric)
			end
		end
	end
	-- fore mast (whole)
	cyl(m, CFrame.new(0, 15, -9), 30, 1.1, DARKWOOD, W)
	sails(m, -9, 30)
	rig(-9, 25.5, m)
	-- main mast: stub to the break point + a top piece on a hinge
	local BREAK = 13
	cyl(m, CFrame.new(0, BREAK / 2, 5), BREAK, 1.1, DARKWOOD, W)
	rig(5, BREAK, m)
	-- its PrimaryPart is the spar, so top:PivotTo always uses the spar (a nested model's own pivot would go stale)
	local top = newModel(m, "MastTop")
	top.PrimaryPart = cyl(top, CFrame.new(0, BREAK + (34 - BREAK) / 2, 5), 34 - BREAK, 1.1, DARKWOOD, W)
	sails(top, 5, 34)
	local splinters = newModel(m, "Splinters")
	local rnd = Random.new(7)
	for _ = 1, 5 do
		part(splinters, CFrame.new(rnd:NextNumber(-0.4, 0.4), BREAK + rnd:NextNumber(0, 1.2), 5 + rnd:NextNumber(-0.4, 0.4)) * CFrame.Angles(rad(rnd:NextNumber(-25, 25)), 0, rad(rnd:NextNumber(-25, 25))), V3(0.25, 1.6, 0.25), hex("c0a070"), W)
	end
	if o.flag then -- the navy flag on the fore mast top
		local fl = part(m, CFrame.new(2.8, 28.5, -9), V3(5, 3.2, 0.12), hex(o.flagColor or "2c468c"), Enum.Material.Fabric)
		fl:SetAttribute("Emblem", o.flag)
		CollectionService:AddTag(fl, "IslandFlag")
		if o.flagTorn then
			part(m, CFrame.new(4.6, 27.6, -9) * CFrame.Angles(0, 0, rad(30)), V3(2, 2, 0.16), hex("1a1e28"), Enum.Material.Fabric)
		end
	end
	pivotAt(m, CFrame.new())
	return m, top, splinters
end

function Build.wave(folder, o)
	local m = newModel(folder, "CutWave")
	local Ln = o.length or 40
	for i = 0, math.floor(Ln / 2) - 1 do
		local x = -Ln / 2 + i * 2
		for k = 0, 8 do
			local a = k / 8 * math.pi * 0.95
			local r = 7
			local y, z = math.sin(a) * r * 1.3, -math.cos(a) * r + r
			local foam = k >= 6
			local p = part(m, CFrame.new(x, y, z - r) * CFrame.Angles(-a, 0, 0), V3(2.2, 2.6, 2.6), foam and hex("d8f0f4") or hex("1a5a6a"), foam and Enum.Material.SmoothPlastic or Enum.Material.Glass)
			p.Transparency = foam and 0 or 0.15
		end
	end
	pivotAt(m, CFrame.new())
	return m
end

-- cutscenes v3 (owner 12 Dec): animated sea props (Controllers/CutsceneSea). Each returns its model; its per-frame
-- placer goes in PropAnim[model] and runs after the prop is pivoted (updateProps)
local PropAnim = setmetatable({}, { __mode = "k" })
function Build.wavewall(folder, o)
	local m, upd = SeaFX.Wave(folder, o)
	PropAnim[m] = upd
	return m
end
function Build.rays(folder, o)
	local m, upd = SeaFX.Rays(folder, o)
	PropAnim[m] = upd
	return m
end
function Build.surf(folder, o)
	local m, upd = SeaFX.Surf(folder, o)
	PropAnim[m] = upd
	return m
end

function Build.pendant(folder)
	local m = newModel(folder, "CutPendant")
	local GOLD = hex("e0b040")
	cyl(m, CFrame.Angles(rad(90), 0, 0), 0.12, 0.9, GOLD, Enum.Material.Metal)
	cyl(m, CFrame.new(0, 0, -0.05) * CFrame.Angles(rad(90), 0, 0), 0.05, 0.72, hex("f4ecd0"))
	local needle = part(m, CFrame.new(0, 0.1, -0.09), V3(0.07, 0.5, 0.03), hex("c03020"), Enum.Material.Neon)
	New("PointLight", { Color = hex("ff7050"), Range = 6, Brightness = 1.5, Parent = needle })
	part(m, CFrame.new(0, -0.1, -0.09), V3(0.07, 0.3, 0.03), hex("303030"))
	for k = 0, 7 do
		part(m, CFrame.new(math.sin(k * 0.5) * 0.15, 0.5 + k * 0.22, 0), V3(0.08, 0.16, 0.08), GOLD, Enum.Material.Metal)
	end
	pivotAt(m, CFrame.new())
	return m
end

function Build.lantern(folder)
	local m = newModel(folder, "CutLantern")
	local IRON = hex("2c2a28")
	part(m, CFrame.new(0, 0, 0), V3(0.55, 0.7, 0.55), hex("ffcf6e"), Enum.Material.Neon).Transparency = 0.1
	part(m, CFrame.new(0, 0.42, 0), V3(0.7, 0.14, 0.7), IRON, Enum.Material.Metal)
	part(m, CFrame.new(0, -0.42, 0), V3(0.7, 0.14, 0.7), IRON, Enum.Material.Metal)
	part(m, CFrame.new(0, 0.7, 0), V3(0.1, 0.45, 0.1), IRON, Enum.Material.Metal)
	New("PointLight", { Color = hex("ffbe6e"), Range = 16, Brightness = 2.2, Shadows = true, Parent = m:GetChildren()[1] })
	pivotAt(m, CFrame.new(0, 0.9, 0)) -- the handle
	return m
end

function Build.gull(folder)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local pets = assets and assets:FindFirstChild("Pets")
	local src = pets and pets:FindFirstChild("Gull_1")
	if src then
		local m = src:Clone()
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CanQuery = true, false, false
			elseif d:IsA("Script") or d:IsA("LocalScript") then
				d:Destroy()
			end
		end
		m.Parent = folder
		local _, size0 = m:GetBoundingBox()
		if size0.Y > 0 then -- the pet model is big: a beach gull stands about 1.4 studs tall (storyboard)
			pcall(m.ScaleTo, m, m:GetScale() * 1.4 / size0.Y)
		end
		local cf, size = m:GetBoundingBox()
		pivotAt(m, CFrame.new(cf.Position - V3(0, size.Y / 2, 0)) * cf.Rotation)
		return m
	end
	local m = newModel(folder, "CutGull")
	part(m, CFrame.new(0, 0.8, 0), V3(0.7, 0.6, 1.2), hex("f2f2ee"))
	part(m, CFrame.new(0, 1.25, -0.6), V3(0.5, 0.5, 0.5), hex("f2f2ee"))
	part(m, CFrame.new(0, 1.2, -0.95), V3(0.14, 0.12, 0.35), hex("f0b030"))
	for _, s in ipairs({ -1, 1 }) do
		part(m, CFrame.new(s * 0.42, 0.9, 0.1), V3(0.12, 0.4, 0.9), hex("9aa4ac"))
		part(m, CFrame.new(s * 0.18, 0.25, 0), V3(0.08, 0.5, 0.08), hex("f0b030"))
	end
	pivotAt(m, CFrame.new())
	return m
end

-- ===== C2 props =====
-- a flagpole (the island's own one is hidden while ours raises the flag); pivot at its foot. cutscenes v3 (owner:
-- "use that same flag in the game world"): built like World/Kit.Flag x WorldScale 1.5 (a 0.75 white metal post, a
-- 1.35 gold ball), so the pole in the cutscene IS the academy's pole
function Build.flagpole(folder, o)
	local m = newModel(folder, "CutFlagpole")
	local h, w = o.pole or 27, o.r or 0.75
	part(m, CFrame.new(0, h / 2, 0), V3(w, h, w), hex("e6e6ec"), Enum.Material.Metal)
	part(m, CFrame.new(0, h + 0.45, 0), V3(1.35, 1.35, 1.35), hex("ffd23c"), Enum.Material.Metal, Enum.PartType.Ball)
	pivotAt(m, CFrame.new())
	return m
end

-- the cloth on its rope: pivot at the top corner by the pole, it flies along +X. Controllers/SailCloth paints the
-- emblem on parts tagged IslandFlag (Emblem = a SailArt.Island id)
function Build.flag(folder, o)
	local m = newModel(folder, "CutFlag")
	local w, h = o.w or 6, o.h or 4
	-- the academy flag's cloth (Kit.Flag Marine blue 3c6edc); World/FlagDress gives the world's Marine-blue flags the
	-- same MarineFlag emblem
	local cloth = part(m, CFrame.new(w / 2 + 0.3, -h / 2, 0), V3(w, h, 0.15), hex(o.color or "3c6edc"), Enum.Material.Fabric)
	cloth:SetAttribute("Emblem", o.emblem or "MarineFlag")
	CollectionService:AddTag(cloth, "IslandFlag")
	pivotAt(m, CFrame.new())
	-- the sea breeze: the cloth swings on its rope and the free end lifts and drops (two slow sines, never still)
	PropAnim[m] = function(fq, cf)
		local sw = math.sin(fq * 0.21) * 9 + math.sin(fq * 0.53 + 1.1) * 4
		local lift = math.sin(fq * 0.37 + 0.4) * 3
		cloth.CFrame = cf * CFrame.Angles(0, rad(sw), rad(lift)) * CFrame.new(w / 2 + 0.3, -h / 2, 0)
	end
	return m
end

-- hand props: pivot = the grip, they point along the hand's -Z (forward out of the fist)
function Build.baton(folder)
	local m = newModel(folder, "CutBaton")
	cyl(m, CFrame.new(0, 0, -1.1) * CFrame.Angles(rad(90), 0, 0), 2.8, 0.28, hex("4a3424"), Enum.Material.Wood)
	cyl(m, CFrame.new(0, 0, 0.15) * CFrame.Angles(rad(90), 0, 0), 0.5, 0.34, hex("c8c8d0"), Enum.Material.Metal)
	pivotAt(m, CFrame.new())
	return m
end

function Build.bugle(folder)
	local m = newModel(folder, "CutBugle")
	local BRASS = hex("d8a840")
	cyl(m, CFrame.new(0, 0.15, -0.6) * CFrame.Angles(rad(90), 0, 0), 1.6, 0.16, BRASS, Enum.Material.Metal)
	cyl(m, CFrame.new(0, 0.15, -1.55) * CFrame.Angles(rad(90), 0, 0), 0.4, 0.55, BRASS, Enum.Material.Metal)
	cyl(m, CFrame.new(0, -0.15, -0.5) * CFrame.Angles(rad(90), 0, 0), 1.0, 0.12, BRASS, Enum.Material.Metal)
	pivotAt(m, CFrame.new())
	return m
end

function Build.stamp(folder)
	local m = newModel(folder, "CutStamp")
	cyl(m, CFrame.new(0, -0.1, 0), 0.6, 0.3, hex("5a3a26"), Enum.Material.Wood)
	cyl(m, CFrame.new(0, -0.55, 0), 0.35, 0.7, hex("b8322a"))
	pivotAt(m, CFrame.new())
	return m
end

function Build.envelope(folder)
	local m = newModel(folder, "CutEnvelope")
	part(m, CFrame.new(), V3(1.3, 0.06, 0.85), hex("f2e8cc"), Enum.Material.Fabric)
	part(m, CFrame.new(0, 0.05, 0.05) * CFrame.Angles(0, rad(45), 0), V3(0.55, 0.04, 0.55), hex("e6dab8"), Enum.Material.Fabric)
	cyl(m, CFrame.new(0, 0.07, 0.12), 0.05, 0.3, hex("b8322a"))
	pivotAt(m, CFrame.new())
	return m
end

-- a plain table, top at y 2.75; pivot on the floor under its middle
function Build.table(folder, o)
	local m = newModel(folder, "CutTable")
	local w, d = o.w or 5, o.d or 3
	part(m, CFrame.new(0, 2.6, 0), V3(w, 0.3, d), hex(o.wood or "6a4a30"), Enum.Material.WoodPlanks)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			part(m, CFrame.new(sx * (w / 2 - 0.3), 1.225, sz * (d / 2 - 0.3)), V3(0.3, 2.45, 0.3), hex("4a3220"), Enum.Material.Wood)
		end
	end
	pivotAt(m, CFrame.new())
	return m
end

-- the Registrar's desk: orders envelope, wax pot + candle, ink, papers
function Build.desk_items(folder)
	local m = newModel(folder, "CutDesk")
	part(m, CFrame.new(-1.2, 0.04, 0.2) * CFrame.Angles(0, rad(8), 0), V3(1.4, 0.06, 1.0), hex("f4f0e4"), Enum.Material.Fabric)
	part(m, CFrame.new(-1.3, 0.1, 0.1) * CFrame.Angles(0, rad(-6), 0), V3(1.3, 0.06, 0.9), hex("ece4d0"), Enum.Material.Fabric)
	cyl(m, CFrame.new(1.4, 0.2, -0.2), 0.4, 0.55, hex("3a3a40"), Enum.Material.Metal)
	cyl(m, CFrame.new(1.4, 0.42, -0.2), 0.08, 0.4, hex("b8322a"))
	cyl(m, CFrame.new(1.9, 0.35, 0.3), 0.7, 0.18, hex("f4ecd0"))
	local flame = part(m, CFrame.new(1.9, 0.8, 0.3), V3(0.12, 0.22, 0.12), hex("ffc860"), Enum.Material.Neon)
	New("PointLight", { Color = hex("ffbe6e"), Range = 6, Brightness = 1, Parent = flame })
	cyl(m, CFrame.new(-0.2, 0.15, -0.6), 0.3, 0.3, hex("1a1a22"), Enum.Material.Glass)
	pivotAt(m, CFrame.new())
	return m
end

-- the wax seal pressed on the envelope (shown from the stamp's impact frame)
function Build.seal(folder)
	local m = newModel(folder, "CutSeal")
	cyl(m, CFrame.new(), 0.08, 0.42, hex("a82820"))
	part(m, CFrame.new(0, 0.05, 0), V3(0.08, 0.02, 0.24), hex("e0b040"), Enum.Material.Metal)
	part(m, CFrame.new(0, 0.05, 0.08), V3(0.2, 0.02, 0.06), hex("e0b040"), Enum.Material.Metal)
	pivotAt(m, CFrame.new())
	return m
end

-- ===== C2 Bounty Hunter props =====
-- a sea cave tunnel along -Z from its mouth (pivot at the mouth, sea level): rock walls, a rough roof, lanterns
function Build.sea_cave(folder, o)
	local m = newModel(folder, "CutCave")
	local L = o.length or 64
	local rnd = Random.new(5)
	local ROCK = Enum.Material.Rock
	for z = 0, L, 8 do
		for _, sx in ipairs({ -1, 1 }) do
			local w = rnd:NextNumber(3, 5)
			part(m, CFrame.new(sx * (10.5 + w / 2), 4, -z - 4) * CFrame.Angles(0, 0, rad(sx * rnd:NextNumber(4, 10))), V3(w, 18, 8.4), hex("3a342e"), ROCK)
			part(m, CFrame.new(sx * 7.5, 13.5, -z - 4) * CFrame.Angles(0, 0, rad(sx * -32)), V3(9, 3, 8.4), hex("2e2a26"), ROCK)
		end
		part(m, CFrame.new(rnd:NextNumber(-1, 1), 16, -z - 4), V3(8, 2.5, 8.4), hex("2a2622"), ROCK)
		if rnd:NextNumber() > 0.4 then -- a hanging drip stone
			part(m, CFrame.new(rnd:NextNumber(-5, 5), 13.6, -z - rnd:NextNumber(1, 7)), V3(0.8, rnd:NextNumber(1.5, 3), 0.8), hex("4a443c"), ROCK)
		end
	end
	for i = 0, math.floor(L / 12) do -- lanterns on the walls, left / right in turn
		local sx = (i % 2 == 0) and -1 or 1
		local lm = Build.lantern(m)
		lm:PivotTo(CFrame.new(sx * 9, 5.2, -4 - i * 12))
		part(m, CFrame.new(sx * 9.6, 5.6, -4 - i * 12), V3(1.4, 0.2, 0.2), hex("2c2a28"), Enum.Material.Metal)
	end
	local glow = part(m, CFrame.new(0, 6, -L - 6), V3(18, 12, 0.5), hex("ffb070"), Enum.Material.Neon) -- the haven's light at the far end
	glow.Transparency = 0.35
	New("SurfaceLight", { Face = Enum.NormalId.Back, Range = 40, Brightness = 2, Color = hex("ffa860"), Parent = glow })
	pivotAt(m, CFrame.new())
	return m
end

-- a rowboat: bow toward -Z, pivot at the waterline in its middle
function Build.rowboat(folder, o)
	local m = newModel(folder, "CutRowboat")
	local W = Enum.Material.WoodPlanks
	local hull = hex(o.hull or "6a4a30")
	part(m, CFrame.new(0, -0.35, 0), V3(2.6, 0.3, 7), hull, W)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, CFrame.new(sx * 1.35, 0.15, 0), V3(0.25, 1.0, 7), hull, W)
	end
	part(m, CFrame.new(0, 0.15, -3.6) * CFrame.Angles(0, rad(45), 0), V3(1.9, 1.0, 1.9), hull, W)
	part(m, CFrame.new(0, 0.15, 3.45), V3(2.7, 1.0, 0.25), hull, W)
	for _, z in ipairs({ -1.4, 1.2 }) do
		part(m, CFrame.new(0, 0.2, z), V3(2.5, 0.2, 0.7), hex("8a6a4a"), W)
	end
	for _, sx in ipairs({ -1, 1 }) do -- oars in the locks (cutscenes v3: driven by the rower's hands, see rowOars)
		local oar = part(m, CFrame.new(sx * 2.4, 0.3, 0.6) * CFrame.Angles(0, rad(sx * 70), rad(sx * -12)), V3(0.18, 0.18, 4.4), hex("9a7a52"), Enum.Material.Wood)
		oar.Name = sx < 0 and "OarL" or "OarR"
		local blade = part(m, oar.CFrame * CFrame.new(0, 0, -2.0), V3(0.5, 0.08, 1.1), hex("8a6a44"), Enum.Material.Wood)
		blade.Name = sx < 0 and "BladeL" or "BladeR"
		part(m, CFrame.new(sx * 1.35, 0.72, 0.6), V3(0.22, 0.25, 0.22), hex("3a3a40"), Enum.Material.Metal) -- the oarlock
	end
	if o.lantern then
		cyl(m, CFrame.new(0, 1.4, -2.6), 2.4, 0.16, hex("3a2a1c"), Enum.Material.Wood)
		local lm = Build.lantern(m)
		lm:PivotTo(CFrame.new(0, 2.6, -2.6)) -- run 4: at the bow (at the stern it blew out the rower)
	end
	pivotAt(m, CFrame.new())
	return m
end

-- a WANTED poster drawn on a part's front (-Z) face. opt: face = captain | red, dark = a shadowed future target,
-- amount, text (a name line). cutscenes v3 (owner: "the wanted poster needs real detail: paper, a picture, name and
-- bounty; its target should be a boss that exists on the map"): aged paper (yellowed edges, stains, a torn corner,
-- a nail), WANTED / DEAD OR ALIVE, a framed portrait, the name, BOUNTY + the sum in Doubloons. opt.target = a
-- monster id: its real model (UI.MonsterModel, the boss kit when loaded) photographed head-and-shoulders in sepia,
-- named from Config/Monsters. slice = { i, n }: this part shows strip i (0-based, top first) of n of the same sheet.
local MonstersCfg = require(Shared.Config.Monsters)
-- the model a poster photographs: "hero" = a still copy of the local player's character (the Outlaw's own WANTED
-- poster), else a monster id
local function portraitModel(target)
	if target ~= "hero" then
		return UI.MonsterModel(target)
	end
	local ch = Players.LocalPlayer.Character
	if not ch then
		return nil
	end
	local was = ch.Archivable
	ch.Archivable = true
	local m = ch:Clone()
	ch.Archivable = was
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	return m
end
local function posterGui(p, o, slice)
	local gui = New("SurfaceGui", { Face = Enum.NormalId.Front, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = 40,
		LightInfluence = 1, Parent = p })
	local i, n = slice and slice[1] or 0, slice and slice[2] or 1
	local canvas = New("Frame", { BackgroundColor3 = hex(o.paper or "efe0bc"), BorderSizePixel = 0, Size = UDim2.fromScale(1, n),
		Position = UDim2.fromScale(0, -i), Parent = gui })
	New("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, hex("d8c090")), ColorSequenceKeypoint.new(0.12, hex("f2e4c2")),
		ColorSequenceKeypoint.new(0.85, hex("eadab2")), ColorSequenceKeypoint.new(1, hex("c8a874")) }), Parent = canvas })
	local inner = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.93), Parent = canvas })
	New("UIStroke", { Color = hex("6a4a2a"), Thickness = 2, Transparency = 0.25, Parent = inner }) -- the printed border
	local function t(text, y, h, color, x, w, font)
		return New("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(w or 1, h), Position = UDim2.fromScale(x or 0, y), Text = text,
			FontFace = font or FRED, TextScaled = true, TextColor3 = color or hex("3a2414"), Parent = canvas })
	end
	t("WANTED", 0.035, 0.13)
	t("DEAD OR ALIVE", 0.165, 0.045, hex("5a3a20"), 0.2, 0.6)
	local frame = New("Frame", { BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.22),
		Size = UDim2.fromScale(0.68, 0.43), BackgroundColor3 = o.dark and hex("1a1614") or hex("d8c098"), Parent = canvas })
	New("UIStroke", { Color = hex("3a2414"), Thickness = 3, Parent = frame })
	local def = o.target and MonstersCfg[o.target]
	local photo = false
	if (def or o.target == "hero") and not o.dark then -- the real boss (or you), sepia, head and shoulders
		local ok, m = pcall(portraitModel, o.target)
		if ok and m then
			local vp = New("ViewportFrame", { BackgroundColor3 = hex("cdb58c"), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
				Ambient = Color3.fromRGB(150, 120, 90), LightColor = Color3.fromRGB(255, 230, 190), LightDirection = Vector3.new(-0.5, -0.8, -0.6),
				ImageColor3 = Color3.fromRGB(235, 205, 160), Parent = frame })
			m:PivotTo(CFrame.new())
			m.Parent = vp
			local box, ext = m:GetBoundingBox()
			local cam = Instance.new("Camera")
			cam.FieldOfView = 26
			local head = box.Position + Vector3.new(0, ext.Y * 0.3, 0)
			local dist = ext.X * 0.95 / math.tan(math.rad(13))
			cam.CFrame = CFrame.lookAt(head + Vector3.new(dist * 0.18, ext.Y * 0.04, -dist), head)
			cam.Parent = vp
			vp.CurrentCamera = cam
			photo = true
		end
	end
	if o.dark then
		t("?", 0.3, 0.26, hex("8a7a60"))
	elseif not photo then
		local skin = o.face == "red" and hex("c8906c") or hex("e0b088")
		local f = New("Frame", { BorderSizePixel = 0, Position = UDim2.fromScale(0.2, 0.22), Size = UDim2.fromScale(0.6, 0.7), BackgroundColor3 = skin, Parent = frame })
		New("Frame", { BorderSizePixel = 0, Position = UDim2.fromScale(-0.05, -0.12), Size = UDim2.fromScale(1.1, 0.3),
			BackgroundColor3 = o.face == "red" and hex("b02a24") or hex("2a2420"), Parent = f }) -- bandana / hat
		for _, x in ipairs({ 0.18, 0.62 }) do
			New("Frame", { BorderSizePixel = 0, Position = UDim2.fromScale(x, 0.36), Size = UDim2.fromScale(0.2, 0.14), BackgroundColor3 = hex("1a1614"), Parent = f })
		end
		New("Frame", { BorderSizePixel = 0, Position = UDim2.fromScale(0.25, 0.7), Size = UDim2.fromScale(0.5, 0.08), BackgroundColor3 = hex("5a2a20"), Parent = f })
	end
	local name = o.text or (def and string.upper(def.name)) or (o.target == "hero" and string.upper(Players.LocalPlayer.DisplayName))
	if name then
		t(name, 0.67, 0.07)
	end
	t("BOUNTY", 0.745, 0.04, hex("5a3a20"), 0.3, 0.4)
	t(o.amount or "???", 0.78, 0.12, hex("7a1e14"))
	t("DOUBLOONS", 0.9, 0.035, hex("5a3a20"), 0.3, 0.4)
	-- age: coffee-brown stains, a torn corner, the nail it hangs from
	local rnd = Random.new(#(name or "") * 7 + #(o.amount or ""))
	for _ = 1, 3 do
		local d = rnd:NextNumber(0.08, 0.2)
		local st = New("Frame", { BorderSizePixel = 0, BackgroundColor3 = hex("8a6438"), BackgroundTransparency = rnd:NextNumber(0.82, 0.9),
			Position = UDim2.fromScale(rnd:NextNumber(0.02, 0.85), rnd:NextNumber(0.05, 0.9)), Size = UDim2.fromScale(d, d * 0.75), Parent = canvas })
		New("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = st })
	end
	local tear = New("Frame", { BorderSizePixel = 0, BackgroundColor3 = hex("2a1e14"), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45,
		Position = UDim2.fromScale(1, 1), Size = UDim2.fromScale(0.16, 0.12), Parent = canvas })
	tear.BackgroundTransparency = 0.6
	if o.nail ~= false then
		local nail = New("Frame", { BorderSizePixel = 0, BackgroundColor3 = hex("4a4a50"), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.018), Size = UDim2.fromScale(0.05, 0.0375), Parent = canvas })
		New("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = nail })
	end
	if o.seal then -- the Navy's anchor seal, bottom right
		local sl = New("Frame", { BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.84, 0.88),
			Size = UDim2.fromScale(0.22, 0.165), BackgroundColor3 = hex("2c468c"), Parent = canvas })
		New("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = sl })
		New("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "M", FontFace = FRED, TextScaled = true,
			TextColor3 = hex("e8e0c0"), Parent = sl })
	end
	return gui
end

-- cutscenes v3 (owner: "when the poster is pulled off the wall and carried, it moves like paper: flutter, bend"):
-- a sheet = PAPER_N strips hinged along their edges under a root at the top edge. Flat while it hangs still; once
-- it moves it bends back against the air and ripples (a wave running down the sheet), more the faster it goes.
-- Anchored (a prop): strips are placed from the root each frame. Held (welded to a hand): the hold code gives every
-- strip a Weld GVPaperWeld from the root and the bend writes Weld.C0.
local PAPER_N = 5
local function paperSheet(m, rootCF, w, h, o)
	local root = part(m, rootCF, V3(0.1, 0.1, 0.1), Color3.new(1, 1, 1))
	root.Transparency = 1
	root.Name = "PaperRoot"
	local sh = h / PAPER_N
	local strips = {}
	for i = 1, PAPER_N do
		local sp = part(m, rootCF * CFrame.new(0, -(i - 0.5) * sh, 0), V3(w, sh + 0.015, o.thick or 0.04), hex(o.paper or "efe0bc"), Enum.Material.Fabric)
		sp:SetAttribute("GVPaperStrip", i)
		posterGui(sp, o, { i - 1, PAPER_N })
		strips[i] = sp
	end
	local last, speed = nil, 0
	return function(fq)
		local pos = root.Position
		if last then
			local d = (pos - last.p).Magnitude / math.max(1e-3, fq - last.f)
			if fq > last.f then
				speed += (math.clamp(d / 0.3, 0, 1) - speed) * 0.25 -- 0.3 studs / frame (7 studs/s) = full flutter
			end
		end
		last = { p = pos, f = fq }
		local amp = (o.held and 0.35 or 0) + speed
		local cur = CFrame.new()
		for i, sp in ipairs(strips) do
			local k = i / PAPER_N
			local a = amp * (6 * k + (5 + 9 * amp) * math.sin(fq * (0.55 + 0.4 * amp) - i * 1.15) * k)
			cur = cur * CFrame.Angles(rad(a), 0, 0)
			local c = cur * CFrame.new(0, -sh / 2, 0)
			if root.Anchored then
				sp.CFrame = root.CFrame * c
			else
				local wd = sp:FindFirstChild("GVPaperWeld")
				if wd then
					wd.C0 = c
				end
			end
			cur = cur * CFrame.new(0, -sh, 0)
		end
	end
end

function Build.poster(folder, o)
	local m = newModel(folder, "CutPoster")
	local k = o.size or 1
	local w, h = 2.4 * k, 3.2 * k
	local bend = paperSheet(m, CFrame.new(0, h / 2, 0), w, h, o)
	pivotAt(m, CFrame.new())
	PropAnim[m] = function(fq)
		bend(fq)
	end
	return m
end

-- a poster held at its top edge (pivot = the grip); it bends and flutters as it is carried
function Build.poster_item(folder, o)
	local m = newModel(folder, "CutPosterItem")
	local ho = table.clone(o)
	ho.held, ho.nail = true, false
	local bend = paperSheet(m, CFrame.new(0, -0.9, -0.5) * CFrame.Angles(rad(-70), 0, rad(o.tilt or 10)) * CFrame.new(0, 1.05, 0), 1.6, 2.1, ho)
	pivotAt(m, CFrame.new())
	PropAnim[m] = function(fq)
		bend(fq)
	end
	return m
end

-- cutscenes v3 (owner: "the player carries a sack holding someone's head; keep it Roblox-safe: a tied sack with a
-- round bulge, no gore"): a coarse sack, the neck twisted and tied with rope (pivot = the knot, so it hangs from a
-- fist), one round head-sized bulge at the bottom, the cloth slack around it. Nothing shows through.
function Build.headsack(folder, o)
	local m = newModel(folder, "CutHeadsack")
	local c = hex(o.color or "9a845e")
	local dark = c:Lerp(Color3.new(0, 0, 0), 0.18)
	local F = Enum.Material.Fabric
	part(m, CFrame.new(0, 0.05, 0), V3(0.32, 0.32, 0.32), hex("6a5030"), F) -- the knot
	for k, a in ipairs({ -30, 30, 0 }) do -- rope ends
		part(m, CFrame.new(0.12 * (k - 2), 0.28, 0) * CFrame.Angles(0, 0, rad(a)), V3(0.08, 0.42, 0.08), hex("5a4026"), F)
	end
	part(m, CFrame.new(0, -0.2, 0), V3(0.4, 0.3, 0.38), dark, F) -- twisted neck
	part(m, CFrame.new(0, -0.42, 0), V3(0.62, 0.2, 0.58), c, F) -- gathers
	part(m, CFrame.new(0, -0.62, 0), V3(0.9, 0.24, 0.86), dark, F)
	-- the round bulge: a ball inside a loose sleeve of cloth
	part(m, CFrame.new(0, -1.35, 0), V3(1.42, 1.42, 1.42), c, F, Enum.PartType.Ball)
	part(m, CFrame.new(0, -1.05, 0), V3(1.25, 0.7, 1.2), c, F)
	part(m, CFrame.new(0.06, -1.95, 0.04), V3(1.05, 0.3, 1.0), dark, F) -- the sagging bottom
	part(m, CFrame.new(-0.55, -1.5, 0.3) * CFrame.Angles(0, 0, rad(18)), V3(0.3, 0.7, 0.5), dark, F) -- a fold
	pivotAt(m, CFrame.new())
	return m
end

-- the wanted board: a plank wall with a little roof; front = -Z, pivot at its foot
function Build.board(folder, o)
	local m = newModel(folder, "CutBoard")
	local w, h = o.w or 20, o.h or 10
	part(m, CFrame.new(0, 1 + h / 2, 0.3), V3(w, h, 0.5), hex("6a4a30"), Enum.Material.WoodPlanks)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, CFrame.new(sx * (w / 2 + 0.2), (h + 2) / 2, 0.3), V3(0.6, h + 2, 0.6), hex("4a3220"), Enum.Material.Wood)
	end
	part(m, CFrame.new(0, h + 1.9, 0) * CFrame.Angles(rad(-20), 0, 0), V3(w + 2, 0.3, 2.2), hex("3a2a1c"), Enum.Material.WoodPlanks)
	pivotAt(m, CFrame.new())
	return m
end

function Build.stool(folder)
	local m = newModel(folder, "CutStool")
	cyl(m, CFrame.new(0, 1.6, 0), 0.3, 1.6, hex("6a4a30"), Enum.Material.Wood)
	for _, a in ipairs({ 0, 120, 240 }) do
		part(m, CFrame.new(math.cos(rad(a)) * 0.5, 0.75, math.sin(rad(a)) * 0.5), V3(0.2, 1.5, 0.2), hex("4a3220"), Enum.Material.Wood)
	end
	pivotAt(m, CFrame.new())
	return m
end

-- coin stacks on a surface (pivot on it)
function Build.coins(folder, o)
	local m = newModel(folder, "CutCoins")
	local rnd = Random.new(3)
	for i = 1, o.stacks or 6 do
		local x, z = rnd:NextNumber(-0.9, 0.9), rnd:NextNumber(-0.5, 0.5)
		for k = 0, rnd:NextInteger(2, 6) - 1 do
			cyl(m, CFrame.new(x + rnd:NextNumber(-0.03, 0.03), 0.06 + k * 0.1, z), 0.09, 0.42, hex("e8b840"), Enum.Material.Metal)
		end
		if i % 2 == 0 then -- a loose coin
			cyl(m, CFrame.new(x + 0.4, 0.05, z - 0.3) * CFrame.Angles(0, 0, rad(8)), 0.08, 0.42, hex("e0b038"), Enum.Material.Metal)
		end
	end
	pivotAt(m, CFrame.new())
	return m
end

function Build.coinbag(folder)
	local m = newModel(folder, "CutCoinbag")
	part(m, CFrame.new(0, 0.5, 0), V3(1.2, 1.0, 1.1), hex("8a6a42"), Enum.Material.Fabric, Enum.PartType.Ball)
	part(m, CFrame.new(0, 1.1, 0), V3(0.5, 0.4, 0.5), hex("7a5a38"), Enum.Material.Fabric)
	cyl(m, CFrame.new(0, 0.95, 0), 0.12, 0.62, hex("4a3020"), Enum.Material.Fabric)
	pivotAt(m, CFrame.new())
	return m
end

function Build.hammer(folder)
	local m = newModel(folder, "CutHammer")
	cyl(m, CFrame.new(0, 0, -0.5) * CFrame.Angles(rad(90), 0, 0), 1.6, 0.18, hex("6a4a30"), Enum.Material.Wood)
	part(m, CFrame.new(0, 0, -1.3), V3(0.3, 0.7, 0.3), hex("5a5a60"), Enum.Material.Metal)
	pivotAt(m, CFrame.new())
	return m
end

function Build.debris(folder, o)
	local m = newModel(folder, "CutDebris")
	local rnd = Random.new(o.seed or 2)
	for _ = 1, o.n or 6 do
		part(m, CFrame.new(rnd:NextNumber(-5, 5), 0.2, rnd:NextNumber(-5, 5)) * CFrame.Angles(0, rad(rnd:NextNumber(0, 180)), rad(rnd:NextNumber(-8, 8))), V3(0.9, 0.3, rnd:NextNumber(3, 6)), hex("8a6a4a"), Enum.Material.WoodPlanks)
	end
	cyl(m, CFrame.new(3, 0.9, -3) * CFrame.Angles(rad(90), rad(30), 0), 2.0, 1.8, hex("7a5638"), Enum.Material.Wood)
	part(m, CFrame.new(-4, 0.8, 3) * CFrame.Angles(rad(10), rad(30), rad(5)), V3(1.6, 1.6, 1.6), hex("9a7a52"), Enum.Material.WoodPlanks)
	pivotAt(m, CFrame.new())
	return m
end

-- ===== C2 Outlaw props (Plan-OriginCutscenes 2.4) =====
-- the prison hold of the Marine ship: a closed timber room (the set floats high above the sea, so no sky leaks in),
-- a barred cell across it at z -3 (the cell = +z side), straw, a bench, ribs. Pivot on the floor in the middle.
-- o.door = false leaves the door gap open (the door is its own prop: cell_door)
function Build.cell(folder)
	local m = newModel(folder, "CutCell")
	local PL, DARK, RIB = Enum.Material.WoodPlanks, hex("2e2218"), hex("4a3624")
	local X0, X1, Z0, Z1, H = -8, 8, -16, 8, 9
	part(m, CFrame.new(0, -0.25, (Z0 + Z1) / 2), V3(X1 - X0, 0.5, Z1 - Z0), hex("5a4430"), PL)
	part(m, CFrame.new(0, H + 0.25, (Z0 + Z1) / 2), V3(X1 - X0, 0.5, Z1 - Z0), DARK, PL)
	for _, sx in ipairs({ -1, 1 }) do -- the hull sides lean in a little
		part(m, CFrame.new(sx * (X1 + 0.25), H / 2, (Z0 + Z1) / 2) * CFrame.Angles(0, 0, rad(sx * 4)), V3(0.5, H + 1, Z1 - Z0), hex("3e2e20"), PL)
	end
	part(m, CFrame.new(0, H / 2, Z1 + 0.25), V3(X1 - X0, H, 0.5), hex("3a2a1c"), PL)
	part(m, CFrame.new(0, H / 2, Z0 - 0.25), V3(X1 - X0, H, 0.5), hex("3a2a1c"), PL)
	for z = Z0 + 2, Z1 - 1, 4 do -- ribs + ceiling beams
		for _, sx in ipairs({ -1, 1 }) do
			part(m, CFrame.new(sx * (X1 - 0.3), H / 2, z), V3(0.6, H, 0.7), RIB, Enum.Material.Wood)
		end
		part(m, CFrame.new(0, H - 0.3, z), V3(X1 - X0, 0.6, 0.7), RIB, Enum.Material.Wood)
	end
	-- the bars: posts along z = -3, a door gap x -1.6..1.6
	local IRON = hex("3a3a40")
	for x = X0 + 0.8, X1 - 0.8, 0.9 do
		if math.abs(x) > 1.7 then
			part(m, CFrame.new(x, H / 2, -3), V3(0.22, H, 0.22), IRON, Enum.Material.Metal)
		end
	end
	for _, y in ipairs({ 0.4, 4.2, H - 0.6 }) do
		part(m, CFrame.new(-4.85, y, -3), V3(6.3, 0.3, 0.3), IRON, Enum.Material.Metal)
		part(m, CFrame.new(4.85, y, -3), V3(6.3, 0.3, 0.3), IRON, Enum.Material.Metal)
	end
	part(m, CFrame.new(0, H - 0.6, -3), V3(3.4, 0.3, 0.3), IRON, Enum.Material.Metal)
	-- inside the cell: straw, a bench, chains on the back wall
	local rnd = Random.new(4)
	for _ = 1, 14 do
		part(m, CFrame.new(rnd:NextNumber(-6, 6), 0.06, rnd:NextNumber(-1.5, 6.5)) * CFrame.Angles(0, rad(rnd:NextNumber(0, 180)), 0), V3(rnd:NextNumber(1, 2.4), 0.1, 0.12), hex("c8a860"), Enum.Material.Grass)
	end
	part(m, CFrame.new(0, 1.0, 6.6), V3(9, 0.3, 1.6), hex("5a4430"), PL)
	for _, x in ipairs({ -0.6, 2.4 }) do -- a chain hanging from a ring above where the hero sits
		part(m, CFrame.new(x, 4.6, 7.7), V3(0.5, 0.5, 0.2), IRON, Enum.Material.Metal)
		for k = 0, 8 do
			part(m, CFrame.new(x, 4.3 - k * 0.32, 7.6) * CFrame.Angles(0, rad((k % 2) * 90), 0), V3(0.24, 0.34, 0.08), IRON, Enum.Material.Metal)
		end
	end
	-- a porthole in the hull side: storm-blue glow
	local ph = part(m, CFrame.new(X1 - 0.05, 5.4, -9) * CFrame.Angles(0, 0, rad(90)), V3(0.2, 1.4, 1.4), hex("4a6a9a"), Enum.Material.Neon, Enum.PartType.Cylinder)
	ph.Transparency = 0.3
	-- warm lamp light in front of the cell (the lantern prop hangs there)
	local lamp = part(m, CFrame.new(3, 6.2, -6), V3(0.2, 0.2, 0.2), hex("ffffff"))
	lamp.Transparency = 1
	New("PointLight", { Color = hex("ffb060"), Range = 20, Brightness = 1.6, Parent = lamp })
	pivotAt(m, CFrame.new())
	return m
end

-- the cell door (bars on a frame): pivot = its hinge foot at x -1.6; o.open swings it out 100 degrees
function Build.cell_door(folder)
	local m = newModel(folder, "CutCellDoor")
	local IRON = hex("3a3a40")
	for x = 0.4, 2.9, 0.83 do
		part(m, CFrame.new(x, 4.2, 0), V3(0.22, 7.8, 0.22), IRON, Enum.Material.Metal)
	end
	for _, y in ipairs({ 0.5, 4.2, 7.9 }) do
		part(m, CFrame.new(1.6, y, 0), V3(3.2, 0.3, 0.3), IRON, Enum.Material.Metal)
	end
	part(m, CFrame.new(2.9, 4.4, -0.25), V3(0.4, 0.7, 0.3), hex("5a5048"), Enum.Material.Metal) -- the lock
	pivotAt(m, CFrame.new())
	return m
end

-- iron cuffs on both wrists, worn by the hero as hand props (one per hand)
function Build.shackle(folder)
	local m = newModel(folder, "CutShackle")
	cyl(m, CFrame.new(0, 0.55, 0), 0.4, 0.75, hex("4a4a50"), Enum.Material.Metal)
	for k = 1, 3 do
		part(m, CFrame.new(0.2 * k, 0.55 - k * 0.18, 0) * CFrame.Angles(0, 0, rad(30 + k * 20)), V3(0.12, 0.3, 0.1), hex("4a4a50"), Enum.Material.Metal)
	end
	pivotAt(m, CFrame.new())
	return m
end

function Build.keyring(folder)
	local m = newModel(folder, "CutKeyring")
	local BRASS = hex("c8a040")
	cyl(m, CFrame.new(0, 0.03, 0), 0.06, 0.6, BRASS, Enum.Material.Metal)
	for k = 0, 2 do
		local a = rad(-30 + k * 35)
		part(m, CFrame.new(math.cos(a) * 0.6, 0.04, math.sin(a) * 0.6) * CFrame.Angles(0, -a, 0), V3(0.7, 0.06, 0.12), BRASS, Enum.Material.Metal)
	end
	pivotAt(m, CFrame.new())
	return m
end

-- a weathered post (pivot at its foot)
function Build.post(folder)
	local m = newModel(folder, "CutPost")
	part(m, CFrame.new(0, 3.5, 0), V3(1.1, 7, 1.1), hex("5a4430"), Enum.Material.Wood)
	part(m, CFrame.new(0, 6.0, -0.4), V3(2.4, 0.4, 0.4), hex("4a3624"), Enum.Material.Wood)
	pivotAt(m, CFrame.new())
	return m
end

function Build.paper_ball(folder)
	local m = newModel(folder, "CutPaperBall")
	part(m, CFrame.new(), V3(0.55, 0.5, 0.5), hex("d8c8a0"), Enum.Material.Fabric, Enum.PartType.Ball)
	part(m, CFrame.new(0.12, 0.1, 0.1) * CFrame.Angles(rad(30), rad(20), 0), V3(0.3, 0.3, 0.06), hex("c8b890"), Enum.Material.Fabric)
	pivotAt(m, CFrame.new())
	return m
end

-- a wet rock to stand on (pivot = its top)
function Build.rock(folder, o)
	local m = newModel(folder, "CutRock")
	local s = o.size or 6
	local rnd = Random.new(o.seed or 11)
	for i = 1, 5 do
		local w = s * rnd:NextNumber(0.5, 0.9)
		part(m, CFrame.new(rnd:NextNumber(-s, s) * 0.25, -s * 0.35 - i * 0.2, rnd:NextNumber(-s, s) * 0.25) * CFrame.Angles(rad(rnd:NextNumber(-12, 12)), rad(rnd:NextNumber(0, 90)), rad(rnd:NextNumber(-12, 12))),
			V3(w, s * 0.75, w * 0.9), hex("4a4a4e"):Lerp(hex("2e3a3a"), rnd:NextNumber()), Enum.Material.Slate)
	end
	pivotAt(m, CFrame.new())
	return m
end

-- the haven across the reef at night: shacks with lit windows + the skull flag (pivot on the ground in the middle)
function Build.town_lights(folder, o)
	local m = newModel(folder, "CutTownLights")
	local rnd = Random.new(o.seed or 8)
	for i = 1, o.n or 9 do
		local x, z = (i - 5) * 7 + rnd:NextNumber(-2, 2), rnd:NextNumber(-6, 6)
		local w, h = rnd:NextNumber(5, 8), rnd:NextNumber(5, 9)
		part(m, CFrame.new(x, h / 2 + rnd:NextNumber(0, 3), z), V3(w, h, w * 0.8), hex("2a2420"), Enum.Material.WoodPlanks)
		for k = 1, rnd:NextInteger(1, 3) do
			local win = part(m, CFrame.new(x + rnd:NextNumber(-w / 3, w / 3), rnd:NextNumber(2, h - 1), z - w * 0.4 - 0.05), V3(0.9, 1.1, 0.1), hex("ffb050"), Enum.Material.Neon)
			if k == 1 and i % 3 == 0 then
				New("PointLight", { Color = hex("ff9a50"), Range = 18, Brightness = 1.5, Parent = win })
			end
		end
	end
	cyl(m, CFrame.new(4, 9, 2), 18, 0.5, hex("2a2018"), Enum.Material.Wood)
	local flag = part(m, CFrame.new(6.8, 16.2, 2), V3(5, 3.2, 0.15), hex("1a1a1e"), Enum.Material.Fabric)
	flag:SetAttribute("Emblem", "Pirate")
	CollectionService:AddTag(flag, "IslandFlag")
	pivotAt(m, CFrame.new())
	return m
end

-- ===== C2 Relic Seeker props (Plan-OriginCutscenes 2.5) =====
-- the Inkwell library's reading room: a closed set built high above the island (anchorY), so no sky leaks in.
-- Room x -10..11, z -13..8, 12 high; the window is in the +x wall (z -3..1), the door in the -z wall (x 3..6),
-- shelves on the -x wall and the right half of the +z wall, the sea chart's spot on its left half. A dim night-blue
-- glow wall stands outside the window (silhouettes read against it). Pivot on the floor in the middle.
-- Books, window glass and the door are their own props (books / window_glass / lib_door) so the raid can take them.
local LIB = { X0 = -10, X1 = 11, Z0 = -13, Z1 = 8, H = 12, WIN = { -3, 1, 2.2, 7.4 }, DOOR = { 3, 6, 7 } }
function Build.library_room(folder, o)
	local m = newModel(folder, "CutLibrary")
	local X0, X1, Z0, Z1, H = LIB.X0, LIB.X1, LIB.Z0, LIB.Z1, LIB.H
	local WALL, WAIN, WOOD, DARK = hex("d8ccb0"), hex("6a4a30"), hex("5a3c28"), hex("3a2a1c")
	local PLASTER = Enum.Material.Plaster
	local cx, cz, w, d = (X0 + X1) / 2, (Z0 + Z1) / 2, X1 - X0, Z1 - Z0
	part(m, CFrame.new(cx, -0.25, cz), V3(w, 0.5, d), hex("7a5636"), Enum.Material.WoodPlanks)
	part(m, CFrame.new(cx, H + 0.25, cz), V3(w, 0.5, d), DARK, Enum.Material.WoodPlanks)
	for z = Z0 + 3, Z1 - 1, 5 do -- ceiling beams
		part(m, CFrame.new(cx, H - 0.35, z), V3(w, 0.7, 0.8), WOOD, Enum.Material.Wood)
	end
	-- a wall along x (at z) or along z (at x) with an opening { a, b, y0, y1 } (nil = solid)
	local function wallZ(z, hole) -- runs along x
		local function seg(a, b, y0, y1)
			if b - a > 0.01 and y1 - y0 > 0.01 then
				part(m, CFrame.new((a + b) / 2, (y0 + y1) / 2, z), V3(b - a, y1 - y0, 0.5), WALL, PLASTER)
			end
		end
		if not hole then
			seg(X0, X1, 0, H)
		else
			seg(X0, hole[1], 0, H)
			seg(hole[2], X1, 0, H)
			seg(hole[1], hole[2], hole[4], H)
			seg(hole[1], hole[2], 0, hole[3])
		end
	end
	local function wallX(x, hole) -- runs along z
		local function seg(a, b, y0, y1)
			if b - a > 0.01 and y1 - y0 > 0.01 then
				part(m, CFrame.new(x, (y0 + y1) / 2, (a + b) / 2), V3(0.5, y1 - y0, b - a), WALL, PLASTER)
			end
		end
		if not hole then
			seg(Z0, Z1, 0, H)
		else
			seg(Z0, hole[1], 0, H)
			seg(hole[2], Z1, 0, H)
			seg(hole[1], hole[2], hole[4], H)
			seg(hole[1], hole[2], 0, hole[3])
		end
	end
	wallZ(Z1 + 0.25, nil)
	wallZ(Z0 - 0.25, { LIB.DOOR[1], LIB.DOOR[2], 0, LIB.DOOR[3] })
	wallX(X0 - 0.25, nil)
	wallX(X1 + 0.25, LIB.WIN)
	-- wainscot band + skirting
	part(m, CFrame.new(cx, 1.4, Z1 - 0.05), V3(w, 2.8, 0.2), WAIN, Enum.Material.Wood)
	part(m, CFrame.new(X0 + 0.05, 1.4, cz), V3(0.2, 2.8, d), WAIN, Enum.Material.Wood)
	part(m, CFrame.new(cx - 4, 1.4, Z0 + 0.05), V3(w - 8, 2.8, 0.2), WAIN, Enum.Material.Wood)
	-- the window frame (the glass + mullions are window_glass)
	local wz0, wz1, wy0, wy1 = LIB.WIN[1], LIB.WIN[2], LIB.WIN[3], LIB.WIN[4]
	part(m, CFrame.new(X1 - 0.1, wy0 - 0.15, (wz0 + wz1) / 2), V3(0.9, 0.3, wz1 - wz0 + 0.6), WOOD, Enum.Material.Wood)
	part(m, CFrame.new(X1 - 0.1, wy1 + 0.15, (wz0 + wz1) / 2), V3(0.6, 0.3, wz1 - wz0 + 0.6), WOOD, Enum.Material.Wood)
	for _, z in ipairs({ wz0 - 0.15, wz1 + 0.15 }) do
		part(m, CFrame.new(X1 - 0.1, (wy0 + wy1) / 2, z), V3(0.6, wy1 - wy0, 0.3), WOOD, Enum.Material.Wood)
	end
	-- outside: the night (a dim glow wall), a door frame
	local glow = part(m, CFrame.new(X1 + 7, H / 2, -1), V3(0.4, 30, 40), hex(o.night or "2a3866"), Enum.Material.Neon)
	glow.CastShadow = false
	local outside = part(m, CFrame.new((LIB.DOOR[1] + LIB.DOOR[2]) / 2, 4, Z0 - 6), V3(16, 16, 0.4), hex("2a3560"), Enum.Material.Neon)
	outside.CastShadow = false
	for _, x in ipairs({ LIB.DOOR[1] - 0.15, LIB.DOOR[2] + 0.15 }) do
		part(m, CFrame.new(x, LIB.DOOR[3] / 2, Z0 + 0.05), V3(0.3, LIB.DOOR[3], 0.7), WOOD, Enum.Material.Wood)
	end
	part(m, CFrame.new((LIB.DOOR[1] + LIB.DOOR[2]) / 2, LIB.DOOR[3] + 0.15, Z0 + 0.05), V3(LIB.DOOR[2] - LIB.DOOR[1] + 0.6, 0.3, 0.7), WOOD, Enum.Material.Wood)
	-- shelves: the -x wall (z -11..6) and the +z wall (x 1..10): the boards (the books are a prop of their own)
	local SH = 9
	local function shelfX(x0, z0, z1) -- against the -x wall
		local zc, len = (z0 + z1) / 2, z1 - z0
		part(m, CFrame.new(x0 + 0.8, SH / 2, z0 - 0.1), V3(1.6, SH, 0.2), WOOD, Enum.Material.Wood)
		part(m, CFrame.new(x0 + 0.8, SH / 2, z1 + 0.1), V3(1.6, SH, 0.2), WOOD, Enum.Material.Wood)
		part(m, CFrame.new(x0 + 0.1, SH / 2, zc), V3(0.2, SH, len), DARK, Enum.Material.Wood)
		for k = 0, 4 do
			part(m, CFrame.new(x0 + 0.8, 0.15 + k * 2.1, zc), V3(1.6, 0.2, len), WOOD, Enum.Material.Wood)
		end
		part(m, CFrame.new(x0 + 0.8, SH, zc), V3(1.8, 0.3, len + 0.4), WOOD, Enum.Material.Wood)
	end
	local function shelfZ(z0, x0, x1) -- against the +z wall
		local xc, len = (x0 + x1) / 2, x1 - x0
		part(m, CFrame.new(x0 - 0.1, SH / 2, z0 - 0.8), V3(0.2, SH, 1.6), WOOD, Enum.Material.Wood)
		part(m, CFrame.new(x1 + 0.1, SH / 2, z0 - 0.8), V3(0.2, SH, 1.6), WOOD, Enum.Material.Wood)
		part(m, CFrame.new(xc, SH / 2, z0 - 0.1), V3(len, SH, 0.2), DARK, Enum.Material.Wood)
		for k = 0, 4 do
			part(m, CFrame.new(xc, 0.15 + k * 2.1, z0 - 0.8), V3(len, 0.2, 1.6), WOOD, Enum.Material.Wood)
		end
		part(m, CFrame.new(xc, SH, z0 - 0.8), V3(len + 0.4, 0.3, 1.8), WOOD, Enum.Material.Wood)
	end
	shelfX(X0, -11, -3.5)
	shelfX(X0, -3, 4.5)
	shelfZ(Z1, 1, 5.3)
	shelfZ(Z1, 5.7, 10)
	-- a rug under the reading table, a hanging lamp above it
	part(m, CFrame.new(-3, 0.03, 0.5), V3(8, 0.06, 6.5), hex("6a3a5a"), Enum.Material.Fabric)
	part(m, CFrame.new(-3, 0.05, 0.5), V3(7.2, 0.06, 5.7), hex("8a5a3a"), Enum.Material.Fabric)
	part(m, CFrame.new(-3, H - 1.2, 0), V3(0.1, 1.6, 0.1), hex("2c2a28"), Enum.Material.Metal)
	local bulb = part(m, CFrame.new(-3, H - 2.4, 0), V3(0.8, 0.9, 0.8), hex("ffcf6e"), Enum.Material.Neon)
	bulb.Transparency = 0.15
	part(m, CFrame.new(-3, H - 1.9, 0), V3(1.1, 0.2, 1.1), hex("2c2a28"), Enum.Material.Metal)
	New("PointLight", { Color = hex("ffb860"), Range = 28, Brightness = o.dark and 0.3 or 0.9, Shadows = true, Parent = bulb })
	if o.dark then
		bulb.Color = hex("8a6a40")
	end
	pivotAt(m, CFrame.new())
	return m
end

-- the books on every shelf (pivot = the room's): o.few = a handful left lying about after the raid
function Build.books(folder, o)
	local m = newModel(folder, "CutBooks")
	local rnd = Random.new(o.seed or 7)
	local COLS = { "8a2a2a", "2a4a7a", "3a6a3a", "7a5a2a", "5a3a6a", "a8782a", "2a5a5a", "6a2a3a", "c8b890" }
	local function row(x0, x1, y, z, alongX)
		local p = x0
		while p < x1 - 0.3 do
			local t = rnd:NextNumber(0.22, 0.42)
			local h = rnd:NextNumber(1.2, 1.8)
			if rnd:NextNumber() > 0.08 then
				local c = hex(COLS[rnd:NextInteger(1, #COLS)])
				if alongX then
					part(m, CFrame.new(p + t / 2, y + h / 2, z), V3(t, h, 1.1), c, Enum.Material.Fabric)
				else
					part(m, CFrame.new(z, y + h / 2, p + t / 2), V3(1.1, h, t), c, Enum.Material.Fabric)
				end
			end
			p += t + 0.02
		end
	end
	if o.few then
		for _ = 1, o.n or 9 do -- dropped books on the floor, a couple still on a shelf
			local c = hex(COLS[rnd:NextInteger(1, #COLS)])
			part(m, CFrame.new(rnd:NextNumber(-8, 9), 0.12, rnd:NextNumber(-11, 6)) * CFrame.Angles(0, rad(rnd:NextNumber(0, 180)), 0), V3(1.1, 0.24, 1.5), c, Enum.Material.Fabric)
		end
		part(m, CFrame.new(LIB.X0 + 0.8, 2.25 + 0.2, -7) * CFrame.Angles(rad(70), 0, 0), V3(1.1, 1.6, 0.3), hex("2a4a7a"), Enum.Material.Fabric)
	else
		for k = 0, 3 do
			local y = 0.25 + k * 2.1
			row(-11, -3.5, y, LIB.X0 + 0.9, false)
			row(-3, 4.5, y, LIB.X0 + 0.9, false)
			row(1, 5.3, y, LIB.Z1 - 0.9, true)
			row(5.7, 10, y, LIB.Z1 - 0.9, true)
		end
	end
	pivotAt(m, CFrame.new())
	return m
end

-- the window panes + mullions (pivot = the room's)
function Build.window_glass(folder)
	local m = newModel(folder, "CutWindowGlass")
	local z0, z1, y0, y1 = LIB.WIN[1], LIB.WIN[2], LIB.WIN[3], LIB.WIN[4]
	local x = LIB.X1 + 0.1
	local g = part(m, CFrame.new(x, (y0 + y1) / 2, (z0 + z1) / 2), V3(0.1, y1 - y0, z1 - z0), hex("9ab4e0"), Enum.Material.Glass)
	g.Transparency = 0.6
	part(m, CFrame.new(x, (y0 + y1) / 2, (z0 + z1) / 2), V3(0.25, y1 - y0, 0.2), hex("5a3c28"), Enum.Material.Wood)
	part(m, CFrame.new(x, (y0 + y1) / 2, (z0 + z1) / 2), V3(0.25, 0.2, z1 - z0), hex("5a3c28"), Enum.Material.Wood)
	pivotAt(m, CFrame.new())
	return m
end

-- the library door (pivot = the room's); o.open = kicked in, swung 100 degrees into the room
function Build.lib_door(folder, o)
	local m = newModel(folder, "CutLibDoor")
	local x0, x1, h = LIB.DOOR[1], LIB.DOOR[2], LIB.DOOR[3]
	local hinge = CFrame.new(x0, 0, LIB.Z0 + 0.1) * CFrame.Angles(0, rad(o.open and 100 or 0), 0)
	local W = x1 - x0
	part(m, hinge * CFrame.new(W / 2, h / 2, 0), V3(W, h, 0.3), hex("6a4628"), Enum.Material.WoodPlanks)
	for _, y in ipairs({ 1.2, h - 1.2 }) do
		part(m, hinge * CFrame.new(W / 2, y, -0.2), V3(W - 0.2, 0.3, 0.12), hex("2c2a28"), Enum.Material.Metal)
	end
	part(m, hinge * CFrame.new(W - 0.4, h / 2, -0.25), V3(0.2, 0.5, 0.2), hex("c8a040"), Enum.Material.Metal)
	pivotAt(m, CFrame.new())
	return m
end

-- a small desk under the window (pivot on the floor at its middle)
function Build.desk_small(folder)
	local m = newModel(folder, "CutDeskSmall")
	part(m, CFrame.new(0, 1.8, 0), V3(1.4, 0.2, 5.4), hex("5a3c28"), Enum.Material.WoodPlanks)
	for _, z in ipairs({ -2.4, 2.4 }) do
		part(m, CFrame.new(0, 0.85, z), V3(1.2, 1.7, 0.2), hex("4a3220"), Enum.Material.Wood)
	end
	pivotAt(m, CFrame.new())
	return m
end

-- a stone rubbing: a sheet of charcoal glyphs (pivot = its middle, flat on a table); o.glow lights one mark up
function Build.rubbing(folder, o)
	local m = newModel(folder, "CutRubbing")
	local rnd = Random.new(o.seed or 5)
	part(m, CFrame.new(0, 0.02, 0), V3(2.4, 0.04, 1.7), hex("e8e0cc"), Enum.Material.Fabric)
	part(m, CFrame.new(0, 0.03, 0), V3(2.1, 0.03, 1.4), hex("5a5650"), Enum.Material.Fabric).Transparency = 0.82
	for r = 0, 4 do
		for c = 0, 6 do
			local x, z = -0.9 + c * 0.3, -0.55 + r * 0.27
			local glowing = o.glow and r == 2 and c == 3
			local col = glowing and hex("7af0ff") or hex("2a2622")
			local mat = glowing and Enum.Material.Neon or Enum.Material.SmoothPlastic
			part(m, CFrame.new(x, 0.05, z), V3(0.18, 0.02, 0.04), col, mat)
			part(m, CFrame.new(x + rnd:NextNumber(-0.05, 0.05), 0.05, z + 0.06), V3(0.04, 0.02, rnd:NextNumber(0.08, 0.14)), col, mat)
			if rnd:NextNumber() > 0.5 then
				part(m, CFrame.new(x + 0.05, 0.05, z - 0.05), V3(0.08, 0.02, 0.04), col, mat)
			end
			if glowing then
				local l = part(m, CFrame.new(x, 0.3, z), V3(0.1, 0.1, 0.1), col)
				l.Transparency = 1
				New("PointLight", { Color = col, Range = 5, Brightness = 1, Parent = l }) -- 0.1.175: 2.2 / 7 blew out the hair over it
			end
		end
	end
	pivotAt(m, CFrame.new())
	return m
end

-- an open notebook (pivot = its middle on the table)
function Build.notebook_open(folder)
	local m = newModel(folder, "CutNotebookOpen")
	part(m, CFrame.new(0, 0.03, 0), V3(1.6, 0.06, 1.1), hex("5a3a24"), Enum.Material.Fabric)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, CFrame.new(sx * 0.38, 0.08, 0) * CFrame.Angles(0, 0, rad(sx * -4)), V3(0.74, 0.05, 1.0), hex("f2ead8"), Enum.Material.Fabric)
		for k = 0, 5 do
			part(m, CFrame.new(sx * 0.38, 0.115, -0.38 + k * 0.15), V3(0.55, 0.01, 0.025), hex("3a3a50"))
		end
	end
	pivotAt(m, CFrame.new())
	return m
end

-- the hero's notebook, shut (held in a hand: pivot at its spine middle)
function Build.notebook(folder)
	local m = newModel(folder, "CutNotebook")
	part(m, CFrame.new(0, 0, 0), V3(0.2, 1.2, 0.9), hex("5a3a24"), Enum.Material.Fabric)
	part(m, CFrame.new(0, 0, 0.02), V3(0.16, 1.12, 0.86), hex("f2ead8"), Enum.Material.Fabric)
	part(m, CFrame.new(0.11, 0.2, 0), V3(0.02, 0.1, 0.9), hex("b8322a"), Enum.Material.Fabric) -- a ribbon band
	pivotAt(m, CFrame.new(0, 0.3, 0))
	return m
end

function Build.quill(folder)
	local m = newModel(folder, "CutQuill")
	part(m, CFrame.new(0, 0.6, 0), V3(0.05, 1.2, 0.05), hex("e8e0d0"))
	part(m, CFrame.new(0.08, 0.75, 0), V3(0.18, 0.8, 0.03), hex("f4f2ec"), Enum.Material.Fabric)
	part(m, CFrame.new(0, 0.02, 0), V3(0.04, 0.1, 0.04), hex("1a1a22"), Enum.Material.Metal)
	pivotAt(m, CFrame.new())
	return m
end

function Build.magnifier(folder)
	local m = newModel(folder, "CutMagnifier")
	cyl(m, CFrame.new(0, 0, 0), 0.7, 0.14, hex("5a3a24"), Enum.Material.Wood)
	for k = 0, 9 do
		local a = rad(k * 36)
		part(m, CFrame.new(math.cos(a) * 0.36, 0.72 + math.sin(a) * 0.36, 0) * CFrame.Angles(0, 0, a), V3(0.08, 0.24, 0.08), hex("c8a040"), Enum.Material.Metal)
	end
	local g = part(m, CFrame.new(0, 0.72, 0), V3(0.66, 0.66, 0.04), hex("d8f0ff"), Enum.Material.Glass)
	g.Transparency = 0.55
	pivotAt(m, CFrame.new(0, -0.3, 0))
	return m
end

-- a candle (pivot at its foot); o.out = blown out, a thin wisp of smoke
function Build.candle(folder, o)
	local m = newModel(folder, "CutCandle")
	cyl(m, CFrame.new(0, 0.05, 0), 0.1, 0.5, hex("8a6a3a"), Enum.Material.Metal)
	cyl(m, CFrame.new(0, 0.4, 0), 0.6, 0.24, hex("f0e6cc"))
	if o.out then
		local s = part(m, CFrame.new(0, 0.9, 0), V3(0.05, 0.3, 0.05), hex("8a8a90"))
		s.Transparency = 0.5
	else
		local flame = part(m, CFrame.new(0, 0.84, 0), V3(0.12, 0.24, 0.12), hex("ffc860"), Enum.Material.Neon)
		New("PointLight", { Color = hex("ffb060"), Range = o.range or 9, Brightness = o.bright or 1.4, Parent = flame })
	end
	pivotAt(m, CFrame.new())
	return m
end

-- the old sea chart on the wall (front faces -z): islands + a dotted route; o.glow = the route lights up from the
-- rubbing's mark down to a spot south of Daybreak (a ring)
function Build.wall_chart(folder, o)
	local m = newModel(folder, "CutWallChart")
	local W, Hh = 6.2, 4.4
	part(m, CFrame.new(0, 0, 0.05), V3(W + 0.4, Hh + 0.4, 0.1), hex("5a3c28"), Enum.Material.Wood)
	part(m, CFrame.new(0, 0, 0), V3(W, Hh, 0.06), hex("d8c8a0"), Enum.Material.Fabric)
	local rnd = Random.new(9)
	local isl = { { -2.0, 1.1, 0.9 }, { 1.4, 1.3, 0.7 }, { 0.2, -0.2, 0.8 }, { -1.2, -1.4, 0.6 }, { 2.2, -0.9, 0.5 } }
	for _, i in ipairs(isl) do
		for _ = 1, 3 do
			part(m, CFrame.new(i[1] + rnd:NextNumber(-0.2, 0.2), i[2] + rnd:NextNumber(-0.15, 0.15), -0.05), V3(i[3] * rnd:NextNumber(0.7, 1.1), i[3] * rnd:NextNumber(0.5, 0.8), 0.03), hex("8aa070"), Enum.Material.SmoothPlastic)
		end
	end
	-- the route: from Inkwell (top right) down to the spot south of Daybreak (middle island)
	local from, to = Vector2.new(1.4, 1.3), Vector2.new(0.3, -1.0)
	local col = o.glow and hex("7af0ff") or hex("6a4a30")
	for k = 0, 7 do
		local p = from:Lerp(to, k / 7)
		part(m, CFrame.new(p.X, p.Y, -0.06), V3(0.12, 0.12, 0.03), col, o.glow and Enum.Material.Neon or Enum.Material.SmoothPlastic)
	end
	if o.glow then
		for k = 0, 7 do
			local a = rad(k * 45)
			part(m, CFrame.new(to.X + math.cos(a) * 0.3, to.Y + math.sin(a) * 0.3, -0.07), V3(0.12, 0.12, 0.03), col, Enum.Material.Neon)
		end
		local l = part(m, CFrame.new(to.X, to.Y, -0.8), V3(0.1, 0.1, 0.1), col)
		l.Transparency = 1
		New("PointLight", { Color = col, Range = 9, Brightness = 2, Parent = l })
	end
	pivotAt(m, CFrame.new())
	return m
end

-- a lumpy sack of loot (pivot at its tied neck, so it hangs from a hand); o.color, o.flat (pure black silhouette),
-- o.shoulder (bigger, slung over the shoulder: the hold code welds it to the UpperTorso, see SHOULDER_SACK).
-- 0.1.189 (owner: "make it look more like a sack"): stacked voxel layers that swell from the tied neck to a heavy
-- bottom + bulges of the books inside (was a Ball part, always a sphere: it read as a ball floating by the head)
function Build.sack(folder, o)
	local m = newModel(folder, "CutSack")
	local c = hex(o.color or "8a7a5a")
	local mat = o.flat and Enum.Material.Neon or Enum.Material.Fabric
	local k = o.shoulder and 1.25 or 1
	local function blk(y, w, h, d, x, z, col)
		local p = part(m, CFrame.new((x or 0) * k, y * k, (z or 0) * k), V3(w * k, h * k, d * k), col or c, mat)
		p.CastShadow = not o.flat
		return p
	end
	local dark = o.flat and c or c:Lerp(Color3.new(0, 0, 0), 0.14)
	blk(-0.12, 0.34, 0.42, 0.34) -- the gathered neck
	blk(-0.32, 0.5, 0.14, 0.5, 0, 0, o.flat and c or hex("4a3020")) -- the cord
	blk(-0.55, 0.62, 0.36, 0.55, 0, 0, dark) -- the gathers
	blk(-0.95, 1.05, 0.5, 0.9) -- the shoulders of the bag
	blk(-1.45, 1.38, 0.6, 1.12) -- the belly
	blk(-1.95, 1.42, 0.5, 1.16, 0.04, 0.02, dark) -- slumped low, heaviest
	blk(-2.25, 1.1, 0.22, 0.92) -- the round bottom
	blk(-1.3, 0.5, 0.6, 0.4, 0.55, 0.5, dark) -- a book corner pushing at the cloth
	blk(-1.75, 0.45, 0.5, 0.36, -0.6, -0.45) -- another bulge
	if not o.color then
		local b = part(m, CFrame.new(0.32 * k, -0.62 * k, -0.18 * k) * CFrame.Angles(rad(20), 0, rad(-30)), V3(0.22, 0.6, 0.45) * k, hex("2a4a7a"), mat)
		b.CastShadow = true -- a book sticking out of the mouth
	end
	pivotAt(m, CFrame.new())
	return m
end

-- a full moon low over the sea (pivot = its middle, face to -z)
function Build.moon(folder, o)
	local m = newModel(folder, "CutMoon")
	local r = o.r or 30
	local d = part(m, CFrame.Angles(rad(90), 0, 0), V3(r * 2, 0.5, r * 2), hex("8c8a7c"), Enum.Material.Neon, Enum.PartType.Cylinder)
	d.CFrame = CFrame.Angles(0, rad(90), 0) -- the cylinder's axis (X) along z
	d.Size = V3(0.5, r * 2, r * 2)
	d.CastShadow = false
	local halo = part(m, CFrame.Angles(0, rad(90), 0) * CFrame.new(-1, 0, 0), V3(0.3, r * 2.6, r * 2.6), hex("3a4868"), Enum.Material.Neon, Enum.PartType.Cylinder)
	halo.Transparency = 0.85 -- 0.1.174: dim neon (a bright one bloomed over the silhouettes)
	halo.CastShadow = false
	for _, c in ipairs({ { -0.3, 0.25, 0.22 }, { 0.25, -0.2, 0.16 }, { 0.1, 0.35, 0.1 } }) do -- craters
		local cp = part(m, CFrame.new(0, 0, 0), V3(0.2, r * c[3] * 2, r * c[3] * 2), hex("817f70"), Enum.Material.Neon, Enum.PartType.Cylinder)
		cp.CFrame = CFrame.new(c[1] * r, c[2] * r, -0.3) * CFrame.Angles(0, rad(90), 0)
		cp.CastShadow = false
	end
	pivotAt(m, CFrame.new())
	return m
end

-- loose pages all over the floor (pivot on the floor)
function Build.papers_floor(folder, o)
	local m = newModel(folder, "CutPapers")
	local rnd = Random.new(o.seed or 4)
	local R = o.r or 7
	for _ = 1, o.n or 16 do
		part(m, CFrame.new(rnd:NextNumber(-R, R), 0.03 + rnd:NextNumber(0, 0.04), rnd:NextNumber(-R, R)) * CFrame.Angles(0, rad(rnd:NextNumber(0, 180)), rad(rnd:NextNumber(-4, 4))),
			V3(0.85, 0.03, 1.1), hex("efe6d2"):Lerp(hex("d8c8a0"), rnd:NextNumber()), Enum.Material.Fabric)
	end
	pivotAt(m, CFrame.new())
	return m
end

-- ------------------------------------------------------------------ effects
local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	return e
end

local function burst(folder, kind, pos, n)
	local p = part(folder, CFrame.new(pos), V3(0.2, 0.2, 0.2), Color3.new(1, 1, 1))
	p.Transparency = 1
	local e
	if kind == "bubbles" then
		e = emitter(p, {
			Texture = Textures.px_bubble or Textures.bubble,
			Lifetime = NumberRange.new(2, 4),
			Speed = NumberRange.new(1.5, 4),
			SpreadAngle = Vector2.new(25, 25),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = V3(0, 3, 0),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0.45) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(hex("e8fbff")),
			LightEmission = 0.4,
		})
	elseif kind == "coins" then
		e = emitter(p, {
			Texture = Textures.px_square or Textures.px_cube,
			Lifetime = NumberRange.new(0.6, 1.0),
			Speed = NumberRange.new(6, 12),
			SpreadAngle = Vector2.new(70, 70),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = V3(0, -50, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-400, 400),
			Size = NumberSequence.new(0.22),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(hex("ffd860"), hex("e0a830")),
			LightEmission = 0.5,
		})
	elseif kind == "shards" then -- window glass bursting into the room
		e = emitter(p, {
			Texture = Textures.px_square or Textures.px_cube,
			Lifetime = NumberRange.new(0.5, 1.0),
			Speed = NumberRange.new(14, 26),
			SpreadAngle = Vector2.new(70, 70),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = V3(0, -60, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-500, 500),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0.1) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.8, 0.3), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(hex("e0f0ff"), hex("9ab4e0")),
			LightEmission = 0.6,
		})
	elseif kind == "papers" then -- loose pages fluttering down
		e = emitter(p, {
			Texture = Textures.px_square or Textures.px_cube,
			Lifetime = NumberRange.new(2.0, 3.5),
			Speed = NumberRange.new(5, 10),
			SpreadAngle = Vector2.new(80, 80),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = V3(0, -5, 0),
			Drag = 1.6,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-180, 180),
			Size = NumberSequence.new(0.45),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(hex("f4ecd8"), hex("d8c8a0")),
			LightEmission = 0.05,
		})
	elseif kind == "wood" then -- cutscenes v3: splinters and planks bursting off a snapped mast / a smashed rail
		e = emitter(p, {
			Texture = Textures.px_cube or Textures.px_square,
			Lifetime = NumberRange.new(0.8, 1.6),
			Speed = NumberRange.new(10, 24),
			SpreadAngle = Vector2.new(75, 75),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = V3(0, -45, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-420, 420),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0.25) }),
			Squash = NumberSequence.new(1.6),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(hex("c0a070"), hex("5a4030")),
		})
	elseif kind == "books" then -- books swept off a shelf
		e = emitter(p, {
			Texture = Textures.px_cube or Textures.px_square,
			Lifetime = NumberRange.new(0.6, 0.9),
			Speed = NumberRange.new(5, 10),
			SpreadAngle = Vector2.new(50, 50),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = V3(0, -60, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-300, 300),
			Size = NumberSequence.new(0.5),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, hex("8a2a2a")), ColorSequenceKeypoint.new(0.5, hex("2a4a7a")), ColorSequenceKeypoint.new(1, hex("3a6a3a")) }),
		})
	else -- splash
		e = emitter(p, {
			Texture = Textures.px_cube or Textures.px_square,
			Lifetime = NumberRange.new(0.6, 1.3),
			Speed = NumberRange.new(12, 28),
			SpreadAngle = Vector2.new(35, 35),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = V3(0, -70, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-200, 200),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0.05) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0.2), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(hex("e8f6ff"), hex("9fd6ee")),
			LightEmission = 0.2,
		})
	end
	e:Emit(n or 40)
end

-- 0.1.389 (owner: "a splash when the hero hits the water"): the game's own sea splash (Controllers/WaterFX: crown +
-- column, a ring of wave crests, froth, bubbles under it) at the sea surface under `pos`; the shot times its sounds
local function plunge(pos, power)
	local ok, WaterFX = pcall(require, script.Parent.WaterFX)
	if ok and WaterFX and WaterFX.Splash then
		pcall(WaterFX.Splash, V3(pos.X, GameConfig.SeaLevel or 0, pos.Z), power or 1.6, { silent = true })
	end
end

-- 0.1.389 (owner: "when drowning, a drowning face and air bubbles coming out of the mouth"): a burst of bubbles from an
-- actor's mouth (an Attachment on the front of its head, under the face), in 3 quick puffs, big ones first; the whole
-- cloud sways side to side as it rises (the emitter's world Acceleration swings every frame while bubbles live)
local function mouthBubbles(e, n)
	local m = e.actor.model
	local head = m:FindFirstChild("VoxelHead") or m:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	if not e.breath or not e.breath.Parent then
		local front = Enum.NormalId.Front
		for _, d in ipairs(head:GetChildren()) do
			if d:IsA("Decal") and d.Name == "FaceDecal" then
				front = d.Face
				break
			end
		end
		local nrm = Vector3.FromNormalId(front)
		local att = Instance.new("Attachment")
		att.Name = "CutMouth"
		att.Position = nrm * (math.abs(nrm:Dot(head.Size)) / 2 + 0.08) - V3(0, head.Size.Y * 0.24, 0)
		att.Parent = head
		e.breath = emitter(att, {
			Texture = Textures.px_bubble or Textures.bubble,
			Lifetime = NumberRange.new(1.6, 2.6),
			Speed = NumberRange.new(2, 4.5),
			SpreadAngle = Vector2.new(18, 18),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = V3(0, 7, 0),
			Drag = 0.6,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.25, 0.3), NumberSequenceKeypoint.new(1, 0.42) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.8, 0.25), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(hex("f0fcff")),
			LightEmission = 0.45,
		})
	end
	local em = e.breath
	n = n or 14
	for i, share in ipairs({ 0.45, 0.35, 0.2 }) do
		task.delay((i - 1) * 0.09, function()
			if em.Parent then
				em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12 / i + 0.05), NumberSequenceKeypoint.new(0.25, 0.42 / i + 0.1), NumberSequenceKeypoint.new(1, 0.5 / i + 0.12) })
				em:Emit(math.max(1, math.floor(n * share + 0.5)))
			end
		end)
	end
	e.breathUntil = os.clock() + 2.8
	if not e.breathLoop then
		e.breathLoop = true
		task.spawn(function()
			while em.Parent and os.clock() < (e.breathUntil or 0) do
				local t = os.clock()
				em.Acceleration = V3(math.sin(t * 7.5) * 9, 7, math.cos(t * 5.9) * 6)
				RunService.RenderStepped:Wait()
			end
			e.breathLoop = nil
		end)
	end
end

-- a jagged neon bolt from the sky to the sea, gone after a few frames
local function bolt(folder, at, rnd)
	local m = newModel(folder, "CutBolt")
	local p = at + V3(0, 160, 0)
	for _ = 1, 9 do
		local q = p + V3(rnd:NextNumber(-14, 14), -18, rnd:NextNumber(-14, 14))
		beam(m, p, q, 1.4, hex("e8f2ff"), Enum.Material.Neon)
		p = q
	end
	return m
end

-- ------------------------------------------------------------------ actors
local STRIP = { Script = true, LocalScript = true, ModuleScript = true, BillboardGui = true, ProximityPrompt = true, ForceField = true, Sound = true, ClickDetector = true, Highlight = true }

-- Map NPCs (World/NPC builders) are anchored voxel statues: R15-named limbs + decor (Hair, Boot, Thumb, NpcHat, ...)
-- with no Humanoid and no joints (Studio run 3: Rowan fell back to the stand-in). The copy gets a Humanoid, R15
-- Motor6Ds at the limb tops (named like stock R15 so the Cut_* clips drive them) and the decor welded to the nearest limb.
local R15_JOINTS = { -- { motor, part0, part1 }: the joint sits at the top of part1 (Root at the LowerTorso centre)
	{ "Root", "HumanoidRootPart", "LowerTorso" },
	{ "Waist", "LowerTorso", "UpperTorso" },
	{ "Neck", "UpperTorso", "Head" },
	{ "LeftShoulder", "UpperTorso", "LeftUpperArm" },
	{ "LeftElbow", "LeftUpperArm", "LeftLowerArm" },
	{ "LeftWrist", "LeftLowerArm", "LeftHand" },
	{ "RightShoulder", "UpperTorso", "RightUpperArm" },
	{ "RightElbow", "RightUpperArm", "RightLowerArm" },
	{ "RightWrist", "RightLowerArm", "RightHand" },
	{ "LeftHip", "LowerTorso", "LeftUpperLeg" },
	{ "LeftKnee", "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftAnkle", "LeftLowerLeg", "LeftFoot" },
	{ "RightHip", "LowerTorso", "RightUpperLeg" },
	{ "RightKnee", "RightUpperLeg", "RightLowerLeg" },
	{ "RightAnkle", "RightLowerLeg", "RightFoot" },
}

local function rigStatic(m, root)
	if not m:FindFirstChild("Head") then
		local vh = m:FindFirstChild("VoxelHead")
		if not vh then
			return nil
		end
		vh.Name = "Head"
	end
	local limbs = {}
	for _, j in ipairs(R15_JOINTS) do
		local p0, p1 = m:FindFirstChild(j[2]), m:FindFirstChild(j[3])
		if not (p0 and p0:IsA("BasePart") and p1 and p1:IsA("BasePart")) then
			return nil
		end
		limbs[p1] = true
	end
	local rot = root.CFrame.Rotation
	for _, j in ipairs(R15_JOINTS) do
		local p0, p1 = m[j[2]], m[j[3]]
		local at = j[1] == "Root" and p1.Position or (p1.CFrame * CFrame.new(0, p1.Size.Y / 2, 0)).Position
		local jcf = CFrame.new(at) * rot
		local mo = Instance.new("Motor6D")
		mo.Name = j[1]
		mo.Part0, mo.Part1 = p0, p1
		mo.C0, mo.C1 = p0.CFrame:Inverse() * jcf, p1.CFrame:Inverse() * jcf
		mo.Parent = p1
	end
	for _, d in ipairs(m:GetDescendants()) do -- decor: weld to the limb whose box is closest
		if d:IsA("BasePart") and d ~= root and not limbs[d] then
			local best, bestD = nil, math.huge
			for limb in pairs(limbs) do
				local lp = limb.CFrame:PointToObjectSpace(d.Position)
				local h = limb.Size / 2
				local c = Vector3.new(math.clamp(lp.X, -h.X, h.X), math.clamp(lp.Y, -h.Y, h.Y), math.clamp(lp.Z, -h.Z, h.Z))
				local dist = (lp - c).Magnitude
				if dist < bestD then
					best, bestD = limb, dist
				end
			end
			if best then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = best, d
				w.Parent = d
			end
		end
	end
	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R15
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.Parent = m
	return hum
end

-- feet to the top of the head (hat excluded)
local PERSON_HEIGHT = 5.5
local function personHeight(m)
	local foot = m:FindFirstChild("LeftFoot")
	local head = m:FindFirstChild("VoxelHead") or m:FindFirstChild("Head")
	if not (foot and foot:IsA("BasePart") and head and head:IsA("BasePart")) then
		return nil
	end
	if head.Name == "Head" and head.Transparency >= 1 and m:FindFirstChild("VoxelHead") then
		head = m.VoxelHead
	end
	return head.Position.Y + head.Size.Y / 2 - (foot.Position.Y - foot.Size.Y / 2)
end

local function makeActor(src, name)
	local was = src.Archivable
	src.Archivable = true
	local ok, m = pcall(function()
		return src:Clone()
	end)
	src.Archivable = was
	if not ok or not m then
		return nil
	end
	m.Name = name
	-- 0.1.174: a map NPC's copy loses its tags + quest attributes, or NpcZones hung its glowing quest "!" (a 2.2
	-- PointLight) over the copy and blew out the hero beside it
	local function untag(inst)
		for _, tag in ipairs(CollectionService:GetTags(inst)) do
			CollectionService:RemoveTag(inst, tag)
		end
	end
	untag(m)
	for _, d in ipairs(m:GetDescendants()) do
		untag(d)
	end
	m:SetAttribute("QuestGiver", nil)
	for _, d in ipairs(m:GetDescendants()) do
		if STRIP[d.ClassName] then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Anchored = false
			d.Massless = true
		end
	end
	local hum = m:FindFirstChildOfClass("Humanoid")
	local root = m:FindFirstChild("HumanoidRootPart")
	if not hum and root then
		-- run 4: map NPC statues stand ~9.6-10.9 studs tall, players ~5.5: the copy takes the hero's height so
		-- two-shots and desk close-ups frame like the storyboard (extras are already people-size: factor ~1)
		local want = PERSON_HEIGHT
		local pc = Players.LocalPlayer.Character
		local ph = pc and personHeight(pc)
		if ph and ph > 3 and ph < 9 then
			want = ph
		end
		local h = personHeight(m)
		if h and math.abs(h / want - 1) > 0.08 then
			pcall(function()
				m:ScaleTo(m:GetScale() * want / h)
			end)
		end
		hum = rigStatic(m, root) -- map NPCs (Rowan) are anchored voxel statues: give the copy joints
	end
	if not hum or not root then
		m:Destroy()
		return nil
	end
	root.Anchored = true
	m.PrimaryPart = root
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.EvaluateStateMachine = false
	if not hum:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = hum
	end
	-- feet to root: measured on the rest pose (voxel rigs differ from stock R15)
	local cf, size = m:GetBoundingBox()
	local hip = root.Position.Y - (cf.Position.Y - size.Y / 2)
	if hip < 1 or hip > 8 then
		hip = 3
	end
	return { model = m, hum = hum, root = root, hip = hip }
end

-- C2 extras (cadets, jailers, robbers, townsfolk): voxel people built from a look in Config/Cutscenes.Extras the
-- way World/ModelFactory.NPC builds the map's NPCs (VoxelChar.Preview), then rigged like a map NPC
local function hatBlocks(m, kind, color) -- Preview rest pose: the head cube's top is at y 6.45, its face looks -Z
	local top = 6.45
	local hc = color and hex(color) or nil
	local function blk(size, color, pos, mat)
		local b = part(m, CFrame.new(pos), size, color, mat)
		b.Name = "NpcHat"
	end
	if kind == "marine" then
		blk(V3(2.0, 0.45, 2.0), hc or Color3.new(1, 1, 1), V3(0, top + 0.2, 0)) -- hatColor: one flat colour (silhouettes)
		blk(V3(2.05, 0.2, 2.05), hc or hex("285ac8"), V3(0, top + 0.05, 0))
		blk(V3(1.0, 0.12, 0.6), hc or hex("1e326e"), V3(0, top - 0.02, -1.2))
	elseif kind == "hood" then
		local c = hc or hex("4a3c30")
		blk(V3(2.1, 0.5, 2.1), c, V3(0, top + 0.15, 0.05), Enum.Material.Fabric)
		blk(V3(2.1, 1.8, 0.35), c, V3(0, top - 0.8, 0.95), Enum.Material.Fabric)
		for _, sx in ipairs({ -1, 1 }) do
			blk(V3(0.3, 1.6, 2.0), c, V3(sx * 1.0, top - 0.75, 0.05), Enum.Material.Fabric)
		end
	elseif kind == "bandana" then
		blk(V3(1.95, 0.5, 1.95), hc or hex("dc3c3c"), V3(0, top + 0.05, 0))
		blk(V3(0.35, 0.35, 0.5), (hc or hex("dc3c3c")):Lerp(Color3.new(0, 0, 0), 0.15), V3(0, top - 0.25, 1.15))
	elseif kind == "helmet" then
		blk(V3(2.05, 0.8, 2.05), hex("9696a0"), V3(0, top + 0.1, 0), Enum.Material.Metal)
	end
end

-- 0.1.189: a sack slung over the shoulder, from the UpperTorso (front = -z): the tied neck up by the fist of
-- Cut_CarrySack (arm raised over that shoulder), the bag tipped down the back
local SHOULDER_SACK = {
	R = CFrame.new(1.05, 1.55, 0.6) * CFrame.Angles(rad(-18), 0, rad(-20)), -- 0.1.195: neck at the fist (measured in Studio:
	-- the hand sits at about (1.46, 1.73, 0.78) of the torso), the bag down the back (it stuck out 2 studs behind at -42)
	L = CFrame.new(-1.05, 1.55, 0.6) * CFrame.Angles(rad(-18), 0, rad(20)),
}

-- 0.1.189 (owner: "make all 3 shadows black"): a flat extra (spec.flat) is pure black, unlit: Neon in black emits
-- nothing and ignores the light (the camera fill + moonlight lit two of the three Navy silhouettes blue)
local function flatten(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Material = Enum.Material.Neon
			d.Color = Color3.fromRGB(4, 4, 6)
			d.Reflectance = 0
			d.CastShadow = false
		elseif d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance") then
			d.Transparency = 1
		end
	end
end

local function makeExtra(spec, name)
	local function at(list, v, dflt)
		return table.find(list, v or dflt) or table.find(list, dflt) or 1
	end
	local look = {
		hair = at(Looks.Hair, spec.hair, "Short"), eyes = at(Looks.Eyes, spec.eyes, "Calm"),
		mouth = at(Looks.Mouths, spec.mouth, "Flat"), shirt = at(Looks.Shirts, spec.shirt, "Tee"),
		pants = at(Looks.Pants, spec.pants, "Long Pants"), shoes = at(Looks.Shoes, spec.shoes, "Boots"),
		hair1 = "1C1A22", hair2 = "1C1A22", eyes1 = "5A6A80", eyes2 = "181F46", shirt1 = "C8C8C8", shirt2 = "F4F4F4",
		pants1 = "545662", pants2 = "181F46", shoes1 = "462C1E", shoes2 = "1C1A22", skin = "D6A478",
	}
	for k, v in pairs(spec) do
		if type(v) == "string" and (k == "skin" or k:match("^%a+%d$")) then
			look[k] = v
		end
	end
	local ok, m = pcall(function()
		return VoxelChar.Preview(Looks.Sanitize(look), spec.race, spec.variant or 1, nil, { lite = true })
	end)
	if not ok or not m then
		warn("[Cutscene] extra", name, m)
		return nil
	end
	hatBlocks(m, spec.hat, spec.hatColor)
	local root = m.PrimaryPart
	root.Name = "HumanoidRootPart"
	root.Size = V3(2, 2, 1)
	root.CFrame = CFrame.new(0, 2.6, 0) -- feet at y 0 (World/ModelFactory.NPC does the same)
	local actor = makeActor(m, name)
	m:Destroy()
	return actor
end

local function findNpc(name)
	-- WorldCull stashes far island parts (Parent = nil), so a tagged NPC outside workspace still counts as long as
	-- it has a body to copy; an in-workspace one wins
	local stashed = nil
	for _, m in ipairs(CollectionService:GetTagged("NPC")) do
		if m:IsA("Model") and m.Name == name then
			if m:IsDescendantOf(workspace) then
				return m
			elseif stashed == nil and m:FindFirstChildWhichIsA("BasePart", true) then
				stashed = m
			end
		end
	end
	if stashed then
		return stashed
	end
	local world = workspace:FindFirstChild("World")
	local m = world and world:FindFirstChild(name, true)
	return (m and m:IsA("Model")) and m or nil
end

-- ------------------------------------------------------------------ timeline helpers
local function ease(a)
	return a * a * (3 - 2 * a)
end

local function keyAt(list, f) -- the last { frame, ... } entry at or before f
	local cur = nil
	for _, e in ipairs(list) do
		if e[1] <= f then
			cur = e
		end
	end
	return cur
end

-- 0.1.224 (owner: "the hero's animation is not smooth"): paths were straight lines between keys, so the speed jumped at
-- every key (a robot walk). Now a Hermite curve through the keys: through-keys keep their speed (Catmull-Rom tangent),
-- a key next to a hold (same point twice) or the first / last key eases (half speed at the ends: no dead stop + foot
-- slide, no snap off the mark). `linear = true` on the actor / prop keeps straight segments (a thrown ball).
local function samePt(p, q)
	return math.abs(p[1] - q[1]) + math.abs(p[2] - q[2]) + math.abs(p[3] - q[3]) < 1e-3
end
local function pathVel(path, i)
	local n = #path
	local p = path[i][2]
	if (i > 1 and samePt(path[i - 1][2], p)) or (i < n and samePt(path[i + 1][2], p)) then
		return { 0, 0, 0 }
	end
	local lo, hi, half = path[math.max(1, i - 1)], path[math.min(n, i + 1)], 1
	if i == 1 or i == n then
		half = 0.5
	end
	local dt = math.max(1e-3, hi[1] - lo[1])
	return { (hi[2][1] - lo[2][1]) / dt * half, (hi[2][2] - lo[2][2]) / dt * half, (hi[2][3] - lo[2][3]) / dt * half }
end
local function pathAt(path, f, linear)
	if f <= path[1][1] then
		return path[1][2]
	end
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		if f <= b[1] then
			local d = math.max(1e-3, b[1] - a[1])
			local u = (f - a[1]) / d
			if linear or samePt(a[2], b[2]) then
				return { a[2][1] + (b[2][1] - a[2][1]) * u, a[2][2] + (b[2][2] - a[2][2]) * u, a[2][3] + (b[2][3] - a[2][3]) * u }
			end
			local va, vb = pathVel(path, i), pathVel(path, i + 1)
			local u2, u3 = u * u, u * u * u
			local h00, h10, h01, h11 = 2 * u3 - 3 * u2 + 1, u3 - 2 * u2 + u, -2 * u3 + 3 * u2, u3 - u2
			local out = {}
			for k = 1, 3 do
				out[k] = h00 * a[2][k] + h10 * d * va[k] + h01 * b[2][k] + h11 * d * vb[k]
			end
			return out
		end
	end
	return path[#path][2]
end

local function inRanges(ranges, fi)
	for _, r in ipairs(ranges or {}) do
		if fi >= r[1] and fi < r[2] then
			return true
		end
	end
	return false
end

-- the frame actors and props show: twos (or ones inside `ones`), frozen on an impact
-- 0.1.389 (owner, 11 Dec: "smoother, it sometimes looks stuck on a frame"): poses on twos at 24 FPS changed 12 times a
-- second, each held for ~5 screen frames at 60 Hz. Now (Cfg.Twos ~= true) actors and props move on every screen frame
-- (the fractional frame); an impact still holds its pose 2 frames, a freezeFrom still holds to the end of the shot.
local function poseFrame(shot, f)
	local fi = math.floor(f)
	for _, i in ipairs(shot.impact or {}) do
		if fi >= i and fi < i + 2 then
			return i, true
		end
	end
	if Cfg.Twos ~= true then
		return f, false
	end
	if shot.pace == "ones" or inRanges(shot.ones, fi) then
		return fi, false
	end
	return fi - fi % 2, false
end

local function yawTo(dx, dz)
	return math.deg(math.atan2(-dx, -dz))
end

-- who plays an actor: you, a map NPC (by name) or an extra built from a look (one per actor id)
local function castKey(a)
	return a.player and "@player" or a.npc or (a.extra and ("#" .. (a.id or a.extra))) or nil
end

-- a value keyed by frame, eased between keys: { { f, v }, ... }
local function keyed(list, f)
	if f <= list[1][1] then
		return list[1][2]
	end
	for i = 1, #list - 1 do
		local a, b = list[i], list[i + 1]
		if f <= b[1] then
			return a[2] + (b[2] - a[2]) * ease(math.clamp((f - a[1]) / math.max(1e-3, b[1] - a[1]), 0, 1))
		end
	end
	return list[#list][2]
end

-- 0.1.224 (owner: "bring the facial expressions being built"): actors' `expr` tracks go to the face system of Fruits v3
-- F7 (players + monsters: blink, look, hurt, ...) once it exists: Shared/Modules/Faces or Controllers/Faces with
-- Set(model, name, opts) and Clear(model). Until then this finds nothing and the faces stay as they are.
local faceMod = nil
local function faces()
	if faceMod == nil then
		faceMod = false
		local shared = game:GetService("ReplicatedStorage"):FindFirstChild("Shared")
		local cands = { shared and shared:FindFirstChild("Modules") and shared.Modules:FindFirstChild("Faces"), script.Parent:FindFirstChild("Faces") }
		for _, m in ipairs(cands) do
			if m and m:IsA("ModuleScript") then
				local ok, mod = pcall(require, m)
				if ok and type(mod) == "table" and type(mod.Set) == "function" then
					faceMod = mod
					break
				end
			end
		end
	end
	return faceMod or nil
end
local function faceHook(model, name)
	local F = faces()
	if F and model then
		pcall(F.Set, model, name, { hold = true, cutscene = true })
	end
end
local function faceClear(model)
	local F = faces()
	if F and model and type(F.Clear) == "function" then
		pcall(F.Clear, model)
	end
end

-- ------------------------------------------------------------------ the player
local function run(def, ctx, opts)
	local folder = Instance.new("Folder")
	folder.Name = "Cutscene"
	folder.Parent = workspace
	ctx.folder = folder
	local fr = def.frame
	local FM = CFrame.new(fr.x or 0, 0, fr.z or 0) * CFrame.Angles(0, rad(fr.yaw or 0), 0)
	local S = fr.scale or 1.5
	-- 0.1.166: the filmed island may be culled on this client (WorldCull stashes far islands): bring it back before
	-- the ground is measured, and keep it while the cutscene runs
	pcall(WorldCull.Pin, FM.Position)
	pcall(WorldCull.Reveal, FM.Position)

	-- ground under a world (x, z): the map's walkable top, never below the sea
	local excl = { folder }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(excl, p.Character)
		end
	end
	local gcache = {}
	local function groundAt(x, z)
		local key = math.floor(x * 2) .. ":" .. math.floor(z * 2)
		if gcache[key] then
			return gcache[key]
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = excl
		local y = SEA
		local origin = V3(x, 700, z)
		for _ = 1, 10 do
			local hit = workspace:Raycast(origin, V3(0, -1400, 0), params)
			if not hit then
				break
			end
			local inst = hit.Instance
			if inst:IsA("BasePart") and inst.CanCollide and inst.Transparency < 0.95 and hit.Material ~= Enum.Material.Water then
				y = math.max(SEA, hit.Position.Y)
				break
			end
			params:AddToFilter(inst)
		end
		gcache[key] = y
		return y
	end

	-- ---------------- UI
	local gui = New("ScreenGui", { Name = "Cutscene", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 80, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	gui:SetAttribute("PxKeep", true) -- PixelUI must not swap our Fredoka subtitles / card for the tiny pixel font
	gui.Parent = player.PlayerGui
	ctx.gui = gui
	local vh = workspace.CurrentCamera.ViewportSize.Y
	local function px(k)
		return math.max(12, math.floor(vh * k + 0.5))
	end
	local BAR = 0.11
	local topBar = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, -BAR), ZIndex = 5, Parent = gui })
	local botBar = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Size = UDim2.fromScale(1, BAR), Position = UDim2.fromScale(0, 1 + BAR), ZIndex = 5, Parent = gui })
	local black = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 8, Parent = gui })
	ctx.black = black
	local white = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 4, Parent = gui })
	local function label(props)
		local t = New("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FRED,
			TextColor3 = Color3.new(1, 1, 1),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			RichText = true,
			ZIndex = 6,
			Parent = gui,
		})
		for k, v in pairs(props) do
			t[k] = v
		end
		New("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = math.max(1.5, vh / 400), Parent = t })
		return t
	end
	local who = label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1 - BAR - 0.075, 0), Size = UDim2.new(0.8, 0, 0, px(0.034)), TextSize = px(0.03), TextTransparency = 1 })
	local line = label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1 - BAR - 0.018, 0), Size = UDim2.new(0.8, 0, 0, px(0.1)), TextSize = px(0.036), TextYAlignment = Enum.TextYAlignment.Bottom, TextTransparency = 1 })
	local card = label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.44), Size = UDim2.new(1, 0, 0, px(0.13)), TextSize = px(0.12), TextColor3 = hex("ffe6a0"), TextTransparency = 1, ZIndex = 9 })
	local cardScale = New("UIScale", { Scale = 1.6, Parent = card })
	local cardLine = label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.54), Size = UDim2.new(0.8, 0, 0, px(0.05)), TextSize = px(0.034), TextTransparency = 1, ZIndex = 9 })
	card.Text = def.title or ""
	cardLine.Text = def.line or ""
	for _, t in ipairs({ who, line, card, cardLine }) do
		t:FindFirstChildOfClass("UIStroke").Transparency = 1
	end
	-- SKIP (hold)
	local skipBox = New("TextButton", { Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -px(0.025), 1, -px(0.025)), Size = UDim2.fromOffset(px(0.2), px(0.05)), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, ZIndex = 10, Parent = gui })
	New("UICorner", { CornerRadius = UDim.new(0, px(0.012)), Parent = skipBox })
	New("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.6, Thickness = 1.5, Parent = skipBox })
	local skipFill = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 10, Parent = skipBox })
	New("UICorner", { CornerRadius = UDim.new(0, px(0.012)), Parent = skipFill })
	New("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), FontFace = FRED, Text = UIS.PreferredInput == Enum.PreferredInput.Touch and "HOLD TO SKIP" or "HOLD SPACE TO SKIP", TextSize = px(0.022), TextScaled = true, TextColor3 = Color3.new(1, 1, 1), ZIndex = 11, Parent = skipBox })
	-- 0.1.392 (newbie playtest, phone): PreferredInput (the Studio phone sim reports a keyboard), and the label shrinks
	-- to fit its box ("HOLD SPACE TO SK..." was cut on a phone)
	New("UITextSizeConstraint", { MaxTextSize = px(0.022), Parent = skipBox:FindFirstChildOfClass("TextLabel") })
	local holding = { key = false, button = false }
	local skipT = 0
	table.insert(ctx.conns, skipBox.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			holding.button = true
		end
	end))
	table.insert(ctx.conns, skipBox.InputEnded:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			holding.button = false
		end
	end))
	local SKIPKEYS = { [Enum.KeyCode.Space] = true, [Enum.KeyCode.Escape] = true, [Enum.KeyCode.ButtonB] = true, [Enum.KeyCode.Return] = true }
	table.insert(ctx.conns, UIS.InputBegan:Connect(function(io)
		if SKIPKEYS[io.KeyCode] then
			holding.key = true
		end
	end))
	table.insert(ctx.conns, UIS.InputEnded:Connect(function(io)
		if SKIPKEYS[io.KeyCode] then
			holding.key = false
		end
	end))

	-- ---------------- hide the game: HUD, core GUI, controls, music
	black.BackgroundTransparency = 1
	Tween(black, 0.35, { BackgroundTransparency = 0 })
	Tween(topBar, 0.5, { Position = UDim2.fromScale(0, 0) }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	Tween(botBar, 0.5, { Position = UDim2.fromScale(0, 1) }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	task.wait(0.36)
	-- every frame: controllers switch their own ScreenGuis back on (SeaMorale saw the cutscene ship)
	local hiddenSet = {}
	local function hideGuis()
		for _, g in ipairs(player.PlayerGui:GetChildren()) do
			if g:IsA("ScreenGui") and g ~= gui and g.Enabled then
				g.Enabled = false
				if not hiddenSet[g] then
					hiddenSet[g] = true
					table.insert(ctx.hiddenGuis, g)
				end
			end
		end
	end
	hideGuis()
	-- 0.1.182: always-on-top world tags (the sea event beacon tag, WANTED, nameplates) drew over the set in Studio
	-- 0.1.228 (Studio check): every billboard, not only the always-on-top ones: the monsters' overhead name + HP bars
	-- (CreatureAnim) live outside their models and floated over the set with the monsters hidden. The cutscene's own
	-- folder + GUI keep theirs.
	local function hideTag(d)
		local world = workspace:FindFirstChild("World")
		if d:IsA("BillboardGui") and d.Enabled and not hiddenSet[d] and not d:IsDescendantOf(folder) and not d:IsDescendantOf(gui)
			and (d.AlwaysOnTop or not (world and d:IsDescendantOf(world))) then -- the map's own sprites (mist) stay
			hiddenSet[d] = true
			d.Enabled = false
			table.insert(ctx.hiddenGuis, d)
		end
	end
	-- 0.1.200: the first spawn now stands in the intro's own set (where the last shot ends): the real character would
	-- stand beside its own copy, so it goes invisible till the end (hidden after the cast is built, below) (Transparency, restored after: the camera's
	-- TransparencyController owns LocalTransparencyModifier on your own character), nameplate and gear included
	local function hideOwn(d)
		if (d:IsA("BasePart") or d:IsA("Decal")) and d.Transparency < 1 then
			table.insert(ctx.ownTransp, { d, d.Transparency })
			d.Transparency = 1
		elseif d:IsA("BillboardGui") and d.Enabled and not hiddenSet[d] then
			hiddenSet[d] = true
			d.Enabled = false
			table.insert(ctx.hiddenGuis, d)
		end
	end
	-- crew followers and pets would walk through the shots too
	for _, name in ipairs({ "CrewFollowers", "PetsFX" }) do
		local f = workspace:FindFirstChild(name)
		for _, d in ipairs(f and f:GetDescendants() or {}) do
			if (d:IsA("BasePart") or d:IsA("Decal")) and d.LocalTransparencyModifier < 1 then
				d.LocalTransparencyModifier = 1
				table.insert(ctx.hiddenParts, d)
			elseif d:IsA("BillboardGui") and d.Enabled and not hiddenSet[d] then -- their nameplates
				hiddenSet[d] = true
				d.Enabled = false
				table.insert(ctx.hiddenGuis, d)
			end
		end
	end
	for _, root in ipairs({ workspace, player.PlayerGui }) do
		for _, d in ipairs(root:GetDescendants()) do
			hideTag(d)
		end
		table.insert(ctx.conns, root.DescendantAdded:Connect(function(d)
			task.defer(hideTag, d)
		end))
	end
	for _, t in ipairs({ Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat, Enum.CoreGuiType.EmotesMenu }) do
		local okGet, was = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, t)
		if okGet and was then
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, t, false)
			table.insert(ctx.core, t)
		end
	end
	local okPm, pm = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 5)):GetControls()
	end)
	if okPm and pm then
		pm:Disable()
		ctx.controls = pm
	end
	State.bossIntroUntil = os.clock() + 3600 -- Sailing.updateAudio: music quiet
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	local cc = New("ColorCorrectionEffect", { Name = "CutsceneCC", Enabled = false, Parent = Lighting })
	local blur = New("BlurEffect", { Name = "CutsceneBlur", Size = 0, Enabled = false, Parent = Lighting })
	ctx.fx = { cc, blur }
	local fillPart = part(folder, CFrame.new(), V3(0.2, 0.2, 0.2), Color3.new(1, 1, 1))
	fillPart.Transparency = 1
	local fill = New("SpotLight", { Face = Enum.NormalId.Front, Angle = 90, Range = 80, Brightness = 0, Color = hex("a8c4ff"), Shadows = false, Parent = fillPart })

	-- ---------------- cast: you + the NPCs (clones), streamed in first
	local streamAt = {}
	for _, shot in ipairs(def.shots) do
		if not shot.sea then
			local w = FM * V3(shot.anchor[1] * S, 0, shot.anchor[2] * S)
			streamAt[math.floor(w.X / 40) .. ":" .. math.floor(w.Z / 40)] = w
		end
	end
	for _, w in pairs(streamAt) do
		pcall(player.RequestStreamAroundAsync, player, w, 3)
	end
	local cast = {}
	local char = player.Character
	for _, shot in ipairs(def.shots) do
		for _, a in ipairs(shot.actors or {}) do
			local key = castKey(a)
			if key and cast[key] == nil and a.extra then
				local spec = table.clone(Cfg.Extras and Cfg.Extras[a.extra] or {})
				for k, v in pairs(a.look or {}) do
					spec[k] = v
				end
				cast[key] = makeExtra(spec, "Cut_" .. a.id) or false
				if cast[key] and spec.flat then
					flatten(cast[key].model)
				end
			elseif key and cast[key] == nil then
				local src = a.player and char or findNpc(a.npc)
				local actor = src and makeActor(src, "Cut_" .. (a.npc or "Hero"))
				if not actor and a.npc and char then
					actor = makeActor(char, "Cut_" .. a.npc) -- the NPC did not stream in: stand-in
				end
				cast[key] = actor or false
				if src and a.npc then -- hide the real NPC while its copy acts
					table.insert(excl, src)
					for _, d in ipairs(src:GetDescendants()) do
						if d:IsA("BasePart") and d.LocalTransparencyModifier < 1 then
							d.LocalTransparencyModifier = 1
							table.insert(ctx.hiddenParts, d)
						elseif (d:IsA("BillboardGui") or d:IsA("ProximityPrompt")) and d.Enabled then
							d.Enabled = false
							table.insert(ctx.hiddenGuis, d)
						end
					end
				end
			end
		end
	end
	for _, actor in pairs(cast) do
		if actor then
			excl[#excl + 1] = actor.model
		end
	end
	-- 0.1.200: hide the real character only now: the hero's copy above was cloned from it.
	-- 0.1.224 (owner: "objects of the real world, our character and the map's NPCs are in the cutscene's shots"):
	-- one pass at the start was not enough: gear scripts write Transparency back (holster / draw), the avatar is rebuilt,
	-- a respawn brings a new body, NPCs + other players + monsters stream in while it plays. So everything alive is
	-- swept every SWEEP s till the end: your own body (Transparency, the camera owns its LocalTransparencyModifier),
	-- every other living thing (LocalTransparencyModifier), their tags and prompts.
	local ownSeen = {}
	local function hideOwnSweep(d)
		if (d:IsA("BasePart") or d:IsA("Decal")) and d.Transparency < 1 then
			if not ownSeen[d] then
				ownSeen[d] = true
				table.insert(ctx.ownTransp, { d, d.Transparency })
			end
			d.Transparency = 1
		elseif d:IsA("BillboardGui") and d.Enabled and not hiddenSet[d] then
			hideOwn(d)
		end
	end
	local liveSeen = {}
	local function hideLive(m)
		if not m or m:IsDescendantOf(folder) then
			return
		end
		for _, d in ipairs(m:GetDescendants()) do
			if (d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture")) and d.LocalTransparencyModifier < 1 then
				d.LocalTransparencyModifier = 1
				if not liveSeen[d] then
					liveSeen[d] = true
					table.insert(ctx.hiddenParts, d)
				end
			elseif (d:IsA("BillboardGui") or d:IsA("ProximityPrompt") or d:IsA("Beam") or d:IsA("ParticleEmitter")) and d.Enabled and not hiddenSet[d] then
				hiddenSet[d] = true
				d.Enabled = false
				table.insert(ctx.hiddenGuis, d)
			end
		end
	end
	local LIVE_TAGS = { "NPC", "Recruit", "CrewFollower", "ShipCrew", "Chest", "CursedFruit" }
	local function sweep()
		-- scripts switch some of them back on (mob HP bars, nameplates): keep them off
		for _, g in ipairs(ctx.hiddenGuis) do
			if g.Parent and g:IsA("LayerCollector") and g.Enabled then
				g.Enabled = false
			end
		end
		local own = player.Character
		if own then
			for _, d in ipairs(own:GetDescendants()) do
				hideOwnSweep(d)
			end
			for _, d in ipairs(player.PlayerGui:GetDescendants()) do -- nameplates drawn from the PlayerGui onto the head
				if d:IsA("BillboardGui") and d.Enabled and d.Adornee and d.Adornee:IsDescendantOf(own) then
					hideOwn(d)
				end
			end
		end
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= player then
				hideLive(pl.Character)
			end
		end
		for _, tag in ipairs(LIVE_TAGS) do
			for _, m in ipairs(CollectionService:GetTagged(tag)) do
				if m:IsDescendantOf(workspace) then
					hideLive(m)
				end
			end
		end
		for _, name in ipairs({ "Monsters", "CrewFollowers", "PetsFX", "TutorialYards", "Ships" }) do
			local f = workspace:FindFirstChild(name)
			if f then
				hideLive(f)
			end
		end
	end
	sweep()
	local SWEEP, nextSweep = 0.25, 0
	table.insert(ctx.conns, RunService.Heartbeat:Connect(function()
		local t = os.clock()
		if t >= nextSweep then
			nextSweep = t + SWEEP
			sweep()
		end
	end))

	-- 0.1.224: the set is cleared of small standing map props (crates, barrels, signs, lamps, bushes, trees) where the
	-- actors and our props stand: a circle per land shot around its points (radius from the shot's spread + CLEAR_PAD,
	-- or `clear = <studs>` on the shot, `clear = false` keeps it). Floors, paths, walls and houses stay (size + "stands on
	-- the ground" checks).
	local CLEAR_PAD, CLEAR_MIN, CLEAR_MAX = 4, 7, 24
	local zones = {}
	for _, shot in ipairs(def.shots) do
		if not shot.sea and shot.clear ~= false then
			local A = V3(shot.anchor[1] * S, 0, shot.anchor[2] * S)
			local far = 0
			local function spread(pt)
				if type(pt) == "table" and type(pt[1]) == "number" then
					far = math.max(far, math.sqrt(pt[1] * pt[1] + (pt[3] or 0) * (pt[3] or 0)))
				end
			end
			for _, a in ipairs(shot.actors or {}) do
				if not a.on then
					spread(a.at)
					for _, k in ipairs(a.path or {}) do
						spread(k[2])
					end
				end
			end
			for _, pr in ipairs(shot.props or {}) do
				if not pr.on then
					spread(pr.at)
				end
			end
			local r = type(shot.clear) == "number" and shot.clear or math.clamp(far + CLEAR_PAD, CLEAR_MIN, CLEAR_MAX)
			local w = FM * A
			table.insert(zones, { c = w, r = r })
		end
	end
	local function inZone(pos)
		for _, z in ipairs(zones) do
			if V3(pos.X - z.c.X, 0, pos.Z - z.c.Z).Magnitude < z.r then
				return true
			end
		end
		return false
	end
	local function standing(cf, size)
		local g = groundAt(cf.Position.X, cf.Position.Z)
		local bottom, top = cf.Position.Y - size.Y / 2, cf.Position.Y + size.Y / 2
		return top > g + 1.2 and bottom > g - 1.2 and size.Y < 30
	end
	local function hidePart(d)
		if d.LocalTransparencyModifier < 1 then
			d.LocalTransparencyModifier = 1
			table.insert(ctx.hiddenParts, d)
		end
		for _, g in ipairs(d:GetChildren()) do
			if (g:IsA("SurfaceGui") or g:IsA("BillboardGui") or g:IsA("ProximityPrompt") or g:IsA("PointLight") or g:IsA("SpotLight") or g:IsA("ParticleEmitter")) and g.Enabled then
				g.Enabled = false
				table.insert(ctx.hiddenGuis, g)
			end
		end
	end
	if #zones > 0 then
		local world = workspace:FindFirstChild("World")
		local roots = { world and world:FindFirstChild(def.island or "", true), workspace:FindFirstChild("Handmade") }
		-- inBig = inside a big model (a house, a dock): only whole small sub-models count there, never loose parts
		-- (a house's short wall or post would vanish)
		local function visit(inst, inBig)
			for _, d in ipairs(inst:GetChildren()) do
				if d:IsA("Model") then
					if d:FindFirstChildOfClass("Humanoid") then
						continue -- living things: the sweep above
					end
					local ok, cf, size = pcall(d.GetBoundingBox, d)
					if not ok then
						continue
					end
					local foot = math.max(size.X, size.Z)
					if foot <= 14 and inZone(cf.Position) and standing(cf, size) then
						for _, x in ipairs(d:GetDescendants()) do
							if x:IsA("BasePart") then
								hidePart(x)
							end
						end
					elseif foot > 14 then
						visit(d, true)
					end
				elseif d:IsA("BasePart") then
					if not inBig and math.max(d.Size.X, d.Size.Z) <= 5 and d.Size.Y <= 8 and inZone(d.Position) and standing(d.CFrame, d.Size) then
						hidePart(d)
					end
				elseif d:IsA("Folder") then
					visit(d, inBig)
				end
			end
		end
		for _, r in ipairs(roots) do
			if r then
				visit(r, false)
			end
		end
	end

	-- ---------------- per shot
	local shotIdx, sc = 0, nil
	local rnd = Random.new(11)

	local function setupShot(shot)
		local sf = Instance.new("Folder")
		sf.Name = "Shot" .. (shot.n or 0)
		sf.Parent = folder
		local A = V3(shot.anchor[1] * S, 0, shot.anchor[2] * S)
		local aw = FM * A
		local ag = shot.anchorY or (shot.sea and SEA) or groundAt(aw.X, aw.Z)
		local s = { def = shot, folder = sf, props = {}, actors = {}, propCF = {}, temp = {}, lastF = shot.from - 0.001 }
		function s.point(p, snap, onCF)
			if onCF then
				return onCF * V3(p[1], p[2], p[3])
			end
			local lx, lz = A.X + p[1], A.Z + p[3]
			if snap then
				local w = FM * V3(lx, 0, lz)
				return FM * V3(lx, groundAt(w.X, w.Z) + p[2], lz)
			end
			return FM * V3(lx, ag + p[2], lz)
		end
		function s.rot(spec, at, onCF, ids)
			local yaw = spec.yaw
			if yaw == nil then
				local f = spec.face
				if type(f) == "string" and ids[f] then
					yaw = yawTo(ids[f][1] - at[1], ids[f][3] - at[3])
				elseif type(f) == "table" then
					yaw = yawTo(f[1] - at[1], f[2] - at[3])
				else
					yaw = 0
				end
			end
			local r = spec.rot or { 0, 0, 0 }
			local tilt = CFrame.Angles(rad(r[1] or 0), 0, 0) * CFrame.Angles(0, 0, rad(r[3] or 0))
			if onCF then
				return onCF.Rotation * CFrame.Angles(0, rad(yaw), 0) * tilt
			end
			return CFrame.Angles(0, rad((fr.yaw or 0) + yaw), 0) * tilt
		end
		-- map pieces that would clash with a prop (the island's own flag where ours goes up): hidden till the end
		local function hidePart(d)
			if d.LocalTransparencyModifier >= 1 then
				return
			end
			d.LocalTransparencyModifier = 1
			table.insert(ctx.hiddenParts, d)
			for _, g in ipairs(d:GetChildren()) do
				if g:IsA("SurfaceGui") and g.Enabled then
					g.Enabled = false
					table.insert(ctx.hiddenGuis, g)
				end
			end
		end
		for _, h in ipairs(shot.hide or {}) do
			local c = s.point(h.at or { 0, 0, 0 }, true)
			local world = workspace:FindFirstChild("World")
			local isl = world and world:FindFirstChild(def.island or "", true)
			-- cutscenes v3 (owner: "only ONE flag, the one hoisted up the pole"): { flags = true } hides every flag of
			-- the island (Kit.Flag / emblem flag cloths, their poles and finials) till the end of the cutscene
			if h.flags and isl then
				local poles = {}
				for _, d in ipairs(isl:GetDescendants()) do
					if d:IsA("BasePart") and d.Material == Enum.Material.Fabric and d.Size.Z < 0.6 and d.Size.Y > 0.5
						and (d:HasTag("IslandFlag") or math.abs(d.Size.X / d.Size.Y - 5 / 3.2) < 0.08) then
						local k = d.Size.X / 5
						hidePart(d)
						table.insert(poles, { p = (d.CFrame * CFrame.new(-(d.Size.X / 2 + 0.3 * k), 0, 0)).Position, k = k, top = d.Position.Y + d.Size.Y / 2 })
					end
				end
				for _, d in ipairs(#poles > 0 and isl:GetDescendants() or {}) do
					if d:IsA("BasePart") and math.max(d.Size.X, d.Size.Z) < 2 then
						for _, pl in ipairs(poles) do
							local dp = d.Position
							-- the pole (a tall thin part on the cloth's inner edge) and the finial above the cloth; never ground blocks
							local tall = d.Size.Y > 2.5 * math.max(d.Size.X, d.Size.Z)
							if V3(dp.X - pl.p.X, 0, dp.Z - pl.p.Z).Magnitude < 1.1 * pl.k and (tall or dp.Y > pl.top - 0.2 * pl.k) then
								hidePart(d)
								break
							end
						end
					end
				end
			end
			for _, d in ipairs(not h.flags and isl and isl:GetDescendants() or {}) do
				if d:IsA("BasePart") and d.LocalTransparencyModifier < 1 and math.max(d.Size.X, d.Size.Z) < (h.max or 9) then
					local dp = d.Position
					if V3(dp.X - c.X, 0, dp.Z - c.Z).Magnitude < (h.r or 4) and dp.Y > c.Y - 1 then
						d.LocalTransparencyModifier = 1
						table.insert(ctx.hiddenParts, d)
						for _, g in ipairs(d:GetChildren()) do
							if g:IsA("SurfaceGui") and g.Enabled then
								g.Enabled = false
								table.insert(ctx.hiddenGuis, g)
							end
						end
					end
				end
			end
		end
		-- props
		for _, p in ipairs(shot.props or {}) do
			local o = p.opt or {}
			local model, top, splinters
			if p.kind == "ship" then
				model, top, splinters = Build.ship(sf, o)
				if o.wake then -- under way: bow spray + froth along the hull
					SeaFX.Wake(model, { power = o.wake })
				end
			elseif Build[p.kind] then
				model = Build[p.kind](sf, o)
			end
			if model then
				if p.scale and p.scale ~= 1 then
					pcall(function() -- relative: Build.gull already normalised its size
						model:ScaleTo(model:GetScale() * p.scale)
					end)
				end
				table.insert(s.props, { spec = p, model = model, top = top, splinters = splinters, anim = PropAnim[model] })
			end
		end
		-- actors
		for _, a in ipairs(shot.actors or {}) do
			local actor = cast[castKey(a)]
			if actor then
				actor.model.Parent = sf.Parent -- lives across shots in the main folder
				local entry = { spec = a, actor = actor, clip = nil, track = nil, held = {} }
				for side, kind in pairs(a.hold or {}) do
					local hand = actor.model:FindFirstChild(side == "L" and "LeftHand" or "RightHand")
					local ho = (a.holdOpt and a.holdOpt[side]) or {}
					local lm = hand and Build[kind] and Build[kind](sf, ho)
					if lm then
						local base, off = hand, CFrame.new(0, -0.35, 0)
						local torso = ho.shoulder and actor.model:FindFirstChild("UpperTorso")
						if torso then -- 0.1.189: slung over that shoulder, neck in the fist, the bag down the back
							base, off = torso, SHOULDER_SACK[side]
						end
						lm:PivotTo(base.CFrame * off)
						local proot = lm:FindFirstChild("PaperRoot")
						for _, bp in ipairs(lm:GetDescendants()) do
							if bp:IsA("BasePart") then
								if proot and bp:GetAttribute("GVPaperStrip") then -- a bending sheet: hinged to its root
									New("Weld", { Name = "GVPaperWeld", Part0 = proot, Part1 = bp, C0 = proot.CFrame:ToObjectSpace(bp.CFrame), Parent = bp })
								else
									New("WeldConstraint", { Part0 = base, Part1 = bp, Parent = bp })
								end
								bp.Anchored = false
								bp.Massless = true
							end
						end
						if PropAnim[lm] then
							s.heldAnims = s.heldAnims or {}
							table.insert(s.heldAnims, PropAnim[lm])
						end
					end
				end
				table.insert(s.actors, entry)
			end
		end
		-- cutscenes v3: ambience beds of the shot (looping licensed recordings, Config/Sounds Cut*), crossfaded per
		-- shot on channels cutBed1..3: { { "Key", gain [, fade] } }
		for i = 1, 3 do
			local b = shot.beds and shot.beds[i]
			Audio.Loop("cutBed" .. i, b and b[1] or nil, b and b[3] or 1.2, b and b[2] or 1)
		end
		-- the place: time of day, storm, rain
		Atmos.SetClock(shot.clock)
		Atmos.HoldStorm(shot.storm or 0)
		if shot.rain then
			local rp = part(sf, CFrame.new(), V3(160, 1, 160), Color3.new(1, 1, 1))
			rp.Transparency = 1
			s.rainPart = rp
			local e = emitter(rp, {
				Texture = Textures.px_square or Textures.px_cube,
				Rate = shot.rain,
				Lifetime = NumberRange.new(0.7, 0.9),
				Speed = NumberRange.new(110, 130),
				EmissionDirection = Enum.NormalId.Bottom,
				Orientation = Enum.ParticleOrientation.VelocityParallel,
				Size = NumberSequence.new(0.12),
				Squash = NumberSequence.new(3),
				Transparency = NumberSequence.new(0.35),
				Color = ColorSequence.new(hex("b8d4e8")),
				LightEmission = 0.25,
			})
			e.Enabled = true
		end
		return s
	end

	local function teardownShot(s)
		for _, e in ipairs(s.actors) do
			if e.track then
				e.track:Stop(0)
			end
			if e.prev then
				e.prev:Stop(0)
				e.prev = nil
			end
			if e.expr then
				faceClear(e.actor.model)
				e.expr = nil
			end
			if e.breath then
				e.breath:Clear()
			end
			e.actor.model.Parent = nil
		end
		s.folder:Destroy()
	end

	-- where the props are on frame fq (rocking on twos)
	-- cutscenes v3 (owner: "actually rowing, with a stroke rhythm and oars hitting the water (splash)"): a rowboat prop
-- with oars = "<actor id>" has its oars driven by that rower's hands: each oar runs from the hand through its lock,
-- the blade sweeps out beyond; during the drive half of the stroke the blade is buried, on the recovery it lifts and
-- feathers flat. The catch (blade into the water) throws a splash + an oar sound, the release a few drips.
local SEA_Y = 0
local function rowOars(s, e, fq)
	local a
	for _, x in ipairs(s.actors) do
		if x.spec.id == e.spec.oars then
			a = x
		end
	end
	local m = e.model
	if not (a and a.actor and a.actor.model) then
		return
	end
	local hands = { a.actor.model:FindFirstChild("LeftHand"), a.actor.model:FindFirstChild("RightHand") }
	local cf = m:GetPivot()
	local period = e.spec.oarPeriod or 24
	local ph = ((fq - (e.spec.oarPhase or 0)) % period) / period -- 0 = catch, 0.5 = finish
	local dip = math.sin(math.min(ph, 0.5) * 2 * math.pi) -- 0..1..0 through the drive
	local lift = ph > 0.5 and math.sin((ph - 0.5) * 2 * math.pi) or 0
	e.oarWet = e.oarWet or {}
	for k, sx in ipairs({ -1, 1 }) do
		local oar, blade = m:FindFirstChild(sx < 0 and "OarL" or "OarR"), m:FindFirstChild(sx < 0 and "BladeL" or "BladeR")
		local lock = (cf * CFrame.new(sx * 1.35, 0.8, 0.6)).Position
		local hand
		for _, h in ipairs(hands) do
			if h and (not hand or (h.Position - lock).Magnitude < (hand.Position - lock).Magnitude) then
				hand = h
			end
		end
		if oar and blade and hand then
			local hp = hand.Position
			local flat = Vector3.new(lock.X - hp.X, 0, lock.Z - hp.Z)
			if flat.Magnitude < 0.05 then
				flat = cf:VectorToWorldSpace(Vector3.new(sx, 0, 0))
			end
			local out = flat.Unit
			local tipY = SEA_Y + 0.35 - 0.75 * dip + 0.9 * lift
			local tip = lock + out * 3.4
			tip = Vector3.new(tip.X, tipY, tip.Z)
			local mid = (hp + tip) / 2
			local len = (tip - hp).Magnitude
			local look = CFrame.lookAt(mid, tip)
			oar.CFrame = look
			oar.Size = Vector3.new(0.18, 0.18, len)
			-- the blade: square to the water while it pulls, feathered flat on the way back
			local feather = rad(90 * (1 - dip) * (ph > 0.5 and 1 or 0.3))
			blade.CFrame = CFrame.lookAt(tip - (tip - hp).Unit * 0.5, tip) * CFrame.Angles(0, 0, rad(90) - feather)
			local wet = tipY < SEA_Y + 0.05
			if wet and not e.oarWet[k] then
				burst(s.folder, "splash", Vector3.new(tip.X, SEA_Y + 0.2, tip.Z), 14)
				Audio.Play(k == 1 and "CutOarStroke" or "CutOarStroke2", { volume = 0.7, pos = tip })
			elseif not wet and e.oarWet[k] then
				burst(s.folder, "splash", Vector3.new(tip.X, SEA_Y + 0.1, tip.Z), 5)
			end
			e.oarWet[k] = wet
		end
	end
end

local function propCF(s, entry, fq)
		local p = entry.spec
		local ids = {}
		local onCF = p.on and s.propCF[p.on]
		local at = p.path and pathAt(p.path, fq, p.linear) or p.at or { 0, 0, 0 }
		local pos = s.point(at, not p.abs and onCF == nil, onCF)
		local cf = CFrame.new(pos) * s.rot(p, at, onCF, ids)
		if p.rock then
			local per = p.rock[3] or 60
			local ph = fq / per * math.pi * 2
			cf = cf * CFrame.new(0, 0.9 * math.sin(ph + 0.5), 0) * CFrame.Angles(rad(p.rock[1] * math.sin(ph)), 0, rad(p.rock[2] * math.sin(ph * 0.8 + 1.3)))
		end
		-- cutscenes v3: surge = { period, amp, pitch, phase }: a rowed boat runs on in pulses, fastest mid-stroke, and
		-- noses up a little as the blades pull (period = the rowing clip's cycle in frames)
		if p.surge then
			local ph = (fq - (p.surge.phase or 6)) / (p.surge.period or 24) * math.pi * 2
			cf = cf * CFrame.new(0, 0, -(p.surge.amp or 0.5) * math.sin(ph)) * CFrame.Angles(rad((p.surge.pitch or 1.2) * math.cos(ph)), 0, 0)
		end
		-- cutscenes v3: opt.capsize = { from, to, rollDeg, sinkStuds }: the ship rolls over onto its side (about its keel
		-- line, slow then faster) and settles under the sea
		local cap = p.opt and p.opt.capsize
		if cap and fq > cap[1] then
			local k = math.clamp((fq - cap[1]) / math.max(1, cap[2] - cap[1]), 0, 1)
			local kr = k * k * (3 - 2 * k)
			cf = cf * CFrame.new(0, -(cap[4] or 0) * k * k, 0) * CFrame.new(0, -3, 0) * CFrame.Angles(0, 0, rad((cap[3] or -140) * kr)) * CFrame.new(0, 3, 0)
		end
		if p.hop then
			cf = cf * CFrame.new(0, math.abs(math.sin(fq * 0.35)) * 0.35, 0)
		end
		if p.flap then -- a flying gull: bob + wobble on its wings
			cf = cf * CFrame.new(0, math.sin(fq * 0.9) * 0.25, 0) * CFrame.Angles(0, 0, rad(10 * math.sin(fq * 0.9)))
		end
		local ak = p.attach and keyAt(p.attach, fq)
		if ak then -- { f, "<actor id>", "<part>" } or { f, "@<prop id>" }, [ {offset}, {rot} ]
			local target = nil
			if string.sub(ak[2], 1, 1) == "@" then
				target = s.propCF[string.sub(ak[2], 2)]
			else
				for _, e in ipairs(s.actors) do
					if e.spec.id == ak[2] then
						local bp = e.actor.model:FindFirstChild(ak[3] or "RightHand")
						target = bp and bp.CFrame
					end
				end
			end
			if target then
				local o = ak[4] or { 0, -0.4, 0 }
				cf = target * CFrame.new(o[1], o[2], o[3]) * R3(ak[5] or { 0, 0, 0 })
			end
		end
		if p.grabAt and fq >= p.grabAt[1] then
			local a = nil
			for _, e in ipairs(s.actors) do
				if e.spec.id == p.grabAt[2] then
					a = e
				end
			end
			local hand = a and a.actor.model:FindFirstChild(p.grabAt[3] or "RightHand")
			if hand then
				cf = hand.CFrame * CFrame.new(0, -0.45, 0) * CFrame.Angles(rad(90), 0, 0)
			end
		end
		return cf
	end

	local function updateProps(s, fq)
		for _, fn in ipairs(s.heldAnims or {}) do
			fn(fq)
		end
		for _, e in ipairs(s.props) do
			local cf = propCF(s, e, fq)
			if e.spec.id then
				s.propCF[e.spec.id] = cf
			end
			local k = 0
			if e.top then
				local o = e.spec.opt or {}
				if o.broken then
					k = -1
				elseif o.breakAt and fq >= o.breakAt then
					k = math.clamp((fq - o.breakAt) / math.max(1, (o.breakTo or o.breakAt + 10) - o.breakAt), 0, 1)
					k = k * k -- falls faster and faster
				end
				e.top.Parent = k >= 0 and e.model or nil
				e.splinters.Parent = k ~= 0 and e.model or nil
			end
			if e.spec.show then -- { from [, to] }: the prop is there only inside the window
				local on = fq >= e.spec.show[1] and (e.spec.show[2] == nil or fq < e.spec.show[2])
				e.model.Parent = on and s.folder or nil
			end
			e.model:PivotTo(cf)
			if e.anim then
				e.anim(fq, cf)
			end
			if e.spec.oars then
				rowOars(s, e, fq)
			end
			if e.top and k >= 0 then -- hinge at the break point (0, 13, 5), the spar's centre 10.5 above it
				local fall = (e.spec.opt or {}).fall or 1 -- cutscenes v3: -1 = the mast falls to port (the way the wave pushes)
				e.top:PivotTo(cf * CFrame.new(0, 13, 5) * CFrame.Angles(rad(30 * k), 0, rad(-75 * k * fall)) * CFrame.new(0, 10.5 - 1.2 * k, 0) * CFrame.Angles(0, 0, math.pi / 2))
			end
		end
	end

	local function updateActors(s, fq)
		local ids = {}
		for _, e in ipairs(s.actors) do
			if e.spec.id then
				ids[e.spec.id] = e.spec.path and pathAt(e.spec.path, fq, e.spec.linear) or e.spec.at or { 0, 0, 0 }
			end
		end
		for _, e in ipairs(s.actors) do
			local a = e.spec
			local onCF = a.on and s.propCF[a.on]
			local at = a.path and pathAt(a.path, fq, a.linear) or a.at or { 0, 0, 0 }
			local pos = s.point(at, not a.abs and onCF == nil, onCF)
			local R = a.turn and s.rot({ yaw = keyed(a.turn, fq), rot = a.rot }, at, onCF, ids) or s.rot(a, at, onCF, ids)
			local cf
			if a.lift then
				cf = CFrame.new(pos + V3(0, a.lift, 0)) * R
			else
				cf = CFrame.new(pos) * R * CFrame.new(0, e.actor.hip, 0)
			end
			if a.spin then -- cutscenes v3: { { f, { pitch, yaw, roll } } } through the keys, about the body's root (a tumble, a roll)
				local sp = pathAt(a.spin, fq)
				cf = cf * CFrame.Angles(0, rad(sp[2]), 0) * CFrame.Angles(rad(sp[1]), 0, 0) * CFrame.Angles(0, 0, rad(sp[3]))
			end
			e.actor.model:PivotTo(cf)
			-- the clip: speed 0, time set by hand (twos)
			local ek = a.expr and keyAt(a.expr, fq)
			if ek and e.expr ~= ek then
				e.expr = ek
				faceHook(e.actor.model, ek[2])
			end
			-- 0.1.224: a new clip blends in over BLEND frames from the last pose of the one before (it held frozen) instead
			-- of a hard cut; a clip key { f, "Clip", speed, "cut" } snaps (an impact, a camera cut on the same frame)
			local ck = keyAt(a.clips or {}, fq)
			if ck then
				if e.clip ~= ck then
					if e.prev then
						e.prev:Stop(0)
						e.prev = nil
					end
					local blend = e.track ~= nil and ck[4] ~= "cut" and fq > ck[1] - 0.5 and fq < ck[1] + BLEND
					if e.track and blend then
						e.prev, e.prevFrom = e.track, ck[1]
					elseif e.track then
						e.track:Stop(0)
					end
					e.clip = ck
					e.track = Anim.Track(e.actor.hum, ck[2])
					if e.prev and e.prev == e.track then -- the same clip again (tracks are cached): no blend
						e.prev, blend = nil, false
					end
					if e.track then
						e.track:Play(0, blend and 0.001 or 1, 0)
					end
					e.hold = nil
				end
				local tr = e.track
				if tr then
					local t = (fq - ck[1]) / FPS * (ck[3] or 1)
					local len = e.hold and e.hold.len or tr.Length
					-- 0.1.389: a one-shot clip that is over used to freeze on its last pose till the next clip key (a
					-- statue under the talk lines). Its "_Hold" twin (Config/AnimClips: the same last pose breathing in a
					-- slow loop) takes over on the same frame: same pose, so no blend is needed
					if len > 0 and not tr.Looped and not e.hold and not e.prev and t >= len - 1 / 60 then
						local ht = Anim.Clips[ck[2] .. "_Hold"] and Anim.Track(e.actor.hum, ck[2] .. "_Hold")
						if ht and ht ~= tr and ht.Length > 0 then
							e.hold = { len = len }
							tr:Stop(0)
							ht:Play(0, 1, 0)
							e.track, tr = ht, ht
						end
					end
					if e.hold then
						tr.TimePosition = math.max(0, t - e.hold.len) % tr.Length
					elseif len > 0 then
						t = tr.Looped and (t % len) or math.min(t, len - 1 / 60)
						tr.TimePosition = t
					end
					tr:AdjustSpeed(0)
				end
				if e.prev then
					local k = math.clamp((fq - e.prevFrom) / BLEND, 0, 1)
					k = k * k * (3 - 2 * k)
					if k >= 1 then
						e.prev:Stop(0)
						e.prev = nil
						if tr then
							tr:AdjustWeight(1, 0)
						end
					else
						e.prev:AdjustWeight(math.max(0.001, 1 - k), 0)
						e.prev:AdjustSpeed(0)
						if tr then
							tr:AdjustWeight(math.max(0.001, k), 0)
						end
					end
				end
			end
		end
	end

	local function updateCamera(s, f, shake)
		local keys = s.def.cam
		local a, b = keys[1], keys[#keys]
		local ia = 1
		for i = 1, #keys - 1 do
			if f >= keys[i][1] and f <= keys[i + 1][1] then
				a, b, ia = keys[i], keys[i + 1], i
			end
		end
		local k = (b[1] > a[1]) and ease(math.clamp((f - a[1]) / (b[1] - a[1]), 0, 1)) or 0
		local u = (b[1] > a[1]) and math.clamp((f - a[1]) / (b[1] - a[1]), 0, 1) or 0
		-- Studio-only camera probe: the local player's "CutsceneCam" attribute = "on|x,y,z|lx,ly,lz|fov[|snap]"
		-- (on = a prop id or "" for the anchor) replaces this shot's keys while a scrub holds the frame
		local probe = RunService:IsStudio() and Players.LocalPlayer:GetAttribute("CutsceneCam")
		if type(probe) == "string" and probe ~= "" then
			local p = string.split(probe, "|")
			local function v(str)
				local n = string.split(str or "", ",")
				return { tonumber(n[1]) or 0, tonumber(n[2]) or 0, tonumber(n[3]) or 0 }
			end
			local key = { f, v(p[2]), v(p[3]), tonumber(p[4]) or 50, on = (p[1] ~= "" and p[1]) or nil, snap = p[5] == "snap" or nil }
			a, b, k, u = key, key, 0, 0
		end
		-- a camera riding the ship follows it on ones (the ship itself steps on twos)
		local function resolve(key)
			local onCF = nil
			if key.on then
				for _, e in ipairs(s.props) do
					if e.spec.id == key.on then
						onCF = propCF(s, e, f)
					end
				end
			end
			return s.point(key[2], key.snap and onCF == nil, onCF), s.point(key[3], key.snap and onCF == nil, onCF)
		end
		local pa, la = resolve(a)
		local pb, lb = resolve(b)
		local pos, look = pa:Lerp(pb, k), la:Lerp(lb, k)
		local roll = (a.roll or 0) + ((b.roll or 0) - (a.roll or 0)) * k
		-- 0.1.389 (owner: "smoother"): smoothstep per segment stopped the camera dead on every key (move, stop, move).
		-- Now a Hermite curve through the keys, as the actor paths: a key in the middle of a move keeps its speed, a
		-- held key (same spot + aim twice) or the shot's first / last key eases at half speed (never a dead stop), and
		-- a key on the same frame as its neighbour (a cut inside the shot) does not pull the curve across the cut
		if a ~= b and b[1] > a[1] and keys[ia] == a and keys[ia + 1] == b then
			local function at(i)
				local key = keys[i]
				if not key then
					return nil
				end
				local p, l = resolve(key)
				return { t = key[1], p = p, l = l, fov = key[4] or 50, roll = key.roll or 0 }
			end
			local K = { [ia - 1] = at(ia - 1), [ia] = at(ia), [ia + 1] = at(ia + 1), [ia + 2] = at(ia + 2) }
			local function same(x, y)
				return (x.p - y.p).Magnitude < 1e-3 and (x.l - y.l).Magnitude < 1e-3 and math.abs(x.fov - y.fov) < 1e-3
			end
			local function vel(i, field)
				local c = K[i]
				local lo, hi = K[i - 1], K[i + 1]
				if lo and lo.t >= c.t then -- a cut on the same frame: that side does not count
					lo = nil
				end
				if hi and hi.t <= c.t then
					hi = nil
				end
				if (lo and same(lo, c)) or (hi and same(hi, c)) or not (lo or hi) then
					return nil -- a held key: stop there
				end
				local half = (lo and hi) and 1 or 0.5
				lo, hi = lo or c, hi or c
				return (hi[field] - lo[field]) / (hi.t - lo.t) * half
			end
			local d = b[1] - a[1]
			local u2, u3 = u * u, u * u * u
			local h00, h10, h01, h11 = 2 * u3 - 3 * u2 + 1, u3 - 2 * u2 + u, -2 * u3 + 3 * u2, u3 - u2
			local function herm(field)
				local va, vb = vel(ia, field), vel(ia + 1, field)
				local A, B = K[ia][field], K[ia + 1][field]
				local zero = A * 0
				return h00 * A + h10 * d * (va or zero) + h01 * B + h11 * d * (vb or zero)
			end
			pos, look = herm("p"), herm("l")
			roll = herm("roll")
			s.camFov = herm("fov")
		else
			s.camFov = nil
		end
		local cf = CFrame.lookAt(pos, look) * CFrame.Angles(0, 0, rad(roll))
		if shake then
			cf = cf * CFrame.new(rnd:NextNumber(-0.35, 0.35), rnd:NextNumber(-0.35, 0.35), 0) * CFrame.Angles(0, 0, rad(rnd:NextNumber(-2, 2)))
		end
		cam.CFrame = cf
		cam.Focus = cf -- WorldCull + level of detail follow the camera's focus
		local night = s.def.clock and (s.def.clock >= 19 or s.def.clock < 5)
		if s.def.underwater then -- the camera sits in the dark sea: a teal key so the hero + pendant read
			fill.Brightness, fill.Color = s.def.fill or 2.4, hex("7fe0d8")
		else
			-- run 4: 2.8 only for the storm (rain + dark clouds); a plain night blew out a white hat / hair near the lens
			fill.Brightness, fill.Color = night and (s.def.fill or (s.def.storm and 2.8 or 1.3)) or 0, hex("a8c4ff")
			if s.def.interior then -- lamp-lit sets: a faint warm fill only if the shot asks (the blue one washed out white hair)
				fill.Brightness, fill.Color = s.def.fill or 0, hex("ffd8a8")
			end
		end
		fillPart.CFrame = cf * CFrame.new(0, 1.5, 1)
		cam.FieldOfView = s.camFov or ((a[4] or 50) + ((b[4] or 50) - (a[4] or 50)) * k)
		if s.rainPart then
			s.rainPart.CFrame = CFrame.new(pos + V3(0, 45, 0))
		end
	end

	-- cutscenes v3: spoken lines. Cfg.Voice = "tts" reads a shot's line with Roblox AudioTextToSpeech (def.voices[who]
	-- = { voice = "<VoiceId>", pitch, speed }); off until the owner picks the voice source (Plan: cutscenes-v3)
	-- 0.1.450: ElevenLabs lines first: Config/Sounds S.CutLines maps the exact line text to a voiced take (SheetCutVoice);
	-- a rewritten line has no take and falls back to Roblox TTS with def.voices[who]
	local function speak(shot)
		if not Cfg.Voice or not shot.line then
			return
		end
		local key = Sounds.CutLines and Sounds.CutLines[shot.speech or shot.line]
		if key and Audio.Has(key) then
			local sound = Audio.Play(key, { volume = 1 })
			if sound then
				table.insert(ctx.sounds, sound)
			end
			return
		end
		local v = def.voices and def.voices[shot.who or ""]
		if not v then
			return
		end
		pcall(function()
			local tts = Instance.new("AudioTextToSpeech")
			tts.Text = shot.speech or shot.line
			tts.VoiceId = tostring(v.voice or "1")
			tts.Pitch = v.pitch or 1
			tts.Speed = v.speed or 1
			tts.Volume = (v.volume or 1.4) * Audio.GroupVolume("Voice") -- 0.1.452: follows the Voices slider
			local out = Instance.new("AudioDeviceOutput")
			local wire = Instance.new("Wire")
			tts.Parent, out.Parent, wire.Parent = folder, folder, folder
			wire.SourceInstance, wire.TargetInstance = tts, out
			tts:Play()
		end)
	end

	local function crossed(s, e, f)
		return s.lastF < e and f >= e
	end

	local function events(s, f, fi)
		local shot = s.def
		for _, snd in ipairs(shot.sounds or {}) do
			if crossed(s, snd[1], f) then
				local sound = Audio.Play(snd[2], { volume = snd[3] or 1, pitch = snd[4] })
				if sound then
					table.insert(ctx.sounds, sound)
				end
			end
		end
		-- the score: def.music = { { f, "Key" | false, gain, fade } } crossfades the cutMusic channel on that frame
		for _, mk in ipairs(def.music or {}) do
			if crossed(s, mk[1], f) then
				Audio.Loop("cutMusic", mk[2] or nil, mk[4] or 1.5, mk[3] or 1)
			end
		end
		for _, fl in ipairs(shot.flashes or {}) do
			if crossed(s, fl, f) then
				Atmos.Flash(1)
				local at = s.point({ rnd:NextNumber(-60, 60), 0, rnd:NextNumber(-140, -80) }, false)
				table.insert(s.temp, { model = bolt(s.folder, at, rnd), untilF = fl + 3 })
				white.BackgroundTransparency = 0.55
			end
		end
		for _, fx in ipairs(shot.fx or {}) do
			if crossed(s, fx[1], f) then
				local onCF = fx.on and s.propCF[fx.on]
				if fx[2] == "breath" then -- bubbles from an actor's mouth (fx.actor = its id)
					for _, e in ipairs(s.actors) do
						if e.spec.id == fx.actor then
							mouthBubbles(e, fx.n)
						end
					end
				elseif fx[2] == "plunge" then
					plunge(s.point(fx.at, not fx.abs and onCF == nil, onCF), fx.power)
				else
					burst(s.folder, fx[2], s.point(fx.at, not fx.abs and onCF == nil, onCF), fx.n)
				end
			end
		end
		for i = #s.temp, 1, -1 do
			if fi >= s.temp[i].untilF then
				s.temp[i].model:Destroy()
				table.remove(s.temp, i)
			end
		end
		white.BackgroundTransparency = math.min(1, white.BackgroundTransparency + 0.15)
		-- subtitle
		if shot.line and f >= (shot.lineFrom or shot.from) and not s.lineShown then
			s.lineShown = true
			who.Text = string.upper(shot.who == "@player" and player.DisplayName or shot.who or "")
			who.TextColor3 = (def.whoColor and def.whoColor[shot.who or ""]) or hex("ffd65a")
			line.Text = shot.line
			speak(shot)
			for _, t in ipairs({ who, line }) do
				Tween(t, 0.25, { TextTransparency = 0 })
				Tween(t:FindFirstChildOfClass("UIStroke"), 0.25, { Transparency = 0 })
			end
		end
		-- fades + blur
		local a = 1
		if shot.fadeIn and f < shot.fadeIn[2] then
			a = math.clamp((f - shot.fadeIn[1]) / (shot.fadeIn[2] - shot.fadeIn[1]), 0, 1)
		end
		if shot.fadeOut and f >= shot.fadeOut[1] then
			a = math.min(a, 1 - math.clamp((f - shot.fadeOut[1]) / (shot.fadeOut[2] - shot.fadeOut[1]), 0, 1))
		end
		if s.def.from == 0 then
			a = math.min(a, math.clamp(f / 12, 0, 1)) -- out of the black we loaded behind
		end
		black.BackgroundTransparency = a
		if shot.blur then
			local bk = math.clamp((f - shot.blur[1]) / (shot.blur[2] - shot.blur[1]), 0, 1)
			blur.Enabled = bk < 1
			blur.Size = (shot.blur[3] or 20) * (1 - ease(bk))
		else
			blur.Enabled = false
		end
		-- title card
		if def.card and f >= def.card.from and not ctx.cardShown then
			ctx.cardShown = true
			Tween(card, 0.35, { TextTransparency = 0 })
			Tween(card:FindFirstChildOfClass("UIStroke"), 0.35, { Transparency = 0 })
			Tween(cardScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			-- 0.1.452: the game's main theme (violin + piano) swells under every Origin title card; def.cardTheme = false keeps the score
			if def.cardTheme ~= false and Audio.Has("MusicMain") then
				Audio.Loop("cutMusic", "MusicMain", 1.8, 1)
			end
			task.delay(0.5, function()
				if cardLine.Parent then
					local nk = Cfg.Voice and def.line and Sounds.CutLines and Sounds.CutLines[def.line] -- 0.1.450: the narrator reads the tagline
					if nk and Audio.Has(nk) then
						local sound = Audio.Play(nk, { volume = 1 })
						if sound then
							table.insert(ctx.sounds, sound)
						end
					end
					Tween(cardLine, 0.6, { TextTransparency = 0 })
					Tween(cardLine:FindFirstChildOfClass("UIStroke"), 0.6, { Transparency = 0 })
				end
			end)
			Tween(who, 0.3, { TextTransparency = 1 })
			Tween(line, 0.3, { TextTransparency = 1 })
		end
	end

	local function hideLine()
		for _, t in ipairs({ who, line }) do
			Tween(t, 0.15, { TextTransparency = 1 })
			Tween(t:FindFirstChildOfClass("UIStroke"), 0.15, { Transparency = 1 })
		end
	end

	-- ---------------- preload (0.1.389): every clip an actor plays (and its "_Hold" twin) is built + loaded onto that
	-- actor's Animator now, under the black, instead of on the frame its key comes up (a runtime build + LoadAnimation
	-- mid-shot stalled a frame or more); textures / decals of the cast go through ContentProvider
	do
		local want = {}
		for _, shot in ipairs(def.shots) do
			for _, a in ipairs(shot.actors or {}) do
				local actor = cast[castKey(a)]
				if actor and actor.hum then
					for _, ck in ipairs(a.clips or {}) do
						if type(ck[2]) == "string" then
							want[actor.hum] = want[actor.hum] or {}
							want[actor.hum][ck[2]] = true
							if Anim.Clips[ck[2] .. "_Hold"] then
								want[actor.hum][ck[2] .. "_Hold"] = true
							end
						end
					end
				end
			end
		end
		for hum, names in pairs(want) do
			for name in pairs(names) do
				pcall(Anim.Track, hum, name)
			end
		end
		local assets = {}
		for _, actor in pairs(cast) do
			if actor and actor.model then
				for _, d in ipairs(actor.model:GetDescendants()) do
					if d:IsA("Decal") or d:IsA("Texture") or d:IsA("SpecialMesh") or d:IsA("MeshPart") or d:IsA("SurfaceAppearance") then
						table.insert(assets, d)
					end
				end
			end
		end
		if #assets > 0 then
			task.spawn(pcall, function()
				game:GetService("ContentProvider"):PreloadAsync(assets)
			end)
		end
	end

	-- ---------------- play
	local skipped = false
	local lastClock = os.clock()
	-- 0.1.389: the frame counter advances by at most 1/20 s of a screen frame, so a stall (a shot's set being built,
	-- a hitch) pauses the scene for that moment instead of jumping ahead past the frames it missed
	local fClock = 0
	while true do
		RunService.RenderStepped:Wait()
		hideGuis()
		local now = os.clock()
		fClock += math.min(now - lastClock, 1 / 20) * FPS
		local f = fClock
		if opts.scrub then -- Studio check: hold the frame the attribute names (nil = stop)
			f = opts.scrub()
			if not f then
				skipped = true
				break
			end
		end
		if f >= def.frames then
			break
		end
		-- SKIP: hold
		if holding.key or holding.button then
			skipT += now - lastClock
		else
			skipT = math.max(0, skipT - (now - lastClock) * 2)
		end
		lastClock = now
		skipFill.Size = UDim2.fromScale(math.clamp(skipT / HOLD_SKIP, 0, 1), 1)
		if skipT >= HOLD_SKIP then
			skipped = true
			break
		end
		-- which shot
		local idx = shotIdx
		for i, shot in ipairs(def.shots) do
			if f >= shot.from and f < shot.to then
				idx = i
			end
		end
		if idx ~= shotIdx then
			if sc then
				teardownShot(sc)
				if sc.lineShown then
					hideLine()
				end
			end
			shotIdx = idx
			sc = setupShot(def.shots[idx])
		end
		local fz = sc.def.freezeFrom -- a held frame to the end of the shot (the leap under the title card)
		local fq, impact
		if fz and f >= fz + 2 then
			fq, impact = fz, false
		else
			fq, impact = poseFrame(sc.def, f)
		end
		updateProps(sc, fq)
		updateActors(sc, fq)
		updateCamera(sc, f, impact)
		local grade = sc.def.underwater and GRADE.underwater
			or (sc.def.interior and GRADE.interior)
			or (sc.def.clock and (sc.def.clock >= 19 or sc.def.clock < 5) and GRADE.night)
			or nil
		cc.Enabled = impact or grade ~= nil
		if impact then
			local first = math.floor(f) == fq
			cc.Saturation = -1
			cc.Contrast = first and 1.1 or 0.7
			cc.Brightness = first and 0.18 or 0.05
			cc.TintColor = first and Color3.new(1, 1, 1) or hex("ffe0d8")
		elseif grade then -- night / under water read too dark in Studio: lift the shadows, keep the mood colour
			cc.Saturation, cc.Contrast, cc.Brightness, cc.TintColor = grade[1], grade[2], grade[3], grade[4]
		end
		events(sc, f, math.floor(f))
		sc.lastF = f
	end

	-- ---------------- out: the card stays a beat (not after a skip), then back to the game
	if not skipped and def.card then
		local tEnd = os.clock() + CARD_HOLD
		while os.clock() < tEnd do
			RunService.RenderStepped:Wait()
		end
	end
	Tween(black, 0.4, { BackgroundTransparency = 0 })
	task.wait(0.42)
	if sc then
		teardownShot(sc)
	end
	ctx.skipped = skipped
end

local function cleanup(ctx)
	for _, c in ipairs(ctx.conns) do
		c:Disconnect()
	end
	Audio.Loop("cutMusic", nil, 1.2)
	for i = 1, 3 do
		Audio.Loop("cutBed" .. i, nil, 1)
	end
	for _, s in ipairs(ctx.sounds) do
		if s.Parent then
			s:Destroy()
		end
	end
	for _, x in ipairs(ctx.fx or {}) do
		x:Destroy()
	end
	if ctx.folder then
		ctx.folder:Destroy()
		ctx.folder = nil
	end
	pcall(WorldCull.Pin, nil)
	for _, p in ipairs(ctx.hiddenParts) do
		if p.Parent then
			p.LocalTransparencyModifier = 0
		end
	end
	for _, e in ipairs(ctx.ownTransp or {}) do -- 0.1.200: your own character back
		if e[1].Parent then
			e[1].Transparency = e[2]
		end
	end
	for _, g in ipairs(ctx.hiddenGuis) do
		if g.Parent then
			g.Enabled = true
		end
	end
	for _, t in ipairs(ctx.core) do
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, t, true)
	end
	if ctx.controls then
		ctx.controls:Enable()
	end
	Atmos.SetClock(nil)
	Atmos.HoldStorm(0)
	State.bossIntroUntil = 0
	local cam = workspace.CurrentCamera
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	-- start the normal camera from behind the character (it keeps orbiting from wherever the last shot left it)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root then
		local back = root.Position - root.CFrame.LookVector * 14 + Vector3.new(0, 6, 0)
		cam.CFrame = CFrame.lookAt(back, root.Position + Vector3.new(0, 2, 0))
	end
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = 70
	if hum then
		cam.CameraSubject = hum
	end
	local gui = ctx.gui
	if gui then
		for _, c in ipairs(gui:GetChildren()) do
			if c:IsA("GuiObject") and c ~= ctx.black then
				c.Visible = false
			end
		end
		if ctx.black then
			ctx.black.BackgroundTransparency = 0
			Tween(ctx.black, 0.6, { BackgroundTransparency = 1 })
		end
		task.delay(0.65, function()
			gui:Destroy()
		end)
	end
end

-- play a cutscene by id (an Origin id); yields until it is over. Returns true when it ran to the end or was skipped.
-- opts.scrub (Studio checks) = function returning the frame to hold, nil to stop.
function Cutscene.Play(id, opts)
	local def = Cfg.Get(id)
	if not def or Cutscene.Playing then
		return false
	end
	Cutscene.Playing = true
	-- 0.1.232: local attribute (never replicated) other controllers read to keep their per-frame GUI off
	-- (Readability switched the monster nameplates back on every RenderStepped, after the sweep)
	player:SetAttribute("InCutscene", true)
	-- 0.1.437 (owner, 12 Dec: "the Academy shot and the ship hold look heavily blurred"): a cutscene started from an
	-- open window (Quests -> Memories -> Watch, Dev tab intro buttons) kept UIKit's window blur (UIBlur, Size 10) on
	-- the whole film, and the title screen depth of field / Settings UltraDOF / the underwater blur could soften it too.
	-- Every other blur and depth of field in Lighting is switched off for the film and put back after it; only our own
	-- CutsceneBlur (a shot's `blur` = the castaway's eyes opening) stays. Underwater keeps its blur off while
	-- InCutscene is set (it sets Enabled every frame).
	local softFx = {}
	for _, e in ipairs(Lighting:GetChildren()) do
		if (e:IsA("BlurEffect") or e:IsA("DepthOfFieldEffect")) and e.Name ~= "CutsceneBlur" and e.Enabled then
			softFx[e] = true
			e.Enabled = false
		end
	end
	local ctx = { conns = {}, sounds = {}, hiddenGuis = {}, hiddenParts = {}, core = {}, ownTransp = {} }
	local ok, err = pcall(run, def, ctx, opts or {})
	for e in pairs(softFx) do
		if e.Parent and e.Name ~= "GVUnderwaterBlur" then
			e.Enabled = true
		end
	end
	if not ok then
		warn("[Cutscene] " .. tostring(id) .. ": " .. tostring(err))
	end
	local ok2, err2 = pcall(cleanup, ctx)
	if not ok2 then
		warn("[Cutscene] cleanup: " .. tostring(err2))
	end
	Cutscene.Playing = false
	player:SetAttribute("InCutscene", nil)
	return ok
end

function Cutscene.Has(id)
	return Cfg.Get(id) ~= nil
end

-- the first-time intro: once the menu is closed and the voxel character is in
function Cutscene.Start()
	local busy = false
	local function check()
		local origin = player:GetAttribute("IntroOrigin")
		if busy or not origin or not Cfg.Get(origin) then
			return -- C2 Origins keep IntroOrigin until their cutscene exists
		end
		busy = true
		task.spawn(function()
			local Menu = require(script.Parent.Parent.UI.Menu)
			while Menu.IsOpen do
				task.wait(0.25)
			end
			-- a living, voxelized character (the hero is a copy of it; a dead one has nothing to copy)
			local t0 = os.clock()
			while os.clock() - t0 < 30 do
				local char = player.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 and char:FindFirstChild("HumanoidRootPart") and char:GetAttribute("Voxelized") then
					break
				end
				task.wait(0.2)
			end
			task.wait(0.6)
			if player:GetAttribute("IntroOrigin") == origin then
				Cutscene.Play(origin)
				Net.Request("IntroSeen")
			end
			busy = false
		end)
	end
	player:GetAttributeChangedSignal("IntroOrigin"):Connect(check)
	-- Studio only: player attribute CutsceneScrub = "Castaway@300" holds that frame (change it to move, clear it to
	-- end), so a shot can be checked with a still screen capture
	if RunService:IsStudio() then
		local function scrubFrame()
			local v = player:GetAttribute("CutsceneScrub")
			if type(v) ~= "string" then
				return nil, nil
			end
			local id, fr = v:match("^(%w+)@([%d%.]+)$") -- (an `and` before match would keep only its first result)
			return id, tonumber(fr)
		end
		player:GetAttributeChangedSignal("CutsceneScrub"):Connect(function()
			local id = scrubFrame()
			if id and not Cutscene.Playing then
				task.spawn(Cutscene.Play, id, {
					scrub = function()
						local id2, f = scrubFrame()
						return id2 == id and f or nil
					end,
				})
			end
		end)
	end
	check()
end

return Cutscene
