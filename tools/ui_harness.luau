-- UI harness: runs the real client UI code headlessly in Lune with mocked Roblox services,
-- builds the HUD, opens every window, reports runtime errors, and dumps each screen's GUI tree
-- to JSON (rendered to PNG by tools/ui_render.js).
--   lune run tools/ui_harness.luau build/GrandVoyage.rbxlx out_dir
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")

local placePath = process.args[1] or "build/GrandVoyage.rbxlx"
local outDir = process.args[2] or "build/ui"
-- third arg "phone" simulates a phone in landscape: small viewport, touch only, Roblox top bar inset
local PHONE = process.args[3] == "phone"
local VIEW = PHONE and roblox.Vector2.new(844, 390) or roblox.Vector2.new(1600, 900)
local TOPBAR = PHONE and 48 or 58
fs.writeDir(outDir)
local place = roblox.deserializePlace(fs.readFile(placePath))
local Instance, Vector2, Vector3, UDim2, Color3 = roblox.Instance, roblox.Vector2, roblox.Vector3, roblox.UDim2, roblox.Color3

-- ===== signals =====
local function Signal()
	local s = { conns = {} }
	function s:Connect(f)
		table.insert(self.conns, f)
		return { Disconnect = function() end, Connected = true }
	end
	s.Once = s.Connect
	function s:Fire(...)
		for _, f in self.conns do
			-- Lune throws on reading .Parent of destroyed Instances (Roblox returns nil); ignore that here
			local ok, err = pcall(f, ...)
			if not ok and not string.find(tostring(err), "destroyed") then
				print("[signal error]", err)
			end
		end
	end
	function s:Wait() end
	return s
end
local dummy = Signal()
for _, ev in { "MouseEnter", "MouseLeave", "MouseButton1Down", "MouseButton1Up", "MouseButton1Click", "MouseButton2Click", "Activated", "Destroying", "FocusLost", "InputBegan", "InputEnded", "Changed", "Triggered", "Touched", "Died", "OnClientEvent", "OnClientInvoke", "Completed", "ChildAdded", "ChildRemoved", "AncestryChanged" } do
	roblox.implementProperty("Instance", ev, function()
		return dummy
	end)
end
local bindSig = Signal()
roblox.implementProperty("BindableEvent", "Event", function()
	return bindSig
end)
roblox.implementMethod("BindableEvent", "Fire", function(_, ...)
	bindSig:Fire(...)
end)
roblox.implementMethod("Instance", "GetPropertyChangedSignal", function()
	return dummy
end)
roblox.implementMethod("Instance", "GetAttributeChangedSignal", function()
	return dummy
end)
roblox.implementMethod("Instance", "WaitForChild", function(self, n)
	return self:FindFirstChild(n)
end)
roblox.implementMethod("Sound", "Play", function() end)
roblox.implementMethod("ParticleEmitter", "Emit", function() end)
roblox.implementMethod("Sound", "Stop", function() end)
roblox.implementMethod("Camera", "ViewportPointToRay", function()
	return { Origin = Vector3.new(0, 50, 0), Direction = Vector3.new(0, -1, 0) }
end)
roblox.implementMethod("Camera", "WorldToViewportPoint", function()
	return Vector3.new(800, 450, 10), true
end)
roblox.implementProperty("Camera", "ViewportSize", function()
	return VIEW
end)
roblox.implementMethod("Workspace", "GetServerTimeNow", function()
	return os.clock()
end)
roblox.implementMethod("Workspace", "Raycast", function()
	return nil
end)
roblox.implementMethod("Model", "PivotTo", function() end)
roblox.implementMethod("Model", "GetPivot", function()
	return roblox.CFrame.new()
end)
roblox.implementMethod("Model", "ScaleTo", function() end)
roblox.implementMethod("Model", "GetBoundingBox", function()
	return roblox.CFrame.new(), roblox.Vector3.new(4, 4, 4)
end)
roblox.implementMethod("Model", "GetExtentsSize", function()
	return roblox.Vector3.new(4, 4, 4)
end)

local realWs = place:GetService("Workspace")
local camera = {
	ViewportSize = VIEW,
	CFrame = roblox.CFrame.new(0, 50, 50),
	Focus = roblox.CFrame.new(),
	FieldOfView = 70,
	GetPropertyChangedSignal = function()
		return dummy
	end,
	ViewportPointToRay = function()
		return { Origin = Vector3.new(0, 50, 0), Direction = Vector3.new(0, -1, 0) }
	end,
	WorldToViewportPoint = function()
		return Vector3.new(800, 450, 10), true
	end,
}
local ws = realWs

-- ===== player =====
local playerGui = Instance.new("Folder")
playerGui.Name = "PlayerGui"
local attrs = {}
local player = setmetatable({
	UserId = 1527424396,
	DisplayName = "Treezaa2",
	Name = "Treezaa2",
	Character = nil,
	CharacterAdded = Signal(),
	CameraMaxZoomDistance = 120,
	Parent = true,
}, {})
function player:GetAttribute(k)
	return attrs[k]
end
-- 0.1.158: per-attribute change signals (the faction shop windows follow RepTier_<faction> live)
local attrSigs = {}
function player:SetAttribute(k, v)
	local old = attrs[k]
	attrs[k] = v
	if old ~= v and attrSigs[k] then
		-- called directly (no pcall) so a failing listener is a harness error
		for _, f in attrSigs[k].conns do
			f()
		end
	end
end
function player:WaitForChild(n)
	return n == "PlayerGui" and playerGui or nil
end
function player:FindFirstChild(n)
	return n == "PlayerGui" and playerGui or nil
end
function player:GetAttributeChangedSignal(k)
	attrSigs[k] = attrSigs[k] or Signal()
	return attrSigs[k]
end

-- ===== services =====
local renderStepped = Signal()
local services = {
	Players = { LocalPlayer = player, PlayerAdded = dummy, PlayerRemoving = dummy },
	RunService = { RenderStepped = renderStepped, Heartbeat = renderStepped, Stepped = renderStepped, IsStudio = function() return true end, IsServer = function() return false end, IsClient = function() return true end },
	GuiService = { TopbarInset = { Max = Vector2.new(VIEW.X, TOPBAR), Min = Vector2.new(120, 0) }, GetPropertyChangedSignal = function() return dummy end, GetGuiInset = function() return Vector2.new(0, TOPBAR), Vector2.new(0, 0) end },
	UserInputService = { TouchEnabled = PHONE, KeyboardEnabled = not PHONE, MouseEnabled = not PHONE, TouchTapInWorld = dummy, JumpRequest = dummy, InputBegan = dummy, InputEnded = dummy, InputChanged = dummy, TouchPinch = dummy, GetMouseLocation = function() return Vector2.new(0, 0) end, GetGamepadState = function() return {} end, MouseIconEnabled = true },
	TweenService = {
		Create = function(_, inst, _info, props)
			return {
				Play = function()
					for k, v in props do
						pcall(function()
							inst[k] = v
						end)
					end
				end,
				Cancel = function() end,
				Completed = dummy,
			}
		end,
	},
	CollectionService = { GetTagged = function() return {} end, GetInstanceAddedSignal = function() return dummy end, AddTag = function() end, HasTag = function() return false end },
	StarterGui = { SetCoreGuiEnabled = function() end, SetCore = function() end },
	Debris = { AddItem = function() end },
	MarketplaceService = { PromptProductPurchase = function() end, PromptGamePassPurchase = function() end },
	Lighting = place:GetService("Lighting"),
	SoundService = place:GetService("SoundService"),
	ReplicatedStorage = place:GetService("ReplicatedStorage"),
	Workspace = ws,
}
-- parenting to the proxy is not possible; parent workspace objects to the real Workspace
local _ = realWs
function services.Players:GetPlayers()
	return { player }
end
function services.Players:GetPlayerByUserId(uid)
	return uid == player.UserId and player or nil
end
function services.Players:GetUserThumbnailAsync()
	return ""
end
local game = setmetatable({}, {
	__index = function(_, k)
		if k == "GetService" then
			return function(_, name)
				return services[name] or place:GetService(name)
			end
		end
		if k == "CreatorId" then
			return 1527424396
		end
		return place[k]
	end,
})

