"""Kimodo motion (NPZ, SOMA 77-joint skeleton) -> an R15 clip in our AnimClips format.

   python tools/kimodo_to_clip.py kimodo-out/Brawler_Jab.npz --name Brawler_Jab [options]

Writes `C.<Name> = { rig = "R15", ease = "Linear", keys = ... }` as a marked block into --out
(default src/shared/Config/AnimClipsLocal.lua: gitignored, merged over AnimClips as a Studio-only preview;
use --out src/shared/Config/AnimClips.lua to keep it for good). Running it again with the same name replaces the block.

Retarget: every R15 part follows one SOMA bone. W = G(t) * Q^-1, where G is the bone's global rotation (SOMA rest =
identity) turned into Roblox axes and Q turns the bone's SOMA rest direction onto the R15 rest direction (arms/legs
down, torso/head up, feet forward), so the bone points where the mocap bone points and keeps its twist. Each Motor
Transform = W(parent)^-1 * W(part). Keys are then thinned until no part is off by more than --tol degrees
(linear in-between, which is how Roblox blends Linear poses).

Options:
  --fps 30            Kimodo frame rate
  --start/--end S     trim (seconds, before --speed)
  --speed K           play K times faster (mocap is real-time; game swings are snappier, try 1.3-1.8)
  --amp K             exaggerate every joint angle (1.15-1.3 reads better on blocky bodies)
  --strike S | auto | none   when the blow lands (seconds in the OUTPUT clip); auto = the fastest hand/foot's
                      farthest reach around its speed peak
  --root inplace|keep keep the hips' horizontal travel (keep) or remove it (default; HumanoidRootPart does not move)
  --upper             only torso, head and arms (for attacks that should play over walking legs)
  --loop              looping clip;  --priority Core|Idle|Movement|Action (default Action, Core with --loop)
  --face DEG          turn the result around Y (if Kimodo's hips faced off-axis at frame 0)
  --tol DEG / --max-keys N   key thinning (default 3 deg, 40 keys)
"""
import argparse, json, math, os, re, sys
import numpy as np

SOMA = ("Hips Spine1 Spine2 Chest Neck1 Neck2 Head HeadEnd Jaw LeftEye RightEye LeftShoulder LeftArm LeftForeArm "
        "LeftHand " + " ".join(f"LeftHand{f}{i}" for f, n in (("Thumb", 3), ("Index", 4), ("Middle", 4), ("Ring", 4), ("Pinky", 4))
                               for i in [*range(1, n + 1), "End"]) +
        " RightShoulder RightArm RightForeArm RightHand " +
        " ".join(f"RightHand{f}{i}" for f, n in (("Thumb", 3), ("Index", 4), ("Middle", 4), ("Ring", 4), ("Pinky", 4))
                 for i in [*range(1, n + 1), "End"]) +
        " LeftLeg LeftShin LeftFoot LeftToeBase LeftToeEnd RightLeg RightShin RightFoot RightToeBase RightToeEnd").split()
assert len(SOMA) == 77 and SOMA[40] == "RightArm" and SOMA[72] == "RightLeg", "SOMA joint order changed"
J = {n: i for i, n in enumerate(SOMA)}

DOWN, UP, FWD = (0, -1, 0), (0, 1, 0), (0, 0, -1)
# R15 part -> (SOMA joint whose rotation it takes, SOMA joint at the bone's end, R15 rest direction), parents first
PARTS = [
    ("LowerTorso", "Hips", "Spine1", UP), ("UpperTorso", "Chest", "Neck1", UP), ("Head", "Head", "HeadEnd", UP),
    ("RightUpperArm", "RightArm", "RightForeArm", DOWN), ("RightLowerArm", "RightForeArm", "RightHand", DOWN),
    ("RightHand", "RightHand", "RightHandMiddle1", DOWN),
    ("LeftUpperArm", "LeftArm", "LeftForeArm", DOWN), ("LeftLowerArm", "LeftForeArm", "LeftHand", DOWN),
    ("LeftHand", "LeftHand", "LeftHandMiddle1", DOWN),
    ("RightUpperLeg", "RightLeg", "RightShin", DOWN), ("RightLowerLeg", "RightShin", "RightFoot", DOWN),
    ("RightFoot", "RightFoot", "RightToeBase", FWD),
    ("LeftUpperLeg", "LeftLeg", "LeftShin", DOWN), ("LeftLowerLeg", "LeftShin", "LeftFoot", DOWN),
    ("LeftFoot", "LeftFoot", "LeftToeBase", FWD),
]
PARENT = {"LowerTorso": None, "UpperTorso": "LowerTorso", "Head": "UpperTorso",
          "RightUpperArm": "UpperTorso", "RightLowerArm": "RightUpperArm", "RightHand": "RightLowerArm",
          "LeftUpperArm": "UpperTorso", "LeftLowerArm": "LeftUpperArm", "LeftHand": "LeftLowerArm",
          "RightUpperLeg": "LowerTorso", "RightLowerLeg": "RightUpperLeg", "RightFoot": "RightLowerLeg",
          "LeftUpperLeg": "LowerTorso", "LeftLowerLeg": "LeftUpperLeg", "LeftFoot": "LeftLowerLeg"}
