# Combat v4: skill, not dice (owner, 5 Dec 2026)

Owner: "a blow that lands should never say MISS: timing and resources instead of RNG (Block / Parry / Dodge, Posture,
color warnings), accessories by play style, Hitbox review, boss telegraphs".

## C1 done in 0.1.87-remake

| Rule | How |
|---|---|
| No random misses | `Formulas.HitChance` is no longer used (player -> monster, monster -> player, PvP). A blow misses only if it is DODGED (dash i-frames) or the target is OUT OF REACH on the strike frame (player melee: `hitLater` opts.reach = weapon range + 4.5; monster swings: `Reach.Gap <= attackRange + 3` in MonsterService). |
| HIT / FLEE stats | kept in the data, now: bonus HIT x 0.005 = stance damage to monsters (`d.postureDmg`), bonus FLEE x 0.002 s = longer dodge i-frames (`d.dodgeAdd`). Labels still say Hit / Flee (rename later if wanted). |
| Monster Stance (yellow bar under HP) | every hit fills it (5 + damage / max HP x 120, x attacker postureDmg), a parried blow +35, a riposte +40, heavy hits x1.6, bosses / elites x0.35; drains 18/s after 2 s. Full = STAGGERED 2 s (no moves, takes x1.25). `MS.AddStance`, `GameConfig.Stance`. |
| Player Posture (yellow, under stamina) | holding Block fills it by itself (7/s after 1 s), blocked blows fill more, it only drains once the guard is down; full = GUARD BREAK 2 s (was 1.2). |
| Parry whiff | a TAP of F (released < 0.35 s) that parried nothing = "WHIFF": no guard for 0.5 s. Holding F to block is never a whiff. |
| Parry window | 0.2 + 0.12 grace = 0.32 s (already in the 0.25-0.35 range the owner suggested for ping). |
| Riposte | a basic attack within 0.5 s (+0.15 ping) of a parry: x1.8, ignores DEF, breaks a raised guard, +40 stance, skips the combo end-lag ("RIPOSTE!"). |
| M1 finisher | already: 4-hit strings, the 4th knocks back with end-lag (`GameConfig.M1`, `WeaponInfo.M1`). |
| Color cues | YELLOW glint = plain boss / elite blow (block or parry). RED = guard break (MobTactics "break": holding block breaks at once, parry or dodge beats it, deep charge sound). PURPLE = every boss / elite special (charges, slams, sweeps, serpent bites): `unparryable`, block and parry do nothing, only a dodge or leaving the marked area. Ground telegraphs of those turn purple. A star flashes 0.15 s before the blow lands (the parry cue). |

## Hitbox review (the owner's example code)

Our hits do NOT use `.Touched` (that problem does not exist here). The client sends the target it clicked, the
server checks the reach to the target's BODY (`Reach.Gap`, bounding box, so huge bosses work), the attack speed, and
applies the hit on the clip's strike frame, now measuring the reach again at that moment. That is already the
"server-validated" design the example recommends.

The example code has problems if copied as is:
1. `part.Parent` misses parts inside accessories / sub-models (our voxel monsters and hats): a hit on those finds no Humanoid.
2. `Humanoid:TakeDamage` bypasses our monster HP (`mob.hp`), rewards, guard, stance, talents.
3. `IsParrying` as an attribute set by the client can be faked; our parry is a server-timed window.
4. A box built on the server at strike time uses the target's position as the SERVER sees it (ping behind), the same
   as our reach check, so it gains nothing for lag; it only adds swings that hit several enemies (we already cleave).
5. A new `OverlapParams` per swing, no debug view.
Verdict: keep our target + reach + strike-frame check. Worth taking from it: a debug view (red box / reach ring for
0.2 s on each swing) for testing, later.

## Next (needs owner's OK)

- **C2 accessories by play style**: Parry build (`parryAdd` +0.05 s, `parryHeal` HP per parry: both stats already
  work), Agile build (dash cooldown cut: new, needs the client dash too; `aspd`), Heavy build (`postureDmg` +25%:
  works). Needs the item list: which boss drops which accessory.
- **C3 boss move sets with frame data**: each boss gets named moves (wind-up 0.5-1.2 s with its color, active 0.1-0.3 s,
  recovery 0.8-1.5 s), e.g. Axe-Arm Captain: yellow horizontal sweep, red leaping slam (a parry on impact reflects
  damage and counts toward its Unique Scenario); Silent Claw: red crouch, 3 quick dashes to parry 1-2-3 by sound.
- Monsters dodging players (dash back) - not done.
