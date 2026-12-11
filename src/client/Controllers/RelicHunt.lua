-- RelicHunt (0.1.397-remake): the client side of Services/HuntService (rules: Config/Origins RelicSeeker.hunt).
--   * push "HuntSpotted" { by, heat }: a red notice "SPOTTED!", an alarm (MobAlert + a low bell) and a red screen
--     pulse. The hunter itself gets the "!" over its head and shouts (MonsterService Provoke / MobBrain).
--   * player attribute Spotted (server time it ends): a HUD tag top-centre "SPOTTED BY THE MARINES" + "break line
--     of sight", pulsing while it lasts.
--   * push "HuntLost": a toast (lost them / safe here).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Audio = require(script.Parent.Audio)
local UI = require(script.Parent.Parent.UI.UIKit)

local RelicHunt = {}
local player = Players.LocalPlayer
local T = UI.Theme
local New = UI.New
local RED = Color3.fromRGB(255, 85, 70) -- 0.1.422: brighter, the tag title read dim on its dark plate

local tag, title, sub, flash

local function build()
	tag = New("Frame", {
		Name = "HuntTag",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 96),
		Size = UDim2.fromOffset(360, 52),
		Visible = false,
		Parent = UI.Root,
	})
	UI.CubeFrame(tag, { fill = Color3.fromRGB(40, 8, 8), alpha = 0.15 })
	title = UI.Text(tag, "SPOTTED BY THE MARINES", 16, RED, "Display", {
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	sub = UI.Text(tag, "Break their line of sight", 12, T.Text, "Body", {
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, 0, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	flash = New("Frame", {
		Name = "HuntFlash",
		BackgroundColor3 = RED,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Parent = UI.Root,
	})
	New("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.18, 1),
			NumberSequenceKeypoint.new(0.82, 1),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = flash,
	})
end

local function pulse()
	flash.BackgroundTransparency = 0.55
	TweenService:Create(flash, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end

function RelicHunt.Start()
	build()
	Net.OnPush("HuntSpotted", function(d)
		local by = d and d.by
		UI.Notice("SPOTTED!  " .. string.upper(by and tostring(by) or "The Marines") .. " IS AFTER YOU", RED)
		Audio.Play("MobAlert", { volume = 0.9 })
		task.delay(0.15, function()
			Audio.Play("Bell", { volume = 0.7, pitch = 0.8 })
		end)
		pulse()
	end)
	Net.OnPush("HuntLost", function(d)
		if d and (d.safe == "safe" or d.safe == "home") then
			UI.Toast("Safe here: the Marines will not follow you in.", "good")
		elseif d and d.safe == "pardoned" then
			UI.Toast("The Marines have stopped hunting you.", "good")
		else
			UI.Toast("The Marines lost your trail.", "good")
		end
	end)
	local shown = false
	RunService.Heartbeat:Connect(function()
		local untilT = player:GetAttribute("Spotted")
		local left = untilT and (untilT - workspace:GetServerTimeNow()) or 0
		local on = left > 0
		if on ~= shown then
			shown = on
			tag.Visible = on
			if on then
				UI.Pop(tag, 0.7)
			end
		end
		if on then
			local heat = player:GetAttribute("Hunted")
			sub.Text = "Break their line of sight" .. (heat and ("  -  " .. string.upper(heat)) or "")
			title.TextTransparency = 0.12 + 0.12 * math.sin(os.clock() * 8)
		end
	end)
end

return RelicHunt
