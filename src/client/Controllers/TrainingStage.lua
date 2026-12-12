-- TrainingStage (0.1.432, tutorial v2; owner 12 Dec 2026): the show around the Origin training.
--  * A training prop appears (server push "TutProp" from TutorialService.showProp: the climbing wall at step 3, the
--    straw dummy at step 5, the sparring figure at step 6): it pops in out of a smoke puff with a "poof" (like a ninja
--    summoning), the camera flies over to show it, and a shadow copy of your own character shows what to do there
--    (climbs the wall and kicks off it / lands a 3-hit combo / holds a block), with a caption naming the keys.
--  * After the training (push "TutTour", step 7 done): the camera visits the island's key NPCs (Config/Tutorial
--    Tour: Shipwright, Blacksmith, Tavern Keeper), each with a caption. Positions come from the server's live NPC
--    list, so NPCs moved by a map change are still found. Any key / click / tap skips the tour.
-- One show at a time (a queue); none while a cutscene holds the camera. The shadow figure is local to this client
-- and plays real Roblox animations (Shared/Modules/Anim clips) on a clone of your character.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Anim = require(Shared.Modules.Anim)
local Tutorial = require(Shared.Config.Tutorial)
local UI = require(script.Parent.Parent.UI.UIKit)
local Audio = require(script.Parent.Audio)
local Hotkeys = require(script.Parent.Hotkeys)

local TS = {}
local player = Players.LocalPlayer
local T = UI.Theme
local SHADOW = Color3.fromRGB(28, 30, 44)

local queue, busy = {}, false
local caption, capTitle, capText

-- ===== caption (0.1.472 owner: bottom centre, the one hint spot (UI.RegisterHint), above the training card) =====
local function placeCaption()
	caption.Position = UDim2.new(0.5, 0, 1, -UI.HintBottomPx(caption) / UI.GetScale())
end

local function buildCaption()
	caption = Instance.new("Frame")
	caption.Name = "TrainingCaption"
	caption.AnchorPoint = Vector2.new(0.5, 1)
	caption.Position = UDim2.new(0.5, 0, 1, -UI.HINT_BOTTOM)
	caption.Size = UDim2.fromOffset(560, 72)
	caption.Visible = false
	caption.Parent = UI.Root
	UI.CubeFrame(caption)
	if UI.IsMobile then
		local sc = Instance.new("UIScale")
		sc.Scale = 1.2
		sc.Parent = caption
	end
	capTitle = UI.Text(caption, "", 14, T.Gold, "Display", { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 18), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center })
	capText = UI.Text(caption, "", 15, T.TextBody, "Semi", { Position = UDim2.fromOffset(12, 30), Size = UDim2.new(1, -24, 0, 36), TextXAlignment = Enum.TextXAlignment.Center })
	UI.RegisterHint(caption, 20)
	-- the training card under it can show / hide / resize while a caption is up: follow it
	game:GetService("RunService").RenderStepped:Connect(function()
		if caption.Visible then
			placeCaption()
		end
	end)
end

local function say(title, text)
	if not caption then
		return
	end
	if not title then
		caption.Visible = false
		return
	end
	capTitle.Text = title
	capText.Text = text or ""
	caption.Visible = true
	placeCaption()
end

-- ===== camera =====
local saved -- the camera before a show
local function camTo(cf, t)
	local cam = workspace.CurrentCamera
	if not saved then
		saved = { cf = cam.CFrame, kind = cam.CameraType }
		cam.CameraType = Enum.CameraType.Scriptable
	end
	local tw = TweenService:Create(cam, TweenInfo.new(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = cf })
	tw:Play()
	return tw
end

local function camBack()
	local cam = workspace.CurrentCamera
	if not saved then
		return
	end
	local tw = TweenService:Create(cam, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = saved.cf })
	tw:Play()
	tw.Completed:Wait()
	cam.CameraType = saved.kind == Enum.CameraType.Scriptable and Enum.CameraType.Custom or saved.kind
	saved = nil
end

local function cameraFree()
	local cam = workspace.CurrentCamera
	return cam and cam.CameraType ~= Enum.CameraType.Scriptable
end

-- a view of `target` from the side `from` is on (flat), `back` studs away, `up` studs up
local function viewOf(target, from, back, up)
	local d = Vector3.new(from.X - target.X, 0, from.Z - target.Z)
	d = d.Magnitude > 0.1 and d.Unit or Vector3.new(0, 0, 1)
	local eye = target + d * back + Vector3.new(0, up, 0)
	return CFrame.lookAt(eye, target)
