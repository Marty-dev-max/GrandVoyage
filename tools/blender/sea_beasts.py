"""Sea Beasts v2 (docs/Plan-SeaBeasts.md): giant voxel sea monsters that the game recolors per spawn.

Every beast is exported as ONE .glb holding many untextured MeshParts, one per color zone, so Roblox can tint each
with MeshPart.Color (a textured MeshPart ignores Color):
  Base, BaseDk (noise flecks of the base color), Belly, BellyDk, Accent, Fin, Mouth, Tongue, Eye, Glow
  Jaw_<zone>            the lower jaw (moves: the game swings it around Mk_JawHinge)
  Pat_<Stripes|Bands|Spots|Patches|Speckle>   a raised 1-voxel shell on the Base skin; the game keeps ONE
  [Jaw_]Teeth_<Peg|Fang>, Pupil_<Dot|Slit|Pin>  variants; the game keeps one of each
  Mk_JawHinge, Mk_Mouth, Mk_Lure                 tiny marker cubes (positions only; hidden in game)
A big zone is split into "<name>__<n>" chunks to stay under Roblox's triangle limit per MeshPart.
Faces are only made where a voxel meets empty space (or the other jaw group), so the meshes stay light.

  blender -b -P tools/blender/sea_beasts.py -- --out assets/models3d [--preview] [--shots docs/screenshots] [--only Lanternmaw]
Outputs Beast_<Id>.glb (faces Blender -Y = Roblox forward). Palettes are read from src/shared/Config/SeaBeasts.lua so
the previews use the exact colors of the game. Upload: tools/upload_models.py (names Beast_<Id> -> Config/Models).
"""
import math, os, re, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.abspath(arg("--out", os.path.join(ROOT, "assets", "models3d")))
SHOTS = arg("--shots", "")
ONLY = set(filter(None, arg("--only", "").split(",")))
PREVIEW = "--preview" in argv
NO_GLB = "--no-glb" in argv
MAXQ = 9000  # quads per MeshPart (Roblox: 20k triangles)

ZONES = ["", "Base", "BaseDk", "Belly", "BellyDk", "Accent", "Fin", "Mouth", "Tongue", "Eye", "Glow"]
Z = {n: i for i, n in enumerate(ZONES)}
PATTERNS = ["Stripes", "Bands", "Spots", "Patches", "Speckle"]


# ---------------------------------------------------------------- palettes (shared with the game)
def hex3(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def load_palettes():
    src = open(os.path.join(ROOT, "src", "shared", "Config", "SeaBeasts.lua"), encoding="utf-8").read()
    pals = {}
    for m in re.finditer(r'pal\("(\w+)",\s*[\d.]+,\s*\{([^}]*)\}', src):
        pals[m.group(1)] = {k: v for k, v in re.findall(r'(\w+)\s*=\s*"(#[0-9a-fA-F]{6})"', m.group(2))}
    return pals


def zone_colors(p):
    """the same derivation as Shared/Modules/BeastLook.Colors"""
    base, belly, acc = hex3(p["base"]), hex3(p["belly"]), hex3(p["accent"])
    mix = lambda a, b, t: [a[i] + (b[i] - a[i]) * t for i in range(3)]
    return {
        "Base": base, "BaseDk": [c * 0.78 for c in base], "Belly": belly, "BellyDk": [c * 0.86 for c in belly],
        "Accent": acc, "Fin": mix(acc, belly, 0.45), "Mouth": hex3(p.get("mouth", "#5a1426")),
        "Tongue": hex3("#e0566e"), "Eye": hex3(p.get("eye", "#fffdf2")), "Glow": hex3(p.get("glow", "#fff27a")),
        "Pat": hex3(p["pat"]), "Teeth": hex3("#fff4d8"), "Pupil": hex3(p.get("pupil", "#16121f")),
    }


# ---------------------------------------------------------------- value noise
def vnoise(P, scale, seed):
    rng = np.random.default_rng(seed)
    q = P / scale
    i0 = np.floor(q).astype(np.int32)
    f = q - i0
    f = f * f * (3 - 2 * f)
    n = int(i0.max()) + 3
    lat = rng.random((n, n, n), dtype=np.float32)
    i0 = np.clip(i0, 0, n - 2)
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[..., 0] if dx else 1 - f[..., 0]) * (f[..., 1] if dy else 1 - f[..., 1]) * (f[..., 2] if dz else 1 - f[..., 2])
                out = out + w * lat[i0[..., 0] + dx, i0[..., 1] + dy, i0[..., 2] + dz]
    return out


def shift(a, axis, sgn, fill=False):
    """b[c] = a[c + sgn along axis] (outside the grid = fill)"""
    b = np.full_like(a, fill)
    src = [slice(None)] * 3
    dst = [slice(None)] * 3
    if sgn > 0:
        src[axis], dst[axis] = slice(1, None), slice(0, -1)
    else:
        src[axis], dst[axis] = slice(0, -1), slice(1, None)
    b[tuple(dst)] = a[tuple(src)]
    return b


