# Plan: Story Names (One Piece names for fruits, skills, weapons)

Owner decision (11 Dec 2026, after the takedown-risk warning): "เรื่องชื่อ ผล สกิลแล้วก็โมเดลอาวุธเปลี่ยนทั้งหมด
ใช้ตามเรื่องไปเลย ถ้าจะโดนค่อยเปลี่ยนกลับ" (CLAUDE.md, IP rule).

**สถานะ: แผนที่ชื่อ (MAP) รอเจ้าของอนุมัติ ยังไม่ได้แก้โค้ด**

How step 2 will apply it (after approval):
- Only DISPLAY names change. Ids, save keys, DataStore fields, asset ids, anim clip names stay
  (`F_FireFist` stays `F_FireFist`, only its `name` becomes "Hiken"), so a rollback = one table swap.
- One table per system holds every renamed string (e.g. `Config/StoryNames.lua`: `Fruits`, `Skills`, `Weapons`,
  `Toki`), read by Config/Fruits, Classes, Items, ... at load. Rollback = empty that table.
- Player-facing docs / progress.md / quest + NPC text that names these things get the new names.

Legend for the "Pick" column: **=** exact story move for what our skill does, **~** close story move (shape differs a
little), **keep** = no story move fits, keep ours (or the owner names one). Column "Alt" = other choices.

---

## A. Fruits (ผลไม้ 6 ลูก) — `Config/Fruits.lua` `F.List[].name`

Config/Fruits has exactly these 6 fruits (no others). The general word changes too.

| Id | Now | Story name | Owner of the fruit | Note |
|---|---|---|---|---|
| (term) | Cursed Fruit | **Devil Fruit** | — | ใช้ทุกที่ที่ผู้เล่นเห็นคำว่า Cursed Fruit (UI, quest, NPC, Index) |
| Bounce | Bounce Bounce no Mi | **Gomu Gomu no Mi** | Luffy | CLAUDE.md เคยเขียน "never Gomu" (4 Dec) แต่คำสั่ง 11 Dec ใหม่กว่า → ใช้ Gomu Gomu. ตัวเลือก: ตอนปลด Gear 5 เปลี่ยนชื่อเป็น "Hito Hito no Mi, Model: Nika" (ตามเรื่องจริง) |
| Blaze | Blaze Blaze no Mi | **Mera Mera no Mi** | Ace (later Sabo) | |
| Haze | Haze Haze no Mi | **Moku Moku no Mi** | Smoker | |
| Ward | Shield Shield no Mi | **Bari Bari no Mi** | Bartolomeo | |
| Split | Split Split no Mi | **Bara Bara no Mi** | Buggy | |
| Slick | Slick Slick no Mi | **Sube Sube no Mi** | Alvida | |

Lines already use Paramecia / Logia / Zoan (owner exception 8 Dec): no change.

---

## B. Fruit skills (สกิลผลไม้) — `Config/Fruits.lua` skills / passiveText / `F.Awaken`

### B1. Gomu Gomu (Bounce) — owned by lane **bounce-fruit-v2**, NOT touched here

That lane is remaking the kit now with the owner-approved names Pistol / Gatling / Bazooka / Axe / Rifle,
Jet <move> (Gear 2), Gigant <move> (Gear 3), Soru. This map only asks one question:

| Question for the owner | Option 1 | Option 2 |
|---|---|---|
| ใส่คำนำหน้า "Gomu Gomu no" ไหม | **"Gomu Gomu no Pistol"**, "Gomu Gomu no Jet Pistol", "Gomu Gomu no Gigant Pistol" (ตามเรื่อง, ยาว) | ชื่อสั้น "Pistol", "Jet Pistol" (ตามที่ lane นั้นทำอยู่) แล้วโชว์ "Gomu Gomu no" แค่ตอนประกาศท่า / tooltip |

Pieces that lane may not rename (hand to it if the owner wants them):

