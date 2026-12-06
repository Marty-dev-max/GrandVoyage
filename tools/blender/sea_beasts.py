"""Sea Beasts v2 (docs/Plan-SeaBeasts.md): giant voxel sea monsters that the game recolors per spawn.

Every beast is exported as ONE .glb holding many untextured MeshParts, one per color zone, so Roblox can tint each
with MeshPart.Color (a textured MeshPart ignores Color):
  Base, BaseDk (noise flecks of the base color), Belly, BellyDk, Accent, Fin, Mouth, Tongue, Eye, Glow
  Jaw_<zone>            the lower jaw (moves: the game swings it around Mk_JawHinge)
  Pat_<Stripes|Bands|Spots|Patches|Speckle>   a raised 1-voxel shell on the Base skin; the game keeps ONE
  [Jaw_]Teeth_<Peg|Fang>, Pupil_<Dot|Slit|Pin>  variants; the game keeps one of each
  Pieces: Beast_<Id>_Head / _Seg / _Tail (the body is chained in game like the Bay Serpent: Modules/SerpentChain);
  marker points (JawHinge, Mouth, Neck, Lure, Eyes, Axis) go to Config/SeaBeastVox.lua (generated)
A big zone is split into "<name>__<n>" chunks to stay under Roblox's triangle limit per MeshPart.
Faces are only made where a voxel meets empty space (or the other jaw group), so the meshes stay light.

  blender -b -P tools/blender/sea_beasts.py -- --out assets/models3d [--preview] [--shots docs/screenshots] [--only Lanternmaw]
Outputs Beast_<Id>_<Head|Seg|Tail>.glb (faces Blender -Y = Roblox forward). Palettes are read from src/shared/Config/SeaBeasts.lua so
the previews use the exact colors of the game. Upload: tools/upload_models.py (names Beast_<Id>_<Piece> -> Config/Models).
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


def to_rbx(v):
    """Blender (x, y, z), creature facing -Y  ->  Roblox (x, y, z), facing -Z (the importer turns it that way)"""
    return [round(float(-v[0]), 2), round(float(v[2]), 2), round(float(v[1]), 2)]


def mesh_beast(g, name):
    """-> objects centered on the piece's bounding box (AssetService pivots there), size + marks in Roblox axes"""
    fill = g.zone > 0
    allm = fill.copy()
    for m, _ in g.over.values():
        allm |= m
    idx = np.argwhere(allm)
    lo, hi = idx.min(0), idx.max(0) + 1
    center = ((lo + hi) / 2.0).astype(np.float32)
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
            objs.append(make_obj(nm, c, center, mat(mat_key(nm))))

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
    size = hi - lo
    marks = {nm: np.array(p, np.float32) - center for nm, p in g.marks.items()}
    print("PIECE", name, "voxels", int(fill.sum()), "quads", total, "parts", len(objs), "size", size.tolist())
    info = {"size": [int(size[0]), int(size[2]), int(size[1])], "marks": {k: to_rbx(v) for k, v in marks.items()}}
    return objs, info, marks


# ---------------------------------------------------------------- shared body bits
def axis_colors(g, cz, R, belly_k=0.45, plates=None, axis=1):
    """horizontal body piece (along Y): Base above, Belly underneath (z below the axis by belly_k x R)"""

    def fn(m):
        out = np.full(g.shape, Z["Base"], np.int8)
        belly = g.P[..., 2] < cz - R * belly_k
        out[belly] = Z["Belly"]
        if plates:
            out[belly & (np.floor(g.P[..., axis] / plates) % 2 == 0)] = Z["BellyDk"]
        return out

    return fn


def eye(g, c, r, look, lid=None):
    """big round cartoon eye: white ball + pupil variants on its front; lid = Base cap over the top (grumpy)"""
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
                  g.box((bx, by, bz + sgn * length * 0.4), (width, width, length * 0.4 + 0.5)), jaw)
    else:
        steps = max(3, int(length))
        for k in range(steps):
            t = k / steps
            w = width * (1 - t * 0.75)
            g.overlay(("Jaw_" if jaw else "") + "Teeth_Fang",
                      g.box((bx + lean[0] * t * length, by + lean[1] * t * length, bz + sgn * (t * length + 0.5)), (w, w, 0.75)), jaw)


