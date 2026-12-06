-- MobLife (client, U6 Legends, docs/Plan-Legends.md sec 6): what living monsters look like up close.
--  * FX "MobTalk" { model, text }: a speech bubble over the monster for a few seconds (camp chatter, "COMING!")
--  * FX "MobWhistle" { model, t }: the alarm: a red "WHISTLE!" bubble, the alert sting + a high bell
--  * model attribute Routine = "sleep" (server Services/MobLife): a slow "z Z z" over sleeping camp members nearby
-- Every bubble is a BillboardGui in your own PlayerGui, adorned to the monster (nothing is added to the model).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Audio = require(script.Parent.Audio)

local MobLife = {}
local player = Players.LocalPlayer
local FONT = Font.fromEnum(Enum.Font.FredokaOne)

local holder
local function gui()
	if holder and holder.Parent then
		return holder
	end
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return nil
	end
	holder = Instance.new("Folder")
	holder.Name = "MobLifeBubbles"
	holder.Parent = pg
	return holder
end

local function headOf(model)
	return model:FindFirstChild("Head") or model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
end

local function topOf(model, part)
	local ok, size = pcall(function()
		return model:GetExtentsSize()
	end)
	local h = ok and size.Y or 6
	return math.max(1.5, (model:GetPivot().Position.Y + h / 2) - part.Position.Y + 1.6)
end

local bubbles = {} -- model -> billboard (one bubble per monster)
local function bubble(model, text, color, seconds, big)
	local parent = gui()
	local part = model and model.Parent and headOf(model)
	if not parent or not part then
		return
	end
	if bubbles[model] then
		bubbles[model]:Destroy()
	end
	local w = math.clamp(utf8.len(text) or #text, 4, 34) * (big and 11 or 8) + 24
	local bb = Instance.new("BillboardGui")
	bb:SetAttribute("PxKeep", true)
	bb.Adornee = part
	bb.AlwaysOnTop = false
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.Size = UDim2.fromOffset(w, big and 40 or 34)
	bb.StudsOffsetWorldSpace = Vector3.new(0, topOf(model, part), 0)
	local f = Instance.new("Frame")
	f:SetAttribute("PxKeep", true)
	f.BackgroundColor3 = color or Color3.fromRGB(255, 250, 238)
	f.Size = UDim2.fromScale(1, 1)
	f.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromRGB(60, 40, 30)
	s.Thickness = 2
	s.Parent = f
	local t = Instance.new("TextLabel")
	t:SetAttribute("PxKeep", true)
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, -12, 1, -6)
	t.Position = UDim2.fromOffset(6, 3)
	t.FontFace = FONT
	t.TextScaled = true
	t.TextColor3 = big and Color3.new(1, 1, 1) or Color3.fromRGB(50, 35, 25)
	t.Text = text
	t.Parent = f
	local sc = Instance.new("UIScale")
	sc.Scale = 0.2
	sc.Parent = f
	bb.Parent = parent
	bubbles[model] = bb
	TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(seconds or 3.5, function()
		if bubbles[model] == bb then
			TweenService:Create(sc, TweenInfo.new(0.2), { Scale = 0 }):Play()
			task.wait(0.22)
			bb:Destroy()
			if bubbles[model] == bb then
				bubbles[model] = nil
			end
		end
	end)
end

-- sleeping camp members near the camera: a drifting "z Z z"
local zzz = {} -- model -> billboard
local function sleepTick()
	local cam = workspace.CurrentCamera
	local folder = workspace:FindFirstChild("Monsters")
	local parent = gui()
	if not cam or not folder or not parent then
		return
	end
	local seen = {}
	local p = cam.CFrame.Position
	for _, m in ipairs(folder:GetChildren()) do
		if m:GetAttribute("Routine") == "sleep" and m:GetAttribute("AIState") ~= "fight" and not m:GetAttribute("Dead") then
			local part = headOf(m)
			if part and (part.Position - p).Magnitude < 110 then
				seen[m] = true
				if not zzz[m] then
					local bb = Instance.new("BillboardGui")
					bb:SetAttribute("PxKeep", true)
					bb.Adornee = part
					bb.LightInfluence = 0
					bb.MaxDistance = 110
					bb.Size = UDim2.fromOffset(70, 40)
					bb.StudsOffsetWorldSpace = Vector3.new(1.2, topOf(m, part), 0)
					local t = Instance.new("TextLabel")
					t:SetAttribute("PxKeep", true)
					t.BackgroundTransparency = 1
					t.Size = UDim2.fromScale(1, 1)
					t.FontFace = FONT
					t.TextScaled = true
					t.TextColor3 = Color3.fromRGB(210, 225, 255)
					t.TextStrokeTransparency = 0.4
					t.Text = "z"
					t.Parent = bb
					bb.Parent = parent
					zzz[m] = bb
				end
			end
		end
	end
	local frames = { "z", "z Z", "z Z z", "Z z" }
	local k = frames[(math.floor(os.clock() / 0.7) % #frames) + 1]
	for m, bb in pairs(zzz) do
		if not seen[m] or not m.Parent then
			bb:Destroy()
			zzz[m] = nil
		else
			local t = bb:FindFirstChildOfClass("TextLabel")
			if t then
				t.Text = k
			end
		end
	end
end

function MobLife.Start()
	Net.OnFX(function(kind, data)
		if type(data) ~= "table" or typeof(data.model) ~= "Instance" then
			return
		end
		if kind == "MobTalk" and type(data.text) == "string" then
			bubble(data.model, data.text, nil, 3.5)
		elseif kind == "MobWhistle" then
			bubble(data.model, "WHISTLE!", Color3.fromRGB(220, 60, 50), (tonumber(data.t) or 1.8) + 0.4, true)
			local part = headOf(data.model)
			local pos = part and part.Position
			Audio.Play("MobAlert", { pos = pos })
			Audio.Play("Bell", { pos = pos, pitch = 3.2, volume = 0.7 })
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.35)
			pcall(sleepTick)
		end
	end)
end

return MobLife
