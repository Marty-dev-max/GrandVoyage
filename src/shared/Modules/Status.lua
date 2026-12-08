-- Status (Ships v3 N1, 0.1.263-remake; docs/Plan-Ships-v3.md sec 8): status effects on PLAYERS (monsters keep
-- CombatService.applyDot). Data + formulas only, shared by the server (Services/StatusService: apply / tick / cure)
-- and the client (HUD status icons, VFX on the body). The fruit lane adds kinds here (Blind = Haze smoke).
--   Burn   : damage every second for 4 s; jumping into the sea puts it out
--   Poison : damage every second for 8 s and every heal on you is halved
--   Bleed  : damage every second for 5 s, x2 while you sprint / dash (the body moving fast)
--   Blind  : 30% of your blows miss for 5 s
-- Vitality shortens all of them: secs x (1 - min(VitCap, VIT x VitPer)).
-- Replicated as the PLAYER attribute "Status" = "Burn:<server time it ends>,Poison:<...>" (S.Encode / S.Decode).
local S = {}

S.Tick = 1 -- seconds between damage ticks
S.VitPer = 0.005 -- each VIT point: -0.5% duration
S.VitCap = 0.5 -- at most -50% (VIT 100)
S.MinTick = 1 -- a tick never hurts for less than this

S.Order = { "Burn", "Poison", "Bleed", "Blind" }
S.Kinds = {
	Burn = { name = "Burning", secs = 4, pct = 0.02, icon = "pt_flame", color = Color3.fromRGB(255, 130, 40), fx = "burn", water = true,
		text = "Burns 2% max HP a second. Jump into the sea to put it out." },
	Poison = { name = "Poisoned", secs = 8, pct = 0.012, healK = 0.5, icon = "skull", color = Color3.fromRGB(130, 230, 90), fx = "poison",
		text = "Loses 1.2% max HP a second; every heal on you is halved." },
	Bleed = { name = "Bleeding", secs = 5, pct = 0.015, fastK = 2, fastSpeed = 19, icon = "pt_drop", color = Color3.fromRGB(235, 50, 60), fx = "bleed",
		text = "Loses 1.5% max HP a second, double while you sprint or dash." },
	Blind = { name = "Blinded", secs = 5, miss = 0.3, icon = "pt_cloud", color = Color3.fromRGB(150, 150, 170), fx = "blind",
		text = "30% of your blows miss." },
}

-- which monster blows inflict what: { kind, chance per landed (unblocked) hit }. A monster def may carry its own
-- `status = { kind, chance }`, which wins. Ids are checked against Config/Monsters by tools/test.luau.
S.Monsters = {
	-- claws, fangs, saw teeth
	JungleTiger = { "Bleed", 0.12 },
	GuardWolf = { "Bleed", 0.15 },
	CircusLion = { "Bleed", 0.15 },
	ClawCat = { "Bleed", 0.2 },
	NightCatPirate = { "Bleed", 0.12 },
	SharkfolkBrawler = { "Bleed", 0.15 },
	SawfolkRaider = { "Bleed", 0.2 },
	BeastBramblejaw = { "Bleed", 0.25 },
	SilentClaw = { "Bleed", 0.25 },
	SawtoothOverlord = { "Bleed", 0.3 },
	-- rot, filth, tomb dust
	DockRat = { "Poison", 0.1 },
	TombRobber = { "Poison", 0.1 },
	TombDigger = { "Poison", 0.2 },
	StarvedPirate = { "Poison", 0.15 },
	HypnoThug = { "Poison", 0.12 },
	-- fire: powder, fire hoops, fireworks, the lantern beast
	ClownGrunt = { "Burn", 0.08 },
	ArmoredGunner = { "Burn", 0.12 },
	CaptainConfetti = { "Burn", 0.2 },
	RingMaster = { "Burn", 0.2 },
	BeastLanternmaw = { "Burn", 0.25 },
	-- ink and mist
	OctofolkBrute = { "Blind", 0.2 },
	MistSoldier = { "Blind", 0.12 },
	MistCommodore = { "Blind", 0.25 },
}

-- PvP: a player's hit opts.dot kind ("burn" / "poison" / "bleed") -> status kind; Haze smoke blinds
S.FromDot = { burn = "Burn", poison = "Poison", bleed = "Bleed" }
S.SmokeBlind = 0.35 -- chance a Haze (smoke) fruit hit blinds a player

S.Antidote = { immune = 5 } -- seconds of immunity after a cure (Doctor healMult lengthens it)

function S.Duration(kind, vit)
	local k = S.Kinds[kind]
	if not k then
		return 0
	end
	return k.secs * (1 - math.min(S.VitCap, math.max(0, vit or 0) * S.VitPer))
end

-- damage of one tick for a victim with maxHp; fast = moving fast (Bleed)
function S.TickDamage(kind, maxHp, fast)
	local k = S.Kinds[kind]
	if not k or not k.pct then
		return 0
	end
	local dmg = maxHp * k.pct * ((fast and k.fastK) or 1)
	return math.max(S.MinTick, math.floor(dmg + 0.5))
end

function S.ForMonster(def)
	if not def then
		return nil
	end
	local s = def.status or S.Monsters[def.id]
	if type(s) == "table" and S.Kinds[s[1]] and type(s[2]) == "number" then
		return s[1], s[2]
	end
	return nil
end

-- { [kind] = endsAt (server time) } -> "Burn:123.4,Poison:130.0" in S.Order
function S.Encode(map)
	local out = {}
	for _, kind in ipairs(S.Order) do
		local t = map[kind]
		if t then
			table.insert(out, kind .. ":" .. string.format("%.1f", t))
		end
	end
	return table.concat(out, ",")
end

function S.Decode(str)
	local map = {}
	if type(str) ~= "string" then
		return map
	end
	for kind, t in string.gmatch(str, "(%a+):([%d%.]+)") do
		if S.Kinds[kind] then
			map[kind] = tonumber(t)
		end
	end
	return map
end

return S
