-- FiringRange (client, 0.1.178-remake): the Firing Drill on Navy Branch 167 (Services/RangeService, Config/FiringRange).
--  * every pop-up target (workspace.FiringRange.Targets, models with attr Up / Kind / Id) tilts up out of the sand when
--    it appears and falls back flat when the server drops it (hit or timed out); runners slide between their A and B
--    attributes. Moved here only (anchored server parts), for everyone near the range.
--  * your own drill ("RangeStart" push): the camera stands behind you looking down range, the mouse becomes a gun
--    sight, a click / tap shoots (Rifle_Fire recoil, musket sound, flash + smoke + tracer), the hit is scored by the
--    server ("RangeShot"); a HUD shows the time, score and streak; Esc or the STOP button quits.
--  * "RangeEnd": the camera comes back and a result window shows the rank, score, accuracy, best and rewards.
-- Other players see your shots through the "RangeShot" FX (flash + smoke at your musket).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Anim = require(Shared.Modules.Anim)
local F = require(Shared.Config.FiringRange)
local VFX = require(script.Parent.VFX)
local Audio = require(script.Parent.Audio)
local UI = require(script.Parent.Parent.UI.UIKit)

local Range = {}
local me = Players.LocalPlayer
local T = UI.Theme

local targets = {} -- model -> { pivot, up (0..1) }
local run -- my drill: { t0, endAt, stand, look, best, score, streak, lastShot, cam = { type, cf, fov }, gui, ... }

local GOLD = Color3.fromRGB(255, 214, 80)
local FLASH = Color3.fromRGB(255, 220, 140)
local SPLINTER = Color3.fromRGB(170, 120, 76)

function Range.Busy()
	return run ~= nil
end

-- ===== the targets: tilt up / down, slide runners =====
local function track(m)
	if not m:IsA("Model") or targets[m] then
		return
	end
	local base = m.PrimaryPart or m:FindFirstChild("Base")
	if not base then
		return
	end
	targets[m] = { pivot = base.CFrame, up = 0 }
	m:PivotTo(base.CFrame * CFrame.Angles(math.pi / 2, 0, 0))
end

local function step(dt)
	local now = workspace:GetServerTimeNow()
	for m, t in pairs(targets) do
		if not m.Parent then
			targets[m] = nil
		else
			local want = m:GetAttribute("Up") and 1 or 0
			local rate = want > t.up and 14 or 9
			t.up += (want - t.up) * math.min(1, dt * rate)
			if math.abs(want - t.up) < 0.002 then
				t.up = want
			end
			local pivot = t.pivot
			local a, b = m:GetAttribute("A"), m:GetAttribute("B")
			if typeof(a) == "Vector3" and typeof(b) == "Vector3" then
				local t0, dur = m:GetAttribute("T0") or now, math.max(0.2, m:GetAttribute("Dur") or 1)
				local k = math.clamp((now - t0) / dur, 0, 1)
				k = k * k * (3 - 2 * k)
				pivot = pivot.Rotation + a:Lerp(b, k)
			end
			-- a little overshoot on the way up (a spring board), flat = lying back away from the shooter
			local up = t.up
			local ang = (1 - up) * math.pi / 2
			if want == 1 and up > 0.85 and up < 0.995 then
				ang -= math.sin((up - 0.85) / 0.15 * math.pi) * 0.12
			end
			m:PivotTo(pivot * CFrame.Angles(ang, 0, 0))
		end
	end
end

-- ===== shooting =====
local function muzzle()
	local char = me.Character
	local gun = char and char:FindFirstChild("RangeMusket")
	local tip = gun and gun:FindFirstChild("Muzzle")
	if tip then
		return tip.Position
	end
	local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("HumanoidRootPart"))
	return hand and hand.Position or workspace.CurrentCamera.CFrame.Position
end

local function shotFX(from, to, hit)
	VFX.Flash(from, FLASH, 2.2)
	VFX.Smoke(from, Color3.fromRGB(220, 220, 214), 6, 1.2)
	if to then
		VFX.Beam(from, to, Color3.fromRGB(255, 236, 190), 0.12, 0.09)
		if hit then
			VFX.Sparks(to, SPLINTER, 10, 22)
		else
			VFX.Smoke(to, Color3.fromRGB(226, 206, 160), 5, 1.5)
		end
	end
	Audio.Play("MusketShot", { pos = from, volume = 0.8 })
end

local hud -- { frame, time, score, streak, big }

