-- Legends = Unique Scenarios (U1, docs/Plan-Legends.md sec 1): hidden stories with no marker. A story unlocks when
-- its secret `trigger` is met by what the player really does, then shows a gold UNIQUE SCENARIO banner and appears
-- in Quests -> Legends. Server: Services/LegendService. Everything about a story lives here.
--
-- A condition (trigger entries and step goals use the same shape):
--   kind    = "Kill" | "Parry" | "Spare" | "Rob"   (events: MonsterService kill, a parry of that monster's blow,
--             MobBrain deeds on a monster that surrendered)
--             | "Arrive" (target = a spot id in L.Spots: you walked into it; LegendService checks every 2 s)
--             | "Talk"   (target = NPC role, `island` = where: you talked to that NPC)
--             | "Veteran" (you helped kill a Veteran monster, VeteranService) | "Grudge" (that Veteran had taken you down)
--             | "Defend" (target = Convoy | ShopRaid | FarmRaid | DockRaid: you saved it, Sea / Island events)
--   target  = monster id (nil = any)        count = how many (default 1)
--   targets = a list instead of one target (any of them counts)
--   island  = only counts on that island (Talk)
--   tide    = true -> a Veteran only counts if it was raised by the Red Tide
--   flawless = true -> a Kill only counts if that monster never hurt you in the fight
--   night   = true -> only counts at night (Shared/Modules/DayClock)
--   resetOn = "Hit" | "Die" -> the count drops to 0 when a monster hurts you / when you are knocked out (streaks)
-- trigger = list of conditions, ALL needed (each keeps its own count; counts run from the first time you play).
-- steps   = in order: { text, goal = condition } or { text, choice = { { id, label, ending } } }; after the last
--           goal step with no choice, `ending` (default "done") is reached.
-- endings = { text, title = Titles id (granted, Special), items = { { id, n } }, beli, rep = { Faction = n }, flag }
-- island  = the story's island (its rumors are told there); nil = the whole sea (rumors on every island)
-- hints   = half-told rumors (never the answer): Rowan / the Tavern Keeper of that island tell one when you talk to
--           them while the story is still hidden (LegendService.OnTalk)
-- clues   = clearer rumors (optional): told instead of `hints` on an island that is Friendly or better (U4 Affinity)
-- at      = the spot where the story starts (L.Spots): Rowan's Old Compass points at it while the story is hidden
-- A story with a choice step can be chosen again with a Legend Rewind (Store, Gems): the old ending's title, flag and
-- reputation are taken back; the items / beli of an ending are paid only the first time you reach it.
local Islands = require(script.Parent.Islands)

local L = {}

L.Order = { "TigerOath", "MonkeyBanana", "BanditOut", "BoarParry", "RagmawMercy", "RowanCompass", "RedTide", "SeaRemembers", "MerchantSaved" }

-- hidden places, in the island's own layout numbers (World/<Island>.lua: X / Z from the center, before the island is
-- scaled and turned) so they stay on the same rock when the map moves. r = how close counts as "there".
L.Spots = {
	["Daybreak:TigerDen"] = { island = "Daybreak", x = -145, z = -100, r = 34 },
	["Daybreak:MonkeyGrove"] = { island = "Daybreak", x = -150, z = 88, r = 32 },
	["Daybreak:BoarMeadow"] = { island = "Daybreak", x = 75, z = -155, r = 36 },
	["Daybreak:BanditHill"] = { island = "Daybreak", x = -30, z = -105, r = 26 },
	-- Rowan's Old Compass: the four far corners of the island (next to the corner chests and the lighthouse rock)
	["Daybreak:Lighthouse"] = { island = "Daybreak", x = 150, z = 172, r = 26 },
	["Daybreak:NorthWoods"] = { island = "Daybreak", x = -192, z = 118, r = 22 },
	["Daybreak:SouthWoods"] = { island = "Daybreak", x = -186, z = -124, r = 22 },
	["Daybreak:FarFields"] = { island = "Daybreak", x = 140, z = -112, r = 28 },
}

