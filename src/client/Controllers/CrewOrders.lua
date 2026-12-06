-- CrewOrders (0.1.144-remake, CR1 of docs/Plan-CrewOrders.md): orders for your recruited sailors without opening a
-- window. The "Sailors" key (default ; next to L, rebindable in Settings -> Hotkeys): TAP = the Sailors window
-- (UI/CrewPanel), HOLD = the quick command wheel (UI/Wheel): Attack My Target, Fall Back, Hold Here, Stand Down,
-- Help Up (server: RecruitService "CrewCommand"). Phones: a small SAILORS button on the left edge does the same
-- (tap = window, hold + drag onto a slice = command). Started from Controllers/RecruitLife.
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local UI = require(script.Parent.Parent.UI.UIKit)
local State = require(script.Parent.Parent.State)
local Hotkeys = require(script.Parent.Hotkeys)

local CrewOrders = {}
local T = UI.Theme
local HOLD = 0.25 -- s: a press longer than this opens the wheel

CrewOrders.Commands = {
	{ id = "attack", label = "Attack", icon = "⚔️", color = T.Red, sub = "Everyone hits your target" },
	{ id = "fallback", label = "Fall Back", icon = "💨", color = T.Ocean, sub = "Stop fighting, run back to you" },
	{ id = "hold", label = "Hold Here", icon = "⚓", color = T.Gold, sub = "Your followers hold the spot you point at" },
	{ id = "standdown", label = "Stand Down", icon = "🏳", color = T.Grey, sub = "Nobody attacks for a while" },
	{ id = "helpup", label = "Help Up", icon = "💉", color = T.Green, sub = "Stand up the knocked-out sailors" },
}

local function panels()
	return require(script.Parent.Parent.UI.Panels)
end

-- what the cursor points at in the world (inset-free screen point for ScreenPointToRay)
local function pointer()
	local cam = workspace.CurrentCamera
	if not cam or UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return nil, nil
	end
	local m = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
	local ray = cam:ScreenPointToRay(m.X, m.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { workspace:FindFirstChild("CrewFollowers"), workspace:FindFirstChild("ClientFX") }
	local char = Players.LocalPlayer.Character
	if char then
		table.insert(ignore, char)
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	return m, hit and hit.Position or nil
end

-- the target for Attack: the locked target, else the monster under the cursor; nil = the server picks
local function attackTarget(screen)
	local t = State.target
	if typeof(t) == "Instance" and t.Parent and (t:GetAttribute("HP") or 1) > 0 then
		return t
	end
	if screen then
		local ok, Combat = pcall(require, script.Parent.Combat)
		if ok and Combat.PickMob then
			local ok2, m = pcall(Combat.PickMob, screen)
			if ok2 and m then
				return m
			end
		end
	end
	return nil
end

function CrewOrders.Send(cmd, target, pos)
	local res = Net.Request("CrewCommand", { cmd = cmd, target = target, pos = pos })
	if res.msg and not res.throttled then
		UI.Toast(res.msg, res.ok and "good" or "bad")
	end
	return res
end

-- open the wheel; held() = still held (key), touch = the finger that holds it (phone)
function CrewOrders.Wheel(held, touch)
	local ok, screen, aimPos = pcall(pointer) -- (the headless UI harness camera has no rays)
	if not ok then
		screen, aimPos = nil, nil
	end
	local target = attackTarget(screen)
	require(script.Parent.Parent.UI.Wheel).Open({
		title = "Sailors",
		items = CrewOrders.Commands,
		held = held,
		touch = touch,
		onPick = function(id)
			CrewOrders.Send(id, id == "attack" and target or nil, id == "hold" and aimPos or nil)
		end,
	})
end

local function hasCrew()
	local p = State.profile
	return p and type(p.recruits) == "table" and #p.recruits > 0
end

-- tap / hold on one input source: tap -> the window, held past HOLD -> the wheel
local function pressStart(isHeld, touch)
	local t0 = os.clock()
	local opened = false
	task.delay(HOLD, function()
		if isHeld() and not opened then
			opened = true
			CrewOrders.Wheel(isHeld, touch)
		end
	end)
	return function() -- call on release: true when it was a tap
		if not opened and os.clock() - t0 < HOLD + 0.05 then
			opened = true
			panels().Toggle("Sailors")
			return true
		end
		return false
	end
end

local function mobileButton()
	if not UserInputService.TouchEnabled then
		return
	end
	local btn, holder = UI.Button(UI.Root, "SAILORS", T.Ocean, UDim2.fromOffset(112, 42), function() end)
	holder.Name = "SailorsButton"
	holder.AnchorPoint = Vector2.new(0, 0.5)
	holder.Position = UDim2.new(0, 12, 0.46, 0)
	btn.TextSize = 13
	btn.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		local function isHeld()
			return input.UserInputState ~= Enum.UserInputState.End and input.UserInputState ~= Enum.UserInputState.Cancel
		end
		local release = pressStart(isHeld, input.UserInputType == Enum.UserInputType.Touch and input or nil)
		local conn
		conn = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			if not isHeld() then
				conn:Disconnect()
				release()
			end
		end)
	end)
	RunService.Heartbeat:Connect(function()
		holder.Visible = hasCrew() and not UI.AnyOpen() and not require(script.Parent.Parent.UI.Wheel).IsOpen()
	end)
end

function CrewOrders.Start()
	local down, release = false, nil
	Hotkeys.On("Sailors", function()
		if down then
			return true
		end
		down = true
		release = pressStart(function()
			return down
		end, nil)
		return true
	end)
	Hotkeys.OnRelease("Sailors", function()
		down = false
		if release then
			release()
			release = nil
		end
	end)
	mobileButton()
end

return CrewOrders
