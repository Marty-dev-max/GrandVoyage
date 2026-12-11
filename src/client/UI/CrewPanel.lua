-- CrewPanel (0.1.144-remake, CR1 of docs/Plan-CrewOrders.md): the "Sailors" window (never "Crew": that is the
-- player guild on G). Opens anywhere: menu tile / menu wheel, the Sailors key (tap; hold = the command wheel,
-- Controllers/CrewOrders). One card per recruited sailor: portrait (their model while they walk with you, else the
-- job icon), stars + tier, job, HP bar, where they are now, ORDER buttons (Follow / Guard Ship / Hold Here / Rest)
-- and STANCE buttons (Aggressive / Defensive / Passive). Server: RecruitService CrewStatus / CrewOrder / CrewStance.
-- Dismiss stays at the Tavern Keeper. Built only from UIKit helpers (the UI overhaul restyles it).
-- N6 (0.1.289, owner): every card shows the sailor's FACE (VoxelChar from the look the server sends), LOYALTY (bar +
-- tier: Devoted x1.2 / Content / Grumbling x0.5 / Disloyal = no work, leaves at the next port), their IDEAL (likes /
-- hates in the tooltip), favourite dish and mood, and a CONTRACT button; Crew Contracts in the bag are cards below
-- the sailors (face, stats, the loyalty they would start with) with SIGN.
-- CR2 / CR3 (owner: ship posts, Helmsman / Lookout / boarding party, errands): every card has a POST button (where
-- they stand on your ship: picker of Config/Recruits R.Posts) and an ERRAND button (kind, then 15 / 30 / 60 min; RECALL
-- while out). A SHIP ORDERS bar over the list: the Helmsman's order (hold course / sail to a visited island / circle
-- the nearest foe / heave to) and BOARD! / RECALL for the boarding party. Server: CrewPost / HelmOrder / CrewBoard /
-- CrewErrand (RecruitService).
-- GUI v2 phase C (0.1.309): no window of its own any more: CP.Build(page) fills the Sailors tab of the merged Crew
-- window (Panels.Crew: Sailors | Party | Crew); the CrewPick pickers stay their own small windows.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Recruits = require(ReplicatedStorage.Shared.Config.Recruits)
local Islands = require(ReplicatedStorage.Shared.Config.Islands)
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local ItemDB = require(ReplicatedStorage.Shared.Modules.ItemDB)
local VoxelChar = require(ReplicatedStorage.Shared.Modules.VoxelChar)
local UI = require(script.Parent.UIKit)
local State = require(script.Parent.Parent.State)

local CP = {}
local T = UI.Theme
local New = UI.New

CP.Orders = {
	{ id = "follow", label = "FOLLOW", color = T.Green, tip = "Walks with you and fights beside you" },
	{ id = "guard", label = "GUARD SHIP", color = T.Ocean, tip = "Stays on your ship: fights boarders, Gunners man the guns while you are ashore" },
	{ id = "hold", label = "HOLD HERE", color = T.Gold, tip = "Stands in front of you now and fights anything hostile near that spot" },
	{ id = "rest", label = "REST", color = T.Grey, tip = "Rests at the tavern: heals fast, gives no ship bonus" },
}
CP.Stances = {
	{ id = "aggressive", label = "AGGRESSIVE", color = T.Red, tip = "Hits what you hit and hostile monsters near" },
	{ id = "defensive", label = "DEFENSIVE", color = T.Ocean, tip = "Only fights what attacks you or the crew" },
	{ id = "passive", label = "PASSIVE", color = T.Grey, tip = "Never attacks; falls back to you when hit" },
}

local function req(action, payload)
	local res = Net.Request(action, payload)
	if res.msg and not res.throttled then
		UI.Toast(res.msg, res.ok and "good" or "bad")
	end
	return res
end

local function countFollow(list)
	local n = 0
	for _, s in ipairs(list) do
		n += s.order == "follow" and 1 or 0
	end
	return n
