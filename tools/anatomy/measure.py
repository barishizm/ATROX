import bpy, re
from mathutils import Vector, kdtree
sc = bpy.data.scenes["ATROX"]
M = [o for o in sc.objects if o.type == "MESH"]
def verts(objs): return [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
arm = [o for o in M if o.get("group") in ("biceps", "triceps", "forearms") or re.search(r"brachialis|coracobrachialis", o.name)]
torso = [o for o in M if o.get("group") in ("lats", "abdominals", "chest") or re.search(r"serratus anterior", o.get("ta_name",""), re.I)]
for side, sgn in (("l", 1), ("r", -1)):
    tv = [v for v in verts([o for o in torso]) if v.x * sgn > 0]
    kd = kdtree.KDTree(len(tv)); [kd.insert(v, i) for i, v in enumerate(tv)]; kd.balance()
    av = [v for v in verts([o for o in arm if o.get("side") == side])]
    for z0, z1, label in ((1.15, 1.30, "upper arm"), (1.00, 1.15, "elbow"), (0.85, 1.00, "forearm")):
        d = min((kd.find(v)[2] for v in av if z0 <= v.z < z1), default=None)
        print("CLEAR", side, label, round(d * 1000, 1) if d is not None else None, "mm")
top = max((o.matrix_world @ v.co).z for o in M for v in o.data.vertices)
h = [o for o in M if o.name == "skin_head"][0]
hv = [h.matrix_world @ v.co for v in h.data.vertices]
chin = min(v.z for v in hv if v.y < -0.06)
print("STATURE", round(top, 4), "CHIN", round(chin, 4), "HEADS", round(top / (top - chin), 2))
sh = [o for o in M if o.get("group") == "shoulders"]; xs = [abs((o.matrix_world @ v.co).x) for o in sh for v in o.data.vertices]
print("BIDELTOID", round(2 * max(xs), 3))
