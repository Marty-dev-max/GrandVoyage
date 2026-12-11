-- FlagDress (0.1.126-remake, owner: island pirate flags fly the new skull, each group its own mark). Kit.Flag(...,
-- emblem = true) built a cloth (5 x 3.2 x 0.15, Fabric, x WorldScale) with a white ball in the middle that the voxel
-- pass turned into a white cube. At server start this finds those flags in the baked World (no world rebuild, so no
-- WORLD_VERSION bump), removes the cube and tags the cloth "IslandFlag" with the attribute "Emblem" =
-- a Config/SailArt Island id; Controllers/SailCloth draws the emblem on both faces.
--   Daybreak = Mountain Bandits, Marmalade = the Confetti Crew, Shackle Reef = the prison-hulk runaways, blue cloth =
--   the Marines, any other dark flag = the plain Jolly Roger.
-- 0.1.442 (owner: the Marine Cadet intro raises ONE flag, "use that same flag in the game world"): the plain
-- Marine-blue Kit.Flag cloths (60, 110, 220, no emblem ball: the academy pole, the drill yard, the HQ, the headland)
-- get the MarineFlag emblem too, so every Navy flag in the world is the one hoisted in the cutscene.
local CollectionService = game:GetService("CollectionService")

local FD = {}

local BY_ISLAND = { Daybreak = "Bandits", Marmalade = "Confetti", ShackleReef = "Shackles",
	Honeyslope = "NightCats", Barracuda = "Armada", Mikan = "Sawtooth" } -- 0.1.132: the sea gangs' marks too

local function emblemFor(cloth, island)
	local c = cloth.Color
	if c.B > c.R + 0.25 and c.B > c.G + 0.15 then
		return "MarineFlag"
	end
	return BY_ISLAND[island] or "Pirate"
end

-- the Kit.Flag Marine blue (60, 110, 220), a little slack for the stored colour
local function isMarineBlue(c)
	return math.abs(c.R * 255 - 60) < 4 and math.abs(c.G * 255 - 110) < 4 and math.abs(c.B * 255 - 220) < 4
end

-- the island folder a part sits in (World/<IslandId>/...)
local function islandOf(part, world)
	local p = part
	while p and p.Parent ~= world do
		p = p.Parent
	end
	return p and p.Name or nil
end

function FD.Run(world)
	world = world or workspace:FindFirstChild("World")
	if not world then
		return 0
	end
	local n = 0
	for _, d in ipairs(world:GetDescendants()) do
		if d:IsA("BasePart") and d.Material == Enum.Material.Fabric and not d:HasTag("IslandFlag") then
			local s = d.Size
			if s.Z < 0.5 and math.abs(s.X / s.Y - 5 / 3.2) < 0.05 then
				-- the white emblem cube (or ball) at the cloth's middle
				for _, e in ipairs(d.Parent:GetChildren()) do
					if e ~= d and e:IsA("BasePart") and e.Color.R > 0.97 and e.Color.G > 0.97 and e.Color.B > 0.97 and e.Size.X < s.Y * 0.5 and (e.CFrame.Position - d.CFrame.Position).Magnitude < s.Y * 0.2 then
						e:Destroy()
						d:SetAttribute("Emblem", emblemFor(d, islandOf(d, world)))
						CollectionService:AddTag(d, "IslandFlag")
						n += 1
						break
					end
				end
				if not d:HasTag("IslandFlag") and isMarineBlue(d.Color) then
					d:SetAttribute("Emblem", "MarineFlag")
					CollectionService:AddTag(d, "IslandFlag")
					n += 1
				end
			end
		end
	end
	return n
end

return FD
