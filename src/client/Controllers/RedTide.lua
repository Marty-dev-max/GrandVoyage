-- RedTide (client, U3 Legends): while workspace attribute RedTide (end time, os.time) is set by VeteranService, the
-- world takes a blood-red tint (a ColorCorrection under the camera, so Atmos keeps owning Lighting) and a red moon
-- hangs in the sky. Every field monster is a Veteran meanwhile (server side).
local TweenService = game:GetService("TweenService")

local RT = {}

local cc, moon
local function camera()
	return workspace.CurrentCamera
end

local function ensure()
	local cam = camera()
	if not cam then
		return
	end
	if not cc or cc.Parent ~= cam then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "GVRedTide"
		cc.Enabled = false
		cc.Parent = cam
	end
end

local function setOn(on)
	ensure()
	if not cc then
		return
	end
	local info = TweenInfo.new(on and 4 or 3, Enum.EasingStyle.Sine)
	if on then
		cc.Enabled = true
		cc.TintColor = Color3.new(1, 1, 1)
		TweenService:Create(cc, info, { TintColor = Color3.fromRGB(255, 196, 190), Saturation = -0.12, Contrast = 0.08 }):Play()
		if not moon then
			-- a big red disc far away in the sky, toward the east
			moon = Instance.new("Part")
			moon.Name = "GVRedMoon"
			moon.Anchored, moon.CanCollide, moon.CanQuery, moon.CanTouch, moon.CastShadow = true, false, false, false, false
			moon.Shape = Enum.PartType.Cylinder
			moon.Size = Vector3.new(2, 260, 260)
			moon.Material = Enum.Material.Neon
			moon.Color = Color3.fromRGB(200, 30, 30)
			moon.Transparency = 0.1
			moon.Parent = camera()
		end
	else
		local tw = TweenService:Create(cc, info, { TintColor = Color3.new(1, 1, 1), Saturation = 0, Contrast = 0 })
		tw:Play()
		tw.Completed:Connect(function()
			if not workspace:GetAttribute("RedTide") then
				cc.Enabled = false
			end
		end)
		if moon then
			moon:Destroy()
			moon = nil
		end
	end
end

function RT.Start()
	local function refresh()
		setOn(workspace:GetAttribute("RedTide") ~= nil)
	end
	workspace:GetAttributeChangedSignal("RedTide"):Connect(refresh)
	if workspace:GetAttribute("RedTide") then
		refresh()
	end
	-- the moon follows the camera far off in the sky (never reachable)
	game:GetService("RunService").RenderStepped:Connect(function()
		local cam = camera()
		if moon and cam then
			local p = cam.CFrame.Position + Vector3.new(2400, 1300, -900)
			moon.CFrame = CFrame.lookAt(p, cam.CFrame.Position) * CFrame.Angles(0, math.rad(90), 0)
		end
	end)
end

return RT
