# แก้ VFX สกิลเองใน Studio (VFX Templates)

ตั้งแต่ 0.1.213-remake เอฟเฟกต์ของสกิลมาจาก **template** ที่แก้เองใน Studio ได้ (ใช้ปลั๊กอิน VFX ตัวไหนก็ได้ที่แก้ ParticleEmitter)
โค้ดจะอ่าน template ทุกครั้งที่สกิลถูกใช้ ไม่ต้องแก้โค้ดเลย

## อยู่ตรงไหน

`ReplicatedStorage > VFXTemplates > <ชื่อเอฟเฟกต์>`

- ชื่อเอฟเฟกต์ = ค่า `fx = "..."` ของสกิลใน `Config/Classes` / `Config/Fruits` (เช่น `Smash`, `Burst`, `Heal`, `Tornado`)
- **Rojo ไม่แตะโฟลเดอร์นี้** (มันซิงก์แค่ `ReplicatedStorage.Shared`) แก้แล้วกดเซฟ ไม่โดนทับตอน `update-remake.bat` / Rojo sync
- ถ้าไม่มีโฟลเดอร์หรือไม่มี template ของเอฟเฟกต์ไหน เกมจะใช้ค่าเริ่มต้นที่อยู่ในโค้ด (`Shared/Modules/VFXTemplates.lua`) เอง

## เริ่มครั้งแรก (สร้าง template ให้แก้)

1. เปิด place ใน Studio (โหมด Edit ไม่ต้องกด Play)
2. เปิด **View > Command Bar** แล้ววางบรรทัดนี้ กด Enter:

   ```lua
   require(game.ReplicatedStorage.Shared.Modules.VFXTemplates).Seed()
   ```

3. จะมีโฟลเดอร์ `ReplicatedStorage > VFXTemplates` พร้อม template 16 ตัว
4. **กด Ctrl+S (หรือ File > Publish to Roblox)** ไม่งั้นปิด Studio แล้วหาย

`Seed()` จะไม่ทับอันที่แก้ไปแล้ว ถ้าอยากรีเซ็ตทั้งหมดกลับเป็นค่าเริ่มต้นใช้ `Seed(true)`
(อยากรีเซ็ตอันเดียว: ลบโฟลเดอร์ของมันแล้วรัน `Seed()` อีกที)

## หน้าตาของ template 1 ตัว

```
VFXTemplates
  Smash            (Folder)   Replace = true / false, BaseRadius = 9
    Cast           (Part)     เล่นที่ตัวคนใช้สกิล ตอนเริ่มกด (ช่วงง้าง / anticipation) หันไปทางเป้า
    Impact         (Part)     เล่นตรงจุดที่โดน ตอนเฟรมตีจริง (+ เวลาบินของกระสุน) = ตัวระเบิด + ฝุ่นตามหลัง
    Aura           (Part)     ติดตัวคนใช้ไปตาม Duration วินาที (สกิลบัฟ)
```

- Part ทุกอันโปร่งใส ไม่ชนอะไร ใส่ `ParticleEmitter` / `Beam` / `Trail` / `PointLight` ไว้ข้างใน (ตรงๆ หรือใน `Attachment`) ได้เลย
- Attribute ของ Part: `Offset` (Vector3) เลื่อนตำแหน่ง เช่น `0, -2.5, 0` = ที่เท้า; `Duration` (เฉพาะ Aura) = ติดตัวกี่วินาที
- Attribute ของ Folder:
  - `Replace` = **true**: ใช้ template อย่างเดียว (เอฟเฟกต์เก่าในโค้ดไม่เล่น) / **false**: เล่น template ซ้อนบนเอฟเฟกต์ในโค้ด
    (เช่นใบดาบของ CrossSlash, ลูกระเบิดที่ลอยไปของ Explosion ยังมาจากโค้ด)
  - `BaseRadius` = รัศมีสกิลที่ template นี้ออกแบบไว้ สกิลที่รัศมีใหญ่กว่าจะขยายขนาด / ความเร็วอนุภาคตามสัดส่วนให้เอง

