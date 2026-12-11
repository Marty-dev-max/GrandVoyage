-- Combat (client): two modes (owner, v0.22.3)
--  * Manual (Auto Battle off): you steer yourself; click / tap (hold to keep swinging) attacks the monster under the
--    pointer, or the closest one in front of you within weapon reach. Nothing walks you anywhere; skills fire only in reach.
--  * Auto Battle (T / AUTO): finds, chases and fights monsters near where it was switched on, with auto skills + potions.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local ClassesCfg = require(Shared.Config.Classes)
local SkillTree = require(Shared.Config.SkillTree)
local Reach = require(Shared.Modules.Reach)
local Hitbox = require(Shared.Modules.Hitbox) -- 0.1.365 the frontal swing box (manual targets)
local Net = require(Shared.Modules.Net)
local Anim = require(Shared.Modules.Anim)
local SkillSets = require(Shared.Modules.SkillSets)
local State = require(script.Parent.Parent.State)
local UI = require(script.Parent.Parent.UI.UIKit)

local Combat = {}
local player = Players.LocalPlayer
local RunService = game:GetService("RunService")
-- client walking range = a bit inside the server limit (Modules/WeaponInfo)
local WeaponRange = {}
for k, v in pairs(require(game:GetService("ReplicatedStorage").Shared.Modules.WeaponInfo).Range) do
	WeaponRange[k] = v - 1
end
local lastAttack = 0
local riposteUntil = 0 -- 0.1.87: a parry lets the next swing out at once (server GuardService.Riposte)
-- M1 strings (GameConfig.M1, mirrors CombatService.m1Gap): quick inside a 4-hit string, end-lag after the finisher
local m1 = { n = 0, at = 0 }

-- turn the body to face a point; with Shift Lock on the camera owns the facing (snapping the body toward a target
-- every swing while the humanoid turned it back to the camera shook the view: v0.25.26)
local function turnTo(r, point)
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		return
	end
	r.CFrame = CFrame.lookAt(r.Position, point)
end

-- v0.25.75 (owner: manual first, the M1 rhythm matters): each weapon has its own tempo (WeaponInfo.M1) and a click
-- that lands right as the next hit becomes ready (WeaponInfo.Rhythm.Window) is PERFECT (+20%); a whole string of
-- perfect hits ends in a FLAWLESS finisher. Clicking too early (mashing) spoils the next hit; holding the button
-- still swings on its own, just never perfect.
local function m1Prof()
	local wi = require(Shared.Modules.WeaponInfo)
	return wi.M1Of(wi.TypeOf(State.profile)), wi.Rhythm
end
local function m1Gap(interval)
	local m = m1Prof()
	local inString = os.clock() - m1.at < m.reset
	return interval * ((inString and m1.n >= GameConfig.M1.Hits) and m.finish or m.quick)
end
-- 0.1.436: hit-stunned (Controllers/CarryExecute), carrying a downed player or in an execution = no swings / skills / dash
-- (the server refuses them too: CombatService busy)
local function busyHands()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	return (h ~= nil and h:GetAttribute("HitStunned") ~= nil) or (c ~= nil and (c:GetAttribute("Carrying") ~= nil or c:GetAttribute("Executing") ~= nil))
end
Combat.BusyHands = busyHands
local function m1Ready(interval)
	-- remake R1 parkour: no swings while climbing, wall running, hanging or vaulting (a slide is fine)
	local pk = require(script.Parent.Parkour).Mode()
	if pk and pk ~= "slide" then
		return false
	end
	if busyHands() then
		return false -- 0.1.436
	end
	return os.clock() < riposteUntil or os.clock() - lastAttack >= m1Gap(interval)
end
-- a fresh press of the attack button / mouse (not the hold-repeat)
function Combat.NotePress()
	local d = State.derived
	local interval = d and d.attackInterval or 1.2
	if lastAttack > 0 and not m1Ready(interval) then
		m1.early = true -- mashing before the beat
	end
	m1.pressAt = os.clock()
end
-- returns perfect (this hit), flawless (the finisher of an all-perfect string)
local function m1Swing(interval)
	require(script.Parent.Guard).Lower() -- remake R1: swinging drops the guard
	local m, rh = m1Prof()
	local readyAt = lastAttack + m1Gap(interval or 1.2)
	local inString = os.clock() - m1.at < m.reset
	m1.n = inString and (m1.n % GameConfig.M1.Hits) + 1 or 1
	m1.at = os.clock()
	lastAttack = os.clock()
	riposteUntil = 0
	local fresh = m1.pressAt and os.clock() - m1.pressAt < 0.15
	local perfect = m1.n > 1 and fresh and not m1.early and m1.pressAt >= readyAt - 0.06 and m1.pressAt <= readyAt + rh.Window
	m1.early = false
	if m1.n == 1 then
		m1.perfects = 0
	elseif perfect then
		m1.perfects = (m1.perfects or 0) + 1
	end
	local flawless = perfect and m1.n == GameConfig.M1.Hits and m1.perfects == GameConfig.M1.Hits - 1
	-- the beat (v0.25.77, owner): when the next hit of the string becomes ready, the target's outline blinks yellow
	-- for the PERFECT window, so the rhythm can be felt
	if m1.n < GameConfig.M1.Hits and not State.auto then
		local nextAt = m1Gap(interval or 1.2)
		local target = State.target
		local stamp = m1.at
		task.delay(math.max(0, nextAt - 0.04), function()
			if m1.at ~= stamp or not target or not target.Parent then
				return -- already swung again / gone
			end
			local hl = Instance.new("Highlight")
			hl.Name = "BeatCue"
			hl.FillTransparency = 0.82
			hl.FillColor = Color3.fromRGB(255, 225, 60)
			hl.OutlineColor = Color3.fromRGB(255, 235, 90)
			hl.OutlineTransparency = 0
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.Adornee = target
			hl.Parent = target
			game:GetService("TweenService"):Create(hl, TweenInfo.new(0.3), { OutlineTransparency = 1, FillTransparency = 1 }):Play()
			game:GetService("Debris"):AddItem(hl, 0.35)
		end)
	end
	if perfect then
		pcall(function()
			require(script.Parent.Audio).Play("BlkTick", { volume = 0.7, pitch = 1.2 + m1.n * 0.12 })
			-- 0.1.363 owner: no PERFECT / FLAWLESS words on screen (sound, gold/pink flash and bonus stay)
		end)
	end
	return perfect, flawless
