-- TokiService (v0.25.70): Toki = fighting spirit (Config/Toki, docs/Plan-Toki.md). First sea: Conqueror Toki only:
-- rolled once per character at 0.1% (new and old characters alike, when the slot loads) or granted by the developer.
-- p.toki = { rolled = true, Conqueror = { color = "#hex", advanced = false } }; attributes for clients: Toki = "Conqueror,..",
-- TokiColor_<Kind> = hex. Conqueror's Roar (skill T_ConquerorRoar, CombatService kind "Roar") cows anyone much weaker
-- by Power; monsters below Calm x your Power do not attack you on their own (MonsterService findAggroTarget).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Formulas = require(Shared.Modules.Formulas)
local TokiCfg = require(Shared.Config.Toki)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names

local TS = {}
local R

function TS.Init(registry)
	R = registry
end

local function ensure(p)
	if type(p.toki) ~= "table" then
		p.toki = {}
	end
	return p.toki
end

function TS.Has(p, kind)
	return p ~= nil and type(p.toki) == "table" and p.toki[kind] ~= nil
end

-- can this skill go on the bar (and be cast)? = you have its Toki
function TS.CanSlot(p, skillId)
	for _, s in ipairs(TokiCfg.Skills) do
		if s.id == skillId then
			return TS.Has(p, s.toki)
		end
	end
	return false
end

-- F9 Toki Mastery: this Toki's level (1 when you own it, 0 when you do not)
function TS.Level(p, kind)
	local e = p and type(p.toki) == "table" and p.toki[kind]
	if not e then
		return 0
	end
	return math.clamp(tonumber(e.lv) or 1, 1, TokiCfg.Mastery.Max)
end

-- a Toki skill's reach at this player's Mastery of that kind
function TS.Range(player, kind, base)
	local p = R.DataService.Get(player)
	return (base or 0) * TokiCfg.RangeMult(math.max(1, TS.Level(p, kind)))
end

