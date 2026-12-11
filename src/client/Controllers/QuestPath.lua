-- QuestPath (client, v0.24.12, owner): guides you to the current quest objective (State.questTarget, set by UI/Quest).
--  * The route comes from PathfindingService (walks around houses, cliffs and water); if no path is found it falls back
--    to a straight line.
--  * Settings: follows the "navGuide" toggle (Settings -> Navigation guide).
--  * 0.1.79 (owner): no trail on the ground any more: ONE glowing voxel arrow floats beside you and points along
--    the route (a point ~10 studs ahead on the path, so it bends round houses), bobbing forward like a nudge.
--  * 0.1.143 (owner: the arrow flipped back and forth / pointed the wrong way). Causes fixed:
--    1. The aim was "the first route point more than 10 studs from your feet", searched from the route START. The route
--       starts where you stood when it was computed, so once you had walked > 10 studs (async path, 0.6 s throttle) the
--       first match was a point BEHIND you: the arrow turned round. Now you are projected onto the route (nearest
--       point, searched in a window round the last one) and the aim is 10 studs further ALONG it.
--    2. Every quest refresh (each kill pushes progress) reset questTarget to the island spawn spot, then 0.5 s later
--       back to the nearest mob; the nearest mob itself changed whenever two were about as far. Now one mob is LOCKED
--       until it dies or another is clearly closer (60% of the distance and 20 studs nearer) and questTarget is put
--       back on it every frame.
--    3. Every re-path (each 6 studs walked) could pick the other way round an obstacle. Now it re-paths only when the
--       target moved, you left the route or every 5 s, and a periodic re-path is kept only if clearly shorter.
--    4. Spawn / boss targets sit at Y = 8 but voxel islands are much higher: the path end is snapped to the ground.
--    The arrow's heading eases toward the aim (no snapping) with a small dead zone.
--  * 0.1.143 (owner): a pixel map-pin marker floats over the objective (BillboardGui, AlwaysOnTop, scroll icon + distance),
--    seen from afar; it fades out when you are within MARK_NEAR studs and back in past MARK_FAR.
--    0.1.154: drawn on its own ScreenGui at the objective's screen point (0.1.162: AlwaysOnTop billboards DO draw; the
--    0.1.154 "never drew" came from Studio MCP screen_capture, which leaves them out. The ScreenGui pin is kept).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")
local SEA = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig).SeaLevel
local State = require(script.Parent.Parent.State)
local Settings = require(script.Parent.Settings)
local UI = require(script.Parent.Parent.UI.UIKit)

local QP = {}
local player = Players.LocalPlayer
local COLOR = Color3.fromRGB(255, 214, 64)
local SPACING = 3
local MAX_TILES = 88
local LOOKAHEAD = 10 -- studs along the route the arrow aims at
local OFF_ROUTE = 9 -- farther than this from the route = re-path
local REFRESH = 5 -- seconds between optional re-paths
local TURN = 7 -- heading ease rate (1/s)
local DEAD_ZONE = math.rad(3)
local MARK_NEAR, MARK_FAR = 28, 40 -- marker hidden inside NEAR, fully shown past FAR
local folder
local route = {} -- list of Vector3 on the ground, every SPACING studs from the start toward the target
local routeTarget -- the target the route was built for
local routeIdx = 1 -- route point nearest to you
local busy, lastCompute = false, -math.huge

