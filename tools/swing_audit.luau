-- Swing trail audit (0.1.122): for every weapon type, the clips its basic combo and skills play, which hand / foot /
-- blade the trail rides on and in which clip-time windows (Shared/Modules/SwingPlan, the same code the client runs),
-- plus key checks on every attack clip (a key on the strike frame, a wind-up before it, a recovery after it).
-- Usage: lune run tools/swing_audit.luau build/GrandVoyage.rbxlx
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")

local place = roblox.deserializePlace(fs.readFile(process.args[1] or "build/GrandVoyage.rbxlx"))
local RS = place:GetService("ReplicatedStorage")
local cache = {}
local function req(mod)
	local key = mod:GetFullName()
	if cache[key] then
		return cache[key]
	end
	local env = setmetatable({ script = mod, require = req, game = place,
		Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, Color3 = roblox.Color3, CFrame = roblox.CFrame,
		UDim2 = roblox.UDim2, Enum = roblox.Enum, Instance = roblox.Instance }, { __index = getfenv() })
	local fn = luau.load(mod.Source, { debugName = mod:GetFullName(), environment = env })
	local r = fn()
	cache[key] = r
	return r
end
local Shared = RS.Shared
local Clips = req(Shared.Config.AnimClips)
local Plan = req(Shared.Modules.SwingPlan)
local Classes = req(Shared.Config.Classes)
local WeaponSkills = req(Shared.Config.WeaponSkills)
local ItemDB = req(Shared.Modules.ItemDB)

local errors = 0
local function fail(msg)
	errors += 1
	print("FAIL: " .. msg)
end

local function fmt(p)
	if not p then
		return "no trail"
	end
	local parts = {}
	for _, l in ipairs(p.layers) do
		local w = {}
		for _, win in ipairs(l.windows) do
			table.insert(w, string.format("%.2f-%.2f", win[1], win[2]))
		end
		table.insert(parts, l.limb .. (l.blade and "[blade]" or "") .. " " .. table.concat(w, ","))
	end
	return table.concat(parts, " | ") .. (p.wave and "  +WAVE" or "")
end

-- which clip a skill plays for a weapon (the same lookup as CharAnim / CombatService.skillStrike)
local function skillClip(wType, sk)
	local w = Clips.Weapons[wType] or {}
	return sk.anim or (sk.heavy and Clips.HeavyFor(wType)) or w[sk.kind] or Clips.SkillKinds[sk.kind] or "Skill_Cast"
end

local NO_SWING = { Heal = true, PartyHeal = true, Buff = true, PartyBuff = true, Channel = true, ShipBuff = true, ShipRepair = true }
local seen = {}
for wType, w in pairs(Clips.Weapons) do
	print(("== %s"):format(wType))
	for i, name in ipairs(w.combo) do
		seen[name] = true
		local p = Plan.For(name, wType)
		print(("  M1 %d %-18s %s"):format(i, name, fmt(p)))
		if Plan.HAND_WEAPON[wType] and p then
			for _, l in ipairs(p.layers) do
				if not l.blade and (l.limb == "RightHand" or l.limb == "LeftHand") then
					fail(wType .. " " .. name .. " trail on a bare " .. l.limb .. " while a weapon is held")
				end
			end
		end
		if i == #w.combo and wType ~= "Slingshot" and wType ~= "MedKit" and not (p and p.wave) then
			fail(wType .. " finisher " .. name .. " has no ground wave")
		end
	end
	local skills = {}
	for _, cls in pairs(Classes.Classes) do
		for _, t in ipairs(cls.weapons or {}) do
			if t == wType then
				for _, sk in ipairs(cls.skills or {}) do
					table.insert(skills, sk)
				end
			end
		end
	end
	for _, sk in ipairs(WeaponSkills.List) do
		local def = ItemDB.Get(sk.signature)
		if def and def.weaponType == wType then
			table.insert(skills, sk)
		end
	end
	table.insert(skills, { id = "Heavy", heavy = true, kind = "Melee" })
	for _, sk in ipairs(skills) do
		if not NO_SWING[sk.kind] then
			local name = skillClip(wType, sk)
			seen[name] = true
			local p = Plan.For(name, wType)
			print(("  sk %-16s %-18s %s"):format(sk.id, name, fmt(p)))
			if Plan.HAND_WEAPON[wType] and p then
				for _, l in ipairs(p.layers) do
					if not l.blade and (l.limb == "RightHand" or l.limb == "LeftHand") then
						fail(wType .. " skill " .. sk.id .. " (" .. name .. ") trail on a bare " .. l.limb .. " while a weapon is held")
					end
				end
			end
		end
	end
end

-- key checks on every attack clip (rig R15 with a strike)
print("== clip keys")
local names = {}
for name, clip in pairs(Clips) do
	if type(clip) == "table" and clip.rig == "R15" and clip.strike and clip.keys then
		table.insert(names, name)
	end
end
table.sort(names)
for _, name in ipairs(names) do
	local issues = Plan.CheckKeys(name)
	if #issues > 0 then
		fail(name .. ": " .. table.concat(issues, "; "))
	elseif not seen[name] then
		print("  ok (not on a weapon) " .. name .. "  " .. fmt(Plan.For(name, "Fists")))
	end
end
print(errors == 0 and "swing audit: all good" or ("swing audit: " .. errors .. " problem(s)"))
if errors > 0 then
	process.exit(1)
end
