"""Boss kits (owner, 11 Dec 2026: "ทำ asset ชุด ผม ตัว accessories กับอาวุธเป็นโมเดลมาเลยของแต่ละตัว"): every humanoid
story boss as a real voxel MODEL instead of runtime blocks. One GLB per boss (Boss_<MonsterId>.glb) holds:
  * one mesh per (R15 limb x layer), named K_<Limb>__<Layer> (Skin, Hair, Hat, Shirt, Coat, Cape, Sash, Pants, Shoes,
    Gloves, Jewelry, Weapon ...), so the body, the hair, each outfit layer, each accessory and the weapon are separate
    models, and each piece follows its R15 limb when the game's clips animate the (hidden) R15 rig;
  * three marker cubes GV_O (feet center), GV_X (+1 stud to the character's right), GV_Y (+1 stud up): the game
    (Modules/BossKit) reads them to undo whatever turn / scale the importer applied, then drops them.
Everything is modelled in Roblox stud space at the R15 rest pose of Modules/VoxelChar (feet at y = 0, faces -Z,
the character's right hand at +X) on a 0.1-stud voxel grid: per-voxel colors (base + jitter + baked AO), greedy-meshed
with one 16x16 palette texture per boss. Weapons are separate grids in the same space (held forward along -Z from the
right hand, the convention of Config/Accessories Held* blocks and the attack clips).

  python tools/blender/voxel_bosses.py -- --out assets/models3d [--only SawtoothOverlord] [--preview]
Writes Boss_<Id>.glb + preview/Boss_<Id>_front.png + preview/Boss_<Id>_34.png. Upload with tools/upload_models.py.
"""
import math
import os
import sys
import json

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
import gvkit as K
from mathutils import Vector

# palette swatches are written as the exact hex colors (gvkit writes linearized values into an sRGB image, which made
# every color darker and more saturated than its hex in game)
K.lin = lambda c: c

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = os.path.abspath(arg("--out", "assets/models3d"))
ONLY = set(filter(None, arg("--only", "").split(",")))
PREVIEW = "--preview" in argv
F32 = np.float32
VOX = 0.1

# R15 rest boxes (Modules/VoxelChar REST: size, center; feet at y = 0). The head is VoxelChar's 1.75 cube.
REST = {
    "Head": ((1.75, 1.75, 1.75), (0, 5.535, 0)),
    "UpperTorso": ((2, 1.6, 1), (0, 3.91, 0)),
    "LowerTorso": ((2, 0.4, 1), (0, 2.91, 0)),
    "LeftUpperArm": ((1, 1.17, 1), (-1.5, 4.125, 0)),
    "RightUpperArm": ((1, 1.17, 1), (1.5, 4.125, 0)),
    "LeftLowerArm": ((1, 1.05, 1), (-1.5, 3.015, 0)),
    "RightLowerArm": ((1, 1.05, 1), (1.5, 3.015, 0)),
    "LeftHand": ((1, 0.3, 1), (-1.5, 2.34, 0)),
    "RightHand": ((1, 0.3, 1), (1.5, 2.34, 0)),
    "LeftUpperLeg": ((1, 1.22, 1), (-0.5, 2.1, 0)),
    "RightUpperLeg": ((1, 1.22, 1), (0.5, 2.1, 0)),
    "LeftLowerLeg": ((1, 1.19, 1), (-0.5, 0.895, 0)),
    "RightLowerLeg": ((1, 1.19, 1), (0.5, 0.895, 0)),
    "LeftFoot": ((1, 0.3, 1), (-0.5, 0.15, 0)),
    "RightFoot": ((1, 0.3, 1), (0.5, 0.15, 0)),
}
LIMBS = list(REST.keys())
HC = np.array((0, 5.535, 0), F32)  # head center
HH = 0.875  # head half size
FZ = -HH  # front face plane of the head


def vnoise(P, cell, seed=0):
    """value noise 0..1 at points P (..., 3) in studs: hashed lattice, smooth trilinear (fur, jagged ends, camo)"""
    g = P.astype(np.float64) / cell
    i0 = np.floor(g)
    f = g - i0
    f = f * f * (3 - 2 * f)

    def h(a, b, c):
        v = np.sin(a * 12.9898 + b * 78.233 + c * 37.719 + seed * 11.13) * 43758.5453
        return v - np.floor(v)

    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[..., 0] if dx else 1 - f[..., 0]) * (f[..., 1] if dy else 1 - f[..., 1]) * (f[..., 2] if dz else 1 - f[..., 2])
                out = out + w * h(i0[..., 0] + dx, i0[..., 1] + dy, i0[..., 2] + dz)
    return out.astype(F32)


def hexc(h):
    return np.array(K.rgb(h), dtype=F32)


def rot(rx=0.0, ry=0.0, rz=0.0):
    """degrees -> 3x3 matrix (local -> world), applied X then Y then Z"""
    ax, ay, az = (math.radians(v) for v in (rx, ry, rz))
    cx, sx, cy, sy, cz, sz = math.cos(ax), math.sin(ax), math.cos(ay), math.sin(ay), math.cos(az), math.sin(az)
    Rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]], F32)
    Ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]], F32)
    Rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]], F32)
    return Rz @ Ry @ Rx


def U(*ds):
    out = ds[0]
    for d in ds[1:]:
        out = np.minimum(out, d)
    return out


def I(*ds):
    out = ds[0]
    for d in ds[1:]:
        out = np.maximum(out, d)
    return out


def S(a, b):
    return np.maximum(a, -b)


def shell(d, t):
    """the layer just outside a shape, t studs thick"""
    return np.maximum(d - t, -d)


# ---------------------------------------------------------------- the grid
class Kit:
    """a voxel grid in stud space (x right, y up, z back; the character faces -Z)"""

    def __init__(self, lo, hi, vox=VOX, seed=7):
        self.vox = vox
        self.lo = np.array(lo, F32)
        n = np.ceil((np.array(hi, F32) - self.lo) / vox).astype(int)
        self.shape = tuple(int(v) for v in n)
        ix, iy, iz = np.meshgrid(*(np.arange(k) for k in self.shape), indexing="ij")
        self.P = (np.stack([ix, iy, iz], -1).astype(F32) + 0.5) * vox + self.lo
        self.X, self.Y, self.Z = self.P[..., 0], self.P[..., 1], self.P[..., 2]
        self.fill = np.zeros(self.shape, bool)
        self.col = np.zeros(self.shape + (3,), F32)
        self.layer = np.zeros(self.shape, np.int16)
        self.limb = np.full(self.shape, -1, np.int16)
        self.layers = ["Skin"]
        self.rng = np.random.default_rng(seed)
        self.jit = 0.035

    # --- sdf primitives (studs; negative = inside)
    def box(self, c, half, R=None, r=0.0):
        q = self.P - np.array(c, F32)
        if R is not None:
            q = q @ R
        h = np.array(half, F32) - r
        d = np.abs(q) - h
        return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - r

    def ell(self, c, radii, R=None):
        q = self.P - np.array(c, F32)
        if R is not None:
            q = q @ R
        k = np.linalg.norm(q / np.array(radii, F32), axis=-1)
        return (k - 1) * min(radii)

    def ball(self, c, r):
        return np.linalg.norm(self.P - np.array(c, F32), axis=-1) - r

    def cap(self, a, b, ra, rb=None):
        """tapered capsule from a (radius ra) to b (radius rb)"""
        rb = ra if rb is None else rb
        a, b = np.array(a, F32), np.array(b, F32)
        ab = b - a
        h = np.clip(((self.P - a) @ ab) / float(ab @ ab), 0, 1)
        return np.linalg.norm(self.P - (a + h[..., None] * ab), axis=-1) - (ra + (rb - ra) * h)

    def tube(self, pts, radii):
        d = None
        for i in range(len(pts) - 1):
            di = self.cap(pts[i], pts[i + 1], radii[i], radii[i + 1])
            d = di if d is None else np.minimum(d, di)
        return d

    def cyl(self, c, r, h, axis="y", R=None):
        """flat-ended cylinder: radius r, half length h along axis"""
        q = self.P - np.array(c, F32)
        if R is not None:
            q = q @ R
        a = "xyz".index(axis)
        o = [i for i in range(3) if i != a]
        dr = np.sqrt(q[..., o[0]] ** 2 + q[..., o[1]] ** 2) - r
        dh = np.abs(q[..., a]) - h
        return np.minimum(np.maximum(dr, dh), 0) + np.sqrt(np.maximum(dr, 0) ** 2 + np.maximum(dh, 0) ** 2)

    def blade(self, a, b, width, thick=0.05, side=(1, 0, 0), taper=0.3):
        """a flat blade from a to b: width across `side` (tapering to taper x width at b), thick across the normal"""
        a, b = np.array(a, F32), np.array(b, F32)
        ab = b - a
        L = float(np.linalg.norm(ab))
        u = ab / L
        sd = np.array(side, F32)
        sd = sd - u * float(sd @ u)
        sd /= float(np.linalg.norm(sd))
        n = np.cross(u, sd)
        q = self.P - a
        t = q @ u
        wid = width * (1 - (1 - taper) * np.clip(t / L, 0, 1))
        return np.maximum.reduce([-t, t - L, np.abs(q @ sd) - wid / 2, np.abs(q @ n) - thick])

    def slab(self, axis, lo, hi):
        v = self.P[..., "xyz".index(axis)]
        return np.maximum(lo - v, v - hi)

    def noise(self, cell, seed=0):
        return vnoise(self.P, cell, seed)

    # --- painting
    def _colors(self, color, m, jit):
        if callable(color):
            c = color(self.P[m])
        else:
            c = np.broadcast_to(hexc(color) if isinstance(color, str) else np.array(color, F32), (int(m.sum()), 3))
        j = self.jit if jit is None else jit
        if j:
            c = c * (1 + (self.rng.random((c.shape[0], 1), dtype=F32) - 0.5) * 2 * j)
        return c

    def idx(self, x, y, z=None):
        i = int(math.floor((x - self.lo[0]) / self.vox))
        j = int(math.floor((y - self.lo[1]) / self.vox))
        if z is None:
            return i, j
        return i, j, int(math.floor((z - self.lo[2]) / self.vox))

    def pixel(self, x, y, color, mode=0, layer="Skin", zr=(-1.6, 0.4), back=False, jit=0.015):
        """one voxel of a pixel-art face / emblem on the front (-Z) surface (back=True: the +Z surface).
        mode 0 = recolor the surface voxel, 1 = raise (a voxel in front of it), -1 = sink (carve it, color the one behind)
        2 = raise 2"""
        i, j = self.idx(x, y)
        if not (0 <= i < self.shape[0] and 0 <= j < self.shape[1]):
            return
        z0, z1 = self.idx(0, 0, zr[0])[2], self.idx(0, 0, zr[1])[2]
        col = self.fill[i, j, max(z0, 0):min(z1, self.shape[2])]
        hits = np.nonzero(col)[0]
        if len(hits) == 0:
            return
        kz = (hits[-1] if back else hits[0]) + max(z0, 0)
        step = 1 if back else -1
        c = (hexc(color) if isinstance(color, str) else np.array(color, F32)) * (1 + (self.rng.random() - 0.5) * 2 * jit)
        li = self._layer(layer)
        if mode == 0:
            self.col[i, j, kz] = c
        elif mode >= 1:
            for n in range(1, mode + 1):
                z = kz + step * n
                if 0 <= z < self.shape[2]:
                    self.fill[i, j, z] = True
                    self.col[i, j, z] = c
                    self.layer[i, j, z] = li
                    self.limb[i, j, z] = self.limb[i, j, kz]
        else:
            self.fill[i, j, kz] = False
            z = kz - step
            if 0 <= z < self.shape[2]:
                if not self.fill[i, j, z]:
                    self.fill[i, j, z] = True
                    self.layer[i, j, z] = self.layer[i, j, kz]
                    self.limb[i, j, z] = self.limb[i, j, kz]
                self.col[i, j, z] = c

    def pixmap(self, rows, keys, x_left, y_top, step=None, layer="Skin", zr=(-1.6, 0.4), back=False):
        """rows of chars as seen by the viewer: col 0 = the viewer's left. keys: char -> (color, mode). '.' = skip.
        Front view: the viewer's left is the character's right (+X), so x runs from x_left DOWN by step."""
        step = step or self.vox
        for r, row in enumerate(rows):
            y = y_top - r * step
            for c, ch in enumerate(row):
                if ch in ". ":
                    continue
                color, mode = keys[ch]
                x = x_left - c * step if not back else x_left + c * step
                self.pixel(x, y, color, mode, layer, zr, back)

    def _layer(self, name):
        if name not in self.layers:
            self.layers.append(name)
        return self.layers.index(name)

    def add(self, d, color, layer="Skin", limb=None, under=False, jit=None):
        """fill d <= 0. under=True keeps voxels that are already filled (adds only into empty space)"""
        m = d <= 0
        if under:
            m &= ~self.fill
        if not m.any():
            return m
        self.fill |= m
        self.layer[m] = self._layer(layer)
        self.limb[m] = -1 if limb is None else LIMBS.index(limb)
        self.col[m] = self._colors(color, m, jit)
        return m

    def paint(self, d, color, layer=None, jit=None):
        """recolor filled voxels inside d (optionally only those of one layer)"""
        m = (d <= 0) & self.fill
        if layer is not None:
            m &= self.layer == self._layer(layer)
        if m.any():
            self.col[m] = self._colors(color, m, jit)
        return m

    def cut(self, d, layer=None):
        m = d <= 0
        if layer is not None:
            m &= self.layer == self._layer(layer)
        self.fill &= ~m

    def relimb(self, d, limb, layer=None):
        m = (d <= 0) & self.fill
        if layer is not None:
            m &= self.layer == self._layer(layer)
        self.limb[m] = LIMBS.index(limb)

    def bake_ao(self, strength=0.42, radius=2):
        f = self.fill.astype(F32)
        acc = np.zeros_like(f)
        cnt = 0
        for dx in range(-radius, radius + 1):
            for dz in range(-radius, radius + 1):
                for dy in range(0, radius + 1):
                    if dx == dy == dz == 0:
                        continue
                    acc += np.roll(np.roll(np.roll(f, -dx, 0), -dy, 1), -dz, 2)
                    cnt += 1
        occ = acc / cnt
        self.col *= (1 - strength * np.clip(occ - 0.3, 0, 1))[..., None]

    def assign_limbs(self):
        """auto limb = the nearest R15 rest box"""
        m = self.fill & (self.limb < 0)
        if not m.any():
            return
        pts = self.P[m]
        best = np.full(len(pts), 1e9, F32)
        arg_ = np.zeros(len(pts), np.int16)
        for i, name in enumerate(LIMBS):
            size, c = REST[name]
            d = np.abs(pts - np.array(c, F32)) - np.array(size, F32) / 2
            dist = np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0)
            better = dist < best - 1e-6
            best = np.where(better, dist, best)
            arg_ = np.where(better, i, arg_)
        self.limb[m] = arg_


