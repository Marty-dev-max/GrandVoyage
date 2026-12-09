-- NpcTalk (client, U7 Legends, docs/Plan-Legends.md sec 7; server Services/NpcTalkService, numbers in Config/NpcTalk)
--  * push "NpcOffer" { model, id, text, button?, seconds }: the NPC calls out (speech bubble) and a small card under the
--    screen's middle offers the deal (button = NpcOfferTake, "No thanks" = NpcOfferSkip). No button = a warning only.
--  * push "NpcSay" { model, text }: a bar rumor / an Informant whisper as a bubble over the NPC (+ a toast).
--  * push "InformantView": the Informant window (Treasure Chart, decode a Treasure Map, Scenario hint / clear clue).
--  * player attribute TreasureDig "x|y|z|tier|island": a red X on that ground with a pillar of light, a marker with the
--    distance, and a hold-to-Dig prompt (TreasureDig request). FX "TreasureUp": the chest pops out of the ground.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Cfg = require(Shared.Config.NpcTalk)
local Audio = require(script.Parent.Audio)
local UI = require(script.Parent.Parent.UI.UIKit)

local NpcTalk = {}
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

local function pg()
	return player:FindFirstChildOfClass("PlayerGui")
end

-- ===== speech bubble over an NPC (wraps long lines) =====
local bubbles = {} -- model -> billboard
function NpcTalk.Bubble(model, text, seconds, color)
	local parent = pg()
	local part = model and model.Parent and (model:FindFirstChild("VoxelHead", true) or model.PrimaryPart)
	if not parent or not part or type(text) ~= "string" then
		return
	end
	if bubbles[model] then
		bubbles[model]:Destroy()
	end
	local len = utf8.len(text) or #text
	local w = math.clamp(len * 8 + 28, 120, 320)
	local lines = math.ceil(len * 8 / (w - 28))
	local h = lines * 19 + 18
	local bb = New("BillboardGui", {
		Name = "NpcBubble", Adornee = part, LightInfluence = 0, MaxDistance = 80, ResetOnSpawn = false,
		Size = UDim2.fromOffset(w, h), StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0), Parent = parent,
	})
	bb:SetAttribute("PxKeep", true)
	local f = New("Frame", { BackgroundColor3 = color or Color3.fromRGB(255, 250, 238), Size = UDim2.fromScale(1, 1), Parent = bb })
	f:SetAttribute("PxKeep", true)
	New("UICorner", { CornerRadius = UDim.new(0, 10), Parent = f })
	New("UIStroke", { Color = Color3.fromRGB(60, 40, 30), Thickness = 2, Parent = f })
	local t = New("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 1, -12), FontFace = FONT,
		TextSize = 16, TextWrapped = true, TextColor3 = Color3.fromRGB(50, 35, 25), Text = text, Parent = f,
	})
	t:SetAttribute("PxKeep", true)
	local sc = New("UIScale", { Scale = 0.2, Parent = f })
	bubbles[model] = bb
	TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(seconds or 6, function()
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

local function titleOf(model)
	local prompt = model and model:FindFirstChildWhichIsA("ProximityPrompt", true)
	return prompt and prompt.ObjectText or (model and model:GetAttribute("Role")) or "Someone"
end

-- ===== offer card =====
local card
local function closeCard()
	if card then
		local c = card
		card = nil
		TweenService:Create(c.frame, TweenInfo.new(0.2), { Position = UDim2.new(0.5, 0, 1, 40) }):Play()
		task.delay(0.22, function()
			c.gui:Destroy()
		end)
	end
end

local function showCard(d)
	closeCard()
	local parent = pg()
	if not parent then
		return
	end
	local gui = New("ScreenGui", { Name = "NpcOfferCard", ResetOnSpawn = false, DisplayOrder = 6, Parent = parent })
	local frame = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 40), Size = UDim2.fromOffset(420, d.button and 138 or 92),
		BackgroundColor3 = T.Panel, Parent = gui,
	})
	UI.Corner(frame, 12)
	UI.Stroke(frame, T.Trim, 2)
	UI.Text(frame, d.title or titleOf(d.model), 15, T.Gold, "Bold", { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 20), TextWrapped = false })
	UI.Text(frame, d.text, 15, T.Text, "Semi", { Position = UDim2.fromOffset(14, 32), Size = UDim2.new(1, -28, 0, 48), TextYAlignment = Enum.TextYAlignment.Top })
	local c = { gui = gui, frame = frame, id = d.id }
	if d.button then
		local _, yes = UI.Button(frame, d.button, T.Green, UDim2.new(0.62, -18, 0, 40), function()
			if d.onYes then -- O7 NpcTalk.Card: another deal (ransom...)
				d.onYes()
				closeCard()
				return
			end
			local r = req("NpcOfferTake", { id = d.id })
			if r.ok then
				Audio.Play("Purchase")
			end
			closeCard()
		end)
		yes.AnchorPoint = Vector2.new(0, 1)
		yes.Position = UDim2.new(0, 14, 1, -10)
		local _, no = UI.Button(frame, "No thanks", T.Grey, UDim2.new(0.38, -14, 0, 40), function()
			if not d.onYes then
				Net.Request("NpcOfferSkip")
			end
			closeCard()
		end)
		no.AnchorPoint = Vector2.new(1, 1)
		no.Position = UDim2.new(1, -14, 1, -10)
	end
	card = c
	TweenService:Create(frame, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 1, -150) }):Play()
	task.delay(tonumber(d.seconds) or Cfg.Show, function()
		if card == c then
			closeCard()
		end
	end)
