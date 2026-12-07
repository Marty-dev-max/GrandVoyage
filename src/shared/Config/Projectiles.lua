-- Projectiles (0.1.133, owner: shots flew through walls, only at a locked target, too short, all on a straight line):
-- every basic-attack shot (players' muskets / slingshots / powder pouches, monsters' ranged attacks) is a real
-- ballistic shot: it flies where you aim (mouse / crosshair), drops under its own gravity, and stops on the first wall
-- (World / Handmade / ships), all traced on the server (Services/Shots + Shared/Modules/Ballistics); the client draws
-- the same path (VFX weaponFX / MobShot).
--   speed    studs/s at launch (a lob's top speed: its speed is solved for the fixed angle)
--   gravity  studs/s^2 pulling it down (0 = laser straight)
--   range    studs: flat shots vanish after flying this far, a lob cannot be thrown farther; also the weapon's reach
--            for Auto Battle / locked targets (WeaponInfo.Range reads it)
--   lob      true = thrown at `angle` degrees and the speed is solved to land on the aim point (high arc)
--   hitRadius studs of slack around a body (a shot grazing a monster's box still counts)
local P = {}

P.Types = {
	-- guns (Musket items of the Slingshot line, later pistols): fast and nearly flat
	Musket = { speed = 230, gravity = 14, range = 90, hitRadius = 0.9 },
	-- slingshots: slower, a clear drop over distance (the solver aims a little high for you)
	Sling = { speed = 125, gravity = 62, range = 66, hitRadius = 1.1 },
	-- the Doctor's powder pouch: lobbed in a high arc, bursts where it lands
	Powder = { speed = 62, gravity = 110, range = 34, lob = true, angle = 48, hitRadius = 1.6 },
	-- monsters' shots (spit, arrows, thrown rocks): medium speed, a little drop
	Mob = { speed = 120, gravity = 30, range = 120, hitRadius = 1.8 },
}

-- weapon type -> profile; a Slingshot-line item whose name says musket / pistol / gun / rifle fires like a gun
P.ByWeapon = { Slingshot = "Sling", MedKit = "Powder" }
local GUN_WORDS = { "musket", "pistol", "gun", "rifle", "blunderbuss" }

-- the profile name a weapon fires (nil = melee); itemName = the equipped weapon's display name (or nil)
function P.Kind(wType, itemName)
	local kind = P.ByWeapon[wType or ""]
	if kind == "Sling" and type(itemName) == "string" then
		local low = string.lower(itemName)
		for _, w in ipairs(GUN_WORDS) do
			if string.find(low, w, 1, true) then
				return "Musket"
			end
		end
	end
	return kind
end

function P.For(wType, itemName)
	local kind = P.Kind(wType, itemName)
	return kind and P.Types[kind], kind
end

-- 0.1.209-remake (owner): a slingshot is CHARGED: hold the attack button to stretch the band, release to shoot.
-- c = 0..1 (Time s for a full stretch; the server clamps the client's value to the hold time it saw itself, + Slack).
-- A full stretch flies SpeedBonus faster, drops Straighter less, reaches RangeBonus farther and hits DamageBonus
-- harder; a quick tap scatters inside a cone of Spread degrees (Spread x (1 - c)).
-- 0.1.211: Zoom = FOV degrees the camera narrows at a full stretch, Shake = studs of camera tremble (client feel only)
-- 0.1.216 (touch screens): TouchHold = s a finger stays on the world before the band starts to stretch (a quicker
-- tap is the plain shot), TouchMove = px it may slide first (more = a camera drag, no charge), AutoAim = studs the
-- attack button looks for a monster to shoot at when nothing is targeted
P.SlingCharge = { Time = 1.1, SpeedBonus = 0.9, Straighter = 0.7, RangeBonus = 0.6, DamageBonus = 1.0, Spread = 7, Slack = 0.15, Zoom = 8, Shake = 0.05,
	TouchHold = 0.2, TouchMove = 16, AutoAim = 90 }

-- a copy of the profile flown at charge c
function P.Charged(cfg, c)
	local k = P.SlingCharge
	local out = table.clone(cfg)
	out.speed = cfg.speed * (1 + k.SpeedBonus * c)
	out.gravity = cfg.gravity * (1 - k.Straighter * c)
	out.range = cfg.range * (1 + k.RangeBonus * c)
	return out
end

-- how far a held aim point may be from the shooter (anything farther is pulled in along the same line)
P.MaxAim = 600
-- the shot leaves this far above the shooter's root (shoulder height)
P.MuzzleUp = 1.5

return P
