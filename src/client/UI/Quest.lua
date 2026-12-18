-- Quest UI: the quest tracker (left side, under the player card), NPC dialog box (bottom center, typewriter text),
-- the quest marker target used by Readability (compass mark; edge arrow only with GameConfig.EdgeArrows), and chest visuals.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Config.Quests)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local GameConfig = require(Shared.Config.GameConfig) -- 0.1.476 SagaName
local Islands = require(Shared.Config.Islands)
local Monsters = require(Shared.Config.Monsters)
local Rarity = require(Shared.Modules.Rarity)
local Net = require(Shared.Modules.Net)
local UI = require(script.Parent.UIKit)
local HUD = require(script.Parent.HUD)
local State = require(script.Parent.Parent.State)
local Audio = require(script.Parent.Parent.Controllers.Audio)

local Quest = {}
local player = Players.LocalPlayer
local T = UI.Theme
local New = UI.New

local tracker, tTitle, tChapter, tGoal, tCount, tBar, tHint, tDist, skipBtn, tChevron
-- collapsed by default: chapter, title, goal and progress only (the screen stays clean); tap to expand the hint
local expanded = false
local COLLAPSED_H, EXPANDED_H = 62, 62 -- 0.1.61 (owner: too small): two lines (quest title, then goal + count + distance), click = Quests window
local dialog, dName, dText, dNext, dChip, dTag
local data -- last "Quest" push

-- ===== where the marker points =====
local function npcPos(role, islandId)
	for _, m in ipairs(CollectionService:GetTagged("NPC")) do
		if m:GetAttribute("Role") == role and m:GetAttribute("Island") == islandId and m:IsDescendantOf(workspace) then
			return m:GetPivot().Position, m -- 0.1.459: the model too (QuestPath floats the pin over its head)
		end
	end
	return nil
end

