-- ShipBars (client): an HP bar over every ship at sea (owner, v0.22.4), so you can see how a cannon duel is going.
-- Reads the ship model's HP / MaxHP attributes (ShipService.setAttrs). Enemy and NPC ships always show theirs within
-- range; your own ship shows it for a while after it takes damage (the sailing HUD has the full readout).
-- Same feel as the monster bars: fast drop, a red chunk that drains after a beat, white flash + shake on hits.
-- 0.1.120 (O9): the ship's crew name (attribute "CrewName" since 0.1.122, GuildService.ShipFlag) under the bar, in the side's colour,
-- so you can tell from afar which crew a ship sails for (its sails fly the crew flag).
-- 0.1.264 (Ships v3 N2): a row of part pills under the bar, shown only for damaged parts: SAILS <%> / HELM <%> or
-- HELM OUT / GUNS <working>/<all> (model attributes Rig / Helm / Guns / GunsDown, ShipService.setAttrs).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local BarGloss = require(script.Parent.Parent.UI.BarGloss)

local ShipBars = {}
local player = Players.LocalPlayer
local SHOW_OWN_FOR = 8 -- seconds after a hit
local bars = setmetatable({}, { __mode = "k" })

local function color(r)
	if r > 0.5 then
		return Color3.fromRGB(90, 220, 110)
	elseif r > 0.25 then
		return Color3.fromRGB(255, 200, 60)
	end
	return Color3.fromRGB(255, 80, 70)
end

local function new(class, props)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	o.Parent = props.Parent
	return o
end

local function corner(p)
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = p })
end