# ---------------------------------------------------------------- the grid
class Beast:
    """x right, y back (+Y = behind the creature, it faces -Y), z up. Water line at z = water."""

    def __init__(self, nx, ny, nz, water, seed=1):
        self.shape = (nx, ny, nz)
        x, y, z = np.meshgrid(np.arange(nx) + 0.5, np.arange(ny) + 0.5, np.arange(nz) + 0.5, indexing="ij")
        self.P = np.stack([x, y, z], -1).astype(np.float32)
        self.zone = np.zeros(self.shape, np.int8)
        self.jaw = np.zeros(self.shape, bool)
        self.over = {}  # name -> (mask, jaw?)
        self.marks = {}
        self.water = water
        self.rng = np.random.default_rng(seed)
        self.seed = seed
        self.skin_scale = 6.0  # pattern feature size in voxels

    # sdf primitives (negative = inside)
    def sphere(self, c, r):
        return np.linalg.norm(self.P - np.array(c, np.float32), axis=-1) - r

    def ellipsoid(self, c, radii):
        q = (self.P - np.array(c, np.float32)) / np.array(radii, np.float32)
        return (np.linalg.norm(q, axis=-1) - 1) * min(radii)

    def box(self, c, half, rx=0.0, rz=0.0, round_=0.0):
        q = self.P - np.array(c, np.float32)
        if rz:
            cs, sn = math.cos(rz), math.sin(rz)
            q = np.stack([q[..., 0] * cs + q[..., 1] * sn, -q[..., 0] * sn + q[..., 1] * cs, q[..., 2]], -1)
        if rx:
            cs, sn = math.cos(rx), math.sin(rx)
            q = np.stack([q[..., 0], q[..., 1] * cs + q[..., 2] * sn, -q[..., 1] * sn + q[..., 2] * cs], -1)
        d = np.abs(q) - (np.array(half, np.float32) - round_)
        return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - round_

    def tube(self, pts, radii):
        """distance to a polyline with per-point radius; returns (dist, t along it 0..1, index of the closest point)"""
        pts = np.array(pts, np.float32)
        best = np.full(self.shape, 1e9, np.float32)
        tpar = np.zeros(self.shape, np.float32)
        n = len(pts) - 1
        for i in range(n):
            a, b = pts[i], pts[i + 1]
            ab = b - a
            h = np.clip(((self.P - a) @ ab) / float(ab @ ab), 0, 1)
            d = np.linalg.norm(self.P - (a + h[..., None] * ab), axis=-1) - (radii[i] + (radii[i + 1] - radii[i]) * h)
            m = d < best
            best = np.where(m, d, best)
            tpar = np.where(m, (i + h) / n, tpar)
        return best, tpar

    # painting
    def add(self, d, zone, jaw=False):
        m = d <= 0
        z = zone(m) if callable(zone) else Z[zone]
        if np.ndim(z) == 0:
            self.zone[m] = z
        else:
            self.zone[m] = z[m]
        self.jaw[m] = jaw
        return m

    def paint(self, d, zone):
        """recolor filled voxels only"""
        m = (d <= 0) & (self.zone > 0)
        self.zone[m] = Z[zone]

    def cut(self, d):
        m = d <= 0
        self.zone[m] = 0
        self.jaw[m] = False

    def set_jaw(self, m):
        self.jaw |= m & (self.zone > 0)

    def overlay(self, name, d, jaw=False):
        m = d <= 0
        if name in self.over:
            self.over[name] = (self.over[name][0] | m, jaw)
        else:
            self.over[name] = (m, jaw)

    def mark(self, name, p):
        self.marks[name] = p

    # finishing
    def flecks(self, amount=0.3, scale=2.6):
        """BaseDk / BellyDk speckles: makes the big flat colors read as voxels instead of plastic"""
        n = vnoise(self.P, scale, self.seed + 11)
        hi = n > 1 - amount
        self.zone[(self.zone == Z["Base"]) & hi] = Z["BaseDk"]
        self.zone[(self.zone == Z["Belly"]) & (n < amount * 0.6)] = Z["BellyDk"]

    def skin_patterns(self):
        fill = self.zone > 0
        shell = np.zeros(self.shape, bool)
        for ax in range(3):
            for s in (-1, 1):
                nb = shift(self.zone, ax, s, 0)
                nj = shift(self.jaw, ax, s, False)
                shell |= ((nb == Z["Base"]) | (nb == Z["BaseDk"])) & ~nj
        shell &= ~fill
        shell[..., : max(0, self.water - 6)] = False
        for nm, (m, _) in self.over.items():
            shell &= ~m
        P, s = self.P, self.skin_scale
        x, y, z = P[..., 0], P[..., 1], P[..., 2]
        warp = vnoise(P, s * 2.2, self.seed + 5) * s * 1.2
        stripes = np.sin((z + x * 0.35 + warp) / (s * 1.05) * math.pi) > 0.35
        bands = np.sin((z + warp * 0.5) / (s * 1.6) * math.pi) > 0.25
        # spots: jittered cells, a disc in some of them
        cell = s * 2.0
        ci = np.floor(P / cell)
        h = np.sin(ci[..., 0] * 12.9898 + ci[..., 1] * 78.233 + ci[..., 2] * 37.719 + self.seed) * 43758.5453
        h = h - np.floor(h)
        cen = (ci + 0.3 + 0.4 * np.stack([h, (h * 7.1) % 1, (h * 3.3) % 1], -1)) * cell
        spots = (np.linalg.norm(P - cen, axis=-1) < cell * (0.22 + 0.2 * h)) & (h > 0.25)
        patches = vnoise(P, s * 2.6, self.seed + 21) + vnoise(P, s * 1.0, self.seed + 22) * 0.25 > 0.78
        speckle = vnoise(P, 1.4, self.seed + 31) > 0.8
        for nm, m in zip(PATTERNS, (stripes, bands, spots, patches, speckle)):
            self.over["Pat_" + nm] = (shell & m, False)

    def finish(self):
        fill = self.zone > 0
        for nm in list(self.over):
            m, j = self.over[nm]
            self.over[nm] = (m & ~fill, j)


# ---------------------------------------------------------------- greedy mesher
def rects(m2):
    H, W = m2.shape
    done = np.zeros_like(m2)
    out = []
    for i, j in np.argwhere(m2):
        if done[i, j]:
            continue
        w = 1
        while j + w < W and m2[i, j + w] and not done[i, j + w]:
            w += 1
        h = 1
        while i + h < H and m2[i + h, j:j + w].all() and not done[i + h, j:j + w].any():
            h += 1
        done[i:i + h, j:j + w] = True
        out.append((i, j, h, w))
    return out


def quads(mask, solid):
    """surface quads of mask; a face is made where the neighbour is not `solid`"""
    out = []
    for axis in range(3):
        for sgn in (-1, 1):
            exposed = mask & ~shift(solid, axis, sgn, False)
            if not exposed.any():
                continue
            u_ax, v_ax = [a for a in range(3) if a != axis]
            for s_ in np.nonzero(exposed.any(axis=tuple(a for a in range(3) if a != axis)))[0]:
                sl = [slice(None)] * 3
                sl[axis] = s_
                for (i, j, h, w) in rects(exposed[tuple(sl)]):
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
                    out.append(quad)
    return out


