-- PowerBoard (v0.25.118, owner): a wooden leaderboard beside every Bounty Board NPC with the 50 strongest players,
-- ranked by Power. Built locally on each client (display only), two columns of 25; your own row is gold.
-- 0.1.433 (owner): the list is GLOBAL and all-time: Services/PowerBoardService pushes `PowerBoard` { global, rows =
-- { u, p, n } } (best Power of everyone who ever played, up to rank 100). The footer shows your rank. Until the server
-- list arrives (or with DataStores down: global = false) the board shows this server's players.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)

local PowerBoard = {}

local TOP, PER_COL = 50, 25
local boards = {} -- { rows = { {rank, name, power, bg} }, sub, foot }
local server -- last PowerBoard push / request result
local SUB_GLOBAL, SUB_LOCAL = "STRONGEST OF ALL TIME", "STRONGEST IN THIS SERVER"
local GOLD = Color3.fromRGB(255, 220, 110)

local function fmt(n)
	local s = tostring(math.floor(n))
	return s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

local PPS = 22
local dress

-- v0.25.120: map-built boards (World, tag "PowerBoard", part "Board") get the list; a Bounty Board NPC without one
-- nearby (other islands) still gets a local board
local function build(npc)
	if npc:GetAttribute("Role") ~= "BossBoard" or npc:GetAttribute("HasPowerBoard") then
		return
	end
	local root = npc.PrimaryPart or npc:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	for _, m in ipairs(CollectionService:GetTagged("PowerBoard")) do
		if m:IsA("Model") and (m:GetPivot().Position - root.Position).Magnitude < 40 then
			return
		end
	end
	npc:SetAttribute("HasPowerBoard", true)
	local folder = workspace:FindFirstChild("PowerBoards") or Instance.new("Folder")
	folder.Name = "PowerBoards"
	folder.Parent = workspace
	-- to the NPC's right, facing the same way it looks; feet are 2.6 below the root
	local base = root.CFrame * CFrame.new(9.5, -2.6, 0.5)
	-- big enough that 0.5-stud rows read from the plaza (v0.25.118: 9x11 at 60 px/stud was unreadable)
	local W, H = 13, 16
	local function part(size, cf, color, mat)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, true, false, false
		p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat or Enum.Material.Wood
		p.Parent = folder
		return p
	end
	for _, sx in ipairs({ -1, 1 }) do
		part(Vector3.new(0.6, H + 2.2, 0.6), base * CFrame.new(sx * (W / 2 + 0.2), (H + 2.2) / 2, 0.25), Color3.fromRGB(92, 60, 36))
	end
	local board = part(Vector3.new(W, H, 0.4), base * CFrame.new(0, 1.6 + H / 2, 0), Color3.fromRGB(60, 40, 28), Enum.Material.WoodPlanks)
	part(Vector3.new(W + 0.6, 0.5, 0.7), base * CFrame.new(0, 1.6 + H + 0.2, 0), Color3.fromRGB(140, 30, 40))
	part(Vector3.new(W + 0.4, 0.3, 0.6), base * CFrame.new(0, 1.45, 0), Color3.fromRGB(92, 60, 36))
	dress(board)
end

