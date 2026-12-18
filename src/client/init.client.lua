-- Client bootstrap: starts UI + controllers and handles server pushes
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Islands = require(ReplicatedStorage.Shared.Config.Islands)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local StoryNames = require(ReplicatedStorage.Shared.Config.StoryNames) -- 0.1.476 the sea's display name

local State = require(script.State)
local Settings = require(script.Controllers.Settings)
local Audio = require(script.Controllers.Audio)
local UI = require(script.UI.UIKit)
local Panels = require(script.UI.Panels)
local HUD = require(script.UI.HUD)
local Combat = require(script.Controllers.Combat)
local Sailing = require(script.Controllers.Sailing)
local Builder = require(script.Controllers.Builder)
local VFX = require(script.Controllers.VFX)
local Readability = require(script.Controllers.Readability)
local Swim = require(script.Controllers.Swim)
local PetsCtl = require(script.Controllers.Pets)
local Titles = require(script.Controllers.Titles)
local Ocean = require(script.Controllers.Ocean)
local VoxelSea = require(script.Controllers.VoxelSea)
local Atmos = require(script.Controllers.Atmos)
local GrassField = require(script.Controllers.GrassField)
local TreesCtl = require(script.Controllers.Trees) -- 0.1.470: tree chopping looks + log pickups
local CreatureAnim = require(script.Controllers.CreatureAnim)
local CharAnim = require(script.Controllers.CharAnim)
local CarryExecuteCtl = require(script.Controllers.CarryExecute) -- 0.1.436: hit-stun freeze, V carry, B execute
local Interact = require(script.Controllers.Interact)
local ChartsView = require(script.Controllers.ChartsView)
local ShipBars = require(script.Controllers.ShipBars)
local Underwater = require(script.Controllers.Underwater)
local SerpentBody = require(script.Controllers.SerpentBody)
local BeastBody = require(script.Controllers.BeastBody) -- Sea Beasts v2 (draws the Doldrums boss beasts)
local Quest = require(script.UI.Quest)
local Menu = require(script.UI.Menu)
local PixelUI = require(script.UI.PixelUI)
local Heritage = require(script.Controllers.Heritage)
local Flight = require(script.Controllers.Flight)
local Crosshair = require(script.Controllers.Crosshair)
local HitMarker = require(script.Controllers.HitMarker)
local HeritageAnim = require(script.Controllers.HeritageAnim)
local QuestPath = require(script.Controllers.QuestPath)
local Slingshot = require(script.Controllers.Slingshot)
local SlingChargeCtl = require(script.Controllers.SlingCharge)
local SlingBand = require(script.Controllers.SlingBand) -- 0.1.218: the band stretches to the drawing hand
local BounceRocketCtl = require(script.Controllers.BounceRocket)
local ShipBottle = require(script.Controllers.ShipBottle)
local HeldMap = require(script.Controllers.HeldMap)
local SeaMorale = require(script.Controllers.SeaMorale)
local TokiFX = require(script.Controllers.TokiFX)
local TokiControls = require(script.Controllers.TokiControls) -- 0.1.271: J / G switches, Ctrl Evasive
local TokiCoat = require(script.Controllers.TokiCoat) -- 0.1.271: Armament's glossy black coat
local TokiSense = require(script.Controllers.TokiSense) -- 0.1.271: Observation's auras through walls
local Sprint = require(script.Controllers.Sprint)
local Stamina = require(script.Controllers.Stamina)
local Guard = require(script.Controllers.Guard)
local HurtEdge = require(script.Controllers.HurtEdge)
local Parkour = require(script.Controllers.Parkour)
local WorldCull = require(script.Controllers.WorldCull)
local FruitFX = require(script.Controllers.FruitFX)
local Footsteps = require(script.Controllers.Footsteps)
local SwingTrails = require(script.Controllers.SwingTrails)
local Locomotion = require(script.Controllers.Locomotion)
local Lean = require(script.Controllers.Lean)
local BounceFXCtl = require(script.Controllers.BounceFX) -- 0.1.366: LimbRig (real-limb rubber shapes) + Gear looks
local ShiftLock = require(script.Controllers.ShiftLock)
local FruitAlert = require(script.Controllers.FruitAlert)
local NpcLife = require(script.Controllers.NpcLife)
local RecruitLife = require(script.Controllers.RecruitLife)
local IslandEnter = require(script.Controllers.IslandEnter)
local NpcZones = require(script.Controllers.NpcZones)
local Shields = require(script.Controllers.Shields)
local BossIntro = require(script.Controllers.BossIntro)
local BossBoardsCtl = require(script.Controllers.BossBoards) -- 0.1.349-remake: respawn boards of defeated bosses
local Cutscene = require(script.Controllers.Cutscene)
local PowerBoard = require(script.Controllers.PowerBoard)
local SailCloth = require(script.Controllers.SailCloth)
local ShipRepair = require(script.Controllers.ShipRepair) -- Ships v3 N3: repair points -> Timing Bar
local BountyHuntCtl = require(script.Controllers.BountyHunt) -- R4 bounty notice marker
local BoardGuideCtl = require(script.Controllers.BoardGuide) -- 0.1.435: pin + camera glance at the Bounty Board
local SeaEventsCtl = require(script.Controllers.SeaEvents) -- R4 sea events: beacon + tag
local WeatherCtl = require(script.Controllers.Weather) -- Mastery v2 M6: storms + whirlpools
local Rowing = require(script.Controllers.Rowing) -- R5: oars in the rower's hands
local Wake = require(script.Controllers.Wake) -- R5: foam wake behind every ship
local WaterFX = require(script.Controllers.WaterFX) -- 0.1.331: splashes + bubbles
local PhantomBlade = require(script.Controllers.PhantomBlade) -- 0.1.59: Phantom Edge floating blade drifts
local ChestAura = require(script.Controllers.ChestAura) -- 0.1.63: rarity aura rising out of unopened chests
local Backflow = require(script.Controllers.Backflow) -- 0.1.32: foam racing up Backflow Peak + mist pre-warm
local LegendCompass = require(script.Controllers.LegendCompass) -- 0.1.104 U1: Rowan's Old Compass points at hidden legends
local EchoConchCtl = require(script.Controllers.EchoConch) -- U5: the Echo Conch (whispers + remote shop, hides the chat)
local IslandEventsCtl = require(script.Controllers.IslandEvents) -- U5: raids on islands (light column + tag + banner)
local MobLifeCtl = require(script.Controllers.MobLife) -- U6: camp chatter bubbles, alarm whistle, Zzz
local NpcTalkCtl = require(script.Controllers.NpcTalk) -- U7: NPC offers, bar rumors, the Informant, treasure X
local CoastBatteriesCtl = require(script.Controllers.CoastBatteries) -- O8: fort guns turn, fire, dip their flags
local ShipLifeCtl = require(script.Controllers.ShipLife) -- R6 L5: shanties on ships + sailors' / guards' speech bubbles
local TownGatesCtl = require(script.Controllers.TownGates) -- R6 L5: town gates swing shut at night / for wanted players
local FiringRangeCtl = require(script.Controllers.FiringRange) -- 0.1.178: the Firing Drill (target shooting, Navy Branch 167)
local WelcomeCtl = require(script.Controllers.Welcome) -- O7: outsider welcome (ROB / RELEASE buttons, ransom card)
local RelicHuntCtl = require(script.Controllers.RelicHunt) -- 0.1.397: SPOTTED warning when Marines hunt a Relic Seeker
local TutorialHints = require(script.Controllers.TutorialHints) -- C3: the Tutorial key caps + Jump / Climb reports
local TrainingStage = require(script.Controllers.TrainingStage) -- 0.1.432: training props pop in (smoke, camera, shadow demo) + NPC tour
local QuestGuide = require(script.Controllers.QuestGuide) -- 0.1.371: flashing yellow frame on the control a quest step needs
local FacesCtl = require(script.Controllers.Faces) -- 0.1.248 F7: living voxel faces (blink, glance, hurt, drowning ...)
local SecretBossFX = require(script.Controllers.SecretBossFX) -- 0.1.417: the Peerless Hawk's flying cut + giant slash
local CuffsCtl = require(script.Controllers.Cuffs) -- F5b: Seastone Handcuffs on cuffed players / arrested monsters
local FinaleMentor = require(script.Controllers.FinaleMentor) -- G2 (0.1.478): your Origin mentor held on Epilogue's platform (client-local)
local RedTideCtl = require(script.Controllers.RedTide) -- U3: blood-red tint + red moon during the Red Tide
local CouncilCtl = require(script.Controllers.Council) -- 0.1.129: own council state + the Sovereign's unmasking eclipse

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local panelForRole = {
	Blacksmith = "Refine",
	Shop = "Shop",
	Tavern = "Tavern",
	Shipwright = "Shipwright",
	BossBoard = "BossBoard",
	JobMaster = "JobMaster",
	Guild = "Guild",
	Marine = "Marine",
	Trader = "Trader", -- R5 0.1.28 home-island Traders
	SwordMaster = "SwordMaster", -- 0.1.57 Whetstone dojo
	Trainer = "Trainer", -- 0.1.437 style trainers (Config/Styles)
	BladeShop = "BladeShop", -- 0.1.437 the Loguetown sword shop (Mystery Blade)
	Dungeon = "Dungeon",
	Stall = "Stall",
	StallSetup = "StallSetup",
	BlackMarket = "BlackMarket", -- O3 (0.1.147-remake): faction shops (Panels.FactionShop) + the Fence
	Commissary = "Commissary",
	Fence = "Fence",
}