# ---------------------------------------------------------------- mesher
def quantize(col, levels):
    q = np.round(np.clip(col, 0, 1) * (levels - 1)).astype(np.int32)
    return q[..., 0] * levels * levels + q[..., 1] * levels + q[..., 2]


def greedy(mask, blocker, cid, vox, lo):
    """exposed faces of mask (a face is hidden only by a voxel of `blocker`), greedy-merged by color id.
    returns verts (stud space), quads, color id per quad"""
    idx = np.argwhere(mask)
    a0 = np.maximum(idx.min(0) - 1, 0)
    a1 = np.minimum(idx.max(0) + 2, mask.shape)
    sl = tuple(slice(int(a0[i]), int(a1[i])) for i in range(3))
    mk, bl, cc = mask[sl], blocker[sl], cid[sl]
    verts, quads, cols = [], [], []
    padb = np.pad(bl, 1)
    for axis in range(3):
        for sgn in (-1, 1):
            nb = np.roll(padb, -sgn, axis)[1:-1, 1:-1, 1:-1]
            exposed = mk & ~nb
            u_ax, v_ax = [a for a in range(3) if a != axis]
            for s_ in range(mk.shape[axis]):
                ix = [slice(None)] * 3
                ix[axis] = s_
                m2 = exposed[tuple(ix)]
                if not m2.any():
                    continue
                ids = np.where(m2, cc[tuple(ix)], -1)
                done = np.zeros_like(m2)
                H, W = ids.shape
                for i, j in np.argwhere(m2):
                    if done[i, j]:
                        continue
                    c = ids[i, j]
                    w = 1
                    while j + w < W and ids[i, j + w] == c and not done[i, j + w]:
                        w += 1
                    h = 1
                    while i + h < H and np.all(ids[i + h, j:j + w] == c) and not done[i + h, j:j + w].any():
                        h += 1
                    done[i:i + h, j:j + w] = True
                    plane = s_ + (1 if sgn > 0 else 0)
                    quad = []
                    for (da, db) in ((0, 0), (h, 0), (h, w), (0, w)):
                        p = [0.0, 0.0, 0.0]
                        p[axis] = plane + a0[axis]
                        p[u_ax] = i + da + a0[u_ax]
                        p[v_ax] = j + db + a0[v_ax]
                        quad.append(p)
                    nrm = np.cross(np.subtract(quad[1], quad[0]), np.subtract(quad[3], quad[0]))
                    if (nrm[axis] > 0) != (sgn > 0):
                        quad.reverse()
                    base = len(verts)
                    verts += quad
                    quads.append((base, base + 1, base + 2, base + 3))
                    cols.append(int(c))
    v = np.array(verts, F32) * vox + lo if verts else np.zeros((0, 3), F32)
    return v, quads, cols


def to_blender(v):
    """stud space (x right, y up, z back) -> Blender (Blender -Y = Roblox forward -Z, Blender -X = Roblox +X)"""
    return np.stack([-v[:, 0], v[:, 2], v[:, 1]], -1)


def make_obj(name, v, quads, uvs, mat):
    me = bpy.data.meshes.new(name)
    me.from_pydata(to_blender(v).tolist(), [], quads)
    me.update()
    uvl = me.uv_layers.new(name="UVMap")
    for poly, uv in zip(me.polygons, uvs):
        for li in poly.loop_indices:
            uvl.data[li].uv = uv
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    return o


def build_boss(name, kits):
    """kits: list of Kit (body first). -> list of Blender objects (parts + markers), stats"""
    for k in kits:
        k.assign_limbs()
    allc = np.concatenate([k.col[k.fill] for k in kits])
    levels = 16
    while True:
        uniq = np.unique(quantize(allc, levels))
        if len(uniq) <= K.PAL_CELLS * K.PAL_CELLS - 1 or levels <= 4:
            break
        levels -= 1
    lut = {int(u): i for i, u in enumerate(uniq)}
    pal = K.Palette()
    for u in uniq:
        u = int(u)
        r, g, b = u // (levels * levels), (u // levels) % levels, u % levels
        pal.cell("#%02x%02x%02x" % tuple(int(round(c / (levels - 1) * 255)) for c in (r, g, b)))
    img = pal.image(name + "_pal")
    mat = bpy.data.materials.new(name + "_mat")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    groups = {}  # part name -> (verts, quads, uvs)
    for k in kits:
        cid = np.where(k.fill, quantize(k.col, levels), -1)
        for li, limb in enumerate(LIMBS):
            lm = k.fill & (k.limb == li)
            if not lm.any():
                continue
            for yi, lay in enumerate(k.layers):
                m = lm & (k.layer == yi)
                if not m.any():
                    continue
                v, q, cs = greedy(m, lm, cid, k.vox, k.lo)
                if not q:
                    continue
                pname = "K_%s__%s" % (limb, lay)
                gv, gq, gu = groups.setdefault(pname, ([], [], []))
                base = sum(len(x) for x in gv)
                gv.append(v)
                gq += [tuple(base + i for i in qq) for qq in q]
                gu += [pal.cell(pal.colors[lut[c]]) for c in cs]
    objs, stats = [], {}
    for pname, (gv, gq, gu) in sorted(groups.items()):
        v = np.concatenate(gv)
        o = make_obj(pname, v, gq, gu, mat)
        objs.append(o)
        stats[pname] = len(gq) * 2
    # markers: tiny cubes whose centers are the feet center, +1 stud right, +1 stud up
    for mname, p in (("GV_O", (0, 0, 0)), ("GV_X", (1, 0, 0)), ("GV_Y", (0, 1, 0))):
        s = 0.1
        c = np.array(p, F32)
        corners = np.array([[x, y, z] for x in (-s, s) for y in (-s, s) for z in (-s, s)], F32) + c
        qs = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        uv = pal.cell(pal.colors[0])
        objs.append(make_obj(mname, corners, qs, [uv] * 6, mat))
    print("BOSS", name, "parts", len(groups), "tris", sum(stats.values()), "colors", len(pal.colors), "levels", levels)
    return objs, stats


def export(objs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_materials="EXPORT", export_image_format="AUTO")


# ---------------------------------------------------------------- preview renders (ortho, front + 3/4)
def pose_preview(objs, right=22, left=-12):
    from mathutils import Matrix
    for o in objs:
        for side, ang, sx in (("Right", right, 1), ("Left", left, -1)):
            if o.name.startswith("K_%sUpperArm" % side) or o.name.startswith("K_%sLowerArm" % side) or o.name.startswith("K_%sHand" % side):
                piv = Vector((-1.5 * sx, 0, 4.6))
                o.matrix_world = Matrix.Translation(piv) @ Matrix.Rotation(math.radians(ang), 4, "Y") @ Matrix.Translation(-piv) @ o.matrix_world


def render(objs, path, yaw_deg, size=720):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.device = "CPU"
    sc.render.film_transparent = True
    sc.render.resolution_x = int(size * 0.8)
    sc.render.resolution_y = size
    sc.view_settings.view_transform = "Standard"
    if not sc.world:
        world = bpy.data.worlds.new("w")
        world.use_nodes = True
        world.node_tree.nodes["Background"].inputs[0].default_value = (0.9, 0.9, 0.92, 1)
        world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
        sc.world = world
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = 3.2
        sun.data.angle = math.radians(8)
        sun.rotation_euler = (math.radians(48), math.radians(8), math.radians(-28))
        sc.collection.objects.link(sun)
    parts = [o for o in objs if not o.name.startswith("GV_")]
    for o in objs:
        o.hide_render = o.name.startswith("GV_")
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in parts:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            mn = Vector(map(min, mn, w))
            mx = Vector(map(max, mx, w))
    cen = (mn + mx) / 2
    cam = sc.camera
    if cam is None:
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
        sc.camera = cam
    cam.data.type = "ORTHO"
    yaw = math.radians(yaw_deg)
    pitch = math.radians(8)
    dist = 40
    # the model faces Blender -Y; yaw turns the camera toward the model's right (Blender -X)
    d = Vector((-math.sin(yaw) * math.cos(pitch), -math.cos(yaw) * math.cos(pitch), math.sin(pitch)))
    cam.location = cen + d * dist
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    ext = mx - mn
    cam.data.ortho_scale = max(ext.z, max(ext.x, ext.y) / 0.8) * 1.08
    cam.data.clip_end = 200
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- shared body parts
def body(k, skin, shade=None, chest=1.0, arm=1.0, leg=1.0, head=True, fists=True):
    """a chunky muscular R15-proportioned body in the rest pose (skin layer)"""
    shade = shade or skin
    # legs
    for sx in (-1, 1):
        x = 0.5 * sx
        k.add(k.box((x, 2.08, 0), (0.43 * leg, 0.66, 0.43), r=0.08), skin)
        k.add(k.box((x, 0.92, 0), (0.39 * leg, 0.62, 0.39), r=0.08), skin)
        k.add(k.box((x, 0.16, -0.12), (0.41, 0.16, 0.56), r=0.06), skin)
    # hips + torso (V shape: wide chest, narrower waist)
    k.add(k.box((0, 2.92, 0), (0.9, 0.26, 0.46), r=0.1), skin)
    k.add(k.box((0, 3.45, 0), (0.86 * chest, 0.35, 0.46), r=0.12), skin)
    k.add(k.box((0, 4.15, 0), (1.0 * chest, 0.52, 0.5), r=0.14), skin)
    for sx in (-1, 1):
        k.add(k.ell((0.42 * sx, 4.22, -0.3), (0.5 * chest, 0.36, 0.26)), skin)  # pecs
        k.add(k.ell((1.18 * sx, 4.5, 0), (0.42, 0.3, 0.44)), skin)  # shoulder caps (trapezius)
    k.add(k.cyl((0, 4.78, 0.04), 0.32, 0.14), skin)  # neck
    # arms
    for sx in (-1, 1):
        x = 1.5 * sx
        k.add(k.ell((x, 4.48, 0), (0.48 * arm, 0.34, 0.47)), skin)  # deltoid
        k.add(k.box((x, 4.06, 0), (0.42 * arm, 0.6, 0.42), r=0.12), skin)
        k.add(k.box((x, 3.0, 0), (0.38 * arm, 0.55, 0.38), r=0.1), skin)
        if fists is True or (fists and sx in fists):
            k.add(k.box((x, 2.28, -0.02), (0.42, 0.27, 0.42), r=0.08), skin)
    if head:
        k.add(k.box(HC, (HH, HH, HH), r=0.14), skin)


def abs_paint(k, shade, x=0.36, y0=3.15, y1=3.95, front=-0.42):
    """six-pack + chest lines on the front of the torso"""
    fz = k.slab("z", -9, front)
    k.paint(I(k.slab("x", -0.05, 0.05), k.slab("y", y0, y1 + 0.2), fz), shade)
    for y in np.arange(y0 + 0.22, y1, 0.26):
        k.paint(I(k.slab("x", -x, x), k.slab("y", y - 0.04, y + 0.04), fz), shade)
    k.paint(I(k.slab("x", -0.85, 0.85), k.slab("y", 3.93, 3.99), k.slab("z", -9, -0.5)), shade)


def fists_detail(k, color, shade, sides=(-1, 1)):
    """finger lines on the front of the fists"""
    for sx in sides:
        x = 1.5 * sx
        for dx in (-0.21, 0, 0.21):
            k.paint(I(k.slab("x", x + dx - 0.04, x + dx + 0.04), k.slab("y", 2.05, 2.45), k.slab("z", -9, -0.36)), shade)


# ---------------------------------------------------------------- outfit helpers (stud space, rest pose)
def torso_form(k, g=0.0):
    return U(k.box((0, 4.0, 0), (1.04 + g, 0.86 + g, 0.54 + g), r=0.14), k.box((0, 2.95, 0), (0.96 + g, 0.4 + g, 0.5 + g), r=0.12))


def arm_form(k, sx, g=0.0):
    x = 1.5 * sx
    return U(k.box((x, 3.55, 0), (0.44 + g, 1.12, 0.44 + g), r=0.12), k.ell((x, 4.48, 0), (0.5 + g, 0.36 + g, 0.49 + g)))


def leg_form(k, sx, g=0.0):
    return k.box((0.5 * sx, 1.5, 0), (0.45 + g, 1.4, 0.45 + g), r=0.1)


def top(k, color, y0=2.62, y1=4.75, t=0.12, g=0.0, open_half=0.0, open_y=9.0, layer="Shirt"):
    """a torso layer (t thick, g looser) from y0 to y1, optionally open at the front (half width, up to open_y)"""
    d = I(shell(torso_form(k, g), t), k.slab("y", y0, y1))
    if open_half > 0:
        d = S(d, I(k.slab("z", -9, 0), k.slab("x", -open_half, open_half), k.slab("y", -9, open_y)))
    return k.add(d, color, layer)


def sleeves(k, color, y0=2.55, y1=4.9, t=0.12, g=0.0, layer="Shirt", sides=(-1, 1)):
    for sx in sides:
        k.add(I(shell(arm_form(k, sx, g), t), k.slab("y", y0, y1)), color, layer)


def legwear(k, color, y0=0.4, y1=2.75, t=0.12, g=0.0, layer="Pants"):
    for sx in (-1, 1):
        k.add(I(shell(leg_form(k, sx, g), t), k.slab("y", y0, min(y1, 2.7))), color, layer)
    k.add(I(shell(k.box((0, 2.92, 0), (0.92 + g, 0.3, 0.48 + g), r=0.1), t), k.slab("y", 2.55, y1)), color, layer, limb="LowerTorso")
    k.cut(I(k.slab("x", -0.05, 0.05), k.slab("y", -1, 2.3)), layer)


def boots(k, color, y_top=0.8, sole="#1a1614", layer="Shoes", toe=0.64, g=0.04):
    for sx in (-1, 1):
        x = 0.5 * sx
        foot = "LeftFoot" if sx < 0 else "RightFoot"
        k.add(k.box((x, 0.17, -0.15), (0.47 + g, 0.18, toe), r=0.07), color, layer, limb=foot)
        k.add(I(shell(k.box((x, 1.0, 0), (0.41 + g, 1.0, 0.41 + g), r=0.08), 0.12), k.slab("y", 0.3, y_top)), color, layer)
        k.paint(I(k.box((x, 0.04, -0.15), (0.6, 0.05, 0.8))), sole, layer=layer)


