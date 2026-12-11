-- Hotbar (0.1.207-remake, owner: "a normal Roblox hotbar"). Keys 1 2 3 4 5 6 7 8 9 0 pick a slot; the same key again
-- puts it away (empty hands, nothing used). A slot holds one thing you can have in your hands:
--   "Fists"                 bare hands (the old BASIC set button): Brawler arts + the common skills
--   "w:<uid>"               a weapon from your bag: picking it equips it (its arts + the common skills)
--   "Fruit"                 your Cursed Fruit's skills (held fruit = the click is the fruit's own move, e.g. Bounce Rocket)
--   "Toki:<Kind>"           a Toki you have (Armament / Observation / Conqueror)
--   "ShipBottle" "SeaChart" "EchoConch"   tools: picking one uses it (uncork the ship, hold the chart up, the conch window)
-- 0.1.219 (owner): tools are not pinned to 9 / 0 any more: they take the next free slot after what you already carry,
-- whenever you get them (the Sea Chart + Ship in a Bottle come from the first quest giver on the way to Daybreak).
-- 0.1.227 (owner): one weapon of each kind on the bar: at most one MELEE and one RANGED weapon
-- (WeaponInfo.Category); putting another one of a kind in swaps it for the one there, which goes back to the Backpack
-- (p.hotbarHidden). Fists, the fruit, Toki and the tools are not weapons and are not counted.
-- Ownership of those two: p.tools (nil = an old save: both owned; a table = only the keys set true, given by quests).
-- The layout is saved on the profile (p.hotbar = 10 keys, "" = empty; p.hotbarHidden = keys the player dragged out to
-- the Backpack, so they are not put back by themselves). p.held = the key in hand ("" = empty hands; nil = old save:
-- the equipped weapon, else Fists). Shared by the server (Hold / SetHotbar, CombatService empty-hands check) and the
-- client (UI/HUD hotbar + UI/Backpack, the ` key).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local ItemDB = require(Shared.Modules.ItemDB)
local Formulas = require(Shared.Modules.Formulas)
local ClassesCfg = require(Shared.Config.Classes)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local FruitsCfg = require(Shared.Config.Fruits)
local WeaponInfo = require(Shared.Modules.WeaponInfo)
local StylesCfg = require(Shared.Config.Styles)

local H = {}
H.Size = 10
H.TOOLS = { ShipBottle = ClassesCfg.ShipBottle, SeaChart = ClassesCfg.HeldMap, EchoConch = ClassesCfg.EchoConch }
-- 0.1.271 (owner): only Conqueror stays a hotbar slot; Armament (J) and Observation (G) are switches now (TokiService)
-- and an old save's "Toki:Armament" / "Toki:Observation" slot resolves to nothing, so it drops off the bar by itself
H.TOKI = { "Conqueror" }
H.TOKI_SET = { Conqueror = 6 } -- Shared/Modules/SkillSets index
H.TOKI_ICON = { Armament = "toki_arm", Observation = "toki_obs", Conqueror = "toki_conq" }

-- do you have this tool? The conch is a bag item; the chart and the bottle are given (p.tools, see the top)
function H.HasTool(p, key)
	if key == "EchoConch" then
		for _, e in ipairs(p and p.inventory or {}) do
			if e.id == "EchoConch" then
				return true
			end
		end
		return false
	end
	if not p or not H.TOOLS[key] then
		return false
	end
	return type(p.tools) ~= "table" or p.tools[key] == true
end

local function hasToki(p, kind)
	return type(p.toki) == "table" and p.toki[kind] ~= nil
end

-- the weapon entry of a "w:<uid>" key (nil = not in the bag any more / not a weapon)
function H.WeaponEntry(p, key)
	local uid = type(key) == "string" and string.match(key, "^w:(.+)$")
	local e = uid and Formulas.FindItem(p, uid)
	local def = e and ItemDB.ForEntry(e)
	if def and def.slot == "weapon" then
		return e, def
	end
	return nil
end

-- 0.1.437 (owner): the martial-arts lines (Fist Style = weaponType Knuckles, Leg Style = Shoes) are FIGHTING STYLES:
-- they never get a slot of their own, they ride the "Fists" slot. Holding Fists = fighting with your martial style
-- weapon (still a real, refinable weapon item in the Backpack, Martial Arts section). Which one: p.martial = its uid
-- ("" = plain bare fists by choice); nil = the equipped martial weapon, else the first one in the bag whose style you
-- know (Config/Styles). Weapon-type styles (katana, slingshot, staff, mallet, pouch) stay normal weapon slots.
function H.IsMartial(def)
	return def ~= nil and def.slot == "weapon" and (def.weaponType == "Knuckles" or def.weaponType == "Shoes")
end
local function martialOk(p, e)
	local def = e and ItemDB.ForEntry(e)
	if H.IsMartial(def) and StylesCfg.Learned(p, StylesCfg.ByWeaponType[def.weaponType]) then
		return def
	end
	return nil
end
-- the martial style weapon the Fists slot fights with: entry, def (nil = plain bare fists)
function H.MartialEntry(p)
	if not p or p.martial == "" then
		return nil
	end
	if type(p.martial) == "string" then
		local e = Formulas.FindItem(p, p.martial)
		local def = martialOk(p, e)
		if def then
			return e, def
		end
	end
	local uid = p.equipment and p.equipment.weapon
	local e = uid and Formulas.FindItem(p, uid)
	local def = martialOk(p, e)
	if def then
		return e, def
	end
	for _, x in ipairs(p.inventory or {}) do
		def = martialOk(p, x)
		if def then
			return x, def
		end
	end
	return nil
end
-- is this a "w:<uid>" key of a martial weapon? (it means the Fists slot)
function H.IsMartialKey(p, key)
	local _, def = H.WeaponEntry(p, key)
	return H.IsMartial(def)
end

-- 0.1.227: "melee" / "ranged" for a weapon key you have, nil for anything else (Fists, fruit, Toki, tools; 0.1.437:
-- martial weapons too, they ride the Fists slot)
function H.CatOf(p, key)
	local _, def = H.WeaponEntry(p, key)
	return def and not H.IsMartial(def) and WeaponInfo.Category(def) or nil
end

-- one weapon of each kind: keep the one in slot `keep` (the one just put in), else the first; the others leave the
-- bar (slot = "") and are returned so the caller can mark them hidden (they go back to the Backpack)
function H.OneEach(p, slots, keep)
	local taken, dropped = {}, {}
	local kc = keep and H.CatOf(p, slots[keep])
	if kc then
		taken[kc] = keep
	end
	for i = 1, H.Size do
		local c = slots[i] ~= "" and H.CatOf(p, slots[i])
		if c and taken[c] ~= i then
			if taken[c] then
				table.insert(dropped, slots[i])
				slots[i] = ""
			else
				taken[c] = i
			end
		end
	end
	return slots, dropped
end

-- what a key is right now: { kind = "fists" | "weapon" | "fruit" | "toki" | "tool", key, name, icon, def/entry/skill }
-- nil = you do not have it (sold weapon, no fruit, no Toki, no conch)
function H.Resolve(p, key)
	if not p or type(key) ~= "string" or key == "" then
		return nil
	end
	if key == "Fists" then
		local e, def = H.MartialEntry(p) -- 0.1.437: your martial style shows (and fights) in the Fists slot
		if e then
			return { kind = "fists", key = key, name = def.name or e.id, icon = def.weaponType == "Shoes" and "boots" or "knuckles", entry = e, def = def, martial = true }
		end
		return { kind = "fists", key = key, name = "Fists", icon = "knuckles" }
	elseif key == "Fruit" then
		local f = p.fruit and FruitsCfg.ById[p.fruit.id]
		return f and { kind = "fruit", key = key, name = f.name or p.fruit.id, icon = "fruit_" .. string.lower(p.fruit.id), fruit = f } or nil
	elseif H.TOOLS[key] then
		if not H.HasTool(p, key) then
			return nil
		end
		local sk = H.TOOLS[key]
		return { kind = "tool", key = key, name = sk.name, skill = sk }
	end
	local kind = string.match(key, "^Toki:(%a+)$")
	if kind then
		return (H.TOKI_SET[kind] and hasToki(p, kind)) and { kind = "toki", key = key, name = kind .. SN.Text(" Toki"), icon = H.TOKI_ICON[kind], toki = kind } or nil
	end
	local e, def = H.WeaponEntry(p, key)
	if e then
		return { kind = "weapon", key = key, name = def.name or e.id, entry = e, def = def }
	end
	return nil
end

-- everything you could put on the hotbar (the Backpack grid), in a stable order
function H.Entries(p)
	local out = {}
	local function add(key)
		local r = H.Resolve(p, key)
		if r then
			table.insert(out, r)
		end
	end
	add("Fists")
	local me = H.MartialEntry(p) -- 0.1.437: the martial style in the Fists slot is not listed twice
	for _, e in ipairs(p and p.inventory or {}) do
		local def = ItemDB.ForEntry(e)
		if def and def.slot == "weapon" and e ~= me then
			add("w:" .. e.uid)
		end
	end
	add("Fruit")
	for _, k in ipairs(H.TOKI) do
		add("Toki:" .. k)
	end
	add("EchoConch")
	add("SeaChart")
	add("ShipBottle")
	return out
end

-- 0.1.262 (owner): the Backpack and the hotbar group things as Weapons / Martial Arts / Fruit (+ Toki, Tools).
-- Martial Arts = bare hands and the Fist Style / Leg Style lines (weaponType Knuckles / Shoes).
H.SECTIONS = {
	{ id = "weapons", name = "Weapons", icon = "sword", color = Color3.fromRGB(235, 190, 80) },
	{ id = "martial", name = "Martial Arts", icon = "knuckles", color = Color3.fromRGB(240, 120, 90) },
	{ id = "fruit", name = "Fruit", icon = "fruit_unknown", color = Color3.fromRGB(190, 110, 235) },
	{ id = "toki", name = SN.Text("Toki"), icon = "toki_conq", color = Color3.fromRGB(110, 200, 240) },
	{ id = "tools", name = "Tools", icon = "map", color = Color3.fromRGB(150, 200, 120) },
}
H.SECTION_BY_ID = {}
for i, s in ipairs(H.SECTIONS) do
	s.order = i
	H.SECTION_BY_ID[s.id] = s
end
local MARTIAL = { Knuckles = true, Shoes = true, Fists = true }

-- the section of a resolved entry (H.Resolve)
function H.Section(r)
	if not r then
		return nil
	end
	if r.kind == "fists" then
		return H.SECTION_BY_ID.martial
	elseif r.kind == "weapon" then
		return H.SECTION_BY_ID[r.def and MARTIAL[r.def.weaponType] and "martial" or "weapons"]
	elseif r.kind == "fruit" then
		return H.SECTION_BY_ID.fruit
	elseif r.kind == "toki" then
		return H.SECTION_BY_ID.toki
	end
	return H.SECTION_BY_ID.tools
end

local function equippedKey(p)
	local uid = p and p.equipment and p.equipment.weapon
	if uid and H.IsMartialKey(p, "w:" .. uid) then
		return "Fists" -- 0.1.437: a martial weapon in hand = the Fists slot
	end
	return uid and ("w:" .. uid) or nil
end

-- the 10 slots as they show: the saved layout without things you lost, plus new things put in by themselves
-- (Fists, the weapon in hand, your fruit, Toki, the tools) unless you dragged them out (p.hotbarHidden)
function H.Layout(p)
	local slots = {}
	local used = {}
	local saved = p and type(p.hotbar) == "table" and p.hotbar or {}
	for i = 1, H.Size do
		local k = saved[i]
		if type(k) == "string" and H.IsMartialKey(p, k) then
			k = "Fists" -- 0.1.437: martial weapons ride the Fists slot
		end
		if type(k) == "string" and k ~= "" and not used[k] and H.Resolve(p, k) then
			slots[i] = k
			used[k] = true
		else
			slots[i] = ""
		end
	end
	H.OneEach(p, slots)
	local hidden = p and type(p.hotbarHidden) == "table" and p.hotbarHidden or {}
	local function place(key)
		if not key or used[key] or hidden[key] or not H.Resolve(p, key) then
			return
		end
		-- 0.1.227: a weapon goes in by itself only when no weapon of its kind is on the bar yet
		local c = H.CatOf(p, key)
		if c then
			for i = 1, H.Size do
				if slots[i] ~= "" and H.CatOf(p, slots[i]) == c then
					return
				end
			end
		end
		for i = 1, H.Size do
			if slots[i] == "" then
				slots[i] = key
				used[key] = true
				return
			end
		end
	end
	-- everything from slot 1 up, in the next free slot: fighting things first, then the tools (0.1.219: no longer
	-- kept apart at 9 / 0; a tool you get later lands right after what you carry, and you move it in the Backpack)
	place("Fists")
	place(equippedKey(p))
	place("Fruit")
	for _, k in ipairs(H.TOKI) do
		place("Toki:" .. k)
	end
	place("SeaChart")
	place("ShipBottle")
	place("EchoConch")
	return slots
end

-- 0.1.219: the saves of 0.1.207..0.1.218 have the tools parked at the end (filled from slot 0 down): free those
-- spots once (p.hotbarV 2) so Layout puts them in the next free slots instead
-- 0.1.227: older saves may carry several weapons of a kind (three swords on 4 5 6): keep the first melee and the first
-- ranged one, the rest go back to the Backpack (p.hotbarHidden), once (p.hotbarV 3)
function H.Migrate(p)
	if not p or (tonumber(p.hotbarV) or 1) >= 3 then
		return
	end
	if type(p.hotbar) == "table" then
		if (tonumber(p.hotbarV) or 1) < 2 then
			for i = H.Size - 2, H.Size do
				if H.TOOLS[p.hotbar[i]] then
					p.hotbar[i] = ""
				end
			end
		end
		local slots = table.clone(p.hotbar)
		local _, dropped = H.OneEach(p, slots)
		if #dropped > 0 then
			p.hotbarHidden = type(p.hotbarHidden) == "table" and p.hotbarHidden or {}
			for _, k in ipairs(dropped) do
				p.hotbarHidden[k] = true
			end
		end
		p.hotbar = slots
		p.hotbar = H.Layout(p)
	end
	p.hotbarV = 3
end

-- the key in hand: p.held, or for an old save the weapon (else Fists); a held thing you lost = empty hands
function H.Held(p)
	if not p then
		return ""
	end
	local k = p.held
	if k == nil then
		return equippedKey(p) or "Fists"
	end
	if H.IsMartialKey(p, k) then
		return "Fists" -- 0.1.437
	end
	if k ~= "" and not H.Resolve(p, k) then
		return ""
	end
	return k
end

-- do the hands fight? (fists, a weapon, the fruit or a Toki; not empty hands and not a tool)
function H.Fights(p)
	local r = H.Resolve(p, H.Held(p))
	return r ~= nil and r.kind ~= "tool"
end

-- a layout sent by the client: 10 strings, each one you really have (or ""), no repeats, one weapon of each kind
-- (0.1.227; returns the layout + the weapons it took off)
function H.Sanitize(p, slots)
	local out, used = {}, {}
	for i = 1, H.Size do
		local k = type(slots) == "table" and slots[i]
		if type(k) == "string" and #k <= 48 and H.IsMartialKey(p, k) then
			k = "Fists" -- 0.1.437: a martial weapon dragged onto the bar = the Fists slot (SetHotbar picks it as p.martial)
		end
		if type(k) == "string" and #k <= 48 and k ~= "" and not used[k] and H.Resolve(p, k) then
			out[i] = k
			used[k] = true
		else
			out[i] = ""
		end
	end
	return H.OneEach(p, out)
end

return H
