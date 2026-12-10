-- Swim (client): keeps the character floating at the sea surface, slows walking to a swim, lets you DIVE (v0.22.4)
-- and jump out onto docks. Hold Ctrl (or the 🤿 button on phones, L2 on a gamepad) to dive, hold Space / Jump to
-- swim up, let go and you drift back up slowly. Breath only runs out under the surface; out of breath you are pushed
-- up. Swimming on top is limited too (Swim.SeaSeconds) so the sea is crossed by ship. The server (PlayerService)
-- enforces both limits independently. The underwater look and sound are in Controllers/Underwater.
-- 0.1.331 (owner: "kick, then glide and slow down, in a rhythm; the body points where it swims; a trail of bubbles at
-- every kick; leap and burst out of the water; fruit users lose their strength, sink slowly, the breath bar drops in
-- gulps, then the HP"):
--  * strokes: every Stroke.Period s a kick (speed ramps to Peak x, then glides down toward Glide x); the SwimStroke
--    clip restarts at each kick so the legs snap on the speed burst. Dive / rise speeds pulse the same way.
--  * tilt: AlignOrientation "SwimTilt" (AutoRotate off while swimming) turns the body along the way it swims: flat
--    at the surface, head-down diving, head-up rising, upright when treading water. The float target rises a little
--    when lying flat (ProneOffset) so the head stays out at the surface.
--  * every kick: a short trail of bubbles from the feet (WaterFX.Bubbles); at the surface also froth + a ripple ring.
--  * leap: swim up from LeapMinDepth or deeper and you burst out (splash + camera punch), arcing over head-first.
--  * fruit users: no swimming. They sink at Drown.SinkSpeed with their walk speed x Drown.Strength; the bar shows the
--    server's SeaBreath (PlayerService), split into Drown.Chunks segments; each lost chunk = a gulp (the piece drops
--    off the bar, it shakes and flashes, bubbles out of the mouth); at 0 the bar reads DROWNING and the HP drains.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FruitsCfg = require(ReplicatedStorage.Shared.Config.Fruits)
local Anim = require(ReplicatedStorage.Shared.Modules.Anim)
local UI = require(script.Parent.Parent.UI.UIKit)
local Audio = require(script.Parent.Audio)
local FAVOR = FruitsCfg.Favor
local DROWN = FruitsCfg.Drown
local okIds, AnimIds = pcall(require, ReplicatedStorage.Shared.Config.Animations)
if not okIds then
	AnimIds = {}
end
-- 0.1.234 F5a: Sea's Favor swims and dives this much faster
local function favorSwim()
	local me = Players.LocalPlayer
	return (me:GetAttribute("SeaFavor") and FAVOR.SwimSpeed or 1) * (1 + (me:GetAttribute("SwimBonus") or 0)) -- + Tidewalker
end

local Swim = {}
local player = Players.LocalPlayer
local CFG = GameConfig.Swim
local SK = CFG.Stroke
local T = UI.Theme
local New = UI.New

-- the kick-glide clip until it is uploaded plays from a runtime build, which only works in Studio: a live server
-- without its id keeps the old front crawl
local STROKE_CLIP = (AnimIds.SwimStroke or RunService:IsStudio()) and "SwimStroke" or "Swim"

local swimming, sinking = false, false
local sinkWarned = false
local function maxBreath()
	-- Tidekin heritage breathes 60% longer (server mirrors it in PlayerService)
	-- 0.1.234 F5a: Sea's Favor (never ate a fruit) breathes Favor.Breath x longer
	return CFG.BreathSeconds * (player:GetAttribute("Heritage") == "Tidekin" and 1.6 or 1) * (player:GetAttribute("SeaFavor") and FAVOR.Breath or 1) * (1 + (player:GetAttribute("BreathBonus") or 0))
