-- TutorialHints (C3, docs/Plan-OriginCutscenes.md 3.2; owner 8 Dec: "teach the keys in the game too").
-- While a Tutorial step is the quest (Config/Tutorial via Config/Quests, `tut`), a small card above the hotbar shows
-- the step and the keys it teaches as key caps. The caps read Controllers/Hotkeys, so a rebound key shows as rebound.
-- Touch screens get the on-screen control's name instead, and that control pulses (gold ring).
-- Later story steps keep a short key reminder (the island's fights, the mini boss, the sailing step shows the hotbar
-- key the Ship in a Bottle sits on). It also reports what the server cannot see: jumps and climbs (request "Tut").
-- 0.1.432 tutorial v2 (owner 12 Dec): step 1's moves (walk / look around / zoom) are reported and ticked one by one
-- the moment each is done (UI.PixelCheck on its cap), and a TRAINING checklist on the left shows the 7 steps with a
-- green pixel tick on every finished one (a red X flashes on Guard Up when the sparring figure's blow lands).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Quests = require(Shared.Config.Quests)
local Tutorial = require(Shared.Config.Tutorial)
local Hotbar = require(Shared.Modules.Hotbar)
local State = require(script.Parent.Parent.State)
local UI = require(script.Parent.Parent.UI.UIKit)
local Hotkeys = require(script.Parent.Hotkeys)

local TH = {}
local player = Players.LocalPlayer
local T = UI.Theme
local New = function(class, props)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	o.Parent = props.Parent
	return o
end

local BY_N = {}
for _, st in ipairs(Tutorial.Steps) do
	BY_N[st.n] = st
end

-- key reminders for the steps after the training (the island's fights, the mini boss, sailing)
local FIGHT_KEYS = {
	{ key = "Click", label = "Attack" }, { action = "Block", label = "Block / parry" }, { action = "Dash", label = "Dash" }, { action = "Skill1", label = "Skill" },
}
local FIGHT_TOUCH = { { label = "Attack button", pulse = "attack" }, { label = "BLOCK", pulse = "block" }, { label = "DASH", pulse = "dash" } }

local card, titleL, progL, row, pulseRing
local current -- { step, keys, touch }
local basicsDone = {} -- 0.1.432: step 1 moves done (server push TutBasics + reported here)
local list, listRows -- the TRAINING checklist (left edge)
local want = false -- the card has something to show (it hides while the quest dialog sits in the same spot)

local function capText(e)
	if e.action then
		local k = Hotkeys.Label(e.action)
		return k ~= "" and k or "?"
	end
	return e.key or ""
end

local function plainGlyphs(s)
	return string.match(s, "^[%w %-]+$") ~= nil -- the pixel font has letters, digits, spaces, dashes
end

-- text width estimate (explicit sizes: nested AutomaticSize frames collapsed in the renderer and overlapped)
local function textW(txt, size, font)
	return math.ceil(#txt * size * (font == "Display" and 1.0 or 0.47)) + 4
end

-- one key cap + its label; returns the frame and its width
local function addCap(parent, e, order)
	local holder = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 30), LayoutOrder = order, Parent = parent })
	local x = 0
	if e.sub then -- 0.1.432: this move gets its own tick the moment it is done
		UI.PixelCheck(holder, basicsDone[e.sub] and "ok" or "todo", 22, { Name = "Tick", Position = UDim2.fromOffset(0, 4) })
		x = 28
	end
	if not UI.IsMobile then
		local txt = capText(e)
		local font = plainGlyphs(txt) and "Display" or "Semi"
		local cw = math.max(30, textW(txt, 13, font) + 16)
		local cap = New("Frame", { BackgroundColor3 = T.Inset, Position = UDim2.fromOffset(x, 2), Size = UDim2.fromOffset(cw, 26), Parent = holder })
		UI.Corner(cap, 6)
		UI.Stroke(cap, T.Trim, 1.5)
		UI.Text(cap, txt, 13, T.Gold, font, {
			Size = UDim2.fromScale(1, 1), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center,
		})
		x += cw + 6
	end
	local label = e.label or ""
	local lw = textW(label, 14, "Semi")
	UI.Text(holder, label, 14, T.TextBody, "Semi", {
		Position = UDim2.fromOffset(x, 2), Size = UDim2.fromOffset(lw, 26), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left,
	})
	local w = x + lw
	holder.Size = UDim2.fromOffset(w, 30)
	return holder, w