end

-- ===== the shadow figure =====
local function rootOffset()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return (hum and hum.HipHeight or 2) + (root and root.Size.Y / 2 or 1)
end

local KILL = { "Script", "LocalScript", "ModuleScript", "Sound", "ParticleEmitter", "Beam", "Trail", "BillboardGui", "Highlight", "ForceField", "Shirt", "Pants", "ShirtGraphic", "SurfaceAppearance", "ProximityPrompt" }
local function makeGhost(cf)
	local char = player.Character
	if not char then
		return nil
	end
	local was = char.Archivable
	char.Archivable = true
	local ok, g = pcall(char.Clone, char)
	char.Archivable = was
	if not ok or not g then
		return nil
	end
	g.Name = "TrainingShadow"
	for _, d in ipairs(g:GetDescendants()) do
		local kill = false
		for _, c in ipairs(KILL) do
			if d:IsA(c) then
				kill = true
				break
			end
		end
		if kill then
			d:Destroy()
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.Transparency = 1
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			d.Material = Enum.Material.SmoothPlastic
			d.Color = SHADOW
			if d:IsA("MeshPart") then
				d.TextureID = ""
			end
			d.Transparency = d.Transparency >= 0.95 and 1 or 0.25
		end
	end
	local root = g:FindFirstChild("HumanoidRootPart")
	local hum = g:FindFirstChildOfClass("Humanoid")
	if not (root and hum) then
		g:Destroy()
		return nil
	end
	root.Anchored = true
	root.Transparency = 1
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	g:PivotTo(cf)
	-- a pale rim so it reads as a "ghost" teacher, not another player
	local hl = Instance.new("Highlight")
	hl.FillColor = SHADOW
	hl.FillTransparency = 0.35
	hl.OutlineColor = Color3.fromRGB(190, 220, 255)
	hl.OutlineTransparency = 0.2
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = g
	g.Parent = workspace
	return g, root, hum
end

local function fadeGhost(g)
	if not g or not g.Parent then
		return
	end
	local hl = g:FindFirstChildOfClass("Highlight")
	if hl then
		TweenService:Create(hl, TweenInfo.new(0.4), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	end
	for _, d in ipairs(g:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			TweenService:Create(d, TweenInfo.new(0.4), { Transparency = 1 }):Play()
		end
	end
	task.delay(0.45, function()
		g:Destroy()
	end)
end

local function play(hum, clip, opts)
	local ok, tr = pcall(Anim.Play, hum, clip, opts)
	return ok and tr or nil
end

local function poof(pos, size)
	local okV, VFX = pcall(require, script.Parent.VFX)
	local r = math.clamp(math.max(size.X, size.Z) * 0.45, 3, 9)
	if okV then
		pcall(VFX.Smoke, pos - Vector3.new(0, size.Y * 0.3, 0), Color3.fromRGB(235, 235, 240), 14, r)
		pcall(VFX.Smoke, pos + Vector3.new(0, size.Y * 0.15, 0), Color3.fromRGB(215, 215, 222), 10, r * 0.8)
		pcall(VFX.Ring, pos - Vector3.new(0, size.Y / 2 - 0.2, 0), r * 1.2, Color3.fromRGB(240, 240, 245), 0.45)
	end
	Audio.Play3D("PowderPoof", pos, { pitch = 0.72, volume = 0.9 })
end

local function setHidden(model, on)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = on and 1 or 0
		end
	end
end

-- ===== the demos =====
local DEMO = {}

DEMO.wall = function(model)
	local wall = model:FindFirstChild("Wall")
	if not wall then
		return
	end
	local h, t = wall.Size.Y, wall.Size.Z
	local look = wall.CFrame.LookVector -- faces the teacher (the side you train on)
	local foot = wall.Position - Vector3.new(0, h / 2, 0) + look * (t / 2 + 1.1)
	local off = rootOffset()
	local stand = CFrame.lookAt(foot + Vector3.new(0, off, 0), foot + Vector3.new(0, off, 0) - look)
	local g, root, hum = makeGhost(stand)
	if not g then
		return
	end
	local climb = play(hum, "Parkour_Climb")
	local up = TweenService:Create(root, TweenInfo.new(1.7, Enum.EasingStyle.Linear), { CFrame = stand + Vector3.new(0, h - off - 0.5, 0) })
	up:Play()
	up.Completed:Wait()
	if climb then
		climb:Stop(0.1)
	end
	play(hum, "Parkour_WallJump")
	local top = root.CFrame
	local out = top + look * 4 + Vector3.new(0, 2.5, 0)
	TweenService:Create(root, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.lookAt(out.Position, out.Position + look) }):Play()
	task.wait(0.32)
	local land = foot + look * 7 + Vector3.new(0, off, 0)
	TweenService:Create(root, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.lookAt(land, land + look) }):Play()
	task.wait(0.5)
	fadeGhost(g)
