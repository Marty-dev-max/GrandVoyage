-- LegendCompass (client, 0.1.104 U1 Legends): Rowan's Old Compass. While you carry the RowanCompass item the server
-- adds `leads` (world x / z / r of hidden stories you have not found, and of active "go there" steps) to the Legends
-- view (LegendService.Leads). A small brass dial on the left edge points its needle at the nearest lead, relative to
-- where the camera looks; within reach of one it trembles and glows gold. No lead / no compass = hidden.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local UI = require(script.Parent.Parent.UI.UIKit)
local State = require(script.Parent.Parent.State)

local LC = {}
local player = Players.LocalPlayer

local BRASS = Color3.fromRGB(214, 170, 82)
local GLOW = Color3.fromRGB(255, 226, 120)
local NEAR = 45 -- studs past a lead's radius where the needle starts to tremble

local gui, dial, holder, stroke, dist

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "GVLegendCompass"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 3
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	dial = Instance.new("Frame")
	dial.AnchorPoint = Vector2.new(0, 0.5)
	dial.Position = UDim2.new(0, 18, 0.55, 0)
	dial.Size = UDim2.fromOffset(66, 66)
	dial.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
	dial.BackgroundTransparency = 0.15
	dial.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = dial
	stroke = Instance.new("UIStroke")
	stroke.Color = BRASS
	stroke.Thickness = 3
	stroke.Parent = dial
	-- the needle turns with this full-size holder (rotation pivots on the centre)
	holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Parent = dial
	local tip = Instance.new("Frame")
	tip.AnchorPoint = Vector2.new(0.5, 1)
	tip.Position = UDim2.fromScale(0.5, 0.5)
	tip.Size = UDim2.fromOffset(5, 25)
	tip.BackgroundColor3 = Color3.fromRGB(226, 72, 56)
	tip.BorderSizePixel = 0
	tip.Parent = holder
	local tail = Instance.new("Frame")
	tail.AnchorPoint = Vector2.new(0.5, 0)
	tail.Position = UDim2.fromScale(0.5, 0.5)
	tail.Size = UDim2.fromOffset(5, 16)
	tail.BackgroundColor3 = Color3.fromRGB(230, 222, 200)
	tail.BorderSizePixel = 0
	tail.Parent = holder
	local hub = Instance.new("Frame")
	hub.AnchorPoint = Vector2.new(0.5, 0.5)
	hub.Position = UDim2.fromScale(0.5, 0.5)
	hub.Size = UDim2.fromOffset(10, 10)
	hub.BackgroundColor3 = BRASS
	hub.ZIndex = 3
	hub.Parent = dial
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(1, 0)
	hc.Parent = hub
	UI.Text(dial, "LEGENDS", 10, BRASS, "Display", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.fromOffset(110, 12), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center })
	dist = UI.Text(dial, "", 10, Color3.fromRGB(235, 228, 210), "Bold", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 17), Size = UDim2.fromOffset(110, 12), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center })
end

local function step()
	local leads = State.legends and State.legends.leads
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local cam = workspace.CurrentCamera
	if not (leads and #leads > 0 and root and cam) then
		gui.Enabled = false
		return
	end
	local here = Vector2.new(root.Position.X, root.Position.Z)
	local best, bestD
	for _, l in ipairs(leads) do
		local d = (Vector2.new(l.x, l.z) - here).Magnitude - (l.r or 0)
		if not bestD or d < bestD then
			best, bestD = l, d
		end
	end
	gui.Enabled = true
	local to = Vector2.new(best.x, best.z) - here
	local lv = cam.CFrame.LookVector
	local f = Vector2.new(lv.X, lv.Z)
	if f.Magnitude < 1e-3 then
		f = Vector2.new(0, -1)
	end
	f = f.Unit
	local r = Vector2.new(-f.Y, f.X)
	local ang = math.deg(math.atan2(to:Dot(r), to:Dot(f)))
	local near = bestD <= NEAR
	local t = os.clock()
	-- a slow lazy swing when far, a nervous tremble when close
	local wob = near and math.sin(t * 38) * 9 or math.sin(t * 1.7) * 4
	holder.Rotation = ang + wob
	dial.Position = near and UDim2.new(0, 18 + math.sin(t * 47) * 1.5, 0.55, math.cos(t * 53) * 1.5) or UDim2.new(0, 18, 0.55, 0)
	stroke.Color = near and BRASS:Lerp(GLOW, 0.5 + 0.5 * math.sin(t * 8)) or BRASS
	stroke.Thickness = near and 4 or 3
	dist.Text = bestD <= 0 and "here" or (math.floor(bestD) .. " studs")
end

function LC.Start()
	build()
	RunService.RenderStepped:Connect(function()
		local ok = pcall(step)
		if not ok then
			gui.Enabled = false
		end
	end)
end

return LC