function TS.SetAttributes(player, p)
	local list = {}
	for _, k in ipairs(TokiCfg.Kinds) do
		local e = type(p.toki) == "table" and p.toki[k.id]
		player:SetAttribute("TokiColor_" .. k.id, e and e.color or nil)
		player:SetAttribute("TokiLv_" .. k.id, e and TS.Level(p, k.id) or nil)
		player:SetAttribute("TokiExp_" .. k.id, e and math.floor(tonumber(e.exp) or 0) or nil)
		if e then
			table.insert(list, k.id)
		end
	end
	player:SetAttribute("Toki", #list > 0 and table.concat(list, ",") or nil)
end


-- ===== 0.1.271 (owner 8 Dec 2026): Armament / Observation are switches, Evasive is a dodge (Config/Toki Toggle, Evasive) =====
-- J / G switch them (client Controllers/TokiControls, phones UI/TokiBars), the server owns both bars:
--   Armament: the bar = seconds left on (Mastery stretches it); drains while on, refills while off; empty = off.
--   Observation: the bar = dodges (Mastery adds more); every blow it reads costs 1 (2 from a coated player), refills
--   while off. GuardService.Check asks TS.Sense before a blow lands.
-- Player attributes: TokiBar_<Kind> (0..1), TokiMax_<Kind> (seconds / dodges), TokiOn_<Kind>; character attributes
-- TokiArmament / TokiObservation (every client draws the coat / nobody else sees the aura), Evasive (learned),
-- EvasiveReadyAt (server time).
local Toggle = TokiCfg.Toggle
local EvasiveCfg = TokiCfg.Evasive
local SWITCHES = { "Armament", "Observation" }
local sw = {} -- player -> { Armament = { on, e }, Observation = { on, e }, pub = {}, lastSwitch = {}, evAt }

function TS.MaxBar(p, kind)
	local lv = math.max(1, TS.Level(p, kind))
	if kind == "Armament" then
		return TokiCfg.ArmamentSeconds(lv)
	end
	return TokiCfg.ObservationDodges(lv)
end

local function state(player)
	local s = sw[player]
	if not s then
		local p = R.DataService.Get(player)
		s = { pub = {}, lastSwitch = {}, evAt = -99 }
		for _, kind in ipairs(SWITCHES) do
			s[kind] = { on = false, e = p and TS.MaxBar(p, kind) or 0 }
		end
		sw[player] = s
	end
	return s
end

function TS.IsOn(player, kind)
	local s = player and sw[player]
	return s ~= nil and s[kind] ~= nil and s[kind].on == true
end

local function publish(player, kind, force)
	local s = sw[player]
	local p = s and R.DataService.Get(player)
	if not p then
		return
	end
	local b = s[kind]
	local has = TS.Has(p, kind)
	local max = has and TS.MaxBar(p, kind) or 0
	local q = max > 0 and math.floor(math.clamp(b.e / max, 0, 1) * 100 + 0.5) / 100 or nil
	if force or s.pub[kind] ~= q then
		s.pub[kind] = q
		player:SetAttribute("TokiBar_" .. kind, q)
	end
	player:SetAttribute("TokiMax_" .. kind, has and max or nil) -- (an unchanged value does not replicate again)
	player:SetAttribute("TokiOn_" .. kind, b.on or nil)
	local char = player.Character
	if char then
		char:SetAttribute("Toki" .. kind, b.on or nil)
	end
end

-- switch Armament / Observation on (want true), off (false) or over (nil)
function TS.Switch(player, kind, want, quiet)
	local p = R.DataService.Get(player)
	if (kind ~= "Armament" and kind ~= "Observation") or not p then
		return false
	end
	if not TS.Has(p, kind) then
		return false, "You do not have the " .. kind .. SN.Text(" Toki")
	end
	local s = state(player)
	local b = s[kind]
	if want == nil then
		want = not b.on
	end
	if want == b.on then
		return true
	end
	if want then
		local hum = R.PlayerService.Humanoid(player)
		if not hum or hum.Health <= 0 or R.KnockdownService.IsDowned(player) or player:GetAttribute("Cuffed") ~= nil then
			return false
		end
		local max = TS.MaxBar(p, kind)
		if kind == "Armament" and b.e < max * Toggle.Armament.MinOn then
			return false, SN.Text("Armament Toki is spent: let it rest")
		elseif kind == "Observation" and b.e < 1 then
			return false, SN.Text("Observation Toki is spent: let it rest")
		end
	end
	b.on = want
	publish(player, kind, true)
	local root = R.PlayerService.Root(player)
	if root and not quiet then
		Net.FX("TokiSwitch", { char = player.Character, kind = kind, on = want, color = p.toki[kind] and p.toki[kind].color }, root.Position, 250)
	end
	return true
end

-- Observation reads a blow about to land on `victim` (GuardService.Check): true = dodged, the bar pays for it.
-- attacker = the player throwing it (nil for monsters): a coated blow costs ArmamentCost
function TS.Sense(victim, attacker)
	local s = sw[victim]
	local b = s and s.Observation
	if not b or not b.on then
		return false
	end
	local cost = 1
	if typeof(attacker) == "Instance" and attacker:IsA("Player") and TS.IsOn(attacker, "Armament") then
		cost = Toggle.Observation.ArmamentCost
	end
	if b.e < cost then
		return false
	end
	b.e -= cost
	publish(victim, "Observation")
	local root = R.PlayerService.Root(victim)
	if root then
		local p = R.DataService.Get(victim)
		local e = p and type(p.toki) == "table" and p.toki.Observation
		Net.FX("Miss", { pos = root.Position + Vector3.new(0, 3, 0), text = "SENSED" }, root.Position, 150)
		Net.FX("TokiSense", { char = victim.Character, color = e and e.color }, root.Position, 200)
	end
	TS.Gain(victim, "Observation", TokiCfg.Mastery.Gain.ObservationDodge)
	return true
end

-- Evasive (Ctrl): learned or not (Dev tab for now)
function TS.HasEvasive(p)
	return p ~= nil and p.evasive == true
end
function TS.GrantEvasive(player, on)
	local p = R.DataService.Get(player)
	if not p then
		return false
	end
	p.evasive = on and true or nil
	player:SetAttribute("Evasive", on and true or nil)
	R.PlayerService.MarkDirty(player)
	return true
end

local function startSwitches()
	Net.Handle("TokiSwitch", function(player, data)
		local kind = type(data) == "table" and data.kind
		if kind ~= "Armament" and kind ~= "Observation" then
			return false
		end
		local s = state(player)
		local now = os.clock()
		if now - (s.lastSwitch[kind] or -99) < Toggle.SwitchCooldown then
			return false
		end
		s.lastSwitch[kind] = now
		local want = nil
		if type(data.on) == "boolean" then
			want = data.on
		end
		local ok, why = TS.Switch(player, kind, want)
		return ok, why, TS.IsOn(player, kind)
	end, 0.15)

	Net.Handle("Evasive", function(player, data)
		local p = R.DataService.Get(player)
		if not TS.HasEvasive(p) then
			return false, "You have not learned Evasive yet"
		end
		local s = state(player)
		local now = os.clock()
		if now - s.evAt < EvasiveCfg.Cooldown * 0.9 then
			return false
		end
		local root = R.PlayerService.Root(player)
		local hum = R.PlayerService.Humanoid(player)
		if not root or not hum or hum.Health <= 0 or R.KnockdownService.IsDowned(player) or player:GetAttribute("Cuffed") ~= nil then
			return false
		end
		local dir = type(data) == "table" and typeof(data.dir) == "Vector3" and Vector3.new(data.dir.X, 0, data.dir.Z) or Vector3.zero
		dir = dir.Magnitude > 0.01 and dir.Unit or -root.CFrame.LookVector
		s.evAt = now
		R.GuardService.OnEvasive(player, EvasiveCfg.IFrames + EvasiveCfg.Grace)
		player:SetAttribute("EvasiveReadyAt", workspace:GetServerTimeNow() + EvasiveCfg.Cooldown)
		Net.FX("Evasive", { char = player.Character, from = root.Position, dir = dir }, root.Position, 250)
		return true, EvasiveCfg.Cooldown
	end, 0.2)

	local function onChar(player, char)
		local s = sw[player]
		if s then
			for _, kind in ipairs(SWITCHES) do
				s[kind].on = false
				publish(player, kind, true)
			end
		end
		char:SetAttribute("TokiArmament", nil)
		char:SetAttribute("TokiObservation", nil)
	end
	local function hook(player)
		player.CharacterAdded:Connect(function(char)
			onChar(player, char)
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, pl in ipairs(Players:GetPlayers()) do
		hook(pl)
	end
	Players.PlayerRemoving:Connect(function(player)
		sw[player] = nil
	end)

	-- the bars: Armament drains while on and refills while off; Observation refills while off
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.1)
			local now = os.clock()
			local dt = math.min(0.5, now - last)
			last = now
			for player, s in pairs(sw) do
				local p = player.Parent and R.DataService.Get(player)
				if p then
					local hum = R.PlayerService.Humanoid(player)
					local dead = not hum or hum.Health <= 0
					for _, kind in ipairs(SWITCHES) do
						local b = s[kind]
						if TS.Has(p, kind) then
							local max = TS.MaxBar(p, kind)
							if b.on and dead then
								TS.Switch(player, kind, false, true)
							elseif kind == "Armament" then
								if b.on then
									b.e -= dt
									if b.e <= 0 then
										b.e = 0
										TS.Switch(player, kind, false)
										R.PlayerService.Notify(player, SN.Text("Armament Toki faded: it refills while off"), "bad")
									end
								else
									b.e = math.min(max, b.e + max / Toggle.Armament.Refill * dt)
								end
							elseif not b.on then
								b.e = math.min(max, b.e + dt / Toggle.Observation.RefillPer)
							end
							b.e = math.min(b.e, max)
							publish(player, kind)
						elseif b.on then
							b.on = false
							publish(player, kind, true)
						end
					end
				end
			end
		end
	end)
