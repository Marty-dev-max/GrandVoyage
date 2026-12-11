"""Secret duel boss "Peerless Hawk" (0.1.417-remake, owner: "บอสลับ Mihawk ... หน้าตาต้องเหมือน"): a high-detail voxel
swordsman built as SEPARATE pieces per R15 limb (face, hair, hat + plume, shirt, coat, pendant, belt, pants, boots,
sleeves, hands), modelled in the R15 rest pose (feet at y = 0, studs, Roblox axes: X right, Y up, -Z = the face side).
Exported as a boss model KIT (the format of tools/blender/voxel_bosses.py, read by Shared/Modules/BossKit via
Config/BossModels): one MeshPart per piece named K_<R15 limb>__<Layer> (face / body / hands = Skin), plus the marker
cubes GV_O / GV_X / GV_Y; Blender x = -stud x (the kit convention, so the glTF -> Roblox import is a plain turn the
markers undo, never a mirror). The game welds each piece onto its limb so every R15 animation drives it. His greatsword
is the game's own Yoru (BladeModel form Cross, item Blade_Nightfall) scaled up, not a piece here; the "Sword" piece
below is only for the concept renders (--sword).

  python tools/blender/voxel_hawk.py -- --out assets/models3d [--preview DIR] [--sword] [--pose crossed]
Outputs Boss_PeerlessHawk.glb (kit) + DIR/hawk_<view>.png.
"""
import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import gvkit as K  # noqa: E402
import voxel as VX  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = os.path.abspath(arg("--out", "assets/models3d"))
PREVIEW = arg("--preview", "")
SWORD = "--sword" in argv
POSE = arg("--pose", "")
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
NAME = "Boss_PeerlessHawk"

V = 1 / 16  # stud per voxel
X0, X1 = -2.75, 2.75
Z0, Z1 = -1.75, 1.85
Y1 = 7.5
NX, NY, NZ = int(round((X1 - X0) / V)), int(round((Z1 - Z0) / V)), int(round(Y1 / V))

def hexc(h):
    return np.array(K.rgb(h), dtype=np.float32)


# ---------------------------------------------------------------- palette (refs: anime + manga colour pages)
SKIN, SKIN_D, SKIN_L = hexc("E3B08A"), hexc("C48C66"), hexc("F0C6A2")
HAIR, HAIR_L = hexc("16141A"), hexc("2C2A34")
EYE, EYE_D, PUPIL, LID = hexc("FFD21E"), hexc("E09A10"), hexc("120E0C"), hexc("1E1614")
HAT, HAT_L, BAND = hexc("17161B"), hexc("26252C"), hexc("33303A")
PLUME, PLUME_D = hexc("F6F4EE"), hexc("C9C6C0")
SHIRT, SHIRT_D, SWIRL, SWIRL_L = hexc("9A1E34"), hexc("6A1222"), hexc("D8546C"), hexc("F28C9C")
COAT, COAT_L, LINING, LINING_D = hexc("141318"), hexc("26242C"), hexc("B8233F"), hexc("7E1428")
GOLD, GOLD_D, GOLD_L = hexc("D8AE3E"), hexc("9C7420"), hexc("F4D878")
CHAIN = hexc("B08C30")
BELT, BELT_D = hexc("7A5636"), hexc("54381F")
PANTS, PANTS_D, PANTS_L = hexc("CBC2DC"), hexc("A398BC"), hexc("E2DCEC")
BOOT, BOOT_L, SOLE, STRAP = hexc("1A181E"), hexc("2C2A32"), hexc("0E0D10"), hexc("6A5434")
BLADE, BLADE_E, GUARD, GUARD_D, WRAP, WRAP_D, JEWEL = (hexc("16181E"), hexc("2E7C86"), hexc("E2CF8E"), hexc("B09A5A"),
                                                       hexc("E8E2CC"), hexc("3A3A44"), hexc("2E5BD8"))