local function build(ship)
	local root = ship.PrimaryPart
	if not root then
		return nil
	end
	-- just above the mast tops (NPC ships carry a name plate at +34: stay under it)
	local cf, size = ship:GetBoundingBox()
	local above = cf.Position.Y + size.Y / 2 - root.Position.Y + 3
	if ship:GetAttribute("NPC") then
		above = math.min(above, 29)
	end
	local bb = new("BillboardGui", {
		Name = "GVShipHP",
		Size = UDim2.fromOffset(220, 66),
		StudsOffsetWorldSpace = Vector3.new(0, math.max(10, above), 0),
		MaxDistance = 650,
		LightInfluence = 0,
		AlwaysOnTop = false,
		Adornee = root,
		Parent = root,
	})
	local back = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 13), Size = UDim2.new(1, 0, 0, 14), BackgroundColor3 = Color3.fromRGB(30, 26, 44), BorderSizePixel = 0, Parent = bb })
	corner(back)
	new("UIStroke", { Color = Color3.fromRGB(18, 14, 28), Thickness = 2.5, Parent = back })
	local chunk = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 60, 60), BorderSizePixel = 0, ZIndex = 1, Parent = back })
	corner(chunk)
	local fill = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(90, 220, 110), BorderSizePixel = 0, ZIndex = 2, Parent = back })
	corner(fill)
	new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)), Rotation = 90, Parent = fill })
	BarGloss.Apply(fill) -- 0.1.357: glass / gel look
	local flash = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 4, Parent = back })
	corner(flash)
	local label = new("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5, Text = "",
		FontFace = Font.fromEnum(Enum.Font.Arcade), TextSize = 12, TextColor3 = Color3.new(1, 1, 1),
		Parent = back,
	})
	new("UIStroke", { Color = Color3.fromRGB(18, 14, 28), Thickness = 1.5, Parent = label })
	local scale = new("UIScale", { Parent = back })
	local crew = new("TextLabel", {
		Name = "Crew", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 25), Size = UDim2.new(1, 40, 0, 16),
		BackgroundTransparency = 1, Text = "", FontFace = Font.fromEnum(Enum.Font.Arcade), TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1), Parent = bb,
	})
	new("UIStroke", { Color = Color3.fromRGB(18, 14, 28), Thickness = 1.5, Parent = crew })
	local partsRow = new("Frame", { Name = "Parts", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 44), Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Parent = bb })
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = partsRow })
	local pills = {}
	for i, key in ipairs({ "Rig", "Helm", "Guns", "Leaks" }) do
		local pill = new("TextLabel", {
			Name = key, LayoutOrder = i, Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, Visible = false,
			BackgroundColor3 = Color3.fromRGB(30, 26, 44), BackgroundTransparency = 0.15, BorderSizePixel = 0, Text = "",
			FontFace = Font.fromEnum(Enum.Font.Arcade), TextSize = 12, TextColor3 = Color3.new(1, 1, 1), Parent = partsRow,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 5), Parent = pill })
		new("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = pill })
		pills[key] = pill
	end
	return { bb = bb, crew = crew, pills = pills, back = back, fill = fill, chunk = chunk, flash = flash, label = label, scale = scale, ratio = nil, token = 0, hitAt = 0 }
end

local function update(ship)
	local hp, max = ship:GetAttribute("HP"), ship:GetAttribute("MaxHP")
	if not hp or not max or max <= 0 then
		return
	end
	local st = bars[ship]
	if not st or not st.bb.Parent then
		st = build(ship)
		if not st then
			return
		end
		bars[ship] = st
	end
	local ratio = math.clamp(hp / max, 0, 1)
	local own = ship:GetAttribute("OwnerId") == player.UserId
	st.label.Text = string.format("%d / %d", math.max(0, math.floor(hp)), math.floor(max))
	local crewName = ship:GetAttribute("CrewName")
	local side = ship:GetAttribute("Faction")
	st.crew.Text = type(crewName) == "string" and ("~ " .. crewName .. " ~") or ""
	st.crew.TextColor3 = side == "Pirate" and Color3.fromRGB(255, 130, 130) or (side == "Marine" and Color3.fromRGB(140, 200, 255) or Color3.new(1, 1, 1))
	st.fill.BackgroundColor3 = color(ratio)
	-- part pills: only the damaged ones
	local rig, helm = ship:GetAttribute("Rig") or -1, ship:GetAttribute("Helm") or -1
	local guns, down = ship:GetAttribute("Guns") or 0, ship:GetAttribute("GunsDown") or 0
	local partHit = false
	local function pill(key, show, text, r)
		local p = st.pills[key]
		p.Visible = show
		if show then
			p.Text = text
			p.TextColor3 = color(r)
			partHit = true
		end
	end
	pill("Rig", rig >= 0 and rig < 1, rig <= 0 and "MAST DOWN" or string.format("SAILS %d%%", math.floor(rig * 100 + 0.5)), rig)
	pill("Helm", helm >= 0 and helm < 1, helm <= 0 and "HELM OUT" or string.format("HELM %d%%", math.floor(helm * 100 + 0.5)), helm)
	pill("Guns", guns > 0 and down > 0, string.format("GUNS %d/%d", guns - down, guns), guns > 0 and (guns - down) / guns or 1)
	local leaks = ship:GetAttribute("Leaks") or 0
	pill("Leaks", leaks > 0, "LEAKS " .. leaks, 0) -- Ships v3 N3
	if partHit and st.parts == false then
		st.hitAt = os.clock() -- a part was hit with no hull loss (chain shot): show your own bar too
	end
	st.parts = partHit
	if st.ratio and ratio < st.ratio then
		st.hitAt = os.clock()
		st.token += 1
		local token = st.token
		TweenService:Create(st.fill, TweenInfo.new(0.12), { Size = UDim2.fromScale(ratio, 1) }):Play()
		task.delay(0.35, function()
			if st.token == token then
				TweenService:Create(st.chunk, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(ratio, 1) }):Play()
			end
		end)
		st.scale.Scale = 1 + math.min(0.3, 0.1 + (st.ratio - ratio) * 1.5)
		TweenService:Create(st.scale, TweenInfo.new(0.28, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		st.flash.BackgroundTransparency = 0.2
		TweenService:Create(st.flash, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
	else
		st.fill.Size = UDim2.fromScale(ratio, 1)
		st.chunk.Size = UDim2.fromScale(ratio, 1)
	end
	st.ratio = ratio
	st.bb.Enabled = not own or os.clock() - st.hitAt < SHOW_OWN_FOR
end

local function watch(ship)
	if not ship:IsA("Model") then
		return
	end
	update(ship)
	ship:GetAttributeChangedSignal("HP"):Connect(function()
		update(ship)
	end)
	ship:GetAttributeChangedSignal("MaxHP"):Connect(function()
		update(ship)
	end)
	ship:GetAttributeChangedSignal("CrewName"):Connect(function()
		update(ship)
	end)
	for _, a in ipairs({ "Rig", "Helm", "GunsDown", "Leaks" }) do
		ship:GetAttributeChangedSignal(a):Connect(function()
			update(ship)
		end)
	end
end

function ShipBars.Start()
	local folder = workspace:WaitForChild("Ships", 60)
	if not folder then
		return
	end
	for _, s in ipairs(folder:GetChildren()) do
		task.spawn(watch, s)
	end
	folder.ChildAdded:Connect(function(s)
		task.wait(0.5) -- let the parts and attributes arrive
		watch(s)
	end)
	-- hide your own ship's bar again a while after the last hit
	task.spawn(function()
		while true do
			task.wait(1)
			for ship, st in pairs(bars) do
				if ship.Parent and st.bb.Parent and ship:GetAttribute("OwnerId") == player.UserId then
					st.bb.Enabled = os.clock() - st.hitAt < SHOW_OWN_FOR
				end
			end
		end
	end)
end

return ShipBars
