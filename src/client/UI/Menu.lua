-- Menu (v0.24.0, owner): the title screen you see before playing.
--  * Title: game logo (GameConfig.LogoLines), PLAY (enters the game with the selected character slot) and CHARACTER.
--  * Character: the account's character slots (Config/Looks.Slots) as cards with a live voxel preview. Pick one to
--    open the creator.
--  * Creator: hair / eyes / mouth / shirt / pants / shoes / skin steppers, color targets + palette, Heritage spin
--    (rolled by the server), a dice for a random look, DONE saves the slot.
-- The scene is a small voxel pier built on the client off Daybreak's west shore; the camera is scripted while the
-- menu is open. Every other ScreenGui is hidden until Play. Music: the jazz track (Audio.SetMenuMusic).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local Net = require(ReplicatedStorage.Shared.Modules.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Looks = require(ReplicatedStorage.Shared.Config.Looks)
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Origins = require(ReplicatedStorage.Shared.Config.Origins)
local DamageTypes = require(ReplicatedStorage.Shared.Config.DamageTypes)
local Formulas = require(ReplicatedStorage.Shared.Modules.Formulas)
local VoxelChar = require(ReplicatedStorage.Shared.Modules.VoxelChar)
local UI = require(script.Parent.UIKit)
local Prices = require(script.Parent.Prices)
local Audio = require(script.Parent.Parent.Controllers.Audio)
local Atmos = require(script.Parent.Parent.Controllers.Atmos)

local Menu = {}
local player = Players.LocalPlayer
local New = UI.New
local T = UI.Theme
local F = UI.Fonts

Menu.IsOpen = false
local gui, scaleObj, screens = nil, nil, {}
local hidden = {} -- ScreenGui -> Enabled it wants once the menu closes
local hideConns = {}
local slots = {} -- [i] = summary | false
local slotsLoaded = false -- v0.25.156: until MenuSlots answers, the stage stays empty (it showed the default look)
local slotsFailed = false -- 0.1.236: MenuSlots gave up (the title line says so instead of "NEW CHARACTER")
local bankSpins = 0 -- bought spins on the account (any slot can use them)
local slotLocked = {} -- [i] = true while a paid slot is still locked
local current = 1 -- selected slot
local editing -- { slot, look, heritage, spins }
local creating -- remake R2: { slot, origin, weapon } while picking a new character's Origin + starting weapon
local stage, preview, previewKey
local yaw = 0
local camMode = "title"
local camConn
local blur
local dragging, lastDrag = false, 0

-- the pier sits off Daybreak's west shore, looking east at the island
local STAGE_CF = CFrame.new(-430, 3.2, 26) * CFrame.Angles(0, math.pi / 2, 0)

local PIXEL = {
	panel = Color3.fromRGB(20, 22, 38),
	panelHi = Color3.fromRGB(34, 38, 62),
	edge = Color3.fromRGB(8, 8, 16),
	line = Color3.fromRGB(120, 130, 190),
	cream = Color3.fromRGB(246, 236, 206),
	gold = Color3.fromRGB(255, 206, 70),
	green = Color3.fromRGB(150, 236, 120),
}

-- ===== pixel widgets =====
local function pixelFrame(parent, props, class)
	local f = New(class or "Frame", {
		BackgroundColor3 = PIXEL.panel,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Parent = parent,
	})
	New("UIStroke", { Name = "SlotRim", Color = PIXEL.edge, Thickness = 3, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
	-- hard pixel drop shadow
	New("Frame", { Name = "PxShadow", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(6, 6), ZIndex = 0, Parent = f })
	for k, v in pairs(props or {}) do
		f[k] = v
	end
	return f
end

local function label(parent, text, size, color, props)
	local t = New("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		FontFace = F.Display,
		TextSize = size,
		TextColor3 = color or T.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, size + 6),
		Parent = parent,
	})
	t:SetAttribute("PxDone", true) -- sizes here are already for the pixel font
	for k, v in pairs(props or {}) do
		t[k] = v
	end
	return t
end

-- wavy rule like the reference's dividers: a row of small pixel blocks
local function rule(parent, width, color, order)
	local r = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(width, 6), LayoutOrder = order or 0, Parent = parent })
	for i = 0, math.floor(width / 8) - 1 do
		New("Frame", { BackgroundColor3 = color or PIXEL.line, BorderSizePixel = 0, Size = UDim2.fromOffset(6, 3), Position = UDim2.fromOffset(i * 8, (i % 2) * 3), Parent = r })
	end
	return r
end

local function pixelButton(parent, text, color, size, onClick, props)
	color = color or PIXEL.cream
	local holder = New("Frame", { BackgroundTransparency = 1, Size = size, Parent = parent })
	New("Frame", { Name = "Shadow", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(4, 5), Parent = holder })
	local light = (color.R + color.G + color.B) / 3 > 0.6
	local btn = New("TextButton", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Text = text,
		FontFace = F.Display,
		TextSize = 16,
		TextColor3 = light and Color3.fromRGB(30, 26, 40) or Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Parent = holder,
	})
	btn:SetAttribute("PxDone", true)
	New("UIStroke", { Color = PIXEL.edge, Thickness = 3, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = btn })
	-- bevel: light top strip + dark bottom strip
	New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.65, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), Parent = btn })
	New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.7, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), Position = UDim2.new(0, 0, 1, -3), Parent = btn })
	UI.Tactile(btn)
	if onClick then
		btn.Activated:Connect(onClick)
	end
	for k, v in pairs(props or {}) do
		holder[k] = v
	end
	return btn, holder
end

