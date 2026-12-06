"""Origin intro cutscene storyboards (C0 of docs/Plan-OriginCutscenes.md): one keyframe still per shot, staged on the
REAL island geometry (tools/export_island.luau JSON) with voxel stand-in actors and blockout props.

  blender -b -P tools/blender/storyboard.py -- --shots docs/storyboards/shots.json --islands <dir of <IslandId>.json>
          --models assets/models3d --out <raw png dir> [--only Castaway[:3]] [--samples 48] [--res 960x540]

then `python tools/storyboard_post.py` adds letterbox + subtitles + title cards and writes docs/storyboards/.

Coordinates (shots.json), so the same numbers can seed Config/Cutscenes.lua in C1:
  * `anchor` = [x, z] in the island's LAYOUT frame (World/OriginIslands.lua / Daybreak.lua numbers: unscaled, unturned,
    +Z = the island front). The game scales islands by Islands.Scale (1.5) and turns them by island.yaw.
  * every other point is an OFFSET from the anchor in real studs, in the same (turned) frame: [x, y, z], y up.
    Actors / props: y = height above the ground under them (raycast on the island) unless "abs": true (then y is
    measured from the anchor's ground). Cameras / look targets: y from the anchor's ground.
  * `on`: a prop id -> the point is in that prop's own frame (no ground snap).
  * facing: Roblox style, a model looks down its -Z. "face": [x, z] offset or an actor id; "yaw" in degrees.
Roblox (x, y up, z) -> Blender (x, -z, y).
"""
import argparse, glob, json, math, os, random, sys
import numpy as np
import bpy, bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ap = argparse.ArgumentParser()
ap.add_argument("--shots", required=True)
ap.add_argument("--islands", required=True)
ap.add_argument("--models", default="assets/models3d")
ap.add_argument("--out", required=True)
ap.add_argument("--only", default="")
ap.add_argument("--samples", type=int, default=48)
ap.add_argument("--res", default="960x540")
ap.add_argument("--gpu", default="auto")
args = ap.parse_args(argv)
DATA = json.load(open(args.shots, encoding="utf-8"))
RESX, RESY = [int(v) for v in args.res.split("x")]
os.makedirs(args.out, exist_ok=True)

# Roblox world -> Blender world
C3 = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)
C4 = np.eye(4); C4[:3, :3] = C3


ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))


def rgb(c):
    if isinstance(c, str):
        c = c.lstrip("#")
        return [int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    if max(c) > 1.0:
        return [v / 255 for v in c]
    return list(c)


def lin(c):
    return [max(0.0, v) ** 2.2 for v in rgb(c)]


# ---------------------------------------------------------------- matrices (Roblox space, numpy 4x4)
def T(x, y=None, z=None):
    if y is None:
        x, y, z = x
    M = np.eye(4); M[:3, 3] = (x, y, z)
    return M


def Rx(d):
    a = math.radians(d); c, s = math.cos(a), math.sin(a)
    M = np.eye(4); M[1, 1], M[1, 2], M[2, 1], M[2, 2] = c, -s, s, c
    return M


def Ry(d):
    a = math.radians(d); c, s = math.cos(a), math.sin(a)
    M = np.eye(4); M[0, 0], M[0, 2], M[2, 0], M[2, 2] = c, s, -s, c
    return M


def Rz(d):
    a = math.radians(d); c, s = math.cos(a), math.sin(a)
    M = np.eye(4); M[0, 0], M[0, 1], M[1, 0], M[1, 1] = c, -s, s, c
    return M


def Sc(x, y=None, z=None):
    if y is None:
        y = z = x
    return np.diag([x, y, z, 1.0])


def R3(rot):
    rx, ry, rz = rot
    return Ry(ry) @ Rx(rx) @ Rz(rz)


def yaw_to(dx, dz):
    """yaw (deg) that turns a model's -Z toward (dx, dz)"""
    return math.degrees(math.atan2(-dx, -dz))


# ---------------------------------------------------------------- unit primitives (Roblox local, centred, size 1)
def _unit(kind, seg=16):
    bm = bmesh.new()
    if kind == "ball":
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(6, seg // 2), radius=0.5)
    elif kind == "cyl":  # axis = local Y (made along Blender Z, swapped below)
        bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=0.5, radius2=0.5, depth=1.0)
    elif kind == "cone":  # tip at +Y
        bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=0.5, radius2=0.0, depth=1.0)
    elif kind == "wedge":  # Roblox WedgePart: slope rises toward -Z
        vs = [(-.5, -.5, -.5), (.5, -.5, -.5), (.5, -.5, .5), (-.5, -.5, .5), (-.5, .5, .5), (.5, .5, .5)]
        v = [bm.verts.new(x) for x in vs]
        for f in [(0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)]:
            bm.faces.new([v[i] for i in f])
    else:
        bmesh.ops.create_cube(bm, size=1.0)
    bm.verts.index_update()
    V = np.array([v.co[:] for v in bm.verts], float)
    F = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    if kind in ("cyl", "cone"):
        # bmesh made them along Blender Z: Roblox local (x, y, z) = (x_b, z_b, -y_b), so the axis is local Y
        V = V @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float).T
    return V, F


UNITS = {}


def unit(kind):
    if kind not in UNITS:
        UNITS[kind] = _unit(kind)
    return UNITS[kind]


# ---------------------------------------------------------------- materials
MATS = {}


def vc_material(name, glass=False):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    col = nt.nodes.new("ShaderNodeVertexColor"); col.layer_name = "col"
    nt.links.new(col.outputs["Color"], b.inputs["Base Color"])
    em = nt.nodes.new("ShaderNodeAttribute"); em.attribute_name = "em"
    nt.links.new(col.outputs["Color"], b.inputs["Emission Color"])
    nt.links.new(em.outputs["Fac"], b.inputs["Emission Strength"])
    ro = nt.nodes.new("ShaderNodeAttribute"); ro.attribute_name = "rough"
    nt.links.new(ro.outputs["Fac"], b.inputs["Roughness"])
    me = nt.nodes.new("ShaderNodeAttribute"); me.attribute_name = "metal"
    nt.links.new(me.outputs["Fac"], b.inputs["Metallic"])
    if glass:
        al = nt.nodes.new("ShaderNodeAttribute"); al.attribute_name = "alpha"
        nt.links.new(al.outputs["Fac"], b.inputs["Alpha"])
        m.blend_method = "BLEND" if hasattr(m, "blend_method") else None
    MATS[name] = m
    return m


# ---------------------------------------------------------------- Geo: a pile of primitives -> one mesh object
class Geo:
    """Collects primitives in a local Roblox frame; build(M_world_rbx) makes the Blender objects."""

    def __init__(self):
        self.items = []  # (kind, M, color, em, rough, metal, alpha)

    def add(self, kind, M, color, em=0.0, rough=0.75, metal=0.0, alpha=1.0):
        self.items.append((kind, M, color, em, rough, metal, alpha))
        return self

    def box(self, c, s, color, rot=(0, 0, 0), **kw):
        return self.add("box", T(c) @ R3(rot) @ Sc(*s), color, **kw)

    def wedge(self, c, s, color, rot=(0, 0, 0), **kw):
        return self.add("wedge", T(c) @ R3(rot) @ Sc(*s), color, **kw)

    def cyl(self, c, r, h, color, rot=(0, 0, 0), **kw):
        return self.add("cyl", T(c) @ R3(rot) @ Sc(r * 2, h, r * 2), color, **kw)

    def cone(self, c, r, h, color, rot=(0, 0, 0), **kw):
        return self.add("cone", T(c) @ R3(rot) @ Sc(r * 2, h, r * 2), color, **kw)

    def ball(self, c, r, color, s=(1, 1, 1), rot=(0, 0, 0), **kw):
        return self.add("ball", T(c) @ R3(rot) @ Sc(r * 2 * s[0], r * 2 * s[1], r * 2 * s[2]), color, **kw)

    def beam(self, a, b, w, color, **kw):
        """a box from point a to point b (Roblox local), square section w"""
        a, b = np.array(a, float), np.array(b, float)
        d = b - a
        L = float(np.linalg.norm(d))
        if L < 1e-6:
            return self
        f = d / L
        up = np.array([0, 1, 0.0]) if abs(f[1]) < 0.95 else np.array([1, 0, 0.0])
        x = np.cross(up, f); x /= np.linalg.norm(x)
        y = np.cross(f, x)
        M = np.eye(4); M[:3, 0], M[:3, 1], M[:3, 2] = x, y, f; M[:3, 3] = (a + b) / 2
        return self.add("box", M @ Sc(w, w, L), color, **kw)

    def merge(self, other, M=np.eye(4)):
        for (k, m, *rest) in other.items:
            self.items.append((k, M @ m, *rest))
        return self

    def build(self, name, Mw=np.eye(4), coll=None):
        groups = {False: [], True: []}
        for it in self.items:
            groups[it[6] < 0.999].append(it)
        obs = []
        for glass, items in groups.items():
            if not items:
                continue
            V, F, CC = [], [], []
            off = 0
            for (k, M, color, em, rough, metal, alpha) in items:
                lv, lf = unit(k)
                W = (C4 @ Mw @ M)
                pts = (np.c_[lv, np.ones(len(lv))] @ W.T)[:, :3]
                V.append(pts)
                c = lin(color)
                for f in lf:
                    F.append([i + off for i in f])
                    CC.append((c, em, rough, metal, alpha))
                off += len(pts)
            me = bpy.data.meshes.new(name)
            me.from_pydata(np.concatenate(V).tolist(), [], F)
            me.color_attributes.new("col", "FLOAT_COLOR", "CORNER")
            for n in ("em", "rough", "metal", "alpha"):
                me.attributes.new(n, "FLOAT", "CORNER")
            # fetch by name only after all exist: adding an attribute reallocates the others (stale pointer crash)
            nl = [len(p.loop_indices) for p in me.polygons]
            cols, ems, ros, mes, als = [], [], [], [], []
            for k, (c, em, rough, metal, alpha) in zip(nl, CC):
                cols.extend([c[0], c[1], c[2], 1.0] * k); ems.extend([em] * k); ros.extend([rough] * k); mes.extend([metal] * k); als.extend([alpha] * k)
            me.attributes["col"].data.foreach_set("color", cols)
            me.attributes["em"].data.foreach_set("value", ems)
            me.attributes["rough"].data.foreach_set("value", ros)
            me.attributes["metal"].data.foreach_set("value", mes)
            me.attributes["alpha"].data.foreach_set("value", als)
            me.materials.append(vc_material("vc_glass" if glass else "vc", glass))
            ob = bpy.data.objects.new(name + ("_glass" if glass else ""), me)
            (coll or bpy.context.scene.collection).objects.link(ob)
            obs.append(ob)
        return obs


# ---------------------------------------------------------------- text objects
FONTS = {}


def font(path):
    if path not in FONTS:
        FONTS[path] = bpy.data.fonts.load(path) if path and os.path.exists(path) else None
    return FONTS[path]


TEXTMATS = {}


def text_mat(color, em=0.0):
    key = (tuple(rgb(color)), em)
    if key not in TEXTMATS:
        m = bpy.data.materials.new("txt")
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        c = lin(color) + [1]
        b.inputs["Base Color"].default_value = c
        b.inputs["Roughness"].default_value = 0.8
        if em:
            b.inputs["Emission Color"].default_value = c
            b.inputs["Emission Strength"].default_value = em
        TEXTMATS[key] = m
    return TEXTMATS[key]


def text(body, M_rbx, size, color, coll, fnt="C:/Windows/Fonts/impact.ttf", em=0.0, align="CENTER"):
    """flat text facing local -Z (like a SurfaceGui on the front face), centred on the origin of M_rbx"""
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = body
    f = font(fnt)
    if f:
        cu.font = f
    cu.size = size
    cu.align_x = align
    cu.align_y = "CENTER"
    cu.extrude = 0.01
    ob = bpy.data.objects.new("txt", cu)
    ob.data.materials.append(text_mat(color, em))
    # Blender text: in its local XY plane, normal +Z, reads along +X. A reader standing at Roblox -Z looking at the
    # face reads along Roblox -X, so text-local (x, y, z) -> Roblox local (-x, y, -z)
    W = C4 @ M_rbx @ np.diag([-1.0, 1.0, -1.0, 1.0])
    ob.matrix_world = Matrix(W.tolist())
    coll.objects.link(ob)
    return ob


# ---------------------------------------------------------------- GLB models
GLB = {}


def glb(name):
    if name in GLB:
        return GLB[name]
    path = os.path.join(args.models, name + ".glb")
    if not os.path.exists(path):
        GLB[name] = None
        return None
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    for o in meshes:
        tmp = o.evaluated_get(dg).to_mesh()
        tmp.transform(o.matrix_world)
        bm.from_mesh(tmp)
        o.evaluated_get(dg).to_mesh_clear()
    me = bpy.data.meshes.new("G_" + name)
    bm.to_mesh(me)
    bm.free()
    for o in meshes:
        for s in o.material_slots:
            if s.material and s.material.name not in [m.name for m in me.materials]:
                me.materials.append(s.material)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    vs = np.array([v.co[:] for v in me.vertices]) if len(me.vertices) else np.zeros((1, 3))
    GLB[name] = (me, vs.min(0), vs.max(0))
    return GLB[name]


def place_glb(name, M_rbx, coll, height=None, length=None):
    """GLB (Blender axes, faces -Y) placed so its bottom-centre sits at M_rbx origin, facing Roblox -Z.
    height / length: scale to that many studs (else as modelled)."""
    g = glb(name)
    if not g:
        return None
    me, lo, hi = g
    s = 1.0
    if height:
        s = height / max(hi[2] - lo[2], 1e-3)
    if length:
        s = length / max(hi[1] - lo[1], 1e-3)
    C0 = np.eye(4); C0[:3, 3] = -np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]])
    # Blender model: front -Y, up +Z. In Roblox local that is front -Z, up +Y: Blender (x,y,z) -> Roblox (x, z, y)
    B2R = np.eye(4); B2R[:3, :3] = np.array([[1, 0, 0], [0, 0, 1], [0, 1, 0]], float)
    ob = bpy.data.objects.new(name, me)
    W = C4 @ M_rbx @ B2R @ Sc(s) @ C0
    ob.matrix_world = Matrix(W.tolist())
    coll.objects.link(ob)
    return ob


def place_glb_grip(name, M_rbx, coll, length):
    """a weapon GLB laid along local -Z from the grip point (M_rbx origin): longest axis -> -Z"""
    g = glb(name)
    if not g:
        return None
    me, lo, hi = g
    ext = hi - lo
    ax = int(np.argmax(ext))
    s = length / max(ext[ax], 1e-3)
    centre = (lo + hi) / 2
    # put the low end of the long axis at the origin (grip end is usually the low end), blade toward -Z
    C0 = np.eye(4); C0[:3, 3] = -centre
    C0[ax, 3] = -lo[ax] - ext[ax] * 0.12
    P = np.eye(4)
    rows = {0: [0, 1, 2], 1: [1, 0, 2], 2: [2, 1, 0]}[ax]
    P[:3, :3] = np.eye(3)[rows]  # long axis -> slot 0
    to_z = np.eye(4); to_z[:3, :3] = np.array([[0, 1, 0], [0, 0, 1], [-1, 0, 0]], float)  # slot0 -> -Z
    ob = bpy.data.objects.new(name, me)
    W = C4 @ M_rbx @ to_z @ P @ Sc(s) @ C0
    ob.matrix_world = Matrix(W.tolist())
    coll.objects.link(ob)
    return ob


# ================================================================ items (held / small props): origin = grip / base
WOOD, DARKWOOD, IRON, GOLD, PAPER, WAX = "#966c46", "#543c2c", "#46443f", "#e6b43c", "#f0e2be", "#b4282a"


_SAILART = {}


