# Storyboard คัตซีนเปิดเรื่อง 5 Origin (เฟส C0)

ภาพนิ่ง 1 ภาพต่อ 1 ช็อต (36 ช็อต) ตามตารางใน `docs/Plan-OriginCutscenes.md` หัวข้อ 2 ให้เจ้าของดูก่อนสร้างระบบคัตซีน (C1)
เรนเดอร์ด้วย Blender จาก **เกาะจริงในเกม** (export จาก `build/GrandVoyage.rbxl`) + ตัวละคร/พร็อพ voxel ชั่วคราว
แถบดำบน-ล่าง = แถบคัตซีนจริง, มุมซ้ายบน = ช็อต + ช่วงเฟรม (24 FPS), มุมขวาบน = ปุ่ม SKIP (กดค้าง), ซับอยู่เหนือแถบล่าง

ข้อมูลทุกช็อต (เฟรม, กล้อง, ตำแหน่งตัวละคร, บท, เสียง) อยู่ไฟล์เดียว: [`shots.json`](shots.json) ใช้เป็นต้นแบบของ `Config/Cutscenes.lua` ตอน C1 ได้เลย

## ค่าที่ใช้ระหว่างรอเจ้าของตอบ 7 คำถาม

- ฮีโร่ = ตัวละคร voxel มาตรฐาน พกดาบสั้น (cutlass) ที่เอว; ชุดเปลี่ยนตาม Origin ให้ดูออกว่าเป็นใคร (ในเกมจริงจะเป็นตัวละครที่ผู้เล่นเพิ่งสร้าง)
- การเคลื่อนไหวแบบลื่น (smooth), มีแต่ซับ ไม่มีเสียงพากย์

## สิ่งที่ทำแบบง่ายลง (ยังไม่มีของจริงในเกม)

- **ฉากในอาคารเป็นฉากสร้างใหม่เฉพาะ storyboard**: ห้องขังในท้องเรือ (Outlaw 2-4), ห้องหอสมุด (RelicSeeker 2-6), โต๊ะประทับตรา (MarineCadet 4-5), โต๊ะ Old Gaff (BountyHunter 4-5) ไม่ใช่ภายในอาคารจริงของเกาะ (เกาะยังไม่มีห้องข้างใน)
- **ท่าเรือในถ้ำของ Smuggler's Hollow** = ถนนท่าเรือหน้าหน้าผาของเกาะจริง (ช็อต 2) ส่วนอุโมงค์ถ้ำในช็อต 1 เป็นพร็อพสร้างใหม่
- **เมือง Rumhold** (ยังไม่สร้าง) = แสงไฟเพิงไกลๆ บนเกาะเล็กข้างแนวปะการัง + ธงของเราเอง (หัวกะโหลกเหนือกุญแจไขว้) ใน Outlaw 5
- **นกนางนวล** = นก voxel ง่ายๆ (ไม่ได้ใช้มอน Gull Thief ที่เป็นคน); **Tomb Robber / ผู้คุม / ชาวบ้าน** = ตัวละคร voxel ชั่วคราว
- **ฮีโร่ Outlaw ไม่มีดาบ** (เป็นนักโทษ ใส่ชุดลายขวาง + กุญแจมือ แล้วถอดออกในช็อตสุดท้าย)
- ช็อตที่กล้องเคลื่อน (แพน, ตาม, whip pan, สั่น) แสดงเป็นเฟรมเดียวที่จุดสำคัญ; กล้องสั่นแทนด้วยกล้องเอียง; "จอค่อยๆ ดำ" แทนด้วยขอบภาพมืด
- นาฬิกาเฟรม/ความยาวตามแผนทุกช็อต แต่ท่าทางเป็นท่าคงที่ ไม่ใช่แอนิเมชันจริง (ท่าใหม่จริงจะเข้า `Config/AnimClips` แล้วส่ง S1 อัปโหลดตอน C1)

## ทำภาพใหม่ (เมื่อแก้ shots.json หรือแผนที่เปลี่ยน)

