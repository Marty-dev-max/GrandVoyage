"""Voxel weapons, one per class weapon type, in the same voxel style as the monsters and pets.

  python tools/blender/voxel_weapons.py -- --out assets/models3d --preview [--only Wep_Sword]
then upload with tools/upload_models.py (names Wep_<WeaponType>); AssetService loads them into Assets.Weapons/<WeaponType>
and WeaponService straps them to the hands (or shins) while the player fights.
Conventions (Grid: x right, -y forward, z up): the striking end points -Y (the hand's forward), the handle is at +Y;
AssetService puts the pivot on the grip (Config in AssetService.WEAPONS).
"""
import math, os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: F401
import gvkit as K
import voxel as V
from voxel import Grid
from voxel_monsters import Painter, rgb, shade, WHITE, BLACK

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
def arg(name, default):
    return argv[argv.index(name) + 1] if name in argv else default
OUT = os.path.abspath(arg("--out", "assets/models3d"))
ONLY = set(filter(None, arg("--only", "").split(",")))
PREVIEW = "--preview" in argv

STEEL = rgb(190, 200, 215)
EDGE = rgb(238, 244, 252)
GOLD = rgb(255, 200, 60)
BRASS = rgb(214, 160, 70)
WOOD = rgb(150, 96, 56)
DARKWOOD = rgb(96, 60, 38)
LEATHER = rgb(120, 70, 44)
RED = rgb(214, 54, 54)
IRON = rgb(80, 86, 100)
BLUE = rgb(90, 190, 255)
ORANGE = rgb(255, 140, 40)


def sword():
    # a pirate cutlass: wide curved blade, gold basket guard, wrapped grip
    g = Grid(18, 64, 14)
    P = Painter(g)
    cx, cz = 9, 7
    for i in range(40):
        y = 5 + i
        bend = 2.2 * (1 - i / 40) ** 2  # the tip curves up
        w = 1.4 + 1.2 * (i / 40)
        P.box((cx, y, cz + bend), (0.9, 0.6, w), STEEL, 0.015)
        P.box((cx, y, cz + bend - w), (0.7, 0.6, 0.7), EDGE, 0.0)  # bright cutting edge
    P.box((cx, 3.5, cz + 2.4), (0.8, 1.6, 1.0), EDGE, 0.0)  # tip
    # guard + knuckle bow in the blade's plane (owner v0.25.102: they stuck out sideways off the flat), bow on the edge side
    P.rbox((cx, 46, cz), (2.2, 1.2, 5.5), GOLD, r=1.0, n=0.02)  # guard
    P.tube([(cx, 46, cz - 4.5), (cx, 51, cz - 5.5), (cx, 56.5, cz - 2.2)], [0.8, 0.8, 0.8], GOLD)  # knuckle bow
    for i in range(8):
        P.box((cx, 48 + i, cz), (1.3, 0.5, 1.3), LEATHER if i % 2 else shade(LEATHER, 0.8), 0.02)
    P.ball((cx, 57.5, cz), 1.9, GOLD, 0.02)  # pommel
    g.bake_ao(0.3)
    return g


def hammer():
    # shipwright's mallet: long handle, big wooden head with iron bands, nails
    g = Grid(20, 64, 24)
    P = Painter(g)
    cx, cz = 10, 12
    P.tube([(cx, 14, cz), (cx, 60, cz)], [1.3, 1.5], WOOD)
    for y in (52, 56, 59):
        P.box((cx, y, cz), (1.8, 0.6, 1.8), LEATHER, 0.02)  # grip wraps
    P.rbox((cx, 8, cz), (6, 6.5, 10), DARKWOOD, r=1.5)  # head (long up/down: it swings in that plane)
    for z in (cz - 7, cz + 7):
        P.box((cx, 8, z), (6.4, 6.9, 1.0), IRON, 0.02)  # iron bands
    for sx in (-1, 1):
        for z in (cz - 3, cz + 3):
            P.box((cx + sx * 6.2, 8, z), (0.5, 0.8, 0.8), STEEL, 0.0)  # nail heads
    g.bake_ao(0.35)
    return g