end

local PAD_X, GAP = 14, 16
local TOUCH_SCALE = 1.5 -- phones shrink the whole UI; the card is the thing to read, so it grows back

local function build()
	card = New("Frame", {
		Name = "TutorialHints", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -UI.HINT_BOTTOM),
		Size = UDim2.fromOffset(200, 70), BackgroundColor3 = T.PanelDeep,
		BackgroundTransparency = 0.15, Visible = false, Parent = UI.Root,
	})
	UI.Corner(card, 10)
	UI.Stroke(card, T.Line, 1.5)
	if UI.IsMobile then
		New("UIScale", { Scale = TOUCH_SCALE, Parent = card })
	end
	UI.RegisterHint(card, 10) -- 0.1.472: the bottom-centre hint spot (the lowest one; captions / guide labels stack above)
	titleL = UI.Text(card, "", 13, T.Gold, "Display", { Position = UDim2.fromOffset(PAD_X, 8), Size = UDim2.fromOffset(100, 18), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left })
	progL = UI.Text(card, "", 13, T.Positive, "Display", { Position = UDim2.fromOffset(PAD_X, 8), Size = UDim2.fromOffset(60, 18), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left })
	row = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(PAD_X, 32), Size = UDim2.fromOffset(100, 30), Parent = card })
	-- 0.1.432: the TRAINING checklist (left edge, middle): one row per step, a pixel check box each
	list = New("Frame", {
		Name = "TrainingList", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.46, 0),
		Size = UDim2.fromOffset(212, 34 + #Tutorial.Steps * 26), Visible = false, Parent = UI.Root,
	})
	UI.CubeFrame(list)
	if UI.IsMobile then
		New("UIScale", { Scale = 1.15, Parent = list })
	end
	UI.Text(list, "TRAINING", 12, T.Gold, "Display", { Position = UDim2.fromOffset(10, 8), Size = UDim2.new(1, -20, 0, 16), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left })
	listRows = {}
	for i, st in ipairs(Tutorial.Steps) do
		local r = New("Frame", { Name = "Step" .. st.n, BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 28 + (i - 1) * 26), Size = UDim2.new(1, -16, 0, 24), Parent = list })
		local box = UI.PixelCheck(r, "todo", 20, { Position = UDim2.fromOffset(0, 2) })
		local lab = UI.Text(r, st.title, 13, T.TextBody, "Semi", { Position = UDim2.fromOffset(28, 0), Size = UDim2.new(1, -28, 1, 0), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
		listRows[st.n] = { row = r, box = box, label = lab }
	end
	-- the gold ring that pulses over a touch control
	pulseRing = New("Frame", { Name = "TutorialPulse", BackgroundTransparency = 1, Visible = false, ZIndex = 50, Parent = UI.Root })
	UI.Corner(pulseRing, 999)
	local st = UI.Stroke(pulseRing, T.Gold, 4)
	TweenService:Create(st, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.8 }):Play()
end

-- lays the caps out in one line, or one per line when the line would not fit the screen; sizes the card
local function layout(items)
	local tw = textW(titleL.Text, 13, "Display")
	local pw = progL.Text ~= "" and textW(progL.Text, 13, "Display") or 0
	titleL.Size = UDim2.fromOffset(tw, 18)
	progL.Position = UDim2.fromOffset(PAD_X + tw + 10, 8)
	progL.Size = UDim2.fromOffset(pw, 18)
	local ok, size = pcall(function()
		return UI.Root.AbsoluteSize
	end)
	local screenW = (ok and size and size.X > 0 and size.X or 1280) / UI.GetScale() / (UI.IsMobile and TOUCH_SCALE or 1)
	local maxW = math.max(240, screenW - 40 - PAD_X * 2)
	local line = 0
	for i, it in ipairs(items) do
		line += it.w + (i > 1 and GAP or 0)
	end
	local rowW, rowH
	if line <= maxW then
		local x = 0
		for _, it in ipairs(items) do
			it.f.Position = UDim2.fromOffset(x, 0)
			x += it.w + GAP
		end
		rowW, rowH = line, 30
	else
		rowW = 0
		for i, it in ipairs(items) do
			it.f.Position = UDim2.fromOffset(0, (i - 1) * 30)
			rowW = math.max(rowW, it.w)
		end
		rowH = #items * 30
	end
	row.Size = UDim2.fromOffset(rowW, rowH)
	local inner = math.max(rowW, tw + (pw > 0 and pw + 10 or 0))
	row.Position = UDim2.fromOffset(PAD_X + math.floor((inner - rowW) / 2), 32)
	card.Size = UDim2.fromOffset(inner + PAD_X * 2, 32 + rowH + 8)
end

-- the touch control a pulse name points at
local function pulseTarget(name)
	local ok, HUD = pcall(require, script.Parent.Parent.UI.HUD)
	HUD = ok and HUD or {}
	local pg = player:FindFirstChild("PlayerGui")
	if not pg then
		return nil
	end
	if name == "jump" then
		local tg = pg:FindFirstChild("TouchGui")
		return tg and tg:FindFirstChild("JumpButton", true)
	elseif name == "dash" then
		return HUD.dashSlot and HUD.dashSlot.slot
	elseif name == "attack" then
		return HUD.attackBtn
	elseif name == "block" then
		local g = pg:FindFirstChild("GuardButton")
		return g and g:FindFirstChildWhichIsA("GuiButton", true)
	elseif name == "skill" then
		return HUD.skillSlots and HUD.skillSlots[1] and HUD.skillSlots[1].slot
	elseif string.match(name, "^skill%d$") then -- 0.1.298: the slot of a castable skill (step 7)
		local i = tonumber(string.sub(name, 6))
		return HUD.skillSlots and HUD.skillSlots[i] and HUD.skillSlots[i].slot
	end
	return nil
end

-- where the Ship in a Bottle sits on the hotbar (its key), nil = not there yet
local function bottleKey()
	local p = State.profile
	if not p then
		return nil
	end
	for i, k in ipairs(Hotbar.Layout(p)) do
		if k == "ShipBottle" then
			return Hotkeys.Label("Slot" .. i)
		end
	end
	return nil
end

-- 0.1.298 step 7: the keys of the skills you can cast with what is in your hands (a dim, unlearned skill does
-- nothing: Combat.BarId skips it), so the caps never point at E when E is a weapon art you have not learned
local function skillCaps(st)
	local okC, Combat = pcall(require, script.Parent.Combat)
	local list = okC and Combat.HeldSkills and Combat.HeldSkills() or {}
	local keys, touch = {}, {}
	for i, e in ipairs(list) do
		if e.ready and #keys < 2 then
			table.insert(keys, { action = "Skill" .. i, label = e.skill.name or e.skill.id })
			table.insert(touch, { label = "Tap " .. (e.skill.name or "the skill") .. " above the hotbar", pulse = "skill" .. i })
		end
	end
	if #keys == 0 then
		return st.keys, st.touch
	end
	table.insert(keys, { action = "Slot1", label = "Hotbar: what is in your hands" })
	return keys, touch
end

local function render()
	local q = State.quest
	local step = q and Quests.ById[q.id or ""]
	current = nil
	if not card then
		return
	end
	for _, c in ipairs(row:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	-- 0.1.432: the checklist shows while a training step (1-7) is the quest
	local cur = step and step.tut and step.tut <= 7 and step.tut or nil
	list.Visible = cur ~= nil
	if cur then
		for n, r in pairs(listRows) do
			if not r.flash then
				UI.SetPixelCheck(r.box, n < cur and "ok" or "todo")
			end
			r.label.TextColor3 = n == cur and T.Text or (n < cur and T.Positive or T.TextMeta)
			UI.Brackets(r.row, n == cur)
		end
	end
	if not step or not step.prologue and not (step.tut or step.tutEnd) then
		want = false
		card.Visible = false
		pulseRing.Visible = false
		return
	end
	local keys, touch, title
	local need = step.goal and step.goal.count or 1
	if step.tut and step.tut <= 7 then
		local st = BY_N[step.tut]
		keys, touch = st.keys, st.touch
		if step.tut == 7 then
			keys, touch = skillCaps(st)
		end
		title = "TRAINING " .. step.tut .. "/7  " .. string.upper(step.title)
	elseif step.goal.kind == "Kill" then
		keys, touch = FIGHT_KEYS, FIGHT_TOUCH
		title = step.tutEnd and ("FINAL TEST  " .. string.upper(step.title)) or ("TEST  " .. string.upper(step.title))
	elseif step.goal.kind == "Arrive" then
		local k = bottleKey()
		keys = { { key = k or "?", label = "Ship in a Bottle (aim at open water)" }, { key = "W A S D", label = "Row / sail" } }
		touch = { { label = "Tap the bottle on your hotbar, then open water" } }
		title = "SET SAIL"
	else
		want = false
		card.Visible = false
		pulseRing.Visible = false
		return
	end
	titleL.Text = title
	progL.Text = need > 1 and ((q.progress or 0) .. "/" .. need) or ""
	local list = UI.IsMobile and touch or keys
	local items = {}
	for i, e in ipairs(list or {}) do
		local f, w = addCap(row, e, i)
		items[i] = { f = f, w = w }
	end
	layout(items)
	want = true
	local dlg = UI.Root:FindFirstChild("QuestDialog")
	card.Visible = not (dlg and dlg.Visible)
	current = { step = step, list = list }
end

-- 0.1.371: the touch control a step teaches gets the quest guide's flashing yellow frame (Controllers/QuestGuide,
-- the owner's Bag-selection style) instead of the old gold ring
local PULSE_LABEL = { jump = "JUMP", dash = "DASH", attack = "ATTACK", block = "BLOCK", skill = "SKILL" }
local okQG, QuestGuide = pcall(require, script.Parent.QuestGuide)
-- the gold ring follows the control it points at (touch screens)
local function followPulse()
	if not current or not UI.IsMobile then
		pulseRing.Visible = false
		if okQG then
			QuestGuide.Point(nil)
		end
		return
	end
	local target, pulse
	for _, e in ipairs(current.list or {}) do
		if e.pulse then
			target = pulseTarget(e.pulse)
			if target then
				pulse = e.pulse
				break
			end
		end
	end
	if okQG then
		QuestGuide.Point(target, target and (PULSE_LABEL[pulse] or (string.match(pulse, "^skill") and "SKILL") or "TAP") or nil)
		pulseRing.Visible = false
		return
	end
	-- AbsolutePosition is in the same (inset-excluded) space for every ScreenGui: place relative to the Root
	local ok, pos, size = pcall(function()
		return target.AbsolutePosition - UI.Root.AbsolutePosition, target.AbsoluteSize
	end)
	if not (ok and target.Parent and size.X > 0) then
		pulseRing.Visible = false
		return
	end
	local sc = UI.GetScale() -- the Root's UIScale scales offsets: screen pixels / scale
	local pad = 8
	pulseRing.Position = UDim2.fromOffset(pos.X / sc - pad, pos.Y / sc - pad)
	pulseRing.Size = UDim2.fromOffset(size.X / sc + pad * 2, size.Y / sc + pad * 2)
	pulseRing.Visible = true
end

-- ===== reports the server cannot see =====
-- 0.1.251 (Studio play-through): the dummies stand inside the teacher's Talk range, so E (Skill 1 on the card)
-- opened the talk instead of casting (Combat passes E to a shown prompt). Training steps 2-7 have no Talk goal: the
-- teacher's Talk prompt (Role Guide) is off on this client till the step needs a talk again (Report, Sail ...).
local mutedPrompts = {}
local function muteTeacher(on)
	if not on then
		for pr in pairs(mutedPrompts) do
			if pr.Parent then
				pr.Enabled = true
			end
		end
		table.clear(mutedPrompts)
		return
	end
	for _, m in ipairs(game:GetService("CollectionService"):GetTagged("NPC")) do
		if m:GetAttribute("Role") == "Guide" then
			for _, pr in ipairs(m:GetDescendants()) do
				if pr:IsA("ProximityPrompt") and pr.Enabled then
					pr.Enabled = false
					mutedPrompts[pr] = true
				end
			end
		end
	end
end

local function stepWants(kind)
	local step = current and current.step
	return step and step.goal.kind == "Tut" and step.goal.target == kind
end

local function flashMiss(n)
	local r = listRows and listRows[n]
	if not r or r.flash then
		return
	end
	r.flash = true
	UI.SetPixelCheck(r.box, "no")
	task.delay(0.9, function()
		r.flash = nil
		local step = current and current.step
		UI.SetPixelCheck(r.box, step and step.tut and step.tut > n and "ok" or "todo")
	end)
end

local function watchCharacter(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	local hp = hum.Health
	hum.HealthChanged:Connect(function(h)
		local step = current and current.step
		if h < hp - 0.5 and step and step.goal.kind == "Parry" then
			flashMiss(step.tut) -- the sparring figure's blow landed: no parry
		end
		hp = h
	end)
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping and stepWants("Jump") then
			task.spawn(Net.Request, "Tut", { kind = "Jump" })
		end
	end)
end

function TH.Start()
	build()
	local function refresh()
		render()
		local st = current and current.step
		muteTeacher(st ~= nil and st.tut ~= nil and st.tut >= 1 and st.tut <= 7) -- 0.1.432: from step 1 (no talk first)
	end
	State.Changed:Connect(function(kind)
		if kind == "quest" or kind == "profile" then
			refresh()
		end
	end)
	Hotkeys.Changed.Event:Connect(render)
	refresh()
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)
	-- 0.1.432 step 1: each move ticks the moment it is done
	Net.OnPush("TutBasics", function(d)
		basicsDone = type(d) == "table" and type(d.done) == "table" and table.clone(d.done) or {}
		render()
	end)
	local walkT, lookA, zoomD, lastLook, lastDist = 0, 0, 0, nil, nil
	-- 0.1.454 (Studio check #81): the camera snapping back after the intro cutscene ticked "Look" by itself.
	-- A turn now counts only while the player is turning it: right-drag / shift-lock mouse, a touch drag or the
	-- right stick in the last moment, with a Custom camera, and never a one-frame snap.
	local turnInputT = -1
	UserInputService.InputChanged:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseMovement then
			if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
				or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
				turnInputT = os.clock()
			end
		elseif t == Enum.UserInputType.Touch
			or (input.KeyCode == Enum.KeyCode.Thumbstick2 and input.Position.Magnitude > 0.2) then
			turnInputT = os.clock()
		end
	end)
	local function basic(kind)
		if basicsDone[kind] then
			return
		end
		basicsDone[kind] = true
		render()
		task.spawn(Net.Request, "Tut", { kind = kind })
	end
	-- climbing: Parkour says "climb" for a moment = one climb
	local climbFor, reported = 0, false
	RunService.Heartbeat:Connect(function(dt)
		local dlg = UI.Root:FindFirstChild("QuestDialog")
		card.Visible = want and not (dlg and dlg.Visible)
		followPulse()
		if stepWants("Basics") then
			local cam = workspace.CurrentCamera
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hum and hum.MoveDirection.Magnitude > 0.3 then
				walkT += dt
				if walkT >= 0.7 then
					basic("Walk")
				end
			end
			if cam then
				local look, dist = cam.CFrame.LookVector, (cam.CFrame.Position - cam.Focus.Position).Magnitude
				local turn = lastLook and math.acos(math.clamp(look:Dot(lastLook), -1, 1)) or 0
				if lastLook and cam.CameraType == Enum.CameraType.Custom and turn < 0.35
					and os.clock() - turnInputT < 0.3 then
					lookA += turn
					if lookA >= 0.9 then
						basic("Look")
					end
				end
				if lastDist and cam.CameraType == Enum.CameraType.Custom and math.abs(dist - lastDist) > 0.05 and math.abs(dist - lastDist) < 8 then
					zoomD += math.abs(dist - lastDist)
					if zoomD >= 4 then
						basic("Zoom")
					end
				end
				lastLook, lastDist = look, dist
			end
		else
			walkT, lookA, zoomD, lastLook, lastDist = 0, 0, 0, nil, nil
		end
		if not stepWants("Climb") then
			climbFor, reported = 0, false
			return
		end
		local ok, mode = pcall(function()
			return require(script.Parent.Parkour).Mode()
		end)
		if ok and mode == "climb" then
			climbFor += dt
			if climbFor > 0.5 and not reported then
				reported = true
				task.spawn(Net.Request, "Tut", { kind = "Climb" })
			end
		else
			climbFor, reported = 0, false
		end
	end)
	-- "skip the training?" (an account that finished it once)
	Net.OnPush("TutorialOffer", function()
		UI.Confirm("You finished the training once with another character. Skip it? (The fights and the story stay.)", function()
			local res = Net.Request("TutorialSkip")
			if res and res.msg then
				UI.Toast(res.msg, res.ok and "good" or "error")
			end
		end, nil, "SKIP", "TRAIN")
	end)
end

TH.Render = render
-- step 1 ticks from outside (the UI harness snapshot; the game uses the TutBasics push)
function TH.SetBasics(done)
	basicsDone = table.clone(done or {})
	render()
end
return TH