local function targetOf(step)
	local at = step.at or {}
	local isl = Islands.ById[step.island]
	if at.npc then
		return npcPos(at.npc, step.island)
	elseif at.spawn and isl then
		for _, sp in ipairs(isl.spawns) do
			if sp.monster == at.spawn then
				return Vector3.new(isl.x + sp.offset.X, 8, (isl.z or 0) + sp.offset.Y)
			end
		end
		for _, sp in ipairs(isl.minis or {}) do -- C3: the island's mini boss (the Tutorial's final test)
			if sp.monster == at.spawn then
				return Vector3.new(isl.x + sp.offset.X, 8, (isl.z or 0) + sp.offset.Y)
			end
		end
	elseif at.prop then
		-- C3: your own training prop (TutorialService), else the teacher it stands next to
		local yard = workspace:FindFirstChild("TutorialYards")
		local mine = yard and yard:FindFirstChild(tostring(player.UserId))
		for _, holder in ipairs({ mine, workspace:FindFirstChild("Monsters") }) do
			for _, m in ipairs(holder and holder:GetChildren() or {}) do
				if m:GetAttribute("TutProp") == at.prop and (m:GetAttribute("TutOf") == nil or m:GetAttribute("TutOf") == player.UserId) then
					return m:GetPivot().Position, m
				end
			end
		end
		return npcPos("Guide", step.island)
	elseif at.boss then
		local bi = Islands.ById[at.boss]
		if bi and bi.boss then
			return Vector3.new(bi.x + bi.boss.offset.X, 8, (bi.z or 0) + bi.boss.offset.Y)
		end
	elseif at.island then
		local dest = Islands.ById[at.island]
		if dest then
			-- W1: islands face every way now: the dock of that island nearest to you, else its edge toward you
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local me = root and root.Position or Vector3.zero
			local best, bestD
			for _, m in ipairs(CollectionService:GetTagged("Dock")) do
				if m:IsA("BasePart") and m:GetAttribute("Island") == dest.id then
					local d = (m.Position - me).Magnitude
					if not bestD or d < bestD then
						best, bestD = m.Position, d
					end
				end
			end
			if best then
				return Vector3.new(best.X, 8, best.Z)
			end
			local c = Vector3.new(dest.x, 8, dest.z or 0)
			local away = Vector3.new(me.X - c.X, 0, me.Z - c.Z)
			return away.Magnitude > 1 and c + away.Unit * (dest.radius - 20) or c
		end
	elseif step.goal and step.goal.kind == "Talk" and type(step.goal.target) == "string" then
		-- 0.1.434 (owner: the Bounty Hunter's board step must lead to the Bounty Board): a "Talk to X" step without
		-- its own `at` points at that NPC on the step's island
		return npcPos(step.goal.target, step.goal.island or step.island)
	end
	return nil
end

-- 0.1.459 (owner: the yellow sea dots led the wrong way): the island the objective is on, so the sea guide
-- (Readability) sails you to THAT island's dock instead of the next island on the route
local function targetIsland(step)
	local at = step.at or {}
	return at.boss or at.island or (step.goal and step.goal.island) or step.island
end

-- the objective as last set here: re-checked every second (a far NPC found once it loads, the dock nearest to you as
-- you sail), but only while nobody else (hunt "Guide Me", the Kill-step monster lock) moved State.questTarget
local autoTarget
local function applyTarget(step)
	local pos, model = targetOf(step)
	State.questTarget = pos
	State.questModel = model
	State.questIsland = pos and targetIsland(step) or nil
	autoTarget = pos
end

local function goalText(step, progress)
	local g = step.goal
	local count = g.count or 1
	if g.kind == "JobLevel" or g.kind == "Level" then
		return step.text, string.format("%d/%d", math.min(progress, count), count), math.clamp(progress / count, 0, 1)
	end
	if count > 1 then
		return step.text, string.format("%d/%d", math.min(progress, count), count), math.clamp(progress / count, 0, 1)
	end
	return step.text, "", progress >= count and 1 or 0
end

-- ===== tracker =====
local refreshTracker -- defined below (the fold button calls it)
local function buildTracker()
	tracker = New("TextButton", { Name = "QuestTracker", Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(330, COLLAPSED_H), Position = UDim2.fromOffset(16, 190), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, Parent = UI.Root })
	UI.Corner(tracker, 14)
	UI.Gradient(tracker, T.PanelTop, T.PanelDeep, 90)
	UI.Stroke(tracker, T.Edge, 1.5).Transparency = 0.25 -- 0.1.141 UI cleanup: thin edge, no bevel ring
	local accent = New("Frame", { BackgroundColor3 = T.Gold, Size = UDim2.new(0, 6, 1, -16), Position = UDim2.fromOffset(8, 8), Parent = tracker })
	UI.Corner(accent, 3)
	local chip = UI.IconChip(tracker, "📜", T.Gold, 30)
	chip.Position = UDim2.fromOffset(20, 8)
	tChapter = UI.Text(tracker, "MAIN QUEST", 12, T.Gold, "Display", { Position = UDim2.fromOffset(58, 6), Size = UDim2.new(1, -90, 0, 14), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
	tTitle = UI.Text(tracker, "", 18, T.Text, "Display", { Position = UDim2.fromOffset(58, 20), Size = UDim2.new(1, -150, 0, 22), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
	tGoal = UI.Text(tracker, "", 15, T.Text, "Bold", { Position = UDim2.fromOffset(22, 46), Size = UDim2.new(1, -90, 0, 20), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
	tCount = UI.Text(tracker, "", 16, T.Gold, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 46), Size = UDim2.fromOffset(70, 20), TextXAlignment = Enum.TextXAlignment.Right })
	local barBack = New("Frame", { BackgroundColor3 = T.PanelDeep, Position = UDim2.fromOffset(22, 70), Size = UDim2.new(1, -34, 0, 8), Parent = tracker })
	UI.Corner(barBack, 4)
	tBar = New("Frame", { BackgroundColor3 = T.Green, Size = UDim2.fromScale(0, 1), Parent = barBack })
	UI.Corner(tBar, 4)
	tHint = UI.Text(tracker, "", 12, T.TextSoft, "Semi", { Position = UDim2.fromOffset(22, 82), Size = UDim2.new(1, -34, 0, 30), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Visible = false })
	tDist = UI.Text(tracker, "", 13, T.Gold, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -30, 0, 22), Size = UDim2.fromOffset(80, 18), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
	tChevron = UI.Text(tracker, "+", 16, T.TextSoft, "Display", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 4), Size = UDim2.fromOffset(18, 18), TextXAlignment = Enum.TextXAlignment.Center })
	local sb
	sb, skipBtn = UI.Button(tracker, "Skip tutorial", T.Grey, UDim2.fromOffset(110, 24), function()
		UI.Confirm(SN.Text("Skip the Daybreak tutorial? You keep everything you have, but miss its rewards."), function()
			task.spawn(Net.Request, "QuestSkipTutorial")
		end, nil, "Skip", "Keep playing")
	end)
	sb.TextScaled = false
	sb.TextSize = 12
	skipBtn.AnchorPoint = Vector2.new(1, 0)
	skipBtn.Position = UDim2.new(1, -8, 1, 4)
	UI.Tactile(tracker)
	tracker.Activated:Connect(function()
		require(script.Parent.Panels).Open("Quests", { tab = "Story" })
	end)
	-- expanded mode: replay the NPC's lines
	local rb, replay = UI.Button(tracker, "💬 Replay", T.Ocean, UDim2.fromOffset(96, 24), function()
		local step = data and Quests.ById[data.id or ""]
		if step then
			Quest.Dialog(data.speaker or Quests.SpeakerOf(step), data.lines or step.dialog)
		end
	end)
	rb.TextScaled = false
	rb.TextSize = 12
	replay.AnchorPoint = Vector2.new(0, 0)
	replay.Position = UDim2.new(0, 8, 1, 4)
	Quest.replayBtn = replay
	-- remake HUD (owner: "smaller quest tracker"): ONE short line. Chapter, title, progress bar, hint, fold and
	-- expand controls are hidden; the goal sits left, the count + distance right; a click opens the Quests window.
	UI.Corner(tracker, 8)
	accent.Visible = false
	tChapter.Visible = false
	tBar.Parent.Visible = false
	tChevron.Visible = false
	chip.Size = UDim2.fromOffset(38, 38)
	chip.Position = UDim2.fromOffset(8, 12)
	tTitle.Position = UDim2.fromOffset(54, 6)
	tTitle.Size = UDim2.new(1, -62, 0, 22)
	tTitle.TextSize = 17
	tTitle.TextColor3 = T.Gold
	tGoal.Position = UDim2.fromOffset(54, 30)
	tGoal.Size = UDim2.new(1, -190, 0, 26)
	tGoal.TextSize = 16
	tGoal.RichText = true
	tCount.Size = UDim2.fromOffset(50, 26)
	tCount.TextSize = 16
	tCount.TextYAlignment = Enum.TextYAlignment.Center
	tDist.Position = UDim2.new(1, -10, 0, 30)
	tDist.Size = UDim2.fromOffset(74, 26)
	tDist.TextSize = 14
	tDist.TextYAlignment = Enum.TextYAlignment.Center
	tCount.Position = UDim2.new(1, -88, 0, 30)
	UI.Tooltip(tracker, function()
		local step = data and Quests.ById[data.id or ""]
		if not step then
			return nil
		end
		return "<b>" .. step.title .. "</b>\n" .. (step.hint or "") .. "\nClick to open Quests", T.Gold
	end)
	HUD.questFrame = tracker
	-- v0.25.21 (owner): fold the tracker (and the hunt card) away into a small quest-scroll button, like the reference
	local fold, foldHolder = UI.Button(tracker, "◀", T.PanelDeep, UDim2.fromOffset(26, 34), function()
		Quest.collapsed = true
		tracker.Visible = false
	end)
	foldHolder.AnchorPoint = Vector2.new(0, 0)
	foldHolder.Position = UDim2.new(1, 4, 0, 0)
	fold.TextScaled = false
	fold.TextSize = 14
	foldHolder.Visible = false -- remake HUD: no fold, the line is small already
	local open = New("ImageButton", { Name = "QuestOpen", BackgroundTransparency = 1, Image = UI.IconId("scroll") or "", Size = UDim2.fromOffset(52, 52), Visible = false, Parent = UI.Root })
	UI.Tactile(open)
	open.Activated:Connect(function()
		Quest.collapsed = false
		refreshTracker()
	end)
	RunService.Heartbeat:Connect(function()
		open.Visible = Quest.collapsed == true and data ~= nil
		if open.Visible then
			open.Position = tracker.Position
		end
	end)
end

function refreshTracker()
	local step = data and Quests.ById[data.id or ""]
	-- 0.1.435: a "Talk to the Bounty Board" step = Controllers/BoardGuide pins the board and zooms the camera to it once
	State.questBoard = step and step.goal and step.goal.kind == "Talk" and step.goal.target == "BossBoard" and { key = "q:" .. tostring(step.id), island = step.island } or nil
	if not step then
		tracker.Visible = data ~= nil and data.done == true and not Quest.collapsed
		if tracker.Visible then
			tChapter.Text = "MAIN QUEST"
			tTitle.Text = GameConfig.SagaName .. " complete!" -- 0.1.476 (Brief A2)
			tGoal.Text = SN.Text("The Grand Current opens in the next update")
			tCount.Text = ""
			tBar.Size = UDim2.fromScale(1, 1)
			tHint.Text = ""
			skipBtn.Visible = false
		end
		State.questTarget = nil
		State.questMonster = nil
		State.questModel = nil
		State.questIsland = nil
		autoTarget = nil
		return
	end
	tracker.Visible = not Quest.collapsed
	local isl = Islands.ById[step.island]
	-- 0.1.430: an in-the-moment quest (Config/Quests Q.Events) shows over the step: "SEA ALERT", no step count
	tChapter.Text = data.event and ("SEA ALERT  •  " .. string.upper(isl and isl.name or step.island))
		or ((data.pro and "PROLOGUE" or data.tutorial and "TUTORIAL" or "MAIN QUEST") .. "  •  " .. string.upper(isl and isl.name or step.island) .. "  •  " .. (data.pro and (data.pro.i .. "/" .. data.pro.n) or (data.step .. "/" .. data.total)))
	tTitle.Text = step.title
	local text, count, ratio = goalText(step, data.progress or 0)
	if step.goal.kind == "Kill" and step.goal.target and Monsters[step.goal.target] then
		local lvl = Monsters[step.goal.target].level or 1
		text = text .. ' <font color="#' .. Rarity.LevelColor(player:GetAttribute("Level") or 1, lvl):ToHex() .. '">Lv.' .. lvl .. "</font>"
	end
	tGoal.Text = text
	tCount.Text = count
	UI.Tween(tBar, 0.25, { Size = UDim2.fromScale(ratio, 1) })
	tHint.Text = (UI.IsMobile and step.hintTouch) or step.hint or "" -- 0.1.378: phones get touch wording (no M key)
	Quest.ApplyExpanded()
	applyTarget(step)
	-- 0.1.80 (owner): a "Defeat X" step points at the nearest live X (QuestPath keeps questTarget on it)
	State.questMonster = step.goal and step.goal.kind == "Kill" and step.goal.target or nil
	State.questLabel = step.text
end

function Quest.ApplyExpanded()
	if not tracker then
		return
	end
	tracker.Size = UDim2.fromOffset(tracker.Size.X.Offset, expanded and EXPANDED_H or COLLAPSED_H)
	tHint.Visible = expanded
	tChevron.Text = expanded and "-" or "+" -- v0.25.99: the pixel font has no ▾ ▴ (showed a box)
	skipBtn.Visible = expanded and data ~= nil and data.tutorial == true
	if Quest.replayBtn then
		Quest.replayBtn.Visible = expanded
	end
end

-- ===== dialog =====
local lines, lineIdx = {}, 0
local typing
local talkPitch = 1
local endTalk -- function: puts the camera back, removes the portrait (set by Quest.Dialog)
local function showLine()
	local text = lines[lineIdx]
	if not text then
		if endTalk then
			endTalk()
			endTalk = nil
		end
		UI.Tween(dialog, 0.15, { Position = UDim2.new(0.5, 0, 1, 40) })
		task.delay(0.16, function()
			dialog.Visible = false
		end)
		return
	end
	dText.Text = text
	dText.MaxVisibleGraphemes = 0
	local verb = UI.IsMobile and "Tap" or "Click"
	local where = UI.IsMobile and "" or " anywhere" -- 0.1.64 (owner): on PC any click moves the talk on
	dNext.Text = lineIdx < #lines and ("▶ " .. verb .. where .. " to continue") or ("✔ " .. verb .. where .. " to close")
	local myTyping = {}
	typing = myTyping
	task.spawn(function()
		local n = utf8.len(text) or #text
		for i = 1, n, 2 do
			if typing ~= myTyping then
				return
			end
			dText.MaxVisibleGraphemes = i
			-- v0.25.2 (owner): pixel-game "voice": a soft blip every few letters, pitched per speaker
			if i % 6 == 1 then
				Audio.Play("Talk", { pitch = talkPitch * (0.94 + math.random() * 0.12), volume = 0.5 })
			end
			task.wait(0.012)
		end
		dText.MaxVisibleGraphemes = -1
	end)
end

local function buildDialog()
	-- the whole box is the "continue" button (big target, easy on phones); the rest of the screen stays playable
	dialog = New("TextButton", { Name = "QuestDialog", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -124), Size = UDim2.fromOffset(640, 128), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, ZIndex = 30, Parent = UI.Root }) -- 0.1.378: over open windows (windows are 20): it opened behind the Bag
	UI.Corner(dialog, 16)
	UI.Gradient(dialog, T.PanelTop, T.PanelDeep, 90)
	UI.Stroke(dialog, T.Edge, 4)
	dChip = UI.IconChip(dialog, "🧔", T.Gold, 64)
	dChip.Position = UDim2.fromOffset(14, 32)
	dChip.Rotation = -5
	local tag = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromOffset(20, -16), Size = UDim2.fromOffset(240, 32), ZIndex = 31, Parent = dialog })
	dTag = tag
	UI.Corner(tag, 8)
	UI.Gradient(tag, T.Gold:Lerp(Color3.new(1, 1, 1), 0.3), T.Orange, 90)
	UI.Stroke(tag, T.Edge, 3)
	dName = UI.Text(tag, "", 19, Color3.new(1, 1, 1), "Display", { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), ZIndex = 32, TextWrapped = false })
	dText = UI.Text(dialog, "", 17, T.Text, "Semi", { Position = UDim2.fromOffset(92, 22), Size = UDim2.new(1, -110, 0, 64), TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 31 })
	-- blinking hint instead of a button
	dNext = UI.Text(dialog, "", 15, T.Gold, "Display", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -10), Size = UDim2.fromOffset(240, 20), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, ZIndex = 32 })
	local function advance()
		if not dialog.Visible then
			return
		end
		local n = utf8.len(dText.Text) or 0
		if dText.MaxVisibleGraphemes ~= -1 and dText.MaxVisibleGraphemes < n then
			typing = nil
			dText.MaxVisibleGraphemes = -1 -- first click finishes the line
			return
		end
		Audio.Play("UIClick")
		lineIdx += 1
		showLine()
	end
	dialog.Activated:Connect(advance)
	-- 0.1.64 (owner: the mouse is never on the box): on PC a see-through screen-wide catcher under the box takes any
	-- left click while the talk is open (so the click does not swing a weapon either); phones keep tapping the box,
	-- a screen-wide button would sit over the thumbstick
	if not UI.IsMobile then
		local catcher = New("TextButton", { Name = "DialogCatcher", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 13, Visible = false, Parent = UI.Root })
		catcher.Activated:Connect(advance)
		dialog:GetPropertyChangedSignal("Visible"):Connect(function()
			catcher.Visible = dialog.Visible
		end)
	end
	game:GetService("UserInputService").InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter) then
			advance()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if dialog.Visible then
			dNext.TextTransparency = 0.15 + (math.sin(os.clock() * 5) + 1) * 0.3
		end
	end)