def sail_art(name):
    """32 x 32 rows of Config/SailArt.lua `Gen.<name>` (the in-game sail emblem), palette as hex strings"""
    if name in _SAILART:
        return _SAILART[name]
    import re
    src = open(os.path.join(ROOT, "src", "shared", "Config", "SailArt.lua"), encoding="utf-8").read()
    pal = [m.group(1) for m in re.finditer(r"Color3\.fromRGB\((\d+, \d+, \d+)\)", src.split("A.Palette = {")[1].split("}")[0])]
    pal = ["#%02x%02x%02x" % tuple(int(v) for v in c.split(", ")) for c in pal]
    block = src.split("Gen.%s = art({" % name)[1].split("})")[0]
    rows = re.findall(r'"([0-9a-f]{32})"', block)
    _SAILART[name] = (rows, pal)
    return rows, pal


def emblem(g, M, art, size):
    """the sail emblem centred on M's origin in its XY plane, both faces (+-Z)"""
    rows, pal = sail_art(art)
    px = size / len(rows)
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == "0":
                continue
            col = pal[int(ch, 16) - 1]
            x, y = (c - 15.5) * px, (15.5 - r) * px
            for zz in (-0.1, 0.1):
                g.add("box", M @ T(-x if zz > 0 else x, y, zz) @ Sc(px * 1.02, px * 1.02, 0.03), col)


def item_geo(kind, opt=None):
    g = Geo()
    o = opt or {}
    if kind == "lantern":
        g.box((0, -0.15, 0), (0.12, 0.3, 0.12), IRON, metal=0.6)
        g.box((0, -0.45, 0), (0.7, 0.12, 0.7), DARKWOOD)
        g.box((0, -1.05, 0), (0.55, 1.0, 0.55), "#ffd27a", em=18, rough=0.3)
        g.box((0, -1.6, 0), (0.75, 0.15, 0.75), DARKWOOD)
    elif kind == "lantern_pole":  # long pole, lantern at the top
        g.box((0, 1.6, 0), (0.18, 5.2, 0.18), DARKWOOD)
        g.merge(item_geo("lantern"), T(0, 4.2, -0.3))
    elif kind == "baton":
        g.box((0, 0, -1.1), (0.22, 0.22, 2.6), "#2a2a30")
        g.box((0, 0, 0.1), (0.3, 0.3, 0.3), GOLD, metal=0.8)
    elif kind == "club":
        g.box((0, 0, -1.2), (0.35, 0.35, 2.6), DARKWOOD)
        g.box((0, 0, -2.4), (0.55, 0.55, 0.9), "#3c2a1e")
    elif kind == "hammer":
        g.box((0, 0, -0.9), (0.18, 0.18, 1.9), WOOD)
        g.box((0, 0, -1.85), (0.9, 0.4, 0.4), IRON, metal=0.7, rough=0.4)
    elif kind == "stamp":
        g.box((0, 0, -0.4), (0.3, 0.3, 0.6), DARKWOOD)
        g.box((0, 0, -0.85), (0.6, 0.6, 0.25), WAX)
    elif kind == "bugle":
        g.box((0, 0, -0.5), (0.12, 0.12, 1.2), GOLD, metal=0.9, rough=0.3)
        g.cone((0, 0, -1.4), 0.32, 0.6, GOLD, rot=(-90, 0, 0), metal=0.9, rough=0.3)
    elif kind == "shovel":
        g.box((0, 0, -1.4), (0.16, 0.16, 3.2), WOOD)
        g.box((0, 0, -3.2), (0.8, 0.1, 1.0), IRON, metal=0.6)
    elif kind == "oar":
        g.box((0, 0, -2.5), (0.16, 0.16, 5.5), WOOD)
        g.box((0, 0, -5.2), (0.6, 0.08, 1.4), WOOD)
    elif kind == "envelope":
        g.merge(prop_geo("envelope"), Rx(90) @ Ry(90))
    elif kind == "poster":
        g.merge(prop_geo("poster", o), T(0, 0, -0.3) @ Ry(180) @ Rz(o.get("tilt", 0)))
    elif kind == "paper_ball":
        g.ball((0, 0, -0.4), 0.45, PAPER, rough=0.9)
        g.box((0.15, 0.1, -0.4), (0.5, 0.35, 0.5), "#e2d2aa", rot=(30, 20, 45))
    elif kind == "map_half":
        g.merge(prop_geo("map", {"half": o.get("half", "L")}), T(0, 0, -0.5) @ Rx(-75))
    elif kind == "book":
        g.box((0, 0, -0.4), (0.25, 1.2, 0.9), "#6a3a8a")
        g.box((0.0, 0, -0.4), (0.27, 1.05, 0.8), PAPER)
    elif kind == "coinbag":
        g.ball((0, -0.75, 0), 0.75, "#8a6a40", s=(1, 1.1, 1), rough=0.95)
        g.box((0, -0.05, 0), (0.35, 0.3, 0.35), "#6a4a2a")
    elif kind == "keyring":
        g.merge(prop_geo("keyring"), T(0, -0.4, 0))
    elif kind == "pendant":
        g.merge(prop_geo("pendant"), T(0, -0.6, 0))
    elif kind == "magnifier":
        g.box((0, 0, -0.35), (0.14, 0.14, 0.7), DARKWOOD)
        g.cyl((0, 0, -0.95), 0.36, 0.08, GOLD, rot=(90, 0, 0), metal=0.85, rough=0.3)
        g.cyl((0, 0, -0.95), 0.3, 0.1, "#cfe8ff", rot=(90, 0, 0), alpha=0.3, rough=0.05)
    elif kind == "notebook":  # the hero's translation notebook (shut, held flat)
        g.box((0, 0, -0.5), (0.95, 0.22, 1.2), "#7a4a2a", rough=0.8)
        g.box((0.03, 0, -0.5), (0.9, 0.17, 1.14), PAPER)
        g.box((-0.05, 0.12, -0.5), (0.2, 0.02, 1.2), "#c03020")  # ribbon
    elif kind == "sack":  # a loot sack over the shoulder
        g.ball((0, 0.6, 0.4), 1.05, o.get("color", "#8a7650"), s=(1, 0.85, 1.3), rough=1.0)
        if not o.get("color"):  # (silhouettes pass a colour: no book corners then)
            g.box((0.2, 1.1, -0.1), (0.4, 0.6, 0.5), "#5a3a8a", rot=(20, 10, 0))  # a book corner sticking out
            g.box((-0.3, 1.2, 0.5), (0.35, 0.55, 0.45), "#2a5a3a", rot=(-15, 0, 10))
    elif kind == "quill":
        g.box((0, 0, -0.6), (0.06, 0.06, 1.4), "#f4f4f8")
        g.box((0, 0.12, -0.9), (0.04, 0.3, 0.9), "#ffffff")
    return g


def place_item(kind, M, coll, opt=None):
    """M = hand frame (origin at the grip, -Z = forward from the fist, -Y = along the forearm)"""
    if kind in ("sword", "cutlass"):
        place_glb_grip("Wep_Sword", M @ Rx(0), coll, 3.6)
        return
    if kind == "poster_item":
        kind = "poster"
    g = item_geo(kind, opt)
    g.build("item_" + kind, M, coll)
    if kind == "poster":
        prop_text("poster", M @ T(0, 0, -0.3) @ Ry(180) @ Rz((opt or {}).get("tilt", 0)), coll, opt or {})
    if kind in ("lantern", "lantern_pole"):
        loc = (M @ (T(0, 4.2, -0.3) if kind == "lantern_pole" else np.eye(4)) @ np.array([0, -1.05, 0, 1]))[:3]
        point_light(loc, coll, "#ffbe6e", 160)


def point_light(loc_rbx, coll, color="#ffbe6e", energy=150, radius=0.3):
    L = bpy.data.lights.new("pl", "POINT")
    L.energy = energy
    L.color = rgb(color)
    L.shadow_soft_size = radius
    o = bpy.data.objects.new("pl", L)
    o.location = tuple((C3 @ np.array(loc_rbx, float)).tolist())
    coll.objects.link(o)
    return o


# ================================================================ props (front = -Z, base at y 0)
def poster_face(g, M, dark=False, style="captain", wet=False):
    """a voxel face drawn on a poster (local plane z = 0, facing -Z)"""
    sk = "#3a3a3a" if dark else "#e8b48c"
    hair = "#1a1a1a" if dark else {"captain": "#3a2418", "hero": "#4a2e1c", "red": "#a03020"}.get(style, "#3a2418")
    def b(x, y, w, h, c):
        g.add("box", M @ T(x, y, -0.03) @ Sc(w, h, 0.03), c)
    b(0, 0, 1.3, 1.3, sk)
    b(0, 0.6, 1.4, 0.35, hair)
    if not dark:
        b(-0.3, 0.05, 0.22, 0.22, "#202020"); b(0.3, 0.05, 0.22, 0.22, "#202020")
        b(0, -0.4, 0.55, 0.14, "#6a2a20")
        if style == "captain":
            b(0, 0.85, 1.9, 0.35, "#202020")  # tricorne brim
            b(0.3, 0.05, 0.5, 0.5, "#101010")  # eyepatch
        if style == "red":
            b(0, -0.55, 1.2, 0.4, "#a03020")  # beard