class Hawk(VX.Grid):
    """voxel.Grid with primitives in STUD space (Roblox axes)"""

    def __init__(self):
        super().__init__(NX, NY, NZ)
        self.X = self.P[..., 0] * V + X0
        self.Z = self.P[..., 1] * V + Z0  # grid +Y = Roblox +Z (the back)
        self.Y = self.P[..., 2] * V
        self.S = np.stack([self.X, self.Y, self.Z], -1)
        self.part_names = []
        self.part = -1
        self.tag[:] = -1

    # --- sdf in studs (negative = inside)
    def box(self, c, half, ry=0.0, rx=0.0, rz=0.0, r=0.0):
        q = self.S - np.array(c, np.float32)
        m = Matrix(Euler((rx, ry, rz), "XYZ").to_matrix()).inverted()
        R = np.array(m, np.float32)
        q = q @ R.T
        d = np.abs(q) - (np.array(half, np.float32) - r)
        return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - r

    def ell(self, c, radii):
        q = (self.S - np.array(c, np.float32)) / np.array(radii, np.float32)
        return (np.linalg.norm(q, axis=-1) - 1) * min(radii)

    def ball(self, c, r):
        return np.linalg.norm(self.S - np.array(c, np.float32), axis=-1) - r

    def tube(self, pts, radii):
        pts = np.array(pts, np.float32)
        if np.ndim(radii) == 0:
            radii = [radii] * len(pts)
        best = np.full(self.shape, 1e9, np.float32)
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            ab = b - a
            h = np.clip(((self.S - a) @ ab) / float(ab @ ab), 0, 1)
            d = np.linalg.norm(self.S - (a + h[..., None] * ab), axis=-1) - (radii[i] + (radii[i + 1] - radii[i]) * h)
            best = np.minimum(best, d)
        return best

    def ycyl(self, cx, cz, y0, y1, rx, rz=None):
        """upright elliptic cylinder"""
        rz = rx if rz is None else rz
        q = np.sqrt(((self.X - cx) / rx) ** 2 + ((self.Z - cz) / rz) ** 2) - 1
        dy = np.maximum(y0 - self.Y, self.Y - y1)
        return np.maximum(q * min(rx, rz), dy)

    def piece(self, name):
        if name not in self.part_names:
            self.part_names.append(name)
        self.part = self.part_names.index(name)

    def put(self, d, color):
        m = d <= 0
        self.fill |= m
        self.tag[m] = self.part
        self.col[m] = color if np.ndim(color) == 1 else color[m]

    def paint(self, d, color, piece=None):
        """recolor filled voxels inside d (optionally only one piece's)"""
        m = (d <= 0) & self.fill
        if piece is not None:
            m &= self.tag == self.part_names.index(piece)
        self.col[m] = color if np.ndim(color) == 1 else color[m]

    def mix(self, a, b, t):
        t = np.clip(t, 0, 1)[..., None]
        return a * (1 - t) + b * t

    def noisy(self, c, amt=0.05):
        return np.clip(c[None, None, None, :] * self.noise(amt)[..., None], 0, 1)


