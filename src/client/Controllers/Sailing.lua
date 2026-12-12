-- Sailing (client): sail levels + steering, ship HUD, cannon aim arcs + aim circle, wind streaks that
-- show where you can sail, zone banners, ocean ambience and music switching.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService") -- InputObject.Position excludes the top-bar inset; ViewportPointToRay needs it
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local Islands = require(Shared.Config.Islands)
local ShipParts = require(Shared.Config.ShipParts).Parts
local ShipHull = require(Shared.Modules.ShipHull)
local SeaZones = require(Shared.Modules.SeaZones)
local Net = require(Shared.Modules.Net)
local UI = require(script.Parent.Parent.UI.UIKit)
local Audio = require(script.Parent.Audio)
local Settings = require(script.Parent.Settings)
local Atmos = require(script.Parent.Atmos)
local State = require(script.Parent.Parent.State)
local MasteryCfg = require(Shared.Config.Mastery)
local ClassesCfg = require(Shared.Config.Classes) -- remake M4: the Emergency Repair skill
local WindM = require(Shared.Modules.Wind) -- Mastery v2 M5: wind direction (same math as the server)
local Currents = require(Shared.Modules.Currents) -- Mastery v2 M5: sea currents
local Waves = require(Shared.Modules.Waves)
local WeatherM = require(Shared.Modules.Weather) -- Mastery v2 M6: storms + whirlpools (shared math)
local WeatherCtl = require(script.Parent.Weather) -- ... and the live list the client draws
local Recruits = require(Shared.Config.Recruits) -- Ships v3 N7: crew combos
local WEATHER_WARN = 700 -- Storm Sense (Navigator Lv 30) warns of weather within this many studs of its edge

local Sailing = {}
local Gunner = MasteryCfg.Gunner

local function masteryLv(field)
	local m = State.profile and State.profile.mastery and State.profile.mastery[field]
	return (m and m.lv) or 1
end
local function gunnerLv()
	return masteryLv("Gunner")
end
-- remake M4: Emergency Repair (Shipwright Lv 30) also has a button on the ship card (its skill key is taken at the helm)
local EMERGENCY = ClassesCfg.SkillById.EmergencyRepair
local HARDTURN = ClassesCfg.SkillById.HardTurn -- Mastery v2 M6 (Navigator Lv 50), same idea
-- its cooldown lives in State.cooldowns (shared with the hotbar slot, Combat)
local player = Players.LocalPlayer
local T = UI.Theme
local New = UI.New
local sailLevel = 0 -- -1 reverse, 0 stop, 1-3 sails
local heardSail = 0 -- 0.1.391: the sail level the rope sound last played for
local lastThrottleInput = 0
local hud, aimMarker
local lastZone
local windFolder = Instance.new("Folder")
windFolder.Name = "WindFX"
windFolder.Parent = workspace

local function myShip()
	local ships = workspace:FindFirstChild("Ships")
	return ships and ships:FindFirstChild("Ship_" .. player.UserId)
end

local function seated(ship)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local seat = ship and ship:FindFirstChild("HelmSeat", true)
	return seat and h and seat.Occupant == h
end

local function root()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function aboard(ship)
	local r = root()
	local sr = ship and ship.PrimaryPart
	if not r or not sr then
		return false
	end
	return (Vector2.new(r.Position.X, r.Position.Z) - Vector2.new(sr.Position.X, sr.Position.Z)).Magnitude < sr.Size.Magnitude / 2 + 4
end

-- ===== HUD =====
local zoneInfo = {
	Lane = { text = "🌬️ OPEN SEA  •  strong wind", color = T.Ocean },
	Edge = { text = "⚠️ NEAR THE " .. string.upper(Islands.CalmName) .. "  •  wind fading", color = T.Orange },
	GrandCurrent = { text = "🌊 " .. string.upper(Islands.RedLine.nextSea), color = T.Purple },
	CalmBelt = { text = "☠️ " .. string.upper(Islands.CalmName) .. "  •  NO WIND! SEA BEASTS!", color = T.Red },
	RedLine = { text = "⛰️ " .. string.upper(Islands.RedLine.name), color = T.Purple },
}

-- v0.25.113 (owner: the panel hid behind the character card, too much small text): a compact card ABOVE the character
-- card. 0.1.115 (owner: "everything is crammed in one box, hard to read; split it up on the screen"): three groups:
--   * STATUS card (left, above the character card): ship name, HP, the zone / weather chip
--   * HELM bar (bottom centre, only while you sit at the helm; the skill hotbar steps aside there): SAIL - / readouts /
--     SAIL +, then GUNS / the reload bar / FIRE. Every ship shows the same buttons in the same place so players learn
--     one layout: the rowboat's SAIL buttons read ROW (they set the rowing pace) and FIRE greys out as NO GUNS
--   * SHIP actions column (right edge): DOCK, STATIONS, LAMPS, then the extras a ship or a Mastery unlocks
local function panel(name, props)
	local f = New("Frame", { Name = name, BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, Parent = UI.Root })
	for k, v in pairs(props) do
		f[k] = v
	end
	UI.Corner(f, 14)
	New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.PanelDeep), Rotation = 90, Parent = f })
	UI.Stroke(f, T.Edge, 3)
	UI.Pad(f, 8)
	return f
end

local HELM_W = 500 -- inner width of the helm bar
-- bottom centre on PC; phones and small windows put it top centre under the MORALE meter (its own ScreenGui at
-- y 64..98 px), clear of the thumbstick and the jump button. Read when it shows: at start the viewport is not sized yet
local function placeHelm(helm)
	local low = not UI.IsMobile and workspace.CurrentCamera.ViewportSize.X >= 1100
	helm.AnchorPoint = Vector2.new(0.5, low and 1 or 0)
	helm.Position = low and UDim2.new(0.5, 0, 1, -14) or UDim2.new(0.5, 0, 0, math.ceil(108 / UI.GetScale()))