def gloves(k, color, y_top=2.62, layer="Gloves", sides=(-1, 1), g=0.0):
    for sx in sides:
        x = 1.5 * sx
        k.add(I(shell(k.box((x, 2.28, -0.02), (0.42 + g, 0.27, 0.42 + g), r=0.08), 0.1)), color, layer)
        k.add(I(shell(k.box((x, 2.8, 0), (0.39 + g, 0.4, 0.39 + g), r=0.08), 0.1), k.slab("y", 2.5, y_top)), color, layer)


def skirt(k, color, y_bottom, y_top=2.9, flare=0.18, g=0.08, t=0.12, open_half=0.45, layer="Coat", back_only=False):
    """the long hem of a coat / cape below the waist: rigid on the LowerTorso"""
    rows = []
    n = 6
    for i in range(n):
        a = y_bottom + (y_top - y_bottom) * i / n
        b = y_bottom + (y_top - y_bottom) * (i + 1) / n
        f = flare * (1 - (i + 0.5) / n)
        rows.append(k.box((0, (a + b) / 2, 0.02), (0.98 + g + f, (b - a) / 2 + 0.02, 0.52 + g + f * 0.6)))
    form = U(*rows)
    d = I(shell(form, t), k.slab("y", y_bottom, y_top))
    if back_only:
        d = I(d, k.slab("z", -0.25, 9))
    elif open_half > 0:
        d = S(d, I(k.slab("z", -9, -0.1), k.slab("x", -open_half, open_half)))
    return k.add(d, color, layer, limb="LowerTorso")


def fur(k, d, color="#f3efe4", amount=0.1, seed=31, layer="Fur", limb=None):
    """a fluffy band: d grown by noise"""
    n = k.noise(0.11, seed)
    return k.add(d - n * amount, lambda P: hexc(color) * (0.86 + 0.14 * (vnoise(P, 0.09, seed + 1) > 0.5)[:, None]), layer, limb=limb)


def emblem(k, rows, keys, cx, cy, layer, zr=(-9, 9), back=False):
    w = max(len(r) for r in rows)
    k.pixmap(rows, keys, cx + (w - 1) * 0.05 if not back else cx - (w - 1) * 0.05, cy + (len(rows) - 1) * 0.05, layer=layer, zr=zr, back=back)


def stripes_fn(axis, period, frac, c1, c2):
    a = "xyz".index(axis)
    return lambda P: np.where((((P[:, a] / period) % 1.0) < frac)[:, None], hexc(c1), hexc(c2))


# ---------------------------------------------------------------- B10 Axe-Arm Captain (Axe-Hand Morgan)
def axe_captain():
    k = Kit((-2.4, 0, -2.6), (2.4, 7.2, 2.0))
    skin, skin_d = "#eab48c", "#c48a62"
    body(k, skin, arm=1.1, chest=1.08, fists=(-1,))
    fists_detail(k, skin, skin_d, sides=(-1,))
    k.pixmap([
        "..................",
        ".bbbbb......bbbbb.",
        "...bbbbb..bbbbb...",
        "...wwpw....wpww...",
        "....ddd....ddd....",
        "........NN........",
        ".......NNNN.......",
        "......dd..dd......",
    ], {"b": ("#8a6a1e", 1), "d": (skin_d, 0), "w": ("#f6f6f0", 0), "p": ("#121218", 0), "N": (skin, 1)}, 0.85, 6.05)
    # the steel jaw: a riveted plate over the lower face with a grille of bars, strapped round the head
    steel, iron = "#c9ced8", "#565c68"
    k.add(k.box((0, 5.0, -0.86), (0.8, 0.3, 0.12), r=0.04), steel, "Jaw", limb="Head")
    for sx in (-1, 1):
        k.add(k.box((0.86 * sx, 5.02, -0.4), (0.08, 0.26, 0.5)), steel, "Jaw", limb="Head")
    k.add(I(shell(k.box((0, 5.0, 0), (0.875, 0.12, 0.875)), 0.08), k.slab("z", -0.2, 9)), iron, "Jaw", limb="Head")
    k.pixmap([
        "................",
        ".ckkkkkkkkkkkkc.",
        ".kgkgkgkgkgkgkk.",
        ".kgkgkgkgkgkgkk.",
        ".kgkgkgkgkgkgkk.",
        ".ckkkkkkkkkkkkc.",
    ], {"k": ("#aab0bc", 0), "g": ("#3a3e48", -1), "c": (iron, 1)}, 0.75, 5.25, layer="Jaw")
    # cigar out of the right side of the jaw, ember tip
    k.add(k.cap((0.42, 4.98, -0.95), (0.72, 4.92, -1.45), 0.075), "#8a5a30", "Cigar", limb="Head")
    k.add(k.cap((0.71, 4.92, -1.43), (0.76, 4.91, -1.52), 0.08), "#ff7a30", "Cigar", limb="Head", jit=0)
    # blond flat-top + sideburns
    hair = U(k.box((0, 6.45, 0.04), (0.93, 0.2, 0.92), r=0.08), k.box((0, 6.3, -0.86), (0.85, 0.1, 0.1)))
    hair = np.maximum(hair, k.Y - (6.62 + k.noise(0.12, 2) * 0.14))
    k.add(hair, lambda P: hexc("#f2d25a") * (0.85 + 0.2 * (vnoise(P, 0.1, 3) > 0.5)[:, None]), "Hair", limb="Head", under=True)
    for sx in (-1, 1):
        k.add(k.box((0.9 * sx, 5.95, -0.15), (0.05, 0.3, 0.3)), "#e0bc48", "Hair", limb="Head", under=True)
    # navy shirt (deep V) under a beige vest with brass buttons
    top(k, "#2c3654", 2.62, 4.75, open_half=0.18, open_y=4.9)
    k.cut(I(k.box((0, 4.75, -0.6), (0.4, 0.5, 0.3)), k.slab("y", 4.2, 9), k.slab("z", -9, -0.2)), "Shirt")
    top(k, "#dccb9e", 2.62, 4.65, g=0.12, open_half=0.2, layer="Vest")
    for sx in (-1, 1):
        for y in (3.0, 3.35, 3.7, 4.05):
            k.pixel(0.3 * sx, y, "#c89a38", 1, layer="Vest")
    # white long coat worn over the shoulders like a cape: maroon lining, gold fringed epaulettes, hem to the shins
    coat = I(shell(torso_form(k, 0.26), 0.12), k.slab("y", 2.75, 4.95))
    coat = S(coat, I(k.slab("z", -9, 0.05), k.slab("x", -0.62, 0.62)))
    coat = S(coat, I(k.slab("z", -9, -0.2), k.slab("y", -9, 4.4)))
    k.add(coat, "#f4f4f0", "Coat", limb="UpperTorso")
    skirt(k, "#f4f4f0", 0.55, 2.95, flare=0.3, g=0.26, open_half=0.62)
    k.paint(I(k.slab("z", -9, -0.05), k.slab("y", 0.5, 4.9), k.slab("x", -0.85, 0.85)), "#7a1c34", layer="Coat")  # lining at the open front
    for sx in (-1, 1):
        ep = k.box((1.12 * sx, 4.95, 0.02), (0.36, 0.08, 0.42), r=0.03)
        k.add(ep, "#e8b83e", "Epaulette", limb="UpperTorso")
        fr = I(shell(k.box((1.12 * sx, 4.82, 0.02), (0.36, 0.05, 0.42)), 0.07), k.slab("y", 4.55, 4.9))
        fr = np.maximum(fr, -((np.floor(k.X * 10) + np.floor(k.Z * 10)) % 2 - 0.5))
        k.add(fr, "#d9a52e", "Epaulette", limb="UpperTorso")
    # blue pants with darker tiger stripes, a brown belt with a gold buckle on the right hip, big brown boots
    stripe = lambda P: np.where((((P[:, 1] * 3.2 + P[:, 0] * 1.4 + P[:, 2] * 0.8) % 1.0) < 0.28)[:, None], hexc("#2c4474"), hexc("#4c6ea8"))
    legwear(k, stripe, 0.6, 2.72, g=0.06)
    k.add(I(shell(k.box((0, 2.86, 0), (0.94, 0.3, 0.5), r=0.1), 0.13), k.slab("y", 2.72, 2.95)), "#5a3a22", "Belt", limb="LowerTorso")
    k.add(k.box((0.52, 2.7, -0.66), (0.13, 0.16, 0.05)), "#e2b440", "Belt", limb="LowerTorso")
    boots(k, "#4a3020", 0.85)
    for sx in (-1, 1):
        for y in (0.45, 0.6, 0.75):
            k.pixel(0.5 * sx + 0.05, y, "#c8b080", 1, layer="Shoes", zr=(-1.0, 0.3))
    k.bake_ao()

    # the axe IS the right hand: an iron socket strapped over the forearm, a broad chopper blade facing forward
    w = Kit((0.8, 1.0, -2.8), (2.2, 3.8, 0.8), seed=11)
    ax = 1.5
    sock = w.cyl((ax, 2.55, 0), 0.5, 0.62)
    w.add(sock, lambda P: np.where((np.abs(((P[:, 1] - 2.0) * 5) % 1.0 - 0.5) < 0.18)[:, None], hexc("#2c2f36"), hexc("#4c515c")), "Weapon", limb="RightLowerArm")
    w.add(w.cyl((ax, 1.88, 0), 0.36, 0.06), "#2c2f36", "Weapon", limb="RightLowerArm")
    w.add(w.cyl((ax, 1.72, -0.05), 0.17, 0.12), "#6a4628", "Weapon", limb="RightLowerArm")
    for a in range(8):
        ang = a * math.pi / 4
        w.add(w.ball((ax + math.cos(ang) * 0.5, 2.3, math.sin(ang) * 0.5), 0.07), "#9aa0ac", "Weapon", limb="RightLowerArm")
        w.add(w.ball((ax + math.cos(ang) * 0.5, 2.9, math.sin(ang) * 0.5), 0.07), "#9aa0ac", "Weapon", limb="RightLowerArm")
    w.add(w.box((ax, 2.4, -0.62), (0.1, 0.32, 0.2)), "#3a3e48", "Weapon", limb="RightLowerArm")
    blade = I(w.box((ax, 2.4, -1.62), (0.07, 1.02, 0.88)), w.ell((ax, 2.4, -0.75), (1.0, 1.22, 1.78)))
    blade = U(blade, w.box((ax, 2.4, -1.0), (0.09, 0.5, 0.36)))
    w.add(blade, lambda P: np.where(((P[:, 2] + 0.75) ** 2 / 3.17 + (P[:, 1] - 2.4) ** 2 / 1.49 > 0.76)[:, None], hexc("#f0f4f8"),
                                     hexc("#8c929e") * (0.8 + 0.3 * (vnoise(P, 0.12, 12) > 0.5)[:, None])), "Weapon", limb="RightLowerArm")
    w.bake_ao(0.3)
    return [k, w]