function dress(board)
	if board:GetAttribute("HasPowerList") then
		return
	end
	board:SetAttribute("HasPowerList", true)
	local W, H = board.Size.X, board.Size.Y
	local sg = Instance.new("SurfaceGui")
	sg.Name = "PowerBoard"
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = PPS
	sg.LightInfluence = 0.15
	sg.MaxDistance = 120
	sg.Adornee = board
	sg.ResetOnSpawn = false -- v0.25.119: in PlayerGui it was wiped when the character spawned (blank board)
	sg:SetAttribute("PxKeep", true) -- PixelUI would shrink + refit the text
	sg.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local px = Vector2.new(W * PPS, H * PPS)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(26, 22, 34)
	frame.BorderSizePixel = 0
	frame.Parent = sg
	local function label(parent, text, size, color, pos, sz, align, font)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Font = font or Enum.Font.Arcade
		t.Text = text
		t.TextSize = size
		t.TextColor3 = color
		t.TextXAlignment = align or Enum.TextXAlignment.Left
		t.TextTruncate = Enum.TextTruncate.AtEnd
		t.Position, t.Size = pos, sz
		t.Parent = parent
		return t
	end
	label(frame, "TOP 50 POWER", 20, Color3.fromRGB(255, 210, 90), UDim2.fromOffset(0, 6), UDim2.new(1, 0, 0, 22), Enum.TextXAlignment.Center)
	local sub = label(frame, SUB_LOCAL, 8, Color3.fromRGB(200, 190, 220), UDim2.fromOffset(0, 30), UDim2.new(1, 0, 0, 10), Enum.TextXAlignment.Center)
	local top0, footH = 46, 16
	local rowH = math.floor((px.Y - top0 - footH - 6) / PER_COL)
	local colW = math.floor((px.X - 18) / 2)
	local foot = label(frame, "", 8, GOLD, UDim2.new(0, 0, 1, -footH), UDim2.new(1, 0, 0, footH - 4), Enum.TextXAlignment.Center)
	local b = { rows = {}, sub = sub, foot = foot }
	for i = 1, TOP do
		local col = (i - 1) // PER_COL
		local r = (i - 1) % PER_COL
		local bg = Instance.new("Frame")
		bg.Position = UDim2.fromOffset(6 + col * (colW + 6), top0 + r * rowH)
		bg.Size = UDim2.fromOffset(colW, rowH - 1)
		bg.BackgroundColor3 = r % 2 == 0 and Color3.fromRGB(40, 34, 52) or Color3.fromRGB(34, 29, 45)
		bg:SetAttribute("Bg0", bg.BackgroundColor3)
		bg.BorderSizePixel = 0
		bg.Visible = false
		bg.Parent = frame
		local fs = rowH - 2
		local rank = label(bg, tostring(i), fs, i <= 3 and Color3.fromRGB(255, 210, 90) or Color3.fromRGB(170, 160, 190), UDim2.fromOffset(2, 0), UDim2.new(0, 22, 1, 0), nil, Enum.Font.GothamBold)
		local name = label(bg, "", fs, Color3.new(1, 1, 1), UDim2.fromOffset(24, 0), UDim2.new(1, -78, 1, 0), nil, Enum.Font.GothamBold)
		local power = label(bg, "", fs, Color3.fromRGB(255, 120, 110), UDim2.new(1, -54, 0, 0), UDim2.new(0, 52, 1, 0), Enum.TextXAlignment.Right, Enum.Font.GothamBold)
		b.rows[i] = { bg = bg, rank = rank, name = name, power = power }
	end
	table.insert(boards, b)
end