end

-- O7 (Controllers/Welcome): the same card for other deals: d = { model?, title?, text, button, seconds, onYes }
function NpcTalk.Card(d)
	showCard(d)
end
function NpcTalk.CloseCard()
	closeCard()
end

-- O7 (Controllers/Welcome): the same card for other deals: d = { model?, title?, text, button, seconds, onYes }
function NpcTalk.Card(d)
	showCard(d)
end
function NpcTalk.CloseCard()
	closeCard()
end

-- ===== Informant window =====
local last
local function renderInformant(v)
	local win = UI.Window("Informant", "Informant", UDim2.fromOffset(640, 520), T.Purple, "map")
	local body = win.body
	UI.Text(body, "\"" .. (v.line or "") .. "\"", 16, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 40) })
	local list = UI.Scroll(body, UDim2.new(1, 0, 1, -48))
	list.Position = UDim2.fromOffset(0, 48)
	UI.List(list, nil, 10)

	local function row(order, title, desc, btn, color, onClick)
		local r = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, -10, 0, 78), LayoutOrder = order, Parent = list })
		UI.Corner(r, 10)
		UI.Text(r, title, 17, T.Gold, "Bold", { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -200, 0, 22), TextWrapped = false })
		UI.Text(r, desc, 13, T.TextSoft, "Semi", { Position = UDim2.fromOffset(12, 32), Size = UDim2.new(1, -200, 0, 40), TextYAlignment = Enum.TextYAlignment.Top })
		if btn then
			local _, h = UI.Button(r, btn, color, UDim2.fromOffset(176, 44), onClick)
			h.AnchorPoint = Vector2.new(1, 0.5)
			h.Position = UDim2.new(1, -10, 0.5, 0)
		end
	end

	UI.Section(list, "map", "TREASURE", T.Gold).LayoutOrder = 1
	if v.dig then
		row(2, "Your X: " .. v.dig.islandName, "A " .. v.dig.tier .. " chest waits under the red X. Follow the light, stand on it and hold DIG.", nil)
	else
		row(2, "Treasure Chart", "An X somewhere on " .. v.islandName .. ". Dig it up for a Silver chest.", UI.CurrencyIcon .. " " .. UI.Format(v.chart), T.Green, function()
			if req("InfoChart").ok then
				Audio.Play("Purchase")
			end
		end)
		row(3, "Decode a Treasure Map", "You have " .. (v.maps or 0) .. ". I'll read one for you: a Golden chest on " .. v.islandName .. ".",
			(v.maps or 0) > 0 and "DECODE" or nil, T.Orange, function()
				if req("InfoDecode").ok then
					Audio.Play("CardChime")
				end
			end)
	end
	UI.Section(list, "scroll", "WHISPERS", T.Purple).LayoutOrder = 4
	row(5, "A whisper", "Half a story about something hidden on " .. v.islandName .. ".", UI.CurrencyIcon .. " " .. UI.Format(v.hint), T.Green, function()
		req("InfoHint", { clear = false })
	end)
	row(6, "A clear clue", "What really sets it off. Costs Gems.", tostring(v.clue) .. " Gems", T.Purple, function()
		UI.Confirm("Pay " .. tostring(v.clue) .. " Gems for a clear clue?", function()
			req("InfoHint", { clear = true })
		end)
	end)
