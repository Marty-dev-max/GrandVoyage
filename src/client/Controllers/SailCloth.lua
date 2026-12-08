-- SailCloth (v0.25.150, owner refs: furled at first, unfurled by the sail level you set, curved like a sail full of
-- wind, the emblem in the middle). Every ship sail part (tag "ShipSail", built by ShipModel) is hidden locally and
-- redrawn as a grid of cloth blocks welded to it:
--  * the ship model's attribute "Sails" (0..3, ShipService) picks how many rows hang down from the yard (none = a
--    furled roll), the builder's ship (no attribute) shows them full;
--  * cells bulge toward the bow in a stepped curve (deepest in the middle), the emblem area is a flat plateau;
--  * emblem = Config/SailArt (ship attribute "SailArt" when set, else Pirate skull / Marine mark by faction or by a
--    faction mast), 32 x 32 since 0.1.120, drawn with merged-rectangle Frames on a SurfaceGui panel in front of the
--    plateau (and one behind it); redrawn when the ship's SailArt changes (crew flags).
--  * 0.1.264 (Ships v3 N2): the ship attribute "Rig" (0..1, ShipService part damage) tears holes in the cloth (fixed
--    per cell, the emblem stays), a mast model with attribute "Down" (shot away, its copy fell into the sea) hides its
--    cloth until it is repaired.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SailArt = require(ReplicatedStorage.Shared.Config.SailArt)

local SailCloth = {}

local COLS, ROWS = 8, 8
local LEVEL_ROWS = { [0] = 0, 3, 6, 8 } -- rows unrolled per sail level (the emblem rows 2..5 show from level 2)
local EM0, EM1 = 2, 5 -- emblem cells (cols and rows, inclusive)
local DEPTH = 0.3
local STEP = 0.3 -- bulge steps (blocky curve)
local SPEED = 6 -- rows per second while furling / unfurling
local TEAR = 0.6 -- share of the cloth cells that are holes at Rig 0%
local MARINE_CLOTH = Color3.fromRGB(246, 247, 252)
local MARINE_BAND = Color3.fromRGB(44, 74, 150)

local folder
local sails = {} -- sail part -> state

local function shipOf(sail)
	local mast = sail.Parent
	return mast and mast.Parent
end

local function targetRows(st)
	local ship = shipOf(st.sail)
	local lvl = ship and ship:GetAttribute("Sails")
	if lvl == nil then
		return ROWS -- builder preview / anything without a sail level: full sail
	end
	return LEVEL_ROWS[math.clamp(math.floor(lvl), 0, 3)] or ROWS
end

-- 0..1 sail condition (1 = whole; ships without the attribute are whole), snapped to 5% steps
local function rigOf(st)
	local ship = shipOf(st.sail)
	local v = ship and ship:GetAttribute("Rig")
	if type(v) ~= "number" or v < 0 then
		return 1
	end
	return math.floor(math.clamp(v, 0, 1) * 20 + 0.5) / 20
end

local function isDown(st)
	local mast = st.sail.Parent
	return mast ~= nil and mast:GetAttribute("Down") == true
end

local function emblemOf(st)
	local ship = shipOf(st.sail)
	local custom = ship and SailArt.Norm(ship:GetAttribute("SailArt")) -- 0.1.120: crew flags; old 16 x 16 scale up
	if custom and not SailArt.IsBlank(custom) then
		return custom
	end
	local gang = ship and SailArt.Island[ship:GetAttribute("Emblem") or ""] -- 0.1.132: NPC pirate gangs
	if gang then
		return gang.art
	end
	local kind = st.sail:GetAttribute("Kind")
	local faction = (kind ~= nil and kind ~= "") and kind or (ship and ship:GetAttribute("Faction"))
	if faction == "Pirate" then
		return SailArt.Pirate
	elseif faction == "Marine" then
		return SailArt.Marine
	end
	return nil
end

local function clothColor(st)
	local ship = shipOf(st.sail)
	local hex = ship and ship:GetAttribute("SailColor")
	if type(hex) == "string" then
		local ok, c = pcall(Color3.fromHex, hex)
		if ok then
			return c
		end
	end
	if (st.sail:GetAttribute("Kind") or "") == "" and ship and ship:GetAttribute("Faction") == "Marine" then
		return MARINE_CLOTH
	end
	return st.sail.Color
end

local function newPart(size, color, name)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Plaster -- Fabric's MaterialService variant renders dark blue
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	return p
end

local function weldTo(sail, part, c0)
	part.CFrame = sail.CFrame * c0
	local w = Instance.new("Weld")
	w.Part0 = sail
	w.Part1 = part
	w.C0 = c0
	w.Parent = part
	part.Parent = folder
	return w
end