local function setHud()
	if not hud or not run then
		return
	end
	local left = math.max(0, run.endAt - workspace:GetServerTimeNow())
	hud.time.Text = string.format("%d", math.ceil(left))
	hud.time.TextColor3 = left <= 5 and T.Red or T.Text
	hud.score.Text = tostring(run.score)
	local mult = F.Mult(run.streak)
	hud.streak.Text = run.streak > 0 and string.format("x%.1f  %d IN A ROW", mult, run.streak) or "Shoot pirates. NOT the Marines!"
	hud.streak.TextColor3 = run.streak >= F.StreakMax and GOLD or (run.streak > 0 and T.Positive or T.TextMeta)
	local pre = run.t0 - workspace:GetServerTimeNow()
	if pre > 0 then
		hud.big.Visible = true
		hud.big.Text = tostring(math.ceil(pre))
	elseif pre > -0.7 then
		hud.big.Visible = true
		hud.big.Text = "FIRE!"
	else
		hud.big.Visible = false
	end
end

local function targetOf(inst)
	local m = inst and inst:FindFirstAncestorOfClass("Model")
	if m and m.Name == "RangeTarget" and m:GetAttribute("Up") then
		return m
	end
	return nil
end

local function shoot(screenPos, viewport)
	if not run then
		return
	end
	local now = workspace:GetServerTimeNow()
	if now < run.t0 or now > run.endAt or os.clock() - run.lastShot < F.ShotGap then
		return
	end
	run.lastShot = os.clock()
	local cam = workspace.CurrentCamera
	local ray = viewport and cam:ViewportPointToRay(screenPos.X, screenPos.Y) or cam:ScreenPointToRay(screenPos.X, screenPos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { me.Character }
	local res = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	local to = res and res.Position or (ray.Origin + ray.Direction * 200)
	local m = res and targetOf(res.Instance)
	local hum = me.Character and me.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		Anim.Play(hum, "Rifle_Fire")
	end
	shotFX(muzzle(), to, m ~= nil)
	local payload = { id = m and m:GetAttribute("Id") or nil, part = m and res.Instance.Name or nil }
	task.spawn(function()
		local r = Net.Request("RangeShot", payload)
		if not run or not r or not r.ok or type(r.data) ~= "table" then
			return
		end
		local d = r.data
		run.score, run.streak = d.score or run.score, d.streak or 0
		if d.friendly then
			VFX.Number(to, string.format("%d  NAVY!", d.pts or 0), T.Red, true)
			Audio.Play("Bell", { pitch = 0.6 })
			UI.FloatText("Don't shoot the Marines!", T.Red, UDim2.fromScale(0.5, 0.3))
		elseif d.hit then
			VFX.Number(to, "+" .. tostring(d.pts), d.head and GOLD or Color3.fromRGB(255, 255, 255), d.head)
			Audio.Play("ShotHit", { pos = to, pitch = d.head and 1.25 or 1 })
		end
		setHud()
	end)
end

-- ===== the drill's screen: HUD, sight, results =====
local function buildHud()
	local frame = Instance.new("Frame")
	frame.Name = "FiringDrill"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.ZIndex = 15
	frame.Parent = UI.Root
	local card = UI.Card(frame, UDim2.fromOffset(460, 100), T.Panel)
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.Position = UDim2.new(0.5, 0, 0, 58)
	UI.Label(card, "FIRING DRILL", "Meta", { Position = UDim2.fromOffset(16, 8), Size = UDim2.fromOffset(200, 18) })
	local time = UI.Text(card, "40", 36, T.Text, "Display", { Position = UDim2.fromOffset(16, 26), Size = UDim2.fromOffset(110, 42), TextWrapped = false })
	UI.Label(card, "SCORE", "Meta", { Position = UDim2.fromOffset(136, 8), Size = UDim2.fromOffset(120, 18) })
	local score = UI.Text(card, "0", 32, GOLD, "Display", { Position = UDim2.fromOffset(136, 28), Size = UDim2.fromOffset(190, 40), TextWrapped = false })
	UI.Label(card, "Best " .. tostring(run.best or 0), "Meta", { Position = UDim2.fromOffset(330, 8), Size = UDim2.fromOffset(114, 18), TextXAlignment = Enum.TextXAlignment.Right })
	local streak = UI.Text(card, "", 12, T.TextMeta, "Bold", { Position = UDim2.fromOffset(16, 74), Size = UDim2.new(1, -32, 0, 18) })
	-- UI.Button returns (button, holder): place the holder (the button itself sits at 0, 0 inside it)
	local _, stop = UI.Button(card, "STOP", T.Red, UDim2.fromOffset(84, 34), function()
		Net.Request("RangeStop", {})
	end)
	stop.AnchorPoint = Vector2.new(1, 0)
	stop.Position = UDim2.new(1, -14, 0, 34)
	local big = UI.Text(frame, "3", 120, GOLD, "Display", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(500, 140),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	-- the gun sight that follows the mouse (touch: none, you tap the target)
	local sight = Instance.new("Frame")
	sight.Name = "Sight"
	sight.AnchorPoint = Vector2.new(0.5, 0.5)
	sight.Size = UDim2.fromOffset(34, 34)
	sight.BackgroundTransparency = 1
	sight.Visible = not UI.IsMobile
	sight.ZIndex = 40
	sight.Parent = frame
	local ring = Instance.new("Frame")
	ring.Size = UDim2.fromScale(1, 1)
	ring.BackgroundTransparency = 1
	ring.Parent = sight
	UI.Corner(ring, 99)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(255, 255, 255)
	st.Thickness = 2
	st.Parent = ring
	for _, s in ipairs({ { 2, 10, 0.5, 0 }, { 2, 10, 0.5, 1 }, { 10, 2, 0, 0.5 }, { 10, 2, 1, 0.5 } }) do
		local tick = Instance.new("Frame")
		tick.BorderSizePixel = 0
		tick.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Size = UDim2.fromOffset(s[1], s[2])
		tick.Position = UDim2.fromScale(s[3], s[4])
		tick.Parent = sight
	end
	local dot = Instance.new("Frame")
	dot.BorderSizePixel = 0
	dot.BackgroundColor3 = T.Red
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(4, 4)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Parent = sight
	hud = { frame = frame, time = time, score = score, streak = streak, big = big, sight = sight }
	setHud()
end

local function results(d)
	local win = UI.Window("RangeResult", "Firing Drill", UDim2.fromOffset(420, 430), T.Blue, "🎯")
	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Size = UDim2.fromScale(1, 1)
	body.Parent = win.body
	local color = typeof(d.color) == "Color3" and d.color or GOLD
	if d.reason ~= "done" then
		UI.Label(body, d.reason == "stopped" and "Drill stopped: no reward." or "You left the firing line: no reward.", "Body", {
			Position = UDim2.fromOffset(20, 16), Size = UDim2.new(1, -40, 0, 50),
		})
	end
	local rank = UI.Text(body, d.rank or "D", 96, color, "Display", {
		Position = UDim2.fromOffset(20, 50), Size = UDim2.fromOffset(150, 110), TextXAlignment = Enum.TextXAlignment.Center,
	})
	UI.Pop(rank, 0.3)
	UI.Label(body, "SCORE", "Meta", { Position = UDim2.fromOffset(190, 64), Size = UDim2.fromOffset(180, 18) })
	UI.Text(body, tostring(d.score or 0), 36, GOLD, "Display", { Position = UDim2.fromOffset(190, 84), Size = UDim2.fromOffset(210, 44), TextWrapped = false })
	if d.newBest then
		UI.Text(body, "NEW BEST!", 18, T.Positive, "Display", { Position = UDim2.fromOffset(190, 130), Size = UDim2.fromOffset(200, 22) })
	else
		UI.Label(body, "Best " .. tostring(d.best or 0), "Meta", { Position = UDim2.fromOffset(190, 132), Size = UDim2.fromOffset(200, 20) })
	end
	local acc = (d.shots or 0) > 0 and math.floor((d.hits or 0) / d.shots * 100 + 0.5) or 0
	local lines = {
		string.format("Hits %d / %d shots  (%d%%)", d.hits or 0, d.shots or 0, acc),
		string.format("Best streak %d", d.bestStreak or 0),
		(d.navy or 0) > 0 and string.format("Marine cut-outs shot: %d", d.navy) or "No Marine cut-outs shot",
	}
	for i, s in ipairs(lines) do
		UI.Label(body, s, "Body", { Position = UDim2.fromOffset(24, 172 + (i - 1) * 26), Size = UDim2.new(1, -48, 0, 24) })
	end
	UI.Divider(body, { Position = UDim2.fromOffset(20, 256), Size = UDim2.new(1, -40, 0, 1) })
	local rw = {}
	if (d.beli or 0) > 0 then
		table.insert(rw, "+" .. tostring(d.beli) .. " Doubloons")
	end
	if (d.xp or 0) > 0 then
		table.insert(rw, "+" .. tostring(d.xp) .. " Gunner XP")
	end
	UI.Text(body, #rw > 0 and table.concat(rw, "    ") or "No reward", 20, #rw > 0 and T.Positive or T.TextMeta, "Bold", {
		Position = UDim2.fromOffset(24, 268), Size = UDim2.new(1, -48, 0, 26),
	})
	if d.late then
		UI.Label(body, string.format("You have run %d drills today: later ones pay less.", F.Reward.FullRuns), "Meta", {
			Position = UDim2.fromOffset(24, 298), Size = UDim2.new(1, -48, 0, 36),
		})
	end
	local _, again = UI.Button(body, "Again", T.Green, UDim2.fromOffset(140, 40), function()
		win.frame:Destroy()
		local r = Net.Request("RangeBegin", {})
		if not r.ok and r.msg then
			UI.Toast(r.msg, "bad")
		end
	end)
	again.Position = UDim2.new(0.5, -70, 1, -58)
end

local function stopRun()
	local r = run
	run = nil
	if not r then
		return
	end
	if r.conn then
		r.conn:Disconnect()
	end
	if hud then
		hud.frame:Destroy()
		hud = nil
	end
	UserInputService.MouseIconEnabled = true
	local cam = workspace.CurrentCamera
	cam.CameraType = r.camType or Enum.CameraType.Custom
	cam.FieldOfView = r.fov or 70
	local char = me.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		root.Anchored = false
	end
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		Anim.Stop(hum, "Rifle_Aim", 0.2)
	end
end

local function begin(d)
	if run then
		stopRun()
	end
	if typeof(d.stand) ~= "CFrame" or typeof(d.look) ~= "Vector3" then
		return
	end
	local cam = workspace.CurrentCamera
	run = {
		t0 = d.t0 or 0, endAt = d.endAt or 0, best = d.best or 0, score = 0, streak = 0, lastShot = 0,
		camType = cam.CameraType, fov = cam.FieldOfView,
	}
	local stand = d.stand
	local dir = Vector3.new(d.look.X - stand.X, 0, d.look.Z - stand.Z).Unit
	-- first person from just past the shed's front posts and the bench (a camera behind the shooter looked through the
	-- posts: Studio play-test 0.1.178); the shooter is behind it, the tracer flies in from the musket
	local camPos = stand.Position + Vector3.new(0, 7.5, 0) + dir * 8.5
	buildHud()
	UserInputService.MouseIconEnabled = UI.IsMobile
	task.delay(0.25, function()
		if not run then
			return
		end
		local char = me.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root then
			root.Anchored = true
			root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
		end
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			Anim.Play(hum, "Rifle_Aim", { fade = 0.2 })
		end
	end)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 56
	cam.CFrame = CFrame.lookAt(camPos, d.look + Vector3.new(0, 3, 0))
	run.conn = RunService.RenderStepped:Connect(function()
		if not run then
			return
		end
		cam.CameraType = Enum.CameraType.Scriptable
		setHud()
		if hud and hud.sight.Visible then
			local m = UserInputService:GetMouseLocation()
			hud.sight.Position = UDim2.fromOffset(m.X / math.max(0.01, UI.GetScale()), m.Y / math.max(0.01, UI.GetScale()))
		end
	end)
