-- ShipLifeService (R6 L5, 0.1.298-remake, docs/Plan-LivingWorld.md): life aboard ships. Numbers + lines:
-- Config/LivingWorld (Shanty, Chatter, Talk, NpcTalk). ShipService calls in from its 1 s slowTick:
--   ShantyMorale(ship, now, morale, aboard) from moraleTick (at sea): starts a song when the crew can sing, returns
--     the morale to add this second while a song plays (nil = no song: the normal drain runs)
--   Tick(ship, now, aboard) from slowTick: crew chatter on player ships, NPC crews shouting near player ships
--   Shout(ship, text) one bubble from one of an NPC ship's crew (ShipService npcThink: "coming to help")
-- Clients draw it all (Controllers/ShipLife): FX "Shanty" { model, root, song, seconds, leader, singers, instrument }
-- (music on the ship + lyric bubbles), FX "CrewSay" { model, text, seconds } (a speech bubble over a sailor).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local SeaZones = require(Shared.Modules.SeaZones)
local DayClock = require(Shared.Modules.DayClock)
local LW = require(Shared.Config.LivingWorld)

local SL = {}
local R

local SH, CH = LW.Shanty, LW.Chatter
local songs = {} -- ship -> { untilT, song }
local talk = {} -- ship -> next talk time (os.clock)

function SL.Init(registry)
	R = registry
end