UPPER = {"UpperTorso", "Head", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand"}
R15_LEG = 2.3  # studs from hip joint to ankle on our R15 rig
EFFECTORS = ["RightHand", "LeftHand", "RightFoot", "LeftFoot"]


def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)


def align(a, b):
    """Smallest rotation matrix turning unit vector a onto unit vector b."""
    v, c = np.cross(a, b), float(np.dot(a, b))
    if c < -0.999999:  # opposite: turn 180 deg about any axis normal to a
        axis = unit(np.cross(a, [1, 0, 0] if abs(a[0]) < 0.9 else [0, 1, 0]))
        return 2 * np.outer(axis, axis) - np.eye(3)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def to_quat(m):  # (..., 3, 3) -> (..., 4) w x y z
    m = np.asarray(m)
    w = np.sqrt(np.maximum(0, 1 + m[..., 0, 0] + m[..., 1, 1] + m[..., 2, 2])) / 2
    x = np.sqrt(np.maximum(0, 1 + m[..., 0, 0] - m[..., 1, 1] - m[..., 2, 2])) / 2
    y = np.sqrt(np.maximum(0, 1 - m[..., 0, 0] + m[..., 1, 1] - m[..., 2, 2])) / 2
    z = np.sqrt(np.maximum(0, 1 - m[..., 0, 0] - m[..., 1, 1] + m[..., 2, 2])) / 2
    x = np.copysign(x, m[..., 2, 1] - m[..., 1, 2])
    y = np.copysign(y, m[..., 0, 2] - m[..., 2, 0])
    z = np.copysign(z, m[..., 1, 0] - m[..., 0, 1])
    return np.stack([w, x, y, z], -1)


def from_quat(q):
    w, x, y, z = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def scale_rot(m, k):
    """Rotation m with its angle multiplied by k (same axis)."""
    q = to_quat(m)
    if q[0] < 0:
        q = -q
    ang = 2 * math.acos(min(1.0, q[0]))
    s = math.sin(ang / 2)
    if s < 1e-6:
        return m
    axis, a2 = q[1:] / s, ang * k / 2
    return from_quat(np.array([math.cos(a2), *(axis * math.sin(a2))]))


def euler_xyz(m):
    """Degrees (rx, ry, rz) with m = Rx * Ry * Rz, i.e. Roblox CFrame.Angles(rx, ry, rz)."""
    ry = math.asin(max(-1.0, min(1.0, m[0, 2])))
    if abs(m[0, 2]) < 0.99999:
        rx, rz = math.atan2(-m[1, 2], m[2, 2]), math.atan2(-m[0, 1], m[0, 0])
    else:  # gimbal lock: put it all on x
        rx, rz = math.atan2(m[2, 1], m[1, 1]), 0.0
    return [math.degrees(rx), math.degrees(ry), math.degrees(rz)]


def qangle(a, b):  # degrees between two unit quats
    return math.degrees(2 * math.acos(min(1.0, abs(float(np.dot(a, b))))))


def slerp(a, b, t):
    d = float(np.dot(a, b))
    if d < 0:
        b, d = -b, -d
    if d > 0.9995:
        return unit(a + (b - a) * t)
    th = math.acos(d)
    return (math.sin((1 - t) * th) * a + math.sin(t * th) * b) / math.sin(th)


def load(path):
    z = np.load(path)
    P, G = np.asarray(z["posed_joints"], float), np.asarray(z["global_rot_mats"], float)
    if P.ndim == 4:  # (1, T, J, 3): one sample
        P, G = P[0], G[0]
    if P.shape[1] != 77:
        sys.exit(f"expected the SOMA 77-joint skeleton, got {P.shape[1]} joints (use a Kimodo-SOMA model)")
    return P, G