| Id | Now | Story name | |
|---|---|---|---|
| F_BalloonBody | Balloon Body | **Gomu Gomu no Fusen** | = (balloon, bullets bounce back) |
| passive | Bounce Rocket | **Gomu Gomu no Rocket** | = |
| passive | Slingshot Launch | **Gomu Gomu no Pachinko** | ~ (Luffy's slingshot fling; verify the spelling with the owner) |
| passive | Rubber Hide | keep (or "Rubber Body") | ไม่มีชื่อท่าในเรื่อง |
| Awaken finisher | Titan Rebound | **Gomu Gomu no Kong Organ** | ~ (Gear 4 two-fist barrage) |

### B2. Mera Mera (Blaze) — Ace's moves

| Id | Now | Pick | Alt / note |
|---|---|---|---|
| F_FireFist | Blaze Fist | **Hiken** (Fire Fist) | = ; owner already approved Hiken (11 Dec) |
| F_FlamePillar | Flame Twister | **Hibashira** (Fire Pillar) | = (the id was already "FlamePillar") |
| F_Emberflies | Emberflies | **Hotarubi** (Fireflies) | = green sparks that burst; the burst itself is "Hidaruma" |
| F_Inferno | Inferno | **Dai Enkai: Entei** (Great Flame Commandment: Flame Emperor) | = giant fireball over the head, hurled |
| F_CinderRain | Cinder Rain | **Higan** (Fire Gun) | ~ ; alt "Kyokaen" (Fire Fence), "Shinka: Shiranui" (Fire Arrows) |
| passive | Flame Body / Blaze Flight | keep | generic words |
| Awaken | Sunborn | keep | Ace has no awakening |
| Awaken finisher | Sunfall | keep, or "Entei" if Inferno takes another name | |

### B3. Moku Moku (Haze) — Smoker's moves

| Id | Now | Pick | Alt / note |
|---|---|---|---|
| F_SmokeFist | Smoke Fist | **White Blow** | = smoke fist blast |
| F_SmokeGrip | Smoke Grip | **White Snake** | = smoke serpent from the palm grabs the enemy |
| F_SmokeCage | Smoke Cage | **White Out** | = in the story White Out traps foes in smoke |
| F_WhiteOut | White Out (vanish tornado) | **White Vine** | ~ (a spiralling smoke column); our name "White Out" moves to the cage. Alt: keep "White Out" here and call the cage "Smoke Cage" |
| F_SmokeScreen | Smoke Screen | keep | ไม่มีชื่อท่าในเรื่อง |
| passive | Smoke Flight | **White Launcher** | ~ (Smoker flies as smoke) |
| Awaken | Fogbank / Smother | keep | |

### B4. Bari Bari (Ward) — Bartolomeo's moves

| Id | Now | Pick | Alt / note |
|---|---|---|---|
| F_BarrierBash | Ward Pistol | **Bari Bari no Pistol** | = barrier-wrapped punch |
| F_BarrierWall | Barrier Wall | **Barrier Bulls** | = wall that charges forward on release |
| F_BarrierDome | Barrier Dome | **Barrier Ball** | = sphere barrier around people |
| F_PrismLance | Prism Lance | **Barrier Crash** | ~ (a barrier shot at the enemy) |
| F_GlassStairs | Glass Stairway | **Barrierbility: Stairs** | ~ (story: barrier shaped into stairs) |
| passive | Barrier Steps | keep | |

### B5. Bara Bara (Split) — Buggy's moves

| Id | Now | Pick | Alt / note |
|---|---|---|---|
| F_SplitCannon | Rocket Forearm | **Bara Bara Ho** (Split Cannon) | = flying forearm punch (the id was already "SplitCannon") |
| F_SplitFestival | Scatter Storm | **Bara Bara Festival** | = every piece whirls (id was already "SplitFestival") |
| F_SplitRunner | Split Runner | **Bara Bara Car** | ~ (legs run off on their own) |
| F_ChopRush | Phantom Hand | **Bara Bara Ho: Kirihanashi** | ~ ; alt keep |
| F_SkyHurl | Sky Hurl | keep | ไม่มีชื่อท่าที่ตรง |
| passive | Split Body | keep | |

### B6. Sube Sube (Slick) — Alvida has ONE named move

| Id | Now | Pick | Alt / note |
|---|---|---|---|
| F_SlickSlide | Slick Slide | **Sube Sube Spur** | = slide attack |
| F_SlipAway, F_SlickSpin, F_OilSlick, F_RicochetSlide | Slip Away, Slick Spin, Oil Slick, Ricochet Slide | keep, or prefix "Sube Sube" ("Sube Sube Spin") | เรื่องจริงไม่มีท่าอื่น |
| passive | Slick Skate | keep | |

---

## C. Weapon-art skills (สกิลอาวุธ / สาย) — `Config/Classes.lua`, `SwordStyles.lua`, `WeaponSkills.lua`

### C1. Swords = Zoro (`Classes.Swordsman` + SwordStyles)

| Id | Now | Pick | Note |
|---|---|---|---|
| style | One Blade | **Ittoryu** (One-Sword Style) | |
| style | Twin Blades | **Nitoryu** | |
| style | Phantom Edge | **Santoryu** | see D5: third blade in the MOUTH (story) or floating (ours) |
| OniSlash | Demon Cross | **Oni Giri** | = (id already "Oni") |
| TornadoCut | Tornado Cut | **Tatsumaki** | = |
| FlyingSlash | Flying Slash | **36 Pound Phoenix** (Sanjuroku Pondo Ho) | = flying blade wave |
| IronBody | Iron Body | **Tekkai** | ~ (CP9 Rokushiki "Iron Body") ; alt keep |
| TwinRush | Twin Rush | keep | ไม่มีท่า 2 ดาบที่ตรง ; alt "Nitoryu: Sai Kuru" |
| CrossWind | Cross Wind | **72 Pound Cannon** (Nanajuni Pondo Ho) | = two-sword flying wave |
| WhirlingPair | Whirling Pair | **Nitoryu: Taka Nami** | ~ |
| ShadowStep | Shadow Step | **Nitoryu: Rashomon** | = dash-through cut |
| PhantomRush | Phantom Rush | **Rengoku Oni Giri** | = multi-cut Santoryu |
| TriWave | Three-Edge Wave | **108 Pound Phoenix** (Hyakuhachi Pondo Ho) | = |
| EdgeStorm | Edge Storm | **Santoryu: Tatsumaki** | = |
| PhantomLunge | Phantom Lunge | **Santoryu: Oni Giri** | = dash-through |

### C2. Kicks = Sanji (`Classes.SeaCook`)

| Id | Now | Pick | Note |
|---|---|---|---|
| line | Leg Style | **Black Leg Style** | owner rule v0.22.3 said never "Black Leg"; the 11 Dec decision covers it. ถามยืนยัน |
| HookKick | Hook Kick | **Collier Shoot** | = kick to the neck |
| BanquetKick | Banquet Spin | **Party Table Kick Course** | = handstand spin kick |
| HeatedLeg | Tabletop Tempest | **Diable Jambe: Flambage Shot** | ~ (id was "HeatedLeg"); alt "Concasse". Fire look = a later VFX job |
| HeartyMeal | Hearty Meal | keep | |
| (Heavy Attack, kick) | Heavy Attack | **Mouton Shot** | only when the kick style is in hand |

### C3. Musket / slingshot = Usopp (`Classes.Sharpshooter`, `Config/Ammo`)

| Id | Now | Pick | Note |
|---|---|---|---|
| LeadPellet | Lead Pellet | **Lead Star** (Namari Boshi) | = |
| BlazeShot | Blaze Shot | **Flame Star** (Kaen Boshi) | = |
| SmokePellet | Smoke Pellet | **Smoke Star** (Kemuri Boshi) | = |
| EagleEye | Eagle Eye | **Sniper King** | ~ (Sogeking's song title) ; alt keep |
| ammo Ember | Ember Shot | **Flame Star** | optional (Config/Ammo) |
| ammo Blast | Blast Shot | **Exploding Star** (Kayaku Boshi) | optional |
| ammo Star | Star Shot | **Firebird Star** (Hi no Tori Boshi) | optional |
| ammo Musket, Frost, Spark, Needle | | keep | |

### C4. Baton = Nami, Clima-Tact (`Classes.Navigator`)

| Id | Now | Pick | Note |
|---|---|---|---|
| MirageVeil | Mirage Veil | **Mirage Tempo** | = |
| BatonFlurry | Baton Flurry | keep ; alt **Thunder Ball** | Nami's melee with the bo has no move name |
| TrickVault | Trick Vault | keep | |
| Tailwind | Tailwind | keep | |
| job 2 ThunderCall | (Storm Caller) | **Thunderbolt Tempo** | = |
| job 2 CycloneCall | (Storm Caller) | **Cyclone Tempo** | = |

### C5. Powders = Chopper (`Classes.Doctor`)

| Id | Now | Pick | Note |
|---|---|---|---|
| Adrenaline | Adrenaline Shot | **Rumble Ball** | ~ (Chopper's drug, here a party buff) |
| Heal, Scalpel, BurstTonic | Field Medicine, Scalpel Toss, Burst Tonic | keep | Chopper's attack moves are Zoan forms |

### C6. Hammer = Franky (`Classes.Shipwright`)

| Id | Now | Pick | Note |
|---|---|---|---|
| HammerSmash | Hammer Smash | **Strong Hammer** | = Franky's overhead blow |
| CannonDrop, FieldRepair, SteelFrame | | keep | |

### C7. Fists (`Classes.Brawler`) — no single owner in the story

| Id | Now | Pick | Note |
|---|---|---|---|
| GroundPound | Ground Pound | **Galaxy Impact** (Garp) | ~ ground shockwave; owner may find it too big a name for a starter |
| IronFist | Iron Fist | **Fist of Love** (Garp) | ~ |
| JabRush, RisingUppercut | | keep | alt: Jinbe's Fish-Man Karate "Five Thousand Tile Fist" for a heavy punch |
| line | Fist Style | keep ; alt **Fish-Man Karate** | |

### C8. Boss-weapon signature skills (`WeaponSkills.lua`) — the weapons are story weapons, the bosses stay original

| Id | Now | Pick | Note |
|---|---|---|---|
| W_SilentSteps | Silent Steps | **Shakushi** (Out of the Bag) | = Kuro's silent dash |
| W_GlassesPush | Glasses Push | keep | already Kuro's habit |
| W_SharkDash | Shark Dash | **Shark on Darts** | = Arlong |
| W_GnashingSpin | Gnashing Spin | **Shark on Tooth** | ~ Arlong spin bite |
| W_IronVerdict, W_BreakwaterWhirl, W_KnifeFan, W_CurtainCall, W_BulwarkSlam, W_IronWall | | keep | no named story moves |

Not touched (generic or island-tied): Heavy Attack, First Aid, Sailor Basics, Field Job Mastery passives
(Config/Mastery), SkillTree nodes, the 11 island Finishers (Config/Finishers, named after our islands).

---

## D. Weapons: item names + models (อาวุธ + โมเดล)

Two kinds of model work:
- **Swords / axe / claw / saw / jitte** are built at runtime by `Shared/Modules/BladeModel` from the `blade` spec in
  `Config/Items.lua` (form, shape, hilt, colours). Look change = edit the spec: NO Blender, NO upload. A new shape
  (Yoru's cross blade, Kikoku's long nodachi) = a new FORMS / SHAPES entry in BladeModel.
- **Musket/slingshot, baton, hammer, powder pouch** are one voxel mesh per weapon TYPE (`Wep_<Type>`, built by
  `tools/blender/voxel_weapons.py`, ids in `Config/Models.lua`, size/grip in `AssetService.WEAPONS`). A per-item look
  (Kabuto, Clima-Tact) needs: a new builder in voxel_weapons.py + render preview + `upload_models.py` (owner's
  ROBLOX_API_KEY) + an AssetService.WEAPONS entry + a `model = "Wep_Kabuto"` field on the item that WeaponService /
  UI.CharacterView use before the type mesh (small code change; today the mesh is picked by weaponType only).

### D1. Sword ladder = the story's sword grades

| Our tier | Now | Story | Note |
|---|---|---|---|
| green | Forty Fathoms | **Ryo Wazamono** (50 Skillful Grade) | |
| blue | Twenty Tides | **O Wazamono** (21 Great Grade) | |
| gold (next update) | Seven Crowns | **Saijo O Wazamono** (12 Supreme Grade) | |
| black (sea 3) | Eclipsed | **Kokuto** (Black Blades) | |

### D2. Famed swords (BladeModel spec edits, no upload)

| Id | Now | Story sword | Look change |
|---|---|---|---|
| Blade_Whitevow | Whitevow (white hilt, purple tier) | **Wado Ichimonji** | = already white hilt + white scabbard; tidy guard + wrap to the story |
| Blade_CrimsonThread | Crimson Thread | **Sandai Kitetsu** | red scabbard, wavy hamon line (new `hamon` stripe in BladeModel, small) |
| Blade_Coralvein | Coralvein | **Shusui** | black blade, dark red scabbard, black guard |
| Blade_IndigoRain | Indigo Rain | **Shigure** (Tashigi) | blue grip, simple guard |
| Blade_Kelpwhisper | Kelpwhisper | **Kikoku** (Law) | long nodachi shape + cross guard, fur ring on the scabbard (new shape) |
| Blade_Gullwing | Gullwing | **Enma** | purple-black scabbard, round guard |
| Blade_Saltfang | Saltfang (cutlass) | **Gryphon** (Shanks' sabre) | sabre, gold basket guard |
| Blade_Seafoam | Seafoam Katana | **Yubashiri** | light grey, white wrap |
| (gold tier, new) | — | **Yoru** (Mihawk) | big black cross-shaped greatsword: new form "Cross" in BladeModel |
| other green / blue blades | Ashwind, Sunbrand, Harbor, Coral, Jade, Gullfeather, Stormsteel, Moonhook, Emberwake | keep | no story match needed (grade-ladder filler) |
| Sword_Plain..Supreme | Iron Katana .. Stormfang | keep | starter ladder |
| Blade_BreakwaterAxe | Breakwater Axe | keep | Morgan's axe has no name |
| Blade_JesterKnife | Jester's Carving Knife | keep | |
| Blade_Hushclaw | Silent Claws | **Neko no Te** (Kuro's cat claws) | = model already a clawed glove |
| Blade_Reefgnasher | Shark Saw | **Kiribachi** (Arlong) | = model already a toothed saw blade |
| SeastoneJitte | Seastone Jitte | **Nanashaku Jitte** (Smoker) | = BladeModel "Jitte" already; make it longer (7 shaku) |
| Seastone gear | Seastone | keep (official English for Kairoseki) ; alt **Kairoseki** | |

### D3. Musket / slingshot (Usopp) — needs new voxel models + upload

| Id | Now | Story | Model work |
|---|---|---|---|
| Slingshot_Grand | Stardrop Sling | **Kabuto** | voxel_weapons.py `kabuto()`: big slingshot on a staff, beetle-horn fork, red/yellow; upload `Wep_Kabuto` |
| Slingshot_Supreme | Skybreaker | **Kuro Kabuto** | `kuro_kabuto()`: black recolour of Kabuto + longer fork; upload `Wep_KuroKabuto` |
| Slingshot_Plain..Master, Reed/Gull muskets | | keep | the remake Origin weapon is called "Musket": owner decides if the line becomes all slingshots (Usopp) or stays muskets with Kabuto at the top |

### D4. Baton (Nami) — needs new voxel models + upload

| Id | Now | Story | Model work |
|---|---|---|---|
| StormBaton_Master | Folding Baton | **Clima-Tact** | `clima_tact()`: 3 blue rods with ball joints; holstered = folded pack (`Wep_ClimaTactPack`) |
| StormBaton_Grand | Tide Baton | **Perfect Clima-Tact** | same model, gold bands + weather bulbs |
| StormBaton_Supreme | Mariner's Rod | **Sorcery Clima-Tact** | staff + Zeus-cloud tip (a small cloud block on top) |
| Plain, Keen, Kelp, Compass | Bamboo Staff, Deckhand Baton, ... | keep | (Bamboo Staff is already Nami's first bo look) |

### D5. Santoryu look (owner choice)

Today Phantom Edge = 2 blades in hand + a 3rd FLOATING at the shoulder (our idea, "never in the mouth"). Story look =
the third sword held in the MOUTH. Option A: keep floating. Option B: weld the 3rd blade to the head at the mouth
(WeaponService DRAWN offset on the Head / VoxelHead; PhantomBlade controller hides the floating one). B is a small
code change, no upload.

### D6. Other weapon lines

| Line | Now | Pick |
|---|---|---|
| Hammer (Franky) | Wooden Mallet .. Dockyard Titan, Rivet Hammer, Keelpin Maul | keep (no story hammer) |
| Powder Pouch (Chopper) | Herb Pouch .. Panacea Pouch | keep ; alt Panacea Pouch -> "Rumble Pouch" |
| Fist / Leg Style | see C2 / C7 | |

---

## E. Toki -> Haki (OPTION: the owner named only fruits, skills and weapons)

| Id | Now | Story (Japanese) | Story (English) |
|---|---|---|---|
| (term) | Toki | **Haki** | Haki |
| Conqueror | Conqueror Toki | **Haoshoku Haki** | Conqueror's Haki |
| Armament | Armament Toki | **Busoshoku Haki** | Armament Haki |
| Observation | Observation Toki | **Kenbunshoku Haki** | Observation Haki |
| T_ConquerorRoar | Conqueror's Roar | keep | |
| HUD tags | CONQ / ARM / OBS | keep | |

ตัวเลือก: ใช้ชื่อญี่ปุ่น (Haoshoku) หรืออังกฤษ (Conqueror's Haki) หรือแค่เปลี่ยน Toki -> Haki แล้วคง Conqueror/Armament/Observation.

---

## F. Islands (เกาะ) — IN scope since the owner added "ชื่อเกาะด้วย" (CLAUDE.md 11 Dec) — `Config/Islands.lua` `name`

Island ids, layouts, the baked map and WORLD_VERSION do not change: only `name` (and `subtitle` where noted).
Island names still hide as "???" until found (Charts), so the new names show on the same rules. Step 2 also updates the island banners (IslandBanner text), Charts / World Map labels, the Sea Compass banner and quest / NPC lines that name an island.

| Id | Now | Story name | Note |
|---|---|---|---|
| Daybreak | Daybreak Island | **Dawn Island** | = Luffy's home island (subtitle option: "Foosha Village") |
| ConchBay | Conch Bay | **Shells Town** | = the Marine town of the axe-hand captain |
| Marmalade | Marmalade Town | **Orange Town** | = Buggy's town (our Captain Confetti) |
| Honeyslope | Honeyslope Village | **Syrup Village** | = Usopp / Kuro |
| Barracuda | Barracuda Bistro | **Baratie** | = Sanji's sea restaurant, the armada attack |
| Mikan | Mikan Isles | **Conomi Islands** | = Nami's home (subtitle option: "Cocoyasi Village"; "Arlong Park" would clash with the boss's near-sound name, see G) |
| Epilogue | Epilogue Town | **Loguetown** | = "town of the beginning and the end", Smoker |
| InkwellIsle | Inkwell Isle | **Ohara** | = the scholars' library the World Government burned (matches our archive raid) |
| Whetstone | Whetstone Isle | **Shimotsuki Village** | = Zoro's sword dojo |
| (wall) | Crimson Wall | **Red Line** | = |
| (peak) | Backflow Peak | **Reverse Mountain** | = the gateway to the next sea (Islands RedLine.peakName) |
| (calm sea) | Doldrums | **Calm Belt** | = (Islands CalmName); Leviathan lives there |
| (next sea) | Grand Current | **Grand Line** | ~ a sea name, not an island: OPTION (ask the owner) |
| Rumhold | Rumhold | keep ; alt **Mock Town** | Mock Town = the story's pirate haven (Jaya) |
| BastionRock | Bastion Rock (Navy Branch 167) | keep | Origin island, no single story match |
| SmugglersHollow | Smuggler's Hollow | keep | Origin island (bounty hunters' den) |
| forts | Fort Driftwood / Tidebreak / Gullwatch | keep | |

## G. Monsters + bosses: ORIGINAL names close to the source + LOOKS like the source (owner 11 Dec)

Owner: "ชื่อมอนกับบอสไม่ต้องดีกว่า แต่อยากได้ความใกล้เคียงชื่อเดิมมากขึ้นหรือเอาเอกลักษณ์มาตั้งชื่อ" + "แต่รูปลักษณ์อยากให้เหมือนๆ".
So each monster / boss gets (a) a near-sound name (like Don Kriex for Don Krieg) or (b) a name from the character's
signature trait. Never the exact source name. Its look should resemble the source character. Cards (`Config/Cards`)
follow the chosen name. Ids, `Mon_*` asset ids, Config keys and saves stay.

**Where a look change lives (checked in code, it is NOT always voxel_monsters.py):**
- **Humanoid monsters + bosses** ("voxel char" in the gallery, including the Tidekin fishfolk) are built at RUNTIME by
  `Modules/VoxelChar` from `Config/MonsterLooks.lua` (hair, eyes, mouth, mark, shirt / pants / shoes + colours) plus
  `Config/Accessories` blocks (hats, noses, glasses, held weapons; they are also the items they drop). A look change =
  config edits (+ a new Accessories block or a new Looks hair/shirt style). NO Blender, NO upload. Check: Dev tab ->
  Model Gallery or the gallery render. Old `voxel_monsters.py` humanoid entries are fallbacks only.
- **Animals** ("GLB model": Forest Monkey, Jungle Tiger, Wild Boar, Guard Wolf, Circus Lion, Claw Cat) =
  `tools/blender/voxel_monsters.py` ROSTER -> render preview -> `upload_models.py` -> `Config/Models`.
- **Sea bosses**: Bay Serpent = `tools/blender/serpent.py` (+ voxel_monsters head); Bramblejaw / Lanternmaw =
  `tools/blender/sea_beasts.py`; then upload.

Gallery codes = docs/screenshots/gallery/monsters.png (M) and bosses.png (B).

### G1. Bosses

| Code | Id | Now (Lv, island) | Echoes | Suggested names (pick 1) | Look change |
|---|---|---|---|---|---|
| B18 | BaySerpent | Bay Serpent (12, Daybreak sea) | Lord of the Coast (the Sea King of chapter 1) | **Lord of the Bay** / **Coastlord** | serpent.py: Sea King look: rounder, fleshier head, big lips and small eyes, green-teal skin instead of the blue dragon with horns; upload |
| B5 | BanditChief | Bandit Chief Ragmaw (10, Daybreak) | Higuma the mountain bandit | **Higumo the Bear** / keep **Ragmaw** | MonsterLooks: bigger build, full black beard, scar over the eye, brown cloak, curved sword instead of the club |
| B6 | SpoiledEnsign | Pampered Ensign Velour (16, Bastion Rock) | Helmeppo | **Ensign Helmopp** / keep **Velour** | blond bowl hair (has it), purple coat (has it): add the slit-visor shades, chin forward, thin sabre |
| B10 | AxeCaptain | Axe-Arm Captain (22, Conch Bay) | Axe-Hand Morgan | **Axe-Hand Morgun** / **Ironjaw Mordan** | blond flat-top, steel jaw plate (new Accessories "JawPlate"), NO beard; the axe IS the right hand (Accessories held axe welded to the forearm, hand hidden); Marine coat on the shoulders |
| B8 | BeastTamer | Beast Tamer Bristle (26, Marmalade) | Mohji the beast tamer | **Mojo the Tamer** / keep **Bristle** | hair styled as bear ears (new Looks hair), fur vest, whip in hand (Tamer's Coiled Whip exists) |
| B11 | RingMaster | Circus Ringmaster (30, Marmalade) | Cabaji the acrobat | **Kabaji the Acrobat** / **Unicycle Kabba** | long scarf, swordsman's coat, sword instead of the club; optional unicycle prop |
| B12 | CaptainConfetti | Captain Confetti (32, Marmalade) | Buggy | **Captain Boggy** / **Buggo the Splitting Clown** | big round red nose (has), BLUE hair in long tails (now purple puffs), pirate captain hat with a skull + crossbones (new Accessories hat), orange-red striped coat; knives in hand instead of the club |
| B13 | SilentClaw | Silent Claw Captain (42, Honeyslope) | Captain Kuro | **Captain Kurou** / **Kuroh of a Hundred Plans** | slicked-back black hair, round glasses (Silent Specs exist), black butler suit (has), claws = 5 long blades per hand (has 3: lengthen), drop the cat-ear hat |
| B14 | ArmadaAdmiral | Don Kriex (52, Barracuda) | Don Krieg | keep **Don Kriex** (owner exception) | gold armour (has): bigger pauldrons, black flat-top hair, drop the crown, giant spear-lance (`held`) instead of the sword |
| B15 | DepthsWarden | Depths Warden (58, Mikan dungeon) | Kuroobi (manta-ray fishman) | **Kuroabi the Ray** / **Black-Belt Ray** | Tidekin face as a manta ray (flat wide head, dark skin), karate gi with black belt, empty hands (fish-man karate) instead of the trident |
| B16 | SawtoothOverlord | Sawtooth (62, Mikan) | Arlong | **Arlung** / keep **Sawtooth** | long serrated saw NOSE (new Accessories nose block), blue skin (has), dark hair (has), flowered shirt + straw hat, Kiribachi saw-sword in hand |
| B17 | MistCommodore | Mist Commodore (72, Epilogue) | Smoker | **Commodore Smokar** / **White Plume** | white slicked-back hair, no beard, two cigars in the mouth (new Accessories), fur-trimmed jacket over a bare chest, long jitte (Seastone Jitte block) instead of the sword |
| B7 / B9 | IronreedTwin / IronreedPhantom | Master Ironreed (20 / 38, Whetstone) | Koshiro (Zoro's master) | **Master Koshiru** / keep **Ironreed** | glasses, grey hair tied back, kimono instead of the shirt |
| B1 | GullBoss | Squall the Gull Boss (5, Origin island) | — (no source) | keep | |
| B2 | HulkWarden | Warden Grimbolt (5, Origin island) | (prison warden, loosely Hannyabal / Magellan) | keep, or **Warden Hanyaball** | optional |
| B3 | TombDigger | Old Mott the Digger (5, Origin island) | (loosely Mont Blanc Cricket, the gold diver) | keep, or **Old Cricket-Mott** | optional |
| B4 | WharfKing | Wharf King Nibbs (5, Origin island) | (loosely Captain Nezumi, the rat Marine) | keep, or **Wharf King Nezzum** | optional |
| B19 | BeastBramblejaw | Bramblejaw (64, sea beast) | a Sea King | keep | |
| B20 | BeastLanternmaw | Lanternmaw (70, sea beast) | a Sea King | keep | |
| B21 | FortCore | Giant Signal Conch (80, guild war) | — | keep | |
| B22 | Leviathan | Leviathan (99, Doldrums) | a Calm Belt Sea King | **Calm Belt King** / keep | optional |

### G2. Regular monsters (grunt crews of each arc)

| Code | Id | Now (Lv) | Echoes | Suggested names | Look change |
|---|---|---|---|---|---|
| M1, M7, M8 | ForestMonkey, JungleTiger, WildBoar | animals (1-6) | Dawn Island wildlife | keep | |
| M9 | MountainBandit | Mountain Bandit (8) | Higuma's bandits | **Higumo Bandit** / keep | add the cloak + curved sword of the boss |
| M10 / M12 | MarineRecruit / MarineRifleman | Rogue Marine Recruit / Rifleman (12-17) | Morgan's Marines | **Morgun's Recruit / Rifleman** | keep look |
| M11 | GuardWolf | Guard Wolf (14) | — | keep | |
| M14 | ClownGrunt | Clown Pirate Grunt (21) | Buggy Pirates | **Boggy Pirate Grunt** | blue + red clown paint, striped shirt |
| M15 | CircusAcrobat | Circus Acrobat (24) | Buggy's circus | **Boggy Circus Acrobat** | keep |
| M16 | CircusLion | Circus Lion (27) | Richie (Mohji's lion) | **Ritchy the Lion** / keep | voxel_monsters.py: bigger mane, upload |
| M17 | NightCatPirate | Night Cat Pirate (31) | Black Cat Pirates | **Kurou's Cat Pirate** / keep | keep |
| M18 | HypnoThug | Hypnotized Thug (34) | thugs under Jango's hypnosis | **Jingo's Thug** | heart-shaped shades (Hypno Goggles -> heart lenses), chakram ring in hand |
| M19 | ClawCat | Claw Cat Brawler (37) | Sham + Buchi (Nyaban Brothers) | **Nyaban Brawler** / **Meowban Brawler** | voxel_monsters.py: upright cat-man stance is a rig change: keep the cat, recolour only |
| M20 | ArmadaRaider | Armada Raider (41) | Krieg Pirates | **Kriex Armada Raider** | keep |
| M21 | StarvedPirate | Starved Pirate (44) | Gin's starving crew | **Gyn's Starved Pirate** | black cap + tonfas (two `held` clubs) |
| M22 | ArmoredGunner | Armored Gunner (47) | Pearl ("Iron Wall") | **Iron-Wall Perl** (as a rank) / keep | round shield plates on the chest and arms |
| M23 | SharkfolkBrawler | Sharkfolk Brawler (52) | Arlong Pirates fishmen | **Arlung Pirate Brawler** | keep |
| M24 | SawfolkRaider | Sawfolk Raider (55) | Arlong Pirates | **Arlung Pirate Raider** | keep |
| M25 | OctofolkBrute | Octofolk Brute (58) | Hatchan (octopus, six swords) | **Hatcho the Six-Arm** / keep | extra arms are a rig change: 2 swords instead of the club + the octopus hat |
| M26 | BountyHunter | Bounty Hunter (61) | Johnny + Yosaku | **Jonny-and-Yasak Hunter** / keep | sunglasses (Johnny) or bandana (Yosaku), katana |
| M27 / M28 | MarineElite / MistSoldier | Elite Marine / Mist Squad Soldier (64-67) | Smoker's Marines | **Smokar's Elite / Mist Squad** | keep |
| M13 | RoninDuelist | Wandering Duelist (18, Whetstone) | — | keep | |
| M2-M6 | DockRat, GullThief, HulkJailer, NavyRaider, TombRobber | Origin-island mobs (2-3) | — | keep | |

Open question for the owner: per boss pick the near-sound name, the trait name, or keep ours.

## H. NOT in scope yet (names only, so the owner can widen it)

- **NPCs / legends**: Captain Hollowmere, Commodore Brasswell, Granny Rind, Nanny Clove, Old Gaff, Old Grabhand,
  Old Varn, One-Horn, Quartermaster Silt, 'Gullet' Jim, the island Guides, Council Elders (Depths / Embers / Iron /
  Mist / Storms).
- **Factions / titles / world**: Marines, Pirates & Outlaws, Townsfolk, Iron Armada, The Four Crowns, Seven Sea Lords,
  Tidekin, Beastkin, Grand Current, World Government (already owner exception).