def make_obj(name, qs, origin, mat):
    verts, faces = [], []
    for q in qs:
        b = len(verts)
        verts += q
        faces.append((b, b + 1, b + 2, b + 3))
    v = (np.array(verts, np.float32) - origin) if verts else np.zeros((0, 3), np.float32)
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], faces)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    o.name = name
    me.materials.append(mat)
    bpy.context.scene.collection.objects.link(o)
    return o


MATS = {}


def mat(key):
    if key not in MATS:
        m = bpy.data.materials.new("Z_" + key)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Roughness"].default_value = 0.75
        MATS[key] = m
    return MATS[key]


def mat_key(objname):
    n = re.sub(r"__\d+$", "", objname)
    n = n[4:] if n.startswith("Jaw_") else n
    if n.startswith("Pat_"):
        return "Pat"
    if n.startswith("Teeth_"):
        return "Teeth"
    if n.startswith("Pupil_"):
        return "Pupil"
    if n.startswith("Mk_"):
        return "Marker"
    return n


def mesh_beast(g, name):
    nx, ny, nz = g.shape
    origin = np.array([nx / 2, ny / 2, g.water], np.float32)
    fill = g.zone > 0
    objs = []
    total = 0

    def emit(objname, mask, solid):
        nonlocal total
        qs = quads(mask, solid)
        if not qs:
            return
        total += len(qs)
        chunks = [qs[i:i + MAXQ] for i in range(0, len(qs), MAXQ)]
        for k, c in enumerate(chunks):
            nm = objname if len(chunks) == 1 else "%s__%d" % (objname, k + 1)
            objs.append(make_obj(nm, c, origin, mat(mat_key(nm))))

    for jaw in (False, True):
        solid = fill & (g.jaw == jaw)
        for zi, zn in enumerate(ZONES):
            if zi == 0:
                continue
            m = (g.zone == zi) & (g.jaw == jaw)
            if m.any():
                emit(("Jaw_" if jaw else "") + zn, m, solid)
    for nm, (m, jaw) in sorted(g.over.items()):
        if m.any():
            emit(("Jaw_" if jaw and not nm.startswith("Jaw_") else "") + nm, m, m | (fill & (g.jaw == jaw)))
    for nm, p in g.marks.items():
        bpy.ops.mesh.primitive_cube_add(size=0.6, location=tuple(np.array(p, np.float32) - origin))
        o = bpy.context.object
        o.name = "Mk_" + nm
        o.data.name = "Mk_" + nm
        o.data.materials.append(mat("Marker"))
        objs.append(o)
    print("BEAST", name, "voxels", int(fill.sum()), "quads", total, "parts", len(objs))
    return objs


# ---------------------------------------------------------------- shared body bits
def spine_colors(g, sp, radii, tp, belly_side=0.45, plates=None):
    """Base / Belly by which side of the spine a voxel is on (belly faces the front, -Y)"""
    sp = np.array(sp, np.float32)
    N = len(sp)

    def fn(m):
        k = np.clip(np.round(tp * (N - 1)), 0, N - 1).astype(int)
        rel = g.P - sp[k]
        r = np.array(radii, np.float32)[k]
        fwd = -rel[..., 1] / np.maximum(r, 1)
        out = np.full(g.shape, Z["Base"], np.int8)
        belly = fwd > belly_side + 0.25
        out[belly] = Z["Belly"]
        if plates:
            out[belly & (np.floor(tp * plates) % 2 == 0)] = Z["BellyDk"]
        return out

    return fn


def eye(g, c, r, look, lid=None):
    """big round cartoon eye: white ball + pupil variants on its front; lid = Base cap over the top (sleepy / grumpy)"""
    g.add(g.sphere(c, r), "Eye")
    if lid:
        tilt, cover = lid
        d = np.maximum(g.sphere(c, r + 1.2), -(g.P[..., 2] - (c[2] + r * (1 - 2 * cover)) - (g.P[..., 0] - c[0]) * tilt))
        g.add(d, "Base")
    look = np.array(look, np.float32)
    look /= np.linalg.norm(look)
    rel = g.P - np.array(c, np.float32)
    dist = np.linalg.norm(rel, axis=-1)
    ring = (dist <= r + 1.3) & (dist > r - 0.6)
    cosang = (rel @ look) / np.maximum(dist, 1e-3)
    up = np.array([0, 0, 1], np.float32)
    side = np.cross(look, up)
    side /= max(np.linalg.norm(side), 1e-3)
    lat = np.abs(rel @ side) / np.maximum(dist, 1e-3)
    g.overlay("Pupil_Dot", np.where(ring & (cosang > math.cos(math.radians(30))), -1, 1))
    g.overlay("Pupil_Slit", np.where(ring & (cosang > math.cos(math.radians(52))) & (lat < 0.2), -1, 1))
    g.overlay("Pupil_Pin", np.where(ring & (cosang > math.cos(math.radians(15))), -1, 1))


def tooth(g, base, length, down, kind, width=1.6, jaw=False, lean=(0, 0)):
    """one tooth: Peg = blunt block, Fang = tapered spike (stack of shrinking boxes)"""
    sgn = -1 if down else 1
    bx, by, bz = base
    if kind == "Peg":
        g.overlay(("Jaw_" if jaw else "") + "Teeth_Peg",
                  g.box((bx, by, bz + sgn * length * 0.5 * 0.8), (width, width, length * 0.4 + 0.5)), jaw)
    else:
        steps = max(3, int(length))
        for k in range(steps):
            t = k / steps
            w = width * (1 - t * 0.75)
            g.overlay(("Jaw_" if jaw else "") + "Teeth_Fang",
                      g.box((bx + lean[0] * t * length, by + lean[1] * t * length, bz + sgn * (t * length + 0.5)), (w, w, 0.75)), jaw)


