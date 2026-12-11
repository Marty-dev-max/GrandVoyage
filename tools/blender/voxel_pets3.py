"""Pets v3 (docs/Plan-Pets-v3.md): Cat, Rabbit, Duck, Monkey, Parrot, Dragon x 3 stages, voxel style.

  python tools/blender/voxel_pets3.py -- --out assets/models3d [--only Cat_1,Dragon_3] [--glb] [--lineup DIR]
    --glb          write <Species>_<stage>.glb (one MeshPart per rig part) + <Species>_<stage>.json (joints, slots)
    --lineup DIR   render concept sheets: pets-v3-<Species>.png (3 stages + palette variants) and pets-v3-lineup.png

Every model faces -Y (Roblox forward) and stands on z=0. Colours come in three tintable SLOTS (1 main coat, 2 second
coat, 3 accent) plus fixed colours (eyes, beaks, brass, iron). Each voxel remembers its slot and its shade relative to
the slot colour, so any palette can be applied after the shape is built (`recolor`). Parts (`part`) are the rig:
each has a joint pivot + parent (`J`), written to the .json for AssetService / Config/PetRigs.
"""
import math, os, sys, json
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: F401
import gvkit as K
import voxel as V
from voxel import Grid
from mathutils import Matrix, Vector

# gvkit.Palette.image writes lin(c) into an sRGB byte image, which darkens every mid-tone (grey 150 came out ~100):
# the pets keep their palette colours exact, in the renders and in Roblox (which reads the PNG as sRGB)
K.lin = lambda c: c

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
def arg(name, default):
    return argv[argv.index(name) + 1] if name in argv else default
OUT = os.path.abspath(arg("--out", "assets/models3d"))
ONLY = set(filter(None, arg("--only", "").split(",")))
GLB = "--glb" in argv
LINEUP = arg("--lineup", "")
VOX = 0.2


def rgb(r, g, b):
    return np.array((r / 255, g / 255, b / 255), np.float32)


WHITE, BLACK = rgb(250, 250, 250), rgb(24, 20, 30)
PINK = rgb(255, 150, 170)
BRASS = rgb(236, 186, 70)
IRON = rgb(70, 74, 84)
LEATHER = rgb(112, 70, 42)
DARKLEATHER = rgb(70, 44, 30)
WOOD = rgb(160, 106, 58)
ORANGE = rgb(250, 160, 40)
HORN = rgb(236, 226, 200)
AMBER = rgb(255, 176, 40)
IVORY = rgb(244, 236, 214)


class T:
    """a tinted colour: slot 1..3 x brightness k (relative to the slot's palette colour)"""

    def __init__(self, slot, k=1.0):
        self.slot, self.k = slot, k


class G3(Grid):
    def __init__(self, nx, ny, nz):
        super().__init__(nx, ny, nz)
        self.slot = np.zeros(self.shape, np.int8)
        self.shd = np.ones(self.shape, np.float32)
        self.joints = {"Body": ((nx / 2, ny / 2, nz / 2), None)}
        self.pal = {}

    def bake_ao(self, strength=0.5, radius=2):
        f = self.fill.astype(np.float32)
        acc = np.zeros_like(f)
        cnt = 0
        for dx in range(-radius, radius + 1):
            for dy in range(-radius, radius + 1):
                for dz in range(0, radius + 1):
                    if dx == dy == dz == 0:
                        continue
                    acc += np.roll(np.roll(np.roll(f, -dx, 0), -dy, 1), -dz, 2)
                    cnt += 1
        k = 1 - strength * np.clip(acc / cnt - 0.25, 0, 1)
        self.col *= k[..., None]
        self.shd *= k

    def recolor(self, pal):
        self.pal = pal
        for s, c in pal.items():
            if not isinstance(s, int):
                continue
            m = self.fill & (self.slot == s)
            self.col[m] = np.clip(np.array(c, np.float32)[None, :] * self.shd[m][:, None], 0, 1)


class P3:
    """painter: like voxel_monsters.Painter but colours may be T(slot, k); part / joint helpers"""

    def __init__(self, g, pal):
        self.g = g
        self.pal = pal

    def part(self, name, pivot=None, parent="Body"):
        self.g.set_part(name)
        if pivot is not None:
            self.g.joints[name] = (tuple(float(v) for v in pivot), parent)

    def _add(self, d, color, n=0.03):
        g = self.g
        m = d <= 0
        if not m.any():
            return
        g.fill |= m
        g.tag[m] = g.part
        nz = g.noise(n)[m]
        if isinstance(color, T):
            g.slot[m] = color.slot
            g.shd[m] = color.k * nz
            g.col[m] = np.clip(np.array(self.pal[color.slot], np.float32)[None, :] * g.shd[m][:, None], 0, 1)
        else:
            c = np.array(color, np.float32)
            g.slot[m] = 0
            g.shd[m] = 1
            g.col[m] = np.clip(c[None, :] * nz[:, None], 0, 1)

    def box(self, c, half, color, n=0.03, rot=0.0):
        self._add(self.g.d_box(c, half, rot), color, n)

    def rbox(self, c, half, color, r=1.2, n=0.03):
        h = tuple(max(0.5, x - r) for x in half)
        self._add(self.g.d_box(c, h) - r, color, n)

    def ball(self, c, r, color, n=0.03):
        self._add(self.g.d_sphere(c, r), color, n)

    def ell(self, c, radii, color, n=0.03):
        self._add(self.g.d_ellipsoid(c, radii), color, n)

    def tube(self, pts, radii, color, n=0.03):
        d, _ = self.g.d_tube(pts, radii)
        self._add(d, color, n)

    def paint(self, d, color, n=0.03):
        """recolour voxels that are already filled (markings), never adds new ones"""
        g = self.g
        keep = g.fill.copy()
        tag = g.tag.copy()
        self._add(d, color, n)
        g.fill &= keep
        g.tag[:] = tag

    def ring(self, c, rx, ry, r, color, n=0.03, segs=20, z_wave=0.0):
        pts = [(c[0] + rx * math.cos(a), c[1] + ry * math.sin(a), c[2] + z_wave * math.sin(2 * a))
               for a in np.linspace(0, math.tau, segs + 1)]
        self.tube(pts, [r] * len(pts), color, n)

    def cut(self, d):
        self.g.cut(d)


def surf_y(c, radii, dx, dz):
    """front (-Y) surface of an ellipsoid at offset dx, dz"""
    q = 1 - (dx / radii[0]) ** 2 - (dz / radii[2]) ** 2
    return c[1] - radii[1] * math.sqrt(max(q, 0.02))


def eyes(P, head_c, head_r, dx, dz, w=1.2, h=1.6, iris=None, slit=False, lid=None):
    """big voxel eyes painted on an ellipsoid head: dark eye, optional iris ring, two highlights"""
    for sx in (-1, 1):
        x = head_c[0] + sx * dx
        y = surf_y(head_c, head_r, dx, dz)
        z = head_c[2] + dz
        if iris is not None:
            P.box((x, y + 0.4, z), (w, 0.9, h), iris, 0)
            if slit:
                P.box((x, y - 0.1, z), (0.35, 0.9, h * 0.85), BLACK, 0)
            else:
                P.box((x, y - 0.1, z - 0.2), (w * 0.62, 0.9, h * 0.7), BLACK, 0)
        else:
            P.box((x, y + 0.4, z), (w, 0.9, h), BLACK, 0)
        P.box((x + sx * 0.0 + 0.45 * w, y - 0.3, z + 0.5 * h), (0.42 * w, 0.6, 0.38 * h), WHITE, 0)
        P.box((x - 0.45 * w, y - 0.3, z - 0.55 * h), (0.22 * w, 0.6, 0.2 * h), WHITE, 0)
        if lid is not None:
            P.box((x, y - 0.1, z + h + 0.35), (w * 1.15, 0.9, 0.45), lid, 0)


def blush(P, head_c, head_r, dx, dz, color=PINK):
    for sx in (-1, 1):
        y = surf_y(head_c, head_r, dx, dz)
        P.box((head_c[0] + sx * dx, y + 0.5, head_c[2] + dz), (1.0, 0.7, 0.5), color, 0)


# ---------------------------------------------------------------- palettes (default = index 1; Config/Pets mirrors these)
PALETTES = {
    "Cat": {
        1: [rgb(226, 150, 86), rgb(150, 150, 160), rgb(56, 52, 62), rgb(236, 214, 170), rgb(150, 108, 70), rgb(112, 126, 152), rgb(246, 246, 246)],
        2: [rgb(250, 246, 236), rgb(238, 222, 190), rgb(206, 206, 212), rgb(250, 190, 120), rgb(90, 84, 92)],
        3: [rgb(210, 50, 56), rgb(40, 70, 150), rgb(30, 150, 140), rgb(230, 180, 40), rgb(130, 70, 170)],
    },
    "Rabbit": {
        1: [rgb(226, 200, 158), rgb(248, 248, 248), rgb(140, 118, 102), rgb(60, 56, 62), rgb(112, 80, 60), rgb(186, 186, 198), rgb(230, 150, 90)],
        2: [rgb(252, 250, 244), rgb(244, 230, 200), rgb(214, 214, 220), rgb(250, 214, 214)],
        3: [rgb(40, 60, 140), rgb(210, 50, 56), rgb(30, 150, 140), rgb(236, 180, 40), rgb(60, 60, 70)],
    },
    "Duck": {
        1: [rgb(248, 246, 238), rgb(240, 226, 196), rgb(180, 180, 188), rgb(150, 108, 74), rgb(74, 70, 80), rgb(246, 214, 116), rgb(124, 138, 166), rgb(190, 110, 66)],
        2: [rgb(92, 62, 42), rgb(46, 44, 52), rgb(248, 248, 248), rgb(30, 130, 130), rgb(196, 92, 52), rgb(52, 110, 74), rgb(120, 70, 150)],
        3: [rgb(206, 46, 50), rgb(40, 62, 140), rgb(30, 140, 130), rgb(246, 196, 34), rgb(120, 60, 160), rgb(56, 120, 60), rgb(54, 50, 60), rgb(246, 246, 246), rgb(240, 120, 40)],
    },
    "Monkey": {
        1: [rgb(134, 88, 56), rgb(204, 154, 72), rgb(132, 132, 138), rgb(58, 52, 52), rgb(172, 92, 50), rgb(222, 204, 164)],
        2: [rgb(238, 204, 166), rgb(242, 190, 160), rgb(214, 190, 166), rgb(246, 232, 212)],
        3: [rgb(206, 46, 50), rgb(40, 64, 140), rgb(30, 140, 130), rgb(120, 60, 160), rgb(50, 48, 56)],
    },
    "Parrot": {
        1: [rgb(38, 170, 160), rgb(212, 52, 52), rgb(42, 92, 204), rgb(122, 192, 62), rgb(242, 190, 40), rgb(132, 82, 192), rgb(246, 246, 246)],
        2: [rgb(250, 122, 92), rgb(40, 60, 170), rgb(250, 210, 50), rgb(40, 150, 80), rgb(56, 52, 64), rgb(190, 30, 60)],
        3: [rgb(246, 232, 202), rgb(252, 252, 252), rgb(246, 200, 70), rgb(250, 170, 190), rgb(150, 210, 250)],
    },
    "Dragon": {
        1: [rgb(58, 60, 146), rgb(170, 40, 52), rgb(46, 40, 58), rgb(232, 232, 242), rgb(110, 120, 142), rgb(232, 120, 50), rgb(112, 60, 162), rgb(30, 112, 152)],
        2: [rgb(242, 216, 150), rgb(246, 236, 214), rgb(200, 206, 222), rgb(250, 170, 150), rgb(180, 226, 250)],
        3: [rgb(252, 110, 90), rgb(246, 196, 60), rgb(200, 36, 50), rgb(40, 200, 200), rgb(250, 250, 250), rgb(255, 160, 40)],
    },
}


def pal_of(species, idx=(0, 0, 0)):
    p = PALETTES[species]
    return {s: p[s][idx[s - 1] % len(p[s])] for s in (1, 2, 3)}


MAIN, MAIN_D, MAIN_DD, MAIN_L = T(1), T(1, 0.72), T(1, 0.5), T(1, 1.18)
SEC, SEC_D = T(2), T(2, 0.8)
ACC, ACC_D = T(3), T(3, 0.68)


