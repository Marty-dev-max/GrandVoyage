# แผนแบ่งงานเป็น session (6 ธ.ค. 2026, หลัง 0.1.103-remake)

ที่มาของรายการงาน: `progress.md` หัวข้อ "สรุปรวม 6 ธ.ค." (แผนที่เหลือ / ต้องแก้ / ยังไม่ได้เทส)
ทุก session ทำบน branch `remake` เท่านั้น (ไม่แตะ `main`)

## เลน (ประเภทงาน) และไฟล์ที่แต่ละเลนเป็นเจ้าของ

| เลน | งาน | ไฟล์หลัก | ใช้ Studio | ขนาด |
|---|---|---|---|---|
| **S1 Assets** | อัปโหลดเสียงค้าง (RewardRare, RewardLegend, ShipCreakLoop, FruitSonarLoop, Narr_Fruit* ทำเสียงพากย์ใหม่ให้ชัดก่อน; เสียงของเราแทน SliceCut / HammerThud / CannonBlast), อัปโหลดท่า (Guard_Block, Parkour_*, Row / RowIdle, Mob_Yield, Slick_*), ไอคอนที่ยังยืม (วัตถุดิบ, ปืน, acc_ ของมินิบอส) | `Config/Sounds`, `Config/Animations`, `Config/Icons`, `tools/*`, `assets/*` | แค่ตอนอัปโหลด (open_cloud_invoke / upload_image) ไม่ต้อง Play | เล็ก-กลาง |
| **S2 QA + บั๊ก** | ไล่เทสรายการ "ยังไม่ได้เทส" ที่เทสคนเดียวได้ด้วย Studio MCP แล้วแก้ที่พัง, ตัวเช็ควาร์ปฝั่งเซิร์ฟเวอร์ (พาร์คัวร์), ป้าย NPC "Choose a Class", เก็บ UI | แก้จุดเล็กได้ทุกไฟล์ (แก้น้อย push บ่อย) | **เจ้าของ Studio**: เล่นเทสได้ก่อนเลนอื่น | ต่อเนื่อง |
| **S3 Legends + โลกมีชีวิต** | U1 ที่เหลือ (คำใบ้, จุด Arrive / เข็มทิศ Rowan, รีเซ็ตทางเลือกด้วย Gems) → U3 Veteran Mobs → U4 Island Affinity → U5 อีเวนต์ปกป้อง + Echo Conch → U6 มอนมีชีวิต → U7 NPC มีชีวิต → U8 Scenario ที่เหลือ ~50 เรื่อง; รวมของค้าง R6 (ทหารเรือยิงช่วย, ยามปิดประตูเมือง, ดนตรีบนเรือ, ลูกเรือคุยกัน) | `LegendService`, `Config/Legends`, `MobBrain`, `MobTactics`, `RepService`, `QuestService`, controllers ของ NPC | เทสท้ายแต่ละ U (ขอคิวจาก S2) | ใหญ่ (1 U = 1 เวอร์ชัน) |
| **S4 ผลไม้ v3 (R7)** | ขั้น 1 ✅ (7 ธ.ค.): แผน **`docs/Plan-Fruits-v3.md`** รอเจ้าของตอบ 10 คำถามท้ายแผน · ขั้น 2: สร้างตามเฟส **F1 → F8** ของแผน (F1 สาย + ชื่อ IP + Willpower ต้าน → F2 Mastery v3 + Fruit Points → F3 การ์ด Talent ผล → F4 จุดเกิด + ดรอปบอส → F5 สายไม่กินผล → F6 ท่า Mastery 75 → F7 ผล Beast → F8 Awakening) | `FruitService`, `Config/Fruits`, `Config/FruitSpots` (ใหม่), `Controllers/FruitFX`, hook ใน `TalentService` / `CombatService` / `SkillTree` | ขั้น 2 | ใหญ่ |
| **S5 เรือ v3 (R8) + Mastery ค้าง** | ขั้น 1 ✅ (7 ธ.ค.): แผน **`docs/Plan-Ships-v3.md`** รอเจ้าของตอบ 10 คำถามท้ายแผน · ขั้น 2: สร้างตามเฟส **N1 → N7** ของแผน (N1 สถานะผิดปกติผู้เล่น + Antidote → N2 ความเสียหายแยกส่วน + Chain Shot + XP Gunner → N3 รูรั่ว + จุดซ่อม → N4 เรือ NPC โดนลม / พายุ + หมดสภาพ ROB / RELEASE → N5 Galley Stove + Larder → N6 ความภักดีลูกเรือ → N7 ท่าประสาน + กบฏ) | `ShipService`, `ShipHull`, `ShipStats`, `ShipyardService`, `SeaEventService`, `MasteryService`, `CookService`, `RecruitService`, `StatusService` (ใหม่) | ขั้น 2 | ใหญ่ |
| **S6 โลก R5** | W2 ฝั่งไหลลงทะเล 2 → W3 เกาะทะเล 2 → W4 เมืองใต้ทะเล + ทางลอดใต้กำแพง → W5 ทะเล 3 | `World/*`, `Shared/Modules/WorldShape`, `WorldBuilder.WORLD_VERSION` (เลนนี้คนเดียวที่ขึ้น WORLD_VERSION) | หนัก (ถ่ายมุมสูง) | ใหญ่สุด |
| **S7 เรื่อง + คัตซีน + Tutorial** (เปิด 7 ธ.ค.) | ตาม **`docs/Plan-OriginCutscenes.md`**: C0 ภาพ storyboard (เรนเดอร์ Blender) → C1 ระบบคัตซีน + Castaway → C2 อีก 4 เรื่อง → C3 Tutorial บนเกาะ Origin (= ช่วงแรกของ O4, ประสานกับ S3) | `Controllers/Cutscene` (ใหม่), `Config/Cutscenes` (ใหม่), `Controllers/TutorialHints` (ใหม่), `Config/TutorialSpots` (ใหม่), `UI/Menu` (จุดเรียกคัตซีน), `OriginService` (seenIntro); ท่าใหม่ใน `Config/AnimClips` ส่ง S1 อัปโหลด | C1 ขึ้นไป | ใหญ่ |
| **เจ้าของ (ไม่ใช่ session)** | เทสในเกม (ฟีล, 2 บัญชี, มือถือ), Publish, เปิด Studio API access, ตอบ 3 คำถาม (ของ Robux/Gems เดิม, อาหารไหม้, Musket ให้ XP Gunner), ลองซื้อจริง, หน้าเกม, Kimodo | - | - | - |

