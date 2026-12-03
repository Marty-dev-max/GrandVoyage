"""Render a VoxelTerrain preview JSON (tools/vterrain_preview.luau) to a PNG: isometric voxel view + top-down map.

usage: python3 tools/vterrain_render.py <in.json> <out.png> [px_per_stud] [view: se|sw|ne|nw]
Columns are drawn back to front (painter's order works for a height field), each as a top face and the two visible
side faces down to the neighbour in that direction. Water = translucent sheet at the water line. Props = little
block trees (pine / broad / palm), bushes and boulders. Needs Pillow + numpy only.
"""
import json
import math
import sys

import numpy as np
from PIL import Image, ImageDraw

K_WATER, K_GRASS, K_SAND, K_ROCK, K_SNOW, K_DIRT, K_PAD = 0, 1, 2, 3, 4, 5, 6


def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c)


def main():
    src, out = sys.argv[1], sys.argv[2]
    k = float(sys.argv[3]) if len(sys.argv) > 3 else 1.1
    view = sys.argv[4] if len(sys.argv) > 4 else "se"
    d = json.load(open(src))
    N, cell, step, x0 = d["N"], d["cell"], d["step"], d["x0"]
    H = np.array(d["H"]).reshape(N, N)  # [j][i]
    KIND = np.array(d["KIND"]).reshape(N, N)
    SHADE = np.array(d["SHADE"]).reshape(N, N)
    pal = d["palette"]
    water = {}
    for idx, w in d["water"]:
        water[idx - 1] = w

    # view: rotate the grid so the camera always looks from +x,+z (south-east by default)
    rot = {"se": 0, "sw": 1, "nw": 2, "ne": 3}[view]

    def rotij(i, j):
        for _ in range(rot):
            i, j = j, N - 1 - i
        return i, j

    cos30, sin30 = math.cos(math.pi / 6), math.sin(math.pi / 6)
    W = int(N * cell * 2 * cos30 * k) + 40
    top_h = H.max() * step * k
    Hh = int(N * cell * 2 * sin30 * k + top_h) + 60
    half_h = N * cell * sin30 * k
    img = Image.new("RGB", (W, Hh), (26, 62, 104))
    dr = ImageDraw.Draw(img, "RGBA")
    ox, oy = W / 2, top_h + 30 + half_h

    def P(x, y, z):  # grid-space studs -> screen
        return (ox + (x - z) * cos30 * k, oy + (x + z - N * cell) * sin30 * k - y * k)

    # inverse rotation: screen grid (a, b) -> map column (i, j)
    inv = {}
    for j in range(N):
        for i in range(N):
            inv[rotij(i, j)] = (i, j)

    def col(a, b):
        return inv.get((a, b))

    def height(a, b):
        c = col(a, b)
        if c is None:
            return -12
        return int(H[c[1], c[0]])

    props_at = {}
    for p in d["props"]:
        i = int(round((p["x"] - x0) / cell))
        j = int(round((p["z"] - x0) / cell))
        if 0 <= i < N and 0 <= j < N:
            props_at.setdefault(rotij(i, j), []).append(p)

    def tint(c):
        return tuple(c)

    for s in range(2 * N - 1):  # diagonals, far (small a+b) first
        for a in range(max(0, s - N + 1), min(N, s + 1)):
            b = s - a
            c = col(a, b)
            if c is None:
                continue
            i, j = c
            h = int(H[j, i])
            if h < -4 and (j * N + i) not in water:
                continue  # open sea: the game's own sea floor + water
            kind = int(KIND[j, i])
            sh = int(SHADE[j, i])
            base = pal[str(kind)][sh - 1] if str(kind) in pal else pal[kind][sh - 1]
            y = h * step
            X, Z = a * cell, b * cell
            # side faces down to the neighbour in front (+a / +b)
            for (dx, dz, f) in ((1, 0, 0.78), (0, 1, 0.62)):
                nh = height(a + dx, b + dz) * step
                if nh < y:
                    lo = max(nh, -26)
                    side = base if (y - lo) <= step else (pal["soil"] if kind in (K_GRASS, K_PAD) else base)
                    if kind == K_GRASS and (y - lo) > 3 * step:
                        side = pal["stone"]
                    if dx == 1:
                        q = [P(X + cell, y, Z), P(X + cell, y, Z + cell), P(X + cell, lo, Z + cell), P(X + cell, lo, Z)]
                    else:
                        q = [P(X, y, Z + cell), P(X + cell, y, Z + cell), P(X + cell, lo, Z + cell), P(X, lo, Z + cell)]
                    dr.polygon(q, fill=shade(side, f))
                    # grass lip: one step of the surface colour on top of the soil
                    if side is not base and y - lo > step:
                        if dx == 1:
                            q2 = [P(X + cell, y, Z), P(X + cell, y, Z + cell), P(X + cell, y - step, Z + cell), P(X + cell, y - step, Z)]
                        else:
                            q2 = [P(X, y, Z + cell), P(X + cell, y, Z + cell), P(X + cell, y - step, Z + cell), P(X, y - step, Z + cell)]
                        dr.polygon(q2, fill=shade(base, f))
            top = [P(X, y, Z), P(X + cell, y, Z), P(X + cell, y, Z + cell), P(X, y, Z + cell)]
            dr.polygon(top, fill=shade(base, 1.0 if h > 0 else 0.85))
            idx = j * N + i
            wl = water.get(idx)
            if wl is None and h < 0:
                wl = 0
            if wl is not None:
                wy = wl * step
                wq = [P(X, wy, Z), P(X + cell, wy, Z), P(X + cell, wy, Z + cell), P(X, wy, Z + cell)]
                depth = max(0, wy - y)
                alpha = int(min(225, 120 + depth * 8))
                dr.polygon(wq, fill=tuple(pal["water"]) + (alpha,))
            for p in props_at.get((a, b), []):
                draw_prop(dr, P, X + cell / 2, y, Z + cell / 2, p, k)

    # top-down map (right side)
    S = 3
    tm = Image.new("RGB", (N * S, N * S))
    px = tm.load()
    hm = H.astype(float) * step
    gy, gx = np.gradient(hm)
    for j in range(N):
        for i in range(N):
            kind = int(KIND[j, i])
            base = pal[str(kind)][int(SHADE[j, i]) - 1]
            lit = 1.0 + (-gx[j, i] - gy[j, i]) * 0.05
            c = shade(base, max(0.55, min(1.3, lit)))
            if H[j, i] < 0 or (j * N + i) in water:
                c = (40, 110, 160) if (j * N + i) in water else (30, 80, 130)
            for u in range(S):
                for v in range(S):
                    px[i * S + u, j * S + v] = c
    tdr = ImageDraw.Draw(tm)
    for pr in d["props"]:
        i = (pr["x"] - x0) / cell
        j = (pr["z"] - x0) / cell
        col_ = {"Pine": (30, 80, 50), "Broad": (40, 110, 40), "Palm": (70, 130, 50), "Bush": (60, 120, 60), "Boulder": (90, 90, 90)}[pr["kind"]]
        tdr.rectangle([i * S - 1, j * S - 1, i * S + 1, j * S + 1], fill=col_)
    out_img = Image.new("RGB", (W + N * S + 20, max(Hh, N * S + 20)), (18, 40, 70))
    out_img.paste(img, (0, 0))
    out_img.paste(tm, (W + 10, 10))
    ImageDraw.Draw(out_img).text((W + 14, N * S + 14 if N * S + 30 < Hh else 14),
                                 "seed %s  r %s  %d ms" % (d["opts"]["seed"], d["opts"]["radius"], d["ms"]), fill=(230, 230, 230))
    out_img.save(out)
    print("wrote", out, out_img.size)