def teeth_row(g, pts, length, down, jaw=False, width=1.6, jitter=0.0, fang_len=1.5):
    for p in pts:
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


# ---------------------------------------------------------------- Bramblejaw: the hunter eel
def bramblejaw_head():
    """flat wide head with a huge UNDERBITE: the crooked lower teeth stand outside the upper lip; bulging eyes on top,
    fin ears, a neck stub going back (+Y) where the body joins."""
    g = Beast(58, 100, 54, water=0, seed=101)
    hx, hy, hz = 29, 44, 24
    skull = np.minimum(g.ellipsoid((hx, hy + 2, hz), (16, 17, 11)), g.ellipsoid((hx, hy - 16, hz + 1), (15, 15, 7.5)))
    g.add(skull, lambda m: np.where(g.P[..., 2] < hz - 4, Z["Belly"], Z["Base"]).astype(np.int8))
    neck, _ = g.tube([(hx, hy + 8, hz - 2), (hx, hy + 30, hz - 6), (hx, hy + 48, hz - 9)], [12.5, 12.5, 12.5])
    g.add(neck, axis_colors(g, hz - 6, 12.5, 0.45, plates=3))
    g.mark("Neck", (hx, hy + 44, hz - 8.5))
    cav = g.box((hx, hy - 18, hz - 6.5), (12.5, 16, 3.2), rx=-0.12)
    g.paint(cav - 1.3, "Mouth")
    g.cut(cav)
    jawd = np.maximum(g.ellipsoid((hx, hy - 19, hz - 10.5), (15.5, 22, 6.5)), g.P[..., 2] - (hz - 8.6))
    g.add(jawd, lambda m: np.where(g.P[..., 2] < hz - 13, Z["Belly"], Z["Base"]).astype(np.int8), jaw=True)
    g.add(g.box((hx, hy - 14, hz - 9.2), (9, 12, 1.2), rx=0.12), "Tongue", jaw=True)
    g.mark("JawHinge", (hx, hy + 4, hz - 9))
    g.mark("Mouth", (hx, hy - 22, hz - 6))
    lower = arc(hx, hy - 20, hz - 8.4, 13.2, 19.5, -1.25, 1.25, 11)
    teeth_row(g, lower, 6.0, False, jaw=True, width=1.8, jitter=0.35)
    upper = arc(hx, hy - 17, hz - 3.6, 12.5, 14.5, -1.15, 1.15, 9)
    teeth_row(g, upper, 2.8, True, width=1.3, jitter=0.2, fang_len=1.4)
    for sx in (-1, 1):
        g.add(g.ellipsoid((hx + sx * 9.5, hy - 6, hz + 8), (6.5, 7, 6)), "Base")
        eye(g, (hx + sx * 10, hy - 8.5, hz + 12), 7, (sx * 0.35, -1, 0.15))
        g.mark("Eye" + ("R" if sx > 0 else "L"), (hx + sx * 10, hy - 8.5, hz + 12))
        for k in range(3):
            g.add(g.box((hx + sx * (15 + k * 2.5), hy + 4 + k * 2.2, hz + 3 + k * 1.5), (2.4, 1.0, 4.5 - k), rz=sx * 0.5), "Fin")
            g.add(g.box((hx + sx * (15 + k * 2.5), hy + 4 + k * 2.2, hz + 7.5 - k * 0.4), (0.9, 0.9, 1.4)), "Accent")
    # first dorsal spines on the neck stub
    for k in range(2):
        y = hy + 22 + k * 14
        zc = hz - 2 - k * 3 + 12.5
        g.add(g.box((hx, y, zc + 4), (1.1, 2.2, 5), rx=0.5), "Accent")
        g.add(g.box((hx, y + 3, zc + 2), (0.7, 3.5, 3), rx=0.5), "Fin")
    g.skin_scale = 6.5
    return g


def bramblejaw_seg():
    """one body segment: round eel body along Y, belly plates underneath, a dorsal spine + web on top"""
    g = Beast(30, 40, 42, water=0, seed=111)
    cx, cz, R = 15, 14, 12.5
    body, _ = g.tube([(cx, 6, cz), (cx, 34, cz)], [R, R])
    g.add(body, axis_colors(g, cz, R, 0.45, plates=3))
    g.add(g.box((cx, 22, cz + R + 6), (1.2, 3.5, 6.5), rx=0.55), "Accent")
    g.add(g.box((cx, 27, cz + R + 3), (0.8, 5, 3.5), rx=0.55), "Fin")
    g.mark("Axis", (cx, 20, cz))
    g.skin_scale = 6.5
    return g