-- the emblem as Frames: merged rectangles of one color (SailArt.Rects; 32 x 32 since 0.1.120)
local function drawArt(gui, art)
	local n = SailArt.Size
	for _, r in ipairs(SailArt.Rects(art)) do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = SailArt.Palette[r[5]]
		f.Position = UDim2.fromScale(r[1] / n, r[2] / n)
		f.Size = UDim2.fromScale(r[3] / n, r[4] / n)
		f.Parent = gui
	end
end

local function bulge(st, c, r, rows)
	if rows <= 0 then
		return 0
	end
	local sx = math.sin(math.pi * (c + 0.5) / COLS)
	local sy = math.sin(math.pi * (math.min(r, rows - 1) + 0.5) / rows) ^ 0.7
	if st.art and rows >= EM1 + 1 and c >= EM0 and c <= EM1 and r >= EM0 and r <= EM1 then
		-- flat plateau under the emblem, as deep as the middle of the sail
		sx, sy = 1, math.sin(math.pi * ((EM0 + EM1) / 2 + 0.5) / rows) ^ 0.7
	end
	return math.floor(st.depth * sx * sy / STEP + 0.5) * STEP
end

local function layout(st)
	local rows = math.floor(st.rows + 0.5)
	local W, H = st.sail.Size.X, st.sail.Size.Y
	local cw, ch = W / COLS, H / ROWS
	st.rig, st.down = rigOf(st), isDown(st)
	local holes = (1 - st.rig) * TEAR
	for _, cell in ipairs(st.cells) do
		local shown = cell.r < rows and not st.down and not (cell.tear < holes)
		cell.part.Transparency = shown and 0 or 1
		if shown then
			local z = bulge(st, cell.c, cell.r, rows)
			cell.weld.C0 = CFrame.new(-W / 2 + (cell.c + 0.5) * cw, H / 2 - (cell.r + 0.5) * ch, -z)
		end
	end
	-- the furled roll under the yard: thick when furled, a thin hem when the sail is out
	local k = 1 - rows / ROWS
	st.roll.Size = Vector3.new(W + 0.2, 0.35 + 0.75 * k, 0.4 + 0.6 * k)
	st.roll.Transparency = st.down and 1 or 0
	if st.panels then
		local show = rows >= EM1 + 1 and not st.down
		local zE = bulge(st, EM0, EM0, rows)
		local pw = (EM1 - EM0 + 1) * cw
		local ph = (EM1 - EM0 + 1) * ch
		local cx = -W / 2 + (EM0 + EM1 + 1) / 2 * cw
		local cy = H / 2 - (EM0 + EM1 + 1) / 2 * ch
		st.panels[1].weld.C0 = CFrame.new(cx, cy, -zE - DEPTH / 2 - 0.03)
		st.panels[2].weld.C0 = CFrame.new(cx, cy, -zE + DEPTH / 2 + 0.03)
		for _, pn in ipairs(st.panels) do
			pn.part.Size = Vector3.new(pw, ph, 0.04)
			pn.gui.Enabled = show
		end
	end
end

local function build(sail)
	if sails[sail] then
		return
	end
	local W, H = sail.Size.X, sail.Size.Y
	local st = { sail = sail, cells = {}, rows = 0, depth = W * 0.16 }
	st.art = emblemOf(st)
	st.rows = targetRows(st)
	local cloth = clothColor(st)
	local ship = shipOf(sail)
	local marine = (sail:GetAttribute("Kind") or "") == "" and ship and ship:GetAttribute("Faction") == "Marine" and not (ship:GetAttribute("SailColor"))
	local cw, ch = W / COLS, H / ROWS
	-- holes are fixed per cell (same sail = same tears on every client); never in the emblem
	local rng = Random.new(((sail.Parent and sail.Parent:GetAttribute("Index")) or 1) * 7919 + math.floor(W * 10))
	for r = 0, ROWS - 1 do
		for c = 0, COLS - 1 do
			-- slight shade toward the edges (deeper in the middle), a navy band along the foot for the Marines
			local edge = 1 - math.sin(math.pi * (c + 0.5) / COLS)
			local col = cloth:Lerp(Color3.new(0, 0, 0), 0.1 * edge)
			if marine and r == ROWS - 1 then
				col = MARINE_BAND
			end
			local part = newPart(Vector3.new(cw + 0.02, ch + 0.02, DEPTH), col, "Cloth")
			local w = weldTo(sail, part, CFrame.new(-W / 2 + (c + 0.5) * cw, H / 2 - (r + 0.5) * ch, 0))
			local inEmblem = st.art and c >= EM0 and c <= EM1 and r >= EM0 and r <= EM1
			table.insert(st.cells, { part = part, weld = w, c = c, r = r, tear = inEmblem and 2 or rng:NextNumber() })
		end
	end
	st.roll = newPart(Vector3.new(W + 0.2, 1, 1), cloth:Lerp(Color3.new(0, 0, 0), 0.12), "SailRoll")
	weldTo(sail, st.roll, CFrame.new(0, H / 2 + 0.25, 0))
	if st.art then
		st.panels = {}
		for i, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local part = newPart(Vector3.new(1, 1, 0.04), cloth, "Emblem")
			part.Transparency = 1
			local w = weldTo(sail, part, CFrame.new())
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.LightInfluence = 1
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 24
			gui.Parent = part
			drawArt(gui, st.art)
			st.panels[i] = { part = part, weld = w, gui = gui }
		end
	end
	sail.LocalTransparencyModifier = 1
	sails[sail] = st
	layout(st)
	-- 0.1.120: the crew flag changed (or the ship joined / left a crew): redraw this sail
	if ship then
		st.artConn = ship:GetAttributeChangedSignal("SailArt"):Connect(function()
			task.defer(function()
				if sails[sail] == st then
					local rows = st.rows
					SailCloth.Rebuild(sail)
					local now = sails[sail]
					if now then
						now.rows = rows
						layout(now)
					end
				end
			end)
		end)
	end