end
local breath = CFG.BreathSeconds
local seaTime = 0
local depth = 0 -- studs below the normal floating height
local diveHeld = false
local riseUntil = 0
local outOfBreath = false
local float, tilt, sinkForce, normalSpeed
local bar, barFill, barText, diveBtn, ticks
local barPos = UDim2.new(0.5, 0, 1, -128)
-- strokes + tilt (0.1.331)
local strokeT = 99 -- seconds since the last kick
local stroking = false
local pitch = 0 -- body pitch: 0 upright, pi/2 flat, pi head-down
local face = Vector3.new(0, 0, -1)
local riseFrom -- depth the current rise started at
local leapGuard = 0 -- just leapt: not swimming yet even though still at the surface
local lastSeaBreath = 1
-- 0.1.339 (owner: "Q at the surface dives under"): dive dash state
local DD = CFG.DiveDash
local diveUntil, diveTarget, burstUntil, diveReady = 0, 0, 0, 0
local restShown = false -- the bar shows a breath / swim refill on land
local function seaMax()
	return CFG.SeaSeconds * (1 + (player:GetAttribute("SeaTimeBonus") or 0)) -- + Long Swell
end
local leapHeld = false -- 0.1.337: leapt out with Jump held; Flight waits until it is let go

local function shake(amount)
	local ok, CharAnim = pcall(require, script.Parent.CharAnim)
	if ok and CharAnim.Shake then
		CharAnim.Shake(amount)
	end
end
local function waterFX()
	return require(script.Parent.WaterFX)
end
local function wake()
	return require(script.Parent.Wake)
end

local function rayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local world = workspace:FindFirstChild("World")
	params.FilterDescendantsInstances = { player.Character, world and world:FindFirstChild("Ocean"), workspace:FindFirstChild("ReadabilityFX"), workspace:FindFirstChild("ClientFX"), workspace:FindFirstChild("GVUnderwaterFX"), workspace:FindFirstChild("GVWake"), workspace:FindFirstChild("VoxelFX") }
	params.RespectCanCollide = true
	return params
end

local function groundBelow(root, hum)
	local reach = hum.HipHeight + root.Size.Y / 2 + 1.6
	return workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), rayParams()) ~= nil
end

-- how deep you can go here: the sea floor (or a reef / island slope) minus a little room
local function maxDepthHere(root, hum)
	local base = GameConfig.SeaLevel - CFG.SurfaceOffset
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -(CFG.MaxDepth + 20), 0), rayParams())
	local floorLimit = hit and (base - (hit.Position.Y + hum.HipHeight + root.Size.Y / 2 + 0.5)) or CFG.MaxDepth
	return math.clamp(math.min(CFG.MaxDepth, floorLimit), 0, CFG.MaxDepth)
end

local function buildBar()
	bar = New("Frame", { Name = "Breath", AnchorPoint = Vector2.new(0.5, 1), Position = barPos, Size = UDim2.fromOffset(300, 26), BackgroundColor3 = T.PanelDeep, Visible = false, Parent = UI.Root })
	UI.Corner(bar, 13)
	UI.Stroke(bar, T.Edge, 3)
	barFill = New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = bar })
	UI.Corner(barFill, 13)
	UI.Gloss(barFill) -- 0.1.357
	UI.Gradient(barFill, Color3.fromRGB(150, 230, 255), Color3.fromRGB(40, 140, 230), 90)
	-- fruit users' breath comes in Drown.Chunks gulps: thin dividers show the segments
	ticks = New("Frame", { Name = "Ticks", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2, Parent = bar })
	for i = 1, DROWN.Chunks - 1 do
		New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(i / DROWN.Chunks, 0.5), Size = UDim2.new(0, 3, 1, -6), BackgroundColor3 = T.PanelDeep, BorderSizePixel = 0, ZIndex = 2, Parent = ticks })
	end
	barText = UI.Text(bar, "🫧 BREATH", 16, Color3.new(1, 1, 1), "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3 })
	-- phones: hold to dive (the jump button swims up)
	if UI.IsMobile then
		diveBtn = New("TextButton", { Name = "Dive", Text = "🤿", TextSize = 40, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -150, 1, -250), Size = UDim2.fromOffset(84, 84), BackgroundColor3 = Color3.fromRGB(40, 140, 230), Visible = false, AutoButtonColor = false, Parent = UI.Root })
		UI.Corner(diveBtn, 42)
		UI.Stroke(diveBtn, T.Edge, 3)
		diveBtn.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				diveHeld = true
			end
		end)
		diveBtn.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				diveHeld = false
			end
		end)
	end
