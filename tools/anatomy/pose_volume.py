# Stage 1b: A-pose and athletic soft-tissue volume, both as smooth deformation fields over the whole body,
# so no muscle is moved or scaled on its own and every attachment on bone stays where it is.
#
# A-pose: glenohumeral abduction of each arm about the fitted centre of the humeral head. Bones are rigid
#   (humerus, radius, ulna: full angle; everything else: still). Soft tissue gets a per-vertex weight from
#   inverse-square distance to the moving and the still bones, which is linear-blend skinning with weights that
#   follow the anatomy: pectoralis, latissimus and deltoid stretch from their fixed origin to their moving
#   insertion; arm muscles and the hand cap move rigidly.
# Volume: every soft-tissue vertex moves away from the bone under it by k(p) x its distance to that bone
#   (a blurred, continuous field, so neighbouring muscles move together).
#   Tissue on the bone (attachments, periosteum, tendons on bone) does not move; superficial bellies thicken most,
#   so the layer order of muscles is kept. k is a smooth body-region field (shoulders, chest, back, arms, thighs
#   high; abdomen front low for a V-taper; zero at the head, hand and foot caps).
# Run: blender -b in.blend --python pose_volume.py -- <out.blend> [ABDUCT_DEG] [VOLUME_SCALE]
#   env ARM_G, BACK_G: regional gains for the arms and the posterior thorax (see below).
import bpy, sys, math, time, os
import numpy as np
from mathutils import Vector, kdtree
from mathutils.bvhtree import BVHTree
argv = sys.argv[sys.argv.index("--") + 1:]
OUT = argv[0]
THETA = math.radians(float(argv[1]) if len(argv) > 1 else 13.0)
VSCALE = float(argv[2]) if len(argv) > 2 else 1.0
t0 = time.time()
sc = bpy.data.scenes["ATROX"]
meshes = [o for o in sc.objects if o.type == "MESH"]
byid = {o["atrox_id"]: o for o in meshes}

def world(o):
    n = len(o.data.vertices); a = np.empty(n * 3); o.data.vertices.foreach_get("co", a)
    return a.reshape(n, 3) + np.array(o.location)
def put(o, w):
    o.data.vertices.foreach_set("co", (w - np.array(o.location)).ravel()); o.data.update()
def kd_of(objs):
    pts = np.concatenate([world(o) for o in objs]) if objs else np.zeros((0, 3))
    t = kdtree.KDTree(len(pts))
    for i, p in enumerate(pts): t.insert(p, i)
    t.balance(); return t, pts
def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

bones = [o for o in meshes if o["role"] == "bone"]
ARM_BONE = ("humerus", "radius", "ulna", "scaphoid", "lunate", "triquetr", "pisiform", "trapezi", "trapezoid", "capitate", "hamate", "metacarp", "phalan")
ARM_RIGID_GROUPS = {"biceps", "triceps", "forearms"}

# ---------------- A-pose ----------------
def sphere_fit(P):
    A = np.c_[2 * P, np.ones(len(P))]; b = (P ** 2).sum(1)
    c, *_ = np.linalg.lstsq(A, b, rcond=None); return c[:3], math.sqrt(c[3] + (c[:3] ** 2).sum())