-- the arrow, top view, row 1 = the tip (model -Z = forward)
local SHAPE = { "...X...", "..XXX..", ".XXXXX.", "XXXXXXX", "..XXX..", "..XXX..", "..XXX.." }
local CELL = 0.32
local arrow
local function buildArrow()
	arrow = Instance.new("Model")
	arrow.Name = "QuestArrow"
	local core = Instance.new("Part")
	core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch, core.CastShadow = true, false, false, false, false
	core.Transparency = 1
	core.Size = Vector3.new(0.2, 0.2, 0.2)
	core.Parent = arrow
	arrow.PrimaryPart = core
	local rows = #SHAPE
	for r, line in ipairs(SHAPE) do
		for c = 1, #line do
			if string.sub(line, c, c) == "X" then
				local p = Instance.new("Part")
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
				p.Material = Enum.Material.Neon
				-- pixel shading: a pale tip, deeper gold toward the tail, a checker of lighter cubes
				p.Color = Color3.fromRGB(255, 246, 170):Lerp(COLOR:Lerp(Color3.fromRGB(240, 150, 20), 0.5), (r - 1) / (rows - 1))
				if (r + c) % 2 == 0 then
					p.Color = p.Color:Lerp(Color3.new(1, 1, 1), 0.1)
				end
				p.Size = Vector3.new(CELL, CELL * 0.8, CELL)
				p.CFrame = CFrame.new((c - (#line + 1) / 2) * CELL, 0, (r - (rows + 1) / 2) * CELL)
				p.Parent = arrow
			end
		end
	end
	local light = Instance.new("PointLight")
	light.Color = COLOR
	light.Brightness = 1.2
	light.Range = 7
	light.Parent = core
	arrow.Parent = folder
end

local function rayParams()
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { folder }
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(ex, pl.Character)
		end
	end
	for _, name in ipairs({ "VoxelFX", "HeritageAnim", "Mobs", "Monsters", "Ships" }) do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ex, f)
		end
	end
	p.FilterDescendantsInstances = ex
	p.IgnoreWater = false
	return p
end

-- ground (or water) under a point, searched from high above: spawn / boss targets carry Y = 8
-- 0.1.459 (owner: "the mark must sit on the exact spot"): tree canopies, roofs-of-nothing (non-colliding decor) and
-- props are skipped, so the pin and the route end stand on the walkable ground, not on a treetop above it
local function groundAt(pos, params)
	params = params or rayParams()
	local origin = Vector3.new(pos.X, pos.Y + 150, pos.Z)
	for _ = 1, 6 do
		local hit = workspace:Raycast(origin, Vector3.new(0, -320, 0), params)
		if not hit then
			return nil
		end
		local inst = hit.Instance
		local model = inst:FindFirstAncestorWhichIsA("Model")
		local prop = model and (CollectionService:HasTag(model, "EnvProp") or model:GetAttribute("Kind") ~= nil and model:GetAttribute("Height") ~= nil)
		if inst == workspace.Terrain or (inst.CanCollide and not prop) then
			return hit.Position
		end
		params:AddToFilter(inst)
		origin = Vector3.new(pos.X, hit.Position.Y - 0.05, pos.Z)
	end
	return nil
end

-- points every SPACING studs along a polyline, snapped to the ground
local function resample(points)
	local out = {}
	local params = rayParams()
	local carry = 1.5 -- start a little ahead of the feet
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local seg = b - a
		local len = seg.Magnitude
		local d = carry
		while d < len and #out < MAX_TILES do
			local p = a + seg * (d / len)
			local hit = workspace:Raycast(p + Vector3.new(0, 4, 0), Vector3.new(0, -12, 0), params)
			table.insert(out, hit and hit.Position or p) -- keep the point even over a gap: no holes in the route
			d += SPACING
		end
		carry = d - len
		if #out >= MAX_TILES then
			break
		end
	end
	return out
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function lengthFrom(r, i)
	local total = 0
	for k = math.max(i, 1), #r - 1 do
		total += flat(r[k + 1] - r[k]).Magnitude
	end
	return total
end

-- mode "new" replaces the route; "refresh" only swaps in a clearly shorter one (no flipping between two equal ways)
local function compute(from, target, mode)
	busy = true
	lastCompute = os.clock()
	local goal = target
	local g = groundAt(target)
	if g and math.abs(g.Y - target.Y) < 140 then
		goal = Vector3.new(target.X, math.max(g.Y, target.Y - 6), target.Z)
	end
	local points
	if (goal - from).Magnitude < 520 then
		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6, Costs = { Water = 20 } })
		local ok = pcall(function()
			path:ComputeAsync(from, goal)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			points = {}
			for _, w in ipairs(path:GetWaypoints()) do
				table.insert(points, w.Position)
			end
		end
	end
	if not points or #points < 2 then
		points = { from, goal }
	end
	-- stop short of the objective (the marker and the NPC are there)
	local total = 0
	for i = 1, #points - 1 do
		total += (points[i + 1] - points[i]).Magnitude
	end
	local keep = { points[1] }
	local walked = 0
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local len = (b - a).Magnitude
		if walked + len > total - 5 then
			local k = math.max(0, total - 5 - walked) / math.max(len, 0.01)
			table.insert(keep, a + (b - a) * k)
			break
		end
		table.insert(keep, b)
		walked += len
	end
	local fresh = resample(keep)
	if mode == "refresh" and #route > 1 and routeTarget and flat(routeTarget - target).Magnitude < 12 then
		if lengthFrom(fresh, 1) > lengthFrom(route, routeIdx) - 15 then
			busy = false
			return
		end
	end
	route, routeTarget, routeIdx = fresh, target, 1
	busy = false
end

-- nearest route point to the feet (horizontal): a window round the last one first, the whole route if you left it
local function nearestOnRoute(feet)
	local best, bestD = nil, math.huge
	local lo, hi = math.max(1, routeIdx - 4), math.min(#route, routeIdx + 40)
	for i = lo, hi do
		local d = flat(route[i] - feet).Magnitude
		if d < bestD then
			best, bestD = i, d
		end
	end
	if bestD > OFF_ROUTE then
		for i = 1, #route do
			local d = flat(route[i] - feet).Magnitude
			if d < bestD then
				best, bestD = i, d
			end
		end
	end
	return best, bestD
end

-- ===== quest mob lock (Kill steps) =====
local lockMob
local function mobAlive(m, id)
	if not m or not m.Parent or not m.PrimaryPart or m:GetAttribute("MonsterId") ~= id then
		return false
	end
	local h = m:FindFirstChildOfClass("Humanoid")
	return not h or h.Health > 0
end

local function seekMob(id, from)
	if not mobAlive(lockMob, id) then
		lockMob = nil
	end
	local curD = lockMob and flat(lockMob.PrimaryPart.Position - from).Magnitude
	local mobs = workspace:FindFirstChild("Monsters")
	local best, bestD
	for _, m in ipairs(mobs and mobs:GetChildren() or {}) do
		if m ~= lockMob and mobAlive(m, id) then
			local d = flat(m.PrimaryPart.Position - from).Magnitude
			if not bestD or d < bestD then
				best, bestD = m, d
			end
		end
	end
	-- hysteresis: only switch when the other one is clearly closer
	if best and (not curD or (bestD < curD * 0.6 and curD - bestD > 20)) then
		lockMob = best
	end
end

-- ===== destination marker: a pixel map pin with the scroll icon and the distance =====
local PIN = {
	"...OOOOOOO...",
	"..OGGGGGGGO..",
	".OGYYYYYYYGO.",
	"OGYYYYYYYYYGO",
	"OGYYYYYYYYYGO",
	"OGYYYYYYYYYGO",
	"OGYYYYYYYYYGO",
	"OGYYYYYYYYYGO",
	".OGYYYYYYYGO.",
	"..OGYYYYYGO..",
	"...OGYYYGO...",
	"....OGYGO....",
	".....OGO.....",
	"......O......",
}
local PIN_COLORS = { O = Color3.fromRGB(26, 18, 8), G = Color3.fromRGB(214, 138, 18), Y = Color3.fromRGB(255, 212, 60) }
local PX = 4
local mark -- { gui, bb (holder frame), scale, fades = { {obj, prop, base} }, dist, shown }
-- 0.1.154: the pin is a plain frame on its own ScreenGui, moved to the objective's screen point every frame (seen
-- through trees, under the HUD windows). It was moved off an AlwaysOnTop BillboardGui because the pin "never drew",
-- but 0.1.162 found that was the Studio MCP screen_capture tool: it leaves out AlwaysOnTop billboards, which DO draw
-- in the real Studio window and in game. The ScreenGui pin works and stays. Cutscene hides every ScreenGui each
-- frame: never force Enabled back on here.
local function buildMarker()
	local w, h = #PIN[1], #PIN
	local gui = Instance.new("ScreenGui")
	gui.Name = "GVQuestPin"
	gui.IgnoreGuiInset = true -- WorldToViewportPoint coordinates
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1 -- under the HUD and its windows
	gui.Parent = player:WaitForChild("PlayerGui")
	local bb = Instance.new("Frame")
	bb.Name = "QuestMarker"
	bb.BackgroundTransparency = 1
	bb.AnchorPoint = Vector2.new(0.5, 1) -- the pin's tip sits on the spot
	bb.Size = UDim2.fromOffset(w * PX + 40, h * PX + 26)
	bb.Visible = false
	bb.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = bb
	local fades = {}
	local pin = Instance.new("Frame")
	pin.BackgroundTransparency = 1
	pin.AnchorPoint = Vector2.new(0.5, 1)
	pin.Position = UDim2.fromScale(0.5, 1)
	pin.Size = UDim2.fromOffset(w * PX, h * PX)
	pin.Parent = bb
	-- one frame per run of equal pixels in a row
	for y, row in ipairs(PIN) do
		local x = 1
		while x <= w do
			local ch = string.sub(row, x, x)
			local x2 = x
			while x2 < w and string.sub(row, x2 + 1, x2 + 1) == ch do
				x2 += 1
			end
			if ch ~= "." then
				local f = Instance.new("Frame")
				f.BorderSizePixel = 0
				f.BackgroundColor3 = PIN_COLORS[ch]
				f.Position = UDim2.fromOffset((x - 1) * PX, (y - 1) * PX)
				f.Size = UDim2.fromOffset((x2 - x + 1) * PX, PX)
				f.Parent = pin
				table.insert(fades, { f, "BackgroundTransparency", 0 })
			end
			x = x2 + 1
		end
	end
	-- a lighter pixel highlight on the upper left of the head
	for _, px in ipairs({ { 3, 3 }, { 4, 3 }, { 3, 4 } }) do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(255, 246, 190)
		f.Position = UDim2.fromOffset((px[1] - 1) * PX, (px[2] - 1) * PX)
		f.Size = UDim2.fromOffset(PX, PX)
		f.ZIndex = 2
		f.Parent = pin
		table.insert(fades, { f, "BackgroundTransparency", 0 })
	end
	local icon = UI.Icon(pin, "scroll", 7 * PX, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(w * PX / 2, 5.5 * PX), ZIndex = 3 })
	if icon:IsA("ImageLabel") then
		table.insert(fades, { icon, "ImageTransparency", 0 })
	else
		icon.Text = "!" -- no icon id: a plain "!" the pixel font has
		table.insert(fades, { icon, "TextTransparency", 0 })
	end
	local dist = UI.Text(bb, "", 14, Color3.new(1, 1, 1), "Number", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
	})
	table.insert(fades, { dist, "TextTransparency", 0 })
	for _, d in ipairs(dist:GetDescendants()) do
		if d:IsA("UIStroke") then
			table.insert(fades, { d, "Transparency", d.Transparency })
		end
	end
	mark = { gui = gui, bb = bb, scale = scale, onScreen = false, fades = fades, dist = dist, shown = 0, applied = -1, ground = nil, groundFor = nil, topAt = 0, top = nil, text = 0 }