end

-- a row of choice buttons. 0.1.301 UI polish: a segmented control like every TabBar: the chosen one gold, the others
-- secondary, every label at one size (they were green / blue / red / grey picks with labels from tiny to huge)
local function choiceRow(parent, y, title, opts, current, onPick)
	UI.Text(parent, title, 12, T.TextSoft, "Display", { Position = UDim2.fromOffset(146, y + 8), Size = UDim2.fromOffset(72, 18), TextWrapped = false })
	local labels = {}
	for _, o in ipairs(opts) do
		table.insert(labels, o.label)
	end
	local cap = UI.RowTextMax(labels, 116 - 16, 14)
	for i, o in ipairs(opts) do
		local on = o.id == current
		local btn, h = UI.Button(parent, o.label, on and "gold" or "secondary", UDim2.fromOffset(116, 34), function()
			if not on then
				onPick(o.id)
			end
		end)
		UI.ButtonTextMax(btn, cap)
		h.Name = "Opt_" .. o.id
		h.Position = UDim2.fromOffset(222 + (i - 1) * 122, y)
		if not on then
			btn.TextColor3 = T.TextBody
		end
		UI.Tooltip(btn, function()
			return "<b>" .. o.label .. "</b>  " .. o.tip, o.color
		end)
	end
end

-- CR2 / CR3: a small window of choices. opts = { { label, variant, tip, fn } }; a pick closes it, then runs fn
local function picker(title, text, opts, cols)
	cols = cols or 3
	local rows = math.ceil(#opts / cols)
	local win = UI.Window("CrewPick", title, UDim2.fromOffset(cols * 196 + 40, 140 + rows * 52), T.Ocean, "🧭")
	UI.Text(win.body, text, 15, T.TextSoft, "Semi", { Size = UDim2.new(1, -8, 0, 40), TextWrapped = true })
	local grid = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 1, -46), Parent = win.body })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(186, 44), CellPadding = UDim2.fromOffset(10, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	for i, o in ipairs(opts) do
		local btn, h = UI.Button(grid, o[1], o[2] or "secondary", UDim2.fromOffset(186, 44), function()
			win:Destroy()
			if o[4] then
				o[4]()
			end
		end)
		h.LayoutOrder = i
		UI.ButtonTextMax(btn, 13)
		if o[3] then
			UI.Tooltip(btn, function()
				return o[3], T.Gold
			end)
		end
	end
	return win
end

local function postPicker(s, apply)
	local opts = {}
	for _, id in ipairs(Recruits.PostOrder) do
		local p = Recruits.Posts[id]
		table.insert(opts, { p.icon .. " " .. p.label, id == s.post and "gold" or "secondary", "<b>" .. p.label .. "</b>  " .. p.desc, function()
			if id ~= s.post then
				apply("CrewPost", { seed = s.seed, post = id })
			end
		end })
	end
	picker("Post: " .. (s.name or ""), "Where " .. (s.name or "they") .. " stands on your ship. Their job bonus counts at any post.", opts, 3)
end

local function errandPicker(s, apply)
	local opts = {}
	for _, kind in ipairs(Recruits.ErrandOrder) do
		local e = Recruits.Errands[kind]
		local fit = e.prof and e.prof == s.prof
		table.insert(opts, { e.icon .. " " .. e.label, fit and "gold" or "secondary", "<b>" .. e.label .. "</b>  " .. e.desc
			.. (fit and "\n" .. (Recruits.Professions[s.prof] or {}).name .. ": x" .. Recruits.ErrandFit .. " loot" or ""), function()
			local times = {}
			for _, m in ipairs(Recruits.ErrandTimes) do
				table.insert(times, { m .. " MIN", "secondary", Recruits.ErrandPreview(s, kind, m, function(id)
					local d = ItemDB.Get(id)
					return d and d.name or id
				end), function()
					apply("CrewErrand", { seed = s.seed, kind = kind, mins = m })
				end })
			end
			picker(e.label .. ": how long?", "Real time: they come back even while you are offline. Hover a time to see what they may bring.", times, 3)
		end })
	end
	picker("Errand: " .. (s.name or ""), "Send " .. (s.name or "them") .. " off on an errand. While away they give no ship bonus and don't fight.", opts, 3)
end

CP.PostPicker, CP.ErrandPicker = postPicker, errandPicker -- (tools/ui_harness snapshots them)

-- N6: a head-and-shoulders portrait of the sailor (still), built from the look the server sent; false if none
local function facePortrait(stage, s, size)
	if type(s.look) ~= "table" then
		return false
	end
	local ok = pcall(function()
		local m = VoxelChar.Preview(s.look, s.race, s.variant, nil, { lite = true })
		local vp = UI.New("ViewportFrame", {
			Name = "Face", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size),
			Ambient = Color3.fromRGB(170, 170, 190), LightColor = Color3.fromRGB(255, 250, 240), LightDirection = Vector3.new(-0.6, -1, -0.8),
			Parent = stage,
		})
		m.Parent = vp
		local cam = Instance.new("Camera")
		cam.FieldOfView = 32
		local pos, at = VoxelChar.FitCamera(m, math.rad(18), 0.06, 32, "VoxelHead", 1.9)
		cam.CFrame = CFrame.lookAt(pos, at - Vector3.new(0, 0.35, 0))
		cam.Parent = vp
		vp.CurrentCamera = cam
	end)
	return ok
