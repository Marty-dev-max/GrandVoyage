# รายการคำค้นหาเสียง (Sound Keywords)

ระบบเสียง 0.1.329-remake ทุกเสียงอยู่ในไฟล์ `src/shared/Config/Sounds.lua` (1 key = 1 เสียง)

## วิธีใส่ id
1. ใน Studio เปิด **Toolbox -> Audio** หรือเข้าเว็บ create.roblox.com/store/audio
2. ค้นด้วยคำภาษาอังกฤษในตาราง กดฟังก่อน แนะนำเสียงของ **ProSoundEffects** หรือ **APM**: ใช้ได้ทุกเกม (licensed)
3. คลิกขวาที่เสียง -> **Copy Asset ID**
4. เปิด `Sounds.lua` หาบรรทัด `add("<Key>", ...)` แล้วเปลี่ยน `id = TODO` เป็น `id = "rbxassetid://<เลข>"`
   เช่น `add("Dash", "SFX", 0.45, "", { id = "rbxassetid://9126229255", vary = 0.06, ... })`
5. Rojo sync -> Play: ได้ยินเสียงใหม่ทันที

ห้ามเดาเลข id เด็ดขาด: id ที่เดามาจะไม่มีเสียง หรือเกมไม่มีสิทธิ์ใช้
key ที่ยังเป็น `rbxassetid://0` จะไม่มีเสียงและไม่มี error ใน Output
ระหว่างที่ยังไม่ได้ใส่ id เกมจะเล่นเสียงเดิมแทน
0.1.386: ทั้ง 10 key ใส่ id จริงของ ProSoundEffects แล้ว (ใช้ได้ทุกเกม) ถ้าฟังแล้วไม่ชอบ ค้นคำในตารางแล้วเปลี่ยนเลขได้เลย

**2D** = เสียง UI ได้ยินเท่ากันทุกที่ / **3D** = เสียงออกจากตัวละครหรือจุดที่ใช้สกิล ยิ่งไกลยิ่งเบา

## ต่อสู้ + Toki (ต่อย ฟัน ปัดป้อง ฮาคิ)

| Key | ใช้ | คำค้นหา (Toolbox > Audio) | สถานะ / ตอนนี้เล่น |
|---|---|---|---|
| `PunchHit` | 3D | punch impact, body hit punch | มี id แล้ว (เปลี่ยนได้) |
| `PunchHeavy` | 3D | heavy punch impact, strong hit thud | มี id แล้ว |
| `Whoosh` | 3D | punch whoosh swing, fast swing air | มี id แล้ว (เสียงเหวี่ยงหมัด) |
| `Slash` | 3D | sword slash swing whoosh, blade swing | มี id แล้ว (เสียงเหวี่ยงดาบ) |
| `SliceHit` / `SliceCut` | 3D | sword slice hit, blade cut flesh | มี id แล้ว |
| `ParryClash` | 3D | sword clash metal parry, blade clang ring | ใส่แล้ว (0.1.386): Sword Impact 202 (9119747138) |
| `TokiArmament` | 3D | power up armor activate, dark energy harden | มี id แล้ว (เปิดเกราะ Toki) |
| `TokiObservation` | 3D | magic shimmer sense, sixth sense tone | มี id แล้ว |
| `Evasive` | 3D | dodge whoosh, quick evade swoosh | มี id แล้ว (หลบด้วยสัมผัส) |

ต่อย / ฟัน / เหวี่ยง มี `vary` คือสุ่ม pitch ±6-8% ทุกครั้ง ตีซ้ำแล้วเสียงไม่ซ้ำกัน

## ผลปีศาจ (ชาร์จ ปล่อยธาตุ กระแทกพื้น)

| Key | ใช้ | คำค้นหา | สถานะ / ตอนนี้เล่น |
|---|---|---|---|
| `FruitCharge` | 3D | power charge up energy, magic charge rising | ใส่แล้ว (0.1.386): Power Up Sweeteners 8 (9117887793) |
| `FireRelease` | 3D | fire burst whoosh, flame blast | ใส่แล้ว (0.1.386): Pyro Fire Ball Burst 7 (9117985933) |
| `IceRelease` | 3D | ice freeze crack, frost magic burst | ใส่แล้ว (0.1.386): Ice Freeze Large Piece Crackles Liquid Nitro (9125611419), ยังไม่มีผลน้ำแข็งที่เรียกใช้ |
| `LightningRelease` | 3D | electric zap lightning strike, thunder bolt magic | ใส่แล้ว (0.1.386): Lightning Flashes Quick Electrical Bursts 21 (9116276946) |
| `LightRelease` | 3D | light beam laser shimmer, holy magic shine | ใส่แล้ว (0.1.386): Magic Whooshes Pass Bys Metallic Shimmering (9125647212) |
| `GroundSlam` | 3D | ground slam impact explosion, earth smash heavy | ใส่แล้ว (0.1.386): Sandy Whoosh Impact Big Earth Crumble Groan (9125893684), เฉพาะ Bounce Axe + Flame Pillar |
| `ChargeUp` | 3D | charge up hum | มี id แล้ว (มอนสเตอร์ง้างตี, ชาร์จหมัดหนัก) |
| `Explosion` / `FinisherBoom` | 3D | explosion boom, impact boom | มี id แล้ว |

## การเคลื่อนที่

| Key | ใช้ | คำค้นหา | สถานะ / ตอนนี้เล่น |
|---|---|---|---|
| `Dash` | 3D | fast whoosh dash, quick swoosh air | ใส่แล้ว (0.1.386): Whoosh Fast Swish By 1 (9120718279) |
| `SkyStep` | 3D | air jump puff, double jump whoosh | ใส่แล้ว (0.1.386): Cloth Whooshes Pass Bys Light And Air Wind 1 (9113840530), ยังไม่มีท่ากระโดดกลางอากาศที่เรียกใช้ |

## UI + ระบบ

| Key | ใช้ | คำค้นหา | สถานะ / ตอนนี้เล่น |
|---|---|---|---|
| `UIClick` | 2D | button click, ui click soft | มี id แล้ว |
| `UIOpen` / `UIClose` | 2D | menu open whoosh, ui pop open / menu close | มี id แล้ว |
| `FruitEat` | 3D | eating fruit bite crunch, apple bite chew | ใส่แล้ว (0.1.386): Apple Chew 1 (9113138343) |
| `LevelUp` | 3D | level up fanfare, achievement chime | มี id แล้ว |

## สำหรับโค้ด (SoundManager = `Controllers/Audio.lua`)
- `Audio.Play2D(key)`: เสียง UI / แจ้งเตือน
- `Audio.Play3D(key, at)`: `at` = Vector3 หรือ Part / Model (เสียงตามตัวไป)
- `Audio.PlayVaried(key, 0.1)`: สุ่ม pitch ±10%
- `Audio.Pick(newKey, oldKey)`: เล่น key ใหม่เมื่อมี id แล้ว ถ้ายังไม่มีเล่นของเก่า
- ยังใช้ `Sound` เดิม ไม่เปลี่ยนเป็น AudioPlayer / AudioEmitter เพราะแถบปรับเสียงใน Settings, เสียงอู้อี้ใต้น้ำ และ EQ ลดเสียงแหลม
  ทำงานผ่าน SoundGroup ทั้งหมด และ Roblox ยังไม่ deprecate `Sound`
