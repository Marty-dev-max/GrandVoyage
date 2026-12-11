# LarpTales: Voxel Seas (code name Grand Voyage): project notes for Claude

Roblox MMORPG (Ragnarok-style systems in an original pirate-sea world). Luau + Rojo, server-authoritative.
Player-facing text and code are English. The owner (Roblox user Treezaa2, id 1527424396) talks in Thai: reply in Thai.
Design numbers live in `docs/GDD.md`; setup and feature map in `README.md`.
Owner references live in their Google Drive (Drive connector): folder "Ref" `1MgGIJaw871W757h7locqVBoYKwDXhpbJ`
(sub "Island" `1xOPpu910yCtZn8meRHO88Kc89yk-zvJc` = island concept art, "Vid" `1hN1CCwExWeazFCb7rMvAyN85b6iHHs6E` =
reference clips). Written specs taken from them: docs/Islands-Concept.md, docs/Plan-*.md. Images sent in chat are NOT
saved anywhere: what matters from them is written into these docs + CLAUDE.md version notes.

## Working with Roblox Studio (local sessions)

1. `rokit install` (rojo, lune, selene from `rokit.toml`).
2. Open `build/GrandVoyage.rbxl` in Studio, install the Rojo plugin, run `rojo serve` here, click Connect in the plugin.
   Code edits in `src/` then sync into Studio live. The baked map (`workspace.World`) is NOT synced by Rojo:
   after changing `src/server/World/*`, rebuild with `tools/build.sh` and reopen the place (or rebuild the world in Studio).
3. Studio's built-in MCP server (Assistant settings -> MCP Servers -> quick connect Claude Code) lets you run Luau in Studio,
   start/stop playtests and read the Output. Use it to verify changes: start a playtest, read console errors, stop.
   Check the actual tool names in your tool list; Roblox has renamed them between versions.

## Commands