def baton():
    # 0.1.428 (owner: "it is not a Baton, it is a Wooden Staff"): one plain long hardwood pole, darker grain stripes,
    # a few knots and rounded worn ends (was a 3-segment steel storm staff). Same grid + length: AssetService size/grip stay.
    g = Grid(14, 74, 14)
    P = Painter(g)
    cx, cz = 7, 7
    STAFF = rgb(124, 86, 54)
    P.tube([(cx, 4, cz), (cx, 70, cz)], [1.35, 1.35], STAFF)
    for y in range(8, 68, 7):
        P.box((cx + 0.9, y, cz), (0.5, 2.2, 0.6), shade(STAFF, 0.78), 0.0)  # grain streaks
        P.box((cx, y + 3.5, cz - 0.9), (0.6, 1.6, 0.5), shade(STAFF, 0.82), 0.0)
    for y, sx in ((19, 1), (41, -1), (57, 1)):
        P.box((cx + sx * 1.2, y, cz + 0.6), (0.7, 1.0, 0.9), shade(STAFF, 0.6), 0.0)  # knots
    for y in (4, 70):
        P.ball((cx, y, cz), 1.45, shade(STAFF, 0.86), 0.02)  # rounded worn ends
    g.bake_ao(0.25)
    return g


def baton_pack():
    # the same staff folded up: three short segments strapped side by side (worn on the belt)
    g = Grid(20, 30, 14)
    P = Painter(g)
    for i, x in enumerate((6, 10, 14)):
        P.tube([(x, 4, 7), (x, 26, 7)], [1.4, 1.4], STEEL if i != 1 else shade(STEEL, 0.85))
        for y in (4, 26):
            P.box((x, y, 7), (1.9, 0.9, 1.9), BRASS, 0.02)
    for y in (11, 19):
        P.box((10, y, 7), (6.2, 1.1, 2.2), LEATHER, 0.02)  # straps
    g.bake_ao(0.25)
    return g


def slingshot():
    # forked wooden slingshot with a red band
    g = Grid(26, 40, 12)
    P = Painter(g)
    cx, cz = 13, 6
    P.tube([(cx, 38, cz), (cx, 20, cz)], [1.6, 1.8], WOOD)
    for sx in (-1, 1):
        P.tube([(cx, 21, cz), (cx + sx * 4, 15, cz), (cx + sx * 7, 5, cz)], [1.7, 1.4, 1.2], WOOD)
    P.tube([(cx - 7, 4, cz), (cx - 2, 8.5, cz)], [0.55, 0.6], RED)  # band
    P.tube([(cx + 7, 4, cz), (cx + 2, 8.5, cz)], [0.55, 0.6], RED)
    P.rbox((cx, 9.2, cz), (2.6, 1.3, 1.9), LEATHER, r=0.6, n=0.02)  # 0.1.428: leather pouch in the band's middle
    P.ball((cx, 8.0, cz), 1.1, rgb(150, 150, 160), 0.02)  # pebble in the pouch
    for y in (29, 33):
        P.box((cx, y, cz), (2.1, 0.6, 2.1), LEATHER, 0.02)
    g.bake_ao(0.3)
    return g


def _staff_sling(g, P, cx, cz, top, butt, wood, trim, cap, wrap, horn, band, pouch, spread=15, spikes=False):
    """0.1.372 story names (owner 11 Dec 2026): Usopp-style staff slingshots. A wide U fork at the striking end (-Y),
    a curved beetle horn between the prongs, a rubber band across the tips, a wrapped staff handle, a T-bar butt (+Y)."""
    collar = top + 30
    P.tube([(cx, butt, cz), (cx, collar, cz)], [1.8, 1.9], wood)                       # shaft
    for i, y in enumerate(range(collar + 8, collar + 26, 2)):                           # grip wrap
        P.box((cx, y, cz), (2.15, 0.6, 2.15), wrap if i % 2 else shade(wrap, 0.78), 0.02)
    for y in (collar + 6, collar + 27):
        P.box((cx, y, cz), (2.3, 0.6, 2.3), trim, 0.0)                                  # wrap rings
    P.box((cx, butt, cz), (6.0, 1.4, 1.8), wood, 0.02)                                  # T-bar butt
    for sx in (-1, 1):
        P.box((cx + sx * 6.0, butt, cz), (1.1, 1.6, 2.0), cap, 0.0)
    P.rbox((cx, collar, cz), (3.6, 2.0, 2.6), trim, r=0.9, n=0.02)                      # fork collar
    tipY = top + 1
    for sx in (-1, 1):
        P.tube([(cx, collar - 1, cz), (cx + sx * spread * 0.7, collar - 5, cz), (cx + sx * spread, collar - 15, cz),
                (cx + sx * spread * 0.96, tipY, cz)], [2.1, 1.9, 1.6, 1.35], wood)      # U prongs
        P.ball((cx + sx * spread * 0.96, tipY, cz), 1.7, cap, 0.0)                      # prong caps
        if spikes:  # Kuro Kabuto: a back-swept spike on each prong
            P.tube([(cx + sx * spread, collar - 14, cz), (cx + sx * (spread + 6), collar - 20, cz)], [1.1, 0.5], trim)
    # beetle horn, curving up to a forked tip
    P.tube([(cx, collar - 2, cz), (cx, collar - 13, cz + 1.0), (cx, top + 14, cz + 2.8)], [2.2, 1.6, 0.9], horn)
    for sx in (-1, 1):
        P.tube([(cx, top + 14, cz + 2.8), (cx + sx * 2.2, top + 11, cz + 3.4)], [0.8, 0.45], horn)
    P.tube([(cx - spread * 0.96, tipY, cz), (cx, top + 5, cz - 1.0), (cx + spread * 0.96, tipY, cz)], [0.55, 0.8, 0.55], band)  # band
    P.box((cx, top + 5.5, cz - 1.0), (1.9, 1.1, 1.0), pouch, 0.02)                       # pouch


