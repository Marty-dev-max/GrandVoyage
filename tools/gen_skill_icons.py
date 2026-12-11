#!/usr/bin/env python3
"""Pixel-art skill icons (v0.24.14, owner): one 32x32 sprite per skill, drawn from little shape recipes that match
what the skill does, then shaded (lit top-left), outlined and set on a dithered tile in the class / fruit color.
Saved at 8x (256 px, nearest neighbour) so they stay crisp in game.

   python3 tools/gen_skill_icons.py            -> assets/skillicons/<SkillId>.png + assets/skillicons_sheet.png
   ROBLOX_API_KEY=... python3 tools/upload_images.py assets/skillicons src/shared/Config/SkillIcons.lua
UI/SkillLook.IconId uses Config/SkillIcons first."""
import math, os, sys
from PIL import Image, ImageDraw

N = 32
SCALE = 8
ROOT = os.path.join(os.path.dirname(__file__), '..')
OUT = os.path.join(ROOT, 'assets', 'skillicons')

# tile color per class / fruit
TILE = {
    'Common': (120, 128, 150), 'Brawler': (214, 92, 52), 'Swordsman': (70, 110, 190), 'Sniper': (70, 150, 80),
    'Cook': (220, 160, 50), 'Navigator': (60, 160, 220), 'Doctor': (220, 100, 160), 'Shipwright': (150, 100, 60),
    'Bounce': (230, 90, 120), 'Blaze': (235, 110, 30), 'Haze': (130, 120, 160), 'Ward': (60, 190, 210),
    'Split': (150, 80, 190), 'Slick': (150, 190, 50), 'DualBlade': (40, 150, 130), 'TriBlade': (96, 64, 170),
    'Finisher': (52, 40, 86),  # U8 secret finishers (0.1.187): one deep night-purple tile for all 11
}

# palette
SKIN = (246, 196, 150); SKIN_D = (205, 140, 100)
STEEL = (210, 222, 236); STEEL_D = (130, 145, 170)
GOLD = (255, 205, 70); GOLD_D = (200, 140, 30)
WOOD = (150, 95, 55); WOOD_D = (100, 60, 35)
FIRE1 = (255, 240, 120); FIRE2 = (255, 160, 40); FIRE3 = (230, 70, 30)
SMOKE1 = (235, 235, 240); SMOKE2 = (180, 180, 195)
CYAN = (120, 235, 255); WHITE = (255, 255, 255)
RED = (230, 60, 60); PINK = (255, 140, 180); GREEN = (110, 220, 110); YEL = (255, 230, 80)
PURP = (190, 120, 255); BROWN = (140, 85, 50); DARK = (40, 40, 52); IRON = (90, 96, 110)
OIL = (60, 50, 30); OIL_HI = (200, 190, 80); BLUE = (90, 150, 255)


def lerp(a, b, k):
    return tuple(int(a[i] + (b[i] - a[i]) * k) for i in range(3))


class Spr:
    """a 32x32 sprite drawn with aliased shapes (pixel art); each shape has a flat color, shading comes later"""
    def __init__(self):
        self.im = Image.new('RGBA', (N, N), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)
        self.fx = Image.new('RGBA', (N, N), (0, 0, 0, 0))  # effects layer: no outline / bevel (glows, lines)
        self.e = ImageDraw.Draw(self.fx)

    def poly(self, pts, c, fx=False):
        (self.e if fx else self.d).polygon([(round(x), round(y)) for x, y in pts], fill=c + (255,))

    def rect(self, x0, y0, x1, y1, c, fx=False):
        x0, x1 = round(min(x0, x1)), round(max(x0, x1))
        y0, y1 = round(min(y0, y1)), round(max(y0, y1))
        (self.e if fx else self.d).rectangle([x0, y0, x1, y1], fill=c + (255,))

    def oval(self, cx, cy, rx, ry, c, fx=False):
        (self.e if fx else self.d).ellipse([round(cx - rx), round(cy - ry), round(cx + rx), round(cy + ry)], fill=c + (255,))

    def line(self, pts, c, w=1, fx=False):
        (self.e if fx else self.d).line([(round(x), round(y)) for x, y in pts], fill=c + (255,), width=w)

    def px(self, x, y, c, fx=True):
        if 0 <= x < N and 0 <= y < N:
            (self.fx if fx else self.im).putpixel((int(x), int(y)), c + (255,))

    def arc(self, cx, cy, r, a0, a1, c, w=2, fx=True):
        pts = [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for a in range(a0, a1 + 1, 6)]
        self.line(pts, c, w, fx)


# ---------- shape recipes (32x32, y down) ----------
def fist(s, cx=16, cy=17, k=1.0, glove=None):
    c, cd = (glove, lerp(glove, DARK, 0.3)) if glove else (SKIN, SKIN_D)
    w, h = 13 * k, 11 * k
    s.rect(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2, c)
    for i in range(4):  # knuckles
        x = cx - w / 2 + 1 + i * (w - 2) / 4
        s.rect(x, cy - h / 2 - 2 * k, x + (w - 2) / 4 - 1, cy - h / 2 + 1, c)
        s.line([(x + (w - 2) / 4 - 1, cy - h / 2 - 1), (x + (w - 2) / 4 - 1, cy - 1)], cd)
    s.rect(cx - w / 2 - 3 * k, cy - 1, cx - w / 2 + 2, cy + h / 2 - 1, c)  # thumb
    s.rect(cx - w / 2 + 1, cy + h / 2, cx + w / 2 - 1, cy + h / 2 + 4 * k, cd)  # wrist


def speed_lines(s, x0, y0, x1, y1, n=4, c=WHITE, gap=3):
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy) or 1
    nx, ny = -dy / L, dx / L
    for i in range(n):
        o = (i - (n - 1) / 2) * gap
        k = 0.55 + 0.45 * ((i * 37) % 5) / 4
        s.line([(x0 + nx * o, y0 + ny * o), (x0 + dx * k + nx * o, y0 + dy * k + ny * o)], c, 1, True)