end

function NpcTalk.OpenInformant(v)
	last = v or last
	if last then
		renderInformant(last)
	end
end

-- ===== treasure X =====
local x
local function clearX()
	if x then
		x.model:Destroy()
		if x.conn then
			x.conn:Disconnect()
		end
		x = nil
	end
end

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	return p
end

local function showX()
	clearX()
	local s = player:GetAttribute("TreasureDig")
	if type(s) ~= "string" or s == "" then
		return
	end
	local px, py, pz, tier = string.match(s, "^(%-?%d+)|(%-?%d+)|(%-?%d+)|(%w+)|")
	if not px then
		return
	end
	local pos = Vector3.new(tonumber(px), tonumber(py), tonumber(pz))
	local m = Instance.new("Model")
	m.Name = "TreasureX"
	local red = Color3.fromRGB(220, 40, 40)
	local strokes = {}
	for _, a in ipairs({ 45, -45 }) do
		table.insert(strokes, part({ Name = "Stroke", Size = Vector3.new(0.9, 0.15, 6), Color = red, Material = Enum.Material.SmoothPlastic, CFrame = CFrame.new(pos + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, math.rad(a), 0), Parent = m }))
	end
	-- 0.1.130 (S2 QA): the server floors the spot's Y (grass top 15.25 -> 15), which buried the strokes up to 1 stud
	-- under the ground. Snap them onto the real top with a short ray (a 4-stud window: no tree canopies); retried
	-- from the Heartbeat below while WorldCull still has the island's ground stashed.
	local snapped = false
	local function snap()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local skip = { m }
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl.Character then
				table.insert(skip, pl.Character)
			end
		end
		params.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(pos + Vector3.new(0, 2.5, 0), Vector3.new(0, -4, 0), params)
		if not hit then
			return
		end
		snapped = true
		for i, s in ipairs(strokes) do
			s.CFrame = CFrame.new(pos.X, hit.Position.Y + 0.08, pos.Z) * CFrame.Angles(0, math.rad(i == 1 and 45 or -45), 0)
		end
	end
	snap()
	local pillar = part({ Name = "Pillar", Shape = Enum.PartType.Cylinder, Size = Vector3.new(80, 1.6, 1.6), Color = tier == "Golden" and Color3.fromRGB(255, 210, 80) or Color3.fromRGB(255, 120, 90),
		Material = Enum.Material.Neon, Transparency = 0.55, CFrame = CFrame.new(pos + Vector3.new(0, 40, 0)) * CFrame.Angles(0, 0, math.rad(90)), Parent = m })
	local anchor = part({ Name = "DigSpot", Size = Vector3.new(2, 1, 2), Transparency = 1, CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)), Parent = m })
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Dig"
	prompt.ObjectText = "Treasure"
	prompt.HoldDuration = Cfg.Informant.DigSeconds
	prompt.MaxActivationDistance = Cfg.Informant.DigRange
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	prompt.Triggered:Connect(function()
		req("TreasureDig")
	end)
	local bb = New("BillboardGui", { Name = "TreasureMark", Adornee = anchor, AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(120, 46), StudsOffset = Vector3.new(0, 6, 0), MaxDistance = 2000, Parent = anchor })
	local label = UI.Text(bb, "X", 22, Color3.fromRGB(255, 80, 70), "Display", { Size = UDim2.fromScale(1, 1), TextWrapped = false, TextStrokeTransparency = 0.3 })
	m.Parent = workspace
	x = { model = m, pos = pos }
	local acc = 0
	x.conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.3 then
			return
		end
		acc = 0
		if not snapped then
			snap()
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			label.Text = "X  " .. math.floor((root.Position - pos).Magnitude) .. "m"
		end
		pillar.Transparency = 0.5 + 0.15 * math.sin(os.clock() * 2)
	end)
