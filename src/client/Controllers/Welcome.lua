-- Welcome (client, O7, docs/Plan-Origins-v2.md sec 3.1; server Services/WelcomeService, numbers in Config/Welcome)
--  * push "WelcomeStart" { island, grudge, hunt, leader, line, ransom? }: a banner, the leader's line in a bubble and,
--    while the island holds a grudge, a card to pay it off (WelcomeRansom)
--  * push "WelcomeChoice" { model, text, seconds }: the gang is on its knees: floating ROB / RELEASE buttons over one
--    of them (a BillboardGui in your PlayerGui, so only you see and press them) -> WelcomeChoice { rob }
--  * push "WelcomeEnd": buttons + card go away
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Audio = require(script.Parent.Audio)
local NpcTalk = require(script.Parent.NpcTalk)
local UI = require(script.Parent.Parent.UI.UIKit)

local Welcome = {}
local player = Players.LocalPlayer
local T = UI.Theme
local New = UI.New
local FONT = Font.fromEnum(Enum.Font.FredokaOne)

local function req(action, payload)
	local res = Net.Request(action, payload)
	if res.msg and not res.throttled then
		UI.Toast(res.msg, res.ok and "good" or "bad")
	end
	return res
end

local buttons
local function clearButtons()
	if buttons then
		buttons:Destroy()
		buttons = nil
	end
end

local function button(parent, text, color, x, onClick)
	local b = New("TextButton", {
		Text = text, FontFace = FONT, TextSize = 22, TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = true,
		BackgroundColor3 = color, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(x, 0, 1, 0), Size = UDim2.new(0.47, 0, 0, 46), Parent = parent,
	})
	b:SetAttribute("PxKeep", true)
	New("UICorner", { CornerRadius = UDim.new(0, 10), Parent = b })
	New("UIStroke", { Color = Color3.fromRGB(30, 20, 20), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
	b.Activated:Connect(onClick)
	return b
end

-- floating ROB / RELEASE over a kneeling gang member
function Welcome.ShowChoice(model, text, seconds)
	clearButtons()
	local pg = player:FindFirstChildOfClass("PlayerGui")
	local part = model and model.Parent and (model:FindFirstChild("Head") or model.PrimaryPart or model:FindFirstChild("HumanoidRootPart"))
	if not pg or not part then
		return
	end
	local bb = New("BillboardGui", {
		Name = "WelcomeChoice", Adornee = part, Active = true, AlwaysOnTop = true, LightInfluence = 0, ResetOnSpawn = false,
		Size = UDim2.fromOffset(300, 110), StudsOffsetWorldSpace = Vector3.new(0, 5.5, 0), MaxDistance = 120, Parent = pg,
	})
	bb:SetAttribute("PxKeep", true)
	local holder = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = bb })
	holder:SetAttribute("PxKeep", true)
	local label = New("TextLabel", {
		BackgroundColor3 = Color3.fromRGB(255, 250, 238), Size = UDim2.new(1, 0, 0, 52), FontFace = FONT, TextSize = 15, TextWrapped = true,
		TextColor3 = Color3.fromRGB(50, 35, 25), Text = text or "We yield!", Parent = holder,
	})
	label:SetAttribute("PxKeep", true)
	New("UICorner", { CornerRadius = UDim.new(0, 10), Parent = label })
	New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = label })
	-- F5b (owner): a Marine answers ARREST / RELEASE instead of ROB / RELEASE
	local marine = player:GetAttribute("Faction") == "Marine"
	local function answer(rob)
		local r = req("WelcomeChoice", (rob and marine) and { arrest = true } or { rob = rob })
		if r.ok then
			Audio.Play(rob and (marine and "AnvilClang" or "Coin") or "CardChime", { volume = 0.6 })
			clearButtons()
		end
	end
	button(holder, marine and "ARREST" or "ROB", marine and T.Blue or T.Red, 0.25, function()
		answer(true)
	end)
	button(holder, "RELEASE", T.Green, 0.75, function()
		answer(false)
	end)
	local sc = New("UIScale", { Scale = 0.3, Parent = holder })
	TweenService:Create(sc, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	buttons = bb
	task.delay(tonumber(seconds) or 40, function()
		if buttons == bb then
			clearButtons()
		end
	end)
end

function Welcome.Start()
	Net.OnPush("WelcomeStart", function(d)
		local grudge = tonumber(d.grudge) or 0
		local title = "WELCOME TO " .. string.upper(tostring(d.island or "?"))
		UI.Notice(grudge > 0 and (title .. "  -  GRUDGE " .. grudge .. "/4") or title, grudge >= 3 and T.Red or T.Orange)
		Audio.Play("MobAlert", { volume = 0.8 })
		if typeof(d.leader) == "Instance" and type(d.line) == "string" then
			NpcTalk.Bubble(d.leader, d.line, 5)
		end
		if d.hunt then
			UI.Toast("The whole island is after you!", "bad")
		end
		if d.ransom then
			NpcTalk.Card({
				title = tostring(d.island) .. " remembers you",
				text = "They haven't forgotten what you took. Pay them off and the grudge is gone.",
				button = "Pay " .. UI.CurrencyIcon .. " " .. UI.Format(d.ransom),
				seconds = 14,
				onYes = function()
					req("WelcomeRansom")
				end,
			})
		end
	end)
	Net.OnPush("WelcomeChoice", function(d)
		if typeof(d.model) == "Instance" then
			Welcome.ShowChoice(d.model, d.text, d.seconds)
		end
	end)
	Net.OnPush("WelcomeEnd", function()
		clearButtons()
		NpcTalk.CloseCard()
	end)
end

return Welcome
