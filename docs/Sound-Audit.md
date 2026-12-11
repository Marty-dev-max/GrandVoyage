# ตรวจเสียงทุกแอคชั่น (Sound Audit)

เจ้าของสั่ง (11 ธ.ค. 2026): "อยากให้ทุกแอคชั่นมีซาวด์เอฟเฟกต์"

- ตรวจครั้งแรกตอน 0.1.387: 129 แอคชั่น มีเสียงแล้ว 98 ไม่มีเสียง 31
- 0.1.391 เพิ่มเสียงให้ 23 แอคชั่น และให้เสียงที่ชัดขึ้นอีก 6 แอคชั่น ซึ่งเดิมเล่นเสียงกลางอยู่
- ยังไม่มีเสียงเฉพาะ 8 แอคชั่น ดูหัวข้อ "ยังเหลือ" ด้านล่าง
- เสียงใหม่ทุกตัวเป็นของ ProSoundEffects (verified ฟรี ใช้ได้ทุกเกม) ตรวจกับ toolbox-service `/v1/items/details` แล้ว
- ชื่อ key กับ id อยู่ใน `src/shared/Config/Sounds.lua` ใต้บล็อก "0.1.391"
- path ในตารางนับจาก `src/` เลขบรรทัดเป็นของตอนตรวจ (0.1.387)
- "fx" = แถวใน `fxSounds` ของ `client/Controllers/VFX.lua` ส่วน **ใหม่** = เพิ่มใน 0.1.391

เสียงเดิน และเสียงคลิก / hover ไม่ได้แตะ ตั้งเสียงใหม่ไม่ให้ดังถี่:
- ว่ายน้ำ 1 ครั้งต่อ 0.9 วินาที
- เสียงลงพื้นดังเมื่อตกเร็วกว่า 28 studs/s เท่านั้น
- เสียงท่าปาร์คัวร์ดังตอนเริ่มท่าครั้งเดียว

## การเคลื่อนที่

| แอคชั่น | Key | ที่ | หมายเหตุ |
|---|---|---|---|
| กระโดด | **ใหม่** Jump | client/Controllers/Footsteps.lua (StateChanged Jumping) | ปิดเสียง Jumping เดิมของ Roblox |
| ลงพื้น (ปกติ) | **ใหม่** Land | Footsteps.lua (Landed หลัง Freefall) | ตกเร็ว > 28 studs/s, ดังตามความเร็ว |
| ลงพื้นแรง | ImpactThump | client/Controllers/VFX.lua:1434 | Guard FX "land" |
| แดช Q | Dash | VFX.lua:2839 | fx Dash |
| แดชในน้ำ | Splash / WaterPlunge | client/Controllers/WaterFX.lua:91 | - |
| ปีนขอบ (hang) | **ใหม่** LedgeGrab | client/Controllers/Parkour.lua (CLIP_SOUND) | - |
| ดึงตัวขึ้น / ปีนกำแพง / วิ่งบนกำแพง | **ใหม่** ClimbRustle | Parkour.lua | - |
| กระโดดข้ามสิ่งกีดขวาง (vault) | **ใหม่** Vault | Parkour.lua | - |
| สไลด์ | **ใหม่** SlideScrape | Parkour.lua | - |
| ถีบกำแพง / wall flip | **ใหม่** Jump / Vault | Parkour.lua kickOff | - |
| ม้วนตัว | **ใหม่** Roll | Parkour.lua (Parkour_Roll) | - |
| ปีน (Humanoid Climbing) | **ใหม่** ClimbRustle | Footsteps.lua | ปิดเสียง Climbing เดิม |
| ว่ายน้ำ (จังหวะแขน) | **ใหม่** SwimStroke | Footsteps.lua | ทุก 0.9 วิ, ปิดเสียง Swimming / Splash เดิม |
| ลงน้ำ | Splash / WaterPlunge | WaterFX.lua:91, Underwater.lua:103 | - |
| โผล่ขึ้นผิวน้ำ | WaterSurface / Splash | Underwater.lua:106 | - |
| ก้าวเดิน | StepGrass / Wood / Sand / Stone | Footsteps.lua:45 | - |

## ต่อสู้