end

-- ===== talking to an NPC (v0.25.2, owner) =====
-- Near the NPC (within TALK_NEAR studs): the camera eases onto them (over the shoulder, a little to the side) and
-- eases back when the talk ends or you walk away. Far away (quest guide calling): their portrait in the dialog box
-- is a flickering cyan HOLOGRAM of the NPC model. Either way the portrait shows the real NPC, not an emoji.
local TALK_NEAR = 34
local function findNpc(name)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local best, bestD
	for _, m in ipairs(CollectionService:GetTagged("NPC")) do
		if m.Name == name and m.Parent and m:IsA("Model") then
			local d = root and (m:GetPivot().Position - root.Position).Magnitude or 0
			if not best or d < bestD then
				best, bestD = m, d
			end
		end
	end
	return best, bestD
end

local function portrait(npc, holo)
	-- v0.25.6 (owner's reference): a big half-body "bust" shot that stands out of the box's left edge, no frame
	local vp = New("ViewportFrame", { Name = "NpcPortrait", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, -18, 1, 0), Size = UDim2.fromOffset(200, 230), ZIndex = 33, Ambient = holo and Color3.fromRGB(90, 220, 255) or Color3.fromRGB(200, 200, 210),
		LightColor = holo and Color3.fromRGB(120, 240, 255) or Color3.new(1, 1, 1), LightDirection = Vector3.new(-0.4, -0.6, -1), Parent = dialog })
	local m = npc:Clone()
	-- 0.1.302 (S2 combined test): the clone kept the NPC tag + Role / Island attributes, so Quest.npcPos (and every
	-- GetTagged("NPC") user) could pick this portrait at (0, 0, 0): the tracker read ~1,900 m and the arrow pointed
	-- at the world origin while you stood next to the teacher. A portrait is never an NPC.
	for _, inst in ipairs(m:GetDescendants()) do
		for _, tag in ipairs(CollectionService:GetTags(inst)) do
			CollectionService:RemoveTag(inst, tag)
		end
	end
	for _, tag in ipairs(CollectionService:GetTags(m)) do
		CollectionService:RemoveTag(m, tag)
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BillboardGui") or d:IsA("ProximityPrompt") or d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		elseif holo and d:IsA("BasePart") then
			d.Color = d.Color:Lerp(Color3.fromRGB(80, 220, 255), 0.6)
		end
	end
	m:PivotTo(CFrame.new())
	m.Parent = vp
	local cf, size = m:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	local midY = cf.Position.Y + size.Y * 0.16 -- head + torso (half body)
	local look = m:GetPivot().LookVector
	local side = m:GetPivot().RightVector
	cam.CFrame = CFrame.lookAt(Vector3.new(0, midY, 0) + look * 11 + side * 2.2 + Vector3.new(0, 0.6, 0), Vector3.new(0, midY, 0))
	cam.Parent = vp
	vp.CurrentCamera = cam
	-- idle: a slow breathing bob so the portrait feels alive
	task.spawn(function()
		local base = m:GetPivot()
		while vp.Parent do
			m:PivotTo(base * CFrame.new(0, math.sin(os.clock() * 2) * 0.06, 0))
			task.wait(0.03)
		end
	end)
	if holo then
		-- scanlines + flicker
		for y = 0, 1, 0.1 do
			New("Frame", { BackgroundColor3 = Color3.fromRGB(120, 240, 255), BackgroundTransparency = 0.82, BorderSizePixel = 0, Position = UDim2.fromScale(0, y), Size = UDim2.new(1, 0, 0, 1), ZIndex = 32, Parent = vp })
		end
		task.spawn(function()
			while vp.Parent do
				vp.ImageTransparency = math.random() < 0.08 and 0.5 or 0.12
				task.wait(0.07)
			end
		end)
	end
	return vp
