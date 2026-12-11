-- EchoConch (client, U5 Legends, docs/Plan-Legends.md sec 5 + sec 9 #4): the talking shell with a crab inside.
-- Used from the BASIC skill set while you carry the item (Config/Classes EchoConch); server Services/EchoConchService.
--  * owner: the conch REPLACES the chat. While you carry one, Roblox's chat window and input bar are hidden
--    (Config/EchoConch HideChat); you talk only through this window, one sailor at a time (type the name), no channels
--  * Talk tab: sailors on this sea who carry a conch (tap = call them, BLOCK = no more calls from them), the thread with
--    the one you are calling, a line to type in + SEND (the server filters it for the receiver)
--  * Shop tab: the General Store delivered anywhere (+10%, not right after being hit); 0.1.430: townsfolk Hated = the
--    Black Market instead (pricier, cargo gull)
--  * Haven tab (O5, 0.1.298, attribute ConchHaven): the Black Market of Rumhold by cargo gull (+15%, Pirates price,
--    not in Marine harbors); FX "GullDrop" = the gull flies over and drops the parcel
--  * a call comes in: a ring, the shell on your shoulder shakes and glows, the message pops up beside it (only you see
--    it; tap it to answer). Other players nearby just see the shell glow (FX "ConchRing").
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local ItemDB = require(Shared.Modules.ItemDB)
local Cfg = require(Shared.Config.EchoConch)
local FactionShops = require(Shared.Config.FactionShops)
local State = require(script.Parent.Parent.State)
local Audio = require(script.Parent.Audio)
local UI = require(script.Parent.Parent.UI.UIKit)

local EchoConch = {}
local player = Players.LocalPlayer
local T = UI.Theme
local New = UI.New

local tab = "Talk"
local target = "" -- the name you are calling
local thread = {} -- { mine = bool, who = display, name = login, text }
local MAX_LINES = 40
local win
local render -- (set below)

local function req(action, payload)
	local res = Net.Request(action, payload)
	if res.msg and not res.throttled then
		UI.Toast(res.msg, res.ok and "good" or "bad")
	end
	return res
end

local function push(line)
	table.insert(thread, line)
	while #thread > MAX_LINES do
		table.remove(thread, 1)
	end
end

-- ===== chat window off while you carry a conch (the conch replaces it) =====
local function applyChat()
	if not Cfg.HideChat then
		return
	end
	local on = not player:GetAttribute("HasConch")
	pcall(function()
		local w = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		local b = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
		if w then
			w.Enabled = on
		end
		if b then
			b.Enabled = on
		end
	end)
end

-- ===== the shell on a shoulder: shake + glow =====
local function shellOf(char)
	local m = char and char:FindFirstChild("EchoConchModel")
	return m and m:FindFirstChild("Shell")
end

local function ring(char, shake)
	local shell = shellOf(char)
	if not shell then
		return
	end
	local glow = shell:FindFirstChild("Glow")
	if glow then
		glow.Brightness = 3
		TweenService:Create(glow, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = 0 }):Play()
	end
	local model = shell.Parent
	local hl = Instance.new("Highlight")
	hl.FillColor = Color3.fromRGB(255, 190, 200)
	hl.OutlineColor = Color3.fromRGB(255, 240, 200)
	hl.FillTransparency = 0.35
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	TweenService:Create(hl, TweenInfo.new(1.6), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	task.delay(1.7, function()
		hl:Destroy()
	end)
	local weld = shake and shell:FindFirstChild("ConchWeld")
	if weld then
		task.spawn(function()
			local c0 = weld.C0
			for i = 1, 14 do
				if not weld.Parent then
					return
				end
				local k = 1 - i / 14
				weld.C0 = c0 * CFrame.Angles(0, 0, math.rad(((i % 2) * 2 - 1) * 22 * k)) * CFrame.new(0, 0.06 * k, 0)
				task.wait(0.05)
			end
			weld.C0 = c0
		end)
	end
end

-- the message pops up beside the shell (a BillboardGui in YOUR PlayerGui: nobody else sees it); tap = answer
local bubble
local function showBubble(msg)
	if bubble then
		bubble:Destroy()
		bubble = nil
	end
	local shell = shellOf(player.Character)
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not shell or not pg then
		return
	end
	local bb = New("BillboardGui", {
		Name = "ConchBubble", Adornee = shell, AlwaysOnTop = true, Active = true, LightInfluence = 0,
		Size = UDim2.fromOffset(260, 74), StudsOffset = Vector3.new(2.6, 1.2, 0), MaxDistance = 80, ResetOnSpawn = false, Parent = pg,
	})
	local b = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(255, 244, 232), Size = UDim2.fromScale(1, 1), Parent = bb })
	UI.Corner(b, 12)
	UI.Stroke(b, Color3.fromRGB(200, 140, 110), 2)
	UI.Text(b, msg.from, 14, Color3.fromRGB(190, 80, 70), "Bold", { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 18), TextWrapped = false })
	UI.Text(b, msg.text, 13, Color3.fromRGB(60, 40, 30), "Semi", { Position = UDim2.fromOffset(10, 26), Size = UDim2.new(1, -20, 1, -32), TextYAlignment = Enum.TextYAlignment.Top })
	local scale = New("UIScale", { Scale = 0.3, Parent = b })
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	b.Activated:Connect(function()
		target = msg.name
		tab = "Talk"
		EchoConch.Open()
	end)
	bubble = bb
	task.delay(7, function()
		if bubble == bb then
			TweenService:Create(scale, TweenInfo.new(0.25), { Scale = 0 }):Play()
			task.wait(0.3)
			bb:Destroy()
			if bubble == bb then
				bubble = nil
			end
		end
	end)
