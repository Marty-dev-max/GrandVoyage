-- BounceRocket (client, 0.1.212-remake; reworked 0.1.219; controls redone 0.1.227, owner: "the rubber arms grab only
-- while the rubber fruit is in use; right click aims at the spot to grab, left click grabs: let go at once = you land
-- on the spot you aimed at, hold left = hold on to launch further, a soaring dash").
-- Only with the Bounce fruit itself in your hands (the hotbar's Fruit slot):
--   hold RIGHT mouse   = aim: a pink marker (ring on the surface) where the arms would grab, red = nothing in reach
--   LEFT click (aiming) = both rubber arms shoot out and LATCH onto the marked spot (Slingshot.ArmsTo)
--     quick tap        = the arms pull you TO the spot and you stop there (a ledge / roof edge: up and onto its top)
--     held             = the arms stay latched while the rubber creaks tighter (WindTime = fully drawn); let go = you
--                        are yanked at the spot, the hands let go and you SOAR on past it (MinOver..MaxOver studs by
--                        the hold, climbing at most SoarUp, then gliding down)
--   without the right button held, the left click is the usual punch.
--   keyboard / Shift Lock: the "Sling" hotkey (U) grabs the spot at the screen centre (tap / hold the same way).
--   touch: the marker sits on the spot at the screen centre; the ROCKET button by the attack button: tap = pull,
--          hold = soar (HUD).
-- The server ("BounceRocket" grab / go / cancel in CombatService) checks the fruit in hand, range and cooldown, shows
-- the arms + wind lines to everyone (FX "Sling" + "BounceRocket") and clamps how far / fast the body may travel
-- (a pull = no soar margin); this client owns its character's physics and moves itself (like Dash).
-- 0.1.368 (owner spec, names in Config/Bounce): the arms are the REAL arms (BounceFX.ArmsHold on LimbRig); a pointed
-- monster / player gets a red Highlight lock and letting go of the right button (or a left click) grabs it and slams
-- into it (Rocket; Gear 3 = Gigant Cannonball, an area blast); a tap pull lets go Carry studs before the spot and you
-- fly on with the momentum (never stopping dead in the air); a hold pins you with the arms taut and flings you in a
-- real-gravity arc through the spot (Pachinko). Gear 2: speed + force x1.8, white trail + pink afterimages.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local Anim = require(Shared.Modules.Anim)
local Fruits = require(Shared.Config.Fruits)
local Audio = require(script.Parent.Audio)
local BC = require(Shared.Config.Bounce)
local Reach = require(Shared.Modules.Reach)
local function BX()
	return require(script.Parent.BounceFX)
end

local Rocket = {}
local player = Players.LocalPlayer
local CFG = Fruits.BounceRocket
local PINK, BAD = Color3.fromRGB(255, 130, 190), Color3.fromRGB(255, 70, 70)
local st = { phase = nil, t0 = 0, button = nil, input = nil, snd = nil, full = false, to = nil, normal = nil, arms = nil }
local lastGo = -math.huge
local aiming = false -- the right mouse button is held with the fruit in hand
local marker, ring

local function Sling()
	return require(script.Parent.Slingshot)
end
local function toast(msg)
	pcall(function()
		require(script.Parent.Parent.UI.UIKit).Toast(msg, "bad")
	end)
end
local function char()
	return player.Character
end
local function hum()
	local c = char()
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function root()
	local c = char()
	return c and c:FindFirstChild("HumanoidRootPart")
end

-- the Bounce fruit is the thing in your hands, and you can move freely
function Rocket.Ready()
	local h, r, c = hum(), root(), char()
	if not h or not r or h.Health <= 0 or player:GetAttribute("Fruit") ~= "Bounce" then
		return false
	end
	if require(script.Parent.Combat).Held() ~= "Fruit" then
		return false
	end
	if c:GetAttribute("Downed") or h.SeatPart or player:GetAttribute("Vending") then
		return false
	end
	local okF, flying = pcall(function()
		return require(script.Parent.Flight).IsFlying()
	end)
	local okS, swimming = pcall(function()
		return require(script.Parent.Swim).IsSwimming()
	end)
	return not (okF and flying) and not (okS and swimming)
end

function Rocket.Busy()
	return st.phase ~= nil
end

-- the right button is held to aim (the left click then grabs instead of punching)
function Rocket.Aiming()
	return aiming and st.phase == nil and Rocket.Ready()
end

-- touch screens aim at the screen centre all the time while the fruit is in hand
local function touchAim()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

function Rocket.Charge()
	if st.phase ~= "wind" then
		return 0
	end
	return math.clamp((os.clock() - st.t0) / CFG.WindTime, 0, 1)
end

local function stopSound()
	if st.snd then
		st.snd:Stop()
		st.snd:Destroy()
		st.snd = nil
	end
end

local function letGoArms(t)
	if st.arms then
		Sling().LetGo(char(), st.arms, math.max(t or 0, BC.Stretch.Rubber.GrabBack)) -- (0.1.404: an unhurried snap back)
		st.arms = nil
	end
end

-- the speed multiplier of the grab passive (Gear 2: +80%, Config/Bounce Rocket.Gear2Mult)
local function gearMult()
	return BC.Gear2On(player) and BC.Rocket.Gear2Mult or 1
end
local function pop(name)
	pcall(function()
		require(script.Parent.Combat).RhythmPop(name, PINK)
	end)
end
local function dropPin()
	if st.pin then
		st.pin:Destroy()
		st.pin = nil
	end
	if st.pinAtt then
		st.pinAtt:Destroy()
		st.pinAtt = nil
	end
end

local function cancel(tell)
	if tell and st.phase == "wind" then
		task.spawn(Net.Request, "BounceRocket", { phase = "cancel" })
	end
	stopSound()
	dropPin()
	letGoArms(0.15)
	local h = hum()
	if h then
		Anim.Stop(h, "Bounce_SlingGrab", 0.12)
		h.AutoRotate = true
	end
	st.phase, st.button, st.input, st.to = nil, nil, nil, nil
end

-- the aim marker: a small neon cube on the spot + a ring lying on the surface
local function makeMarker()
	if marker then
		return
	end
	local fx = workspace:FindFirstChild("ClientFX") or workspace
	marker = Instance.new("Part")
	marker.Name = "RocketAim"
	marker.Anchored, marker.CanCollide, marker.CanQuery, marker.CanTouch, marker.CastShadow = true, false, false, false, false
	marker.Material = Enum.Material.Neon
	marker.Size = Vector3.new(1.1, 1.1, 1.1)
	marker.Transparency = 0.2
	marker.Parent = fx
	ring = Instance.new("Part")
	ring.Name = "RocketRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
	ring.Material = Enum.Material.Neon
	ring.Size = Vector3.new(0.12, 4.2, 4.2)
	ring.Transparency = 0.55
	ring.Parent = fx
end
local function clearMarker()
	if marker then
		marker:Destroy()
		ring:Destroy()
		marker, ring = nil, nil
	end
end

-- the spot under the pointer (the screen centre for a key / touch / Shift Lock): position + surface normal, or nil
-- plus the point that was looked at (for the red "out of reach" marker)
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
local function aimSpot(center)
	local cam, r = workspace.CurrentCamera, root()
	if not cam or not r then
		return nil
	end
	local loc
	if center or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter or not UserInputService.MouseEnabled then
		loc = cam.ViewportSize / 2
	else
		loc = UserInputService:GetMouseLocation()
	end
	local ray = cam:ViewportPointToRay(loc.X, loc.Y)
	local skip = { char() }
	for _, n in ipairs({ "ClientFX", "FruitFX", "VFX", "VoxelFX" }) do
		local f = workspace:FindFirstChild(n)
		if f then
			table.insert(skip, f)
		end
	end
	aimParams.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, aimParams)
	if not hit then
		return nil, nil, ray.Origin + ray.Direction * 60
	end
	local d = (hit.Position - r.Position).Magnitude
	if d > CFG.Range or d < CFG.GrabMin then
		return nil, hit.Normal, hit.Position
	end
	return hit.Position, hit.Normal, hit.Position
end

local function placeMarker(pos, normal, ok)
	makeMarker()
	local pulse = 1 + 0.12 * math.sin(os.clock() * 8)
	local col = ok and PINK or BAD
	marker.Color, ring.Color = col, col
	marker.CFrame = CFrame.new(pos) * CFrame.Angles(os.clock() * 2, os.clock() * 3, 0)
	marker.Size = Vector3.new(1.1, 1.1, 1.1) * pulse
	local n = normal or Vector3.yAxis
	-- a cylinder's axis is its X: point X along the surface normal, so the disc lies on the surface
	local up = math.abs(n.Y) > 0.9 and Vector3.xAxis or Vector3.yAxis
	ring.CFrame = CFrame.lookAt(pos + n * 0.08, pos + n * 0.08 + n, up) * CFrame.Angles(0, math.pi / 2, 0)
	ring.Size = Vector3.new(0.12, 4.2 * pulse, 4.2 * pulse)
end

-- where the body is aimed: just off a floor / roof top; for a wall or an eave's underside, just outside and above its
-- top edge (found by probing down from above, a step inside the edge) so the pull clears the edge. Returns that point
-- and where a pull ENDS: on the top itself, a step past the edge (a floor: the same point)
local function clearPoint(to, normal, from)
	if normal.Y > 0.6 then
		local p = to + normal * 2 + Vector3.new(0, 3, 0)
		return p, p
	end
	local into = -Vector3.new(normal.X, 0, normal.Z)
	if into.Magnitude < 0.1 then
		into = (to - from) * Vector3.new(1, 0, 1)
	end
	into = into.Magnitude > 0.01 and into.Unit or Vector3.new(0, 0, -1)
	local probe = to + into * 2.5 + Vector3.new(0, 30, 0)
	local hit = workspace:Raycast(probe, Vector3.new(0, -34, 0), aimParams)
	if hit and hit.Position.Y >= to.Y - 0.5 then
		return Vector3.new(to.X, hit.Position.Y, to.Z) - into * 1.5 + Vector3.new(0, 3.5, 0), hit.Position + Vector3.new(0, 3, 0)
	end
	local p = to + normal * 2 + Vector3.new(0, 3, 0)
	return p, p
end

-- ===== 0.1.368 target lock + grab-slam (owner spec): hold the right button on a monster / player = red Highlight; let
-- go of the right button (or left click) = the Rocket into it (Gear 3: Gigant Cannonball). Phones: tap it, then ROCKET.
local lock = { model = nil, hl = nil, touch = false }
local function enemyModel(inst)
	local m = inst and inst:FindFirstAncestorOfClass("Model")
	while m do
		local hh = m:FindFirstChildOfClass("Humanoid")
		if hh then
			if m == char() or hh.Health <= 0 then
				return nil
			end
			if m:GetAttribute("MobUid") ~= nil or Players:GetPlayerFromCharacter(m) then
				return m
			end
			return nil
		end
		m = m:FindFirstAncestorOfClass("Model")
	end
	return nil
end
local function lockValid(m)
	local r = root()
	local hh = m and m.Parent and m:FindFirstChildOfClass("Humanoid")
	return hh ~= nil and hh.Health > 0 and r ~= nil and Reach.Gap(r.Position, m) <= CFG.Range
end
local function clearLock()
	if lock.hl then
		lock.hl:Destroy()
	end
	lock.model, lock.hl, lock.touch = nil, nil, false
end
local function setLock(m, touch)
	if m == lock.model then
		lock.touch = touch or lock.touch
		return
	end
	clearLock()
	if not m then
		return
	end
	local hl = Instance.new("Highlight")
	hl.Name = "GVRocketLock"
	hl.FillColor = BC.Rocket.LockColor
	hl.FillTransparency = 0.5
	hl.OutlineColor = BC.Rocket.LockColor
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = m
	hl.Parent = m
	lock.model, lock.hl, lock.touch = m, hl, touch == true
end
-- the enemy under a screen point (viewport coords), in reach, or nil
local function enemyAt(loc)
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local ray = cam:ViewportPointToRay(loc.X, loc.Y)
	local skip = { char() }
	for _, n in ipairs({ "ClientFX", "FruitFX", "VFX", "VoxelFX" }) do
		local f = workspace:FindFirstChild(n)
		if f then
			table.insert(skip, f)
		end
	end
	aimParams.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, aimParams)
	local m = hit and enemyModel(hit.Instance)
	return m and lockValid(m) and m or nil
