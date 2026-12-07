-- FiringRange (0.1.178-remake, owner: "make the target shooting mini-game"): the Firing Drill on Navy Branch 167's
-- firing range (Bastion Rock, built by World/OriginIslands firingRange at raw local (92, -108), lanes toward -Z).
-- Services/RangeService runs it, Controllers/FiringRange draws it. Pure helpers here (tools/test.luau checks them).
--   E "Firing Drill" at the shooting bench -> you stand at the bench with a range musket, the camera looks down range,
--   targets pop up out of the sand for Seconds: shoot pirates and bullseyes, never the Navy cut-outs.
--   Points: bullseye by ring, pirate body / head, a pirate RUNNER that slides across the lanes (worth more).
--   Streak: every hit in a row adds +StreakStep to the multiplier (up to StreakMax hits); a miss or a Navy cut-out
--   resets it. One drill at a time on the range (others watch); the server keeps the scores.
local F = {}

F.Island = "BastionRock"
-- raw island-local coordinates (the island builder's units, before WorldScale), like Config/CoastBatteries
F.Line = { x = 92, z = -108 } -- centre of the firing line (the shed)
F.Stand = { x = 92, z = -107.2 } -- where the shooter stands, behind the bench, facing -Z (down range)
F.Board = { x = 72, z = -98.5 } -- the TOP SHOTS board (faces +Z, toward the path from the barracks)
F.Lanes = { 74, 86, 98, 110 } -- lane centre x
F.NearZ, F.FarZ = -126, -166 -- targets pop up between these z (the fixed targets stand at -172)
F.Reach = 14 -- studs: how near the bench the E prompt works
F.LeaveDist = 9 -- studs: walking this far from the stand point ends your drill

F.Seconds = 40
F.Countdown = 3 -- "3, 2, 1" before the first target
F.ShotGap = 0.42 -- s between shots (the server refuses faster ones)
F.StreakStep = 0.1
F.StreakMax = 10 -- x2 at 10 hits in a row

-- difficulty eases from Start to End over the drill: seconds between pop-ups, seconds a target stays up, targets up at once
F.Pace = {
	Start = { gap = 1.5, life = 2.8, max = 2 },
	End = { gap = 0.65, life = 1.6, max = 4 },
}

-- target kinds: weight = how often, parts = points per hit part (the client sends the part name it hit)
F.Kinds = {
	Bull = { weight = 44, parts = { Ring1 = 10, Ring2 = 15, Ring3 = 25, Ring4 = 35, Ring5 = 50 } },
	Pirate = { weight = 30, parts = { Body = 30, Head = 60 } },
	Navy = { weight = 16, friendly = true, penalty = 40, parts = { Body = 0, Head = 0 } },
	Runner = { weight = 10, runner = true, parts = { Body = 50, Head = 90 }, slide = 2.4 }, -- slides across 2 lanes
}
F.KindOrder = { "Bull", "Pirate", "Navy", "Runner" }

-- rank by final score (letter, color)
F.Ranks = {
	{ min = 1300, rank = "SS", color = Color3.fromRGB(255, 120, 220) },
	{ min = 1000, rank = "S", color = Color3.fromRGB(255, 210, 60) },
	{ min = 700, rank = "A", color = Color3.fromRGB(120, 230, 140) },
	{ min = 400, rank = "B", color = Color3.fromRGB(110, 180, 255) },
	{ min = 150, rank = "C", color = Color3.fromRGB(200, 200, 220) },
	{ min = 0, rank = "D", color = Color3.fromRGB(150, 150, 170) },
}

-- rewards: Doubloons (beli) + Gunner Mastery XP. The first FullRuns drills of a UTC day pay in full, later ones pay
-- LateMult. A new personal best adds BestBonus Doubloons (once per drill). Gems never (bounded sources only).
F.Reward = {
	BeliPer = 10, -- 1 Doubloon per 10 points
	BeliCap = 150,
	XpBase = 8,
	XpPer = 40, -- +1 Gunner XP per 40 points
	XpCap = 45,
	FullRuns = 5,
	LateMult = 0.2,
	BestBonus = 50,
	MinScore = 50, -- below this a drill pays nothing (walked off / never shot)
}

F.BoardSize = 5 -- TOP SHOTS lines (this server)

-- points for a hit: kind id, part name, streak before the shot -> points (negative for a Navy cut-out), new streak
function F.Points(kind, partName, streak)
	local k = F.Kinds[kind]
	if not k then
		return 0, 0
	end
	if k.friendly then
		return -k.penalty, 0
	end
	local base = k.parts[partName]
	if not base then
		return 0, streak or 0
	end
	local s = math.min(streak or 0, F.StreakMax)
	return math.floor(base * (1 + s * F.StreakStep) + 0.5), (streak or 0) + 1
end

function F.Mult(streak)
	return 1 + math.min(streak or 0, F.StreakMax) * F.StreakStep
end

function F.RankOf(score)
	for _, r in ipairs(F.Ranks) do
		if score >= r.min then
			return r.rank, r.color
		end
	end
	return "D", F.Ranks[#F.Ranks].color
end

-- pace at progress t (0..1 through the drill)
function F.PaceAt(t)
	t = math.clamp(t, 0, 1)
	local a, b = F.Pace.Start, F.Pace.End
	return {
		gap = a.gap + (b.gap - a.gap) * t,
		life = a.life + (b.life - a.life) * t,
		max = math.floor(a.max + (b.max - a.max) * t + 0.5),
	}
end

-- pick a kind from a 0..1 roll
function F.PickKind(roll)
	local total = 0
	for _, id in ipairs(F.KindOrder) do
		total += F.Kinds[id].weight
	end
	local acc = roll * total
	for _, id in ipairs(F.KindOrder) do
		acc -= F.Kinds[id].weight
		if acc < 0 then
			return id
		end
	end
	return F.KindOrder[#F.KindOrder]
end

-- rewards for a finished drill: score, runs already paid today (before this one), new personal best?
-- -> { beli, xp, late = bool }
function F.RewardFor(score, runsToday, newBest)
	local r = F.Reward
	if score < r.MinScore then
		return { beli = 0, xp = 0, late = false }
	end
	local beli = math.min(r.BeliCap, math.floor(score / r.BeliPer))
	local xp = math.min(r.XpCap, r.XpBase + math.floor(score / r.XpPer))
	local late = (runsToday or 0) >= r.FullRuns
	if late then
		beli = math.floor(beli * r.LateMult)
		xp = math.floor(xp * r.LateMult)
	end
	if newBest then
		beli += r.BestBonus
	end
	return { beli = beli, xp = xp, late = late }
end

return F
