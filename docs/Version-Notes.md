# Version notes (moved out of CLAUDE.md, 4 Dec 2026)

CLAUDE.md has a size limit, so the per-version notes live here. They are still the record of what was built and why:
read the section for the system you touch (`graphify section "<heading>"` or grep for the file / module name).
New version notes go at the END of the remake section.

## Main game, v0.24 - v0.25 (voxel overhaul onward)

- **v0.24 voxel overhaul (owner, 18 Nov 2026): EVERYTHING is voxel from now on** (characters, map, ships, UI, FX). New art
  defaults to blocks. Reference clips: a voxel pirate game (only the genre/feel, never its names or assets).
  * Title menu (`UI/Menu.lua`, GameConfig.TitleMenu): PLAY / CHARACTER, 3 slots (`Looks.Slots`; slot 1 = old key `p_<id>`,
    others `p_<id>_s<n>`), creator with color wheel. `Players.CharacterAutoLoads = false`; `Net.SetGate` refuses every
    request not marked `open` (4th arg of Net.Handle) until `MenuPlay` loads a slot; `DataService.Loaded` fires then
    (hooks that ran on PlayerAdded now use it). Respawn = `PlayerService.Respawn` (LoadCharacterWithHumanoidDescription +
    `Shared/Modules/VoxelChar.Apply`), never `player:LoadCharacter()`.
  * Looks (`Config/Looks.lua`): styles + hex colors (Color 1/2 per part, skin). Faces = images from `tools/gen_faces.py`
    (`Config/FaceImages`, eye layers white/iris/iris2/over, mouths untinted). Heritages: Islander, Skyborn, Tidekin,
    Beastkin, Oni, Cinderwing (0.1%, locked look, FLAME/CALM via `HeritageMode`, key V since v0.24.8: G is Guild). Never use One Piece race names
    (Skypian, Fishman, Mink, Lunarian...). Spins: slot spins + account bank (`acct_<id>` key, `Config/Spins` products).
  * Preview any look offline: `lune run tools/export_char.luau build/GrandVoyage.rbxlx out.json lineup|styles` +
    `python3 tools/blender/render_parts.py -- out.json out.png three` (also ships: `tools/export_ship.luau`).
  * UI: `UI/PixelUI.lua` pixel font (Enum.Font.Arcade = Press Start 2P) + text scale 0.56 + square corners on every
    PlayerGui; UI sounds `Blk*` (`tools/gen_ui_sfx.py`, Sounds `prefer`). The UI harness snapshots the menu screens too.
  * FX: `Controllers/Voxels.lua` (Blocks = real cubes, Pixels = square particles); VFX swaps every texture for its
    `px_` twin (`tools/gen_vfx.py`). Monsters die by toppling then dissolving (`CreatureAnim.deathFall`, server keeps
    the body 2.6 s).
  * Map: `World/Voxelize.lua` runs at the end of WB.Build (balls -> cubes, cylinders -> posts / plus prisms, wedges ->
    invisible collider + visible block steps); env meshes from `tools/blender/voxel_env.py` (same Env_ names);
    pixel materials `tools/gen_pixel_materials.py` + `PX=1 python3 tools/gen_materials.py --project`.
  * Ships: stepped block prow, square beams; Dinghy <= 7 rows (starter 3x6), NPC crews (`ShipService.addCrew`);
    player shots lead the aimed ship and hit by hull footprint.
  * v0.24.6: in-game MENU button (Menu.Start one-time setup, Menu.Open re-runnable; server `MenuReturn` saves +
    releases the slot), creator orbit camera (drag/wheel/pinch), menu text grown + fitted (growText), PixelUI fits
    fixed-size text into its box (TextScaled + size cap 0.74x), HUD status/currency = soft fading panels, heritage mode
    slot left of Dash (HUD), generic `Controllers/Flight` (Flight.Allow(source); Cinderwing `fly = true`; hold Jump in
    air, Q = barrel roll), manual-mode aiming (`Combat.AimInfo`: skills fire along the pointer/crosshair, server takes
    `dir`), `Controllers/Crosshair` pixel "^" with Shift Lock, quiet pickup sounds + `BlkLevelUp` chime.
    Developer Products to create: `docs/DevProducts.md`.
  * v0.24.8: `Controllers/HeritageAnim` animates heritage blocks on every client (wings beat when flying/airborne +
    `BlkFlap`, Beastkin tails sway, ears twitch per side, Tidekin fins ripple; horns/back flame rigid): VoxelChar pieces
    named Wing/WingTip/Tail/TailTip/Ear/Fin are hidden locally and anchored copies are posed with BulkMoveTo.
    Slot 3 is locked until bought (`Spins.SlotUnlock` product, `DataService.GrantSlots` on `acct_<id>`, `MenuUnlockSlot`,
    push `SlotUnlocked`). Spins 29/85/140/429 R$. Reset Stats removed from the Store. Dev tab Heritage picker (Admin
    cmd `heritage` "Id:variant"). Party = horizontal strip under the character card (`HUD.partyBar`), quest below it.
    Creator: hold right mouse to orbit (MouseBehavior LockCurrentPosition). MonsterDie prefers soft `BlkMobPop`.
  * v0.24.9: player-facing name is **LarpTales: Voxel Seas** (`GameConfig.GameName`, menu logo `GameConfig.LogoLines`);
    files, Rojo project, DataStore names and log prefixes keep "GrandVoyage" (renaming them would lose saves).
    Store fixes: cancelled Robux prompt clears the pending gift (PromptProductPurchaseFinished), Boss Respawn refused
    while `BossService.DownCount() == 0` (token if it changes mid-purchase), receipt mark kept on a failed save (no
    double grant), gift recipient saved too; MenuUnlockSlot refuses an already-unlocked slot.
  * v0.24.10: every Developer Product ID is filled in (Store, Spins, Gem packs) (`Spins.SlotUnlock` = 3733442306 since v0.24.11). Creator Hub "Managed pricing" can change what a player pays, so Robux labels use `UI/Prices.Apply(productId,
    fallback, fn)` (GetProductInfo PriceInRobux, cached) instead of trusting the config `robux` number.
  * v0.24.12: menu edits (look, Heritage spins, bank spins) go to a server cache in DataService (`menuCache`,
    `bankTake`) written in the background (`FlushMenu`, one write per key per 6.5 s; the slot being played rides along
    with the Load write): DataStore's per-key write limit made quick respins lag. Client roulette starts instantly.
    Aura on a roll = pixel ParticleEmitters on the preview's body blocks. Menu stays faded until char "Voxelized".
    Cinderwing CALM flies 25% faster (Flight modeK). HUD: soft ring disc, `HUD.boostRow` under the EXP readouts
    (boost timers), party strip + quest moved below the level badge. `Controllers/QuestPath`: yellow tile trail to
    State.questTarget (PathfindingService, straight-line fallback). Knockback: `MonsterService.Knockback(mob, from,
    dist, power)` (LinearVelocity plane skid, AI paused, walls/cliffs/sea respected; bosses/huge only for power >= 2.4
    at 45%), CombatService opts.knock on combo finishers, crits (2.5), last hit of damage skills; `Knockback` FX = dust
    + scuff lines. Coin loot no longer plays the Legendary jingle; Coin -> `BlkCoin`, item pickup -> `Pickup`/`BlkPouch`.
  * v0.24.13 (owner): players see **Race** (never "Heritage") in every text; code, attributes, saves keep heritage.
  * v0.24.14: Store boosts are ACCOUNT-wide (`DataService.Boosts/AddBoost` on acct_<id>; old slot boosts migrate on
    load). Respinning a non-Islander race asks YES/NO (`Menu.Ask`). Creator orbit: left drag grabs the model, right drag
    looks like Roblox's camera (opposite yaw). Skill icons: `tools/gen_skill_icons.py` (32x32 pixel-art recipes per skill,
    bevel + outline + class/fruit tile, 8x) -> `Config/SkillIcons` (upload_images.py), used first by SkillLook.IconId;
    a new skill needs a recipe there. Seastone gear: items with `faction = "Marine"` + `seastone = { chance, seconds }`
    (SeastoneBracer in the General Store, SeastoneShackle from big Marine ships); InventoryService refuses non-Marines
    and fruit users; FruitService.TrySeastone uses the best equipped piece (no gear = no seal), `SeastoneSeal` FX.
  * v0.24.15: `Swim` / `SwimIdle` R15 clips (CharAnim plays them while Swim.IsSwimming). Pets: lazy follow (wait close,
    trot after at 7 studs, face the walk). Dash skills: server pushes `SkillDash` and the caster's client slides
    (LinearVelocity, 60 studs/s, matches the hit timing) instead of a server CFrame teleport. `Controllers/WorldCull`:
    untagged anchored scenery of far islands is parented to nil locally (distance by quality preset, batched, nearest
    first; instant restore when the camera/character is within 120 studs of a hidden island). Tagged things and
    anything inside a tagged model or holding a ProximityPrompt are never culled: tag new gameplay props.
  * v0.25.0: NPCs are VoxelChar previews (`ModelFactory.NPC`: outfit by title keyword table NPC_STYLE, hair/eyes/skin
    hashed from the name, voxel hats, NoVoxel, root = HumanoidRootPart 2.6 above the feet). WORLD_VERSION 13.
  * v0.25.1: `Controllers/FruitFX` (one function per fruit skill id, called from VFX handlers.Skill for "F_" ids).
    Bosses: pixel tile Telegraph (default kind) + `bossCharge` (line telegraph, LinearVelocity run, playersInLine hits,
    `BossCharge` FX) alternating with the slam. `MobSpawn` FX (fade-in via LocalTransparencyModifier), fruit spawn
    glow column + px emitter, `VFX.LootMagnet` (called by HUD.FlyLoot), `Controllers/Footsteps` (run dust, swim splash).
  * v0.25.2: PixelUI `untint`: a colored UIGradient on a text object with a background is moved into BackgroundColor3
    (gradient keeps only the shade ratio), otherwise the gradient tinted the text = "hollow" letters. `UI.Colored`
    (rich text) + `UI.StatColor`; class names in class color, guild in faction color. `UI.Announce` posts to the chat
    (RBXGeneral DisplaySystemMessage), banner only as fallback. Windows hide PlayerGui.TouchGui while open. Compass is
    fitted between the MENU button and `CurrencyRow` (Readability fitCompass). Quest.Dialog: NPC found by model name
    (tag NPC) -> camera close-up within 34 studs (restored on close / walking 8 studs), ViewportFrame portrait,
    cyan hologram when far, `Talk` blips (BlkTalk) pitched per speaker. Owner decisions: boss charge stays; Seastone
    gear required to seal; guild war answers in docs/GuildWar.md section 6.
  * v0.25.3: icons are PIXEL ART now: `tools/gen_pixel_icons.py` (transparent 32x32 recipes, same names as
    Config/Icons + new: dash flame calm auto manual graphics audio interface autobattle developer merit + monster
    materials) -> assets/icons -> upload_images.py -> Config/Icons. UI.Button turns a leading emoji with an icon into
    an image at the left. Never draw a straw hat (One Piece): "hat" is a tricorn. AUTO button reads AUTO / MANUAL.
  * v0.25.4 (owner): first class switch at Job Lv.5 (`GameConfig.JobChangeLevel`); Daybreak quests: T08 Job Lv.5 on
    tigers -> T09 Job Master -> new T09B Boar Hunt -> T10 bandits (Quests.SaveVersion 3 shifts saves at step >= 10).
    Boars passive, bandits `aggroRadius = 14` (Monsters def field read by findAggroTarget).
  * v0.25.5 (owner): fruits v2 = `fruit_v2(kind)` in tools/blender/voxel_pets.py (shape tells the power: flame
    tongues / cloud puffs / hex-grid crystal shell / rubber bubbles / floating slices / oil drop; crease shading from
    nearest-vs-second-nearest lobe distance). Pixel icons fruit_* match. Do not copy the reference fruits' exact swirl.
  * v0.25.6: `Controllers/ShiftLock` (Left Shift / mobile LOCK button; skipped when Roblox's own MouseLockSwitch is
    on; released while `UI.AnyOpen()`). MENU button hidden while a window is open. Reset Stats back in the Store
    (product 3733424822). PixelUI TEXT_SCALE 0.82, MIN_TEXT 12. "knuckles" icon = a fist. HUD target bar only while
    its HP changed in the last 6 s or for bosses. Bag slot "Pets". Daybreak SPAWN by the campfire (WORLD_VERSION 14).
    Studio anim status line removed.
  * v0.25.7: dialog portrait = half-body ViewportFrame bust (200x230) standing out of the box's left edge (text and name
    tag shift right). M1 = 4-hit strings for every weapon (AnimClips.Weapons combos have exactly 4 clips; GameConfig.M1
    Quick 0.7 / End 1.9 x attackInterval; server CombatService.m1Gap + client Combat m1Ready/m1Swing mirror it; the 4th
    = knockback finisher). Sounds: `tools/gen_sfx_elevenlabs.py` (ElevenLabs sound-generation, key injected by the
    proxy as xi-api-key, never send the header yourself; min 0.5 s) -> assets/sfx/*.wav -> `upload_sfx.py --only ...
    --force`; replaced entries in Sounds.lua have no prefer/pitch. ElevenLabs MCP in `.mcp.json` (loads next session),
    jsfxr presets via `node tools/sfx/gen_jsfxr.js <preset> <Name>` (npm install in tools/sfx first).
  * v0.25.8: QuestService pushes the quest on DataService.Loaded (the client's QuestState ran behind the menu gate).
    Sailing zone change needs 1.5 s (Calm Belt edge flashing). Scene music = Roblox licensed tracks (APMOfficial /
    DistrokidOfficial, find with toolbox-service marketplace/3 + items/details; ElevenLabs Music needs a paid plan):
    Sailing.updateAudio picks MusicBoss > MusicBattle (State.lastBoss / lastCombat set in VFX Damage) > MusicSea >
    MusicNight/MusicIsland. NPC ship segments start past a sea boss. M1 Quick 0.55 / End 2.0. Crosshair PX 2. Stats:
    colored derived stats, name in title tier color. Strap bands same angle. Loot flies into the character only
    (HUD.FlyLoot = LootMagnet + sounds). NPC nameplates: UIScale by distance (28/dist), MaxDistance 160, pixel icons.
  * v0.25.9 (owner): race parts per variant: Skyborn `shape` (sparrow/swallow/owl/angel, VoxelChar WING_SHAPES),
    Tidekin `fins` (reef crest / shark dorsal / lionfish back + arm spines / manta shoulder fins), Oni horns out of the
    forehead at z -2 (in front of the bangs) rising to y 10-12 (above the hair). Preview: export_char.luau `races` mode.
  * v0.25.10 (owner reference): Store window = tabs + Gems pill on top, big item cards left (UIGridLayout in a
    Scroll), detail card right (big icon stage, name, desc, big BUY buttons). Entries share one shape in
    Panels.PearlShop `entries()` (kind store / gemshop / pack); the picked card per tab is kept in `storePick`.
  * v0.25.11 (owner): islands spread north/south (`Islands` x + z; x still grows with level for SeaZones.Segment),
    Lane.HalfWidth 2000 (wide windy sea), World.HalfZ 3800, WORLD_VERSION 15. WorldBuilder builds a generic island at
    z 0 and then moves its parts + CFrame/Vector3 attributes by z (Daybreak stays at 0,0). Runtime code must add
    `(island.z or 0)` to every island offset (spawns, bosses, arenas, compass). `buildIslets`: sea stacks, sandbars,
    wrecks between islands (own Random + Kit.WithRng). Ocean water is tiled in z (parts max 2048). Map window = 2D.
  * v0.25.12 (owner): Store icons are pixel art `st_*` (gen_pixel_icons.py, tiny 3x5 font `text`/`badge`), entries name
    them in Config/Store / Pearls (`icon = "st_exp"`; packs read icon/name from client PearlsCfg.Products by index).
    `UI.VoxelEgg(parent, eggId, size)` = block egg in a ViewportFrame (returns vp, setTilt). Pearls.Shop `bulk = {1,10,30}`
    -> PearlShopBuy `qty`. HatchEgg `count` (<= 10, stack, roster room) returns `{ species, egg, capped }`;
    `Panels.HatchReveal` wobbles + pops each egg. PetS.Add(..., quiet) skips the per-pet banner.
  * v0.25.13 (owner): `UI.Sparkles(frame, color, n, {float, z, star})` = floating pixel squares + twinkle stars (one
    throttled RenderStepped per layer); every UI.Window gets corner glows (BgGlow) + two sparkle layers at ZIndex 20
    (body is 21), the title menu a full-screen layer. Store data is cached in Panels.PearlShop (`render(false)` redraws
    only: re-requesting on each click hit the Net throttle and the Gem packs vanished). Eggs `stack = true`;
    HatchEgg counts/removes across every entry (RemoveItem). PearlShopBuy checks bag room before Spend.
    VoxelEgg: surface blocks only, 2x2 spot blobs, highlight patch, Golden band + neon jewels. Wings `lift` (upper back).
  * v0.25.14 (owner): `Services/KnockdownService` + GameConfig.Knockdown: lethal MONSTER damage (DamagePlayer without
    info.killer) -> char attribute Downed, Health 1, PlatformStand, RevivePrompt (other players hold 3 s -> 30% HP),
    bleed-out kill. Combat.MonsterHit on a downed player -> TryExecute (Telegraph circle, kill after the wind-up);
    MS.Damage -> OnMobHit: another player's hit interrupts (knockback + re-target). CombatService `alive()` excludes
    downed players (no attacks, not a PvP target), no regen while downed. Client push "Downed" overlay + GiveUp request.
  * v0.25.15 (owner): worn gear = WeaponService `OUTFIT[itemId]` blocks ({ limb, size x limb, offset x limb, color };
    "Head" means VoxelHead) rebuilt when `OutfitKey` changes (1 s sync loop). Voxel item previews: `tools/gen_icon_voxels.py`
    (pixel icons -> Config/IconVoxels, run-length rows + palette, self-checked) -> `UI.VoxelIcon(parent, icon, size)`;
    Bag detail + Store stage use it; `UI.ItemIconName(def)`. Re-run the generator after changing pixel icons.
  * v0.25.16 (owner: sounds felt the same): ElevenLabs StepGrass/Wood/Sand/Stone (Footsteps plays by hit.Material,
    mutes Roblox's root "Running" sound), ImpactThump under every Damage FX + Crit layered on crits, Knockback FX ->
    FinisherBoom.
  * v0.25.17 (owner): HUD menu tiles get UI.Sparkles + UI.Shine. On a ship, Combat.CastSkill always aims (no target
    needed) and CombatService's aimed branch calls `ShipService.SkillHit` (hostile ships in the line). NPC crew =
    static monsters (MS.Spawn opts.def + opts.model, `ShipService.crewDef`: area island level + 5/tier, stats from the
    closest monster), unwelded before die() anchors them, `MS.Forget` when the ship goes. Boss/special monster hits push
    "Knock" (client LinearVelocity burst, or Flight.Shove in the air); flight landing ray ignores workspace.Monsters.
    Fly / FlyIdle clips (CharAnim prefers them over swimming). Combo swings crossfade (fade 0.1/speed). ShiftLock turns
    the body at Camera-1 (before the camera). Vanity: settings.hideGear (Bag GEAR ON/OFF) skips WeaponService OUTFIT.
  * v0.25.18 (owner): Hunts = `Config/Hunts` + ProgressService (HuntStart / HuntAbandon / HuntClaim, p.hunt
    { id, progress } fed by the Kill event, sent in the Profile push); Quests window tab "Hunts" (renderHunts two-pane
    layout), HUD HuntCard under the tracker (Quest.lua). `UI.Bar(..., start)` = initial ratio (progress bars pass 0).
    Monster types: `Config/MonsterTypes` (kanji + color), Monsters.lua TYPE_OF / STARS / STYLE set def.mtype, stars,
    atk/attackSpeed/moveSpeed/attackRange, hitBonus, critChance, stunChance (CombatService.MonsterHit + push "Stun").
    Nameplate: TypeBadge + stars in the subtitle. Keep non-monster tables out of Monsters (tests walk every entry).
  * v0.25.19 (owner): sea map tiles = island emblems `isl_<IslandId>` (tools/gen_island_icons.py, 64x56 pixel scenes
    with a blank ribbon the UI writes the name on; uncharted = dark ImageColor3 + "???"). gen_icon_voxels skips isl_/st_.
  * v0.25.20 (owner): hand-laid islands go through `WorldBuilder.LAYOUTS` (island.layout -> module + seed): burn the
    generic build (keeps Kit.rng), build the module on its own stream with `layoutApi` (base, makeCtx, npc,
    standardNPCs, dock, shipyard, placeChests, banner...), then the usual z shift. `World/ConchBay.lua` = first one
    (garrison plateau via L.Tiers, conch towers, market street, town grid, long pier). Renders: export_island +
    recenter x/z to 0 before render_island.py (its shots assume the origin). Daybreak SPAWN by Rowan (WORLD_VERSION 16).
    Client CharacterAdded resets CameraType/CameraSubject (camera stuck in the air after Reset).
  * v0.25.21 (owner): islands after the first get `island.yaw` (Islands.lua: local +Z faces the previous island) and
    their offsets are stored turned; `island.localOffsets` keeps the unturned ones, which WorldBuilder swaps in while
    building, then turns + moves the island with one CFrame T (parts + CFrame/Vector3 attributes). Render scripts must
    un-turn by -yaw. Bounty Board / Guild Registrar / Job Master only on Daybreak + Epilogue. ConchBay: own NPC spots,
    grandStairs (one straight flight + landing), scenery(), boss in the garrison yard. NPC plates: icon only beyond
    Interact NEAR (22 studs from your character). HUD: menu fold tab (▶/◀), quest tracker fold (◀ -> scroll button,
    Quest.collapsed hides the hunt card too), tracker texts truncate.
  * v0.25.22 (owner, concept overhead/aerial/market shots): Conch Bay is terraced: quay 7.6 (stalls, T pier) -> T1 +7
    -> T2 +14 -> garrison plateau +21 (open sand courtyard, two tapered blue towers with outside spiral stairs, the tall
    one on the axis so it shows from the market). Boxes are taught to ctx.height (`withRects`). Walk check without
    Studio: `python3 tools/island_local.py export.json local.json <x> <z> <yaw> "x,z x,z ..."` (also recenters + un-turns
    the export for render_island.py, ONLY=conch shots). Menu fold tab is placed from menu.Position (root UIScale).
  * v0.25.23 (owner): Anim.Stop stops even when IsPlaying is false (a loading track kept the fly pose after landing).
    Prompt card = 1.35x, centered at the NPC nameplate's height (plate hidden while shown). ShiftLock = native feel:
    UserGameSettings.RotationType CameraRelative + AutoRotate (never snap root.CFrame: it jittered). MENU -> Ships =
    `SummonShip` (call the active ship at a dock <= 400 or where you swim; again = store) + `SetActiveShip`; the
    Shipwright window only edits / picks the active ship. Downed players drop out of Flight (PlatformStand tumble).
    Conch Bay mobs on the terrace streets (houseRows ignores ctx.free so spawn reservations keep the houses).
  * v0.25.24 (owner): `World/Marmalade.lua` (LAYOUTS seed 20261123): paved town + long boulevard (planters, lamps)
    from the south quay to the raised town hall (blue roof + dome) and clock tower, 3 house columns a side, forest hill
    with orange groves, winding coast paths, shore boulders, decor circus ship + gangplank (our own look). The base's
    grass mounds under the town are removed (match by Size/Material/CFrame: Lune's bake has no default Part.Position
    or Shape). island_local.py handles ramps (tilted top faces). Render: ONLY=marm.
  * v0.25.25 (owner): Flight lands on ANY ground contact unless Jump is held (the old vel.Y test kept you flying along
    the ground when the camera looked up = "fly pose after landing"). ShiftLock offsets the CAMERA in its own space at
    Camera+1 (Humanoid.CameraOffset is body space and wobbled with the one-frame-late body turn). Knockdown = ragdoll
    (server swaps body Motor6Ds for BallSocketConstraints, client ChangeState(Physics) + limb collisions), HP creeps
    back and you stand at Knockdown.StandAt (10%) after RecoverSeconds; no bleed-out. Low-HP red edge pulse in
    init.client. Island name billboards disabled (ChartsView). Harbor faces the next island: `island.yardAngle`
    (WorldBuilder.yardAngle) turns the shipyard group (with its own Shipwright NPC) and the east dock with
    `turnGroup`; layouts/standardNPCs no longer place a Shipwright (Daybreak keeps its own). Conch Bay + Marmalade
    drop the base's grass mounds; Marmalade's circus ship lies off the south shore (SHIP_Z) with a pier.
  * v0.25.26 (owner: fly pose + shift-lock shake came back after a while): Swim forced the humanoid into Swimming and
    nothing took it out on land (swim pose on land, swim turning vs Shift Lock): out of the water -> Freefall. Combat
    `turnTo` skips body snaps toward targets while MouseBehavior is LockCenter. Dash: `VFX.Afterimages(char, dur,
    every, color)` ghost copies of the visible blocks (own dash local + instant, others from the Dash FX `char`),
    more wind streaks, Speed 120 / Duration 0.14, FOV kick, hard stop (horizontal velocity zeroed) + skid puff.
  * v0.25.27 (owner): one Dash everywhere (Combat.Dash; in flight = Flight.Shove along the camera, same cooldown,
    trail and Dash FX; the barrel roll is gone). Afterimages keep the character's own colors; no hard stop (momentum).
    CharAnim sweeps Fly/FlyIdle/Swim/SwimIdle every 0.5 s while neither flying nor swimming. Shipyard snaps to the
    island side (east / north / west, never the south front) nearest the next island, parallel to the island; docks
    stay at local +-x. NPC plates: holder anchored bottom-center (distance UIScale shrinks toward the head), far
    icon >= 0.65 scale and on the bottom row.
  * v0.25.28 (owner): Anim's 3 s "asset did not load" swap stops the old track first, and Anim.Stop also stops every
    playing track whose Animation.Name matches (orphans kept the fly pose forever). UI v2 = pixel-art fantasy RPG UI
    (owner reference "Pixel UI & Icons"): indigo Theme + `T.Bevel` / `T.Trim`, `UI.Bevel(frame)` (light inner ring),
    `UI.Shade(c, k)` hue-shifted light/dark + `UI.RichFill(c)` for bars, window = bevel rings + gold rivets + title
    plaque centered on the top edge (AutomaticSize + UIPadding; the HTML snapshot renderer ignores both), buttons with
    a top shine line + bottom lip, item tiles (`UI.RarityStyle`) = dark slot tinted by rarity + bright rim + glow
    aura, menu tiles the same. Fonts: Display/Bold/Number = pixel, Semi/Body = Builder Sans Bold (PixelUI leaves
    BuilderSans text alone). AUTO/MANUAL + UI.Toggle = sliding switches.
  * v0.25.29 (owner): HUD.MENU entries carry `bg` (gradient pair), `fx` (particle theme) and `stripes` (Guild pennant);
    `UI.DressMenuTile(tile, it, n)` applies them to the HUD tiles and the MENU window tiles. UI.Sparkles opts: icons
    (pixel icon names), iconFrac, iconColor, plus, bubble, color2. Pixel icons: bag = backpack, new `shop` storefront
    ("🛍️" -> shop). HUD layout (PC, `HUD.bottomCard`): framed character card bottom-left (class • faction header, no
    big name) beside the hotbar (`HUD.hotbar` shifted right), quest tracker top-left with the party strip following
    the tracker/hunt card, framed currency pills top-right; phones / compact keep the old top-left card.
    v0.25.30: hotbar left-anchored at x 536 beside the card; bottom card only when canvas.X >= 536 + measured hotbar
    width + 24 (re-laid out on its AbsoluteSize change; pcall: the Lune harness has no AbsoluteSize); party strip =
    PARTY button only (HUD.partyWidth), 60 px under the collapsed quest button; no dark disc behind the portrait.
  * v0.25.31 (owner): gem icons = `fgem` (gen_pixel_icons.py: wide brilliant cut, table/bezel/pavilion facets);
    mini_gem + `gem_heap` use it; packs = Pile / Chest / Trophy of Gems (Pearls.Products names + st_gems_* icons).
  * v0.25.32 (owner): humanoid monsters = voxel characters like the players. `Config/MonsterLooks` (style names + hex
    colors per monster id, `race`/`variant` = Tidekin bodies for the fish-folk, `acc` list, `held` weapon, `attack` = R15
    player clip) -> `ModelFactory.VoxelMonster` (R15 rig from a normalized HumanoidDescription, VoxelChar.Apply,
    Accessory.Wear, ScaleTo style.scale; one template per id, cloned; attrs RealModel/R15Mob/AttackClip), tried first by
    MF.Monster. MonsterService plays Roblox's default R15 idle/walk (507766388 / 507777826) + AttackClip + Hurt for R15Mob.
    Accessories = `Config/Accessories` (blocks { limb, size x limb, offset x limb, color, material }) built by
    `Shared/Modules/Accessory` (Build/Wear) for players (WeaponService OUTFIT = Accessory.Cfg), monsters and previews:
    an item whose id has an accessory shows when worn (new headgear/capes/beards in Items.lua, dropped by their monster).
    Preview: `lune run tools/export_char.luau build/GrandVoyage.rbxlx out.json monsters [row]` + render_parts.py front|three.
  * v0.25.33 (owner): WILL POWER = the downed player's own RevivePrompt (E): one try per knockdown (char attr WillTried
    = Downed stamp), chance Knockdown.WillBase + WillPerLuk x LUK (cap WillMax), success stands at WillHp (50%);
    Interact shows your own card as "Get up / Will power x%". ExecuteWindup 4 s; an execute pushes "Executed" { by,
    level } -> init.client black cut "YOU DIED" + cause + MusicDefeat (Audio.SetMenuMusic override until respawn).
    Fruits: Bag "Use" -> `HoldFruit` (model welded to RightHand, char attr HeldFruit = uid) -> State.heldFruit; a click
    (Combat routes it) opens Panels.FruitChoice EAT / STORE (`StoreFruit` = put away) / DROP (`DropFruit`: world fruit
    for 2 min, others pick it up only if PearlService.CanTrade and the entry was not TradeLocked). Fruit spawn = its own
    PointLight + soft sparks (no beam). Fruit Notifier holders get push "FruitSpawn" -> `Controllers/FruitAlert`
    (FruitTwinkle + narrator Narr_Fruit<IslandId> from tools/gen_voice_elevenlabs.py, TTS fallback with
    AudioTextToSpeech while the ids are empty: audio upload quota spent until 6 Dec 2026; "? FRUIT ?" marker).
    v0.25.34: FruitAlert dresses every CursedFruit-tagged model for all players (looping `FruitHum` via
    `Audio.Attach(name, part, range)`, spawn flash + double blink every ~2 s with Highlight/light/sparkles);
    Dev "spawnfruit" passes the tester to FS.SpawnTreeFruit(tester) so they get the Notifier alert.
    v0.25.35 (owner): "FruitSpawn" goes to EVERY player ({ knows = false } without the boost): FruitTwinkle + gold
    screen-edge blink x3 + UI.Banner anywhere on the map; narrator + marker stay Notifier-only (knows = true).
  * v0.25.36 (owner): accessory items show themselves: `tools/gen_acc_icons.py` (export_char.luau `accessories` mode ->
    3/4 flat-shaded 32x32 pixel art on a plain head/torso stand, capes seen from behind) -> `acc_<ItemId>` icons, picked
    first by UI.ItemIconName; Bag stage = `UI.AccessoryView(parent, id, size)` (blocks via Accessory.Build on a stand,
    `UI.ModelViewOf(parent, model, ...)`). Vanity per piece: settings.hiddenGear[itemId] (SetAutoSettings `gearVisible`
    { id, show }, Bag detail toggle); `WeaponService.RefreshOutfit(player)` right after equip/unequip; UI.CharacterView
    re-copies the statue when GVOutfit models / HeldFruit change. Full-screen windows scale their body (UIScale k =
    fit of the framed design size, 1..1.6) instead of stretching. Rarity tiers in UI.RarityStyle: Rare+ Shine sweep,
    Epic+ pulsing aura (`pulses`) + rim Glow gradient, Legendary+ Sparkles, Secret = dark violet + rotating rainbow
    `Foil`; `UI.RarityText(label, rarity)` rainbow text for Mythic/Secret; `UI.FruitFx(frame, fruitId, n)` = fruit
    particles (pt_swirl/flame/cloud/hex/slice/drop icons). Bag tabs text only; stall button = `stall` icon + tooltip.
    Held fruit gripped from the side. ui_render.js scales UIScale around the AnchorPoint like Roblox.
  * v0.25.37 (owner, hero-select reference): Job Master = always full screen, only the X (UI.FullPref.Job, maxBtn hidden):
    class wheel left (cycle -3..3 around `sel`, click / arrows / wheel), CharacterView center holding c.weapons[1] on a
    podium with CHOOSE (first switch) / SWITCH / CURRENT, right = role + name + stat rings (top 3 of `build`, ranked) +
    type card (`typeDisc`: kanji core, green top = beats, red bottom = weak to). Background = bright gradient of the
    class color. Classes have `mtype`, `role`, `build` (PlayerService.AutoStats reads it). MonsterTypes (v0.25.38, owner:
    PHY removed, it was only toughness): 4-cycle `beats` AGI>STR>INT>DEX>AGI (one each, even with the opposite),
    `Mult(a, b)` = Bonus 1.2 / Penalty 0.85, used by CombatService both ways. Class colors follow their type (Navigator
    purple, Doctor magenta INT, Shipwright rust STR, Sharpshooter sky-blue DEX). Ex-PHY gunners: Rifleman DEX,
    Armored Gunner STR, both keep x2.5 range via Monsters LONG_RANGE.
    Round UI pieces set attribute PxKeep (PixelUI squares every other UICorner) and use a Round stroke join (a Miter
    join fills the corners = a square box around the circle; PixelUI skips PxKeep strokes). v0.25.39:
    UI.CharacterView(parent, props, { water, zoom }) frames the BODY only (before the weapon), refresh(weapon, tint);
    water = mirror (each block reflected across the plane: CFrame S*R*S, S = diag(1,-1,1), pairs updated in place())
    + ripple rings, light/ambient tinted; shiftX moves the statue off-center, onFrame(horizon) reports the water line.
    v0.25.40 Job Master: the view spans the whole window behind the columns, the sea is a UI gradient frame from the
    horizon down (class color), CLASS_FX pixel particles per class on the backdrop; no wheel-scroll class cycling.
    v0.25.41: CharacterView opts zoomStart / shiftY (Job Master 1.5 / 0.07 keeps the feet above the button), ripples
    = rings of small blocks (a cylinder is a solid disc). Item previews (Bag, Store) have no focuslines rays and no
    rarity jingle on open. Class card lines have fixed heights (the HTML renderer ignores AutomaticSize).
  * v0.25.42 (owner): shop cards = Panels `shopGrid` / `shopCard` / `byRarity` (Shop, Stall buyer, StallSetup: price box
    on each card + PICK, then OPEN STALL); Dev (Studio or CreatorId) skips the Gem stall gates in MarketService.StallOpen.
    `Controllers/NpcLife`: NPC blocks breathe + wave (limb = rest position in root space) via BulkMoveTo, `NpcLife.Face`
    from Quest.Dialog. UI.Bevel lives in a `BevelHolder` Folder (list layouts skipped it -> Guild content fell down).
    Ship crew: figure blocks weld to the figure's main part, which rides a `DeckWeld` (C0 in ship-root space);
    ShipService `crewStep` (Heartbeat) walks provoked crew across the deck to fight (one hit -> all crew, `ship.boarded`
    = no volleys, no steering), helmsman dead = ship stops, no gunners = no volleys. Crew tagged `ShipCrew` (client
    `Combat.mobList`). Hulls: CombatService target kind "ship" (`ShipService.NpcShipOf`, SHIP_HIT 0.6 x atk), manual
    swings hit an NPC hull in reach, aimed skills hit ships from anywhere. Combat `onShip(true)` = your own ship only.
  * v0.25.43 (owner): buy buttons green when affordable, red when not (Shop recolors on profile change). Stall booth:
    posts behind the seller, awning slopes toward buyers. Interact hides a prompt card when the camera is > 45 studs
    away and says "Manage" on your own `Stall_<UserId>`; the seller's trigger opens StallSetup = editor of the open stall
    (`StallAdd` / `StallRemove`, sold/removed slots stay qty 0 so buyer indexes hold; MarketService checkItem / payFee /
    escrow / giveBack shared with StallOpen). Stats header: name / class / levels centered; combat card fixed 3x4 grid.
  * v0.25.44 (owner): `Controllers/Hotkeys` = every rebindable key (Actions list: Skill1-12 default E R F Z X C then
    1-6, Dash Q, Auto T, Target Tab, Race V, window keys, Stats = Y), one ContextActionService binding at High priority
    (Roblox's camera sank I / O = dead Bag key), `Hotkeys.On(action, fn)` (fn returns false = pass the key on),
    overrides saved as Settings.Values.keys "Action=Key;..." (server allows 600 chars for "keys"). Skill keys pass E
    to a shown prompt card (`Interact.AnyShown`) and E/F to Sailing on your own ship. Settings tab "Hotkeys" (rebind +
    Reset all, pixel icon `keyboard`); Auto Battle settings = `Panels.AutoBattle` from the gear right of AUTO/MANUAL
    (removed from Loadout). Cinderwing = `greatWings` (VoxelChar: spread bird wing GREAT_SPREAD folded back 0.9 rad
    around a shoulder hinge; pieces GreatWing/GreatWingTip), HeritageAnim kind "great" unfolds (GREAT_FOLD) + slow deep
    flaps when flying/airborne. Preview: export_char.luau `cinder` mode (folded + spread, front + back).
    v0.25.45 (owner: looked like a butterfly, too big): GREAT_SPREAD = one tapered wing (scalloped trailing edge,
    single pointed tip), cell 0.38, top 2.5, folded 1.05 rad (GREAT_FOLD in HeritageAnim + export_char match).
    v0.25.46 (owner: still too wide, "the old one was fine"): REVERTED to the original `wings(...)` Cinderwing wings;
    greatWings + HeritageAnim "great" removed (export_char `cinder` mode left in, now a no-op). Do not bring them back.
    v0.25.47 (owner): monster types ClawCat AGI, OctofolkBrute INT, DepthsWarden DEX (Monsters TYPE_OF).
  * v0.25.48 (owner): hold-to-aim in manual mode (Combat startAim/stopAim, `Hotkeys.OnRelease(action, fn(cancelled))`):
    a held Melee/Ranged/GroundAoE/Dash key shows an AimLine + AimSpot (ClientFX) following `Combat.AimInfo` (pointer, or
    the screen center with Shift Lock), turns the body (AutoRotate off while aiming), casts on release. AimInfo's 4th
    return `dir3` aims at chest height above the pointed spot; CastSkill sends it as `dir`; CombatService `aim3` tilts
    the Melee/Ranged path + FX up/down (|Y| <= 0.8), ship hits and Dash stay flat. Auto mode / touch slots cast on press.
    v0.25.49: the CAS key-up never arrived in the owner's Studio (aim line stuck): the aim loop also releases when
    `UserInputService:IsKeyDown` says the key is up. Do not rely on CAS End alone.
  * v0.25.50 (owner): ShipService `SkillHit` / `SkillHitCircle` (skillHitList: an NPC ship you stand on is not "yours")
    called from every damage skill kind in CombatService (shipLine / shipCircle, shipDmg = 0.8 x atk x mult x hits).
    NpcLife: limbs split by side (arms |x| > 1, legs below HIP_Y), relaxed stance (arms out + soft elbows, feet apart,
    weight shift, breath), any NPC ProximityPrompt trigger -> facing until 14 studs away. Interact prompt BIG 0.9.
    WorldCull: EnvProp/EnvPart are cullable (Decor stays with Settings), Forts/Islets/RedLine/SeaFloor hide in 600-stud
    chunks. Graphics buttons quarter width (phones could only reach Low). ShiftLock LOCK button DisplayOrder 30 at
    (1,-20,1,-142), hidden while a window is open. FruitAlert `beacon`: SpawnedAt attr (FruitService) -> 60 s pillar +
    AlwaysOnTop diamond + `FruitSonar` ping every 2 s (ProSoundEffects 9119435202, fallback electronicpingshort) +
    square ground ripple. Touch hold-to-aim: HUD skill slot InputBegan -> `Combat.TouchAim` (startAim src = the touch:
    drag from the button = joystick dir, camera pitch = tilt), CastSkill(id, nil, aim) uses the last shown aim.
    docs/Plan-Job2.md: owner picks 22 Nov (Sea Cook A Ember Kicker / B Barrel Roller, Doctor B exploding apple,
    Shipwright A Ironclad / B Silent Chisel). Friend playtest = 29 Nov 2026.
  * v0.25.51 (owner: Navigator too strong): base Navigator = melee folding baton (WeaponInfo StormBaton range 10, basic
    attack physical, no SHOT_FLIGHT, VFX weaponFX.StormBaton = swing arc + ImpactSplit, PunchHit; Items line magic =
    false, label "Baton"), skills BatonFlurry (Melee 3 hits, `slow` -> skillOpts.slow) + TrickVault (Dash) + MirageVeil
    + Tailwind; build DEX/STR/AGI/VIT, role Trickster. ThunderCall/CycloneCall (+ their SkillFX/icons) are kept for the
    Storm Caller job 2; DataService load renames saved ids (RENAMED map: skills + skillBar + classBars). Job 2 rule
    (owner): every path keeps one class-identity skill (navigation / ship repair / healing / food) + its own combat
    style. Classes.SecondJobs = the planned path ids. "Haki" is One Piece: any willpower system needs our own names.
    v0.25.52 (owner): Navigator stays INT: build INT/DEX/VIT, baton basic attack + BatonFlurry/TrickVault use MATK
    (magic), Baton item line magic = true. Solo boss sim (22 Nov): bosses take 2.5-33 min solo and kill in ~20 s.
  * v0.25.53 (owner): only the HELM fires cannons (server FireCannons checks Humanoid.SeatPart = HelmSeat; client
    Sailing input returns unless seated; Combat `atHelm()` replaces onShip(true) for click/E/F blocking, so on deck you
    fight normally). Sailing `drawAim`: trajectory preview from the guns the server would pick (dot > 0.25, best first,
    Manned count): 1 gun = 1 arc, more = the two outermost guns' parallel arcs; arc = VFX.Projectile's sin curve,
    height clamp(dist*0.12, 6, 40); yellow ready / grey reloading. Player volleys fly in parallel lanes (volley: target
    + gun offset from the group middle; NPC volleys still converge). Green firing-sector rings removed. A sunk ship no
    longer warps players home (call it again: MENU > Ships).
  * v0.25.54 (owner: reward sounds shrill; sail beep sounded like an alert): Rarity* no longer pitch up per tier,
    Sounds `warm = true` -> Audio.Play adds an EqualizerSoundEffect (High -14 dB) (Rarity*, ChestOpen, CardDrop);
    Rare+ `prefer` RewardRare / RewardLegend (ElevenLabs wavs in assets/sfx, NOT uploaded: Roblox audio quota spent
    until 2026-12-06 21:47Z -> `upload_sfx.py --user 1527424396 --only RewardRare,RewardLegend,ShipCreakLoop` then).
    Sailing: no ShipCreak on sail changes; `creak` = Audio.Attach("ShipCreakLoop") on your ship root while aboard,
    volume eased to 0.55 x clamp(speed*0.6 + |yaw rate|*1.6) (licensed rope creak 9118714001 until ours is uploaded).
  * v0.25.55 (owner reference): hotbar potion slots F1 HP / F2 SP (HUD itemSlots with `kind`, gear -> `Panels.Potion`
    {kind}: Auto or a potion tile + drag slider 0-95% step 5, 0 = off). settings.hpItem/spItem ("Auto" | consumable
    with heal/healSp) + hpPct/spPct (defaults 50/30, Combat.POTION_PCT), validated in SetAutoSettings. Combat
    PotionsOwned / PotionPick (Auto = smallest that fills the gap, else biggest) / UsePotion; autoPotion runs in EVERY
    mode (tick), never while Downed. Old autoPotionPct + Loadout quick items removed. Items RoastShank (HP M), SeaGrog
    (SP M), CaptainsKeg (SP L) in the General Store; pixel icons meat_s/m/l, grog_s/m/l (barrel tankards, owner
    reference), fruit_unknown (FruitAlert beacon marker + white glow aura, replaces the blue diamond).
    v0.25.56 (owner references): meat_s = round manga meat on the bone, meat_m = three drumsticks, meat_l = big roast
    with a marbled cut face (gen_pixel_icons meat_s/meat_m/meat_l + bone()).
    v0.25.57: SP icons sized by tier so they read without the letter: grog_s small tankard, grog_m upright barrel,
    grog_l big keg on its side (owner references). v0.25.58: meat icons sized the same way (S half the slot, M two
    thirds, L the full slot).
  * v0.25.59 (owner): held fruit = the ground model at native size (holdModel no longer ScaleTo 1.35; grip offset by its
    size). Fruit spawn alerts are Notifier-only again (server pushes Announce + FruitSpawn only to BoostActive "fruit"
    / tester; client beacon is raised from the push by finding the CursedFruit model near d.pos, no longer in dress()).
    Sonar = ONE looped Audio.Attach("FruitSonar") on a Terrain attachment kept 30 studs out toward the fruit (pans
    with the camera), volume x facing ((look.dir+1)/2)^1.5 x distance x fade envelope, high-cut EQ. FruitSonar prefers
    FruitSonarLoop (ElevenLabs, assets/sfx, upload after 2026-12-06 with RewardRare/RewardLegend/ShipCreakLoop).
    v0.25.60 (owner): beacon pillar / ripples / marker aura cycle a pastel rainbow (`prism(t)`), never the fruit's color.
    v0.25.61 (owner): FS.SpawnTreeFruit() has no tester bypass any more (Dev "spawnfruit" leaked the island in chat):
    only BoostActive(pl, "fruit") players get the island Announce + FruitSpawn push; v0.25.62 (owner): everyone else
    gets a chat Announce that a fruit appeared "somewhere in the sea" (no place, no FruitAlert).
  * v0.25.63: `Net.OnPush(kind, fn(data))` is now supported next to `Net.OnPush(fn(kind, data))`. FruitAlert
    ("FruitSpawn", since v0.25.33) and Combat ("SkillDash" since v0.24.15, "Knock" since v0.25.17) used the 2-arg form
    while Net only had the 1-arg one, so those handlers NEVER ran (Notifier showed nothing; dash skills never slid the
    caster; boss knocks never pushed). Store gem pill reads the live "Pearls" attribute (+ AttributeChanged).
  * v0.25.64 (owner: deep meme "gigachad" narrator): tools/gen_voice_elevenlabs.py = Adam (premade; library voices
    like "David - The Movie Trailer" return 402 on this plan) + ffmpeg DEEPEN (asetrate 0.86, atempo 1.08, bass, echo),
    line "Yes. A Cursed Fruit has appeared... on X. Go get it." -> assets/sfx/Narr_Fruit*.wav (upload after 6 Dec with
    the other queued sounds). Interim TTS in FruitAlert.speak: Pitch -6, Speed 0.9, same line.
  * v0.25.65 FRUITS v2 phase 1 (owner spec: docs/Plan-Fruits-v2.md, the source of truth for the fruit rework; never
    use One Piece move names). CombatService `fruitBody` (in MonsterHit): Logia Blaze/Haze ignore monsters without
    `def.toki` (Monsters: MistCommodore, MarineElite), Bounce reflects "shot" blows back (MS.Damage on the shooter),
    Split ignores "slash"; `monsterDmgType(def)` = def.dmgType or MonsterLooks held weapon (Rifle/Pistol shot,
    Cutlass/Claws/BattleAxe/Trident slash, else blunt). Charge skills (`charge = true`): client startAim keeps t0 +
    VFX.Charge on the hand, CastSkill(id, target, aim, charge 0..1) sends `charge` (Auto = 0.25), server mult x (1 +
    CHARGE_BONUS 0.6 x charge), CHARGE_TIME 1.2 s. AoE / GroundAoE `ticks` + `tickEvery` (+ `delay`), Ranged `pull`
    (MS.Knockback toward the caster). New ids F_RecoilCannon, F_Emberflies, F_SmokeFist, F_SplitRunner (FruitFX
    aliases until their own pass); DataService RENAMED maps F_FireDash/F_SmokeBody/F_SplitEscape on hotbars. Ward is
    shown as "Shield Shield no Mi" (id stays Ward). Next phases per fruit: Bounce -> Blaze -> Haze -> Shield -> Split
    -> Slick (anims, FX, Slingshot Launch, Blaze flight, barrier stairs, Slick skate, channel wall/dome).
  * v0.25.66 FRUITS v2 phase 2 = Bounce: skills name clips with `anim` and `chargeAnim` (looped by Combat startAim
    while the key is held, stopped with a 0.2 fade into the release clip). AnimClips Bounce_* (Wind/Pistol/Gatling/
    WindBoth/Cannon/Balloon/PumpUp/SlingGrab/SlingFly, uploaded). FruitFX `RubberArm` (skin-colored block chain from
    the elbow to a fist/palm tip: out, hold or math.huge until `release()`, wobbly snap back) + `HideArm(char, side,
    seconds)` (LocalTransparencyModifier on the VoxelBody blocks welded to that forearm/hand; 0 = show now) +
    `SkinOf(char)` (hand block color). Balloon Body = welded voxel shell `GVBalloon` on UpperTorso; Pump Up = red
    Highlight `GVPumpUp` + steam. Skill fields `hitEvery`, `splash` (extra hits around the target / path width),
    `knockDist` / `knockPower`. CombatService.HasBuff; fruitBody: Balloon reflects blunt too (not bosses), FX-only
    "Skill" id F_BalloonBounce (CharAnim ignores Skill FX whose id is not a real skill). `Controllers/Slingshot` =
    Slingshot Launch (RMB aim, LMB grab, release = LinearVelocity arc; hotkey "Sling" U; Combat LMB ignored while
    Slingshot.Busy()), server `Sling` request (grab/go/cancel, Fruits.Slingshot) + FX "Sling" for other clients' arms.
    Pose previews without Studio/Blender: `lune run tools/export_pose.luau build/GrandVoyage.rbxlx x.json Clip@t ...`
    + `python3 tools/render_pose.py x.json out.png` (FK on VC.Rest; VC.Preview blocks carry attribute Limb).
  * v0.25.67-68 (owner): Stats table = points pill + "Reset Stats" (StoreBuyRobux ResetStats prompt), BASE white /
    BONUS green / NEXT COST yellow, fixed row layout (ROW0/ROWH, the footer no longer covers LUK). Bag + Stats
    character panels use Panels `classStage(panel, stage)` (Job Master look: class gradient, water below the horizon,
    CLASS_FX sparkles; CharacterView opts `plainLight` = no tint on the character, `tint` = initial water tint;
    returns refresh, setClass). Bag stall button = "🏪 OPEN STALL" under the detail card (EMOJI_ICON 🏪 = stall).
  * v0.25.69 (owner): Bounce PUMPED = Pump Up (F_GearUp) running (CombatService.Pumped / client Combat.Pumped via player
    attr PumpUntil in server time): skill `pumped` table overrides fields (setmetatable over the skill), strikes /1.6
    (fxData.speed -> CharAnim plays the clip faster), Ranged travel 0.06, cd x0.6, client charge 0.6 s; Pistol `line`
    (hits along the path). FruitFX `AirBlast`, Gatling = many RubberArms (`seg` opt). Slingshot pumped = straight
    rocket (Fruits.Slingshot PumpSpeed/PumpLift/PumpMult), server Sling "go" hits along the path. Fruit stat bonus:
    fruit `stats = { main, second }`, `Fruits.StatsFor(id, mastery)` (Main +1/10 Mastery max 10, Second +1/20 max 5)
    added in Formulas.Compute; `Formulas.StatSources(profile)` feeds the Stats BONUS tooltip. Toki (our "haki":
    Armament / Observation / Conqueror Toki, never the word Haki) spec: docs/Plan-Toki.md (not built yet).
  * v0.25.70 Toki (docs/Plan-Toki.md): `Config/Toki` (Kinds, Colors, Bonus, Conqueror Calm/Cow, Skills class "Toki"
    merged into SkillById, Unlock numbers for sea 2) + `Services/TokiService` (p.toki = { rolled, Conqueror = { color,
    advanced } }; 0.1% roll on DataService.Loaded per slot, Grant/Remove, CanSlot, Roar; attrs Toki / TokiColor_<Kind>).
    Formulas.TokiStats (Compute + StatSources), Formulas.Power(d, lvl) / MonsterPower(def) (PlayerService sets attr
    Power); MonsterService findAggroTarget skips Conqueror players with Power x Calm above the mob's (cowedBy), MS.Cow.
    CombatService kind "Roar" (skill.toki gates lv; no Skill FX, TokiRoar FX instead -> Controllers/TokiFX). Skills
    tab tier "Toki"; Stats left panel shows Power + Toki names in their color; Dev tab Toki buttons; Admin `toki`
    "Kind[:PlayerName]" / "none[:PlayerName]".
  * v0.25.71 (owner): HOTBAR = SKILL SETS (`Shared/Modules/SkillSets`: Sets Class / Fruit / Basic / Armament /
    Observation / Conqueror; Skills(p, n) -> { skill, ready } auto-filled from the class / fruit / Common / Toki skill
    lists, max 6; Open(p, n); Id(p, n, i); Auto(p, n) = settings.autoSets[n] ~= false). Hotkeys Set1-6 = keys 1-6
    (Combat.SetActiveSet; State.activeSet saved as Settings.Values.activeSet, default 3 = Basic), Skill1-6 = E R F Z X C
    cast Combat.BarId(i). HUD: main row = set buttons (gold = active, dim = locked, green dot = Auto), row above =
    the set's skills (always shown, no expand button). Auto Battle casts every ready skill of the Auto-on sets
    (autoSkills ticks are no longer used). Skills window tab "Sets" (renderSets: USE + AUTO ON/OFF per set; the old
    Loadout + drag-and-drop code is gone). Server SetAutoSettings `autoSets` (6 booleans). Set 3 becomes weapon arts in sea 2.
  * v0.25.72 (owner): Toki colors in the Store (Benefits `tokiColor = kind`, products 3734898364 Conqueror 129 R$ /
    3734897888 Armament 79 / 3734898118 Observation 79; Gems 320/200/200). StoreService grant sets
    p.tokiColorPick[kind] + push "OpenPanel" TokiColor; uselessNow(it, to) refuses without that Toki / when owned.
    `Panels.TokiColor(args.kind)` = tabs per owned Toki, preview, color wheel + brightness + Toki.Colors swatches,
    SAVE -> TokiService "SetTokiColor" (#RRGGBB, needs the unlock); locked = Gems / R$ buy buttons. Stats 🎨 button.
  * v0.25.73 (owner reference): Store = ONE scroll of sections (Gem Packs / Gem Shop / Benefits / Boosts) with
    headers; top tabs tween CanvasPosition to `sectionY[tab]` and light up from the scroll position (syncTab). Cards
    are built once per render: a click only re-highlights (rim) + redraws the detail panel (the old full re-render
    jumped the scroll to the top); `relayout()` sizes cells from the scroll's real width (100-px probe for the UIScales)
    on every AbsoluteSize change (first measure during the open tween gave 2 columns). Owned Toki colors: CHANGE COLOR.
  * v0.25.74 FRUITS v2 phase 3 = Blaze: AnimClips Blaze_Wind/Fist/Twister/Ember/Inferno (uploaded; Fist charge like
    Bounce), FruitFX F_FireFist (giant fist on the server's strike+travel), F_FlamePillar = spinning block funnel for
    the 5 ticks, F_Emberflies = 9 green fireflies that hover then burst orange per tick, F_Inferno = rising rings of
    fire blocks, `ArmFlame`. Blaze Flight: Flight.Allow("blaze") when Fruit == Blaze; Flight start/stop -> server
    "FlyState" (FruitService) -> char attr Flying; FruitFX.Start loop `dressFire` hides the lower-limb voxel blocks and
    adds px_flame emitters on every client.
  * v0.25.75 (owner: manual first, M1 rhythm matters): `WeaponInfo.M1[wType]` = { quick, finish, reset, shape }
    (norm makes plain-mashing DPS equal for every weapon: 1.1 x interval), `M1Mult(wType, n)`, `Rhythm` { Window 0.28,
    Perfect 1.2, Flawless 1.5, Link 1.25, LinkWindow 0.7 }. Server m1Gap/comboStep use the weapon's tempo; Attack
    `perfect` (client claims, server checks the hit came within gap + Window + 0.35) and FLAWLESS (perfect hits 2-4 ->
    finisher x1.5, knock 9 / power 2.4); BasicAttack FX perfect/flawless -> gold/pink flash for all. Client
    Combat.NotePress (fresh click / tap / attack button; an early press = no perfect next) + m1Swing(interval) returns
    perfect, flawless + `Combat.RhythmPop`; hold-repeat swings never perfect. CastSkill LINK: damage skill within
    LinkWindow after the 4th hit -> mult x1.25 + push "Link". Class skill cooldowns retuned (Classes.lua).
  * v0.25.76 FRUITS v2 phase 4 = Haze: clips Haze_Grip / Haze_Screen / Haze_Vanish (uploaded; Smoke Fist uses Blaze_*).
    Smoke Screen `smoke = 6` -> CombatService smokeZones (MonsterHit: a mob inside misses 50%, "LOST IN SMOKE").
    White Out (AoE `vanish`) sets player attr Invulnerable for the vanish (VanishAt stamp) and FruitFX vanishChar hides
    the caster on every client while a smoke twister follows the root. Smoke Grip FX = a snaking block arm + coil.
  * v0.25.77 (owner playtest): M1 CLEAVE (CombatService CLEAVE per melee weapon, up to CLEAVE_MAX extra targets in a
    front arc within reach). Beat cue: Combat m1Swing schedules a yellow outline Highlight ("BeatCue") on the target
    when the next hit's PERFECT window opens; perfect hits mark the target PerfectUntil (local attr) -> CreatureAnim
    flash turns yellow. Knockback + skill dashes use LinearVelocity Vector mode with Y clamped <= 0 (no more "launched
    into the sky": Smoke Grip pull, Trick Vault); MS.Knockback(mob, from, dist, power, durOverride). Navigator M1 =
    Baton_Smash1/Swing2/Rise3/Slam4 (two-handed club, VFX no slash arc), BatonFlurry = Baton_Twirl (hitEvery 0.22),
    TrickVault = Baton_Vault. Sea Cook HeatedLeg id = "Tabletop Tempest" (AoE 8 ticks, Cook_Tempest handstand spin);
    HeartyMeal = PartyBuff foodHeal (InventoryService multiplies heal / healSp). Skill `stun` (MS.Stun "DAZED"),
    SmokePellet stun + smoke zone + lingering SkillFX.Smoke (d.smoke). Doctor Adrenaline `syringe` (fxData.allies ->
    VFX syringes), BurstTonic = GroundAoE + delay 0.3 + SkillFX.Tonic thrown flask. Skill `travel` overrides the Ranged
    flight. Blaze Inferno = charged Ranged fireball (Blaze_BallCharge / BallThrow, FruitFX.ChargeBall over the head
    while held, F_Inferno flight + sea of fire, splash 14); Emberflies fx "None" (the shared Explosion's dark debris
    was the "black things"), sparks leave the chest and cling to monsters near the spot. Haze flight (Flight.Allow
    "haze"); FruitFX dressFire(kind) = Haze smoke legs + smoke line trail; fly loops BlazeFlyLoop (9112780193
    fireplace) / HazeFlyLoop.
  * v0.25.78 (owner): skill `split` ("h"/"v": OniSlash v, TornadoCut + FlyingSlash h) -> hitTarget sets mob.splitKill /
    splitDir -> MobDeath FX split -> CreatureAnim.SplitDeath (cut line, halves slide apart, then CreatureAnim.Shatter).
    Sounds SliceCut (Sword hits), HammerThud (Hammer hits), CannonBlast (ProSoundEffects ids; our audio upload quota is
    spent until 6 Dec). CannonDrop = two-hand throw (Blaze_BallThrow, delay 0.35, SkillFX.CannonThrow). Hammer icon
    redrawn centred (gen_skill_icons.hammer, shared by the pixel icon).
  * v0.25.79 FRUITS v2 phase 5 = Shield: skill kind "Channel" (shape Wall/Dome, sp start, spPerSec, maxHold, mult,
    pushRadius/radius, anim loop + releaseAnim). Server CombatService ChannelStart/ChannelEnd (channels[player], drains SP
    every 0.25 s, char attrs Channel/ChannelR, release = hits + knock in front/around + FX "<id>_End"), CastSkill
    refuses Channel; MonsterHit `barrierBlocks` (Wall = holder's front, Dome = victims inside from mobs outside) ->
    "BLOCKED" + F_BarrierBlock FX. Client Combat.ChannelStart(id, keyCode)/ChannelEnd (key up, IsKeyDown check, server
    attr gone; taps/Auto hold Fruits.Channel.TapHold). FruitFX dressBarrier (every client, from the attrs), release FX,
    Barrier Steps = local collidable "BarrierStep" panes under the feet at each jump apex while Space is held
    (Fruits.BarrierSteps MaxSteps/Life) + server "BarrierStep" -> FX for others. Clips Shield_Hold / Shield_DomeHold.
  * v0.25.80 (owner playtest): Skill FX get `strike` / `travel` (Ranged flight or GroundAoE `delay`) / `splash` from the
    server, so projectiles land with the hit. Sharpshooter musket SkillFX Musket / MusketBlast (BlazeShot splash 10) /
    MusketSmoke (SmokePellet delay 0.25); sound MusketShot. Doctor M1 = thrown voxel powder pouch (weaponFX.MedKit);
    Adrenaline halo of blocks = range (fxData.radius). SkillFX.Tempest (Tabletop Tempest wind). CombatService applyDot
    -> FX "Burning" (flames / green fumes on the mob for the dot). HeritageAnim BlkFlap only for real wings and never
    while a Blaze/Haze user flies. Haze flight hides the whole legs; Smoke Screen = Blaze_Fist punch + delay 0.3, cloud
    on landing. Emberflies heat green -> orange before each burst; Inferno ball ~2.4x, splash 18. Split deaths =
    LOCAL physics halves (one invisible box collider per half on its side of the cut, visible clones welded massless),
    originals hidden, fade at 2.4 s (no shatter). Shield: F_BarrierBash = "Ward Pistol" (glass orb + rings on the
    fist, knock 12); F_BarrierCrash -> F_GlassStairs "Glass Stairway" kind "Stairs" (Combat.StairsStart: hold + drag
    the pointer, local collidable steps via FruitFX.StairStep, batches -> server StairsStart/StairStep validate chain +
    reach -> FX F_GlassStairs_Step = everyone builds collidable copies; Fruits.GlassStairs Run/Rise/Width/Life/Reach;
    DataService RENAMED). Never "Barrier Crash"/"Barrierbility" (One Piece). Barrier = clear Glass panes + glinting
    diagonal streaks (FruitFX clearPane); Dome = hemisphere on the ground, full sphere in the air; server shoves
    non-boss mobs out of the dome every 0.25 s. Conqueror's Roar: 2.5 s aura (bolts, pixels, light) + RoarBurst1-4 by
    UserId % 4 + RoarArcLoop. Hammer icon drawn from the handle direction, fully inside the tile.
  * v0.25.81 (owner): ONE ammo = Musket Ball (Config/Ammo List = Musket, Legacy = old shots kept as sellable items,
    Starter 300 via CombatService.MusketStarter on load / first shot, p.musketStarter); out of balls = no M1 shot; humanoid
    monsters drop Ammo_Musket (Monsters.lua from MonsterLooks; HeldRifle/HeldPistol more); HUD ammo button = count only;
    weaponFX.Slingshot = musket ball + MusketShot. Voxel monster faces are Decals on Transparency-1 plates: CreatureAnim
    `seen`/`hide` include + hide them (faces floated after death). Roblox's camera resets LocalTransparencyModifier on
    your own character: FruitFX re-hides dressFire blocks every RenderStepped. Flying Slash `line` 6 + `pierce` (full
    range). Ward Pistol = charged Ranged `firstHit` (bursts on the first target or at range; FX.HoldOrb while held,
    glassOrb). Glass Stairway runs on SP (`spPerStep`, server per step) and steps hurt monsters (st.hit once each).
    Dome = voxelDome (glass cubes welded to one anchored hub) + server Heartbeat holds non-boss mobs at the rim (no
    shove). Barrier Steps use clearPane. Inferno = voxelFireBall (shell of churning cubes + px_flame emitter, BulkMoveTo)
    + billowing landing. Roar aura = rim ring + shocks every ~0.2 s across the radius, RoarArcLoop volume/pitch envelope.
  * v0.25.82 FRUITS v2 phase 6 = Split: FruitFX `limbPieces(char, limbs, seconds)` clones the VoxelBody blocks welded to
    those limbs (decals kept), hides the originals (hiddenUntil, re-hidden every frame) and returns g.move(cf)/destroy.
    F_SplitCannon "Rocket Forearm" (charged Ranged, travel 0.25, arm flies + returns), F_ChopRush "Phantom Hand"
    (hand + knife stabs from behind, hits 4 / hitEvery 0.18), F_SplitRunner (legs wheel along the dash), F_SplitFestival
    "Scatter Storm" (every piece orbits). Never "Split/Chop Cannon" or "... Festival" (One Piece Bara Bara moves).
  * v0.25.83 (Output errors): Combat.Start's mouse-hold flag is `mouseHeld` (a local named `holding` shadowed the
    module aim state, so skill key-up indexed a boolean and held aims never cast on release). WorldCull.show pcalls
    the re-parent (a stashed part destroyed meanwhile has a locked Parent and aborted the whole island).
  * v0.25.84 FRUITS v2 phase 7 = Slick (all 6 fruits done): clips Slick_Crouch (charge loop) / SlidePunch / Spin
    (handstand) / Pour / Skate in AnimClips (NOT uploaded yet: no lune/python on the owner's PC; runtime
    KeyframeSequenceProvider fallback works in Studio only). Slick Slide charge stretches the Dash range (0.7-1.3x).
    Oil Slick `oil = 7` -> CombatService oilZones (`inOil`): non-boss mobs inside are slowed (Fruits.SlickSkate OilSlow,
    `slowMob`) and miss with OilSlip ("SLIPPED!"). FruitFX: oilPool/oilDrops/oilSplash, `ChargeOil` (Combat startAim on
    chargeAnim Slick_Crouch), GVSlick Highlight for Slip Away. Slick Skate passive = FruitFX skateLoop: jump + hold Space
    (or Humanoid.Jump on touch) -> LinearVelocity skate (Speed 34, 46 on oil, Y <= 6 so ramps work), stops on walls,
    oil trail tiles; server "SkateState" -> char attr Skating -> other clients draw the trail.
  * v0.25.85 (owner approved previews): new fruit_v2 "ward" = round shield (lens front, blue rim, gold rivets, raised
    overlapping hex glass plates) and "split" = three slanted slices drifting apart (lilac flesh, rind, seed ring)
    in tools/blender/voxel_pets.py; GLBs uploaded in v0.25.103.
  * v0.25.86 (owner): hunts pay out inside ProgressService.Event (payHunt) and restart, no claim (HuntClaim kept for
    saves already full); Quest.lua HuntCard suggests the toughest unlocked island monster (NEW tag + START).
  * v0.25.87: menu logo = `tools/gen_logo.py` (own bitmap font + ship's wheel) -> GameConfig.LogoImage, drawn on a
    SurfaceGui board behind the character in Menu stepCamera (title screen only). Image upload WITHOUT an API key:
    serve assets/ with `python -m http.server 8765 --bind 127.0.0.1`, then Studio MCP `upload_image` with
    `http://127.0.0.1:8765/<path>.png` -> rbxassetid (Blender's python + PYTHONPATH %LOCALAPPDATA%\gv-pylib has PIL).
  * v0.25.88: pixel icons toki_arm / toki_obs / toki_conq (HUD SET_ICON), fruit_ward / fruit_split redrawn.
  * v0.25.89 (owner): `Controllers/Sprint` double-tap W (GameConfig.Sprint), WalkSpeed = player attr BaseSpeed
    (PlayerService) x Mult; Swim restores to BaseSpeed. F_SlickSpin = 8 ticks (Slick_Spin clip 8 x 120 deg).
    Slip Away buff: CombatService fruitBody ignores non-boss "blunt" monster blows ("SLIPPED OFF").
  * v0.25.90 (owner): TCG card face = `UI/CardArt.lua` (Build / Fitted; POWER = Formulas.MonsterPower, MonsterTypes
    badge, manga panel `Textures.card_manga` from tools/gen_card_art.py tinted by rarity, `UI.MonsterView` = the real
    voxel MonsterLooks model, effect box + slot, foil sweep), used by CardReveal and the Bag card detail.
  * v0.25.91 (owner): monster faces by kind: gen_faces.py eyes Thug/Stern/Beady/Crazed/Feral, mouths Snarl/Scowl/
    Painted, full-face `mark` overlays (Scar/Stubble/ClownPaint/WarPaint/Gills/Whiskers, Config/FaceImages mark*);
    MonsterLooks per-id eyes/mouth/mark/eyes1/eyes2; VoxelChar keeps look.mark through Looks.Sanitize. Re-running
    gen_faces.py rewrites old PNG bytes: `git checkout -- assets/faces` and keep only the new files.
  * v0.25.92 (owner): `UI/ItemReveal.lua`: Rare+ drops (Epic+ for Material/Consumable/Ammo, never cards) play a
    full-screen "<RARITY> GET!" (rarity wash, rays, 3D preview, CardBass + Rarity<id>), queued, tap skips; HUD.Loot.
  * v0.25.93 (owner): shipyard = `Controllers/Builder.lua` rewrite: own ScreenGui GVShipyard, UI.Root hidden, Scriptable
    free camera (RMB drag / wheel / WASD QE, clamped around the plot; CAS sinks movement + skill keys), left panel with
    HP / SPEED / CANNON / CREW (no weight), PLACE / DELETE modes (R rotate, X delete), category icon tabs, part cards
    (UI.ModelViewOf of ShipModel.BuildPart + cost chips, red = short), MATERIALS owned. Client canPlace mirrors
    BuildPlace for the ghost color + reason; delete = red Highlight on the `Index` model inside Build_<name>, click ->
    BuildRemove. Right click never deletes. GameConfig.Ship.WeightDrag 0.04 (was 0.085: sails matter more).
  * v0.25.94 (owner): Knuckles previews = `UI.FistModel()` (bare fist + tape wraps in blocks; UI.ModelView intercepts
    Weapons/Knuckles). The Wep_Knuckles glove mesh is no longer shown anywhere.
  * v0.25.95 (owner): card icons by monster type: gen_pixel_icons `type_card` -> card_STR/AGI/DEX/INT (Config/Icons);
    ItemDB card items carry `mtype`, UI.ItemIconName returns card_<mtype> for cards.
  * v0.25.96 (owner): Menu buildStage remodel: `barrel(cf, k)` (octagon slices bulging in the middle, iron hoops, lid)
    x2 + a keg on its side, rowboat (tapered rows, stripe, flush rails, floor, thwarts, oars, mast + furled sail +
    pennant). Preview without Play: loadstring the block..lookKey chunk of the synced Menu source in Studio Edit.
  * v0.25.97 (owner): one pixel icon per weapon grade `w_<WeaponType>_<Grade>` (gen_pixel_icons WEAPON_GRADE_ICONS,
    picked first by UI.ItemIconName for weapons); UI.ModelView("Weapons", "Shoes") returns nil (bare legs, callers fall
    back to the voxel icon); materials wood_gold / shard_pure / badge. Render a few icons without rewriting the rest:
    import gen_pixel_icons and call render(name) for just those names.
  * v0.25.98 (owner): `UI.WeaponView(parent, def, size, spin, props)` = the grade voxel icon (w_<Type>_<Grade>) for
    weapon previews (Bag, ItemReveal, Blacksmith), Wep_ mesh only without a grade icon. Held weapons are unchanged.
  * v0.25.99-100: title menu UPDATE LOG lines = `GameConfig.UpdateNotes` (box grows), tab labels sized by the square
    pixel font (UI.TabBar: width = icon 42 / plain 20 + chars x size), potion % left of the gear.
  * v0.25.101 (owner): Store detail = UIListLayout with the stage as `UIFlexItem` Fill (buttons/notes keep their height,
    the stage shrinks), store cards = one centred column; Toki Color benefits use toki_* icons; Bag egg tiles =
    UI.VoxelEgg; Pets empty state + Egg Odds cards; renderHunts measures height with a 100-px probe (UI.GetScale
    misses the full-screen window UIScale). UIListLayout without SortOrder sorts by Name: always pass LayoutOrder.
  * v0.25.102 (owner): acc_SailorVest is hand-drawn (gen_pixel_icons `sailor_vest`; gen_acc_icons HAND skips it).
    Cutlass guard + knuckle bow lie in the blade's plane (bow on the edge side, -z) in voxel_weapons sword() /
    sword_sheathed(). Models can be uploaded through Studio MCP `open_cloud_invoke` POST /assets/v1/assets (files
    fileContent .glb, then poll GET /assets/v1/operations/<id>); the owner approved assets/models3d (v0.25.103: new
    Wep_Sword / Wep_SwordSheathed + Fruit_Ward / Fruit_Split ids in Config/Models).
  * v0.25.104 (owner, docs/Plan-Weapons-v2.md = weapon ladder + roles spec): swords are BLOCK models built at runtime
    by `Shared/Modules/BladeModel` from the item's `blade` spec (form Katana/Cutlass/Wooden, shape, hilt = guard style,
    colors) in the old Wep_Sword frame (length Z, tip -Z, edge -Y, grip pivot; sheathed/scabbard center pivot).
    WeaponService mounts them (char attr WeaponItem), UI.WeaponView / Bag tiles / CharacterView show them. Items:
    `blade(id, name, tier, spec)` tiers Fathom (green, Forty Fathoms) / Tide (blue, Twenty Tides, boss drops) /
    Awakened (purple, Whitevow only); ItemDB.Blades[tier] lists ids. Never One Piece blade/grade names. Offline
    preview: tools/blade_preview.py (Python mirror, keep in sync) + render_parts.py.
  * v0.25.105 (owner): ASCEND = Blacksmith tab "Evolve" for every weapon type (GameConfig.Ascend: From Uncommon,
    MaxRarity Rare this update, NeedRefine green 10 / blue 12 / purple 15 / gold 15, Cost per rarity). Saved as entry.asc
    (steps); `ItemDB.ForEntry(entry)` = the def one rarity higher per step (ATK/MATK x(1 + 0.6 asc), lean stats +asc,
    slots +asc): use it instead of ItemDB.Get(entry.id) for bag entries. `ItemDB.AscendInfo`, server `Ascend` (refine -> 0).
    Items GREENS = 2 Uncommon weapons per other class (ItemDB.Greens). Owner: ladder names (Forty Fathoms ...) only in
    the Index; every other screen shows the rarity (Common .. Secret). Dev "New Weapons" (`weapons` cmd) grants them all.
  * v0.25.106 (owner): no Evolve tab: Forge shows the refine track (pips up to NeedRefine of an evolvable weapon, else
    Refine.Max) + "then EVOLVE to X"; at the top the button is EVOLVE (server Refine refuses past it). Forge/Cards draw
    into a 560x600 column with a UIScale fitted to the stage (100-px probe for the window UIScale). No sunburst behind
    the item. FORGE/EVOLVE play `UI/ForgeScene` (3 s ViewportFrame: still copy of the nearest Blacksmith NPC, tags/
    prompts stripped, `NpcLife.Rest` first; right arm + block hammer swung around the shoulder, 3 strikes = AnvilClang +
    neon sparks + shake), the server result shows after it.
  * v0.25.107 (owner): Tavern Keeper stands beside the Shipwright on every island (WorldBuilder shipyard group, turned
    with it; Daybreak at the east harbor); standardNPCs / ConchBay / Marmalade no longer place one. WORLD_VERSION 23.
  * v0.25.108 (owner): players see **Crew**, never "Guild" (code, saves, DataStore, Net names keep Guild*). Forming a crew
    picks no side; faction is per player (p.faction, attr Faction): `SetFaction` Marine/None only at the Marine Registrar
    (role "Marine", Conch Bay quay, Panels.Marine), Pirate from the Crew window (not while Marine; Lv GuildCreateLevel).
    `CrewInvite` { name } -> Prompt kind CrewInvite -> `CrewRespond`; crewmates auto-party (`PartyService.Join`) on load
    and on joining. No Guild Registrar NPC any more. WORLD_VERSION 24.
  * v0.25.109 (owner): no island name signs (dock signs removed, floating banner already off); `Controllers/IslandEnter`
    shows UI.Banner(name, subtitle + level range) when your character enters an island radius (again after 90 s away).
  * v0.25.110 (UI audit in Play): HUD.MENU entry = { icon, panelId, color, key, label }: Crew is { "🏴", "Guild", ..., "Crew" }
    (108 swapped them: tile + G opened nothing). UI.TabBar fits its row to the parent width (UIScale, 0.5..1). UI.Tooltip
    skips HUD objects while a window is open and drops the tip when its owner is hidden/removed. Map tiles 110x96 in an
    inner sea frame (labels are tile children, z spread over the farthest island). Studio MCP mouse coords = GUI
    AbsolutePosition (screenshot y - 58 here; window X buttons sit at negative y, clicks there still work).
  * v0.25.112 (owner): shop NPC walk-in rings: `WorldBuilder.ZONE_ROLES` (Blacksmith white-gray, Shop blue, Tavern pink,
    Shipwright green; ZONE_RADIUS 7) colors their glow disc, sets model attr ZoneColor and disables their Talk prompt;
    `Controllers/NpcZones` draws the neon block ring and sends `ZoneEnter` { role } on entering (retries 2 s: the server
    may still see you outside), server WB.NearNPC check -> shared `talkTo` (QuestService.OnTalk + OpenUI). Interact
    colors zone NPC plates and keeps their name up from afar. Other NPCs keep the prompt. Tavern Keeper sits 6 studs
    further from the Shipwright (rings overlapped). `World/DeFlicker.Run(world)` after Voxelize: coplanar same-facing
    overlapping Part faces get lifted STEP 0.04 per stack level (bigger face stays); ~1 s for the whole map. Keep it fast:
    Instance reads in hot loops/sort comparators and 16-stud grid cells made it 20 s and hit the server script timeout
    (Init aborted). Mesa grass caps 0.08 apart per lobe; VoxelChar OverallButton clears the Armor Vest plate.
    Quest guide = "Rowan"; Daybreak house sign "BLACKSMITH". `musket_ball` pixel icon (gen_pixel_icons lead_ball,
    IconVoxels) for Ammo_Musket; Blacksmith showcase shows blades as their pixel icon. WORLD_VERSION 26.
  * v0.25.113 (owner): HUD card = square level ring (buildRing squarePoint path), height HUD.cardH (106, 128 with boosts),
    Class/EXP lines Display font centered over the bars; `UI.Halftone(parent, color, {cells, size, pos, z})` = solid
    pixel-square wave burst (returns holder, setColor) behind the portrait (class color) and the style meter (rank color).
    Ship HUD (Sailing buildHud) 340x220 above the card: name, HP bar, SPEED/WIND/SAILS/GUNS cells, zone chip, reload bar,
    SAIL-/SAIL+/FIRE/DOCK. No Bay Serpent buoys/sign. `Controllers/BossIntro`: first time within 90 studs of a boss
    (risen sea bosses only): name slams center -> glides up -> bar slides in + fills from 0 -> BossRoar + rumble -> music
    (State.bossIntroUntil mutes Sailing.updateAudio, State.lastBoss starts MusicBoss). Shipyard plots = WoodPlanks + rails.
    Kit.Barrel = menu voxel barrel, Kit.Crate = framed crate (same single rng call). Chests (WorldBuilder chestModel):
    voxel box + trim bands, `Lid` Model with attribute Hinge (back top edge), `Lock` Model, gold `Hoard` inside; FX
    ChestOpen { model, id, by } -> VFX: padlock tumbles off, lid swings 105 deg, 16 local physics coins; non-openers see it
    close again; Quest.paintChests snaps the open pose after 2 s unless LidOpen. WORLD_VERSION 27.
    v0.25.114: sea bosses carry model attribute SeaState (hidden/rising/fight/diving, MonsterService seaInit/seaStep);
    BossIntro plays for them on rising/fight within SEA_NEAR 320 (flat), a failed intro (pcall) never leaves the music
    muted; the intro root frame is anchored top-center (its UIScale shrank toward the top-left = name off-center).
    v0.25.115 (owner): no Bell on SummonShip; sea-boss Telegraph FX carry `sea = true` (no BossRoar), SerpentSpit ->
    `WaterGush` (ProSoundEffects Water Hose Gun 3). DeFlicker: buckets by direction, stacks split where planes are > GAP
    0.12 apart, Grass faces first then biggest, same material+color overlaps ignored, each face climbs past every covered
    face within STEP of its target (sorted sweep, MAX_LIFT 0.32). WORLD_VERSION 28.
    v0.25.116 (owner): every Music entry in Sounds.lua x0.6. Owner screenshots with the Roblox top bar = the PUBLISHED game
    (check the version bottom-right); fixes reach it only after File > Publish to Roblox.
    v0.25.117 (owner): no Bell on DOCK either (Bell now only rings for party/duel/crew prompts).
    v0.25.118 (owner): no Bell on invite prompts either. `Controllers/PowerBoard`: local wooden board (13x16, SurfaceGui
    22 px/stud, PxKeep) right of every BossBoard NPC = top 50 players in the server by the Power attribute, refreshed
    every 3 s. Job Master = ZONE_ROLES red ring + NPC_LOOK["Job Master"] (crimson Captain Coat, white swept hair, scar,
    voxelHat "master" = red headband with tails). WORLD_VERSION 29.
    v0.25.119 (owner): Daybreak BossBoard at onPlaza(-2.7, 50) (in front of the small west-street house). PowerBoard
    SurfaceGui ResetOnSpawn = false (a PlayerGui gui is wiped when the character spawns: blank board in the live game).
    HUD status card x 60 / width 460 with content at x 110: it tucks under the ring (ring in front). WORLD_VERSION 30.
    v0.25.120 (owner): the Daybreak Power board is a map piece (Model tagged PowerBoard, part "Board", left of the
    Bounty Board NPC); Controllers/PowerBoard dresses tagged boards, builds a local one only for BossBoards without one.
    MAP IN STUDIO EDIT (owner wants to see/move things): after a WORLD_VERSION bump, Stop Play, check the Edit source
    synced, then execute_luau (Edit) `require(game.ServerScriptService.Server.World.WorldBuilder).Build()` (the MCP call
    may time out but finishes; check workspace.World WorldVersion), owner saves. Play then keeps it ("built in 0.02s").
    The owner's moves in Studio are lost at the next WORLD_VERSION bump: read their positions from Studio into World/*.lua
    first. Edit shows placeholders (Env meshes, plants, monsters are dressed only at runtime). WORLD_VERSION 31.
    v0.25.121 (owner): level ring = SEGMENTS 13 equal 13x13 square cells per half on one pitch (2h/8): 1 bottom cell by
    the badge, bottom corner, 7 up the side, top corner, 3 along the top. HUD close-up check in Play: multiply the ring
    frame's UIScale by ~3 from execute_luau (Client) and screen_capture.
    v0.25.122 (owner): ring h = RING_SIZE/2 - 18 (cells 12x12, pitch 14) hugs the gold portrait frame; card content x 96.
    v0.25.123 (owner, Plan-Weapons-v2 sec 0): General Store first card = Mystery Blade (GameConfig.BladeRoll Fee /
    TideChance / Seconds): `BladeLook` (near Shop, pays Fee, random id from ItemDB.Blades Fathom or Tide, kept per player)
    -> Panels.BladeOffer (ItemReveal for Rare, WeaponView, BUY `BladeBuy` = def.price / PASS `BladePass`).
    v0.25.124: MonsterService rollDrops also rolls a blade (GameConfig.BladeDrop: Fathom from mobs >= MobLevel at
    MobChance, Tide from isBoss at BossChance, x drop mult; boss blades Announce).
    v0.25.125: a bash heredoc turned "\n" into a real newline inside a Lua string -> Panels.lua failed to load = no menu,
    no HUD, plain avatar. Write Lua through files/Edit, never through shell-escaped strings, and read Output after sync.
    v0.25.126 (owner): UI.ModelViewOf spins models around their bounding-box middle (blades pivot at the grip);
    Blacksmith gear list keeps CanvasPosition across render(); fullscreen windows open FRAMED by default
    (UI.FullPref default true only for PearlShop; Job sets its own); Greenhorn title shows as "Larper" (id kept).
    v0.25.127: Panels.Index (MENU entry "Index"): tabs Blades (ItemDB.Blades by tier, FOUND = p.index.blades or in
    the bag) / Monsters / Bosses (Islands spawns + boss, p.index.kills from MonsterService die). Profile push sends
    `index`. No onProfile re-render (kills would rebuild every viewport).
    v0.25.128: Index blade cells = UI.WeaponView with ImageColor3 black until found (no stats shown).
    v0.25.129 (owner, Plan-Weapons-v2 sec 0 roles): Special titles FourTempests / SevenPrivateers (Admin cmd `role`
    "Id[:Player]" | "none[:Player]", Dev tab Role). `Services/MarineService`: salary every Marine.SalaryEvery
    (Salary[Rank+1], Rank = Marine titles met by merit); CombatService.DamagePlayer downs instead of kills when
    MarineService.CanCuff(killer, victim) (Marine with any equipped `seastone` item vs Faction Pirate); KD.Down ->
    MS.OnDowned adds "ArrestPrompt" (F, OnlyFaction = Marine: Interact disables it locally for others) -> MS.Jail:
    p.jailUntil (os.time, saved) + attr JailUntil, KD.StandUp, held in the Brig (ConchBay garrison cell, floor part
    tagged JailCell, WORLD_VERSION 32) by a 0.5 s loop + CharacterAdded; released in front of the bars.
    v0.25.130 (owner): `World/Honeyslope.lua` (LAYOUTS seed 20261124, WORLD_VERSION 33): cove jetty z 250-318 (the
    square base reaches ~r, a jetty inside r lies on land), roads (segments alternate 3 heights), green with a block
    giant tree (a BroadTree prop scaled 2.8 showed a black trunk), cottages + fenced plots, west fields + scarecrows,
    east hay + barn, manor hill (L.Tiers lobe + cap, hedge ring, gate), NW/NE cliff mesas, wood band d > 120 from the
    green. ClawCat spawn moved to (-120,-150) (changes the generic burn's rng use: later islands may shift).
    Edit-mode `require(WorldBuilder).Build()` returns the CACHED old module after Rojo edits (no rebuild): use Play to
    look (world rebuilds at runtime), or restart Studio before the Edit build. Aerial shots in Play: click PLAY, anchor
    the root over the island, BindToRenderStep a Scriptable camera, disable ScreenGuis, screen_capture.
    If Studio is already in Play when you start_stop_play, that is the OWNER's session: do not stop it or change its UI.
    v0.25.131 (owner): `World/Barracuda.lua` (LAYOUTS seed 20261125, island radius 160, WORLD_VERSION 34): a floating
    restaurant on its OWN round plank raft (api.base is not called: the voxelized base cylinder became a sandy cross;
    a big ctx.foam disc also voxelizes into a white plus, so none: Ocean's shore foam rings the raft). Round slabs =
    parallel plank strips clipped to the circle (`disc`; two overlapping squares read as a star), walls = facet `ring`.
    Mint 2-storey hall + balcony + east stairs, stepped orange/white striped roof, mast with striped sails, dining deck
    with umbrella tables, GALLEY house, lamps + bunting, deck sheds by the rim (r - 20: at r - 30 the mob spawn
    reserves refused them), south pier + rowboats. Cloth uses Plaster (Fabric renders dark/blue). Spawns moved inside.
    v0.25.132 (owner): `World/Mikan.lua` (LAYOUTS seed 20261126, WORLD_VERSION 35): Sawtooth Park = the Overlord's
    coral palace (walls + merlons, corner/gate towers with scallop `shell` crests instead of shark teeth, south main
    gate + sign, north WATER GATE with a grille and a canal to the sea, Kit.Pagoda hall 1.45 + shell crown, pool +
    pavilion), boss moved to the palace courtyard (20,-140), Dungeon NPC outside the gate; round rice paddies east
    (disc rings water/rice/water + tufts), tangerine groves west, plaza village (12-slot ring minus road mouths),
    wreck SW, jetty south, 3 corner hills (keep x/z + r within ~218: the grass square ends ~230 out), tropical woods
    (palms near the shore). OctofolkBrute spawn (-90,-120). Daylight shots: server clock phase 0..0.7 is day (24 min).
    v0.25.133 (owner): `World/Epilogue.lua` (LAYOUTS seed 20261127, WORLD_VERSION 36): NO execution platform (the old
    HarborCity theme had one): the square's landmark is a BELL TOWER + two fountains; arched gate "EPILOGUE TOWN" on the
    main street, ring road r 104 + radial streets, domed TOWN HALL (stepped `dome` of strip discs) north, red-dome church
    west, Marine HQ east, 4 rings of white houses (terracotta / blue roofs), market stalls, PvP arena built here
    (island.arena, PvPService reads its offset), Mist Commodore's broken square north, lighthouse east, 3 piers + quay.
    Bounty Board + Job Master stand on the square sides (the last island keeps them). Roads reserve small spots along
    their length: one circle per long segment blocked whole house rings. All six islands after Daybreak are hand-laid now.
    v0.25.134 (owner: islands felt fixed to a circle): `World/IslandShape` = organic outline on an 8-stud voxel grid
    (grass over a rock body, cliff ledges with rock blocks, 2-step sand beaches, see-through shallows, block surf
    "ShoreFoam" tagged Foam, sea stacks, trees/bushes/rocks on the new headlands). Land never shrinks below r - 14
    (every hand-laid prop stays on grass); docks (+-x) and the south harbor are kept at r; Daybreak's quay arc wider.
    `S.Radius(island, r, a)` also drives ctx.free. Own Random per island id + Kit.WithRng (shared Kit.rng untouched:
    buildBase still burns the old lobe draws). Ocean shore rings only for floating islands. GrassField also sways
    dressed EnvProp trees/bushes near the camera from their foot (Base attr, Collider part stays). WORLD_VERSION 37.
    Owner refs for the worldbuild pass (24 Nov): compact block houses with plank/stone walls, framed pixel windows
    + sills, stepped roofs, small lamps, enterable buildings with an NPC inside; dense house blocks along paved
    spines, trees on the edges/hills; boss nameplate with damage focus + drop chances; bosses inside big structures
    (clown boss in a circus tent); bring the execution platform back on Epilogue. This quality is the standard for
    every later sea.
    v0.25.135: bosses get a `BossInfo` billboard above the nameplate (MonsterService makeBossInfo): DMG FOCUS = the
    MonsterTypes type that beats the boss (x Bonus) + its own type, then drop chances (drops + card + Mystery Blade
    BladeDrop.BossChance), max 6 lines, rarest kept. Testing tip: a module required from execute_luau is a separate
    copy (MS.Spawn there parents to nil); wait for BossService (first spawn 60 + index x 20 s after start).
    v0.25.136 (owner: far islands should show faintly): outline math moved to `Shared/Modules/IslandOutline`
    (Radius / Beach / Near / Hash; World/IslandShape uses it). WorldCull builds a stand-in per island (24-stud
    outline rows, rock + grass + sand, tree clumps, a few roofs; folder workspace.FarIslands) shown only while that
    island's scenery is culled. Owner, next pass: important buildings designed properly (bigger, enterable, NPC
    inside), filler houses stay simple models; buildings bigger than now; redesign mountains as real ranges/ridges
    (they shape rivers, climate, borders) instead of round mesa blobs.
    v0.25.137 (owner clip: "damage focus" = the reference's Damage Progress): the BossInfo billboard is gone; bosses
    carry attrs BossDrops ("name|chance;...") + BossFocus (type id) + DmgShare ("Name|UserId|share;...", MonsterService
    shareUpdate, 0.4 s throttle) and HUD.updateBossPanel draws DAMAGE PROGRESS (yours gold, kept on row 6) + ITEM
    DROPS under the target bar. Reference findings + the next passes: docs/Plan-Worldbuild-v2.md. Video refs >10 MB:
    the owner downloads them to Downloads, frames are cut with Blender's sequencer (blender -b script: strips
    new_movie + render per frame, contact sheets with PIL).
    v0.25.138 (owner): the boss lines are floating outlined text (no panel background), rows 14 px Display font.
    v0.25.139 (owner): the BossIntro name + bar STAY at the top with live HP while the boss lives and you are near
    (State.bossBar; gone after 3 s beyond 170 studs / 420 for sea bosses); the HUD target bar hides for that boss and
    the boss text sits under the intro bar (y 200). DmgShare value = your damage / max HP (not a share of the total).
    HUD target bar hides beyond 70 studs (bosses 170), selection cleared beyond 90 / 220. Readability: no white reach
    ring and no red target ring in manual mode (Auto keeps both).
    v0.25.140 (owner, Plan-Worldbuild-v2 pass 1): ENTERABLE buildings: Kit.House opts.hollow = "tavern" | "smithy" |
    "shop" -> ground floor of 1-stud wall slabs with an open 6x7.6 doorway, plank floor (top y 1.4), ceiling beams,
    warm PointLights, `Kit.Interior(cf, w, d, kind, fh)` furnishing (L bar + stools + bottle shelves / forge + anvil +
    weapon rack / counter + goods shelves); `Kit.InteriorSpot(d)` = NPC local z at the back. No rng in interiors.
    Wall furniture: local -Z must face INTO the room. api.npc extra.Lift raises an NPC onto a floor. Daybreak HALLS
    (ring angle -> size/interior): Sunrise Tavern (+ a Tavern Keeper inside), Blacksmith, General Store (stall gone).
    WORLD_VERSION 38. Owner next (24 Nov): monster zones readable from the map itself (no labels), and a quest
    giver of its own on each island (not only Rowan). `python` in Git Bash is the Store stub (does nothing): use
    Blender's python for scripts.
    v0.25.141 (owner): Sunrise Tavern porch awning raised above the doorway (posts 9.6, stepped striped Plaster wedges
    at y 10.4), Kit.House opts.signLift (tavern sign 3.6 up, over the awning). WORLD_VERSION 39.
    v0.25.142 (owner: buying crew felt like a slave trade): RECRUIT crew. `Config/Recruits` (one seed -> name, race +
    variant, job Gunner/Rower/Carpenter/Cook, 1-3 stars, what they want = Doubloons or a job item, a line; Look(c) on the
    SERVER only (Looks.Random iterates pairs); Bonus(list) capped). `Services/RecruitService`: 4 sailors per Tavern
    Keeper (spots in the keeper's space, outside its ring), rotate every 15 min, prompt Talk (E) -> push OpenPanel
    Recruit -> `Panels.Recruit` (portrait = clone of the world model) -> `RecruitCrew` { key } (near check, bunks, pays
    coin or RemoveItem) -> p.recruits { seed, name, race, variant, prof, stars } + p.crew. `DismissRecruit` { seed } or
    { deckhand = true } (old unnamed crew = p.crew - #recruits). New saves start crew 0. Effects: Launch adds
    Bonus.speed to shipSpeed, ship.reloadMult; RecruitService 1 s tick: Carpenter `ShipService.Patch`, Cook heals players
    aboard. `addRecruits` (ShipService, forward-declared above Launch) welds their figures at posts (Gunner behind
    cannons, Rower at OarBench, rest on deck) with a name tag. `Controllers/RecruitLife` walks the tavern sailors around
    their spot locally (legs/arms swing, stop + face you within 8 studs). Daybreak: only the tavern's keeper (harbor one
    removed). UI.Button returns (button, HOLDER): position the holder. WORLD_VERSION 40.
    v0.25.143 (owner: monster spots should read from the map, no labels; quest givers all looked like Rowan):
    `World/MobZones.Build` (runtime, from MS.SpawnIslandMobs: needs raycasts) dresses every Islands spawn with radius
    >= 12 (sp.lair = false skips one, e.g. Daybreak Bandit Hill which has its own camp): 4-stud worn tiles on ground
    materials, a border open toward the island middle (camp stakes / rocks + bones), a lair at the back by THEME
    (camp tents+fire+flag for humanoids, den rock cave, grove giant stump for monkeys, wallow mud + broken fence for
    boars). Tiles = Sand material in dirt colors, only on plain Grass (farm plots, paths, raft, paving stay). Humanoid = MonsterLooks.ById. CanQuery off (mob ground rays + clicks pass). ModelFactory NPC_LOOK
    now takes shirt/pants/shoes names, hat (overrides the caller's; "none" = bare), race + variant; one entry per
    Quests.Guide name; new voxelHat kinds tophat / toque / headscarf. WORLD_VERSION 41.
    v0.25.144 (owner refs: block-column sea, white crests, dark troughs, LOW waves): `Shared/Modules/Waves` (3 sine
    trains, Amp 1.5, Damp = Doldrums 0.25 + fade near island edges, Now = GetServerTimeNow) is the ONE sea surface:
    ShipService stepShip heaves to the mean of 4 hull samples and pitches/rolls from their slope; client
    `Controllers/VoxelSea` draws it as CELL 4 block columns (N 40/52/64 by quality, off on Low) around the camera,
    toroidal recycling (only new cells raycast: land = hidden, shallow sand = clear turquoise), 0.5-stud steps, 12-band
    color ramp, edge fade into the flat Ocean parts which it lowers locally by Amp + 0.3. Narrator TTS Pitch -2.5 /
    Speed 0.95 (owner: deep is fine but hard to understand); gen_voice DEEPEN milder (regenerate the wavs before the
    6 Dec upload). Owner plans a cutscene after character creation -> PLAY (not started).
    v0.25.145 (owner: square patch following the camera looked bad, waves too low): Waves.Amp 3, SHORE 60; VoxelSea =
    TWO tiers (fine 4-stud cells every frame + coarse 12-stud cells every other frame out to ~290 studs, coarse hides
    where the fine one is), coarse rim fades height + color (FADES palette) into the flat sea, which is recolored
    locally to FLAT (SmoothPlastic, opaque) and lowered by Amp + 0.4. ~4600 parts on High, ~72 fps in Studio.
    v0.25.146 (owner refs: bosses inside big structures, execution platform back on Epilogue): Marmalade `bigTop`
    (BIGTOP local (0,-56) r 22 on the boulevard: 20 striped wall facets, tied-back entrance flaps toward +Z + sign,
    stepped striped roof, sawdust ring, blue bleachers on the back half, 4 hanging lamps) around Captain Confetti;
    boss `indoorY` (Islands) = BossService ground ray starts there (under the roof). Epilogue bossSquare: Mist
    Commodore's execution stage (brick plinth, deck H 7, front stairs into the square, rails, lantern posts, banners).
    WORLD_VERSION 42.
    v0.25.147 (owner ref: block-built circus big top, bigger/taller; the clown gang has taken the town): Marmalade
    BIGTOP = stadium tent (poles x +-22, rs 28, centre local (0,-40)) on a 2-stud grid: roof block per cell (concave
    curve, sag between the poles, block reaches its lowest neighbour), stripes by `redStripe` (odd counts: colors
    alternate at the seams, asserted), wall ring with the door at +Z, marquee sign CONFETTI CIRCUS; inside = the show
    (plank floor, ring, grid bleachers, stage + curtain, tightrope, trapeze, SpotLights, garlands, drums, fire hoop,
    cannon). `townStory`: barricade + KEEP OUT at z 60, Crew checkpoint camp on the crossroads (ClownGrunt spawn moved
    to (0,38), lair = false), wagons, crew bunting, empty lion cages, hashed confetti, Crew flag on the town hall.
    First column of houses skipped for cz < -2. Story-layout rules + mini-boss proposal: docs/Plan-Worldbuild-v2.md.
    WORLD_VERSION 43.
    v0.25.148 (owner): MINI BOSSES = Islands `minis` (NOT `spawns`: WorldBuilder reserves room per spawn, which would
    shift generated islands, and hunts/dailies/quest arrows read spawns): Monsters `mini` = slam | charge | summon
    (MonsterService miniSpecial every 11 s; summon = up to 2 noRespawn CircusLions), gold ELITE plate + attr Elite,
    def.respawn 6-8 min. BanditChief (Daybreak Bandit Hill), SpoiledEnsign (Conch T2 street), BeastTamer (Marmalade
    east cage); own items ChiefFurMantle / PamperedShades / TamerWhip (Config/Accessories, no acc_ icons yet).
    Captain Confetti specials = confettiSpecial: F_SplitCannon line + F_SplitFestival ring (FX "BossFruit" ->
    VFX handler -> FruitFX.Play with the boss model as `char`; FruitFX limbPieces works on R15Mob VoxelBody) + charge.
    Dash: FallingDown/Ragdoll disabled during the burst (+0.35 s), Heartbeat rays at knee/chest end it at a wall.
    Recruits v2: 5 tiers (Recruits.Tiers, StarWeights), all-random look, `skill` 80-125 + `trait` (other job x
    TraitShare), R.Effects/Record/ValidRecord, Rotate 600 + R.NextIn (windows count down from GetServerTimeNow);
    RecruitService stands models on the floor (ray under the spot, feet offset from the bounding box), stud-sized
    tags (MaxDistance 45), `MakeContract` { seed } -> CrewContract item with entry.recruit, `SignContract` { uid };
    ItemDB.ForEntry names a contract after its sailor (rarity = tier). DataService `crewV2`: crew = #recruits once.
    Kit.House ridge sits on the top Voxelize step (roofH x (n-0.5)/n). VoxelChar: every same-limb coplanar face pair
    (shirt x pants, pants x shoes, checked in Studio with VC.Preview) moved apart 0.01-0.04. Job Master aura lives in
    `bg` behind the view, plainLight. Map: sea gradient + hashed pixel crests, Crimson Wall = offset stone blocks.
    WORLD_VERSION 44.
    v0.25.149 (owner: clothes still flickered): real avatars are ~1.06x the R15 rest sizes, so gaps tuned at rest broke.
    VC.Apply now builds at REST (place() returns the rest pose) and scales each block with its limb (k = mean
    live/rest ratio); `Shared/Modules/Coplanar.Fix(items, fixed)` runs on every built look (buildAll = buildBlocks +
    Fix, rest space) and in Accessory.Wear (outfit vs VoxelBody + other outfits): a same-facing coplanar face pair of
    different color/material overlapping > 0.01 grows the smaller block 0.024 on that axis (4 passes, ~20 ms/char).
    Checked in Studio: every shirt x pants x shoes + every accessory = 0 left. Do not hand-tune 0.01 offsets any more.
    Recruit stage = white base + tier gradient + UI.Halftone + UI.Sparkles, gold ribbon text. VoxelSea FLAT = deep blue
    (12,54,102). Quest texts "Reach X". Courier Gull Post (FastTravel) stands in the turned shipyard group (Daybreak
    keeps its harbor one), layouts no longer place one; FastTravel lands 6 studs in front of the destination's post.
    Marine Registrar at Conch Bay (-13, 189) by the main stairs. WORLD_VERSION 45.
    v0.25.150 (owner refs: ships): no shipyard platform/crane/rails: boardwalk + mooring posts, the Plot part is
    invisible at y 9 and the design hovers over the water (Builder camera pitch -1.1..1.45 looks from below).
    `Config/ShipPresets` = Dinghy / Sloop / Galleon designs (builder helpers add/box/big, `P.Cost(design)` = beli + Wood
    by block count, other materials x150 beli, `P.Check(cells)` run by ShipyardService at start) -> Shipwright tab
    "Buy a Ship" -> `BuyShipPreset` { id, slot } (near Shipwright, no launched ship, refunds the slot's old parts).
    Player ships launch WYSIWYG (`dress = false`: no DressHull; SizeClass still set) with `ShipModel.FactionColorFn`
    (Marine = white/navy). ShipParts Stairs / Railing / Barrel; MaxParts 320; BuildPart = shaded hull blocks with seams,
    trims, rivets / corner posts, deck seams (Lantern no longer caught by the slab branch). Sails: tag "ShipSail" +
    attr Kind; ship attr "Sails" 0..3 from throttle (ShipService); `Controllers/SailCloth` hides the sail locally and
    draws 8x8 Fabric cells welded to it (rows by level, stepped billow toward the bow, flat emblem plateau, furled roll)
    + SurfaceGui emblem from `Config/SailArt` (16x16 hex-palette strings: ship attr SailArt, else Pirate skull / Marine
    anchor-star by Kind or ship Faction; SailColor attr overrides the cloth). Emblem editor in Crew = next version.
    WORLD_VERSION 46.
    v0.25.151: sail cloth + the server Sail part use Plaster (Fabric's MaterialService variant renders dark blue).
    Presets sit on a V keel (y0: PlankWedge r1 / r3 bilge sides + OakBlock keel, bow wedge), deck at y1, bulwarks y2,
    castles y2 + rails y3; masts start at y0 (through the keel). Checked in Play: furl/unfurl, emblems, Buy a Ship page.
    Rojo serves the MAIN checkout: merge before testing in Studio.
    v0.25.152 (owner: ship builder felt locked to a grid, wants a free Shipshaper-style editor): ship design v2 =
    `Shared/Modules/ShipHull` ({ v = 2, hull = { nodes = {{z, w, d, s}}, bow, stern, wall }, items = {{ id, x, y, z, r,
    sx, sy, sz, m }}, paint, paid }; x across, y 0 = deck top, z from the stern; m = mirrored pair). Hull = 1-stud voxel
    slices from Catmull-Rom node widths x section curve (V/U/F), raked bow/stern, stripe + deck + keel + bulwarks
    (model "Shell", Smash never breaks it). Physics-lite: waterline from layer volume, GM stars, problem sinks /
    floods / capsizes -> not valid. Cost = hull volume + items; ShipyardService `BuildSave` sanitizes the whole design
    and pays/refunds only the delta vs design.paid (BuildPlace/BuildRemove gone); BuildEnter converts v1 grid ships
    (ShipHull.FromV1, paid = their part costs). ShipStats.Parts(design) = Expand (mirror copies, model Index order) for
    cannons; ShipService sits the keel at SeaLevel - draft + list/trim/heel. Presets are v2 builders. Builder.lua =
    client-side preview with tabs HULL (drag node handles) / PARTS (place, drag, turn, scale, mirror, clone) / PAINT,
    live stats, SAVE / UNDO / LAUNCH / EXIT. Studio MCP clicks use GUI AbsolutePosition (screenshot y - 58).
    v0.25.153 (owner pick: Plan-Ships-v2 items 1-37, 3 phases; phase 1 = rules): Rudder part (Core, required, max 1;
    `ShipHull.EnsureRudder` adds a free one to old saves in DataService load / FromV1 / presets and adds its cost to
    design.paid so SAVE does not bill it), turn = lengthTurn x rudderK (0.25 without). Hull `material` Pine/Oak/Iron
    (`ShipHull.Materials`: dens/hp/beli/wood, iron = IronIngot per volume, bands). Keel part (keelArea cuts `ph.heel`,
    stepShip rolls by heel x sails x wind). Cannons: Swivel/Light/Heavy/LongGun/Carronade/Mortar with bore (sx) +
    barrel (sz) scaling (`ShipHull.CannonStats`), Mortar lobs. `ShipHull.Arcs(design)` = per gun fire spans (bulwark
    unless the gun stands at a port = |x| > top half width - 4, other item boxes at muzzle height, masts count as a
    post): server volley picks guns by bearing InArc, each gun has its own readyAt (Reloading / outside arcs messages);
    cannon models carry Arcs/Face/Range attrs for Sailing drawAim. Sails/oars: best counts fully, next x0.85 / x0.9,
    Speed uses max(sail, row). Builder: PINE/OAK/IRON row, SAIL/ROW/TURN/HEEL stats, weight % line, POWER cards,
    BORE/BARREL + HEIGHT/LENGTH steppers, blue/orange arc rays on the selected cannon, HULL tab scrolls. Catmull hull
    widths overshoot the node width (Galleon 12 -> 12.5): guns meant for ports sit within 4 of the real edge.
    Rojo: if Studio shows the old Version, start `tools/bin/rojo.exe serve default.project.json` in the main checkout.
    v0.25.154 (owner pick, Plan-Ships-v2 phase 2 = editor): ShipHull bow/stern styles (`hull.bowStyle` clipper / round
    / spoon, `hull.sternStyle` transom / round / galleon: taper power + square/flare in Slices), hull detail flags
    seams / rivets / trim / noName (NameBoard SurfaceGui on the stern). ShipParts `conform` = house (Castle Deck) / rail
    (EdgeRail) / awning: always x 0, width from the hull rows minus `ConformInset` (`ShipHull.ConformRows`, Expand sets
    sx), built by buildConform when BuildItem gets `design` (5th arg: pass it). New parts Balcony, Bowsprit (max 1),
    Flag, FlagLine, Window / EntryPort / Ladder (`wall = true`: Builder surfaceSpot(pos, skip, id) takes vertical faces,
    r from the normal, model -Z faces out), Hatch, RopeCoil, Crate; category Decor. Builder: green "+" handles add a
    point, holding a white one HOLD_DELETE still removes it, Shift + wheel over bow/stern cycles the style (plain wheel
    always zooms), item handles in selHl (i_sx / i_sy / i_sz / i_su / i_turn), right click < 6 px / 0.4 s = openMenu
    (item actions, or SUGGEST by zone; deck spot wins over walls), selMirror = which copy was clicked (DEL SIDE / BOTH,
    CLONE makes the missing twin). ShipyardService `ShipTheme` { op list/save/delete } = p.shipThemes (8). Money: design
    `gift` = the free part of `paid` (`ShipHull.Delta(cost, paid, gift)` -> pay, refund, gift left; `RealPaid`):
    starter + empty slots = `ShipPresets.Starter(name)` (paid = gift = cost; paid = {} used to bill the whole boat on
    the first SAVE), BuyShipPreset refunds RealPaid. DataService rebuilds old ships once per save (`shipsRebuilt` = 2):
    `ShipPresets.IsOld(d, loose)` (v1, no bulwark = FromV1 fit, bare "Ship N" hull without sail/oar) ->
    `ShipPresets.Rebuild` (preset by old row class, name kept, old real paid on top of a gifted hull). #36 dropped
    (owner: WASD only). Studio MCP: never send Escape (opens the Roblox menu, MenuIsOpen swallows every input after).
    v0.25.155 (owner pick, Plan-Ships-v2 phase 3): TEST SAIL (Builder TEST -> `TestSail` { design } launches the unsaved
    design free at the yard dock: ship.test = no damage, hostile() false, TEST_RADIUS 380, `ShipTestWind`, client panel
    wind +-/DAY/DUSK/NIGHT/LIVE (Atmos.SetClock), `TestSailEnd` -> back in the builder with the edits (Builder testWork)).
    Special weapons = cannon defs with `special` (Harpoon slows the hit ship HARPOON_SLOW 6 s + HarpoonLine beam; FirePot
    lobbed, burns 8 s) in ship.specials (not the broadside, ShipHull.Compute r.specials), R at the helm / HUD (`FireSpecial`).
    KegRack (`kegs`): X / HUD drops a PowderKeg astern (`DropKeg`, arms 2 s, blows under a hostile hull, refills 1 / 20 s).
    Flooding: hits add water (FLOOD_PER_DMG), slowTick turns it into hull damage, BilgePump cuts it; HP bar says LEAKING.
    CrowsNest (`spyglass`) = range text on the aim mark (v0.25.156: a ScreenGui label at the mark's screen point; a BillboardGui never drew there). Lamps:
    PointLight/SpotLight named ShipLamp, ship attr Lights auto/on/off (`ShipLights`, HUD LAMPS), Searchlight part. Gun-port
    lids PortShut/PortOpen in the hull shell (ShipHull.PortSide), open 8 s after firing, shut on the low side when the
    steady lean > PORT_HEEL 0.15 (guns there cannot fire). Settings `shipEasy` (Interface toggle) = level hull.
    v0.25.156: title menu = DataService.PrefetchSlots on PlayerAdded (slot keys + account read in parallel, the first
    MenuSlots takes it, menuCache edits win); Menu shows no character until MenuSlots answers (was the default look).
    UPDATE LOG keeps at most 6 lines (17 ran off the top of the title screen). Aim lines need Manned > 0 (a new save
    with no crew sees no aim at all). Checked in Play: range tag "65 / 230", own character on the title screen. Harpoon
    (hit, rope Beam, NPC 27.6 -> 10.9 studs/s) and keg (180 dmg under an NPC hull) checked in Play too. A forward-facing
    harpoon at the Sloop bow got NO arc (bulwark, not at a port), fixed in v0.25.157:
    v0.25.157 (owner): BOW CHASERS: ShipHull.Arcs lets a special gun (harpoon / fire pot) with |x| < 3 and z > L - 10
    fire over the stem (the bulwark crossing ahead of it counts as a port) and past jib / bowsprit / figurehead boxes
    (ShipParts `figurehead = true` on RamHead / LionHead): -50..50 on every preset (Galleon: on top of the forecastle,
    y 1.5). Checked in Play: bow harpoon hit a Marine ship 14 deg off the bow.
    v0.25.158 (owner: the ball figureheads looked like round blobs): RamHead / LionHead = block carvings in ShipModel
    BuildPart on an 8-cell grid of the footprint (ram: long face, curled ivory horns; lion: rayed mane, open mouth),
    only the stem mount collides. Paint zone `figure` (H.Zones / ZoneName FIGURE / DefaultPaint gold, Marine white):
    H.BuildItem passes PaintOf(design).figure as the color for `figurehead` parts; ScaleRule figurehead = xyz 0.6..2.5.
    Builder fills paint zones missing from older saves with DefaultPaint (theme SAVE needs every zone). Bow fire pot
    checked in Play (hit 900 -> 860, burn ticks to 711). Builder checked in Play: WIDTH/HEIGHT/LENGTH steppers +
    FIGURE red -> SAVE -> LAUNCH: the server ship's RamHead has the same size (6.25 x 6.04 x 8.09) and color.
    v0.25.159: figureheads stay on the centre line like conform parts (Builder newItem + drag, ShipHull.Sanitize x = 0;
    an off-centre old save is fixed on its next SAVE). Lion checked in Play the same way (card place, steppers, min 0.6
    clamp, FIGURE blue, paint theme save with 7 zones, LAUNCH -> centred). Simulated mouse drags (MCP mouseButtonDown +
    moveTo) do not move builder items: test drag code another way.
    v0.25.160 (owner): Marines pick the figurehead color freely (no livery override for Paint:figure; PAINT note says so).

## Remake (branch `remake`), 0.1.x

   R1a (0.1.1-remake): `Services/GuardService` (Block F / Parry / Posture / dash i-frames / server-side fall damage,
   called from CombatService.MonsterHit + PvP hitTarget + Dash), client `Controllers/Stamina` (dash, sprint; bars under
   the screen centre, hidden when full), `Controllers/Guard` (F hold, BLOCK touch button, clip Guard_Block NOT uploaded:
   plays in Studio only), `Controllers/HurtEdge` (thin red edge per hit), VFX handlers.Guard. Checked in Play vs
   Mountain Bandits: block 37 -> 11, parry = DAZED, dash = DODGE, 70-stud fall -49% HP, 130 studs = knocked down.
   MCP keyDown does not keep a key held (IsKeyDown false): test held keys by invoking the Request remote from the client.
   R1 HUD (0.1.2-remake, owner: "easier to read, not cluttered"): PC menu = ONE row of 8 icon tiles under the currency
   pills (HUD.Layout rowMenu: CellSize 62, scale 0.8, tiles' TileLabel hidden, name + key in a tooltip); right side of
   the screen left empty (toasts / style meter at the edge). Hidden until useful: party strip (only in a party), faction
   pill (only Pirate / Marine), locked skill sets + empty skill slots, hunt card (only while a hunt runs). HUD tooltips
   drop when a window opens. Phone (compact) layout unchanged apart from those hides; not checked on a phone yet.
   HUD 2 (0.1.3-remake, owner: vertical bars, portrait may go, no Auto): the character card + level ring + portrait are
   hidden (still built: refresh / EXP orbs use them); `vitals` = HUD buildVitals: 3 vertical tubes (HP, SP, thin EXP)
   over a small level badge bottom-left, no text (numbers in the tooltip), tubes keep the :Set / :SetColor shape of
   UI.Bar so `bars.hp / bars.sp` point at them. No Auto Battle (GameConfig.AutoBattle = false: Combat.SetAuto refuses,
   AUTO switch + gear hidden; tutorial T04 is now "Guard Up" = QS.Event "Guard" from GuardService block/parry).
   Hotbar = CanvasGroup "Hotbar" (24 px head room so hover jumps are not clipped) fading after HotbarFade.Calm s
   (back on State.lastCombat, a click, a non-movement key, the pointer near the bottom, blocking, HP < 35%; touch
   only fades to 0.55). Quest tracker = one 36 px line (goal, count, distance), click = Quests window Story tab, which
   now has a NOW card with Replay talk + Skip tutorial. Menu fold tab hidden in row mode. Checked in Play on PC.
   R1 parkour (0.1.5-remake): `Controllers/Parkour` (GameConfig.Parkour) modes climb / wallrun / hang / mantle / vault
   / slide. Physics = PlatformStand + LinearVelocity + AlignOrientation (like Flight); vault and mantle drive r.CFrame on
   a bezier (lv.MaxForce 0). Space facing a wall = climb (W = up whatever the camera: `stickInput`), the top = hang,
   Space = mantle; sprint-jump beside a wall = wall run (Space = kickOff to the next wall, `carry` keeps the outward
   push WallJumpCarry s or Humanoid air control eats it); Space while climbing = back flip; falling past a ledge = auto
   hang; sprinting into a low wall (VaultMin..Max) = vault, thick = mantle; Slide key (Ctrl) while running; Q while
   falling fast = roll (`Parkour.TryRoll` from Combat.Dash; reach = max(RollNear, |vy| x RollLead); running fast rolls
   by itself above RollAuto). Climb / wall run drain Stamina. Server (GuardService): Net "Parkour" grab (8-dir wall ray
   within GrabWall -> no fall damage for GrabGrace) / roll (fall damage x RollMult, knockdown height x RollDownMult);
   fallHit is delayed 0.15 s so those reports arrive first. Combat / Sprint / Guard refuse while Parkour.Busy() (not the
   slide). Clips Parkour_* in AnimClips NOT uploaded (Studio only). No server anti-warp check yet. Checked every move in
   Play on a sky course (the Daybreak map has props that block test runs: build test courses at y 400).
   R1 stats (0.1.6-remake, Plan-Remake sec 3): `Formulas.StatNames` = VIT END WIL WPN MAR FRU (`StatInfo` names
   Vitality / Endurance / Willpower / Weaponry / Martial Arts / Fruit Mastery), GameConfig.Stats (Start 6 + PerLevel 3,
   1 point per +1, MaxStat 100 each, MaxTotal 300 together; `PointsAt(level)`, `Spent(stats)`; level-up sets statPoints
   = PointsAt - Spent). Attributes start at 0; DataService load: `statsV ~= 2` -> stats zeroed + every point of the
   level back (statsV is NOT in the template: reconcile would skip the migration). Item / card / fruit / Toki bonuses
   use the same UPPERCASE keys (Items, Cards, Fruits.stats, Toki stats, ItemDB ascend; `Formulas.StatLine(def)` prints
   them). Derived: ATK = Martial Arts with Fists / Knuckles / Shoes (`Formulas.Martial`, d.martial) else Weaponry,
   MATK (magic weapons) = Weaponry, `d.fruitAtk` = Fruit Mastery (CombatService passes magic = "fruit" for every fruit
   hit: hitTarget picks fruitAtk; only magic == true is a never-miss half-DEF spell), Endurance -> d.maxStamina /
   d.staminaRegen (player attrs MaxStamina / StaminaRegen read by Controllers/Stamina) + FLEE + move speed, Willpower ->
   SP, MDEF, KnockdownService will power (WillPerWil), SP regen. No luck stat (card drop chance is plain). Class
   `build`s use the new keys (Auto upgrade + Job Master rings). Monster types (STR/AGI/DEX/INT) are untouched until the
   damage-type pass. Checked in Play: old save migrated (Lv 2 = 9 points), +5 END -> Stamina 105, punches kill monkeys.
   R1 damage types (0.1.7-remake): `Config/DamageTypes` = Slash / Blunt / Pierce / Element (Info: icon sword /
   knuckles / musket_ball / flame), Weak 1.3 / Resist 0.7, `Weapon` map (Fists/Knuckles/Shoes/Hammer/StormBaton Blunt,
   Sword Slash, Slingshot Pierce, MedKit Element), `Of[monsterId] = { resist, weak }` (first pass, owner: tune per
   island in R5; edit only this table), `Mult(dtype, id)` -> k, "weak"/"resist". CombatService hitTarget: dtype =
   opts.dtype (skill field `dtype`) or Element for fruit hits or the equipped weapon's; MS.Damage(..., match) -> Damage
   FX `match` -> VFX "WEAK!" / "RESIST" over your own numbers. The class type matchup (MonsterTypes.Mult both ways) is
   gone from combat; MonsterTypes stays only for monster fighting styles (Monsters TYPE_OF) and card art. Nameplate =
   chip row on top (CHIP_ROW 0.27 of a taller plate: BillboardGuis clip outside their box), weak "+" green left,
   resist "-" red right. BossFocus attr = the weak type (HUD "WEAK TO: X x1.3"); Index monsters "+WEAK -RESIST" once met.
   R2 character creation (0.1.8-remake): `Config/Origins` (Order Castaway / MarineCadet / BountyHunter / Outlaw /
   RelicSeeker: story, perk, limit, island, npc role for the start spot, faction, bounty, kit, mult; WeaponOrder Fists /
   Kicks / Katana / Musket / Hammer / Powders -> item *_Plain + dtype + stat; `O.Mult(origin, kind, level)`).
   `Services/OriginService`: Apply(d, origin, weapon) once per slot (weapon replaces the starter Knuckles entry, kit,
   faction, bounty, d.originSpawn), SpawnCFrame (first spawn 8 studs in front of `WB.FindNPC(role, island)`),
   RewardMult(p, src, "exp"|"beli") (src { kind mob|boss|chest|dungeon, human }) used by PS.GiveExp (5th arg src),
   PartyService.ShareExp, MonsterService drops, ChestService, DungeonService; DamageMult in CombatService hitTarget.
   Menu: saving a NEW look (or PLAY on a slot without an origin) -> screens "origin" -> "weapon" -> SET SAIL =
   MenuSaveLook { origin, weapon } then Play; MenuPlay refuses a slot without one. Any weapon for anyone (Inventory
   class lock removed). Races give stat points: Looks heritage `stats` -> Formulas.RaceStats (Stats BONUS column).
   All Origins start on Daybreak for now (Origin islands in R5). Checked in Play: old save -> Outlaw + Katana -> spawned
   at the Tavern Keeper, Pirate, bounty 5000, Sword_Plain held, Islander +2 VIT +2 WIL. Musket card shows the old
   slingshot icon (new musket icon later).
   R3 talents + mastery + weapon arts (0.1.9-remake): `Config/Talents` (36 cards Common/Rare/Epic, `need` = stats
   totals / any / mastery / level, `bonus` keys read in Formulas.Compute: staminaPct, speedPct, blockCut, postureCut,
   parryAdd, fallCut, dodgeAdd, dmgSlash/Blunt/Pierce/Element -> d.dmgType, lastStand, shipHitMult, burnKick ...) +
   `Services/TalentService` (p.talents / talentPicks / talentOffer; one pick per base level, offer = 3 weighted cards
   you meet and don't own, Net "TalentState" / "TalentPick" {id}, push "Talents", attrs TalentPicks / TalentOffer;
   DataService `talentsV` migration gives old saves level - 1 picks). `Config/Mastery` = 5 FIELD jobs (Shipwright /
   Navigator / Cook / Doctor / Gunner, Lv 1..50, passive perks at 10 / 30 / 50, `M.Gain` XP per action) +
   `Services/MasteryService.Add(player, field, xp)`: repairs (ShipService.RepairNearby), helm time on your own moving
   ship (1 s loop, ship.speed), food (InventoryService UseItem, Feast via PartyBuff foodHeal), heals on others
   (CombatService.HealPlayer, self x0.25), revives (KnockdownService), cannon hits (ShipService impact). No classes:
   `GameConfig.WeaponArts` -> PS.FollowWeapon on equip/unequip/enterGame picks the old tier-1 class of the weapon
   (WEAPON_CLASS, Fists = Brawler) and swaps its saved Job level / skills / bar ("Arts Lv."), ChangeJob refused, Job
   Master opens Talents. Client `UI/Talents.lua` (Pick window = 3 big cards, Talents window tabs Talents / Mastery),
   menu tile "Talents" key T with a picks badge, hotbar set 1 = "ARTS", Auto Battle key F10. Station Assignment and
   Mastery actives (plan Lv30/50) come later; class hpMod/spMod still follow the weapon's class. Checked in Play.
   0.1.10-remake (owner): NO Job Master NPC (Daybreak, Epilogue, WorldBuilder standardNPCs): each spot keeps its
   ctx.reserve so later layout / Kit.rng use is unchanged (WORLD_VERSION 47). Tutorial T09 (same slot, no save shift)
   = goal kind "Talent" (state goal in QuestService: own `count` talents); T08 reads "Reach Arts Lv.5". Relic Seeker
   starts by the General Store keeper (Origins npc "Shop").
   0.1.11-remake (owner: Mastery must not need a weapon): General Store `Bandage` (allyHeal 0.25: InventoryService
   UseItem heals the most hurt party member within 20 studs, never a downed one, else yourself, through
   CombatService.HealPlayer with you as healer = healMult + Doctor XP) and `PatchPlanks` (shipRepair 0.06, 150).
   Ship repair items refuse on a full-HP ship (were used up for nothing). Icons reuse medkit / wood.
   Next: docs/Plan-Mastery-v2.md (owner table: per-job XP sources, Lv 10 passive / 30 unlock / 50 skill, shared
   Timing Bar, Cook stars ★1-3, Gunner perfect reload + shot types, Navigator wind direction + currents + weather).
   0.1.12-remake = Plan-Mastery-v2 M1 + M2. Config/Mastery: perks per the owner table (`soon = true` = later phase, Mastery
   tab says SOON; new bonus keys plankSave / itemCdCut -> Formulas d.plankSave / d.itemCdCut, used in InventoryService
   UseItem), `M.Timing` + GreenWidth(level) + Needle(t). MasteryService.TimingStart(player, field, data) /
   TimingFinish(player, token, clientT) -> quality 1..3 (client t must lie in [serverT - Lag, serverT + 0.05]);
   client `UI/TimingBar.Run(run, opts)` (CAS sinks Space/E/Enter above Hotkeys). Cooking: `Config/Recipes` (10 recipes,
   S Lv1 / M Lv10 / L Lv30 / Feast Lv50, kind -> star buff), Items: ingredients RawMeat / FreshFish / Tangerine / Spice
   (General Store; beasts drop RawMeat, NPC ships FreshFish + Spice), GrilledFish / FishStew / PepperSkewer /
   LeviathanFeast (party buff), `<id>_2` / `<id>_3` star copies (Tasty / Delicious: heal x1.2 / x1.4 + buff), every
   cooked item has `sellCap` = 0.9 x ingredient cost (ShopSell uses it). Item `buff = { id, stats, dur, party }` ->
   CombatService.AddBuff (stats hpRegen / spRegen in the regen loop, stamRegen in Formulas, atk, def). Star dishes share
   the plain one's cooldown (cookedFrom). `Services/CookService`: a "Cook" prompt on every Fire under World / Handmade
   (not within 20 studs of a shop-zone NPC: forge), tag CookFire, push OpenPanel Cook -> `UI/Cook.lua`; CookStart /
   CookFinish. Profile push carries `mastery`. Icons reuse meat / sharkfin / juice / flame (own pixel icons later).
   Checked in Play: 16 fires, green = 3 stars, yellow = 2, a forged late time = 1 star, buff "Food" applied.
   0.1.13-remake: Timing.Lag 0.9 (only a sanity check: the client knows the zones; wide so high ping is not judged
   late). Cook window: module-wide `busy` (E on the fire mid-cook does not rebuild it), State listener disconnects on
   win.frame.Destroying. Beasts drop MeatOnBone again at half the old chance next to RawMeat. Real mouse click and
   Space on the bar checked in Play (Space sunk, no jump). Most CookFires are MobZones camp fires (mobs within 5-30
   studs); the quiet one is the Daybreak spawn campfire next to Rowan (E there talks to Rowan unless you stand on
   the far side). Mastery BASIC-set skills (plan M1) moved to M3/M4.
   0.1.14-remake = Plan-Mastery-v2 M3 Gunner (`MasteryCfg.Gunner`: Reload / Shots / ShotOrder / Broadside). ShipService
   `fireMain(player, data, broadside)` behind FireCannons + new `Broadside` request; volley(..., guns, o) takes
   o = { shot, ignoreReload } and returns firedGuns; fireBall / impact carry `shot` (Chain: s.chainUntil / chainSlow in
   stepShip maxSpeed; Bomb: splash x radius for ships + mobs, crew x mob damage; FX Cannonball kind chain / bomb).
   Shot = ship.shot (attr Shot), `SetShot` checks Gunner lv; Gunpowder (now in the General Store) is taken once per
   volley AFTER it fires; none = ship.shot back to Round + note. ACTIVE RELOAD: after a player volley with reload
   > 0.6 s, ship.activeReload { start (server time), dur, green, yellow, guns, used } -> attrs ReloadStart / ReloadDur /
   ReloadZone "ga,gb,ya,yb" ("" once tried); `ActiveReload` { t = client GetServerTimeNow } (Timing.Lag check):
   green = fired guns ready now, yellow = their remaining reload halved, XP Gain.ReloadPerfect / ReloadGood.
   Broadside: player attr BroadsideReady (server time), Gunner Lv 50, x1.3, every gun that bears (crew limit ignored).
   Client Sailing: reload bar zones + "F IN THE GREEN", `Sailing.Fire` (F / FIRE button: active reload first),
   `Sailing.NextShot` (Z), C = FireAtNearest("Broadside"); ship card row3 (shown from Gunner Lv 30), card x 62 (clear
   of the vitals tubes); Combat passes Z / C at the helm. Admin cmds `field` "Gunner:50" and `crew` N (Studio tests;
   re-summon the ship after crew). F / C need a target: a ship within 280 or the aim mark, which MCP's moveTo does not
   show (use a click on the water, or Net.Request with a target, in tests). Test fights sink NPC ships = real rewards
   on the owner's save: keep tests short. 0.1.15: shotFor never mutates; fireMain sets ship.shot = "Round" only
   after a volley fired (a failed volley used to drop the note and leave the HUD on Chain). One real click = -1 powder.
   0.1.16-remake = Plan-Mastery-v2 M4 (Shipwright + Doctor). MASTERY SKILLS = `MasteryCfg.Skills` (class "Mastery",
   `mastery` = field, `lv` = needed level), merged into Classes.SkillById (NOT Classes.Common: skill points must never
   learn them); SkillSets adds them to the end of the BASIC set only once unlocked; CombatService CastSkill casts them
   at skill level 1 (a field level as `lv` would scale them x7-x10). EmergencyRepair (Shipwright 30, ShipRepair,
   power 0.45, `plug`, cd 150; also Sailing ship-card row4 button: E/F/Z/C are Sailing keys at the helm) and
   MiracleMist (Doctor 50, PartyHeal `pct` 0.4 of each one's max HP, `cleanse`). `Combat.Cleanse` drops buffs with a
   negative stat: players have no poison / fire / bleed yet, R5 statuses hook in there (Antidote item deferred to R5).
   Timed repair: Bag Use on a shipRepair item -> `RepairStart` { uid } (same checks as UseItem via repairCheck:
   aboard your own ship, damaged OR leaking) -> TimingBar (Shipwright) -> UseItem { uid, token, t }: MasteryCfg.Repair
   Mult {1, 1.2, 1.5} + FloodCut {0.3, 0.5, 1} (ShipService.RepairNearby / RepairOwned 3rd arg `plug` = true or a share; 1 = flood 0 +
   "LEAKS PLUGGED!"); UseItem without a token = quality 1. `Ship.IsAboard(player, ship)`. Adrenaline Revive
   (MasteryCfg.Revive, Doctor 30): Interact halves the RevivePrompt HoldDuration LOCALLY (attr BaseHold keeps the
   server value), KnockdownService gives the revived player buff "Adrenaline" { def = 0.5 } 8 s. Checked in Play:
   green / yellow / miss repairs, the ship-card button, BASIC V / Z, Mist heal (Admin `shiphurt` N holes your own ship
   for repair tests); Emergency Repair cooldown = State.cooldowns (button + hotbar share it). Revive untested (2 players).
   0.1.17-remake = Plan-Mastery-v2 M5 (Navigator part 1). `Shared/Modules/Wind` (W.Angle(x, z, t) turns once per
   Period 1800 s + a slow sway by place, `W.Cos(fwd, x, z, t)`, `W.SailK(cos, reader)`: With 1.15 / Beam 0.95 /
   Against 0.6, Wind Reader bonus on top when cos > ReaderMin) and `Shared/Modules/Currents` (C.Lanes = an outbound +
   a return lane, Side 160 either side of the line between each pair of neighbouring Islands.List entries, 12 lanes;
   `C.At(x, z)` -> dir, k 0..1: k = 1 - (off/HalfWidth)^2, eased over the first/last 120 studs; Boost 0.25, Drift 5).
   ShipService stepShip (player ships only, NPC ships unaffected): maxSpeed = ShipStats.Speed(stats, wind x SailK, ...)
   x (1 + Boost x curAlong), vel += curDir x Drift x curK; attrs SailK / Current (along -1..1) / CurrentK. ShipStats.Speed
   saturates, so the wind angle moves top speed less than SailK does (48 vs 59). Wind Reader (Navigator 10) = bonus
   windReader 0.15 (Formulas d.windReader) instead of a flat shipSpeed, + sees currents: Sailing zone chip "RIDING /
   AGAINST A CURRENT" (CurrentK > 0.15) + `currentStreaks` (white parts in workspace.GVCurrentStreaks drifting with
   the flow, 14-54 studs out). Helm XP + Gain.CurrentPerSec while curAlong > 0.4. WIND cell: % = Wind x SailK
   (green >= 1.02, red < 0.8) + `WindArrow` (0.1.18: 22 px outlined pixel arrow right of the %, up = the bow).
   Admin `field` "Field:Lv[:xp]". Testing sailing from execute_luau: VehicleSeat.SteerFloat writes get overwritten;
   steer with a Heartbeat loop firing `Net.Get("ShipInput"):FireServer(throttle, steer)` (steer = clamp(-bow:Cross(to).Y
   x 3, -1, 1)), keep each execute_luau under ~40 s (longer ones time out), and keep the ship clear of piers: a ship
   pushed into one pitched 64 deg bow-up, the helm went under water and the Split-fruit tester drowned. A slow Studio
   once took 22 s to rebuild the map and the server hit "Script timeout" in the Start loop (services after it missing,
   requests "unknown action"): Stop + Play again.
   0.1.19-remake = Plan-Mastery-v2 M6 (Navigator part 2). `Shared/Modules/Weather` (W.Storm / W.Whirl numbers,
   W.MinX/MaxX/HalfZ = the sea weather lives in, W.Spots = whirlpool spots at island-pair midpoints, W.At(x, z, list)
   -> stormK, storm, whirlK, whirl, dist; W.Encode/Decode "S,id,x,z,r,vx,vz,k100;W,id,x,z,r"). The SERVER owns it:
   ShipService weatherTick (slow 1 s loop: 3 drifting storms that fade in/out and bounce at the bounds, whirlpools
   open/close at the spots, admin extras) publishes workspace attribute "Weather"; player ships only (NPC + test
   ships ignore it): stepShip = storm wind x WindK (gusty), sideways shove round the eye, whirl pull + swirl (not
   while ship.whirlFree); weatherShip (slowTick) = hull damage x storm k + lightning (FX "Lightning" + Smash) + whirl
   core grind, all x (1 - d.weatherCut), DamageShip adds flood; XP StormPerSec / StormSurvive (>= 20 s inside) /
   WhirlEscape. Ship attrs Storm / Whirl. Navigator 30 Storm Sense = Sailing chip warning within WEATHER_WARN 700
   ("STORM 516m W") + Map layer (Panels: currents as dashes, storm/whirl markers on their own StormMarks layer at
   ZIndex 50, UIAspectRatioConstraint ScaleWithParentSize: FitWithinMaxSize squeezed them to 3 px in the short sea
   band; marker parented LAST + own round UICorner: UI.Corner is always square). Navigator 50 Master Helmsman =
   weatherCut 0.5 + skill HardTurn (kind "ShipTurn" -> ShipService.HardTurn: 90 deg toward the steer side or away
   from the weather, speed kept, whirlFree 4 s; also a ship-card button). Client `Controllers/Weather` (List()
   interpolates storms by velocity; stacked dark block cloud layers + rain shafts, foam-block whirl rings, bolts,
   rain emitter round the camera = px_square streaks, Squash +3: NEGATIVE squash makes flat dashes and the default
   sparkle texture was invisible) + `Atmos.SetStorm(k)` / `Atmos.Flash(k)` (light, atmosphere, ColorCorrection).
   Admin `storm` "storm|whirl|clear" (spawns where the SERVER sees you: anchoring your root from the client stops
   replication, so it lands at the old spot). 0.1.20: DmgPerSec 0.003, Strike 0.08 / 0.025 (0.004 + 0.12 x 3% took
   16% of a galleon in 28 s). Chip order: WHIRLPOOL > STORM > Storm Sense warning. Numbers get retuned per sea in R5.
   0.1.22-0.1.23 (owner refs: a whirlpool must read as a real vortex; the bow follows the flow, the spin flings you out):
   whirlpools carry k (0..1, Form 12 s open/close, wire "W,id,x,z,r,k100"). `Weather.Funnel/DipAt` = the sea sinks
   (Depth 16 + Pit 6, waves smooth toward the eye), `Weather.Stripe/ArmPoint` = 4 log-spiral foam arms turning at Spin.
   VoxelSea draws the funnel only when the whole hole lies inside its coarse tier: it cuts a hole in the flat Ocean
   tiles (clones around it) + a WhirlPlug part at flat level while not drawn; `VoxelSea.Drawn(id)` -> Controllers/Weather
   streaks ride the funnel surface. Ships (ShipService stepShip, player ships; heave = waves x mul - dip for every ship):
   pull fades at the Orbit ring (20) and pushes out inside it, swirl x (1 + SwirlIn) at the eye, the current turns the
   bow toward the flow at min(MaxTurn 1.3, max(FlowTurn, 1.15 x speed/d)) x min(1, 2 whirlK) (x SteerHold 0.12 while
   steering = off on the tangent), own speed x (1 - Grip 0.55 x whirlK), `sling` is STORED while riding the flow
   (along > 0.5) and added only once the bow leaves it. Pulling a ship into the dead middle sank the test ship twice
   (core grind): keep tests short and away from the eye.
   R5 0.1.24-remake (owner: x1.5): `GameConfig.WorldScale` 1.5. Islands keep RAW numbers (Islands.WithRaw) and are
   built raw then scaled around their center (WorldBuilder buildIslandRaw/placeIsland; people-size things = Kit.Human /
   HumanAt keep their size: NPCs, chests, barrels, crates, lamps, benches, stalls; an NPC's foot = HRP - 2.6, its glow
   disc made the bounding box too low). Sea bounds, Currents, Weather storm/whirl numbers x S. ShipService buildShip
   scales the built model x SCALE about the waterline (scaleShipModel: attachments/joints/sizes scale, ATTRIBUTES do
   not), speed / accel / reverse / turn / cannon range x SCALE. WORLD_VERSION 48.
   R5 0.1.25-remake (owner ref photo: a rowing dinghy): `ShipHull.RowStation` (end of H.Build) puts oarlocks
   (attachments OarlockL/R on the bench part: parent BEFORE setting WorldPosition) + metal posts on the gunwales and a
   resting pair (model "Oars": OarL/OarR shafts, BladeL/BladeR) crossed behind every OarBench; a design without a Helm
   gets a VehicleSeat "HelmSeat" on its first bench (model attr RowHelm), so ShipService/Sailing/Combat work unchanged
   (Compute `rowHelm`, ShipStats valid = helm or rowHelm; addRecruits skips that bench). `Controllers/Rowing` (all
   clients): an occupied bench seat hides the resting oars (LocalTransparencyModifier) and draws a held pair: handle at
   the hand, pivoting in the oarlock, the handle height SOLVED so the blade tip reaches the water (ship scale made a
   plain hand line end 5 studs above it), blade in = hands moving toward the bow (seat space), feathered flat on the
   way back. CharAnim plays `Row` (speed 0.7..1.5 by the ship's Speed attr) / `RowIdle` (AnimClips, NOT uploaded:
   Studio only) while `Rowing.BenchOf(hum)`. ShipPresets Dinghy = the owner's tuned hull, no Helm (Sloop/Galleon keep
   theirs); `ShipHull.SailWidth` 1.25 = default sx for masts (`IsMast`) in presets + Builder newItem. ShipModel's
   OarBench = bench only. `Controllers/Wake`: every ship within 520 studs: V foam slabs from the stern quarters
   (drift out, grow, fade), churn behind, bow spray > 22 studs/s; one pool of 320 parts (BulkMoveTo), on the Waves
   surface when VoxelSea.On. Test a design without saving: client invoke BuildEnter { slot } near a Plot, then TestSail
   { design = ShipPresets.Starter(...) }; a Scriptable camera bound with BindToRenderStep for close shots.
   R5 0.1.26-remake (owner pick: Origin home islands): Islands.List gets 4 small Lv 1-5 islands WEST of Daybreak with
   `origin` = the Origin id (BastionRock MarineCadet, SmugglersHollow BountyHunter, ShackleReef Outlaw, InkwellIsle
   RelicSeeker; appended LAST so every other island keeps its index / rng). `Islands.Route` = the main chain without
   them (route index, nextId; origin islands get nextId = "Daybreak" and face it); everything that walks the chain
   (SeaZones.Segment, Currents lanes + origin->Daybreak lanes, Weather spots, ShipService crewDef / segmentBounds /
   npcSpawner, Readability next island) reads Route, not List. `Islands.TravelCost(isl)` = 100 x routeIndex (origins
   100). Layouts = `World/OriginIslands.For(id)` in WorldBuilder.LAYOUTS with `fresh = true` (no generic burn: built
   after every other island). Front (+Z) = jetty + SpawnPoint; NPCs the Origins spawn at: Marine Registrar (role
   Marine), Bounty Board (BossBoard), Guide (Rattle Jack), Librarian (Shop, inside the hollow "shop" library, Lift).
   Rusty Hook = hollow tavern with a Shop NPC inside. New mobs GullThief / DockRat (Lv2) / HulkJailer / TombRobber
   (Lv3) with MonsterLooks, Cards, DamageTypes, TYPE_OF; guides in Quests.Guide + ModelFactory NPC_LOOK. Origin
   islands have NO boss (tools/test.luau guards it; every `isl.boss` use must check it). OriginService.Apply moves a
   level-1 character to `o.island` (unlocked + lastIsland); older saves stay put. Map (Panels.FastTravel): origin
   islands = 66x58 tiles zigzagged at the west edge (ORIGIN_AT), level in a tooltip, route islands start at x0 0.19.
   Emblems isl_<Id> in tools/gen_island_icons.py (`--only A,B` renders just those; restore island_icons_sheet.png
   after). WORLD_VERSION 49.
   R5 0.1.27-remake: Origin PROLOGUES = `Quests.Prologue[originId]` (4 steps: Talk the Origin NPC role -> Kill 5 of the
   island's mob -> Talk Guide -> goal kind "Arrive" Daybreak; ids PM*/PB*/PO*/PR*, in Quests.ById with s.prologue +
   s.index). Saved as quest.pro = { origin, i } (OriginService.Apply sets it for a level-1 character moved to its island
   while quest.step == 1 and progress 0); prologue steps share quest.progress, quest.step stays 1. QuestService proChain /
   stepOf (QS.StepOf) serve the prologue first; complete() just advances pro.i (no Gems, no chartNext); "Arrive" is a
   state kind checked by the character's flat distance to the island (radius + 30) on a 2 s loop. Step `speaker` +
   `originDialog[origin]` (Rowan's T01 greets each Origin): `Quests.DialogFor(step, origin)` / `Quests.SpeakerOf(step)`;
   the Quest push carries `lines` (Replay talk) + `pro = { i, n }` (tracker chapter "PROLOGUE"). Skip tutorial clears pro.
   Admin `prologue` "<OriginId>" | "talk" | "kill" | "off" (Studio tests on the current character; pro.keep restores
   the main step's progress).
   R5 0.1.28-remake: home-island drops: materials GullFeather / CutPurse / RustyShackle / RelicShard (Items mats, pixel
   icons gull_feather / cut_purse / rusty_shackle / relic_shard, UIKit ITEM_ICON, IconVoxels). Mini bosses (Islands `minis`,
   raw local offsets) GullBoss "Squall the Gull Boss" (summon), WharfKing "Wharf King Nibbs" (charge), HulkWarden
   "Warden Grimbolt" (slam; at (-30,-60): beside the hulk is water), TombDigger "Old Mott the Digger" (summon), Lv 5,
   wearables GullFeatherCap / TinCrown / WardenKeyRing / DustGoggles (Config/Accessories, Rare 8%, hand-drawn acc_ icons in
   gen_pixel_icons.py because gen_acc_icons needs lune). Monsters def `summon` = the helper miniSpecial calls (default
   CircusLion). A head piece sits around y 0.55-0.9 on the voxel head (a cap at 0.5 left the hair poking out).
   R5 0.1.29-remake: `Config/IslandTrades` ByIsland[id] = { name, material, line, trades = {{ give = { [id] = n, beli },
   get = { item, qty } | { beli } }} } -> NPC role "Trader" on each Origin island (OriginIslands `trader()`, NPC_LOOK per
   name, WORLD_VERSION 50), client panelForRole Trader -> `Panels.Trader(args.island)`, server InventoryService
   "IslandTrade" { island, i } (NearNPC "Trader" of THAT island, Inv.CanPay/Pay, bag room check). Admin `give`
   "ItemId:qty" (negative removes). Rojo can lag behind: check the synced source in Edit before trusting a Play test.
   W1 0.1.30-remake (owner refs: a world of four seas around a cross; docs/Plan-WorldMap.md): `Shared/Modules/WorldShape`
   = the world's geometry in WORLD studs (already x WorldScale): Peak (Backflow Peak, the cross) (-15600, 6200),
   WallHalf 300, Edge 500, MountR 2600; sea 1 (Azure East = the north-east quarter) West -15300 (the Crimson Wall face),
   East 2400, North -3800, BeltN 3900 (Doldrums), BandN 4700..BandS 7700 (Grand Current band, locked), BeltS 8500;
   Mouth = the canal foot at Peak + dir(-60 deg) x (MountR + 100); WallDist / InSea1 / ClampSea1 / RoutePoints (route
   islands + Mouth) / SegDist. GameConfig.World + Lane.HalfWidth + RedLine.x are GONE (Lane = { EdgeWidth } only).
   Islands: Daybreak stays at (0,0), the route zigzags WEST (raw x -1470 .. -8600, z +-1330), origins EAST (x 720 / 1000),
   BaySerpent offset (0, 760) south. The route order is Islands.Route LIST order, never x: `SeaZones.Segment(pos)` =
   nearest stretch (i -> i + 1, the last one to the Mouth); takes a Vector3 or x, z. Zones: RedLine (WallDist < 400),
   GrandCurrent (z >= BandN), CalmBelt, Edge, Lane. ShipService: segmentPoint(seg) (SPREAD 1000 off the line, ClampSea1,
   clear of islands + sea bosses) for NPC spawns / waypoints; stepShip `block(n)` removes only the velocity INTO a wall
   (west, north, east, the mountain, the band with a toast); the Peak toast within 420 of the Mouth. Weather MinX/MaxX/
   MinZ/MaxZ (HalfZ gone); Waves.Damp calm inside both belts. WorldBuilder buildRedLine (own Random 51051): walls chunked
   <= 2000 (middle wall steps down into the mountain's shoulders, north + east edge walls, CliffRed pillars on the 3 sea
   faces), the mountain = foot disc + 7 tiers kept under the canal line + grass cap, canal ramp + embankment +
   ReverseWater + foam, arch + sign facing the sea; ocean / sea floor tile the WorldShape draw box. Compass + nav dots +
   the quest arrival arrow aim at the island edge / nearest Dock toward you (Readability.nextIsland by Segment).
   Map window (Panels.FastTravel) = a sea-1 chart: wall column left (WALL_W 0.1), Doldrums + Grand Current bands at the
   bottom, Backflow Peak mound bottom-left, x from Mouth - 400 to Daybreak at 0.8, origins zigzag on the right.
   WORLD_VERSION 51. Quest texts with directions updated. Checked in Play (0.1.31 session): zones, segments, NPC
   ships, map window, ship sliding along the west wall at x West + 90.
   0.1.31-remake (owner refs: towering red cliffs of columnar rock with cloud bands, a canyon the water climbs):
   WorldBuilder buildRedLine v2 runs AFTER Voxelize + DeFlicker (pcall; ~6300 plain blocks, nothing coplanar).
   RedLine height 2000, peakHeight 2600. `face(a, b, out)` = row of rock columns (w 40-110, jut 16-80, wandering
   skyline + rare notches, stacked DRUMS 140-380 tall each with its own depth/shade + a dark jutting LEDGE at 60% of
   the joints: one long block per column read as sticks, fallen blocks at the foot) on the west / north / east faces
   (wall bodies behind = plain BODY + grass top). Palette is warm orange-red ON PURPOSE: the sea Atmosphere (haze 1)
   turns far reds purple and darker reds got worse (tested at 1400 studs). `puff(c, along3, l)` = voxel cloud (a flat
   belly block + 6-10 heaped blocks, bigger in the middle; thin slabs read as planks) used by
   `cloudBand` (2 heights per face) + rings round the mountain + a summit cap. Backflow Peak = a CELL 120 heightfield on
   a grid turned along MouthDir (u toward the Mouth, v across): heightAt(r) = sheer foot (0.42 PEAK within 14% of R)
   + long rise; cells |iv| <= 1 = the canyon, cut to just under the water ramp (waterY from the Mouth to CLIMB = 0.7
   PEAK at r1 300, flat over the summit pass). The old CliffRed pillars are gone. WorldCull never culls RedLine;
   WB.RemoveStaleMaps also removes loose RedLine / Forts / Islets / SeaFloor models (main-era wall sat at the
   workspace root). WORLD_VERSION 52. Shots: night until server phase 0..0.7 (Atmos.Clock); the Dev Time of Day
   buttons are client-only (execute_luau's copy of Atmos does nothing).
   0.1.32-remake (owner): no gate / sign at the Peak mouth. Wall mist: WorldBuilder `puff` = invisible anchor part
   "Mist" (tag WallMist, attr Seed); `Controllers/Backflow` dresses each with 2-6 BillboardGuis of Textures.mist_blob
   (tools/gen_mist.py) drifting along the wall at 5 Hz (ParticleEmitters far from the camera never showed). Falls =
   rows of level water cells (ROW 24 x COLW 20, "Falls") climbing the canyon, column streak shades, white lips +
   wakes on the summit side of rocks; the ReverseWater ramp part stays invisible as the reference Backflow runs 110
   foam streaks up (BulkMoveTo, within 4200 studs). Rocks: 12 in the canyon + 7 in the sea off the mouth, main block
   tagged ShipHazard (attr Radius) -> ShipService hazardList / stepShip: pushed off, DamageShip maxHp x (0.03 +
   0.004 x speed) + Smash once per 1.5 s (player ships). DEEP SEA: MaterialVariant GV_DeepSea (default.project.json
   MaterialService, Organic, 60 studs, color map from tools/gen_deepsea.py, no normal map: it read as fish scales;
   scripts cannot create MaterialVariants at runtime = Plugin capability) on every VoxelSea block + the flat Water;
   VoxelSea RAMP navy; Ocean.lua gives open "Water" two slow deepsea_color layers + faint glitter (CalmWater keeps
   the old layers). gen_materials.py --project keeps GV_DeepSea. WORLD_VERSION 53.
   0.1.33-remake (owner: one deep blue sea, no light-blue band; see less while sailing): the band was Ocean.lua's
   scrolling Texture layers on the far flat sea (they blur into bright cyan at grazing angles): with the voxel sea on
   (not Low) the flat Water / CalmWater get NO texture layers, only GV_DeepSea (VoxelSea recolors CalmWater too,
   CALM_FLAT). VoxelSea RAMP centred on FLAT (troughs darker, crests only a little lighter). Atmosphere color hardly
   moves the horizon (the haze takes the sky's color), so the view cut is WorldCull: CULL Low 650 / Medium 760 /
   High 880 / Ultra 1000 studs from the island edge, SCENERY tags now include Decor + Foam, far stand-ins off
   (IMPOSTORS = false); GameConfig.ViewFog { Density 0.3 floor: 0.45 already made a light band, Offset 0, MaxHaze 1.2 } in Atmos. Testing an
   Atmosphere override from execute_luau: Atmos writes it in RenderStepped every 0.1 s, so override in Heartbeat.
   0.1.34-remake = R6 L1 (docs/Plan-LivingWorld.md; R6 order L1 AI states + morale / L2 faction memory / L3 factions
   clash / L4 sea morale): `Services/MobBrain.lua` (plain module, MonsterService.Init passes R, MS, mobs; not in the
   service order). mob.state idle / suspect / fight / retreat / flee / surrender / leave (model attr AIState), mob.morale.
   B.Uses = field monsters only (no boss, sea, serpent, crew = opts.model, static); canBreak also excludes minis + opts.onDeath
   (dungeon / guild war). Sense: sight cone SightHalf x aggroRadius x SightMult + LOS ray (Include World), all round
   aggroRadius x Near; hearing = players faster than HearSpeed within HearRadius + MS.Damage -> B.Noise (other groups) ->
   suspect (MobAlert FX text "?", BlkTalk blip). OnProvoke calls aggro allies (same zone or same id) within CallRadius +
   Power ratio morale hit. Fight: morale 0 -> surrender (humanoid / fishman shape: Mob_Yield clip, WhiteFlag model welded
   to the root, YieldPrompt -> push Prompt kind Surrender -> UI.Confirm ROB / SPARE -> `YieldChoice` {uid, rob} -> MS.Yield:
   remaining HP credited to the chooser, rewards(mob, {to} | {noDrops}), Brain.Leave -> MS.Vanish (puff, respawnLater))
   or flee (beasts, awayStep avoids water). Retreat to an ally under RetreatHp; AfterSwing = BackOff or Block
   (Guard_Block clip; MS.Guard = B.Guard in CombatService.hitTarget before MS.Damage: front x Block.Mult, posture,
   knockPower >= 2 or full posture = GUARD BREAK + knockUntil; a blocked hit has no knockback). die() = rewards() +
   Brain.OnDeath (AllyDied / LeaderDied morale, allies turn on the killer) + respawnLater(). p.deeds { spared, robbed,
   ruthless } for L2. Mob_Yield / Guard_Block NOT uploaded (Studio only).
   0.1.35-remake = R6 L2 faction memory: `Config/Factions` (Order Marine / Pirate / Town, Tiers Honored 60 / Friendly 25
   / Neutral / Hostile -25 / Hated -60 as tier 2..-2, Gain table, `Of[monsterId]` = faction, ShopMult, SightMult,
   JoinBonus 40 for your own p.faction, Marines -1 per BountyPer 2500 bounty up to 40) + `Services/RepService` (p.rep
   raw -100..100; Score adds side + bounty; Refresh sets player attrs RepTier_<id> + ShopMult and toasts tier changes;
   OnKill from MonsterService die (top damager, not ship crew), OnDeed from MobBrain.Deed(player, kind, def), OnShipSunk
   from PvPService; a 10 s loop re-reads faction/bounty and forgives -1 per ForgiveEvery 300 s; Net "RepState").
   MonsterService `MS.RepTier(mob, pl)`; cowedBy = Friendly+ (not bosses) so they never START a fight; MobBrain
   wantsFight = def.aggro or Hostile-, sees() x SightMult, spotted "IT'S YOU!", greet "AHOY!" (GreetEvery 60 s).
   ShopBuy charges RepService.Price; Panels.Shop multiplies by the ShopMult attribute + a toast. Talents window tab
   "Standing" (bars -100..100, tier, effect, deeds). Admin cmd `rep` "Marine:-40".
   0.1.39-remake (owner: first terrain looked odd, wants mountains / depth, every island): `World/VoxelBase` puts
   VoxelTerrain under every sea-1 island in `VB.Islands` (seed/peak/temp/humid; Barracuda floats = none; GameConfig
   VoxelIslands = false turns it off). WorldBuilder: VB.Begin(island) before the real layout build sets `Kit.Terrain`;
   then `Kit.Mesa` builds into a scratch model (`Kit.Scratch`: same rng draws, nothing kept) and records { x, z, r, top
   snapped to a 4/3 raw step } instead; L.Mesa adds no stairs; buildBase burns its lobe draws and skips IslandShape;
   Daybreak skips IslandShape + jungle discs, grassRamp / blendHill go through Kit.Scratch. VB.Finish (after the
   layout) = pad grid from collidable structure footprints (+3 margin, on land) + mesa discs + dock/harbour/spawn/boss
   discs, chamfer distance -> VT `padAt` (flat at the structure's foot, blended out over 16) + `shape` (IslandOutline
   coast), VI.Build model "Terrain" (raw cell 4 = 6 studs in game, step 4/3 = 2), lifts EnvProps/EnvPart rocks to the
   new ground. ~3-15k parts per island (74k total). Offline check: bake, then export + PIL isometric render
   (docs/screenshots/voxel-islands-*.png). Owner checked in Studio: houses sit right, mobs + FPS fine. WORLD_VERSION 54.
   0.1.40-remake (owner: NPCs buried): VB.Finish adds a NPC_CLEAR 14 raw disc round every NPC-tagged model (low
   quay NPCs keep the quay level): RecruitService drops recruits with a short ray from 3 above the keeper's spot,
   which began inside the hill and hit the floor below it. Anything placed at runtime by a short ray needs a pad.
   WORLD_VERSION 55.
   0.1.41-remake (owner: talkable NPCs had a plate + glow disc but no body): Controllers/NpcLife caches each NPC's rest
   layout (block CFrames in root space) the first time it sees it; a client that joined while the server was still
   building (raw spot, before placeIsland's move + x1.5; the terrain build yields) kept BulkMoving the blocks back to
   the raw spot. NpcLife now rebuilds the state when the root moves and retries while any block is > 12 studs from
   the root. Any client cache of world-part poses must survive the server moving them.
   0.1.42-remake (owner: shop-ring NPCs could not be talked to; island 2 showed only its buildings): same cause, the
   yielding terrain build let clients join mid-build and cache raw spots (NpcZones ring centres, WorldCull zone
   centres from GetBoundingBox). WB.Build now builds World UNPARENTED and parents it to workspace at the very end
   (the build makes no workspace queries; Greenery / MobZones raycast later). Client World waits are 600 s, WorldCull
   waits until every Islands.List id has arrived, NpcZones follows a moved NPC root.
   0.1.43-remake (owner L2 test, Lv 70 with Conqueror Toki): MonsterService cowedBy returns false for RepTier <= -1 (a
   grudge beats Conqueror fear; Friendly check stays first). MobBrain.LastBreath(mob, player) from MS.Damage when a hit
   would kill: humanoid + canBreak, once per life (mob.lastBreath, reset in B.Setup), chance MobAI.Morale YieldOnKill
   + YieldOutclassed (Power ratio > OutclassRatio) + YieldLowMorale (< half) -> breakNow, hp = 5%. MS.Damage ignores
   hits for Surrender.Grace 1.2 s after a yield (combo / AoE ticks were "ruthless" kills). Spare raising Pirate + Town
   is by design (Factions.Gain.Spare Town 3, Own 2).
   0.1.44-remake (owner): OPEN PvP = player attr PvPOk (PvPService 0.5 s loop: GameConfig.PvPOpen MinLevel, not within
   SafeRadius 45 of any NPC = `WB.NearAnyNPC`), CanFight trusts it (party still blocks); a lethal open-world hit DOWNS
   (PvP.DownsInstead -> KnockdownService), duels / arena keep their rules; Combat manualTarget offers PvPOk players.
   HUD "IN COMBAT" (State.lastCombat < 6 s). Climb = Ctrl facing a wall (Hotkeys "Slide" action: wall ahead = climb,
   Ctrl while climbing/hanging = let go, else slide); touch keeps jump-in-air. Stamina only for climb / hang / wall run
   (Stamina.Dash 0, SprintPerSec 0, SlideCost 0; callers skip Use/Drain at 0: Drain(0) blocked regen).
   `Controllers/Locomotion`: AnimClips Loco_* written into each local character's Animate script (idle/walk/run/jump/
   fall via `Anim.Id`), Loco_SprintLean / LeanL / LeanR weights (Movement priority), Loco_SprintStart + dust,
   Loco_Land / LandHard by touchdown speed (28 / 62). `Controllers/SwingTrails`: every Animator.AnimationPlayed with a
   `strike` clip (players, R15 monsters, other players' replicated tracks; name from Config/Animations reverse map) ->
   strike limb from the clip keys (arm/leg group turning most in the 0.15 s before strike) -> core + glow Trails +
   pixel sparks from wind-up to strike + 0.07; a GVWeapon_ model in the right hand traces its blade. Musket ball = 2
   trails. MobNav `tryClimb` (chasing, line blocked + goal higher / stuck / no path; top StepUp..ClimbMax 26, root
   anchored and moved, Parkour_Climb on R15Mob; bosses / radius > 3 / def.noClimb never), MobAI.ChaseMult 1.3 while
   chasing. Uploads work through the session proxy with a dummy key (apis.roblox.com): all 102 clips have ids now.
   GameConfig.AutoBattle is ONE table again (`Enabled = false`; a second `AutoBattle = false` key had replaced it).
   0.1.45-remake (owner: use Kimodo, the PC has an RTX): docs/Kimodo.md. `kimodo-setup.bat` (uv + Python 3.11 + torch
   cu128 + Kimodo in %LOCALAPPDATA%\GV-kimodo, SKIP_MOTION_CORRECTION_IN_SETUP=1, HF login for the gated Llama 3 text
   encoder) and `kimodo-gen.bat <Name> "<prompt>" [s] [opts]` (TEXT_ENCODER_DEVICE=cpu under 16 GB VRAM, --no-postprocess)
   -> kimodo-out/<Name>.npz (SOMA 77, 30 Hz) -> `tools/kimodo_to_clip.py` (bone W = G Q^-1 retarget, Linear keys thinned
   to --tol, --speed / --amp / --strike auto / --upper / --root; self-check tools/test_kimodo_to_clip.py) -> marked block
   in src/shared/Config/AnimClipsLocal.lua (gitignored). AnimClips merges it in Studio only with `preview = true`; Anim
   builds previews at runtime (never the old uploaded id); Dev > Animation Check > Kimodo Previews buttons. AnimBuild
   reads `clip.ease` (default Cubic). Keepers come back as npz + args.json: convert with --out AnimClips.lua, then
   build_anims + upload. Kimodo never ran here (no GPU): first real output may need --face or axis fixes.
   0.1.46-remake (owner: walk too fast, sprint lean only at the start): the default R15 Animate blends walk/run by
   speed/16, so every normal move (BaseSpeed 17+) played its RUN slot. Both Animate slots = Loco_Walk (1.8 s cycle,
   0.9 s a step); the sprint = Locomotion plays Loco_Run (lean -32) itself at Movement priority (track.Priority set at
   runtime), weight = sprint blend, AdjustSpeed(speed / 16) = the old tempo; Loco_SprintLean unused; turn leans x
   (1 - 0.6 sprint) so they do not water down the lean. docs/Kimodo.md has bamboo staff (Baton_*) prompts.
   0.1.47-remake: Footsteps = per-foot contact (LeftFoot/RightFoot height in root space: armed ARM above its lowest
   point, falling faster than DESC, the step when the fall slows below SLOW = heel strike; no feet / swimming = old
   timer). R6 L3: MobBrain.FoeStep (mob.foe = another monster: Marine vs Pirate spotted within Clash.SpotRadius with
   line of sight, whoever hit it, or `assist` from OnProvoke = Friendly+ faction monsters within AssistRadius go for
   the enemy-faction monster fighting you), MS.Swing (shared swing clip + FX + strike delay), MS.MobHit (mob -> mob
   damage, no player credit). Factions.Enemy. ShipService hostile(owner, npc) = RepTier_<npc faction> < 1. Town Hated
   = WorldBuilder talkTo refuses Shop / Blacksmith / Tavern + ShopBuy refuses. CREW FOLLOW (RecruitService
   followTick, GameConfig.Crew): first Crew.Follow recruits are anchored VoxelChar previews in workspace.CrewFollowers
   (tag CrewFollower, attrs Owner / At / Face / FootDrop); the server only moves the logical spot (At) and hits the
   nearest monster whose target is the captain (MS.Damage credited to the captain, FX CrewSwing); RecruitLife walks
   them to At on every client. Aboard your own ship (Ship.IsAboard) they are removed (ship posts show them). Helm:
   leaving the seat keeps the throttle (sails stay set), steer 0; client Sailing watchHelmExit puts you on the deck
   beside the HelmSeat (first spot with the ship under it) with the seat's velocity. Owner's sea-loot ideas (disable
   -> rob / release / claim, floating barrels + harpoon pickup, barrel storage, hide in barrels) noted at the end of
   docs/Plan-Ships-v2.md, not built.
   0.1.48-remake (owner): SHIP IN A BOTTLE: Classes `ShipBottle` (kind "ShipBottle", exported as ClassesCfg.ShipBottle,
   in SkillById) = slot 1 of the BASIC set (SkillSets, always ready). Combat.CastSkill hands it to
   `Controllers/ShipBottle.Use()`: ship out -> SummonShip {} (dock / store, as before); else pick mode (block ring on
   the sea under the pointer, green/red; click / tap -> SummonShip { pos }; right click / use again / 20 s = cancel;
   Combat's click + TouchTapInWorld skip while `ShipBottle.Busy()`). Server SummonShip with `pos`: flat distance <=
   Ship.BottleRange 140, `openWater` = rays straight down at the spot and +-BottleClear 14 hit an Ocean tile ("Water" /
   "CalmWater": the ocean parts are GLASS, never test Material.Water), launches facing away from you + QuestService
   Event "Launch" (T11). MENU "Ships" tile + Panels.SummonShip gone; Builder LAUNCH -> BOTTLE (SetActiveShip).
   Daybreak turned yaw = pi (Islands.lua block after the yaw loop: spawns/minis turned, localOffsets kept, Bay Serpent
   offset pointed at Route[2]); quest direction texts flipped. WORLD_VERSION 56. R6 L4 SEA MORALE = GameConfig.SeaMorale
   + ShipService moraleTick (ship.morale, ship attr Morale, crewN / cooks from p.recruits at Launch, shanty, panic =
   ship.panicUntil / panicSteer overriding steer in stepShip + push "Panic"), `Ship.Cheer(player, n)` from UseItem food,
   client `Controllers/SeaMorale` (meter top-centre while on a ship with Morale, ColorCorrection "GVMorale" + phantom
   ship / whisper / wisps under ShakenAt, CameraOffset shake on Panic). UI harness: its 6 errors (BoostRow
   ChildRemoved, GetBoundingBox) are Lune mock gaps from v0.25.143, not new.
   0.1.49-remake (owner): pixel icons `ship_bottle` (corked, sloop inside) / `bottle_empty` (cork out) in
   gen_pixel_icons.py, chosen live by SkillLook.IconId for kind ShipBottle (own Ship_<UserId> in workspace.Ships = empty).
   CREW FOLLOWERS v2 (RecruitService): HP per sailor in `vitals[player][seed]` (kept across board / land; Crew.HpBase +
   level x HpPerLevel, x stars), bar "CrewHp" under the name tag, each crew blow sets `foe.crewTaunt = f` at Crew.Taunt
   chance -> `mobStrikes` lets that monster spend its OWN swing (mob.lastAttack) on the sailor via MonsterService.Swing
   (FX "CrewHurt" = client red flash), 0 HP = model attr Down for Crew.DownTime (RecruitLife lays them on their back),
   back at half HP, Regen out of a fight. `stepTarget`: chest-height ray vs scenery clear = straight, else a
   PathfindingService path (task.spawn, re-plan Crew.Repath s / goal moved 6); position = ground under the NEXT step.
   Helm exit (Sailing watchHelmExit) only takes a deck spot: normal up, at the seat's foot height (-2.5..+1.2, rail tops
   are higher), empty 1.6x4.6 box above, candidates (8 dirs x 3.5 / 5) sorted toward the ship's middle. rbx.yml knows
   OverlapParams now. upload_images.py through the proxy also re-uploaded the icons whose PNGs had changed since their
   last upload (158 Icons.lua ids refreshed).
   0.1.50-remake (crew, cont.): RecruitService follower prompt "CrewRevivePrompt" (hold Crew.ReviveHold, enabled only
   while the sailor is Down; RS.ReviveCrew: captain or a party member within 14 studs of f.pos, stands at Crew.ReviveHp
   + helper d.reviveHp, Doctor XP Crew.ReviveXP; a knocked-out model is PivotTo'd to f.pos on the server so the prompt
   is where it lies). RS.HealCrew(healer, pos, radius, frac, one) heals standing followers of the healer's party
   (Bandage: hurt players first, else the most hurt sailor; PartyHeal skills: pct or 0.25; Doctor XP Crew.HealXP each).
   RS.HitInArc from CombatService "Swing" (manual swing at the air): other captains' sailors in front, PvP.CanFight,
   d.atk vs crew DEF. RS.Standing(player, list) = recruits not Down -> ShipService addRecruits (knocked-out sailors
   get no post until the next launch). Crew do not fight back against players yet; the prompt shows to everyone (the
   server refuses outsiders).
   0.1.51-remake = R3 STATION ASSIGNMENT: MasteryCfg.Stations (Order Navigator / Gunner / Shipwright / Cook, base + per x
   Mastery lv: StationPower / StationText, XpPerSec 0.5 above MinSpeed 6). ShipService ship.stations[userId] = field
   (Launch sets {}), Net "Stations" { op list | set, id, field ("" = clear) }: captain only, target = captain or same
   party and aboard, one holder per post, returns { roster }; stationTick (slowTick, 1 s): holder alive + aboard ->
   ship.stationSpeed (stepShip maxSpeed x) / stationReload (volley readyAt x, floor 0.5) / Ship.Patch maxHp x v% /
   morale + v; Mastery XP while sailing (not test ships); a holder who left the party loses the post. Ship attr
   "Stations" "uid:Field;..." -> SeaMorale label "POST: <name>". Client: Sailing card button STATIONS ->
   Panels.Stations (rows per roster member, 4 post buttons with the member's Mastery lv, gold = held, click again =
   clear). Recruits keep their own professions (not posts).
   0.1.52-remake = R4 BOSS FARM (owner: farm accessory SETS by level, the GPO-style loop; names our own). `Config/GearSets`
   (S.List: 7 sets, one per big boss, pieces = { headgear, armor, accessory }, level, chance, bonus[2] / bonus[3] with
   Formulas.Compute keys; S.OfItem / ByBoss / ById, S.Bonus(ids), S.Text(bonus)). Formulas.WornIds + Compute add the set
   bonus (StatSources "Set bonus"). Monsters.lua appends each set's pieces to its boss's drops (old duplicate entries
   dropped). MonsterService rewards: boss kills (not a Yield) roll drops PER PLAYER for every participant with damage
   >= MinShare 0.05 x maxHp (top damager x MvpDropMult 1.25) + `sealFor` = p.bossSeals[bossId] += 1 (profile push
   bossSeals); the old 30% participation beli is gone. InventoryService `SealTrade` { set, item } = SealCost 10 seals ->
   that piece. Panels.Index first tab "Sets" (per set: pieces with WEARING / OWNED, 10 SEALS button, SET BONUS cell),
   item tooltips name the set + bonuses. Islands boss respawns 8-15 min (Bay Serpent stays 3). New items SerpentHood /
   SerpentVest / SerpentFangCharm / ConfettiJacket / StalkerGarb / SawfinHelm / MistTricorn / MistGreatcoat (Accessories
   vest() / coat() helpers) + acc_ icons (gen_acc_icons.py; keep only the new PNGs, `git checkout -- assets/` for the rest).
   0.1.53-remake = R4 SEA EVENTS: `Config/SeaEvents` (FirstAfter 150, Every 540 after an end, Duration 600, Kinds
   Convoy / Salvage, per-tier rewards) + `Services/SeaEventService` (after RecruitService): one event at a time at
   `ShipService.EventSpot()` (segmentPoint of the route stretch with the most players within 2600, tier from its
   SegmentTierWeights); workspace attr "SeaEvent" = "id|kind|name|x|z|endsAt|note" -> client `Controllers/SeaEvents`
   (neon beacon column + AlwaysOnTop tag: name, distance, time left, note; UI.Banner on a new id). `Ship.SpawnEventShip(defId,
   pos, ev, leash)` = spawnNPC with no segment (spawner ignores it), ship.anchor/leash waypoints, `ev.onSink(ship, top)`
   from sink(); `Ship.Despawn` / `Ship.Alive`. CONVOY: NPCShips Merchant1-3 (faction Town, passive = never targets or
   fires, noCrew, mast SmallMast, SailColor attr) + Pirate raiders whose target = the merchant; ShipService hostile():
   Town ships fight only Pirates; last raider sunk with the merchant afloat -> every player in any raider's damageBy
   gets SeaEvents.Convoy.reward[tier] (MonsterService.RollDrops + GiveExp) + `RepService.Add` rep; robbing = the normal
   NPC sink reward + Factions.Gain.Ship.Town + PvP.OnShipSunk bounty tier x 15000. SALVAGE: WoodPlanks crates/barrels
   in workspace.SeaEventSalvage bobbing on Waves.Height (5 Hz), scooped by your ship (IsAboard, hull radius + pickShip)
   or a swimmer within pickSwim (not above SeaLevel + 6), one crate[tier] reward each, + 1-2 guard ships. Admin
   `seaevent` convoy | salvage | end (Dev tab Sea Events).
   0.1.54-remake = R4 BOUNTY HUNTING: `Config/Bounties` (MinBounty 20000, Expire 1800, Shield 1200, PairCooldown 3600,
   RewardShare 0.08 / RewardMin, ExpPerLevel 300, Collect 0.2, MarineMerit 5) + `Services/BountyService` (after
   SeaEventService): Net BountyList -> { list (online players with bounty >= Min, not your party / crew: name, level,
   bounty, faction, near = island name, hunting, shield, cooldown), mine, min }, BountyTake { userId } (one notice per
   hunter, in memory, expires), BountyDrop. Hunter attrs HuntTarget (UserId) + HuntPos (target root every PosEvery s) ->
   client `Controllers/BountyHunt` (AlwaysOnTop tag WANTED name + distance on a local anchor, red outline Highlight on
   the target character when loaded). Takedown = CombatService.DamagePlayer's knockdown branch with info.killer ->
   `BountyService.OnDowned(victim, killer)`: reward beli + EXP (+ Marine merit), victim bounty x (1 - Collect),
   p.bountyClaims[targetUserId] = os.time (pruned), shield[target] in memory, other hunters of that target lose the
   notice, Announce, QuestService Event "Bounty". Panels.BossBoard list starts with a WANTED section (TAKE / DROP /
   cooldown timer). Admin `bounty` N sets your own bounty (Dev tab Sea Events: My Bounty 50k / 0). Needs 2 players.
   0.1.55-remake = R4 GEAR & ENCHANTS: `Config/Enchants` (Material TideRune, Lines by rarity 1/1/2/2/3/3/3, RarityK value
   scale, Cost {runes, beli} by rarity, LockMult 2, Pools Weapon / Armor (Armor + Headgear) / Accessory of { k, lo, hi, w,
   flat } with the Formulas.Compute bonus keys; Can (not stack) / Roll(def, rng, keep) / Quality / Text, assert self-check).
   Saved as entry.ench = { { k, v } }: Formulas.EquipBonus adds every line to b, StatSources lists "Enchants". Server
   InventoryService "Enchant" { uid, keep } (NearNPC Blacksmith, Inv.Pay CostOf, re-rolls with the kept line). Panels.Refine
   third tab "Enchant" (renderEnchant: line rows, tap = KEEP, costRow, ENCHANT -> req) + describe() purple lines. TideRune
   (Items mats, General Store, pixel icon tide_rune) drops: every GearSets boss 60% x1-3 (Monsters GearSets block),
   SeaEvents Convoy reward + Salvage crates. MarketService stall listing sends `ench` (escrow moves the whole entry).
   0.1.56-remake = R1 DUAL KATANA (Plan-Movement-Combat-v3 C5): weaponType "DualSword" (Items WeaponLines label "Dual
   Katana", DUAL_LINE_BLADES = BladeModel spec per grade, greens DualSword_Spray / DualSword_Ember with their own `blade`,
   DualSword_Plain in the General Store, Origins WeaponOrder "DualKatana"). Arts = Classes `DualBlade` "Twin Blades"
   (tier 1, weapons { "DualSword" } -> PlayerService WEAPON_CLASS; skills TwinRush / CrossWind / WhirlingPair / ShadowStep,
   gen_skill_icons tile DualBlade). AnimClips Dual_Stance / SlashR / SlashL (mirror() of the right cut) / Cross (X
   finisher) / Flurry (uploaded); Weapons.DualSword combo R, L, R, X. WeaponService DRAWN = Sword + SwordL in each hand +
   Scabbard / ScabbardR, HOLSTERED = SwordSheathed + SwordSheathedR (BLADE_MODE aliases). WeaponInfo Range 9, M1 quick 0.44,
   CLEAVE 0.7, DamageTypes Slash, VFX weaponFX.DualSword (alternating crescents, X finisher), SwingTrails heldWeapon picks
   the blade nearest the striking hand (either hand, scabbards skipped), UIKit CharacterView holds both, icons
   w_DualSword_<Grade> + dual_swords (gen_pixel_icons w_dual). Titles Job_DualBlade. TideRune shows as "Enchanting
   Stone", icon redrawn from the owner's reference (slab + inner glow line + diamond + crystal spikes).
   0.1.57-remake (owner: a side island with a sword master who teaches 2 / 3 swords; everyone starts with one):
   `Config/SwordStyles` (Order Single / Dual / Triple, wtype Sword / DualSword / TriSword, arts class, need { arts, lv,
   beli }; Learned / Current / ArtsLevel / CanLearn). Saved p.swordStyle + p.swordStyles (template; profile push).
   `WeaponInfo.TypeOf` turns an equipped Sword item into the style's type, so combo / range / M1 / CLEAVE / VFX /
   mounts / CharacterView all follow; PlayerService.ArtsOf uses TypeOf (style picks the arts class). Net "SwordStyle"
   { op learn (NearNPC "SwordMaster", CanLearn, pays beli) | use (learned) , style } -> FollowWeapon + Recompute;
   Hotkeys "SwordStyle" = 8 (Combat cycles learned styles); Panels.SwordMaster (role SwordMaster, init panelForRole).
   The DualSword ITEM line, its greens, shop entry and the Origins "DualKatana" pick are gone: DataService maps saved
   DualSword_<grade> -> Sword_<grade> (greens -> Sword_Keen) and grants Dual. Phantom Edge = class TriBlade (4 skills,
   icons in gen_skill_icons tile TriBlade), weaponType TriSword (combo Dual_SlashR/L, Dual_Cross, Skill_Spin finisher;
   WeaponService SwordF = a see-through glowing blade floating behind the right shoulder (`phantom`), holstered
   SwordSheathedB across the back; NEVER a blade in the mouth: One Piece). tools/test.luau skips style types in the
   class-weapon _Plain check. Islands `side = true` (like `origin`: off Islands.Route, faces Daybreak, own current,
   Readability points to Daybreak): Whetstone Isle (raw 300, -1000, Lv 15-25) built by OriginIslands.For("Whetstone")
   (dojo on L.Tiers = Kit.House hollow "dojo" (new Kit.Interior kind: mats, sword racks, scroll, 3-sword stand), Master
   Ironreed inside (NPC_LOOK Dojo Gi + "master" headband), sand training yard + dummies + cutting posts, bamboo), mob
   RoninDuelist "Wandering Duelist" Lv 18 (Cards, MonsterLooks, DamageTypes, AGI) at the Duelists' Glade, VoxelBase
   entry, emblem isl_Whetstone, pixel icon tri_swords. WORLD_VERSION 57.
   0.1.58-remake (owner: no start pick used the Navigator's baton): Origins.Weapons `Baton` = StormBaton_Plain (WeaponOrder
   after Katana). Weapons stay independent of the Origin: a new weapon type gets a pick here, not a new Origin.
   0.1.59-remake: Map window pin for the running sea event (`SeaEvents.Current()` / `SeaEvents.COLORS`, redrawn on the
   attribute change). `Controllers/PhantomBlade`: GVWeapon_SwordF hidden locally (LocalTransparencyModifier every frame)
   + an anchored copy in workspace.GVPhantomBlades BulkMoved with a world-up bob and a tilt about the blade's local X.
   0.1.60-remake (owner: a new character spawned under the sea): OriginService.SpawnCFrame tries 8 directions x 8 / 5
   studs round the NPC and takes the first ray hit that is not water and within 5 of the NPC's feet with a clear 3x5.5x3 box
   above it (a placeholder Pine stood in front of the Bastion Rock registrar: the old spot put the body inside the tree
   and physics flung it into the sea) (none = nil = the island SpawnPoint). PS.TeleportTo(player, cf, far): far = RequestStreamAroundAsync + root anchored 0.8 s (spawn,
   fast travel, swim rescue, dungeon exit); never for seat / deck teleports (an anchored root welded to a seat anchors
   the ship).
  * 0.1.61-remake (owner list, small items): MobZones `ground()` re-casts through props (tags EnvProp / EnvPart /
    Decor / Greenery, any ancestor) so camps / tents / fires stand on the soil, not on tree canopies. Fast travel
    REMOVED: no Courier Gull Post NPC (standardNPCs keeps `ctx.reserve` at its spot, Daybreak too, so layout + Kit.rng
    stay; the harbor copy is gone), no `FastTravel` request, the map tile click only toasts the island; WORLD_VERSION 58.
    Title / creator stage: `Atmos.SetClock(9)` while Menu is open (nil on close). Heritage `skins` palettes (Tidekin,
    Beastkin, Oni): `Looks.SkinFor(heritage, hex)` snaps off-palette skin to the first swatch (VoxelChar buildBlocks +
    Menu refresh); the creator shows only those swatches and the wheel is off for skin. Quest tracker = two lines
    (gold title, goal + count + distance), 62 tall, 400 wide (320 compact). Rejoin: PlayerService records `p.lastPos`
    every 0.5 s while standing (FloorMaterial not Air / Water) near an island off-ship; the first character of a session
    spawns there via `PS.LastPosCFrame` (ray from +4 down 14 must hit non-water) before the Origin / island spawn.
    Flinch: C.Hurt and C.Mon_Hit reworked (snap back + knee dip, hunch, settle, ~0.4 s) with `preview = true`; Anim
    now honours `preview` in Studio only (live keeps the uploaded id until build_anims + upload re-run).
  * 0.1.62-remake: look.body (Looks.Bodies Male / Female, STYLE_LIMITS, Default 1; the creator's BODY category holds it
    + the skin color, replacing SKIN). VoxelChar female: buildBlocks wraps `place` so FEMALE_LIMBS slim every limb
    piece (arms 0.76-0.78 wide pulled in 0.04-0.06, legs 0.86-0.92), chest W+0.02 over the top 60 % + a Waist block
    W-0.42 below + a Bust on the front; hips = LowerTorso block lt.X+0.3 reaching 0.36 down over the thighs, and every
    belt / sash / skirt / tunic / coat tail on LowerTorso grows by `hip`. cover/band now use the part size as is (was
    max(size, 1): the rest sizes are 1 anyway). tools/export_char.luau mode `body` (pairs). Creator (Menu buildEdit)
    redone: category sidebar, named option tiles in a scrolling grid (buildGrid, gold = picked), race plate with ROLL
    RACE / rolls left / odds chips (current race highlighted), BACK + BEGIN bottom right; RANDOM keeps the body.
    Skill `.claude/skills/watch` (bradautomates/claude-video, MIT) added: yt-dlp + ffmpeg; cloud sessions are blocked
    by the proxy + YouTube's bot check, so it is for the owner's local Claude Code.
  * 0.1.63-remake (owner: "show the option as a model, not text: if it is a mouth, show the mouth"; chest aura from
    the chest in its colour, no ground ring; the open sound must land on the lid). Creator option tiles (Menu buildGrid)
    are ViewportFrames with the option's own VoxelChar.Preview (lite except hair) and the name under it; `TILE_VIEW`
    per category = camera target/distance/yaw/pitch + which limbs to keep (eyes/mouth = Head only, shoes = lower legs +
    feet); `fillPreviews` builds them in task.spawn (fillGen guard, a wait every 2 tiles) and `previewsFollow` rebuilds
    them 0.4 s after colours / race / other styles change. Kept in step by hand with `tools/export_char.luau` mode
    `tile <cat> <n>` + `render_parts.py` view `persp` (camera from the JSON, vertical FOV). Creator orbit dist 10.5 ->
    13.5 and camera + aim slide sideways (dist x 0.16, perpendicular to the view) so the character stands right of the
    option grid. Chests: WorldBuilder drops the neon ground ring (WORLD_VERSION 59); `Controllers/ChestAura` gives each
    unopened chest a seam line (Neon, just proud of the trims at the body top), pixel flame wisps + glow haze + motes
    from a box host over the lid and a pulsing PointLight, rarity colour from Chests.Tiers -> Rarity; emitters only
    within 260 studs; dropped when ShownOpen. VFX ChestShake -> `ChestAura.Charge` (rates x4, light ramps), ChestOpen:
    padlock 0.55 -> 0.3 s, then ChestOpen sound + `ChestAura.Burst` (light pillar, emit burst) + coins + flash together
    (the old ground Ring burst is gone); Quest.OnChest delays the rarity sting + FOUND notice 0.4 s (it rang ~0.5 s
    before the lid). Someone else's open: the aura comes back after their lid closes.
  * 0.1.64-remake (owner batch: tile framing, drag, menu sound, sea flicker, quest "!", shipyard out, spread islands,
    chest/NPC size, click-anywhere dialog, top banners, female chest curve): `VoxelChar.FitCamera(model, yaw, pitch, fov,
    only, margin)` fits the creator tile camera to the parts' AABB (Menu TILE_VIEW + tools/export_char.luau use it);
    creator drag = `orbit.yaw += d.X * 0.01` for both buttons. Female torso: PROFILE slices (shoulders, chest, under-bust,
    waist 0.73 W / 0.86 D, hips) + 6 bust SLABS per side (stepped depth 0.08..0.27); `femFit` wraps every later
    UpperTorso block: cut at profile (and, over the bust, slab) lines, wraps shrink + swell over the bust, side panels
    slide in, front pieces ride the slab depth (no flat plate). Lune has no CFrame:FuzzyEq (tilt test uses vectors).
    Audio menu: sea + wind loops as the bed, music 0.6 gain with reverb + EQ on the Music group while in the menu.
    VoxelSea: Ocean tiles that stream in later get `lowerTile` (VoxDrop) via DescendantAdded: they were the light
    blotches flickering against the dark columns. WorldBuilder: shipyard arches gone, the Plot slip is invisible past
    the launch dock tip (StandCf on the dock), Shipwright + Tavern Keeper at the dock's land end; chests 0.8 (Captain
    1.0); npc pads + rings built inside Kit.Human (people size); rings only for ZONE_ROLES; Guide -> QuestGiver attr ->
    `NpcZones` bobbing yellow "!" billboard. WORLD_VERSION 60. Islands raw positions spread (Bastion 850,-1150;
    Smugglers 1250,-420; Shackle 1250,420; Inkwell 850,1150; Whetstone 150,-1400). Quest dialog: full-screen
    DialogCatcher (PC) advances on any click. UI.Banner = 600x72 top strip under the compass (slide down, <= 2.2 s).
  * 0.1.65-remake (owner: more character detail, race variants must look better; races_0165.png = all 16 variants
    front/back): VoxelChar heritage pass: `femFit = nil` first (clothes only; it slid wings/fins on the female waist).
    `hairAt(x,y,z)` mirrors the hair pass (incl. the lumpy layer), `hairTop(x0,x1,z0,z1)` = highest hair cell (7 bald):
    Beastkin ears start at hairTop+1 over the ear columns (cat 3 tall, fox 4 white tip, rabbit 6, bear 2), Oni
    twin/single horns rise at z -2 to the front hair top then step back (z -1) to max(ht+2, 10) + tip, ram horns =
    fixed spiral at each temple (RAM cells, z -2 / -1) skipped where hair is (the old path floated off lopsided hair),
    reef crest from hairTop(3,4,1,7) skipping hair cells. emitRuns y range -5..20 (tall ears on tall hair). Tails:
    cat hooked, fox bushy white tip, rabbit puff, bear round. Wings: rows sweep back 3 deg more each, alternate shade,
    dark vane line under each row, 0.26 thick. Shark fin 5 steps (1.8 tall), lionfish spines 1.35 fanned, manta 4 rows
    + tip. Human ears at x -1/8 y 3-4 (Oni pointed y 5) except Beastkin/Tidekin; a thumb on each hand.
    tools/export_char races = every non-Islander variant.
  * 0.1.66-remake (owner: game sound not OK yet, menu sound sat in the middle): Audio loops of the Ambience group
    are 4 copies on Attachments of `AmbienceRig` (a part kept at the camera position on RenderStepped, world
    diagonals 30 studs out, Linear rolloff min 80 so only direction changes), TimePosition staggered by TimeLength/4
    once loaded, volume x0.55. loop() keys on name + gain; Audio.Loop(channel, name, fade, gain). Sailing.updateAudio
    layers `ambience2`: island = AmbienceSea x0.45 under birds/crickets, sea = AmbienceWind (x0.3 in the CalmBelt).
    Music group EQ always on: world 0/-1/-3, menu 1/-3/-7 + reverb.
  * 0.1.67-remake (owner: crew float after you, want a walk like the player's): RecruitLife classified blocks by
    height for a root at the hips, but VoxelChar.Preview's root is at the FEET, so nearly everything was "body".
    Blocks are sorted by their `Limb` attribute (thigh / shin / arm / fore) and turn at the R15 rest joints (HIP 2.7,
    KNEE 1.49, SHOULDER 4.6, ELBOW 3.55): +X rotation swings a hanging limb forward (model faces -Z), the trailing
    knee bends (max(0,-a) x1.3), forearms bend 0.25 + forward swing x0.5, torso leans 0.06 while walking. CrewSwing
    punch is +1.5 (it was thrown backward). Pose checked offline (docs/screenshots/crew_walk.png).
  * 0.1.68-remake (owner: M is a wheel, the map belongs in Basic; held like a real folded paper map, cloud over the
    unexplored sea, flutters in the wind with paper sounds): `Controllers/HeldMap` = the "Sea Chart" skill
    (Config/Classes HeldMap, kind HeldMap, BASIC slot 2 after Ship in a Bottle; Combat.CastSkill hands it to
    HeldMap.Toggle; Auto Battle skips it and ShipBottle). Own ScreenGui (DisplayOrder -1, no UIScale, everything in
    scale, PxKeep on every instance so PixelUI keeps the round seal and the Antique ink font). Arm (0.82, 2:1) rises,
    the paper opens from a quarter (fold 2 ways) with MapOpen / MapUnfold, folds away with MapClose (ProSoundEffects
    ids in Sounds.lua). 4 panel shades + 2 creases + a sheen band; wind = horizontal speed / 45 + a sea breeze off
    land drives sway, panel flap (top-right most), sheen speed and MapFlutter/MapFlutter2 one-shots. Chart box =
    WorldShape West..East x North..BandN; islands at real x/z (emblems, ChartsView names), Crimson Wall + Doldrums,
    grid every 2000, scale bar 4000 studs, you + heading, your ship, sea event "!". Fog = 16 x 8 cells, a mapfog
    atlas blob (tools/gen_mapfog.py, UIImages) per hidden cell at 1.9 cells; cleared within isl.radius + 1000 of
    visited islands and cells within 900 of anywhere you have been (checked every 2 s even with the map away),
    stored as hex bits in Settings.Values.mapSeen (server whitelist allows 600 chars like keys); charted islands
    under cloud get a red "?". `UI/MenuWheel` = Panels.MenuHub: honeycomb of hexes (3 rects at 0/60/120 deg),
    inner ring Bag Skills Stats Talents Quests Crew, the rest outside; Hotkeys: Map action gone, MenuHub = M; HUD
    tile Map removed. The old chart window (Panels.Map / FastTravel) is still there for the UI harness only.
    Harness snapshots menu_wheel + held_map; ui_render.js draws ImageRect atlas cells + tiled images (assets/ui).
  * 0.1.69-remake (owner GPO reference: Skills + Stats merged, Talents inside Skills): the three windows keep their own
    ids (Skills / Stats / Talents, so onProfile / Talents redraw still work) but are pages of one window:
    `Panels.PageTabs(win, current)` puts SKILLS / STATS / TALENTS buttons on the top border left of the title plaque
    (full screen: in the slim bar left of X), red with the count when SkillPoints / StatPoints / TalentPicks wait;
    `Panels.SwapPage(from, to)` copies UI.FullPref, opens the new page with `UI.SwapOpen` (UI.Window skips the pop
    + UIOpen, Destroy skips UIClose) and closes the old one. All three use `Panels.PageSize` 1100 x 620, Talents is
    full-screen capable now. Panels.Toggle on a page while another page is open swaps. HUD MENU: Stats / Talents
    have `page = true` (no tile, hotkeys Y / T still bound), the Skills tile badge sums all three. MenuWheel skips
    page items; inner ring Bag Skills Quests Crew Pets Store, outer slots fill the 4 diagonals first.
  * 0.1.70-remake (owner reference: clean GPO-style wheel, icons only, name on top): MenuWheel hexes are charcoal
    (rim 16, fill 46, top 60; hover fill 84 + rim in the item's colour, scale 1.08), a 74 px icon and nothing else;
    a round dark disc (PxKeep so PixelUI leaves it round) behind; the middle hex is an X (two bars) = close; a dark
    plaque above the top row shows "Menu" or the pointed item's label + hotkey; red count dot on Skills for unspent
    stat / skill points + talent picks. Dim backdrop 0.7, wheel scale min(vp.X / 900, vp.Y / 780) in 0.5..1.15.
  * 0.1.71-remake (backlog: no gear set under Lv12): GearSets "Ragmaw" (Lv10, boss = BanditChief, the Daybreak
    mini; chance 0.12; pieces RagmawWarCap + BanditHideJerkin (new, Items + Accessories, reqLevel 8) + the old
    ChiefFurMantle; 2 pc hpPct 0.05 VIT 2, 3 pc atkPct 0.04 staminaPct 0.08 dmgVsBoss 0.04). MonsterService rewards:
    a mini whose id is in GearSets.ByBoss gets the big-boss personal loot + Boss Seal path (no MVP banner, that stays
    isBoss). First in GearSets.List, so the Index Sets tab lists it on top. acc_ icons from gen_acc_icons.py.
  * 0.1.72-remake (backlog: crew did not fight back against players): RecruitService `RS.Provoke(owner, attacker)`
    = grudge[owner] for Crew.GrudgeTime 10 s, set by CombatService hitTarget (player branch, before the hit roll) and
    by RS.HitInArc (a swing that hits a sailor). followTick: no monster foe (crewFoe still wins) -> crewEnemy = the
    grudge player while alive, PvP.CanFight(owner, them) and within Crew.FightRadius of the captain; sailors walk to
    them, swing every Crew.AttackEvery inside Reach + 1.5 (CrewSwing FX), damage Formulas.Damage(crew atk, target def,
    Crew.PvPMult 0.6) through GuardService.Check (block / dodge / parry) -> CombatService.DamagePlayer killer = captain.
  * 0.1.73-remake (R4 sea event #3, Plan-Remake sec 5 "bombard an island camp"): SeaEvents Kinds + "Camp"
    (Config E.Camp: towers 3/4/5, towerHp 700/2600/9000, sandRadius 44, hitPad 7, fireRange 230, fireEvery,
    fireDamage, reward per tier, rep Marine 6 Town 3). SeaEventService startCamp: folder SeaEventCamp = sand discs +
    palisade + tents + black flag + CampGunTower models (stilts, deck, rail, Gun cylinder, server BillboardGui HP bar).
    ShipService impact() -> SE.CannonHit(pos, splash r, damage, player): towers within r * 0.6 + hitPad (flat) lose HP,
    Damage FX kind cannon, hitters set; 0 HP = Explosion + parts fly; last tower = reward every hitter + finish
    (the camp folder goes 20 s later). campStep: each tower every fireEvery s turns its gun and `Ship.FireAt(from,
    ship, dmg)` (new: led lob shot, Cannonball FX lob, hit if the ball lands over the hull) at the nearest player ship
    in range whose owner is not Friendly with the Pirates. New Ship.List(). Admin seaevent "camp" + Dev button.
  * 0.1.74-remake (camp follow-up): SeaEvents Camp garrison { ClownGrunt, ArmadaRaider, SawfolkRaider } x
    garrisonCount 3/4/5, MonsterService.Spawn(.., { noRespawn = true }) on the sandbar (ev.mobs, Removed with the
    event ships 20 s after finish). SE.MeleeHit from CombatService "Swing" (manual swing at the air): the first tower
    within range + 5 in front takes atk x meleeMult 0.5 through SE.CannonHit (r 0).
  * 0.1.75-remake (sword master trial): SwordStyles .trial { mob, seconds 90 } on Dual / Triple, S.TrialPassed
    (p.swordTrials, DataService template + profile push); CanLearn returns false, why, "trial" after the arts check
    when the trial is missing. Monsters IronreedTwin (Lv20) / IronreedPhantom (Lv38): isCore, no card / drops / EXP,
    MonsterLooks = the dojo NPC look. PlayerService "SwordStyle" op "trial" -> PS.SwordTrial: NearNPC, one at a time,
    MonsterService.Spawn 10 studs in front, onDeath: top damager == player -> swordTrials[id] = true; a watcher
    Removes it (no pass) on time up, death, leaving or > 90 studs from the spot. Panels.SwordMaster: gold TRIAL button.
  * 0.1.76-remake (crew bounty, Plan-Remake sec 9): GuildService syncBounty writes members[uid].bounty (the
    player's Bounty attribute) into the crew record when it changed, every 90 s + on PlayerRemoving; addIndex entries
    carry bounty = sum. Panels.Guild: header "Crew Bounty" (online members live Bounty, offline the saved one),
    per-member bounty on the row, Join list shows each crew's bounty and is sorted by it.
  * 0.1.77-remake (owner: GPO-style Settings, reference screenshots): `UI.Window(..., { dark = true })` = charcoal
    panel (UI.Dark palette), slanted title tab top-left (DarkTitle), red X, no rim/tab/glow. New helpers in UIKit:
    `UI.DarkSection(parent, title)` (centered caps title between lines), `UI.DarkToggle(parent, label, value, onChange,
    desc)` (OFF/ON pill, whole row toggles), `UI.DarkSlider(parent, label, value, onChange, fmt)` (knob, 5% steps,
    onChange on release), `UI.DarkChoice(parent, label, choices, current, onPick, desc)` (gold = current). Panels.Settings
    = tabs General / Hotkeys / Developer top-right; General = GRAPHICS (Quality, Damage Numbers) / AUDIO (5 sliders) /
    INTERFACE (Range Rings, Navigation Guide, Easy Ship Physics, UI Size). Hotkeys rows use the dark palette.
  * 0.1.78-remake (owner: GPO-style HUD, reference screenshots): HUD buildVitals = flat horizontal bars bottom-left
    (PC) / top-left (phones): Level (gold badge + EXP % bar, fill driven by updateRing, EXP orbs fly to its tip), HP
    (red, pixel-art heart from `pixelArt` rows), SP (blue), each `gbar` with the UI.Bar :Set / :SetColor shape (white
    chunk drains after a hit). Under them a TABS row: Menu (MenuHub = M wheel) / Backpack / Party / Quests; the Menu tab
    mirrors the Skills points badge. While vitals exist the right tile row (menuFrame) is hidden and Layout reserves no
    width for it. VIT_W 322. tools/ui_harness mocks ChildRemoved now, so HUD.Start runs there: baseline 7 -> 4 errors.
  * 0.1.79-remake (owner screenshots): ICONS were missing since 0.1.71: `tools/upload_images.py` rewrote the whole
    Lua file from the folder's uploaded.json only, so uploading 2 acc icons from a temp folder left Icons.lua with 2
    entries (every UI.Icon fell back to text / emoji). Restored all 218 ids; the tool now MERGES with the ids already
    in the Lua file. NpcZones questMark = voxel "!" (neon cubes, shaded, turning, px_square motes rising, PointLight
    Range 16 = the NPC's light). NPC pads Transparency 1 (WORLD_VERSION 61). Readability compass = charcoal pill,
    white N/E/S/W + grey NE/SE/SW/NW, bracket ornament under it (marks live in an inner clip frame). QuestPath draws
    no tiles: one voxel arrow 3.6 studs ahead of your feet aims at the route point 10 studs ahead (path still from
    PathfindingService). New `Controllers/Shields`: per character BillboardGui pixel shields: SAFE (blue/white, no
    PvPOk) and BLOCK (grey, char attr Blocking; empties from the top by Posture / Guard.PostureMax, shakes per blow).
  * 0.1.80-remake (owner): BODY TYPES: Looks.Categories read L.Bodies before it was defined (the BODY tab was
    empty). L.Bodies = Average, Curvy (old 1 / 2: saves keep their shape), Lean, Athletic, Muscle, Stocky, Pear, Round,
    Heavy; `Looks.BodyShapes[n]` = torso / lower {width, depth} + arm / fore / leg width multipliers, applied in
    VoxelChar.buildBlocks by wrapping place() (lengths untouched so rigs and clips fit; arms slide out by the extra
    torso half-width + their own, legs by a quarter of the extra hip width). Looks.Random picks any type (NPC crews).
    Preview: export_char.luau body mode -> docs/screenshots/body_types.png. Sword_Plain = "Iron Katana" (steel katana
    blade spec, the wooden form is gone; its w_Sword_Plain icon still shows wood until the icon pass). Quest.lua sets
    State.questMonster on Kill steps; QuestPath retargets questTarget to the nearest live monster of that id every
    0.5 s (re-paths only when it moved > 12 studs). Readability quest beacon (light column) removed.
  * 0.1.81-remake (owner: cards would not go into accessories; gear is farmed; no set bonuses; combat EXP):
    InventoryService InsertCard no longer needs the Blacksmith near (the Bag "Insert" works anywhere); Items.lua gives
    every headgear / armor / accessory with slots < 1 one card slot. Starter profile has no SailorVest (equipment =
    weapon only); General Store sells no gear but the Marine SeastoneBracer. GearSets.Bonus returns {} (drops, Boss
    Seals and the seal trade stay; Index tab "Sets" is labelled Boss Gear, the SET BONUS card and the tooltip set
    lines are gone). Bag: ITEM STATUS BUFFS box (Formulas.EquipBonus summed, labels from Enchants.Label + BUFF_LABEL)
    above the title button. Skills window: the Skill Sets page is removed (renderSets gone, side forced to Skills).
    Shipyard: enter() takes the nearest free slip anywhere (WB.FreePlotNear maxDist) and remembers where you were when
    it is > 220 studs away; BuildExit teleports you back. BuyShipPreset no longer needs a Shipwright near. MENU gets
    a Ships tile (opens the Shipwright window). GameConfig.CombatExp: HitShare 0.5 of a monster's EXP is paid per hit
    by damage (MonsterService hitExp, fractions carried per mob/player), the kill pays the rest; both x levelMult
    (+0.08 per level the monster is above you, max +1, min 0.15). PS.UnlockIsland pays IslandShare 0.15 of your
    current level bar. ui_harness mocks Model:GetBoundingBox / GetExtentsSize: the Inventory panel renders, 0 errors.
  * 0.1.82-remake (owner: body pick did not change the preview; few female shapes; big NPCs ate the "!"):
    Menu lookKey had no `body`, so showPreview never rebuilt on a body change. Body tiles share one camera fitted
    to Heavy (per-tile fitting zoomed every type to the same size). Looks.Bodies 10-15 = female builds of
    Lean / Athletic / Muscle / Stocky / Round / Heavy (BodyShapes copied: torso x0.9, hips x1.06, arms x0.84,
    `female = true`); VoxelChar's female torso / hips path runs for body 2 or shape.female. NpcZones quest mark
    floats 2.6 over the NPC's bounding box top (clamped 7.6..16, re-measured every 2 s).
    Render: docs/screenshots/body_types.png (15 types).
  * 0.1.83-remake (owner: Talent v2, docs/Plan-Talents-v2.md; answers: keep Path ranks, respec sold for Gems/Robux,
    a small cross-Origin chance, ~160 is enough for sea 1): Config/Talents = 158 cards: 8 Paths x 10 (4 C / 3 R /
    2 E / 1 Legendary Keystone, need Path rank 6 + Lv.25), 5 Origins x 8 (Legendary = Oath, Lv.20), 7 Weapon Arts x 4
    (field `weapon`; T.Bonus(profile, weaponType) counts them only with that weapon type, Knuckles also = Fists),
    10 Mastery cards. Every old id kept (no migration). Path rank = cards held (3/6/9 -> T.Paths[].ranks, the value
    at the rank, not summed). Assert self-test at the end of Talents.lua (10 per Path + 1 Keystone, 8 per Origin +
    1 Oath). TalentService.roll: pool = eligible + caps (MaxKeystones 2, MaxOaths 1); other Origins' cards only via
    OriginLeak 0.05 (replaces the last card, never an Oath); one slot from the top Path. TS.Reset + Store
    "ResetTalents" (300 Gems, 99 Robux, productId 0 until the owner makes it; uselessNow refuses with no talents).
    New Derived keys (Formulas copies them into d): firstHit mark execute vsStronger killshot bleedOnHit dotPct
    openVeins twinHit bossSlow noMercy cheatDeath reflectBlock freeCast doubleBeli chestPct trophy arrestDmg;
    islandStack / bountyAtk turn into atkPct / defPct in Compute. Hooks: CombatService talentMult / talentAfterHit
    (mob hits), killshot after the crit roll, PvP arrestDmg / noMercy (downed) / execute, applyDot dotPct + mob.dotBy
    (Open Veins), "bleed" DoT kind (VFX: red drops, red numbers), DamagePlayer cheatDeath (1 HP, CheatDeathCd 150 s /
    cards, "UNBROKEN!"), blocked monster blow reflectBlock, skill freeCast (every max(2, 5 - n)th cast, no SP, x1.25,
    "FREE CAST!"), Combat.AddTrophy from MonsterService.rewards for boss contributors; MonsterService doubleBeli;
    ChestService chestPct (EXP + Doubloons). Talents UI: card group line (PATH / KEYSTONE / ORIGIN / OATH / ART),
    Path-coloured top stripe, 8 Path chips with n/9 + rank bonus, icon = Icons["tal_"..id] when present (T2).
  * 0.1.84-remake (owner: Skill Tree page, docs/Plan-SkillTree.md; answers: old levels do not matter, 4-6 nodes per
    skill for now and MORE in seas 2-3, Bounce forms may be called Gear, wheels on PC + mobile + gamepad):
    Config/SkillTree generates each skill's nodes from its own fields (no hand data): P1/P2 Power, H1/H2 Haste, X =
    Reach (range/radius) | Linger (duration) | Thrift (SP), M Mod (2 points, needs P2 or H2, by kind: stun / slow /
    power / duration) or T Thrift II for skills with no power; fruit / toki / mastery skills have none. Self-test at
    the end of the file. p.skillNodes[skillId][nodeId] (sent in the Profile push). Skills have no levels any more:
    LearnSkill = learn only (1 point), enterGame refunds levels above 1. PlayerService "BuySkillNode" { skillId,
    node }. CombatService applies SkillTree.Apply(skill, Effects) right after the pumped Bounce proxy (so mult / cd /
    sp / range / radius / duration / stun / slow / power / buff all follow); client Combat cdOf too. Panels: the grid
    became skillTreeCanvas (core = tab emblem, skills on a ring of 270, nodes fanned behind in 2 rows, lines rotated
    Frames, ScrollingFrame pan + UIScale zoom 0.45-1.4, scroll kept across re-renders), the right card shows a node's
    text / needs / cost / BUY or the skill's applied numbers.
  * 0.1.85-remake (owner: wheels on PC + mobile + gamepad; Bounce forms may be called Gear): UI/Wheel.Open (own
    ScreenGui, slices on a ring of 150, centre hub shows the pointed slice; pointer = gamepad thumbstick > touch
    finger (+ GuiInset) > mouse; cursor freed while up; `held` fn polled each frame, release picks; tap a slice picks;
    Esc / right click / ButtonB cancel). Combat.SwordWheel (sword equipped: Single / Dual / Triple, unlearned locked,
    PlayerService "SwordStyle" use) on Set3 held HOLD 0.25 s, HUD set-3 long-press 0.35 s, gamepad DPadUp.
    Combat.GearWheel (Bounce): Base = "GearOff" request (Combat.GearOff drops F_GearUp / F_Gear3 / F_Gear4 buffs +
    PumpUntil), Gear 2 = F_GearUp as before, Gear 3 / Gear 4 = Fruits F_GearUp.forms (mastery 75 / 100, own
    buffId so they are not "pumped"), sent as CastSkill payload.form; one Gear at a time. Skill keys holding a skill
    with `forms`: tap = cast after 0.25 s, held = wheel; touch long-press likewise; gamepad DPadRight. Harness: a
    "wheel" snapshot + UIS GetGamepadState mock. Gear 3 / 4 reuse Pump Up's clip + aura (own art later).
  * 0.1.86-remake (owner: U2 adaptive AI first, docs/Plan-Legends.md sec 2): `Services/MobTactics` (plain module,
    MonsterService.Init -> Tac.Init(registry, Brain, mobs), exposed as MS.Tac). Tally per player: `share` (EMA of hits
    on monsters from farther than Adapt.RangedDist, read in MS.Guard via Tac.Deflect) + recent parry times
    (CombatService.MonsterHit parry -> Tac.OnParried). Tac.Pick before each melee swing: GuardService.HeldFor >=
    Break.HoldFor -> "break" (MobTell FX: orange VFX.Charge + ChargeUp sound, "GUARD BREAK!", MonsterHit opts.breaks
    -> GS.Check sets posture to max = break; a parry still wins), else recent parries -> "feint". MS.Swing(..., delay)
    slows the clip (AdjustSpeed strike/(strike+delay)) and the strike timer; MobAttack FX carries `delay` for the client
    impact. Tac.Leap (chase branch): melee field mob, Min..Max studs, far or player shooting (share >= Share), clear line
    + ground under the landing spot, Telegraph line Tell s, then a LinearVelocity ballistic arc (humanoid air control
    ate a plain velocity). Tac.Deflect: humanoid Lv10+ / elite / boss, ranged hit from the front, share >= Share,
    Chance -> 0 damage "deflect" (CombatService provokes and returns). Tac.Pack (top of the fight branch, after
    Brain.Fight): Pack.Min+ field mobs on one player -> turn pool (Attackers at once, Hold s each, Rest s after), one
    flanker per player goes Flank studs behind and swings from there, the rest circle at Ring. Self-test of the turn
    pool at the end of MobTactics. Factions.Rogue (Conch Bay: MarineRecruit / MarineRifleman / SpoiledEnsign /
    AxeCaptain): kills use Gain.Kill.Rogue (Marine +1, Town +1) in RepService.OnKill; fights / greetings unchanged.
    New FX kind MobTell is in Net.ReliableFX. Numbers: GameConfig.MobAI.Adapt. Not checked in Studio yet.
  * 0.1.87-remake (owner: skill not dice, docs/Plan-Combat-v4.md C1): Formulas.HitChance unused (CombatService
    MonsterHit, hitTarget mob + PvP). Misses = dash i-frames or out of reach on the strike frame: hitLater opts.reach
    (basic melee, range + 4.5; shots / ammo exempt), monster swing onStrike Reach.Gap <= attackRange + 3 (ranged mobs
    exempt). Bonus hit -> d.postureDmg (x0.005), bonus + buff flee -> d.dodgeAdd (x0.002 s); d.parryHeal new.
    Monster stance: MS.AddStance (flat or from damage, GameConfig.Stance), drained in step, full = staggerUntil +
    knockUntil Stagger s + x StaggerDmg in hitTarget; overhead StanceBack bar (yellow, hidden at 0, plate 6 px taller,
    CreatureAnim lifts HPBack to -15 when it exists). GuardService: breakGuard helper, hold fill (HoldRate after
    HoldGrace, drain only while lowered), BreakStun 2.0, whiff on a tap release (WhiffTap) = whiffUntil, GS.Riposte(peek)
    after a parry (+ "Riposte" push; client Combat m1Ready lets it through), opts.unparryable skips guard + parry.
    Attack handler: riposte bypasses the m1 gap, x RiposteMult, ignoreDef, knockPower 2, opts.riposte (stance +).
    Color cues: MobTell kinds normal (yellow glint, boss / elite plain blows, silent) / break (red, MobTactics) /
    dodge; every MonsterService special hit passes UNPARRY and every MonsterService Telegraph carries dodge = true
    (VFX tcolors: purple). MobTell client: VFX.Charge until the strike + VFX.Impact star 0.15 s before it.
    Hitbox review of the owner's GetPartBoundsInBox sample in Plan-Combat-v4.md (kept our target + reach check).
  * 0.1.88-remake (owner: red hit overlay hid the parry tells; islands floated on the horizon; boss drops):
    CreatureAnim.flash = no fill on normal hits, PERFECT hits keep a thin yellow outline only. WorldCull CULL
    350/380/420/480 (was 650-1000, distance past the island's edge; VoxelSea coarse tier reaches ~290), show again
    at far - 120. BladeModel custom forms Axe / Claw / Saw (built whole, no scabbard: "sheathed" = the weapon at the
    hip, "scabbard" = empty model) + SHAPES.dagger; all weaponType Sword so sword moves and Twin Blades (two axes /
    two claws) work. Items blade(..., extra) with extra.unique = kept out of ItemDB.Blades tier rolls: Blade_BreakwaterAxe
    (AxeCaptain 8%), Blade_JesterKnife (CaptainConfetti 12%), Blade_Hushclaw (SilentClaw 5%), Blade_Reefgnasher
    (SawtoothOverlord 3%, Legendary atk 95). Hammer_ArmadaMaul (ArmadaAdmiral 5%, Hammer template model). Item
    `bonus` table (Formulas.EquipBonus addBonus): Maul postureDmg 0.25 (Heavy), ArmadaPlate postureCut 0.1,
    StillhandWatch parryAdd 0.05 + parryHeal 0.03 (Parry style, SilentClaw 8%). GearSets: Nightstalker head =
    HushglassSpecs (was GlowVisor, still a direct drop), Iron Armada body = ArmadaPlate (was CaptainCoat, still a
    direct drop). Accessories models for the 3 new worn pieces. Not seen in Studio yet.
  * 0.1.89-remake (owner test of 0.1.88): the red overlay was the HUD TARGET highlight (HUD.NewHighlight), now
    Enabled = false. Floating far trees: WorldCull hid an island before AssetService.DressWorld put the tree meshes
    into the kept EnvProp models, so they stayed; island zones now hide late anchored arrivals (DescendantAdded,
    deferred, only while hidden and not busy) and draw protected pieces (NPC / Chest / Dock / prompts) with
    LocalTransparencyModifier 1 while hidden (z.ghost, restored in show). Admin "bossdrops" (Dev -> Player -> Boss
    Drops) gives the 8 new pieces; Admin "give" accepts ids with "_" (pattern was %w+).
  * 0.1.90-remake (owner test of 0.1.89: far NPC houses / grass / lamps still floated, weapons off the hand, square
    glasses): WorldCull sweep() = stash plain anchored parts, LocalTransparencyModifier 1 on protected ones (z.ghost),
    Enabled = false on GLOW classes (Light, BillboardGui, SurfaceGui, ParticleEmitter, Beam, Trail, Fire, Smoke,
    Sparkles; z.off), all restored in show(). A hidden zone is re-swept every ~3 s (one zone per 0.2 s), replacing
    the 0.1.89 DescendantAdded hook. setup(world) re-runs when workspace.World is replaced (a stale baked map is
    rebuilt by the server: the old zones pointed at destroyed models, so nothing was ever hidden). Output prints
    "[WorldCull] <island> out of view". WeaponService.dress: holstered Claw = the drawn hand mounts only; Axe / Saw =
    across the back (UpperTorso SwordSheathedB, a second one crossed as SwordSheathedR). Accessory: Glass blocks get
    Transparency 0.6 + Reflectance 0.35; HushglassSpecs = octagon rings + plus-shaped lenses at y 0.02.
  * 0.1.91-remake (owner: do Combat, C3 boss move sets with frame data; docs/Plan-Combat-v4.md): Config/BossMoves
    (sets per boss id: color normal/break/dodge, shape front/spin/line/leap/dashes, windup/hits/recovery, reach,
    cooldown, reflect) + Services/BossMoves (plain module, MonsterService Moves.Init/Has/Try; replaces bossSpecial
    for bosses with a set, nextSpecial = Every 7 s or 1 s when nothing fits). Telegraphs at the boss's feet height
    (bounding box bottom), FX Telegraph `tell` = "normal" draws yellow (VFX tcolors). MobTell time = until the strike,
    attack clip slowed so its strike frame lands on the hit. mob.openUntil after the move: MS.AddStance x OpenStance.
    Combat.MonsterHit returns "parry"; a parried move with reflect deals that share of the boss's max HP back and
    fires QuestService.Event(pl, "ParryMove", id). A stagger stops the move (broken()). MS.PlayersInLine exported.


  * 0.1.92-remake (owner: C2, buff text colors, glasses hide the eyes, weapons still off the hand): C2 play-style
    accessories: new bonus key `dashCut` (Formulas d.dashCut, cap 0.5 -> player attribute DashCut; CombatService Dash
    check and client `Combat.DashCooldown()` (dash + HUD cooldown fill) both scale by it). TumblerAnklet (Agile:
    dashCut 0.3, aspd 0.08, Captain Confetti 8%), AnchorBangle (Heavy: postureDmg 0.2, postureCut 0.05, Axe-Arm
    Captain 10%); Parry = StillhandWatch. Bag "Item Status Buffs": labels green like the values, names for parryAdd /
    parryHeal / postureDmg / dashCut / aspd, seconds shown as +0.05s. BladeModel custom forms (Axe/Claw/Saw) set
    WorldPivot = identity in drawn mode: left unset, Roblox pivots a fresh Model on its bounding-box centre, so the hand
    held the middle of the axe/saw. Back mount for Axe/Saw gets a last A(0,0,90) so the flat lies against the back
    (it stuck out edge-first). Accessory: Glass-material parts are drawn as SmoothPlastic T 0.8 + Reflectance 0.3
    (Roblox Glass hides decals behind it: the face's eyes vanished), lenses get a small Neon glint. Checked offline
    with a pose render (scratch wpose.luau: export_pose + BladeModel mounts). Hammer template on the back not checked.

  * 0.1.93-remake (owner: buff rows in their stat's color, Siege Maul head sank into the ground, no flash before a
    monster swing, neighbour islands still visible: fog at about the voxel sea's reach): Bag buffs rows colored by
    UI.StatColor[key] else BUFF_COLOR (DEF blue, ATK red, guard keys gold, tempo keys cyan). WeaponService mount entry
    4th field `true` (Hammer holster) = after PivotTo, lift the model until its lowest corner is above LowerTorso.Y -
    1.6 (knee). MonsterService sends MobTell "normal" for every plain swing (was boss/mini only); VFX MobTell adds a
    Highlight in the tell color (fill 0.55 -> 1 over the wind-up, Occluded). WorldCull CULL Low 260 / Medium 280 /
    High 300 / Ultra 340 (edge distance; show again at far - 70). ViewFog Density 0.4, MaxHaze 2, new MinHaze 1 (Atmos
    floors the haze: Atmosphere overrides Lighting.FogEnd, so the Atmosphere is the only fog).

  * 0.1.94-remake (owner: every monster must glow before it swings, not just Hulk Jailers): the glow moved to the
    client: VFX `tellGlow(model, color, dur, force)` = one "TellGlow" Highlight per model. handlers.MobAttack (sent by
    MS.Swing for every melee / ranged swing, MobBrain fights, ShipService crews) glows yellow until the strike (ranged
    0.3 s) without replacing a tell already showing; MobTell forces its color (red break / purple dodge wins).
    MonsterService plain-swing MobTell is back to boss / elite only (energy + star), so no double highlight.

  * 0.1.95-remake (owner "continue": Combat backlog, monsters dodging): MobTactics `T.Dodge(mob, player, heavy)`,
    called by MS.Guard after Deflect (returns 0, "dodge"; CombatService.hitTarget treats it like "deflect": Provoke,
    no damage / stance). GameConfig.MobAI.Adapt.Dodge { Level 8, Chance 0.12, Elite 0.25, Dist 7, Time 0.22,
    Committed 0.7, Cooldown 4 }. Not: heavy hits (knockPower >= 2), bosses, style.scale >= 2, ranged mobs, hits from
    beyond RangedDist, sea / chain / static mobs, within Committed s of its own swing, open (openUntil), staggered,
    knocked back, on cooldown. The hop is MS.Knockback from the attacker (walls / cliffs / sea checks); no room =
    takes the hit. Offline mock self-test in the session scratchpad (dodge_test.luau).

  * 0.1.96-remake (Combat backlog: hitbox view): plain module `Services/HitboxDebug` (HD.On, HD.Set, HD.Point,
    HD.Zone; ForceField parts in workspace.HitboxDebug, life 0.6 s, server-wide). CombatService.hitLater draws
    HD.Point(attacker root, opts.reach, model, hit) on every melee strike-frame reach check; MonsterService plain
    melee swing draws HD.Zone(mob box grown by attackRange + 3, player root, hit). Admin cmd "hitbox" on|off, Dev tab
    grid "Hitboxes". Boss moves are not drawn here: their telegraphs already are the exact hit shapes.

  * 0.1.97-remake (Combat backlog: the Siege Maul's own model): BladeModel custom form "Maul" (haft 4.2 + collars,
    eight-sided head of crossed blocks at z -3.6, gold bands, striking plate -Y, anchor crown +Y, rivets); grip at the
    pivot like the other forms. Hammer_ArmadaMaul gets a `blade` spec, so every blade path builds it (item preview,
    ForgeScene anvil, InventoryService ledger flag, WeaponService via BLADE_MODE.Hammer = "drawn" for both the hand and
    the back mount; plain hammers have no spec and keep the template). UI.CharacterView holds it too (Hammer added to
    the held-blade types). The back-mount lift floor is now LowerTorso.Y - 1.1 (upper thigh). Pose-rendered offline.

  * 0.1.98-remake U1 Legends slice 1 (docs/Plan-Legends.md sec 1): `Config/Legends` (5 Daybreak stories: TigerOath,
    MonkeyBanana, BanditOut, BoarParry, RagmawMercy; conditions kind/target/count/flawless/night/resetOn, steps goal|choice,
    endings title/items/beli/rep/flag, self-test asserts) + `Services/LegendService` (registered in init.server.lua;
    pure `LS.Apply` / `LS.Choose` / `LS.View` state machine on p.legend = counters/active/done/flags, tested offline in
    Lune; pushes LegendUnlock / Legends / LegendEnd; requests LegendChoose, LegendView). Events: MonsterService kill
    loop (flawless = the mob never hurt that player: `mob.hurt[pl]`, set in CombatService.MonsterHit after DamagePlayer,
    cleared wherever damageBy resets), parry branch of MonsterHit, MobBrain.B.Deed spared/robbed -> Spare/Rob,
    PlayerService hum.Died -> Die; a hit (block included) fires Hit. Night = new `Shared/Modules/DayClock` (Atmos uses
    it too, dev SetClock override stays client-only, so the server always uses the real clock). 9 granted Special
    titles in Config/Titles, item StripedFang. Client: gold UNIQUE SCENARIO banner + intro toast, Quests -> Legends tab
    (State.legends, State.onLegends re-render). Not checked in Studio yet.

  * 0.1.99-remake: floating chest lids fixed: ChestShake (client timer, m:PivotTo every frame, PivotTo(base) at the
    end) overlapped the server ChestOpen / Profile repaint, so its last PivotTo carried the opened lid off the box.
    `VFX.ChestSettle(m)` stops a shake and restores the box; ChestOpen and UI/Quest paintChests call it first. Lid
    swings carry a `LidBusy` attribute (a second opener during someone else's swing no longer poses the lid from its
    open pose = flipped); your own open during another's swing just keeps it open. `MobRoll` FX (unreliable, cosmetic):
    MobTactics.Dodge (dir 1, backward roll, 0.42 s) and Leap (dir -1, forward flip for L.Air; not bosses / scale >= 2);
    the client hides the real parts (LocalTransparencyModifier) and spins anchored clones around the bbox centre
    following the root, lifted so the long side clears the ground, dust at both ends. Axe / Saw back mount flipped: handle up
    over the right shoulder (A(0,0,-40)*A(-90,0,0)*A(0,0,-90), twin mirrored), checked in back-view pose renders.
    Owner: boss gear is Rare for now + short names (Shark Saw = Reefgnasher id; "Kiribachi" is a One Piece name, not
    used), ids unchanged. Proposals written: World First (Plan-Legends 9c), boss weapon signature skills (Plan-Combat-v4).

  * 0.1.100-remake: starter = ShipPresets rowboat (Little Dinghy hull, OarBench at z 6 = stern, a barrel, no mast /
    guns; the Dinghy preset keeps them); DataService swaps an untouched old starter (`ShipPresets.IsOldStarter`: items
    exactly the old dinghy's). ShipStats.Speed: when oars win, capped at Ship.RowMaxSpeed 12 (+15% per extra manned
    bench) to match the 1.6 s Row stroke. CreatureAnim `ragdollDeath`: local physics copy (Body or the biggest part =
    core; Head / Leg* / Arm* / Win* / Tai* with a root Motor6D swing on BallSockets at that motor's joint; other parts
    welded to the head when inside its box, else to the core; NoCollisionConstraint between all physics parts), shove +
    tip, dissolve after 1.7 s (boss 2.6); serpents keep the old fall; any error falls back to the old fall. MobTactics.Dodge
    skips Brain.Busy (surrender / flee / leave). Dash refused while Downed (client Combat.Dash + server Dash handler).
    MobRoll `dive` share: the leap is a head-first dive to 75 degrees over L.Air, then a 285 degree tuck roll in 0.32 s;
    the dodge roll eases with smootherstep.

  * 0.1.101-remake World Firsts (owner pick A, counted across the whole game): `Config/WorldFirsts` (Legend_<id> per
    Legends.Order, Boss_<id> per isBoss monster by level, MaxLevel, MythicCard; Keep 10), Titles generates
    WF_<key> "World First: <label>" (Mythic) + PI_<key> "Pioneer: <label>" (Epic), category Firsts, `hidden` = the Bag
    picker lists them only once owned. `Services/WorldFirstService`: DataStore GV_WorldFirst_r1 (+_studio in Studio),
    one key per feat = ordered list { u, n, t } capped at Keep (UpdateAsync, WF.Insert pure); p.worldFirsts[key] = rank
    (-1 in flight, 0 = list full, nil again on a store error so the next event retries). Rank 1: title + MessagingService
    topic GV_WorldFirst_r1 -> PushAll "WorldFirst" banner in every server (local PushAll if publish fails). Hooks:
    LegendService.grantEnding, MonsterService rewards (boss MVP = top damager), PlayerService GiveExp reaching
    MaxBaseLevel, Mythic card drop. TitleService.SetAttributes sets player attr WorldFirsts (WF_ titles owned) ->
    gold "1ST" badge on the nameplate (Controllers/Titles). Board cache refreshed every 300 s, request `WorldFirsts`
    (WF.View: label, holder, n). Map: Daybreak `board()` helper builds PowerBoard + the new FirstsBoard (tag, part
    "Board") on the old Job Master spot facing the fountain (WORLD_VERSION 62); Controllers/PowerBoard dresses it and
    polls every 60 s. Quests -> Legends shows a Hall of Firsts list. Dev tab World Firsts -> Clear (Admin wfclear,
    Studio store only). Studio needs "Enable Studio Access to API Services" for the store.

  * 0.1.102-remake boss weapon signature skills (Plan-Combat-v4 proposal, owner OK): `Config/WeaponSkills` (ids W_*,
    class "Signature", `signature` = weapon item id, `unlock` 0 / W.Unlock 100, maxLevel 1; registered in
    Classes.SkillById). SkillSets Arts set appends `WeaponSkills.For(WeaponInfo.WeaponId(p), p)` after the 4 arts
    (set size 6). CastSkill: signature branch = that weapon in hand + p.weaponKills[id] >= unlock, lv 1, skips the
    class check. MonsterService rewards counts p.weaponKills for every damager holding a boss weapon (Notify at the
    unlock; synced in the Profile push). Passives = item `bonus`: Breakwater postureDmg 0.15, Jester crit 5, Silent
    Claws dodgeAdd 0.05, Armada Maul postureDmg 0.25 (already), Shark Saw bleedOnHit 0.33. Not done: Shark Dash x1.5
    from water, Iron Wall shot reflect, Glasses Push as a true counter stance (a dodge/crit buff instead).
    tools/test.luau section 5 checks the Arts set.

  * 0.1.103-remake: the 3 skipped signature parts. Shark Dash `waterMult` 1.5 when cast below SeaLevel + 0.5 off a ship
    (CastSkill). Iron Wall `reflect` and Glasses Push `counter` / `counterStun` are read in CombatService.MonsterHit
    before the guard check: a ranged monster blow (attackRange > 15) under W_IronWall does no damage and comes back
    (Formulas.Damage(mob atk, 0, mult x reflect), FX Guard block + "REFLECTED" + new VFX `Reflect` bolt, damage 0.25 s
    later); a melee blow (not unparryable) under W_GlassesPush (1.5 s, buff = {}) is eaten, the buff removed
    (new Combat.RemoveBuff), the mob stunned (boss x0.4) and hit for a sure crit x3 (no DEF), returns "parry".
    MobRoll (owner: it rolled on the spot, then warped to the end): MS.Knockback returns its end point; Dodge and Leap
    send from / to (+ arc = g*Air^2/8 for the leap), the client copy travels that path itself and its pose is keyframe
    tracks (VFX.SampleTrack, ease per segment: io / in / out / lin; rollClip(dive share)): dodge = crouch, kick off,
    tuck roll back, land; leap = rear back, arms-first stretch over the arc, tuck roll on landing. At the end the copy
    holds until the real body is within 1.5 studs of `to` (max 0.35 s), then the real parts show again.

  * 0.1.104-remake (S2 QA, anti-warp): `Services/MoveGuard` samples every living root each GameConfig.MoveGuard.Every
    (0.2 s): flat move > BurstSpeed (190) x dt + Slack (12), climb > UpSpeed (130) x dt + Slack, or flat distance over
    WindowTime (3 s) > WindowSpeed (110) x span = pull back to the last good spot (char:PivotTo, velocity zeroed) +
    warn "[MoveGuard]". dt = time since the last good sample, capped at MaxGap (1 s); a body that did not move keeps its
    old stamp so a frozen client's backlog is not flagged. Falling is never limited. Exempt (baseline follows):
    Anchored, SeatPart / Sit, root not its own AssemblyRootPart (welded / carried), char attr Downed, dead,
    ShipService.IsOnShip. Server moves need no hook: root:GetPropertyChangedSignal("CFrame") fires on the server
    only for the server's own writes (checked in Studio: client walking/dashing 98 studs fired it 0 times, a server
    PivotTo fired it once), so every server teleport (TeleportTo, jail, seats, Dev, the pull-back itself) resets the
    baseline. MoveGuard.Grace(player, s) exists for a future fast mover that is not a server move. Checked in Studio
    with the module injected through execute_luau (Rojo serves the owner's folder): legit walk/dash/jump peak 102
    studs/s, no strike; client CFrame +300 = burst pull-back; WalkSpeed 140 for 4 s = sustained pull-back.
    The "Choose a Class" NPC plate (0.1.9 note) is gone: no NPC has a JobMaster role or a class text any more.
  * 0.1.105-remake U1 leftovers (docs/Plan-Legends.md sec 1): Config/Legends gains `hints` (rumors), `at` (start
    spot), `island` = nil for sea-wide stories, `L.Spots` (island layout X / Z before WorldScale + turn, `L.SpotPos`
    applies both, `L.ChoiceStep`), condition kinds Arrive (target = spot id) and Talk (target = NPC role + `island`).
    LegendService: Arrive = every 2 s, fired once on entering a spot (10 stud slack to leave); LS.OnTalk from
    WorldBuilder talkTo (after the Hated-shop refusal): Talk event, then for Guide / Tavern a rumor toast 1.2 s later
    (LS.NextHint rotates p.legend.hintIx over hidden stories of that island, 40 s cooldown). Story #6 RowanCompass
    (4 corner spots -> tell Rowan) gives item RowanCompass (key, Epic) + title Wayfarer; while carried, the Legends view
    carries `leads` (LS.Leads: `at` of stories not found + Arrive goals of active steps) and Controllers/LegendCompass
    draws a brass dial mid-left (needle relative to the camera, trembles + gold rim within 45 studs). Legend Rewind:
    Store Benefit LegendRewind (250 Gems, productId 0) = p.storeTokens.LegendRewind; request LegendRewind reopens the
    story at its choice step (LS.Rewind), revokes the old ending's title / flag / rep; items + beli of an ending pay
    once (p.legend.paid["id:ending"]). Quests -> Legends: "Choose again" on finished stories with a choice.
    tools/test.luau section 6 runs the story machine offline (LegendService loaded with a stub Net / DayClock).

  * 0.1.106-remake U3 Veteran Mobs + catalog #52 / #53 (docs/Plan-Legends.md sec 2; owner: anyone may kill a Veteran).
    `Config/Veterans` (HpMult 2.5, Scale 1.25, DropMult 2, AccessoryMult 4, BeliMult 2, Grudge, RedTide) +
    `Services/VeteranService` (registered after LegendService). Promote(mob, victim, tide): KnockdownService execute
    kill (+ GiveUp -> OnGaveUp: the closest monster targeting the downed player) -> field monsters only (no boss / elite /
    sea / crew / dungeon wave / surrendering or fleeing), one per spawn zone (mob.opts.zone) unless tide; maxHp x mult +
    full heal, Model:ScaleTo (HipHeight scaled by hand when the rig kept it), red ParticleEmitter VeteranAura + PointLight,
    plate Title "Veteran <name>", model attrs Veteran = "grudge" | "tide" + VeteranOf = victim names (MaxNames 2),
    mob.lastBreath = true; MobBrain.canBreak excludes veterans (never flee / yield), MobTactics.cunning includes them
    (guard break, feint, deflect). A second kill adds the name and makes a tide veteran permanent. MonsterService:
    MS.UpdateBar export, non-boss loot rolls VeteranService.DropDef(def), die() -> OnKilled after rewards: legend event
    "Veteran" (info.tide) for every damager, victims who helped get a GRUDGE (def.exp x Grudge.ExpMult, one more loot
    roll, "GRUDGE SETTLED!" text, legend event "Grudge"). Client Readability: veteran plates always on, red title,
    subtitle "Lv.x - killed A, B" / "- RED TIDE". Red Tide: first 25-45 min after start, then every 150-210 min, 10 min:
    workspace attr RedTide = end os.time, sweep every 5 s promotes every eligible monster (HpMult 1.8, Scale 1.12), at the
    end tide veterans that killed nobody are demoted (HP share kept). Controllers/RedTide = camera ColorCorrection red tint
    + a neon red moon disc far off. Legends: kinds Veteran / Grudge, `tide` condition, sea-wide stories (island = nil:
    rumors on every island); RedTide (5 tide veterans -> 15 more, title TideBreaker, 3 TidecoreShard), SeaRemembers
    (1 grudge -> 2 more -> choice trophy GrudgeSettled / peace SeaForgives + Town 6). Dev tab "Veterans (U3)": nearest
    monster -> Veteran (Admin `veteran`), Red Tide 2 min / end (Admin `redtide` n | off). tools/test.luau section 6
    covers the tide-only count, the grudge story and DropDef.

  * 0.1.107-remake (S2 QA fixes): MonsterService makeBar always lays the plate out with BAR_ROOM = 17 px kept free at
    the bottom (Title / Subtitle sizes are scale - offset, plate height (68 + 17) / (1 - top), top = CHIP_ROW only with
    damage-type chips): the HP bar (CreatureAnim juiceBar moves it to 1,-15, 11 px) and the stance bar (1,-4) covered
    the "Lv." line on every plate. HUD: the heritage-mode slot showed "V" and its tooltip said [V], but R1 moved Race
    to "Seven" (V = Skill 3); the Race and Dash slot key caps + tooltips now read Hotkeys.Label and follow
    Hotkeys.Changed.
  * 0.1.108-remake S1 assets (docs/Plan-Sessions.md lane S1). Animations: every AnimClips entry already had an id
    (Guard_Block / Parkour_* / Row* / Mob_Yield / Slick_* since 0.1.44); only Hurt + Mon_Hit (reworked 0.1.61) were
    stale: re-uploaded, `preview` flags removed. Note: `lune run tools/build_anims.luau` on Windows makes 9 other
    clips (Brawler_Cross, Sword_Slash, ...) hash-differ from assets/anims/uploaded.json although their clip data is
    unchanged (pose child order from pairs()): do not re-upload them for that, check the clip's git history first.
    Pixel icons (gen_pixel_icons.py, new `--only a,b` flag renders just those names + assets/icons_only_sheet.png):
    fish (FreshFish, was sharkfin), striped_fang (StripedFang, was the ore fallback), musket_gun() -> `musket` +
    `slingshot` (same art: every use is a musket now) + w_Slingshot_<grade> (old line themes Twig/Brass/Falcon/
    Stardrop/Skybreaker), UIKit WEAPON_ICON Slingshot = "musket"; hand-drawn acc_ for the 0.1.92 pieces ArmadaPlate,
    HushglassSpecs, TumblerAnklet, AnchorBangle, StillhandWatch. IconVoxels regenerated. Owner's PC toolchain (owner
    OK 6 Dec): Lune 0.8.9 = C:\GrandVoyage\tools\bin\lune.exe (gitignored), Python 3.12.8 embeddable + Pillow 13 =
    %LOCALAPPDATA%\gv-pylib\python\python.exe (gv-pylib is in python312._pth, no PYTHONPATH needed). Uploads go
    through Studio MCP open_cloud_invoke POST /assets/v1/assets (Animation / Image / Audio) from folders the owner
    approved in Assistant Settings -> MCP Permissions (this worktree's assets\anims, icons, sfx); the local http +
    upload_image route is refused by the safety check as a way around that approval. Sounds: quota reopens
    21:47 UTC, uploaded in the next version; Narr_Fruit* regen + own SliceCut/HammerThud/CannonBlast skipped
    (ElevenLabs MCP did not connect).

  * 0.1.109-remake (S2 QA): Settings -> Developer threw `Panels:4068 attempt to index function with 'preview'` (the
    Kimodo Previews loop walks Anim.Clips = Config/AnimClips, which also holds the helper C.HeavyFor) and every Dev
    section below it never drew. The loop now skips non-table entries. Any new pairs() over AnimClips needs the same
    guard (tools/build_anims.luau already has it).
    Also: WorldBuilder Crimson Wall used `pk.X * Vector3.xAxis + pk.Y * Vector3.zAxis` (2 lines); Lune's roblox lib
    has no number * Vector3, so tools/bake.luau logged "Crimson Wall failed" and the baked build/GrandVoyage.rbxl had no
    wall since 28 Nov (in Roblox it always built). Now Vector3.new(pk.X, 0, pk.Y): same parts, no WORLD_VERSION bump.
    Write vectors as Vector3 * number in world code that Lune bakes.

  * 0.1.110-remake (S3 Legends U4, Plan-Legends sec 3): Island Affinity. `Config/Affinity` (tiers Neutral 0 / Friendly
    40 / Trusted 100, Gain table, PriceMult, Effects, secret stock `SecretCommon` + `Secret[island]` = Items ids) +
    `Services/AffinityService` (registered after VeteranService). Save: p.affinity[island] 0..100,
    p.affinityMarks["<island>:story|legend|legend:<id>|mini|boss"], p.affinityDay (Trader delivery cap), p.home,
    p.affinityV = 1 (one-time backfill from quest step / prologue / p.legend.done on DataService.Loaded).
    Trusted gate: without both marks story + legend the score is capped at TrustedCap 99; the second mark sets it to
    100. Hostile = Townsfolk standing Hostile or worse (RepService.Score "Town"), it beats the island's own tier.
    Hooks: QuestService.Event -> AS.Event (Kill of an island `minis` monster / `boss.id` = first-kill marks; no
    MonsterService edit), QuestService complete() -> AS.OnQuestStep (story mark when the next step is on another
    island or the chain ends; prologue chains too), LegendService grantEnding -> AS.OnLegend (scenario `island`; sea-
    wide stories count for none), RepService.OnDeed -> AS.OnDeed (spared / ruthless on the island the player stands
    on), InventoryService IslandTrade -> AS.OnDeliver. Effects: ShopBuy (NearNPC's npc.island: price x PriceMult before
    the Townsfolk ShopMult, secret stock sold only when Trusted there), ShipService sunk repair (dock.islandId),
    PlayerService respawn after a knock-out at AS.HomeIsland (the first spawn of a session still uses the logout
    spot), LegendService.OnTalk -> NextHint(s, island, clear): Friendly+ islands tell the scenario's `clues` (new
    optional field in Config/Legends, Daybreak stories have one each) instead of `hints`. Client: attributes
    OnIsland / IslandTier / IslandMult (2 s loop) feed Panels.Shop (price tags, secret stock cards, toasts);
    Talents -> Standing gets island rows ("AffinityState": unlocked islands only) with STORY / LEGEND / MINI BOSS /
    BOSS chips and a SET HOME PORT button ("AffinityHome"). Admin `affinity` "+n|-n|trusted|reset" (Dev tab Island
    Affinity (U4)) works on the island you stand on. Defend +15 / Villager -30 are in the table for U5 events.
    The 11 secret finishers of Trusted are U8. tools/test.luau section 7 runs AffinityService offline. Not checked in
    Studio yet (Studio was in another session's Play).

  * 0.1.111-remake (S2 QA): the 0.1.100 starter rowboat did not move for a new player. ShipStats.RowPower used
    min(oars, crew) and new profiles start with crew = 0 (v0.25.142: first sailors come from recruiting), so the Little
    Dinghy had MaxSpeed 0 (seen in Studio: seated at the HelmSeat, W for 5 s, Speed 0 / MaxSpeed 0 / Crew 0; with the
    Admin `crew 1` it rowed at 18 = RowMaxSpeed 12 x WorldScale). New ShipStats.Rowers(stats) = min(oars, crew + 1 when
    rowHelm): the captain rows the bench the helm sits in. RowPower and the RowMaxSpeed cap both use it.
    tools/test.luau now also checks the starter at crew 0. Not fixed (owner's call): the ship panel still shows
    SAIL - / SAIL + / FIRE and "READY - F / click water" on a boat with no sails and no guns, and W still raises
    the Sails attribute there.

  * 0.1.112-remake (owner: "a box in the Developer tab to type a player's name so every dev command goes to THAT
    player"): Settings -> Developer starts with "Target Player": a TextBox (module-level `devTarget` in Panels, kept
    while the window reopens), a Me button (clears it) and a chip per other player in the server (refilled on
    PlayerAdded/Removing). Every Dev button sends `{ cmd, value, target }` (target = box text, nil when empty).
    Server (GuildWarService): the command chain is now `runAdmin(player, data, caller)` where `player` = the resolved
    target; the `Admin` handler checks permission (Studio or CreatorId, unchanged), validates data (table, cmd string,
    target string <= 40), resolves the target (exact Name, then exact DisplayName, case-insensitive, leading "@"
    ignored, else a unique partial match; "N players match" / "Player not found: x"; profile must be loaded) and
    appends "-> DisplayName (@Name)" to the reply when the target is someone else. `WORLD_CMDS` (gw_start, gw_end,
    spawnfruit, models, hitbox, redtide, navdebug, vterrain, seaevent) ignore the target; vterrain and models use
    `caller` (they build at / show around the developer). role / toki lost their "Kind:PlayerName" value form (the
    target field covers it). A new Dev command that acts on a player just uses `player`; one that acts on the world
    goes in WORLD_CMDS. tools/ui_harness.luau now also opens Settings -> Developer.

  * 0.1.113-remake (owner: "lag even with 2 players, with 2-3 it is choppy; ping or FPS?"): measured in Studio
    (Play solo, standing at spawn, 0.1.106 baseline): server Heartbeat 54/s (dt median 18 ms), PhysicsStepTimeMs 12.0,
    DataSendKbps 18.9, client NetworkReceived 38.7 KB/s while idle, 20k moving primitives = 160 monsters (~120 welded
    voxel parts each, server-owned Humanoids), all awake although only ~10 were within 300 studs of the player.
    Client Lua was only ~1.5 ms per rendered frame (MicroProfiler); Studio's 14 FPS readings came from the background
    viewport throttle, not from our code. So: server + network, and it grows per player (every client got every
    monster's movement; StreamingEnabled is off, WorldCull hides far islands on the client).
    Fixes: (1) monster dormancy in MonsterService (`GameConfig.MobAI.Dormant` Wake 330 / Sleep 420): the 0.2 s AI loop
    measures each monster to the nearest player character; past Sleep (and `canSleep`: no target, not busy / knocked /
    climbing, not sea / serpent / static) it halts, anchors its root and drops the walk weight; dormant ones skip
    `step`. Wake = within Wake studs, or `wake(mob)` at the top of MS.Damage / MS.Provoke / MS.Knockback (re-unanchor +
    SetNetworkOwner(nil)); `MS.Wake` exported. A new service that moves monsters from afar must call MS.Wake first.
    (2) PlayerService.sync sends `partial` Profile pushes: per top-level field JSON is compared with the last push
    (`sentJson[player]`, keyed to the profile table so a load / slot switch sends the whole thing), `cleared` lists
    fields that became nil, `derived` only when it changed; quest / progress checks still run every sync. Client
    init.client Profile merges partial pushes into State.profile (the level-up banner reads the merged profile).
    After (0.1.113, same spot): Heartbeat 59.8/s (dt median 16.9), physics 5.6 ms, send 4.6 KB/s, client receive
    7.3 KB/s, 10 of 160 monsters awake; a profile push after a setting change = 329 bytes instead of 7,724.
    Not done (follow-ups): NPC pirate ships (3 x ~650 welded parts) stay in physics far from players (ShipService,
    R8 lane); the player's own ship is server-owned (steering input waits a round trip); StreamingEnabled is off
    (needs an audit of client code that expects the whole world). Not measured with 2-3 real clients (Studio MCP
    starts Play solo only).

* 0.1.114-remake (owner, after S2 QA: "hide the Sail/Fire buttons on the rowboat panel"): ShipService setAttrs sets
  model attr `HasSails` (stats.thrust > 0). Sailing.updateHud hides SAIL - / SAIL + when HasSails == false, FIRE and the
  reload bar when Cannons == 0, and renames the SAILS cell to OARS. Throttle still comes from HelmSeat.ThrottleFloat
  (W/S, the mobile thumbstick), so the rowboat rows on every device without the buttons.

  * 0.1.115-remake (S3, Plan-Origins-v2 phase O1, owner picked option A): main step E05 "The Crimson Wall" is the
    Trials of the Wild Current board. Config/Quests: E05 goal { kind = "Trials", count, level = 70 } (count is set
    from Q.Trials = the trials that are not `soon`, 5 now), Q.Trials (IronTide Boss distinct 2 of ArmadaAdmiral /
    DepthsWarden / SawtoothOverlord, StormBreaker Boss MistCommodore, LegendsOfTheSea Legends 8, SeaLordsToll SeaEvent
    5, HuntersMark Any { Bounty 3 | HardHunt 5 }, OriginsCall Origin `soon` until O6), Q.TrialById, Q.HardHuntLevel
    45, Q.TrialJobShare 0.6. QuestService: p.trials = { n, b (distinct bosses), done }; counting only while the
    board is open (main step >= E05, no prologue running), so story boss kills before E05 do not count; Legends
    read p.legend.done (all ever). QS.TrialEvent(player, kind, target, info): "Kill" + "Bounty" come from QS.Event,
    "Hunt" from ProgressService.payHunt ({ level } -> HardHunt when >= 45), "SeaEvent" from SeaEventService
    (trialWin: once per event per player since a wreck pays per crate; convoy defenders, wreck haulers, camp
    hitters, and the convoy robber). Each trial pays once (exp + job, beli, items, Banner). "Trials" is a STATE
    kind: QS.Check pays finished trials (Legends finished elsewhere; LegendService grantEnding defers a Check), sets
    E05 progress = trials passed, completes E05 at every open trial + goal.level. Push "Quest" carries `trials`
    (id, n, need, done, sub) while the board is open; Panels Quests -> Story draws the board under the NOW card.
    Admin `trials` open | pass | reset (Dev tab Trials (O1)). Numbers: 1.4M EXP of the 3.3M from Lv 50 to 70 (Lv
    50 -> ~60 on trials alone); the owner's hour target for 50 -> 70 is still open. tools/test.luau section 8.

* 0.1.116-remake (owner: "don't hide the buttons, players should get used to one ship UI; but split it up on the screen,
  it is crammed in one box"): Sailing.buildHud makes 3 panels: `ShipHUD` status card (left, name + HP + zone chip),
  `ShipHelm` (bottom centre, only while seated at the helm: SAIL - / SPEED / WIND / SAILS / SAIL +, then GUNS / reload
  bar / FIRE; phones and windows < 1100 px wide put it top centre at y 160 under the morale meter) and `ShipActions`
  (right edge column: E: DOCK, STATIONS, LAMPS, R / X / Z / C / REPAIR / HARD TURN when unlocked). HUD hides the skill
  hotbar while the humanoid sits in a HelmSeat. Same buttons on every ship: no sails (attr HasSails false) -> ROW - /
  OARS / ROW + (they set the rowing pace), no cannons -> grey "NO GUNS" + "NO CANNONS ON THIS SHIP" (replaces the
  0.1.114 hiding).

* 0.1.117-remake: the 0.1.116 helm bar sat top centre on PC: buildHud read the camera viewport before the window was
  sized. `placeHelm` now picks the spot each time the bar shows (PC: bottom centre; phone / width < 1100: top centre at
  108 px / UI.GetScale(), under the MORALE meter). Checked in Studio: bottom centre, hotbar hidden at the helm and back
  (Visible) on deck, no Output errors.

* 0.1.118-remake (S3, Plan-Legends U5, sec 4 + 5 + 9 #4): island defense events, NPCs who remember you, Echo Conch.
  Island events: Config/IslandEvents (FirstAfter 4-7 min, Every 12-18 min per island while players stand on it,
  Duration 180 s, MaxAtOnce 3, Count base 3 + 1 per extra player max 7, HpMult 1.2, ExpMult 1.5, BeliPer 120 x avg
  level, Town 2, MemoryDiscount 0.95). Kinds ShopRaid (role Shop, at the shop NPC, humanoid raiders), FarmRaid (role
  Guide, at the monster ground nearest the island middle x 0.6, beasts), DockRaid (role Shipwright, at the island's
  dock landCf, humanoid). Services/IslandEventService: raiders = the island's own spawn monsters (no boss / mini),
  def cloned with aggro = true + aggroRadius >= 26, MS.Spawn noRespawn, zone = event spot; workspace attribute
  "IslandEvent_<island>" = "id|kind|name|x|z|endsAt|note" (client Controllers/IslandEvents: beacon + tag + banner on
  your island). All down in time = every player in damageBy gets EXP + Doubloons, AffinityService Gain.Defend, Town
  +2, p.saved["<island>:<role>"] += 1 (first time: kind.gift), LegendService.Event(pl, "Defend", kind). Time up =
  MS.Kill (no loot). Remembered NPC: WorldBuilder talkTo -> IE.OnTalk (one "You again!" toast per NPC per session);
  AffinityService.PriceMult(player, island, role) = tier mult x IE.MemoryMult (Shop + Shipwright repair); the
  IslandMult attribute includes the Shop memory. SeaEventService convoy defenders also fire "Defend" "Convoy".
  Legends: trigger/goal `targets` (LegendService.Matches), new kind Defend, scenario MerchantSaved (#47, tier 2:
  2 merchant saves of Convoy / ShopRaid / DockRaid unlock, 1 more ends: title MerchantsFriend, item EchoConch, Town 5,
  2500). Affinity.SecretCommon adds EchoConch, Affinity.SecretGems { EchoConch = 400 }: ShopBuy sells it for Gems
  (PearlService.Spend allowBound) to Trusted players who do not own one; Panels Shop draws a Gems card.
  Echo Conch: Items EchoConch (key Material); Config/EchoConch (MaxLength 120, SendEvery 4, ExtraPrice 1.1,
  NoShopAfterHit 5, HideChat, Stock = food/drink potions + Bandage + Ammo_Musket). Services/EchoConchService: player
  attribute HasConch + part-built shell-with-crab "EchoConchModel" on the right shoulder (Weld "ConchWeld" so the
  client can shake it, PointLight "Glow"), refreshed on CharacterAdded + every 3 s. ConchSend { to, text }: both
  players need a conch, receiver's p.conchBlocked, TextChatService:CanUsersDirectChatAsync (Studio fallback allow),
  TextService:FilterStringAsync(PrivateChat) + GetChatForUserAsync(receiver) -> Push "ConchMsg" + FX "ConchRing".
  ConchShop { id, qty }: Stock only, CombatService.HurtAgo >= 5 s, Town Hated refused, RepService.Price(price x 1.1).
  ConchBlock { userId } toggles p.conchBlocked; ConchWho lists conch holders. Basic skill set: Classes.EchoConch
  (kind EchoConch, SkillSets adds it while the item is in the bag; Combat.CastSkill -> Controllers/EchoConch.Toggle,
  excluded from Auto Battle; SkillLook icon crabshell). Controllers/EchoConch: window Talk (list + BLOCK, name box,
  thread, SEND) / Shop (+10% prices, BUY 1/5, ammo 20/60); ConchMsg = Bell + CardChime, shell shakes (C0) + glows
  (Highlight + light), a BillboardGui bubble beside the shell in your own PlayerGui (tap = answer); others' ConchRing =
  glow + shake only. HideChat: ChatWindowConfiguration + ChatInputBarConfiguration disabled while HasConch (only for
  conch holders: owner confirmed 7 Dec; players without a conch keep the normal chat). Admin `islandevent` ShopRaid | FarmRaid | DockRaid | random | win (IE.DevWin);
  Dev tab Island Events (U5) (+ Give / Take Echo Conch via `give`). tools/test.luau section 6 (MerchantSaved) + 9;
  ui_harness opens the conch window (Talk + Shop). Not checked in Studio yet.
  * 0.1.119-remake (owner, 7 Dec): boss display names only (ids, saves, cards, gear sets unchanged):
    `ArmadaAdmiral` "Iron Armada Admiral" -> **"Don Gorrack"** (owner: he is the pirate fleet boss, not a navy admiral;
    owner picked the "Don" title himself, name is ours), its cape item "Admiral's Crimson Cape" -> "Gorrack's Crimson
    Cape"; `SawtoothOverlord` "Sawtooth Overlord" -> **"Sawtooth"**. Also the Armada Maul / Reefgnasher / Sawfin Helm
    descriptions and the Iron Tide Trial text. Fleet name "Iron Armada" kept. Plan: docs/Plan-Origins-v2.md sec 5.1.

* 0.1.120-remake (S3, Plan-Legends U6, sec 6): living monsters. Config/MobLife (Routine, Alarm, Escalate, Skirmish) +
  Services/MobLife, a plain module like MobBrain: MonsterService requires it (Life.Init(registry, MS, mobs, Brain),
  MS.Life = Life, Life.Start after SpawnIslandMobs) and calls Life.Idle in the idle branch of step (after the
  walk-speed reset; true = skip the plain wander) and Life.OnDeath in die (after Brain.OnDeath). MobBrain: OnProvoke
  calls MS.Life.Alarm before the old pack call (true = skip it); sightOf and the hearing radius x mob.drowsy.
  Routine (humanoid camp members only: mob.zone, not noRespawn / mini / veteran, shape humanoid | fishman): camp per
  zone table, built lazily: campfire (logs, stones, neon flame + PointLight) + straw dummy in workspace.CampProps
  (no collide / query), a patrol ring of PatrolPoints, seats around the fire by uid. Day: weighted pick (patrol 3,
  rest 3, train 2, chat 2) for ActFor 14-26 s; one trainer at a time (MS.Swing at the dummy); chat/rest lines as FX
  "MobTalk". Night (DayClock or Dev force): one sentry patrols, the rest sleep at their seat with mob.drowsy 0.4.
  Model attribute Routine. Alarm (camp members): the provoked one stands whistling AL.WindUp 1.8 s (knockUntil, FX
  "MobWhistle"); dead before the end = nobody comes; else up to 6 aggressive camp mates (target nil, not busy) are
  provoked one by one 1.5-3 s apart; the camp stays alarmed Hold 25 s (helpers' own OnProvoke returns early).
  Beasts and others keep the old pack call. Escalation (every zone): a "clear" = player kills at a ground equal to
  its group size (most members seen alive together; respawns are 8 s, so "all dead at once" almost never happened);
  3 clears in 10 min -> after 6 s Life.SpawnCommander: CommanderDef = base clone, "<name> Commander" / "Alpha
  <name>", Lv +3, HP x4, ATK x1.4, EXP/job x6, beli x5, card x3, mini "summon" with summon = base.id (gold ELITE
  plate, whistles 2 of its kind, never yields), + one accessory from ES.Accessories (reqLevel <= level + 5, top 3)
  at 35%, ScaleTo x1.3, noRespawn, same zone. Skirmish: per island FirstAfter 5-9 min / Every 15-25 min while
  players stand there and no IslandEventService event runs: SquadDef = the enemy faction's model (Marine ->
  MarineElite "Marine Trooper", Pirate -> ArmadaRaider "Pirate Raider") with the camp monster's level / hp / atk /
  def / exp / jobExp / beli, no drops / card, aggro false; 3 +1 per extra player (max 6) spawn StartOut 35 studs
  outside the camp, home = camp center (clash leash), zone = a new table (not allies of the camp); MobBrain.FoeStep
  does the fighting. Published on the same attribute as U5 (`IslandEvent_<island>`, kind "Skirmish", ids from
  100001; IE.StartEvent refuses an island with a skirmish). Ends when a side is gone or after 240 s (more alive
  wins, tie = camp); squad leftovers MS.Vanish; helpers of the winner (per-death damageBy tally) get the EXP of every
  fallen fighter + RepService.Add winner +3. Client Controllers/MobLife: MobTalk bubbles, MobWhistle (red bubble,
  MobAlert + high Bell), "z Z z" over Routine sleep models within 110 studs; IslandEvents color + banner for
  Skirmish. Admin `moblife` day | night | clock | commander | skirmish (Dev tab Living Monsters (U6)). No sit / sleep
  clips yet (they stand by the fire). tools/test.luau section 10. Not checked in Studio yet.
  * 0.1.121-remake (O9, Plan-Origins-v2 sec 3.3, owner ref 7 Dec): sail emblems are 32 x 32 (`Config/SailArt`
    Size 32 / Len 1024; old 16 x 16 strings still read: `Norm` scales 2x, `Index` / `At` read either size).
    `SailArt.Rects` = greedy merged rectangles (runs per row stacked downward) for SurfaceGuis and the editor.
    New default Pirate Jolly Roger = black field, round cartoon skull (cranium a bit wider at the top, two big round
    sockets with a 1 px glint, small point-up nose, upper teeth out of the face + 2 rows of 5), crossed bones with
    two-lobe knobs at the 4 corners, black outline; generic (no hat / scarf / scar). Marine anchor + star redrawn.
    Templates (Pirate, Bandana, Swords, Crossbones, Star) live in `SailArt.Templates`. The rows between the
    GENERATED markers come from `tools/sailart.luau` (shapes + 8-neighbour outlines -> rows; renders
    docs/screenshots/sailart_sheet.png at 12 / 3 / 1.5 px per pixel on sail cream): edit shapes there, re-run.
    SailCloth: emblem from `SailArt.Norm(ship SailArt)` (a blank one = default), drawn with Rects, and the sail is
    rebuilt when the ship's SailArt attribute changes. Crew flags: `GuildService` g.flag (+ flagBy / flagAt; index
    entries carry flag = true), `SetCrewFlag` { art } (leader only, SailArt.ValidNew = 1024 chars of 0-9a-f, 5 s
    rate limit, blank = remove), `GS.ShipFlag(model, player)` sets ship attrs SailArt (crew flag unless the player
    is a Marine) + Crew (crew name); ShipService calls it after Faction when a player ship sets out; join / leave /
    kick / SetFaction / a new flag refresh the ships at sea (`GS.RefreshShips`). `CrewFlag` { id } returns another
    crew's flag, `ReportCrewFlag` { id } (once per player per crew per server, 10 s) appends to the guild store key
    "flagreports" (last 50) + warn. Admin `clearflag` (value = crew name / id, else the target's crew) and
    `flagreports` (Dev tab Crew Flags (O9)). Client `UI/CrewFlag.lua`: Crew window tab Flag (Panels.Guild args.tab):
    1024-cell grid (see-through = sail-cream checker), paint by InputBegan on the canvas + UserInputService
    InputChanged / InputEnded (mouse and touch; gaps between drag samples filled; IgnoreGuiInset-aware cell
    mapping), Pencil / Fill (4-way flood) / Eraser / Mirror, palette swatches (X = see-through), template tiles,
    Save / Undo all / Clear beside a live sail preview (SailView); the draft survives tab switches. Join a Crew rows
    with a flag get a Flag button (CF.ViewWindow: preview + Report). ShipBars shows "~ crew ~" under the HP bar in
    the side's colour (attr Crew). Island pirate flags (Kit.Flag) keep the white ball: the new emblem there needs a
    WORLD_VERSION bump (lane S6). tools/test.luau section 11; ui_harness opens Guild tab crew + flag. Not checked in
    Studio yet.

* 0.1.122-remake (S2 QA of 0.1.121 in Studio): (1) `UI/CrewFlag` cellAt no longer adds GuiService:GetGuiInset():
  measured in Studio, InputObject.Position (400) and the canvas AbsolutePosition (173, drawn at screen 231) share one
  space even inside the IgnoreGuiInset ScreenGui; the inset only matters for camera rays (ViewportPointToRay).
  Strokes landed 58 px below the cursor. (2) GuildService.ShipFlag writes the crew name to ship attr `CrewName`
  (ShipBars reads + listens to it): "Crew" is the deckhand count that ShipService setAttrs rewrites every update, so
  the plate showed "~ 0 ~" / nothing. Everything else on the 0.1.121 checklist passed (see progress.md row).
  * 0.1.123-remake (U7 Legends, docs/Plan-Legends.md sec 7): living NPCs. `Config/NpcTalk` + `Services/NpcTalkService`
    + client `Controllers/NpcTalk`. Offers: every Tick (1 s) each player vs the NPCs within Range 16 (WorldBuilder
    `WB.NPCs()`): the first `T.Offers` entry whose roles + `when` fit (`NT.Check(offer, ctx)`, pure: hpBelow,
    rarityAtLeast = Rarity rank of the equipped weapon, bountyAtLeast, shipBelow = own ship within 250 studs,
    levelAtMost, noHealItems, once = p.npcTalk.once[id]) and is not resting (per-offer cooldown + Gap 25 s) is pushed
    as "NpcOffer" { model, id, text, button?, seconds } (bubble + card; NpcOfferTake / NpcOfferSkip). Take re-checks
    pending + distance + `when` before paying. Offers: Patch (Shop/Tavern, HP < 35%: 2 Roast Shank at half price),
    Freebie (lv <= 12, no heal food, once: 3 Meat on the Bone), MasterTouch (Blacksmith, Epic+ weapon: pay 1,500 +
    3 Steel Ore -> p.npcTalk.touch {uid, untilT, bonus 0.12}; InventoryService Refine adds
    `NpcTalkService.RefineBonus(player, entry)` and uses it up), Wanted (Marine/Guide, bounty >= 5000: warning only),
    Hull (Shipwright, own ship < 60%: Ship.Patch 50% for 1.5 Beli/HP). No fishing in the game, so no fisherman.
    Rumors: WorldBuilder.talkTo -> `NT.OnTalk(player, entry)`: Tavern / Shop / Informant say `NT.Rumor()` (push
    "NpcSay": bubble + toast, 30 s per player): last boss / mini boss kill within 1 h (`NT.NoteKill` from
    MobLife.OnDeath, top = the biggest hitter), a living Veteran with victims (`VeteranService.List()`), a World First
    holder (`WorldFirstService.View()`), else a quiet line; LegendService's Scenario hints (Guide / Tavern) unchanged.
    Informant: `placeInformants` at Start puts one MF.NPC("Informant") per island next to its Tavern, else its Shop
    (first free side among right / left / back-right / back-left at Offset 10 with ground within 1.6 of the anchor's
    feet and no wall between), parented next to the anchor and registered with the new `WB.AddNPC(m)` (same entry +
    Talk prompt as baked NPCs; nothing baked, no WORLD_VERSION bump). Window = push "InformantView" (InfoChart = Beli
    400 x island level^0.6 -> a Silver dig, InfoDecode = uses 1 TreasureMap item -> a Golden dig, InfoHint {clear} =
    `LegendService.NextHint(LS.StateOf(p), island, clear)` for 600 Beli / 15 Gems, said as a bubble). One dig per player:
    p.npcTalk.dig {island,x,y,z,tier} from `NT.DigSpot` (raycast on World/Handmade, Normal.Y > 0.8, SpotMaterials,
    above y 3, 45+ studs from every NPC), mirrored to player attr TreasureDig "x|y|z|tier|island". Client draws a red
    X + 80-stud neon pillar + always-on-top "X 120m" marker + a hold Dig prompt (1.5 s); TreasureDig (server: within
    DigRange + 4) pays Chests.Tiers[tier] at the island level x1.3 (chestPct talents + OriginService.RewardMult like
    chests, never a TreasureMap back), FX "TreasureUp" (chest rises, dirt burst, ChestOpen + Coin), QuestService
    "Treasure" event. Gestures: `Controllers/NpcLife` GESTURES by Role (Blacksmith hammer, Shop wipe, Tavern polish,
    Guide/Marine spyglass sweep, Shipwright rope haul, Informant arms crossed + glances, Trader coin count, SwordMaster
    hands low behind, Dungeon juggle), 7 s on / 3 s off per NPC (seeded), blended with st.gk, off while facing a talker,
    the old wave on top (waves only when the gesture is mostly off). Block posing like breath/wave (NPCs have no rig).
    Admin `npctalk` "offer <id>" | "dig [tier]" | "rumor" | "informant" | "reset" (Dev tab Living NPCs (U7)).
    tools/test.luau section 12; ui_harness opens the Informant (no dig / with dig). Not checked in Studio yet.
  * 0.1.124-remake (S2 QA note on 0.1.121): `ReportCrewFlag` refuses your own crew's flag ("That is your own crew's
    flag"); CF.ViewWindow hides Report when the flag is your crew's.
  * 0.1.125-remake (owner: trails follow each weapon's real swing, basic + skills, layered): `Shared/Modules/SwingPlan`
    (pure, Lune-tested) reads a clip: striking limb = limb group that turns most in the 0.15 s before `strike`; a
    weapon type in Plan.HAND_WEAPON (Sword/Hammer/StormBaton right hand, DualSword/TriSword both) always wins over a
    bare hand (blade = true), feet stay feet, Shoes turns a hand pick into the foot; clip `trailLimbs` overrides
    (handstand spins), `trail = false` = none (Sling_Shoot, Skill_Cast/Bless/PowerUp, Bounce buffs). Windows = the
    CUTS: key segments of that limb (+ torso, rotation deltas wrapped like the Animator's short-way blend) as fast as
    the reference cut (the segment holding `strike`) and same direction (cos >= 0.25) chained to it, plus separate
    repeats (cos >= 0.75, speed >= 0.5: flurries / gatling / twin cuts); +0.05 s follow-through. `wave` = clip.wave
    or the weapon's combo finisher. `Controllers/SwingTrails` rewritten: polls track.TimePosition each RenderStepped
    (hitstop / speed / crossfade safe), blade anchors from the GVWeapon model in that hand (bounding-box long axis,
    far end = tip), a guessed DRAWN line until the drawn weapon replicates (first swing), then re-anchors. Layers:
    white core (45..100% of the blade), colored slash (15..110%), haze (-5..122%), px sparks; trails are parented to
    their attachments now (they piled up on the limb before). Color = the weapon's own: blade spec most colorful of
    wrap/guard/pommel/edge(glow)/blade, else the model's most colorful sizeable part, glowified (s 0.35..0.85, v>=0.95,
    gray steel -> cool steel). Arc flash when a cut ends: tip samples Catmull-Rom smoothed, camera-facing Beam chain
    on Terrain attachments, crescent width profile, white core + colored rim, quad-out fade 0.24 s (0.32 big).
    Strike glint at the tip. Ground wave at strike when plan.wave or a heavy Skill FX arrived for that char (sk.heavy,
    kind AoE, fx Smash/Explosion/Tornado, mult >= 2.5; consumed by the next strike): raycast under the tip, flat
    ring in the weapon color + white ring, 12 dust puffs rolling out in the ground's color, Voxels.Blocks.
    VFX.weaponFX: fixed-angle VFX.Slash crescents removed for Sword/DualSword/Shoes (+ TriSword hand blade; the
    phantom blade keeps its violet cut), Hammer/Baton finisher rings removed (the ground wave replaces them).
    AnimClips: HeavyFor per weapon (Sword_Slash, Dual_Cross, Hammer_Smash, Baton_Slam4, Cook_AxeKick, else
    Brawler_Hook), Weapons.Sword Dash/Ranged = Sword_Thrust/Sword_Slash, Hammer Dash/Ranged = Hammer_Sweep, Baton
    AoE/Dash = Baton_Slam4/Baton_Swing2 (server skillStrike uses the same lookup), IronVerdict anim Hammer_Smash.
    Key fixes: Baton_Rise3 (right arm -30 -> 160 = 190 deg blended BACKWARDS over the head) and Blaze_Twister (198)
    got a pass key (per-key `ease = "Linear"`, new in AnimBuild) + `preview = true` until re-uploaded; strikes moved
    onto keys: Baton_Twirl 0.14, Cook_Tempest 0.22, Slick_Spin 0.2, Bounce_PumpUp 0.48. `tools/swing_audit.luau`
    prints every weapon's combo + skill clips with limb / windows / wave and fails on a bare-hand trail while a
    weapon is held, a finisher without a wave, a strike off a key, or a > 180 deg turn between keys.
    Checked: swing_audit, tools/build.sh, ui_harness. Not checked in Studio (a Play was running).
  * 0.1.127-remake (O8 coast batteries, Plan-Origins-v2 sec 3.2, owner 7 Dec): `Config/CoastBatteries` (forts: island,
    owner Marine/Pirate, gun type Dome/Salvage, gun spots in ISLAND-LOCAL RAW coords like World/OriginIslands, +Z = the
    front toward Daybreak; `C.WorldXZ` = WorldBuilder.placeIsland's scale + yaw; `C.Level` = the pure hostility rule)
    + `Services/CoastBatteryService` (registry after SeaEventService) spawns the guns at runtime in
    workspace.CoastBatteries 3 s after start (ground by raycast on World/Handmade, EnvProps skipped; deck = max(ground,
    sea+4) + lift; base column down to sea-8), NOT baked, no WORLD_VERSION bump. Models: tag CoastBattery, attrs
    Owner/Island/RestYaw/Gun/Dead, ObjectValue Target, sub-model "Turret" (CanCollide off, WorldPivot = deck, barrels
    along -Z), Flag/FlagMark parts. Levels: 0 Friendly (tier >= 1 or ship attr Faction == owner) = BatterySalute FX
    (flag dip) + toast, 1 Neutral = Target only, 2 Unfriendly (Neutral with score <= -10, or Neutral under the
    fort's enemy flag Factions.Enemy) = one warning shell C.WarnAhead past the bow (no damage, "TURN BACK!" to the
    crew, again after WarnAgain s) + real fire inside CloseZone 150 off the shore, 3 Hostile/Hated = fire inside
    FireZone 400 off the shore; "off the shore" = flat distance to the island center - island.radius. Only player
    ships, not test sails, bow within 55 deg of the center (or inside InnerZone 60 = the harbor). Shells: lead x0.8 +
    scatter, slow lob (ShellSpeed 95), Telegraph circle (dodge, sea) + reliable `BatteryShell` FX (Net.ReliableFX),
    hit = deck footprint within SplashRadius/2 -> ShipService.DamageShip(damage + pct x maxHp). Guns have HP: player
    cannonballs via ShipService impact() -> CB.CannonHit, melee via CombatService Swing -> CB.MeleeHit; any hit =
    aggro (CB.Raise: that owner's guns fire at you AggroSeconds, any standing); destroyed = turret flies off, base
    darkens + Smoke, every hitter RepService.Add {owner = -12}, rebuild after 600 s; untouched 120 s = full HP.
    O7 hook: reads `R.WelcomeService.Grudge(player, islandId)` 0..4 when it exists (4 = fire; S3 lane), or
    `CB.SetGrudgeSource(fn)`; `CB.Hostility(player, owner, islandId,
    shipFaction)`. Client `Controllers/CoastBatteries`: turrets within 900 studs turn toward Target (1.6 rad/s,
    PivotTo), recoil on BatteryShell, muzzle flash + smoke + Cannon sound + VFX.Projectile arc, flag tween on
    BatterySalute. Admin `coastbattery` "Friendly|Neutral|Unfriendly|Hostile" (in-memory override for every fort,
    no save change) | "real" | "status" | "rebuild" | "sail:<IslandId>" (relaunch the active ship ~330 raw studs off
    the front, bow in); Dev tab "Coast Batteries: test (O8)". Left for lane S6: the real harbor wall / sea gate /
    signal tower of Bastion Rock and the Rumhold chain across the bay + watchtower (move the gun spots in the config
    when O2 grows the island). tools/test.luau section 13; the gun models were built offline in Lune (all 10 face
    the sea). Not checked in Studio yet (the Studio was in another lane's playtest).
  * 0.1.126-remake island flags (b8fe443, shares the number with O8; the note was left out of that commit): owner:
    island pirate flags fly the new skull, each group its own mark. `SailArt.Island` { Bandits, Confetti, Shackles,
    MarineFlag, Pirate } = { name, art (no field: the cloth shows), cloth }, drawn by tools/sailart.luau.
    `World/FlagDress.Run(world)` (WorldBuilder, both return paths, pcall) finds Kit.Flag emblem flags in the baked
    World (Fabric cloth 5:3.2 + the white cube the voxel pass made of the ball), destroys the cube and tags the cloth
    "IslandFlag" with Emblem: blue cloth = MarineFlag, else by island folder (Daybreak Bandits, Marmalade Confetti,
    ShackleReef Shackles), else Pirate. No WORLD_VERSION bump. SailCloth draws the emblem on both faces (SurfaceGui
    GVFlagEmblem). Offline: 5 flags found on the baked map. Not checked in Studio yet.
    Pitfall (b8fe443 wiped O8): worktrees share refs/remotes, so another session's fetch can move origin/remake
    between your rebase and a `git reset --soft origin/remake`; the commit then carries an old tree and reverts
    others' work. Also `reset --soft` keeps the OLD index: `git add` everything before committing.

  * 0.1.128-remake (owner answered every cutscene question, Plan-OriginCutscenes 1.1 / 2.4 / 2.5): C0 revision.
    `docs/storyboards/shots.json` shots carry `pace` ("twos" = characters on 2s, camera always on 1s), `ones`
    ([[from,to]] frame ranges where characters go on 1s) and `impact` (impact-frame numbers): C1 reads these.
    Outlaw re-rendered: the prison ship is a MARINE ship (storyboard.py ship opts `emblem = "Marine"` parses
    Config/SailArt.lua and paints the real emblem on each sail, `flag = "marine"`, `flag_torn`), Marine jailer,
    the hero breaks out and punches the jailer (shot 4), warm lantern light in shots 2/4, poster `seal = "marine"`.
    Relic Seeker rewritten (8 shots): rubbing + notebook, Professor Quill points, raid takes every book, robbers
    in black against the moon, Quill saves only the hero's notebook. In game: NPC "Sage Quill" -> "Professor Quill"
    (ModelFactory NPC_LOOK + voxelHat kind "professor": round gold glasses, white moustache + short beard, grey
    sides, quill behind the ear, satchel, spyglass; NOT a wizard), Q.Guide.InkwellIsle + PR1-PR3 dialog rewritten
    for the stolen archive. NPCs live in the baked World and WORLD_VERSION was NOT bumped (lane S6 only): the owner
    must reopen the rebuilt place to see the new NPC. `tools/export_char.luau ... npc "Name"` dumps any ModelFactory
    NPC for render_parts.py. storyboard.py: actor `extra_pose` was ignored before (read `pose_extra`), now both work.
  * 0.1.129-remake (owner: "plan and build" the world-ruler roles, docs/Plan-Council.md): `Config/Council` (names,
    seat colors, cooldowns, event + grant whitelists, Forbidden titles), `Services/CouncilService` (one Net action
    `Council` { op = state | mask | announce | event | grant | seat | info }, role checked on the server every call:
    "sovereign" = Council.SovereignId, or any seat-less player in Studio; "elder" = seat in the server cache). Seats in
    the global DataStore `GV_Council_r1` (+_studio) key "seats" (UpdateAsync; loaded at start + every 60 s + on the
    MessagingService topic), log key "log" capped at 200 (memLog fallback when the store is out of reach). Own state
    goes only to its owner (Push "Council"), so seats stay secret until robed. Unmask = reliable FX `SovereignRise`
    (Controllers/Council -> `Atmos.SetEclipse` rise/hold/fall + Bell / ThunderCrack + banner) + Announce, at most one
    ceremony per `Sovereign.ceremonyGap` (600 s). Looks are server-built (replicate): ParticleEmitters + PointLight in
    the HumanoidRootPart and the `CouncilCrown` voxel model welded 1 stud above the (Voxel)Head; every piece carries
    attr CouncilLook. Titles: `Sovereign` + `Elder_<seat>` (hidden, never owned) shown via `TitleService.SetAttributes`
    override (`CouncilService.TitleOverride`) + attr `TitleColor` (TitleStyle.Apply 3rd arg; nameplate rises to 3.7
    when the crown is on). Events: IslandEventService.StartEvent (island you stand on, else the busiest),
    SeaEventService.Begin (new `SE.Current`), `BossService.CallNow` (a fallen boss, random) + `Boss.IsAlive`,
    Red Tide (ruler only). Elder limits: announce 1/300 s (TextService broadcast filter), event 1/1800 s and none of
    raid / sea event / Red Tide / council boss may be running, title grant 1/15 s from GrantTitles only. Cooldowns are
    per server (memory). `GW.FindPlayer` exported for targets. UI: Settings -> Council (Panels.councilTab), Developer ->
    Elder Council (seat chips with holders, Grant / Revoke via the Target Player box, log). UI.Announce takes a color.
    tools/test.luau council section (5 unique seats with hidden Legendary titles, whitelist excludes Developer /
    Sovereign / Elder_* / FourTempests / SevenPrivateers, IP terms); ui_harness opens Settings cat Council.
    Crimson Wall Ward (owner add-on, Plan-Council sec 7): `Shared/Modules/WallWard.Check(pos)` = y > minHeight and
    within faceMargin of the middle wall (x = WorldShape.West, crest / inside rock included) or Backflow Peak's face
    (dist to Peak - MountR), not within canalWidth/2 + canalMargin of the Peak -> Mouth canal; the world-edge walls do
    not count. `Services/WallWardService` ticks every 0.5 s: skips seated (ships), downed, 3 s after spawn, unmasked
    Sovereign / robed Elders; reliable FX `WallWard` phase charge (spark 10 studs into the wall, 24 up) -> after 0.6 s
    re-checks, then phase blast (Controllers/Council: black core Beam + violet-red lightning rim, smoke + spark burst,
    ring, ChargeUp/FruitHum hum, ThunderCrack + Explosion, UI.Notice "The Wall does not permit you.") +
    CombatService.DamagePlayer 40% max HP capped at HP-1 + Push Knock (power 150, out of the wall) + Push Stun 1.2 s;
    4 s cooldown. Numbers in Config/Council WallWard. Admin `wallward` top | face (Dev tab Wall Ward). No map change.
    The gate (`gateOffsetX`) is not built yet: add it as an exception in WallWard.Check when lane S6 builds it.
    Not checked in Studio yet (a playtest was running).
  * 0.1.130-remake (S2 QA on 0.1.123): the treasure X's red strokes were buried. NpcTalkService.setDig stores the spot
    with math.floor (grass top 15.25 -> y 15) and Controllers/NpcTalk drew the strokes at y + 0.08, so they sat 0.1 to
    1 stud under the ground (seen in Studio twice: stroke tops 15.155 / 7.15 under grass 15.25 / 7.25). showX now
    snaps the strokes onto the real top with a short ray (from y + 2.5 down 4, excluding characters and the X model,
    so no tree canopy), retried every Heartbeat tick (0.3 s) until it hits while WorldCull still has the ground
    stashed. Pillar, prompt and the server's dig range check are unchanged.
  * 0.1.131-remake (O7, docs/Plan-Origins-v2.md sec 3.1, owner 7 Dec): outsider welcome. `Config/Welcome` +
    `Services/WelcomeService` + client `Controllers/Welcome`. Tick 0.5 s per player: standing on land (FloorMaterial not
    Air / Water, no SeatPart) on ShackleReef (Rumhold) or BastionRock starts a visit; after Delay 3 s an outsider
    (`WS.IsOutsider(p, RepTier_<faction>, island)`: p.origin ~= the island's Origin and tier < FriendlyTier 1) meets a
    gang sized by `W.Gangs[grudge]`. The first tick after joining only records where you stand (no welcome on spawn);
    off the island LeaveAfter 12 s ends the visit (and disbands an unfinished gang). Gang mobs = MonsterService.Spawn
    with `WS.GangDef(look, name, level, role)`: a clone of the look monster (id/style/drops kept, faction via
    Factions.Of[look]) with the numbers of `WS.StatsFor(level)` (strongest ordinary humanoid at or under the player's
    level), aggro off (only provoked at that player), no zone (no respawn), opts.noRep (MonsterService.die skips
    RepService.OnKill), opts.onYield, opts.welcome = player, model attr WelcomeOf. Leader x2.2 HP x1.15 ATK x1.2 scale,
    gunners attackRange 30. Grudge 3+: VeteranService.Promote(leader, nil, false). Grudge >= Hunt 4: island fighters of
    that faction within HuntRadius 220 are provoked too, and O8 reads `WelcomeService.Grudge(player, islandId)`
    (sent to the O8 session). Leader dead -> MonsterService.Brain.Surrender on every member left (new `MS.Brain`) +
    push "WelcomeChoice" (floating ROB / RELEASE BillboardGui over one member, Active, in PlayerGui). Answer =
    WelcomeChoice request or any member's own yield prompt (`MS.Yield(mob, player, rob, quiet)`: opts.onYield answers
    for the gang; quiet = no per-monster Brain.Deed). ROB: each member's MS.Yield rob (loot + EXP) + purse
    PurseLevel 25 x level x gang size, RepService.Add {faction -6, Town -2}, grudge +1 (max 4). RELEASE: faction +2,
    a held grudge -1 (the apology). Grudge saved p.welcome[island] = { lv, at }, `WS.LevelOf(rec, now)` fades 1 per
    DecayDays x GameConfig.DayNight.CycleMinutes of os.time; player attrs Grudge_<island>. While a grudge is held the
    "WelcomeStart" push carries a ransom price (RansomPerLevel 400 x grudge x max(1, level / 5)); WelcomeRansom pays
    it, clears the grudge and the gang walks off (Brain.Leave). Client reuses the U7 offer card (`NpcTalk.Card` /
    `NpcTalk.CloseCard`, d.onYes) for the ransom and `NpcTalk.Bubble` for the leader's line. Admin `welcome`
    "start" | "grudge <0-4>" | "leader" | "end" (Dev tab Outsider Welcome (O7)). No full apology quest yet (RELEASE +
    ransom instead); Rumhold itself (O2) is not built, so the old Shackle Reef hosts it. tools/test.luau section 14.
    Not checked in Studio yet.
    Fix in the same version (owner: "a monkey shows up and hits too"): the cause was MobBrain.OnDeath. When a mini boss
    (def.mini) died, EVERY thinking monster within Morale.LeaderRadius 150 lost LeaderDied morale and, if idle, was
    provoked at the killer, whatever its species or faction (so Daybreak's ForestMonkeys charged after a nearby mini
    fell). Now only the chief's kin react: same group (zone / id), same faction, or (a beast chief) unaligned beasts of
    the same style.shape. Checked the other calls: OnProvoke pack call = allies() (same zone / id, aggro only), MobLife
    Alarm = same zone, B.Noise = other groups only turn and look ("?", fight only if aggro by def), IslandEvent /
    Skirmish / welcome gangs spawn their own fighters, welcome grudge 4 provokes only that island's faction monsters.

  * 0.1.132-remake (owner: "make the NPC pirate ships fly each group's flag"): NPC pirate ships fly their gang's mark.
    `Config/NPCShips.Gangs` maps route island id -> a `SailArt.Island` id (Daybreak Bandits, Marmalade Confetti,
    Honeyslope NightCats, Barracuda Armada, Mikan Sawtooth); ShipService `gangAt(pos, segment)` picks the gang of
    route island seg or seg + 1 at random (event ships: seg = SeaZones.Segment(pos)), `FreeChance` 0.2 = a free pirate
    under the plain Jolly Roger (also stretches with no gang: past Epilogue). The ship gets attrs Emblem (gang id),
    SailColor (`SailArt.Island[g].sail` hex) and CrewName (gang name, shown by ShipBars), and its nameplate swaps
    "Pirate" for `ship` ("Night Cat Brigantine"). SailCloth.emblemOf reads Emblem after a custom SailArt. New marks in
    tools/sailart.luau: NightCats (gold slit cat eyes, whiskers, 3 claw gouges on the cranium), Armada (riveted iron
    helmet, crossed iron cannons), Sawtooth (pink coral crown with a pearl, crossed sawfish blades; no shark imagery:
    Islands-Concept IP note for Mikan). FlagDress BY_ISLAND also knows the 3 new gangs (those islands have no Kit.Flag
    emblem flags yet). tools/test.luau section 11 checks Gangs. Not checked in Studio yet.
  * 0.1.133-remake (owner: shots went through walls, only flew at a locked target, felt short, all on one straight
    line): every basic-attack shot is a real projectile. `Config/Projectiles` = profiles { speed, gravity, range, lob,
    angle, hitRadius }: Musket (Slingshot-line items whose NAME has musket/pistol/gun/rifle, `Projectiles.Kind`) 230 /
    14 / 90, Sling 125 / 62 / 66, Powder (MedKit) 62 / 110 / 34 lobbed at 48 deg, Mob 120 / 30 / 120. `WeaponInfo.Range`
    for Slingshot / MedKit now comes from it; `WeaponInfo.ShotOf(p)` = the equipped weapon's profile (ClientRange
    uses it). `Shared/Modules/Ballistics` (pure, Lune-checked: every profile lands < 0.1 stud from an in-range aim):
    Pos/Vel, Solve (flat = keep speed, LOW angle onto the aim, out of reach = straight along the aim; lob = keep the
    angle (raised for high aims) and solve the speed, capped), Trace (1/30 s steps, wall raycast per segment, bodies
    sampled every 1.5 studs up to the wall, first hit wins). `Services/Shots` (plain module): Aim (client point,
    finite, pulled in to MaxAim 600), BodyAim, Origin (root + MuzzleUp 1.5), Fire: Include raycast on Terrain /
    World / Handmade / VoxelTerrainTest / Ships, passes through non-collide or near-invisible parts, skips the ship
    you stand on (rails never block your own crew). CombatService Attack: shooting weapons accept `data.aim` (target
    optional), bodies = the locked target + inRadiusTargets(range + 12); a wall hit on an NPC hull counts as hitting
    the ship; damage only if a body was hit, at strike + flight; BasicAttack FX carries o / vel / g / t / hit / wall
    (SHOT_FLIGHT removed). MonsterService.Swing(mob, toPos, onStrike, delay, targetModel): ranged shots leave 0.3 s
    in toward the target's body THEN, onStrike only on a body hit after the flight; new FX `MobShot` (the MobAttack
    FX no longer draws a projectile). MobBrain foe fights pass f.model. Client: `Combat.ManualAttack` with a shooting
    weapon always sends Attack { aim (ScreenPointToRay of the click, else mouse / screen centre), target = picked };
    VFX `flyShot` follows the server path (hand offset fades out over the flight) and `shotEnd` puffs on walls in the
    wall's colour / fizzles out of range. Auto Battle still aims at the target's body. Not checked in Studio yet.
  * 0.1.134-remake (S2 QA, found while Studio-testing the 0.1.126 island flags with a scripted camera): WorldCull
    flip-flopped the island under the character whenever the camera was far from it. The per-frame check shows a
    hidden zone at once when the root (or cam.Focus) is within 120 studs, but the 1 s pass hid zones by cam.Focus
    distance only, so Bastion Rock was hidden and re-shown every second (Output: dozens of "BastionRock out of view:
    3923 parts stashed"). Cutscenes (C0), fly-overs and spectating move the camera like that. The 1 s pass now never
    hides a zone whose edge is within 120 studs of the character's root. Nothing else changed.

  * 0.1.135-remake (owner, 8 Dec): Professor Quill gets a GREEN AFRO (Looks hair "Afro", hair1 4CB84A, hair2 1E5A28 =
    the dark-green flecks) instead of the bald crown with grey sides; the professor kit no longer adds grey side/back
    hair, and the quill now sticks out of the afro (right side) instead of hiding behind the ear. Storyboard cast
    `professor` uses the new storyboard.py hair_style "afro" (voxel ball, face open, hair2 flecks); Relic Seeker shots
    3/5/7 and professor_quill.png re-rendered. Baked World NPC: reopen the rebuilt place to see it (no WORLD_VERSION bump).
  * 0.1.136-remake (owner 7 Dec: "safe zones everywhere; normal islands and the sea should have none, it is about
    turning PvP on or off"): PvP ON / OFF replaces the NPC safe bubbles (`GameConfig.PvPOpen.SafeRadius` 45 around any
    NPC is GONE; `WorldBuilder.NearAnyNPC` is no longer read by PvP). `Services/PvPService` keeps per player:
    settings.pvp (saved; nil = PvPOpen.Default false), offAt (ON -> OFF lands OffDelay 20 s after the later of the
    request and the last PvP damage; `PvP.NoteDamage(attacker, victim)` from CombatService.DamagePlayer (info.killer)
    and ShipService.DamageShip (player-owned ship hit by a player) pushes a running countdown back), protectUntil
    (RespawnProtect 10 s on every CharacterAdded, cleared by any attack request via Net.AfterHandle: Attack / Swing /
    CastSkill / Sling / ChannelStart / StairsStart / FireCannons / FireSpecial, or by dealing PvP damage) and
    outlawUntil (`PvP.MarkOutlaw(player[, s])`, ForceOutlaw 600 s: sinking a Town convoy in OnShipSunk, ROB in
    WelcomeService.Choose). Forced ON (`PvP.ForcedReason`): bounty >= ForceBounty (test: <= Bounties.MinBounty, so a
    WANTED target is always huntable), `GuildWarService.InWarZone` (new: war active + GuildId + inside a fort),
    outlaw, and `PvP.AddForceRule(name, fn)` rules (registered: "Grudge" = standing on a Config/Welcome island whose
    WelcomeService.Grudge >= W.Hunt). Safe (`PvP.SafeReason`): respawn protection, `PvPOpen.SafeZones` (only the
    Daybreak plaza, raw radius 42 x WorldScale = 63 studs around the turned `town` offset = world (-90, 0)), and the
    Origin home islands while `PvP.TutorialSource(player)` returns true (hook, default false: the tutorial is not
    built). Player attrs: PvPWant, PvPOn (effective ON, incl. countdown / forced), PvPForced, PvPSafe, PvPOffAt and
    PvPProtectEnd (server time, workspace:GetServerTimeNow), PvPOk = ON and not safe (CanFight + client targeting +
    Shields read it). Request `SetPvP { on = bool }` (0.5 s): ON instant, OFF starts the countdown; asking ON during the
    countdown cancels it. Ships: `PvP.ShipsHostile` = both captains PvPOk (+ PvPMinLevel 20 kept, party excluded);
    the old "Marine vs Pirate always" rule is gone. NPC ships / coast batteries / sea beasts never go through it.
    Client: HUD PvP slot (makeSlot on the main row, LayoutOrder -2, left of Race/Dash; red when ON, sweep + seconds
    while counting down, label ON / OFF / FORCED / SAFE, tooltip says why), Hotkeys action "PvP" = L (test.luau checks
    every default key is unique), Titles nameplate red crossed-swords badge (`Icons.dual_swords`) while PvPOn, Shields
    = the safe shield now means PvP OFF or protected. Checked: test.luau, ui_harness desktop + phone, selene, an
    offline Lune sim of PvPService with a fake clock (15 checks). NOT checked in Studio (S2 had the playtest).
   0.1.137-remake (O2, lane S6, owner 7 Dec "start O2 now", docs/Plan-Origins-v2.md sec 3): the Outlaw home island
   grew into the pirate haven **Rumhold**. Config/Islands ShackleReef keeps its id (saves, quests, Welcome, batteries)
   with name "Rumhold" / subtitle "Pirate Haven", radius 150 -> 260, x 1250 -> 1180 raw (edge ~240 studs from the east
   world wall, WorldShape.East 2400; gaps to Smuggler's Hollow / Inkwell Isle stay > 370 raw), palette greener, mob
   areas moved to the new wreck (HulkJailer (-24,-176), HulkWarden (4,-184)), Palm Grove (150,-40). NEW island field
   `bay = { angle, width (rad), depth (x r) }`: Shared/Modules/IslandOutline.Radius cuts a round-bottomed bay into the
   coast (after the dock / harbor keep), Beach is zeroed round the bay + its headlands (cliffs) with a sand strip at its
   head, `O.InBay(island, a)`; the server terrain (VoxelBase shape / onLand), ctx.free and the client's far silhouettes
   (WorldCull) all follow it. WorldBuilder.placeChests pulls the shore Wooden chests onto the land on bay islands only.
   Layout (World/OriginIslands shackleReef, raw local, +Z = the bay facing Daybreak): bay head ~z 130, mouth ~z 230
   (half-width ~115); headlands = L.Tiers (+-140, 194) r 44 h 15 + cap r 25 h 10 on the sea side (palms + bushes put
   by hand: Tiers reserve their area from greenery); chief's rise (16, 28) r 26 h 10 + Kit.Stairs down toward the
   square. Town: plank square (0, 99) with a well, benches, WANTED post; quay (0, 130) over the water with the RUMHOLD
   gate arch + flag, bollards, a captured long gun aimed out of the bay; `oldShip` x3 (stepped hull blocks, stern
   castle optional, stub masts, furled + torn sails; bows out to sea) lashed with gangplanks + ropes (decks at
   GROUND +0.1 / -0.2 / +0.35 so nothing is coplanar); `stiltHouse` x4 (plank deck on non-colliding posts so VoxelBase
   does not make low pads, Kit.House on top); red paper lanterns (`redLantern`, Neon + PointLight tagged TownLight on
   every other one, `lanternLine` sags between masts / posts); `watchtower` on the west headland; `boomChain` across
   the mouth at z 232 (non-colliding links, wooden floats, rock posts). Flags: `emblemFlag` builds the pole + cloth and
   TAGS it IslandFlag with Emblem itself ("Pirate" in town, "Shackles" at the runaways' camp), so FlagDress skips them
   (no white cube); the hulk's torn sail is a blue IslandFlag with Emblem "MarineFlag". Tip: the Marine prison hulk
   (white hull, blue stripe, barnacle band, barred cells) at (-30, -222) on its side, foremast on the sand, chains;
   `reef` = coral mounds (decor Slate, mostly just under the surface) + rock stacks as plain parts (EnvPart rocks in
   the sea get dropped to the floor by VoxelBase). Camp + Rattle Jack (Guide = the Outlaw spawn, OriginService
   SpawnCFrame) at (16, -102) facing the town, Trader (-14, -104), sand trail to the square with lantern posts.
   NPC spots: Tavern "Drowned Lantern Barkeep" (hollow tavern, recruits), Blacksmith "Rogue Smith" (open forge with
   coals + Fire), new roles `BlackMarket` "Black Market" (hollow shop), `Fence` "The Fence" (stilt house porch),
   `PirateChief` "Chief Harrow Vane" (Lift = the rise). Talking to the new roles: Config/NpcTalk `T.Haven[role]`
   lines through NpcTalkService.OnTalk (OpenUI ignores unknown panels); shops, prices by Pirates standing, entry rules =
   O3 (lane S3). No safe zones added. Config/CoastBatteries Rumhold guns moved: cliffs (+-110, 212), wrecks (+-56, 256)
   in the bay mouth, east cliff (236, -70), reef (-64, -268). VoxelBase ShackleReef peak 35 -> 46. WORLD_VERSION 63.
   Renders (Blender, tools/blender/render_island.py ONLY=rumhold after island_local.py x 1770 z 630 yaw -1.9127):
   docs/screenshots/rumhold_bay.jpg, rumhold_town.jpg, rumhold_wreck.jpg. Checked: tools/build.sh (tests + bake),
   selene. NOT checked in Studio.

  * 0.1.138-remake (owner, after S2's Studio look at the 0.1.126 flags + an owner reference for Sawtooth): three marks
    redrawn in tools/sailart.luau. Bandits: fan-shaped hatchet blades at the BOTTOM corners, handles hidden behind
    the skull (round or pointed heads, even bare handles, at the top corners beside the cranium read as ears/horns:
    tried all three). Shackles: skull dy -3, a straight chain low across the foot (oval link / side bar), snapped
    wide in the middle with gold sparks, open cuffs at the ends (the old sagging chain hugged the jaw = a moustache;
    an arch over the skull read as a hood). Sawtooth: owner sent the Arlong Pirates' flag (One Piece) as "this
    feel": kept only the feel (no skull, full white crossbones, one bold orange tribal swirl on black) and drew a
    curling wave with triangular saw teeth on its crest instead of a shark (IP rule + Mikan note). Sail/cloth
    1A1A1E. Not checked in Studio yet.
   0.1.139-remake (Sea Beasts v2, docs/Plan-SeaBeasts.md, owner 7 Dec: "like the Bay Serpent boss, but much harder";
   2 complete bosses beat 4 shallow ones): the Doldrums no longer spawn a placeholder Leviathan every 4 s
   (ShipService.updateSeaKings + ship.seaKings + GameConfig.CalmBelt.SeaKing* removed). calmBeltTick ->
   `SeaBeastService.CalmTick(ship)`: a player ship SeaBeasts.Encounter.Delay (10) s in the Doldrums with no beast and no
   cooldown -> ONE boss (weighted roster, tier Doldrums) rises SpawnDist + radius away; cooldown KillCooldown 300 /
   FleeCooldown 120 per ship, MaxServer 4, FollowOut 30 s out of the zone, GiveUp 20 s with no target (dive = gone,
   MonsterService.Forget, no rewards). Despawn -> SeaBeastService.ShipGone.
   Server (Services/SeaBeastService): the model is ONE invisible root Part "HumanoidRootPart" (0.85 x head size, the
   hitbox) + a PlatformStand Humanoid (EvaluateStateMachine off), AlignPosition / AlignOrientation (OneAttachment) at
   10 Hz like the Bay Serpent's seaInit; MonsterService.Spawn(opts.model, def = clone x tier hp/atk, static,
   noRespawn, canDamage (rising/fight only), onDamage, onDeath). NEW MonsterService.Damage hook `opts.onDamage(mob,
   amount, player, kind) -> amount` (before the floor): Exposed x SB.ExposedMult, lure x weakMult + counters for
   Crush breakFree / Lure stagger / Swallow escape. Body = SerpentChain with the species spec x scale; BodyPts (5 Hz)
   include the client's neck curl (lift = rise * max(0, 1 - d / (8*scale + rise*0.75))^1.4) so the raised neck is
   hittable; BodyRadius = spec radius. Moves set expiring overrides (hold {pos|fn, untilT, vel}, yGoal, face, pitch)
   and use a moveId token (cancel() bumps it): Bite (line, lunge at 220 studs/s, Exposed), Coil (circle on the ship's
   near side), Roar (r 150 round the head, airborne players = DODGED, else Stun push), Crush (laps the ship, slowUntil),
   Swallow (circle on the ship; still inside at strike -> ship.beastHold, gnaw ticks, escape / fail; ships with radius >
   maxRadius x scale x WorldScale get a chomp), Lure (LureCharge 0..1, players facing the lure (root LookVector) get
   stunned), Gulp (ship.beastPull toward the mouth), Wave (Knock push power 120 + ship.beastPush), Barrage (staggered
   circles). Ship damage = ship.maxHp x move.ship x phase ship mult. Phases from SB.PhaseAt at 60 / 30 %: Phase attr,
   BeastFX Enrage, interval x speed. ShipService.stepShip: beastHold (vel toward the jaws, speed 0), beastPull,
   beastPush (x SCALE, fading) before the World bounds block.
   Client (Controllers/BeastBody): builds head + segments + tail from Assets.SeaBeasts/<Id>_<Piece> (AssetService
   target Beast_<Id>_<Piece>, size = max(vox) x voxel) or a block fallback named by zone, Look.Prune + Look.Paint from
   LookSeed, repaint on Phase; per frame BulkMoveTo of every part (rel CFrames from the piece pivot; Jaw_* parts turn
   round JawHinge by Jaw x jawOpen); slither + travelling humps + neck curl + Coil arc; Highlight = hit flash (HP drop),
   Exposed gold pulse, enrage red; lure PointLight grows with LureCharge; Dead / model gone = sinks + fades 4 s.
   BeastFX (Net.ReliableFX) moves: Coil, Roar, Wave, Gulp, LureFlash (screen flash, strong when the camera faces it),
   LureBreak, Enrage, Exposed, Rise. Parts carry SerpentOf = MobUid (Combat.mobModel).
   Config: SeaBeasts Moves numbers (Crush tele 3 + breakFree 0.01 + exposed 2.5, Swallow gnaw replaces interrupt, Wave
   knock 120, Roar radius 150 so it reaches the ship it circles), SB.Counter (one line per move; tests require it).
   Dev tab "Sea Beasts" + Admin `seabeast` (WORLD_CMDS): gallery (display state, harmless, dives after 120 s) |
   <Species> | random [:shiny|:albino|:sea2|:sea3] | phase2 | phase3 | exposed | move:<Move> | clear.
   Zone banner "NO WIND! SEA BEASTS!", Doldrums toast reworded. Meshes (6 GLBs in assets/models3d, 7.2 MB) are NOT
   uploaded yet (Studio MCP refused the worktree folder; needs the owner's approval or ROBLOX_API_KEY):
   `python3 tools/upload_models.py assets/models3d src/shared/Config/Models.lua --only Beast_Bramblejaw_Head,...`.
   Checked: selene, tools/test.luau (new sea beast block: vox markers, kits, counters, phases, look determinism, size),
   an offline Lune smoke run of every move on both species with mocked services (scratch, not in the repo),
   tools/build.sh. NOT checked in Studio (another session's playtest held it).
  * 0.1.140-remake (U8 batch 1, docs/Plan-Legends.md sec 1.4, owner "start U8"): 11 more Unique Scenarios for Conch
    Bay (#6 RecruitCantShoot, #7 WolfKennel, #8 EnsignLedger, #9 AxeArmRematch), Marmalade (#10 LionWontPerform,
    #11 ClownWithoutPaint, #12 ConfettiEncore) and Honeyslope (#14 CatNeverSleeps, #15 NannyClove, #16 HypnoPendulum,
    #17 SilentClawGlove) in Config/Legends (20 stories now), 13 Special titles in Config/Titles, 11 spots placed on the
    islands' own spawn / mini / boss offsets (Config/Islands, same layout numbers). New condition filters, Kill only:
    `weapon` (WeaponInfo.TypeOf at the kill, a name or a list), `within` (seconds from your first hit), `noPotion` /
    `noSkill` (no successful UseItem / CastSkill since your first hit: LegendService watches them with Net.AfterHandle),
    `gap` (monster level - your baseLevel). MonsterService passes `since` (mob.fightAt[player], set on the first damage,
    cleared wherever mob.hurt is) + `level` in the Kill info. New goal kind `Deliver` (steps only): items handed over
    when you walk into the goal's spot (an Arrive) or talk to its NPC role on its island; short = a toast listing what
    is missing (LS.DeliverGoals, tryDeliver before Apply). Rowan's compass also points at Deliver spots. Catalog changes
    from the plan text: beasts never yield (MobBrain humanoidLike), so the wolf / lion stories feed them (Deliver meat)
    instead of sparing; Ensign's stealth room = his post after dark; no new skills / items as rewards (Backstab, the
    pendulum and the clown mask are not built: titles, boss weapons and materials instead). #13 Trapeze (parkour to the
    Big Top roof) is left for a later batch: Arrive has no height yet and the roof height needs a Studio look.
    tools/test.luau section 15 (filters, Deliver, every batch story unlocks from its trigger, the Axe-Arm rematch timer);
    section 6's compass-lead count now follows the catalog. Not checked in Studio.
  * 0.1.141-remake (UI cleanup phase 1, owner 7 Dec: "make the whole UI look good and easy to read; drop Auto Upgrade
   from Stats"): design rules now live at the top of the UIKit theme block. Palette = navy + gold: Panel/PanelTop/
   PanelDeep navy, Inset 22,27,46 (grid cells), InsetHover, Card, Line 78,90,140 (thin lines inside windows),
   Focus 255,212,92 (selection), TextBody 197,203,227, TextMeta 134,143,180 (small muted meta), TextReq 255,226,140
   (requirement; Red when not met), Positive green, Info blue (core numbers), Secondary 52,62,104 (calm buttons).
   Borders: `UI.Stroke(x, T.Edge, n)` = 1 px Line at 0.45 inside a window (`UI.InWindow`: a `Win_` ancestor or the
   `UIWin` attribute), a 2 px-max dark edge on the HUD; colored strokes stay as asked; every new UIStroke on a text
   object sets ApplyStrokeMode Border (Contextual outlines the TEXT: the slot selection frame was invisible).
   Bevels inside windows are faint. Text: `UI.Styles` + `UI.Label(parent, text, style)` (Title / Heading / Label /
   Body / Meta / Number / Positive), `UI.Divider`, `UI.Highlight` (numbers in gold). Body font stays Builder Sans
   (rendered against Fredoka: no better, missing glyphs); readability = size + color + hierarchy.
   Buttons: variants `primary` (green, one per group), `gold`, `secondary` (slate, flat; T.Grey maps to it), `danger`
   (dark fill, red text, turns red on hover; Sell / Reset), `ghost`; `UI.Button(parent, text, "primary", ...)` or
   `UI.SetButtonColor(btn, variant)`; the edge is a darker shade of the fill (no black outline).
   Grids: `UI.ItemSlot(parent, def, opts)` = label-free cell (icon + badges only: +refine top-left, xN bottom-right,
   green E top-right, 3 px rarity edge at the bottom, thin rarity rim, gold frame when selected via `UI.SlotSelect`);
   the name lives in the tooltip (`shortTip`) and the details pane. Bag details pane grouped: big white name, rarity
   + kind in the rarity color, core numbers (ATK/MATK/DEF blue, attributes green), requirement yellow/red, description
   with highlighted numbers, divider, meta (card slots, value) small and muted; Equip/Use = primary, Unequip/Cards =
   secondary, Sell = danger. "ITEM STATUS BUFFS" became a "Total stats" button with a popover (`TotalStats`).
   Bag statue: gear slots are ItemSlots without labels, "drag to turn" text gone, slim title button.
   Stats: Auto upgrade toggle removed; foot = Apply (primary) + Clear while a plan is pending, else a calm hint.
   Server: `PS.AUTO_STATS_RETIRED`; `PS.AutoStats` clears `settings.autoStats` (old saves) and does nothing;
   SetAutoSettings drops an `autoStats` field. Windows: navy gradient, thin gold trim, fixed-width title plaque,
   fewer sparkles; Tooltip / Toast / Confirm restyled (Confirm yes = primary, no = secondary). `UI.RarityStyle`
   calmer (tint 0.24/0.07, rim 1.5 px half see-through below Epic, softer aura, sheen from Epic up).
   HUD: thin edges on glass panels, currency pills without bevel, the Menu/Backpack/Party/Quests tabs share one navy
   look with a 3 px color strip, vitals bars navy, hotbar: active skill set = gold frame on gold-tinted navy (was a
   gold fill + 4 px white ring), skill / potion / dash slots tinted instead of bright fills. Quest tracker: thin edge,
   no bevel. Fix: the party strip no longer shows as an empty box when the party has no other member.
   Skills/Stats/Talents page tabs: open page gold, others secondary (unspent points in red text).
   Tools: `tools/ui_render.luau` (Lune + headless Edge/Chrome, no node needed: `lune run tools/ui_render.luau
   build/ui [bg] [shot]`; browser from GV_BROWSER), harness applies PixelUI before each snapshot and dumps grid
   cellScale; `Inventory` totals snapshot. Before/after: docs/screenshots/ui-cleanup/ (pc-*/phone-*, hud,
   inventory-detail, stats). Checked: tools/test.luau, UI harness PC + phone (no runtime errors), selene 0 errors.
   NOT checked in Studio. Phase 2 (every other window) follows in later versions.

   0.1.142-remake (Sea Beasts mesh upload, after 0.1.139): the 6 pieces were uploaded through the Studio MCP
   (open_cloud_invoke POST /assets/v1/assets, creator user 1527424396; the owner approved the worktree folder
   assets/models3d in Assistant Settings -> MCP Permissions) and written into Config/Models.lua by hand (sorted, the
   same format as upload_models.py): Beast_Bramblejaw_Head/Seg/Tail, Beast_Lanternmaw_Head/Seg/Tail. AssetService
   loads them into Assets.SeaBeasts/<Id>_<Piece>, and BeastBody uses them instead of the block fallback.
   Pitfall: sea_beasts.py builds the Seg and Tail in the same Blender scene as the Head, so their objects are named
   "Base.001" / "Pat_Bands.002". BeastLook.core now drops a trailing ".00n" before and after the "__n" chunk suffix
   (test.luau checks it); otherwise those parts went untinted and every pattern stayed. Checked: selene,
   tools/build.sh. NOT checked in Studio.
  * 0.1.143-remake (owner: "the yellow quest arrow points back and forth / the wrong way; add a quest icon at the
    destination that disappears when you get close"). `Controllers/QuestPath` only. Arrow causes: (1) the aim was the
    first route point > 10 studs from your feet searched from the route START, and the route starts where you stood
    when it was computed (async path, 0.6 s throttle): after > 10 studs of walking the match was BEHIND you. Now you
    are projected onto the route (nearest point in a window round the last one, whole route if > OFF_ROUTE 9 off) and
    the arrow aims LOOKAHEAD 10 studs further along it. (2) Quest.lua refreshTracker resets questTarget to the island
    spawn spot on every progress push and QuestPath moved it back to the nearest mob 0.5 s later; the nearest mob also
    swapped between two at similar range. Now one mob is LOCKED (switch only when another is < 60% of the distance
    and 20 studs nearer, or it died) and questTarget is put back on it every frame. (3) Re-path every 6 studs could
    pick the other way round an obstacle: now only when the target moved > 12, you left the route, or every REFRESH
    5 s ("refresh" mode keeps the old route unless the new one is 15 studs shorter). (4) Spawn / boss targets carry
    Y = 8, under voxel island ground: the path goal is snapped to the ground (raycast from 150 above). Water cost 20.
    Heading eases (TURN 7/s, 3 deg dead zone), snaps only when the arrow reappears. Destination marker: pixel map pin
    (14 rows, runs merged into frames, gold + dark outline + highlight) with the `scroll` icon and an "Nm" distance,
    BillboardGui AlwaysOnTop over the locked mob's bounding-box top + 2.5, else 7 studs above the ground / NPC under
    the target; bobs; fades out inside MARK_NEAR 28 and back in past MARK_FAR 40 (manual transparency, no CanvasGroup);
    follows navGuide; stays while sailing. Not checked in Studio (Studio was busy with another playtest).
  * 0.1.144-remake = CR1 CREW ORDERS (docs/Plan-CrewOrders.md, owner 7 Dec: "manage the crew: guard the ship or follow
    me, plus whatever else fits"). Owner answer (7 Dec): an UNGUARDED parked ship CAN be sunk (NPC pirates, forts, sea
    beasts; players only through PvP.CanFight). Nothing in ShipService ever shielded an empty ship (npcThink targets any
    hostile ship within 340, DamageShip has no empty-ship rule), so that stays the rule; CR1 adds the ALERT: DamageShip
    -> NEW `RS.ShipHit(ship, dmg)`: captain not aboard -> Notify "Your ship is under attack! N sailors guarding it /
    Nobody guards it" once per Crew.AlertEvery 20 s, once more "Your ship is sinking! Hull x%" under Crew.AlertLow
    0.35; the Sailors window shows a red "Nobody guards your ship!" line (CrewStatus guards / aboard / hull).
    Other unanswered questions took the defaults: window "Sailors" (never "Crew" = the
    guild on G), follow cap 4. KEY: L went to PvP in 0.1.136, so the Sailors key is
    `;` (Semicolon, right of L; Hotkeys action "Sailors", rebindable): tap = window, hold 0.25 s = command wheel.
    SAVE: p.recruits[i].order = follow | guard | hold | rest (+ holdAt = {x,y,z} for hold), .stance = aggressive |
    defensive | passive. RecruitService normalize(p) (every tick, CrewStatus, Aboard): missing order -> the first
    Crew.Follow recruits follow, the rest guard (= the old behaviour: first 4 walked, everyone stood on the ship);
    more than Crew.Follow followers -> extras guard; hold without holdAt -> re-assigned; stance default defensive.
    Recruits.Record still strips order / stance (a signed Contract starts from the defaults).
    ABOARD (who counts): RS.Aboard(player, withFollowers) = Guard Ship + (followers when they board with the captain),
    standing only (RS.Standing). Ship.Launch uses Aboard(player, true) for Bonus speed (fixed at launch, as before),
    reloadMult, morale crewN / cooks and the figures; RecruitService syncDeck every 0.2 s tick compares a seed
    signature (ship.crewSig) and calls NEW `Ship.SetRecruits(ship, list)` (rebuilds the "Recruits" figures, sets
    ship.recruitsAboard, recomputes reloadMult). crewTick (Carpenter patch / Cook heal) reads ship.recruitsAboard. So:
    captain ashore = only Guard Ship sailors stand on the docked ship (followers are no longer doubled on deck); Hold
    and Rest sailors never give ship bonuses; a knocked-out one leaves the deck until back up. addRecruits tags each
    figure `CrewSeed`.
    ORDERS: follow = the old followTick (land units in `followers`, formation FORM extended to 10 spots); hold = a
    land unit whose home is holdAt (+ ring offset per hold sailor), fights inside Crew.HoldRadius of it, its model
    exists while the captain is within Crew.HoldKeep (else it "holds" logically, nothing spawned); guard = a deck unit
    (`deck[player][seed]` = the welded ship figure; never PivotTo it: hurtCrew skips the knockdown pivot for f.guard);
    rest = nothing spawned, Down cleared, heals Crew.RestRegen of max HP a second.
    STANCES (crewFoe): focus target (CrewCommand attack) first for every stance; passive = nothing (also no PvP
    grudge); defensive = mob.target == captain or mob.crewTaunt == this sailor (= the old rule); aggressive also
    aggro monsters (def.aggro) and monsters the captain has damaged (mob.damageBy[captain]); a Hold sailor on
    defensive also takes aggro monsters that are fighting someone inside its radius. Passive + Hold: hurt in the last
    Crew.PassiveFlee s -> runs to the captain's formation spot. Island critters (no def.aggro) are only fought when
    they attack the captain (defensive) or when the captain hits them (aggressive): passive never fights.
    DECK GUARDS (deckTick): boarders = monsters within ship radius + 3 and 14 studs of deck height (not mob.sea), and
    players on the deck who are not the captain's party and PvP.CanFight(captain, them) (PvP off = nobody). Each
    standing, non-passive deck figure hits the nearest boarder within Crew.GuardReach every Crew.AttackEvery (FX
    "CrewShot" from the post -> RecruitLife VFX.Projectile; damage like the land crew; players via GuardService +
    CombatService.DamagePlayer, killer = captain); taunted boarders swing back (mobStrikes). Gunners on Guard Ship
    while the captain is NOT aboard: every Crew.GuardFireEvery s NEW `Ship.GuardFire(ship, gunners, GuardRange,
    GuardSpread, GuardDamage)` = volley(player nil: no Gunner Mastery, no reload) at the nearest hostile NPC ship
    (hostile() = RepTier < 1), else cannonballs at a sea king of this ship / a mob.sea whose target is the captain
    (MS.Damage credited to the captain). Never at players' ships (player-vs-player ship fights stay the captains').
    PvP: RS.HitInArc and RS.HealCrew now loop land + deck units (eachUnit); RS.Provoke also when only deck units exist.
    NET (captain only, validated): "CrewStatus" {} -> { cap, ship, list = { seed, name, race, prof, stars, skill,
    order, stance, hp, max, down, where, model? } } (0.4 s); "CrewOrder" { seed, order, pos? } (follow refused past
    the cap; hold: pos = Vector3 within Crew.HoldRange of the captain with ground under it, else 6 studs in front);
    "CrewStance" { seed, stance }; "CrewCommand" { cmd = attack | fallback | hold | standdown | helpup, target?, pos? }:
    attack = focus[player] = the picked monster (Instance -> MS.FromInstance, within 2 x FightRadius) or the nearest
    monster fighting / hit by the captain, or a player character -> grudge for FocusTime (PvP.CanFight); fallback =
    every land unit runs to the formation for FallBackTime, focus + grudge cleared; standdown = everyone passive for
    StandDownTime; helpup = for HelpTime the nearest standing land sailor walks to each knocked-out one and stands it
    up after HelpHold s next to it (Crew.ReviveHp); hold = every follower becomes Hold Here at the spot.
    GameConfig.Crew + HoldRange 60, HoldRadius 26, HoldKeep 700, PassiveFlee 6, RestRegen 0.12, FocusTime 12,
    FallBackTime 6, StandDownTime 30, HelpTime 20, HelpHold 2.5, GuardReach 18, GuardFireEvery 4, GuardRange 260,
    GuardSpread 40, GuardDamage 0.6, AlertEvery 20, AlertLow 0.35.
    CLIENT: `UI/CrewPanel.lua` (Panels.Sailors = CrewPanel.Open; UIKit only): a card per sailor (portrait = clone of
    the follower model when it walks with you, else the job IconChip; stars + tier; job / race / skill / effect; UI.Bar
    HP; where; ORDER row Follow / Guard Ship / Hold Here / Rest and STANCE row, lit = current, tooltips), live refresh
    every 1.5 s (CrewStatus; only bars + where change unless orders / portraits changed). MENU entry "Sailors" in
    HUD (not a main tile, no it[4]: the key is bound by CrewOrders, not HUD) = the 12th and last free slot of the M
    menu wheel (MenuWheel has 6 inner + 6 outer slots: a 13th item needs a new ring). `Controllers/CrewOrders.lua`
    (started from RecruitLife.Start, so init.client.lua is untouched): Hotkeys.On / OnRelease "Sailors" -> tap opens
    the window, hold opens UI/Wheel (Attack / Fall Back / Hold Here / Stand Down / Help Up); Attack sends State.target
    or Combat.PickMob under the cursor, Hold sends the cursor's world hit (else the server uses in front of you).
    Phones: a SAILORS button on the left edge (y 46%) when you have recruits and no window is open, tap = window,
    hold + drag = wheel (Wheel touch mode). UI harness: panel_Sailors (fake CrewStatus) + crew_wheel snapshots.
    tools/test.luau: crew orders block (config numbers, modules present; the hotkey-collision check covers `;`).
    Checked: selene, tools/build.sh (all data checks), UI harness PC + phone (no runtime errors). NOT checked in
    Studio (live play: guard stays aboard when you go ashore, passive follower ignores monkeys, wheel feel).
  * 0.1.145-remake (S7 Origin cutscenes C1, docs/Plan-OriginCutscenes.md sec 1 / 1.1 / 4): `Controllers/Cutscene` +
    `Config/Cutscenes` (Castaway, 7 shots = the approved C0 storyboard: frames at 24 FPS, anchors in the island layout
    frame like tools/blender/storyboard.py: world = (x, z) + Ry(yaw) * (anchor * scale + offset), `abs` = y from the
    anchor's ground (sea shots: SeaLevel), `snap` = ground under the point, `on = "ship"` = the prop's own frame).
    Everything is client-only in workspace.Cutscene: hero = clone of YOUR character (scripts / billboards stripped,
    root anchored, EvaluateStateMachine off, own Animator), NPCs = clone of the tagged NPC (the real one hidden with
    LocalTransparencyModifier + its billboards off; stand-in = hero clone when it did not stream in), props built from
    Parts (merchant ship with a hinged main-mast top that cracks + falls: breakAt/breakTo; wave, pendant, lantern
    welded to a hand, gull = Assets.Pets.Gull_1, debris). Pacing: camera keys eased on ones; actors/props use
    poseFrame = floor(f/2)*2 except `ones` ranges; clip tracks play at speed 0 with TimePosition set by hand;
    `impact` frames freeze 2 frames + ColorCorrection B/W + camera shake. Env per shot: Atmos.SetClock, new
    `Atmos.HoldStorm(k)` (Weather keeps calling SetStorm every frame; SetStorm now takes max(k, hold)), rain emitter
    over the camera, lightning = Atmos.Flash + a neon bolt + white flash; under water = Controllers/Underwater (it
    reacts to the camera under SeaLevel, so the cutscene sets nothing). UI: letterbox, Fredoka One subtitles with the
    speaker colour (def.whoColor), title card + line (held 2.2 s after the last frame), SKIP = hold 1 s (button,
    Space / Esc / Enter / gamepad B). HUD ScreenGuis + PlayerList/Chat/Emotes + PlayerModule controls off,
    State.bossIntroUntil mutes the music; all restored in a pcall-protected cleanup.
    Trigger: OriginService.Apply sets `d.seenIntro = false`; PlayerService sets player attr `IntroOrigin` on load
    while it is false; Cutscene.Start waits for Menu.IsOpen false + Voxelized, plays, then Net `IntroSeen` (sets
    p.seenIntro = true, clears the attr). Origins without data (C2) keep the flag so they get theirs later.
    Replays: Quests -> Legends -> Memories (Watch) and Dev -> Cutscenes. New R15 clips in AnimClips (preview = true,
    Studio-only until uploaded): Cut_GripRail, Cut_Thrown, Cut_Sink, Cut_SwimReach, Cut_Prone (actor laid flat with
    rot -90 + lift), Cut_LeanLook, Cut_OfferHand; Loco_Walk for Rowan's walk-in.
    Checked: build.sh (ALL CHECKS PASSED), UI harness (no runtime errors). NOT checked in Studio yet.
  * 0.1.146-remake (U8 batch 2, owner "Yes, batch 2"): 12 more Unique Scenarios (32 now) for Barracuda (#18
    StarvedLastMeal, #19 ChefSecretRecipe, #20 GunnerMisfire, #21 AdmiralSecondFleet), Mikan (#22 OrangeGroveDebt, #23
    GrannyRindMap, #24 BrawlerOfTheDeep, #25 OverlordSaw) and Epilogue (#26 MistWalker, #27 BountyHunterCode, #28
    CommodoreSeastone, #29 HarborMasterLedger); 12 Special titles (Unbound is Mythic); 10 spots on the islands' spawn /
    boss offsets + Epilogue's bell tower (0, 0). New Kill filter `fruit = true` (killInfo sets info.fruit from p.fruit).
    IslandEventService now reports the island with "Defend" ({ island = islandId }), so a Defend condition can ask for
    one island (Chef's Secret Recipe, Harbor Master's Ledger). Talk works as a trigger with `night` (Granny Rind's map).
    Two stories hand out a TreasureMap (decoded by the U7 Informant). Plan changes: underwater fights are not tracked,
    so Brawler of the Deep is fists / feet only; the ship's HP in the Admiral fight is not tracked, so his second fleet
    = save 2 convoys (SeaEventService Defend); the Chef's permanent buff and the harbor master's private dock are not
    built (dishes / coin / titles instead). test.luau section 15 now unlocks every U8 story generically (Order 10..n)
    and checks the fruit / island / night-Talk filters. Not checked in Studio.
  * 0.1.147-remake (O3, lane S6, owner 7 Dec "start O3 now" + "if we're doing the pirate island's shops, the Marine
    island needs one too", docs/Plan-Origins-v2.md sec 3): `Config/FactionShops` = faction shops on the two Origin home
    islands. BlackMarket (Rumhold) = ItemDB.Shop minus `drop` (SeastoneBracer) + `extra` (PowderBomb, PowderKeg,
    CaptainsLog), per-item `mult` (Gunpowder 0.8); Commissary (Bastion Rock, NEW building + NPC "Navy Quartermaster"
    east of the main path at raw (60, 66)) = ItemDB.Shop + SeastoneShackle + CaptainsLog, cheaper Ammo_Musket /
    Bandage / RepairKit / PatchPlanks. Price = def.price x mult x TierMult[standing with the shop's faction]
    (Honored 0.85 .. Hostile 1.25, Hated = nil = refused); the Town ShopMult and Island Affinity do NOT apply there.
    Server `FactionBuy` {shop, id, qty} (NearNPC(shop role) on that island), `FenceSell` {uid, qty}: Fence.goods only,
    rate by Pirates tier (0.6 .. 0.85, town = 0.5). Rule (tested): no Fence good is in any shop stock / General Store /
    Affinity secret list, else buy-low / fence-high money. Rogue Smith = Blacksmith on ShackleReef: Refine / Enchant
    Doubloons x SmithMult 1.1 (server: NearNPC's npc.island; client Panels.Refine(opts.island)). WorldBuilder.talkTo:
    on a HAVEN island (ShackleReef = Pirate, BastionRock = Marine) the faction's tier replaces the Town tier for the
    REFUSE roles + BlackMarket / Fence / Commissary (Town-Hated players are served in Rumhold); the General Store's
    Town-Hated refusal now points to the Black Market. ZONE_ROLES rings: BlackMarket red, Fence gold, Commissary blue
    (WORLD_VERSION 64). Bombs: Items `bomb = { radius, mult, reach, fuse, burn }`, UseItem lobs at the closest monster
    within reach (else 14 ahead), `PowderBomb` FX (arc + Explosion), after the fuse `Combat.Blast(player, pos, radius,
    mult, burn)` = Element hitTarget on every monster in radius (+ knock, burn dot, Provoke). Monsters only, no PvP.
    Client: panelForRole BlackMarket / Commissary -> Panels.FactionShop (args.panel = shop id), Fence -> Panels.Fence;
    FactionBuy counts as the quest "Buy" action. Grenade powers for players beyond these two items, and Tavern pirate
    crews (Ideal Freedom / Gold) are NOT done. tools/test.luau "faction shops" + ui_harness opens all four panels. Not
    checked in Studio.
  * 0.1.148-remake S1 sounds: RewardRare 98440557573280, RewardLegend 85862087922369, ShipCreakLoop
    115455886821345 (overrides the ProSoundEffects id), FruitSonarLoop 109967976338509 in Sounds.lua (S.X.id block) +
    assets/sfx/uploaded.json, uploaded through Studio MCP open_cloud_invoke (assetType Audio) after the quota reset.
    Still open: Narr_Fruit* (regenerate with the milder DEEPEN first; FruitAlert keeps the TTS line while the ids are
    empty) and own SliceCut / HammerThud / CannonBlast: both need ElevenLabs, whose MCP did not connect here.
  * 0.1.149-remake (S2 QA, Studio run of 0.1.125-0.1.137): `Controllers/Sailing` clamps the ship HP shown on the
    ship panel at 0 (flood ticks drive the `HP` attribute below 0 while the hull sinks: "-38 / 1,550").
    `CoastBatteryService.Admin` "sail:<IslandId>" launches 300 WORLD studs past the shore (shore = raw radius through
    C.WorldXZ, then out along center -> shore): the old `raw radius + 330` went through Islands.Scale too and, after
    Rumhold grew (0.1.137), put the test ship 508+ studs from every gun (Salvage range 460) so nothing fired.
    Checked offline in Studio (nearest gun 317 Rumhold / 340 Bastion Rock); the new spot itself not launched in Play.
  * 0.1.150-remake (UI cleanup phase 2, every other window; phase 1 = 0.1.141): `UI.SetButtonColor` maps the legacy
   loud colors inside windows (`inWindow(btn)`): T.Green -> primary, T.Orange -> gold, T.Red -> danger (dark, red
   text, red on hover: Leave / Kick / Abandon / Release / Close Stall / unaffordable BUY ...); HUD buttons keep their
   color (the mobile attack button stays red). The danger hover is hooked on every UI.Button (attribute-guarded).
   `UI.TabBar`: the open tab is always the gold variant (each window had its own loud color); Store tabs too.
   Store cards: the category color tints a navy card (vivid sky-blue / teal fills gone), 1.5 px rim, selected =
   Focus 3 px; Gems pill = Inset with a thin gem-blue rim. NPC Shop: one primary per card (BUY green), the bulk
   buy (x10 / x99) is secondary (`buys` entries carry their variant for the afford recolor). Settings (dark menu):
   `UI.Dark` palette retinted navy (was neutral grey), so it matches every window. Before/after:
   docs/screenshots/ui-cleanup/ (pc-/phone- shop, pearlshop, quests, settings, guild-crew, skills, refine).
   Checked: tools/test.luau, UI harness PC + phone (no runtime errors), selene 0 errors. NOT checked in Studio.
  * 0.1.151-remake (U8 batch 3, owner "Yes batch 3"): 15 more Unique Scenarios (47 now) for the Origin islands and
    Whetstone: Bastion Rock (#30 InstructorDrill, #31 GullThiefRing, #32 DesertersLetter), Smuggler's Hollow (#33
    WharfKingDebt, #34 RatTunnels, #35 OldGaffBottle), Shackle Reef (#36 Jailbreak, #37 WardensKeys, #38
    PrisonerKnows), Inkwell Isle (#39 InkKingTomb, #40 GraveRobberRegret, #41 DiggerDeepestHole), Whetstone (#42
    RoninHundredDuels, #43 BladeChoseYou, #44 IronreedRival); 17 Special titles; 9 spots (BastionRock SupplySheds /
    CliffPines / AcademyGate, SmugglersHollow BackWharf / Scrub, ShackleReef Wreck at the 0.1.129 hulk (-24, -176),
    InkwellIsle OldRuins / InkWoods, Whetstone Glade). Data only, no engine change: uses the batch 1-2 filters
    (within, flawless, noPotion, night, resetOn Die), Deliver to a spot (GullThiefRing) and to a Guide (OldGaffBottle,
    parts from four islands), Arrive on three islands in one step (PrisonerKnows), Talk to the SwordMaster role at
    night (IronreedRival). Plan changes: stealth is not tracked (night / flawless instead); new skills as rewards are
    not built (titles, Sword_Master / Sword_Grand, materials, TreasureMap instead). GraveRobberRegret "keep" sets the
    GraveCursed flag (nothing reads it yet). test.luau section 15's generic loop covers them. Not checked in Studio.
  * 0.1.152-remake (CR1 Studio check of 0.1.144, in the owner's Studio on 0.1.145 / 0.1.149): hired 5 sailors at the
    Daybreak + Marmalade taverns (Admin `crew` reset the bunk count between hires, set back to 5 after), then checked
    the window (`;` tap), orders, stances, the follow cap of 4 ("Only 4 sailors can follow you..."), bad payloads (all
    refused), the hold-to-open command wheel (release on Hold Here = followers hold), saves across a rejoin, and on
    a ship launched at the Daybreak dock: followers + guards board with the captain; captain ashore = the 2 guards
    stay on deck, followers come ashore; Admin shiphurt -> "Your ship is under attack! 2 sailors guarding it" once
    (the 2nd hit inside AlertEvery stays quiet); guards set to Rest -> deck empties and the window turns red ("Nobody
    guards your ship! ... Ship hull 77%"). Fixed: (1) `RecruitLife` stepped a follower only within RANGE of the
    camera measured from its LAST spot, so one left behind by a teleport / fast travel never caught up (stuck on
    Daybreak while the captain stood on Marmalade): followers now always step. (2) `RecruitService.status` read the
    land unit of a sailor just ordered to Guard / Rest ("Following you" until the next follow tick): ignored now.
    (3) CrewPanel: the picked Rest / Passive (grey) looked darker than the unpicked buttons: the pick gets a gold
    rim (T.Focus). The Stand Down flag was blank only on its first load (asset fetch). Not checked: Gunner guards
    firing (GuardFire) - no Gunner was hired; the 3 fixes themselves (Studio ran the code before them).
  * 0.1.153-remake (S7 C1 fixes after a partial Studio run of 0.1.145: the timeline ran to shot 5, then the playtest was
    stopped from elsewhere). Hero missing: the intro started while the character was dead (respawn) and there was no
    root to clone; Cutscene.Start now waits up to 30 s for a living, Voxelized character. Night shots were black
    (storm night + no lights; the storyboard had lamps): a cool SpotLight rides 1.5 studs above the camera on night
    shots (shot.fill brightness, default 1.6; off under water). Gull_1 is a big pet model: normalized to 1.4 studs
    tall. GVMorale (SeaMorale) switched itself back on over the cutscene ship: every ScreenGui is re-hidden each frame
    (each restored once at the end). Still NOT fully checked in Studio (shots 6-7 + card unseen).
  * 0.1.154-remake (Studio check of 0.1.143 on 0.1.149, Daybreak "Talk to Rowan"): ARROW OK: walking 140 studs
    away and back the arrow followed the path bends and never pointed backward (one 86 deg swing over 0.3 s while
    re-pathing as the walk started); the old fade numbers were right (a 0.97 at 38 studs, 0.27 at 28, gone by 17).
    PIN DID NOT DRAW: `AlwaysOnTop = true` BillboardGuis never draw in this game (an execute_luau test square
    adorned above your own character stayed invisible, the same square with AlwaysOnTop = false showed; Sailing's
    range tag hit the same in v0.25.156; working billboards like Titles / ShipBars all use AlwaysOnTop = false), and
    without AlwaysOnTop the trees hide it. QuestPath's pin is now a frame on its own ScreenGui `GVQuestPin`
    (IgnoreGuiInset, DisplayOrder -1 = under the HUD and windows) placed at WorldToViewportPoint(spot) every frame,
    hidden behind the camera (Readability edge arrows cover off-screen), UIScale = UI.Root's; visibility via the
    frame's Visible only (Cutscene disables every ScreenGui each frame). A ScreenGui test square at the pin spot drew
    in front of tree trunks in Play. Not re-checked in Studio with the real pin. Suspect: Controllers/Shields uses
    AlwaysOnTop = true too (SAFE / BLOCK shields may be invisible).
  * 0.1.155-remake (U8 batch 4, owner "ทำชุด 4 ต่อ"): the 8 sea-wide Unique Scenarios, 55 stories now (the whole
    catalog except #13 Trapeze): #45 GhostShipDoldrums, #46 SerpentEgg, #48 Turncoat, #49 CaptainsMap, #50
    GentlemanOutlaw, #51 ShipwrightMasterpiece, #54 FlawlessVoyage, #55 FirstSeaLegend; 9 Special titles
    (FirstSeaLegend is Mythic). LegendService additions: `distinct = true` (a counter only grows for a target it has not
    counted: s.seen[key] for triggers, a.seen for the active step, both cleared by resetOn / unlock / next step);
    events "Sail" (the 2 s spot tick, while you stand on a non-NPC, non-test ship: info zone = SeaZones.Get, morale =
    ship.morale; new `ShipService.Under`), "Island" (the same tick: you entered an island's radius, once per visit,
    cleared 60 studs out), "Launch" (`ShipService.Launch` -> `LS.OnLaunch`, `LS.ShipInfo(design)` = different part
    ids + one of every ShipParts category), "Legend" (after every ending, from pushAll and from LegendChoose).
    Filters: zone / morale (Sail), shipHp (Kill: your own ship under you, hp / maxHp), parts (Launch), and for every
    kind rep = { Faction = tier } / bounty / merciful (LS.Event fills info.rep tiers, info.bounty, info.merciful = no
    "ruthless" deed). QUIET kinds (Hit / Die / Arrive / Talk / Sail / Island) send no progress push. Plan changes:
    no ghost ship model (follow its lanterns to land), no second-sea chart / secret sail / secret first-sea boss yet
    (flags SecondSeaChart / SecretSail / FirstSeaSecretMap for later; the Depths Warden stands in for the boss), the
    ship skin of Flawless Voyage is TideRunes + beli. Legends self-test checks the new kinds / filters; test.luau
    section 15 covers distinct (FlawlessVoyage with a knockout, FirstSeaLegend with a repeat) and the filters. Not
    checked in Studio.
  * 0.1.156-remake (U8 finished, owner "ทำต่อ"): #13 Trapeze + secret mini bosses + the secret finishers.
    - TrapezeNoNet (Marmalade, 56 stories): spots `Marmalade:PoleWest` / `PoleEast` (layout x -22 / 22, z -40, r 4)
      carry `y = 94` = world height (the big top's pole peaks are at Y 95.5 in the baked place, the middle sag 84.7);
      LegendService checkSpots counts a spot with `y` only with the root at least that high and lets go 6 below it.
      Trigger = either peak, step 1 = both peaks (distinct, resetOn Die), step 2 = a peak at night. Title HighWire.
    - Secret mini bosses (Legends.Secrets: base monster, at spot, levels / hpMult / atkMult / defMult / exp / scale /
      drops, night): OneHorn (WildBoar, BoarParry: new last step after the 15 parries), StripedKing (JungleTiger,
      night, TigerOath: new step before the spare / claim choice), GrabhandKing (ForestMonkey, MonkeyBanana: new step
      before the choice). A goal `{ kind = "Kill", target = base, secret = id }`; LegendService (2 s tick,
      checkSecrets) spawns one per player + secret when an active step wants it and the player is within r + 70 of
      its spot (night ones at night only): MonsterService.Spawn(base, ground, { def = LS.SecretDef(id), hpMult,
      noRespawn, zone }), rescaled like VeteranService, attribute SecretFor, MobAlert FX + toast; removed (MS.Remove)
      when the step no longer wants it, the player goes r + 260 away, or leaves. MonsterService's Kill event passes
      `secret = def.secret` (the clone keeps the base id, so it still counts as a boar / tiger / monkey kill).
      Steps inserted before a choice move players who stood on that choice back onto the fight (no save change).
    - Secret finishers (Config/Finishers, 11 = the islands that can be Trusted: 7 main + 4 Origin; Whetstone has no
      main story so it never reaches Trusted): Melee / AoE / Dash data skills with existing FX (heavy Melee uses the
      weapon's heavy clip), class "Finisher", `finisher = islandId`, registered in Classes.SkillById. Learned when
      you talk to the island's Guide with Affinity tier 2 (LegendService.TeachFinisher from OnTalk): p.finishers[id]
      = true, p.finisher = id (talking to another Trusted island's Guide whose finisher you know switches to it).
      SkillSets BASIC adds Finishers.Active(p) after the Common skills (before Mastery skills; the set holds 6).
      CombatService CastSkill: `finisher` skills cast at level 1 when learned, exempt from the class check.
      PlayerService pushes finishers + finisher.
    test.luau section 15: secrets (base, drops, SecretDef leaves the base def alone), the secret filter, BoarParry
    ending only on One-Horn, 11 finishers with a Guide each, the BASIC set shows the active one, Trapeze flow. Not
    checked in Studio (the spawn height, the rescale of voxel animals and the pole height need a look).
  * 0.1.157-remake (S2 phone QA on 0.1.153, Device Simulator): hotbar slot labels DASH / FLAME / PVP (FORCED, SAFE)
   are one line (`TextWrapped = false`: the scaled pixel text shrinks to fit instead of wrapping onto 2 lines). Phone
   HUD: the party strip was pinned at topY+48, on top of the quest tracker (topY+8 .. +70); the HUD RenderStepped now
   stacks the column right of the vitals on phones too: quest tracker, hunt card, party strip, buff row, boost row
   (PC unchanged). Harness party data has a userId so the strip is rendered. Checked: tests, harness PC + phone,
   selene. NOT checked in Studio.
  * 0.1.158-remake (S2 bug in the 0.1.147 shops): the Fence window kept its old prices after a standing change until
    reopened. Panels.FactionShop (Black Market / Navy Commissary) and Panels.Fence now rebuild on
    `LocalPlayer:GetAttributeChangedSignal("RepTier_<faction>")` (set by RepService.Refresh; helper `onTier`, no
    polling), show a standing tag at the top ("Pirates: Friendly   prices -7%", Fence "pays 80%") and toast the change;
    Hated mid-window = "Refused", red buttons. Server FactionBuy / FenceSell call `RepService.Refresh(player, true)`
    before pricing, so a sale uses the standing NOW (a bounty change only reached RepTier_Marine on the 10 s loop).
    The Rogue Smith's x1.1 does not depend on standing (nothing to refresh). Not checked in Studio.
  * 0.1.159-remake (S7 C1 Studio run 2 of 0.1.156): the Castaway intro ran to the end, IntroSeen cleared the
    attribute, HUD/camera came back. Fixes: the Custom camera kept orbiting from the last shot (under the character):
    cleanup puts the camera 14 studs behind + 6 above the root first. Splash bits were huge squares: size 0.32 -> 0.05,
    speed 12-28. Studio-only scrub: player attribute `CutsceneScrub` = "Castaway@300" plays that cutscene frozen on that
    frame (change the value to move, clear it to end), because MCP screen captures time out during a running cutscene.
  * 0.1.160-remake: CutsceneScrub stopped at once: `local id, fr = type(v) == "string" and v:match(...)` keeps only
    match's FIRST result (an `and` expression is one value), so the frame was nil. Split into an if + match.
  * 0.1.161-remake: Castaway fixes from Studio run 3 (frame scrub). Map NPCs are anchored voxel statues (R15-named
    limbs + Hair/Boot/Thumb/NpcHat decor, NO Humanoid, no joints), so makeActor returned nil and Rowan fell back to the
    hero stand-in: `rigStatic` gives the copy a Humanoid (R15), stock-named Motor6Ds at the limb tops (Root at the
    LowerTorso centre, VoxelHead renamed Head) and welds each decor part to the limb whose box is closest. findNpc also
    accepts a tagged NPC outside workspace / workspace.World by name. Cutscene ScreenGui sets `PxKeep` (PixelUI had
    swapped the Fredoka subtitles + card for tiny pixel text). Base grade per mood (CutsceneCC when no impact frame):
    night lift + cool tint, under water lift + teal tint; fill SpotLight 2.8 at night (90 deg, range 80) and a teal key
    2.4 under water. Prop `scale` is now relative (`ScaleTo(GetScale() * scale)`): it reset Build.gull's 1.4-stud
    normalisation (the beach gull was huge). Shot 3 and shot 7 cameras pulled back.
  * 0.1.162-remake (AlwaysOnTop check): `AlwaysOnTop = true` BillboardGuis DO draw in this game. The 0.1.154 /
    v0.25.156 "never drew" findings were a tool artifact: Studio's MCP `screen_capture` leaves out the AlwaysOnTop
    billboard layer. Proof in Play (Ultra, UltraDOF + menu DepthOfField + UIBlur + Bloom + SunRays + Stylize all on):
    a red AlwaysOnTop square, a magenta AlwaysOnTop square parented to PlayerGui and a green AlwaysOnTop = false
    square all showed in a computer-use screenshot of the Studio window, while screen_capture of the same moment
    showed only the green one; in the world the SAFE shield (Shields.lua) showed on the chest in the real window and
    was missing from screen_capture. Post effects (DepthOfField included) do not hide them. So no billboard was
    changed: Shields, Interact prompt cards, VFX damage numbers + MobAlert "!", BountyHunt, FruitAlert, IslandEvents,
    SeaEvents, Readability aggro "!", NpcTalk TreasureMark, EchoConch and Welcome choices keep AlwaysOnTop = true.
    QuestPath's ScreenGui pin (0.1.154) and Sailing's screen range label (v0.25.156) work and stay; their comments
    are corrected. Rule added to CLAUDE.md (check billboards with a computer-use screenshot of Studio).
  * 0.1.163-remake (owner 7 Dec: "expand Bastion Rock into the Navy base, make it Branch 167"; docs/Plan-Origins-v2.md
    sec 3.2): Bastion Rock = **Navy Branch 167**. Config/Islands BastionRock radius 150 -> 230 (gaps to Whetstone /
    Smuggler's Hollow stay > 360 raw), `bay = { angle = pi/2, width = 0.44, depth = 0.42 }` (head ~z 140, headlands
    ~(+-110, 195)), subtitle "Navy Branch 167". World/OriginIslands bastionRock rewritten (moved below shackleReef to
    use its helpers), raw local, +Z = the harbor: headland Tiers (-122, 170) r30 h12 (signal tower) and (124, 174) r26
    h8 (Navy flag); the academy plateau / drill yard / sheds / NPCs / Commissary keep their spots (quests, Legends
    areas, Welcome). New helpers: `seaWall(ctx, a, b, out)` (white Cobblestone core from y -12 to WALL_TOP 12, slate
    coping, wet band, navy band, sea-side parapet + merlons, buttresses, lamps; joints alternate +0.04),
    `bastion(ctx, x, z, d)` (round gun platform), `gateTower(ctx, x, z, light, board)` (square tower 15 wide, top 30,
    red / green harbor light = Neon + TownLight PointLight, BRANCH / 167 board), `signalTower(pos)` (Kit.Tower + gallery
    + lantern room + signal-flag lines), `navyShip(cf, n, beam)` (white upper hull, navy gun-port stripe, dark lower
    hull, stern castle, two masts with furled sails, MarineFlag pennants via emblemFlag). Wall arm (west, east
    mirrored): (-114, 186) -> corner bastion (-110, 244) d26 -> mid bastion (-62, 258) d24 -> gate tower (-24, 266);
    gate gap 34 raw; open gate leaves against the inside. Quay (0, 142) 100 x 32 + pier (0, 187) 12 x 60, frigates at
    (+-21, ~192) bows out. HQ "NAVY BRANCH 167" (80, 116) 3 floors facing the quay, BARRACKS (132, 30) + (146, 78),
    parade plate (110, 54). The quay block and every wall / bastion / tower part sit in a Model "HarborWorks" with
    attribute **NoPad**: World/VoxelBase.inEnv now skips parts under a NoPad ancestor (their feet are on the sea floor:
    a pad would dig the shore down to y 1). `shoreRocks(ctx, n, skip)` takes a skip(x, z) (rocks kept 22 off the wall).
    Config/CoastBatteries Bastion Rock: 8 guns = 4 on the bastions (base "bastion" = no wall stubs; test.luau accepts it),
    side shores (+-214, 92), back cliffs (+-150, -166). WORLD_VERSION 65. Previews (three.js in headless Edge, no Blender
    on this PC): docs/screenshots/bastion167_aerial / harbor / gate / top.png. Checked: tools/build.sh (tests + bake),
    selene. NOT checked in Studio (ship through the gate, dome guns on the bastions, walk quay -> HQ -> academy).
  * 0.1.164-remake: C2 starts: the Marine Cadet intro (Plan-OriginCutscenes 2.2, 576 frames, 7 shots from
    shots.json). Origin home islands use `originFrame(x, z)` in Config/Cutscenes (yaw = atan2(-x, -z) in degrees:
    WorldBuilder turns each one to face the world centre, scale 1.5), `def.island` = the island model under
    workspace.World. New player features: `extra = "<id>"` actors are built from `CS.Extras[id]` looks (+ per-actor
    `look` overrides) with VoxelChar.Preview like World/ModelFactory.NPC (+ hat blocks marine / hood / bandana / helmet)
    and rigged by rigStatic, one per actor id (castKey "#id"); shot `hide = { { at, r, max } }` hides small map pieces
    of def.island near a point till the end (the island's flag where ours goes up); prop `show = { from, to }`;
    prop `attach = { { f, "<actor id>", "<part>", {offset}, {rot} } | { f, "@<prop id>", nil, {offset} } }` (the
    orders: Registrar's hand -> the gull's beak); prop `flap` (flying gull bob); actor `turn = { { f, yaw } }` eased;
    shot `freezeFrom` holds the pose from that frame (after its impact frames) under the card; `who = "@player"` =
    your display name. Props: flagpole, flag (tagged IslandFlag, Emblem MarineFlag: SailCloth paints it), baton,
    bugle, stamp, envelope, seal, table, desk_items. Clips (preview, to upload): Cut_Bugle, Cut_DrillStrike,
    Cut_DrillLate, Cut_Attention, Cut_Inspect, Cut_Stamp, Cut_Give, Cut_Receive, Cut_Startle, Cut_Facepalm, Cut_Leap.
    0.1.163 turned Bastion Rock into Navy Branch 167 but kept the academy core (flag 0,-32, yard 0,36, Registrar
    -12,64, stores west), so the storyboard anchors still hold. Not seen in Studio yet.
  * 0.1.165-remake: C2 Bounty Hunter intro (Plan-OriginCutscenes 2.3, 600 frames, 7 shots). Props: sea_cave (a 64-stud
    rock tunnel with wall lanterns and a warm glow at the far end, pivot at its mouth at sea level), rowboat (+ stern
    lantern), board (the wanted wall; the island's own 16-stud wall is hidden with `hide` max 24), poster (WANTED
    SurfaceGui drawn on the part: header, a little face or a dark "?" for future targets, name line, amount),
    poster_item (in hand), stool, coins (stacks), coinbag, hammer; a `coins` burst. Extras folk1-4 (hooded / bandana
    market folk; `hatColor`). Hand props take options with actor `holdOpt = { L = {...} }`. Clips (preview, to
    upload): Cut_Row, Cut_Haggle, Cut_Point, Cut_ArmsCrossed, Cut_CountCoins, Cut_Grin (both sat: SIT pose), Cut_Hammer,
    Cut_TakePoster. Old Gaff (the Hollow's guide) is cloned from the map. Not seen in Studio yet.
  * 0.1.166-remake: Studio run 4 of the intros. Fix: `originFrame` (Config/Cutscenes) multiplies the island centre by
    GameConfig.WorldScale: Config/Islands scales x / z at load, so the Marine Cadet / Bounty Hunter frames sat at the
    raw spot (a third of the way back toward Daybreak) and shot 1 of Marine Cadet filmed the sea floor. The yaw is
    unchanged (same direction). Castaway: shot 6 camera a step back and aimed higher (Rowan's legs filled the frame,
    a sand bank behind him read as a wall). Seen OK in run 4: PxKeep subtitles, the under-water grade.
  * 0.1.167-remake: the intro of an island far from the character measured its ground while WorldCull still had the
    island stashed (Parent = nil on this client), so every point fell to sea level (bugler + camera under the sea).
    `WorldCull.Reveal(pos)` brings the zones round a point back at once, `WorldCull.Pin(pos | nil)` keeps them from
    being culled; Controllers/Cutscene pins + reveals the frame's centre before building and unpins at the end, and
    sets `cam.Focus` with the camera every frame.
  * 0.1.168-remake: Studio run 4, more fixes. Map NPC statues stand 9.6-10.9 studs (Rowan, Registrar, Old Gaff) and
    players ~5.5: Cutscene.makeActor scales the copy of a statue to the local character's height (`personHeight` =
    feet to head top, hat excluded) before rigging it, so desk close-ups and two-shots frame like the storyboards.
    Night fill: 2.8 only for storm shots, 1.3 for a plain night (a white hat / hair near the lens bloomed out);
    Bounty Hunter shot 1 `fill = 0.9` and the rowboat lantern moved to the bow (at the stern it lit the rower's face
    from 2 studs). Board pan camera a little higher. Seen OK: Marine Cadet shots 1-2 (flag at dawn in front of the
    Cadet Academy, cadet extras with batons + Halyard), Bounty Hunter market, wanted board (16 posters), Gaff's table.
  * 0.1.169-remake: C2 Outlaw intro (Plan-OriginCutscenes 2.4, 720 frames, 8 shots) on the O2 Rumhold layout
    (frame originFrame(1180, 420)): 1 the Navy prison ship in a night storm off the reef (Build.ship opts: sail colour,
    `emblem` = SailCloth emblem on the lower sails, `flag` / `flagTorn` on the fore mast; `broken` = the main mast
    already snapped, the old updateProps path); 2-4 a closed hold set (Build.cell: timber room, bars at z -3, bench,
    wall chains, porthole, warm lamp; floats at anchorY 260 over the sea so no sky leaks in) + cell_door (closed, then a
    second copy swung -100 from frame 280), keyring (slides out in the crash, hooked into the hero's hand), iron cuffs
    on both wrists (hold = shackle); the Marine Jailer is an extra (`jailer`, navy coat + marine cap) - sits chained,
    the crash throws everyone, the hero hooks the keys, unlocks, ducks the baton and lands an uppercut (impact 318);
    5 up on the tilted wreck deck (torn flag, broken mast) looking at the lights of the haven (Build.town_lights:
    shacks with lit windows + a skull flag); 6 Rattle Jack copied from the map at his camp spot (16, -102) on a wet rock
    (Build.rock), lantern up; 7 a wet WANTED poster with the navy seal (posterGui `seal`) on a post, torn off;
    8 crumpled (paper_ball in hand, then a second one on a path) and thrown toward the hulk -> OUTLAW card from 672.
    Clips (preview, to upload): Cut_SitChained, Cut_SitGlare, Cut_FallBack, Cut_SitFallen, Cut_GetUp, Cut_BatonSwing,
    Cut_Counter (strike 18), Cut_Knocked, Cut_ReachKeys, Cut_Unlock, Cut_LookOut, Cut_LanternWave, Cut_Throw.
  * 0.1.170-remake: Outlaw Studio run 1 fixes: shot 2 camera from the right (the jailer's head hid the cell), shot 4
    floor camera from the left (it sat inside the fallen jailer) + a side profile for the fight (2.8 studs apart),
    shot 5 camera further back + fill 1.0, shots 7-8 moved into the flat camp clearing (4, -86) / its south edge
    (10, -128) facing the hulk (40, -110 was against a slope: the lens was in the ground). Seen OK: ship in the
    storm with the anchor sails, the hold + Marine Jailer, the crash, the wreck deck with Rumhold's lights, Rattle Jack.
  * 0.1.171-remake: Outlaw Studio run 2 fixes: shot 2 lantern moved to (-4.6, 6.6, -5) off the camera line (its glow
    hid the hero), hold fill 0.7 -> 0.4 (shots 2-4 were washed blue), shot 4 key-grab camera pulled back to the
    corner (-7, 1.6, -9.6) fov 56, fight fov 70/66 (the hold is 16 studs wide: no room to back off), shot 5 fill 0.6,
    shots 7-8 fill 0.8 (white hair blew out at 1.0-1.4), shot 7 camera beside the post (the hero stood between lens
    and post), shot 8 camera back to (9.5, 7.5, 10) (the head filled the frame).
  * 0.1.172-remake: Outlaw run 3: the fallen lantern (shots 3-4) slid to the far corner (5.4, 1.6, -14): it sat between
    the fight camera and the actors and blew out the hero's shirt; shot 7 camera 13 studs back (at 8 studs a 5.5-stud
    hero fills a fov-44 frame). Seen OK after 0.1.171: hero chained behind the bars with the jailer's line, the key
    grab with the jailer down, the throw with the wrecked hulk behind.
  * 0.1.173-remake: S7 C2 Relic Seeker intro (Plan-OriginCutscenes 2.5, 576 frames, 8 shots), the last C2 story.
    Frame = originFrame(850, 1150) (Inkwell), the library at local (0, -44) on its hill tier, door to +Z; shots 2-5 + 7
    are a closed reading-room set at LIB_Y 300 (`Build.library_room`: x -10..11, z -13..8, 12 high, window in the +x
    wall z -3..1, door in the -z wall x 3..6, shelves on -x and the right of +z, a night glow wall outside the window
    so silhouettes read). Room pieces the raid changes are their own props: books (o.few = the leftovers),
    window_glass, lib_door (o.open), plus desk_small, rubbing (o.glow lights one mark + a cyan PointLight), notebook_open,
    notebook (held), quill, magnifier, candle (o.out), wall_chart (o.glow = the route south of Daybreak + a ring),
    sack (o.color), moon, papers_floor. New burst kinds shards / papers / books. Extras robber1-3 + silhouette (all
    050507, hood). Professor Quill = the map NPC copy (scaled to the player's height). Clips (preview): Cut_Study,
    Cut_Write, Cut_SitSurprised, Cut_PointDown, Cut_Shield, Cut_Sweep, Cut_CarrySack (walk legs from gait()), Cut_KneelOffer;
    reused Cut_Leap / Cut_Startle / Cut_Thrown / Cut_SitFallen / Cut_Give / Cut_Receive / Loco_Run. Exterior shots
    (1, 6, 8) still need their cameras tuned against the real hill in Studio.
  * 0.1.175-remake (owner: "add a shooting range and a powder magazine at the back of the island"): Branch 167's back.
    OriginIslands `powderMagazine(ctx, -66, -130)`: 40 x 44 stone blast-wall yard (grass on the banks, a 10-wide gap
    at +Z), a 14 x 20 vault (stone block + a Cylinder roof turned onto Z, a turf cylinder over it so the stone ends
    show), iron-banded door + POWDER board, vents, lightning-rod mast, red powder flag, navy sentry box, NO FLAME sign,
    sand-bucket rack, powder cart; no lamps inside the wall. `firingRange(ctx, 92, -108)`: open shed (posts, blue
    plank roof tilted -0.15, shooting bench with muskets on it, FIRING RANGE board), 4 lanes x 12 wide x 66 long
    toward -Z (sand strips alternating shade, rope lines on white posts, 25 / 50 boards), odd lanes bullseye discs
    (Cylinder parts turned onto Z, 5 rings stepped 0.06 forward), even lanes pirate cut-outs, earth berm (block +
    Wedge turned pi so the slope faces the shooters) with a log revetment + sandbags, red live-fire flag. Paths:
    (-50, 60) round the academy rock to the magazine gap; barracks road (122, 40) -> the range. Scenery only (no
    target mini-game). WORLD_VERSION 66. Kept clear of the back coast guns (+-150, -166) and CliffPines (-92, -46).
  * 0.1.176-remake (owner: "fix the Navy shop's Hated line"): each faction shop has its own refusal line,
    `FactionShops.Shops[id].refuse` (InventoryService FactionBuy quotes it, fallback "Not to you."). Black Market keeps
    "Not to you. Get off my island."; the Navy Commissary now says "Navy stores are for friends of the Navy. Move
    along." (it used the pirate line, found by S2 in Studio 0.1.161).
  * 0.1.178-remake (owner: "make the target shooting mini-game"): the Firing Drill on Branch 167's range.
    `Config/FiringRange` (spots in raw island coords like CoastBatteries, kinds Bull / Pirate / Navy (friendly,
    -40) / Runner, pace Start -> End, ranks, rewards; pure F.Points / RankOf / PaceAt / PickKind / RewardFor, tested
    in tools/test.luau). `Services/RangeService` builds at runtime (no WORLD_VERSION bump) in workspace.FiringRange:
    an invisible RangeBench part with the "Firing Drill" ProximityPrompt, the TOP SHOTS SurfaceGui board, pop-up
    targets in .Targets (Model "RangeTarget", PrimaryPart Base on the sand, -Z faces the shooter, attrs Id / Kind /
    Up, runners A / B / T0 / Dur; hit parts Ring1..5 / Body / Head, decor CanQuery = false). The stand point is
    raycast from UNDER the shed roof (ref = open lane sand + 6), or it lands on the roof. One drill at a time;
    requests RangeShot { id, part } (server checks drill owner, time window, ShotGap, live target), RangeStop,
    RangeBegin (Again button); pushes RangeStart / RangeEnd; FX RangeShot (others' muzzle flash). Drill ends on
    time, STOP, death, leaving > LeaveDist from the stand. Rewards only for reason "done" and score >= MinScore:
    PS.AddBeli + MasteryService.Add Gunner; p.range = { best, day (UTC day number), runs }. A range musket is
    welded to RightHand (pose never seen yet). `Controllers/FiringRange`: tilts targets up/down (overshoot) and
    slides runners, Scriptable camera behind the shooter, root anchored, Sling_Stance + Sling_Shoot clips, HUD card,
    a mouse-following sight (MouseIconEnabled off), results window. Combat ignores clicks / taps while Busy().
    Not checked in Studio (lock held by S7).
  * 0.1.174-remake: Relic Seeker run 1 in Studio (0.1.173 seen for the first time). Shot def `interior = true` =
    a lamp-lit set at night: GRADE.interior (warm tint, no brightness lift) instead of GRADE.night, and the camera
    fill turns warm and defaults to 0 (the blue night fill + night grade washed the reading room out and blew out
    white hair); the library lamp 1.3 -> 0.9. Moon neon dimmed (disk 8c8a7c, halo 3a4868 at 0.85, craters 817f70):
    the bright one bloomed over the silhouettes' bodies. Shot 4 camera lower (the candles were cut off), shot 5 hero
    lands beside the table at (-7.2, 0, 1.4) (was hidden behind it). Studio-only camera probe: the local player's
    attribute `CutsceneCam` = "on|x,y,z|lx,ly,lz|fov[|snap]" replaces the shot's camera keys while a scrub holds a
    frame (set it from execute_luau on the Client, nil = back to the data); screen_capture's camera_position does
    nothing during a cutscene.
  * 0.1.177-remake: Relic Seeker run 2. Cameras probed: shot 1 (62, 26, 118) -> (0, -2, 0) shows the whole library
    and its open door (the old one sat behind the hill crest), clock 19.3 -> 18.7 (purple dusk, not night blue);
    shot 2 across the room (13, 6.6, -3.6) fov 33 (a close lens = the voxel head filled it); shot 3 from behind
    Quill (-2.6, 8.4, -10.8) with the glowing chart behind the hero; shot 7 over the kneeling Quill onto the hero's
    face (9.4, 7.6, 5.6) + warm fill 0.5. A map NPC copied into a cutscene drops its CollectionService tags and
    QuestGiver attribute in makeActor: NpcZones had hung its quest "!" (a 2.2 / 16 PointLight) over the copy and
    blew out the hero next to it. Rubbing glow light 2.2 / 7 -> 1 / 5.
  * 0.1.179-remake: Relic Seeker run 3: shot 5 (the raid) warm fill 0.6 (dark with the lamp alone; not re-seen, the
    same fill read well in shot 7), the night glow wall outside the window 2a3866 (161c30 hid the silhouettes in
    shot 4), shot 3 end key kept back (fov 37). Seen OK in Studio: 1 dusk library, 2 study, 3 the chart lights up,
    4 shadows at the window, 6 silhouettes over the moon, 7 the notebook handed over, 8 the run out + card.
    Studio pitfalls this run: the test mode had been left on "Server & Clients" (MCP start_stop_play hangs, pick
    "Test"); scrubbing while the menu is up hides the menu and the menu camera wins (clear CutsceneScrub, click PLAY
    for real, then scrub).
  * 0.1.180-remake: Relic Seeker shot 5 re-seen with its 0.6 warm fill (lit and readable: robber through the window,
    hero startled, Quill shielding). The shove (328) was hidden behind Quill from the low lens: the camera now rises
    over him (keys 312 / 332 / 408 up to y 9, looking down at the table) so rob3's shove, the hero falling beside
    the table and the emptied shelves all read. rob1 stays by the window after his sweep (it reads as a lookout).
  * 0.1.181-remake: Firing Drill play-test in Studio (O2 lane). Fixes: the camera behind the shooter was blocked by
    the shed posts and the bench -> first person past the posts (stand + 7.5 up + 8.5 down range, fov 56, looking at
    the lanes + 3); the STOP and Again buttons sat top-left (UI.Button returns (btn, holder): position the HOLDER);
    the range was dark at night -> two Floodlight parts (SpotLight Range 60, Angle 70, Brightness 2.2, tag TownLight)
    over the bench. Seen OK: E prompt, countdown, all 4 kinds pop up / fall, runners slide, streak to x2.0, Navy -40 +
    streak reset, rank screen (SS 2900 NEW BEST), +200 Doubloons +45 Gunner XP paid, runs 1-5 full, run 6 late (x0.2),
    TOP SHOTS board, Again, no console errors. Not looked at closely: the musket pose. Human runs scored ~200-400 (a
    script bot 2900); owner (7 Dec): keep the S / SS thresholds, those runs were not serious.
  * 0.1.182-remake (S7, owner: "make the raiders Navy, into the lore where the world's highest rulers want history
    erased"): Relic Seeker raiders are Navy. Extras robber1-3 -> navy1 (officer, navy Open Jacket) / navy2 / navy3
    (Sailor Stripes), all hat "marine"; shots 4 + 6 use navy_sil (black, marine cap: hatBlocks "marine" now takes
    hatColor as one flat colour). Shot 6 gets an off-screen line (who "Navy Officer", lineFrom 414): "Orders from the
    very top: every page, every rubbing. This history never happened." Origins.RelicSeeker.story names the Navy raid.
    The ruling power has NO name yet (owner to pick, original name only); kept distinct from the IP source: nobody is
    shot, nothing burns, the books are taken. Quest PR2 still hunts Tomb Robbers (quest lane to retell).
    Cutscene fix: AlwaysOnTop BillboardGuis in workspace / PlayerGui (the sea event beacon tag "SHIPWRECK SALVAGE",
    WANTED, nameplates) drew over the set in the 0.1.181 Studio replay: off while a cutscene plays (scan at start +
    DescendantAdded, restored by cleanup). Full un-scrubbed replay on 0.1.181: all 8 shots, cuts at 3/7/10/12/17/20/22 s,
    shot 5 camera rises y 305.6 -> 309.0 over 12.0-13.7 s as keyed, no console errors. 0.1.182 seen in Studio: Navy
    raiders read (stripes + white caps, officer coat), cap silhouettes in shot 6, officer line shows, a test
    always-on-top tag added mid-cutscene stayed hidden and came back after, no errors.
  * 0.1.183-remake (S7, owner: "change PR2 to Navy"): quest PR2 "Stolen Archive" now kills 5 NavyRaider (new mob, Lv 3,
    TombRobber stats, AGI type, MonsterLooks Sailor Stripes + MarineCap + cutlass, card armor VIT +1 Max SP +15, damage
    weak Pierce/Blunt, faction Marine AND F.Rogue so killing them costs no Marine rep, like the Conch Bay rogues).
    Inkwell spawn "Navy Camp" raw offset (31, 14) r 12 (world (-50, 11) from the island centre after x1.5 + 143.5 deg:
    flat y 11 grass below the library hill, picked in Studio with raycasts, 50+ studs from every prompt NPC, 120+ from
    the ruins / Ink Woods zones; MobZones dresses it as a camp). Tomb Robbers keep the Old Ruins (Legends #39 / #40
    use them; TombDigger still summons them). Quill's PR2 lines retold for the Navy raid ("sealed orders from the very
    top"). Quest progress of a player mid-PR2 keeps its count and now counts Navy Raiders. Data tests pass. Seen in
    Studio: 28 mob zones dressed (was 27), 5 Navy Raiders at the camp (stripes, caps, cutlasses, Lv.3 plates), no
    errors (docs/screenshots/navy-camp-0.1.183.jpg). Played through in Studio (Admin prologue RelicSeeker): PR1 Talk
    Librarian -> PR2 5 Navy Raiders killed by hand (count, reward, a surrender prompt "ROB OR SPARE" + town -4 for
    cutting one down = existing R6 rules) -> PR3 Talk Professor Quill -> PR4 Reach Daybreak starts, no errors.
  * 0.1.184-remake (owner "เทสในstudioให้หน่อย"): U8 0.1.156 played in Studio + Dev tab "Legends (U8)".
    - Admin `legend` (GuildWarService): value "Id" = start that story at step 1, "Id:n" = jump to step n, "Id:secret" =
      jump to its secret mini boss step (last step whose goal has `secret`), "Id:reset" = forget it (active + done).
      Clears s.done[id] too, so on a save that finished the story it is gone. Panels Dev grid "Legends (U8)".
    - Seen in Studio: Trapeze pole tops are 2.1-stud cubes at Y 94.5 (top 95.55): a character pivoted to Y 99 stands
      still (root 98.7 >= spot y 94); trigger -> LegendUnlock, both peaks -> step 2, at night (DayClock) -> LegendEnd.
      One-Horn spawned at the BoarMeadow spot center, bottom 26.9 on ground 27.25, box 9.2 x 13.6 x 21, Lv16, MaxHP
      2208, MobAlert toast; killed with Heavy Attack + Grand Finale -> BoarParry ending (Boarbreaker). Striped King
      (night, Lv14, 1620) and Old Grabhand (Lv9, 864) spawned on the ground at TigerDen / MonkeyGrove; "Id:reset"
      removed both within a tick. Finisher: Mayor Biscuit (Marmalade Guide) taught Grand Finale at Affinity tier 2;
      it sits on key X in the BASIC set and casts (SP 267 -> 249, cd 10). No console errors.
    - Pitfall: AffinityService.Tier is -1 on every island while Town standing is Hostile (the owner's Lv70 test save
      had Town -89), so no Guide teaches a finisher there. Expected by the rules; set Town:0 (Dev Standing) to test.
  * 0.1.186-remake (S7, owner: "ฝ่ายผู้สูงสุดก็คือ World Government ซึ่งอยู่เหนือคุม Marine อีกที"): the power that
    ordered the Inkwell archive raid is named: the **World Government**, above the Navy / Marines. Owner chose the name
    after being warned it is a One Piece name: recorded as an IP exception in CLAUDE.md (like Gear 2/3/4); everything
    else stays original. "the very top" -> "the World Government" in Cutscenes RelicSeeker shot 6 (Navy Officer line),
    Quests PR2 dialog ("...sealed orders from the World Government above them..."), Origins RelicSeeker story and comments.
    Text only, not replayed in Studio.
  * 0.1.185-remake (owner: "look at how the gun is held" + two navy flintlock reference pictures, then "make the rifle
    monsters like this too"): one flintlock musket for the rifle monsters (Rogue Rifleman, Armored Gunner, Mist
    Soldier) and the Firing Drill = `Config/Accessories` HeldRifle, 17 blocks (red-brown full stock, brass butt plate,
    comb, iron barrel past the wood, 3 steel bands, ramrod, lock plate + cock + frizzen + brass pan on the right, brass
    trigger guard + front sight), written in studs for a (1, 0.3, 1) R15 hand (y / 0.3), barrel along the hand's -Z.
    The old pose bug: rifle monsters attacked with Sling_Shoot and the drill used Sling_Stance; both pull the right
    hand back like a slingshot band, which pointed a hand-held gun at the sky. New clips in AnimClips (RIFLE_AIM /
    RIFLE_KICK / RIFLE_READY): Rifle_Ready (loop, Idle: port arms, diagonal across the chest), Rifle_Shoot (monster
    attack: shoulder, aim, fire at strike 0.32, recoil, back), Rifle_Aim (drill loop, Action) + Rifle_Fire (recoil,
    Action2). Solved offline with forward kinematics on the VoxelChar rest layout (export_pose math): arm angles by
    search to put the hands on the gun, then the RightHand (wrist) rotation turns the gun level, since a cube hand
    shows no wrist bend. Lune pitfall again: CFrame.lookAt is wrong in Lune, build rotations with fromMatrix.
    MonsterLooks `hold` -> ModelFactory attribute HoldClip -> MonsterService plays it over Roblox's R15 idle / walk.
    RangeService gives the drill musket with Accessory.Wear(char, "HeldRifle", "RangeMusket") and names the block
    farthest along the barrel Muzzle (the tracer start). Seen in Studio: port arms, aim with the cheek on the stock
    (side + 3/4 views of posed copies), the drill shooter aiming down range, no console errors. The 4 Rifle clips have
    no uploaded ids yet (built at runtime by Anim's KeyframeSequenceProvider fallback); assets/anims/Rifle_*.rbxm are
    ready for tools/upload_models.py.
  * 0.1.187-remake (owner "ทำไอคอนท่าจบลับให้หน่อย"): pixel-art icons for the 11 secret finishers.
    - tools/gen_skill_icons.py: TILE 'Finisher' (52, 40, 86) = one deep night-purple tile for all of them, 11 recipes
      `Fin_<Id>` (island themes: rising sun + fist, tide wave, circus star + confetti, honey sweep, tornado + cleaver,
      split orange, closed book, 3 gold chevrons, open hand out of smoke, broken chain + burst, ink eclipse), and
      `--only Fin_A,Fin_B` (a trailing `_` = prefix) to render a subset (sheet -> assets/skillicons_only_sheet.png,
      not committed). Rendered with the gv-pylib Python + Pillow.
    - Uploaded through Studio MCP open_cloud_invoke (owner approved assets/skillicons of this worktree in MCP
      Permissions), all Approved; ids in Config/SkillIcons (Fin_* keys), so UI/SkillLook.IconId shows them on the
      hotbar and in the Skills window with no code change. test.luau passes. Not seen in Studio yet (lock held).
  * 0.1.188 + 0.1.190-remake (owner "อัปโหลดแอนิเมชันปืนให้ด้วย ทำคีย์เฟรมให้ดี" + "ทหารเรือ NPC ที่ branch 167 ทำท่าถือปืนแบบนี้ด้วย"):
    - Rifle clips rewritten in Config/AnimClips (poses solved with an FK script against the VoxelChar REST layout so the
      HeldRifle stays in the hands, warm-started so the IK does not flip between keys; side/front previews checked):
      Rifle_Ready = port arms + 3.2 s breath loop (torso pitch/roll, head counters); Rifle_Aim = cheek on the stock,
      left hand under the barrel, slow breath; Rifle_Shoot (strike 0.32, unchanged) = READY -> RAISE -> AIM -> SETTLE
      (anticipation) -> snap back to AIM on the strike -> KICK (shoulder + head back, muzzle up) -> DIP -> AIM -> RAISE ->
      READY; Rifle_Fire (strike 0.03) = the same kick from AIM. AnimBuild: per-key `dir` (PoseEasingDirection, default
      InOut); the strike key uses Cubic + Out = a snap.
    - 0.1.190: uploaded via Studio MCP open_cloud_invoke (owner approved assets/anims of this worktree), all Approved: ids in
      Config/Animations + assets/anims/uploaded.json (Rifle_Aim 74876527050505, Rifle_Fire 129217875640881,
      Rifle_Ready 93225640245035, Rifle_Shoot 138817704812401).
    - Branch 167 NPCs: `RangeService.ArmNavy` (after the drill build) adds the HeldRifle blocks as anchored parts in a
      Model "NpcMusket" at the right hand's REST spot (root * (1.5, -0.26, 0)) of every NPC on F.Island with a
      VoxelHead, sets attribute Musket. Controllers/NpcLife files those blocks with the right forearm (rest position)
      and, for Musket NPCs, always plays GESTURES.Sentry (port arms, angles solved offline: gun diagonal across the
      chest, left hand on the barrel) instead of the role gesture + wave; a state built before the attribute arrived
      is rebuilt (st.musket). Facing you while talking still works on top.
    - 0.1.191-0.1.194 (fixes seen in Studio): only NAVY_ROLES (Guide, Commissary, Trader, Marine = the 4 Navy staff) are
      armed, not the harbour Shipwright / Informant / Tavern Keeper. NpcLife re-reads a layout when blocks are added
      later (DescendantAdded -> st.dirty; it first puts the posed blocks back with NpcLife.Rest): the runtime musket
      reached a joining client after the baked body and stayed on the ground. Island NPCs are built x1.5 (head 2.625
      vs VoxelChar.HEAD 1.75): NpcLife now scales its pivots / classification by st.k = head / 1.75 (every NPC
      gesture bent at x1 joints before) and ArmNavy scales the hand spot and the gun. The forearm alone could not
      hold the gun across the chest, so the musket sits in the hand with a wrist turn (NPC_WRIST) and NpcMusket blocks
      are filed with the right forearm by name; Sentry re-solved with an elbow/forearm-outside-the-torso penalty:
      right hand at the hip, gun diagonal past the left shoulder, left hand on the barrel (front view checked).
  * 0.1.192-remake (owner: "let the pirate ships last longer so they are seen about as much; crew should not warp after
    you, not when knocked out, not up to high places: they climb within their limits, and run on the ground when you fly,
    per their orders"):
    - NPC ships: `Ship.DamageShip` scales NPC-ship-on-NPC-ship damage (srcShip.npc, no player) by `NPCShips.NpcVsNpc`
      0.2 (S2 saw NPC Marines sink the gang ships in 1-2 min). `npcSpawner` counts Marine / Pirate per stretch and spawns
      the side with fewer ships (tie = coin flip).
    - Crew (RecruitService followTick): the `Crew.Leash` 70 snap is gone (it also warped knocked-out sailors). Walking
      uses `stepGround`: a probe at Climb + 0.4 in the step direction blocks walls (hits whose lowest point is above
      Climb are canopies / lintels and pass), ground ray from Climb + 0.4 down to DropMax, step up at most `Crew.Climb` 5,
      drops up to `DropMax` 40. Their goal is projected to the ground (captain flying = they run under you; captain on a
      roof = they path up stairs if any, else stand at the foot). Captain dead = followers stay and defend where they are
      (no drop + respawn by the new spawn point), then walk back. Only a cut-off sailor turns up again on the ground 14
      studs behind you: `FarAway` 600 (fast travel) or `Lost` 160 with no step for `LostStuck` 8 s (across water); never
      while knocked out or onto a spot more than 6 studs off your feet height. Spawning while you are in the air uses a
      deep ground ray. Orders unchanged (guard = ship posts, hold = its spot, rest = tavern). Not checked in Studio yet.
  * 0.1.189 + 0.1.195-remake (S7, owner: "make the 3 soldier shadows black, make the sacks look like sacks and attached,
    shot 5: after shoving us he runs through the professor"): Relic Seeker.
    - Extras with `flat = true` (navy_sil) are flattened after makeExtra: every part Neon in near-black, decals hidden.
      Black Neon ignores light; the camera fill (blue SpotLight) + moonlight lit two of three silhouettes blue. Shot 6
      also sets fill = 0.
    - Build.sack rebuilt from stacked voxel layers (neck, cord, gathers, swelling belly, heavy bottom, book bulges). The
      old Ball part is always a sphere (Roblox forces Ball to uniform size), so it read as a ball floating by the head.
      o.flat = Neon black, o.shoulder = x1.25 and welded to the UpperTorso at SHOULDER_SACK[side] instead of the hand
      (Cut_CarrySack raises the arm over the shoulder: hand-space "down" pointed up). Measured in Studio: the fist sits at
      about (1.46, 1.73, 0.78) of the UpperTorso (back = +z); the neck goes at (1.05, 1.55, 0.6), tipped -18 deg back and
      -20 deg in, so the bag hangs down the back. At -42 deg (0.1.189) it stuck out 2 studs behind.
    - Shot 5: rob3 rounds the table end (358), shoves Quill with Cut_Give (357-366, PunchHit), then carries the sack out
      the door. Quill plays Cut_Startle and reels from (0.2,-1.6) to (3.4,-1.0), the left of the frame, then Cut_Shield
      again; the notebook stays in his hand. Before, the straight path (-1.4,1.2) -> (4.5,-13.5) went through him.
    - Seen in Studio (scrub 270 / 356-370 / 440-455), no console errors.
  * 0.1.198-remake (owner: "เพิ่ม Auto Run เข้ามาใน Setting"): Settings -> General -> Movement -> **Auto Run** (client
    setting `autoRun`, default off, saved through SaveClientSettings into p.settings.client like the other client
    settings; Settings.Load applies it on join).
    - `Controllers/Sprint`: with Auto Run on, `running` = MoveDirection >= 0.1 and not blocked (swim / flight / downed /
      vending / guard / climb, same `blocked`), so keys, the phone thumbstick and a gamepad stick all run. No W hold check.
      Stamina SprintPerSec still applies (0 today). Locomotion keeps the run animation (reads Sprint.IsRunning).
    - Walking still matters (MobAI HearSpeed 21: running is heard), so with Auto Run on a double-tap of W toggles
      `walking` (walk until you stand still for 0.6 s; the next start runs again). A third tap starts a new pair.
    - FOV push = `GameConfig.Sprint.AutoFov` (2, eased at rate 3) instead of Fov 6 at rate 8, so the camera does not
      pulse at every start. Off = the old double-tap W behaviour, unchanged.
    - Toggle uses UI.DarkToggle in its own Movement section after Graphics (visible without scrolling on PC + phone).
    - Seen in Studio on 0.1.201 (PC): ON = strafing alone runs at 26.9 (walk 17.4) with FOV +2 eased, W W walks,
      after standing still the next start runs again; OFF = the old double-tap. Esc on a game window opens Roblox's
      menu (GuiService.MenuIsOpen) which freezes movement: close windows with the X when testing.
  * 0.1.199-remake (owner: "when buying or building a ship and I'm short of wood etc., let the shipwright order it:
    charge it all together plus a fee"): Shipwright material order.
    - `GameConfig.Ship.MaterialOrder` = { Markup 0.25, NoOrder { MarineBadge, TreasureMap } } (earned faction tokens
      are never ordered). Unit price = ceil(ItemDB price x (1 + Markup) x AffinityService.PriceMult(player, OnIsland,
      "Shipwright")); OnIsland is the server-set attribute of the island you stand on (no island = x1).
    - `InventoryService.OrderQuote(player, cost)` -> { lines {id,name,qty,unit,total}, order, beli, total, have,
      markup, blocked }. `InventoryService.PayOrdered(player, cost, maxOrder)`: takes what you own, orders the rest and
      charges cost.beli + order in ONE AddBeli; refuses (nothing charged) when an item is NoOrder / unpriced, when the
      order now costs more than `maxOrder` (the total the player confirmed) or when Doubloons are short ("Not enough
      Doubloons: you need X (you have Y)").
    - `BuyShipPreset` and `BuildSave` take `order = true, maxOrder`; without it a short payment fails as before but the
      reply carries `data.order` (the quote). New request `ShipOrderQuote` = quotes for every preset (Buy tab).
    - Client: `UI.OrderConfirm(title, quote, onYes, yesLabel)` (UIKit) lists the missing items (qty, unit, line total),
      the ship's own Doubloons and the TOTAL with the fee %, your Doubloons (red when short, button greyed). Buy tab
      cards that are short show "With order: <total>" and a "BUY + ORDER" button; the builder's Save opens the card
      when the server answers with a quote ("BUY & SAVE"). `Panels.Shipwright({ tab = "buy" })` opens the Buy tab.
    - Launch has no material cost (a sunk ship's repair is Doubloons only) and repairs use kits, so only buy + build
      order. Ordered materials go straight into the ship (`paid` counts them), so taking the ship apart later refunds
      the materials themselves (the fee is lost). That makes TreasureWood buyable for Doubloons (15000 x 1.25).
    - Offline: tools/test.luau passes; ui_harness snaps panel_Shipwright_buy, order_confirm, order_confirm_short with
      no runtime errors. Not checked in Studio yet (lock held).

  * 0.1.201-remake (owner: "reset data in the Dev tab, type a name, it resets that player's data like the other
    commands"): Settings -> Developer section "Reset Data" (red) replaces the Player grid's "New Player" (Admin cmd
    `resetall` is gone, now `resetdata`). It uses the 0.1.112 Target Player box (empty = yourself) and asks first:
    devGrid entries take an optional c[4](targetText) -> question, shown with UI.Confirm before the request.
    Server (GuildWarService runAdmin): warn("[Admin] RESET DATA by caller -> target slot n") to the Output, then ship
    despawn, stall close, fruit removal, buffs cleared, PearlService.DevReset (Gems to 0, ledger "dev_reset"),
    DataService.ResetProfile (KEEPS receipts, perks, guildId + faction when in a guild, look, heritage, spins and
    __noSave; everything else = template(), so no origin / originWeapon / seenIntro), then the new
    `PlayerService.ReturnToMenu` (the MENU button's unload, now shared: close stall, despawn ship, leave shipyard +
    party, destroy the character, DataService.Release = save + free the lock, clear the Slot / Heritage / Boost /
    Origin / IntroOrigin attributes) and Net.Push(target, "ForceMenu", { reason = "reset", by }). Menu.lua handles
    ForceMenu: UI.CloseAll + Menu.Open + toast. Menu.Play on a slot without an Origin opens Menu.StartCreate, and
    OriginService.Apply sets seenIntro = false, so the intro cutscene plays again after the new pick. Only the slot
    being played is reset (other slots and the account's bought spins are untouched). Not checked in Studio yet
    (Studio lock held by S7 at the time).
  * 0.1.197 + 0.1.200-remake (S7, owner: "make the spawn after character creation match the story"): audit in Studio
    (0.1.196) = every Origin cut from the end of its intro to somewhere else: Castaway beach (320,145) vs Daybreak
    SpawnPoint (241,12) ~155 studs; Marine Cadet ~75 (stores vs Registrar); Bounty Hunter ~63 (wharf street vs Bounty
    Board); Outlaw ~40 and facing the other way (camp south edge vs Rattle Jack); Relic Seeker ~45, outside the library
    door vs in front of the Librarian INSIDE it.
    - Config/Cutscenes: each intro has `land = { at = {x, z}, look = {dx, dz} | lookNpc = role }` in the same anchor
      units as its shots (world = frame CFrame * (a * scale, 0, b * scale)).
    - `OriginService.SpawnCFrame`: landCFrame(o) first = raycast from y 600 (RespectCanCollide, Monsters + player
      characters excluded), never water / at or below SeaLevel + 0.5, 3 x 5.5 x 3 room box free of CanCollide parts;
      else rings of 8 at 3 / 6 studs; facing the lookNpc (WorldBuilder.FindNPC) or the look direction. The old spot in
      front of the Origin NPC stays as the fallback. Still first spawn only (`originSpawn`): skip = the same spot (the
      spawn happens before the intro), later logins use lastPos, knock-outs the home port. `O.LandCFrame(id)` + Admin
      `originland <OriginId>` (GuildWarService) teleport there for tests.
    - 0.1.200: since the real character now stands on the set where the last shot ends, the client Cutscene hides it
      for the intro: its BaseParts/Decals Transparency -> 1 (saved in ctx.ownTransp, NOT LocalTransparencyModifier: the
      camera's TransparencyController owns that on your own character), new descendants too, its billboards (PlayerGui
      nameplates adorned on it) disabled; crew followers (workspace.CrewFollowers) + pets (PetsFX) get LTM 1 + billboards
      off. Done AFTER the cast loop (the hero copy is cloned from the character). Restored on end / skip.
    - Studio (0.1.200): originland puts all 5 on solid ground (Rock / Grass / WoodPlanks / Grass / Grass); scrub to the
      last shot shows only the cutscene hero; clearing it brings the camera behind you at that spot with crew + pets
      back. Testing Outlaw with a non-Outlaw save on Rumhold triggers the WelcomeService gang (outsider) as designed;
      a real Outlaw is a local and is never welcomed.
  * 0.1.196 / 0.1.202 / 0.1.203-remake (S2 QA: a crew follower stood for ever beside a staircase): RecruitService
    follow walking, 3 fixes found one after another in Studio with a test tower (20 studs, steps 2 high x 3 deep):
    - 0.1.196: the tick's distance (up to 6.7 studs at 1.6x) is walked in `Crew.SubStep` 1.5-stud hops, each checked
      by stepGround from where the sailor stands (one long step sent the wall probe 2-3 stairs ahead).
    - 0.1.202: PathfindingService (AgentCanJump) plans jumps of about 7 studs, e.g. from the ground onto the SIDE of a
      staircase (6 up). planPath keeps the Jump waypoints (`f.pathJump`); stepTarget returns jump = true for them and
      stepGround then allows `Crew.JumpClimb` 7 instead of Climb 5. Walking straight stays at Climb 5, so a roof /
      cliff with no way up still makes them wait at its foot (0.1.192 rule kept).
    - 0.1.203: the path up runs along the very EDGE of the steps; one ray down missed the step and dropped them to the
      ground (up, down, re-plan, for ever). stepGround now finds the ground with `footGround` = a Spherecast of
      `Crew.Foot` 0.8 (only its height is used, x/z stay), falling back to the old ray.
    - Studio (0.1.203, Mikan): both followers walk up the staircase to the top in ~4-6 s; without stairs they walk to
      the foot of the tower and wait; behind a house with no path they wait where they are. Flying / death / fast
      travel checks of 0.1.192 were done on 0.1.195 (progress.md row 0.1.192).
  * 0.1.204-remake (owner saw z-fighting flicker all over the map): `tools/zfight_audit.luau` + DeFlicker fixes, World v67.
    - Audit: every Part / Wedge face of the baked World bucketed by direction (a direction and its opposite share a
      plane basis; "-0" in a key once split them and hid every contact), exact SAT-style polygon clip, gap measured at
      the overlap's centre. Categories FLICKER / UNDER (face points down) / SLIVER (< 0.1 wide) / SAME-LOOK (same
      material + colour) / HIDDEN (< 3% of the overlap visible: a solid part flush on it, or for real candidates a
      third solid block the overlap lies inside, e.g. wall tops inside the roof-line trim) / SOLID (opposite faces).
      ~2 min. Before (0.1.198 bake): 5957 FLICKER + 1452 UNDER. Now: 8 FLICKER + 54 UNDER.
    - DeFlicker (main pass): the lifted FACE moves out and the part grows by the lift, the opposite face stays (it
      used to push the whole part, so a part fighting on both opposite faces got +STEP and -STEP and never moved);
      bottom faces count too; exact rectangle overlap (SAT) instead of u/v boxes (turned islands); a face covered
      100% by flush solid parts is left out (lifting it grew the part into the one on top -> side-face strips; at 97%
      a house top kept fighting its corner posts in the uncovered corners); `task.wait` guarded (the Lune bake has no
      `task`: a pass over 2 s used to throw and the baked map shipped with NO DeFlicker at all).
    - Crimson Wall: built after the main pass, so WB.Build runs `DeFlicker.Run(RedLine, { step = 0.5, maxLift = 3,
      gap = 1.5 })` (seen from 300+ studs). Ledge tops sit 0.5 under their drum joint (flush, the drum was lifted into
      the one above: ~550 half-stud strip pairs). Ocean water starts / ends 2 studs inside the walls at DrawMinX /
      DrawMaxX / DrawMinZ (end faces flush with the wall's outer faces; also shifts the tile seams off the Forts tower).
      Shackle Reef boom chain sags 4.1 (3.8 put the lowest link's face on the sea surface).
    - Left: 8 FLICKER (river glass sides vs sand columns 14% in view, two pier posts crossing a turf column side at
      < 2 degrees, 2 wall drums, 1 CalmWater end vs a fallen block); UNDER 54 = chest lock bottom vs lid trim (gap
      0.012) + NPC hair vs hat bottoms. SAME-LOOK (31k) is skipped on purpose as before (same material + colour).
    - Runtime pieces checked by reading: Greenery / DressWorld place meshes (no flat coplanar faces), Ocean shore foam
      rings are transparent decals (sorted, no depth fight), avatars / NPC clothing go through Shared/Modules/Coplanar.

  * 0.1.205-remake (Reset Data checked in Studio on 0.1.204, Dev-tab lane, queue item 18): Studio here writes to the
    REAL DataStore (API access on; GV_Player_r1, slot keys p_<uid>_s<n>, slot 1 = old key), so the test used slot 3
    (it had no Origin) and never slots 1 / 2. Seen: empty box = self, "treezaa" (partial, lowercase) = self, UI.Confirm
    names the target, Cancel changes nothing, Yes -> title menu; store after: baseLevel 1, beli 1000, no origin, lock
    released; slot card "LV.1 NO ORIGIN YET"; PLAY -> Origin pick -> weapon -> intro (IntroOrigin set, HOLD SPACE TO
    SKIP); Output `[Admin] RESET DATA by Treezaa2 (1527424396) -> Treezaa2 (1527424396) slot 3`. Race kept (Cinderwing).
    Fixed: (1) toasts lived in GrandVoyageUI, which Menu.hideOtherGuis disables, so "Your data was reset" (and every
    UI.Toast while the title menu is up: Slot unlocked!, Could not start...) was never visible. UIKit now puts the toast
    holder in its own ScreenGui "Toasts" (MenuKeep, DisplayOrder 70, UIScale mirrored from rootScale); cutscenes
    still hide it (they disable every ScreenGui); the shipyard builder (UI.Root only) no longer hides toasts.
    (2) the title menu selects the most recently played slot and a wiped profile has no lastPlayed, so PLAY on the
    title went to slot 1 (the owner's main): resetdata now stamps lastPlayed = os.time() on the fresh profile.
    Both fixes rechecked live in Studio on 0.1.205 (toasts over the title, "SLOT 3 - LV.1 NO ORIGIN YET" selected, PLAY ->
    Origin pick).
  * 0.1.206-remake (owner: "the 54 pairs left under the chest locks too"): the last UNDER pairs of tools/zfight_audit.luau,
    World v68. 53 of them were the chest padlock: LockBody's bottom (1.25) sat 0.01 above the bottom of the upper dark
    wood band (1.24) and chests are built after DeFlicker, so nothing lifted it. LockBody now at 1.56 (bottom 1.29, inside
    the band), keyhole 1.52; the shackle legs (1.77..2.11) still run into the body. The 0.1.204 note's "NPC hair vs hat
    bottoms" was wrong: the 54th pair was a house doorstep (Kit house, both door variants) whose bottom was flush with the
    foundation's bottom, seen from below on the Honeyslope slope: doorsteps are now 0.55 tall at 0.225 (bottom 0.05 into
    the ground, top unchanged at 0.5). Audit after: FLICKER 8 (the accepted set from 0.1.204), UNDER 0.
  * 0.1.207-remake (owner: "a normal Roblox hotbar"): `Shared/Modules/Hotbar` (keys Fists / w:<uid> / Fruit /
    Toki:<Kind> / ShipBottle / SeaChart / EchoConch; Layout(p) = p.hotbar minus lost things + auto-placed core keys
    unless in p.hotbarHidden, fighting keys from slot 1, tools from slot 0 down; Held(p) = p.held, nil = old save =
    equipped weapon else Fists; Fights(p)). Server InventoryService `Hold` { key } (Fists unequips the weapon, a weapon
    key equips it through canEquip, Recompute + RefreshOutfit + FollowWeapon; persists p.hotbar first; char attr Held)
    and `SetHotbar` { slots, hidden }; EquipItem / UnequipItem keep p.held in step. CombatService `emptyHands` refuses
    Attack / Swing / CastSkill while nothing (or a tool) is in hand. SkillSets: tools left the Basic set,
    `ForHeld(p, key)` = fists / weapon -> Class set + Basic commons (max 6), Fruit -> set 2, Toki -> its set.
    Client Combat Held / Fights / HeldSkills / Hold / PressSlot (same key = put away, closes chart / bottle aim / conch),
    ActiveSet + BarId follow the held key, SetActiveSet kept for the Skills "Sets" tab. Hotkeys Slot1-10 (One..Zero)
    replace Set1-6, Backpack = Backquote, Race -> Minus, SwordStyle -> Equals (holding a weapon / fists slot key = the
    sword wheel). HUD: 10 slots on the main row (empty ones only while the Backpack is open, gap before slot 8, tools
    tinted). `UI/Backpack` (IconOf, Bind(slotFrames, keyOf), drag tiles / slots, tap = first empty slot or off).
    UIKit.ItemIconName: Slingshot-line items that fire "Sling" (Projectiles.Kind) use `w_Sling_<Grade>` (Y slingshot,
    gen_pixel_icons w_sling, uploaded through Studio MCP). Player texts: "hotbar 0 = Ship in a Bottle".
  * 0.1.207 checked in Studio (slot 1): key 1 = Fists (weapon unequipped, Brawler arts row), ` = Backpack, tapping
    Twig Slingshot put it in slot 2 with the new Y icon, key 2 equipped it (ammo button back), key 9 held the Sea Chart,
    no Output errors. Found: the weapon slot vanished after key 1 because the Profile push had no hotbar.
  * 0.1.208-remake (owner: "heal = green screen like the red one, a green heal aura, green + rising"):
    Controllers/HurtEdge has a second (green) edge set driven by heals of your own character (healLevel, fades 1.6x
    slower than hurt) and `HurtEdge.HealAura(char, k)` for every player character within GameConfig.HurtEdge.Heal.Range
    (150): Highlight GVHealGlow swells in 0.12 s and eases out, attachment GVHealAura at the feet with a PointLight and
    two ParticleEmitters (px_plus rising "+" in two waves, px_square cylinder-surface sparkles), all gone after 1.6 s.
    A gain shows only when >= Heal.MinHp and >= Heal.MinRatio (4%) of max HP and 1.5 s after the character spawned
    (regen ticks and respawn fills stay quiet). Also: PlayerService Profile push now carries hotbar / hotbarHidden /
    held (0.1.207 lost the weapon slot after key 1), Backpack hint in the pixel font (the ` glyph was missing).
  * 0.1.209-remake (owner: "slingshot: hold to stretch, longer = straighter / faster / stronger, release fires; aim
    at the cursor any direction; crosshair cursor; stretch + snap sounds; server-side damage/accuracy, charge clamped
    to the real hold; keep the 0.1.133 projectiles"): `Controllers/SlingCharge` (Ready = a Sling-kind weapon held
    ("w:" hotbar key), manual mode). LMB down (Combat InputBegan, before the hold-repeat path) = Begin: `SlingDraw`
    request (server stamps os.clock in CombatService slingDraw), SlingStretch sound (pitch 0.85 -> 1.3 with charge),
    looped `Sling_Draw` clip (runtime KeyframeSequence fallback until uploaded), BlkTick at full. LMB up = Release:
    SlingSnap / SlingSnap2 locally, `Combat.ChargedShot(nil, c)` (waits up to 0.6 s for the M1 gap, aims with shotAim
    at the live mouse point, sends Attack { aim, target, perfect, charge }). Server Attack for kind "Sling":
    c = clamp(min(data.charge, (now - t0 + Slack) / Time)), cfg = `Projectiles.Charged(cfg, c)` (speed x(1 + 0.9c),
    gravity x(1 - 0.7c), range x(1 + 0.6c)), damage x(1 + 1.0c), aim scattered in a cone of Spread x (1 - c) = 7
    degrees (spreadAim, uniform on the disc); no SlingDraw = c 0. fx.sling + fx.charge -> VFX weaponFX.Slingshot
    pebble branch (no flash / smoke / musket bang, snap for other players only, trail length + glow by c, full draw =
    Flash + Ring at the fork, impact size 2.4 + 2c). Crosshair.lua: a second reticle (dot + 4 arms, gap 14 -> 5 px,
    gold at full, charge bar) that follows GetMouseLocation while SlingCharge.Ready() and no window / Backpack is
    open; MouseIconEnabled off only while a reticle shows. Musket-named items keep the gun shot (Projectiles.Kind).
    Not covered: touch taps still fire uncharged (scatter 7 degrees); Auto Battle / locked-target shots (no pointer
    aim) fly uncharged without scatter, as before.
  * 0.1.208 checked in Studio (slot 1, night): Health 40 -> 125 from the server = GVHealGlow (FillTransparency down to
    0.60), GVHealAura (PointLight + 2 ParticleEmitters), green edge frames down to 0.63 transparency. MCP screen_capture
    lands ~1.5 s late, so the 1.6 s aura was checked by polling the instances from the client, not on a screenshot.
  * 0.1.210-remake: 0.1.209 never started a charge: Combat InputBegan passed input.Position (Vector3) to
    Combat.PickMob, which subtracts it from a Vector2 (error at Combat:696) -> Vector2.new(X, Y). The sling reticle
    itself showed and followed the mouse in that run.
  * 0.1.211-remake (owner: reference image "a crosshair like this, not too big" = thin ring + center dot; "when
    charging zoom in a little and a little camera shake"): Crosshair sling reticle = two ring frames (UICorner 1 +
    UIStroke Border: dark 3.5 px at 0.45 under a white 1.5 px) + a 3 px dot on a 6 px dark disc; ring diameter
    RING_MAX 22 -> RING_MIN 12 with ease-out charge, gold at full; arms + charge bar removed. SlingCharge binds
    GVSlingCam (RenderPriority.Camera + 2): an ADDITIVE FOV offset (cam.FieldOfView += new - old, like Sprint) eased to
    -Zoom x c(2 - c) while charging and back to 0 after, plus noise tremble Shake x (0.3 + 0.7c) studs (+ roll), and
    SlingCharge.Kick(0.06 + 0.14c) on release (decays 1.6/s). Only while CameraType is Custom.
  * 0.1.211 checked in Studio (slot 1): ring crosshair under the pointer, smaller while charging, gold at full;
    a full hold sent charge = 1 (shot t 0.18 s), a short click was clamped by the server; FOV 70 -> 62 while
    charging -> back to 70; no Output errors. Screens: docs/screenshots/0.1.211-sling-*.jpg. (That Play also hit a
    one-off "Script timeout" in ServerScriptService.Server while the runtime world rebuild took 82 s; a restart was fine.)
  * 0.1.212-remake Bounce Rocket (owner: "hold left/right mouse = wind up with a rubber stretch sound, release =
    launch forward far through the air and land, wind lines round the body", own name, prone-dash pose reference):
    `Controllers/BounceRocket` (Ready = fruit attribute Bounce + hotbar held "Fruit" + not seated / downed / flying /
    swimming). LMB down goes through Combat InputBegan (Rocket.Begin("L") before SlingCharge; a release shorter than
    MinHold 0.22 s = Rocket.Release returns false and Combat clicks as usual = a punch); RMB is its own InputBegan;
    Slingshot.lua RMB aim is skipped while Rocket.Ready(). Wind: Bounce_RocketWind loop (deep crouch, arms swept back),
    RubberStretch sound (pitch 0.8 -> 1.25), body turns to the camera, BlkTick at full. Release: direction = camera
    look flattened, dist MinDist 22 .. MaxDist 75, speed 60 .. 115 by charge, low arc peak Lift 6 x (0.6 + 0.4k),
    LinearVelocity + Freefall like Slingshot Launch, a wall ray ends it early; Bounce_RocketFly (body pitched -82 at
    the root, arms trailing), RocketWhoosh, VFX.Ring + Afterimages, `Rocket.WindLines` = 8 Trails on attachments in a
    ring round the HumanoidRootPart (disabled at the end, destroyed 0.4 s later so they fade). Landing: RocketLand at the
    ground, dust Ring + Smoke, SlingCharge.Kick camera bump, 35% momentum skid. Server CombatService "BounceRocket":
    fruit Bounce, Hotbar.Held = "Fruit", not seastoned / vending / downed, cooldown 2.5 x 0.85, finite dir -> FX
    "BounceRocket" { char, dir, t } (others draw the wind lines + whoosh). Movement only, no damage. New clips run
    from the runtime KeyframeSequence fallback (not uploaded).
  * 0.1.213-remake (owner: "remake all skill VFX prettier, as templates I can edit in Studio with my VFX plugin,
    Rojo must not overwrite, Thai how-to"): `Shared/Modules/VFXTemplates` = 16 default templates built in code (Burst,
    Smash, CrossSlash, WaveSlash, Tornado, Heal, Explosion, Smoke, Kick, SpinKick, Wind, AuraFire/Pink/Green/Yellow/Blue)
    from layered blocks (gather = inward anticipation motes, hit = glow swell + delayed star + sparks, ring, dust =
    follow-through rolling out, motes rising last), every NumberSequence fades in/out (no popping), Seed(overwrite)
    copies them into ReplicatedStorage.VFXTemplates (not managed by Rojo: ReplicatedStorage has no $path, so Rojo 7
    ignores unknown children there). Template = Folder (Replace, BaseRadius) with Parts Cast / Impact / Aura (Offset,
    Duration) holding ParticleEmitters (EmitCount / EmitDelay / EmitDuration attributes), Beams / Trails / PointLights
    (Duration). `Controllers/VFXKit.Skill(d)` (called first in VFX handlers.Skill, pcall): owner template else the
    default; Cast at the caster facing the target now, Impact at d.to after d.strike + d.travel, Aura follows the root;
    size + speed scaled by d.radius / BaseRadius (0.5..2.5); Replace = true skips SkillFX[d.fx] (Burst, Smash,
    Tornado, Smoke, SpinKick, Wind), false plays on top (CrossSlash / WaveSlash blades, Explosion bomb, Kick lines, Heal
    + Aura body glow). Lune check: all 16 build with valid properties. Thai how-to: docs/VFX-Templates.md.
  * 0.1.214-remake: Studio test of 0.1.212 + 0.1.213 (slot 1, Bounce given with Admin `fruit` + EatFruit, removed
    after with `removefruit`). Bounce Rocket: wind-up pose, launch, 8 wind-line Trails, LinearVelocity, Freefall ->
    Landed, landing ring, no errors; but a full charge covered 56 of 75 studs while the LinearVelocity lived exactly T
    (0.69 s): Studio's physics ran slower than real time under load. `BounceRocket.launch` now ends the flight on
    horizontal distance covered (`went >= dist`, arc s = went / dist), time only caps it at 2 T. VFX templates: Seed() in
    Edit made 16 templates (NOT saved: the owner saves the place); Stretch Pistol (fx Burst) spawned Cast at the
    press and Impact 0.30 s later on the strike frame in workspace.ClientFX; recolouring a template emitter during
    Play was used by the next cast (owner edit path works). Hotbar vanishing after the flight = the 0.1.x calm fade.
  * 0.1.215-remake (owner, via the coordinator: "put the PvP setting in Settings, not here"): the 0.1.136 PvP slot
    (left end of the hotbar main row + its spacer in the skill row) is gone. Settings > General starts with a PvP
    section: UI.DarkToggle on the PvPWant attribute -> Net "SetPvP" (same PvPService rules: ON at once, OFF after
    PvPOpen.OffDelay s without PvP damage, FORCED / SAFE untouched), re-rendered when the request was not taken, and a
    live "Now:" line from `Panels.PvPStatus()` (text, tone forced/off/safe/on/nil, short caption). Key L
    (Hotkeys "PvP") still toggles it from HUD. `HUD.pvpPill` = small pill under the compass (y 78, below the sailing
    nav label) shown only while PvP matters: ON / OFF countdown / FORCED (red, brown, blue in a safe plaza); hidden
    when plainly OFF. Panels cannot require HUD (HUD requires Panels), so the status helper lives in Panels.
  * 0.1.216-remake (owner: "let a tap on mobile charge the slingshot too"): touch screens charge the slingshot.
    `SlingCharge` touchInput(): TouchStarted not processed by UI (so not the thumbstick / buttons) and Ready() ->
    pending finger; still for K.TouchHold (0.2 s, within K.TouchMove 16 px) -> Begin, aim = the finger (TouchMoved
    updates st.aim), TouchEnded -> Release(finger pos); a drag before that = camera, no charge. TouchShotJustFired()
    (0.3 s) makes Combat's TouchTapInWorld skip the tap that can follow the same finger. `Release(screenPos)` falls
    back to SlingCharge.Aim() (Vector2 or function) then the mouse. HUD mobile attack button: InputBegan -> Begin +
    SetAim(Combat.SlingButtonAim) = State.target else findNearestMob(K.AutoAim 90) as a screen point (nil = screen
    center); the press ends in Activated or UIS.InputEnded of that input (finger slid off), whichever comes first,
    and a charged press never also calls AttackNearest. Crosshair: with no mouse the ring shows only while
    Charging(), at Aim() + GuiInset (the gui ignores the inset), else the screen center.
  * 0.1.217-remake (found testing 0.1.216 in the Device Simulator): a touch charge could stay stretched forever when
    the finger's TouchEnded never matched (two touches at once): Sling_Draw kept playing, Charging() stayed true, so the
    HUD attack button skipped Begin and every press fell through to AttackNearest (charge 0, aimed at the screen
    center = your own back = the ground at your feet). Fixes: `SlingCharge.Begin(input)` keeps the holding InputObject
    (finger or attack-button press); a Heartbeat watchdog releases the shot (at Aim()) as soon as that input's
    UserInputState is End/Cancel, and drops a pending finger that ended. HUD button: a stale slingTouch (already
    ended) no longer blocks it, and a stretch left by another finger is Cancel()ed and taken over; Activated also
    skips while TouchShotJustFired(). `Combat.SlingButtonAim` with nothing to aim at (or the mob off screen) = a point
    40 studs ahead along the flat camera look at chest height. Crosshair: the touch ring follows
    `SlingCharge.TouchAiming()` (charging with a finger/button aim), not `not MouseEnabled` (the simulator and touch
    laptops report both mouse and touch).
  * 0.1.218-remake (owner: "show the band stretching out to the hand, like a real draw"): `Controllers/SlingBand`
    draws, on every client for every character holding a slingshot, 2 rubber Beams (Terrain attachments) from the
    fork tips to a leather pouch Part pinned to the DRAWING hand (the hand not welded to the GVWeapon_Slingshot mesh;
    pinch point hand * (0, -0.45 Y, 0)), stepped on Heartbeat (after animation, no lag). Tips are measured on the
    mesh: one MeshPart 0.8686 x 0.2171 x 1.9, tips at part (+-0.37, 0, -0.868), the baked slack band's middle at
    z -0.66 (scaled with Part.Size). Strand width 0.1 * sqrt(rest / length) clamped 0.035..0.1 (longer = thinner).
    Draw start: the pouch is pulled out of the fork into the hand over 0.1 s. Release: 0.16 s snap through the fork
    to 0.55 past it along the shot line (ease out) and back (smoothstep), then hidden: at rest the mesh's own baked
    band shows (no band-less mesh: re-exporting Wep_Slingshot without it needs an upload with the API key).
    SlingCharge: Sling_Draw starts at weight DRAW_W0 0.4 and AdjustWeight follows the charge (ease-out) so the hand
    comes back as the band stretches (weights replicate). Others: CombatService SlingDraw sets char attribute
    SlingDrawAt = GetServerTimeNow() and draws the weapon at once (WeaponService.Draw: the slingshot used to appear
    only with the shot), the shot clears it, `SlingDraw {off = true}` = slack without a shot (SlingCharge.Slack():
    Cancel, the not-Ready stop, ChargedShot giving up / no aim); clients ignore a SlingDrawAt older than 10 s.
  * 0.1.219-remake (owner tested 0.1.217): (1) Bounce Rocket reworked: "like the first picture (rubber arms latched on a
    roof edge), but holding lets you launch; it stops at the chosen point now, I want it to fly PAST it, soaring".
    `Controllers/BounceRocket`: Begin = aim ray (mouse / screen centre with Shift Lock or no mouse, Range 90, GrabMin 6)
    -> both RubberArms latch (Slingshot.ArmsTo / Slingshot.LetGo now exported) + Bounce_SlingGrab, held until release
    (HoldMax 6 s = auto launch); no spot = Begin false (a left click punches, right click toasts "Nothing to grab
    there"). Release (>= MinHold) = "pull" at MinSpeed..MaxSpeed (70..135) straight at spot + normal*2 + up 3
    (Bounce_SlingFly) until the body passes it, then the hands let go and "soar": heading = the pull's flat heading
    (camera look if the pull was straight up), horizontal >= 0.8 x speed, vertical clamp(dir.Y*speed, 6, SoarUp 34),
    Gravity 60, ends MinOver..MaxOver (25..80) studs past the pass point, on ground (falling) or a wall. Wind lines +
    afterimages + whoosh at launch and at the pass + landing thud kept. Server "BounceRocket" now grab / go / cancel
    (CombatService): fruit in hand, range, cooldown; charge = min(client, (now - grab + 0.15) / WindTime); FX "Sling"
    grab / go (t = pass time, Slingshot's others-handler honours d.t) / cancel + FX "BounceRocket" (wind lines);
    `rocketGuard` samples the root every 0.1 s for the flight window and pulls it back to the last good spot when it
    leaves the envelope (flat reach = |to - start| + over + Slack 25, height <= max(to, start) + 5 + SoarUp^2 / 2G +
    Slack, step speed <= 1.6 x speed + 40). (2) Hotbar: tools are no longer placed from slot 0 down: Layout places
    Fists, weapon, Fruit, Toki, then SeaChart, ShipBottle, EchoConch in the NEXT FREE slot; `Hotbar.Migrate` (on load,
    p.hotbarV 2) clears tools from the last 3 slots of older saves once so they move up. `Hotbar.HasTool`: EchoConch =
    bag item; SeaChart / ShipBottle = owned unless `p.tools` is a table (then only keys set true): the C3 quest flow
    (S7) can set p.tools = {} for new profiles and p.tools.SeaChart / ShipBottle = true when the first quest giver
    hands them over; the bar picks them up in the next free slot by itself.
  * 0.1.220-remake (S4 lane, Fruits v3 F1, docs/Plan-Fruits-v3.md; owner answers 8 Dec in its sec 10): fruits have
    `line` = Body / Element / Beast (code ids); the names players see live ONLY in `Fruits.LineNames` (Paramecia /
    Logia / Zoan, owner's pick, One Piece words: IP exception not confirmed yet, so keep them out of every other
    Config file; test.luau fails on a `"Logia`-style string anywhere else). passiveText may use `{Element}` tokens.
    Fruit skills get `dtype` (line default, `Fruits.FruitDtype`, or the skill's own): Body = Blunt, Split = Slash,
    Phantom Hand = Pierce, Element = Element. PvP (CombatService.hitTarget player branch): `fruitBodyPvP` = held
    barriers (barrierBlocksFrom, now position based) block, Element bodies let player blows pass, Body lines shrug
    their `Fruits.BodyGuard` type (Bounce reflects shots for half), all by `Fruits.BodyChance(victim FRU, attacker
    WIL)`; Armament Toki / char attr `SeastoneWeapon` (for F5 Jitte / Edge) / victim in the sea / SeastoneUntil = no
    body. Willpower (`Fruits.Will`): WillDamageCut on fruit damage to players, WillControl scales fruit knock + the
    new Smoke Grip pull on players (`Combat.FruitControl`), FX `WillResist` (RESISTED / UNMOVED, unreliable);
    Body-line victims take +10% Element (`LineWeakness`). Bosses: fruit knock / slow / pull x `Will.BossCC` 0.5.
  * 0.1.221-remake (S4, Fruits v3 F2a): unlocks = each skill's `mastery` (1 / 10 / 30 / 50, Bounce Balloon 35) and the
    Space passive at `Fruits.Mastery.SpaceAt` 20. Use `Fruits.SkillOpen(p.fruit, skill | "Space")` for every check, never
    `mastery >=`: `p.fruit.keep[id]` holds what an older save had open (FruitService.migrate, p.fruit.v = SaveVersion 3,
    runs from SetAttributes). Player attrs FruitExp (HUD gauge) + FruitSpace (Flight / Slingshot / Barrier Steps /
    Slick Skate gate on it, client and server; Bounce Rocket is NOT gated). EXP: FS.OnCast only arms a cast, FS.OnHit
    (CombatService.hitTarget, magic == "fruit") pays `Fruits.HitExp` for up to HitsPerCast hits within 6 s; kills +6 as
    before. Eating a fruit shelves the current one (`p.fruitShelf[id]` = the whole fruit state, Fruit Points / nodes
    of F2b will ride along) and brings a shelved one back; RemoveFruit shelves too. `UI/FruitGauge` (HUD.Start builds it
    in a pcall, HUD.Layout places it: PC bottom-right, touch left of the attack button). Not seen in Studio yet.
  * 0.1.222-remake (S4, Fruits v3 F2b): `SkillTree.NodesFor` now builds nodes for fruit skills too (it skips Toki and
    non-fruit `mastery` skills). Fruit nodes live in `p.fruit.nodes[skillId]`, paid with Fruit Points
    (`Fruits.FruitPoints(p.fruit)` = floor(mastery / Points.Every 5) - p.fruit.spent); read them with
    `SkillTree.Owned(p, sk)` / `SkillTree.Points(p, sk)` (Effects uses Owned, so CombatService + the client cooldown
    pick fruit nodes up by themselves). PlayerService "BuySkillNode" has a fruit branch. Attr FruitPoints feeds the
    Skills / menu badge; Skills sidebar shows a FRUIT POINTS card. No refund / reset of fruit nodes yet.
  * 0.1.223-remake (S7, C3 Tutorial on the Origin islands; owner 8 Dec: "teach the keys in game", "the map + ship come
    from the first quest giver later"): `Config/Tutorial` (teachers, 7 training steps with key caps per PC / touch,
    teacher lines per Origin, Yard numbers) + `Config/Quests` prologue chains rebuilt: TU1..TU7<letter> training (Talk,
    Tut Jump x3, Tut Climb, Dash x2, Combo, Parry, Skill x2), then the island story, TU9<letter> = kill the island's mini
    boss (tutEnd), then a `kit` step (the teacher hands over the Sea Chart + Ship in a Bottle) and the sail step.
    Castaway trains on Daybreak with Rowan (T01 skipped; the kit comes when the main chain reaches T11; T03 / T04 pass by
    themselves after the training, `Tutorial.AutoPass`). Saves: `quest.pro.v` = Quests.ProVersion 2, QuestService
    migratePro maps old step ids (Quests.ProOld). `Services/TutorialService`: props per player in
    workspace.TutorialYards/<UserId> (wall; straw dummy + sparring dummy are static MonsterService mobs with onDamage
    that never die and only count their owner's hits; spots = rings around the teacher, flat dry ground, box check),
    no death while `p.tut.safe` (CombatService.DamagePlayer leaves 1 HP, "HANG ON!"), personal copy of the mini boss if
    the island's one is down for BossWait s, kit = `p.tools` ShipBottle/SeaChart (Hotbar.HasTool, 0.1.219 placement
    untouched) + p.kitPending (ShipService refuses SummonShip before it), accounts that finished once get
    "Skip the training?" (DataService.MarkAccount acct tutDone, Net "TutorialSkip"). Client reports the server cannot
    see: Net "Tut" {kind Jump|Climb} (server checks the step + a wall around you for Climb). GuardService parry fires
    QS.Event "Parry"; Dash is an ACTION_EVENT. `Controllers/TutorialHints`: card above the skill row (real keys from
    Hotkeys.Label, touch labels + a gold ring pulsing on the control), hides while the QuestDialog is open; sizes are
    explicit (nested AutomaticSize frames overlapped in the renderer); phones scale it 1.5x. Not done: rolling-crate
    dash, stamina-fail wall, Quests -> How to play, first level-up stats popup.
  * 0.1.224-remake (Studio test of 0.1.218 / 0.1.219 on the owner's save, Navy Branch 167): the band worked (2 beams 3.2..3.9
    studs to the right hand, pouch 0.14 from it, SlingDrawAt cleared on the shot) but 0.03 wide at full stretch could
    not be seen: width now clamp(0.16 * sqrt(rest / len), 0.075, 0.16). The rocket worked (latched 1.5 s on the eave,
    pulled +44 up to it, soared on to 110 studs from the start = 76 past the building) but the soar ended at `over`
    still 57 studs up and the body dropped straight down: past `over` the forward speed now bleeds off at
    Fruits.BounceRocket.Glide 4 /s while gravity arcs you down (flight time cap +3 s; server Slack 25 -> 45, guard
    window +2 s). Grabbing a wall / an eave underside: `clearPoint` probes down from 30 above, 2.5 inside the edge, and
    aims the pull 1.5 outside and 3.5 above the top it finds (was: straight at the eave = stuck under it). Soaring into
    a rideable slope (hit normal Y > 0.3, a roof / hill) projects the velocity along it (climb capped at SoarUp)
    instead of ending the flight.
  * 0.1.225-remake (Fruits v3 F3, docs/Plan-Fruits-v3.md sec 5 + 9): Config/Talents groups `fruit` (= fruit id, 4 cards
    each at need.fruitMastery 5 / 15 / 30 / 50) and `fruitLine` (Body: Iron Flesh, Second Skin; Element: Kindling,
    Formless; text tokens {Body} / {Element} -> Fruits.LineNames). `T.FruitAwake(t, profile.fruit)` = the card only
    counts while you hold that fruit / a fruit of that line (Meets offers it, Bonus / FruitMods use it); TalentService
    ctx carries `fruit = p.fruit`. Fruit cards carry `mod = { [skillId] = { field = delta } }`: `T.FruitMods(profile,
    skill)` adds the deltas to the skill's own fields (T.ModFields), `Combat.Upgraded(p, skill)` = SkillTree.Apply then
    setmetatable(mods, skill), used by CastSkill AND ChannelStart / StairsStart (those two skipped Skill Tree nodes
    before: Barrier Wall / Dome / Glass Stairway nodes now work). splash / slow / stun are read by every damage skill;
    other mod fields must already exist on the skill (test.luau F3 checks it). New derived stat `fruitBody` (Second
    Skin / Formless) adds to Fruits.BodyChance in CombatService.fruitBodyPvP. Pincer + Zoan cards wait for sea 2.

  * 0.1.226-remake (anim lane, anime key poses batch 1: Fists / Knuckles / Shoes): new stances (Fists_Stance, reworked
    Brawler_Stance + Cook_Stance, arms clear of the torso) and a standing-legs layer `Clips.Weapons[w].stanceLegs`
    (Fists_StanceLegs / Brawler_StanceLegs / Cook_StanceLegs, Idle priority, LowerTorso + legs): CharAnim plays it only
    while still, on the ground and not sitting, fading out on move (an Idle clip with legs froze the walk). Attacks are
    blocked anticipation -> strike -> follow-through -> recovery; M1 combo clips stay UPPER BODY ONLY (a clip naming
    LowerTorso overrides the stance crouch), full-body finishers (Backfist spin, Uppercut, kicks) name LowerTorso + legs
    with a matching crouch. Every `strike` time kept; swing_audit clean (Cook_AxeKick pins `trailLimbs = { "RightFoot" }`).
    The 17 changed clips carry `preview = true` (Anim builds them at runtime in Studio only; live servers keep the old
    ids) and the 4 new ones have no id yet: upload assets/anims (needs the folder approved for uploads), put the ids in
    Config/Animations + assets/anims/uploaded.json, then drop the preview flags. Pose previews: tools/export_pose.luau
    now takes "A+B@t" (A wins, B fills missing parts; label framed gold on A's strike), tools/render_pose.py is plain
    Python (Pillow only) with a ground line. Slingshot clips belong to the Hotbar lane (0.1.209-0.1.219): ask first.
  * 0.1.227-remake (S7, cutscene fixes; owner 8 Dec: "real-world objects, our character and the map's NPCs are in the
    cutscene shots", "the hero's animation is not smooth: proper keyframes + blocking from the storyboard", "bring the
    facial expressions"): Controllers/Cutscene now SWEEPS every 0.25 s for the whole intro (one pass at the start missed
    a respawn, gear scripts writing Transparency back, things streaming in): own body (Transparency, restored), other
    players, every NPC / Recruit / CrewFollower / ShipCrew / Chest / CursedFruit tag, Monsters, CrewFollowers, PetsFX,
    TutorialYards (LocalTransparencyModifier; tags, prompts, beams, particles off). Set clearing: per land shot a circle
    (actors' + props' spread + 4, 7..24 studs, `clear = n | false` on a shot) hides small standing map props in
    World/<island> + Handmade (models <= 14 studs across that stand on the ground; loose parts only <= 5 x 8 and never
    inside a big model, so house walls stay). Motion: paths are Hermite curves (Catmull-Rom through keys, ease at
    holds, half speed at the ends; `linear = true` keeps straight segments: the paper ball); a new actor clip blends in
    over BLEND 5 frames from the held last pose of the one before (clip key 4th field "cut" snaps). Hero clips
    re-blocked (lengths + strike frames kept): Cut_Thrown, SwimReach, Receive, Startle, Leap, TakePoster, Throw, Counter,
    SitSurprised (no longer looped: the head snapped every 16 frames), ReachKeys; Cut_SitFallen / SitGlare / PointDown
    loops now end on their first pose (test.luau checks every looped Cut_* clip). Faces: actor `expr` tracks (39 keys,
    names in the Cutscenes header) call the F7 face module through faceHook (Shared/Modules/Faces or Controllers/Faces,
    Set(model, name, opts) / Clear(model)); nothing happens until F7 lands. All Cut_* clips still run from the runtime
    build (preview = true), none uploaded yet. Admin `prologue <Origin>` now starts the C3 chain version (and `off` gives
    the kit back).
  * 0.1.228-remake (Fruits v3 F4, docs/Plan-Fruits-v3.md sec 6): `Config/FruitSpots` is GENERATED by
    `lune run tools/fruit_spots.luau build/GrandVoyage.rbxl` from the baked map (re-run after a map change; hand spots go
    in `S.Extra`, which the generator keeps): per island peak (highest open-sky natural top, area >= 16), tree (roots of
    the tallest BroadTree / Pine / Palm above the waterline, on the side facing the middle), shore (open-sky sand
    farthest from the middle), 40 studs apart; Barracuda has no trees / sand = 3 peaks. MobZones (built at server
    start) marks den mouths `FruitSpot = "den"` and grove stump hollows `"hollow"` with `SpotAt` (attributes only, no
    WORLD_VERSION bump). `FruitService.SpawnTreeFruit(spotId?)` picks a spot, rays 4 up -> 12 down for ground (not
    Water, > 1.5), else the old random island ground; returns m, island, spot. `FS.Rumor(player, islandId)` = the
    Tavern keeper's line while a fruit is out (NpcTalkService.OnTalk, role Tavern): Fruits.SpotWords[kind] in
    Fruits.SpotRumor, island by name only if Charts.Known for that player, else "an island to the <dir>" / "this
    island". Wither: TreeLifetime - Drops.WitherFor -> attr Withering, server lerps colors to brown + ScaleTo 0.7,
    client FruitAlert sputters the light. Boss fruit drops: every player with GearSets.MinShare (MVP always) rolls
    `Fruits.BossChance(def.level)` (Drops.BossByLevel 1 / 2 / 3 %), was MVP-only 2%. Dev tab Cursed Fruits ->
    Next Fruit Spot (`spawnfruit next`: each spot in turn, lands you beside it, says NO GROUND if the spot is gone).
    Not done from sec 6: the Beast x3 sea-boss bonus (sea 2), SeaWeights per sea (one sea for now).

  * 0.1.229-remake (anim lane, anime key poses batch 2: Sword / DualSword / TriSword): Sword_Stance (side-on, blade
    at the foe, free hand raised behind) + Sword_StanceLegs, Dual_Stance (low "wings") + Dual_StanceLegs; TWIN has no
    LowerTorso / legs any more (the old Dual_Stance named legs at Idle priority and froze the walk). Cuts reblocked with
    an extra "fire" key (torso ahead of the arm, wrist cocked) before the strike and a follow-through key after it;
    the wrist (RightHand / LeftHand) carries the blade angle: blade horizontal for the backhand = hand rx -70, cocked
    over the left shoulder = hand rz -70 (rx -/+ on a raised arm tips the blade down / up). Dual_Cross legs kept close to
    the crouch so SwingPlan.StrikeLimb picks the hands (a big leg change in the 0.15 s before the strike hands the
    trail to a foot). Strike times unchanged, swing_audit clean, Twin Rush windows match hitEvery 0.11. preview = true on
    the 9 changed clips; Sword_StanceLegs / Dual_StanceLegs have no id yet. tools/export_pose.luau: "Clip@t:Weapon"
    draws the weapon as boxes from the WeaponService DRAWN mount + AssetService.WEAPONS size / grip.
  * 0.1.230-remake (S7, Studio check of 0.1.227): monster nameplates + HP bars still floated over the Marine Cadet
    chase shot: they sit inside the monster models and CreatureAnim switched them back on, so the cutscene sweep now
    keeps every GUI it switched off OFF each sweep, and hides every BillboardGui outside the cutscene (not only the
    always-on-top ones; the map's own sprites under World, like the Red Line mist, stay). workspace.Ships (NPC ships +
    their HP bars) is swept too. Checked live in 0.1.227: own body 0/256 parts visible, map NPCs 0/81, monsters 0/165,
    no live humanoid on screen in the Bounty Hunter market shot.
  * 0.1.231-remake (hotbar/VFX lane; owner's corrections to the Bounce Rocket controls + a hotbar rule):
    BounceRocket: arms only with the Bounce fruit HELD (Combat.Held() == "Fruit"); RMB held = `aiming` (Rocket.Aiming;
    marker = neon cube "RocketAim" + Cylinder ring "RocketRing" with its X axis along the surface normal, in ClientFX;
    red when out of reach or on cooldown); Combat's LMB path calls Rocket.Begin("L") when Rocket.Aiming() (before the
    Fights check, so an aimed click never punches; nothing to grab / cooldown = a toast). Release: held < MinHold =
    PULL (k = 0, MinSpeed, waypoints aimAt -> onTop: clearPoint now also returns the point on the ledge top a step past
    the edge, so a wall pull ends standing on the roof; done("stop") = no momentum), else the old pull + soar + glide.
    The "go" request waits until 0.12 s after "grab" (Net.Handle interval 0.1 refused a quick tap's go). Buttons:
    "L" mouse, "K" the Sling hotkey (Slingshot.lua's Hotkeys.On("Sling") hands it to the rocket when Rocket.Ready),
    "T" touch (HUD ROCKET button, rocketHolder placed in HUD.Layout left of the Fruit Mastery tube; touch aims at the
    screen centre and shows the marker there all the time). Slingshot Launch canUse now needs the fruit held and not
    Rocket.Ready, i.e. it no longer runs on its own; server "Sling" refuses unless Hotbar.Held == "Fruit".
    Server "go" takes `pull = true`: k = 0, over = 0, guard top = +8 instead of the soar arc.
    Hotbar: `WeaponInfo.Category(def)` = "ranged" when Projectiles.Kind fires (Slingshot, guns by name, MedKit powders),
    else "melee"; `Hotbar.CatOf`, `Hotbar.OneEach(p, slots, keep)` (keeps slot `keep`, else the first of a kind, returns
    the dropped keys); Layout runs it and only auto-places a weapon whose kind is not on the bar; Sanitize returns
    (slots, dropped) and SetHotbar marks dropped ones hidden; Backpack.Place runs OneEach keeping the new slot and
    tapTile puts a weapon into the slot of its kind; Migrate -> p.hotbarV 3 (the 0.1.219 tool move still runs for v1).

  * 0.1.232-remake (anim lane, anime key poses batch 3: Hammer / StormBaton): Hammer combo is now Sweep (L -> R) /
    Hammer_Backswing (R -> L, new, strike 0.2 like the Sweep) / Sweep / Smash; Hammer_Stance (maul on the shoulder) +
    Hammer_StanceLegs, Baton_Stance (staff levelled at the foe, STAFF now names UpperTorso / Head / RightHand) +
    Baton_StanceLegs (cat stance). Baton M1 clips no longer name LowerTorso: an Action clip turning LowerTorso without
    the legs pops the hips back to standing height over the standing-legs crouch (feet sink); finishers name every leg.
    Maul / staff angle: arm crossed to the left + hand ry +70 = cocked back, ry -70 = pointing forward; arm out right +
    hand rx -70 = flat. Hammer_Smash is also the club monsters' attack (MonsterLooks attack = "Hammer_Smash"): strike
    0.26 kept. Baton_Strike / Baton_Twirl start and end on STAFF, so they changed too. preview = true on all 13;
    Hammer_Backswing / Hammer_StanceLegs / Baton_StanceLegs have no id yet. Strike times kept, swing_audit clean.

  * 0.1.234-remake (anim lane, anime key poses batch 4: MedKit / Powder Pouch): Med_Stance + Med_StanceLegs (the Doctor had
    no stance), combo Med_Toss / Med_Fling (new side-arm whip) alternating, both strike 0.17 (VFX Burst Tonic flask
    timing and the Adrenaline / Burst Tonic / Scalpel skills read Med_Toss). preview = true on Med_Toss; Med_Fling /
    Med_Stance / Med_StanceLegs have no id yet. Slingshot clips left alone (hotbar lane owns the charge / shot clips).
  * 0.1.233-remake (S7, Studio check of 0.1.230): the Gull Thief nameplates still floated over the Marine Cadet chase
    shot: Readability.updateMobs sets every monster Nameplate.Enabled each RenderStepped (nearest 3 / hurt / target),
    after the cutscene's Heartbeat sweep. Cutscene.Play now sets a LOCAL player attribute `InCutscene` (cleared at the
    end) and Readability keeps monster plates off while it is set. Seen: MarineCadet@346 / @440 = 0 billboards outside
    the cutscene. Any other per-frame GUI that must stay hidden in intros should read `InCutscene` too.
    C3 seen on the Marine Cadet prologue (Admin prologue): walk to Instructor Halyard (close-up dialog), yard props
    (Straw + Sparring Dummy, climb wall), hint card 1/7 (WASD / Right-drag / Wheel) and 2/7 (W W / Space, 0/3), Jump x3
    -> Up the Wall. Not played through: climb, dash, combo, parry, skill, mini boss, kit hand-over. Studio MCP note:
    execute_luau resets Camera.CameraType to what it saw when it ran (it left a Scriptable camera behind once), and
    MoveGuard pulls back a client PivotTo teleport: walk with Humanoid:MoveTo in tests.
  * 0.1.234-remake (Fruits v3 F5a-1 Sea's Favor, docs/Plan-Fruits-v3.md sec 7; the Doctor key-pose lane also shipped
    as 0.1.234 in the same minute, place rebuilt with both): `Fruits.HasFavor(p)` = p.seaFavor ~= false, no p.fruit,
    no shelved fruit (old saves need no migration); EatFruit sets p.seaFavor = false (toast). `Fruits.Favor` = SwimSpeed
    1.2, Breath 1.5, SwimStamina 1.5, PointEvery 10. Player attrs SeaFavor / FavorPoints (PS.SetAttributes), client
    view `seaFavor` + `favorSpent`. Swim: WalkSpeed / dive / rise x favorSwim(), maxBreath x Breath; server breath check
    mirrors it; Stamina.regenNow x SwimStamina while swimming. Skill Tree: every non-fruit skill gets FV1 (needs P2 or
    H2: +10% power, or CD -10% on utility skills) + FV2 (needs FV1: CD -10%, SP -10%), `favor = true`, paid with
    `Fruits.FavorPoints(p)` = floor(baseLevel / 10) - p.favorSpent (decision: a separate pool instead of real skill
    points, so eating a fruit can take the perk back cleanly; ST.Points(p, sk, node)), hidden by `ST.NodesOf(p, sk)`
    and ignored by ST.Effects once the Favor is gone; Panels slots FV1 / FV2 on a third ring (teal, SEA I / SEA II),
    FAVOR POINTS card, badges count FavorPoints. Talents group `favor` (T.FruitAwake(t, fruit, favor); TalentService
    ctx.favor): Deep Lungs (breathPct), Tidewalker (swimPct), Long Swell (seaTimePct; "Sea Legs" was taken by a
    Navigator card), Clear Mind (clearMind: WIL x1.25 in WillDamageCut / WillControl / BodyChance), Salt Blood
    (vsFruit +10% vs fruit users), Fruit Breaker (fruitBreaker 0.5: halves a fruit body's chance against you). Attrs
    BreathBonus / SwimBonus / SeaTimeBonus. Eat confirm warns "You lose SEA'S FAVOR forever". Not yet (F5a-2): Seastone
    for every non-fruit player, Seastone Jitte, Seastone Edge, bracer icon, Arts nodes from seas 2-3.

  * 0.1.235-remake (anim lane, anime key poses batch 5: Slingshot): Sling_Stance (side-on, fork out in the LEFT hand,
    right hand cocked by the chest) on its own SLING_GUARD table (Sling_Shoot still starts from SLING_READY) +
    Sling_StanceLegs. Sling_Draw / Sling_Shoot / Bounce_Sling* / Bounce_Rocket* are the hotbar lane's: untouched.
    SlingCharge blends Sling_Draw (Action) over the stance by weight; SlingBand reads the fork weld for the pouch hand.
  * 0.1.236-remake (S2 QA, owner: the title said "SLOT 1 - NEW CHARACTER" over a Lv70 save): Menu.slotLine read
    `slots` before MenuSlots answered. Until then it now says LOADING YOUR CHARACTERS..., and COULD NOT LOAD - PRESS
    PLAY TO RETRY if the load gave up (MenuSlots now tries 10 times over ~30 s, was 5 over ~10 s). PLAY while the
    slots are unknown toasts "Loading your characters..." (and retries a failed load) instead of starting slot 1
    blind, which skipped the empty-slot / Origin-pick checks.
  * 0.1.237-remake (Studio check of the Fruits v3 lane on the owner's slot 1, Bounce Mastery 100): FruitPoints 20,
    SeaFavor off (fruit user), MAX Mastery tube bottom-right, no errors. Fruit Spots: 43 live (36 from FruitSpots + 7
    den / hollow from MobZones). 9 of the 36 baked spots had no ground under them in the world the GAME builds (the
    Lune bake and the runtime build differ on coastlines: shores at y 3.3 over the sea floor, trees over a dip):
    `spotGround(pos, middle)` now, when the short ray misses, casts from 80 up and steps 6 studs toward the island
    middle (max 14 steps), passing through EnvProp / Greenery canopies, ground must be above 1.5, not Water, below
    pos + 25; all 36 resolve on sand / rock (checked live). Dev `spawnfruit next` used a bare PivotTo that MoveGuard
    pulled back (5 strikes): now PlayerService.TeleportTo(player, cf, true), sticks (7-10 studs from the fruit).
    A natural spawn 60 s after start replaces a dev fruit (one fruit per server). Not seen yet: tavern hint, wither,
    Favor nodes on a fruitless save, fruit Talent offers, PvP fruit bodies (S2 2-player).
  * 0.1.238-remake (Fruits v3 F5a-2, owner answer 8): Seastone for everyone WITHOUT a fruit. Items SeastoneBracer /
    SeastoneShackle lost `faction = "Marine"`; `FruitService.SeastoneOf(player)` = { seal = best equipped
    `seastone = { chance, seconds }` (a non-Marine capped at Fruits.Seastone.Anyone = 15% / 2 s; Marines keep the
    piece's 20-35% / 3-4 s), edge, pierce }; TrySeastone uses it for any attacker. Cuffs stay Marine-only (MarineService).
    `ItemDB.IsSeastone(entry)` (def.seastone / def.seastonePierce / entry.seaEdge): fruit users cannot equip it
    (InventoryService canEquip x2) and EatFruit refuses while any is worn ("Take off your Seastone gear first").
    **Seastone Jitte** (SeastoneJitte: StormBaton type, typeLabel Jitte, Epic Lv40, `seastonePierce`, seastone 0.2/3):
    block model BladeModel form "Jitte" (wrapped grip, brass ring pommel, eight-sided slate rod with pale rings, side
    hook on +Y); WeaponService BLADE_MODE now maps StormBaton / StormBatonPack to drawn / sheathed when the item has a
    `blade` spec (plain batons untouched) and the holstered Jitte hangs at the right hip at the sword angle. Never
    reference the One Piece jitte holder (owner). **Seastone Edge**: InventoryService "SeastoneEdge" (near a
    Blacksmith, 3 Seastone Shards + 20k x SmithMult, weapons only, not on a fruit user) sets entry.seaEdge (kept
    through enchant / refine); the Enchant tab shows a SEASTONE EDGE button top-right (badge once set) and the tooltip
    a teal line. CombatService: the old `SeastoneWeapon` attribute (never set) is gone; fruitBodyPvP rolls the body as
    before, then a Jitte (every line) or an Edge (Element line) cancels it and the victim gets a "SEASTONE!"
    WillResist pop. Barriers (Ward) still block the Jitte. Elite Marine drops: SeastoneShard 12%, SeastoneJitte 0.2%.
    SeastoneShard icon = relic_shard stand-in. **Seastone Bracer icon redrawn** (owner: quilted black leather,
    brass rivets, embossed flower, buckle straps, Seastone slate): 32x32 pixel art drawn in
    `tools/icons/seastone_bracer.html` (JS -> SVG rects, headless Edge screenshot with a transparent background; no
    Blender / Python on the owner PC), uploaded through the Studio MCP upload_image (served from a Lune net.serve on
    localhost) -> Icons acc_SeastoneBracer 76148035793398. test.luau block "fruits v3 F5a-2". Not seen in Studio yet.

  * 0.1.239-remake (anim lane, hit feedback; owner: hit spark on every hit, a sword slash through the target along
    the swing, a little screen shake): `Controllers/HitFX` (called from VFX handlers.Damage at the strike frame, also with
    damage numbers off) plays templates HitSpark (contact point = where a line from the attacker's chest enters the
    victim's bounding box, faces into the target, k = 0.75 + log10(dmg) * 0.3, x1.35 crit, colour VFX.KindColor) and,
    for blades, HitSlash (beams From/To along +X = SwingTrails.LastCut(char).dir projected off the blow direction;
    a level cut without a fresh cut; attachment X stretched by the target's size). Damage FX now names the attacker:
    toPlayer payloads carry `by` (monster model / PvP attacker's character), `src` (PvP attacker UserId -> attacker
    shake + style meter in PvP) and `cut` (monster dmg type "slash"). VFXKit: `Tint` attribute (0..1) colours
    pieces per hit, Beam `Sweep` / `FadeOut`, PlayPart/Play opts { tint, len }. SliceLine dropped from the blade
    weaponFX (HitSlash replaces it); the non-crit damage flash is the spark now. Settings.screenShake (slider, 0..1)
    scales CharAnim.addShake: attacker 0.14 / heavy skill 0.3 / crit 0.4, victim 0.22 + share of max HP (cap 0.6).

  * 0.1.240-remake (anim lane): 0.1.239 seen in Studio (sparks on mob->player and sword->mob hits, HitSlash beams sweep
    + fade, no errors; Sword_Stance + StanceLegs from runtime preview clips, legs drop on walk). The spark's px_glow Flash
    bloomed white with several targets: Flash 3.6 -> 2 studs (start transparency 0.35), Star 2.8 -> 1.9, light 2.5 -> 1.4,
    HitFX k = 0.7 + log10(dmg) * 0.22 capped 1.45 (crit x1.3). execute_luau note: client templates can be swapped live in
    ReplicatedStorage.VFXTemplates on the Client datamodel (shared instances), handy for slowed screenshots.
  * 0.1.241-remake (S2 QA): 0.1.236 checked in Studio on 0.1.239: the title said LOADING YOUR CHARACTERS... through
    the ~55 s first Play (world rebuild v61 -> v68), then SLOT 1 - LV.70 MARINE CADET. The CHARACTER screen had the
    same problem (every card EMPTY SLOT + CREATE while loading): Menu refreshSlots now shows LOADING... (or COULD NOT
    LOAD) on dark cards with PLAY / CREATE hidden until MenuSlots answers; LoadSlots refreshes the cards at start and on
    failure. Not replayed in Studio.

  * 0.1.242-remake (anim lane, Shift Lock locomotion; owner: face where Shift Lock faces, lean toward the move): ShiftLock
    already turns the body to the camera (RotationType CameraRelative). New clips (preview = true until uploaded):
    Loco_StrafeR / Loco_StrafeL (side-steps, legs + hips only, 1.8 s like Loco_Walk), Loco_Back (the walk gait with the
    legs reaching back), Loco_LeanF / Loco_LeanB (torso pitch). Controllers/Locomotion: only while `decoupled`
    (RotationType CameraRelative or Humanoid.AutoRotate off; the normal camera is untouched), the move in body space
    weights StrafeR / StrafeL / Back (Movement priority over Animate's Core walk), each phase-locked to Animate's
    WalkAnim/RunAnim track (TimePosition resynced past 6% drift, speed = walk speed), and the existing Loco_LeanL / LeanR
    now also tilt toward a sideways move (on top of the turn lean); LeanF / LeanB pitch forward / back; the sprint lean
    only follows the forward part of the move.
  * 0.1.243-remake (Edit Character lane; owner: beards + scars, more hair / eyes / mouths, smaller finer hair blocks):
    Looks: categories BEARD (`L.Beards`, 15, colour key beard1 -> falls back to hair1 in L.Color) and SCARS (`L.Scars`,
    15, (L)/(R) pairs), keys beard / scar in `L.Limits` (STYLE_LIMITS untouched so L.Random keeps its draw order);
    hair 29-40, eyes 26-37, mouths 21-32 (gen_faces.py: pupil 'diamond', `tears`, closed 'dot' / 'squint', 12 mouth
    kinds; ids in FaceImages). L.BALD = 28. L.Random(rng, classic): classic = old ranges only, no beard / scar
    (Recruits.Look passes true so hired sailors keep their seeded looks); otherwise skips Bald, beard 30% / scar 15%.
    `Shared/Modules/FineVox`: 16 cells per head side (f = H/16). Old 8-grid hair is refined by FV.FromCoarse (2x2x2,
    bevel where 2+ open sides, jagged hanging tips, strand points, dark streaks v=4) + FV.Shine (light band on top);
    new styles are FV.HAIR functions; FV.Coarse gives the 8-grid stand-in the race parts read. Beards = FV.BEARDS
    (mustache row Y 4, mouth hole X 6-9 / Y 2-3 always open, never inside hair cells), stubble + scars = plates on a
    32-grid (FV.Stubble / FV.SCARS, FV.Rects merge), 0.045 / 0.058 in front of the face (over the decals, under beard
    blocks). VoxelChar: fine boxes emit with a 5th arg `true` -> buildAll keeps them out of Coplanar.Fix (O(n^2), and
    the grid never overlaps). Part names on Limb Head: Hair / Beard / BeardBead / Stubble / Scar (S4 face system told:
    swap decals only, never hide or tint those). LITE (NPC crews, non-hair creator tiles) keeps the coarse hair when the
    style has no fine version. Head part counts: ~50-250 (Afro ~470). Menu: sidebar 9 categories (spacing 6, 40 px),
    TILE_VIEW beard / scar. ModelFactory NPC_LOOK takes beard / scar names. tools/export_char.luau `heads <cat> [a] [b]`
    = close-up sheet (2 views per option) for render_parts.py. Offline checked (test.luau, ui_harness, selene,
    Blender sheets docs/screenshots/editchar243_*.jpg); Studio check pending.
  * 0.1.244-remake (Fruits v3 F6, Plan-Fruits-v3 2.3): a 5th move at Fruit Mastery 75 for every fruit (skill set 2
    holds 6, key X). Config/Fruits: F_CinderRain (Blaze GroundAoE `strip` 30: CombatService areaTargets = within
    `radius` 6 of the 30-stud line through the spot along the cast direction, 6 ticks, fire burns as every Blaze hit),
    F_SmokeCage (Haze GroundAoE `cage` 3: who is inside when it closes goes in `cageZones`; a Combat.Start loop every
    0.15 s shoves monsters back from the rim (Knockback from outside) and Knock-pushes players inward x their
    Willpower k (fruitControl at close); bosses never caught), F_PrismLance (Ward Ranged pierce `line` 4 + `wall` 6:
    `barrierWall` = an anchored CanCollide glass Part 10x7x1.2 in workspace.FruitWalls at the end of the flight,
    grounded by a ray on World / Handmade / VoxelTerrainTest, fades after 6 s; Ward barriers still hold), F_SkyHurl
    (Split Melee range 30 hits 2 x 0.95 s, `hurl` 16: MonsterService.Hurl = LinearVelocity up 0.35 s, hang 0.25 s,
    down x1.2 (bosses / scale >= 2 / static / sea / chained: false, they just take the hits); players: Knock up 62 x k
    then down 120 after 0.6 s), F_RicochetSlide (Slick Dash `chain` 5 `chainRange` 20: after the first slide, the
    server picks the nearest unhit target, pushes SkillDash speed 70 and a Skill FX with `bounce` = n, which also
    replays the slide clip on the caster). Gear 3 (the Mastery 75 form of Pump Up) has `anim = "Bounce_Gear3"` (new
    AnimClips clip: thumb blow x2, arm up, deep-crouch slam, strike 0.82; NOT uploaded: no API key / Python here, so
    Shared/Modules/Anim builds it at runtime) and CharAnim plays a form's own `anim` (fxData.form); FruitFX.F_Gear3:
    air puffs at the mouth, both fists swell into giant fists that follow the hands for the buff, two shockwave rings
    + dust on the slam. FruitFX handlers for all five moves (ash cloud + falling cinders + scorched tiles; smoke
    pillars closing in; flying glass lance + shards; detached fist that lifts and slams; oil trail + splash per
    bounce). test.luau "fruits v3 F6" (unlock table now 1 / 10 / 30 / 50 / 75). Not seen in Studio yet.

  * 0.1.245-remake (anim lane, uploads): the anime weapon clips of 0.1.226 / 0.1.229 / 0.1.232 / 0.1.234 / 0.1.235
    (51: Brawler_* + Fists_* + Cook_*, Sword_*, Dual_*, Hammer_*, Baton_* incl. Strike / Twirl, Med_*, Sling_Stance(Legs),
    Bounce_Gatling) uploaded as Animation assets owned by 1527424396 (open_cloud_invoke POST /assets/v1/assets from
    assets/anims, then GET /assets/v1/operations/{id}); ids in Config/Animations + assets/anims/uploaded.json (sha1 of
    the uploaded .rbxm), `preview = true` dropped from them. Old ids of the same names are replaced. Still preview
    (not uploaded): Loco_StrafeR/L, Loco_Back, Loco_LeanF/B (0.1.242, waiting for its Studio check) and the hotbar
    lane's Sling_Draw / Sling_Shoot / Bounce_Sling* / Bounce_Rocket* clips.

  * 0.1.246-remake (anim lane, ranged hit marker; owner: a hit marker when a ranged weapon's shot lands): the M1
    request marks hopts.shot when WeaponInfo.ShotOf fired a shot; hitTarget then Net.Push(attacker, "HitMarker",
    { crit, kill, blocked, pvp, pos }) after the damage is applied (monster: kill = mob.dead or hp <= 0; player: not
    alive) -> reliable, the shooter only, never on a miss (a deflect / dodge / parry returns before it). Splash hits
    do not mark. `Controllers/HitMarker` clones the 2D template VFXTemplates.HitMarker (Folder + Frame "Marker", four
    rotated bars with a dark UIStroke rim; Tint = true pieces take the colour; folder attributes Duration /
    KillDuration / Pop / CritScale / KillScale / CritColor / KillColor / HeadColor / BlockedTransparency / Sound /
    Pitch / Volume) onto its own ScreenGui (DisplayOrder 31, over Crosshair 30), at the crosshair: screen centre
    under LockCenter, SlingCharge touch aim, the mouse, else the target projected; follows it while it shows. A new
    hit replaces the last marker. Tick = BlkTick (kill: deeper + doubled). Head shots are not tracked (d.head ready).
  * 0.1.247-remake (Edit Character lane): 0.1.243 seen in Studio on 0.1.244 (computer-use shots of the Studio window;
    the MCP capture leaves the 3D preview blank): BEARD / SCARS tabs + tiles, Full Beard + beard colour + Cross Scar on
    the live preview, saved on a test slot -> in game the server character has Beard / Scar / Hair parts (replicated),
    the Bag statue too (two copies in its WorldModel = the water reflection, mirrorPairs), no script errors. New face
    image ids print "Asset content representation is being generated" on their first load (Roblox still processing
    the fresh uploads; harmless). Fix: tile captions "Eye Slash (L)" wrapped and the clipped second line hid the side;
    Menu buildGrid shows side-marked names as one line "EYE SLASH L" (TextWrapped off for them only). Note: looks can
    only be saved from the title menu (MenuSaveLook answers "Already in game"; in game use MENU -> title first).

  * 0.1.248-remake (S4 fruits lane, Fruits v3 F7; owner 8 Dec: "an eating animation: bite -> bitter face -> throw
    up" + "facial expressions for players and monsters: blink, looking at things, hurt, drowning, other faces that
    fit"). FACES: `Shared/Modules/Faces` (client side, cosmetic) swaps a voxel face's FaceDecal textures (attribute Img
    = FaceImages key) for other Edit Character images by NAME (Faces.EXPR: Blink = Closed eyes; Hurt Squint+Clench;
    Pain Closed+Shout; Dead Spiral+Open; Dazed Spiral+Nervous; Fear Shocked+Nervous; Weak Tired+Nervous; HoldBreath
    Squint+Pucker; Drowning Teary+Open; Surprised / Angry / Shout / Focused / Determined / Grim / Smile / Smirk / Happy /
    Sad; eating Bite / Chew / Bitter / Gag / Vomit / Queasy), eye tints kept. API Set(model, name, {hold}|{secs}),
    Clear, SetAuto, Blink, Look(x, y), Play(seq), Step. Priority hold > timed > auto, a blink closes the eyes of any
    face that keeps its own. Look = the iris + iris2 plates get a client-made copy on a Weld to the head (C0 nudged
    5.5% / 8% of the plate), originals hidden locally; plates without a WeldConstraint (anchored previews) do not
    glance. Cutscene.lua's existing hook (Shared/Modules/Faces Set/Clear) now drives its `expr` tracks (every name the
    cutscenes use is in EXPR, test.luau checks it). VoxelChar.Apply tags VoxelBody and VC.Preview tags the model
    "VoxelFace"; `Controllers/Faces` (started in init) ticks 10/s for the 24 closest faces within 90 studs: blink every
    2-5.5 s (15% double), glance every 1.2-4 s (own character: where the camera looks; else the nearest other face
    within 25, a random side, or ahead; eyes dart with a 0.55 lerp), Hurt on any HP drop / Pain on >= 12% max, state
    faces (Dead, Drowning attr, HoldBreath = head under sea level, Dazed = Humanoid Stunned or model DazedUntil,
    Fear = FearUntil, Weak < 25% HP), Happy next to a LevelUp FX, Shout on a Skill FX. MonsterService.Stun / Cow set
    DazedUntil / FearUntil (server time) on the mob model. Humanoid monsters (ModelFactory VoxelChar) get all of it;
    mesh voxel monsters have no face decals (unchanged). EATING: EatFruit keeps the server logic instant but puts the
    fruit model in the right fist (`putInHand`, shared with HoldFruit, "EatingFruit", gone at 1.45 s) and fires the
    reliable FX "FruitEat" { char, fruit, color, pos }; the JobChange flare + server-wide announcement wait
    `Fruits.EatSeconds` 2.9 (Sea's Favor toast + 2.5 after). `Controllers/FruitEat` (VFX handlers.FruitEat): the
    eater's client plays clip `Fruit_Eat` (AnimClips, runtime-built until uploaded: lift 0.3, bite 0.55, tear 0.7,
    chew to 1.3, bitter shudder head turned away 1.55-1.82, gag hand on stomach 1.95, retch strike 2.2-2.45, wipe the
    mouth 2.7, rest 2.95), every client runs the face sequence, bite crumbs (PunchHit pitch 1.9), grey "yuck" pixels,
    3 gushes of sick-green + fruit-colored voxel goo forward-down (WaterGush pitch 1.35). Not seen in Studio yet.

  * 0.1.249-remake (S4 fruits lane, F7 Studio check of 0.1.248): on slot 1 (Lv70, Bounce MAX) 273 faces were tagged,
    the own face blinked / glanced (2 FaceLook plates on Welds) and a FruitEat FX played Fruit_Eat with the face
    sequence on time (bite/chew, bitter, gag, vomit, queasy). Fix: Faces.Look errored ("ipairs ... got boolean") on faces
    whose iris plates have no WeldConstraint (rigLook set looks = false then Look looped over it): rigLook now checks
    every iris plate before cloning and returns the list or false. The real EatFruit (fruit in the fist, the delayed
    flare) and the F6 / Seastone items were not seen in this round.

  * 0.1.250-remake (S4 fruits lane; owner 8 Dec "เปลี่ยนให้ผลเกิดเป็นทุก1 ชั่วโมง"): Fruits.Drops.TreeInterval 45 * 60
    -> 60 * 60 (one hidden Fruit Spot fruit per server per hour). Plan-Fruits-v3 sec 0 / 6 / 9.1 updated. The CLAUDE.md
    line "fruit tree spawn on a random island every 45 min" is left for the owner to confirm in this session (a peer
    session cannot ask for CLAUDE.md edits).
  * 0.1.251-remake (S7, C3 play-through in Studio on 0.1.249, Marine Cadet prologue end to end): teacher walk + talk,
    Jump x3, wall climb (Ctrl facing the wall + W), Dash x2, 3-hit combo on the Straw Dummy, parry, 2 skills, 5 Gull
    Thieves (TEST card), Gull Thief Commander (FINAL TEST card), Report -> kit: Sea Chart on hotbar 4, Ship in a Bottle on
    6, SET SAIL card reads 6 from the real slot; no script errors. Two fixes: (1) a parry only counts while F is HELD
    when the blow lands (GuardService: a quick release = WHIFF + guard down), but the card / hint / the 5 teachers said
    "tap": now "press as it glows yellow, keep holding". (2) The dummies stand inside the teacher's Talk range and
    Combat passes E to a shown prompt, so E (Skill 1 on the card) opened the talk: TutorialHints turns the Role=Guide
    NPCs' prompts off on this client during training steps 2-7 (no Talk goal there) and back on after. (2) not seen in
    Studio yet. Test-save note: Fists skills are greyed (not learned) on the Lv70 Marine Cadet test save; the fruit
    skills counted for step 7.

  * 0.1.252-remake (anim lane, uploads): Loco_StrafeR / Loco_StrafeL / Loco_Back / Loco_LeanF / Loco_LeanB (0.1.242 Shift
    Lock locomotion) uploaded as owner Animation assets, ids in Config/Animations + uploaded.json, `preview = true`
    dropped. S2 QA checked the blend in Studio on 0.1.251 (AutoRotate off: D = StrafeR 1.0 + LeanR 0.75, S = Back 0.5 +
    LeanB; AutoRotate on: plain walk); the look was judged from pose renders only (feet not seen clearly in Studio).

  * 0.1.253-remake (S2 QA lane; owner 8 Dec "คนกินผลใส่ Jitte ได้ ผลยางล็อคเกียร์4กับเกียร์5ในcycleไว้ก่อนเดี๋ยวค่อยทำเควสปลดล็อคภายหลัง"):
    (1) the Seastone Jitte has `fruitSafe = true`: `ItemDB.FruitBanned(entry)` (= IsSeastone and not a fruitSafe def
    without a Seastone Edge) replaces IsSeastone in the fruit-user equip checks (InventoryService x2) and the eat check
    (FruitService EatFruit), so a fruit user may hold the Jitte and eat while holding it. FruitService.SeastoneOf still
    returns nothing for a fruit user, so in their hand it is a plain baton (no pierce, no seal); the desc says so.
    Bracer / Shackle / Seastone Edge weapons stay banned for fruit users. (2) Bounce `F_GearUp` forms: Gear4 gets
    `questLock = true`, a placeholder `Gear5` form (name, mastery 100, questLock, no buff) is added; Combat.GearWheel
    lists Gear3 / Gear4 / Gear5 and shows a questLock form locked with "Unlocks with a quest (coming later)";
    CombatService CastSkill refuses a questLock form before the mastery check. The unlock quest is to come (owner).
    Gear 5 had no moves before this and has none now. tools/test.luau checks both locks.
  * 0.1.254-remake (Fruits v3 F5b, owner 8 Dec 2026: "handcuffs + jail", "a Marine gets ARREST or SPARE instead of
    ROB or SPARE", cuff art reference with a little sea water in the background). **Seastone Handcuffs** (Items
    SeastoneCuffs, Material, stack, 1500, Navy Commissary `extra`, icon `seastone_cuffs` 97230201444751 drawn in
    `tools/icons/seastone_cuffs.html`: two slate barrel cuffs with pale rims + hinge pins + lugs, a chunky chain in a
    U, a deep sea-blue tile with bubbles; uploaded through Studio MCP upload_image from a Lune net.serve on
    localhost, PNG in assets/icons). MarineService rewritten: `CanDown` (Marine vs Pirate with Seastone gear OR
    handcuffs: CombatService downs instead of killing) and `CanCuff` (needs a pair). Hold Arrest (Handcuffs) on a
    downed pirate -> `MS.Cuff`: one pair used, the prisoner stands up CUFFED (attribute Cuffed = server time the
    window ends, on the player AND the character) for Marine.CuffSeconds 20: CombatService refuses every attack /
    skill / dash / fruit request while Cuffed (the request handlers that check alive + Vending); BreakCuffsPrompt
    (hold RescueHold 2.5, attributes NotFaction Marine + NotSelf, Interact hides it from Marines and the prisoner;
    the server refuses Marines too) -> `MS.Uncuff` (CuffsBreak FX). Time up, dying or leaving while cuffed ->
    `MS.Jail`: the jail nearest to where they stand (`MS.PickCell`: JailCell parts grouped by attribute Jail, the
    emptiest cell), p.jailName saved so a rejoin goes back to the same jail, moves through PS.TeleportTo (far = stream
    the jail first; a server move resets MoveGuard), leash 6 studs from the cell spot, freed into the corridor in
    front of the bars (cell -Z). Merit / bounty share go to the Marine only if still in the game. **Jails**
    (`World/Jail.Build(cf, name, opts)`, Kit.Human = people size on scaled islands): a walk-in cell block 38 x 18 x
    10, doorway on the cf LookVector side, corridor with 3 always-lit lamps, 6 barred cells (posts, bars every
    ~0.75, rails, padlock box, number board, cot + blanket, bucket), divider walls up to the roof, barred slit
    windows, navy band, sign; each cell's invisible JailCell part (Jail = name, Cell = i, LookVector = the bars).
    Conch Bay Brig in the garrison's west yard (-45, -50, door +X; the v0.25.129 open cage is gone) and Branch 167
    Brig east of the drill yard (70, 12, door -X, path to the yard). WORLD_VERSION 69. **ARREST / SPARE**: the
    yield prompt carries MarineText "Arrest or Spare" (Interact shows it to Marines), the Surrender push says
    marine = true -> UI.Confirm ARREST / SPARE -> YieldChoice { arrest = true } -> MS.Yield(mob, player, "arrest")
    (non-Marines get a rob): EXP only, no loot, the monster stands still cuffed (Cuffed FX with mob = true) and goes
    in a puff when its leave timer ends, `MarineService.ArrestMob` = Marine.ArrestMobMerit 4 merit + notice, Deed
    "arrested" -> Factions.Gain.Arrest { Marine 3, Town 2, Own -2 }, Legends event "Arrest" (new kind), Standing tab
    counts Arrested. O7 welcome gang: Welcome buttons ARREST / RELEASE for Marines -> WS.Choose(player, "arrest"):
    every member cuffed, no purse, ArrestGangMerit 12 + ArrestGangRep (+ the gang's own side takes the rob hit),
    grudge unchanged. Client `Controllers/Cuffs`: barrel cuffs welded to both hands (voxel hands first), a chain of 9
    oval links re-hung every frame with a sag (anchored, in workspace, outside the body), faint bubble + sparkle
    emitters, CUFFED / BREAK THEM! countdown over the head (AlwaysOnTop), your own body capped at Marine.CuffWalk 7
    with no jump + clip "Cuffed" (hands together, runtime-built, not uploaded). Reliable FX Cuffed / CuffsBreak /
    JailDoor. Plan-Fruits-v3: F5b marked done + **F9 Toki Mastery** row (owner: 3 separate tracks Armament /
    Observation / Conqueror, range per level, cap Lv 25, own liquid gauges bottom right; not started). test.luau
    block "fruits v3 F5b". Not seen in Studio yet (needs 2 players for a real cuff; a monster arrest works solo).
  * 0.1.255-remake (F5b Studio check): Dev tab **Handcuffs** (Admin `cuffme` = a free pair, MarineService.Cuff(you, you)
    -> 20 s -> nearest jail; `cuffme free` = sentence served now, released into the corridor next tick). Studio's
    execute_luau gets a FRESH copy of server modules (requiring InventoryService there: R is nil), so live server
    state can only be driven through Admin commands. `C.Cuffed` priority Action -> **Action3**: the Hurt clip (Action2)
    replayed on every hit and pulled the cuffed hands apart. Studio (0.1.254): World v69 rebuilt, 12 JailCell parts in
    Conch Bay Brig + Branch 167 Brig, brig outside + corridor/cell 3 look right (docs/screenshots/f5b_*.jpg); Cuffed
    attribute on the client = walk 7, no jump, Cuffed clip, 2 barrels + 9-link chain, "CUFFED n" billboard.
  * 0.1.256-remake: Controllers/Cuffs restores WalkSpeed to BaseSpeed when the cuffs come off (Sprint only resets it
    after a run, so a freed / jailed player kept CuffWalk 7). Studio check on 0.1.255 (real flow via Admin cuffme):
    cuffs + chain + slow walk + no jump -> 20 s -> "Locked in Branch 167 Brig for 60s" (cell 1, nearest), leash keeps
    you in the cell, cuffme free -> released into the corridor in front of the cell. Cells are tight for the camera
    (it presses against the walls). Not checked yet: a Marine arresting a yielded monster (ARREST / SPARE card).
  * 0.1.257-remake: **Fruits v3 F9 Toki Mastery** (owner 8 Dec: "Toki Mastery", range grows, cap Lv 25, a gauge per kind).
    Config/Toki `T.Mastery` (Max 25, RangePer 0.03 = Lv 25 x1.72, Gain table, Gauge colors per kind), `T.NeedFor(lv)` =
    60 + 30 lv (~10,400 EXP to 25), `T.RangeMult(lv)`. Save: `p.toki[kind].lv / .exp` (old saves = Lv 1); attributes
    TokiLv_<Kind> / TokiExp_<Kind>. TokiService: `Level`, `Range(player, kind, base)` (every Toki skill reads it; the
    Roar radius now), `Gain` (level-ups toast "Range x1.xx"), `OnHit` (Armament: a landed blow on a monster, MonsterService
    .Damage, 1 per 0.35 s), `SetLevel` (dev). EXP: Conqueror = each Roar (3 + 12 per cowed + 4 per resisted + 15 per
    stunned rival); Observation = a monster swing finds you out of reach (MonsterService miss branch) 3, a COUNTER 5.
    Client: `UI/TokiGauge` = one small liquid tube per owned Toki (Armament / Observation / Conqueror, own colors, icon +
    level on top, CONQ/ARM/OBS under it, tooltip EXP + range), left of the Fruit Mastery tube (stacked above it on
    touch screens, the rocket button is to its left); TokiFX roar radius cap 60 -> 70. Dev tab Toki: Armament /
    Observation grants + Toki +5 Lv / Lv 25 / Lv 1 / +200 EXP (Admin `tokilv`). Armament / Observation still have no
    skills of their own in sea 1: their range bonus waits for the sea-2 skills (room left in the config).
  * 0.1.258-remake: TokiGauge sits 16 px (was 6) left of the Fruit Mastery tube: the MASTERY word hangs 8 px past its
    tube and touched CONQ. Studio check of 0.1.257 (slot 1, Bounce fruit): 3 tubes ARM / OBS / CONQ in their colors,
    Dev grants + Toki +5 Lv / +200 EXP / Lv 25 (MAX on all three) work; key 9 = Conqueror stance, its Roar on E:
    "Conqueror Toki Mastery Lv 7! Range x1.18" (+51 EXP: 4 cowed); Observation rose from Gull Thief swings that missed;
    Armament +2 from landed punches (throttle). docs/screenshots/f9_toki_roar_gauges.jpg. MCP clicks did not attack
    or press PLAY this time: computer-use clicks on the Studio window did.
  * 0.1.259-remake (owner 8 Dec: "every handle needs a symbol: seeing it you know what it does", not only cyan /
    purple / yellow but red, white and green too): Controllers/Builder `decorate(p, kind, right, up, look)` hangs a
    voxel symbol off every handle cube (Parts named "Sym", children of the cube, handle color lerped 20% to white,
    scaled with the cube): double arrow (shaft + 3 shrinking plates) along the drag axis for w (yellow, side),
    d (blue, up/down), z (white, keel), rake (red, keel), i_sx / i_sz (orange), i_sy (cyan); 4 diagonal arrows in the
    right/up plane for i_su (cyan SIZE); a 3D plus (3 bars) for add (green); a 3/4 ring of blocks round the vertical
    with an arrow head for i_turn (purple). handleUnder maps a hit on a "Sym" piece to its cube (bigger target).
    HANDLE_TIP text per kind: shown beside the pointer while hovering (ui.tip TextLabel in the GVShipyard gui), and in
    the status line on touch presses. Plan-Ships-v3 sec 10: owner confirmed the Musket on islands gives Gunner XP.
    Also carries WIP F8a Awakening config (`Fruits.Awaken`, `Fruits.CanAwaken`): data only, nothing reads it yet.
  * 0.1.260-remake: Studio check of 0.1.259 (slot 1 Little Dinghy, HULL tab): 35 handles / 270 symbol pieces; yellow
    out/in arrows, green plus and red rake arrows read well, hover tips WIDTH / ADD POINT show. Fixes: white handles'
    symbols are slate (70, 90, 130) (white on white vanished); the tip lives in its own unscaled ScreenGui GVHandleTip
    (IgnoreGuiInset, at the raw GetMouseLocation + 18 / 14) because the GVShipyard UIScale pulled it away from the
    pointer; it is destroyed with the shipyard gui.
  * 0.1.261-remake: Studio check of 0.1.260: slate arrows on white handles read; the tip sits right by the pointer
    ("SLIDE POINT ..."). Part handles (Oar Bench selected): cyan SIZE diagonals were too small and the purple TURN ring
    (r 1.35) hid behind its cube from a low camera: diagonals now shaft 0.5 at full scale, the ring r 2.1 with 0.42
    blocks every 20 deg (0..260) and a x1.4 head.
  * 0.1.262-remake (owner, 6 UI asks): (1) lists no longer jump to the top after a click: `UI.Scroll(parent, size,
    key)` hands a destroyed scroll's CanvasPosition to the new one made at the same spot (parent path + size + key)
    within 1.5 s (re-renders), set again when AutomaticCanvasSize grows; the player's own wheel/touch stops it. Builder
    tabs pass "hull" / "paint" / "parts:<category>". (2) `Hotbar.SECTIONS` / `Hotbar.Section(r)`: Weapons / Martial
    Arts (Fists + weaponType Knuckles / Shoes) / Fruit / Toki / Tools. The Backpack (720x380, fits the screen) draws a
    header + grid per section; inside one: held first, then on the bar, then by rarity (thin rarity bar on weapon
    tiles). Hotbar slots get a strip in the section color. "Fruit", never "Devil Fruit" (One Piece term). (3)
    Inventory + Skills open full screen (`FULL_FIRST` in UIKit, the shrink button still works per session). (4) Bag
    grid: equipped uids first, then rarity. (5) Skill tree: mouse click-drag pans (UserInputService, screen px /
    (AbsoluteCanvasSize / CanvasSize) = canvas px, clamped); a release that ended a pan (> 6 px) does not pick a
    node. (6) Window stack: win.seq by open order; top window ZIndex 20 above `StackVeil` (19, black 0.45), older
    ones 16..18 under it; a click on the veil over an older window raises it (`UI.RaiseWindow`), Esc = `UI.CloseTop`
    (was CloseAll). No UIScale for depth: the open animation already owns the frame's UIScale.
  * 0.1.263-remake (Ships v3 N1, docs/Plan-Ships-v3.md sec 8): status effects on PLAYERS + the Antidote. Data in
    `Shared/Modules/Status` (Burn 4 s 2%/s maxHP, the sea puts it out; Poison 8 s 1.2%/s + heals x0.5; Bleed 5 s
    1.5%/s, x2 while the root moves > 19 studs/s; Blind 5 s, 30% of your blows miss; VIT: secs x (1 - min(0.5,
    VIT x 0.005)); `Status.Monsters` = which monster blows inflict what + chance, a def.status wins; test.luau checks
    the ids). `Services/StatusService` (registered after TokiService): Apply / FromMonster / Cure / Clear / Immune /
    HealMult / Misses; 1 s tick through CombatService.DamagePlayer with info.kind (colored tick number, no Hurt
    flinch in CharAnim) and killer = the source player only while PvPService.CanFight still holds. Replicated as the
    PLAYER attribute `Status` = "Burn:<server time it ends>,..." (Status.Encode/Decode). Hooks: MonsterHit rolls
    after an unblocked blow; hitTarget: a blinded attacker misses ("MISS"), PvP opts.dot burn/poison -> Burn/Poison,
    talent bleedOnHit -> Bleed 3 s, Haze smoke (element "smoke") 35% -> Blind; HealPlayer / regen / potion heal x
    HealMult; Combat.Cleanse cures; Miracle Mist (skill.statusImmune 10) and the Leviathan Feast buff (stat
    statusImmune) give immunity; a burning ship (ShipService slow tick) sets 35%/s Burn on everyone aboard.
    Antidote (Config/Items, General Store 120, cd 6, item def.cure): yourself if you carry a status, else the
    nearest party member within 20 studs who does; cure + immunity Status.Antidote.immune (5 s) x (1 + healMult:
    Steady Hands = 6 s); Doctor XP `Mastery.Gain.Cure` (6) per status cured on someone else; cd cut by itemCdCut.
    Client: HUD status chips lead the buff row (child frame "Statuses" kept when buffs redraw): tinted icon
    (pt_flame / skull / pt_drop / pt_cloud), seconds left, pulsing edge, tooltip. VFX: every player's Status drives
    handlers.Burning on their body (now one effect per body AND kind; new "blind" = dark haze at the head).
    Dev tab "Status Effects (N1)" (Admin `status` Burn|Poison|Bleed|Blind|cure|antidote).

  * 0.1.266-remake (S2 QA lane; owner 8 Dec via S4: "ชื่อมันอยู่กลางตัวทำให้มันลอยอยู่บนหัว ตอนนี้ชื่อมันโดนตัวบังอยู่ ทั้งผู้เล่นแล้วก็ NPC
    เลย"): nameplates sat ACROSS the head / chest and the voxel body hid them. Cause: every plate was a fixed-pixel
    BillboardGui CENTRED on its offset point (players 2.4 over the tiny hidden Head part, NPCs 5.5 over the root), so
    the lower half hung down over the voxel head cube + hat, and from afar (where those pixels cover more studs) over
    the chest; AlwaysOnTop = false then let the body cover it. Fix: `SizeOffset = (0, 0.5)` puts the plate's BOTTOM
    edge on the point, and the point is measured from the real top: Titles `headTop` (parts within 2.2 studs of the
    Head, up to 4 above: VoxelHead + hair / hat blocks; wings, a back weapon or a held weapon do not count; clamped
    0.6..4.5, +0.35, +1.4 with the council crown), refreshed every 0.5 s with the plate (the voxel head is built after
    spawn); Interact.styleNameplate (NPC-tagged) = model bounding-box top + 0.4, and the Talk prompt card that replaces
    the plate takes the same SizeOffset; crew / tavern recruits (RecruitService, stud-sized plates) through the new
    `ModelFactory.PlateOver(bb, model, gap)`. AlwaysOnTop unchanged. Monster plates untouched (not in the report).
    Version 0.1.266 (0.1.264 / 0.1.265 reserved by the Ships v3 and Toki sessions).


  * 0.1.267-remake (Ships v3 N2, docs/Plan-Ships-v3.md sec 1; took 0.1.267, the 0.1.264 reservation is released so
    the in-game number keeps rising): part damage. Data + formulas in `Shared/Modules/ShipDamage`; ship.hp / maxHp
    stay the HULL (0 = sinks, as before), parts are a layer on top. Sections: Rig = every Sail-category part except
    oar benches (masts, sails), Helm = Helm + rudder, Gun = each non-special cannon (harpoon / firepot are not hit).
    Part HP = part hp x size scale x HpK (Rig 3, Helm 3, Gun 2). ShipService.buildShip tags the child models
    `Sec` (breakRandomParts skips them), keeps `ship.sec = { Rig = {hp,max,models}, Helm = {...} }` and c.max / c.hp
    per cannon. `Ship.PartHit(ship, pos, dmg, kind, player)` (called from impact after the hull share): parts within
    NearDist 9 flat studs of the hit (Bomb x2) take dmg x Shots[kind][section]; Chain / Slash are `high` = always
    find the rig. Shots: Round {Hull 1, Rig .5, Helm .5, Gun .5}, Chain {Hull .3, Rig 3, Helm .3, Gun .2}, Bomb
    {Hull 1, Rig .3, Helm 1, Gun 1.5}, Slash {Hull .5, Rig 2} (CombatService ship branch: element slash / dtype
    Slash), Melee {Hull 1}. Effects: sail drive x SailK = 0.3 + 0.7 x Rig% (player ships through ShipStats.Speed,
    NPC maxSpeed too), turn x 0.35 at Helm 0 (smoke on the helm), hull < 50% = speed x 0.8 (replaces the old timed
    chainUntil slow), a gun at 0 = attribute Broken + smoke + "GUN DOWN!", volley skips it. Rig 0 = rigDown: each
    mast model gets attribute `Down`, its parts hide (old Transparency / CanCollide kept in GVTr / GVCc), a loose
    clone topples into the sea (Debris 7 s), "MAST DOWN!" + ShipDebris FX; burning ships lose FireRigPerSec 2% rig a
    second. Repairs: RepairNearby / Patch also call healParts (same share of each part's max; rigUp + smoke off when a
    part comes back above 0). N3 brings the real repair points. Gunner XP (Config/Mastery Gain): RigHitK 1.5 x
    CannonPerDmg on rig damage, GunKnock 40, HelmKnock 60, MusketHit 1.5 per Musket hit on a monster
    (hopts.musket). Model attributes (setAttrs): Rig / Helm (0..1, -1 = none), Guns, GunsDown. Client: SailCloth
    tears holes (cell `tear` from a Random seeded by the part Index + width, up to 60% of the cells at Rig 0, never
    the emblem) and hides the cloth of a `Down` mast (the falling clone keeps the ShipSail tag, so its cloth falls
    with it); ShipBars adds SAILS % / MAST DOWN, HELM % / HELM OUT, GUNS n/m pills for damaged parts (your own bar
    shows on a part hit too); the Sailing ship card has a SAILS / HELM / GUNS chip row. test.luau: ShipDamage
    formulas, Chain Shot in Mastery, every preset has rig + helm HP and guns.
  * 0.1.268-remake (owner 8 Dec, task 3 "Conqueror detail"; everything in the roarer's own Toki color): Config/Toki
    `Conqueror.Wave` (Wind 0.35 s glare, Speed 55 studs/s dome front, MobKnock 11 / ResistKnock 5, PlayerKnock 70) and
    `Conqueror.Clash` (Window 3 s, Slack 12, Knock 90, SeeRadius 700). TokiService.Roar: every monster in the radius is
    shoved (MS.Knockback power 2: bosses / big ones do not budge) and the weak are cowed AT the front's arrival
    (task.delay Wind + flat distance / Speed: closest drop first); PvP rivals get a "Knock" push + the old Stun at their
    front time. `recent` Roars -> clashCheck: two Roars by different characters within Window whose domes touch
    (dist <= r1 + r2 + Slack) fire `TokiClash` { a, b, ca, cb, pa, pb } once and push both apart. TS.RivalRoar = dev
    stand-in. TokiRoar + TokiClash are now Net.ReliableFX. Atmos `SetDread(k, color)`: dims + tints Lighting, the
    Atmosphere and the Stylize grade toward the color, applied every frame while up, and decays by itself within ~0.5 s
    when nobody refreshes it (no Lighting change can linger if the FX dies). TokiFX rewritten: part pool (take/give,
    BulkMoveTo, one Heartbeat for all bolts + fading blocks); black lightning = black core in a translucent edge of the
    color (dark colors get a lighter edge), kinks re-randomized every ~0.06 s, endpoints may be functions (ride a body
    or the growing dome), `grow` shoots it out, `edge2` + sideVec = a second color on the other side (clash pillar);
    glare = 2 eye blocks + halo + a glint streak on the VoxelHead front (-Z face) + PointLight, focus lines
    (Tex.focuslines) + camera push for clients within radius + 60; dome = SpecialMesh spheres (dark SmoothPlastic +
    ForceField rim), each also inside-out (negative Scale) so it is seen from inside, linear radius on the server clock;
    camera = BindToRenderStep after Camera: additive FOV (-14 on the glare, +12 with the wave, back to 0) + a push
    along the look (never past the focus) + shake, nothing applied while CameraType is not Custom. Clash: bolts from
    both chests to the middle, then a 260-stud white pillar with ca / cb edges, a sky crack along the rivals' line at
    ground + 130 (420 studs each way, branches), crackling wall of both colors, voxel ring, white screen flash, strong
    camera kick, dread in the mixed color. Dev tab "Conqueror Roar": Roar Now (Admin tokiroar, no SP / cooldown),
    Clash Test (tokiroar clash: an anchored copy of you 30 studs ahead roars in #3D5BFF (or #FF2E2E), you roar 0.6 s
    later). test.luau block "conqueror detail".


  * 0.1.269-remake (Ships v3 N2 test tool): Dev tab "Ship Parts (N2)" = Admin `shippart` chain | helm | gun | fix |
    info -> `ShipService.AdminParts(player, what)` on the nearest NPC ship within 700 studs, else your own ship
    (chain = a Chain Shot worth 1/3 of the rig through Ship.PartHit, helm = the helm shot away, gun = a Bomb on the
    first working gun, fix = healParts 100%); returns the parts' HP line.


  * 0.1.270-remake: `shippart` takes the nearest NPC ship at ANY distance (was 700 studs; Studio convoys spawn
    1500+ studs out and the server undoes client teleports).
  * 0.1.271-remake (owner 8 Dec, Toki tasks 2 + 4): **Armament / Observation are switches, Evasive is a dodge.**
    Config/Toki `T.Toggle` (Armament Seconds 20 + 1.5 / Mastery Lv, Refill 30 s, MinOn 0.15, DamageBonus 0.10,
    KeepResist { Split = { Slash } }, Coat look; Observation Dodges 4 + 0.25 / Lv, RefillPer 2.5 s, ArmamentCost 2,
    Range 60 x RangeMult, MaxTargets 24, Lead / TrailDots, Colors) + `T.Evasive` (Cooldown 6, IFrames 0.45 + Grace
    0.1, Speed 62, Duration 0.2, FightWindow 6), `T.ArmamentSeconds(lv)` / `T.ObservationDodges(lv)`.
    Keys: J = Armament, G = Observation (Hotkeys actions "Armament" / "Observation"); they clashed with Quests (J) and
    Crew (G): **Quests -> [ (LeftBracket), Crew -> ] (RightBracket)** (the toasts say "Quests ([)"). Ctrl stays the
    "Slide" action: Parkour asks `TokiControls.Evasive()` first while `TC.InFight()` (WeaponOut, a target, or
    State.lastCombat within FightWindow), then climbs (facing a wall) / slides (running) as before; a standing or
    walking Ctrl with nothing else to do is the Evasive too; swimming = the Slide handler passes and Swim dives.
    Hotbar: `H.TOKI = { "Conqueror" }`, `H.TOKI_SET = { Conqueror = 6 }` (old "Toki:Armament" / "Toki:Observation"
    slots resolve to nil and drop off); SkillSets keeps sets 4 / 5 with `switch = true` (Open = false) so set 6 stays
    Conqueror for saved autoSets.
    Server `TokiService`: per-player switch state (`state`, `publish`): player attrs TokiBar_<Kind> (0..1, 0.01 steps),
    TokiMax_<Kind> (seconds / dodges), TokiOn_<Kind>; char attrs TokiArmament / TokiObservation (every client draws
    the coat). `TS.Switch(player, kind, want)` (Net "TokiSwitch" { kind, on? }, SwitchCooldown 0.5; needs the Toki,
    alive, not downed / cuffed, enough bar), a 10 Hz loop drains Armament while on / refills while off (empty = off
    + notice), refills Observation while off, switches off on death and on respawn. `TS.IsOn`, `TS.Sense(victim,
    attacker)` (GuardService.Check: after the dash / Evasive i-frames, skipped while blocking, before block / parry;
    costs 1 dodge, 2 from a coated player; "SENSED" + FX TokiSense; Observation Mastery EXP ObservationDodge),
    `TS.HasEvasive` / `TS.GrantEvasive` (p.evasive, player attr Evasive), Net "Evasive" { dir } (cooldown x0.9 slack,
    `GuardService.OnEvasive(player, IFrames + Grace)` -> "EVADED", player attr EvasiveReadyAt = server time, FX
    Evasive). Armament Mastery EXP (OnHit) only while switched on; Observation's out-of-reach EXP only while on.
    GuardService.Check takes opts.attacker (CombatService PvP hitTarget passes it) and now runs the Observation check
    for players that never blocked / dashed (no `st` entry yet).
    CombatService: `tokiArmament(attacker)` = switched ON (was: owns it); `fruitBodyPvP` -> `armPierce`: an Element
    body (not in the sea) or a Body-line guard (Bounce blunt / pierce reflect, Slick blunt buff) that would have taken
    the blow lets it land with "ARMAMENT!" (WillResist FX), except KeepResist (Split vs Slash); hitTarget x1.10 while on.
    Net.ReliableFX TokiSwitch. Sounds (ProSoundEffects, Creator Store): TokiArmament 9117886786 (Power Up Sweeteners
    17, pitch 0.85), TokiArmamentOff 9125404594, TokiObservation 9116418035 (Magic Tone Falling Shimmer), TokiSense
    9125646918, Evasive 9126229255.
    Client: `Controllers/TokiControls` (J / G -> TokiSwitch, Evasive step = LinearVelocity like the Dash, back-step
    when standing, wall stop, afterimages in your Observation color, FOV breath; plays TokiSwitch / TokiSense /
    Evasive FX for others), `Controllers/TokiCoat` (anchored local shells, Grow 1.07, SmoothPlastic black,
    Reflectance 0.5, white sparkle glints, white -> black harden tween; swords = BladeModel Blade / Edge parts, other
    melee = the whole GVWeapon_ model in hand, Fists / Knuckles / ranged with nothing drawn = forearms + hands, Shoes
    = shins + feet; BulkMoveTo each frame, hidden with LocalTransparencyModifier; ranged shots: VFX.coatShots during
    the ranged weaponFX call -> `part()` coats small Ball / non-Neon parts via TokiCoat.Shot), `Controllers/TokiSense`
    (your Observation ON: Highlight AlwaysOnTop on the nearest 24 players / monsters / ship crew in range, colors
    Ally = same PartyId / GuildId / Roblox friend, Hostile = monsters + players with both PvPOk or Bounty >=
    PvPOpen.ForceBounty, Boss = violet, Neutral = white; LineHandleAdornment + ConeHandleAdornment velocity line
    (Lead 0.6 s) and 5 SphereHandleAdornment trail dots, all AlwaysOnTop on Terrain), `UI/TokiBars` (three square
    tiles Observation / Armament / Evasive bottom-right above the Mastery tubes, on touch screens above the attack
    button = the touch buttons; key caps from Hotkeys, bars in TokiColor_<Kind> (very dark picks lifted), ON tag,
    Armament ON = glossy black tile with a white rim (no colored edge), spent shade, Evasive cooldown shade +
    seconds, tooltips; the Evasive icon is a 10x10 pixel figure built from Frames: no ROBLOX_API_KEY here to upload
    a rendered one; eye / fist reuse toki_obs / toki_arm). Dev tab Toki: "Evasive (Ctrl)", "Arm + Obs + Evasive"
    (Admin toki Evasive / Three; "none" also removes Evasive). test.luau "toki switches + evasive"; ui_harness
    snapshot hud_toki.


  * 0.1.272-remake (Ships v3 N3, docs/Plan-Ships-v3.md sec 2; owner answers: real Plank + hammer, the hammer sold at
    the General Store, no Easy mode, the pieces that fly off must be repairable): leaks + repair points. Numbers in
    `Shared/Modules/ShipDamage` D.Leak / D.Repair. LEAKS: DamageShip no longer adds water per hit; a hit opens a leak
    when it is worth >= 8% of the hull, or 35% of hits while the hull is under half (OpensLeak), up to LeakMax by the
    model's SizeClass (Dinghy 2 / Sloop 4 / Galleon 6). ShipService openLeak: ray from outside the hull side at
    SeaLevel + 1.3 toward the keel line (Include = the ship model) -> part "GVLeak" (welded to the root, unanchored,
    massless) with a ParticleEmitter spray out of its Front face, a looped WaterGush sound, a "LEAK" billboard and (own
    ships) a repair prompt. slowTick: flood += leaks x maxHp x FlowPct (0.4%/s each; the old FLOOD_LEAK / pumps turn
    it into hull damage), NPC crews plug one every 20 s, `ship.leakList` (each leak -side x 0.012 rad, cap 0.08) adds
    to the roll. Model attribute `Leaks`. LOST PIECES: breakRandomParts hides the real piece (attr Lost, GVTr / GVCc)
    in `ship.lost` and throws a clone; restorePieces(n) puts them back (Hull point 2, full HP all) and resets
    lostParts to the HP steps. REPAIR POINTS (own ships, not tests; makeRepairPoints at Launch): ProximityPrompts
    tagged "GVRepair" (attrs RepairKind / RepairPoint, HoldDuration 0, ObjectText = the cost): Hull (attachment mid
    deck), Mast (by the first mast), Helm (behind the wheel), each gun (its main part), each leak; setAttrs turns them
    on only when that part needs it. Client `Controllers/ShipRepair` (PromptTriggered) -> `RepairPointStart` (aboard,
    owner or party, within RepairReach 14, items; MasteryService.TimingStart "Shipwright") -> TimingBar ->
    `RepairPointFinish` (TimingFinish q: 3 = apply now, else after secs from Start, Shipwright Lv 10 x0.7, notified).
    Costs: Leak 1 Plank + hammer 2.5 s (plug + hull 3%), Hull 1 Plank + hammer 3 s (5% + 2 pieces), Mast 1 Sail Cloth
    3 s (rig +35%, rigUp), Helm 2 Planks + hammer 4 s (100%), Gun hammer (+ Iron Ingot for LongGun / Carronade /
    HeavyCannon / Mortar) 3 s; amounts x Repair.Mult[q]; Sturdy Patch plankSave per plank; Shipwright XP = point xp
    (x1.5 green) + hull HP x RepairPerHp. ITEMS: PatchPlanks = Material now (60, "Patch Planks"), new
    `CarpenterHammer` (Material, tool, 600, General Store). KITS: RepairNearby mends the hull only (no healParts);
    Repair Kit plugs 1 leak (2 on green) + flood x (1 - FloodCut); Emergency Repair (plug = true) plugs all + rig
    +EmergencyRig 30%. Ship.Patch (Carpenter / Shipwright station / NPC talk) = hull only; RecruitService: a Carpenter
    aboard works the leaks first (Ship.CarpenterTick, one every 8 s, no planks), then the hull. HUD: ship card "LEAKS
    n" after the HP, ShipBars LEAKS pill. Dev tab "Leaks + Repair Points (N3)" (Admin shippart mine:leak | mine:hurt
    | mine:info, give planks / hammer / sail cloth). Not done: the Carpenter walking to the leak (they plug from their
    post), Wood -> Plank at the shipyard, Sail Cloth drops from merchant ships.
  * 0.1.273-remake (Studio check of 0.1.268, slot 1 Lv 70, Conqueror #2FD6FF Lv 25: glare / dome / black lightning /
    KO bolts / clash all seen, no errors; docs/screenshots/conqueror_1_glare, _2_dome, _3_black_lightning, _5_clash):
    a black SmoothPlastic SpecialMesh sphere at Transparency 0.4 reads like ~0.75 in game and a ForceField rim alone
    barely shows, so the dome shells are 0.12 (outside) / 0.3 (inside-out) plus a Neon film of the color at 0.82 /
    0.86 (1.015x), ForceField kept for shimmer (1.03x). Bolts: a black core is drawn 1.35x `w`, default glowW 2.1 and
    glowT 0.6 (bloom washed the thin core out). Single-Roar dread 0.9 / 0.8 -> 0.78 / 0.68 (0.9 was near-night; the
    clash keeps 1.0). Clash Test rival color by hue: red against hue 0.4-0.8 (cyan / blue / purple), else blue.
    MCP note: screen_capture with camera_position works in Play for wide shots; after a Stop, start_stop_play may
    answer "Start play hasn't finished yet" to start and stop alike while Studio sits in Edit.
  * 0.1.274-remake (Studio check of 0.1.271): the Armament coat was invisible on voxel avatars - VoxelAvatar hides
    the R15 limbs (Transparency 1) and draws welded blocks over them (VoxelBody RightHand / RightLowerArm / Thumb,
    TallBoot, outfit pieces), so the shells sat inside the blocks. TokiCoat.targets now coats every visible block
    WELDED to the chosen limbs (weldTarget), falling back to the limbs themselves on a plain R15 avatar.
  * 0.1.275-remake (Studio check of 0.1.271 / 0.1.274, PASS): J / G switch both on (server attrs TokiOn_*), the
    Armament bar drains 1/56 per s at Lv 25 and refills off; Ctrl = Evasive (EvasiveReadyAt + 6 s, CTL tile counts
    down, afterimage); Observation read a Gull Thief blow (SENSED) and monsters glow red through a wall; the bottom-
    right tiles show G / J ON. Fix: Coat Reflectance 0.5 -> 0.08 (it mirrored the sky: the coated arms looked light
    blue), Color 10,10,14. The owner was playing in the same Play session (keys W A S D E G from the window), which
    is what switched Armament off twice mid-test - not a bug. Screenshots docs/screenshots/toki_*.jpg.


  * 0.1.276-remake (N3 Studio check on slot 1, "Little Dinghy" design = SizeClass Sloop by its 40-stud length, so 4
    leaks max): leaks, LEAKS card + pill, Carpenter plug every 8 s, E on a point -> Timing Bar -> repair (yellow = Good
    repair x1.2, no press = lands after the point's secs), missing planks message, Repair Kit plugs 1 leak, all seen
    working. Fixed: `deckAt(ship, pos)` = ray down onto the solid deck (skips non-collide / see-through / seats /
    steep hits; deckTop is only the fallback): on ships without a "Helm" model deckTop returned the keel plank, 5
    studs under the deck. Helm point now sits beside `ship.seat` (HelmSeat, RightVector x3); the Dinghy's helm part is
    its Rudder hanging off the stern, so the old point was over the water. Not seen yet (that ship has no sails / guns
    and too few child models for breakRandomParts, which keeps 6): the Mast and Gun points and the lost pieces coming
    back. Note: a hotbar skill bound to E (skill row E/R/V/Z/X/C) fires together with any ProximityPrompt's E.


  * 0.1.277-remake (Ships v3 N4, docs/Plan-Ships-v3.md sec 3 + 4; owner added RECRUIT mid-phase): numbers in
    `Config/NPCShips` Sail / Yield / Wreck. WIND: stepShip computes Weather.At for every ship (NPCs get the storm gusts
    too); NPC maxSpeed = speed x wind x Wind.SailK(cos) (x NoGoK 0.4 when cos < NoGo -0.75, the sails luff) x rig.
    npcThink: goal further than TackFrom 150 and within IntoWind (cos > -0.6 upwind) = `tack`: close-hauled TackOff 50
    deg off the wind's eye, side flips every TackEvery 14 s (model attr "Tacking" = side); test.luau checks the tack
    beats straight upwind. No target = `stormAway` (StormClear 120 off every storm's edge). STORMS: the storm shove /
    whirlpool pull block in stepShip runs for NPCs too (not the bow-steer or sling); weatherShip damages NPC ships
    (storm per sec, lightning + Smash, whirlpool core) with `ship.weatherBlow` set -> sink() calls
    `SeaEventService.Wreck(pos, def)` (Wreck.Crates[tier] crates, Life 180, picked like Salvage crates via the shared
    crateTakers / crateTaker / bob helpers; each rolls def.drops x CrateDrop 0.5 + beli / n) and gives no loot to the
    top damager. DEAD IN THE WATER: rig 0 (with a rig) or hull < Yield.HullBelow 15%, not an event ship, not a consort,
    not yieldDone -> `strikeColours`: white flag (pole + cloth welded to the root at the first standing mast's head,
    else deck + 12), crew Mob_Yield (crewStep returns while yielded), model attr "Yield", prompt "GVYield" on the
    attachment "GVYieldPoint" by the helm -> Push Prompt kind "ShipYield" -> client UI.Choose (new 3-button UIKit
    helper) -> `ShipYieldChoice` {id, choice} (within Yield.Reach 30 of the point): rob = RollDrops x RobMult 1.5 (beli
    too) + full EXP + Factions.Gain.Rob (Own = its faction), `ship.robbed` (a later sink gives no drops / fruit);
    release = EXP x 0.5 + Gain.Spare; both -> sailOff(LeaveAfter 15): flag down, rig back to RigBack 30%, `ship.leaving`
    = LeaveFor 45 s of leaveThink (away from the nearest player ship, off islands / storms) then despawn. No answer in
    Time 120 s = sailOff. RECRUIT = `makeConsort`: ship.consortOf = player (attr ConsortOf), slot +-1, segment nil (the
    spawner stops counting it), hull >= RecruitHull 50%, rig >= 30%, leaks plugged, attrs Faction = the player's,
    Emblem nil, SailColor = the player's ship's (else F2EEE2), GuildService.ShipFlag (crew flag + CrewName, else
    "<name>'s fleet"), name plate green "⚓ <name>'s <ship>"; EXP x 0.5 + RecruitRep {Own = -3}; max MaxConsorts 2.
    hostile(): a consort maps to its captain (never vs the captain's side; vs players as PvPService.ShipsHostile; vs NPC
    ships by the captain's RepTier). consortCheck each think: captain's ship gone / docked / sunk -> consortLeave
    (notify, leaving); target = a hostile ship within 360 that targets the captain / a consort or that the captain hit;
    no target = consortFollow (70 astern, 55 abeam, matches speed). DamageShip: a consort's shots credit its captain
    (damageBy), NpcVsNpc 0.2 skipped when a consort is involved; sinking your own consort gives nothing. Admin
    `shippart` yield / storm / stormsink (Ship.TestStorm) / info (hull %, wind x, state) on the nearest NPC ship
    (Dev "NPC Ships + White Flag (N4)"). Not yet: consorts across saves, upkeep, loyalty, the instigator's betrayal
    with his sail look (N6, owner); CLAIM / cargo barrels / hiding in a barrel (later in R8).
  * 0.1.279-remake (owner, Ship Home H1, docs/Plan-Ships-v3.md sec 11: "make the Dinghy smaller, faster ~30-35, seats fixed
    to the boat, more seats, ~3 aboard looks packed"): the rowboat starter is now an 11.5-stud hull (17 x 8 in game, was
    39 x 16.5) and the bought Dinghy 13.5 (short mast sy 0.8 + one Swivel on the stem; a tall rig capsized it, two swivels
    flooded it). OarBench + new SeatBench are conform = "thwart" (ShipHull buildConform): a plank from wall to wall at
    sitting height (Hh * 0.28, under a 1.5 gunwale) on knees + a middle post; weightScale counts only sy x sz for thwarts
    (a wide bench is not heavier); OarBench size Z 1 -> 0.5. SeatBench = one Seat per ~3.4 studs of bench (Seat named
    BenchSeat, Disabled so walking never sits you; ShipService benchSeats adds a "Sit" prompt, enables the seat for the
    Sit call, disables it again when the occupant leaves). Rowing cap: hulls <= Ship.SmallRowLength (16) row at
    SmallRowMaxSpeed 21.5 (x WorldScale = 32 on the ship card). ShipPresets.Shrink (DataService on load): a save on the
    old 26-stud hull with exactly the old rowboat's / old Dinghy preset's parts becomes the small one (name, paint, paid,
    gift kept); customised boats are left alone. The physics is tight: the rowboat floats with freeboard 0.68 and GM 0.42
    (players do not weigh anything); test.luau "small dinghy (H1)".
  * 0.1.280-remake (owner, Ship Home H2: "a bed to set spawn, the Dinghy can sleep aboard too"): new parts Bunk (plank
    frame, mattress, pillow at -Z, teal blanket; 3 x 2 x 5) and Bedroll (rolled blanket, 2 x 1 x 1.2, weight 1), both
    `bed = true`. ShipService bedPrompts (player ships, after Launch sets owner + `ship.slot`): "Sleep" (hold 0.8) ->
    Ship.SleepAboard: the captain or a party member (PartyService.Same) gets p.shipBed = { owner UserId, slot, item
    Index }. PlayerService onCharacter: on a respawn (rejoined) Ship.BedSpawn finds the owner's ship with that slot, out
    and not sinking, the same bed (or any bed of it), and teleports there WITHOUT `far` (an anchored root on a moving
    deck is left behind). Stowed ship = ashore as before (the bed still counts when that ship is launched again); sink()
    clears every p.shipBed on that ship + notifies. Rowboat + Dinghy presets carry a Bedroll at z 0.7 under the stern
    seat; ShipPresets.AddBed gives the 0.1.279 small hulls (no bed) one as a gift on load. Weights trimmed so the
    rowboat keeps freeboard > 0.6 (SeatBench 4 -> 3, Bedroll 1): W 60, freeboard 0.665, GM 0.49.
  * 0.1.281-remake (owner, Ship Home H3: "a captain's cabin to keep treasure"; answer: ~30% spills as floating crates
    when the ship sinks): new part CaptainCabin (Hull, conform = "cabin", max 1, 8 x 4.5 x 8; inset like "house").
    ShipHull buildConform "cabin": side walls 0.4 along the hull rows, roof slab you can stand on + rail trim, lit
    windows every 3 studs, a solid back wall, the front wall (toward midships: a stern cabin opens to the bow) with a
    2.2 x 3.6 door + frame, desk, hanging lantern (PointLight) and the chest = BasePart "TreasureChest" against the
    back wall (dark box, lid, gold bands, lock, coins). ShipService bedPrompts also adds prompt GVChest "Open" ->
    ShipHomeService.Open (captain only, beside it, ChestReach 14) -> OpenPanel "ShipChest" { slot, name }. NEW
    Services/ShipHomeService: p.shipChests["<slot>"] = { beli, items = bag entries } (whole entries move: refine,
    cards, asc, contracts kept; stackables merge), handlers ChestStore / ChestTake { uid, qty } and ChestCoins
    { amount (+ store / - take) }, ChestStacks 24; GiveEntry gives a fresh uid to non-stackables. sink() -> SH.Spill:
    each stack loses floor(qty x SpillPct + rand), each single item goes with SpillPct chance, SpillPct of the coins,
    into 2-6 crates (SeaEventService.Spill: "TreasureCrate" box crates within SpillRadius, SpillLife 300 s, the crate
    load goes to whoever sails / swims through it via the N4 wreck loop; what does not fit the bag stays in the crate).
    PlayerService sends shipChests to the client; Panels.ShipChest (bag | chest grids with shopCard, coin row on top;
    init.client OpenPanel whitelist). Lune: ShipHull.RowStation reads main.CFrame.Position (Lune has no Part.Position,
    the oar bench warned in tests). Config GameConfig.ShipHome. test.luau "captain's cabin (H3)" builds a Sloop + cabin;
    ui_harness snapshots panel_ShipChest. Presets do not carry a cabin yet (H5).

  * 0.1.282-remake (Studio check of N4 0.1.277/0.1.278): ROB (+beli x1.5, drops, exp), RELEASE (+exp), the white flag +
    GVYield prompt -> UI.Choose and RECRUIT (flag, plate, ConsortOf, Faction = captain's, sails off when the captain's
    ship sinks) all PASS; stormsink leaves Wreck.Crates[tier] crates (3 for a Dinghy). Found + fixed:
    (1) server boot: init.server.lua ran ~50 Service.Start calls without one yield; with the world rebuilt at Play
    (place baked v61, code v69) Studio's "Script timeout: exhausted allowed execution time" fired after RecruitService
    and every later service never started (SeaEventService = wreck crates never bobbed / were never picked up,
    CoastBatteryService = Admin coastbattery "no fort on X", QuestService, ChestService, FruitService ...; no
    "server ready" line). The Start loop now task.wait()s after every Start and prints any Start over 1 s. The Init loop
    still runs in one go (a player joining between Inits would meet half-set-up services).
    (2) consorts: the rig is mended at Yield.RecruitRig (0.025 of max per s) while she follows (at RigBack 0.3 she
    crawled at ~5 studs/s and fell 500 studs behind), and consortCheck looks for foes within 360 of the CAPTAIN's ship
    (was: of the consort, so a straggler never joined the fight).
  * 0.1.283-remake (owner, Ship Home H4: "a room under the deck to keep food, weapons and cannon shot"; answers: Round
    Shot stays free, Chain / Bomb take Gunpowder from the hold first, food in it = the N5 Larder, Sloop and bigger):
    ShipParts `CargoHold` (Hull, max 1, hold = true, footprint 3 x 0.5 x 3 = the hatch). ShipHull.HoldRoom(design, it)
    = the room under it in design studs: H.Hold.Len 10 long centred on the item, from Floor -5 to Ceil -1 (the top
    layer's underside), half width = the narrowest hull layer it crosses minus Wall 0.5 (cap MaxHw 5, MinHw 2.5); every
    room layer and the layer under the floor must cover the whole length, else nil + why (Compute -> problem, so a
    Dinghy can't take one). BuildHull cuts the room out of those layers and the hatch opening (Hatch 1.5 half size,
    hx clamped inside the room) out of the deck with minusRect (up to 4 boxes per run; seams / iron bands skipped on
    cut runs). Physics is unchanged (it reads the design, not the parts). buildHold (H.BuildItem branch): coaming +
    see-through grating over an invisible collidable plate `HoldHatch`, floor planks, wall lining + ribs, ceiling
    beams, `HoldLadder` (non-colliding rails + rungs at the hatch's bow edge), provision shelves `HoldStores` (sacks,
    crates, jars, a ham) on the port wall, an arms rack (sabres, muskets) on the starboard wall, powder kegs + a
    round-shot pyramid at the bow end, a hanging lantern (PointLight 20), and `HoldRoom` = invisible box over the room.
    Names avoid the existing decor parts "Hatch" / "Ladder". ShipService bedPrompts: hold prompts GVHold "Go Below"
    (hatch), "Climb Up" (ladder), "Open" Ship's Stores (shelves) + ship.holdBox. ShipHomeService (now chest + hold):
    GoBelow teleports to the ladder foot (anyone aboard; pressed from inside = GoUp), GoUp = on deck just astern of the
    hatch; a 0.25 s loop sets the character attribute InHold (inside HoldRoom, ship not sinking). Swim's inWater and
    Underwater's "camera under the surface" skip InHold, and Underwater hides World.Ocean's parts locally
    (LocalTransparencyModifier) while in the hold: the room sits under the waterline and the water planes cut through
    it. Stores: p.shipHolds["<slot>"].items, captain only, standing in the room; ItemDB.HoldCategory(id) = food
    (ingredients, healing consumables) / powder (Gunpowder, Ammo, bombs) / arms (weapons), nil = refused ("keep it in
    the Treasure Chest"); GameConfig.ShipHome.Hold = stacks per shelf (10 / 6 / 10). HoldStore / HoldTake requests.
    The hold never spills when the ship sinks (only the chest does). fireMain / shotFor: Gunpowder in the hold counts
    with the bag; HoldTake takes it from the hold first, the rest from the bag. Client Panels.ShipHold (shared
    shipStore with ShipChest: shelf tabs with fill counts, bag filtered to that shelf, a hint per empty shelf);
    PlayerService sends shipHolds; OpenPanel whitelist. Builder suggestions: CargoHold midships, CaptainCabin astern.
    test.luau "cargo hold (H4)": Sloop + hold valid, Dinghy refused, built hold has its named parts + lantern, no
    colliding hull block inside the room or over the hatch. Not checked in Studio (no Blender / python on this PC for a
    render either). The Sloop / Galleon presets get the hold in H5.
  * 0.1.284-remake (Studio check of Ship Home H1-H4, 0.1.283): all pass - Dinghy 3 seats (HelmSeat on the OarBench +
    2 BenchSeats), MaxSpeed 32, crew sit; Bunk Sleep sets the spawn and a death respawns beside the bunk; Treasure Chest
    coins / store / take; sinking spilled 2 TreasureCrates with 30% of the coins (swim-over pickup); Cargo Hold Go Below /
    Climb Up / Stores (food + Gunpowder shelves), two Chain Shot volleys took 2 Gunpowder from the hold, none from the
    bag. Fixes: (1) the blue "sea" seen inside the hold was Controllers/VoxelSea's wave columns rising through the hull
    (NOT World.Ocean: hiding those did nothing); VoxelSea.updateDry finds the HoldRoom of the nearest ship while the
    local character has InHold and stepTier hides the cells under that room (+1 cell) like land. Underwater.hideSea
    (LocalTransparencyModifier on World.Ocean) stays for the lowered flat sea. (2) Controllers/SeaMorale's ScreenGui had
    DisplayOrder 4, above GrandVoyageUI (0), so the MORALE bar sat over open windows (Stores tabs, chest STORE 1K):
    now -1. Test notes: Interact-styled prompts can be fired from client execute_luau with InputHoldBegin/End when
    the player stands within MaxActivationDistance; Admin "field" Gunner:30 unlocks Chain Shot; Admin "shiphurt"
    999999 sank the Sloop at once.
  * 0.1.285-remake (owner, Ship Home H5: the Sloop / Galleon presets as homes, from the deck-plan refs): new part
    Quarters ("Crew Quarters", conform "cabin" + quarters = true: the cabin's walls / door toward midships / standable
    roof / lit windows, then ShipHull returns early with a red-and-gold rug and a lantern instead of the TreasureChest
    and desk; crew 2, scaled by the room footprint like every crew part: +3 on the Sloop, +5 on the Galleon; 4 crew
    made it +6 / +10). ShipPresets.sternCabin(d, bunkX, len, stairX, frontRail, railX): CaptainCabin z 0..len with the
    captain's Bunk beside the chest, Helm on the roof at CABIN_TOP 4.85 (1.125 x 4 + 0.35), roof railings + lanterns,
    and a stair each side in two flights (PlankBlock sy 0.6 step block + Stairs sy 0.6125 on it, Stairs sy 0.6 below:
    0.8 per step = 1.2 in game, under the 2.3 a character steps; one 4.85 flight would be 1.6 per step). Sloop: cabin
    z 0..8, stairs 8..16, CargoHold z17, guns 18.5 / 22.5, OarBench 26, Quarters z 28..36 with a Bunk each side (r 180),
    fore mast moved 34 -> 38, barrels dropped (a 4-stud Barrel did not fit anywhere clear). Galleon: cabin z 0..12,
    stairs 12..20, crates, rope coils, CargoHold z40 between the two CrewCabins, Quarters z 55..65 (sz 1.25) with 4 Bunks
    (r 90, mirrored), SmallMast on its roof, forecastle block + stair removed, light guns 49 / 53.5, OarBench 51. Weight
    Sloop 834 -> 963, Galleon 3116 -> 3166 (speed ~-3% / -0.6% at WeightDrag 0.04). Builder suggests Quarters (bow,
    midships) and Bunk (midships). Bought ships keep their saved designs. test.luau "ship homes (H5)": P.Check() clean
    (it was never run by the tests, only warned at server start), beds 3 / 5, cabin + hold + quarters, hold room fits,
    helm and top stair at the roof height, every Bunk inside a room clear of its walls, one TreasureChest per ship,
    quarters lit. Not checked in Studio yet.
  * 0.1.286-remake (Studio check of H5, 0.1.285): bought the Sloop, then the Galleon, into the empty slot 3 (the
    Sloop refunded by the swap): every part built, cabin (chest, desk, bunk), Quarters (rug, lantern, 2 / 4 bunks), helm on
    the roof, a character walked up both stair flights onto the roof (deck Y 8.3 -> 14.6), prompts Sleep 5 / Go Below /
    Climb Up / Open 2 on the Galleon. Fix: the Bunk's pillow sits at its local -Z = toward the bow at r 0, so the presets
    had heads toward the doors / the aisle: captain's bunk r 0 -> 180, Sloop quarters 180 -> 0, Galleon quarters
    90 -> 270 (mirrored copies follow). Test tip: Atmos rewrites Lighting every 0.1 s and execute_luau resets the camera:
    BindToRenderStep(Last + 10) that sets ClockTime 13 + the Scriptable camera every frame for ~12 s gives daylight shots.
  * 0.1.287-remake (Ships v3 N5, docs/Plan-Ships-v3.md sec 5): Galley Stove + Larder. Part GalleyStove (Utility,
    weight 25, max 1, stove = true; ShipModel: iron body on a brick hearth, glowing firebox door at local -Z with a
    PointLight, a hidden part "GalleyFire" carrying a Fire, stew pot + ladle on top, chimney with Smoke at local +Z).
    ShipHull.Compute: a stove on a hull shorter than H.StoveMinLen 20 sets holdWhy ("needs a Sloop or bigger").
    ShipService bedPrompts -> CookService.DressStove: "Cook" prompt (ObjectText Galley Stove), tag CookFire, attr
    ShipOwner; CS.NearFire now returns the fire part and skips ship stoves of other crews (captain + party only);
    on that ship's stove the player holding the R3 "Cook" station gets MasteryService.TimingStart(..., greenMult =
    GameConfig.Galley.CookGreen 1.5, capped 0.6). The Larder = the Cargo Hold's Provisions shelf (p.shipHolds[slot],
    food stacks GameConfig.ShipHome.Hold.food 10) on EVERY ship: "OpenLarder" (LARDER button right of the MORALE bar,
    captain only) opens Panels.ShipHold with args.larder (Provisions tab only, title Larder); HoldStore / HoldTake with
    larder = true use atBox "larder" (own ship under your feet, no room needed, food only). ShipHomeService.MealTick
    from slowTick: with recruits aboard (ship.crewN > 0) the crew eats the best cooked dish (Recipes id / _2 / _3 =
    1-3 stars; raw ingredients are not eaten) every Galley.MealEvery 1440 s (one in-game day): morale + MealMorale
    {5, 10, 15}[stars], none = -Hungry 5, a toast to everyone aboard; ship attrs Larder (dishes) + MealAt (server time)
    -> SeaMorale shows "LARDER: n DISHES • CREW MEAL IN m:ss" under the bar. Presets: Sloop quarters bunks now r 270
    at x 3.5 z 30 (side walls, like the Galleon) and the stove at the bow end (0, 33.9, r 180, door to the aisle);
    Galleon stove on the main deck at z 34 before the hold hatch. Builder suggests GalleyStove midships. test.luau
    "galley stove + larder (N5)": part + config, a Dinghy can't take one, one stove per preset clear of every deck item
    and of its room's walls, the built stove has GalleyFire + Fire + light + smoke. Not checked in Studio yet.
  * 0.1.288-remake (Studio check of N5, 0.1.287): bought a Sloop into slot 3 (the H5 test Galleon refunded), summoned
    it: stove at the bow end of the quarters (sideways bunks, pillows at the walls), "Cook · Galley Stove" prompt,
    CookStart / CookFinish at the stove gave 3 and 2 star dishes, the R3 Cook post made the green 0.08 -> 0.12 (x1.5).
    LARDER button (real click) opened the Larder window (Provisions tab only, 0/10), STORE moved both dishes in, and
    they were still there after a Stop / Play. New Admin "meal" (GuildWarService; value "low" sets morale 25 first) +
    Dev tab row "Galley + Larder (N5)" (Crew meal now / Morale 25 + meal / +6 Raw Meat / +3 Fresh Fish): meals ate the
    3 star dish first (+15), then the 2 star (+10), then a bare larder (-5 + toast); readings were +8 higher from the
    +4/s by-land recovery. The bar read "LARDER: 0 DISHES • CREW MEAL IN 23:52". Test tips: summoning sits you in the
    HelmSeat (unseat before walking); the title PLAY button takes clicks through user_mouse_input at its
    AbsolutePosition once the server logged "world built" (computer-use clicks did nothing this time). The Galleon's
    deck stove was not looked at in Studio (offline test only).
  * 0.1.289-remake (owner "Start N6", Ships v3 N6 crew loyalty; owner answers 8 Dec: NO wages (food + Ideal only),
    deserters are gone for good (no contract left), contracts shown in the Sailors window as cards with the sailor's
    face and still tradable; consort fleet loyalty / instigator / betrayal sails moved to N7 with mutiny):
    Config/Recruits R.Loyalty (Start 60, Legend 45, ContractStart 50, meal Star {1,2,4} + Favorite 8, Hungry -8,
    Cooldown 45 s per deed, VoyageEvery 600 s aboard, IdleEvery 1800 s off the ship, Desert 20, GrumbleEvery 120) +
    R.LoyaltyTiers Devoted >= 80 x1.2 / Content >= 40 x1 / Grumbling >= 20 x0.5 / Disloyal x0 (R.Effects multiplies the
    job + trait effect, so ShipService's Bonus, reload and crewTick repair / heal follow it; a tier change clears
    ship.crewSig so syncDeck re-applies). R.Ideals (Freedom / Order / Gold / Glory / Kin / Horizon: icon, like, hate,
    yes / no lines), R.IdealOf(seed + 7177) and R.FavDish(seed + 5521, any non-Feast recipe) are never saved.
    R.IdealEvents = deed -> loyalty per Ideal (R.IdealOnce skips the cooldown). p.recruits[i].loyalty (normalize fills
    old saves; Record carries it). RecruitService: RS.Loyalty (clamp, tier toasts, MarkDirty), RS.Ideal(player, deed)
    (every sailor not resting reacts; the ones with a model say a line in a CrewSay BillboardGui for SayFor s; one
    "Crew: n liked it, m didn't" toast), RS.PortCall (Ship.Dock: loyalty < Desert = removed, crew -1, CrewLost deed),
    loyaltyClock from crewTick (Voyage / Idle deeds, a grumble from a sour sailor in sight). Hooks: PvP OnShipSunk
    (SinkMarine / SinkPirate / SinkMerchant), OnPlayerKilled + duel win (PvPWin, Bounty), boss kill (Boss); ShipService
    yieldChoice rob (RobShip / RobMerchant for faction Town) / release (Release), Dock (Flee = hull < 30% and hit in the
    last 30 s; then PortCall), leaving a storm after stormK > 0.3 (Storm), DamageShip sets ship.lastHitAt; MobBrain deeds
    (Spare / RobShip / Arrest); ChestService (Chest); ShopSell (Sell); UnlockIsland (Discover); WorldFirst rank 1
    (WorldFirst); ReviveCrew (Revive); a sailor that got up alone after the down time (LeftDown). Meals:
    ShipHomeService.ServeMeal: each sailor aboard (RS.Aboard with followers) takes one dish, their favourite first, else
    the best -> loyalty Star + Favorite, none left = Hungry; morale = MealMorale[best eaten] - Hungry if anyone went
    without; a 3 star dish = Feast deed; old unnamed deckhands alone share one dish. Contracts: MakeContract stores
    from = UserId + loyalty; SignContract keeps it for the same captain, else ContractStart. CrewStatus sends loyalty,
    ideal, fav, look (Recruits.Look, server only) per sailor + contracts (bag CrewContract items). UI/CrewPanel: face
    portrait (VoxelChar.Preview + FitCamera on VoxelHead), LOYALTY bar + tier, Ideal chip (tooltip likes / hates),
    "Loves <dish>", mood line, CONTRACT button (UI.Confirm), "Crew Contracts in your bag" cards with SIGN; window
    860x660. Admin "loyalty" ("+20" / "-20" / "port" / "deed:<Deed>") + Dev tab row "Crew Loyalty (N6)". test.luau
    (Random shim like bake.luau) "crew loyalty (N6)": numbers, tiers, Effects x mult, Record, deeds name real Ideals,
    IdealOf stable, FavDish cookable, every Ideal shows up. Not checked in Studio yet.
  * 0.1.290-remake (Studio check of N6, 0.1.289): Sailors window shows the sailor's face (VoxelChar portrait), LOYALTY
    bar + tier, Ideal (Gold), "Loves Sea Grog", mood; deeds through Admin "loyalty deed:<Deed>" moved loyalty by the
    table (Chest +3, RobShip +5, Release -4, Sell +2, SinkMerchant +3, RobMerchant +5) with "Crew: n liked it" toasts
    and a tier toast ("is now Devoted (works x1.2)"); a meal with the favourite in the larder: 82 -> 91 (+1 star +8
    favourite), larder 3 -> 2 (one sailor = one dish); loyalty 11 + port call = the sailor left for good (crew 0).
    MakeContract -> "Crew Contracts in your bag" card with face + "Your own contract: loyalty 85 (Devoted)", SIGN
    (real click) put them back at 85. FIX: the CrewSay line sat on the sailor's nameplate and behind the captain:
    now StudsOffsetWorldSpace y 8 + AlwaysOnTop (so MCP screen_capture will not draw it; check with a computer-use
    screenshot). The port-call test deleted the owner's only sailor from the save (it is permanent by design), so
    0.1.290 adds RS.Rehire / RS.RehireDeserted (this session's deserters are kept in a weak table) + Admin "loyalty"
    "rehire" and "json:{record}" + Dev button "Bring deserters back"; Osk Dunmore was put back from the last autosave
    (DataStore read from the Play server: Edit-mode DataStore writes are refused) and saved. Test tips: Request
    RemoteFunction can be invoked from a Client execute_luau (InvokeServer(action, payload) returns {ok, msg, data});
    MCP user_mouse_input / keyboard stopped reaching the game mid-test (the window would not close), computer-use
    clicks on the Studio viewport worked.
  * 0.1.292-remake (owner: Sloop / Galleon too small next to the characters; also "make the shipyard bigger"): the two
    big presets are x1.5 in length, beam and depth; the Dinghy is unchanged. Furniture stays character size (doors,
    bunks, stove, cannons, helm): rooms just get more floor. `Config/ShipPresets`: new sloop() (nodes 0/21/45/66,
    bow 8, stern 2, wall 2; sternCabin len 7.5 h 8.75, Quarters sz 1.5, masts sx 1.8 sy 1.5, Jib sy 1.5, RamHead s 1.5,
    bigRudder) and galleon() (nodes 0/24/66/93/108, bow 12, stern 3, wall 2.5; cabin 11.25 x 12.75, Quarters sz 1.9,
    CrewCabin s 1.5, two OarBenches, Heavy + Light cannon pairs, Keel sz 2.4, LionHead s 1.5); the old ones are kept as
    oldSloop() / oldGalleon(). `P.Grow(design)` = an untouched old Sloop / Galleon save (same hull nodes + same item
    counts, Rudder ignored, missing GalleyStove allowed) becomes the new preset with its name / paint / material kept;
    `paid` and `gift` rise by the cost difference (the extra is a gift, so selling never makes money from it).
    DataService runs it after Shrink on load (pcall). Customised designs keep their size. `ShipHull`: MaxLength 144,
    MaxBeam 45, MaxDepth 18, MaxItems 300, new MaxBow 24 / MaxStern 15 (Sanitize + Builder handles), thrust scale max
    2.7, Railing max 6, `H.HoldLen(hull)` = clamp(L*0.23, 10, 15) for the hold room. `ShipModel.SizeClass`: Sloop <= 20
    rows (was 12); DressHull depth / prow / bowsprit / quarterdeck scale with the class. NPCShips hulls longer than 7
    rows x1.5 (Marine2/3, Pirate2/3, Merchant1/2/3). SeaBeasts Swallow maxRadius 28 -> 40. `Ship.DockLaunchCf(design,
    cf)` pushes a launch out by max(0, halfLength - 70) so a Galleon does not spawn into the pier (Launch + TestSail).
    Deck crew posts spread by ship size (stepZ = max(4, L*0.08), offX = max(1.5, W*0.18)) and stand at deckAt().
    Builder camera clamp 220 / zoom 300. Numbers (tools/test.luau): Sloop weight 2402, HP 19384, crew cap 8, speed at
    wind 1 59.1 (was 61.2), cost 63k beli + 380 Wood (was 34.7k); Galleon weight 8690, HP 98748, crew cap 31, speed
    47.5 (was 51.9), cost 225k + 1325 Wood (was 111k); turning ~33% slower. Studio check (PASS): the bought Sloop preset is
    78 x 68 x 117 (the old one 49 x 46 x 78), class Sloop (corrected in 0.1.296: the owner's slot 2 Sloop is a
    pre-0.1.280 preset without Quarters / Stairs / Stove, so P.Grow leaves it at the old size); walked the stair flights to the cabin roof, quarters
    and hold (22.5 x 6 x 22.5) roomy, a recruit stood on deck; an old Galleon saved through BuildSave into slot 3,
    then BuyShipPreset Galleon (needs Wood "Ship Timber") = 126 x 85 x 189, class Galleon, launched clear of the
    Daybreak dock (root -597 -> -621). Screenshots: side-session notes ship-x1.5/*.jpg. Test tip: dark docks ->
    Settings (O) -> Developer -> Time of Day "Noon" (a RenderStep Lighting override from execute_luau does not stick).

  * 0.1.293-remake (Ships v3 N7, owner "Start N7"; plan sec 7 + the consort fleet loyalty moved from N6): config in
    `Config/Recruits` R.Combos / R.ComboOrder / R.ArmFor / R.CoverMe / R.Mutiny / R.Fleet (+ FleetIdeal / FleetInstigator /
    FleetCaptain from a consort's seed).
    CREW COMBOS: a Devoted sailor (loyalty 80+) of that job aboard (`RecruitService.Devoted` over `RS.Aboard(player, true)`)
    unlocks its combo; loyaltyClock publishes the list as player attr `CrewCombos`, cooldowns are player attrs
    `ComboReady_<id>` (server time). Request `CrewCombo { id }` -> `ShipService.CrewCombo` (aboard your own ship, no
    mutiny): Crossfire (Gunner, 75 s) arms `ship.crossfire` for R.ArmFor 20 s, fireMain's next volley calls
    `Ship.CrossfireAfter` = 0.9 s later every gun fires again (ignoreReload, x0.8) at an enemy on the OTHER side if there
    is one (crossAim), else the same point; Ramming Speed (Rower, 90 s) `ship.ramUntil` 6 s = maxSpeed x1.8 in stepShip
    + `Ship.RamCheck` (a hostile hull within (r1 + r2) x 0.75 ahead: 12% of her max HP + 6% of yours, a leak opened,
    5% back to you, once); Brace! (Carpenter, 60 s) `ship.braceUntil` 4 s halves DamageShip + plugs 1 leak; Hot Meal
    (Cook, 90 s) everyone aboard +25% max HP, push `StaminaFull` (Controllers/Stamina refills), morale +10 (Ship.Cheer).
    Buttons: ship card (ShipActions) row "CREW COMBOS" (Sailing row5, tooltips), no hotkeys (every free letter is taken
    by Controllers/Hotkeys). The combo leader shouts the name (RS.ComboShout = sayOver). COVER ME: CombatService.
    DamagePlayer asks `RS.CoverMe` for monster (info.by) / PvP (info.killer) hits: a Devoted FOLLOWER within 14 studs,
    up, 45 s cooldown, steps in front of you (At attr) and takes the blow (hurtCrew) -> you take nothing, "COVERED!".
    MUTINY (RS.MutinyStep from loyaltyClock, check every 15 s at sea, captain aboard): Disloyal >= half of the sailors
    aboard AND ship morale < 10 -> warn phase 12 s (player attrs Mutiny / MutinyEnds / MutinyLeft / MutinyQuell %,
    lines over their heads), `MutinyQuell` request = one roll if WIL >= 60 or Conqueror Toki (0.35 + WIL x 0.006
    + 0.3 Conqueror, max 0.95): success = they go to loyalty 25 + morale +15; fail / time up = FIGHT: their deck figures
    leave (RS.Standing skips `mutiny[player].seeds`, crewSig = nil), each becomes a monster (R15 rig + VoxelChar.Apply of
    the sailor's own look, def from `Ship.CrewDef` with HP 220 + 160/star + 18/level, ATK 14 + 8/star + 1.2/level, no
    EXP / drops / beli = no farming, aggro, Provoked onto the captain), `ship.mutiny` = maxSpeed 0 (she drifts). Loyal
    sailors on deck fight them by themselves (deckTick hits mobs on deck). A mutineer at 0 HP is tied up (onDeath ->
    loyalty 30, stays); all tied = "Mutiny crushed" + morale +15. LOSE = you fall / are downed, leave the deck by more
    than radius + 40, the ship sinks or 150 s pass: the ones still standing leave p.recruits for good (kept in the
    session's `deserted` list so Dev "Bring deserters back" undoes a test) and `ShipHomeService.TakePurse` takes HALF the
    ship's Treasure Chest coins (owner: the Ship Purse = that chest since there are no wages). 600 s cooldown after any
    end. Mobs are removed with MS.Vanish (MS.Remove runs onDeath = would count as tied up). Logging off ends it.
    Client: Sailing `updateMutiny` = red bar top middle (countdown, how many left, QUELL button with the chance).
    CONSORT FLEET (ShipService, after makeConsort): every consort gets `ship.fleet` = seed, loyalty (Start 55), its
    original Emblem + SailColor, instigator (30% from the seed, never shown), captain name, Ideal; saved in `p.fleet`
    { seed, def = ship.npcId (new, set in spawnNPC), name, loyalty, emblem, sail } (fleetSave) and dropped when she sinks.
    `Ship.FleetTick` (every 2 s): the captain's ship at sea (> island radius + 250 from land) -> the saved ships sail out
    one at a time (FLEET.Rejoin 4 s) 170 studs astern (joinSpot keeps clear of islands), or a consort that is still
    sailing off turns back. Loyalty: crew meal time (ShipHomeService.MealTick -> `SH.FleetMeal`) = one dish per ship,
    best first, +4 + (stars - 1), none = -6 ("Your fleet: n ships fed" toast); deeds (RS.Ideal -> `Ship.FleetIdeal`) at
    half the crew values by the captain's Ideal. Plate "⚓ You's <ship>  <Ideal icon> <loyalty>" (red-ish under Warn
    30 + "Grumbling in the fleet" toast). An INSTIGATOR under Betray 20 -> `betray`: the whole fleet leaves p.fleet,
    `turnedOn = captain` (hostile() makes them fight that captain's ship and consorts), sails take the instigator's
    original Emblem / SailColor (SailArt cleared, Faction Pirate, CrewName "<captain>'s turncoats", "☠" plate, BETRAYAL!
    FX), target = your ship, they sail off after 300 s. A saved instigator already under Betray turns 20 s after it
    rejoins. Port call (Ship.Dock -> `Ship.FleetPortCall`): a plain consort under Desert 15 leaves the fleet for good.
    Sailors window: "⚓ Your fleet" rows (ship, captain, Ideal with likes / hates tooltip, loyalty bar).
    Dev tab "Combos + Mutiny + Fleet (N7)": Combos ready now (Admin `combo reset`), Mutiny (Quell window) / fight now /
    End (Admin `mutiny warn|now|end`, RS.ForceMutiny uses every sailor aboard), Fleet loyalty +-20 / betrays you / port
    call (Admin `fleet`). tools/test.luau block "combos / mutiny / fleet (N7)". Checked in Studio 0.1.295 (below).

  * 0.1.294-remake (N7 test aid): Dev "Combos: any job (test)" (Admin `combo any`, toggles player attr `ComboAnyJob`):
    any Devoted sailor aboard leads every crew combo (RS.Devoted skips the job check), so all 4 can be tried with one sailor.
  * 0.1.295-remake (N7 Studio check, PASS): FIX the free-walking R15 mutineer fell through the moving hull (stood at
    Y -41 under the Galleon, out of reach). `ShipService.MutineerAboard(ship, r, def, at, onDeath)` builds it like an NPC
    ship's crew: VoxelChar.Preview of the sailor's look, welded to the root (DeckWeld, C0 in deck space, deckAt height),
    static def, put in `ship.crew` with role "mutineer" so crewStep walks it to the captain and swings
    (CombatService.MonsterHit); `Ship.MutineersOff` drops them from ship.crew (nil again on a player ship) at mutinyEnd
    / PlayerRemoving. subdue only RAISES loyalty to WinLoyalty 30 (a Dev mutiny of a Devoted sailor no longer drops him).
    Results (Galleon, Osk Dunmore Gunner L85): Crossfire 1 gun then 4 more at +0.9 s + "CROSSFIRE!" (armed 20 s only);
    Brace 2000 damage -> 1021 + leak plugged; Hot Meal +791 HP (25%) + 89 s cooldown; Ramming MaxSpeed 74 -> 134 -> 74;
    CREW COMBOS card buttons with countdowns; mutiny warn bar (0:09, Quell 71%) -> QUELL success, second try refused;
    fight: "Mutineer Osk Dunmore Lv.70" on deck, walks to 9 studs and hits the captain, 15 hits = tied up, loyalty kept,
    MaxSpeed 0 -> back; LOSE path (left the ship / time out): sailor leaves p.recruits, half the chest (slot 3 test chest
    held 0); fleet: recruit -> plate "⚓ <you>'s Bandit Dinghy 🏆 55", +-20, crew meal +4 + "Your fleet: 1 ship fed",
    dock -> relaunch = "turns back and rejoins your fleet", betray = sail 2C2C30 + Bandits emblem + "☠ Capt. ...'s
    turncoats" + BETRAYAL! toast, out of p.fleet, fires on your ship (ShipHit); port call: L15 stays, L0 leaves; Sailors
    window "Your fleet" row; Cover Me on land: a bandit hit -> "COVERED!" once Osk walked up (3 studs). Test pitfalls:
    the owner's sailor was lost twice by lose-path tests (a scripted MoveTo after the mob off the deck, a fight left to time
    out while patching) and restored from a DataStore version (GV_Player_r1 p_<id>, ListVersionsAsync + GetVersionAsync,
    `.data.recruits`) with Admin `loyalty json:{record}`; the deserted list only lives one server session. Attack with
    the Bounce fruit held flings the player off the ship; hold the equipped weapon instead (Hold w:<uid>).
  * 0.1.296-remake (owner, after 0.1.292: "sails a little wider than the hull, the Galleon faster than the Sloop, fix the
    hard turning: the lower the sails, the easier she turns"). Sails: a mast's sail is `ShipHull.SailUnit` (2.6 x G =
    10.4 design studs) x sx wide; `H.SailFit(hull, z)` = SailOver 1.1 x the beam where the mast stands, at least
    SailMinOfMax 0.8 x 1.1 x the widest beam (fore / mizzen over a narrow bow / stern stay ship-sized), at least
    SailWidth 1.25; mast scale limit 2.7 -> 4. Presets use `fit = true` (Sloop main 2.55 = 26.5 studs over a 24 beam,
    fore 2.05; Galleon 3.95 / 3.75 / mizzen 3.05 = 41 / 39 / 32 over 36); a new mast in the Builder starts at
    SailFit. `P.Grow` also widens a 0.1.292 - 0.1.295 Sloop / Galleon (hull = the new preset's, masts still at 1.8):
    only those masts change, the extra canvas cost is a gift. Speed: `r.hullSpeed` = clamp(sqrt(length / 60), 1, 1.35)
    multiplies ShipStats.Speed (real hull speed grows with the root of the waterline length; boats under 60 keep x1):
    at wind 1 Dinghy 64.9 (same), Sloop 59.1 -> 69.7, Galleon 47.5 -> 79.0 (wider sails + hull speed). Turning
    (player ships; NPC ships keep the old curve): x (1 + ReefTurn 2 x (1 - throttle)) = full sail x1, 2/3 x1.67,
    1/3 x2.33, sails off x3; the rudder grip reaches full at TurnGripSpeed 12 x WorldScale studs/s (was 40) and keeps
    TurnMinGrip 0.5 dead in the water (was 0.35), so slowing down to turn is not undone by the lost speed. Turn rates
    at full sail are unchanged (Sloop 0.206 rad/s = 11.8 deg/s, Galleon 0.073 = 4.2 deg/s); sails off: 35 / 12.5
    deg/s. tools/test.luau block "sails / speed / turn".
    Studio check (partial): the owner's slot 3 Galleon (bought on 0.1.292, masts 1.8) got the fitted sails on load
    (world 61.6 / 58.5 / 47.6 wide over a 54 hull; P.Grow second pass), MaxSpeed 121 (= 80.7 x 1.5), 117 reached at
    full sail; from astern the main sail reads a little wider than the hull (side-session notes
    ship-x1.5/0.1.296_galleon_sails_astern.jpg). Turning was NOT measured in Studio: MCP keyboard input arrived late
    and left SteerFloat stuck at -1, and firing ShipInput (an UnreliableRemoteEvent) from execute_luau did not steer;
    the console said the Assistant plugin changed version (restart Studio). The owner's slot 2 Sloop is a pre-0.1.280
    preset (no Quarters / Stairs / Stove, a Barrel, one Bunk) and does not grow: P.Grow only matches the 0.1.287
    preset's part list.
  * 0.1.297-remake (owner: "yes, grow them" = the older Sloops too): `P.Grow` now also grows a Sloop / Galleon on the
    old hull whose parts are a subset of the old preset's (no more of any part than the preset has) plus loose deck
    props of the older presets (`OLD_PROPS` Barrel 2, Crate 2): the presets bought before the H1 - H5 rooms (no
    Quarters / Stairs / Stove / Lantern / rails, one Bunk, a Barrel; the owner's slot 2 Sloop) become the new big
    preset, name / paint / material kept, the extra cost a gift. A ship with a part the preset does not have, or more
    of one (an extra gun or mast), is still left alone. Test: "an older (pre-0.1.280) Sloop / Galleon grows too"; the
    "customised" case is now an extra LightCannon (a Barrel alone no longer counts as customised).
  * 0.1.298-remake (coordinator for the owner: "C3 Tutorial for every Origin, build everything, test once at the
    end"): every Origin's tutorial walked in code, no Studio run (the combined run is S2 QA's). The chains are shared
    (Quests training() + Config/Tutorial Steps), so the parry "press + HOLD" wording and the teacher's muted Talk
    prompt (0.1.251) already cover all five Origins. Fixed for all of them:
    - Step 7 (Skill): a new character has learned no weapon art (its free skill point is unspent) and Combat.BarId
      skips a dim skill, so Skill 1 / Skill 2 did nothing; the Hammer's 7 Shipwright arts filled the 6-skill row and
      pushed Heavy Attack / First Aid off it (no castable skill at all). TutorialService.Sync teaches the first art of
      p.class when step 7 starts (teachFirstArt: paid with a skill point when there is one, Notify "<teacher> taught
      you ..."; nothing if any art of that class is learned). TutorialHints shows the keys of the first 2 READY skills
      of the thing in hand (Combat.HeldSkills; touch pulses that slot, `skill<i>`), the config caps are the fallback.
      Each teacher's step 7 lines gained "here's your first one".
    - Step 5 (Combo): the 3-hit window was a fixed 1.4 s; a new Hammer swings every ~1.28 s (quick 0.85 x interval
      1.5). Window = max(1.4, interval x quick + 0.6, M1 reset + 0.35).
    - Yard spots (Tutorial.Yard.avoid = 20): props keep 20 studs from every NPC but the teacher (WorldBuilder.NPCs)
      and every enabled prompt near the yard (chests ...), so E (Skill 1) is never taken by the Bounty Board, the
      Marine Registrar, a trader or a shop's walk-in ring; falls back to any free spot when none is clear.
    - TutorialSkip on the Castaway chain (training only, Daybreak) moves the main chain past T01 like finishing it.
    Checked per Origin: teacher NPC (Role Guide) on each island, kill targets / mini bosses exist (GullThief/GullBoss,
    DockRat/WharfKing, HulkJailer/HulkWarden, NavyRaider/TombDigger), only HulkJailer aggroes (10) and its camp is
    84 studs from Rattle Jack; Bounty Hunter's PB1 talks to the BossBoard (a Talk prompt, not a ring); kit = the PX3
    Report step (Castaway: Rowan before T11). Musket: 300 starter balls (CombatService.MusketStarter).

* 0.1.300-remake (S3 lane, owner: "build everything, test once"; offline only, NOT run in Studio): Origin chapters 2 + 3
  for all 5 Origins (docs/Plan-Origins-v2.md O4 + O6) and the Echo Conch Haven line (O5).
  - `Config/OriginChapters` = 10 chapters (Ch2_/Ch3_ + Origin id) written in the Legends step language
    (Talk role+island / Arrive spot / Kill [+secret] / SeaWin / Raid / Defend / Sail zone+night / choice / endings).
    `unlock`: chapter 2 = Lv 12 + main quest at M01 (Marmalade) and not in the prologue; chapter 3 = Lv 45 + chapter 2
    done. A step may carry `done = { speaker, lines }` (said 0.4 s after the step clears, after the NPC's own line).
    Endings: title, items, beli, rep (paid once per ending, `paid`), `haven = true` (O5). Self-checks at load reuse
    `Legends.CheckCond` (exported in 0.1.300).
  - Engine: `LS.Apply(s, kind, target, info, night, book)` and `LS.DeliverGoals(s, book)` take an optional
    `{ order, defs }` book (nil = the Legends); a story without `trigger` never unlocks itself. Chapters save in
    `p.chapters` (own active/done/counters/paid), so they never count as Legends (hidden count, trial, World First).
  - `Services/OriginChapterService`: LegendService.Event hands every event to `OCS.Apply`; the 2 s spot check calls
    `OCS.Tick` (unlock + "ChapterUnlock" push); `wantedSecrets` also spawns a chapter step's secret mini boss;
    `ChapterChoose` {id, choice}; endings push "ChapterEnd" + "Loot" and run QuestService.Check (trial).
    View = `LegendView().chapters` (origin, active[] with step text / have / need / choices, done[], next).
  - New Legends event kinds: `SeaWin` (SeaEventService.trialWin, any won Sea Event, target = event kind) and `Raid`
    target "Convoy" (a robbed convoy).
  - 10 secret mini bosses in `Legends.Secrets` (Saltjaw, GulletJim, RedLedgerRook, TurnkeyBrask, MossbackGuardian,
    Hollowmere, Brasswell, OldVarn, QuartermasterSilt, InkSentinel); chapter-3 ones sit at Lv 50-60 (test: a
    secret is never below its chapter's unlock level). 13 Special titles, 5 Legendary chapter-3 accessories
    (LanternShellNecklace, Branch167Epaulets, BlackLedgerCharm, RumholdEarring, QuillfeatherPin; voxel models in
    Config/Accessories).
  - Trial "Origin's Call" (kind Origin) is live: `QS.TrialProgress` = `OriginChapters.FinalDone(p)`. E05 now needs it.
  - O5 Haven line: `p.conchHaven` (attribute ConchHaven) from an ending with `haven` (Outlaw ch 2, Castaway ch 2
    "pirate"). Echo Conch window gets a Haven tab: FactionShops BlackMarket stock at the Pirates-standing price
    x `EchoConch.HavenExtra` 1.15; refused when Pirates = Hated, hurt < NoShopAfterHit, inside a MarineTowns island
    radius, or within HavenCooldown 60 s. Paid at once, saved in `p.havenOrders` { id, qty, at }, delivered by the
    3 s conch refresh loop after HavenDelay 20-40 s (also after a rejoin) with FX "GullDrop" (client: a block gull
    glides over and drops a parcel).
  - Client: Quests -> Legends "Your Origin" section (cards, progress bar, choice buttons, finished chapters + title,
    the next locked chapter), "ChapterCard" under the hunt card / tracker, banners on ChapterUnlock / ChapterEnd.
  - Dev tab "Origin Chapters (O4-O6)" = Admin `chapter` "2" | "3" | "2:last" | "2:reset" | "haven".
  - Tests: test.luau "origin chapters O4-O6" (unlock gates, Ch2_Outlaw walked to its ending, choice, titles / items /
    secret levels) + trials board now passes Origin's Call; ui_harness renders Quests -> Legends with a fake chapter.
    To check in Studio (combined S2 QA run): unlock banner at Lv 12 after Marmalade, each secret spawning at its
    spot, step dialogs, the Castaway choice buttons, the Haven tab + gull parcel, Origin's Call on the Trials board,
    the new titles / accessories, Dev buttons.
  * 0.1.301-remake (coordinator for the owner: "polish the UI that still doesn't look good", build everything, test
    once at the end; checked offline only: UI harness PC + phone, PNG renders, test.luau, selene):
  - UIKit: inside windows a raw `T.Gold` button now turns into the `gold` variant (like T.Orange). New helpers
    `UI.ButtonTextMax(btn, n)` (caps a button's scaled label), `UI.RowTextMax(labels, innerWidth, max)` (the cap the
    longest label of a row fits) and `UI.CountBadge(parent, n, z)` (small red count badge on a corner, hidden at 0).
    Rule: a row of buttons gets ONE text cap so a long label is not tiny next to a huge short one.
  - Panels.PageTabs (Skills / Stats / Talents): label only, unspent points = UI.CountBadge (the "SKILLS 3" labels
    ran into each other and the title plaque).
  - shopCard (Shop, Black Market, Commissary, Fence, Treasure Chest, Cargo Hold): button widths follow label length,
    one text cap per row, a second button with the same colour as the first turns `secondary` (bulk buy, ALL);
    Fence "SELL" + "ALL", chest/hold "STORE"/"TAKE" + "ALL"; FactionShop recolor keeps the bulk button secondary.
    Treasure Chest coin row: STORE 1K secondary, one text cap.
  - CrewPanel (Sailors): ORDER / STANCE = segmented control (picked `gold`, others `secondary`, one cap); CONTRACT
    secondary (also in the Tavern); the loyalty bar shows the number only (the tier word is the mood line).
  - Echo Conch shop: BUY 5 secondary. Informant: whisper button green (was T.Ocean). Auto Battle -/+ secondary.
    Dungeon ENTER = primary (was T.Red). Skills sidebar "SKILL TREE" without the emoji (its icon covered the S).
  - Shipwright: buy-card cost chips + "With order" line use fixed positions (the auto-sized chips overlapped in the
    renderer); slot buttons share one text cap.
  - Title screen: UPDATE LOG lines scroll inside a 300 px list (the box grew past the top of the screen).
  - Before / after: docs/screenshots/ui-polish/0.1.301-{before,after}{1,2}.jpg.
    To check in Studio (combined S2 QA run): Skills/Stats/Talents tabs + badges, Sailors, Shop / Black Market /
    Commissary / Fence / Treasure Chest / Cargo Hold cards, Echo Conch shop, Informant, Auto Battle, Dungeon,
    Shipyard (Buy a Ship), title screen update log.
* 0.1.302-remake (S2 QA, combined Studio test of 0.1.296-0.1.301): five fixes found in the run.
  - `UI/Quest.portrait`: the dialog portrait is a clone of the NPC and kept its CollectionService tags + Role / Island
    attributes, so `Quest.npcPos` (and any GetTagged("NPC") user) could pick the portrait at (0, 0, 0): the tracker
    read ~1,900 m and its arrow pointed at the world origin while you stood next to the teacher. Tags are stripped.
  - `Controllers/Readability.updateNav`: the screen-edge arrow loop declared `local t, b` inside
    `for _, t in ipairs(targets)`, so `t.text` indexed a number; the pcall swallowed it every frame since v0.6.5:
    only the first off-screen arrow drew and the sailing nav line ("🏝 island • m • Lv") froze on its first value.
    Renamed to top / bot.
  - `EchoConchService.inMarineTown`: `local isl, d = root and SeaZones.NearestIsland(...)` keeps one return value,
    so `d` was nil and a Haven order near Conch Bay / Bastion Rock failed with "attempt to compare nil <= number"
    (the client saw "server error"). Plain if + two returns.
  - `OriginChapters.NextLockedText(p, done, active)`: an open chapter 3 still showed "Chapter 3 ... opens at Lv 45"
    under Your Origin; open chapters are skipped now (OriginChapterService.View passes s.active).
  - `UI.CountBadge`: "99+" did not fit the 24 px pill (TextFits false, the "+" cut off): 34 px wide for 3 chars.
  - Combined test results: 0.1.296 / 0.1.297 / 0.1.299 PASS; 0.1.298 PASS (4 Origins); 0.1.300 PASS for chapter 2
    -> ending -> chapter 3, Your Origin view, Haven order + cooldown + GullDrop parcel (not seen: Castaway choice
    buttons, secret mini bosses, Trials board, which needs main quest E05); 0.1.301 partly (Skills page + tab
    badges, title update log). Test-save side effects: Pirates standing set to 60 (tier 2), Ch2_MarineCadet done
    and Ch3 open, prologues run for 4 Origins then switched off, ship slot 2 docked at Bastion Rock.
* 0.1.303-remake (S2 QA, leftovers test): two Dev commands for testing on one save.
  - Admin `origin` "<OriginId>": switch this save's Origin (p.origin + attribute Origin), so the other Origins'
    chapters (Castaway choice, their secrets) can be run without a new character. Dev tab Origin Chapters: Origin:
    Castaway / Origin: Marine Cadet buttons. A wrong id answers with the current Origin and the list.
  - Admin `trials` "step:<QuestId>": put the main story back (e.g. "step:T05") after "open" jumped it to E05.

* 0.1.304-remake (S3 lane; offline only, NOT run in Studio): chapter 1 split in two + the armada boss renamed.
  - Plan-Origins-v2 Q6, the plan's proposal: chapter 1 part 1 = the prologue on the home island (C3 Tutorial +
    mini boss, then sail to Daybreak, unchanged); part 2 = chapter "1b" in `Config/OriginChapters` (`Ch1_<Origin>`,
    `n = 1`, `label = "1b"`): 4-5 short steps back on the home island, unlock Lv 10 + main step T13 ("Next Port:
    Conch Bay", i.e. Daybreak's training done) and not in the prologue (`unlock.where` = the locked text). Endings: a
    Rare Special title (ShellBearer, AcademyGraduate, FirstPoster, RumholdNewblood, PageFinder), supplies, small rep for
    Cadet / Outlaw. Chapter 2 does not wait for 1b. `ch.label or ch.n` is what the view, banners and tracker show.
  - `Config/BossNames`: `N.ArmadaAdmiral = { full, short }` is the only place the Iron Armada boss is named; Monsters,
    Items (cape, maul desc), Legends (#21 name + hints + steps), Quests (Iron Tide trial) and Titles (FleetBreaker)
    build their text from it. Now "Don Kriex" / "Kriex" (owner exception recorded in CLAUDE.md, 10 Dec). Id
    `ArmadaAdmiral` unchanged.
  - Admin `chapter` takes 1 / 1:last / 1:reset; Dev grid buttons added. test.luau "origin chapters" = 15 chapters,
    walks Ch1_Outlaw to its end, checks the Lv 10 + prologue gates.
  - Still open: Plan-Origins-v2 Q7 (sea-1 structure: swap order / re-theme / boss traits), waiting for the owner's pick.
  - To check in Studio: 1b unlock banner after Daybreak's training at Lv 10 (each Origin), its steps on the home island
    (Outlaw: BlackMarket + PirateChief talks count), the boss name on the Barracuda boss, cape and Legend #21.
  * 0.1.305-remake GUI v2 phase A (owner, 10 Dec: "redo the GUI of EVERY window", style of a pixel-UI voxel RPG;
    plan, reference notes and the open points in docs/Plan-UI-v2.md; checked offline only: UI harness PC + phone,
    renders, test.luau, selene):
  - UIKit theme: Panel / Card / Inset near-black, Edge pure black, Bevel = the white inner line, Line light grey,
    Focus white, Trim white (headings), new T.Value cyan; UI.Gap = 6, UI.CORNER = 4.
  - `UI.CubeFrame(frame, opts)`: the 3-layer frame (black UIStroke edge, a light 1 px line on a child frame in a
    "CubeHolder" Folder, dark fill at BackgroundTransparency 0.1, corner 4). opts: fill (false = keep), alpha, edge,
    edgeColor, line, lineColor, lineT, corner. It reuses an existing Border stroke (UI.Button's "Edge" keeps its name)
    and compensates a UIPadding on the frame. UI.Window (edge 3), the title plaque, the X, every UI.Button and the
    Settings dark window use it; StarterGui.UITemplates.CubeFrame (src/startergui, new project mapping) is the
    same frame for Studio layout.
  - `UI.Brackets(obj, on, color)`: white L-shaped corner brackets (Folder "BracketHolder"), snap in with a tween.
    UI.SlotSelect and ItemSlot hover use them (attribute Selected keeps them on after hover).
  - Buttons: variants restyled (primary = near-white fill + black text, gold = dark + gold text, secondary dark,
    danger dark + red text); no drop shadow / gloss / lip (kept as hidden frames: older code looks them up). Inside
    windows every legacy Color3 that is not Green / Orange / Gold / Red now becomes secondary.
  - UI.TabBar open tab = primary; UI.Card flat dark + faint line; UI.Section heading white; scroll bars light grey;
    window corner glows + motes removed; UI.Dark palette black.
  - PixelUI: UICorner -> 4 px (was 0) unless PxKeep; TEXT_SCALE 0.82 -> 0.88, MIN_TEXT 12 -> 13.
  - tools/ui_render.luau draws Folder children (outside layouts). Note: its own Edge spawn wrote no PNG on this PC
    while the owner's Edge was open: the HTML files it writes were screenshotted from PowerShell instead.
  - Not changed yet (later phases): HUD, Crew window, tilted menus, Bag statue / 3D items, full screen mode.
    To check in Studio (combined S2 run): any windows (Bag, Shop, Quests, Settings, Skills, Sailors, Blacksmith):
    black edge + white line visible, buttons readable, brackets on hover / selected item slot, no layout broken.

* 0.1.306-remake (S3 lane; offline + bake only, NOT run in Studio): Whetstone Isle moved next to Daybreak.
  - Owner answer to Plan-Origins-v2 Q7 (not option ก / ข / ค): "the sword-training island near the start, between
    Daybreak [and the next island] but shifted left". Config/Islands Whetstone (side island, sword dojo) raw
    (150, -1400) -> (-840, -170): 40% along the Daybreak -> Conch Bay lane and 400 raw studs to the lane's left
    (heading NW, left = SW): west-southwest of Daybreak, left of Daybreak on the chart (x east, -z north). ~860 raw
    from Daybreak's middle (gap ~460 between shores), ~250 raw clear of the lane centre, ~1200 from Conch Bay.
  - Band 15-25 -> 10-20 (now an early island). RoninDuelist stays Lv 18 (Legends + chapter 2 Bounty Hunter use it);
    sword styles unlock by Weapon Arts (SwordStyles.ArtsLevel), not base level, so nothing else moves.
  - Whetstone builds from its own seed (WorldBuilder `fresh = true`, VoxelBase seed), so the shared rng order and
    every other island stay identical. Yaw (faces Daybreak) and its current to Daybreak are computed from x/z.
  - WorldBuilder.WORLD_VERSION 69 -> 70. Config/FruitSpots: Whetstone's 3 spots moved by the island's transform
    (old centre/yaw -> new), then checked against tools/fruit_spots.luau on the new bake.
  - To check in Studio: the island west of Daybreak's jungle camp, its dock facing Daybreak, the current to
    Daybreak, the chart position, sailing from Daybreak to Conch Bay not hitting it, the Duelists' Glade spot
    (Legends / chapter 2 Bounty Hunter), the sword master's Talk.

* 0.1.307-remake (Crew Orders lane; offline only: selene, tools/test.luau, UI harness. NOT run in Studio): Crew
  Orders CR2 + CR3 (owner: "Crew Orders: CR2 ตำแหน่งบนเรือ + Helmsman / Lookout / ทีมบุก -> CR3 Errand";
  docs/Plan-CrewOrders.md sec 4 / 7).
  - POSTS (`p.recruits[i].post`, Config/Recruits `R.Posts` / `PostOrder`): auto (= by job, the old rule) / port guns
    / starboard guns / oars / repairs (by the Hatch, else amidships) / galley (by the GalleyStove, else by the helm)
    / HELMSMAN / LOOKOUT (one sailor each: picking a new one sets the old one back to auto) / BOARDING (at the rails).
    ShipService.addRecruits places the deck figures by post (cannon side = dot with the root's RightVector, lookout
    = top of the first Rig model's bounding box), with fallbacks when a ship has no such spot; the nameplate shows
    the post. The job bonus counts at any post (no change to Recruits.Bonus). syncDeck's signature now carries the
    posts, and sets `ship.helmsman` / `ship.lookout` (the record) from who is aboard and standing.
  - HELMSMAN (ShipService helmThink, `ship.helmOrder`): while the captain is aboard but NOT in the helm seat, the
    old `steer = 0` becomes autopilot: course (keep the heading at the order) / island (visited only, heaves to
    Helm.IslandStop outside its radius) / point (sea spot within Helm.PointRange, wheel slice) / circle (a ship or
    sea beast picked, else the nearest within Helm.OrbitFind; broadside orbit at Helm.Orbit) / stop. Same steering
    and avoidance as NPC ships (Doldrums, wall, islands, ShipHazard rocks). Taking the wheel clears the order; no
    Helmsman aboard clears it too. Request `HelmOrder { mode, island | pos | target }`.
  - LOOKOUT (RecruitService lookoutTick, every Lookout.Every s while the captain is aboard): ShipService.LookoutScan
    = hostile NPC ships, sea monsters / sea beasts, storms + whirlpools within Range + RangePerStar x (stars - 1).
    Contacts nearer than Lookout.Near are not called; each contact once per Lookout.Repeat s, max 2 per scan.
    Toast with the bearing ("off the port bow", "on the starboard beam", "astern" ...) + `Lookout` push: the client
    (Controllers/CrewOrders) puts a blinking billboard over the contact (follows a ship / beast) for MarkFor s.
  - BOARDING PARTY (`CrewBoard { cmd = board | recall }`): needs the captain aboard and a hostile NPC ship with crew
    whose hull is within Boarding.Reach (hull radii subtracted). Sailors posted BOARDING who are aboard and up jump
    across: ShipService.BoardersOn = figures welded to HER root (DeckWeld), walked over her deck by boardStep
    (Boarding.Walk), blows every Boarding.Every s (crew attack x AtkK, through MonsterService.Damage as the captain).
    Her crew (crewStep) go for the nearest boarder unless the player they fight stands on her deck; their blows
    hurt the sailor's vitals (knocked out = dragged back aboard). All her crew down = Ship.StrikeColours (white flag,
    ROB / RELEASE / RECRUIT prompt as before) + deed `Boarding` (Glory 5, Freedom 2). Ends on recall, all boarders
    down, her sinking / yielding, or your ship more than Boarding.Return away. RS.Aboard leaves boarders out while
    across (their deck figures come back when they return); a leaving player's boarders are removed.
  - ERRANDS (CR3, `CrewErrand { seed, kind, mins }` / `{ seed, cmd = "recall" }`): order "errand" + `r.errand =
    { kind, mins, endsAt = os.time(), from }`, real time (offline too: the next login's tick settles it). Kinds
    (Config/Recruits `R.Errands`): forage (Wood + SailCloth, Carpenter fits), hunt (RawMeat + Spice, Cook), fish
    (FreshFish, Rower), salvage (Gunpowder + IronIngot, Gunner), trade (coins), scout (40 / 75 / 100% for 15 / 30 /
    60 min, +5% per star over 1: charts the first island along Islands.Route you do not know -> `p.scouted`, name
    only, no fast travel; Charts.Known takes it as a 4th arg, ChartsView + FruitService pass it, the profile sync
    sends it). Loot = blocks of 15 min x (0.6 + 0.4 x stars) x Skill x loyalty tier mult (x ErrandFit 1.5 when the
    job fits). Refused under loyalty ErrandRefuse 20, while knocked out or boarding. Away = no ship bonus, no
    Ideal reactions, not in the world. Back = the old order (Follow only if there is room, else Guard Ship); Horizon
    likes Scout, Gold likes Trade (+ErrandLike). Recall early = nothing brought.
    Owner question 4 (how big; may Scout chart "???") was not answered: these are the defaults (modest, a side
    source; Scout charts names). Tune `R.Errands` / `R.ErrandTimes` when the owner answers.
  - UI (kept small: the UI lane merges Sailors + Crew + Party into one Crew window): each Sailors card got a POST
    button (picker window "CrewPick" with the 9 posts) and an ERRAND button (kind, then 15 / 30 / 60 min with the
    expected loot in the tooltip; RECALL while out), card height 226 -> 268; a SHIP ORDERS bar above the list
    (Helmsman + order + Lookout name; HOLD COURSE / SAIL TO... / CIRCLE FOE / HEAVE TO; BOARD! / RECALL). The
    Sailors wheel got BOARD! (Recall while across) and STEER THERE (circle the pointed target, else sail to the
    pointed spot).
  - To check in Studio (S2 QA): posts on a Sloop / Galleon (each spot, lookout up the mast, nothing in the water),
    Helmsman modes (island arrival, circling an NPC pirate, rocks / islands avoided, taking the wheel back), Lookout
    calls + markers, a boarding fight to the white flag (and being beaten back), errand return after the time
    (also across a rejoin), Scout charting an island name on the maps.
  * 0.1.308-remake GUI v2 phase B, the HUD (owner, 10 Dec: plan in docs/Plan-UI-v2.md; owner in chat: "no Menu /
    Backpack / Party / Quests bottom-left, M opens them, take the window hotkeys out" + a pixel-art orb reference;
    checked offline only: harness PC + phone, renders docs/screenshots/ui-v2/B-*.jpg, test.luau, selene):
  - Controllers/Hotkeys: window actions removed (Inventory I, Skills K, Quests [, Pets N, PearlShop H, Stats Y,
    Guild ], Party P, BossBoard B, Settings O, Talents T). Kept: MenuHub M, Backpack ` (hotbar), Sailors ; (crew
    orders wheel), every combat key. Saved overrides for removed actions are dropped by decode. Quest hints in
    Config/Quests now say "Press M, open ...".
  - New `UI/Orbs.lua`: `Orbs.Liquid(parent, size, top, bottom, props)` = a PIXEL-ART liquid orb built from Frames:
    an N x N grid (23 for the 92 px Level orb, 13 for the 42 px ones), each row painted as runs of one color (pooled
    Frames, ~80 per big orb), repainted only when the liquid moves a whole pixel / flashes / changes color. Dark
    outline, liquid shaded light -> deep + a darker lower-right crescent, a darker wavy surface line (dip in the
    middle), gloss arc top-left, "+" sparkle lower-left, dark tinted glass above the liquid. :Set(ratio) (spring),
    :Colors, :Dim, :Pop (white flash + scale pop + refill), :Tip (EXP orbs fly to the surface).
    `Orbs.BuildMastery(parent, cells, size)` = ARM / OBS / CONQ (TokiLv_ / TokiExp_, Config/Toki Mastery.Gauge
    colors) + MAS (Fruit / FruitMastery / FruitExp, the fruit's colors); not owned = grey + "-".
    UI/FruitGauge.lua and UI/TokiGauge.lua (the tubes) are deleted; test.luau checks UI/Orbs instead.
  - HUD buildVitals: bottom-left = "LV n" + Level orb ("26K/45K" inside, "XP" tag; HUD tiny()) + the 2x2 Mastery
    orbs; the red unspent-points badge sits on the Level orb (vitals.tabBadges.MenuHub). The tab row is gone.
    vitals.exp keeps fill / label and adds :Show(ratio) (updateRing) + .Tip() (ringTip). HP / SP = two gbars in a
    CanvasGroup "VitalBars" (GroupTransparency 0.18) bottom centre above the hotbar; HP stays red (no green/gold).
  - UI/TokiBars: round icons (UICorner with PxKeep) + a ring of 24 pixel segments = the bar (Observation dodges,
    Armament seconds) or the Evasive cooldown filling back; key under the circle. B.Place(pos, scale, anchor):
    PC = centred above HP / SP (HUD.vitalsTop), touch = right-aligned above the attack button as before.
  - Skill list (rule 9): on PC (HUD.bottomCard) HUD.SetSkillList(true) moves the E R V Z X C slot holders from the
    row above the hotbar into "SkillList" (left, above the orb cluster; slot at ~0.7 scale + the name on a CubeFrame
    plate, dimmed on cooldown) and hides the hotbar's second row; phones / small windows keep the row. The loot
    feed moved above the list.
  - tools/ui_harness hud_toki step also sets Fruit = Blaze (the MAS orb).
  - To check in Studio (combined S2 run): Level orb liquid + EXP orbs flying in + level-up flash; HP bar moves when
    hit; G / J / Ctrl rings drain / refill; left skill list clicks cast; I / K / P etc. do nothing, M opens the
    menu wheel; unspent-points badge on the Level orb; phone layout (orbs top-left at 0.75, Haki above attack).
  * 0.1.309-remake GUI v2 phase C, the Crew window (owner: "ทำเฟสCต่อเลย"; plan docs/Plan-UI-v2.md; checked offline
    only: harness PC + phone, renders docs/screenshots/ui-v2/C-*.jpg, test.luau, selene):
  - Panels.Crew(args) = ONE window "Crew" with a TabBar Sailors | Party | Crew (the player crew, Members / Flag inside).
    The page frame is rebuilt on each tab switch; every page cleans up on its own Destroying. Old ids redirect:
    Panels.Sailors / Party / Guild open it on their tab (Guild args go through as args.guild), windowIds map Sailors /
    Party / Guild -> "Crew" (Toggle closes it). MENU: Sailors + Party tiles removed, the "Guild" tile is "Crew";
    MenuWheel INNER uses "Crew".
  - UI/CrewPanel: CP.Open -> CP.Build(page) (no window of its own; the 1.5 s CrewStatus refresh ends with the page).
    Everything CR2 / CR3 added (POST / ERRAND row, ShipOrders bar, CrewPick pickers) is unchanged inside the tab.
  - Party tab (Panels partyPage): member cards (PartyColors dot, name, (you), Lv, HP / SP bars live every 0.5 s,
    distance in m or "far away"), KICK for the leader (new PartyService handler PartyKick: leader only, target in
    the same party, Party.Leave + a Toast to them), Leave Party, invite by name (first player whose Name /
    DisplayName starts with the text -> PartyInvite), Players Here with Invite / Duel.
  - New UI/PartyColors: 6-colour palette by the member's place in the pushed party list (same on every client),
    PC.Of / Members / Root / Vitals (SP / MaxSP attributes, Humanoid health).
  - HUD party list: vertical rows (dot, name, HP 6 px red, SP 3 px blue), 210 wide, height from fitParty (HUD.Layout
    no longer forces 36); below the ChapterCard too; no PARTY button outside a party.
  - World Map (Panels.FastTravel): YouPin / PartyPin frames in the PartyColors colour, moved every 0.5 s from the
    member's HumanoidRootPart via mapPos (no pin when the character is not loaded; Origin islands' x is squeezed
    on the chart, so pins there are approximate).
  - Owner mid-phase: the skill list moved to the RIGHT edge (bottom-right, AnchorPoint 1,1, mirrored: slot at the
    row's right end, name plate left of it, right-aligned); style meter goes up to y 0.3 while the list is shown;
    the loot feed is back over the orb cluster on the left.
  - tools/ui_harness: party of 3 with userIds (you lead), Players:GetPlayerByUserId returns you; Crew guild tab shot.
  - To check in Studio (2 players): invite by name, KICK, the same colour dot on the HUD list / Party tab / map,
    map pins moving, ; opens the Sailors tab, Sailors orders still work, right skill list clicks cast.
  * 0.1.310-remake GUI v2 phase D, tilted menus (owner: "ทำเฟสDต่อเลย"; plan docs/Plan-UI-v2.md sec 4a):
  - New UI/Tilt: on PC the main menu windows lean in 3D at one side of the screen. UI.Window builds the frame as
    before, then Tilt.Attach moves it into a SurfaceGui (FixedSize canvas = frame + 40 px margin, AlwaysOnTop,
    LightInfluence 0, Face Back) on an invisible local Part under the camera. RenderStepped re-places the part
    4 studs in front of the camera, sized from the live FOV (studs per px = 2 d tan(fov/2) / viewport Y) times the
    UI scale, turned 16 degrees on its NEAR edge (the screen-side edge stays full size 20 px from the side, the far
    edge recedes: a wide window never grows off the screen). ZOffset follows the window stack (UI restack).
  - Sides (Tilt.SIDE): right = Inventory, Stats, Skills, Talents, PearlShop, Settings, Refine; left = Quests, Crew,
    Pets, Index, Boss, Job. Everything else (World Map, Shipyard, confirm boxes, Card reveal, cutscenes) stays flat.
  - A ScreenGui always draws over SurfaceGuis, so while a tilted window is open the main gui (HUD) is disabled
    (UI.SetHudHidden). New overlay ScreenGui "GrandVoyageOverlay" (DisplayOrder 60, same UI scale): the tooltip
    lives there now, and a flat window opened while a tilted one is up is parented there.
  - No full-screen mode any more: the opts.fullscreen block in UI.Window is gone (no slim bar, no shrink button,
    WindowButtons holds the X only); every window opens framed at its UI.FitSize. UI.FullPref / win.resized stay
    for old callers (win.full is always nil now).
  - Bag (Panels.Inventory): the item grid takes the right 64 %; the detail card is now a POPUP ("ItemPopup", 30 %
    wide, over the grid's right edge, UI.Pop in) shown when an item is picked, with its own X (PopupClose) that
    clears the selection. Actions unchanged (Equip / Unequip / Use / Cards / Sell...). Open Stall sits bottom-right.
  - Settings -> Interface -> "Tilted Menus" (settings.tiltMenus, default on for PC, off and hidden on touch
    screens): applies to windows opened after the change.
  - Harness: no camera, so a tilted window opens flat at its side with a TiltLeft / TiltRight Folder;
    tools/ui_render.luau turns it into perspective(1600px) rotateY(+-16deg) with the origin on the near edge.
  - To check in Studio (PC): windows readable and clickable while tilted (buttons, scroll, grid cells, Loadout
    drag in Skills = UIDragDetector inside a SurfaceGui), HUD hidden while one is open and back after closing,
    tooltips over tilted windows, a confirm box (Sell) shows over the Bag, camera zoom / FOV kick does not move the
    window, Settings toggle off = flat centred windows. Phone: windows flat as before.
  * 0.1.311-remake GUI v2 phase D fixes from the S2 QA Studio run of 0.1.310 (mostly PASS; shots in
    side-session-notes phaseD-shots):
  - Screen-space hit tests were wrong in tilted windows (AbsolutePosition there is in SurfaceGui canvas px). New
    `Tilt.CanvasPoint(obj, screenPt)` (casts the GetMouseLocation point onto the window's part plane -> canvas px;
    the screen point itself for a flat object), `Tilt.PointIn(obj, pt)`, `Tilt.TopAt(pt)` (top tilted window frame
    under the point). Used by: the skill-tree click-drag pan (Panels, it only starts on the top window under the
    pointer: a click on another window no longer arms a pan), the veil's bring-to-front, and the tooltips.
  - Input goes to the NEAREST SurfaceGui part, not the highest ZOffset: each tilted window now sits 0.04 stud nearer
    per stack level (`dist = DIST - 0.04 * order`, the part size follows so the screen size is unchanged), so the
    window drawn on top also gets the clicks / MouseEnter. A click on a tilted window that is not the top one brings
    it to the front (UIKit InputBegan; the veil is in the main gui, which is off while a tilted window is open).
  - Phantom tooltips ("Open Stall" tip while hovering elsewhere): a tip from a SurfaceGui shows only if the pointer
    is over its owner on the top tilted window there, and hides as soon as it is not. Tooltips stay on screen (flip
    to the pointer's left near the right edge, clamped vertically).
  - Bag: the popup closes when a filter tab hides the picked item. Fixed a 0.1.310 slip: the picked cell's white
    brackets never showed (a loop variable renamed to `_` while still read as `uid`).
  - Not changed (pre-existing, owner to decide): ItemPopup Sell sells at once with no confirm box (same as the old
    Bag); Esc in Studio opens the Roblox menu. The Store details pane keeps the last product after a tab switch.
  - To check in Studio: drag-pan the skill tree inside the tilted Skills window, clicks on overlapping tilted
    windows go to the one on top, click a back window = it comes to the front, no phantom tips, tips near the right
    edge stay on screen, Bag tab switch closes the popup, the picked cell shows its brackets.
  * 0.1.312-remake (owner: "Add a confirm"): Bag ItemPopup Sell asks first (UI.Confirm "Sell [n x] <name> for <coins>
    Doubloons? This cannot be undone." Sell / Cancel; the price is the server's rule: floor(min(price * 0.5, sellCap))
    x count). It sold at once before (old Bag too); S2 QA sold a test axe that way. The Confirm window is flat (goes
    to the overlay gui over a tilted Bag). To check in Studio: Sell -> box shows over the Bag, Cancel keeps the item,
    Sell sells it and the coins match.
  * 0.1.313-remake (S2 QA Studio pass on 0.1.311-0.1.312): `ShipService.IsAboard(player, ship)` now measures the
    player against THAT ship (flat distance <= ship.radius + 4, Y -12..80) instead of `shipUnder(player) == ship`.
    shipUnder returns the first ship in `ships` whose circle holds you, so right alongside a bigger NPC hull (16 studs,
    boarding range) the enemy's circle covered your deck: BOARD! said "Be aboard your ship to order a boarding" and
    every IsAboard caller (captainAboard morale, crew guard, coast batteries, Legends) thought you had left. 36 studs
    off it worked. S2 results the same pass (Studio, owner save, solo):
    PASS Castaway Ch2 choice buttons (3 endings; "own course" = title + Ch3 opens + map item), Trials board
    (open / pass 1/6 / reset + step:T05), Marine cuffs solo (cuffme: walk 7, Break Cuffs prompt, 20 s -> jail cell,
    free), phase D fix: skill tree drag-pan, Crew Orders: POST picker (9 posts), Helmsman bar (Holding course /
    Hove to), SAIL TO list (7 known islands; sails ~20 studs/s, stops off the island), Lookout toasts ("Sail ho!
    Night Cat Dinghy dead ahead, 472 studs", "Storm brewing! Whirlpool on the starboard beam") + edge markers,
    BOARD! + RECALL, a 1-sailor party knocked out (beaten back), Errand SCOUT 15 min (picker 6 kinds x 15/30/60,
    "back in 15 min", RECALL button, survives Stop/Play, comes back to Follow), Bag Sell confirm (Cancel keeps the
    item, Sell pays the quoted 15,000).
    NOT CHECKED: white flag after a won boarding (1 sailor only), Sloop/Galleon post figures (Dinghy only), CIRCLE FOE,
    `;` hold Steer There, PvP / bounty hunt / cuff rescue by another player (needs 2 real accounts), Scout's
    "charted <island>" line (toast gone before read; no error in the log), mobile (after GUI v2).
    Notes: Legends HUD tracker showed Ch1b "The Wreck on the Rocks" while the Legends tab said Ch3 was active
    (Castaway, after `chapter 2:4`); Bag offers Sell + confirm on an EQUIPPED item (server keeps it: Remove never
    takes equipped items); HP/SP bars overlap the ship gun panel at sea.

* 0.1.314-remake (S3 lane; offline only, NOT run in Studio): Origin chapter tracker picks the newest open chapter.
  - S2 QA (0.1.313): after Dev `chapter 2:4` on the Castaway track the HUD chapter card showed Ch1b "The Wreck on the
    Rocks" while the Legends tab led with chapter 3. Cause: OriginChapterService.View listed open chapters in book order
    (Ch1b, Ch2, Ch3) and the HUD card (UI/Quest.lua) + its tooltip show `active[1]`.
  - Fix: View inserts open chapters newest first (`table.insert(v.active, 1, ...)`), so the HUD card, its tooltip and the
    first card of the Legends tab "Your Origin" section all show the latest chapter; an unfinished 1b sits below.
    Finished chapters stay in book order. tools/test.luau checks the order with Ch1b + Ch3 open.
  - To check in Studio: Castaway with Ch1b and Ch3 both open -> HUD card reads CH 3, tooltip too.
  * 0.1.315-remake GUI v2 fixes from S2 QA's 0.1.313 run:
  - Bag ItemPopup: worn gear (def.slot + equippedUid) shows Sell as a grey secondary button that only toasts "Unequip
    it first to sell it" (no confirm box any more; the server refused it silently before: ShopSell's RemoveUid fails on
    equipped items).
  - At sea: HP / SP sat on the ship's HELM bar (Sailing "ShipHelm", bottom centre on PC, where the hotbar hides at
    the helm). HUD's helm watcher (the hotbar fade RenderStepped) re-runs HUD.Layout when the helm bar appears, goes
    or changes height (HUD.helmKey / HUD.atHelm); Layout then puts HP / SP 12 px above the helm bar (barsUp = 14 +
    helm height + 12) and the Haki icons follow via HUD.vitalsTop. Phones / small windows put the helm bar at the
    top, so nothing moves there. Not in the harness (no helm seat): check in Studio, sit at the helm of a ship with
    guns: HP / SP + Haki above the HELM bar, back above the hotbar after leaving the wheel.
  * 0.1.316-remake (S2 QA phone check, CRITICAL): on touch screens nothing opened the menu wheel since phase B (the
    bottom-left tab row was removed, the wheel only had key M, the HUD menu tiles are hidden while the v2 vitals
    exist), so Bag / Skills / Stats / Talents / Shop / Settings / Pets / Index / Boss / Ship were unreachable on phones.
    Now tapping / clicking the Level orb opens the wheel (`Panels.Toggle("MenuHub")`; HUD "MenuTap" TextButton over
    the orb, the tooltip moved onto it and says "Click: menu (M)"). Touch screens: the tap area reaches 16 px past the
    orb on every side and a small "MENU" tag (CubeFrame) sits on the orb's bottom edge. The points badge was already
    on the orb. To check (Device Simulator, phone): tap the orb -> wheel opens, every window reachable from it.
  * S2 QA phone check (no code change; Studio Device Simulator iPhone 17 Pro landscape on 0.1.313 + `ui_harness phone`
    on 0.1.315: 72 snapshots, no runtime errors). Touch works: title PLAY, QuestTracker tap -> Quests, window X, tabs,
    SAILORS -> Crew, hotbar slot tap, attack button, BLOCK hold / release, Bag item -> ItemPopup, wheel hex taps, skill
    tree finger pan. Windows open flat and fit the phone. BLOCKER (sent to the UI lane): no touch way to open the menu
    wheel since GUI v2 phase B (bottom-left tab row removed, M only; HUD hides the menu column when vitals exist), so
    Bag / Skills / Stats / Talents / Shop / Settings / Pets / Index / Boss / Ship cannot be opened on a phone. Smaller:
    window tops + X and the Skills/Stats/Talents tab strip sit inside the top-bar inset next to Roblox's chat button;
    skill-tree upgrade nodes ~20 px and the finger pan runs ~2-3x the finger; Blacksmith side tabs stick out of the
    window; ItemPopup X ~14 px, slots 34 px; Settings > Hotkeys shown on phones. Studio MCP note: in the simulator a
    click lands at touch position = click - (62, 20) (Studio viewport offset), in the AbsolutePosition space of
    GrandVoyageUI; clicks at the very top edge arrive as Keyboard input, so the top MENU button could not be tapped.
  * 0.1.317-remake phone fixes from the S2 QA phone check (Device Simulator iPhone landscape + phone harness):
  - Windows stay below Roblox's top bar: `UI.RestPos(frame)` centres a window in the space under
    GuiService.TopbarInset when its top (incl. the 20 px title plaque / page tabs and the X) would reach into it;
    UI.FitSize keeps 32 px above + below (maxH = (viewport - inset) / scale - 64, was - 40). PC windows that fit keep
    their usual 0.53 centre. The headless harness cannot show this (no layout sizes).
  - Skill tree: phones start at zoom 1.35 (PC 0.8) and may zoom to 2.2 (PC 1.4) so the CD / PWR / MOD nodes are
    tappable; the - / + buttons are a vertical column in a 60 px strip right of the ScrollingFrame (they no longer
    cover nodes, PC too); the custom click-drag pan is off on touch screens (the ScrollingFrame's touch scroll pans;
    both together moved the tree 2-3x the finger).
  - Bag ItemPopup X: 64 px on touch screens (36 drew ~14 px). Settings: no Hotkeys tab on touch screens.
  - Not changed: Blacksmith side tabs (inside the window in the phone harness; "Insert Card" text is clipped),
    hotbar / skill slots 34 px (a bigger phone hotbar = its own layout pass), the menu wheel's bottom hexes over
    the skill row (cosmetic). Client log "The Parent property of Wedge_Step is locked" is not from the UI.
  - To check (Device Simulator phone): Bag / Skills / Settings tops + X below the top bar and tappable, skill tree
    nodes tappable and a finger drag pans 1:1, popup X easy to hit, no Hotkeys tab.
  * 0.1.318-remake (S2 QA phone check of 0.1.317: PASS for windows below the top bar, no Hotkeys tab, bigger popup
    X, zoom column, 1:1 touch pan; BUG: the skill tree's first view was the empty bottom-right corner): the tree's
    centring mixed units. CanvasPosition is in the same scaled pixels as AbsoluteCanvasSize / AbsoluteWindowSize;
    fit(true) used the unscaled TREE_SIZE * zoom and overshot by the screen UIScale (phone 0.7: 506,534 instead of
    ~315,333). Now (AbsoluteCanvasSize - AbsoluteWindowSize) / 2. The mouse drag-pan uses the same space (pointer
    delta 1:1, max = AbsoluteCanvasSize - AbsoluteWindowSize; it divided by the screen scale before, a bit fast on
    small PC windows). To check: open Skills on a phone and on PC: the core sits in the middle of the view.
    S2 also saw Win_Pets open behind Skills once after orb + Skills hex taps (no repro).
  * S2 QA (no code change): phone re-check of 0.1.315-0.1.317 + Studio test of U2 adaptive AI (0.1.86).
    Phone (Device Simulator iPhone 17 Pro landscape): Level orb tap opens the wheel; Bag / Skills / Shop / Settings
    open from it; worn-gear Sell toasts "Unequip it first to sell it"; windows sit below the top bar; no Hotkeys tab
    on touch; ItemPopup X bigger; skill-tree zoom column + one-finger pan work. The 0.1.317 skill tree opened on the
    empty bottom-right (CanvasPosition 506,534 for nodes at 82..808): fixed by the UI lane in 0.1.318, not re-checked.
    Not checked: HP / SP + Haki above the ShipHelm bar (0.1.315).
    U2 (RoninDuelist Lv18, NightCatPirate Lv31, HypnoThug Lv34, Studio, PC): Guard Break PASS (guard held > 2 s ->
    MobTell break + "GUARD BREAK!" + swing with delay 0.7 -> Guard "break"); a parry pressed ~0.6 s after the tell
    beats it (Guard "parry" + DAZED). Feint PASS (2 parries -> the next swing has delay 0.5 and the re-press timed for
    a normal swing only blocks). Gap closer PASS (30 studs away: Telegraph line 0.35 s + "!" then MobRoll, 30 -> ~10
    studs; with shots the mob leaps every ~3-6 s). Never into water: no water near the test islands, checked in code
    only (Leap needs non-Water ground under the landing spot). Deflect PASS (shots from ~24 studs at a facing
    HypnoThug: "DEFLECT!" + mob Guard block FX, 0 damage, next hit 1.8 s later landed). Attack tokens PASS (5 Ronins:
    one flanker stays behind at dot -1.0 / 6 studs and swings freely, the rest circle at 10-13 studs, at most 2 others
    swing at once, turns rotate ~3 s). Tally: shooting drove Leap + Deflect, parries drove Feint. Note: a slingshot
    in the remake fires Musket Balls (Ammo_Musket); hold it with Hold key "w:<uid>". No script errors in the log.
  * 0.1.319-remake (S2 QA on 0.1.318: the tree now shows its core but still sits 62,66 px (phone) / 47,42 px (PC,
    tilted) right-down of the view centre): the centring ran while the scroll window was still changing size (open
    tween / FitSize: back-solved 385x357 -> final 257x222 on the phone). The first open now centres again on every
    AbsoluteWindowSize / AbsoluteCanvasSize change during the first 1.5 s and at 0.5 s / 1 s, until the player
    presses, touches or wheels the tree (`skillsView.touched`). Re-renders after a click still keep the view.
    To check: open Skills on phone + PC: the core is in the middle of the view.
  * S2 QA (10 Dec, Studio, 0.1.319): skill tree first view centred on the phone sim (zoom 1.35, CanvasPosition =
    (AbsoluteCanvasSize - AbsoluteWindowSize)/2 exactly, ring 2-3 px off) and on PC tilted (zoom 0.8, 3-4 px off).
    Helm 0.1.315: VitalBars y414-429 and Haki rings y357-410 sit above ShipHelm y438-518 (Little Dinghy). Combat
    backlog PASS on a RoninDuelist: 0.1.94 yellow TellGlow on 8/8 MobAttack swings; 0.1.96 Admin hitbox draws parts;
    0.1.87 dash on the swing = "DODGE", Guard tap = "WHIFF", timed parry = Riposte push + DAZED, the riposte hit
    "RIPOSTE!" 246 (plain hits ~100) + STAGGERED; 0.1.37/0.1.44 a mob chased a player on a 12-stud pillar with
    Nav path -> climb and reached the top (d 3) several times. Not checked: 0.1.91 boss move sets (none of
    AxeCaptain / SilentClaw / ArmadaAdmiral / SawtoothOverlord / MistCommodore was spawned), 0.1.87 Posture bar.
    Found for the UI lane: Esc from MCP arrives processed=true so UI.CloseTop never ran (tilted Skills stayed open,
    HUD hidden; X works); a second empty "GVTilt_Skills" SurfaceGui stays in PlayerGui after reopening; at the
    helm the right SHIP panel (Dock / Stations / Lamps / Round Shot) covers the top skill row of the skill list.
  * 0.1.320-remake (S2 QA after the 0.1.319 PASS, 3 UI finds):
  - Esc closes the top window again: the HUD handler skipped processed input and Esc arrives processed (Roblox's
    own menu takes it), so tilted windows stayed open with the HUD hidden. Now only a focused TextBox blocks it.
  - Tilt leak: a reopen / re-render while the old window frame still existed took over `active[id]` and left the old
    Part + an empty "GVTilt_<id>" SurfaceGui behind. Tilt.Attach drops the old pair first.
  - At the helm the skill list hides (like the hotbar; skills do not fire from the helm): the SHIP panel
    (ShipActions, right edge) covered its top rows on PC.
  - To check: Esc closes tilted + flat windows one at a time (not while typing in a TextBox); close + reopen Skills
    leaves one GVTilt_Skills; at the helm no skill list, back when you leave the wheel.
  * 0.1.321-remake (S2 QA on 0.1.320: Esc close, tilt leak and helm skill list PASS; FAIL: Esc while typing still
    closed the window): Esc releases the TextBox first (TextBoxFocusReleased fires before InputBegan in the same
    frame, GetFocusedTextBox() is already nil), so HUD notes the time typing stopped and an Esc within 0.1 s of it
    closes nothing (pcall around the connect: the headless harness has no such event). Known, CoreGui: each Esc also
    opens Roblox's own menu (cannot be blocked from a game). To check: Esc in a focused TextBox keeps the window open.
  * 0.1.322-remake (owner: "do the 3 remaining phone items, and make the UI straight again: tilted is hard to read"):
  - Tilted windows are OFF by default: Tilt starts disabled and Settings uses a new key `tiltMenus3d` (default false)
    so old saves with `tiltMenus = true` do not bring the tilt back; Settings -> Tilted Menus still turns it on (PC).
  - Phone hotbar: a "TouchScale" UIScale 1.3 on the hotbar CanvasGroup on touch screens (slots ~44 px instead of
    ~34 at UI scale 0.55); HUD.Layout's barsUp fallback multiplies by it (the measured AbsoluteContentSize already
    includes it).
  - Blacksmith tab "Insert Card" -> "Cards" (did not fit the 154 px tab in the pixel font).
  - Menu wheel on phones hides the HUD while open (`UI.SetHudHidden(on, why)` now keeps reasons: "tilt" / "wheel"),
    so its bottom hexes no longer sit over the skill row.
  - To check (Device Simulator phone): hotbar slots big and tappable, nothing overlapping the attack button or the
    thumbstick side; Blacksmith tabs readable; menu wheel over a clean screen, HUD back after closing or picking.
    PC: windows open flat in the middle; Settings -> Tilted Menus still tilts when switched on.
  * 0.1.323-remake (S2 QA: every 0.1.322 check PASS on phone sim + PC; small notes): the touch attack button moves up
    (bottom offset -130 -> -180 units) so it clears Roblox's JumpButton (it overlapped by 18 px on a 381 px tall
    phone); the Level orb has no tooltip on touch screens (it stayed up beside the wheel and said "Click" / "(M)").
    Not changed: the hotbar's first slot touches the thumbstick ring by ~2 px (tap still works); ConchBay's Blacksmith
    prompt is Enabled = false (tap-to-talk); Tilted Menus ON did not stick across a new Studio Play (Studio profile
    save not confirmed; the key is saved by SaveClientSettings like the other settings).
  * 0.1.324-remake (S2 QA on 0.1.323: attack button clears Jump by 9 px, but now LOCK covered its top-left 60x23 px):
    the touch LOCK (Controllers/ShiftLock "ShiftLockButton") and BLOCK (Controllers/Guard "GuardButton") ScreenGuis
    keep fixed pixel offsets, the attack button scales with the UI. HUD now stacks them above the attack button from
    its live AbsolutePosition / AbsoluteSize (8 px gaps, right edges lined up): BLOCK -> LOCK -> attack -> Jump, on
    every attack-button move / resize and once both guis exist. To check (phone sim): no overlap in that column.
  * 0.1.325-remake (S2 QA on 0.1.324: BLOCK / LOCK / attack / Jump clear, orb tooltip gone on touch, Tilted Menus
    setting does persist (an earlier Play loaded before the save landed); left: the Haki row overlapped the attack
    button's top-left by ~22x9 px): the touch Haki row (UI/TokiBars) and the rocket button still used the attack
    button's old -130 foot; both follow -180 now (Haki row 12 above the attack button, rocket level with its foot), and
    the LOCK / BLOCK stack starts above the Haki row when it is visible (re-stacked on its Visible / move / resize).
    Right column on a phone, top to bottom: BLOCK, LOCK, Haki row, attack, Jump.
  * 0.1.326-remake (S2 QA on 0.1.325: Haki row clear of the attack button, but the LOCK / BLOCK stack went 65 px too
    high and BLOCK sat 7 px over the CurrencyRow): the stack read the TokiBars frame top, which is ~60 px above its
    rings (bottom-aligned list in a taller frame). It now uses the top of the visible ring frames inside TokiBars and
    re-stacks when a ring shows / hides / moves. Expected (iPhone 17 Pro landscape): LOCK ~y66-102, BLOCK ~y22-58.
  * 0.1.327-remake (monster AI lane; owner: "when a monster backs off let it step back; now it turns its back,
    walks off and comes back, like walking in circles"): `MobBrain` face lock = `B.FaceLock(mob, part, now, hold)`
    (Humanoid.AutoRotate off + an AlignOrientation "FaceLock" on the root, OneAttachment, Responsiveness
    MobAI.BackStep.Turn, aimed at the part every AI step by `B.FaceStep`, called at the top of MonsterService.step;
    ends by itself at faceUntil, on a Busy state (flee / surrender / leave) or the low-HP "retreat", and in `sleep`
    via `B.FaceFree`, which gives AutoRotate and the walk speed back). Users: (1) `B.AfterSwing` back-off now waits
    for the swing's strike, then backpedals BackOffDist at BackStep.Speed x moveSpeed for BackStep.Time facing the
    player, then holds BackStep.Hold before it re-engages (mob.backUntil / backHoldAt / backSlow); (2)
    `MobTactics.Pack` ring circlers (waiting for a turn) face the player while they circle / back out to the ring.
    Not changed (owner's spec): the low-HP run to an ally and a broken monster's flight still turn and run; the
    flanker runs to the player's back. Animation: new clip `Mon_StepBack` (AnimClips, Mon rig, loop 0.5 s, Movement:
    body leans back, head on the foe, arms / wings up, reversed short strides), built to
    assets/anims/Mon_StepBack.rbxm. MonsterService loads it as mob.backTrack next to Mon_Walk (R15 mobs: the player
    clip Loco_Back) and the walk-cycle block gives the weight to backTrack instead of walkTrack while the face lock
    holds and the root moves backward (velocity . LookVector < -0.5 x speed). NOT uploaded: Studio MCP refused the
    upload (this worktree's assets/anims is not an approved upload folder), so it plays from the runtime
    KeyframeSequenceProvider build in Studio only; `Anim.Playable(name)` (uploaded id or Studio) keeps a live server
    from playing it (the mob then backpedals with the normal walk loop). To ship: upload Mon_StepBack (owner Animation
    asset) and put the id in Config/Animations + uploaded.json. test.luau "back-off facing the player". Offline only
    (selene + test.luau); Studio check queued with S2 QA.
  * 0.1.328-remake (S2 QA on 0.1.326: no change, BLOCK still 7 px over the CurrencyRow; the TokiBars frame and its
    rings share the same top, so 0.1.326's "taller frame" reading was wrong): the real cause was the space mix-up in
    HUD stackSide: AbsolutePosition is in GUI space (top-bar inset excluded, even inside an IgnoreGuiInset gui; the
    CurrencyRow reads y -51), but the bottom offset used the full ViewportSize. The distance to the screen bottom is
    now (viewport - GuiService:GetGuiInset().Y) - top + 8: the stack drops by the inset (58 px on the phone sim).
    Expected (iPhone 17 Pro landscape, GUI y): LOCK ~66-102, BLOCK ~22-58.
  * 0.1.329-remake (sound lane; owner: "a sound system, never invent SoundIds, 0 + search keywords so I can fill
    them from the Creator Store"): `Controllers/Audio` is the SoundManager (no parallel module): `Audio.Play2D`,
    `Audio.Play3D(key, at)` (at = Vector3, or a BasePart / Attachment / Model the Sound rides on, nothing if it is
    gone), `Audio.PlayVaried(key, range)`, `Audio.Has` / `Audio.Pick(new, old)`; `Audio.Play` takes `opts.at` and a
    `vary` pitch range (Config/Sounds field or opts; default +-3% as before; PunchHit / PunchHeavy / SliceHit / Slash /
    Whoosh / SliceCut 0.07-0.08). `rbxassetid://0` (and "") count as no id: `source()` falls through to alias /
    fallback, Play returns nil, no warn. New placeholder keys (Config/Sounds bottom block, `local TODO`, each with a
    `-- search: "..."` comment and `use = "2D" | "3D"`): ParryClash, FruitCharge, FireRelease, IceRelease,
    LightningRelease, LightRelease, GroundSlam, Dash, SkyStep, FruitEat. Callers keep the old sound until the id is
    pasted (Audio.Pick): parry (VFX Guard) ShieldBlock, Dash FX Whoosh, fruit-eat bite PunchHit (pitch 1.9), Skill FX:
    ThunderCall / Lightning -> LightningRelease else ThunderCrack; fruit skills by `d.skill` (lazy map from
    Config/Fruits.List: Blaze -> FireRelease, F_PrismLance -> LightRelease) else MagicCast; GroundAoE fruit skills add
    GroundSlam only once it has an id. Combat hold-charge of a fruit skill plays FruitCharge on the hand (destroyed in
    stopAim). IceRelease (no ice fruit) and SkyStep (no air-step move) are registered only. Everything that already
    had an id (punch, slash, TokiArmament, TokiObservation, Evasive, ChargeUp, UI click / open / close, LevelUp) is
    unchanged. Owner list (Thai, keywords, key, 2D/3D): docs/Sound-Keywords.md. Kept `Sound` instead of the new
    AudioPlayer / AudioEmitter API (get_best_practices): the Settings sliders, the underwater EQ and the `warm` EQ all
    ride on SoundGroups / SoundEffects, and Sound is not deprecated. test.luau: every Sounds id is "" / rbxassetid://N,
    placeholders carry `use`, the 10 keys exist. selene + test.luau + ui_harness clean.
  * 0.1.330-remake (monster AI lane, upload): Mon_StepBack (0.1.327) uploaded as an owner Animation asset
    (106480527966070, Approved) through Studio MCP open_cloud_invoke after the owner approved this worktree's
    assets/anims folder; id in Config/Animations + assets/anims/uploaded.json, so live servers play the backpedal
    too (Anim.Playable is true everywhere now).
  * 0.1.331-remake (water lane; owner: "a wave wake behind rowed / sailed boats, a splash when anything goes in, kick
    then glide in a rhythm, the body points where it swims, bubble trails at every kick, leap out of the water with a
    camera punch, fruit users lose strength, sink slowly, the breath bar drops in gulps, THEN the HP"):
    `Controllers/Wake` adds kind "wave" (raised CREST-coloured slabs that swell then flatten): divergent crests from
    both stern quarters every CREST_SPACING studs travelled (swept ~55 deg off the track, rolling outward) + transverse
    crests across the track; height / length / life scale with speed (k). Pool 320 -> 520. `Wake.Ripple(pos, radius,
    height)` = expanding ring of crests, `Wake.Froth(pos, n, spread)`. `Controllers/Rowing`: every catch (blade dips
    in) rings a ripple + froth (within 260 studs). New `Controllers/WaterFX` (client, cosmetic, no network): every
    0.06 s GetPartBoundsInBox in a slab around SeaLevel near the camera (Exclude World / Ships / FX folders), any
    unanchored assembly falling faster than 15 studs/s over open water (raycast Include World / Handmade: Ocean or
    nothing = water) splashes once per 1.2 s: VFX.Splash + Wake.Ripple (+ a 2nd ring when big) + froth + bubbles +
    Splash / WaterPlunge sound; power from fall speed x mass^0.35. `WaterFX.Splash(pos, power)`,
    `WaterFX.Bubbles(pos, n, spread)` (one pooled ParticleEmitter, Tex.bubble). Swim no longer plays Splash itself.
    `Controllers/Swim`: GameConfig.Swim.Stroke {Period 0.95, Peak 1.8, Glide 0.62, Decay 3.6}: a kick every Period
    while moving / diving / rising, WalkSpeed and dive / rise speed x strokeK (ramp to Peak in 0.08 s, exp decay to
    Glide, mean ~0.95). New clip `SwimStroke` (AnimClips, length = Period, kick at t 0.1, restarted at each kick via
    track.TimePosition); NOT uploaded: Swim.StrokeClip() = SwimStroke when Animations has its id or in Studio, else the
    old Swim crawl. Tilt: AlignOrientation `SwimTilt` (MaxTorque 1e7, Resp 14) + Humanoid.AutoRotate false while
    swimming; pitch = atan2(horizontal, vertical intent), capped 78 deg at the surface, 150 deg diving, 0.1 rad when
    treading; Shift Lock faces the camera. Root float target lerps SurfaceOffset -> ProneOffset 0.45 by sin(pitch).
    Kick = 3 bubble puffs from the feet (root-space down) over 0.2 s, + froth + small ripple at the surface. Leap: a
    rise that started >= LeapMinDepth 5 deep reaching depth 0.6 -> setSwimming(false), leapGuard 0.35 s, velocity
    up min(34 + depth x 0.9, 62) + 16 ahead, AlignOrientation `LeapTilt` head-up then rolled head-first (destroyed at
    1.1 s or when swimming restarts), WaterFX.Splash + CharAnim.Shake(0.55) (new export `CharAnim.Shake`). Space at
    the surface still jumps out (now with a ripple). Fruit users: `Fruits.Drown` {Chunks 5, ChunkEvery 1.6,
    RefillPerSecond 0.35, SinkSpeed 3.2, Strength 0.25}. Client: setSinking = LinearVelocity `SeaSink` (Line -3.2,
    force 1.6 g) + WalkSpeed x 0.25, Swimming state, SwimIdle at 0.5 speed (CharAnim), Sprint blocked
    (Swim.IsSinking). Server (PlayerService overboard loop): while drowning, SeaBreath (player attribute 0..1) drops
    1/Chunks every ChunkEvery s; DrownPerSecond HP only at 0; out of the sea it refills (full after a respawn) and
    the attribute clears at 1. The bar shows SeaBreath with chunk dividers; each drop = the lost piece falls off,
    shake + flash + bounce, bubbles from the mouth, WaterSurface pitch 1.45, small shake; at 0 "DROWNING!" blinks.
    Checks: selene (no new warnings), test.luau, ui_harness clean. NOT seen in Studio yet (lock held by S2 QA):
    first thing to look at is whether the Humanoid in Swimming state fights SwimTilt (jitter / stays upright).
  * 0.1.332-remake (owner: "the skull / quest scroll / island icons that pop up to make you turn that way are not
    needed, the compass has them"): `Controllers/Readability` updateNav no longer draws the screen-edge arrows
    (round tiles clamped to a box inside the screen, l/r 230, top 330, bottom vp.Y - 150 in UI scale, with a
    little pointer) for the quest target, next island / Backflow Peak, live bosses and ships within 700 studs.
    Flag `GameConfig.EdgeArrows` (false; true brings them back). The compass strip keeps every target. The bottom
    clamp line sat on the TokiBars tiles, so skulls covered the Observation / Armament rings above the HP bar; the
    "CTL" ring is TokiBars Evasive (kept). Kept on purpose: QuestPath pin over the objective when it is on screen
    + the path arrow, BountyHunt WANTED tag, LegendCompass dial. Checks: selene 0 errors, test.luau, ui_harness clean.
  * S2 QA (10 Dec, Studio, 0.1.327-0.1.332): 0.1.327 PASS: a 10 Hz server sampler on 6 R15 ClownGrunts recorded
    325 samples of backing away with FaceLock on and facing the player vs 23 back-turned (0.1.326 baseline: 51 vs 10),
    203 face-locked circling samples, Loco_Back weight > 0.3 in 204; a CircusLion at 24% HP retreats with the lock off
    (turns and runs); Mon_StepBack plays on the voxel lions, no "[Anim] could not build". ClownGrunt packs surrender
    instead of retreating (allies within 10 studs, so the run-to-ally path never starts). 0.1.328 PASS (phone: BLOCK
    y23-59, LOCK 67-103, Haki 110-151, attack 158-224, Jump 233-303, CurrencyRow -51..-28). 0.1.329 PASS (no Audio /
    VFX / Combat / FruitEat errors, id-0 keys silent). 0.1.332 PASS (no edge arrows, compass keeps scroll / skulls /
    island, pin + QuestPath.QuestArrow present). 0.1.331 partial: fruit-user sinking, 5-chunk breath, DROWNING!, HP
    drain only at 0 and refill after respawn PASS; swim strokes / SwimTilt / leap / splash / wake NOT checked (the
    owner's character has a fruit). The breath bar covers the G / J / CTL labels under the Haki tiles. Pitfall: a Play
    started right after git pull can run the previous build (Rojo not synced yet): check the Edit GameConfig Version first.
  * 0.1.333-remake (water lane, S2 QA on 0.1.331): fruit-user sinking PASS in Studio (SeaSink ~3.3 studs/s, SeaBreath
    chunks to 0, only then HP, reset after respawn). The breath bar (bottom centre, y -128) covered the G / J / Ctrl key
    labels under the Haki tiles: Swim.placeBar puts it 8 px above the TokiBars frame (PC only, when that frame is in
    the lower 60% of the screen), every frame the bar shows; the gulp shake rides on the moved spot. Strokes / tilt /
    leap / splash / wake still unchecked (the owner's save has a fruit).
  * 0.1.334-remake (water lane, upload): SwimStroke (0.1.331) uploaded as an owner Animation asset (139416861138299,
    Approved) through Studio MCP open_cloud_invoke; id in Config/Animations + assets/anims/uploaded.json, so
    Swim.StrokeClip() picks SwimStroke on live servers too (no more fallback to the Swim crawl outside Studio).
  * 0.1.335-remake (water lane, S2 QA on 0.1.331 / 0.1.333, slot 3 no fruit): SwimTilt itself PASS (flat, no jitter,
    upright when idle), but the tilted Humanoid sat in GettingUp (111) / Freefall (91) / Swimming (7) samples, stopped
    driving MoveDirection (speed flat at 12.9 while WalkSpeed pulsed 25.8 / 9.7) and jumped under water (vy 57.7).
    Fix: Swim.lockStates switches GettingUp / FallingDown / Ragdoll / Jumping / Freefall / Running / Landed / Climbing
    off while swimming (old flags restored on exit, reset on CharacterAdded), and SwimFloat is now a Vector
    LinearVelocity (ForceLimitMode PerAxis, sideways m x Swim.StrokeAccel 90, up m x 4 g): horizontal = move dir x
    Speed x strokeK (no input: the glide bleeds out at exp(-2.5 t)), vertical = the old float term. Breath bar:
    placeBar divided the screen-px gap by nothing; GrandVoyageUI has a UIScale (~0.69) so offsets are now gap / scale.
  * 0.1.336-remake (owner: "make a sand slope under each island so people in the water can climb out, and when a
    ship comes in to dock the sand scrapes it to a stop so it does not run up onto the island"). Map v71.
    Sand ramps: `Shared/Modules/VoxelTerrain` opt `ramp = { floorY, beach, extra }` (World/VoxelBase.Ramp: floorY =
    GameConfig.Swim.SeaFloorY / WorldScale + LIFT = the -44 sea floor, beach RAMP_BEACH 3 steps, extra RAMP_EXTRA 80
    raw studs; `GameConfig.SandRamps = false` turns it off). After the columns: R = max over land columns (H >= 0,
    not river) of min(beach, H) - distance (max-plus chamfer, 4-neighbours 1, diagonals 1.5, two raster passes), and
    every sea column (H < 0, not river / pad) becomes max(floor(R), rampFloorQ) and is marked RAMP: one slope that
    climbs one step (2 studs) per column (6 studs) from the sea floor to the coast, and up to 3 steps (+3.25 studs)
    of sand beach in front of cliffs. Two 4-neighbours never differ by more than one step, so the auto step-up walks
    it (sinking fruit users too). RAMP columns are always Sand, one shade under the sea (longer merged blocks), carry
    no props; VoxelIsland draws them down to the floor (rampFloorQ instead of deepQ), CastShadow / CanTouch off
    under the sea. The column grid grows by `extra` (a multiple of CELL: x0 moves by whole columns, the sim grid and
    the prop grid keep `half`, so every island's land is unchanged). VoxelBase warns "[VoxelBase] <id>: the sand
    ramp is cut by the grid edge" (ConchBay at 64; 80 is clean) and drops layout plants (EnvProp models, not rocks)
    that now stand on a ramp column under the sea (2 bushes flickered against the water). Parts 163k -> ~196k
    (ramps ~+33k, all near the islands). Dock tips now sit over 13-37 studs of water, every LaunchCf is still deep;
    only dock piles stand in the new sand (diag: no hull / building buried).
    Ships: `ShipService` shoalProbe (every Ship.Shallow.Every 0.1 s): keelOff = root.Y - bottom of the model box
    (once), rays from SeaLevel + 6 down 70 studs with an Include filter on World.<Island>.Terrain.Ground (refreshed
    when World changes / every 20 s): clearance under the keel at bow / mid / stern (0.85 x half length). k = 1 -
    (clearance - Stop) / (Start - Stop) (Start 9, Stop 1.2). In stepShip (after the hazard rocks, NPC ships too):
    top speed x (1 - 0.9 k), speed bleeds off at Decel 30 x WorldScale x (0.4 + k) /s; an end at Stop is aground:
    speed toward it = 0 and block() removes any push that way (currents, storm, sling); backing off and turning still
    work (both ends aground: the deeper one may move, the stern when level). FX `ShipScrape` { pos, k, speed, dir,
    width } every FxEvery 0.3 s while k > 0.15 and moving > FxMinSpeed 3 x WorldScale, + toast "Sand under the keel"
    / "Aground on the sand!" (4 s dedupe). Client VFX.handlers.ShipScrape: foam splash + sand blocks off both sides,
    murky sand smoke under the water, spray pixels; one `ShipScrape` sound per ship kept alive (moved along, volume
    by k) = ProSoundEffects "Wood Scrape Gritty Sliding On Ground Dirt 2" rbxassetid://9120958412 (pitch 0.75).
    Helmsman SAIL TO stops at radius + 150, past the ramp (ends ~126 studs out), so it never scrapes.
    Checks: selene 0 errors, test.luau, zfight audit FLICKER 8 = baseline (same groups), UNDER 0, SLIVER +7, dock/launch depth diag. NOT seen in Studio yet.
  * 0.1.337-remake (water lane, S2 QA on 0.1.335: states 114/114 Swimming, strokes 22-25 -> ~9.8 every 0.95 s, tilt
    -78 no jitter, dive, breath bar 6 px above TokiBars, splash + WaterPlunge: PASS). Conflict: a flyer (Cinderwing /
    Blaze / Haze FruitSpace) holding Space to rise or through a leap hit Flight's TAKEOFF_HOLD under water (PlatformStand
    blips while rising, a leap turned into flight). Flight now refuses takeoff while Swim.IsSwimming / IsSinking or
    Swim.LeapHeld() (set by the leap, cleared once Jump is released after the 0.35 s leap guard).
  * 0.1.338-remake (S2 QA on 0.1.336: A = 4-stud sand-to-grass step behind the Daybreak east beach, B = a pit at the
    Daybreak cliff foot ~x-266 z-272, C = a full-speed Dinghy went 32 -> 0 in 0.5 s). Map v72.
    VoxelTerrain ramp pass first runs a coastal land fill: L = max-plus chamfer of min(ramp.land (6), H) over land
    columns (H >= 0, not river); a land column with 0 <= H < 6, not river, not PAD, COAST < 0.7 is raised to floor(L)
    (raised only), so low coastal ground climbs one step per column toward taller land. Pad blend columns may rise
    too (B was one: excluding them left the pit). Then the sea ramp as in 0.1.336. Probe: B now 1 -> 3 -> 7 -> 9
    (was 1 -> -1 -> 5); A's Ground already climbs -1 1 3 5 7 in 2-stud steps (QA's 4-stud reading was not a
    Terrain.Ground part). Remaining 2-3 step edges near the sea are the sand beach (max +3 steps) in front of cliffs:
    out of the water, the cliff is a wall (as designed). Offline check of VT.Generate alone: the only 2-step edges at
    H 0..2 are river banks. Ship.Shallow.Start 9 -> 22: the drag starts ~60 studs out on the ramp (C).
    Checks: selene 0 errors, test.luau (build), zfight FLICKER 8 = same groups as 0.1.336, UNDER 0, SLIVER 4510;
    no "ramp is cut" warning; ground rose under 184 non-prop parts, all island-level voxel wedge steps / shore
    blocks (lower 2 studs covered) + BastionRock HarborWorks piles under water; no building / NPC buried.
    Dock LaunchCf offsets (99 / 116 studs from the markers, QA question) are identical in v70: not from the ramp.
    NOT seen in Studio yet.
  * 0.1.339-remake (water lane, owner): (1) breath and swim time come back gradually: GameConfig.Swim.Recover
    { BreathSurface 2.5, BreathLand 4, SeaLand 7 } per second; Swim.lua no longer zeroes seaTime on leaving the water,
    the bar stays up on land as "CATCHING BREATH" (min of breath and swim) until full; PlayerService swimTime /
    underTime drain at the same rates. (2) Q while swimming: Combat.Dash hands it to Swim.DiveDash (Swim.DiveDash
    config: Depth 8 at Speed 24, burst up to 1.9x for 0.55 s, Cooldown 1): near the surface a duck dive (pitch 140,
    SwimDive clip 122252221818217, Action2, small splash), under water just the burst kick. (3) Interact turns
    ProximityPromptService.Enabled off while Humanoid.SeatPart is set (oar bench, helm, any Seat). (4) ShipService: a
    player ship with RowHelm (captain rows from the oar bench) and an empty HelmSeat coasts to 0 at ROW_COAST 2.5
    studs/s^2 x SCALE; throttle is kept so sitting back down rows on. Sailing ships unchanged (0.1.47).
  * 0.1.340-remake (lag lane, owner: "lag often while sailing and while playing"): read-only profile of the owner's
    0.1.337 Play found server 36 Hz / physics 18 ms, MicroProfiler "Apply Joint Transforms" ~31 ms of worker time:
    the 0.1.113 dormant monsters still had ~520 animation tracks playing on ~2,200 joints, and every NPC ship (7, 7k
    parts, 1.8-4.4 km away) stayed unanchored and simulated. (1) MonsterService: the deferred loop start moved into
    `MS.StartLoops(mob)`; `sleep()` frees the face lock and stops every playing track (walkTrack/backTrack nil),
    `wake()` restarts the loops. (2) ShipService `npcDormancy()` (0.2 s AI loop, NPC ships only): no player character
    within MobAI.Dormant.ShipSleep 1600 and no boarders / target = velocities zeroed + root anchored, skipped by
    stepShip and npcThink; back under ShipWake 1300 = unanchored + server-owned again. Player ships never sleep
    (a rowed boat drifting empty still coasts to 0, 0.1.339). (3) Wake: pool parts keep Size 1 and are sized by a
    BlockMesh.Scale, Transparency only written when it moves > 0.02 (Ripple / Froth unchanged). (4) WaterFX rebuilds
    its OverlapParams filter every 2 s, not every scan. Studio solo, rowing the Dinghy, before (0.1.339) -> after:
    server 22.5 -> 58-59 Hz, Heartbeat median 42 -> 16 ms, p95 53 -> 27-30 ms, physics 12.7 -> 2.6-2.9 ms, mob tracks
    playing 514 -> 3; island fight (39 awake mobs, 6 in melee) 60 Hz, physics 3.2 ms. Client: a same-Play A/B on
    0.1.339 showed the wake blocks cost ~8 ms a frame (27 -> 36 Hz with GVWake removed); the after A/B could not show
    it because Studio throttled the unfocused window to ~15 Hz in every case. If the owner still feels sailing lag
    on the client, next step = fewer wake blocks (POOL 520, crest rate) with the water lane.
  * 0.1.341-remake (owner, after S2 QA showed finding A = a stream bank at the Daybreak east beach, (300,150) is a
    RiverWater column: "make the stream banks 2-stud steps too ... sloping down"). Map v73. VoxelTerrain, inside the
    ramp block after the 0.1.338 land fill (opt `ramp.banks = false` turns it off): (1) banks: V = max-plus chamfer of
    -(surface - 1) from every WATER column (rivers and lakes), U = -V; a dry, non-PAD column with H >= 0 above floor(U)
    is lowered to it, so the column next to the water sits at the water surface and the ground climbs one step per
    column away from it (lowered only). (2) beds: B = max-plus chamfer of dry non-PAD heights; a WATER column is raised
    to min(floor(B), surface - 1), so the first water column is one step deep and the bed slopes down to the old depth.
    map.riverStats = { lowered, beds, maxCut }. Offline (Lune bake, 11 islands): bank steps >= 2 next to water 22-125
    per island -> 0; columns lowered 110-885 per island, cuts mostly 1-2 steps but up to 19 where a river runs in a
    mountain gorge (now a V valley); dry 2-step edges fell on every island (Daybreak 1973 -> 1789, ConchBay 3169 ->
    2812). Layout props/rocks already follow the ground both ways (VoxelBase lift); pads are never lowered.
    Checks: selene 0 errors (6 old multiple_statements warnings in the 0.1.336 chamfer), test.luau (build), zfight
    FLICKER 7 (was 8; all Ground Top | RiverWater / known groups, ShackleReef gone, one at Mikan), UNDER 0.
    Note: the Studio place keeps World v61, so Play rebuilds at runtime and its map differs from the Lune bake at
    the same spots (Daybreak east: bake 5 -> 7, runtime 5 -> 9; likely the bake's Random shim): judge in Studio Play.
  * 0.1.342-remake (owner, PC: "move IN COMBAT up, it covers the Toki bar; the PVP ON tag is covered by the boss
    HP, move it up a bit"): the "IN COMBAT" tag (HUD combatTag) was fixed at 80 % height, on the Haki rings; HUD.Layout
    now places it above them on PC (vitalsTop + 6 + ring row 78 x scale + 6) and above HP / SP on touch screens
    (`HUD.combatTagY`). The PvP pill moved from y 78 to y 56: under the compass ornament (ends at 54), clear of the
    BossIntro name (starts ~87 at its 0.55 scale) and of the target / boss bar (88). To check (PC): IN COMBAT above
    the Haki rings while fighting; PVP ON and a boss bar both readable in a boss fight.
  * 0.1.343-remake (coordinator task: the owner's place held a baked World v61, so every Play destroyed it and rebuilt
    the current World at runtime: "world built in 40.82s" / "44.14s" on two Plays of 0.1.340; and the Lune bake
    build/GrandVoyage.rbxl did not match the map the server builds). Causes found by comparing a runtime build with the
    bake per island (tools/world_fingerprint.luau: per World child, part count + an order-free hash of class, name,
    position, size, material at whole studs; the same FP block runs in Studio):
    1. bake.luau's Random shim was a Lehmer generator, not Roblox's. Roblox Random = PCG32 (the same as Luau
       math.random): tools/RobloxRandom.luau is an exact pure-Luau copy (seeding, NextNumber() = 64-bit fraction,
       NextNumber(a, b) = a * (1 - r) + b * r, NextInteger), checked against Studio numbers for 7 seeds + a 3000-value
       mixed hash (tools/test_random.luau). bake.luau, test.luau, vterrain_bake.luau and export_char.luau use it.
    2. Lune names Instance.new("WedgePart") "WedgePart"; Roblox names it "Wedge" (also CornerWedge, Truss, Union):
       bake.luau's Instance.new sets the Roblox default name.
    3. Lune's GetDescendants is breadth-first, Roblox's is depth-first preorder; code that walks GetDescendants and
       keeps the first of a tie got another winner. bake.luau rewrites x:GetDescendants() into a DFS walk.
    4. Lune 0.8.9 stores Vector3 / CFrame property values a few millionths off (Part.Position 6.4 reads back
       6.399994, Size 0.8 -> 0.800003; a raw CFrame keeps the exact float). The Inkwell jetty plank (bottom exactly
       GROUND - 1.5 = 6.0) then counted as a low quay in the bake and as ground in game, so the pad field and the sand
       ramps south of Inkwell differed (+41 parts). VoxelBase.Finish now rounds part coordinates to 1/1000 stud
       (q()) before they choose pad cells, the "under the sea" test and low-quay levels (structures + NPC discs).
       This changes the runtime map a little (Bastion Rock +3 parts, Daybreak +2, Marmalade pads): WORLD_VERSION 74.
    Result (whole-stud fingerprint, runtime vs bake, before the river change of 0.1.341 so both at the same code):
    Ocean, SeaFloor, Islets, Forts identical; part counts equal on every island except Daybreak, Epilogue and
    Marmalade (bake +1 each); before the fixes the counts were off on 5 islands (Inkwell +41). The hashes of the
    big islands still differ: Lune's few-millionths storage moves values across .5 rounding edges and still flips
    a few borderline choices (DeFlicker lifts, voxel ramps). Exact parity would need a Lune without that storage
    loss (not tried: 0.8.9 is pinned in rokit.toml). So the bake is close but not the runtime map.
    The owner's place gets its World from a Studio build instead: tools/studio_bake_world.luau (Edit mode, clones the
    World code folder because Edit caches required modules, runs WorldBuilder.Build, then save / publish). A Play
    then keeps the World (Build only rebuilds when WorldVersion differs) and skips the ~40 s rebuild.
    Pitfalls: in Studio, require() of a cloned ModuleScript needs the clone parented (script.Parent); execute_luau
    on the Server is unreachable while the server is inside the 40 s build.
  * 0.1.344-remake (lag lane, owner: "Captain Confetti's body is gone"; boss panel and HP fine, only the body missing,
    Clown adds visible): NOT from 0.1.340 dormancy. Studio repro: on the server the boss stood on the big-top floor
    (y 12, nothing overlapping, 54 of 76 parts visible); on the client all 46 VoxelBody blocks had
    LocalTransparencyModifier 1, while the R15 limbs and accessories were untouched. That is exactly the set FruitFX
    `limbPieces` hides for the Split moves (Scatter Storm = F_SplitFestival, Rocket Forearm = F_SplitCannon,
    MonsterService confettiSpecial). Cause: `hiddenUntil` was weak-keyed by Instance. A part's Lua wrapper can be
    garbage-collected while the part still exists, so an entry could vanish mid-hide, and the delayed restore found
    `t = nil` and never showed the block. It is random (depends on GC), and a Split-fruit player could lose their own
    limbs the same way. Fix: strong `hiddenUntil` + `hiddenDecals`, one `showBlock` used by hideArm / limbPieces /
    the delayed restores, and the FruitFX.Start RenderStepped loop drops destroyed blocks and shows any block 0.25 s
    past its time (safety net). A normal Scatter Storm hid 46 blocks and showed them again 2.6 s later. The live
    check: S2 QA PASS (2 Scatter Storms: 46 blocks hidden, all back in ~2.7 s; 2 Rocket Forearms: 4 blocks, back in
    < 1 s; 0 hidden 3 s after the last move). The hung Play start was cleared by F5 in the Studio window.
  * 0.1.345-remake (owner via S2 QA, phone: the boss HP bar covered the quest tracker's 2nd row during a boss
    fight): on touch screens Controllers/BossIntro centres its root (name + HP bar) in the free strip between the
    QuestTracker's right edge (+8) and the right-hand button column (screen width - 120); the shift in screen px is
    `UI.BossShift`, and HUD.updateBossPanel moves the DAMAGE PROGRESS panel under it by the same amount. PC unchanged.
    To check (phone sim, boss fight): tracker rows readable, boss name / HP bar / damage panel clear of the tracker
    and of BLOCK / LOCK.
  * 0.1.346-remake (follow-up to 0.1.341, map v75). Studio check of World v74 at Daybreak east (Play, server Ground +
    RiverWater grid x264..324 z120..180): the stream banks step 2 studs (z150: 9 7 5~ 3~ 1~ -1~), but where the stream
    runs out onto the beach its bed sat 4 studs above the dry column beside it (x300 7~ -> x306 3 at z144): the
    0.1.341 bank pass only capped dry ground ABOVE the water. VoxelTerrain bank block now also raises dry non-PAD
    ground (H >= 0) to floor(max-plus chamfer of the WATER bed heights) = bed - 1 step per column (raised only; it
    stays under the 0.1.341 bank cap), and the sea ramp's R sources include river beds (H >= 0), so the ramp climbs to
    a river mouth. Offline (Lune bake, |bed - dry| >= 2 next to water, ramp columns included): ConchBay 28 -> 15,
    ShackleReef 19 -> 7, Mikan 15 -> 10, Daybreak 0; every one left is a PAD column (quay / plaza next to a river),
    which keeps its layout height. Checks: selene 0 errors, test.luau (build), zfight FLICKER 6 = the v74 baseline
    groups exactly (Marmalade Part | Ground and Daybreak Palm groups come from v74, not this change). Screenshots: the
    menu camera overrides a camera set from execute_luau, so the check is the height grid.
  * 0.1.347-remake (owner: "measure from the text width"): the phone boss-bar shift (`UI.BossShift`, 0.1.345) is
    measured from the right end of the widest visible text line in the QuestTracker (TextBounds, by TextXAlignment;
    hidden rows skipped), not the frame edge (the text overflowed it: frame 270, text 287), + 12 px gap. BossIntro
    re-measures every 0.2 s while its bar stays up (`placeShift`), so a new or longer quest title moves the boss name /
    HP bar / damage panel along. PC unchanged. To check (phone sim, boss fight, long quest title): no overlap.
  * 0.1.348-remake (water lane, owner 11 Dec: "coast within 3 s", "no splash when the boat sets out", wake + 121 deg
    duck dive OK): ShipService ROW_COAST is now a time (2.5 s): when the RowHelm seat empties, ship.coastRate =
    max(|speed|, 2 x SCALE) / ROW_COAST is fixed once and the boat slows linearly to 0 (cleared when someone sits).
    WaterFX.openWater casts from SEA+12 down 14 against World / Handmade / VoxelTerrainTest / Ships and treats a
    ship hit as "not water": a character or crew placed on a deck at launch no longer fires a splash.
  * 0.1.349-remake (owner 11 Dec: "boss face after death + Respawn In + press Respawn boss"): BossService puts a
    RESPAWN BOARD at every island boss spawn spot while that boss is down (also at server start, before the first
    spawn): Model `BossRespawn_<islandId>` in workspace.BossRespawnBoards, tagged "BossRespawnBoard", attrs Island /
    BossName / Level / NextSpawn (os.time, updated by setNext, also by RespawnAllNow). Inside: "Ghost" = ModelFactory
    .Monster(def) stripped (no Humanoid/scripts/FX), anchored, no collide/query, transparency 0.55+, tinted pale blue,
    ScaleTo max 9 studs on the ground; invisible "Base" part (attr GhostHeight) with ProximityPrompt "Respawn Boss"
    (E, hold 0, range 16, attr BossRespawn = island id; styled by Interact like every prompt, tap works on phones).
    spawnBoss destroys the board. Client `Controllers/BossBoards`: BillboardGui over the ghost (name, "Respawns in:",
    mm:ss from NextSpawn vs workspace:GetServerTimeNow(), 0.2 s tick; "any moment..." at 0) and on PromptTriggered
    UI.Choose: Gems (400) / R$ (only if productId ~= 0) / Cancel -> StoreBuyGems / StoreBuyRobux { id = "BossRespawn",
    boss = islandId }. StoreService: bossOf validates data.boss (string, a known boss island, only for BossRespawn;
    forces recipient = buyer), uselessNow refuses when THAT boss is up, Gems ledger reason store:BossRespawn:<island>;
    Robux keeps pendingBoss[buyer] (cleared on cancel / leave / any non-board Robux buy, 600 s max), Receipt passes it
    to grant (receipts stay idempotent via p.receipts). grant -> BossService.RespawnNow(island) = spawn right now +
    announce "<player> called <boss> back!"; if it came back meanwhile the purchase becomes a storeTokens.BossRespawn
    (usable from the Store = all-boss respawn). The Store tile itself still respawns every down boss.
    Bay Serpent (boss.sea, no arena; buoys + sign were removed v0.25.113) gets NO board. Armada Admiral (atSea deck)
    gets one on its deck (ground raycast).
  * 0.1.350-remake (owner 11 Dec: "ทำ Combat NPC ให้เหมือนผู้เล่น: M1 animation, block ให้เห็น, ต่อสู้ + สกิลลื่นไหลเหมือนผู้เล่น"):
    `Services/MobFighter` (plain module, MonsterService + BossMoves require it). Humanoid voxel monsters (R15Mob) that
    fight in melee (attackRange <= 15) get mob.fighter from their MonsterLooks `attack` clip (or a new optional
    `weapon` field): Brawler_Hook -> Knuckles, Sword_Slash -> Sword, Hammer_Smash -> Hammer, Cook_FrontKick -> Shoes.
    MS.Swing plays that weapon's PLAYER combo (AnimClips.Weapons combo) hit by hit (Fighter.Pick: string resets after
    Reset x attackSpeed / new target / after the finisher; break + feint swings = the finisher), crossfaded like
    CharAnim (fade 0.1/speed), speed fitted to the next gap, hitstop 0.06 s on the strike frame; damage still lands
    on that clip's strike (strike/speed + delay). Rhythm (GameConfig.MobAI.Fighter): Quick 0.75 x attackSpeed between
    hits, Rest 1.75 after the finisher (same average rate). Brain.AfterSwing (back-step / guard) only after a
    finisher (Fighter.StringDone) and uses mob.swingStrike. Stance: Fighter.Step from MS step = weapon stance loop
    while it has a target (weight 0.45 moving), stanceLegs when standing still. Guard: MobBrain reactGuard (Block.React
    0.35) = a plain front blow on a free fighter (not mid-swing / knocked / staggered / open, cooldown) raises
    Guard_Block at once; that blow lands, the rest of the string is BLOCKED (Guard FX block = sparks + ShieldBlock,
    same as players); heavy / finisher blows still break it. Skills: Fighter.Windup(mob, clip, t) = wind-up to
    Hold x strike, creeping hold, Release 1.3x into the strike exactly t s later + hitstop; used by bossSlam (AoE clip),
    bossCharge (Dash clip), BossMoves windupClip (front/line = Melee, spin/leap = AoE, dashes = Dash, each dash its own
    wind-up), Tac break / feint swings. Fighter.Skill plants the feet (knockUntil) for the wind-up. MobAttack FX now
    carries clip / speed / combo / fin: client VFX times the impact + tell glow on that clip's strike, finisher = hand
    charge (VFX.Charge). Bosses still never guard (MobBrain uses() excludes them). Non-humanoid monsters unchanged.
  * 0.1.351-remake (owner 11 Dec: "Gems = Robux price", old items stay on sale): Config/Store `gems` = `robux` for all
    15 Benefits + Boosts (Fruit Remover 300->99, Reset Stats 200->79, Talent Reset 300->99, Legend Rewind 250->79, Boss Respawn 400->149, Conqueror Toki Color 320->129, Armament Toki Color 200->79, Observation Toki Color 200->79, Fruit Notifier 1h 250->99, 2x EXP 15 min 80->29, 2x EXP 30 min 150->49, 2x EXP 1 hour 280->89, 2x Drop 30 min 150->49, 2x Drop 1 hour 280->89, 2x Drop 2 hours 500->149).
    Gem packs stay Robux-only. Every Gem charge of these items reads it.gems (StoreService StoreBuyGems; UI: Store
    panel, Toki color panel, boss respawn board), so nothing else changed; the Stats window Reset Stats button is the
    Robux prompt only. Gem-shop items in Config/Pearls (Gems only, no Robux) are not part of this.
  * 0.1.352-remake (owner 11 Dec: "scars as a picture on the face, not voxel plates"; "female chest like a water
    balloon, finer voxels, not long stacked slabs"): scars = full-face images `scar2..scar15` (tools/gen_scars.py, light
    texture with dark rim, (R) = mirrored (L); ids in Config/FaceImages) on a VoxelChar faceLayer at z 0 (behind eyes /
    mouth), Decal Color3 = skin:Lerp(214,116,120, .55). FV.SCARS + the scar line/stitch/mirror code are gone (stubble
    keeps its plates). Faces.lua only scans eye*/mouth* keys, so scar layers are never swapped by expressions.
    Female bust: the 6 SLABS became one teardrop per side (VoxelChar `BUST` table: cell 0.045 studs, cx/rx .215 W,
    centre tc .38, up .21 / down .15 Hh, depth .3, slope 1.55, narrow .2, round .42), filled per column on a fine grid,
    merged with FV.Mesh, emitted through `fineBlock` (emit fine=true: skips Coplanar), cleavage gap 0.012 each side of
    the middle, always torsoC. SLABS is now derived from the shape in BUST.bands (7) slices so bustAt / overBust /
    femFit still cut shirt pieces and push them out over the curve. ~+60 parts per female character.
    Preview: `lune run tools/export_char.luau x.rbxlx out.json bust [close]` (every female body front + side + 12
    shirts; close = 2 bodies front / side / 3/4), render with render_parts.py.
  * 0.1.353-remake (coordinator review of 0.1.352: the bust front showed concentric rectangle rings + a centre box):
    the bust is a height field now. Each BUST.cell column gets its own depth in BUST.dz (0.02) steps, FV.Put at z 0
    with value k; FV.Mesh merges equal-k columns (its callback's 7th arg = value) into one box from the chest out to
    k * dz (no stacked layers). BUST.round .42 -> .6 = no flat plateau on top. ~+117 parts per female character vs
    0.1.352. Previews docs/screenshots/bust353_*.
  * 0.1.354-remake: boss respawn board checked in Studio (0.1.351 build): 6 boards at server start (Bay Serpent none),
    ghost 9 studs + "Mist Commodore / Respawns in: / 02:35" counting, E opens the choice (💎 149 / R$ 149 / Cancel),
    Gems buy -149 and the boss spawns at once, its board is removed, a natural spawn removes its board too; refusals
    checked over the remote (boss already up, unknown island, boss on another item, non-string: nothing spent). Fix:
    BossBoards toasts only refusals (success was shown twice: server Notify + client toast). Robux receipt path and
    the phone layout not run live (no real purchase dialog clicked).
  * 0.1.355-remake (Studio check of 0.1.350): RoninDuelist pack at Whetstone swung Sword_Slash / Backhand / Slash /
    Thrust strings with Sword_Stance + StanceLegs, raised Guard_Block after a finisher and as a reflex on a player hit
    (client got Guard "block" FX). Fixes: a clip's first play on a rig starts late while its asset loads, so
    Fighter.Windup now follows the track's real TimePosition every Heartbeat (run to Hold x strike, creep, release at
    the speed that reaches the strike frame on the deadline) instead of fixed timers, and Fighter.Setup preloads the
    fighter's combo / stance / skill / Guard_Block tracks (Anim.Track). Fighter.Hold 0.7 -> 0.5 (longer release).
  * 0.1.356-remake (Studio re-test of 0.1.355): combos still step 1 -> 2 -> 3 across the Whetstone Ronins, no
    console errors. Bug found: Sword_StanceLegs restarted every ~0.43 s on a mob being nudged (speed hovering at the
    single 1.5 threshold). MobFighter.Step now uses hysteresis (moving above 3 studs/s, still below 1, keep the
    previous state between) and changes the leg loop at most every 0.5 s (mob.legsAt).
  * 0.1.357-remake (owner feedback 11 Dec: scars too geometric + sliders per layer; bust as one form):
    Scars v2 (tools/gen_scars.py): 14 organic PNGs (bent tapered cuts, ragged edges, shadow / rim / core / highlight,
    irregular stitches, zigzag, burn blotches, scrape streaks), uploaded to FaceImages scar2..15. Looks: `look.scars` =
    up to `Looks.ScarLayers` (3) layers {t, x, y, r, w, l, o}; `Looks.ScarTypes[t]` = default {x, y, r, bw, bl},
    `Looks.ScarSliders` ranges (x/y -50..50, r 0..359, w/l 25..250 %, o 10..100 %), `Looks.ScarLayer(t)` defaults,
    Sanitize converts the old `look.scar` via `Looks.OldScars` (mirrored types); Limits.scar removed. VoxelChar draws
    each layer as its own decal plate on the head front, turned by CFrame.Angles(0, 0, r), clamped to the face, decal
    tint = skin lerp (198,132,124) 0.35, Transparency 1 - o/100, z just behind the eye layers (Faces.lua only touches
    eye* / mouth* plates). SurfaceGui + Rotation was not used: SurfaceGuis do not draw in ViewportFrame tiles.
    Creator: SCARS tab swaps the colour panel for the layer panel (SCAR 1-3 / + ADD, 6 drag sliders, RESET, REMOVE);
    a tile sets the selected layer's type (None removes it); `Menu.EditPick(key, n)` = tile pick for tests (harness
    snapshot menu_edit_scars). ModelFactory NPC scars = one default layer. Tools: export_char `scardemo` mode,
    decal alpha exported + multiplied in render_parts (transparent_max_bounces 32: stacked face layers went black).
    Bust (VoxelChar BUST): one height field across the chest, cell 0.07 / depth step 0.03 (was 0.045 / 0.02), valley
    at the sternum, teardrop side (flat at the collarbone, fullest at `peak`, rounds under, lower under each side).
    Single shirt colour, no band parts. The thin lines seen in 3x close-ups are the voxel depth steps; coarser grids
    (0.1-0.14) were tried and read blockier, so 0.07 stays. Shirt pieces still cut per bust row (femFit SLABS).
  * 0.1.358-remake (Studio check of 0.1.357, slot 3): SCARS tab tiles show their scar (ViewportFrames fill in after
    the models load; the harness PNG shows them black), + ADD -> second layer, ANGLE / WIDTH / POS Y / OPACITY drags
    move only their own value. Bug: the creator's big preview did not change with scars, Menu `lookKey` (the preview
    cache key) still listed the old `scar` field; it now adds every layer's t.x.y.r.w.l.o. In game a body-2 look with
    2 layers applied on the server (VoxelChar.Apply, not saved): one-form bust (75 Bust parts) + both scar decals,
    console clean (only the old rbxassetid://203785492 type warning).
  * 0.1.359-remake (owner, Cube World reference; picked SOFT over STRONG from a before / soft / strong sheet):
    - Glossy bars: `UI/BarGloss.lua` = `UI.Gloss(fill, { vertical, thin, noLine })`: white highlight band over the top
      half (UIGradient transparency), 1 px shine line, a deeper bottom (GlossShade UIGradient when the fill has none),
      dark bottom edge; `thin` (<= 6 px bars) = softer band, no line. `BarGloss.Style` = "soft" (owner's pick) |
      "strong" (near-white band, dark bottom 28 %, GlossDeep frame); harness env GV_GLOSS=soft|strong renders either.
      On: UI.Bar, HUD HP/SP, party HP/SP, BossIntro bar, ShipBars, Swim breath bar, style-meter liquid (vertical),
      mob overhead bars. The Level / Mastery pixel orbs already had their own glass, unchanged.
    - Mob overhead HP bar: square, 6 px (was a rounded 11 px pill), near-black outline + light inner rim, pale drain
      chunk, hit flash / shake / punch kept. Colour by disposition (owner's ref): blue = friendly (def.friendly, none
      yet), green = neutral (no def.aggro), red = hostile (def.aggro). MonsterService sets model attrs `Disposition`
      and `Angry` (has a target): a provoked neutral mob shows red until it calms down; CreatureAnim.paintBar.
      Per-player reputation hostility (MobBrain rep <= -1) only shows once the mob targets you.
    - No emoji over mobs: the WeakChip / ResistChip damage-type icon chips are gone; the skull after "Lv." for mobs
      9+ levels above you is now "!!" (Readability). The red "!" aggro mark + MobAlert stay.
    - Arts Lv orb (owner: "make Arts LV clear"): a purple 69 px liquid orb right of the XP orb (HUD buildVitals,
      `vitals.arts`): level number + "ARTS", liquid = JobExp / JobExpNext, Pop on level up, tooltip with exact EXP;
      ARTS EXP fly-in orbs land in it (ringTip "job"). VIT_W grew by 77 (Level orb + Arts orb + 2x2 Mastery); the old
      ring's purple Arts half was already hidden (GUI v2 phase B), nothing removed. Phone: the cluster is 58 px wider
      at 0.75, tracker / party list shift with vw, no overlap.
    - Harness: "bars" shot = UI.Bar gallery + three mock mob plates (blue / green / red) dressed by
      CreatureAnim.JuiceBar (exported for it).
  * 0.1.360-remake (owner on 0.1.359: "no green: red = monster / person HP, light blue = Crew bots; Arts Lv ring
    should change colour with the Art in use"):
    - Overhead bars: every MonsterService plate (monsters, NPC enemies, bosses) is red again; the Disposition / Angry
      attributes of 0.1.359 are removed (nothing else read them). Crew sailors (RecruitService "CrewHp", tag
      CrewFollower) are blue (64,150,240), square, 5 px (was green, red under 30 %); fill named "Fill",
      CreatureAnim.DressCrewBar adds the dark outline + thin gloss on the client. Players have no overhead HP bars
      (Titles nameplates are text only), so allies / party members show none.
    - Arts orb liquid = the Weapon Art in use: Classes[player "Class"] ringColor or color (the old ring's rule; Class
      follows the equipped weapon, PlayerService.FollowWeapon), live on "Class" change; a weapon switch that swaps
      the Arts level does not play the level-up pop. Text stays white with the dark outline on every colour.
    - Harness "bars" = boar + duelist (red) + crew sailor (blue); new "arts_colors" shot = the orb in all 9 tier-1 art
      colours.
  * 0.1.361-remake (owner: "make the white frame in Obs / Arm / Evasion a circle with the ring around it"; Twin Blades
    vs Swordsman orb colours too close):
    - TokiBars: round() set PxKeep AFTER parenting the UICorner, but PixelUI squares every UICorner synchronously on
      DescendantAdded, so the tile, its white inner line, the glow and the shade were 4 px rounded squares in game
      (the harness pixelizes later, so its renders showed circles). round() now sets PxKeep before parenting, and the
      two strokes (dark edge, white inner line) are PxKeep too (no mitred joins): concentric with the segment ring.
      Same trap anywhere else: set PxKeep before Parent.
    - Classes.DualBlade.ringColor = lime (175,225,60) for the Arts orb (class colour itself unchanged).
  * 0.1.362-remake (owner: split the other close Arts orb pairs; ringColor only, class colours untouched):
    TriBlade (Phantom Edge) ringColor ghost silver (190,200,225), was violet next to the Navigator; Sniper
    (Sharpshooter) ringColor emerald (40,190,110), was sky blue next to the Swordsman cyan. The 9 Arts colours now:
    red, blue, magenta, lime, violet, tan, emerald, cyan, silver.
  * 0.1.363-remake (owner: "no PERFECT / FLAWLESS when punching in rhythm, just take the text out first"): Combat.lua
    m1 rhythm no longer calls Combat.RhythmPop("PERFECT" / "FLAWLESS!"). Kept: WeaponInfo.Rhythm bonus (1.2 / 1.5),
    BlkTick sound, the gold/pink PerfectUntil hit flash (VFX), the LINK! pop, the server checks, PERFECT RELOAD! and
    the TimingBar hints.
  * 0.1.364-remake (owner 11 Dec: characters lean / tilt with the movement, normal run + Shift Lock strafe / backpedal,
    smoothed, never fighting the walk / run clips, never stuck or snapping back): new `Controllers/Lean`.
  - WHY the v0.13 / v0.14 joint poses never moved: R15 avatars here have Avatar Joint Upgrade joints (checked in Studio
    0.1.364: every R15 joint incl. Root is an AnimationConstraint, no Motor6D). v0.13 wrote Motor6D.C0 (none there /
    errors), v0.14 moved RigAttachments (Roblox best practice: never). Roblox way for both joint kinds: client
    RunService.PreSimulation (after the Animator wrote the pose) `joint.Transform = offset * joint.Transform`.
  - Lean: every player character on each client (own = Humanoid.MoveDirection x speed, others = root velocity; no
    network traffic), on the Root joint (HRP -> LowerTorso, found by what it links, Motor6D or AnimationConstraint).
    Move read in the body axes (root RightVector / LookVector dot move = the camera dot of the spec in Shift Lock).
    roll = toward a sideways move + into turns (yaw rate / TurnRate x speed x TurnShare), pitch = forward when moving
    forward, back when backpedalling; pivot at the feet (offset = C0^-1 * T(feet) R T(-feet) * C0) so feet stay put;
    exponential lerp (Smooth 8 / ReturnSmooth 6 per s). PreAnimation restores the un-leaned Transform if nothing
    rewrote it, so a joint no clip touches never accumulates. Upright (eases back): standing, Swimming / Seated /
    Physics / Ragdoll / FallingDown / GettingUp / Climbing / PlatformStanding / Dead state, Sit, PlatformStand,
    Downed, root not upright (swim / leap AlignOrientation, ship heel), local Swim / Parkour.Busy / Flight, farther
    than MaxDistance 250 from the camera, airborne x AirScale 0.5. No write at all once back to 0.
  - GameConfig.Lean { Enabled, MaxRoll 9, MaxPitch 6, MaxPitchBack 4, Smooth, ReturnSmooth, TurnRate 4, TurnShare 0.8,
    PivotFeet 1, AirScale 0.5, MaxDistance 250 }. Settings -> Movement -> "Body Lean" (client key leanBody, default
    true). While on, Locomotion drops its Loco_LeanL / LeanR / LeanF / LeanB clip weights (no double tilt); strafe /
    back steps and the sprint run clip stay. Lean.Get(char) = current roll, pitch in degrees.
  - Studio 0.1.364 (Client, user input): normal W then W+D: pitch -6.0 while running, roll +7 / -4 during the turns,
    0.0 / 0.0 within ~0.6 s of stopping. Shift Lock D: LowerTorso roll -8..-11.5 (lean + the StrafeR clip hips), A:
    +8..+11.8, S: pitch +4 (back), all back to 0.0. Q dash + jump: no errors. Not checked: other players (needs 2
    clients), swim / seat neutral, the Settings toggle in game.
  * 0.1.365-remake (owner 11 Dec: "the hitbox of attacks and skills is a dome"; owner spec pasted: frontal box M1,
    4 skill archetypes, Instant vs Hold skills, no yellow range lines except a Dev toggle). New `Config/Hitboxes` +
    `Modules/Hitbox` (pure maths, Lune-tested: separating-axis box vs the target's BODY bounding box from
    Model:GetBoundingBox + a serpent's BodyPts; GetPartBoundsInBox was NOT used because voxel monster bodies and avatar
    blocks are partly CanQuery = false, a model's own box never misses; boxes built with CFrame.fromMatrix, no lookAt).
  - Basic attacks (CombatService Attack + Swing): on the strike frame a box in front of the HumanoidRootPart, from where
    the server sees you then: Hitboxes.Weapon width x height x length per weapon (Fists 5x8x8, Knuckles 5.5x8x8.5, Shoes
    6.5x8x9, Sword 10x8x10.5, DualSword 9x8x10, TriSword 11x8x11, Hammer 11x9x10.5, StormBaton 8x8x10.5, MedKit 6x8x9),
    starts Back 1 stud behind the root, + Slack (1 wide, 1.5 long) for ping. Aimed target = full blow, others in the
    box CLEAVE share (v0.25.77 numbers kept), CleaveMax 4; aimed target out of the box on the strike frame = MISS.
    Facing = toward the target, else the client's dir if not behind the server-seen look (dot > -0.5). Swing (manual,
    nothing picked) now deals damage too: nearest in the box full, the rest CLEAVE. Shots / ammo / ship hulls keep the
    old single-target path. boxStrike(delay, attacker, dir, size, primary, mult, magic, opts, share, maxOthers, after).
  - Client manual targeting (Controllers/Combat manualTarget): the clicked monster if in reach, else only what is in the
    same weapon box toward the pointer (pointerDir), nearest first; PvP picks too. Nothing behind you.
  - Combat NPCs (MonsterService fight branch, mob.fighter): the strike lands if the player's body is in a frontal box from
    the mob root (Weapon[fighter.w] width + 1, length = its half-depth + attackRange + 3); others keep Reach.Gap.
  - Skill archetypes (Hitboxes.Archetype): Melee = MeleeBox (box range + 1.5 long, skill.width or 8 wide, each of
    hits on its strike frame, all in it full; Sky Hurl throws the first, Oni Slash extra), Ranged / Dash =
    LinearProjectile (pathTargets: a box swept along the flight, width = skill.width or line x 2 or 6, hits timed by
    along / range x travel; `fade` = last N studs no damage; firstHit or splash = burst on the first body met, a
    cylinder of splash; a locked target = homing shot as before, its splash a cylinder, its line a path box),
    AoE / GroundAoE = AoEZone (zoneTargets: upright cylinder radius x ZoneHeight 14 or skill.zoneHeight; AoE taken on
    the strike frame now), hold = Channeling. Barrier Wall release = a front box, Dome release = a cylinder.
    Skill ids unchanged. Blaze Fist (F_FireFist, the owner's example): range 55, width 9, fade 10 (client FruitFX fades
    the fist over that tail, no end burst when it faded).
  - Hold skills (skill.hold = { tick, sp, max, dmg, tap, fxEvery }, Hitboxes.HoldOf defaults 0.15 / 1 / 4 / - / 1.2 /
    0.45): Jab Rush { 0.15, 1 SP, 3 s, dmg 0.24 x mult 1.9 = 0.46 a tick } and Bounce Gatling { 0.15, 2 SP, 4 s, dmg 0.8
    x mult 0.5 = 0.4 a tick }, Gear 2 = pumped.hold tick 0.1. Through ChannelStart / ChannelEnd (Net.Handle, no new
    remotes): holdStart pays sp, loops boxStrike from the server-seen facing every tick, drains hold.sp, stops on
    ChannelEnd (key up / finger up), no SP, stun (Net.Push "Stun" now also sets player attr StunnedUntil = server
    time), death, cuffs, hold.max; cooldown (pumped x0.6) starts in endChannel, Push "HoldEnd" { skill, cd, ticks }.
    LINK applies to the whole hold. Char attr HoldSkill while on (the client follow loop reads it). CastSkill refuses
    hold skills. Client: hotkey down = ChannelStart(id, keyCode), up = ChannelEnd; tap / Auto Battle = hold.tap s;
    phone skill button = Combat.TouchHold (held until the finger lifts); manual mode turns you to the aim each frame.
    skillLevel(player, p, skill) now holds the class / fruit / Toki / signature / finisher / Mastery checks (shared).
  - BEFORE (owner asked how long the flurry lasted): Jab Rush = ONE hit (mult 1.9) on the 0.32 s strike of a 0.5 s clip
    (4 visible jabs in 0.05-0.2 s), cd 2.5 s; Bounce Gatling = 8 hits 0.07 s apart = 0.53 s (~15 hits/s), Gear 2 = 12
    hits 0.045 s apart = 0.54 s (~22/s), clip 0.78 s, cd 6 s. AFTER: as long as held, 6.7 ticks/s (Gear 2 10/s), max
    3 s / 4 s.
  - Yellow range lines (owner: not needed): the skill aim line + spot (Combat aimPart) are invisible and the hovered
    skill's yellow ring (Readability) is gone unless workspace attr HitboxDebug (Dev tab -> Hitboxes -> Show Hitboxes,
    Admin "hitbox on"). HitboxDebug.Box / Cylinder draw every real hit shape then (green = hit a body, red = empty).
  - Studio check (11 Dec, Lv70 Brawler + Bounce fruit, Forest Monkeys anchored around the player facing +X, Dev
    Hitboxes on): M1 Attack at the front monkey killed it AND the second one 9 studs ahead (cleave), the ones 6 studs
    behind / 9 to the side / back-left kept full HP over 3 swings. Bounce Gatling hold: front pair died in the first
    0.3 s, rear ones untouched; ChannelEnd at 1.15 s -> HoldSkill attr cleared + HoldEnd ticks 8 cd 6 at once; no
    release -> auto-stop at 4.04 s, 25 ticks. Console: no CombatService / Hitbox errors. Seen in the log only:
    MobNav "Attempt to shapecast with distance ~1900. The maximum distance is 1024" spam from Clown Grunts chasing a
    target that teleported 2000 studs away (test teleport; Nav.Go shortcut cast is not clamped, pre-existing).
    Shots: side-session-notes/0.1.365-after-m1-frontbox.jpg, 0.1.365-after-hold-gatling-box.jpg.
  * 0.1.366-remake (owner 11 Dec 2026, "Bounce fruit v2"): the rubber fruit remade on the player's REAL limbs.
  - Controllers/LimbRig (new, client, started by Controllers/BounceFX from init.client.lua): cosmetic shapes on any
    character on this client; the server never resizes the replicated character. Joints: offset multiplied onto
    joint.Transform in PreSimulation, restored in PreAnimation (the Lean method; R15 joints are AnimationConstraints).
    The hand rides out on the WRIST joint (translation along the forearm), the shoulder never moves. Visible body =
    VoxelBody blocks: a shaped part's blocks get a local Weld "GVLimbWeld" (C0 = their weld offset, WeldConstraint
    disabled on this client only); C0 + Size follow a 3x3 map (stretch along the limb from the elbow / knee, inflate,
    torso swell with a barrel "round" bulge) and go back to the saved offset / size (attr GVSize0) when no layer
    shapes the part. Layers: LR.Add(char, fn(t) -> pose | nil, maxSeconds); hard end time, Humanoid.Died -> LR.Clear.
    Pose = joints (pos / rot in the parent part's space), parts (map, pivot, spin, round), aims (turn a joint so an
    axis points at a world dir), tint (skin / cloth lerp toward a colour, GVColor0 saved + restored).
  - Config/Bounce (new): display names (Bounce Pistol / Gatling / Bazooka / Axe / Rifle; Gear form = "Gear 2: Pistol",
    short names because "Gear 2: Bounce Gatling" did not fit the HUD skill list), rig part / joint names, Stretch,
    Gear2 (Speed 0.4, Startup 0.7, Cooldown 0.7, pink tint, dash), Gear3 (15 s, torso scale, Giant numbers, limbs
    per move, giant clips). B.Gear3Inflated(player) = player attr Gear3Until (server time) > now.
  - Kit (Config/Fruits, Bounce skills in order): F_StretchPistol (Mastery 1), F_BounceGatling (10, hold), F_RecoilCannon
    = Bounce Bazooka (30; Gear 2: rush up to 20 studs at the enemy first), F_BounceAxe (35, NEW, replaces Balloon Body:
    long thin frontal box range 26 width 5), F_GearUp = Gear 2 (50) with forms Gear3 (75) / Gear4 / Gear5 (quest-locked),
    F_BounceRifle (75, NEW: range 48, pierce). Fruit key set E R V Z X C (first 6).
  - Saves: Fruits.Mastery.SaveVersion 4; FruitService.migrate -> bounceV2: keep.F_BalloonBody -> keep.F_BounceAxe,
    nodes.F_BalloonBody removed and its Fruit Points refunded (node M 2, others 1). Talents HardRubber now gives the
    Axe +6 studs. The Gear 3 passive = the old Balloon one (blunt blows + bullets bounce back): fruitBody checks
    HasBuff F_Gear3 or Gear3Inflated.
  - Server (CombatService): cdKey per form (Gear 3 keeps "F_GearUp:Gear3"; math.huge while inflated, its 60 s start
    when it deflates); Gear3Shape(player, skill) = giant overlay (width x2.2, range x1.2, dmg x1.9, knock x1.6,
    giant clip); Gear3Consume after the SP is paid (torso deflates, the limb takes the air); hold Gatling: a giant
    flurry waits Giant.Charge for its fists first. Gear 2: strikes / 0.7, cooldowns x0.7, WalkSpeed +40%, Dash x1.55.
  - Client (Controllers/BounceFX): Pistol (aim + stretch + faint wrist Trail; Gear 2 white Beam + pink wind + sonic
    rings), Gatling (both real arms in turn while HoldSkill, one impact per punch, Gear 2 light fists), Bazooka (pull
    back, double palm; Gear 2 rush afterimages), Axe (leg up into the sky, chop down, cracks along the line), Rifle
    (hand spins round the forearm, helix trails, drill rings, pierce burst), giant moves (limb inflates on Back
    easing, mouth + arm puffs, big wind trail, ring mesh rbxassetid://3270017, camera shake), Gear watcher (Gear 2
    pink tint + steam on torso / shoulders; Gear 3 balloon torso from Gear3Until), Gear2Dash (blocks fade to 0.8 then
    back to their OWN previous LocalTransparencyModifier, pink afterimage). Old fake-arm handlers + F_BalloonBody /
    F_Gear3 FX removed (rubberArm kept: Slingshot uses it).
  - Blaze Fist (FruitFX.F_FireFist): stretched Neon sphere core (SpecialMesh) spinning every RenderStepped + inner
    core, flame ParticleEmitter (LightEmission 1, LockedToPart false, yellow > orange > dark red, size to 0), fire
    Trail, orange PointLight; fades over the last `fade` studs. Colours deep on purpose: a bright orange Neon + rate
    160 particles bloomed into a white-blue blob at night (Studio); now Rate 60, Brightness 0.8, core (215, 65, 15).
  - Studio check (11 Dec, Treezaa2 Lv70 Bounce Mastery 100, 3 anchored Clown Grunts): Pistol hit (real forearm across
    to the grunt), Rifle hand reach 47.4 studs, Axe leg straight up then slam, Gatling hold impacts, Gear 2 (pink skin,
    3 steam emitters, "Gear 2: ..." names; after it ended 0 tinted blocks left, steam off, all sizes restored),
    Gear 3 (torso blocks x2.08 with the bulge, names "Gear 3: ..."; expiry restored every block), giant Pistol (fist
    x4.85 Back overshoot, upper arm x1.91, reach 39.9, all restored after). Died mid-Gatling (server kill 0.5 s into
    the hold): left hand 13.8 studs out at death, 0.9 studs 0.4 s later, 0 sizes left. Console: no LimbRig / BounceFX
    / CombatService errors. Quirks seen: after a respawn MCP key presses stopped reaching skills / the Gear wheel
    (casts done through the CastSkill remote), V once opened the Menu ring as well. Shots: side-session-notes/
    0.1.366-pistol-real-arm-stretch.jpg, -gear2-pink-steam.jpg, -gear3-inflated-torso.jpg, -gear3-giant-fist.jpg,
    -axe-leg-up.jpg, -blaze-fist-fire-core.jpg (+ -blaze-fist-core-only.jpg).
  - Not uploaded: clips Bounce_Gear2 / Bounce_Inflate / Bounce_Axe / Bounce_GiantPunch / Bounce_GiantCannon are
    built at runtime (KeyframeSequenceProvider) until tools/build_anims.luau + upload_models.py run. Icons for the
    Axe / Rifle reuse balloon / pistol.
  * 0.1.367-remake: fixes from the 0.1.366 Studio check (same notes above): Blaze Fist core / particle colours (no white
    blob at night), Gear-form short names ("Gear 2: Pistol") so they fit the HUD skill list, the Gear 2 dash gives
    every block back its own LocalTransparencyModifier (50 blocks are hidden by other systems).
  * 0.1.368-remake (owner 11 Dec 2026: "เรื่องชื่อ ผล สกิลแล้วก็โมเดลอาวุธเปลี่ยนทั้งหมด ใช้ตามเรื่องไปเลย ถ้าจะโดนค่อยเปลี่ยนกลับ"
    + islands; map + answers in docs/Plan-Story-Names.md). PART 1 = names. One table: `Config/StoryNames` (S.On = false
    = full rollback). By-id tables (Fruits, Skills, Styles, Classes, Items, TypeLabels, Ammo, OriginWeapons, Islands,
    World, Monsters) + `S.Phrases` (whole-word, case-sensitive, longest first, ONE pass through \1<n>\2 placeholders so
    a new name is never renamed again) + `S.WeaponPhrases` (musket -> slingshot, only where the player's own weapon is
    meant: RangeService / NpcLife / Firing Drill / HeldRifle Navy muskets stay). `S.Deep(t, weapon)` walks a config
    and only rewrites strings with a space or under display keys (name/title/label/typeLabel/subtitle/full/short): ids
    are never touched. Each config calls it just before `return` (comment `-- 0.1.368 source-story ...`): Fruits,
    Classes, Items, Ammo, Monsters, Origins, WeaponSkills, SwordStyles, Islands (+ Forts, RedLine names, a local
    CalmName), GameConfig.UpdateNotes, Legends, Quests, OriginChapters, Talents, Finishers, Titles, Achievements,
    Tutorial, BossMoves, LivingWorld, Toki, DamageTypes, Store (its literal `return {` became `local Store`).
    Hard-coded UI / notice strings are wrapped in `SN.Text(...)` (scratchpad wrap.js; Panels, Combat, FruitAlert,
    Hotkeys, Sailing, TokiControls, Orbs, Quest, TokiBars, CombatService, FruitService, Guild*, InventoryService,
    PlayerService, QuestService, RecruitService, ShipService, StoreService, TokiService, WallWardService, Formulas,
    Hotbar, SkillSets). Gomu Gomu kit: Config/Bounce ends with `StoryNames.ApplyBounce(B)` (B.Names -> "Gomu Gomu
    no <move>", B.NameOf -> "Gomu Gomu no Jet / Gigant <move>" in Gear 2 / 3, B.Names.Gear5Fruit = "Hito Hito no Mi,
    Model: Nika" for when Gear 5 unlocks). Projectiles.Kind reads the display name: Reedline / Gullsight Musket now
    say Slingshot so they fly with the Sling profile (intended: the whole line is slingshots). tools/test.luau: the
    Toki-keys source check looks for the SN.Text form; the Bounce IP checks now expect the Gomu Gomu names while
    StoryNames is on (descs must stay clean either way). Checked: rojo build, test.luau ALL PASSED, selene 0 errors,
    UI harness no runtime errors. Not in Studio yet. PART 2 (models / looks) follows: Usopp slingshots (Kabuto,
    Kuro Kabuto) in voxel_weapons.py, Clima-Tact, Santoryu third sword in the MOUTH, famed blade colours, boss looks
    toward the source characters (MonsterLooks / Accessories).
  * 0.1.369-remake: Studio check of 0.1.368 (Play, slot 3): server reads Gomu Gomu no Mi .. Sube Sube no Mi, "Gomu Gomu
    no Pistol" / Gear 2 "Gomu Gomu no Jet Pistol" / Gear 3 "Gomu Gomu no Gigant Axe", Kabuto, Reedline Slingshot, Wado
    Ichimonji, Dawn Island; the HUD skill list shows Fist of Love; Update Log shows the STORY NAMES note; 0 errors in the
    log. Fix: the right-edge skill list label is only 117 px (PressStart2P), so "Gomu Gomu no Jet Gatling" was cut off even
    with TextScaled (min 7). HUD.lua: TextScaled + TextWrapped, no truncate, UITextSizeConstraint 1..12: long names go on 2
    lines (fits = true, checked with test labels), short ones stay at 12 on one line.

  * 0.1.370-remake (owner, 11 Dec: sea monsters chase and do not go home; the Bay Serpent on the first voyage out of
    Daybreak; 4-5 sea beasts at once in the Doldrums):
    - No leash: `Config/SeaBeasts` `SB.Chase` { MaxDist 900, LandGrace 4, CatchUp 1.3, CatchUpFrom 90 }, used by
      SeaBeastService AND MonsterService seaStep (Bay Serpent). The prey stays the target while alive, in the game and
      at sea; `SeaBeastService.OnLand(player)` = not on a ship deck (ShipService.IsOnShip), not swimming / in water,
      and standing on solid ground (dock, beach) or inside SeaZones.OnIslandLand. On land > LandGrace s, dead, left, or
      > MaxDist studs from the monster (teleport / outran it) = hunt over; the serpent then takes the nearest other
      player at sea within wake + 60 of ITSELF (not of its spot), else dives. Beasts keep their ship while anyone is
      aboard (crew all ashore LandGrace s = let go); docking despawns the ship (ShipGone). FollowOut (dive 30 s after the
      ship left the Doldrums) is gone. Far behind its prey a monster swims at CatchUp x the prey speed.
    - First sail: `SB.FirstSail` + `BossService.FirstSailTick` (0.5 s loop). A player with `p.firstSerpent` unset,
      aboard a non-NPC ship, beyond Daybreak radius + Margin 60 for Delay 3 s -> a SEPARATE one-shot Bay Serpent
      (`MonsterService.Spawn` opts `wakeNow = player` = rises at once at the spawn point Ahead 70 studs in front of the
      ship, `oneShot` = when the hunt ends it dives and is Forgotten + destroyed instead of hiding at a random sea
      spot). One per ship (everyone aboard is marked done), MaxLive 3 per server; the island's own Bay Serpent spawn is
      unchanged. Old saves that already unlocked another island are marked done silently; beyond radius + GiveUpDist
      1500 the moment is gone. Dev tab New Player resets the flag (DataService default `firstSerpent = false`).
    - Doldrums packs: CalmTick spawns `Encounter.Pack` 4-5 beasts at once, evenly round the ship, same circling
      direction, rings x(1 + 0.12 i), PackRise 0.7 s apart; MaxServer 4 -> 15. Pack moves on one ship are at least
      `MoveGap` 2.2 s apart (ship.beastMoveAt), and the ship-seizing moves (Swallow / Crush / Gulp / Lure, `GRAB`) only
      one beast at a time (`shipSeized`). Offline smoke: pack of 4-5, never two seizing, all dive when the ship jumps
      5000 studs away.
    - MobNav `clearLine` Spherecast length clamped to `MobAI.Nav.CastLen` 300 (the 1024-stud limit errors seen in
      0.1.365 when a mob chased a far player).
  * 0.1.372-remake: story names PART 2 (looks; owner answers 3, 4, 8 of 11 Dec 2026). All behind Config/StoryNames, so
    S.On = false brings the old looks back too.
    - Santoryu (S.SantoryuMouth): WeaponService DRAWN.TriSword[3] = { "Head", "SwordM", SwordStyles.MouthGrip } (BLADE_MODE
      SwordM = drawn; never named SwordF, so Controllers/PhantomBlade leaves it alone and phantom() is not applied: a
      solid blade). UI.CharacterView HOLD.TriSword[3] the same (Bag statue). VFX TriSword cuts steel-green instead of
      violet. MouthGrip = CFrame.new(0, -0.2, -1.0) * Angles(0, -90 deg, 0): grip between the teeth, blade out to the
      character's right. Checked in Studio (voxel head cube 1.85 studs, 0.24 above Head; face at z -0.93), front + side
      shots in side-session-notes 0.1.372-santoryu-*.jpg. Descs: phrases "a third held in your mouth" etc.
    - Slingshots: voxel_weapons.py `_staff_sling` -> Wep_Kabuto / Wep_KuroKabuto (staff slingshots: wide U fork, beetle
      horn, band, wrapped grip, T-bar butt; Kuro = black + red, spiked prongs). StoryNames S.ItemModels -> Items
      `model`; WeaponService.mount uses template(def.model) for the type's own slot when the asset exists (falls back
      to Wep_Slingshot), UI.CharacterView too; AssetService.WEAPONS Kabuto 3.4 / grip 0.3, KuroKabuto 3.9 / 0.28.
      NOT UPLOADED: ROBLOX_API_KEY was not in this session's environment. Owner command:
      `ROBLOX_API_KEY=... python3 tools/upload_models.py assets/models3d src/shared/Config/Models.lua --user 1527424396 --only Wep_Kabuto,Wep_KuroKabuto`
      then commit Config/Models. bpy for the build: uv venv (python 3.11, bpy 4.2.0, numpy<2) with UV_PYTHON_INSTALL_DIR
      outside %APPDATA% (the Roaming uv python dir is app-private and broke). UIKit WEAPON_ICON.Slingshot = "slingshot".
    - Boss looks (StoryNames S.Looks merged over MonsterLooks before its self-check; false removes a field): AxeCaptain
      (Spiky Top blond, JawPlate, HeldAxeHand, no beard / cap), CaptainConfetti (Twin Tails blue, BigClownNose,
      SkullCaptainHat, orange coat, HeldKnives), SilentClaw (Slick Back, HushglassSpecs, black suit, HeldLongClaws 5 per
      hand), ArmadaAdmiral (Buzz black, ArmadaPlate, no crown, HeldGreatLance), SawtoothOverlord (SawNose, open shirt,
      HeldSawSword), MistCommodore (Slick Back white, TwinCigars, FurCollar, HeldLongJitte). New Accessories at the end
      of Config/Accessories. CombatService HELD_DMG: the new blades/axe/lance/claws = slash (jitte stays blunt): Captain
      Confetti's knives now cut instead of bashing (Split fruit slash resist applies to him now). Gallery before/after:
      tools/export_gallery.luau + render_gallery.py -> side-session-notes 0.1.372-boss-looks-before-after.png.
    - Not done: Clima-Tact models (map D4), Bay Serpent Sea King head + Circus Lion mane (upload needed), the other
      bosses' looks (Ragmaw, Velour, Bristle, Ringmaster, Depths Warden, Ironreed) and grunt looks.
    Checked: rojo build, test.luau ALL PASSED, selene 0 errors, UI harness no runtime errors.
  * 0.1.373-remake (owner, 11 Dec: "เรื่องของใน Inventory ไม่อยากได้เป็น Icon แล้ว อยากได้เป็นโมเดลเลย อ่านชื่อของแต่ละอย่างดูไอคอน
    และทำโมเดลออกมา แล้วตอนอยู่ใน inventory ก็ให้ของค่อยๆหมุน"): Bag items are turning 3D models.
    - `Shared/Modules/ItemModels`: `IM.Build(def)` -> Model (front -Z). Voxel canvas (box / ell / ball / cyl with a
      radius function / tube / path / torus / paint, colour functions return nil = skip, false = erase) + greedy mesh
      (VOX 0.2 studs), ~60 recipes picked by `RECIPE[id]` (cooked _2/_3 dishes = their plain dish + 1-2 gold stars),
      non-blade weapons by `R[weaponType]` coloured per item in `IM.WEAPON` (Hammer / Knuckles bare fist / MedKit
      powder pouch / Shoes bare leg / Slingshot Y-sling or musket / StormBaton). Reused: `def.blade` -> BladeModel
      (stood on a slant, flats to the camera), worn pieces -> Config/Accessories blocks on a ghost limb (Transparency
      0.72; small charms / pins / necklaces / cuffs / keys / watch have their own recipes), cards -> a slab in the
      rarity colour with the `card_<mtype>` picture as a Decal. Model attribute `Spin = "sway"` (cards, posters,
      maps, scales) rocks +-0.75 rad instead of turning edge-on. Avg 51 blocks per item, 236 models (Lune).
    - UIKit: `UI.ItemModel(def)` copies from client folder `ReplicatedStorage.ItemModels/<id>` (a model the owner
      puts there in Studio wins; fruits = Assets.Fruits clone, the voxel fruit is never cached so the mesh replaces it
      once loaded). `UI.ItemModelView(parent, def, size, opts)` = ViewportFrame + own Camera fitted from the world box
      (spin radius round Y, 18 degree tilt, FOV 30), Ambient 205,202,215. ONE RenderStepped (`stepItemViews`) for
      every view: the CAMERA orbits and LightDirection turns with it (no PivotTo per frame). Visibility checked every
      ~0.4 s (`viewOnScreen`: Visible chain, gui Enabled, inside every ClipsDescendants / ScrollingFrame ancestor, on
      the screen); hidden views hold still. `UI.ItemSpin` "All" (cap `UI.ItemSpinMax` 40, 16 on Low) | "Hover"
      (only the hovered / Selected slot; tap = select on phones); a still view eases back to its rest angle. opts:
      host, inspect (drag = yaw + pitch, auto spin back 1.5 s after release), always, speed, props.
      `UI.ItemPicture` = model or 2D icon fallback.
    - Wired: `UI.ItemSlot` (Bag grid + gear slots; `opts.model = false` opts out), Inventory ItemPopup (= the
      inspector, cards keep CardArt), Blacksmith showcase (drag to turn), shopCard, ItemReveal, loot feed rows,
      Hunt reward chip. Hotbar / potion slots and small cost rows stay 2D icons.
    - Settings `itemSpin` ("All" | "Hover"), Settings window -> Interface -> Item Spin. Server settings cap is 24
      keys: 19 used now.
    - Tools: `lune run tools/item_models.luau build/GrandVoyage.rbxlx build/item_models.json` (fails on a missing
      model) + `python tools/render_items.py build/item_models.json docs/screenshots/items3d_sheet.png` (Pillow
      contact sheet, same rest view). Lune has no Model:GetBoundingBox / PivotTo / Part.Position: shared code uses
      CFrame.Position and moves parts itself.
  * 0.1.371 + 0.1.374-remake (owner, 11 Dec: "guide before the quest asks: a yellow frame like the Bag selection, but
    flashing and glowing"; report docs/Playtest-Newbie.md): `Controllers/QuestGuide` frames the exact control step by step.
    - Controls are marked with `UI.GuideTag(obj, id, attrs)` (CollectionService tag GuideTarget + attribute Guide; nil id
      removes it). Ids: MenuOrb, Wheel:<window>, Page:<page>, Item:<itemId>, Equip:<itemId>, StatPlus (GuideUnion),
      StatApply (GuidePlanned, GuideCanMore), TalentPickBtn, TalentCard, Hotbar:<key> (GuideHeld), WinClose (GuideWin).
    - `CHAINS[goal.kind]` (Stat, Talent, Equip, Launch, prologue Arrive) = ordered links {id, win, when, label}; the deepest
      shown link wins; a link whose window is open but whose target is missing blocks stepping back; a chain that falls
      back to MenuOrb while another window is open frames that window's X (CLOSE). Equip uses step.guideItem or Bandana.
    - Drawing: ScreenGui QuestGuide DisplayOrder 80, non-Active frames only (never blocks input), yellow 255,214,48 L
      brackets that breathe + 4 glow UIStroke rings + wash, blink sin(t*7); label under the target (above it in the lower
      40% of the screen). Resolved every 0.15 s, drawn every frame. Hidden while UI.Root.QuestDialog is visible (0.1.374:
      that box eats clicks). `QuestGuide.Point(target, label)` = external pointer (TutorialHints training touch pointers),
      used only when no quest chain is active. New guided step = tag the control + add a chain.
    - Studio TempSaves: `workspace:SetAttribute("TempSaves", true)` in Edit (never save the place), then Play: DataService
      useMemory (fresh NEW CHARACTER slot, no DataStore), PearlService skips the ledger store. `DataService.IsTemp()`.
    - Quests: T06/T07/T09 text names the menu path; T06/T07 lost `at = { npc = "Guide" }` (menu-only steps showed a
      142 m arrow back to Rowan). TalentService level-up toast no longer says "press T" (no T on phones).
    - Checked live (PC): Equip chain end to end, Talent chain up to PICK A CARD. Not live yet: Stat chain, PICK buttons,
      Ship Bottle step, Device Simulator (Studio MCP mouse/screenshot bridge timed out mid-run).
  * 0.1.375-remake: story-name boss looks, set 2 (docs/Plan-Story-Names.md G1), more entries in StoryNames S.Looks:
    BanditChief (Messy black hair, BeardDark, ChiefFurMantle, new CapeBrown; Bandana dropped), SpoiledEnsign (Bowl hair,
    Smug), BeastTamer (new BearEarHair, fur-brown vest, no WarPaint), RingMaster (Slick Back, green coat, new LongScarf,
    HeldCutlass + Sword_Slash: now slash damage), DepthsWarden (new MantaHead + BlackBelt, white Dojo Gi, barefoot, held
    removed + Brawler_Hook: now blunt damage instead of slash), IronreedTwin (= IronreedPhantom, same table: Ponytail +
    HushglassSpecs). Tidekin race keeps its own skin colour, so the Warden's `skin` override does not show (harmless).
    Gallery before/after: side-session-notes 0.1.375-boss-looks-2-before-after.png. Checked: test.luau ALL PASSED, selene
    0 errors, UI harness no runtime errors. Not checked in Studio (lock held by other lanes).
  * 0.1.376-remake: famed swords recoloured to the story (Plan-Story-Names D2): Config/StoryNames S.Blades = BladeModel spec
    fields merged over Items[id].blade by the Items StoryNames hook (false removes, e.g. glow). Wado, Kitetsu, Shusui, Kikoku
    (shape long, square hilt), Enma (flower hilt), Gryphon, Yubashiri. Not done from D2: Yoru (new Cross form), Kikoku fur
    ring, Kitetsu hamon stripe, longer Nanashaku Jitte (BladeModel shape work). Before/after from tools/item_models.luau +
    render_items.py: side-session-notes 0.1.376-famed-swords-before-after.png. Checked: test.luau ALL PASSED, selene 0
    errors, UI harness no runtime errors; not checked in Studio.
  * 0.1.377-remake (bounce lane, owner spec 11 Dec 2026): Bounce grab passive v2 + uploads.
  - Controllers/BounceRocket: hold RIGHT mouse over a monster (MobUid) / player in reach = red Highlight lock
    (GVRocketLock, FillTransparency 0.5, gone the moment the pointer leaves); letting go of the right button or a left
    click on the lock = Rocket.Slam: both REAL arms grab it (BounceFX.ArmsHold on LimbRig, arms follow the moving
    target), LinearVelocity homes in at Rocket.Slam.Speed, Reach.Gap <= Hit = slam + a small bounce back
    (AssemblyLinearVelocity), a wall in the way = no slam. Phones: tap the enemy (TouchTapInWorld) to lock, then ROCKET.
    Tap on a spot = the pull lets go Rocket.Carry (6) studs before it and keeps CarryKeep of its speed (min CarryUp up):
    no dead stop in the air. Hold = pinned (LinearVelocity zero) with the arms taut (thinner + quiver at full), let go =
    Pachinko: flung with AssemblyLinearVelocity on a real-gravity arc solved to pass Arc.Clear over the spot (forward
    speed held, bleeds after MaxOver past it). Gear 2: speed + force x Rocket.Gear2Mult 1.8, white torso trail + pink
    afterimages (BounceFX.Gear2Air). Gear 3: inflated grab arms; the slam = Gigant Cannonball (zoneTargets Radius 16).
    Names pop on use (Rocket / Pachinko / Cannonball; StoryNames.S.BounceExtra gives the Gomu Gomu names).
  - Server (CombatService "BounceRocket" phase slam): resolveTarget (monster / PvP-fair player), Reach.Gap <= Range + 8,
    own cooldown (Slam.Cooldown), FX "Sling" phase slam (others draw the real arms on the target) and, after the
    expected flight, damage + knockback via hitTarget(..., "fruit") ONLY if the body really got within Slam.Reach
    (Cannonball.Reach); FX "BounceSlam" for the impact. rocketGuard takes a speed mult (Gear 2).
  - Slingshot.armsTo (old Sling passive + others' grabs) = the real arms now (no FruitFX.RubberArm / HideArm).
  - Names: Config/Bounce keeps the plain names; Config/StoryNames (story-names lane) applies the Gomu Gomu names
    (S.On rollback). Gear 2 dash pops Names.Gear2Dash (Soru).
  - Uploaded through Studio MCP open_cloud_invoke (POST /assets/v1/assets, the Assistant's asset:read/write token, no
    API key): clips Bounce_Gear2 90303129330847, Bounce_Inflate 138391435261389, Bounce_Axe 119264893680611,
    Bounce_GiantPunch 127069732024717, Bounce_GiantCannon 127016064596378; pixel icons F_BounceAxe 112206783477468,
    F_BounceRifle 74787357303792 (tools/gen_skill_icons.py bounce_axe / bounce_rifle).
  - Studio check (12 Dec 08:35-08:45, slot 1, Play clean, server ready ~20 s, no game errors): the reported "keys +
    Gear wheel dead after a respawn, V opened the Menu ring" did NOT reproduce in 5 deaths (plain, Gear wheel open, Gatling
    held, right mouse held): E / Z / V cast (SP drops) and the X wheel opens every time. Pitfalls found while testing:
    E next to an NPC with a prompt card goes to the prompt by design (Combat Skill handler); requiring a client module
    that loads Controllers/Hotkeys from execute_luau runs Hotkeys.Sync() and rebinds "GVHotkeys" with that copy's
    empty handlers = every hotkey dead until Play restarts (never require Combat / Hotkeys / BounceRocket / Slingshot
    there). Studio MCP mouse button input does NOT reach UserInputService in Play, so the right-button lock / slam
    cannot be driven by MCP. A Net "BounceRocket" slam sent by hand was accepted (ok) but did no damage to a ForestMonkey
    pivoted 4500 studs from its zone into Marmalade town: NOT verified yet, recheck by hand on a monster in its own area.
  * 0.1.378-remake (coordinator, from the newbie playtest docs/Playtest-Newbie.md): clear newbie bugs.
    - Quest.lua: QuestDialog ZIndex 14 -> 30 (UI.Window frames are 20 in the Sibling GrandVoyageUI): an NPC talk that
      opens while a window is up (Rowan after equipping the Bandana) now draws over it instead of behind it.
    - Menu.lua creation: help line by device (touch: "Drag to turn, pinch to zoom", else "..., mouse wheel to zoom"; the
      old line was cut); pickScreen puts a dark pixelFrame plate behind the title + subtitle (subtitle now cream);
      pickCard text lines are TextScaled with UITextSizeConstraint (max = their size, min 6): the long Relic Seeker
      story no longer clips.
    - Quests: optional `hintTouch` (tracker hint on UI.IsMobile); T06/T07/T09 say "Tap your Level orb" on phones.
    - Intro skip already reads HOLD TO SKIP on touch-only devices (Cutscene.lua), no change.
  * 0.1.381-remake (owner: "สร้าง Robux dev products"): Talent Reset (99 R$, productId 3743051635) and Legend Rewind
    (79 R$, productId 3743051667) created with Studio MCP open_cloud_invoke POST /developer-products/v2/universes/<id>/developer-products
    (multipart, scope developer-product:write, granted by the owner in Assistant MCP Permissions); ids set in Config/Store.
    The Legend Rewind POST returned "Target is not reachable" but the product WAS created: list before retrying (no duplicates).
  * 0.1.386-remake (sound lane; owner: "find the 10 sounds that are still 0"): every 0.1.329 placeholder in
    Config/Sounds now has a real ProSoundEffects recording (verified creator, free, SoundEffect; searched with
    toolbox-service marketplace/3, checked with /v1/items/details): ParryClash 9119747138 Sword Impact 202, FruitCharge
    9117887793 Power Up Sweeteners 8, FireRelease 9117985933 Pyro Fire Ball Burst 7, IceRelease 9125611419 Ice Freeze
    Large Piece Crackles Liquid Nitro, LightningRelease 9116276946 Lightning Flashes Quick Electrical Bursts 21,
    LightRelease 9125647212 Magic Whooshes Pass Bys Metallic Shimmering, GroundSlam 9125893684 Sandy Whoosh Impact Big
    Earth Crumble Groan, Dash 9120718279 Whoosh Fast Swish By 1, SkyStep 9113840530 Cloth Whooshes Pass Bys Light And
    Air Wind 1, FruitEat 9113138343 Apple Chew 1. Bright takes pitched 0.85-0.95 and the charge / lightning / light ones
    `warm` (owner dislikes shrill). With ids in, Audio.Pick switches every caller to the new key at pitch 1 (Dash
    Whoosh 1.15 -> Dash, parry ShieldBlock -> ParryClash, fruit bite PunchHit 1.9 -> Apple Chew). VFX: GroundSlam no
    longer layers under every GroundAoE fruit skill (it would have rumbled under Smoke Screen / Oil Slick / Cinder
    Rain, and the old check sat inside the fruit-element branch so only Blaze ever reached it): `GROUND_SLAM` =
    F_BounceAxe (delayed 0.62 s = Bounce_Axe strike) + F_FlamePillar. IceRelease and SkyStep still have no caller (no ice
    fruit, no air-step move). Nobody could listen here: picked by name + length only, listen check queued with S2 QA.
  * 0.1.390-remake (bounce lane, owner 12 Dec: "make the rubber arm look like rubber like the first one", confirmed = the
    0.1.224 grab bands, docs/screenshots/0.1.224-rocket-arms-latched.jpg): the rubber look on the REAL arm, in
    LimbRig.Stretch so every stretch has it (grab / Rocket, Pistol, Gatling, Bazooka, Axe). Config/Bounce
    Stretch.Rubber: the forearm necks down as it lengthens (thick x (len / new len) ^ Neck 0.6, floor MinThick 0.32),
    its blocks lerp to the hand (skin) colour by stretch (SkinFrom 1.5 .. SkinFull 9 studs, up to Skin 0.85; part
    pose field skin, applied after the Gear tint, own colour saved in GVColor0 and put back once unstretched),
    opts.wob (0..1) ripples the thickness + sways the hand (WobHz 7.5, WobThick, WobSway, decays at WobDecay / s).
    BounceFX: punch rings after the hold; ArmsHold shoots out with an elastic overshoot (Overshoot 0.12), rings when it
    latches, snaps back with a rebound + wrist lines; BX.FistSquash (Stretch.Squash: hands wide + flat 0.2 s) on
    SlamImpact (own and others' slams pass the char). opts.neck = false on Gear 3 giant arms (they stay fat).
  * 0.1.391-remake (sound lane; owner: "every action should have a sound effect"): audit of 129 player actions in
    docs/Sound-Audit.md (98 had a sound, 23 added here, 8 left with reasons). New Config/Sounds keys, all ProSoundEffects,
    free, verified with toolbox-service items/details: Jump, Land, LedgeGrab, ClimbRustle, Vault, SlideScrape, Roll,
    SwimStroke, Downed, Respawn, MobSwing, GearShift, HeritageOn, Potion, EatFood (alias FruitEat), QuestStep, SailRope,
    RepairHammer, Harpoon, CookSizzle, PetSummon, PetCapture (volumes 0.25-0.6). Footsteps mutes Roblox's default
    Jumping / Landing / Climbing / Swimming / Splash and plays ours from Humanoid.StateChanged (Land only after a fall
    faster than LAND_SPEED 28, volume follows the speed; SwimStroke every 0.9 s while swimming at speed > 6). Parkour
    CLIP_SOUND plays one sound when a move starts (Hang, Mantle, Climb, WallRun, Vault, Slide, WallJump, WallFlip, Roll).
    VFX fxSounds gained MobAttack (melee only), Slam, Miss, CrewSwing / CrewShot / CrewHurt, MobShot, MobRoll, Reflect,
    UseItem (itemSound by Config/Items flags; CookService sends cook = true -> CookSizzle), Repair, HarpoonLine,
    HeritageMode; F_GearUp / F_Gear3 / F_Gear4 play GearShift (pitch 1 / 0.82 / 0.72). NEEDS_POS: those kinds stay
    silent when the FX carries no position (never a 2D blast for everyone). init: Downed on showDowned, Respawn (2D) on
    the executed finish. Sailing: SailRope when sailLevel changes. Quest: QuestStep when the step id changes (not within
    2 s of QUEST COMPLETE). Panels PetSetActive okSound PetSummon, HUD capture success PetCapture. Left: per-element
    hit sounds for Blaze / Haze / Split, toasts / Notice (silent on purpose), fruit awakening (not built), anchoring
    (no such action), PetHit (generic Hit). Nobody could listen here: listen check queued with S2 QA.
  * 0.1.379-0.1.392-remake (newbie playtest round 2, live checks; docs/Playtest-Newbie.md): 0.1.379 origin card
    lines sit in a list that grows (AutomaticSize Y); QuestGuide stamps `GuideAwake` on the CanvasGroup it points into
    and HUD keeps the hotbar awake for 0.5 s after (the hotbar faded out under the Ship Bottle frame). 0.1.380-0.1.388
    phone menu: Menu.fitScreens also runs on ViewportSize (the UIScale clamps at 0.42 on phones, so its Scale signal
    never fired and the screens stayed 900 design px wide); pick-card rows 400 px on PC, full free height on small
    screens (s < 0.6); the flavour story line is sized in fitScreens in REAL px (base x (0.75 phone / 1 PC) / scale)
    after dropping the TextScaled cap PixelUI adds to every new label the moment it is parented (min 11 real px: that
    cap is why TextSize changes did nothing); card body ClipsDescendants. 0.1.389 Admin `talentpick` =
    TalentService.OnLevelUp(player, 1) (one real pick, to test the PICK chain; there was no exp / talent Dev command).
    0.1.392 Cutscene skip label: `UIS.PreferredInput == Touch` (Studio's phone sim reports KeyboardEnabled = true, so
    TouchEnabled-and-not-Keyboard checks fail there) + TextScaled capped at the old size (it was cut to "HOLD SPACE TO
    SK"). UI.IsMobile still uses TouchEnabled and not KeyboardEnabled: in the phone sim it is false (follow-up, wider
    change). Live (Studio, TempSaves): Stat chain, PICK chain (phone sim), Ship Bottle all PASS. Sim pitfalls: taps =
    (gui x + 47, gui y) on this layout; a long mouse hold can leave the sim in pinch emulation (every tap a mirrored
    two-finger pair: Activated never fires, the top finger hits the window veil); a keyPress of Alt / Ctrl / Shift clears
    it. Under Server Authority a client PivotTo of your own character is undone: move it from the Server datamodel.

  * 0.1.393-remake (Studio check of 0.1.370 sea chase, fresh TempSaves Castaway): first-sail Bay Serpent rose and
    hunted (fight, TargetId = the player), kept hunting the player swimming after the Lv1 starter ship sank (fast:
    the Lv12 serpent nearly kills a Lv1), dived and was destroyed (oneShot) once the player stood on Daybreak grass;
    the island's own Bay Serpent stayed hidden at its spot. Bug: the Daybreak DockMarker (x -498) is beyond island
    radius 375 + Margin 60, so the trigger fired at the pier 3 s after LaunchShip. Fix: `SB.FirstSail.Leave` 80 =
    the ship must also be that far from where it was first seen (BossService sailedOff, ship.firstSailFrom).
    Admin `seabeast` "pack" (Dev tab Sea Beasts -> "Doldrums Pack (4-5)") = `SeaBeastService.SpawnPack(your ship)`
    (CalmTick's pack spawn, now its own function returning the count).

  * 0.1.394-remake (owner decisions, relayed by the coordinator 12 Dec; WORLD_VERSION 76):
    - Locked skills are HIDDEN (owner: "ให้ล็อคซ่อนไว้ก่อน"): `SkillSets.Skills` drops every entry that is not ready, so
      a weapon's / class's skills you have not unlocked are not listed at all (they were dim slots new players tried to
      press); they appear the moment they unlock. Every consumer (HUD row, keys, tooltips, Auto Battle) reads that list.
      The skill-tree windows (learning) do not use it. The HUD "(locked)" dimming code is now dead but harmless.
      The MENU top-left button (back to the title) stays as it is (owner).
    - No free ship (owner: "ยังไม่ต้องได้เรือตั้งแต่แรก ซื้อปุ๊บถึงค่อยได้ขวดเรือเข้ามา"): `TutorialService.NewCharacter`
      sets `ships = {}`. The first ship is bought at a Shipwright (BUY A SHIP); `BuyShipPreset` hands over the Ship in a
      Bottle (`TutorialService.GiveBottle`) and re-checks the quest. New quest goal kind `Ship` (state: owns any ship;
      a save that already owned one passes at once and gets the bottle there): main step **T10S "A Ship of Your Own"**
      before "Set Sail!" (Quests.SaveVersion 4: saves on step >= 12 move up one; TutorialEnd 13 -> 14) and a prologue
      step **PS<letter>** after each Origin's kit step (ProVersion 3; v2 saves are moved by id with `Quests.ProOld2`).
      The tutorial skip lands on T10S when you own no ship. The builder refuses an empty slot until you own a ship
      (an empty slot used to start as a free Dinghy). `ShipStats.Compute(nil)` = no ship (Tavern / Recruit bunks).
      SummonShip: "You have no ship yet: buy one from the Shipwright".
    - Dinghy price (owner: "ราคาเรือ Dinghy ไม่ต้องแพงมาก ให้ซื้อได้หลังจากจบเควสเกาะแรก"): flat **1,500 Doubloons**, no
      Wood (`ShipPresets` entry `price`, `P.PriceOf`; was its blocks: 2,980 Doubloons + 19 Wood). Measured money at
      the end of the first island, quest rewards + StartBeli 1000 only: Castaway (Daybreak chain to Bandit Hill) 3,570
      (+ about 570 from the quest kills' Doubloon drops = ~4,100); the 4 prologue Origins at their kit step 1,720
      (+ ~200 drops = ~1,900). 1,500 sits under the poorer of the two so every Origin can buy it when its first island
      is done. A flat-price ship is all gift (d.gift = d.paid): taking it apart refunds nothing.
    - World Map after the first quest (owner: "หลังจากทำเควสแรกเสร็จค่อยได้แผนที่ จากนั้นค่อยไกด์ว่าให้ลองเปิดแผนที่"): the Sea
      Chart (GiveKit, now the chart only) comes when the first step of any chain is done (TU1x / T01); QuestGuide then
      frames it on the hotbar, "OPEN YOUR MAP", whenever the quest step has no chain of its own, until HeldMap opens once
      (Settings `mapTried`). Ship step guide: the quest arrow walks you to the Shipwright, his window opens on BUY A SHIP
      when you own no ship, the frame goes on the tab (`Tab:<id>`, every UI.TabBar tab is tagged now) then on the
      Dinghy's BUY (`ShipBuy:Dinghy`); after the buy, T11's bottle guide takes over.
    - Daybreak Shipwright + Tavern Keeper (owner: "...อยากให้ไปอยู่ท่าเรือฝั่ง west ของแต่ละเกาะหรือไม่ก็ข้างหน้าเกาะ"):
      Daybreak is turned 180 degrees (yaw pi), so its local-east harbor IS the island's west harbor. Both now stand at
      the land end of the launch dock (local (243, -12) / (243, 12)), turned toward the dock, instead of by the shipyard
      steps on the north quay (Shipwright) and inside the Sunrise Tavern (barkeep); same creation order (Daybreak rng).
      The generated islands already put both at the dock that faces the next island (WorldBuilder.buildShipyard, east /
      north / west, never the south front harbor): left as they are.
  * 0.1.395-remake: Wep_Kabuto (115428890090670) + Wep_KuroKabuto (131840539367670) uploaded through the Studio MCP
    `open_cloud_invoke` (POST /assets/v1/assets, fileContent = the GLB, creator userId 1527424396, scopes asset:read +
    asset:write; poll GET /assets/v1/operations/<id> until done). No ROBLOX_API_KEY needed: the Studio Assistant token
    has the asset scopes and the worktree assets folder is approved. Ids in Config/Models; InsertService loads Kabuto
    as one MeshPart 6.4 x 1.4 x 15.4 (AssetService.WEAPONS sizes it to 3.4).

  * 0.1.396-remake (owner: "ให้ bay serpent ครั้งแรกเบาลงหน่อย ลดเลือดด้วยก็ได้"): the first-sail Bay Serpent is a gentler copy.
    `SeaBeasts.FirstSail.Tune` = hp 1000 (4800), atk 18 (46), attackSpeed 6.5 (4.2), exp 300 / jobExp 200 / beli 300-500,
    drops one LeviathanScale only, cardChance 0 (BossService firstSpawn clones Monsters.BaySerpent into `opts.def` with
    those fields), plus `opts.tune` read by MonsterService seaAttack / hitShips / seaStep: shipDmg 0.22 x on its ship
    damage, telegraph 1.5 x on every wind-up (red line / circle time, strike delay, hold), standoff 22 (30) so melee
    reaches its neck. Island Bay Serpent and sea kings unchanged (no opts.tune, Monsters def). Before (Studio 0.1.393,
    Lv1 Castaway in Little Dinghy 419 HP): Dinghy sunk in ~30 s, player at 1 HP (TutorialSafe floor) in the first
    exchange. tools/test.luau checks Tune is gentler than the Monsters def.
  * Studio check of 0.1.372-0.1.376 (story-names lane, on 0.1.395, 11 Dec ~09:45 UTC): PASS. Server: 6 fruit names
    (Gomu Gomu .. Sube Sube no Mi), islands (Dawn Island, Shells Town, Orange Town, Syrup Village, Baratie, Conomi
    Islands), Kabuto / Kuro Kabuto item names + models (Assets.Weapons Kabuto 3.4, KuroKabuto 3.9 long), famed sword
    names + recolours, S.Looks merged (AxeCaptain HeldAxeHand, SilentClaw HeldLongClaws, DepthsWarden no held). Client:
    HUD skill list wraps "Gomu Gomu no Pistol" etc., no "Toki" in any PlayerGui text, update log shows STORY NAMES. 12
    bosses built with MF.VoxelMonster in the plaza + the 3 slingshots and 7 famed swords: shots in side-session-notes
    0.1.395-studio-*.jpg. Console: no game errors (new Kabuto texture said "being generated" for a minute after the
    upload; rbxassetid 203785492 type mismatch is older). Depths Warden: the Tidekin race keeps its pale blue skin.
  * 0.1.397-remake: Relic Seeker drawback (owner: "ทำให้ Origin Relic seeker มันมีข้อเสีย โดนทหารเรือไล่ล่าด้วยเมื่อพบเห็น").
    Marines hunt a Relic Seeker on sight. All rules are data in `Config/Origins` RelicSeeker.hunt (any Origin may get a
    `hunt` table); `Services/HuntService` answers "hunted now, how hard" (cached 0.5 s per player, player attrs Hunted =
    heat name, HuntSafe = safe | home | pardoned, Spotted = server time the SPOTTED state ends).
    - Hunters: land fighters with `Factions.Of[id] == "Marine"` (Navy Raider, Hulk Jailer / Warden, rogue Conch Bay
      Marines, Elite Marine, Mist Squad...; bosses keep their own logic) + Marine NPC ships. MobBrain: `wantsFight` is
      true for a hunter even if the monster is peaceful (Navy Raiders); `sees` uses max(Factions.SightMult, heat.sight);
      `spotted` shouts a hunt line, marks `mob.huntOf` and calls HS.Spot. Conqueror fear still cows weak hunters.
    - Breaking pursuit: `MobBrain.HuntStep` (MonsterService fight step) drops a hunt chase after heat.lose s out of the
      hunter's sight (clear line vs workspace.World AND within 1.25 x its hunt sight), at once when the player is safe /
      pardoned ("..."), and the normal leash (zone radius + 70) still applies. Once the player hurts that hunter it is a
      normal fight (no lose timer). Allies the hunter calls in (OnProvoke) chase normally.
    - Heat by level (sight x monster sight, lose s, ship x NPC ship spotting range 340): Lv1 Rumoured 1.0 / 4 / 1.0,
      Lv10 Sought 1.35 / 7 / 1.2, Lv25 Hunted 1.7 / 10 / 1.4. levelGap 10: a hunter more than 10 levels above you
      ignores you (a Lv1 is only chased by Lv<=11 Marines). spottedFor 6 s after the last hunter lost sight.
    - Safe: the home island (Inkwell Isle, Islands `origin`) below Lv.10 or while TutorialService.Safe; the hub plazas
      (PvPOpen.SafeZones, PvPService.SafeZones). Pardon: Marine standing Friendly+ (RepTier_Marine >= 1: arrests,
      sinking pirates, enlisting's JoinBonus) or Faction == Marine. Disguises: planned, not built.
    - Bounty: separate system. A bounty still lowers Marine standing (Factions.BountyPer); at Hostile- the grudge
      ("IT'S YOU!", no lose timer) wins. Being hunted adds no bounty; killing a hunter costs standing as usual
      (Gain.Kill Marine -3, rogue Marines count as Rogue).
    - Ships: ShipService NPC target pick stretches 340 by HS.ShipMult for a hunted captain; the SPOTTED warning stays up
      while a Marine ship within 520 targets them. Gates: LivingWorld.GateBarred `hunted` (Conch Bay Garrison bars a
      hunted non-member, GateLines.hunted).
    - Client `Controllers/RelicHunt`: push HuntSpotted = red notice "SPOTTED! <HUNTER> IS AFTER YOU" + MobAlert + low
      Bell + red edge pulse; HUD tag top-centre "SPOTTED BY THE MARINES / Break their line of sight - <HEAT>" while
      Spotted; push HuntLost = toast (lost trail / safe here / pardoned). The hunter's "!" is the usual Provoke MobAlert.
    - Origin card `limit` now starts with "HUNTED: ..." (the 10% damage malus to Lv.20 is kept). tools/test.luau
      checks the hunt table, the card text and the gate rule.

  * 0.1.398-remake (owner: "ตอนบอส Bay Serpent สปอนมาตอนแรกให้เข้าคัทซีน อย่าพึ่งตีนะ รอ 3 วิก่อนค่อยตี ทำขอบดำบนล่าง จากนั้นก็
    ซูมไปที่มัน ค่อยขึ้นชื่อมันตรงกลาง ค่อยลากขึ้นไปข้างบน"): boss intro cinematic, data in `Config/BossCine` (Default +
    ById, Get(id)). `MS.Spawn(..., { cine = { player, id } })` sets model attributes CineFor (UserId) + CineId and
    `mob.noAttackUntil = now + freeze` (3 s); the three attack gates (land serpent, sea serpent seaStep, Brain melee)
    wait for it, so no hits on players or the ship. Client `Controllers/BossIntro`: when CineFor is you, `cineOpen`
    slides black bars in (bars 0.12 of the height), takes the camera (Scriptable, RenderStepped) onto a 3/4 shot of
    the boss bounding box that follows it as it rears, then at nameAt the usual name slam -> glide to the top runs,
    and the camera lerps back to the player offset + bars slide out (back 0.6 s) while the HP bar fills. Not
    skippable (~3.3 s). Other players see the plain intro. Used by BossService firstSpawn only (id BaySerpent).
    The Cutscene controller's letterbox is internal to its scripted scenes, so it is not reused.
  * 0.1.399-remake: story names set 3 (owner OK 11 Dec 2026: "ทำโมเดล Clima-Tact ด้วย ส่วน Bay Serpent, Circus Lion ทำใหม่ก็ได้
    แล้วก็โอเค ทำดาบ Yoru กับดาบทรงใหม่ๆด้วย"; Plan-Story-Names D2 / D4 / B18 / G2 M16).
    - Clima-Tact: voxel_weapons.py clima_tact / perfect_clima_tact / sorcery_clima_tact + *_pack. StoryNames S.ItemModels
      StormBaton_Master/Grand/Supreme -> ClimaTact/PerfectClimaTact/SorceryClimaTact; AssetService.WEAPONS sizes;
      WeaponService.mount: an item model also swaps the HOLSTERED type pack (m[2] == wType .. "Pack" -> <model>Pack);
      a missing template falls back to the type's own model, so un-uploaded ids are safe.
      Uploaded (Studio MCP open_cloud_invoke): Wep_ClimaTact 131883497343365, Wep_PerfectClimaTact 100395652875594.
      NOT yet: Wep_SorceryClimaTact, Wep_ClimaTactPack (its POST timed out: check the owner's inventory for a duplicate),
      Wep_PerfectClimaTactPack, Wep_SorceryClimaTactPack (operation 6edbb5b5-b10f-44d8-87a6-e5dd57c0172a, poll it).
    - Sea King serpent: serpent.py --story (head_sk: round dome, thick pink lips, small eyes, gill frills, green skin,
      no horns) -> Mon_BaySerpentSK / Serp_SegSK / Serp_TailSK. Circus Lion: voxel_monsters.py CircusLionSK (two-ring
      mane + chest tuft). StoryNames S.ModelSwap {orig = story}: AssetService loads a COPY of Config/Models where the
      story id replaces the original (S.On = false = originals; a missing SK id = original stays). Not uploaded yet.
    - BladeModel: spec.hamon (wavy temper stripe, Kitetsu), shape "nodachi" + Katana hilt "cross" + spec.fur (fur ring
      on the scabbard, Kikoku), Jitte spec.lenMul (SeastoneJitte 1.35 = Nanashaku Jitte), form "Cross" (Yoru).
    - Yoru = Blade_Nightfall ("Nightfall", StoryNames S.Items -> "Yoru"), new tier Crown (gold Seven Crowns / Saijo O
      Wazamono): Legendary, ATK 115, Lv 50, 3 slots, crit +8, 400,000 Doubloons, unique (not in drops or tier rolls).
      Source: InventoryService BladeLook jackpot GameConfig.BladeRoll.CrownChance 0.005 / CrownId (Doubloons, never Gems).
      Owner ref: Mihawk's sword (black blade with teal sheen, pale-gold cross guard + long spine piece, blue gems, long grip,
      blue ball pommel). Sheets: notes folder 0.1.398-*.png.
  * 0.1.400-remake: owner after the 0.1.399 sheets: "เอา bay serpent กับ lion circus แบบเดิม" = keep the OLD Bay Serpent and
    Circus Lion. StoryNames S.ModelSwap emptied (table + AssetService swap code kept for later); Mon_BaySerpentSK /
    Serp_SegSK / Serp_TailSK / Mon_CircusLionSK are never uploaded (GLBs + builders stay in the repo). Clima-Tact, Yoru and
    the new sword shapes stay.
  * 0.1.401-remake (owner: "make the cutscene animation smoother, it sometimes looks stuck on a frame"; "a splash when
    he falls into the water, a drowning face with air bubbles from the mouth"). Causes found in Controllers/Cutscene:
    actors + props posed on twos (12 poses/s, each held ~5 screen frames), Cut_* clips Cubic InOut on every key (every
    part stops dead on each key), one-shot clips froze on their last pose until the next clip key, the camera
    smoothstepped per key segment (stop on every key), clips built + loaded the frame their key came up, and the frame
    clock was wall time (a stall jumped ahead). Fixes: Cfg.Twos = false (poseFrame returns the fractional frame; impact
    holds + freezeFrom stay); `AnimBuild.Smooth` resamples every Cut_ clip (or clip.smooth = true) at 1/30 s with a
    Hermite curve: Catmull-Rom tangents, zero tangent on held keys / extremes / non-loop ends (no overshoot), loops wrap,
    `ease = "Linear"` keys stay linear; every one-shot Cut_ clip gets a looped `<name>_Hold` twin (Config/AnimClips:
    last pose, breath at 32 F, back at 72 F) that Cutscene switches to on the frame the clip ends; camera = Hermite
    through its keys (pos, look, FOV, roll; held keys / shot ends ease, same-frame cuts do not pull); all clips (+ _Hold)
    preloaded with Anim.Track under the black + ContentProvider on the cast; frame clock advances by min(dt, 1/20).
    Castaway shot 3: fx kind "plunge" (WaterFX.Splash at sea level, new opts.silent: the shot times Splash/WaterPlunge).
    Shot 4: new Faces.EXPR PuffCheeks (Wide + Pucker) and Gasp (Shocked + Open); expr PuffCheeks -> Gasp 258 ->
    PuffCheeks 266 -> Drowning 280 -> Determined 300; fx kind "breath" (actor = id): bubbles from an Attachment under the
    face (FaceDecal side), 3 puffs per burst, world Acceleration swings each frame so the cloud wobbles up; cleared at
    teardown. tools/test.luau accepts any Faces.EXPR name. Cut_ + _Hold clips are still NOT uploaded (runtime builds play
    in Studio only): upload with tools/upload_models.py --type Animation before a live test.
  * 0.1.402-remake (owner: "the run animation looks like a fast walk"; run-anim lane, diagnosis in Studio 0.1.397):
  - The uploaded Loco_Run (136288355780137) is right (KeyframeSequenceProvider read: UpperTorso -32, leg 50, elbow 80,
    0.72 s). Two runtime faults: (1) every move without a double-tap W played Animate's Loco_Walk sped up by speed/16,
    and BaseSpeed reaches 24 from END, so fast characters walked x1.5 = a fast walk; (2) the client logged
    "Loco_Run did not load; using a local copy" (also LeanL / LeanR): Locomotion loads them at spawn while the client is
    busy, Anim gave up after 3 s, played the local copy at default weight 1 (untracked) while Locomotion kept its own
    cache of the OLD track and weighted that.
  - Fixes: Locomotion asks Anim.Track every call (no own track cache; `tracks` is now a used-name set, weight() returns
    the live track). Anim fallback waits Anim.FALLBACK_WAIT 12 s (re-check each second), swaps only in Studio (a live
    server cannot play runtime builds: it keeps the loading asset), and the copy takes the old track's WeightTarget /
    Speed / TimePosition. Callers must never cache a track across frames.
  - Run without a double-tap: Locomotion runs (Loco_Run weight) whenever speed >= GameConfig.Sprint.RunAnimFrom 21
    (hysteresis -2 while running) or the Sprint is on; Loco_SprintStart burst + dust only for the real sprint start.
    Run tempo = clamp(speed / RunTempo 18, RunTempoMin 0.8, RunTempoMax 1.55) (was speed / 16 uncapped: x2.3 at 37).
  - Not checked in Studio yet (the place had no baked World v76; bake-sync lane). To check: tracks at sprint
    (Loco_Run Movement weight ~1, no stray full-weight Lean tracks), side frames before/after, a slow character
    (BaseSpeed < 21) still walks.
  * 0.1.403-remake: pets v3 phase 2a (docs/Plan-Pets-v3.md, owner OK 11 Dec 2026). `Config/Pets` rewritten: Cat (Common),
    Rabbit, Duck, Monkey, Parrot (Legendary), Dragon (Mythic, Golden Egg only); per species: stages, bonus, ability
    (data: lootRoll / ownerSpeed / waterRun / splash / chestPing / breath, live in phase 3), attack archetype, perch spots
    (phase 4), mount (Duck / Monkey ground, Parrot / Dragon fly; Cat / Rabbit `mount = nil`, owner: later), fly per stage,
    palette pools (mirror PALETTES in tools/blender/voxel_pets3.py), RareCoats (1%), Looks.Duck (hat / neck / mark).
    PetService: `migrate()` once per profile (`p.petsV = 3`, `Pets.Migrate` old id -> new, same rarity, unknown -> Cat,
    palette rolled); new pets roll `pal = { a, b, c, r?, hat?, neck?, mark? }` (`Pets.RollPalette`, marking colour
    re-picked when close to the body colour); attribute "Pet" = "Species:stage:level:a.b.c.r.hat.neck.mark"
    (`EncodePalette` / `DecodePalette`), "PetName" = filtered name. `PetRename`: any language, 1-20 chars, no control
    chars, TextService FilterStringAsync + GetNonChatStringForBroadcastAsync (a hashed result = refused, nothing
    charged), first name free, later 2,000 Doubloons (`Pets.RenameCost`, taken after the filter passed), one submission
    per 60 s per player; raw name saved, refiltered on every join (`filterAll`), only filtered text leaves the server
    (`PetS.ClientPets` feeds the snapshot). Capture: Cat from JungleTiger 15%, Monkey from ForestMonkey 2%; the old
    sea-beast -> Leviathan capture is gone. Client `Controllers/Pets`: palette tints placeholder bodies and model parts
    with a `Slot` attribute (phase 2b models), BillboardGui name tag. Pets window: name over stage name, palette
    swatches + RARE COAT, Duck looks line, ability line, Name it / Rename (`UI.AskText`, new in UIKit), Ride (soon) on
    stage-3 mounts. Egg item descriptions updated. Not checked in Studio yet.
  * 0.1.404-remake (coordinator, urgent: the open Studio place had no World, Play rebuilt it at runtime and Init died with
    "Script timeout: exhausted allowed execution time" in WB.Build (called from WorldBuilder Init), so no save ever
    loaded and the slots sat on "Reading your save"). The voxel terrain and DeFlicker yield on their own, but the island
    layouts, Voxelize, the Crimson Wall, setupLighting and the final `world.Parent = workspace` (~200k parts in one
    op) ran back to back; with little free RAM (1.5 GB free, Studio 4.1 GB) that stretch passed the timeout.
    WorldBuilder now has `breathe(force)` (task.wait; nothing in the Lune bake, which has no `task`) and Build calls it
    after the ocean + sea floor, after every island, after forts / islets, Voxelize, DeFlicker and the Crimson Wall,
    before and after the big parenting and after RemoveStaleMaps; Init yields once after Build. The map itself is
    unchanged (WORLD_VERSION stays 76). The owner's place was baked again with World v76 (tools/studio_bake_world.luau)
    and saved, so a Play does not rebuild it at all.
  * 0.1.405-remake (bounce lane; owner on 0.1.397: "the rubber arm still looks bad: small, rushed, not elastic; the
    passive Rocket launches differently, it does not grab and go there, holding launches weirdly: make it like before"):
    (1) BounceRocket launch() = the 0.1.231 movement again (tap = pulled along clearPoint's waypoints to the spot and
    standing on the ledge top, done("stop"); hold = pulled at the spot, the hands let go as you pass it and you soar
    on with CFG.Gravity / Glide). Kept from 0.1.377: the RMB lock + Slam, phone tap-lock, Gear 2 x Rocket.Gear2Mult
    (speed AND the soar: over x mult, climb x sqrt(mult); server rocketGuard widened the same way), Gear2Air, the
    name pop. Dropped: Rocket.Carry / CarryKeep / CarryUp / Arc (the pull letting go early, the fling from where you
    stand). The hold is a visible slingshot: while it charges the pin slides you BACK from the spot (Rocket.DrawBack
    studs at full charge, DrawSpeed studs/s), the band drawing thinner + straighter, then the release yanks you through.
    (2) Rubber arms: VoxelChar's forearm is ONE block (checked with tools/export_char.luau), so it cannot bend; the
    curve comes from the elbow instead. LimbRig.Rope(pose, g, target, k, opts) stretches the upper AND lower arm from
    the shoulder to the target, the elbow at the middle sagging downward (Rubber.Sag x stretch, max SagMax, deeper for a
    longer band) and swinging / swaying while opts.wob rings (WobSag, WobSway, WobHz 5, WobDecay 3), both segments aimed
    through the elbow, the fist swelling to Rubber.Fist 1.45 x, skin colour by stretch. Thick again: Neck 0.12, floor
    MinThick 0.8 (0.1.390's 0.32 read as a thread). Slower: grab out GrabOut 0.3 s (elastic, Overshoot 0.2), snap back
    GrabBack 0.38 s (letGoArms never quicker), punch Stretch.Back 0.22 -> 0.32, Hold 0.05 -> 0.09. Pistol / Rifle /
    Gear 3 punches and ArmsHold use Rope; Gatling / Bazooka / Axe still use LR.Stretch (thick now too). LR.Inflate
    multiplies onto an existing upper-arm shape (Gear 3 + rope). Not checked in Studio yet.
  * 0.1.406-remake: pets v3 phase 2b (models). `tools/blender/voxel_pets3.py --glb` now writes palette-tintable GLBs
    (`export_tinted`): per voxel part one mesh for fixed colours (opaque texture cells) plus one `<Part>_s<n>` mesh per
    palette slot whose texture cells are shade-only overlays (black / white with alpha from the voxel shade, SHADE_STEP
    0.04), all in one RGBA 256 px texture. Uploaded through Studio MCP open_cloud_invoke from assets/pets3 (15 GLBs:
    Cat / Rabbit / Monkey / Parrot / Dragon x 3 stages; Duck waits for the owner's OK on the Duck sheets and stays a
    placeholder), ids in Config/Models. Old pet ids removed except Gull_1 (the Castaway cutscene gull). Checked with a
    non-parented InsertService.LoadAsset: 22 MeshParts for Cat_1, names keep `_sN`, TextureID set, no
    SurfaceAppearance. AssetService.normalize (folder Pets) strips `_s<n>` from the name and sets attribute Slot = n.
    Client Controllers/Pets: hinge per part name from the box around all its meshes (else the slot pieces of one leg
    swing apart); Slot parts get Color from `Pets.PaletteColors`. UIKit: `UI.TintPet(model, species, pal)`,
    `UI.PetView(parent, pet, ...)` (pet list tiles, pet header, Bag pet slot), `UI.ModelView("Pets", ...)` tints with
    the species default. Assumption to check in Studio (lane 74): a MeshPart's Color shows through the transparent
    pixels of its TextureID (a Blender render with the same overlay maths looked right). Not checked in
    Studio yet.
  * 0.1.407-remake (owner: "เวลากินเนื้อเติมเลือด เราให้หยิบเนื้อขึ้นมากินตามขนาดของเนื้อที่กิน ทำโมเดลออกมาด้วย"): eating
    food shows the food. `ItemModels.HELD` / `Held(def)` / `BuildHeld(def, bites)`: per base food (cooked _2/_3 use
    the plain one) a recipe (the Bag one; feasts cannot be held, so BigFeast = a giant roast bone-in meat and
    LeviathanFeast = a giant grilled fish), tier S/M/L, len (longest side, studs), grip voxel, axis (grip -> food),
    keep colours (bone, stick) and topOnly (stew: only the soup is eaten). The model pivots on the grip, food along +Y;
    edible blocks get attr Bite = 1..n, far end first. `IM.HAND_MOUNT` (RightHand * CFrame(0, -0.2, 0.3) *
    Angles(0, 40, 90)) lays it across the mouth in the bite pose, `BOWL_MOUNT` for the stew; picked from
    tools/export_pose.luau renders (new spec suffix "/ItemId" draws the food in the fist with the bites taken before
    t; env GV_MOUNT "x,y,z,rx,ry,rz" tries another grip). Clips `Food_Eat_S` (1.45 s, 2 bites), `_M` (1.85 s, 3),
    `_L` (2.3 s, 3 tearing bites, left hand under the meat), upper body only (walking works), field `bites`.
    Server `InventoryService.eatScene` (UseItem, after the heal, which stays instant): welds BuildHeld in the
    RightHand (WeldConstraint like FruitService putInHand), destroys the Bite=i blocks at bites[i], the model at the
    clip end, reliable FX `FoodEat` { char, clip, bites, color = most of the food }. Interrupts: Attack / Swing /
    CastSkill / ChannelStart / Dash put the food away (Net.AfterHandle), walking and being hit do not (the heal is
    already in, so this only cuts the show). Client `Controllers/FoodEat` (VFX handlers.FoodEat): the eater plays the
    clip (stops it when the model goes early), every client: Bite / Chew faces, crumbs in the food colour + the
    EatFood sound per bite (pitch up a little each bite), right-hand drawn weapon hidden locally meanwhile; VFX
    itemSound no longer plays EatFood on use for held foods. test.luau: every heal food has a held model + a clip
    whose bites each take blocks. Preview: docs/screenshots/food_eat_preview.png. Clips need uploading (Studio
    open_cloud_invoke) or the runtime copy plays only on the eater's own screen.
  * 0.1.408-remake (cutscene lane): all 66 cutscene clips (47 Cut_* + the 19 `_Hold` breathing twins of 0.1.401)
    uploaded as owner Animation assets (creator 1527424396, Studio MCP open_cloud_invoke POST /assets/v1/assets from this
    worktree's assets/anims, then GET /assets/v1/operations/{id}; all Approved). Ids in Config/Animations, sha1 in
    assets/anims/uploaded.json, `preview = true` dropped from the 46 Cut_ clips that had it, so live servers play them
    (before this, a published game showed cutscene actors standing still). The rbxm files are the AnimBuild.Smooth
    builds (a rebuild after the rebase matched byte for byte). A Cut_ clip changed later must be rebuilt + re-uploaded,
    or marked `preview = true` again.
  * 0.1.409-remake: the eat clips are uploaded (Studio MCP open_cloud_invoke, owner account): Food_Eat_S
    116239034575210, Food_Eat_M 110219506508731, Food_Eat_L 137296678064707 (Config/Animations), so every player sees
    the eating animation, not just the eater.
  * 0.1.410-remake: pets v3 Duck in game (owner OK with 3 fixes: "สั่งไปแก้ 3 จุดแล้วทำในเกมเลย"). voxel_pets3.py:
    sou'wester = round crown + short front peak + back brim curtain down over the nape (was a flat disc = "red
    beret"); goggles = two brass octagon cups with dark-teal glass + glint + dark strap (LENS colour; were small
    rings = clutter); shells = cord + 8 big rounded beads all round the neck (ivory / accessory) + a scallop at the
    front (were 5 small beads = pink specks). Duck accessory yellow is now (246, 196, 34); `Pets.RollPalette` gives a
    sou'wester that yellow 65% of the time (`SouwesterYellowChance`, `SouwesterYellow` = 4). duck() puts hats in a
    "Hat" part (stage 1 tuft = hat 1) and neckwear in "Collar"; look index -1 = not drawn. `export_duck` builds the base
    (no hat / neck) + one grid per marking / hat / neckwear and exports Head_v<n> / Hat_v<n> / Collar_v<n> into one
    GLB per stage with one shared texture (n = 1-based like pal.mark / pal.hat / pal.neck). Uploaded Duck_1-3 (Studio
    MCP open_cloud_invoke), ids in Config/Models. `Pets.LookPart(name, pal)` keeps the rolled variant (nil = 1) and
    renames it; Controllers/Pets prunes before the hinge boxes, `UI.TintPet` prunes too. Sheets re-rendered
    (docs/screenshots/pets-v3-Duck*.png). Checked in a Blender render of the GLBs with the game's filter + tint; not
    in Studio yet.
  * 0.1.411-remake (S7 lane saw "AnimationTrack limit of 64 tracks exceeded for Treezaa2" x36 each for Loco_LeanL /
    Loco_LeanR / Loco_Run on 0.1.408): Shared/Modules/Anim kept its animator -> tracks cache in a WEAK-keyed table;
    Roblox can collect an Instance's Lua wrapper and hand out a new one, so the entry vanished at GC and Anim.Track
    loaded the clip again. Hidden until 0.1.402, when Locomotion stopped caching tracks itself and asks Anim.Track every
    frame. Now a strong table, cleared by Animator.Destroying. Never key a cache on Instances with __mode "k".
  * 0.1.412-remake: Fruit_Eat clip uploaded (Studio MCP open_cloud_invoke, owner account): 104045996366154 in
    Config/Animations, so other players see the fruit-eating animation too (it only ran from the runtime copy before).
  * 0.1.413-remake (bounce lane, Studio 12 Dec): 0.1.405 LimbRig.Rope stretched the upper arm along g.upperDir, but on
    these rigs the shoulder point sits 0.53 studs to the side of the elbow (upperDir (0.57, -0.82, 0)), so the sleeve
    block smeared into a wide flat slab. Rope now stretches the upper part along its dominant own axis (-Y), pivot on that
    axis at shoulder height, elbow joint pushed out along it, and aims that axis. LR.Inflate still uses upperDir (only a
    slight thickening, Gear 3).
  * 0.1.414-remake (bounce lane, Studio 12 Dec): every arm stretch (LR.Stretch forearm and LR.Rope upper arm) scaled
    its block from the joint point (elbow / shoulder), which sits INSIDE the block, so the bit of the block on the far side
    grew backward by the same factor and stuck out behind the arm (a rod poking out of the back; the 0.1.390 plank had it
    too). Both now scale from the block TOP end along the axis (topAlong = -|Size . axis| / 2), with k / ku chosen so the
    wrist / elbow still lands exactly `studs` further out.
  * 0.1.415-remake (bounce lane, Studio 12 Dec): 0.1.414 took the block top end from the hidden R15 part size, but the
    VoxelChar forearm block hangs 1.3 studs off its part centre, so the stretched forearm started past the hand. LimbRig
    blockTop(part, axis) now reads the real VoxelBody block entries (rel offset + saved size) for LR.Stretch and LR.Rope.
    OWNER DECISION (12 Dec, after the before/after frames): "เอาแบบ 0.1.415 ไปเลย" = the real-arm rope look of 0.1.415 is
    final. No segmented / fake-segment arm (the 0.1.224 chain look is not coming back). Arm look closed unless the owner
    raises something new. Still open: Rocket latch-and-pull check in Studio (owner test or a later slot).
  * 0.1.416-remake (boss kits lane): boss model kits set 1 (owner: "ทำ asset ชุด ผม ตัว accessories กับอาวุธเป็นโมเดล
    มาเลยของแต่ละตัว", OK "บอสชุด 1 โอเค อัปโหลดแล้วเปลี่ยนในเกมเลย"). tools/blender/voxel_bosses.py builds one GLB per boss
    (Boss_<MonsterId>): numpy SDF voxels on a 0.1-stud grid, pixel-art faces, greedy mesh per (R15 limb x layer) named
    K_<Limb>__<Layer> (Skin / Hair / Hat / Coat / Cape / Fur / Weapon ...), one palette texture, built in the R15 REST pose
    (VoxelChar.Rest) + marker cubes GV_O / GV_X / GV_Y (feet centre, +1 stud right, +1 stud up). Uploaded with Studio MCP
    open_cloud_invoke; Roblox imports them 1:1 in studs, no rotation, names kept (checked with LoadAsset). AssetService
    loads Boss_* into Assets.Bosses unscaled and sets ReplicatedStorage attr AssetsLoaded when its load pass ends.
    Modules/BossKit.Apply (ModelFactory.VoxelMonster, after VoxelChar.Apply; waits up to 30 s for AssetsLoaded) welds
    every mesh onto its live limb like VoxelChar (rest offset x limb size ratio) inside "VoxelBody" (head skin =
    "VoxelHead", no VoxelFace tag: the face is painted), Weapon meshes in Model BossWeapon_<Limb> with GVWeapon (swing
    trails), and skips the MonsterLooks accessories / held. UI.MonsterModel shows the kit too (BossKit.Preview).
    Table swap: Config/BossModels.Kits (rollback = remove the entry or On = false; a missing / failed kit = old look).
    Set 1: AxeCaptain, CaptainConfetti (v2 per owner: big skull pirate bicorne, blue hair, fur-stole cape), SilentClaw,
    ArmadaAdmiral, SawtoothOverlord, MistCommodore. Review sheets: tools/boss_sheet.py. Next: set 2 (BanditChief,
    SpoiledEnsign, BeastTamer, RingMaster, DepthsWarden, IronreedTwin / IronreedPhantom). The secret duel boss lane adds
    PeerlessHawk to the same table.
  * 0.1.417-remake (secret-hawk lane): secret duel boss **Hawk Eye** (id PeerlessHawk, own name "Peerless Hawk"; display
    via StoryNames S.Monsters; Mihawk look, owner 11 Dec: "ชื่อ Hawk Eye ตามแผนได้เลย เอาหมวกดรอปด้วย").
    - Data: Config/SecretBosses (spot, conditions, cooldowns, phases, parry, lines, skiff, intro clip). Service:
      SecretBossService (after BossService). Trigger every 1 s: night (DayClock), Lv >= 45, SwordStyles "Triple" +
      WeaponInfo.TypeOf == "TriSword", standing within 10 studs of Barracuda pier local (0, 200) for 8 s, then ONE 35%
      roll per in-game night (nightId = floor(serverTime / cycle + 1 - DayShare)). Saved per player:
      p.secretBosses[id] = { seen, win, wins, night }; cooldowns 2 h after a visit, 6 h after a win; one at a time per
      server + 15 min gap. Lands at the pier end (local z 216), coffin skiff (plain parts, green candles) moored at z 234.
    - Duel: opts.canDamage = challenger only (others get "Not your duel."), zone/leash 90, 6 min limit, challenger dead /
      gone / too far = he says his line and MS.Vanish. BossCine entry PeerlessHawk (close 3/4 shot, freeze 3.6) with the
      Cut_ArmsCrossed loop during the hold, Yoru on his back (BackBlade, GVWeapon "Sheathed"); when the hold ends the
      phase-1 weapon (pendant knife, BladeModel Katana x0.32) goes in his hand (HeldBlade, GVWeapon "Sword" for trails).
      Phases by HP share in onDamage: < 60% draws Yoru (Blade_Nightfall spec, WeaponDraw FX, 1.6 s hold), < 25% phase 3.
    - New MonsterService.Guard hook opts.guard (first, pcall; nil = carry on). Hawk: BossMoves.Counter during a counter
      stance (riposte box), else 25% of plain front hits (70 deg arc, >= 1.2 s apart, not in his punish window / stun)
      = "PARRY" (0 damage, "dodge").
    - BossMoves: move.phase (number or list) gates moves by mob.phase; new shapes "box" (Hitbox.Front from the feet,
      width/height/len/back, optional cutFx), "wave" (flying cut: Net.FX HawkWave + Hitbox.Path segments every 0.05 s,
      one hit per player, `angles` for cross waves), "counter" (window, riposte). Sets.PeerlessHawk: PendantThrust,
      IdleParry, HawkDowncut, HawkSweep, FlyingCut, CrossWaves, BlackBlade. HawkWave / HawkCut are ReliableFX, drawn by
      Controllers/SecretBossFX (black crescent with a teal edge; a black slash slab + teal ground split).
    - Look: tools/blender/voxel_hawk.py (1/16-stud voxels, 24 pieces) exported as a BossKit kit (K_<Limb>__<Layer>,
      face/body/hands = Skin, GV markers, Blender x = -stud x), Config/BossModels PeerlessHawk, Models
      Boss_PeerlessHawk = 82212525449463. Owner fixes before upload: 3 clean plume feathers, brighter + broad red lining
      facings, slimmer sleeves. Not yet checked in Studio: which side the plume lands on (should be his left).
    - Rewards: title HawkAcknowledged (win, + SurvivedHawk), SurvivedHawk after 120 s alive; drops Yoru 3%, new
      Headgear HawkPlumedHat "Plumed Swordsman Hat" 10% (Accessories blocks, Legendary, Lv60), card Mythic 2%; no Gems.
      WorldFirsts skip def.secret. Dev tab "Secret Boss: Peerless Hawk" = Admin "secretboss" spawn | reset | spot | end | status.
    - Fruit users: the pier is 12 studs wide; a knock into the sea drowns them (Fruits rule). Fight can move onto the deck.

  * 0.1.418-remake (Studio check of 0.1.396 / 0.1.398): the first-sail Bay Serpent never rose when the ship sailed west
    off the Daybreak dock: the voyage discovers Shimotsuki (PS.UnlockIsland), and FirstSailTick's "older save" test
    (any unlocked island other than Daybreak) then marked the save done before the 3 s delay ran out (also the
    unexplained miss in the 0.1.393 check). The test now runs once, the first time BossService sees the save, and is
    kept in `p.firstSailOld` (nil until then; not in DataService defaults on purpose).
  * 0.1.419-remake (boss kits lane): OWNER DECISIONS on set 1 (12 Dec): Captain Confetti uses the v1 kit ("Captain
    Confetti เป็นแบบ v1", pointing at the set-1 sheet: the orange bicorne crescent that reads as hair, blue side hair,
    purple scarf, red / white stripes, back cape with a fur collar, mint pants, 3 knives per hand). The v2 look (big skull
    bicorne, blue locks, fur stole down the front) is rejected; do not bring it back. voxel_bosses.py captain_confetti is the
    b4b2bb48 recipe again. Captain Kurou keeps his OLD round glasses ("captain kuro เอาแว่นแบบเดิม"): round dark rims
    standing off the face (3D rings, no lens tint), big yellow eyes behind them, bridge + arms over the ears (the
    rectangular pale-lens glasses are gone). Re-uploaded Boss_CaptainConfetti + Boss_SilentClaw only (new ids in
    Config/Models); the other 4 kits unchanged.

  * 0.1.420-remake (Studio check of 0.1.396 + 0.1.398, fresh TempSaves Castaway Lv1, Dinghy 766 HP bought for 1500):
    first-sail serpent spawned 3.2-3.9 s after the ship left 150 studs west; bars + zoom + name centre -> top seen;
    first hit at 4.6 s (freeze 3 s holds). Serpent alone: ship hits 24-36 every ~6.7 s (766 -> 499 in 60 s, ~4.4 HP/s,
    so ~170 s to sink; before 0.1.396 a 419 HP Dinghy sank in ~30 s), player hits 22-33 (193 HP, lowest 79, never the
    1 HP TutorialSafe floor). The test Dinghy sank at 97.9 s because an NPC pirate ship (Mountain Bandits, patrols
    west of Daybreak) joined at ~64 s (-45 cannon hits + leak ticks). Fix: the intro camera went under the sea while
    the serpent was still rising (dark blue frames): BossIntro clamps the shot's base to SeaLevel and the camera to
    SeaLevel + BossCine.above (6).
  * 0.1.421-remake (boss kits lane): boss model kits SET 2 (owner: "แก้หูหมีกับครีบก่อน แล้วอัปโหลดเลย"):
    BanditChief Ragmaw (Higuma look: black beard, scar, fur-mantle cloak, curved dao), SpoiledEnsign Velour (Helmeppo: blond
    bowl cut, slit shades, purple suit, basket-guard sabre), BeastTamer Bristle (Mohji: cream bear-head hair with two round
    ear discs + darker inner ears, fur vest, whip), RingMaster (Cabaji: striped scarf, green coat, katana), DepthsWarden
    (Kuroobi: flat wide ray head, broad flat ray-wing fins sweeping out and back, pale underside; owner said the old fins
    read as pigtails; white gi), IronreedTwin Master Ironreed (Koshiro: grey ponytail, round glasses, kimono + hakama,
    katana + scabbard). IronreedPhantom shares Boss_IronreedTwin: BossKit.Kit now looks the kit up by its asset name
    (Boss_<Key> -> Assets.Bosses.<Key>), so BossModels.Kits may point two monster ids at one kit. No reference images
    existed for set 2 (boss_sheet.py takes an empty reference). 6 GLBs uploaded through Studio MCP, all Approved.

  * 0.1.423-remake (owner: "ซ่อน HUD ตอนคัตซีนบอสด้วย"): during a boss cine (BossIntro cineOpen) the main gui is hidden via
    UI.SetHudHidden(true, "cine") and every other enabled ScreenGui in PlayerGui except the BossIntro gui is switched
    off; showHud() (when the bars slide out, and in finish() for the error path) turns back on only the guis it turned
    off. BillboardGuis (nameplates, mob bars) are untouched.
  * 0.1.422-remake: Studio check of 0.1.397 (Relic Seeker hunt, lane #71, 11 Dec ~16:05 UTC, slot 3 Lv6 save, only runtime
    player attributes changed, restored after) + fix. Owner decision (via the coordinator): the Relic Seeker keeps BOTH
    drawbacks, the hunt and "10% less damage until Lv.20" ("ดาเมจลด 10% จนถึง Lv20 ของ relic seeker จะยังอยู่ด้วย").
    - BUG fixed: HuntService looped `ipairs(Islands)`, but Config/Islands returns { List, ById }: the home-island
      safety never matched (Lv6 Relic Seeker on Inkwell was hunted). Now `Islands.List`. Same pre-existing bug in
      PvPService.Init (originIslands always empty, so PvPOpen.OriginTutorialSafe never applies; TutorialSource is
      still a stub): left for its own change. SPOTTED tag title brighter (255,85,70, smaller pulse): it read dim.
    - PASS Relic Seeker Lv15 (attr) 25 studs in front of the Navy Raider camp on Inkwell: within 3 s Hunted=Sought,
      Spotted set, 4 of 5 raiders (peaceful Lv3 monsters) in fight on the player; HUD tag "SPOTTED BY THE MARINES /
      Break their line of sight - SOUGHT" seen (shot 0.1.397-relic-hunt-spotted.jpg in the side-session notes).
    - PASS after the fix: Lv6 Relic Seeker at the same spot = HuntSafe home, all 5 raiders idle for 6 s.
    - PASS control: Castaway at the same spot = raiders idle for 9 s (later fights there were the save's own Auto
      Battle swinging at a raider, not the hunt: Hunted / Spotted stayed nil).
    - PASS lose timer (Conch Bay rogue Marine Recruits, Lv6 = Rumoured, lose 4 s): spotted 0.4 s, hidden at 2.6 s
      (25 studs under the ground, 45 to the side), both hunters dropped at 6.9 s; Spotted cleared by itself after
      spottedFor. Note: a hunter whose FLAT distance is inside its all-round `near` radius (aggroRadius x 0.5) still
      senses you without a line of sight (old MobBrain rule), so hiding right under / beside it does not work.
    - Console: no game errors (the old rbxassetid 203785492 type mismatch only). Not checked: Marine NPC ships and
      the Conch Bay gate `hunted` bar.
  * 0.1.424-remake: Origin tutorial PvP safety works (coordinator, before the friend playtest publish). PvPService.Init
    looped `ipairs(Islands)` (the config is { List, ById }: originIslands stayed empty) and PvP.TutorialSource was a
    stub returning false, so PvPOpen.OriginTutorialSafe never applied. Now Islands.List + TutorialSource =
    TutorialService.Safe (p.tut.safe, the no-death training): a player in the training on an Origin home island is
    PvP-protected (PvP.SafeReason "Tutorial"). Not checked in Studio (OWNER PUBLISH active).
  * 0.1.425-remake (sound lane; S2 QA listen check of 0.1.386 + 0.1.391: PASS, all 31 ids load, one sound per action,
    Roblox's default Jumping / Landing / Climbing / Swimming / Splash stay at volume 0 after respawn): falling or dashing
    into the sea played WaterPlunge twice ~0.1 s apart (WaterFX enter-sea splash + Underwater camera-under plunge).
    New Audio.Since(key) = seconds since that key last played (the existing lastPlayed table); Underwater skips its
    plunge when WaterPlunge or Splash played in the last 0.4 s, and skips WaterSurface when the camera was under
    < 0.5 s (bobbing at the surface). A dive from surface swimming (no WaterFX splash) still plunges.
  * 0.1.426-remake: eating food checked in Studio (11 Dec 16:30 UTC, lock #75, Play clean): Food_Eat_S/M/L play from
    the uploaded ids, the bites take blocks (feast 122 -> 86 -> 50 -> 14, the bone stays), the model is gone at the
    clip end, hand at the mouth (shots docs/screenshots/food_eat_studio_L.jpg / _M.jpg). Bug found: the FIRST meal of
    each size played late (track weight 0 at 0.5 s while the asset loaded), so the server took the bites with the arm
    still down. Fix: Controllers/FoodEat loads Food_Eat_S/M/L + Fruit_Eat with Anim.Track 2 s after the local
    character spawns, and VFX requires FoodEat at load (handlers.FoodEat = require(...).Play) so that runs.
  * 0.1.427-remake (owner, 12 Dec: character creation reads badly): the CHOOSE YOUR ORIGIN / CHOOSE YOUR WEAPON
    screens (UI/Menu buildOrigin / buildWeapon) are a split screen now: LEFT = a cube-frame list (icon + name only,
    `pickRow`: picked row 1.05x UIScale, coloured edge + see-through glow stroke + UI.Brackets, BlkHover / BlkClick),
    CENTRE = the open stage (CAMS.origin frames the whole body), RIGHT = one detail panel of the picked entry
    (Origin: lore in faded grey, the perk on a green strip with a "+" mark, the limit on a red strip with a "!" mark;
    weapon: header, damage badge in its own colour BADGE Blunt orange / Slash blue / Pierce teal / Element purple (owner
    exception to "bright colour only on bars / icons"), "GROWS WITH" + the mastery in cyan with the stats icon, the
    description, then the damage type + mastery explanation in grey). Body text is Builder Sans with a cap
    (`bodyText`, attr PickCap), box heights from `textH` (rough wrap estimate; TextScaled still guards). Phones
    (UIScale < 0.6, `pickFits` from fitScreens): list 400 / detail 640 design px, every cap x1.5, the detail redrawn.
    On the weapon screen the stage character HOLDS the picked weapon (`syncHeld` in stepCamera: model MenuHeld in the
    preview, the CharacterView grips, BladeModel for blades, bare for Fists / Kicks; retries each second until
    Assets.Weapons is there). `Menu.CreatePick(kind, id)` = a row click (the UI harness snapshots menu_origin /
    menu_weapon with it). Flow, MenuSaveLook and saves unchanged. Owner: the Baton start is a **Wooden Staff**
    (Origins.Weapons.Baton.name, id Baton + item StormBaton_Plain kept). Picker icons (menu only, the Bag item icons
    are unchanged): gen_pixel_icons `pick_slingshot` (Y fork, rubber band, leather pouch with a stone) and `pick_staff`
    (one long straight wooden pole, the owner's reference), uploaded through Studio MCP open_cloud_invoke
    (Config/Icons, assets/icons/uploaded.json). Checked offline: ui_harness PC + phone NO RUNTIME ERRORS, test.luau,
    selene, renders. Not checked in Studio (OWNER PUBLISH active): the 3D held weapon and the camera framing.
  * 0.1.428-remake (owner, 12 Dec: "fix the rest too" after 0.1.427): the Slingshot and Wooden Staff weapon lines
    match their new picker look everywhere. Bag icons: gen_pixel_icons `w_slingshot(g)` (Y fork + band + leather
    pouch + pebble; grade = frame colour, Master feathers, Grand+ gem, Supreme wings) and `w_staff(g)` (one straight
    wooden pole; caps from Keen: iron / steel / cyan orb / gold + orb, rope grip Keen, iron bands Master) replace the
    musket-looking w_Slingshot_* and the bamboo / steel w_StormBaton_* icons (uploaded through Studio MCP, ids in
    Config/Icons + assets/icons/uploaded.json; Config/IconVoxels entries patched for those 10 only: a full
    gen_icon_voxels run stops on the older seastone_cuffs.png, "too many colors"). Items: StormBaton_Plain is named
    "Wooden Staff" (was Bamboo Staff). ItemModels: Slingshot_Gull / Slingshot_Reed are slingshots (were muskets,
    Gull gets white feathers), StormBaton_Plain a plain wooden pole (`staff`), Master a hardwood pole with iron bands,
    Grand / Supreme hardwood with caps + orb (the unused `musket` recipe branch stays). Held models
    (tools/blender/voxel_weapons.py, uploaded as Model assets, Config/Models + assets/models3d/uploaded.json):
    Wep_StormBaton = one plain wooden pole (same 74-voxel length: AssetService size 5.4 / grip 0.35 unchanged),
    Wep_Slingshot gets a leather pouch with a pebble in the band. Holster (WeaponService dress): a plain staff (no item
    model, no blade spec) rides across the back like the third sword, centred on its length, lifted above the
    thighs; the steel StormBatonPack is now only the Clima-Tact / Jitte fallback. Clima-Tact and Kabuto items keep
    their own held models. Checked offline: item_models.luau 238 models 0 fails + render_items sheet, ui_harness PC
    + phone NO RUNTIME ERRORS, test.luau, selene 0 errors, bpy workbench renders of the GLBs. Not checked in Studio
    (OWNER PUBLISH active): the staff on the back (angle / depth) and the new GLBs in hand.
  * 0.1.429-remake (owner, 12 Dec, relayed by the coordinator; WORLD_VERSION 77): the Shipwright and the Tavern Keeper
    stand at every island's WORLD-WEST dock, the first NPCs a sailor meets. `WorldBuilder.buildShipyard` used to take
    the local-east dock (Side 1) on every island; the island's turn (Angles(0, yaw): local +X -> world X cos(yaw))
    sent it east on 6 islands. It now picks Side -1 when cos(yaw) > 0.05, so the whole group moves together: the
    invisible ship-editor slip (Plot, StandCf), the Shipwright and the Tavern Keeper (same roles / names / tags /
    offsets, mirrored by `side`). Moved: Conch Bay, Honeyslope, Mikan, Bastion Rock, Smuggler's Hollow, Whetstone.
    Already west (unchanged): Daybreak (0.1.394, own code, yaw pi), Marmalade, Barracuda, Epilogue, Shackle Reef,
    Inkwell Isle. Both docks were already reserved + flattened (makeCtx reserve, VoxelBase disc at +-(r-14)), the
    rng stream is untouched (the shipyard reserve line still uses yardAngle). Quests / guides find these NPCs by role
    at runtime (`at = { npc = "Shipwright" / "Tavern" }`, Quest.lua npcPos), the Informant follows the Tavern Keeper
    (placed beside it at server start), nothing held a hard-coded spot. Rumhold's (Shackle Reef) own barkeep
    (Drowned Lantern Barkeep, inside its tavern) stays. Checked offline: build + test.luau, selene (2 old warnings), dump of the baked
    NPC + dock spots (all 12 NPCs on the Top grass at 11.25, no water / props within 8 studs), zfight_audit r=45
    round the 6 new spots (no new FLICKER / UNDER; the new SLIVER / SAME-LOOK pairs are the NPCs' own boots and their
    voxel-split walk-in ring, as under every NPC), nothing solid inside the 6 moved slips, top-view renders
    before/after (coordinator notes folder, npc-docks/). Not checked in Studio (OWNER PUBLISH active): the owner's
    place needs the v77 bake (tools/studio_bake_world.luau) + save_place.
  * 0.1.430-remake (owner, 12 Dec, starter-quests lane: fewer chores after Daybreak, the shell phone as a remote shop):
    - Quests: "Set Sail!" (T11, Uncork your ship) and "The Serpent at the Gate" (T12) left `Quests.Main`. After "A
      Ship of Your Own" the chain goes straight to "Next Port: Conch Bay" (T13, shown as Shell Town by StoryNames);
      its dialog now teaches uncorking + steering and is Rowan's Echo Conch intro. `Q.TutorialEnd` 14 -> 12. Save v5
      (`Quests.SaveVersion`, QuestService.questOf): a v4 save on step 13 or 14 lands on 13 (T13, progress 0), >= 15
      moves down two. New saves start with `quest.v = SaveVersion` (DataService default + questOf). Client
      QuestGuide: `CHAINS.Reach` frames the Ship in a Bottle on T13 until your ship is out.
    - In-the-moment quests: `Quests.Events` (not in Main, never saved; `Q.ById` has them for the client tracker).
      `QS.StartEvent(player, key, delay)` pushes the event IN PLACE of the step (push `event = true`, tracker chapter
      "SEA ALERT", no step count; `q.step` stays so Charts / Story list are unchanged), its dialog after `delay`;
      `QS.EndEvent(player, key, won)`: won = reward + QUEST COMPLETE + Rowan's `won` line, else a toast; either way the
      step is pushed again. `Q.EventMaxTime` 600 s safety end. BossService firstSpawn (first-sail Bay Serpent) starts
      `BaySerpent` for everyone aboard (dialog after `FS.QuestDelay` or 3.5 s, after the intro shot) and ends it from
      the mob's onDeath (won) / onGone (dove away, no reward). The event pays the old T12 reward minus the Sea
      Compass (chartNext already hands it out when T13 becomes the step).
    - Echo Conch (the game's shell phone; the owner calls it Den Den Mushi, display name stays Echo Conch under the IP
      rule): `QS.GiveConch(player, p, intro)` once per save (`p.conchGift`) when the chain is on T13 or past it and not
      in a prologue: complete() when T13 becomes the step (its dialog is the intro), QuestSkipTutorial, and QS.Check
      for saves already past it (+ Rowan's CONCH_INTRO through the shell 3 s later). Also hands a missing Sea Compass
      (v5 saves moved off the old serpent step). A save that already owns a conch just gets the flag.
    - Conch SHOP = the General Store: `ItemDB.Shop` (whole stock) at RepService.Price(price x ExtraPrice 1.1),
      delivered at once, gear one at a time (was a fixed potion list `C.Stock`, removed). `EchoConch.LineOf(townTier)`:
      tier <= `TownRefuseTier` -2 (Hated: the General Store's own refusal) -> "BlackMarket": the tab is named Black
      Market and lists FactionShops BlackMarket stock at the Pirates price x `BlackExtra` (`BlackMarketExtra` 1.35, or
      HavenExtra 1.15 for Haven-line players), ordered through `EC.BuyHaven(..., fallback = true)` = cargo gull after
      HavenDelay, HavenCooldown, no Marine harbor, Pirates Hated refused. The server picks the line itself
      (RepService.Refresh first). ui_harness: new snapshot echo_conch_shop_black.
    - Checked offline: test.luau ALL CHECKS PASSED (new block: v5 migration from v1/v4/v5 saves, conch once / not in the
      prologue / to old saves, event start / end / chain back), selene 0 errors, ui_harness PC + phone NO RUNTIME
      ERRORS (shots in side-session-notes starter-quests/). Not checked in Studio (OWNER PUBLISH active): the event
      quest popping up on the first sail, the T13 dialog, the conch landing in old saves, an order by phone.
      Owner decision (12 Dec, relayed by the coordinator): Config/EchoConch HideChat stays true ("ซ่อนได้"): the Roblox
      chat window stays hidden for anyone carrying a conch, even though every player past Daybreak now carries one.
  * 0.1.431-remake (owner, 12 Dec: crew NPCs: "an HP bar over each, the weapon of their job, move and fight like a
    player"): following sailors are real R15 rigs now (new `Services/CrewBody`, not a service: RecruitService requires
    it). CrewBody.Build = the voxel monster recipe (one cached CreateHumanoidModelFromDescription rig, cloned,
    VoxelChar.Apply with the sailor's look), root anchored, every part CanQuery/CanCollide/CanTouch off, Humanoid
    EvaluateStateMachine off, attr CrewRig. The server keeps the logical spot (attr At, followTick unchanged);
    Controllers/RecruitLife only glides the root of a CrewRig (no hand-made limb swing) and lays it down when Down.
    Clips play on the server Animator (replicate): R15 idle + Loco_Run (weight/rate follow the tick's speed), the
    weapon's stance + stanceLegs while fighting, the weapon's player combo through MobFighter.Pick / Play / Gap
    (strike frame, hitstop, crossfade; damage lands on the strike frame; a blow's damage x gap / AttackEvery so the
    damage a second stays as before), a skill every Recruits.Fight.SkillEvery 9 s (weapon skill clip wound up
    SkillWind 0.55 s, x1.8 damage + a 7-stud splash on engaged monsters, Slam FX), a dash burst further than DashFar
    22 studs (x2.6 speed 0.35 s, cooldown 2.5 s, the player Dash FX: afterimages + speed lines), Parkour_Climb on a
    step up > 1.6 studs, Hurt when hit (hurtCrew). Weapons (`Recruits.ProfWeapon`, `R.WeaponOf`): Gunner Slingshot
    (ranged: stops 26 studs off, pebble CrewShot `sling` FX with SlingSnap, flight time added to the hit), Rower Oar
    Staff (StormBaton), Carpenter Mallet (Hammer), Cook Cleaver (Sword + a BladeModel Cutlass spec). Carried by new
    `WeaponService.DressNpc` (dress() takes an npc {spec, model} instead of the player's equipped item): drawn while
    fighting, holstered after Fight.Holster 8 s, worn gear (sling bag) always. SwingTrails watches CrewRig followers.
    HP bar: the old bar sat under the name tag OUTSIDE the tag's box and never drew; `RS.CrewBar(m)` = its own
    BillboardGui "CrewBar" (92 x 9 px, MaxDistance 110) between the head and the name tag, kept name "CrewHp" so
    CreatureAnim still dresses it; ship deck figures get one too (filled from their vitals each deck sync). A rig
    build error falls back to the old block preview (+ its punch). Checked offline: test.luau block "crew fight like
    players", selene 0 errors, ui_harness PC + phone NO RUNTIME ERRORS (bars shot: crew bar under the name), pose
    renders of the four combos + run / dash / climb / Hurt (side-session-notes .../crew-npc-v2). NOT checked in Studio
    (OWNER PUBLISH active): rig animating with an anchored root, weapon mount on the rig, bar height, dash FX on a
    rig, KO lying pose of a rig, deck figure bars.
  * 0.1.432-remake (owner, 12 Dec, tutorial v2 / training lane; other lanes: starter-quests, npc-docks, crew-orders):
    - Training first, no "talk to NPC" at the start: Origin step 1 "Find Your Feet" is no longer a Talk goal ("Walk to
      <teacher>", so WASD / right-drag / wheel only counted once you talked to him: the owner's bug) but goal Tut
      "Basics" count 3: Walk / Look / Zoom reported by TutorialHints (MoveDirection 0.7 s, camera turned 0.9 rad, camera
      distance moved 4 studs), each counted once on the server (p.tut.basics, push TutBasics) and ticked the moment it is
      done. Training steps have no `at = { npc = "Guide" }` any more (no arrow to the teacher; prop steps still point at
      their prop). The teacher's prompt is muted from step 1. Step ids / order unchanged: no save migration. The Sea
      Chart (kit) now comes when step 7 is done (was step 1), T01 unchanged.
    - Ticks: `UI.PixelCheck(parent, kind, size)` / `UI.SetPixelCheck` (UIKit) = the owner's pixel-art reference: square,
      dark 2-3 px outline, lighter strip top + left, white pixel glyph; kind ok (green tick) / no (red X) / todo (empty).
      Step 1's caps each carry one; a TRAINING checklist (left edge) lists the 7 steps, green tick on every finished one,
      brackets on the current one, a red X flashes 0.9 s on Guard Up when the sparring blow lands (no parry).
    - Props: TutorialService picks all three spots when the training starts (same order, spacing 10 -> 14) but builds
      each prop when its step begins (`showProp`: wall step 3, straw dummy step 5 / 7, sparring step 6) and pushes
      TutProp to the trainee. New client controller `Controllers/TrainingStage`: the prop pops in out of a smoke puff
      (VFX.Smoke x2 + Ring, existing sound PowderPoof pitch 0.72; no upload), the camera flies over (Scriptable, back
      after), and a shadow clone of your character (dark, pale Highlight rim, local only) demonstrates: climbs the wall
      (Parkour_Climb) and kicks off (Parkour_WallJump) / Jab-Cross-Backfist on the dummy / holds Guard_Block before
      the sparring figure. Caption top middle with the real keys (Hotkeys.Label). One show at a time (queue); skipped
      while a cutscene holds the camera. Training Wall 10 x 11 -> 16 x 16 x 2.5 (Yard.far 34 -> 40).
    - Sparring dummy -> a living wooden figure with a smiley face (`sparringModel`: LegL/R, Body, Head, ArmL/R on
      Motor6Ds like a voxel monster, club + pad on ArmR, red sash, eyes / cheeks / smile blocks on the head, attr
      RealModel so MonsterService.StartLoops plays Mon_Idle and MS.Swing plays Mon_Attack slowed over the windup = a
      clear club raise then the slam). Yard.sparring every 3.2 -> 1.9 s, windup 0.55 -> 0.42 (normal-mob pace).
      Render: side-session-notes .../tutorial-v2/sparring_figure.png (idle / wind-up / strike).
    - After step 7: push TutTour with the nearest Shipwright / Blacksmith / Tavern NPC within Tutorial.Tour.range of
      you, read from WorldBuilder.NPCs() at that moment (moved NPCs are found); TrainingStage flies the camera to each
      (RequestStreamAroundAsync first) with a caption, any key / click / tap skips.
    - Interact key = T everywhere (owner): Interact.claim sets every ProximityPrompt's KeyboardKeyCode = Interact.KEY (T)
      on the client; BossService respawn + Marine cuff prompts set T on the server too; Combat passes the interact key
      to a shown prompt (was E), the helm's dock key E -> T (Sailing, "T: DOCK"); every "press E" text -> T.
    - Checked offline: selene 0 errors, test.luau ALL CHECKS PASSED, ui_harness PC + phone NO RUNTIME ERRORS (new shots
      tutorial_basics, training_caption, pixel_checks). Not checked in Studio (OWNER PUBLISH active): the props popping
      in, the camera + shadow demo, the sparring figure's swing (Mon_Attack sign on this rig), the tour, T on prompts.
  * 0.1.433-remake (owner, 12 Dec, global Power board lane; other lanes: Bounty Board / PvP nearby, untouched):
    the in-world "TOP 50 POWER" board is GLOBAL + all-time (was: this server's players only).
    - `Services/PowerBoardService` (new, after WorldFirstService): OrderedDataStore `GameConfig.PowerBoardStore`
      "GV_Power_r1" (+ "_studio" in Studio, like WorldFirstService), key tostring(UserId), value = the player's BEST
      base Power: Formulas.Power(Formulas.Compute(profile, nil), baseLevel) = no buffs, so a short buff never sticks.
      Peak (not current) so unequipping gear before logging out does not drop you; UpdateAsync keeps max(old, new).
      Written on join (the default row: everyone who played is on it), when it grows (at most every WriteEvery 120 s
      per player, one write in flight per player), on leave and in BindToClose (20 s cap). A returning player's best
      is seeded from the stored value (UpdateAsync old).
    - Read: every ReadEvery 90 s one GetSortedAsync(false, FetchTop 100) page (pcall + 3 tries), display names for the
      top 50 via UserService:GetUserInfosByUserIdsAsync (cached, GetNameFromUserIdAsync fallback, live players use
      their DisplayName). Every LiveEvery 10 s `PB.Merge` (pure, tested) merges this server's players (their fresh
      best) into the stored list and pushes `PowerBoard` { global, rows = { u, p, n } } to all clients when it changed
      (+ Net.Handle "PowerBoard" for the first fetch). Budgets: 1 sorted read / 90 s, <= 1 write / player / 120 s.
    - DataStores down (Studio with "Enable Studio Access to API Services" off, Lune): a 403 / API / Studio error sets
      storeFailed (no retry spam), global = false, and the board shows this server's players as before (client
      localRows from the Power attribute), subtitle "STRONGEST IN THIS SERVER".
    - `Controllers/PowerBoard`: subtitle "STRONGEST OF ALL TIME" when global, rows from the server list, your row gold
      name + gold-brown background, footer "YOUR RANK: n   POWER x" (rank up to 100 from the fetched page, else
      "YOUR RANK: 100+"). `PowerBoard.Dress` exposed for the harness (shots power_board, power_board_rank73).
    - Optional later (best practices): register GV_Power_r1 in Creator Hub as the experience's Global leaderboard so
      the Roblox player list gets Friends / Global tabs too (needs the published game; owner's call).
    - Checked offline: selene 0 errors, test.luau ALL CHECKS PASSED (new "global Power board" block: the service loads
      offline with a 403 store, merge order / ties / live-best, empty in-server view), ui_harness PC + phone NO RUNTIME
      ERRORS. Render: side-session-notes .../power-board/power_board.png + power_board_rank73.png. Not checked in
      Studio (OWNER PUBLISH active); Studio needs Enable Studio Access to API Services for the global list.
  * 0.1.434-remake (owner, 12 Dec, PvP default + Bounty Board lane; other lanes: carry-execute on downed players,
    global Power board, untouched):
    - PvP ON by default for every player: `GameConfig.PvPOpen.Default = true`, `SaveVersion = 2`. PvPService `wants()`
      drops an old saved `settings.pvp` once when `settings.pvpV ~= SaveVersion` (existing saves start ON too), then
      the player's own choice sticks. Safe zone (Daybreak plaza), respawn protection, Origin tutorial safety
      (`TutorialService.Safe`), forced ON reasons and the 20 s ON -> OFF wait are unchanged.
    - Beaten by another player = PvP OFF (`PvPOpen.OffOnDefeat`): `PvP.OnDefeated(victim, killer)` is called from
      CombatService's open-PvP knockdown branch (next to BountyService.OnDowned) and from `PvP.OnPlayerKilled` (real
      deaths). Duels and arena fights do not count. It only records `lostTo[victim]`; `refresh` applies it once the
      victim is no longer downed (stood up, revived, executed / respawned), so the carry / execute lane's downed
      state is never cut short. Applying = `settings.pvp = false` (no 20 s wait), MarkDirty, Toast "<killer> defeated
      you. PvP is now OFF ... Switch it on again with the PvP button" (+ "still forced ON while: <reason>" when a force
      applies). Switching back on is the player's own L / HUD button.
    - Bounty Board = a wall of WANTED posters (Panels.BossBoard wantedSection -> wantedPoster): one parchment poster per
      player on the server with bounty >= `Bounties.PosterMin` (1; not own party / crew): headshot
      (GetUserThumbnailAsync, cached per userId), name, bounty, Lv + where last seen, reward, PVP OFF tag (target's
      PvPOk), cooldown "wait m:ss". Click a poster = `BountyTake` (server validates: online, not self, bounty >=
      PosterMin, not same side, no shield, no pair cooldown). One notice at a time (a new one replaces the old). The
      hunted poster: red tint, rotated HUNTING stamp, pixel skull, CANCEL (= `BountyDrop`). The wall refreshes every
      6 s while open. A notice clears on the takedown (now also when nothing is left to collect), target leaving,
      CANCEL or Expire.
    - Small posters (< MinBounty 20000): `BS.Reward` = floor(bounty x RewardShare) without the RewardMin floor, EXP x
      (bounty / MinBounty), no server-wide announce: friends cannot farm each other. Big notices pay as before.
    - Red pixel skull: `UI.PixelGlyph(parent, "skull", color, props)` (UIKit GLYPHS bitmap, Frames placed by scale,
      auto dark outline + filled holes, light top rim, PxKeep). `Controllers/BountyHunt.Target()` = smoothed target
      position + name; the skull shows on the compass strip (Readability, HuntSkull), the Sea Chart (HeldMap
      markLayer, HuntSkull + name) and above the tag over the target's head (billboard).
    - Quest arrow: Quest.lua `targetOf` falls back to `npcPos(goal.target, goal.island or step.island)` for a Talk step
      with no `at` (PB1 "Read the Bounty Board" already had at.npc = BossBoard; Origin chapter steps live in the Legends
      panel, not the tracker, so they still have no arrow). No camera glance was added.
    - Checked offline: selene 0 errors, test.luau ALL CHECKS PASSED (PvPOpen.Default / SaveVersion / OffOnDefeat,
      Bounties.PosterMin), ui_harness PC + phone NO RUNTIME ERRORS (fake BountyList wall; new shots held_map_hunt,
      hunt_skull). Renders: side-session-notes .../pvp-bounty/ (board_pc, board_phone, sea_chart_skull_pc/phone,
      skull_compass_sizes). Not checked in Studio (OWNER PUBLISH active): the toast after a real PvP knockdown, the
      headshots, the skull following a live target.
  * 0.1.435-remake (owner via the top session, 12 Dec: the Bounty Hunter's board quest must take the player to see
    the Bounty Board; every "Talk BossBoard" step, chapters included; no new quest step):
    - `Controllers/BoardGuide` (new): the open board step = UI/Quest's `State.questBoard` (set in refreshTracker when
      the main step's goal is Talk BossBoard, key "q:<step id>") or the first Origin chapter in
      `State.legends.chapters.active` whose current step (Config/OriginChapters) is Talk BossBoard (key
      "c:<chapter>:<step>", island from goal.island). The nearest BossBoard NPC on that island gets a gold
      always-on-top billboard "BOUNTY BOARD  Nm" (in PlayerGui, Adornee = the NPC). `BoardGuide.Target()` feeds a gold
      📜 compass mark (Readability; skipped when the quest mark already sits within 30 studs of it).
    - Camera glance: once per step key per session, the first time you are within `GameConfig.BoardGuide.ZoomRange`
      (110) of the board: camera Scriptable, glides (Fly 0.9 s) to Back 12 / Up 3.5 studs in front of the board
      (NPC pivot LookVector), holds 1.8 s, glides back 0.5 s, restores the camera type. Any key / click / tap skips.
      Skipped (and retried later) while the camera is already Scriptable (cutscene, training tour, boss intro).
    - The main tracker's arrow (QuestPath) still follows the main quest; a chapter step is shown by the pin + compass
      mark, not by moving the main arrow.
    - Checked offline: selene 0 errors, test.luau ALL CHECKS PASSED (GameConfig.BoardGuide), ui_harness PC + phone NO
      RUNTIME ERRORS. Not checked in Studio (OWNER PUBLISH active): the pin, the glance, the skip.
  * 0.1.436-remake (owner, 12 Dec, combat lane: hit-stun + downed + carry + execute; worktree elastic-northcutt):
    - Hit-stun = `Services/HitStunService` (GameConfig.HitStun). Every landed blow stuns: player hit by a player 0.5 s,
      by a monster 0.3 s, monster hit by a player 0.55 s (bosses, mini-bosses, sea / chain / static mobs never).
      Each chained hit lasts x Decay (0.9) while the chain is younger than Window; hit MaxChain (player 4, mob 5) =
      poise break: "BREAK FREE!" / "UNSHAKEN", free at once, Immune 2-2.5 s (no stunlock). Player: attr
      HitStunUntil + "HitStun" push -> `Controllers/CarryExecute` freezes walk / jump (hum attr HitStunned, read by
      Combat busyHands, Sprint, Parkour). Server refuses Attack / Swing / CastSkill / Dash / hold skills while stunned,
      carrying or executing (`CombatService.Busy`). A queued strike is dropped if its owner got stunned between the
      swing and the strike frame (hitLater / boxStrike via `HS.Since`; monsters: MS.Swing checks mob.flinchAt). A
      blocked hit does not stun.
    - Downed pose: the old KnockdownService ragdoll swapped Motor6Ds for BallSockets, which did nothing on these R15
      rigs (joints are AnimationConstraints), so the body just tumbled. Now `ExecuteService.PoseDowned` puts the root
      on the ground under it (raycast, characters excluded), anchors it (or welds it to a moving deck: DownedWeld) and
      plays `Downed_Idle` (kneel, head down). Attr DownedPose; stand up / revive undoes it (`ES.OnStandUp`). The
      client setRagdoll (Physics state) in init.client is unchanged.
    - Carry (V, `Carry` request): nearest downed player in Carry.Reach 8 who is in your party or a legal PvP target
      (CanFight + no safe zone). Victim massless + no-collide, PlatformStand, Weld CarryWeld on your root
      (`Executions.CarryOffsetCF`: over the right shoulder, face down), clips Carry_Hold + Carried_Limp, attrs
      Carrying / CarriedBy, revive prompt off, recovery timer paused. Walk at Carry.SpeedMult 0.72, no swings / skills /
      dash / sprint. V again = drop 3 studs ahead, back to the kneel pose. Ends by itself when either side dies,
      stands up, sits, swims or starts an execution.
    - Execute (B, `Execute` request): downed PvP target only (both PvP on, neither in a safe zone, never a party
      member), in Execute.Reach 8, on solid ground. Set by the executor's weapon (`Config/Executions` E.ByWeapon,
      WeaponInfo.TypeOf / Projectiles): Fists = straddle, 3 punches, two-hand hammer fist; Kicks = 3 side kicks to
      the face of the kneeling enemy + axe kick; Blade (Sword/Dual/Tri) = draw cut at the neck of the kneeling enemy,
      white flash, the victim slumps (no gore); Staff = overhead strike on the head; Shoot (Slingshot / any shooter)
      = point-blank shot to the face; Hammer = smash on the head of the enemy lying down; Powder = powder thrown in
      the face of the enemy lying down. Executor placed at the set's offset, welded to the victim root, paired clips
      Exec_<Set> / ExecV_<Set> start together (`Execute` FX, ReliableFX), kill on the set's `kill` time ("Executed"
      push = YOU DIED screen, PvPService.OnPlayerKilled), cleanup at `length`. A hit on the executor cancels it
      ("INTERRUPTED!", Execute.CancelOnHit). Client FX: sparks / smoke / flash + hit sound on every `hits` time, impact
      frame for the two players involved.
    - Monsters: KnockdownService.TryExecute (the 4 s telegraph) now plays a finisher too: beasts `Mon_Execute`
      (a finishing pounce) with the victim on ExecV_Staff, R15 fighters (MobFighter) the set of their weapon.
      Hitting the monster during the wind-up still cancels it (MobCancel). A carried / being-executed player cannot
      be taken by a monster.
    - Keys: Hotkeys context actions (`ctx = true`): Carry V, Execute B share their key with another action and are
      tried first; the handler returns false when nobody downed is in reach, so V still casts skill 3. Rebindable in
      Controls. Card "[V] CARRY / DROP  [B] EXECUTE" (bottom centre on PC, clickable; phone: CARRY / EXECUTE buttons
      above BLOCK) shows only while one is possible.
    - Clips (AnimClips "EXECUTIONS + CARRY + DOWNED", priority Action3 / Action4): Downed_Idle, Carry_Hold, Carried_Limp,
      Exec_* / ExecV_* x7, Mon_Execute, uploaded to Config/Animations (owner account, open_cloud_invoke). Victim
      clips have no `strike` (swing_audit treats a strike as an attack clip). Pose previews:
      `tools/export_pose.luau` specs "EXEC:<Set>@t", "CARRY@t", "CARRYV@t", "&spec" (same tile), "#x,y,z,ry".
    - Checked offline: selene 0 errors, test.luau ALL CHECKS PASSED, ui_harness PC + phone NO RUNTIME ERRORS,
      swing_audit all good, key-frame renders in the coordinator notes folder carry-execute/. Not checked in Studio
      (OWNER PUBLISH active): the stun feel in PvE / PvP, the weld offsets in motion, the monster finisher.
  * 0.1.437-remake (owner, 12 Dec, via the top session: style-trainers lane; worktree focused-haibt-eb983a):
    - Shops sell no weapons and no styles any more: the 7 `*_Plain` weapons (Street Fists, Iron Katana, Twig
      Slingshot, Deckhand Leg, Wooden Staff, Herb Pouch, Wooden Mallet) left `ItemDB.Shop`. The Mystery Blade gacha
      left the General Store: only the Loguetown sword shop sells it (role `BladeShop`, keeper "Onepine",
      `Panels.BladeShop`; server BladeLook / BladeBuy need `NearNPC "BladeShop"`). The shop is a hollow house in
      Epilogue (house ring 124 slot 5, same rng draws, `opts.blankBack`) with `Kit.BladeShopInterior`: long counter
      with the keeper behind it, a back-wall rack of sheathed katanas, a barrel of upright swords, a horned helmet over
      crossed swords, sabres on the side wall, a glass case of pistols.
    - Styles (`Config/Styles`, `Services/StyleService`): a style = the Arts of one weapon family (Brawler = Fists +
      Knuckles, Swordsman = Sword / DualSword / TriSword, Sniper, Cook, Navigator, Shipwright = hammer, Doctor).
      `p.styles[id] = true` once learned, `p.styleGifts[id]` once its trainer handed over the weapon. The lock:
      `Styles.ArtsOpen(p, classId)` in SkillSets (Arts set skills), CombatService skillLevel (cast refused with
      `Styles.LockText`) and PlayerService LearnSkill; the Skills window shows the lock line instead of Learn.
      Signature skills of special weapons (WeaponSkills) are never locked. `p.styles == nil` = everything open.
    - Start = style: the Origin weapon pick is the style you play (`Styles.ByOrigin`). Fists (`bare = true`) = bare
      Fists, no Street Fists (the starter Knuckles are taken back, held = "Fists").
    - Old saves: `Styles.Migrate` once (`p.stylesV = 1`, NOT in the template: reconcile would fill it): Brawler + the
      style of every weapon owned (gift marked) + the current Arts + every class with progress or learned skills.
    - Trainers (role `Trainer`, model attribute `Style`, OpenUI carries `style`; `Panels.Trainer`): Dawn Island =
      Mugi Strawcap (fists; straw hat, red open vest, blue shorts, sandals), Shimotsuki = Master Ironreed (the dojo:
      `Panels.SwordMaster` gained the LEARN row; role stays SwordMaster with Style = "Swordsman"), Syrup = Fibb
      Longnose (slingshot; long nose, curls, bandana, overalls, goggles), Baratie = Sanzo Curlbrow (legs; black suit,
      curly brow, toothpick, NEVER a cigarette and never the name "Black Leg"), Conomi = Nemi Tangerine (staff),
      Shells Town = Rivet Mallory (hammer, new), Loguetown = Doc Tonic (powders). Every name and line lives in
      `Styles.Trainers` (OWNER DECISION 12 Dec, relayed by the top session: trainer NPCs get NEAR-SOUND original names, like the boss rule, never the exact source names; their looks may resemble the characters; every name stays in that one table, change `name` there only). Looks:
      ModelFactory NPC_LOOK keys Trainer* + new voxelHat kinds strawhat / longnose / curlbrow / tangerine /
      carpenter / doctor / shopkeep (`MF.NPC(name, color, hat, lookKey)`, `extra.Look`).
    - Placement without moving any rng draw: Daybreak + Epilogue trainers stand on spots the layout reserved already;
      ConchBay / Honeyslope / Barracuda / Mikan trainers are added after the chests, by the spawn. WORLD_VERSION 78.
    - LearnStyle `{ style }` (Net.Handle, 1 s): style id checked against `Styles.List`, the trainer must be in reach
      (NearNPC 24). Gives the weapon once (bag full = refused), puts it in empty / bare hands, QuestService.Event
      "Style".
    - Bug fix (hotbar did not follow a Backpack weapon swap): EquipItem now swaps the hotbar slot of the same Hotbar
      category to the new weapon (old key hidden); Backpack.Place drags a bag weapon onto the slot in hand -> Hold it.
  * 0.1.438-remake (owner, 12 Dec, via the top session: style-trainers lane follow-up):
    - Martial-arts styles are FIGHTING STYLES: the Fist Style / Leg Style lines (weaponType Knuckles / Shoes: Street
      Fists, Deckhand Leg and their upgrades) never get a hotbar slot of their own; once picked at creation or learned
      they take over the basic "Fists" slot (`Hotbar.MartialEntry`: `p.martial` = uid, "" = plain bare fists by
      choice, nil = the equipped martial weapon, else the first one in the bag whose style is learned). The slot
      shows the item's name + icon; holding it equips that weapon (server Hold). They stay real weapon items in the
      Backpack (Martial Arts section), refinable like weapons; equipping one in the Bag or dragging it onto the bar
      makes it the Fists slot's style (EquipItem / SetHotbar set `p.martial`), unequipping it sets plain fists.
      "w:<martial uid>" keys in old layouts / p.held map to "Fists" (Layout, Held, Sanitize); CatOf ignores them, so
      they never count against the one-melee-one-ranged rule. A trainer's martial gift goes into the Fists slot.
    - Weapon-type styles (katana, slingshot, staff, mallet, pouch) stay normal weapon slots.
    - Checked offline: test.luau (new Hotbar martial checks) ALL CHECKS PASSED, selene 0 errors, ui_harness PC +
      phone NO RUNTIME ERRORS. Not checked in Studio.
  * 0.1.439-remake (owner, 12 Dec, via the coordinator: cutscenes v3, part 1 = Castaway):
    - Blur fix (owner's 2 screenshots looked soft): `Cutscene.Play` turns off every other enabled BlurEffect /
      DepthOfFieldEffect in Lighting for the run (UIKit's window blur `UIBlur` stayed on when an intro was replayed
      from Quests -> Memories or the Dev tab; also Menu DOF, Settings UltraDOF) and restores them after (not
      GVUnderwaterBlur); Underwater keeps its blur off while the player attribute InCutscene is set.
    - `Controllers/CutsceneSea` (new): `Wave` = a breaking wave as real water mass: per 5-stud slice opaque columns
      (deep -> mid) under glass skins, a crest, a hollow face, a 7-segment lip arc, foam tip + cap, spray emitters;
      windows rise / curl / crash, the crash in two beats (b1 the lip throws forward and plunges into the sea ahead,
      b2 the wave collapses into a rolling whitewater surge), the break peels along the length (`peel`), parts placed
      with BulkMoveTo every frame. `Rays` (light shafts under water), `Surf` (a sheet of foam running up the beach
      over a wet band, `reach` / `period`), `Wake(ship)` (bow + side spray). Cutscene props `wavewall` / `rays` /
      `surf` (an update hook per prop: `PropAnim`), ship `opt.wake`, `opt.capsize = {from, to, rollDeg, sink}`,
      `opt.fall = -1` (mast falls to port), actor `spin` keys (tumble / roll about the root), fx "wood" (splinters).
    - Score + beds: `def.music = {{f, key|false, gain, fade}}` crossfades channel cutMusic; `shot.beds = {{key, gain}}`
      on cutBed1..3 per shot; both stopped in cleanup. Sound `{f, key, vol, pitch}`. Licensed ids (Config/Sounds
      Cut*): APM scores Storm At Sea / Sad Story (Piano & Harp) / Cinematic Hopeful Gravitas Underscore; ProSoundEffects
      heavy surf, underwater, shore surf, gulls, wave crashes, thunder, wood splinter / break / creak, rope creaks,
      body + debris splashes, glugs, bubbles, gull squawk.
    - Voice: `CS.Voice = "tts"` would speak each shot's line through AudioTextToSpeech (`def.voices[who]` = voice id,
      pitch, speed); `false` (default) until the owner picks the voice source.
    - Castaway re-directed (778 frames, card 730): 1 the ship sails into frame through the storm (wake, a swell far
      behind) 2 on deck hugging the mast, the wave climbs over the far rail 3 slow-motion impact: the lip smashes the
      deck, the mast snaps to port, the water throws you over the port rail (Cut_Thrown -> Cut_Flail, tumble spin)
      4 sea-level: you plunge in the foreground, the ship rolls over and sinks behind 5 under: you roll face-up and
      drift down (Cut_DriftUp), light shafts, last air 6 close above the face: the pendant slips past, you catch it,
      black 7 dawn beach: washed up face-down (Cut_WashedUp), the surf runs over your legs, a gull hops over
      8-9 Rowan walks in + the offered hand (shifted +130 frames). Wave shared by shots 1-4 via WAVE(path) (abs, yaw
      ship + 90, rises from SL x 160 to 24, crash 194-244).
    - New clips Cut_Flail / Cut_DriftUp / Cut_WashedUp: `preview = true` (runtime KeyframeSequence) until the Studio
      slot uploads them; pose previews checked with tools/export_pose.luau + render_pose.py.
    - Checked offline: test.luau ALL CHECKS PASSED, selene 0 errors, ui_harness NO RUNTIME ERRORS, wave cross-section
      preview (PIL port of the update maths). NOT checked in Studio (OWNER PUBLISH holds the lock): frames come later.
  * 0.1.440-remake: the last Clima-Tact uploads (Studio MCP open_cloud_invoke, all Approved): Wep_SorceryClimaTact 110616396823129,
    Wep_ClimaTactPack 125292386155451 (the 0.1.399 POST that timed out left no asset of that name in an operation we could
    poll; a duplicate in the inventory is harmless), Wep_PerfectClimaTactPack 72182515771996, Wep_SorceryClimaTactPack
    135086841217644 (op 6edbb5b5). Studio check (#73, 11 Dec 21:05 UTC): all 6 load with InsertService; row shot + Yoru /
    Kitetsu / Kikoku sheathed (fur ring) / Nanashaku Jitte shot in the notes folder (0.1.440-studio-*.jpg). The Wep_Sword
    112487761329689 "Unexpected error occurred" npc-docks saw: the asset is Approved + Active, LoadAsset works in Edit, and
    the Play that followed loaded 140 models with 0 failed: a transient Roblox asset-service error, nothing to fix.
  * 0.1.441-remake: ElevenLabs audio pass, batch 1 = SFX (owner bought ElevenLabs, 12 Dec 2026; audit + credit log in the
    side-session notes elevenlabs-audio/audit.md). 53 keys re-made with eleven_text_to_sound_v3 (2 takes per prompt, 125
    generations = 273 credits of 38,278), picked by level + spectral centroid, then loudness-normalized (trim silence, 35 Hz
    highpass, treble -4 dB @6 kHz on bright keys, peak -1.5 dBFS with mean capped at -17 dB, 4 ms fade in, <=60 ms fade out,
    mono 44.1 kHz). Upload quota: the takes are packed into 4 SHEET audio assets (SheetUI 86948816066893, SheetCombat
    115965846330995, SheetWorld 111668757813226, SheetNarr 82046871953471; 0.35 s gaps) + AmbienceWind 131869805841618
    (18 s seamless crossfaded loop). A key with `sheet` + `takes` ({start, length} s) plays a random take through
    Sound.PlaybackRegion (`Audio.Play`; `sheetPitch` replaces the old `pitch`, default 1, the warm EQ is skipped; loops
    never use sheets). def.id keeps the old file = rollback (old ids in the line comments). Sources + takes:
    assets/sfx/el (Sheet*.json = take map). New keys + hooks: ExecuteFinisher (CarryExecute final strike), CarryLift /
    CarryDrop (Carry request ok), OarStroke (Rowing catch). Narr_Fruit* (10 island narrator lines from 0.25-era
    gen_voice_elevenlabs.py, never uploaded) now play from SheetNarr: FruitAlert uses Audio.Has. ShotHit kept (both new
    takes were weak); BlkSwap = the BlkDrop take at 1.12. Uploads were Active with moderation Reviewing at push time.
    Checked offline: test.luau ALL CHECKS PASSED, selene 0 errors on touched files. NOT listened to in Studio yet.
  * 0.1.442-remake (owner, 12 Dec, via the coordinator: cutscenes v3, part 2 = Marine Cadet):
    - One flag: shot 1 `hide = { {at, r = 4}, { flags = true } }`. The new `flags` mode hides every flag of the
      cutscene's island till the end: cloths (IslandFlag-tagged or Fabric 5:3.2 thin parts), plus their pole (a tall
      thin part on the cloth's inner edge) and finial (above the cloth top). It never hides ground blocks. The
      academy pole is hidden and rebuilt as a prop at the same spot (at {0,0,0}).
    - Same flag in the world: Build.flagpole / Build.flag now copy World/Kit.Flag x WorldScale 1.5: a 0.75 white
      metal post, a 1.35 gold ball, a 7.5 x 4.8 x 0.15 Marine-blue (3c6edc) cloth with the MarineFlag emblem. The
      top reaches 26.7, like the academy flag. FlagDress now tags every plain Marine-blue (60, 110, 220) Kit.Flag
      cloth in the world with Emblem MarineFlag, so the Navy flags at Bastion (academy, drill yard, HQ, headland)
      fly the anchor + star of the cutscene. This runs at server start: no WORLD_VERSION bump.
    - The hoisted flag sways and lifts on the breeze (a PropAnim hook on the cloth).
    - Score: Bugle Call 1 - Morning at dawn, then Military March from the drill (frame 96), then Comedic Chase at
      the gull theft (352). All APM.
    - Beds + SFX: shore, gulls, flag flapping, rope pulley while hoisting, envelope slam on the stamp, paper
      flutter, wing flaps / burst. All ProSoundEffects, listed in Config/Sounds.
    - Voice entries for Halyard and the Cadets in def.voices (used only when CS.Voice = "tts").
    - Checked offline: test.luau ALL CHECKS PASSED, selene 0 errors. NOT checked in Studio.
  * 0.1.443-remake (owner, 12 Dec, via the coordinator: cutscenes v3, part 3 = Bounty Hunter):
    - Rowing: a rowboat prop with `oars = "<actor id>"` gets its oars driven by that rower's hands every frame
      (`rowOars`). Each oar runs from the hand through its lock; the blade sweeps out 3.4 studs beyond. A cycle of
      `oarPeriod` frames (Cut_Row = 24): the drive buries the blade square, the recovery lifts and feathers it flat.
      Each catch bursts a splash and plays CutOarStroke / CutOarStroke2; each release leaves a few drips. Prop
      `surge = {period, amp, pitch, phase}` makes the boat run on in pulses (fastest mid-drive) and nose up on the pull.
    - Head sack (Roblox-safe): Build.headsack = a coarse sack tied with rope, one round head-sized bulge, no gore.
      It hangs from the hero's fist while walking into the market (shot 2), thumps onto Old Gaff's table (shot 4,
      CutSackThud, the coins jump) and lies there on its side (shot 5).
    - Wanted poster: posterGui is redone as aged paper (yellowed edges via UIGradient, a printed border, stains, a
      torn corner, a nail), WANTED / DEAD OR ALIVE, a framed portrait, the name, BOUNTY + sum + DOUBLOONS.
      `opt.target` = a monster id: the portrait is its real model (UI.MonsterModel, the boss kit when loaded) in a
      sepia ViewportFrame, head and shoulders, named from Config/Monsters. Target = BanditChief ("Bandit Chief
      Ragmaw", Lv10 boss on Daybreak, has a model kit), 8,000: on the board (shot 3), nailed up fresh (shot 6), and
      carried off (shot 7).
    - Paper that moves like paper: posters are PAPER_N = 5 strips hinged under a root at the top edge, each drawing
      its slice of the same canvas. They lie flat while still; moving, they bend back and a ripple runs down the
      sheet, more with speed (anchored props: strips placed from the root; held: Weld GVPaperWeld per strip, C0
      written each frame; the hold code welds only the root to the hand and runs held PropAnims via s.heldAnims).
    - Score Bounty Hunter (APM). Beds: cave drips, rowboat laps, outdoor market walla, shore. SFX: hammer on nail,
      paper tear, sack thud, coins, footsteps (ProSoundEffects).
    - Checked offline: test.luau ALL CHECKS PASSED, selene 0 errors, ui_harness NO RUNTIME ERRORS. NOT checked in
      Studio (oar geometry and the paper bend need a look in the frame strips).
  * 0.1.444-remake (Studio check #74 of pets v3, 12 Dec): models, hinges, Duck looks, naming all OK in Play;
    two fixes. (1) Tint: a textured MeshPart draws its transparent texels BLACK and ignores `.Color` (checked: Color
    red on a textured part stays black, TextureID "" turns it red). So the `_s<n>` shade-overlay plan failed: every pet
    was near-black. `AssetService.normalize` now clears TextureID on every Slot part (flat palette colour; slot-0 parts
    keep their texture). Never rely on MeshPart.Color showing through a transparent texture again. If per-voxel shade
    is wanted back: split each slot into per-shade meshes (client Color = palette x k), not alpha. (2) Rename fee:
    clearing a name was free and naming an unnamed pet was free, so clear-then-name skipped Pets.RenameCost;
    `pet.renamed` (saved) now stays set once a pet has had a name. Shots: notes folder pets-v3-74/.
    Studio MCP screen_capture timed out mid-check (viewport rendering fine): a computer-use window screenshot works.
  * 0.1.445-remake (owner, 12 Dec, via the coordinator: cutscenes v3, part 4 = Outlaw):
    - Shot 1: the Navy prison ship now SAILS INTO FRAME. It moves along its own heading (face 40,160) from 140 studs
      back, linear, with a white wake (MARINE_SHIP has wake = 1). The lens is side-on to the course and pans with the
      ship from (-10,8,-30) to the ship. The flat `wave` prop is gone (the owner rejected flat water effects in the
      Castaway notes).
    - The hero's own WANTED poster (shot 7): posterGui `target = "hero"` photographs a still copy of the local
      character (portraitModel: Archivable clone, scripts and sounds stripped) in sepia, named with the player's
      DisplayName; Navy seal, 5,000. It uses the 0.1.443 paper strips, so it bends when torn off and carried.
    - Score: CutMusicStorm in the prison ship (0..336), then CutMusicOutlaws (APM "Outlaws") from the wreck on.
      Beds: CutBedRain (Rain Heavy 1) and CutBedStormSurf, played low through the hull in the hold. SFX: chain
      rattle, keys jingle, jail cell door, hull groan, wood splinter on the reef hit, paper tear and flutter, paper
      crumple (ProSoundEffects). Voices: Marine Jailer + Rattle Jack entries (used once Cutscenes.Voice is set).
    - Checked offline: test.luau ALL CHECKS PASSED, selene 0 errors, ui_harness NO RUNTIME ERRORS. Not checked in
      Studio yet.
  * 0.1.446-remake: ElevenLabs audio pass, batch 2 = music + voices (audit + credit log: side-session notes
    elevenlabs-audio/audit.md). Music: 10 original instrumental themes (eleven_music_v2_5, 90 s, 675 credits each) cut to
    87 s seamless loops (3 s equal-power crossfade of the tail into the head), -15.5 LUFS, uploaded as .ogg
    (assets/music). New keys MusicDawn / MusicTownHarbor / MusicTownOrchard / MusicFort / MusicHollow / MusicStorm /
    MusicDoldrums / MusicDungeon; MusicIsland (was the synth 90901813437721) and MusicBoss (was LIC 139997523791273)
    get new ids. Sailing.updateAudio: boss > dungeon (workspace Model Dungeon_* within 80 studs, keeps its theme
    through fights) > combat > sea (storm when Atmos.StormLevel() > 0.45, Doldrums in zone CalmBelt, else MusicSea) >
    island (night = MusicNight; day = ISLAND_MUSIC[island id] else MusicIsland). Every new track goes through
    Audio.Pick, so a missing id falls back to the old one. MusicJazz (owner) unchanged on the title + creator.
    Voices (eleven_v3, voices from creative_list_voices, cast list in Sounds.lua): the 7 style trainers say their
    Config/Styles greet line when their window opens and the style is not learned (Panels.Trainer / SwordMaster);
    6 captain bosses (AxeCaptain, CaptainConfetti, SilentClaw, ArmadaAdmiral, SawtoothOverlord, MistCommodore) speak
    an intro line in BossIntro instead of the roar (music waits 3.5 s). All in one sheet SheetVoice 128471871791799.
    Not voiced yet: shopkeepers, Marines, PeerlessHawk (his lines are server bubbles), cutscene lines (s7 used
    Creator Store audio). Credits so far: 273 SFX + 6,750 music + ~1,320 voice = ~8,350 of 38,278.
    Checked offline: test.luau, selene. NOT listened to in Studio yet (studio-lock #102).
  * 0.1.447-remake (owner, 12 Dec, via the coordinator: cutscenes v3, part 5 = Relic Seeker; this finishes all 5 Origins):
    - Shot 1: two flying gulls (flap, linear paths) cross the wide dusk shot, so it never reads as a still frame.
    - Shot 4: all three Navy silhouettes walk past the window (Loco_Walk at 0.95 / 1 / 1.05, staggered by about 3
      studs). Before this, sh2 and sh3 stood idle.
    - Score: CutMusicMystery (APM "Cave Of Ancient Secrets", underscore) for the study. It cuts to silence at 240
      (the candles go out, only CutBedCrickets is left). CutMusicChase plays for the raid (288), CutMusicDawn when
      Quill gives the notebook (480).
    - SFX (ProSoundEffects): pen scribble while Cut_Write plays, page turn, candles blown out, glass break, door
      kick, books falling (2 takes), a paper bundle hitting the floor, running yells; footsteps on the hill and the run.
    - Voice entries: Professor Quill (voice "1", pitch 0.85) and Navy Officer (voice "2"). Per the coordinator, the
      ElevenLabs lane reads every cutscene `voices` + line, generates and uploads them, and turns CS.Voice on.
      This lane does not touch CS.Voice.
    - Checked offline: test.luau ALL CHECKS PASSED, selene 0 errors, ui_harness NO RUNTIME ERRORS. Not checked in
      Studio.
  * 0.1.448-remake (Studio recheck #74b of 0.1.444 on 0.1.446: PASS, pets show their rolled colours, clear-then-name
    charged 2,000): clearing a name now also sets `pet.renamed`, so pets named before 0.1.444 (no flag) do not get one
    free rename after a clear.
  * 0.1.449-remake (secret-hawk lane, Studio check #77): Hawk Eye showed up as a plain VoxelChar fighter.
    ModelFactory warned "boss kit Boss_PeerlessHawk not used: kit has no K_ meshes". Cause: the Roblox GLB import names
    each MeshPart after the glTF MESH name, not the node name. voxel_hawk.py kit_export renamed only the objects
    (nodes), so the 0.1.417 upload (82212525449463) kept "LeftHand_Hand"-style names. Fix: kit_export also sets
    o.data.name = o.name. The GLB mesh names were patched to match (same bytes otherwise) and re-uploaded as
    103077779636464 (Approved; LoadAsset shows the K_ parts). Renaming the live kit in Studio proved BossKit then
    dresses him right. ANY new kit exporter: name the mesh datablocks K_<Limb>__<Layer> too (voxel_bosses.py already does).
    Dev: Admin "secretboss" "hurt:<share>" (Dev tab "HP to phase 2" 0.55 / "HP to phase 3" 0.2 / "Finish him" 0) brings
    the live duel boss to that HP share through MonsterService.Damage as the challenger, so onDamage phases and the win
    run as in a fight (it skips the parry guard). Status reads "seen never" / "last visit on this server none yet"
    instead of huge numbers. #77 itself passed for spot, summon, intro, name and his moves (Pendant Knife, Too Slow).
    A Lv70 test char with a Flame Body passive took 0 damage (Logia dodge), so his hits are fine.
  * 0.1.450-remake: ElevenLabs pass 3 = owner music brief (12 Dec: classic anime pirate-adventure feel, violin + piano,
    pirate spirit; prompts in plain musical terms, never a song / show / composer name, every melody original) + cutscene
    voices. 16 tracks (eleven_music_v2_5, 90 s, 675 credits each): main theme, open-sea sailing theme (generated with the
    main theme as its audio reference so the melody returns), boss approach march, boss anthem, battle, awakening drums,
    boss phase-2 comeback, sad piano, home (Dawn), coastal village, ruins, tavern shanty, feast brass, rustic woodwinds,
    comedy, saloon piano. Mastering spec from the owner (applies to every new file): music -16 LUFS, voice -16 LUFS,
    true peak <= -1 dBTP (we use -1.5), silence trimmed, short fades, clean loop points, 30-40 Hz highpass, harsh 2-5 kHz
    tamed; music loops = 87 s with the last 3 s crossfaded into the head. Sailing.updateAudio: boss -> MusicBossRage
    under 50% HP (State.bossBar), fights -> MusicAwaken while Gear3Until runs, tavern NPC (Role Tavern) within 34 studs
    -> MusicTavern, InkwellIsle -> MusicRuins. Replaced ids keep the old ones in comments (MusicSea was APM 1836603880,
    MusicBattle 98662458200229). Not placed yet: MusicMain, MusicBossIntro, MusicSad, MusicFeast, MusicComedy.
    Cutscenes: CS.Voice = true; Controllers/Cutscene.speak plays Config/Sounds S.CutLines[exact line text] (ElevenLabs,
    one SheetVoice with the trainer + boss lines, all re-mastered to -16 LUFS), else Roblox TTS with def.voices. The
    narrator (Don) reads the Origin tagline when the title card shows. A rewritten line loses its take until it is
    voiced again. Relic Seeker lines (Quill = Biz Professor H., Navy Officer = Jacob L., narrator) are generated and
    mastered (assets/sfx/el/takes) but not in the uploaded sheet yet (Studio was in Play): TTS until the next sheet. 25 s preview mp3s for the owner: side-session notes elevenlabs-audio/music. Checked offline only.

  * 0.1.451-remake (Studio check #78 of 0.1.423): inside the letterbox every ScreenGui was off and all came back after
    (before == after), except GVMorale (Controllers/SeaMorale), which sets Enabled again while sailing: BossIntro now
    re-runs hideAll() each RenderStepped until showHud().
  * 0.1.452-remake: ElevenLabs pass 4 = re-master of every own SFX file + Voice slider + the 5 unplaced tracks.
    Mastering (owner spec 12 Dec; ffmpeg, scratch master.js): mono 44.1k, 35 Hz highpass, -2.5 dB at 3.5 kHz when the
    spectral centroid is over 3 kHz (51 takes), linear gain to SFX -14 / UI -18 / voice -16 LUFS (clicks too short to
    gate: peak to -3 dBFS), limiter, a second pass that scales any take still over -1.2 dBTP, 4 ms / 30 ms fades.
    124 takes re-packed: SheetUI / SheetCombat / SheetWorld / SheetNarr re-uploaded (old ids in comments) and the 25
    older single files (ElevenLabs v0.25.6 + synth chimes: Coin, Pickup, UIClick..., Rarity*, Reward*) moved to the new
    SheetMisc (their `pitch` kept as `sheetPitch`). Volumes are compensated (new = old x 10^((old LUFS - new LUFS)/20),
    block at the end of Config/Sounds) so the in-game mix the owner tuned does not move. Masters kept in
    assets/sfx/el/master, ElevenLabs takes stay in assets/sfx/el/takes. Licensed ProSoundEffects recordings (steps by
    ground, ambience beds, cutscene Cut* sounds) were already clean real recordings and are left as they are.
    Voice SoundGroup: Audio groups UI/SFX/Music/Ambience/Voice; Voice_*, VoiceBoss_*, CutV_*, CutN_*, Narr_* and the
    SheetVoice / SheetNarr files use it; Settings key `voice` (default 1, slider "Voices"); cutscene TTS volume x
    Audio.GroupVolume("Voice"). PlayerService SaveClientSettings now keeps up to 32 keys (21 in use).
    Music: Sailing.updateAudio = boss cine -> MusicBossIntro (State.bossIntroMarch, set by BossIntro for its 6 s and
    cleared right before the roar / voiced line, so the roar still lands in silence); dead or Downed -> MusicSad;
    State.feastWin (boss killed, BossIntro, 45 s) -> MusicFeast over the lingering boss track; State.feastUntil (own
    LevelUp FX within 8 studs, 20 s) -> MusicFeast under fights. Cutscene title card -> MusicMain on cutMusic
    (def.cardTheme = false opts out). MarineCadet comic gull chase -> MusicComedy (was CutMusicChase).
    Relic Seeker voiced: CutV_Quill1 / CutV_Quill2 / CutV_NavyOfficer / CutN_RelicSeeker in SheetVoice 133785827664982.
    All 6 uploads Active, moderation Reviewing at upload. No new ElevenLabs credits (offline mastering). Not heard in Studio.
  * 0.1.453-remake (Studio check #80 of 0.1.431 crew sailors, 4 test sailors added with Admin loyalty "json:{record}"
    and dismissed after): R15 rigs (CrewRig, anchored root, server Animator replicates), blue CrewBar under every name,
    one weapon per job (Gunner Slingshot + SlingBag, Carpenter Mallet = Hammer, Cook Cleaver = Sword + scabbard, Rower
    Oar Staff = StormBaton), drawn in a fight and holstered after; run loop weight follows speed; Dash FX on a 45-stud
    jump; CrewCommand attack -> stances + Sling_Shoot / Hammer_Smash / Sword_Thrust / Baton_Smash1, Hurt, CrewShot,
    skill Slam; no errors. Fix: Parkour_Climb played on every 2-stud ground step (8x in 16 s): it now needs a rise
    above Recruits.Fight.ClimbAt = 2.4 (players auto-step up to GameConfig StepMax 2.3). Not checked: KO pose, deck
    figure bars. Shots: side-session notes crew-npc-v2/0.1.431-studio-*.jpg.
  * 0.1.454-remake (Studio check #81 of tutorial v2 = 0.1.432, fresh Marine Cadet on 0.1.451): all 7 items pass
    (training before any Talk step, ticks + red X on a missed parry, 16x16 wall pops with camera + shadow climb, wooden
    sparring figure swings Mon_Attack and a parry clears step 6, every ProximityPrompt on T (226), NPC tour to the Tavern
    Keeper). Fix: "Look" ticked by itself when the camera snapped back after the intro cutscene. TutorialHints now counts
    a turn only with a Custom camera, under 0.35 rad per frame, and within 0.3 s of turn input (right-drag / shift-lock
    mouse, touch drag, right stick); zoom also needs a Custom camera. Minor, left: the step-7 teacher dialog overlaps the
    tour. Test tip: a client PivotTo is pulled back by MoveGuard, teleport from the Server datamodel. Shots: side-session
    notes tutorial-v2/studio_*.jpg.
  * 0.1.455-remake (coordinator, after Studio check of 0.1.430): `UI.TabBar` tabs take an optional 5th field, a label
    Color3: used as is on the open (light, primary) tab, lerped 35% to white on the closed dark ones (t[4] is still
    unused). The Echo Conch's "Black Market" fallback tab passes dark red (165, 22, 22), so it reads red on the light
    button (it showed black before). World map opening by itself in a fight (seen once in the 0.1.430 check): no
    automatic path found. HeldMap opens only via `Combat.Hold("SeaChart")` (hotbar key Slot2 / a click or tap on the
    HUD slot, `Combat.PressSlot`) or `CastSkill` of the HeldMap skill, which Auto Battle skips (Combat ~1027) and which is
    in no held set's skill row; the Backpack never "uses" a tool when placing it; M = MenuHub; no gamepad selection
    (GuiService.SelectedObject) is used anywhere. Taken as a stray input during the test; nothing changed.
  * 0.1.456-remake (owner: "a Loading Screen that loads the characters, scenes and cutscenes, then PRESS ANY KEY,
    then the character slots"; refs watched with /watch: a logo forming over a live backdrop, a small blinking prompt
    under it, a cut to black, then the slot list; their art / logos / music not used). New `ReplicatedFirst`
    (default.project.json -> src/first): `Loading.client.lua` runs `LoadingScreen.Run()` on the client's first frame
    (RemoveDefaultLoadingScreen). The module cannot require UIKit (nothing else has replicated yet), so it draws its
    own Cube-World pixel look from plain Instances: banded night sky, twinkling stars, a round pixel moon, drifting
    pixel clouds, three scrolling pixel wave bands (columns on a sine, 4 px steps) and a bobbing sloop (`sprite` =
    run-length pixel rows), the text logo (LARPTALES / VOXEL SEAS + saga line) fading in, and a cube-frame panel:
    stage line, percent, 32-segment bar, rotating original tips / lore (TIPS, every 4.5 s). Root has PxKeep (PixelUI
    would refit the texts). Progress is real: weighted STAGES, each with a time cap (never blocks): game:IsLoaded,
    ReplicatedStorage.Shared (+ GameConfig version), PreloadAsync of ReplicatedStorage.Assets (models), every
    Config/Animations Cut_* clip, Config/Sounds Cut* / Music* / Blk* sounds, Config/Icons + Textures images, and the
    scenery within 360 studs of the title pier (RequestStreamAroundAsync when streaming, then its meshes / decals /
    textures). The bar eases toward the real value and never goes back. When everything is in: PRESS ANY KEY (TAP TO
    START on touch, PRESS ANY BUTTON on a pad; keys, clicks, taps, pad buttons count, sticks do not), slow blink +
    bob, white corner brackets. Once the essentials (game + Shared) are in, a key / tap skips the rest (PRESS ANY KEY
    TO SKIP, for returning players); a fast load goes straight to the prompt. The press: BlkClick blip, a diagonal
    16x9 block wipe to black, attr Done on the ScreenGui GVLoading (MenuKeep: the menu does not hide it) + player
    attr GVLoadingDone, the blocks fade away. UI/Menu.Open: while GVLoading is up the main theme (MusicMain) plays
    under it; on Done the menu opens straight on the CHARACTERS slot screen out of black (0.9 s) and the jazz takes
    over; a Menu.Open after the hand-over still starts on the slots once; MENU button returns go to the title as
    before. UI harness snapshots loading + loading_press (PC + phone). Checked offline: harness PC + phone NO
    RUNTIME ERRORS, test.luau, selene 0 errors, renders. Not checked in Studio yet (queued in studio-lock.md): real
    load times, PreloadAsync progress, the wipe -> slots hand-over, music.
    Same version (owner addition): the CHARACTERS slot cards are TextButtons now (Menu pixelFrame takes a class; its
    edge stroke is named SlotRim): the picked slot (`current`) gets the Bag selection frame through UI.SlotSelect
    (white corner brackets + white rim; off = the 3 px pixel edge again) and every card the Bag hover jump through
    UI.Tactile; a click on a card picks that slot (stage preview + title line follow). No new style drawn.
  * 0.1.457-remake (style-trainers lane, Studio check of 0.1.437/0.1.438 on 0.1.454, TempSaves): PASS on the server side:
    the style pick screen (CHOOSE YOUR STYLE), a Fists start = bare Fists (one FISTS slot, no Street Fists, no Knuckles),
    all 8 NPCs at their spots (6 Trainers with Style, Onepine BladeShop in Loguetown, Master Ironreed SwordMaster at the
    Whetstone dojo), General Store 23 items with no weapon and no Mystery Blade, Onepine sells it (250, LOOK),
    LearnStyle only near the right trainer ("Talk to the Leg Style trainer" elsewhere), Street Fists given once +
    equipped + p.martial set + hotbar stays [Fists, ...] (no extra slot), Knuckles_Plain / Shoes_Plain still
    refinable, a locked Arts skill refused ("Learn the Sword Style from Master Ironreed (Shimotsuki Village)"), a Bag
    swap Sword -> Hammer takes the same melee slot (the old one is hidden), a Slingshot shows in its own slot.
    Bug found + fixed: the client profile whitelist (PlayerService push `full`) never carried `styles` / `styleGifts` /
    `martial`, so the client saw every style as learned: the Trainer panel showed only the done line (no LEARN / TAKE
    button), Skills showed locked Arts as open, and the Fists slot kept the first martial weapon (Street Fists icon
    after learning Leg Style + equipping Deckhand Leg). Now pushed. Also: EquipItem refuses a martial weapon whose style
    is not learned (Styles.LockText, e.g. Deckhand Leg before Baratie); before, it set p.martial and the Fists slot
    silently fell back to Street Fists. Shots: notes folder style-trainers/studio_*.jpg. Notes: the tutorial moves the
    player between steps (teleport first, then request at once); Auto Battle switches the held weapon by itself.
    The Mystery Blade card icon is the old General Store one (a hand emoji fallback for id MysteryBlade), not changed.
  * 0.1.458-remake (carry-execute lane, Studio check #100 of 0.1.436 on 0.1.456, TempSaves): PASS on one client:
    hit-stun from a DockRat chains 0.30 -> 0.27 -> 0.24 -> 0.22 s, then HitStunUntil clears (poise break, no stunlock);
    a lethal monster hit downs the player (Downed + DownedPose, root anchored on the ground, DOWNED screen says "A monster
    is about to EXECUTE you!"), the beast Mon_Execute finisher kills at ~4 s and the player respawns. Test tip: a fresh
    character carries attr TutorialSafe (HP held at 1), clear it on the server first. Per-weapon pairs (Fists / Kicks /
    Blade / Staff / Shoot / Hammer / Powder) checked with two still avatar clones posed by the uploaded clips at
    Executions.OffsetCF: every pair meets (no gap, no clipping through the floor). Real 2-player V / B over the network
    not run (Studio MCP drives one client); ExecuteService only targets Players.
    Fix: the carried body lay flat at shoulder height with its arms sticking out straight behind. Carried_Limp arms
    now 130 / 135 (hang toward the ground), legs 84 / 80 with knees -22 / -18, Executions.Carry.at 1.05, 2.5, 1.0
    (hips on the shoulder, head down the back, feet in front). Re-uploaded Carried_Limp = 86613608186878 (Studio MCP
    open_cloud_invoke). Shots: notes folder carry-execute/studio_*.jpg.
  * 0.1.459-remake (quest guide lane, owner: "the yellow dots lead the wrong way; the mark must go to the exact
    position, and the quest arrow too"; screenshot: sailing a Dinghy, the dot line on the water off to one side):
    Cause: the sea dots (Controllers/Readability updateNav, navDots) never read the quest. They ran to the NEXT ISLAND
    ON THE ROUTE (nextIsland: first locked island / the Origin home -> Daybreak), at its edge + 60 toward the ship, so
    any quest on another island (or back on the one you left) was led the wrong way. They also sat at a fixed Y 0.45
    and sank into the 3-stud wave crests. Fix: `seaGoal(from)` = with a quest objective, the island it lies on
    (State.questIsland from Quest.lua, checked against the island radius + 40; else SeaZones.NearestIsland of the
    spot) -> that island's Dock-tagged marker nearest the ship, aimed at its LaunchCf (the water spot ships launch
    from / land at), kept until another dock is 30% nearer; no dock = island edge + 60; objective out at sea = the
    spot itself. Label "📜 <island> • N m". No objective = the old next-island line. Dots ride
    SeaLevel + Waves.Height + 0.45 (same as Wake).
    UI/Quest.lua: targetOf also returns the NPC / training-prop model; applyTarget sets State.questTarget, questModel,
    questIsland; the objective is re-checked every second (a far NPC that was not loaded yet gave nil before; a
    "Sail to" dock was picked once from where you stood), except on Kill steps (QuestPath's monster lock) and when
    someone else moved questTarget (hunt Guide Me).
    QuestPath: the pin floats 2.5 over the objective model's bounding-box top (NPC head), not over a ground ray; the
    ground ray now skips non-colliding decor and EnvProp trees (it hit canopies), and the pin never goes under the
    sea surface. The on-foot arrow logic is unchanged (still hidden while seated: the dots lead at sea).
    Checked: build (ALL CHECKS PASSED), UI harness (no runtime errors), selene 0 errors. Not checked in Studio yet
    (queued in studio-lock.md).
  * 0.1.460-remake (cutscenes v3, Studio slot #101): the 3 new Castaway clips are uploaded as the owner's Animation
    assets through open_cloud_invoke, all Approved / Active: Cut_Flail 83255836832883, Cut_DriftUp 79921291643645,
    Cut_WashedUp 85381146689823 (Config/Animations). `preview` is dropped in AnimClips. The CutsceneScrub frame strips and the
    blur / flag / oars / paper / voice checks were NOT run: Studio reloaded the place mid-Play and the owner paused every
    Studio test at 23:38 UTC ("I will test myself"). They stay on the owner's list.
  * 0.1.461-remake (owner, loading screen v2: "replace the night sea"; refs: a detailed pixel style with halftone dots
    + a ship deck sailing to an island at golden hour, no character): `src/first/LoadingScreen` redrawn. Scene = 4
    pixel layers painted with the ElevenLabs image tool (bytedance-seedream-5.5, one take each, our own prompts, flow
    "LarpTales loading screen v2": a sky/island/sea painting without a ship + the deck / rail / mast / rigging on a
    transparent background) and cut by `tools/gen_loading_layers.py` (1/4 size BOX onto a 680 x 384 grid, median-cut
    palette without dither, island cut out by colour + biggest blob + hole fill, sky hole filled per row):
    assets/ui/ls_sky / ls_sea / ls_island / ls_deck (ids in LoadingScreen.IMAGES + assets/ui/uploaded.json, uploaded
    with Studio MCP open_cloud_invoke), drawn with ResampleMode Pixelated in a 16:9 frame that covers the screen
    (+5% overscan). Motion: the deck rolls (~1.1 deg) + pitches + bobs, the world shifts the other way a little;
    the sea is 9 strips of the sea image (ImageRect) that sway sideways, near rows more; 46 glitter squares flash on
    the sun path and ride their strip; 4 ray frames + a core pulse over the painted sun star, 9 twinkles; foam
    squares spray from the bow. Loading UI = only a spinner (12 blocks on a dark disc, a gold head with a fading
    tail, bottom right): the tips, stage line, percent and bar are gone (SetProgress just remembers the value). When
    the stages end the title plays in front (LoadingScreen.TITLE times): LARPTALES drops from above and slams
    (squash spring, 0.35 s screen shake, sand dust puff), VOXEL SEAS slams at 0.7 s, the ship's wheel drops in
    spinning at 1.4 s and settles with a wobble, at 2.4 s a dust gust sweeps left to right and reveals the saga line
    (clip frame), PRESS ANY KEY / TAP TO START / PRESS ANY BUTTON fades in at 3.5 s and blinks. A key during the
    title jumps to its end; the next key hands over (wipe -> CHARACTERS slots, as 0.1.456). Logo pieces = the menu
    logo cut apart (`tools/gen_logo.py --parts`: logo_top / logo_bottom / logo_wheel / logo_saga, rects in
    LoadingScreen.LOGO), so title and menu match. Sound beats from Config/Sounds, no new uploads: HammerThud +
    FinisherBoom per slam, Whoosh for the wheel, WindGust for the dust, AmbienceSea loop under the scene (all
    preloaded in the sounds stage, TITLE_SOUNDS). `GameConfig.SagaName` = "East Blue Saga" (owner's words; was
    "Azure East Saga", display only); the menu LogoImage was re-rendered with that saga line (132601121867761, was
    133908417032160): rollback = those two lines. ui_render.luau reads assets/logo ids + draws images pixelated; the
    UI harness snapshots `loading` + `lstitle_1..10` (title frame strip). Checked offline only (harness PC + phone,
    test.luau, selene, renders + a frame strip in the notes); not checked in Studio yet (queued, item 102).
  * 0.1.462-remake (owner: jazz from the start until the character is made; the sea all around, not in the middle,
    silent inland, louder near the water). Jazz: src/first/LoadingScreen.Run starts SoundService.GVMenuJazz (id written
    there, keep = Sounds.MusicJazz; volume = 0.24 x menu gain 0.6 x default Music slider 0.6) on its first frame,
    before Config/Sounds replicates; Controllers/Audio loop() adopts that playing Sound for the music channel when
    MusicJazz is asked for (renamed MenuJazzAdopted, put in the Music SoundGroup), so it never restarts; UI/Menu asks
    for MusicJazz under PRESS ANY KEY too (was MusicMain; MusicMain stays on the Origin title cards). Menu close
    (Play / creation done) fades it as before. Not adopted 20 s after the hand-over (TitleMenu off) = destroyed.
    Sea: AmbienceSea = a new ElevenLabs wide-stereo sea bed (assets/sfx/AmbienceSeaWide.ogg, phase corr. ~0.1,
    -18 LUFS, 28.5 s crossfaded loop, 107869131457780; was ProSoundEffects 9112737677 on 4 positional copies) with
    `flat = true` (Audio: one 2D Sound, no SPOTS). Sailing.updateSeaBed (4 Hz) drives channel "seaBed" through the new
    Audio.LoopGain (eases volume, never restarts): open sea (beyond the nearest island's radius + 15) = full; on an
    island, rings of downward rays (0 / 12 / 24 / 38 / 55 studs, 8 each, Include World / Handmade / VoxelTerrainTest;
    a miss or a hit under y 1.5 = water) give the distance to water, plus half the height over y 4; smoothstep from
    8 to 55 studs = full to silent, eased per sample. ambience / ambience2 no longer carry the sea (island: birds or
    crickets; sea: wind). Underwater keeps its own loop (the sea bed is muffled with the rest). 100 credits (2 SFX takes).
    Checked offline only (owner tests).
  * 0.1.463-remake (owner: "bring the old sea sound back"): AmbienceSea is the ProSoundEffects 9112737677 file again,
    still `flat` (one 2D Sound) and still faded by Sailing.updateSeaBed (distance to water, silent ~55 studs inland).
    Volume 0.55 matches the old mix (4 positional copies at 0.5 x 0.55, summing to about twice one copy). The 0.1.462
    ElevenLabs wide bed 107869131457780 stays as the commented alternative. No credits. Not heard in Studio.
  * 0.1.464-remake (carry-execute lane, owner 12 Dec: "when knocked down you get up with will power: one press of T is
    enough, but there is a countdown so the player picks the moment to get up"): KnockdownService no longer stands a
    downed player up by itself (the HP creep to StandAt is gone) and the one-try WILL POWER chance roll is gone.
    Downed = a Knockdown.Seconds 20 countdown on the server (character attribute DownedLeft, ticks every 0.25 s,
    paused while CarriedBy / BeingExecuted). After Knockdown.Lock 1.5 s (dazed) the request `GetUp` (KD.GetUpBlock:
    dazed / carried / executed refuse it) stands them up at once with KD.GetUpHp = GetUpHp 0.2 + 0.002 per WIL (max
    0.5) of max HP, "WILL POWER!" pop, and player attr Invulnerable for IFrames 1.2 s (GetUpAt stamp so a later
    Invulnerable source is not cleared). Countdown out = Knockdown.OnTimeout "die" (BLED OUT, VeteranService credit
    like GIVE UP) or "stand" (the old auto get-up). A monster execute still wins once its kill animation has started
    (BeingExecuted); during the wind-up before that, getting up cancels it (MobCancel, KD.IsDowned false).
    Client (init.client showDowned): countdown bar + "Press GET UP [T] when the moment is right. You bleed out in Ns",
    GET UP button (tap on phones, key cap [T] / [Y] on a gamepad, DAZED... during the lock) next to GIVE UP; T and
    ButtonY call it. Interact: no ProximityPrompt while downed (ProximityPromptService.Enabled off, like seated), and
    your own RevivePrompt is always hidden locally (allies still hold it to revive). Not checked in Studio (owner
    tests); the UI harness does not load init.client, so no render of the DOWNED screen.
  * 0.1.465-remake (owner, on 0.1.463: "ใน Black Market ต่อให้ Pirates Hated หรือใคร Hated ก็ตามก็จะยังซื้อได้อยู่"): the
    Black Market never refuses on standing. `Config/FactionShops` BlackMarket `open = true` + new `S.Mult(shopId, tier)`:
    an open shop prices Hated (-2) like Hostile (TierMult[-1], +25%), so `S.Unit` never returns nil there. That covers
    every seller of its stock: the Rumhold stall (InventoryService FactionBuy), the conch SHOP fallback (+35%, BlackExtra)
    and the Haven tab (+15%), both through EchoConchService.HavenUnit. Removed: the client line "The Black Market won't
    deal with you either (Pirates: Hated)" (EchoConch renderHaven) and the server refusal text in EC.BuyHaven (now only
    "doesn't carry that"); WorldBuilder talkTo no longer turns a Pirates-Hated player away from the BlackMarket NPC
    (FACTION_ROLES = Fence + Commissary). Panels.FactionShop's tier toast uses FactionShops.Mult. Kept: one Haven /
    fallback order per 60 s, not right after a hit, not in a Marine harbor; the Navy Commissary and the Fence (it buys)
    still refuse Hated, and Rumhold's other shops (Shop / Blacksmith / Tavern) still refuse Pirates-Hated (not a Black
    Market). Tests: open shop sells to Hated at the Hostile price, Black Market sells all stock at tiers -2..2; harness
    snapshot echo_conch_shop_black_hated (Town + Pirates Hated: full list, Meat on the Bone 135 = 80 x 1.25 x
    1.35; 108 when not Hated). Not checked in Studio (owner tests).
  * 0.1.466-remake (owner on 0.1.465: "getting up still rolls a % like before"): the last leftover of the old
    WILL POWER chance is gone from the code: Interact no longer builds the "Will power N% (one try)" card text (it was
    dead code since 0.1.464: your own RevivePrompt is disabled locally before that line, ProximityPromptService is off
    while downed, and the server stopped setting the prompt's Will attribute and the roll in 0.1.464). Old GameConfig
    comment about WillBase / WillHp removed. Grep clean: no "one try" / "Will power" / Will attribute / WillChance /
    math.random in KnockdownService, ExecuteService, MarineService or the DOWNED screen. If the % card still shows,
    that Studio is not on >= 0.1.464 (check the version bottom-right; Rojo connected).
  * 0.1.467-remake (owner: "not GET UP [T] only, bring the random % back, now getting up is too fast and too free"):
    the countdown + T press of 0.1.464 stay, and each press is a roll again. KD.GetUpChance = Chance.Base 0.12 +
    WIL x PerWil 0.001 + Climb 0.5 x p^Curve 1.2, capped at Max 0.75, p = 0 at the end of the 1.5 s daze .. 1 when the
    20 s countdown runs out (from DownedLeft, so it does not climb on a carrier's shoulder). WIL 0: 12 % -> 34 % halfway
    -> 62 % at the end; WIL 100: 22 % -> 72 %. Server sets char attribute GetUpChance every 0.25 s (DOWNED screen:
    button "GET UP [T] 34%", line "Get-up chance 34%, rising as you wait"). A fail: request returns "failed",
    "FAILED" pop for everyone, the Downed thud + a box shake for you, T locked Knockdown.FailLock 3 s (button
    "RETRY 3s", server attr GetUpRetryAt refuses earlier presses). Knockdown.OneTry = true switches to the v0.25.33
    rule: one roll per knockdown, then "NO STRENGTH" until an ally revives you or the countdown ends. Success = the
    0.1.464 rules (GetUpHp + WIL, 1.2 s i-frames). Ally revive, execute rules and OnTimeout unchanged.
  * 0.1.468-remake (owner on 0.1.467: "at game start the sea slams in too loud; a soft background"): three sea sources
    were all loud and instant: the loading screen's own Sound (0.25, no group, no fade), the menu bed (menuSea, gain
    1.3) and Sailing's seaBed (started at gain 1, fade 1.5 s, and doubled with menuSea while the menu was open). Now:
    AmbienceSea volume 0.55 -> 0.25; loading screen sea 0.1, faded in over 3 s; menuSea gain 0.6, fade >= 3 s; seaBed
    starts at gain 0 and eases at 1/s (~3 s to settle), target 0 while Audio.MenuOpen() (new) or while you have no
    character, so it fades in after the menu, a respawn and teleports. Distance fade of 0.1.462 unchanged. Not heard.
  * 0.1.469-remake (owner: "after PRESS ANY KEY zoom to the island, fade to black, then the play-character screen"):
    `src/first/LoadingScreen` key hand-over = a sail-in instead of the block wipe (`LoadingScreen.StartSailIn`,
    timings in `LoadingScreen.SAIL`). The title (logo + saga + prompt) flies up and fades in 0.25 s; the scene zooms
    toward the island (ease-in, z 1 -> 2.6 over 1.45 s): the World frame (sky, island, sun star) scales around the
    island's grid point (FOCUS) while the island drifts to the screen middle, the sea strips scale a bit more from
    the horizon (z^0.6, so no gap opens at the horizon line) and the deck much more (z^2.2, its roll doubles): near
    things rush past = sailing in. Glitter, bow foam and the spinner hide (they do not follow the zoom). Black fades
    in at 1.15 s over 0.4 s, holds 0.25 s, then "Done" as before (UI/Menu fades the CHARACTERS slots in from black)
    and the black lifts. Layers stay ResampleMode Pixelated (nearest, no blur). Jazz (SoundService.GVMenuJazz)
    is untouched and plays through; the confirm blip adds a soft low Whoosh; the loading sea bed fades out over
    1.5 s (its 3 s fade-in loop from 0.1.468 stops once a key is pressed). The block-wipe cells and
    LoadingScreen.StartWipe / WIPE are gone. UI harness snapshots `lssail_1..7` (frame strips PC + phone in the
    notes). Not checked in Studio (the owner tests).
  * 0.1.470-remake (owner: "every tree breaks under skills, drops logs; logs build and repair ships"): TREE CHOPPING.
    `Services/TreeService` indexes Kit EnvProp trees (Kind BroadTree / Pine / Palm, attrs Base + Height) in a
    GameConfig.Trees.Cell grid once AssetsLoaded + 2 s (+ EnvProp added / removed later); no per-hit scan. HITS:
    CombatService `chopTrees` in boxTargets / zoneTargets / pathTargets (pcall'd) = the very boxes / cylinders /
    projectile paths that hit monsters also test trees (Hitbox.BoxBox vs a trunk box r = clamp(h x 0.06, 1.1, 3) + 0.6,
    0.8 x h tall; zones = flat radius + height overlap). Basic attacks (Attack + Swing boxStrike, `hopts.chop` =
    Trees.M1Chop 1), every skill shape Trees.SkillChop 2; one player chops one tree at most every HitGap 0.25 s; HP =
    clamp(round(h / 3), 4, 12) chops, whole again after HealAfter 25 s untouched. Musket shots do not chop (Shots skip
    see-through colliders). FELL at 0: parts hidden (Transparency / CanCollide kept in GVTr / GVCc), model attr Felled,
    a `TreeStump` part with a pale `Cut` face inside the model, Respawn 240 s later everything comes back (runtime only;
    the baked map and WORLD_VERSION untouched). Never felled: trees in PvPOpen.SafeZones (Daybreak plaza: "Town trees
    cannot be felled", a light shake only) and landmarks taller than MaxHeight 45. LOGS = item `Wood` (renamed "Ship
    Timber" -> "Log", id kept, its old `log` ItemModels RECIPE + `wood` icon): LogsSmall 1-2 / LogsBig 2-3 (h >= 22)
    `LogDrop` parts (workspace.LogDrops, server physics, anchored once still, CanQuery off) bounce out along the fallen
    trunk 1.25 s after the fall; walk within PickRadius 5 or press the "Pick up" prompt; only the top chopper for
    OwnerLock 20 s; gone after LogLife 90 s; Push Loot (flies into the bag) + FX LogPick. Anti-farm: per-tree respawn,
    DailyLogs 200 per player per UTC day (p.treeLogs { d, n }, counted at the drop; "Your arms are tired"), no Gems.
    CLIENT `Controllers/Trees`: TreeHit = GrassField.Kick (new: damped wobble from the foot, the sway loop owns the
    tree CFrames) + bark chips toward the chopper + leaf pixels + TreeChop; TreeFell (reliable) = a local copy (look
    from GVTr) topples toward the blow (cubic ease-in 1.3 s to 84 deg, bounce), TreeThud + dust + leaves, then breaks
    into Voxels.Blocks and goes; TreeGrow (reliable) = a local copy grows from the stump (ease-out-back 1.2 s); LogDrop
    bodies hidden locally and dressed with the Log voxel model. Sounds TreeChop / TreeCrack / TreeThud / TreeRustle =
    licensed ids already in the game, pitched. SHIPS: building already cost Logs (ShipHull WoodPerVol 1/48 x material +
    ShipParts Wood) and is left as it was (changing hull costs would re-bill saved ships through ShipHull.Delta). Repairs:
    ShipDamage.RepairCost(kind, gunId, count) turns Patch Planks you lack into Logs (WoodPerPlank 2: Leak / Hull 2 Logs,
    Helm 4), Gun fixes take 1 Log (+ ingot for heavy guns); prompts read "1 Patch Planks or 2 Log + Hammer". Sunk-ship
    repair at a dock: beli 0.15 x value + 200 -> 0.12 x value + 150, plus Ship.SinkRepairWood clamp(value / 500, 4, 60)
    Logs, the ones you lack paid at LogBeli 40 each (never stuck). tools/test.luau "trees + logs" block +
    `lune run tools/tree_sim.luau build/GrandVoyage.rbxlx` (headless TreeService: chops, fall, stump, regrow, HitGap,
    safe / landmark, daily cap). Not checked in Studio (the owner tests).
  * 0.1.471-remake (owner, via the coordinator, then the owner's reference sheet: "ขอแบบนี้เลย"; "สัตว์เอาตาเหมือนเดิม"):
    manga ink eyes. `tools/gen_eyes.py` draws them with PIL as clean vector shapes (art style only): a heavy tapered
    upper lashline with a wing, 1-4 curled lashes, a thin crease, a thin open lower lashline, a big dark iris with one
    white highlight, thin long brows. Styles Hero / Fierce / Bright / Beast x expressions n / a / s / c x layers base
    (sclera + ink) / pupil (iris clipped to that sclera) / brow (white, tinted). 40 PNGs in assets/eyes (+ sheet.png),
    ids in `Config/Eyes` (Eyes.Images, merged into FaceImages by VoxelChar + Faces with Eyes.Merge; c_brow = n_brow,
    closed has no pupil). `look.eyeStyle` = index into Looks.EyeStyles (= Eyes.Styles, 5 = Classic = the old 4-layer
    anime eyes, look.eyes). Looks.Default eyeStyle 1 (Hero); Sanitize: a look without eyeStyle (old saves, NPC and
    MonsterLooks entries) gets Looks.InkFor(eyes) via Eyes.InkOf (Sharp/Stern/Thug... = Fierce, Gentle/Doe... =
    Bright, Cat/Crazed/Feral = Beast, gag eyes Spiral/Closed/Wink/Happy/Dot/Sleepy = Classic, else Hero); Random sets
    it from the eyes without an rng draw (seeded recruits unchanged). MonsterLooks entries may name `eyeStyle`.
    VoxelChar draws the ink layers at faceLayer (-0.03, 0.19, 1.06, 0.53) z 1 / 2 / 4 (base gets Eyes.Sclera on Beast,
    brow Eyes.BrowTint(hair1)); mouth z5, marks z6, scars behind: unchanged. Faces: layers "ink<Style>_<e>_<layer>",
    an expression's classic eye name -> Eyes.ExprOf (Closed/Happy/Spiral/Sleepy = c, Squint/Glare/Fierce/... = a,
    Shocked/Wide/Teary/Round = s, else n); pupils glance (rigLook) with smaller shifts (0.022 / 0.025). Creator: new
    EYE STYLE tab (10 categories, buttons 36 px so RANDOM fits); EYES tiles preview + pick Classic; lookKey has
    eyeStyle. Animal monsters (Mon_<Id> voxel GLBs) keep their own voxel eyes (owner); boss kits keep their painted
    faces. Previews: export_char `heads eyeStyle` (imgPath: ink keys from assets/eyes), harness menu_edit_eyes.
    Uploaded via Studio MCP upload_image. Not checked in Studio (the owner tests).
  * 0.1.472-remake (owner, 0.1.470 shot at Shells Town: "the open menu hint goes in the same spot as the first tutorial
    hints, bottom middle; when the ship is placed zoom to the bed and say it is where you set spawn"):
    - ONE hint spot: UIKit UI.RegisterHint(frame, order) + UI.HintBottomPx(frame) = bottom centre, UI.HINT_BOTTOM 178
      (Root units) above the screen bottom, visible lower-order hints stack under (gap 8). TutorialHints card = 10,
      TrainingStage caption = 20 (was top middle; now bottom centre over the card, re-placed every frame), QuestGuide
      label = 30 (was next to the flashing frame; the frame still sits on the control). The QuestGuide label takes the
      training card look (PanelDeep 0.15, round 10, Line stroke, gold pixel text 13 x UI scale, x1.5 on phones) and
      lifts above the framed control when it would cover it (a low Apply / Equip on a phone). Headless: the stack
      height falls back to Size offset x UIScale x root scale.
    - Ship bed show: Ship.Launch (every launch path) pushes "ShipBed" { bed = the first Bunk / Bedroll model } 1.4 s
      after the launch, once per save (p.tut.bedShown; a ship with no bed does not use it up). TrainingStage.showBed:
      waits for the helm seat, picks the most open side of the bed (16 rays out and up), flies the camera there (kept
      relative to the bed while the ship bobs), gold Highlight on the bed, caption YOUR SPAWN POINT "Sleep here to set
      your spawn: hold [T] at it to Sleep" (phones: tap SLEEP), 3.4 s, any key / click / tap skips, camera back.
    - Harness snapshots guide_hint_openmenu / guide_hint_stacked / ship_bed_caption (QG.PreviewLabel). Renders:
      side-session notes newbie-guide/0.1.472-*.png. Not checked in Studio (the owner tests).
  * 0.1.473-remake (owner: "เพิ่มตัวเลือก Eye Style ... ให้มันอยู่ใน Eye นั่นแหละ"): the ink eyes are no longer a
    separate EYE STYLE tab / look.eyeStyle key (both removed, never released). They are 4 entries appended to
    Looks.Eyes: "Ink Hero" 38, "Ink Fierce" 39, "Ink Bright" 40, "Ink Beast" 41 (old saves keep their index, no new
    save key). Eyes.StyleOf(Looks.Eyes[look.eyes]) picks the ink layers in VoxelChar. Looks.Default eyes = 38 (asserted).
    The iris (pupil layer) is now drawn WHITE with the highlight cut out and tinted Eyes.IrisTint(Eyes Color 1) =
    that colour lerped 0.62 toward ink (Color 2 unused on ink eyes); brows still Eyes.BrowTint(hair1). Players / NPCs
    keep the eye they have; MonsterLooks.Look swaps a humanoid monster's classic eye for Eyes.InkOf (gag eyes like
    Wink / Spiral stay). Animals keep voxel eyes.
  * 0.1.474-remake (quest guide lane, owner on 0.1.473, screenshot: the dot trail curving out to sea away from the
    Daybreak dock beside a Dinghy: "remove these guide dots completely, they bug out too often"): the yellow sea dot
    trail is deleted (Readability navDot / navDots pool, the 14-dot loop on Waves.Height, the hide loop and the Waves
    require). The land QuestPath had no dots since 0.1.79 (one arrow only), nothing there to remove. Kept: the
    sailing distance label under the compass (seaGoal: quest island dock, else the next route island), the compass
    strip quest mark, the on-foot quest arrow (QuestPath), the pin over the objective / NPC head, the tracker
    distance. Texts that said "follow the yellow dots / trail" (Quests T-steps dialog, hunt Guide Me toast) now say
    the quest mark / arrow. No Studio test (owner tests).


  * 0.1.475-remake (owner, Sea Chart screenshot: "ย้าย Shimotsuki village มาไว้ที่อยู่ตรงนี้", "here" = where his ship
    sat): Shimotsuki Village (island id Whetstone, `side = true`) moved from raw (-840, -170) = world (-1260, -255),
    west of Daybreak, to raw (-905, 1690) = world (-1357.5, 2535), south-southwest of Daybreak in open sea. The
    target came from the HeldMap projection (chart box West..East x North..BandN, CPOS / CSIZE) applied to the You dot
    on the screenshot. Its yaw still faces Daybreak (1.371 -> 2.650 rad), so every spawn / NPC / dock turns with it;
    nothing else holds a hard-coded Whetstone position except Config/FruitSpots (S.Whetstone re-scanned with
    tools/fruit_spots.luau from the new bake; other islands left as committed). WB.WORLD_VERSION 78 -> 79.
    Clear water: centre is 2876 studs (world) from Daybreak's (edge to edge ~2275; was ~685), ~2754 from Inkwell
    (the nearest other island), ~600 studs of sea between its south shore (z 2870) and the Doldrums (z 3900 world /
    BeltN). The baked folder spans x -1708..-1004, z 2192..2870; no other World part within 700 studs but SeaFloor.
    NPC ship segments / Sea Events / Bay Serpent are unaffected (Whetstone is off Islands.Route; EventSpot keeps
    radius + 200 off any island via SeaZones.NearestIsland). Z-fight audit around it = same groups as before the move.
    Old saves: Charts unlock by island id, so a player who had visited it keeps it known.
  * 0.1.475-remake (docs only, story consultant session, 19 Dec 2026): `docs/Story-Bible.md` = the living story bible
    (premise, factions, East Blue Saga arcs by island, 5 Origins, villains, canon spine, risks, gaps G1-G8, next story
    steps). Plot / character / naming questions are checked against it first. No code or Version change.
  * 0.1.476-remake: Brief A naming debt (Story-Bible G4, owner OK 19 Dec 2026; side-session-notes .../story-gaps/Brief-A-naming.md).
    - A1: Rumhold chief "Chief Harrow Vane" -> "Chief Harrow Brine" (OriginIslands NPC, Items RumholdEarring, Titles
      SwornToRumhold, OriginChapters Outlaw ch 1-3 incl. the bare "Vane" lines 261/265/269/286). Harbor Master Vane
      (Loguetown, main chain) is unchanged. No table is keyed by the chief's name (NPC role id PirateChief).
    - A2: StoryNames S.Phrases { "Azure East", "East Blue" } (rollback with S.On = false). Islands.SeaName stays the source
      string; display sites wrap it: Panels FastTravel window title, HeldMap title, init.client welcome banner. Quests tab
      header = GameConfig.SagaName, quest-complete toast = SagaName .. " complete!", GuildWar banner subtitle via SN.Text.
      Achievements / Quests / Titles already pass S.Deep. tools/test.luau: S.Text("sail the Azure East") == "sail the East Blue".
    - A3: player text says "the Marines" (plural verb) / "Marine" (adjective), never "Navy" (~45 strings edited directly, no
      StoryNames phrase). Ids unchanged: NavyRaider, FiringRange kind Navy / navy cut-out, ending id navy, CapeNavy, NAVY_ROLES.
      Cutscenes speaker "Marine Officer" in who + whoColor + voices keys. ui_harness mock choice label too.
    - Baked names (OriginIslands NPC nameplates, WorldBuilder Commissary refuse line): WORLD_VERSION 79 -> 80.
    - Checks: test.luau (new "naming debt" block scans OriginChapters for Harrow Vane / Navy), selene 0 errors, ui_harness pc +
      phone clean, dumps have 0 "Azure East" / "Navy" / "Harrow Vane". Renders: story-gaps/0.1.476-A-*.png. Not tested in Studio.
  * 0.1.477-remake (Brief B phase 1 = Story Bible gap G1, owner approved 19 Dec 2026): every arc gets a climax. Q.Main
    gains 5 island boss steps right after each island's last kill step: C06B Axe-Arm Captain, M05B Captain Confetti,
    H04B Silent Claw Captain, B04B Don Kriex (at sea; B04 is a Sink step, rewards follow B03), K04B Sawtooth. Goal
    Kill <boss> x1 (MonsterService rewards() already sends the Kill to every damage contributor = party counts),
    `at = { boss = <island> }` (client Quest.targetOf already had it: the island's boss offset, the sea spot for atSea),
    hint names the tell + "Party damage counts. It comes back N min after it falls." Rewards: beli = the kill step
    before, exp / job x1.2, + 1 `SeaChartPiece` (new key item, Config/Items; ItemModels "scroll" recipe with
    `torn = true`; icon reuses the map icon). Sealed Orders (Story Bible sec 6, the WG's faceless mark = a wax ring seal
    with three waves, never a crown): `Q.SealedOrders[bossStepId]` (one table, phase 2 lists them in Quests -> Story),
    `Q.SealedShow` (boss step -> the next Reach step) and `Q.SealedReact` (the guide's line); a block after Q.Main
    prepends "(<order>)" + reaction to C07 / M06 / H05 / B05 / K05 dialogs. Save v6: `Q.MainIdsV5` = the literal v5
    chain (never edit); QuestService.questOf maps q.step by id (progress kept), a finished chain -> E05.index + 1 (= the
    first finale step once phase 2 appends E06), and sets `quest.chartBack` = boss steps already passed;
    `QS.PayChartBack` (called from QS.Check) grants that many pieces once, pieces only. Key items (`def.key`: Sea Compass,
    Echo Conch, Rowan's Compass, Sea Chart Piece) can no longer be shop-sold (InventoryService ShopSell) or put in a
    stall (MarketService checkItem); there is no other trade path for items. Index users re-checked: all read
    `s.index` / `ById` (rebuilt from Q.Main at load) or iterate Q.Main, so the inserts move nothing else; TutorialEnd
    (T10S) unchanged. test.luau: every v5 step 1..47 lands on the same id with progress, chartBack = bosses passed,
    backfill pays once. Harness snapshot `quest_tracker_c06b` (render in story-gaps/G1-quest_tracker_c06b.png). No
    Studio test (tests paused); 0.1.476 was left to the story-names lane (Brief A).
  * 0.1.478-remake (Brief B phase 2 = Story Bible gap G2, owner approved 19 Dec 2026): the East Blue Saga gets a finale
    after the Trials (E05 unchanged). Q.Main + E06 "A Name on the Platform" (Talk to Vane; line 2 = why your mentor is
    held, `originDialog` by Origin), E07 "Clear the Square" (8 MistSoldier), E08 "The Honest Wall" (MistCommodore, at
    the island boss spot), E09 "Climb, Then" (Talk to "Mentor", at = { npc = "Mentor" }). Q.Mentors[origin] = { name
    (= Tutorial teacher / Q.Guide), held, freed }, fallback Castaway / Rowan (Q.MentorOf). Q.FinaleLines = the
    Commodore's 3 lines + Vane's last; E09's dialog = the same lines (fallback when the film cannot play).
    Mentor: `Controllers/FinaleMentor` (client-local, steps E06-E09, within 650 studs): clones the mentor's map NPC
    (tagged NPC, stashed copies count), Role "Mentor" / Island "Epilogue", pivots it onto the platform (QS.FinaleSpot /
    FinaleMentor.Spot = island boss local offset + Q.FinalePlatform (0, -26), turned by isl.yaw; feet by raycast),
    `Cuffs.Wear` (new: timerless Seastone cuffs, `Cuffs.Remove`), own Talk prompt only on E09. Talk -> `FinaleTalk`
    (server: step E09, within 70 studs of the platform) -> `Cutscene.Play("Finale_<origin>")` (Config/Cutscenes: 4
    shots on Epilogue, frame turned like the island, anchors island-local, extras `commodore` + `cadet`, props
    envelope / shackle / keyring, card "BREAKER OF SEALS"; TTS until voiced) or the dialog -> `FinaleDone` (within
    180 s) = QS.Event Talk Mentor -> complete -> `finale()`: the 6th SeaChartPiece (reward) then up to 6 pieces ->
    1 FirstSeaChart (key item, scroll recipe without `torn`), TitleService.Grant BreakerOfSeals (Special,
    Legendary), Vane's "The Wall is open to you" after 3 s. Rewards E06 15k/60k/30k, E07 20k/150k/75k, E08
    20k/216k/108k, E09 30k/270k/135k (= E04 x1.5) beli / exp / job. Quests -> Story: "Sealed Orders n/6" cards
    (Q.SealedOrderList incl. E09's order; listed once cur > that step's index, no save field). Save v7:
    `Q.MainIdsV6` literal; v6 migration now lands in v6 numbering (MainIdsV6, chartBack from Q.SealedPieces), v7 maps
    by id, a finished v6 chain -> E06 progress 0 + `quest.oldEnd` (ProgressService "story" and the client
    achievement view, via the Quest push, count it). Backflow Peak: no quest gate existed (Lv GrandLineLevel +
    GrandLineOpen only), so "the climb stays on E05" needed no change. test.luau: finale order, dialogs per Origin
    (no kill / execute / blood / hang / Navy), cutscene per Origin, v7 for every v6 step, the chart swap + title.
    Harness: `panel_Quests_Story_sealed`, `quest_dialog_e09` (renders in story-gaps/G2-*.png). NOT checked in
    Studio (tests paused): the cutscene's cameras / actor spots on the platform and the mentor clone's height are
    first guesses.