# ---------------------------------------------------------------- B12 Captain Confetti (Buggy)
def captain_confetti():
    k = Kit((-2.4, 0, -2.6), (2.4, 7.6, 2.2))
    skin, skin_d = "#f6d8c2", "#d6a888"
    body(k, skin)
    k.pixmap([
        "..................",
        "..bbb........bbb..",
        ".b...b......b...b.",
        "..wwww......wwww..",
        "..wppw......wppw..",
        "..xddx......xddx..",
        "..................",
        "..cc..........cc..",
        "..rrrrrrrrrrrrrr..",
        "..tktttktttktttk..",
        "..mmmmmmmmmmmmmm..",
        "..tktttktttktttk..",
        "...rrrrrrrrrrrr...",
    ], {"b": ("#2a3a8a", 1), "w": ("#ffffff", 0), "p": ("#141420", 0), "x": ("#3a56c0", 0), "d": (skin_d, 0),
        "c": ("#f2a0a0", 0), "r": ("#b8303a", 0), "t": ("#fbfaf4", 0), "k": ("#8a8478", 0), "m": ("#3a0e14", -1)}, 0.85, 6.05)
    k.add(k.ball((0, 5.43, -1.02), 0.3), lambda P: np.where(((P[:, 0] - 0.1) ** 2 + (P[:, 1] - 5.55) ** 2 < 0.012)[:, None], hexc("#ff9a9a"), hexc("#e0222c")), "Nose", limb="Head", jit=0.01)
    # blue hair (owner: clearly blue): thick locks bursting out under the hat wings, a full mass at the back
    hcol = lambda P: hexc("#3f78e8") * (0.8 + 0.32 * (vnoise(P, 0.12, 14) > 0.5)[:, None])
    for sx in (-1, 1):
        lock = U(k.box((0.98 * sx, 5.55, 0.05), (0.2, 0.6, 0.6), r=0.06),
                 k.cap((1.05 * sx, 5.75, -0.2), (1.55 * sx, 4.55, -0.25), 0.26, 0.1),
                 k.cap((1.05 * sx, 5.7, 0.25), (1.45 * sx, 4.4, 0.35), 0.24, 0.1),
                 k.cap((1.0 * sx, 5.9, 0.1), (1.7 * sx, 5.0, 0.05), 0.2, 0.08))
        k.add(lock - k.noise(0.1, 15) * 0.05, hcol, "Hair", limb="Head")
    k.add(k.box((0, 5.55, 0.78), (0.98, 0.85, 0.28), r=0.08), hcol, "Hair", limb="Head", under=True)
    # the captain's big pirate hat (owner): a tall bicorne worn sideways, orange with a dark brim trim and a big
    # jolly roger (skull with a red clown nose, crossed bones) on the front, sitting clearly on top of the head
    wing = S(k.ell((0, 6.15, 0.05), (2.15, 1.35, 9)), k.ell((0, 5.55, 0.05), (1.95, 0.92, 9)))
    wing = I(wing, k.slab("z", -0.42, 0.5), k.slab("y", 6.12, 9))
    crown = I(k.ell((0, 6.55, 0.1), (1.0, 0.8, 0.85)), k.slab("y", 6.3, 9))
    k.add(U(wing, crown), lambda P: hexc("#ee7a2c") * (0.9 + 0.1 * (vnoise(P, 0.15, 16) > 0.5)[:, None]), "Hat", limb="Head")
    trim = I(shell(k.ell((0, 6.15, 0.05), (2.15, 1.35, 9)), 0.1), k.slab("z", -0.45, 0.53), k.slab("y", 6.12, 9))
    k.add(trim, "#5a2414", "Hat", limb="Head")
    k.add(I(shell(k.cyl((0, 6.34, 0.08), 0.92, 0.1), 0.08), k.slab("y", 6.24, 6.46)), "#5a2414", "Hat", limb="Head")
    emblem(k, [
        "...wwwww...",
        "..wwwwwww..",
        "..wkkwkkw..",
        "..wkkwkkw..",
        "..wwwrwww..",
        "...wrrrw...",
        "...w.w.w...",
        "bb.......bb",
        "..bb...bb..",
        "....bbb....",
        "..bb...bb..",
        "bb.......bb",
    ], {"w": ("#fbfaf4", 1), "k": ("#1a1a20", 1), "r": ("#e0222c", 2), "b": ("#fbfaf4", 1)}, 0, 7.12, "Hat", zr=(-1.6, -0.3))
    # lavender scarf, red / white striped shirt, green sash, mint baggy pants, white gloves, dark boots
    stripes = stripes_fn("y", 0.2, 0.5, "#d8323a", "#f6f3ef")
    top(k, stripes, 2.62, 4.75)
    sleeves(k, stripes, 2.62, 4.9)
    scarf = U(I(shell(k.cyl((0, 4.75, 0.02), 0.7, 0.2), 0.32), k.slab("y", 4.5, 5.0)),
              k.box((0.25, 4.15, -0.68), (0.24, 0.42, 0.1), R=rot(0, 0, 8)), k.box((-0.22, 4.25, -0.7), (0.22, 0.34, 0.1), R=rot(0, 0, -10)))
    k.add(scarf - k.noise(0.12, 41) * 0.05, lambda P: hexc("#b59ad8") * (0.86 + 0.14 * (vnoise(P, 0.1, 42) > 0.5)[:, None]), "Scarf", limb="UpperTorso")
    k.add(I(shell(k.box((0, 2.9, 0), (0.94, 0.32, 0.5), r=0.1), 0.15), k.slab("y", 2.62, 3.15)), "#2e8a4c", "Sash", limb="LowerTorso")
    k.add(k.box((0.55, 2.45, -0.62), (0.18, 0.42, 0.05)), "#2a7a44", "Sash", limb="LowerTorso")
    legwear(k, lambda P: hexc("#9ad6c6") * (0.88 + 0.12 * (vnoise(P, 0.18, 44) > 0.5)[:, None]), 0.5, 2.7, g=0.1)
    boots(k, "#5a2e26", 0.65)
    gloves(k, "#fbfbf6", 2.75)
    # the cape (owner: fur-collar cape): orange, wrapping round the sides, open at the front; a thick white fur
    # stole round the neck that runs down both front edges to the knees, as in the reference; green-gold epaulettes
    cape_up = I(shell(torso_form(k, 0.46), 0.12), k.slab("y", 2.9, 4.95), k.slab("z", -0.32, 9))
    k.add(cape_up, "#e2692a", "Cape", limb="UpperTorso")
    skirt(k, "#e2692a", 0.55, 2.95, flare=0.22, g=0.34, open_half=0.95, layer="Cape")
    k.cut(I(k.slab("z", -9, -0.42), k.slab("y", 0, 2.96)), layer="Cape")
    stole = I(shell(k.cyl((0, 4.8, 0.12), 0.98, 0.12), 0.3), k.slab("y", 4.55, 4.98))
    for sx in (-1, 1):
        stole = U(stole, k.cap((0.88 * sx, 4.78, -0.5), (0.8 * sx, 3.0, -0.66), 0.27, 0.22))
    fur(k, stole, amount=0.09, layer="Fur", limb="UpperTorso")
    for sx in (-1, 1):
        fur(k, k.cap((0.8 * sx, 3.0, -0.68), (0.88 * sx, 0.75, -0.82), 0.24, 0.2), amount=0.08, layer="Fur", limb="LowerTorso", seed=33 + sx)
    for sx in (-1, 1):
        ep = k.box((1.12 * sx, 4.98, 0.0), (0.36, 0.09, 0.4), r=0.03)
        k.add(ep, "#d8d23e", "Epaulette", limb="UpperTorso")
        fr = I(shell(k.box((1.12 * sx, 4.85, 0.0), (0.36, 0.05, 0.4)), 0.07), k.slab("y", 4.5, 4.92))
        fr = np.maximum(fr, -((np.floor(k.X * 10) + np.floor(k.Z * 10)) % 2 - 0.5))
        k.add(fr, "#a8c040", "Epaulette", limb="UpperTorso")
    fur(k, I(shell(k.box((0, 0.5, 0.35), (1.42, 0.12, 0.58)), 0.1), k.slab("z", -0.2, 9)), layer="Fur", limb="LowerTorso", seed=37)
    k.bake_ao()

    # knives held between the fingers, three in each hand, fanned, points down and a little forward
    w = Kit((-2.4, 0.4, -1.6), (2.4, 2.8, 0.6), seed=13)
    for sx in (-1, 1):
        hand = "LeftHand" if sx < 0 else "RightHand"
        for dx in (-0.22, 0.0, 0.22):
            x = 1.5 * sx + dx
            a = (x, 2.12, -0.38)
            b = (x + dx * 0.6, 0.85, -0.95)
            w.add(w.cap(a, (x, 2.35, -0.3), 0.08), "#c8a040", "Weapon", limb=hand)
            blade = w.blade(a, b, 0.26, 0.05, side=(1, 0, 0), taper=0.15)
            w.add(blade, lambda P: np.where((P[:, 2] < -0.6 - (2.12 - P[:, 1]) * 0.1)[:, None], hexc("#f2f5f8"), hexc("#b8c0ca")), "Weapon", limb=hand)
    w.bake_ao(0.25)
    return [k, w]


# ---------------------------------------------------------------- B13 Captain Kurou (Kuro)
def captain_kurou():
    k = Kit((-2.4, 0, -2.6), (2.4, 7.0, 2.0))
    skin, skin_d = "#f3dcc6", "#d0ae92"
    body(k, skin, chest=0.96, arm=0.95)
    k.pixmap([
        "..................",
        "..................",
        "..bbbbb....bbbbb..",
        "..................",
        "...wwp......pww...",
        "..................",
        "........NN........",
        "........Nd........",
        "..................",
        ".....llllllll.....",
        "......dddddd......",
    ], {"b": ("#1e3428", 1), "w": ("#f6f6f2", 0), "p": ("#18181e", 0), "N": (skin, 1), "d": (skin_d, 0), "l": ("#8a4a48", 0)}, 0.85, 6.05)
    # rectangular glasses: thin black frames, pale glinting lenses, arms back over the ears
    k.pixmap([
        "..ffffff..ffffff..",
        "..fGGggf..fGGggf..",
        "..fgg.gfffg.ggGf..",
        "..ffffff..ffffff..",
    ], {"f": ("#17171c", 1), "g": ("#cfe2f2", 1), "G": ("#ffffff", 1)}, 0.85, 5.75, layer="Glasses")
    for sx in (-1, 1):
        k.add(k.box((0.92 * sx, 5.73, -0.35), (0.04, 0.04, 0.55)), "#17171c", "Glasses", limb="Head")
    # slicked-back dark green hair: smooth cap, high hairline, swept to the back
    hair = U(k.box((0, 6.38, 0.08), (0.93, 0.2, 0.92), r=0.12), k.box((0, 5.6, 0.82), (0.93, 0.75, 0.12), r=0.06),
             k.box((0, 6.15, 0.3), (0.93, 0.3, 0.6)))
    hair = S(hair, k.box((0, 5.9, -0.9), (1.2, 0.22, 0.3)))
    k.add(hair, lambda P: hexc("#24402e") * (0.8 + 0.35 * (((P[:, 0] * 6 + P[:, 2] * 0.6) % 1.0) < 0.35)[:, None]), "Hair", limb="Head", under=True)
    for sx in (-1, 1):
        k.add(k.box((0.91 * sx, 5.85, -0.05), (0.04, 0.3, 0.35)), "#24402e", "Hair", limb="Head", under=True)
    # butler suit: white shirt + ruffled cravat, black tailcoat with purple lining and long tails, black pants
    top(k, "#f3f3f1", 2.62, 4.75)
    k.add(U(k.ell((0, 4.5, -0.62), (0.26, 0.28, 0.14)), k.ell((0, 4.18, -0.6), (0.2, 0.2, 0.12))) - k.noise(0.08, 51) * 0.06, "#ffffff", "Shirt", limb="UpperTorso")
    coat = I(shell(torso_form(k, 0.12), 0.12), k.slab("y", 2.6, 4.85))
    coat = S(coat, I(k.slab("z", -9, 0), k.box((0, 4.6, -0.6), (0.36, 0.9, 0.5))))
    k.add(coat, "#1d1d23", "Coat")
    sleeves(k, "#1d1d23", 2.62, 4.95, g=0.02, layer="Coat")
    for sx in (-1, 1):
        k.add(k.box((0.42 * sx, 4.3, -0.7), (0.12, 0.42, 0.05), R=rot(0, 0, -14 * sx)), "#2c2c34", "Coat", limb="UpperTorso")
        k.pixel(0.48 * sx, 3.4, "#d8b040", 1, layer="Coat")
        k.pixel(0.48 * sx, 3.05, "#d8b040", 1, layer="Coat")
    tails = I(shell(k.box((0, 1.9, 0.1), (1.04, 1.0, 0.56)), 0.12), k.slab("z", 0.15, 9), k.slab("y", 1.05, 2.7))
    tails = S(tails, I(k.slab("x", -0.06, 0.06), k.slab("y", -9, 2.4)))
    k.add(tails, "#1d1d23", "Coat", limb="LowerTorso")
    k.paint(I(k.slab("z", -9, 0.35), k.slab("y", 1.0, 2.7)), "#6a4a8c", layer="Coat")
    legwear(k, "#1c1c22", 0.35, 2.72, g=0.02)
    # striped shoes (purple / black), black gloves with fluffy cuffs
    boots(k, stripes_fn("z", 0.16, 0.5, "#6e4a8e", "#18181c"), 0.35, toe=0.7)
    gloves(k, "#18181e", 2.7)
    for sx in (-1, 1):
        fur(k, shell(k.cyl((1.5 * sx, 2.72, 0), 0.42, 0.1), 0.12), "#2a2a30", 0.08, 52 + sx, "Gloves")
    k.bake_ao()

    # the claws: five long thin blades from each hand's fingertips, down and forward (cat's paws)
    w = Kit((-2.6, -0.4, -2.6), (2.6, 2.6, 0.6), seed=17)
    for sx in (-1, 1):
        hand = "LeftHand" if sx < 0 else "RightHand"
        w.add(w.box((1.5 * sx, 2.08, -0.32), (0.44, 0.08, 0.16)), "#2c2c34", "Weapon", limb=hand)
        for i in range(5):
            dx = (i - 2) * 0.18
            a = (1.5 * sx + dx, 2.06, -0.38)
            b = (1.5 * sx + dx * 1.35, 0.1, -1.85)
            w.add(w.blade(a, b, 0.16, 0.05, side=(1, 0, 0), taper=0.35), lambda P: np.where((P[:, 1] < 0.55)[:, None], hexc("#f4f6fa"), hexc("#b7bec9")), "Weapon", limb=hand)
    w.bake_ao(0.2)
    return [k, w]