# ================================================================ CAT  (ship's cat)
def cat(st, pal):
    if st == 1:
        g = G3(46, 50, 44); P = P3(g, pal); cx = 23
        P.part("Body"); g.joints["Body"] = ((cx, 28, 11), None)
        P.ell((cx, 29, 10.5), (9, 11, 9.5), MAIN)
        P.ell((cx, 21, 9), (6.5, 4, 6.5), SEC)
        for y in (26, 30, 34):  # tabby stripes over the back
            P.paint(g.d_box((cx, y, 19), (7, 0.9, 3)), MAIN_D)
        P.ring((cx, 20, 17.5), 7.2, 5.2, 1.2, ACC)  # rope collar
        P.ball((cx, 14.6, 14.8), 1.9, BRASS, 0.01)  # bell
        P.box((cx, 12.8, 14.6), (0.4, 0.4, 0.9), IRON, 0)
        hc, hr = (cx, 16, 24), (11, 9.5, 9.5)
        P.part("Head", (cx, 20, 18))
        P.ell(hc, hr, MAIN)
        for k in range(3):
            P.paint(g.d_box((cx - 2 + k * 2, 10, 31), (0.5, 3, 1.6)), MAIN_D)
        P.ell((cx, 8.6, 20.8), (4.8, 2.4, 3.4), SEC)
        P.box((cx, 6.6, 22.6), (1.1, 0.6, 0.7), PINK, 0)
        P.box((cx, 6.7, 20.4), (0.35, 0.6, 1.0), BLACK, 0)
        P.box((cx, 6.7, 19.6), (1.4, 0.6, 0.3), BLACK, 0)
        for sx in (-1, 1):
            P.box((cx + sx * 7.5, 8.5, 21.2), (2.8, 0.3, 0.25), WHITE, 0)
            P.box((cx + sx * 7.3, 8.8, 20.0), (2.6, 0.3, 0.25), WHITE, 0)
        eyes(P, hc, hr, 4.4, 1.2, 1.5, 2.0, iris=rgb(120, 200, 90))
        blush(P, hc, hr, 7.0, -2.6)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Ear" + side, (cx + sx * 6, 17, 30.5), "Head")
            P.tube([(cx + sx * 6, 17, 30), (cx + sx * 8.6, 17.5, 37.5)], [3.0, 0.5], MAIN)
            P.tube([(cx + sx * 6.2, 15.6, 30.5), (cx + sx * 8.2, 16.4, 35.5)], [1.6, 0.3], PINK)
            P.part("LegF" + side, (cx + sx * 4.6, 21, 9))
            P.tube([(cx + sx * 4.6, 21, 9), (cx + sx * 4.6, 19.5, 3)], [2.4, 2.1], MAIN)
            P.ell((cx + sx * 4.6, 18.2, 2.2), (2.5, 3.0, 2.2), SEC)
            P.part("LegB" + side, (cx + sx * 6.5, 32, 8))
            P.ell((cx + sx * 6.8, 32, 5.5), (3.6, 5.2, 4.8), MAIN)
            P.ell((cx + sx * 6.8, 26.5, 1.6), (2.3, 3.2, 1.6), SEC)
        P.part("Tail1", (cx, 38, 6))
        P.tube([(cx, 38, 6), (cx + 4, 43, 7.5)], [2.1, 1.9], MAIN)
        P.part("Tail2", (cx + 4, 43, 7.5), "Tail1")
        P.tube([(cx + 4, 43, 7.5), (cx + 6.5, 43.5, 14), (cx + 5.5, 40, 19)], [1.9, 1.7, 1.5], MAIN)
        P.ball((cx + 5.5, 40, 19.5), 1.8, SEC)
        g.bake_ao(0.25)
        return g
    if st == 2:
        g = G3(44, 68, 52); P = P3(g, pal); cx = 22
        P.part("Body"); g.joints["Body"] = ((cx, 33, 18), None)
        P.ell((cx, 34, 18), (6.6, 13.5, 6.8), MAIN)
        P.ell((cx, 34, 14.2), (5, 10, 3.4), SEC)
        P.ell((cx, 22, 19.5), (6.2, 5.2, 6.8), SEC)
        for y in (28, 33, 38, 43):
            P.paint(g.d_box((cx, y, 25), (7.5, 1.0, 3)), MAIN_D)
        # neckerchief: ring + a triangle on the chest
        P.ring((cx, 21, 24.5), 5.6, 4.2, 1.1, ACC)
        for k in range(4):
            P.box((cx, 16.8 + k * 0.2, 22.5 - k * 1.5), (3.2 - k * 0.8, 0.8, 0.8), ACC, 0.02)
        hc, hr = (cx, 15, 29), (8.2, 7.6, 7.2)
        P.part("Head", (cx, 20, 24))
        P.ell(hc, hr, MAIN)
        P.paint(g.d_box((cx, 8, 34), (0.6, 2, 1.8)), MAIN_D)
        P.ell((cx, 8.4, 26.2), (3.8, 2.2, 2.8), SEC)
        P.box((cx, 6.4, 27.6), (0.9, 0.6, 0.6), PINK, 0)
        P.box((cx, 6.5, 25.6), (1.2, 0.6, 0.25), BLACK, 0)
        for sx in (-1, 1):
            P.box((cx + sx * 6.5, 8.2, 26.6), (2.6, 0.3, 0.22), WHITE, 0)
        eyes(P, hc, hr, 3.4, 1.4, 1.2, 1.5, iris=rgb(250, 190, 50), lid=None)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Ear" + side, (cx + sx * 4.4, 15.5, 34), "Head")
            P.tube([(cx + sx * 4.4, 15.5, 34), (cx + sx * 6.2, 16, 42)], [2.6, 0.4], MAIN)
            P.tube([(cx + sx * 4.6, 14.4, 34.5), (cx + sx * 5.9, 15.0, 40)], [1.3, 0.3], PINK)
            P.part("LegF" + side, (cx + sx * 3.8, 23, 15))
            P.tube([(cx + sx * 3.8, 23, 15), (cx + sx * 3.8, 22, 2.5)], [2.0, 1.7], MAIN)
            P.ell((cx + sx * 3.8, 20.8, 1.6), (2.1, 2.8, 1.6), SEC)
            P.part("LegB" + side, (cx + sx * 4.2, 44, 17))
            P.tube([(cx + sx * 4.2, 44, 17), (cx + sx * 4.6, 47, 9), (cx + sx * 4.2, 45.5, 2.5)], [2.8, 2.0, 1.7], MAIN)
            P.ell((cx + sx * 4.2, 44, 1.6), (2.1, 3.0, 1.6), SEC)
        P.cut(g.d_sphere((cx - 6.6, 16.5, 40.3), 1.2))  # notched ear (an old scrap)
        P.part("Tail1", (cx, 46.5, 20))
        P.tube([(cx, 46.5, 20), (cx, 53, 26)], [1.6, 1.5], MAIN)
        P.part("Tail2", (cx, 53, 26), "Tail1")
        P.tube([(cx, 53, 26), (cx + 1, 56, 34), (cx + 3, 54, 40)], [1.5, 1.4, 1.3], MAIN)
        P.ring((cx + 0.7, 55, 31), 1.9, 1.6, 0.7, ACC, segs=12)
        P.ball((cx + 3, 54, 40.5), 1.5, MAIN_D)
        g.bake_ao(0.25)
        return g
    # stage 3: Rigging Lynx
    g = G3(56, 92, 70); P = P3(g, pal); cx = 28
    P.part("Body"); g.joints["Body"] = ((cx, 46, 26), None)
    P.ell((cx, 48, 26), (9, 18.5, 9), MAIN)
    P.ell((cx, 35, 29), (9.6, 8.5, 9.6), MAIN)
    P.ell((cx, 48, 20.5), (7, 14, 4.2), SEC)
    P.ell((cx, 27.5, 28), (8.2, 5.2, 9.2), SEC)
    for y in (38, 44, 50, 56):  # lynx spots/stripes
        for sx in (-1, 1):
            P.paint(g.d_box((cx + sx * 7, y, 30), (2.6, 1.0, 1.4)), MAIN_D)
    P.paint(g.d_box((cx, 47, 35), (2.0, 16, 1.6)), MAIN_D)
    # rope bandolier across the body (rigger's coil) + collar with a brass anchor charm
    P.tube([(cx - 9.5, 30, 36), (cx, 26, 31), (cx + 9.5, 34, 22)], [1.3, 1.3, 1.3], ACC)
    P.tube([(cx + 9.5, 34, 22), (cx + 6, 44, 34), (cx - 9.5, 30, 36)], [1.3, 1.3, 1.3], ACC)
    P.ring((cx, 26, 34.5), 7.4, 5.2, 1.4, DARKLEATHER)
    P.box((cx, 20.4, 31.5), (0.5, 0.6, 2.6), BRASS, 0)
    P.box((cx, 20.4, 33.4), (1.8, 0.6, 0.45), BRASS, 0)
    P.tube([(cx - 2.2, 20.4, 29.6), (cx, 20.4, 28.6), (cx + 2.2, 20.4, 29.6)], [0.5, 0.5, 0.5], BRASS)
    hc, hr = (cx, 19, 41), (9.4, 8.6, 8.0)
    P.part("Head", (cx, 25, 36))
    P.ell(hc, hr, MAIN)
    for sx in (-1, 1):  # cheek ruff
        for k in range(3):
            P.tube([(cx + sx * 7.5, 21, 38 - k * 1.8), (cx + sx * (11 + k), 22, 35 - k * 2.6)], [2.2, 0.4], SEC)
    P.ell((cx, 11.6, 37.6), (4.6, 2.8, 3.4), SEC)
    P.box((cx, 9.3, 39.4), (1.2, 0.6, 0.8), rgb(80, 50, 60), 0)
    P.box((cx, 9.4, 37.0), (1.6, 0.6, 0.3), BLACK, 0)
    P.paint(g.d_box((cx, 11, 47), (0.6, 3, 2.4)), MAIN_D)
    for sx in (-1, 1):
        P.box((cx + sx * 8.5, 11.2, 38.0), (3.4, 0.3, 0.25), WHITE, 0)
    eyes(P, hc, hr, 4.0, 1.6, 1.4, 1.5, iris=AMBER, slit=True, lid=MAIN_DD)
    for sx in (-1, 1):
        side = "L" if sx < 0 else "R"
        P.part("Ear" + side, (cx + sx * 5.4, 20, 47.5), "Head")
        P.tube([(cx + sx * 5.4, 20, 47.5), (cx + sx * 7.2, 21, 56)], [3.0, 0.6], MAIN)
        P.tube([(cx + sx * 5.6, 18.6, 48), (cx + sx * 6.9, 19.4, 54)], [1.5, 0.3], PINK)
        P.tube([(cx + sx * 7.2, 21, 56), (cx + sx * 7.6, 21, 61)], [0.7, 0.3], BLACK)
        P.part("LegF" + side, (cx + sx * 5.5, 31, 23))
        P.tube([(cx + sx * 5.5, 31, 23), (cx + sx * 5.8, 29, 4)], [4.0, 3.2], MAIN)
        P.ell((cx + sx * 5.8, 27, 2.4), (3.2, 4.2, 2.4), SEC)
        P.part("LegB" + side, (cx + sx * 6, 60, 25))
        P.tube([(cx + sx * 6, 60, 25), (cx + sx * 6.8, 65, 13), (cx + sx * 6, 63, 4)], [4.8, 3.6, 3.0], MAIN)
        P.ell((cx + sx * 6, 61, 2.4), (3.2, 4.4, 2.4), SEC)
    P.part("Tail1", (cx, 65, 31))
    P.tube([(cx, 65, 31), (cx, 72, 35)], [2.6, 2.4], MAIN)
    P.part("Tail2", (cx, 72, 35), "Tail1")
    P.tube([(cx, 72, 35), (cx, 79, 32), (cx + 1, 84, 26)], [2.4, 2.2, 2.0], MAIN)
    P.ring((cx, 74.5, 34.6), 2.9, 2.0, 0.9, ACC, segs=14)
    P.ball((cx + 1, 84.5, 25.5), 2.2, BLACK)
    g.bake_ao(0.25)
    return g


