"""Self-check for tools/kimodo_to_clip.py without Kimodo: a fake SOMA motion (random joint turns, two different rest
poses) is retargeted, then the R15 chain is rebuilt from the written Euler angles and every part must point where the
mocap bone points.   python3 tools/test_kimodo_to_clip.py"""
import math, os, sys, tempfile
import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import kimodo_to_clip as K

PARENTS = {"Hips": None}  # the joints the converter reads, parented as in the real skeleton
CHAIN = [("Spine1", "Hips"), ("Spine2", "Spine1"), ("Chest", "Spine2"), ("Neck1", "Chest"), ("Neck2", "Neck1"),
         ("Head", "Neck2"), ("HeadEnd", "Head"), ("RightShoulder", "Chest"), ("RightArm", "RightShoulder"),
         ("RightForeArm", "RightArm"), ("RightHand", "RightForeArm"), ("RightHandMiddle1", "RightHand"),
         ("LeftShoulder", "Chest"), ("LeftArm", "LeftShoulder"), ("LeftForeArm", "LeftArm"), ("LeftHand", "LeftForeArm"),
         ("LeftHandMiddle1", "LeftHand"), ("RightLeg", "Hips"), ("RightShin", "RightLeg"), ("RightFoot", "RightShin"),
         ("RightToeBase", "RightFoot"), ("LeftLeg", "Hips"), ("LeftShin", "LeftLeg"), ("LeftFoot", "LeftShin"),
         ("LeftToeBase", "LeftFoot")]
for c, p in CHAIN:
    PARENTS[c] = p


def rest_offsets(apose):
    """Offsets in the parent's frame; Kimodo is Y-up and faces +Z, so the right side is -X."""
    arm = np.array([-1, -1, 0]) / math.sqrt(2) if apose else np.array([-1.0, 0, 0])
    o = {"Spine1": [0, .1, 0], "Spine2": [0, .12, 0], "Chest": [0, .12, 0], "Neck1": [0, .2, 0], "Neck2": [0, .05, 0],
         "Head": [0, .05, 0], "HeadEnd": [0, .18, 0], "RightShoulder": [-.05, .15, 0], "RightArm": [-.13, 0, 0],
         "RightForeArm": arm * .28, "RightHand": arm * .25, "RightHandMiddle1": arm * .09,
         "RightLeg": [-.1, -.05, 0], "RightShin": [0, -.42, 0], "RightFoot": [0, -.4, 0], "RightToeBase": [0, -.06, .13]}
    for k in list(o):
        if k.startswith("Right"):
            v = np.array(o[k], float)
            o["Left" + k[5:]] = [-v[0], v[1], v[2]]
    return {k: np.array(v, float) for k, v in o.items()}


def rot(axis, deg):
    axis = K.unit(np.array(axis, float))
    return K.from_quat(np.array([math.cos(math.radians(deg) / 2), *(axis * math.sin(math.radians(deg) / 2))]))


def fake_motion(apose, T=24, seed=1):
    rng = np.random.default_rng(seed)
    off = rest_offsets(apose)
    order = ["Hips"] + [c for c, _ in CHAIN]
    turns = {n: [rng.normal(size=3), rng.uniform(-70, 70)] for n in order}
    P, G = np.zeros((T, 77, 3)), np.tile(np.eye(3), (T, 77, 1, 1))
    for t in range(T):
        k = t / (T - 1)
        for n in order:
            local = rot(turns[n][0], turns[n][1] * k) if t else np.eye(3)  # frame 0 = rest (Kimodo starts standing)
            p = PARENTS[n]
            if p is None:
                G[t, K.J[n]], P[t, K.J[n]] = local, [0, 0.95 + 0.1 * k, 0.3 * k]
            else:
                G[t, K.J[n]] = G[t, K.J[p]] @ local
                P[t, K.J[n]] = P[t, K.J[p]] + G[t, K.J[p]] @ off[n]
    return P, G


def check(apose):
    P, G = fake_motion(apose)
    d = tempfile.mkdtemp()
    npz = os.path.join(d, "Fake.npz")
    np.savez(npz, posed_joints=P[None], global_rot_mats=G[None])
    out = os.path.join(d, "Clips.lua")
    args = K.argparse.Namespace(npz=npz, name="Fake", out=out, fps=30, start=None, end=None, speed=1.0, amp=1.0,
                                strike="none", root="keep", upper=False, loop=False, priority=None, face=0, tol=0.5,
                                max_keys=999)
    frames, B, scale = K.retarget(P, G, args)
    worst = 0.0
    for t, (local, off) in enumerate(frames):
        # rebuild world rotations from the written Euler angles (as Roblox would) and compare bone directions
        W = {}
        for part, j, c, rest in K.PARTS:
            ex, ey, ez = (math.radians(x) for x in K.euler_xyz(local[part]))
            m = rot([1, 0, 0], math.degrees(ex)) @ rot([0, 1, 0], math.degrees(ey)) @ rot([0, 0, 1], math.degrees(ez))
            p = K.PARENT[part]
            W[part] = m if p is None else W[p] @ m
            want = K.unit(B @ (P[t, K.J[c]] - P[t, K.J[j]]))
            got = W[part] @ np.array(rest, float)
            worst = max(worst, math.degrees(math.acos(max(-1, min(1, float(want @ got))))))
    assert worst < 0.1, f"bone direction off by {worst:.3f} deg (apose={apose})"
    # the whole tool path: thinning + Lua block (written twice: the second run must replace, not add)
    clip = K.build(args)
    K.write_block(out, "Fake", K.to_lua("Fake", clip, "test"))
    K.write_block(out, "Fake", K.to_lua("Fake", clip, "test"))
    text = open(out).read()
    assert text.count("C.Fake = ") == 1 and text.rstrip().endswith("return C"), text[-200:]
    return worst, len(clip["keys"])


def check_forward_punch():
    """Right arm raised straight ahead in Kimodo (+Z) must be a +90 forward swing (rx) on RightUpperArm."""
    P, G = fake_motion(False, T=2, seed=0)
    off = rest_offsets(False)
    # rebuild frame 1 = rest with the right arm turned to point forward (+Z): -X -> +Z is +90 about Y
    for n in ["Hips"] + [c for c, _ in CHAIN]:
        p = PARENTS[n]
        local = rot([0, 1, 0], 90) if n == "RightArm" else np.eye(3)
        G[1, K.J[n]] = local if p is None else G[1, K.J[p]] @ local
        P[1, K.J[n]] = P[0, K.J[n]] if p is None else P[1, K.J[p]] + G[1, K.J[p]] @ off[n]
        G[0, K.J[n]] = np.eye(3) if p is None else G[0, K.J[p]]
        P[0, K.J[n]] = P[0, K.J[n]] if p is None else P[0, K.J[p]] + off[n]
    args = K.argparse.Namespace(face=0, amp=1.0, root="inplace")
    frames, B, _ = K.retarget(P, G, args)
    arm = frames[1][0]["RightUpperArm"] @ np.array(K.DOWN, float)
    assert np.allclose(arm, [0, 0, -1], atol=1e-6), arm  # Roblox forward
    rest_arm = frames[0][0]["RightUpperArm"] @ np.array(K.DOWN, float)
    assert np.allclose(rest_arm, [1, 0, 0], atol=1e-6), rest_arm  # T-pose right arm = out to Roblox +X


if __name__ == "__main__":
    check_forward_punch()
    for apose in (False, True):
        w, n = check(apose)
        print(f"rest {'A' if apose else 'T'}-pose: worst bone error {w:.4f} deg, {n} keys")
    print("ok")