report = {}
for side, sgn in (("l", -1.0), ("r", 1.0)):   # +x is the model's left; left arm turns by -theta about +y
    H = [o for o in bones if o["side"] == side and any(k in o["atrox_id"] for k in ARM_BONE)]
    R = [o for o in bones if o not in H]
    hum = next(o for o in H if o["atrox_id"].startswith("humerus"))
    hp = world(hum); top = hp[hp[:, 2] > hp[:, 2].max() - 0.035]
    J, rad = sphere_fit(top)
    kH, _ = kd_of(H); kR, _ = kd_of(R)
    def rot(P, ang):
        d = P - J; c, s = np.cos(ang), np.sin(ang)
        out = P.copy(); out[:, 0] = J[0] + d[:, 0] * c + d[:, 2] * s; out[:, 2] = J[2] - d[:, 0] * s + d[:, 2] * c
        return out
    moved = 0
    for o in meshes:
        P = world(o)
        if o in H:
            put(o, rot(P, np.full(len(P), sgn * THETA))); moved += 1; continue
        if o["role"] == "bone": continue
        on_side = (P[:, 0] > 0.03) if side == "l" else (P[:, 0] < -0.03)
        if not on_side.any(): continue
        c = P.mean(0)
        distal = c[2] < J[2] - 0.15 and kH.find(c)[2] < kR.find(c)[2]   # forearm/hand tissue (e.g. palmar aponeurosis)
        if (o.get("group") == "forearms" and o["side"] == side) or o["atrox_id"] == "skin_hand_" + side or (distal and o["role"] != "skin"):
            w = np.ones(len(P))
        elif o["role"] == "skin":
            continue
        else:
            w = np.zeros(len(P))
            for i in np.nonzero(on_side & (P[:, 2] > 0.80))[0]:
                dh = kH.find(P[i])[2]; dr = kR.find(P[i])[2]
                ih, ir = 1 / max(dh, 1e-4) ** 2, 1 / max(dr, 1e-4) ** 2
                w[i] = ih / (ih + ir)
            if (o.get("group") in ARM_RIGID_GROUPS or o["atrox_id"].startswith("deltoid")) and o["side"] == side:
                # upper-arm bellies move with the humerus; their origins near the joint keep the blended weight
                w = np.maximum(w, ss(0.03, 0.09, J[2] - P[:, 2]))
            # the blend acts around the shoulder only; tissue far from the joint (head, hips, belly) never follows the arm
            w = w * ss(0.30, 0.20, np.linalg.norm(P - J, axis=1)) if not ((o.get("group") in ARM_RIGID_GROUPS) and o["side"] == side) else w
            if w.max() < 0.02: continue
        put(o, rot(P, sgn * THETA * w)); moved += 1
    report[side] = {"joint": [round(float(x), 4) for x in J], "head_r": round(rad, 4), "objects": moved}
print("APOSE", math.degrees(THETA), report, round(time.time() - t0, 1), "s")

# ---------------- athletic volume ----------------
bones = [o for o in meshes if o["role"] == "bone"]
kB, BP = kd_of(bones)
caps = [o for o in meshes if o["role"] == "skin"]
cv, cf = [], []
for o in caps:
    P = world(o); base = len(cv); cv += [Vector(p) for p in P]
    cf += [[base + v for v in p.vertices] for p in o.data.polygons]
capbvh = BVHTree.FromPolygons(cv, cf)
ZK = np.array([[0.00, 0.10], [0.30, 0.13], [0.55, 0.17], [0.80, 0.18], [0.95, 0.15], [1.10, 0.20], [1.25, 0.25], [1.38, 0.22], [1.44, 0.10], [1.48, 0.0]])
K = 6
DIP_Z, DIP_K, DIP_S = float(os.environ.get("DIP_Z", "0.81")), float(os.environ.get("DIP_K", "0.55")), float(os.environ.get("DIP_S", "0.035"))
# The direction-and-distance field "away from the bone" is sampled on a 1.5 cm grid and Gaussian-blurred, so
# neighbouring muscles always move together and no new gap opens between them. Per vertex it is scaled by
# k(p), a fade near the caps and a fade on the bone surface (distance to bone is continuous), so attachments stay put.
soft = [o for o in meshes if o["role"] not in ("bone", "skin")]
allP = np.concatenate([world(o) for o in soft])
H = 0.015; lo = allP.min(0) - 3 * H; hi = allP.max(0) + 3 * H
shape = np.ceil((hi - lo) / H).astype(int) + 1
gx, gy, gz = [lo[a] + H * np.arange(shape[a]) for a in range(3)]
G = np.zeros(tuple(shape) + (3,))
for ix, x in enumerate(gx):
    for iy, y in enumerate(gy):
        for iz, z in enumerate(gz):
            p = (x, y, z); nn = kB.find_n(p, K)
            ws = np.array([1 / max(d, 1e-4) ** 2 for _, _, d in nn]); bs = BP[[j for _, j, _ in nn]]
            G[ix, iy, iz] = np.array(p) - (ws[:, None] * bs).sum(0) / ws.sum()
kern = np.exp(-0.5 * (np.arange(-3, 4) / 1.3) ** 2); kern /= kern.sum()
for ax in range(3):
    pad = [(0, 0)] * 4; pad[ax] = (3, 3); Gp = np.pad(G, pad, mode="edge"); acc = np.zeros_like(G)
    for t, wgt in enumerate(kern):
        sl = [slice(None)] * 4; sl[ax] = slice(t, t + G.shape[ax]); acc += wgt * Gp[tuple(sl)]
    G = acc