def kabuto():
    # Kabuto: Usopp's big beetle-horn staff slingshot (warm wood, brass, a green grip, a black band)
    g = Grid(40, 82, 18)
    P = Painter(g)
    _staff_sling(g, P, 20, 9, top=3, butt=77, wood=rgb(176, 112, 52), trim=BRASS, cap=GOLD, wrap=rgb(70, 120, 60),
                 horn=rgb(236, 176, 56), band=rgb(40, 36, 44), pouch=RED, spread=15)
    g.bake_ao(0.3)
    return g


def kuro_kabuto():
    # Kuro Kabuto: the black upgrade, bigger, red trims, silver caps, spiked prongs and a red-tipped horn
    g = Grid(58, 96, 18)
    P = Painter(g)
    black = rgb(44, 40, 50)
    _staff_sling(g, P, 29, 9, top=3, butt=91, wood=black, trim=rgb(196, 40, 48), cap=rgb(210, 214, 224),
                 wrap=rgb(150, 30, 40), horn=rgb(78, 70, 88), band=rgb(196, 40, 48), pouch=GOLD, spread=19, spikes=True)
    P.ball((29, 16, 12.0), 1.0, rgb(230, 50, 50), 0.0)  # red horn tip
    g.bake_ao(0.3)
    return g


def knuckles():
    # a padded fighting glove with a brass knuckle plate on the punching face (-z = the fist's front when punching)
    g = Grid(24, 24, 18)
    P = Painter(g)
    P.rbox((12, 12, 10), (9, 9, 6), RED, r=2.5, n=0.02)
    P.box((12, 12, 15.5), (9.5, 9.5, 1.2), WHITE, 0.0)  # cuff
    P.rbox((12, 12, 3.6), (8.5, 6, 1.8), BRASS, r=1.0, n=0.02)
    for x in (6.5, 10.2, 13.8, 17.5):
        P.ball((x, 12, 1.8), 1.6, GOLD, 0.0)  # knuckle studs
    g.bake_ao(0.3)
    return g


def shoes():
    # sea cook's kicking greave: a shin guard with a flame stripe (front = -y), strapped around the lower leg
    g = Grid(24, 24, 28)
    P = Painter(g)
    shell = g.d_box((12, 12, 14), (9, 9, 12)) - 1.5
    hole = g.d_box((12, 12, 14), (7.4, 7.4, 13))
    g.add(np.maximum(shell, -hole), P.col(IRON, 0.02))
    P.rbox((12, 3.5, 14), (8.5, 1.6, 12), STEEL, r=1.0, n=0.015)  # front plate
    flame = lambda m: np.where(((g.P[..., 2] + 2.5 * np.sin(g.P[..., 0] * 0.9)) % 9 < 4)[..., None], np.array(ORANGE), np.array(shade(ORANGE, 0.75)))
    g.add(g.d_box((12, 2.0, 9), (6, 0.6, 5)), flame)
    for z in (5, 23):
        P.box((12, 12, z), (9.6, 9.6, 1.0), LEATHER, 0.02)  # straps
    g.bake_ao(0.3)
    return g


def medkit():
    # doctor's powder pouch: a cloth drawstring bag of medicinal powders with a herb tag (thrown in pinches)
    g = Grid(22, 22, 26)
    P = Painter(g)
    P.ell((11, 11, 9), (8, 8, 8), rgb(232, 214, 176), 0.03)            # cloth bag
    P.box((11, 11, 16.5), (5.2, 5.2, 1.4), shade(rgb(232, 214, 176), 0.8), 0.02)  # gathered neck
    P.tube([(6, 11, 16.5), (11, 4.5, 17), (16, 11, 16.5), (11, 17.5, 17), (6, 11, 16.5)], [0.7] * 5, RED)  # drawstring
    P.ell((11, 11, 19.5), (3.4, 3.4, 2.4), rgb(150, 230, 170), 0.04)   # puff of green powder at the mouth
    P.box((15.5, 4.2, 8), (2.4, 0.6, 3), rgb(120, 200, 110), 0.0)      # herb tag
    P.box((15.5, 3.8, 8), (0.6, 0.4, 1.8), WHITE, 0.0)
    g.bake_ao(0.3)
    return g


