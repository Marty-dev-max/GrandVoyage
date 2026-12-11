-- TownGateService (R6 L5, 0.1.298-remake, docs/Plan-LivingWorld.md): guards shut a walled town's gate at night and
-- to players they will not let in. Gates + lines + the rule: Config/LivingWorld (Gates, Gate, GateLines, GateBarred).
--   * Built at runtime in workspace.TownGates (not baked: no WORLD_VERSION bump): two wooden leaves hinged at the
--     opening's sides (models LeafL / LeafR, PrimaryPart "Hinge" = the pivot) + two guards standing outside.
--     The server keeps the leaves closed-posed and NOT collidable; every client swings them for itself and makes them
--     collide locally while they are shut for it (Controllers/TownGates). So each player sees the gate as it is for them.
--   * Player attribute Gate_<id> = why you are barred ("wanted" / "hunted" / "hostile" / "night") or nil; gate model attribute
--     Night = the gate is on its night watch (shut, opened by the guard for allowed people walking up).
--   * Server check every Gate.Check s: a barred player who crosses the gate line from outside to inside is put back
--     outside (MoveGuard grace) + a guard shouts. Going OUT is always allowed (the Brig is inside Conch Bay's walls).
--   * A barred player walking up gets a guard's line (bubble FX "CrewSay", drawn by Controllers/ShipLife); an allowed
--     player at night gets a "Pass, friend."
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local GameConfig = require(Shared.Config.GameConfig)
local Islands = require(Shared.Config.Islands)
local DayClock = require(Shared.Modules.DayClock)
local LW = require(Shared.Config.LivingWorld)

local TG = {}
local R
local G = LW.Gate
local S = Islands.Scale or 1
local gates = {} -- { cfg, pos, out, right, width, height, model, guards = {}, side = {}, shoutAt = {}, greetAt = {} }
local folder

function TG.Init(registry)
	R = registry
end

local function worldXZ(island, lx, lz)
	local yaw = island.yaw or 0
	local x, z = lx * S, lz * S
	local c, s = math.cos(yaw), math.sin(yaw)
	return island.x + c * x + s * z, (island.z or 0) - s * x + c * z
end

local function groundAt(x, z, skip)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = { folder, workspace:FindFirstChild("Monsters") }
	for _, v in ipairs(skip or {}) do
		table.insert(list, v)
	end
	params.FilterDescendantsInstances = list
	local from = Vector3.new(x, 400, z)
	for _ = 1, 8 do
		local hit = workspace:Raycast(from, Vector3.new(0, -600, 0), params)
		if not hit then
			return nil
		end
		local p = hit.Instance
		if p.CanCollide and p.Transparency < 0.6 then
			return hit.Position.Y
		end
		table.insert(list, p)
		params.FilterDescendantsInstances = list
	end
	return nil
end

local WOOD, WOOD_D = Color3.fromRGB(122, 84, 52), Color3.fromRGB(84, 58, 38)
local IRON = Color3.fromRGB(52, 52, 58)

local function part(parent, size, cf, color, mat, name)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false -- the clients make the leaves collide locally while shut for them
	p.CanTouch = false
	p.CanQuery = false
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = mat or Enum.Material.WoodPlanks
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Name = name or "Plank"
	p.Parent = parent
	return p
end

-- one leaf, hinged at `hinge` (world point at the ground), spanning `w` along `along` (unit), `h` tall, closed pose
local function leaf(parent, name, hinge, along, out, w, h)
	local m = Instance.new("Model")
	m.Name = name
	local up = Vector3.yAxis
	local base = CFrame.fromMatrix(hinge, along, up) -- local X = along the leaf, Y = up
	local pivot = part(m, Vector3.new(0.3, 0.3, 0.3), base, IRON, Enum.Material.Metal, "Hinge")
	pivot.Transparency = 1
	m.PrimaryPart = pivot
	local planks = math.max(3, math.floor(w / 1.6))
	local pw = w / planks
	for i = 0, planks - 1 do
		local tall = h - (i % 2) * 0.5 -- a ragged plank top
		part(m, Vector3.new(pw - 0.08, tall, 0.9), base * CFrame.new(pw * (i + 0.5), tall / 2, 0), i % 2 == 0 and WOOD or WOOD_D)
	end
	for _, y in ipairs({ h * 0.22, h * 0.78 }) do -- iron bands + a cross brace look
		part(m, Vector3.new(w, 0.45, 1.05), base * CFrame.new(w / 2, y, 0), IRON, Enum.Material.Metal, "Band")
	end
	part(m, Vector3.new(0.45, h * 0.9, 1.05), base * CFrame.new(w - 0.35, h * 0.47, 0), IRON, Enum.Material.Metal, "Band")
	for _, y in ipairs({ h * 0.22, h * 0.78 }) do -- studs on the outside face
		for k = 1, 3 do
			part(m, Vector3.new(0.35, 0.35, 0.2), base * CFrame.new(w * k / 4, y, 0) + out * 0.6, IRON, Enum.Material.Metal, "Stud")
		end
	end
	m.Parent = parent
	return m
end

local function build(g)
	local cfg, island = g.cfg, g.island
	local x, z = worldXZ(island, cfg.x, cfg.z)
	local yaw = island.yaw or 0
	local out = Vector3.new(math.sin(yaw), 0, math.cos(yaw)) -- local +Z (outside) in the world
	local right = Vector3.new(out.Z, 0, -out.X)
	local w, h = cfg.width * S, cfg.height * S
	-- the floor of the gateway: read just inside (the lintel spans the gate itself)
	local inside = Vector3.new(x, 0, z) - out * ((cfg.depth or 3) * S + 4)
	local y = groundAt(inside.X, inside.Z) or groundAt(x, z)
	if not y then
		warn("[TownGateService] no ground at", cfg.id)
		return false
	end
	local pos = Vector3.new(x, y, z)
	local m = Instance.new("Model")
	m.Name = "Gate_" .. cfg.id
	m:SetAttribute("GateId", cfg.id)
	m:SetAttribute("Out", out)
	m:SetAttribute("Width", w)
	m:SetAttribute("Center", pos)
	local leafH = math.max(6, h - 1.2)
	leaf(m, "LeafL", pos - right * (w / 2), right, out, w / 2 - 0.05, leafH)
	leaf(m, "LeafR", pos + right * (w / 2), -right, out, w / 2 - 0.05, leafH)
	CollectionService:AddTag(m, "TownGate")
	m.Parent = folder
	g.model, g.pos, g.out, g.right, g.width, g.height = m, pos, out, right, w, leafH
	-- two guards outside, one each side of the gateway, facing out
	local MF = require(script.Parent.Parent.World.ModelFactory)
	for _, sx in ipairs({ -1, 1 }) do
		local at = pos + out * (5 * S) + right * sx * (w / 2 + 1.5)
		local gy = groundAt(at.X, at.Z, { m }) or y
		local ok, npc = pcall(MF.NPC, cfg.guard.name, Color3.fromRGB(60, 90, 160), cfg.guard.hat)
		if ok and npc then
			local spot = Vector3.new(at.X, gy + 2.6, at.Z)
			npc:PivotTo(CFrame.lookAt(spot, spot + out))
			npc:SetAttribute("Role", "GateGuard")
			npc:SetAttribute("Island", island.id)
			CollectionService:AddTag(npc, "NPC")
			pcall(MF.Billboard, npc.PrimaryPart, cfg.guard.name, cfg.name, Color3.fromRGB(200, 220, 255), 5.5)
			npc.Parent = m
			table.insert(g.guards, npc)
		end
	end
	return true
end

local function barred(player, g, night)
	local faction = g.cfg.faction
	local bounty = player:GetAttribute("Bounty") or 0
	return LW.GateBarred({
		night = night,
		wanted = bounty >= ((GameConfig.PvPOpen and GameConfig.PvPOpen.ForceBounty) or 20000),
		tier = player:GetAttribute("RepTier_" .. faction) or 0,
		member = player:GetAttribute("Faction") == faction,
		hunted = R.HuntService ~= nil and R.HuntService.HuntedBy(player, faction),
	})
end

local function shout(g, text)
	local guard = g.guards[math.random(math.max(1, #g.guards))]
	if guard and text then
		Net.FX("CrewSay", { model = guard, text = text, seconds = 5 }, g.pos, 90)
	end
end

local function pickLine(list)
	return list[math.random(#list)]
end

local function step(g, now, night)
	g.model:SetAttribute("Night", night or nil)
	local half = g.width / 2 + G.Lane
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		local why = barred(pl, g, night)
		local key = "Gate_" .. g.cfg.id
		if pl:GetAttribute(key) ~= why then
			pl:SetAttribute(key, why)
		end
		if root then
			local d = root.Position - g.pos
			local lx, lz = d:Dot(g.right), d:Dot(g.out)
			local near = math.abs(lx) <= half + 30 and math.abs(lz) <= 60 and math.abs(d.Y) <= 40
			local last = g.side[pl]
			if near then
				g.side[pl] = lz
				if why and last and last > 0.5 and lz < -0.5 and math.abs(lx) <= half then
					-- crossed in through the gateway while barred: back outside
					pcall(R.MoveGuard.Grace, pl, 2)
					local back = g.pos + g.out * G.Push + g.right * math.clamp(lx, -g.width / 2, g.width / 2)
					root.CFrame = CFrame.lookAt(back + Vector3.new(0, 3, 0), back + Vector3.new(0, 3, 0) + g.out)
					root.AssemblyLinearVelocity = Vector3.zero
					g.side[pl] = G.Push
					R.PlayerService.Notify(pl, LW.GateLines.push, "bad")
					shout(g, pickLine(LW.GateLines[why] or LW.GateLines.night))
					g.shoutAt[pl] = now
				elseif why and lz > 0 and lz <= G.Shout and math.abs(lx) <= half + 10 then
					if now - (g.shoutAt[pl] or -1e9) >= G.ShoutEvery then
						g.shoutAt[pl] = now
						shout(g, pickLine(LW.GateLines[why] or LW.GateLines.night))
					end
				elseif not why and night and lz > 0 and lz <= G.Near and math.abs(lx) <= half then
					if now - (g.greetAt[pl] or -1e9) >= 120 then
						g.greetAt[pl] = now
						shout(g, pickLine(LW.GateLines.open))
					end
				end
			else
				g.side[pl] = nil
			end
		end
	end
end

function TG.Start()
	folder = Instance.new("Folder")
	folder.Name = "TownGates"
	folder.Parent = workspace
	for _, cfg in ipairs(LW.Gates) do
		local island = Islands.ById[cfg.island]
		if island then
			table.insert(gates, { cfg = cfg, island = island, guards = {}, side = {}, shoutAt = {}, greetAt = {} })
		else
			warn("[TownGateService] unknown island", cfg.island)
		end
	end
	Players.PlayerRemoving:Connect(function(pl)
		for _, g in ipairs(gates) do
			g.side[pl], g.shoutAt[pl], g.greetAt[pl] = nil, nil, nil
		end
	end)
	-- after the map is dressed (AssetService swaps props at start), like CoastBatteryService
	task.delay(3, function()
		for _, g in ipairs(gates) do
			local ok, res = pcall(build, g)
			if not ok or not res then
				warn("[TownGateService] build", g.cfg.id, res)
				g.dead = true
			end
		end
		while true do
			task.wait(G.Check)
			local now = os.clock()
			local night = DayClock.IsNight()
			local force = workspace:GetAttribute("GateNightTest") -- Studio test: true / false forces the night watch on / off
			if type(force) == "boolean" then
				night = force
			end
			for _, g in ipairs(gates) do
				if not g.dead and g.model then
					local ok, err = pcall(step, g, now, night)
					if not ok then
						warn("[TownGateService] step", g.cfg.id, err)
					end
				end
			end
		end
	end)
end

return TG