end

-- 0.1.333 (S2 QA: the bar covered the G / J / Ctrl key labels under the Haki tiles): sit just above the TokiBars
-- frame when it is on screen, else the old spot; re-placed every frame the bar shows (HUD.Layout may move the tiles)
local shaking = false
local function placeBar()
	local y = -128
	local toki = UI.Root:FindFirstChild("TokiBars")
	if not UI.IsMobile and toki and toki:IsA("GuiObject") and toki.Visible and toki.AbsoluteSize.Y > 0 then -- phones keep the tiles at the right edge
		local rootTop, rootH = UI.Root.AbsolutePosition.Y, UI.Root.AbsoluteSize.Y
		local top = toki.AbsolutePosition.Y - rootTop
		if top > rootH * 0.4 then -- only when the tiles sit in the bottom part of the screen
			-- offsets are in unscaled UI px, Absolute* in screen px (0.1.335: GrandVoyageUI has a UIScale ~0.69)
			local sc = UI.Root:FindFirstChildOfClass("UIScale")
			local k = sc and sc.Scale > 0 and sc.Scale or 1
			y = math.min(y, -(rootH - top) / k - 8)
		end
	end
	barPos = UDim2.new(0.5, 0, 1, y)
	if not shaking then
		bar.Position = barPos
	end
end

local function rootAttachment(root)
	return root:FindFirstChild("RootAttachment") or New("Attachment", { Name = "RootAttachment", Parent = root })
end

local function flatLook(cf)
	local l = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	return l.Magnitude > 0.05 and l.Unit or Vector3.new(0, 0, -1)
end

-- 0.1.335 (S2 QA on 0.1.331: the tilted body read as "fallen over", the Humanoid sat in GettingUp / Freefall instead
-- of Swimming, stopped driving MoveDirection and jumped under water): while swimming these states are switched off
-- (their old enabled flags come back on exit), and SwimFloat drives the horizontal stroke speed itself
local LOCKED_STATES = {
	Enum.HumanoidStateType.GettingUp, Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.Jumping, Enum.HumanoidStateType.Freefall, Enum.HumanoidStateType.Running,
	Enum.HumanoidStateType.Landed, Enum.HumanoidStateType.Climbing,
}
local savedStates
local function lockStates(hum, on)
	if on then
		savedStates = savedStates or {}
		for _, st in ipairs(LOCKED_STATES) do
			if savedStates[st] == nil then
				savedStates[st] = hum:GetStateEnabled(st)
			end
			hum:SetStateEnabled(st, false)
		end
	elseif savedStates then
		for st, was in pairs(savedStates) do
			hum:SetStateEnabled(st, was)
		end
		savedStates = nil
	end
end