-- world position (Vector2 x, z) + radius of a spot: island center + layout offset x WorldScale, turned like the island
function L.SpotPos(id)
	local sp = L.Spots[id]
	local isl = sp and Islands.ById[sp.island]
	if not isl then
		return nil
	end
	local S = Islands.Scale or 1
	local v = Vector2.new(sp.x, sp.z) * S
	local yaw = isl.yaw or 0
	local c, s = math.cos(yaw), math.sin(yaw)
	v = Vector2.new(c * v.X + s * v.Y, -s * v.X + c * v.Y)
	return Vector2.new(isl.x, isl.z or 0) + v, sp.r * S
end

L.Scenarios = {
	TigerOath = {
		name = "Oath of the Striped King", island = "Daybreak", tier = 2, icon = "🐯", at = "Daybreak:TigerDen",
		hints = { "They say the old tiger only shows itself to someone its claws have never touched.", "Tigers hunt by moonlight. So does whoever they fear." },
		clues = { "Beat three Jungle Tigers under the moon without one scratch, and the Striped King comes looking for you." },
		trigger = { { kind = "Kill", target = "JungleTiger", count = 3, flawless = true, night = true } },
		intro = "Three tigers fell under the moon without a single claw touching you. Somewhere in the jungle, an old king is watching.",
		steps = {
			{ text = "Prove it: defeat 5 Jungle Tigers at night without being hurt (a scratch resets it)",
				goal = { kind = "Kill", target = "JungleTiger", count = 5, flawless = true, night = true, resetOn = "Hit" } },
			{ text = "The Striped King bows its head before you. What do you do?", choice = {
				{ id = "spare", label = "Lower your blade", ending = "spare" },
				{ id = "claim", label = "Take its fang", ending = "claim" },
			} },
		},
		endings = {
			spare = { text = "The king slips back into the trees. The jungle feels a little friendlier.", title = "Tigerfriend", beli = 2500, rep = { Town = 5 }, items = { { "TigerPelt", 5 } } },
			claim = { text = "You take the great fang. The jungle goes quiet around you.", title = "Fangtaker", items = { { "StripedFang", 1 } }, beli = 1500, flag = "TigerSlain" },
		},
	},
	MonkeyBanana = {
		name = "The Monkey King's Banana", island = "Daybreak", tier = 1, icon = "🐒", at = "Daybreak:MonkeyGrove",
		hints = { "Those grove monkeys respect stubborn folk. Fall down out there and they forget your face.", "Somebody in that grove wears a crown of banana leaves. Only the tireless ever see him." },
		clues = { "Thirty grove monkeys without once going down. Do that and the Monkey King steals your lunch himself." },
		trigger = { { kind = "Kill", target = "ForestMonkey", count = 30, resetOn = "Die" } },
		intro = "Thirty monkeys and you never went down. A big grey monkey snatched your snacks and ran off laughing!",
		steps = {
			{ text = "Chase his band down: defeat 15 Forest Monkeys", goal = { kind = "Kill", target = "ForestMonkey", count = 15 } },
			{ text = "The Monkey King is cornered, clutching a golden banana. What now?", choice = {
				{ id = "forgive", label = "Let him keep the banana", ending = "forgive" },
				{ id = "punish", label = "Take the banana back", ending = "punish" },
			} },
		},
		endings = {
			forgive = { text = "He chatters happily and tosses you some meat he 'found'.", title = "Monkeyfriend", items = { { "MeatOnBone", 5 } }, beli = 800 },
			punish = { text = "You pry the golden banana loose. It is surprisingly heavy... it is gold!", title = "BananaBaron", beli = 2500 },
		},
	},
	BanditOut = {
		name = "The Bandit Who Wanted Out", island = "Daybreak", tier = 2, icon = "🏳️", at = "Daybreak:BanditHill",
		hints = { "Not every bandit on that hill wants to be there. Show them mercy and word gets around." },
		clues = { "Spare five of the Bandit Hill lot when they throw down their blades. The one who wants out will find you." },
		trigger = { { kind = "Spare", target = "MountainBandit", count = 5 } },
		intro = "Word spreads on the mountain: you spare those who yield. One bandit wants to leave the gang for good.",
		steps = {
			{ text = "The young bandit begs for a way out. Where do you send him?", choice = {
				{ id = "harbor", label = "Walk him to the harbor", ending = "harbor" },
				{ id = "marines", label = "Hand him to the Marines", ending = "marines" },
				{ id = "train", label = "Teach him to fight right", ending = "train" },
			} },
		},
		endings = {
			harbor = { text = "He boards a merchant ship with a grateful wave. The townsfolk heard about it.", title = "SecondChances", rep = { Town = 10 }, beli = 1000 },
			marines = { text = "The Marines pay the bounty on his head. He doesn't look at you.", rep = { Marine = 10 }, beli = 4000 },
			train = { text = "He trains with you until sunset, then swears to sail free.", title = "OutlawsMentor", rep = { Pirate = 10 }, beli = 1000 },
		},
	},
	BoarParry = {
		name = "The Boar That Never Falls", island = "Daybreak", tier = 2, icon = "🐗", at = "Daybreak:BoarMeadow",
		hints = { "A boar charge is a fine thing to turn aside, if you can keep your nerve for a long, long while." },
		clues = { "Turn aside ten boar charges in a row without getting hurt. The meadow herd will notice." },
		trigger = { { kind = "Parry", target = "WildBoar", count = 10, resetOn = "Hit" } },
		intro = "Ten boar charges turned aside in a row. The meadow herd has started to watch you warily.",
		steps = {
			{ text = "Hold your ground: parry Wild Boars 15 times in a row (getting hurt resets it)",
				goal = { kind = "Parry", target = "WildBoar", count = 15, resetOn = "Hit" }, ending = "done" },
		},
		endings = {
			done = { text = "The herd's old leader snorts once and lets you pass. You've earned its respect.", title = "Boarbreaker", items = { { "BoarTusk", 8 }, { "SteelOre", 3 } }, beli = 2000 },
		},
	},
	RagmawMercy = {
		name = "Ragmaw's Last Stand", island = "Daybreak", tier = 3, icon = "⚔️", at = "Daybreak:BanditHill",
		hints = { "Ragmaw has never lost a fight he could feel. Beat him clean and you might hear him laugh." },
		clues = { "Beat Ragmaw up on Bandit Hill without letting him touch you once. Then he will talk." },
		trigger = { { kind = "Kill", target = "BanditChief", flawless = true } },
		intro = "You beat Bandit Chief Ragmaw without taking a single hit. On his knees, he finally laughs: 'Who ARE you?'",
		steps = {
			{ text = "Ragmaw waits for your verdict.", choice = {
				{ id = "free", label = "Let him leave the island", ending = "free" },
				{ id = "bounty", label = "Turn him in for the bounty", ending = "bounty" },
			} },
		},
		endings = {
			free = { text = "He tips his hat and rows off into the dawn. Somewhere, outlaws tell the story.", title = "MercifulBlade", rep = { Pirate = 8, Town = 4 }, beli = 2000 },
			bounty = { text = "The Marines drag him away. Your name goes up on their board of heroes.", title = "BountyBringer", rep = { Marine = 12 }, beli = 8000 },
		},
	},
	-- catalog #4: stand on all four far corners of Daybreak, tell Rowan, get the compass that points at hidden stories
	-- (Controllers/LegendCompass draws it while you carry RowanCompass; LegendService sends the leads)
	RowanCompass = {
		name = "Rowan's Old Compass", island = "Daybreak", tier = 1, icon = "🧭",
		hints = { "Thirty years on this rock and I still haven't seen every corner of it. Have you?", "The lighthouse keeps one corner. The woods and the fields keep the other three." },
		clues = { "Stand by the lighthouse rock, in the north woods, in the south woods and out in the far fields. Then come tell me." },
		trigger = {
			{ kind = "Arrive", target = "Daybreak:Lighthouse" },
			{ kind = "Arrive", target = "Daybreak:NorthWoods" },
			{ kind = "Arrive", target = "Daybreak:SouthWoods" },
			{ kind = "Arrive", target = "Daybreak:FarFields" },
		},
		intro = "You have stood on all four far corners of Daybreak. Old Rowan will want to hear about this.",
		steps = {
			{ text = "Tell Rowan at the jungle camp what you found", goal = { kind = "Talk", target = "Guide", island = "Daybreak" }, ending = "done" },
		},
		endings = {
			done = { text = "Rowan grins and presses his old brass compass into your hand: 'It never points north. It points at stories.'", title = "Wayfarer", items = { { "RowanCompass", 1 } }, beli = 600 },
		},
	},
	-- catalog #52 (U3): the Red Tide (VeteranService, every ~3 h for 10 min) turns every field monster into a Veteran
	RedTide = {
		name = "Night of the Red Tide", tier = 3, icon = "🌕",
		hints = { "When the moon bleeds, the beasts remember every sailor they ever bit. Some folk go hunting anyway.", "Old timers say the red moon comes back every few hours. Keep your blade sharp for it." },
		trigger = { { kind = "Veteran", tide = true, count = 5 } },
		intro = "Five monsters of the Red Tide fell to your blade. Out at sea, someone is keeping count.",
		steps = {
			{ text = "Hunt 15 more Red Tide Veterans (only while the moon is red)", goal = { kind = "Veteran", tide = true, count = 15 }, ending = "done" },
		},
		endings = {
			done = { text = "Twenty beasts of the red moon. Sailors whisper your name when the sky turns crimson.", title = "TideBreaker", items = { { "TidecoreShard", 3 } }, beli = 6000 },
		},
	},
	-- catalog #53 (U3): a monster that took you down became a Veteran; you came back for it (VeteranService grudges)
	SeaRemembers = {
		name = "The Sea Remembers", tier = 2, icon = "⚓",
		hints = { "A beast that beats a sailor grows bold. Go back for it, and the sea will remember you instead.", "Lost a fight out there? The one who beat you is still waiting. They always are." },
		trigger = { { kind = "Grudge" } },
		intro = "You went back for the monster that took you down, and you won. The sea remembers who doesn't stay down.",
		steps = {
			{ text = "Settle 2 more grudges: take down Veterans that once took you down", goal = { kind = "Grudge", count = 2 } },
			{ text = "Three grudges settled. What do you keep from them?", choice = {
				{ id = "trophy", label = "Keep their trophies", ending = "trophy" },
				{ id = "peace", label = "Let the sea have them", ending = "peace" },
			} },
		},
		endings = {
			trophy = { text = "You string their teeth and tusks on a cord. Monsters seem to hesitate before you now.", title = "GrudgeSettled", items = { { "SteelOre", 6 } }, beli = 3000 },
			peace = { text = "You throw the trophies into the waves. Sailors call that luck, and the townsfolk like you for it.", title = "SeaForgives", rep = { Town = 6 }, beli = 3000 },
		},
	},
	-- catalog #47 (U5): merchants remember who saved them (a convoy at sea, a raided shop, a supply ship at the docks:
	-- SeaEventService / IslandEventService report "Defend"). The reward is the Echo Conch (Services/EchoConchService).
	MerchantSaved = {
		name = "The Merchant You Saved", tier = 2, icon = "🐚",
		hints = { "Merchants never forget who stood between them and a raider. Most pay in coin. One pays in shells.", "A trader I know swears a shell on his shoulder talks to him. Says he'd give one to whoever saves his skin." },
		trigger = { { kind = "Defend", targets = { "Convoy", "ShopRaid", "DockRaid" }, count = 2 } },
		intro = "Two merchants owe you their goods. Word travels on the trade winds: a strange trader wants to meet their savior.",
		steps = {
			{ text = "Save a merchant once more: a convoy at sea, a raided shop or a supply ship at the docks",
				goal = { kind = "Defend", targets = { "Convoy", "ShopRaid", "DockRaid" }, count = 1 }, ending = "done" },
		},
		endings = {
			done = { text = "The trader presses a little horn-shaped shell into your hands. A tiny crab peeks out and waves its claw: \"Talk into it. Someone always answers.\"", title = "MerchantsFriend", items = { { "EchoConch", 1 } }, rep = { Town = 5 }, beli = 2500 },
		},
	},
}