end

-- ===== the window =====
local function unitPrice(def)
	local pm = player:GetAttribute("ShopMult") or 1
	return math.max(1, math.ceil(math.ceil((def.price or 0) * Cfg.ExtraPrice) * pm))
end

local function renderTalk(body)
	local left = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.36, -6, 1, 0), Parent = body })
	UI.Text(left, "ON THIS SEA", 16, T.Gold, "Display", { Size = UDim2.new(1, 0, 0, 22), TextWrapped = false })
	local list = UI.Scroll(left, UDim2.new(1, 0, 1, -28))
	list.Position = UDim2.fromOffset(0, 28)
	UI.List(list, nil, 6)
	local res = Net.Request("ConchWho")
	local who = res.ok and res.data or {}
	if #who == 0 then
		UI.Text(list, "Nobody else carries a conch right now.", 14, T.TextSoft, "Semi", { Size = UDim2.new(1, -8, 0, 60) })
	end
	local blocked = State.profile and State.profile.conchBlocked or {}
	for i, w in ipairs(who) do
		local row = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 40), LayoutOrder = i, Parent = list })
		local isBlocked = blocked[tostring(w.id)] == true
		UI.Button(row, w.display, string.lower(w.name) == string.lower(target) and T.Orange or T.Ocean, UDim2.new(1, -76, 1, 0), function()
			target = w.name
			render()
		end)
		local _, h = UI.Button(row, isBlocked and "UNBLK" or "BLOCK", isBlocked and T.Green or T.Red, UDim2.fromOffset(70, 40), function()
			local r = req("ConchBlock", { userId = w.id })
			if r.ok and State.profile then
				State.profile.conchBlocked = State.profile.conchBlocked or {}
				State.profile.conchBlocked[tostring(w.id)] = r.data and r.data.blocked or nil
			end
			render()
		end)
		h.AnchorPoint = Vector2.new(1, 0)
		h.Position = UDim2.fromScale(1, 0)
	end

	local right = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.64, -6, 1, 0), Parent = body })
	local toBox = New("TextBox", { Size = UDim2.new(1, 0, 0, 38), PlaceholderText = "Who? (type their name)", Text = target, ClearTextOnFocus = false, FontFace = UI.Fonts.Bold, TextSize = 18, TextColor3 = T.Gold, PlaceholderColor3 = T.TextSoft, BackgroundColor3 = T.PanelDeep, Parent = right })
	UI.Corner(toBox, 8)
	UI.Stroke(toBox, T.Edge, 2)
	toBox.FocusLost:Connect(function()
		target = toBox.Text
	end)
	local log = UI.Scroll(right, UDim2.new(1, 0, 1, -100))
	log.Position = UDim2.fromOffset(0, 44)
	UI.List(log, nil, 4)
	local n = 0
	for _, line in ipairs(thread) do
		if line.mine or string.lower(line.name) == string.lower(target) or target == "" then
			n += 1
			UI.Text(log, (line.mine and ("you > " .. line.who) or line.who) .. ": " .. line.text, 15, line.mine and T.Text or Color3.fromRGB(255, 200, 190), "Semi", {
				Size = UDim2.new(1, -10, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = n,
			})
		end
	end
	if n == 0 then
		UI.Text(log, "Pick a sailor or type a name, then speak into the shell.", 14, T.TextSoft, "Semi", { Size = UDim2.new(1, -10, 0, 40) })
	end
	task.defer(function()
		log.CanvasPosition = Vector2.new(0, math.huge)
	end)
	local bottom = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 46), Parent = right })
	local box = New("TextBox", { Size = UDim2.new(1, -120, 1, 0), PlaceholderText = "Say something (" .. Cfg.MaxLength .. " letters)", Text = "", ClearTextOnFocus = false, TextWrapped = true, FontFace = UI.Fonts.Bold, TextSize = 16, TextColor3 = T.Text, PlaceholderColor3 = T.TextSoft, BackgroundColor3 = T.PanelDeep, Parent = bottom })
	UI.Corner(box, 8)
	UI.Stroke(box, T.Edge, 2)
	local function send()
		target = toBox.Text
		if target == "" or box.Text == "" then
			UI.Toast("Type a name and a message", "bad")
			return
		end
		local r = req("ConchSend", { to = target, text = string.sub(box.Text, 1, Cfg.MaxLength * 4) })
		if r.ok and r.data then
			target = r.data.name
			push({ mine = true, who = r.data.to, name = r.data.name, text = r.data.text })
			Audio.Play("CardChime", { volume = 0.4 })
			render()
		end
	end
	box.FocusLost:Connect(function(enter)
		if enter then
			send()
		end
	end)
	local _, h = UI.Button(bottom, "SEND", T.Green, UDim2.fromOffset(112, 46), send)
	h.AnchorPoint = Vector2.new(1, 0)
	h.Position = UDim2.fromScale(1, 0)
