-- Crosshair (client, v0.24.6, owner): in manual mode with Shift Lock, a pixel-art "^" (a mountain peak: a triangle
-- with no bottom edge) sits at the screen center instead of Roblox's cursor. Skills and swings aim through it
-- (Combat.AimInfo uses the screen center while the mouse is locked).
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local State = require(script.Parent.Parent.State)

local Crosshair = {}
local PX = 2 -- v0.25.8 (owner): smaller (was 4) -- one pixel of the sprite, in screen pixels
local SHAPE = {
	"...X...",
	"..X.X..",
	".X...X.",
	"X.....X",
}

function Crosshair.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Crosshair"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui:SetAttribute("PxKeep", true)
	local w, h = #SHAPE[1], #SHAPE
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(w * PX, h * PX)
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	-- dark outline first (each pixel grown by 1 on every side), then the white pixels on top
	for pass = 1, 2 do
		for y, row in ipairs(SHAPE) do
			for x = 1, w do
				if string.sub(row, x, x) == "X" then
					local f = Instance.new("Frame")
					f.BorderSizePixel = 0
					if pass == 1 then
						f.BackgroundColor3 = Color3.fromRGB(12, 10, 20)
						f.Position = UDim2.fromOffset((x - 1) * PX - 2, (y - 1) * PX - 2)
						f.Size = UDim2.fromOffset(PX + 4, PX + 4)
					else
						f.BackgroundColor3 = Color3.new(1, 1, 1)
						f.Position = UDim2.fromOffset((x - 1) * PX, (y - 1) * PX)
						f.Size = UDim2.fromOffset(PX, PX)
						f.ZIndex = 2
					end
					f.Parent = holder
				end
			end
		end
	end
	-- 0.1.209 (owner): with a slingshot in hand the pointer IS a crosshair (it follows the mouse; the screen center
	-- with Shift Lock): four pixel arms around a dot that close in while the band stretches, gold when fully drawn,
	-- and a thin charge bar under it. Hidden while a window / the Backpack is open (the normal cursor comes back).
	local sling = Instance.new("Frame")
	sling.AnchorPoint = Vector2.new(0.5, 0.5)
	sling.Size = UDim2.fromOffset(2, 2)
	sling.BackgroundTransparency = 1
	sling.Visible = false
	sling.Parent = gui
	local function pixel(parent, color, z)
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color
		f.ZIndex = z
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Parent = parent
		return f
	end
	local DARK, WHITE, GOLD = Color3.fromRGB(12, 10, 20), Color3.new(1, 1, 1), Color3.fromRGB(255, 214, 80)
	local dotO, dot = pixel(sling, DARK, 1), pixel(sling, WHITE, 2)
	dotO.Size, dot.Size = UDim2.fromOffset(PX * 2 + 4, PX * 2 + 4), UDim2.fromOffset(PX * 2, PX * 2)
	dotO.Position, dot.Position = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	local arms = {}
	for _, d in ipairs({ Vector2.new(1, 0), Vector2.new(-1, 0), Vector2.new(0, 1), Vector2.new(0, -1) }) do
		local len, thick = PX * 3, PX
		local sz = d.X ~= 0 and Vector2.new(len, thick) or Vector2.new(thick, len)
		local o, w = pixel(sling, DARK, 1), pixel(sling, WHITE, 2)
		o.Size, w.Size = UDim2.fromOffset(sz.X + 4, sz.Y + 4), UDim2.fromOffset(sz.X, sz.Y)
		table.insert(arms, { d = d, o = o, w = w, len = len })
	end
	local barO = pixel(sling, DARK, 1)
	barO.Size = UDim2.fromOffset(30, 6)
	barO.Position = UDim2.new(0.5, 0, 0.5, 26)
	local bar = Instance.new("Frame")
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = WHITE
	bar.Position = UDim2.fromOffset(2, 2)
	bar.Size = UDim2.fromOffset(0, 2)
	bar.ZIndex = 2
	bar.Parent = barO
	local SlingCharge = require(script.Parent.SlingCharge)
	local UI = require(script.Parent.Parent.UI.UIKit)
	local Backpack = require(script.Parent.Parent.UI.Backpack)
	local shown, slingOn = false, false
	RunService.RenderStepped:Connect(function()
		local locked = UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		local wantSling = UserInputService.MouseEnabled and SlingCharge.Ready() and not UI.AnyOpen() and not Backpack.IsOpen()
		local want = (not State.auto and locked) or wantSling
		if want ~= shown or wantSling ~= slingOn then
			shown, slingOn = want, wantSling
			gui.Enabled = want
			holder.Visible = not wantSling
			sling.Visible = wantSling
			UserInputService.MouseIconEnabled = not want
		end
		if wantSling then
			local m = UserInputService:GetMouseLocation()
			sling.Position = UDim2.fromOffset(m.X, m.Y)
			local c = SlingCharge.Charge()
			local charging = SlingCharge.Charging()
			local gap = 14 - 9 * c -- the arms close in as the band tightens
			local col = c >= 1 and GOLD or WHITE
			for _, a in ipairs(arms) do
				local p = a.d * (gap + a.len / 2)
				a.o.Position = UDim2.new(0.5, p.X, 0.5, p.Y)
				a.w.Position = a.o.Position
				a.w.BackgroundColor3 = col
			end
			dot.BackgroundColor3 = col
			barO.Visible = charging
			bar.Size = UDim2.fromOffset(math.floor(26 * c + 0.5), 2)
			bar.BackgroundColor3 = col
		end
	end)
end

return Crosshair