# ================================================================ RABBIT  (the lookout hare)
def rabbit(st, pal):
    if st == 1:
        g = G3(42, 44, 52); P = P3(g, pal); cx = 21
        P.part("Body"); g.joints["Body"] = ((cx, 25, 10), None)
        P.ell((cx, 25, 10), (9, 10, 9.5), MAIN)
        P.ell((cx, 18.4, 9), (6, 3.6, 6.6), SEC)
        hc, hr = (cx, 15, 21), (8.6, 7.6, 7.6)
        P.part("Head", (cx, 19, 16))
        P.ell(hc, hr, MAIN)
        for sx in (-1, 1):
            P.ell((cx + sx * 3.4, 9.2, 18.2), (3.4, 2.4, 3.0), SEC)
        P.box((cx, 7.0, 20.0), (1.0, 0.6, 0.7), PINK, 0)
        P.box((cx, 7.6, 16.6), (0.9, 0.5, 1.0), WHITE, 0)
        eyes(P, hc, hr, 4.0, 1.2, 1.4, 1.9)
        blush(P, hc, hr, 6.2, -2.4)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Ear" + side, (cx + sx * 3.2, 16, 27), "Head")
            P.tube([(cx + sx * 3.2, 16, 27), (cx + sx * 4.2, 17, 37), (cx + sx * 4.6, 18.5, 45)], [2.2, 2.6, 1.6], MAIN)
            P.tube([(cx + sx * 3.4, 14.8, 29), (cx + sx * 4.3, 15.6, 38)], [1.0, 1.2], PINK)
            P.paint(g.d_box((cx + sx * 4.6, 18.5, 44), (3, 3, 2.6)), MAIN_DD)
            P.part("LegF" + side, (cx + sx * 3.6, 16, 7))
            P.ell((cx + sx * 3.6, 12.6, 2.0), (1.8, 2.4, 2.0), SEC)
            P.part("LegB" + side, (cx + sx * 6.5, 27, 8))
            P.ell((cx + sx * 6.6, 27.5, 6), (3.6, 5.2, 4.6), MAIN)
            P.ell((cx + sx * 6.4, 22.5, 1.8), (2.4, 5.4, 1.8), SEC)
        P.part("EarL")
        P.ring((cx - 4.2, 17.3, 38), 2.6, 1.6, 0.7, ACC, segs=12)  # signal ribbon knot
        P.box((cx - 6.6, 17.3, 37), (1.4, 0.5, 1.6), ACC, 0.01)
        P.part("Tail", (cx, 34, 9))
        P.ball((cx, 35.5, 9), 3.4, SEC)
        g.bake_ao(0.25)
        return g
    if st == 2:
        g = G3(48, 58, 64); P = P3(g, pal); cx = 24
        P.part("Body"); g.joints["Body"] = ((cx, 30, 15), None)
        P.ell((cx, 30, 15), (7.6, 10.5, 10.5), MAIN)
        P.ell((cx, 22.5, 16), (5.4, 3.6, 8), SEC)
        # sailor collar: square flap on the back + stripe, knot in front
        P.box((cx, 27.5, 25.2), (6.6, 4.4, 0.8), ACC, 0.01)
        P.box((cx, 27.5, 25.9), (5.6, 3.4, 0.2), WHITE, 0)
        P.box((cx, 27.5, 26.1), (4.6, 2.4, 0.2), ACC, 0)
        P.ring((cx, 22, 24), 5.4, 4.2, 0.9, ACC)
        P.box((cx, 17.6, 22.4), (1.4, 0.8, 1.2), ACC, 0.01)
        for sx in (-1, 1):
            P.box((cx + sx * 1.2, 17.8, 19.6), (0.7, 0.6, 2.2), ACC, 0.01)
        hc, hr = (cx, 18, 30), (7.0, 7.4, 7.0)
        P.part("Head", (cx, 22, 24))
        P.ell(hc, hr, MAIN)
        for sx in (-1, 1):
            P.ell((cx + sx * 2.8, 11.6, 27.6), (2.9, 2.2, 2.6), SEC)
        P.box((cx, 10.2, 29.2), (0.9, 0.6, 0.6), PINK, 0)
        P.box((cx, 10.8, 26.4), (0.8, 0.5, 0.9), WHITE, 0)
        eyes(P, hc, hr, 3.2, 1.4, 1.2, 1.6)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Ear" + side, (cx + sx * 2.8, 20, 36), "Head")
            if sx < 0:  # the left ear folds over: a lop tip
                P.tube([(cx - 2.8, 20, 36), (cx - 4.2, 22, 46), (cx - 10.5, 23, 47.5)], [2.0, 2.3, 1.5], MAIN)
                P.tube([(cx - 3.0, 18.8, 37), (cx - 4.2, 20.6, 45)], [0.9, 1.0], PINK)
                P.ring((cx - 5.4, 22.2, 46.4), 1.6, 2.6, 0.7, ACC, segs=12)
            else:
                P.tube([(cx + 2.8, 20, 36), (cx + 4, 22, 46), (cx + 5, 24, 55)], [2.0, 2.4, 1.4], MAIN)
                P.tube([(cx + 3.0, 18.8, 37), (cx + 4, 20.6, 46)], [0.9, 1.1], PINK)
                P.paint(g.d_box((cx + 5, 24, 54), (3, 3, 2.4)), MAIN_DD)
            P.part("LegF" + side, (cx + sx * 3, 21, 14))
            P.tube([(cx + sx * 3, 21, 14), (cx + sx * 3, 18.5, 2.5)], [1.7, 1.4], MAIN)
            P.ell((cx + sx * 3, 17.4, 1.6), (1.7, 2.4, 1.6), SEC)
            P.part("LegB" + side, (cx + sx * 6, 33, 12))
            P.ell((cx + sx * 6.2, 34, 8.5), (3.6, 7, 6.2), MAIN)
            P.ell((cx + sx * 6.2, 27, 1.8), (2.4, 6.8, 1.8), SEC)
        P.part("Tail", (cx, 40, 11))
        P.ball((cx, 41.5, 11), 2.9, SEC)
        g.bake_ao(0.25)
        return g
    # stage 3: Gale Hare
    g = G3(54, 84, 76); P = P3(g, pal); cx = 27
    P.part("Body"); g.joints["Body"] = ((cx, 43, 22), None)
    P.ell((cx, 44, 22), (8.2, 16, 9.6), MAIN)
    P.ell((cx, 30, 24.5), (7.2, 6.4, 8.4), SEC)
    P.ell((cx, 46, 15.5), (6, 12, 3.6), SEC)
    P.ring((cx, 30, 31), 6.6, 4.8, 1.2, ACC)
    # signal pennant streaming back from the collar: chequered flag strip
    for k in range(9):
        y = 32 + k * 3.2
        z = 33.5 + math.sin(k * 0.9) * 1.3 - k * 0.25
        col = ACC if k % 2 == 0 else SEC
        P.box((cx + 0.5, y, z), (0.45, 1.7, 2.2 - k * 0.12), col, 0.01)
    hc, hr = (cx, 20, 37), (7.6, 9.2, 7.0)
    P.part("Head", (cx, 26, 31))
    P.ell(hc, hr, MAIN)
    P.ell((cx, 12.4, 34.0), (4.6, 3.0, 3.6), SEC)
    P.box((cx, 10.2, 35.8), (1.0, 0.6, 0.7), PINK, 0)
    P.box((cx, 10.9, 32.2), (0.9, 0.5, 1.0), WHITE, 0)
    eyes(P, hc, hr, 3.6, 1.8, 1.3, 1.6, iris=rgb(150, 90, 50), lid=MAIN_D)
    for sx in (-1, 1):
        side = "L" if sx < 0 else "R"
        P.part("Ear" + side, (cx + sx * 3, 24, 42.5), "Head")
        P.tube([(cx + sx * 3, 24, 42.5), (cx + sx * 5, 32, 53), (cx + sx * 6, 43, 59)], [2.2, 2.8, 1.5], MAIN)
        P.tube([(cx + sx * 3.2, 23.6, 44.6), (cx + sx * 4.9, 30.6, 54.2)], [1.0, 1.3], PINK)
        P.paint(g.d_box((cx + sx * 6, 43, 59), (3.4, 4, 3)), MAIN_DD)
        P.part("LegF" + side, (cx + sx * 3.6, 30, 18))
        P.tube([(cx + sx * 3.6, 30, 18), (cx + sx * 3.6, 27, 2.6)], [2.2, 1.7], MAIN)
        P.ell((cx + sx * 3.6, 25.8, 1.8), (2.1, 3.0, 1.8), SEC)
        P.part("LegB" + side, (cx + sx * 6.6, 50, 19))
        P.ell((cx + sx * 6.8, 52, 15), (4.2, 8.4, 8.0), MAIN)
        P.tube([(cx + sx * 6.8, 57, 11), (cx + sx * 6.6, 59, 4)], [2.6, 2.0], MAIN)
        P.ell((cx + sx * 6.6, 52, 1.8), (2.6, 8.2, 1.8), SEC)
        P.rbox((cx + sx * 7.6, 47.0, 14.5), (1.0, 2.4, 2.6), LEATHER, 0.6)
        P.box((cx + sx * 8.4, 47.0, 14.5), (0.4, 0.6, 0.6), BRASS, 0)
    P.part("Tail", (cx, 59, 22))
    P.ball((cx, 60.5, 23), 3.2, SEC)
    g.bake_ao(0.25)
    return g


# ================================================================ DUCK  (harbour runner)
def webfoot(P, x, y, z, s, col=ORANGE):
    P.box((x, y - 1.8 * s, z), (2.3 * s, 2.6 * s, 0.6 * s), col, 0.01)
    for k in (-1, 0, 1):
        P.box((x + k * 1.6 * s, y - 4.2 * s, z), (0.45 * s, 0.9 * s, 0.6 * s), rgb(220, 130, 30), 0)


# ---- duck looks (owner, 11 Dec 2026): head = body colour; a random hat, neckwear and face marking per duck.
# Rolled once like the palette and saved on the pet (pal.hat / pal.neck / pal.mark, indices into these lists).
# Our own pirate-sea set: nothing copied from the mood reference.
DUCK_HATS = ["none", "tricorn", "beanie", "bandana", "goggles", "captain", "sou'wester"]
DUCK_NECKS = ["none", "scarf", "shells", "rope"]
DUCK_MARKS = ["plain", "eyestripe", "mask", "spots", "blaze", "cheeks", "eyering"]
FELT = rgb(44, 40, 50)
GLASS = rgb(150, 214, 226)
LENS = rgb(44, 120, 140)


def head_ring(hc, hr, zr, pad=0.5):
    """radii of the head ellipsoid's cross-section at height zr (+ pad), so straps hug the head"""
    k = math.sqrt(max(0.05, 1 - ((zr - hc[2]) / hr[2]) ** 2))
    return hr[0] * k + pad, hr[1] * k + pad


def _clip_below(g, d, zb):
    """keep an SDF only above height zb (hats sit on the head, never over the eyes)"""
    return np.maximum(d, zb - g.P[..., 2])


def duck_marks(P, hc, hr, s, mark, ez, edx):
    """face marking in the marking colour (slot 2), painted on the head before the eyes"""
    g, x, y, z = P.g, hc[0], hc[1], hc[2]
    M = T(2)
    if mark == "eyestripe":
        P.paint(g.d_box((x, y + 1, ez), (hr[0] + 1, hr[1] + 1, 0.8 * s)), M)
    elif mark == "mask":
        P.paint(g.d_box((x, y - hr[1] * 0.45, ez), (hr[0] + 1, hr[1] * 0.6, 1.9 * s)), M)
    elif mark == "spots":
        for sx in (-1, 1):
            for d in ((0.9, -0.25, -0.35), (0.8, 0.3, -0.1), (0.85, 0.05, 0.45), (0.6, 0.6, 0.3)):
                v = np.array((sx * d[0], d[1], d[2]), np.float32)
                v /= np.linalg.norm(v)
                P.paint(g.d_sphere((x + hr[0] * v[0], y + hr[1] * v[1], z + hr[2] * v[2]), 1.5 * s), M)
    elif mark == "blaze":
        P.paint(g.d_box((x, y, z + hr[2] * 0.55), (1.3 * s, hr[1] + 1, hr[2] * 0.6)), M)
    elif mark == "cheeks":
        for sx in (-1, 1):
            P.paint(g.d_sphere((x + sx * hr[0] * 0.85, y - hr[1] * 0.25, z - 1.4 * s), 2.6 * s), M)
    elif mark == "eyering":
        for sx in (-1, 1):
            P.paint(g.d_box((x + sx * edx, surf_y(hc, hr, edx, ez - z) + 0.6, ez), (2.0 * s, 1.4, 2.4 * s)), M)


def duck_hat(P, hc, hr, s, hat, hb):
    """headgear on the Head part; hb = lowest height (just above the eyes)"""
    g, x, y, z = P.g, hc[0], hc[1], hc[2]
    top = z + hr[2]
    A, AD, AL = T(3), T(3, 0.7), T(3, 1.25)
    if hat == "tricorn":
        # felt crown + a three-point brim, point to the front, trim in the accessory colour
        P.ell((x, y + 0.4 * s, top + 0.6 * s), (4.4 * s, 4.6 * s, 2.6 * s), FELT, 0.01)
        tri = [(x, y - 7.2 * s, top - 0.2 * s), (x - 7.0 * s, y + 4.8 * s, top + 0.8 * s),
               (x + 7.0 * s, y + 4.8 * s, top + 0.8 * s), (x, y - 7.2 * s, top - 0.2 * s)]
        P.ell((x, y + 0.2 * s, top - 0.4 * s), (6.0 * s, 6.2 * s, 0.7 * s), FELT, 0.01)
        P.tube(tri, [1.0 * s] * 4, A, 0.01)
        P.ring((x, y + 0.4 * s, top - 0.1 * s), 4.5 * s, 4.7 * s, 0.6 * s, AD, segs=16)
    elif hat == "beanie":
        d = _clip_below(g, g.d_ellipsoid((x, y + 0.3, z), (hr[0] + 0.7, hr[1] + 0.7, hr[2] + 1.2)), hb + 1.0 * s)
        P._add(d, A, 0.05)
        rx, ry = head_ring(hc, hr, hb + 1.0 * s, 0.6)
        P.ring((x, y, hb + 1.0 * s), rx, ry, 0.9 * s, AD, segs=18)
        P.ball((x, y + 0.6, top + 2.2 * s), 1.9 * s, WHITE, 0.02)
    elif hat == "bandana":
        d = _clip_below(g, g.d_ellipsoid((x, y + 0.5, z), (hr[0] + 0.6, hr[1] * 0.95 + 0.6, hr[2] + 0.6)), hb + 0.6 * s)
        P._add(d, A, 0.02)
        for (dx, dy) in ((-0.5, -0.4), (0.4, -0.1), (-0.2, 0.4), (0.6, 0.5), (0.0, 0.0)):
            P.paint(g.d_sphere((x + dx * hr[0], y + dy * hr[1], top + 0.2), 0.8 * s), WHITE, 0)
        bk = y + hr[1] * 0.95
        P.ball((x, bk + 0.4 * s, hb + 1.6 * s), 1.3 * s, AD, 0.02)
        for sx in (-1, 1):
            P.tube([(x, bk + 0.6 * s, hb + 1.4 * s), (x + sx * 1.8 * s, bk + 3.0 * s, hb - 1.6 * s)], [0.9 * s, 0.5 * s], A, 0.02)
    elif hat == "goggles":
        # brass diving goggles pushed up on the forehead (owner fix 11 Dec: two BIG round lenses, a clear brass rim,
        # a dark strap round the head; nothing else, it read as clutter on a grey duck)
        zb = hb + 1.6 * s
        rx, ry = head_ring(hc, hr, zb, 0.3)
        P.ring((x, y, zb), rx, ry, 0.95 * s, DARKLEATHER, segs=22)
        lr = 2.7 * s
        for sx in (-1, 1):
            gx = x + sx * 3.0 * s
            gy = surf_y(hc, hr, 3.0 * s, zb - z) - 0.8 * s
            gz = zb + 0.8 * s
            # voxel-round lens: brass octagon cup, dark-teal glass set into it, one glint
            P.rbox((gx, gy, gz), (lr, 1.1 * s, lr), BRASS, 0.42 * lr, 0.0)
            P.rbox((gx, gy - 0.9 * s, gz), (lr * 0.66, 0.5 * s, lr * 0.66), LENS, 0.3 * lr, 0.0)
            P.box((gx - 0.6 * s, gy - 1.3 * s, gz + 0.6 * s), (0.45 * s, 0.3 * s, 0.45 * s), WHITE, 0)
        P.tube([(x - 0.6 * s, surf_y(hc, hr, 0, zb - z) - 0.9 * s, zb + 0.6 * s),
                (x + 0.6 * s, surf_y(hc, hr, 0, zb - z) - 0.9 * s, zb + 0.6 * s)], [0.7 * s, 0.7 * s], BRASS, 0.0)
    elif hat == "captain":
        P.ell((x, y + 0.2 * s, top + 1.0 * s), (hr[0] * 0.9, hr[1] * 0.85, 2.3 * s), WHITE, 0.01)
        rx, ry = head_ring(hc, hr, top - 0.4 * s, 0.4)
        P.ring((x, y + 0.2 * s, top - 0.4 * s), max(rx, hr[0] * 0.8), max(ry, hr[1] * 0.75), 0.9 * s, A, segs=18)
        P.ell((x, y - hr[1] * 0.78, top - 0.9 * s), (3.6 * s, 2.6 * s, 0.55 * s), FELT, 0.01)
        P.box((x, y - hr[1] * 0.72, top + 0.0 * s), (0.8 * s, 0.6, 0.8 * s), BRASS, 0)
    elif hat == "sou'wester":
        # oilskin storm hat (owner fix 11 Dec: read as a beret): round crown, SHORT front brim, LONG back brim that
        # slopes down over the nape; fisherman yellow by default (Pets.RollPalette), any accessory colour if rolled
        hy = y + 0.4 * s
        P.ell((x, hy, top + 0.4 * s), (hr[0] * 0.9, hr[1] * 0.88, 3.0 * s), A, 0.02)
        P.ring((x, hy, top - 0.9 * s), hr[0] * 0.92, hr[1] * 0.9, 0.55 * s, AD, segs=18)
        zb = top - 1.5 * s
        front = y - hr[1] - 1.2 * s
        P.ell((x, y - hr[1] * 0.5, zb), (hr[0] + 0.6 * s, hr[1] * 0.5 + 0.4 * s, 0.5 * s), AL, 0.01)  # short peak
        # back brim: a curtain that leaves the crown behind and hangs down over the nape, wider at the bottom
        for k, t in enumerate(np.linspace(0, 1, 7)):
            by = y + hr[1] * (0.55 + 0.42 * math.sin(t * 1.4)) + 0.8 * s
            bz = zb - 7.5 * s * t
            P.ell((x, by, bz), (hr[0] * (0.85 + 0.35 * t) + 1.0 * s, 1.2 * s, 1.6 * s), A if k % 3 else AL, 0.01)
        _ = front