Blender 4.5 LTS (portable) อยู่ที่ **`C:\GrandVoyage\tools\bin\blender\blender.exe`** (gitignored, ไม่อยู่ใน repo)
ไม่ได้วางไว้ที่ `%LOCALAPPDATA%\gv-blender` ตามที่ตกลงไว้ตอนแรก เพราะแอป Claude เป็นแอป MSIX: โปรแกรมที่มันเปิดเขียน/อ่าน AppData
ผ่านโฟลเดอร์จำลอง แล้ว Blender ที่อยู่ใน AppData หาไฟล์ DLL ของตัวเองไม่เจอ (error "blender.crt could not be found")
เลนอื่น (S1 assets, แอนิเมชัน / VFX) เรียกได้เลย เช่น `C:\GrandVoyage\tools\bin\blender\blender.exe -b -P tools/blender/<script>.py -- ...`
(ใน Git Bash: `/c/GrandVoyage/tools/bin/blender/blender.exe -b --factory-startup -P ...`) เครื่องนี้ใช้ GPU OptiX (RTX 3060 x2) ได้ ~10 วิ/ภาพ

1. export เกาะ (ทำใหม่เมื่อโลกเปลี่ยน): `lune run tools/export_island.luau build/GrandVoyage.rbxl <Island> <dir>/<Island>.json`
   สำหรับ Daybreak, BastionRock, SmugglersHollow, ShackleReef, InkwellIsle (ส่วนของ NPC ถูกติดป้าย `npc` แล้วตัดออก ใช้ตัวแสดงแทน)
2. เรนเดอร์ภาพดิบ: `blender -b --factory-startup -P tools/blender/storyboard.py -- --shots docs/storyboards/shots.json --islands <dir> --models assets/models3d --out <raw> [--only Outlaw:5,8] [--samples 32]`
3. ใส่แถบดำ ซับ การ์ดชื่อ + contact sheet: `python tools/storyboard_post.py <raw> docs/storyboards` (ต้องมี Pillow)

## Castaway: ทะเลคายคุณกลับมา (Daybreak, 648 เฟรม = 27 วิ)

![Castaway contact sheet](Castaway_sheet.jpg)

| ภาพ | ช็อต / เฟรม | กล้อง + สิ่งที่เกิด | บท (ซับ) | เสียง |
|---|---|---|---|---|
| <img src="Castaway/shot01.jpg" width="320"> | **#1**<br>0-96<br>(0-4 วิ, 96 f) | มุมกว้างกลางทะเล กลางคืน: ฟ้าแลบ เห็นเรือสินค้าลำหนึ่งโคลงในคลื่นยักษ์ | - | ฟ้าร้อง, ลมพายุ |
| <img src="Castaway/shot02.jpg" width="320"> | **#2**<br>96-168<br>(4-7 วิ, 72 f) | ใกล้บนดาดฟ้า: ฮีโร่เกาะราวเรือ เสากระโดงแตกดังเปรี๊ยะ ใบเรือขาด | - | ไม้แตก |
| <img src="Castaway/shot03.jpg" width="320"> | **#3**<br>168-240<br>(7-10 วิ, 72 f) | ตามตัวฮีโร่ สโลว์ 50%: คลื่นซัดฮีโร่ตกเรือ | - | ตูม → เสียงอู้อี้ใต้น้ำ |
| <img src="Castaway/shot04.jpg" width="320"> | **#4**<br>240-360<br>(10-15 วิ, 120 f) | ใต้น้ำ มองขึ้น: สร้อยจี้รูปเข็มทิศหลุดจากคอ จมลง มือฮีโร่คว้าทัน → จอค่อยๆ ดำ | - | ฟองอากาศ, เพลงเงียบ |
| <img src="Castaway/shot05.jpg" width="320"> | **#5**<br>360-456<br>(15-19 วิ, 96 f) | มุมกว้าง รุ่งเช้า หาด Daybreak: ฮีโร่นอนคว่ำบนทราย คลื่นซัดเท้า นกนางนวลเดินดู | - | คลื่นเบาๆ, นก |
| <img src="Castaway/shot06.jpg" width="320"> | **#6**<br>456-576<br>(19-24 วิ, 120 f) | มุมต่ำจากพื้นทราย: รองเท้าบู๊ต + ตะเกียงของ Rowan เดินเข้ามา ก้มลงมอง | **Rowan:** Still breathing? Then the sea isn't done with you yet. | เสียงฝีเท้าบนทราย |
| <img src="Castaway/shot07.jpg" width="320"> | **#7**<br>576-648<br>(24-27 วิ, 72 f) | มุมมองฮีโร่ ภาพเบลอแล้วชัด: ลืมตา เห็นหน้า Rowan ยื่นมือมา → การ์ดชื่อ | การ์ดชื่อ **CASTAWAY**: *Nobody knows where you came from. Not even you.* | เพลงธีม Castaway เข้า |