end

local function focusCamera(npc)
	local cam = workspace.CurrentCamera
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not cam or not root then
		return nil
	end
	local cf, size = npc:GetBoundingBox()
	local head = cf.Position + Vector3.new(0, size.Y * 0.32, 0)
	local toPlayer = Vector3.new(root.Position.X - head.X, 0, root.Position.Z - head.Z)
	toPlayer = toPlayer.Magnitude > 0.1 and toPlayer.Unit or npc:GetPivot().LookVector
	local side = Vector3.new(-toPlayer.Z, 0, toPlayer.X)
	local goal = CFrame.lookAt(head + toPlayer * 9 + side * 3 + Vector3.new(0, 1.2, 0), head - Vector3.new(0, 0.3, 0))
	local before = cam.CameraType
	cam.CameraType = Enum.CameraType.Scriptable
	TweenService:Create(cam, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { CFrame = goal, FieldOfView = 55 }):Play()
	local startPos = root.Position
	local alive = true
	local function restore()
		if not alive then
			return
		end
		alive = false
		cam.CameraType = before == Enum.CameraType.Scriptable and Enum.CameraType.Custom or before
		TweenService:Create(cam, TweenInfo.new(0.4), { FieldOfView = 70 }):Play()
	end
	-- walking away ends the close-up (the dialog stays)
	task.spawn(function()
		while alive do
			task.wait(0.2)
			if not root.Parent or (root.Position - startPos).Magnitude > 8 then
				restore()
			end
		end
	end)
	return restore