local function setSwimming(on, root, hum)
	if on == swimming then
		return
	end
	swimming = on
	if on then
		normalSpeed = hum.WalkSpeed
		hum.WalkSpeed = CFG.Speed * favorSwim()
		depth = math.clamp(GameConfig.SeaLevel - CFG.SurfaceOffset - root.Position.Y, 0, CFG.MaxDepth)
		local att = rootAttachment(root)
		local m = root.AssemblyMass
		float = New("LinearVelocity", {
			Name = "SwimFloat",
			Attachment0 = att,
			VelocityConstraintMode = Enum.VelocityConstraintMode.Vector,
			ForceLimitMode = Enum.ForceLimitMode.PerAxis,
			MaxAxesForce = Vector3.new(m * CFG.StrokeAccel, m * workspace.Gravity * 4, m * CFG.StrokeAccel),
			VectorVelocity = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z),
			RelativeTo = Enum.ActuatorRelativeTo.World,
			Parent = root,
		})
		local old = root:FindFirstChild("LeapTilt")
		if old then
			old:Destroy()
		end
		face = flatLook(root.CFrame)
		pitch = math.clamp(pitch, 0, math.pi * 0.85)
		tilt = New("AlignOrientation", {
			Name = "SwimTilt",
			Attachment0 = att,
			Mode = Enum.OrientationAlignmentMode.OneAttachment,
			MaxTorque = 1e7,
			Responsiveness = 14,
			CFrame = CFrame.lookAt(Vector3.zero, face) * CFrame.Angles(-pitch, 0, 0),
			Parent = root,
		})
		hum.AutoRotate = false
		lockStates(hum, true)
		pcall(function()
			hum:ChangeState(Enum.HumanoidStateType.Swimming)
		end)
		strokeT = 99
		bar.Visible = true
		UI.Pop(bar, 0.7)
		if diveBtn then
			diveBtn.Visible = true
		end
	else
		if float then
			float:Destroy()
			float = nil
		end
		if tilt then
			tilt:Destroy()
			tilt = nil
		end
		lockStates(hum, false)
		if not root:FindFirstChild("LeapTilt") then
			hum.AutoRotate = true
		end
		if normalSpeed then
			hum.WalkSpeed = player:GetAttribute("BaseSpeed") or normalSpeed -- not a sprint speed caught on the way in
		end
		bar.Visible = false
		depth = 0 -- 0.1.339: seaTime is NOT reset here; it recovers slowly on land (Recover.SeaLand)
		stroking = false
		riseFrom = nil
		if diveBtn then
			diveBtn.Visible = false
		end
	end
end

-- fruit user in the sea: no strength to swim, sinks slowly
local function setSinking(on, root, hum)
	if on == sinking then
		return
	end
	sinking = on
	if on then
		normalSpeed = hum.WalkSpeed
		hum.WalkSpeed = (player:GetAttribute("BaseSpeed") or normalSpeed) * DROWN.Strength
		sinkForce = New("LinearVelocity", {
			Name = "SeaSink",
			Attachment0 = rootAttachment(root),
			VelocityConstraintMode = Enum.VelocityConstraintMode.Line,
			LineDirection = Vector3.yAxis,
			LineVelocity = -DROWN.SinkSpeed,
			MaxForce = root.AssemblyMass * workspace.Gravity * 1.6,
			RelativeTo = Enum.ActuatorRelativeTo.World,
			Parent = root,
		})
		pcall(function()
			hum:ChangeState(Enum.HumanoidStateType.Swimming)
		end)
		lastSeaBreath = player:GetAttribute("SeaBreath") or 1
		bar.Visible = true
		ticks.Visible = true
		UI.Pop(bar, 0.7)
	else
		if sinkForce then
			sinkForce:Destroy()
			sinkForce = nil
		end
		if normalSpeed then
			hum.WalkSpeed = player:GetAttribute("BaseSpeed") or normalSpeed
		end
	end
end

-- a lost chunk of breath: the piece drops off the bar, the bar shakes and flashes, bubbles out of the mouth
local function gulp(from, to)
	local piece = New("Frame", { Position = UDim2.new(to, 0, 0, 0), Size = UDim2.new(from - to, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(110, 200, 255), ZIndex = 4, Parent = bar })
	UI.Corner(piece, 6)
	UI.Tween(piece, 0.5, { Position = UDim2.new(to, 0, 1.8, 0), BackgroundTransparency = 1, Rotation = math.random(-25, 25) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.55, function()
		piece:Destroy()
	end)
	local flash = New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 0.15, ZIndex = 5, Parent = bar })
	UI.Corner(flash, 13)
	UI.Tween(flash, 0.35, { BackgroundTransparency = 1 })
	task.delay(0.4, function()
		flash:Destroy()
	end)
	task.spawn(function()
		shaking = true
		for i = 1, 6 do
			bar.Position = barPos + UDim2.fromOffset(math.random(-9, 9) * (1 - i / 7), math.random(-4, 4) * (1 - i / 7))
			task.wait(0.03)
		end
		bar.Position = barPos
		shaking = false
	end)
	UI.Bounce(bar)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if head then
		waterFX().Bubbles(head.Position + head.CFrame.LookVector * 0.6, 16, 25)
	end
	Audio.Play("WaterSurface", { volume = 0.55, pitch = 1.45 })
	shake(0.12)