-- the menu's text, one size step up from the build sizes (owner: the text looked small in the big frames)
local MENU_TEXT = 1.35
local function growText(root)
	for _, d in ipairs(root:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and not d:GetAttribute("MenuGrown") then
			d:SetAttribute("MenuGrown", true)
			if not d.TextScaled then
				-- grown, but fitted to its box so nothing spills over its neighbours
				local size = math.floor(d.TextSize * MENU_TEXT + 0.5)
				d.TextSize = size
				if d.AutomaticSize == Enum.AutomaticSize.None then
					local c = Instance.new("UITextSizeConstraint")
					c.MaxTextSize = size
					c.MinTextSize = 7
					c.Parent = d
					d.TextScaled = true
				end
			end
		end
	end
end

-- ===== scene =====
local function block(parent, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = STAGE_CF * cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function buildStage()
	local m = Instance.new("Model")
	m.Name = "MenuStage"
	local wood = { Color3.fromRGB(150, 98, 60), Color3.fromRGB(134, 86, 52), Color3.fromRGB(164, 110, 68) }
	-- deck: planks running across (local X), the character stands at the origin
	for i = -6, 8 do
		block(m, Vector3.new(16, 0.5, 1.6), CFrame.new(0, -0.25, i * 1.62), wood[(i % 3) + 1], Enum.Material.WoodPlanks)
	end
	-- posts down into the sea + a back rail
	for _, x in ipairs({ -7.6, 7.6 }) do
		for _, z in ipairs({ -9.5, 0, 13 }) do
			block(m, Vector3.new(1, 9, 1), CFrame.new(x, -3.8, z), Color3.fromRGB(96, 62, 40), Enum.Material.Wood)
		end
		block(m, Vector3.new(0.8, 3.2, 0.8), CFrame.new(x, 1.6, 13), Color3.fromRGB(110, 70, 44), Enum.Material.Wood)
	end
	block(m, Vector3.new(16, 0.5, 0.5), CFrame.new(0, 2.6, 13), Color3.fromRGB(120, 78, 48), Enum.Material.Wood)
	block(m, Vector3.new(16, 0.4, 0.4), CFrame.new(0, 1.4, 13), Color3.fromRGB(120, 78, 48), Enum.Material.Wood)
	-- crates + barrels on the left, rope coil + lantern on the right
	local crate = Color3.fromRGB(176, 128, 74)
	block(m, Vector3.new(2.4, 2.4, 2.4), CFrame.new(-5.2, 1.2, 9) * CFrame.Angles(0, 0.2, 0), crate, Enum.Material.WoodPlanks)
	block(m, Vector3.new(2.4, 2.4, 2.4), CFrame.new(-5.6, 1.2, 6.2) * CFrame.Angles(0, -0.1, 0), crate:Lerp(Color3.new(0, 0, 0), 0.1), Enum.Material.WoodPlanks)
	block(m, Vector3.new(2, 2, 2), CFrame.new(-5.3, 3.4, 8.2) * CFrame.Angles(0, 0.5, 0), crate:Lerp(Color3.new(1, 1, 1), 0.08), Enum.Material.WoodPlanks)
	-- v0.25.96 (owner: remodel): bulging voxel barrels (octagon slices, iron hoops, plank lid) + a keg on its side
	local function barrel(cf, k)
		local staves, hoop = Color3.fromRGB(150, 92, 50), Color3.fromRGB(58, 50, 46)
		local ws = { 1.45, 1.75, 1.9, 1.9, 1.75, 1.45 }
		for i, w in ipairs(ws) do
			local y = (i - 0.5) * 0.4 * k
			local c = i % 2 == 0 and staves or staves:Lerp(Color3.new(0, 0, 0), 0.1)
			block(m, Vector3.new(w, 0.4, w * 0.72) * k, cf * CFrame.new(0, y, 0), c, Enum.Material.WoodPlanks)
			block(m, Vector3.new(w * 0.72, 0.4, w) * k, cf * CFrame.new(0, y, 0), c, Enum.Material.WoodPlanks)
		end
		for _, y in ipairs({ 0.3, 1.2, 2.1 }) do
			block(m, Vector3.new(1.96, 0.16, 1.4) * k, cf * CFrame.new(0, y * k, 0), hoop, Enum.Material.Metal)
			block(m, Vector3.new(1.4, 0.16, 1.96) * k, cf * CFrame.new(0, y * k, 0), hoop, Enum.Material.Metal)
		end
		block(m, Vector3.new(1.2, 0.1, 1.2) * k, cf * CFrame.new(0, 2.43 * k, 0), Color3.fromRGB(176, 120, 70), Enum.Material.WoodPlanks)
		block(m, Vector3.new(1.2, 0.12, 0.12) * k, cf * CFrame.new(0, 2.47 * k, 0), Color3.fromRGB(110, 70, 40), Enum.Material.Wood)
	end
	barrel(CFrame.new(-6.3, 0, 2.4) * CFrame.Angles(0, 0.3, 0), 1)
	barrel(CFrame.new(-6.5, 0, 4.6) * CFrame.Angles(0, -0.2, 0), 1)
	barrel(CFrame.new(-4.6, 0.62, 3.2) * CFrame.Angles(0, 0.4, 0) * CFrame.Angles(0, 0, math.pi / 2) * CFrame.new(0, -0.9 * 0.65, 0), 0.65)
	block(m, Vector3.new(2, 0.6, 2), CFrame.new(5.4, 0.3, 7), Color3.fromRGB(196, 170, 120))
	block(m, Vector3.new(1.2, 0.62, 1.2), CFrame.new(5.4, 0.32, 7), Color3.fromRGB(120, 100, 70))
	block(m, Vector3.new(0.6, 6, 0.6), CFrame.new(6.6, 3, 11), Color3.fromRGB(70, 50, 36), Enum.Material.Wood)
	block(m, Vector3.new(1.6, 0.4, 0.4), CFrame.new(6, 5.8, 11), Color3.fromRGB(70, 50, 36), Enum.Material.Wood)
	local lamp = block(m, Vector3.new(0.8, 1, 0.8), CFrame.new(5.4, 5.2, 11), Color3.fromRGB(255, 200, 110), Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 120)
	light.Range = 18
	light.Brightness = 1.6
	light.Parent = lamp
	-- a small sand islet with a voxel palm behind the pier
	block(m, Vector3.new(14, 3, 12), CFrame.new(-14, -1.4, 22), Color3.fromRGB(236, 206, 140), Enum.Material.Sand)
	block(m, Vector3.new(10, 3, 8), CFrame.new(-14, -0.6, 22), Color3.fromRGB(242, 216, 154), Enum.Material.Sand)
	local trunk = Color3.fromRGB(140, 96, 60)
	for i = 0, 7 do
		block(m, Vector3.new(1.1, 1.3, 1.1), CFrame.new(-14 + i * 0.32, 1.5 + i * 1.25, 22 + i * 0.12), i % 2 == 0 and trunk or trunk:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.Wood)
	end
	local leaf = Color3.fromRGB(70, 170, 70)
	local top = Vector3.new(-14 + 7 * 0.32, 1.5 + 8 * 1.25, 22 + 0.9)
	for k = 0, 5 do
		local a = k * math.pi / 3
		for j = 1, 4 do
			local d = j * 1.25
			block(m, Vector3.new(1.4, 0.6, 1.4), CFrame.new(top + Vector3.new(math.cos(a) * d, -j * j * 0.18, math.sin(a) * d)), j % 2 == 0 and leaf or leaf:Lerp(Color3.new(1, 1, 0.6), 0.12), Enum.Material.Grass)
		end
	end
	block(m, Vector3.new(1.6, 1.2, 1.6), CFrame.new(top), Color3.fromRGB(110, 70, 40), Enum.Material.Wood)
	-- v0.25.96 (owner: remodel): a moored voxel rowboat beside the pier: tapered hull with a painted stripe, gunwale
	-- rails, plank floor, two thwarts, crossed oars, a short mast with a furled sail and a red pennant
	local BX, BY, BZ = 12.5, -0.9, 2
	local hull, dark, stripe = Color3.fromRGB(132, 84, 50), Color3.fromRGB(92, 58, 36), Color3.fromRGB(70, 150, 200)
	local widths = { 1.0, 2.2, 3.0, 3.6, 3.9, 4.0, 4.0, 3.8, 3.4, 2.8, 2.0 }
	local n = #widths
	for i, w in ipairs(widths) do
		local z = BZ + (i - (n + 1) / 2) * 1.0
		local rise = (i <= 2 or i >= n) and 0.35 or 0 -- bow and stern sweep up
		block(m, Vector3.new(math.max(0.6, w - 1.6), 0.5, 1.02), CFrame.new(BX, BY - 0.5, z), dark, Enum.Material.WoodPlanks) -- keel
		block(m, Vector3.new(w, 0.6, 1.02), CFrame.new(BX, BY + 0.05 + rise * 0.5, z), hull, Enum.Material.WoodPlanks)
		block(m, Vector3.new(w + 0.06, 0.22, 1.04), CFrame.new(BX, BY + 0.2 + rise * 0.5, z), stripe, Enum.Material.SmoothPlastic)
		for sx = -1, 1, 2 do -- gunwale rails
			block(m, Vector3.new(0.3, 0.3, 1.04), CFrame.new(BX + sx * (w / 2 - 0.15), BY + 0.5 + rise * 0.5, z), hull:Lerp(Color3.new(1, 1, 1), 0.08), Enum.Material.Wood)
		end
		if i > 1 and i < n then
			block(m, Vector3.new(math.max(0.4, w - 0.6), 0.1, 1.02), CFrame.new(BX, BY + 0.38, z), Color3.fromRGB(176, 128, 74), Enum.Material.WoodPlanks) -- floor
		end
	end
	block(m, Vector3.new(0.5, 1.4, 0.5), CFrame.new(BX, BY + 0.9, BZ - n / 2 - 0.1), dark, Enum.Material.Wood) -- stem post
	for _, dz in ipairs({ -1.5, 2 }) do
		block(m, Vector3.new(3.4, 0.25, 0.7), CFrame.new(BX, BY + 0.75, BZ + dz), Color3.fromRGB(176, 128, 74), Enum.Material.WoodPlanks) -- thwarts
	end
	for sx = -1, 1, 2 do -- oars resting across the boat, blades over the water
		block(m, Vector3.new(6.2, 0.2, 0.2), CFrame.new(BX, BY + 1.0, BZ + 0.6 + sx * 0.35) * CFrame.Angles(0, sx * 0.25, sx * 0.06), Color3.fromRGB(196, 150, 96), Enum.Material.Wood)
		block(m, Vector3.new(1.2, 0.12, 0.6), CFrame.new(BX + sx * 3.3, BY + 1.0 - 0.2, BZ + 0.6 + sx * 0.35 - sx * 0.8), Color3.fromRGB(210, 166, 110), Enum.Material.Wood)
	end
	block(m, Vector3.new(0.35, 5.2, 0.35), CFrame.new(BX, BY + 3.2, BZ - 2.2), dark, Enum.Material.Wood) -- mast
	block(m, Vector3.new(0.25, 0.25, 3.0), CFrame.new(BX, BY + 2.0, BZ - 0.9), dark, Enum.Material.Wood) -- boom
	block(m, Vector3.new(0.6, 0.55, 2.8), CFrame.new(BX, BY + 2.35, BZ - 0.9), Color3.fromRGB(244, 238, 222)) -- furled sail
	for _, dz in ipairs({ -1.8, -0.9, 0 }) do
		block(m, Vector3.new(0.66, 0.12, 0.14), CFrame.new(BX, BY + 2.4, BZ + dz), Color3.fromRGB(150, 120, 80), Enum.Material.Fabric) -- ties
	end
	block(m, Vector3.new(0.08, 0.5, 1.0), CFrame.new(BX, BY + 5.6, BZ - 1.65), Color3.fromRGB(214, 54, 54), Enum.Material.Fabric) -- pennant
	block(m, Vector3.new(0.08, 0.3, 0.5), CFrame.new(BX, BY + 5.6, BZ - 0.9), Color3.fromRGB(214, 54, 54), Enum.Material.Fabric)
	m.Parent = workspace
	return m
end

local function lookKey(look, heritage, variant)
	local parts = { heritage or "", tostring(variant or 1) }
	for _, k in ipairs({ "body", "hair", "eyes", "eyeStyle", "mouth", "shirt", "pants", "shoes", "beard", "scar" }) do -- 0.1.82: body was missing (preview never changed)
		table.insert(parts, tostring(look[k]))
	end
	for _, k in ipairs(Looks.ColorKeys) do
		table.insert(parts, tostring(look[k]))
	end
	for _, s in ipairs(look.scars or {}) do -- 0.1.357: scar layers (a slider move must rebuild the preview)
		table.insert(parts, string.format("s%d.%d.%d.%d.%d.%d.%d", s.t, s.x, s.y, s.r, s.w, s.l, s.o))
	end
	return table.concat(parts, ",")
end

local function showPreview(look, heritage, variant)
	local key = lookKey(look, heritage, variant)
	if preview and previewKey == key then
		return
	end
	if preview then
		preview:Destroy()
	end
	previewKey = key
	preview = VoxelChar.Preview(look, heritage, variant)
	preview.Parent = stage or workspace
end

local function selectedLook()
	if editing then
		return editing.look, editing.heritage, editing.variant
	end
	local s = slots[current]
	if s then
		return s.look, s.heritage, s.variant
	end
	return Looks.Default(), nil, 1
end

local function heritageLabel(id, variant)
	local h = Looks.HeritageById[id or "Islander"]
	local v = Looks.Variant(id, variant)
	if not h then
		return "?"
	end
	if v and v.name ~= h.name then
		return string.upper(h.name) .. " (" .. string.upper(v.name) .. ")"
	end
	return string.upper(h.name)
end

-- ===== camera =====
local CAMS = {
	title = { pos = Vector3.new(4.5, 5.2, -17), at = Vector3.new(1.2, 4.2, 0), fov = 50 },
	slots = { pos = Vector3.new(0, 7, -22), at = Vector3.new(0, 5.5, 0), fov = 50 },
	origin = { pos = Vector3.new(0, 3.6, -16.5), at = Vector3.new(0, 3.0, 0), fov = 40 }, -- 0.1.427: full body in the open middle (list left, detail right)
	edit = { pos = Vector3.new(0.4, 4.4, -10.5), at = Vector3.new(0.4, 3.6, 0), fov = 42 },
}
local camPos, camAt

-- 0.1.427 (owner): on the weapon screen the character on the stage holds the picked starting weapon at once
-- (grips as UI.CharacterView / WeaponService draw them; Fists / Kicks = bare hands and legs)
local ItemDB = require(ReplicatedStorage.Shared.Modules.ItemDB)
local HELD_GRIP = {
	Sword = { "RightHand", CFrame.new(0, -0.15, 0) * CFrame.Angles(math.rad(-35), 0, 0) },
	Slingshot = { "LeftHand", CFrame.new(0, -0.15, 0) },
	MedKit = { "RightHand", CFrame.new(0, -0.45, -0.1) },
	Knuckles = false,
	Shoes = false,
	Fists = false,
}
local heldTry = { key = nil, at = 0 }
local function syncHeld()
	if not preview then
		return
	end
	local want = camMode == "origin" and creating and screens.weapon and screens.weapon.Visible and creating.weapon or nil
	local cur = preview:FindFirstChild("MenuHeld")
	if cur and cur:GetAttribute("Key") == want then
		return
	end
	if cur then
		cur:Destroy()
	end
	if not want then
		return
	end
	-- the weapon models load at server start (AssetService): try again every second until one is there
	if heldTry.key == want and os.clock() - heldTry.at < 1 then
		return
	end
	heldTry.key, heldTry.at = want, os.clock()
	local w = Origins.Weapons[want]
	local def = w and ItemDB.Get(w.item)
	local wType = def and def.weaponType
	local grip = wType and HELD_GRIP[wType]
	if grip == false or not wType then
		local none = Instance.new("Model") -- bare hands: nothing to hold
		none.Name = "MenuHeld"
		none:SetAttribute("Key", want)
		none.Parent = preview
		return
	end
	grip = grip or { "RightHand", CFrame.new(0, -0.15, 0) }
	local tpl
	if def.blade then
		local ok, m = pcall(function()
			return require(ReplicatedStorage.Shared.Modules.BladeModel).Build(def.blade, "drawn")
		end)
		tpl = ok and m or nil
	end
	tpl = tpl or (def.model and UI.ModelAsset("Weapons", def.model)) or UI.ModelAsset("Weapons", wType)
	local rest = VoxelChar.Rest and VoxelChar.Rest[grip[1]]
	if not tpl or not rest then
		return
	end
	local m = tpl:Clone()
	m.Name = "MenuHeld"
	m:SetAttribute("Key", want)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	m:PivotTo(preview:GetPivot() * CFrame.new(rest[2]) * grip[2])
	m.Parent = preview
end
-- creator camera: free orbit around the character (drag = turn around it / look up-down, wheel or pinch = zoom)
local orbit = { yaw = 0, pitch = 0.12, dist = 13.5 } -- 0.1.63 (owner): 10.5 framed the character too close
local ORBIT_AT = Vector3.new(0, 3.4, 0)
local function stepCamera(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	cam.CameraType = Enum.CameraType.Scriptable
	local c = CAMS[camMode] or CAMS.title
	local t = os.clock()
	local sway = Vector3.new(math.sin(t * 0.25) * 0.5, math.sin(t * 0.33) * 0.25, 0)
	local wantPos = STAGE_CF:PointToWorldSpace(c.pos + sway)
	local wantAt = STAGE_CF:PointToWorldSpace(c.at)
	if camMode == "edit" then
		local cp = math.cos(orbit.pitch)
		local off = Vector3.new(math.sin(orbit.yaw) * cp, math.sin(orbit.pitch), -math.cos(orbit.yaw) * cp) * orbit.dist
		-- the character sits right of the screen center so the option grid on the left never covers it:
		-- camera and aim slide sideways together (perpendicular to the view, scaled with the zoom)
		local side = Vector3.new(math.cos(orbit.yaw), 0, math.sin(orbit.yaw)) * orbit.dist * 0.16
		wantAt = STAGE_CF:PointToWorldSpace(ORBIT_AT + side)
		wantPos = STAGE_CF:PointToWorldSpace(ORBIT_AT + side + off)
	end
	local k = 1 - math.exp(-dt * (camMode == "edit" and 12 or 4))
	camPos = camPos and camPos:Lerp(wantPos, k) or wantPos
	camAt = camAt and camAt:Lerp(wantAt, k) or wantAt
	cam.CFrame = CFrame.lookAt(camPos, camAt)
	cam.FieldOfView += (c.fov - cam.FieldOfView) * k
	-- v0.25.87 (owner): the logo floats in the scene BEHIND the character (GameConfig.LogoImage, tools/gen_logo.py)
	if stage and GameConfig.LogoImage then
		local board = stage:FindFirstChild("LogoBoard")
		if not board then
			board = Instance.new("Part")
			board.Name = "LogoBoard"
			board.Anchored, board.CanCollide, board.CanQuery, board.Transparency = true, false, false, 1
			board.Size = Vector3.new(15, 15 * 372 / 832, 0.1)
			local sg = Instance.new("SurfaceGui")
			sg.Face, sg.LightInfluence, sg.PixelsPerStud = Enum.NormalId.Front, 0, 56
			local img = Instance.new("ImageLabel")
			img.BackgroundTransparency, img.Size, img.Image = 1, UDim2.fromScale(1, 1), "rbxassetid://" .. GameConfig.LogoImage
			img.ResampleMode = Enum.ResamplerMode.Pixelated
			img.Parent, sg.Parent, board.Parent = sg, board, stage
		end
		board.SurfaceGui.Enabled = camMode == "title" and screens.title ~= nil and screens.title.Visible
		board.CFrame = STAGE_CF * CFrame.new(1.4, 11.9 + math.sin(t * 1.3) * 0.25, 10) * CFrame.Angles(0, 0, math.sin(t * 0.9) * 0.015)
	end
	if preview then
		syncHeld()
		local bob = math.sin(t * 2.2) * 0.04
		preview:PivotTo(STAGE_CF * CFrame.new(0, bob, 0) * CFrame.Angles(0, camMode == "edit" and 0 or yaw, 0))
	end
	if not dragging then
		-- drift back to facing the camera after a turn
		if math.abs(yaw) > 0.001 and os.clock() - (lastDrag or 0) > 2.5 then
			yaw *= math.exp(-dt * 1.5)
		end
	end
end

-- ===== GUI hiding while the menu is open =====
local function hideOtherGuis()
	local pg = player:WaitForChild("PlayerGui")
	local function hide(g)
		if g == gui or not g:IsA("ScreenGui") or hidden[g] ~= nil or g:GetAttribute("MenuKeep") then
			return
		end
		hidden[g] = g.Enabled
		g.Enabled = false
		table.insert(hideConns, g:GetPropertyChangedSignal("Enabled"):Connect(function()
			if Menu.IsOpen and g.Enabled then
				hidden[g] = true
				g.Enabled = false
			end
		end))
	end
	for _, g in ipairs(pg:GetChildren()) do
		hide(g)
	end
	table.insert(hideConns, pg.ChildAdded:Connect(function(g)
		if Menu.IsOpen then
			task.defer(hide, g)
		end
	end))
end

local function restoreGuis()
	for _, c in ipairs(hideConns) do
		c:Disconnect()
	end
	hideConns = {}
	for g, was in pairs(hidden) do
		if g.Parent then
			g.Enabled = was
		end
	end
	hidden = {}
end

-- ===== screens =====
local function show(name)
	for n, f in pairs(screens) do
		f.Visible = n == name
	end
	camMode = (name == "edit" and "edit") or (name == "slots" and "slots") or ((name == "origin" or name == "weapon") and "origin") or "title"
	if name == "title" then
		editing = nil
		creating = nil
	end
	if not slotsLoaded and not editing then
		if preview then
			preview:Destroy()
			preview, previewKey = nil, nil
		end
		return
	end
	local look, her, var = selectedLook()
	showPreview(look, her, var)
end

local refreshTitle, refreshSlots, refreshEdit

local function slotLine(i)
	-- 0.1.236 (owner): before MenuSlots answered, the title said "SLOT 1 - NEW CHARACTER" over a played save
	if not slotsLoaded then
		return slotsFailed and "COULD NOT LOAD - PRESS PLAY TO RETRY" or "LOADING YOUR CHARACTERS..."
	end
	local s = slots[i]
	if not s then
		return "SLOT " .. i .. "  -  NEW CHARACTER"
	end
	local o = Origins.List[s.origin or ""]
	return string.format("SLOT %d  -  LV.%d %s", i, s.level, o and string.upper(o.name) or "NO ORIGIN YET")
end

local function buildTitle()
	local f = New("Frame", { Name = "Title", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	screens.title = f
	-- logo: GameConfig.LogoLines (LARPTALES / VOXEL SEAS) in chunky pixel letters with a hard shadow
	local logo = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(760, 170), Visible = GameConfig.LogoImage == nil, Parent = f })
	for i, word in ipairs(GameConfig.LogoLines or { string.upper(GameConfig.GameName) }) do
		local size = i == 1 and 64 or 52
		local y = i == 1 and 0 or 78
		label(logo, word, size, Color3.fromRGB(10, 14, 40), { TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(6, y + 6), Size = UDim2.new(1, 0, 0, size + 8) })
		local t = label(logo, word, size, i == 1 and PIXEL.cream or PIXEL.gold, { TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, size + 8) })
		New("UIStroke", { Color = PIXEL.edge, Thickness = 4, LineJoinMode = Enum.LineJoinMode.Miter, Parent = t })
	end
	label(logo, string.upper(GameConfig.SagaName), 14, Color3.fromRGB(190, 220, 255), { TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 150), Size = UDim2.new(1, 0, 0, 20) })

	local col = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -60), Size = UDim2.fromOffset(300, 220), Parent = f })
	UI.List(col, Enum.FillDirection.Vertical, 16, Enum.HorizontalAlignment.Center)
	local play = pixelButton(col, "PLAY", PIXEL.cream, UDim2.fromOffset(260, 58), function()
		Menu.Play()
	end, { LayoutOrder = 1 })
	play.TextSize = 24
	local slotText = label(col, "", 11, Color3.fromRGB(210, 220, 240), { TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 16) })
	pixelButton(col, "CHARACTER", PIXEL.panelHi, UDim2.fromOffset(260, 50), function()
		show("slots")
		refreshSlots()
	end, { LayoutOrder = 3 })
	-- corner notes like the reference: version + what's new
	-- v0.25.99: the box grows with its lines (the old fixed 120 px cut the second line off); lines = GameConfig.UpdateNotes
	local notes = pixelFrame(f, { BackgroundTransparency = 0.35, AnchorPoint = Vector2.new(0, 1), Size = UDim2.fromOffset(340, 0), AutomaticSize = Enum.AutomaticSize.Y })
	New("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 12), Parent = notes })
	notes.PxShadow:Destroy() -- (a list layout would place it as an item)
	notes.Position = UDim2.new(0, 24, 1, -24)
	UI.List(notes, Enum.FillDirection.Vertical, 6)
	label(notes, "UPDATE LOG", 12, PIXEL.gold, { LayoutOrder = 1 })
	rule(notes, 160, PIXEL.line, 2)
	label(notes, "VERSION " .. GameConfig.Version, 11, PIXEL.cream, { LayoutOrder = 3 })
	-- 0.1.301 UI polish: the notes scroll inside a fixed-height list (with many notes the box grew past the top of
	-- the screen and the first lines were cut off)
	local list = New("ScrollingFrame", {
		Name = "Lines", BackgroundTransparency = 1, BorderSizePixel = 0, LayoutOrder = 4, Size = UDim2.new(1, 0, 0, 300),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4, ScrollBarImageColor3 = PIXEL.line, Parent = notes,
	})
	UI.List(list, Enum.FillDirection.Vertical, 6)
	New("UIPadding", { PaddingRight = UDim.new(0, 8), Parent = list })
	for i, line in ipairs(GameConfig.UpdateNotes or {}) do
		label(list, "- " .. line, 9, Color3.fromRGB(180, 190, 220), { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	end
	refreshTitle = function()
		slotText.Text = slotLine(current)
	end
end

local function buildSlots()
	local f = New("Frame", { Name = "Slots", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui })
	screens.slots = f
	label(f, "CHARACTERS", 30, PIXEL.cream, { TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 50), Size = UDim2.fromOffset(600, 40) })
	label(f, "Pick a slot to play or to edit its look", 11, Color3.fromRGB(190, 200, 230), { TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 96), Size = UDim2.fromOffset(600, 18) })
	local row = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.fromOffset(Looks.Slots * 250, 380), Parent = f })
	UI.List(row, Enum.FillDirection.Horizontal, 24, Enum.HorizontalAlignment.Center)
	local cards = {}
	for i = 1, Looks.Slots do
		-- 0.1.456 (owner): a card is a button: the picked slot gets the Bag's selection frame (UI.SlotSelect = white
		-- corner brackets + white rim) and the same hover jump (UI.Tactile); a click picks it (stage + title follow)
		local card = pixelFrame(row, { Size = UDim2.fromOffset(220, 370), LayoutOrder = i, Text = "", AutoButtonColor = false }, "TextButton")
		card:SetAttribute("RimColor", PIXEL.edge)
		card:SetAttribute("RimT", 0)
		UI.Tactile(card)
		card.Activated:Connect(function()
			if current ~= i and not slotLocked[i] then
				current = i
				show("slots")
				refreshSlots()
			end
		end)
		local title = label(card, "SLOT " .. i, 14, PIXEL.gold, { Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -28, 0, 20) })
		local vp = New("ViewportFrame", { BackgroundColor3 = Color3.fromRGB(40, 70, 110), BorderSizePixel = 0, Position = UDim2.fromOffset(14, 40), Size = UDim2.new(1, -28, 0, 200), Ambient = Color3.fromRGB(170, 170, 190), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-0.4, -1, -0.6), Parent = card })
		New("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(110, 180, 240), Color3.fromRGB(40, 60, 110)), Rotation = 90, Parent = vp })
		local info = label(card, "", 10, Color3.fromRGB(220, 226, 246), { Position = UDim2.fromOffset(14, 248), Size = UDim2.new(1, -28, 0, 40) })
		local btns = New("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 14, 1, -66), Size = UDim2.new(1, -28, 0, 52), Parent = card })
		UI.List(btns, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
		local playBtn = pixelButton(btns, "PLAY", PIXEL.green, UDim2.fromOffset(90, 44), function()
			if slotLocked[i] then
				return
			end
			current = i
			Menu.Play()
		end, { LayoutOrder = 1 })
		local editBtn = pixelButton(btns, "EDIT", PIXEL.cream, UDim2.fromOffset(90, 44), function()
			if slotLocked[i] then
				return
			end
			Menu.Edit(i)
		end, { LayoutOrder = 2 })
		local SpinsCfg2 = require(ReplicatedStorage.Shared.Config.Spins)
		local unlockBtn, unlockHolder = pixelButton(btns, "UNLOCK  R$ " .. (SpinsCfg2.SlotUnlock and SpinsCfg2.SlotUnlock.robux or 0), PIXEL.gold, UDim2.fromOffset(188, 44), function()
			local res = Net.Request("MenuUnlockSlot")
			if not res.ok then
				UI.Toast(res.msg or "Could not unlock", "info")
			end
		end, { LayoutOrder = 3 })
		unlockHolder.Visible = false
		if SpinsCfg2.SlotUnlock then
			Prices.Apply(SpinsCfg2.SlotUnlock.productId, SpinsCfg2.SlotUnlock.robux, function(r)
				unlockBtn.Text = "UNLOCK  R$ " .. r
			end)
		end
		cards[i] = { title = title, vp = vp, info = info, play = playBtn, edit = editBtn, unlock = unlockHolder, card = card }
	end
	pixelButton(f, "BACK", PIXEL.cream, UDim2.fromOffset(200, 46), function()
		show("title")
		refreshTitle()
	end, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40) })
	refreshSlots = function()
		for i, c in ipairs(cards) do
			UI.SlotSelect(c.card, slotsLoaded and i == current)
			if not (slotsLoaded and i == current) then
				c.card.SlotRim.Thickness = 3 -- (SlotSelect's off state is the thin Bag rim; the card keeps its pixel edge)
			end
			local s = slots[i]
			c.vp:ClearAllChildren()
			local look = s and s.look or Looks.Default()
			local model = VoxelChar.Preview(look, s and s.heritage, s and s.variant)
			model.Parent = c.vp
			model:PivotTo(CFrame.Angles(0, math.rad(-18), 0)) -- facing the card (front = -Z, the camera sits at -Z)
			local cam = Instance.new("Camera")
			cam.FieldOfView = 30
			cam.CFrame = CFrame.lookAt(Vector3.new(0, 4.4, -13.5), Vector3.new(0, 3.3, 0))
			cam.Parent = c.vp
			c.vp.CurrentCamera = cam
			local locked = slotLocked[i] == true
			-- 0.1.240: before MenuSlots answers every card said EMPTY SLOT (and CREATE could open a played slot)
			local waiting = not slotsLoaded
			c.play.Parent.Visible = not locked and not waiting
			c.edit.Parent.Visible = not locked and not waiting
			c.unlock.Visible = locked and not waiting
			if waiting then
				c.info.Text = slotsFailed and "COULD NOT LOAD\nPress PLAY on the title to retry" or "LOADING...\nReading your save"
				for _, p in ipairs(model:GetDescendants()) do
					if p:IsA("BasePart") then
						p.Color = Color3.fromRGB(30, 40, 70)
					elseif p:IsA("Decal") then
						p.Transparency = 1
					end
				end
			elseif locked then
				c.info.Text = "LOCKED SLOT\nUnlock it once for your account"
				for _, p in ipairs(model:GetDescendants()) do
					if p:IsA("BasePart") then
						p.Color = Color3.fromRGB(18, 20, 34)
					elseif p:IsA("Decal") then
						p.Transparency = 1
					end
				end
			elseif s then
				local o = Origins.List[s.origin or ""]
				c.info.Text = string.format("LV.%d  %s\n%s", s.level, o and string.upper(o.name) or "NO ORIGIN YET", heritageLabel(s.heritage, s.variant))
				c.play.Text = "PLAY"
				c.edit.Text = "EDIT"
			else
				c.info.Text = "EMPTY SLOT\nCreate a new pirate"
				c.play.Text = "PLAY"
				c.edit.Text = "CREATE"
				local faces = {}
				for _, p in ipairs(model:GetDescendants()) do
					if p:IsA("BasePart") then
						p.Color = Color3.fromRGB(30, 40, 70)
					elseif p:IsA("Decal") then
						table.insert(faces, p)
					end
				end
				for _, sg in ipairs(faces) do
					sg:Destroy()
				end
			end
			c.title.TextColor3 = (i == current) and PIXEL.green or PIXEL.gold
			c.title.Text = (slotLocked[i] and "🔒 " or "") .. ((i == current) and ("SLOT " .. i .. "  <") or ("SLOT " .. i))
		end
	end
end

-- ===== remake R2: Origin + starting weapon (Config/Origins), picked once after the look =====
-- 0.1.427 (owner): split screen. LEFT = a compact list (icon + name), CENTRE = the open stage with the character
-- full body (holding the picked weapon, see stepCamera / setHeld), RIGHT = one big detail panel of the picked entry
-- (lore faded, pro on a green strip, con on a red strip with a warning mark; weapons: coloured damage badge +
-- "grows with"). Rows: cube frames, the picked one 1.05x with a glowing edge + white corner brackets, BlkHover /
-- BlkClick. The flow (BACK / NEXT / SET SAIL, MenuSaveLook origin + weapon) is unchanged.
local refreshOrigin, refreshWeapon
local pickFits = {} -- fit(s) per pick screen (fitScreens: wider panels + bigger text on phones)
local PRO = { fill = Color3.fromRGB(34, 70, 40), bar = Color3.fromRGB(150, 236, 120), text = Color3.fromRGB(226, 250, 218) }
local CON = { fill = Color3.fromRGB(78, 32, 34), bar = Color3.fromRGB(255, 128, 116), text = Color3.fromRGB(255, 226, 222) }
local LORE = Color3.fromRGB(168, 172, 192)
-- owner: damage type badges in their own colour (an approved exception to "bright colour only on bars / icons")
local BADGE = {
	Blunt = Color3.fromRGB(255, 160, 60),
	Slash = Color3.fromRGB(96, 172, 255),
	Pierce = Color3.fromRGB(80, 214, 170),
	Element = Color3.fromRGB(176, 112, 255),
}

-- readable body text (Builder Sans) that shrinks to its box; size = the cap at PC scale (fit grows it on phones)
local function bodyText(parent, text, size, color, props)
	local t = UI.Label(parent, text, "Body", props)
	t.TextColor3 = color or T.TextBody
	t.TextYAlignment = Enum.TextYAlignment.Top
	t:SetAttribute("MenuGrown", true) -- growText leaves it alone: its cap is set by fitScreens (PickCap)
	t:SetAttribute("PickCap", size)
	t.TextScaled = true
	local c = New("UITextSizeConstraint", { Name = "PickCap", MaxTextSize = size, MinTextSize = 8, Parent = t })
	c:SetAttribute("PickCap", true)
	return t
end

-- pixel-font text with a fixed cap (same rules as bodyText)
local function pixText(parent, text, size, color, props)
	local t = label(parent, text, size, color, props)
	t:SetAttribute("MenuGrown", true)
	t:SetAttribute("PickCap", size)
	t.TextScaled = true
	New("UITextSizeConstraint", { Name = "PickCap", MaxTextSize = size, MinTextSize = 7, Parent = t })
	return t
end

-- rough wrapped height of body text (Builder Sans ~0.5 em per char): the strips and the lore box fit their text
-- (TextScaled still shrinks a line that runs over)
local function textH(text, size, width)
	local perLine = math.max(1, math.floor(width / (size * 0.56)))
	local lines = 0
	for para in string.gmatch(text .. "\n", "([^\n]*)\n") do
		lines += math.max(1, math.ceil(#para / perLine))
	end
	return math.ceil(lines * size * 1.35)
end

-- phone = UIScale < 0.6: wider panels, text caps x1.5 (design px)
local function pickPhone()
	return scaleObj ~= nil and scaleObj.Scale < 0.6
end

-- phones (UIScale < 0.6): text caps x1.5 in design px (the cube frames grow wider to hold it)
local function capAll(root, k)
	for _, d in ipairs(root:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d:GetAttribute("PickCap") then
			for _, c in ipairs(d:GetChildren()) do
				if c:IsA("UITextSizeConstraint") and c.Name ~= "PickCap" then
					c:Destroy() -- PixelUI's own cap (it would undo the phone size)
				end
			end
			local cap = d:FindFirstChild("PickCap")
			if cap then
				cap.MaxTextSize = math.floor(d:GetAttribute("PickCap") * k + 0.5)
			end
			d.TextSize = math.floor(d:GetAttribute("PickCap") * k + 0.5)
			d.TextScaled = true
		end
	end
end

-- one list row: { icon, title, color } -> holder, select(on)
local function pickRow(parent, order, h, spec, onPick)
	local holder = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, h), LayoutOrder = order, Parent = parent })
	local btn = New("TextButton", { Name = "Row", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = holder })
	UI.CubeFrame(btn, { fill = PIXEL.panelHi, alpha = 0.12 })
	local scale = New("UIScale", { Parent = btn })
	-- soft glow ring around the picked row (a second, wider see-through stroke)
	local glow = New("Frame", { Name = "Glow", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 8, 1, 8), Visible = false, Parent = btn })
	New("UICorner", { CornerRadius = UDim.new(0, 6), Parent = glow })
	local glowStroke = New("UIStroke", { Color = spec.color, Thickness = 4, Transparency = 0.45, Parent = glow })
	New("Frame", { Name = "Accent", BackgroundColor3 = spec.color, BorderSizePixel = 0, Position = UDim2.fromOffset(4, 6), Size = UDim2.new(0, 5, 1, -12), Parent = btn })
	local isz = math.floor(h * 0.66)
	UI.Icon(btn, spec.icon, isz, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0) })
	local name = pixText(btn, string.upper(spec.title), 15, PIXEL.cream, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 30 + isz, 0.5, 0), Size = UDim2.new(1, -(40 + isz), 0, math.floor(h * 0.62)) })
	local on, hover = false, false
	local function paint()
		UI.CubeFrame(btn, {
			fill = on and PIXEL.panelHi:Lerp(spec.color, 0.28) or (hover and PIXEL.panelHi:Lerp(Color3.new(1, 1, 1), 0.08) or PIXEL.panelHi),
			alpha = on and 0.02 or 0.12,
			edgeColor = on and spec.color or Color3.new(0, 0, 0),
			edge = on and 3 or 2,
		})
		glow.Visible = on
		name.TextColor3 = on and Color3.new(1, 1, 1) or PIXEL.cream
		UI.Tween(scale, 0.12, { Scale = on and 1.05 or (hover and 1.02 or 1) })
	end
	btn.MouseEnter:Connect(function()
		hover = true
		if not on then
			Audio.Play("BlkHover")
		end
		paint()
	end)
	btn.MouseLeave:Connect(function()
		hover = false
		paint()
	end)
	btn.Activated:Connect(function()
		Audio.Play("BlkClick")
		onPick()
	end)
	local function select(v)
		if v == on then
			return
		end
		on = v
		UI.Brackets(btn, on)
		glowStroke.Color = spec.color
		paint()
	end
	return holder, select