# ---------------------------------------------------------------- B14 Don Kriex (Don Krieg)
def don_kriex():
    k = Kit((-2.6, 0, -2.6), (2.6, 7.2, 2.4))
    skin, skin_d = "#dca274", "#b07a50"
    body(k, skin, chest=1.1, arm=1.12, fists=False)
    k.pixmap([
        "..................",
        ".bbbbb......bbbbb.",
        "..wwpd......dpww..",
        "...ddd......ddd...",
        "........NN........",
        ".......NNNN.......",
        "......d....d......",
        ".ll............ll.",
        "..tttttttttttttt..",
        "..tktktktktktktk..",
        "..tttttttttttttt..",
        "...llllllllllll...",
    ], {"b": ("#5a3478", 1), "w": ("#f6f6f0", 0), "p": ("#121218", 0), "d": (skin_d, 0), "N": (skin, 1),
        "l": ("#7a3a2a", 0), "t": ("#fbfaf2", 0), "k": ("#9a8a7a", 0)}, 0.85, 5.95)
    # purple swept-back hair, a white bandage band round the forehead tied at the back
    hair = U(k.box((0, 6.42, 0.1), (0.93, 0.24, 0.88), r=0.1), k.box((0, 5.9, 0.82), (0.93, 0.6, 0.14), r=0.06))
    k.add(hair, lambda P: hexc("#7a4aa6") * (0.82 + 0.3 * (((P[:, 0] * 5) % 1.0) < 0.4)[:, None]), "Hair", limb="Head", under=True)
    for sx in (-1, 1):
        k.add(k.box((0.91 * sx, 5.7, -0.1), (0.05, 0.4, 0.28)), "#6a3a96", "Hair", limb="Head", under=True)
    band = shell(k.box((0, 6.14, 0), (0.875, 0.14, 0.875), r=0.12), 0.09)
    k.add(band, lambda P: hexc("#f2eee2") * (0.9 + 0.1 * ((P[:, 1] * 20) % 1.0 > 0.5)[:, None]), "Bandage", limb="Head")
    k.add(k.box((0.15, 5.95, 1.02), (0.12, 0.25, 0.05), R=rot(0, 0, 20)), "#f2eee2", "Bandage", limb="Head")
    k.add(k.box((-0.15, 5.9, 1.02), (0.1, 0.3, 0.05), R=rot(0, 0, -15)), "#e6e2d4", "Bandage", limb="Head")
    # gold plate armour: ridged breastplate, huge round pauldrons, forearm guards; white fur trim; black gloves
    gold = lambda P: hexc("#e6b844") * (0.8 + 0.28 * (((P[:, 1] * 4.5) % 1.0) < 0.75)[:, None])
    top(k, gold, 2.7, 4.8, t=0.14, g=0.06, layer="Armor")
    k.paint(I(k.slab("x", -0.04, 0.04), k.slab("y", 2.6, 4.6), k.slab("z", -9, -0.5)), "#a87a22", layer="Armor")
    for sx in (-1, 1):
        x = 1.5 * sx
        pa = U(k.cyl((x, 4.25, 0), 0.62, 0.42), k.ell((x, 4.62, 0), (0.62, 0.3, 0.62)))
        k.add(pa, lambda P: hexc("#e6b844") * (0.78 + 0.3 * (np.abs(((P[:, 1] - 4.25) * 3.5) % 1.0 - 0.5) > 0.12)[:, None]), "Armor")
        k.add(shell(k.cyl((x, 4.0, 0), 0.66, 0.06), 0.06), "#a87a22", "Armor", under=True)
        k.add(k.cyl((x, 2.95, 0), 0.5, 0.38), lambda P: hexc("#e2b442") * (0.85 + 0.2 * ((P[:, 1] * 6) % 1.0 > 0.5)[:, None]), "Armor")
        fur(k, shell(k.cyl((x, 2.58, 0), 0.48, 0.07), 0.12), seed=60 + sx, layer="Fur")
        fur(k, shell(k.cyl((x, 3.55, 0), 0.5, 0.08), 0.1), seed=62 + sx, layer="Fur")
        k.add(k.box((x, 2.25, -0.02), (0.45, 0.3, 0.45), r=0.08), "#1c1c22", "Gloves")
    fur(k, I(shell(k.box((0, 2.95, 0), (1.04, 0.2, 0.56), r=0.1), 0.14), k.slab("y", 2.6, 3.1)), seed=64, layer="Fur", limb="LowerTorso")
    # dark purple cape from the shoulders to the ankles, white fur collar and hem
    cape_up = I(shell(torso_form(k, 0.48), 0.12), k.slab("y", 2.9, 5.05), k.slab("z", -0.1, 9))
    k.add(cape_up, "#4a4054", "Cape", limb="UpperTorso")
    skirt(k, "#4a4054", 0.3, 2.95, flare=0.55, g=0.48, back_only=True, layer="Cape")
    fur(k, I(shell(k.cyl((0, 4.95, 0.15), 1.1, 0.14), 0.24), k.slab("z", -0.3, 9)), seed=66, layer="Fur", limb="UpperTorso")
    fur(k, I(shell(k.box((0, 0.42, 0.4), (1.55, 0.12, 0.62)), 0.12), k.slab("z", -0.2, 9)), seed=67, layer="Fur", limb="LowerTorso")
    legwear(k, "#ac8ec6", 0.38, 2.72, g=0.06)
    boots(k, "#1e1e24", 0.4)
    k.bake_ao()

    # the Great War Spear: a long pole, a gold shield-disc with a fur rim and a skull crest, a steel spear point
    w = Kit((-0.2, 0.6, -7.6), (3.2, 4.0, 1.4), seed=19)
    gx, gy = 1.5, 2.28
    w.add(w.cyl((gx, gy, -2.3), 0.15, 3.1, axis="z"), lambda P: np.where(((P[:, 2] * 4) % 1.0 < 0.15)[:, None], hexc("#c89a38"), hexc("#3a2a22")), "Weapon", limb="RightHand")
    w.add(w.cyl((gx, gy, 0.85), 0.2, 0.08, axis="z"), "#c89a38", "Weapon", limb="RightHand")
    dz = -4.5
    w.add(w.cyl((gx, gy, dz), 1.35, 0.16, axis="z"), lambda P: np.where((np.hypot(P[:, 0] - gx, P[:, 1] - gy) > 1.15)[:, None], hexc("#b88a2a"), hexc("#ecc04c")), "Weapon", limb="RightHand")
    w.add(w.cyl((gx, gy, dz - 0.05), 0.95, 0.2, axis="z"), "#d9aa3a", "Weapon", limb="RightHand", under=True)
    for a in range(16):
        ang = a * math.pi / 8
        w.add(w.ball((gx + math.cos(ang) * 1.2, gy + math.sin(ang) * 1.2, dz - 0.17), 0.07), "#fff0a0", "Weapon", limb="RightHand")
    ring = S(w.cyl((gx, gy, dz), 1.62, 0.3, axis="z"), w.cyl((gx, gy, dz), 1.3, 0.5, axis="z")) - w.noise(0.12, 70) * 0.12
    w.add(ring, lambda P: hexc("#f3efe4") * (0.84 + 0.16 * (vnoise(P, 0.09, 71) > 0.5)[:, None]), "Fur", limb="RightHand")
    emblem(w, [
        ".....wwwww.....",
        "ww..wwwwwww..ww",
        ".ww.wkwwwkw.ww.",
        "..wwwwwwwwwww..",
        "....wwkwkww....",
        "...ww.www.ww...",
        "..ww.w.w.w.ww..",
        ".ww.........ww.",
    ], {"w": ("#f6f6f2", 1), "k": ("#1a1a22", 0)}, gx, gy + 0.05, "Weapon", zr=(dz - 0.6, dz + 0.4))
    w.add(w.cap((gx, gy, dz - 0.25), (gx, gy, -7.3), 0.42, 0.02), lambda P: np.where((P[:, 2] < -6.6)[:, None], hexc("#f4f7fa"), hexc("#b9c0cc")), "Weapon", limb="RightHand")
    w.bake_ao(0.25)
    return [k, w]


# ---------------------------------------------------------------- B17 Commodore Smokar (Smoker)
def commodore_smokar():
    k = Kit((-2.4, 0, -2.6), (2.4, 7.0, 2.0))
    skin, skin_d = "#e8b890", "#c08a62"
    body(k, skin, chest=1.06, arm=1.05)
    abs_paint(k, skin_d)
    k.pixmap([
        "..................",
        ".bbbbbb....bbbbbb.",
        "..bbbbbbbbbbbbbb..",
        "...wpw......wpw...",
        "...ddd......ddd...",
        "........NN........",
        ".......NNNN.......",
        "......d....d......",
        ".....dddddddd.....",
        "....llllllllll....",
        ".....d......d.....",
    ], {"b": ("#d4d4d6", 1), "w": ("#f6f6f0", 0), "p": ("#121218", 0), "d": (skin_d, 0), "N": (skin, 1), "l": ("#6a3a2a", 0)}, 0.85, 6.05)
    # two cigars clamped in the mouth, embers lit
    for sx in (-1, 1):
        a, b = (0.18 * sx, 5.12, -0.92), (0.3 * sx, 4.98, -1.5)
        k.add(k.cap(a, b, 0.08), lambda P: np.where((P[:, 2] > -1.08)[:, None], hexc("#c8a040"), hexc("#7a4a28")), "Cigar", limb="Head")
        k.add(k.cap(b, (0.32 * sx, 4.97, -1.58), 0.085), "#ff6a2a", "Cigar", limb="Head", jit=0)
    # short white hair, swept back and spiky
    hair = U(k.box((0, 6.42, 0.05), (0.93, 0.2, 0.92), r=0.1), k.box((0, 5.8, 0.82), (0.93, 0.55, 0.12), r=0.06))
    hair = np.maximum(hair, k.Y - (6.58 + k.noise(0.12, 80) * 0.18))
    k.add(hair, lambda P: hexc("#eeedeb") * (0.84 + 0.18 * (vnoise(P, 0.1, 81) > 0.5)[:, None]), "Hair", limb="Head", under=True)
    for sx in (-1, 1):
        k.add(k.box((0.91 * sx, 6.0, -0.1), (0.05, 0.28, 0.3)), "#e2e2e0", "Hair", limb="Head", under=True)
    # goggles hanging on the bare chest (brass frames, blue lenses), strap round the neck
    for sx in (-1, 1):
        k.add(k.cyl((0.27 * sx, 4.42, -0.66), 0.21, 0.07, axis="z"), "#b88a3a", "Goggles", limb="UpperTorso")
        k.add(k.cyl((0.27 * sx, 4.42, -0.72), 0.14, 0.04, axis="z"), "#4a7ac8", "Goggles", limb="UpperTorso", jit=0.01)
        k.add(k.box((0.27 * sx + 0.05, 4.47, -0.76), (0.04, 0.04, 0.02)), "#cfe4ff", "Goggles", limb="UpperTorso", jit=0)
    k.add(k.box((0, 4.42, -0.66), (0.08, 0.04, 0.04)), "#5a4028", "Goggles", limb="UpperTorso")
    k.add(shell(k.cyl((0, 4.75, 0.04), 0.4, 0.04), 0.06), "#3a2c20", "Goggles", limb="UpperTorso")
    # white Marine jacket open on the bare chest, navy stripes, dark green fur at the collar, cuffs and hem
    jk = lambda P: np.where(((np.abs(np.abs(P[:, 0]) - 0.75) < 0.06) & (P[:, 2] < -0.3))[:, None], hexc("#2c3a6a"), hexc("#f2f2f0"))
    top(k, jk, 2.45, 4.8, g=0.08, open_half=0.5)
    sleeves(k, lambda P: np.where((np.abs(P[:, 2]) < 0.07)[:, None], hexc("#2c3a6a"), hexc("#f2f2f0")), 2.55, 4.95, g=0.06, layer="Shirt")
    gfur = "#3e5c38"
    fur(k, I(shell(k.cyl((0, 4.88, 0.12), 0.95, 0.14), 0.26), k.slab("z", -0.62, 9)), gfur, 0.1, 90, "Fur", "UpperTorso")
    for sx in (-1, 1):
        fur(k, k.box((0.58 * sx, 3.6, -0.68), (0.12, 1.1, 0.1)), gfur, 0.08, 91 + sx, "Fur", "UpperTorso")
        fur(k, shell(k.cyl((1.5 * sx, 2.62, 0), 0.5, 0.1), 0.12), gfur, 0.08, 93 + sx, "Fur")
    fur(k, I(shell(k.box((0, 2.52, 0), (1.08, 0.1, 0.6), r=0.1), 0.14), S(k.slab("y", 2.35, 2.7), I(k.slab("z", -9, 0), k.slab("x", -0.5, 0.5)))), gfur, 0.08, 95, "Fur", "LowerTorso")
    # a row of cigars strapped on the right upper arm (the cigar holster)
    k.add(shell(k.cyl((1.5, 4.15, 0), 0.52, 0.12), 0.08), "#3a2c20", "Cigars", limb="RightUpperArm")
    for i in range(7):
        ang = math.radians(-70 + i * 22)
        cx, cz = 1.5 + math.sin(ang) * 0.6, -math.cos(ang) * 0.6
        k.add(k.cap((cx, 3.95, cz), (cx, 4.38, cz), 0.07), "#7a4a28", "Cigars", limb="RightUpperArm")
    gloves(k, "#6a4a30", 2.6)
    legwear(k, "#24304e", 0.6, 2.62, g=0.06)
    k.add(I(shell(k.box((0, 2.78, 0), (0.94, 0.3, 0.5), r=0.1), 0.13), k.slab("y", 2.6, 2.84)), "#5a3c24", "Belt", limb="LowerTorso")
    k.add(k.box((0, 2.72, -0.66), (0.16, 0.12, 0.05)), "#d6ac44", "Belt", limb="LowerTorso")
    boots(k, "#2a2420", 0.8)
    k.bake_ao()

    # the jitte (seastone tip): red-wrapped grip, a long iron rod with a side hook, a dark seastone tip
    w = Kit((0.8, 1.6, -6.2), (2.3, 3.0, 0.9), seed=23)
    gx, gy = 1.5, 2.28
    w.add(w.cyl((gx, gy, 0.1), 0.15, 0.5, axis="z"), lambda P: np.where(((np.floor(P[:, 2] * 8) + np.floor((P[:, 1] - gy) * 12)) % 2 == 0)[:, None], hexc("#b02c2c"), hexc("#7a1c1c")), "Weapon", limb="RightHand")
    w.add(w.cyl((gx, gy, 0.66), 0.2, 0.06, axis="z"), "#d6ac44", "Weapon", limb="RightHand")
    w.add(w.cyl((gx, gy, -0.45), 0.22, 0.06, axis="z"), "#4a525e", "Weapon", limb="RightHand")
    w.add(w.cyl((gx, gy, -2.9), 0.13, 2.4, axis="z"), "#5a6270", "Weapon", limb="RightHand")
    w.add(U(w.box((gx + 0.3, gy, -0.65), (0.07, 0.07, 0.2)), w.box((gx + 0.37, gy, -1.15), (0.07, 0.07, 0.45))), "#5a6270", "Weapon", limb="RightHand")
    w.add(w.cap((gx, gy, -5.25), (gx, gy, -5.95), 0.2, 0.1), "#2e3c4c", "Weapon", limb="RightHand")
    w.add(w.cyl((gx, gy, -5.25), 0.2, 0.06, axis="z"), "#d6ac44", "Weapon", limb="RightHand")
    w.bake_ao(0.25)
    return [k, w]