local settingsLoaded = false
local lastLevel
-- v0.25.14 knockdown overlay: red vignette, DOWNED + bleed-out countdown, GIVE UP button
local downedGui
local R15_LIMBS = { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot" }
-- v0.25.25 (owner): downed = a real ragdoll. The server swapped the joints for ball sockets; this client owns the
-- body's physics, so it puts the humanoid in the Physics state and lets the limbs collide (else they sink).
local function setRagdoll(on)
	local char = game:GetService("Players").LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if on then
		hum:ChangeState(Enum.HumanoidStateType.Physics)
		task.spawn(function()
			while char.Parent and char:GetAttribute("Downed") and hum.Health > 0 do
				for _, n in ipairs(R15_LIMBS) do
					local p = char:FindFirstChild(n)
					if p and p:IsA("BasePart") then
						p.CanCollide = true
					end
				end
				local root = char:FindFirstChild("HumanoidRootPart")
				if root then
					root.CanCollide = false
				end
				if hum:GetState() ~= Enum.HumanoidStateType.Physics then
					hum:ChangeState(Enum.HumanoidStateType.Physics)
				end
				task.wait()
			end
		end)
	elseif hum.Health > 0 then
		local root = char:FindFirstChild("HumanoidRootPart")
		if root then
			root.CanCollide = true
		end
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

local function showDowned(d)
	if downedGui then
		downedGui:Destroy()
		downedGui = nil
	end
	setRagdoll(d.downed == true)
	if not d.downed then
		return
	end
	Audio.Play3D("Downed", game:GetService("Players").LocalPlayer.Character) -- 0.1.391: the body hits the ground
	local pg = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	downedGui = Instance.new("ScreenGui")
	downedGui.Name = "Downed"
	downedGui.IgnoreGuiInset = true
	downedGui.ResetOnSpawn = true
	downedGui.DisplayOrder = 30
	downedGui.Parent = pg
	local vig = Instance.new("Frame")
	vig.BackgroundColor3 = Color3.fromRGB(120, 0, 0)
	vig.BackgroundTransparency = 0.7
	vig.Size = UDim2.fromScale(1, 1)
	vig.Parent = downedGui
	local box = Instance.new("Frame")
	box.BackgroundTransparency = 1
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.Position = UDim2.fromScale(0.5, 0.2)
	box.Size = UDim2.fromOffset(520, 170)
	box.Parent = downedGui
	UI.List(box, nil, 8, Enum.HorizontalAlignment.Center)
	UI.Text(box, "DOWNED", 46, Color3.fromRGB(255, 90, 90), "Display", { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 54) })
	-- 0.1.464 (owner: "one press of T is enough, but a countdown so the player picks the moment"): the countdown bar
	-- (server attribute DownedLeft, paused while carried) + GET UP [T] (tap on phones, Y on a gamepad). Getting up
	-- yourself always works once the daze (lock) is over; the countdown running out = bled out (Knockdown.OnTimeout).
	box.Size = UDim2.fromOffset(520, 240)
	local KDCfg = require(ReplicatedStorage.Shared.Config.GameConfig).Knockdown
	local total = d.seconds or KDCfg.Seconds
	local barBack = Instance.new("Frame")
	barBack.BackgroundColor3 = Color3.fromRGB(20, 10, 10)
	barBack.BackgroundTransparency = 0.2
	barBack.BorderSizePixel = 0
	barBack.Size = UDim2.fromOffset(360, 14)
	barBack.Parent = box
	UI.Stroke(barBack, Color3.new(0, 0, 0), 2)
	local barFill = Instance.new("Frame")
	barFill.BackgroundColor3 = Color3.fromRGB(255, 90, 90)
	barFill.BorderSizePixel = 0
	barFill.Size = UDim2.fromScale(1, 1)
	barFill.Parent = barBack
	local sub = UI.Text(box, "", 17, Color3.new(1, 1, 1), "Semi", { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 44) })
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromOffset(460, 48)
	row.Parent = box
	local rl = Instance.new("UIListLayout")
	rl.FillDirection = Enum.FillDirection.Horizontal
	rl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rl.Padding = UDim.new(0, 12)
	rl.Parent = row
	local UIS = game:GetService("UserInputService")
	local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
	local keyCap = touch and "" or (UIS.GamepadEnabled and not UIS.KeyboardEnabled and " [Y]" or " [T]")
	local gui, t0 = downedGui, os.clock()
	local lock = d.lock or KDCfg.Lock
	local sent = false
	local note, noteUntil = nil, 0
	-- 0.1.467 (owner: "bring the random % back"): each press rolls the shown chance (server, Knockdown.Chance); a fail
	-- locks T for FailLock s (or for the rest of this knockdown with OneTry)
	local retryUntil, spent = 0, false
	local function failShake()
		local p0 = box.Position
		task.spawn(function()
			for i = 1, 8 do
				if not box.Parent then
					return
				end
				box.Position = p0 + UDim2.fromOffset((i % 2 == 0 and 1 or -1) * (9 - i), 0)
				task.wait(0.03)
			end
			box.Position = p0
		end)
	end
	local function getUp()
		if sent or spent or not gui.Parent or os.clock() - t0 < lock or os.clock() < retryUntil then
			return
		end
		sent = true
		local res = Net.Request("GetUp")
		sent = false
		if res and res.ok then
			return
		end
		local msg = res and res.msg
		noteUntil = os.clock() + 2.5
		if msg == "failed" or msg == "spent" or msg == "retry" then
			local data = res.data or {}
			if msg == "failed" then
				Audio.Play3D("Downed", game:GetService("Players").LocalPlayer.Character)
				failShake()
			end
			spent = msg == "spent" or data.oneTry == true
			retryUntil = os.clock() + (tonumber(data.lock) or KDCfg.FailLock)
			note = spent and "FAILED. No strength left: wait for an ally." or "FAILED. Catch your breath and try again."
		else
			note = msg == "carried" and "You can't get up on someone's shoulder." or msg == "executed" and "Too late: you are being finished!" or nil
		end
	end
	local upBtn = UI.Button(row, "GET UP" .. keyCap, UI.Theme.Green, UDim2.fromOffset(220, 44), getUp)
	UI.Button(row, "GIVE UP", UI.Theme.Red, UDim2.fromOffset(200, 44), function()
		Net.Request("GiveUp")
	end)
	local keyConn = UIS.InputBegan:Connect(function(input, gpe)
		if gpe and input.KeyCode ~= Enum.KeyCode.ButtonY then
			return
		end
		if input.KeyCode == Enum.KeyCode.T or input.KeyCode == Enum.KeyCode.ButtonY then
			getUp()
		end
	end)
	gui.Destroying:Connect(function()
		keyConn:Disconnect()
	end)
	local timeoutText = KDCfg.OnTimeout == "stand" and "You get up by yourself in " or "You bleed out in "
	task.spawn(function()
		while gui.Parent do
			local char = game:GetService("Players").LocalPlayer.Character
			local leftAttr = char and char:GetAttribute("DownedLeft")
			local left = typeof(leftAttr) == "number" and leftAttr or math.max(0, total - (os.clock() - t0))
			barFill.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
			local carried = char ~= nil and char:GetAttribute("CarriedBy") ~= nil
			local dazed = os.clock() - t0 < lock
			local chanceAttr = char and char:GetAttribute("GetUpChance")
			local pct = math.floor((typeof(chanceAttr) == "number" and chanceAttr or 0) * 100 + 0.5)
			if dazed then
				upBtn.Text = "DAZED..."
			elseif spent then
				upBtn.Text = "NO STRENGTH"
			elseif os.clock() < retryUntil then
				upBtn.Text = string.format("RETRY %ds", math.ceil(retryUntil - os.clock()))
			else
				upBtn.Text = string.format("GET UP%s %d%%", keyCap, pct)
			end
			if note and os.clock() < noteUntil then
				sub.Text = note
			elseif carried then
				sub.Text = "Carried: the countdown is paused. Press GET UP" .. keyCap .. " once you are put down."
			else
				sub.Text = string.format("Get-up chance %d%%, rising as you wait. %s%ds. An ally can REVIVE you.", pct, timeoutText, math.ceil(left))
			end
			vig.BackgroundTransparency = 0.62 + 0.1 * math.sin(os.clock() * 4)
			task.wait(0.1)
		end
	end)