def prop_geo(kind, o=None):
    o = o or {}
    g = Geo()
    if kind == "poster":
        paper = "#d8ceb0" if o.get("wet") else PAPER
        g.box((0, 0, 0), (2.2, 2.9, 0.04), paper, rough=0.95 if not o.get("wet") else 0.35)
        g.box((0, 1.15, -0.03), (1.9, 0.38, 0.02), "#3a2418")  # "WANTED" band (text added separately)
        poster_face(g, T(0, 0.1, 0) @ Sc(1.15), dark=o.get("dark", False), style=o.get("face", "captain"))
        g.box((0, -1.05, -0.03), (1.6, 0.32, 0.02), "#7a2a1e")  # amount band
        if o.get("seal") == "marine":  # the Marine anchor seal stamped in the corner
            g.cyl((0.78, -0.58, -0.04), 0.32, 0.03, "#2c468c", rot=(90, 0, 0))
            g.box((0.78, -0.56, -0.06), (0.06, 0.36, 0.02), "#f4f4f0")
            g.box((0.78, -0.44, -0.06), (0.24, 0.05, 0.02), "#f4f4f0")
            g.box((0.78, -0.72, -0.06), (0.32, 0.06, 0.02), "#f4f4f0")
    elif kind == "envelope":
        g.box((0, 0.04, 0), (1.6, 0.08, 1.05), "#ece0c4", rough=0.9)
        g.wedge((0, 0.1, 0.18), (1.6, 0.04, 0.7), "#e0d2b2", rot=(0, 180, 0))
        g.cyl((0, 0.15, 0.05), 0.22, 0.08, WAX, rough=0.4)
        g.box((0, 0.2, 0.05), (0.06, 0.02, 0.26), "#7a1010")  # anchor shank
        g.box((0, 0.2, 0.13), (0.22, 0.02, 0.05), "#7a1010")
    elif kind == "map":
        half = o.get("half")
        w0, w1 = (-1.6, 1.6) if not half else ((-1.6, 0.0) if half == "L" else (0.0, 1.6))
        cx, w = (w0 + w1) / 2, (w1 - w0)
        g.box((cx, 0.02, 0), (w, 0.04, 2.3), "#e8d6a4", rough=0.95)
        # islands
        for (x, z, r) in [(-0.9, -0.5, 0.35), (-0.3, 0.55, 0.25), (0.7, -0.6, 0.3), (0.95, 0.4, 0.42), (-1.2, 0.6, 0.2)]:
            if w0 <= x <= w1:
                g.box((x, 0.05, z), (r * 2, 0.02, r * 1.4), "#9a8a5a")
                g.box((x, 0.06, z), (r * 1.2, 0.02, r * 0.8), "#6e9a5a")
        # glowing route toward the south (+Z on the map = south)
        pts = [(-0.9, -0.5), (-0.6, -0.1), (-0.1, 0.25), (0.35, 0.55), (0.9, 0.95)]
        for i in range(len(pts) - 1):
            ax_, az = pts[i]; bx_, bz = pts[i + 1]
            for k in range(4):
                t = (k + 0.5) / 4
                x, z = ax_ + (bx_ - ax_) * t, az + (bz - az) * t
                if w0 <= x <= w1:
                    g.box((x, 0.07, z), (0.1, 0.02, 0.1), "#7af0ff", em=30)
        if w0 <= 0.9 <= w1:
            g.box((0.9, 0.08, 0.95), (0.3, 0.02, 0.08), "#ff5040", em=10, rot=(0, 45, 0))
            g.box((0.9, 0.08, 0.95), (0.3, 0.02, 0.08), "#ff5040", em=10, rot=(0, -45, 0))
        if half:  # torn edge
            e = 0.0
            for k in range(9):
                z = -1.1 + k * 0.27
                g.box((e + (0.06 if half == "L" else -0.06) * (k % 2), 0.02, z), (0.14, 0.045, 0.2), "#e0cc96")
    elif kind == "pendant":
        g.cyl((0, 0, 0), 0.45, 0.12, GOLD, rot=(90, 0, 0), metal=0.9, rough=0.25)
        g.cyl((0, 0, -0.05), 0.36, 0.05, "#f4ecd0", rot=(90, 0, 0))
        g.box((0, 0.1, -0.09), (0.07, 0.5, 0.03), "#c03020", em=2)
        g.box((0, -0.1, -0.09), (0.07, 0.3, 0.03), "#303030")
        for k in range(8):
            g.box((math.sin(k * 0.5) * 0.15, 0.5 + k * 0.22, 0), (0.08, 0.16, 0.08), GOLD, metal=0.9, rough=0.3)
    elif kind == "keyring":
        for k in range(10):
            a = k / 10 * math.pi * 2
            g.box((math.cos(a) * 0.45, 0, math.sin(a) * 0.45), (0.12, 0.12, 0.3), IRON, rot=(0, -math.degrees(a), 0), metal=0.8, rough=0.35)
        for k, a in enumerate([0.3, 1.4, 2.6, 4.0]):
            x, z = math.cos(a) * 0.9, math.sin(a) * 0.9
            g.box((x, 0.03, z), (0.12, 0.06, 0.9), "#8a7a50", rot=(0, -math.degrees(a) + 90, 0), metal=0.8, rough=0.35)
            g.box((math.cos(a) * 1.3, 0.03, math.sin(a) * 1.3), (0.28, 0.06, 0.12), "#8a7a50", rot=(0, -math.degrees(a) + 90, 0), metal=0.8)
    elif kind == "marine_flag":  # our Marines: white anchor + a wave stripe on navy
        H = o.get("pole", 27)
        g.cyl((0, H / 2, 0), 0.35, H, "#e8e8e8")
        g.ball((0, H + 0.4, 0), 0.6, GOLD, metal=0.8)
        fy = o.get("flag_y", H - 4)
        if o.get("torn"):  # ragged: the fly end is ripped away in strips
            for k in range(5):
                g.box((2.4 + k * 0.1, fy - 2.2 + k * 1.1, 0), (4.8 + (k % 2) * 1.6, 0.9, 0.12), "#2c468c")
            g.box((2.2, fy + 0.6, -0.08), (0.45, 2.6, 0.04), "#ffffff")
            g.box((2.2, fy + 1.8, -0.08), (1.6, 0.4, 0.04), "#ffffff")
            g.box((2.2, fy - 0.6, -0.08), (2.6, 0.4, 0.04), "#ffffff")
            return g
        g.box((4.6, fy, 0), (9, 5.6, 0.12), "#2c468c")
        g.box((4.6, fy - 2.1, -0.08), (9, 0.7, 0.04), "#ffffff")
        g.box((4.6, fy - 1.3, -0.08), (9, 0.3, 0.04), "#6aa0ff")
        g.box((4.6, fy + 0.6, -0.08), (0.45, 2.6, 0.04), "#ffffff")
        g.box((4.6, fy + 1.8, -0.08), (1.6, 0.4, 0.04), "#ffffff")
        g.box((4.6, fy - 0.6, -0.08), (2.6, 0.4, 0.04), "#ffffff")
        g.box((3.4, fy - 0.2, -0.08), (0.4, 0.9, 0.04), "#ffffff")
        g.box((5.8, fy - 0.2, -0.08), (0.4, 0.9, 0.04), "#ffffff")
    elif kind == "skull_flag":  # the Rumhold flag: skull over two crossed keys (our own design)
        H = o.get("pole", 22)
        g.cyl((0, H / 2, 0), 0.3, H, DARKWOOD)
        fy = H - 3.5
        g.box((4.2, fy, 0), (8, 5.5, 0.12), "#141418", rough=0.9)
        g.box((4.2, fy + 0.7, -0.08), (2.4, 2.0, 0.04), "#f0ece0")
        g.box((4.2, fy - 0.45, -0.08), (1.5, 0.7, 0.04), "#f0ece0")
        g.box((3.7, fy + 0.6, -0.1), (0.6, 0.6, 0.04), "#141418")
        g.box((4.7, fy + 0.6, -0.1), (0.6, 0.6, 0.04), "#141418")
        for s in (-1, 1):
            g.box((4.2, fy - 1.6, -0.08), (4.6, 0.38, 0.04), "#e6b43c", rot=(0, 0, s * 28), em=0.5)
            g.box((4.2 + s * 2.0, fy - 1.6 - 1.05, -0.08), (0.8, 0.8, 0.04), "#e6b43c", rot=(0, 0, s * 28), em=0.5)
    elif kind == "ship":  # merchant / prison ship: bow toward -Z, deck at y = 0, length ~46
        hull = o.get("hull", "#5a4030")
        L, B = 46, 13
        for i in range(12):
            z = -L / 2 + (i + 0.5) * L / 12
            t = abs(z) / (L / 2)
            w = B * (1 - t ** 3 * 0.75)
            g.box((0, -2.2, z), (w, 4.4, L / 12 + 0.05), hull)
            g.box((0, -5.2, z), (w * 0.55, 2.2, L / 12 + 0.05), hull)
            g.box((0, -1.0, z), (w + 0.1, 0.5, L / 12 + 0.06), o.get("band", "#c8b080"))
            for s in (-1, 1):
                g.box((s * w / 2, 0.8, z), (0.4, 1.6, L / 12 + 0.05), hull)
        g.box((0, 0.05, 0), (B - 1.2, 0.2, L - 4), "#a88660")  # deck
        g.wedge((0, 1.2, -L / 2 - 2.5), (5, 3, 6), hull, rot=(0, 0, 0))
        g.beam((0, 2.5, -L / 2 - 2), (0, 5.5, -L / 2 - 11), 0.6, DARKWOOD)  # bowsprit
        g.box((0, 2.0, L / 2 - 4), (B - 2, 4, 8), hull)  # stern cabin
        g.box((0, 4.2, L / 2 - 4), (B - 1.5, 0.4, 8.5), DARKWOOD)
        for zz in (L / 2 - 6, L / 2 - 2):
            g.box((B / 2 - 1, 2.2, zz), (0.2, 1.2, 1.2), "#ffd27a", em=6)
            g.box((-B / 2 + 1, 2.2, zz), (0.2, 1.2, 1.2), "#ffd27a", em=6)
        masts = [(-9, 30), (5, 34)]
        for k, (mz, mh) in enumerate(masts):
            broken = o.get("broken_mast") and k == 1
            top = 13 if broken else mh
            g.cyl((0, top / 2, mz), 0.55, top, DARKWOOD)
            if broken:
                for j in range(5):
                    g.box((random.uniform(-0.4, 0.4), top + random.uniform(0, 1.2), mz + random.uniform(-0.4, 0.4)), (0.25, 1.6, 0.25), "#c0a070", rot=(random.uniform(-25, 25), 0, random.uniform(-25, 25)))
                # the falling top part
                g.cyl((3.0, top + 9, mz + 3.5), 0.5, 18, DARKWOOD, rot=(25, 0, -28))
                g.box((5.5, top + 12, mz + 5), (11, 0.2, 7), "#e6dcc0", rot=(25, 10, -60), rough=0.9)
                g.box((-3.5, 3.5, mz + 2), (0.2, 4, 5.5), "#e6dcc0", rot=(10, 30, -20), rough=0.9)  # torn sail flap
            else:
                for (yy, w_, h_) in [(mh * 0.45, 15, 8), (mh * 0.75, 12, 6)]:
                    g.box((0, yy + 0.8, mz), (w_ + 1, 0.4, 0.4), DARKWOOD)
                    sail = o.get("sail", "#e6dcc0" if not o.get("torn_sail") else "#d6ccb0")
                    g.box((0, yy - h_ / 2 + 0.8, mz - 0.6), (w_, h_, 0.15), sail, rot=(-8, 0, 0), rough=0.9)
                    if o.get("emblem"):
                        emblem(g, T(0, yy - h_ / 2 + 0.8, mz - 0.6) @ R3((-8, 0, 0)), o["emblem"], min(w_, h_) * 0.85)
                    if o.get("torn_sail"):
                        g.box((3, yy - h_ / 2 + 0.2, mz - 0.75), (3.5, 3.5, 0.2), "#2a2a2a", rot=(0, 0, 35))
            g.beam((0, mh * 0.85 if not broken else top, mz), (B / 2 - 0.5, 0.8, mz + 6), 0.12, "#3a3020")
            g.beam((0, mh * 0.85 if not broken else top, mz), (-B / 2 + 0.5, 0.8, mz + 6), 0.12, "#3a3020")
        if o.get("cages"):
            for cz in (-14, -3, 8):
                cx_, cw, ch, cd = 0, 8, 4.5, 6
                g.box((0, 0.25, cz), (cw, 0.3, cd), IRON, metal=0.6)
                g.box((0, ch, cz), (cw, 0.3, cd), IRON, metal=0.6)
                for bx in np.linspace(-cw / 2, cw / 2, 11):
                    for sz in (-cd / 2, cd / 2):
                        g.box((bx, ch / 2, cz + sz), (0.16, ch, 0.16), IRON, metal=0.7, rough=0.4)
                for bz in np.linspace(-cd / 2, cd / 2, 8):
                    for sx in (-cw / 2, cw / 2):
                        g.box((sx, ch / 2, cz + bz), (0.16, ch, 0.16), IRON, metal=0.7, rough=0.4)
            for k in range(30):  # chains draped over the rail
                g.box((B / 2 - 0.2, 0.6 - k * 0.25, -16 + k * 0.9), (0.3, 0.45, 0.25), IRON, rot=(k * 40, 0, 0), metal=0.7)
        if o.get("lanterns", True):
            g.box((0, 6.5, L / 2 - 1), (0.7, 1.0, 0.7), "#ffd27a", em=20)
        if o.get("flag") == "marine":  # the Marine ensign at the stern (torn = ragged, half of it gone)
            fl = prop_geo("marine_flag", {"pole": 9, "flag_y": 7})
            if o.get("flag_torn"):
                fl = prop_geo("marine_flag", {"pole": 9, "flag_y": 7, "torn": True})
            g.merge(fl, T(0, 4.4, L / 2 - 1.5) @ Ry(90) @ Sc(0.8))
    elif kind == "rowboat":
        L, B = 11, 4.2
        for i in range(8):
            z = -L / 2 + (i + 0.5) * L / 8
            t = abs(z) / (L / 2)
            w = B * (1 - t ** 2.2 * 0.8)
            g.box((0, -0.3, z), (w, 1.2, L / 8 + 0.02), o.get("color", "#6e5038"))
            for s in (-1, 1):
                g.box((s * w / 2, 0.45, z), (0.25, 0.7, L / 8 + 0.02), "#8a6a4a")
        g.box((0, 0.3, 1.5), (B - 0.8, 0.25, 1.0), "#8a6a4a")  # bench
        g.box((0, 0.3, -2.5), (B - 1.2, 0.25, 0.9), "#8a6a4a")
        if o.get("lantern"):
            g.box((0, 1.6, -L / 2 + 0.6), (0.15, 3.0, 0.15), DARKWOOD)
            g.box((0, 2.9, -L / 2 - 0.2), (0.55, 0.8, 0.55), "#ffd27a", em=20)
    elif kind == "sea_cave":  # a rock tunnel over water, open at both ends, along -Z; lamps on the walls
        Ln = o.get("length", 64)
        rnd = random.Random(7)
        for i in range(int(Ln / 4)):
            z = -i * 4
            for k in range(15):
                a = math.pi * k / 14
                r = 12 + rnd.uniform(-0.8, 1.2)
                x, y = math.cos(a) * r, math.sin(a) * r * 0.85 - 1
                c = "#3e3832" if rnd.random() > 0.3 else "#4a4038"
                g.box((x, y, z), (4.2, 4.2, 4.6), c, rot=(rnd.uniform(-8, 8), 0, math.degrees(a) + rnd.uniform(-10, 10)), rough=0.95)
            for s in (-1, 1):
                g.box((s * 13, -3, z), (6, 6, 4.4), "#38322c", rough=0.95)
            if i % 3 == 1:
                for s in (-1, 1):
                    g.box((s * 9.6, 5.5, z), (0.2, 1.6, 0.2), IRON)
                    g.box((s * 9.6, 4.5, z), (0.55, 0.8, 0.55), "#ffc060", em=25)
    elif kind == "board":  # bounty board: plank wall on posts with posters
        W_, H_ = o.get("w", 14), o.get("h", 8)
        for s in (-1, 1):
            g.box((s * (W_ / 2 + 0.3), H_ / 2 + 1, 0.1), (0.6, H_ + 2, 0.6), DARKWOOD)
        for k in range(int(H_)):
            g.box((0, 1.5 + k + 0.5, 0.15), (W_, 0.95, 0.3), WOOD if k % 2 else "#8a6040", rough=0.9)
        g.box((0, H_ + 2.0, 0.1), (W_ + 2, 0.5, 1.2), DARKWOOD)
    elif kind == "table":
        W_, D_ = o.get("w", 5), o.get("d", 3)
        g.box((0, 2.6, 0), (W_, 0.3, D_), WOOD, rough=0.7)
        for sx in (-1, 1):
            for sz in (-1, 1):
                g.box((sx * (W_ / 2 - 0.3), 1.25, sz * (D_ / 2 - 0.3)), (0.35, 2.5, 0.35), DARKWOOD)
    elif kind == "stool":
        g.cyl((0, 1.5, 0), 0.8, 0.25, WOOD)
        for k in range(3):
            a = k * 2.1
            g.box((math.cos(a) * 0.5, 0.7, math.sin(a) * 0.5), (0.2, 1.4, 0.2), DARKWOOD)
    elif kind == "coins":  # stacks + loose coins on a surface
        rnd = random.Random(o.get("seed", 3))
        for k in range(o.get("stacks", 5)):
            x, z = rnd.uniform(-1, 1), rnd.uniform(-0.6, 0.6)
            for j in range(rnd.randint(2, 7)):
                g.cyl((x, 0.06 + j * 0.12, z), 0.22, 0.11, GOLD, metal=0.9, rough=0.3)
    elif kind == "coins_flying":
        rnd = random.Random(o.get("seed", 5))
        for k in range(o.get("n", 18)):
            x, y, z = rnd.uniform(-1.6, 1.6), rnd.uniform(0.2, 2.0), rnd.uniform(-1.0, 1.0)
            g.cyl((x, y, z), 0.22, 0.08, GOLD, rot=(rnd.uniform(0, 90), rnd.uniform(0, 90), 0), metal=0.9, rough=0.3)
    elif kind == "coinbag":
        g.merge(item_geo("coinbag"), T(0, 1.5, 0))
    elif kind == "desk_items":  # envelope + wax + candle + ink pot on a desk top (y 0)
        g.merge(prop_geo("envelope"), T(0, 0, 0))
        g.cyl((1.8, 0.4, -0.5), 0.25, 0.8, "#f0e8d0")
        g.box((1.8, 1.0, -0.5), (0.12, 0.35, 0.12), "#ffd070", em=40)
        g.cyl((-1.6, 0.25, -0.4), 0.3, 0.5, "#202430", rough=0.2)
        g.box((-1.6, 0.9, -0.3), (0.05, 1.2, 0.05), "#f4f4f8", rot=(20, 0, 10))
        g.cyl((-0.9, 0.12, 0.7), 0.2, 0.25, WAX)  # wax stick
    elif kind == "candle":
        g.cyl((0, 0.45, 0), 0.22, 0.9, "#f0e8d0")
        if not o.get("out"):
            g.box((0, 1.05, 0), (0.12, 0.3, 0.12), "#ffd070", em=45)
        else:
            for k in range(7):
                g.box((math.sin(k * 0.9) * 0.15 * k / 3, 1.0 + k * 0.3, 0), (0.08 + k * 0.02, 0.3, 0.05), "#b8b8c0", alpha=0.35 - k * 0.03)
    elif kind == "post":
        g.box((0, 3, 0), (1.0, 6, 1.0), "#5a4434", rough=0.9)
        g.box((0, 6.1, 0), (1.2, 0.3, 1.2), "#4a3428")
    elif kind == "ladder":
        Hh = o.get("h", 8)
        for s in (-1, 1):
            g.box((s * 0.8, Hh / 2, 0), (0.25, Hh, 0.25), WOOD)
        for k in range(int(Hh / 0.9)):
            g.box((0, 0.5 + k * 0.9, 0), (1.6, 0.18, 0.18), WOOD)
    elif kind == "rock":
        rnd = random.Random(o.get("seed", 11))
        S_ = o.get("size", 6)
        for k in range(7):
            g.box((rnd.uniform(-1, 1) * S_ * 0.25, S_ * 0.3 + rnd.uniform(-0.2, 0.2) * S_, rnd.uniform(-1, 1) * S_ * 0.25),
                  (S_ * rnd.uniform(0.5, 0.8), S_ * rnd.uniform(0.45, 0.7), S_ * rnd.uniform(0.5, 0.8)),
                  o.get("color", "#5a5650"), rot=(rnd.uniform(-15, 15), rnd.uniform(0, 90), rnd.uniform(-15, 15)), rough=0.95)
    elif kind == "debris":  # planks, a barrel, a crate on the sand
        rnd = random.Random(o.get("seed", 2))
        for k in range(o.get("n", 6)):
            g.box((rnd.uniform(-5, 5), 0.2, rnd.uniform(-5, 5)), (0.9, 0.3, rnd.uniform(3, 6)), "#8a6a4a", rot=(0, rnd.uniform(0, 180), rnd.uniform(-8, 8)))
        g.cyl((3, 0.9, -3), 0.9, 2.0, "#7a5638", rot=(90, 30, 0))
        g.box((-4, 0.8, 3), (1.6, 1.6, 1.6), "#9a7a52", rot=(10, 30, 5))
    elif kind == "papers":  # loose sheets in the air
        rnd = random.Random(o.get("seed", 9))
        for k in range(o.get("n", 10)):
            g.box((rnd.uniform(-3, 3), rnd.uniform(0.5, 5), rnd.uniform(-3, 3)), (0.9, 0.03, 1.2), PAPER, rot=(rnd.uniform(-70, 70), rnd.uniform(0, 180), rnd.uniform(-70, 70)), rough=0.95)
    elif kind == "shards":
        rnd = random.Random(o.get("seed", 4))
        for k in range(o.get("n", 26)):
            g.box((rnd.uniform(-2.5, 2.5), rnd.uniform(0, 4), rnd.uniform(-3, 0.5)), (rnd.uniform(0.2, 0.7), rnd.uniform(0.2, 0.9), 0.04), "#bfe6ff", rot=(rnd.uniform(0, 180), rnd.uniform(0, 180), 0), alpha=0.5, rough=0.05)
    elif kind == "dust":
        rnd = random.Random(o.get("seed", 6))
        for k in range(o.get("n", 40)):
            s = rnd.uniform(0.08, 0.25)
            g.box((rnd.uniform(-4, 4), rnd.uniform(0, 5), rnd.uniform(-4, 4)), (s, s, s), o.get("color", "#d8c8a0"), rot=(rnd.uniform(0, 90), rnd.uniform(0, 90), 0), em=o.get("em", 0.4))
    elif kind == "bubbles":
        rnd = random.Random(o.get("seed", 8))
        for k in range(o.get("n", 40)):
            g.ball((rnd.uniform(-3, 3), rnd.uniform(0, 10), rnd.uniform(-3, 3)), rnd.uniform(0.06, 0.3), "#e8fbff", alpha=0.4, rough=0.05)
    elif kind == "splash":
        rnd = random.Random(o.get("seed", 12))
        for k in range(o.get("n", 60)):
            a = rnd.uniform(0, math.pi * 2); r = rnd.uniform(0, o.get("r", 4)); h = rnd.uniform(0, o.get("h", 6)) * (1 - r / 6)
            s = rnd.uniform(0.2, 0.7)
            g.box((math.cos(a) * r, h, math.sin(a) * r), (s, s, s), "#e8f6ff", rot=(rnd.uniform(0, 90), rnd.uniform(0, 90), 0), em=0.3, rough=0.2)
    elif kind == "chain_wall":  # shackles + chain from a wall ring (local: ring at origin, chain hangs to -Y then +Z)
        for k in range(o.get("n", 8)):
            g.box((0, -k * 0.35, k * 0.12), (0.18, 0.4, 0.3), IRON, rot=(k * 50, 0, 0), metal=0.7)
    elif kind == "shack_lights":  # distant Rumhold stand-in: shacks on stilts with lit windows + lanterns
        rnd = random.Random(o.get("seed", 21))
        for k in range(o.get("n", 14)):
            x, z = rnd.uniform(-40, 40), rnd.uniform(-18, 18)
            y = rnd.uniform(0, 14) + (z + 18) * 0.4
            w, h, d = rnd.uniform(5, 9), rnd.uniform(4, 7), rnd.uniform(5, 8)
            g.box((x, y + h / 2, z), (w, h, d), "#3a2e28", rough=0.9)
            g.wedge((x, y + h + 1.2, z), (w + 1, 2.4, d + 1), "#2a2220")
            for s in (-1, 1):
                g.box((x + s * w / 2, y / 2 - 1, z), (0.5, y + 2, 0.5), "#2a2220")
            for j in range(rnd.randint(1, 3)):
                g.box((x + rnd.uniform(-w / 3, w / 3), y + h * 0.55, z - d / 2 - 0.05), (1.1, 1.3, 0.1), "#ffb050", em=25)
        for k in range(o.get("lamps", 10)):
            g.ball((rnd.uniform(-45, 45), rnd.uniform(2, 20), rnd.uniform(-20, 20)), 0.6, "#ff9040", em=40)
    elif kind == "cell":  # prison cell: floor, three walls, bars at the front (-Z) with a door; corridor outside
        W_, D_, H_ = 10, 9, 8
        g.box((0, -0.25, -3), (W_ + 10, 0.5, D_ + 12), "#4a3a2c", rough=0.95)  # deck planks (cell + corridor)
        for k in range(int(D_ + 12)):
            g.box((0, 0.01, D_ / 2 - k), (W_ + 10, 0.02, 0.06), "#2a2018")
        g.box((0, H_ / 2, D_ / 2), (W_, H_, 0.6), "#5a4636", rough=0.9)
        for s in (-1, 1):
            g.box((s * W_ / 2, H_ / 2, 0), (0.6, H_, D_), "#56422f", rough=0.9)
        g.box((0, H_, -3), (W_ + 10, 0.5, D_ + 12), "#3a2c22")
        for k in range(5):  # ceiling beams
            g.box((0, H_ - 0.4, D_ / 2 - k * 4), (W_ + 10, 0.6, 0.6), "#2e241c")
        for k in range(7):  # hull ribs in the corridor wall
            g.box((-W_ / 2 - 5, H_ / 2, D_ / 2 - k * 3), (0.6, H_, 0.6), "#2e241c")
        g.box((0, H_ / 2, -D_ / 2 - 8.5), (W_ + 10, H_, 0.6), "#4a3828")  # far corridor wall
        door = o.get("door", "closed")
        for bx in np.linspace(-W_ / 2, W_ / 2, 15):
            in_door = -1.6 < bx < 1.6
            if in_door and door == "open":
                continue
            g.box((bx, H_ / 2, -D_ / 2), (0.22, H_, 0.22), IRON, metal=0.7, rough=0.4)
        g.box((0, H_ - 0.6, -D_ / 2), (W_, 0.3, 0.3), IRON, metal=0.7)
        if door == "open":  # the bottom rail is broken where the door was
            for s in (-1, 1):
                g.box((s * (W_ / 4 + 0.9), 0.6, -D_ / 2), (W_ / 2 - 1.8, 0.3, 0.3), IRON, metal=0.7)
        else:
            g.box((0, 0.6, -D_ / 2), (W_, 0.3, 0.3), IRON, metal=0.7)
        if door == "open":  # the door lies on the floor, off its hinges
            for bx in np.linspace(-1.4, 1.4, 4):
                g.box((bx + 0.5, 0.2, -D_ / 2 - 3.5), (0.22, 0.22, H_ - 1.5), IRON, rot=(0, 15, 0), metal=0.7)
            g.box((0.5, 0.2, -D_ / 2 - 3.5), (3.2, 0.25, 0.3), IRON, rot=(0, 15, 0))
        g.box((W_ / 2 - 1.2, 0.5, D_ / 2 - 1.5), (2.5, 1.0, 4), "#8a7a5a", rough=1.0)  # straw bed
        g.cyl((-W_ / 2 + 1.2, 0.6, D_ / 2 - 1.2), 0.6, 1.2, "#6a5a48")  # bucket
    elif kind == "library_room":  # tall shelves, a desk, a window on the right wall
        W_, D_, H_ = 22, 16, 13
        g.box((0, -0.25, 0), (W_, 0.5, D_), "#6a4a34", rough=0.8)
        for k in range(int(W_ / 2)):
            g.box((-W_ / 2 + 1 + k * 2, 0.01, 0), (0.05, 0.02, D_), "#4a3424")
        g.box((0, H_ / 2, D_ / 2), (W_, H_, 0.6), "#d8c8a8")
        g.box((-W_ / 2, H_ / 2, 0), (0.6, H_, D_), "#d0c0a0")
        # right wall with a real hole for the window (wz, wy), so night light and the shadow outside show through
        wz, wy, hw, hh = o.get("win_z", -1), 5, 2.3, 2.8
        g.box((W_ / 2, (wy - hh) / 2, 0), (0.6, wy - hh, D_), "#d0c0a0")
        g.box((W_ / 2, (wy + hh + H_) / 2, 0), (0.6, H_ - wy - hh, D_), "#d0c0a0")
        g.box((W_ / 2, wy, (-D_ / 2 + wz - hw) / 2), (0.6, 2 * hh, wz - hw + D_ / 2), "#d0c0a0")
        g.box((W_ / 2, wy, (D_ / 2 + wz + hw) / 2), (0.6, 2 * hh, D_ / 2 - wz - hw), "#d0c0a0")
        rnd = random.Random(31)
        book_cols = ["#7a2a2a", "#2a4a7a", "#3a6a3a", "#6a3a7a", "#8a6a2a", "#2a5a5a", "#5a3020", "#9a8a6a"]
        def shelf(x0, x1, z, face):
            g.box(((x0 + x1) / 2, H_ / 2 - 0.5, z), (x1 - x0, H_ - 1, 1.4), "#4a3020")
            for row in range(6):
                y = 0.6 + row * 1.9
                g.box(((x0 + x1) / 2, y, z - face * 0.1), (x1 - x0 - 0.2, 0.15, 1.3), "#5a3a26")
                x = x0 + 0.3
                while x < x1 - 0.5:
                    w = rnd.uniform(0.25, 0.5); h = rnd.uniform(1.0, 1.6)
                    g.box((x + w / 2, y + h / 2 + 0.08, z - face * 0.2), (w * 0.92, h, 1.0), rnd.choice(book_cols), rot=(0, 0, rnd.choice([0, 0, 0, 6, -8])))
                    x += w
        if o.get("empty"):  # raided: bare shelves, a few dropped books
            rnd = random.Random(77)
            for k in range(7):
                g.box((rnd.uniform(-8, 8), 0.12, rnd.uniform(-5, 5)), (0.9, 0.22, 1.2), rnd.choice(book_cols), rot=(0, rnd.uniform(0, 180), 0))
            _real = g.box
            g.box = lambda c, s_, col, rot=(0, 0, 0), **kw: _real(c, s_, col, rot, **kw) if col in ("#4a3020", "#5a3a26") else None
        shelf(-W_ / 2 + 0.5, W_ / 2 - 0.5, D_ / 2 - 1, 1)
        for zz in (-4, 2):
            g.box((-W_ / 2 + 1.1, H_ / 2 - 0.5, zz), (1.4, H_ - 1, 5.5), "#4a3020")
            for row in range(6):
                y = 0.6 + row * 1.9
                for j in range(12):
                    w = 0.42
                    g.box((-W_ / 2 + 1.5, y + 0.7, zz - 2.5 + j * w), (0.9, rnd.uniform(1.0, 1.5), w * 0.9), rnd.choice(book_cols))
        if o.get("empty"):
            g.box = _real
        # window in the right wall (the robber comes through it)
        for k in (-1, 1):  # frame around the hole
            g.box((W_ / 2, wy + k * (hh + 0.15), wz), (0.8, 0.3, 2 * hw + 0.6), "#3a2a1e")
            g.box((W_ / 2, wy, wz + k * (hw + 0.15)), (0.8, 2 * hh, 0.3), "#3a2a1e")
        if o.get("window") != "broken":
            g.box((W_ / 2 - 0.1, wy, wz), (0.2, 5.6, 4.6), "#9ad0ff", alpha=0.25, rough=0.05)
        for k in (-1, 1):
            g.box((W_ / 2 - 0.2, wy, wz + k * 1.15), (0.25, 5.6, 0.2), "#3a2a1e") if o.get("window") != "broken" else None
        g.box((W_ / 2 - 0.2, wy, wz), (0.25, 0.2, 4.6), "#3a2a1e") if o.get("window") != "broken" else None
    elif kind == "wave":  # a breaking wave crest: a curling wall of water with foam, along X, curling toward -Z
        Ln = o.get("length", 40)
        for i in range(int(Ln / 2)):
            x = -Ln / 2 + i * 2
            for k in range(9):
                a = k / 8 * math.pi * 0.95
                r = 7
                y, z = math.sin(a) * r * 1.3, -math.cos(a) * r + r
                col = "#1a5a6a" if k < 6 else "#d8f0f4"
                g.box((x, y, z - r), (2.2, 2.6, 2.6), col, rot=(-math.degrees(a), 0, 0), rough=0.15, em=0.15 if k >= 6 else 0)
    elif kind == "rubbing":  # a stone rubbing: grey paper full of ancient glyphs (one glows when "glow")
        g.box((0, 0.02, 0), (3.0, 0.03, 2.1), "#b8b4a8", rough=1.0)
        rnd = random.Random(o.get("seed", 5))
        for r_ in range(6):
            for c_ in range(8):
                x, z = -1.2 + c_ * 0.34, -0.8 + r_ * 0.32
                glow = o.get("glow") and (r_, c_) == (2, 5)
                for k in range(3):
                    g.box((x + rnd.uniform(-0.06, 0.06), 0.045, z + rnd.uniform(-0.06, 0.06)),
                          (rnd.choice([0.05, 0.18]), 0.01, rnd.choice([0.05, 0.18])), "#7af0ff" if glow else "#2a2824",
                          em=25 if glow else 0)
    elif kind == "notebook_open":
        g.box((0, 0.03, 0), (1.9, 0.06, 1.3), "#7a4a2a")
        for s_ in (-1, 1):
            g.box((s_ * 0.47, 0.08, 0), (0.88, 0.04, 1.22), PAPER, rot=(0, 0, -s_ * 4))
            for k in range(7):
                g.box((s_ * 0.47, 0.11, -0.45 + k * 0.15), (0.7, 0.01, 0.03), "#3a3a5a")
    elif kind == "wall_chart":  # a sea chart pinned on a wall (faces -Z): islands + a glowing line south of Daybreak
        g.box((0, 0, 0), (6, 4, 0.06), "#e8d6a4", rough=0.95)
        g.box((0, 0, 0.04), (6.3, 4.3, 0.04), "#4a3020")
        for (x, y, r) in [(-1.8, 1.0, 0.5), (0.4, 0.8, 0.35), (1.6, 1.3, 0.3), (-0.4, -0.2, 0.6), (2.0, -1.0, 0.4)]:
            g.box((x, y, -0.05), (r * 2, r * 1.4, 0.02), "#6e9a5a")
        if o.get("glow"):
            for k in range(14):
                t = k / 13
                g.box((-0.4 + t * 0.2, -0.2 - t * 1.5, -0.07), (0.12, 0.12, 0.02), "#7af0ff", em=30)
            g.box((-0.2, -1.75, -0.08), (0.4, 0.1, 0.02), "#ff5040", em=10, rot=(0, 0, 45))
            g.box((-0.2, -1.75, -0.08), (0.4, 0.1, 0.02), "#ff5040", em=10, rot=(0, 0, -45))
    elif kind == "moon":  # a huge pale disc (faces -Z) for the silhouette shot
        g.cyl((0, 0, 0), o.get("r", 30), 0.5, "#fff4d8", rot=(90, 0, 0), em=o.get("em", 6))
        for (x, y, r) in [(-8, 6, 5), (9, -4, 4), (2, -12, 3)]:
            g.cyl((x, y, -0.3), r, 0.2, "#e8dcc0", rot=(90, 0, 0), em=o.get("em", 6) * 0.75)
    elif kind == "chest":  # a tablet chest (iron-bound)
        g.box((0, 0.6, 0), (2.2, 1.2, 1.3), "#5a3c28")
        g.box((0, 1.25, 0), (2.25, 0.2, 1.35), IRON, metal=0.6)
        for x in (-0.8, 0.8):
            g.box((x, 0.6, 0), (0.15, 1.25, 1.35), IRON, metal=0.6)
    elif kind == "book_flat":
        g.box((0, 0.13, 0), (1.5, 0.26, 2.0), o.get("color", "#6a3a8a"))
        g.box((0.04, 0.13, 0), (1.45, 0.2, 1.9), PAPER)
        g.box((0, 0.265, 0), (1.5, 0.02, 2.0), o.get("color", "#6a3a8a"))
    elif kind == "block":
        s_ = o.get("size", [2, 1, 2])
        g.box((0, s_[1] / 2, 0), s_, o.get("color", WOOD), rough=0.9, em=o.get("em", 0))
    elif kind == "facade_door":  # a door + steps to run out of (exterior)
        g.box((0, 4, 0), (5, 8, 0.6), "#3a2a1e")
        g.box((0, 3.5, -0.2), (3.4, 7, 0.4), "#ffcc80", em=3)
    return g