end
-- a short word that pops above the hotbar (PERFECT / FLAWLESS / LINK)
function Combat.RhythmPop(text, color)
	local root_ = UI.Root
	if not root_ then
		return
	end
	local TweenService = game:GetService("TweenService")
	local t = Instance.new("TextLabel")
	t.Name = "RhythmPop"
	t.BackgroundTransparency = 1
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.new(0.5, (math.random() - 0.5) * 60, 1, -230)
	t.Size = UDim2.fromOffset(320, 40)
	t.Font = Enum.Font.Arcade
	t.Text = text
	t.TextSize = #text > 8 and 34 or 26
	t.TextColor3 = color
	t.TextStrokeTransparency = 0
	t.TextStrokeColor3 = Color3.fromRGB(30, 20, 40)
	t.ZIndex = 40
	t.Parent = root_
	local s = Instance.new("UIScale")
	s.Scale = 1.6
	s.Parent = t
	TweenService:Create(s, TweenInfo.new(0.16, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(t, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = t.Position - UDim2.fromOffset(0, 40), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	game:GetService("Debris"):AddItem(t, 0.6)
end
local anchor -- where Auto Battle was started
local busy = false

local function char()
	return player.Character
end
local function root()
	local c = char()
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function hum()
	local c = char()
	return c and c:FindFirstChildOfClass("Humanoid")
end

local WeaponInfo = require(game:GetService("ReplicatedStorage").Shared.Modules.WeaponInfo)
local function weaponType()
	return WeaponInfo.TypeOf(State.profile)
end

local function mobModel(inst)
	-- a serpent's body piece (Controllers/SerpentBody) points at its head model
	local of = inst and inst:GetAttribute("SerpentOf")
	if of then
		local folder = workspace:FindFirstChild("Monsters")
		for _, m in ipairs(folder and folder:GetChildren() or {}) do
			if m:GetAttribute("MobUid") == of then
				return m
			end
		end
		return nil
	end
	while inst and inst ~= workspace do
		if inst:IsA("Model") and inst:GetAttribute("MobUid") then
			return inst
		end
		inst = inst.Parent
	end
	return nil
end

-- every monster you can fight: workspace.Monsters + NPC ship crew (they ride inside their ship model, v0.25.42)
local CollectionService = game:GetService("CollectionService")
local function mobList()
	local folder = workspace:FindFirstChild("Monsters")
	local list = folder and folder:GetChildren() or {}
	for _, m in ipairs(CollectionService:GetTagged("ShipCrew")) do
		table.insert(list, m)
	end
	return list
end

local function alive(model)
	return model and model.Parent and (model:GetAttribute("HP") or 0) > 0 and model.PrimaryPart ~= nil
end

function Combat.SetTarget(model)
	State.target = model
	State.Fire("target")
end

-- mine = only your own ship counts (there a click fires the cannons; on an NPC deck you fight the crew)
local function onShip(mine)
	local r = root()
	if not r then
		return false
	end
	for _, s in ipairs(workspace:FindFirstChild("Ships") and workspace.Ships:GetChildren() or {}) do
		local sr = s.PrimaryPart
		if sr and (not mine or s:GetAttribute("OwnerId") == player.UserId) and (Vector2.new(sr.Position.X, sr.Position.Z) - Vector2.new(r.Position.X, r.Position.Z)).Magnitude < sr.Size.Magnitude / 2 + 4 then
			return true
		end
	end
	return false
end
Combat.OnShip = onShip

-- v0.25.53 (owner: on deck the click fired cannons, so you could not fight the Bay Serpent): only the helm belongs to
-- sailing (click = cannons, E / F = dock / fire); anywhere else on your ship you fight normally
local function atHelm()
	local h = hum()
	return h ~= nil and h.SeatPart ~= nil and h.SeatPart.Name == "HelmSeat"
end
Combat.AtHelm = atHelm

-- manual mode aiming (v0.24.6, owner): skills go where you point (mouse, or the screen center with Shift Lock /
-- touch), no monster lock needed. Returns flat direction, aimed world point, monster under the pointer (or nil)
local function aimInfo()
	local r = root()
	local cam = workspace.CurrentCamera
	if not r or not cam then
		return nil
	end
	local vp = cam.ViewportSize
	local pt = UserInputService.MouseEnabled and UserInputService:GetMouseLocation() or Vector2.new(vp.X / 2, vp.Y / 2)
	local ray = cam:ViewportPointToRay(pt.X, pt.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char(), workspace:FindFirstChild("ClientFX"), workspace:FindFirstChild("VoxelFX"), workspace:FindFirstChild("ReadabilityFX") }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	local pos = hit and hit.Position or (ray.Origin + ray.Direction * 80)
	local flat = Vector3.new(pos.X - r.Position.X, 0, pos.Z - r.Position.Z)
	if flat.Magnitude < 1 then
		local lv = cam.CFrame.LookVector
		flat = Vector3.new(lv.X, 0, lv.Z)
	end
	local mob = hit and mobModel(hit.Instance)
	-- 3D aim (v0.25.48): toward chest height above the pointed spot, so pointing at flat ground aims level and pointing
	-- up a hill / at the sky / down a cliff tilts the skill (the server clamps the tilt)
	local h = hum()
	local lift = hit and ((h and h.HipHeight or 2) + r.Size.Y / 2) or 0
	local d3 = pos + Vector3.new(0, lift, 0) - r.Position
	local dir3 = d3.Magnitude > 1 and d3.Unit or flat.Unit
	return flat.Unit, pos, (mob and alive(mob)) and mob or nil, dir3
end
Combat.AimInfo = aimInfo

-- the monster a manual skill should hit: the one under the pointer, else the closest one inside a cone along the aim
local function aimedTarget(dir, mob, range)
	local r = root()
	if not r then
		return nil
	end
	if mob and Reach.Gap(r.Position, mob) <= range + 2 then
		return mob
	end
	local best, bestD
	for _, m in ipairs(mobList()) do
		if alive(m) and m:GetAttribute("MonsterId") ~= "FortCore" then
			local gap = Reach.Gap(r.Position, m)
			local to = (m.PrimaryPart.Position - r.Position) * Vector3.new(1, 0, 1)
			if gap <= range + 2 and to.Magnitude > 0.1 and dir:Dot(to.Unit) > 0.72 and (not bestD or gap < bestD) then
				best, bestD = m, gap
			end
		end
	end
	return best
end

-- v0.25.69: Bounce Pump Up running (server sets PumpUntil in server time): faster charges, shorter cooldowns
function Combat.Pumped()
	return workspace:GetServerTimeNow() < (player:GetAttribute("PumpUntil") or 0)
end
local function cdOf(skill)
	local cd = SkillTree.Apply(skill, SkillTree.Effects(State.profile, skill)).cd -- 0.1.84 Haste nodes
	return cd * ((skill.fruit == "Bounce" and skill.id ~= "F_GearUp" and Combat.Pumped()) and require(Shared.Config.Bounce).Gear2.Cooldown or 1) -- 0.1.366 Gear 2: -30%
end

-- ===== v0.25.79 Channel skills (Shield's Barrier Wall / Dome): held while the key is down, released on key up =====
State.channel = nil
-- keyCode: the held key (its up event can get lost, v0.25.49: the loop also checks the real key state)
-- 0.1.365: also the hold skills (`hold = {...}`, Config/Hitboxes Channeling: Jab Rush, Bounce Gatling); `touch` = the
-- finger on the phone's skill button (held until it lifts)
function Combat.ChannelStart(id, keyCode, touch)
	local skill = ClassesCfg.SkillById[id]
	if not skill or State.channel or (State.cooldowns[id] or 0) > os.clock() then
		return false
	end
	if skill.hold and State.drawing then
		return false
	end
	if (player:GetAttribute("SP") or 0) < skill.sp then
		UI.Toast("Not enough SP", "bad")
		return false
	end
	local ch = { id = id, t0 = os.clock() }
	State.channel = ch
	local h = hum()
	if h and skill.anim then
		Anim.Play(h, skill.anim, { fade = 0.08 })
	end
	task.spawn(function()
		local res = Net.Request("ChannelStart", { skillId = id })
		if not res.ok then
			if State.channel == ch then
				State.channel = nil
				if h and skill.anim then
					Anim.Stop(h, skill.anim, 0.1)
				end
			end
			if res.msg and res.msg ~= "On cooldown" then
				UI.Toast(res.msg, "bad")
			end
		end
	end)
	-- the server ends it on its own when SP / time runs out: follow the character attribute
	task.spawn(function()
		local c = char()
		local seen = false
		local t0 = os.clock()
		local turned = false
		while State.channel == ch and c and c.Parent do
			if keyCode and not UserInputService:IsKeyDown(keyCode) then
				break
			end
			if touch and (touch.UserInputState == Enum.UserInputState.End or touch.UserInputState == Enum.UserInputState.Cancel) then
				break
			end
			local on = c:GetAttribute("Channel") ~= nil or c:GetAttribute("HoldSkill") ~= nil
			seen = seen or on
			if (seen and not on) or (not seen and os.clock() - t0 > 2) then
				break -- the server ended it (SP / time) or never started it
			end
			-- 0.1.365 a hold skill in manual mode: keep facing the aim (the server hits the box in front of you)
			if skill.hold and not State.auto and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
				local r, hh = root(), hum()
				local dir = aimInfo()
				if r and hh and dir and not touch then
					hh.AutoRotate = false
					turned = true
					turnTo(r, r.Position + dir)
				end
			end
			if skill.hold then
				RunService.RenderStepped:Wait()
			else
				task.wait(0.08)
			end
		end
		if turned then
			local hh = hum()
			if hh then
				hh.AutoRotate = true
			end
		end
		if State.channel == ch then
			Combat.ChannelEnd()
		end
	end)
	return true
end
-- 0.1.365: the server stopped a hold skill (SP / stun / time) or let it go: the cooldown it set starts now
function Combat.HoldEnded(d)
	local id = type(d) == "table" and d.skill
	local skill = id and ClassesCfg.SkillById[id]
	if not skill then
		return
	end
	if State.channel and State.channel.id == id then
		Combat.ChannelEnd()
	end
	State.cooldowns[id] = os.clock() + (tonumber(d.cd) or skill.cd)
	State.Fire("cooldown")
end
function Combat.ChannelEnd()
	local ch = State.channel
	if not ch then
		return
	end
	State.channel = nil
	local skill = ClassesCfg.SkillById[ch.id]
	task.spawn(Net.Request, "ChannelEnd", {})
	State.cooldowns[ch.id] = os.clock() + skill.cd
	State.Fire("cooldown")
	local h = hum()
	if h then
		if skill.anim then
			Anim.Stop(h, skill.anim, 0.1)
		end
		if skill.releaseAnim then
			Anim.Play(h, skill.releaseAnim, { fade = 0.05 })
		end
	end
end

-- ===== v0.25.80 Glass Stairway (Shield): hold the key and drag the pointer; steps build out toward it =====
-- The steps are built HERE first (local, collidable, instant), then sent to the server in batches so every other
-- client builds the same ones (FruitFX.F_GlassStairs_Step). Without a held key (tap / touch) the stairs draw toward
-- the aimed spot for 1.5 s.
State.drawing = nil
function Combat.StairsStart(id, keyCode)
	local skill = ClassesCfg.SkillById[id]
	if not skill or State.drawing or (State.cooldowns[id] or 0) > os.clock() then
		return false
	end
	if (player:GetAttribute("SP") or 0) < skill.sp then
		UI.Toast("Not enough SP", "bad")
		return false
	end
	local r = root()
	if not r then
		return false
	end
	local cfg = require(Shared.Config.Fruits).GlassStairs
	local FruitFX = require(script.Parent.FruitFX)
	local dr = { id = id }
	State.drawing = dr
	State.cooldowns[id] = os.clock() + skill.cd
	State.Fire("cooldown")
	task.spawn(function()
		local res = Net.Request("StairsStart", { skillId = id })
		if not res.ok then
			if State.drawing == dr then
				State.drawing = nil
			end
			dr.dead = true
			State.cooldowns[id] = 0
			State.Fire("cooldown")
			if res.msg and res.msg ~= "On cooldown" then
				UI.Toast(res.msg, "bad")
			end
		end
	end)
	local h = hum()
	if h then
		Anim.Play(h, "Shield_Hold", { fade = 0.08 })
	end
	task.spawn(function()
		local cam = workspace.CurrentCamera
		-- the first step: just ahead of your feet, facing where you point
		local dir0 = aimInfo() or r.CFrame.LookVector
		local last = r.Position - Vector3.new(0, (h and h.HipHeight or 2) + r.Size.Y / 2 - 0.25, 0) + dir0 * 2
		local lastDir = dir0
		local n, pending, lastSend, lastStep = 0, {}, os.clock(), 0
		local t0 = os.clock()
		local fixedAim = keyCode == nil and select(2, aimInfo()) or nil
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local function addStep(pos, dir)
			n += 1
			FruitFX.StairStep(pos, dir, true)
			table.insert(pending, pos)
			last, lastDir = pos, dir
		end
		addStep(last, dir0)
		while State.drawing == dr and not dr.dead do
			local now = os.clock()
			if now - t0 > (keyCode and (skill.maxHold or 5) or 1.5) or n >= (skill.maxSteps or 32) then
				break
			end
			-- v0.25.81: it runs on SP (every step costs spPerStep): stop when it runs dry
			if (player:GetAttribute("SP") or 0) < (skill.spPerStep or 0) then
				break
			end
			if keyCode and not UserInputService:IsKeyDown(keyCode) then
				break
			end
			-- where the pointer is: the spot it touches, or (the sky / far away) a point as far out as the stairs' end
			local target = fixedAim
			if not target then
				local vp = cam.ViewportSize
				local pt = UserInputService.MouseEnabled and UserInputService:GetMouseLocation() or Vector2.new(vp.X / 2, vp.Y / 2)
				local ray = cam:ViewportPointToRay(pt.X, pt.Y)
				params.FilterDescendantsInstances = { char(), workspace:FindFirstChild("ClientFX"), workspace:FindFirstChild("VoxelFX"), workspace:FindFirstChild("GVStairs") }
				local reach = (last - ray.Origin).Magnitude + 10
				local hit = workspace:Raycast(ray.Origin, ray.Direction * math.min(reach, 400), params)
				target = hit and hit.Position or (ray.Origin + ray.Direction * reach)
			end
			local off = target - last
			local flat = off * Vector3.new(1, 0, 1)
			if off.Magnitude > cfg.Run and now - lastStep > 0.045 then
				local dir = flat.Magnitude > 0.3 and flat.Unit or lastDir
				local runs = math.max(1, flat.Magnitude / cfg.Run)
				local rise = math.clamp(off.Y / runs, -cfg.Rise, cfg.Rise)
				addStep(last + dir * cfg.Run + Vector3.new(0, rise, 0), dir)
				lastStep = now
			end
			if #pending > 0 and (now - lastSend > 0.12) then
				local batch = pending
				pending = {}
				lastSend = now
				task.spawn(Net.Request, "StairStep", { pts = batch })
			end
			RunService.Heartbeat:Wait()
		end
		if #pending > 0 then
			task.spawn(Net.Request, "StairStep", { pts = pending })
		end
		if State.drawing == dr then
			State.drawing = nil
		end
		if h then
			Anim.Stop(h, "Shield_Hold", 0.15)
		end
	end)
	return true
end

-- charge (v0.25.65, docs/Plan-Fruits-v2.md): 0..1 for skills with `charge = true` (how long the key was held)
-- ===== 0.1.85 wheels (UI/Wheel): held = fn() -> still held (keys / gamepad), touch = the finger (HUD) =====
local SWORDISH = { Sword = true, DualSword = true, TriSword = true }
local HOLD = 0.25 -- a key held this long opens its wheel
function Combat.SwordWheel(held, touch)
	local p = State.profile
	if not p or not SWORDISH[weaponType() or ""] then
		return false
	end
	local Styles = require(Shared.Config.SwordStyles)
	local items = {}
	for _, id in ipairs(Styles.Order) do
		local st = Styles.Styles[id]
		local ok = Styles.Learned(p, id)
		table.insert(items, { id = id, label = st.name, icon = st.icon, color = Color3.fromRGB(150, 200, 255), locked = not ok, sub = ok and (id == Styles.Current(p) and "In use" or st.desc) or SN.Text("Learn it from the sword master on Whetstone Isle") })
	end
	require(script.Parent.Parent.UI.Wheel).Open({ title = "Swords", items = items, held = held, touch = touch, onPick = function(id)
		if id ~= Styles.Current(p) then
			local res = Net.Request("SwordStyle", { op = "use", style = id })
			if res and res.msg then
				UI.Toast(res.msg, res.ok and "good" or "bad")
			end
		end
	end })
	return true
end
function Combat.GearWheel(held, touch)
	local p = State.profile
	local sk = ClassesCfg.SkillById.F_GearUp
	if not p or not p.fruit or p.fruit.id ~= "Bounce" or not sk then
		return false
	end
	local m = p.fruit.mastery or 0
	local pink = Color3.fromRGB(255, 150, 200)
	local items = { { id = "Base", label = "Base", icon = "fruit_bounce", color = Color3.fromRGB(200, 200, 210), sub = "End your Gear" } }
	table.insert(items, { id = "Gear2", label = require(Shared.Config.Bounce).Names.Gear2, icon = "fruit_bounce", color = pink, locked = m < (sk.mastery or 0), sub = m < (sk.mastery or 0) and ("Fruit Mastery " .. sk.mastery) or sk.desc })
	for _, f in ipairs({ "Gear3", "Gear4", "Gear5" }) do
		local fd = sk.forms[f]
		if fd then
			-- 0.1.253 (owner): questLock = shown locked until its unlock quest exists (Gear 4, Gear 5)
			local locked = fd.questLock == true or m < fd.mastery
			local sub = fd.questLock and "Unlocks with a quest (coming later)" or (m < fd.mastery and ("Fruit Mastery " .. fd.mastery)) or fd.desc
			table.insert(items, { id = f, label = fd.name, icon = "fruit_bounce", color = pink, locked = locked, sub = sub })
		end
	end
	require(script.Parent.Parent.UI.Wheel).Open({ title = require(Shared.Config.Bounce).Names.Gear, items = items, held = held, touch = touch, onPick = function(id)
		if id == "Base" then
			Net.Request("GearOff")
		else
			Combat.CastSkill("F_GearUp", nil, nil, nil, id ~= "Gear2" and id or nil)
		end
	end })
	return true
end

function Combat.CastSkill(skillId, targetModel, aim, charge, form)
	local skill = ClassesCfg.SkillById[skillId]
	if not skill or busyHands() then
		return false
	end
	if skill.kind == "ShipBottle" then
		return require(script.Parent.ShipBottle).Use() -- 0.1.48-remake: uncork / bottle up your ship
	end
	if skill.kind == "HeldMap" then
		return require(script.Parent.HeldMap).Toggle() -- 0.1.68-remake: hold the sea chart up / put it away
	end
	if skill.kind == "EchoConch" then
		return require(script.Parent.EchoConch).Toggle() -- U5: the talk / shop window
	end
	local pk = require(script.Parent.Parkour).Mode()
	if pk and pk ~= "slide" then
		return false -- remake R1: hands are busy on the wall
	end
	require(script.Parent.Guard).Lower() -- remake R1: so does a skill
	if skill.kind == "Stairs" then
		return Combat.StairsStart(skillId)
	end
	if skill.kind == "Channel" or skill.hold then
		-- a tap / Auto Battle: hold it for a moment, then release (0.1.365 hold skills: Config/Hitboxes hold.tap s)
		if Combat.ChannelStart(skillId) then
			local ch = State.channel
			local tap = skill.hold and require(Shared.Config.Hitboxes).HoldOf(skill).tap or require(Shared.Config.Fruits).Channel.TapHold
			task.delay(tap, function()
				if State.channel == ch then
					Combat.ChannelEnd()
				end
			end)
		end
		return true
	end
	local now = os.clock()
	local cdId = form and (skillId .. ":" .. form) or skillId -- 0.1.366: each Gear form cools down on its own (server too)
	if (State.cooldowns[cdId] or 0) > now then
		return false
	end
	if (player:GetAttribute("SP") or 0) < skill.sp then
		UI.Toast("Not enough SP", "bad")
		return false
	end
	local target = targetModel or State.target
	local payload = { skillId = skillId, form = form } -- form: 0.1.85 Bounce Gear wheel (Gear3 / Gear4)
	if skill.charge then
		payload.charge = math.clamp(charge or (State.auto and 0.25 or 0), 0, 1)
	end
	local kind = skill.kind
	-- on a ship skills always fire along the aim (v0.25.17: Auto mode needed a monster target, and at sea there are ships)
	if (not State.auto or onShip()) and not targetModel and (kind == "Melee" or kind == "Ranged" or kind == "GroundAoE" or kind == "Dash") then
		-- manual mode: aim with the pointer / crosshair, turn that way, fire even with nothing there
		local dir, pos, mob, dir3 = aimInfo()
		if aim then
			dir, pos, mob, dir3 = aim[1], aim[2], aim[3], aim[4] -- a touch aim (Combat.TouchAim)
		end
		local r = root()
		if dir and r then
			local aimed = kind ~= "GroundAoE" and aimedTarget(dir, mob, skill.range or 10) or nil
			local face = aimed and ((aimed.PrimaryPart.Position - r.Position) * Vector3.new(1, 0, 1)) or dir
			if face.Magnitude > 0.1 then
				turnTo(r, r.Position + face.Unit)
			end
			if kind == "GroundAoE" then
				local off = pos - r.Position
				local range = skill.range or 40
				if off.Magnitude > range then
					pos = r.Position + off.Unit * range
				end
				payload.pos = pos
			elseif aimed then
				payload.target = aimed
				payload.pos = aimed.PrimaryPart.Position
				if aimed ~= State.target then
					Combat.SetTarget(aimed)
				end
			else
				payload.dir = dir3 or dir
			end
			State.cooldowns[cdId] = now + cdOf(skill)
			State.Fire("cooldown")
			task.spawn(function()
				local res = Net.Request("CastSkill", payload)
				if not res.ok then
					State.cooldowns[cdId] = 0
					State.Fire("cooldown")
					if res.msg and res.msg ~= "On cooldown" then
						UI.Toast(res.msg, "bad")
					end
				end
			end)
			return true
		end
	end
	if kind == "Dash" and alive(target) then
		payload.target = target -- dash toward the target; without one it dashes straight ahead
	end
	if kind == "Melee" or kind == "Ranged" or kind == "GroundAoE" then
		if not alive(target) then
			UI.Toast("Select a target first", "info")
			return false
		end
		payload.target = target
		payload.pos = target.PrimaryPart.Position
		local r = root()
		local range = (skill.range or 10)
		if r and Reach.Gap(r.Position, target) > range + 2 then
			if State.auto then
				local h = hum()
				if h then
					h:MoveTo(Reach.Closest(r.Position, target))
				end
			else
				UI.Toast("Too far: get closer", "info")
			end
			return false
		end
	end
	State.cooldowns[cdId] = now + cdOf(skill) -- optimistic
	State.Fire("cooldown")
	task.spawn(function()
		local res = Net.Request("CastSkill", payload)
		if not res.ok then
			State.cooldowns[cdId] = 0
			State.Fire("cooldown")
			if res.msg and res.msg ~= "On cooldown" then
				UI.Toast(res.msg, "bad")
			end
		end
	end)
	return true
end

-- Pick the monster under a screen point (InputObject.Position space, which excludes the top-bar inset).
-- 1) exact raycast through the click; 2) if that misses, the monster whose body is closest on screen within a
-- forgiving radius, so small crabs and fast taps on phones still connect.
local SOFT_RADIUS_PX = 70
function Combat.PickMob(screenPos)
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local ray = cam:ScreenPointToRay(screenPos.X, screenPos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char(), workspace:FindFirstChild("ClientFX"), workspace:FindFirstChild("ReadabilityFX") }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	local m = hit and mobModel(hit.Instance)
	if m and alive(m) then
		return m
	end
	local best, bestD = nil, math.huge
	for _, mob in ipairs(mobList()) do
		if alive(mob) and mob:GetAttribute("MonsterId") ~= "FortCore" then
			local _, size = mob:GetBoundingBox()
			local center = mob.PrimaryPart.Position
			local sp, onScreen = cam:WorldToScreenPoint(center)
			if onScreen and sp.Z > 0 then
				-- grow the radius with the monster's on-screen size
				local edge = cam:WorldToScreenPoint(center + cam.CFrame.RightVector * size.Magnitude * 0.5)
				local bodyPx = (Vector2.new(edge.X, edge.Y) - Vector2.new(sp.X, sp.Y)).Magnitude
				local d = (Vector2.new(sp.X, sp.Y) - screenPos).Magnitude
				if d < SOFT_RADIUS_PX + bodyPx and d - bodyPx < bestD then
					best, bestD = mob, d - bodyPx
				end
			end
		end
	end
	return best
end

-- ===== Manual mode =====
local function attackReach()
	return (WeaponRange[weaponType()] or 8) + 2.5 -- the server allows a little more (lag)
end

-- what a swing should hit: the monster under the pointer, the current target, else the closest one within reach
-- (monsters in front of you win over ones behind)
-- the flat way a manual swing goes: toward the pointer on the ground (screenPos), else the way you face
local function pointerDir(r, screenPos)
	local dir = r.CFrame.LookVector
	local cam = workspace.CurrentCamera
	if screenPos and cam then
		local ray = cam:ScreenPointToRay(screenPos.X, screenPos.Y)
		if math.abs(ray.Direction.Y) > 1e-3 then
			local t = (r.Position.Y - 2.5 - ray.Origin.Y) / ray.Direction.Y
			if t > 0 then
				local hitPos = ray.Origin + ray.Direction * t
				local flat = Vector3.new(hitPos.X - r.Position.X, 0, hitPos.Z - r.Position.Z)
				if flat.Magnitude > 1 then
					dir = flat.Unit
				end
			end
		end
	end
	return Hitbox.Flat(dir) or Vector3.new(0, 0, -1)
end
-- 0.1.365: the same frontal box the server hits with (Config/Hitboxes, per weapon), toward `dir`
local function inSwingBox(r, dir, model)
	local HB = require(Shared.Config.Hitboxes)
	local size = (HB.Weapon[weaponType() or ""] or HB.Default) + HB.Slack
	local cf = Hitbox.Front(r.Position, dir, size, HB.Back)
	return Hitbox.Touches(cf, size, model)
end
local function manualTarget(screenPos)
	local r = root()
	if not r then
		return nil
	end
	local reach = attackReach()
	local picked = screenPos and Combat.PickMob(screenPos)
	if picked and Reach.Gap(r.Position, picked) <= reach then
		return picked
	end
	-- 0.1.365: otherwise only what is in the swing's box toward the pointer (nothing behind you), nearest first
	local dir = pointerDir(r, screenPos)
	if alive(State.target) and inSwingBox(r, dir, State.target) then
		return State.target
	end
	local best, bestScore
	for _, m in ipairs(mobList()) do
		if alive(m) and m:GetAttribute("MonsterId") ~= "FortCore" then
			local gap = Reach.Gap(r.Position, m)
			if gap <= reach + 4 and inSwingBox(r, dir, m) then
				if not bestScore or gap < bestScore then
					best, bestScore = m, gap
				end
			end
		end
	end
	local look = dir
	-- 0.1.44 open PvP: other players count too while both of you are out of a safe zone (server attr PvPOk;
	-- CombatService.resolveTarget still checks PvPService.CanFight)
	if player:GetAttribute("PvPOk") then
		for _, pl in ipairs(Players:GetPlayers()) do
			local c = pl ~= player and pl:GetAttribute("PvPOk") and pl.Character
			local hh = c and c:FindFirstChildOfClass("Humanoid")
			if hh and hh.Health > 0 and c.PrimaryPart and not c:GetAttribute("Downed") then
				local gap = Reach.Gap(r.Position, c)
				if gap <= reach + 4 and inSwingBox(r, dir, c) then -- 0.1.365: in front only
					local to = (c.PrimaryPart.Position - r.Position) * Vector3.new(1, 0, 1)
					local facing = to.Magnitude > 0.1 and look:Dot(to.Unit) or 1
					local score = gap - facing * 4
					if not bestScore or score < bestScore then
						best, bestScore = c, score
					end
				end
			end
		end
	end
	return best
end

-- 0.1.133 projectiles: the world point a shot is aimed at: under the pointer (screenPos = InputObject.Position, inset
-- excluded -> ScreenPointToRay), else the mouse / the screen center with Shift Lock or touch (aimInfo); the server
-- traces the real flight (walls, drop) from there
local function shotAim(screenPos)
	local cam = workspace.CurrentCamera
	local ray
	if screenPos and cam then
		ray = cam:ScreenPointToRay(screenPos.X, screenPos.Y)
	elseif cam then
		local vp = cam.ViewportSize
		local pt = UserInputService.MouseEnabled and UserInputService:GetMouseLocation() or Vector2.new(vp.X / 2, vp.Y / 2)
		ray = cam:ViewportPointToRay(pt.X, pt.Y)
	end
	if not ray then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char(), workspace:FindFirstChild("ClientFX"), workspace:FindFirstChild("VoxelFX"), workspace:FindFirstChild("ReadabilityFX") }
	params.IgnoreWater = true
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	return hit and hit.Position or (ray.Origin + ray.Direction * 300)
end
Combat.ShotAim = shotAim

-- 0.1.209 (owner): a charged slingshot shot (SlingCharge.Release): c = 0..1 how far the band was stretched. Waits a
-- moment for the attack gap if you let go too early, then fires at the pointer (nil = the mouse / screen center).
function Combat.ChargedShot(screenPos, c)
	local d = State.derived
	local interval = d and d.attackInterval or 1.2
	task.spawn(function()
		local giveUp = os.clock() + 0.6
		while not m1Ready(interval) do
			if os.clock() > giveUp then
				require(script.Parent.SlingCharge).Slack()
				return
			end
			task.wait()
		end
		local r, h = root(), hum()
		if not r or not h or h.Health <= 0 then
			return
		end
		local picked = screenPos and Combat.PickMob(screenPos)
		if picked and picked ~= State.target then
			Combat.SetTarget(picked)
		end
		local aim = shotAim(screenPos)
		if not aim then
			require(script.Parent.SlingCharge).Slack()
			return
		end
		local perfect = m1Swing(interval)
		turnTo(r, Vector3.new(aim.X, r.Position.Y, aim.Z))
		Net.Request("Attack", { aim = aim, target = picked, perfect = perfect or nil, charge = c })
	end)
end

-- one swing (rate-limited to your attack speed); screenPos = pointer position or nil (attack button)
function Combat.ManualAttack(screenPos)
	if State.auto or State.build.active or player:GetAttribute("Vending") or atHelm() then
		return
	end
	local r, h = root(), hum()
	if not r or not h or h.Health <= 0 then
		return
	end
	-- 0.1.133: a shooting weapon fires where you point, target or not (the shot stops on walls, drops with range)
	if WeaponInfo.ShotOf(State.profile) then
		local d = State.derived
		local interval = d and d.attackInterval or 1.2
		if not m1Ready(interval) then
			return
		end
		local picked = screenPos and Combat.PickMob(screenPos)
		if picked and picked ~= State.target then
			Combat.SetTarget(picked)
		end
		local aim = shotAim(screenPos)
		if not aim and alive(State.target) then
			aim = State.target.PrimaryPart and State.target.PrimaryPart.Position
		end
		if not aim then
			return
		end
		local perfect = m1Swing(interval)
		turnTo(r, Vector3.new(aim.X, r.Position.Y, aim.Z))
		task.spawn(Net.Request, "Attack", { aim = aim, target = picked, perfect = perfect or nil })
		return
	end
	local target = manualTarget(screenPos)
	if not target then
		-- nothing in reach: still select what you clicked (HP bar, skills), never walk there, and swing anyway:
		-- toward the pointer, else the way you face (v0.22.8)
		local picked = screenPos and Combat.PickMob(screenPos)
		if picked and picked ~= State.target then
			Combat.SetTarget(picked)
		end
		local d = State.derived
		if not m1Ready(d and d.attackInterval or 1.2) then
			return
		end
		m1Swing(d and d.attackInterval or 1.2)
		-- an NPC hull in reach takes the blow (v0.25.42, owner: wreck ships by hand, not only with cannons)
		for _, s in ipairs(workspace:FindFirstChild("Ships") and workspace.Ships:GetChildren() or {}) do
			if s:GetAttribute("NPC") and s.PrimaryPart and (s:GetAttribute("HP") or 0) > 0 and Reach.Gap(r.Position, s) <= attackReach() then
				local sp = s.PrimaryPart.Position
				turnTo(r, Vector3.new(sp.X, r.Position.Y, sp.Z))
				task.spawn(Net.Request, "Attack", { target = s.PrimaryPart })
				return
			end
		end
		local dir = pointerDir(r, screenPos)
		turnTo(r, r.Position + Vector3.new(dir.X, 0, dir.Z))
		task.spawn(Net.Request, "Swing", { dir = dir })
		return
	end
	if target ~= State.target and not Players:GetPlayerFromCharacter(target) then
		Combat.SetTarget(target)
	end
	local d = State.derived
	local interval = d and d.attackInterval or 1.2
	if not m1Ready(interval) then
		return
	end
	local perfect = m1Swing(interval)
	local tpos = target.PrimaryPart.Position
	local lookAt = Vector3.new(tpos.X, r.Position.Y, tpos.Z)
	if (lookAt - r.Position).Magnitude > 0.5 then
		turnTo(r, lookAt)
	end
	task.spawn(Net.Request, "Attack", { target = target, perfect = perfect or nil })
end

function Combat.ClickAt(screenPos)
	if State.build.active or atHelm() then
		return
	end
	local pos = Vector2.new(screenPos.X, screenPos.Y)
	if State.auto then
		-- Auto Battle: a click picks what it fights next
		local m = Combat.PickMob(pos)
		if m then
			Combat.SetTarget(m)
		end
		return
	end
	Combat.ManualAttack(pos)
end

-- Chase the target, then attack at the ASPD interval
local function engage(target, useSkills)
	local r, h = root(), hum()
	if not r or not h or h.Health <= 0 or not alive(target) then
		return false
	end
	local wType = weaponType()
	local range = WeaponRange[wType] or 9
	local tpos = target.PrimaryPart.Position
	-- distance to the target's BODY (big bosses have their root high up in the middle)
	local near = Reach.Closest(r.Position, target)
	local dist = Reach.Gap(r.Position, target)
	-- Auto skills: every ready skill of the sets ticked for Auto (v0.25.71, Shared/Modules/SkillSets)
	if useSkills and State.profile then
		local ids = {}
		for n = 1, #SkillSets.Sets do
			if SkillSets.Auto(State.profile, n) and SkillSets.Open(State.profile, n) then
				for _, e in ipairs(SkillSets.Skills(State.profile, n)) do
					if e.ready then
						table.insert(ids, e.skill.id)
					end
				end
			end
		end
		for _, id in ipairs(ids) do
			do
				local s = ClassesCfg.SkillById[id]
				if s and s.kind ~= "Stairs" and s.kind ~= "ShipBottle" and s.kind ~= "HeldMap" and s.kind ~= "EchoConch" and (State.cooldowns[id] or 0) <= os.clock() and (player:GetAttribute("SP") or 0) >= s.sp then
					local srange = s.range or 0
					if s.kind == "AoE" or s.kind == "Roar" then
						srange = (s.radius or 10) - 2
					elseif s.kind == "Channel" then
						srange = 8
					end
					if s.kind == "Buff" or s.kind == "PartyBuff" then
						if not string.find(player:GetAttribute("Buffs") or "", id) then
							Combat.CastSkill(id, target)
							return true
						end
					elseif s.kind == "Heal" or s.kind == "PartyHeal" then
						if h.Health / h.MaxHealth < 0.6 then
							Combat.CastSkill(id, target)
							return true
						end
					elseif dist <= srange then
						Combat.CastSkill(id, target)
						return true
					end
				end
			end
		end
	end
	if dist > range - 1.5 then
		local flat = Vector3.new(near.X, r.Position.Y, near.Z)
		local away = r.Position - flat
		h:MoveTo(away.Magnitude > 0.1 and (flat + away.Unit * math.min(range * 0.4, away.Magnitude)) or flat)
		return true
	end
	local d = State.derived
	local interval = d and d.attackInterval or 1.2
	if m1Ready(interval) then
		m1Swing(interval)
		local look = Vector3.new(tpos.X, r.Position.Y, tpos.Z)
		if (look - r.Position).Magnitude > 0.5 then
			turnTo(r, look)
		end
		task.spawn(Net.Request, "Attack", { target = target })
	end
	return true
end

-- Give up on targets that are too far away or that we cannot get closer to (on a cliff, across water...)
local function maxChase()
	return State.SearchRadius() + 30
end
local chase = { target = nil, best = math.huge, since = 0 }
local function shouldDrop(target)
	local r = root()
	if not r or not alive(target) then
		return true
	end
	local d = Reach.Gap(r.Position, target)
	if d > maxChase() then
		return true
	end
	local reach = (WeaponRange[weaponType()] or 9) + 2
	if chase.target ~= target then
		chase.target, chase.best, chase.since = target, d, os.clock()
		return false
	end
	if d <= reach then
		chase.since = os.clock() -- in range and fighting: not stuck
	elseif d < chase.best - 1.5 then
		chase.best, chase.since = d, os.clock()
	elseif os.clock() - chase.since > 3.5 then
		return true -- no progress for 3.5 s while out of range: unreachable
	end
	return false
end

local function findNearestMob(center, radius, exclude)
	local best, bestD = nil, radius
	local aboard = onShip(true) -- sailing your own ship: Auto Battle never walks you off it after enemy crew
	for _, m in ipairs(mobList()) do
		if alive(m) and m ~= exclude and m:GetAttribute("MonsterId") ~= "FortCore" and not (aboard and CollectionService:HasTag(m, "ShipCrew")) then
			local d = (m.PrimaryPart.Position - center).Magnitude
			-- monsters already attacking you count as closer, so Auto Battle defends itself first
			if m:GetAttribute("TargetId") == player.UserId then
				d *= 0.5
			end
			if d < bestD then
				best, bestD = m, d
			end
		end
	end
	return best
end

function Combat.SetAuto(on)
	if on and GameConfig.AutoBattle.Enabled == false then
		on = false -- remake (owner): no Auto Battle, you fight yourself
		if not State.auto then
			return
		end
	end
	State.auto = on
	local r = root()
	anchor = on and r and r.Position or nil
	State.Fire("auto")
	UI.Notice(on and "AUTO BATTLE ON" or "AUTO BATTLE OFF", on and UI.Theme.Green or UI.Theme.Grey)
	if on then
		task.spawn(Net.Request, "QuestPing", { kind = "Auto" })
	end
end

-- ===== Dash (Q) =====
-- The character's physics belong to this client, so the burst happens here (instant, no lag); the server only checks
-- the cooldown and tells everyone else to draw the streak.
Combat.dashReadyAt = 0
-- 0.1.92 C2 Agile: gear with dashCut shortens it (PlayerService sets the DashCut attribute)
function Combat.DashCooldown()
	return GameConfig.Dash.Cooldown * (1 - (game:GetService("Players").LocalPlayer:GetAttribute("DashCut") or 0))
end
function Combat.Dash()
	-- v0.25.27 (owner): ONE dash on the ground, in a jump and in flight: same cooldown, trail and server FX
	local Flight = require(script.Parent.Flight)
	local r, h = root(), hum()
	local cfg = GameConfig.Dash
	if not r or not h or h.Health <= 0 or os.clock() < Combat.dashReadyAt then
		return
	end
	-- 0.1.339 (owner): Q in the water = a duck dive at the surface / a burst kick under water (Controllers/Swim)
	local Swim = require(script.Parent.Swim)
	if Swim.IsSwimming() then
		Swim.DiveDash()
		return
	end
	if h.Sit or h:GetState() == Enum.HumanoidStateType.Swimming or h:GetAttribute("Stunned") or (h.Parent and h.Parent:GetAttribute("Downed")) or busyHands() then
		return -- 0.1.100 (owner): no dash while knocked down
	end
	-- remake R1 parkour: the dash key just before a big landing = a roll (no stamina); no dash off a wall
	local Parkour = require(script.Parent.Parkour)
	if Parkour.Busy() or Parkour.TryRoll() then
		return
	end
	-- remake R1: a dash costs stamina, drops the guard and gives the server's i-frames (GuardService.OnDash)
	if GameConfig.Stamina.Dash > 0 and not require(script.Parent.Stamina).Use(GameConfig.Stamina.Dash) then -- 0.1.44: free
		return
	end
	require(script.Parent.Guard).Lower(true)
	Combat.dashReadyAt = os.clock() + Combat.DashCooldown()
	if Flight.IsFlying() then
		-- flying: a burst along where the camera looks, added to the flight velocity and fading out (momentum)
		local look = workspace.CurrentCamera.CFrame.LookVector
		Flight.Shove(look * cfg.Speed)
		require(script.Parent.VFX).Afterimages(r.Parent, cfg.Duration + 0.06, 0.03)
		task.spawn(Net.Request, "Dash", { dir = look })
		return
	end
	local dir = h.MoveDirection
	if dir.Magnitude < 0.1 then
		dir = r.CFrame.LookVector
	end
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	local att = Instance.new("Attachment")
	att.Parent = r
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.MaxForce = math.huge
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	-- 0.1.366 Gear 2 dash (owner): a faster warp, the body flickers out and a pink afterimage stays (FruitFX.Gear2Dash)
	local gear2 = player:GetAttribute("Fruit") == "Bounce" and Combat.Pumped()
	lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * cfg.Speed * (gear2 and require(Shared.Config.Bounce).Gear2.Dash.SpeedMult or 1)
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.Parent = r
	turnTo(r, r.Position + dir)
	-- v0.25.148 (owner: dashing into a prop sent the character tumbling): no trip states during the burst, and the
	-- burst ends at a wall (ray ahead) instead of shoving the legs into it
	local TRIP = { Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll }
	for _, s in ipairs(TRIP) do
		h:SetStateEnabled(s, false)
	end
	local rayP = RaycastParams.new()
	rayP.FilterType = Enum.RaycastFilterType.Exclude
	rayP.FilterDescendantsInstances = { r.Parent, workspace:FindFirstChild("Monsters") }
	local wallConn
	wallConn = RunService.Heartbeat:Connect(function()
		if not lv.Parent then
			wallConn:Disconnect()
			return
		end
		for _, y in ipairs({ -1.6, 0 }) do -- knee and chest height
			local hit = workspace:Raycast(r.Position + Vector3.new(0, y, 0), dir * 4, rayP)
			if hit and hit.Normal.Y < 0.6 and hit.Instance.CanCollide then
				lv:Destroy()
				att:Destroy()
				r.AssemblyLinearVelocity = Vector3.new(0, r.AssemblyLinearVelocity.Y, 0)
				wallConn:Disconnect()
				return
			end
		end
	end)
	task.delay(cfg.Duration + 0.35, function()
		if h.Parent and not h.Parent:GetAttribute("Downed") then
			for _, s in ipairs(TRIP) do
				h:SetStateEnabled(s, true)
			end
		end
	end)
	-- ghost trail right away (others see it from the Dash FX) and a quick FOV kick
	local char = r.Parent
	if gear2 then
		require(script.Parent.FruitFX).Gear2Dash(char, r.Position, dir)
		Combat.RhythmPop(require(Shared.Config.Bounce).Names.Gear2Dash, Color3.fromRGB(255, 150, 200)) -- "Soru" (owner name)
	else
		require(script.Parent.VFX).Afterimages(char, cfg.Duration + 0.02, 0.03)
	end
	local cam = workspace.CurrentCamera
	local fov0 = cam.FieldOfView
	TweenService:Create(cam, TweenInfo.new(cfg.Duration * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = fov0 + 9 }):Play()
	task.delay(cfg.Duration, function()
		lv:Destroy()
		att:Destroy()
		-- v0.25.27 (owner): no hard stop, the body keeps its momentum and slows down by itself
		TweenService:Create(cam, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = fov0 }):Play()
	end)
	task.spawn(Net.Request, "Dash", { dir = dir })
