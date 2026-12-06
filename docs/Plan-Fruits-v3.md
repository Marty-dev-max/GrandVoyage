# แผนผลไม้ต้องสาป v3 (R7) — รอเจ้าของอนุมัติ (6 ธ.ค. 2026)

> ที่มา: `docs/Plan-Remake.md` ข้อ 8 (+ ข้อ 2 ตรวจชื่อ IP), `docs/Plan-Fruits-v2.md` (ท่า + FX ของ 6 ผลที่ทำแล้ว),
> `docs/Plan-Toki.md`, `docs/Plan-Talents-v2.md`, `docs/Plan-SkillTree.md` และโค้ดปัจจุบัน (0.1.103-remake)
> หลักเดิมที่ยังใช้: ผลไม้เป็น "ชั้นพลัง" แยกจากอาวุธ, กินได้ทีละลูก, ว่ายน้ำไม่ได้, แพ้ Seastone, ชื่อทุกอย่างเป็นของเราเอง
> แผนนี้เป็นเอกสารเท่านั้น: เลนที่สร้างคือ **S4** รอบ 2 ของ `docs/Plan-Sessions.md` (หลังเจ้าของตอบคำถามท้ายเอกสาร)

## 0. ตอนนี้มีอะไรแล้ว (อ่านจากโค้ด)

| ระบบ | สถานะในโค้ด | ไฟล์ |
|---|---|---|
| ผล 6 ลูก ท่าละ 4 (Bounce 5 + ร่าง Gear 2/3/4 ในวงล้อกด X ค้าง), พาสซีฟ, Space passive (บิน / บันได / สเก็ต / Slingshot) | ✅ | `Config/Fruits`, `Controllers/FruitFX` (2,500 บรรทัด), `Controllers/Combat` (วงล้อร่าง) |
| ชนิดผล | ยังเป็น `type = "Paramecia" / "Logia"` + ข้อความพาสซีฟ "(Logia)" (หนี้ IP) | `Config/Fruits` |
| Fruit Mastery ของผล (Lv 1-100) | EXP ต่อการกดท่า 2 + ต่อการฆ่า 6; ปลดท่าที่ 1 / 10 / 25 / 50 (Balloon 35, Gear 3 = 75, Gear 4 = 100) | `FruitService.GainMastery`, `Fruits.Mastery` |
| สเตตัส FRU (Fruit Mastery ของชุดสเตตัส 300) | ✅ ดาเมจท่าผลใช้ `fruitAtk` = FRU x3 + เลเวล + อาวุธ | `Formulas` บรรทัด ~353 |
| ผลบวกสเตตัส 2 ตัว (หลัก +10 / รอง +5 ตาม Mastery) | ✅ | `Fruits.StatsFor` |
| ร่าง Logia (มอนไม่มี Toki ตีผ่าน), ยางสะท้อนกระสุน, Split กันของมีคม, Slick ลื่น | ✅ แต่ **กับมอนเท่านั้น** (PvP ไม่มีผล) | `CombatService.fruitBody` |
| ดาเมจท่าผลทุกท่าเป็นประเภท Element | ✅ | `CombatService` บรรทัด ~597 |
| Willpower (WIL) | มีในสเตตัส แต่ **ยังไม่ต้านผลไม้เลย** (ตอนนี้ใช้แค่ลุกจากการล้ม `WillPerWil`) | `GameConfig` |
| Seastone | ✅ เฉพาะ Marine: PvP โอกาสผนึกผล 20-35% 3 วิ, กุญแจมือ; คนกินผลใส่ไม่ได้ | `FruitService.TrySeastone`, `Items` SeastoneBracer / Shackle |
| ที่มาของผล | ต้นไม้สุ่มเกาะทุก 45 นาที (อยู่ 15 นาที, รู้ตำแหน่งเฉพาะคนมี Fruit Notifier), จมเรือ NPC 0.1-1%, Captain's Chest 0.5%, MVP บอส 2% | `Fruits.Drops`, `FruitService.SpawnTreeFruit` |
| กินผลใหม่ | ผลเก่าหาย Mastery เริ่ม 1 ใหม่ | `FruitService` "EatFruit" |
| Talent กับผล | มีแค่การ์ดบวก FRU / Element ในสาย Tidecaller (Salt Spark, Riptide, Maelstrom ...) ไม่มีการ์ดดัดแปลงท่า | `Config/Talents` |
| Skill Tree | ท่าผล / Toki / Mastery **ไม่มีโหนด** | `Config/SkillTree` (`NodesFor` คืนว่าง) |
| สถานะผิดปกติบนผู้เล่น (ไฟไหม้ / พิษ) | ยังไม่มี (มีแค่บนมอน `applyDot`) | ทำในแผนเรือ `docs/Plan-Ships-v3.md` เฟส N1 |
| ผลสาย Beast | ยังไม่มีสักลูก | - |

## 1. 3 สาย: Body / Element / Beast

ชื่อสายตาม `Plan-Remake.md` ข้อ 2 (แทน Paramecia / Logia / Zoan ที่เป็นของวันพีซ) โค้ดเปลี่ยน `type` เป็น `line`