def sword(s, x0=7, y0=25, x1=25, y1=7, blade=STEEL):
    """a sword from its pommel end (x0, y0) to its tip (x1, y1): grip, cross guard, blade with a bright edge"""
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    ux, uy = dx / L, dy / L
    nx, ny = -uy, ux
    gx, gy = x0 + ux * 5, y0 + uy * 5  # guard position
    s.line([(gx + ux, gy + uy), (x1, y1)], blade, 3)
    s.line([(gx + ux * 2 - nx * 0.6, gy + uy * 2 - ny * 0.6), (x1 - ux * 1.5, y1 - uy * 1.5)], WHITE, 1, True)
    s.line([(gx - nx * 4, gy - ny * 4), (gx + nx * 4, gy + ny * 4)], GOLD, 2)
    s.line([(x0, y0), (gx - ux, gy - uy)], WOOD, 3)
    s.px(x0 - ux, y0 - uy, GOLD, False)


def flame(s, cx, cy, r, tall=1.4):
    s.poly([(cx, cy - r * tall * 1.6), (cx + r, cy - r * 0.2), (cx + r * 0.8, cy + r * 0.7), (cx, cy + r), (cx - r * 0.8, cy + r * 0.7), (cx - r, cy - r * 0.2)], FIRE3)
    s.poly([(cx + r * 0.1, cy - r * tall * 1.0), (cx + r * 0.6, cy), (cx, cy + r * 0.75), (cx - r * 0.6, cy)], FIRE2)
    s.poly([(cx, cy - r * 0.3), (cx + r * 0.3, cy + r * 0.25), (cx, cy + r * 0.55), (cx - r * 0.3, cy + r * 0.25)], FIRE1, True)


def smoke(s, cx, cy, k=1.0, c1=SMOKE1, c2=SMOKE2):
    for dx, dy, r in ((-5, 2, 5), (4, 2, 5), (0, -3, 6), (-8, 5, 3), (8, 5, 3)):
        s.oval(cx + dx * k, cy + dy * k, r * k, r * k, c2)
    for dx, dy, r in ((-4, 0, 3), (2, -4, 4), (5, 1, 3)):
        s.oval(cx + dx * k, cy + dy * k, r * k, r * k, c1)


def bolt(s, cx=16, cy=16, k=1.0, c=YEL):
    p = [(2, -13), (-6, 1), (0, 1), (-3, 13), (7, -3), (1, -3), (5, -13)]
    s.poly([(cx + x * k, cy + y * k) for x, y in p], c)


def star(s, cx, cy, r1, r2, n, c, rot=-90, fx=False):
    pts = []
    for i in range(n * 2):
        r = r1 if i % 2 == 0 else r2
        a = math.radians(rot + i * 180 / n)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    s.poly(pts, c, fx)


def boom(s, cx=16, cy=16, k=1.0):
    star(s, cx, cy, 14 * k, 7 * k, 9, FIRE3)
    star(s, cx, cy, 10 * k, 5 * k, 8, FIRE2, rot=-70)
    star(s, cx, cy, 5 * k, 3 * k, 6, FIRE1, rot=-60, fx=True)


def shield(s, cx=16, cy=16, c=STEEL, k=1.0):
    s.poly([(cx - 10 * k, cy - 11 * k), (cx + 10 * k, cy - 11 * k), (cx + 10 * k, cy + 1 * k), (cx, cy + 12 * k), (cx - 10 * k, cy + 1 * k)], c)
    s.poly([(cx - 6 * k, cy - 7 * k), (cx + 6 * k, cy - 7 * k), (cx + 6 * k, cy), (cx, cy + 7 * k), (cx - 6 * k, cy)], lerp(c, WHITE, 0.35))


def heart(s, cx=16, cy=16, k=1.0, c=RED):
    s.oval(cx - 5 * k, cy - 4 * k, 5.5 * k, 5.5 * k, c)
    s.oval(cx + 5 * k, cy - 4 * k, 5.5 * k, 5.5 * k, c)
    s.poly([(cx - 10.5 * k, cy - 2 * k), (cx + 10.5 * k, cy - 2 * k), (cx, cy + 11 * k)], c)
    s.px(cx - 6, cy - 6, WHITE)
    s.px(cx - 7, cy - 5, WHITE)


def plus(s, cx, cy, r, c=WHITE, t=2, fx=True):
    s.rect(cx - t, cy - r, cx + t, cy + r, c, fx)
    s.rect(cx - r, cy - t, cx + r, cy + t, c, fx)


def sparkle(s, x, y, c=WHITE, r=2):
    s.px(x, y, c)
    for i in range(1, r + 1):
        for dx, dy in ((i, 0), (-i, 0), (0, i), (0, -i)):
            s.px(x + dx, y + dy, c)


def aura_rings(s, cx, cy, c):
    for r, w in ((13, 1), (10, 1)):
        s.arc(cx, cy, r, 200, 340, c, w)


def boot(s, cx=15, cy=16, c=(170, 90, 50)):
    s.poly([(cx - 4, cy - 12), (cx + 3, cy - 12), (cx + 3, cy + 3), (cx + 11, cy + 5), (cx + 11, cy + 10), (cx - 5, cy + 10)], c)
    s.rect(cx - 5, cy + 8, cx + 11, cy + 10, lerp(c, DARK, 0.45))
    s.rect(cx - 4, cy - 12, cx + 3, cy - 9, lerp(c, WHITE, 0.25))


