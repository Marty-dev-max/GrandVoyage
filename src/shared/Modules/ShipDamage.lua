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

return D