end

local function pickScreen(name, title, sub, listTitle)
	local f = New("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui })
	screens[string.lower(name)] = f
	local plate = New("Frame", { Name = "TitlePlate", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 18), Size = UDim2.fromOffset(720, 78), Parent = f })
	UI.CubeFrame(plate, { fill = PIXEL.panel, alpha = 0.15 })
	pixText(plate, title, 26, PIXEL.cream, { TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -32, 0, 32) })
	pixText(plate, sub, 11, LORE, { TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(16, 50), Size = UDim2.new(1, -32, 0, 16) })
	-- LEFT: the list
	local list = New("Frame", { Name = "List", Position = UDim2.fromOffset(36, 112), Size = UDim2.new(0, 300, 1, -216), Parent = f })
	UI.CubeFrame(list, { fill = PIXEL.panel, alpha = 0.18 })
	pixText(list, listTitle, 11, LORE, { Position = UDim2.fromOffset(18, 12), Size = UDim2.new(1, -36, 0, 16) })
	local rows = New("Frame", { Name = "Rows", BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 38), Size = UDim2.new(1, -32, 1, -50), Parent = list })
	UI.List(rows, Enum.FillDirection.Vertical, 10)
	-- RIGHT: the detail of the picked entry
	local detail = New("Frame", { Name = "Detail", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -36, 0, 112), Size = UDim2.new(0, 430, 1, -216), Parent = f })
	UI.CubeFrame(detail, { fill = PIXEL.panel, alpha = 0.12 })
	local body = New("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = detail })
	local state = { refill = nil } -- refill(): redraw the detail for the new panel width
	table.insert(pickFits, function(s)
		local phone = s < 0.6
		list.Size = UDim2.new(0, phone and 400 or 300, 1, -216)
		detail.Size = UDim2.new(0, phone and 640 or 430, 1, -216)
		plate.Size = UDim2.fromOffset(phone and 980 or 720, 78)
		capAll(f, phone and 1.5 or 1)
		if state.refill then
			state.refill()
		end
	end)
	return f, rows, body, state
end

-- a strip: tinted fill + bright bar on the left + a mark in a square + the text (pro / con of an Origin)
local function strip(parent, y, style, mark, text)
	local phone = pickPhone()
	local h = math.max(56, textH(text, 20 * (phone and 1.5 or 1), (phone and 640 or 430) - 112) + 26)
	local s = New("Frame", { Name = "Strip", Position = UDim2.fromOffset(20, y), Size = UDim2.new(1, -40, 0, h), Parent = parent })
	UI.CubeFrame(s, { fill = style.fill, alpha = 0.05, lineColor = style.bar, lineT = 0.55 })
	New("Frame", { Name = "Bar", BackgroundColor3 = style.bar, BorderSizePixel = 0, Size = UDim2.new(0, 6, 1, 0), Parent = s })
	local box = New("Frame", { Name = "Mark", BackgroundColor3 = style.bar, BorderSizePixel = 0, Position = UDim2.fromOffset(18, 12), Size = UDim2.fromOffset(30, 30), Parent = s })
	UI.CubeFrame(box, { fill = style.bar, alpha = 0, line = 0 })
	pixText(box, mark, 16, Color3.fromRGB(24, 20, 30), { TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, Size = UDim2.fromScale(1, 1) })
	bodyText(s, text, 20, style.text, { Position = UDim2.fromOffset(60, 13), Size = UDim2.new(1, -72, 1, -24) })
	return s, h
end

local function header(parent, icon, name, color, kicker)
	UI.Icon(parent, icon, 76, { Position = UDim2.fromOffset(20, 18) })
	pixText(parent, kicker, 11, LORE, { Position = UDim2.fromOffset(110, 26), Size = UDim2.new(1, -126, 0, 16) })
	pixText(parent, string.upper(name), 24, color, { Position = UDim2.fromOffset(110, 48), Size = UDim2.new(1, -126, 0, 40) })
	rule(parent, 360, PIXEL.line, 0).Position = UDim2.fromOffset(20, 106)
end

local function buildOrigin()
	local f, rows, body, state = pickScreen("Origin", "CHOOSE YOUR ORIGIN", "Where your story starts. You cannot change it later.", "ORIGINS")
	local selects = {}
	for i, id in ipairs(Origins.Order) do
		local o = Origins.List[id]
		local _, sel = pickRow(rows, i, 84, { icon = o.icon, title = o.name, color = o.color }, function()
			Menu.CreatePick("origin", id)
		end)
		selects[id] = sel
	end
	local shown
	local function fill(id)
		if shown == id then
			return
		end
		shown = id
		body:ClearAllChildren()
		local o = id and Origins.List[id]
		if not o then
			pixText(body, "PICK AN ORIGIN", 16, PIXEL.cream, { TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.new(1, -40, 0, 26) })
			bodyText(body, "Choose where your story starts from the list on the left.", 16, LORE, { TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.new(1, -60, 0, 60) })
		else
			header(body, o.icon, o.name, o.color, "ORIGIN")
			local k, w = pickPhone() and 1.5 or 1, pickPhone() and 640 or 430
			local loreH = textH(o.story, 19 * k, w - 40) + 6
			bodyText(body, o.story, 19, LORE, { Position = UDim2.fromOffset(20, 124), Size = UDim2.new(1, -40, 0, loreH) })
			local y = 124 + loreH + 16
			local _, h = strip(body, y, PRO, "+", o.perk)
			strip(body, y + h + 12, CON, "!", o.limit)
		end
		capAll(body, scaleObj and scaleObj.Scale < 0.6 and 1.5 or 1)
	end
	pixelButton(f, "BACK", PIXEL.cream, UDim2.fromOffset(180, 46), function()
		show("title")
		refreshTitle()
	end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 40, 1, -36) })
	local nextBtn = pixelButton(f, "NEXT", PIXEL.green, UDim2.fromOffset(260, 50), function()
		if creating and creating.origin then
			show("weapon")
			refreshWeapon()
		end
	end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -40, 1, -34) })
	refreshOrigin = function()
		local id = creating and creating.origin
		for oid, sel in pairs(selects) do
			sel(id == oid)
		end
		fill(id)
		nextBtn.Text = id and ("NEXT: " .. string.upper(Origins.List[id].name)) or "PICK ONE"
	end
	state.refill = function()
		shown = false
		fill(creating and creating.origin)
	end