local function flat(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function pick(list)
	return list[math.random(#list)]
end

-- the recruit figures standing on a player's ship: { { model, rec } }
local function figures(ship)
	local out = {}
	local folder = ship.model and ship.model:FindFirstChild("Recruits")
	if not folder then
		return out
	end
	local bySeed = {}
	for _, r in ipairs(ship.recruitsAboard or {}) do
		bySeed[r.seed] = r
	end
	for _, fig in ipairs(folder:GetChildren()) do
		local r = bySeed[fig:GetAttribute("CrewSeed")]
		if r and fig.PrimaryPart then
			table.insert(out, { model = fig, rec = r })
		end
	end
	return out
end

-- the live crew figures of an NPC ship
local function npcCrew(ship)
	local out = {}
	for _, c in ipairs(ship.crew or {}) do
		local m = c.mob
		if m and not m.dead and m.model and m.model.Parent then
			table.insert(out, m.model)
		end
	end
	return out
end

local function say(model, text, pos)
	if model and text then
		Net.FX("CrewSay", { model = model, text = text, seconds = CH.Seconds }, pos, CH.Range)
	end
end

local function fill(text, captain, mate)
	local function lit(v)
		return (string.gsub(v, "%%", "%%%%"))
	end
	text = string.gsub(text, "{captain}", lit(captain or "Captain"))
	text = string.gsub(text, "{mate}", lit(mate or "mate"))
	return text
end

function SL.Singing(ship, now)
	local s = songs[ship]
	return s ~= nil and now < s.untilT
end

-- ===== 3. Shanty =====
function SL.ShantyMorale(ship, now, m, aboard)
	if ship.npc or ship.test or ship.sinking then
		return nil
	end
	local s = songs[ship]
	if s and now < s.untilT then
		return SH.PerSecond
	end
	songs[ship] = nil
	ship.shantyAt = ship.shantyAt or now
	local crew, cooks = ship.crewN or 0, ship.cooks or 0
	if (crew < SH.NeedCrew and cooks < SH.NeedCook) or m >= SH.Below or now - ship.shantyAt < SH.Every
		or now - (ship.lastHitAt or -1e9) < SH.CalmAfterHit then
		return nil
	end
	local figs = figures(ship)
	if #figs == 0 then
		return nil
	end
	ship.shantyAt = now
	-- the leader: a Cook plays the fiddle; else whoever has an instrument by trade; else the first sailor
	local leader = figs[1]
	for _, f in ipairs(figs) do
		if f.rec.prof == "Cook" then
			leader = f
			break
		end
	end
	local instrument = SH.Instruments[leader.rec.prof] or "voice"
	local songIx = math.random(#SH.Songs)
	local song = SH.Songs[songIx]
	songs[ship] = { untilT = now + SH.Seconds, song = songIx }
	local gain = SH.Gain + (leader.rec.prof == "Cook" and SH.CookGain or 0)
	local singers = {}
	for _, f in ipairs(figs) do
		table.insert(singers, f.model)
	end
	Net.FX("Shanty", {
		model = ship.model, root = ship.root, song = songIx, seconds = SH.Seconds,
		leader = leader.model, singers = singers, instrument = instrument,
	}, ship.root.Position, SH.Range + 200)
	local how = instrument == "voice" and "" or (" on the " .. instrument)
	for _, pl in ipairs(aboard or {}) do
		R.PlayerService.Notify(pl, "♪ " .. leader.rec.name .. " strikes up '" .. song.name .. "'" .. how .. "! (+" .. gain .. " morale)", "good")
	end
	return gain
end

-- ===== 4. Chatter =====
local function enemyNear(ship, pos)
	local list = R.ShipService.List()
	for _, s in pairs(list) do
		if s ~= ship and s.npc and not s.sinking and s.root and s.target == ship and flat(s.root.Position, pos) <= CH.EnemyRange then
			return true
		end
	end
	return false
end

local function playerShipNear(ship, pos, dist)
	for _, s in pairs(R.ShipService.List()) do
		if s ~= ship and s.owner and s.root and not s.sinking and flat(s.root.Position, pos) <= dist then
			return true
		end
	end
	return false
end

local function anyoneNear(pos, dist)
	for _, pl in ipairs(Players:GetPlayers()) do
		local root = R.PlayerService.Root(pl)
		if root and flat(root.Position, pos) <= dist then
			return true
		end
	end
	return false
end

local function exchange(pos, a, b, line, captain)
	local mateA = b and b.name or nil
	say(a.model, fill(line[1], captain, mateA), pos)
	if line[2] and b then
		task.delay(CH.Reply, function()
			if b.model and b.model.Parent then
				say(b.model, fill(line[2], captain, a.name), pos)
			end
		end)
	end
end

local function playerTalk(ship, aboard)
	local figs = figures(ship)
	if #figs == 0 or #(aboard or {}) == 0 then
		return
	end
	local pos = ship.root.Position
	local isl, d = SeaZones.NearestIsland(pos)
	local topic = LW.Topic({
		enemy = enemyNear(ship, pos),
		hpShare = ship.maxHp and ship.maxHp > 0 and ship.hp / ship.maxHp or 1,
		storm = ship.stormK or 0,
		morale = ship.morale,
		nearLand = isl ~= nil and d <= isl.radius + 260,
		night = DayClock.IsNight(),
	}, math.random())
	local lines = LW.Talk[topic]
	-- a talk between two needs two sailors: with one, only lines without a reply (or the first half)
	local a = table.remove(figs, math.random(#figs))
	local b = #figs > 0 and figs[math.random(#figs)] or nil
	local line = pick(lines)
	if line[2] and not b then
		for _ = 1, 4 do
			line = pick(lines)
			if not line[2] then
				break
			end
		end
	end
	local captain = ship.owner and ship.owner.DisplayName
	exchange(pos, { model = a.model, name = a.rec.name }, b and { model = b.model, name = b.rec.name } or nil, line, captain)
end

local function npcTalk(ship)
	local crew = npcCrew(ship)
	if #crew == 0 then
		return
	end
	local set = LW.NpcTalk[ship.npc.faction] or LW.NpcTalk.Pirate
	local lines = ship.target and set.Battle or set.Idle
	local line = pick(lines)
	local pos = ship.root.Position
	local a = table.remove(crew, math.random(#crew))
	local b = #crew > 0 and crew[math.random(#crew)] or nil
	exchange(pos, { model = a }, b and { model = b } or nil, line, nil)
end

function SL.Tick(ship, now, aboard)
	if ship.sinking or ship.test or not ship.root then
		return
	end
	local due = talk[ship]
	if not due then
		local first = ship.npc and CH.Npc.Every or CH.First
		talk[ship] = now + math.random(first[1], first[2])
		return
	end
	if now < due then
		return
	end
	local every = ship.npc and CH.Npc.Every or CH.Every
	talk[ship] = now + math.random(every[1], every[2])
	if SL.Singing(ship, now) then
		return
	end
	if ship.npc then
		if ship.yielded or ship.leaving then
			return
		end
		local pos = ship.root.Position
		if playerShipNear(ship, pos, CH.Npc.Near) or anyoneNear(pos, CH.Npc.Near) then
			npcTalk(ship)
		end
	elseif ship.owner then
		playerTalk(ship, aboard)
	end
end

-- one shouted line from an NPC ship's crew (or the ship itself when nobody is on deck)
function SL.Shout(ship, text)
	if not (ship and ship.root and text) then
		return
	end
	local crew = ship.npc and npcCrew(ship) or {}
	if #crew > 0 then
		say(crew[math.random(#crew)], text, ship.root.Position)
	end
end

function SL.Start()
	-- forget ships that are gone (ShipService drops them from its list)
	task.spawn(function()
		while true do
			task.wait(30)
			local live = {}
			for _, s in pairs(R.ShipService.List()) do
				live[s] = true
			end
			for s in pairs(songs) do
				if not live[s] then
					songs[s] = nil
				end
			end
			for s in pairs(talk) do
				if not live[s] then
					talk[s] = nil
				end
			end
		end
	end)
end

return SL
