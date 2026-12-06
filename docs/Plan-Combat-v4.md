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

## C3 done in 0.1.91-remake: boss move sets with frame data

`Config/BossMoves.lua` (data) + `Services/BossMoves.lua` (runner, required by MonsterService). Every ~7 s a land boss
picks a named move that fits the gap to its target (weights, per-move cooldown, never the same twice): it says the
move's name, holds still, its attack clip plays slowed so the strike frame lands on the hit, the ground telegraph and
the MobTell glint take the move's color, the star flashes 0.15 s before each hit. After the last hit the boss stays
OPEN for `recovery` s ("OPENING!"): hits fill its stance x2. A stagger cancels the rest of the move.

| Boss | Yellow (block / parry) | Red (guard break: parry or dodge) | Purple (dodge only) |
|---|---|---|---|
| Axe-Arm Captain | Axe Sweep (front, 0.7 s) | Leaping Cleave (jumps onto you; a parry REFLECTS 3% of its HP) | Iron Whirl (3 hits around it) |
| Silent Claw Captain | Cross Claw (0.55 s) | Silent Steps (crouch 1 s, then 3 dashes 0.55 s apart, each re-aimed: parry 1-2-3) | Shadow Ring |
| Iron Armada Admiral | Lance Thrust (30-stud line) | Bulwark Slam (reflect 2%) | Cannon Rain (24 radius) |
| Sawtooth Overlord | Saw Sweep | Reef Breaker (leap, reflect 3%) | Gnashing Spin (4 hits) |
| Mist Commodore | Mist Jab (0.5 s) | Fog Lunge (dash line) | Smoke Crush |

Captain Confetti keeps his Split-fruit specials, sea bosses theirs. A parry of a named move sends
`QuestService.Event(player, "ParryMove", moveId)` for the Unique Scenarios (U1) to listen to later.

## Proposal: signature skills for boss weapons (DONE 0.1.102, see Version-Notes) (6 Dec 2026, owner asked for a proposal first, GPO-style)

Each boss weapon puts 2 of its own skills into the Arts set (the rest stay the sword moves): skill 1 works when equipped,
skill 2 unlocks after 100 kills with that weapon (per item, like GPO weapon moves). Names are ours (no anime names).

| Weapon (boss) | Skill 1 | Skill 2 | Passive |
|---|---|---|---|
| Breakwater Axe (Axe-Arm Captain) | Iron Verdict: jump chop, ground crack in a line, big stance damage | Breakwater Whirl: 3-hit spin that pulls enemies in | heavy hits stagger |
| Jester's Carving Knife (Captain Confetti) | Knife Fan: throws 5 knives in a fan | Curtain Call: vanish in confetti, reappear behind the target and slash | crits +5% |
| Silent Claws (Silent Claw Captain) | Silent Steps: 3 blink dashes that slash everything on the way | Glasses Push: 0.4 s counter stance, a hit = slip behind and slash | dash i-frames +0.05 s |
| Armada Maul (Iron Armada Admiral) | Bulwark Slam: leap slam, shockwave knockdown | Iron Wall: raise the maul as a shield 2 s, blocks shots from the front and sends them back | posture cut |
| Shark Saw (Sawtooth Overlord) | Shark Dash: torpedo lunge through a line, x1.5 when you start in water | Gnashing Spin: 4-hit grinding spin, bleed | bleed on every 3rd hit |

## Next (needs owner's OK)

- (done in 0.1.92: Parry = Still-Hand Pocket Watch, Agile = Tumbler's Bell Anklet `dashCut`, Heavy = Anchorweight Bangle) **C2 accessories by play style**: Parry build (`parryAdd` +0.05 s, `parryHeal` HP per parry: both stats already
  work), Agile build (dash cooldown cut: new, needs the client dash too; `aspd`), Heavy build (`postureDmg` +25%:
  works). Needs the item list: which boss drops which accessory.
- (done in 0.1.91, see above) C3 boss move sets with frame data: each boss gets named moves (wind-up 0.5-1.2 s with its color, active 0.1-0.3 s,
  recovery 0.8-1.5 s), e.g. Axe-Arm Captain: yellow horizontal sweep, red leaping slam (a parry on impact reflects
  damage and counts toward its Unique Scenario); Silent Claw: red crouch, 3 quick dashes to parry 1-2-3 by sound.
- (done in 0.1.97) Armada Siege Maul has its own model (BladeModel form Maul), not the plain hammer.
- (done in 0.1.96) Hitbox view: Dev tab -> Hitboxes (Services/HitboxDebug): on every melee strike check the target's
  body box (yellow) + the attacker's reach ball (green hit / red miss); a monster strike = its box grown by its reach
  (orange) + the player's point.
- (done in 0.1.95) Monsters dodging players: field monsters Lv8+ (not bosses / giants) hop 7 studs back out of a
  light melee hit 12% of the time (elites 25%), "DODGE!", no damage; never a heavy hit, mid-swing or within 4 s.
