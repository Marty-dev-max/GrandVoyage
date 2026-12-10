"""Model gallery contact sheets (0.1.346, owner: "send me every NPC and monster model so I can pick which to fix").
python tools/render_gallery.py <gallery.json> <out_dir>
gallery.json comes from tools/export_gallery.luau. Plain Python + Pillow (no Blender, no numpy): voxel blocks are drawn
as flat-shaded polygons (painter's order) in a 3/4 front view, face decals (assets/faces) mapped onto the head.
Creature monsters made as GLBs use their Blender previews (assets/models3d/preview/Mon_<Id>.png); the two sea beasts
use docs/screenshots/seabeast_<Name>.png. Every tile gets a code (M1, B1, N1, C1) so the owner can name it.
"""
import json
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

SRC, OUT = sys.argv[1], sys.argv[2]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
data = json.load(open(SRC))
os.makedirs(OUT, exist_ok=True)

COLS = 6
TW, TH = 300, 372  # tile
IMG_H = 278  # model area of a tile
SS = 3  # supersampling
FONT_DIR = "C:/Windows/Fonts"


def font(name, size):
    for n in (name, "arialbd.ttf", "arial.ttf"):
        try:
            return ImageFont.truetype(os.path.join(FONT_DIR, n), size)
        except OSError:
            pass
    return ImageFont.load_default()


F_NAME = font("segoeuib.ttf", 19)
F_SUB = font("segoeui.ttf", 14)
F_CODE = font("segoeuib.ttf", 20)
F_TITLE = font("segoeuib.ttf", 34)
F_HEAD = font("segoeuib.ttf", 24)


def norm(v):
    l = math.sqrt(v[0] ** 2 + v[1] ** 2 + v[2] ** 2) or 1
    return (v[0] / l, v[1] / l, v[2] / l)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


# camera: the model faces -Z; look from its front-right, a little above (3/4 front view)
YAW, PITCH = math.radians(32), math.radians(14)
CAM = norm((math.sin(YAW) * math.cos(PITCH), math.sin(PITCH), -math.cos(YAW) * math.cos(PITCH)))  # toward the camera
FWD = (-CAM[0], -CAM[1], -CAM[2])
RIGHT = norm(cross(FWD, (0, 1, 0)))
UP = cross(RIGHT, FWD)
LIGHT = norm((CAM[0] * 0.55 - RIGHT[0] * 0.45 + 0, CAM[1] * 0.55 + 0.8, CAM[2] * 0.55 - RIGHT[2] * 0.45))

CUBE = [(x, y, z) for x in (-.5, .5) for y in (-.5, .5) for z in (-.5, .5)]
FACES = [((0, 1, 3, 2), (-1, 0, 0)), ((4, 6, 7, 5), (1, 0, 0)), ((0, 4, 5, 1), (0, -1, 0)), ((2, 3, 7, 6), (0, 1, 0)),
         ((0, 2, 6, 4), (0, 0, -1)), ((1, 5, 7, 3), (0, 0, 1))]


def mat(R, v):
    return (dot(R[0:3], v), dot(R[3:6], v), dot(R[6:9], v))


_imgs = {}


def face_img(path, tint):
    key = (path, tuple(round(t, 3) for t in tint))
    if key not in _imgs:
        im = Image.open(os.path.join(ROOT, path)).convert("RGBA")
        if any(t < 0.999 for t in tint):
            r, g, b, a = im.split()
            r = r.point(lambda v, t=tint[0]: int(v * t))
            g = g.point(lambda v, t=tint[1]: int(v * t))
            b = b.point(lambda v, t=tint[2]: int(v * t))
            im = Image.merge("RGBA", (r, g, b, a))
        _imgs[key] = im
    return _imgs[key]