def duck_neck(P, c, rx, ry, s, neck):
    """neckwear ring centred at c (horizontal), front = -Y"""
    g = P.g
    A, AD = T(3), T(3, 0.7)
    if neck == "scarf":
        P.ring(c, rx, ry, 1.0 * s, A, segs=16)
        fy = c[1] - ry
        P.tube([(c[0], fy - 0.4 * s, c[2]), (c[0], fy - 0.9 * s, c[2] - 3.0 * s)], [1.8 * s, 0.4 * s], A, 0.02)
        P.ball((c[0], fy - 0.6 * s, c[2] + 0.2 * s), 1.1 * s, AD, 0.02)
    elif neck == "shells":
        # owner fix 11 Dec (read as pink specks): BIG shell beads in a clear ring all round the neck, ivory + accessory
        # colour, one scallop shell at the front
        P.ring(c, rx + 0.3 * s, ry + 0.3 * s, 0.45 * s, DARKLEATHER, segs=18)
        n = 8
        for k in range(n):
            ang = -math.pi / 2 + (k + 0.5) / n * math.tau
            px, py = c[0] + (rx + 1.0 * s) * math.cos(ang), c[1] + (ry + 1.0 * s) * math.sin(ang)
            P.rbox((px, py, c[2] - 0.2 * s), (1.35 * s, 1.35 * s, 1.6 * s), IVORY if k % 2 else A, 0.6 * s, 0.0)
        fy = c[1] - ry - 1.6 * s
        P.ell((c[0], fy, c[2] - 2.2 * s), (2.4 * s, 1.0 * s, 2.2 * s), IVORY, 0.0)
        for dx in (-1.2, 0, 1.2):
            P.box((c[0] + dx * s, fy - 0.9 * s, c[2] - 2.0 * s), (0.25 * s, 0.4 * s, 1.6 * s), A, 0)
    elif neck == "rope":
        n = 14
        for k in range(n):
            a0, a1 = k / n * math.tau, (k + 1) / n * math.tau
            P.tube([(c[0] + rx * math.cos(a0), c[1] + ry * math.sin(a0), c[2]),
                    (c[0] + rx * math.cos(a1), c[1] + ry * math.sin(a1), c[2])], [0.8 * s, 0.8 * s],
                   rgb(214, 186, 130) if k % 2 else rgb(176, 146, 96), 0.01)
        P.box((c[0], c[1] - ry - 0.2 * s, c[2] - 1.6 * s), (1.0 * s, 0.6 * s, 1.6 * s), BRASS, 0)


def duck_look(pal):
    lk = pal.get("look", {})

    def pick(lst, i):
        return "skip" if i < 0 else lst[i % len(lst)]
    return pick(DUCK_HATS, lk.get("hat", 0)), pick(DUCK_NECKS, lk.get("neck", 0)), pick(DUCK_MARKS, lk.get("mark", 0))


