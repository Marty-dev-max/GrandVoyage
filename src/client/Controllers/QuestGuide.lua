-- QuestGuide (0.1.371-remake; owner 11 Dec: "อยากให้ guide ไปก่อนเวลาเควสขึ้นมา ทำเป็นกรอบเหลืองๆ รูปแบบเดียวกับเวลาเลือกของ
-- ในกระเป๋า แต่กระพริบๆ แสงๆ ด้วย"). When the quest step asks for something done in a menu (spend stat points, equip the
-- Bandana, pick a Talent, uncork the ship), a FLASHING YELLOW frame in the Bag-selection style (corner brackets, like
-- UI.Brackets) sits on the exact control to press, one step at a time: the Level orb (menu) -> the wheel hex -> the
-- page tab -> the + / item / card -> Apply / Equip. It shows as soon as the step is the quest (the dialog may still be up).
--
-- How it finds things: UIKit / HUD / Panels / Talents / MenuWheel tag their controls with UI.GuideTag(obj, id)
-- (tag "GuideTarget" + attribute Guide = id). A step's chain lists ids from the first click to the last; every 0.15 s
-- the DEEPEST id that is on screen wins, so the frame walks forward as windows open and back if one is closed.
-- If a window of a later link is open but its target is missing (nothing to equip), nothing is framed (no loop back to
-- the menu). If the chain is back at the Level orb while another window is open (its dim backdrop blocks the orb),
-- the frame goes on that window's X first ("CLOSE").
-- The frame is drawn in its own ScreenGui above every window and the wheel, out of plain Frames / TextLabels
-- (Active = false): it never takes a click or a tap.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Config.Quests)
local State = require(script.Parent.Parent.State)
local UI = require(script.Parent.Parent.UI.UIKit)
local Hotkeys = require(script.Parent.Hotkeys)
local Settings = require(script.Parent.Settings)

local QG = {}
local player = Players.LocalPlayer
local YELLOW = Color3.fromRGB(255, 214, 48)
local BLACK = Color3.new(0, 0, 0)

local function keyText(action)
	if UI.IsMobile then
		return ""
	end
	local k = Hotkeys.Label(action)
	return (k and k ~= "") and ("  [" .. k .. "]") or ""
end

local function tapWord()
	return UI.IsMobile and "TAP" or "CLICK"
end

-- ===== the chains (first click -> last), per quest goal kind =====
-- link = { id, label = string | fn(target), win = window id the target lives in (nil = HUD / wheel),
--          when = fn(target) -> bool (extra condition on the target) }
local function menuOrb()
	return { id = "MenuOrb", label = function()
		return "OPEN MENU" .. keyText("MenuHub")
	end }
end

local CHAINS = {}

CHAINS.Stat = function()
	if (player:GetAttribute("StatPoints") or 0) <= 0 then
		return nil
	end
	return {
		menuOrb(),
		{ id = "Wheel:Skills", label = "SKILLS" },
		{ id = "Page:Stats", label = "STATS", win = { "Skills", "Talents" } },
		{ id = "StatPlus", label = function()
			return "PRESS + (" .. tapWord() .. ")"
		end, win = { "Stats" } },
		{ id = "StatApply", label = "APPLY", win = { "Stats" }, when = function(t, step, q)
			local need = math.max(1, (step.goal.count or 1) - (q.progress or 0))
			return (t:GetAttribute("GuidePlanned") or 0) >= need or not t:GetAttribute("GuideCanMore")
		end },
	}
end

CHAINS.Talent = function()
	if (player:GetAttribute("TalentPicks") or 0) <= 0 then
		return nil
	end
	return {
		menuOrb(),
		{ id = "Wheel:Skills", label = "SKILLS" },
		{ id = "Page:Talents", label = "TALENTS", win = { "Skills", "Stats" } },
		{ id = "TalentPickBtn", label = "PICK A CARD", win = { "Talents" } },
		{ id = "TalentCard", label = "PICK ONE", win = { "TalentPick" } },
	}
end

-- the item a step wants equipped: step.guideItem, else the item the step before handed over (T05 -> Bandana)
local function ownedItem(id)
	local p = State.profile
	for _, e in ipairs(p and p.inventory or {}) do
		if e.id == id then
			return true
		end
	end
	return false
end