# ---------------------------------------------------------------- the boss
def build():
    g = Hawk()
    X, Y, Z = g.X, g.Y, g.Z

    # ===== Head: long lean face, sharp jaw (head 1.5 x 1.66 x 1.5, smaller than the chunky player cube) =====
    HC = (0, 5.47, 0)
    g.piece("Head_Face")
    skin = g.noisy(SKIN, 0.012)
    jaw = g.box((0, 5.64, 0.04), (0.72, 0.6, 0.72), r=0.14)  # skull
    taper = 0.38 + 0.3 * np.clip((Y - 4.72) / 0.6, 0, 1)  # the jaw narrows to a sharp chin
    chin = np.maximum(g.box((0, 5.0, -0.1), (0.7, 0.32, 0.62), r=0.08), np.abs(X) - taper)
    g.put(np.minimum(jaw, chin), skin)
    g.put(g.ycyl(0, 0.05, 4.55, 4.9, 0.3), skin)  # neck
    for s in (-1, 1):  # ears
        g.put(g.box((s * 0.76, 5.45, 0.08), (0.08, 0.2, 0.14), r=0.03), g.noisy(SKIN_D, 0.03))
    g.put(g.box((0, 5.38, -0.78), (0.07, 0.16, 0.08)), skin)  # nose bridge
    g.put(g.box((0, 5.25, -0.82), (0.09, 0.06, 0.07)), g.noisy(SKIN_D, 0.02))  # nose tip
    # cheekbone + jaw shading (lean face), brow ridge
    g.paint(g.box((0, 5.15, -0.7), (0.56, 0.06, 0.1)) , SKIN_D)
    for s in (-1, 1):
        g.paint(g.box((s * 0.5, 5.28, -0.72), (0.12, 0.14, 0.1)), SKIN_D)
        g.paint(g.box((s * 0.66, 5.1, -0.4), (0.08, 0.26, 0.4)), SKIN_D)
    # eyes: narrow, sharp, slanted, golden hawk irises with a dark pupil, heavy lid line + low angry brows
    FRONT = -0.7
    for s in (-1, 1):
        ex = s * 0.32
        g.paint(g.box((ex, 5.475, FRONT), (0.17, 0.095, 0.08)), EYE)
        g.paint(g.box((ex - s * 0.02, 5.48, FRONT), (0.07, 0.07, 0.09)), EYE_D)
        g.paint(g.box((ex - s * 0.02, 5.47, FRONT), (0.035, 0.055, 0.1)), PUPIL)
        g.paint(g.box((ex, 5.585, FRONT), (0.23, 0.022, 0.09), rz=s * -0.14), LID)  # upper lid, outer corner up
        g.paint(g.box((ex + s * 0.21, 5.52, FRONT), (0.05, 0.03, 0.09)), LID)  # sharp outer tip
        g.paint(g.box((ex, 5.405, FRONT), (0.16, 0.018, 0.09)), SKIN_D)  # lower lid shadow
        g.put(g.box((ex + s * 0.02, 5.7, FRONT - 0.03), (0.25, 0.05, 0.05), rz=s * 0.36), HAIR)  # brow, slanting down to the nose
    # thin curled moustache (two strands from under the nose, out, then curling UP at the tips)
    for s in (-1, 1):
        g.put(g.tube([(0.03 * s, 5.21, -0.8), (s * 0.16, 5.2, -0.79), (s * 0.27, 5.2, -0.76), (s * 0.34, 5.24, -0.73),
                      (s * 0.36, 5.3, -0.72)], 0.03), HAIR)
    g.paint(g.box((0, 5.08, FRONT), (0.15, 0.02, 0.09)), hexc("6A3428"))  # thin stern mouth
    for s in (-1, 1):
        g.paint(g.box((s * 0.16, 5.06, FRONT), (0.03, 0.02, 0.09)), hexc("6A3428"))  # corners turned down
    g.paint(g.box((0, 5.3, FRONT), (0.12, 0.03, 0.09)), SKIN_D)  # under-nose shadow
    # chin strap down the jaw sides + soul patch + POINTED goatee jutting down / forward
    for s in (-1, 1):
        g.put(g.tube([(s * 0.7, 5.55, -0.1), (s * 0.66, 5.05, -0.35), (s * 0.45, 4.78, -0.55), (s * 0.18, 4.7, -0.7)], 0.04), HAIR)
    g.put(g.box((0, 4.98, -0.75), (0.05, 0.05, 0.04)), HAIR)
    g.put(g.tube([(0, 4.86, -0.66), (0, 4.66, -0.76), (0, 4.46, -0.88), (0, 4.32, -0.98)], [0.14, 0.1, 0.05, 0.02]), HAIR)

    # ===== Hair: short black, swept back, sideburns, a few strands under the brim =====
    g.piece("Head_Hair")
    hair = g.mix(np.broadcast_to(HAIR, g.shape + (3,)), np.broadcast_to(HAIR_L, g.shape + (3,)),
                 (np.sin(X * 22 + Z * 9) > 0.6).astype(np.float32) * 0.8)
    cap = g.box((0, 5.98, 0.08), (0.8, 0.3, 0.8), r=0.18)
    back = g.box((0, 5.55, 0.42), (0.78, 0.55, 0.38), r=0.12)
    g.put(np.minimum(cap, back), hair)
    for s in (-1, 1):  # sideburns
        g.put(g.box((s * 0.75, 5.62, -0.2), (0.06, 0.22, 0.14)), HAIR)
    for i, x in enumerate((-0.42, -0.15, 0.12, 0.38)):  # bangs fallen out under the hat
        g.put(g.tube([(x, 5.96, -0.74), (x - 0.06, 5.84, -0.8), (x - 0.1 + 0.04 * (i % 2), 5.74, -0.79)], [0.07, 0.05, 0.02]), HAIR)

    # ===== Hat: wide-brim black cavalier hat, brim turned up at the sides, white plume on his LEFT (-X) =====
    g.piece("Head_Hat")
    hb = 6.22
    rr = np.sqrt((X / 1.8) ** 2 + ((Z - 0.05) / 1.62) ** 2)
    curl = 0.5 * (np.clip(np.abs(X) / 1.8, 0, 1) ** 2.4) + 0.1 * np.clip((Z - 0.4) / 1.0, 0, 1) - 0.06 * np.clip(-Z / 1.4, 0, 1)
    brim = np.maximum((rr - 1) * 1.45, np.abs(Y - (hb + curl)) - 0.07)
    g.put(brim, g.mix(np.broadcast_to(HAT, g.shape + (3,)), np.broadcast_to(HAT_L, g.shape + (3,)), (rr > 0.94).astype(np.float32)))
    ctaper = 0.62 - 0.1 * np.clip((Y - hb) / 0.8, 0, 1)
    crown = np.maximum(g.box((0, hb + 0.42, 0.06), (0.7, 0.42, 0.72), r=0.24), np.maximum(np.abs(X) - ctaper, np.abs(Z - 0.06) - ctaper - 0.04))
    dent = g.box((0, hb + 0.86, 0.06), (0.1, 0.1, 0.46))  # pinched crease along the top
    g.put(np.maximum(crown, -dent), g.noisy(HAT, 0.03))
    g.put(np.maximum(g.box((0, hb + 0.17, 0.06), (0.65, 0.1, 0.69), r=0.22), -g.box((0, hb + 0.17, 0.06), (0.56, 0.2, 0.6))), BAND)
    # plume (0.1.417 owner fix: "fewer, cleaner feathers"): three smooth feathers from the band at the back-left,
    # one long one sweeping up and back over the brim, two shorter ones fanned under it; a grey quill down each
    feathers = [
        ([(-0.66, hb + 0.2, 0.05), (-0.8, hb + 0.62, 0.24), (-0.82, hb + 1.0, 0.52), (-0.66, hb + 1.22, 0.86),
          (-0.42, hb + 1.18, 1.18)], [0.05, 0.19, 0.22, 0.17, 0.03]),
        ([(-0.68, hb + 0.18, 0.1), (-0.9, hb + 0.46, 0.38), (-0.98, hb + 0.62, 0.72), (-0.9, hb + 0.6, 1.02)],
         [0.05, 0.16, 0.13, 0.03]),
        ([(-0.62, hb + 0.18, 0.14), (-0.62, hb + 0.4, 0.46), (-0.5, hb + 0.5, 0.78), (-0.34, hb + 0.44, 1.0)],
         [0.05, 0.14, 0.11, 0.03]),
    ]
    for spine, radii in feathers:
        g.put(g.tube(spine, radii), PLUME)
        g.paint(g.tube(spine, [0.035] * len(spine)), PLUME_D, "Head_Hat")  # quill line

    # ===== UpperTorso: lean bare chest (abs) in a deep V, red swirl shirt, sleeveless black long coat =====
    g.piece("UpperTorso_Body")
    g.put(g.box((0, 3.92, 0.0), (0.84, 0.79, 0.44), r=0.08), g.noisy(SKIN, 0.03))
    chest = lambda d, c: g.paint(d, c, "UpperTorso_Body")
    for s in (-1, 1):
        chest(g.box((s * 0.24, 4.18, -0.44), (0.24, 0.025, 0.04), rz=s * 0.15), SKIN_D)  # pec line
    chest(g.box((0, 3.7, -0.44), (0.02, 0.4, 0.04)), SKIN_D)  # linea alba
    for y in (3.86, 3.62, 3.4):
        chest(g.box((0, y, -0.44), (0.17, 0.018, 0.04)), SKIN_D)
    chest(g.box((0, 4.4, -0.44), (0.3, 0.06, 0.04)), SKIN_L)  # collarbone light

    g.piece("UpperTorso_Shirt")
    sh = g.box((0, 3.93, 0.02), (0.92, 0.8, 0.5), r=0.08)
    # the open front: a deep V from the collarbones to the belt
    vw = 0.08 + 0.42 * np.clip((Y - 3.15) / 1.6, 0, 1)
    vcut = np.maximum(np.abs(X) - vw, Z + 0.1)
    swirls = g.noisy(SHIRT, 0.05)
    # floral / swirl print: rings + dots around scattered centres (the manga colour page)
    rng = np.random.default_rng(5)
    S = g.S
    for _ in range(240):
        c = np.array([rng.uniform(-2.1, 2.1), rng.uniform(2.4, 4.75), rng.uniform(-0.6, 0.6)], np.float32)
        r = rng.uniform(0.08, 0.15)
        d = np.linalg.norm(S - c, axis=-1)
        ring = (np.abs(d - r) < 0.032)
        swirls[ring] = SWIRL
        swirls[d < 0.045] = SWIRL_L
        swirls[(np.abs(d - r * 0.55) < 0.02)] = SWIRL
    g.put(np.maximum(sh, -vcut), swirls)
    g.paint(np.maximum(np.abs(np.abs(X) - vw) - 0.06, Z + 0.3), SHIRT_D, "UpperTorso_Shirt")  # shadowed V edge

    # sleeves (shirt) on the arms + hands
    for side, s in (("Left", -1), ("Right", 1)):
        ax = s * 1.5
        g.piece(side + "UpperArm_Sleeve")
        g.put(np.minimum(g.ycyl(ax, 0, 3.52, 4.5, 0.36, 0.38), g.ell((ax, 4.5, 0), (0.39, 0.16, 0.39))), swirls)  # slim (owner fix)
        g.piece(side + "LowerArm_Sleeve")
        rr_ = 0.37 - 0.05 * np.clip((3.5 - Y) / 0.9, 0, 1)
        lower = np.maximum(np.sqrt((X - ax) ** 2 + Z ** 2) - rr_, np.maximum(2.52 - Y, Y - 3.53))
        g.put(lower, swirls)
        g.put(g.ycyl(ax, 0, 2.5, 2.64, 0.35), SHIRT_D)  # cuff
        g.piece(side + "Hand_Hand")
        g.put(g.box((ax, 2.3, -0.02), (0.27, 0.2, 0.28), r=0.07), g.noisy(SKIN, 0.03))
        g.put(g.box((ax - s * 0.27, 2.36, -0.16), (0.07, 0.13, 0.09), r=0.03), g.noisy(SKIN, 0.03))  # thumb
        g.paint(g.box((ax, 2.18, -0.3), (0.26, 0.012, 0.03)), SKIN_D)  # finger line

    # coat on the torso: sleeveless, open front, red lining shown at the front edges + armholes, high red collar
    g.piece("UpperTorso_Coat")
    coat = g.box((0, 3.95, 0.04), (1.02, 0.84, 0.56), r=0.06)
    front_open = g.box((0, 3.9, -0.42), (0.6, 1.0, 0.25))
    coatcol = g.noisy(COAT, 0.04)
    g.put(np.maximum(coat, -front_open), coatcol)
    for s in (-1, 1):  # shoulder caps over the arm tops
        g.put(g.box((s * 1.06, 4.66, 0.02), (0.16, 0.08, 0.42), r=0.04), coatcol)
        g.put(g.box((s * 0.7, 3.95, -0.56), (0.13, 0.84, 0.05)), LINING)  # turned-back lining at the opening (owner: show it)
        g.paint(g.box((s * 1.0, 3.75, 0.04), (0.04, 0.5, 0.5)), LINING_D, "UpperTorso_Coat")  # armhole edge
    # collar: tall stand-up collar flaring out behind the neck, red inside, black outside rim
    cr = 0.6 + 0.35 * np.clip((Y - 4.6) / 0.75, 0, 1)
    rz_ = np.sqrt(X ** 2 + (Z - 0.05) ** 2)
    collar = np.maximum.reduce([np.abs(rz_ - cr) - 0.07, 4.62 - Y, Y - 5.4, -(Z + 0.15 - 0.25 * np.clip((Y - 4.6), 0, 1))])
    g.put(collar, g.mix(np.broadcast_to(LINING, g.shape + (3,)), np.broadcast_to(COAT, g.shape + (3,)),
                        ((rz_ > cr) | (Y > 5.3)).astype(np.float32)))

    # gold cross pendant on a chain
    g.piece("UpperTorso_Pendant")
    for s in (-1, 1):
        g.put(g.tube([(s * 0.34, 4.66, -0.2), (s * 0.24, 4.4, -0.46), (s * 0.08, 4.12, -0.5), (0, 4.06, -0.5)], 0.03), CHAIN)
    cross_col = g.mix(np.broadcast_to(GOLD, g.shape + (3,)), np.broadcast_to(GOLD_L, g.shape + (3,)), (Z < -0.6).astype(np.float32) * 0.6)
    g.put(g.box((0, 3.78, -0.55), (0.065, 0.27, 0.06)), cross_col)
    g.put(g.box((0, 3.88, -0.55), (0.19, 0.065, 0.06)), cross_col)
    g.paint(g.box((0, 3.78, -0.6), (0.02, 0.24, 0.02)), GOLD_D, "UpperTorso_Pendant")

    # ===== LowerTorso: pale lilac baggy trousers, brown belt + gold buckle, the long coat skirt =====
    g.piece("LowerTorso_Pants")
    folds = lambda: g.mix(g.noisy(PANTS, 0.03), np.broadcast_to(PANTS_D, g.shape + (3,)),
                          (np.sin(X * 13 + np.sin(Y * 3.1 + Z * 5) * 2.2) > 0.82).astype(np.float32) * 0.6)
    pants = folds()
    g.put(g.box((0, 2.88, 0.02), (0.98, 0.26, 0.52), r=0.08), pants)
    g.piece("LowerTorso_Belt")
    g.put(np.maximum(g.box((0, 3.1, 0.02), (1.0, 0.08, 0.54), r=0.06), -g.box((0, 3.1, 0.02), (0.9, 0.2, 0.45))), g.noisy(BELT, 0.05))
    g.put(g.box((0, 3.1, -0.56), (0.17, 0.11, 0.04)), GOLD)
    g.put(g.box((0, 3.1, -0.59), (0.1, 0.05, 0.02)), GOLD_D)
    for x in (-0.6, -0.3, 0.3, 0.6):  # belt loops
        g.put(g.box((x, 3.1, -0.555), (0.03, 0.12, 0.03)), PANTS_L)

    g.piece("LowerTorso_Coat")
    t = np.clip((3.3 - Y) / 2.9, 0, 1)
    rx = 1.16 + 0.55 * t ** 1.3
    rzz = 0.7 + 0.42 * t
    cz = 0.1 + 0.18 * t
    rad = np.sqrt((X / rx) ** 2 + ((Z - cz) / rzz) ** 2)
    shell = np.maximum(np.abs(rad - 0.97) - 0.07, np.maximum(0.32 - Y, Y - 3.36))
    ang = np.degrees(np.arctan2(np.abs(X), -(Z - cz)))  # 0 = straight ahead
    open_ = 30 + 40 * t
    shell = np.maximum(shell, (open_ - ang) * 0.02)
    inner = (rad < 0.97) | (ang < open_ + 4)
    hem = Y < 0.42
    folds_c = g.mix(g.noisy(COAT, 0.03), np.broadcast_to(COAT_L, g.shape + (3,)),
                    (np.sin(np.radians(ang) * 9 + t * 3) > 0.55).astype(np.float32) * 0.7)
    facing = ang < open_ + 16  # the front edges turn back: a broad red facing down each side of the opening
    col = g.mix(folds_c, np.broadcast_to(LINING, g.shape + (3,)), (inner | facing).astype(np.float32))
    col[hem & ~inner] = COAT_L
    g.put(shell, col)

    # ===== Legs: baggy trousers gathered into black buckle boots =====
    for side, s in (("Left", -1), ("Right", 1)):
        lx = s * 0.5
        g.piece(side + "UpperLeg_Pants")
        g.put(g.ycyl(lx, 0.0, 1.46, 2.72, 0.52, 0.53), folds())
        g.piece(side + "LowerLeg_Pants")
        rr2 = 0.5 + 0.08 * np.exp(-((Y - 1.12) / 0.25) ** 2)
        g.put(np.maximum(np.sqrt((X - lx) ** 2 + Z ** 2) - rr2, np.maximum(0.78 - Y, Y - 1.5)), folds())
        g.piece(side + "LowerLeg_Boot")
        g.put(g.ycyl(lx, 0.0, 0.3, 0.86, 0.43), g.noisy(BOOT, 0.04))
        g.put(g.ycyl(lx, 0.0, 0.8, 0.9, 0.46), BOOT_L)
        for y in (0.44, 0.66):
            g.put(g.ycyl(lx, 0.0, y - 0.045, y + 0.045, 0.455), STRAP)
            g.put(g.box((lx + s * 0.44, y, -0.08), (0.04, 0.07, 0.08)), GOLD)
            g.put(g.box((lx + s * 0.47, y, -0.08), (0.02, 0.035, 0.045)), GOLD_D)
        g.piece(side + "Foot_Boot")
        g.put(g.box((lx, 0.17, -0.08), (0.36, 0.17, 0.5), r=0.1), g.noisy(BOOT, 0.04))
        g.put(g.box((lx, 0.04, -0.08), (0.38, 0.04, 0.53)), SOLE)
        g.put(g.box((lx, 0.12, 0.38), (0.3, 0.12, 0.08)), SOLE)  # heel

    # ===== concept-only greatsword on his back (the game uses BladeModel Cross = Yoru) =====
    if SWORD:
        g.piece("Concept_Sword")
        top = np.array([0.95, 5.85, 0.95])
        guard = np.array([0.3, 4.3, 0.9])
        tip = np.array([-1.35, 0.55, 1.45])
        ax_ = (top - guard) / np.linalg.norm(top - guard)
        g.put(g.tube([guard, top], 0.11), g.mix(np.broadcast_to(WRAP, g.shape + (3,)), np.broadcast_to(WRAP_D, g.shape + (3,)),
                                                ((np.sin((g.S @ ax_) * 28) > 0.3)).astype(np.float32)))
        g.put(g.ball(top + ax_ * 0.05, 0.16), JEWEL)
        side = np.cross(ax_, [0, 0, 1.0])
        side /= np.linalg.norm(side)
        g.put(g.tube([guard - side * 1.35, guard + side * 1.35], 0.1), GUARD)
        g.put(g.tube([guard, guard - ax_ * 1.1], [0.12, 0.05]), GUARD_D)
        for p in (guard - side * 1.42, guard + side * 1.42, guard - 0.0 * side):
            g.put(g.ball(p + np.array([0, 0, -0.1]), 0.09), JEWEL)
        bl = (tip - guard)
        n = 12
        pts = [guard + bl * (i / n) + side * 0.12 * math.sin(i / n * math.pi) for i in range(n + 1)]
        rads = [0.24 - 0.2 * (i / n) ** 2 for i in range(n + 1)]
        bladed = g.tube(pts, rads)
        bd = bl / np.linalg.norm(bl)
        nrm = np.cross(side, bd)
        nrm /= np.linalg.norm(nrm)
        flat_ = np.abs((g.S - guard) @ nrm.astype(np.float32)) - 0.06
        g.put(np.maximum(bladed, flat_), g.mix(np.broadcast_to(BLADE, g.shape + (3,)), np.broadcast_to(BLADE_E, g.shape + (3,)),
                                                ((g.S - guard) @ side < -0.08).astype(np.float32)))

    g.bake_ao(0.22, 2)
    return g