def duck(st, pal):
    hat, neck, mark = duck_look(pal)
    if st == 1:
        g = G3(42, 44, 44); P = P3(g, pal); cx = 21
        P.part("Body"); g.joints["Body"] = ((cx, 25, 9), None)
        P.ell((cx, 25, 9.5), (8, 10, 8), T(1, 1.0))
        P.ell((cx, 19.5, 8.5), (5.6, 4, 6), T(1, 1.12))
        hc, hr = (cx, 15, 20), (7.2, 7.0, 6.6)
        s = hr[0] / 7.2
        P.part("Head", (cx, 19, 14))
        P.ell(hc, hr, T(1, 1.04))
        duck_marks(P, hc, hr, s, mark, hc[2] + 1.4, 3.6)
        P.rbox((cx, 7.8, 18.6), (3.4, 2.8, 1.4), ORANGE, 0.8, 0.01)
        P.box((cx, 6.6, 17.4), (2.8, 1.4, 0.35), rgb(220, 120, 30), 0)
        eyes(P, hc, hr, 3.6, 1.4, 1.2, 1.6)
        blush(P, hc, hr, 5.4, -1.6)
        P.part("Hat", hc, "Head")  # hats + neckwear are their own parts: the game keeps only the rolled ones
        if hat == "none":  # a downy tuft when bare-headed
            for k in (-1, 1):
                P.tube([(cx + k * 0.8, 16, 26), (cx + k * 1.8, 17.5, 30)], [0.9, 0.4], T(1, 0.8))
        duck_hat(P, hc, hr, s, hat, hc[2] + 1.4 + 1.6 + 0.4)
        P.part("Collar", (cx, 18.5, 13.4), "Body")
        duck_neck(P, (cx, 18.5, 13.4), 5.6, 4.6, 0.85, neck)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Wing" + side, (cx + sx * 7, 23, 12))
            P.ell((cx + sx * 8.0, 26, 10.5), (1.8, 5, 3.6), T(1, 0.9))
            P.part("Leg" + side, (cx + sx * 3.6, 24, 3))
            P.tube([(cx + sx * 3.6, 24, 3), (cx + sx * 3.6, 23, 1)], [1.0, 0.9], ORANGE)
            webfoot(P, cx + sx * 3.6, 22.5, 0.6, 0.85)
        P.part("Tail", (cx, 33, 11))
        P.ell((cx, 34.5, 13), (2.4, 2.4, 2.6), T(1, 0.95))
        g.bake_ao(0.25)
        return g
    if st == 2:
        g = G3(50, 60, 60); P = P3(g, pal); cx = 25
        P.part("Body"); g.joints["Body"] = ((cx, 31, 17), None)
        P.ell((cx, 32, 17), (9, 13, 9), MAIN)
        P.ell((cx, 21.5, 18), (7.4, 5.8, 7.6), T(1, 1.1))
        # cork life-ring round the waist, four colour bands
        n = 16
        for k in range(n):
            a0, a1 = k / n * math.tau, (k + 1) / n * math.tau
            p0 = (cx + 11 * math.cos(a0), 31 + 14 * math.sin(a0), 13.5)
            p1 = (cx + 11 * math.cos(a1), 31 + 14 * math.sin(a1), 13.5)
            P.tube([p0, p1], [2.3, 2.3], rgb(214, 52, 52) if (k // 2) % 2 == 0 else WHITE, 0.01)
        P.part("Neck", (cx, 22, 23))
        P.tube([(cx, 22, 22), (cx, 18, 31)], [4.0, 3.8], MAIN)
        P.part("Collar", (cx, 20.6, 25.0), "Neck")
        duck_neck(P, (cx, 20.6, 25.0), 4.5, 4.2, 1.0, neck)
        hc, hr = (cx, 15, 35), (6.0, 7.0, 5.6)
        s = hr[0] / 6.4
        P.part("Head", (cx, 18, 31), "Neck")
        P.ell(hc, hr, MAIN)
        duck_marks(P, hc, hr, s, mark, hc[2] + 1.2, 3.2)
        P.rbox((cx, 6.2, 33.6), (2.9, 3.6, 1.3), ORANGE, 0.8, 0.01)
        P.box((cx, 4.4, 34.2), (1.6, 1.0, 0.7), rgb(60, 50, 40), 0)
        eyes(P, hc, hr, 3.2, 1.2, 1.0, 1.3)
        P.part("Hat", hc, "Head")
        duck_hat(P, hc, hr, s, hat, hc[2] + 1.2 + 1.3 + 0.4)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Wing" + side, (cx + sx * 7.5, 26, 21))
            P.ell((cx + sx * 8.6, 33, 19.5), (2.2, 10, 5.6), T(1, 0.84))
            P.box((cx + sx * 10.4, 35, 18.5), (0.7, 2.6, 1.6), T(2), 0)
            P.ell((cx + sx * 8.8, 42.5, 19.5), (1.4, 2.8, 3.0), T(1, 0.6), 0.01)
            P.part("Leg" + side, (cx + sx * 4, 33, 9))
            P.tube([(cx + sx * 4, 33, 9), (cx + sx * 4, 31, 1.5)], [1.4, 1.2], ORANGE)
            webfoot(P, cx + sx * 4, 30.5, 0.6, 1.0)
        P.part("Tail", (cx, 44, 19))
        P.tube([(cx, 44, 19), (cx, 47, 22), (cx, 46, 25.5)], [2.0, 1.5, 0.9], T(1, 0.9))
        g.bake_ao(0.25)
        return g
    # stage 3: Galleon Drake (ground mount)
    g = G3(66, 96, 76); P = P3(g, pal); cx = 33
    P.part("Body"); g.joints["Body"] = ((cx, 50, 25.0), None)
    P.ell((cx, 51, 25.0), (14, 22, 13), MAIN)
    P.ell((cx, 33, 25.0), (12, 9.5, 12), T(1, 1.08))
    P.ell((cx, 51, 16.0), (11, 16, 5), T(1, 1.14))
    # saddle: blanket in the accessory colour, leather seat, cantle, brass pommel, girth, stirrups
    P.rbox((cx, 49, 37.0), (12.5, 11.5, 1.6), ACC_D, 0.8)
    P.rbox((cx, 49, 39.0), (9, 9, 2.4), LEATHER, 1.2)
    P.rbox((cx, 57.4, 42.0), (8, 1.8, 3.6), LEATHER, 0.8)
    P.rbox((cx, 40.6, 41.6), (2.8, 1.6, 2.8), BRASS, 0.8, 0.01)
    P.tube([(cx - 14.2, 48, 33.0), (cx - 14.6, 48, 23.0), (cx - 10, 48, 13.0), (cx, 48, 11.4), (cx + 10, 48, 13.0), (cx + 14.6, 48, 23.0), (cx + 14.2, 48, 33.0)], [0.8] * 7, DARKLEATHER)
    for sx in (-1, 1):
        P.tube([(cx + sx * 12.5, 48, 38.0), (cx + sx * 15.2, 47, 28.0)], [0.5, 0.5], DARKLEATHER)
        P.box((cx + sx * 15.2, 47, 26.6), (0.6, 2.0, 0.6), BRASS, 0)
    P.part("Neck", (cx, 33, 33.0))
    P.tube([(cx, 33, 31.0), (cx, 25, 45.0), (cx, 23, 52.0)], [6.2, 5.2, 5.0], MAIN)
    P.part("Collar", (cx, 28.6, 39.0), "Neck")
    duck_neck(P, (cx, 28.6, 39.0), 6.1, 5.6, 1.4, neck)
    P.part("Neck")
    hc, hr = (cx, 19, 56.0), (8, 10, 7.4)
    s = hr[0] / 6.4
    P.part("Head", (cx, 23, 51.0), "Neck")
    P.ell(hc, hr, MAIN)
    duck_marks(P, hc, hr, s, mark, hc[2] + 1.6, 4.4)
    P.rbox((cx, 6.6, 54.2), (3.9, 5.2, 1.8), ORANGE, 1.0, 0.01)
    P.box((cx, 2.6, 54.8), (2.2, 1.4, 1.0), rgb(60, 50, 40), 0)
    P.box((cx, 7.5, 52.6), (3.4, 4.6, 0.5), rgb(220, 120, 30), 0)
    eyes(P, hc, hr, 4.4, 1.6, 1.2, 1.4, lid=MAIN_D)
    P.part("Hat", hc, "Head")
    duck_hat(P, hc, hr, s, hat, hc[2] + 1.6 + 1.4 + 0.8)
    P.part("Head")
    # reins from the bill to the pommel
    for sx in (-1, 1):
        P.tube([(cx + sx * 3.8, 9, 53.6), (cx + sx * 5, 22, 47.0), (cx + sx * 2.6, 40, 42.0)], [0.4, 0.4, 0.4], DARKLEATHER)
    for sx in (-1, 1):
        side = "L" if sx < 0 else "R"
        P.part("Wing" + side, (cx + sx * 12, 40, 30.0))
        P.ell((cx + sx * 13.6, 53, 27.0), (3.2, 17, 8.6), T(1, 0.84))
        P.box((cx + sx * 16.2, 56, 26.0), (0.9, 4, 2.4), T(2), 0)
        P.ell((cx + sx * 13.8, 68, 27.0), (2.2, 4.0, 5.0), T(1, 0.58), 0.01)
        P.part("Leg" + side, (cx + sx * 7.5, 56, 17))
        P.ell((cx + sx * 7.5, 56, 15), (4.6, 5.6, 5.4), MAIN)
        P.tube([(cx + sx * 7.5, 56, 11), (cx + sx * 7.5, 54, 2)], [3.0, 2.6], ORANGE)
        webfoot(P, cx + sx * 7.5, 53, 0.9, 1.8)
    # rudder tail: a flat upright fan + a curl
    P.part("Tail", (cx, 70, 29.0))
    P.ell((cx, 75, 33.0), (1.4, 7.0, 8.8), T(1, 0.74), 0.02)
    P.box((cx, 82, 32.0), (1.4, 0.6, 8.6), BRASS, 0)
    P.tube([(cx, 72, 37.0), (cx, 75, 43.0), (cx, 72, 46.0)], [1.2, 1.0, 0.7], T(1, 0.9))
    g.bake_ao(0.25)
    return g


# ================================================================ MONKEY  (powder monkey)
def monkey(st, pal):
    if st == 1:
        g = G3(48, 42, 50); P = P3(g, pal); cx = 24
        P.part("Body"); g.joints["Body"] = ((cx, 22, 12), None)
        P.ell((cx, 22, 12), (6.6, 5.6, 7.8), MAIN)
        P.ell((cx, 18, 11.5), (4.6, 2.6, 5.6), SEC)
        P.tube([(cx - 5.4, 17.6, 18), (cx + 6.2, 18.2, 8.6)], [0.7, 0.7], LEATHER)  # pouch strap
        hc, hr = (cx, 18, 26), (8.6, 7.6, 7.6)
        P.part("Head", (cx, 21, 19))
        P.ell(hc, hr, MAIN)
        P.ell((cx, 12.5, 25), (6.2, 2.8, 5.6), SEC)
        P.paint(g.d_ellipsoid((cx, 18.5, 32), (7.4, 7.2, 3.4)), MAIN_DD)  # capuchin cap
        P.box((cx, 10.1, 22.4), (1.4, 0.6, 0.3), rgb(120, 60, 50), 0)
        for sx in (-1, 1):
            P.box((cx + sx * 0.7, 10.0, 24.6), (0.3, 0.6, 0.3), BLACK, 0)
            P.ell((cx + sx * 9.2, 19, 26), (1.6, 2.2, 2.8), SEC)
        eyes(P, hc, hr, 3.2, 1.8, 1.3, 1.6)
        blush(P, hc, hr, 5.8, -1.0)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Arm" + side, (cx + sx * 6, 21, 17))
            P.tube([(cx + sx * 6, 21, 17), (cx + sx * 8.6, 19, 10.5), (cx + sx * 8.2, 15.6, 5.8)], [1.8, 1.6, 1.5], MAIN)
            P.ball((cx + sx * 8.2, 15, 5), 1.8, SEC)
            P.part("Leg" + side, (cx + sx * 3.6, 23, 6.5))
            P.tube([(cx + sx * 3.6, 23, 6.5), (cx + sx * 4, 20, 1.8)], [2.1, 1.8], MAIN)
            P.ell((cx + sx * 4, 18.8, 1.4), (1.9, 2.8, 1.4), SEC)
        P.part("Body")
        P.rbox((cx + 6.8, 20, 8.6), (2.2, 1.9, 2.4), ACC, 0.9)  # powder pouch
        P.box((cx + 6.8, 18.0, 9.6), (2.3, 0.3, 1.0), ACC_D, 0)
        P.tube([(cx + 6.8, 20, 11), (cx + 7.6, 20.4, 13.4)], [0.35, 0.3], BLACK)  # fuse cord
        P.part("Tail1", (cx, 27, 6))
        P.tube([(cx, 27, 6), (cx, 33, 4)], [1.3, 1.2], MAIN)
        P.part("Tail2", (cx, 33, 4), "Tail1")
        P.tube([(cx, 33, 4), (cx + 1, 37.5, 10), (cx - 1, 36, 16), (cx - 3, 33.5, 15)], [1.2, 1.1, 1.0, 0.9], MAIN)
        g.bake_ao(0.25)
        return g
    if st == 2:
        g = G3(56, 50, 70); P = P3(g, pal); cx = 28
        P.part("Body"); g.joints["Body"] = ((cx, 25, 22), None)
        P.ell((cx, 25, 23), (7, 6, 10), MAIN)
        P.ell((cx, 20.4, 22), (5, 2.6, 7.4), SEC)
        P.tube([(cx - 6, 18.8, 32), (cx + 6.4, 19.8, 15)], [0.9, 0.9], LEATHER)  # bandolier
        for k in range(4):
            t = (k + 0.7) / 4.6
            x, y, z = cx - 6 + 12.4 * t, 18.8 + 1.0 * t - 1.2, 32 - 17 * t
            P.rbox((x, y, z), (1.1, 1.0, 1.5), ACC, 0.5, 0.01)
            P.box((x, y, z + 1.8), (0.6, 0.6, 0.4), BRASS, 0)
        P.ring((cx, 22, 31.5), 5.0, 4.0, 1.0, ACC)  # neckerchief
        for k in range(3):
            P.box((cx, 17.6, 30 - k * 1.4), (2.6 - k * 0.8, 0.7, 0.7), ACC, 0.01)
        hc, hr = (cx, 20, 40), (7.6, 7.0, 7.0)
        P.part("Head", (cx, 23, 33))
        P.ell(hc, hr, MAIN)
        P.ell((cx, 15, 39), (5.4, 2.6, 5.2), SEC)
        P.paint(g.d_ellipsoid((cx, 20.4, 45.6), (6.6, 6.6, 3.0)), MAIN_DD)
        P.box((cx, 12.8, 36.6), (1.6, 0.6, 0.3), rgb(120, 60, 50), 0)
        for sx in (-1, 1):
            P.box((cx + sx * 0.7, 12.6, 38.8), (0.3, 0.6, 0.3), BLACK, 0)
            P.ell((cx + sx * 8.2, 21, 40), (1.4, 2.0, 2.6), SEC)
        eyes(P, hc, hr, 2.9, 1.8, 1.1, 1.3, lid=MAIN_DD)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Arm" + side, (cx + sx * 7, 23, 30))
            P.tube([(cx + sx * 7, 23, 30), (cx + sx * 11, 21, 19), (cx + sx * 11.5, 17, 9)], [2.1, 1.8, 1.6], MAIN)
            P.ball((cx + sx * 11.5, 16.4, 8), 2.1, SEC)
            P.part("Leg" + side, (cx + sx * 4, 26, 15))
            P.tube([(cx + sx * 4, 26, 15), (cx + sx * 5, 23, 8), (cx + sx * 5, 21, 2)], [2.4, 2.1, 1.9], MAIN)
            P.ell((cx + sx * 5, 19.5, 1.5), (2.1, 3.2, 1.5), SEC)
        P.part("Tail1", (cx, 30, 16))
        P.tube([(cx, 30, 16), (cx, 38, 14)], [1.4, 1.3], MAIN)
        P.part("Tail2", (cx, 38, 14), "Tail1")
        P.tube([(cx, 38, 14), (cx, 44, 20), (cx, 45, 28), (cx, 42, 32)], [1.3, 1.2, 1.1, 1.0], MAIN)
        g.bake_ao(0.25)
        return g
    # stage 3: Kegback (ground mount, knuckle-walker)
    g = G3(78, 82, 78); P = P3(g, pal); cx = 39
    P.part("Body"); g.joints["Body"] = ((cx, 40, 36), None)
    P.ell((cx, 31, 42), (16, 11.5, 14), MAIN)
    P.ell((cx, 50, 31), (11.5, 11, 10.5), MAIN)
    P.ell((cx, 40, 37), (13, 14, 12), MAIN)
    P.ell((cx, 21.5, 38), (10, 5, 9.4), SEC)
    P.paint(g.d_box((cx, 38, 52), (10, 16, 2.2)), MAIN_L)  # pale saddle-back stripe
    # saddle + keg saddlebags
    P.rbox((cx, 40, 54), (10, 9.5, 1.4), ACC_D, 0.7)
    P.rbox((cx, 40, 55.6), (7, 7.5, 2.0), LEATHER, 1.0)
    P.rbox((cx, 46.8, 57.8), (6, 1.5, 2.6), LEATHER, 0.7)
    P.rbox((cx, 33.4, 57.4), (1.8, 1.2, 1.8), BRASS, 0.6, 0.01)
    for sx in (-1, 1):
        P.tube([(cx + sx * 11, 40, 54), (cx + sx * 16.5, 40, 47)], [0.7, 0.7], DARKLEATHER)
        kx = cx + sx * 18.5
        P.rbox((kx, 40, 44), (4.0, 5.8, 4.0), WOOD, 2.6)
        for yy in (36.0, 40.0, 44.0):
            P.box((kx, yy, 44), (4.2, 0.55, 4.2), IRON, 0)
        P.ball((kx, 33.9, 44), 1.4, rgb(90, 60, 36))
        P.tube([(kx, 40, 48), (kx + sx * 0.6, 41, 50.5)], [0.4, 0.3], BLACK)
    hc, hr = (cx, 15, 47), (8.6, 8.2, 8.4)
    P.part("Head", (cx, 21, 46))
    P.ell(hc, hr, MAIN)
    P.ell((cx, 9.4, 45), (6.6, 3.2, 6.2), SEC)
    P.ell((cx, 7.4, 41.2), (5.0, 3.6, 3.6), SEC)
    P.box((cx, 8.4, 50.2), (7.0, 2.0, 1.4), T(2, 0.7), 0)  # brow ridge
    P.box((cx, 4.2, 42), (1.8, 0.6, 0.6), rgb(80, 50, 40), 0)
    P.box((cx, 4.6, 39.4), (2.8, 0.6, 0.35), BLACK, 0)
    eyes(P, hc, hr, 3.0, 1.0, 1.1, 1.1, iris=rgb(140, 80, 30))
    P.paint(g.d_ellipsoid((cx, 15, 55), (6, 6, 2.4)), MAIN_DD)
    for sx in (-1, 1):
        P.ell((cx + sx * 8.8, 16, 47), (1.6, 2.2, 2.8), SEC)
    for sx in (-1, 1):
        side = "L" if sx < 0 else "R"
        P.part("Arm" + side, (cx + sx * 14, 27, 45))
        P.tube([(cx + sx * 14, 27, 45), (cx + sx * 17.5, 23, 26), (cx + sx * 16.5, 21, 6)], [5.2, 4.3, 3.8], MAIN)
        P.ring((cx + sx * 16.6, 21.2, 10.5), 4.2, 4.2, 0.9, IRON, segs=14)
        P.ell((cx + sx * 16.5, 20.5, 3.4), (4.2, 4.4, 3.4), SEC)
        P.part("Leg" + side, (cx + sx * 8, 52, 28))
        P.tube([(cx + sx * 8, 52, 28), (cx + sx * 10, 46, 14), (cx + sx * 9.5, 52, 4)], [4.6, 3.8, 3.0], MAIN)
        P.ell((cx + sx * 9.5, 49.5, 1.8), (3.6, 6.2, 1.8), SEC)
    P.part("Tail1", (cx, 60, 30))
    P.tube([(cx, 60, 30), (cx, 66, 34)], [2.2, 2.0], MAIN)
    P.part("Tail2", (cx, 66, 34), "Tail1")
    P.tube([(cx, 66, 34), (cx, 69, 42), (cx, 66, 47), (cx, 62.5, 45.5)], [2.0, 1.8, 1.6, 1.4], MAIN)
    g.bake_ao(0.25)
    return g


# ================================================================ PARROT  (navigator's parrot)
def hooked_beak(P, x, y, z, s, upper=HORN, lower=rgb(60, 56, 64)):
    P.rbox((x, y, z), (2.0 * s, 2.0 * s, 2.2 * s), upper, 0.9 * s, 0.01)
    P.tube([(x, y - 1.4 * s, z + 0.6 * s), (x, y - 2.6 * s, z - 1.0 * s), (x, y - 2.0 * s, z - 2.8 * s)], [1.3 * s, 0.9 * s, 0.45 * s], upper, 0.01)
    P.rbox((x, y + 0.4 * s, z - 2.0 * s), (1.6 * s, 1.5 * s, 1.0 * s), lower, 0.6 * s, 0.01)


def zygo_foot(P, x, y, z, s, col=rgb(110, 110, 120)):
    for dx in (-0.9, 0.9):
        P.box((x + dx * s, y - 1.6 * s, z), (0.5 * s, 1.8 * s, 0.55 * s), col, 0.01)
        P.box((x + dx * s, y + 1.4 * s, z), (0.5 * s, 1.4 * s, 0.55 * s), col, 0.01)


def parrot(st, pal):
    if st == 1:
        g = G3(40, 42, 44); P = P3(g, pal); cx = 20
        P.part("Body"); g.joints["Body"] = ((cx, 22, 11), None)
        P.ell((cx, 22, 11), (8.2, 8.6, 9.2), MAIN)
        P.ell((cx, 17.4, 9.5), (5.4, 3.8, 6.0), ACC)
        hc, hr = (cx, 17, 22.5), (7.6, 7.2, 7.0)
        P.part("Head", (cx, 20, 17))
        P.ell(hc, hr, MAIN)
        for sx in (-1, 1):
            P.paint(g.d_ellipsoid((cx + sx * 3.6, 11.5, 22.5), (3.0, 2.0, 3.2)), ACC)
        hooked_beak(P, cx, 9.6, 21.2, 0.9)
        eyes(P, hc, hr, 3.6, 1.0, 1.1, 1.4)
        for k, (dx, dz) in enumerate(((0, 7), (-2.4, 5.6), (2.4, 5.6))):  # 3-point crest
            P.tube([(cx, 18, 28), (cx + dx, 19.5, 28 + dz)], [1.0, 0.4], SEC)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Wing" + side, (cx + sx * 7.4, 20, 14))
            P.ell((cx + sx * 8.4, 23, 11.5), (1.6, 4.6, 4.2), SEC)
            P.part("Leg" + side, (cx + sx * 3.2, 23, 3))
            P.tube([(cx + sx * 3.2, 23, 3), (cx + sx * 3.2, 22, 1)], [0.9, 0.8], rgb(110, 110, 120))
            zygo_foot(P, cx + sx * 3.2, 22, 0.6, 0.9)
        P.part("Tail", (cx, 29, 8))
        P.box((cx, 31.5, 7), (2.2, 3.0, 1.4), SEC, 0.02)
        g.bake_ao(0.25)
        return g
    if st == 2:
        g = G3(50, 46, 72); P = P3(g, pal); cx = 25
        P.part("Body"); g.joints["Body"] = ((cx, 24, 25), None)
        P.ell((cx, 24, 25), (7.2, 7.4, 11.5), MAIN)
        P.ell((cx, 19.4, 22), (5, 3.4, 7.6), T(1, 1.12))
        hc, hr = (cx, 19, 40.5), (6.8, 6.8, 6.6)
        P.part("Head", (cx, 22, 35))
        P.ell(hc, hr, MAIN)
        for sx in (-1, 1):
            P.paint(g.d_ellipsoid((cx + sx * 3.4, 13.4, 40), (2.8, 1.8, 3.4)), ACC)
            for k in range(3):
                P.box((cx + sx * 3.6, 12.6, 38.6 + k * 1.2), (1.6, 0.8, 0.22), rgb(60, 56, 64), 0)
        hooked_beak(P, cx, 11.6, 38.6, 1.05)
        eyes(P, hc, hr, 3.2, 1.4, 1.0, 1.3, iris=rgb(250, 230, 120))
        # compass-rose crest: N + W + E long, diagonals short, tips in the accent colour
        for dx, dz, L in ((0, 1, 9), (-1, 0.35, 7), (1, 0.35, 7), (-0.7, 0.75, 4.5), (0.7, 0.75, 4.5)):
            tip = (cx + dx * L, 19.5 + 1.5, 46 + dz * L)
            P.tube([(cx, 19.5, 46), tip], [1.3, 0.4], SEC)
            P.ball(tip, 0.9, ACC)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Wing" + side, (cx + sx * 6.8, 22, 31))
            P.ell((cx + sx * 7.8, 26, 25), (2.2, 6.4, 10.2), SEC)
            P.box((cx + sx * 7.8, 28, 16.5), (1.8, 3.8, 2.2), T(2, 0.6), 0.02)
            P.part("Leg" + side, (cx + sx * 3.2, 25, 14))
            P.tube([(cx + sx * 3.2, 25, 14), (cx + sx * 3.2, 23, 2.2)], [1.2, 1.0], rgb(110, 110, 120))
            zygo_foot(P, cx + sx * 3.2, 22.6, 0.8, 1.1)
        # rolled sea chart tied to the left leg
        P.part("LegL")
        P.box((cx - 5.0, 23, 8.5), (0.9, 0.9, 2.8), IVORY, 0)
        P.box((cx - 5.0, 23, 8.5), (1.0, 1.0, 0.4), ACC, 0)
        P.part("Tail", (cx, 29, 16))
        for dx in (-1.6, 0, 1.6):
            P.tube([(cx + dx * 0.5, 29, 16), (cx + dx, 34, 4)], [1.8, 0.9], SEC)
        g.bake_ao(0.25)
        return g
    # stage 3: Compass Macaw (flying mount; rest pose = wings spread)
    g = G3(152, 104, 66); P = P3(g, pal); cx = 76
    P.part("Body"); g.joints["Body"] = ((cx, 46, 21.0), None)
    P.ell((cx, 48, 21.0), (10.5, 22, 10.5), MAIN)
    P.ell((cx, 31, 23.0), (10, 9.5, 10.5), MAIN)
    P.ell((cx, 46, 13.0), (8, 16, 4.6), T(1, 1.14))
    # saddle
    P.rbox((cx, 45, 32.0), (10, 9.5, 1.5), ACC_D, 0.8)
    P.rbox((cx, 45, 34.0), (7.4, 7.6, 2.2), LEATHER, 1.0)
    P.rbox((cx, 52, 36.6), (6.6, 1.6, 3.0), LEATHER, 0.8)
    P.rbox((cx, 38.6, 36.4), (2.4, 1.4, 2.4), BRASS, 0.8, 0.01)
    P.tube([(cx - 10.4, 45, 29.0), (cx - 10.8, 45, 19.0), (cx, 45, 10.8), (cx + 10.8, 45, 19.0), (cx + 10.4, 45, 29.0)], [0.7] * 5, DARKLEATHER)
    hc, hr = (cx, 17, 32.0), (8.2, 8.6, 8.2)
    P.part("Head", (cx, 25, 27.0))
    P.tube([(cx, 27, 26.0), (cx, 21, 30.0)], [7.4, 7.0], MAIN)
    P.ell(hc, hr, MAIN)
    for sx in (-1, 1):
        P.paint(g.d_ellipsoid((cx + sx * 4.2, 10, 31.5), (3.4, 2.2, 4.2)), ACC)
        for k in range(4):
            P.box((cx + sx * 4.4, 9.0, 38.2 + k * 1.3 - 9), (2.0, 0.9, 0.24), rgb(60, 56, 64), 0)
    hooked_beak(P, cx, 8.4, 29.4, 1.5)
    eyes(P, hc, hr, 4.0, 1.6, 1.2, 1.4, iris=rgb(250, 230, 120), lid=MAIN_D)
    for dx, dz, L in ((0, 1, 15), (-1, 0.3, 12), (1, 0.3, 12), (-0.7, 0.72, 7.5), (0.7, 0.72, 7.5), (0, 0.2, 9)):
        tip = (cx + dx * L, 17 + 2.0 + (6 if (dx == 0 and dz < 0.5) else 0), 39 + dz * L * 1.3)
        P.tube([(cx, 18.5, 38.5), tip], [1.9, 0.5], SEC)
        P.ball(tip, 1.2, ACC)
    for sx in (-1, 1):
        side = "L" if sx < 0 else "R"
        # inner wing (coverts in the main colour, a second-colour band), outer wing with feather fingers
        P.part("Wing" + side, (cx + sx * 9.5, 40, 25.0))
        P.ell((cx + sx * 25, 44, 25.0), (16, 11, 2.2), MAIN)
        P.paint(g.d_box((cx + sx * 25, 50, 25.0), (16, 5, 3)), SEC)
        P.part("Wing" + side + "2", (cx + sx * 40, 44, 25.0), "Wing" + side)
        P.ell((cx + sx * 52, 46, 25.0), (14, 9.5, 1.8), SEC)
        for k in range(6):
            x0 = cx + sx * (44 + k * 4.6)
            P.tube([(x0, 50, 25.0), (x0 + sx * (2 + k * 0.9), 58 + k * 0.6, 25.0)], [1.5, 0.6], T(2, 0.62 if k % 2 else 0.75))
        P.tube([(cx + sx * 62, 44, 25.0), (cx + sx * 72, 47, 25.0)], [2.4, 0.8], T(2, 0.6))
        P.part("Leg" + side, (cx + sx * 5, 47, 13))
        P.tube([(cx + sx * 5, 47, 13), (cx + sx * 5, 45, 3.5)], [2.8, 2.3], rgb(110, 110, 120))
        zygo_foot(P, cx + sx * 5, 44.6, 1.2, 1.7)
    # pennant tail: three long feathers with banded tips
    P.part("Tail", (cx, 68, 21.0))
    for dx, dz in ((-3.6, -0.5), (0, 0), (3.6, -0.5)):
        P.tube([(cx + dx * 0.4, 66, 21.0), (cx + dx, 84, 28 + dz - 9), (cx + dx * 1.3, 100, 26 + dz - 9)], [2.3, 1.7, 0.8], SEC)
        for yb in (88, 94):
            P.paint(g.d_box((cx + dx * 1.2, yb, 18.0), (2.4, 1.3, 3)), ACC)
    g.bake_ao(0.25)
    return g


# ================================================================ DRAGON  (sea-storm dragon)
def junk_sail(P, x, y, base_z, h, w, col, batten, top_curve=2.0):
    """upright dorsal fin made like a battened junk sail: thin, curved top edge, horizontal battens"""
    g = P.g
    d = g.d_box((x, y, base_z + h / 2), (0.8, w / 2, h / 2))
    # curved top edge: keep what is inside a big sphere centred low at the back (the front-top corner rounds off)
    P._add(np.maximum(d, g.d_sphere((x, y + w * 0.35, base_z - h * 0.15), h * 1.12 + top_curve)), col, 0.02)
    for k in range(1, 4):
        zb = base_z + h * k / 4
        P.paint(g.d_box((x, y, zb), (1.0, w / 2 + 0.5, 0.36)), batten)
    P.tube([(x, y - w / 2, base_z), (x, y - w / 2 + 0.5, base_z + h)], [0.5, 0.45], batten)  # mast edge


def dragon(st, pal):
    if st == 1:
        g = G3(46, 56, 46); P = P3(g, pal); cx = 23
        P.part("Body"); g.joints["Body"] = ((cx, 29, 12), None)
        P.ell((cx, 29, 12), (8, 10, 8.6), MAIN)
        P.ell((cx, 24, 9.5), (6, 6, 6), SEC)
        for z in (6.5, 9.5, 12.5):
            P.paint(g.d_box((cx, 18.5, z), (6, 3, 0.35)), SEC_D)
        for y in (24, 30, 36):
            junk_sail(P, cx, y, 19.0, 3.6 - abs(y - 30) * 0.15, 4.0, ACC, ACC_D, 1.0)
        hc, hr = (cx, 17, 24), (9, 8.4, 8.0)
        P.part("Head", (cx, 21, 18))
        P.ell(hc, hr, MAIN)
        P.ell((cx, 9.4, 21.5), (6.2, 4.0, 4.4), MAIN)
        P.ell((cx, 10.0, 19.0), (5.4, 3.4, 2.6), SEC)
        for sx in (-1, 1):
            P.box((cx + sx * 2.0, 5.6, 23.2), (0.5, 0.5, 0.5), BLACK, 0)
            P.tube([(cx + sx * 4.4, 18, 31), (cx + sx * 5.4, 20, 34.5)], [1.5, 0.6], ACC)  # coral nubs
            P.tube([(cx + sx * 5.6, 7, 20.6), (cx + sx * 8.4, 8.4, 19.4)], [0.6, 0.3], SEC)  # whisker buds
        P.box((cx, 5.9, 19.6), (2.6, 0.5, 0.3), BLACK, 0)
        eyes(P, hc, hr, 4.4, 2.0, 1.5, 1.9, iris=AMBER)
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            P.part("Wing" + side, (cx + sx * 7.6, 26, 18))
            P.box((cx + sx * 9.6, 27, 20.5), (1.0, 3.2, 3.8), ACC, 0.02)
            P.paint(g.d_box((cx + sx * 9.6, 27, 20.5), (1.2, 3.4, 0.3)), ACC_D)
            P.tube([(cx + sx * 8, 24, 17), (cx + sx * 10, 24, 24.5)], [0.6, 0.4], ACC_D)
            for fy, nm in ((21, "F"), (34, "B")):
                P.part("Leg" + nm + side, (cx + sx * 5, fy, 7))
                P.tube([(cx + sx * 5, fy, 7), (cx + sx * 5.6, fy - 1, 2)], [2.5, 2.1], MAIN)
                P.ell((cx + sx * 5.6, fy - 1.8, 1.6), (2.4, 2.8, 1.6), MAIN)
                for k in (-1, 0, 1):
                    P.box((cx + sx * 5.6 + k * 1.2, fy - 4.4, 1.0), (0.4, 0.6, 0.5), IVORY, 0)
        P.part("Tail1", (cx, 38, 8))
        P.tube([(cx, 38, 8), (cx, 44, 6)], [4.0, 3.0], MAIN)
        P.part("Tail2", (cx, 44, 6), "Tail1")
        P.tube([(cx, 44, 6), (cx, 50, 5.5), (cx, 53, 7)], [3.0, 2.0, 1.2], MAIN)
        junk_sail(P, cx, 51.5, 7.0, 4.0, 3.6, ACC, ACC_D, 0.6)
        g.bake_ao(0.25)
        return g
    # stages 2 and 3: a long serpent along +Y (rest pose straight; segments bend in the animations)
    big = st == 3
    L = 196 if big else 116
    g = G3(60 if big else 44, L, 62 if big else 44); P = P3(g, pal)
    cx = g.shape[0] / 2
    R0 = 8.2 if big else 5.8
    bz = 26 if big else 17
    head_len = 26 if big else 18
    y0, y1 = head_len, L - 4
    nseg = 9 if big else 6
    P.part("Body"); g.joints["Body"] = ((cx, y0 + 2, bz), None)
    # body: a tapering tube, belly plates, segments tagged by length
    pts = [(cx, y0 + (y1 - y0) * t, bz - 1.5 * t) for t in np.linspace(0, 1, 9)]
    rad = [R0 * (1 - 0.78 * t ** 1.3) + 0.8 for t in np.linspace(0, 1, 9)]
    d, tpar = g.d_tube(pts, rad)
    names = ["Body"] + ["Seg%d" % i for i in range(1, nseg)] + ["Tail"]
    m = d <= 0
    for i, nm in enumerate(names):
        g.set_part(nm)
        sel = m & (tpar >= i / len(names)) & (tpar < (i + 1) / len(names) + (1 if i == len(names) - 1 else 0))
        P._add(np.where(sel, d, 1.0), MAIN)
        if i > 0:
            yp = y0 + (y1 - y0) * i / len(names)
            g.joints[nm] = ((cx, yp, bz - 1.5 * i / len(names)), names[i - 1])
    # belly plates (paint only, keeps each voxel's part)
    for i in range(int((y1 - y0) / 3.2)):
        yy = y0 + 2 + i * 3.2
        t = (yy - y0) / (y1 - y0)
        r = R0 * (1 - 0.78 * t ** 1.3) + 0.8
        P.paint(g.d_box((cx, yy, bz - 1.5 * t - r * 0.75), (r * 0.8, 1.2, r * 0.45)), SEC if i % 2 == 0 else SEC_D)
    # junk-sail dorsal fins, owned by the segment under them
    sails = (0.16, 0.34, 0.52, 0.7, 0.86) if big else (0.2, 0.45, 0.72)
    for k, t in enumerate(sails):
        yy = y0 + (y1 - y0) * t
        seg = names[min(int(t * len(names)), len(names) - 1)]
        g.set_part(seg)
        r = R0 * (1 - 0.78 * t ** 1.3) + 0.8
        hgt = (16 if big else 9) * (1 - 0.45 * abs(t - 0.45) * 2)
        junk_sail(P, cx, yy, bz - 1.5 * t + r - 1.0, hgt, (13 if big else 8) * (1 - 0.3 * t), ACC, ACC_D, 2.5 if big else 1.5)
    # foam mane along the neck
    g.set_part("Body")
    for k in range(7 if big else 4):
        yy = y0 + 1 + k * (3.2 if big else 2.6)
        P.ell((cx, yy, bz + R0 * 0.9), (2.4 if big else 1.8, 2.6, 2.4 if big else 1.6), SEC)
        for sx in (-1, 1):
            P.ell((cx + sx * R0 * 0.75, yy + 1, bz + R0 * 0.45), (1.8, 2.2, 1.6), SEC)
    # legs: two pairs on the 2nd and the 6th/4th segment
    s = 1.5 if big else 1.0
    for fy, nm in ((y0 + (y1 - y0) * 0.13, "F"), (y0 + (y1 - y0) * (0.55 if big else 0.5), "B")):
        t = (fy - y0) / (y1 - y0)
        z = bz - 1.5 * t
        for sx in (-1, 1):
            side = "L" if sx < 0 else "R"
            hip = (cx + sx * R0 * 0.7, fy, z - R0 * 0.3)
            P.part("Leg" + nm + side, hip, names[min(int(t * len(names)), len(names) - 1)])
            knee = (cx + sx * (R0 + 4 * s), fy - 1 * s, z - R0 * 0.6)
            foot = (cx + sx * (R0 + 3.5 * s), fy - 3 * s, max(1.5, z - R0 - 5 * s) if not big else z - R0 - 7)
            P.tube([hip, knee, foot], [2.6 * s, 2.0 * s, 1.6 * s], MAIN)
            for k in (-1, 0, 1):
                P.tube([foot, (foot[0] + k * 1.2 * s, foot[1] - 2.6 * s, foot[2] - 0.6 * s)], [0.7 * s, 0.3 * s], IVORY)
    # tail fan
    g.set_part("Tail")
    junk_sail(P, cx, y1 - 3, bz - 1.5 - R0 * 0.2 - 4, 9 if big else 6, 9 if big else 6, ACC, ACC_D, 1.5)
    # head
    hz = bz + 2
    hc, hr = (cx, head_len * 0.62, hz + 1.5), ((8.8, 10.5, 7.4) if big else (6.6, 7.6, 5.8))
    P.part("Head", (cx, y0 + 1, hz), "Body")
    P.ell(hc, hr, MAIN)
    P.ell((cx, head_len * 0.25, hz - 0.6), ((6.4, 7.6, 5.0) if big else (4.8, 5.4, 3.8)), MAIN)
    P.ell((cx, head_len * 0.33, hz - (4.6 if big else 3.4)), ((6.2, 9.4, 2.8) if big else (4.4, 6.4, 2.0)), SEC)
    P.box((cx, head_len * 0.2, hz - (2.2 if big else 1.6)), ((5.6, 7, 0.4) if big else (4.2, 4.6, 0.3)), BLACK, 0)
    for k in range(4 if big else 3):
        for sx in (-1, 1):
            P.box((cx + sx * (1.8 + k * 1.3) * (1 if big else 0.8), head_len * (0.1 + k * 0.045), hz - (2.8 if big else 2.0)), (0.4, 0.4, 0.7 if big else 0.5), IVORY, 0)
    P.box((cx, hc[1] - hr[1] * 0.2, hz + hr[2] * 0.75), (hr[0] * 0.8, 3.2, 1.0), MAIN_D, 0)  # brow ridge
    for sx in (-1, 1):
        P.box((cx + sx * (2.0 if big else 1.5), 1.6 if big else 1.4, hz + 0.8), (0.6, 0.5, 0.6), BLACK, 0)
    eyes(P, hc, hr, hr[0] * 0.5, hr[2] * 0.2, 1.3 if big else 1.1, 1.3 if big else 1.2, iris=AMBER, slit=True, lid=MAIN_DD)
    # coral antlers and whisker barbels
    for sx in (-1, 1):
        b = (cx + sx * hr[0] * 0.5, hc[1] + hr[1] * 0.35, hz + hr[2] * 0.75)
        if big:
            mid = (b[0] + sx * 4, b[1] + 8, b[2] + 9)
            tip = (b[0] + sx * 6.5, b[1] + 15, b[2] + 14)
            P.tube([b, mid, tip], [2.0, 1.4, 0.6], ACC)
            P.tube([mid, (mid[0] + sx * 5, mid[1] + 1, mid[2] + 5)], [1.1, 0.5], ACC)
            P.tube([(b[0] + sx * 1.6, b[1] + 3, b[2] + 3.5), (b[0] + sx * 1.0, b[1] + 2, b[2] + 9)], [1.0, 0.45], ACC)
            P.tube([(cx + sx * 3.6, 4, hz), (cx + sx * 11, 10, hz - 3), (cx + sx * 15, 22, hz - 1), (cx + sx * 14, 32, hz + 2)], [0.9, 0.8, 0.6, 0.4], SEC)
        else:
            P.tube([b, (b[0] + sx * 2.6, b[1] + 5, b[2] + 5)], [1.3, 0.5], ACC)
            P.tube([(b[0] + sx * 1.4, b[1] + 5 * 0.5, b[2] + 2.5), (b[0] + sx * 4.5, b[1] + 4, b[2] + 3.4)], [0.7, 0.3], ACC)
            P.tube([(cx + sx * 2.8, 3, hz), (cx + sx * 8, 7, hz - 2), (cx + sx * 10, 14, hz - 1)], [0.6, 0.5, 0.35], SEC)
    g.bake_ao(0.22)
    return g


BUILDERS = {"Cat": cat, "Rabbit": rabbit, "Duck": duck, "Monkey": monkey, "Parrot": parrot, "Dragon": dragon}
NAMES = {
    "Cat": ("Bilgekit", "Deckmouser", "Rigging Lynx"),
    "Rabbit": ("Dunebun", "Tidehopper", "Gale Hare"),
    "Duck": ("Puddlebill", "Wakewader", "Galleon Drake"),
    "Monkey": ("Powderpip", "Fusehand", "Kegback"),
    "Parrot": ("Squawklet", "Chartwing", "Compass Macaw"),
    "Dragon": ("Saltling", "Squallwyrm", "Typhoon Sailwyrm"),
}
RARITY = {"Cat": "Common", "Rabbit": "Uncommon", "Duck": "Rare", "Monkey": "Epic", "Parrot": "Legendary", "Dragon": "Mythic"}


# ---------------------------------------------------------------- export + posing
def model_space(g, p):
    nx, ny, _ = g.shape
    return Vector(((p[0] - nx / 2) * VOX, (p[1] - ny / 2) * VOX, p[2] * VOX))


def limit_colors(g, maxn=240, levels=16):
    """snap colours to the mesher's 16-level grid and merge the rarest into their nearest kept colour, so mesh_grid
    never drops to coarse levels (which shifted skin tones green / yellow)"""
    q = np.round(np.clip(g.col, 0, 1) * (levels - 1)) / (levels - 1)
    flat = q[g.fill]
    uniq, inv, cnt = np.unique(flat, axis=0, return_inverse=True, return_counts=True)
    if len(uniq) > maxn:
        keep = np.argsort(-cnt)[:maxn]
        kc = uniq[keep]
        d = ((uniq[:, None, :] - kc[None, :, :]) ** 2).sum(-1)
        uniq = kc[d.argmin(1)]
    q[g.fill] = uniq[inv.reshape(-1)]
    g.col = q.astype(np.float32)


def build_objects(g, name):
    saved = g.col.copy()
    limit_colors(g)
    objs = V.mesh_grid(g, name, VOX, split=True)
    g.col = saved
    by = {o.name.split(".")[0]: o for o in objs}
    return objs, by


# ---------------------------------------------------------------- game export: palette-tintable meshes (Plan sec 4)
SHADE_STEP = 0.04


def shade_rgba(k):
    """overlay for a palette slot: the game sets MeshPart.Color to the palette colour and the texture's alpha lays
    black (darker) or white (lighter) over it, so voxel shading survives any colour"""
    if k <= 1:
        return (0.0, 0.0, 0.0, min(0.85, 1 - k))
    return (1.0, 1.0, 1.0, min(0.6, (k - 1) * 1.4))


def export_tinted(g, name, ctx=None, parts=None, skip=(), finish=True):
    """one object per (part, slot): slot 0 = fixed colours (opaque cells), slot s = '<Part>_s<s>' with a shade-only
    overlay (alpha cells). Faces between slots of the same part are not built (exposure tests the whole part).
    Variants (Duck looks): several grids share one ctx (= one texture); parts = {part: exported name} keeps only those,
    skip = parts to leave out, finish=False = add to ctx["objs"] without making the texture yet."""
    saved = g.col.copy()
    limit_colors(g)
    fill = g.fill
    if ctx is None:
        ctx = {"cells": [], "lut": {}, "objs": []}
    cells, lut = ctx["cells"], ctx["lut"]

    def cell(key, rgba):
        if key not in lut:
            lut[key] = len(cells)
            cells.append(rgba)
        i = lut[key]
        cx, cy = i % K.PAL_CELLS, i // K.PAL_CELLS
        return ((cx + 0.5) / K.PAL_CELLS, 1 - (cy + 0.5) / K.PAL_CELLS)

    q16 = np.round(np.clip(g.col, 0, 1) * 15).astype(np.int32)
    ckey = np.where(g.slot == 0, q16[..., 0] * 256 + q16[..., 1] * 16 + q16[..., 2],
                    100000 + np.round(np.clip(g.shd, 0.2, 1.6) / SHADE_STEP).astype(np.int32))
    nx, ny, nz = fill.shape

    def keyinfo(c):
        if c >= 100000:
            return shade_rgba((c - 100000) * SHADE_STEP)
        return ((c // 256) / 15, ((c // 16) % 16) / 15, (c % 16) / 15, 1.0)

    def build(mask, partmask, objname):
        verts, faces, uvs = [], [], []
        pad = np.pad(partmask, 1)
        for axis in range(3):
            for sgn in (-1, 1):
                nb = np.roll(pad, -sgn, axis)[1:-1, 1:-1, 1:-1]
                exposed = mask & ~nb
                u_ax, v_ax = [a for a in range(3) if a != axis]
                for s_ in range(mask.shape[axis]):
                    sl = [slice(None)] * 3
                    sl[axis] = s_
                    m2 = exposed[tuple(sl)]
                    if not m2.any():
                        continue
                    ids = np.where(m2, ckey[tuple(sl)], -1)
                    done = np.zeros_like(m2)
                    H, W = ids.shape
                    for i in range(H):
                        for j in range(W):
                            c = ids[i, j]
                            if c < 0 or done[i, j]:
                                continue
                            w = 1
                            while j + w < W and ids[i, j + w] == c and not done[i, j + w]:
                                w += 1
                            h = 1
                            while i + h < H and np.all(ids[i + h, j:j + w] == c) and not done[i + h, j:j + w].any():
                                h += 1
                            done[i:i + h, j:j + w] = True
                            plane = s_ + (1 if sgn > 0 else 0)
                            quad = []
                            for (a, b) in ((0, 0), (h, 0), (h, w), (0, w)):
                                p = [0.0, 0.0, 0.0]
                                p[axis] = plane
                                p[u_ax] = i + a
                                p[v_ax] = j + b
                                quad.append(p)
                            nrm = np.cross(np.subtract(quad[1], quad[0]), np.subtract(quad[3], quad[0]))
                            if (nrm[axis] > 0) != (sgn > 0):
                                quad.reverse()
                            base = len(verts)
                            verts += quad
                            faces.append((base, base + 1, base + 2, base + 3))
                            uvs.append(cell(int(c), keyinfo(int(c))))
        me = bpy.data.meshes.new(objname)
        v = (np.array(verts, np.float32) - np.array([nx / 2, ny / 2, 0], np.float32)) * VOX
        me.from_pydata(v.tolist(), [], faces)
        me.update()
        uvl = me.uv_layers.new(name="UVMap")
        for poly, uv in zip(me.polygons, uvs):
            for li in poly.loop_indices:
                uvl.data[li].uv = uv
        o = bpy.data.objects.new(objname, me)
        bpy.context.scene.collection.objects.link(o)
        return o

    objs = ctx["objs"]
    for pi, pn in enumerate(g.part_names):
        if pn in skip or (parts is not None and pn not in parts):
            continue
        out = parts[pn] if parts is not None else pn
        pm = fill & (g.tag == pi)
        if not pm.any():
            continue
        for s in (0, 1, 2, 3):
            m = pm & (g.slot == s)
            if m.any():
                objs.append(build(m, pm, out if s == 0 else "%s_s%d" % (out, s)))
    g.col = saved
    if not finish:
        return objs
    assert len(cells) < K.PAL_CELLS * K.PAL_CELLS, "too many cells: %d" % len(cells)
    size = K.PAL_CELLS * 16
    img = bpy.data.images.new(name + "_tex", size, size, alpha=True)
    px = np.zeros((size, size, 4), np.float32)
    for i, rgba in enumerate(cells):
        cx, cy = i % K.PAL_CELLS, i // K.PAL_CELLS
        px[size - (cy + 1) * 16:size - cy * 16, cx * 16:cx * 16 + 16] = rgba
    img.pixels = px.ravel().tolist()
    img.pack()
    mat = bpy.data.materials.new(name + "_mat")
    mat.use_nodes = True
    nt = mat.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.8
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], b.inputs["Alpha"])
    mat.blend_method = "BLEND"
    for o in objs:
        o.data.materials.append(mat)
    print("TINTED", name, "objects", len(objs), "cells", len(cells))
    return objs


def export_duck(fn, st, name):
    """Duck stage GLB with every look: the base (no hat / neck), one Head per face marking ('Head_v<n>'), one Hat
    per hat ('Hat_v<n>', v1 = bare head: stage 1 tuft) and one Collar per neckwear ('Collar_v<n>'); n = 1-based index
    like pal.hat / pal.neck / pal.mark in Config/Pets. The game keeps only the rolled variants (Controllers/Pets)."""
    def grid(look):
        p = dict(pal_of("Duck"))
        p["look"] = look
        K.reset()
        return fn(st, p)
    skip = {"hat": -1, "neck": -1, "mark": 0}  # -1 = not drawn: variants never steal base voxels
    jobs = [(grid(skip), None, {"Head", "Hat", "Collar"})]
    jobs += [(grid(dict(skip, mark=i)), {"Head": "Head_v%d" % (i + 1)}, ()) for i in range(len(DUCK_MARKS))]
    jobs += [(grid(dict(skip, hat=i)), {"Hat": "Hat_v%d" % (i + 1)}, ()) for i in range(len(DUCK_HATS))]
    jobs += [(grid(dict(skip, neck=i)), {"Collar": "Collar_v%d" % (i + 1)}, ()) for i in range(1, len(DUCK_NECKS))]
    K.reset()  # grids are numpy only; the Blender objects are made from here on
    ctx = {"cells": [], "lut": {}, "objs": []}
    for k, (g, parts, sk) in enumerate(jobs):
        objs = export_tinted(g, name, ctx, parts=parts, skip=sk, finish=k == len(jobs) - 1)
    # joints: base + Head / Hat / Collar pivots (the same in every variant)
    g0 = jobs[0][0]
    for g, _, _ in jobs[1:]:
        for pn, j in g.joints.items():
            g0.joints.setdefault(pn, j)
            if pn not in g0.part_names:
                g0.part_names.append(pn)
    return objs, g0


def write_json(g, name, path):
    data = {"name": name, "voxel": VOX, "joints": {}}
    for part, (piv, parent) in g.joints.items():
        if part in g.part_names:
            data["joints"][part] = {"pivot": [round(v, 3) for v in model_space(g, piv)], "parent": parent}
    data["parts"] = [p for p in g.part_names if (g.fill & (g.tag == g.part_names.index(p))).any()]
    with open(path, "w") as f:
        json.dump(data, f, indent=1)


def pose(g, by, rots):
    """FK: rots = {part: (rx, ry, rz) degrees} about the part's joint pivot, children follow their parents"""
    mats = {}

    def mat(part):
        if part in mats:
            return mats[part]
        piv, parent = g.joints.get(part, (None, "Body" if part != "Body" else None))
        base = mat(parent) if parent else Matrix.Identity(4)
        r = rots.get(part)
        if r and piv is not None:
            p = model_space(g, piv)
            local = Matrix.Translation(p) @ (Matrix.Rotation(math.radians(r[2]), 4, "Z") @ Matrix.Rotation(math.radians(r[1]), 4, "Y") @ Matrix.Rotation(math.radians(r[0]), 4, "X")) @ Matrix.Translation(-p)
        else:
            local = Matrix.Identity(4)
        mats[part] = base @ local
        return mats[part]

    for part, o in by.items():
        o.matrix_world = mat(part) @ o.matrix_world


def serpent_pose(g, st):
    """an S-curve through the air for the dragon's concept render"""
    n = len([p for p in g.part_names if p.startswith("Seg")])
    rots = {"Head": (-14, 0, -10)}
    for i in range(1, n + 1):
        rots["Seg%d" % i] = (6 * math.sin(i * 0.9), 0, 26 * math.sin(i * 1.05 + 0.5))
    rots["Tail"] = (0, 0, -24)
    rots["Body"] = (12, 0, 20) if st == 3 else (8, 0, 14)
    return rots


# ---------------------------------------------------------------- rendering
def setup_scene(res, bg=(0.62, 0.76, 0.9)):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 40
    sc.cycles.use_denoising = True
    sc.render.film_transparent = False
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (*bg, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2
    sun.data.angle = math.radians(6)
    sun.rotation_euler = (math.radians(48), math.radians(8), math.radians(-38))
    sc.collection.objects.link(sun)
    # ground plane (shadow catcher look: pale ground)
    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
    gp = bpy.context.object
    mat = bpy.data.materials.new("ground")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*[c * 0.95 for c in bg], 1)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1
    gp.data.materials.append(mat)
    return sc


def frame_camera(sc, objs, yaw=-28, pitch=18, margin=1.12):
    pts = []
    for o in objs:
        for c in o.bound_box:
            pts.append(o.matrix_world @ Vector(c))
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (lo + hi) / 2
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    d = Vector((math.sin(math.radians(yaw)), -math.cos(math.radians(yaw)), math.tan(math.radians(pitch)))).normalized()
    cam.location = ctr + d * 200
    cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
    # project the bounds into camera space to size the ortho view
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    xs, ys = [], []
    for p in pts:
        q = inv @ p
        xs.append(q.x)
        ys.append(q.y)
    w, h = max(xs) - min(xs), max(ys) - min(ys)
    aspect = sc.render.resolution_x / sc.render.resolution_y
    cam.data.ortho_scale = max(w, h * aspect) * margin
    cam.data.shift_x = ((max(xs) + min(xs)) / 2) / cam.data.ortho_scale
    cam.data.shift_y = ((max(ys) + min(ys)) / 2) / cam.data.ortho_scale
    sc.camera = cam
    return cam


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def label_x(groups):
    from bpy_extras.object_utils import world_to_camera_view
    sc = bpy.context.scene
    xs = []
    for objs in groups:
        pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
        ctr = sum(pts, Vector()) / len(pts)
        xs.append(world_to_camera_view(sc, sc.camera, ctr).x)
    return xs


def label(path, captions, title=None, xs=None):
    """write stage names under each third of the image (PIL)"""
    from PIL import Image, ImageDraw, ImageFont
    im = Image.open(path).convert("RGB")
    W, H = im.size
    top = 70 if title else 0
    canvas = Image.new("RGB", (W, H + 64 + top), (24, 28, 38))
    canvas.paste(im, (0, top))
    dr = ImageDraw.Draw(canvas)
    f = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 30)
    fs = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 40)
    if title:
        dr.text((24, 14), title, fill=(255, 255, 255), font=fs)
    n = len(captions)
    for i, c in enumerate(captions):
        cxp = (xs[i] if xs else (i + 0.5) / n) * W
        tw = dr.textlength(c, font=f)
        dr.text((cxp - tw / 2, H + top + 14), c, fill=(255, 255, 255), font=f)
    canvas.save(path)