# ---------------------------------------------------------------- B16 Sawtooth (Arlong)
def sawtooth():
    k = Kit((-2.4, 0, -2.6), (2.4, 7.6, 2.0))
    skin, skin_d, skin_l = "#a9b1de", "#7f88c2", "#c6ccef"
    body(k, skin, chest=1.05)
    abs_paint(k, skin_d)
    fists_detail(k, skin, skin_d)

    # --- face (pixel art, as seen from the front): angry brows, small mean eyes, a huge zigzag grin
    k.pixmap([
        "..................",
        ".BB............BB.",
        "..BBBB......BBBB..",
        "....BBB....BBB....",
        "..dwwpd....dpwwd..",
        "...dddd....dddd...",
        ".......NNNN.......",
        "........dd........",
        "tl..............lt",
        ".tttttttttttttttt.",
        ".tmtmtmtmtmtmtmtm.",
        ".mmmmmmmmmmmmmmmm.",
        ".mtmtmtmtmtmtmtmm.",
        "..tttttttttttttt..",
        "...dddddddddddd...",
    ], {"B": ("#262842", 1), "d": (skin_d, 0), "w": ("#f4f0c4", 0), "p": ("#0e0e16", 0), "N": (skin, 1),
        "t": ("#f8f6ee", 0), "m": ("#3a0c16", -1), "l": ("#4a3060", 0)}, 0.85, 6.05)
    # the saw nose: a long flat blade from the middle of the face, white teeth on both sides
    nR = rot(-5, 0, 0)
    k.add(k.box((0, 5.47, -1.62), (0.13, 0.12, 0.75), R=nR, r=0.04), skin_l)
    k.add(k.box((0, 5.47, -1.0), (0.18, 0.16, 0.18), R=nR, r=0.05), skin)
    k.paint(I(k.box((0, 5.55, -1.62), (0.14, 0.04, 0.8), R=nR), k.slab("y", 5.52, 9)), skin_d)
    for i in range(6):
        z = -1.18 - i * 0.22
        y = 5.47 - (z + 1.0) * math.tan(math.radians(5))
        for sx in (-1, 1):
            k.add(k.cap((0.1 * sx, y, z), (0.32 * sx, y, z + 0.07), 0.08, 0.0), "#f2f0e6", jit=0.01)
    # gills: red slashes on the right side of the neck and collarbone
    for i in range(3):
        k.paint(I(k.box((0.5 + i * 0.13, 4.62 - i * 0.05, -0.2), (0.035, 0.3, 0.6), R=rot(0, 0, -25)), k.slab("z", -9, 0.3)), "#c8392c")

    # --- hair: long black waves down the back and the sides; a fin pokes up through the hat
    hcol = lambda P: hexc("#1c1c28") * (0.78 + 0.45 * (vnoise(P, 0.15, 4) > 0.55)[:, None])
    wav = k.noise(0.22, 3)
    hair = U(k.ell((0, 5.75, 0.3), (1.0, 0.95, 0.82)), k.box((0, 4.55, 0.74), (0.95, 1.3, 0.3), r=0.12),
             k.box((0, 5.1, 0.25), (1.0, 0.95, 0.66), r=0.12))
    hair = S(hair, k.box((0, 5.3, -0.75), (1.3, 1.2, 0.55)))  # keep the face free
    hair = np.maximum(hair, (3.5 + wav * 0.7) - k.Y)  # jagged ends
    k.add(hair, hcol, "Hair", limb="Head", under=True)
    for sx in (-1, 1):
        lock = I(k.box((1.0 * sx, 5.15, 0.02), (0.13, 1.0, 0.48)), (4.2 + wav * 0.4) - k.Y)
        k.add(lock, hcol, "Hair", limb="Head", under=True)
    fin = I(k.cap((0, 6.35, 0.15), (0, 7.4, 0.62), 0.42, 0.03), k.slab("x", -0.09, 0.09), k.slab("y", 6.3, 9))
    k.add(fin, lambda P: np.where((P[:, 1] > 7.1)[:, None], hexc("#6a74b2"), np.where((P[:, 2] > 0.45)[:, None], hexc(skin_d), hexc(skin))), "Hair", limb="Head")

    # --- the white fur hat: a fluffy band with a grey cap on top
    fur = k.noise(0.12, 9)
    band = k.cyl((0, 6.28, 0.02), 0.98, 0.17) - fur * 0.1
    band = S(band, k.cyl((0, 6.28, 0.02), 0.78, 0.4))
    k.add(band, lambda P: hexc("#f4f1e8") * (0.86 + 0.14 * (vnoise(P, 0.1, 5) > 0.5)[:, None]), "Hat", limb="Head")
    cap_ = I(k.ell((0, 6.42, 0.02), (0.84, 0.42, 0.84)), k.slab("y", 6.3, 9))
    k.add(cap_, lambda P: np.where((P[:, 1] > 6.62)[:, None], hexc("#a4a2ac"), hexc("#7c7a86")), "Hat", limb="Head", under=True)

    # --- chest tattoo: the red sun (a disc + eight rays), abs show through the open shirt
    cz = k.slab("z", -9, -0.42)
    k.paint(I(k.cyl((0, 4.02, 0), 0.19, 9, axis="z"), cz), "#c22a20", jit=0.02)
    for a in range(8):
        ang = math.radians(a * 45 + 22.5)
        c = (math.cos(ang) * 0.35, 4.02 + math.sin(ang) * 0.35, -0.8)
        k.paint(I(k.box(c, (0.045, 0.12, 0.5), R=rot(0, 0, math.degrees(ang) - 90 + 25)), cz), "#c22a20", jit=0.02)
    # right forearm tattoo (red waves on the outside)
    for y, a in ((2.95, 14), (3.12, -14), (3.29, 14)):
        k.paint(I(k.box((1.9, y, 0), (0.1, 0.035, 0.5), R=rot(a, 0, 0)), k.slab("x", 1.75, 9)), "#b8342a")

    # --- the open flowered shirt: lemon yellow with black flame splotches, short sleeves, collar, wide-open front
    shirt_col = lambda P: np.where((vnoise(P * np.array([1, 0.55, 1], F32), 0.16, 21) > 0.6)[:, None], hexc("#171717"), hexc("#f7dd34"))
    torso = U(k.box((0, 3.95, 0), (1.06, 0.92, 0.56), r=0.14), k.box((0, 2.95, 0), (0.98, 0.45, 0.52), r=0.12))
    sh = I(shell(torso, 0.12), k.slab("y", 2.6, 4.7))
    sh = S(sh, I(k.slab("z", -9, 0), k.box((0, 3.6, -0.6), (0.48, 1.2, 0.4))))
    k.add(sh, shirt_col, "Shirt")
    for sx in (-1, 1):
        sl = I(shell(k.box((1.5 * sx, 4.25, 0), (0.48, 0.55, 0.48), r=0.14), 0.12), k.slab("y", 3.7, 4.85))
        k.add(sl, shirt_col, "Shirt")
        k.add(k.box((0.5 * sx, 4.42, -0.62), (0.1, 0.32, 0.06), R=rot(0, 0, -16 * sx)), "#f7dd34", "Shirt", limb="UpperTorso")
        k.add(k.box((0.55 * sx, 4.8, 0.08), (0.2, 0.16, 0.45)), "#f7dd34", "Shirt", limb="UpperTorso")
    k.add(k.box((0, 4.82, 0.5), (0.55, 0.16, 0.1)), "#f7dd34", "Shirt", limb="UpperTorso")

    # --- purple sash (knot at the front left, a tail down the thigh), green shorts to the knee
    sash = I(shell(k.box((0, 2.86, 0), (0.92, 0.3, 0.48), r=0.1), 0.14), k.slab("y", 2.66, 3.06))
    k.add(sash, lambda P: hexc("#8a5cc8") * (0.88 + 0.12 * (np.sin(P[:, 1] * 40) > 0)[:, None]), "Sash", limb="LowerTorso")
    k.add(k.ell((-0.4, 2.86, -0.63), (0.22, 0.18, 0.13)), "#7448b0", "Sash", limb="LowerTorso")
    k.add(k.box((-0.5, 2.28, -0.62), (0.15, 0.55, 0.05), R=rot(0, 0, -8)), lambda P: hexc("#8a5cc8") * (0.86 + 0.14 * (P[:, 1] > 2.0)[:, None]), "Sash", limb="LowerTorso")
    pcol = lambda P: hexc("#3f8236") * (0.86 + 0.14 * (vnoise(P, 0.2, 8) > 0.5)[:, None])
    for sx in (-1, 1):
        leg = I(shell(k.box((0.5 * sx, 2.0, 0), (0.44, 0.85, 0.44), r=0.1), 0.13), k.slab("y", 1.28, 2.75))
        k.add(leg, pcol, "Pants")
        k.add(I(shell(k.box((0.5 * sx, 1.33, 0), (0.46, 0.09, 0.46), r=0.08), 0.12), k.slab("y", 1.22, 1.42)), "#326a2a", "Pants")
    k.add(I(shell(k.box((0, 2.75, 0), (0.92, 0.14, 0.48), r=0.08), 0.13), k.slab("y", 2.6, 2.7)), pcol, "Pants", limb="LowerTorso")
    k.cut(I(k.slab("x", -0.05, 0.05), k.slab("y", 1.0, 2.35)), "Pants")
    k.paint(I(k.slab("x", -0.05, 0.05), k.slab("y", 2.2, 2.7), k.slab("z", -9, -0.4)), "#2a5422", layer="Pants")

    # --- gold ankle rings with white feather tufts, black sandals, gold chain on the left wrist
    for sx in (-1, 1):
        x = 0.5 * sx
        for y in (0.52, 0.66):
            k.add(shell(k.cyl((x, y, 0), 0.4, 0.05), 0.1), "#f2c64a", "Jewelry")
        k.add(shell(k.cyl((x, 0.59, 0), 0.4, 0.02), 0.08), "#a07a24", "Jewelry", under=True)
        tuft = I(shell(k.cyl((x, 0.35, 0), 0.4, 0.14), 0.16), (0.18 + fur * 0.16) - k.Y, k.Y - 0.47)
        k.add(tuft, lambda P: hexc("#f7f5ef") * (0.88 + 0.12 * (vnoise(P, 0.08, 6) > 0.5)[:, None]), "Jewelry")
        k.add(k.box((x, 0.03, -0.14), (0.47, 0.035, 0.62)), "#262428", "Shoes", limb="LeftFoot" if sx < 0 else "RightFoot")
        k.add(I(shell(k.box((x, 0.2, -0.38), (0.41, 0.12, 0.18)), 0.08), k.slab("y", 0.18, 0.32)), "#2e2c30", "Shoes")
        for tx in (-0.24, -0.08, 0.08, 0.24):
            k.paint(I(k.box((x + tx, 0.15, -0.7), (0.02, 0.16, 0.05))), skin_d)
    chain = shell(k.cyl((-1.5, 2.6, 0), 0.4, 0.06), 0.1)
    k.add(chain, lambda P: np.where(((np.floor(P[:, 0] * 10) + np.floor(P[:, 2] * 10)) % 2 == 0)[:, None], hexc("#f4c94a"), hexc("#a8801e")), "Jewelry")
    k.bake_ao()

    # --- Kiribachi: a long saw-sword, big hooked teeth along the top edge, red-black wrapped grip
    w = Kit((1.0, 1.6, -6.0), (2.0, 3.6, 0.8), seed=5)
    gx, gy = 1.5, 2.28
    w.add(w.cyl((gx, gy, 0.05), 0.13, 0.42, axis="z"), lambda P: np.where(((np.floor(P[:, 2] * 7) + (P[:, 1] > gy)) % 2 == 0)[:, None], hexc("#b0242a"), hexc("#1a1618")), "Weapon", limb="RightHand")
    w.add(w.cyl((gx, gy, 0.52), 0.18, 0.06, axis="z"), "#2a2628", "Weapon", limb="RightHand")
    w.add(w.box((gx, gy + 0.02, -0.42), (0.16, 0.3, 0.06), r=0.03), "#3a3438", "Weapon", limb="RightHand")
    blade = w.box((gx, gy + 0.1, -2.95), (0.07, 0.3, 2.5))
    blade = U(blade, w.box((gx, gy + 0.18, -5.25), (0.07, 0.38, 0.22), R=rot(-25, 0, 0)))
    w.add(blade, lambda P: np.where((P[:, 1] < gy - 0.12)[:, None], hexc("#e6ebf1"), np.where((P[:, 1] > gy + 0.3)[:, None], hexc("#6a7282"), hexc("#a9b2c0"))), "Weapon", limb="RightHand")
    for i in range(8):
        z0 = -0.85 - i * 0.6
        for j in range(6):  # stepped hooked tooth leaning toward the tip
            ln = 0.48 - j * 0.08
            w.add(w.box((gx, gy + 0.45 + j * 0.1, z0 - 0.22 - j * 0.045), (0.06, 0.05, ln / 2)),
                  "#e9edf2" if j >= 4 else "#c3cad5", "Weapon", limb="RightHand")
    w.bake_ao(0.3)
    return [k, w]


# ================================================================ set 2 (owner OK on set 1, 12 Dec)
def katana(w, hand="RightHand", length=3.3, guard="#c8a040", wrap="#1c1c24", wrap2="#d8d0c0"):
    """a katana held forward along -Z from the hand: wrapped grip, round guard, slightly curved blade, light hamon edge"""
    gx, gy = (1.5 if hand == "RightHand" else -1.5), 2.28
    w.add(w.cyl((gx, gy, 0.05), 0.11, 0.42, axis="z"),
          lambda P: np.where(((np.floor(P[:, 2] * 7) + np.floor((P[:, 0] - gx + P[:, 1] - gy) * 9)) % 2 == 0)[:, None], hexc(wrap), hexc(wrap2)), "Weapon", limb=hand)
    w.add(w.cyl((gx, gy, -0.42), 0.25, 0.04, axis="z"), guard, "Weapon", limb=hand)
    mid = (gx, gy + 0.06, -0.46 - length * 0.55)
    tip = (gx, gy + 0.22, -0.46 - length)
    edge = lambda P: np.where((P[:, 1] < gy - 0.02 + (np.clip(-P[:, 2] - 0.46, 0, 9) / length) ** 2 * 0.22)[:, None], hexc("#f6f8fb"), hexc("#aeb6c2"))
    w.add(w.blade((gx, gy, -0.46), mid, 0.17, 0.05, side=(0, 1, 0), taper=0.92), edge, "Weapon", limb=hand)
    w.add(w.blade(mid, tip, 0.157, 0.05, side=(0, 1, 0), taper=0.15), edge, "Weapon", limb=hand)


def long_hair(k, color, top=6.45, back_to=4.9, sides_to=5.3, spike=0.22, seed=100):
    hair = U(k.box((0, top, 0.05), (0.95, 0.22, 0.95), r=0.1), k.box((0, (5.9 + back_to) / 2 + 0.25, 0.86), (0.95, (5.9 - back_to) / 2 + 0.3, 0.16), r=0.06))
    for sx in (-1, 1):
        hair = U(hair, k.box((0.92 * sx, (6.2 + sides_to) / 2, 0.15), (0.08, (6.2 - sides_to) / 2, 0.75)))
    hair = np.maximum(hair, k.Y - (top + 0.2 + k.noise(0.13, seed) * spike))
    hair = S(hair, k.box((0, 5.55, -0.95), (0.8, 0.62, 0.2)))
    hair = hair - k.noise(0.1, seed + 1) * 0.06
    k.add(hair, lambda P: hexc(color) * (0.8 + 0.3 * (vnoise(P, 0.1, seed + 2) > 0.5)[:, None]), "Hair", limb="Head", under=True)