def pellet(s, cx, cy, r=4, c=IRON):
    s.oval(cx, cy, r, r, c)
    s.px(cx - r // 2, cy - r // 2, WHITE)


def tornado(s, cx=16, top=5, bot=27, c=SMOKE1):
    rows = 6
    for i in range(rows):
        y = top + i * (bot - top) / rows
        w = 12 - i * 1.7
        s.oval(cx + math.sin(i * 1.1) * 2, y + 2, w, 2.2, c if i % 2 == 0 else lerp(c, DARK, 0.25))


def wave_slash(s, c=CYAN):
    s.arc(14, 20, 12, 250, 360, c, 3, False)
    s.arc(14, 20, 8, 260, 350, WHITE, 1, True)


def hammer(s):
    # v0.25.80 (owner: still crooked): the whole sledge sits INSIDE the tile, centred: the head is a rectangle exactly
    # square to the handle (built from the handle direction), darker striking faces at both ends, a steel highlight,
    # a wrapped grip at the bottom
    import math
    hx, hy = 1 / math.sqrt(2), -1 / math.sqrt(2)      # handle direction (bottom-left -> top-right)
    ax, ay = -hy, hx                                   # head axis, square to the handle
    cx, cy = 18.6, 12.6                                # head centre
    L, W = 7.2, 3.3                                    # half length / half width of the head
    def pt(u, v):
        return (cx + ax * u + hx * v, cy + ay * u + hy * v)
    s.line([(7, 27), pt(0, -W + 0.5)], WOOD, 3)
    s.line([(7, 27), (10, 24)], (110, 70, 40), 3)  # grip wrap
    s.poly([pt(-L, -W), pt(L, -W), pt(L, W), pt(-L, W)], IRON)
    s.poly([pt(-L, -W), pt(-L + 2.2, -W), pt(-L + 2.2, W), pt(-L, W)], DARK)  # back face
    s.poly([pt(L - 2.2, -W), pt(L, -W), pt(L, W), pt(L - 2.2, W)], DARK)      # striking face
    s.poly([pt(-L + 2.6, W - 1.4), pt(L - 2.6, W - 1.4), pt(L - 2.6, W - 0.4), pt(-L + 2.6, W - 0.4)], STEEL, True)


def cannonball(s, cx=15, cy=18, r=8):
    s.oval(cx, cy, r, r, DARK)
    s.oval(cx - 3, cy - 3, 2, 2, IRON, True)
    s.line([(cx + 4, cy - 7), (cx + 7, cy - 11)], WOOD, 2)
    star(s, cx + 8, cy - 12, 4, 1.5, 5, YEL, fx=True)


def wrench(s):
    s.line([(8, 25), (20, 12)], STEEL, 4)
    s.oval(22, 9, 5, 5, STEEL)
    s.rect(21, 4, 24, 9, (0, 0, 0))  # mouth (punched out later)
    s.oval(7, 26, 3, 3, STEEL)


def meat(s):
    s.oval(15, 15, 9, 7, (190, 80, 60))
    s.oval(13, 13, 5, 3, (230, 120, 90), True)
    s.line([(21, 20), (27, 26)], (245, 240, 225), 3)
    s.oval(28, 26, 2, 2, (245, 240, 225))
    s.oval(26, 28, 2, 2, (245, 240, 225))


def flask(s, c=GREEN):
    s.rect(13, 4, 19, 10, (220, 230, 240))
    s.rect(12, 3, 20, 5, WOOD)
    s.poly([(12, 10), (20, 10), (27, 25), (24, 28), (8, 28), (5, 25)], (220, 230, 240))
    s.poly([(9, 18), (23, 18), (26, 25), (24, 27), (8, 27), (6, 25)], c)
    s.px(10, 22, WHITE)
    s.px(15, 24, WHITE)


def syringe(s):
    s.line([(7, 25), (20, 12)], (220, 235, 245), 5)
    s.line([(9, 23), (18, 14)], PINK, 2, True)
    s.line([(20, 12), (26, 6)], STEEL, 1)
    s.line([(4, 22), (10, 28)], STEEL_D, 2)


def eye(s):
    s.poly([(3, 16), (10, 9), (22, 9), (29, 16), (22, 23), (10, 23)], WHITE)
    s.oval(16, 16, 6, 6, (60, 140, 70))
    s.oval(16, 16, 3, 3, DARK)
    s.px(14, 14, WHITE)


def wind(s, c=(200, 240, 255)):
    for y, x0, x1 in ((10, 4, 22), (16, 8, 27), (22, 4, 20)):
        s.line([(x0, y), (x1, y)], c, 2)
        s.arc(x1, y - 3, 3, 270, 450, c, 2, False)


def tempest(s):
    # Tabletop Tempest (v0.25.81, owner: "it is not a fire foot any more"): the cook upside down on his hands, legs
    # spread wide like a blade at the top, wind arcs whirling round, dust at the hands
    W = (225, 245, 255)
    s.arc(16, 13, 13, 200, 340, W, 2)            # wind sweep over the legs
    s.arc(16, 14, 11, 10, 60, lerp(W, (120, 170, 200), 0.3), 2)  # side swooshes
    s.arc(16, 14, 11, 120, 170, lerp(W, (120, 170, 200), 0.3), 2)
    s.rect(14, 18, 18, 24, (60, 90, 150))         # jacket (body upside down)
    s.rect(13, 24, 19, 27, SKIN)                  # head near the ground
    s.rect(14, 24, 18, 25, DARK)                  # hair
    s.line([(14, 21), (10, 28)], SKIN, 2)         # arms down to the floor
    s.line([(18, 21), (22, 28)], SKIN, 2)
    s.rect(14, 13, 18, 18, (50, 50, 60))          # hips / trousers
    s.line([(15, 14), (5, 9)], (50, 50, 60), 3)   # legs spread wide
    s.line([(17, 14), (27, 9)], (50, 50, 60), 3)
    s.rect(3, 7, 6, 10, (120, 60, 40))            # shoes
    s.rect(26, 7, 29, 10, (120, 60, 40))
    for x in (7, 25):
        s.rect(x, 28, x + 2, 29, (200, 185, 160), True)  # dust


def hexwall(s, c=CYAN, k=1.0, cx=16, cy=16):
    pts = [(cx + 12 * k * math.cos(math.radians(60 * i + 30)), cy + 12 * k * math.sin(math.radians(60 * i + 30))) for i in range(6)]
    s.poly(pts, c)
    pts2 = [(cx + 8 * k * math.cos(math.radians(60 * i + 30)), cy + 8 * k * math.sin(math.radians(60 * i + 30))) for i in range(6)]
    s.poly(pts2, lerp(c, WHITE, 0.45))


def dome(s, c=CYAN):
    s.arc(16, 24, 13, 180, 360, c, 3, False)
    s.arc(16, 24, 9, 200, 340, lerp(c, WHITE, 0.5), 1, True)
    s.rect(2, 24, 30, 26, lerp(c, DARK, 0.3))


def drop(s, cx=16, cy=17, k=1.0, c=OIL, hi=OIL_HI):
    s.poly([(cx, cy - 13 * k), (cx + 8 * k, cy + 1 * k), (cx, cy + 9 * k), (cx - 8 * k, cy + 1 * k)], c)
    s.oval(cx, cy + 2 * k, 8 * k, 7 * k, c)
    s.px(cx - 3, cy - 1, hi)
    s.px(cx - 4, cy, hi)


def arrow_up(s, cx, top, c=WHITE):
    s.poly([(cx, top), (cx + 5, top + 6), (cx + 2, top + 6), (cx + 2, top + 12), (cx - 2, top + 12), (cx - 2, top + 6), (cx - 5, top + 6)], c, True)


def cracks(s, cy=27, c=BROWN):
    s.rect(2, cy, 29, cy + 3, c)
    for x0, x1 in ((6, 3), (14, 17), (23, 27)):
        s.line([(x0, cy), (x1, cy - 4)], lerp(c, DARK, 0.4), 1, True)
    for x, y in ((5, cy - 6), (26, cy - 7), (11, cy - 9)):
        s.rect(x, y, x + 2, y + 2, lerp(c, WHITE, 0.15))


def balloon(s):
    s.oval(16, 14, 11, 10, PINK)
    s.oval(12, 10, 3, 2, WHITE, True)
    s.poly([(14, 24), (18, 24), (16, 27)], PINK)


def hand_open(s, cx=16, cy=17, c=SMOKE1):
    s.rect(cx - 6, cy - 2, cx + 6, cy + 8, c)
    for i, h in enumerate((7, 9, 9, 7)):
        x = cx - 6 + i * 3.4
        s.rect(x, cy - 2 - h, x + 2, cy, c)
    s.rect(cx - 10, cy - 1, cx - 6, cy + 3, c)


def split_pieces(s, base):
    # a fist split into floating pieces with dashed seams
    fist(s, 16, 17, 1.0)
    for y in (12, 18):
        for x in range(4, 30, 3):
            s.px(x, y, base)
            s.px(x + 1, y, base)


def scalpel(s):
    s.poly([(6, 26), (20, 12), (25, 8), (22, 14), (9, 28)], STEEL)
    s.line([(6, 26), (12, 20)], (60, 60, 70), 3)


def chef_hat_aura(s):
    s.oval(12, 9, 5, 5, WHITE)
    s.oval(20, 9, 5, 5, WHITE)
    s.oval(16, 7, 5, 5, WHITE)
    s.rect(10, 11, 22, 18, WHITE)
    s.rect(10, 16, 22, 18, (210, 210, 220))


def ring_burst(s, cx=16, cy=16, c=WHITE):
    for a in range(0, 360, 45):
        r0, r1 = 9, 14
        s.line([(cx + r0 * math.cos(math.radians(a)), cy + r0 * math.sin(math.radians(a))), (cx + r1 * math.cos(math.radians(a)), cy + r1 * math.sin(math.radians(a)))], c, 1, True)


def stretch_arm(s):
    s.rect(2, 14, 18, 19, SKIN)
    s.line([(2, 14), (18, 14)], SKIN_D, 1, True)
    fist(s, 23, 16, 0.8)
    speed_lines(s, 2, 9, 14, 9, 1)
    speed_lines(s, 2, 24, 14, 24, 1)


def gatling(s):
    for (x, y) in ((10, 9), (22, 11), (12, 22), (23, 23)):
        fist(s, x, y, 0.5)
    ring_burst(s, 16, 16, YEL)


def bounce_axe(s):
    # 0.1.368: the rubber leg stretched up into the sky, the bare foot chopping down onto a cracked line
    s.rect(13, 2, 18, 21, SKIN)
    s.line([(13, 2), (13, 21)], SKIN_D, 1, True)
    s.poly([(11, 20), (20, 20), (24, 25), (24, 28), (10, 28)], SKIN)
    s.rect(10, 26, 24, 28, SKIN_D)
    speed_lines(s, 21, 3, 21, 15, 1)
    speed_lines(s, 8, 3, 8, 13, 1)
    for x0, x1 in ((3, 9), (25, 30)):
        s.line([(x0, 29), ((x0 + x1) / 2, 27), (x1, 29)], YEL, 1, True)


def bounce_rifle(s):
    # 0.1.368: the arm twisted into a spiral drill, a fist spinning at its end with a wind ring round it
    s.rect(2, 14, 17, 19, SKIN)
    for x in range(3, 17, 4):
        s.line([(x, 14), (x + 3, 19)], SKIN_D, 1, True)
    fist(s, 23, 16, 0.8)
    s.arc(23, 16, 7, 200, 520, WHITE, 1)
    s.arc(23, 16, 9, 20, 160, PINK, 1)
    speed_lines(s, 2, 9, 12, 9, 1)
    speed_lines(s, 2, 24, 12, 24, 1)


def eye_star(s):
    eye(s)
    sparkle(s, 26, 6, YEL, 2)


# ---------- skills -> recipe ----------
def R(tile, draw):
    return (tile, draw)


SKILLS = {
    # Common
    'FirstAid': R('Common', lambda s: (heart(s, 16, 17, 1.0), plus(s, 23, 8, 4, WHITE, 1))),
    'Bash': R('Common', lambda s: (fist(s, 17, 17, 1.25), star(s, 7, 7, 6, 2.5, 5, YEL, fx=True))),
    # Brawler
    'JabRush': R('Brawler', lambda s: (fist(s, 20, 11, 0.6), fist(s, 13, 21, 0.75), speed_lines(s, 3, 10, 11, 10, 3, WHITE, 3), speed_lines(s, 2, 22, 7, 22, 2))),
    'RisingUppercut': R('Brawler', lambda s: (fist(s, 16, 15, 1.0), arrow_up(s, 16, 2, YEL), speed_lines(s, 9, 31, 9, 22, 2, WHITE, 3), speed_lines(s, 23, 31, 23, 22, 2, WHITE, 3))),
    'GroundPound': R('Brawler', lambda s: (fist(s, 16, 11, 0.9), cracks(s, 26), star(s, 16, 24, 7, 3, 6, YEL, fx=True))),
    'IronFist': R('Brawler', lambda s: (flame(s, 16, 17, 10, 1.2), fist(s, 16, 19, 0.85, glove=(175, 185, 205)), sparkle(s, 9, 15, WHITE, 1))),
    # Swordsman
    # remake 0.1.56 Dual Katana arts
    'TwinRush': R('DualBlade', lambda s: (sword(s, 5, 27, 19, 13), sword(s, 27, 27, 13, 13), speed_lines(s, 18, 4, 29, 4, 3, CYAN), sparkle(s, 16, 8, WHITE, 1))),
    'CrossWind': R('DualBlade', lambda s: (s.line([(5, 5), (27, 27)], CYAN, 2, True), s.line([(27, 5), (5, 27)], CYAN, 2, True), s.arc(16, 16, 11, 200, 340, WHITE, 1, True), s.arc(16, 16, 11, 20, 160, WHITE, 1, True))),
    'WhirlingPair': R('DualBlade', lambda s: (tornado(s, 16, 5, 27, (180, 245, 230)), sword(s, 4, 22, 14, 14), sword(s, 28, 22, 18, 14))),
    'ShadowStep': R('DualBlade', lambda s: (speed_lines(s, 3, 10, 14, 10, 4, (120, 200, 190)), sword(s, 14, 26, 28, 8), sword(s, 18, 28, 30, 14))),
    'PhantomRush': R('TriBlade', lambda s: (sword(s, 16, 29, 16, 5), sword(s, 5, 27, 19, 13), sword(s, 27, 27, 13, 13), speed_lines(s, 18, 4, 29, 4, 3, (220, 200, 255)), sparkle(s, 16, 8, WHITE, 1))),
    'TriWave': R('TriBlade', lambda s: (s.arc(16, 20, 13, 200, 340, (220, 200, 255), 2, True), s.arc(16, 24, 9, 200, 340, CYAN, 2, True), s.arc(16, 28, 5, 200, 340, WHITE, 1, True), sword(s, 16, 30, 16, 14))),
    'EdgeStorm': R('TriBlade', lambda s: (tornado(s, 16, 5, 27, (220, 200, 255)), sword(s, 4, 22, 14, 14), sword(s, 28, 22, 18, 14), sword(s, 16, 29, 16, 19))),
    'PhantomLunge': R('TriBlade', lambda s: (speed_lines(s, 3, 10, 14, 10, 4, (190, 160, 255)), sword(s, 14, 26, 28, 8), sword(s, 18, 28, 30, 14), sword(s, 10, 24, 24, 6))),
    'OniSlash': R('Swordsman', lambda s: (sword(s, 6, 26, 26, 6), sword(s, 26, 26, 6, 6), s.line([(3, 29), (29, 3)], RED, 1, True), s.line([(29, 29), (3, 3)], RED, 1, True))),
    'TornadoCut': R('Swordsman', lambda s: (tornado(s, 16, 5, 27, (200, 230, 255)), sword(s, 8, 26, 22, 12))),
    'FlyingSlash': R('Swordsman', lambda s: (wave_slash(s), sword(s, 4, 29, 13, 20))),
    'IronBody': R('Swordsman', lambda s: (shield(s, 16, 16, STEEL), sparkle(s, 25, 6, WHITE, 2))),
    # Sniper
    'LeadPellet': R('Sniper', lambda s: (pellet(s, 22, 14, 5, IRON), speed_lines(s, 3, 14, 15, 14, 4, WHITE, 3))),
    'BlazeShot': R('Sniper', lambda s: (flame(s, 20, 16, 7, 1.2), pellet(s, 20, 18, 3, DARK), speed_lines(s, 2, 18, 11, 18, 3, FIRE1, 3))),
    'SmokePellet': R('Sniper', lambda s: (smoke(s, 16, 18, 1.1), pellet(s, 8, 8, 3, IRON))),
    'EagleEye': R('Sniper', lambda s: eye_star(s)),
    # Sea Cook
    'HookKick': R('Cook', lambda s: (boot(s, 13, 15), s.arc(16, 16, 13, 300, 420, WHITE, 2, True))),
    'BanquetKick': R('Cook', lambda s: (tornado(s, 16, 6, 28, (255, 240, 200)), boot(s, 14, 15))),
    'HeatedLeg': R('Cook', tempest),  # v0.25.81 Tabletop Tempest: handstand spin, legs swept round + wind
    'HeartyMeal': R('Cook', lambda s: (meat(s), sparkle(s, 6, 6, YEL, 2), sparkle(s, 26, 5, WHITE, 1))),
    # Navigator
    'ThunderCall': R('Navigator', lambda s: (smoke(s, 16, 8, 0.9, (200, 205, 220), (130, 135, 160)), bolt(s, 16, 20, 0.75))),
    'CycloneCall': R('Navigator', lambda s: (tornado(s, 16, 4, 28, (200, 240, 255)), sparkle(s, 25, 22, WHITE, 1))),
    # v0.25.51: the base Navigator fights with a folding baton (storms above = Storm Caller job 2 later)
    'BatonFlurry': R('Navigator', lambda s: (s.line([(6, 26), (24, 8)], (120, 110, 200), 3, True), s.line([(20, 12), (24, 8)], (235, 225, 255), 2, True), speed_lines(s, 14, 22, 28, 22, 3, WHITE, 3), sparkle(s, 26, 6, WHITE, 2))),
    'TrickVault': R('Navigator', lambda s: (s.line([(9, 29), (15, 9)], (120, 110, 200), 3, True), s.arc(14, 18, 11, 200, 330, WHITE, 2, True), boot(s, 22, 20), sparkle(s, 6, 8, WHITE, 1))),
    'MirageVeil': R('Navigator', lambda s: (s.oval(16, 16, 11, 11, (120, 200, 255)), s.oval(13, 16, 9, 9, (190, 230, 255)), s.oval(10, 16, 6, 6, (240, 250, 255)))),
    'Tailwind': R('Navigator', lambda s: (s.poly([(8, 5), (8, 24), (24, 24)], (245, 240, 225)), s.line([(8, 4), (8, 28)], WOOD, 2), wind(s, (210, 245, 255)))),
    # Doctor
    'Heal': R('Doctor', lambda s: (plus(s, 16, 16, 11, WHITE, 4, False), plus(s, 16, 16, 9, (255, 110, 140), 2, True))),
    'Scalpel': R('Doctor', lambda s: (scalpel(s), speed_lines(s, 16, 26, 27, 15, 2, WHITE, 3))),
    'Adrenaline': R('Doctor', lambda s: (syringe(s), bolt(s, 24, 22, 0.35, YEL))),
    'BurstTonic': R('Doctor', lambda s: (flask(s, (180, 255, 120)), star(s, 22, 9, 6, 2.5, 6, YEL, fx=True))),
    # Shipwright
    'HammerSmash': R('Shipwright', lambda s: (hammer(s), star(s, 9, 25, 5, 2, 5, YEL, fx=True))),
    'CannonDrop': R('Shipwright', lambda s: (cannonball(s, 15, 17, 8), speed_lines(s, 15, 2, 15, 7, 3, WHITE, 4))),
    'FieldRepair': R('Shipwright', lambda s: (wrench(s), plus(s, 24, 22, 4, GREEN, 1))),
    'SteelFrame': R('Shipwright', lambda s: (shield(s, 16, 16, (170, 140, 100)), s.line([(6, 9), (26, 9)], IRON, 2), s.line([(16, 4), (16, 26)], IRON, 2))),
    # Bounce
    'F_StretchPistol': R('Bounce', stretch_arm),
    'F_BounceGatling': R('Bounce', gatling),
    'F_RecoilCannon': R('Bounce', lambda s: (hand_open(s, 11, 12, SKIN), hand_open(s, 11, 22, SKIN), s.arc(20, 17, 8, 300, 420, WHITE, 2, True), speed_lines(s, 18, 17, 30, 17, 3, WHITE, 3))),
    'F_BalloonBody': R('Bounce', lambda s: balloon(s)),
    'F_BounceAxe': R('Bounce', bounce_axe),
    'F_BounceRifle': R('Bounce', bounce_rifle),
    'F_GearUp': R('Bounce', lambda s: (s.oval(16, 16, 11, 11, (255, 120, 150)), fist(s, 16, 17, 0.8), smoke(s, 26, 6, 0.4, (255, 220, 230), (255, 180, 200)), smoke(s, 6, 6, 0.4, (255, 220, 230), (255, 180, 200)))),
    # Blaze
    'F_FireFist': R('Blaze', lambda s: (flame(s, 18, 16, 10, 1.0), fist(s, 19, 18, 0.7, glove=FIRE2), speed_lines(s, 2, 18, 8, 18, 3, FIRE1, 3))),
    'F_FlamePillar': R('Blaze', lambda s: (s.rect(10, 3, 22, 27, FIRE3), s.rect(13, 3, 19, 27, FIRE2), s.rect(15, 6, 17, 26, FIRE1, True), cracks(s, 27, (90, 50, 40)))),
    'F_FireDash': R('Blaze', lambda s: (flame(s, 22, 16, 7, 0.9), speed_lines(s, 2, 16, 15, 16, 5, FIRE2, 2))),
    'F_Inferno': R('Blaze', lambda s: boom(s, 16, 16, 1.0)),
    'F_Emberflies': R('Blaze', lambda s: (s.oval(8, 9, 2, 2, (120, 255, 120)), s.oval(23, 7, 2, 2, (120, 255, 120)), s.oval(15, 14, 2, 2, (150, 255, 140)), flame(s, 16, 23, 7, 0.9), sparkle(s, 27, 17, YEL, 1))),
    # Haze
    'F_SmokeFist': R('Haze', lambda s: (smoke(s, 18, 16, 0.9), fist(s, 19, 17, 0.7, glove=SMOKE1), speed_lines(s, 2, 18, 8, 18, 3, SMOKE1, 3))),
    'F_SmokeGrip': R('Haze', lambda s: (smoke(s, 9, 22, 0.7), hand_open(s, 19, 14, SMOKE1))),
    'F_SmokeScreen': R('Haze', lambda s: (smoke(s, 16, 12, 1.0), smoke(s, 16, 22, 1.0))),
    'F_SmokeBody': R('Haze', lambda s: (smoke(s, 16, 20, 1.0), s.oval(16, 9, 5, 5, SMOKE2), s.oval(16, 9, 3, 3, SMOKE1, True))),
    'F_WhiteOut': R('Haze', lambda s: (tornado(s, 16, 4, 28, SMOKE1), sparkle(s, 6, 8, WHITE, 2))),
    # Ward
    'F_BarrierBash': R('Ward', lambda s: (s.oval(18, 15, 9, 9, lerp(CYAN, WHITE, 0.3)), s.oval(18, 15, 7, 7, CYAN), fist(s, 18, 15, 0.6), s.line([(11, 6), (25, 24)], WHITE, 1, True), speed_lines(s, 2, 8, 7, 8, 2))),
    'F_BarrierWall': R('Ward', lambda s: (s.rect(5, 4, 27, 28, CYAN), s.rect(8, 7, 24, 25, lerp(CYAN, WHITE, 0.5)), s.line([(16, 4), (16, 28)], WHITE, 1, True), s.line([(5, 16), (27, 16)], WHITE, 1, True))),
    # v0.25.80: Glass Stairway = glass steps climbing to the top right with a shine on each
    'F_GlassStairs': R('Ward', lambda s: [(s.rect(3 + i * 5, 25 - i * 4, 9 + i * 5, 28 - i * 4, CYAN), s.line([(3 + i * 5, 25 - i * 4), (9 + i * 5, 25 - i * 4)], WHITE, 1, True)) for i in range(5)]),
    'F_BarrierDome': R('Ward', lambda s: (dome(s, CYAN), sparkle(s, 16, 16, WHITE, 2))),
    # Split
    'F_SplitCannon': R('Split', lambda s: (fist(s, 21, 15, 0.8), s.rect(2, 13, 10, 17, SKIN), s.line([(11, 13), (11, 17)], PURP, 1, True), speed_lines(s, 2, 22, 11, 22, 2, WHITE, 3))),
    'F_ChopRush': R('Split', lambda s: (hand_open(s, 14, 18, SKIN), s.line([(19, 13), (27, 5)], STEEL, 2), s.line([(17, 15), (19, 13)], WOOD, 2), s.line([(7, 24), (12, 24)], PURP, 1, True), speed_lines(s, 2, 26, 8, 26, 2, WHITE, 3))),  # v0.25.81 Phantom Hand: a flying hand with a knife
    'F_SplitEscape': R('Split', lambda s: (s.rect(10, 3, 22, 10, SKIN), s.rect(9, 12, 23, 20, (90, 90, 140)), s.rect(10, 22, 22, 29, (60, 60, 100)), speed_lines(s, 26, 6, 30, 6, 1), speed_lines(s, 2, 24, 6, 24, 1))),
    'F_SplitRunner': R('Split', lambda s: (s.arc(16, 18, 9, 0, 360, (60, 60, 100), 3, False), s.rect(13, 14, 19, 22, (90, 90, 140)), speed_lines(s, 2, 18, 6, 18, 3, WHITE, 3))),
    'F_SplitFestival': R('Split', lambda s: (fist(s, 8, 8, 0.45), fist(s, 24, 9, 0.45), fist(s, 9, 24, 0.45), fist(s, 24, 24, 0.45), star(s, 16, 16, 6, 2.5, 6, PURP, fx=True))),
    # Slick
    'F_SlickSlide': R('Slick', lambda s: (drop(s, 20, 16, 0.75, OIL, OIL_HI), speed_lines(s, 2, 16, 12, 16, 4, OIL_HI, 3))),
    'F_SlipAway': R('Slick', lambda s: (drop(s, 16, 18, 0.9, OIL, OIL_HI), sparkle(s, 25, 6, YEL, 2))),
    'F_SlickSpin': R('Slick', lambda s: (s.arc(16, 16, 11, 0, 300, OIL_HI, 3, False), s.arc(16, 16, 6, 60, 360, OIL, 2, False), drop(s, 16, 17, 0.35))),
    'F_OilSlick': R('Slick', lambda s: (s.oval(16, 24, 13, 4, OIL), s.oval(13, 23, 6, 2, OIL_HI, True), drop(s, 16, 11, 0.55))),
    # U8 secret finishers (0.1.187, Config/Finishers): one per Trusted island, drawn from the island's story, any weapon
    'Fin_SunriseBreaker': R('Finisher', lambda s: (star(s, 16, 27, 15, 9, 12, FIRE2), s.oval(16, 27, 9, 9, YEL), s.rect(3, 27, 29, 29, (120, 70, 40)), fist(s, 16, 9, 0.65), speed_lines(s, 10, 17, 10, 20, 1), speed_lines(s, 22, 17, 22, 20, 1))),
    'Fin_TidewallRush': R('Finisher', lambda s: (s.poly([(9, 28), (9, 20), (13, 12), (20, 7), (27, 9), (30, 15), (25, 13), (21, 15), (19, 21), (22, 28)], BLUE), s.line([(10, 19), (14, 12), (20, 8), (26, 10)], WHITE, 1, True), sparkle(s, 26, 22, WHITE, 1), speed_lines(s, 2, 14, 7, 14, 3, CYAN, 4))),
    'Fin_GrandFinale': R('Finisher', lambda s: (star(s, 16, 17, 12, 5, 5, GOLD), star(s, 16, 17, 5, 2.5, 5, YEL, fx=True), s.rect(4, 5, 5, 6, RED, True), s.rect(26, 4, 27, 5, CYAN, True), s.rect(5, 26, 6, 27, GREEN, True), s.rect(27, 25, 28, 26, PINK, True), s.rect(9, 3, 10, 4, PINK, True), sparkle(s, 24, 10, WHITE, 1))),
    'Fin_HoneytrapSweep': R('Finisher', lambda s: (s.arc(16, 18, 12, 120, 420, GOLD, 3, False), drop(s, 16, 16, 0.7, (240, 170, 30), YEL), s.oval(6, 27, 2, 1, GOLD_D), s.oval(26, 27, 2, 1, GOLD_D), speed_lines(s, 2, 6, 7, 6, 1, WHITE))),
    'Fin_KitchenWhirl': R('Finisher', lambda s: (tornado(s, 13, 6, 28, (255, 240, 200)), s.rect(18, 4, 28, 13, STEEL), s.oval(25, 7, 1, 1, STEEL_D), s.line([(19, 14), (13, 20)], WOOD, 2))),
    'Fin_RindSplitter': R('Finisher', lambda s: (s.oval(11, 19, 7, 8, (255, 150, 40)), s.oval(21, 15, 7, 8, (255, 150, 40)), s.oval(12, 19, 4, 5, (255, 200, 110)), s.oval(20, 15, 4, 5, (255, 200, 110)), s.poly([(19, 7), (25, 3), (23, 8)], GREEN), s.line([(4, 29), (28, 3)], WHITE, 1, True), speed_lines(s, 2, 9, 9, 9, 2, WHITE, 3))),
    'Fin_LastChapter': R('Finisher', lambda s: (s.rect(6, 6, 23, 27, (140, 40, 50)), s.rect(23, 8, 26, 26, (245, 235, 210)), s.rect(6, 6, 9, 27, (100, 25, 35)), s.rect(12, 11, 20, 13, GOLD, True), s.rect(12, 16, 18, 17, GOLD_D, True), star(s, 25, 25, 6, 2.5, 5, YEL, fx=True))),
    'Fin_DrillSergeant': R('Finisher', lambda s: [s.poly([(6, 8 + i * 7), (16, 3 + i * 7), (26, 8 + i * 7), (26, 12 + i * 7), (16, 7 + i * 7), (6, 12 + i * 7)], GOLD) for i in range(3)] + [sparkle(s, 26, 27, YEL, 2), sparkle(s, 5, 27, WHITE, 1)]),
    'Fin_BackAlleyShove': R('Finisher', lambda s: (smoke(s, 9, 22, 0.75, (110, 105, 130), (70, 66, 90)), hand_open(s, 20, 14, SKIN), speed_lines(s, 2, 8, 10, 8, 2, WHITE, 3), sparkle(s, 28, 26, YEL, 1))),
    'Fin_Chainbreaker': R('Finisher', lambda s: (s.arc(7, 16, 4, 0, 360, IRON, 3, False), s.arc(25, 16, 4, 0, 360, IRON, 3, False), s.line([(10, 13), (12, 11)], IRON, 2), s.line([(22, 19), (20, 21)], IRON, 2), star(s, 16, 16, 7, 3, 8, YEL, fx=True), s.arc(16, 16, 13, 200, 340, WHITE, 1, True), s.arc(16, 16, 13, 20, 160, WHITE, 1, True))),
    'Fin_InkEclipse': R('Finisher', lambda s: (s.oval(16, 16, 11, 11, (210, 190, 255)), s.oval(17, 15, 9, 9, (24, 20, 40)), drop(s, 6, 8, 0.3, DARK, (110, 100, 150)), drop(s, 26, 7, 0.3, DARK, (110, 100, 150)), drop(s, 5, 25, 0.3, DARK, (110, 100, 150)), drop(s, 27, 26, 0.3, DARK, (110, 100, 150)), sparkle(s, 10, 11, WHITE, 1))),
}


def shade_and_outline(spr, tile):
    """bevel (lit from the top-left) + 1 px dark outline around the main layer, then the fx layer on top"""
    src = spr.im.load()
    out = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    o = out.load()
    alpha = [[src[x, y][3] > 0 for y in range(N)] for x in range(N)]
    ol = lerp(tile, (10, 8, 20), 0.75)
    for x in range(N):
        for y in range(N):
            if alpha[x][y]:
                r, g, b, _ = src[x, y]
                c = (r, g, b)
                up = y == 0 or not alpha[x][y - 1]
                left = x == 0 or not alpha[x - 1][y]
                down = y == N - 1 or not alpha[x][y + 1]
                right = x == N - 1 or not alpha[x + 1][y]
                if up or left:
                    c = lerp(c, (255, 255, 255), 0.32)
                elif down or right:
                    c = lerp(c, (0, 0, 0), 0.28)
                o[x, y] = c + (255,)
            else:
                near = any(0 <= x + dx < N and 0 <= y + dy < N and alpha[x + dx][y + dy] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                if near:
                    o[x, y] = ol + (255,)
    # drop shadow (1 px down-right) under the outline, on the tile
    shadow = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    sp = shadow.load()
    op = out.load()
    for x in range(N - 1):
        for y in range(N - 1):
            if op[x, y][3] and not op[x + 1, y + 1][3]:
                sp[x + 1, y + 1] = (0, 0, 0, 90)
    return shadow, out


def tile_bg(tile):
    bg = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    p = bg.load()
    top = lerp(tile, (255, 255, 255), 0.18)
    bot = lerp(tile, (0, 0, 0), 0.45)
    bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
    for y in range(N):
        for x in range(N):
            # rounded corners (2 px)
            if (x < 2 and y < 2 and x + y < 2) or (x > N - 3 and y < 2 and (N - 1 - x) + y < 2) or (x < 2 and y > N - 3 and x + (N - 1 - y) < 2) or (x > N - 3 and y > N - 3 and (N - 1 - x) + (N - 1 - y) < 2):
                continue
            k = y / (N - 1)
            # radial glow in the middle
            d = math.hypot(x - 15.5, y - 14) / 18
            k = min(1, max(0, k * 0.8 + d * 0.35 - 0.1))
            k2 = (bayer[y % 4][x % 4] / 16 - 0.5) * 0.18
            c = lerp(top, bot, min(1, max(0, k + k2)))
            if x == 0 or y == 0 or x == N - 1 or y == N - 1:
                c = lerp(tile, (10, 8, 20), 0.7)
            elif x == 1 or y == 1:
                c = lerp(tile, (255, 255, 255), 0.45)
            elif x == N - 2 or y == N - 2:
                c = lerp(tile, (0, 0, 0), 0.55)
            p[x, y] = c + (255,)
    return bg


def render(skill_id):
    tile_name, draw = SKILLS[skill_id]
    tile = TILE[tile_name]
    spr = Spr()
    draw(spr)
    shadow, body = shade_and_outline(spr, tile)
    img = tile_bg(tile)
    img = Image.alpha_composite(img, shadow)
    img = Image.alpha_composite(img, body)
    img = Image.alpha_composite(img, spr.fx)
    # keep the frame border on top
    frame = tile_bg(tile).load()
    p = img.load()
    for i in range(N):
        for (x, y) in ((i, 0), (i, N - 1), (0, i), (N - 1, i)):
            p[x, y] = frame[x, y]
    return img.resize((N * SCALE, N * SCALE), Image.NEAREST)


def main():
    os.makedirs(OUT, exist_ok=True)
    ids = list(SKILLS)
    if '--only' in sys.argv:  # 0.1.187: --only Fin_A,Fin_B (or a prefix like Fin_) renders just those
        want = sys.argv[sys.argv.index('--only') + 1].split(',')
        ids = [i for i in ids if any(i == w or (w.endswith('_') and i.startswith(w)) for w in want)]
    for sid in ids:
        render(sid).save(os.path.join(OUT, sid + '.png'))
    # contact sheet for review
    cols = 9
    cell = 140
    rows = math.ceil(len(ids) / cols)
    sheet = Image.new('RGB', (cols * cell, rows * cell), (24, 24, 34))
    d = ImageDraw.Draw(sheet)
    for i, sid in enumerate(ids):
        im = render(sid).resize((112, 112), Image.NEAREST)
        x, y = (i % cols) * cell + 14, (i // cols) * cell + 6
        sheet.paste(im, (x, y), im)
        d.text((x, y + 116), sid.replace('F_', '')[:16], fill=(220, 220, 230))
    sheet.save(os.path.join(ROOT, 'assets', 'skillicons_sheet.png' if '--only' not in sys.argv else 'skillicons_only_sheet.png'))
    print('wrote', len(ids), 'skill icons')


if __name__ == '__main__':
    main()
