-- Secret bosses (0.1.417-remake, owner: "บอสลับ Mihawk ก็ด้วย ถ้าใช้วิชา 3 ดาบไป Baratie จะเจอ ทำให้ดูดี หน้าตาต้องเหมือน").
-- Data: Config/SecretBosses. A secret boss is never on the boss board: it comes for ONE player who meets its
-- conditions at its spot (night, sword style, level, standing still there `wait` s, one roll per in-game night),
-- plays the Config/BossCine intro for them and fights them as a duel: only the challenger can hurt it (others get
-- the "busy" line), it leaves when the challenger dies, walks off (leash) or the time runs out.
-- Phases by HP share (mob.phase gates its Config/BossMoves set): the weapon in his hand swaps on the way down
-- (pendant knife -> Yoru drawn off his back). Guard hook (MonsterService.Guard opts.guard): a counter stance
-- (BossMoves "counter") cuts back, else a share of plain front hits is parried.
-- Per player (saved): p.secretBosses[id] = { seen = os.time of his last visit, win = os.time of the last win,
-- wins = count, night = id of the last rolled night }. Per server: one at a time, serverGap between visits.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Cfg = require(Shared.Config.SecretBosses)
local Monsters = require(Shared.Config.Monsters)
local Islands = require(Shared.Config.Islands)
local GameConfig = require(Shared.Config.GameConfig)
local DayClock = require(Shared.Modules.DayClock)
local WeaponInfo = require(Shared.Modules.WeaponInfo)
local SwordStyles = require(Shared.Config.SwordStyles)
local BladeModel = require(Shared.Modules.BladeModel)
local ItemDB = require(Shared.Modules.ItemDB)
local Anim = require(Shared.Modules.Anim)
local Moves = require(script.Parent.BossMoves)

local SB = {}
local R

local live = {} -- id -> duel state
local lastVisit = -math.huge -- os.clock() of the last appearance on this server
local atSince = {} -- player -> { [id] = os.clock() since standing at the spot }

local function turn(v, yaw)
	local c, s = math.cos(yaw), math.sin(yaw)
	return Vector2.new(c * v.X + s * v.Y, -s * v.X + c * v.Y)
end

-- island-local (x, z) -> world point on the ground
local function worldAt(isl, x, z)
	local o = turn(Vector2.new(x, z), isl.yaw or 0)
	local wx, wz = isl.x + o.X, (isl.z or 0) + o.Y
	return R.MonsterService.GroundAt(wx, wz)
end

local function spotOf(c)
	local isl = Islands.ById[c.island]
	if not isl then
		return nil
	end
	return worldAt(isl, c.spot.x, c.spot.z), worldAt(isl, c.spot.x, c.spot.z + c.arrive), isl
end

-- in-game night number (changes once per day/night cycle, at dusk)
local function nightId()
	local dn = GameConfig.DayNight
	return math.floor(workspace:GetServerTimeNow() / (dn.CycleMinutes * 60) + 1 - dn.DayShare)
end

local function record(p, id)
	p.secretBosses = p.secretBosses or {}
	p.secretBosses[id] = p.secretBosses[id] or {}
	return p.secretBosses[id]
end

-- everything but the spot + the roll: may this player meet him now?
local function eligible(_player, p, c, id)
	if not p or (p.baseLevel or 1) < c.minLevel then
		return false
	end
	if c.night and not DayClock.IsNight() then
		return false
	end
	if c.style and SwordStyles.Current(p) ~= c.style then
		return false
	end
	if c.weaponType and WeaponInfo.TypeOf(p) ~= c.weaponType then
		return false
	end
	local rec = (p.secretBosses or {})[id] or {}
	local now = os.time()
	if now - (rec.seen or 0) < c.playerCooldown or now - (rec.win or 0) < c.winCooldown then
		return false
	end
	return rec.night ~= nightId()
end

local function say(mob, text)
	if mob.root and text then
		local at = mob.root.Position + Vector3.new(0, 6, 0)
		Net.FX("Miss", { pos = at, text = text }, at, 220)
	end
end

