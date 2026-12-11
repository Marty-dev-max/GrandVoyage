-- BountyHunt (remake R4, 0.1.54): while you hold a WANTED notice (player attribute HuntTarget = UserId, set by
-- Services/BountyService), the target is marked for you only: a red outline on their character when it is loaded
-- here, and an always-on-top tag (name + distance) that rides the server's HuntPos updates, so it shows from
-- anywhere on the sea.
-- 0.1.434 (owner): the mark is a RED PIXEL SKULL (UI.PixelGlyph "skull") over the tag; BountyHunt.Target() gives the
-- compass strip (Controllers/Readability) and the sea chart (Controllers/HeldMap) the same position for their skulls.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UI = require(script.Parent.Parent.UI.UIKit)

local BountyHunt = {}

local RED = Color3.fromRGB(255, 70, 60)
BountyHunt.RED = Color3.fromRGB(220, 40, 36)
local me = Players.LocalPlayer
local anchor, tag, hl
local last, lastName, lastId

local function clear()
	if anchor then
		anchor:Destroy()
	end
	if hl then
		hl:Destroy()
	end
	anchor, tag, hl = nil, nil, nil
	last, lastName, lastId = nil, nil, nil
end

local function build()
	anchor = Instance.new("Part")
	anchor.Name = "GVHuntMark"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	local bb = Instance.new("BillboardGui")
	bb.AlwaysOnTop = true
	bb.MaxDistance = math.huge
	bb.Size = UDim2.fromOffset(200, 74)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	bb.Parent = anchor
	UI.PixelGlyph(bb, "skull", BountyHunt.RED, { Name = "Skull", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(32, 32) })
	tag = Instance.new("TextLabel")
	tag.BackgroundTransparency = 1
	tag.Position = UDim2.fromOffset(0, 34)
	tag.Size = UDim2.new(1, 0, 1, -34)
	tag.Font = Enum.Font.Arcade
	tag.TextScaled = true
	tag.TextColor3 = RED
	tag.TextStrokeTransparency = 0.2
	tag.Parent = bb
	anchor.Parent = workspace
end

-- where your bounty target is (smoothed), and their name; nil when you hunt nobody (or have no position yet)
function BountyHunt.Target()
	if not me:GetAttribute("HuntTarget") then
		return nil
	end
	return last, lastName
end

function BountyHunt.Start()
	RunService.Heartbeat:Connect(function(dt)
		local id = me:GetAttribute("HuntTarget")
		local target = id and Players:GetPlayerByUserId(id)
		if not target then
			if anchor then
				clear()
			end
			return
		end
		if id ~= lastId then -- a new notice: do not slide the mark over from the old target
			last, lastId = nil, id
		end
		if not anchor then
			build()
		end
		local char = target.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local pos = root and root.Position or me:GetAttribute("HuntPos")
		if not pos then
			return
		end
		last = last and last:Lerp(pos, math.min(1, dt * 6)) or pos
		lastName = target.DisplayName
		anchor.CFrame = CFrame.new(last)
		if char and (not hl or hl.Adornee ~= char) then
			if hl then
				hl:Destroy()
			end
			hl = Instance.new("Highlight")
			hl.FillTransparency = 1
			hl.OutlineColor = RED
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.Adornee = char
			hl.Parent = anchor
		end
		local cam = workspace.CurrentCamera
		local d = cam and math.floor((cam.CFrame.Position - last).Magnitude) or 0
		tag.Text = "WANTED " .. string.upper(target.DisplayName) .. "  " .. d .. "m"
	end)
end

return BountyHunt