end
local function buildHud()
	-- STATUS (remake: x 62 keeps it right of the HP / SP / EXP tubes bottom-left)
	local f = panel("ShipHUD", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 62, 1, -192), Size = UDim2.fromOffset(300, 0), AutomaticSize = Enum.AutomaticSize.Y })
	UI.List(f, nil, 6)
	local name = UI.Text(f, "Ship", 18, T.Gold, "Display", { Size = UDim2.new(1, 0, 0, 22), TextWrapped = false, LayoutOrder = 1 })
	local hp = UI.Bar(f, T.Green, UDim2.new(1, 0, 0, 22), "HP")
	hp.back.LayoutOrder = 2
	-- Ships v3 N2 (0.1.264): part health chips SAILS / HELM / GUNS (model attributes Rig / Helm / Guns / GunsDown)
	local partRow = New("Frame", { Name = "Parts", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 3, Parent = f })
	UI.List(partRow, Enum.FillDirection.Horizontal, 6)
	local partChips = {}
	for i, key in ipairs({ "Rig", "Helm", "Guns" }) do
		local c = New("Frame", { Name = key, Size = UDim2.new(1 / 3, -4, 1, 0), BackgroundColor3 = T.PanelDeep, LayoutOrder = i, Parent = partRow })
		UI.Corner(c, 6)
		UI.Stroke(c, T.Edge, 2)
		partChips[key] = UI.Text(c, "", 11, T.Text, "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
	end
	local zone = New("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = T.Ocean, LayoutOrder = 4, Parent = f })
	UI.Corner(zone, 6)
	UI.Stroke(zone, T.Edge, 2)
	local zoneText = UI.Text(zone, "", 13, T.Text, "Bold", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })

	-- HELM (placed each time it shows: placeHelm)
	local helm = panel("ShipHelm", {
		Size = UDim2.fromOffset(HELM_W + 16, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	UI.List(helm, nil, 8)
	local function cell(parent, label, w, h, order)
		local c = New("Frame", { Size = UDim2.fromOffset(w, h), BackgroundColor3 = T.PanelDeep, LayoutOrder = order, Parent = parent })
		UI.Corner(c, 6)
		UI.Stroke(c, T.Edge, 2)
		local l = UI.Text(c, label, 10, T.TextSoft, "Display", { Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 12), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
		local v = UI.Text(c, "-", 18, T.Text, "Display", { Position = UDim2.new(0, 0, 0, 18), Size = UDim2.new(1, 0, 1, -20), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
		return v, l
	end
	local function hrow(parent, h, order)
		local r = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, h), LayoutOrder = order, Parent = parent })
		local l = UI.List(r, Enum.FillDirection.Horizontal, 6)
		l.VerticalAlignment = Enum.VerticalAlignment.Center
		return r
	end
	local function btnIn(parent, text, color, w, h, order, fn)
		local b, holder = UI.Button(parent, text, color, UDim2.fromOffset(w, h), fn)
		holder.LayoutOrder = order
		return b, holder
	end
	-- row 1: SAIL -  [SPEED] [WIND] [SAILS]  SAIL +
	local drive = hrow(helm, 50, 1)
	local sailDownB, sailDownH = btnIn(drive, "SAIL -", T.OceanDark, 92, 46, 1, function()
		sailLevel = math.max(-1, sailLevel - 1)
	end)
	local speedT = cell(drive, "SPEED", 92, 50, 2)
	local windT = cell(drive, "WIND", 106, 50, 3)
	local sailT, sailLabel = cell(drive, "SAILS", 92, 50, 4)
	local sailUpB, sailUpH = btnIn(drive, "SAIL +", T.Ocean, 92, 46, 5, function()
		sailLevel = math.min(3, sailLevel + 1)
	end)
	-- Mastery v2 M5: a little arrow in the WIND cell = where the wind blows, seen from the helm (up = the bow)
	-- (0.1.18: 22 px with a dark outline; the 14 px one read like a pointing hand) sits right of the % value
	local windArrow = New("Frame", { Name = "WindArrow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -14, 0, 31), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Parent = windT.Parent })
	-- pixel rows { y, width, height }: a stepped arrowhead on top of a thick shaft
	local ARROW = { { 0, 4, 2 }, { 2, 8, 2 }, { 4, 12, 2 }, { 6, 16, 2 }, { 8, 6, 12 } }
	windT.Size = UDim2.new(1, -24, 1, -20) -- the % centres in the room left of the arrow
	for layer = 1, 2 do
		local grow = layer == 1 and 2 or 0
		for _, r in ipairs(ARROW) do
			New("Frame", { BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, r[1] + 1 - grow / 2), Size = UDim2.fromOffset(r[2] + grow, r[3] + grow), BackgroundColor3 = layer == 1 and Color3.fromRGB(28, 22, 40) or T.Gold, ZIndex = layer + 1, Parent = windArrow })
		end
	end
	-- row 2: [GUNS] [reload bar] FIRE
	local guns = hrow(helm, 44, 2)
	local gunT = cell(guns, "GUNS", 92, 44, 1)
	local reload = UI.Bar(guns, T.Orange, UDim2.fromOffset(HELM_W - 92 - 104 - 12, 24), "READY")
	reload.back.LayoutOrder = 2
	-- Mastery v2 M3: the active-reload zones (F once while the fill passes the green)
	local function zoneFrame(color, tr)
		return New("Frame", { BackgroundColor3 = color, BackgroundTransparency = tr, BorderSizePixel = 0, ZIndex = 2, Visible = false, Parent = reload.back })
	end
	local zones = { y1 = zoneFrame(T.Gold, 0.45), y2 = zoneFrame(T.Gold, 0.45), g = zoneFrame(T.Green, 0.15) }
	local fireB, fireH = btnIn(guns, "FIRE", T.Red, 104, 42, 3, function()
		Sailing.Fire()
	end)

	-- SHIP actions (right edge, a little below the middle)
	local acts = panel("ShipActions", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 30), Size = UDim2.fromOffset(196, 0), AutomaticSize = Enum.AutomaticSize.Y })
	UI.List(acts, nil, 8)
	UI.Text(acts, "SHIP", 12, T.Gold, "Display", { Size = UDim2.new(1, 0, 0, 14), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 0 })
	local AW, AH = 180, 36
	btnIn(acts, "T: DOCK", T.Green, AW, AH, 1, function()
		local res = Net.Request("DockShip")
		UI.Toast(res.msg or (res.ok and "Docked" or "Cannot dock"), res.ok and "good" or "bad") -- v0.25.117 (owner): no bell
	end)
	-- R3 Station Assignment (0.1.51): posts for the players aboard
	btnIn(acts, "STATIONS", T.Ocean, AW, AH, 2, function()
		require(script.Parent.Parent.UI.Panels).Open("Stations")
	end)
	-- v0.25.155 (Plan-Ships-v2 phase 3): the lamps switch, special weapons (R), powder kegs (X)
	local lightB = btnIn(acts, "LAMPS AUTO", T.Gold, AW, AH, 3, function()
		local ship = myShip()
		if ship then
			local nextMode = ({ auto = "on", on = "off", off = "auto" })[ship:GetAttribute("Lights") or "auto"]
			task.spawn(Net.Request, "ShipLights", { mode = nextMode })
		end
	end)
	local specialB, specialH = btnIn(acts, "R: HARPOON", T.Purple, AW, AH, 4, function()
		Sailing.FireAtNearest("FireSpecial")
	end)
	local kegB, kegH = btnIn(acts, "X: KEG", T.Orange, AW, AH, 5, function()
		Sailing.DropKeg()
	end)
	-- Mastery v2 M3 (Gunner Lv 30 / 50): shot type (Z) and Full Broadside (C)
	local row3 = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(AW, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 6, Visible = false, Parent = acts })
	UI.List(row3, nil, 8)
	local shotB, shotH = btnIn(row3, "Z: ROUND", T.OceanDark, AW, AH, 1, function()
		Sailing.NextShot()
	end)
	local broadB, broadH = btnIn(row3, "C: BROADSIDE", T.Red, AW, AH, 2, function()
		Sailing.FireAtNearest("Broadside")
	end)
	-- the Mastery skills whose hotbar keys are taken at the helm get a button here (cooldown shared via State.cooldowns)
	local row4 = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(AW, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 7, Visible = false, Parent = acts })
	UI.List(row4, nil, 8)
	local function castFromCard(skill)
		local res = Net.Request("CastSkill", { skillId = skill.id })
		if res.ok then
			State.cooldowns[skill.id] = os.clock() + ((res.data and res.data.cd) or skill.cd)
		elseif res.msg and not res.throttled then
			UI.Toast(res.msg, "bad")
		end
	end
	local repairB, repairH = btnIn(row4, "REPAIR", T.Green, AW, AH, 1, function()
		castFromCard(EMERGENCY)
	end)
	-- M6 Hard Turn (Navigator Lv 50): hold A or D while you press it
	local turnB, turnH = btnIn(row4, "HARD TURN", T.Purple, AW, AH, 2, function()
		castFromCard(HARDTURN)
	end)
	-- Ships v3 N7: crew combos, one button per combo a Devoted sailor aboard unlocks (player attr CrewCombos)
	local row5 = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(AW, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 8, Visible = false, Parent = acts })
	UI.List(row5, nil, 6)
	UI.Text(row5, "CREW COMBOS", 10, T.Gold, "Display", { Size = UDim2.new(1, 0, 0, 12), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 0 })
	local comboB = {}
	for i, id in ipairs(Recruits.ComboOrder) do
		local c = Recruits.Combos[id]
		local b, h = btnIn(row5, string.upper(c.name), T.Gold, AW, 32, i, function()
			Sailing.Combo(id)
		end)
		UI.Tooltip(b, function()
			return c.name .. ": " .. c.desc .. " (" .. c.cd .. " s cooldown, needs a Devoted " .. c.prof .. ")"
		end)
		comboB[id] = { b = b, h = h }
	end
	hud = { row5 = row5, comboB = comboB, frame = f, partRow = partRow, partChips = partChips, helm = helm, acts = acts, windArrow = windArrow, row4 = row4, repairB = repairB, repairH = repairH, turnB = turnB, turnH = turnH, name = name, hp = hp, zone = zone, zoneText = zoneText, speedT = speedT, windT = windT, sailT = sailT, sailLabel = sailLabel, gunT = gunT, reload = reload,
		specialB = specialB, specialH = specialH, kegB = kegB, kegH = kegH, lightB = lightB, zones = zones,
		row3 = row3, shotB = shotB, shotH = shotH, broadB = broadB, broadH = broadH,
		sailDownB = sailDownB, sailDownH = sailDownH, sailUpB = sailUpB, sailUpH = sailUpH, fireB = fireB, fireH = fireH }
end