def retarget(P, G, a):
    """Per frame: { part: 3x3 local rotation }, hip offset (studs, Roblox axes)."""
    T = len(P)
    # Roblox basis from frame 0: up = world +Y (Kimodo is Y-up), right = hip line, back = right x up
    up = np.array([0.0, 1.0, 0.0])
    right = P[0, J["RightLeg"]] - P[0, J["LeftLeg"]]
    right = unit(right - up * np.dot(right, up))
    if a.face:
        f = math.radians(a.face)
        right = np.array([[math.cos(f), 0, math.sin(f)], [0, 1, 0], [-math.sin(f), 0, math.cos(f)]]) @ right
    B = np.stack([right, up, np.cross(right, up)])  # rows: SOMA world -> Roblox (x right, y up, z back)
    Q = {}
    for part, j, c, rest in PARTS:
        # the bone's direction at SOMA rest (identity) = its offset in the joint's own frame
        s = G[0, J[j]].T @ (P[0, J[c]] - P[0, J[j]])
        Q[part] = align(unit(B @ s), np.array(rest, float))
    scale = R15_LEG / (np.linalg.norm(P[0, J["RightShin"]] - P[0, J["RightLeg"]]) +
                       np.linalg.norm(P[0, J["RightFoot"]] - P[0, J["RightShin"]]))
    ankle_floor = min(P[:, J["RightFoot"], 1].min(), P[:, J["LeftFoot"], 1].min())
    stand = ankle_floor + R15_LEG / scale  # hips height of a straight-legged stance
    frames = []
    for t in range(T):
        W = {part: B @ G[t, J[j]] @ B.T @ Q[part].T for part, j, c, rest in PARTS}
        local = {}
        for part, *_ in PARTS:
            p = PARENT[part]
            m = W[part] if p is None else W[p].T @ W[part]
            local[part] = scale_rot(m, a.amp) if a.amp != 1 else m
        hip = P[t, J["Hips"]] - P[0, J["Hips"]]
        off = B @ hip * scale
        off[1] = (P[t, J["Hips"], 1] - stand) * scale
        if a.root == "inplace":
            off[0] = off[2] = 0.0
        frames.append((local, off))
    return frames, B, scale


def auto_strike(P, fps):
    """The fastest hand/foot (relative to the chest): the frame it is farthest out around its speed peak."""
    chest = P[:, J["Chest"]]
    best = None
    for e in EFFECTORS:
        rel = P[:, J[e]] - chest
        v = np.linalg.norm(np.diff(rel, axis=0), axis=1) * fps
        i = int(v.argmax())
        if best is None or v[i] > best[0]:
            best = (v[i], e, i, rel)
    _, e, i, rel = best
    lo, hi = max(0, i - int(0.1 * fps)), min(len(P) - 1, i + int(0.25 * fps))
    reach = np.linalg.norm(rel[lo:hi + 1], axis=1)
    return lo + int(reach.argmax()), e


def thin(qs, offs, tol, max_keys, must):
    """Keyframe indices: start/end/must, then the worst-fitting frame until every part is within tol degrees."""
    T = len(offs)
    keys = sorted({0, T - 1, *[m for m in must if 0 <= m < T]})
    while len(keys) < max_keys:
        worst, wi = 0.0, None
        for a, b in zip(keys, keys[1:]):
            for i in range(a + 1, b):
                u = (i - a) / (b - a)
                err = max(qangle(slerp(qs[p][a], qs[p][b], u), qs[p][i]) for p in qs)
                err = max(err, float(np.linalg.norm(offs[a] + (offs[b] - offs[a]) * u - offs[i])) * 30)  # 1 stud = 30 deg
                if err > worst:
                    worst, wi = err, i
        if wi is None or worst <= tol:
            break
        keys = sorted(keys + [wi])
    return keys


def lua_num(x):
    s = f"{x:.1f}" if abs(x) >= 0.05 else "0"
    return s[:-2] if s.endswith(".0") else s