SKIN_PIECES = {"Face", "Body", "Hand"}


def kit_export(game, path):
    """pieces -> boss kit GLB: K_<Limb>__<Layer> meshes in kit space (Blender x = -stud x) + GV_O / GV_X / GV_Y"""
    import bmesh
    mirror = Matrix.Scale(-1, 4, (1, 0, 0))
    for o in game:
        limb, _, what = o.name.partition("_")
        o.name = "K_%s__%s" % (limb, "Skin" if what in SKIN_PIECES else what)
        o.data.name = o.name  # Roblox names each MeshPart after the glTF MESH, not the node (0.1.449 fix: the 0.1.417 upload kept old mesh names, BossKit skipped it)
        o.data.transform(mirror @ o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
        o.data.flip_normals()
        o.data.update()
    mat = game[0].data.materials[0] if game[0].data.materials else None
    marks = []
    for mname, p in (("GV_O", (0, 0, 0)), ("GV_X", (-1, 0, 0)), ("GV_Y", (0, 0, 1))):  # stud (0,0,0) (1,0,0) (0,1,0)
        me = bpy.data.meshes.new(mname)
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=0.2, matrix=Matrix.Translation(p))
        bm.to_mesh(me)
        bm.free()
        if mat:
            me.materials.append(mat)
        o = bpy.data.objects.new(mname, me)
        bpy.context.scene.collection.objects.link(o)
        marks.append(o)
    VX.export_parts(game + marks, path)
    return marks