-- v0.25.155 (#21): the TEST SAIL panel above the ship card: wind and time of day to try, then back to the builder
local testHud
local function buildTestHud()
	local f = New("Frame", { Name = "TestSailHUD", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 62, 1, -502), Size = UDim2.fromOffset(340, 132), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, Parent = UI.Root })
	UI.Corner(f, 12)
	New("UIGradient", { Color = ColorSequence.new(T.PanelTop, T.PanelDeep), Rotation = 90, Parent = f })
	UI.Stroke(f, T.Edge, 3)
	UI.Pad(f, 8)
	UI.List(f, nil, 5)
	UI.Text(f, "TEST SAIL: FREE, NO DAMAGE", 12, T.Gold, "Display", { Size = UDim2.new(1, 0, 0, 14), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 1 })
	local wind = 1
	local windRow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2, Parent = f })
	UI.List(windRow, Enum.FillDirection.Horizontal, 4).VerticalAlignment = Enum.VerticalAlignment.Center
	local windT
	local function setWind(w)
		wind = math.clamp(w, 0, 1.5)
		windT.Text = "WIND " .. math.floor(wind * 100 + 0.5) .. "%"
		task.spawn(Net.Request, "ShipTestWind", { wind = wind })
	end
	local _, h1 = UI.Button(windRow, "-", T.OceanDark, UDim2.fromOffset(44, 28), function()
		setWind(wind - 0.25)
	end)
	h1.LayoutOrder = 1
	windT = UI.Text(windRow, "WIND 100%", 14, T.Text, "Display", { Size = UDim2.fromOffset(150, 28), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, LayoutOrder = 2 })
	local _, h2 = UI.Button(windRow, "+", T.Ocean, UDim2.fromOffset(44, 28), function()
		setWind(wind + 0.25)
	end)
	h2.LayoutOrder = 3
	local timeRow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 3, Parent = f })
	UI.List(timeRow, Enum.FillDirection.Horizontal, 4)
	for i, c in ipairs({ { "DAY", 13 }, { "DUSK", 18.3 }, { "NIGHT", 23 }, { "LIVE", false } }) do
		local _, h = UI.Button(timeRow, c[1], T.Gold, UDim2.fromOffset(77, 28), function()
			Atmos.SetClock(c[2] or nil)
		end)
		h.LayoutOrder = i
	end
	local _, hb = UI.Button(f, "BACK TO SHIPYARD", T.Green, UDim2.new(1, 0, 0, 32), function()
		Atmos.SetClock(nil)
		local res = Net.Request("TestSailEnd")
		if not res.ok and res.msg then
			UI.Toast(res.msg, "bad")
		end
	end)
	hb.LayoutOrder = 4
	testHud = { frame = f, reset = function()
		wind = 1
		windT.Text = "WIND 100%"
	end }
end

local function sailText()
	if sailLevel < 0 then
		return "REVERSE"
	elseif sailLevel == 0 then
		return "furled"
	end
	return sailLevel .. "/3" -- (the pixel font has no block glyphs)
end

local wasVisible = false
-- Mastery v2 M5: Navigators Lv 10+ (Wind Reader) see a current as white streaks sliding along the water around their
-- ship (local blocks on the voxel sea surface). Lower levels only feel it.
local streakAcc = 0
local streakFolder
local function currentStreaks(ship, dt)
	if not ship or masteryLv("Navigator") < 10 then
		return
	end
	streakAcc += dt
	if streakAcc < 0.09 then
		return
	end
	streakAcc = 0
	local center = ship:GetPivot().Position
	local dir, k = Currents.At(center.X, center.Z)
	if not dir or k < 0.15 then
		return
	end
	if not streakFolder or not streakFolder.Parent then
		streakFolder = Instance.new("Folder")
		streakFolder.Name = "GVCurrentStreaks"
		streakFolder.Parent = workspace
	end
	local a = math.random() * math.pi * 2
	local r = 14 + math.random() * 40
	local x, z = center.X + math.cos(a) * r, center.Z + math.sin(a) * r
	local _, kHere = Currents.At(x, z)
	if kHere < 0.1 then
		return -- outside the lane: no streak there
	end
	local y = GameConfig.SeaLevel + Waves.Height(x, z, Waves.Now(), Waves.Damp(x, z)) + 0.5
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(235, 250, 255)
	p.Size = Vector3.new(0.5, 0.25, 3 + math.random() * 3)
	p.Transparency = 1
	p.CFrame = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(x, y, z) + dir)
	p.Parent = streakFolder
	local life = 1.6
	local goal = p.CFrame + dir * (Currents.Drift * 2.5 + 6) * life
	game:GetService("TweenService"):Create(p, TweenInfo.new(life, Enum.EasingStyle.Linear), { CFrame = goal }):Play()
	game:GetService("TweenService"):Create(p, TweenInfo.new(life * 0.3), { Transparency = 0.35 }):Play()
	task.delay(life * 0.6, function()
		if p.Parent then
			game:GetService("TweenService"):Create(p, TweenInfo.new(life * 0.4), { Transparency = 1 }):Play()
		end
	end)
	game:GetService("Debris"):AddItem(p, life + 0.1)
end