YAW = -24


def place_row(groups, gap):
    """lay groups (lists of objects) left to right along the camera's right axis, each centred in its own slot"""
    r = Vector((math.cos(math.radians(YAW)), math.sin(math.radians(YAW)), 0))
    spans = []
    for objs in groups:
        bpy.context.view_layer.update()
        pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
        ps = [p.dot(r) for p in pts]
        cy = sum(p.y for p in pts) / len(pts)
        cxp = sum(p.x for p in pts) / len(pts)
        spans.append((min(ps), max(ps), Vector((cxp, cy, 0))))
    pos = 0.0
    for k, (objs, (a, b, ctr)) in enumerate(zip(groups, spans)):
        target = r * (pos + (b - a) / 2)
        pos += (b - a) + gap
        mid = (a + b) / 2
        # move the group's centre to the slot centre (along r) and to depth 0 (perpendicular)
        off = target - r * mid - (ctr - r * ctr.dot(r))
        for o in objs:
            o.matrix_world = Matrix.Translation(off) @ o.matrix_world
    bpy.context.view_layer.update()


DUCK_SHEET_LOOKS = [{"hat": 2, "neck": 0, "mark": 3}, {"hat": 3, "neck": 1, "mark": 1}, {"hat": 1, "neck": 3, "mark": 2}]
DUCK_SHEET_VARIANTS = [{"hat": 4, "neck": 2, "mark": 4}, {"hat": 5, "neck": 1, "mark": 3}, {"hat": 6, "neck": 0, "mark": 6},
                       {"hat": 0, "neck": 3, "mark": 2}, {"hat": 2, "neck": 2, "mark": 1}]
