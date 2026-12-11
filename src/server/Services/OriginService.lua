-- OriginService (remake R2, Config/Origins): the Origin + starting weapon picked when a character is created.
-- Apply() writes them into a slot's save (title menu, before the game loads), SpawnCFrame() is the Origin's start
-- spot on its island, Mult() feeds the Origin perks into rewards and damage.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Origins = require(Shared.Config.Origins)
local MonsterLooks = require(Shared.Config.MonsterLooks)
local Quests = require(Shared.Config.Quests)
local Cutscenes = require(Shared.Config.Cutscenes)
local GameConfig = require(Shared.Config.GameConfig)
local ItemDB = require(Shared.Modules.ItemDB)
local Net = require(Shared.Modules.Net)
local Styles = require(Shared.Config.Styles)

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
				d.quest.pro = { origin = o.id, i = 1, v = Quests.ProVersion }
			end
		end
		-- C3 (owner 8 Dec): the Sea Chart + Ship in a Bottle come from the teacher later (TutorialService), and no
		-- death until the training's final test
		if R and R.TutorialService then
			R.TutorialService.NewCharacter(d)
		else
			d.kitPending, d.tools, d.tut = true, {}, { safe = true }
		end
	end
	-- the starting weapon: the starter knuckles become the chosen weapon (an older slot gets it added + equipped)
	d.inventory = d.inventory or {}
	d.equipment = d.equipment or {}
	local starter
	for i, e in ipairs(d.inventory) do
		if e.uid == "starter_w" and e.id == "Knuckles_Plain" then
			starter = e
			-- 0.1.437 (owner): the pick is your STYLE. Fists = bare fists (the Street Fists come from Dawn Island's trainer)
			if w.bare then
				table.remove(d.inventory, i)
				if d.equipment.weapon == "starter_w" then
					d.equipment.weapon = nil
				end
			end
			break
		end
	end
	-- 0.1.437: the one style you know (Config/Styles); the others are taught by trainers on their islands
	local style = Styles.ByOrigin[weaponId]
	d.styles, d.styleGifts = {}, {}
	if style then
		d.styles[style] = true
		d.styleGifts[style] = not w.bare or nil -- (you already carry its weapon; Fists still get Street Fists from the trainer)
	end
	d.stylesV = 1
	if w.bare then
		d.held = "Fists"
	elseif starter then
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

-- is there room for a body standing at `at` (no collidable part in a 3 x 5.5 x 3 box)?
local function roomFor(at, excl)
	local room = OverlapParams.new()
	room.FilterType = Enum.RaycastFilterType.Exclude
	room.FilterDescendantsInstances = excl
	for _, part in ipairs(workspace:GetPartBoundsInBox(CFrame.new(at + Vector3.new(0, 3, 0)), Vector3.new(3, 5.5, 3), room)) do
		if part.CanCollide then
			return false
		end
	end
	return true
end

-- 0.1.197 (owner: the spawn after character creation should follow the story): the spot where the Origin's intro
-- cutscene ends (Config/Cutscenes `land`, in the intro's anchor units through its frame), facing the way its last
-- shot does. Solid dry ground with room for a body, else the nearest such spot on rings 3 / 6 studs out; nil = none.
local function landCFrame(o)
	local cs = Cutscenes.List[o.id]
	local land, fr = cs and cs.land, cs and cs.frame
	if not land or not fr then
		return nil
	end
	local S = fr.scale or 1.5
	local FM = CFrame.new(fr.x or 0, 0, fr.z or 0) * CFrame.Angles(0, math.rad(fr.yaw or 0), 0)
	local base = FM:PointToWorldSpace(Vector3.new(land.at[1] * S, 0, land.at[2] * S))
	local target
	if land.lookNpc then
		local n = R.WorldBuilder.FindNPC(land.lookNpc, o.island)
		target = n and n.model and n.model.Parent and n.model:GetPivot().Position
	end
	if not target and land.look then
		target = base + FM:VectorToWorldSpace(Vector3.new(land.look[1], 0, land.look[2]))
	end
	local excl = { workspace:FindFirstChild("Monsters") }
	for _, pl in ipairs(game:GetService("Players"):GetPlayers()) do
		table.insert(excl, pl.Character)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excl
	params.RespectCanCollide = true -- leaves, wisps and markers are not ground
	local sea = GameConfig.SeaLevel or 0
	local offsets = { Vector3.zero }
	for _, r in ipairs({ 3, 6 }) do
		for i = 0, 7 do
			local a = math.rad(i * 45)
			table.insert(offsets, Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
		end
	end
	for _, off in ipairs(offsets) do
		local spot = base + off
		local hit = workspace:Raycast(Vector3.new(spot.X, 600, spot.Z), Vector3.new(0, -1200, 0), params)
		local inst = hit and hit.Instance
		local wet = inst and (inst.Material == Enum.Material.Water or inst.Name == "Water" or inst.Name == "CalmWater")
		if hit and not wet and hit.Position.Y > sea + 0.5 then
			local at = Vector3.new(spot.X, hit.Position.Y + 0.5, spot.Z)
			if roomFor(at, excl) then
				local look = target and Vector3.new(target.X, at.Y, target.Z) or (at + FM.LookVector)
				if (look - at).Magnitude < 0.5 then
					look = at + FM.LookVector
				end
				return CFrame.lookAt(at, look)
			end
		end
	end
	return nil
end

-- Admin "originland" tests: the landing spot of any Origin (no save change)
function O.LandCFrame(originId)
	local o = Origins.List[originId or ""]
	return o and landCFrame(o) or nil
end

-- the Origin's start spot: where its intro cutscene ends (0.1.197), else in front of its NPC on its island
-- (nil = the island's normal spawn)
function O.SpawnCFrame(p)
	local o = p and Origins.List[p.origin or ""]
	if not o or p.lastIsland ~= o.island then
		return nil
	end
	local landed = landCFrame(o)
	if landed then
		return landed
	end
	if not o.npc then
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
