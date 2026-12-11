# Pets v3: ordinary animals, unique looks, mounts (plan, waiting for the owner's OK)

Owner request (11 Dec 2026): ordinary animals with a design of our own, in the feel of 3-stage starter lines but never a
copy of Pokemon / One Piece. Cat, Rabbit, Duck, Monkey, Parrot, Dragon, ordered by rarity. Dragon only from the
Golden Egg. Each has its own ability. Final forms: Parrot + Dragon = flying mounts, Duck + Monkey = ground mounts.
Random colour palette when obtained, player-chosen name, a real rig + animations per species and stage, visible
combat animations when the pet helps attack.

Mood references (owner's pictures, mood only): starter evolution lines (monkey, rabbit, cat, bird, serpent dragon),
a long sky-serpent legendary, a giant riding duck and riding parrots from a pirate manga, and our Egg Odds window.
Rule for this plan: **nothing is copied** (names, silhouettes, colour schemes, signature props). Every design below
starts from the real animal + a pirate-sea job, and lists what keeps it away from the reference.

Concept renders: one sheet per species (3 stages) in
`docs/screenshots/pets-v3-<Species>.png`, 5 random palettes of stage 2 in
`docs/screenshots/pets-v3-<Species>-palettes.png`, perch spots in `docs/screenshots/pets-v3-perch.png`. Built by `tools/blender/voxel_pets3.py`.

## 1. Roster

Rarity runs common to rare. Every species has 3 stages (Lv1, evolves at Lv15 and Lv35 as today). Pirate-sea "job"
gives each line its twist.

| # | Species (id) | Rarity | Stage 1 | Stage 2 | Stage 3 | Sea job / twist | Mount (stage 3) |
|---|---|---|---|---|---|---|---|
| 1 | Cat (`Cat`) | Common | **Bilgekit** | **Deckmouser** | **Rigging Lynx** | the ship's cat: rope collar + brass bell, rat catcher, lynx ear tufts and a knotted tail ring at the end | no |
| 2 | Rabbit (`Rabbit`) | Uncommon | **Dunebun** | **Tidehopper** | **Gale Hare** | the lookout hare: sailor-stripe collar, ears knotted with signal ribbon, long hind legs, a wind pennant | no |
| 3 | Duck (`Duck`) | Rare | **Puddlebill** | **Wakewader** | **Galleon Drake** | the harbour runner: cork life-ring, then a leather saddle with brass stirrups and a rudder-shaped tail | ground runner, can run on water |
| 4 | Monkey (`Monkey`) | Epic | **Powderpip** | **Fusehand** | **Kegback** | the powder monkey (real ship job: boys who carried gunpowder): powder pouch, then flask bandolier, then a big knuckle-walking ape with keg saddlebags | ground runner, big leap |
| 5 | Parrot (`Parrot`) | Legendary | **Squawklet** | **Chartwing** | **Compass Macaw** | the navigator's parrot: crest shaped like a compass rose, long tail feathers like ship pennants | flying mount |
| 6 | Dragon (`Dragon`) | Mythic (Golden Egg only) | **Saltling** | **Squallwyrm** | **Typhoon Sailwyrm** | the sea-storm dragon: dorsal fins built like battened junk sails, coral horns, whisker barbels, foam mane | flying mount (fastest) |

### How each one stays away from the references

| Species | Closest reference | What we do differently |
|---|---|---|
| Cat | grass-cat starter line (green, ends as a standing magician with a cape/mask) | stays a four-legged real cat at every stage; no mask, no cape, no flower; colours are real coat colours (ginger, tabby, black, calico...); props are rope, bell, ear tufts, tail ring |
| Rabbit | fire-rabbit starter line (white/red, hoodie scarf, ends as a standing football kicker) | four-legged hare that sits up, never a standing striker; no hood, no scarf, no fire, no ball; sailor-stripe collar + signal ribbons; attack is forepaw "boxing" like real hares, not kicks |
| Duck | the giant riding duck of the pirate manga (yellow-brown spot-billed duck, goggles, cap, water barrel) | one solid body colour (head included) from 8, never a fixed look: each duck rolls its own headgear / neckwear / face marking from our pirate-sea set (tricorn, knit beanie, bandana, brass diving goggles, captain's cap, sou'wester; scarf, shell necklace, rope collar), so no duck wears one signature outfit; no barrel; life-ring, leather saddle + rudder tail; it runs on water |
| Monkey | grass-monkey starter line (stick on the head, ends as a green gorilla with a tree-stump drum and leaf hair) | no stick, no drum, no leaves, never green by default (brown / gold / grey coats); powder-monkey props: pouch, flask bandolier, keg saddlebags; attack throws powder bombs |
| Parrot | music-note parrot line (note-shaped head, metronome) and the manga's giant coloured parrots | no note shapes or music theme; compass-rose crest and pennant tail; default palette teal + coral + cream (not the scarlet/blue/yellow macaw of the manga page); stage 1 is a fluffy chick that cannot fly |
| Dragon | sky-serpent legendary (green body, yellow ring markings, red-edged fins, specific crest) and the blue-white serpent dragon line (white ear wings, orb on the neck) | feel only: long coiling flyer. Default palette deep indigo + coral sails + pale gold belly; NO ring markings, no ear wings, no neck orb; the head has coral antlers + whiskers; fins are junk-ship sails with battens; stage 1 is a chubby four-legged hatchling with stub wings |

Names are ours (checked against the reference names; none share a root with them). Display names live in one
table (`Config/Pets` `stages`), ids stay `Cat`..`Dragon`.

## 2. Abilities (data in `Config/Pets`, no one-off code)

Every species keeps a passive bonus (the old `bonus` keys, one value per stage) and gains one ability described as
data: `ability = { kind = ..., values per stage }`. Pet attacks keep `Pets.AttackScale` and now use the Hitbox
archetypes (`Config/Hitboxes`): no radius ball around the pet.

| Species | Passive (st1 / st2 / st3) | Ability (kind) | Attack the player sees |
|---|---|---|---|
| Cat | Doubloons +5 / 10 / 16% | **Lucky Whiskers** (`lootRoll`): 4 / 7 / 10% chance a kill rolls its drops twice | pounce + claw swipe (MeleeBox) |
| Rabbit | FLEE +3 / 6 / 10 | **Fleet Foot** (`ownerSpeed`): owner walk speed +3 / 6 / 10% | forepaw boxing jab-jab (MeleeBox, 2 hits) |
| Duck | DEF +4 / 8 / 14% | **Down Coat** (`waterRun`, stage 3): the mount runs on the sea surface | bill peck + wing buffet with a small knockback (MeleeBox) |
| Monkey | ATK +4 / 8 / 13% | **Powder Toss** (`splash`): its hit is a thrown powder bomb, splash radius 5 / 7 / 9 | throw arc + burst (LinearProjectile, splash) |
| Parrot | CRIT +3 / 6 / 10 | **Lookout** (`chestPing`): every 20 s marks the nearest unopened chest within 80 / 120 / 160 studs | dive peck from above (LinearProjectile, firstHit) |
| Dragon | ATK +8 / 14 / 22% | **Squall Breath** (`breath`): every 8 s a breath line for 2x / 2.5x / 3x a normal pet hit | breath line (LinearProjectile, width 4) |

## 3. Mounts (stage 3 only)

| Mount | Type | Speed | Extra |
|---|---|---|---|
| Galleon Drake (Duck) | ground | 30 | runs on water (no swimming, no drowning for fruit users while riding) |
| Kegback (Monkey) | ground | 30 | jump x1.6 (big leap) |
| Compass Macaw (Parrot) | flying | 58 | take-off from the ground |
| Typhoon Sailwyrm (Dragon) | flying | 72 | take-off from the ground |

* Later (owner, 11 Dec 2026: Cat / Rabbit final forms become mounts too, NOT built now): the data already has a
  `mount` field per species (`nil` for Cat / Rabbit); Rigging Lynx = ground mount (pounce leap), Gale Hare = ground
  mount (double hop). Their models get a saddle and their own clips when that is built.

* Rules: summon the mount only out of combat (no damage taken or dealt for 4 s); a hit you take while riding does
  not throw you off, but attacking dismounts you (no fighting from the saddle in v1). Ships, dungeons and PvP arenas
  dismount you. All checks on the server; the speed cap is server-side.
* Movement: the game moves characters with the Humanoid plus our own Flight / Swim / Parkour controllers. Roblox's
  Character Controller Library and Server Authority are the recommended systems for NEW games, but switching every
  movement controller is a project of its own, so mounts plug into what we have: flying mounts reuse
  `Controllers/Flight` (`Flight.Allow("Mount", true)`, the mount's speed), ground mounts use the Humanoid with the
  mount speed. The mount model is welded under the rider (massless, no collision), the rider plays a Ride clip.
* Input: new keys and the touch button go through the **Input Action System** (InputContext `Mount`: Ride toggle,
  Ascend, Descend), per Roblox's current guidance. Key: R (free today; checked against Hotkeys before building).
* Everyone sees the mount: the client draws it from player attributes (`Pet` + `Riding`), like pets today.

## 3b. Perch: small pets ride on you (owner, 11 Dec 2026)

Owner: "ถ้ายังเป็นตัวเล็กๆอยู่ก็ให้มันมาขี่คอหรือเกาะตัวละครเราได้ด้วยนะ". While a pet is small, it can sit on or
cling to the character instead of following on the ground. Preview: `docs/screenshots/pets-v3-perch.png`.

| Species | Stage 1 spot | Stage 2 spot | Stage 3 |
|---|---|---|---|
| Cat | sits on the head (loaf) | lies draped across the shoulders behind the neck | too big: follows / no perch |
| Rabbit | sits on the left shoulder | too big: follows | follows |
| Duck | sits on the head | too big: follows | mount |
| Monkey | rides piggyback, arms round the neck | rides on the back, head over the left shoulder | mount |
| Parrot | stands on the left shoulder | stands on the left shoulder (the classic pirate look) | mount |
| Dragon | clings to the back, head over the shoulder | too long for v1: follows (a scarf-wrap may come later) | mount |

* Spots are data in `Config/Pets` (`perch = { [1] = { spot = "Head" | "ShoulderL" | "Back" | "Drape", offset = ... } }`).
  The LEFT side is used for shoulder spots, so nothing sits on the weapon hand (right) or in front of the face.
* Attaching: the pet's root is held by a client-local `RigidConstraint` to an attachment found on the character by name
  (`HatAttachment`, `LeftShoulderAttachment`, `BodyBackAttachment`, `NeckAttachment`, found with
  `FindFirstChild(name, true)`), the pet's parts are Massless with no collision, so it never changes how the player
  moves. Rig attachments are never moved (Avatar Joint Upgrade rule); the pet gets its own attachment child.
* Animations (real clips through Anim, per species and stage): `PerchIdle` (tail sway, looks around, ear flicks),
  `PerchHold` (grips tight, ears back) blended in by the owner's speed and while airborne / falling, `HopOff` and
  `HopOn`. No hand-posed joints.
* Camera and weapon: a perched pet is hidden on the owner's own screen when the camera is close (first person or
  zoomed in under 4 studs, `LocalTransparencyModifier`), never collides with the camera (CanQuery off), and sits
  outside the weapon swing path (left side / head / back).
* Toggle: "Perch" / "Follow" button in the Pets window (saved per player, `settings.petPerch`), only for stages that
  have a spot. Everyone sees the perch (attribute `PetPerch` on the player; each client draws it).
* Fighting: when the owner attacks, a perched pet hops off (HopOff clip, lands beside you), attacks as usual, and
  hops back on 4 s after the fight goes quiet. Swimming, riding a mount, sailing and ragdoll / death unperch it.

## 4. Random colour palette

* Every species has 3 tintable slots (main coat, second coat, accent: collar / saddle / sails) plus fixed colours
  (eyes, beak, brass, iron). Each slot has a pool of 6 to 10 hand-picked colours in `Config/Pets` (`palette`).
* Rolled once when the pet is obtained (hatch, capture, migration), saved on the pet as `pal = { a, b, c }`
  (indices, so a pool can be retuned without breaking saves). 1% chance of a "Rare Coat" from a special set
  (shown with a sparkle tag in the Pets window).
* How the colour reaches the model: each part is split by slot into its own MeshPart whose texture is a shade-only
  map (dark/light marks with transparency) over the MeshPart's own `Color`; the game sets `Color` from the palette.
  Fixed colours stay opaque in the texture. (To be confirmed in Studio before the art is uploaded; fallback: a few
  shade-level MeshParts per slot with plain colours.)
  RESULT (Studio check #74, 0.1.444): the overlay does NOT work: Roblox draws transparent texels black and ignores
  `Color` on a textured MeshPart. Slot parts now drop their TextureID (flat palette colour, set in AssetService).
  The fallback above (per-shade MeshParts) is the way back to per-voxel shading if the owner wants it.

### 4a. Duck looks (owner, 11 Dec 2026)

Owner: "แก้หน้าตาเป็ด ให้หัวสีเดียวกับตัว แต่จะสุ่ม accessories สี กับลายบนหน้า". The head is the body colour
(no mallard green head). Each duck also rolls, once, together with its palette:

* `hat`: none / tricorn / knit beanie (pompom) / bandana (white dots, knot tails) / brass diving goggles (two big
  round lenses with a brass rim + strap, up on the forehead) / captain's cap / sou'wester (round crown, short front
  peak, long back brim hanging over the nape; fisherman yellow 65% of the time, `Pets.SouwesterYellowChance`).
* `neck`: none / scarf (neckerchief) / shell necklace (8 big shell beads in a ring round the neck + a scallop shell at
  the front) / rope collar with a brass tag.
* Owner fixes (11 Dec, after the sheets): the sou'wester read as a red beret, the goggles as clutter on a grey duck,
  the shells as pink specks; all three were redrawn as above.
* `mark` (face marking, in slot 2 colour, also the wing patch): plain / eye stripe / mask band / spots / blaze /
  cheek patches / eye rings.
* Slot 1 = body + head, slot 2 = markings, slot 3 = accessory colour (hat, scarf, the big shell, saddle blanket).
  The roll re-picks slot 2 when it is too close to slot 1, so a marking always shows.
* Saved on the pet with the palette: `pal = { a, b, c, hat = i, neck = j, mark = k }` (indices into
  `Config/Pets` `Looks.Duck`). Our own set: nothing is taken from the mood reference.
* In game (0.1.410): one model per stage holds every look as its own parts, `Head_v<mark>`, `Hat_v<hat>`,
  `Collar_v<neck>` (built without the others, so they never cut into the body); `Pets.LookPart` keeps the rolled ones
  and drops the rest on the client (Controllers/Pets, `UI.TintPet`). No decal, no overlapping surface.
* Preview: `docs/screenshots/pets-v3-Duck.png` and `pets-v3-Duck-palettes.png`.

## 5. Names

* "Rename" in the Pets window. 1 to 20 characters, letters / digits / spaces.
* Filtered on the server with `TextService:FilterStringAsync` + `GetNonChatStringForBroadcastAsync` (Roblox guidance
  for pet names); if filtering fails, nothing is shown (the stage name is used). One rename per 60 s per player,
  enforced on the server. The first name is free; every later rename costs **2,000 Doubloons** (`Pets.RenameCost`,
  a small sink; about half an early armour piece). The fee is only taken once the filter has passed.
* The raw text is saved on the pet (`name`); it is filtered again whenever its owner joins (Roblox rule: the author
  must be in the server), and the filtered text goes to everyone through the `PetName` attribute (a small nameplate
  over the pet).

## 6. Rigs and animations

* Each model is exported as named parts (Body, Head, EarL/R, Tail1..n, LegFL.., ArmL/R, WingL/R, Seg1..n for the
  dragon's body). `voxel_pets3.py` also writes each part's joint pivot + parent into `Config/PetRigs.lua`, so
  `AssetService` builds a proper chain of Motor6Ds (a tail bends from its base, the serpent body bends segment by
  segment), plus an AnimationController + Animator. No hand-posed joints from scripts.
* Clips are data in `Config/AnimClips.lua` (degrees per part name), built by `tools/build_anims.luau`, uploaded as
  Animation assets, played through `Shared/Modules/Anim` (the CLAUDE.md animation rule). One set per species and
  stage, because the bodies change (a kitten pads, the lynx stalks; the parrot chick hops, the macaw flies; the
  hatchling walks, the sailwyrm swims through the air):
  * all: `Idle`, `Move` (walk / hop / run), `Attack` (the strike frame times the hit, like monster clips)
  * fliers: `Fly` (Parrot st2-3, Dragon st2-3)
  * mounts: `RideRun` or `RideFly` (stage 3 of the 4 mounts) + rider clips for the player: `Ride_Sit`, `Ride_Fly`
  * about 60 clips in total. Previewed as side renders of the key poses before uploading.
* The pet's Animator is local to each client (pets are drawn per client), so animations cost no network traffic.
  The server sends the existing `PetHit` FX; the client plays the Attack clip and the hit effect on its strike frame.

## 7. Eggs and capture

| Egg | Old weights | New weights |
|---|---|---|
| Sea Egg | Pinchy 40, Boarlet 35, Gullet 20, Puffling 5 | Cat 40, Rabbit 32, Duck 20, Monkey 8 |
| Golden Egg | Gullet 40, Puffling 35, Lantern Fry 22, Baby Leviathan 3 | Duck 38, Monkey 34, Parrot 25, **Dragon 3** |

Capture (Sea Bait, below 35% HP), data in `capture`: Cat from Jungle Tiger (15%), Monkey from Forest Monkey (2%).
The others come from eggs only; the Dragon only from the Golden Egg (the old Leviathan capture from sea beasts ends).
Chest egg drops (`ChestEggs`) unchanged. The Egg Odds window reads the config, so it updates itself.

## 8. Old Sea Companions: migration

Old species retire (no longer drop). Every saved pet is converted in place on load, **same rarity**, keeping uid,
level, exp, stage and the active-pet choice; a palette is rolled and the name stays empty:

| Old | New | Evolution material (kept, players' stock stays useful) |
|---|---|---|
| Hermit (Common) | Cat | Crab Shell |
| Boarlet (Uncommon) | Rabbit | Boar Tusk |
| Gull (Rare) | Duck | Sail Cloth |
| Puffer (Epic) | Monkey | Sharkfolk Fin |
| Lantern (Legendary) | Parrot | Tidecore Shard |
| Leviathan (Secret) | Dragon (Mythic) | Leviathan Scale |

* Done once per profile (`p.petsV = 3`), in `PetService` when the slot loads; unknown species ids are mapped, never
  deleted. Old model ids stay in `Config/Models` until v3 has shipped, so nothing shows a blank pet meanwhile.
* Players who owned a Baby Leviathan get a Saltling (dragon) at the same stage: nobody loses rarity.
* Achievements / titles / quests that name old species are checked and pointed at the new ids.

## 9. Phases (each ships at the next free 0.1.N-remake)

1. **Concept** (this doc + renders): owner OK on looks, names, abilities, migration. Nothing in game changes.
2. **Data + art**: `Config/Pets` v3 (species, palettes, abilities, eggs, capture), migration, naming + filter,
   Pets window (rename, palette swatches, ability text, Ride button greyed until stage 3), final models uploaded,
   AssetService rigs. Pets show with palettes and names; old saves converted.
3. **Animations + combat**: ~60 clips built, previewed, uploaded; pets play Idle / Move / Fly / Attack; abilities
   live (loot roll, speed, splash, chest ping, breath).
4. **Mounts + perch**: ride / dismount with the Input Action System, ground + flying mounts, rider clips, water run,
   server rules; perch spots, perch clips, hop off to fight and back. Studio check of all four mounts and every perch.

## 10. Questions for the owner

Answered by the owner (11 Dec 2026):

* Dragon = **Mythic** (still Golden Egg only). Old Baby Leviathan owners (Secret) still get a Dragon.
* Renaming costs: first name free, later renames 2,000 Doubloons (see sec 5).
* Cat and Rabbit final forms become mounts **later** (sec 3: data field ready, not built now).
* Duck redesign: body-colour head + random hat / neckwear / face marking (sec 4a).
