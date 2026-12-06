-- CouncilService (0.1.129-remake, docs/Plan-Council.md, names in Config/Council):
--  * The Tidecrown Sovereign = the game's owner (Council.SovereignId; every player in Studio unless they hold a seat).
--    Masked by default (a normal player). Unmasked: dark-gold aura + floating voxel crown + the ruler's title on the
--    nameplate; the first unmask in Sovereign.ceremonyGap seconds darkens every client's sky (reliable FX SovereignRise)
--    and announces "... walks among you." The ruler grants / revokes Elder seats and reads the log.
--  * The Elder Tides = five seats held by friends, granted in game (never hard-coded ids). Seats live in the global
--    DataStore Council.Store (key "seats"), cached here: loaded at start, every Council.Refresh s, and at once when
--    another server publishes a change (MessagingService). Robed (own toggle, no ceremony): seat title + seat aura.
--  * Limited powers, checked here on every request, rate-limited and logged (key "log", last Council.LogKeep):
--    announce (filtered, 1 / 5 min), call a whitelisted world event (1 / 30 min, none may be running), grant a
--    whitelisted Special title. Never items, money, Gems, EXP, stats, kicks or bans.
-- One request: Net "Council" { op = "state" | "mask" | "announce" | "event" | "grant" | "seat" | "info", ... }.
-- Own state reaches only its owner (Push "Council"), so nobody learns who sits on the council until they robe.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local C = require(Shared.Config.Council)
local TitlesCfg = require(Shared.Config.Titles)
local Textures = require(Shared.Config.Textures)
local Islands = require(Shared.Config.Islands)
local Net = require(Shared.Modules.Net)

local CS = {}
local R
local STORE = C.Store .. (RunService:IsStudio() and "_studio" or "")
local TOPIC = C.Store
local store
local seats = {} -- seatId -> { u = userId, n = name, t = os.time() }
local seatOfUser = {} -- userId -> seatId
local shown = {} -- player -> true while unmasked (ruler) / robed (Elder)
local cool = {} -- userId -> { ann = os.clock, ev = os.clock, title = os.clock, mask = os.clock }
local lastCeremony = -math.huge
local calledBoss -- island id of the boss the council raised (an event "runs" while it lives)
local memLog = {} -- this server's copy (also the whole log when the store is not reachable, e.g. Studio)

local function getStore()
	if not store then
		local ok, s = pcall(DataStoreService.GetDataStore, DataStoreService, STORE)
		store = ok and s or nil
	end
	return store
end

-- ===== roles =====
function CS.SeatOf(player)
	return seatOfUser[player.UserId]
end

-- "sovereign" | "elder" | nil. In Studio every player without a seat is the ruler (tests); a seated test player is an Elder
function CS.Role(player)
	if player.UserId == C.SovereignId then
		return "sovereign"
	elseif seatOfUser[player.UserId] then
		return "elder"
	elseif RunService:IsStudio() then
		return "sovereign"
	end
	return nil
end

function CS.IsShown(player)
	return shown[player] == true
end

-- the title on the nameplate while unmasked / robed (TitleService.SetAttributes), else nil
function CS.TitleOverride(player)
	if not shown[player] then
		return nil
	end
	local role = CS.Role(player)
	local id = role == "sovereign" and C.SovereignTitleId or (role == "elder" and C.SeatTitleId(seatOfUser[player.UserId]))
	return id and TitlesCfg.ById[id] or nil
end

local function remaining(player, key, cd)
	local c = cool[player.UserId]
	local at = c and c[key]
	return at and math.max(0, math.ceil(cd - (os.clock() - at))) or 0
end

local function stamp(player, key)
	cool[player.UserId] = cool[player.UserId] or {}
	cool[player.UserId][key] = os.clock()
end