end

local function standBefore(model, dist)
	local r = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	if not r then
		return nil
	end
	local look = r.CFrame.LookVector
	local base = r.Position - Vector3.new(0, 3, 0) -- the dummies' root sits 3 studs above their base
	local foot = base + look * dist
	local off = rootOffset()
	local p = foot + Vector3.new(0, off, 0)
	return CFrame.lookAt(p, Vector3.new(r.Position.X, p.Y, r.Position.Z))
end

DEMO.dummy = function(model)
	local cf = standBefore(model, 3.6)
	if not cf then
		return
	end
	local g, _, hum = makeGhost(cf)
	if not g then
		return
	end
	for _, clip in ipairs({ "Brawler_Jab", "Brawler_Cross", "Brawler_Backfist" }) do
		play(hum, clip, { fade = 0.05 })
		task.wait(0.42)
	end
	task.wait(0.4)
	fadeGhost(g)
end

DEMO.sparring = function(model)
	local cf = standBefore(model, 4.4)
	if not cf then
		return
	end
	local g, _, hum = makeGhost(cf)
	if not g then
		return
	end
	play(hum, "Guard_Block")
	task.wait(2.6)
	fadeGhost(g)
end

local CAPTION = {
	wall = function()
		return "CLIMB THE WALL", "Walk up to it, press " .. Hotkeys.Label("Slide") .. " facing it to climb, Space to kick off."
	end,
	dummy = function()
		return "HIT THE DUMMY", "Click three times in a row: a 3-hit combo."
	end,
	sparring = function()
		return "GUARD UP", "Hold " .. Hotkeys.Label("Block") .. " to block. Press it just as it glows YELLOW and keep holding: PARRY."
	end,
}
local TOUCH_CAPTION = {
	wall = "Walk into the wall and press JUMP to climb, JUMP again to kick off.",
	dummy = "Tap the attack button three times in a row.",
	sparring = "Hold BLOCK. Press it as it glows YELLOW and keep holding: PARRY.",
}

local function showProp(d)
	local model = d.model
	if typeof(model) ~= "Instance" or not model.Parent then
		return
	end
	setHidden(model, true)
	poof(d.pos, d.size)
	task.wait(0.18)
	setHidden(model, false)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not cameraFree() then
		return
	end
	local title, text = CAPTION[d.kind]()
	if UI.IsMobile then
		text = TOUCH_CAPTION[d.kind] or text
	end
	say(title, text)
	local back = math.max(16, d.size.Magnitude * 0.9)
	camTo(viewOf(d.pos, root.Position, back, back * 0.4), 0.7).Completed:Wait()
	local demo = DEMO[d.kind]
	if demo then
		local ok, err = pcall(demo, model)
		if not ok then
			warn("[TrainingStage] demo " .. tostring(d.kind) .. ": " .. tostring(err))
			task.wait(2)
		end
	else
		task.wait(2)
	end
	task.wait(0.3)
	camBack()
	say(nil)
end

-- ===== the NPC tour =====
local function showTour(d)
	if type(d.stops) ~= "table" or #d.stops == 0 or not cameraFree() then
		return
	end
	local TT = Tutorial.Tour
	local skip = false
	local conn = UserInputService.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.Keyboard or io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			skip = true
		end
	end)
	local info = {}
	for _, st in ipairs(TT.stops) do
		info[st.role] = st
	end
	for _, s in ipairs(d.stops) do
		if skip then
			break
		end
		local st = info[s.role]
		if st and typeof(s.pos) == "Vector3" then
			pcall(player.RequestStreamAroundAsync, player, s.pos, 2)
			local look = typeof(s.look) == "Vector3" and s.look or Vector3.new(0, 0, -1)
			local head = s.pos + Vector3.new(0, 2.5, 0)
			local eye = head + Vector3.new(look.X, 0, look.Z).Unit * 11 + Vector3.new(0, 3, 0)
			say(st.title, st.text .. (UI.IsMobile and "   (tap to skip)" or "   (any key: skip)"))
			camTo(CFrame.lookAt(eye, head), TT.fly).Completed:Wait()
			local t0 = os.clock()
			while os.clock() - t0 < TT.hold and not skip do
				task.wait(0.1)
			end
		end
	end
	conn:Disconnect()
	camBack()
	say(nil)
