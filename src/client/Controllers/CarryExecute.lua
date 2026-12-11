-- CarryExecute (0.1.436-remake, owner 12 Dec 2026): the client side of hit-stun, carrying and executions.
-- The server decides everything (Services/HitStunService, Services/ExecuteService); this controller only
--  * freezes your own walk / jump while the server says you are hit-stunned ("HitStun" push, hum attr HitStunned:
--    Combat / Sprint / Parkour read it to refuse M1, skills, dash, running and vaults),
--  * walks slower while you carry someone (BaseSpeed x GameConfig.Carry.SpeedMult),
--  * owns the context keys V (carry / drop) and B (execute): Hotkeys ctx actions, so V still casts skill 3 when
--    nobody downed is in reach (the handler returns false and the key falls through),
--  * shows a small "[V] CARRY  [B] EXECUTE" card while one is possible (tap / click works too: the phone buttons),
--  * plays the hit sparks + sounds of an execution on each strike of the clip (Config/Executions hits / kill).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Modules.Net)
local GameConfig = require(Shared.Config.GameConfig)
local Executions = require(Shared.Config.Executions)
local Hotkeys = require(script.Parent.Hotkeys)

local player = Players.LocalPlayer
local CarryExecute = {}

local stunUntil = 0
local frozen = false
local slowed = false
local savedJump = 50

local function hum()
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function rootOf(char)
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function baseSpeed()
	return player:GetAttribute("BaseSpeed") or 16
end

-- the nearest downed player in reach that this client may carry / execute (the server checks again)
local function candidate(reach, forExecute)
	local me = player.Character
	local r = rootOf(me)
	if not r then
		return nil
	end
	local best, bestD = nil, reach
	for _, v in ipairs(Players:GetPlayers()) do
		local vc = v ~= player and v.Character
		local vr = vc and rootOf(vc)
		if vr and vc:GetAttribute("Downed") ~= nil and vc:GetAttribute("BeingExecuted") == nil then
			local carrier = vc:GetAttribute("CarriedBy")
			local d = (vr.Position - r.Position).Magnitude
			if d <= bestD and (carrier == nil or carrier == player.UserId) then
				local pvp = player:GetAttribute("PvPOk") == true and v:GetAttribute("PvPOk") == true
				local party = player:GetAttribute("PartyId") ~= nil and player:GetAttribute("PartyId") == v:GetAttribute("PartyId")
				if (forExecute and pvp and not party) or (not forExecute and (pvp or party)) then
					best, bestD = v, d
				end
			end
		end
	end
	return best
end

local function carrying()
	local c = player.Character
	return c ~= nil and c:GetAttribute("Carrying") ~= nil
end

local function canAct()
	local c = player.Character
	local h = hum()
	return c ~= nil and h ~= nil and h.Health > 0 and c:GetAttribute("Downed") == nil and c:GetAttribute("Executing") == nil
		and c:GetAttribute("CarriedBy") == nil
end

local function toast(msg)
	if type(msg) ~= "string" or msg == "" then
		return
	end
	pcall(function()
		require(script.Parent.Parent.UI.UIKit).Toast(msg, "error")
	end)
end

local function doCarry()
	if not canAct() or (not carrying() and not candidate(GameConfig.Carry.Reach, false)) then
		return false
	end
	local wasCarrying = carrying()
	task.spawn(function()
		local res = Net.Request("Carry")
		if not res.ok and not res.throttled then
			toast(res.msg)
		elseif res.ok then
			-- 0.1.441: a grunt + cloth rustle on the lift, a body thud on the drop (ElevenLabs takes)
			local okA, Audio = pcall(require, script.Parent.Audio)
			local char = Players.LocalPlayer.Character
			if okA and char then
				pcall(Audio.Play3D, wasCarrying and "CarryDrop" or "CarryLift", char)
			end
		end
	end)
	return true
end

local function doExecute()
	if not canAct() or not candidate(GameConfig.Execute.Reach, true) then
		return false
	end
	task.spawn(function()
		local res = Net.Request("Execute")
		if not res.ok and not res.throttled then
			toast(res.msg)
		end
	end)
	return true
end

-- ===== hit-stun + carry speed =====
local function onHitStun(d)
	local s = math.clamp(tonumber(d.seconds) or 0, 0, 1.5)
	if s <= 0 then
		stunUntil = 0 -- poise break: free at once
		return
	end
	stunUntil = math.max(stunUntil, os.clock() + s)
end

local function step()
	local h = hum()
	local c = player.Character
	if not h or not c then
		return
	end
	local stunned = os.clock() < stunUntil and h.Health > 0 and c:GetAttribute("Downed") == nil
	if stunned then
		if not frozen then
			frozen = true
			savedJump = h.JumpPower > 0 and h.JumpPower or savedJump
			h:SetAttribute("HitStunned", true)
		end
		h.WalkSpeed = 0
		h.JumpPower = 0
		return
	elseif frozen then
		frozen = false
		h:SetAttribute("HitStunned", nil)
		if not h:GetAttribute("Stunned") and c:GetAttribute("Downed") == nil then
			h.WalkSpeed = baseSpeed()
			h.JumpPower = savedJump
		end
	end
	if carrying() then
		slowed = true
		h.WalkSpeed = baseSpeed() * GameConfig.Carry.SpeedMult
	elseif slowed then
		slowed = false
		if not h:GetAttribute("Stunned") and c:GetAttribute("Downed") == nil then
			h.WalkSpeed = baseSpeed()
		end
	end