def bramblejaw_tail():
    """tapering tail + a tall ragged tail fin"""
    g = Beast(30, 76, 54, water=0, seed=121)
    cx, cz = 15, 25
    body, tp = g.tube([(cx, 6, cz), (cx, 30, cz), (cx, 56, cz + 1)], [11.5, 8, 3.5])
    g.add(body, axis_colors(g, cz, 9, 0.45, plates=3))
    rel_y = g.P[..., 1] - 46
    h = 24 - np.abs(rel_y) * 0.55
    fin = (np.abs(g.P[..., 0] - cx) < 1.2) & (np.abs(g.P[..., 2] - cz) < h) & (g.P[..., 1] > 34) & (g.P[..., 1] < 74)
    g.add(np.where(fin, -1, 1), "Fin")
    for k in range(5):
        a = -0.9 + k * 0.45
        pts = [(cx, 42, cz), (cx, 42 + math.cos(a) * 28, cz + math.sin(a) * 26)]
        rd, _ = g.tube(pts, [1.6, 0.8])
        g.add(rd, "Accent")
    g.mark("Axis", (cx, 38, cz))
    g.skin_scale = 6.5
    return g


# ---------------------------------------------------------------- Lanternmaw: the gulper
def lanternmaw_head():
    """a head the size of a house: a round lure-fish with the widest gape, long needle teeth, a glowing bulb on a stalk
    (the weak point), small pop eyes, stubby fins; the body joins at the back."""
    g = Beast(104, 118, 112, water=0, seed=202)
    cx, cy, cz = 52, 70, 46
    rx, ry, rz = 44, 40, 40
    body = g.ellipsoid((cx, cy, cz), (rx, ry, rz))
    g.add(body, lambda m: np.where((g.P[..., 2] < cz - 8) & (g.P[..., 1] < cy + 10), Z["Belly"], Z["Base"]).astype(np.int8))
    cav = np.maximum(g.ellipsoid((cx, cy - 30, cz - 4), (35, 30, 17)), -(g.P[..., 1] - (cy - 60)))
    g.paint(cav - 1.5, "Mouth")
    g.cut(cav)
    jm = (g.zone > 0) & (g.P[..., 2] < cz - 10) & (g.P[..., 1] < cy - 6)
    g.set_jaw(jm)
    g.add(g.ellipsoid((cx, cy - 22, cz - 20), (24, 18, 4)), "Tongue", jaw=True)
    g.mark("JawHinge", (cx, cy - 2, cz - 12))
    g.mark("Mouth", (cx, cy - 30, cz - 4))
    g.mark("Neck", (cx, cy + 32, cz - 4))

    def front_y(x, z):
        k = 1 - ((x - cx) / rx) ** 2 - ((z - cz) / rz) ** 2
        return cy - ry * math.sqrt(max(k, 0.02))

    up = [(x, front_y(x, cz + 11) + 4, cz + 11.5) for x, _, _ in arc(cx, 0, 0, 32, 0, -1.2, 1.2, 13)]
    teeth_row(g, up, 9, True, width=1.8, jitter=0.25, fang_len=1.5)
    lo = [(x, front_y(x, cz - 19) + 4, cz - 20) for x, _, _ in arc(cx, 0, 0, 30, 0, -1.15, 1.15, 12)]
    teeth_row(g, lo, 8, False, jaw=True, width=1.8, jitter=0.25, fang_len=1.5)
    stalk, _ = g.tube([(cx, cy - 20, cz + 36), (cx, cy - 26, cz + 54), (cx, cy - 44, cz + 62), (cx, cy - 58, cz + 54)],
                      [3.4, 3.0, 2.6, 2.1])
    g.add(stalk, "Accent")
    g.add(g.sphere((cx, cy - 60, cz + 44), 8), "Glow")
    g.add(g.ellipsoid((cx, cy - 59, cz + 51.5), (4.8, 4.8, 2.4)), "Accent")
    g.mark("Lure", (cx, cy - 60, cz + 44))
    for sx in (-1, 1):
        g.add(g.ellipsoid((cx + sx * 22, cy - 28, cz + 26), (8, 8, 7)), "Base")
        eye(g, (cx + sx * 23, cy - 31, cz + 29), 8.5, (sx * 0.3, -1, 0.05))
        g.mark("Eye" + ("R" if sx > 0 else "L"), (cx + sx * 23, cy - 31, cz + 29))
        g.add(g.ellipsoid((cx + sx * 44, cy + 8, cz - 20), (5, 14, 9)), "Fin")
        for k in range(4):
            g.add(g.box((cx + sx * 46, cy + 1 + k * 5, cz - 20 + k * 1.2), (1.3, 1.0, 9 - k)), "Accent")
    for k in range(6):
        a = 0.15 + k * 0.22
        y = cy - 4 + k * 8
        zt = cz + rz * math.cos(a * 0.9) - 3
        g.add(g.box((cx, y, zt + 5), (1.4, 2.2, 7 - k * 0.6), rx=-0.4 - k * 0.12), "Accent")
    g.skin_scale = 7.5
    return g


