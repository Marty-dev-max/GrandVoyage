-- FoodEat (0.1.407, owner: "เวลากินเนื้อเติมเลือด เราให้หยิบเนื้อขึ้นมากินตามขนาดของเนื้อที่กิน ทำโมเดลออกมาด้วย"): the
-- eating show on every client near the eater, from the reliable "FoodEat" FX (InventoryService eatScene). The server
-- welds the food's own voxel model ("EatingFood", Shared/Modules/ItemModels.BuildHeld: the Bag look, sized by the
-- food: snack / big shank / feast-size bone-in meat) in the right fist and takes the bitten blocks away. Here:
--   the eater's own client plays the clip (Food_Eat_S / _M / _L, Config/AnimClips; it replicates) and stops it when
--   the food is put away early (an attack, a skill or a dash: the server destroys the model);
--   every client: chewing faces, crumbs in the food's colour + a crunch at the mouth on each bite (clip `bites`), and
--   a drawn weapon in the right hand hides meanwhile (LocalTransparencyModifier, this client only).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Anim = require(Shared.Modules.Anim)
local Faces = require(Shared.Modules.Faces)
local Clips = require(Shared.Config.AnimClips)
local Voxels = require(script.Parent.Voxels)
local Audio = require(script.Parent.Audio)

local FoodEat = {}

local MEAT = Color3.fromRGB(178, 78, 54)

-- the mouth: a little below the middle of the head's front (the voxel head when the avatar has one)
local function mouth(char)
	local head = char:FindFirstChild("VoxelHead") or char:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return nil
	end
	local cf = head.CFrame
	return cf.Position + cf.LookVector * (head.Size.Z * 0.55) - cf.UpVector * (head.Size.Y * 0.18)
end

-- the weapon models welded to the right hand (WeaponService DRAWN) hide while the food is in it
local function handWeapons(char)
	local hand = char:FindFirstChild("RightHand")
	local list = {}
	if not hand then
		return list
	end
	for _, m in ipairs(char:GetChildren()) do
		if m:IsA("Model") and string.sub(m.Name, 1, 9) == "GVWeapon_" then
			local w = m:FindFirstChildWhichIsA("WeldConstraint", true)
			if w and (w.Part0 == hand or w.Part1 == hand) then
				table.insert(list, m)
			end
		end
	end
	return list
end
local function setHidden(models, on)
	for _, m in ipairs(models) do
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				p.LocalTransparencyModifier = on and 1 or 0
			end
		end
	end
end

function FoodEat.Play(d)
	local char = type(d) == "table" and d.char
	if typeof(char) ~= "Instance" or not char.Parent then
		return
	end
	local clipName = type(d.clip) == "string" and d.clip or "Food_Eat_S"
	local clip = Clips[clipName]
	if not clip then
		return
	end
	local len = clip.keys[#clip.keys].t
	local bites = type(d.bites) == "table" and d.bites or clip.bites or {}
	local color = typeof(d.color) == "Color3" and d.color or MEAT
	local hum = char:FindFirstChildOfClass("Humanoid")
	local mine = char == Players.LocalPlayer.Character
	if mine and hum then
		Anim.Play(hum, clipName, { fade = 0.12 })
	end
	local food = char:FindFirstChild("EatingFood")
	local function eating()
		return food ~= nil and food.Parent == char
	end
	local start = os.clock()
	task.spawn(function()
		if not food then
			food = char:WaitForChild("EatingFood", 0.6)
		end
		if not food then
			return
		end
		-- put away early (attack / skill / dash, or a new meal): stop the clip
		food.AncestryChanged:Wait()
		if mine and hum and os.clock() - start < len - 0.1 and char:FindFirstChild("EatingFood") == nil then
			Anim.Stop(hum, clipName, 0.15)
		end
	end)
	local hidden = handWeapons(char)
	setHidden(hidden, true)
	task.delay(len, function()
		setHidden(hidden, false)
	end)
	-- chewing: mouth open on each bite, then two chews
	local seq = {}
	for _, t in ipairs(bites) do
		table.insert(seq, { math.max(0, t - 0.08), "Bite", 0.14 })
		table.insert(seq, { t + 0.12, "Chew", 0.12 })
		table.insert(seq, { t + 0.26, "Chew", 0.12 })
	end
	Faces.Play(char, seq)
	for i, t in ipairs(bites) do
		task.delay(t, function()
			if not char.Parent or (food and not eating()) then
				return
			end
			local at = mouth(char)
			if not at then
				return
			end
			local big = clipName == "Food_Eat_L"
			Voxels.Pixels(at, { count = big and 14 or 9, colors = { color, color:Lerp(Color3.new(1, 1, 1), 0.3), color:Lerp(Color3.new(0, 0, 0), 0.25) },
				size = big and 0.2 or 0.15, speed = 4.5, up = 3.5, gravity = 30, life = 0.6, spread = 0.35 })
			-- the Eat sound (sound lane: a real chew recording) a little higher and softer on every next bite
			local s, has = Audio.Pick("EatFood", "PunchHit")
			Audio.Play3D(s, at, { pitch = (has and 1 or 1.9) * (1 + (i - 1) * 0.05) * (big and 0.9 or 1), volume = has and (big and 0.9 or 0.75) or 0.3 })
		end)
	end
end

-- 0.1.426: the clips are uploaded assets that load on first use, so the first meal of each size started late (the
-- server took the bites while the arm was still down; seen in Studio). Load the eat clips (and the fruit one) as soon
-- as the local character spawns: Anim.Track caches them per Animator, so the first Play starts at once.
local WARM = { "Food_Eat_S", "Food_Eat_M", "Food_Eat_L", "Fruit_Eat" }
local function warm(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	task.wait(2) -- after the spawn rush (Locomotion loads its tracks first)
	for _, name in ipairs(WARM) do
		if hum.Parent then
			Anim.Track(hum, name)
		end
	end
end
local lp = Players.LocalPlayer
if lp then
	lp.CharacterAdded:Connect(function(c)
		task.spawn(warm, c)
	end)
	if lp.Character then
		task.spawn(warm, lp.Character)
	end
end

return FoodEat