end

function Quest.Dialog(speaker, newLines)
	if not newLines or #newLines == 0 then
		return
	end
	lines, lineIdx = newLines, 1
	dName.Text = speaker or "Guide"
	if endTalk then
		endTalk()
		endTalk = nil
	end
	local h = 0
	for i = 1, #(speaker or "") do
		h = (h * 31 + string.byte(speaker, i)) % 997
	end
	talkPitch = 0.8 + (h % 50) / 100
	local old = dialog:FindFirstChild("NpcPortrait")
	if old then
		old:Destroy()
	end
	local npc, dist = findNpc(speaker or "")
	if npc then
		local near = dist <= TALK_NEAR
		local ok, vp = pcall(portrait, npc, not near)
		dChip.Visible = not ok
		-- the bust takes the left of the box: text and name tag move right of it
		if ok then
			dText.Position = UDim2.fromOffset(190, 22)
			dText.Size = UDim2.new(1, -206, 0, 64)
			dTag.Position = UDim2.fromOffset(180, -16)
		end
		local restore = near and focusCamera(npc) or nil
		-- v0.25.42 (owner): the NPC turns to face you while you talk
		local NpcLife = require(script.Parent.Parent.Controllers.NpcLife)
		NpcLife.Face(npc, near)
		endTalk = function()
			NpcLife.Face(npc, false)
			if restore then
				restore()
			end
			if ok and vp then
				vp:Destroy()
			end
			dChip.Visible = true
			dText.Position = UDim2.fromOffset(92, 22)
			dText.Size = UDim2.new(1, -110, 0, 64)
			dTag.Position = UDim2.fromOffset(20, -16)
		end
	else
		dChip.Visible = true
	end
	dialog.Visible = true
	dialog.Position = UDim2.new(0.5, 0, 1, 40)
	UI.Tween(dialog, 0.3, { Position = UDim2.new(0.5, 0, 1, -124) }, Enum.EasingStyle.Back)
	Audio.Play("UIOpen")
	showLine()