local function updateHud(ship)
	if not hud then
		return
	end
	local show = ship ~= nil and aboard(ship)
	local atHelm = show and seated(ship)
	hud.frame.Visible = show
	hud.acts.Visible = show
	if atHelm and not hud.helm.Visible then
		placeHelm(hud.helm)
		UI.Pop(hud.helm, 0.7)
	end
	hud.helm.Visible = atHelm
	local testing = ship ~= nil and ship:GetAttribute("Test") == true
	if testHud then
		if testing and not testHud.frame.Visible then
			testHud.reset()
		end
		testHud.frame.Visible = testing
	end
	if show and not wasVisible then
		UI.Pop(hud.frame, 0.7)
	end
	wasVisible = show
	if not show then
		return
	end
	-- S2 QA: a sinking ship's HP attribute goes below 0 (flood ticks after the last shell): never show "-38 / 1,550"
	local hp, max = math.max(0, ship:GetAttribute("HP") or 0), ship:GetAttribute("MaxHP") or 1
	hud.name.Text = (ship:GetAttribute("Test") and "TEST: " or "") .. (ship:GetAttribute("ShipName") or "Ship")
	-- Ships v3 N3: open leaks (repair points on the hull side) next to the HP
	local leaks = ship:GetAttribute("Leaks") or 0
	hud.hp:Set(hp / max, UI.Format(hp) .. " / " .. UI.Format(max) .. (leaks > 0 and ("  LEAKS " .. leaks) or ""))
	-- v0.25.155: special weapons / kegs / lamps
	local specials = ship:GetAttribute("Specials") or 0
	hud.specialH.Visible = specials > 0
	if specials > 0 then
		local left = (ship:GetAttribute("SpecialEnd") or 0) - workspace:GetServerTimeNow()
		hud.specialB.Text = left > 0 and string.format("R: %.1fs", left) or "R: HARPOON"
	end
	local kegs = ship:GetAttribute("Kegs")
	hud.kegH.Visible = kegs ~= nil
	if kegs then
		hud.kegB.Text = "X: KEG " .. kegs
	end
	hud.lightB.Text = "LAMPS " .. string.upper(ship:GetAttribute("Lights") or "auto")
	hud.hp:SetColor(hp / max < 0.3 and T.Red or T.Green)
	-- Ships v3 N2: SAILS / HELM / GUNS chips (a part this ship lacks reads "-")
	local function partColor(r)
		return r >= 0.999 and T.Green or (r > 0.5 and T.Text or (r > 0 and T.Gold or T.Red))
	end
	local rig, helmK = ship:GetAttribute("Rig") or -1, ship:GetAttribute("Helm") or -1
	local guns, gunsDown = ship:GetAttribute("Guns") or 0, ship:GetAttribute("GunsDown") or 0
	local ch = hud.partChips
	ch.Rig.Text = rig < 0 and "SAILS -" or (rig <= 0 and "MAST DOWN" or string.format("SAILS %d%%", math.floor(rig * 100 + 0.5)))
	ch.Rig.TextColor3 = rig < 0 and T.TextSoft or partColor(rig)
	ch.Helm.Text = helmK < 0 and "HELM -" or (helmK <= 0 and "HELM OUT" or string.format("HELM %d%%", math.floor(helmK * 100 + 0.5)))
	ch.Helm.TextColor3 = helmK < 0 and T.TextSoft or partColor(helmK)
	ch.Guns.Text = guns <= 0 and "GUNS -" or string.format("GUNS %d/%d", guns - gunsDown, guns)
	ch.Guns.TextColor3 = guns <= 0 and T.TextSoft or partColor((guns - gunsDown) / guns)
	local z = zoneInfo[ship:GetAttribute("Zone") or "Lane"] or zoneInfo.Lane
	hud.zoneText.Text = z.text
	hud.zone.BackgroundColor3 = z.color
	-- Mastery v2 M5: wind % = zone strength x how well the sails draw at this angle; the arrow turns with the bow
	local sailK = ship:GetAttribute("SailK") or 1
	local wind = math.floor((ship:GetAttribute("Wind") or 1) * sailK * 100 + 0.5)
	hud.speedT.Text = tostring(ship:GetAttribute("Speed") or 0)
	hud.windT.Text = wind .. "%"
	hud.windT.TextColor3 = sailK >= 1.02 and T.Green or (sailK < 0.8 and T.Red or T.Text)
	local pv = ship:GetPivot()
	local bow = Vector3.new(pv.LookVector.X, 0, pv.LookVector.Z)
	if bow.Magnitude > 0.01 then
		bow = bow.Unit
		local w = WindM.Dir(pv.Position.X, pv.Position.Z, workspace:GetServerTimeNow())
		local right = Vector3.new(-bow.Z, 0, bow.X)
		hud.windArrow.Rotation = math.deg(math.atan2(w:Dot(right), w:Dot(bow)))
	end
	-- sea currents: Navigator Lv 10 (Wind Reader) reads them on the zone chip
	local ck = ship:GetAttribute("CurrentK") or 0
	if ck > 0.15 and masteryLv("Navigator") >= 10 then
		local along = ship:GetAttribute("Current") or 0
		local pct = math.floor(math.abs(along) * Currents.Boost * 100 + 0.5)
		hud.zoneText.Text = along >= 0 and ("🌊 RIDING A CURRENT  •  +" .. pct .. "% speed") or ("🌊 AGAINST A CURRENT  •  -" .. pct .. "% speed")
		hud.zone.BackgroundColor3 = along >= 0 and T.Green or T.OceanDark
	end
	-- Mastery v2 M6: weather wins the chip: whirlpool > storm > Storm Sense warning (Navigator Lv 30) > current
	local wk, sk = ship:GetAttribute("Whirl") or 0, ship:GetAttribute("Storm") or 0
	if wk > 0 then
		hud.zoneText.Text = "🌀 WHIRLPOOL!  •  sail out of it"
		hud.zone.BackgroundColor3 = T.Red
	elseif sk > 0.05 then
		hud.zoneText.Text = "⛈ STORM!  •  hull taking damage"
		hud.zone.BackgroundColor3 = T.Purple
	elseif masteryLv("Navigator") >= 30 then
		local p = ship:GetPivot().Position
		local best, bestD = nil, WEATHER_WARN
		for _, e in ipairs(WeatherCtl.List()) do
			local d = WeatherM.Flat(p.X, p.Z, e.x, e.z) - e.r
			if d < bestD then
				best, bestD = e, d
			end
		end
		if best then
			local dir = WeatherM.Compass(best.x - p.X, best.z - p.Z)
			hud.zoneText.Text = (best.kind == "S" and "⛈ STORM " or "🌀 WHIRLPOOL ") .. math.max(0, math.floor(bestD)) .. "m " .. dir .. "  •  steer clear"
			hud.zone.BackgroundColor3 = T.Orange
		end
	end
	hud.sailT.Text = sailLevel < 0 and "BACK" or (sailLevel == 0 and "OFF" or sailText())
	hud.gunT.Text = (ship:GetAttribute("Manned") or 0) .. "/" .. (ship:GetAttribute("Cannons") or 0)
	-- 0.1.115 (owner: keep the same buttons on every ship so players learn one layout): a ship without sails (the
	-- starter rowboat) reads ROW - / OARS / ROW + (the same buttons set the rowing pace), one without guns greys FIRE
	local hasSails = ship:GetAttribute("HasSails") ~= false
	local hasGuns = (ship:GetAttribute("Cannons") or 0) > 0
	hud.sailDownB.Text = hasSails and "SAIL -" or "ROW -"
	hud.sailUpB.Text = hasSails and "SAIL +" or "ROW +"
	hud.sailLabel.Text = hasSails and "SAILS" or "OARS"
	if hasGuns ~= hud.hadGuns then
		hud.hadGuns = hasGuns
		UI.SetButtonColor(hud.fireB, hasGuns and T.Red or T.Grey)
		hud.fireB.Text = hasGuns and "F: FIRE" or "NO GUNS"
	end
	local now = workspace:GetServerTimeNow()
	local left = (ship:GetAttribute("ReloadEnd") or 0) - now
	local zone = ship:GetAttribute("ReloadZone") or ""
	local dur = ship:GetAttribute("ReloadDur") or 0
	local zs = hud.zones
	if not hasGuns then
		hud.reload:Set(0, "NO CANNONS ON THIS SHIP")
	elseif left > 0 then
		local frac = dur > 0 and math.clamp((now - (ship:GetAttribute("ReloadStart") or now)) / dur, 0, 1) or math.clamp(1 - left / GameConfig.Ship.ReloadTime, 0, 1)
		hud.reload:Set(frac, string.format("RELOADING %.1fs", left) .. (zone ~= "" and "  •  F IN THE GREEN" or ""))
	else
		hud.reload:Set(1, "READY  •  F / click water")
	end
	local ga, gb, ya, yb = string.match(zone, "^([%d%.]+),([%d%.]+),([%d%.]+),([%d%.]+)$")
	local showZone = left > 0 and ga ~= nil
	zs.g.Visible, zs.y1.Visible, zs.y2.Visible = showZone, showZone, showZone
	if showZone then
		ga, gb, ya, yb = tonumber(ga), tonumber(gb), tonumber(ya), tonumber(yb)
		zs.g.Position, zs.g.Size = UDim2.fromScale(ga, 0), UDim2.fromScale(gb - ga, 1)
		zs.y1.Position, zs.y1.Size = UDim2.fromScale(ya, 0), UDim2.fromScale(ga - ya, 1)
		zs.y2.Position, zs.y2.Size = UDim2.fromScale(gb, 0), UDim2.fromScale(yb - gb, 1)
	end
	-- Gunner tools
	local glv = gunnerLv()
	local shotOn, broadOn = glv >= Gunner.Shots.Chain.lv, glv >= Gunner.Broadside.lv
	hud.row3.Visible = shotOn or broadOn
	hud.shotH.Visible = shotOn
	hud.broadH.Visible = broadOn
	if shotOn then
		local def = Gunner.Shots[ship:GetAttribute("Shot") or "Round"] or Gunner.Shots.Round
		hud.shotB.Text = "Z: " .. string.upper(def.name)
	end
	-- Shipwright tool (Lv 30)
	local repairOn = EMERGENCY ~= nil and masteryLv("Shipwright") >= EMERGENCY.lv
	local turnOn = HARDTURN ~= nil and masteryLv("Navigator") >= HARDTURN.lv -- M6 (Navigator Lv 50)
	hud.row4.Visible = repairOn or turnOn
	hud.repairH.Visible = repairOn
	hud.turnH.Visible = turnOn
	if repairOn then
		local wait = (State.cooldowns[EMERGENCY.id] or 0) - os.clock()
		hud.repairB.Text = wait > 0 and string.format("REPAIR %ds", math.ceil(wait)) or "REPAIR"
	end
	if turnOn then
		local wait = (State.cooldowns[HARDTURN.id] or 0) - os.clock()
		hud.turnB.Text = wait > 0 and string.format("HARD TURN %ds", math.ceil(wait)) or "HARD TURN"
	end
	if broadOn then
		local wait = (player:GetAttribute("BroadsideReady") or 0) - now
		hud.broadB.Text = wait > 0 and string.format("C: BROADSIDE %ds", math.ceil(wait)) or "C: BROADSIDE"
	end
	-- Ships v3 N7: crew combos
	local avail = player:GetAttribute("CrewCombos")
	local set = {}
	for id in string.gmatch(avail or "", "[^,]+") do
		set[id] = true
	end
	hud.row5.Visible = avail ~= nil
	local sNow = workspace:GetServerTimeNow()
	for id, e in pairs(hud.comboB) do
		e.h.Visible = set[id] == true
		local wait = (player:GetAttribute("ComboReady_" .. id) or 0) - sNow
		local name = string.upper(Recruits.Combos[id].name)
		e.b.Text = wait > 0 and string.format("%s %ds", name, math.ceil(wait)) or name
	end
end

