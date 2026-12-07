-- Skill Tree nodes (0.1.84-remake, docs/Plan-SkillTree.md). Learning a skill = its big node (1 skill point, the old
-- "Lv 1..10" levels are gone: PlayerService refunds them). Around it 4-6 small upgrade nodes, bought with skill
-- points, generated from the skill's own fields so every weapon's skills get a tree without hand-written data:
--   P1 / P2 Power (damage, heal power or buff strength), H1 / H2 Haste (cooldown), X Reach / Linger / Thrift (the
--   third branch by what the skill has), T Thrift (SP cost) for skills with no Power, M Mod (2 points, needs P2 or
--   H2: a small change in how it plays, read by CombatService as normal skill fields stun / slow / power / duration).
-- Owner (4 Dec 2026): 4-6 nodes per skill is enough for the first sea; seas 2-3 add more nodes (extend NodesFor).
-- Saved as p.skillNodes = { [skillId] = { P1 = true, ... } }. Toki / Mastery skills have no nodes.
-- 0.1.222 (Fruits v3 F2b): fruit skills DO get nodes, saved in the fruit's own state p.fruit.nodes[skillId] and
-- bought with Fruit Points (Fruits.FruitPoints), not skill points: use ST.Owned / ST.Points, never p.skillNodes.
local ST = {}

local function hasPower(sk)
	return sk.mult ~= nil or sk.power ~= nil or sk.buff ~= nil
end

local MODS = {
	Melee = { name = "Crushing Blow", text = "Stuns normal monsters for 0.5 s", eff = { stun = 0.5 } },
	Dash = { name = "Momentum", text = "Stuns normal monsters for 0.4 s", eff = { stun = 0.4 } },
	Ranged = { name = "Crippling Shot", text = "Slows targets to 60% speed for 2 s", eff = { slow = 0.6 } },
	AoE = { name = "Aftershock", text = "Slows targets to 60% speed for 2 s", eff = { slow = 0.6 } },
	GroundAoE = { name = "Aftershock", text = "Slows targets to 60% speed for 2 s", eff = { slow = 0.6 } },
	Heal = { name = "Overflow", text = "Heals 20% more", eff = { power = 0.2 } },
	PartyHeal = { name = "Overflow", text = "Heals 20% more", eff = { power = 0.2 } },
	Buff = { name = "Second Wind", text = "Lasts 30% longer", eff = { dur = 0.3 } },
	PartyBuff = { name = "Second Wind", text = "Lasts 30% longer", eff = { dur = 0.3 } },
}

