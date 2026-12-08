-- Titles (client): every player's overhead nameplate and chat color.
--  * Nameplate: the equipped title (tier color; Legendary+ shimmer, Secret cycles colors) over the player's name in the
--    game font, with a level badge. Roblox's own name tag is hidden so there is only one. A red crossed-swords
--    badge marks a player with PvP ON (attr PvPOn, 0.1.136).
--  * Chat: messages are prefixed with the title, and the name takes the title's color (TextChatService).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rarity = require(ReplicatedStorage.Shared.Modules.Rarity)
local TitleStyle = require(script.Parent.Parent.UI.TitleStyle)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)

local Titles = {}
local shown = {} -- player -> { gui, key, head, grad }
local FONT = Font.fromEnum(Enum.Font.Arcade)
local EDGE = Color3.fromRGB(24, 20, 36)

-- a title's color (and whether it shimmers / cycles)
function Titles.Look(tier)
	local r = Rarity.Get(tier or "Common")
	return r.color, (r.rank or 1) >= 5, tier == "Secret"
end

-- 0.1.266 (owner: "the name sits in the middle of the body, the body hides it"): how far above the Head part the
-- character's real top is (the voxel head cube, hair / hat blocks: VoxelAvatar), so the plate floats over it.
-- Only parts close to the head count (wings, a hammer on the back or a held weapon do not lift the plate).
local function headTop(char, head)
	local top = head.Position.Y + head.Size.Y / 2
	for _, p in ipairs(char:GetDescendants()) do
		-- arms / hands (a raised fist or the long voxel hand) would make the plate bob: only the head and what sits on it
		if p:IsA("BasePart") and p ~= head and p.Name ~= "HumanoidRootPart" and p.Transparency < 1 and not p.Name:find("Arm") and not p.Name:find("Hand") and not p:FindFirstAncestorOfClass("Tool") then
			local d = p.Position - head.Position
			if math.abs(d.X) < 2.2 and math.abs(d.Z) < 2.2 and d.Y > -1 and d.Y < 4 then
				local c, s = p.CFrame, p.Size -- the box's real half-height in world Y, whatever its rotation
				local half = (math.abs(c.RightVector.Y) * s.X + math.abs(c.UpVector.Y) * s.Y + math.abs(c.LookVector.Y) * s.Z) * 0.5
				top = math.max(top, p.Position.Y + half)
			end
		end
	end
	return top - head.Position.Y
end

-- where a player's plate sits (studs above the Head part)
local function plateOffset(pl, head)
	local char = pl.Character
	local crowned = char ~= nil and char:FindFirstChild("CouncilCrown") ~= nil -- 0.1.129: the ruler's floating crown sits above the head
	return Vector3.new(0, math.clamp(char and headTop(char, head) or 1.5, 0.6, 4.5) + (crowned and 1.4 or 0.35), 0)
end