end

function Combat.ToggleAuto()
	Combat.SetAuto(not State.auto)
end

-- v0.25.55 (owner): F1 = HP potion, F2 = SP potion. Each uses the item picked in its gear popup (settings.hpItem /
-- spItem; "Auto" = the smallest one you own that fills the gap, else the biggest) and drinks by itself below
-- settings.hpPct / spPct (0 = off), in Auto Battle and manual play alike (the old "Eat below" only ran in Auto).
local ItemDB = require(Shared.Modules.ItemDB)
Combat.POTION_DEFAULT = { hp = "MeatOnBone", sp = "TangerineJuice" }
Combat.POTION_PCT = { hp = 50, sp = 30 }
local function potionPower(def, kind)
	return def and def.kind == "Consumable" and not def.special and (kind == "hp" and def.heal or def.healSp) or nil
end
Combat.PotionPower = potionPower
-- every potion of that kind in the bag: { id, power, qty }, weakest first
function Combat.PotionsOwned(kind)
	local p = State.profile
	local byId, list = {}, {}
	for _, e in ipairs(p and p.inventory or {}) do
		local def = ItemDB.ForEntry(e)
		local power = potionPower(def, kind)
		if power then
			if not byId[e.id] then
				byId[e.id] = { id = e.id, power = power, qty = 0 }
				table.insert(list, byId[e.id])
			end
			byId[e.id].qty += e.qty or 1
		end
	end
	table.sort(list, function(a, b)
		return a.power < b.power
	end)
	return list, byId