def teeth_row(g, pts, length, down, jaw=False, width=1.6, jitter=0.0, fang_len=1.5):
    for i, p in enumerate(pts):
        j = 1 + (g.rng.random() - 0.5) * 2 * jitter
        lean = ((g.rng.random() - 0.5) * jitter * 0.6, (g.rng.random() - 0.5) * jitter * 0.6)
        tooth(g, p, length * j, down, "Peg", width, jaw)
        tooth(g, p, length * j * fang_len, down, "Fang", width * 1.05, jaw, lean)


def arc(cx, cy, z, rx, ry, a0, a1, n):
    """points on the front half of an ellipse (a = 0 straight ahead = -Y)"""
    out = []
    for i in range(n):
        a = a0 + (a1 - a0) * (i / max(1, n - 1))
        out.append((cx + math.sin(a) * rx, cy - math.cos(a) * ry, z))
    return out


# ---------------------------------------------------------------- species
def bramblejaw():
    """long eel standing out of the sea in an S; flat wide head with a huge UNDERBITE: crooked lower teeth stand
    outside the upper lip. Bulging eyes on top, a row of dorsal spines down the back, little fin-ears."""
    g = Beast(84, 96, 150, water=10, seed=101)
    N = 16
    sp, radii = [], []
    for i in range(N):
        t = i / (N - 1)
        sp.append((42 + math.sin(t * math.pi * 1.3) * 8, 52 + math.sin(t * math.pi * 1.6 + 0.4) * 11 - t * 4, t * 108))
        radii.append(14.0 - 4.5 * t)
    d, tp = g.tube(sp, radii)
    g.add(d, spine_colors(g, sp, radii, tp, 0.4, plates=26))
    top = sp[-1]
    hx, hy, hz = top[0], top[1] - 6, top[2] + 10
    # skull + wide flat snout
    skull = np.minimum(g.ellipsoid((hx, hy + 2, hz), (16, 17, 11)), g.ellipsoid((hx, hy - 16, hz + 1), (15, 15, 7.5)))
    g.add(skull, lambda m: np.where(g.P[..., 2] < hz - 4, Z["Belly"], Z["Base"]).astype(np.int8))
    # mouth cavity between the snout and the jaw
    cav = g.box((hx, hy - 18, hz - 6.5), (12.5, 16, 3.2), rx=-0.12)
    g.paint(cav - 1.3, "Mouth")
    g.cut(cav)
    # the underbite jaw: sticks out 7 voxels past the snout, slightly dropped
    jawd = np.maximum(g.ellipsoid((hx, hy - 19, hz - 10.5), (15.5, 22, 6.5)), g.P[..., 2] - (hz - 8.6))
    jm = g.add(jawd, lambda m: np.where(g.P[..., 2] < hz - 13.5, Z["Belly"], Z["Base"]).astype(np.int8), jaw=True)
    g.add(g.box((hx, hy - 14, hz - 9.2), (9, 12, 1.2), rx=0.12), "Tongue", jaw=True)
    g.mark("JawHinge", (hx, hy + 2, hz - 10))
    g.mark("Mouth", (hx, hy - 22, hz - 6))
    # crooked lower teeth along the jaw rim (outside the upper lip at the front)
    lower = arc(hx, hy - 20, hz - 8.4, 13.2, 18.5, -1.25, 1.25, 11)
    teeth_row(g, [(x, y, z + (y - (hy - 20)) * -0.12) for x, y, z in lower], 5.5, False, jaw=True, width=1.7, jitter=0.35)
    upper = arc(hx, hy - 17, hz - 3.6, 12.5, 14.5, -1.15, 1.15, 9)
    teeth_row(g, upper, 2.8, True, width=1.3, jitter=0.2, fang_len=1.4)
    # bulging eyes on top of the head, fin ears behind them
    for sx in (-1, 1):
        g.add(g.ellipsoid((hx + sx * 9.5, hy - 6, hz + 8), (6.5, 7, 6)), "Base")
        eye(g, (hx + sx * 10, hy - 8.5, hz + 12), 7, (sx * 0.35, -1, 0.15))
        for k in range(3):
            g.add(g.box((hx + sx * (15 + k * 2.5), hy + 4 + k * 2.2, hz + 3 + k * 1.5), (2.4, 1.0, 4.5 - k), rz=sx * 0.5), "Fin")
            g.add(g.box((hx + sx * (15 + k * 2.5), hy + 4 + k * 2.2, hz + 7.5 - k * 0.4), (0.9, 0.9, 1.4)), "Accent")
    # dorsal spines down the back (behind the neck, +Y)
    spn = np.array(sp, np.float32)
    for i in range(2, N - 1):
        p = spn[i]
        h = 7 + 6 * math.sin(i / N * math.pi)
        base = (p[0], p[1] + radii[i] * 0.8, p[2])
        g.add(g.box((base[0], base[1] + h * 0.45, base[2] + 1), (1.1, h * 0.5, 1.8), rx=-0.5), "Accent")
        g.add(g.box((base[0], base[1] + h * 0.3, base[2] - 1.5), (0.7, h * 0.35, 2.6), rx=-0.5), "Fin")
    # a hump of the body behind it (the beast is much longer than what stands up)
    hump, ht = g.tube([(42, 86, -6), (44, 92, 10), (46, 96, -4)], [9, 10, 8])
    g.add(hump, "Base")
    g.skin_scale = 6.5
    return g