end

local function drawSinkBar()
	local b = player:GetAttribute("SeaBreath") or 1
	if b < lastSeaBreath - 0.01 then
		gulp(lastSeaBreath, b)
	end
	lastSeaBreath = b
	barFill.Size = UDim2.fromScale(b, 1)
	if b <= 0 then
		barText.Text = "💀 DROWNING!"
		barText.TextColor3 = (os.clock() % 0.5 < 0.25) and Color3.fromRGB(255, 90, 90) or Color3.fromRGB(255, 200, 200)
	else
		barText.Text = b < 0.45 and "🫧 NO AIR! GET OUT!" or "🍎 SINKING: BREATH"
		barText.TextColor3 = b < 0.45 and Color3.fromRGB(255, 120, 120) or Color3.new(1, 1, 1)
	end
end

local function strokeK(t)
	if t < 0.08 then
		return SK.Glide + (SK.Peak - SK.Glide) * (t / 0.08)
	end
	return SK.Glide + (SK.Peak - SK.Glide) * math.exp(-SK.Decay * (t - 0.08))
end

-- a kick: restart the stroke clip (legs snap on the speed burst), leave a trail of bubbles from the feet
local function kick(root, hum, under)
	strokeT = 0
	local tr = Anim.Track(hum, STROKE_CLIP)
	if tr and tr.IsPlaying and STROKE_CLIP == "SwimStroke" then
		tr.TimePosition = 0
	end
	local WaterFX = waterFX()
	for i = 0, 2 do
		task.delay(0.06 + i * 0.07, function()
			if root.Parent then
				-- body-down is toward the feet whatever the tilt
				local feet = root.CFrame * Vector3.new(0, -2.4, 0.3)
				WaterFX.Bubbles(feet, 4, 30)
			end
		end)
	end
	if not under then
		local feet = root.CFrame * Vector3.new(0, -2.4, 0.3)
		wake().Froth(feet, 3, 0.7)
		wake().Ripple(feet, 2.4, 0.22)
	end
end

local function leap(root, hum, from)
	local up = math.min(CFG.LeapVelocity + from * CFG.LeapPerDepth, CFG.LeapMax)
	local dir = face
	leapGuard = os.clock() + 0.35
	leapHeld = true
	setSwimming(false, root, hum)
	pcall(function()
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end)
	root.AssemblyLinearVelocity = Vector3.new(dir.X * CFG.LeapForward, up, dir.Z * CFG.LeapForward)
	-- the arc: burst out head-up, then roll over head-first for the way back in
	local ao = New("AlignOrientation", {
		Name = "LeapTilt",
		Attachment0 = rootAttachment(root),
		Mode = Enum.OrientationAlignmentMode.OneAttachment,
		MaxTorque = 1e7,
		Responsiveness = 9,
		CFrame = CFrame.lookAt(Vector3.zero, dir) * CFrame.Angles(-0.35, 0, 0),
		Parent = root,
	})
	hum.AutoRotate = false
	task.delay(0.3, function()
		if ao.Parent then
			ao.CFrame = CFrame.lookAt(Vector3.zero, dir) * CFrame.Angles(-1.9, 0, 0)
		end
	end)
	task.delay(1.1, function()
		if ao.Parent then
			ao:Destroy()
			if not swimming then
				hum.AutoRotate = true
			end
		end
	end)
	waterFX().Splash(root.Position, 0.6 + math.min(from, 30) / 30)
	shake(0.55)
end

