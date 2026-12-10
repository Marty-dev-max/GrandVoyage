"""Face scar images, v2 (0.1.357, owner: "scars too geometric, like pointed ovals: organic shapes with tapered ends,
slight curves, irregular edges, depth (highlight / shadow edge), skin-blended colour, more distinct types instead of
mirrored left / right, and sliders for position, angle, width, length and opacity").

One PNG per Looks.Scars type (2..15) -> assets/faces/scar<i>.png. Each image holds only its scar, drawn on a canvas
with the aspect of the type's base plate (Looks.ScarTypes bw : bl, in face widths), the long axis vertical. VoxelChar
puts it on its own plate in front of the face, moved / turned / stretched by the player's sliders. The texture is
light (pale core, darker rim and shadow, a bright highlight edge): the game multiplies it by a skin-based tone, so it
blends with every skin colour.

    python tools/gen_scars.py            (then upload assets/faces/scar*.png and put the ids in Config/FaceImages)
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'faces')
LONG = 256  # long side of every image (px)
SS = 4  # supersampling

# the base plate of each type in face widths (bw across, bl along the scar) - keep in step with Looks.ScarTypes
PLATES = {
    2: (0.2, 0.72), 3: (0.22, 0.62), 4: (0.32, 0.32), 5: (0.3, 0.74), 6: (0.36, 0.46), 7: (0.22, 0.3), 8: (0.1, 0.16),
    9: (0.36, 0.34), 10: (0.28, 0.26), 11: (0.08, 0.2), 12: (0.08, 0.16), 13: (0.2, 0.36), 14: (0.16, 0.56), 15: (0.16, 0.16),
}

CORE = (250, 226, 220, 236)
RIM = (176, 122, 122, 222)
SHADOW = (112, 72, 78, 170)
LIGHT = (255, 252, 248, 210)
STITCH = (62, 34, 40, 245)


class Canvas:
    """Draw in face units around the canvas centre (x right, y up)."""

    def __init__(self, bw, bl):
        if bw >= bl:
            self.cw, self.ch = LONG * SS, max(16, round(LONG * bl / bw)) * SS
        else:
            self.cw, self.ch = max(16, round(LONG * bw / bl)) * SS, LONG * SS
        self.k = self.cw / bw  # px per face width
        self.img = Image.new('RGBA', (self.cw, self.ch), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def p(self, x, y):
        return (self.cw / 2 + x * self.k, self.ch / 2 - y * self.k)

    def done(self):
        img = self.img.filter(ImageFilter.GaussianBlur(SS * 0.45))
        return img.resize((self.cw // SS, self.ch // SS), Image.LANCZOS)


def noise1(rng, n, amp, smooth=3):
    """smoothed random values along a line"""
    v = [rng.uniform(-1, 1) for _ in range(n + 2 * smooth)]
    return [sum(v[i:i + 2 * smooth + 1]) / (2 * smooth + 1) * amp for i in range(n)]


def path(rng, a, b, bend=0.0, wobble=0.004, n=40):
    """points from a to b with a gentle bend (face units, + = to the left of a->b) and small wobble"""
    (x0, y0), (x1, y1) = a, b
    L = math.hypot(x1 - x0, y1 - y0)
    nx, ny = -(y1 - y0) / L, (x1 - x0) / L
    wob = noise1(rng, n + 1, wobble * 2.5, 2)
    pts = []
    for i in range(n + 1):
        t = i / n
        off = bend * 4 * t * (1 - t) + wob[i] * math.sin(math.pi * t)
        pts.append((x0 + (x1 - x0) * t + nx * off, y0 + (y1 - y0) * t + ny * off))
    return pts


def outline(rng, pts, width, taper=0.6, ragged=0.22, lump=(0.35, 0.65)):
    """a closed polygon around a path: fullest off-centre, sharp naturally tapered ends, irregular edges"""
    n = len(pts) - 1
    ragL = noise1(rng, n + 1, ragged, 1)
    ragR = noise1(rng, n + 1, ragged, 1)
    swell = noise1(rng, n + 1, 0.25, 4)
    peak = rng.uniform(*lump)
    left, right = [], []
    for i, (x, y) in enumerate(pts):
        t = i / n
        s = math.sin(math.pi * (t / peak * 0.5 if t < peak else 0.5 + (t - peak) / (1 - peak) * 0.5)) ** taper
        hw = width / 2 * max(0.0, s) * (1 + swell[i])
        a = pts[max(0, i - 1)]
        b = pts[min(n, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        L = math.hypot(dx, dy) or 1
        nx, ny = -dy / L, dx / L
        left.append((x + nx * hw * (1 + ragL[i]), y + ny * hw * (1 + ragL[i])))
        right.append((x - nx * hw * (1 + ragR[i]), y - ny * hw * (1 + ragR[i])))
    return left + right[::-1]


def cut(c, rng, a, b, width=0.032, bend=0.0, taper=0.6, ragged=0.22, wobble=0.004):
    """one healed cut: soft shadow below, darker rim, pale raised core, a thin highlight along its upper edge"""
    pts = path(rng, a, b, bend, wobble)
    sh = [(x + width * 0.12, y - width * 0.18) for x, y in outline(random.Random(rng.random()), pts, width * 1.5, taper, ragged)]
    c.d.polygon([c.p(*q) for q in sh], fill=SHADOW)
    rim = outline(random.Random(rng.random()), pts, width * 1.35, taper, ragged * 0.8)
    c.d.polygon([c.p(*q) for q in rim], fill=RIM)
    c.d.polygon([c.p(*q) for q in outline(rng, pts, width, taper, ragged)], fill=CORE)
    hi = [(x - width * 0.12, y + width * 0.14) for x, y in outline(random.Random(rng.random()), pts, width * 0.32, taper * 1.4, 0.1)]
    c.d.polygon([c.p(*q) for q in hi], fill=LIGHT)
    return pts


def stitches(c, rng, pts, base_gap=0.07, length=0.05):
    """cross stitches at irregular spacing and angles"""
    seglen = [math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(len(pts) - 1)]
    total = sum(seglen)
    s = base_gap * rng.uniform(0.5, 0.9)
    acc, i = 0.0, 0
    while s < total - base_gap * 0.4:
        while acc + seglen[i] < s:
            acc += seglen[i]
            i += 1
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        t = (s - acc) / seglen[i]
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        ang = math.atan2(y1 - y0, x1 - x0) + math.pi / 2 + math.radians(rng.uniform(-22, 22))
        ln = length * rng.uniform(0.75, 1.25) / 2
        p0 = (x - math.cos(ang) * ln, y - math.sin(ang) * ln)
        p1 = (x + math.cos(ang) * ln, y + math.sin(ang) * ln)
        c.d.line([c.p(*p0), c.p(*p1)], fill=STITCH, width=max(2, int(c.k * 0.009)))
        for q in (p0, p1):
            r = c.k * 0.006
            X, Y = c.p(*q)
            c.d.ellipse([X - r, Y - r, X + r, Y + r], fill=STITCH)
        s += base_gap * rng.uniform(0.6, 1.45)


def blotch(c, rng, cx, cy, rx, ry, fill, n=28, rough=0.22):
    pts = []
    ph = [rng.uniform(0, 6.28) for _ in range(3)]
    for i in range(n):
        a = i / n * 2 * math.pi
        r = 1 + rough * (math.sin(a * 3 + ph[0]) * 0.5 + math.sin(a * 5 + ph[1]) * 0.3 + math.sin(a * 2 + ph[2]) * 0.4) + rng.uniform(-rough, rough) * 0.4
        pts.append(c.p(cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r))
    c.d.polygon(pts, fill=fill)


def burn(c, rng, bw, bl):
    """a mottled burn patch: an irregular darker edge, a pale shiny middle, uneven blotches"""
    blotch(c, rng, 0.01, -0.01, bw * 0.46, bl * 0.46, SHADOW, rough=0.28)
    blotch(c, rng, 0, 0, bw * 0.43, bl * 0.43, RIM, rough=0.26)
    blotch(c, rng, 0.0, 0.01, bw * 0.34, bl * 0.33, (236, 200, 194, 230), rough=0.3)
    for _ in range(16):
        x, y = rng.uniform(-0.3, 0.3) * bw, rng.uniform(-0.3, 0.3) * bl
        r = rng.uniform(0.03, 0.08)
        col = rng.choice([CORE, (226, 182, 178, 220), (198, 146, 146, 200), LIGHT])
        blotch(c, rng, x, y, r, r * rng.uniform(0.6, 1.3), col, n=14, rough=0.35)
    for _ in range(5):  # thin shiny creases
        x, y = rng.uniform(-0.25, 0.25) * bw, rng.uniform(-0.25, 0.25) * bl
        a = rng.uniform(0, math.pi)
        L = rng.uniform(0.04, 0.09)
        c.d.line([c.p(x - math.cos(a) * L, y - math.sin(a) * L), c.p(x + math.cos(a) * L, y + math.sin(a) * L)], fill=LIGHT, width=int(c.k * 0.006))


def scrape(c, rng, bw, bl):
    """a grazed patch: many fine streaks along the length, uneven lengths, faint specks"""
    blotch(c, rng, 0, 0, bw * 0.4, bl * 0.44, (214, 168, 162, 120), rough=0.3)
    for _ in range(26):
        x = rng.uniform(-0.36, 0.36) * bw
        y = rng.uniform(-0.2, 0.2) * bl
        L = rng.uniform(0.25, 0.42) * bl
        w = rng.uniform(0.006, 0.014)
        col = rng.choice([RIM, CORE, (200, 140, 138, 200)])
        pts = path(rng, (x, y + L / 2), (x + rng.uniform(-0.02, 0.02), y - L / 2), rng.uniform(-0.01, 0.01), 0.002, 16)
        c.d.polygon([c.p(*q) for q in outline(rng, pts, w, 0.5, 0.3)], fill=col)
    for _ in range(30):
        x, y = rng.uniform(-0.4, 0.4) * bw, rng.uniform(-0.42, 0.42) * bl
        r = c.k * rng.uniform(0.003, 0.007)
        X, Y = c.p(x, y)
        c.d.ellipse([X - r, Y - r, X + r, Y + r], fill=SHADOW)


def puncture(c, rng):
    """a puckered round wound: a pale pit with short creases pulled in around it"""
    for i in range(9):
        a = i / 9 * 2 * math.pi + rng.uniform(-0.2, 0.2)
        L = rng.uniform(0.045, 0.07)
        cut(c, rng, (math.cos(a) * 0.022, math.sin(a) * 0.022), (math.cos(a) * L, math.sin(a) * L), 0.012, 0, 0.7, 0.15, 0.001)
    blotch(c, rng, 0.004, -0.006, 0.03, 0.028, SHADOW, rough=0.2)
    blotch(c, rng, 0, 0, 0.026, 0.024, RIM, rough=0.2)
    blotch(c, rng, -0.002, 0.003, 0.016, 0.015, CORE, rough=0.25)


def jagged(c, rng, a, b, width, teeth=7):
    """a zigzag slash: straight runs that change direction, with small side nicks"""
    (x0, y0), (x1, y1) = a, b
    L = math.hypot(x1 - x0, y1 - y0)
    nx, ny = -(y1 - y0) / L, (x1 - x0) / L
    pts = [a]
    for i in range(1, teeth):
        t = i / teeth + rng.uniform(-0.03, 0.03)
        off = (1 if i % 2 else -1) * rng.uniform(0.012, 0.03)
        pts.append((x0 + (x1 - x0) * t + nx * off, y0 + (y1 - y0) * t + ny * off))
    pts.append(b)
    for i in range(len(pts) - 1):
        w = width * (0.55 + 0.45 * math.sin(math.pi * (i + 0.5) / (len(pts) - 1)))
        cut(c, rng, pts[i], pts[i + 1], w, 0, 0.35, 0.2, 0.002)
    for _ in range(3):
        i = rng.randrange(1, len(pts) - 1)
        x, y = pts[i]
        s = rng.choice([-1, 1])
        cut(c, rng, (x, y), (x + nx * s * 0.035 + rng.uniform(-0.01, 0.01), y + ny * s * 0.035), width * 0.45, 0, 0.7, 0.2, 0.001)


def draw(i, rng):
    bw, bl = PLATES[i]
    c = Canvas(bw, bl)
    h = bl / 2 * 0.94
    if i == 2:  # Slash: one long cut, slightly curved
        cut(c, rng, (0.01, h), (-0.01, -h), 0.036, 0.022)
    elif i == 3:  # Jagged Slash
        jagged(c, rng, (0.0, h), (0.0, -h), 0.03, 7)
    elif i == 4:  # Cross Scar: one long, one shorter, not quite square
        cut(c, rng, (-0.13, 0.14), (0.13, -0.13), 0.03, 0.01)
        cut(c, rng, (-0.1, -0.09), (0.11, 0.12), 0.026, -0.008)
    elif i == 5:  # Stitched Wound: irregular stitch spacing
        pts = cut(c, rng, (0.01, h * 0.97), (-0.01, -h * 0.97), 0.03, 0.03, 0.55, 0.18)
        stitches(c, rng, pts, 0.075, 0.075)
    elif i == 6:  # Claw Marks: uneven lengths and starts, each its own curve
        for x, top, bot, w in ((-0.11, 0.2, -0.14, 0.024), (-0.02, 0.21, -0.2, 0.028), (0.075, 0.16, -0.17, 0.025), (0.155, 0.08, -0.07, 0.016)):
            cut(c, rng, (x + 0.02, top), (x - 0.025, bot), w, rng.uniform(0.01, 0.02), 0.5, 0.2)
    elif i == 7:  # Twin Cuts: two parallel, different lengths
        cut(c, rng, (-0.04, 0.14), (-0.04, -0.12), 0.026, 0.012)
        cut(c, rng, (0.045, 0.09), (0.045, -0.14), 0.022, 0.01)
    elif i == 8:  # Chin Nick: a short cut with a little hook
        cut(c, rng, (0.0, 0.07), (0.0, -0.06), 0.03, 0.02, 0.6)
    elif i == 9:  # Burn Patch
        burn(c, rng, bw, bl)
    elif i == 10:  # Scrape
        scrape(c, rng, bw, bl)
    elif i == 11:  # Split Lip: a short split with a pale crease
        cut(c, rng, (0.0, 0.09), (0.004, -0.09), 0.026, 0.006, 0.7)
        cut(c, rng, (0.012, 0.03), (0.022, -0.02), 0.01, 0, 0.7, 0.1)
    elif i == 12:  # Brow Notch: a short deep nick
        cut(c, rng, (0.004, 0.07), (-0.004, -0.07), 0.034, 0.004, 0.45)
    elif i == 13:  # Hook Scar: a C-shaped curve
        cut(c, rng, (-0.045, 0.16), (-0.045, -0.16), 0.03, 0.1, 0.55)
    elif i == 14:  # Forehead Gash: long, jagged at one end
        cut(c, rng, (0.0, h), (0.0, -h * 0.2), 0.034, 0.015)
        jagged(c, rng, (0.0, -h * 0.15), (0.01, -h), 0.026, 4)
    elif i == 15:  # Puncture
        puncture(c, rng)
    return c.done()


def main():
    os.makedirs(OUT, exist_ok=True)
    for i in PLATES:
        draw(i, random.Random(1000 + i)).save(os.path.join(OUT, f'scar{i}.png'))
    print('scars written to', os.path.abspath(OUT))


if __name__ == '__main__':
    main()