## Attribute ของ ParticleEmitter (ชื่อเดียวกับที่ปลั๊กอิน VFX ส่วนใหญ่ใช้)

| Attribute | ความหมาย | ค่าเริ่มต้น |
|---|---|---|
| `EmitCount` | ปล่อยกี่เม็ดทีเดียว | 10 |
| `EmitDelay` | รอกี่วินาทีก่อนปล่อย (ใช้ไล่จังหวะ: แสงก่อน ดาวตาม ฝุ่นตามหลัง = ไม่โผล่พร้อมกันทีเดียว) | 0 |
| `EmitDuration` | แทนการปล่อยทีเดียว: เปิด Enabled ไว้กี่วินาทีตาม `Rate` | ไม่มี |

`PointLight` / `Beam` ใส่ attribute `Duration` (วินาที) ได้: ไฟจะสว่างขึ้นเร็วแล้วค่อยๆ ดับในเวลานั้น

## เทคนิคให้สวย (แบบที่ template เริ่มต้นทำ)

- **ไม่ให้โผล่/หายแบบป๊อป**: Transparency เริ่มที่ 1 → ลงเร็ว → ค้าง → กลับเป็น 1 ตอนจบ; Size เริ่มจาก 0 แล้วโต
- **Anticipation**: ใส่อนุภาคดูดเข้า (`Speed` ติดลบ + Shape Sphere + ShapeInOut Inward) ใน `Cast`
- **Follow-through**: ฝุ่น / ประกายที่ `EmitDelay` 0.05-0.2 และ Lifetime ยาวกว่าตัวระเบิด จะค่อยๆ จางทีหลัง
- วงบนพื้น: Orientation = VelocityPerpendicular, EmissionDirection = Top, Speed 0.01 (นอนราบ)

## ลองดูผล

กด Play แล้วใช้สกิลที่ใช้เอฟเฟกต์นั้น (หรือ Dev tab) เปลี่ยนค่าใน template ระหว่าง Play ได้ด้วย: ใน Play ให้แก้ที่
`ReplicatedStorage.VFXTemplates` ฝั่ง **Client** แล้วใช้สกิลอีกครั้งจะเห็นทันที (แต่ค่าที่แก้ตอน Play จะหายเมื่อหยุด:
จดค่าไว้แล้วไปแก้ในโหมด Edit แล้วเซฟ)

## Template ที่มีตอนนี้

`Burst` (ผลยาง/ทั่วไป ชมพู), `Smash` (ทุบพื้น), `CrossSlash`, `WaveSlash`, `Tornado`, `Heal`, `Explosion`, `Smoke`,
`Kick`, `SpinKick`, `Wind`, `AuraFire`, `AuraPink`, `AuraGreen`, `AuraYellow`, `AuraBlue`
อยากได้เอฟเฟกต์อื่นเพิ่มเป็น template: สร้างโฟลเดอร์ชื่อเดียวกับ `fx` ของสกิล ใส่ `Cast` / `Impact` / `Aura` เองได้เลย
(เกมอ่านทุกชื่อในโฟลเดอร์นี้ ไม่ต้องรอโค้ด)

## เอฟเฟกต์ตอนตีโดน (0.1.237): `HitSpark` / `HitSlash`

สองตัวนี้ไม่ใช่สกิล: เล่นทุกครั้งที่การโจมตีโดน (ผู้เล่นตีมอน, ผู้เล่นตีผู้เล่น, มอนตีผู้เล่น) จาก `Controllers/HitFX`
แก้ใน `ReplicatedStorage.VFXTemplates.HitSpark` / `.HitSlash` ได้เหมือน template อื่น (มีแค่ part `Impact`)

- **HitSpark** = ประกายตอนโดน วางบนตัวเป้าตรงด้านที่โดนตี หน้า (Front) ของ part = ทิศที่หมัด/ดาบพุ่งเข้าไป
  (ประกาย `Streaks` พุ่งทะลุไปทางนั้น, `Back` เด้งกลับมาทางคนตี) ขนาดโตตามดาเมจ และโตขึ้นอีก 1/3 ตอนคริติคอล