def lanternmaw():
    """a head the size of a house: a round lure-fish with the widest gape of the pack, long needle teeth, a glowing
    bulb hanging from a stalk on its forehead, small pop eyes high up, stubby fins."""
    g = Beast(120, 112, 140, water=12, seed=202)
    cx, cy, cz = 60, 60, 52
    rx, ry, rz = 46, 42, 44
    body = g.ellipsoid((cx, cy, cz), (rx, ry, rz))
    g.add(body, lambda m: np.where((g.P[..., 2] < cz - 8) & (g.P[..., 1] < cy + 10), Z["Belly"], Z["Base"]).astype(np.int8))
    # the gape: a wide wedge across the front
    cav = np.maximum(g.ellipsoid((cx, cy - 30, cz - 4), (36, 30, 17)), -(g.P[..., 1] - (cy - 60)))
    g.paint(cav - 1.5, "Mouth")
    g.cut(cav)
    # lower jaw = the front-bottom chunk of the head, under the gape
    jm = (g.zone > 0) & (g.P[..., 2] < cz - 10) & (g.P[..., 1] < cy - 6)
    g.set_jaw(jm)
    g.add(g.ellipsoid((cx, cy - 22, cz - 20), (24, 18, 4)), "Tongue", jaw=True)
    g.mark("JawHinge", (cx, cy - 2, cz - 12))
    g.mark("Mouth", (cx, cy - 32, cz - 4))

    def front_y(x, z):
        k = 1 - ((x - cx) / rx) ** 2 - ((z - cz) / rz) ** 2
        return cy - ry * math.sqrt(max(k, 0.02))

    up = [(x, front_y(x, cz + 11) + 4, cz + 11.5) for x, _, _ in arc(cx, 0, 0, 33, 0, -1.2, 1.2, 13)]
    teeth_row(g, up, 9, True, width=1.8, jitter=0.25, fang_len=1.5)
    lo = [(x, front_y(x, cz - 19) + 4, cz - 20) for x, _, _ in arc(cx, 0, 0, 31, 0, -1.15, 1.15, 12)]
    teeth_row(g, lo, 8, False, jaw=True, width=1.8, jitter=0.25, fang_len=1.5)
    # lure: stalk from the forehead arching forward, glowing bulb
    stalk, _ = g.tube([(cx, cy - 22, cz + 38), (cx, cy - 26, cz + 58), (cx, cy - 46, cz + 72), (cx, cy - 64, cz + 66), (cx, cy - 72, cz + 52)],
                      [3.2, 2.8, 2.4, 2.0, 1.7])
    g.add(stalk, "Accent")
    g.add(g.sphere((cx, cy - 73, cz + 44), 7.5), "Glow")
    g.add(g.ellipsoid((cx, cy - 73, cz + 51), (4.5, 4.5, 2.2)), "Accent")
    g.mark("Lure", (cx, cy - 73, cz + 44))
    # pop eyes high on the head
    for sx in (-1, 1):
        g.add(g.ellipsoid((cx + sx * 22, cy - 28, cz + 26), (8, 8, 7)), "Base")
        eye(g, (cx + sx * 23, cy - 31, cz + 29), 8.2, (sx * 0.3, -1, 0.05))
        # stubby fins
        g.add(g.ellipsoid((cx + sx * 46, cy + 8, cz - 22), (5, 14, 9)), "Fin")
        for k in range(4):
            g.add(g.box((cx + sx * 48, cy + 1 + k * 5, cz - 22 + k * 1.2), (1.3, 1.0, 9 - k)), "Accent")
    # dorsal ridge of spines on the crown
    for k in range(6):
        a = 0.15 + k * 0.22
        y = cy - 6 + k * 9
        zt = cz + rz * math.cos(a * 0.9) - 2
        g.add(g.box((cx, y, zt + 5), (1.4, 2.2, 7 - k * 0.6), rx=-0.4 - k * 0.12), "Accent")
    g.skin_scale = 7.5
    return g


def grumblehulk():
    """a block-headed whale rising nose-first: a flat front face with a checkerboard grin of huge blunt teeth,
    small droopy eyes under heavy brows, barnacle crusts and two blowholes on top, throat pleats."""
    g = Beast(120, 104, 132, water=12, seed=303)
    cx, cy = 60, 54
    head = g.box((cx, cy, 60), (40, 32, 56), round_=11)
    g.add(head, lambda m: np.where(g.P[..., 1] < cy - 22, Z["Belly"], Z["Base"]).astype(np.int8))
    fy = cy - 32  # front face
    # throat pleats: vertical grooves of BellyDk on the front under the mouth
    pleat = (np.floor(g.P[..., 0] / 4) % 2 == 0) & (g.P[..., 2] < 44)
    g.zone[(g.zone == Z["Belly"]) & pleat] = Z["BellyDk"]
    # wide grin across the front face
    cav = g.box((cx, fy + 8, 56), (31, 13, 9), round_=3)
    g.paint(cav - 1.2, "Mouth")
    g.cut(cav)
    jm = (g.zone > 0) & (g.P[..., 2] < 50) & (g.P[..., 1] < cy - 4)
    g.set_jaw(jm)
    g.add(g.box((cx, fy + 11, 48.5), (24, 8, 1.4)), "Tongue", jaw=True)
    g.mark("JawHinge", (cx, cy, 50))
    g.mark("Mouth", (cx, fy + 4, 56))
    # checkerboard grin: big square teeth, upper row hanging, lower row standing
    for k in range(9):
        x = cx - 28 + k * 7
        tooth(g, (x, fy + 1.5, 64.5), 5.5, True, "Peg", 3.0)
        tooth(g, (x, fy + 1.5, 64.5), 6.5, True, "Fang", 3.0)
        tooth(g, (x + 3.5, fy + 1.5, 47.2), 5.0, False, "Peg", 3.0, jaw=True)
        tooth(g, (x + 3.5, fy + 1.5, 47.2), 6.0, False, "Fang", 3.0, jaw=True)
    # droopy eyes under heavy brows on the front corners
    for sx in (-1, 1):
        eye(g, (cx + sx * 27, fy + 2, 88), 6.5, (sx * 0.25, -1, -0.1), lid=(-sx * 0.35, 0.42))
        g.add(g.box((cx + sx * 27, fy - 1, 96), (11, 4, 2.5), rz=0, rx=0.0, round_=1), "BaseDk")
        # flippers at the water line
        g.add(g.box((cx + sx * 44, cy + 2, 16), (8, 18, 3), rx=0.3, round_=2), "Fin")
    # blowholes
    for sx in (-1, 1):
        g.add(g.ellipsoid((cx + sx * 6, cy + 2, 116.5), (4.5, 3, 2)), "Belly")
        g.cut(g.ellipsoid((cx + sx * 6, cy + 2, 117.5), (2.6, 1.6, 2.5)))
    # barnacle crusts: clusters of little rings on the top and upper sides
    rng = np.random.default_rng(9)
    clusters = [(cx - 24, cy + 10, 115), (cx + 20, cy - 12, 115), (cx + 39, cy + 12, 92), (cx - 39, cy - 6, 98), (cx - 8, cy + 26, 108)]
    for (bx, by, bz) in clusters:
        for _ in range(7):
            ox, oy = rng.normal(0, 4.5, 2)
            r = rng.uniform(1.6, 3.0)
            x, y = bx + ox, by + oy
            if abs(x - cx) > 36:
                x = cx + math.copysign(41.5, x - cx)
                c = (x, y, bz + rng.normal(0, 4))
                g.add(g.box(c, (r * 0.9, r, r)), "Accent")
                g.cut(g.box((c[0] + math.copysign(r * 0.7, x - cx), c[1], c[2]), (r * 0.5, r * 0.45, r * 0.45)))
            else:
                c = (x, y, bz + 3)
                g.add(g.box(c, (r, r, r * 0.9)), "Accent")
                g.cut(g.box((c[0], c[1], c[2] + r * 0.6), (r * 0.45, r * 0.45, r * 0.6)))
    g.skin_scale = 7.0
    return g