-- Q while swimming (Combat.Dash hands it over): at / near the surface a duck dive (plunge DD.Depth studs down,
-- head-first, SwimDive clip, a small splash), under water a strong kick; both burst ahead for DD.Time s
function Swim.DiveDash()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not swimming or not root or not hum or os.clock() < diveReady or outOfBreath then
		return false
	end
	local now = os.clock()
	diveReady = now + DD.Cooldown
	burstUntil = now + DD.Time
	if depth < 1.5 then
		diveUntil = now + DD.Time
		diveTarget = math.min(maxDepthHere(root, hum), depth + DD.Depth)
		pitch = math.max(pitch, math.rad(100)) -- snap toward head-down, the AlignOrientation does the rest
		if Anim.Playable("SwimDive") then
			Anim.Play(hum, "SwimDive", { fade = 0.08 })
		end
		waterFX().Splash(root.Position, 0.35)
		shake(0.1)
	end
	kick(root, hum, depth > 1.2)
	return true
end

Swim.IsSwimming = function()
	return swimming
end
Swim.IsSinking = function()
	return sinking
end
-- moving through the water (horizontally or diving / rising): the stroke clip plays
Swim.IsStroking = function()
	return swimming and stroking
end
Swim.StrokeClip = function()
	return STROKE_CLIP
end
Swim.LeapHeld = function()
	return leapHeld
end
Swim.Depth = function()
	return depth
end

local function shiftLocked()
	return UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
end

