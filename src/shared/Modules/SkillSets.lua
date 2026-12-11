-- SkillSets (v0.25.71, owner): the hotbar is 6 SETS of up to 6 skills. Keys 1-6 pick the set, E R F Z X C cast the
-- skills of the set you are on (like most action games). Every set fills itself from where its skills come from:
--   1 Class   = your class's skills            2 Fruit       = your Cursed Fruit's skills (locked by Mastery)
--   3 Basic   = Ship in a Bottle, Sea Chart, Heavy Attack, First Aid (later: weapon arts in the second sea)
--   4 Armament / 5 Observation / 6 Conqueror = Toki skills (the whole set is locked until you have that Toki)
-- Auto Battle uses the skills of the sets ticked in settings.autoSets (all by default): tick only 2 to farm Mastery.
-- Used by the client (HUD, Combat, Skills window) and the server (SetAutoSettings check).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local ClassesCfg = require(Shared.Config.Classes)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local FruitsCfg = require(Shared.Config.Fruits)
local TokiCfg = require(Shared.Config.Toki)
local MasteryCfg = require(Shared.Config.Mastery)
local WeaponSkills = require(Shared.Config.WeaponSkills)
local FinishersCfg = require(Shared.Config.Finishers)
local StylesCfg = require(Shared.Config.Styles)
local WeaponInfo = require(Shared.Modules.WeaponInfo)

local S = {}
S.Size = 6
S.Sets = {
	{ id = "Class", name = "Arts" }, -- remake R3: Weapon Arts (the skills of the weapon in hand)
	{ id = "Fruit", name = SN.Text("Cursed Fruit") },
	{ id = "Basic", name = "Basic" },
	-- 0.1.271: Armament / Observation are switches (J / G), not sets: kept here (empty, closed) so set 6 stays Conqueror
	{ id = "Armament", name = SN.Text("Armament Toki"), toki = "Armament", switch = true },
	{ id = "Observation", name = SN.Text("Observation Toki"), toki = "Observation", switch = true },
	{ id = "Conqueror", name = SN.Text("Conqueror Toki"), toki = "Conqueror" },
}

local function hasToki(p, kind)
	return type(p.toki) == "table" and p.toki[kind] ~= nil
end

-- the skills of set n: a list of { skill = def, ready = bool } (ready = learned / unlocked)
function S.Skills(p, n)
	local set = S.Sets[n]
	local out = {}
	if not p or not set then
		return out
	end
	local function add(sk, ready)
		-- 0.1.394 (owner: "ให้ล็อคซ่อนไว้ก่อน"): a skill you have not unlocked yet is not listed at all (it showed as a
		-- dim slot and new players thought it should work); it appears once ready. Every consumer (HUD row, keys,
		-- tooltips, Auto Battle) reads this list, so the slots stay in step.
		if not ready then
			return
		end
		if #out < S.Size then
			table.insert(out, { skill = sk, ready = ready })
		end
	end
	if set.id == "Class" then
		local cls = ClassesCfg.Classes[p.class]
		-- 0.1.437 (owner): the Arts of a style you have not learned from its trainer stay locked (Config/Styles); a
		-- famous weapon's own signature skills below do not need the lesson
		local open = StylesCfg.ArtsOpen(p, p.class)
		for _, sk in ipairs(cls and cls.skills or {}) do
			add(sk, open and (p.skills[sk.id] or 0) > 0)
		end
		for _, e in ipairs(WeaponSkills.For(WeaponInfo.WeaponId(p), p)) do -- 0.1.102 boss weapon signature skills
			add(e.skill, e.ready)
		end
	elseif set.id == "Fruit" then
		local f = p.fruit and FruitsCfg.ById[p.fruit.id]
		for _, sk in ipairs(f and f.skills or {}) do
			add(sk, FruitsCfg.SkillOpen(p.fruit, sk)) -- 0.1.221
		end
	elseif set.id == "Basic" then
		-- 0.1.207: Ship in a Bottle, Sea Chart and Echo Conch left the set: they are hotbar tools now (Modules/Hotbar)
		for _, sk in ipairs(ClassesCfg.Classes.Common.skills) do
			add(sk, (p.skills[sk.id] or 0) > 0)
		end
		local fin = FinishersCfg.Active(p) -- U8 Legends: the secret finisher a Trusted island taught you
		if fin then
			add(fin, true)
		end
		-- remake M4: Mastery skills join the set only once their field is high enough (no dim slots for most players)
		for _, sk in ipairs(MasteryCfg.Skills) do
			if MasteryCfg.Level(p, sk.mastery) >= sk.lv then
				add(sk, true)
			end
		end
	elseif set.toki then
		for _, sk in ipairs(TokiCfg.Skills) do
			if sk.toki == set.toki then
				add(sk, hasToki(p, set.toki))
			end
		end
	end
	return out
end

-- 0.1.207 (owner: Roblox hotbar): the skill row of the thing in hand (a Modules/Hotbar key). Fists / a weapon = its
-- arts (Class set) then the common skills (Basic set) up to S.Size; the fruit = set 2; a Toki = its set; a tool or
-- empty hands = nothing. Returns list, set index (nil = no set)
function S.ForHeld(p, heldKey)
	if not p or type(heldKey) ~= "string" or heldKey == "" then
		return {}, nil
	end
	if heldKey == "Fruit" then
		return S.Skills(p, 2), 2
	end
	local kind = string.match(heldKey, "^Toki:(%a+)$")
	if kind then
		for n, set in ipairs(S.Sets) do
			if set.toki == kind then
				return S.Skills(p, n), n
			end
		end
		return {}, nil
	end
	if heldKey ~= "Fists" and string.sub(heldKey, 1, 2) ~= "w:" then
		return {}, nil -- a tool
	end
	local out = S.Skills(p, 1)
	for _, e in ipairs(S.Skills(p, 3)) do
		if #out >= S.Size then
			break
		end
		table.insert(out, e)
	end
	return out, 1
end

-- can you switch to set n at all? (a fruit to use, a Toki you have)
function S.Open(p, n)
	local set = S.Sets[n]
	if not p or not set then
		return false
	end
	if set.id == "Fruit" then
		return p.fruit ~= nil
	elseif set.switch then
		return false
	elseif set.toki then
		return hasToki(p, set.toki)
	end
	return true
end

-- the skill id in slot i of set n ("" = empty or not ready)
function S.Id(p, n, i)
	local e = S.Skills(p, n)[i]
	return e and e.ready and e.skill.id or ""
end

-- may Auto Battle use set n? (settings.autoSets[n] ~= false; every set by default)
function S.Auto(p, n)
	local a = p and p.settings and p.settings.autoSets
	return type(a) ~= "table" or a[n] ~= false
end

return S