end

-- ===== chests: show opened ones as open and dimmed, only for this player =====
local function paintChests()
	local opened = State.profile and State.profile.chests or {}
	for _, m in ipairs(CollectionService:GetTagged("Chest")) do
		local id = m:GetAttribute("ChestId")
		if opened[id] and not m:GetAttribute("ShownOpen") then
			m:SetAttribute("ShownOpen", true)
			local prompt = m:FindFirstChildWhichIsA("ProximityPrompt", true)
			if prompt then
				prompt.Enabled = false
			end
			-- v0.25.113: the lid Model swings up around its Hinge, the padlock is gone (VFX ChestOpen animates it first)
			if not m:GetAttribute("LidOpen") and not m:GetAttribute("LidBusy") then
				require(script.Parent.Parent.Controllers.VFX).ChestSettle(m) -- a running shake would carry the lid off
				local lid = m:FindFirstChild("Lid")
				local hinge = lid and lid:GetAttribute("Hinge")
				if lid and lid:IsA("Model") and typeof(hinge) == "CFrame" then
					for _, p in ipairs(lid:GetDescendants()) do
						if p:IsA("BasePart") then
							p.CFrame = hinge * CFrame.Angles(math.rad(105), 0, 0) * hinge:ToObjectSpace(p.CFrame)
						end
					end
				end
				local lock = m:FindFirstChild("Lock")
				if lock then
					lock.Parent = nil
				end
				m:SetAttribute("LidOpen", true)
			end
			for _, l in ipairs(m:GetDescendants()) do
				if l:IsA("PointLight") then
					l.Enabled = false
				end
			end
			for _, p in ipairs(m:GetDescendants()) do
				if p:IsA("BasePart") and p.Material == Enum.Material.Neon then
					p.Transparency = 1
				end
			end
		end
	end
end