end

local function setMarkAlpha(a)
	if math.abs(a - mark.applied) < 0.01 then
		return
	end
	mark.applied = a
	for _, f in ipairs(mark.fades) do
		f[1][f[2]] = 1 - (1 - f[3]) * a
	end
end

local function updateMarker(dt, target, from, on)
	if not on or not target then
		mark.shown = 0
		setMarkAlpha(0)
		mark.bb.Visible = false
		return
	end
	-- where to float: over the locked monster, else above the ground (or NPC) under the target
	local spot
	local now = os.clock()
	local model = State.questModel
	if lockMob and lockMob.PrimaryPart and State.questMonster then
		if now - mark.topAt > 0.25 or mark.top == nil or mark.topOf ~= lockMob then
			mark.topAt, mark.topOf = now, lockMob
			local cf, size = lockMob:GetBoundingBox()
			mark.top = cf.Position.Y + size.Y / 2
		end
		local p = lockMob.PrimaryPart.Position
		spot = Vector3.new(p.X, mark.top + 2.5, p.Z)
	elseif model and model.Parent and (model:GetPivot().Position - target).Magnitude < 3 then
		-- 0.1.459: an NPC / training prop objective: the pin's tip right over its head (Quest.lua State.questModel)
		if now - mark.topAt > 0.5 or mark.topOf ~= model then
			mark.topAt, mark.topOf = now, model
			local cf, size = model:GetBoundingBox()
			mark.top = cf.Position.Y + size.Y / 2
		end
		spot = Vector3.new(target.X, mark.top + 2.5, target.Z)
	else
		if not mark.groundFor or (mark.groundFor - target).Magnitude > 2 then
			mark.groundFor = target
			mark.ground = groundAt(target)
		end
		local g = mark.ground or target
		-- never under the sea surface (a sea objective's ray goes through the water to the sea floor)
		spot = Vector3.new(target.X, math.max(g.Y, SEA) + 7, target.Z)
	end
	local d = flat(target - from).Magnitude
	local want = math.clamp((d - MARK_NEAR) / (MARK_FAR - MARK_NEAR), 0, 1)
	mark.shown += (want - mark.shown) * (1 - math.exp(-dt * 6))
	setMarkAlpha(mark.shown)
	-- on screen: the spot's viewport point (behind the camera = hidden; Readability's edge arrows cover off-screen)
	local cam = workspace.CurrentCamera
	local sp, inView = cam:WorldToViewportPoint(spot)
	local rootScale = UI.Root and UI.Root:FindFirstChildOfClass("UIScale")
	mark.scale.Scale = rootScale and rootScale.Scale or 1
	mark.bb.Visible = inView and sp.Z > 0 and mark.shown > 0.01
	mark.bb.Position = UDim2.fromOffset(sp.X, sp.Y + math.sin(now * 2.2) * 3)
	mark.text -= dt
	if mark.text <= 0 then
		mark.text = 0.2
		mark.dist.Text = UI.Format(math.floor(d)) .. "m"
	end