| สาย | ผลไม้ | ลักษณะร่วมของทั้งสาย (ใหม่ใน v3) | จุดอ่อนของสาย |
|---|---|---|---|
| **Body** (ร่างกายเปลี่ยน) | Bounce (Secret), Shield / Ward (Epic), Split (Epic), Slick (Rare) | **ต้านดาเมจกายภาพ 1 แบบของตัวเอง** (Bounce = Blunt + กระสุน, Split = Slash, Slick = Blunt ตอน Slip Away, Shield = ทุกอย่างจากด้านหน้าตอนตั้งกำแพง) ใช้ได้ทั้งกับมอนและ **PvP** (v2 มีแค่มอน); ท่าเน้นคุมตัว / ดึง / ผลัก | ดาเมจ Element ที่รับ +10% |
| **Element** (กลายเป็นธาตุ) | Blaze (Mythic), Haze (Legendary) | **ร่างธาตุ**: มอนที่ไม่มี Toki ตีผ่าน (มีแล้ว) + **PvP มีโอกาสตีผ่าน** ตามสูตร Willpower (ข้อ 4); ท่าติดสถานะ (ไฟไหม้ / ควันตาบอด) | Seastone, Armament Toki, อยู่ในน้ำ = ร่างธาตุหาย |
| **Beast** (แปลงร่างสัตว์) | ใหม่ 1 ลูก (ข้อ 1.1) | **3 ร่าง** สลับในวงล้อ X ค้าง (คนปกติ / ครึ่งสัตว์ / สัตว์เต็มตัว) + **เกจสัญชาตญาณ (Feral)** เต็มแล้วแรงขึ้นแต่คุมยาก | ร่างเต็ม = ใช้อาวุธไม่ได้, Willpower ต่ำ = คลั่งเอง (ข้อ 4) |

ประเภทดาเมจของท่าผล (เสนอ): ตอนนี้ทุกท่าเป็น Element → v3 ให้ตามธรรมชาติของท่า (Bounce / Shield / Slick = Blunt,
Split = Slash (Phantom Hand = Pierce), Element = Element, Beast = ตามสัตว์) จะได้แพ้ทางตามเกราะมอน (Slash / Blunt / Pierce /
Element ที่เจ้าของเลือก 27 พ.ย.) เหมือนอาวุธ ไม่ใช่ Element ทุกท่า

### 1.1 ต้องมีผล Beast ไหม: เสนอ **มี 1 ลูกในทะเล 1**

เหตุผล: ถ้าไม่มีเลย สาย Beast เป็นแค่ชื่อในเมนู และระบบร่าง / เกจ Feral ต้องทำก่อนทะเล 2 อยู่ดี; ทะเล 2 ค่อยเพิ่มอีก 2-3 ลูก
(Plan-Toki เคยวาง "ผลสัตว์ (ทะเล 2)" ไว้แล้ว) โมเดลเป็น voxel แบบมอน (ทำด้วย `tools/blender/voxel_monsters.py` ได้เลย)

ตัวเลือก (ชื่อของเราเอง ห้ามสัตว์ที่วันพีซใช้ชื่อแบบซ้ำคำแล้ว เช่น นก หมา แมว วัว ม้า ช้าง งู มังกร ค้างคาว แมงมุม ตุ่น):

| ตัวเลือก | สัตว์ | ฟีล | ท่า (ร่าง) |
|---|---|---|---|
| **A. Pincer Pincer no Mi** (แนะนำ) | ปูยักษ์แนวปะการัง | แทงก์บุก: ก้ามหนีบ ทุบ เดินข้าง กระดองกันหน้า | หนีบแล้วเหวี่ยง, ก้ามทุบพื้น, พุ่งข้าง, กระดองตั้งรับ (Block แรงขึ้น); Mastery 75 = "Tidal Clamp" หนีบค้างพาลากไปกับตัว |
| B. Tusk Tusk no Mi | วอลรัส | บุกหนัก: งาแทง พุ่งไถลท้อง | พุ่งท้องไถล, งาสับ, คำรามข่ม, ตัวหนาทนหนาว |
| C. Ink Ink no Mi | หมึกยักษ์ | คุมฝูง: 8 หนวดรัด พ่นหมึก | หนวดรัดหลายตัว, หมึกบังตา, ดูดเกาะผนัง |

ปู (A) เข้ากับโลกทะเล + voxel (ทรงเหลี่ยม) + มีสัตว์เลี้ยง Fortress Crab อยู่แล้ว (ธีมเดียวกัน) และไม่มีผลไหนเป็น "แทงก์บุกประชิด"
ความหายาก Epic น้ำหนักสุ่ม 18 (ปรับตารางสุ่มให้รวมเท่าเดิม)

**กลไกสาย Beast (ใช้กับทุกผล Beast ในอนาคต)**
- ร่างคนปกติ: ได้แค่พาสซีฟเล็ก (สเตตัสบวก) ใช้อาวุธ + Weapon Arts ได้ปกติ
- ร่างครึ่งสัตว์ (Mastery 1): ท่าผลใช้ได้, ถืออาวุธได้แต่ท่าอาวุธ -20%, HP +15%
- ร่างเต็ม (Mastery 30): ตัวใหญ่ x1.6, HP +40%, Posture +50%, ใช้อาวุธไม่ได้ (M1 = ท่าตีของสัตว์), ช้าลงนิด ปีนไม่ได้
- เกจ Feral: เติมจากการตีและการโดนตีในร่างครึ่ง / เต็ม; เต็ม = "Feral Surge" 12 วิ (ดาเมจ +25%, ไม่ล้มจากท่าเบา)
  ถ้า Willpower ต่ำกว่าเกณฑ์ (ข้อ 4) มีโอกาส "คลั่ง" = ตีเป้าใกล้สุดเอง 1.5 วิ (รวมพวกเดียวกันถ้า PvP เปิด)