def crownshell():
    """crustacean dragon: a neck of overlapping armor shingles, a horned crown on a beaked dragon head, two long
    feelers, and a pair of giant pincers rising from the sea beside it."""
    g = Beast(150, 100, 156, water=12, seed=404)
    N = 14
    sp, radii = [], []
    for i in range(N):
        t = i / (N - 1)
        sp.append((75 + math.sin(t * math.pi * 1.1) * 6, 56 + math.sin(t * math.pi * 1.5 + 0.6) * 8 - t * 6, t * 104))
        radii.append(14.0 - 4.0 * t)
    d, tp = g.tube(sp, radii)
    shingle = d - 2.4 * ((tp * 13) % 1)  # each plate flares out at its lower edge
    g.add(shingle, spine_colors(g, sp, radii, tp, 0.5, plates=13))
    # plate rims in Accent: the flared lower edge of every shingle
    rim = (((tp * 13) % 1) > 0.82) & (g.zone == Z["Base"])
    g.zone[rim] = Z["Accent"]
    top = sp[-1]
    hx, hy, hz = top[0], top[1] - 6, top[2] + 9
    skull = np.minimum(g.ellipsoid((hx, hy + 2, hz + 1), (13, 15, 10)), g.box((hx, hy - 15, hz + 1), (9, 12, 5), round_=3))
    g.add(skull, "Base")
    g.add(g.box((hx, hy - 25, hz + 1.5), (5, 4, 4.5), rx=0.3, round_=1.5), "Accent")  # beak tip
    cav = g.box((hx, hy - 15, hz - 4.2), (8.2, 12, 2.6), rx=-0.1)
    g.paint(cav - 1.2, "Mouth")
    g.cut(cav)
    g.add(g.box((hx, hy - 13, hz - 9), (8.8, 13, 3), rx=0.16, round_=1.5), lambda m: np.where(g.P[..., 2] < hz - 10, Z["Belly"], Z["Base"]).astype(np.int8), jaw=True)
    g.add(g.box((hx, hy - 10, hz - 6.8), (5.5, 8, 1)), "Tongue", jaw=True)
    g.mark("JawHinge", (hx, hy + 2, hz - 7))
    g.mark("Mouth", (hx, hy - 18, hz - 4))
    teeth_row(g, arc(hx, hy - 14, hz - 1.8, 8, 11, -1.1, 1.1, 8), 2.6, True, width=1.1, jitter=0.15)
    teeth_row(g, arc(hx, hy - 13, hz - 6.4, 8, 12.5, -1.1, 1.1, 8), 2.4, False, jaw=True, width=1.1, jitter=0.15)
    # crown of horns around the back of the skull
    for k in range(7):
        a = -1.25 + k * (2.5 / 6)
        bx, by = hx + math.sin(a) * 11, hy + 5 + (1 - math.cos(a)) * 4
        h = 15 - abs(k - 3) * 2.4
        pts = [(bx, by, hz + 7), (bx + math.sin(a) * 3, by + 4, hz + 7 + h * 0.6), (bx + math.sin(a) * 5, by + 9, hz + 7 + h)]
        hd, _ = g.tube(pts, [2.4, 1.6, 0.6])
        g.add(hd, "Accent")
    # feelers: long thin, sweeping up and back
    for sx in (-1, 1):
        pts = [(hx + sx * 4, hy - 20, hz + 5)]
        for k in range(1, 9):
            t = k / 8
            pts.append((hx + sx * (4 + t * 26), hy - 20 + t * 40, hz + 5 + math.sin(t * math.pi) * 26 - t * 6))
        fd, _ = g.tube(pts, [1.3] * len(pts))
        g.add(fd, "Accent")
        eye(g, (hx + sx * 9.5, hy - 9, hz + 6.5), 4.8, (sx * 0.45, -1, 0.15))
        g.add(g.box((hx + sx * 9.5, hy - 9, hz + 11.5), (5.5, 4.5, 1.6), rz=sx * 0.25), "Accent")  # brow plate
    # the pincers: an arm rising out of the water + a big claw, open
    for sx in (-1, 1):
        ax = 75 + sx * 52
        arm, at = g.tube([(ax, 50, -4), (ax - sx * 2, 46, 16), (ax - sx * 6, 40, 30)], [7, 6.5, 6])
        g.add(arm - 1.2 * ((at * 4) % 1), "Base")
        cx_, cy_, cz_ = ax - sx * 8, 36, 40
        g.add(g.ellipsoid((cx_, cy_, cz_), (10, 9, 11)), "Base")
        upper, _ = g.tube([(cx_, cy_ - 4, cz_ + 4), (cx_, cy_ - 16, cz_ + 12), (cx_, cy_ - 25, cz_ + 10)], [6.5, 4.5, 1.2])
        lower, _ = g.tube([(cx_, cy_ - 4, cz_ - 4), (cx_, cy_ - 15, cz_ - 7), (cx_, cy_ - 22, cz_ - 3)], [5, 3.5, 1.2])
        g.add(upper, "Accent")
        g.add(lower, "Accent")
        for k in range(4):
            g.add(g.box((cx_, cy_ - 9 - k * 4, cz_ + 7.5 - k * 0.2), (1.0, 0.9, 1.6)), "BaseDk")
    # back spikes along the shingles
    spn = np.array(sp, np.float32)
    for i in range(1, N - 1, 1):
        p = spn[i]
        g.add(g.box((p[0], p[1] + radii[i] + 2.5, p[2]), (1.4, 3.4, 1.4), rx=-0.6), "Accent")
    g.skin_scale = 6.0
    return g