def box(dr, P, cx, y, cz, w, hgt, color, k, d=None):
    d = d or w
    x0, x1, z0, z1 = cx - w / 2, cx + w / 2, cz - d / 2, cz + d / 2
    dr.polygon([P(x1, y + hgt, z0), P(x1, y + hgt, z1), P(x1, y, z1), P(x1, y, z0)], fill=shade(color, 0.78))
    dr.polygon([P(x0, y + hgt, z1), P(x1, y + hgt, z1), P(x1, y, z1), P(x0, y, z1)], fill=shade(color, 0.62))
    dr.polygon([P(x0, y + hgt, z0), P(x1, y + hgt, z0), P(x1, y + hgt, z1), P(x0, y + hgt, z1)], fill=color)


def draw_prop(dr, P, cx, y, cz, p, k):
    s = p["size"]
    kind = p["kind"]
    trunk = (110, 76, 48)
    if kind == "Pine":
        box(dr, P, cx, y, cz, 1.6 * s, 4 * s, trunk, k)
        for t in range(4):
            w = (9 - t * 2.2) * s
            box(dr, P, cx, y + (3 + t * 3) * s, cz, w, 3 * s, (40, 96 - t * 4, 62), k)
    elif kind == "Broad":
        box(dr, P, cx, y, cz, 1.8 * s, 7 * s, trunk, k)
        box(dr, P, cx, y + 6 * s, cz, 9 * s, 4 * s, (58, 128, 52), k)
        box(dr, P, cx, y + 10 * s, cz, 6 * s, 2.5 * s, (74, 146, 60), k)
    elif kind == "Palm":
        box(dr, P, cx, y, cz, 1.3 * s, 12 * s, (150, 110, 70), k)
        box(dr, P, cx, y + 12 * s, cz, 8 * s, 1.2 * s, (76, 150, 58), k, 2.2 * s)
        box(dr, P, cx, y + 12 * s, cz, 2.2 * s, 1.2 * s, (76, 150, 58), k, 8 * s)
    elif kind == "Bush":
        box(dr, P, cx, y, cz, 3.5 * s, 2.5 * s, (64, 128, 58), k)
    elif kind == "Boulder":
        box(dr, P, cx, y, cz, 4 * s, 3 * s, (120, 116, 110), k, 3.2 * s)


if __name__ == "__main__":
    main()