end

-- v0.25.33 (owner): EXECUTED = hard cut to black, "YOU DIED" + what killed you, a sad piano track until you respawn
local function showExecuted(d)
	if downedGui then
		downedGui:Destroy()
		downedGui = nil
	end
	local TweenService = game:GetService("TweenService")
	local lp = game:GetService("Players").LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "Executed"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 60
	gui.Parent = lp:WaitForChild("PlayerGui")
	local black = Instance.new("Frame")
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BorderSizePixel = 0
	black.Size = UDim2.fromScale(1, 1)
	black.Parent = gui
	local title = UI.Text(black, "YOU DIED", 56, Color3.fromRGB(200, 40, 50), "Display", { TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.new(1, 0, 0, 64) })
	local cause = UI.Text(black, "Executed by " .. tostring(d.by or "a monster") .. (d.level and (" (Lv." .. d.level .. ")") or ""), 22, Color3.fromRGB(230, 230, 235), "Semi", { TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.new(1, 0, 0, 30) })
	title.TextTransparency, cause.TextTransparency = 1, 1
	Audio.SetMenuMusic("MusicDefeat", 0.4)
	task.delay(0.6, function()
		TweenService:Create(title, TweenInfo.new(1.2), { TextTransparency = 0 }):Play()
	end)
	task.delay(1.6, function()
		TweenService:Create(cause, TweenInfo.new(1.2), { TextTransparency = 0 }):Play()
	end)
	local done = false
	local function finish()
		if done then
			return
		end
		done = true
		for _, o in ipairs({ black, title, cause }) do
			TweenService:Create(o, TweenInfo.new(1.4), o == black and { BackgroundTransparency = 1 } or { TextTransparency = 1 }):Play()
		end
		Audio.SetMenuMusic(nil, 3)
		Audio.Play2D("Respawn") -- 0.1.391: a soft chime as you come back
		task.delay(1.5, function()
			gui:Destroy()
		end)
	end
	local conn
	conn = lp.CharacterAdded:Connect(function()
		conn:Disconnect()
		task.wait(1)
		finish()
	end)
	task.delay(30, finish) -- never stuck behind the black screen