## 2. Mastery ปลดท่า (กินแล้วได้แค่พื้นฐาน)

### 2.1 ตารางปลดใหม่

| Fruit Mastery | ปลด |
|---|---|
| 1 (กินแล้ว) | ท่า 1 + ลักษณะของสาย (ร่างธาตุ / ต้านกายภาพ / ร่างครึ่งสัตว์) |
| 10 | ท่า 2 |
| 20 | Space passive (Blaze / Haze บิน, บันไดบาเรีย, Slick Skate, Slingshot Launch) — ตอนนี้ได้ทันทีที่กิน |
| 30 | ท่า 3 (Beast: ร่างเต็ม) |
| 50 | ท่า 4 (Bounce: Pump Up = Gear 2) |
| 75 | **ท่า Mastery ใหม่ 1 ท่าต่อผล** (ข้อ 2.3) (Bounce: Gear 3 ตามเดิม แต่ได้ท่า + FX ของตัวเอง) |
| 100 | ปลดภารกิจ **Awakening** (ข้อ 3) (Bounce: Gear 4 ย้ายมาเป็นร่าง Awakening) |

ของที่ปลดไปแล้วในเซฟไม่ถูกล็อกกลับ (คนที่มีท่า 3 ตอน Mastery 25 อยู่แล้วยังใช้ได้)

### 2.2 ได้ EXP Mastery ยังไง (ฝึกจริง ไม่ใช่กดลม)

- ตอนนี้: กดท่า = 2 EXP แม้ไม่โดนอะไร → กดลมรัวๆ ขึ้น Mastery ได้
- v3: **ท่าโดนเป้าจริง** = 1 EXP ต่อเป้า (สูงสุด 3 เป้าต่อท่า), ฆ่าด้วยท่าผล = 6, ตีบอส x2, PvP x2;
  มอนเลเวลต่ำกว่าเรา 10+ = ได้ 1/4 (กันฟาร์มมอนอ่อน); กดลมไม่ได้อะไร
- **ข้อมูลเดิมที่ต้องตัดสินใจ**: ตัวเลข Base 20 + 4 ต่อเลเวล = รวม ~21,800 EXP ถึง 100 → ประมาณ 25-35 ชม. ใช้ท่าผลจริง (เสนอคงไว้)

### 2.3 ท่า Mastery 75 (ใหม่ 5 ท่า + Gear 3 ทำท่าเอง)

| ผล | ท่า | ทำอะไร |
|---|---|---|
| Bounce | Gear 3 (มีแล้ว เป็นแค่บัฟ) | ทำท่า + FX ของตัวเอง: หมัดยักษ์เป่าลมเข้ากระดูก, ฟาดพื้นเป็นวงคลื่น (งานค้างจาก progress.md) |
| Blaze | **Cinder Rain** | ชี้จุด: ฝนเถ้าไฟตกเป็นแนวยาว ติดไฟไหม้ |
| Haze | **Smoke Cage** | วงควันรอบเป้า: ศัตรูข้างในออกไม่ได้ 3 วิ (ชนขอบเด้งกลับ) |
| Shield | **Prism Lance** | หอกบาเรียใสพุ่งทะลุแนวตรง ทิ้งกำแพงเล็กไว้ปลายทาง |
| Split | **Sky Hurl** | มือลอยไปคว้าศัตรู ยกขึ้นฟ้าแล้วทุ่มลงพื้น |
| Slick | **Ricochet Slide** | ไถลกระเด้งไปชนศัตรูต่อกันได้ 5 ตัว |
| Pincer (Beast) | **Tidal Clamp** | หนีบศัตรูค้าง ลากไปกับตัว 3 วิ แล้วเหวี่ยง |

### 2.4 Fruit Points + Skill Tree ของท่าผล

- ตอนนี้ท่าผลไม่มีโหนด Skill Tree เลย → v3 ให้มีเหมือนท่าอาวุธ (4-6 โหนดต่อท่า, `SkillTree.NodesFor` สร้างให้อัตโนมัติ)
  แต่จ่ายด้วย **Fruit Points** (ไม่ใช่ skill point ของเลเวล): ได้ 1 แต้มทุก 5 Fruit Mastery = รวม 20 แต้ม
- ท่า 5 ท่า x ~7 แต้มต่อท่า = ต้องใช้ ~35 แต่มีแค่ 20 → ต้องเลือกว่าจะเก่งท่าไหน (บิลด์ต่างกันแม้ผลเดียวกัน)
- กินผลใหม่ = แต้มและโหนดของผลเก่าหาย (ตามกฎ "ผลเก่าหายถาวร" ตอนนี้ — ดูคำถามข้อ 5)

## 3. Awakening (ปลุกพลัง)

- เงื่อนไข: Fruit Mastery 100 + เลเวลตัวละคร 60
- **ภารกิจ "Heart of the Fruit"**: ได้ไอเทมนำทาง (Seed of the Heart) ไปเกาะลับ (เสนอ: ใต้ Backflow Peak หรือถ้ำใน Daybreak ที่ S6 วางไว้)
  สู้ **Fruit Shade** = เงาของตัวเราที่ใช้ผลเดียวกัน (ท่าเดียวกับเรา AI ใช้ MobBrain), ชนะ = Awakened (ห้ามเรียก "Echo": ชื่อระบบ Deepwoken)