end
function Rocket.Locked()
	return lock.model
end

-- the Rocket into an enemy: both real arms grab it, the body flies in, slams it and bounces back a little. The server
-- ("BounceRocket" slam) checks reach + cooldown and lands the damage only if the body really got there.
function Rocket.Slam(target)
	if st.phase or not Rocket.Ready() or not lockValid(target) then
		return false
	end
	local S = BC.Rocket.Slam
	if os.clock() - lastGo < S.Cooldown then
		toast("Arms still stretched")
		return true
	end
	local c, h, r = char(), hum(), root()
	local gm = gearMult()
	local giant = BC.Gear3Inflated(player)
	local speed = S.Speed * gm
	clearLock()
	st.phase, st.t0 = "slam", os.clock()
	lastGo = os.clock()
	local function tpos()
		local tr = target.Parent and target:FindFirstChild("HumanoidRootPart")
		return tr and tr.Position or (target.Parent and target:GetPivot().Position) or nil
	end
	st.arms = Sling().ArmsTo(c, tpos, 3, { giant = giant, tOut = S.Grab / gm })
	h.AutoRotate = false
	local first = tpos()
	if first then
		local f = (first - r.Position) * Vector3.new(1, 0, 1)
		if f.Magnitude > 0.5 then
			r.CFrame = CFrame.lookAt(r.Position, r.Position + f.Unit)
		end
	end
	Anim.Play(h, "Bounce_SlingGrab", { fade = 0.06 })
	Audio.Play("RubberStretch", { pitch = 1.1 })
	local refused = false
	task.spawn(function()
		local res = Net.Request("BounceRocket", { phase = "slam", target = target })
		if not (res == true or (type(res) == "table" and res.ok)) then
			refused = true
			if type(res) == "table" and res.msg then
				toast(res.msg)
			end
		end
	end)
	task.delay(S.Grab / gm, function()
		if st.phase ~= "slam" then
			return
		end
		if refused or not r.Parent or h.Health <= 0 then
			letGoArms(0.12)
			Anim.Stop(h, "Bounce_SlingGrab", 0.1)
			h.AutoRotate = true
			st.phase = nil
			return
		end
		Anim.Stop(h, "Bounce_SlingGrab", 0.04)
		Anim.Play(h, "Bounce_SlingFly", { fade = 0.05 })
		Audio.Play("RocketWhoosh", { volume = 0.8, pitch = gm > 1 and 1.15 or 1 })
		pop(giant and BC.Names.Cannonball or BC.Names.Rocket)
		if gm > 1 then
			pcall(function()
				BX().Gear2Air(c, S.MaxFlight * 0.6)
			end)
		end
		Rocket.WindLines(c, S.MaxFlight * 0.6)
		local att = Instance.new("Attachment")
		att.Name = "GVRocketAtt"
		att.Parent = r
		local lv = Instance.new("LinearVelocity")
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		lv.MaxForce = math.huge
		lv.Parent = r
		h:ChangeState(Enum.HumanoidStateType.Freefall)
		local wall = RaycastParams.new()
		wall.FilterType = Enum.RaycastFilterType.Exclude
		wall.FilterDescendantsInstances = { c, target, workspace:FindFirstChild("ClientFX"), workspace:FindFirstChild("FruitFX") }
		wall.RespectCanCollide = true
		local t0 = os.clock()
		local conn
		local function finish(hit)
			conn:Disconnect()
			lv:Destroy()
			att:Destroy()
			letGoArms(0.1)
			Anim.Stop(h, "Bounce_SlingFly", 0.12)
			h.AutoRotate = true
			st.phase = nil
			if not r.Parent then
				return
			end
			local tp = tpos() or r.Position
			local away = (r.Position - tp) * Vector3.new(1, 0, 1)
			away = away.Magnitude > 0.1 and away.Unit or -r.CFrame.LookVector
			if hit then
				local C = giant and BC.Rocket.Cannonball or S
				r.AssemblyLinearVelocity = away * C.Bounce + Vector3.new(0, C.BounceUp, 0) -- a small bounce back off it
				Audio.Play("PunchHeavy", { pos = tp, volume = 0.9, pitch = giant and 0.7 or 1 })
				pcall(function()
					BX().SlamImpact((r.Position + tp) / 2, -away, giant, gm > 1, char())
				end)
			else
				local v = r.AssemblyLinearVelocity
				r.AssemblyLinearVelocity = Vector3.new(v.X * 0.4, math.min(v.Y, 0), v.Z * 0.4)
			end
		end
		conn = RunService.Heartbeat:Connect(function(dt)
			local t = os.clock() - t0
			local tp = tpos()
			if not tp or not r.Parent or h.Health <= 0 or t > S.MaxFlight then
				return finish(false)
			end
			if Reach.Gap(r.Position, target) <= S.Hit * (giant and 1.6 or 1) then
				return finish(true)
			end
			local d = tp - r.Position
			local v = d.Unit * speed
			if workspace:Raycast(r.Position, v * math.max(dt, 1 / 240) * 2 + d.Unit * 1.5, wall) then
				return finish(false) -- a wall in the way: no slam
			end
			lv.VectorVelocity = v
			local face = Vector3.new(d.X, 0, d.Z)
			if face.Magnitude > 0.5 then
				r.CFrame = CFrame.lookAt(r.Position, r.Position + face.Unit)
			end
		end)
	end)
	return true