-- ===== network =====
local RS = place:GetService("ReplicatedStorage")
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = RS
for _, n in { { "RemoteFunction", "Request" }, { "RemoteEvent", "Push" }, { "RemoteEvent", "FX" }, { "RemoteEvent", "FXR" }, { "RemoteEvent", "ShipInput" } } do
	local r = Instance.new(n[1])
	r.Name = n[2]
	r.Parent = remotes
end
local fakeResponses = {
	StallView = { ok = true, data = { title = "Cheap Cards!", seller = "Pirate King", items = { { index = 1, id = "WildBoarCard", qty = 2, price = 5000 }, { index = 2, id = "Sword_Keen", refine = 5, cards = {}, qty = 1, price = 90000 } } } },
	PearlInfo = { ok = true, data = { pearls = 840, bound = 120, earnedToday = 75, cap = 300, canTrade = true, perks = {}, products = { { productId = 0, pearls = 100, name = "Pouch of Pearls" }, { productId = 0, pearls = 550, name = "Chest of Pearls" } } } },
	MenuSlots = { ok = true, data = { bank = 2, locked = { false, false, true }, slots = { { look = { hair = 18, eyes = 6, mouth = 2, shirt = 6, pants = 1, shoes = 2, hair1 = "F4F4F4" }, heritage = "Skyborn", variant = 3, spins = 1, level = 12, class = "Brawler", jobLevel = 9, played = 5 }, false, false } } },
	MenuSpin = { ok = true, data = { heritage = "Cinderwing", variant = 1, bank = 1, summary = { look = {}, heritage = "Cinderwing", variant = 1, spins = 0, level = 1, class = "Brawler", jobLevel = 1, played = 0 } } },
	MenuSaveLook = { ok = true, data = { look = {}, heritage = "Islander", variant = 1, spins = 3, level = 1, class = "Brawler", jobLevel = 1, played = 0 } },
	StoreInfo = { ok = true, data = { gems = 960, boosts = { exp = os.time() + 600 }, tokens = { FruitRemover = 1 } } },
	GuildList = { ok = true, data = { { id = "a", name = "Sea Wolves", faction = "Pirate", count = 12 }, { id = "b", name = "Blue Anchor", faction = "Marine", count = 8 } } },
	-- 0.1.434: the Bounty Board's wanted wall (one hunted, one PvP OFF, one on cooldown)
	BountyList = { ok = true, data = { mine = 101, min = 20000, list = {
		{ userId = 101, name = "SaltyJack", level = 34, bounty = 48000, faction = "Pirate", near = "Smuggler's Hollow", hunting = true, shield = 0, cooldown = 0, pvp = true, reward = 3840 },
		{ userId = 102, name = "Marlin", level = 22, bounty = 21500, faction = "Pirate", near = "the sea near Daybreak", hunting = false, shield = 0, cooldown = 0, pvp = false, reward = 2000 },
		{ userId = 103, name = "Coraline", level = 15, bounty = 6400, faction = "Pirate", near = "Daybreak", hunting = false, shield = 0, cooldown = 0, pvp = true, reward = 512 },
		{ userId = 104, name = "Bosun Pike", level = 9, bounty = 900, faction = "None", near = "Daybreak", hunting = false, shield = 0, cooldown = 1500, pvp = true, reward = 72 },
	} } },
}
roblox.implementMethod("RemoteFunction", "InvokeServer", function(_, action)
	return fakeResponses[action] or { ok = true }
end)
roblox.implementMethod("RemoteEvent", "FireServer", function() end)

-- ===== task (no real scheduling: loops park forever, delays are dropped) =====
local errors = {}
local trackWaits, sleepers = false, {}
local fakeTask = {
	spawn = function(f, ...)
		local co = coroutine.create(f)
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			print("[task.spawn error]", err)
		end
	end,
	defer = function(f, ...)
		pcall(f, ...)
	end,
	delay = function() end,
	wait = function()
		if trackWaits then
			table.insert(sleepers, coroutine.running())
		end
		coroutine.yield()
	end,
}
-- resume the tracked sleepers (each task.wait() = one frame) until cond() or the time runs out
local function pump(seconds, cond)
	local t0 = os.clock()
	while #sleepers > 0 and os.clock() - t0 < seconds and not (cond and cond()) do
		local list = sleepers
		sleepers = {}
		for _, co in list do
			if coroutine.status(co) == "suspended" then
				local ok, err = coroutine.resume(co)
				if not ok then
					print("[task error]", err)
					table.insert(errors, "task: " .. tostring(err))
				end
			end
		end
	end
end

-- ===== module loader =====
local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] ~= nil then
		return cache[key]
	end
	local env = setmetatable({
		script = mod, require = req, game = game, workspace = ws, task = fakeTask, tick = os.clock,
		Instance = Instance, Vector2 = Vector2, Vector3 = Vector3, CFrame = roblox.CFrame, Color3 = Color3, UDim = roblox.UDim, UDim2 = UDim2,
		Enum = roblox.Enum, Font = roblox.Font, ColorSequence = roblox.ColorSequence, ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		NumberSequence = roblox.NumberSequence, NumberSequenceKeypoint = roblox.NumberSequenceKeypoint, NumberRange = roblox.NumberRange,
		TweenInfo = { new = function(...) return { ... } end }, RaycastParams = { new = function() return {} end },
		PhysicalProperties = roblox.PhysicalProperties, Random = { new = function() return { NextNumber = function(_, a, b) return (a or 0) + math.random() * ((b or 1) - (a or 0)) end, NextInteger = function(_, a, b) return math.random(a, b) end } end },
		warn = function(...) print("[warn]", ...) end,
	}, { __index = getfenv() })
	env.__cam = camera
	local src = string.gsub(mod.Source, "workspace%.CurrentCamera", "__cam")
	local fn = luau.load(src, { debugName = key, environment = env })
	local r = fn()
	cache[key] = r
	return r
end

local client = place:GetService("StarterPlayer").StarterPlayerScripts.Client
local function mod(path)
	local m = client
	for part in string.gmatch(path, "[^%.]+") do
		m = m:FindFirstChild(part)
	end
	return req(m)
end