def prop_text(kind, M, coll, o):
    """text that goes with a prop"""
    if kind == "poster":
        text("WANTED", M @ T(0, 1.15, -0.06), 0.36, "#f0e2be", coll)
        text(o.get("amount", "1,000"), M @ T(0, -1.05, -0.06), 0.3, "#f0e2be", coll)
    if kind == "book_flat" and o.get("stamp"):
        text(o["stamp"], M @ T(0, 0.28, 0) @ Ry(o.get("stamp_rot", 0)) @ Rx(90), 0.34, "#c81e1e", coll)


# ================================================================ voxel people
def skin(c):
    return c or "#e8b48c"


DEFAULT_LOOK = {"skin": "#e8b48c", "shirt": "#e8e0cc", "pants": "#34405e", "shoes": "#5a3c28", "hair": "#3a2418"}

POSES = {
    # torso: [lean fwd, roll, twist]; head: [pitch down, yaw, roll]; arms: [fwd, side, elbow]; legs: [fwd, side, knee]
    "stand": {},
    "idle": {"armL": [5, 6, 10], "armR": [5, 6, 10]},
    "walk": {"armL": [-25, 5, 15], "armR": [25, 5, 20], "legL": [25, 0, 10], "legR": [-20, 0, 25]},
    "run": {"torso": [15, 0, 0], "armL": [-55, 8, 80], "armR": [60, 8, 90], "legL": [55, 0, 40], "legR": [-35, 0, 70], "lift": 0.5},
    "grip_rail": {"torso": [20, 0, 0], "head": [-10, 0, 0], "armL": [70, 12, 30], "armR": [70, -12, 30], "legL": [-10, 6, 20], "legR": [25, 6, 30]},
    "fall": {"root": [-35, 0, 25], "torso": [-15, 0, 10], "head": [-25, 0, 0], "armL": [150, 40, 30], "armR": [120, 60, 10], "legL": [40, 15, 50], "legR": [-15, 10, 20]},
    "sink": {"root": [20, 0, 0], "torso": [-10, 0, 0], "head": [-35, 0, 0], "armL": [150, 25, 10], "armR": [95, -5, 5], "legL": [10, 4, 20], "legR": [-10, 4, 30]},
    "prone": {"root": [90, 0, 0], "rootpos": [0, -1.85, 0], "head": [-15, 35, 0], "armL": [160, 15, 20], "armR": [30, 25, 10], "legL": [0, 6, 0], "legR": [5, 10, 15]},
    "lean_look": {"torso": [35, 0, 0], "head": [25, 0, 0], "armL": [20, 5, 20], "armR": [30, 10, 40], "legL": [10, 0, 15], "legR": [-5, 0, 10]},
    "offer_hand": {"torso": [45, 0, 0], "head": [10, 0, 0], "armR": [80, -10, 10], "armL": [15, 10, 30], "legL": [15, 0, 30], "legR": [-10, 0, 20]},
    "bugle": {"head": [-10, 0, 0], "armR": [100, -25, 125], "armL": [10, 5, 10]},
    "swim_reach": {"root": [70, 0, 0], "head": [-20, 0, 0], "armR": [95, -5, 5], "armL": [160, 30, 20], "legL": [-10, 6, 25], "legR": [10, 6, 40]},
    "salute": {"armR": [110, 55, 135], "armL": [0, 3, 0]},
    "attention": {"armL": [0, 2, 0], "armR": [0, 2, 0]},
    "drill_strike": {"torso": [10, 0, -15], "armR": [150, 10, 20], "armL": [10, 10, 10], "legL": [15, 8, 10], "legR": [-15, 8, 10]},
    "drill_late": {"torso": [-5, 0, 10], "head": [0, -25, 0], "armR": [80, 30, 60], "armL": [5, 10, 10], "legL": [5, 4, 5], "legR": [-5, 4, 5]},
    "inspect": {"torso": [12, 0, 0], "head": [5, 0, 0], "armL": [-30, 10, 90], "armR": [-30, 10, 90]},
    "stamp": {"torso": [25, 0, 0], "head": [30, 0, 0], "armR": [70, 0, 50], "armL": [40, 10, 60]},
    "give": {"torso": [8, 0, 0], "armR": [80, 0, 10], "armL": [10, 5, 10]},
    "receive": {"torso": [5, 0, 0], "armR": [70, 0, 25], "armL": [65, 0, 30], "head": [15, 0, 0]},
    "surprised": {"torso": [-8, 0, 0], "head": [-25, 0, 0], "armR": [120, 20, 40], "armL": [60, 20, 70], "legL": [-10, 0, 5]},
    "facepalm": {"torso": [15, 0, 0], "head": [25, 0, 10], "armR": [130, 5, 150], "armL": [-10, 5, 70]},
    "leap": {"root": [-20, 0, 0], "torso": [25, 0, 0], "head": [-30, 0, 0], "armR": [170, 10, 5], "armL": [60, 25, 30], "legL": [70, 0, 90], "legR": [-50, 0, 40], "lift": 3.0},
    "row": {"torso": [20, 0, 0], "armL": [80, 15, 30], "armR": [80, -15, 30], "legL": [80, 0, 90], "legR": [80, 0, 90], "lift": -1.6},
    "sit": {"armL": [30, 5, 60], "armR": [30, 5, 60], "legL": [90, 3, 90], "legR": [90, 3, 90], "lift": -0.9},
    "sit_slump": {"torso": [35, 0, 0], "head": [35, 0, 0], "armL": [55, -12, 70], "armR": [55, 12, 70], "legL": [90, 6, 100], "legR": [90, 6, 100], "lift": -2.2},
    "count_coins": {"torso": [25, 0, 0], "head": [25, 0, 0], "armL": [55, 0, 60], "armR": [60, -5, 40], "legL": [90, 5, 90], "legR": [90, 5, 90], "lift": -0.9},
    "grin": {"torso": [15, 0, 0], "head": [-5, 0, 0], "armL": [60, 15, 80], "armR": [55, 5, 90], "legL": [90, 5, 90], "legR": [90, 5, 90], "lift": -0.9},
    "hammer": {"torso": [5, 0, -10], "armR": [160, 15, 60], "armL": [85, -5, 10]},
    "pull_poster": {"torso": [-5, 0, 15], "armR": [75, 0, 5], "armL": [20, 10, 30], "legL": [-15, 0, 10], "legR": [20, 0, 10]},
    "walk_away": {"armL": [30, 5, 60], "armR": [-20, 5, 15], "legL": [-20, 0, 25], "legR": [20, 0, 10]},
    "haggle": {"torso": [10, 0, 0], "armR": [70, 20, 60], "armL": [40, 20, 80]},
    "point": {"armR": [90, -10, 0], "armL": [5, 5, 10]},
    "arms_crossed": {"armL": [50, -25, 120], "armR": [50, -25, 120]},
    "hooded_lean": {"torso": [20, 0, 0], "head": [20, 0, 0], "armL": [30, 0, 60], "armR": [30, 0, 60]},
    "patrol": {"armR": [60, 10, 40], "armL": [-15, 5, 20], "legL": [20, 0, 10], "legR": [-15, 0, 20]},
    "thrown": {"root": [0, 0, 28], "torso": [-10, 0, 0], "head": [-15, 20, 0], "armL": [110, 50, 20], "armR": [100, 60, 30], "legL": [20, 20, 30], "legR": [-15, 10, 10]},
    "knocked_out": {"root": [-90, 0, 0], "rootpos": [0, -1.85, 0], "head": [0, 40, 0], "armL": [150, 35, 20], "armR": [20, 40, 30], "legL": [10, 15, 30], "legR": [-5, 5, 10]},
    "reach_floor": {"torso": [50, 0, 0], "head": [20, 0, 0], "armR": [70, 0, 10], "armL": [40, 10, 40], "legL": [60, 8, 100], "legR": [10, 8, 60], "lift": -0.8},
    "climb": {"torso": [10, 0, 0], "head": [-30, 0, 0], "armL": [170, 10, 20], "armR": [130, 10, 40], "legL": [50, 0, 70], "legR": [0, 0, 10]},
    "look_out": {"torso": [-3, 0, 0], "head": [-5, 0, 0], "armL": [10, 25, 20], "armR": [45, 30, 40], "legL": [20, 6, 10], "legR": [-10, 6, 10]},
    "lantern_wave": {"armR": [170, 25, 5], "armL": [130, -30, 70], "head": [-15, 0, 0], "torso": [-5, 0, 10]},
    "tear": {"torso": [10, 0, 0], "head": [25, 0, 0], "armL": [70, -15, 50], "armR": [70, 25, 50]},
    "throw": {"torso": [5, 0, -30], "head": [-10, -10, 0], "armR": [140, -10, 0], "armL": [40, 35, 20], "legL": [25, 5, 10], "legR": [-25, 5, 30]},
    "sheepish": {"head": [5, 15, 12], "armR": [150, 25, 140], "armL": [10, 5, 20]},
    "unroll_map": {"torso": [25, 0, 0], "head": [35, 0, 0], "armL": [60, 25, 30], "armR": [60, 25, 30]},
    "hands_on_map": {"torso": [35, 0, 0], "head": [30, 0, 0], "armL": [50, 25, 40], "armR": [50, 25, 40]},
    "leap_window": {"root": [-15, 0, -10], "torso": [30, 0, 0], "armR": [100, 30, 10], "armL": [160, 20, 10], "legL": [80, 0, 100], "legR": [-60, 0, 50], "lift": 3.0},
    "grab_back": {"torso": [-15, 0, 0], "head": [-10, 0, 0], "armL": [90, 15, 10], "armR": [110, -10, 5], "legL": [30, 0, 20], "legR": [-20, 0, 40]},
    "hand_over": {"torso": [10, 0, 0], "head": [10, 0, 0], "armR": [70, 0, 25], "armL": [15, 5, 30]},
    "punch": {"torso": [10, 0, -25], "head": [-5, 0, 0], "armR": [90, -5, 0], "armL": [40, 20, 95], "legL": [35, 5, 15], "legR": [-25, 5, 20]},
    "reel": {"root": [-22, 0, -8], "torso": [-20, 0, 0], "head": [-35, 15, 0], "armL": [120, 50, 20], "armR": [85, 60, 40], "legL": [30, 10, 15], "legR": [-20, 10, 35]},
    "kneel_offer": {"torso": [15, 0, 0], "head": [12, 0, 0], "armR": [72, 0, 15], "armL": [60, -5, 30], "legL": [88, 3, 88], "legR": [-5, 3, 95], "lift": -1.15},
    "point_down": {"torso": [30, 0, 0], "head": [30, 0, 0], "armR": [55, -10, 0], "armL": [10, 10, 30]},
    "shield": {"torso": [-5, 0, 0], "head": [-5, 0, 0], "armL": [80, 70, 10], "armR": [80, 70, 10], "legL": [10, 12, 5], "legR": [-5, 12, 5]},
    "carry_sack": {"torso": [22, 0, 0], "head": [5, 0, 0], "armR": [150, 15, 125], "armL": [-40, 8, 60], "legL": [50, 0, 40], "legR": [-35, 0, 70], "lift": 0.4},
    "magnify": {"torso": [35, 0, 0], "head": [35, 0, 0], "armR": [55, 10, 45], "armL": [45, 25, 60]},
    "sweep": {"torso": [35, 0, 0], "head": [10, 0, 0], "armL": [75, 15, 15], "armR": [70, -15, 20], "legL": [20, 0, 20], "legR": [-10, 0, 10]},
    "listen": {"head": [5, 10, 6], "armL": [10, 5, 20], "armR": [10, 5, 20]},
}