def sword_sheathed():
    # cutlass in its scabbard (worn at the left hip): leather scabbard with brass tip and mouth, hilt sticking out
    g = Grid(18, 64, 14)
    P = Painter(g)
    cx, cz = 9, 7
    P.rbox((cx, 25, cz), (1.6, 21, 3.0), DARKWOOD, r=1.0, n=0.02)
    P.box((cx, 4.5, cz), (1.9, 1.5, 3.2), BRASS, 0.02)
    P.box((cx, 45.5, cz), (1.9, 1.2, 3.2), BRASS, 0.02)
    P.rbox((cx, 47.5, cz), (2.2, 1.2, 5.5), GOLD, r=1.0, n=0.02)  # guard (in the blade's plane, see sword())
    P.tube([(cx, 47.5, cz - 4.5), (cx, 52.5, cz - 5.5), (cx, 57.5, cz - 2.2)], [0.8, 0.8, 0.8], GOLD)
    for i in range(8):
        P.box((cx, 49 + i, cz), (1.3, 0.5, 1.3), LEATHER if i % 2 else shade(LEATHER, 0.8), 0.02)
    P.ball((cx, 58.5, cz), 1.9, GOLD, 0.02)
    g.bake_ao(0.3)
    return g


def scabbard():
    # the empty scabbard (stays at the hip while the cutlass is drawn)
    g = Grid(10, 50, 12)
    P = Painter(g)
    P.rbox((5, 25, 6), (1.6, 21, 3.0), DARKWOOD, r=1.0, n=0.02)
    P.box((5, 4.5, 6), (1.9, 1.5, 3.2), BRASS, 0.02)
    P.box((5, 45.5, 6), (1.9, 1.2, 3.2), BRASS, 0.02)
    g.bake_ao(0.3)
    return g


def sling_bag():
    # sharpshooter's satchel: a round canvas bag with a flap and buckle (ammo pouch), worn at the hip on a strap
    g = Grid(30, 20, 26)
    P = Painter(g)
    tan = rgb(196, 150, 86)
    P.ell((15, 10, 11), (12, 6.5, 10), tan, 0.03)
    P.ell((15, 4.6, 15), (11.5, 2.2, 6.5), shade(tan, 0.82), 0.02)   # flap over the front
    P.box((15, 2.6, 11), (1.6, 0.8, 1.8), STEEL, 0.0)                # buckle
    P.box((15, 3.2, 13.5), (0.8, 0.8, 2.6), LEATHER, 0.0)
    for x in (4.5, 25.5):
        P.box((x, 10, 21), (1.2, 1.4, 1.6), STEEL, 0.0)              # strap rings
    g.bake_ao(0.3)
    return g


# ===== 0.1.399 story names: Clima-Tact line (Plan-Story-Names D4), per-item models (Items `model`) =====
CT_BLUE = rgb(110, 180, 255)
CT_DARK = rgb(50, 90, 170)
CT_WHITE = rgb(236, 242, 250)


def _clima(P, cx, cz, rod, joint, band=None, bulbs=None):
    # three rods with ball joints between them (the parts screw apart), round caps on both ends
    seg = [(6, 27), (28, 49), (50, 71)]
    for i, (a, b) in enumerate(seg):
        col = rod if i != 1 else shade(rod, 0.88)
        P.tube([(cx, a, cz), (cx, b, cz)], [1.25, 1.25], col)
        P.box((cx, (a + b) / 2, cz), (1.5, 0.7, 1.5), shade(rod, 0.7), 0.02)  # a darker grip mark in the middle
        if band is not None:
            for y in (a + 2, b - 2):
                P.box((cx, y, cz), (1.6, 0.5, 1.6), band, 0.02)
    for k, y in enumerate((27.5, 49.5)):
        P.ball((cx, y, cz), 2.0, bulbs[k] if bulbs is not None else joint, 0.02)  # ball joints
    P.ball((cx, 5, cz), 1.8, joint, 0.02)
    P.ball((cx, 72, cz), 1.8, joint, 0.02)


def clima_tact():
    g = Grid(14, 78, 14)
    P = Painter(g)
    _clima(P, 7, 7, CT_BLUE, CT_WHITE)
    g.bake_ao(0.25)
    return g


