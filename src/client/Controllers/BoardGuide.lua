-- BoardGuide (0.1.435-remake, owner 12 Dec: "the Bounty Hunter's board quest must take the player to see the Bounty
-- Board"): while a "Talk to the Bounty Board" step is open, either the main quest step (UI/Quest sets
-- State.questBoard) or the current step of one of your Origin chapters (State.legends.chapters.active +
-- Config/OriginChapters), the board gets a gold always-on-top pin "BOUNTY BOARD  Nm" and a compass mark (Readability
-- reads BoardGuide.Target()). The first time you come within GameConfig.BoardGuide.ZoomRange of the board for that
-- step, the camera glides over to look at it for a moment and comes back (any key / tap skips; never while another
-- camera show is running). Numbers: GameConfig.BoardGuide.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Chapters = require(Shared.Config.OriginChapters)
local State = require(script.Parent.Parent.State)

local BoardGuide = {}

local CFG = GameConfig.BoardGuide
local GOLD = Color3.fromRGB(255, 214, 90)
local player = Players.LocalPlayer
local current -- { key, island, model }
local pin, pinText
local zoomed = {} -- step key -> true (the camera showed it once this session)
local busy = false

-- the open board step, main quest first: { key, island } or nil
local function openStep()
	local q = State.questBoard
	if q then
		return q
	end
	local cv = State.legends and State.legends.chapters
	for _, a in ipairs(cv and cv.active or {}) do
		local ch = Chapters.Chapters[a.id]
		local st = ch and ch.steps[a.step]
		local g = st and st.goal
		if g and g.kind == "Talk" and g.target == "BossBoard" then
			return { key = "c:" .. a.id .. ":" .. a.step, island = g.island }
		end
	end
	return nil
end

-- the Bounty Board NPC on that island (any board when the step names no island), nearest to you
local function boardOf(island)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local best, bestD
	for _, m in ipairs(CollectionService:GetTagged("NPC")) do
		if m:GetAttribute("Role") == "BossBoard" and (island == nil or m:GetAttribute("Island") == island) and m:IsDescendantOf(workspace) then
			local d = root and (m:GetPivot().Position - root.Position).Magnitude or 0
			if not bestD or d < bestD then
				best, bestD = m, d
			end
		end
	end
	return best
end

local function clearPin()
	if pin then
		pin:Destroy()
	end
	pin, pinText = nil, nil
end

local function makePin(model)
	clearPin()
	local bb = Instance.new("BillboardGui")
	bb.Name = "GVBoardPin"
	bb.AlwaysOnTop = true
	bb.MaxDistance = math.huge
	bb.Size = UDim2.fromOffset(190, 40)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	bb.Adornee = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	pinText = Instance.new("TextLabel")
	pinText.BackgroundTransparency = 1
	pinText.Size = UDim2.fromScale(1, 1)
	pinText.Font = Enum.Font.Arcade
	pinText.TextScaled = true
	pinText.TextColor3 = GOLD
	pinText.TextStrokeTransparency = 0.2
	pinText.Parent = bb
	bb.Parent = player:FindFirstChildOfClass("PlayerGui")
	pin = bb
end

-- the camera glides to the board, holds, and returns (TrainingStage's tour does the same)
local function zoomTo(model)
	local cam = workspace.CurrentCamera
	if busy or not cam or cam.CameraType == Enum.CameraType.Scriptable then
		return false
	end
	busy = true
	local saved = { cf = cam.CFrame, kind = cam.CameraType }
	local skip = false
	local conn = UserInputService.InputBegan:Connect(function(io)
		local t = io.UserInputType
		if t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			skip = true
		end
	end)
	local pivot = model:GetPivot()
	local head = pivot.Position + Vector3.new(0, 2.5, 0)
	local look = Vector3.new(pivot.LookVector.X, 0, pivot.LookVector.Z)
	look = look.Magnitude > 0.1 and look.Unit or Vector3.new(0, 0, -1)
	local eye = head + look * CFG.Back + Vector3.new(0, CFG.Up, 0)
	cam.CameraType = Enum.CameraType.Scriptable
	local tw = TweenService:Create(cam, TweenInfo.new(CFG.Fly, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = CFrame.lookAt(eye, head) })
	tw:Play()
	local t0 = os.clock()
	while os.clock() - t0 < CFG.Fly + CFG.Hold and not skip do
		task.wait(0.05)
	end
	tw:Cancel()
	local back = TweenService:Create(cam, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = saved.cf })
	back:Play()
	back.Completed:Wait()
	cam.CameraType = saved.kind == Enum.CameraType.Scriptable and Enum.CameraType.Custom or saved.kind
	conn:Disconnect()
	busy = false
	return true
end

-- where the board of the open board step stands (for the compass strip); nil when no such step is open
function BoardGuide.Target()
	return current and current.model and current.model.Parent and current.model:GetPivot().Position or nil
end

function BoardGuide.Start()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.3 then
			return
		end
		acc = 0
		local step = openStep()
		if not step then
			if current then
				current = nil
				clearPin()
			end
			return
		end
		if not current or current.key ~= step.key or not (current.model and current.model.Parent) then
			current = { key = step.key, island = step.island, model = boardOf(step.island) }
			if current.model then
				makePin(current.model)
			else
				clearPin()
			end
		end
		local model = current.model
		if not model then
			return
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local d = root and (model:GetPivot().Position - root.Position).Magnitude
		if pinText then
			pinText.Text = "BOUNTY BOARD" .. (d and ("  " .. math.floor(d) .. "m") or "")
		end
		if d and d <= CFG.ZoomRange and not zoomed[current.key] and not busy then
			local key = current.key
			zoomed[key] = true
			task.spawn(function()
				if not zoomTo(model) then
					zoomed[key] = nil -- the camera was busy: try again next time
				end
			end)
		end
	end)
end

return BoardGuide
