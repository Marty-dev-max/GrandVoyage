-- Crosshair (client, v0.24.6, owner): in manual mode with Shift Lock, a pixel-art "^" (a mountain peak: a triangle
-- with no bottom edge) sits at the screen center instead of Roblox's cursor. Skills and swings aim through it
-- (Combat.AimInfo uses the screen center while the mouse is locked).
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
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
	-- with Shift Lock). Hidden while a window / the Backpack is open (the normal cursor comes back).
	-- 0.1.211 (owner's reference, "not too big"): a thin ring with a dot in the middle. The ring tightens while the
	-- band stretches (RING_MAX -> RING_MIN px across) and turns gold when fully drawn; a soft dark rim keeps it
	-- readable on bright sand and at night alike.
	local RING_MAX, RING_MIN = 22, 12
	local DARK, WHITE, GOLD = Color3.fromRGB(12, 10, 20), Color3.new(1, 1, 1), Color3.fromRGB(255, 214, 80)
	local sling = Instance.new("Frame")
	sling.AnchorPoint = Vector2.new(0.5, 0.5)
	sling.Size = UDim2.fromOffset(2, 2)
	sling.BackgroundTransparency = 1
	sling.Visible = false
	sling.Parent = gui
	local function circle(size, z)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.fromOffset(size, size)
		f.BorderSizePixel = 0
		f.ZIndex = z
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = f
		f.Parent = sling
		return f
	end
	local function ring(z, thick, color, transp)
		local f = circle(RING_MAX, z)
		f.BackgroundTransparency = 1
		local s = Instance.new("UIStroke")
		s.Thickness = thick
		s.Color = color
		s.Transparency = transp
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = f
		return f, s
	end
	local rimO = ring(1, 3.5, DARK, 0.45) -- the dark rim under the white line
	local rimW, rimStroke = ring(2, 1.5, WHITE, 0)
	local dotO = circle(6, 1)
	dotO.BackgroundColor3 = DARK
	dotO.BackgroundTransparency = 0.45
	local dot = circle(3, 2)
	dot.BackgroundColor3 = WHITE
	local SlingCharge = require(script.Parent.SlingCharge)
	local UI = require(script.Parent.Parent.UI.UIKit)
	local Backpack = require(script.Parent.Parent.UI.Backpack)
	local shown, slingOn = false, false
	RunService.RenderStepped:Connect(function()
		local locked = UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		-- 0.1.216: touch screens have no pointer: the ring shows only while a finger / the attack button stretches the
		-- band, at its aim (0.1.217: asked of SlingCharge, not guessed from MouseEnabled: phones in Studio's simulator
		-- and touch laptops have both)
		local touchSling = SlingCharge.TouchAiming()
		local wantSling = touchSling or (UserInputService.MouseEnabled and SlingCharge.Ready() and not UI.AnyOpen() and not Backpack.IsOpen())
		local want = (not State.auto and locked) or wantSling
		if want ~= shown or wantSling ~= slingOn then
			shown, slingOn = want, wantSling
			gui.Enabled = want
			holder.Visible = not wantSling
			sling.Visible = wantSling
			UserInputService.MouseIconEnabled = not want
		end
		if wantSling then
			local m
			if touchSling then
				-- the touch aim is in screen space without the top bar; this gui ignores the inset
				local a = SlingCharge.Aim()
				local cam = workspace.CurrentCamera
				m = a and (a + GuiService:GetGuiInset()) or (cam and cam.ViewportSize / 2) or Vector2.zero
			else
				m = UserInputService:GetMouseLocation()
			end
			sling.Position = UDim2.fromOffset(m.X, m.Y)
			local c = SlingCharge.Charge()
			local d = math.floor(RING_MAX - (RING_MAX - RING_MIN) * c * (2 - c) + 0.5)
			rimO.Size = UDim2.fromOffset(d, d)
			rimW.Size = rimO.Size
			local col = c >= 1 and GOLD or WHITE
			rimStroke.Color = col
			dot.BackgroundColor3 = col
		end
	end)
end

return Crosshair
