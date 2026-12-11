-- TokiControls (0.1.271, owner 8 Dec 2026: tasks 2 + 4): the Armament / Observation switches and the Evasive dodge.
--   J = Armament Toki on / off, G = Observation Toki on / off (Hotkeys "Armament" / "Observation"; Quests moved to [
--   and Crew to ], they had J / G). Ctrl = Evasive (Hotkeys "Slide": Controllers/Parkour asks TC.Evasive first while
--   you are in a fight, then climbs / slides as before; under water Ctrl still dives, Controllers/Swim).
--   Phones: the three round buttons of UI/TokiBars call the same functions.
-- The server owns the bars and the dodges (TokiService "TokiSwitch" / "Evasive"); this controller only asks, moves your
-- own body for the Evasive step (your physics are yours, like the Dash) and plays the switch / sense / evade FX of
-- everyone near you (FX TokiSwitch, TokiSense, Evasive). The coat is Controllers/TokiCoat, the aura Controllers/TokiSense.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage.Shared.Modules.Net)
local TokiCfg = require(ReplicatedStorage.Shared.Config.Toki)
local SN = require(ReplicatedStorage.Shared.Config.StoryNames) -- 0.1.368 source-story display names
local State = require(script.Parent.Parent.State)
local Hotkeys = require(script.Parent.Hotkeys)
local UI = require(script.Parent.Parent.UI.UIKit)

local TC = {}
local player = Players.LocalPlayer
local E = TokiCfg.Evasive
TC.Changed = Instance.new("BindableEvent") -- (kind) a switch was pressed / the Evasive was used: UI/TokiBars pops
local localEvAt = -99
local busy = {}

local function audio()
	local ok, A = pcall(require, script.Parent.Audio)
	return ok and A or nil
end
local function vfx()
	local ok, V = pcall(require, script.Parent.VFX)
	return ok and V or nil
end

function TC.Owns(kind)
	local list = player:GetAttribute("Toki")
	return type(list) == "string" and string.find("," .. list .. ",", "," .. kind .. ",", 1, true) ~= nil
end

function TC.IsOn(kind)
	return player:GetAttribute("TokiOn_" .. kind) == true
end

-- J / G (or the phone buttons): ask the server to flip the switch
function TC.Switch(kind)
	if not TC.Owns(kind) then
		UI.Toast("You do not have the " .. kind .. SN.Text(" Toki yet"), "bad")
		return
	end
	if busy[kind] then
		return
	end
	busy[kind] = true
	task.spawn(function()
		local res = Net.Request("TokiSwitch", { kind = kind })
		busy[kind] = nil
		if res and not res.ok and type(res.msg) == "string" and res.msg ~= "Too fast" then
			UI.Toast(res.msg, "bad")
		end
	end)
	TC.Changed:Fire(kind)
end

-- ===== Evasive =====
function TC.Learned()
	return player:GetAttribute("Evasive") == true
end

-- seconds until Evasive is ready (the server's EvasiveReadyAt, or our own press while the answer is on its way)
function TC.EvasiveLeft()
	local srv = (player:GetAttribute("EvasiveReadyAt") or 0) - workspace:GetServerTimeNow()
	local mine = localEvAt + E.Cooldown - os.clock()
	return math.max(0, srv, mine)
end

-- in a fight = a blow traded within FightWindow s (VFX marks State.lastCombat), a weapon drawn, a target picked
function TC.InFight()
	local char = player.Character
	if char and char:GetAttribute("WeaponOut") then
		return true
	end
	if State.target ~= nil and typeof(State.target) == "Instance" and State.target.Parent then
		return true
	end
	return os.clock() - (State.lastCombat or -99) < E.FightWindow
end

-- the step itself: away from where you face, or the way you are moving. Returns true when Ctrl was used up
-- (learned: a step, or a "not ready" blink on the button), false = let Ctrl climb / slide.
function TC.Evasive()
	if not TC.Learned() then
		return false
	end
	local char = player.Character
	local r = char and char:FindFirstChild("HumanoidRootPart")
	local h = char and char:FindFirstChildOfClass("Humanoid")
	if not r or not h or h.Health <= 0 or h.Sit or char:GetAttribute("Downed") or h:GetAttribute("Stunned") then
		return true
	end
	if h:GetState() == Enum.HumanoidStateType.Swimming then
		return false -- (Swim owns Ctrl under water: dive)
	end
	if TC.EvasiveLeft() > 0.05 then
		TC.Changed:Fire("EvasiveWait")
		return true
	end
	localEvAt = os.clock()
	pcall(function()
		require(script.Parent.Guard).Lower(true)
	end)
	local dir = h.MoveDirection
	if dir.Magnitude < 0.1 then
		dir = -r.CFrame.LookVector -- standing: lean back out of the blow
	end
	dir = Vector3.new(dir.X, 0, dir.Z)
	dir = dir.Magnitude > 0.01 and dir.Unit or -r.CFrame.LookVector
	local att = Instance.new("Attachment")
	att.Parent = r
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.MaxForce = math.huge
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * E.Speed
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.Parent = r
	-- stop at a wall instead of shoving the legs into it (same as the Dash)
	local rayP = RaycastParams.new()
	rayP.FilterType = Enum.RaycastFilterType.Exclude
	rayP.FilterDescendantsInstances = { char, workspace:FindFirstChild("Monsters") }
	local conn
	conn = RunService.Heartbeat:Connect(function()
		if not lv.Parent then
			conn:Disconnect()
			return
		end
		local hit = workspace:Raycast(r.Position, dir * 4, rayP)
		if hit and hit.Normal.Y < 0.6 and hit.Instance.CanCollide then
			lv:Destroy()
			att:Destroy()
			conn:Disconnect()
		end
	end)
	task.delay(E.Duration, function()
		lv:Destroy()
		att:Destroy()
	end)
	-- a cool blue ghost trail (your Observation color when you have it) + a little FOV breath
	local V = vfx()
	if V then
		V.Afterimages(char, E.Duration + 0.08, 0.025, TC.EvasiveColor(player))
	end
	local A = audio()
	if A then
		A.Play("Evasive", { pos = r.Position })
	end
	local cam = workspace.CurrentCamera
	local fov0 = cam.FieldOfView
	TweenService:Create(cam, TweenInfo.new(E.Duration * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = fov0 + 6 }):Play()
	task.delay(E.Duration, function()
		TweenService:Create(cam, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = fov0 }):Play()
	end)
	TC.Changed:Fire("Evasive")
	task.spawn(function()
		local res = Net.Request("Evasive", { dir = dir })
		if res and not res.ok then
			localEvAt = -99 -- the server said no: the button is not on cooldown after all
			if type(res.msg) == "string" and res.msg ~= "Too fast" then
				UI.Toast(res.msg, "bad")
			end
			TC.Changed:Fire("Evasive")
		end
	end)
	return true