local function pushState(player)
	local role = CS.Role(player)
	Net.Push(player, "Council", {
		role = role,
		seat = seatOfUser[player.UserId],
		shown = shown[player] == true,
		ann = role == "elder" and remaining(player, "ann", C.Announce.cooldown) or 0,
		ev = role == "elder" and remaining(player, "ev", C.EventCooldown) or 0,
	})
end

-- ===== log =====
local function log(player, act, info)
	local role = CS.Role(player)
	local e = { t = os.time(), u = player.UserId, n = player.Name, r = role == "elder" and seatOfUser[player.UserId] or "Sovereign", a = act, i = string.sub(tostring(info or ""), 1, 120) }
	table.insert(memLog, e)
	while #memLog > C.LogKeep do
		table.remove(memLog, 1)
	end
	local s = getStore()
	if s then
		task.spawn(function()
			local ok, err = pcall(s.UpdateAsync, s, "log", function(old)
				old = type(old) == "table" and old or {}
				table.insert(old, e)
				while #old > C.LogKeep do
					table.remove(old, 1)
				end
				return old
			end)
			if not ok then
				warn("[Council] log: " .. tostring(err))
			end
		end)
	end
end

-- ===== looks: aura + floating crown (server-built, so every client sees them) =====
local function clearLook(char)
	for _, d in ipairs(char:GetDescendants()) do
		if d:GetAttribute("CouncilLook") then
			d:Destroy()
		end
	end
end

local function emitter(parent, props)
	local p = Instance.new("ParticleEmitter")
	p:SetAttribute("CouncilLook", true)
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function aura(root, color, sovereign)
	local white = Color3.new(1, 1, 1)
	emitter(root, {
		Name = "CouncilAura", Texture = Textures.px_sparkle or Textures.sparkle, LightEmission = 0.7,
		Color = ColorSequence.new(color:Lerp(white, 0.35), color), Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(1.2, 2), Rate = sovereign and 16 or 9, Speed = NumberRange.new(1.2, 2.6),
		SpreadAngle = Vector2.new(30, 30), Acceleration = Vector3.new(0, 1.6, 0), EmissionDirection = Enum.NormalId.Top,
		Shape = Enum.ParticleEmitterShape.Cylinder, ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward, LockedToPart = false,
	})
	emitter(root, {
		Name = "CouncilMist", Texture = Textures.px_smoke or Textures.smoke, LightEmission = sovereign and 0 or 0.2,
		Color = ColorSequence.new(sovereign and Color3.fromRGB(46, 34, 10) or color:Lerp(Color3.new(0, 0, 0), 0.3), color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 2.8) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(1.4, 2.2), Rate = sovereign and 7 or 3, Speed = NumberRange.new(0.4, 1),
		Acceleration = Vector3.new(0, 1, 0), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-30, 30),
		EmissionDirection = Enum.NormalId.Top, Shape = Enum.ParticleEmitterShape.Cylinder,
	})
	if sovereign then
		local light = Instance.new("PointLight")
		light:SetAttribute("CouncilLook", true)
		light.Color, light.Brightness, light.Range = color, 1.2, 10
		light.Parent = root
	end
end