- **โหมด Awakening**: เกจเติมจากท่าผลที่โดน + โดนตี; เต็มแล้วเลือกในวงล้อ X = 20 วิ (คูลดาวน์ 120 วิ):
  พาสซีฟแรงขึ้น + ทุกท่าเป็นร่างปลุกพลัง (ใหญ่ขึ้น / มีผลเสริม) + ท่าปิดฉาก 1 ครั้งต่อโหมด
- ไม่ใช้ไอเดีย "เปลี่ยนพื้นรอบตัวเป็นเนื้อผล" (เป็นการปลุกพลังแบบวันพีซ) ใช้ "ร่าง" ของเราแทน:

| ผล | ร่าง Awakening | เด่น |
|---|---|---|
| Bounce | Gear 4 (ข้อยกเว้นชื่อของเจ้าของ 4 ธ.ค.) | เด้งอยู่กับที่ ตีหนักเร็ว ทนท่าเบา |
| Blaze | **Sunborn** | บินทิ้งทางไฟ, ใครตีประชิดโดนไฟไหม้, Blaze Fist แตกเป็น 3 |
| Haze | **Fogbank** | ทุ่งควันตามตัว: ศัตรูข้างในพลาด 30%, ไกลเกิน 40 studs มองไม่เห็นเรา |
| Shield | **Bastion** | โดมเดินตามตัว, กำแพงสะท้อนกระสุน |
| Split | **Swarm** | ชิ้นส่วนวนรอบตัวตีอัตโนมัติ, Rocket Forearm ยิงสองแขน |
| Slick | **Frictionless** | ทุกฮิตที่โดนมีโอกาส 30% ลื่นผ่าน (ทุกประเภท), สเก็ตทิ้งน้ำมันตลอดทาง |
| Pincer | **Colossus** | ร่างเต็มใหญ่ x2.2, กระดองสะท้อนท่าเบา |

## 4. Willpower ต้านผลไม้

ใช้สเตตัส TOTAL (เหมือนหน้าต่าง Stats) เทียบ Willpower ของคนโดน กับ FRU ของคนใช้ผล (`d = WIL ผู้โดน − FRU ผู้ใช้`)

| ผล | สูตร (เสนอ, อยู่ใน `Fruits.Will`) | ตัวอย่าง |
|---|---|---|
| ลดดาเมจท่าผล | ถ้า d > 0: ลด `min(30%, d x 0.6%)` | WIL 80 vs FRU 40 → ลด 24% |
| ลดเวลาคุมตัว (ดึง / รัด / ช้า / มึน / ผลัก / ขังในควัน) | `x (1 − min(60%, d x 1.2%))`; d ≥ 60 = ไม่โดนคุมเลย ("UNMOVED") | WIL 100 vs FRU 30 → ไม่โดนดึง |
| ร่างธาตุใน PvP (ใหม่) | โอกาสตีผ่าน `clamp((FRU ผู้โดน − WIL ผู้ตี) x 0.8%, 0, 40%)`; เป็น 0 ถ้าคนตีมี Armament Toki / Seastone / อยู่ในน้ำ | FRU 90 vs WIL 30 → ผ่าน 40% |
| Beast คุมตัวเอง | WIL ตัวเอง < 25 + Mastery/4 = มีโอกาสคลั่งตอน Feral Surge | Mastery 60 ต้อง WIL ≥ 40 |
| มอน / บอส | บอส = ลดเวลาคุมตัวจากผล 50% ถาวร, `def.toki` = ไม่โดนร่างธาตุหลบ (มีแล้ว) | - |

- เห็นผลชัด: ข้อความ "RESISTED" สีม่วงเหนือหัว + เสียงสั้น (FX ใหม่ `WillResist`) และหน้าต่าง Stats อธิบาย WIL ว่า "ต้านผลไม้"
- ทำให้ Willpower มีค่ากับทุกบิลด์ (โดยเฉพาะสายไม่กินผล ข้อ 7) โดยไม่ต้องมีปุ่มใหม่

## 5. การ์ด Talent ดัดแปลงท่าผล

กลุ่มการ์ดใหม่ `group = "fruit"` (ข้าง path / origin / weapon / mastery ของ Talents v2): ขึ้นในกองสุ่มเฉพาะคนที่กินผลนั้นอยู่
+ ถึง Mastery ที่กำหนด; เปลี่ยนผล = การ์ดเก่า "หลับ" (ยังอยู่ในเซฟ แต่ไม่มีผล เหมือนการ์ด Weapon Arts ตอนไม่ถืออาวุธ)
โค้ด: การ์ดมี `fruit = "Blaze"`, `mod = { F_FireFist = { ... } }` → `CombatService` รวมค่า mod เข้ากับท่าตอนกด (ทางเดียวกับโหนด M ของ Skill Tree)