CHAINS.Equip = function(step)
	local item = step.guideItem or "Bandana"
	if not ownedItem(item) then
		return nil
	end
	return {
		menuOrb(),
		{ id = "Wheel:Inventory", label = "BAG" },
		{ id = "Item:" .. item, label = string.upper(item), win = { "Inventory" } },
		{ id = "Equip:" .. item, label = "EQUIP", win = { "Inventory" } },
	}
end

-- your own ship is out (sailing steps stop pointing at the bottle)
local function shipOut()
	local f = workspace:FindFirstChild("Ships")
	if not f then
		return false
	end
	for _, m in ipairs(f:GetChildren()) do
		if m:GetAttribute("OwnerId") == player.UserId then
			return true
		end
	end
	return false
end

local function bottleChain()
	if shipOut() then
		return nil
	end
	return {
		{ id = "Hotbar:ShipBottle", label = function(t)
			if t:GetAttribute("GuideHeld") then
				return UI.IsMobile and "NOW TAP OPEN WATER" or "NOW CLICK OPEN WATER"
			end
			return "SHIP IN A BOTTLE"
		end },
	}
end
CHAINS.Launch = bottleChain

-- 0.1.394 (owner): "A Ship of Your Own": the quest arrow walks you to the Shipwright; in his window the frame goes on
-- BUY A SHIP, then on the Dinghy's BUY
CHAINS.Ship = function()
	return {
		{ id = "Tab:buy", label = "BUY A SHIP", win = { "Shipyard" } },
		{ id = "ShipBuy:Dinghy", label = "BUY THE DINGHY", win = { "Shipyard" } },
	}
end

-- 0.1.394 (owner: "หลังจากทำเควสแรกเสร็จค่อยได้แผนที่ จากนั้นค่อยไกด์ว่าให้ลองเปิดแผนที่"): once the Sea Chart is on the
-- hotbar of a new character (p.tools is a table), the frame points at it until the map has been opened once
-- (Settings.Values.mapTried, set by HeldMap.Open). It runs when the quest step has no chain of its own.
local function mapChain()
	local p = State.profile
	if not p or type(p.tools) ~= "table" or not p.tools.SeaChart or Settings.Values.mapTried then
		return nil
	end
	return {
		{ id = "Hotbar:SeaChart", label = function()
			return "OPEN YOUR MAP"
		end },
	}
end
CHAINS.Arrive = function(step)
	if step.prologue then -- the Origin prologue's "sail to Daybreak" step (TutorialHints shows its keys too)
		return bottleChain()
	end
	return nil
end
-- 0.1.430 (owner): "Set Sail!" left the chain, so "Reach Conch Bay" (T13) frames the Ship in a Bottle until it is out
CHAINS.Reach = function(step)
	if step.id == "T13" then
		return bottleChain()
	end
	return nil
end

-- ===== finding targets =====
-- on screen: in an enabled ScreenGui, every ancestor visible, a real size, not scrolled out of a clipping parent
local function rectOf(g)
	local ok, pos, size = pcall(function()
		return g.AbsolutePosition, g.AbsoluteSize
	end)
	if ok then
		return pos, size
	end
	return nil, nil
end

local function shown(g)
	if not g:IsA("GuiObject") or not g:IsDescendantOf(player) then
		return false
	end
	local sg = g:FindFirstAncestorWhichIsA("LayerCollector")
	if not sg or not sg:IsA("ScreenGui") or not sg.Enabled then
		return false -- (a tilted window lives in a SurfaceGui: not framed)
	end
	local pos, size = rectOf(g)
	if not pos or size.X < 3 or size.Y < 3 then
		return false
	end
	local o = g
	while o and o ~= sg do
		if o:IsA("GuiObject") then
			if not o.Visible then
				return false
			end
			if o ~= g and o.ClipsDescendants then
				local cp, cs = rectOf(o)
				if cp then
					local cx = math.max(pos.X, cp.X)
					local cy = math.max(pos.Y, cp.Y)
					local cx2 = math.min(pos.X + size.X, cp.X + cs.X)
					local cy2 = math.min(pos.Y + size.Y, cp.Y + cs.Y)
					if cx2 - cx < size.X * 0.5 or cy2 - cy < size.Y * 0.5 then
						return false -- mostly scrolled out of view
					end
				end
			end
		end
		o = o.Parent
	end
	return true
end

local function targetsOf(id)
	local list = {}
	for _, g in ipairs(CollectionService:GetTagged("GuideTarget")) do
		if g:GetAttribute("Guide") == id and shown(g) then
			table.insert(list, g)
		end
	end
	return list
