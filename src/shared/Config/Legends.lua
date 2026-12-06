-- Legends = Unique Scenarios (U1, docs/Plan-Legends.md sec 1): hidden stories with no marker. A story unlocks when
-- its secret `trigger` is met by what the player really does, then shows a gold UNIQUE SCENARIO banner and appears
-- in Quests -> Legends. Server: Services/LegendService. Everything about a story lives here.
--
-- A condition (trigger entries and step goals use the same shape):
--   kind    = "Kill" | "Parry" | "Spare" | "Rob"   (events: MonsterService kill, a parry of that monster's blow,
--             MobBrain deeds on a monster that surrendered)
--   target  = monster id (nil = any)        count = how many (default 1)
--   flawless = true -> a Kill only counts if that monster never hurt you in the fight
--   night   = true -> only counts at night (Shared/Modules/DayClock)
--   resetOn = "Hit" | "Die" -> the count drops to 0 when a monster hurts you / when you are knocked out (streaks)
-- trigger = list of conditions, ALL needed (each keeps its own count; counts run from the first time you play).
-- steps   = in order: { text, goal = condition } or { text, choice = { { id, label, ending } } }; after the last
--           goal step with no choice, `ending` (default "done") is reached.
-- endings = { text, title = Titles id (granted, Special), items = { { id, n } }, beli, rep = { Faction = n }, flag }
local L = {}

L.Order = { "TigerOath", "MonkeyBanana", "BanditOut", "BoarParry", "RagmawMercy" }

L.Scenarios = {
	TigerOath = {
		name = "Oath of the Striped King", island = "Daybreak", tier = 2, icon = "🐯",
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
		name = "The Monkey King's Banana", island = "Daybreak", tier = 1, icon = "🐒",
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
		name = "The Bandit Who Wanted Out", island = "Daybreak", tier = 2, icon = "🏳️",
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
		name = "The Boar That Never Falls", island = "Daybreak", tier = 2, icon = "🐗",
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
		name = "Ragmaw's Last Stand", island = "Daybreak", tier = 3, icon = "⚔️",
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
}

-- self-test (runs wherever this is required): every story is reachable and ends
local KINDS = { Kill = true, Parry = true, Spare = true, Rob = true }
for _, id in ipairs(L.Order) do
	local s = L.Scenarios[id]
	assert(s and s.name and #s.trigger > 0 and #s.steps > 0, "Legends " .. id .. ": incomplete")
	for _, c in ipairs(s.trigger) do
		assert(KINDS[c.kind], "Legends " .. id .. ": bad trigger kind")
	end
	for i, st in ipairs(s.steps) do
		assert(st.text and (st.goal or st.choice), "Legends " .. id .. ": step " .. i .. " has no goal or choice")
		if st.goal then
			assert(KINDS[st.goal.kind], "Legends " .. id .. ": bad goal kind")
		end
		for _, c in ipairs(st.choice or {}) do
			assert(s.endings[c.ending], "Legends " .. id .. ": choice to a missing ending " .. tostring(c.ending))
		end
		if i == #s.steps and st.goal then
			assert(s.endings[st.ending or "done"], "Legends " .. id .. ": last goal step needs an ending")
		end
	end
end

return L
