-- BossBoards (client, 0.1.349-remake, owner): the respawn board BossService puts at a defeated boss's spawn spot
-- (Model tagged "BossRespawnBoard" in workspace.BossRespawnBoards: a faded ghost of the boss + an invisible "Base"
-- part with the "Respawn Boss" ProximityPrompt). Here: the floating label over the ghost (boss name, "Respawns in:",
-- mm:ss counted down from the board's NextSpawn attribute against the server clock) and the prompt's purchase choice
-- (Gems or Robux) that sends Store "Boss Respawn" for THAT boss (StoreBuyGems / StoreBuyRobux with boss = island id).
-- The prompt card itself is styled by Controllers/Interact like every other prompt (tap works on phones).
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local StoreCfg = require(Shared.Config.Store)
local PearlsCfg = require(Shared.Config.Pearls)
local UI = require(script.Parent.Parent.UI.UIKit)
local Audio = require(script.Parent.Audio)

local BossBoards = {}
local TAG = "BossRespawnBoard"
local FONT = Font.fromEnum(Enum.Font.FredokaOne)
local boards = {} -- board Model -> { time = TextLabel }

local item
for _, it in ipairs(StoreCfg.Benefits) do
	if it.id == "BossRespawn" then
		item = it
	end
end

local function label(parent, text, y, h, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromScale(0, y)
	l.Size = UDim2.fromScale(1, h)
	l.FontFace = FONT
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.Parent = parent
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.Color = Color3.fromRGB(15, 18, 28)
	s.Parent = l
	return l
end

local function fmt(left)
	left = math.max(0, math.floor(left + 0.999))
	if left <= 0 then
		return "any moment..."
	end
	if left >= 3600 then
		return string.format("%d:%02d:%02d", left // 3600, (left % 3600) // 60, left % 60)
	end
	return string.format("%02d:%02d", left // 60, left % 60)
end

local function add(board)
	if boards[board] then
		return
	end
	local base = board:WaitForChild("Base", 10)
	if not base or not board.Parent then
		return
	end
	local gh = base:GetAttribute("GhostHeight") or 9
	local bb = Instance.new("BillboardGui")
	bb.Name = "RespawnLabel"
	bb.Adornee = base
	bb.Size = UDim2.fromScale(11, 4.4) -- studs: shrinks with distance like a sign
	bb.StudsOffsetWorldSpace = Vector3.new(0, gh + 0.2, 0)
	bb.MaxDistance = 260
	bb.LightInfluence = 0
	bb.ResetOnSpawn = false
	bb.Parent = base
	label(bb, board:GetAttribute("BossName") or "Boss", 0, 0.4, Color3.new(1, 1, 1))
	label(bb, "Respawns in:", 0.4, 0.28, Color3.fromRGB(225, 230, 240))
	local t = label(bb, "--:--", 0.68, 0.32, Color3.fromRGB(120, 230, 255))
	boards[board] = { time = t }
end

local function remove(board)
	boards[board] = nil
end

-- the purchase choice for one boss
local busy = 0
local function choose(prompt)
	local island = prompt:GetAttribute("BossRespawn")
	if type(island) ~= "string" or not item or os.clock() - busy < 0.6 then
		return
	end
	busy = os.clock()
	local board = prompt:FindFirstAncestorOfClass("Model")
	local name = board and board:GetAttribute("BossName") or "the boss"
	local lv = board and board:GetAttribute("Level")
	local buttons = {
		{ PearlsCfg.Icon .. " " .. item.gems, "primary", function()
			local res = Net.Request("StoreBuyGems", { id = item.id, boss = island })
			-- success is already notified by the server (StoreService grant -> PlayerService.Notify): only show refusals
			if res.msg and not res.ok and not res.throttled then
				UI.Toast(res.msg, "bad")
			end
			if res.ok then
				Audio.Play("Purchase")
			end
		end },
	}
	if item.productId and item.productId ~= 0 then
		table.insert(buttons, { "R$ " .. item.robux, "gold", function()
			local res = Net.Request("StoreBuyRobux", { id = item.id, boss = island })
			if res.msg and not res.throttled then
				UI.Toast(res.msg, res.ok and "good" or "bad")
			end
		end })
	end
	table.insert(buttons, { "Cancel", "secondary" })
	UI.Choose(string.format("Bring %s%s back now?\nIt respawns for everyone on this server.", name, lv and (" (Lv." .. lv .. ")") or ""), buttons)
end

function BossBoards.Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(b)
		task.spawn(add, b)
	end)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	for _, b in ipairs(CollectionService:GetTagged(TAG)) do
		task.spawn(add, b)
	end
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("BossRespawn") then
			choose(prompt)
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		local now = workspace:GetServerTimeNow()
		for board, b in pairs(boards) do
			if not board.Parent then
				boards[board] = nil
			else
				b.time.Text = fmt((board:GetAttribute("NextSpawn") or now) - now)
			end
		end
	end)
end

return BossBoards