end

local function anyWinOpen(wins)
	for _, w in ipairs(wins or {}) do
		if UI.IsOpen(w) then
			return true
		end
	end
	return false
end

-- -> { targets, label, union } or nil
-- Deepest link on screen wins. A link whose window is open but whose target is missing (nothing to equip, a filter
-- hides it) "blocks": the guide may still pick an earlier link INSIDE an open window (the Bandana before Equip) but
-- never steps back out of it (no frame on the menu while the Bag is open). A `when` link that is not ready yet
-- (Apply before enough points are planned) does not block: the link before it (+) shows.
local function resolve(chain, step, q)
	local blocked = false
	for i = #chain, 1, -1 do
		local link = chain[i]
		local list = targetsOf(link.id)
		if link.when then
			local keep = {}
			for _, t in ipairs(list) do
				if link.when(t, step, q) then
					table.insert(keep, t)
				end
			end
			list = keep
		end
		local inOpen = link.win ~= nil and anyWinOpen(link.win)
		if #list > 0 then
			if blocked and not inOpen then
				return nil
			end
			if i == 1 and link.id == "MenuOrb" and UI.AnyOpen() then
				break -- the orb is under a window's backdrop: close that window first (below)
			end
			local label = type(link.label) == "function" and link.label(list[1]) or link.label
			local union = list[1]:GetAttribute("GuideUnion") == true
			return { targets = list, label = label, union = union }
		end
		if inOpen and not link.when then
			blocked = true
		end
	end
	if blocked then
		return nil
	end
	if chain[1] and chain[1].id == "MenuOrb" and UI.AnyOpen() then
		local closes = targetsOf("WinClose")
		if #closes > 0 then
			return { targets = { closes[#closes] }, label = "CLOSE" }
		end
	end
	return nil
end

-- ===== drawing =====
local gui, frames, labelBox, labelText = nil, {}, nil, nil

local function bracket(parent, ARM, W)
	for _, c in ipairs({ Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) }) do
		for _, sz in ipairs({ UDim2.fromOffset(ARM, W), UDim2.fromOffset(W, ARM) }) do
			local arm = Instance.new("Frame")
			arm.Name = "Arm"
			arm.BackgroundColor3 = YELLOW
			arm.BorderSizePixel = 0
			arm.AnchorPoint = c
			arm.Position = UDim2.fromScale(c.X, c.Y)
			arm.Size = sz
			arm.ZIndex = 5
			local st = Instance.new("UIStroke")
			st.Color = BLACK
			st.Thickness = 1
			st.Transparency = 0.2
			st.Parent = arm
			arm.Parent = parent
		end
	end
end

local function newFrame()
	local f = Instance.new("Frame")
	f.Name = "GuideFrame"
	f.BackgroundTransparency = 1
	f.Active = false
	f.Visible = false
	f.ZIndex = 2
	-- the glow: a few yellow outlines, each a little bigger and fainter (pixel-style halo, no blurry image)
	for k, spec in ipairs({ { 0, 2, 0.05 }, { 4, 2, 0.45 }, { 8, 2, 0.7 }, { 12, 2, 0.85 } }) do
		local ring = Instance.new("Frame")
		ring.Name = "Glow" .. k
		ring.BackgroundTransparency = 1
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.new(1, spec[1] * 2, 1, spec[1] * 2)
		ring.ZIndex = 2
		ring:SetAttribute("BaseT", spec[3])
		local st = Instance.new("UIStroke")
		st.Color = YELLOW
		st.Thickness = spec[2]
		st.Transparency = spec[3]
		st.LineJoinMode = Enum.LineJoinMode.Miter
		st.Parent = ring
		ring.Parent = f
	end
	-- a faint yellow wash on the control itself (it "lights up")
	local wash = Instance.new("Frame")
	wash.Name = "Wash"
	wash.BackgroundColor3 = YELLOW
	wash.BackgroundTransparency = 0.85
	wash.BorderSizePixel = 0
	wash.Size = UDim2.fromScale(1, 1)
	wash.ZIndex = 1
	wash.Parent = f
	-- the Bag-selection corner brackets, bigger and yellow, breathing in and out
	local br = Instance.new("Frame")
	br.Name = "Brackets"
	br.BackgroundTransparency = 1
	br.AnchorPoint = Vector2.new(0.5, 0.5)
	br.Position = UDim2.fromScale(0.5, 0.5)
	br.Size = UDim2.new(1, 12, 1, 12)
	br.ZIndex = 5
	br.Parent = f
	bracket(br, 14, 4)
	f.Parent = gui
	return f
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "QuestGuide"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 80 -- over the windows (main gui), the overlay (60), the menu wheel (10) and MENU (20)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	-- the hint: 0.1.472 (owner: "the open menu hint goes in the same spot as the first tutorial hints, bottom middle")
	-- = the one bottom-centre hint spot (UI.RegisterHint) in the training card's look (dark panel, round 10, thin line,
	-- gold pixel text), never next to the frame; the flashing frame still sits on the control to press
	labelBox = Instance.new("Frame")
	labelBox.Name = "GuideLabel"
	labelBox.AnchorPoint = Vector2.new(0.5, 1)
	labelBox.BackgroundColor3 = UI.Theme.PanelDeep
	labelBox.BackgroundTransparency = 0.15
	labelBox.BorderSizePixel = 0
	labelBox.Visible = false
	labelBox.ZIndex = 10
	labelBox.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 10)
	cr.Parent = labelBox
	local st = Instance.new("UIStroke")
	st.Color = UI.Theme.Line
	st.Thickness = 1.5
	st.Parent = labelBox
	labelText = Instance.new("TextLabel")
	labelText.BackgroundTransparency = 1
	labelText.Size = UDim2.fromScale(1, 1)
	labelText.FontFace = UI.Fonts.Display -- the pixel font (ASCII only: no arrows in the labels)
	labelText.TextColor3 = UI.Theme.Gold
	labelText.TextSize = 13
	labelText.ZIndex = 11
	labelText.Parent = labelBox
	UI.RegisterHint(labelBox, 30)
