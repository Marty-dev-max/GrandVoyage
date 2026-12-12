-- ShipDamage (Ships v3 N2, 0.1.264-remake; docs/Plan-Ships-v3.md sec 1): a ship has parts with their own HP on top of
-- the hull (ship.hp / maxHp stays the hull: 0 = it sinks, as before).
--   Rig  : every Sail-category part except oar benches (masts, sails, jib, bowsprit). Sail drive x (0.3 + 0.7 x Rig%):
--          a ship with its rig shot away crawls at 30%. Never sinks the ship. Oars are not hit.
--   Helm : Helm + Rudder. At 0 = the rudder answers 35%.
--   Gun  : each cannon on its own. At 0 = it cannot fire until fixed.
--   Hull : under 50% = 20% slower (leaks come in N3).
-- Every hit holes the hull (x Shots[kind].Hull) and the parts within NearDist (flat studs) of where it landed take
-- damage x Shots[kind].<part>; a Chain Shot flies high and always finds the rig. Data + formulas only: ShipService
-- keeps the state, clients read the model attributes Rig / Helm (0..1, -1 = none) and GunsDown.
local D = {}

D.Sections = { "Rig", "Helm", "Gun" }
-- part HP = the sum of its ship parts' HP x this (the parts' HP also count in the hull, as before)
D.HpK = { Rig = 3, Helm = 3, Gun = 2 }
D.NearDist = 9 -- flat studs from the impact (ships are WorldScale big) to a part's middle
D.BombNear = 2 -- a Bomb Shot reaches parts NearDist x this away (wide burst: several guns at once)

-- how much of a hit each section takes, by shot / blow kind (Round = a plain ball)
D.Shots = {
	Round = { Hull = 1, Rig = 0.5, Helm = 0.5, Gun = 0.5 },
	Chain = { Hull = 0.3, Rig = 3, Helm = 0.3, Gun = 0.2, high = true },
	Bomb = { Hull = 1, Rig = 0.3, Helm = 1, Gun = 1.5 },
	Slash = { Hull = 0.5, Rig = 2, high = true }, -- ranged slashes / Slash fruit moves on a ship: cut the rigging
	Melee = { Hull = 1 }, -- plain blows on the hull
}
D.FireRigPerSec = 0.02 -- a burning ship (Fire Pot): the sails catch, rig -2% of its max a second

-- what a damaged part does
D.SailMin = 0.3 -- sail drive at Rig 0%
D.HelmBroken = 0.35 -- turn rate with the helm shot away
D.HullSlowBelow, D.HullSlow = 0.5, 0.8

function D.ShotKind(shot)
	if type(shot) == "table" then
		if shot.fx == "chain" then
			return "Chain"
		elseif shot.fx == "bomb" then
			return "Bomb"
		end
	end
	return "Round"
end

function D.Mult(kind, section)
	local s = D.Shots[kind] or D.Shots.Round
	return s[section] or 0
end

-- sail drive factor for a rig at frac (0..1); nil frac = no rig on this ship = no change
function D.SailK(frac)
	if frac == nil then
		return 1
	end
	return D.SailMin + (1 - D.SailMin) * math.clamp(frac, 0, 1)
end

function D.TurnK(frac)
	if frac ~= nil and frac <= 0 then
		return D.HelmBroken
	end
	return 1
end

function D.HullK(frac)
	return (frac or 1) < D.HullSlowBelow and D.HullSlow or 1
end

-- which section a ship part def belongs to (nil = only the hull)
function D.SectionOf(def)
	if not def then
		return nil
	end
	if def.cannon and not def.cannon.special then
		return "Gun"
	elseif def.category == "Sail" and not def.oar then
		return "Rig"
	elseif def.rudder or def.id == "Helm" then
		return "Helm"
	end
	return nil
end