end

function TC.EvasiveColor(pl)
	local hex = pl and pl:GetAttribute("TokiColor_Observation")
	local ok, c = pcall(Color3.fromHex, hex or "")
	return ok and c or Color3.fromRGB(140, 210, 255)
end

local function tokiColor(d, kind)
	local ok, c = pcall(Color3.fromHex, type(d.color) == "string" and d.color or "")
	if ok then
		return c
	end
	return kind == "Armament" and Color3.fromRGB(176, 150, 255) or Color3.fromRGB(120, 240, 255)
end

-- the switch moment for everyone near: Armament = a dark ripple + the hardening sound; Observation = a pale pulse
local function onSwitch(d)
	local char = typeof(d.char) == "Instance" and d.char
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local A = audio()
	local V = vfx()
	local c = tokiColor(d, d.kind)
	if d.kind == "Armament" then
		if A then
			A.Play(d.on and "TokiArmament" or "TokiArmamentOff", { pos = root.Position })
		end
		if d.on and V then
			V.Shockwave(root.Position - Vector3.new(0, 2.6, 0), Vector3.yAxis, Color3.fromRGB(20, 20, 28), 7)
			V.Sparks(root.Position, Color3.new(1, 1, 1), 6, 4)
		end
	elseif d.kind == "Observation" then
		if A and d.on then
			A.Play("TokiObservation", { pos = root.Position })
		end
		if d.on and V then
			V.Ring(root.Position, 9, c, 0.35)
		end
	end
end

local function onSense(d)
	local char = typeof(d.char) == "Instance" and d.char
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local A = audio()
	if A then
		A.Play("TokiSense", { pos = root.Position })
	end
	local V = vfx()
	if V then
		V.Afterimages(char, 0.16, 0.04, tokiColor(d, "Observation"))
	end
	if char == player.Character then
		TC.Changed:Fire("Sense")
	end
end

local function onEvasive(d)
	local char = typeof(d.char) == "Instance" and d.char
	if not char or char == player.Character then
		return -- (your own trail already played on the press)
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	local V = vfx()
	if V then
		V.Afterimages(char, E.Duration + 0.08, 0.03, TC.EvasiveColor(Players:GetPlayerFromCharacter(char)))
	end
	local A = audio()
	if A and root then
		A.Play("Evasive", { pos = root.Position, volume = 0.7 })
	end
end

function TC.Start()
	Hotkeys.On("Armament", function()
		TC.Switch("Armament")
	end)
	Hotkeys.On("Observation", function()
		TC.Switch("Observation")
	end)
	Net.OnFX(function(kind, d)
		if type(d) ~= "table" then
			return
		end
		local ok, err = pcall(function()
			if kind == "TokiSwitch" then
				onSwitch(d)
			elseif kind == "TokiSense" then
				onSense(d)
			elseif kind == "Evasive" then
				onEvasive(d)
			end
		end)
		if not ok then
			warn("[TokiControls]", err)
		end
	end)
end

return TC