DUCK_STAGE_PALS = [(5, 3, 1), (0, 4, 0), (3, 1, 3)]
DUCK_SHEET_PALS = [(2, 1, 4), (3, 2, 1), (0, 0, 3), (4, 2, 7), (6, 4, 2)]


def lineup(species, outdir):
    """one sheet per species: the three stages left to right, then 4 palette variants of stage 2"""
    fn = BUILDERS[species]
    K.reset()
    sc = setup_scene((2100, 820))
    groups = []
    for st in (1, 2, 3):
        pal = pal_of(species)
        if species == "Duck":
            pal = pal_of(species, DUCK_STAGE_PALS[st - 1])
            pal["look"] = DUCK_SHEET_LOOKS[st - 1]
        g = fn(st, pal)
        objs, by = build_objects(g, "%s_%d" % (species, st))
        if species == "Dragon" and st > 1:
            pose(g, by, serpent_pose(g, st))
        groups.append(objs)
    place_row(groups, 2.0)
    frame_camera(sc, [o for gr in groups for o in gr], yaw=YAW, margin=1.06)
    xs = label_x(groups)
    path = os.path.join(outdir, "pets-v3-%s.png" % species)
    render(path)
    label(path, list(NAMES[species]), "%s line  (%s)" % (species, RARITY[species]), xs)
    # palette variants of stage 2
    K.reset()
    sc = setup_scene((2100, 620))
    g = fn(2, pal_of(species))
    rng = np.random.default_rng(len(species) * 7 + 1)
    groups = []
    for v in range(5):
        idx = (0, 0, 0) if v == 0 else tuple(int(rng.integers(0, 10)) for _ in range(3))
        if species == "Duck":
            idx = DUCK_SHEET_PALS[v]
            pal = pal_of(species, idx)
            pal["look"] = DUCK_SHEET_VARIANTS[v]
            g = fn(2, pal)
        else:
            g.recolor(pal_of(species, idx))
        objs, by = build_objects(g, "%s_v%d" % (species, v))
        if species == "Dragon":
            pose(g, by, serpent_pose(g, 2))
        groups.append(objs)
    place_row(groups, 1.0)
    frame_camera(sc, [o for gr in groups for o in gr], yaw=YAW, margin=1.06)
    xs = label_x(groups)
    path = os.path.join(outdir, "pets-v3-%s-palettes.png" % species)
    render(path)
    caps = ["default", "random", "random", "random", "random"]
    if species == "Duck":
        caps = ["%s / %s / %s" % (DUCK_HATS[v["hat"]], DUCK_NECKS[v["neck"]], DUCK_MARKS[v["mark"]]) for v in DUCK_SHEET_VARIANTS]
    label(path, caps, "%s: %s, random palettes" % (species, NAMES[species][1]) + (" + hat / neck / face" if species == "Duck" else ""), xs)


