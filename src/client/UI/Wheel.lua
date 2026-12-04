-- Radial wheel (0.1.85-remake, docs/Plan-SkillTree.md ST3): hold a key / button / touch, point at a slice, let go to
-- pick it. Mouse: the cursor is freed while the wheel is up. Gamepad: either thumbstick points. Touch: keep the finger
-- down and drag onto a slice (or tap a slice). Esc / right click / B cancels.
-- Wheel.Open({ title, items = { { id, label, icon, color, locked, sub } }, held = fn() -> bool (still held),
--   touch = InputObject?, onPick = fn(id) }) -> close()
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local UI = require(script.Parent.UIKit)

local Wheel = {}
local T = UI.Theme
local New = UI.New
local RADIUS, SLICE, DEAD = 150, 104, 42
local open -- the close fn of the wheel that is up

function Wheel.IsOpen()
	return open ~= nil
end

function Wheel.Open(o)
	if open then
		open(false)
	end
	local gui = New("ScreenGui", { Name = "GVWheel", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 60, Parent = Players.LocalPlayer:WaitForChild("PlayerGui") })
	New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = gui })
	local center = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, 0), Parent = gui })
	local hub = New("Frame", { BackgroundColor3 = T.PanelDeep, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(150, 150), Parent = center })
	UI.Corner(hub, 75)
	UI.Stroke(hub, T.Gold, 4)
	UI.Text(hub, string.upper(o.title or ""), 12, T.TextSoft, "Display", { Position = UDim2.fromOffset(8, 30), Size = UDim2.new(1, -16, 0, 16), TextXAlignment = Enum.TextXAlignment.Center })
	local label = UI.Text(hub, "", 16, T.Text, "Display", { Position = UDim2.fromOffset(8, 56), Size = UDim2.new(1, -16, 0, 40), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true })
	local subL = UI.Text(hub, "", 11, T.TextSoft, "Semi", { Position = UDim2.fromOffset(8, 98), Size = UDim2.new(1, -16, 0, 30), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true })
	local n = #o.items
	local slices, sel = {}, nil
	local closeFn
	for i, it in ipairs(o.items) do
		local ang = math.rad(-90 + (i - 1) * 360 / n)
		local b = New("TextButton", {
			Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(math.cos(ang) * RADIUS, math.sin(ang) * RADIUS), Size = UDim2.fromOffset(SLICE, SLICE),
			BackgroundColor3 = it.locked and Color3.fromRGB(40, 44, 56) or (it.color or T.Panel):Lerp(T.PanelDeep, 0.45), Parent = center,
		})
		UI.Corner(b, SLICE / 2)
		local stroke = UI.Stroke(b, it.locked and T.Edge or (it.color or T.Edge), 3)
		local ic = UI.Icon(b, it.icon or "", 52, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42) })
		if it.locked and ic:IsA("ImageLabel") then
			ic.ImageTransparency = 0.6
		end
		UI.Text(b, string.upper(it.label), 10, it.locked and T.TextSoft or T.Text, "Display", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -8, 0, 14), TextXAlignment = Enum.TextXAlignment.Center })
		local scale = New("UIScale", { Parent = b })
		slices[i] = { b = b, stroke = stroke, scale = scale, it = it, ang = ang }
		b.Activated:Connect(function()
			sel = i
			closeFn(true)
		end)
	end
	local function setSel(i)
		if sel == i then
			return
		end
		sel = i
		for j, s in ipairs(slices) do
			s.scale.Scale = j == i and 1.15 or 1
			s.stroke.Thickness = j == i and 5 or 3
			s.stroke.Color = j == i and T.Gold or (s.it.locked and T.Edge or (s.it.color or T.Edge))
		end
		local it = i and o.items[i]
		label.Text = it and string.upper(it.label) or ""
		subL.Text = it and (it.locked and (it.sub or "Locked") or (it.sub or "")) or "Let go to cancel"
	end
	setSel(nil)
	subL.Text = "Point at one, let go to pick"
	local mb, icon = UserInputService.MouseBehavior, UserInputService.MouseIconEnabled
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	local conns = {}
	closeFn = function(pick)
		if not gui.Parent then
			return
		end
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		gui:Destroy()
		open = nil
		UserInputService.MouseBehavior, UserInputService.MouseIconEnabled = mb, icon
		local it = pick and sel and o.items[sel]
		if it then
			if it.locked then
				UI.Toast(it.sub or "Locked", "bad")
			elseif o.onPick then
				o.onPick(it.id)
			end
		end
	end
	open = closeFn
	local function pointAt(v)
		if v.Magnitude < DEAD then
			setSel(nil)
			return
		end
		local a = math.atan2(v.Y, v.X)
		local best, bd = nil, math.huge
		for i, s in ipairs(slices) do
			local d = math.abs((a - s.ang + math.pi) % (2 * math.pi) - math.pi)
			if d < bd then
				best, bd = i, d
			end
		end
		setSel(best)
	end
	table.insert(conns, RunService.RenderStepped:Connect(function()
		local c = workspace.CurrentCamera.ViewportSize / 2 -- = the inset-free GUI size of this ScreenGui
		local pad = UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
		local stick
		for _, st in ipairs(pad) do
			if (st.KeyCode == Enum.KeyCode.Thumbstick2 or st.KeyCode == Enum.KeyCode.Thumbstick1) and st.Position.Magnitude > 0.45 then
				stick = Vector2.new(st.Position.X, -st.Position.Y) * 100
			end
		end
		if stick then
			pointAt(stick)
		elseif o.touch then
			pointAt(Vector2.new(o.touch.Position.X, o.touch.Position.Y) + GuiService:GetGuiInset() - c) -- touch excludes the inset
		else
			pointAt(UserInputService:GetMouseLocation() - c)
		end
		local still = true
		if o.touch then
			still = o.touch.UserInputState ~= Enum.UserInputState.End and o.touch.UserInputState ~= Enum.UserInputState.Cancel
		elseif o.held then
			still = o.held()
		end
		if not still then
			closeFn(true)
		end
	end))
	table.insert(conns, UserInputService.InputBegan:Connect(function(io)
		if io.KeyCode == Enum.KeyCode.Escape or io.KeyCode == Enum.KeyCode.ButtonB or io.UserInputType == Enum.UserInputType.MouseButton2 then
			sel = nil
			closeFn(false)
		end
	end))
	return closeFn
end

return Wheel
