# Story Bible: LarpTales: Voxel Seas, East Blue Saga (living document)

> Owner: Treezaa2. Kept by the story / direction consultant session. Started 19 Dec 2026 on 0.1.475-remake.
> This file is the ONE place that says what the story IS. Plan-*.md files say how systems work; when they disagree
> with this file about plot, characters or names, this file wins until the owner says otherwise.
> Sources it was built from: CLAUDE.md (IP rule + owner decisions), docs/Plan-Remake.md, Plan-Origins-v2.md,
> Plan-OriginCutscenes.md, Plan-Legends.md, Plan-Story-Names.md, Plan-FirstSea.md, Plan-Council.md, Version-Notes.md
> (Remake), and the data in src/shared/Config (Quests, OriginChapters, Origins, Cutscenes, Legends, Islands, Monsters,
> Factions, Council, SecretBosses, StoryNames, BossNames).

---

## 0. Name rules (read before writing any line)

| Kind of name | Rule (owner, 11 Dec 2026 unless noted) | Where it lives |
|---|---|---|
| Islands, seas, world landmarks | **Source-story names on screen** (Dawn Island, Shells Town, ... Red Line, Grand Line, Calm Belt). Ids stay ours. | `Config/StoryNames` S.Islands / S.World / S.Phrases |
| Devil Fruits, fruit moves, sword styles, sword grades, famed swords, Haki | Source-story names on screen (Gomu Gomu, Hiken, Santoryu, Wado Ichimonji, Haki ...) | `Config/StoryNames` |
| Monsters + bosses | **Never** the exact source name. Near-sound or trait name (Don Kriex, Captain Kurou, Commodore Smokar, Hawk Eye) or our own (Ragmaw, Sawtooth). Looks may resemble the source. | `Config/Monsters`, `BossNames`, `StoryNames.S.Monsters` |
| NPCs, factions, Origins, items, quests, story beats | **Ours only.** No source NPC names, no source plot beats copied. | everywhere |
| Allowed source terms (owner exceptions) | World Government, Paramecia / Logia / Zoan, Gear 2-5, Gomu move names, Soru, Hiken, "East Blue Saga" | CLAUDE.md |
| Rollback | `StoryNames.S.On = false` puts every display string back to ours. Write new text with OUR names (Daybreak, Conch Bay, Cursed Fruit, Toki); the phrase table converts it. | |

Writing rule that follows: **the setting may echo the source, the story must not.** Our plot, our NPCs, our
mysteries. A beat that only makes sense if you know the manga (a straw hat, a promise to a dead childhood rival,
a hand-shaped scar handed down) is a copy: rewrite it.

---

## 1. Premise and player fantasy

**One line:** You are a nobody the sea spat out, and by the end of the first sea every faction knows your face.

- **World:** a sea of small, colourful voxel islands ruled from far above by the **World Government**, policed by
  the **Marines (Navy)**, raided by pirate crews, and fed on by Sea Kings in the **Calm Belt**. A wall of red rock,
  the **Red Line**, closes the first sea in the west; water climbs it at **Reverse Mountain**, the only road into the
  **Grand Line**.
- **The first sea (East Blue in player text):** the "easy" sea. Every island has one bully who thinks he owns it.
  The player's arc across it is: survive -> pick a flag -> beat the bully of each island -> earn the right to climb.
- **The fantasy we sell:** freedom of role (pirate, Marine, hunter, outlaw, scholar), crew + ship of your own,
  a Devil Fruit as a rare lottery, and bosses that feel like manga chapters (intro card, phase lines, a finisher).
- **Tone:** adventure-comedy with a sincere core. Villains are loud and petty; the townsfolk they squeeze are
  sympathetic; the real threat (who erases history, who sells whom) is quiet and stays mostly off screen in sea 1.
- **Audience:** Roblox, so 9-15 is the core. Death is "down / defeated / arrested", never gore. Keep it that way in
  text even where the systems are rough (see sec 8, risk R4).

---

## 2. Map of the first sea (as built, 0.1.475)