-- self-test (runs wherever this is required): every story is reachable and ends
local KINDS = { Kill = true, Parry = true, Spare = true, Rob = true, Arrive = true, Talk = true, Veteran = true, Grudge = true, Defend = true }
local function checkCond(id, c)
	assert(KINDS[c.kind], "Legends " .. id .. ": bad kind " .. tostring(c.kind))
	if c.kind == "Arrive" then
		assert(L.Spots[c.target or ""], "Legends " .. id .. ": Arrive at an unknown spot " .. tostring(c.target))
	elseif c.kind == "Talk" then
		assert(c.target and Islands.ById[c.island or ""], "Legends " .. id .. ": Talk needs an NPC role and a real island")
	end
end
for spotId, sp in pairs(L.Spots) do
	assert(Islands.ById[sp.island] and (sp.r or 0) > 0, "Legends spot " .. spotId .. ": bad island or radius")
	assert(spotId:sub(1, #sp.island + 1) == sp.island .. ":", "Legends spot " .. spotId .. ": id must start with its island")
	assert(L.SpotPos(spotId), "Legends spot " .. spotId .. ": no position")
end
local seen = {}
for _, id in ipairs(L.Order) do
	local s = L.Scenarios[id]
	assert(s and s.name and #s.trigger > 0 and #s.steps > 0, "Legends " .. id .. ": incomplete")
	assert(not seen[id], "Legends " .. id .. ": listed twice in Order")
	seen[id] = true
	assert(s.island == nil or Islands.ById[s.island], "Legends " .. id .. ": unknown island (nil = the whole sea)")
	assert(type(s.hints) == "table" and #s.hints > 0, "Legends " .. id .. ": needs at least one hint")
	for _, h in ipairs(s.hints) do
		assert(type(h) == "string" and #h > 10, "Legends " .. id .. ": empty hint")
	end
	for _, h in ipairs(s.clues or {}) do -- U4: the clearer rumor a Friendly island tells
		assert(type(h) == "string" and #h > 10 and s.island, "Legends " .. id .. ": bad clue (clues need an island)")
	end
	assert(s.at == nil or L.Spots[s.at], "Legends " .. id .. ": `at` is an unknown spot")
	for _, c in ipairs(s.trigger) do
		checkCond(id, c)
	end
	for i, st in ipairs(s.steps) do
		assert(st.text and (st.goal or st.choice), "Legends " .. id .. ": step " .. i .. " has no goal or choice")
		assert(not (st.goal and st.choice), "Legends " .. id .. ": step " .. i .. " has both a goal and a choice")
		if st.goal then
			checkCond(id, st.goal)
		end
		for _, c in ipairs(st.choice or {}) do
			assert(s.endings[c.ending], "Legends " .. id .. ": choice to a missing ending " .. tostring(c.ending))
		end
		if i == #s.steps and st.goal then
			assert(s.endings[st.ending or "done"], "Legends " .. id .. ": last goal step needs an ending")
		end
	end
end
for id in pairs(L.Scenarios) do
	assert(seen[id], "Legends " .. id .. ": missing from Order")
end

-- the step index of a story's choice (nil = no choice: a Legend Rewind cannot reopen it)
function L.ChoiceStep(id)
	local sc = L.Scenarios[id]
	for i, st in ipairs(sc and sc.steps or {}) do
		if st.choice then
			return i
		end
	end
	return nil
end

return L
