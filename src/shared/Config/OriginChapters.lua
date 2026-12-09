-- O4 + O6 (0.1.298-remake, docs/Plan-Origins-v2.md sec 2): chapters 2 and 3 of every Origin's own story.
-- Chapter 1 is the prologue on the home island (Config/Quests Prologue + Config/Tutorial, C3). These two come back
-- later, in the open (not hidden like the Legends): they unlock by themselves, show an ORIGIN CHAPTER banner, sit in
-- Quests -> Legends under "Your Origin" and on a small card under the quest tracker.
-- They run on the Legends engine (Services/LegendService: LS.Apply with this book, the same step goals, choices,
-- endings and secret mini bosses of Legends.Secrets). Server: Services/OriginChapterService. Save: p.chapters.
--
-- A chapter = { origin, n (2 | 3), name, icon, tier (1-3, card color), intro,
--   unlock = { level = n, main = Quests.Main step id that must be reached (not during the prologue), after = chapter id },
--   steps  = Legends steps ({ text, goal } or { text, choice }); a step may add
--            `done = { speaker, { lines } }`: said in the dialog box the moment that step's goal is met (the NPC you
--            just talked to answers, or a short narration in brackets),
--   endings = Legends endings + `haven = true` (the Echo Conch's Haven line: Black Market orders by gull, O5) }
-- Chapter 3 of your Origin is the O1 trial "Origin's Call" (Config/Quests Trials, QuestService.TrialProgress).
local Legends = require(script.Parent.Legends)
local Titles = require(script.Parent.Titles)
local Origins = require(script.Parent.Origins)
local Quests = require(script.Parent.Quests)

local C = {}

C.Chapters = {
	-- ===================================================== Castaway =====================================================
	Ch2_Castaway = {
		origin = "Castaway", n = 2, name = "Which Flag?", icon = "🧭", tier = 2,
		unlock = { level = 12, main = "M01" },
		intro = "Back on Daybreak, Rowan sent word: a stranger has been asking about a castaway who wears a shell necklace. Yours.",
		steps = {
			{ text = "Talk to Rowan on Daybreak about the stranger", goal = { kind = "Talk", target = "Guide", island = "Daybreak" },
				done = { "Rowan", { "He came on a black-sailed boat, asked about your necklace, then rowed off toward the lighthouse rocks.", "Where the tide threw you up, if you remember. Watch yourself." } } },
			{ text = "Search the lighthouse rocks where you washed up", goal = { kind = "Arrive", target = "Daybreak:Lighthouse" },
				done = { "", { "(Fresh boot prints in the wet sand, and a wrecker's hook stuck in your old driftwood. Someone is still here.)" } } },
			{ text = "Defeat Saltjaw the Wrecker at the lighthouse rocks", goal = { kind = "Kill", target = "MountainBandit", secret = "Saltjaw" },
				done = { "Saltjaw", { "Heh... the shell. A Navy captain pays for the shell. A pirate chief pays more. Both want the kid who wore it.", "Pick a side before they pick you." } } },
			{ text = "Two letters lie in Saltjaw's coat: one sealed with a Navy anchor, one with a pirate skull. Whose side are you on?",
				choice = {
					{ id = "navy", label = "Take the Navy letter", ending = "navy" },
					{ id = "pirate", label = "Take the pirate letter", ending = "pirate" },
					{ id = "own", label = "Burn both: my own course", ending = "own" },
				} },
		},
		endings = {
			navy = { text = "Branch 167 will hear of you. The anchor seal opens Navy doors, and closes a few pirate ones.", title = "SwornToTheAnchor",
				rep = { Marine = 10, Pirate = -6 }, items = { { "SeastoneBracer", 1 } }, beli = 3000 },
			pirate = { text = "The skull seal is a pass to Rumhold. Inside the letter: an Echo Conch tuned to the Haven line. The Black Market now delivers to you by gull.",
				title = "UnderTheBlackFlag", rep = { Pirate = 10, Marine = -10 }, items = { { "EchoConch", 1 } }, beli = 3000, haven = true },
			own = { text = "Ash on the wind. Nobody owns a castaway. The tide brought you here, and you will go where you choose.", title = "OwnCourse",
				items = { { "CompassCharm", 1 }, { "TreasureMap", 1 } }, beli = 5000 },
		},
	},
	Ch3_Castaway = {
		origin = "Castaway", n = 3, name = "The Ship That Left You", icon = "⛵", tier = 3,
		unlock = { level = 45, after = "Ch2_Castaway" },
		intro = "In your dreams you hear lanterns creak and a captain's voice: 'Leave the child. The tide will decide.' The shell on your necklace has started to glow at night.",
		steps = {
			{ text = "Show the glowing shell to Rowan on Daybreak", goal = { kind = "Talk", target = "Guide", island = "Daybreak" },
				done = { "Rowan", { "That glow... I've seen it once. On the lanterns of a ship that sailed into the Doldrums and never sailed out.", "If the ship that left you is still out there, it's in the dead calm." } } },
			{ text = "Sail into the Doldrums (the calm belt) at night", goal = { kind = "Sail", zone = "CalmBelt", night = true },
				done = { "", { "(Green lanterns in the fog. The shell burns warm. The ghost ship turns toward Epilogue and you follow its wake.)" } } },
			{ text = "Defeat 6 Mist Squad Soldiers on Epilogue: they wear its lantern crest", goal = { kind = "Kill", target = "MistSoldier", count = 6 } },
			{ text = "Its captain waits at the old scaffold of Epilogue: defeat Captain Hollowmere", goal = { kind = "Kill", target = "StarvedPirate", secret = "Hollowmere" },
				done = { "Captain Hollowmere", { "You... the child from the rocks. I left you to save my crew from the World Government's hunters.", "Take the shell to the harbor master. It was always yours to keep." } } },
			{ text = "Bring the shell to Harbor Master Vane on Epilogue", goal = { kind = "Talk", target = "Guide", island = "Epilogue" } },
		},
		endings = {
			done = { text = "Vane opens the shell: inside, a ship's name and yours, side by side. You know where you came from now. Where you go is still yours.",
				title = "TideReturned", items = { { "LanternShellNecklace", 1 }, { "TidecoreShard", 3 } }, beli = 40000 },
		},
	},
	-- =================================================== Marine Cadet ===================================================
	Ch2_MarineCadet = {
		origin = "MarineCadet", n = 2, name = "The Promotion Exam", icon = "⚓", tier = 2,
		unlock = { level = 12, main = "M01" },
		intro = "A letter from Branch 167: 'Cadet, your field exam is due. Report to Instructor Halyard.'",
		steps = {
			{ text = "Report to Instructor Halyard on Bastion Rock", goal = { kind = "Talk", target = "Guide", island = "BastionRock" },
				done = { "Instructor Halyard", { "Two tests, cadet. First: protect people who can't protect themselves. A convoy at sea, a market under raid, any of it.", "Second: bring in a wanted pirate. 'Gullet' Jim hides in the scrub of Smuggler's Hollow." } } },
			{ text = "Exam 1: save a merchant convoy or defend a town from a raid", goal = { kind = "Defend" } },
			{ text = "Exam 2: bring down 'Gullet' Jim in the scrub of Smuggler's Hollow", goal = { kind = "Kill", target = "MountainBandit", secret = "GulletJim" },
				done = { "'Gullet' Jim", { "Fine, fine, I yield! Tell your instructor Jim says hello." } } },
			{ text = "Hand in your report to the Marine Registrar on Bastion Rock", goal = { kind = "Talk", target = "Marine", island = "BastionRock" } },
		},
		endings = {
			done = { text = "The registrar stamps your papers: Ensign, Branch 167. Halyard pretends not to smile.", title = "Ensign167",
				rep = { Marine = 10 }, items = { { "SteelOre", 4 }, { "Bandage", 10 } }, beli = 5000 },
		},
	},
	Ch3_MarineCadet = {
		origin = "MarineCadet", n = 3, name = "Rot in the Ranks", icon = "🎖️", tier = 3,
		unlock = { level = 45, after = "Ch2_MarineCadet" },
		intro = "Navy powder keeps turning up in Iron Armada guns. Halyard has a name for whoever sold it, and he does not like it.",
		steps = {
			{ text = "Meet Instructor Halyard on Bastion Rock", goal = { kind = "Talk", target = "Guide", island = "BastionRock" },
				done = { "Instructor Halyard", { "Commodore Brasswell of Fort Gullwatch. He paid the rogue Marines of Conch Bay, and he sells our powder to the Armada.", "Get proof from the Armada gunners on Barracuda, then take him. Quietly." } } },
			{ text = "Defeat 6 Armored Gunners on Barracuda for the Navy powder they carry", goal = { kind = "Kill", target = "ArmoredGunner", count = 6 },
				done = { "", { "(Every powder horn is stamped with Brasswell's seal. And a note: 'Courtyard of Conch Bay. Bring the gold.')" } } },
			{ text = "Search the courtyard of Conch Bay's garrison", goal = { kind = "Arrive", target = "ConchBay:Courtyard" } },
			{ text = "Arrest Commodore Brasswell: defeat him in the Conch Bay courtyard", goal = { kind = "Kill", target = "MarineRifleman", secret = "Brasswell" },
				done = { "Commodore Brasswell", { "You think the rot ends with me, Ensign? Look up. Look all the way up." } } },
			{ text = "Report the arrest to the Marine Registrar on Bastion Rock", goal = { kind = "Talk", target = "Marine", island = "BastionRock" } },
		},
		endings = {
			done = { text = "A promotion nobody will talk about in public: Lieutenant, Branch 167. Halyard hands you a pair of epaulets from his own coat.",
				title = "Lieutenant167", rep = { Marine = 15, Pirate = -8 }, items = { { "Branch167Epaulets", 1 }, { "TidecoreShard", 3 } }, beli = 40000 },
		},
	},
	-- ================================================== Bounty Hunter ===================================================
	Ch2_BountyHunter = {
		origin = "BountyHunter", n = 2, name = "A Name Worth Hunting", icon = "🎯", tier = 2,
		unlock = { level = 12, main = "M01" },
		intro = "A new poster went up on the wanted wall of Smuggler's Hollow. Old Gaff says it has your kind of number on it.",
		steps = {
			{ text = "Read the new poster on the Bounty Board of Smuggler's Hollow", goal = { kind = "Talk", target = "BossBoard", island = "SmugglersHollow" },
				done = { "", { "(WANTED: Rook of the Red Ledger. Swordsman, duelist, robbed three hunters' guilds. 1,500 Doubloons.)", "(Under it, in charcoal: 'He drinks in Rumhold.')" } } },
			{ text = "Ask the barkeep of the Drowned Lantern on Rumhold about Rook", goal = { kind = "Talk", target = "Tavern", island = "ShackleReef" },
				done = { "Drowned Lantern Barkeep", { "Rook? Paid his tab in steel. Said he was off to Whetstone to cut down a few more duelists. Show-off." } } },
			{ text = "Thin out the Wandering Duelists of Whetstone to draw Rook out (5)", goal = { kind = "Kill", target = "RoninDuelist", count = 5 } },
			{ text = "Defeat Rook of the Red Ledger in the Duelists' Glade", goal = { kind = "Kill", target = "RoninDuelist", secret = "RedLedgerRook" },
				done = { "Rook of the Red Ledger", { "Not bad, hunter. Collect your coin. One day you'll be on a poster too." } } },
			{ text = "Collect the bounty at the Bounty Board of Smuggler's Hollow", goal = { kind = "Talk", target = "BossBoard", island = "SmugglersHollow" } },
		},
		endings = {
			done = { text = "1,500 Doubloons and a hunters' license with your name on it. The board will remember you.", title = "LicensedHunter",
				items = { { "SteelOre", 4 }, { "WantedPoster", 1 } }, beli = 6500 },
		},
	},
	Ch3_BountyHunter = {
		origin = "BountyHunter", n = 3, name = "The Black Ledger", icon = "📓", tier = 3,
		unlock = { level = 45, after = "Ch2_BountyHunter" },
		intro = "A hunter you never met tries to put a knife in your back, then runs. In his pocket: a page torn from a black ledger, with your name on it.",
		steps = {
			{ text = "Ask Old Gaff on Smuggler's Hollow about the black ledger", goal = { kind = "Talk", target = "Guide", island = "SmugglersHollow" },
				done = { "Old Gaff", { "The black ledger is Old Varn's. Chief of the hunters' guild. Every name in it is a hunter he sold to the other side.", "His hired guns drink on Epilogue's Hunter Row. Start there." } } },
			{ text = "Defeat 5 Bounty Hunters on Epilogue's Hunter Row: Varn's hired guns", goal = { kind = "Kill", target = "BountyHunter", count = 5 },
				done = { "", { "(One of them talks before he runs: 'Varn waits for you himself. Back where you started. The back wharf.')" } } },
			{ text = "Duel Old Varn on the back wharf of Smuggler's Hollow", goal = { kind = "Kill", target = "HypnoThug", secret = "OldVarn" },
				done = { "Old Varn", { "I taught half the hunters in this sea... and sold the other half. Burn the ledger, kid. Or keep it. That's the real test." } } },
			{ text = "The black ledger is in your hands. What do you do with it?",
				choice = {
					{ id = "burn", label = "Burn it on the wharf", ending = "burn" },
					{ id = "keep", label = "Keep it (leverage)", ending = "keep" },
				} },
		},
		endings = {
			burn = { text = "Every hunter Varn sold walks free of his debts. The guild will talk about the night the ledger burned.", title = "LedgerBurner",
				rep = { Town = 10 }, items = { { "BlackLedgerCharm", 1 }, { "TidecoreShard", 3 } }, beli = 40000 },
			keep = { text = "Names, prices, secrets. Nobody in the guild will ever cross you again, and nobody will ever trust you either.", title = "LedgerKeeper",
				rep = { Pirate = 6, Town = -4 }, items = { { "BlackLedgerCharm", 1 }, { "TidecoreShard", 3 } }, beli = 50000 },
		},
	},
	-- ===================================================== Outlaw =======================================================
	Ch2_Outlaw = {
		origin = "Outlaw", n = 2, name = "Three Jobs for Rumhold", icon = "🏴‍☠️", tier = 2,
		unlock = { level = 12, main = "M01" },
		intro = "Word reached the Drowned Lantern that the runaway from the prison hulk is making a name out there. Chief Harrow Vane wants to see you.",
		steps = {
			{ text = "Answer Chief Harrow Vane's call on Rumhold", goal = { kind = "Talk", target = "PirateChief", island = "ShackleReef" },
				done = { "Chief Harrow Vane", { "Three jobs, runaway. Do them and Rumhold calls you its own.", "One: win the sea the pirate way. Rob a merchant convoy, loot a wreck, burn a camp. Your pick." } } },
			{ text = "Job 1: win a Sea Event (rob a convoy, loot a wreck or raze a camp)", goal = { kind = "SeaWin" },
				done = { "", { "(A gull lands on your shoulder with a note from Vane: 'Good. Job two: the Navy keeps our men in the Conch Bay brig. Make the guards regret it.')" } } },
			{ text = "Job 2: defeat 6 Rogue Marine Recruits guarding the Conch Bay brig", goal = { kind = "Kill", target = "MarineRecruit", count = 6 } },
			{ text = "Job 3: at night, find the turnkey who sold Rumhold's men, by the supply sheds of Bastion Rock",
				goal = { kind = "Kill", target = "HulkWarden", secret = "TurnkeyBrask" },
				done = { "Turnkey Brask", { "Vane sent a kid? ...a kid who broke out of my hulk. Should've chained you tighter." } } },
			{ text = "Report back to Chief Harrow Vane on Rumhold", goal = { kind = "Talk", target = "PirateChief", island = "ShackleReef" } },
		},
		endings = {
			done = { text = "Vane presses an Echo Conch into your hand: 'Tuned to the Haven line. Call, and the Black Market sends a gull, wherever you are.'",
				title = "SwornToRumhold", rep = { Pirate = 10, Marine = -6 }, items = { { "EchoConch", 1 }, { "PowderBomb", 3 } }, beli = 5000, haven = true },
		},
	},
	Ch3_Outlaw = {
		origin = "Outlaw", n = 3, name = "Rumhold Sold", icon = "⚔️", tier = 3,
		unlock = { level = 45, after = "Ch2_Outlaw" },
		intro = "Iron Armada ships have been seen sounding the reef outside Rumhold. Somebody gave them the channel through the chain.",
		steps = {
			{ text = "Talk to Chief Harrow Vane on Rumhold", goal = { kind = "Talk", target = "PirateChief", island = "ShackleReef" },
				done = { "Chief Harrow Vane", { "My own quartermaster, Silt. He sold the reef chart to the Armada and ran to their fleet at Barracuda.", "Cut his new friends down to size, then bring me his head. Figure of speech. Mostly." } } },
			{ text = "Defeat 8 Armada Raiders on Barracuda", goal = { kind = "Kill", target = "ArmadaRaider", count = 8 } },
			{ text = "Corner Quartermaster Silt on the Starved Pirates' deck of Barracuda", goal = { kind = "Kill", target = "ArmadaRaider", secret = "QuartermasterSilt" },
				done = { "Quartermaster Silt", { "The Armada pays in gold, Rumhold pays in rum... you'd have sold it too!" } } },
			{ text = "Bring the reef chart back to Chief Harrow Vane", goal = { kind = "Talk", target = "PirateChief", island = "ShackleReef" } },
		},
		endings = {
			done = { text = "Vane burns the chart and hangs a gold ring in your ear: 'Rumhold's Blade. When the chief can't go, you go.'",
				title = "RumholdsBlade", rep = { Pirate = 15 }, items = { { "RumholdEarring", 1 }, { "TidecoreShard", 3 } }, beli = 40000 },
		},
	},
	-- =================================================== Relic Seeker ===================================================
	Ch2_RelicSeeker = {
		origin = "RelicSeeker", n = 2, name = "Under Daybreak", icon = "📜", tier = 2,
		unlock = { level = 12, main = "M01" },
		intro = "Professor Quill writes: 'The tide-script lines up at last! There are marker stones on Daybreak. Come back to the library.'",
		steps = {
			{ text = "Visit Professor Quill on Inkwell Isle", goal = { kind = "Talk", target = "Guide", island = "InkwellIsle" },
				done = { "Professor Quill", { "Two marker stones, one in each of Daybreak's old woods, north and south. Read both and the door under the island answers.", "Mind the woods. Something old guards them." } } },
			{ text = "Read the marker stones in Daybreak's north and south woods", goal = { kind = "Arrive", targets = { "Daybreak:NorthWoods", "Daybreak:SouthWoods" }, count = 2, distinct = true },
				done = { "", { "(The second stone sinks into the moss. Somewhere in the north woods, something big wakes up.)" } } },
			{ text = "Defeat the Moss-Backed Guardian in Daybreak's north woods", goal = { kind = "Kill", target = "JungleTiger", secret = "MossbackGuardian" },
				done = { "", { "(Under the guardian's roots: a stone tablet in tide-script, and a seal that is not the Navy's. A world above the Navy.)" } } },
			{ text = "Bring the tablet to the Librarian of Inkwell Isle", goal = { kind = "Talk", target = "Shop", island = "InkwellIsle" } },
		},
		endings = {
			done = { text = "The Librarian reads it twice and goes pale: the World Government was here long before the Navy. Quill calls you his co-author.",
				title = "TideScriptReader", items = { { "TreasureMap", 1 }, { "SteelOre", 4 } }, beli = 5000 },
		},
	},
	Ch3_RelicSeeker = {
		origin = "RelicSeeker", n = 3, name = "The Vault on the Old Map", icon = "🗝️", tier = 3,
		unlock = { level = 45, after = "Ch2_RelicSeeker" },
		intro = "The tablet from under Daybreak was a map. Three marks, one sea, and a vault the World Government never found.",
		steps = {
			{ text = "Plan the voyage with Professor Quill on Inkwell Isle", goal = { kind = "Talk", target = "Guide", island = "InkwellIsle" },
				done = { "Professor Quill", { "The marks are in order, and the order matters: the gun deck of Barracuda, then the palace of Mikan, then the old bell tower of Epilogue.", "Stand on each, in that order. The vault opens for those who read, not those who dig." } } },
			{ text = "Mark 1: stand on the gun deck of Barracuda", goal = { kind = "Arrive", target = "Barracuda:GunDeck" } },
			{ text = "Mark 2: stand before the palace of Mikan", goal = { kind = "Arrive", target = "Mikan:Palace" } },
			{ text = "Mark 3: stand under the bell tower of Epilogue", goal = { kind = "Arrive", target = "Epilogue:BellTower" },
				done = { "", { "(The bell rings once by itself. Far east, on Mikan's reef, the sea turns black as ink.)" } } },
			{ text = "Defeat the Ink Sentinel that rose on Mikan's octopus reef", goal = { kind = "Kill", target = "OctofolkBrute", secret = "InkSentinel" } },
			{ text = "Bring the vault's pages to Professor Quill", goal = { kind = "Talk", target = "Guide", island = "InkwellIsle" } },
		},
		endings = {
			done = { text = "Pages the Navy burned and the World Government buried, back in a library. Quill pins his own quill-feather on your coat.",
				title = "KeeperOfPages", items = { { "QuillfeatherPin", 1 }, { "TidecoreShard", 3 } }, beli = 40000 },
		},
	},
}

-- order in the Legends tab (and in LegendService.Apply): every Origin, chapter 2 then 3
C.Order = {}
for _, o in ipairs(Origins.Order or {}) do
	for n = 2, 3 do
		local id = "Ch" .. n .. "_" .. o
		if C.Chapters[id] then
			table.insert(C.Order, id)
		end
	end
end
C.Final = {} -- origin -> its chapter 3 (the trial "Origin's Call")
for id, ch in pairs(C.Chapters) do
	if ch.n == 3 then
		C.Final[ch.origin] = id
	end
end

-- did this save finish chapter 3 of its Origin? (pure: QuestService trials, offline tests)
function C.FinalDone(p)
	local id = p and C.Final[p.origin or ""]
	local s = p and type(p.chapters) == "table" and p.chapters or nil
	return id ~= nil and s ~= nil and type(s.done) == "table" and s.done[id] ~= nil
end

-- is this chapter open for this save? q = p.quest (main quest index `step`, `pro` = still in the prologue)
function C.CanUnlock(ch, p)
	if not (ch and p) or p.origin ~= ch.origin then
		return false
	end
	local u = ch.unlock or {}
	if u.level and (p.baseLevel or 1) < u.level then
		return false
	end
	local q = type(p.quest) == "table" and p.quest or {}
	if u.main then
		local st = Quests.ById[u.main]
		if q.pro or not st or (q.step or 1) < st.index then
			return false
		end
	end
	if u.after then
		local s = type(p.chapters) == "table" and p.chapters or {}
		if not (type(s.done) == "table" and s.done[u.after]) then
			return false
		end
	end
	return true
end

-- what the next locked chapter needs (Legends tab): text or nil
function C.NextLockedText(p, done, active) -- 0.1.302: `active` (optional) = open chapters, never "locked"
	for _, id in ipairs(C.Order) do
		local ch = C.Chapters[id]
		if ch.origin == p.origin and not done[id] and not (active and active[id]) then
			local u = ch.unlock or {}
			local parts = {}
			if u.after and not done[u.after] then
				table.insert(parts, "finish chapter " .. (ch.n - 1))
			end
			if u.main then
				table.insert(parts, "reach Marmalade in the main story")
			end
			if u.level then
				table.insert(parts, "Lv " .. u.level)
			end
			return "Chapter " .. ch.n .. ": " .. ch.name .. " opens at " .. table.concat(parts, " + ")
		end
	end
	return nil
end

-- the engine's book (LegendService.Apply / DeliverGoals take one)
C.Book = { order = C.Order, defs = C.Chapters }

-- self-test (runs wherever this is required)
for _, o in ipairs(Origins.Order or {}) do
	assert(C.Chapters["Ch2_" .. o] and C.Chapters["Ch3_" .. o], "OriginChapters: " .. o .. " needs chapters 2 and 3")
end
for id, ch in pairs(C.Chapters) do
	assert(Origins.List[ch.origin], "OriginChapters " .. id .. ": unknown origin")
	assert(ch.name and ch.intro and (ch.n == 2 or ch.n == 3) and #ch.steps > 0, "OriginChapters " .. id .. ": incomplete")
	assert(not ch.trigger, "OriginChapters " .. id .. ": chapters unlock by `unlock`, not a trigger")
	local u = ch.unlock or {}
	assert(u.main == nil or Quests.ById[u.main], "OriginChapters " .. id .. ": unknown main step " .. tostring(u.main))
	assert(u.after == nil or (C.Chapters[u.after] and C.Chapters[u.after].origin == ch.origin), "OriginChapters " .. id .. ": bad `after`")
	for i, st in ipairs(ch.steps) do
		assert(st.text and (st.goal or st.choice) and not (st.goal and st.choice), "OriginChapters " .. id .. ": step " .. i .. " needs a goal or a choice")
		if st.goal then
			Legends.CheckCond(id, st.goal, true)
		end
		for _, c in ipairs(st.choice or {}) do
			assert(ch.endings[c.ending], "OriginChapters " .. id .. ": choice to a missing ending " .. tostring(c.ending))
		end
		if i == #ch.steps and st.goal then
			assert(ch.endings[st.ending or "done"], "OriginChapters " .. id .. ": last goal step needs an ending")
		end
		assert(st.done == nil or (type(st.done[1]) == "string" and type(st.done[2]) == "table"), "OriginChapters " .. id .. ": step " .. i .. " `done` = { speaker, { lines } }")
	end
	for eid, e in pairs(ch.endings) do
		assert(e.title == nil or Titles.ById[e.title], "OriginChapters " .. id .. "." .. eid .. ": unknown title " .. tostring(e.title))
	end
end

return C