| Id | On screen | Role | Level band | Guide NPC |
|---|---|---|---|---|
| Daybreak | **Dawn Island** (Windmill Village) | hub start, Castaway spawn, tutorial | 1-12 | Rowan |
| ConchBay | **Shells Town** (Garrison Harbor) | corrupt Marine outpost | 10-22 | Lieutenant Pell |
| Marmalade | **Orange Town** (Town of Empty Streets) | town occupied by a circus pirate gang | 20-32 | Mayor Biscuit |
| Honeyslope | **Syrup Village** (Village of the Long Slope) | manor village, night-cat pirates, a hidden schemer | 30-42 | Nanny Clove |
| Barracuda | **Baratie** (The Floating Restaurant) | sea restaurant under armada siege | 40-52 | Head Chef Gusto |
| Mikan | **Conomi Islands** (Tangerine Groves & Sawtooth Park) | villagers taxed by a sharkfolk overlord | 50-62 | Granny Rind |
| Epilogue | **Loguetown** (Town of Beginnings and Endings) | last port, Marine stronghold, execution stage | 60-72 | Harbor Master Vane |
| BastionRock | Bastion Rock (Navy Branch 167) | Marine Cadet home, Marine base | 1-8 | Instructor Halyard |
| SmugglersHollow | Smuggler's Hollow (Hunters' Den) | Bounty Hunter home, wanted wall | 1-8 | Old Gaff |
| ShackleReef | **Rumhold** (Pirate Haven) + Shackle Reef wreck | Outlaw home, Black Market, pirate town | 1-8 | Rattle Jack (Chief Harrow Brine rules) |
| InkwellIsle | **Ohara** (Scholars' Library) | Relic Seeker home, raided archive | 1-8 | Professor Quill |
| Whetstone | **Shimotsuki Village** (Sword Dojo) | side island: 2- and 3-sword styles, Master Ironreed | 15-38 | (dojo) |
| forts | Fort Driftwood / Tidebreak / Gullwatch | sea forts between islands, crew war | - | - |
| (wall) | Red Line + Reverse Mountain | gate to sea 2 (Lv 70 + Trials) | 70 | - |
| (belt) | Calm Belt | dead calm, Sea Kings (Leviathan, Bramblejaw, Lanternmaw) | 64-99 | - |

Level cap of sea 1: 70 (`GameConfig.MaxBaseLevel`).

---

## 3. Powers and factions

| Power | Wants | Face in sea 1 | Player relation |
|---|---|---|---|
| **World Government** | Control the past: tide-script history must not exist. | Never seen. Sealed orders, Navy raiders without flags (Inkwell raid). | The saga's hidden antagonist (sec 6). |
| **Marines / Navy** | Order; honest officers mean it, many don't. | Branch 167 (Halyard, honest), Shells Town garrison (rogue: Axe-Arm Captain, Ensign Velour), Fort Gullwatch (Commodore Brasswell, sells Navy powder), Loguetown (Commodore Smokar, hard but straight). | Joinable (Marine Cadet, Castaway "navy" letter, Registrar). Rank titles, salary, seastone arrests. |
| **Pirates & Outlaws** | Freedom, loot, a name. | Petty island tyrants (Confetti, Kurou, Kriex, Sawtooth) and Rumhold's free town under Chief Harrow Brine. | Joinable (Outlaw, Castaway "pirate" letter). Bounty, Black Market, Echo Conch Haven line. |
| **Townsfolk** | To be left alone. | Every island's guide + shops. | Standing changes prices; Hated = shops refuse (Black Market still sells, 0.1.465). |
| **Hunters' guild** | Money; secretly, a black ledger selling hunters to "the other side". | Old Gaff (honest), Old Varn (guild chief, traitor). | Bounty Hunter Origin + Bounty Board for everyone. |
| **Sea Kings** | Nothing. Hunger. | Bay Serpent (Dawn Island sea), Bramblejaw, Lanternmaw, Leviathan (Calm Belt). | Sea boss fights; the Calm Belt is the "you are not ready" wall. |
| **The Tidecrown Sovereign + The Elder Tides** | (meta) The owner's live-ops persona and the friend council. | Unmasking ceremony, eclipse, world events, the Red Line ward ("The Wall does not permit you."). | Keep as LIVE-OPS mythology, not canon plot (risk R3). |

Faction standing system: `Config/Factions` (Marine / Pirate / Town, -100..100, Hated..Honored).

---

## 4. The East Blue Saga, arc by arc

Current shape of every island chapter in `Config/Quests` Q.Main: **talk to the guide -> kill 2-4 grunt packs -> one
system lesson -> defeat the island boss -> "Reach the next island"**. The boss step came with G1 (0.1.477); it hands
over a Sea Chart Piece and a Sealed Order (sec 6). Each row below
gives what exists, then the dramatic beat the arc should carry (the "spine" column is the recommendation, sec 9).

| # | Arc (island) | Bully / boss (Lv) | Grunts | What the chain does now | Arc beat it should land | Spine clue (proposed) |
|---|---|---|---|---|---|---|
| 0 | Origin prologue (home island) | Origin mini boss Lv 5 (Squall / Nibbs / Grimbolt / Old Mott) | island mobs | 7 training steps + mini boss + buy a Dinghy + sail to Dawn Island | "Who you are" | Origin hook (sec 5) |
| 1 | **Dawn Island** | Bandit Chief Ragmaw (10, mini), Bay Serpent (12, first-sail sea event) | monkeys, tigers, boars, mountain bandits | Rowan's tutorial (T01-T10S), Echo Conch, sail | Leaving home; Rowan as the mentor who stays behind | Rowan gives the Echo Conch: he will call at every arc's end |
| 2 | **Shells Town** | Axe-Arm Captain (22); Ensign Velour (16, mini) | rogue recruits, guard wolves, riflemen | Pell's chores: recruits, hire crew, wolves, sink a ship, riflemen | The law can be the bully. First crew member. | Velour's ledger: Navy powder sold out of the outpost (links Brasswell) |
| 3 | **Orange Town** | Captain Confetti (32) in the Big Top; Ringmaster (30), Beast Tamer Bristle (26, mini) | clown grunts, acrobats, lions | Mayor Biscuit: grunts, refine, acrobats, lions | Courage of small people: the mayor stands up | Confetti boasts he was paid to "keep the Marines busy" |
| 4 | **Syrup Village** | Captain Kurou (42) | night-cat pirates, hypno thugs, claw cats | Nanny Clove: cats, thugs, claw cats | Betrayal by the trusted. Do NOT use the source's "the butler is the pirate captain" reveal; our own twist already exists: Nanny Clove is an ex-pirate (Legend "Nanny Clove's Secret") | Kurou's plan book names a buyer above both flags |
| 5 | **Baratie** | Don Kriex (52, sea), Hawk Eye (65, secret night duel) | armada raiders, starved pirates, armored gunners | Chef Gusto: raiders, starved, sink 3 ships | Pride vs hunger; the strongest swordsman passes by | Kriex's armada guns carry Brasswell's powder (Marine Ch3 already uses this) |
| 6 | **Conomi Islands** | Sawtooth (62); Depths Warden (58, dungeon) | sharkfolk, sawfolk, octofolk | Granny Rind: three packs | A village that has paid too long; tears into anger | Sawtooth's tax rolls go to a Marine who looks away |
| 7 | **Loguetown** | Commodore Smokar (72) | bounty hunters, Marine elites, mist soldiers | Vane: three packs, then E05 Trials board (5-6 trials + Lv 70) | The end of the beginning: the law at its best stands in your way | Finale on the execution stage (sec 9, step 3) |
| 8 | **Red Line / Reverse Mountain** | (gate) | - | Lv 70 + Trials open the climb | Leaving the easy sea | Sea 2 hook |

Side island **Shimotsuki Village**: sword dojo; Master Ironreed tests (Lv 20 / 38) unlock Nitoryu / Santoryu.
No story chapter (gap G6).

**Trials of the Wild Current** (E05 board, Plan-Origins-v2 1.1): Iron Tide (2 bosses Lv 50+), Storm Breaker (Smokar),
Legends of the Sea (8 Legends), Sea Lord's Toll (5 Sea Events), Hunter's Mark (bounties / hunts), Origin's Call
(your Origin chapter 3). This is the Lv 50-70 bridge; it is a SYSTEMS board, not a story beat.

---

## 5. The five Origins

Every Origin: chapter 1 = home-island prologue + intro cutscene (`Config/Cutscenes`, voiced), chapter 1b at Lv 10
"back home", chapter 2 at Lv 12 after reaching Orange Town, chapter 3 at Lv 45 (= trial Origin's Call). Data:
`Config/Quests` Q.Prologue, `Config/OriginChapters`.

| Origin | Tagline (cutscene card) | Home | Mentor | Hook | Ch 1b | Ch 2 | Ch 3 (climax) | Thread left open |
|---|---|---|---|---|---|---|---|---|
| **Castaway** | "Nobody knows where you came from. Not even you." | Dawn Island | Rowan | Washed up with a shell necklace. | The Wreck on the Rocks: a blanket with your shell crest | Which Flag?: Saltjaw the Wrecker, choose Navy / pirate / own course (3 endings) | The Ship That Left You: ghost ship in the Calm Belt at night, Captain Hollowmere ("I left you to save my crew from the World Government's hunters") | Whose crew was it? Why did the WG hunt them? |
| **Marine Cadet** | "Order is a promise. Keep it." | Bastion Rock (Branch 167) | Instructor Halyard | Last day at the academy. | Last Day at the Academy: passing-out drill | The Promotion Exam: defend a convoy/town + arrest 'Gullet' Jim | Rot in the Ranks: arrest Commodore Brasswell (Fort Gullwatch), "Look all the way up." | Who is above Brasswell? |
| **Bounty Hunter** | "Every face on the wall has a price." | Smuggler's Hollow | Old Gaff | First poster, too green for it. | The First Poster: a ledger page pricing hunters | A Name Worth Hunting: Rook of the Red Ledger (via Rumhold, Shimotsuki) | The Black Ledger: duel Old Varn, burn or keep the ledger (2 endings) | Who bought the hunters Varn sold? |
| **Outlaw** | "The law threw away the key. You found it." | Rumhold / Shackle Reef | Rattle Jack, Chief Harrow Brine | Walked out of a wrecked prison hulk. | Welcome to Rumhold: free the runaways, Black Market opens | Three Jobs for Rumhold: sea event, Shells Town brig, Turnkey Brask -> Echo Conch Haven line | Rumhold Sold: Quartermaster Silt sold the reef chart to the Armada | Rumhold vs Marines war (planned in Plan-Origins-v2, not built) |
| **Relic Seeker** | "The sea remembers what people forget." | Ohara (Inkwell) | Professor Quill, the Librarian | Navy raid on WG orders took the archive. HUNTED by Marines on sight. | The Overdue Book: torn pages, ruins share the hand | Under Daybreak: Moss-Backed Guardian, tablet with a seal above the Navy | The Vault on the Old Map: 3 marks (Baratie, Conomi, Loguetown), Ink Sentinel | What does the tide-script say? |

**What the five share (already in the data, nobody has named it yet):** every Origin's chapter 3 ends on someone above
the Navy and above the pirates. Hollowmere fled the WG's hunters; Brasswell says "look all the way up"; Varn sold
hunters "to the other side"; Silt sold to the Armada, which buys Navy powder; Quill's tablet carries a seal older
than the Navy. That is the saga spine (sec 6) waiting to be used.

---

## 6. Canon mysteries (the spine)

Write all future clues toward ONE question, so the five Origins and the main chain meet at Loguetown:

> **"What did the tide-script record, and why does the World Government buy silence in every port of the first sea?"**

Our own lore (not the source's): long ago the islands were mapped and named in **tide-script**, a writing that marks
currents, not words ("That mark is a tide, not a word"). Read whole, the old charts show sea roads the World
Government does not control. So it erases them: it burns archives (Ohara), pays corrupt officers to look away
(Brasswell, Shells Town), funds pirate tyrants who keep islands too scared to sail (Confetti, Kurou, Kriex, Sawtooth
"taxes"), and hunts crews that carry the charts (Hollowmere's crew, the Castaway's family: the shell crest is a
tide-script chartmaker's mark).

Rules for using it:
- Sea 1 never reveals the answer. It shows that the same hand pays everyone. Sea 2 starts to read the charts.
- The WG has no face in sea 1. Its voice is orders, seals and money. (A face comes with sea 2.)
- Do not borrow the source's "erased century" / ancient-weapon plot shape: our secret is a MAP (sea roads), which
  also gives sea 2 gameplay (Tide Needle routes, hidden islands).

The WG's mark in sea 1 (approved 19 Dec 2026): **Sealed Orders**. They carry no signature, only a wax **ring seal with
three waves** inside. Every arc boss carries one; the sixth holds your mentor at Loguetown (in game since 0.1.478:
E06-E09, the Commodore reads it after a fair fight and frees them himself; Quests -> Story lists all six). Never a crown, because the
Tidecrown Sovereign stays out of canon (R3).

The five arc orders (in game since 0.1.477, `Config/Quests` Q.SealedOrders; each opens the next island's first
dialog, then the guide reacts):

| Boss step | Order | Guide reaction (who) |
|---|---|---|
| C06B Axe-Arm Captain | Sell the outpost's spare powder to the bearer. Ask no names. Payment by gull. | Pell: no signature, a ring of wax with three waves; not the Marines |
| M05B Captain Confetti | Keep the town in its tent and the Marines busy chasing clowns. No ship leaves Marmalade. | Biscuit: he was PAID to scare us |
| H04B Silent Claw Captain | Buy the hill, buy the harbor. Old charts found in the manor go to the bearer, unread. | Clove: saw that seal on a ship long ago ("not yet": a future hook) |
| B04B Don Kriex | Powder for the Armada, paid in full. In return, sink any ship that carries tide-script charts. | Gusto: who pays a warlord to drown MAPS? |
| K04B Sawtooth | The grove tax goes to the bearer each month. The patrol has been paid to look the other way. | Rind: five islands, one seal; somebody is buying this whole sea |

Smaller canon facts already established:
- Rowan pulled the Castaway out of the surf by the lighthouse rocks; 30 years at sea.
- Branch 167 is honest at the top (Halyard); Shells Town's garrison is rogue (`Factions.Rogue`).
- Rumhold takes "anyone the law won't". Its flag is its own.
- The Echo Conch = a chatter crab in a conch shell; Haven line = Black Market by gull.
- Hawk Eye only comes at night to the Baratie pier, to a three-sword user Lv 45+.

---

## 7. Villains and bosses

| Name on screen | Id | Lv | Where | Role in the story |
|---|---|---|---|---|
| Squall the Gull Boss / Wharf King Nibbs / Warden Grimbolt / Old Mott the Digger | GullBoss / WharfKing / HulkWarden / TombDigger | 5 | Origin islands | Final test of each prologue |
| Bandit Chief Ragmaw | BanditChief | 10 | Dawn Island, Bandit Hill | First real bully; on the Bounty Hunter's first poster |
| Bay Serpent | BaySerpent | 12 | sea off Dawn Island | "The sea is bigger than you" (first-sail event) |
| Pampered Ensign Velour | SpoiledEnsign | 16 | Shells Town | Spoiled officer's son; the ledger (Legend) |
| Master Ironreed | IronreedTwin / IronreedPhantom | 20 / 38 | Shimotsuki | Teacher, not villain: sword trials |
| Axe-Arm Captain | AxeCaptain | 22 | Shells Town | Corrupt garrison chief; rematch Legend |
| Beast Tamer Bristle / Circus Ringmaster | BeastTamer / RingMaster | 26 / 30 | Orange Town | Confetti's lieutenants |
| Captain Confetti | CaptainConfetti | 32 | Orange Town Big Top | Showman tyrant; splits apart |
| Captain Kurou | SilentClaw | 42 | Syrup Village | Patient schemer hiding in plain sight |
| Don Kriex | ArmadaAdmiral | 52 | sea at Baratie | Armada warlord, pride over sense |
| Depths Warden | DepthsWarden | 58 | Conomi dungeon | Sawtooth's enforcer |
| Sawtooth | SawtoothOverlord | 62 | Conomi palace | Overlord who taxes a village |
| Bramblejaw / Lanternmaw | BeastBramblejaw / BeastLanternmaw | 64 / 70 | sea | Sea Kings; endgame sea hunts |
| Hawk Eye | PeerlessHawk | 65 | Baratie pier, night, secret | The ceiling: the strongest swordsman tests you, then leaves |
| Commodore Smokar | MistCommodore | 72 | Loguetown | The honest wall: final boss of the saga |
| Leviathan | Leviathan | 99 | Calm Belt | "Not yet" |
| Origin secrets: Saltjaw, 'Gullet' Jim, Rook of the Red Ledger, Turnkey Brask, Moss-Backed Guardian (Lv 12-20); Captain Hollowmere, Commodore Brasswell, Old Varn, Quartermaster Silt, Ink Sentinel (Lv 50-60) | (secret on a base mob) | | chapter steps | Each Origin's personal villains |

Since 0.1.477 (G1) the five arc bosses Axe-Arm Captain, Captain Confetti, Silent Claw Captain, Don Kriex and Sawtooth
are main-chain steps ("Defeat <boss>", party damage counts) and each carries a Sealed Order (sec 6).

The finale captives (0.1.478, Config/Quests Q.Mentors; each player sees only their own, in Seastone cuffs on the
platform of the Commodore's square, freed in E09):

| Origin | Mentor | Held for | Freed line |
|---|---|---|---|
| Castaway | Rowan | sailed all night to find you, walked into the Commodore's men | "Told you I'd catch up. ...Fine. You caught up to me." |
| Marine Cadet | Instructor Halyard | asking too many questions about missing powder | "Late again, cadet. ...This once, I'll allow it." |
| Bounty Hunter | Old Gaff | "selling names to the wrong side" (he never sold yours) | "Never sold your name, kid. Not for any price. Now let's go." |
| Outlaw | Rattle Jack | caught on the docks with a Rumhold mark | "Knew you'd come. Rumhold looks after its own." |
| Relic Seeker | Professor Quill | the tide-script pages he carries | "The pages are safe, and so am I. Thank you, my friend." |

Role rule for new bosses: every island boss must have (1) a petty want, (2) a victim the player met first, (3) one
line that shows his link to the spine. Bosses who are walls, not villains (Hawk Eye, Smokar, Ironreed) speak with
respect.

---

## 8. Risks the director must watch

| # | Risk | Why it matters | Advice |
|---|---|---|---|
| R1 | IP: islands + fruits + moves + swords carry source names; boss LOOKS resemble the source. | Takedown risk grows with visibility (front page, ads). | Keep the rollback table honest: every NEW string written with our names so `S.On = false` still works. Never copy plot beats (sec 0). |
| R2 | Scope: 5 Origins x 3 chapters + 44 Legends + 7 arcs is already a lot of text to keep true. | Contradictions creep in (see G4). | Every new story line goes through this file first. |
| R3 | The Sovereign as "hidden ruler above everyone" reads close to the source's secret king. | IP + it makes the owner's live-ops avatar part of canon he must then explain. | Keep the Tidecrown Sovereign as live-ops myth (eclipses, events, the Wall's ward). Do not write him into quest text as the WG's master. |
| R4 | Audience: execution sets include "a shot in the face" and punches to the face (`Config/Executions`). | Roblox maturity questionnaire + parents; a story about saving villages sits badly with it. | Text never says "execute"; use "finish" / "defeat". Ask the owner to have the combat lane soften Shoot/Fists sets (cut away before contact). |
| R5 | Main chain is kill-count chores. | Players skip dialog; the saga is forgettable; retention dies at Lv 20-40. | Sec 9 steps 1-2. |

---

## 9. Open threads and gaps (found 19 Dec 2026)

**Status (19 Dec 2026): the owner approved G1, G2 and G4 (the coordinator calls G4 "G3 naming debt"). Briefs were sent
to the build lanes. They live in `side-session-notes/local_25e1b22f-.../story-gaps/`:**
- **G4 naming -> lane story-names** (`Brief-A-naming.md`):
  - Rumhold's chief becomes **Chief Harrow Brine**.
  - `{ "Azure East", "East Blue" }` is added to the StoryNames phrases, and the hard-coded strings use `SagaName` /
    `StoryNames.Text`.
  - Player text says **Marines** / Marine, never "Navy".
- **G1 + G2 -> lane starter-quests** (`Brief-B-boss-climax-finale.md`):
  - Phase 1 (G1) adds a "Defeat <boss>" step plus a Sea Chart Piece per arc: Axe-Arm Captain, Confetti, Silent Claw,
    Don Kriex, Sawtooth. It also adds a Sealed Order clue line per boss (a wax **ring seal with three waves**, the WG's
    faceless mark, never a crown), with a save v6 migration by step id.
  - Phase 2 (G2) adds a Sealed Orders list and the Loguetown finale E06-E09 after the Trials:
    1. Vane's notice.
    2. Clear the Mist Soldiers.
    3. Beat the Mist Commodore.
    4. Free your Origin mentor on the platform: Rowan / Halyard / Old Gaff / Rattle Jack / Quill.
  - In the finale the Commodore reads the order and says "Climb, then. Find out who signs these." The player gets the
    First Sea Chart and the title "Breaker of Seals". The Red Line gate stays on E05.
- Mark each one "done in 0.1.N" here when its lane ships.

| # | Gap | Evidence | Size |
|---|---|---|---|
| **G1** (done in 0.1.477) | **No arc has a climax.** The island boss is never a step of the main chain; each chapter ends with "Reach <next island>". Bosses are optional farm targets. | `Config/Quests` Q.Main: C01-C07, M01-M06, H01-H05, B01-B05, K01-K05, E01-E05 have no boss kill | high |
| **G2** (done in 0.1.478) | **No saga spine in the main chain.** The WG / tide-script / shell crest / ledger / powder threads live only in Origin chapters; a player who skips them sees no mystery. Loguetown's end is a level gate (Trials + Lv 70), not a story event. | sec 5, sec 6 | high |
| **G3** | Villains are never introduced before you reach them (no posters, rumours, ambushes, cutaways). | guide dialogs name them once, in the first step | medium |
| **G4** | **Done in 0.1.476** (Brief A: Chief Harrow Brine, East Blue via StoryNames, Marines everywhere). Naming debt: two "Vane"s (Harbor Master Vane on Loguetown, Chief Harrow Vane on Rumhold; Castaway Ch3 ends at the first); "Azure East" still in player text (Quests tab header, quest-complete toast, achievements, Rowan's T01) while the saga is "East Blue Saga"; "Navy" and "Marines" both used. | Quest.lua:249, Panels.lua:6157, Achievements.lua, Quests T01 | small |
| **G5** | Origin threads are not paid off: Castaway's crew and crest, the Outlaw's Rumhold-vs-Marines war, Brasswell's "look up" all stop at ch 3. Notes also list no ghost ship model, no sea-2 chart, no secret sea-1 boss for these threads. | OriginChapters, Version-Notes (Legends batch notes) | medium |
| **G6** | Shimotsuki Village has a dojo and trials but no story; it cannot reach Trusted affinity. | Version-Notes (Finishers: "Whetstone has no main story") | small |
| **G7** | The first sea has no recurring rival or crew companion with a voice. Rowan stays on Dawn Island; guides are one-island people. | Q.Guide | medium |
| **G8** | No sea-2 hook: what is waiting past Reverse Mountain is not promised anywhere in text. | E05 dialog | small |

---

## 10. Recommended next story steps (in order)

1. **Boss climax per arc (G1).** Add one step before each "Reach <next island>": "Defeat <boss>" (DMG share counts,
   so parties help), with a 2-line guide reaction after it. Reward = a **Sea Chart piece** (6 pieces: Shells Town ..
   Conomi + the Bay Serpent) that the E05 board shows; the Red Line climb wants them. Data-only in Config/Quests +
   one QuestService save-version bump (steps inserted, like v3/v4). Small, biggest payoff.
2. **Spine clue per boss (G2, G3).** One "boss drops a document" line per arc (column "Spine clue" in sec 4), read
   in the defeat dialog. Same item type each time ("Sealed Order"), collected in the Quests window = the player SEES
   the pattern build. Data + one item.
3. **Loguetown finale (G2).** Replace "Trials + Lv 70" as the END with a story event once Trials are done: Smokar
   puts a friendly NPC the player knows on the execution stage (Rowan for Castaways, Halyard for Cadets, Old Gaff,
   Rattle Jack, Quill: by Origin) on a sealed order; the player breaks it up, beats Smokar, and Smokar, an honest man,
   reads the sealed order and lets the player go: "Climb, then. Find out who signs these." Kid-safe: arrest and
   rescue, nobody dies. Reuses the existing stage, BossCine and Origin dialog switches.
4. **Rowan's Echo Conch calls (G7).** At each arc end Rowan rings (the conch already exists): 1-2 lines, a joke and a
   hint at the spine. Cheapest way to give the saga a recurring voice.
5. **Fix naming debt (G4).** Rename Rumhold's chief (proposal: **Chief Harrow Brine**); add `{ "Azure East", "East Blue" }`
   to StoryNames phrases and route the two hard-coded strings through `GameConfig.SagaName`; pick "Marines" for
   player text, "Navy" only inside the Marines' own lines.
6. **Shimotsuki chapter (G6).** 4-step side story: a rival student who left Ironreed for Rook's Red Ledger (links the
   Bounty Hunter Ch 2); ends with Ironreed's trial. Our own plot, not the source's dojo story.
7. **Sea 2 promise (G8).** One last Loguetown line + a Reverse Mountain inscription in tide-script that only Relic
   Seekers can read in full ("The roads go on past the wall"). Teases the Tide Needle / hidden-island gameplay.
8. **Later:** Outlaw Ch 4 Rumhold defence (Plan-Origins-v2) as a server event; the Castaway ghost ship as a real
   model; a recurring rival crew (an NPC captain of the opposite flag who appears at 3 arcs).

Implementation briefs for any of these are written on request (owner approval first).

---

## 11. Style guide for lines

- English, short: a dialog line fits two lines of the box (~160 characters). Two lines per beat at most.
- One voice per NPC: Rowan = warm, salty, jokes; Pell = dry soldier; Biscuit = scared then brave; Clove = gentle,
  secretive; Gusto = loud chef metaphors; Rind = tired, sharp; Vane (Loguetown) = formal; Halyard = clipped orders;
  Gaff = cynical uncle; Rattle Jack = sly; Quill = excited professor.
- Villains boast; walls respect; victims are specific (a name, a lost thing), never "the people".
- No "kill", "execute", "blood" in player text. "Defeat", "bring down", "finish", "arrest".
- Write with OUR names (Daybreak, Conch Bay, Cursed Fruit, Toki); StoryNames converts them for display.
- Every new beat: say which Origin dialog variants it needs (`originDialog`).

## Change log

- 19 Dec 2026: first version (consultant session, 0.1.475-remake).
- 19 Dec 2026: the owner approved G1, G2 and G4 (naming). Build briefs were sent to lanes story-names and starter-quests
  (sec 9 status). New canon:
  - The Sealed Order ring seal (three waves).
  - The Rumhold chief is Chief Harrow Brine.
  - Player text uses "Marines" only.
  - The finale mentors are listed by Origin.