## MarineCadet: วันสุดท้ายที่โรงเรียน (BastionRock, 576 เฟรม = 24 วิ)

![MarineCadet contact sheet](MarineCadet_sheet.jpg)

| ภาพ | ช็อต / เฟรม | กล้อง + สิ่งที่เกิด | บท (ซับ) | เสียง |
|---|---|---|---|---|
| <img src="MarineCadet/shot01.jpg" width="320"> | **#1**<br>0-96<br>(0-4 วิ, 96 f) | มุมกว้าง ป้อมหินบนผา พระอาทิตย์ขึ้น: ธงทหารเรือของเรา (สมอ + คลื่น) ชักขึ้นเสา | - | แตรปลุก |
| <img src="MarineCadet/shot02.jpg" width="320"> | **#2**<br>96-168<br>(4-7 วิ, 72 f) | แพนตามแถวนักเรียน: นักเรียนฝึกฟาดกระบองพร้อมกัน ตัดภาพเข้าฮีโร่ท้ายแถว | - | "HUT!" พร้อมกัน |
| <img src="MarineCadet/shot03.jpg" width="320"> | **#3**<br>168-264<br>(7-11 วิ, 96 f) | ระดับสายตา เดินตาม Instructor Halyard: ครูฝึกเดินตรวจแถว หยุดตรงหน้าฮีโร่ | **Halyard:** Last day, cadet. Don't make it your worst. | ฝีเท้าบู๊ต |
| <img src="MarineCadet/shot04.jpg" width="320"> | **#4**<br>264-336<br>(11-14 วิ, 72 f) | ใกล้บนโต๊ะ: Registrar ประทับตราขี้ผึ้งลงซองคำสั่ง (ตราสมอของเรา) | - | ตราปั๊ม "ตึง" |
| <img src="MarineCadet/shot05.jpg" width="320"> | **#5**<br>336-384<br>(14-16 วิ, 48 f) | ใกล้ที่มือ: ยื่นซองให้ฮีโร่ → นกนางนวลโฉบลงมาคาบซองไป | **Hero:** Hey! | นกร้อง |
| <img src="MarineCadet/shot06.jpg" width="320"> | **#6**<br>384-504<br>(16-21 วิ, 120 f) | กล้องสะบัด (whip pan) ตามนก: นกบินข้ามกำแพงไปโกดังเสบียง ฮีโร่วิ่งตาม ครูฝึกเอามือกุมหน้า | - | เพลงตลกสั้น |
| <img src="MarineCadet/shot07.jpg" width="320"> | **#7**<br>504-576<br>(21-24 วิ, 72 f) | หยุดภาพฮีโร่กลางกระโดด: การ์ดชื่อ | การ์ดชื่อ **MARINE CADET**: *Order is a promise. Keep it.* | เพลงจบ + ภาพค้าง |

## BountyHunter: หัวใหญ่ จ่ายหนัก (SmugglersHollow, 600 เฟรม = 25 วิ)

![BountyHunter contact sheet](BountyHunter_sheet.jpg)