-- voxel crown: a square gold band, points on the corners and sides (taller in the middle), a sea-glass gem in front,
-- floating a stud above the head and welded to it
local function crown(char, color)
	local head = char:FindFirstChild("VoxelHead") or char:FindFirstChild("Head")
	if not head then
		return
	end
	local model = Instance.new("Model")
	model.Name = "CouncilCrown"
	model:SetAttribute("CouncilLook", true)
	local base = head.CFrame * CFrame.new(0, head.Size.Y / 2 + 1.05, 0)
	local gold = color:Lerp(Color3.fromRGB(255, 220, 110), 0.45)
	local function block(size, offset, c, neon)
		local p = Instance.new("Part")
		p.Size = size
		p.CFrame = base * CFrame.new(offset)
		p.Color = c
		p.Material = neon and Enum.Material.Neon or Enum.Material.SmoothPlastic
		p.Reflectance = neon and 0 or 0.15
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.CastShadow = false, false, false, false, true, false
		p.Parent = model
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = head, p
		w.Parent = p
		return p
	end
	local s, h = 1.5, 0.32 -- band width, band height
	block(Vector3.new(s, h, 0.2), Vector3.new(0, 0, -s / 2), gold)
	block(Vector3.new(s, h, 0.2), Vector3.new(0, 0, s / 2), gold)
	block(Vector3.new(0.2, h, s), Vector3.new(-s / 2, 0, 0), gold)
	block(Vector3.new(0.2, h, s), Vector3.new(s / 2, 0, 0), gold)
	for _, cx in ipairs({ -1, 1 }) do
		for _, cz in ipairs({ -1, 1 }) do
			block(Vector3.new(0.24, 0.34, 0.24), Vector3.new(cx * s / 2, h / 2 + 0.17, cz * s / 2), gold)
		end
	end
	for _, o in ipairs({ Vector3.new(0, 0, -s / 2), Vector3.new(0, 0, s / 2), Vector3.new(-s / 2, 0, 0), Vector3.new(s / 2, 0, 0) }) do
		block(Vector3.new(0.24, 0.56, 0.24), o + Vector3.new(0, h / 2 + 0.28, 0), gold)
		block(Vector3.new(0.14, 0.14, 0.14), o + Vector3.new(0, h / 2 + 0.63, 0), Color3.fromRGB(255, 240, 180), true)
	end
	block(Vector3.new(0.3, 0.22, 0.12), Vector3.new(0, 0, -s / 2 - 0.1), Color3.fromRGB(40, 210, 196), true) -- the gem faces forward (-Z)
	model.Parent = char
end

function CS.Dress(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	clearLook(char)
	if not shown[player] then
		return
	end
	local role = CS.Role(player)
	if role == "sovereign" then
		aura(root, C.Sovereign.color, true)
		crown(char, C.Sovereign.color)
	elseif role == "elder" then
		local seat = C.SeatById[seatOfUser[player.UserId]]
		if seat then
			aura(root, seat.color, false)
		end
	end
end

local function retitle(player)
	local p = R.PlayerService.Profile(player)
	if p then
		R.TitleService.SetAttributes(player, p)
	end
end

-- ===== seats =====
local function applySeats(new)
	local clean = {}
	for id, e in pairs(type(new) == "table" and new or {}) do
		if C.SeatById[id] and type(e) == "table" and type(e.u) == "number" then
			clean[id] = { u = e.u, n = tostring(e.n or "?"), t = tonumber(e.t) or 0 }
		end
	end
	seats = clean
	local before = seatOfUser
	seatOfUser = {}
	for id, e in pairs(seats) do
		seatOfUser[e.u] = id
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if before[pl.UserId] ~= seatOfUser[pl.UserId] then
			if not seatOfUser[pl.UserId] and pl.UserId ~= C.SovereignId then
				shown[pl] = nil -- lost the seat: the robe comes off
			end
			CS.Dress(pl)
			retitle(pl)
			pushState(pl)
		end
	end
end

local function loadSeats()
	local s = getStore()
	if not s then
		return
	end
	local ok, data = pcall(s.GetAsync, s, "seats")
	if ok then
		applySeats(data)
	end
end

-- change the seats on the store's fresh copy (fn mutates it), apply here, tell the other servers
local function changeSeats(fn)
	local s = getStore()
	local result
	if s then
		local ok = pcall(s.UpdateAsync, s, "seats", function(old)
			old = type(old) == "table" and old or {}
			fn(old)
			result = old
			return old
		end)
		if not ok then
			if RunService:IsStudio() then
				-- Studio without API access: keep it in this server's memory
				local copy = table.clone(seats)
				fn(copy)
				result = copy
			else
				return false, "The council records are out of reach: try again"
			end
		end
	else
		local copy = table.clone(seats)
		fn(copy)
		result = copy
	end
	applySeats(result)
	pcall(MessagingService.PublishAsync, MessagingService, TOPIC, "seats")
	return true
end

-- ===== powers =====
local function filtered(text, player)
	local ok, res = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat):GetNonChatStringForBroadcastAsync()
	end)
	return ok and res or nil
