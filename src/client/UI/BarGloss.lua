-- 0.1.357 (owner, Cube World reference: "Glossy Gradient"): every bar whose value rises or falls (player and monster
-- HP, SP, boss, ship, breath, the style meter liquid...) looks like glass or clear gel. One place for the look:
--   * a shade gradient on the fill itself: full colour on the upper half, deeper toward the bottom (it only
--     multiplies, so code that recolours the fill later, e.g. HP turning red, keeps working). Skipped when the fill
--     already has its own UIGradient (UI.Bar, the HUD bars): those keep their colour ramp;
--   * a bright highlight band over the top ~45 %, white fading out downward;
--   * a thin shine line 1 px under the top edge (inset 2 px);
--   * a soft dark line along the bottom edge.
-- All overlays sit in a Folder "Gloss" (a UIListLayout on the fill never lays them out; GuiObjects in a Folder still
-- draw inside the nearest GuiObject) and scale with the fill, so they follow its width as the value changes.
-- opts.vertical = true: a fill that grows upward (style meter): the band runs down the left side instead.
-- opts.thin = true: bars ~6 px high or less (overhead mob bars, party bars): a softer band (a full-strength one turned
-- the whole upper half white) and no 1 px shine line (it would fill the whole band). opts.noLine only drops the line.
local BarGloss = {}
-- "soft" (first pass) or "strong" (coordinator / owner: the glass has to read at a glance: near-white top with a
-- hard-ish edge, saturated middle, clearly darker bottom quarter, bright top shine, dark bottom edge)
BarGloss.Style = "strong"

local function new(class, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	inst.Parent = props.Parent
	return inst
end

local WHITE = Color3.new(1, 1, 1)

function BarGloss.Apply(fill, opts)
	if not fill or fill:FindFirstChild("Gloss") then
		return
	end
	opts = opts or {}
	local strong = BarGloss.Style == "strong"
	local vertical = opts.vertical == true
	local z = fill.ZIndex + 1
	if not fill:FindFirstChildOfClass("UIGradient") then
		new("UIGradient", {
			Name = "GlossShade",
			Rotation = vertical and 0 or 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, WHITE),
				ColorSequenceKeypoint.new(0.5, Color3.new(0.9, 0.9, 0.9)),
				ColorSequenceKeypoint.new(1, Color3.new(0.55, 0.55, 0.55)),
			}),
			Parent = fill,
		})
	end
	local folder = new("Folder", { Name = "Gloss", Parent = fill })
	local corner = fill:FindFirstChildOfClass("UICorner")
	-- the highlight band (the "glass" reflection)
	local band = new("Frame", {
		Name = "GlossBand",
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Size = vertical and UDim2.fromScale(0.45, 1) or UDim2.fromScale(1, strong and 0.45 or 0.5),
		ZIndex = z,
		Parent = folder,
	})
	new("UIGradient", {
		Rotation = vertical and 0 or 90,
		-- strong at the top, still clearly lit at its lower edge: the hard step to the deeper half below is what reads
		-- as glass / gel (a soft fade to nothing looked like the plain ramp it replaced)
		Transparency = strong and (opts.thin and NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18),
			NumberSequenceKeypoint.new(0.85, 0.32),
			NumberSequenceKeypoint.new(1, 0.38),
		}) or NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.04),
			NumberSequenceKeypoint.new(0.85, 0.2),
			NumberSequenceKeypoint.new(1, 0.26),
		})) or opts.thin and NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(0.7, 0.68),
			NumberSequenceKeypoint.new(1, 0.78),
		}) or NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(0.7, 0.5),
			NumberSequenceKeypoint.new(1, 0.62),
		}),
		Parent = band,
	})
	if corner then
		corner:Clone().Parent = band
	end
	-- strong: the bottom quarter clearly darker (the "depth" of the gel)
	if strong then
		local deep = new("Frame", {
			Name = "GlossDeep",
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			AnchorPoint = vertical and Vector2.new(1, 0) or Vector2.new(0, 1),
			Position = vertical and UDim2.fromScale(1, 0) or UDim2.fromScale(0, 1),
			Size = vertical and UDim2.fromScale(0.28, 1) or UDim2.fromScale(1, 0.28),
			ZIndex = z,
			Parent = folder,
		})
		new("UIGradient", {
			Rotation = vertical and 0 or 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.78),
				NumberSequenceKeypoint.new(1, 0.48),
			}),
			Parent = deep,
		})
	end
	-- the thin shine line just inside the top edge (left edge on a vertical fill)
	if not opts.noLine and not opts.thin then
		new("Frame", {
			Name = "GlossLine",
			BackgroundColor3 = WHITE,
			BackgroundTransparency = strong and 0 or 0.25,
			BorderSizePixel = 0,
			Position = vertical and UDim2.fromOffset(1, 2) or UDim2.fromOffset(2, 1),
			Size = vertical and UDim2.new(0, 1, 1, -4) or UDim2.new(1, -4, 0, 1),
			ZIndex = z,
			Parent = folder,
		})
	end
	-- a soft dark edge at the bottom (right side on a vertical fill)
	new("Frame", {
		Name = "GlossEdge",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = strong and 0.3 or 0.6,
		BorderSizePixel = 0,
		AnchorPoint = vertical and Vector2.new(1, 0) or Vector2.new(0, 1),
		Position = vertical and UDim2.fromScale(1, 0) or UDim2.fromScale(0, 1),
		Size = vertical and UDim2.new(0, 1, 1, 0) or UDim2.new(1, 0, 0, 1),
		ZIndex = z,
		Parent = folder,
	})
end

return BarGloss