- **HitSlash** = เส้นฟันผ่านตัวเป้า เฉพาะดาบ (Sword / DualSword / TriSword, มอนที่ถือดาบ/กรงเล็บ/ขวาน/ตรีศูล)
  แกน +X ของ part = ทิศที่ใบดาบกำลังเหวี่ยงจริงตอนเฟรมฟัน (อ่านจากรอยดาบ SwingTrails) เส้นวาดด้วย Beam ระหว่าง
  Attachment `From` กับ `To` (ยิ่งตัวเป้าใหญ่ เกมยิ่งยืดตำแหน่ง Attachment ให้เส้นยาวขึ้น)

Attribute ใหม่ (ใช้ได้กับทุก template):

| Attribute | ใส่ที่ | ทำอะไร |
|---|---|---|
| `Tint` (0-1) | ParticleEmitter / Beam / PointLight | ใช้สีของการโจมตีนั้น (ไฟ ส้ม, น้ำแข็ง ฟ้า, ไฟฟ้า เหลือง..., ตีธรรมดา = ขาวอุ่น): 0 = สีนั้นเต็มๆ, 1 = ขาว ไม่มี attribute นี้ = ใช้สีที่ตั้งไว้เอง |
| `Sweep` (วินาที) | Beam | ปลายเส้นวิ่งจาก Attachment0 ไป Attachment1 ภายในเวลานี้ (เหมือนดาบลากผ่าน) |
| `FadeOut` (วินาที) | Beam | หลัง `Duration` ค่อยๆ จางหายในเวลานี้ (ไม่ดับพรึบ) |

สั่นจอ: Settings -> **Screen Shake** (0% = ปิด) คนตีสั่นนิดเดียว (คริ / สกิลหนักแรงขึ้น), คนโดนสั่นมากขึ้นตามดาเมจเทียบ HP

## Hit marker ตอนยิงโดน (0.1.246): `HitMarker`

ยิงด้วยอาวุธระยะไกล (หนังสติ๊ก ปืน ผงยา Doctor) แล้ว**เซิร์ฟเวอร์ยืนยันว่าโดน** จะมีกากบาท X เด้งขึ้นรอบเป้าเล็ง + เสียงติ๊กเบาๆ
เห็นแค่คนยิง ยิงพลาดไม่ขึ้น ตีโดนธรรมดา = ขาว, คริ = แดง, ฆ่าตาย = แดงเข้ม ใหญ่กว่า นานกว่า ติ๊กสองครั้ง, โดนกันไว้ (block) = จางลง

template นี้เป็น **GUI 2 มิติ** (ไม่ใช่ Part): `VFXTemplates.HitMarker` มี Frame ชื่อ `Marker` ข้างในเป็นแท่ง `Arm1..4` (แก้ขนาด ตำแหน่ง ขอบดำ UIStroke ได้เลย)
ชิ้นที่มี attribute `Tint = true` จะเปลี่ยนสีตามชนิดการโดน

| Attribute บนโฟลเดอร์ | ค่าเริ่มต้น | ทำอะไร |
|---|---|---|
| `Duration` / `KillDuration` | 0.22 / 0.38 | อยู่นานกี่วินาที (ตอนฆ่าตายใช้ค่าหลัง) |
| `Pop` | 1.45 | ขนาดตอนเริ่ม (เด้งหดลงมาเป็นขนาดจริง) |
| `CritScale` / `KillScale` | 1.15 / 1.3 | ขนาดตอนคริ / ตอนฆ่าตาย |
| `CritColor` / `KillColor` / `HeadColor` | แดง / แดงเข้ม / ทอง | สี (HeadColor ใช้ตอนยิงโดนหัว ถ้าวันหลังเก็บข้อมูลนี้) |
| `BlockedTransparency` | 0.5 | โดนกันไว้แล้วจางลงเท่าไหร่ |
| `Sound` / `Pitch` / `Volume` | BlkTick / 1.35 / 0.5 | เสียงติ๊ก (ชื่อจาก Config/Sounds) |