end

local function drop(sail)
	local st = sails[sail]
	if not st then
		return
	end
	sails[sail] = nil
	if st.artConn then
		st.artConn:Disconnect()
	end
	for _, cell in ipairs(st.cells) do
		cell.part:Destroy()
	end
	st.roll:Destroy()
	for _, pn in ipairs(st.panels or {}) do
		pn.part:Destroy()
	end
end

-- 0.1.126: island flagpoles (World/FlagDress tags the cloth "IslandFlag", attribute Emblem = a SailArt.Island id):
-- the emblem square in the middle of both faces
local function dressFlag(cloth)
	local def = SailArt.Island[cloth:GetAttribute("Emblem") or ""] or SailArt.Island.Pirate
	if not (def and def.art) or cloth:FindFirstChild("GVFlagEmblem") then
		return
	end
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "GVFlagEmblem"
		gui.Face = face
		gui.LightInfluence = 1
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		local sq = Instance.new("Frame")
		sq.BackgroundTransparency = 1
		sq.AnchorPoint = Vector2.new(0.5, 0.5)
		sq.Position = UDim2.fromScale(0.5, 0.5)
		sq.Size = UDim2.fromScale(0.94, 0.94)
		local ar = Instance.new("UIAspectRatioConstraint")
		ar.AspectRatio = 1
		ar.Parent = sq
		sq.Parent = gui
		drawArt(sq, def.art)
		gui.Parent = cloth
	end
end

function SailCloth.Rebuild(sail)
	drop(sail)
	if sail:IsDescendantOf(workspace) then
		build(sail)
	end
end

function SailCloth.Start()
	folder = Instance.new("Folder")
	folder.Name = "GVSailCloth"
	folder.Parent = workspace
	local function added(sail)
		if not sail:IsA("BasePart") then
			return
		end
		-- wait until the ship model is in place (the tag replicates with the part)
		task.defer(function()
			if sail:IsDescendantOf(workspace) then
				local ok, err = pcall(build, sail)
				if not ok then
					warn("[SailCloth]", err)
				end
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal("ShipSail"):Connect(added)
	CollectionService:GetInstanceRemovedSignal("ShipSail"):Connect(drop)
	for _, s in ipairs(CollectionService:GetTagged("ShipSail")) do
		added(s)
	end
	local function flagAdded(cloth)
		if cloth:IsA("BasePart") then
			task.defer(function()
				local ok, err = pcall(dressFlag, cloth)
				if not ok then
					warn("[SailCloth] flag", err)
				end
			end)
		end
	end
	CollectionService:GetInstanceAddedSignal("IslandFlag"):Connect(flagAdded)
	for _, f in ipairs(CollectionService:GetTagged("IslandFlag")) do
		flagAdded(f)
	end
	-- furl / unfurl toward the ship's sail level; a sail that left the world is dropped
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 / 20 then
			return
		end
		local step = acc
		acc = 0
		for sail, st in pairs(sails) do
			if not sail:IsDescendantOf(workspace) then
				drop(sail)
			else
				local want = targetRows(st)
				if rigOf(st) ~= st.rig or isDown(st) ~= st.down then
					layout(st) -- torn / mended / mast shot away or put back
				end
				if math.abs(st.rows - want) > 0.01 then
					local before = math.floor(st.rows + 0.5)
					st.rows = st.rows < want and math.min(want, st.rows + SPEED * step) or math.max(want, st.rows - SPEED * step)
					if math.floor(st.rows + 0.5) ~= before then
						layout(st)
					end
				end
			end
		end
	end)
end

return SailCloth