end

-- ===== execution FX =====
local FX_STYLE = {
	Punch = { sound = "PunchHeavy", color = Color3.fromRGB(255, 230, 190) },
	Kick = { sound = "PunchHeavy", color = Color3.fromRGB(255, 220, 170) },
	Slash = { sound = "SliceHit", color = Color3.fromRGB(255, 255, 255) },
	Blunt = { sound = "PunchHeavy", color = Color3.fromRGB(200, 230, 255) },
	Shot = { sound = "ShotHit", color = Color3.fromRGB(255, 210, 120) },
	Smash = { sound = "PunchHeavy", color = Color3.fromRGB(255, 200, 150) },
	Powder = { sound = "PowderPoof", color = Color3.fromRGB(215, 235, 190) },
}

local function headPos(model)
	local head = model and (model:FindFirstChild("VoxelHead") or model:FindFirstChild("Head"))
	if head and head:IsA("BasePart") then
		return head.Position
	end
	local r = rootOf(model)
	return r and r.Position
end

local function strike(setName, model, final)
	local s = Executions.Sets[setName]
	local st = FX_STYLE[s and s.fx or "Punch"] or FX_STYLE.Punch
	local pos = headPos(model)
	if not pos then
		return
	end
	local okV, VFX = pcall(require, script.Parent.VFX)
	local okA, Audio = pcall(require, script.Parent.Audio)
	if okA then
		pcall(Audio.Play, st.sound, { pos = pos, pitch = final and 0.8 or 1, volume = final and 1 or 0.7 })
		if final then
			pcall(Audio.Play, "ExecuteFinisher", { pos = pos }) -- 0.1.441: the finishing blow lands with a heavy cinematic hit
		end
	end
	if not okV then
		return
	end
	if s and s.fx == "Powder" then
		pcall(VFX.Smoke, pos, st.color, final and 14 or 6, final and 7 or 4)
	elseif s and s.fx == "Slash" and final then
		pcall(VFX.Flash, pos, st.color, 9) -- the cut is a white flash, no gore
	else
		pcall(VFX.Sparks, pos, st.color, final and 16 or 7, final and 12 or 8)
	end
	if final then
		pcall(VFX.Flash, pos, st.color, 5)
	end
end

local function onExecuteFX(d)
	local s = type(d) == "table" and Executions.Sets[d.set]
	if not s or typeof(d.v) ~= "Instance" then
		return
	end
	for _, t in ipairs(s.hits or {}) do
		task.delay(t, strike, d.set, d.v, false)
	end
	task.delay(s.kill, function()
		strike(d.set, d.v, true)
		if d.a == player.Character or d.v == player.Character then
			pcall(function()
				require(script.Parent.VFX).ImpactFrame()
			end)
		end
	end)
end

-- ===== the context card (PC hint + phone buttons) =====
local function buildCard()
	local UI = require(script.Parent.Parent.UI.UIKit)
	local gui = Instance.new("ScreenGui")
	gui.Name = "CarryExecuteCard"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromOffset(touch and 110 or 300, touch and 86 or 38)
	if touch then
		row.AnchorPoint = Vector2.new(1, 1)
		row.Position = UDim2.new(1, -20, 1, -232) -- above the BLOCK button (Controllers/Guard)
	else
		row.AnchorPoint = Vector2.new(0.5, 1)
		row.Position = UDim2.new(0.5, 0, 0.74, 0)
	end
	row.Parent = gui
	local list = Instance.new("UIListLayout")
	list.FillDirection = touch and Enum.FillDirection.Vertical or Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.Padding = UDim.new(0, 6)
	list.Parent = row
	local size = UDim2.fromOffset(touch and 110 or 144, 38)
	local carryBtn = UI.Button(row, "CARRY", UI.Theme.Grey, size, function()
		doCarry()
	end)
	local execBtn = UI.Button(row, "EXECUTE", UI.Theme.Red, size, function()
		doExecute()
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.15 then
			return
		end
		acc = 0
		local ok = canAct() and not UI.AnyOpen()
		local carry = ok and (carrying() or candidate(GameConfig.Carry.Reach, false) ~= nil)
		local exec = ok and candidate(GameConfig.Execute.Reach, true) ~= nil
		local kc, kb = Hotkeys.Label("Carry"), Hotkeys.Label("Execute")
		local carryText = carrying() and "DROP" or "CARRY"
		carryBtn.Text = touch and carryText or ("[" .. (kc ~= "" and kc or "V") .. "] " .. carryText)
		execBtn.Text = touch and "EXECUTE" or ("[" .. (kb ~= "" and kb or "B") .. "] EXECUTE")
		carryBtn.Parent.Visible = carry
		execBtn.Parent.Visible = exec
		gui.Enabled = carry or exec
	end)
end

function CarryExecute.Start()
	Hotkeys.On("Carry", doCarry)
	Hotkeys.On("Execute", doExecute)
	Net.OnPush("HitStun", onHitStun)
	Net.OnFX(function(kind, d)
		if kind == "Execute" then
			onExecuteFX(d)
		end
	end)
	player.CharacterAdded:Connect(function()
		stunUntil, frozen, slowed = 0, false, false
	end)
	RunService.RenderStepped:Connect(step)
	task.spawn(buildCard)
end

return CarryExecute