def field(P):
    f = (P - lo) / H; i0 = np.clip(np.floor(f).astype(int), 0, shape - 2); t = f - i0
    out = np.zeros_like(P)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (t[:, 0] if dx else 1 - t[:, 0]) * (t[:, 1] if dy else 1 - t[:, 1]) * (t[:, 2] if dz else 1 - t[:, 2])
                out += w[:, None] * G[i0[:, 0] + dx, i0[:, 1] + dy, i0[:, 2] + dz]
    return out
print("VOLUME grid", tuple(shape), round(time.time() - t0, 1), "s")
# Regional gains on top of the height profile, both smooth functions of position so neighbouring muscles still move
# together (no per-object scaling):
#   ARM_G: upper arm, elbow and forearm. Weight = inverse-square share of the arm bones (humerus, radius, ulna) against
#     every other bone, the same blend the A-pose uses, so the deltoid and the arm bellies fill out while the chest and
#     the back next to the shoulder only follow part of the way.
#   BACK_G: the posterior thorax (trapezius, latissimus, rhomboids, the back of the deltoid): behind the coronal plane
#     between the lower ribs and the base of the neck, faded out over the arms so they are not boosted twice.
ARM_G, BACK_G = float(os.environ.get("ARM_G", "0.9")), float(os.environ.get("BACK_G", "0.7"))
arm_bones = [o for o in bones if any(o["atrox_id"].startswith(k) for k in ("humerus", "radius", "ulna"))]
kA, _ = kd_of(arm_bones); kO, _ = kd_of([o for o in bones if o not in arm_bones])
def arm_share(P):
    out = np.empty(len(P))
    for i, p in enumerate(P):
        ia, io = 1 / max(kA.find(p)[2], 1e-4) ** 2, 1 / max(kO.find(p)[2], 1e-4) ** 2
        out[i] = ia / (ia + io)
    return out
for o in soft:
    P = world(o)
    k = np.interp(P[:, 2], ZK[:, 0], ZK[:, 1])
    wa = ss(0.35, 0.75, arm_share(P))
    wb = ss(-0.02, 0.06, P[:, 1]) * ss(1.02, 1.12, P[:, 2]) * ss(1.50, 1.40, P[:, 2]) * (1 - wa)
    k = k * (1 + ARM_G * wa + BACK_G * wb)
    # V-taper: the front of the abdomen and the waist stay lean
    belly = ss(0.0, -0.07, P[:, 1]) * ss(0.90, 0.97, P[:, 2]) * ss(1.24, 1.16, P[:, 2]) * ss(0.16, 0.10, np.abs(P[:, 0]))
    k = k * (1 - 0.85 * belly)
    # Fill the dip on the outer thigh just below the greater trochanter, so the hip-to-thigh outline runs smooth
    # (the source has no gluteal aponeurosis or subcutaneous fat there). Lateral surface only, arms excluded.
    # The iliotibial tract glides over the trochanter (it is not attached there), so this fill ignores the on-bone fade.
    dip = np.zeros(len(P))
    if o.get("group") not in ARM_RIGID_GROUPS:
        dip = DIP_K * np.exp(-0.5 * ((P[:, 2] - DIP_Z) / DIP_S) ** 2) * ss(0.09, 0.135, np.abs(P[:, 0])) * ss(0.20, 0.18, np.abs(P[:, 0]))
    fade = np.ones(len(P)); onbone = np.ones(len(P))
    for i, p in enumerate(P):
        hit = capbvh.find_nearest(p, 0.06)
        if hit[0] is not None: fade[i] = float(ss(0.004, 0.06, hit[3]))
        onbone[i] = float(ss(0.0015, 0.012, kB.find(p)[2]))
    put(o, P + (VSCALE * (k * onbone + dip) * fade)[:, None] * field(P))
print("VOLUME done", round(time.time() - t0, 1), "s")
sc["atrox_pose"] = "A-pose: glenohumeral abduction %.1f deg" % math.degrees(THETA)
sc["atrox_volume"] = "soft-tissue thickening field, scale %.2f, arm gain %.2f, back gain %.2f" % (VSCALE, ARM_G, BACK_G)
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print("SAVED", OUT, round(time.time() - t0, 1), "s")