end

local function buildWeapon()
	local f, rows, body, state = pickScreen("Weapon", "CHOOSE YOUR STYLE", "The fighting style you start with. Trainers on other islands teach the other styles.", "STYLES") -- 0.1.437 (owner): the pick is a style
	local selects = {}
	for i, id in ipairs(Origins.WeaponOrder) do
		local w = Origins.Weapons[id]
		local _, sel = pickRow(rows, i, 62, { icon = w.icon, title = w.name, color = BADGE[w.dtype] or DamageTypes.Info[w.dtype].color }, function()
			Menu.CreatePick("weapon", id)
		end)
		selects[id] = sel
	end
	local shown
	local function fill(id)
		if shown == id then
			return
		end
		shown = id
		body:ClearAllChildren()
		local w = id and Origins.Weapons[id]
		if not w then
			pixText(body, "PICK A STYLE", 16, PIXEL.cream, { TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.new(1, -40, 0, 26) })
		else
			local dt = DamageTypes.Info[w.dtype]
			local st = Formulas.StatInfo[w.stat]
			local col = BADGE[w.dtype] or dt.color
			header(body, w.icon, w.name, Color3.new(1, 1, 1), "STARTING STYLE")
			-- damage type badge
			local badge = New("Frame", { Name = "Badge", Position = UDim2.fromOffset(20, 124), Size = UDim2.fromOffset(250, 40), Parent = body })
			UI.CubeFrame(badge, { fill = col, alpha = 0, lineColor = Color3.new(1, 1, 1), lineT = 0.5 })
			UI.Icon(badge, dt.icon, 26, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0) })
			pixText(badge, string.upper(dt.name) .. " DAMAGE", 14, Color3.fromRGB(22, 18, 30), { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 44, 0.5, 0), Size = UDim2.new(1, -52, 0, 22) })
			-- grows with: small icon + short text
			UI.Icon(body, "stats", 26, { Position = UDim2.fromOffset(20, 180) })
			pixText(body, "GROWS WITH", 11, LORE, { Position = UDim2.fromOffset(56, 178), Size = UDim2.new(1, -76, 0, 14) })
			pixText(body, string.upper(st and st.name or w.stat), 14, T.Value, { Position = UDim2.fromOffset(56, 194), Size = UDim2.new(1, -76, 0, 20) })
			rule(body, 360, PIXEL.line, 0).Position = UDim2.fromOffset(20, 232)
			local k, pw = pickPhone() and 1.5 or 1, pickPhone() and 640 or 430
			local descH = textH(w.desc, 22 * k, pw - 40) + 6
			bodyText(body, w.desc, 22, PIXEL.cream, { Position = UDim2.fromOffset(20, 250), Size = UDim2.new(1, -40, 0, descH) })
			local more = string.upper(dt.name) .. ": " .. dt.desc .. ".\n" .. (st and (st.name .. ": " .. st.desc .. ".") or "")
			bodyText(body, more, 17, LORE, { Position = UDim2.fromOffset(20, 250 + descH + 18), Size = UDim2.new(1, -40, 0, textH(more, 17 * k, pw - 40) + 6) })
		end
		capAll(body, scaleObj and scaleObj.Scale < 0.6 and 1.5 or 1)
	end
	pixelButton(f, "BACK", PIXEL.cream, UDim2.fromOffset(180, 46), function()
		show("origin")
		refreshOrigin()
	end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 40, 1, -36) })
	local startBtn = pixelButton(f, "SET SAIL", PIXEL.gold, UDim2.fromOffset(240, 52), function()
		Menu.FinishCreate()
	end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -40, 1, -34) })
	refreshWeapon = function()
		local id = creating and creating.weapon
		for wid, sel in pairs(selects) do
			sel(id == wid)
		end
		fill(id)
		startBtn.Text = id and "SET SAIL" or "PICK ONE"
	end
	state.refill = function()
		shown = false
		fill(creating and creating.weapon)
	end