def build(a):
    P, G = load(a.npz)
    fps = a.fps
    i0 = int(round((a.start or 0) * fps))
    i1 = len(P) if a.end is None else min(len(P), int(round(a.end * fps)) + 1)
    P, G = P[i0:i1], G[i0:i1]
    if len(P) < 2:
        sys.exit("clip is empty after trimming")
    frames, _, _ = retarget(P, G, a)
    parts = [p for p, *_ in PARTS if not a.upper or p in UPPER]
    qs = {}
    for p in parts:
        q = to_quat(np.array([f[0][p] for f in frames]))
        for i in range(1, len(q)):  # keep one hemisphere so slerp takes the short way
            if np.dot(q[i], q[i - 1]) < 0:
                q[i] = -q[i]
        qs[p] = q
    offs = np.array([f[1] for f in frames]) if not a.upper else np.zeros((len(frames), 3))
    strike_i, effector = None, None
    if a.strike == "auto":
        strike_i, effector = auto_strike(P, fps)
    elif a.strike != "none":
        strike_i = int(round(float(a.strike) * a.speed * fps))
    keys = thin(qs, offs, a.tol, a.max_keys, [strike_i] if strike_i is not None else [])
    dt = 1 / (fps * a.speed)
    out = []
    for i in keys:
        pose = {}
        for p in parts:
            v = euler_xyz(frames[i][0][p])
            if p == "LowerTorso" and not a.upper:
                v += list(frames[i][1])
            pose[p] = v
        out.append((i * dt, pose))
    clip = {"loop": a.loop, "priority": a.priority or ("Core" if a.loop else "Action"),
            "strike": None if strike_i is None else round(strike_i * dt, 3), "keys": out,
            "length": round((len(P) - 1) * dt, 3), "effector": effector}
    return clip


def to_lua(name, clip, args_line):
    head = [f'rig = "R15"', f'priority = "{clip["priority"]}"', 'ease = "Linear"', 'source = "kimodo"']
    if clip["loop"]:
        head.insert(1, "loop = true")
    if clip["strike"] is not None:
        head.append(f'strike = {clip["strike"]}')
    head.append(f'length = {clip["length"]}')
    lines = [f"-- kimodo:{name}", f"-- {args_line}", f"C.{name} = {{ {', '.join(head)}, keys = {{"]
    for t, pose in clip["keys"]:
        body = ", ".join(f"{p} = {{ {', '.join(lua_num(x) for x in v)} }}" for p, v in pose.items())
        lines.append(f"\t{{ t = {t:.3f}, pose = {{ {body} }} }},")
    lines += ["} }", f"-- /kimodo:{name}"]
    return "\n".join(lines) + "\n"


HEADER = """-- Clips made by tools/kimodo_to_clip.py on this PC (gitignored): AnimClips merges them over its own as a STUDIO-ONLY
-- preview (built at runtime, never the uploaded id). When one looks right, send kimodo-out/<Name>.npz + .args.json
-- so it can be converted into AnimClips.lua and uploaded for the live game.
local C = {}

return C
"""


def write_block(path, name, block):
    text = open(path, encoding="utf-8").read() if os.path.exists(path) else HEADER
    pat = re.compile(rf"-- kimodo:{re.escape(name)}\n.*?-- /kimodo:{re.escape(name)}\n", re.S)
    if pat.search(text):
        text = pat.sub(lambda _: block, text)
    else:
        idx = text.rfind("\nreturn C")
        if idx < 0:
            sys.exit(f"{path}: no 'return C' to insert before")
        text = text[:idx + 1] + block + "\n" + text[idx + 1:]
    open(path, "w", encoding="utf-8", newline="\n").write(text)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("npz")
    ap.add_argument("--name", required=True)
    ap.add_argument("--out", default=os.path.join("src", "shared", "Config", "AnimClipsLocal.lua"))
    ap.add_argument("--fps", type=float, default=30)
    ap.add_argument("--start", type=float)
    ap.add_argument("--end", type=float)
    ap.add_argument("--speed", type=float, default=1.0)
    ap.add_argument("--amp", type=float, default=1.0)
    ap.add_argument("--strike", default="auto")
    ap.add_argument("--root", choices=["inplace", "keep"], default="inplace")
    ap.add_argument("--upper", action="store_true")
    ap.add_argument("--loop", action="store_true")
    ap.add_argument("--priority", choices=["Core", "Idle", "Movement", "Action"])
    ap.add_argument("--face", type=float, default=0)
    ap.add_argument("--tol", type=float, default=3.0)
    ap.add_argument("--max-keys", dest="max_keys", type=int, default=40)
    a = ap.parse_args(argv)
    if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", a.name):
        sys.exit("--name must be a Lua identifier (letters, digits, _)")
    clip = build(a)
    args = {k: v for k, v in vars(a).items() if k not in ("npz", "out")}
    write_block(a.out, a.name, to_lua(a.name, clip, "kimodo_to_clip " + json.dumps(args)))
    with open(os.path.splitext(a.npz)[0] + ".args.json", "w", encoding="utf-8") as f:
        json.dump(args, f, indent=1)
    print(f"{a.name}: {len(clip['keys'])} keys, {clip['length']} s, strike {clip['strike']} "
          f"({clip['effector'] or '-'}) -> {a.out}")


if __name__ == "__main__":
    main()