end

function QP.Start()
	folder = Instance.new("Folder")
	folder.Name = "QuestPath"
	folder.Parent = workspace
	buildArrow()
	buildMarker()
	local hidden = CFrame.new(0, -500, 0)
	local seek = 0
	local yaw -- current arrow heading, nil while hidden
	RunService.Heartbeat:Connect(function(dt)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		-- Kill steps: lock onto one live monster of that kind and keep questTarget on it every frame
		-- (Quest.lua resets questTarget to the island spawn spot on every progress refresh)
		if State.questMonster and root then
			seek -= dt
			if seek <= 0 then
				seek = 0.5
				seekMob(State.questMonster, root.Position)
			end
			if mobAlive(lockMob, State.questMonster) then
				State.questTarget = lockMob.PrimaryPart.Position
			end
		else
			lockMob = nil
		end
		local target = State.questTarget
		local guideOn = Settings.Values.navGuide ~= false
		updateMarker(dt, target, root and root.Position or Vector3.zero, guideOn and root ~= nil)
		local show = root and hum and target and guideOn
			and hum.SeatPart == nil and not hum.PlatformStand
			and hum:GetState() ~= Enum.HumanoidStateType.Swimming
			and flat(target - root.Position).Magnitude > 14
		if not show then
			arrow:PivotTo(hidden)
			yaw = nil
			return
		end
		local feet = root.Position - Vector3.new(0, 2.6, 0)
		local now = os.clock()
		local nearest, offBy
		if #route > 0 then
			nearest, offBy = nearestOnRoute(feet)
		end
		if not busy then
			if not routeTarget or flat(target - routeTarget).Magnitude > 12 or #route == 0 then
				if now - lastCompute > 0.3 then
					task.spawn(compute, feet, target, "new")
				end
			elseif offBy and offBy > OFF_ROUTE and now - lastCompute > 0.8 then
				task.spawn(compute, feet, target, "new")
			elseif now - lastCompute > REFRESH then
				task.spawn(compute, feet, target, "refresh")
			end
		end
		-- aim LOOKAHEAD studs further along the route from where you are on it; straight at the target if off it
		local aim = target
		if nearest and offBy <= OFF_ROUTE and routeTarget and flat(target - routeTarget).Magnitude <= 12 then
			routeIdx = nearest
			local walked = 0
			aim = target
			for i = nearest, #route - 1 do
				walked += flat(route[i + 1] - route[i]).Magnitude
				if walked >= LOOKAHEAD then
					aim = route[i + 1]
					break
				end
			end
		end
		local dir = flat(aim - feet)
		if dir.Magnitude < 0.5 then
			dir = flat(target - feet)
		end
		if dir.Magnitude < 0.1 then
			return
		end
		local want = math.atan2(dir.X, dir.Z)
		if not yaw then
			yaw = want
		else
			local delta = (want - yaw + math.pi) % (2 * math.pi) - math.pi
			if math.abs(delta) > DEAD_ZONE then
				yaw += delta * (1 - math.exp(-dt * TURN))
			end
		end
		local d = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
		local t = os.clock()
		local nudge = (math.sin(t * 5) + 1) * 0.35
		local at = feet + d * (3.6 + nudge) + Vector3.new(0, 1.1 + math.sin(t * 2.4) * 0.12, 0)
		arrow:PivotTo(CFrame.lookAt(at, at + d))
	end)
end

return QP