| What | Command |
|---|---|
| Build place (Rojo -> data tests -> bake map) | `tools/build.sh` |
| Data/config tests | `lune run tools/test.luau build/GrandVoyage.rbxlx` |
| Headless UI test (HUD + 16 windows, fails on runtime errors) | `lune run tools/ui_harness.luau build/GrandVoyage.rbxlx build/ui` (add `phone` as 3rd arg for phone layout) |
| Render UI snapshots to PNG | `node tools/ui_render.js build/ui docs/screenshots/daybreak.png` (needs Playwright) |
| Lint | `selene src` (custom std in `rbx.yml`) |
| Swing trail / attack clip audit (limb, cut windows, ground wave, key checks per weapon) | `lune run tools/swing_audit.luau build/GrandVoyage.rbxlx` |
| Z-fight audit (coplanar same-facing faces of the baked map: FLICKER / UNDER / SLIVER / SAME-LOOK / HIDDEN, grouped by island + part pair) | `lune run tools/zfight_audit.luau build/GrandVoyage.rbxl [report.txt] [top=60] [detail=3] [x=.. z=.. r=..] [fail=N]` (~2 min; bakes a World first if the place has none) |
| Watch a video / YouTube ref clip | `/watch <url>` skill (`.claude/skills/watch`, MIT, from bradautomates/claude-video: yt-dlp + ffmpeg frames + captions). Cloud sessions cannot reach YouTube (proxy + bot check): run it in Claude Code on the owner's PC |
| Upload sounds | `ROBLOX_API_KEY=... python3 tools/upload_sfx.py --user 1527424396` (already done: ids are in `Config/Sounds.lua`) |
| Icon pack (3D-rendered, Blender) | `python tools/blender/render_icons.py -- --out assets/icons` (bpy module or `blender -b -P`), then `ROBLOX_API_KEY=... python3 tools/upload_images.py assets/icons src/shared/Config/Icons.lua` |
| VFX textures | `python3 tools/gen_vfx.py`, then `python3 tools/upload_images.py assets/vfx src/shared/Config/Textures.lua` |
| Blender models (old map/monster/ship pack) | `blender -b -P tools/blender/generate_assets.py -- --out assets/models --preview` |
| Detailed creatures v3 (skin-modifier body + fur tufts + baked texture) | `python tools/blender/creatures.py -- --out assets/models3d --preview` (or open it in Blender's Scripting tab and Run Script to build it in the open scene), then upload_models.py as below |
| Map materials (stylized PBR MaterialVariants) + water layers | `python3 tools/gen_materials.py`, upload `assets/materials` -> `Config/MaterialMaps.lua` and `assets/water` -> `Config/WaterTextures.lua` with upload_images.py, then `python3 tools/gen_materials.py --project` (writes MaterialService into default.project.json) |
| Stylized environment kit (trees, pines, palms, bushes, boulders, cliff modules) | `python tools/blender/envkit.py -- --out assets/models3d --preview`, then upload_models.py |
| Voxel creatures (SDF shapes on a grid, per-voxel colors, greedy mesh) | `python tools/blender/voxel.py -- --out assets/models3d --preview` |
| Voxel monsters (all 32 + bosses, outfits/hats/weapons by spec) | `python tools/blender/voxel_monsters.py -- --out assets/models3d --preview [--only GuardWolf]`, then upload_models.py |
| Voxel pets (6 species x 3 stages) + fruits (6) | `python tools/blender/voxel_pets.py -- --out assets/models3d --preview`, then upload_models.py (same names as v2, they replace them) |
| Animations (players per weapon/class + monsters) | edit `src/shared/Config/AnimClips.lua`, `lune run tools/build_anims.luau`, then `ROBLOX_API_KEY=... python3 tools/upload_models.py assets/anims src/shared/Config/Animations.lua --type Animation` |
| Voxel class weapons (Wep_Sword, Wep_Knuckles, ...) | `python tools/blender/voxel_weapons.py -- --out assets/models3d --preview`, then upload_models.py (grip/size in `AssetService.WEAPONS`) |
| In-game 3D models v2 (pets x3 stages, fruits; superseded by voxel_pets.py) | `python tools/blender/build_models.py -- --out assets/models3d --preview [--only Gull_2]`, then `ROBLOX_API_KEY=... python3 tools/upload_models.py assets/models3d src/shared/Config/Models.lua` |

## Rules learned the hard way

- UIPadding moves child GuiObjects too, not just text: anything placed inside a padded frame (bevel lines, icons)
  is offset by the padding (UI.Button fitBevel + icon x -26 compensate). The pixel font (Press Start 2P) has no
  arrows / pencil glyphs like ▾ ▴ ✎ (they draw as a box): use ASCII or a pixel icon. Live UI check: Studio MCP
  start_stop_play, click PLAY with user_mouse_input at the button's AbsolutePosition (GUI space, inset excluded), then
  keys (I, K, ...) + screen_capture. The MCP screen_capture does NOT draw `AlwaysOnTop = true` BillboardGuis
  (shields, damage numbers, prompt cards, WANTED / event tags): they DO draw in the real Studio window and in game
  (0.1.162, checked with a computer-use screenshot of Studio with every post effect on). To check one, screenshot the
  Studio window with computer-use; never "fix" a billboard because screen_capture misses it. Never require client modules from execute_luau to drive the game: it gets a
  separate copy (Menu.Play there sent MenuPlay but left the real menu stuck).
- Never add custom fields or methods to Roblox Instances (`function btn:Foo()` errors and silently broke the whole HUD once).
  Use module functions such as `UI.SetButtonColor(btn, color)`.
- `InputObject.Position` excludes the top-bar inset: use `Camera:ScreenPointToRay`, or add `GuiService:GetGuiInset()` before
  `ViewportPointToRay`.
- The top-left HUD must stay under `GuiService.TopbarInset` (Roblox's own buttons live there). `HUD.Layout()` handles it.
- IP (CHANGED by the owner, 11 Dec 2026, after being warned of the takedown risk): "เรื่องชื่อ ผล สกิลแล้วก็โมเดลอาวุธเปลี่ยนทั้งหมด
  ใช้ตามเรื่องไปเลย ถ้าจะโดนค่อยเปลี่ยนกลับ". Devil fruits, skills and weapon models now use the One Piece names/looks; display
  names only (internal ids and save keys stay, so a rollback is a table swap). Island names too (owner: "ชื่อเกาะด้วย";
  island ids, baked map and WORLD_VERSION unchanged). Monsters + bosses do NOT take the exact source names (owner reversed it: "ชื่อมอนกับบอสไม่ต้องดีกว่า"):
  they get original names that sound close to the source character or come from its signature trait (like Don Kriex),
  but their LOOKS resemble the source characters (owner: "แต่รูปลักษณ์อยากให้เหมือนๆ"; voxel_monsters.py). Every other name (NPCs,
  factions) stays original unless the owner widens it. Keep each renamed display string in one table per system.
- All game logic and rewards are computed on the server. Client requests go through `Net.Handle(action, fn, minInterval)`
  (one RemoteFunction `Request`, a `Push` RemoteEvent, unreliable `FX`). Validate every payload.
- Combat ranges are measured to the target's BODY with `Shared.Modules.Reach.Gap(pos, model)` (bounding box), never to
  its root: huge voxel bosses have their HumanoidRootPart 20 studs up and were unreachable.
- Hit SHAPES (0.1.365, owner: "never a dome"): attacks hit a frontal BOX / a projectile path / an upright cylinder,
  tested on the body bounding box by `Shared.Modules.Hitbox` (sizes in `Config/Hitboxes`; never a radius ball around
  the attacker, never behind). M1 + manual swings + Combat NPCs = `Hitboxes.Weapon` box on the strike frame
  (CombatService boxStrike). Skills map to 4 archetypes (`Hitboxes.Archetype`): MeleeBox (Melee), LinearProjectile
  (Ranged / Dash: width, fade, firstHit / splash), Channeling (`hold = {...}`: held via ChannelStart / ChannelEnd,
  SP per tick, cooldown after), AoEZone (AoE / GroundAoE). New skills = data fields, not new code. No range lines for
  players: aim lines / skill rings only with Dev -> Show Hitboxes (workspace attr HitboxDebug).
- Quests: report progress with `R.QuestService.Event(player, kind, target)`; successful requests listed in
  `QuestService.ACTION_EVENTS` are picked up automatically via `Net.AfterHandle`.
- Item models (0.1.373, owner): Bag cells, the inspector, shops, reveals show each item as a turning 3D model
  (`Shared/Modules/ItemModels` voxel recipes, `UI.ItemModelView`; a NEW item needs a `RECIPE` entry there, check it
  with tools/item_models.luau + tools/render_items.py). Never PivotTo per frame: the camera orbits.
- Icons: pass an emoji or an icon name to `UI.Icon` / `UI.IconChip`; emoji with a rendered icon (see `EMOJI_ICON` in UIKit)
  show the image automatically. Items use `UI.ItemIconId(def)`. New icon = builder in `render_icons.py` + render + upload.
- 3D models: build with `tools/blender/gvkit.py` (one mesh, one 16x16 palette texture, inverted-hull outline baked in,
  faces Blender -Y). `AssetService` loads `Config/Models` ids with InsertService into `ReplicatedStorage.Assets.Pets/<Species>_<n>`
  `Assets.Fruits/<Id>` and `Assets.Monsters/<Id>` (from `Mon_<Id>`, wrapped in HumanoidRootPart + Humanoid) (normalized size + pivot);
  the owner does NOT want thick black outlines on models (outline=0); `UI.ModelView` shows them spinning in ViewportFrames. Dev tab -> Model Gallery.
- Map look: MaterialService base-material overrides (GV_Grass, GV_Rock, ...) texture every Part of that Material (Part.Color still
  tints them), so world code just picks semantic materials (Grass/Rock/Slate/Sand/Wood/WoodPlanks/Cobblestone, not SmoothPlastic).
  Light/air: `Controllers/Atmos.lua` owns Lighting on the client (day/night cycle from server time, sun by day + moon by night,
  per-time-of-day recipes, night lamps, Clouds, soft wind wisps on Beams, drifting leaves on islands); Sailing calls
  `Atmos.Wind` / `Atmos.SetCalm`. Dev tab -> Time of Day buttons.
  The sea is animated on the client by `Controllers/Ocean.lua` (scrolling wave/foam/glitter Textures + shore foam rings).
- World props: `Kit` builds trees/bushes (Model tagged `EnvProp`, attrs Kind/Base/Height) and boulders/cliff slabs (Part tagged
  `EnvPart`, attr Kind) as placeholders; `AssetService.DressWorld` swaps them for `Assets.Env/<Kind>_<n>` meshes at server start.
  Ground: Grass parts keep the painted GV_Grass texture; `World/Greenery.lua` scatters a modest number of plants
  (GrassTuft/Flowers/Fern/LeafPlant/Mushroom/Bush) on Grass parts; `Controllers/GrassField.lua` sways only the plants near the
  camera (BulkMoveTo). A dense 3D grass carpet lagged (v0.10.1): owner wants few plants, AV-like soft look. Do NOT use Terrain for ground: its 4-stud voxels swallowed
  paths/houses and left ridges (tried in v0.10.0).
  v0.23.0 (owner): GrassCap is flush with the rock rim (no overhang); Daybreak hills use grass ramps with rock sides
  (Daybreak grassRamp) instead of Kit.Stairs.
  Mesas (owner wants clear layers + stylized 3D rock): rock cylinder + grass cylinder (collision, hidden once dressed via
  MesaId) + a ring of angular rock cliff slabs (`Cliff<Tone>_n`, tone Brown/Gray from `Kit.RockTone`, Red on the Red Line)
  + a separate grass layer mesh on top that overhangs the rim (`GrassCap_n`). Overlapping lobes read as connected hills.
  The smooth `Mesa_n` ledge meshes were rejected (looked like plastic, layers blended). Bump `WorldBuilder.WORLD_VERSION` when world code changes:
  a baked World with an older version is destroyed and rebuilt at runtime (the owner's published place keeps a baked World).
  Hand-made map edits in Studio belong in `workspace.Handmade` (never touched by rebuilds); layout changes go in World/*.lua.
  Owner rule (v0.22.2): only the current map may exist. `WB.RemoveStaleMaps` deletes every generated piece outside the kept
  World at server start, Handmade included (island folders found by their IslandSpawn/IslandBanner, maps by WorldVersion,
  stray NPC/Chest/Dock/Plot-tagged props); plain hand-made parts are kept.
- Owner decisions on art: voxel style for pets, fruits and monsters; textured (SurfaceAppearance-like) stylized look for the map.
- Animation = real Roblox animations, never hand-posed joints. v0.13-v0.14 posed Motor6D.C0 / attachments from client
  scripts and NOTHING moved in the owner's Studio (twice), so do not go back to that (cause, found 0.1.364: R15 joints
  are AnimationConstraints from the Avatar Joint Upgrade; the one allowed procedural offset, the owner's body lean in
  `Controllers/Lean`, multiplies onto `joint.Transform` in client PreSimulation, the Roblox way). Clips are data in
  `Config/AnimClips.lua` (degrees per part, R15 part names for players, voxel part names for monsters), built to
  KeyframeSequence .rbxm by `tools/build_anims.luau` (shared `Modules/AnimBuild`), uploaded as Animation assets owned by
  the owner (`Config/Animations` ids), played through the Animator by `Shared/Modules/Anim` (which falls back to a
  runtime-built copy via KeyframeSequenceProvider if an id is missing or does not load). Preview poses before uploading
  (side/front renders of the strike frame) since nobody can watch them here.
  Players: `Controllers/CharAnim.lua` plays the LOCAL character only (it replicates): per-weapon stance loop while
  `WeaponOut`, combo of basic attacks, skill clip by kind, Hurt; hitstop = track:AdjustSpeed on the strike frame.
  Monsters: MonsterService plays Mon_Idle + Mon_Walk (weight follows speed) + Mon_Attack / Mon_Hit on the server.
  AssetService still rigs voxel monster parts to the root with Motor6Ds at their joints (names Body/Head/LegL...).
  `Controllers/CreatureAnim.lua` only does the hit flash and death shatter. VFX timing reads each clip's `strike`.
  Weapons: `WeaponService` keeps gear visible at all times: HOLSTERED when calm (cutlass in its scabbard at the left
  hip, hammer across the back, folded 3-piece storm staff + Doctor's powder pouch on the belt), DRAWN in the hands for
  8 s after an attack/skill (`WeaponDraw` FX: the staff snaps out), WORN always (Sea Cook shin guards, Sharpshooter
  satchel + strap). Offsets per type live in DRAWN / HOLSTERED / WORN tables; sets char attributes Weapon / WeaponOut. Unarmed players fight
  with their class's weapon type (CombatService.weaponType). Dev tab -> Animation Check; Studio shows an anim status line.
  Pets animate by part name in `Controllers/Pets.lua` (Hinge attribute). Avatars: uniform R15 via
  `PlayerService.normalizeAvatar` (GameConfig.NormalizeAvatars; Game Settings avatar type must be R15).
- Hits land on the strike frame: CombatService picks the combo step (sent as `combo` in the BasicAttack FX so every client
  plays the same clip) and applies damage with `hitLater(strike [+ shot flight])`; skills use their clip's strike too.
  Never apply melee damage at request time again (monsters died before the fist arrived).
- Hotbar (SUPERSEDED v0.25.71 by skill sets, see the v0.25.71 note; p.skillBar is kept in saves but unused by the client):
  `p.skillBar` = 12 fixed slots (keys 1-6, 7 8 9 0 - =), `p.itemBar` = 8 quick items (F1-F8; UNUSED since
  v0.25.55: F1 = HP potion, F2 = SP potion, see below), "" = empty slot;
  server helpers `PS.BarAdd` / `PS.BarRemoveIf` keep slot positions; each class keeps its own bar (`p.classBars`).
  Set up in Skills -> Loadout (tap skill/item, then slot; tap two slots to swap; green tick = Auto Battle may use it;
  per-player Auto Battle search range `settings.autoRadius`, read with `State.SearchRadius()`).
- No full-screen windows (GUI v2 phase D, 0.1.310): `opts.fullscreen` is ignored, every window opens framed at its
  `UI.FitSize`; `win.full` is always nil (`UI.FullPref` / `win.resized` only kept for old callers). Layouts still use
  scale sizes. The Pearl shop is labelled "Shop" (owner). Coin/hit sounds were lowered in pitch (owner found them
  shrill); kill streaks raise the coin / death pitch.
- Bag = character statue (`UI.CharacterView`: a still clone of your avatar holding the equipped weapon, drag to turn)
  with gear slots around it, the item grid on the right; picking an item opens the "ItemPopup" card over the grid
  (preview, details, Equip / Use / Cards / Sell, own X); double-click gear with card slots -> Blacksmith Insert Card. Stats = same layout, plan
  points with -/+ then Apply (`AllocateStats`, all-or-nothing). Blacksmith (Panels.Refine) = sidebar Forge / Insert Card,
  gear list, item on a stage; Forge plays the anvil animation (3 hammer strikes, `AnvilClang` sound) and reveals the
  server result after it.
- Ammo (`Config/Ammo`, slingshot weapons): `p.ammo` picked with the bullet button by the hotbar (`SetAmmo`), 1 item
  used per basic attack in CombatService (falls back to free Pebble Shot), effects via hitTarget opts (critBonus,
  ignoreDef, slow, splash). Ammo items are sold in handfuls at the General Store.
- Titles (`Config/Titles`, `TitleService`): ladders Voyage (level, per sea) / Pirate (bounty) / Marine (merit ranks) /
  Class (Job 40) / Fruit (mastery) / Feats (achievement titles, ids = achievement ids) / Special (granted). Tier = rarity
  color; `soon = true` = next-sea titles shown locked. Once met a title stays in `p.titles`; default Greenhorn; `p.title = ""`
  = none. Picked in the Bag (title button above the statue). `Controllers/Titles.lua` draws every player's nameplate
  (title + Lv + name in FredokaOne, Roblox's tag hidden) and prefixes chat with the title in its color (TextChatService).
- `Controllers/Interact.lua`: every ProximityPrompt uses our styled card (Style = Custom, tap/click works too) and NPC
  nameplates are restyled on the client (baked map untouched). Chests shake + rattle (`ChestShake` FX) 0.85 s before
  the server opens them.
- Weapon type/range: `Shared/Modules/WeaponInfo` for server and client alike. TypeOf = the EQUIPPED weapon, else "Fists"
  (plain jab-cross for every class until a weapon is equipped, owner's rule); ClassWeapon = the class style (worn gear).
- Q = Dash (client-side LinearVelocity burst, server checks `GameConfig.Dash.Cooldown`, `Dash` FX). Hotbar order:
  Dash, skills 1-6, F1-F4, expand, [ammo], AUTO. Stats is a main menu tile with a red points badge (no long button).
- The window X sits in a holder frame ("WindowButtons") that we move (UI.Tactile remembers button positions), windows
  are capped to the screen (`UI.FitSize`), and tall columns scroll. Loadout supports drag and drop.
- Sea Cook = taekwondo (ready stance; front -> side -> spinning back -> axe kick combo; flying side kick skill).
  Doctor (renamed from Ship Doctor) throws medicinal powders (Powder Pouch weapon line, dust-cloud VFX), not a med kit.
  Stats window has an Auto upgrade toggle (`settings.autoStats`, PlayerService.AutoStats by class build).
- Swing speed: CombatService sends `speed` (clip length fitted into the attack interval); the client plays the clip at
  that speed and the server divides the strike delay by it. Stances pose the upper body only and soften while moving.
- Hit juice: red Highlight flash on monsters, HP bars (UI.Bar and the overhead mob bars via CreatureAnim) drop fast and
  leave a red chunk that drains after a beat, with a punch on big hits. Style meter (UI.ComboHit(amount, crit)): ranks
  D C B A S SS SSS (Dull..Sensational), fills per hit, drains when idle, total damage, flames from S. Loot pushes carry
  `pos`: coins burst out and fly to the money counter, items fly into the Bag tile (HUD.FlyLoot).
- Damage FX `kind` colors numbers (fire, burn, poison, ice, shock, pierce, star, pet, cannon, fruit elements);
  CombatService.applyDot does burn/poison ticks (Ember ammo, Blaze skills, Doctor powders). Ship repair shows +numbers.
- VFX are ParticleEmitter/Beam based with our own textures (`Config/Textures`); see the toolkit at the top of `Controllers/VFX.lua`.
- v0.21 combat feel: Brawler = freestyle street fight (7-hit Knuckles combo jab/cross/body blow/hook/knee/elbow/spinning
  backfist; a skill can name its own clip with `anim` in Config/Classes, e.g. JabRush -> Brawler_Flurry). Hit sounds by
  attacker weapon (PunchHit/PunchHeavy/SliceHit/ShotHit/ZapHit/PowderPoof) in VFX fxSounds.Damage; impacts
  `VFX.ImpactSplit` (shockwave + split streaks) for fists/kicks/hammer/pellets, `VFX.SliceLine` for swords, `VFX.Charge`
  before finishers. Navigator = weather (until v0.25.51; now baton melee, see below): `VFX.StormCloud` (warm + cold puffs
  condense), ThunderCall / CycloneCall skill FX kept for the Storm Caller job 2. Own crits: gradient "CRITICAL!" number on an impact star + `VFX.ImpactFrame()`.
  Overhead mob bars are dressed like HUD bars (stroke, gloss, white flash, shake) in CreatureAnim.juiceBar.
- Class switch auto-equips the best owned class weapon (PlayerService). Loadout drag uses UIDragDetector.
- Card ladder (owner, v0.22.2): Common gray 1 star, Uncommon green 2, Rare blue 3, Epic purple 4, Mythic rainbow prismatic 5
  (`Rarity.Stars`, Mythic tier has `prismatic = true`: pastel rainbow that spins, `UI.PrismaticSequence` / `UI.SpinGradient`).
  Regular cards by monster level (<10 Common, <30 Uncommon, else Rare), MVP boss cards Epic, captains + Leviathan Mythic.
- v0.22.3 owner rules: Brawler fights bare-fisted and Sea Cook bare-legged (weapon lines "Fist Style" / "Leg Style",
  ids still Knuckles_* / Shoes_*, nothing mounted by WeaponService or the Bag statue; never the name "Black Leg", that is One Piece).
  Monsters startle when attacked, hit OR miss (`MonsterService.Provoke`: target, face, `MobAlert` FX = "!" billboard +
  `MobAlert` sound, charge at 2x speed for 1.6 s). Manual mode = Auto Battle off (`Combat.ManualAttack`): no click-to-chase,
  click/tap/hold swings at the pointed or closest monster in reach, skills out of reach say "Too far". Spawn pads are invisible.
  Stat quest goal counts points raised (AllocateStats + AutoStats report `Stat` with the amount).
- v0.22.4: Pearls are called **Gems** for players (💎, icon "gem"); code/save keep the pearl names (p.pearls, PearlService,
  Config/Pearls, attribute "Pearls", ledger store) so nothing migrates. Island names are hidden ("???") until visited or
  until the quest reaches that island's "Sail to" step (`Shared/Modules/Charts`, client `Controllers/ChartsView`; the
  Sea Compass item + banner come from QuestService.chartNext). Quest saves carry `quest.v` (Quests.SaveVersion): v2
  inserted T12 Bay Serpent, QuestService.questOf shifts old steps >= 12 up one. Bay Serpent arena = at sea east of the
  Daybreak harbor (boss.arenaRadius 70, respawn 3 min). Ships get overhead HP bars (`Controllers/ShipBars`).
  Diving: `Controllers/Swim` (Ctrl / 🤿 to dive, Space to rise, breath only under water, Swim.SeaSeconds caps surface
  swimming; server mirrors both in PlayerService), `Controllers/Underwater` (tint, blur, bubbles, Atmos.SetUnderwater,
  Audio.SetUnderwater EQ muffling, AmbienceUnderwater loop, WaterPlunge/WaterSurface). Sea floor + reefs: WorldBuilder
  buildSeaFloor (own Random). Ambience loops come from `tools/gen_ambience.py` (numpy + scipy, 44.1 kHz, seamless).
  Kit.Flowers / Kit.Plant are EnvProps dressed with the Env meshes (no more ball flowers); no monster-area signposts.
  v0.22.8: the synthesized ambience crackled (owner): AmbienceSea / AmbienceIsland / AmbienceUnderwater / WaterPlunge /
  WaterSurface now use real ProSoundEffects recordings from the Creator Store (licensed for every Roblox game; ids set
  in Sounds.lua add(..., { id = })). Find more with apis.roblox.com/toolbox-service/v1/marketplace/3?keyword=... +
  /v1/items/details (creator ProSoundEffects). Do not go back to synthesized noise loops.
- v0.22.5 Bay Serpent = full body: head is the monster (`Mon_BaySerpent`, parts Head + Jaw hinged at its back),
  body/tail pieces `Serp_Seg` / `Serp_Tail` (Assets.Serpent, tools/blender/serpent.py) chained along the head's trail by
  `Shared/Modules/SerpentChain` (server: BodyPts attribute -> Reach.Gap counts the whole body; client:
  `Controllers/SerpentBody` draws + slithers, body parts carry SerpentOf = MobUid for clicks). Monsters def.serpent
  enables it; MonsterService serpentAttack = telegraphed lunge bite / water spit / tail slam (Telegraph FX kind
  line|circle, SerpentBite/SerpentSpit/SerpentTail FX, Mon_SerpentBite/Mon_SerpentSpit clips). Daybreak paths: no
  coplanar overlaps (exact segment lengths, lower joints, per-path height step, clipped at the plaza ring), quay blocks
  alternate height (paths also alternate 0.05 per segment: bends overlap); no direction signposts on Daybreak (owner).
  Serpent v0.22.8: 13 overlapping segments (spacing 6.4 < 10.8 length), each faces along its neighbours, gentle wiggle;
  v0.22.9 concept review: paved street ring STREET_IN..STREET_OUT (42.5..57) around the plaza (trails clip at 57.5,
  door aprons, Sunrise Tavern porch + awning + tankard sign), jungle clearing closed except 3 trail mouths + lanterns,
  spawn faces the village, blendHill (mounds/bushes/outcrops, run after the trails and kept off them), darker lagoon,
  softer ocean glitter. Render review shots: ONLY=review render_island.py.
  v0.23.0 sea boss: Bay Serpent has NO arena (boss.sea): buoys + sign at its spot; BossService spawns it under water;
  MonsterService seaInit/seaStep (AlignPosition + AlignOrientation, Humanoid PlatformStand) hidden -> rising (player
  within wakeRadius) -> fight (circles the target's ship, rears 22 studs before each attack: spit / lunge bite / tail
  slam, hits ShipService.InLine/InCircle -> DamageShip + Smash = hull planks fly off, ShipDebris FX) -> diving (heal).
  Body swims at BodyY (attribute); SerpentBody curls the neck up after the head (rise).
  Manual mode swings at the air when nothing is in reach (`Swing` request -> BasicAttack FX with miss = true). Island music = MusicJazz (owner's track, assets/music).
- Lune's CFrame.lookAt is WRONG (flips Z). tools/bake.luau passes a fixed `CFrame.lookAt` (fromMatrix) to the world code;
  before v0.22.6 every lookAt-placed part of the baked map faced the wrong way (overlapping paths / quay). Any new
  Lune tool that runs game code must use the same shim. In-game Roblox lookAt is fine.
  0.1.343: Lune also differs in Random (Roblox = PCG32: use tools/RobloxRandom.luau), GetDescendants order (Lune BFS,
  Roblox DFS: bake.luau rewrites it), default part names (Wedge) and stores Vector3 / CFrame properties a few
  millionths off: never let a game-code decision hang on an exact part coordinate (round first, VoxelBase q()).
  The owner's place gets its World from tools/studio_bake_world.luau (Studio Edit build), not from the Lune bake.
- Ships (v0.22.6): `ShipModel.DressHull` wraps every launched ship (player + NPC) in a real hull around the block deck:
  stepped V-hull, bulwarks + rail + stripe (gun ports at edge cannons), pointed prow + stem, transom; size class by
  length (Dinghy <= 12 rows, Sloop <= 16, Galleon) adds bowsprit / quarterdeck / stern castle + lanterns + figurehead.
  Paint by faction (ShipService HULL_STYLES). The shipyard builder preview stays plain blocks.
- Voxel avatars (v0.22.7, GameConfig.VoxelAvatars): `Services/VoxelAvatar.Apply(char)` after normalizeAvatar (which now
  also sets Head = 0 and drops layered clothing): cube "VoxelHead" with the face decal (Head hidden), every accessory
  rebuilt as welded blocks: shape by raycast sampling (rows merged), cap fallback when rays see a box/nothing, color
  from the item name (no texture access in Roblox), highlight/dark blocks + spikes on hair.
- Dev tab "New Player" (`Admin` cmd `resetall`, `DataService.ResetProfile`): fresh save in place (keeps receipts, perks, guild).
- Card drops play `UI/CardReveal.lua` (tension + orbs, whip flip + hitstop, rune rings + golden lightning, foil sheen,
  monster pops out of the frame, stars, RGB split from Mythic; intensity and pitch scale with rarity, tap skips).
- Style meter = vertical tube middle-right (left of the menu column; `UI.PlaceStyleMeter` from HUD.Layout), liquid on a
  spring, letter rides the level. The UI harness pumps `task.wait` loops (`pump`) to play the card reveal through.
- Daybreak (v0.22) is hand-laid in `World/Daybreak.lua` (island `layout = "Daybreak"`), layout spec + previews in
  `docs/Daybreak.md`: jungle camp spawn (west) -> Monkey Grove Lv1 -> Tiger Den Lv4 -> winding trail -> plaza village
  (Job Master) -> Boar Meadow Lv6 -> Bandit Hill Lv8 -> 3-dock harbor (east). Beach Crabs were removed (Hermit = eggs only).
  To keep every other island identical, WorldBuilder burns the old Daybreak generation into a detached model to
  advance the shared `Kit.rng`, then builds Daybreak inside `Kit.WithRng`. Never reorder rng calls of other islands.
  Preview any island: `lune run tools/export_island.luau build/GrandVoyage.rbxl <IslandId> x.json`, then
  `python tools/blender/render_island.py -- x.json assets/models3d /abs/out` (Cycles; Eevee needs EGL).
- Client controllers start through the protected `start()` in `init.client.lua` (core UI first, visuals in parallel):
  a controller that errors or yields must never block the others (it hid the quest tracker in v0.13.0).
- Windows close only with their red X or Esc; the dim backdrop just blocks clicks (owner request).
- Tilted menus (GUI v2 phase D, `UI/Tilt.lua`, docs/Plan-UI-v2.md sec 4a; OFF by default since 0.1.322, owner: "tilted is
  hard to read", opt-in Settings key `tiltMenus3d`): when on, on PC the windows listed in `Tilt.SIDE`
  (right: Inventory, Stats, Skills, Talents, PearlShop, Settings, Refine; left: Quests, Crew, Pets, Index, Boss, Job)
  are moved by UI.Window into a SurfaceGui (AlwaysOnTop, FixedSize canvas = frame + 40 px) on an invisible Part under
  the camera, re-placed every RenderStepped 4 studs ahead, sized from the live FOV x UI scale, turned 16 degrees on
  the edge at the screen side. A ScreenGui always draws over SurfaceGuis, so the main gui (HUD) is disabled while a
  tilted window is open (`UI.SetHudHidden`); tooltips and flat windows opened meanwhile go to the overlay ScreenGui
  `UI.Overlay` ("GrandVoyageOverlay", DisplayOrder 60). Never tilt World Map, Shipyard, confirm boxes, Card reveal,
  cutscenes. Phones and Settings "Tilted Menus" off = flat. Popups inside a tilted window must be parented INSIDE
  the window frame (AbsolutePosition maths and the dim veil do not work in a SurfaceGui). The harness cannot tilt:
  it marks the frame with a TiltLeft / TiltRight Folder and tools/ui_render.luau draws a CSS perspective.
- Fruit users in the sea drown (HP drains, `Fruits.DrownPerSecond`) instead of being washed ashore (owner request).
- UI is built only from `src/client/UI/UIKit.lua` helpers (Window, Section, TabBar, IconChip, Button, Bar, Card, Toast, Notice...).
  Hover makes buttons "jump"; keep that for new buttons by using `UI.Button` / `UI.Tactile`.
  GUI v2 rules (owner, 10 Dec 2026; docs/Plan-UI-v2.md, replaces the 0.1.141 navy + gold look): Cube-World-style
  pixel UI. Every window / panel / button = `UI.CubeFrame` (black outer edge 2 px, a thin white line inside it, a
  near-black fill at BackgroundTransparency 0.1, corners 4 px; PixelUI keeps 4 px corners). Bright colour ONLY on
  status bars, skill icons and rarity. Text white, values cyan (`T.Value`); labels / numbers / buttons in the pixel
  font, body text Builder Sans. Selection / hover = white L-shaped corner brackets (`UI.Brackets`, via `UI.SlotSelect`),
  never a gold rim. Spacing `UI.Gap` (6 px). Button variants: `primary` (the ONE light button of a group, near-white
  fill + black text; also the open TabBar tab) / `gold` / `secondary` (dark) / `danger` (dark + red text: Sell, Reset,
  KICK) / `ghost`; inside windows T.Green / T.Orange / T.Red become primary / gold / danger by themselves (do not pass
  a `variant` field in the props table: props are set on the button). No thick strokes (`UI.Stroke(x, T.Edge)` turns
  into a thin Line inside windows; a UIStroke on a TextLabel/TextButton needs ApplyStrokeMode Border or it outlines
  the text). Text through `UI.Label(parent, text, style)`; grid cells are `UI.ItemSlot` (icon + badges, NO name
  labels: the name goes in the tooltip and the details popup). HUD v2 (0.1.308-0.1.309): Level liquid orb + 2x2
  mastery orbs bottom-left (`UI/Orbs`), HP / SP bottom centre, round Haki ring icons above them, skill list on the
  RIGHT edge, party list top-left with colour dots (`UI/PartyColors`, same dots on the World Map), no window hotkeys
  except M; Sailors + Party + Crew = one "Crew" window (tabs). Studio layouts can copy `StarterGui.UITemplates.CubeFrame`. Check UI changes with the harness + `lune run tools/ui_render.luau build/ui [bg] [shot]` (headless Edge, PNGs).

- Real-limb shapes (0.1.366, owner: "no fake arm, stretch the REAL arm"): `Controllers/LimbRig` (started by
  `Controllers/BounceFX`) is the ONLY way to stretch / inflate a player's limbs or torso. Joints: offset onto
  `joint.Transform` in PreSimulation (restored in PreAnimation, Lean method), never C0 / RigAttachments. Visible body:
  the VoxelBody blocks of that part get a local Weld GVLimbWeld (WeldConstraint off, this client only) whose C0 + Size
  follow the shape and go back to the saved offset / size (attr GVSize0, colours GVColor0) when no shape touches them.
  Every shape is a layer with a hard end; death clears them. Never fake a limb or an effect with plain box Parts that
  fade. Bounce names / rig names / Gear numbers live in `Config/Bounce` only.
- **Per-version notes (v0.24 voxel overhaul .. v0.25.160 and every 0.1.x-remake version)** live in
  `docs/Version-Notes.md`: before touching a system, grep it there for the module name (they record owner decisions,
  pitfalls and numbers). Add the note for each new version at the END of its remake section, not here.
  * Store (`Config/Store`, `StoreService`): Benefits + Boosts, Gems or Robux, for me / gift; Robux ids are 0 until the
    owner creates the products. Starter skill = Heavy Attack (`heavy = true`, `AnimClips.HeavyFor`).

  * 0.1.36-remake (owner: "study veloren, use it for the voxel map"; docs/Study-Veloren.md): `Shared/Modules/VoxelTerrain`
    = Veloren-style island generator in pure Luau (own Perlin, no math.noise / Instances: Lune and the game build the same
    island): warped radial mask, mountain range spines x ridged noise, uniform_noise rank equalisation, erosion on a
    simCell 12 grid (priority-flood fill + steepest-descent receivers + drainage area + implicit stream power + diffusion),
    `sharp` height curve, rivers (drainage >= riverArea, Manning width, jittered nodes = meanders) + lakes, columns
    (cell 6, step 2) with bicubic sim height, crags, cliff terraces, river valleys, `pads` (flat town ground), surface by
    temp (lapse with height) x humidity, 3 shades from broad marble noise, props on a jittered grid. `World/VoxelIsland`
    = greedy rectangles per (height, kind, shade): "Top" turf (surface colour down TURF 2 steps) + "Stone" below, glass
    RiverWater sheets, Kit EnvProps on their own Random (DressWorld swaps them). Admin `vterrain` "seed[:radius]" |
    "random" | "clear" (Dev tab Voxel Terrain) builds workspace.VoxelTerrainTest in open sea ahead and lands you on it.
    Parkour `tryStep`: ledges <= StepMax 2.3 hop up by themselves (VaultMin 1.3 -> 2.4). Previews:
    tools/vterrain_preview.luau -> tools/vterrain_render.py; .rbxm: tools/vterrain_bake.luau. Not checked in Studio yet.
    tools/test.luau already stops at line 85 on remake (starter ship v2 has no `parts`), not from this change.

  * 0.1.37-remake (owner: monsters stuck on walls; recast-navigation skill): `Services/MobNav` (plain module, MonsterService.Init
    -> Nav.Init(mobs)): `Nav.Go(mob, goal, now, chase)` every AI step instead of hum:MoveTo = knee-height Spherecast
    shortcut against scenery only (World / Handmade / VoxelTerrainTest; clear = walk straight + separation offset), else a
    PathfindingService path for the mob's size (radius/height from its bounding box, capped MaxRadius 4; Water cost
    huge; computed in task.spawn, MaxInflight 6), waypoints followed + Jump, re-plan when the goal moved > 1/4 of the
    way or every Repath s while chasing; stuck (< StuckDist in StuckTime) = jump + re-plan, then a SideStep, FailAfter
    = "fail". `Nav.Halt` = stand still. Wander picks `Nav.GroundPoint` (flat ground, not water, not > WanderClimb above)
    into mob.wanderGoal (followed each step, also the way home after a flee); chase, retreat, flee, leave go through
    Nav.Go. Model attr `Nav` = direct/path/wait/nopath/side/stuck. Dev tab Monster Paths (Admin `navdebug` on|off =
    neon dots). GameConfig.MobAI.Nav. Checked offline in Lune with a mock wall; not in Studio yet.
  * 0.1.38-remake: Net.FX picks the channel by kind: `Net.ReliableFX` kinds (boss Telegraph / BossCharge / BossFruit,
    SerpentRise, SeaKingRise, Lightning, ChestShake, ChestOpen, MobDeath, LevelUp, JobChange, RefineSuccess/Fail,
    HeritageMode, WeaponDraw, ShipSink, Guard) go on the reliable RemoteEvent `FXR`; everything else stays on the
    UnreliableRemoteEvent `FX` (may drop, cosmetic only: damage numbers, dust). Net.OnFX listens to both. A new FX kind
    that the player must react to, or that a state depends on, belongs in ReliableFX.

## Decisions already made with the owner

- **Cursed Fruits (all 6 in the first sea)**, original names in the form "<Word> <Word> no Mi" (owner's choice), a separate power layer (not a class):
  Fruit Mastery levels from using fruit skills, 4 skills + 1 passive each, damage scales with max(ATK, MATK).
  Fruit users cannot swim. Marines get Seastone gear that disables fruit powers for 3 s in PvP. One fruit at a time;
  uneaten fruits are tradable in stalls.

  | Name | Idea | Rarity | Kit |
  |---|---|---|---|
  | Bounce Bounce no Mi | rubber | Secret | stretch punch, bounce gatling, reflect projectiles, gear-up buff; blunt resist |
  | Blaze Blaze no Mi | fire Logia | Mythic | fire fist, flame pillar, fire dash, burn; Logia phase chance |
  | Haze Haze no Mi | smoke Logia | Legendary | smoke grip pull/root, smoke screen (enemies miss), smoke ride over water |
  | Ward Ward no Mi | barrier | Epic | barrier wall (blocks cannonballs too), barrier bash, party dome |
  | Split Split no Mi | split body | Epic | flying fist, split spin, slash resist |
  | Slick Slick no Mi | slippery | Rare | slip-away FLEE buff, slick spin knockback, evade passive |

  Drops: NPC ship sink 1-star 0.1% / 2-star 0.3% / 3-star 1%, Captain's Chest 0.5%, MVP boss 2%, plus a fruit tree spawn on
  a random island every 1 hour (owner, 8 Dec 2026; `Fruits.Drops.TreeInterval`). Fruit weights: Slick 35, Split 25, Ward 20, Haze 12, Blaze 6, Bounce 2.
  Server-wide announcement for Legendary and above. All numbers go in a config file.
- **Brawler** (fists/knuckles, combos, stuns) replaces Cabin Boy as the starting class and is a full class up to Job 40.
  At Job 10 players may switch at the Job Master; progress is saved per class; first switch free, later ones cost Doubloons.
  **Brawler Chef is renamed Sea Cook** (kicks + food buffs).
- **Pets ("Sea Companions")**: original sea creatures with 3-stage evolutions (Lv15 / Lv35 + materials), obtained BOTH by capture
  (bait when the wild one is at low HP) AND by hatching eggs from chests. Examples: gull chick -> Courier Gull -> Storm Albatross,
  hermit crab -> Shellguard -> Fortress Crab, puffer -> Spikepuff -> Urchin Lord, lantern fry -> Lanternfin -> Abyss Lantern,
  Baby Leviathan -> Sea Serpent -> Leviathan Wyrm (Secret, Doldrums).
- **Pearls** (premium-ish currency) with anti-inflation and anti-exploit rules:
  earned only from bounded sources (first-time chests, dailies, achievements, bosses; never from mob farming or Auto Battle),
  daily earn cap, sinks (5% market tax + listing fee, fruit storage, cosmetics, class switch, refine protection).
  Robux-bought Pearls are spendable in shops but NOT tradable. Trading needs Lv30 + Roblox account age >= 14 days,
  new items are trade-locked 24 h, per-item min/max price bands, no direct Pearl gifting (escrowed stalls only),
  a separate ledger DataStore for every Pearl change, auto-freeze on abnormal earn rates, idempotent `ProcessReceipt`.
  Real Game Passes are Robux-only; offer "Pearl versions" of the same perks instead.
- Owner exception (4 Dec 2026): the Bounce fruit's forms may be named **Gear 2 / Gear 3 / Gear 4** (owner: other games
  use it); **Gear 5** too (owner, 11 Dec 2026: "ชื่อ Gear 5 จะใช้ด้วย"). Owner exception (7 Dec 2026, 0.1.186): the world's ruling power is the **World Government**, the authority
  above the Navy / Marines (it ordered the Inkwell archive raid to erase the old history, Relic Seeker); the owner chose
  it after being warned it is a One Piece name. Owner exception (8 Dec 2026): the fruit lines use the source-story names
  **Paramecia / Logia / Zoan** (`Config/Fruits` `F.LineNames`), chosen after the same warning. Owner exception (10 Dec 2026):
  the armada boss (was Iron Armada Admiral / Don Gorrack) is named **Don Kriex**, chosen after being warned it is one
  letter from a One Piece character. Owner exception (11 Dec 2026): the rubber fruit's moves use the source-story move names **Pistol / Gatling / Bazooka /
  Axe / Rifle**, Gear 2 variants **Jet <move>** + dash **Soru**, Gear 3 variants **Gigant <move>**, and the Blaze fire fist **Hiken**
  (owner, after the warning: "ใช้ชื่อตามนี้ไปเลย อยากให้ผู้เล่นได้สวมบทบาทอะไรที่มันเหมือน"); the fruit itself stays Bounce Bounce no Mi (never Gomu). Everything else stays under the IP rule. Skill Tree: 4-6 nodes per skill in sea 1, more nodes in seas 2-3.
- Monetization: both cosmetics and convenience. Friend playtest target: by the end of November 2026.

## Status

Done: Brawler + Sea Cook + per-class progress, all 6 Cursed Fruits, Pearls (shop, Pearl stalls, ledger, Robux receipts),
Sea Companions (capture, eggs, evolution, follow/attack), quests + tutorial, chests, swimming,
daily quests + achievements + titles (`ProgressService`, fed by `QuestService.Event`), 3D-rendered icon pack,
models v2 for pets (18) and fruits (6) (`AssetService`), map art pass up to v0.10.3 (materials, animated ocean,
day/night lighting, wind wisps + leaves, stylized env kit: trees/pines/palms/bushes/boulders, layered rock-cliff hills with
grass caps, red Red Line cliffs, scattered plants with petal flowers, painted grass texture).
Bump `GameConfig.Version` on every change: the owner checks it bottom-right in game to confirm Rojo synced.
Keep `progress.md` (Thai, for the owner) up to date with every version: snapshot, awaiting-test list, version history, next up.
The owner updates by double-clicking `update.bat` (git pull) on Windows, then Stop/Play in Studio.
Owner's standing instruction (18 Nov 2026): push every finished change to `main` as well as the session branch
(`update.bat` only pulls `main`), without asking each time.
The owner tests in Studio and sends screenshots; previews of new art are rendered in Blender (bpy) from the real GLBs
(see docs/screenshots/*.png) before shipping. Owner feedback is visual and blunt: iterate until they say it is right.

## Next up

0. **REMAKE (owner, 27 Nov 2026)**: Deepwoken-feel overworld remake IN THIS PROJECT (new DataStore name, own branch,
   friend playtest postponed until the new core works). No Job classes (Field Job Mastery + Talent cards instead),
   new 6-stat set with a 300 cap, Origin + weapon picked at character creation, any weapon for anyone, bigger world.
   Master plan + phases R0-R8 + IP name map: `docs/Plan-Remake.md`; movement/combat picks: `docs/Plan-Movement-Combat-v3.md`.
   Items 1-4 below are from before the remake.
   BRANCHES (owner, 27 Nov): remake work lives on branch **`remake`** (push it there, NOT to main); `main` = the current
   game (only its own fixes). The owner switches the mirror folder with `update.bat` (-> main) / `update-remake.bat`
   (-> remake). Keep each .bat byte-identical on both branches (git swaps a running .bat otherwise). The remake uses its
   own DataStores (`GV_*_r1` names in GameConfig / Pearls) and Version strings ending in `-remake`.
   NEVER check out `remake` (or `main`) itself in a session worktree: git refuses to check out a branch another worktree
   holds, so the owner's .bat (and Rojo, which serves the owner's folder) would be stuck. Work on a `claude/...` branch
   and `git push origin HEAD:remake`; to test in Studio, `git pull` inside the owner's folder only while it is on
   `remake` (a pull while it sits on main merges remake INTO main: happened once, fixed with `git branch -f main`).
   Remake answers so far: docs/Plan-Remake.md sec 12.
   Remake per-version notes (R1a 0.1.1 .. now): `docs/Version-Notes.md` section "Remake" (append new ones there).
1. Wait for the owner's verdict on v0.10.3 (hills/flowers/grass); fix what they point at.
2. Voxel art pass: monsters DONE v0.11.0 (voxel_monsters.py; AssetService sizes = shape base x style.scale,
   MonsterService.RefreshModels swaps placeholder island mobs). Pets + fruits DONE v0.11.1 (voxel_pets.py).
   Still to do: animation + VFX week (see docs/PLAN-week.md).
3. Per-skill icons (render_icons.py), Seastone gear for Marines, fruit skill VFX polish.
   Owner (23 Nov): every fruit / skill pass also makes the existing animations + FX prettier and smoother (anticipation,
   follow-through, eased tweens, no popping particles).
4. Playtest fixes (fruit Dash feel, pet follow, swim animation, quest flow). Friend playtest target: end of November 2026.

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.
Scope = src/ + docs/ (.graphifyignore). graphify-out/ is gitignored except the docs' semantic cache
(graphify-out/cache/semantic, the costly LLM reads) and .graphify_labels.json (community names): the cloud setup script
installs the CLI (`uv tool install graphifyy`) and runs `tools/graphify_rebuild.py` (no LLM: AST for code + cached
docs, ~2 s). After editing docs run `/graphify . --update` in Claude Code and commit the new cache files. On a PC
without the CLI the hooks in .claude/settings.json do nothing. The same setup script installs the 4 plugins named in .claude/settings.json (cloud sessions do not add
third-party marketplaces by themselves).

Rules:
- When graphify-out/graph.json exists, run `graphify query "<question>"` before your first grep, search or source-file read for a codebase question, and put this rule in every subagent prompt that explores code. Read raw files only for lines the graph or an earlier read already located. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. When the answer is under a Markdown heading, `graphify section "<heading>"` prints that section's text, so the .md need not be opened. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
- A committed graphify-out/graph.json is rewritten whole on every build, so a large diff to it in a pull request is expected. Do not flag it as churn or suggest skipping the graph rebuild or its hooks.