-- max HP of each section for a list of { def, k } (k = the part's size scale, as ShipHull.Compute counts it)
function D.Maxima(list)
	local out = { Rig = 0, Helm = 0 }
	for _, e in ipairs(list) do
		local sec = D.SectionOf(e.def)
		if sec == "Rig" or sec == "Helm" then
			out[sec] += math.floor(e.def.hp * math.max(1, e.k or 1) * D.HpK[sec])
		end
	end
	return out
end

function D.GunMax(def, k)
	return math.floor(def.hp * math.max(1, k or 1) * D.HpK.Gun)
end

-- ===== Ships v3 N3 (docs/Plan-Ships-v3.md sec 2): leaks + repair points =====
-- A leak is a hole on the hull side just above the waterline (water spray, "LEAK" tag). It opens on a hit while the
-- hull is under ChanceBelow (Chance per hit) or on any hit worth HeavyHit of the hull, up to Max[size class]. Each
-- open leak lets in FlowPct of the hull a second as water (the water turns into hull damage as before, bilge pumps
-- help) and lists the ship toward its side. Plug it at the hole (repair point "Leak"), with a Repair Kit (1 leak),
-- Emergency Repair (all), a Carpenter aboard (one every CarpenterEvery s), NPC crews (one every NpcPlugEvery s).
D.Leak = {
	Max = { Dinghy = 2, Sloop = 4, Galleon = 6 },
	MaxDefault = 4,
	ChanceBelow = 0.5,
	Chance = 0.35,
	HeavyHit = 0.08,
	FlowPct = 0.004,
	ListPer = 0.012, -- radians of list per open leak on that side (capped at ListMax)
	ListMax = 0.08,
	CarpenterEvery = 8,
	NpcPlugEvery = 20,
	AboveWater = 1.3, -- studs over the sea where the hole sits
}

-- Repair points (ProximityPrompt -> Shipwright Timing Bar: green = done at once x1.5, yellow x1.2 after `secs`, no
-- press x1 after `secs`; Shipwright Lv 10 Sturdy Patch = secs x SturdyK). `needs` = items used up (Patch Planks keep
-- a plankSave chance), `hammer` = needs a Carpenter's Hammer in the bag (never used up). Ingot = guns of HeavyGuns.
D.Hammer = "CarpenterHammer"
D.Plank = "PatchPlanks"
D.SturdyK = 0.7
D.HeavyGuns = { LongGun = true, Carronade = true, HeavyCannon = true, Mortar = true }
D.Repair = {
	Leak = { label = "Patch Leak", needs = { PatchPlanks = 1 }, hammer = true, secs = 2.5, hull = 0.03, xp = 12 },
	Hull = { label = "Repair Hull", needs = { PatchPlanks = 1 }, hammer = true, secs = 3, hull = 0.05, pieces = 2, xp = 10 },
	Mast = { label = "Rig New Sails", needs = { SailCloth = 1 }, secs = 3, rig = 0.35, xp = 15 },
	Helm = { label = "Fix the Helm", needs = { PatchPlanks = 2 }, hammer = true, secs = 4, helm = 1, xp = 20 },
	Gun = { label = "Fix the Gun", needs = { Wood = 1 }, hammer = true, secs = 3, gun = 1, xp = 15 },
}
-- 0.1.470 (owner: logs from felled trees repair ships): a repair that wants Patch Planks takes Logs (item Wood) when
-- you have too few planks: WoodPerPlank Logs per plank. Gun fixes take 1 Log.
D.Wood = "Wood"
D.WoodPerPlank = 2
D.RepairOrder = { "Leak", "Hull", "Mast", "Helm", "Gun" }
D.RepairReach = 14 -- studs from the point
D.EmergencyRig = 0.3 -- Emergency Repair (Shipwright Lv 30) also mends this share of the rig

function D.LeakMax(sizeClass)
	return D.Leak.Max[sizeClass or ""] or D.Leak.MaxDefault
end

-- does a hit of `dmg` on a ship at hull fraction `frac` (after the hit) open a leak? (r = a 0..1 roll)
function D.OpensLeak(frac, dmg, maxHp, r)
	if maxHp > 0 and dmg >= maxHp * D.Leak.HeavyHit then
		return true
	end
	return frac < D.Leak.ChanceBelow and r < D.Leak.Chance
end

-- what a repair point costs: { [itemId] = qty } (+ the hammer, + an Iron Ingot for a heavy gun). `count(id)` (optional)
-- = how many of an item the player holds: Patch Planks they lack turn into Logs (WoodPerPlank each)
function D.RepairCost(kind, gunId, count)
	local R = D.Repair[kind]
	local out = table.clone(R and R.needs or {})
	if kind == "Gun" and gunId and D.HeavyGuns[gunId] then
		out.IronIngot = 1
	end
	local planks = out[D.Plank]
	if planks and count and count(D.Plank) < planks then
		out[D.Plank] = nil
		out[D.Wood] = (out[D.Wood] or 0) + planks * D.WoodPerPlank
	end
	return out
end

return D
