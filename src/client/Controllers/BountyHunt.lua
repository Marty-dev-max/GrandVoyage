-- BountyHunt (remake R4, 0.1.54): while you hold a WANTED notice (player attribute HuntTarget = UserId, set by
-- Services/BountyService), the target is marked for you only: a red outline on their character when it is loaded
-- here, and an always-on-top tag (name + distance) that rides the server's HuntPos updates, so it shows from
-- anywhere on the sea.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BountyHunt = {}

local RED = Color3.fromRGB(255, 70, 60)
local me = Players.LocalPlayer
local anchor, tag, hl

local function clear()
	if anchor then
		anchor:Destroy()
	end
	if hl then
		hl:Destroy()
	end
	anchor, tag, hl = nil, nil, nil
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
	bb.Size = UDim2.fromOffset(200, 44)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
	bb.Parent = anchor
	tag = Instance.new("TextLabel")
	tag.BackgroundTransparency = 1
	tag.Size = UDim2.fromScale(1, 1)
	tag.Font = Enum.Font.Arcade
	tag.TextScaled = true
	tag.TextColor3 = RED
	tag.TextStrokeTransparency = 0.2
	tag.Parent = bb
	anchor.Parent = workspace
end

function BountyHunt.Start()
	local last
	RunService.Heartbeat:Connect(function(dt)
		local id = me:GetAttribute("HuntTarget")
		local target = id and Players:GetPlayerByUserId(id)
		if not target then
			if anchor then
				clear()
			end
			return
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