| ภาพ | ช็อต / เฟรม | กล้อง + สิ่งที่เกิด | บท (ซับ) | เสียง |
|---|---|---|---|---|
| <img src="BountyHunter/shot01.jpg" width="320"> | **#1**<br>0-96<br>(0-4 วิ, 96 f) | ท้ายเรือพาย มองไปข้างหน้า: เรือพายลอดอุโมงค์ถ้ำทะเล ตะเกียงแขวนเป็นทาง | - | น้ำหยด, ฝีพาย |
| <img src="BountyHunter/shot02.jpg" width="320"> | **#2**<br>96-168<br>(4-7 วิ, 72 f) | มุมกว้าง ท่าเรือในถ้ำ: ตลาดเถื่อน คนคลุมหัวต่อราคากัน | - | เสียงจอแจ |
| <img src="BountyHunter/shot03.jpg" width="320"> | **#3**<br>168-288<br>(7-12 วิ, 120 f) | แพนช้าข้าม Bounty Board: ใบประกาศเต็มกระดาน (หน้ากัปตันของเราเอง เงาไว้บางใบ = เป้าในอนาคต) | - | กระดาษพลิ้ว |
| <img src="BountyHunter/shot04.jpg" width="320"> | **#4**<br>288-360<br>(12-15 วิ, 72 f) | ใกล้บนโต๊ะ Old Gaff: Gaff นับเหรียญ → ถุงหนักของฮีโร่ตกลงโต๊ะ เหรียญกระเด็น | - | "ตุ้บ" |
| <img src="BountyHunter/shot05.jpg" width="320"> | **#5**<br>360-456<br>(15-19 วิ, 96 f) | ข้ามไหล่ฮีโร่ มองหน้า Gaff: Gaff ยิ้มเห็นฟันทอง | **Old Gaff:** Small fry. Big heads pay big. | เสียงหัวเราะต่ำ |
| <img src="BountyHunter/shot06.jpg" width="320"> | **#6**<br>456-528<br>(19-22 วิ, 72 f) | ใกล้ที่ใบประกาศ: Gaff ตอกใบประกาศใหม่ลงกระดาน ฮีโร่ดึงออกมาถือ | - | ตอกตะปู |
| <img src="BountyHunter/shot07.jpg" width="320"> | **#7**<br>528-600<br>(22-25 วิ, 72 f) | ฮีโร่หันหลังเดินออก ใบประกาศในมือ: การ์ดชื่อ | การ์ดชื่อ **BOUNTY HUNTER**: *Every face on the wall has a price.* | เพลงธีม Bounty Hunter |

## Outlaw: กฎหมายทิ้งกุญแจ คุณเก็บได้ (ShackleReef, 720 เฟรม = 30 วิ)

![Outlaw contact sheet](Outlaw_sheet.jpg)

| ภาพ | ช็อต / เฟรม | กล้อง + สิ่งที่เกิด | บท (ซับ) | เสียง |
|---|---|---|---|---|
| <img src="Outlaw/shot01.jpg" width="320"> | **#1**<br>0-96<br>(0-4 วิ, 96 f) | มุมกว้าง พายุกลางคืน: เรือคุก (ตัวเรือมีกรงเหล็ก โซ่พาด) ฝ่าคลื่น | - | ฟ้าร้อง, โซ่กระทบ |
| <img src="Outlaw/shot02.jpg" width="320"> | **#2**<br>96-192<br>(4-8 วิ, 96 f) | ในห้องขัง แสงตะเกียงลอดลูกกรง: ฮีโร่นั่งก้มหน้า ข้อมือล่ามโซ่ ผู้คุมเดินผ่าน | - | น้ำหยด, ฝีเท้า |
| <img src="Outlaw/shot03.jpg" width="320"> | **#3**<br>192-240<br>(8-10 วิ, 48 f) | กล้องสั่นแรง เอียงทั้งฉาก: เรือชนแนวปะการัง ทุกอย่างลื่นไปข้างหนึ่ง | - | ครืน! ไม้แตก |
| <img src="Outlaw/shot04.jpg" width="320"> | **#4**<br>240-336<br>(10-14 วิ, 96 f) | ใกล้ที่พื้น: ประตูกรงหลุด ผู้คุมล้มหมดสติ พวงกุญแจไถลมาหยุดที่เท้าฮีโร่ | - | กุญแจกระทบพื้น |
| <img src="Outlaw/shot05.jpg" width="320"> | **#5**<br>336-456<br>(14-19 วิ, 120 f) | ตามหลังฮีโร่ปีนบันไดขึ้นดาดฟ้าเอียง → เปิดกว้าง: ฝน เห็นแสงไฟเมือง Rumhold อีกฝั่งแนวปะการัง ธงหัวกะโหลกของเกาะ | - | เพลงธีมโจรเริ่ม |
| <img src="Outlaw/shot06.jpg" width="320"> | **#6**<br>456-576<br>(19-24 วิ, 120 f) | มุมต่ำ Rattle Jack บนโขดหิน: ชูตะเกียง โบกให้ตามมา | **Rattle Jack:** Lookin' for a way out? Rumhold takes anyone the law won't. | ฝน, ตะเกียงไหว |
| <img src="Outlaw/shot07.jpg" width="320"> | **#7**<br>576-648<br>(24-27 วิ, 72 f) | ใกล้ที่เสาไม้: ใบประกาศเปียกฝนหน้าฮีโร่ "5,000" ถูกลมพัดมาแปะเสา | - | กระดาษตบเสา |
| <img src="Outlaw/shot08.jpg" width="320"> | **#8**<br>648-720<br>(27-30 วิ, 72 f) | ฮีโร่ดึงใบประกาศออก ขยำ โยนทิ้งทะเล: การ์ดชื่อ | การ์ดชื่อ **OUTLAW**: *The law threw away the key. You found it.* | กระดาษลงน้ำ, เพลงธีมโจร |