local cache = {}
-- the upgrade nodes of a skill: { id, name, text, needs = { ids }, any = true (one of needs), cost, eff }
function ST.NodesFor(sk)
	if not sk or sk.toki or (sk.mastery and not sk.fruit) then
		return {}
	end
	if cache[sk.id] then
		return cache[sk.id]
	end
	local out = {}
	local function add(n)
		n.cost = n.cost or 1
		n.needs = n.needs or {}
		table.insert(out, n)
	end
	local what = sk.mult and "damage" or (sk.power and "healing") or "buff strength"
	if hasPower(sk) then
		add({ id = "P1", name = "Power I", text = "+8% " .. what, eff = { dmg = 0.08 } })
		add({ id = "P2", name = "Power II", text = "+12% " .. what, needs = { "P1" }, eff = { dmg = 0.12 } })
	end
	add({ id = "H1", name = "Haste I", text = "Cooldown -8%", eff = { cd = 0.08 } })
	add({ id = "H2", name = "Haste II", text = "Cooldown -12%", needs = { "H1" }, eff = { cd = 0.12 } })
	if (sk.range or 0) > 0 or sk.radius then
		add({ id = "X", name = "Reach", text = "Range and area +15%", eff = { reach = 0.15 } })
	elseif sk.duration then
		add({ id = "X", name = "Linger", text = "Lasts 20% longer", eff = { dur = 0.2 } })
	else
		add({ id = "X", name = "Thrift", text = "SP cost -15%", eff = { sp = 0.15 } })
	end
	local mod = MODS[sk.kind]
	if mod and hasPower(sk) then
		add({ id = "M", name = mod.name, text = mod.text, needs = { "P2", "H2" }, any = true, cost = 2, eff = mod.eff })
	elseif not hasPower(sk) then
		add({ id = "T", name = "Thrift", text = "SP cost -15%", needs = { "H1" }, eff = { sp = 0.15 } })
	end
	-- two Thrifts (X and T) on a utility skill: the second one is "Thrift II"
	if out[#out].id == "T" and out[#out - 1].name == "Thrift" then
		out[#out].name = "Thrift II"
	end
	-- 0.1.234 Fruits v3 F5a: Sea's Favor (never ate a fruit) opens 2 more nodes on weapon / class skills, paid with
	-- Favor Points (Fruits.FavorPoints: 1 every 10 levels). Eat a fruit = they sleep for good (ST.Effects / ST.NodesOf).
	if not sk.fruit then
		local power = hasPower(sk)
		add({ id = "FV1", name = "Sea's Favor I", favor = true, needs = power and { "P2", "H2" } or { "H2" }, any = power or nil,
			text = power and ("+10% " .. what .. " (Sea's Favor)") or "Cooldown -10% (Sea's Favor)", eff = power and { dmg = 0.1 } or { cd = 0.1 } })
		add({ id = "FV2", name = "Sea's Favor II", favor = true, needs = { "FV1" }, text = "Cooldown -10%, SP cost -10% (Sea's Favor)", eff = { cd = 0.1, sp = 0.1 } })
	end
	cache[sk.id] = out
	return out
end

function ST.Node(sk, id)
	for _, n in ipairs(ST.NodesFor(sk)) do
		if n.id == id then
			return n
		end
	end
	return nil
end

-- can node `id` be bought now? (owned = p.skillNodes[sk.id] or {})
function ST.CanBuy(sk, id, owned)
	local n = ST.Node(sk, id)
	if not n or owned[id] then
		return false
	end
	if #n.needs == 0 then
		return true
	end
	for _, need in ipairs(n.needs) do
		local ok = owned[need] == true
		if ok and n.any then
			return true
		elseif not ok and not n.any then
			return false
		end
	end
	return not n.any
end

-- the nodes a profile owns for a skill (fruit skills: in the eaten fruit's state), or nil
function ST.Owned(p, sk)
	if not p or not sk then
		return nil
	end
	if sk.fruit then
		local f = p.fruit
		return f and f.id == sk.fruit and type(f.nodes) == "table" and f.nodes[sk.id] or nil
	end
	return p.skillNodes and p.skillNodes[sk.id]
end

-- the points that pay for this node (or this skill's nodes): Fruit Points for fruit skills, Favor Points for the Sea's
-- Favor nodes (0.1.234), skill points for the rest
function ST.Points(p, sk, node)
	if not p then
		return 0
	end
	if sk and sk.fruit then
		return require(script.Parent.Fruits).FruitPoints(p.fruit and p.fruit.id == sk.fruit and p.fruit or nil)
	end
	if node and node.favor then
		return require(script.Parent.Fruits).FavorPoints(p)
	end
	return p.skillPoints or 0
end

-- the nodes a player can see for a skill: the Sea's Favor nodes only while they still have the Favor
function ST.NodesOf(p, sk)
	local all = ST.NodesFor(sk)
	if require(script.Parent.Fruits).HasFavor(p) then
		return all
	end
	local out = {}
	for _, n in ipairs(all) do
		if not n.favor then
			table.insert(out, n)
		end
	end
	return out
end

-- summed effects of the nodes a profile bought for a skill (Sea's Favor nodes sleep once a fruit was eaten)
function ST.Effects(p, sk)
	local e = {}
	local owned = ST.Owned(p, sk)
	if not owned then
		return e
	end
	local favor = require(script.Parent.Fruits).HasFavor(p)
	for _, n in ipairs(ST.NodesFor(sk)) do
		if owned[n.id] and (favor or not n.favor) then
			for k, v in pairs(n.eff) do
				e[k] = (e[k] or 0) + v
			end
		end
	end
	return e
end

-- the skill as it casts with those nodes (a proxy like the pumped Bounce skills: changed fields win, the rest reads
-- through to the real skill)
function ST.Apply(sk, e)
	if not next(e) then
		return sk
	end
	local o = {}
	if sk.mult then
		o.mult = sk.mult * (1 + (e.dmg or 0))
	end
	if sk.power then
		o.power = sk.power * (1 + (e.dmg or 0) + (e.power or 0))
	end
	if sk.buff and e.dmg then
		o.buff = {}
		for k, v in pairs(sk.buff) do
			o.buff[k] = type(v) == "number" and v * (1 + e.dmg) or v
		end
	end
	o.cd = sk.cd * (1 - math.min(0.5, e.cd or 0))
	o.sp = math.floor(sk.sp * (1 - math.min(0.5, e.sp or 0)) + 0.5)
	if e.reach then
		o.range = sk.range and sk.range * (1 + e.reach) or nil
		o.radius = sk.radius and sk.radius * (1 + e.reach) or nil
	end
	if e.dur and sk.duration then
		o.duration = sk.duration * (1 + e.dur)
	end
	if e.stun then
		o.stun = math.max(sk.stun or 0, e.stun)
	end
	if e.slow then
		o.slow = math.min(sk.slow or 1, e.slow)
	end
	return setmetatable(o, { __index = sk })
end

-- self-test on a fake melee skill and a fake utility skill
do
	local melee = { id = "_t1", kind = "Melee", mult = 2, cd = 10, sp = 20, range = 9 }
	local nodes = ST.NodesFor(melee)
	assert(#nodes == 8 and ST.Node(melee, "M").cost == 2 and ST.Node(melee, "FV2").favor, "skill tree: melee has 6 nodes + 2 Sea's Favor")
	assert(ST.CanBuy(melee, "P1", {}) and not ST.CanBuy(melee, "P2", {}) and not ST.CanBuy(melee, "M", { P1 = true }), "skill tree needs")
	assert(ST.CanBuy(melee, "M", { H1 = true, H2 = true }), "skill tree: M needs P2 or H2")
	local s = ST.Apply(melee, ST.Effects({ skillNodes = { _t1 = { P1 = true, P2 = true, M = true } } }, melee))
	assert(math.abs(s.mult - 2.4) < 1e-9 and s.stun == 0.5 and s.cd == 10 and s.id == "_t1", "skill tree apply")
	local util = { id = "_t2", kind = "HeldMap", cd = 5, sp = 10 }
	assert(#ST.NodesFor(util) == 6 and ST.Node(util, "T").name == "Thrift II", "skill tree: utility has 4 nodes + 2 Sea's Favor")
	cache._t1, cache._t2 = nil, nil
end

return ST