end

-- the arms shoot out and latch onto the aimed spot. button: "L" left mouse (aiming with the right), "K" the Sling
-- hotkey, "T" the touch ROCKET button (input = that touch). Returns true when the press is the rocket's (it never
-- punches then, even when there is nothing to grab)
function Rocket.Begin(button, input)
	if st.phase or not Rocket.Ready() then
		return false
	end
	-- 0.1.368: an enemy locked (the right button on it / a tap on a phone) = the Rocket into it instead
	if lock.model and lockValid(lock.model) then
		return Rocket.Slam(lock.model)
	end
	if os.clock() - lastGo < CFG.Cooldown then
		toast("Arms still stretched")
		return true
	end
	local to, normal = aimSpot(button ~= "L")
	if not to then
		toast("Nothing to grab there")
		return true
	end
	st.phase, st.t0, st.button, st.input, st.full, st.to, st.normal = "wind", os.clock(), button, input, false, to, normal
	st.drawFrom = nil
	st.aimAt, st.onTop = clearPoint(to, normal, root().Position)
	st.snd = Audio.Play("RubberStretch", { pitch = 0.8 })
	local c, h, r = char(), hum(), root()
	st.arms = Sling().ArmsTo(c, to, CFG.HoldMax + 3, { giant = BC.Gear3Inflated(player), taut = Rocket.Charge, tOut = BC.Stretch.Rubber.GrabOut / gearMult() })
	if r then
		-- pinned while the arms hold on (the held launch winds up from right here)
		local pa = Instance.new("Attachment")
		pa.Name = "GVRocketPin"
		pa.Parent = r
		local pin = Instance.new("LinearVelocity")
		pin.Attachment0 = pa
		pin.RelativeTo = Enum.ActuatorRelativeTo.World
		pin.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		pin.VectorVelocity = Vector3.zero
		pin.MaxForce = 1e6
		pin.Parent = r
		st.pin, st.pinAtt = pin, pa
	end
	if h and r then
		h.AutoRotate = false
		local flat = (to - r.Position) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.5 then
			r.CFrame = CFrame.lookAt(r.Position, r.Position + flat.Unit)
		end
		Anim.Play(h, "Bounce_SlingGrab", { fade = 0.08 })
	end
	task.spawn(function()
		local res = Net.Request("BounceRocket", { phase = "grab", to = to })
		if st.phase == "wind" and st.to == to and not (res == true or (type(res) == "table" and res.ok)) then
			if type(res) == "table" and res.msg then
				toast(res.msg)
			end
			cancel(false)
		end
	end)
	return true