-- ===== fake player data =====
local Shared = RS.Shared
local Formulas = req(Shared.Modules.Formulas)
local State = mod("State")
local profile = {
	class = "Swordsman", baseLevel = 34, baseExp = 0, jobLevel = 22, jobExp = 0, statPoints = 6, skillPoints = 3, styles = { Brawler = true, Swordsman = true, Cook = true }, styleGifts = { Brawler = true, Swordsman = true }, stylesV = 1, -- 0.1.437: Sniper unlearned (LEARN), Cook learned without its gift (TAKE)
	stats = { VIT = 28, END = 22, WIL = 6, WPN = 34, MAR = 0, FRU = 0 },
	skills = { Bash = 3, FirstAid = 1, OniSlash = 5, TornadoCut = 3, FlyingSlash = 2, IronBody = 1 },
	skillBar = { "OniSlash", "TornadoCut", "FlyingSlash", "IronBody", "FirstAid" },
	autoSkills = { OniSlash = true, TornadoCut = true, F_FireFist = true },
	fruit = { id = "Blaze", mastery = 27, exp = 40 },
	toki = { rolled = true, Conqueror = { color = "#7A3CFF" } }, tokiColorPick = { Conqueror = true },
	daily = { day = "20261116", bonusClaimed = false, list = { { id = "HuntLocal", kind = "Kill", target = "MarineRifleman", targetName = "Marine Rifleman", count = 30, progress = 30, claimed = false }, { id = "Skills", kind = "Skill", count = 40, progress = 12, claimed = false }, { id = "Sink", kind = "Sink", count = 3, progress = 3, claimed = true } } },
	ach = { counters = { Kill = 640, Sink = 12, Refine = 9 }, done = { Hunter1 = true, Sink1 = true, Fruit1 = true, Pet1 = true, Level30 = true, Crabs = true }, claimed = { Hunter1 = true, Fruit1 = true } }, title = "Crabs",
	pets = { { uid = "pet1", species = "Parrot", level = 22, exp = 300, stage = 2, pal = { a = 2, b = 1, c = 3 }, name = "Captain Biscuit", named = true }, { uid = "pet2", species = "Duck", level = 9, exp = 40, stage = 1, pal = { a = 5, b = 2, c = 1, hat = 2, neck = 3, mark = 4 } } }, activePet = "pet1", petsV = 3,
	classProgress = { Brawler = { jobLevel = 10, jobExp = 0 } }, classSwitches = 1,
	inventory = {
		{ uid = "fr1", id = "Fruit_Haze", qty = 1 },
		{ uid = "w", id = "Sword_Master", qty = 1, refine = 7, cards = { "WildBoarCard" } },
		{ uid = "a", id = "MarineCoat", qty = 1, refine = 4, cards = {} },
		{ uid = "h", id = "SunHat", qty = 1, refine = 0, cards = {} },
		{ uid = "c1", id = "CaptainConfettiCard", qty = 1 },
		{ uid = "c2", id = "LeviathanCard", qty = 1 },
		{ uid = "c3", id = "PirateCaptainCard", qty = 1 },
		{ uid = "m1", id = "MeatOnBone", qty = 24 },
		{ uid = "m2", id = "TidecoreShard", qty = 5 },
		{ uid = "m3", id = "TreasureWood", qty = 1 },
		{ uid = "m4", id = "Wood", qty = 120 },
		{ uid = "m5", id = "RefineGuard", qty = 1 },
		{ uid = "w2", id = "Sword_Grand", qty = 1, refine = 0, cards = {} },
	},
	equipment = { weapon = "w", armor = "a", headgear = "h" },
	beli = 1284500, faction = "Pirate", bounty = 38000000, merit = 0,
	ships = { req(Shared.Modules.ShipStats).StarterDesign() }, activeShip = 1, shipSunk = false, crew = 4,
	unlocked = { Daybreak = true, ConchBay = true, Marmalade = true, Honeyslope = true },
	settings = { autoPotionPct = 35 }, guildId = "a",
}
local derived = Formulas.Compute(profile, {})
for k, v in { Level = 34, JobLevel = 22, BaseExp = 26000, BaseExpNext = 45000, JobExp = 9000, JobExpNext = 21000, Beli = profile.beli, Faction = "Pirate", Bounty = profile.bounty, Merit = 0, StatPoints = 6, SkillPoints = 3, Class = "Swordsman", ClassName = "Swordsman", SP = 120, MaxSP = derived.maxSp, GuildName = "Sea Wolves", Buffs = "IronBody" } do
	attrs[k] = v
end
State.profile = profile
State.derived = derived
-- 0.1.298: a Legends view with an open Origin chapter (choice step) + a finished one, for Quests -> Legends + the tracker card
State.legends = { active = {}, done = {}, hidden = 3, rewinds = 0, chapters = { origin = "Castaway", next = "Chapter 3 opens at Lv 45",
	active = { { id = "Ch2_Castaway", n = 2, name = "Which Flag?", icon = "🧭", tier = 2, intro = "Three letters, three flags.", text = "Choose whose letter you answer", step = 4, steps = 4, have = 0, need = 1,
		choices = { { id = "navy", label = "The Marines" }, { id = "pirate", label = "The Black Flag" }, { id = "own", label = "My own course" } } } },
	done = { { id = "Ch2_Outlaw", n = 2, name = "Three Jobs for Rumhold", icon = "🏴", text = "Rumhold owes you.", title = "SwornToRumhold" } } } }
-- GUI v2 phase C: you lead, two others (HUD party list rows with colour dots, Crew window Party tab with KICK)
State.party = { { name = "Treezaa2", leader = true, userId = 1527424396 }, { name = "NamiFan", leader = false, userId = 2 }, { name = "SaltyPete", leader = false, userId = 3 } }
State.guild = { id = "a", name = "Sea Wolves", faction = "Pirate", level = 3, leader = 1527424396, members = { ["1527424396"] = { name = "Treezaa2", rank = "Leader" }, ["2"] = { name = "NamiFan", rank = "Member" } } }
State.bossBoard = { list = { { island = "Conch Bay", name = "Axe-Arm Captain", level = 22, alive = true, nextSpawn = 0 }, { island = "Marmalade Town", name = "Captain Confetti", level = 32, alive = false, nextSpawn = 600 } }, serverTime = 0, receivedAt = os.clock() }
State.guildWar = { active = false, forts = { { name = "Fort Driftwood", owner = "Sea Wolves", faction = "Pirate" }, { name = "Fort Tidebreak", owner = "-", faction = "None" } } }

-- ===== dump =====
local function enumName(e)
	return e and e.Name or nil
end
local function udim2(u)
	return { u.X.Scale, u.X.Offset, u.Y.Scale, u.Y.Offset }
end
local function color(c)
	return { math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255) }
end
local function seq(s)
	local out = {}
	for _, k in s.Keypoints do
		table.insert(out, { k.Time, k.Value ~= nil and (typeof(k.Value) == "number" and k.Value or color(k.Value)) or 0 })
	end
	return out
end
local function dump(inst)
	local n = { cls = inst.ClassName, name = inst.Name, children = {}, mods = {} }
	local function try(k, f)
		local ok, v = pcall(function()
			return inst[k]
		end)
		if ok and v ~= nil then
			n[k] = f and f(v) or v
		end
	end
	if inst:IsA("GuiObject") then
		try("Size", udim2)
		try("Position", udim2)
		try("AnchorPoint", function(v) return { v.X, v.Y } end)
		try("Visible")
		try("BackgroundColor3", color)
		try("BackgroundTransparency")
		try("ZIndex")
		try("LayoutOrder")
		try("Rotation")
		try("ClipsDescendants")
		try("AutomaticSize", enumName)
		if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
			try("Image")
			try("ImageColor3", color)
			try("ImageTransparency")
			try("ImageRectOffset", function(v) return { v.X, v.Y } end)
			try("ImageRectSize", function(v) return { v.X, v.Y } end)
			try("ScaleType", enumName)
		end
		if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
			try("Text")
			try("TextColor3", color)
			try("TextSize")
			try("TextScaled")
			try("TextXAlignment", enumName)
			try("TextYAlignment", enumName)
			try("TextTransparency")
			try("TextWrapped")
			try("TextStrokeTransparency")
			try("TextStrokeColor3", color)
			try("FontFace", function(v) return v.Family end)
			try("PlaceholderText")
		end
	elseif inst:IsA("UICorner") then
		n.radius = { inst.CornerRadius.Scale, inst.CornerRadius.Offset }
	elseif inst:IsA("UIStroke") then
		n.color = color(inst.Color)
		n.thickness = inst.Thickness
		n.mode = inst.ApplyStrokeMode.Name
		n.transparency = inst.Transparency
		n.enabled = inst.Enabled
	elseif inst:IsA("UIGradient") then
		n.colorSeq = seq(inst.Color)
		n.transSeq = seq(inst.Transparency)
		n.rotation = inst.Rotation
		n.enabled = inst.Enabled
	elseif inst:IsA("UIPadding") then
		n.pad = { inst.PaddingTop.Offset, inst.PaddingRight.Offset, inst.PaddingBottom.Offset, inst.PaddingLeft.Offset }
	elseif inst:IsA("UIListLayout") then
		n.dir = inst.FillDirection.Name
		n.padding = inst.Padding.Offset
		n.halign = inst.HorizontalAlignment.Name
		n.valign = inst.VerticalAlignment.Name
	elseif inst:IsA("UIGridLayout") then
		n.cell = { inst.CellSize.X.Offset, inst.CellSize.Y.Offset }
		n.cellScale = { inst.CellSize.X.Scale, inst.CellSize.Y.Scale }
		n.cellPad = { inst.CellPadding.X.Offset, inst.CellPadding.Y.Offset }
	elseif inst:IsA("UIScale") then
		n.scale = inst.Scale
	elseif inst:IsA("UITextSizeConstraint") then
		n.max = inst.MaxTextSize
	end
	for _, c in inst:GetChildren() do
		table.insert(n.children, dump(c))
	end
	return n
end