end

function Range.Start()
	task.spawn(function()
		local folder = workspace:WaitForChild("FiringRange", 120)
		local tf = folder and folder:WaitForChild("Targets", 30)
		if not tf then
			return
		end
		for _, m in ipairs(tf:GetChildren()) do
			track(m)
		end
		tf.ChildAdded:Connect(function(m)
			task.defer(track, m)
		end)
	end)
	RunService.Heartbeat:Connect(step)
	Net.OnPush("RangeStart", begin)
	Net.OnPush("RangeEnd", function(d)
		stopRun()
		results(d)
	end)
	Net.OnFX(function(kind, d)
		if kind ~= "RangeShot" or type(d) ~= "table" or d.uid == me.UserId then
			return
		end
		local p = Players:GetPlayerByUserId(d.uid or 0)
		local gun = p and p.Character and p.Character:FindFirstChild("RangeMusket")
		local tip = gun and gun:FindFirstChild("Muzzle")
		if tip then
			shotFX(tip.Position, nil, false)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not run then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			Net.Request("RangeStop", {})
			return
		end
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			shoot(Vector2.new(input.Position.X, input.Position.Y))
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
			local v = workspace.CurrentCamera.ViewportSize
			shoot(Vector2.new(v.X / 2, v.Y / 2), true)
		end
	end)
	me.CharacterRemoving:Connect(stopRun)
end

return Range