end

-- v0.25.25 (owner): low HP = red edges pulsing, faster and stronger the lower it goes (the DOWNED screen has its own)
task.spawn(function()
	local Players = game:GetService("Players")
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "LowHp"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 29
	gui.Enabled = false
	gui.Parent = pg
	local edges = {}
	-- four edge strips fading inward (gradient transparency 0 at the screen edge -> 1 inside)
	for _, e in ipairs({ { UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0), 90 }, { UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0.78), -90 }, { UDim2.fromScale(0.16, 1), UDim2.fromScale(0, 0), 0 }, { UDim2.fromScale(0.16, 1), UDim2.fromScale(0.84, 0), 180 } }) do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(200, 0, 0)
		f.Size, f.Position = e[1], e[2]
		local g = Instance.new("UIGradient")
		g.Rotation = e[3]
		g.Transparency = NumberSequence.new(0, 1)
		g.Parent = f
		f.Parent = gui
		table.insert(edges, f)
	end
	while true do
		local char = Players.LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local k = hum and hum.MaxHealth > 0 and hum.Health > 0 and not char:GetAttribute("Downed") and hum.Health / hum.MaxHealth or 1
		local low = k < 0.3
		gui.Enabled = low
		if low then
			local depth = 1 - k / 0.3 -- 0 at 30% HP, 1 at 0
			local pulse = 0.5 + 0.5 * math.sin(os.clock() * (4 + depth * 6))
			for _, f in ipairs(edges) do
				f.BackgroundTransparency = 0.75 - depth * 0.35 - pulse * 0.2
			end
		end
		task.wait(0.03)
	end