end

local renderHaven -- (set below)

-- 0.1.430 (owner): the SHOP tab rings the General Store (its whole stock); when the townsfolk refuse you
-- (Config/EchoConch LineOf) it rings the Black Market instead, pricier, by cargo gull
local function renderShop(body)
	if Cfg.LineOf(player:GetAttribute("RepTier_Town") or 0) == "BlackMarket" then
		renderHaven(body, true)
		return
	end
	UI.Text(body, "The crab rings the General Store: +" .. math.floor((Cfg.ExtraPrice - 1) * 100 + 0.5) .. "% on the store price, delivered at once, anywhere. Not in the middle of a fight.", 14, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 36) })
	local list = UI.Scroll(body, UDim2.new(1, 0, 1, -42))
	list.Position = UDim2.fromOffset(0, 42)
	UI.List(list, nil, 6)
	for i, id in ipairs(ItemDB.Shop) do
		local def = ItemDB.Get(id)
		if def then
			local row = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, -10, 0, 54), LayoutOrder = i, Parent = list })
			UI.Corner(row, 10)
			local icon = UI.ItemIconId(def)
			if icon then
				New("ImageLabel", { BackgroundTransparency = 1, Image = icon, ScaleType = Enum.ScaleType.Fit, Position = UDim2.fromOffset(6, 3), Size = UDim2.fromOffset(48, 48), Parent = row })
			end
			UI.Text(row, def.name, 17, T.Text, "Bold", { Position = UDim2.fromOffset(62, 4), Size = UDim2.new(0.5, -62, 0, 24), TextWrapped = false })
			UI.Text(row, def.desc or "", 12, T.TextSoft, "Semi", { Position = UDim2.fromOffset(62, 28), Size = UDim2.new(0.5, -62, 0, 22), TextWrapped = false })
			local q1, q2 = 1, 5
			if def.kind == "Ammo" then
				q1, q2 = 20, 60
			end
			local price = unitPrice(def)
			UI.Text(row, UI.CurrencyIcon .. " " .. UI.Format(price) .. " each", 15, T.Gold, "Number", { Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.new(0.2, 0, 0, 22), TextWrapped = false })
			for k, q in ipairs(def.stack and { q1, q2 } or { 1 }) do -- (gear: one at a time)
				-- 0.1.301 UI polish: the bulk buy is secondary (one green button per row, like the Shop)
				local b, h = UI.Button(row, "BUY " .. q, k == 1 and T.Green or "secondary", UDim2.fromOffset(86, 40), function()
					local r = req("ConchShop", { id = id, qty = q })
					if r.ok then
						Audio.Play("Purchase")
					end
				end)
				UI.ButtonTextMax(b, 13)
				h.AnchorPoint = Vector2.new(1, 0.5)
				h.Position = UDim2.new(1, -6 - (def.stack and 2 - k or 0) * 92, 0.5, 0)
			end
		end
	end
end