def look_for(cast_entry):
    L = dict(DEFAULT_LOOK)
    L.update(cast_entry or {})
    return L


def person(look, pose_name, M_root, coll, hold=None, extra_pose=None):
    """a blocky voxel character (~5.9 studs), feet at the origin of M_root, facing -Z"""
    P = {k: (list(v) if isinstance(v, list) else v) for k, v in POSES.get(pose_name, {}).items()}
    for k, v in (extra_pose or {}).items():
        P[k] = v
    g = Geo()
    sk, shirt, pants, shoes, hair = look["skin"], look["shirt"], look["pants"], look["shoes"], look["hair"]
    big = look.get("build", 1.0)
    root = P.get("root", [0, 0, 0])
    rp = P.get("rootpos", [0, 0, 0])
    lift = P.get("lift", 0.0)
    # pivot: the hips. M_hip = root frame at the hips
    M0 = M_root @ T(rp[0], rp[1] + lift, rp[2]) @ T(0, 2.4, 0) @ Rx(-root[0]) @ Ry(root[1]) @ Rz(root[2])
    # legs
    for side, key in ((-1, "legL"), (1, "legR")):
        f, sd, kn = P.get(key, [0, 0, 0])
        Mh = M0 @ T(side * 0.52, 0, 0) @ Rz(side * sd) @ Rx(f)
        g.add("box", Mh @ T(0, -0.62, 0) @ Sc(0.95, 1.3, 0.95), pants)
        Mk = Mh @ T(0, -1.2, 0) @ Rx(-kn)
        g.add("box", Mk @ T(0, -0.55, 0) @ Sc(0.92, 1.15, 0.92), look.get("legs_low", pants))
        g.add("box", Mk @ T(0, -1.05, -0.12) @ Sc(1.0, 0.4, 1.2), shoes)
        if look.get("boots"):
            g.add("box", Mk @ T(0, -0.65, 0) @ Sc(1.02, 0.75, 1.02), shoes)
        if look.get("shackles"):
            g.add("box", Mk @ T(0, -0.85, 0) @ Sc(1.12, 0.25, 1.12), IRON, metal=0.7)
    # torso
    tl, tr, tt = P.get("torso", [0, 0, 0])
    Mt = M0 @ Ry(tt) @ Rz(tr) @ Rx(-tl)
    g.add("box", Mt @ T(0, 0.2, 0) @ Sc(2.0 * big, 0.5, 1.05 * big), look.get("belt", "#3a2a1e"))
    g.add("box", Mt @ T(0, 1.15, 0) @ Sc(2.0 * big, 1.75, 1.0 * big), shirt)
    if look.get("coat"):
        g.add("box", Mt @ T(0, 1.05, 0) @ Sc(2.12 * big, 1.95, 1.1 * big), look["coat"])
        g.add("box", Mt @ T(0, 1.1, -0.56 * big) @ Sc(0.6, 1.7, 0.05), shirt)
        g.add("box", Mt @ T(0, -0.55, 0.05) @ Sc(2.1 * big, 1.3, 1.0 * big), look["coat"])  # coat tails
    if look.get("robe"):
        g.add("box", Mt @ T(0, 0.9, 0) @ Sc(2.15 * big, 2.2, 1.15 * big), look["robe"])
        g.add("box", M0 @ T(0, -1.2, 0) @ Sc(2.3 * big, 2.4, 1.3 * big), look["robe"])
    if look.get("stripes"):
        for k in range(4):
            g.add("box", Mt @ T(0, 0.55 + k * 0.42, 0) @ Sc(2.04, 0.16, 1.04), look["stripes"])
    if look.get("vest"):
        g.add("box", Mt @ T(0, 1.15, 0) @ Sc(2.06 * big, 1.6, 1.06 * big), look["vest"])
        g.add("box", Mt @ T(0, 1.15, -0.54 * big) @ Sc(0.5, 1.6, 0.04), shirt)
    if look.get("waistcoat"):  # shows in the coat's opening
        g.add("box", Mt @ T(0, 1.0, -0.575 * big) @ Sc(0.62, 1.45, 0.04), look["waistcoat"])
        g.add("box", Mt @ T(0, 1.45, -0.59 * big) @ Sc(0.24, 0.6, 0.03), shirt)
        for k in range(3):
            g.add("box", Mt @ T(0.12, 0.55 + k * 0.3, -0.6 * big) @ Sc(0.08, 0.08, 0.03), GOLD, metal=0.8)
    if look.get("sash"):
        g.add("box", Mt @ T(0, 0.25, 0) @ Sc(2.06 * big, 0.45, 1.1 * big), look["sash"])
    if look.get("collar"):
        g.add("box", Mt @ T(0, 1.9, 0.1) @ Sc(1.6, 0.3, 1.0), look["collar"])
        g.add("box", Mt @ T(0, 1.75, -0.52) @ Sc(0.6, 0.5, 0.05), look["collar"])
    if look.get("satchel"):
        g.add("box", Mt @ T(0.9, 0.3, -0.2) @ Sc(0.5, 0.9, 1.1), look["satchel"])
        g.add("box", Mt @ T(0, 1.1, 0) @ Sc(2.1, 0.22, 1.12) @ Rz(0), look["satchel"])
    if look.get("chains"):
        for k in range(6):
            g.add("box", Mt @ T(-0.9 + k * 0.36, 0.15 - abs(k - 2.5) * 0.08, -0.56) @ Sc(0.25, 0.22, 0.12), IRON, metal=0.7)
    if look.get("medals"):
        g.add("box", Mt @ T(-0.5, 1.5, -0.55) @ Sc(0.3, 0.3, 0.06), GOLD, metal=0.8)
        g.add("box", Mt @ T(-0.1, 1.5, -0.55) @ Sc(0.3, 0.3, 0.06), "#c03030")
    if look.get("back"):
        place_item(look["back"], Mt @ T(0.4, 1.6, 0.65) @ Rx(-70) @ Rz(30), coll)
    if look.get("hip_sword"):
        place_glb_grip("Wep_SwordSheathed" if glb("Wep_SwordSheathed") else "Wep_Sword", Mt @ T(-1.15, 0.25, -0.2) @ Rx(-70) @ Ry(170), coll, 3.4)
    # arms
    for side, key in ((-1, "armL"), (1, "armR")):
        f, sd, el = P.get(key, [0, 0, 0])
        Ms = Mt @ T(side * (1.45 * big), 1.85, 0) @ Rz(side * sd) @ Rx(f)
        sleeve = look.get("coat") or look.get("robe") or look.get("sleeve") or shirt
        g.add("box", Ms @ T(0, -0.55, 0) @ Sc(0.85, 1.15, 0.85), sleeve)
        Me = Ms @ T(0, -1.05, 0) @ Rx(el)
        g.add("box", Me @ T(0, -0.45, 0) @ Sc(0.82, 0.95, 0.82), look.get("forearm", sk if look.get("short_sleeves") else sleeve))
        g.add("box", Me @ T(0, -1.0, 0) @ Sc(0.78, 0.4, 0.78), look.get("gloves", sk))
        if look.get("shackles"):
            g.add("box", Me @ T(0, -0.7, 0) @ Sc(0.98, 0.25, 0.98), IRON, metal=0.7)
        if hold and hold.get("L" if side < 0 else "R"):
            it = hold["L" if side < 0 else "R"]
            opt = hold.get("opt" + ("L" if side < 0 else "R"))
            place_item(it, Me @ T(0, -1.05, 0), coll, opt)
    # head
    hp, hy, hr = P.get("head", [0, 0, 0])
    Mh = Mt @ T(0, 2.05, 0) @ Ry(hy) @ Rz(hr) @ Rx(-hp)
    H = 1.6
    g.add("box", Mh @ T(0, H / 2, 0) @ Sc(H, H, H), sk)
    ey = H * 0.52
    eye = look.get("eyes", "#1a1a1a")
    if look.get("eyes_closed"):
        g.add("box", Mh @ T(-0.36, ey, -H / 2 - 0.01) @ Sc(0.32, 0.07, 0.04), eye)
        g.add("box", Mh @ T(0.36, ey, -H / 2 - 0.01) @ Sc(0.32, 0.07, 0.04), eye)
    else:
        for s in (-1, 1):
            g.add("box", Mh @ T(s * 0.36, ey, -H / 2 - 0.01) @ Sc(0.24, 0.3, 0.04), eye)
            g.add("box", Mh @ T(s * 0.36 + 0.05, ey + 0.08, -H / 2 - 0.03) @ Sc(0.08, 0.08, 0.02), "#ffffff", em=0.5)
    g.add("box", Mh @ T(-0.36, ey + 0.32, -H / 2 - 0.01) @ Sc(0.36, 0.08, 0.04), look.get("brows", "#2a1a10"))
    g.add("box", Mh @ T(0.36, ey + 0.32, -H / 2 - 0.01) @ Sc(0.36, 0.08, 0.04), look.get("brows", "#2a1a10"))
    mouth = look.get("mouth", "flat")
    if mouth == "grin":
        g.add("box", Mh @ T(0, H * 0.22, -H / 2 - 0.01) @ Sc(0.85, 0.22, 0.04), "#3a1010")
        g.add("box", Mh @ T(0.18, H * 0.25, -H / 2 - 0.03) @ Sc(0.18, 0.14, 0.03), GOLD, em=1.5, metal=0.8, rough=0.25)
        g.add("box", Mh @ T(-0.2, H * 0.25, -H / 2 - 0.03) @ Sc(0.16, 0.12, 0.03), "#f4f0e0")
    elif mouth == "o":
        g.add("box", Mh @ T(0, H * 0.22, -H / 2 - 0.01) @ Sc(0.3, 0.3, 0.04), "#3a1010")
    elif mouth == "smile":
        g.add("box", Mh @ T(0, H * 0.22, -H / 2 - 0.01) @ Sc(0.55, 0.1, 0.04), "#5a2018")
        for s in (-1, 1):
            g.add("box", Mh @ T(s * 0.3, H * 0.27, -H / 2 - 0.01) @ Sc(0.1, 0.12, 0.04), "#5a2018")
    elif mouth == "frown":
        g.add("box", Mh @ T(0, H * 0.24, -H / 2 - 0.01) @ Sc(0.55, 0.1, 0.04), "#4a1a14")
        for s in (-1, 1):
            g.add("box", Mh @ T(s * 0.3, H * 0.19, -H / 2 - 0.01) @ Sc(0.1, 0.12, 0.04), "#4a1a14")
    else:
        g.add("box", Mh @ T(0, H * 0.22, -H / 2 - 0.01) @ Sc(0.45, 0.09, 0.04), "#5a2018")
    if look.get("blush"):
        for s in (-1, 1):
            g.add("box", Mh @ T(s * 0.55, H * 0.36, -H / 2 - 0.01) @ Sc(0.28, 0.14, 0.03), "#f08a8a")
    # hair / hats / beards
    hs = look.get("hair_style", "short")
    if hs == "short":
        g.add("box", Mh @ T(0, H + 0.12, 0.1) @ Sc(H + 0.12, 0.35, H + 0.05), hair)
        g.add("box", Mh @ T(0, H * 0.58, 0.45) @ Sc(H + 0.12, 1.15, 0.75), hair)
        for k, x in enumerate((-0.5, 0.0, 0.45)):
            g.add("box", Mh @ T(x, H + 0.3, -0.35 + k * 0.1) @ Sc(0.45, 0.4, 0.5) @ Rz(k * 10 - 10), hair)
        g.add("box", Mh @ T(-0.55, H * 0.92, -H / 2 - 0.02) @ Sc(0.5, 0.3, 0.06), hair)
    elif hs == "bald_sides":
        for s in (-1, 1):
            g.add("box", Mh @ T(s * 0.82, H * 0.62, 0.15) @ Sc(0.1, 0.5, 1.2), hair)
        g.add("box", Mh @ T(0, H * 0.62, 0.82) @ Sc(1.5, 0.5, 0.1), hair)
    elif hs == "afro":  # Professor Quill (owner, 8 Dec): a voxel ball of hair, face left open, darker flecks (hair2)
        rnd = random.Random(22)
        cy, cz, rx, ry, rz, st = H * 0.82, 0.12, H * 0.82, H * 0.74, H * 0.82, 0.3
        n = int(rx / st) + 1
        for i in range(-n, n + 1):
            for j in range(-n, n + 1):
                for k in range(-n, n + 1):
                    x, y, z = i * st, cy + j * st, cz + k * st
                    d = (x / rx) ** 2 + ((y - cy) / ry) ** 2 + ((z - cz) / rz) ** 2
                    if d > 1 or d < 0.55 or y < H * 0.3 or (z < 0.05 and y < H * 0.98):
                        continue
                    g.add("box", Mh @ T(x, y, z) @ Sc(st + 0.02), look.get("hair2", hair) if rnd.random() < 0.12 else hair)
    elif hs == "bun":
        g.add("box", Mh @ T(0, H + 0.1, 0.05) @ Sc(H + 0.1, 0.3, H + 0.1), hair)
        g.add("box", Mh @ T(0, H + 0.4, 0.35) @ Sc(0.75, 0.6, 0.75), hair)
        g.add("box", Mh @ T(0, H * 0.6, 0.45) @ Sc(H + 0.1, 1.0, 0.75), hair)
    elif hs == "long":
        g.add("box", Mh @ T(0, H + 0.1, 0.05) @ Sc(H + 0.12, 0.3, H + 0.1), hair)
        g.add("box", Mh @ T(0, H * 0.35, 0.45) @ Sc(H + 0.14, H * 1.1, 0.8), hair)
    hat = look.get("hat")
    if hat == "sou":  # Rowan's oilskin rain hat
        g.add("box", Mh @ T(0, H + 0.25, 0.05) @ Sc(H + 0.2, 0.55, H + 0.2), look.get("hat_color", "#e2b83a"))
        g.add("box", Mh @ T(0, H - 0.0, 0.25) @ Sc(H + 1.0, 0.12, H + 1.3) @ Rx(-8), look.get("hat_color", "#e2b83a"))
    elif hat == "cap":  # marine cap
        g.add("box", Mh @ T(0, H + 0.2, 0.02) @ Sc(H + 0.2, 0.45, H + 0.2), look.get("hat_color", "#f4f4f4"))
        g.add("box", Mh @ T(0, H + 0.02, 0.02) @ Sc(H + 0.22, 0.16, H + 0.22), look.get("hat_band", "#2c468c"))
        g.add("box", Mh @ T(0, H - 0.02, -H / 2 - 0.3) @ Sc(H * 0.8, 0.1, 0.6), "#161616")
        g.add("box", Mh @ T(0, H + 0.2, -H / 2 - 0.12) @ Sc(0.35, 0.3, 0.05), GOLD, metal=0.8)
    elif hat == "officer":  # Halyard: peaked cap with gold
        g.add("box", Mh @ T(0, H + 0.3, 0.05) @ Sc(H + 0.5, 0.5, H + 0.5), "#f4f4f4")
        g.add("box", Mh @ T(0, H + 0.05, 0.02) @ Sc(H + 0.25, 0.25, H + 0.25), "#1e2a50")
        g.add("box", Mh @ T(0, H - 0.0, -H / 2 - 0.35) @ Sc(H * 0.9, 0.12, 0.7), "#101010")
        g.add("box", Mh @ T(0, H + 0.12, -H / 2 - 0.15) @ Sc(H * 0.8, 0.08, 0.05), GOLD, metal=0.8)
    elif hat == "bandana":
        g.add("box", Mh @ T(0, H + 0.08, 0.02) @ Sc(H + 0.12, 0.35, H + 0.12), look.get("hat_color", "#b02a24"))
        g.add("box", Mh @ T(0.2, H * 0.75, H / 2 + 0.3) @ Sc(0.3, 0.6, 0.5) @ Rx(30), look.get("hat_color", "#b02a24"))
    elif hat == "hood":
        g.add("box", Mh @ T(0, H * 0.55, 0.12) @ Sc(H + 0.4, H + 0.5, H + 0.4), look.get("hat_color", "#3a3440"))
        g.add("box", Mh @ T(0, H * 0.5, -H / 2 - 0.15) @ Sc(H - 0.2, H - 0.3, 0.1), "#161214")  # dark face opening
        g.add("box", Mh @ T(-0.36, ey, -H / 2 - 0.22) @ Sc(0.2, 0.12, 0.04), look.get("eye_glow", "#e8d080"), em=look.get("eye_em", 1.0))
        g.add("box", Mh @ T(0.36, ey, -H / 2 - 0.22) @ Sc(0.2, 0.12, 0.04), look.get("eye_glow", "#e8d080"), em=look.get("eye_em", 1.0))
    elif hat == "helmet":  # jailer
        g.add("box", Mh @ T(0, H + 0.15, 0) @ Sc(H + 0.25, 0.6, H + 0.25), IRON, metal=0.6, rough=0.4)
        g.add("box", Mh @ T(0, H - 0.1, 0) @ Sc(H + 0.6, 0.14, H + 0.6), IRON, metal=0.6, rough=0.4)
    elif hat == "sage":  # wide brim + a big white quill
        g.add("box", Mh @ T(0, H + 0.05, 0) @ Sc(H + 1.4, 0.15, H + 1.4), look.get("hat_color", "#4a2a6a"))
        g.add("box", Mh @ T(0, H + 0.5, 0) @ Sc(H - 0.1, 0.8, H - 0.1), look.get("hat_color", "#4a2a6a"))
        g.add("box", Mh @ T(0.6, H + 1.3, 0.3) @ Sc(0.12, 2.2, 0.5) @ Rz(-20), "#ffffff", em=0.2)
    elif hat == "tricorne":
        g.add("box", Mh @ T(0, H + 0.2, 0) @ Sc(H + 0.8, 0.35, H + 0.6), look.get("hat_color", "#2a2420"))
        g.add("box", Mh @ T(0, H + 0.5, 0) @ Sc(H - 0.1, 0.5, H - 0.2), look.get("hat_color", "#2a2420"))
    beard = look.get("beard")
    if beard and look.get("beard_short"):
        g.add("box", Mh @ T(0, H * 0.06, -H / 2 - 0.02) @ Sc(H * 0.62, 0.4, 0.1), beard)
        g.add("box", Mh @ T(0, -0.1, -H / 2 + 0.2) @ Sc(H * 0.55, 0.3, 0.4), beard)
        g.add("box", Mh @ T(0, H * 0.32, -H / 2 - 0.03) @ Sc(0.85, 0.16, 0.06), beard)  # moustache
        beard = None
    if beard:
        g.add("box", Mh @ T(0, H * 0.12, -H / 2 + 0.05) @ Sc(H + 0.1, 0.75, 0.35), beard)
        g.add("box", Mh @ T(0, -0.25, -H / 2 + 0.15) @ Sc(1.1, 0.7, 0.35), beard)
        if look.get("beard_short"):  # trims the sides off: a short beard on the chin only
            pass
        if look.get("beard_long"):
            g.add("box", Mh @ T(0, -0.9, -H / 2 + 0.2) @ Sc(0.85, 1.1, 0.35), beard)
        g.add("box", Mh @ T(0, H * 0.32, -H / 2 - 0.03) @ Sc(0.9, 0.18, 0.06), beard)  # moustache
    if look.get("moustache"):
        g.add("box", Mh @ T(0, H * 0.32, -H / 2 - 0.03) @ Sc(1.0, 0.2, 0.06), look["moustache"])
    if look.get("stubble"):
        g.add("box", Mh @ T(0, H * 0.15, -H / 2 - 0.005) @ Sc(H * 0.9, 0.45, 0.02), look["stubble"])
    if look.get("glasses") == "gold":  # round gold rims (Professor Quill)
        for s in (-1, 1):
            cx_ = s * 0.36
            for (dx, dy, w, h) in ((0, 0.2, 0.22, 0.06), (0, -0.2, 0.22, 0.06), (0.2, 0, 0.06, 0.22), (-0.2, 0, 0.06, 0.22),
                                   (0.15, 0.15, 0.08, 0.08), (-0.15, 0.15, 0.08, 0.08), (0.15, -0.15, 0.08, 0.08), (-0.15, -0.15, 0.08, 0.08)):
                g.add("box", Mh @ T(cx_ + dx, ey + dy, -H / 2 - 0.05) @ Sc(w, h, 0.04), GOLD, metal=0.8, rough=0.3)
            g.add("box", Mh @ T(cx_, ey, -H / 2 - 0.06) @ Sc(0.32, 0.32, 0.02), "#cfe8ff", alpha=0.25, rough=0.05)
            g.add("box", Mh @ T(s * (H / 2 + 0.02), ey + 0.1, -H / 4) @ Sc(0.04, 0.05, H / 2), GOLD, metal=0.8)
        g.add("box", Mh @ T(0, ey + 0.05, -H / 2 - 0.05) @ Sc(0.16, 0.05, 0.04), GOLD, metal=0.8)
    elif look.get("glasses"):
        for s in (-1, 1):
            g.add("box", Mh @ T(s * 0.36, ey, -H / 2 - 0.05) @ Sc(0.48, 0.42, 0.03), "#2a2a2a")
            g.add("box", Mh @ T(s * 0.36, ey, -H / 2 - 0.07) @ Sc(0.36, 0.3, 0.02), "#cfe8ff", em=0.3, rough=0.1)
    if look.get("eyepatch"):
        g.add("box", Mh @ T(0.36, ey, -H / 2 - 0.05) @ Sc(0.45, 0.45, 0.04), "#101010")
        g.add("box", Mh @ T(0, ey + 0.3, -H / 2 - 0.04) @ Sc(H + 0.05, 0.08, 0.03), "#101010")
    if look.get("mask"):
        g.add("box", Mh @ T(0, H * 0.25, -H / 2 - 0.03) @ Sc(H + 0.06, 0.65, 0.08), look["mask"])
    if look.get("goggles"):
        for s in (-1, 1):
            g.add("box", Mh @ T(s * 0.38, ey + 0.05, -H / 2 - 0.08) @ Sc(0.55, 0.5, 0.12), "#6a5030")
            g.add("box", Mh @ T(s * 0.38, ey + 0.05, -H / 2 - 0.15) @ Sc(0.38, 0.34, 0.04), look.get("goggle_lens", "#e0b040"), em=0.6, rough=0.1)
    if look.get("pendant"):
        g.merge(prop_geo("pendant"), Mt @ T(0, 1.4, -0.58) @ Sc(0.6))
    if look.get("ear_quill"):
        g.add("box", Mh @ T(H / 2 + 0.06, H * 0.85, 0.05) @ Rx(22) @ Rz(-12) @ Sc(0.08, 1.3, 0.3), "#f6f2e2")
        g.add("box", Mh @ T(H / 2 + 0.05, H * 0.35, -0.15) @ Rx(22) @ Rz(-12) @ Sc(0.05, 0.4, 0.05), "#28242c")
    if look.get("spyglass"):
        g.add("box", Mt @ T(0.55, 0.25, -0.62) @ Rz(75) @ Sc(0.26, 1.05, 0.26), "#c4964a", metal=0.85, rough=0.3)
        g.add("box", Mt @ T(1.05, 0.38, -0.62) @ Rz(75) @ Sc(0.34, 0.22, 0.34), "#8a6a34", metal=0.85, rough=0.3)
    g.build("person", np.eye(4), coll)
    return {"hip": M0, "torso": Mt, "head": Mh}