function Quest.ChestCount(islandId)
	local opened = State.profile and State.profile.chests or {}
	local found, total = 0, 0
	for _, m in ipairs(CollectionService:GetTagged("Chest")) do
		if m:GetAttribute("Island") == islandId then
			total += 1
			if opened[m:GetAttribute("ChestId")] then
				found += 1
			end
		end
	end
	return found, total
end

-- ===== push handlers (wired in init.client.lua) =====
local completeAt = -99 -- 0.1.391: the step sound waits after a QUEST COMPLETE (no double ding)
function Quest.OnQuest(d)
	-- 0.1.391 (owner: every action has a sound): a page turns when the quest moves on to its next step
	if data and type(d) == "table" and d.id ~= data.id and os.clock() - completeAt > 2 then
		Audio.Play2D("QuestStep")
	end
	data = d
	State.quest = d
	State.Fire("quest")
	refreshTracker()
	if d.dialog then
		local step = Quests.ById[d.id or ""]
		Quest.Dialog(d.speaker or (step and Quests.SpeakerOf(step)) or "Guide", d.dialog)
	end
end

function Quest.OnComplete(d)
	UI.Notice("QUEST COMPLETE  •  " .. string.upper(d.title or ""), T.Green)
	Audio.Play("RarityRare")
	completeAt = os.clock()
	UI.Bounce(tracker)
end

function Quest.OnDialog(d)
	Quest.Dialog(d.speaker, d.lines)
end

function Quest.OnChest(d)
	local tier = Rarity.Get(d.rarity)
	-- 0.1.63: the fanfare lands just after the lid (VFX ChestOpen pops the padlock for 0.3 s first)
	task.delay(0.4, function()
		UI.Notice("🧰 " .. string.upper(d.name) .. " FOUND  •  " .. d.found .. "/" .. d.total .. " on this island", tier.color)
		Audio.Play("Rarity" .. tier.id)
	end)
	-- open the lid right away (the profile sync follows)
	State.profile = State.profile or {}
	State.profile.chests = State.profile.chests or {}
	State.profile.chests[d.id] = true
	task.delay(2, paintChests) -- after the ChestOpen FX swung the lid up
end