def render_vox(parts, flat=False):
    """parts -> RGBA image (TW x IMG_H) of the model, fitted."""
    polys = []  # (depth, kind, screen pts (3D projected), color | img info)
    for p in parts:
        if p.get("skip"):
            continue
        cf = p["cf"]
        pos = cf[0:3]
        R = cf[3:12]
        size = p["size"]
        if p.get("img"):
            # decal on the plate's front (-Z) face: image left = the part's +X (as seen from the front)
            def wp(lx, ly):
                v = mat(R, (lx * size[0], ly * size[1], 0))
                return (v[0] + pos[0], v[1] + pos[1], v[2] + pos[2])
            nrm = mat(R, (0, 0, -1))
            if dot(nrm, CAM) <= 0.02:
                continue
            tl, tr, bl = wp(.5, .5), wp(-.5, .5), wp(.5, -.5)
            cen = wp(0, 0)
            polys.append((dot(cen, CAM) + 0.03, "img", (tl, tr, bl), (p["img"], p.get("color", [1, 1, 1]))))
            continue
        w = []
        for c in CUBE:
            v = mat(R, (c[0] * size[0], c[1] * size[1], c[2] * size[2]))
            w.append((v[0] + pos[0], v[1] + pos[1], v[2] + pos[2]))
        col = p["color"]
        for idx, n in FACES:
            nw = mat(R, n)
            if dot(nw, CAM) <= 1e-4:
                continue
            q = [w[i] for i in idx]
            depth = sum(dot(v, CAM) for v in q) / 4
            if flat:
                s = 1.0
            else:
                s = 0.62 + 0.38 * max(0.0, dot(nw, LIGHT)) + (0.06 if nw[1] > 0.7 else 0)
            polys.append((depth, "poly", q, tuple(min(255, int(c * 255 * s)) for c in col)))
    if not polys:
        return Image.new("RGBA", (TW, IMG_H), (0, 0, 0, 0))

    def proj(v):
        return (dot(v, RIGHT), -dot(v, UP))

    xs, ys = [], []
    for _, kind, q, _ in polys:
        for v in q:
            x, y = proj(v)
            xs.append(x)
            ys.append(y)
    minx, maxx, miny, maxy = min(xs), max(xs), min(ys), max(ys)
    W, H = TW * SS, IMG_H * SS
    margin = 16 * SS
    sc = min((W - 2 * margin) / max(maxx - minx, 1e-3), (H - 2 * margin) / max(maxy - miny, 1e-3))
    ox = W / 2 - (minx + maxx) / 2 * sc
    oy = H / 2 - (miny + maxy) / 2 * sc

    def scr(v):
        x, y = proj(v)
        return (x * sc + ox, y * sc + oy)

    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    polys.sort(key=lambda t: t[0])
    for _, kind, q, info in polys:
        if kind == "poly":
            pts = [scr(v) for v in q]
            edge = tuple(int(c * 0.82) for c in info)
            draw.polygon(pts, fill=info + (255,), outline=edge + (255,))
        else:
            tl, tr, bl = (scr(v) for v in q)
            src = face_img(info[0], info[1])
            iw, ih = src.size
            ex, ey = (tr[0] - tl[0]) / iw, (tr[1] - tl[1]) / iw
            fx, fy = (bl[0] - tl[0]) / ih, (bl[1] - tl[1]) / ih
            det = ex * fy - fx * ey
            if abs(det) < 1e-9:
                continue
            br = (tr[0] + bl[0] - tl[0], tr[1] + bl[1] - tl[1])
            bx0 = int(math.floor(min(tl[0], tr[0], bl[0], br[0])))
            by0 = int(math.floor(min(tl[1], tr[1], bl[1], br[1])))
            bx1 = int(math.ceil(max(tl[0], tr[0], bl[0], br[0])))
            by1 = int(math.ceil(max(tl[1], tr[1], bl[1], br[1])))
            if bx1 <= bx0 or by1 <= by0:
                continue
            # output (x, y) in the crop -> input (u, v): in = A^-1 (out + crop origin - tl)
            ia, ib, ic, id_ = fy / det, -fx / det, -ey / det, ex / det
            cx, cy = bx0 - tl[0], by0 - tl[1]
            coeffs = (ia, ib, ia * cx + ib * cy, ic, id_, ic * cx + id_ * cy)
            patch = src.transform((bx1 - bx0, by1 - by0), Image.AFFINE, coeffs, resample=Image.BILINEAR)
            img.alpha_composite(patch, (bx0, by0))
    return img.resize((TW, IMG_H), Image.LANCZOS)