def lanternmaw_seg():
    """a fat body segment, round belly, little side fins"""
    g = Beast(66, 48, 64, water=0, seed=212)
    cx, cz, R = 33, 30, 27
    g.add(g.ellipsoid((cx, 24, cz), (R, 22, R * 0.95)), axis_colors(g, cz, R, 0.3, plates=4))
    for sx in (-1, 1):
        g.add(g.ellipsoid((cx + sx * (R + 2), 26, cz - 8), (3, 9, 6)), "Fin")
    for k in range(2):
        g.add(g.box((cx, 18 + k * 12, cz + R * 0.95 + 3), (1.3, 2, 4.5), rx=-0.5), "Accent")
    g.mark("Axis", (cx, 24, cz))
    g.skin_scale = 7.5
    return g


def lanternmaw_tail():
    """short tapered rump + a big forked tail fin"""
    g = Beast(44, 84, 84, water=0, seed=222)
    cx, cz = 22, 42
    body, _ = g.tube([(cx, 6, cz), (cx, 26, cz), (cx, 42, cz)], [19, 13, 6])
    g.add(body, axis_colors(g, cz, 16, 0.3, plates=4))
    rel = g.P - np.array([cx, 38, cz], np.float32)
    ang = np.arctan2(rel[..., 2], rel[..., 1])  # 0 = straight back
    rr = np.hypot(rel[..., 1], rel[..., 2])
    fork = np.abs(np.abs(ang) - 0.62) < 0.42
    fin = (np.abs(rel[..., 0]) < 1.3) & fork & (rr < 44 - np.abs(np.abs(ang) - 0.62) * 30) & (rel[..., 1] > 0)
    g.add(np.where(fin, -1, 1), "Fin")
    for s in (-1, 1):
        for k in range(3):
            a = s * (0.4 + k * 0.22)
            rd, _ = g.tube([(cx, 40, cz), (cx, 40 + math.cos(a) * 38, cz + math.sin(a) * 38)], [1.8, 0.9])
            g.add(rd, "Accent")
    g.mark("Axis", (cx, 24, cz))
    g.skin_scale = 7.5
    return g


SPECIES = {
    "Bramblejaw": {"Head": bramblejaw_head, "Seg": bramblejaw_seg, "Tail": bramblejaw_tail},
    "Lanternmaw": {"Head": lanternmaw_head, "Seg": lanternmaw_seg, "Tail": lanternmaw_tail},
}
# preview chain (voxels, like Config/SeaBeasts body): segments, spacing, shrink
CHAIN = {"Bramblejaw": (14, 20, 0.03), "Lanternmaw": (5, 34, 0.1)}
VOXEL = {"Bramblejaw": 0.75, "Lanternmaw": 0.85}  # studs per voxel (Config/SeaBeasts voxel)

