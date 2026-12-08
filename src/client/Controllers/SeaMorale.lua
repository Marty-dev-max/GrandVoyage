-- SeaMorale (client, 0.1.48-remake R6 L4, docs/Plan-LivingWorld.md): what a ship's crew mood looks like to the
-- players aboard. The server owns the number (ship attr Morale, ShipService moraleTick, GameConfig.SeaMorale):
--   * a MORALE meter top-centre while you stand on a ship that has one
--   * below ShakenAt: the colours drain and the sea plays tricks: phantom ships at the edge of sight, whispers,
--     will-o'-wisp lights over the water (local only: nobody else sees your phantoms)
--   * push "Panic" (below BrokenAt): the view shakes while the wheel spins out of the captain's hands
--   * 0.1.287 (Ships v3 N5): under the bar, how many cooked dishes the Larder holds (ship attr Larder) and when the crew
--     eats next (attr MealAt, server time); the captain gets a LARDER button that opens it ("OpenLarder")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local GameConfig = require(Shared.Config.GameConfig)
local MasteryCfg = require(Shared.Config.Mastery)
local UI = require(script.Parent.Parent.UI.UIKit)

local SM = {}
local player = Players.LocalPlayer
local CFG = GameConfig.SeaMorale
local WHISPERS = { "...turn back...", "Did you hear that?", "Something is under the hull.", "Land! ...no. Nothing.", "Who's at the wheel?", "They're following us.", "The water is singing." }

local gui, bar, label, info, larderBtn
local T = UI.Theme
local cc
local nextTrick = 0

local function root()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