end

local function voice(player)
	if CS.Role(player) == "elder" then
		local seat = C.SeatById[seatOfUser[player.UserId]]
		return seat.icon .. " " .. seat.name, seat.color
	end
	return "👑 " .. C.Sovereign.title, C.Sovereign.color
end

local function runningEvent()
	if next(R.IslandEventService.Running()) then
		return "an island raid is already running"
	elseif R.SeaEventService.Current() then
		return "a sea event is already running"
	elseif R.VeteranService.TideActive() then
		return "the Red Tide is already up"
	elseif calledBoss and R.BossService.IsAlive(calledBoss) then
		return "the boss the council raised still lives"
	end
	return nil
end

-- the island the caller stands on, else the one with the most players on it
local function raidIsland(player)
	local root = R.PlayerService.Root(player)
	local here = root and R.AffinityService.IslandAt(root.Position)
	if here then
		return here
	end
	local count, best, bn = {}, nil, 0
	for _, pl in ipairs(Players:GetPlayers()) do
		local r = R.PlayerService.Root(pl)
		local id = r and R.AffinityService.IslandAt(r.Position)
		if id then
			count[id] = (count[id] or 0) + 1
			if count[id] > bn then
				best, bn = id, count[id]
			end
		end
	end
	return best
end

local function callEvent(player, id)
	if id == "IslandRaid" then
		local isl = raidIsland(player)
		if not isl then
			return false, "Nobody stands on an island"
		end
		local ev, why = R.IslandEventService.StartEvent(isl)
		if not ev then
			return false, why
		end
		local def = Islands.ById[isl]
		return true, ev.name .. " on " .. (def and def.name or isl)
	elseif id == "SeaEvent" then
		local ev = R.SeaEventService.Begin(nil)
		return ev ~= nil, ev and ev.name or "no sea event could start"
	elseif id == "FieldBoss" then
		local isl, name = R.BossService.CallNow()
		if not isl then
			return false, name
		end
		calledBoss = isl
		return true, "the boss of " .. name
	elseif id == "RedTide" then
		if not R.VeteranService.StartTide(nil) then
			return false, "the Red Tide is already up"
		end
		return true, "the Red Tide"
	end
	return false, "unknown event"
end

local grantable = {}
for _, id in ipairs(C.GrantTitles) do
	grantable[id] = true
end
for _, id in ipairs(C.Forbidden) do
	grantable[id] = nil
end
for _, s in ipairs(C.Seats) do
	grantable[C.SeatTitleId(s.id)] = nil
end

local function cleanName(v)
	if type(v) ~= "string" or #v > 40 then
		return nil
	end
	local n = string.gsub(string.gsub(v, "^%s*@?", ""), "%s+$", "")
	return n ~= "" and n or nil
end

local ops = {}

ops.state = function(player)
	pushState(player)
	return true
end

-- show / hide the role (ruler: unmask with the ceremony; Elder: robe)
ops.mask = function(player, data, role)
	if type(data.on) ~= "boolean" then
		return false, "bad request"
	end
	if remaining(player, "mask", 3) > 0 then
		return false, "Not so fast"
	end
	stamp(player, "mask")
	local was = shown[player] == true
	shown[player] = data.on or nil
	if was ~= data.on then
		CS.Dress(player)
		retitle(player)
		if role == "sovereign" then
			if data.on then
				if os.clock() - lastCeremony >= C.Sovereign.ceremonyGap then
					lastCeremony = os.clock()
					Net.FX("SovereignRise", { name = C.Sovereign.title, color = C.Sovereign.color })
					Net.PushAll("Announce", { text = "👑 " .. C.Sovereign.arrive, color = C.Sovereign.color, rarity = "Secret" })
				end
			else
				Net.PushAll("Announce", { text = "👑 " .. C.Sovereign.leave, color = C.Sovereign.color, rarity = "Secret" })
			end
		end
		log(player, data.on and (role == "sovereign" and "unmask" or "robe") or (role == "sovereign" and "mask" or "unrobe"), "")
	end
	pushState(player)
	return true, data.on and (role == "sovereign" and "Unmasked" or "Robed") or "Masked"