| ผล | การ์ด 4 ใบ (Common → Epic) |
|---|---|
| Blaze | Scorched Path (Blaze Fist ทิ้งทางไฟ 4 วิ) · Wandering Twister (Flame Twister ลอยตามศัตรู +40% เวลา) · Swarmlight (ลูกไฟ +3 ลูก ติดไฟไหม้) · Kindled Heart (บินกิน SP −40% ลงพื้นแล้วระเบิดไฟ) |
| Haze | Choking Fist (Smoke Fist ทำศัตรูพลาด 30% 3 วิ) · Lingering Fog (ม่านควัน +3 วิ + ช้า 30%) · Long Grip (Smoke Grip +12 ระยะ ดึง 2 ตัว) · Vanishing Act (ท่า 4 จบแล้วล่องหนต่อ 2 วิ) |
| Bounce | Long Arm (ท่า 1 +40% ระยะ) · Snapback (Recoil Cannon ชนกำแพง = มึน) · Hard Rubber (ท่าพองตัว กันการผลักด้วย) · Overpump (Pump Up +5 วิ แต่เสีย HP ต่อวิ) |
| Shield | Mirror Wall (Barrier Wall สะท้อนกระสุน) · Long Stair (บันไดอยู่ 2 เท่า) · Shatter Dome (ปล่อยโดม +60% + ช้า) · Ricochet Ward (ท่า 1 เด้งไปโดนตัวที่ 2) |
| Split | Homing Fist (Rocket Forearm เลี้ยวตามเป้า) · Many Blades (Phantom Hand +2 แทง + เลือดไหล) · Spoked Runner (Split Runner ทำมึน 0.5 วิ) · Loose Pieces (Split Body หลบ Pierce ได้ 25% ด้วย) |
| Slick | Long Slide (Slick Slide ไกล +50%) · Flashpoint (แอ่งน้ำมันติดไฟได้จากไฟทุกชนิด รวม Blaze ของเพื่อน) · Undertow Spin (Slick Spin ดูดเข้าแทนผลัก) · Glide (สเก็ตเร็ว +20% ไม่กิน Stamina) |
| Pincer | Iron Grip (หนีบนานขึ้น) · Shell Bash (Block สำเร็จ = ดีดกลับ) · Sidewinder (พุ่งข้าง 2 ครั้ง) · Deep Molt (ร่างเต็ม HP +15%) |

การ์ดของสาย (ผลไหนในสายก็ได้, Rare-Epic): Body: **Iron Flesh** (ต้านกายภาพของสาย +10%), **Second Skin** (หลังใช้ท่าผล 1 วิไม่เสีย Posture) ·
Element: **Kindling** (สถานะจากท่าธาตุนานขึ้น 50%), **Formless** (ร่างธาตุ PvP +10%) · Beast: **Wild Blood** (Feral เติมเร็ว 30%), **Tamed Beast** (คิด WIL +20 ตอนเช็คคลั่ง)
รวม 28 + 6 = **34 ใบ** ใช้ไอคอน `tal_<Id>` ของตัวเองตามกฎ Talents v2 (ทำไอคอนในเลน Assets ได้)

## 6. จุดเกิดผล + ดรอปบอส

| แหล่ง | ตอนนี้ | v3 (เสนอ) |
|---|---|---|
| ต้นไม้สุ่ม | ทุก 45 นาที กลางเกาะสุ่ม รัศมี 25-75% | **จุดลับ (Fruit Spots)**: เกาะละ 3-5 จุดที่ซ่อน (ยอดหน้าผา, ถ้ำ, หลังน้ำตก, ท้องเรือซาก, ใต้รากไม้ใหญ่) ทุก 45 นาทีเลือก 1 จุดในเซิร์ฟ; ผลส่องแสง + เสียงหึ่ง (`FruitSonarLoop` รออัปโหลดในเลน S1) ได้ยินในระยะ 60 studs |
| ข่าวลือ | ทุกคนรู้ว่า "มีผลเกิด", เฉพาะคนมี Fruit Notifier รู้เกาะ | ทุกคนรู้ว่ามี + **คำใบ้ 1 ประโยค** จากเจ้าของโรงเตี๊ยม ("กลิ่นหวานลอยมาจากหน้าผาเหนือของ ...") ต่อจากระบบคำใบ้ Legends; Fruit Notifier = เกาะ + ลูกศร (เหมือนเดิม) |
| ผลเน่า | หายหลัง 15 นาที | เหมือนเดิม แต่ 3 นาทีสุดท้ายผลเริ่มเหี่ยว (สีคล้ำ แสงกะพริบ) ให้รู้ว่าใกล้หาย |
| ดรอปบอส | MVP 2% ทุกบอส | ดรอปส่วนตัว (ระบบ 0.1.52) ตามเลเวลบอส: Lv < 30 = 1%, 30-50 = 2%, 50+ = 3%; บอสทะเล (Bay Serpent, Leviathan) มีโอกาสผล Beast สูงขึ้น x3 |
| จมเรือ NPC / Captain's Chest | 0.1-1% / 0.5% | คงไว้ |
| ความหายากตามทะเล | ตารางเดียวทั้งโลก | `Fruits.SeaWeights[sea]`: ทะเล 1 ตามตารางเดิม + Pincer; ทะเล 2-3 เพิ่มผลใหม่ทีหลัง |

จุดลับเป็นข้อมูล `Config/FruitSpots.lua` (ตำแหน่งเทียบจุดกลางเกาะ) FruitService วางผลตอนรันไทม์ **ไม่แตะ `World/*`**
และไม่ขึ้น `WORLD_VERSION` (เลน S6 เป็นเจ้าของแมพ) — S6 เพิ่มจุดของเกาะใหม่ลงไฟล์นี้ได้เอง