## RelicSeeker: แผนที่ครึ่งหนึ่ง (InkwellIsle, 576 เฟรม = 24 วิ)

![RelicSeeker contact sheet](RelicSeeker_sheet.jpg)

| ภาพ | ช็อต / เฟรม | กล้อง + สิ่งที่เกิด | บท (ซับ) | เสียง |
|---|---|---|---|---|
| <img src="RelicSeeker/shot01.jpg" width="320"> | **#1**<br>0-96<br>(0-4 วิ, 96 f) | มุมกว้าง หอสมุดบนผา ฟ้าสีน้ำหมึกตอนพลบค่ำ: หน้าต่างเรืองแสงเทียน | - | ลมทะเล, ระฆังลม |
| <img src="RelicSeeker/shot02.jpg" width="320"> | **#2**<br>96-168<br>(4-7 วิ, 72 f) | ในห้อง ชั้นหนังสือสูง: บรรณารักษ์ปั๊ม "OVERDUE" ลงหนังสือ ฮีโร่ยิ้มแห้ง | - | ปั๊ม "ปึง" (ตลก) |
| <img src="RelicSeeker/shot03.jpg" width="320"> | **#3**<br>168-264<br>(7-11 วิ, 96 f) | ใกล้บนโต๊ะ: ฮีโร่คลี่แผนที่โบราณ เส้นเรืองแสงชี้ลงใต้ Daybreak | - | เสียงเรืองแสงวิ้ง |
| <img src="RelicSeeker/shot04.jpg" width="320"> | **#4**<br>264-312<br>(11-13 วิ, 48 f) | หน้าต่าง: เทียนดับวูบ เงาคนนอกหน้าต่าง | - | เงียบกริบ |
| <img src="RelicSeeker/shot05.jpg" width="320"> | **#5**<br>312-408<br>(13-17 วิ, 96 f) | กล้องสั่น: Tomb Robber ทุบหน้าต่างเข้ามา ฉีกแผนที่ไปครึ่งหนึ่ง แล้วกระโดดหนีลงผา | - | กระจกแตก |
| <img src="RelicSeeker/shot06.jpg" width="320"> | **#6**<br>408-504<br>(17-21 วิ, 96 f) | ข้ามไหล่ Sage Quill: ปราชญ์ยื่นครึ่งที่เหลือให้ฮีโร่ | **Sage Quill:** Half a map is still a promise. Go fetch the other half. | ลมพัดผ่านหน้าต่างแตก |
| <img src="RelicSeeker/shot07.jpg" width="320"> | **#7**<br>504-576<br>(21-24 วิ, 72 f) | ฮีโร่วิ่งออกประตู ลมพัดกระดาษปลิว: การ์ดชื่อ | การ์ดชื่อ **RELIC SEEKER**: *The sea remembers what people forget.* | ลมแรง, เพลงธีม Relic Seeker |