-- O5 (0.1.298): the Haven line = the Black Market's stock, Pirates price + HavenExtra, delivered by a cargo gull.
-- 0.1.430: fallback = the SHOP tab of a player the townsfolk refuse (Config/EchoConch BlackExtra, no Haven line needed)
function renderHaven(body, fallback)
	local tier = player:GetAttribute("RepTier_Pirate") or 0
	local extra = fallback and Cfg.BlackExtra(player:GetAttribute("ConchHaven")) or Cfg.HavenExtra
	local head = fallback and "The townsfolk won't deliver to you, so the crab rings the Black Market: " or "Rumhold's Black Market by cargo gull: "
	UI.Text(body, head .. "+" .. math.floor((extra - 1) * 100 + 0.5) .. "% on the Black Market price, the parcel lands next to you in " .. Cfg.HavenDelay[1] .. "-" .. Cfg.HavenDelay[2] .. " s. One order every " .. Cfg.HavenCooldown .. " s, never in a fight or a Marine harbor.", 14, T.TextSoft, "Semi", { Size = UDim2.new(1, 0, 0, 40) })
	local list = UI.Scroll(body, UDim2.new(1, 0, 1, -46))
	list.Position = UDim2.fromOffset(0, 46)
	UI.List(list, nil, 6)
	if tier <= -2 then -- (FactionShops.Unit refuses Hated: say so instead of an empty list)
		UI.Text(list, "The Black Market won't deal with you either (Pirates: Hated).", 15, T.Red, "Semi", { Size = UDim2.new(1, -10, 0, 40), LayoutOrder = 0 })
	end
	for i, id in ipairs(FactionShops.Stock("BlackMarket", ItemDB.Shop)) do
		local def = ItemDB.Get(id)
		local u = def and FactionShops.Unit("BlackMarket", def, tier)
		if def and u then
			local price = math.max(1, math.ceil(u * extra))
			local row = New("Frame", { BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, -10, 0, 54), LayoutOrder = i, Parent = list })
			UI.Corner(row, 10)
			local icon = UI.ItemIconId(def)
			if icon then
				New("ImageLabel", { BackgroundTransparency = 1, Image = icon, ScaleType = Enum.ScaleType.Fit, Position = UDim2.fromOffset(6, 3), Size = UDim2.fromOffset(48, 48), Parent = row })
			end
			UI.Text(row, def.name, 17, T.Text, "Bold", { Position = UDim2.fromOffset(62, 4), Size = UDim2.new(0.5, -62, 0, 24), TextWrapped = false })
			UI.Text(row, def.desc or "", 12, T.TextSoft, "Semi", { Position = UDim2.fromOffset(62, 28), Size = UDim2.new(0.5, -62, 0, 22), TextWrapped = false })
			UI.Text(row, UI.CurrencyIcon .. " " .. UI.Format(price) .. " each", 15, T.Gold, "Number", { Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.new(0.2, 0, 0, 22), TextWrapped = false })
			local q1, q2 = 1, 5
			if def.kind == "Ammo" then
				q1, q2 = 10, 20
			end
			for k, q in ipairs(def.stack and { q1, q2 } or { 1 }) do -- (gear: one at a time)
				local _, h = UI.Button(row, "ORDER " .. q, T.Gold, UDim2.fromOffset(96, 40), function()
					-- (the fallback goes through the SHOP line: the server picks the Black Market itself)
					local r = req("ConchShop", { id = id, qty = q, line = not fallback and "Haven" or nil })
					if r.ok then
						Audio.Play("Purchase")
					end
				end)
				h.AnchorPoint = Vector2.new(1, 0.5)
				h.Position = UDim2.new(1, -6 - (def.stack and 2 - k or 0) * 102, 0.5, 0)
			end
		end
	end
end