end

local function treasureUp(d)
	local pos = typeof(d.pos) == "Vector3" and d.pos
	if not pos then
		return
	end
	Audio.Play("ChestOpen", { pos = pos })
	Audio.Play("Coin", { pos = pos, volume = 0.6 })
	local gold = d.tier == "Golden"
	local chest = part({ Name = "DugChest", Size = Vector3.new(3, 2, 2), Color = gold and Color3.fromRGB(150, 40, 50) or Color3.fromRGB(70, 74, 92), Material = Enum.Material.Wood, CFrame = CFrame.new(pos - Vector3.new(0, 2, 0)), Parent = workspace })
	part({ Name = "Trim", Size = Vector3.new(3.1, 0.3, 2.1), Color = gold and Color3.fromRGB(255, 200, 60) or Color3.fromRGB(205, 215, 230), Material = Enum.Material.Metal, CFrame = chest.CFrame * CFrame.new(0, 0.5, 0), Parent = chest })
	local trim = chest:FindFirstChild("Trim")
	local up = CFrame.new(pos + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, math.rad(25), 0)
	TweenService:Create(chest, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = up }):Play()
	TweenService:Create(trim, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = up * CFrame.new(0, 0.5, 0) }):Play()
	-- dirt flying out of the hole
	local att = Instance.new("Attachment")
	att.Parent = chest
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(120, 90, 60))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0.2) })
	pe.Speed = NumberRange.new(10, 18)
	pe.SpreadAngle = Vector2.new(40, 40)
	pe.Acceleration = Vector3.new(0, -40, 0)
	pe.Lifetime = NumberRange.new(0.6, 1)
	pe.Rate = 0
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Parent = att
	pe:Emit(30)
	task.delay(2.4, function()
		TweenService:Create(chest, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		TweenService:Create(trim, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		task.wait(0.6)
		chest:Destroy()
	end)
end

function NpcTalk.Start()
	Net.OnPush("NpcOffer", function(d)
		if typeof(d.model) ~= "Instance" or type(d.text) ~= "string" then
			return
		end
		NpcTalk.Bubble(d.model, d.text, 6)
		Audio.Play("CardChime", { volume = 0.35, pitch = 1.2 })
		showCard(d)
	end)
	Net.OnPush("NpcSay", function(d)
		if typeof(d.model) ~= "Instance" or type(d.text) ~= "string" then
			return
		end
		NpcTalk.Bubble(d.model, d.text, 8)
		UI.Toast(titleOf(d.model) .. ": \"" .. d.text .. "\"", "info")
	end)
	Net.OnPush("InformantView", function(v)
		NpcTalk.OpenInformant(v)
	end)
	Net.OnFX(function(kind, d)
		if kind == "TreasureUp" and type(d) == "table" then
			treasureUp(d)
		end
	end)
	player:GetAttributeChangedSignal("TreasureDig"):Connect(showX)
	showX()
end

return NpcTalk