# ---------------------------------------------------------------- B5 Bandit Chief Ragmaw (Higuma)
def ragmaw():
    k = Kit((-2.6, 0, -2.6), (2.6, 7.2, 2.2))
    skin, skin_d = "#d9a27a", "#b0784e"
    body(k, skin, chest=1.15, arm=1.15, leg=1.08)
    abs_paint(k, skin_d)
    k.pixmap([
        "..................",
        ".bbbbbb....bbbbbb.",
        "..bbbbbb..bbbbbb..",
        "...wpw......wpw...",
        "...ddd......ddd...",
        "........NN........",
        ".......NNNN.......",
        "......dd..dd......",
        ".....tttttttt.....",
        ".....tktktktk.....",
    ], {"b": ("#141010", 1), "w": ("#f4f2ea", 0), "p": ("#121216", 0), "d": (skin_d, 0), "N": (skin, 1),
        "t": ("#f4efe0", 0), "k": ("#6a4a3a", 0)}, 0.85, 6.05)
    for i, (x, y) in enumerate(((-0.33, 6.05), (-0.38, 5.95), (-0.43, 5.85), (-0.48, 5.75), (-0.53, 5.65), (-0.58, 5.55), (-0.63, 5.45))):
        k.pixel(x, y, "#9a4a3c", -1)
    # full black beard + heavy moustache, long wild black hair
    beard = U(k.ell((0, 4.8, -0.5), (0.98, 0.62, 0.6)), k.box((0, 5.05, -0.62), (0.95, 0.12, 0.32)))
    for sx in (-1, 1):
        beard = U(beard, k.box((0.9 * sx, 5.45, -0.3), (0.1, 0.42, 0.45)))
    beard = I(beard, k.slab("y", 4.2, 5.85))
    beard = S(beard, I(k.box((0, 5.55, -0.9), (0.8, 0.5, 0.4)), k.slab("y", 5.12, 9)))
    beard = S(beard, I(k.box((0, 5.15, -0.9), (0.34, 0.11, 0.4))))
    k.add(beard - k.noise(0.1, 110) * 0.07, lambda P: hexc("#1c1614") * (0.8 + 0.4 * (vnoise(P, 0.09, 111) > 0.5)[:, None]), "Beard", limb="Head")
    stache = U(k.box((0, 5.3, -0.93), (0.42, 0.07, 0.06), r=0.03), k.cap((0.4, 5.28, -0.93), (0.52, 5.05, -0.95), 0.06, 0.04), k.cap((-0.4, 5.28, -0.93), (-0.52, 5.05, -0.95), 0.06, 0.04))
    k.add(stache, "#141010", "Beard", limb="Head")
    long_hair(k, "#1a1614", top=6.55, back_to=4.55, sides_to=5.0, spike=0.45, seed=112)
    # open sand-coloured shirt (sleeves rolled to the elbow), dark red sash, leather bracers, baggy breeches, boots
    top(k, "#d8c8a0", 2.62, 4.75, open_half=0.42, open_y=4.9)
    sleeves(k, "#d8c8a0", 3.45, 4.95, g=0.04)
    for sx in (-1, 1):
        k.add(I(shell(k.box((1.5 * sx, 2.9, 0), (0.4, 0.38, 0.4), r=0.08), 0.12), k.slab("y", 2.55, 3.3)),
              lambda P: hexc("#5a3a24") * (0.85 + 0.2 * ((P[:, 1] * 8) % 1.0 > 0.5)[:, None]), "Bracer")
    k.add(I(shell(k.box((0, 2.92, 0), (0.95, 0.3, 0.5), r=0.1), 0.15), k.slab("y", 2.62, 3.2)), "#8a2a26", "Sash", limb="LowerTorso")
    k.add(k.box((-0.55, 2.4, -0.66), (0.16, 0.45, 0.05)), "#7a2420", "Sash", limb="LowerTorso")
    legwear(k, "#5a5048", 0.85, 2.72, g=0.14)
    boots(k, "#3a2a1e", 0.95)
    # brown cloak from the shoulders with a shaggy dark fur mantle
    cape_up = I(shell(torso_form(k, 0.48), 0.12), k.slab("y", 2.9, 5.0), k.slab("z", -0.1, 9))
    k.add(cape_up, "#6a4a30", "Cape", limb="UpperTorso")
    skirt(k, "#6a4a30", 0.55, 2.95, flare=0.4, g=0.48, back_only=True, layer="Cape")
    fur(k, I(shell(k.cyl((0, 4.92, 0.12), 1.1, 0.16), 0.3), k.slab("z", -0.45, 9)), "#5a4632", 0.12, 113, "Fur", "UpperTorso")
    k.bake_ao()

    # the curved bandit sword (a broad dao): leather grip, brass guard, a wide single-edged blade curving up
    w = Kit((0.6, 1.4, -4.6), (2.4, 3.4, 0.8), seed=29)
    gx, gy = 1.5, 2.28
    w.add(w.cyl((gx, gy, 0.08), 0.12, 0.42, axis="z"), lambda P: hexc("#4a3020") * (0.8 + 0.3 * ((P[:, 2] * 9) % 1.0 > 0.5)[:, None]), "Weapon", limb="RightHand")
    w.add(w.box((gx, gy, -0.4), (0.1, 0.3, 0.06), r=0.03), "#c8a040", "Weapon", limb="RightHand")
    mid, tip = (gx, gy + 0.12, -2.2), (gx, gy + 0.55, -3.9)
    edge = lambda P: np.where((P[:, 1] < gy - 0.12 + np.clip(-P[:, 2] - 0.5, 0, 9) * 0.16)[:, None], hexc("#f2f4f6"), hexc("#9aa2ae"))
    w.add(w.blade((gx, gy, -0.46), mid, 0.36, 0.06, side=(0, 1, 0), taper=1.0), edge, "Weapon", limb="RightHand")
    w.add(w.blade(mid, tip, 0.36, 0.06, side=(0, 1, 0), taper=0.25), edge, "Weapon", limb="RightHand")
    w.bake_ao(0.25)
    return [k, w]


# ---------------------------------------------------------------- B6 Pampered Ensign Velour (Helmeppo)
def velour():
    k = Kit((-2.4, 0, -2.6), (2.4, 7.0, 2.0))
    skin, skin_d = "#f2d6be", "#d0ac92"
    body(k, skin, chest=0.92, arm=0.92, leg=0.95)
    k.pixmap([
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "........NN........",
        "........NN........",
        "..................",
        "..................",
        "....d.......llll..",
        ".....llllllll.....",
    ], {"N": (skin, 1), "d": (skin_d, 0), "l": ("#9a5a5a", 0)}, 0.85, 6.05)
    # the long chin jutting forward
    k.add(k.box((0, 4.82, -0.98), (0.34, 0.2, 0.16), r=0.07), skin, "Skin", limb="Head")
    # slim slit-visor shades: a dark band across both eyes, a glint line
    k.pixmap([
        ".kkkkkkkkkkkkkkkk.",
        ".kgggggkkkkgggggk.",
        "..kkkkk....kkkkk..",
    ], {"k": ("#141418", 1), "g": ("#5a6a8a", 1)}, 0.85, 5.8, layer="Glasses")
    for sx in (-1, 1):
        k.add(k.box((0.92 * sx, 5.75, -0.35), (0.04, 0.04, 0.55)), "#141418", "Glasses", limb="Head")
    # blond bowl cut: a smooth cap, a straight fringe down to the brow, sides over the ears
    hair = U(k.box((0, 6.42, 0.05), (0.96, 0.2, 0.96), r=0.12), k.box((0, 6.1, -0.92), (0.95, 0.22, 0.07)),
             k.box((0, 5.85, 0.55), (0.96, 0.55, 0.42)))
    for sx in (-1, 1):
        hair = U(hair, k.box((0.93 * sx, 5.95, -0.1), (0.07, 0.45, 0.85)))
    hair = I(hair, k.slab("y", 5.45, 9))
    k.add(hair, lambda P: hexc("#f2d466") * (0.86 + 0.18 * (((P[:, 0] * 7) % 1.0) < 0.3)[:, None]), "Hair", limb="Head", under=True)
    # purple suit: white shirt collar + red cravat, gold buttons, purple pants, brown shoes
    top(k, "#f6f4f0", 2.62, 4.75)
    k.add(U(k.box((0, 4.45, -0.62), (0.12, 0.16, 0.06)), k.cap((0, 4.32, -0.64), (0.05, 3.95, -0.66), 0.08, 0.05)), "#c0283a", "Cravat", limb="UpperTorso")
    coat = I(shell(torso_form(k, 0.12), 0.12), k.slab("y", 2.45, 4.85))
    coat = S(coat, I(k.slab("z", -9, 0), k.box((0, 4.62, -0.6), (0.32, 0.7, 0.5))))
    k.add(coat, "#7a4aa8", "Coat")
    sleeves(k, "#7a4aa8", 2.6, 4.95, g=0.03, layer="Coat")
    for sx in (-1, 1):
        k.add(k.box((0.38 * sx, 4.3, -0.7), (0.12, 0.4, 0.05), R=rot(0, 0, -14 * sx)), "#5e3486", "Coat", limb="UpperTorso")
    for y in (3.05, 3.4, 3.75):
        k.pixel(0.0, y, "#e2b848", 1, layer="Coat")
    skirt(k, "#7a4aa8", 1.9, 2.75, flare=0.1, g=0.14, open_half=0.3)
    legwear(k, "#4e2e74", 0.35, 2.7, g=0.02)
    boots(k, "#6a4228", 0.35, toe=0.7)
    k.bake_ao()

    # a thin sabre with a gold basket guard
    w = Kit((0.7, 1.4, -4.6), (2.3, 3.2, 0.8), seed=31)
    gx, gy = 1.5, 2.28
    w.add(w.cyl((gx, gy, 0.05), 0.09, 0.38, axis="z"), "#3a2a3a", "Weapon", limb="RightHand")
    guard = I(shell(w.ell((gx, gy, -0.2), (0.26, 0.3, 0.3)), 0.04), w.slab("z", -0.4, 0.05), w.slab("x", gx - 0.4, gx + 0.4))
    w.add(U(guard, w.cyl((gx, gy, -0.38), 0.16, 0.03, axis="z")), "#e2b848", "Weapon", limb="RightHand")
    mid, tip = (gx, gy + 0.03, -2.2), (gx, gy + 0.14, -4.1)
    w.add(w.blade((gx, gy, -0.4), mid, 0.12, 0.035, side=(0, 1, 0), taper=0.95), "#c4ccd6", "Weapon", limb="RightHand")
    w.add(w.blade(mid, tip, 0.114, 0.035, side=(0, 1, 0), taper=0.1), "#d6dde6", "Weapon", limb="RightHand")
    w.bake_ao(0.2)
    return [k, w]


# ---------------------------------------------------------------- B8 Beast Tamer Bristle (Mohji)
def bristle():
    k = Kit((-2.4, 0, -2.6), (2.4, 7.6, 2.0))
    skin, skin_d = "#f0c8a0", "#c89c72"
    body(k, skin, chest=1.02, arm=1.0)
    abs_paint(k, skin_d)
    k.pixmap([
        "..................",
        "..bbbbb....bbbbb..",
        "..................",
        "...wwp......pww...",
        "...ddd......ddd...",
        "........NN........",
        ".......NNNN.......",
        "..................",
        ".....l.......l....",
        "......lfllllf.....",
    ], {"b": ("#3a2a20", 1), "w": ("#f4f2ea", 0), "p": ("#121216", 0), "d": (skin_d, 0), "N": (skin, 1),
        "l": ("#8a3a3a", 0), "f": ("#ffffff", 0)}, 0.85, 6.05)
    # cream hair styled as a bear head: a fluffy round cap with two round ears on top
    hcol = lambda P: hexc("#f2ece0") * (0.84 + 0.18 * (vnoise(P, 0.09, 121) > 0.5)[:, None])
    hair = U(k.ell((0, 6.4, 0.08), (1.02, 0.42, 1.0)), k.box((0, 5.75, 0.82), (0.96, 0.55, 0.16), r=0.08))
    for sx in (-1, 1):
        hair = U(hair, k.ball((0.62 * sx, 6.85, 0.1), 0.32), k.box((0.93 * sx, 5.95, 0.1), (0.08, 0.38, 0.6)))
    hair = S(hair, k.box((0, 5.6, -0.95), (0.8, 0.5, 0.2)))
    k.add(hair - k.noise(0.1, 120) * 0.07, hcol, "Hair", limb="Head", under=True)
    for sx in (-1, 1):
        k.add(k.ball((0.62 * sx, 6.86, -0.18), 0.16), "#d8b8a0", "Hair", limb="Head")
    # brown fur vest on the bare chest with a big cream fur collar and trims
    vest = I(shell(torso_form(k, 0.1), 0.14), k.slab("y", 2.95, 4.8))
    vest = S(vest, I(k.slab("z", -9, 0), k.slab("x", -0.55, 0.55)))
    k.add(vest - k.noise(0.1, 122) * 0.05, lambda P: hexc("#8a6a48") * (0.82 + 0.22 * (vnoise(P, 0.08, 123) > 0.5)[:, None]), "Vest")
    fur(k, I(shell(k.cyl((0, 4.85, 0.1), 0.98, 0.14), 0.3), k.slab("z", -0.6, 9)), "#e8dcc4", 0.12, 124, "Fur", "UpperTorso")
    for sx in (-1, 1):
        fur(k, k.box((0.6 * sx, 3.75, -0.62), (0.1, 0.85, 0.1)), "#e8dcc4", 0.08, 125 + sx, "Fur", "UpperTorso")
        fur(k, shell(k.cyl((1.5 * sx, 4.5, 0), 0.5, 0.18), 0.14), "#e8dcc4", 0.1, 127 + sx, "Fur")
    k.add(I(shell(k.box((0, 2.92, 0), (0.94, 0.3, 0.5), r=0.1), 0.15), k.slab("y", 2.62, 3.15)), "#d8c8a0", "Sash", limb="LowerTorso")
    legwear(k, "#5a4a6e", 0.85, 2.72, g=0.12)
    boots(k, stripes_fn("y", 0.14, 0.5, "#e8e0d0", "#b8ac98"), 0.95)
    gloves(k, "#7a5a3c", 2.6)
    k.bake_ao()

    # the tamer's whip: a braided handle in the right hand, the lash falling forward in a loose loop
    w = Kit((0.6, 0.2, -2.6), (2.6, 3.0, 0.8), seed=37)
    gx, gy = 1.5, 2.28
    w.add(w.cyl((gx, gy, -0.05), 0.11, 0.5, axis="z"), lambda P: np.where((((P[:, 2] + P[:, 1]) * 8) % 1.0 < 0.5)[:, None], hexc("#5a3a24"), hexc("#7a5434")), "Weapon", limb="RightHand")
    w.add(w.cyl((gx, gy, 0.47), 0.14, 0.05, axis="z"), "#c8a040", "Weapon", limb="RightHand")
    pts = [(gx, gy, -0.55), (gx + 0.05, gy - 0.25, -1.25), (gx + 0.2, gy - 0.9, -1.6), (gx + 0.32, gy - 1.55, -1.4),
           (gx + 0.25, gy - 1.85, -0.85), (gx + 0.05, gy - 1.6, -0.45), (gx - 0.05, gy - 1.2, -0.7), (gx - 0.02, gy - 1.05, -1.2)]
    radii = [0.08, 0.075, 0.07, 0.065, 0.06, 0.055, 0.05, 0.04]
    w.add(w.tube(pts, radii), lambda P: hexc("#6a4830") * (0.82 + 0.25 * ((P[:, 1] * 10) % 1.0 > 0.5)[:, None]), "Weapon", limb="RightHand")
    w.bake_ao(0.2)
    return [k, w]