local UI = mod("UI.UIKit")
-- 0.1.357: GV_GLOSS=soft|strong renders the bars in that gloss style (before / soft / strong comparison sheets)
pcall(function()
	local style = process.env.GV_GLOSS
	if style and style ~= "" then
		mod("UI.BarGloss").Style = style
	end
end)
local shots = {}
-- PixelUI (pixel font sizes x0.82, fixed text -> fit-to-box) runs on DescendantAdded in the game; the harness has no
-- such events, so it is applied to every object right before a snapshot (0.1.141: renders match the game's sizes)
local PixelUI = mod("UI.PixelUI")
local function pixelize(root)
	for _, d in (root or UI.Root):GetDescendants() do
		pcall(PixelUI.Apply, d)
	end
end
local function snapshot(name, root)
	for _ = 1, 4 do
		renderStepped:Fire(0.1)
	end
	pixelize(root)
	fs.writeFile(outDir .. "/" .. name .. ".json", serde.encode("json", dump(root or UI.Root)))
	table.insert(shots, name)
	print("[snap]", name)
end

local function step(label, f)
	local ok, err = pcall(f)
	if not ok then
		table.insert(errors, label .. ": " .. tostring(err))
		print("[ERROR]", label, err)
	end
	return ok
end

local Settings = mod("Controllers.Settings")
local Panels = mod("UI.Panels")
local HUD = mod("UI.HUD")
local Readability = mod("Controllers.Readability")
step("Settings.Start", Settings.Start)
step("HUD.Start", HUD.Start)
step("Readability.Start", Readability.Start)
step("Sailing.Start", mod("Controllers.Sailing").Start)
step("Builder.Start", mod("Controllers.Builder").Start)
step("Combat.Start", mod("Controllers.Combat").Start)
step("VFX.Start", mod("Controllers.VFX").Start)
local Quest = mod("UI.Quest")
step("Swim.Start", mod("Controllers.Swim").Start)
step("Pets.Start", mod("Controllers.Pets").Start)
step("Titles.Start", mod("Controllers.Titles").Start)
step("Quest.Start", Quest.Start)
step("Quest.OnQuest", function()
	Quest.OnQuest({ step = 2, total = 40, progress = 3, id = "T02", tutorial = true, speaker = "Old Salt Rowan", dialog = { "Beach Crabs keep pinching my nets. Clear a few out for me." } })
	Quest.OnComplete({ title = "Ahoy, Greenhorn!" })
end)
step("VFX library", function()
	local V = mod("Controllers.VFX")
	local P = Vector3.new(0, 10, 0)
	local c = Color3.fromRGB(255, 120, 40)
	V.Flash(P, c, 4)
	V.Sparks(P, c, 8, 8)
	V.Burst(P, 6, c, 0.3)
	V.Ring(P, 10, c, 0.4)
	V.Crack(P, 6)
	V.Smoke(P, nil, 6, 4)
	V.Flames(P, c, 8, 3)
	V.Focus(P, c)
	V.Slash(roblox.CFrame.new(P), c, 8)
	V.Beam(P, P + Vector3.new(0, 30, 0), c, 1, 0.3)
	V.Explosion(P, 8)
	V.Projectile(P, P + Vector3.new(20, 0, 0), c, 1, 0.2, 2)
	-- Aura reads Part.Position (not readable in Lune); check its emitter properties directly instead
	local e = roblox.Instance.new("ParticleEmitter")
	e.Shape = roblox.Enum.ParticleEmitterShape.Cylinder
	e.ShapeStyle = roblox.Enum.ParticleEmitterShapeStyle.Surface
	e.RotSpeed = roblox.NumberRange.new(-200, 200)
end)
step("HUD.Loot", function()
	trackWaits = true
	HUD.Loot({ beli = 1250, items = { { id = "TidecoreShard", qty = 1 }, { id = "CaptainConfettiCard", qty = 1, card = true } } })
end)
-- play the card reveal through (tension -> flip -> shockwave -> face) and snapshot it once the face is up
step("CardReveal", function()
	local function revealGui()
		return playerGui:FindFirstChild("GVCardReveal")
	end
	pump(4, function()
		local g = revealGui()
		local face = g and g:FindFirstChild("Face", true)
		return face ~= nil and face.Visible
	end)
	local g = revealGui()
	assert(g and g:FindFirstChild("Face", true), "card reveal never reached the face")
	local t0 = os.clock()
	pump(0.5, function()
		return os.clock() - t0 > 0.45
	end)
	-- finish the tweens the harness does not run: show the stars and art at full size
	for _, d in g:GetDescendants() do
		if d:IsA("UIScale") then
			d.Scale = 1
		elseif d:IsA("TextLabel") and d.Text == "★" then
			d.TextTransparency = 0
		end
	end
	pixelize(g)
	fs.writeFile(outDir .. "/card_reveal.json", serde.encode("json", dump(g)))
	table.insert(shots, "card_reveal")
	print("[snap] card_reveal")
	pump(6, function()
		return revealGui() == nil
	end)
	assert(revealGui() == nil, "card reveal did not clean up")
	trackWaits = false
end)
snapshot("hud")
-- 0.1.271: the Toki switch tiles (Observation G / Armament J / Evasive Ctrl) with their bars, bottom-right
step("TokiBars", function()
	for k, v in { Toki = "Conqueror,Armament,Observation", TokiLv_Armament = 7, TokiLv_Observation = 3, TokiLv_Conqueror = 2, TokiExp_Armament = 40,
		TokiColor_Armament = "#7A3CFF", TokiColor_Observation = "#2FD6FF", TokiColor_Conqueror = "#B0122B",
		TokiBar_Armament = 0.62, TokiMax_Armament = 29, TokiOn_Armament = true, TokiBar_Observation = 0.5, TokiMax_Observation = 4,
		Evasive = true, EvasiveReadyAt = os.clock() + 3.5, Fruit = "Blaze", FruitMastery = 4, FruitExp = 120 } do -- (the mock GetServerTimeNow = os.clock; GUI v2: + the Fruit Mastery orb)
		player:SetAttribute(k, v)
	end
	pump(0.5)
end)
snapshot("hud_toki")
for _, k in { "Toki", "TokiOn_Armament", "Evasive", "TokiBar_Armament", "TokiBar_Observation", "EvasiveReadyAt", "Fruit" } do
	player:SetAttribute(k, nil)
end
-- the style meter climbs to S rank (fire) without errors
step("UI.ComboHit", function()
	for i = 1, 26 do
		UI.ComboHit(1200 + i * 37, i % 5 == 0)
	end
	for _ = 1, 4 do
		renderStepped:Fire(0.016)
	end
end)
snapshot("hud_combo")
-- 0.1.357 bar gallery (owner: glossy bars, before / after): UI.Bar in the HP / SP / EXP / green colours at several
-- levels, on a dark panel at the top of the screen, so a render shows the fill look up close
do
	local gallery
	step("BarGallery", function()
		gallery = UI.New("Frame", { Name = "BarGallery", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 230), Size = UDim2.fromOffset(560, 236), BackgroundColor3 = Color3.fromRGB(16, 16, 20), ZIndex = 50, Parent = UI.Root })
		local rows = {
			{ Color3.fromRGB(232, 52, 52), 0.72, "324 / 450" },
			{ Color3.fromRGB(70, 140, 255), 0.55, "110 / 200" },
			{ Color3.fromRGB(255, 196, 60), 0.38, "17K / 45K" },
			{ Color3.fromRGB(90, 220, 110), 0.9, "90%" },
		}
		for i, r in rows do
			local bar = UI.Bar(gallery, r[1], UDim2.fromOffset(520, i <= 2 and 26 or 18), r[3], r[2])
			bar.back.Position = UDim2.fromOffset(20, 16 + (i - 1) * 52)
		end
		-- a monster plate shaped like MonsterService.makeBar builds it, dressed by CreatureAnim (after a hit: 60 % ->
		-- 35 %, so the drain chunk shows); drawn at 2x so the thin bar reads in the render
		local ok, CreatureAnim = pcall(mod, "Controllers.CreatureAnim")
		if ok and CreatureAnim.JuiceBar then
			-- 0.1.360: a monster and an enemy person (red), a crew sailor (blue, RecruitService "CrewHp"), drawn at 1.25x
			local plates = { { "mob", "Meadow Boar", "Lv.6" }, { "mob", "Wandering Duelist", "Lv.18  !!" }, { "crew", "Salty Pete", "Gunner" } }
			for i, pd in ipairs(plates) do
				local plate = UI.New("Frame", { Name = "MobPlate", Position = UDim2.fromOffset(6 + (i - 1) * 184, 236 + 8), Size = UDim2.fromOffset(140, 70), BackgroundTransparency = 1, ZIndex = 51, Parent = gallery })
				UI.New("UIScale", { Scale = 1.25, Parent = plate })
				UI.Text(plate, pd[2], 10, Color3.new(1, 1, 1), "Display", { Size = UDim2.new(1, 0, 0, 18), TextWrapped = false, ZIndex = 52 })
				UI.Text(plate, pd[3], 9, Color3.new(1, 1, 1), "Display", { Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 15), TextWrapped = false, ZIndex = 52 })
				if pd[1] == "crew" then
					-- 0.1.431: its own "CrewBar" billboard (92 x 9 px) under the name tag, between the tag and the head
					local hb = UI.New("Frame", { Name = "CrewBar", Size = UDim2.fromOffset(92, 9), Position = UDim2.fromOffset(24, 40), BackgroundTransparency = 1, ZIndex = 52, Parent = plate })
					local back = UI.New("Frame", { Name = "CrewHp", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -4, 1, -3), BackgroundColor3 = Color3.fromRGB(12, 24, 44), BorderSizePixel = 0, ZIndex = 52, Parent = hb })
					UI.New("Frame", { Name = "Fill", Size = UDim2.fromScale(0.7, 1), BackgroundColor3 = Color3.fromRGB(64, 150, 240), BorderSizePixel = 0, ZIndex = 52, Parent = back })
					CreatureAnim.DressCrewBar(plate)
				else
					local back = UI.New("Frame", { Name = "HPBack", Size = UDim2.new(0.8, 0, 0, 5), Position = UDim2.new(0.1, 0, 1, -12), BackgroundColor3 = Color3.fromRGB(40, 14, 18), BorderSizePixel = 0, ZIndex = 52, Parent = plate })
					UI.New("Frame", { Name = "Fill", Size = UDim2.fromScale(0.6, 1), BackgroundColor3 = Color3.fromRGB(232, 52, 52), BorderSizePixel = 0, ZIndex = 52, Parent = back })
					plate:SetAttribute("MaxHP", 1000)
					plate:SetAttribute("HP", 600)
					CreatureAnim.JuiceBar(plate)
					plate:SetAttribute("HP", 350)
					CreatureAnim.JuiceBar(plate)
				end
			end
			gallery.Size = UDim2.fromOffset(560, 236 + 130)
		end
	end)
	snapshot("bars")
	if gallery then
		gallery:Destroy()
	end
	-- 0.1.360: the Arts orb in every Weapon Art's colour (HUD refreshArts: class ringColor or color)
	local artsGallery
	step("ArtsGallery", function()
		local Orbs = mod("UI.Orbs")
		local Classes = req(Shared.Config.Classes).Classes
		local list = {}
		for id, c in pairs(Classes) do
			if c.tier == 1 then
				table.insert(list, { id = id, c = c })
			end
		end
		table.sort(list, function(a, b)
			return a.id < b.id
		end)
		artsGallery = UI.New("Frame", { Name = "ArtsGallery", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 260), Size = UDim2.fromOffset(#list * 96 + 12, 130), BackgroundColor3 = Color3.fromRGB(16, 16, 20), ZIndex = 50, Parent = UI.Root })
		for i, e in ipairs(list) do
			local col = e.c.ringColor or e.c.color
			local o = Orbs.Liquid(artsGallery, 69, col:Lerp(Color3.new(1, 1, 1), 0.3), col:Lerp(Color3.new(0, 0, 0), 0.45), { Name = "Arts_" .. e.id, Position = UDim2.fromOffset(12 + (i - 1) * 96 + 6, 12), ZIndex = 51 })
			o.sub.Text = "ARTS"
			o.label.Position = UDim2.fromScale(0.5, 0.42)
			o.label.TextSize = 18
			o.sub.Position = UDim2.fromScale(0.5, 0.72)
			o.label.Text = tostring(10 + i * 3)
			o.target, o.shown = 0.35 + (i % 4) * 0.15, 0.35 + (i % 4) * 0.15
			o:Paint()
			UI.Text(artsGallery, e.c.name or e.id, 9, Color3.new(1, 1, 1), "Display", { Position = UDim2.fromOffset(12 + (i - 1) * 96 - 6, 92), Size = UDim2.fromOffset(92, 16), TextWrapped = false, ZIndex = 52 })
		end
	end)
	snapshot("arts_colors")
	if artsGallery then
		artsGallery:Destroy()
	end
end
-- the ammo picker builds without errors (it closes itself on the next refresh: the test hero is no slingshot user)
step("HUD.AmmoPicker", function()
	HUD.ToggleAmmoPicker()
	HUD.ToggleAmmoPicker()
end)
step("HUD.ExpGain", function()
	HUD.ExpGain({ base = 1840, job = 920, pos = Vector3.new(0, 5, 0) })
	local t0 = os.clock()
	while os.clock() - t0 < 0.42 do
	end
	renderStepped:Fire(0.016)
end)
pixelize()
fs.writeFile(outDir .. "/hud_exp.json", serde.encode("json", dump(UI.Root)))
table.insert(shots, "hud_exp")
-- clear transient banners so they do not cover the window snapshots
for _, d in UI.Root:GetDescendants() do
	if d.Name == "Banner" or d.Name == "OrbLayer" then
		pcall(function()
			d.Visible = false
		end)
	end
end

local panels = {
	{ "Inventory" }, { "Inventory", { select = "w", tab = "Detail" } }, { "Inventory", { totals = true, tab = "Totals" } }, { "Stats" }, { "TokiColor" }, { "Skills" }, { "Skills", { tab = "Sets" } }, { "JobMaster" }, { "Refine" }, { "Refine", { island = "ShackleReef" } }, { "Shop" }, { "BlackMarket", { panel = "BlackMarket" } }, { "Commissary", { panel = "Commissary" } }, { "Fence" }, { "Tavern" }, { "Shipwright" },
	{ "Map" }, { "BossBoard" }, { "Guild", { tab = "crew" } }, { "Guild", { tab = "flag" } }, { "Crew", { tab = "guild" } }, { "Dungeon", { dungeonId = "CircusTent" } }, { "Party" },
	{ "Stall", { sellerId = 2 } }, { "StallSetup" }, { "PearlShop" }, { "PearlShop", { tab = "Benefits" } }, { "PearlShop", { tab = "Boosts" } }, { "Pets" }, { "Quests" }, { "Quests", { tab = "Ach" } }, { "Quests", { tab = "Story" } }, { "Quests", { tab = "Legends" } }, { "MenuHub" }, { "Settings" }, { "Settings", { tab = "Hotkeys", cat = "Hotkeys" } }, { "Settings", { tab = "Developer", cat = "Developer" } }, { "Settings", { tab = "Council", cat = "Council" } }, { "AutoBattle" }, { "Potion", { kind = "hp" } }, { "Potion", { kind = "sp" } }, { "ShipChest", { slot = 1, name = "Little Dinghy" } }, { "ShipHold", { slot = 1, name = "Sloop" } },
	-- 0.1.437 style trainers + the Loguetown sword shop (`tab` only names the snapshot)
	{ "Trainer", { style = "Sniper", tab = "Sniper" } }, { "Trainer", { style = "Cook", tab = "Cook" } }, { "BladeShop" }, { "SwordMaster" },
}
for _, p in panels do
	step("CloseAll", UI.CloseAll)
	if step("Panel " .. p[1], function()
		Panels.Open(p[1], p[2])
	end) then
		snapshot("panel_" .. p[1] .. ((p[2] and p[2].tab) and ("_" .. p[2].tab) or ""))
	end
end
-- 0.1.199 (owner): the Shipwright orders missing materials: Buy tab with a quote, then the order card
do
	local sloopQ = { lines = { { id = "Wood", name = "Ship Timber", qty = 140, unit = 25, total = 3500 }, { id = "IronIngot", name = "Iron Ingot", qty = 3, unit = 150, total = 450 } }, order = 3950, beli = 21000, total = 24950, have = 30000, markup = 0.25 }
	fakeResponses.ShipOrderQuote = { ok = true, data = { Sloop = sloopQ, Galleon = { lines = { { id = "Wood", name = "Ship Timber", qty = 400, unit = 25, total = 10000 } }, order = 10000, beli = 60000, total = 70000, have = 30000, markup = 0.25 } } }
	step("CloseAll", UI.CloseAll)
	if step("Panel Shipwright buy", function()
		Panels.Open("Shipwright", { tab = "buy" })
	end) then
		snapshot("panel_Shipwright_buy")
	end
	step("CloseAll", UI.CloseAll)
	if step("UI.OrderConfirm", function()
		UI.OrderConfirm(nil, sloopQ, function() end)
	end) then
		snapshot("order_confirm")
	end
	step("CloseAll", UI.CloseAll)
	if step("UI.OrderConfirm short", function()
		UI.OrderConfirm(nil, { lines = sloopQ.lines, order = 3950, beli = 0, total = 3950, have = 1200, markup = 0.25 }, function() end, "BUY & SAVE")
	end) then
		snapshot("order_confirm_short")
	end
	step("Shipwright tab reset", function()
		Panels.Open("Shipwright", { tab = "ships" })
	end)
	fakeResponses.ShipOrderQuote = nil
end
-- C3 (0.1.219): the Tutorial key caps above the hotbar (a training step, the final test, the sailing step)
do
	step("CloseAll", UI.CloseAll)
	local TH = mod("Controllers.TutorialHints")
	step("TutorialHints.Start", TH.Start)
	for _, q in { { id = "TU3M", progress = 0, shot = "tutorial_climb" }, { id = "TU6M", progress = 0, shot = "tutorial_parry" }, { id = "TU9M", progress = 0, shot = "tutorial_boss" }, { id = "PM4", progress = 0, shot = "tutorial_sail" } } do
		if step("Tutorial hints " .. q.id, function()
			State.quest = { id = q.id, progress = q.progress }
			local dlg = UI.Root:FindFirstChild("QuestDialog")
			if dlg then
				dlg.Visible = false
			end
			TH.Render()
		end) then
			snapshot(q.shot)
		end
	end
	-- 0.1.432 tutorial v2: step 1 with WASD ticked (per-move ticks + the TRAINING checklist), step 6 checklist,
	-- the TrainingStage caption over a prop demo
	if step("Tutorial hints TU1M basics", function()
		State.quest = { id = "TU1M", progress = 1 }
		TH.SetBasics({ Walk = true })
	end) then
		snapshot("tutorial_basics")
	end
	local TSt = mod("Controllers.TrainingStage")
	step("TrainingStage.Start", TSt.Start)
	if step("TrainingStage caption", function()
		State.quest = { id = "TU6M", progress = 0 }
		TH.SetBasics({})
		TSt.Say("GUARD UP", "Hold F to block. Press it just as it glows YELLOW and keep holding: PARRY.")
	end) then
		snapshot("training_caption")
	end
	TSt.Say(nil)
	-- the three pixel check boxes, big (owner's pixel-art reference)
	local UIK = mod("UI.UIKit")
	local holder
	if step("PixelCheck x3", function()
		holder = Instance.new("Frame")
		holder.Name = "PixelCheckDemo"
		holder.BackgroundTransparency = 1
		holder.Position = UDim2.fromOffset(560, 300)
		holder.Size = UDim2.fromOffset(300, 90)
		holder.Parent = UIK.Root
		for i, k in { "ok", "no", "todo" } do
			UIK.PixelCheck(holder, k, 72, { Position = UDim2.fromOffset((i - 1) * 100, 0) })
		end
	end) then
		snapshot("pixel_checks")
	end
	if holder then
		holder:Destroy()
	end
	-- 0.1.472 (owner): one bottom-centre hint spot: the QuestGuide label (OPEN MENU [M]) alone, the same label stacked
	-- over the training card, and the TrainingStage caption of the ship-bed show
	local QG = mod("Controllers.QuestGuide")
	UIK.SetHudHidden(false, "wheel") -- (the phone run leaves the HUD gui hidden by the menu wheel: the card would not count)
	UIK.SetHudHidden(false, "tilt")
	State.quest = nil
	TH.Render()
	if step("Guide hint alone", function()
		QG.PreviewLabel("OPEN MENU  [M]", UIK.Root)
	end) then
		snapshot("guide_hint_openmenu")
	end
	if step("Guide hint over the training card", function()
		State.quest = { id = "TU1M", progress = 1 }
		TH.SetBasics({ Walk = true })
		QG.PreviewLabel("OPEN MENU  [M]", UIK.Root)
	end) then
		snapshot("guide_hint_stacked")
	end
	step("Guide hint off", function()
		QG.PreviewLabel(nil)
	end)
	if step("Ship bed caption", function()
		TSt.Say("YOUR SPAWN POINT", "Sleep here to set your spawn: hold [T] at it to Sleep. You wake up aboard after a knock-out.   (any key: skip)")
	end) then
		snapshot("ship_bed_caption")
	end
	TSt.Say(nil)
	State.quest = nil
	TH.Render()
end
-- 0.1.158 (S2 bug): an open Fence / Black Market / Commissary window follows a standing change live
for _, sp in { { "Fence", nil, "Pirate" }, { "BlackMarket", { panel = "BlackMarket" }, "Pirate" }, { "Commissary", { panel = "Commissary" }, "Marine" } } do
	step("CloseAll", UI.CloseAll)
	table.clear(attrSigs) -- windows closed above never fire Destroying here: drop their listeners
	player:SetAttribute("RepTier_" .. sp[3], 0)
	step("Live tier " .. sp[1], function()
		Panels.Open(sp[1], sp[2])
		local function tag()
			for _, d in playerGui:GetDescendants() do
				if d.Name == "TierTag" and d:IsA("TextLabel") then
					return d.Text
				end
			end
			return "(no TierTag)"
		end
		assert(string.find(tag(), "Neutral", 1, true), "start tag: " .. tag())
		for _, t in { { 2, "Honored" }, { -1, "Hostile" }, { -2, "Hated" }, { 0, "Neutral" } } do
			player:SetAttribute("RepTier_" .. sp[3], t[1])
			assert(string.find(tag(), t[2], 1, true), sp[1] .. " did not follow tier " .. t[1] .. ": " .. tag())
		end
		player:SetAttribute("RepTier_" .. sp[3], 1)
	end)
	snapshot("panel_" .. sp[1] .. "_live")
	player:SetAttribute("RepTier_" .. sp[3], nil)
end
-- 0.1.68: the M menu wheel (its own ScreenGui; the MenuHub panel above opened it) + the held sea chart
if not playerGui:FindFirstChild("MenuWheel") then
	step("MenuWheel", function()
		Panels.Open("MenuHub")
	end)
end
if playerGui:FindFirstChild("MenuWheel") then
	snapshot("menu_wheel", playerGui:FindFirstChild("MenuWheel"))
end
do
	local HeldMap = mod("Controllers.HeldMap")
	if step("HeldMap.Open", HeldMap.Open) then
		pump(1)
		-- the preview renderer has no UIAspectRatioConstraint and the unfold tweens may still be pending: show the
		-- sheet as it ends up (fully open, 2:1)
		local g = playerGui:FindFirstChild("HeldMap")
		local arm = g and g:FindFirstChild("Arm")
		if arm then
			arm.Size = UDim2.fromScale(0.82, 0.82 * VIEW.X / 2 / VIEW.Y)
			arm.Paper.Size = UDim2.fromScale(1, 1)
		end
		snapshot("held_map", g)
		-- 0.1.434: the red pixel skull of a taken bounty notice on the chart (normally placed from BountyHunt.Target())
		local skull = g and g:FindFirstChild("HuntSkull", true)
		if skull then
			skull.Visible = true
			skull.Position = UDim2.fromScale(0.42, 0.38)
			skull.Who.Text = "SALTYJACK"
			snapshot("held_map_hunt", g)
		end
	end
end
-- 0.1.434: the red pixel skull of a bounty target as the compass strip and the over-head tag draw it
do
	local g = Instance.new("ScreenGui")
	g.Name = "HuntSkullSheet"
	g.Parent = playerGui
	local pill = UI.New("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(440, 28), BackgroundColor3 = Color3.fromRGB(40, 40, 44), Parent = g })
	UI.Corner(pill, 14)
	for i, c in ipairs({ "NW", "N", "NE" }) do
		UI.Text(pill, c, 13, Color3.new(1, 1, 1), "Display", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(i / 4, 0.5), Size = UDim2.fromOffset(40, 22), TextXAlignment = roblox.Enum.TextXAlignment.Center })
	end
	UI.PixelGlyph(pill, "skull", Color3.fromRGB(220, 40, 36), { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.62, 0.5), Size = UDim2.fromOffset(20, 20) })
	for i, s in ipairs({ 22, 32, 64, 128 }) do
		UI.PixelGlyph(g, "skull", Color3.fromRGB(220, 40, 36), { Position = UDim2.fromOffset(40 + (i - 1) * 150, 80), Size = UDim2.fromOffset(s, s) })
	end
	snapshot("hunt_skull", g)
	g:Destroy()
end
-- U5: the Echo Conch window (Talk with one sailor listed + a thread, then the Shop tab)
do
	local EC = mod("Controllers.EchoConch")
	fakeResponses.ConchWho = { ok = true, data = { { name = "seafriend01", display = "Sea Friend", id = 42 } } }
	if step("EchoConch.Talk", function()
		EC.Open("Talk")
	end) then
		snapshot("echo_conch_talk")
	end
	if step("EchoConch.Shop", function()
		EC.Open("Shop")
	end) then
		snapshot("echo_conch_shop")
	end
	-- 0.1.430: townsfolk Hated -> the SHOP tab rings the Black Market (pricier, cargo gull)
	player:SetAttribute("RepTier_Town", -2)
	if step("EchoConch.ShopBlackMarket", function()
		EC.Close()
		EC.Open("Shop")
	end) then
		snapshot("echo_conch_shop_black")
	end
	-- 0.1.465 (owner): Pirates Hated too: the Black Market still sells (Hostile price), no refusal line
	player:SetAttribute("RepTier_Pirate", -2)
	if step("EchoConch.ShopBlackMarketHated", function()
		EC.Close()
		EC.Open("Shop")
	end) then
		snapshot("echo_conch_shop_black_hated")
	end
	player:SetAttribute("RepTier_Pirate", nil)
	player:SetAttribute("RepTier_Town", nil)
	step("CloseAll", UI.CloseAll)
end
-- 0.1.477 (Brief B G1): the quest tracker on an island boss step (C06B, Axe-Arm Captain)
do
	local QC = req(Shared.Config.Quests)
	local c06b = QC.ById.C06B
	if step("Quest.BossStep", function()
		Quest.OnQuest({ step = c06b.index, total = #QC.Main, progress = 0, id = "C06B", speaker = "Lieutenant Pell" })
	end) then
		snapshot("quest_tracker_c06b")
	end
	-- 0.1.478 (G2): the saga done = all six Sealed Orders in Quests -> Story; the E09 card (the cutscene's lines as the
	-- dialog the client shows when the film cannot play)
	if step("Quest.SagaDone", function()
		Quest.OnQuest({ step = #QC.Main + 1, total = #QC.Main, progress = 0, done = true })
	end) then
		step("CloseAll", UI.CloseAll)
		if step("Panel Quests Story sealed", function()
			Panels.Open("Quests", { tab = "Story" })
			-- the Sealed Orders list sits at the bottom and the harness cannot scroll: hide what comes before it
			for _, d in UI.Root:GetDescendants() do
				if d:IsA("TextLabel") and string.upper(d.Text) == "SEALED ORDERS" then
					local row = d
					while row.Parent and not row.Parent:IsA("ScrollingFrame") do
						row = row.Parent
					end
					local body = row.Parent
					for _, c in (body and body:GetChildren() or {}) do
						if c == row then
							break
						end
						if c:IsA("GuiObject") then
							c.Visible = false
						end
					end
				end
			end
		end) then
			snapshot("panel_Quests_Story_sealed")
		end
		step("CloseAll", UI.CloseAll)
	end
	local e09 = QC.ById.E09
	if step("Quest.E09 card", function()
		Quest.OnQuest({ step = e09.index, total = #QC.Main, progress = 0, id = "E09" })
		Quest.Dialog(QC.SpeakerOf(e09), QC.DialogFor(e09, "Castaway"))
	end) then
		snapshot("quest_dialog_e09")
	end
end
-- U7: the Informant window (no dig yet, then with an X marked)
do
	local NTk = mod("Controllers.NpcTalk")
	local view = { island = "Daybreak", islandName = "Daybreak Isle", chart = 520, maps = 2, hint = 600, clue = 15, line = "Information's my trade. Maps, whispers... what'll it be?" }
	if step("Informant", function()
		NTk.OpenInformant(view)
	end) then
		snapshot("informant")
	end
	view.dig = { island = "Daybreak", islandName = "Daybreak Isle", tier = "Golden" }
	if step("Informant.Dig", function()
		NTk.OpenInformant(view)
	end) then
		snapshot("informant_dig")
	end
	step("CloseAll", UI.CloseAll)
end
-- v0.25.43: an open stall's editor (listed items + bag + CLOSE STALL)
step("CloseAll", UI.CloseAll)
State.stall = { open = true, title = "Cheap Cards!", currency = "beli", items = { { index = 1, id = "SteelOre", qty = 5, price = 250 }, { index = 2, id = "PirateFeast", qty = 0, price = 900 } } }
if step("Panel StallManage", function()
	Panels.Open("StallSetup")
end) then
	snapshot("panel_StallManage")
end
State.stall = { open = false }
-- 0.1.144 CR1: the Sailors window (3 sailors: follow / guard knocked out / rest) + the crew orders wheel
do
	fakeResponses.CrewStatus = { ok = true, data = { cap = 4, ship = true, list = {
		{ seed = 101, name = "Moss Harlan", race = "Human", prof = "Gunner", stars = 3, skill = 112, order = "follow", stance = "defensive", hp = 310, max = 420, down = false, where = "Following you" },
		{ seed = 102, name = "Pell Quarry", race = "Fishfolk", prof = "Carpenter", stars = 2, skill = 96, order = "guard", stance = "aggressive", hp = 0, max = 300, down = true, where = "Knocked out (32 s)" },
		{ seed = 103, name = "Ivy Sorrel", race = "Human", prof = "Cook", stars = 1, skill = 88, order = "rest", stance = "passive", hp = 180, max = 260, down = false, where = "Resting at the tavern", post = "lookout" },
		-- CR3: one out on an errand
		{ seed = 104, name = "Wren Tidewell", race = "Human", prof = "Rower", stars = 2, skill = 104, order = "errand", stance = "defensive", hp = 300, max = 300, down = false,
			where = "FISH: back in 23 min", post = "oars", errand = { kind = "fish", mins = 30, left = 1380 } },
	}, helm = { name = "Moss Harlan", mode = "circle", text = "Circling Black Gull" }, lookout = "Ivy Sorrel", boarding = false } }
	fakeResponses.CrewStatus.data.list[1].post = "helm"
	step("CloseAll", UI.CloseAll)
	if step("Panel Sailors", function()
		Panels.Open("Sailors")
	end) then
		snapshot("panel_Sailors")
	end
	-- CR2 / CR3: the POST and ERRAND pickers
	local CP = mod("UI.CrewPanel")
	local sample = fakeResponses.CrewStatus.data.list[1]
	if step("Crew PostPicker", function()
		CP.PostPicker(sample, function() end)
	end) then
		snapshot("crew_post_picker")
	end
	step("CloseAll", UI.CloseAll)
	if step("Crew ErrandPicker", function()
		CP.ErrandPicker(sample, function() end)
	end) then
		snapshot("crew_errand_picker")
	end
	step("CloseAll", UI.CloseAll)
	local CO = mod("Controllers.CrewOrders")
	if step("CrewOrders.Wheel", function()
		CO.Wheel(function()
			return true
		end)
	end) then
		snapshot("crew_wheel", playerGui:FindFirstChild("GVWheel"))
	end
	step("CloseAll", UI.CloseAll)
end
-- 0.1.85 radial wheel (Bounce Gear wheel look; held = true so it stays up for the snapshot)
do
	local Wheel = mod("UI.Wheel")
	local close
	if step("Wheel", function()
		close = Wheel.Open({ title = "Gear", held = function()
			return true
		end, items = {
			{ id = "Base", label = "Base", icon = "fruit_bounce", sub = "End your Gear" },
			{ id = "Gear2", label = "Gear 2", icon = "fruit_bounce", color = Color3.fromRGB(255, 150, 200) },
			{ id = "Gear3", label = "Gear 3", icon = "fruit_bounce", locked = true, sub = "Fruit Mastery 75" },
			{ id = "Gear4", label = "Gear 4", icon = "fruit_bounce", locked = true, sub = "Fruit Mastery 100" },
		} })
	end) then
		snapshot("wheel", playerGui:FindFirstChild("GVWheel"))
	end
	if close then
		step("Wheel close", function()
			close(false)
		end)
	end
end
-- 0.1.456: the ReplicatedFirst loading screen (src/first/LoadingScreen): mid-load and PRESS ANY KEY, laid out like
-- LoadingScreen.Run (UIScale + a design-pixel holder). Destroyed before the menu block (Menu.Open would treat it as
-- a live loading screen and wait for its hand-over).
do
	local first = place:GetService("ReplicatedFirst"):FindFirstChild("LoadingScreen")
	local g = Instance.new("ScreenGui")
	g.Name = "GVLoading"
	g.IgnoreGuiInset = true
	g.Parent = playerGui
	local v = camera.ViewportSize
	local s = math.clamp(math.min(v.Y / 820, v.X / 1300), 0.42, 1.3)
	local sc = Instance.new("UIScale")
	sc.Scale = s
	sc.Parent = g
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(v.X / s, v.Y / s)
	holder.Parent = g
	local LS, view
	step("LoadingScreen.Build", function()
		LS = req(first)
		view = LS.Build(holder, { phone = PHONE, aspect = v.X / v.Y })
		LS.SetProgress(view, 0.62)
		for _ = 1, 40 do
			LS.Step(view, 0.05)
		end
	end)
	snapshot("loading", g)
	-- 0.1.461: the title sequence, as a frame strip (nobody can watch it live here): lstitle_1.. at these seconds
	local beats = {}
	step("LoadingScreen title", function()
		LS.ShowPress(view, false, function(b)
			table.insert(beats, b)
		end)
		LS.SetPrompt(view, PHONE and "touch" or "key")
	end)
	local tt = 0
	for i, at in ipairs({ 0.15, 0.36, 0.5, 0.86, 1.1, 1.6, 2.1, 2.75, 3.1, 4.2 }) do
		step("LoadingScreen title " .. at, function()
			while tt < at - 1e-6 do
				LS.Step(view, 0.05)
				tt += 0.05
			end
		end)
		snapshot("lstitle_" .. i, g)
	end
	print("title beats: " .. table.concat(beats, ","))
	-- 0.1.469: the key sails in (zoom to the island, fade to black): lssail_1.. at these seconds after the key
	step("LoadingScreen sail-in", function()
		LS.StartSailIn(view)
	end)
	local st, sailDone = 0, false
	for i, at in ipairs({ 0.1, 0.35, 0.7, 1.0, 1.25, 1.5, 1.85 }) do
		step("LoadingScreen sail " .. at, function()
			while st < at - 1e-6 do
				sailDone = LS.Step(view, 0.05) or sailDone
				st += 0.05
			end
		end)
		snapshot("lssail_" .. i, g)
	end
	print("sail-in done: " .. tostring(sailDone))
	snapshot("loading_press", g)
	g:Destroy()
end
-- v0.24.0 title menu: title, character slots, creator (+ color target / spin / buy spins)
do
	local Menu = mod("UI.Menu")
	step("Menu.Start", Menu.Start)
	snapshot("menu_title", playerGui:FindFirstChild("TitleMenu"))
	step("Menu.Slots", function()
		for _, f in playerGui:GetDescendants() do
			if f.Name == "Slots" and f:IsA("Frame") then
				f.Visible = true
			elseif (f.Name == "Title" or f.Name == "Edit") and f:IsA("Frame") then
				f.Visible = false
			end
		end
	end)
	snapshot("menu_slots", playerGui:FindFirstChild("TitleMenu"))
	step("Menu.Edit", function()
		Menu.Edit(1)
	end)
	snapshot("menu_edit", playerGui:FindFirstChild("TitleMenu"))
	-- 0.1.357: the SCARS tab with a layer picked (its slider panel)
	step("Menu.EditPick scar", function()
		Menu.EditPick("scar", 5)
	end)
	snapshot("menu_edit_scars", playerGui:FindFirstChild("TitleMenu"))
	-- 0.1.471: the EYES tab with an ink eye (Ink Fierce) picked
	step("Menu.EditPick eyes ink", function()
		Menu.EditPick("eyes", 39)
	end)
	snapshot("menu_edit_eyes", playerGui:FindFirstChild("TitleMenu"))
	step("Menu.EditPick hair", function()
		Menu.EditPick("hair")
	end)
	step("Menu.Spin", Menu.Spin)
	step("Menu.BuySpins", Menu.BuySpins)
	snapshot("menu_buyspins", playerGui:FindFirstChild("TitleMenu"))
	step("Menu.Done", Menu.Done)
	-- 0.1.427: the new character's Origin + starting weapon screens (Menu.Done -> StartCreate without an origin)
	-- only that screen shows (the spin dialogs opened above stay on top otherwise)
	local function onlyScreen(name)
		local tm = playerGui:FindFirstChild("TitleMenu")
		for _, f in (tm and tm:GetChildren() or {}) do
			if f:IsA("GuiObject") and f.Name ~= "MenuSparkles" then
				f.Visible = f.Name == name
			end
		end
	end
	step("Menu.StartCreate", function()
		Menu.StartCreate(1)
		if Menu.CreatePick then
			Menu.CreatePick("origin", "BountyHunter")
		end
		onlyScreen("Origin")
	end)
	snapshot("menu_origin", playerGui:FindFirstChild("TitleMenu"))
	step("Menu weapon screen", function()
		if Menu.CreatePick then
			Menu.CreatePick("weapon", "Katana")
		end
		onlyScreen("Weapon")
	end)
	snapshot("menu_weapon", playerGui:FindFirstChild("TitleMenu"))
	step("Menu.Close", Menu.Close)
end
-- 0.1.433: the global all-time TOP 50 POWER board (Controllers/PowerBoard SurfaceGui) on a screen-sized holder
do
	local PBC = mod("Controllers.PowerBoard")
	local shot
	local function boardShot(name, myRank)
		step("PowerBoard " .. name, function()
			local rows = {}
			local names = { "Kaito", "SeaWolf", "Marisol", "BlackTide", "Nami_xx", "Coralie", "Ironjaw", "Skyla", "Bram", "Juniper" }
			for i = 1, 100 do
				local u = 1000 + i
				rows[i] = { u = u, p = 9800 - i * 87, n = i <= 50 and (names[(i - 1) % #names + 1] .. (i > 10 and tostring(i) or "")) or nil }
			end
			if myRank then
				rows[myRank].u = player.UserId
			end
			PBC.SetData({ global = true, rows = rows })
		end)
		snapshot(name, shot)
	end
	step("PowerBoard dress", function()
		local board = Instance.new("Part")
		board.Name = "Board"
		board.Size = Vector3.new(13, 16, 0.4)
		PBC.Dress(board)
		local sg = playerGui:FindFirstChild("PowerBoard")
		shot = Instance.new("ScreenGui")
		shot.Name = "PowerBoardShot"
		shot.Parent = playerGui
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(13 * 22, 16 * 22)
		holder.Position = UDim2.new(0.5, -13 * 11, 0.5, -16 * 11)
		holder.Parent = shot
		sg:FindFirstChildOfClass("Frame").Parent = holder
	end)
	if shot then
		boardShot("power_board", 7)
		boardShot("power_board_rank73", 73)
	end
end
fs.writeFile(outDir .. "/index.json", serde.encode("json", { shots = shots, errors = errors, view = { VIEW.X, VIEW.Y }, topbar = TOPBAR }))
print(#errors == 0 and "UI HARNESS: NO RUNTIME ERRORS" or ("UI HARNESS ERRORS: " .. #errors))
if #errors > 0 then
	process.exit(1)
end