# ---------------------------------------------------------------- perch preview (plan sec 3b)
def mat_color(name, c):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[float(v) for v in c], 1)
    b.inputs["Roughness"].default_value = 0.8
    return m


def mannequin(x0):
    """a blocky R15-sized stand-in (studs), facing -Y, feet on z=0, at x = x0; returns its objects"""
    skin, shirt, pants, hair = (0.95, 0.78, 0.62), (0.16, 0.24, 0.45), (0.42, 0.3, 0.2), (0.2, 0.14, 0.1)
    parts = [  # (size, centre, colour)
        ((0.95, 0.95, 2.0), (-0.5, 0, 1.0), pants), ((0.95, 0.95, 2.0), (0.5, 0, 1.0), pants),
        ((2.0, 1.0, 2.0), (0, 0, 3.0), shirt),
        ((0.95, 0.95, 2.0), (-1.5, 0, 3.0), shirt), ((0.95, 0.95, 2.0), (1.5, 0, 3.0), shirt),
        ((1.2, 1.2, 1.2), (0, 0, 4.6), skin), ((1.26, 1.26, 0.35), (0, 0.03, 5.1), hair),
        ((0.18, 0.05, 0.22), (-0.25, -0.61, 4.68), (0.1, 0.08, 0.1)), ((0.18, 0.05, 0.22), (0.25, -0.61, 4.68), (0.1, 0.08, 0.1)),
    ]
    objs = []
    for i, (size, c, col) in enumerate(parts):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x0 + c[0], c[1], c[2]))
        o = bpy.context.object
        o.scale = size
        o.data.materials.append(mat_color("man%d_%d" % (i, int(x0 * 10)), col))
        objs.append(o)
    return objs


def place_pet(objs, height, pos, rot=(0, 0, 0), anchor="bottom"):
    """scale a pet group to `height` studs, rotate (degrees), put its anchor point at pos"""
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    k = height / max(hi.z - lo.z, 1e-3)
    a = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z if anchor == "bottom" else (lo.z + hi.z) / 2))
    R = Matrix.Rotation(math.radians(rot[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot[1]), 4, "Y") @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
    M = Matrix.Translation(pos) @ R @ Matrix.Scale(k, 4) @ Matrix.Translation(-a)
    for o in objs:
        o.matrix_world = M @ o.matrix_world


# species, stage, caption, height (studs), anchor position relative to the mannequin, rotation, FK pose
PERCH = [
    ("Cat", 1, "Bilgekit: head", 1.5, (0, 0.05, 5.25), (0, 0, 0), None, "bottom"),
    ("Cat", 2, "Deckmouser: shoulders", 1.25, (0, 0.45, 4.95), (0, 0, 90), {"LegFL": (0, -60, 0), "LegFR": (0, 60, 0), "LegBL": (0, -60, 0), "LegBR": (0, 60, 0), "Tail1": (0, 0, 40)}, "center"),
    ("Rabbit", 1, "Dunebun: left shoulder", 1.55, (1.45, 0.05, 4.0), (0, 0, 0), None, "bottom"),
    ("Duck", 1, "Puddlebill: head", 1.25, (0, 0.0, 5.25), (0, 0, 0), None, "bottom"),
    ("Monkey", 1, "Powderpip: piggyback", 1.9, (0, 0.95, 3.7), (0, 0, 0), {"ArmL": (-80, 0, 0), "ArmR": (-80, 0, 0), "LegL": (-50, 0, 0), "LegR": (-50, 0, 0)}, "center"),
    ("Monkey", 2, "Fusehand: on the back", 2.6, (-0.15, 0.95, 3.4), (0, 0, 0), {"ArmL": (-85, 0, 0), "ArmR": (-85, 0, 0), "LegL": (-60, 0, 0), "LegR": (-60, 0, 0)}, "center"),
    ("Parrot", 1, "Squawklet: left shoulder", 1.3, (1.45, 0.05, 4.0), (0, 0, 0), None, "bottom"),
    ("Parrot", 2, "Chartwing: left shoulder", 2.1, (1.45, 0.05, 4.0), (0, 0, 0), None, "bottom"),
    ("Dragon", 1, "Saltling: clings to the back", 1.6, (-0.25, 0.85, 3.6), (70, 0, 15), {"LegFL": (-40, 0, 0), "LegFR": (-40, 0, 0)}, "center"),
]


def perch_sheet(outdir):
    K.reset()
    sc = setup_scene((2600, 760))
    groups = []
    for i, (sp, st, cap, h, pos, rot, rots, anchor) in enumerate(PERCH):
        man = mannequin(0.0)
        g = BUILDERS[sp](st, pal_of(sp))
        objs, by = build_objects(g, "%s_%d_p%d" % (sp, st, i))
        if rots:
            pose(g, by, rots)
        place_pet(objs, h, Vector(pos), rot, anchor)
        if pos[1] > 0.3:  # back perches: turn the pair so the camera sees the back
            T = Matrix.Rotation(math.radians(200), 4, "Z")
            for o in man + objs:
                o.matrix_world = T @ o.matrix_world
        groups.append(man + objs)
    place_row(groups, 1.4)
    frame_camera(sc, [o for gr in groups for o in gr], yaw=-35, pitch=14, margin=1.05)
    xs = label_x(groups)
    path = os.path.join(outdir, "pets-v3-perch.png")
    render(path)
    from PIL import Image, ImageDraw, ImageFont
    label(path, ["" for _ in PERCH], "Perch: small pets ride on you (left side: the weapon hand stays free)", xs)
    im = Image.open(path)
    dr = ImageDraw.Draw(im)
    f = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 21)
    W = im.size[0]
    for k, row in enumerate(PERCH):
        name, where = row[2].split(": ")
        for j, t in enumerate((name, where)):
            tw = dr.textlength(t, font=f)
            dr.text((xs[k] * W - tw / 2, im.size[1] - 58 + j * 26), t, fill=(255, 255, 255), font=f)
    im.save(path)


def main():
    if LINEUP:
        os.makedirs(LINEUP, exist_ok=True)
        for sp in BUILDERS:
            if ONLY and sp not in ONLY:
                continue
            lineup(sp, LINEUP)
            print("LINEUP", sp)
        if not ONLY or "Perch" in ONLY:
            perch_sheet(LINEUP)
            print("PERCH sheet")
    if GLB:
        os.makedirs(OUT, exist_ok=True)
        for sp, fn in BUILDERS.items():
            for st in (1, 2, 3):
                name = "%s_%d" % (sp, st)
                if ONLY and name not in ONLY and sp not in ONLY:
                    continue
                if sp == "Duck":
                    objs, g = export_duck(fn, st, name)
                    V.export_parts(objs, os.path.join(OUT, name + ".glb"))
                    write_json(g, name, os.path.join(OUT, name + ".json"))
                    print("PET", name)
                    continue
                K.reset()
                g = fn(st, pal_of(sp))
                objs = export_tinted(g, name)
                V.export_parts(objs, os.path.join(OUT, name + ".glb"))
                write_json(g, name, os.path.join(OUT, name + ".json"))
                print("PET", name)


if __name__ == "__main__":
    main()