end

-- wind lines: thin white trails on a ring of attachments round the body (also drawn on other players' rockets)
function Rocket.WindLines(c, seconds)
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if not r then
		return
	end
	local made = {}
	for i = 1, CFG.Lines do
		local a = i / CFG.Lines * math.pi * 2
		local rad = 1.6 + (i % 2) * 0.9
		local off = Vector3.new(math.cos(a) * rad, math.sin(a) * rad * 0.8, 0)
		local a0 = Instance.new("Attachment")
		a0.Name = "GVRocketLine"
		a0.Position = off
		a0.Parent = r
		local a1 = Instance.new("Attachment")
		a1.Name = "GVRocketLine"
		a1.Position = off + off.Unit * 0.12
		a1.Parent = r
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(255, 205, 235))
		tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(1, 1) })
		tr.WidthScale = NumberSequence.new(1, 0.1)
		tr.Lifetime = 0.12 + (i % 3) * 0.05
		tr.MinLength = 0.05
		tr.FaceCamera = true
		tr.LightEmission = 0.6
		tr.LightInfluence = 0.2
		tr.Parent = r
		table.insert(made, a0)
		table.insert(made, a1)
		table.insert(made, tr)
	end
	task.delay(seconds, function()
		-- trails stop emitting, then fade out over their own lifetime (no popping off)
		for _, x in ipairs(made) do
			if x:IsA("Trail") then
				x.Enabled = false
			end
		end
		task.wait(0.4)
		for _, x in ipairs(made) do
			x:Destroy()
		end
	end)