# preview looks: (palette, pattern, teeth, pupil) x 3 per species
LOOKS = {
    "Bramblejaw": [("Lagoon", "Stripes", "Fang", "Dot"), ("Ember", "Spots", "Peg", "Pin"), ("Bruise", "Bands", "Fang", "Slit")],
    "Lanternmaw": [("Abyss", "Speckle", "Fang", "Dot"), ("Mustard", "Spots", "Fang", "Pin"), ("Albino", "Patches", "Peg", "Dot")],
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
            b.inputs["Emission Strength"].default_value = 1.6
    for o in objs:
        n = re.sub(r"__\d+$", "", o.name.split(".")[0])
        n = n[4:] if n.startswith("Jaw_") else n
        show = True
        if n.startswith("Pat_"):
            show = n == "Pat_" + pattern
        elif n.startswith("Teeth_"):
            show = n == "Teeth_" + teeth
        elif n.startswith("Pupil_"):
            show = n == "Pupil_" + pupil
        o.hide_render = not show


def scene_setup():
    sc = bpy.context.scene
    try:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 900, 720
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
    bpy.ops.mesh.primitive_plane_add(size=6000, location=(0, 0, 0))
    sea = bpy.context.object
    m = bpy.data.materials.new("sea")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.03, 0.22, 0.45, 1)
    b.inputs["Roughness"].default_value = 0.25
    sea.data.materials.append(m)
    return sc


def add_scale_ship(s, at, yaw=35):
    """a 45-stud sloop with a 38-stud mast (s = voxels per stud)"""
    hull = bpy.data.materials.new("hull")
    hull.use_nodes = True
    hull.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.35, 0.18, 0.08, 1)
    sail = bpy.data.materials.new("sail")
    sail.use_nodes = True
    sail.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.9, 0.86, 0.75, 1)
    root = bpy.data.objects.new("ship", None)
    bpy.context.scene.collection.objects.link(root)
    for size, loc, m in (((14, 45, 7), (0, 0, 2.5), hull), ((1.6, 1.6, 38), (0, -4, 22), hull), ((16, 0.6, 22), (0, -3, 24), sail)):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(loc[0] * s, loc[1] * s, loc[2] * s))
        o = bpy.context.object
        o.scale = (size[0] * s, size[1] * s, size[2] * s)
        o.data.materials.append(m)
        o.parent = root
    root.location = at
    root.rotation_euler = (0, 0, math.radians(yaw))
    return root


def place_piece(objs, mat4):
    root = bpy.data.objects.new("piece", None)
    bpy.context.scene.collection.objects.link(root)
    for o in objs:
        o.parent = root
    root.matrix_world = mat4
    return root


def copy_piece(objs):
    out = []
    for o in objs:
        c = o.copy()
        bpy.context.scene.collection.objects.link(c)
        out.append(c)
    return out


def pose_beast(name, pieces, infos, rear):
    """head reared `rear` voxels over the water, the body dives in behind it and humps out of the sea further back"""
    from mathutils import Matrix
    head_objs, head_marks = pieces["Head"]
    head_at = Vector((0, 0, rear))
    neck = head_at + Vector(head_marks["Neck"].tolist())
    place_piece(head_objs, Matrix.Translation(head_at))
    segs, spacing, shrink = CHAIN[name]
    # path behind the neck (in the beast's frame: +Y = behind)
    pts = []
    for i in range(400):
        d = i * 2.0
        y = neck.y + d * 0.92
        x = neck.x + math.sin(d / 70) * 22
        z_neck = neck.z * max(0, 1 - d / (neck.z * 1.4 + 20)) ** 1.3
        hump = 10 * math.sin(d / 55 * math.pi) if d > neck.z * 1.4 + 20 else 0
        pts.append(Vector((x, y, z_neck + hump - 4 * (z_neck <= 0))))

    def sample(dist):
        walked = 0
        for a, b in zip(pts, pts[1:]):
            seg = (b - a).length
            if walked + seg >= dist:
                t = (dist - walked) / seg
                p = a.lerp(b, t)
                return p, (a - b).normalized()
            walked += seg
        return pts[-1], (pts[-2] - pts[-1]).normalized()

    d = spacing * 0.45
    for i in range(segs + 1):
        tail = i == segs
        k = 1 - shrink * i
        objs, marks = pieces["Tail" if tail else "Seg"]
        objs = copy_piece(objs)
        if tail:
            d += spacing * (1 - shrink * (i - 1)) * 0.3 + infos["Tail"]["size"][2] * 0.25 * k
        p, fwd = sample(d)
        # piece forward = -Y toward the head
        rot = (-fwd).to_track_quat("Y", "Z").to_matrix().to_4x4()
        axis = Vector(marks["Axis"].tolist())
        m4 = Matrix.Translation(p) @ rot @ Matrix.Scale(k, 4) @ Matrix.Translation(-axis)
        place_piece(objs, m4)
        d += spacing * k
        for o in objs:
            pieces.setdefault("_copies", []).append(o)
    for piece in ("Seg", "Tail"):
        for o in pieces[piece][0]:
            bpy.data.objects.remove(o)