end

local function dishName(id)
	local def = id and ItemDB.Get(id)
	return def and def.name or tostring(id or "?")
end

-- N6: LOYALTY bar + tier, IDEAL chip (tooltip: likes / hates), favourite dish + mood
local function loyaltyRow(row, y, s)
	local v = tonumber(s.loyalty) or Recruits.Loyalty.Start
	local tier = Recruits.LoyaltyTier(v)
	UI.Text(row, "LOYALTY", 12, T.TextSoft, "Display", { Position = UDim2.fromOffset(146, y + 2), Size = UDim2.fromOffset(72, 18), TextWrapped = false })
	local bar = UI.Bar(row, tier.color, UDim2.fromOffset(220, 18), tostring(v), math.clamp(v / 100, 0, 1)) -- 0.1.301: the tier word is the mood line below (it spilled out of the bar)
	bar.back.Position = UDim2.fromOffset(222, y)
	local info = Recruits.Ideals[s.ideal or ""]
	if info then
		local chip = UI.Text(row, info.icon .. " " .. s.ideal, 14, T.Gold, "Display",
			{ Position = UDim2.fromOffset(454, y), Size = UDim2.fromOffset(130, 20), TextWrapped = false })
		UI.Tooltip(chip, function()
			return "<b>Ideal: " .. s.ideal .. "</b>\nLikes: " .. info.like .. "\nHates: " .. info.hate, T.Gold
		end)
	end
	UI.Text(row, "🍖 Loves " .. dishName(s.fav), 13, T.TextSoft, "Semi",
		{ Position = UDim2.fromOffset(590, y + 1), Size = UDim2.new(1, -600, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	local mood = UI.Text(row, tier.mood .. "  •  works x" .. tier.mult, 13, tier.color, "Semi",
		{ Position = UDim2.fromOffset(146, y + 24), Size = UDim2.new(1, -160, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	return bar, mood
end

-- one sailor card; returns the live widgets (hp bar, state line) for the refresh loop
local function card(parent, order, s, apply)
	local prof = Recruits.Professions[s.prof] or {}
	local tier = Recruits.Tier(s)
	local row = New("Frame", { Name = "Sailor_" .. tostring(s.seed), BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, -10, 0, 268), LayoutOrder = order, Parent = parent })
	UI.Corner(row, 10)
	UI.Stroke(row, tier.color:Lerp(T.Edge, 0.5), 2)
	New("Frame", { BackgroundColor3 = tier.color, BorderSizePixel = 0, Size = UDim2.new(0, 6, 1, 0), Parent = row })
	-- portrait: the walking model when it is near, else the job icon on the tier colour
	local stage = New("Frame", { BackgroundColor3 = tier.color:Lerp(T.PanelDeep, 0.6), Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(120, 120), ClipsDescendants = true, Parent = row })
	UI.Corner(stage, 10)
	local shown = facePortrait(stage, s, 120)
	if not shown and typeof(s.model) == "Instance" and s.model.Parent then
		local ok = pcall(function()
			local m = s.model:Clone()
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("ProximityPrompt") or d:IsA("BillboardGui") then
					d:Destroy()
				end
			end
			UI.ModelViewOf(stage, m, 120, 0.4)
		end)
		shown = ok
	end
	if not shown then
		local chip = UI.IconChip(stage, prof.icon or "🧑‍✈️", tier.color, 84)
		chip.AnchorPoint = Vector2.new(0.5, 0.5)
		chip.Position = UDim2.fromScale(0.5, 0.5)
	end
	UI.Text(row, string.rep("★", s.stars or 1) .. " " .. string.upper(tier.name), 12, T.Gold, "Display",
		{ Position = UDim2.fromOffset(14, 134), Size = UDim2.fromOffset(120, 16), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
	-- name, job, HP, where
	UI.Text(row, s.name or "?", 18, tier.color, "Display", { Position = UDim2.fromOffset(146, 8), Size = UDim2.new(1, -160, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	UI.Text(row, (prof.icon or "") .. " " .. (prof.name or "") .. "  •  " .. (s.race or "") .. "  •  Skill " .. (s.skill or 100) .. "%  •  " .. Recruits.EffectText(s), 13, T.TextSoft, "Semi",
		{ Position = UDim2.fromOffset(146, 32), Size = UDim2.new(1, -160, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	local max = math.max(1, s.max or 1)
	local bar = UI.Bar(row, s.down and T.Red or T.Green, UDim2.fromOffset(220, 16), (s.hp or 0) .. " / " .. max, math.clamp((s.hp or 0) / max, 0, 1))
	bar.back.Position = UDim2.fromOffset(146, 56)
	local where = UI.Text(row, s.where or "", 13, s.down and T.Red or T.Text, "Semi", { Position = UDim2.fromOffset(378, 54), Size = UDim2.new(1, -392, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	choiceRow(row, 88, "ORDER", CP.Orders, s.order, function(id)
		apply("CrewOrder", { seed = s.seed, order = id })
	end)
	choiceRow(row, 132, "STANCE", CP.Stances, s.stance, function(id)
		apply("CrewStance", { seed = s.seed, stance = id })
	end)
	local lbar = loyaltyRow(row, 176, s)
	-- CONTRACT: the sailor leaves the crew as a Crew Contract item (sell it in a stall, or sign it back)
	local cbtn, ch = UI.Button(row, "CONTRACT", "secondary", UDim2.fromOffset(120, 32), function()
		UI.Confirm("Write " .. (s.name or "this sailor") .. " into a Crew Contract? They leave your crew; the contract goes to your bag (sell it, or sign it back: their loyalty stays with you).", function()
			apply("MakeContract", { seed = s.seed })
		end, nil, "WRITE IT", "KEEP")
	end)
	UI.ButtonTextMax(cbtn, 12)
	ch.Name = "Contract"
	ch.Position = UDim2.fromOffset(14, 160)
	-- CR2: POST (where they stand on your ship); CR3: ERRAND (send off / recall)
	local post = Recruits.Posts[s.post or "auto"] or Recruits.Posts.auto
	UI.Text(row, "POST", 12, T.TextSoft, "Display", { Position = UDim2.fromOffset(146, 228), Size = UDim2.fromOffset(72, 18), TextWrapped = false })
	local pbtn, ph = UI.Button(row, post.icon .. " " .. post.label, (s.post or "auto") == "auto" and "secondary" or "gold", UDim2.fromOffset(238, 34), function()
		postPicker(s, apply)
	end)
	UI.ButtonTextMax(pbtn, 14)
	ph.Name = "Post"
	ph.Position = UDim2.fromOffset(222, 220)
	UI.Tooltip(pbtn, function()
		return "<b>Post: " .. post.label .. "</b>  " .. post.desc .. "\nClick to change", T.Gold
	end)
	UI.Text(row, "ERRAND", 12, T.TextSoft, "Display", { Position = UDim2.fromOffset(476, 228), Size = UDim2.fromOffset(72, 18), TextWrapped = false })
	local out = s.order == "errand" and s.errand
	local ebtn, eh = UI.Button(row, out and "RECALL" or "SEND OFF", out and "danger" or "secondary", UDim2.fromOffset(180, 34), function()
		if out then
			UI.Confirm("Call " .. (s.name or "them") .. " back now? They drop the errand and bring nothing.", function()
				apply("CrewErrand", { seed = s.seed, cmd = "recall" })
			end, nil, "RECALL", "LET THEM GO ON")
		else
			errandPicker(s, apply)
		end
	end)
	UI.ButtonTextMax(ebtn, 14)
	eh.Name = "Errand"
	eh.Position = UDim2.fromOffset(556, 220)
	return { bar = bar, where = where, order = s.order, stance = s.stance, loyalty = lbar }
end

-- N6: a Crew Contract from the bag as a card: face, stars, job, Ideal, the loyalty they start with, SIGN
local function contractCard(parent, order, c, apply)
	local prof = Recruits.Professions[c.prof] or {}
	local tier = Recruits.Tier(c)
	local row = New("Frame", { Name = "Contract_" .. tostring(c.uid), BackgroundColor3 = T.Inset or T.PanelDeep, Size = UDim2.new(1, -10, 0, 120), LayoutOrder = order, Parent = parent })
	UI.Corner(row, 10)
	UI.Stroke(row, T.Gold, 2)
	local stage = New("Frame", { BackgroundColor3 = tier.color:Lerp(T.PanelDeep, 0.6), Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(100, 100), ClipsDescendants = true, Parent = row })
	UI.Corner(stage, 10)
	if not facePortrait(stage, c, 100) then
		local chip = UI.IconChip(stage, prof.icon or "🧑‍✈️", tier.color, 70)
		chip.AnchorPoint = Vector2.new(0.5, 0.5)
		chip.Position = UDim2.fromScale(0.5, 0.5)
	end
	UI.Text(row, "📜 " .. (c.name or "?"), 17, tier.color, "Display", { Position = UDim2.fromOffset(122, 8), Size = UDim2.new(1, -270, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	UI.Text(row, string.rep("★", c.stars or 1) .. " " .. tier.name .. "  •  " .. (prof.icon or "") .. " " .. (prof.name or "") .. "  •  Skill " .. (c.skill or 100) .. "%  •  " .. Recruits.EffectText(c), 13, T.TextSoft, "Semi",
		{ Position = UDim2.fromOffset(122, 34), Size = UDim2.new(1, -270, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	local info = Recruits.Ideals[c.ideal or ""]
	local lt = Recruits.LoyaltyTier(c.loyalty or Recruits.Loyalty.ContractStart)
	UI.Text(row, (info and (info.icon .. " " .. c.ideal .. "  •  ") or "") .. "🍖 Loves " .. dishName(c.fav), 13, T.Gold, "Semi",
		{ Position = UDim2.fromOffset(122, 58), Size = UDim2.new(1, -270, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	UI.Text(row, (c.mine and "Your own contract: loyalty " or "New captain: starts at loyalty ") .. (c.loyalty or "?") .. " (" .. lt.id .. ")", 13, lt.color, "Semi",
		{ Position = UDim2.fromOffset(122, 82), Size = UDim2.new(1, -270, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	local _, h = UI.Button(row, "SIGN", T.Green, UDim2.fromOffset(120, 40), function()
		apply("SignContract", { uid = c.uid })
	end)
	h.Name = "Sign"
	h.AnchorPoint = Vector2.new(1, 0.5)
	h.Position = UDim2.new(1, -12, 0.5, 0)
end

-- the order / stance of every sailor in one string: a change means the cards must be rebuilt
local function shape(list)
	local parts = {}
	for _, s in ipairs(list) do
		table.insert(parts, tostring(s.seed) .. s.order .. s.stance .. tostring(s.model ~= nil) .. Recruits.LoyaltyTier(tonumber(s.loyalty) or 60).id
			.. tostring(s.post) .. (s.errand and s.errand.kind or ""))
	end
	return table.concat(parts, ";")
end
local function shapeContracts(list)
	local parts = {}
	for _, c in ipairs(list or {}) do
		table.insert(parts, tostring(c.uid))
	end
	return table.concat(parts, ";")
end

-- GUI v2 phase C (0.1.309): the Sailors TAB of the Crew window (Panels.Crew builds the window + tab bar and hands
-- its page frame in here; the page is destroyed on a tab switch, which also ends the live refresh below)
function CP.Build(body)
	local res = Net.Request("CrewStatus", {})
	local data = res.ok and type(res.data) == "table" and res.data or { cap = 4, list = {} }
	UI.List(body, nil, 8)
	local head = UI.Section(body, "🧑‍✈️", "Your Sailors", T.Ocean, "")
	head.LayoutOrder = 1
	local info = UI.Text(body, "", 14, T.TextSoft, "Semi", { Size = UDim2.new(1, -8, 0, 20), LayoutOrder = 2, TextWrapped = false })
	-- owner 7 Dec: a parked ship nobody guards can be sunk (NPC pirates, forts, sea beasts): say so plainly
	local warnL = UI.Text(body, "", 14, T.Red, "Semi", { Size = UDim2.new(1, -8, 0, 20), LayoutOrder = 3, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
	-- CR2: SHIP ORDERS (the Helmsman's order, the boarding party)
	local shipBar = New("Frame", { Name = "ShipOrders", BackgroundColor3 = T.Inset or T.PanelDeep, Size = UDim2.new(1, -8, 0, 44), LayoutOrder = 4, Parent = body })
	UI.Corner(shipBar, 10)
	local scroll = UI.Scroll(body, UDim2.new(1, 0, 1, -192))
	scroll.LayoutOrder = 5
	UI.List(scroll, nil, 8)
	UI.Text(body, "Hold the Sailors key for quick orders. Loyalty: feed them from the Larder (their favourite most of all) and sail by their Ideal; a Disloyal sailor leaves at the next port.",
		12, T.TextSoft, "Semi", { Size = UDim2.new(1, -8, 0, 32), LayoutOrder = 6, TextWrapped = true })
	local barKey
	local function shipOrders(d, apply)
		local key = d.helm and (d.helm.mode .. d.helm.text) or "-"
		key ..= tostring(d.boarding) .. tostring(d.ship) .. tostring(d.lookout)
		if key == barKey then
			return
		end
		barKey = key
		for _, c in ipairs(shipBar:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local look = d.lookout and ("  •  🔭 " .. d.lookout) or ""
		local text = d.helm and ("🧭 " .. d.helm.name .. ": " .. d.helm.text .. look)
			or (d.ship and ("🧭 No Helmsman: POST a sailor to the helm" .. look) or "🧭 Ship orders: launch your ship first")
		UI.Text(shipBar, text, 13, d.helm and T.Gold or T.TextSoft, "Semi", { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -600, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
		local x = -10
		local function btn(label, variant, tip, fn)
			local b, h = UI.Button(shipBar, label, variant, UDim2.fromOffset(108, 34), fn)
			UI.ButtonTextMax(b, 12)
			h.AnchorPoint = Vector2.new(1, 0.5)
			h.Position = UDim2.new(1, x, 0.5, 0)
			x -= 114
			UI.Tooltip(b, function()
				return tip, T.Gold
			end)
		end
		if d.ship then
			btn(d.boarding and "RECALL" or "BOARD!", d.boarding and "secondary" or "danger", d.boarding and "Call the boarding party back aboard"
				or "Boarding party (POST: BOARDING) jumps onto the enemy ship alongside and fights her crew", function()
				apply("CrewBoard", { cmd = d.boarding and "recall" or "board" })
			end)
		end
		if d.helm then
			local cur = d.helm.mode
			btn("HEAVE TO", cur == "stop" and "gold" or "secondary", "The Helmsman stops the ship", function()
				apply("HelmOrder", { mode = "stop" })
			end)
			btn("CIRCLE FOE", cur == "circle" and "gold" or "secondary", "Circles the nearest enemy ship or sea beast, broadside on", function()
				apply("HelmOrder", { mode = "circle" })
			end)
			btn("SAIL TO...", cur == "island" and "gold" or "secondary", "Sails to an island you have been to", function()
				local opts = {}
				local p = State.profile
				for _, isl in ipairs(Islands.List or Islands.Route or {}) do
					if p and p.unlocked and p.unlocked[isl.id] then
						table.insert(opts, { isl.name, "secondary", nil, function()
							apply("HelmOrder", { mode = "island", island = isl.id })
						end })
					end
				end
				if #opts == 0 then
					UI.Toast("No island visited yet", "bad")
					return
				end
				picker("Sail to", "The Helmsman sets course and heaves to off the island. Take the wheel any time.", opts, 3)
			end)
			btn("HOLD COURSE", cur == "course" and "gold" or "secondary", "Keeps the ship on her present heading (steers round islands and rocks)", function()
				apply("HelmOrder", { mode = "course" })
			end)
		end
	end
	local live, built = {}, nil
	local function render(d)
		data = d or data
		local list = data.list or {}
		info.Text = string.format("Following: %d / %d   •   %d sailor%s", countFollow(list), data.cap or 4, #list, #list == 1 and "" or "s")
		local hull = data.hull and ("   •   Ship hull " .. data.hull .. "%") or ""
		if data.ship and (data.guards or 0) == 0 and not data.aboard then
			warnL.Text = "Nobody guards your ship! Pirates, forts and sea beasts can sink it while you are away." .. hull
			warnL.TextColor3 = T.Red
		elseif data.ship then
			warnL.Text = (data.guards or 0) .. " on Guard Ship" .. hull
			warnL.TextColor3 = T.Green
		else
			warnL.Text = "No ship out: Guard Ship sailors board when you uncork it."
			warnL.TextColor3 = T.TextSoft
		end
		pcall(shipOrders, data, function(action, payload)
			local r = req(action, payload)
			if r.ok and type(r.data) == "table" then
				render(r.data)
			end
		end)
		local fsh = {}
		for _, f in ipairs(data.fleet or {}) do
			table.insert(fsh, f.seed .. ":" .. f.loyalty)
		end
		local sh = shape(list) .. "|" .. shapeContracts(data.contracts) .. "|" .. table.concat(fsh, ",")
		if sh == built then
			-- same cards: only the live parts move
			for _, s in ipairs(list) do
				local w = live[s.seed]
				if w then
					local max = math.max(1, s.max or 1)
					w.bar:Set(math.clamp((s.hp or 0) / max, 0, 1), (s.hp or 0) .. " / " .. max)
					w.where.Text = s.where or ""
					w.where.TextColor3 = s.down and T.Red or T.Text
					if w.loyalty then
						local v = tonumber(s.loyalty) or 60
						w.loyalty:Set(math.clamp(v / 100, 0, 1), tostring(v))
					end
				end
			end
			return
		end
		built = sh
		live = {}
		for _, c in ipairs(scroll:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local function apply(action, payload)
			local r = req(action, payload)
			if r.ok and type(r.data) == "table" then
				render(r.data)
			elseif r.ok then
				local s2 = Net.Request("CrewStatus", {}) -- contracts answer with a message only: fetch the new state
				if s2.ok and type(s2.data) == "table" and scroll.Parent then
					render(s2.data)
				end
			end
		end
		for i, s in ipairs(list) do
			live[s.seed] = card(scroll, i, s, apply)
		end
		if #list == 0 then
			UI.Text(scroll, "No sailors yet. Sailors looking for a ship hang around the Tavern Keeper: walk up to one and press T.", 15, T.TextSoft, "Semi",
				{ Size = UDim2.new(1, -8, 0, 44), LayoutOrder = 1, TextWrapped = true })
		end
		-- Ships v3 N7: your consort fleet (ships that struck their colours and joined you): they eat from the Larder at
		-- crew meals and judge your deeds by their captain's Ideal; an instigator among them may turn the whole fleet
		local fleet = data.fleet or {}
		if #fleet > 0 then
			UI.Text(scroll, "⚓ Your fleet (" .. #fleet .. ")", 16, T.Gold, "Display", { Name = "FleetHead", Size = UDim2.new(1, -8, 0, 28), LayoutOrder = 500, TextWrapped = false })
			for i, f in ipairs(fleet) do
				local row = New("Frame", { Size = UDim2.new(1, -8, 0, 50), BackgroundColor3 = T.Inset or T.PanelDeep, LayoutOrder = 500 + i, Parent = scroll })
				UI.Corner(row, 10)
				local tier = Recruits.LoyaltyTier(f.loyalty)
				UI.Text(row, f.name .. "  -  " .. f.captain, 14, T.Text, "Display", { Position = UDim2.fromOffset(12, 4), Size = UDim2.new(0.55, -12, 0, 20), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left })
				local idealL = UI.Text(row, f.icon .. " " .. f.ideal .. "  •  " .. (f.loyalty < Recruits.Fleet.Warn and "grumbling, may leave or worse" or tier.mood), 13, T.TextSoft, "Semi",
					{ Position = UDim2.fromOffset(12, 25), Size = UDim2.new(0.55, -12, 0, 20), TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left })
				UI.Tooltip(idealL, function()
					return f.ideal .. " likes: " .. f.like .. "\nHates: " .. f.hate
				end)
				local bar = UI.Bar(row, tier.color, UDim2.new(0.42, -12, 0, 18), "")
				bar.back.Position = UDim2.new(0.58, 0, 0.5, -9)
				bar:Set(math.clamp(f.loyalty / 100, 0, 1), f.loyalty .. "  " .. string.upper(tier.id))
			end
		end
		local cons = data.contracts or {}
		if #cons > 0 then
			UI.Text(scroll, "📜 Crew Contracts in your bag (" .. #cons .. ")", 16, T.Gold, "Display", { Name = "ContractsHead", Size = UDim2.new(1, -8, 0, 28), LayoutOrder = 600, TextWrapped = false })
			for i, c in ipairs(cons) do
				contractCard(scroll, 600 + i, c, apply)
			end
		end
	end
	render(data)
	-- live HP / where while the window is open
	task.spawn(function()
		while scroll.Parent do
			task.wait(1.5)
			if not scroll.Parent then
				break
			end
			local r = Net.Request("CrewStatus", {})
			if r.ok and type(r.data) == "table" and scroll.Parent then
				render(r.data)
			end
		end
	end)
end

return CP