-- ===== Ships v3 N7: mutiny bar (top middle) - the countdown, mutineers left and the QUELL button =====
local mutBar
local function updateMutiny()
	local phase = player:GetAttribute("Mutiny")
	if not phase then
		if mutBar then
			mutBar.f.Visible = false
		end
		return
	end
	if not mutBar then
		local f = New("Frame", { Name = "MutinyBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 74), Size = UDim2.fromOffset(500, 64), BackgroundColor3 = Color3.fromRGB(58, 16, 22), Parent = UI.Root })
		UI.Corner(f, 12)
		New("UIStroke", { Color = Color3.fromRGB(255, 110, 100), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
		local t = UI.Text(f, "", 15, Color3.fromRGB(255, 228, 220), "Display", { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -160, 1, 0), TextXAlignment = Enum.TextXAlignment.Left })
		local _, h = UI.Button(f, "QUELL", T.Gold, UDim2.fromOffset(130, 44), function()
			local res = Net.Request("MutinyQuell")
			if res.msg then
				UI.Toast(res.msg, res.ok and "good" or "bad")
			end
		end)
		h.AnchorPoint = Vector2.new(1, 0.5)
		h.Position = UDim2.new(1, -10, 0.5, 0)
		mutBar = { f = f, t = t, h = h }
		UI.Pop(f, 0.6)
	end
	mutBar.f.Visible = true
	local left = math.max(0, math.ceil((player:GetAttribute("MutinyEnds") or 0) - workspace:GetServerTimeNow()))
	local clock = string.format("%d:%02d", math.floor(left / 60), left % 60)
	local n = player:GetAttribute("MutinyLeft") or 0
	local quell = player:GetAttribute("MutinyQuell")
	if phase == "warn" then
		mutBar.t.Text = "MUTINY! " .. n .. " sailor" .. (n == 1 and "" or "s") .. " about to rise up  " .. clock
			.. ((quell and quell > 0) and ("\nQuell chance " .. quell .. "%") or "\nQuell needs Willpower 60 or Conqueror")
		mutBar.h.Visible = quell ~= nil and quell > 0
	else
		mutBar.t.Text = "MUTINY! Subdue them: " .. n .. " left  " .. clock .. "\nFall or leave the ship = they take half the chest"
		mutBar.h.Visible = false
	end
end

-- a crew combo button
function Sailing.Combo(id)
	local res = Net.Request("CrewCombo", { id = id })
	if res.msg and not res.throttled then
		UI.Toast(res.msg, res.ok and "good" or "bad")
	end
end

-- ===== cannon fire =====
local function waterPoint(screenPos)
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	if math.abs(ray.Direction.Y) < 1e-3 then
		return nil
	end
	local t = (GameConfig.SeaLevel - ray.Origin.Y) / ray.Direction.Y
	if t < 0 then
		return nil
	end
	return ray.Origin + ray.Direction * t
end

local function fire(target)
	task.spawn(function()
		local res = Net.Request("FireCannons", { target = target })
		if res.msg and not res.throttled then
			UI.Toast(res.msg, res.ok and "info" or "bad") -- ok + msg = e.g. "Out of Gunpowder: fired Round Shot"
		end
	end)
end

-- Mastery v2 M3: F / FIRE while the reload bar shows its green zone = the one ACTIVE RELOAD try
local function tryReload(ship)
	local now = workspace:GetServerTimeNow()
	if (ship:GetAttribute("ReloadZone") or "") == "" or (ship:GetAttribute("ReloadEnd") or 0) <= now then
		return false
	end
	task.spawn(function()
		local res = Net.Request("ActiveReload", { t = now })
		local q = res.ok and res.data and res.data.q
		if q == 3 then
			UI.Toast("PERFECT RELOAD!", "good")
			if hud then
				UI.Pop(hud.reload.back, 1.15)
			end
		elseif q == 2 then
			UI.Toast("Good reload: half the wait", "info")
		elseif q == 1 then
			UI.Toast("Missed the reload window", "info")
		end
	end)
	return true
end

function Sailing.Fire()
	local ship = myShip()
	if ship and seated(ship) and tryReload(ship) then
		return
	end
	Sailing.FireAtNearest()
end

-- Z: the next unlocked shot (Round -> Chain -> Bomb)
function Sailing.NextShot()
	local ship = myShip()
	if not ship or not seated(ship) then
		return
	end
	if gunnerLv() < Gunner.Shots.Chain.lv then
		UI.Toast("Chain & Bomb Shot unlock at Gunner Mastery Lv." .. Gunner.Shots.Chain.lv, "info")
		return
	end
	local order = Gunner.ShotOrder
	local i = table.find(order, ship:GetAttribute("Shot") or "Round") or 1
	local nextId = order[i % #order + 1]
	task.spawn(function()
		local res = Net.Request("SetShot", { shot = nextId })
		if res.msg and not res.throttled then
			UI.Toast(res.msg, res.ok and "info" or "bad")
		end
	end)
end

-- what = "FireCannons" (F) or "FireSpecial" (R: harpoon guns / fire pots, v0.25.155) or "Broadside" (C, Gunner Lv 50)
function Sailing.FireAtNearest(what)
	local ship = myShip()
	if not ship or not ship.PrimaryPart then
		return
	end
	if not seated(ship) then
		UI.Toast("Take the helm to fire the cannons", "info")
		return
	end
	local fire = function(target)
		task.spawn(function()
			local res = Net.Request(what or "FireCannons", { target = target })
			if res.msg and not res.throttled then
				UI.Toast(res.msg, res.ok and "good" or "bad")
			end
		end)
	end
	local best, bestD = nil, 280
	local pos = ship.PrimaryPart.Position
	for _, s in ipairs(workspace.Ships:GetChildren()) do
		if s ~= ship and s.PrimaryPart then
			local d = (s.PrimaryPart.Position - pos).Magnitude
			if d < bestD then
				best, bestD = s.PrimaryPart.Position + s.PrimaryPart.AssemblyLinearVelocity * (d / GameConfig.Ship.CannonballSpeed), d
			end
		end
	end
	local mobs = workspace:FindFirstChild("Monsters")
	if mobs then
		for _, m in ipairs(mobs:GetChildren()) do
			if m.PrimaryPart and (m:GetAttribute("MonsterId") == "Leviathan" or m:GetAttribute("SeaBeast")) and not m:GetAttribute("Dead") then
				local d = (m.PrimaryPart.Position - pos).Magnitude
				if d < bestD then
					best, bestD = m.PrimaryPart.Position, d
				end
			end
		end
	end
	if best then
		fire(Vector3.new(best.X, 0, best.Z))
	elseif aimMarker and aimMarker.Transparency < 1 then
		fire(aimMarker.Position)
	end
end

function Sailing.DropKeg()
	task.spawn(function()
		local res = Net.Request("DropKeg")
		if not res.ok and res.msg and not res.throttled then
			UI.Toast(res.msg, "bad")
		end
	end)
end

-- ===== cannon aim preview (v0.25.53, owner reference: broadside lines out of the ship's side, a bow gun's line
-- straight ahead, both dropping like the real ball) =====
-- The same cannons the server would fire (Ship volley: facing within ~75 deg of the target, best aligned first,
-- as many as are manned). One gun = one arc; more = the two outermost guns' arcs, parallel (the server fires a
-- player's broadside in parallel lanes). Arc = the ball's flight: sin curve, height clamp(dist * 0.12, 6, 40).
local aimFolder = Instance.new("Folder")
aimFolder.Name = "CannonAim"
local aimPool = {}
local AIM_STEPS = 18
local function aimSeg(i)
	local p = aimPool[i]
	if not p then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Transparency = 0.3
		aimPool[i] = p
	end
	p.Parent = aimFolder
	return p
end
local function cannonsOf(ship)
	local list = {}
	for _, child in ipairs(ship:GetChildren()) do
		local def = ShipParts[child.Name]
		if def and def.cannon and not def.cannon.special and child.PrimaryPart then
			local barrel = child:FindFirstChild("Barrel", true)
			local muzzle = barrel and barrel:FindFirstChild("Muzzle")
			local arcs = child:GetAttribute("Arcs")
			table.insert(list, {
				pos = muzzle and muzzle.WorldPosition or child.PrimaryPart.Position,
				face = child.PrimaryPart.CFrame.LookVector,
				range = child:GetAttribute("Range") or def.cannon.range,
				fire = arcs and ShipHull.ArcParse(arcs) or nil, -- v0.25.153: v2 guns bear only inside their arcs
				faceB = child:GetAttribute("Face"),
				lob = def.cannon.lob,
			})
		end
	end
	return list
end
-- v0.25.155 (#31): with a crow's nest the aim shows the range: distance to the pointer / the gun's reach
-- v0.25.156: a screen label over the landing mark (the first try, a BillboardGui on the mark, "never drew in Play":
-- 0.1.162 found the Studio MCP screen_capture leaves out AlwaysOnTop billboards; the screen label works and stays)
local rangeGui, rangeLabel
local tagged = false
local function rangeTag(mark, target, c)
	if not rangeGui then
		rangeGui = New("ScreenGui", { Name = "GVRangeTag", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 5 })
		rangeLabel = UI.Text(rangeGui, "", 18, T.Gold, "Display", { AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(170, 28), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
		rangeLabel.TextStrokeTransparency = 0.1
		rangeLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
	end
	local sp, onScreen = workspace.CurrentCamera:WorldToViewportPoint(mark.Position + Vector3.new(0, 4, 0))
	if not onScreen then
		return
	end
	local dist = Vector3.new(target.X - c.pos.X, 0, target.Z - c.pos.Z).Magnitude
	rangeLabel.Text = math.floor(dist) .. " / " .. math.floor(c.range)
	rangeLabel.TextColor3 = dist <= c.range and Color3.fromRGB(255, 225, 120) or Color3.fromRGB(255, 110, 90)
	rangeLabel.Position = UDim2.fromOffset(sp.X, sp.Y)
	rangeGui.Parent = player:FindFirstChildOfClass("PlayerGui")
	tagged = true
end
local function drawAim(ship, target)
	local used = 0
	tagged = false
	if ship and target then
		local chosen = {}
		local look = ship.PrimaryPart and ship.PrimaryPart.CFrame.LookVector or Vector3.new(0, 0, -1)
		local fwd = Vector3.new(look.X, 0, look.Z)
		fwd = fwd.Magnitude > 0.01 and fwd.Unit or Vector3.new(0, 0, -1)
		local right = Vector3.new(-fwd.Z, 0, fwd.X)
		for _, c in ipairs(cannonsOf(ship)) do
			local to = Vector3.new(target.X - c.pos.X, 0, target.Z - c.pos.Z)
			local face = Vector3.new(c.face.X, 0, c.face.Z)
			if to.Magnitude > 1 and c.fire then
				local b = math.deg(math.atan2(to:Dot(right), to:Dot(fwd)))
				if ShipHull.InArc(c.fire, b) then
					c.dot = 1 - math.abs(ShipHull.Wrap180(b - (c.faceB or b))) / 180
					table.insert(chosen, c)
				end
			elseif to.Magnitude > 1 and face.Magnitude > 0.01 then
				c.dot = face.Unit:Dot(to.Unit)
				if c.dot > 0.25 then
					table.insert(chosen, c)
				end
			end
		end
		table.sort(chosen, function(a, b)
			return a.dot > b.dot
		end)
		local n = math.min(#chosen, ship:GetAttribute("Manned") or #chosen)
		if n > 0 then
			local center = Vector3.zero
			for i = 1, n do
				center += chosen[i].pos / n
			end
			local lanes = { chosen[1] }
			if n > 1 then
				-- the outermost guns across the firing direction
				local dir = Vector3.new(target.X - center.X, 0, target.Z - center.Z).Unit
				local side = Vector3.new(-dir.Z, 0, dir.X)
				local lo, hi = chosen[1], chosen[1]
				for i = 1, n do
					local d = side:Dot(chosen[i].pos - center)
					if d < side:Dot(lo.pos - center) then
						lo = chosen[i]
					end
					if d > side:Dot(hi.pos - center) then
						hi = chosen[i]
					end
				end
				lanes = lo == hi and { lo } or { lo, hi }
			end
			local ready = (ship:GetAttribute("ReloadEnd") or 0) <= workspace:GetServerTimeNow()
			local color = ready and Color3.fromRGB(255, 225, 120) or Color3.fromRGB(160, 170, 190)
			for _, c in ipairs(lanes) do
				local land = target + (n > 1 and Vector3.new(c.pos.X - center.X, 0, c.pos.Z - center.Z) or Vector3.zero)
				local flatTo = Vector3.new(land.X - c.pos.X, 0, land.Z - c.pos.Z)
				if flatTo.Magnitude > c.range then
					land = c.pos + flatTo.Unit * c.range
				end
				land = Vector3.new(land.X, GameConfig.SeaLevel + 0.4, land.Z)
				local h = c.lob and math.clamp((land - c.pos).Magnitude * 0.45, 30, 140) or math.clamp((land - c.pos).Magnitude * 0.12, 6, 40)
				local prev = c.pos
				for k = 1, AIM_STEPS do
					local t = k / AIM_STEPS
					local pt = c.pos:Lerp(land, t) + Vector3.new(0, math.sin(t * math.pi) * h, 0)
					used += 1
					local seg = aimSeg(used)
					seg.Color = color
					seg.Size = Vector3.new(0.35, 0.35, (pt - prev).Magnitude)
					seg.CFrame = CFrame.lookAt((prev + pt) / 2, pt)
					prev = pt
				end
				-- where it lands: a flat square on the water
				used += 1
				local mark = aimSeg(used)
				mark.Color = color
				mark.Size = Vector3.new(6, 0.2, 6)
				mark.CFrame = CFrame.new(land)
				if c == lanes[1] and ship:GetAttribute("Spyglass") then
					rangeTag(mark, target, c)
				end
			end
		end
	end
	for i = used + 1, #aimPool do
		aimPool[i].Parent = nil
	end
	if rangeGui and not tagged then
		rangeGui.Parent = nil
	end
end

local function setCalmLook(on)
	Atmos.SetCalm(on) -- Atmos owns the light/atmosphere (day-night blend); it fades toward the Doldrums look
end

local function spinWindmills(dt)
	for _, m in ipairs(CollectionService:GetTagged("Spin")) do
		if m:IsA("Model") and m.PrimaryPart and m.Parent then
			m:PivotTo(m:GetPivot() * CFrame.Angles(0, 0, (m:GetAttribute("SpinSpeed") or 1) * dt))
		end
	end
end

-- v0.24.0 (owner): the jazz track belongs to the title menu / character creator only. In the world you hear the
-- place you are in: birds on an island by day, crickets at night, the sea's water lap (and the harbor at night) at sea.
-- 0.1.446 area music (ElevenLabs): each island group has its own day theme, the sea changes with storms and the
-- Doldrums (zone CalmBelt), dungeon rooms (workspace Model "Dungeon_<name>", 150 x 150 floor) have their own track
local ISLAND_MUSIC = {
	Daybreak = "MusicDawn",
	ConchBay = "MusicTownHarbor",
	Barracuda = "MusicTownHarbor",
	Epilogue = "MusicTownHarbor",
	Marmalade = "MusicTownOrchard",
	Honeyslope = "MusicTownOrchard",
	Mikan = "MusicTownOrchard",
	BastionRock = "MusicFort",
	Whetstone = "MusicFort",
	SmugglersHollow = "MusicHollow",
	ShackleReef = "MusicHollow",
	InkwellIsle = "MusicRuins", -- 0.1.450: the archive island gets the quiet ruins theme
}
local function inDungeon(pos)
	if not pos then
		return false
	end
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and string.sub(m.Name, 1, 8) == "Dungeon_" then
			local c = m:GetPivot().Position
			if math.abs(pos.X - c.X) < 80 and math.abs(pos.Z - c.Z) < 80 and math.abs(pos.Y - c.Y) < 60 then
				return true
			end
		end
	end
	return false
end
-- 0.1.450: a tavern (NPC Role "Tavern", WorldBuilder) plays the shanty band within TAVERN_R studs, day or night
local TAVERN_R = 34
local taverns, tavernsAt = {}, -99
local function nearTavern(pos)
	if not pos then
		return false
	end
	if os.clock() - tavernsAt > 10 then
		tavernsAt, taverns = os.clock(), {}
		for _, m in ipairs(CollectionService:GetTagged("NPC")) do
			if m:GetAttribute("Role") == "Tavern" and m:IsA("Model") then
				table.insert(taverns, m:GetPivot().Position)
			end
		end
	end
	for _, p in ipairs(taverns) do
		if (p - pos).Magnitude < TAVERN_R then
			return true
		end
	end
	return false
end
-- 0.1.450: boss phase 2 = the boss under half HP (State.bossBar, BossIntro) turns the fight into the comeback theme
local function bossRage()
	local b = State.bossBar
	if typeof(b) ~= "Instance" or not b.Parent then
		return false
	end
	local hp, mx = b:GetAttribute("HP") or 0, b:GetAttribute("MaxHP") or 0
	return mx > 0 and hp > 0 and hp / mx < 0.5
end
-- the area theme when its file is uploaded, else the old generic track (nothing goes quiet before the ids land)
local function areaTrack(key, old)
	return (Audio.Pick(key, old))
end

-- 0.1.462 (owner: "on an island you should not hear the sea; it gets louder near the water"): the sea bed is one flat
-- wide-stereo loop (Sounds.AmbienceSea, channel "seaBed") whose level follows the distance to open water: full at sea
-- and on the beach, easing to silent ~55 studs inland (height above the sea counts half). Sampled 4x a second: open
-- sea (outside the nearest island's radius) needs no rays; on land, rings of downward rays (8 per ring at 0 / 12 / 24
-- / 38 / 55 studs) look for the first point with no ground above the sea (a miss or a hit under y 1.5 = water).
local SEA_RINGS = { 0, 12, 24, 38, 55 }
local SEA_FAR = 62 -- "no water found" distance
local seaRay = RaycastParams.new()
seaRay.FilterType = Enum.RaycastFilterType.Include
local seaRayAt = -99
local function waterAt(x, z)
	local r = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -402, 0), seaRay)
	return r == nil or r.Position.Y < 1.5
end
local function shoreDistance(pos)
	local island, d = SeaZones.NearestIsland(pos)
	if not island or d > island.radius + 15 then
		return 0
	end
	if os.clock() - seaRayAt > 5 then -- the scenery folders can stream in / be rebuilt
		seaRayAt = os.clock()
		local list = {}
		for _, n in ipairs({ "World", "Handmade", "VoxelTerrainTest" }) do
			local f = workspace:FindFirstChild(n)
			if f then
				table.insert(list, f)
			end
		end
		seaRay.FilterDescendantsInstances = list
	end
	local prev = 0
	for _, r in ipairs(SEA_RINGS) do
		if r == 0 then
			if waterAt(pos.X, pos.Z) then
				return 0
			end
		else
			for k = 0, 7 do
				local a = k * math.pi / 4 + r * 0.05 -- each ring turned a little: no blind lanes
				if waterAt(pos.X + math.cos(a) * r, pos.Z + math.sin(a) * r) then
					return (prev + r) / 2
				end
			end
		end
		prev = r
	end
	return SEA_FAR
end
-- 0.1.468 (owner: the sea slammed in at game start): the bed starts from silence and eases (~3 s to settle) toward its
-- target, which is 0 while the menu owns the scene or you have no character (respawn), so every return fades in
local seaGain = 0
local function updateSeaBed(pos, dt)
	local target = 0
	if pos and not Audio.MenuOpen() then
		local dist = shoreDistance(pos) + math.max(0, pos.Y - 4) * 0.5
		local t = math.clamp((dist - 8) / (55 - 8), 0, 1)
		target = 1 - t * t * (3 - 2 * t) -- smoothstep: full at the shore, silent ~55 studs in
	end
	seaGain += (target - seaGain) * math.min(1, dt * 1.0)
	if math.abs(seaGain - target) < 0.01 then
		seaGain = target
	end
	Audio.LoopGain("seaBed", "AmbienceSea", math.max(seaGain, 0), 0.3)
end

local function updateAudio(zone, onIsland, pos)
	local night = Atmos.IsNight()
	-- scene music (v0.25.8): boss fight > any fight (VFX marks State.lastCombat / lastBoss) > sea > island
	local now = os.clock()
	local track
	local myChar = Players.LocalPlayer.Character
	local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
	-- selene: allow(if_same_then_else) -- MusicFeast sits at two priorities: over the boss track (boss kill), under fights (level up)
	if now < (State.bossIntroUntil or 0) then
		-- v0.25.113: quiet while a boss intro plays (Controllers/BossIntro), the roar comes first; 0.1.452: the boss cine
		-- (BossIntro sets bossIntroMarch, Origin cutscenes do not) builds up under the approach march
		track = now < (State.bossIntroMarch or 0) and Audio.Has("MusicBossIntro") and "MusicBossIntro" or nil
	elseif myChar and ((myHum and myHum.Health <= 0) or myChar:GetAttribute("Downed")) and Audio.Has("MusicSad") then
		track = "MusicSad" -- 0.1.452: knocked down / defeated = the sad piano
	elseif now < (State.feastWin or 0) and not State.bossBar and Audio.Has("MusicFeast") then
		track = "MusicFeast" -- 0.1.452: a boss just fell: the party beats the lingering fight music
	elseif now - (State.lastBoss or -99) < 12 then
		track = bossRage() and areaTrack("MusicBossRage", "MusicBoss") or "MusicBoss"
	-- a dungeon keeps its own theme through its fights
	elseif inDungeon(pos) then
		track = areaTrack("MusicDungeon", "MusicBattle")
	elseif now - (State.lastCombat or -99) < 8 then
		-- 0.1.450: an awakened form (Gear 3 timer on the player) fights to the festival drums
		local awake = (Players.LocalPlayer:GetAttribute("Gear3Until") or 0) > workspace:GetServerTimeNow()
		track = awake and areaTrack("MusicAwaken", "MusicBattle") or "MusicBattle"
	elseif now < (State.feastUntil or 0) and Audio.Has("MusicFeast") then
		track = "MusicFeast" -- 0.1.452: the party after a boss kill (BossIntro) or your level up (VFX LevelUp)
	elseif not onIsland then
		if Atmos.StormLevel() > 0.45 then
			track = areaTrack("MusicStorm", "MusicSea")
		elseif zone == "CalmBelt" then
			track = areaTrack("MusicDoldrums", "MusicSea")
		else
			track = "MusicSea"
		end
	elseif nearTavern(pos) then
		track = areaTrack("MusicTavern", night and "MusicNight" or "MusicIsland")
	elseif night then
		track = "MusicNight"
	else
		local isle = pos and select(2, SeaZones.OnIslandLand(pos))
		local key = isle and ISLAND_MUSIC[isle.id]
		track = key and areaTrack(key, "MusicIsland") or "MusicIsland"
	end
	Audio.Loop("music", track, 2.5)
	-- 0.1.65: two beds layered (the place + what surrounds it): island = birds or crickets over a soft surf,
	-- sea = the water lap over the wind
	-- 0.1.462: the sea itself is the "seaBed" channel (updateSeaBed, by distance to the water), not these two
	if onIsland and zone ~= "CalmBelt" then
		Audio.Loop("ambience", night and "AmbienceNight" or "AmbienceIsland", 3)
		Audio.Loop("ambience2", nil, 3)
	else
		Audio.Loop("ambience", nil, 3)
		Audio.Loop("ambience2", "AmbienceWind", 3, zone == "CalmBelt" and 0.3 or 1)
	end
end

local pendingZone, pendingSince = nil, 0
local creak -- hull creak loop (Sound) while aboard your ship

-- v0.25.155 (#33 #34): every ship's lamps (Lights attribute: auto = lit at night) and gun-port lids (PortsOpen after a
-- shot, PortShut = the side that heels toward the water), drawn locally for all ships
local shipParts = setmetatable({}, { __mode = "k" }) -- ship model -> { lamps, lids }
local function partsOf(ship)
	local e = shipParts[ship]
	if not e then
		e = { lamps = {}, lids = {} }
		for _, d in ipairs(ship:GetDescendants()) do
			if d:IsA("Light") and d.Name == "ShipLamp" then
				table.insert(e.lamps, d)
			elseif d:IsA("BasePart") and (d.Name == "PortShut" or d.Name == "PortOpen") then
				table.insert(e.lids, d)
			end
		end
		shipParts[ship] = e
	end
	return e
end
local function updateShipLooks()
	local ships = workspace:FindFirstChild("Ships")
	if not ships then
		return
	end
	local night = Atmos.IsNight()
	for _, ship in ipairs(ships:GetChildren()) do
		local e = partsOf(ship)
		local mode = ship:GetAttribute("Lights") or "auto"
		local lit = mode == "on" or (mode == "auto" and night)
		for _, l in ipairs(e.lamps) do
			l.Enabled = lit
			local glass = l.Parent
			if glass and glass:IsA("BasePart") then
				glass.Material = lit and Enum.Material.Neon or Enum.Material.Glass
			end
		end
		local open = ship:GetAttribute("PortsOpen") == true
		local shut = ship:GetAttribute("PortShut") or 0
		for _, lid in ipairs(e.lids) do
			local isOpen = open and lid:GetAttribute("PortSide") ~= shut
			lid.Transparency = ((lid.Name == "PortOpen") == isOpen) and 0 or 1
		end
	end
end

-- 0.1.47 (owner): getting up from the helm leaves you standing on the deck beside it, moving with the ship
-- (the seat's jump-off flung you overboard on a ship under sail)
local function watchHelmExit(char)
	local hum = char:WaitForChild("Humanoid", 10)
	local lastSeat
	if not hum then
		return
	end
	hum.Seated:Connect(function(active, seatPart)
		if active then
			lastSeat = seatPart
			return
		end
		local seat = lastSeat
		lastSeat = nil
		if not seat or seat.Name ~= "HelmSeat" or not seat.Parent then
			return
		end
		task.defer(function()
			local r = char:FindFirstChild("HumanoidRootPart")
			if not r or hum.SeatPart then
				return
			end
			-- beside the seat (on it, the seat would take you back at once). 0.1.49: only a real deck spot counts: level
			-- floor at the seat's own foot height (a rail / bulwark top is higher, a stair lower), room for a body
			-- above it, nearest the ship's middle first (never out over the side)
			local ship = seat:FindFirstAncestor("Ship_" .. player.UserId) or seat:FindFirstAncestorWhichIsA("Model")
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Include
			rp.FilterDescendantsInstances = { ship }
			local op = OverlapParams.new()
			op.FilterType = Enum.RaycastFilterType.Include
			op.FilterDescendantsInstances = { ship }
			local footY = seat.Position.Y - seat.Size.Y / 2
			local mid = ship.PrimaryPart and ship.PrimaryPart.Position or seat.Position
			local cands = {}
			for _, d in ipairs({ 3.5, 5 }) do
				for k = 0, 7 do
					local a = k * math.pi / 4
					table.insert(cands, (seat.CFrame * CFrame.new(math.cos(a) * d, 0, math.sin(a) * d)).Position)
				end
			end
			table.sort(cands, function(a, b)
				return Vector2.new(a.X - mid.X, a.Z - mid.Z).Magnitude < Vector2.new(b.X - mid.X, b.Z - mid.Z).Magnitude
			end)
			local spot = seat.CFrame * CFrame.new(0, 2.6, 0)
			for _, at in ipairs(cands) do
				local hit = workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -9, 0), rp)
				if hit and hit.Instance ~= seat and hit.Normal.Y > 0.8 and hit.Position.Y > footY - 2.5 and hit.Position.Y < footY + 1.2 then
					local body = CFrame.new(hit.Position + Vector3.new(0, 2.7, 0))
					local inBox = workspace:GetPartBoundsInBox(body, Vector3.new(1.6, 4.6, 1.6), op)
					local blocked = false
					for _, p in ipairs(inBox) do
						if p ~= hit.Instance and p.CanCollide and p ~= seat then
							blocked = true
							break
						end
					end
					if not blocked then
						spot = CFrame.new(hit.Position + Vector3.new(0, 3, 0)) * seat.CFrame.Rotation
						break
					end
				end
			end
			r.CFrame = spot
			r.AssemblyLinearVelocity = seat.AssemblyLinearVelocity
		end)
	end)
end

function Sailing.Start()
	if player.Character then
		task.spawn(watchHelmExit, player.Character)
	end
	player.CharacterAdded:Connect(watchHelmExit)
	buildHud()
	buildTestHud()
	task.spawn(function()
		while true do
			task.wait(0.25)
			pcall(updateShipLooks)
		end
	end)
	aimMarker = Instance.new("Part")
	aimMarker.Name = "AimMarker"
	aimMarker.Anchored = true
	aimMarker.CanCollide = false
	aimMarker.CanQuery = false
	aimMarker.Shape = Enum.PartType.Cylinder
	aimMarker.Size = Vector3.new(0.3, GameConfig.Ship.SplashRadius * 2, GameConfig.Ship.SplashRadius * 2)
	aimMarker.Material = Enum.Material.Neon
	aimMarker.Color = Color3.fromRGB(255, 80, 60)
	aimMarker.Transparency = 1
	aimMarker.Parent = windFolder
	aimFolder.Parent = windFolder

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local ship = myShip()
		if not ship or not aboard(ship) then
			return
		end
		-- v0.25.53 (owner): cannons + docking keys belong to the helm only; on deck the click / E / F fight (Combat)
		if not seated(ship) then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			local p = waterPoint(Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset())
			if p then
				fire(p)
			end
		elseif input.KeyCode == Enum.KeyCode.F then
			Sailing.Fire()
		elseif input.KeyCode == Enum.KeyCode.Z then
			Sailing.NextShot()
		elseif input.KeyCode == Enum.KeyCode.C then
			if gunnerLv() >= Gunner.Broadside.lv then
				Sailing.FireAtNearest("Broadside")
			end
		elseif input.KeyCode == Enum.KeyCode.R then
			local p = not UI.IsMobile and waterPoint(UserInputService:GetMouseLocation())
			if p and (p - ship.PrimaryPart.Position).Magnitude < 300 then
				task.spawn(function()
					local res = Net.Request("FireSpecial", { target = p })
					if not res.ok and res.msg and not res.throttled then
						UI.Toast(res.msg, "bad")
					end
				end)
			else
				Sailing.FireAtNearest("FireSpecial")
			end
		elseif input.KeyCode == Enum.KeyCode.X then
			Sailing.DropKeg()
		elseif input.KeyCode == Enum.KeyCode.T then -- 0.1.432 (owner): T = interact everywhere (was E)
			local res = Net.Request("DockShip")
			if res.msg then
				UI.Toast(res.msg, res.ok and "good" or "bad")
			end
		end
	end)

	local sendAcc, fxAcc, audioAcc, seaAcc = 0, 0, 0, 0
	RunService.RenderStepped:Connect(function(dt)
		spinWindmills(dt)
		updateMutiny() -- N7
		local ship = myShip()
		if ship and seated(ship) then
			local seat = ship:FindFirstChild("HelmSeat", true)
			local th = seat.ThrottleFloat
			if th > 0.5 and lastThrottleInput <= 0.5 then
				sailLevel = math.min(3, sailLevel + 1)
			elseif th < -0.5 and lastThrottleInput >= -0.5 then
				sailLevel = math.max(-1, sailLevel - 1)
			end
			lastThrottleInput = th
			-- 0.1.391 (owner: every action has a sound): ropes run through the blocks when the sails go up / down
			if sailLevel ~= heardSail then
				Audio.Play3D("SailRope", ship.PrimaryPart, { pitch = sailLevel > heardSail and 1.05 or 0.9 })
				heardSail = sailLevel
			end
			sendAcc += dt
			if sendAcc > 0.1 then
				sendAcc = 0
				local throttle = sailLevel < 0 and -0.4 or sailLevel / 3
				Net.Get("ShipInput"):FireServer(throttle, seat.SteerFloat)
			end
			player.CameraMaxZoomDistance = 260
		else
			player.CameraMaxZoomDistance = 120
		end
		local onBoard = ship ~= nil and ship.PrimaryPart ~= nil and aboard(ship)
		local helm = onBoard and seated(ship)
		-- (v0.25.53, owner: the green firing-sector rings are gone; the trajectory lines show where the balls go)
		local aimAt
		if helm and not UI.IsMobile then
			local p = waterPoint(UserInputService:GetMouseLocation())
			if p and (p - ship.PrimaryPart.Position).Magnitude < 300 then
				aimAt = p
			end
		end
		aimMarker.Transparency = 1 -- (v0.25.53: replaced by the trajectory preview)
		drawAim(helm and ship or nil, aimAt)
		updateHud(ship)
		currentStreaks(onBoard and ship or nil, dt)
		-- v0.25.54 (owner: the sail-up beep sounded like an alert; wants wood creaking when sailing / turning): a hull
		-- creak loop on your ship, louder the faster it goes and the harder it turns, silent when still
		if onBoard then
			if not creak or creak.Parent ~= ship.PrimaryPart then
				if creak then
					creak:Destroy()
				end
				creak = Audio.Attach("ShipCreakLoop", ship.PrimaryPart, 90)
				if creak then
					creak.Volume = 0 -- fades in with the motion below
				end
			end
			if creak then
				local sp = (ship:GetAttribute("Speed") or 0) / math.max(1, ship:GetAttribute("MaxSpeed") or 1)
				local turn = math.abs(ship.PrimaryPart.AssemblyAngularVelocity.Y)
				local k = math.clamp(math.abs(sp) * 0.6 + turn * 1.6, 0, 1)
				creak.Volume += (0.55 * k - creak.Volume) * math.min(1, dt * 3)
				creak.PlaybackSpeed = 0.9 + 0.15 * k
			end
		elseif creak then
			creak:Destroy()
			creak = nil
		end
		-- wind: wisps along the wind direction, only where there is wind
		fxAcc += dt
		local cam = workspace.CurrentCamera
		local focus = cam.Focus.Position
		local zone, wind = SeaZones.Get(Vector3.new(focus.X, 0, focus.Z))
		-- v0.25.8 (owner: the Calm Belt edge flashed): a new zone must hold for 1.5 s before the look/banner switch,
		-- the camera wobbling over a boundary used to flip it every frame
		if zone ~= pendingZone then
			pendingZone, pendingSince = zone, os.clock()
		end
		if zone ~= lastZone and (lastZone == nil or os.clock() - pendingSince >= 1.5) then
			if lastZone ~= nil and onBoard and (zone == "CalmBelt" or zone == "Edge" or lastZone == "CalmBelt") then
				local z = zoneInfo[zone]
				UI.Banner(zone == "CalmBelt" and SN.Text("The Doldrums!") or (zone == "Edge" and "The wind is fading..." or "Wind is back!"), z and z.text, z and z.color)
			end
			setCalmLook(zone == "CalmBelt")
			lastZone = zone
		end
		if focus.Y < 120 and fxAcc > 0.22 then
			fxAcc = 0
			-- soft curved wind wisps (Atmos), a few at a time
			local count = math.floor(wind * 1.4 * (Settings.Knob("wind") or 1) + 0.5)
			-- W1: the wisps blow with the real wind (Shared/Modules/Wind), not toward a fixed wall
			Atmos.Wind(Vector3.new(focus.X, 0, focus.Z), WindM.Dir(focus.X, focus.Z, workspace:GetServerTimeNow()), 0.6 + wind, count)
		end
		seaAcc += dt
		if seaAcc > 0.25 then
			local rr = root()
			updateSeaBed(rr and rr.Position, seaAcc) -- 0.1.468: no character = fade out, back in after the respawn
			seaAcc = 0
		end
		audioAcc += dt
		if audioAcc > 1 then
			audioAcc = 0
			local r = root()
			local onIsland = r and SeaZones.OnIslandLand(r.Position) and r.Position.Y > 3
			updateAudio(zone, onIsland, r and r.Position)
		end
	end)
end

return Sailing