end

-- a row click (and the UI harness): pick an Origin / starting weapon for the character being created
function Menu.CreatePick(kind, id)
	if not creating then
		return
	end
	if kind == "origin" and Origins.List[id] then
		creating.origin = id
		refreshOrigin()
	elseif kind == "weapon" and Origins.Weapons[id] then
		creating.weapon = id
		refreshWeapon()
	end
end

-- ===== creator =====
local GuiService = game:GetService("GuiService")
local okUI, UIImages = pcall(require, ReplicatedStorage.Shared.Config.UIImages)
UIImages = okUI and UIImages or {}

local function buildEdit()
	local f = New("Frame", { Name = "Edit", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui })
	screens.edit = f
	local category = "hair"
	local target = "hair1"
	local scarSel = 1 -- 0.1.357: the scar layer the SCARS tab and its sliders edit

	-- ===== left: category sidebar + options grid (0.1.62, owner ref: a clear creator; every option named in a tile) =====
	-- dark backing plates so the text reads over the 3D scene
	pixelFrame(f, { Position = UDim2.fromOffset(16, 28), Size = UDim2.fromOffset(530, 560), BackgroundTransparency = 0.25, ZIndex = 0 })
	pixelFrame(f, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 28), Size = UDim2.fromOffset(354, 560), BackgroundTransparency = 0.25, ZIndex = 0 })
	label(f, "CHARACTER CREATION", 14, PIXEL.cream, { Position = UDim2.fromOffset(30, 38), Size = UDim2.fromOffset(500, 20) })
	-- 0.1.378 (newbie playtest): the old line ("Drag / hold right mouse to turn, wheel or pinch to zoom") was cut off
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	label(f, touchOnly and "Drag to turn, pinch to zoom" or "Drag to turn, mouse wheel to zoom", 9, Color3.fromRGB(190, 200, 230), { Position = UDim2.fromOffset(30, 62), Size = UDim2.fromOffset(500, 14) })
	local side = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(28, 88), Size = UDim2.fromOffset(150, 490), Parent = f })
	UI.List(side, Enum.FillDirection.Vertical, 6)
	local rows = {}
	for i, cat in ipairs(Looks.Categories) do
		-- 0.1.237: 9 categories (BEARD, SCARS); 0.1.471: 10 (EYE STYLE), 36 px tall so RANDOM still fits the column
		local btn = pixelButton(side, cat.label, PIXEL.panelHi, UDim2.fromOffset(150, 36), function()
			category = cat.key
			target = cat.colors[1] or target
			refreshEdit()
		end, { LayoutOrder = i })
		btn.TextSize = 13
		rows[cat.key] = { btn = btn, cat = cat }
	end
	local randomBtn = pixelButton(side, "RANDOM", PIXEL.panelHi, UDim2.fromOffset(150, 36), function()
		if editing then
			local body = editing.look.body
			editing.look = Looks.Random()
			editing.look.body = body -- a random look keeps the body you picked
			refreshEdit()
		end
	end, { LayoutOrder = 50 })
	randomBtn.TextSize = 11
	-- the options of the selected category, one named tile each (the picked one is gold)
	local gridHead = label(f, "", 16, PIXEL.gold, { Position = UDim2.fromOffset(194, 88), Size = UDim2.fromOffset(340, 22), TextWrapped = false })
	local grid = New("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(194, 118), Size = UDim2.fromOffset(342, 458), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, ScrollBarImageColor3 = PIXEL.line, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = f })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(104, 126), CellPadding = UDim2.fromOffset(7, 7), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	New("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), Parent = grid })
	local tiles, gridCat = {}, nil
	-- 0.1.63 (owner: show the thing, not just its name): every tile is a small 3D view of your character wearing that
	-- option, framed on the part it changes; the name sits under it. Built a couple per frame (gen = cancel stale).
	-- 0.1.64: each tile's camera is fitted to what is left of the model (VoxelChar.FitCamera), so every option is framed
	-- whatever its size; fit = a single part to frame (eyes / mouth: the head cube), the rest of the head still shows
	local TORSO = { UpperTorso = true, LowerTorso = true, LeftUpperArm = true, RightUpperArm = true, LeftLowerArm = true, RightLowerArm = true, LeftHand = true, RightHand = true }
	local LEGS = { LowerTorso = true, LeftUpperLeg = true, RightUpperLeg = true, LeftLowerLeg = true, RightLowerLeg = true, LeftFoot = true, RightFoot = true }
	local TILE_VIEW = {
		hair = { yaw = 0.55, pitch = 0.2, limbs = { Head = true }, margin = 1.08 },
		eyes = { yaw = 0, pitch = 0.05, limbs = { Head = true }, fit = "VoxelHead", margin = 1.02 },
		eyeStyle = { yaw = 0, pitch = 0.05, limbs = { Head = true }, fit = "VoxelHead", margin = 1.02 }, -- 0.1.471 ink eyes
		mouth = { yaw = 0, pitch = 0.05, limbs = { Head = true }, fit = "VoxelHead", margin = 1.02 },
		beard = { yaw = 0.35, pitch = 0.05, limbs = { Head = true }, margin = 1.04 }, -- 0.1.237 (long beards reach below the head)
		scar = { yaw = 0, pitch = 0.05, limbs = { Head = true }, fit = "VoxelHead", margin = 1.02 },
		shirt = { yaw = 0.4, pitch = 0.12, limbs = TORSO },
		pants = { yaw = 0.4, pitch = 0.12, limbs = LEGS },
		shoes = { yaw = 0.6, pitch = 0.45, limbs = { LeftLowerLeg = true, RightLowerLeg = true, LeftFoot = true, RightFoot = true } },
		body = { yaw = 0.35, pitch = 0.08 },
	}
	local fillGen = 0
	local function fillPreviews()
		fillGen += 1
		local gen, cat = fillGen, gridCat
		local view = cat and TILE_VIEW[cat.key]
		if not view or not editing then
			return
		end
		local base, her, var = table.clone(editing.look), editing.heritage, editing.variant
		local fixedCam
		task.spawn(function()
			for n, t in ipairs(tiles) do
				if gen ~= fillGen or not t.Parent then
					return
				end
				local vp = t:FindFirstChild("View")
				if vp then
					vp:ClearAllChildren()
					local look = table.clone(base)
					if cat.key == "scar" then -- 0.1.357: a tile shows its scar alone, at its default place
						look.scars = n > 1 and { Looks.ScarLayer(n) } or {}
					else
						look[cat.key] = n
					end
					if cat.key == "eyes" then -- 0.1.471: the classic eye tiles show the classic eyes
						look.eyeStyle = #Looks.EyeStyles
					end
					local ok, model = pcall(VoxelChar.Preview, look, her, var, nil, { lite = cat.key ~= "hair" })
					if ok and model then
						if view.limbs then
							local drop = {}
							for _, d in ipairs(model:GetDescendants()) do
								if d:IsA("BasePart") and d.Name ~= "Root" and not view.limbs[d:GetAttribute("Limb") or ""] then
									table.insert(drop, d)
								end
							end
							for _, d in ipairs(drop) do
								d:Destroy()
							end
						end
						model.Parent = vp
						local cam = Instance.new("Camera")
						cam.FieldOfView = 38
						-- 0.1.82: body tiles share one camera (fitted to the widest type) so their widths compare
						local pos, at
						if cat.key == "body" then
							if not fixedCam then
								local wide = table.clone(base)
								wide.body = 9
								local wm = VoxelChar.Preview(wide, her, var, nil, { lite = true })
								fixedCam = { VoxelChar.FitCamera(wm, view.yaw, view.pitch, 38, nil, 1.05) }
								wm:Destroy()
							end
							pos, at = fixedCam[1], fixedCam[2]
						else
							pos, at = VoxelChar.FitCamera(model, view.yaw, view.pitch, 38, view.fit, view.margin)
						end
						cam.CFrame = CFrame.lookAt(pos, at)
						cam.Parent = vp
						vp.CurrentCamera = cam
					end
				end
				if n % 2 == 0 then
					task.wait()
				end
			end
		end)
	end
	local function pickOption(cat, n)
		if cat.key == "scar" then
			-- 0.1.357: the tile sets the selected layer's type (at that type's place, keeping its size and
			-- opacity); None removes the layer
			local scars = editing.look.scars or {}
			editing.look.scars = scars
			local cur = scars[scarSel]
			if n == 1 then
				if cur then
					table.remove(scars, scarSel)
				end
			else
				local layer = Looks.ScarLayer(n)
				if cur then
					layer.w, layer.l, layer.o = cur.w, cur.l, cur.o
				end
				scars[math.min(scarSel, #scars + 1)] = layer
			end
			scarSel = math.clamp(scarSel, 1, math.max(1, math.min(Looks.ScarLayers, #scars + (n == 1 and 0 or 1))))
		else
			editing.look[cat.key] = n
			if cat.key == "eyes" then -- 0.1.471: picking a classic eye switches the Eye Style to Classic
				editing.look.eyeStyle = #Looks.EyeStyles
			end
		end
		refreshEdit()
	end
	local function buildGrid(cat)
		gridCat = cat
		for _, t in ipairs(tiles) do
			t:Destroy()
		end
		tiles = {}
		for n, name in ipairs(cat.list or {}) do
			local t = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = PIXEL.panelHi, BorderSizePixel = 0, LayoutOrder = n, Parent = grid })
			New("UIStroke", { Color = PIXEL.edge, Thickness = 2, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = t })
			New("ViewportFrame", { Name = "View", BackgroundColor3 = Color3.fromRGB(14, 16, 28), BorderSizePixel = 0, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -30),
				Ambient = Color3.fromRGB(170, 170, 180), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-0.4, -1, 0.6), Parent = t })
			-- 0.1.245: "Eye Slash (L)" wrapped and the clipped second line hid the side: one line "EYE SLASH L"
			local side = name:match(" %((%a)%)$")
			local capText = side and (name:gsub(" %(%a%)$", "") .. " " .. side) or name
			local cap = New("TextLabel", { Name = "Cap", BackgroundTransparency = 1, Text = string.upper(capText), FontFace = F.Display, TextSize = 10, TextScaled = true, TextWrapped = not side, TextColor3 = PIXEL.cream,
				AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 3, 1, -2), Size = UDim2.new(1, -6, 0, 24), Parent = t })
			cap:SetAttribute("MenuGrown", true)
			cap:SetAttribute("PxDone", true)
			New("UITextSizeConstraint", { MaxTextSize = 11, MinTextSize = 6, Parent = cap })
			UI.Tactile(t, true)
			t.Activated:Connect(function()
				if editing then
					Audio.Play("BlkTick", { volume = 0.5 })
					pickOption(cat, n)
				end
			end)
			tiles[n] = t
		end
		fillPreviews()
	end
	-- the previews wear your current colors / race: rebuilt (0.4 s after the last change) when anything but the
	-- picked option itself changes
	local tileKey, tileToken = nil, 0
	local function previewsFollow(look)
		if not gridCat then
			return
		end
		local parts = { gridCat.key, tostring(editing.heritage), tostring(editing.variant) }
		for _, k in ipairs(Looks.ColorKeys) do
			table.insert(parts, tostring(look[k]))
		end
		for k in pairs(Looks.Limits) do
			if k ~= gridCat.key then
				table.insert(parts, k .. tostring(look[k]))
			end
		end
		if gridCat.key ~= "scar" then
			for _, s in ipairs(look.scars or {}) do
				table.insert(parts, string.format("s%d.%d.%d.%d.%d.%d.%d", s.t, s.x, s.y, s.r, s.w, s.l, s.o))
			end
		end
		local key = table.concat(parts, ",")
		if tileKey == nil or tileKey == key then
			tileKey = key
			return
		end
		tileKey = key
		tileToken += 1
		local token = tileToken
		task.delay(0.4, function()
			if token == tileToken then
				fillPreviews()
			end
		end)
	end

	-- ===== bottom-left: race roll =====
	local racePlate = pixelFrame(f, { Position = UDim2.fromOffset(16, 600), Size = UDim2.fromOffset(530, 200), BackgroundTransparency = 0.25 })
	label(racePlate, "RACE", 14, PIXEL.cream, { Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(200, 20) })
	local herName = label(racePlate, "", 12, PIXEL.gold, { Position = UDim2.fromOffset(14, 34), Size = UDim2.fromOffset(268, 20), TextWrapped = false })
	local herPerk = label(racePlate, "", 9, Color3.fromRGB(200, 210, 236), { Position = UDim2.fromOffset(14, 58), Size = UDim2.fromOffset(268, 62), TextYAlignment = Enum.TextYAlignment.Top })
	local chances = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 124), Size = UDim2.fromOffset(500, 66), Parent = racePlate })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(160, 18), CellPadding = UDim2.fromOffset(6, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = chances })
	local odds = {}
	for i, h in ipairs(Looks.Heritages) do
		local o = pixelFrame(chances, { LayoutOrder = i, BackgroundColor3 = PIXEL.panelHi })
		o:FindFirstChild("PxShadow"):Destroy()
		label(o, string.format("%s  %s%%", string.upper(h.name), tostring(h.chance)), 9, h.color, { Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -12, 1, 0), TextYAlignment = Enum.TextYAlignment.Center, TextWrapped = false })
		odds[h.id] = o
	end
	local spinBtn = pixelButton(racePlate, "ROLL RACE", PIXEL.gold, UDim2.fromOffset(170, 52), function()
		Menu.Spin()
	end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -60, 0, 14) })
	spinBtn.TextSize = 14
	local plus = pixelButton(racePlate, "+", PIXEL.green, UDim2.fromOffset(40, 52), function()
		Menu.BuySpins()
	end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 14) })
	plus.TextSize = 20
	local spinsText = label(racePlate, "", 11, PIXEL.cream, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 78), Size = UDim2.fromOffset(218, 18), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })

	-- ===== right: color picker (targets, wheel, brightness, presets) =====
	local right = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -28, 0, 40), Size = UDim2.fromOffset(330, 760), Parent = f })
	UI.List(right, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Right)
	local colorTitle = label(right, "COLOR", 18, PIXEL.cream, { LayoutOrder = 1, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, 0, 0, 24) })
	local targets = New("Frame", { BackgroundTransparency = 1, LayoutOrder = 2, Size = UDim2.fromOffset(330, 34), Parent = right })
	UI.List(targets, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right)
	local targetBtns = {}
	for i, label_ in ipairs({ "COLOR 1", "COLOR 2" }) do
		local b = pixelButton(targets, label_, PIXEL.panelHi, UDim2.fromOffset(120, 32), function()
			local cat
			for _, c in ipairs(Looks.Categories) do
				if c.key == category then
					cat = c
				end
			end
			if cat and cat.colors[i] then
				target = cat.colors[i]
				refreshEdit()
			end
		end, { LayoutOrder = i })
		b.TextSize = 10
		targetBtns[i] = b
	end
	local panel = pixelFrame(right, { LayoutOrder = 3, Size = UDim2.fromOffset(330, 470), BackgroundColor3 = Color3.fromRGB(10, 10, 16) })
	local wheel = New("ImageButton", { Image = UIImages.colorwheel or "", BackgroundTransparency = 1, AutoButtonColor = false, Position = UDim2.fromOffset(35, 18), Size = UDim2.fromOffset(260, 260), Parent = panel })
	local wheelDim = New("ImageLabel", { Image = UIImages.colorwheel or "", BackgroundTransparency = 1, ImageColor3 = Color3.new(0, 0, 0), ImageTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = wheel })
	local marker = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Parent = wheel })
	New("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3, Parent = marker })
	local slider = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromOffset(25, 298), Size = UDim2.fromOffset(280, 14), Parent = panel })
	local sliderGrad = New("UIGradient", { Parent = slider })
	local knob = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromOffset(16, 22), Position = UDim2.fromScale(1, 0.5), Parent = slider })
	New("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2, Parent = knob })
	local hexText = label(panel, "", 10, PIXEL.cream, { Position = UDim2.fromOffset(25, 320), Size = UDim2.fromOffset(280, 16), TextXAlignment = Enum.TextXAlignment.Center })
	local lockNote = label(panel, "", 9, Color3.fromRGB(255, 160, 90), { Position = UDim2.fromOffset(14, 120), Size = UDim2.fromOffset(302, 40), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5, Visible = false })
	local presets = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 346), Size = UDim2.fromOffset(300, 116), Parent = panel })
	New("UIGridLayout", { CellSize = UDim2.fromOffset(42, 26), CellPadding = UDim2.fromOffset(6, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = presets })

	-- 0.1.357 (owner: sliders per scar layer): in the SCARS tab the color panel gives way to the layer panel: layer
	-- buttons, then POS X / POS Y / ANGLE / WIDTH / LENGTH / OPACITY sliders (Looks.ScarSliders), RESET / REMOVE
	local scarPanel = pixelFrame(right, { LayoutOrder = 4, Size = UDim2.fromOffset(330, 470), BackgroundColor3 = Color3.fromRGB(10, 10, 16), Visible = false })
	local layerRow = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(302, 36), Parent = scarPanel })
	UI.List(layerRow, Enum.FillDirection.Horizontal, 8)
	local layerBtns = {}
	for k = 1, Looks.ScarLayers do
		local b = pixelButton(layerRow, "SCAR " .. k, PIXEL.panelHi, UDim2.fromOffset(95, 34), function()
			local n = editing and #(editing.look.scars or {}) or 0
			if k <= n + 1 then
				scarSel = k
				refreshEdit()
			end
		end, { LayoutOrder = k })
		b.TextSize = 10
		layerBtns[k] = b
	end
	local scarHint = label(scarPanel, "", 10, PIXEL.gold, { Position = UDim2.fromOffset(14, 60), Size = UDim2.fromOffset(302, 26), TextWrapped = true })
	local scarRows = {}
	local dragScar
	local function layerNow()
		return editing and editing.look.scars and editing.look.scars[scarSel]
	end
	local function setScar(sl, input)
		local s, row = layerNow(), scarRows[sl.key]
		if not s or not row then
			return
		end
		local inset = GuiService:GetGuiInset()
		local x = (input.Position.X + inset.X - row.bar.AbsolutePosition.X) / math.max(1, row.bar.AbsoluteSize.X)
		local v = math.floor(sl.min + math.clamp(x, 0, 1) * (sl.max - sl.min) + 0.5)
		if v ~= s[sl.key] then
			s[sl.key] = v
			refreshEdit()
		end
	end
	for i, sl in ipairs(Looks.ScarSliders) do
		local y = 92 + (i - 1) * 52
		local name = label(scarPanel, sl.label, 10, PIXEL.cream, { Position = UDim2.fromOffset(18, y), Size = UDim2.fromOffset(150, 16), TextWrapped = false })
		local value = label(scarPanel, "", 10, Color3.fromRGB(120, 220, 255), { Position = UDim2.fromOffset(162, y), Size = UDim2.fromOffset(150, 16), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
		local bar = New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = PIXEL.panelHi, BorderSizePixel = 0, Position = UDim2.fromOffset(24, y + 24), Size = UDim2.fromOffset(282, 12), Parent = scarPanel })
		New("UIStroke", { Color = PIXEL.edge, Thickness = 2, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = bar })
		local fill = New("Frame", { BackgroundColor3 = PIXEL.line, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bar })
		local knob = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromOffset(12, 22), Position = UDim2.fromScale(0, 0.5), Parent = bar })
		New("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2, Parent = knob })
		bar.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragScar = sl
				setScar(sl, input)
			end
		end)
		scarRows[sl.key] = { name = name, value = value, bar = bar, fill = fill, knob = knob, sl = sl }
	end
	UserInputService.InputChanged:Connect(function(input)
		if dragScar and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setScar(dragScar, input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragScar = nil
		end
	end)
	local resetBtn, resetHolder = pixelButton(scarPanel, "RESET", PIXEL.panelHi, UDim2.fromOffset(140, 36), function()
		local s = layerNow()
		if s then
			editing.look.scars[scarSel] = Looks.ScarLayer(s.t)
			Audio.Play("BlkTick", { volume = 0.5 })
			refreshEdit()
		end
	end, { Position = UDim2.fromOffset(16, 414) })
	resetBtn.TextSize = 11
	local removeBtn, removeHolder = pixelButton(scarPanel, "REMOVE", PIXEL.panelHi, UDim2.fromOffset(140, 36), function()
		if layerNow() then
			table.remove(editing.look.scars, scarSel)
			scarSel = math.max(1, math.min(scarSel, #editing.look.scars))
			Audio.Play("BlkTick", { volume = 0.5 })
			refreshEdit()
		end
	end, { Position = UDim2.fromOffset(172, 414) })
	removeBtn.TextSize = 11
	removeBtn.TextColor3 = Color3.fromRGB(255, 120, 110)
	local function refreshScars(look)
		local scars = look.scars or {}
		scarSel = math.clamp(scarSel, 1, math.min(Looks.ScarLayers, #scars + 1))
		for k, b in ipairs(layerBtns) do
			local on, open = k == scarSel, k <= #scars + 1
			b.Text = (not scars[k] and k == #scars + 1) and "+ ADD" or ("SCAR " .. k)
			b.BackgroundColor3 = on and PIXEL.cream or PIXEL.panelHi
			b.TextColor3 = on and Color3.fromRGB(30, 26, 40) or (open and Color3.new(1, 1, 1) or Color3.fromRGB(110, 116, 150))
		end
		local s = scars[scarSel]
		scarHint.Text = s and ("SCAR " .. scarSel .. ": " .. string.upper(Looks.Scars[s.t] or "")) or "PICK A SCAR ON THE LEFT"
		for _, row in pairs(scarRows) do
			local sl = row.sl
			row.bar.Visible = s ~= nil
			row.name.TextTransparency = s and 0 or 0.6
			row.value.Text = s and (tostring(s[sl.key]) .. (sl.unit == "%" and "%" or (sl.unit == "deg" and " DEG" or ""))) or ""
			if s then
				local a = (s[sl.key] - sl.min) / (sl.max - sl.min)
				row.fill.Size = UDim2.fromScale(a, 1)
				row.knob.Position = UDim2.fromScale(a, 0.5)
			end
		end
		resetHolder.Visible = s ~= nil
		removeHolder.Visible = s ~= nil
	end

	local hsv = { 0, 0, 1 }
	local function locked()
		local h = editing and Looks.HeritageById[editing.heritage or ""]
		return h and h.lock and h.lock[target] ~= nil
	end
	local function raceSkins() -- 0.1.61: Tidekin / Beastkin / Oni skin = their own swatches only (no wheel)
		local h = editing and Looks.HeritageById[editing.heritage or ""]
		return target == "skin" and h and h.skins or nil
	end
	local function applyColor()
		if not editing or locked() or raceSkins() then
			return
		end
		editing.look[target] = Looks.Hex(Color3.fromHSV(hsv[1], hsv[2], hsv[3]))
		Audio.Play("BlkTick", { volume = 0.5, pitch = 0.7 + hsv[3] * 0.6 })
		refreshEdit()
	end
	local function setPresetList(list)
		for _, c in ipairs(presets:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		for i, hex in ipairs(list) do
			local col = Looks.FromHex(hex)
			local sw = New("TextButton", { Text = "", BackgroundColor3 = col, BorderSizePixel = 0, AutoButtonColor = false, LayoutOrder = i, Parent = presets })
			New("UIStroke", { Color = PIXEL.edge, Thickness = 2, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = sw })
			UI.Tactile(sw, true)
			sw.Activated:Connect(function()
				if editing and not locked() then
					Audio.Play("BlkDrop", { volume = 0.6 })
					editing.look[target] = hex
					hsv = { col:ToHSV() }
					refreshEdit()
				end
			end)
		end
	end
	local presetKind
	local function screenPoint(input)
		local inset = GuiService:GetGuiInset()
		return Vector2.new(input.Position.X, input.Position.Y) + inset
	end
	local dragWheel, dragSlider = false, false
	local function pickWheel(input)
		local c = wheel.AbsolutePosition + wheel.AbsoluteSize / 2
		local d = (screenPoint(input) - c) / (wheel.AbsoluteSize.X / 2)
		local r = math.min(1, d.Magnitude)
		hsv[1] = (math.atan2(-d.Y, d.X) / (2 * math.pi)) % 1
		hsv[2] = r
		if hsv[3] < 0.08 then
			hsv[3] = 1
		end
		applyColor()
	end
	local function pickSlider(input)
		local x = (screenPoint(input).X - slider.AbsolutePosition.X) / math.max(1, slider.AbsoluteSize.X)
		hsv[3] = math.clamp(x, 0, 1)
		applyColor()
	end
	wheel.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragWheel = true
			pickWheel(input)
		end
	end)
	slider.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragSlider = true
			pickSlider(input)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if dragWheel then
			pickWheel(input)
		elseif dragSlider then
			pickSlider(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragWheel, dragSlider = false, false
		end
	end)

	-- bottom-right: back / begin
	local bottom = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -24), Size = UDim2.fromOffset(354, 60), Parent = f })
	UI.List(bottom, Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Right)
	pixelButton(bottom, "BACK", PIXEL.panelHi, UDim2.fromOffset(120, 52), function()
		show("slots")
		refreshSlots()
	end, { LayoutOrder = 1 })
	local doneBtn = pixelButton(bottom, "BEGIN", PIXEL.cream, UDim2.fromOffset(210, 56), function()
		Menu.Done()
	end, { LayoutOrder = 2 })
	doneBtn.TextSize = 20

	local lastTarget
	refreshEdit = function()
		if not editing then
			return
		end
		local look = editing.look
		local catDef
		for key, r in pairs(rows) do
			local on = key == category
			r.btn.BackgroundColor3 = on and PIXEL.gold or PIXEL.panelHi
			r.btn.TextColor3 = on and Color3.fromRGB(30, 26, 40) or Color3.new(1, 1, 1)
			if on then
				catDef = r.cat
			end
		end
		if catDef and catDef ~= gridCat then
			tileKey = nil
			buildGrid(catDef)
			grid.CanvasPosition = Vector2.zero
		end
		previewsFollow(look)
		local isScar = catDef ~= nil and catDef.key == "scar"
		if isScar then
			refreshScars(look)
		end
		scarPanel.Visible = isScar
		local layer = isScar and look.scars and look.scars[scarSel]
		local pickedN = isScar and (layer and layer.t or 1) or (catDef and look[catDef.key] or 0)
		gridHead.Text = catDef and catDef.list and string.format("%s  %d/%d", catDef.label, pickedN, #catDef.list) or ""
		for n, t in ipairs(tiles) do
			local on = n == pickedN
			t.BackgroundColor3 = on and PIXEL.gold or PIXEL.panelHi
			t.Cap.TextColor3 = on and Color3.fromRGB(30, 26, 40) or PIXEL.cream
		end
		for id, o in pairs(odds) do
			o.BackgroundColor3 = id == editing.heritage and Color3.fromRGB(70, 60, 120) or PIXEL.panelHi
		end
		-- heritage box
		local h = Looks.HeritageById[editing.heritage or "Islander"]
		editing.look.skin = Looks.SkinFor(editing.heritage, editing.look.skin) -- a new roll snaps the skin onto its palette
		herName.Text = "YOU'RE " .. heritageLabel(editing.heritage, editing.variant) .. "!"
		herName.TextColor3 = h and h.color or PIXEL.gold
		herPerk.Text = h and ((h.stats and (Formulas.StatLine(h.stats) .. ". ") or "") .. h.perk .. ". " .. h.desc) or ""
		local total = (editing.spins or 0) + bankSpins
		spinsText.Text = string.format("%d ROLLS LEFT", total)
		spinBtn.Text = total > 0 and "ROLL RACE" or "NO ROLLS"
		-- color targets for this category
		local colors = catDef and catDef.colors or {}
		colorTitle.Text = isScar and "SCAR LAYERS" or ((catDef and catDef.label or "") .. " COLOR")
		for i, b in ipairs(targetBtns) do
			local key = colors[i]
			b.Parent.Visible = key ~= nil
			if key then
				b.Text = key == "skin" and "SKIN" or ("COLOR " .. i)
				local on = key == target
				b.BackgroundColor3 = on and PIXEL.cream or PIXEL.panelHi
				b.TextColor3 = on and Color3.fromRGB(30, 26, 40) or Color3.new(1, 1, 1)
			end
		end
		local hasColor = #colors > 0
		panel.Visible = hasColor
		if hasColor and not table.find(colors, target) then
			target = colors[1]
		end
		if hasColor then
			local col = Looks.Color(look, target)
			if target ~= lastTarget then
				hsv = { col:ToHSV() }
				lastTarget = target
			end
			local a = hsv[1] * 2 * math.pi
			marker.Position = UDim2.fromScale(0.5 + math.cos(a) * hsv[2] * 0.5, 0.5 - math.sin(a) * hsv[2] * 0.5)
			marker.BackgroundColor3 = col
			marker.BackgroundTransparency = 0
			wheelDim.ImageTransparency = hsv[3]
			sliderGrad.Color = ColorSequence.new(Color3.new(0, 0, 0), Color3.fromHSV(hsv[1], hsv[2], 1))
			knob.Position = UDim2.fromScale(hsv[3], 0.5)
			hexText.Text = "#" .. Looks.Hex(col)
			local race = raceSkins()
			local kind = race and ("skin:" .. editing.heritage) or (target == "skin" and "skin" or "colors")
			if kind ~= presetKind then
				presetKind = kind
				setPresetList(race or (target == "skin" and Looks.SkinPresets or Looks.Presets))
			end
			local isLocked = locked() == true
			lockNote.Visible = isLocked or race ~= nil
			lockNote.Text = isLocked and (string.upper(h.name) .. " LOOK IS LOCKED") or (race and (string.upper(h.name) .. " SKIN: PICK A SWATCH BELOW") or "")
			wheel.ImageTransparency = (isLocked or race) and 0.8 or 0
		end
		showPreview(editing.look, editing.heritage, editing.variant)
	end
	-- (tests / tools: switch the creator to a category and pick an option there as a tile click does)
	Menu.EditPick = function(key, n)
		for _, c in ipairs(Looks.Categories) do
			if c.key == key then
				category = key
				refreshEdit()
				if n and editing then
					pickOption(c, n)
				end
			end
		end
	end
end

-- ===== actions =====
function Menu.Edit(i)
	current = i
	local s = slots[i]
	editing = {
		slot = i,
		look = s and Looks.Sanitize(s.look) or Looks.Random(), -- (a fresh copy: the scar layers are tables too)
		heritage = s and s.heritage or "Islander",
		variant = s and s.variant or 1,
		spins = s and s.spins or Looks.Spins,
	}
	yaw = 0
	orbit.yaw, orbit.pitch, orbit.dist = 0, 0.12, 13.5
	show("edit")
	refreshEdit()
end

local spinning = false
-- a pixel YES / NO box over the menu (the HUD's windows sit under the menu screen)
local askFrame
function Menu.Ask(title, text, onYes)
	if askFrame then
		askFrame:Destroy()
	end
	askFrame = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Size = UDim2.fromScale(4, 4), Position = UDim2.fromScale(-1, -1), ZIndex = 50, Parent = gui })
	local box = pixelFrame(askFrame, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(460, 230), ZIndex = 51 })
	box.Position = UDim2.new(0.375, 0, 0.375, 0)
	local col = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 1, -22), ZIndex = 52, Parent = box })
	UI.List(col, Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Center)
	label(col, title, 18, PIXEL.gold, { LayoutOrder = 1, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -30, 0, 26) })
	label(col, text, 11, PIXEL.cream, { LayoutOrder = 2, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -30, 0, 34), TextWrapped = true })
	local row = New("Frame", { BackgroundTransparency = 1, LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 56), Parent = col })
	UI.List(row, Enum.FillDirection.Horizontal, 18, Enum.HorizontalAlignment.Center)
	pixelButton(row, "YES", PIXEL.green, UDim2.fromOffset(150, 48), function()
		askFrame:Destroy()
		askFrame = nil
		onYes()
	end, { LayoutOrder = 1 })
	pixelButton(row, "NO", PIXEL.cream, UDim2.fromOffset(150, 48), function()
		askFrame:Destroy()
		askFrame = nil
	end, { LayoutOrder = 2 })
	for _, d in ipairs(askFrame:GetDescendants()) do
		if d:IsA("GuiObject") then
			d.ZIndex = math.max(d.ZIndex, 51)
		end
	end
	growText(askFrame)
	Audio.Play("BlkOpen")