## 7. สายไม่กินผล: **Sea's Favor**

ธีม: ผลไม้ "ต้องสาป" ทะเลจึงเกลียดคนกิน คนที่ไม่เคยกินจึงได้ความเมตตาของทะเล (ได้ตั้งแต่สร้างตัว หายเมื่อกินผลครั้งแรก)

| ด้าน | ได้อะไร |
|---|---|
| ทะเล | ว่าย / ดำน้ำเร็วขึ้น 20%, ลมหายใจใต้น้ำ +50%, ฟื้น Stamina ในน้ำ (คนกินผลว่ายไม่ได้อยู่แล้ว) |
| Weapon Arts ลึกกว่า | ท่าอาวุธทุกท่าได้ **โหนด Skill Tree เพิ่ม 2 โหนด** (ชุดที่วางไว้ทะเล 2-3 เปิดให้ก่อน), skill point +1 ทุก 10 เลเวล |
| Talent | เปิดกลุ่มการ์ด "Favor" 6 ใบ เช่น **Clear Mind** (คิด WIL x1.25 ตอนต้านผล), **Fruit Breaker** (ฮิตแรกใส่คนกินผล = ตีร่างธาตุโดน + ผนึก 1 วิ), **Deep Lungs**, **Sea Legs** (ไม่เสียการทรงตัวบนเรือ) |
| Toki ลึกกว่า | ทางปลด Armament / Observation (ทะเล 2) เร็วขึ้น 40% (ฆ่า 600 แทน 1,000 / อ่านจังหวะ 300 แทน 500) — ดูคำถามข้อ 7 ว่าจะให้ปลดในทะเล 1 ไหม |
| อุปกรณ์ต้านผล | **Seastone (ชื่อใหม่ ข้อ 8) ใส่ได้ทุกคนที่ไม่กินผล** (ตอนนี้เฉพาะ Marine): โอกาสผนึกผล 15% 2 วิ; Marine ยังแรงกว่า (20-35% 3 วิ) + ใส่กุญแจมือได้คนเดียว; ใหม่: เอนแชนต์ **Seastone Edge** ที่ Blacksmith (ใช้ Seastone Shard ดรอปจาก Elite Marine) = อาวุธตีร่างธาตุโดนเสมอ |

กินผลครั้งแรก = ขึ้นหน้าต่างยืนยัน "จะเสีย Sea's Favor" ก่อนกิน (กัน mis-click)

## 8. ชื่อเสี่ยง IP ที่ยังเหลือ (ต้องเปลี่ยนใน R7 หรือเจ้าของตัดสิน)

**ในขอบเขต R7 (เปลี่ยนแค่ชื่อที่แสดง, id ในเซฟคงเดิม)**

| ตอนนี้ | ปัญหา | เสนอ |
|---|---|---|
| `type = "Paramecia" / "Logia"`, "(Logia)" ในพาสซีฟ, "Flame Body (Logia)" | ชื่อสายผลของวันพีซ | `line = "Body" / "Element"`, "Element Body" |
| Stretch Pistol (Bounce ท่า 1) | "Pistol" = ท่ายืดแขนต่อยของตัวเอกวันพีซ | **Snap Jab** |
| Bounce Gatling | "Gatling" = ท่าต่อยรัวยางของวันพีซ | **Rubber Barrage** |
| Balloon Body | ท่าพองเป็นลูกโป่งของวันพีซ (ชื่อ + ท่าเหมือนกัน) | **Bellows Body** (ท่าคงเดิม) |
| Ward Pistol (Shield ท่า 1) | ตามแบบ "Pistol" | **Ward Knuckle** |
| White Out (Haze ท่า 4) | ชื่อท่าตรงตัวของตัวละครควันในวันพีซ | **Ghost Gale** |
| Blaze Fist | ใกล้ "Fire Fist" (ฉายาตัวละครไฟวันพีซ) ความเสี่ยงกลาง | **Flare Knuckle** (หรือคงไว้ ถ้าเจ้าของรับได้) |
| Emberflies (ลูกไฟเขียวลอยไปติดแล้วระเบิด) | ชื่อเราเอง แต่ท่าคือ "หิ่งห้อยไฟ" อันดังของวันพีซ | เปลี่ยนเป็น **Ember Seeds**: เมล็ดไฟฝังพื้นรอบเป้าแล้วปะทุ (สีส้ม ไม่ใช่เขียวลอย) |
| Armament / Observation / Conqueror Toki, Conqueror's Roar | ชื่อ 3 สายของฮาคิในภาษาอังกฤษตรงตัว (Plan-Toki เคยเตือนไว้) — ความเสี่ยงสูงสุดในเกม | **Iron Toki / Sense Toki / Crown Toki**, **Crown's Roar** (id `armament` ฯลฯ คงเดิม) |
| Seastone | คือคำแปลอังกฤษของหินไคโรในฉบับพากย์อังกฤษ | **Sinkstone** (หรือ Brinestone) |
| "I rowed across the Calm Belt" (บทพูดลูกเรือ `Config/Recruits`) | ชื่อทะเลวันพีซ | "across the Doldrums" |
| "Grand Current" (ชื่อทะเลถัดไปที่โชว์ในแผนที่ `Islands.RedLine.nextSea`) | ใกล้ "Grand Line" | **The Wild Current** (ชื่อที่ Plan-Remake เสนอไว้) |