end

-- let go (0.1.404: the 0.1.231 movement back, owner: "make it like before"): a tap = pulled to the spot and stop there
-- (on top of a ledge); a hold = the slingshot: you were drawn back while it charged, now yanked at the spot, past it, and
-- soaring on (Pachinko). Gear 2 = everything x Rocket.Gear2Mult + the white trail / pink afterimages.
local function launch()
	local h, r, c = hum(), root(), char()
	dropPin()
	if st.phase ~= "wind" or not h or not r or not st.to then
		cancel(true)
		return nil
	end
	local held = os.clock() - st.t0
	local tap = held < CFG.MinHold
	local k = tap and 0 or Rocket.Charge()
	local gm = gearMult()
	local gear2 = gm > 1
	stopSound()
	st.phase = "fly"
	lastGo = os.clock()
	local speed = (CFG.MinSpeed + (CFG.MaxSpeed - CFG.MinSpeed) * k) * gm
	local over = tap and 0 or (CFG.MinOver + (CFG.MaxOver - CFG.MinOver) * k) * gm
	local start = r.Position
	-- the waypoints: over the edge (clearPoint), and for a pull, on to the top past the edge
	local legs = { st.aimAt or (st.to + Vector3.new(0, 3, 0)) }
	if tap and st.onTop and (st.onTop - legs[1]).Magnitude > 0.5 then
		table.insert(legs, st.onTop)
	end
	local leg = 1
	local target = legs[1]
	local path = target - start
	local dir = path.Magnitude > 0.5 and path.Unit or r.CFrame.LookVector
	-- the soar keeps the pull's heading; a pull straight up heads where the camera looks
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.25 then
		local cam = workspace.CurrentCamera
		local lv = cam and cam.CFrame.LookVector or r.CFrame.LookVector
		flat = Vector3.new(lv.X, 0, lv.Z)
	end
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
	local pathLen = path.Magnitude
	for i = 2, #legs do
		pathLen += (legs[i] - legs[i - 1]).Magnitude
	end
	local passT = pathLen / speed
	local soarT = tap and 0 or over / (speed * 0.8)
	-- the server rate-limits requests (0.1 s): a quick tap waits a beat after its "grab" before saying "go"
	task.delay(math.max(0, 0.12 - held), function()
		Net.Request("BounceRocket", { phase = "go", charge = k, pull = tap or nil })
	end)
	h.AutoRotate = false
	r.CFrame = CFrame.lookAt(r.Position, r.Position + flat)
	Anim.Stop(h, "Bounce_SlingGrab", 0.04)
	Anim.Play(h, "Bounce_SlingFly", { fade = 0.06 })
	Audio.Play("RocketWhoosh", { volume = 0.7 + 0.3 * k, pitch = (0.95 + 0.15 * k) * (gear2 and 1.12 or 1) })
	pop(tap and BC.Names.Rocket or BC.Names.Pachinko)
	pcall(function()
		local V = require(script.Parent.VFX)
		V.Ring(start - Vector3.new(0, 2.6, 0), 5 + 5 * k, Color3.new(1, 1, 1), 0.35)
		V.Afterimages(c, (passT + soarT) * 0.7, 0.05)
		if gear2 then
			BX().Gear2Air(c, passT + soarT)
		end
	end)
	Rocket.WindLines(c, passT + soarT)
	local att = Instance.new("Attachment")
	att.Name = "GVRocketAtt"
	att.Parent = r
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = math.huge
	lv.Parent = r
	h:ChangeState(Enum.HumanoidStateType.Freefall)
	local wall = RaycastParams.new()
	wall.FilterType = Enum.RaycastFilterType.Exclude
	wall.FilterDescendantsInstances = { c, workspace:FindFirstChild("ClientFX"), workspace:FindFirstChild("FruitFX") }
	wall.RespectCanCollide = true
	local t0 = os.clock()
	local mode = "pull" -- pull (the arms drag you at the spot) -> soar (past it, hands let go)
	local passPos, vh, vy
	local conn
	-- how: "land" (keeps some momentum), "stop" (a pull that arrived, or a wall: stand / drop right there)
	local function done(how)
		conn:Disconnect()
		lv:Destroy()
		att:Destroy()
		letGoArms(0.12)
		local v = vh and (vh + Vector3.new(0, vy, 0)) or dir * speed
		if r.Parent then
			-- keep some momentum: you skid on after the landing instead of stopping dead
			r.AssemblyLinearVelocity = how == "stop" and Vector3.new(0, -4, 0) or Vector3.new(v.X, math.min(v.Y, 0), v.Z) * 0.4 + Vector3.new(0, -6, 0)
		end
		Anim.Stop(h, "Bounce_SlingFly", 0.15)
		Anim.Stop(h, "Bounce_RocketFly", 0.18)
		h.AutoRotate = true
		st.phase, st.button, st.input, st.to = nil, nil, nil, nil
		-- the landing: a thud and a puff of dust where you come down
		task.delay(0.05, function()
			local ray = workspace:Raycast(r.Position, Vector3.new(0, -8, 0), wall)
			local at = ray and ray.Position or r.Position - Vector3.new(0, 3, 0)
			Audio.Play("RocketLand", { pos = at, volume = 0.6 + 0.3 * k })
			pcall(function()
				local V = require(script.Parent.VFX)
				V.Ring(at + Vector3.new(0, 0.1, 0), 4 + 3 * k, Color3.fromRGB(235, 225, 205), 0.4)
				V.Smoke(at, Color3.fromRGB(215, 205, 190), 6, 2)
			end)
			pcall(function()
				require(script.Parent.SlingCharge).Kick(0.12 + 0.15 * k)
			end)
		end)
	end
	conn = RunService.Heartbeat:Connect(function(dt)
		dt = math.max(dt, 1 / 240)
		local t = os.clock() - t0
		if not r.Parent or h.Health <= 0 or c:GetAttribute("Downed") or t > passT * 2 + soarT * 2 + 3 then
			return done("land")
		end
		local v
		if mode == "pull" then
			-- passed this waypoint (or the pull is taking far too long): the next one, or the end of the pull
			while (r.Position - target):Dot(dir) >= 0 or t > passT * 2 + 0.3 do
				if leg < #legs and t <= passT * 2 + 0.3 then
					leg += 1
					target = legs[leg]
					local d = target - r.Position
					if d.Magnitude > 0.3 then
						dir = d.Unit
					end
				elseif tap then
					-- a pull: you arrive and stay there
					return done("stop")
				else
					-- a hold: the hands let go and you soar on
					mode, passPos = "soar", r.Position
					letGoArms(0.14)
					Anim.Stop(h, "Bounce_SlingFly", 0.08)
					Anim.Play(h, "Bounce_RocketFly", { fade = 0.08 })
					Audio.Play("RocketWhoosh", { volume = 0.5 + 0.3 * k, pitch = 1.15 + 0.15 * k })
					local hs = (dir * speed * Vector3.new(1, 0, 1)).Magnitude
					vh = flat * math.max(hs, speed * 0.8)
					vy = math.clamp(dir.Y * speed, 6, CFG.SoarUp * math.sqrt(gm)) -- always a little up as you pass: a launch, not a drop
					break
				end
			end
			if mode == "pull" then
				v = dir * speed
			end
		end
		if mode == "soar" then
			vy -= CFG.Gravity * dt
			v = vh + Vector3.new(0, vy, 0)
			local went = ((r.Position - passPos) * Vector3.new(1, 0, 1)).Magnitude
			if went >= over then
				-- 0.1.220: past the soar's reach while still up high: glide on down in an arc (the forward speed bleeds
				-- off, Glide per second) instead of dropping straight down
				vh *= math.exp(-CFG.Glide * dt)
			end
			-- coming down onto ground: land
			if vy < 0 and workspace:Raycast(r.Position, Vector3.new(0, -3.4 + vy * dt, 0), wall) then
				return done("land")
			end
		end
		-- a wall / cliff ahead ends the flight there (no tunnelling through scenery); soaring into a slope you can ride
		-- (a roof, a hillside) slides you up along it and off its top instead
		local ahead = workspace:Raycast(r.Position, v * dt * 2 + v.Unit * 1.5, wall)
		if ahead then
			if mode == "soar" and ahead.Normal.Y > 0.3 then
				local along = v - ahead.Normal * v:Dot(ahead.Normal)
				vh = Vector3.new(along.X, 0, along.Z)
				vy = math.clamp(along.Y, 4, CFG.SoarUp)
				v = vh + Vector3.new(0, vy, 0)
			else
				return done("stop")
			end
		end
		lv.VectorVelocity = v
		local face = Vector3.new(v.X, 0, v.Z)
		if face.Magnitude > 1 then
			r.CFrame = CFrame.lookAt(r.Position, r.Position + face.Unit)
		end
	end)
	return true