end

function Menu.Spin(confirmed)
	if not editing or spinning then
		return
	end
	if (editing.spins or 0) + bankSpins <= 0 then
		UI.Toast("No spins left: tap + to get more", "bad")
		Menu.BuySpins()
		return
	end
	-- v0.24.14 (owner): holding a race other than Islander? ask first, a spin replaces it
	if not confirmed and editing.heritage and editing.heritage ~= "Islander" then
		Menu.Ask("YOU ARE " .. heritageLabel(editing.heritage, editing.variant), "Spin again? This race will be replaced.", function()
			Menu.Spin(true)
		end)
		return
	end
	spinning = true
	-- v0.24.12: the roulette starts at once and keeps ticking while the server rolls (no dead pause on the click)
	local res
	task.spawn(function()
		res = Net.Request("MenuSpin", { slot = editing.slot, look = editing.look })
	end)
	task.spawn(function()
		local k = 0
		local t0 = os.clock()
		while (k < 5 or res == nil) and os.clock() - t0 < 15 do
			k += 1
			editing.heritage = Looks.Heritages[(k % (#Looks.Heritages - 1)) + 1].id
			editing.variant = 1
			refreshEdit()
			Audio.Play("BlkTick", { pitch = 0.9 + math.min(k, 8) * 0.05 })
			task.wait(0.04)
		end
		if not res or not res.ok then
			spinning = false
			if slots[editing.slot] then
				editing.heritage = slots[editing.slot].heritage
				editing.variant = slots[editing.slot].variant or 1
				refreshEdit()
			end
			UI.Toast(res and res.msg or "Spin failed", "bad")
			return
		end
		local final, finalVariant = res.data.heritage, res.data.variant
		editing.heritage = final
		editing.variant = finalVariant or 1
		editing.spins = res.data.summary.spins
		bankSpins = res.data.bank or bankSpins
		slots[editing.slot] = res.data.summary
		refreshEdit()
		spinning = false -- ready to spin again right away
		local h = Looks.HeritageById[final]
		Menu.AuraBurst(h and h.color or Color3.new(1, 1, 1), h and h.chance or 100)
		if final ~= "Islander" then
			Audio.Play((h and h.chance <= 2) and "LevelUp" or "BlkReward")
			UI.Toast("You're " .. heritageLabel(final, finalVariant) .. "!", "good")
			if h and h.chance <= 10 then
				UI.Banner(string.upper(h.name) .. "!", h.chance .. "% race  •  " .. h.perk, h.color, h.mythic and "Mythic" or (h.chance <= 2 and "Legendary" or "Epic"))
			end
		else
			Audio.Play("BlkTick", { pitch = 0.8 })
		end
	end)
end

-- the heritage's color bursts out of the character: a glowing shell that grows and fades, rings of blocks and pixel
-- sparks (bigger for rarer heritages)
local Voxels = require(script.Parent.Parent.Controllers.Voxels)
function Menu.AuraBurst(color, chance)
	if not preview or not preview.Parent then
		return
	end
	local center = preview:GetPivot().Position + Vector3.new(0, 3.2, 0)
	local power = chance <= 2 and 2.2 or (chance <= 10 and 1.6 or (chance <= 20 and 1.25 or 0.8))
	for i = 1, (chance <= 10) and 3 or 1 do
		task.delay((i - 1) * 0.12, function()
			local shell = Instance.new("Part")
			shell.Anchored = true
			shell.CanCollide = false
			shell.CanQuery = false
			shell.CastShadow = false
			shell.Material = Enum.Material.Neon
			shell.Color = color
			shell.Transparency = 0.35
			shell.Size = Vector3.new(3, 6, 3)
			shell.CFrame = CFrame.new(center)
			shell.Parent = stage or workspace
			UI.Tween(shell, 0.55, { Size = Vector3.new(9, 9, 9) * power, Transparency = 1 })
			game:GetService("Debris"):AddItem(shell, 0.6)
		end)
	end
	Voxels.Blocks(center, { count = math.floor(14 * power), colors = { color, color:Lerp(Color3.new(1, 1, 1), 0.5) }, size = { 0.25, 0.55 }, speed = 9 * power, up = 8, neon = true, collide = false, life = 0.7, spread = 1.2 })
	Voxels.Pixels(center, { count = math.floor(40 * power), colors = { color, Color3.new(1, 1, 1) }, size = 0.25, speed = 14 * power, gravity = -4, life = 0.8, glow = 1, spread = 2 })
	-- v0.24.12 (owner): the aura pours off the character itself: square pixels in the heritage color rise from every
	-- body block for a moment (longer and denser for rarer heritages)
	local Tex = require(ReplicatedStorage.Shared.Config.Textures)
	local light = color:Lerp(Color3.new(1, 1, 1), 0.55)
	local dur = 0.9 + power * 0.35
	local parts = {}
	for _, d in ipairs(preview:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.9 and d.Size.Magnitude > 0.6 then
			table.insert(parts, d)
		end
	end
	local every = math.max(1, math.floor(#parts / 22)) -- ~22 emitters is plenty
	for i = 1, #parts, every do
		local p = parts[i]
		local e = Instance.new("ParticleEmitter")
		e.Texture = Tex.px_square or ""
		e.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, light), ColorSequenceKeypoint.new(0.4, color), ColorSequenceKeypoint.new(1, color) })
		e.LightEmission = 0.8
		e.LightInfluence = 0
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(0.6, 0.18), NumberSequenceKeypoint.new(1, 0) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.75, 0.1), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.5, 1.0)
		e.Speed = NumberRange.new(1.5, 3.5 * power)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = Vector3.new(0, 7, 0)
		e.Drag = 2
		e.Rotation = NumberRange.new(0, 0)
		e.Rate = 10 * power
		e.Parent = p
		e:Emit(math.floor(4 * power))
		task.delay(dur, function()
			e.Enabled = false
		end)
		game:GetService("Debris"):AddItem(e, dur + 1.2)
	end
end

-- BUY SPINS (Config/Spins developer products; the server grants them to the account spin bank)
local MarketplaceService = game:GetService("MarketplaceService")
local SpinsCfg = require(ReplicatedStorage.Shared.Config.Spins)
local buyFrame
function Menu.BuySpins()
	if buyFrame and buyFrame.Parent then
		buyFrame.Visible = true
		return
	end
	buyFrame = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Size = UDim2.fromScale(4, 4), Position = UDim2.fromScale(-1, -1), ZIndex = 40, Parent = gui })
	local box = pixelFrame(gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(420, 420), ZIndex = 41 })
	box.Parent = buyFrame
	box.Position = UDim2.new(0.375, 0, 0.375, 0)
	local col = New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 1, -24), ZIndex = 42, Parent = box })
	UI.List(col, Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center)
	label(col, "BUY SPINS", 22, PIXEL.cream, { LayoutOrder = 1, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 28), ZIndex = 42 })
	label(col, "Race spins for every character!", 9, PIXEL.gold, { LayoutOrder = 2, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 14), ZIndex = 42 })
	rule(col, 300, PIXEL.line, 3)
	for i, pack in ipairs(SpinsCfg.Products) do
		local b
		b = pixelButton(col, string.format("%s  -  R$ %d", pack.name, pack.robux), PIXEL.green, UDim2.fromOffset(320, 42), function()
			if not pack.productId or pack.productId == 0 then
				UI.Toast("Spin packs are coming soon!", "info")
				return
			end
			pcall(function()
				MarketplaceService:PromptProductPurchase(player, pack.productId)
			end)
		end, { LayoutOrder = 10 + i })
		b.TextSize = 13
		Prices.Apply(pack.productId, pack.robux, function(r)
			b.Text = string.format("%s  -  R$ %d", pack.name, r)
		end)
	end
	pixelButton(col, "BACK", PIXEL.cream, UDim2.fromOffset(180, 42), function()
		buyFrame.Visible = false
	end, { LayoutOrder = 30 })
	for _, d in ipairs(buyFrame:GetDescendants()) do
		if d:IsA("GuiObject") then
			d.ZIndex = math.max(d.ZIndex, 41)
		end
	end
	growText(buyFrame)