# ---------------------------------------------------------------- voxel gull (flying or standing)
def gull(M, coll, mode="fly", carry=None):
    g = Geo()
    W_, G_, Y_, D_ = "#f4f4f4", "#9aa4b0", "#f0b030", "#202020"
    g.box((0, 0.9, 0), (0.9, 0.85, 1.8), W_)
    g.box((0, 1.05, -1.05), (0.7, 0.7, 0.7), W_)
    g.box((0, 0.98, -1.6), (0.25, 0.2, 0.55), Y_)
    for s in (-1, 1):
        g.box((s * 0.34, 1.15, -1.18), (0.05, 0.16, 0.16), D_)
    g.box((0, 0.95, 1.1), (0.7, 0.3, 0.6), G_)
    if mode == "fly":
        for s in (-1, 1):
            g.box((s * 1.6, 1.15, 0.0), (2.6, 0.15, 1.1), W_, rot=(0, 0, -s * 18))
            g.box((s * 3.5, 1.75, 0.2), (1.6, 0.13, 0.85), G_, rot=(0, -s * 10, -s * 30))
            g.box((s * 4.4, 2.2, 0.35), (0.5, 0.12, 0.6), D_, rot=(0, 0, -s * 30))
    else:
        for s in (-1, 1):
            g.box((s * 0.5, 0.95, 0.15), (0.12, 0.6, 1.4), G_)
            g.box((s * 0.22, 0.25, 0), (0.12, 0.5, 0.12), Y_)
            g.box((s * 0.22, 0.02, -0.15), (0.3, 0.05, 0.4), Y_)
    g.build("gull", M, coll)
    if carry == "envelope":
        prop_geo("envelope").build("env", M @ T(0, 0.6, -1.9) @ Rz(80) @ Rx(-10) @ Sc(0.85), coll)