def perfect_clima_tact():
    # the upgrade: gold bands on every rod and weather bulbs at the joints (heat red, cool blue, thunder yellow)
    g = Grid(14, 78, 14)
    P = Painter(g)
    _clima(P, 7, 7, CT_BLUE, GOLD, band=GOLD, bulbs=[rgb(255, 90, 70), rgb(255, 220, 70)])
    P.ball((7, 5, 7), 2.0, rgb(120, 210, 255), 0.02)
    g.bake_ao(0.25)
    return g


def sorcery_clima_tact():
    # a full staff with a little storm cloud riding on the tip
    g = Grid(26, 86, 26)
    P = Painter(g)
    cx, cz = 13, 13
    P.tube([(cx, 16, cz), (cx, 82, cz)], [1.3, 1.4], CT_DARK)
    for y in (30, 50, 70):
        P.box((cx, y, cz), (1.8, 0.8, 1.8), GOLD, 0.02)
    P.ball((cx, 82.5, cz), 1.9, GOLD, 0.02)
    P.ball((cx, 15, cz), 2.4, CT_BLUE, 0.02)  # the orb that holds the cloud
    cloud = rgb(240, 244, 250)
    for (dx, dy, dz, r) in ((0, 8, 0, 4.6), (-5, 9, 1, 3.6), (5, 9, -1, 3.8), (-2, 6, 4, 3.2), (3, 6.5, -4, 3.2), (0, 4, 0, 3.0)):
        P.ball((cx + dx, dy, cz + dz), r, cloud if dz <= 0 else shade(cloud, 0.9), 0.03)
    P.tube([(cx + 1, 10, cz + 3), (cx - 1, 12.5, cz + 4.5), (cx + 1.5, 14.5, cz + 5.5)], [0.5, 0.5, 0.4], rgb(255, 230, 60))  # a tiny bolt
    g.bake_ao(0.3)
    return g


def _clima_pack(rod, joint, band=None):
    # folded: three short rods strapped side by side (worn at the hip), ball ends
    g = Grid(20, 30, 14)
    P = Painter(g)
    for i, x in enumerate((6, 10, 14)):
        P.tube([(x, 5, 7), (x, 25, 7)], [1.3, 1.3], rod if i != 1 else shade(rod, 0.88))
        for y in (4.5, 25.5):
            P.ball((x, y, 7), 1.7, joint, 0.02)
        if band is not None:
            P.box((x, 15, 7), (1.6, 0.6, 1.6), band, 0.02)
    for y in (10, 20):
        P.box((10, y, 7), (6.2, 1.1, 2.2), LEATHER, 0.02)
    g.bake_ao(0.25)
    return g


def clima_tact_pack():
    return _clima_pack(CT_BLUE, CT_WHITE)


def perfect_clima_tact_pack():
    return _clima_pack(CT_BLUE, GOLD, band=GOLD)


def sorcery_clima_tact_pack():
    return _clima_pack(CT_DARK, GOLD, band=GOLD)


WEAPONS = {
    "Wep_Sword": sword, "Wep_Hammer": hammer, "Wep_StormBaton": baton, "Wep_Slingshot": slingshot,
    "Wep_Knuckles": knuckles, "Wep_Shoes": shoes, "Wep_MedKit": medkit,
    "Wep_StormBatonPack": baton_pack, "Wep_SwordSheathed": sword_sheathed, "Wep_Scabbard": scabbard, "Wep_SlingBag": sling_bag,
    "Wep_Kabuto": kabuto, "Wep_KuroKabuto": kuro_kabuto,
    "Wep_ClimaTact": clima_tact, "Wep_PerfectClimaTact": perfect_clima_tact, "Wep_SorceryClimaTact": sorcery_clima_tact,  # 0.1.399
    "Wep_ClimaTactPack": clima_tact_pack, "Wep_PerfectClimaTactPack": perfect_clima_tact_pack, "Wep_SorceryClimaTactPack": sorcery_clima_tact_pack,  # 0.1.372 story names: per-item models (Items `model`)
}


def main():
    os.makedirs(os.path.join(OUT, "preview"), exist_ok=True)
    for name, fn in WEAPONS.items():
        if ONLY and name not in ONLY:
            continue
        K.reset()
        obj = V.mesh_grid(fn(), name, 0.2)
        K.export_glb(obj, os.path.join(OUT, name + ".glb"))
        if PREVIEW:
            V.preview(obj, os.path.join(OUT, "preview", name + ".png"), 384)
        print("WEAPON", name)


if __name__ == "__main__":
    main()