**นอกขอบเขต R7 (บันทึกไว้ให้เจ้าของตัดสิน: ไม่แก้ในเลนผลไม้)**
- `<Word> <Word> no Mi`: รูปแบบชื่อผลของวันพีซ เจ้าของเลือกเองแล้ว (คงไว้ได้ แต่ถ้าวันหนึ่งต้องเปลี่ยน → "Bounce Fruit" ฯลฯ)
- Gear 2 / 3 / 4: ข้อยกเว้นของเจ้าของ (4 ธ.ค.) คงไว้
- **บอสทะเล 1 เรียงตามวายร้ายภาคแรกของวันพีซทั้งชุด** (ชื่อเราเอง แต่ลักษณะตรงกัน): Axe-Arm Captain (กัปตันทหารเรือแขนขวาน),
  Captain Confetti + Circus Ringmaster (ตัวตลกคณะละครสัตว์), Silent Claw Captain + ท่า **Glasses Push** (กรงเล็บ + ดันแว่น),
  Iron Armada Admiral + **Iron Wall** (กองเรือใหญ่ + เกราะเหล็ก), Sawtooth Overlord + **Shark Dash** (ฉลามจมูกเลื่อย),
  Mist Commodore (นายทหารควัน มี Toki) — คนดูวันพีซจะจำได้ทันที เสนอ: อย่างน้อยเปลี่ยนท่า / ลักษณะที่ชี้ชัด (ดันแว่น, จมูกเลื่อย, แขนขวาน)
  ทำในเลนอื่น (ไม่ใช่ S4) หลังเจ้าของตัดสิน
- Crimson Wall + Backflow Peak (กำแพงแดงรอบโลก + ภูเขาน้ำไหลขึ้น) = โครงเดียวกับ Red Line + Reverse Mountain; ชื่อเราเอง ความเสี่ยงกลาง (เลน S6)
- เกาะทะเล 1 ทั้งเส้นเรียงตามภาคแรกของวันพีซด้วย (Conch Bay, Marmalade, Honeyslope, Barracuda Bistro, Mikan Isles, Epilogue Town): ตารางเทียบใน `docs/Plan-Origins-v2.md` ข้อ 5

## 9. ลำดับการทำ (1 เฟส = 1 เวอร์ชันที่เล่นได้)

| เฟส | ทำอะไร | ไฟล์ | ทดสอบ |
|---|---|---|---|
| **F1 สาย + ชื่อ + Willpower** | `line` Body / Element / Beast, ป้ายสายในหน้าผล, เปลี่ยนชื่อข้อ 8 (ส่วน R7), ประเภทดาเมจตามท่า, ลักษณะสาย Body ใช้กับ PvP, ร่างธาตุ PvP, Willpower ต้าน (`Fruits.Will`), FX `WillResist` | `Config/Fruits`, `Config/Toki`, `Config/Items` (ชื่อ Seastone), `Config/Recruits`, `Config/Islands` (nextSea), `CombatService` (fruitBody PvP + resist), `Formulas`, `FruitFX`, `UI/Panels` (หน้าผล + Stats), `Hotkeys` / `HUD` (ป้ายชุด Toki) | `lune run tools/test.luau` (เช็คชื่อ IP ห้ามมีคำ Logia / Paramecia / Pistol / Gatling ใน Config), ui_harness, Studio 2 บัญชี (PvP) |
| **F2 Mastery v3** | ตารางปลดใหม่ (ข้อ 2.1), EXP จากท่าที่โดนจริง, Fruit Points + โหนด Skill Tree ของท่าผล, ย้าย Space passive ไป Mastery 20, เซฟ `p.fruit.points / nodes` | `Config/Fruits`, `FruitService`, `Config/SkillTree` (NodesFor รับท่าผล, สกุลแต้ม fruit), `PlayerService` (ซื้อโหนด), `UI/Panels` (Skill Tree แท็บผล) | test.luau (ตารางปลด, ไม่มีท่าหายจากเซฟเก่า), ui_harness |
| **F3 การ์ด Talent ผล** | 34 ใบข้อ 5, กลุ่ม `fruit`, การ์ดหลับเมื่อเปลี่ยนผล, mod รวมเข้าท่า | `Config/Talents`, `TalentService`, `CombatService` (อ่าน mod), `UI/Talents` | test.luau (ทุกใบมี mod ที่ท่ามีจริง), Studio |
| **F4 จุดเกิด + ดรอป** | `Config/FruitSpots`, เลือกจุดทุก 45 นาที, คำใบ้โรงเตี๊ยม, ผลเหี่ยว, ดรอปบอสตามเลเวล, ตารางตามทะเล | `FruitService`, `Config/FruitSpots` (ใหม่), `Config/Fruits` (Drops), `BossService` / `MonsterService.RollDrops`, `Controllers/FruitAlert` | Dev "spawnfruit" ทุกจุด + ถ่ายภาพมุมสูงว่าไม่จมดิน |
| **F5 สายไม่กินผล** | Sea's Favor, Seastone ใส่ได้ทุกคนไม่กินผล, เอนแชนต์ Seastone Edge, การ์ด Favor 6 ใบ, โหนด Arts +2, หน้าต่างยืนยันก่อนกิน | `PlayerService`, `InventoryService` (กฎใส่ Seastone), `Config/Items`, `Config/Enchants`, `Config/Talents`, `Config/SkillTree`, `Controllers/Swim`, `FruitService` | test.luau, Studio (ดำน้ำ, ตีร่างธาตุด้วย Edge) |
| **F6 ท่า Mastery 75** | 5 ท่าใหม่ + Gear 3 ท่า / FX ของตัวเอง (ข้อ 2.3) | `Config/Fruits`, `Config/AnimClips` (+ อัปโหลดท่า), `FruitFX`, `CombatService` | เรนเดอร์ท่าก่อนอัปโหลด, Studio |
| **F7 ผล Beast** | Pincer (หรือที่เจ้าของเลือก): 3 ร่างในวงล้อ X, เกจ Feral, คลั่งตาม WIL, 4 ท่า + Tidal Clamp, โมเดล voxel 2 ร่าง + ผลไม้ + ไอคอน | `Config/Fruits`, `FruitService`, `CombatService`, `Controllers/Combat` (วงล้อร่าง), `FruitFX`, `VoxelAvatar` (สลับร่าง), `tools/blender/voxel_monsters.py` / `voxel_pets.py`, `Config/Models`, `Config/AnimClips` | เรนเดอร์ Blender ก่อนส่ง, Studio |
| **F8 Awakening** | ภารกิจ Heart of the Fruit, Fruit Shade (AI ใช้ท่าผลเดียวกับเรา), เกจ + โหมด 7 ร่าง (ข้อ 3) — ใหญ่: แบ่ง 2 เวอร์ชันได้ (F8a ระบบ + Blaze / Haze / Bounce, F8b ที่เหลือ) | `FruitService`, `Config/Fruits` (Awaken), `MobBrain` (Shade), `QuestService` / `LegendService` (ภารกิจ), `FruitFX`, `Config/AnimClips` | Studio (สู้ Shade จนจบ), test.luau |