end

-- let go of the button that latched the arms
function Rocket.Release(button)
	if st.phase ~= "wind" or (button and st.button ~= button) then
		return nil
	end
	return launch()
end

-- is the button / key / touch that latched the arms still held
local function stillHeld()
	if st.button == "L" then
		return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
	elseif st.button == "K" then
		local key = require(script.Parent.Hotkeys).Key("Sling")
		return key ~= nil and Enum.KeyCode[key] ~= nil and UserInputService:IsKeyDown(Enum.KeyCode[key])
	elseif st.button == "T" then
		local s = st.input and st.input.UserInputState
		return s ~= nil and s ~= Enum.UserInputState.End and s ~= Enum.UserInputState.Cancel
	end
	return false
end

function Rocket.Start()
	RunService.RenderStepped:Connect(function()
		-- the aim marker: while aiming with the right button (or always on touch), on the latched spot while winding
		local ready = Rocket.Ready()
		-- 0.1.368 the lock: the right button held over a monster / player in reach (a phone's tap lock stays while valid)
		if st.phase == nil and ready and aiming and UserInputService.MouseEnabled then
			local loc = (UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter) and workspace.CurrentCamera.ViewportSize / 2 or UserInputService:GetMouseLocation()
			setLock(enemyAt(loc), false)
		elseif lock.model and not (lock.touch and ready and st.phase == nil and lockValid(lock.model)) then
			clearLock()
		end
		if st.phase == "wind" and st.to then
			placeMarker(st.to, st.normal, true)
		elseif not lock.model and st.phase == nil and ready and (aiming or touchAim()) then
			local to, normal, seen = aimSpot(touchAim())
			if seen then
				placeMarker(seen, normal, to ~= nil and os.clock() - lastGo >= CFG.Cooldown)
			else
				clearMarker()
			end
		else
			clearMarker()
		end
		if st.phase ~= "wind" then
			return
		end
		if not ready then
			return cancel(true)
		end
		-- the button-up can get lost: check the real button / key / touch state too
		if not stillHeld() then
			launch()
			return
		end
		local k = Rocket.Charge()
		if st.snd then
			st.snd.PlaybackSpeed = 0.8 + 0.45 * k
		end
		if k >= 1 and not st.full then
			st.full = true
			Audio.Play("BlkTick", { pitch = 1.3, volume = 0.8 })
		end
		-- held as long as it can: let fly
		if os.clock() - st.t0 > CFG.HoldMax then
			launch()
			return
		end
		-- 0.1.404 the slingshot draw: a hold slides you back from the spot as it charges (the pin moves you)
		local r0 = root()
		if st.pin and r0 and st.to and os.clock() - st.t0 >= CFG.MinHold then
			local away = (r0.Position - st.to) * Vector3.new(1, 0, 1)
			st.drawFrom = st.drawFrom or r0.Position
			local drawn = ((r0.Position - st.drawFrom) * Vector3.new(1, 0, 1)).Magnitude
			if away.Magnitude > 0.5 and drawn < BC.Rocket.DrawBack * k then
				st.pin.VectorVelocity = away.Unit * BC.Rocket.DrawSpeed
			else
				st.pin.VectorVelocity = Vector3.zero
			end
		end
		-- face the spot the arms hold
		local r, h = root(), hum()
		if r and h and st.to then
			h.AutoRotate = false
			local flat = (st.to - r.Position) * Vector3.new(1, 0, 1)
			if flat.Magnitude > 0.5 then
				r.CFrame = r.CFrame:Lerp(CFrame.lookAt(r.Position, r.Position + flat.Unit), 0.25)
			end
		end
	end)
	-- right mouse = aim (the left click is picked up by Combat: Rocket.Aiming -> Rocket.Begin("L"))
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton2 and not processed then
			aiming = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			aiming = false
			-- 0.1.368: letting go of the right button on a locked enemy = the Rocket into it
			if lock.model and st.phase == nil then
				local m = lock.model
				clearLock()
				Rocket.Slam(m)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			Rocket.Release("L")
		end
	end)
	-- phones: tap a monster / player to lock it (red), then the ROCKET button grabs it; a tap on nothing lets go of it
	UserInputService.TouchTapInWorld:Connect(function(pos, processed)
		if processed or not Rocket.Ready() or st.phase ~= nil then
			return
		end
		local inset = game:GetService("GuiService"):GetGuiInset()
		setLock(enemyAt(Vector2.new(pos.X, pos.Y) + inset), true)
	end)
	player.CharacterAdded:Connect(function()
		st.phase, st.button, st.input, st.to, st.arms = nil, nil, nil, nil, nil
		dropPin()
		clearLock()
		aiming = false
		stopSound()
	end)
	-- other players' rockets: the wind lines (their body + pose replicate by themselves)
	Net.OnFX(function(kind, d)
		-- 0.1.368: someone else's Rocket into an enemy lands (this client drew its own already)
		if kind == "BounceSlam" and type(d) == "table" and d.char ~= char() and typeof(d.pos) == "Vector3" then
			local to = typeof(d.to) == "Vector3" and d.to or d.pos
			pcall(function()
				BX().SlamImpact((d.pos + to) / 2, to - d.pos, d.giant == true, d.gear2 == true, typeof(d.char) == "Instance" and d.char or nil)
			end)
			return
		end
		if kind ~= "BounceRocket" or type(d) ~= "table" or typeof(d.char) ~= "Instance" or d.char == char() then
			return
		end
		Rocket.WindLines(d.char, math.clamp(tonumber(d.t) or 0.8, 0.2, 2))
		local r = d.char:FindFirstChild("HumanoidRootPart")
		if r then
			Audio.Play("RocketWhoosh", { pos = r.Position, volume = 0.7 })
		end
	end)
end

return Rocket