def render_png(path, crop_box=None):
    im = Image.open(os.path.join(ROOT, path)).convert("RGBA")
    if crop_box:
        im = im.crop(crop_box)
    else:
        bb = im.getchannel("A").getbbox()
        if bb:
            im = im.crop(bb)
    W, H = TW - 24, IMG_H - 24
    s = min(W / im.width, H / im.height)
    im = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.LANCZOS)
    out = Image.new("RGBA", (TW, IMG_H), (0, 0, 0, 0))
    out.alpha_composite(im, ((TW - im.width) // 2, (IMG_H - im.height) // 2))
    return out


def wrap(draw, text, f, width):
    words, lines, cur = text.split(), [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if draw.textlength(t, font=f) <= width or not cur:
            cur = t
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


def tile(entry, code, model_img, accent):
    t = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
    d = ImageDraw.Draw(t)
    d.rounded_rectangle((4, 4, TW - 5, TH - 5), radius=14, fill=(236, 240, 247, 255), outline=(170, 180, 198, 255), width=2)
    d.rounded_rectangle((8, 8, TW - 9, IMG_H), radius=10, fill=(206, 220, 238, 255))
    t.alpha_composite(model_img, (0, 2))
    # code badge
    cw = d.textlength(code, font=F_CODE) + 18
    d.rounded_rectangle((10, 10, 10 + cw, 40), radius=8, fill=accent)
    d.text((10 + cw / 2, 25), code, font=F_CODE, fill=(255, 255, 255), anchor="mm")
    y = IMG_H + 6
    for line in wrap(d, entry["title"], F_NAME, TW - 22)[:2]:
        d.text((TW / 2, y), line, font=F_NAME, fill=(24, 28, 40), anchor="ma")
        y += 22
    for line in entry["subs"]:
        for l2 in wrap(d, line, F_SUB, TW - 22)[:2]:
            if y > TH - 22:
                break
            d.text((TW / 2, y), l2, font=F_SUB, fill=(78, 86, 104), anchor="ma")
            y += 17
    return t


def sheet(name, title, sections, accent):
    """sections = [(header, [(entry, code, img)])]"""
    rows = 0
    for _, items in sections:
        rows += math.ceil(len(items) / COLS)
    PAD = 18
    H = 70 + sum(46 + math.ceil(len(items) / COLS) * TH for _, items in sections) + PAD
    W = COLS * TW + 2 * PAD
    img = Image.new("RGBA", (W, H), (44, 52, 70, 255))
    d = ImageDraw.Draw(img)
    d.text((PAD + 4, 16), title, font=F_TITLE, fill=(255, 255, 255))
    y = 70
    for header, items in sections:
        d.text((PAD + 6, y + 8), header, font=F_HEAD, fill=(255, 214, 110))
        y += 46
        for i, (entry, code, mimg) in enumerate(items):
            r, c = divmod(i, COLS)
            img.alpha_composite(tile(entry, code, mimg, accent), (PAD + c * TW, y + r * TH))
        y += math.ceil(len(items) / COLS) * TH
    path = os.path.join(OUT, name)
    img.convert("RGB").save(path, optimize=True)
    print(path, img.size)
    return path


# ---------- monsters ----------
models = data["models"]
SEA_IDS = {"BaySerpent", "Leviathan", "BeastBramblejaw", "BeastLanternmaw", "FortCore"}
SEA_SHOTS = {"BeastBramblejaw": ("docs/screenshots/seabeast_Bramblejaw.png", (200, 120, 700, 480)),
             "BeastLanternmaw": ("docs/screenshots/seabeast_Lanternmaw.png", None),
             "BaySerpent": ("assets/models3d/preview/BaySerpent_full.png", (350, 230, 1080, 660))}
failed = []


def model_image(m):
    if m["kind"] == "vox":
        return render_vox(m["parts"], m.get("flat"))
    shot = SEA_SHOTS.get(m["id"])
    path = shot[0] if shot else "assets/models3d/preview/" + m["glb"] + ".png"
    if not os.path.exists(os.path.join(ROOT, path)):
        failed.append(m["id"])
        return Image.new("RGBA", (TW, IMG_H), (0, 0, 0, 0))
    return render_png(path, shot[1] if shot else None)


def mon_entry(m):
    subs = ["%s  ·  Lv %s" % (m["id"], m.get("level", "?"))]
    extra = []
    if m.get("scale", 1) and abs(m.get("scale", 1) - 1) > 0.01:
        extra.append("size x%g" % m["scale"])
    extra.append("GLB model" if m["kind"] == "glb" else "voxel char" + (" (%s)" % m["race"] if m.get("race") else ""))
    subs.append("  ·  ".join(extra))
    return {"title": m["name"], "subs": subs}


mons = [m for m in models if m["group"] in ("mob", "mini", "boss", "sea")]
mons.sort(key=lambda m: (m.get("level") or 0, m["id"]))
mobs = [m for m in mons if m["group"] == "mob" and m["id"] not in SEA_IDS]
minis = [m for m in mons if (m["group"] == "mini" or m["id"].startswith("Ironreed")) and m["id"] not in SEA_IDS]
bosses = [m for m in mons if m["group"] == "boss" and m["id"] not in SEA_IDS]
sea = [m for m in mons if m["id"] in SEA_IDS]

# sea beasts first in the screenshot crop for Lanternmaw: crop its left third (3 colour variants side by side)
if os.path.exists(os.path.join(ROOT, SEA_SHOTS["BeastLanternmaw"][0])):
    w, h = Image.open(os.path.join(ROOT, SEA_SHOTS["BeastLanternmaw"][0])).size
    SEA_SHOTS["BeastLanternmaw"] = (SEA_SHOTS["BeastLanternmaw"][0], (int(w * 0.07), int(h * 0.17), int(w * 0.26), int(h * 0.7)))
    w, h = Image.open(os.path.join(ROOT, SEA_SHOTS["BeastBramblejaw"][0])).size
    SEA_SHOTS["BeastBramblejaw"] = (SEA_SHOTS["BeastBramblejaw"][0], (int(w * 0.07), int(h * 0.17), int(w * 0.26), int(h * 0.7)))


def items(list_, prefix, start, entry_fn):
    out = []
    for i, m in enumerate(list_):
        print(prefix + str(start + i), m["id"])
        out.append((entry_fn(m), prefix + str(start + i), model_image(m)))
    return out


mob_items = items(mobs, "M", 1, mon_entry)
sheet("monsters.png", "Monsters  (%d)  -  regular mobs by level" % len(mobs), [("Regular monsters", mob_items)], (52, 120, 210, 255))
b1 = items(minis, "B", 1, mon_entry)
b2 = items(bosses, "B", 1 + len(b1), mon_entry)
b3 = items(sea, "B", 1 + len(b1) + len(b2), mon_entry)
sheet("bosses.png", "Bosses  (%d)  -  mini bosses, MVP / dungeon bosses, sea bosses" % (len(minis) + len(bosses) + len(sea)),
      [("Mini bosses (one per island) + sword-master trial", b1), ("MVP + dungeon bosses", b2), ("Sea bosses + guild-war core", b3)],
      (200, 60, 60, 255))


# ---------- NPCs ----------
def npc_entry(m):
    isl = m.get("islands") or []
    where = ", ".join(isl) if len(isl) <= 3 else "%d islands" % len(isl)
    return {"title": m["name"], "subs": ["role: %s" % m.get("role", "?"), where]}


npcs = [m for m in models if m["group"] == "npc"]
ROLE_ORDER = {"Guide": 0, "SwordMaster": 1, "PirateChief": 1, "Trader": 2, "Marine": 3, "Commissary": 3, "Informant": 4, "Gate guard": 4,
              "BossBoard": 5, "Dungeon": 5, "Blacksmith": 6, "Shop": 7, "Tavern": 8, "Shipwright": 9, "BlackMarket": 7, "Fence": 7}
npcs.sort(key=lambda m: (ROLE_ORDER.get(m.get("role"), 5), m["name"], ",".join(m.get("islands") or [])))
named = [m for m in npcs if ROLE_ORDER.get(m.get("role"), 5) <= 4]
service = [m for m in npcs if ROLE_ORDER.get(m.get("role"), 5) > 4]
n1 = items(named, "N", 1, npc_entry)
n2 = items(service, "N", 1 + len(n1), npc_entry)
sheet("npcs.png", "NPCs  (%d looks)  -  map NPCs + spawned ones" % len(npcs),
      [("Story NPCs: quest givers, masters, traders, guards", n1), ("Shop / service NPCs (same title = same look unless shown twice)", n2)],
      (60, 150, 90, 255))

extras = [m for m in models if m["group"] == "extra"]
CUT_NAMES = {"cadet": "Navy cadet", "folk1": "Night-market folk 1", "folk2": "Night-market folk 2", "folk3": "Night-market folk 3",
             "folk4": "Night-market folk 4", "jailer": "Jailer", "navy1": "Navy officer", "navy2": "Navy rating 1",
             "navy3": "Navy rating 2", "navy_sil": "Navy silhouette", "silhouette": "Silhouette"}


def extra_entry(m):
    return {"title": CUT_NAMES.get(m["id"], m["id"]), "subs": ["cutscene extra: %s" % m["id"], "pure black on purpose" if (m.get("flat") or "sil" in m["id"]) else ""]}


c1 = items(extras, "C", 1, extra_entry)
sheet("npcs_cutscene.png", "Cutscene extras  (%d)  -  people seen only in story cutscenes" % len(extras), [("Cutscene extras", c1)],
      (130, 90, 180, 255))
print("failed:", failed)