# ---------------------------------------------------------------- concept renders
LIMB_PIVOT = {  # joint positions in the rest pose (studs, Roblox axes) for the crossed-arms render
    "RightUpperArm": (1.0, 4.62, 0), "LeftUpperArm": (-1.0, 4.62, 0),
    "RightLowerArm": (1.5, 3.55, 0), "LeftLowerArm": (-1.5, 3.55, 0),
}


def pose_crossed(objs):
    """arms crossed over the chest (render only; the game plays an R15 idle clip)"""
    def rot_about(o, pivot, eul):
        px, py, pz = pivot
        P = Vector((px, pz, py))  # blender space
        M = Matrix.Translation(P) @ Euler(eul, "XYZ").to_matrix().to_4x4() @ Matrix.Translation(-P)
        o.matrix_world = M @ o.matrix_world
    by = {o.name: o for o in objs}
    for side, s in (("Right", 1), ("Left", -1)):
        sh = LIMB_PIVOT[side + "UpperArm"]
        # upper arm forward + in, forearm folded across
        up = math.radians(-14)
        tw = math.radians(18) * s
        el = Vector((sh[0], sh[1], sh[2]))
        for n in (side + "UpperArm_Sleeve", side + "LowerArm_Sleeve", side + "Hand_Hand"):
            if n in by:
                rot_about(by[n], sh, (up, 0, tw))
        # new elbow position after the upper-arm turn
        e0 = LIMB_PIVOT[side + "LowerArm"]
        R = Euler((up, 0, tw), "XYZ").to_matrix()
        pe = Vector((e0[0] - sh[0], e0[2] - sh[2], e0[1] - sh[1]))
        pe = R @ pe + Vector((sh[0], sh[2], sh[1]))
        piv = (pe.x, pe.z, pe.y)
        fold = Euler((math.radians(-82 + (8 if s > 0 else 0)), 0, math.radians(-74) * s), "XYZ")
        for n in (side + "LowerArm_Sleeve", side + "Hand_Hand"):
            if n in by:
                rot_about(by[n], piv, tuple(fold))


