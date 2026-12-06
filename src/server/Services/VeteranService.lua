-- VeteranService (U3 Legends, docs/Plan-Legends.md sec 2 + catalog #52 / #53; numbers in Config/Veterans).
-- KnockdownService tells us when a monster EXECUTES a downed player (or a downed player gives up: the monster that
-- was on them gets the credit) -> Promote: the monster becomes a Veteran (bigger, red aura, more HP, cunning tricks,
-- never yields, its plate says who it killed). MonsterService.die -> OnKilled: everyone who hurt it gets a "Veteran"
-- legend event, its victims who helped settle a GRUDGE (extra EXP + loot roll, "Grudge" legend event).
-- The Red Tide every ~3 h: workspace attribute RedTide = end time (os.time), every field monster turns a (softer)
-- Veteran for Duration s, then goes back to normal unless it took somebody down meanwhile.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local ItemDB = require(Shared.Modules.ItemDB)
local Islands = require(Shared.Config.Islands)
local C = require(Shared.Config.Veterans)
local Textures = require(Shared.Config.Textures)

local VS = {}
local R
local vets = {} -- mob -> true (alive veterans)
local tideUntil = 0

function VS.Init(registry)
	R = registry
end

-- field monsters that walk and think: not bosses, elites (mini bosses), sea monsters, ship crew, dungeon waves
local function eligible(mob)
	local d = mob and mob.def
	if not d or mob.dead or not mob.root or not mob.model or not mob.hum then
		return false
	end
	if mob.state == "surrender" or mob.state == "flee" or mob.state == "leave" then
		return false -- it already gave up (MobBrain)
	end
	return not (d.isBoss or d.mini or d.isLeviathan or d.static or d.serpent or mob.sea or mob.chain
		or mob.opts.static or mob.opts.model or mob.opts.seaBoss or mob.opts.onDeath or mob.opts.noRespawn)
end
VS.Eligible = eligible

local function islandName(pos)
	local best, bd
	for _, isl in ipairs(Islands.List) do
		local d = Vector2.new(pos.X - isl.x, pos.Z - (isl.z or 0)).Magnitude - isl.radius
		if not bd or d < bd then
			best, bd = isl, d
		end
	end
	return best and bd < 200 and best.name or "the open sea"
end

local function zoneTaken(zone, except)
	if not zone then
		return false
	end
	for m in pairs(vets) do
		if m ~= except and not m.dead and not m.veteran.tide and m.opts.zone == zone then
			return true
		end
	end
	return false
end

local function plate(mob)
	local bb = mob.root and mob.root:FindFirstChild("Nameplate")
	return bb and bb:FindFirstChild("Title")
end

local function dress(mob, on)
	local root, model = mob.root, mob.model
	local old = root:FindFirstChild("VeteranAura")
	if old then
		old:Destroy()
	end
	local oldL = root:FindFirstChild("VeteranLight")
	if oldL then
		oldL:Destroy()
	end
	local t = plate(mob)
	if not on then
		model:SetAttribute("Veteran", nil)
		model:SetAttribute("VeteranOf", nil)
		if t then
			t.Text = mob.def.name
		end
		return
	end
	local v = mob.veteran
	local e = Instance.new("ParticleEmitter")
	e.Name = "VeteranAura"
	e.Texture = Textures.glow
	e.Color = ColorSequence.new(Color3.fromRGB(255, 60, 50), Color3.fromRGB(140, 10, 20))
	e.LightEmission = 0.6
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 0.4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.8, 1.4)
	e.Rate = v.tide and 6 or 12
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 3, 0)
	e.Parent = root
	local l = Instance.new("PointLight")
	l.Name = "VeteranLight"
	l.Color = Color3.fromRGB(255, 60, 50)
	l.Range = 12
	l.Brightness = v.tide and 0.8 or 1.6
	l.Parent = root
	model:SetAttribute("Veteran", v.tide and "tide" or "grudge")
	model:SetAttribute("VeteranOf", #v.names > 0 and table.concat(v.names, ", ") or nil)
	if t then
		t.Text = "Veteran " .. mob.def.name
	end
end

local function rescale(mob, k)
	local model, hum = mob.model, mob.hum
	local hip = hum.HipHeight
	local ok = pcall(function()
		model:ScaleTo(model:GetScale() * k)
	end)
	-- some rigs keep their old hip height after ScaleTo: scale it by hand so the body does not sink / float
	if ok and hum.HipHeight > 0 and math.abs(hum.HipHeight - hip) < 1e-3 then
		hum.HipHeight = hip * k
	end
	return ok
end

-- victim = the player it took down (nil for the Red Tide). Returns true when the monster is (now) a Veteran.
function VS.Promote(mob, victim, tide)
	if not eligible(mob) then
		return false
	end
	local v = mob.veteran
	if v then
		-- already a Veteran: remember this victim too; a tide veteran that kills somebody keeps its rank for good
		if victim and not table.find(v.victims, victim.UserId) then
			table.insert(v.victims, victim.UserId)
			if #v.names < C.MaxNames then
				table.insert(v.names, victim.DisplayName)
			end
			v.tide = false
			dress(mob, true)
		end
		return true
	end
	if not tide and zoneTaken(mob.opts.zone, mob) then
		return false
	end
	local k = tide and C.RedTide.Scale or C.Scale
	v = { victims = {}, names = {}, tide = tide == true, baseMax = mob.maxHp, k = k }
	if victim then
		table.insert(v.victims, victim.UserId)
		table.insert(v.names, victim.DisplayName)
	end
	mob.veteran = v
	vets[mob] = true
	local mult = tide and C.RedTide.HpMult or C.HpMult
	mob.maxHp = math.floor(mob.maxHp * mult)
	mob.hp = mob.maxHp
	mob.model:SetAttribute("MaxHP", mob.maxHp)
	if not rescale(mob, k) then
		v.k = 1
	end
	dress(mob, true)
	if R.MonsterService.UpdateBar then
		R.MonsterService.UpdateBar(mob)
	end
	mob.lastBreath = true -- it will not beg for its life
	Net.FX("MobAlert", { model = mob.model }, mob.root.Position, 250)
	if victim then
		Net.PushAll("Announce", { text = "☠️ A " .. mob.def.name .. " took down " .. victim.DisplayName .. " on " .. islandName(mob.root.Position) .. " and became a VETERAN!", rarity = "Epic" })
		R.PlayerService.Notify(victim, "That " .. mob.def.name .. " remembers you now. Take it down to settle the GRUDGE.", "bad")
	end
	return true
end

-- the Red Tide ended: tide veterans that never took anybody down go back to normal (HP keeps its share)
function VS.Demote(mob)
	local v = mob.veteran
	if not v or mob.dead then
		vets[mob] = nil
		return
	end
	local share = mob.hp / math.max(1, mob.maxHp)
	mob.maxHp = v.baseMax
	mob.hp = math.max(1, math.floor(v.baseMax * share))
	mob.model:SetAttribute("MaxHP", mob.maxHp)
	if v.k ~= 1 then
		rescale(mob, 1 / v.k)
	end
	mob.veteran = nil
	mob.lastBreath = nil
	vets[mob] = nil
	dress(mob, false)
	if R.MonsterService.UpdateBar then
		R.MonsterService.UpdateBar(mob)
	end
end

-- a downed player gave up: the closest monster that was after them took them down
function VS.OnGaveUp(player)
	local root = R.PlayerService.Root(player)
	if not root then
		return
	end
	local best, bd
	for _, mob in ipairs(R.MonsterService.InRadius(root.Position, 30)) do
		if mob.target == player then
			local d = (mob.root.Position - root.Position).Magnitude
			if not bd or d < bd then
				best, bd = mob, d
			end
		end
	end
	if best then
		VS.Promote(best, player)
	end
end

-- MonsterService.rewards: a richer loot table for a Veteran (accessories x AccessoryMult on top)
function VS.DropDef(def)
	local d = table.clone(def)
	d.drops = {}
	for _, drop in ipairs(def.drops or {}) do
		local it = ItemDB.Get(drop[1])
		local mult = C.DropMult * ((it and it.kind == "Accessory") and C.AccessoryMult or 1)
		table.insert(d.drops, { drop[1], math.min(1, drop[2] * mult), drop[3], drop[4] })
	end
	if def.beli then
		d.beli = { def.beli[1] * C.BeliMult, def.beli[2] * C.BeliMult }
	end
	return d
end

-- MonsterService.die, after rewards
function VS.OnKilled(mob, top)
	local v = mob.veteran
	vets[mob] = nil
	if not v then
		return
	end
	local def = mob.def
	local pos = mob.root and mob.root.Position
	for pl in pairs(mob.damageBy) do
		if pl.Parent then
			pcall(R.LegendService.Event, pl, "Veteran", def.id, { tide = v.tide })
			if table.find(v.victims, pl.UserId) then
				R.PlayerService.GiveExp(pl, def.exp * C.Grudge.ExpMult, def.jobExp * C.Grudge.ExpMult, pos)
				for _ = 1, C.Grudge.ExtraRolls do
					R.MonsterService.RollDrops(pl, VS.DropDef(def), 1, pos)
				end
				Net.FX("Miss", { pos = (pos or Vector3.zero) + Vector3.new(0, 6, 0), text = "GRUDGE SETTLED!" }, pos or Vector3.zero, 250)
				R.PlayerService.Notify(pl, "⚔️ Grudge settled: the " .. def.name .. " that took you down is gone.", "good")
				pcall(R.LegendService.Event, pl, "Grudge", def.id)
			end
		end
	end
	if not v.tide and top then
		Net.PushAll("Announce", { text = "⚔️ " .. top.DisplayName .. " brought down the Veteran " .. def.name .. "!", rarity = "Rare" })
	end
end

-- ===== the Red Tide =====
local function allField()
	return R.MonsterService.InRadius(Vector3.zero, math.huge)
end

-- U7 bar rumors: living Veterans that took somebody down (not the Red Tide softies): name, island, victims
function VS.List()
	local out = {}
	for m in pairs(vets) do
		local v = m.veteran
		if v and not m.dead and m.root and #v.names > 0 then
			table.insert(out, { name = m.def.name, island = islandName(m.root.Position), names = v.names })
		end
	end
	return out
end

function VS.TideActive()
	return os.time() < tideUntil
end

function VS.StartTide(seconds)
	seconds = seconds or C.RedTide.Duration
	if VS.TideActive() then
		return false
	end
	tideUntil = os.time() + seconds
	workspace:SetAttribute("RedTide", tideUntil)
	Net.PushAll("Announce", { text = "🌕 The moon bleeds red... THE RED TIDE rises! Every monster fights like a Veteran for " .. math.floor(seconds / 60) .. " minutes.", rarity = "Legendary" })
	task.spawn(function()
		while VS.TideActive() do
			for _, mob in ipairs(allField()) do
				if not mob.veteran then
					pcall(VS.Promote, mob, nil, true)
				end
			end
			task.wait(C.RedTide.Sweep)
		end
		workspace:SetAttribute("RedTide", nil)
		for mob in pairs(vets) do
			if mob.veteran and mob.veteran.tide then
				pcall(VS.Demote, mob)
			end
		end
		Net.PushAll("Announce", { text = "🌊 The Red Tide ebbs. The sea calms down... for now.", rarity = "Rare" })
	end)
	return true
end

function VS.EndTide()
	if VS.TideActive() then
		tideUntil = os.time() -- the loop sees it on its next sweep
		return true
	end
	return false
end

function VS.Start()
	task.spawn(function()
		local rt = C.RedTide
		task.wait(math.random(rt.FirstAfter[1], rt.FirstAfter[2]))
		while true do
			pcall(VS.StartTide)
			task.wait(rt.Duration + math.random(rt.Every[1], rt.Every[2]))
		end
	end)
end

return VS
