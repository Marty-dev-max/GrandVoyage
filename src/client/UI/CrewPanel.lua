-- CrewPanel (0.1.144-remake, CR1 of docs/Plan-CrewOrders.md): the "Sailors" window (never "Crew": that is the
-- player guild on G). Opens anywhere: menu tile / menu wheel, the Sailors key (tap; hold = the command wheel,
-- Controllers/CrewOrders). One card per recruited sailor: portrait (their model while they walk with you, else the
-- job icon), stars + tier, job, HP bar, where they are now, ORDER buttons (Follow / Guard Ship / Hold Here / Rest)
-- and STANCE buttons (Aggressive / Defensive / Passive). Server: RecruitService CrewStatus / CrewOrder / CrewStance.
-- Dismiss / Contract stay at the Tavern Keeper. Built only from UIKit helpers (the UI overhaul restyles it).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Recruits = require(ReplicatedStorage.Shared.Config.Recruits)
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local UI = require(script.Parent.UIKit)

local CP = {}
local T = UI.Theme
local New = UI.New
local ID = "Sailors"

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

-- a row of choice buttons; the chosen one is lit in its own colour
local function choiceRow(parent, y, title, opts, current, onPick)
	UI.Text(parent, title, 12, T.TextSoft, "Display", { Position = UDim2.fromOffset(146, y + 8), Size = UDim2.fromOffset(72, 18), TextWrapped = false })
	for i, o in ipairs(opts) do
		local on = o.id == current
		local btn, h = UI.Button(parent, o.label, on and o.color or T.PanelDeep, UDim2.fromOffset(116, 34), function()
			if not on then
				onPick(o.id)
			end
		end)
		btn.TextSize = 12
		h.Name = "Opt_" .. o.id
		h.Position = UDim2.fromOffset(222 + (i - 1) * 122, y)
		if not on then
			btn.TextColor3 = T.TextSoft
		else
			-- Studio check 0.1.150: grey picks (Rest / Passive) read darker than the unpicked buttons: gold rim on the pick
			local s = btn:FindFirstChildOfClass("UIStroke")
			if s then
				s.Color, s.Thickness, s.Transparency = T.Focus, 2, 0
			else
				UI.Stroke(btn, T.Focus, 2)
			end
		end
		UI.Tooltip(btn, function()
			return "<b>" .. o.label .. "</b>  " .. o.tip, o.color
		end)
	end
end

-- one sailor card; returns the live widgets (hp bar, state line) for the refresh loop
local function card(parent, order, s, apply)
	local prof = Recruits.Professions[s.prof] or {}
	local tier = Recruits.Tier(s)
	local row = New("Frame", { Name = "Sailor_" .. tostring(s.seed), BackgroundColor3 = T.PanelDeep, Size = UDim2.new(1, -10, 0, 176), LayoutOrder = order, Parent = parent })
	UI.Corner(row, 10)
	UI.Stroke(row, tier.color:Lerp(T.Edge, 0.5), 2)
	New("Frame", { BackgroundColor3 = tier.color, BorderSizePixel = 0, Size = UDim2.new(0, 6, 1, 0), Parent = row })
	-- portrait: the walking model when it is near, else the job icon on the tier colour
	local stage = New("Frame", { BackgroundColor3 = tier.color:Lerp(T.PanelDeep, 0.6), Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(120, 120), ClipsDescendants = true, Parent = row })
	UI.Corner(stage, 10)
	local shown = false
	if typeof(s.model) == "Instance" and s.model.Parent then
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
	return { bar = bar, where = where, order = s.order, stance = s.stance }
end

-- the order / stance of every sailor in one string: a change means the cards must be rebuilt
local function shape(list)
	local parts = {}
	for _, s in ipairs(list) do
		table.insert(parts, tostring(s.seed) .. s.order .. s.stance .. tostring(s.model ~= nil))
	end
	return table.concat(parts, ";")
end

function CP.Open()
	local res = Net.Request("CrewStatus", {})
	local data = res.ok and type(res.data) == "table" and res.data or { cap = 4, list = {} }
	local win = UI.Window(ID, "Sailors", UDim2.fromOffset(780, 620), T.Ocean, "🧑‍✈️")
	UI.List(win.body, nil, 8)
	local head = UI.Section(win.body, "🧑‍✈️", "Your Sailors", T.Ocean, "")
	head.LayoutOrder = 1
	local info = UI.Text(win.body, "", 14, T.TextSoft, "Semi", { Size = UDim2.new(1, -8, 0, 20), LayoutOrder = 2, TextWrapped = false })
	-- owner 7 Dec: a parked ship nobody guards can be sunk (NPC pirates, forts, sea beasts): say so plainly
	local warnL = UI.Text(win.body, "", 14, T.Red, "Semi", { Size = UDim2.new(1, -8, 0, 20), LayoutOrder = 3, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
	local scroll = UI.Scroll(win.body, UDim2.new(1, 0, 1, -140))
	scroll.LayoutOrder = 4
	UI.List(scroll, nil, 8)
	UI.Text(win.body, "Hold the Sailors key for quick orders (attack, fall back, hold, stand down, help up). Dismiss or make a contract at the Tavern Keeper.",
		12, T.TextSoft, "Semi", { Size = UDim2.new(1, -8, 0, 32), LayoutOrder = 5, TextWrapped = true })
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
		local sh = shape(list)
		if sh == built then
			-- same cards: only the live parts move
			for _, s in ipairs(list) do
				local w = live[s.seed]
				if w then
					local max = math.max(1, s.max or 1)
					w.bar:Set(math.clamp((s.hp or 0) / max, 0, 1), (s.hp or 0) .. " / " .. max)
					w.where.Text = s.where or ""
					w.where.TextColor3 = s.down and T.Red or T.Text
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
			end
		end
		for i, s in ipairs(list) do
			live[s.seed] = card(scroll, i, s, apply)
		end
		if #list == 0 then
			UI.Text(scroll, "No sailors yet. Sailors looking for a ship hang around the Tavern Keeper: walk up to one and press E.", 15, T.TextSoft, "Semi",
				{ Size = UDim2.new(1, -8, 0, 44), LayoutOrder = 1, TextWrapped = true })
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
	return win
end

return CP