end
local function missing(kind)
	if kind == "hp" then
		local h = hum()
		return h and h.MaxHealth > 0 and 1 - h.Health / h.MaxHealth or 0
	end
	return 1 - (player:GetAttribute("SP") or 0) / math.max(1, player:GetAttribute("MaxSP") or 1)
end
-- the item a slot would use now (nil = none owned) + the item it shows
function Combat.PotionPick(kind)
	local s = State.profile and State.profile.settings or {}
	local pref = s[kind .. "Item"] or "Auto"
	local list, byId = Combat.PotionsOwned(kind)
	if pref ~= "Auto" then
		return byId[pref] and pref or nil, pref
	end
	if #list == 0 then
		return nil, Combat.POTION_DEFAULT[kind]
	end
	local gap = missing(kind)
	for _, it in ipairs(list) do
		if it.power >= gap then
			return it.id, it.id
		end
	end
	return list[#list].id, list[#list].id
end
local lastDrink = { hp = 0, sp = 0 }
function Combat.UsePotion(kind, auto)
	local id = Combat.PotionPick(kind)
	if not id then
		if not auto then
			UI.Toast(kind == "hp" and "No HP potions in your bag" or "No SP potions in your bag", "bad")
		end
		return
	end
	if os.clock() - lastDrink[kind] < 0.4 then
		return
	end
	lastDrink[kind] = os.clock()
	task.spawn(function()
		local res = Net.Request("UseItem", { id = id })
		if not res.ok and res.msg and not auto and res.msg ~= "On cooldown" then
			UI.Toast(tostring(res.msg), "bad")
		end
	end)
end

local function autoPotion()
	local h = hum()
	local p = State.profile
	local c = player.Character
	if not h or not p or h.Health <= 0 or (c and c:GetAttribute("Downed")) then
		return
	end
	local s = p.settings or {}
	for _, kind in ipairs({ "hp", "sp" }) do
		local pct = s[kind .. "Pct"] or Combat.POTION_PCT[kind]
		if pct > 0 and (1 - missing(kind)) * 100 < pct and os.clock() - lastDrink[kind] > 1.5 then
			Combat.UsePotion(kind, true)
		end
	end
end

local function tick()
	if busy then
		return
	end
	busy = true
	local r = root()
	if r and not player:GetAttribute("Vending") and not State.build.active then
		autoPotion()
		if State.auto then
			if not onShip() then
				if anchor and (r.Position - anchor).Magnitude > GameConfig.AutoBattle.LeashRadius then
					Combat.SetTarget(nil)
					local h = hum()
					if h then
						h:MoveTo(anchor)
					end
				else
					if State.target and alive(State.target) and shouldDrop(State.target) then
						Combat.SetTarget(findNearestMob(r.Position, State.SearchRadius(), State.target))
					elseif not alive(State.target) then
						Combat.SetTarget(findNearestMob(r.Position, State.SearchRadius()))
					end
					if State.target then
						engage(State.target, true)
					end
				end
			end
		end
		if State.target and not alive(State.target) then
			Combat.SetTarget(nil)
		end
	end
	busy = false
end

-- v0.25.44 (owner): skill keys are rebindable (Controllers/Hotkeys; defaults E R F Z X C, then 1-6)
local Hotkeys = require(script.Parent.Hotkeys)
local ITEM_KEYS = { Enum.KeyCode.F1, Enum.KeyCode.F2 } -- v0.25.55: F1 = HP potion, F2 = SP potion
Combat.SKILL_KEY_LABELS = setmetatable({}, {
	__index = function(_, i)
		return Hotkeys.Label("Skill" .. i)
	end,
})

-- 0.1.207 (owner: a normal Roblox hotbar, Shared/Modules/Hotbar): keys 1-0 pick what is in your hands, the same key
-- again puts it away. The skill row (E R V Z X C) = the skills of the thing in hand (SkillSets.ForHeld): fists / a
-- weapon = its arts + the common skills, the fruit = its skills, a Toki = its skills, a tool / empty hands = none.
-- State.held = the key in hand (set at once here, the server agrees in Hold; p.held comes back in the profile).
local Hotbar = require(Shared.Modules.Hotbar)
State.held = nil
function Combat.Held()
	local p = State.profile
	if State.held == nil then
		return p and Hotbar.Held(p) or ""
	end
	if State.held ~= "" and p and not Hotbar.Resolve(p, State.held) then
		return "" -- sold / lost what was in hand
	end
	return State.held
end
function Combat.Fights()
	local p = State.profile
	local r = p and Hotbar.Resolve(p, Combat.Held())
	return r ~= nil and r.kind ~= "tool"
end
function Combat.HeldSkills()
	return SkillSets.ForHeld(State.profile, Combat.Held())
end
-- the set index of the thing in hand (Fruit 2, Toki 4-6, fists / weapon 1); nil = nothing
function Combat.ActiveSet()
	local _, n = Combat.HeldSkills()
	return n
end
function Combat.BarId(i)
	local e = (Combat.HeldSkills())[i]
	return e and e.ready and e.skill.id or ""
end
local function closeTools(except)
	local HeldMap = require(script.Parent.HeldMap)
	if except ~= "SeaChart" and HeldMap.IsOpen() then
		HeldMap.Close()
	end
	local Bottle = require(script.Parent.ShipBottle)
	if except ~= "ShipBottle" and Bottle.Busy() then
		Bottle.Use() -- (while picking a spot, Use = cancel)
	end
	local Conch = require(script.Parent.EchoConch)
	if except ~= "EchoConch" and Conch.IsOpen() then
		Conch.Close()
	end
end
-- put `key` in your hands ("" = put away). Tools are used at once (uncork the ship, hold the chart, the conch)
function Combat.Hold(key)
	local p = State.profile
	if not p or State.build.active then
		return
	end
	local r = key ~= "" and Hotbar.Resolve(p, key) or nil
	if key ~= "" and not r then
		return
	end
	local before = Combat.Held()
	closeTools(r and r.kind == "tool" and key or nil)
	State.held = key
	require(script.Parent.Audio).Play(key == "" and "UIClick" or "Equip")
	State.Fire("cooldown") -- the hotbar redraws
	State.Fire("held")
	if r and r.kind == "tool" then
		if key == "SeaChart" then
			require(script.Parent.HeldMap).Open()
		elseif key == "ShipBottle" then
			require(script.Parent.ShipBottle).Use()
		elseif key == "EchoConch" then
			require(script.Parent.EchoConch).Open()
		end
	end
	task.spawn(function()
		local ok, res = Net.Request("Hold", { key = key })
		if ok and type(res) == "table" then
			p.held = res.held
			if type(res.hotbar) == "table" then
				p.hotbar = res.hotbar
			end
		elseif not ok then
			if State.held == key then
				State.held = before
			end
			if type(res) == "string" then
				UI.Toast(res, "bad")
			end
		end
		State.Fire("cooldown")
		State.Fire("held")
	end)
end
-- key n of the hotbar (1..10): pick that slot, or put it away when it is already in hand
function Combat.PressSlot(n)
	local p = State.profile
	if not p then
		return
	end
	local key = Hotbar.Layout(p)[n] or ""
	if key == "" then
		return
	end
	if key == "EchoConch" then
		require(script.Parent.EchoConch).Toggle() -- a window, not something you hold: what is in hand stays
		return
	end
	if Combat.Held() == key then
		-- the key again = put it away (closeTools in Hold cancels a bottle aim / folds the chart)
		Combat.Hold("")
	else
		Combat.Hold(key)
	end
end
-- old callers (Skills window "Sets" tab): set n -> what to hold for it
function Combat.SetActiveSet(n)
	local p = State.profile
	local set = SkillSets.Sets[n]
	if not p or not set then
		return
	end
	if not SkillSets.Open(p, n) then
		UI.Toast(set.id == "Fruit" and SN.Text("Eat a Cursed Fruit to use this set") or (set.name .. ": you do not have it yet"), "bad")
		return
	end
	if set.id == "Fruit" then
		Combat.Hold("Fruit")
	elseif set.toki then
		Combat.Hold("Toki:" .. set.toki)
	else
		local uid = p.equipment and p.equipment.weapon
		Combat.Hold(uid and ("w:" .. uid) or "Fists")
	end
end

-- quick slot i: F1 = HP potion, F2 = SP potion (v0.25.55)
function Combat.UseQuickItem(i)
	Combat.UsePotion(i == 1 and "hp" or "sp")
end

-- dash skills (Fire Dash, Slick Slide...): the server says where, we slide there fast (CombatService CastSkill Dash)
local function skillDash(d)
	local r, h = root(), hum()
	if not r or not h or h.Health <= 0 or typeof(d.dir) ~= "Vector3" then
		return
	end
	local dir = Vector3.new(d.dir.X, 0, d.dir.Z)
	if dir.Magnitude < 0.1 then
		return
	end
	dir = dir.Unit
	local speed = tonumber(d.speed) or 60
	local dur = math.clamp((tonumber(d.dist) or 0) / speed, 0.05, 0.8)
	turnTo(r, r.Position + dir)
	local att = Instance.new("Attachment")
	att.Parent = r
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.MaxForce = math.huge
	-- v0.25.77 (owner: Trick Vault flung you into the sky): drive the whole velocity and never let it climb (running
	-- into a monster with the old plane mode pushed you up its body)
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.VectorVelocity = dir * speed
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.Parent = r
	local conn = RunService.Heartbeat:Connect(function()
		if lv.Parent then
			lv.VectorVelocity = Vector3.new(lv.VectorVelocity.X, math.min(0, r.AssemblyLinearVelocity.Y), lv.VectorVelocity.Z)
		end
	end)
	task.delay(dur, function()
		-- ease out instead of a dead stop
		if lv.Parent then
			lv.VectorVelocity = dir * speed * 0.25
		end
		task.wait(0.08)
		conn:Disconnect()
		lv:Destroy()
		att:Destroy()
	end)
end

-- v0.25.17 (owner): a boss blow knocks you away from it; in the air it pushes the flight instead of dropping you
local function knocked(d)
	local r, h = root(), hum()
	if not r or not h or h.Health <= 0 or typeof(d.dir) ~= "Vector3" then
		return
	end
	local power = tonumber(d.power) or 40
	local Flight = require(script.Parent.Flight)
	if Flight.IsFlying() then
		Flight.Shove(d.dir * power + Vector3.new(0, power * 0.25, 0))
		return
	end
	local att = Instance.new("Attachment")
	att.Parent = r
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.MaxForce = math.huge
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = d.dir * power + Vector3.new(0, power * 0.35, 0)
	lv.Parent = r
	task.delay(0.18, function()
		lv:Destroy()
		att:Destroy()
	end)
end

-- hold-to-aim (v0.25.48, owner): in manual mode a held skill key shows where the skill will go (a line that follows
-- the pointer, or the screen center with Shift Lock, up and down too; a square on the ground for ground skills) and the
-- character turns with it; letting go casts it there. Auto mode and skills without a direction cast on the press.
local AIM_KINDS = { Melee = true, Ranged = true, GroundAoE = true, Dash = true }
local CHARGE_TIME = 1.2 -- seconds of holding for a full charge (server: CombatService CHARGE_BONUS)
-- pumped Bounce moves charge twice as fast (v0.25.69)
local function chargeTime(id)
	local sk = ClassesCfg.SkillById[id]
	return (sk and sk.fruit == "Bounce" and Combat.Pumped()) and CHARGE_TIME * 0.5 or CHARGE_TIME
end
local holding -- { id, slot, conn, line, spot, rot }
local function stopAim()
	if not holding then
		return
	end
	holding.conn:Disconnect()
	holding.line:Destroy()
	holding.spot:Destroy()
	if holding.ballStop then
		holding.ballStop()
	end
	if holding.chargeSnd then
		holding.chargeSnd:Destroy()
	end
	local h = hum()
	if holding.chargeAnim and h then
		-- the release clip (skill `anim`) starts from the same wind-up pose, so a short fade blends straight into it
		Anim.Stop(h, holding.chargeAnim, 0.2)
	end
	if holding.rot and h then
		h.AutoRotate = true
	end
	holding = nil
end
local function aimPart(name, color, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	-- 0.1.365 (owner: no yellow range lines): the aim line / spot only show with Dev -> Show Hitboxes on
	p.Transparency = workspace:GetAttribute("HitboxDebug") and 0.45 or 1
	p.Size = Vector3.new(1, 1, 1)
	p.Parent = parent
	return p
end
-- src (v0.25.50): where the aim comes from. nil = keyboard (pointer / crosshair aim, held while the key is down);
-- a touch = the finger dragged away from the skill button steers it like a joystick, held until the finger lifts
local function touchAim(skill, input, startPos)
	local r = root()
	local cam = workspace.CurrentCamera
	if not r or not cam then
		return nil
	end
	local drag = Vector2.new(input.Position.X, input.Position.Y) - startPos
	if drag.Magnitude < 14 then
		return aimInfo() -- barely moved: straight where the camera looks, like a tap
	end
	local cf = cam.CFrame
	local right = Vector3.new(cf.RightVector.X, 0, cf.RightVector.Z).Unit
	local fwd = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z).Unit
	local dir = (right * drag.X - fwd * drag.Y).Unit -- screen down = toward the camera
	local reach = skill.range or 20
	local pos = r.Position + dir * reach * math.clamp(drag.Magnitude / 150, 0.15, 1) - Vector3.new(0, 2.5, 0)
	-- tilt follows the camera's pitch (looking up aims up)
	local y = math.clamp(cf.LookVector.Y + 0.25, -0.8, 0.8)
	return dir, pos, nil, dir * math.sqrt(1 - y * y) + Vector3.new(0, y, 0)
end

local function startAim(id, slot, src)
	local skill = ClassesCfg.SkillById[id]
	if (State.cooldowns[id] or 0) > os.clock() then
		return
	end
	if (player:GetAttribute("SP") or 0) < skill.sp then
		UI.Toast("Not enough SP", "bad")
		return
	end
	local fx = workspace:FindFirstChild("ClientFX") or workspace
	local hold = { id = id, slot = slot, t0 = os.clock() }
	if skill.charge then
		-- power gathers in the hand while you hold (full at CHARGE_TIME)
		local c = char()
		local hand = c and c:FindFirstChild("RightHand")
		local fdef = skill.fruit and require(Shared.Config.Fruits).ById[skill.fruit]
		local col = fdef and fdef.color or Color3.fromRGB(255, 220, 140)
		pcall(require(script.Parent.VFX).Charge, hand, col, chargeTime(id) + 0.2)
		if skill.chargeAnim == "Blaze_BallCharge" then
			-- v0.25.77 Inferno: a fireball grows over your head while you hold
			local ok, stopBall = pcall(require(script.Parent.FruitFX).ChargeBall, c)
			hold.ballStop = ok and stopBall or nil
		elseif skill.chargeAnim == "Slick_Crouch" then
			-- v0.25.84 Slick Slide: oil drips off the fist and spreads under you while you crouch
			local ok, stopOil = pcall(require(script.Parent.FruitFX).ChargeOil, c)
			hold.ballStop = ok and stopOil or nil
		end
		if id == "F_BarrierBash" then
			-- v0.25.81 Ward Pistol: a glass ball grows round the fist while you hold
			local ok, stopOrb = pcall(require(script.Parent.FruitFX).HoldOrb, c)
			hold.ballStop = ok and stopOrb or nil
		end
		-- 0.1.329: a fruit charge-up hum at the hand while held (Config/Sounds FruitCharge; silent until its id is pasted)
		if skill.fruit then
			hold.chargeSnd = require(script.Parent.Audio).Play3D("FruitCharge", hand or c, { life = 12 })
		end
		if skill.chargeAnim == "Bounce_WindBoth" or skill.chargeAnim == "Blaze_BallCharge" then -- both hands gather power
			pcall(require(script.Parent.VFX).Charge, c and c:FindFirstChild("LeftHand"), col, chargeTime(id) + 0.2)
		end
		-- v0.25.66: the wind-up pose loops while the key is held (replicates: everyone sees the arm pulled back)
		local h = hum()
		if skill.chargeAnim and h then
			Anim.Play(h, skill.chargeAnim, { fade = 0.1 })
			hold.chargeAnim = skill.chargeAnim
		end
	end
	hold.line = aimPart("AimLine", Color3.fromRGB(255, 230, 120), fx)
	hold.spot = aimPart("AimSpot", Color3.fromRGB(255, 150, 60), fx)
	-- v0.25.49 (owner: the aim line stayed after letting go): the key-up event from ContextActionService did not arrive
	-- in Studio, so the key's real state is checked every frame too (whichever sees the release first casts)
	local keyName = not src and Hotkeys.Key("Skill" .. slot)
	local keyCode = keyName and Enum.KeyCode[keyName]
	local startPos = src and Vector2.new(src.Position.X, src.Position.Y)
	hold.conn = RunService.RenderStepped:Connect(function()
		if holding ~= hold then
			return
		end
		local released
		if src then
			released = src.UserInputState == Enum.UserInputState.End or src.UserInputState == Enum.UserInputState.Cancel
		else
			released = not keyCode or not UserInputService:IsKeyDown(keyCode)
		end
		if released then
			stopAim()
			-- the aim shown last frame (a lifted finger has no pointer) + how long it was charged
			Combat.CastSkill(hold.id, nil, hold.aim, (os.clock() - hold.t0) / chargeTime(hold.id))
			return
		end
		local r, h = root(), hum()
		local dir, pos, mob, dir3
		if src then
			dir, pos, mob, dir3 = touchAim(skill, src, startPos)
		else
			dir, pos, mob, dir3 = aimInfo()
		end
		if not r or not dir then
			return
		end
		hold.aim = src and { dir, pos, mob, dir3 } or nil
		-- face the aim (Shift Lock already turns the body with the camera)
		if h and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
			h.AutoRotate = false
			hold.rot = true
			turnTo(r, r.Position + dir)
		end
		local to
		if skill.kind == "GroundAoE" then
			local off = pos - r.Position
			local range = skill.range or 40
			to = off.Magnitude > range and r.Position + off.Unit * range or pos
			local rad = skill.radius or 6
			hold.spot.Size = Vector3.new(rad * 2, 0.2, rad * 2)
			hold.spot.CFrame = CFrame.new(to) * CFrame.Angles(0, math.atan2(-dir.X, -dir.Z), 0)
		else
			-- same tilt clamp as the server (CombatService aim3)
			local y = math.clamp(dir3.Y, -0.8, 0.8)
			local d = dir * math.sqrt(1 - y * y) + Vector3.new(0, y, 0)
			if skill.kind == "Dash" then
				d = dir -- dashes stay on the ground
			end
			to = r.Position + d * (skill.range or 10)
			hold.spot.Size = Vector3.new(1.2, 1.2, 1.2)
			hold.spot.CFrame = CFrame.lookAt(to, to + d)
		end
		local len = (to - r.Position).Magnitude
		hold.line.Size = Vector3.new(0.35, 0.35, math.max(0.1, len))
		hold.line.CFrame = CFrame.lookAt(r.Position, to) * CFrame.new(0, 0, -len / 2)
	end)
	holding = hold
end
Combat.CancelAim = stopAim

-- touch hotbar (HUD), 0.1.365: a hold skill runs while the finger stays on its button
function Combat.HoldSkill(id)
	local skill = ClassesCfg.SkillById[id]
	return skill ~= nil and skill.hold ~= nil
end
function Combat.TouchHold(id, input)
	return Combat.ChannelStart(id, nil, input)
end

-- touch hotbar (HUD): true when this skill aims by holding (manual mode, a skill with a direction)
function Combat.AimableSkill(id)
	local skill = ClassesCfg.SkillById[id]
	return skill ~= nil and AIM_KINDS[skill.kind] == true and (not State.auto or onShip())
end

-- touch hotbar: hold the skill button and drag to aim, lift to cast
function Combat.TouchAim(id, slot, input)
	if holding then
		local held = holding.id
		stopAim()
		Combat.CastSkill(held)
	end
	startAim(id, slot, input)
	return holding ~= nil
end

function Combat.Start()
	Net.OnPush("SkillDash", skillDash)
	-- 0.1.365 hold skills: the server let go (SP / time / stun); a stun lets go at once on this side too
	Net.OnPush("HoldEnd", Combat.HoldEnded)
	Net.OnPush("Stun", function()
		local ch = State.channel
		local sk = ch and ClassesCfg.SkillById[ch.id]
		if sk and sk.hold then
			Combat.ChannelEnd()
		end
	end)
	Net.OnPush("Link", function()
		Combat.RhythmPop("LINK!", Color3.fromRGB(120, 230, 255))
	end)
	Net.OnPush("Knock", knocked)
	Net.OnPush("Riposte", function(d)
		riposteUntil = os.clock() + (type(d) == "table" and tonumber(d.window) or 0.5) + 0.1
	end)
	-- Left click: attack (manual) / pick a target (Auto). Holding the button keeps swinging in manual mode.
	-- v0.25.83: own name (it was "holding" and shadowed the aim state above: skill key-up indexed a boolean)
	local mouseHeld, holdPos = false, nil
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if require(script.Parent.Slingshot).Busy() or require(script.Parent.ShipBottle).Busy() or require(script.Parent.FiringRange).Busy() then -- v0.25.66 Slingshot / 0.1.48 bottle / 0.1.178 Firing Drill own the click
				return
			end
			if State.heldFruit then -- v0.25.33: a held Cursed Fruit takes the click (Eat / Store / Drop)
				State.heldFruit.choose()
				return
			end
			-- 0.1.227 (owner): the Bounce fruit in hand + the right button held (aiming) = the left click grabs with the
			-- rubber arms (tap = pulled to the spot, hold = soar past it: BounceRocket); otherwise it punches as usual
			local Rocket = require(script.Parent.BounceRocket)
			if Rocket.Aiming() then
				Rocket.Begin("L")
				return
			end
			if not Combat.Fights() then
				-- 0.1.207: empty hands / a tool in hand: the click is not an attack (the chart, bottle... use it themselves)
				if Combat.Held() == "" and os.clock() > (State.emptyHint or 0) then
					State.emptyHint = os.clock() + 6
					UI.Toast("Your hands are empty: press 1-0 to pick something", "info")
				end
				return
			end
			-- 0.1.209: a slingshot in hand: holding the button stretches the band, letting go shoots (SlingCharge)
			local SlingCharge = require(script.Parent.SlingCharge)
			if SlingCharge.Ready() then
				local picked = Combat.PickMob(Vector2.new(input.Position.X, input.Position.Y))
				if picked and picked ~= State.target then
					Combat.SetTarget(picked)
				end
				Combat.NotePress()
				SlingCharge.Begin()
				return
			end
			mouseHeld, holdPos = true, input.Position
			Combat.NotePress()
			Combat.ClickAt(input.Position)
		else
			-- quick items: F1-F8 (skills, Dash, Auto, Tab target go through Hotkeys below)
			local f = table.find(ITEM_KEYS, input.KeyCode)
			if f then
				Combat.UseQuickItem(f)
			end
		end
	end)
	local Interact = require(script.Parent.Interact)
	for i = 1, GameConfig.SkillBarSize do
		Hotkeys.On("Skill" .. i, function()
			local key = Hotkeys.Key("Skill" .. i)
			-- the interact key (T since 0.1.432; a skill rebound onto it) still talks / opens what you stand by (a prompt card
			-- is up), and at your ship's helm T docks, F fires the cannons, R the harpoon / fire pots and X drops a powder
			-- keg (Sailing): those keys pass on there (Mastery v2 M3: Z picks the cannon shot, C fires a Full Broadside)
			if State.build.active or (key == Interact.KEY.Name and Interact.AnyShown()) or ((key == "T" or key == "F" or key == "R" or key == "X" or key == "Z" or key == "C") and atHelm()) then
				return false
			end
			local id = State.profile and Combat.BarId(i)
			local kc = key and Enum.KeyCode[key]
			if id and id ~= "" and ClassesCfg.SkillById[id] and ClassesCfg.SkillById[id].forms and kc then
				task.delay(HOLD, function()
					if UserInputService:IsKeyDown(kc) then
						Combat.GearWheel(function()
							return UserInputService:IsKeyDown(kc)
						end)
					else
						Combat.CastSkill(id) -- a tap: Gear 2 (Pump Up) as before
					end
				end)
				return
			end
			if id and id ~= "" then
				local skill = ClassesCfg.SkillById[id]
				if skill and skill.kind == "Stairs" then
					Combat.StairsStart(id, key and Enum.KeyCode[key]) -- drawn while the key is held
				elseif skill and (skill.kind == "Channel" or skill.hold) then
					-- held until the key comes up (OnRelease below); 0.1.365: the hold skills (Jab Rush, Bounce Gatling) too
					Combat.ChannelStart(id, key and Enum.KeyCode[key])
				elseif skill and AIM_KINDS[skill.kind] and (not State.auto or onShip()) then
					if holding then -- another skill key while aiming: the held one goes first
						local held, t0 = holding.id, holding.t0
						stopAim()
						Combat.CastSkill(held, nil, nil, (os.clock() - t0) / chargeTime(held))
					end
					startAim(id, i)
				else
					Combat.CastSkill(id)
				end
			end
		end)
		Hotkeys.OnRelease("Skill" .. i, function(cancelled)
			if State.channel and State.channel.id == Combat.BarId(i) then
				Combat.ChannelEnd()
			end
			if holding and holding.slot == i then
				local id, t0 = holding.id, holding.t0
				stopAim()
				if not cancelled then
					Combat.CastSkill(id, nil, nil, (os.clock() - t0) / chargeTime(id))
				end
			end
		end)
	end
	-- 0.1.207 hotbar keys 1-0; holding the key of a sword slot a moment = the sword style wheel (was key 3)
	for n = 1, Hotbar.Size do
		Hotkeys.On("Slot" .. n, function()
			if State.build.active then
				return false
			end
			Combat.PressSlot(n)
			local p = State.profile
			local r = p and Hotbar.Resolve(p, Hotbar.Layout(p)[n] or "")
			local key = Hotkeys.Key("Slot" .. n)
			local kc = key and Enum.KeyCode[key]
			if kc and r and (r.kind == "weapon" or r.kind == "fists") then
				task.delay(HOLD, function()
					if UserInputService:IsKeyDown(kc) then
						Combat.SwordWheel(function()
							return UserInputService:IsKeyDown(kc)
						end)
					end
				end)
			end
		end)
	end
	Hotkeys.On("Backpack", function()
		if State.build.active then
			return false
		end
		require(script.Parent.Parent.UI.Backpack).Toggle()
	end)
	Hotkeys.On("Auto", function()
		Combat.ToggleAuto()
	end)
	Hotkeys.On("Dash", function()
		Combat.Dash()
	end)
	-- 0.1.85 wheels: key 3 held = sword style wheel, the Gear skill's key held = Gear wheel; gamepad D-pad up / right
	UserInputService.InputBegan:Connect(function(io, processed)
		if processed or State.build.active then
			return
		end
		if io.KeyCode == Enum.KeyCode.DPadUp then
			Combat.SwordWheel(function()
				return UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.DPadUp)
			end)
		elseif io.KeyCode == Enum.KeyCode.DPadRight then
			Combat.GearWheel(function()
				return UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.DPadRight)
			end)
		end
	end)
	-- 0.1.57: next learned sword style (One Blade -> Twin Blades -> Phantom Edge); the server checks it
	Hotkeys.On("SwordStyle", function()
		local Styles = require(Shared.Config.SwordStyles)
		local p = State.profile
		local learned = {}
		for _, id in ipairs(Styles.Order) do
			if Styles.Learned(p, id) then
				table.insert(learned, id)
			end
		end
		if #learned < 2 then
			UI.Toast(SN.Text("Learn more sword styles from the master on Whetstone Isle."), "info")
			return
		end
		local i = table.find(learned, Styles.Current(p)) or 1
		local res = Net.Request("SwordStyle", { op = "use", style = learned[i % #learned + 1] })
		if res and res.msg then
			UI.Toast(res.msg, res.ok and "good" or "bad")
		end
	end)
	Hotkeys.On("Target", function()
		local r = root()
		if r then
			Combat.SetTarget(findNearestMob(r.Position, State.SearchRadius()))
		end
	end)
	-- Taps (not drags, not on buttons) select monsters on touch screens
	UserInputService.TouchTapInWorld:Connect(function(pos, processedByUI)
		if not processedByUI then
			if require(script.Parent.ShipBottle).Busy() or require(script.Parent.FiringRange).Busy() then
				return
			end
			if State.heldFruit then
				State.heldFruit.choose()
				return
			end
			-- 0.1.216: the same finger just let go of a charged slingshot shot: that was the shot
			if require(script.Parent.SlingCharge).TouchShotJustFired() then
				return
			end
			Combat.NotePress()
			Combat.ClickAt(pos)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if mouseHeld and input.UserInputType == Enum.UserInputType.MouseMovement then
			holdPos = input.Position
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			mouseHeld = false
			require(script.Parent.SlingCharge).Release()
			require(script.Parent.BounceRocket).Release("L") -- 0.1.227: tap = pull to the spot, hold = soar
		end
	end)
	RunService.Heartbeat:Connect(function()
		if mouseHeld and holdPos and not State.auto then
			Combat.ManualAttack(Vector2.new(holdPos.X, holdPos.Y))
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.2)
			local ok, err = pcall(tick)
			if not ok then
				busy = false
				warn("[Combat]", err)
			end
		end
	end)
	player.CharacterAdded:Connect(function()
		State.heldFruit = nil -- the held fruit model went with the old body
		Combat.SetTarget(nil)
		if State.auto then
			Combat.SetAuto(false)
		end
	end)
end

-- Mobile attack button: swing at the closest monster in reach (manual), or pick the nearest one for Auto Battle
function Combat.AttackNearest()
	if not State.auto then
		Combat.NotePress()
		Combat.ManualAttack(nil)
		return
	end
	local r = root()
	if r and not alive(State.target) then
		Combat.SetTarget(findNearestMob(r.Position, 60))
	end
end

-- 0.1.216: where the mobile attack button aims a charged slingshot shot: your target, else the nearest monster in
-- reach (Projectiles.SlingCharge.AutoAim), as a screen point (inset excluded); nil = the screen center
function Combat.SlingButtonAim()
	local r = root()
	local cam = workspace.CurrentCamera
	if not r or not cam then
		return nil
	end
	local m = alive(State.target) and State.target or nil
	if not m then
		local K = require(Shared.Config.Projectiles).SlingCharge
		m = findNearestMob(r.Position, K.AutoAim or 90)
	end
	local part = m and m.PrimaryPart
	if part then
		local p, onScreen = cam:WorldToScreenPoint(part.Position)
		if onScreen then
			return Vector2.new(p.X, p.Y)
		end
	end
	-- 0.1.217: nothing to aim at: straight ahead where the camera looks, at chest height (the screen center is
	-- your own back from a third-person camera: the shot hit the ground at your feet)
	local look = cam.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		flat = r.CFrame.LookVector * Vector3.new(1, 0, 1)
	end
	local p, onScreen = cam:WorldToScreenPoint(r.Position + flat.Unit * 40 + Vector3.new(0, 1.5, 0))
	return onScreen and Vector2.new(p.X, p.Y) or nil
end

return Combat