# ================================================================ island loading (geometry + ground BVH)
def tri_bvh(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    V, F = [], []
    off = 0
    for o in objs:
        me = o.evaluated_get(dg).to_mesh()
        M = o.matrix_world
        vs = [M @ v.co for v in me.vertices]
        V.extend(vs)
        for p in me.polygons:
            F.append([off + i for i in p.vertices])
        off += len(vs)
        o.evaluated_get(dg).to_mesh_clear()
    return BVHTree.FromPolygons(V, F) if F else None


def load_island(isl_id, keep_npcs=("Bounty Board",)):
    coll = bpy.data.collections.new("island_" + isl_id)
    bpy.context.scene.collection.children.link(coll)
    data = json.load(open(os.path.join(args.islands, isl_id + ".json")))
    groups = {"solid": Geo(), "neon": Geo(), "glass": Geo()}
    for p in data["parts"]:
        if p.get("npc") and p["npc"] not in keep_npcs:
            continue
        R = np.array(p["cf"][3:], float).reshape(3, 3)
        M = np.eye(4); M[:3, :3] = R; M[:3, 3] = p["cf"][:3]
        kind = {"Ball": "ball", "Cylinder": "cyl_x", "Wedge": "wedge"}.get(p["shape"], "box")
        Msz = M @ Sc(*p["size"])
        if kind == "cyl_x":  # Roblox cylinders run along local X
            Msz = M @ Rz(90) @ Sc(p["size"][1], p["size"][0], p["size"][2])
            kind = "cyl"
        if p["mat"] == "Neon":
            groups["neon"].add(kind, Msz, p["color"], em=2.0)
        elif p["mat"] == "Glass" or p["t"] > 0.2:
            groups["glass"].add(kind, Msz, p["color"], alpha=0.55, rough=0.1)
        else:
            rough = {"Metal": 0.4, "Glass": 0.1, "SmoothPlastic": 0.6}.get(p["mat"], 0.85)
            groups["solid"].add(kind, Msz, p["color"], rough=rough, metal=0.5 if p["mat"] == "Metal" else 0.0)
    ground = []
    for k, gg in groups.items():
        obs = gg.build("isl_" + k, np.eye(4), coll)
        if k == "solid":
            ground += obs
        if k == "glass":
            for ob in obs:
                ob.data.materials.clear()
                ob.data.materials.append(island_glass_mat())
    env = []
    for pr in data["props"]:
        ob = place_env(pr["kind"], coll, base=pr["base"], h=pr["h"])
        if ob:
            env.append(ob)
    for ep in data["envparts"]:
        ob = place_env(ep["kind"], coll, cf=ep["cf"], size=ep["size"])
        if ob:
            ground.append(ob)
    bvh = tri_bvh(ground)
    return coll, bvh, data


def island_glass_mat():
    """island windows: glass that can glow warm (candle-lit windows at dusk): node 'glow' set per shot"""
    if "isl_glass" in MATS:
        return MATS["isl_glass"]
    m = bpy.data.materials.new("isl_glass")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    col = nt.nodes.new("ShaderNodeVertexColor"); col.layer_name = "col"
    nt.links.new(col.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.1
    b.inputs["Alpha"].default_value = 0.6
    bw = nt.nodes.new("ShaderNodeRGBToBW")
    nt.links.new(col.outputs["Color"], bw.inputs["Color"])
    glow = nt.nodes.new("ShaderNodeValue"); glow.name = "glow"; glow.outputs[0].default_value = 0.0
    mul = nt.nodes.new("ShaderNodeMath"); mul.operation = "MULTIPLY"
    nt.links.new(bw.outputs["Val"], mul.inputs[0])
    nt.links.new(glow.outputs[0], mul.inputs[1])
    b.inputs["Emission Color"].default_value = lin("#ffb460") + [1]
    nt.links.new(mul.outputs["Value"], b.inputs["Emission Strength"])
    MATS["isl_glass"] = m
    return m


ENV = {}


def env_variants(kind):
    if kind in ENV:
        return ENV[kind]
    out = []
    for path in sorted(glob.glob(os.path.join(args.models, f"Env_{kind}_*.glb"))):
        name = os.path.splitext(os.path.basename(path))[0]
        g = glb(name)
        if g:
            out.append(g)
    ENV[kind] = out
    return out


def hashpos(p):
    return abs(math.floor(p[0] * 7.31 + p[2] * 13.17 + p[1] * 3.7))


def place_env(kind, coll, base=None, h=None, cf=None, size=None):
    vs = env_variants(kind)
    if not vs:
        return None
    if base is not None:
        hv = hashpos(base)
        me, lo, hi = vs[hv % len(vs)]
        s = h / max(hi[2] - lo[2], 1e-3)
        center = np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]])
        yaw = (hv % 628) / 100
        bb = C3 @ np.array(base, float)
        M = np.eye(4); M[:3, 3] = bb
        Rzm = np.eye(4); Rzm[:3, :3] = np.array(Matrix.Rotation(yaw, 3, "Z"))
        C0 = np.eye(4); C0[:3, 3] = -center
        W = M @ Rzm @ Sc(s) @ C0
    else:
        me, lo, hi = vs[hashpos(cf[:3]) % len(vs)]
        grow = 1.15 if kind == "Boulder" else 1.0
        sz = np.array(size, float) * grow
        ext = hi - lo
        S_ = np.diag([sz[0] / max(ext[0], 1e-3), sz[2] / max(ext[1], 1e-3), sz[1] / max(ext[2], 1e-3), 1.0])
        C0 = np.eye(4); C0[:3, 3] = -(lo + hi) / 2
        R = np.array(cf[3:], float).reshape(3, 3)
        M = np.eye(4); M[:3, :3] = C3 @ R @ C3.T; M[:3, 3] = C3 @ np.array(cf[:3], float)
        W = M @ S_ @ C0
    ob = bpy.data.objects.new(me.name, me)
    ob.matrix_world = Matrix(W.tolist())
    coll.objects.link(ob)
    return ob


