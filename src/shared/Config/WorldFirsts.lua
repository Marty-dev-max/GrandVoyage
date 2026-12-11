-- World Firsts (owner pick A, 6 Dec 2026; docs/Plan-Legends.md 9c): the first player in the WHOLE game (every server)
-- to do one of these gets a one-of-a-kind title "World First: <label>" (Mythic), the next ones up to Keep get
-- "Pioneer: <label>" (Epic). No power, only show: titles, the gold star on the nameplate, the Hall of Firsts board in
-- the Daybreak plaza. Server: Services/WorldFirstService (DataStore + MessagingService). Titles come from Config/Titles.
local Legends = require(script.Parent.Legends)
local Monsters = require(script.Parent.Monsters)
local GameConfig = require(script.Parent.GameConfig)

local W = { List = {}, ById = {}, Keep = 10 }

local function add(key, label, kind)
	local e = { key = key, label = label, kind = kind }
	table.insert(W.List, e)
	W.ById[key] = e
end

for _, id in ipairs(Legends.Order) do
	add("Legend_" .. id, Legends.Scenarios[id].name, "Legend")
end
local bosses = {}
for id, def in pairs(Monsters) do
	if type(def) == "table" and def.isBoss and not def.secret then -- 0.1.417: secret bosses stay off the public list
		table.insert(bosses, def)
	end
end
table.sort(bosses, function(a, b)
	return (a.level or 0) < (b.level or 0)
end)
for _, def in ipairs(bosses) do
	add("Boss_" .. def.id, def.name, "Boss")
end
add("MaxLevel", "Lv." .. GameConfig.MaxBaseLevel, "Level")
add("MythicCard", "Mythic Card", "Card")

return W