function Swim.Start()
	buildBar()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then
			return
		end
		if bar.Visible then
			placeBar()
		end
		if leapHeld and os.clock() > leapGuard and not (UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA) or hum.Jump) then
			leapHeld = false
		end
		local surface = GameConfig.SeaLevel
		-- deep enough counts as water even right above a reef or an island slope
		-- (0.1.283: below deck in a Cargo Hold the floor is under the waterline, but you are dry: InHold, ShipHomeService)
		local inWater = root.Position.Y < surface + 0.5 and not hum.Sit and not char:GetAttribute("InHold") and (not groundBelow(root, hum) or root.Position.Y < surface - 3)
		if os.clock() < leapGuard then
			inWater = false -- bursting out: the first frames are still at the surface
		end
		if inWater and player:GetAttribute("Fruit") then
			-- Cursed Fruit users cannot swim: the sea drains their strength, they sink, gulp for air, then drown
			if not sinkWarned then
				sinkWarned = true
				UI.Notice("🍎 FRUIT USERS CAN'T SWIM! THE SEA DRAINS YOUR STRENGTH!", T.Red)
			end
			setSwimming(false, root, hum)
			setSinking(true, root, hum)
			drawSinkBar()
			return
		end
		if sinking then
			setSinking(false, root, hum)
		end
		sinkWarned = false
		setSwimming(inWater, root, hum)
		-- v0.25.26 (owner: the fly pose and the Shift Lock shake came back after a while): we force the humanoid into
		-- Swimming in the sea, but nothing took it out again. Stuck in Swimming on land it walked in Roblox's swim
		-- pose and its swim turning fought Shift Lock. Out of the water = Freefall, which lands normally.
		if not swimming and hum:GetState() == Enum.HumanoidStateType.Swimming and not char:GetAttribute("Downed") then
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end
		if swimming then
			local maxD = maxDepthHere(root, hum)
			local rising = os.clock() < riseUntil or UserInputService:IsKeyDown(Enum.KeyCode.Space)
			local md = hum.MoveDirection
			local flat = Vector3.new(md.X, 0, md.Z)
			local moving = flat.Magnitude > 0.1
			local diving = diveHeld and not rising and not outOfBreath and depth < maxD - 0.05
			local climbing = (rising or outOfBreath) and depth > 0.05
			-- strokes: a kick every Period while moving; speed bursts and then glides down
			local now = os.clock()
			local dashing = now < burstUntil
			local plunging = now < diveUntil
			stroking = moving or diving or dashing or (climbing and not outOfBreath)
			strokeT += dt
			if stroking and strokeT >= SK.Period then
				kick(root, hum, depth > 1.2)
			end
			local k = stroking and strokeK(strokeT) or 1
			hum.WalkSpeed = CFG.Speed * favorSwim() * k
			if plunging and not outOfBreath then
				depth = math.min(diveTarget, depth + DD.Speed * dt)
			elseif outOfBreath then
				depth = math.max(0, depth - CFG.RiseSpeed * 1.4 * dt)
			elseif diveHeld and not rising then
				depth = math.min(maxD, depth + CFG.DiveSpeed * favorSwim() * k * dt)
			elseif rising then
				depth = math.max(0, depth - CFG.RiseSpeed * favorSwim() * k * dt)
			else
				depth = math.max(0, depth - CFG.Buoyancy * dt)
			end
			depth = math.min(depth, maxD)
			-- leap: a fast rise from deep enough bursts out of the water
			if rising and not outOfBreath and (riseFrom or depth > 0.6) then
				riseFrom = riseFrom or depth
				if depth <= 0.6 then
					local from = riseFrom
					riseFrom = nil
					if from >= CFG.LeapMinDepth then
						leap(root, hum, from)
						return
					end
				end
			else
				riseFrom = nil
			end
			-- tilt: the body points the way it swims
			if shiftLocked() then
				face = flatLook(workspace.CurrentCamera.CFrame)
			elseif moving then
				face = face:Lerp(flat.Unit, 1 - math.exp(-10 * dt))
				face = Vector3.new(face.X, 0, face.Z).Magnitude > 0.05 and Vector3.new(face.X, 0, face.Z).Unit or flat.Unit
			end
			local vy = (climbing and 1 or 0) - (diving and 1 or 0)
			local want
			if moving or vy ~= 0 then
				want = math.atan2(moving and 1 or 0, vy * (moving and 0.75 or 1))
				if not moving and vy > 0 then
					want = 0.15
				end
				if depth < 0.6 and vy >= 0 then
					want = math.min(want, math.rad(78)) -- at the surface: flat, chin up
				end
				want = math.clamp(want, 0, math.rad(150))
			else
				want = 0.1 -- treading water, upright
			end
			if plunging then
				want = math.rad(140) -- duck dive: head-first down
			end
			pitch += (want - pitch) * (1 - math.exp(-6 * dt))
			tilt.CFrame = CFrame.lookAt(Vector3.zero, face) * CFrame.Angles(-pitch, 0, 0)
			-- float: lying flat at the surface lifts the root a little so the head stays above water
			local flatK = math.clamp(math.sin(pitch), 0, 1)
			local offset = CFG.SurfaceOffset + (CFG.ProneOffset - CFG.SurfaceOffset) * flatK
			local bob = depth < 0.5 and math.sin(os.clock() * 2) * 0.15 or 0
			local targetY = surface - offset - depth + bob
			-- the stroke drives the body itself (the Humanoid's walk force is unreliable while tilted): kick burst,
			-- glide down, and with no input the glide just bleeds out
			local hv = root.AssemblyLinearVelocity
			local push = k
			if dashing then
				push = math.max(k, 1 + (DD.Burst - 1) * (burstUntil - now) / DD.Time)
			end
			local horiz
			if moving or dashing then
				horiz = (moving and flat.Unit or face) * (CFG.Speed * favorSwim() * push)
			else
				horiz = Vector3.new(hv.X, 0, hv.Z) * math.exp(-2.5 * dt)
			end
			float.VectorVelocity = Vector3.new(horiz.X, math.clamp((targetY - root.Position.Y) * 6, -30, 30), horiz.Z)
			acc += dt
			if acc > 0.4 then
				acc = 0
				if hum:GetState() ~= Enum.HumanoidStateType.Swimming then
					pcall(function()
						hum:ChangeState(Enum.HumanoidStateType.Swimming)
					end)
				end
			end
			local submerged = depth > 1.2
			seaTime += dt
			if submerged then
				breath = math.max(0, breath - dt)
				if breath <= 0 and not outOfBreath then
					outOfBreath = true
					UI.Notice("🫧 OUT OF BREATH! SWIM UP!", T.Red)
				end
			else
				-- 0.1.339 (owner: "breath and swim come back slowly, like catching your breath"): treading water
				breath = math.min(maxBreath(), breath + CFG.Recover.BreathSurface * dt)
				if breath >= maxBreath() * 0.5 then
					outOfBreath = false
				end
			end
			-- one bar: breath while under (or refilling), otherwise how long you can keep swimming
			ticks.Visible = false
			restShown = false
			local kk, label
			if submerged or breath < maxBreath() - 0.05 then
				kk, label = breath / maxBreath(), "🫧 BREATH"
			else
				kk, label = math.max(0, 1 - seaTime / seaMax()), "🏊 SWIM"
			end
			barFill.Size = UDim2.fromScale(kk, 1)
			barText.Text = kk < 0.25 and (submerged and "🫧 OUT OF BREATH!" or "🏊 TIRED: GET OUT!") or label
			barText.TextColor3 = kk < 0.25 and Color3.fromRGB(255, 120, 120) or Color3.new(1, 1, 1)
		else
			-- 0.1.339: on land breath and swim time come back gradually (Recover), the bar shows it filling
			breath = math.min(maxBreath(), breath + CFG.Recover.BreathLand * dt)
			seaTime = math.max(0, seaTime - CFG.Recover.SeaLand * dt)
			outOfBreath = false
			-- a fruit user just pulled out: the server refills the breath, the bar shows it, then goes away
			local sb = player:GetAttribute("SeaBreath")
			if sb and player:GetAttribute("Fruit") then
				bar.Visible = true
				ticks.Visible = true
				lastSeaBreath = sb
				barFill.Size = UDim2.fromScale(sb, 1)
				barText.Text = "🫧 CATCHING BREATH"
				barText.TextColor3 = Color3.new(1, 1, 1)
			elseif not player:GetAttribute("Fruit") and (breath < maxBreath() - 0.05 or seaTime > 0.05) then
				bar.Visible = true
				ticks.Visible = false
				restShown = true
				barFill.Size = UDim2.fromScale(math.clamp(math.min(breath / maxBreath(), 1 - seaTime / seaMax()), 0, 1), 1)
				barText.Text = "🫧 CATCHING BREATH"
				barText.TextColor3 = Color3.new(1, 1, 1)
			elseif ticks.Visible or restShown then
				ticks.Visible = false
				bar.Visible = false
				restShown = false
				lastSeaBreath = 1
			end
		end
	end)
	-- dive: Ctrl (either), gamepad L2
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.LeftControl or kc == Enum.KeyCode.RightControl or kc == Enum.KeyCode.ButtonL2 then
			diveHeld = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local kc = input.KeyCode
		if kc == Enum.KeyCode.LeftControl or kc == Enum.KeyCode.RightControl or kc == Enum.KeyCode.ButtonL2 then
			diveHeld = false
		end
	end)
	-- Jump: under water it swims you up; at the surface it jumps out (onto docks and beaches)
	UserInputService.JumpRequest:Connect(function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not swimming or not root then
			return
		end
		if depth > 1 then
			riseUntil = os.clock() + 0.35
			return
		end
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, CFG.JumpOutVelocity, v.Z)
		wake().Ripple(root.Position, 3, 0.3)
		wake().Froth(root.Position, 4, 1)
		if float then
			float.Enabled = false
			task.delay(0.6, function()
				if float then
					float.Enabled = true
				end
			end)
		end
	end)
	player.CharacterAdded:Connect(function()
		swimming, sinking = false, false
		savedStates = nil -- a new Humanoid starts with every state on
		leapHeld = false
		diveUntil, burstUntil, restShown = 0, 0, false
		float, tilt, sinkForce = nil, nil, nil
		breath = maxBreath()
		depth, seaTime, outOfBreath, diveHeld = 0, 0, false, false
		strokeT, stroking, pitch, riseFrom, leapGuard, lastSeaBreath = 99, false, 0, nil, 0, 1
		if bar then
			bar.Visible = false
			ticks.Visible = false
		end
		if diveBtn then
			diveBtn.Visible = false
		end
	end)
end

return Swim
