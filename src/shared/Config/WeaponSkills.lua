-- Signature skills of the boss weapons (0.1.102, owner OK 6 Dec 2026; docs/Plan-Combat-v4.md "Proposal: signature
-- skills"). They join the Arts set (SkillSets set 1) AFTER the weapon's normal moves (every Arts has 4, the set holds 6,
-- so 2 fit): skill 1 is yours while that weapon is in hand, skill 2 opens after W.Unlock kills with it
-- (p.weaponKills[itemId], counted in MonsterService rewards). Always cast at level 1 (CombatService CastSkill).
-- The passives are plain item bonuses (Config/Items `bonus`): Breakwater postureDmg, Jester crit, Silent Claws
-- dodgeAdd, Armada Maul postureDmg (it had it), Shark Saw bleedOnHit.
local W = { Unlock = 100, ByWeapon = {}, List = {} }

local function add(weapon, skills)
	for i, sk in ipairs(skills) do
		sk.id = "W_" .. sk.id
		sk.class = "Signature"
		sk.signature = weapon
		sk.unlock = i == 2 and W.Unlock or 0
		sk.maxLevel = 1
		table.insert(W.List, sk)
	end
	W.ByWeapon[weapon] = skills
end

add("Blade_BreakwaterAxe", {
	{ id = "IronVerdict", name = "Iron Verdict", kind = "Melee", sp = 16, cd = 6, range = 10, mult = 3.0, stun = 1.2, fx = "Smash", desc = "Raise the axe overhead and bring it down like a sentence: one huge chop that stuns." },
	{ id = "BreakwaterWhirl", name = "Breakwater Whirl", kind = "AoE", sp = 22, cd = 9, range = 0, radius = 14, mult = 0.8, hits = 3, hitEvery = 0.18, fx = "Tornado", desc = "Swing the axe round three times like a wave breaking on the wall." },
})
add("Blade_JesterKnife", {
	{ id = "KnifeFan", name = "Knife Fan", kind = "Ranged", sp = 12, cd = 5, range = 32, mult = 1.6, line = 7, pierce = true, fx = "WaveSlash", desc = "Flick a fan of carving knives out of your sleeves: they fly through everyone in a line." },
	{ id = "CurtainCall", name = "Curtain Call", kind = "Melee", sp = 18, cd = 8, range = 9, mult = 0.9, hits = 4, hitEvery = 0.1, fx = "CrossSlash", desc = "Take a bow, then carve four quick cuts. The show is over." },
})
add("Blade_Hushclaw", {
	{ id = "SilentSteps", name = "Silent Steps", kind = "Dash", sp = 12, cd = 5, range = 20, mult = 1.7, fx = "Burst", desc = "Slip through the enemy line without a sound, clawing as you pass." },
	{ id = "GlassesPush", name = "Glasses Push", kind = "Buff", sp = 15, cd = 16, duration = 4, buff = { flee = 40, crit = 20 }, fx = "AuraBlue", desc = "Push your glasses up and read them: for 4 s you dodge far more and land more crits." },
})
add("Hammer_ArmadaMaul", {
	{ id = "BulwarkSlam", name = "Bulwark Slam", kind = "AoE", sp = 18, cd = 7, range = 0, radius = 12, mult = 2.0, stun = 0.8, fx = "Explosion", desc = "Slam the maul down like a dropped gangplank: shockwave round you that dazes." },
	{ id = "IronWall", name = "Iron Wall", kind = "Buff", sp = 20, cd = 18, duration = 3, buff = { def = 0.6 }, fx = "AuraYellow", desc = "Plant the maul and brace like an armada wall: DEF +60% for 3 s." },
})
add("Blade_Reefgnasher", {
	{ id = "SharkDash", name = "Shark Dash", kind = "Dash", sp = 14, cd = 6, range = 22, mult = 2.0, fx = "Burst", desc = "Dart forward like a shark at a wounded fish, tearing through whatever is in the way." },
	{ id = "GnashingSpin", name = "Gnashing Spin", kind = "AoE", sp = 22, cd = 9, range = 0, radius = 12, mult = 0.7, hits = 4, hitEvery = 0.15, fx = "Tornado", desc = "Spin the saw blade round you: four tearing hits." },
})

-- the signature skills of the weapon in hand with ready = unlocked (SkillSets Arts set)
function W.For(weaponId, p)
	local out = {}
	for _, sk in ipairs(W.ByWeapon[weaponId or ""] or {}) do
		table.insert(out, { skill = sk, ready = ((p.weaponKills and p.weaponKills[weaponId]) or 0) >= sk.unlock })
	end
	return out
end

return W
