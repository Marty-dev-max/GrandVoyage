#!/usr/bin/env python3
"""0.1.461 loading screen layers (owner: detailed pixel scene, ship deck sailing toward an island at golden hour).

The two source paintings were generated with the ElevenLabs image tool (bytedance-seedream-5.5, one take each, our own
prompts; flow "LarpTales loading screen v2"): bg = sky + sun star + island + open sea (no ship), deck = the ship's deck,
rail, mast and rigging on a transparent background. This script snaps them to a real pixel grid (1/4 size, BOX filter),
limits the palette (no dither: the paintings carry their own halftone dots) and cuts the moving layers:

  ls_sky.png     sky above the horizon (the island cut out and the hole filled from its row neighbours)
  ls_island.png  the island alone (alpha), drawn over the sea so it can drift a pixel on its own
  ls_sea.png     the sea below the horizon (LoadingScreen slices it into strips that sway)
  ls_deck.png    the deck (alpha thresholded to hard pixel edges)

  python tools/gen_loading_layers.py <bg.png> <deck.png>
Prints the layer rects (pixels on the 680 x 384 grid) for LoadingScreen.SCENE. Upload with Studio MCP open_cloud_invoke
(or tools/upload_images.py assets/ui ...) and put the ids in LoadingScreen.SCENE + assets/ui/uploaded.json.
"""
import os
import sys

import numpy as np
from PIL import Image

W, H = 680, 384
HORIZON = 198  # first sea row on the 680 x 384 grid (found from the row colours of the bg painting)
ISLAND = (150, 146, 344, 202)  # x0, y0, x1, y1 search box around the island + lighthouse
LIGHTHOUSE = (254, 268, 180)  # x0, x1 of the tower column, last row it can be the only island pixel
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui")


def quantize(rgb, colors):
    im = Image.fromarray(rgb.astype(np.uint8), "RGB")
    q = im.quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    return np.asarray(q.convert("RGB")).astype(int)


def components(hit):
    """4-connected components of a bool grid -> list of pixel lists, biggest first"""
    h, w = hit.shape
    seen = np.zeros_like(hit)
    out = []
    for sy in range(h):
        for sx in range(w):
            if hit[sy, sx] and not seen[sy, sx]:
                stack, comp = [(sy, sx)], []
                seen[sy, sx] = True
                while stack:
                    y, x = stack.pop()
                    comp.append((y, x))
                    for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                        if 0 <= ny < h and 0 <= nx < w and hit[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            stack.append((ny, nx))
                out.append(comp)
    out.sort(key=len, reverse=True)
    return out


def island_mask(a):
    """island = green turf + brown / violet rock (blue not above green, unlike the lavender clouds) + the lighthouse
    tower; only the biggest connected blob is kept (stray cloud / ray pixels dropped), then each row is filled from
    its first to its last pixel (the silhouette has no holes)"""
    x0, y0, x1, y1 = ISLAND
    box = a[y0:y1, x0:x1]
    r, g, b = box[..., 0], box[..., 1], box[..., 2]
    lum = (r * 3 + g * 6 + b) / 10
    green = (g >= r - 12) & (g > b + 5)
    rock = (r < 210) & (b <= g + 10) & (lum < 160)
    hit = green | rock
    low = np.arange(y0, y1)[:, None] >= HORIZON - 12
    hit = hit | (low & (lum < 150) & (b < r + 40))  # the shadowed violet rock at the waterline
    lx0, lx1, ly1 = LIGHTHOUSE
    for y in range(0, ly1 - y0):
        ref = a[y0 + y, lx1 + 3]
        for x in range(lx0 - x0, lx1 - x0):
            if np.abs(box[y, x] - ref).sum() > 60:
                hit[y, x] = True
    keep = np.zeros_like(hit)
    comps = components(hit)
    for comp in comps:
        if comp is comps[0] or (len(comp) >= 25 and max(y for y, _ in comp) >= keep.shape[0] - 12):
            for (y, x) in comp:  # the main blob + low rock pieces near the waterline
                keep[y, x] = True
    # fill holes: everything not reachable from the box border through non-island pixels
    outside = np.zeros_like(keep)
    h, w = keep.shape
    stack = [(y, x) for y in range(h) for x in (0, w - 1)] + [(y, x) for y in (0,) for x in range(w)]
    while stack:
        y, x = stack.pop()
        if 0 <= y < h and 0 <= x < w and not keep[y, x] and not outside[y, x]:
            outside[y, x] = True
            stack += [(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)]
    m = np.zeros(a.shape[:2], bool)
    m[y0:y1, x0:x1] = ~outside
    return m


def main():
    bg = np.asarray(Image.open(sys.argv[1]).convert("RGB").resize((W, H), Image.BOX)).astype(int)
    dk = Image.open(sys.argv[2]).convert("RGBA").resize((W, H), Image.BOX)
    bgq = bg.copy()
    bgq[:HORIZON] = quantize(bg[:HORIZON], 96)
    bgq[HORIZON:] = quantize(bg[HORIZON:], 80)
    m = island_mask(bg)
    ys, xs = np.nonzero(m)
    ix0, ix1, iy0, iy1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    # island layer (alpha), sky with the hole filled by a row lerp between the span ends
    isl = np.zeros((iy1 - iy0, ix1 - ix0, 4), np.uint8)
    isl[..., :3] = quantize(bg[iy0:iy1, ix0:ix1], 48)  # own palette: the sky palette has no greens
    isl[..., 3] = np.where(m[iy0:iy1, ix0:ix1], 255, 0)
    sky = bgq.copy()
    for y in range(iy0, min(iy1, HORIZON)):
        x = 0
        while x < W:
            if m[y, x]:
                a0 = x - 1
                while x < W and m[y, x]:
                    x += 1
                a1 = min(x, W - 1)
                ca, cb = sky[y, a0], sky[y, a1]
                for xx in range(a0 + 1, a1):
                    t = (xx - a0) / (a1 - a0)
                    sky[y, xx] = ca + (cb - ca) * t
            x += 1
    Image.fromarray(sky[:HORIZON].astype(np.uint8), "RGB").save(os.path.join(OUT, "ls_sky.png"))
    Image.fromarray(bgq[HORIZON:].astype(np.uint8), "RGB").save(os.path.join(OUT, "ls_sea.png"))
    Image.fromarray(isl, "RGBA").save(os.path.join(OUT, "ls_island.png"))
    d = np.asarray(dk).astype(int)
    alpha = d[..., 3] >= 128
    rgb = quantize(np.where(alpha[..., None], d[..., :3], 0), 64)
    deck = np.zeros((H, W, 4), np.uint8)
    deck[..., :3] = rgb
    deck[..., 3] = np.where(alpha, 255, 0)
    Image.fromarray(deck, "RGBA").save(os.path.join(OUT, "ls_deck.png"))
    print("SCENE = { w = %d, h = %d, horizon = %d," % (W, H, HORIZON))
    print("\tisland = { x = %d, y = %d, w = %d, h = %d }," % (ix0, iy0, ix1 - ix0, iy1 - iy0))
    print("}")


if __name__ == "__main__":
    main()
