"""Pose preview renderer (v0.25.66): draws tools/export_pose.luau output as flat-shaded cubes, no Blender needed.
python3 tools/render_pose.py poses.json out.png [scale]
Each pose gets a tile pair: FRONT (looking at the character's face; it faces -Z) above SIDE (from its right, +X).
0.1.226: plain Python (Pillow only, no numpy), so it runs on the owner's PC with the gv-pylib Python.
Parts may carry "kind": "weapon" (drawn a bit brighter) and labels may carry "strike": true (gold frame).
"""
import json
import sys
from PIL import Image, ImageDraw

src, out = sys.argv[1], sys.argv[2]
S = float(sys.argv[3]) if len(sys.argv) > 3 else 34.0
data = json.load(open(src))
labels = data.get("labels", [])
n = max(1, len(labels))
TW, TH = int(9 * S), int(8.2 * S)
img = Image.new("RGB", (TW * n, TH * 2 + 20), (40, 44, 58))
draw = ImageDraw.Draw(img)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def mat(R, v):  # R = row-major 3x3 (9 numbers)
    return (dot(R[0:3], v), dot(R[3:6], v), dot(R[6:9], v))


CUBE = [(x, y, z) for x in (-.5, .5) for y in (-.5, .5) for z in (-.5, .5)]
FACES = [((0, 1, 3, 2), (-1, 0, 0)), ((4, 6, 7, 5), (1, 0, 0)), ((0, 4, 5, 1), (0, -1, 0)), ((2, 3, 7, 6), (0, 1, 0)),
         ((0, 2, 6, 4), (0, 0, -1)), ((1, 5, 7, 3), (0, 0, 1))]
_l = (0.45, 0.8, -0.4)
_ln = dot(_l, _l) ** 0.5
LIGHT = tuple(v / _ln for v in _l)

# view = (right axis, up axis, toward-camera axis) in Roblox space
VIEWS = {"front": ((-1, 0, 0), (0, 1, 0), (0, 0, -1)),
         "side": ((0, 0, -1), (0, 1, 0), (1, 0, 0))}


def render(parts, view, ox, oy, off):
    right, up, toward = VIEWS[view]
    polys = []
    for p in parts:
        cf = p["cf"]
        pos = (cf[0] - off, cf[1], cf[2])
        R = cf[3:12]
        size = p["size"]
        w = []
        for c in CUBE:
            v = mat(R, (c[0] * size[0], c[1] * size[1], c[2] * size[2]))
            w.append((v[0] + pos[0], v[1] + pos[1], v[2] + pos[2]))
        col = p["color"]
        bright = 1.15 if p.get("kind") == "weapon" else 1.0
        for idx, nrm in FACES:
            nw = mat(R, nrm)
            if dot(nw, toward) <= 0:
                continue
            q = [w[i] for i in idx]
            depth = sum(dot(v, toward) for v in q) / 4
            shade = (0.5 + 0.5 * max(0.0, dot(nw, LIGHT))) * bright
            c = tuple(int(min(255, v * 255 * shade)) for v in col)
            pts = [(ox + TW / 2 + dot(v, right) * S, oy + TH - 0.4 * S - dot(v, up) * S) for v in q]
            polys.append((depth, pts, c))
    polys.sort(key=lambda e: e[0])
    for _, pts, c in polys:
        draw.polygon(pts, fill=c, outline=tuple(max(0, v - 40) for v in c))


for i, lab in enumerate(labels):
    parts = [p for p in data["parts"] if p.get("pose") == i]
    render(parts, "front", i * TW, 0, lab["x"])
    render(parts, "side", i * TW, TH, lab["x"])
    draw.text((i * TW + 6, 4), lab["text"], fill=(255, 240, 160))
    if lab.get("strike"):
        draw.rectangle([i * TW + 1, 1, (i + 1) * TW - 2, TH * 2 - 2], outline=(255, 200, 60), width=3)
    for row in (0, TH):  # the ground (y = 0): feet should rest on it
        gy = row + TH - 0.4 * S
        draw.line([(i * TW + 8, gy), ((i + 1) * TW - 8, gy)], fill=(120, 150, 110), width=2)
    draw.line([(i * TW, 0), (i * TW, TH * 2)], fill=(80, 86, 110))
draw.line([(0, TH), (TW * n, TH)], fill=(80, 86, 110))
img.save(out)
print("wrote", out, img.size)