end

local function randomColor()
	return TokiCfg.Colors[math.random(1, #TokiCfg.Colors)]
end

-- give (or take away with kind = nil-like "none") a Toki; announce = the big moment for a 0.1% roll
function TS.Grant(player, kind, why)
	local p = R.DataService.Get(player)
	local def = TokiCfg.ById[kind]
	if not p or not def then
		return false
	end
	local t = ensure(p)
	if t[kind] then
		return false
	end
	t[kind] = { color = randomColor(), advanced = false, at = os.time(), why = why }
	TS.SetAttributes(player, p)
	if kind == "Armament" or kind == "Observation" then
		local b = state(player)[kind] -- 0.1.271: a fresh switch starts with a full bar
		b.on, b.e = false, TS.MaxBar(p, kind)
		publish(player, kind, true)
	end
	R.PlayerService.Recompute(player)
	R.PlayerService.MarkDirty(player)
	Net.Push(player, "Banner", { title = string.upper(def.name), subtitle = why == "born" and "You were born with the will of a ruler. One in a thousand." or "Your spirit awakens.", rarity = "Mythic" })
	if kind == "Conqueror" then
		Net.PushAll("Announce", { text = "👑 " .. player.DisplayName .. SN.Text(" carries the Conqueror Toki!"), rarity = "Mythic" })
	end
	return true
end

function TS.Remove(player, kind)
	local p = R.DataService.Get(player)
	if not p or type(p.toki) ~= "table" or not p.toki[kind] then
		return false
	end
	if sw[player] and sw[player][kind] then
		sw[player][kind].on = false -- 0.1.271
	end
	p.toki[kind] = nil
	TS.SetAttributes(player, p)
	if sw[player] and sw[player][kind] then
		publish(player, kind, true)
	end
	R.PlayerService.Recompute(player)
	R.PlayerService.MarkDirty(player)
	return true
end

-- F9: Toki Mastery EXP from using that Toki (Config/Toki Mastery.Gain); levels to Mastery.Max, each one more range
function TS.Gain(player, kind, amount)
	local p = R.DataService.Get(player)
	local e = p and type(p.toki) == "table" and p.toki[kind]
	if not e or not amount or amount <= 0 then
		return
	end
	local max = TokiCfg.Mastery.Max
	local lv = TS.Level(p, kind)
	if lv >= max then
		return
	end
	local exp = (tonumber(e.exp) or 0) + amount
	local up = false
	while lv < max and exp >= TokiCfg.NeedFor(lv) do
		exp -= TokiCfg.NeedFor(lv)
		lv += 1
		up = true
	end
	e.lv, e.exp = lv, lv >= max and 0 or exp
	TS.SetAttributes(player, p)
	R.PlayerService.MarkDirty(player)
	if up then
		local def = TokiCfg.ById[kind]
		R.PlayerService.Notify(player, string.format("%s Mastery %s! Range x%.2f", def and def.name or kind, lv >= max and "MAX" or ("Lv " .. lv), TokiCfg.RangeMult(lv)), "good")
	end
end

-- Armament (switched on, 0.1.271): one of your blows landed on a monster (MonsterService.Damage); at most one gain per ArmamentEvery s
local lastArm = setmetatable({}, { __mode = "k" })
function TS.OnHit(player)
	local p = player and R.DataService.Get(player)
	if not TS.Has(p, "Armament") or not TS.IsOn(player, "Armament") then
		return -- 0.1.271: only a coated blow trains it
	end
	local g = TokiCfg.Mastery.Gain
	local now = os.clock()
	if now - (lastArm[player] or 0) < g.ArmamentEvery then
		return
	end
	lastArm[player] = now
	TS.Gain(player, "Armament", g.ArmamentHit)
end

-- dev: set a Toki's Mastery level (Admin tokilv)
function TS.SetLevel(player, kind, lv)
	local p = R.DataService.Get(player)
	local e = p and type(p.toki) == "table" and p.toki[kind]
	if not e then
		return false
	end
	e.lv, e.exp = math.clamp(math.floor(lv), 1, TokiCfg.Mastery.Max), 0
	TS.SetAttributes(player, p)
	R.PlayerService.MarkDirty(player)
	return true
end

-- 0.1.265 (owner): recent Roars, for the clash: { who = player (nil for the dev test rival), char, pos, radius, color, t }
local recent = {}

-- two Conqueror Roars whose domes touch within Clash.Window seconds: the sky splits (TokiClash FX) and both rivals are
-- thrown apart when the domes meet
local function clashCheck(entry)
	local cfg = TokiCfg.Conqueror.Clash
	local now = os.clock()
	for i = #recent, 1, -1 do
		local o = recent[i]
		if now - o.t > cfg.Window or not (o.char and o.char.Parent) then
			table.remove(recent, i)
		elseif o ~= entry and not o.used and o.char ~= entry.char and (o.pos - entry.pos).Magnitude <= o.radius + entry.radius + cfg.Slack then
			o.used, entry.used = true, true
			local mid = (o.pos + entry.pos) / 2
			Net.FX("TokiClash", { a = o.char, b = entry.char, ca = o.color, cb = entry.color, pa = o.pos, pb = entry.pos }, mid, cfg.SeeRadius)
			task.delay(TokiCfg.Conqueror.Wave.Wind + 0.2, function()
				for _, pair in ipairs({ { entry, o }, { o, entry } }) do
					local me, other = pair[1], pair[2]
					if me.who and me.who.Parent then
						local away = Vector3.new(me.pos.X - other.pos.X, 0, me.pos.Z - other.pos.Z)
						Net.Push(me.who, "Knock", { dir = away.Magnitude > 0.1 and away.Unit or Vector3.xAxis, power = cfg.Knock })
					end
				end
			end)
			return true
		end
	end
	return false
end

local function remember(who, char, pos, radius, color)
	local entry = { who = who, char = char, pos = pos, radius = radius, color = color, t = os.clock() }
	table.insert(recent, entry)
	if #recent > 32 then
		table.remove(recent, 1)
	end
	return clashCheck(entry)
end

-- Conqueror's Roar: everything much weaker than you (by Power) is cowed; its radius grows with Conqueror Mastery.
-- 0.1.265 (owner): a glare first (Wave.Wind s), then a dome blasts out at Wave.Speed: every monster and PvP rival it
-- reaches is shoved back and the weak drop right then, so the closest go down first and the rest ride the wave
function TS.Roar(player, skill)
	local p = R.DataService.Get(player)
	local root = R.PlayerService.Root(player)
	local d = R.PlayerService.Derived(player)
	if not p or not root or not d or not TS.Has(p, "Conqueror") then
		return false, SN.Text("You do not have the Conqueror Toki")
	end
	local cfg = TokiCfg.Conqueror
	local W = cfg.Wave
	local mine = Formulas.Power(d, p.baseLevel)
	local radius = TS.Range(player, "Conqueror", skill.radius or 36)
	local origin = root.Position
	local function front(pos)
		return W.Wind + Vector3.new(pos.X - origin.X, 0, pos.Z - origin.Z).Magnitude / W.Speed
	end
	local cowed, resisted = {}, {}
	local stunned = 0
	for _, mob in ipairs(R.MonsterService.InRadius(origin, radius)) do
		if not mob.dead and mob.root then
			local weak = not mob.def.isBoss and not mob.def.isLeviathan and Formulas.MonsterPower(mob.def) < mine * cfg.Cow
			task.delay(front(mob.root.Position), function()
				if mob.dead or not mob.root then
					return
				end
				R.MonsterService.Knockback(mob, origin, weak and W.MobKnock or W.ResistKnock, 2)
				if weak then
					R.MonsterService.Cow(mob, cfg.MonsterStun)
				end
			end)
			if mob.model then
				table.insert(weak and cowed or resisted, mob.model)
			end
		end
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		local r = pl ~= player and R.PlayerService.Root(pl)
		if r and (r.Position - origin).Magnitude <= radius and R.PvPService.CanFight(player, pl) then
			local pp = R.DataService.Get(pl)
			local pd = R.PlayerService.Derived(pl)
			local weak = pp ~= nil and pd ~= nil and Formulas.Power(pd, pp.baseLevel) < mine * cfg.Cow
			if weak then
				stunned += 1
			end
			task.delay(front(r.Position), function()
				local r2 = R.PlayerService.Root(pl)
				if not r2 then
					return
				end
				local away = Vector3.new(r2.Position.X - origin.X, 0, r2.Position.Z - origin.Z)
				Net.Push(pl, "Knock", { dir = away.Magnitude > 0.1 and away.Unit or Vector3.xAxis, power = W.PlayerKnock })
				if weak then
					Net.Push(pl, "Stun", { seconds = cfg.PlayerStun })
					Net.FX("Miss", { pos = r2.Position + Vector3.new(0, 3, 0), text = "COWED!" }, r2.Position, 200)
				end
			end)
		end
	end
	local e = p.toki.Conqueror
	Net.FX("TokiRoar", { char = player.Character, color = e and e.color, radius = radius, cowed = cowed, resisted = resisted, wind = W.Wind, speed = W.Speed }, origin, 450 + radius)
	remember(player, player.Character, origin, radius, e and e.color)
	local g = TokiCfg.Mastery.Gain
	TS.Gain(player, "Conqueror", g.RoarBase + g.RoarCowed * #cowed + g.RoarResisted * #resisted + g.RoarPlayer * stunned)
	return true
end

-- dev (Admin tokiroar "clash"): a stand-in rival (`model`, a still copy of you) roars at `pos` in `color`; roar
-- yourself within Clash.Window s and the domes clash. FX + the clash check only: it touches nobody.
function TS.RivalRoar(model, pos, radius, color)
	local W = TokiCfg.Conqueror.Wave
	Net.FX("TokiRoar", { char = model, color = color, radius = radius, cowed = {}, resisted = {}, wind = W.Wind, speed = W.Speed }, pos, 450 + radius)
	remember(nil, model, pos, radius, color)
end

function TS.Start()
	startSwitches() -- 0.1.271
	-- v0.25.72: pick your own Toki color (bought in the Store: p.tokiColorPick[kind])
	Net.Handle("SetTokiColor", function(player, data)
		local p = R.DataService.Get(player)
		local kind = type(data) == "table" and data.kind
		local hex = type(data) == "table" and data.color
		if not p or type(kind) ~= "string" or not TS.Has(p, kind) then
			return false, SN.Text("You do not have that Toki")
		end
		if not (p.tokiColorPick and p.tokiColorPick[kind]) then
			return false, "Unlock the color choice in the Store first"
		end
		if type(hex) ~= "string" or not string.match(hex, "^#%x%x%x%x%x%x$") then
			return false, "Bad color"
		end
		p.toki[kind].color = string.upper(hex)
		TS.SetAttributes(player, p)
		R.PlayerService.MarkDirty(player)
		return true, (TokiCfg.ById[kind] and TokiCfg.ById[kind].name or kind) .. " color saved"
	end, 0.5)
	R.DataService.Loaded:Connect(function(player)
		local p = R.DataService.Get(player)
		if not p then
			return
		end
		local t = ensure(p)
		if not t.rolled then
			-- once per character: one in a thousand is born with it
			t.rolled = true
			R.PlayerService.MarkDirty(player)
			if math.random() < TokiCfg.Conqueror.Chance then
				task.delay(4, function()
					if player.Parent then
						TS.Grant(player, "Conqueror", "born")
					end
				end)
			end
		end
		TS.SetAttributes(player, p)
		player:SetAttribute("Evasive", TS.HasEvasive(p) or nil) -- 0.1.271
		for _, kind in ipairs(SWITCHES) do
			if TS.Has(p, kind) then
				state(player)
				publish(player, kind, true)
			end
		end
	end)
end

return TS