end)

local handlers = {
	Downed = showDowned,
	Executed = showExecuted,
	-- INT monsters (v0.25.18): a short stun freezes movement and jumping
	Stun = function(d)
		local char = game:GetService("Players").LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum or hum:GetAttribute("Stunned") then
			return
		end
		hum:SetAttribute("Stunned", true)
		local ws, jp = hum.WalkSpeed, hum.JumpPower
		hum.WalkSpeed, hum.JumpPower = 0, 0
		task.delay(math.clamp(tonumber(d.seconds) or 1, 0.2, 3), function()
			if hum.Parent then
				hum.WalkSpeed, hum.JumpPower = ws, jp
				hum:SetAttribute("Stunned", nil)
			end
		end)
	end,
	Profile = function(d)
		-- 0.1.113: `partial` pushes carry only the fields that changed (PlayerService.sync), merged in here
		if d.partial and State.profile then
			for k, v in pairs(d.profile or {}) do
				State.profile[k] = v
			end
			for _, k in ipairs(d.cleared or {}) do
				State.profile[k] = nil
			end
			if d.derived ~= nil then
				State.derived = d.derived
			end
		else
			State.profile = d.profile
			State.derived = d.derived
		end
		local prof = State.profile
		if not settingsLoaded and prof.settings then
			settingsLoaded = true
			Settings.Load(prof.settings.client)
		end
		if lastLevel and (prof.baseLevel or 0) > lastLevel then
			UI.Banner("Level Up!", "Base Lv." .. prof.baseLevel .. "  •  +stat points", UI.Theme.Gold, "Legendary")
		end
		lastLevel = prof.baseLevel
		State.Fire("profile")
	end,
	Toast = function(d)
		UI.Toast(d.text, d.kind)
	end,
	-- the server opens a window for you (v0.25.72: the Toki color picker right after buying it)
	OpenPanel = function(d)
		if type(d.name) == "string" and (d.name == "TokiColor" or d.name == "Recruit" or d.name == "Cook" or d.name == "ShipChest" or d.name == "ShipHold") then
			Panels.Open(d.name, d.args)
		end
	end,
	Announce = function(d)
		UI.Announce(d.text, d.rarity or (d.kind == "mvp" and "Legendary") or (d.kind == "boss" and "Mythic") or nil, typeof(d.color) == "Color3" and d.color or nil)
	end,
	Banner = function(d)
		-- short gameplay beats (waves, war start/end) use the green notice bar like Anime Vanguards
		if d.title and (d.title:find("WAVE") or d.title:find("BOSS") or d.title:find("WAR")) then
			UI.Notice(d.title .. (d.subtitle and ("  •  " .. d.subtitle) or ""), d.title:find("BOSS") and UI.Theme.Red or UI.Theme.Green)
		else
			UI.Banner(d.title, d.subtitle)
		end
	end,
	Loot = function(d)
		HUD.Loot(d)
	end,
	ExpGain = function(d)
		HUD.ExpGain(d)
	end,
	Quest = function(d)
		Quest.OnQuest(d)
	end,
	QuestComplete = function(d)
		Quest.OnComplete(d)
	end,
	QuestDialog = function(d)
		Quest.OnDialog(d)
	end,
	Notice = function(d)
		UI.Notice(d.text, UI.Theme[d.color or "Green"] or UI.Theme.Green)
	end,
	Achievement = function(d)
		UI.Banner("Achievement!", d.icon .. " " .. d.name .. (d.title and ("  •  title: " .. d.title) or ""), UI.Rarity.Get(d.rarity).color, d.rarity)
		UI.Toast("🏆 " .. d.name .. " unlocked: claim it in Quests ([)", "good")
	end,
	TitleUnlocked = function(d)
		local Rarity = require(ReplicatedStorage.Shared.Modules.Rarity)
		UI.Banner("New Title!", "« " .. tostring(d.name) .. " »  •  wear it from your Bag", Rarity.Get(d.tier or "Rare").color, d.tier)
	end,
	-- U1 Legends (LegendService): a hidden story unlocked / moved on / ended
	WorldFirst = function(d) -- 0.1.101: someone in the whole game did it first
		UI.Banner("WORLD FIRST!", tostring(d.name) .. "  •  " .. tostring(d.label), UI.Theme.Gold, "Mythic")
	end,
	LegendUnlock = function(d)
		UI.Banner("UNIQUE SCENARIO", tostring(d.icon or "⭐") .. "  " .. tostring(d.name) .. "  •  Quests -> Legends", UI.Theme.Gold, "Legendary")
		UI.Toast(tostring(d.intro or ""), "good")
	end,
	Legends = function(d)
		State.legends = d
		if State.onLegends then
			State.onLegends()
		end
	end,
	LegendEnd = function(d)
		UI.Toast(tostring(d.icon or "⭐") .. " " .. tostring(d.name) .. ": " .. tostring(d.text or ""), "good")
	end,
	-- O4 / O6 (0.1.298): your Origin's chapter 2 / 3 opened / finished (OriginChapterService)
	ChapterUnlock = function(d)
		UI.Banner("ORIGIN CHAPTER " .. tostring(d.n or ""), tostring(d.icon or "🧭") .. "  " .. tostring(d.name) .. "  •  Quests -> Legends", UI.Theme.Gold, "Epic")
		UI.Toast(tostring(d.intro or ""), "good")
	end,
	ChapterEnd = function(d)
		UI.Banner("CHAPTER " .. tostring(d.n or "") .. " COMPLETE", tostring(d.icon or "🧭") .. "  " .. tostring(d.name), UI.Theme.Gold, "Legendary")
		UI.Toast(tostring(d.text or ""), "good")
	end,
	PearlGain = function(d)
		UI.Toast("+" .. d.amount .. " 💎 Gems" .. (d.capped and "  (daily cap reached)" or ""), "good")
	end,
	ChestOpened = function(d)
		Quest.OnChest(d)
	end,
	IslandDiscovered = function(d)
		UI.Banner(d.name, "🏝️ New island discovered!  •  " .. (d.subtitle or ""), UI.Theme.Gold, "Epic")
	end,
	Party = function(d)
		State.Set("party", d.members or {})
	end,
	Guild = function(d)
		State.Set("guild", d.guild)
	end,
	BossBoard = function(d)
		d.receivedAt = os.clock()
		State.Set("bossBoard", d)
	end,
	GuildWar = function(d)
		State.Set("guildWar", d)
	end,
	BuildState = function(d)
		Builder.OnState(d)
	end,
	StallState = function(d)
		State.Set("stall", d)
	end,
	OpenUI = function(d)
		local panel = panelForRole[d.panel]
		if panel then
			Panels.Open(panel, d)
		end
	end,
	Prompt = function(d) -- v0.25.118 (owner): no bell on party / duel / crew invites
		if d.kind == "Surrender" then -- remake R6: a monster gave up (MobBrain): rob it or let it go
			-- F5b (owner): a Marine gets ARREST / SPARE (the server sends marine = true)
			UI.Confirm(d.text, function()
				Net.Request("YieldChoice", d.marine and { uid = d.uid, arrest = true } or { uid = d.uid, rob = true })
			end, function()
				Net.Request("YieldChoice", { uid = d.uid, rob = false })
			end, d.marine and "ARREST" or "ROB", "SPARE")
			return
		end
		if d.kind == "ShipYield" then -- Ships v3 N4: an NPC ship struck its colours (ShipService.strikeColours)
			local function answer(choice)
				return function()
					local res = Net.Request("ShipYieldChoice", { id = d.id, choice = choice })
					if res and not res.ok and res.msg then
						UI.Toast(res.msg, "bad")
					end
				end
			end
			UI.Choose(d.text, { { "ROB", "danger", answer("rob") }, { "RELEASE", "secondary", answer("release") }, { "RECRUIT", "primary", answer("recruit") } })
			return
		end
		local answer = d.kind == "Duel" and "DuelRespond" or (d.kind == "CrewInvite" and "CrewRespond" or "PartyRespond")
		UI.Confirm(d.text, function()
			Net.Request(answer, { accept = true })
		end, function()
			Net.Request(answer, { accept = false })
		end)
	end,
}