def render_sheet(name, pieces, infos, out_png):
    sc = scene_setup()
    pals = load_palettes()
    vs = VOXEL[name]
    rear = 62 / vs
    pose_beast(name, pieces, infos, rear)
    H = max(infos["Head"]["size"])
    ship = add_scale_ship(1 / vs, (-H * 1.05, -H * 0.15, 0), yaw=70)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 32
    sc.collection.objects.link(cam)
    target = Vector((H * 0.05, H * 0.5, rear * 0.55))
    dist = H * 3.1
    cam.location = target + Vector((-0.55, -0.82, -0.05)) * dist
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    objs = [o for o in bpy.data.objects if o.type == "MESH" and o.data.materials and o.data.materials[0].name.startswith("Z_")]
    tiles = []
    for i, (pal, pat, teeth, pupil) in enumerate(LOOKS[name]):
        apply_look(objs, pals[pal], pat, teeth, pupil)
        path = out_png.replace(".png", "_v%d.png" % (i + 1))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        tiles.append(path)
    imgs = [bpy.data.images.load(p) for p in tiles]
    w, h = imgs[0].size
    arr = np.zeros((h, w * len(imgs), 4), np.float32)
    for i, im in enumerate(imgs):
        arr[:, i * w:(i + 1) * w] = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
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
    print("SHEET", out_png)


VOX_JSON = os.path.join(os.path.dirname(os.path.abspath(__file__)), "sea_beasts_vox.json")
VOX_LUA = os.path.join(ROOT, "src", "shared", "Config", "SeaBeastVox.lua")


def write_vox(new):
    import json
    data = json.load(open(VOX_JSON)) if os.path.exists(VOX_JSON) else {}
    data.update(new)
    json.dump(data, open(VOX_JSON, "w"), indent=1, sort_keys=True)
    v3 = lambda a: "{ %s, %s, %s }" % tuple(("%g" % (x + 0.0)).replace("-0", "0") if x == 0 else "%g" % x for x in a)
    lines = ["-- Generated by tools/blender/sea_beasts.py: every Sea Beast piece's size in voxels and its marker points",
             "-- (voxels from the piece's bounding-box center), Roblox axes (X right, Y up, -Z = the way it faces).",
             "-- Studs = voxels x Config/SeaBeasts species.voxel x the spawn's size. Do not edit by hand.", "return {"]
    for sp in sorted(data):
        lines.append("\t%s = {" % sp)
        for piece in sorted(data[sp]):
            info = data[sp][piece]
            marks = ", ".join("%s = %s" % (k, v3(v)) for k, v in sorted(info["marks"].items()))
            lines.append("\t\t%s = { size = %s, marks = { %s } }," % (piece, v3(info["size"]), marks))
        lines.append("\t},")
    lines.append("}")
    open(VOX_LUA, "w", encoding="utf-8").write("\n".join(lines) + "\n")


def main():
    os.makedirs(OUT, exist_ok=True)
    vox = {}
    for key, builders in SPECIES.items():
        if ONLY and key not in ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        MATS.clear()
        pieces, infos = {}, {}
        for piece, fn in builders.items():
            g = fn()
            g.flecks()
            g.finish()
            g.skin_patterns()
            objs, info, marks = mesh_beast(g, key + "_" + piece)
            pieces[piece], infos[piece] = (objs, marks), info
            if not NO_GLB:
                bpy.ops.object.select_all(action="DESELECT")
                for o in objs:
                    o.select_set(True)
                bpy.context.view_layer.objects.active = objs[0]
                bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "Beast_%s_%s.glb" % (key, piece)), export_format="GLB",
                                          use_selection=True, export_apply=True, export_yup=True, export_materials="EXPORT")
        vox[key] = infos
        if PREVIEW:
            shots = SHOTS or os.path.join(OUT, "preview")
            os.makedirs(shots, exist_ok=True)
            render_sheet(key, pieces, infos, os.path.join(os.path.abspath(shots), "seabeast_" + key + ".png"))
    if not NO_GLB:
        write_vox(vox)


if __name__ == "__main__":
    main()
