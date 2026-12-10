-- Tilt (GUI v2 phase D, 0.1.310-remake; docs/Plan-UI-v2.md sec 4a): the main menu windows lean in 3D like the camera.
-- A ScreenGui cannot be drawn in perspective, so a tilted window's Frame moves into a SurfaceGui on an invisible local
-- Part parented to the camera, re-placed every frame `Tilt.DIST` studs in front of it, turned `Tilt.YAW` degrees so
-- the window's outer edge comes toward you (right-side windows: the right edge; left-side windows: the left edge).
-- The part is sized from the live FOV so the window always covers the same pixels (zoom / FOV kicks do not make it
-- breathe). The window code does not change: UI.Window builds the frame as before and calls Tilt.Attach.
-- While a tilted window is open the HUD ScreenGui hides (a ScreenGui always draws OVER SurfaceGuis, so the HUD would
-- sit on top of the window); tooltips and toasts live in their own ScreenGuis and stay. Flat (non-tilted) windows opened
-- meanwhile (confirm boxes, pickers) are parented to the overlay ScreenGui so they still show.
-- Off on touch screens, off in the offline harness (there the frame gets a "TiltLeft" / "TiltRight" marker that
-- tools/ui_render.luau turns into a CSS perspective), and off with Settings -> Interface -> Tilted Menus.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Tilt = {}
Tilt.YAW = 16 -- degrees
Tilt.DIST = 4 -- studs in front of the camera
Tilt.MARGIN = 40 -- canvas px around the window: the title plaque and the X stick out of the frame
Tilt.EDGE = 20 -- screen px between the window and the screen side

-- which windows tilt, and to which side of the screen (everything else stays flat and centred)
Tilt.SIDE = {
	Inventory = "right",
	Stats = "right",
	Skills = "right",
	Talents = "right",
	PearlShop = "right",
	Settings = "right",
	Refine = "right",
	Quests = "left",
	Crew = "left",
	Pets = "left",
	Index = "left",
	Boss = "left",
	Job = "left",
}

local active = {} -- id -> { part, sg, frame, side, scale }
local UI -- UIKit, set by Tilt.Init
local enabled = true

function Tilt.Init(uiKit)
	UI = uiKit
end

local function touch()
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function Tilt.SetEnabled(on)
	enabled = on ~= false
end

-- the side this window tilts to, or nil = flat
function Tilt.SideOf(id)
	if not enabled or touch() or not Tilt.SIDE[id] then
		return nil
	end
	return Tilt.SIDE[id]
end

function Tilt.Any()
	return next(active) ~= nil
end

local function refreshHud()
	if UI and UI.SetHudHidden then
		UI.SetHudHidden(next(active) ~= nil)
	end
end

local function place(t)
	local cam = workspace.CurrentCamera
	if not cam or not t.frame.Parent then
		return
	end
	local vp = cam.ViewportSize
	if vp.X < 10 then
		return
	end
	local scale = t.scale()
	local cw, ch = t.sg.CanvasSize.X, t.sg.CanvasSize.Y
	local wPx, hPx = cw * scale, ch * scale -- screen px the canvas covers (flat, at DIST)
	-- studs per screen px at DIST (vertical FOV)
	local spp = 2 * Tilt.DIST * math.tan(math.rad(cam.FieldOfView) / 2) / vp.Y
	t.part.Size = Vector3.new(wPx * spp, hPx * spp, 0.05)
	-- the window turns on its NEAR edge (the one at the screen side): that edge stays at DIST, full size, EDGE px from
	-- the side (the empty canvas margin hangs past it); the far edge recedes and gets smaller, so a wide window never
	-- grows off the screen. Vertically a little under the middle.
	local m = Tilt.MARGIN * scale
	local nearX = t.side == "left" and (Tilt.EDGE - m) or (vp.X - Tilt.EDGE + m)
	local ray = cam:ViewportPointToRay(nearX, vp.Y * 0.53)
	local look = cam.CFrame.LookVector
	local pNear = ray.Origin + ray.Direction * (Tilt.DIST / math.max(0.05, ray.Direction:Dot(look)))
	local yaw = math.rad(t.side == "left" and Tilt.YAW or -Tilt.YAW)
	local dir = t.side == "left" and 1 or -1
	t.part.CFrame = CFrame.new(pNear) * (cam.CFrame - cam.CFrame.Position) * CFrame.Angles(0, yaw, 0) * CFrame.new(dir * wPx * spp / 2, 0, 0)
end

RunService.RenderStepped:Connect(function()
	for id, t in pairs(active) do
		if not t.frame.Parent then
			active[id] = nil
			pcall(function()
				t.part:Destroy()
				t.sg:Destroy()
			end)
			refreshHud()
		else
			place(t)
		end
	end
end)

-- move a finished UI.Window frame into its own tilted SurfaceGui. `scale` returns the UI scale (UIKit rootScale)
-- so the window matches the flat ones. Returns the rest position for the open animation, or nil (not tilted).
function Tilt.Attach(id, frame, side, scale)
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local size = frame.Size
	local w, h = size.X.Offset, size.Y.Offset
	if w < 10 or h < 10 then
		return nil
	end
	local part = Instance.new("Part")
	part.Name = "GVTiltWin_" .. id
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true -- (the SurfaceGui's clicks are found by a ray on its part)
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 0.05)
	part.Parent = cam
	local sg = Instance.new("SurfaceGui")
	sg.Name = "GVTilt_" .. id
	sg.Adornee = part
	sg.Face = Enum.NormalId.Back -- (+Z: the face toward the camera)
	sg.AlwaysOnTop = true
	sg.LightInfluence = 0
	sg.Brightness = 1
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(w + 2 * Tilt.MARGIN, h + 2 * Tilt.MARGIN)
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.ResetOnSpawn = false
	sg.ClipsDescendants = false
	sg:SetAttribute("UIWin", true)
	sg.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	frame.Parent = sg
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame:SetAttribute("Tilted", side)
	local t = { part = part, sg = sg, frame = frame, side = side, scale = scale }
	active[id] = t
	place(t)
	refreshHud()
	return UDim2.fromScale(0.5, 0.5)
end

-- the window on top draws over the other tilted ones (AlwaysOnTop SurfaceGuis sort by ZOffset)
function Tilt.Order(id, z)
	local t = active[id]
	if t then
		t.sg.ZOffset = z
	end
end

return Tilt