-- ===== the blade in his hand: the pendant knife (phase 1) or Yoru (Blade_Nightfall); Yoru hangs on his back until drawn =====
local GRIP = CFrame.new(0, -0.15, 0) * CFrame.Angles(math.rad(-35), 0, 0) -- WeaponService DRAWN Sword (RightHand)
local BACK = CFrame.new(0.35, 0.9, 0.75) * CFrame.Angles(math.rad(-90), 0, math.rad(25)) -- hilt over the right shoulder, blade down

local function mount(mob, name, spec, scale, limbName, offset)
	local old = mob.model:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local limb = mob.model:FindFirstChild(limbName)
	if not limb then
		return
	end
	local m = BladeModel.Build(spec, "drawn")
	m.Name = name
	if math.abs(scale - 1) > 0.01 then
		m:ScaleTo(scale)
	end
	local s = mob.model:GetScale()
	local cf = limb.CFrame * (offset - offset.Position + offset.Position * s)
	m:PivotTo(cf)
	for _, part in ipairs(m:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.Massless = true
			part.CanCollide = false
			part.CanQuery = false
			local w = Instance.new("WeldConstraint")
			w.Part0 = limb
			w.Part1 = part
			w.Parent = part
		end
	end
	-- SwingTrails draws the blade trail off a GVWeapon model near the RightHand; the one on his back is "Sheathed" (no trail)
	m:SetAttribute("GVWeapon", name == "HeldBlade" and "Sword" or "Sheathed")
	m.Parent = mob.model
end

local function yoruSpec(c)
	local def = ItemDB.Get(c.yoru)
	return (def and def.blade) or { form = "Cross", blade = "16181E", edge = "2E7C86", guard = "E2CF8E", wrap = "E8E2CC", wrap2 = "3A3A44", jewel = "2E5BD8" }
end

local function arm(mob, c, weapon)
	local s = mob.model:GetScale()
	if weapon == "Back" then -- the intro: empty hands (arms crossed), Yoru on his back
		mount(mob, "BackBlade", yoruSpec(c), s * c.yoruScale, "UpperTorso", BACK)
	elseif weapon == "Knife" then
		mount(mob, "HeldBlade", { form = "Katana", blade = c.knife.blade, edge = "C8D2DC", guard = c.knife.guard, wrap = c.knife.guard }, s * 0.32, "RightHand", GRIP)
		mount(mob, "BackBlade", yoruSpec(c), s * c.yoruScale, "UpperTorso", BACK)
	else
		local back = mob.model:FindFirstChild("BackBlade")
		if back then
			back:Destroy()
		end
		mount(mob, "HeldBlade", yoruSpec(c), s * c.yoruScale, "RightHand", GRIP)
		Net.FX("WeaponDraw", { model = mob.model }, mob.root.Position, 200)
	end
end

-- ===== his coffin skiff (owner-approved plan): a small black coffin boat with a high-backed seat and two green
-- candles, moored in the water past the pier's end while he is here (built from plain parts, gone with him) =====
local function skiff(c, isl, landing)
	if not isl or not c.skiff then
		return nil
	end
	local sk = c.skiff
	local o = turn(Vector2.new(c.spot.x, c.spot.z + sk.out), isl.yaw or 0)
	local pos = Vector3.new(isl.x + o.X, GameConfig.SeaLevel + 0.6, (isl.z or 0) + o.Y)
	local toLand = (landing - pos) * Vector3.new(1, 0, 1)
	local cf = CFrame.lookAt(pos, pos + (toLand.Magnitude > 0.5 and toLand.Unit or Vector3.zAxis)) * CFrame.Angles(0, math.rad(sk.turn or 0), 0)
	local m = Instance.new("Model")
	m.Name = "HawkSkiff"
	local function p(size, color, at, mat, neon)
		local b = Instance.new("Part")
		b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch = true, false, false, false
		b.Size, b.Color = size, color
		b.Material = neon and Enum.Material.Neon or mat or Enum.Material.Wood
		b.CFrame = cf * at
		b.Parent = m
		return b
	end
	local W, L = sk.width, sk.length
	local black, rim = Color3.fromRGB(24, 20, 26), Color3.fromRGB(46, 40, 48)
	-- coffin hull: wide at the shoulders (a third from the bow), narrow at both ends
	p(Vector3.new(W, 1.6, L * 0.5), black, CFrame.new(0, 0, -L * 0.08))
	p(Vector3.new(W * 0.8, 1.6, L * 0.32), black, CFrame.new(0, 0, L * 0.32))
	p(Vector3.new(W * 0.72, 1.6, L * 0.14), black, CFrame.new(0, 0, -L * 0.4))
	p(Vector3.new(W + 0.3, 0.3, L * 0.5), rim, CFrame.new(0, 0.85, -L * 0.08))
	p(Vector3.new(W * 0.8 + 0.3, 0.3, L * 0.32), rim, CFrame.new(0, 0.85, L * 0.32))
	-- the seat at the stern: dark red cushion, tall black back
	p(Vector3.new(W * 0.55, 0.5, 1.8), Color3.fromRGB(120, 20, 36), CFrame.new(0, 1.1, L * 0.34), Enum.Material.Fabric)
	p(Vector3.new(W * 0.62, 4.2, 0.5), black, CFrame.new(0, 2.8, L * 0.34 + 1.1))
	p(Vector3.new(W * 0.66, 0.3, 0.6), rim, CFrame.new(0, 4.95, L * 0.34 + 1.1))
	-- two green candles at the bow corners
	for _, sx in ipairs({ -1, 1 }) do
		p(Vector3.new(0.4, 1.4, 0.4), Color3.fromRGB(230, 226, 210), CFrame.new(sx * W * 0.32, 1.5, -L * 0.36), Enum.Material.SmoothPlastic)
		local flame = p(Vector3.new(0.3, 0.5, 0.3), Color3.fromRGB(90, 255, 140), CFrame.new(sx * W * 0.32, 2.45, -L * 0.36), nil, true)
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = Color3.fromRGB(90, 255, 140), 14, 1.6
		light.Parent = flame
	end
	m.Parent = workspace
	return m
end

-- ===== the duel =====
local function finish(id, how)
	local d = live[id]
	if not d then
		return
	end
	live[id] = nil
	local mob, c = d.mob, d.cfg
	if d.skiff then
		local sk = d.skiff
		task.delay(how == "win" and 4 or 2, function()
			sk:Destroy()
		end)
	end
	if how ~= "win" and mob and not mob.dead then
		say(mob, c.lines.leave)
		task.delay(1.2, function()
			if not mob.dead then
				R.MonsterService.Vanish(mob)
			end
		end)
	end
end

local function phaseOf(c, share)
	for k, ph in ipairs(c.phases) do
		if share > ph.above then
			return k
		end
	end
	return #c.phases
end

local function guard(d)
	local c = d.cfg
	return function(mob, attacker)
		if Moves.Counter(mob, attacker) then
			return 0, "dodge"
		end
		local pr = c.parry
		local now = os.clock()
		if not pr or (mob.openUntil and now < mob.openUntil) or (mob.knockUntil and now < mob.knockUntil) then
			return nil
		end
		if now - (d.lastParry or 0) < pr.every or math.random() >= pr.chance then
			return nil
		end
		local ar = R.PlayerService.Root(attacker)
		if not ar or not mob.root then
			return nil
		end
		local to = (ar.Position - mob.root.Position) * Vector3.new(1, 0, 1)
		local look = mob.root.CFrame.LookVector * Vector3.new(1, 0, 1)
		if to.Magnitude < 0.1 or look.Magnitude < 0.1 or math.deg(math.acos(math.clamp(to.Unit:Dot(look.Unit), -1, 1))) > pr.arc then
			return nil
		end
		d.lastParry = now
		say(mob, "PARRY")
		return 0, "dodge"
	end
end

function SB.Summon(player, id, force)
	local c = Cfg.ById[id]
	local def = c and Monsters[c.monster]
	if not def or live[id] then
		return false
	end
	local p = R.PlayerService.Profile(player)
	local root = R.PlayerService.Root(player)
	if not p or not root then
		return false
	end
	local spot, landing, isl = spotOf(c)
	if force or not spot then
		isl = nil -- no skiff away from his pier
		-- Dev tab: right in front of the player
		landing = root.Position + root.CFrame.LookVector * 16
		spot = root.Position
	end
	local rec = record(p, id)
	rec.seen = os.time()
	R.PlayerService.MarkDirty(player)
	lastVisit = os.clock()
	local d = { cfg = c, player = player, start = os.clock(), landing = landing }
	live[id] = d
	local mob = R.MonsterService.Spawn(c.monster, landing, {
		noRespawn = true,
		noRep = true,
		zone = { center = landing, radius = c.leash },
		cine = { player = player, id = id },
		guard = guard(d),
		canDamage = function(pl)
			if pl == player then
				return true
			end
			local t = os.clock()
			d.busy = d.busy or {}
			if t - (d.busy[pl] or 0) > 4 then
				d.busy[pl] = t
				R.PlayerService.Notify(pl, c.lines.busy, "info")
			end
			return false
		end,
		onDamage = function(mob, amount)
			local share = math.max(0, mob.hp - amount) / mob.maxHp
			local k = phaseOf(c, share)
			if k > (mob.phase or 1) then
				mob.phase = k
				local ph = c.phases[k]
				task.defer(function()
					if mob.dead then
						return
					end
					if ph.weapon ~= c.phases[k - 1].weapon then
						arm(mob, c, ph.weapon)
					end
					say(mob, ph.say)
					if ph.cine then
						mob.noAttackUntil = os.clock() + 1.6 -- he draws: a beat to see the blade
					end
				end)
			end
			return amount
		end,
		onDeath = function(mob, top)
			if live[id] ~= d then
				return
			end
			finish(id, "win")
			local winner = player.Parent and player or top
			say(mob, c.lines.win)
			if winner and winner.Parent then
				local wp = R.PlayerService.Profile(winner)
				if wp then
					local r = record(wp, id)
					r.win = os.time()
					r.wins = (r.wins or 0) + 1
					R.PlayerService.MarkDirty(winner)
				end
				R.TitleService.Grant(winner, c.titleWin)
				if c.titleSurvive then
					R.TitleService.Grant(winner, c.titleSurvive)
				end
				Net.PushAll("Announce", { text = "⚔️ " .. winner.DisplayName .. " has been acknowledged by the " .. def.name .. "!", kind = "boss" })
			end
		end,
	})
	if not mob then
		live[id] = nil
		return false
	end
	d.mob = mob
	mob.phase = 1
	local okS, sk = pcall(skiff, c, isl, landing)
	d.skiff = okS and sk or nil
	if mob.root then
		local flat = (spot - landing) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.5 then
			mob.root.CFrame = CFrame.lookAt(mob.root.Position, mob.root.Position + flat.Unit)
		end
	end
	-- the intro: arms crossed, Yoru on his back; the first phase's weapon comes out when the intro hold ends
	arm(mob, c, "Back")
	if mob.hum then
		Anim.Play(mob.hum, c.introClip, { fade = 0.2 })
	end
	task.delay(0.4, function()
		say(mob, c.lines.arrive)
	end)
	task.delay(math.max(0.5, (mob.noAttackUntil or 0) - os.clock()), function()
		if mob.dead then
			return
		end
		if mob.hum then
			Anim.Stop(mob.hum, c.introClip, 0.25)
		end
		if (mob.phase or 1) == 1 then
			arm(mob, c, c.phases[1].weapon)
		end
	end)
	return true
end

-- every 0.5 s while a duel runs: the end conditions + the survive title
local function duelStep(id, d)
	local mob, c, player = d.mob, d.cfg, d.player
	if not mob or mob.dead then
		live[id] = nil
		return
	end
	local root = player.Parent and R.PlayerService.Root(player)
	local hum = player.Parent and R.PlayerService.Humanoid(player)
	if not root or not hum or hum.Health <= 0 then
		return finish(id, "lost")
	end
	if (root.Position - d.landing).Magnitude > c.leash or os.clock() - d.start > c.timeLimit then
		return finish(id, "left")
	end
	if c.titleSurvive and not d.survived and os.clock() - d.start >= c.surviveTitle then
		d.survived = true
		R.TitleService.Grant(player, c.titleSurvive)
	end
end

-- every 1 s: who stands at a spot long enough gets their one roll of the night
local function triggerStep()
	for _, id in ipairs(Cfg.Order) do
		local c = Cfg.ById[id]
		if not live[id] and os.clock() - lastVisit >= c.serverGap then
			local spot = spotOf(c)
			for _, player in ipairs(Players:GetPlayers()) do
				local p = R.PlayerService.Profile(player)
				local root = R.PlayerService.Root(player)
				local mine = atSince[player] or {}
				atSince[player] = mine
				local near = spot and root and ((root.Position - spot) * Vector3.new(1, 0, 1)).Magnitude <= c.spot.radius
				if near and eligible(player, p, c, id) then
					mine[id] = mine[id] or os.clock()
					if os.clock() - mine[id] >= c.wait then
						mine[id] = nil
						record(p, id).night = nightId() -- one roll per night, hit or miss
						R.PlayerService.MarkDirty(player)
						if math.random() < c.chance then
							SB.Summon(player, id)
							break
						end
					end
				else
					mine[id] = nil
				end
			end
		end
	end
end

-- Dev tab (GuildWarService runAdmin "secretboss"): "spawn" = summon in front of you now, "reset" = clear your
-- record (cooldowns + tonight's roll), "end" = send him away, "spot" = stand at his spot
function SB.Admin(player, value)
	local id = Cfg.Order[1]
	local c = Cfg.ById[id]
	if value == "spawn" then
		local ok = SB.Summon(player, id, true)
		return true, ok and "Secret boss summoned" or "Already here"
	elseif value == "reset" then
		local p = R.PlayerService.Profile(player)
		if p and p.secretBosses then
			p.secretBosses[id] = nil
			R.PlayerService.MarkDirty(player)
		end
		lastVisit = -math.huge
		return true, "Secret boss record cleared"
	elseif value == "end" then
		finish(id, "left")
	elseif value == "spot" then
		local spot = spotOf(c)
		local root = R.PlayerService.Root(player)
		if spot and root then
			root.CFrame = CFrame.new(spot + Vector3.new(0, 4, 0))
		end
	elseif type(value) == "string" and string.sub(value, 1, 5) == "hurt:" then
		-- 0.1.449 Dev: bring the live duel boss down to a HP share ("hurt:0.55" = phase 2, "hurt:0.2" = phase 3,
		-- "hurt:0" = finish him) through the real damage path, so phases / the win run exactly as in a fight
		local d = live[id]
		local share = tonumber(string.sub(value, 6))
		if not d or not d.mob or d.mob.dead or not share then
			return false, "No live secret boss (or bad share)"
		end
		local mob = d.mob
		local amount = math.max(1, mob.hp - math.floor(mob.maxHp * math.clamp(share, 0, 1)))
		R.MonsterService.Damage(mob, amount, d.player, false, "physical")
		return true, string.format("Hawk HP %d / %d (phase %s)", math.max(0, mob.hp), mob.maxHp, tostring(mob.phase))
	elseif value == "status" then
		local p = R.PlayerService.Profile(player)
		local rec = (p and p.secretBosses or {})[id] or {}
		local gap = lastVisit == -math.huge and "none yet" or (math.floor(os.clock() - lastVisit) .. "s ago")
		return true, string.format("live %s | can meet now %s | night %d (rolled %s) | seen %s | last visit on this server %s",
			tostring(live[id] ~= nil), tostring(eligible(player, p, c, id)), nightId(), tostring(rec.night),
			rec.seen and ((os.time() - rec.seen) .. "s ago") or "never", gap)
	end
	return true
end

function SB.Init(registry)
	R = registry
end

function SB.Start()
	Players.PlayerRemoving:Connect(function(player)
		atSince[player] = nil
		for id, d in pairs(live) do
			if d.player == player then
				finish(id, "left")
			end
		end
	end)
	task.spawn(function()
		local tick = 0
		while true do
			task.wait(0.5)
			tick += 1
			for id, d in pairs(live) do
				local ok, err = pcall(duelStep, id, d)
				if not ok then
					warn("[SecretBossService] duel " .. id .. ": " .. tostring(err))
				end
			end
			if tick % 2 == 0 then
				local ok, err = pcall(triggerStep)
				if not ok then
					warn("[SecretBossService] trigger: " .. tostring(err))
				end
			end
		end
	end)
end

return SB