หมายเหตุการชนไฟล์: `CombatService` เป็นไฟล์ร้อน (S2, S3, S5 ก็แตะ) แตะเฉพาะส่วน fruit (`fruitBody`, mod, resist) แล้ว push บ่อย
สถานะไฟไหม้ / ตาบอดบนผู้เล่น (Blaze, Haze ใน PvP) ใช้โมดูลสถานะที่แผนเรือเฟส N1 สร้าง (`Shared/Modules/Status`) ถ้า S5 ยังไม่ทำ
F1-F5 ใช้ได้โดยไม่ต้องมี (ท่าธาตุ PvP แค่ไม่ติดสถานะไปก่อน)

## 10. คำถามถึงเจ้าของ (ตอบก่อนเริ่ม F1)

1. **ผล Beast ในทะเล 1**: เอาไหม และเลือกตัวไหน — A. Pincer (ปู, แนะนำ) / B. Tusk (วอลรัส) / C. Ink (หมึก) / ไม่เอา รอทะเล 2
2. ชื่อสาย **Body / Element / Beast** โอเคไหม? และให้ท่าผลมีประเภทดาเมจตามท่า (ทุบ / ฟัน / แทง) แทน Element ทุกท่า ไหม
3. ชื่อในเกมของการปลุกพลัง: **Awakening** (คำทั่วไป หลายเกมใช้) หรือของเราเอง **Ripening** (ผลสุกเต็มที่); เงื่อนไข Mastery 100 + เลเวล 60 + สู้ Fruit Shade โอเคไหม
4. ตัวเลข Willpower (ลดดาเมจสูงสุด 30%, ลดคุมตัวสูงสุด 60%, ห่าง 60 = ไม่โดนคุม, ร่างธาตุ PvP สูงสุด 40%) โอเคไหม หรืออยากให้แรง / เบากว่านี้
5. **กินผลใหม่**: คงกฎเดิม (ผลเก่าหาย Mastery หาย) หรือ **เก็บ Mastery แยกต่อผล** (กลับไปกินผลเดิมได้ต่อที่เดิม แบบ progress ต่อคลาสสมัยก่อน)? และควรมีทาง "คายผล" ไหม (ยาขม ราคา Gems / Doubloons สูง)
6. Fruit Points (1 แต้มทุก 5 Mastery = 20 แต้ม ซื้อโหนด Skill Tree ของท่าผล) โอเคไหม
7. **สายไม่กินผล**: Sea's Favor หายถาวรเมื่อกินผลครั้งแรกใช่ไหม (คายผลแล้วไม่ได้คืน)? และให้ Armament / Observation Toki ปลดได้ในทะเล 1 สำหรับคนไม่กินผลไหม (ตอนนี้ทุกคนต้องรอทะเล 2)
8. Seastone (ชื่อใหม่) ให้ทุกคนที่ไม่กินผลใส่ได้ไหม (Marine ยังแรงกว่า + ใส่กุญแจมือได้คนเดียว)
9. **เปลี่ยนชื่อข้อ 8**: อนุมัติรายการในขอบเขต R7 ทั้งหมดไหม (โดยเฉพาะ Toki 3 สาย → Iron / Sense / Crown และ Seastone → Sinkstone) และบอสชุดวายร้ายภาคแรก จะให้เลนอื่นแก้ลักษณะไหม
10. ลำดับเฟส F1 → F8 โอเคไหม หรืออยากได้ผล Beast / Awakening ก่อน