# ---------------------------------------------------------------- B11 Circus Ringmaster (Cabaji)
def ringmaster():
    k = Kit((-2.4, 0, -2.6), (2.4, 7.0, 2.8))
    skin, skin_d = "#efc8a2", "#c89c74"
    body(k, skin, chest=1.0, arm=1.0, leg=1.04)
    k.pixmap([
        "..................",
        "..bbbbbb..bbbbbb..",
        "..................",
        "...wwpw....wpww...",
        "....dd......dd....",
        "........NN........",
        ".......NNNd.......",
        "..................",
        "....l........l....",
        ".....llllllll.....",
    ], {"b": ("#2a1e18", 1), "w": ("#f6f4ee", 0), "p": ("#141418", 0), "d": (skin_d, 0), "N": (skin, 1), "l": ("#8a4a40", 0)}, 0.85, 6.05)
    # slicked-back dark brown hair
    hair = U(k.box((0, 6.4, 0.08), (0.93, 0.2, 0.92), r=0.12), k.box((0, 5.65, 0.82), (0.93, 0.7, 0.12), r=0.06), k.box((0, 6.15, 0.3), (0.93, 0.3, 0.6)))
    hair = S(hair, k.box((0, 5.95, -0.9), (1.2, 0.2, 0.3)))
    k.add(hair, lambda P: hexc("#3a2a20") * (0.8 + 0.35 * (((P[:, 0] * 6 + P[:, 2] * 0.6) % 1.0) < 0.35)[:, None]), "Hair", limb="Head", under=True)
    for sx in (-1, 1):
        k.add(k.box((0.91 * sx, 5.8, -0.05), (0.04, 0.35, 0.35)), "#3a2a20", "Hair", limb="Head", under=True)
    # cream shirt, dark green swordsman's coat with gold trim open at the front, light breeches, tall boots
    top(k, "#eee6d2", 2.62, 4.75)
    coat = I(shell(torso_form(k, 0.12), 0.12), k.slab("y", 2.5, 4.85))
    coat = S(coat, I(k.slab("z", -9, 0), k.slab("x", -0.36, 0.36)))
    k.add(coat, "#2e5a3a", "Coat")
    sleeves(k, "#2e5a3a", 2.6, 4.95, g=0.03, layer="Coat")
    skirt(k, "#2e5a3a", 0.9, 2.8, flare=0.3, g=0.16, open_half=0.4)
    k.paint(I(U(k.slab("y", 0.9, 1.05), I(k.slab("z", -9, -0.05), S(k.slab("x", -0.55, 0.55), k.slab("x", -0.34, 0.34)))), k.slab("y", 0.85, 4.9)), "#e0c060", layer="Coat")
    for sx in (-1, 1):
        k.add(shell(k.cyl((1.5 * sx, 2.62, 0), 0.5, 0.06), 0.08), "#e0c060", "Coat")
    k.add(I(shell(k.box((0, 2.86, 0), (0.94, 0.3, 0.5), r=0.1), 0.13), k.slab("y", 2.7, 2.98)), "#3a2a20", "Belt", limb="LowerTorso")
    legwear(k, "#e6dcc4", 1.2, 2.72, g=0.04)
    boots(k, "#3a2820", 1.35)
    # the long scarf: wound twice round the neck, one end down the chest, one end streaming behind to the knees
    scol = lambda P: np.where(((P[:, 1] * 3.5 + P[:, 2] * 0.5) % 1.0 < 0.22)[:, None], hexc("#b8362e"), hexc("#e8c24a"))
    k.add(I(shell(k.cyl((0, 4.88, 0.04), 0.7, 0.2), 0.36), k.slab("y", 4.55, 5.15)) - k.noise(0.1, 131) * 0.05, scol, "Scarf", limb="UpperTorso")
    k.add(U(k.blade((0.28, 4.75, -0.78), (0.4, 3.35, -0.86), 0.5, 0.14, side=(1, 0, 0), taper=0.85),
            k.blade((0.4, 3.35, -0.86), (0.36, 2.05, -0.95), 0.43, 0.14, side=(1, 0, 0), taper=0.9)), scol, "Scarf", limb="UpperTorso")
    k.add(k.tube([(-0.55, 4.85, 0.0), (-0.95, 4.95, 0.55), (-0.7, 4.4, 1.2), (-0.6, 3.3, 1.75), (-0.5, 1.9, 2.25)], [0.24, 0.24, 0.22, 0.21, 0.2]), scol, "Scarf", limb="UpperTorso")
    k.bake_ao()

    w = Kit((0.6, 1.4, -4.4), (2.4, 3.2, 0.8), seed=41)
    katana(w, length=3.4, guard="#e0c060", wrap="#2e5a3a", wrap2="#e8dcc0")
    w.bake_ao(0.2)
    return [k, w]


# ---------------------------------------------------------------- B15 Depths Warden (Kuroobi)
def depths_warden():
    k = Kit((-2.6, 0, -2.6), (2.6, 7.2, 2.0))
    skin, skin_d, skin_l = "#3c4a62", "#2a3448", "#c8d2e0"
    body(k, skin, chest=1.12, arm=1.1)
    fists_detail(k, skin, skin_d)
    k.pixmap([
        "..................",
        "..................",
        "..bbbbb....bbbbb..",
        "...yyp......pyy...",
        "....d........d....",
        "..................",
        ".........d........",
        "..g..........g....",
        "..g.LLLLLLLLL.g...",
        "..g.Lllllllll.g...",
        ".....LLLLLLLL.....",
    ], {"b": ("#1a2030", 1), "y": ("#e8e0a0", 0), "p": ("#101014", 0), "d": (skin_d, 0), "g": (skin_d, -1),
        "L": ("#5a6680", 1), "l": ("#1a1e28", 0)}, 0.85, 6.05)
    # manta-ray head: a flattened wide crown and two broad fins sweeping out and down from the temples (pale undersides)
    mcol = lambda P: np.where((P[:, 1] < 5.5 - (np.abs(P[:, 0]) - 0.9) * 0.6)[:, None], hexc(skin_l), hexc(skin))
    for sx in (-1, 1):
        fin = U(k.blade((0.88 * sx, 6.15, 0.05), (1.8 * sx, 5.05, 0.15), 0.95, 0.14, side=(0, 1, 0), taper=0.3),
                k.blade((0.85 * sx, 6.3, -0.55), (1.15 * sx, 6.0, -1.2), 0.18, 0.1, side=(0, 1, 0), taper=0.3))
        k.add(fin, mcol, "Head", limb="Head")
    # white karate gi: crossed lapels (left over right), short sleeves, black belt with hanging ends, bare feet
    gi = lambda P: np.where((np.abs(P[:, 0] + (P[:, 1] - 4.75) * 0.55) < 0.07)[:, None] & (P[:, 2] < -0.3)[:, None], hexc("#cfc8b8"), hexc("#f4f0e6"))
    top(k, gi, 2.6, 4.8, g=0.06)
    k.cut(I(k.slab("z", -9, -0.2), k.slab("y", 4.2, 9), np.maximum(-(k.Y - 4.2 - np.abs(k.X) * 1.2), k.Y - 9)), "Shirt")
    sleeves(k, "#f4f0e6", 3.55, 4.95, g=0.1)
    k.add(I(shell(k.box((0, 2.86, 0), (0.98, 0.26, 0.54), r=0.1), 0.13), k.slab("y", 2.66, 3.04)), "#141418", "Belt", limb="LowerTorso")
    for sx in (-1, 1):
        k.add(k.box((0.22 * sx, 2.4, -0.7), (0.09, 0.42, 0.04), R=rot(0, 0, 8 * sx)), "#141418", "Belt", limb="LowerTorso")
    legwear(k, "#f4f0e6", 0.75, 2.66, g=0.12)
    k.bake_ao()
    return [k]


# ---------------------------------------------------------------- B7 / B9 Master Ironreed (Koshiro)
def ironreed():
    k = Kit((-2.4, 0, -2.6), (2.4, 7.0, 2.2))
    skin, skin_d = "#f0d2b4", "#cca888"
    body(k, skin, chest=0.96, arm=0.96)
    k.pixmap([
        "..................",
        "..bbbbb....bbbbb..",
        "..................",
        "...e...e..e...e...",
        "....eee....eee....",
        "........NN........",
        ".......NNNN.......",
        "..................",
        "......l.....l.....",
        ".......lllll......",
    ], {"b": ("#9a9aa2", 1), "e": ("#2a2228", 0), "N": (skin, 1), "l": ("#8a5a50", 0)}, 0.85, 6.05)
    # round glasses (thin dark frames, pale lenses), arms back over the ears
    k.pixmap([
        "...ffff....ffff...",
        "..fggGgf..fgGggf..",
        "..fggggffffggggf..",
        "..fggggf..fggggf..",
        "...ffff....ffff...",
    ], {"f": ("#2a2420", 1), "g": ("#d8e6f0", 1), "G": ("#ffffff", 1)}, 0.85, 5.85, layer="Glasses")
    for sx in (-1, 1):
        k.add(k.box((0.92 * sx, 5.7, -0.35), (0.04, 0.04, 0.55)), "#2a2420", "Glasses", limb="Head")
    # grey hair swept back and tied in a long ponytail (owner-approved story look: grey)
    hcol = lambda P: hexc("#c4c4ca") * (0.82 + 0.22 * (((P[:, 0] * 6 + P[:, 1]) % 1.0) < 0.35)[:, None])
    hair = U(k.box((0, 6.42, 0.08), (0.94, 0.2, 0.92), r=0.12), k.box((0, 5.85, 0.83), (0.94, 0.55, 0.12), r=0.06), k.box((0, 6.15, 0.3), (0.94, 0.3, 0.6)))
    hair = S(hair, k.box((0, 6.0, -0.9), (1.2, 0.18, 0.3)))
    for sx in (-1, 1):
        hair = U(hair, k.box((0.92 * sx, 5.85, -0.05), (0.06, 0.4, 0.4)))
    k.add(hair, hcol, "Hair", limb="Head", under=True)
    k.add(k.tube([(0, 6.0, 0.98), (0, 5.4, 1.18), (0, 4.6, 1.28), (0, 4.0, 1.22)], [0.2, 0.18, 0.15, 0.08]) - k.noise(0.1, 140) * 0.04, hcol, "Hair", limb="Head")
    k.add(k.cyl((0, 6.0, 1.0), 0.17, 0.08, R=rot(-20, 0, 0)), "#e8e0d0", "Hair", limb="Head")
    # kimono: white under-collar, grey-blue crossed top, wide sleeves, dark obi, wide dark hakama, white tabi + sandals
    kim = lambda P: np.where((np.abs(P[:, 0] + (P[:, 1] - 4.75) * 0.5) < 0.08)[:, None] & (P[:, 2] < -0.3)[:, None], hexc("#f0ece2"), hexc("#6a7488"))
    top(k, kim, 2.6, 4.8, g=0.08, layer="Kimono")
    for sx in (-1, 1):
        k.add(I(shell(arm_form(k, sx, 0.05), 0.12), k.slab("y", 2.75, 4.95)), "#6a7488", "Kimono")
    k.add(I(shell(k.box((0, 2.9, 0), (0.98, 0.3, 0.54), r=0.1), 0.15), k.slab("y", 2.6, 3.25)), "#2a2a32", "Obi", limb="LowerTorso")
    legwear(k, "#2e3242", 0.5, 2.66, g=0.2, layer="Hakama")
    skirt(k, "#2e3242", 1.4, 2.66, flare=0.2, g=0.22, open_half=0.0, layer="Hakama")
    k.paint(I(k.slab("x", -0.06, 0.06), k.slab("y", 1.4, 2.6)), "#24283a", layer="Hakama")
    boots(k, "#f2efe8", 0.5, sole="#6a4a30", toe=0.62)
    # the black scabbard at the left hip
    k.add(k.cap((-1.05, 2.95, -0.75), (-1.12, 2.45, 1.55), 0.12), lambda P: np.where((np.abs(P[:, 2] + 0.45) < 0.08)[:, None], hexc("#c8a040"), hexc("#1a1a20")), "Scabbard", limb="LowerTorso")
    k.bake_ao()

    w = Kit((0.6, 1.4, -4.4), (2.4, 3.2, 0.8), seed=43)
    katana(w, length=3.3)
    w.bake_ao(0.2)
    return [k, w]


BOSSES2 = {"BanditChief": ragmaw, "SpoiledEnsign": velour, "BeastTamer": bristle, "RingMaster": ringmaster,
           "DepthsWarden": depths_warden, "IronreedTwin": ironreed}


BOSSES = {"AxeCaptain": axe_captain, "CaptainConfetti": captain_confetti, "SilentClaw": captain_kurou,
          "ArmadaAdmiral": don_kriex, "SawtoothOverlord": sawtooth, "MistCommodore": commodore_smokar}
BOSSES.update(BOSSES2)


PREVIEW_RIGHT = {"ArmadaAdmiral": 62}  # the big shield-spear: swing the arm wider so the preview shows the body


def main():
    os.makedirs(os.path.join(OUT, "preview"), exist_ok=True)
    allstats = {}
    for key, fn in BOSSES.items():
        if ONLY and key not in ONLY:
            continue
        K.reset()
        kits = fn()
        objs, stats = build_boss("Boss_" + key, kits)
        export(objs, os.path.join(OUT, "Boss_" + key + ".glb"))
        allstats[key] = stats
        if PREVIEW:
            pose_preview(objs, right=PREVIEW_RIGHT.get(key, 22))
            render(objs, os.path.join(OUT, "preview", "Boss_" + key + "_front.png"), 0)
            render(objs, os.path.join(OUT, "preview", "Boss_" + key + "_34.png"), 35)
    with open(os.path.join(OUT, "preview", "boss_stats.json"), "w") as f:
        json.dump(allstats, f, indent=1)


if __name__ == "__main__":
    main()
