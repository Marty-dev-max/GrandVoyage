# Skill Tree page redesign (owner, 4 Dec 2026): plan for approval

Owner: "after Talents, do the Skill Tree page: a node graph with a core node in the middle, branches, small upgrade
nodes (stronger / faster / longer buffs) for each skill, for every weapon. Sword styles in Basic: press 3 + hold =
a wheel to pick how many swords. Rubber fruit: hold X = a mode wheel picked with the mouse."

## Today

- Skills window = one page "Skill Tree": tier tabs (Basic / Arts / Fruit / Toki / Job 2), a grid of skill tiles on the
  left, a detail card on the right, "Level up +1" spends a skill point (each level = +10% damage).
- Sword style (One Blade / Twin Blades / Phantom Edge) is changed only at the Sword Master window.
- Pump Up (Bounce fruit) is one on/off buff.

## The new page

```
            [Power II]     [Haste II]
                \             /
   [Power I] -- ( JAB RUSH core ) -- [Haste I]
                /      |      \
         [Reach]   [Linger]   [Finisher: "Rush ends in an uppercut"]
```

- Centre: the weapon (or fruit) emblem as the CORE node. Each skill of that tab is a big round node on a ring
  around the core, joined by lines (lit when learned).
- Each skill has 4 to 6 small upgrade nodes around it, bought with skill points, in two short branches:
  - **Power** I/II: damage +8% / +12%
  - **Haste** I/II: cooldown -8% / -12%, or SP cost -10%
  - **Reach** (melee range / area / projectile speed) or **Linger** (buff / DoT / stun lasts +20%) by skill kind
  - **Mod** (1 per skill, needs Power II or Haste II): a small change in how it plays, e.g. Jab Rush ends in an
    uppercut, Heavy Attack breaks guard, First Aid also cleanses a burn. Text only in the data; most reuse existing
    opts (knock, stun, dot, splash, slow) so they need almost no new combat code.
- Learning the skill itself (the big node) stays 1 point; the old "Lv 1..10" levels become these nodes (the
  points a player already spent come back as free points on first load, so nobody loses anything).
- Pan and zoom by drag / wheel; hover a node = its card (name, what it adds, cost); click = buy (confirm on mobile).
- Tabs stay: Basic, Arts (the equipped weapon type, every weapon type has its own tree), Fruit, Toki. The node data
  lives in a new `Config/SkillTree.lua` (per skill: list of nodes { id, kind, value, needs }), checked by a
  self-test (every skill has nodes, every `needs` exists, no cycles).

## Wheels (hold a key, aim with the mouse, release to pick)

- **Sword wheel** (Basic set, key 3 held 0.25 s, swordsmen only): 1 / 2 / 3 blades, only the styles you learned at
  the Sword Master are lit. Release on a slice = PlayerService "SwordStyle" { op = "use" } (already exists). A tap
  of 3 still does what it does today.
- **Bounce form wheel** (Fruit set, key X held, Bounce users): Normal / Pump Up / two new forms. Names must be our
  own (never another series' "Gear 2/3/4"): e.g. **Coil Form** (heavy, slow, huge reach fists) and
  **Balloon Form** (puff up: block projectiles, bounce enemies away). Pump Up keeps its numbers; the new forms
  are their own buffs with cooldowns. One shared radial wheel widget in UIKit (`UI.RadialWheel`) so later fruits
  can use it too. Mobile: hold the button, drag the thumb to a slice.

## Order of work

1. ST1: Config/SkillTree.lua (nodes for every current skill) + server (buy node, refund old levels, node bonuses
   applied where skill mult / cd / sp / range / duration are read in CombatService).
2. ST2: the node-graph page (UIKit drawing: nodes, lines, pan / zoom, hover card).
3. ST3: `UI.RadialWheel` + sword wheel.
4. ST4: Bounce Gear wheel: Base / Gear 2 (Pump Up) / Gear 3 / Gear 4 (0.1.85; own clips + VFX for Gear 3 / 4 later).

## Owner answers (4 Dec 2026)

1. Old skill levels: do not matter (the remake is fresh, one tester): they are refunded as points (0.1.84).
2. 4-6 upgrade nodes per skill for now. **Seas 2 and 3 add more nodes per skill** (extend SkillTree.NodesFor).
3. Bounce forms may be called **Gear** (Gear 2 = Pump Up, Gear 3, Gear 4; owner's call: other games use it).
4. Wheels: PC, mobile AND gamepad (0.1.85: hold 3 / hold the Gear key, long-press on touch, D-pad up / right).

## Questions for the owner (asked before the answers above)

1. Should old skill levels become free points to spend again, or should we map them onto Power nodes automatically?
2. Upgrade nodes per skill: is 4-6 right, or do you want a bigger tree per skill (10+)?
3. Bounce forms: OK with "Coil Form" and "Balloon Form", or do you have names / ideas for the forms?
4. Do the wheels also need a Gamepad / mobile layout now, or PC first?
