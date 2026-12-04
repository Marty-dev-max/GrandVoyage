# Talent v2 plan: Origin cards, Paths, unique icons (owner, 4 Dec 2026)

Owner: "rework Talents well: cards for each Origin, a LOT of data, a unique icon per talent that fits it (icons repeat
now), so players can build many paths, each with its own identity." Comes BEFORE the icon pass.

## What is wrong today

- 35 talents, all generic stat bumps (+HP%, +ATK%). Two players at Lv.40 hold almost the same cards.
- Icons: 35 talents share 14 icon names (dash, boots, armor, charm, ...), so the same picture repeats.
- The Origin you pick changes nothing on the Talent page.

## The new shape (about 160 talents)

| Group | Count | Who can roll it |
|---|---|---|
| Origin cards (5 Origins x 8) | 40 | only that Origin |
| Path cards (8 Paths x 10) | 80 | anyone who meets the stat need |
| Weapon Arts (7 weapons x 4) | 28 | needs that weapon equipped when offered, or its stat |
| Field Mastery cards (kept) | 12 | needs the Mastery level |

Rarity ladder: Common / Rare / Epic + a new **Legendary** tier = the **Keystone** of a Path or the **Oath** of an
Origin. It changes how you play, not just a number. Only 1 Oath and up to 2 Keystones can be held.

### Paths (build identity)

Each talent belongs to one Path (colour + emblem on its card). Holding more cards of one Path ranks it up:
rank 3 / 6 / 9 cards = a small Path bonus + the Keystone can now be offered. The Talent page shows your build as
Path bars ("Ironwall 6, Deadeye 3"). Offers lean toward the Paths you already chose: of the 3 cards, 1 comes from
your top Path, so a build can grow on purpose instead of by luck.

Q for owner: you removed gear set bonuses so gear mixes freely. Talent Path ranks are a softer version of that idea
(the bonus comes from your build, not a fixed set). Keep them, or no rank bonuses at all (Keystone needs only the count)?

| Path | Identity | Path bonus (3/6/9) | Keystone (Legendary) |
|---|---|---|---|
| Ironwall | tank: HP, block, posture | DEF +3/6/10% | **Living Fortress**: blocking reflects 20% of the blow |
| Quickstep | tempo: attack speed, dash, combos | ASPD +2/4/7% | **Flurry Engine**: every 5th hit in a combo strikes twice |
| Deadeye | precision: crit, HIT, ranged | Crit +2/4/7 | **Killshot**: crits on targets under 30% HP deal x2 |
| Bloodtide | damage over time: bleed, burn, poison | DoT +5/10/18% | **Open Veins**: bleeding foes take +12% from everything |
| Tidecaller | element + Fruit + SP | Element +3/6/10% | **Undertow**: every 4th skill costs no SP and hits +25% |
| Lifeline | sustain: heals, regen, food, second chances | Healing +5/10/18% | **Unbroken**: once per 120 s a lethal hit leaves 1 HP + 2 s guard |
| Seafarer | ships, cannons, sailing, crew | Ship HP +4/8/14% | **Admiral's Will**: your crew deal +25% and repair 30% faster |
| Fortune | loot, Doubloons, EXP, chests | Doubloons +4/8/14% | **Golden Wake**: kills have 5% to drop a bonus chest |

Every Path has 10 cards: 4 Common, 3 Rare, 2 Epic, 1 Legendary. Example Ironwall row: Thick Hide (Max HP +6%),
Shield Arm (blocked blows -20%), Rooted Stance (posture -25%), Bulwark Breath (stamina regen +20% while blocking),
Iron Jaw (stun time -20%), Anchor Feet (no knockback while blocking), Scarred Veteran (+1% DEF per 10% HP missing),
Wall of Oak (DEF +10% when 2+ enemies are near), Last Stand (+20% damage under 30% HP), Living Fortress (Keystone).
The other 7 Paths get their 10 the same way (full list goes in Config/Talents.lua, checked by an assert self-test).

### Origin cards (40, only for that Origin)

**Castaway** (survival, freedom, exploring):
Driftwood Paddler (swim speed +20%, swim stamina -25%) · Coconut Cracker (food heals +15%) · Sunbaked Skin (Max HP +5%,
fire damage taken -10%) · Beachcomber (chests +1 material 15%) · Wreck Survivor (sinking costs 50% less to repair) ·
Wild Forager (gathering +25%) · Stubborn Pulse (Epic: once per 180 s a lethal hit leaves 1 HP) ·
**Oath: Rising Tide** (ATK and DEF +1% per island discovered, max +15%).

