"""Item model contact sheet (0.1.373-remake, owner: Bag items as spinning 3D models).
python tools/render_items.py <item_models.json> <out.png> [cols]
item_models.json comes from tools/item_models.luau. Pillow only: blocks drawn as flat-shaded quads (painter's order)
from the same view the Bag uses at rest (camera 18 degrees up, model turned -25 degrees), one tile per item, grouped
by kind, rarity colour along the bottom of each tile like the Bag cell.
"""
import json
import math
import sys

from PIL import Image, ImageDraw, ImageFont

SRC, OUT = sys.argv[1], sys.argv[2]
COLS = int(sys.argv[3]) if len(sys.argv) > 3 else 12
data = json.load(open(SRC))
TW, TH, IMG = 150, 178, 140
SS = 2
BG = (20, 22, 30)
CELL = (34, 37, 48)


def font(size, bold=False):
    for n in (("segoeuib.ttf" if bold else "segoeui.ttf"), "arial.ttf"):
        try:
            return ImageFont.truetype("C:/Windows/Fonts/" + n, size)
        except OSError:
            pass
    return ImageFont.load_default()


F_NAME, F_HEAD, F_TITLE = font(12), font(22, True), font(30, True)

YAW, PITCH = math.radians(-25), math.radians(18)
LIGHT = (-0.55, -1.0, -0.7)
ln = math.sqrt(sum(c * c for c in LIGHT))
LIGHT = tuple(-c / ln for c in LIGHT)  # towards the light


def rot(v):
    x, y, z = v
    c, s = math.cos(YAW), math.sin(YAW)
    x, z = c * x + s * z, -s * x + c * z
    c, s = math.cos(PITCH), math.sin(PITCH)
    y, z = c * y - s * z, s * y + c * z  # camera above, looking down
    return x, y, z


def faces(p):
    m = p["cf"]
    pos = m[0:3]
    R = [[m[3], m[4], m[5]], [m[6], m[7], m[8]], [m[9], m[10], m[11]]]
    hx, hy, hz = (s / 2 for s in p["size"])

    def w(a, b, c):
        return tuple(pos[i] + R[i][0] * a + R[i][1] * b + R[i][2] * c for i in range(3))

    out = []
    for ax, sgn in ((0, 1), (0, -1), (1, 1), (1, -1), (2, 1), (2, -1)):
        n = tuple(R[i][ax] * sgn for i in range(3))
        if ax == 0:
            q = [w(sgn * hx, -hy, -hz), w(sgn * hx, hy, -hz), w(sgn * hx, hy, hz), w(sgn * hx, -hy, hz)]
        elif ax == 1:
            q = [w(-hx, sgn * hy, -hz), w(hx, sgn * hy, -hz), w(hx, sgn * hy, hz), w(-hx, sgn * hy, hz)]
        else:
            q = [w(-hx, -hy, sgn * hz), w(hx, -hy, sgn * hz), w(hx, hy, sgn * hz), w(-hx, hy, sgn * hz)]
        out.append((n, q))
    return out


def render(parts):
    polys = []
    for p in parts:
        col = p["color"]
        for n, q in faces(p):
            rn = rot(n)
            if rn[2] >= -1e-4:  # facing away (camera looks along +z)
                continue
            d = max(0.0, sum(n[i] * LIGHT[i] for i in range(3)))
            k = 1.0 if p.get("neon") else 0.58 + 0.55 * d
            rgb = tuple(min(255, int(c * 255 * k)) for c in col)
            rq = [rot(v) for v in q]
            depth = sum(v[2] for v in rq) / 4
            polys.append((depth, rq, rgb, p.get("ghost")))
    if not polys:
        return Image.new("RGBA", (IMG, IMG))
    xs = [v[0] for _, q, _, _ in polys for v in q]
    ys = [v[1] for _, q, _, _ in polys for v in q]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    span = max(max(xs) - min(xs), max(ys) - min(ys), 1e-3)
    sc = IMG * SS * 0.84 / span
    im = Image.new("RGBA", (IMG * SS, IMG * SS), (0, 0, 0, 0))
    ghost = Image.new("RGBA", (IMG * SS, IMG * SS), (0, 0, 0, 0))
    dr, dg = ImageDraw.Draw(im), ImageDraw.Draw(ghost)
    polys.sort(key=lambda t: -t[0])  # far first
    for _, q, rgb, gh in polys:
        pts = [((v[0] - cx) * sc + IMG * SS / 2, -(v[1] - cy) * sc + IMG * SS / 2) for v in q]
        if gh:  # the faint stand-in limb (Transparency 0.72 in game): drawn behind, see-through
            dg.polygon(pts, fill=rgb + (255,))
        else:
            dr.polygon(pts, fill=rgb, outline=tuple(max(0, c - 28) for c in rgb))
    ghost.putalpha(ghost.getchannel("A").point(lambda a: 70 if a else 0))
    return Image.alpha_composite(ghost, im).resize((IMG, IMG), Image.LANCZOS)


GROUPS = [("Weapon", "Weapons"), ("Armor", "Armor"), ("Headgear", "Headgear"), ("Accessory", "Accessories"), ("Fruit", "Fruits (voxel fallback; the game shows the Assets.Fruits meshes)"),
          ("Consumable", "Food & Consumables"), ("Ammo", "Ammo"), ("Material", "Materials"), ("Egg", "Eggs"), ("Card", "Cards (one per type; the face picture is a decal)")]
by = {}
for e in data:
    by.setdefault(e["kind"] if e["kind"] in dict(GROUPS) else "Material", []).append(e)
rows = 0
for k, _ in GROUPS:
    n = len(by.get(k, []))
    rows += (n + COLS - 1) // COLS
heads = sum(1 for k, _ in GROUPS if by.get(k))
W = COLS * TW + 20
H = 70 + heads * 40 + rows * TH + 20
sheet = Image.new("RGB", (W, H), BG)
dr = ImageDraw.Draw(sheet)
dr.text((14, 14), "Bag item models (%d)  -  0.1.373-remake" % len(data), font=F_TITLE, fill=(240, 240, 240))
y = 70
for k, title in GROUPS:
    lst = by.get(k, [])
    if not lst:
        continue
    dr.text((14, y + 6), title, font=F_HEAD, fill=(130, 220, 240))
    y += 40
    for i, e in enumerate(lst):
        x0, y0 = 10 + (i % COLS) * TW, y + (i // COLS) * TH
        dr.rectangle([x0 + 3, y0 + 3, x0 + TW - 4, y0 + TH - 4], fill=CELL, outline=(0, 0, 0))
        rim = tuple(int(c * 255) for c in e["rim"])
        dr.rectangle([x0 + 3, y0 + IMG - 2, x0 + TW - 4, y0 + IMG], fill=rim)
        img = render(e["parts"])
        sheet.paste(img, (x0 + (TW - IMG) // 2, y0 + 2), img)
        name = e["name"] if len(e["name"]) <= 24 else e["name"][:23] + "."
        dr.text((x0 + 8, y0 + IMG + 6), name, font=F_NAME, fill=(235, 235, 235))
        dr.text((x0 + 8, y0 + IMG + 21), e["id"] + (" (sway)" if e.get("spin") == "sway" else ""), font=font(10), fill=(140, 146, 160))
    y += ((len(lst) + COLS - 1) // COLS) * TH
sheet.save(OUT)
print("wrote", OUT, sheet.size)