-- O5: a cargo gull (white body, gray wings, yellow beak) glides in over a character and drops a parcel
local function gullDrop(char)
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local function block(size, color, parent)
		return New("Part", { Size = size, Color = color, Material = Enum.Material.SmoothPlastic, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = parent })
	end
	local gull = New("Model", { Name = "CargoGull", Parent = workspace })
	local body = block(Vector3.new(1.2, 1, 2.4), Color3.fromRGB(245, 245, 240), gull)
	gull.PrimaryPart = body
	local parts = {
		{ block(Vector3.new(3.2, 0.2, 1.2), Color3.fromRGB(150, 156, 170), gull), CFrame.new(-2, 0.2, 0) },
		{ block(Vector3.new(3.2, 0.2, 1.2), Color3.fromRGB(150, 156, 170), gull), CFrame.new(2, 0.2, 0) },
		{ block(Vector3.new(0.8, 0.8, 0.8), Color3.fromRGB(250, 250, 248), gull), CFrame.new(0, 0.5, -1.4) },
		{ block(Vector3.new(0.3, 0.3, 0.6), Color3.fromRGB(255, 200, 60), gull), CFrame.new(0, 0.4, -2) },
	}
	local parcel = block(Vector3.new(1.1, 1, 1.1), Color3.fromRGB(150, 105, 60), gull)
	local from = root.Position + Vector3.new(-70, 30, -40)
	local over = root.Position + Vector3.new(0, 16, 0)
	local to = root.Position + Vector3.new(70, 34, 40)
	local function place(pos, look, flap)
		local cf = CFrame.lookAt(pos, look)
		body.CFrame = cf
		for i, p in ipairs(parts) do
			local off = p[2]
			if i <= 2 then
				off = off * CFrame.Angles(0, 0, (i == 1 and 1 or -1) * flap)
			end
			p[1].CFrame = cf * off
		end
	end
	local t0 = os.clock()
	local dropped = false
	while true do
		local t = (os.clock() - t0) / 3.2
		if t >= 1 or not gull.Parent then
			break
		end
		local flap = math.sin(os.clock() * 14) * 0.45
		local pos = t < 0.5 and from:Lerp(over, t * 2) or over:Lerp(to, (t - 0.5) * 2)
		place(pos, pos + (to - from).Unit, flap)
		if not dropped then
			parcel.CFrame = body.CFrame * CFrame.new(0, -0.9, 0)
			if t >= 0.5 then
				dropped = true
				local land = root.Position + Vector3.new(2, -2.4, 2)
				TweenService:Create(parcel, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(land) }):Play()
				task.delay(2.2, function()
					TweenService:Create(parcel, TweenInfo.new(0.6), { Transparency = 1 }):Play()
				end)
			end
		end
		task.wait()
	end
	task.delay(3.2, function()
		gull:Destroy()
	end)
	for _, p in ipairs(parts) do
		p[1].Transparency = 1
	end
	body.Transparency = 1
end

render = function()
	if not EchoConch.IsOpen() then
		return
	end
	for _, c in ipairs(win.body:GetChildren()) do
		c:Destroy()
	end
	local black = Cfg.LineOf(player:GetAttribute("RepTier_Town") or 0) == "BlackMarket" -- 0.1.430
	local tabs = { { "Talk", "", "Talk", T.Ocean }, { "Shop", "", black and "Black Market" or "Shop", black and T.Red or T.Green, black and Color3.fromRGB(165, 22, 22) or nil } }
	if player:GetAttribute("ConchHaven") then
		table.insert(tabs, { "Haven", "", "Haven", T.Red })
	elseif tab == "Haven" then
		tab = "Shop"
	end
	UI.TabBar(win.body, tabs, tab, function(id)
		tab = id
		render()
	end)
	local page = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -50), Parent = win.body })
	if tab == "Shop" then
		renderShop(page)
	elseif tab == "Haven" then
		renderHaven(page)
	else
		renderTalk(page)
	end
end

function EchoConch.IsOpen()
	return UI.IsOpen("EchoConch") and win ~= nil
end

function EchoConch.Open(which)
	tab = which or tab
	win = UI.Window("EchoConch", "Echo Conch", UDim2.fromOffset(760, 560), T.Ocean, "crabshell")
	render()
end

function EchoConch.Close()
	UI.CloseWindow("EchoConch")
	win = nil
end

function EchoConch.Toggle()
	if EchoConch.IsOpen() then
		EchoConch.Close()
	else
		EchoConch.Open()
	end
	return true
end

function EchoConch.Start()
	player:GetAttributeChangedSignal("HasConch"):Connect(applyChat)
	applyChat()
	Net.OnPush("ConchMsg", function(msg)
		if type(msg.text) ~= "string" then
			return
		end
		msg.from = tostring(msg.from or "?")
		msg.name = tostring(msg.name or msg.from)
		push({ mine = false, who = msg.from, name = msg.name, text = msg.text })
		Audio.Play("Bell", { volume = 0.7 })
		task.delay(0.25, Audio.Play, "CardChime")
		ring(player.Character, true)
		showBubble(msg)
		if EchoConch.IsOpen() and tab == "Talk" then
			if target == "" then
				target = msg.name
			end
			render()
		end
	end)
	Net.OnFX(function(kind, data)
		if kind == "ConchRing" and type(data) == "table" and data.char and data.char ~= player.Character then
			ring(data.char, true) -- someone else's shell rings: you only see it glow and shake
		elseif kind == "GullDrop" and type(data) == "table" and data.char then
			task.spawn(gullDrop, data.char) -- O5: a Haven parcel arrives
		end
	end)
end

return EchoConch