def frillfin():
    """slender sea dragon on a tall S neck; a small mean head with a huge fan frill of spines and webbing behind it,
    smaller frills down the neck."""
    g = Beast(120, 90, 156, water=10, seed=505)
    N = 16
    sp, radii = [], []
    for i in range(N):
        t = i / (N - 1)
        sp.append((60 + math.sin(t * math.pi * 1.6) * 10, 50 + math.sin(t * math.pi * 1.8 + 0.2) * 12 - t * 8, t * 112))
        radii.append(10.5 - 3.8 * t)
    d, tp = g.tube(sp, radii)
    g.add(d, spine_colors(g, sp, radii, tp, 0.42, plates=30))
    top = sp[-1]
    hx, hy, hz = top[0], top[1] - 7, top[2] + 7
    skull = np.minimum(g.ellipsoid((hx, hy + 1, hz), (9, 11, 7.5)), g.ellipsoid((hx, hy - 12, hz), (6.5, 12, 4.8)))
    g.add(skull, "Base")
    cav = g.box((hx, hy - 13, hz - 3.2), (5.6, 11, 1.8), rx=-0.12)
    g.paint(cav - 1.1, "Mouth")
    g.cut(cav)
    g.add(g.box((hx, hy - 11, hz - 6.6), (5.8, 11.5, 2.2), rx=0.18, round_=1), lambda m: np.where(g.P[..., 2] < hz - 7.5, Z["Belly"], Z["Base"]).astype(np.int8), jaw=True)
    g.add(g.box((hx, hy - 9, hz - 5), (3.5, 7, 0.8)), "Tongue", jaw=True)
    g.mark("JawHinge", (hx, hy + 1, hz - 5))
    g.mark("Mouth", (hx, hy - 16, hz - 3))
    teeth_row(g, arc(hx, hy - 13, hz - 1.6, 5.2, 10, -1.1, 1.1, 8), 2.3, True, width=0.9, jitter=0.2, fang_len=1.7)
    teeth_row(g, arc(hx, hy - 12, hz - 4.6, 5.2, 10.5, -1.1, 1.1, 8), 2.0, False, jaw=True, width=0.9, jitter=0.2, fang_len=1.7)
    for sx in (-1, 1):
        eye(g, (hx + sx * 6.5, hy - 6, hz + 3.5), 3.6, (sx * 0.5, -1, 0.2), lid=(sx * 0.5, 0.25))
    # the great frill: a thin fan behind the head (x-z plane), scalloped, with spines
    fy = hy + 9
    rel = g.P - np.array([hx, fy, hz + 2], np.float32)
    ang = np.arctan2(rel[..., 2], rel[..., 0])  # 0 = right, pi/2 = up
    rr = np.hypot(rel[..., 0], rel[..., 2])
    n_sp = 9
    a0, a1 = -0.55, math.pi + 0.55
    inside_ang = (ang > a0) & (ang < a1) | (ang < -math.pi + 0.55)
    k = (ang - a0) / (a1 - a0) * (n_sp - 1)
    scallop = 30 - 6 * np.abs(np.sin(k * math.pi))
    fan = (np.abs(rel[..., 1] - rr * 0.18) < 1.0) & (rr < scallop) & (rr > 8) & ((ang > a0) & (ang < a1))
    g.add(np.where(fan, -1, 1), "Fin")
    for i in range(n_sp):
        a = a0 + (a1 - a0) * i / (n_sp - 1)
        L = 33
        pts = [(hx + math.cos(a) * 7, fy + 1.2, hz + 2 + math.sin(a) * 7), (hx + math.cos(a) * L, fy + L * 0.18, hz + 2 + math.sin(a) * L)]
        sd, _ = g.tube(pts, [1.8, 0.8])
        g.add(sd, "Accent")
    # neck frills
    spn = np.array(sp, np.float32)
    for i in range(3, N - 2, 2):
        p = spn[i]
        h = 6 + 3 * math.sin(i / N * math.pi)
        g.add(g.box((p[0], p[1] + radii[i] + h * 0.4, p[2]), (0.8, h * 0.5, 3.2), rx=-0.4), "Fin")
        g.add(g.box((p[0], p[1] + radii[i] + h * 0.8, p[2] + 1.6), (1.0, 1.0, 1.0)), "Accent")
        for sx in (-1, 1):
            g.add(g.box((p[0] + sx * (radii[i] + 2.5), p[1] + 2, p[2]), (2.5, 0.8, 3), rz=sx * 0.4), "Fin")
    g.skin_scale = 5.5
    return g


SPECIES = {"Bramblejaw": bramblejaw, "Lanternmaw": lanternmaw, "Grumblehulk": grumblehulk, "Crownshell": crownshell, "Frillfin": frillfin}

