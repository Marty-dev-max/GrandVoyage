"""Boss kit review sheet: reference | current look (front + 3/4) | new model (front + 3/4), one row per boss.
  python tools/boss_sheet.py <gallery.json> <preview_dir> <out.png> <Id=ref_image> [<Id=ref_image> ...]
gallery.json = tools/export_gallery.luau (the current runtime look, drawn with tools/render_gallery.py's renderer);
preview_dir = tools/blender/voxel_bosses.py --preview output (Boss_<Id>_front.png, Boss_<Id>_34.png).
"""
import json
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
GAL, PREV, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
PAIRS = [a.split("=", 1) for a in sys.argv[4:]]

src = open(os.path.join(HERE, "render_gallery.py"), encoding="utf-8").read()
src = src[:src.index("def render_png")]
TMP = os.path.join(os.path.dirname(os.path.abspath(OUT)), "_sheet_tmp")


def renderer(yaw):
    ns = {"__file__": os.path.join(HERE, "render_gallery.py")}
    argv = sys.argv
    sys.argv = ["x", GAL, TMP]
    exec(src.replace("YAW, PITCH = math.radians(32), math.radians(14)", "YAW, PITCH = math.radians(%g), math.radians(10)" % yaw), ns)
    sys.argv = argv
    return ns


R_FRONT, R_34 = renderer(0), renderer(32)
models = {m["id"]: m for m in json.load(open(GAL))["models"] if m.get("parts")}


def font(size, bold=False):
    for n in (("segoeuib.ttf" if bold else "segoeui.ttf"), "arial.ttf"):
        try:
            return ImageFont.truetype(os.path.join("C:/Windows/Fonts", n), size)
        except OSError:
            pass
    return ImageFont.load_default()


CH = 380  # cell height
GAP = 14
F_T, F_H, F_S = font(34, True), font(22, True), font(16)


def fit(im, w, h):
    bb = im.getchannel("A").getbbox() if im.mode == "RGBA" else None
    if bb:
        im = im.crop(bb)
    s = min(w / im.width, h / im.height)
    return im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.LANCZOS)


def cell(im, w, h, bg):
    c = Image.new("RGBA", (w, h), bg)
    f = fit(im.convert("RGBA"), w - 20, h - 20)
    c.alpha_composite(f, ((w - f.width) // 2, (h - f.height) // 2))
    return c


cols = [("Reference", 300), ("Now: front", 250), ("Now: 3/4", 250), ("New model: front", 300), ("New model: 3/4", 300)]
W = sum(w for _, w in cols) + GAP * (len(cols) + 1) + 220
H = 90 + 40 + len(PAIRS) * (CH + GAP) + GAP
sheet = Image.new("RGBA", (W, H), (34, 38, 52, 255))
d = ImageDraw.Draw(sheet)
d.text((GAP, 22), "Boss models: now vs new voxel model (owner review)", font=F_T, fill=(255, 214, 102))
x = GAP + 220
for name, w in cols:
    d.text((x + 8, 92), name, font=F_H, fill=(220, 226, 240))
    x += w + GAP
y = 130
for mid, ref in PAIRS:
    m = models.get(mid)
    d.rounded_rectangle((GAP, y, W - GAP, y + CH), 14, fill=(228, 233, 242))
    title = m["name"] if m else mid
    d.text((GAP + 14, y + 16), title, font=F_H, fill=(30, 34, 46))
    d.text((GAP + 14, y + 48), mid, font=F_S, fill=(80, 86, 100))
    if m:
        d.text((GAP + 14, y + 70), "Lv %s  size x%s" % (m.get("level"), m.get("scale")), font=F_S, fill=(80, 86, 100))
    x = GAP + 220
    imgs = [Image.open(ref) if ref and os.path.exists(ref) else Image.new("RGBA", (10, 10))]  # no reference image = blank cell
    imgs.append(R_FRONT["render_vox"](m["parts"]) if m else Image.new("RGBA", (10, 10)))
    imgs.append(R_34["render_vox"](m["parts"]) if m else Image.new("RGBA", (10, 10)))
    for v in ("front", "34"):
        p = os.path.join(PREV, "Boss_%s_%s.png" % (mid, v))
        imgs.append(Image.open(p) if os.path.exists(p) else Image.new("RGBA", (10, 10)))
    for (name, w), im in zip(cols, imgs):
        bg = (255, 255, 255, 255) if name == "Reference" else ((210, 218, 232, 255) if name.startswith("Now") else (200, 226, 214, 255))
        sheet.alpha_composite(cell(im, w, CH - 20, bg), (x, y + 10))
        x += w + GAP
    y += CH + GAP
sheet.convert("RGB").save(OUT)
print("sheet", OUT, sheet.size)
