-- OriginService (remake R2, Config/Origins): the Origin + starting weapon picked when a character is created.
-- Apply() writes them into a slot's save (title menu, before the game loads), SpawnCFrame() is the Origin's start
-- spot on its island, Mult() feeds the Origin perks into rewards and damage.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Origins = require(Shared.Config.Origins)
local MonsterLooks = require(Shared.Config.MonsterLooks)
local Quests = require(Shared.Config.Quests)
local ItemDB = require(Shared.Modules.ItemDB)
local Net = require(Shared.Modules.Net)

local O = {}
local R

function O.Init(registry)
	R = registry
end

-- C1 (Plan-OriginCutscenes): a new character watches its Origin's intro cutscene once (Controllers/Cutscene reads the
-- player attribute IntroOrigin, set by PlayerService on load while p.seenIntro == false; older saves have nil = seen).
-- The client says IntroSeen when it ends or is skipped; replays from Memories are client-only.
function O.Start()
	Net.Handle("IntroSeen", function(player)
		local p = R.DataService.Get(player)
		if not p then
			return false, "Not loaded"
		end
		if p.seenIntro == false then
			p.seenIntro = true
			R.PlayerService.MarkDirty(player)
		end
		player:SetAttribute("IntroOrigin", nil)
		return true
	end, 1)
end

-- a slot save picks its Origin once. Returns true, or false + reason.
function O.Apply(d, originId, weaponId)
	local o = Origins.List[originId or ""]
	local w = Origins.Weapons[weaponId or ""]
	if not o then
		return false, "Pick an Origin"
	end
	if not w or not ItemDB.Get(w.item) then
		return false, "Pick a starting weapon"
	end
	if d.origin then
		return false, "This character already has an Origin"
	end
	d.origin = o.id
	d.originWeapon = weaponId
	d.originSpawn = true -- the first spawn goes to the Origin's spot (PlayerService onCharacter)
	d.seenIntro = false -- C1: play the Origin intro cutscene once (O.Start IntroSeen)
	-- R5: a new character starts on its Origin's home island (an older save that already played somewhere stays put)
	if (d.level or 1) <= 1 and o.island then
		d.unlocked = d.unlocked or {}
		d.unlocked[o.island] = true
		d.lastIsland = o.island
		-- R5 (0.1.27): the Origin's prologue quest on that island runs before the Daybreak tutorial
		if Quests.Prologue[o.id] then
			d.quest = type(d.quest) == "table" and d.quest or { step = 1, progress = 0 }
			if (d.quest.step or 1) == 1 and (d.quest.progress or 0) == 0 then
				d.quest.pro = { origin = o.id, i = 1 }
			end
		end
	end
	-- the starting weapon: the starter knuckles become the chosen weapon (an older slot gets it added + equipped)
	d.inventory = d.inventory or {}
	d.equipment = d.equipment or {}
	local starter
	for _, e in ipairs(d.inventory) do
		if e.uid == "starter_w" and e.id == "Knuckles_Plain" then
			starter = e
		end
	end
	if starter then
		starter.id = w.item
		d.equipment.weapon = starter.uid
	else
		table.insert(d.inventory, { uid = "origin_w", id = w.item, qty = 1, refine = 0, cards = {} })
		d.equipment.weapon = "origin_w"
	end
	for i, k in ipairs(o.kit or {}) do
		local def = ItemDB.Get(k[1])
		if def then
			local entry = { uid = "origin_k" .. i, id = k[1], qty = k[2] or 1 }
			if def.slot then
				entry.refine, entry.cards = 0, {}
			end
			table.insert(d.inventory, entry)
		end
	end
	if o.faction then
		d.faction = o.faction
	end
	if o.bounty then
		d.bounty = math.max(d.bounty or 0, o.bounty)
	end
	return true
end

-- the Origin's start spot: in front of its NPC on its island (nil = the island's normal spawn)
function O.SpawnCFrame(p)
	local o = p and Origins.List[p.origin or ""]
	if not o or not o.npc or p.lastIsland ~= o.island then
		return nil
	end
	local n = R.WorldBuilder.FindNPC(o.npc, o.island)
	if not n or not n.model or not n.model.Parent then
		return nil
	end
	local pivot = n.model:GetPivot()
	local look = pivot.LookVector * Vector3.new(1, 0, 1)
	look = look.Magnitude > 0.1 and look.Unit or Vector3.new(0, 0, -1)
	local foot = pivot.Position.Y - 2.6
	-- stand on solid ground near the NPC's own floor (a floor inside a building, the street...). 0.1.60: the spot in
	-- front of an NPC at a jetty edge was open sea (a new character spawned under water): try the front first, then
	-- the sides and the back, and never water or anything far below the NPC's feet; none = the island SpawnPoint.
	-- The spot also needs room for a body: a pine in front of the Bastion Rock registrar put the character INSIDE the
	-- tree and physics flung it into the sea.
	local room = OverlapParams.new()
	room.FilterType = Enum.RaycastFilterType.Exclude
	room.FilterDescendantsInstances = { n.model, workspace:FindFirstChild("Monsters") }
	local function clear(at)
		for _, part in ipairs(workspace:GetPartBoundsInBox(CFrame.new(at + Vector3.new(0, 3, 0)), Vector3.new(3, 5.5, 3), room)) do
			if part.CanCollide then
				return false
			end
		end
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { n.model, workspace:FindFirstChild("Monsters") }
	for _, turn in ipairs({ 0, 45, -45, 90, -90, 135, -135, 180 }) do
		for _, dist in ipairs({ 8, 5 }) do
			local dir = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(look)
			local spot = pivot.Position + dir * dist
			local hit = workspace:Raycast(Vector3.new(spot.X, foot + 6, spot.Z), Vector3.new(0, -14, 0), params)
			local inst = hit and hit.Instance
			local wet = inst and (inst.Material == Enum.Material.Water or inst.Name == "Water" or inst.Name == "CalmWater")
			local at = hit and Vector3.new(spot.X, hit.Position.Y + 0.5, spot.Z)
			if hit and not wet and math.abs(hit.Position.Y - foot) <= 5 and clear(at) then
				return CFrame.lookAt(at, Vector3.new(pivot.Position.X, at.Y, pivot.Position.Z))
			end
		end
	end
	return nil
end

-- is a monster definition a person (bandits, Marines, pirates, fish-folk...)?
function O.IsHuman(def)
	return def ~= nil and (MonsterLooks.ById[def.id] ~= nil or (def.style and (def.style.shape == "humanoid" or def.style.shape == "fishman")))
end

-- reward multiplier for an EXP / Doubloon source: src = { kind = "mob" | "boss" | "chest" | "dungeon", human = bool }
function O.RewardMult(p, src, what)
	if not p or not p.origin or type(src) ~= "table" then
		return 1
	end
	local k = 1
	if src.kind == "boss" then
		k *= Origins.Mult(p.origin, what == "beli" and "bossBeli" or "bossExp")
	elseif src.kind == "mob" and what == "exp" then
		k *= Origins.Mult(p.origin, "mobExp")
	elseif src.kind == "chest" or src.kind == "dungeon" then
		k *= Origins.Mult(p.origin, what == "beli" and "chestBeli" or "chestExp")
	end
	if src.human then
		k *= Origins.Mult(p.origin, what == "beli" and "humanBeli" or "humanExp")
	end
	return k
end

-- damage multiplier from the Origin (Relic Seeker hits softer early on)
function O.DamageMult(p)
	return p and Origins.Mult(p.origin, "damage", p.baseLevel) or 1
end

return O