-- v0.25.20 (owner: after Reset the view stayed stuck in the air): every new character takes the camera back. A camera
-- left Scriptable (dialog close-up, menu) or still pointing at the old body would otherwise stay frozen.
game:GetService("Players").LocalPlayer.CharacterAdded:Connect(function(char)
	local hum = char:WaitForChild("Humanoid", 10)
	local cam = workspace.CurrentCamera
	if hum and cam and not Menu.IsOpen then
		cam.CameraType = Enum.CameraType.Custom
		cam.CameraSubject = hum
		cam.FieldOfView = 70
	end
end)

Net.OnPush(function(kind, data)
	local h = handlers[kind]
	if h then
		local ok, err = pcall(h, data or {})
		if not ok then
			warn("[Client] push", kind, err)
		end
	end
end)

-- every controller starts protected: one that errors or waits (for a folder, an asset) can never block the rest
-- (v0.13.0: the quest tracker vanished because it started after the animation controllers)
local function start(name, mod)
	local ok, err = pcall(mod.Start)
	if not ok then
		warn("[GrandVoyage] " .. name .. " failed to start: " .. tostring(err))
	end
end
-- v0.24.0: the voxel/pixel UI pass and the title menu come first (the menu hides every other GUI until Play)
start("PixelUI", PixelUI)
start("Menu", Menu)
-- core gameplay UI next, in order, on its own thread: with the title menu there is no character until Play, and a
-- controller waiting for one must never hold up the others
task.spawn(function()
	start("Settings", Settings)
	start("HUD", HUD)
	start("Combat", Combat)
	start("Quest", Quest)
end)
-- the rest (visuals, world feel) in parallel
for _, c in ipairs({
	{ "Sailing", Sailing }, { "Builder", Builder }, { "VFX", VFX }, { "Readability", Readability }, { "Swim", Swim },
	{ "Pets", PetsCtl }, { "Titles", Titles }, { "Ocean", Ocean }, { "VoxelSea", VoxelSea }, { "Atmos", Atmos }, { "GrassField", GrassField }, { "Trees", TreesCtl },
	{ "CreatureAnim", CreatureAnim }, { "CharAnim", CharAnim }, { "CarryExecute", CarryExecuteCtl }, { "Interact", Interact }, { "ChartsView", ChartsView }, { "ShipBars", ShipBars }, { "Underwater", Underwater }, { "SerpentBody", SerpentBody }, { "BeastBody", BeastBody }, { "Heritage", Heritage }, { "Flight", Flight }, { "Crosshair", Crosshair }, { "HitMarker", HitMarker }, { "HeritageAnim", HeritageAnim }, { "QuestPath", QuestPath }, { "WorldCull", WorldCull }, { "FruitFX", FruitFX }, { "Footsteps", Footsteps }, { "ShiftLock", ShiftLock }, { "FruitAlert", FruitAlert }, { "NpcLife", NpcLife }, { "RecruitLife", RecruitLife }, { "Slingshot", Slingshot }, { "SlingCharge", SlingChargeCtl }, { "SlingBand", SlingBand }, { "BounceRocket", BounceRocketCtl }, { "ShipBottle", ShipBottle }, { "HeldMap", HeldMap }, { "SeaMorale", SeaMorale }, { "TokiFX", TokiFX }, { "TokiControls", TokiControls }, { "TokiCoat", TokiCoat }, { "TokiSense", TokiSense }, { "Sprint", Sprint }, { "Stamina", Stamina }, { "Guard", Guard }, { "HurtEdge", HurtEdge }, { "Parkour", Parkour }, { "IslandEnter", IslandEnter }, { "NpcZones", NpcZones }, { "Shields", Shields }, { "BossIntro", BossIntro }, { "BossBoards", BossBoardsCtl }, { "Cutscene", Cutscene }, { "PowerBoard", PowerBoard }, { "SailCloth", SailCloth }, { "ShipRepair", ShipRepair }, { "Weather", WeatherCtl }, { "SeaEvents", SeaEventsCtl }, { "BountyHunt", BountyHuntCtl }, { "BoardGuide", BoardGuideCtl }, { "Rowing", Rowing }, { "Wake", Wake }, { "WaterFX", WaterFX }, { "PhantomBlade", PhantomBlade }, { "ChestAura", ChestAura }, { "Backflow", Backflow }, { "SwingTrails", SwingTrails }, { "Locomotion", Locomotion }, { "Lean", Lean }, { "BounceFX", BounceFXCtl },{ "LegendCompass", LegendCompass }, { "RedTide", RedTideCtl }, { "EchoConch", EchoConchCtl }, { "IslandEvents", IslandEventsCtl }, { "MobLife", MobLifeCtl }, { "NpcTalk", NpcTalkCtl }, { "Welcome", WelcomeCtl }, { "RelicHunt", RelicHuntCtl }, { "CoastBatteries", CoastBatteriesCtl }, { "ShipLife", ShipLifeCtl }, { "TownGates", TownGatesCtl }, { "FiringRange", FiringRangeCtl }, { "Council", CouncilCtl }, { "TutorialHints", TutorialHints }, { "TrainingStage", TrainingStage }, { "QuestGuide", QuestGuide }, { "Faces", FacesCtl }, { "Cuffs", CuffsCtl }, { "FinaleMentor", FinaleMentor }, { "SecretBossFX", SecretBossFX },
}) do
	task.spawn(start, c[1], c[2])
end
local function entered()
	Net.Request("GetState")
	task.spawn(Net.Request, "GetBossBoard")
	task.delay(1.5, function()
		UI.Banner(GameConfig.GameName, GameConfig.SagaName .. "  •  Set sail across the " .. StoryNames.Text(Islands.SeaName) .. "!", UI.Theme.Gold, "Legendary")
	end)
end
if Menu.IsOpen then
	Menu.OnPlay = entered -- after PLAY on the title menu
else
	entered()
end
print("[GrandVoyage] client ready  v" .. GameConfig.Version, Players.LocalPlayer.Name)