# preview looks: (palette, pattern, teeth, pupil) x 3 per species
LOOKS = {
    "Bramblejaw": [("Lagoon", "Stripes", "Fang", "Dot"), ("Ember", "Spots", "Peg", "Pin"), ("Bruise", "Bands", "Fang", "Slit")],
    "Lanternmaw": [("Abyss", "Speckle", "Fang", "Dot"), ("Mustard", "Spots", "Fang", "Pin"), ("Rose", "Patches", "Peg", "Dot")],
    "Grumblehulk": [("Slate", "Speckle", "Peg", "Dot"), ("Mint", "Stripes", "Peg", "Pin"), ("Tangerine", "Bands", "Fang", "Dot")],
    "Crownshell": [("Coral", "Bands", "Fang", "Dot"), ("Kelp", "Spots", "Peg", "Slit"), ("Shiny", "Speckle", "Fang", "Dot")],
    "Frillfin": [("Ember", "Stripes", "Fang", "Slit"), ("Seafoam", "Spots", "Fang", "Dot"), ("Albino", "Bands", "Peg", "Dot")],
}


# ---------------------------------------------------------------- preview
def apply_look(objs, pal, pattern, teeth, pupil):
    cols = zone_colors(pal)
    for key, m in MATS.items():
        c = cols.get(key, [1, 0, 1])
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*[c_ ** 2.2 for c_ in c], 1)
        if key == "Glow":
            b.inputs["Emission Color"].default_value = (*[c_ ** 2.2 for c_ in c], 1)
            b.inputs["Emission Strength"].default_value = 4
    for o in objs:
        n = re.sub(r"__\d+$", "", o.name)
        n = n[4:] if n.startswith("Jaw_") else n
        show = True
        if n.startswith("Pat_"):
            show = n == "Pat_" + pattern
        elif n.startswith("Teeth_"):
            show = n == "Teeth_" + teeth
        elif n.startswith("Pupil_"):
            show = n == "Pupil_" + pupil
        elif n.startswith("Mk_"):
            show = False
        o.hide_render = not show


def scene_setup():
    sc = bpy.context.scene
    try:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 720, 900
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.42, 0.66, 0.95, 1)
    bg.inputs[1].default_value = 0.9
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.0
    sun.data.angle = math.radians(8)
    sun.rotation_euler = (math.radians(48), math.radians(8), math.radians(-30))
    sc.collection.objects.link(sun)
    # sea
    bpy.ops.mesh.primitive_plane_add(size=2000, location=(0, 0, 0))
    sea = bpy.context.object
    sea.name = "PreviewSea"
    m = bpy.data.materials.new("sea")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.03, 0.22, 0.45, 1)
    b.inputs["Roughness"].default_value = 0.25
    sea.data.materials.append(m)
    # foam ring + a little sloop for scale (45 studs long, mast 38)
    return sc


def add_scale_ship(voxel_studs, at):
    s = 1 / voxel_studs
    hull = bpy.data.materials.new("hull")
    hull.use_nodes = True
    hull.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.35, 0.18, 0.08, 1)
    sail = bpy.data.materials.new("sail")
    sail.use_nodes = True
    sail.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.9, 0.86, 0.75, 1)
    objs = []
    bpy.ops.mesh.primitive_cube_add(size=1, location=(at[0], at[1], 2.5 * s))
    o = bpy.context.object
    o.scale = (14 * s, 45 * s, 7 * s)
    o.data.materials.append(hull)
    objs.append(o)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.8 * s, depth=38 * s, location=(at[0], at[1], 22 * s))
    o = bpy.context.object
    o.data.materials.append(hull)
    objs.append(o)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(at[0], at[1] + 1 * s, 24 * s))
    o = bpy.context.object
    o.scale = (16 * s, 0.6 * s, 22 * s)
    o.data.materials.append(sail)
    objs.append(o)
    for o in objs:
        o.rotation_euler = (0, 0, math.radians(35))
    return objs


def render_variants(name, objs, height_studs, voxel_dims, out_png):
    sc = bpy.context.scene
    pals = load_palettes()
    nx, ny, nz = voxel_dims
    vstuds = height_studs / max(1, nz - 10)
    ship = add_scale_ship(vstuds, (nx * 0.62, -ny * 0.95))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 32
    sc.collection.objects.link(cam)
    dist = max(nx * 1.1, nz) * 1.18
    az = math.radians(-38)
    cam.location = (math.sin(az) * dist, -math.cos(az) * dist, nz * 0.3)
    target = Vector((nx * 0.08, 0, nz * 0.5))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    tiles = []
    for i, (pal, pat, teeth, pupil) in enumerate(LOOKS[name]):
        apply_look(objs, pals[pal], pat, teeth, pupil)
        path = out_png.replace(".png", "_v%d.png" % (i + 1))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        tiles.append(path)
    # stitch side by side
    imgs = [bpy.data.images.load(p) for p in tiles]
    w, h = imgs[0].size
    arr = np.zeros((h, w * len(imgs), 4), np.float32)
    for i, im in enumerate(imgs):
        a = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
        arr[:, i * w:(i + 1) * w] = a
    out = bpy.data.images.new(name + "_sheet", w * len(imgs), h, alpha=True)
    out.pixels[:] = arr.ravel()
    out.filepath_raw = out_png
    out.file_format = "PNG"
    out.save()
    for p in tiles:
        try:
            os.remove(p)
        except OSError:
            pass
    for o in ship + [cam]:
        bpy.data.objects.remove(o)
    print("SHEET", out_png)


HEIGHT = {"Bramblejaw": 90, "Lanternmaw": 75, "Grumblehulk": 80, "Crownshell": 88, "Frillfin": 100}


def main():
    os.makedirs(OUT, exist_ok=True)
    for key, fn in SPECIES.items():
        if ONLY and key not in ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        MATS.clear()
        g = fn()
        g.flecks()
        g.finish()
        g.skin_patterns()
        objs = mesh_beast(g, key)
        if not NO_GLB:
            bpy.ops.object.select_all(action="DESELECT")
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "Beast_" + key + ".glb"), export_format="GLB", use_selection=True,
                                      export_apply=True, export_yup=True, export_materials="EXPORT")
        if PREVIEW:
            scene_setup()
            shots = SHOTS or os.path.join(OUT, "preview")
            os.makedirs(shots, exist_ok=True)
            render_variants(key, objs, HEIGHT[key], g.shape, os.path.join(os.path.abspath(shots), "seabeast_" + key + ".png"))


if __name__ == "__main__":
    main()