def render_views(objs, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.cycles.device = "CPU"
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = 760, 1000
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.72, 0.86, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.2
    fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
    fill.data.energy = 1.6
    sc.collection.objects.link(fill)
    sun.rotation_euler = (math.radians(48), math.radians(12), math.radians(-30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 8.6
    sc.collection.objects.link(cam)
    sc.camera = cam
    target = Vector((0, 0, 3.55))
    views = {"pose": -30} if POSE else {"front": 0, "34": -38, "back": 180, "face": 0}
    for name, yaw in views.items():
        if name == "face":
            cam.data.ortho_scale = 2.5
            tgt = Vector((0, 0, 5.45))
        else:
            cam.data.ortho_scale = 8.6
            tgt = target
        a = math.radians(yaw)
        d = 30
        cam.location = tgt + Vector((math.sin(a) * d, -math.cos(a) * d, 1.4 if name != "face" else 0.3))
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        sun.rotation_euler = (math.radians(48), math.radians(12), math.radians(-30 + yaw))
        fill.rotation_euler = (math.radians(70), math.radians(-10), math.radians(40 + yaw))
        if name == "face":  # a key light under the brim so the eyes read
            fill.rotation_euler = (math.radians(80), 0, math.radians(yaw))
            fill.data.energy = 3.0
        sc.render.filepath = os.path.join(out_dir, "hawk_" + name + ".png")
        bpy.ops.render.render(write_still=True)
        print("RENDER", sc.render.filepath)


def main():
    os.makedirs(OUT, exist_ok=True)
    K.reset()
    g = build()
    tags = g.tag.copy()
    g.tag[:] = np.where(tags < 0, 0, tags)
    objs = VX.mesh_grid(g, NAME, voxel=V, levels=20, split=True)
    # mesh_grid centres x/y on the grid: move back to stud space (grid centre = ((X0+X1)/2, (Z0+Z1)/2))
    for o in objs:
        o.location = ((X0 + X1) / 2, (Z0 + Z1) / 2, 0)
    bpy.context.view_layer.update()
    game = [o for o in objs if not o.name.startswith("Concept")]
    if PREVIEW:
        if POSE == "crossed":
            pose_crossed(objs)
        render_views(objs, PREVIEW)
    if not POSE and not SWORD:
        # export last: the kit pieces are mirrored into kit space (renders above stay in stud space)
        kit_export(game, os.path.join(OUT, NAME + ".glb"))
        print("EXPORT", NAME, len(game), "pieces")


if __name__ == "__main__":
    main()