งานเพิ่ม (7 ธ.ค., `docs/Plan-Origins-v2.md`, เจ้าของเลือกแล้ว: บอร์ด Trials + เกาะโจร Rumhold = เกาะเกิด Outlaw: ช่วง Lv 50-70, เนื้อเรื่อง 3 บทของแต่ละ Origin, ตลาดมืด):
**S3** รับ O1 บอร์ด Trials (อนุมัติแล้ว เริ่มได้เลย), O3 ร้านเกาะโจร, O4 บท 1-2 ของ Origin, O5 Echo Conch สาย Haven (หลัง U5), O6 บท 3 · **S6** รับ O2 ขยาย Shackle Reef เป็น Rumhold (แทรกก่อน W2 ได้)
รอบ 2 (7 ธ.ค., เจ้าของตอบแล้ว): **S3** รับ O7 รับน้องคนนอก (Rumhold + Bastion Rock) · **S6 + S5** รับ O8 ป้อมปืนชายฝั่งยิงเรือตามฝ่าย / ชื่อเสียง · **S5** รับ O9 Jolly Roger ใหม่ 32x32 + ธงลูกเรือ (ทำได้เลย)

งานเพิ่ม (7 ธ.ค., `docs/Plan-OriginCutscenes.md`, **รอเจ้าของอนุมัติ** 7 คำถามท้ายแผน): คัตซีนเปิดเรื่อง 5 Origin (storyboard 24 FPS) + Tutorial หลังคัตซีนบนเกาะ Origin
เฟส C0 ภาพ storyboard → C1 ระบบคัตซีน + Castaway → C2 อีก 4 เรื่อง → C3 Tutorial (= ช่วงแรกของ O4) · เลน **S7** (เปิดแล้ว 7 ธ.ค., เริ่ม C0)

## ลำดับรอบ (wave)

- **รอบ 1 (เริ่มได้เลย, 4 session พร้อมกัน)**: S1 Assets · S2 QA + บั๊ก · S3 Legends (เริ่ม U1 ที่เหลือ) · S4 + S5 ขั้น 1 = session เดียวเขียนแผน 2 ฉบับ (แก้แค่ docs ไม่ชนใคร)
- **รอบ 2 (หลังเจ้าของอนุมัติแผน R7 / R8)**: S4 ผลไม้ v3 · S5 เรือ v3 (S1 จบไปแล้ว, S2 และ S3 ทำต่อ)
- **รอบ 3**: S6 โลก R5 (ใช้ Studio หนัก: เริ่มเมื่อ S2 เทสรายการค้างส่วนใหญ่จบแล้ว) + เตรียมเปิดเกม / เพลย์เทสกับเพื่อน
- อย่ารันเกิน 4 session ที่เขียนโค้ดพร้อมกัน: ไฟล์ร้อน (`CombatService`, `MonsterService`, `ShipService`, `GameConfig`) ชนกันง่าย

