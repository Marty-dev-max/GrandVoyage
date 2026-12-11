-- Hitboxes (0.1.365-remake, owner: "the hitbox of attacks and skills is a dome"): the SHAPE every attack hits with.
-- Shared by the server (CombatService / MonsterService decide hits with Modules/Hitbox) and the client (the Dev
-- "Show Hitboxes" draw, Auto Battle ranges). Every box is tested against the target's BODY bounding box (+ a serpent's
-- body points), never its root, so huge bosses whose root sits 20 studs up are still hit.
--
-- Skill archetypes (the owner's spec). Every skill keeps its id and its numbers in Config/Classes, Config/Fruits,
-- Config/WeaponSkills, Config/Finishers (sp = SP cost, cd = cooldown, mult = damage, range, radius ...); H.Archetype
-- below reads them and picks one of:
--   MeleeBox          an instant box in front of the character (kind "Melee"): length = range, `width`, `height`
--   LinearProjectile  flies straight ahead (kind "Ranged" / "Dash"): MaxDistance = range, `width` = hitbox size, speed
--                     = range / travel; `fade` = the last N studs fade out and deal no damage; `pierce` / `firstHit`
--   Channeling        held (a skill with `hold = {...}`): a frontal box every `hold.tick` s while the key is down,
--                     `hold.sp` SP per tick, stops on release / no SP / stun / death / `hold.max` s; the cooldown starts
--                     when it stops. (kind "Channel" = the Ward barriers, same hold rules, their own shapes)
--   AoEZone           a cylinder of `radius` (kind "AoE" around you, "GroundAoE" at the aimed spot), `zoneHeight` tall
local H = {}

-- basic attacks: the box in front of the HumanoidRootPart, per weapon type. size = width, height, length (studs);
-- it starts H.Back studs behind the root centre (a foe hugging you is still in front of your chest) and reaches
-- `length` ahead. Fists / kicks are narrow and short, blades and the hammer sweep wide and long.
H.Back = 1
H.Weapon = {
	Fists = Vector3.new(5, 8, 8),
	Knuckles = Vector3.new(5.5, 8, 8.5),
	Shoes = Vector3.new(6.5, 8, 9),
	Sword = Vector3.new(10, 8, 10.5),
	DualSword = Vector3.new(9, 8, 10),
	TriSword = Vector3.new(11, 8, 11),
	Hammer = Vector3.new(11, 9, 10.5),
	StormBaton = Vector3.new(8, 8, 10.5),
	MedKit = Vector3.new(6, 8, 9), -- the Doctor's thrown powder (close range)
}
H.Default = Vector3.new(6, 8, 9)
-- the server checks with the box grown by this much (it sees you a ping late): + width, + length
H.Slack = Vector3.new(1, 0, 1.5)
-- how many others besides the one you aimed at one swing may hit (the v0.25.77 cleave cap), and the share they take
H.CleaveMax = 4

-- skills
H.MeleeWidth = 8 -- a Melee skill box without its own `width`
H.SkillHeight = 9
H.ProjectileWidth = 6 -- a Ranged skill without `width` (or `line` x 2)
H.ZoneHeight = 14 -- AoEZone cylinders: this tall, centred on the caster / the spot (a `zoneHeight` overrides)
-- Channeling defaults (a skill's `hold` table overrides any of them; its `pumped.hold` = the Gear 2 version)
H.Hold = { tick = 0.15, sp = 1, max = 4, tap = 1.2, fxEvery = 0.45 }

-- which archetype a skill is (see the top of this file)
function H.Archetype(skill)
	if not skill then
		return nil
	end
	if skill.hold then
		return "Channeling"
	end
	local k = skill.kind
	if k == "Melee" then
		return "MeleeBox"
	elseif k == "Ranged" or k == "Dash" then
		return "LinearProjectile"
	elseif k == "AoE" or k == "GroundAoE" then
		return "AoEZone"
	elseif k == "Channel" then
		return "Channeling"
	end
	return nil
end

-- the box size of a MeleeBox / Channeling skill: width, height, length (length = the skill's reach to a body + 1.5)
function H.SkillBox(skill)
	return Vector3.new(skill.width or H.MeleeWidth, skill.height or H.SkillHeight, (skill.range or 9) + 1.5)
end

-- a LinearProjectile's hitbox width (studs across)
function H.ProjectileWidthOf(skill)
	return skill.width or (skill.line and skill.line * 2) or H.ProjectileWidth
end

-- the hold numbers of a Channeling skill (defaults filled in)
function H.HoldOf(skill)
	local h = type(skill.hold) == "table" and skill.hold or {}
	return {
		tick = h.tick or H.Hold.tick,
		sp = h.sp or H.Hold.sp,
		max = h.max or H.Hold.max,
		tap = h.tap or H.Hold.tap,
		fxEvery = h.fxEvery or H.Hold.fxEvery,
	}
end

return H