end

local current -- resolved { targets, label, union }

local function frameAt(i)
	frames[i] = frames[i] or newFrame()
	return frames[i]
end

local function hideAll()
	for _, f in ipairs(frames) do
		f.Visible = false
	end
	if labelBox then
		labelBox.Visible = false
	end
end

-- the label: the bottom-centre hint spot (stacked over the training card / a caption when they show), sized like
-- the training card (UI scale, x1.5 on phones). (Under a scaled gui, the UI harness preview, sizes are divided back.)
local function placeLabel(text, rects, blink, PAD)
	if text == "" then
		labelBox.Visible = false
		return
	end
	local s = UI.GetScale() * (UI.IsMobile and 1.5 or 1)
	local k = labelBox.Parent == gui and 1 or 1 / UI.GetScale()
	local ts = math.max(9, math.floor(13 * s + 0.5))
	labelText.TextSize = ts * k
	local w = math.floor(math.max(80, #text * (ts + 1) + 28 * s))
	local h = math.floor(ts + 22 * s)
	labelBox.Size = UDim2.fromOffset(w * k, h * k)
	-- this gui keeps the top-bar inset out of its canvas but the bottom is the screen bottom either way
	local px = UI.HintBottomPx(labelBox)
	-- never over the control it points at (a window's Apply / Equip low on a phone): then it sits just above it
	if #rects > 0 then
		local H, W = gui.AbsoluteSize.Y, gui.AbsoluteSize.X
		for _, r in ipairs(rects) do
			local top, bot = H - px - h, H - px
			local left, right = W / 2 - w / 2, W / 2 + w / 2
			local ry1, ry2 = r[1].Y - PAD, r[1].Y + r[2].Y + PAD
			if r[1].X - PAD < right and r[1].X + r[2].X + PAD > left and ry1 < bot and ry2 > top then
				px = H - ry1 + 8
			end
		end
	end
	labelBox.Position = UDim2.new(0.5, 0, 1, -math.floor(px * k))
	labelText.Text = text
	labelText.TextTransparency = 0.2 * (1 - blink)
	labelBox.Visible = true
end

local function draw()
	if not current then
		hideAll()
		return
	end
	local origin = gui.AbsolutePosition
	local rects = {}
	for _, t in ipairs(current.targets) do
		local p, s = rectOf(t)
		if t.Parent and p then
			table.insert(rects, { p - origin, s })
		end
	end
	if #rects == 0 then
		hideAll()
		return
	end
	if current.union then
		local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
		for _, r in ipairs(rects) do
			x1, y1 = math.min(x1, r[1].X), math.min(y1, r[1].Y)
			x2, y2 = math.max(x2, r[1].X + r[2].X), math.max(y2, r[1].Y + r[2].Y)
		end
		rects = { { Vector2.new(x1, y1), Vector2.new(x2 - x1, y2 - y1) } }
	end
	local t = os.clock()
	local blink = 0.5 + 0.5 * math.sin(t * 7) -- ~1.1 flashes a second
	local breathe = 0.5 + 0.5 * math.sin(t * 3.5)
	local PAD = 6
	for i, r in ipairs(rects) do
		local f = frameAt(i)
		f.Position = UDim2.fromOffset(math.floor(r[1].X - PAD), math.floor(r[1].Y - PAD))
		f.Size = UDim2.fromOffset(math.floor(r[2].X + PAD * 2), math.floor(r[2].Y + PAD * 2))
		f.Visible = true
		for _, c in ipairs(f:GetChildren()) do
			if c.Name:sub(1, 4) == "Glow" then
				local st = c:FindFirstChildOfClass("UIStroke")
				if st then
					st.Transparency = math.clamp(c:GetAttribute("BaseT") + (1 - blink) * 0.55, 0, 1)
				end
			end
		end
		f.Wash.BackgroundTransparency = 0.92 - 0.12 * blink
		local grow = math.floor(6 + 10 * breathe)
		f.Brackets.Size = UDim2.new(1, grow, 1, grow)
		for _, a in ipairs(f.Brackets:GetChildren()) do
			a.BackgroundTransparency = 0.25 * (1 - blink)
		end
	end
	for i = #rects + 1, #frames do
		frames[i].Visible = false
	end
	placeLabel(current.label or "", rects, blink, PAD)
end

-- the chain for the current quest step, nil = nothing to guide
local function questChain()
	local q = State.quest
	local step = q and Quests.ById[q.id or ""]
	if not step or not step.goal or q.done then
		return nil
	end
	local need = step.goal.count or 1
	if (q.progress or 0) >= need and step.goal.kind ~= "Launch" then
		return nil
	end
	local fn = CHAINS[step.goal.kind]
	local chain = fn and fn(step) or nil
	return chain, step, q
end

local function chainNow()
	local chain, step, q = questChain()
	if chain then
		return chain, step, q
	end
	return mapChain(), step, q -- 0.1.394: "open your map" when the step has nothing to frame
end

-- other guides use the same frame: TutorialHints points at the touch control a training step teaches (JUMP, DASH,
-- attack, BLOCK, a skill). A quest chain wins over it; nil clears.
local external
function QG.Point(target, label)
	if target then
		external = { targets = { target }, label = label }
	else
		external = nil
	end
end

function QG.Start()
	build()
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		acc += dt
		if acc >= 0.15 then
			acc = 0
			local ok, res = pcall(function()
				local chain, step, q = chainNow()
				return chain and resolve(chain, step, q) or nil
			end)
			current = ok and res or nil
			if not current and external and external.targets[1].Parent and shown(external.targets[1]) then
				current = external
			end
			-- the NPC dialog box eats clicks until it is dismissed: never flash a control the player cannot press yet
			local dlg = UI.Root and UI.Root:FindFirstChild("QuestDialog")
			if dlg and dlg.Visible then
				current = nil
			end
			-- 0.1.379: the hotbar is a CanvasGroup that fades out when calm (HUD): keep the group we point into awake
			-- (HUD reads GuideAwake), else the frame flashes around an invisible slot
			for _, t in ipairs(current and current.targets or {}) do
				local cg = t:FindFirstAncestorWhichIsA("CanvasGroup")
				if cg then
					cg:SetAttribute("GuideAwake", os.clock())
				end
			end
		end
		draw()
	end)
end

QG.Chains = CHAINS
-- the UI harness: the guide's hint label alone in the bottom-centre spot, inside `parent` (UI.Root), nil text hides it
local previewConn
function QG.PreviewLabel(text, parent)
	if not gui then
		build()
	end
	if previewConn then
		previewConn:Disconnect()
		previewConn = nil
	end
	labelBox.Parent = text and parent or gui
	placeLabel(text or "", {}, 1, 6)
	if text then -- (the hints under it may show a frame later: follow them like draw() does)
		previewConn = RunService.RenderStepped:Connect(function()
			placeLabel(text, {}, 1, 6)
		end)
	end
end
return QG