**Marine Cadet** (discipline, defense, arrests):
Drill Hall (block stamina -15%) · Polished Boots (sprint stamina -10%) · Ration Pack (potions +10%) · Formation (DEF
+5% per party member near, max 3) · Arrest Warrant (+15% damage to players with a bounty) · Seastone Drill (Seastone
seal chance +10%) · Iron Discipline (Epic: posture -30%, block stamina -20%) · **Oath: Bastion Oath** (while
blocking, 15% of the blow goes back to the attacker).

**Bounty Hunter** (marks, bosses, the hunt):
Tracker's Pace (move speed +6% out of combat) · Head Count (boss Doubloons +6%) · Punching Up (+8% damage to monsters
above your level) · Marked Prey (first hit marks: +10% damage to it for 6 s) · Big Game Nerve (bosses +6% damage) ·
Snare Line (your hits slow bosses 10% for 2 s) · Trophy Wall (Epic: each boss kill ATK +1% for 10 min, max 5) ·
**Oath: Dead or Alive** (+30% damage to foes under 20% HP).

**Outlaw** (dirty tricks, humans, PvP):
Light Fingers (+10% Doubloons from humanoids) · Cheap Shot (+15% on your first hit on a target) · Hidden Shiv (Crit
+3) · Slippery (FLEE +6, dodge +0.05 s) · Dirty Fighting (fists and kicks cause a 3 s bleed) · Jailbreaker (stuns on
you -25%) · Price on My Head (Epic: ATK +1% per 10k bounty, max +12%) · **Oath: No Mercy** (+40% damage to downed,
fleeing or surrendering foes; robbing a surrendered monster drops twice).

**Relic Seeker** (lore, runes, ruins, chests):
Night Scholar (EXP +6%) · Rune Reader (Max SP +25) · Lockpick Kit (chests open 30% faster) · Ancient Script (element
damage +10%) · Treasure Sense (rare chest rolls +15%) · Ruin Walker (+15% damage in dungeons) · Inkwell Ward (Epic:
MDEF +12, element damage taken -12%) · **Oath: Echo of the Deep** (every 4th skill is free and hits +25%).

### Weapon Arts (28)

4 per weapon (Fists, Kicks, Katana, Baton, Musket, Hammer, Powders): 2 Rare + 1 Epic + 1 Legendary flourish, e.g.
Katana: Clean Draw (first slash after drawing +20%) · Wide Arc (slashes hit +1 stud wider) · Swallow Guard (Epic,
parry window +0.08 s with a sword) · One Breath Cut (Legendary: a heavy attack after a perfect parry crits).
Musket: Powder Measure (reload -10%) · Long Barrel (range +15%) · Ricochet (Epic: shots bounce to a 2nd foe at 50%) ·
Deadfall (Legendary: shots on stunned foes always crit).

## Icons + card faces (one per talent, never repeated)

- Every talent gets its own icon `tal_<Id>`: a 32-design / 64-px pixel picture drawn from a recipe of its own (the
  thing it is about: a coconut for Coconut Cracker, a cracked shield for Living Fortress), in the new higher-detail
  style of the icon pass. ~160 icons, generated by `tools/gen_talent_icons.py`, uploaded from the cloud.
- The card face (Talent page + level-up pick) = rendered art card like the monster cards: Path-coloured frame and
  emblem, rarity border (Legendary = animated foil), the big icon, name, text, requirement line.
- A self-test fails the build if two talents share an icon or a talent has none.

## New effect keys (code work)

Existing keys cover about 60% (hpPct, blockCut, crit, ...). New ones, each a small hook in CombatService /
PlayerService / ChestService: `firstHit`, `mark`, `execute`, `vsStronger`, `bleedOnHit`, `cheatDeath`,
`reflectBlock`, `stunCut`, `swimSpeed`, `islandStack`, `bountyAtk`, `freeEveryN`, `chestSpeed`, `chestRare`,
`dungeonDmg`, `fireRes` / `elemRes`, `trophyStack`, `twinHit`, `bonusChest`, `crewDmg`. About 20 hooks.

## Order of work

1. **T1 data + server** (one version): new Talents.lua (all ~160), Path ranks, Origin filter, offer weighting,
   Keystone / Oath limits, the 20 hooks, a migration that keeps every talent a player already holds (old ids map to
   their new Path cards).
2. **T2 icons**: gen_talent_icons.py (unique recipe per talent) + upload + self-test.
3. **T3 card faces + Talent page**: Path bars, filter by Path, rendered card art, level-up pick shows the cards.

## Questions for the owner

1. Path rank bonuses (3/6/9 cards): keep them, or no bonus (the count only unlocks the Keystone)?
2. Respec: allow a paid "Forget a Talent" (Doubloons, cost grows), or no respec at all?
3. Origin cards: only your Origin, or other Origins can get them rarely (e.g. 1 in 20 offers)?
4. Is ~160 the right size, or do you want even more (e.g. 15 per Path)?