| แอคชั่น | Key | ที่ | หมายเหตุ |
|---|---|---|---|
| เหวี่ยงหมัด / เตะ / กระบอง / ผง | Whoosh | VFX.lua:2787 | fx BasicAttack |
| เหวี่ยงดาบ / ค้อน | Slash | VFX.lua:2787 | - |
| หนังสติ๊ก | SlingStretch, SlingSnap | client/Controllers/SlingCharge.lua:82,134 | - |
| ปืนคาบศิลา | MusketShot | VFX.lua:1224 | - |
| ง้างท่าหนัก | ChargeUp | VFX.lua:1456 | - |
| ตีโดน (หมัด / ดาบ / ค้อน / กระสุน / ผง) | PunchHit, SliceHit + SliceCut, PunchHeavy + HammerThud, ShotHit, PowderPoof (+ImpactThump) | VFX.lua:2761-2777 | fx Damage |
| คริติคอล | Crit | VFX.lua:2777 | - |
| บล็อก | ShieldBlock | VFX.lua:1425 | - |
| ปัดป้อง (parry) | ParryClash | VFX.lua:1416 | - |
| การ์ดแตก | PunchHeavy | VFX.lua:1429 | - |
| หลบ (Evasive) | Evasive | client/Controllers/TokiControls.lua:158 | - |
| โดนตี | PunchHit | VFX.lua:2758 | - |
| ล้มลง (downed) | **ใหม่** Downed | client/init.client.lua showDowned | - |
| ตาย | MusicDefeat | init.client.lua:238 | เพลง |
| เกิดใหม่ | **ใหม่** Respawn | init.client.lua (finish ของ Executed) | 2D |
| กระเด็น | FinisherBoom | VFX.lua:2883 | - |
| มอนเหวี่ยงโจมตี | **ใหม่** MobSwing | VFX fx MobAttack | ระยะประชิดเท่านั้น |
| มอนยิง / ม้วนหลบ | **ใหม่** Whoosh / Roll | VFX fx MobShot / MobRoll | - |
| บอสทุบพื้น | **ใหม่** GroundSlam | VFX fx Slam | - |
| พลาด (MISS) | **ใหม่** Whoosh | VFX fx Miss | - |
| สะท้อนกระสุน | **ใหม่** ShieldBlock | VFX fx Reflect | - |
| มอนตาย / ตกใจ | MonsterDie / MobAlert | VFX.lua:2823, 2899 | - |

## สกิล + ผลปีศาจ

| แอคชั่น | Key | ที่ | หมายเหตุ |
|---|---|---|---|
| สกิลอาวุธ (ทั่วไป) | MagicCast | VFX.lua:2812 | - |
| สายฟ้า / ลม / ฮีล / ปืน | LightningRelease, WindGust, Heal, MusketShot, CannonBlast | VFX.lua:2797-2810, 735, 784 | - |
| ชาร์จสกิลผล | FruitCharge | client/Controllers/Combat.lua:1690 | - |
| Blaze | FireRelease (+GroundSlam ของ Flame Pillar) | VFX.lua:2807 | - |
| Bounce | MagicCast, Rocket ฯลฯ, GroundSlam (Bounce Axe) | BounceRocket.lua, VFX.lua | - |
| Gear 2 / 3 / 4 | **ใหม่** GearShift (Gear 3 / 4 pitch ต่ำลง) | VFX fx Skill | เดิม MagicCast |
| Haze / Split / Slick / Ward | MagicCast, Whoosh, Splash, ShieldBlock, LightRelease | VFX.lua, FruitFX.lua | - |
| Toki สลับ / Sense / Roar / Clash | TokiArmament, TokiObservation, TokiSense, RoarBurst, ThunderCrack | TokiControls.lua, TokiFX.lua | - |
| Heritage mode | **ใหม่** HeritageOn | VFX fx HeritageMode | - |
| ปีกบิน Heritage | BlkFlap | HeritageAnim.lua:110 | - |

## ไอเทม

| แอคชั่น | Key | ที่ | หมายเหตุ |
|---|---|---|---|
| เก็บของ | Coin / Pickup / Rarity / CardDrop | client/UI/HUD.lua:1765-1819 | - |
| สวม / ถอด | Equip | Combat.lua:1441, UI/Panels.lua:607 | - |
| ชักอาวุธ | Equip / AnvilClang | VFX.lua:2843 | - |
| ยา SP / น้ำผลไม้ / เหล้า | **ใหม่** Potion | VFX fx UseItem (healSp) | - |
| อาหาร HP | **ใหม่** EatFood | VFX fx UseItem (heal) | ใช้เสียงเดียวกับ FruitEat |
| ผ้าพันแผล / ยาแก้พิษ | **ใหม่** Heal | VFX fx UseItem | - |
| ชุดซ่อมเรือ | **ใหม่** RepairHammer | VFX fx UseItem | - |
| สมุด Captain's Log | **ใหม่** QuestStep | VFX fx UseItem | - |
| ทำอาหาร (Cook) | **ใหม่** CookSizzle | VFX fx UseItem (cook = true จาก CookService) | - |
| กินผลปีศาจ | FruitEat, WaterGush | client/Controllers/FruitEat.lua | - |

