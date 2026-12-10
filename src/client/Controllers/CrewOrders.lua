-- CrewOrders (0.1.144-remake, CR1 of docs/Plan-CrewOrders.md): orders for your recruited sailors without opening a
-- window. The "Sailors" key (default ; next to L, rebindable in Settings -> Hotkeys): TAP = the Sailors window
-- (UI/CrewPanel), HOLD = the quick command wheel (UI/Wheel): Attack My Target, Fall Back, Hold Here, Stand Down,
-- Help Up (server: RecruitService "CrewCommand"). Phones: a small SAILORS button on the left edge does the same
-- (tap = window, hold + drag onto a slice = command). Started from Controllers/RecruitLife.
-- CR2: two more slices: BOARD! (the boarding party jumps onto the enemy ship alongside; RECALL while across) and
-- STEER THERE (the Helmsman circles your target, else sails to the spot you point at). The Lookout's calls (Push
-- "Lookout") put a marker over the contact for a few seconds.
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
	{ id = "board", label = "Board!", icon = "💥", color = T.Orange, sub = "Boarding party onto the enemy ship alongside" },
	{ id = "steer", label = "Steer There", icon = "🧭", color = T.Ocean, sub = "Helmsman: circle your target, or sail to the spot" },
}
CrewOrders.boarding = false -- last known (CrewBoard answers): the Board slice reads Recall while true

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
	local res
	if cmd == "board" then
		res = Net.Request("CrewBoard", { cmd = CrewOrders.boarding and "recall" or "board" })
		if type(res.data) == "table" then
			CrewOrders.boarding = res.data.boarding == true
		end
	elseif cmd == "steer" then
		local payload = target and { mode = "circle", target = target } or (pos and { mode = "point", pos = pos }) or { mode = "course" }
		res = Net.Request("HelmOrder", payload)
	else
		res = Net.Request("CrewCommand", { cmd = cmd, target = target, pos = pos })
	end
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
	local items = {}
	for _, it in ipairs(CrewOrders.Commands) do
		if it.id == "board" and CrewOrders.boarding then
			it = { id = "board", label = "Recall", icon = it.icon, color = T.Grey, sub = "Boarders, back aboard!" }
		end
		table.insert(items, it)
	end
	require(script.Parent.Parent.UI.Wheel).Open({
		title = "Sailors",
		items = items,
		held = held,
		touch = touch,
		onPick = function(id)
			CrewOrders.Send(id, (id == "attack" or id == "steer") and target or nil, (id == "hold" or id == "steer") and aimPos or nil)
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

-- CR2 Lookout: a marker over the contact (ship / sea beast: follows it; storm: a fixed spot) for data.t seconds
local LOOK_COLOR = { ship = Color3.fromRGB(255, 120, 100), beast = Color3.fromRGB(255, 190, 90), storm = Color3.fromRGB(150, 200, 255) }
local function lookoutMark(data)
	if type(data) ~= "table" then
		return
	end
	local adornee = typeof(data.part) == "Instance" and data.part:IsA("BasePart") and data.part or nil
	local anchor
	if not adornee and typeof(data.pos) == "Vector3" then
		anchor = Instance.new("Part")
		anchor.Name = "LookoutMark"
		anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
		anchor.Transparency = 1
		anchor.Size = Vector3.one
		anchor.Position = data.pos + Vector3.new(0, 30, 0)
		anchor.Parent = workspace.CurrentCamera
		adornee = anchor
	end
	if not adornee then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "LookoutMark"
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(200, 48)
	gui.StudsOffsetWorldSpace = Vector3.new(0, anchor and 0 or 26, 0)
	gui.MaxDistance = 3000
	local color = LOOK_COLOR[data.kind] or T.Gold
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundColor3 = Color3.fromRGB(16, 24, 44)
	lbl.BackgroundTransparency = 0.25
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
	lbl.TextColor3 = color
	lbl.Text = "🔭 " .. tostring(data.text or "?")
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = lbl
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = lbl
	lbl.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local life = math.clamp(tonumber(data.t) or 14, 2, 60)
	task.spawn(function()
		local t0 = os.clock()
		while gui.Parent and os.clock() - t0 < life do
			-- blink for the first seconds so the eye finds it
			lbl.BackgroundTransparency = (os.clock() - t0 < 3 and math.floor((os.clock() - t0) * 4) % 2 == 0) and 0 or 0.25
			task.wait(0.25)
		end
		gui:Destroy()
		if anchor then
			anchor:Destroy()
		end
	end)
end

function CrewOrders.Start()
	Net.OnPush("Lookout", lookoutMark)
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