# ================================================================ sea, sky, light
def clear_coll(c):
    for o in list(c.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(c)


def sea_plane(coll, center_b, kind):
    if kind == "underwater":
        g = Geo()
        rnd = random.Random(2)
        for i in range(60):
            for j in range(60):
                if rnd.random() < 0.45:
                    continue
                x, z = (i - 30) * 2.6 + rnd.uniform(-0.8, 0.8), (j - 30) * 2.6 + rnd.uniform(-0.8, 0.8)
                g.box((x, rnd.uniform(-0.2, 0.2), z), (rnd.uniform(0.6, 1.5), 0.12, rnd.uniform(0.6, 1.5)), "#8ae4f6", em=rnd.uniform(0.35, 1.1), rot=(0, rnd.uniform(0, 90), 0))
        Mw = np.eye(4); Mw[:3, 3] = C3.T @ np.array(center_b, float)
        g.build("surface", Mw, coll)
        L = bpy.data.lights.new("shafts", "SPOT")
        L.energy = 60000; L.spot_size = math.radians(70); L.color = (0.7, 0.95, 1.0); L.shadow_soft_size = 3
        o = bpy.data.objects.new("shafts", L)
        o.location = (center_b[0], center_b[1], 2)
        coll.objects.link(o)
        return o
    if kind == "storm" or kind == "swell":
        bpy.ops.mesh.primitive_plane_add(size=10, location=(center_b[0], center_b[1], 0))
        o = bpy.context.object
        for c in o.users_collection:
            c.objects.unlink(o)
        coll.objects.link(o)
        m = o.modifiers.new("ocean", "OCEAN")
        m.geometry_mode = "GENERATE"
        m.resolution = 14
        m.spatial_size = 160
        m.repeat_x = m.repeat_y = 4
        m.wave_scale = 3.2 if kind == "storm" else 0.8
        m.choppiness = 1.4 if kind == "storm" else 0.8
        m.wind_velocity = 34 if kind == "storm" else 12
        m.wave_alignment = 0.4
        m.random_seed = 3
        m.use_normals = True
        o.location = (center_b[0] - 320, center_b[1] - 320, 0)
        mat = bpy.data.materials.new("storm_sea")
        mat.use_nodes = True
        b = mat.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = lin("#0e2a34" if kind == "storm" else "#1a6a80") + [1]
        b.inputs["Roughness"].default_value = 0.12
        o.data.materials.append(mat)
        bpy.ops.object.shade_smooth() if False else None
        return o
    bpy.ops.mesh.primitive_plane_add(size=6000, location=(center_b[0], center_b[1], 0))
    o = bpy.context.object
    for c in o.users_collection:
        c.objects.unlink(o)
    coll.objects.link(o)
    mat = bpy.data.materials.new("sea")
    mat.use_nodes = True
    b = mat.node_tree.nodes["Principled BSDF"]
    col = {"calm": "#0d6a8a", "night": "#0a2a3a", "dusk": "#18304a", "dawn": "#2a6a88"}.get(kind, "#0d6a8a")
    b.inputs["Base Color"].default_value = lin(col) + [1]
    b.inputs["Roughness"].default_value = 0.12
    b.inputs["Alpha"].default_value = 0.85
    o.data.materials.append(mat)
    bpy.ops.mesh.primitive_plane_add(size=6000, location=(center_b[0], center_b[1], -8))
    o2 = bpy.context.object
    for c in o2.users_collection:
        c.objects.unlink(o2)
    coll.objects.link(o2)
    m2 = bpy.data.materials.new("seabed")
    m2.use_nodes = True
    m2.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin("#1e5a5a") + [1]
    o2.data.materials.append(m2)
    return o


LIGHTS = {
    # sky ramp: (position 0 = horizon .. 1 = zenith, colour); sun: elevation, azimuth (deg, in the island frame:
    # 0 = toward local -Z / the island back, 90 = +X), colour, strength; ambient = world strength; fog = volume density
    "night_storm": {"exposure": 0.6, "sky": [(0, "#33405a"), (0.3, "#1a2434"), (1, "#0a0e18")], "below": "#0a1016", "sun": (35, 200, "#9fb4ff", 1.4), "world": 1.6, "fog": 0.004, "fog_col": "#4a5a70"},
    "storm_flash": {"exposure": 0.6, "sky": [(0, "#7a8ab4"), (0.3, "#4a5a88"), (1, "#1a2440")], "below": "#101a24", "sun": (40, 200, "#c8d6ff", 4.0), "world": 1.6, "fog": 0.004, "fog_col": "#7080a0"},
    "underwater": {"exposure": 0.4, "sky": [(0, "#0a3a50"), (0.5, "#1a7a9a"), (1, "#7ae0f0")], "below": "#04202c", "sun": (80, 160, "#bff0ff", 0.0), "world": 1.2, "fog": 0.018, "fog_col": "#3a9ab8"},
    "dawn": {"exposure": 0.5, "sky": [(0, "#ffb070"), (0.08, "#ffcf9a"), (0.25, "#b8c8e8"), (1, "#5a86c8")], "below": "#2a5a70", "sun": (14, 250, "#ffc080", 5.0), "world": 1.1, "fog": 0.0008, "fog_col": "#ffd0b0"},
    "sunrise": {"exposure": 0.4, "sky": [(0, "#ffa860"), (0.1, "#ffd8a0"), (0.35, "#a8c4ec"), (1, "#4a7ac4")], "below": "#2a5a70", "sun": (14, 250, "#ffc890", 4.6), "world": 1.1, "fog": 0.0006, "fog_col": "#ffe0c0"},
    "morning": {"exposure": 0.35, "sky": [(0, "#d8eaff"), (0.3, "#9cc4f0"), (1, "#5a8ed8")], "below": "#2a6a80", "sun": (32, 230, "#fff0d8", 4.2), "world": 1.0, "fog": 0.0, "fog_col": "#ffffff"},
    "dusk_ink": {"sky": [(0, "#f08850"), (0.06, "#b05a7a"), (0.25, "#3a3a7a"), (1, "#141a40")], "below": "#141a30", "sun": (3, 300, "#ff9060", 2.2), "world": 0.9, "fog": 0.0008, "fog_col": "#6a5a9a"},
    "night_lamps": {"exposure": 0.6, "sky": [(0, "#2a3050"), (0.3, "#141a34"), (1, "#070a18")], "below": "#080c14", "sun": (40, 120, "#8aa0e0", 0.5), "world": 0.9, "fog": 0.002, "fog_col": "#30304a"},
    "moon_night": {"exposure": 0.2, "sky": [(0, "#26345e"), (0.35, "#101838"), (1, "#05081a")], "below": "#04060c", "sun": (25, 0, "#9ab0ff", 0.6), "world": 0.35, "fog": 0.0015, "fog_col": "#1a2448"},
    "cave": {"exposure": 1.3, "sky": [(0, "#141418"), (1, "#0a0a10")], "below": "#06080a", "sun": (60, 0, "#8090c0", 0.15), "world": 0.6, "fog": 0.012, "fog_col": "#6a5030"},
    "interior_lamp": {"sky": [(0, "#20180e"), (1, "#120c08")], "below": "#0a0806", "sun": (60, 0, "#ffffff", 0.0), "world": 0.6, "fog": 0.0, "fog_col": "#000000"},
    "interior_night": {"sky": [(0, "#1a2240"), (1, "#0a0e1c")], "below": "#06080c", "sun": (30, 90, "#9ab4ff", 0.8), "world": 0.5, "fog": 0.0, "fog_col": "#000000"},
    "interior_day": {"sky": [(0, "#cfe0f0"), (1, "#8ab0dc")], "below": "#303030", "sun": (40, 90, "#fff0d0", 3.0), "world": 0.5, "fog": 0.0, "fog_col": "#000000"},
}


def setup_world(name, yaw_deg, flash=False):
    P = LIGHTS[name]
    w = bpy.data.worlds.new("w_" + name)
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nrm = nt.nodes.new("ShaderNodeVectorMath"); nrm.operation = "NORMALIZE"
    nt.links.new(tc.outputs["Generated"], nrm.inputs[0])
    nt.links.new(nrm.outputs["Vector"], sep.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    stops = [(-0.02, P["below"])] + list(P["sky"])
    while len(cr.elements) < len(stops):
        cr.elements.new(0.5)
    # ramp input = z mapped from [-0.02, 1] -> [0, 1]
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -0.02
    mr.inputs["From Max"].default_value = 1.0
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    for el, (pos, col) in zip(cr.elements, stops):
        el.position = min(1.0, max(0.0, (pos + 0.02) / 1.02))
        el.color = lin(col) + [1]
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = P["world"]
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    el_, az, col, energy = P["sun"]
    if energy > 0:
        L = bpy.data.lights.new("sun", "SUN")
        L.energy = energy
        L.color = rgb(col)
        L.angle = math.radians(2.5)
        o = bpy.data.objects.new("sun", L)
        # direction the light comes FROM, in Roblox world: local azimuth turned by the island yaw
        a, e = math.radians(az), math.radians(el_)
        frm = Ry(yaw_deg)[:3, :3] @ np.array([math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)])
        d = C3 @ (-frm)
        o.rotation_euler = Vector(d.tolist()).to_track_quat("-Z", "Y").to_euler()
        return o
    return None


def fog_box(coll, center_b, name, size=900.0):
    """haze in a box round the camera (a world volume is unbounded and would swallow the sun and sky)"""
    P = LIGHTS[name]
    if P["fog"] <= 0:
        return
    bpy.ops.mesh.primitive_cube_add(size=size, location=tuple(center_b))
    o = bpy.context.object
    for c in o.users_collection:
        c.objects.unlink(o)
    coll.objects.link(o)
    m = bpy.data.materials.new("fog")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.remove(nt.nodes["Principled BSDF"])
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Density"].default_value = P["fog"]
    vol.inputs["Color"].default_value = lin(P["fog_col"]) + [1]
    vol.inputs["Anisotropy"].default_value = 0.3
    nt.links.new(vol.outputs["Volume"], nt.nodes["Material Output"].inputs["Volume"])
    o.data.materials.append(m)
    o.visible_shadow = False


def rain(coll, cam_rbx, look_rbx, n=600, seed=1, wind=(0.35, 0, 0.15)):
    g = Geo()
    rnd = random.Random(seed)
    c = np.array(cam_rbx, float); f = np.array(look_rbx, float) - c
    f /= np.linalg.norm(f)
    x = np.cross(f, [0, 1, 0]); x /= max(np.linalg.norm(x), 1e-6)
    y = np.cross(x, f)
    for _ in range(n):
        d = rnd.uniform(5, 70) ** 1.0
        p = c + f * d + x * rnd.uniform(-1, 1) * d * 0.75 + y * rnd.uniform(-0.55, 0.55) * d * 0.75
        a = p + np.array(wind) * 1.2
        b = p - np.array([0, 1.3, 0])
        g.beam(a, b, 0.02 + d * 0.0006, "#b8c8e0", em=0.25, alpha=0.3, rough=0.1)
    g.build("rain", np.eye(4), coll)


def lightning(coll, start_rbx, length=160, seed=4):
    g = Geo()
    rnd = random.Random(seed)
    p = np.array(start_rbx, float)
    for k in range(14):
        q = p + np.array([rnd.uniform(-10, 10), -length / 14, rnd.uniform(-10, 10)])
        g.beam(p, q, 0.9, "#e8f0ff", em=60)
        if rnd.random() < 0.35:
            r = q + np.array([rnd.uniform(-18, 18), -rnd.uniform(6, 16), rnd.uniform(-8, 8)])
            g.beam(q, r, 0.5, "#e8f0ff", em=40)
        p = q
    g.build("lightning", np.eye(4), coll)


def clouds(coll, center_rbx, seed=5, color="#1a2030", n=26, height=110, spread=420):
    g = Geo()
    rnd = random.Random(seed)
    for _ in range(n):
        c = np.array(center_rbx, float) + np.array([rnd.uniform(-spread, spread), height + rnd.uniform(-15, 25), rnd.uniform(-spread, spread)])
        for j in range(5):
            g.ball(c + np.array([rnd.uniform(-30, 30), rnd.uniform(-6, 6), rnd.uniform(-20, 20)]), rnd.uniform(18, 34), color, s=(1.6, 0.6, 1.2), rough=1.0)
    g.build("clouds", np.eye(4), coll)


# ================================================================ shot staging
class Frame:
    """island layout frame -> Roblox world"""

    def __init__(self, isl, S):
        self.cx = isl["x"] * S
        self.cz = isl.get("z", 0) * S
        if "yaw_deg" in isl:
            self.yaw = isl["yaw_deg"]
        else:  # Origin islands turn their front toward Daybreak (Islands.lua)
            self.yaw = math.degrees(math.atan2(0 - self.cx, 0 - self.cz))
        self.S = S

    def M(self):
        return T(self.cx, 0, self.cz) @ Ry(self.yaw)

    def local_to_world(self, lx, ly, lz):
        return (self.M() @ np.array([lx, ly, lz, 1.0]))[:3]


def ground_y(bvh, wx, wz, top=600.0):
    if bvh is None:
        return 0.0
    o = C3 @ np.array([wx, top, wz])
    hit = bvh.ray_cast(Vector(o.tolist()), Vector((0, 0, -1)), top + 100)
    if hit[0] is None:
        return 0.0
    return max(0.0, hit[0].z)


def render_shot(story, shot, frame, bvh, cast, out_path):
    scene = bpy.context.scene
    coll = bpy.data.collections.new("shot")
    scene.collection.children.link(coll)
    ax, az = shot["anchor"]
    A = np.array([ax * frame.S, 0, az * frame.S])
    aw = frame.local_to_world(*A)
    ag = ground_y(bvh, aw[0], aw[2]) if shot.get("env", {}).get("island", True) else 0.0
    if "anchor_y" in shot:
        ag = shot["anchor_y"]
    print("[storyboard] anchor ground", round(ag, 2))
    FM = frame.M()

    def world_point(p, snap, on=None):
        if on is not None:
            return (on @ np.array([p[0], p[1], p[2], 1.0]))[:3]
        lx, lz = A[0] + p[0], A[2] + p[2]
        if snap:
            w = frame.local_to_world(lx, 0, lz)
            gy = ground_y(bvh, w[0], w[2])
            return frame.local_to_world(lx, gy + p[1], lz)
        return frame.local_to_world(lx, ag + p[1], lz)

    def local_yaw(spec, pos_local, ids):
        if "yaw" in spec:
            return spec["yaw"]
        f = spec.get("face")
        if isinstance(f, str) and f in ids:
            t = ids[f]
            return yaw_to(t[0] - pos_local[0], t[2] - pos_local[2])
        if isinstance(f, list):
            return yaw_to(f[0] - pos_local[0], f[1] - pos_local[2])
        return 0.0

    props = {}
    positions = {}
    for a in shot.get("actors", []):
        positions[a["id"]] = a["at"]
    # props first (actors may stand on them)
    for p in shot.get("props", []):
        on = props.get(p.get("on")) if p.get("on") else None
        pos = world_point(p["at"], not p.get("abs") and on is None, on)
        yaw = local_yaw(p, p["at"], positions)
        rot = p.get("rot", [0, 0, 0])
        if on is not None:
            M = T(pos) @ (on[:3, :3] if False else np.eye(4))
            Rb = np.eye(4); Rb[:3, :3] = on[:3, :3]
            M = T(pos) @ Rb @ Ry(yaw) @ Rx(rot[0]) @ Rz(rot[2])
        else:
            M = T(pos) @ Ry(frame.yaw + yaw) @ Rx(rot[0]) @ Rz(rot[2])
        M = M @ Sc(p.get("scale", 1.0))
        k = p["kind"]
        if k == "gull":
            gull(M, coll, p.get("mode", "fly"), p.get("carry"))
        elif k == "glb":
            place_glb(p["name"], M, coll, height=p.get("height"))
        elif k in ("lantern", "baton", "club", "hammer", "stamp", "book", "paper_ball", "map_half", "poster_item", "notebook", "magnifier", "sack", "quill"):
            place_item("poster" if k == "poster_item" else k, M, coll, p.get("opt"))
        else:
            prop_geo(k, p.get("opt")).build(k, M, coll)
            prop_text(k, M, coll, p.get("opt") or {})
            if p.get("light"):
                L = p["light"]
                point_light((M @ np.array(L.get("at", [0, 2, 0]) + [1]))[:3], coll, L.get("color", "#ffbe6e"), L.get("energy", 150), L.get("radius", 0.3))
        if p.get("id"):
            props[p["id"]] = M
        if k == "poster" and (p.get("opt") or {}).get("text"):
            text(p["opt"]["text"], M @ T(0, -1.6, -0.06), 0.22, "#3a2418", coll)
    for a in shot.get("actors", []):
        on = props.get(a.get("on")) if a.get("on") else None
        pos = world_point(a["at"], not a.get("abs") and on is None, on)
        yaw = local_yaw(a, a["at"], positions)
        rot = a.get("rot", [0, 0, 0])
        if on is not None:
            Rb = np.eye(4); Rb[:3, :3] = on[:3, :3]
            M = T(pos) @ Rb @ Ry(yaw) @ Rx(rot[0]) @ Rz(rot[2])
        else:
            M = T(pos) @ Ry(frame.yaw + yaw) @ Rx(rot[0]) @ Rz(rot[2])
        look = look_for(cast.get(a.get("cast", a["id"]), {}))
        look.update(a.get("look", {}))
        person(look, a.get("pose", "stand"), M, coll, hold=a.get("hold"), extra_pose=a.get("extra_pose") or a.get("pose_extra"))
    for l in shot.get("lights", []):
        pos = world_point(l["at"], False, props.get(l.get("on")) if l.get("on") else None)
        point_light(pos, coll, l.get("color", "#ffbe6e"), l.get("energy", 200), l.get("radius", 0.5))
    # camera
    cam = shot["cam"]
    con = props.get(cam.get("on")) if cam.get("on") else None
    cpos = world_point(cam["pos"], bool(cam.get("snap")) and con is None, con)
    clook = world_point(cam["look"], bool(cam.get("snap")) and con is None, con)
    env = shot.get("env", {})
    if env.get("rain"):
        rain(coll, cpos, clook, n=env.get("rain_n", 600))
    if env.get("lightning"):
        lp = world_point(env["lightning"], False)
        lightning(coll, lp)
    if env.get("clouds"):
        clouds(coll, aw, color=env.get("cloud_color", "#1a2030"), height=env.get("cloud_h", 110))
    for fx in env.get("fx", []):
        on = props.get(fx.get("on")) if fx.get("on") else None
        pos = world_point(fx["at"], not fx.get("abs") and on is None, on)
        M = T(pos) @ Ry(frame.yaw + fx.get("yaw", 0)) @ Sc(fx.get("scale", 1.0))
        prop_geo(fx["kind"], fx.get("opt")).build(fx["kind"], M, coll)
    cd = bpy.data.cameras.new("cam")
    cd.sensor_fit = "VERTICAL"
    cd.sensor_height = 24
    fov = cam.get("fov", 50)
    cd.lens = 12 / math.tan(math.radians(fov) / 2)
    cd.clip_start = 0.1
    cd.clip_end = 6000
    if cam.get("dof"):
        cd.dof.use_dof = True
        cd.dof.focus_distance = float(np.linalg.norm(np.array(clook) - np.array(cpos))) if cam["dof"] is True else cam["dof"]
        cd.dof.aperture_fstop = cam.get("fstop", 2.8)
    co = bpy.data.objects.new("cam", cd)
    coll.objects.link(co)
    pb, lb = C3 @ np.array(cpos), C3 @ np.array(clook)
    co.location = tuple(pb.tolist())
    q = (Vector(lb.tolist()) - Vector(pb.tolist())).to_track_quat("-Z", "Y")
    co.rotation_euler = q.to_euler()
    if cam.get("roll"):
        co.rotation_euler.rotate_axis("Z", math.radians(cam["roll"]))
    scene.camera = co
    # world + sea
    light = shot.get("light", "morning")
    if env.get("flash"):
        light = "storm_flash"
    setup_world(light, frame.yaw)
    scene.view_settings.exposure = shot.get("exposure", LIGHTS[light].get("exposure", 0.0))
    fog_box(coll, pb, light, env.get("fog_size", 900.0))
    sea = env.get("sea", "calm")
    if sea != "none":
        sea_plane(coll, C3 @ np.array(aw), sea)
    if "isl_glass" in MATS:
        MATS["isl_glass"].node_tree.nodes["glow"].outputs[0].default_value = env.get("window_glow", 0.0)
    scene.render.filepath = out_path
    scene.render.use_motion_blur = False
    bpy.ops.render.render(write_still=True)
    clear_coll(coll)


# ================================================================ main
def setup_render():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = args.samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.cycles.volume_step_rate = 4.0
    sc.render.resolution_x, sc.render.resolution_y = RESX, RESY
    sc.render.image_settings.file_format = "PNG"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0
    sc.render.film_transparent = False
    if args.gpu != "off":
        try:
            prefs = bpy.context.preferences.addons["cycles"].preferences
            for dev in ("OPTIX", "CUDA", "HIP", "ONEAPI", "METAL"):
                try:
                    prefs.compute_device_type = dev
                    prefs.get_devices()
                    gpus = [d for d in prefs.devices if d.type != "CPU"]
                    if gpus:
                        for d in prefs.devices:
                            d.use = d.type != "CPU"
                        sc.cycles.device = "GPU"
                        print("[storyboard] GPU:", dev, [d.name for d in gpus])
                        break
                except Exception:
                    continue
        except Exception as e:
            print("[storyboard] no GPU:", e)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    setup_render()
    random.seed(1)
    only_story, only_shot = (args.only.split(":") + [""])[:2] if args.only else ("", "")
    S = DATA.get("scale", 1.5)
    cast = DATA.get("cast", {})
    for story in DATA["stories"]:
        if only_story and story["origin"] != only_story:
            continue
        isl = DATA["islands"][story["island"]]
        frame = Frame(isl, S)
        needs_island = any(sh.get("env", {}).get("island", True) for sh in story["shots"]
                           if not only_shot or str(sh["n"]) in only_shot.split(","))
        icoll, bvh = None, None
        if needs_island:
            icoll, bvh, _ = load_island(story["island"])
        story_cast = dict(cast)
        story_cast.update(story.get("cast", {}))
        for sh in story["shots"]:
            if only_shot and str(sh["n"]) not in only_shot.split(","):
                continue
            if icoll:
                vis = sh.get("env", {}).get("island", True)
                icoll.hide_render = not vis
            out = os.path.join(args.out, f"{story['origin']}_shot{sh['n']:02d}.png")
            print(f"[storyboard] {story['origin']} shot {sh['n']} -> {out}", flush=True)
            render_shot(story, sh, frame, bvh, story_cast, out)
        if icoll:
            clear_coll(icoll)


main()