function Quest.Start()
	buildTracker()
	buildDialog()
	if HUD.Layout then
		HUD.Layout()
	end
	-- v0.25.18: the active Hunt under the quest tracker (owner reference: HUNT tag, name, progress, GO)
	-- v0.25.86 (owner): with no hunt running the card SUGGESTS one (the toughest island monster your level opens),
	-- START begins it right there; the reward pays itself when the count is reached (no claim)
	local HuntsCfg = require(ReplicatedStorage.Shared.Config.Hunts)
	local MonstersCfg = require(ReplicatedStorage.Shared.Config.Monsters)
	local function suggestHunt()
		local lv = State.profile and State.profile.baseLevel or 1
		local best
		for _, isl in ipairs(Islands.List) do
			for _, sp in ipairs(isl.spawns) do
				local def = MonstersCfg[sp.monster]
				if def and lv >= math.max(1, def.level - HuntsCfg.LevelLead) and (not best or def.level > best.level) then
					best = def
				end
			end
		end
		return best
	end
	local suggested
	local hunt = New("Frame", { Name = "HuntCard", Size = UDim2.fromOffset(330, 64), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, Parent = tracker.Parent })
	UI.Corner(hunt, 12)
	UI.Gradient(hunt, T.PanelTop, T.PanelDeep, 90)
	UI.Stroke(hunt, T.Edge, 3)
	UI.Bevel(hunt, T.Bevel, 2, 0.3)
	local tag = New("Frame", { BackgroundColor3 = T.Green, Position = UDim2.fromOffset(10, 8), Size = UDim2.fromOffset(54, 20), Parent = hunt })
	local tagText = UI.Text(tag, "HUNT", 12, Color3.new(1, 1, 1), "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
	local hName = UI.Text(hunt, "", 14, T.Text, "Display", { Position = UDim2.fromOffset(70, 8), Size = UDim2.new(1, -150, 0, 20), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
	local hBar = UI.Bar(hunt, T.Gold, UDim2.new(1, -96, 0, 14), "", 0)
	hBar.back.Position = UDim2.fromOffset(10, 38)
	local goBtn, goHolder = UI.Button(hunt, "GO", T.Green, UDim2.fromOffset(62, 44), function()
		if suggested then
			local res = Net.Request("HuntStart", { id = suggested.id })
			if res and res.msg then
				UI.Toast(res.msg, res.ok and "good" or "bad")
			end
			return
		end
		require(script.Parent.Panels).Open("Quests", { tab = "Hunts" })
	end)
	goHolder.AnchorPoint = Vector2.new(1, 0.5)
	goHolder.Position = UDim2.new(1, -10, 0.5, 0)
	local function refreshHunt()
		local h = State.profile and State.profile.hunt
		local def = type(h) == "table" and MonstersCfg[h.id]
		suggested = not def and State.profile and suggestHunt() or nil
		def = def or suggested
		if def then
			local n = suggested and 0 or (h.progress or 0)
			tagText.Text = suggested and "NEW" or "HUNT"
			tag.BackgroundColor3 = suggested and T.Orange or T.Green
			goBtn.Text = suggested and "START" or "GO"
			hName.Text = "Defeat " .. def.name .. " x" .. HuntsCfg.Count
			hBar:Set(n / HuntsCfg.Count, n .. " / " .. HuntsCfg.Count)
			hBar.text.Text = suggested and "Repeats by itself" or (n .. " / " .. HuntsCfg.Count)
		end
	end
	RunService.Heartbeat:Connect(function()
		local h = State.profile and State.profile.hunt
		-- remake R1 (less clutter): only while a hunt is running; the suggestion ("NEW ... START") lives in Quests -> Hunts
		hunt.Visible = not Quest.collapsed and ((type(h) == "table" and MonstersCfg[h.id] ~= nil))
		if hunt.Visible then
			-- sit right under the tracker (or in its place when the story is done)
			local tp = tracker.Position
			hunt.Position = tracker.Visible and (tp + UDim2.fromOffset(0, tracker.Size.Y.Offset + 6)) or tp
			hunt.Size = UDim2.fromOffset(tracker.Size.X.Offset, 64)
		end
	end)
	refreshHunt()
	-- O4 / O6 (0.1.298): the open chapter of your Origin's story (OriginChapterService, via the Legends view), under
	-- the hunt card (or the tracker). Tap = Quests -> Legends.
	local chap = New("TextButton", { Name = "ChapterCard", Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(330, 58), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, Parent = tracker.Parent })
	UI.Corner(chap, 12)
	UI.Gradient(chap, T.PanelTop, T.PanelDeep, 90)
	UI.Stroke(chap, T.Gold, 2).Transparency = 0.3
	local ctag = New("Frame", { BackgroundColor3 = T.Gold, Position = UDim2.fromOffset(10, 8), Size = UDim2.fromOffset(62, 20), Parent = chap })
	UI.Corner(ctag, 6)
	local ctagText = UI.Text(ctag, "ORIGIN", 12, Color3.fromRGB(40, 30, 10), "Display", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
	local cName = UI.Text(chap, "", 13, T.Text, "Display", { Position = UDim2.fromOffset(80, 8), Size = UDim2.new(1, -90, 0, 20), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
	local cStep = UI.Text(chap, "", 12, T.Gold, "Bold", { Position = UDim2.fromOffset(10, 32), Size = UDim2.new(1, -20, 0, 20), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
	chap.Activated:Connect(function()
		require(script.Parent.Panels).Open("Quests", { tab = "Legends" })
	end)
	UI.Tooltip(chap, function()
		local a = State.legends and State.legends.chapters and State.legends.chapters.active[1]
		return a and (a.name .. ": " .. (a.text or "")) or ""
	end)
	local chapKey
	RunService.Heartbeat:Connect(function()
		local cv = State.legends and State.legends.chapters
		local a = cv and cv.active and cv.active[1]
		chap.Visible = not Quest.collapsed and a ~= nil
		if not a then
			return
		end
		local key = a.id .. ":" .. a.step .. ":" .. tostring(a.have)
		if key ~= chapKey then
			chapKey = key
			ctagText.Text = "CH " .. a.n
			cName.Text = (a.icon or "🧭") .. " " .. a.name
			cStep.Text = a.text .. ((a.need and a.need > 1) and ("  " .. a.have .. "/" .. a.need) or "")
		end
		local below = hunt.Visible and hunt or (tracker.Visible and tracker or nil)
		local tp = below and below.Position or tracker.Position
		chap.Position = below and (tp + UDim2.fromOffset(0, below.Size.Y.Offset + 6)) or tp
		chap.Size = UDim2.fromOffset(tracker.Size.X.Offset, 58)
	end)
	State.Changed:Connect(function(kind)
		if kind == "profile" then
			paintChests()
			refreshTracker()
			refreshHunt()
		end
	end)
	-- distance readout
	local acc, recheck = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		recheck += dt
		if acc < 0.3 then
			return
		end
		acc = 0
		-- 0.1.459: re-check the objective each second (not on Kill steps: QuestPath keeps it on the locked monster)
		if recheck >= 1 then
			recheck = 0
			local step = data and Quests.ById[data.id or ""]
			if step and not State.questMonster and State.questTarget == autoTarget then
				applyTarget(step)
			end
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and State.questTarget and tracker.Visible then
			local d = (Vector2.new(State.questTarget.X, State.questTarget.Z) - Vector2.new(root.Position.X, root.Position.Z)).Magnitude
			tDist.Text = d < 25 and "here!" or (UI.Format(math.floor(d)) .. "m")
		else
			tDist.Text = ""
		end
	end)
	task.spawn(Net.Request, "QuestState")
end

return Quest
