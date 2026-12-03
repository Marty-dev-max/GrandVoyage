# ศึกษา Veloren แล้วเอามาทำแมพ voxel (3 ธ.ค. 2026, 0.1.36-remake)

Veloren = เกม voxel RPG โอเพนซอร์ส (Rust, GPL-3.0). เราอ่าน **วิธีคิด** ของตัวสร้างโลก (`world/src`) แล้วเขียนใหม่เป็น Luau
ของเราเองทั้งหมด **ไม่ได้ก๊อปโค้ด ชื่อ หรือ asset ของเขา** (ต่างภาษา ต่างโครงสร้าง ตัวเลขจูนเองให้เข้ากับเกาะ Roblox)

## Veloren สร้างโลกยังไง (ไฟล์ที่อ่าน)

| ขั้น | Veloren | ไอเดีย |
|---|---|---|
| 1 รูปทวีป | `sim/mod.rs` `map_edge_factor`, `alt_nz` (HybridMulti) | noise หลายชั้น ขอบโลกค่อยๆ จมทะเล |
| 2 ภูเขา | `chaos_nz` (RidgedMulti), `alt = alt_base + alt_main x chaos^1.2` | noise แบบสันคม ภูเขาขึ้นเฉพาะที่ "วุ่นวาย" |
| 3 กระจายความสูง | `sim/util.rs` `uniform_noise` | เรียงลำดับแล้วแปลงเป็นอันดับ (histogram equalize) คุมสัดส่วนที่ราบ/เขาได้แม่น |
| 4 การกัดเซาะ | `sim/erosion.rs` `fill_sinks`, `get_drainage`, `erode` (Braun-Willett stream power + debris/diffusion) | น้ำฝนไหลลงต่ำ รวมกันยิ่งมากยิ่งกัดเซาะ = หุบเขา สันเขา ตามธรรมชาติ |
| 5 แม่น้ำ/ทะเลสาบ | `get_rivers` (ความกว้างจากสูตร Manning ~ Q^3/8 S^-3/16), `get_lakes` | แม่น้ำเกิดเองตามปริมาณน้ำที่ไหลมารวม แอ่งที่น้ำขังกลายเป็นทะเลสาบ |
| 6 คอลัมน์ | `column.rs` (river_dist ขุดหุบ, cliff_factor ทำหน้าผาขั้นบันได, warp) | ความละเอียดสูงสุ่มจากตาราง sim หยาบ + รายละเอียด |
| 7 สีพื้น | `column.rs` ผสมสีตาม อุณหภูมิ (ลดตามความสูง) x ความชื้น, marble noise เลือกเฉด | หญ้าเย็น/อุ่น/ชื้น, ทราย, ดิน, หิน, หิมะ |
| 8 ชั้นบล็อก | `block.rs` grass_depth แล้วเป็นหิน | หญ้าหนา 1.5-3.5 ช่อง ข้างใต้เป็นหิน |
| 9 ต้นไม้ | `layer/tree.rs` + `StructureGen2d` (1 จุดต่อช่องตาราง ขยับสุ่ม) | ป่าเป็นแถบตามความชื้น ชนิดตามภูมิอากาศ |
| 10 เมือง/ถนน | `civ/mod.rs` A* บนตาราง sim (ค่าความชัน/น้ำ) | ยังไม่ได้ทำ (ดู "ต่อไป") |

## ของเรา (ไฟล์ใหม่)

- `src/shared/Modules/VoxelTerrain.lua` = ตัวสร้าง (ขั้น 1-9 ข้างบน) Luau ล้วน ไม่มี Instance ไม่ใช้ `math.noise`
  (เขียน Perlin เอง) → Lune กับในเกมได้เกาะเดียวกันเป๊ะจาก seed เดียวกัน. ตัวเลือกหลัก: `seed`, `radius`, `cell` 6,
  `step` 2, `peak` 120, `ranges` (เส้นสันเขาเอง หรือปล่อยให้สุ่ม), `pads` (ที่ราบสำหรับเมือง/ท่าเรือ), `temp`, `humid`.
- `src/server/World/VoxelIsland.lua` = แปลงเป็นบล็อก: คอลัมน์ที่สูงเท่ากันและสีเดียวกันรวมเป็นสี่เหลี่ยมใหญ่ (greedy
  meshing) ชิ้นละ 1-2 Part (หญ้าคลุมด้านข้าง 2 ขั้น ข้างใต้เป็นหิน), น้ำแม่น้ำ/ทะเลสาบ = แผ่นใส, ต้นไม้ = Kit EnvProp
  (AssetService.DressWorld เปลี่ยนเป็นโมเดล voxel เหมือนต้นไม้ทั้งแมพ).
- Dev tab → **Voxel Terrain**: สร้างเกาะทดสอบในทะเลว่างข้างหน้าเรา แล้ววาร์ปขึ้นเกาะ (Admin cmd `vterrain` "seed[:radius]" /
  "random" / "clear").
- **ก้าวขึ้นขั้นอัตโนมัติ** (Parkour `tryStep`, GameConfig.Parkour StepMax 2.3): เดินชนขั้นไม่เกิน 2.3 studs = เด้งขึ้นเอง
  (Veloren ก็ก้าวขึ้นบล็อกเอง) vault เริ่มที่ 2.4 แทน 1.3 (ไม่งั้นวิ่งขึ้นเขาแล้ว vault ทุกขั้น).
- พรีวิวนอก Studio: `lune run tools/vterrain_preview.luau out.json <seed> <radius> [key=value]` แล้ว
  `python3 tools/vterrain_render.py out.json out.png` (ภาพ isometric + แผนที่มุมบน). ภาพ: `docs/screenshots/vterrain_seed*.png`.
- โมเดล .rbxm ลากเข้า Studio ดูได้เลยไม่ต้อง Play: `lune run tools/vterrain_bake.luau build/GrandVoyage.rbxlx out.rbxm <seed> <radius>`.

ตัวเลข (เกาะรัศมี 375 = ขนาดเกาะจริงหลังสเกล x1.5): ~8,900 Part + ~350 ต้นไม้/พุ่ม/หิน, สร้าง ~0.2 วิ (generator) + ~0.5 วิ (บล็อก)
ใน Lune. ช่อง 4 studs = ~13,000 Part (ละเอียดกว่า), ช่อง 8 = ~6,300.

## ต่อไป (เสนอ)
1. เจ้าของลองเกาะทดสอบใน Studio (Dev tab) แล้วบอกว่าชอบ/ไม่ชอบอะไร (สูงไป, หน้าผาเยอะไป, ป่าน้อยไป, สี...).
2. ใช้กับ **เกาะทะเล 2 (W3)** = เกาะธรรมชาติ + `pads` ให้เมือง/ท่าเรือวางบนที่ราบ, หรือใช้ทำ **ภูเขา v2** ของเกาะเดิม (Plan-Worldbuild-v2
   ข้อ "Mountains") เฉพาะโซนป่า/ภูเขานอกเมือง.
3. ถนน/ทางเดินแบบ Veloren `civ`: A* บนตาราง sim (ชัน = แพง, ข้ามแม่น้ำ = สะพาน) ระหว่างเมือง ท่าเรือ และจุดมอน.
4. ถ้ำ (`layer/cave.rs`) ใต้ภูเขา เป็นดันเจี้ยน/ที่ซ่อนสมบัติ.