end

function Menu.Done()
	if not editing then
		return
	end
	local res = Net.Request("MenuSaveLook", { slot = editing.slot, look = editing.look })
	if not res.ok then
		UI.Toast(res.msg or "Save failed", "bad")
		return
	end
	slots[editing.slot] = res.data
	current = editing.slot
	editing = nil
	if not res.data.origin then
		Menu.StartCreate(current) -- remake R2: a new character picks its Origin + weapon next
		return
	end
	show("title")
	refreshTitle()
	UI.Toast("Character saved", "good")
end

-- remake R2: Origin -> weapon screens for a slot that has a look but no Origin yet
function Menu.StartCreate(slot)
	current = slot
	creating = { slot = slot, origin = nil, weapon = Origins.DefaultWeapon }
	show("origin")
	refreshOrigin()
end

function Menu.FinishCreate()
	if not creating or not creating.origin or not creating.weapon then
		return
	end
	local s = slots[creating.slot]
	local res = Net.Request("MenuSaveLook", { slot = creating.slot, look = s and s.look or Looks.Default(), origin = creating.origin, weapon = creating.weapon })
	if res.data then
		slots[creating.slot] = res.data
	end
	if not res.ok or not (res.data and res.data.origin) then
		UI.Toast(res.msg or "Could not save your Origin", "bad")
		return
	end
	current = creating.slot
	creating = nil
	Menu.Play()