## UI

| แอคชั่น | Key | ที่ | หมายเหตุ |
|---|---|---|---|
| เปิด / ปิดหน้าต่าง | UIOpen / UIClose | client/UI/UIKit.lua:2701, 2685 | - |
| แท็บ / ปุ่ม / hover / toggle | UIClick, UIHover, BlkToggle | UIKit.lua | - |
| ซื้อ / ขาย | Purchase / Coin | Panels.lua:2674, 686 | - |
| ตีบวก / Ascend / Enchant | RefineSuccess / Fail / Break, AnvilClang | Panels.lua:2217-2360 | - |
| เลเวลอัป / กดค่าสเตตัส | LevelUp | VFX.lua:2815, Panels.lua:1211 | - |
| เลือก Talent | BlkLevelUp | client/UI/Talents.lua:117 | - |
| รับเควสต์ | UIOpen + Talk | client/UI/Quest.lua:534 | - |
| เควสต์ไปขั้นถัดไป | **ใหม่** QuestStep | Quest.lua OnQuest | ไม่ดังซ้ำหลัง QUEST COMPLETE |
| เควสต์สำเร็จ | RarityRare | Quest.lua:609 | - |
| แจ้งเตือน error | Error | UIKit.lua:2846 | - |

## เรือ

| แอคชั่น | Key | ที่ | หมายเหตุ |
|---|---|---|---|
| ขึ้น / ลดใบเรือ | **ใหม่** SailRope | client/Controllers/Sailing.lua | ขึ้น pitch สูง, ลง pitch ต่ำ |
| แล่น / เลี้ยว | ShipCreakLoop | Sailing.lua:1192 | - |
| เลี้ยวแรง | Splash + WindGust | Weather.lua:225 | - |
| ยิงปืนใหญ่ / โดน | Cannon, ShipHit, Explosion | VFX.lua:2836-2852 | - |
| ซ่อมเรือ (ช่างต่อเรือ) | **ใหม่** RepairHammer | VFX fx Repair | - |
| ฉมวก | **ใหม่** Harpoon | VFX fx HarpoonLine | - |
| เรือครูด / จม | ShipScrape / Explosion | VFX.lua:2612, 2855 | - |

## อื่นๆ

| แอคชั่น | Key | ที่ | หมายเหตุ |
|---|---|---|---|
| คุยกับ NPC | UIOpen + Talk, CardChime | Quest.lua, NpcTalk.lua:365 | - |
| หีบสั่น / เปิดหีบ | ChestRattle, ChestOpen | VFX.lua:2826, 1833 | - |
| ตีเหล็ก | AnvilClang | client/UI/ForgeScene.lua:207 | - |
| เรียกสัตว์เลี้ยง | **ใหม่** PetSummon | Panels.lua (PetSetActive) | - |
| จับสัตว์เลี้ยง | **ใหม่** PetCapture | HUD.lua (CapturePet) | - |
| ฟักไข่ / วิวัฒน์ | Rarity / LevelUp | Panels.lua:6263, 6210 | - |
| ลูกเรือฟัน / ยิง / โดนตี | **ใหม่** Whoosh / MusketShot / PunchHit | VFX fx CrewSwing / CrewShot / CrewHurt | - |

## ยังเหลือ (ยังไม่มีเสียงเฉพาะ)

| แอคชั่น | เหตุผล |
|---|---|
| Blaze / Haze / Split ตีโดน | ใช้เสียงตีโดนกลาง (Damage) ยังไม่มีเสียงเฉพาะธาตุ |
| Toast ข้อความทั่วไป, Notice bar | ตั้งใจให้เงียบ: ขึ้นบ่อย จะดังถี่เกินไป |
| ปลุกพลังผล (awakening) | ฟีเจอร์ยังไม่มี ("Coming soon") |
| ทอดสมอ / เข้าท่า | ยังไม่มีแอคชั่นนี้ในเกม |
| PetHit | สัตว์เลี้ยงตีโดนใช้เสียง Hit ของ Damage อยู่แล้ว |
