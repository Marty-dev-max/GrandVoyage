-- FruitEat (Fruits v3 F7, 0.1.248, owner: "an eating animation: bite -> bitter face -> throw up"). Played on every
-- client near the eater by the reliable "FruitEat" FX (FruitService EatFruit; VFX handlers.FruitEat calls Play):
--   0.00-1.45  the fruit (server model "EatingFruit" in the right fist) comes up, one big bite (crumbs), chewing
--   1.55       a shudder with the head turned away: Bitter face + little grey "yuck" pixels
--   1.95-2.45  doubled over, hand on the stomach: Gag, then Vomit = a gush of voxel goo (sick green + the fruit's color)
--   2.70       wiping the mouth, Queasy face; FruitService flares the power (JobChange) at Fruits.EatSeconds
-- The eater's own client plays the clip (Fruit_Eat, replicates); the faces swap on every client (Shared/Modules/Faces).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Anim = require(Shared.Modules.Anim)
local Faces = require(Shared.Modules.Faces)
local Voxels = require(script.Parent.Voxels)
local Audio = require(script.Parent.Audio)

local FruitEat = {}

local SICK = Color3.fromRGB(150, 190, 70)
local SICK2 = Color3.fromRGB(110, 150, 50)
local YUCK = Color3.fromRGB(120, 120, 130)

-- the mouth: a little below the middle of the head's front
local function mouth(char)
	local head = char:FindFirstChild("Head")
	if not head then
		return nil
	end
	local cf = head.CFrame
	return cf.Position + cf.LookVector * (head.Size.Z * 0.6) - cf.UpVector * (head.Size.Y * 0.18), cf
end

function FruitEat.Play(d)
	local char = type(d) == "table" and d.char
	if typeof(char) ~= "Instance" or not char.Parent then
		return
	end
	local color = typeof(d.color) == "Color3" and d.color or Color3.fromRGB(170, 90, 230)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if char == Players.LocalPlayer.Character and hum then
		Anim.Play(hum, "Fruit_Eat", { fade = 0.1 })
	end
	Faces.Play(char, {
		{ 0.45, "Bite", 0.3 },
		{ 0.8, "Chew", 0.15 }, { 0.98, "Bite", 0.12 }, { 1.12, "Chew", 0.16 }, { 1.3, "Bite", 0.1 }, { 1.42, "Chew", 0.14 },
		{ 1.55, "Bitter", 0.4 },
		{ 1.95, "Gag", 0.25 },
		{ 2.2, "Vomit", 0.5 },
		{ 2.7, "Queasy", 1.5 },
	})
	-- the bite: crumbs of the fruit
	task.delay(0.58, function()
		local at = mouth(char)
		if at then
			Voxels.Pixels(at, { count = 10, colors = { color, color:Lerp(Color3.new(1, 1, 1), 0.35) }, size = 0.16, speed = 5, up = 4, gravity = 30, life = 0.6, spread = 0.3 })
			-- 0.1.329: a real bite recording once FruitEat has an id (Config/Sounds), the pitched-up punch until then
			local bite, has = Audio.Pick("FruitEat", "PunchHit")
			Audio.Play3D(bite, at, { pitch = has and 1 or 1.9, volume = has and 1 or 0.35 })
		end
	end)
	-- the bitter shudder: grey "yuck" pixels puff off the head
	task.delay(1.58, function()
		local at = mouth(char)
		if at then
			Voxels.Pixels(at + Vector3.new(0, 0.9, 0), { count = 14, colors = { YUCK, SICK }, size = 0.14, speed = 6, up = 3, gravity = -2, life = 0.7, spread = 0.8 })
		end
	end)
	-- throwing up: a gush of goo out of the mouth, forward and down
	task.delay(2.2, function()
		local at, cf = mouth(char)
		if not at then
			return
		end
		local fwd = cf.LookVector
		local dir = (fwd - Vector3.new(0, 0.6, 0)).Unit * 9
		Audio.Play("WaterGush", { pos = at, pitch = 1.35, volume = 0.45 })
		for k = 0, 2 do
			task.delay(k * 0.09, function()
				if not char.Parent then
					return
				end
				local p = mouth(char) or at
				Voxels.Blocks(p, { count = 7, colors = { SICK, SICK2, color }, size = { 0.18, 0.4 }, speed = 2, up = 1, dir = dir,
					spread = 0.2, neon = false, collide = true, life = 1.6, spin = 6 })
				Voxels.Pixels(p, { count = 8, colors = { SICK, color }, size = 0.12, speed = 3, up = 0, gravity = 40, life = 0.5, spread = 0.2 })
			end)
		end
	end)
end

return FruitEat