-- 0.1.101 Hall of Firsts (tag "FirstsBoard", WorldFirstService): each feat and who did it first in the whole game
local firsts = {} -- { [key] = { holder label, count label } }
local function dressFirsts(board)
	if board:GetAttribute("HasFirstsList") then
		return
	end
	board:SetAttribute("HasFirstsList", true)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "FirstsBoard"
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = PPS
	sg.LightInfluence = 0.15
	sg.MaxDistance = 120
	sg.Adornee = board
	sg.ResetOnSpawn = false
	sg:SetAttribute("PxKeep", true)
	sg.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(34, 26, 20)
	frame.BorderSizePixel = 0
	frame.Parent = sg
	local function label(text, size, color, pos, sz, align)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.GothamBold
		t.Text, t.TextSize, t.TextColor3 = text, size, color
		t.TextXAlignment = align or Enum.TextXAlignment.Left
		t.TextTruncate = Enum.TextTruncate.AtEnd
		t.Position, t.Size = pos, sz
		t.Parent = frame
		return t
	end
	label("HALL OF FIRSTS", 20, Color3.fromRGB(255, 210, 90), UDim2.fromOffset(0, 6), UDim2.new(1, 0, 0, 22), Enum.TextXAlignment.Center)
	label("FIRST IN THE WHOLE SEA", 8, Color3.fromRGB(220, 200, 170), UDim2.fromOffset(0, 30), UDim2.new(1, 0, 0, 10), Enum.TextXAlignment.Center)
	local list = require(ReplicatedStorage.Shared.Config.WorldFirsts).List
	local top0 = 46
	local rowH = math.floor((board.Size.Y * PPS - top0 - 6) / #list)
	for i, e in ipairs(list) do
		local y = top0 + (i - 1) * rowH
		local fs = math.min(12, rowH - 4)
		label(e.label, fs, Color3.new(1, 1, 1), UDim2.fromOffset(8, y), UDim2.new(0.5, -8, 0, rowH), nil)
		local who = label("nobody yet", fs, Color3.fromRGB(150, 140, 130), UDim2.new(0.5, 0, 0, y), UDim2.new(0.5, -8, 0, rowH), Enum.TextXAlignment.Right)
		firsts[e.key] = firsts[e.key] or {}
		table.insert(firsts[e.key], who)
	end
end

local function refreshFirsts()
	if not next(firsts) then
		return
	end
	local res = Net.Request("WorldFirsts")
	if not (res and res.ok and type(res.data) == "table") then
		return
	end
	for _, e in ipairs(res.data) do
		for _, who in ipairs(firsts[e.key] or {}) do
			who.Text = e.holder and (e.holder .. (e.n > 1 and ("  +" .. (e.n - 1)) or "")) or "nobody yet"
			who.TextColor3 = e.holder and Color3.fromRGB(255, 210, 90) or Color3.fromRGB(150, 140, 130)
		end
	end
end

-- this server's players by their Power attribute (before the server list arrives / DataStores down)
local function localRows()
	local list = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local pw = pl:GetAttribute("Power")
		if type(pw) == "number" then
			table.insert(list, { u = pl.UserId, p = pw, n = pl.DisplayName })
		end
	end
	table.sort(list, function(a, b)
		if a.p ~= b.p then
			return a.p > b.p
		end
		return a.u < b.u
	end)
	return list
end

local function refresh()
	local me = Players.LocalPlayer
	local isGlobal = server ~= nil and server.global == true
	local rows = isGlobal and server.rows or localRows()
	local myRank, myPower
	for i, e in ipairs(rows) do
		if e.u == me.UserId then
			myRank, myPower = i, e.p
			break
		end
	end
	local foot = ""
	if myRank then
		foot = "YOUR RANK: " .. myRank .. "   POWER " .. fmt(myPower)
	elseif isGlobal and type(me:GetAttribute("Power")) == "number" then
		foot = "YOUR RANK: " .. #rows .. "+" -- below the fetched top (PowerBoardService.FetchTop)
	end
	for _, b in ipairs(boards) do
		b.sub.Text = isGlobal and SUB_GLOBAL or SUB_LOCAL
		b.foot.Text = foot
		for i, row in ipairs(b.rows) do
			local e = rows[i]
			row.bg.Visible = e ~= nil
			if e then
				local mine = e.u == me.UserId
				row.name.Text = (mine and me.DisplayName) or e.n or ("Sailor " .. tostring(e.u))
				row.name.TextColor3 = mine and GOLD or Color3.new(1, 1, 1)
				row.bg.BackgroundColor3 = mine and Color3.fromRGB(78, 62, 30) or (row.bg:GetAttribute("Bg0") or row.bg.BackgroundColor3)
				row.power.Text = fmt(e.p)
			end
		end
	end
end

PowerBoard.Dress = dress -- tools/ui_harness.luau dresses a board for the power_board snapshots

function PowerBoard.SetData(data)
	if type(data) == "table" and type(data.rows) == "table" then
		server = data
		pcall(refresh)
	end
end

function PowerBoard.Start()
	local function dressModel(m)
		local b = m:FindFirstChild("Board")
		if b and b:IsA("BasePart") then
			dress(b)
		end
	end
	for _, m in ipairs(CollectionService:GetTagged("PowerBoard")) do
		dressModel(m)
	end
	CollectionService:GetInstanceAddedSignal("PowerBoard"):Connect(function(m)
		task.defer(dressModel, m)
	end)
	local function dressFirstsModel(m)
		local b = m:FindFirstChild("Board")
		if b and b:IsA("BasePart") then
			dressFirsts(b)
		end
	end
	for _, m in ipairs(CollectionService:GetTagged("FirstsBoard")) do
		dressFirstsModel(m)
	end
	CollectionService:GetInstanceAddedSignal("FirstsBoard"):Connect(function(m)
		task.defer(dressFirstsModel, m)
	end)
	task.spawn(function()
		while true do
			pcall(refreshFirsts)
			task.wait(60)
		end
	end)
	for _, m in ipairs(CollectionService:GetTagged("NPC")) do
		build(m)
	end
	CollectionService:GetInstanceAddedSignal("NPC"):Connect(function(m)
		task.defer(build, m)
	end)
	Net.OnPush("PowerBoard", PowerBoard.SetData)
	task.spawn(function()
		local res = Net.Request("PowerBoard")
		if res and res.ok then
			PowerBoard.SetData(res.data)
		end
	end)
	task.spawn(function()
		while true do
			pcall(refresh)
			task.wait(3)
		end
	end)
end

return PowerBoard
