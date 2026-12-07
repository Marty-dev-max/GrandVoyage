-- SlingBand (client, 0.1.218-remake, owner: "show the band stretching out to the hand, like a real draw"): while a
-- slingshot is being charged, two rubber strands run from the fork tips to a leather pouch pinched in the DRAWING
-- hand (the hand that does not hold the fork). The draw clip's weight grows with the charge (SlingCharge), so the hand
-- comes back further and the strands get longer and thinner, stretched most at a full charge. Letting go snaps the
-- pouch forward through the fork (a short overshoot along the shot) and back to rest; at rest the slack band baked
-- into the slingshot mesh shows (Wep_Slingshot), so nothing is drawn then.
-- Every client draws every character: your own from SlingCharge (no lag), others from the character attribute
-- `SlingDrawAt` (server time the stretch began; CombatService sets it on SlingDraw, clears it on the shot / cancel).
-- Fork tips: Wep_Slingshot is one MeshPart 0.87 x 0.22 x 1.9 (voxel_weapons.py slingshot(): tips at grid x = cx +-7,
-- y = 5, i.e. part space (+-0.37, 0, -0.868) at that size; scaled with the part if it ever changes).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Projectiles = require(ReplicatedStorage.Shared.Config.Projectiles)

local SlingBand = {}
local player = Players.LocalPlayer
local K = Projectiles.SlingCharge
local BASE = Vector3.new(0.8686, 0.2171, 1.9) -- the mesh size the tip offsets below were measured at
local TIP = Vector3.new(0.37, 0, -0.868)
local REST_Z = -0.66 -- the middle of the slack band baked into the mesh (grid y = 9), part space
local RUBBER = Color3.fromRGB(196, 52, 44)
local LEATHER = Color3.fromRGB(92, 56, 34)
local SNAP = 0.16 -- seconds for the release snap
local STALE = 10 -- an attribute older than this is ignored (a lost clear)

local bands = {} -- character -> band state

local function fxFolder()
	local f = workspace:FindFirstChild("ClientFX")
	if not f then
		f = Instance.new("Folder")
		f.Name = "ClientFX"
		f.Parent = workspace
	end
	return f
end

local function slingPart(char)
	local m = char:FindFirstChild("GVWeapon_Slingshot")
	return m and m:FindFirstChildWhichIsA("BasePart", true)
end

-- the hand that does not hold the fork (the slingshot is welded to its limb)
local function drawHand(char, part)
	local w = part:FindFirstChildWhichIsA("WeldConstraint")
	local holder = w and w.Part0 and w.Part0.Name or "LeftHand"
	return char:FindFirstChild(holder == "RightHand" and "LeftHand" or "RightHand")
end

local function newBand()
	local b = {}
	local folder = fxFolder()
	b.pouch = Instance.new("Part")
	b.pouch.Name = "SlingPouch"
	b.pouch.Size = Vector3.new(0.12, 0.26, 0.15) -- Y runs tip to tip, Z toward the fork
	b.pouch.Color = LEATHER
	b.pouch.Material = Enum.Material.Fabric
	b.pouch.Anchored, b.pouch.CanCollide, b.pouch.CanQuery, b.pouch.CanTouch = true, false, false, false
	b.pouch.CastShadow = false
	b.pouch.Parent = folder
	local terrain = workspace.Terrain
	b.pin = Instance.new("Attachment")
	b.pin.Parent = terrain
	b.tips, b.beams = {}, {}
	for i = 1, 2 do
		local a = Instance.new("Attachment")
		a.Parent = terrain
		b.tips[i] = a
		local beam = Instance.new("Beam")
		beam.Attachment0 = a
		beam.Attachment1 = b.pin
		beam.Color = ColorSequence.new(RUBBER)
		beam.LightEmission = 0
		beam.LightInfluence = 1
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Transparency = NumberSequence.new(0)
		beam.Parent = terrain
		b.beams[i] = beam
	end
	return b
end

local function show(b, on)
	if b.shown == on then
		return
	end
	b.shown = on
	b.pouch.Transparency = on and 0 or 1
	for _, beam in ipairs(b.beams) do
		beam.Enabled = on
	end
end

local function destroy(b)
	b.pouch:Destroy()
	b.pin:Destroy()
	for i = 1, 2 do
		b.tips[i]:Destroy()
		b.beams[i]:Destroy()
	end
end