local function make(pl, head)
	local title, tier = pl:GetAttribute("Title"), pl:GetAttribute("TitleRarity")
	local bb = Instance.new("BillboardGui")
	bb.Name = "GV_Nameplate"
	bb.Size = UDim2.fromOffset(260, title and 64 or 36)
	-- 0.1.266: SizeOffset 0.5 = the plate's BOTTOM edge sits at the offset point (it was centred there, so half of it
	-- hung down over the face and, from afar where 32 px cover more studs, the chest), just over the head / hat top
	bb.SizeOffset = Vector2.new(0, 0.5)
	bb.StudsOffsetWorldSpace = plateOffset(pl, head)
	bb.MaxDistance = 110
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	bb.ResetOnSpawn = false
	bb.Adornee = head
	if title then
		local t = Instance.new("TextLabel")
		t.Name = "Title"
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(1, 0, 0, 26)
		t.FontFace = FONT
		t.TextSize = 13
		t.Text = title
		t.Parent = bb
		local st = Instance.new("UIStroke")
		st.Color = EDGE
		st.Thickness = 2
		st.Parent = t
		TitleStyle.Apply(t, tier, pl:GetAttribute("TitleColor"))
	end
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(0, title and 26 or 0)
	row.Size = UDim2.new(1, 0, 0, 34)
	row.Parent = bb
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 5)
	list.Parent = row
	if pl:GetAttribute("WorldFirsts") then -- 0.1.101: holds a World First title
		local wf = Instance.new("TextLabel")
		wf.Size = UDim2.fromOffset(0, 20)
		wf.AutomaticSize = Enum.AutomaticSize.X
		wf.BackgroundColor3 = Color3.fromRGB(255, 200, 70)
		wf.FontFace = FONT
		wf.TextSize = 10
		wf.TextColor3 = EDGE
		wf.Text = " 1ST "
		wf.Parent = row
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 6)
		c.Parent = wf
	end
	if pl:GetAttribute("PvPOn") then -- 0.1.136: crossed swords = this player has PvP ON (PvPService)
		local mark = Instance.new("Frame")
		mark.Name = "PvPMark"
		mark.Size = UDim2.fromOffset(24, 20)
		mark.BackgroundColor3 = Color3.fromRGB(200, 48, 48)
		mark.Parent = row
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 6)
		c.Parent = mark
		local ms = Instance.new("UIStroke")
		ms.Color = EDGE
		ms.Thickness = 1.5
		ms.Parent = mark
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromOffset(18, 18)
		img.ScaleType = Enum.ScaleType.Fit
		img.Image = Icons.dual_swords or ""
		img.Parent = mark
	end
	local lv = pl:GetAttribute("Level")
	if lv then
		local badge = Instance.new("TextLabel")
		badge.Size = UDim2.fromOffset(0, 20)
		badge.AutomaticSize = Enum.AutomaticSize.X
		badge.BackgroundColor3 = EDGE
		badge.BackgroundTransparency = 0.25
		badge.FontFace = FONT
		badge.TextSize = 10
		badge.TextColor3 = Color3.fromRGB(255, 214, 90)
		badge.Text = " Lv." .. lv .. " "
		badge.Parent = row
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 6)
		c.Parent = badge
	end
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.fromOffset(0, 32)
	name.AutomaticSize = Enum.AutomaticSize.X
	name.FontFace = FONT
	name.TextSize = 17
	name.Text = pl.DisplayName
	name.TextColor3 = Color3.new(1, 1, 1)
	name.Parent = row
	if title then
		TitleStyle.Apply(name, tier, pl:GetAttribute("TitleColor")) -- the name wears the title's color too
	end
	local ns = Instance.new("UIStroke")
	ns.Color = EDGE
	ns.Thickness = 2.5
	ns.Parent = name
	bb.Parent = head
	return bb
end

local function keyOf(pl)
	return tostring(pl:GetAttribute("Title")) .. "|" .. tostring(pl:GetAttribute("TitleRarity")) .. "|" .. tostring(pl:GetAttribute("Level")) .. "|" .. tostring(pl:GetAttribute("WorldFirsts")) .. "|" .. tostring(pl:GetAttribute("TitleColor")) .. "|" .. tostring(pl.Character ~= nil and pl.Character:FindFirstChild("CouncilCrown") ~= nil) .. "|" .. tostring(pl:GetAttribute("PvPOn"))
end

function Titles.Start()
	-- chat: title prefix + name in the title's color
	pcall(function()
		TextChatService.OnIncomingMessage = function(message)
			local props = Instance.new("TextChatMessageProperties")
			local src = message.TextSource
			local pl = src and Players:GetPlayerByUserId(src.UserId)
			if pl then
				local title, tier = pl:GetAttribute("Title"), pl:GetAttribute("TitleRarity")
				if title then
					local color = pl:GetAttribute("TitleColor") or Titles.Look(tier) -- (0.1.129 council seat / ruler color)
					local hex = color:ToHex()
					props.PrefixText = string.format('<font color="#%s">[%s]</font> <font color="#%s">%s</font>', hex, title, hex, message.PrefixText)
				end
			end
			return props
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.5 then
			return
		end
		acc = 0
		for _, pl in ipairs(Players:GetPlayers()) do
			local char = pl.Character
			local head = char and char:FindFirstChild("Head")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum and hum.DisplayDistanceType ~= Enum.HumanoidDisplayDistanceType.None then
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- ours replaces Roblox's name tag
			end
			local cur = shown[pl]
			local key = keyOf(pl)
			if cur and (cur.key ~= key or not cur.gui.Parent or cur.head ~= head) then
				cur.gui:Destroy()
				shown[pl] = nil
				cur = nil
			end
			if head and not cur then
				shown[pl] = { gui = make(pl, head), key = key, head = head }
			elseif cur then
				cur.gui.StudsOffsetWorldSpace = plateOffset(pl, head) -- 0.1.266: the voxel head / hat blocks arrive after spawn
			end
		end
		for pl, cur in pairs(shown) do
			if not pl.Parent then
				cur.gui:Destroy()
				shown[pl] = nil
			end
		end
	end)
end

return Titles