## กติการ่วมของทุก session

1. ทำบน branch `claude/<ชื่อ>` แตกจาก `origin/remake`; ห้าม checkout `remake` หรือ `main` ใน worktree ของ session
2. ก่อน push: `git fetch origin` แล้ว rebase บน `origin/remake`, push ด้วย `git push origin HEAD:remake` (ห้าม push ขึ้น main)
3. เลขเวอร์ชัน: ขึ้นตอน push = เลขถัดจากที่อยู่บน `origin/remake` ตอนนั้น (ถ้าชนกัน คนที่ push ทีหลัง rebase แล้วขึ้นเลขถัดไป)
4. `progress.md`: เพิ่มแถวของเวอร์ชันตัวเองในตารางรีเมค + อัปเดตหัวข้อสรุป 6 ธ.ค. ตามที่ทำเสร็จ; `docs/Version-Notes.md`: ต่อท้ายเท่านั้น
5. `build/GrandVoyage.rbxl` (ไบนารี): ห้าม merge ถ้าชน ให้เอาของ `origin/remake` แล้วรัน `tools/build.sh` ใหม่หลัง rebase
6. Studio มีตัวเดียว: ก่อนกด Play เช็ค `get_studio_state`; ถ้ากำลัง Play อยู่ = ของเจ้าของหรือ session อื่น ห้ามหยุด; S2 ได้คิวก่อน
   เลนอื่นเทสด้วย `lune run tools/test.luau` / ui_harness / export + render ก่อน แล้วค่อยขอคิว Studio
7. `WORLD_VERSION` ขึ้นได้แค่ S6 (S2 แก้แมพจุดเล็กได้ถ้าจำเป็น แต่ต้องเขียนบอกใน progress.md)
8. เครื่องนี้ไม่มี git identity: commit ด้วย `git -c user.name=Claude -c user.email=noreply@anthropic.com commit ...`
9. ชื่อทุกอย่างเป็นของเราเอง (ห้ามชื่อ One Piece) และกฎอื่นทั้งหมดใน `CLAUDE.md` ยังใช้
10. **ก่อน push ทุกครั้ง** (เพิ่ม 8 ธ.ค. หลัง b8fe443 ลบ O8 ทั้งชุดเพราะ commit จากไฟล์ชุดเก่า): `git fetch origin` → rebase บน `origin/remake` → ดู `git diff --stat origin/remake..HEAD`
    ต้องเห็นแค่ไฟล์ที่ตัวเองแก้: ถ้ามีไฟล์ของเลนอื่นถูกลบ / ย้อน (โดยเฉพาะ `GameConfig.Version` ถอยหลัง) ห้าม push ให้แก้ก่อน
    ห้าม `git add -A` จาก worktree ที่ยังไม่ได้ rebase และห้ามก๊อปไฟล์ทั้งไฟล์จาก branch เก่ามาทับ
    ห้าม `git reset --soft origin/remake` เพื่อรวม commit: worktree ทุกอันใช้ `origin/remake` ร่วมกัน session อื่น fetch แล้วมันขยับได้ระหว่างทาง
    (สาเหตุของ b8fe443) → รวมด้วย `git reset --soft <sha ที่ rebase ไว้จริง>` แล้ว fetch + rebase + `diff --stat` อีกรอบก่อน push
11. **Studio ใช้ได้ทีละเลน** (เพิ่ม 7 ธ.ค.: เส้นลูกศรเควส, S7, CR1 และ S2 กด Play ทับกันจน S2 เทสไม่ได้): ก่อน `start_stop_play`,
    user input หรือ `execute_luau` ที่แก้ของ ให้อ่าน `studio-lock.md` ในโฟลเดอร์ shared notes ถ้ามีเลนอื่นถือ (HOLDER) อยู่ ห้ามหยุด
    Play ของเขา ให้ทำงาน offline ไปก่อน; ถือได้ครั้งละ ~30 นาที เขียนชื่อตัวเองเป็น HOLDER ตอนเริ่ม เสร็จแล้วหยุด Play ให้ Studio
    กลับเป็น Edit เปลี่ยน HOLDER เป็น "free" แล้วส่งข้อความบอกเลนถัดไปใน QUEUE (คิวตั้งโดยแชทวางแผนหลัก)
