-- BossService: timed MVP bosses per island, server-wide announcements, spawn board
-- 0.1.349-remake (owner): while a boss is down, a RESPAWN BOARD stands at its spawn spot: a faded ghost of the boss,
-- its name + "Respawns in: mm:ss" (client Controllers/BossBoards counts down from the model's NextSpawn attribute) and
-- an E prompt "Respawn Boss" that buys the Store "Boss Respawn" for THIS boss (StoreService, data.boss = island id).
-- Sea bosses with no arena (Bay Serpent: sea = true, buoys + sign removed v0.25.113) get no board.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Shared = ReplicatedStorage.Shared
local Islands = require(Shared.Config.Islands)
local Monsters = require(Shared.Config.Monsters)
local Net = require(Shared.Modules.Net)
local ModelFactory = require(script.Parent.Parent.World.ModelFactory)

local Boss = {}
local R
local state = {} -- islandId -> { alive=bool, nextSpawn=os.time, board=Model? }
local islandById = {}
local boardFolder

local GHOST_HEIGHT = 9 -- studs: the faded boss statue is scaled down to this
local GHOST_TINT = Color3.fromRGB(170, 200, 255)

function Boss.Init(registry)
	R = registry
end

local function spotOf(island)
	local b = island.boss
	return island.x + b.offset.X, (island.z or 0) + b.offset.Y
end

-- a faded, anchored, non-colliding copy of the boss model, scaled to GHOST_HEIGHT, standing on `ground`
local function makeGhost(def, ground)
	local ok, m = pcall(ModelFactory.Monster, def)
	if not ok or not m then
		return nil
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("Humanoid") or d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BillboardGui") or d:IsA("Sound")
			or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("ProximityPrompt") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			d.Massless = true
			if d.Transparency < 1 then
				d.Transparency = 0.55 + d.Transparency * 0.45
			end
			d.Color = d.Color:Lerp(GHOST_TINT, 0.35)
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.Transparency = 0.6 + d.Transparency * 0.4
		end
	end
	m.Name = "Ghost"
	local _, size = m:GetBoundingBox()
	local h = math.max(size.Y, size.X * 0.6, size.Z * 0.6)
	if h > GHOST_HEIGHT then
		m:ScaleTo(m:GetScale() * GHOST_HEIGHT / h)
	end
	local cf, sz = m:GetBoundingBox()
	local move = Vector3.new(ground.X - cf.Position.X, ground.Y - (cf.Position.Y - sz.Y / 2), ground.Z - cf.Position.Z)
	m:PivotTo(CFrame.new(move) * m:GetPivot())
	return m, sz.Y
end

local function hideBoard(island)
	local st = state[island.id]
	if st and st.board then
		st.board:Destroy()
		st.board = nil
	end
end

local function showBoard(island)
	local b = island.boss
	local st = state[island.id]
	if not st or st.alive or b.sea then
		return
	end
	if st.board and st.board.Parent then
		st.board:SetAttribute("NextSpawn", st.nextSpawn)
		return
	end
	local def = Monsters[b.id]
	local x, z = spotOf(island)
	local ground = R.MonsterService.GroundAt(x, z, b.indoorY)
	local board = Instance.new("Model")
	board.Name = "BossRespawn_" .. island.id
	board:SetAttribute("Island", island.id)
	board:SetAttribute("BossName", def.name)
	board:SetAttribute("Level", def.level)
	board:SetAttribute("NextSpawn", st.nextSpawn)
	local ghost, gh = makeGhost(def, ground)
	if ghost then
		ghost.Parent = board
	end
	-- the prompt sits on an invisible part at the ghost's feet (the client hangs the countdown label above the ghost)
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Anchored = true
	base.CanCollide = false
	base.CanQuery = false
	base.CanTouch = false
	base.Transparency = 1
	base.Size = Vector3.new(4, 1, 4)
	base.CFrame = CFrame.new(ground + Vector3.new(0, 2.5, 0))
	base:SetAttribute("GhostHeight", gh or GHOST_HEIGHT)
	base.Parent = board
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RespawnPrompt"
	prompt.ActionText = "Respawn Boss"
	prompt.ObjectText = def.name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("BossRespawn", island.id)
	prompt.Parent = base
	board.PrimaryPart = base
	board.Parent = boardFolder
	CollectionService:AddTag(board, "BossRespawnBoard")
	st.board = board
end

local function setNext(island, t)
	local st = state[island.id]
	st.nextSpawn = t
	if st.board then
		st.board:SetAttribute("NextSpawn", t)
	end
end

local function spawnBoss(island)
	local b = island.boss
	local def = Monsters[b.id]
	local x, z = island.x + b.offset.X, (island.z or 0) + b.offset.Y
	-- sea bosses lie under the water at their spot until a ship comes near (MonsterService seaStep)
	local pos = b.sea and Vector3.new(x, -30, z) or R.MonsterService.GroundAt(x, z, b.indoorY) -- indoorY: cast from under the roof of its building (v0.25.146)
	local st = state[island.id]
	st.alive = true
	hideBoard(island)
	R.MonsterService.Spawn(b.id, pos, {
		zone = { center = pos, radius = b.sea and (b.wakeRadius or 150) or ((b.arenaRadius or 42) - 8) },
		seaBoss = b.sea == true,
		noRespawn = true,
		onDeath = function()
			st.alive = false
			st.nextSpawn = os.time() + b.respawn
			local ok, err = pcall(showBoard, island)
			if not ok then
				warn("[BossService] board " .. island.id .. ": " .. tostring(err))
			end
			Boss.Broadcast()
		end,
	})
	Net.PushAll("Announce", { text = "⚠️ BOSS " .. def.name .. " Lv." .. def.level .. " has appeared at " .. island.name .. "!", kind = "boss" })
	Boss.Broadcast()
end

function Boss.Broadcast()
	local list = {}
	for _, island in ipairs(Islands.List) do
		local st = state[island.id]
		if st then
			local def = Monsters[island.boss.id]
			table.insert(list, { island = island.name, name = def.name, level = def.level, alive = st.alive, nextSpawn = st.nextSpawn })
		end
	end
	Net.PushAll("BossBoard", { list = list, serverTime = os.time() })
end

-- Store "Boss Respawn" (v0.24.0): every defeated boss on this server comes back within a few seconds
function Boss.RespawnAllNow()
	local n = 0
	local now = os.time()
	for _, island in ipairs(Islands.List) do
		local st = state[island.id]
		if st and not st.alive then
			setNext(island, now)
			n += 1
		end
	end
	return n
end

-- 0.1.349-remake: the respawn board's prompt buys Boss Respawn for ONE boss. Brings it back right now; false when
-- that boss is unknown or already up (the Store keeps the purchase as a token then)
function Boss.RespawnNow(islandId)
	local island = islandById[islandId or ""]
	local st = island and state[island.id]
	if not st or st.alive then
		return false
	end
	setNext(island, os.time())
	local ok, err = pcall(spawnBoss, island)
	if not ok then
		-- the 5 s spawn loop retries (nextSpawn = now)
		st.alive = false
		warn("[BossService] respawn " .. island.id .. " failed: " .. tostring(err))
	end
	return true
end

-- is this island boss down right now (respawn board up)? nil = no boss on that island
function Boss.IsDown(islandId)
	local st = state[islandId or ""]
	if not st then
		return nil
	end
	return st.alive == false
end

function Boss.NameOf(islandId)
	local island = islandById[islandId or ""]
	local def = island and Monsters[island.boss.id]
	return def and def.name or "the boss"
end

-- 0.1.129 council: raise one fallen boss now (random). Returns its island id + name, or nil + why
function Boss.CallNow()
	local down = {}
	for _, island in ipairs(Islands.List) do
		local st = state[island.id]
		if st and not st.alive then
			table.insert(down, island)
		end
	end
	if #down == 0 then
		return nil, "every island boss is already out"
	end
	local island = down[math.random(#down)]
	spawnBoss(island)
	return island.id, island.name
end

function Boss.IsAlive(islandId)
	local st = state[islandId or ""]
	return st ~= nil and st.alive == true
end

-- how many bosses are down right now (the Store refuses Boss Respawn at 0)
function Boss.DownCount()
	local n = 0
	for _, st in pairs(state) do
		if not st.alive then
			n += 1
		end
	end
	return n
end

function Boss.Start()
	boardFolder = Instance.new("Folder")
	boardFolder.Name = "BossRespawnBoards"
	boardFolder.Parent = workspace
	for _, island in ipairs(Islands.List) do
		if island.boss then
			islandById[island.id] = island
			-- On server start, bosses spawn after 1-3 minutes (their boards show the wait)
			state[island.id] = { alive = false, nextSpawn = os.time() + 60 + island.index * 20 }
			task.defer(function()
				local ok, err = pcall(showBoard, island)
				if not ok then
					warn("[BossService] board " .. island.id .. ": " .. tostring(err))
				end
			end)
		end
	end
	Net.Handle("GetBossBoard", function()
		Boss.Broadcast()
		return true
	end, 2)
	task.spawn(function()
		while true do
			task.wait(5)
			local now = os.time()
			for _, island in ipairs(Islands.List) do
				local st = state[island.id]
				if st and not st.alive and now >= st.nextSpawn then
					spawnBoss(island)
				end
			end
		end
	end)
end

return Boss