end

local playing = false
local fade
function Menu.Play()
	if playing then
		return
	end
	-- 0.1.236: PLAY before the slots are known would start slot 1 blind (an empty slot skipped Origin pick)
	if not slotsLoaded then
		if slotsFailed then
			Menu.LoadSlots()
		end
		UI.Toast("Loading your characters...", "info")
		return
	end
	-- remake R2: an empty slot is created first, a slot without an Origin picks one first
	if slotsLoaded and not slotLocked[current] then
		local s = slots[current]
		if not s then
			Menu.Edit(current)
			return
		elseif not s.origin then
			Menu.StartCreate(current)
			return
		end
	end
	playing = true
	local res = Net.Request("MenuPlay", { slot = current })
	if not res.ok then
		playing = false
		UI.Toast(res.msg or "Could not start", "bad")
		return
	end
	UI.Tween(fade, 0.35, { BackgroundTransparency = 0 })
	task.spawn(function()
		local char = player.Character or player.CharacterAdded:Wait()
		char:WaitForChild("HumanoidRootPart", 10)
		-- v0.24.12 (owner saw the plain default body for a moment): stay faded until the server has built the
		-- voxel character (VoxelChar.Apply sets "Voxelized"), then a short beat for the blocks to stream in
		local t0 = os.clock()
		while not char:GetAttribute("Voxelized") and char.Parent and os.clock() - t0 < 8 do
			task.wait(0.05)
		end
		task.wait(0.35)
		Menu.Close()
	end)
end

function Menu.Close()
	if not Menu.IsOpen then
		return
	end
	Menu.IsOpen = false
	Atmos.SetClock(nil)
	playing = false
	editing = nil
	if Menu.menuButton then
		Menu.menuButton.Enabled = true
	end
	if camConn then
		camConn:Disconnect()
		camConn = nil
	end
	local cam = workspace.CurrentCamera
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = 70
	if hum then
		cam.CameraSubject = hum
	end
	if stage then
		stage:Destroy()
		stage, preview = nil, nil
	end
	if blur then
		blur:Destroy()
		blur = nil
	end
	for _, f in pairs(screens) do
		f.Visible = false
	end
	restoreGuis()
	Audio.SetMenuMusic(nil, 2.5)
	UI.Tween(fade, 0.6, { BackgroundTransparency = 1 }).Completed:Connect(function()
		gui:Destroy()
	end)
	if Menu.OnPlay then
		task.spawn(Menu.OnPlay)
	end
end

-- drag to turn the character
local function hookDrag()
	-- drag = left button / touch on empty space, or RIGHT button anywhere (the mouse is held in place while it turns)
	local lastPos
	local rmb = false
	UserInputService.InputBegan:Connect(function(input, processed)
		if not Menu.IsOpen then
			return
		end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton2 or ((t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) and not processed) then
			dragging = true
			lastPos = input.Position
			if t == Enum.UserInputType.MouseButton2 then
				rmb = true
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging = false
			lastPos = nil
			if rmb and t == Enum.UserInputType.MouseButton2 then
				rmb = false
				UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not dragging or not Menu.IsOpen then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			-- Delta is only filled while the mouse is locked: fall back to the position change
			local d = Vector2.new(input.Delta.X, input.Delta.Y)
			if d.Magnitude < 0.01 and lastPos then
				d = Vector2.new(input.Position.X - lastPos.X, input.Position.Y - lastPos.Y)
			end
			lastPos = input.Position
			if camMode == "edit" then
				-- left / right drag / touch = turn around the character like Roblox's own camera
				orbit.yaw += d.X * 0.01 -- 0.1.64 (owner: left drag felt inverted): both buttons turn the same way
				orbit.pitch = math.clamp(orbit.pitch + d.Y * 0.008, -0.35, 1.25)
			else
				yaw += d.X * 0.012
			end
			lastDrag = os.clock()
		end
	end)
	-- zoom (creator): mouse wheel and pinch
	UserInputService.InputChanged:Connect(function(input, processed)
		if Menu.IsOpen and camMode == "edit" and input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			orbit.dist = math.clamp(orbit.dist - input.Position.Z * 1.2, 4, 22)
		end
	end)
	local pinch = UserInputService.TouchPinch
	if not pinch then
		return
	end
	pinch:Connect(function(_, scale, _, state)
		if Menu.IsOpen and camMode == "edit" and state == Enum.UserInputState.Change then
			orbit.dist = math.clamp(orbit.dist / math.max(0.5, scale ^ 0.08), 4, 22)
		end
	end)
end

local setupDone = false
function Menu.Open()
	if Menu.IsOpen or not GameConfig.TitleMenu then
		return
	end
	Menu.IsOpen = true
	Atmos.SetClock(9) -- 0.1.61 (owner): the title / creator stage is always in morning light (colors read true)
	screens = {}
	pickFits = {}
	camPos, camAt = nil, nil
	if Menu.menuButton then
		Menu.menuButton.Enabled = false
	end
	gui = New("ScreenGui", { Name = "TitleMenu", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 60, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
	scaleObj = New("UIScale", { Parent = gui })
	-- v0.25.13 (owner): floating pixel sparkles over the whole menu background
	UI.Sparkles(New("Frame", { Name = "MenuSparkles", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = gui }), PIXEL.gold, 46, { float = true, z = 1, star = 0.35 })
	local function rescale()
		local cam = workspace.CurrentCamera
		local v = cam and cam.ViewportSize or Vector2.new(1280, 720)
		scaleObj.Scale = math.clamp(math.min(v.Y / 820, v.X / 1300), 0.42, 1.3)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end
	-- frames are laid out in "design pixels": the holder is the screen divided by the scale
	hideOtherGuis()
	fade = New("Frame", { Name = "Fade", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0, BorderSizePixel = 0, Size = UDim2.fromScale(4, 4), Position = UDim2.fromScale(-1, -1), ZIndex = 50, Parent = gui })
	stage = buildStage()
	blur = Instance.new("DepthOfFieldEffect")
	blur.FarIntensity = 0.35
	blur.FocusDistance = 14
	blur.InFocusRadius = 12
	blur.NearIntensity = 0
	blur.Parent = Lighting
	buildTitle()
	buildSlots()
	buildEdit()
	buildOrigin()
	buildWeapon()
	if not setupDone then
		setupDone = true
		hookDrag()
	end
	-- design size: the screens are authored at 1300x820 and centered
	for _, f in pairs(screens) do
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.fromOffset(1300, 820)
	end
	local function fitScreens()
		local cam = workspace.CurrentCamera
		local v = cam and cam.ViewportSize or Vector2.new(1300, 820)
		local s = scaleObj.Scale
		for _, f in pairs(screens) do
			f.Size = UDim2.fromOffset(math.max(900, v.X / s), math.max(620, v.Y / s))
		end
		-- 0.1.427: the Origin / weapon screens widen their list + detail panels and grow their text on phones
		for _, fit in ipairs(pickFits) do
			fit(s)
		end
	end
	fitScreens()
	scaleObj:GetPropertyChangedSignal("Scale"):Connect(fitScreens)
	-- 0.1.380 (newbie playtest, phone): the scale is clamped at 0.42, so on a phone it often does not change when the
	-- viewport settles: the screens stayed 900 design px wide (Origin cards 67 px, text spilling). Refit on resize too.
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScreens)
	end
	growText(gui)
	camConn = RunService.RenderStepped:Connect(stepCamera)
	show("title")
	refreshTitle()
	UI.Tween(fade, 1.2, { BackgroundTransparency = 1 })
	-- 0.1.456 (owner: loading screen -> PRESS ANY KEY -> character slots): while the ReplicatedFirst loading screen
	-- (PlayerGui.GVLoading, src/first/LoadingScreen) is still up, the jazz plays under its PRESS ANY KEY (0.1.462, it started on the loading screen); when it
	-- hands over (attr Done, the screen is black) the menu opens on the character slots and fades in, jazz takes over.
	-- A late Menu.Open after the hand-over (slow start) still lands on the slots once (player attr GVLoadingDone).
	local gate = player:WaitForChild("PlayerGui"):FindFirstChild("GVLoading")
	local function toSlots(fadeTime)
		fade.BackgroundTransparency = 0
		show("slots")
		refreshSlots()
		UI.Tween(fade, fadeTime, { BackgroundTransparency = 1 })
		Audio.SetMenuMusic("MusicJazz", 2.5)
	end
	if gate and not gate:GetAttribute("Done") then
		Audio.SetMenuMusic("MusicJazz", 1.5) -- 0.1.462 (owner): jazz from the first frame (was MusicMain); MusicMain = Origin title cards only
		local conn
		conn = gate:GetAttributeChangedSignal("Done"):Connect(function()
			if gate:GetAttribute("Done") then
				conn:Disconnect()
				player:SetAttribute("GVLoadingSeen", true)
				if Menu.IsOpen and not editing and not creating then
					toSlots(0.9)
				end
			end
		end)
	elseif player:GetAttribute("GVLoadingDone") and not player:GetAttribute("GVLoadingSeen") then
		player:SetAttribute("GVLoadingSeen", true)
		toSlots(0.9)
	else
		Audio.SetMenuMusic("MusicJazz", 2)
	end
	Menu.LoadSlots()
end

-- one-time: pushes + the in-game MENU button (top-left, next to Roblox's buttons) that brings you back here
function Menu.Start()
	if not GameConfig.TitleMenu then
		return
	end
	Net.OnPush(function(kind, d)
		if kind == "SpinsBought" and type(d) == "table" then
			bankSpins = tonumber(d.bank) or bankSpins
			UI.Toast("+" .. tostring(d.spins) .. " race spins!", "good")
			if buyFrame then
				buyFrame.Visible = false
			end
			if editing and refreshEdit then
				refreshEdit()
			end
		end
	end)
	Net.OnPush(function(kind, d)
		if kind == "SlotUnlocked" then
			UI.Toast("Slot unlocked!", "good")
			Menu.LoadSlots()
		elseif kind == "ForceMenu" then
			-- 0.1.201: the server unloaded this character (Dev tab Reset Data): back to the title menu, where a slot
			-- without an Origin goes through character creation again
			UI.CloseAll()
			Menu.Open()
			if type(d) == "table" and d.reason == "reset" then
				UI.Toast(type(d.by) == "string" and ("Your data was reset by " .. d.by) or "Your data was reset", "bad")
			end
		end
	end)
	local btnGui = New("ScreenGui", { Name = "MenuButton", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 20, Enabled = false, Parent = player:WaitForChild("PlayerGui") })
	btnGui:SetAttribute("MenuKeep", true)
	Menu.menuButton = btnGui
	local GuiService = game:GetService("GuiService")
	local b = pixelButton(btnGui, "MENU", PIXEL.panelHi, UDim2.fromOffset(84, 34), function()
		UI.Confirm("Back to the title menu? Your progress is saved.", function()
			local res = Net.Request("MenuReturn")
			if res.ok then
				Menu.Open()
			else
				UI.Toast(res.msg or "Could not return to the menu", "bad")
			end
		end)
	end)
	b.TextSize = 14
	local function place()
		local inset = GuiService.TopbarInset
		local h = inset.Max.Y - inset.Min.Y
		h = h > 0 and h or 58
		b.Parent.Position = UDim2.fromOffset(inset.Min.X + 8, math.max(4, (h - 34) / 2))
	end
	place()
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
	end)
	Menu.Open()
end

-- the account's slots (title + slot cards)
local slotsLoading = false
function Menu.LoadSlots()
	if slotsLoading then
		return
	end
	slotsLoading = true
	slotsFailed = false
	if Menu.IsOpen and refreshTitle then
		refreshTitle()
		refreshSlots()
	end
	task.spawn(function()
		local res
		-- 0.1.236: 10 tries over ~30 s (5 over ~10 s gave up while a busy Studio server was still starting)
		for try = 1, 10 do
			res = Net.Request("MenuSlots")
			if res.ok then
				break
			end
			task.wait(math.min(2 + try * 0.5, 5))
		end
		slotsLoading = false
		if not res or not res.ok then
			slotsFailed = true
			if Menu.IsOpen and refreshTitle then
				refreshTitle()
				refreshSlots()
			end
			UI.Toast((res and res.msg) or "Could not load your characters", "bad")
			return
		end
		slots = res.data.slots or {}
		slotsLoaded = true
		slotLocked = res.data.locked or {}
		bankSpins = res.data.bank or 0
		local best, bestT = 1, -1
		for i = 1, Looks.Slots do
			local s = slots[i]
			if s and (s.played or 0) > bestT then
				best, bestT = i, s.played or 0
			end
		end
		current = best
		if Menu.IsOpen then
			refreshTitle()
			if not editing then
				show(screens.slots.Visible and "slots" or "title")
			end
			refreshSlots()
		end
	end)
end

return Menu