-- the ship with a Morale attribute under your feet (flat distance within its half length)
local radii = setmetatable({}, { __mode = "k" })
local function shipUnder()
	local r, ships = root(), workspace:FindFirstChild("Ships")
	if not (r and ships) then
		return nil
	end
	for _, m in ipairs(ships:GetChildren()) do
		if m:GetAttribute("Morale") and m.PrimaryPart then
			local rad = radii[m]
			if not rad then
				local e = m:GetExtentsSize()
				rad = math.max(e.X, e.Z) / 2 + 4
				radii[m] = rad
			end
			local p = m.PrimaryPart.Position
			if Vector2.new(r.Position.X - p.X, r.Position.Z - p.Z).Magnitude <= rad and math.abs(r.Position.Y - p.Y) < 60 then
				return m
			end
		end
	end
	return nil
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "GVMorale"
	gui.ResetOnSpawn = false
	-- 0.1.284: under GrandVoyageUI (DisplayOrder 0): at 4 the bar sat over every open window (Ship's Stores tabs, Treasure Chest STORE 1K)
	gui.DisplayOrder = -1
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0)
	f.Position = UDim2.new(0.5, 0, 0, 64)
	f.Size = UDim2.fromOffset(200, 34)
	f.BackgroundTransparency = 1
	f.Parent = gui
	label = UI.Text(f, "MORALE", 12, Color3.new(1, 1, 1), "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(2, 0, 0, 14), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.3 })
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(0, 18)
	back.Size = UDim2.new(1, 0, 0, 10)
	back.BackgroundColor3 = Color3.fromRGB(20, 24, 40)
	back.BorderSizePixel = 0
	back.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(10, 10, 18)
	stroke.Thickness = 2
	stroke.Parent = back
	bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(1, 1)
	bar.BorderSizePixel = 0
	bar.Parent = back
	info = UI.Text(f, "", 10, Color3.fromRGB(255, 226, 170), "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 32), Size = UDim2.new(2, 0, 0, 12), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.3 })
	local _, holder = UI.Button(f, "LARDER", T.Gold, UDim2.fromOffset(92, 28), function()
		task.spawn(function()
			local ok, res = pcall(Net.Request, "OpenLarder")
			local msg = ok and type(res) == "table" and res.msg
			if msg and ok and res.ok == false then
				UI.Toast(msg, "bad")
			end
		end)
	end)
	holder.AnchorPoint = Vector2.new(0, 0.5)
	holder.Position = UDim2.new(1, 10, 0, 23)
	larderBtn = holder
	cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "GVMorale"
	cc.Enabled = false
	cc.Parent = Lighting
end

local function fadeParts(parts, inT, hold, outT, alpha)
	for _, p in ipairs(parts) do
		TweenService:Create(p, TweenInfo.new(inT), { Transparency = alpha }):Play()
	end
	task.delay(inT + hold, function()
		for _, p in ipairs(parts) do
			TweenService:Create(p, TweenInfo.new(outT), { Transparency = 1 }):Play()
		end
	end)
end

local function part(size, color, cf, neon, parent)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.Color, p.CFrame = size, color, cf
	p.Material = neon and Enum.Material.Neon or Enum.Material.SmoothPlastic
	p.Transparency = 1
	p.Parent = parent
	return p
end

-- a dark ship at the edge of sight, beside the bow: it sinks away before you can get close
local function phantomShip()
	local cam = workspace.CurrentCamera
	local look = cam.CFrame.LookVector
	local fwd = Vector3.new(look.X, 0, look.Z).Unit
	local a = math.rad(math.random(-50, 50))
	local dir = CFrame.Angles(0, a, 0):VectorToWorldSpace(fwd)
	local at = Vector3.new(cam.CFrame.Position.X, GameConfig.SeaLevel, cam.CFrame.Position.Z) + dir * math.random(170, 260)
	local cf = CFrame.lookAt(at, at + Vector3.new(-dir.Z, 0, dir.X))
	local m = Instance.new("Model")
	m.Name = "MoralePhantom"
	local dark = Color3.fromRGB(18, 22, 30)
	local parts = {
		part(Vector3.new(9, 5, 30), dark, cf * CFrame.new(0, 1.5, 0), false, m),
		part(Vector3.new(7, 3, 6), dark, cf * CFrame.new(0, 5, 10), false, m),
		part(Vector3.new(1.2, 26, 1.2), dark, cf * CFrame.new(0, 16, -2), false, m),
		part(Vector3.new(14, 12, 0.4), Color3.fromRGB(60, 66, 80), cf * CFrame.new(0, 18, -2), false, m),
		part(Vector3.new(1, 1, 1), Color3.fromRGB(140, 255, 200), cf * CFrame.new(0, 7.5, 13), true, m),
	}
	m.Parent = cam
	fadeParts(parts, 2, 2.5, 2.5, 0.45)
	local t0 = os.clock()
	task.spawn(function()
		while m.Parent and os.clock() - t0 < 7 do
			local k = (os.clock() - t0) / 7
			local list, cfs = {}, {}
			for i, p in ipairs(parts) do
				list[i] = p
				cfs[i] = p.CFrame - Vector3.new(0, k * 0.08, 0)
			end
			workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged)
			task.wait()
		end
		m:Destroy()
	end)
end

-- pale lights bobbing over the water near the hull
local function wisps(ship)
	local p0 = ship.PrimaryPart.Position
	local m = Instance.new("Model")
	m.Name = "MoraleWisps"
	local parts = {}
	for i = 1, 3 do
		local off = Vector3.new(math.random(-40, 40), 0, math.random(-40, 40))
		if off.Magnitude < 25 then
			off = off.Unit * 30
		end
		parts[i] = part(Vector3.new(1.4, 1.4, 1.4), Color3.fromRGB(150, 255, 220), CFrame.new(p0.X + off.X, GameConfig.SeaLevel + 4, p0.Z + off.Z), true, m)
	end
	m.Parent = workspace.CurrentCamera
	fadeParts(parts, 1.2, 3, 1.5, 0.2)
	for _, p in ipairs(parts) do
		TweenService:Create(p, TweenInfo.new(5.5, Enum.EasingStyle.Sine), { CFrame = p.CFrame + Vector3.new(math.random(-12, 12), 5, math.random(-12, 12)) }):Play()
	end
	task.delay(6, function()
		m:Destroy()
	end)
end

local function whisper()
	local t = UI.Text(gui, WHISPERS[math.random(#WHISPERS)], 16, Color3.fromRGB(200, 230, 255), "Display", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(math.random(30, 70) / 100, math.random(30, 60) / 100),
		Size = UDim2.fromOffset(420, 30),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	TweenService:Create(t, TweenInfo.new(1.2), { TextTransparency = 0.25, TextStrokeTransparency = 0.6 }):Play()
	task.delay(2.4, function()
		TweenService:Create(t, TweenInfo.new(1.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.delay(1.6, function()
			t:Destroy()
		end)
	end)
end

local function shake(seconds)
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < seconds do
			local k = 1 - (os.clock() - t0) / seconds
			hum.CameraOffset = Vector3.new(math.random(-10, 10) / 25, math.random(-10, 10) / 25, 0) * k
			task.wait(0.03)
		end
		hum.CameraOffset = Vector3.zero
	end)
end

local function tick()
	local ship = shipUnder()
	local m = ship and ship:GetAttribute("Morale")
	gui.Enabled = m ~= nil
	if not m then
		cc.Enabled = false
		return
	end
	local k = m / 100
	bar.Size = UDim2.fromScale(math.max(k, 0.02), 1)
	bar.BackgroundColor3 = m < CFG.BrokenAt and Color3.fromRGB(230, 60, 60) or m < CFG.ShakenAt and Color3.fromRGB(240, 150, 60) or m < 60 and Color3.fromRGB(240, 210, 80) or Color3.fromRGB(110, 220, 130)
	label.Text = m < CFG.BrokenAt and "MORALE: BROKEN" or m < CFG.ShakenAt and "MORALE: SHAKEN" or "MORALE"
	-- R3 Station Assignment: your post on this ship, if the captain gave you one
	local post = string.match(";" .. (ship:GetAttribute("Stations") or ""), ";" .. player.UserId .. ":(%a+)")
	if post then
		local st = MasteryCfg.Stations[post]
		label.Text ..= "  •  POST: " .. string.upper(st and st.name or post)
	end
	-- N5: the larder and the next crew meal
	local n = ship:GetAttribute("Larder")
	local mealAt = ship:GetAttribute("MealAt")
	local txt = n and ("LARDER: " .. n .. (n == 1 and " DISH" or " DISHES")) or ""
	if mealAt then
		local left = math.max(0, math.floor(mealAt - workspace:GetServerTimeNow()))
		txt ..= string.format("  •  CREW MEAL IN %d:%02d", left // 60, left % 60)
	end
	info.Text = txt
	larderBtn.Visible = ship:GetAttribute("OwnerId") == player.UserId and not ship:GetAttribute("Test")
	local shaken = m < CFG.ShakenAt
	cc.Enabled = shaken
	if shaken then
		local s = (CFG.ShakenAt - m) / CFG.ShakenAt
		cc.Saturation = -0.55 * s
		cc.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(190, 210, 255), s)
		local now = os.clock()
		if now >= nextTrick then
			nextTrick = now + math.random(6, 14) * (1 - 0.4 * s)
			local roll = math.random()
			if roll < 0.45 then
				phantomShip()
			elseif roll < 0.75 then
				whisper()
			else
				wisps(ship)
			end
		end
	end
end

function SM.Start()
	build()
	Net.OnPush("Panic", function(d)
		shake(type(d) == "table" and tonumber(d.seconds) or 2)
	end)
	task.spawn(function()
		while true do
			pcall(tick)
			task.wait(0.5)
		end
	end)
end

return SM