end

ops.announce = function(player, data, role)
	if type(data.text) ~= "string" then
		return false, "bad request"
	end
	local text = string.gsub(string.gsub(data.text, "[%c]", " "), "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	if #text == 0 or utf8.len(text) == nil or utf8.len(text) > C.Announce.maxLen then
		return false, "1 to " .. C.Announce.maxLen .. " characters"
	end
	if role == "elder" then
		local left = remaining(player, "ann", C.Announce.cooldown)
		if left > 0 then
			return false, "You can announce again in " .. left .. " s"
		end
	end
	local clean = filtered(text, player)
	if not clean then
		return false, "The message could not be checked: try again"
	end
	stamp(player, "ann")
	local who, color = voice(player)
	Net.PushAll("Announce", { text = who .. ": " .. clean, color = color, rarity = role == "elder" and C.Tier or "Secret" })
	log(player, "announce", clean)
	pushState(player)
	return true, "Announced"
end

ops.event = function(player, data, role)
	local e = type(data.id) == "string" and C.EventById[data.id]
	if not e then
		return false, "unknown event"
	end
	if e.sovereignOnly and role ~= "sovereign" then
		return false, "Only the Sovereign can call that"
	end
	if role == "elder" then
		local left = remaining(player, "ev", C.EventCooldown)
		if left > 0 then
			return false, "You can call another event in " .. math.ceil(left / 60) .. " min"
		end
		local why = runningEvent()
		if why then
			return false, "Not now: " .. why
		end
	end
	local ok, what = callEvent(player, e.id)
	if not ok then
		return false, what
	end
	stamp(player, "ev")
	local who, color = voice(player)
	Net.PushAll("Announce", { text = who .. " calls forth " .. what .. "!", color = color, rarity = role == "elder" and C.Tier or "Secret" })
	log(player, "event", e.id .. ": " .. what)
	pushState(player)
	return true, "Called: " .. what
end

ops.grant = function(player, data)
	local id = type(data.title) == "string" and data.title
	if not (id and grantable[id] and TitlesCfg.ById[id]) then
		return false, "That title can't be granted"
	end
	local name = cleanName(data.target)
	if not name then
		return false, "Type a player name"
	end
	if remaining(player, "title", C.TitleCooldown) > 0 then
		return false, "Wait a moment"
	end
	local target, err = R.GuildWarService.FindPlayer(name)
	if not target then
		return false, err
	end
	local p = R.PlayerService.Profile(target)
	if not p then
		return false, target.Name .. " is still loading"
	end
	if p.titles and p.titles[id] then
		return false, target.DisplayName .. " already has " .. TitlesCfg.ById[id].name
	end
	stamp(player, "title")
	R.TitleService.Grant(target, id)
	R.TitleService.SetAttributes(target, p)
	local who, color = voice(player)
	Net.PushAll("Announce", { text = who .. " names " .. target.DisplayName .. " \"" .. TitlesCfg.ById[id].name .. "\"", color = color, rarity = TitlesCfg.ById[id].tier })
	log(player, "title", id .. " -> " .. target.Name .. " (" .. target.UserId .. ")")
	return true, TitlesCfg.ById[id].name .. " -> " .. target.DisplayName
end

-- ruler only: grant (target + seat) or revoke (seat)
ops.seat = function(player, data, role)
	if role ~= "sovereign" then
		return false, "Only the Sovereign seats the council"
	end
	local seat = type(data.seat) == "string" and C.SeatById[data.seat]
	if not seat then
		return false, "Pick a seat"
	end
	if data.revoke == true then
		local had = seats[seat.id]
		if not had then
			return false, seat.name .. " is empty"
		end
		local ok, err = changeSeats(function(s)
			s[seat.id] = nil
		end)
		if not ok then
			return false, err
		end
		log(player, "revoke", seat.id .. " from " .. had.n .. " (" .. had.u .. ")")
		return true, seat.name .. " is empty now"
	end
	local name = cleanName(data.target)
	if not name then
		return false, "Type the player's name in the Target Player box"
	end
	local target, err = R.GuildWarService.FindPlayer(name)
	if not target then
		return false, err
	end
	if target.UserId == C.SovereignId then
		return false, "The Sovereign sits on no council seat"
	end
	local entry = { u = target.UserId, n = target.Name, t = os.time() }
	local ok, why = changeSeats(function(s)
		for id, e in pairs(s) do
			if type(e) == "table" and e.u == entry.u then
				s[id] = nil -- one seat each: moving seats
			end
		end
		s[seat.id] = entry
	end)
	if not ok then
		return false, why
	end
	log(player, "seat", seat.id .. " -> " .. target.Name .. " (" .. target.UserId .. ")")
	Net.Push(target, "Toast", { text = "You now hold a seat of " .. C.CouncilName .. ": " .. seat.name .. " (Settings -> Council)", kind = "good" })
	return true, seat.name .. " -> " .. target.DisplayName
end

-- ruler only: the seats and the log (store copy when reachable, else this server's)
ops.info = function(_player, data, role)
	if role ~= "sovereign" then
		return false, "no permission"
	end
	local list = memLog
	local s = getStore()
	if s then
		local ok, data2 = pcall(s.GetAsync, s, "log")
		if ok and type(data2) == "table" then
			list = data2
		end
	end
	local out = {}
	for i = #list, math.max(1, #list - (tonumber(data.n) and math.clamp(math.floor(data.n), 1, C.LogKeep) or 60) + 1), -1 do
		table.insert(out, list[i]) -- newest first
	end
	local seatList = {}
	for _, st in ipairs(C.Seats) do
		local e = seats[st.id]
		table.insert(seatList, { id = st.id, holder = e and e.n or nil, online = e and Players:GetPlayerByUserId(e.u) ~= nil or false })
	end
	return true, nil, { seats = seatList, log = out, total = #list }
end

function CS.Init(registry)
	R = registry
end

function CS.Start()
	Net.Handle("Council", function(player, data)
		if type(data) ~= "table" or type(data.op) ~= "string" or not ops[data.op] then
			return false, "bad request"
		end
		local role = CS.Role(player)
		if not role then
			return false, "no permission"
		end
		return ops[data.op](player, data, role)
	end, 0.5)

	local function joined(player)
		player.CharacterAdded:Connect(function()
			task.delay(2.5, function() -- after normalizeAvatar / VoxelAvatar built the head
				if player.Parent and shown[player] then
					CS.Dress(player)
				end
			end)
		end)
		task.delay(4, function()
			if player.Parent then
				pushState(player)
			end
		end)
	end
	Players.PlayerAdded:Connect(joined)
	for _, pl in ipairs(Players:GetPlayers()) do
		joined(pl)
	end
	Players.PlayerRemoving:Connect(function(pl)
		shown[pl] = nil
	end)
	pcall(function()
		MessagingService:SubscribeAsync(TOPIC, function()
			task.spawn(loadSeats)
		end)
	end)
	task.spawn(function()
		while true do
			loadSeats()
			task.wait(C.Refresh)
		end
	end)
end

return CS