-- is this character stretching its band right now, and how far (0..1)
local function drawState(char)
	if char == player.Character then
		local SlingCharge = require(script.Parent.SlingCharge)
		return SlingCharge.Charging(), SlingCharge.Charge()
	end
	local at = char:GetAttribute("SlingDrawAt")
	if type(at) ~= "number" then
		return false, 0
	end
	local age = workspace:GetServerTimeNow() - at
	if age > STALE then
		return false, 0
	end
	return true, math.clamp(age / K.Time, 0, 1)
end

local function place(b, part, hand, pouchPos, c)
	local s = part.Size / BASE
	local cf = part.CFrame
	local t1 = cf * Vector3.new(TIP.X * s.X, TIP.Y * s.Y, TIP.Z * s.Z)
	local t2 = cf * Vector3.new(-TIP.X * s.X, TIP.Y * s.Y, TIP.Z * s.Z)
	b.tips[1].WorldPosition, b.tips[2].WorldPosition = t1, t2
	b.pin.WorldPosition = pouchPos
	local mid = (t1 + t2) / 2
	-- the pouch lies across the band (its long side from tip to tip), cupped toward the fork
	local across = (t1 - t2)
	local back = pouchPos - mid
	if back.Magnitude > 0.05 and across.Magnitude > 0.05 then
		local up = across.Unit -- the pouch's long side runs tip to tip
		if math.abs(up:Dot(back.Unit)) > 0.97 then
			up = hand and hand.CFrame.UpVector or Vector3.yAxis
		end
		b.pouch.CFrame = CFrame.lookAt(pouchPos, pouchPos + back.Unit, up)
	else
		b.pouch.CFrame = CFrame.new(pouchPos)
	end
	-- longer = thinner (rubber keeps its volume): full width at rest length, down to about half when drawn
	local rest = math.max(across.Magnitude * 0.6, 0.2)
	for i, beam in ipairs(b.beams) do
		local len = ((i == 1 and t1 or t2) - pouchPos).Magnitude
		local w = math.clamp(0.16 * math.sqrt(rest / math.max(len, 0.01)), 0.075, 0.16) * (1 - 0.15 * c) -- 0.1.220: wider (0.03 at full stretch could not be seen)
		beam.Width0, beam.Width1 = w, w * 0.9
	end
	return mid
end

local function step()
	local now = os.clock()
	local seen = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local char = pl.Character
		local part = char and char:GetAttribute("Weapon") == "Slingshot" and slingPart(char)
		local b = char and bands[char]
		if part then
			seen[char] = true
			local hand = drawHand(char, part)
			local drawing, c = drawState(char)
			if drawing and hand then
				b = b or newBand()
				bands[char] = b
				-- the fingers pinch the pouch a little past the palm (R15 hands: -Y runs to the fingertips)
				local grip = hand.CFrame * Vector3.new(0, -hand.Size.Y * 0.45, 0)
				-- the first moment of a draw: the pouch is pulled out of the fork into the hand, not teleported there
				if not b.drawing then
					b.drawing, b.t0, b.snap = true, now, nil
				end
				local pull = math.clamp((now - b.t0) / 0.1, 0, 1)
				local s = part.Size / BASE
				local rest = part.CFrame * Vector3.new(0, 0, REST_Z * s.Z)
				local pos = rest:Lerp(grip, pull)
				b.last = pos
				show(b, true)
				place(b, part, hand, pos, c)
			elseif b and b.drawing then
				-- let go: snap forward through the fork, then settle (rest = the band baked into the mesh)
				b.drawing = false
				b.snap = now
				b.from = b.last
			end
			if b and not b.drawing and b.snap then
				local t = (now - b.snap) / SNAP
				if t >= 1 then
					b.snap = nil
					show(b, false)
				else
					local s = part.Size / BASE
					local rest = part.CFrame * Vector3.new(0, 0, REST_Z * s.Z)
					local from = b.from or rest
					local dir = rest - from
					local over = rest + (dir.Magnitude > 0.01 and dir.Unit or Vector3.zero) * 0.55
					-- out past the fork by 45% of the time (ease out), then back to the fork
					local pos
					if t < 0.45 then
						local u = t / 0.45
						pos = from:Lerp(over, 1 - (1 - u) ^ 3)
					else
						local u = (t - 0.45) / 0.55
						pos = over:Lerp(rest, u * u * (3 - 2 * u))
					end
					show(b, true)
					place(b, part, hand, pos, 0)
				end
			elseif b and not b.drawing then
				show(b, false)
			end
		end
	end
	for char, b in pairs(bands) do
		if not seen[char] then
			destroy(b)
			bands[char] = nil
		end
	end
end

function SlingBand.Start()
	-- after the animation + physics step, so the strands sit on this frame's hands (RenderStepped lagged a frame)
	RunService.Heartbeat:Connect(step)
end

return SlingBand