end

-- ===== the ship's bed (0.1.472, owner: "when the ship is placed, zoom to the bed and say it sets your spawn") =====
-- push "ShipBed" from ShipService.Launch, once per save: the camera flies into the ship to its Bunk / Bedroll (the
-- "Sleep" prompt), the bed glows, a caption says what it is, any key / click / tap skips, then the camera comes back.
local BED_HOLD = 3.4
local function interactKey()
	local ok, I = pcall(require, script.Parent.Interact)
	return ok and type(I) == "table" and typeof(I.KEY) == "EnumItem" and I.KEY.Name or "T"
end
local function bedEye(part)
	-- the most open side of the bed (a Bunk stands in a cabin): 16 rays out and a little up, the longest wins
	local p = part.Position + Vector3.new(0, 0.8, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, part.Parent }
	local bestDir, bestD = nil, -1
	for i = 0, 15 do
		local a = i / 16 * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0.45, math.sin(a)).Unit
		local hit = workspace:Raycast(p, dir * 9, params)
		local d = hit and hit.Distance or 9
		if d > bestD then
			bestDir, bestD = dir, d
		end
	end
	local back = math.clamp(bestD - 0.7, 2.2, 7)
	return CFrame.lookAt(p + bestDir * back, part.Position)
end

local function showBed(d)
	local bed = d.bed
	local part = typeof(bed) == "Instance" and bed:IsA("Model") and bed.PrimaryPart
	if not part or not cameraFree() then
		return
	end
	task.wait(0.6) -- the launch seats you at the helm first
	if not part.Parent then
		return
	end
	local skip = false
	local conn = UserInputService.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.Keyboard or io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			skip = true
		end
	end)
	local glow = Instance.new("Highlight")
	glow.FillColor = T.Gold
	glow.OutlineColor = T.Gold
	glow.FillTransparency = 0.75
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = bed
	local rel = part.CFrame:ToObjectSpace(bedEye(part)) -- the ship bobs: keep the view on the bed
	local key = UI.IsMobile and "tap SLEEP at it" or ("hold [" .. interactKey() .. "] at it to Sleep")
	say("YOUR SPAWN POINT", "Sleep here to set your spawn: " .. key .. ". You wake up aboard after a knock-out."
		.. (UI.IsMobile and "   (tap to skip)" or "   (any key: skip)"))
	camTo(part.CFrame * rel, 1.1).Completed:Wait()
	local cam = workspace.CurrentCamera
	local t0 = os.clock()
	while os.clock() - t0 < BED_HOLD and not skip and part.Parent do
		cam.CFrame = part.CFrame * rel
		task.wait()
	end
	conn:Disconnect()
	glow:Destroy()
	camBack()
	say(nil)
end

local function pump()
	if busy then
		return
	end
	busy = true
	while #queue > 0 do
		local job = table.remove(queue, 1)
		local ok, err = pcall(job.fn, job.data)
		if not ok then
			warn("[TrainingStage] " .. tostring(err))
			pcall(camBack)
			say(nil)
		end
	end
	busy = false
end

local function enqueue(fn, data)
	table.insert(queue, { fn = fn, data = data })
	task.spawn(pump)
end

TS.Say = say -- (the UI harness snapshot of the caption)

function TS.Start()
	buildCaption()
	Net.OnPush("TutProp", function(d)
		if type(d) == "table" and CAPTION[d.kind] and typeof(d.pos) == "Vector3" and typeof(d.size) == "Vector3" then
			enqueue(showProp, d)
		end
	end)
	Net.OnPush("TutTour", function(d)
		if type(d) == "table" then
			enqueue(showTour, d)
		end
	end)
	Net.OnPush("ShipBed", function(d)
		if type(d) == "table" then
			enqueue(showBed, d)
		end
	end)
end

return TS
