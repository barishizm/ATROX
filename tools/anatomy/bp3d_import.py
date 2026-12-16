# Stage 0 (BodyParts3D source): turn the BodyParts3D 3.0 OBJ release (CC BY 4.0) into a .blend laid out like the
# Z-Anatomy file, so build.py and every later stage run unchanged.
#  - selects the muscular and skeletal systems, the skin, the eyeballs and the laryngeal/airway parts of the neck
#  - converts mm to metres with ONE uniform scale (stature 1.7085 m, sole on z = 0, midline on x = 0), so no part
#    of the anatomy is resized relative to another
#  - names parts in the "Name muscle.l/.r" form build.py expects (FMA name kept in ta_name / fma_id)
#  - splits the skin into head, hand and foot patches for the skin caps
# Run: blender -b --factory-startup --python bp3d_import.py -- <bp3d_dir> <out.blend>
import bpy, bmesh, sys, os, re, glob, collections, time
import numpy as np
argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], argv[1]
t0 = time.time()
names = {}
for l in open(os.path.join(SRC, "pl30.txt"), encoding="utf-8"):
    p = l.rstrip("\n").split("\t")
    if len(p) >= 2: names[p[0]] = p[1]
par = collections.defaultdict(set)
for r in [l.rstrip("\n").split("\t") for l in open(os.path.join(SRC, "conventional_part_of.txt"), encoding="utf-8")][1:]:
    if len(r) >= 4: par[r[2]].add(r[0])
def anc(i, seen=None):
    seen = set() if seen is None else seen
    for p in par.get(i, ()):
        if p not in seen: seen.add(p); anc(p, seen)
    return seen
OBJDIR = os.path.join(SRC, "BodyParts3D_3.0_obj_95")
files = {os.path.basename(f)[:-4]: f for f in glob.glob(os.path.join(OBJDIR, "*.obj"))}
NECK = {"trachea": "Trachea", "thyroid cartilage": "Thyroid cartilage", "cricoid cartilage": "Cricoid cartilage", "thyroid gland": "Thyroid gland"}
def system(i):
    A = {names.get(a, "") for a in anc(i)}
    if names[i] in NECK: return "neck"
    if names[i] == "skin": return "skin"
    if names[i] == "eyeball": return "eye"
    if "muscular system" in A: return "muscle"
    if "skeletal system" in A: return "bone"
    return None
TENDONISH = re.compile(r"muscle|tendon|tract|aponeuros|linea|retinacul|fascia|sheath| of |^part", re.I)
def ta_like(n, sysname):
    side = ""
    m = re.search(r"\b(left|right)\b ?", n)
    if m:
        side = ".l" if m.group(1) == "left" else ".r"; n = (n[:m.start()] + n[m.end():]).strip()
    n = re.sub(r"\s+", " ", n)
    if sysname == "muscle" and not TENDONISH.search(n): n += " muscle"
    return n[:1].upper() + n[1:] + side

# ---------- frame: one uniform scale and a translation ----------
sel = {i: system(i) for i in files}
sel = {i: s for i, s in sel.items() if s}
def load_v(path):
    vs = [l.split()[1:4] for l in open(path) if l.startswith("v ")]
    return np.array(vs, dtype=float)
skinV = load_v(files[next(i for i, s in sel.items() if s == "skin")])
lo, hi = skinV.min(0), skinV.max(0)
STATURE = 1.7085
S = STATURE / (hi[2] - lo[2])   # metres per BodyParts3D millimetre
T = np.array([-(lo[0] + hi[0]) / 2 * S, -(lo[1] + hi[1]) / 2 * S - 0.0055, -lo[2] * S])
print("FRAME scale %.6f m/mm  translate %s" % (S, np.round(T, 4)))

for s in list(bpy.data.objects): bpy.data.objects.remove(s)
colls = {"muscle": "4: Muscular system", "bone": "1: Skeletal system", "eye": "7: Nervous system & Sense organs",
         "skin": "9: Regions of human body", "neck": "Neck fill"}
C = {}
for k, n in colls.items():
    c = bpy.data.collections.new(n); bpy.context.scene.collection.children.link(c); C[k] = c

def make(name, V, F, coll, props):
    me = bpy.data.meshes.new(name); me.from_pydata(V.tolist(), [], F); me.update()
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = True
    ob = bpy.data.objects.new(name, me); coll.objects.link(ob)
    for k, v in props.items(): ob[k] = v
    return ob

def load_obj(path):
    V, F = [], []
    for l in open(path):
        if l.startswith("v "): V.append(l.split()[1:4])
        elif l.startswith("f "): F.append([int(t.split("/")[0]) - 1 for t in l.split()[1:]])
    return np.array(V, dtype=float) * S + T, F

counts = collections.Counter(); used = set()
for i, s in sorted(sel.items()):
    V, F = load_obj(files[i])
    if s == "skin":
        skin = (V, F); continue
    nm = NECK.get(names[i]) or ("Sclera.l" if s == "eye" else ta_like(names[i], s))
    if nm in used: nm = nm + " " + i
    used.add(nm)
    make(nm, V, F, C[s], {"fma_id": i, "fma_name": names[i]})
    counts[s] += 1

# ---------- skin patches for the caps ----------
V, F = skin
def components(faces):
    # the skin comes as separate triangle runs with duplicated vertices: weld by position before grouping
    _, canon = np.unique(np.round(V / 1e-5).astype(np.int64), axis=0, return_inverse=True)
    canon = canon.ravel()
    parent = {}
    def find(x):
        while parent.setdefault(x, x) != x:
            parent[x] = parent[parent[x]]; x = parent[x]
        return x
    for f in faces:
        r = find(canon[f[0]])
        for j in f[1:]: parent[find(canon[j])] = r
    groups = collections.defaultdict(list)
    for f in faces: groups[find(canon[f[0]])].append(f)
    return list(groups.values())
def part(name, keep, accept=None):
    """accept(centroid, n_faces) filters the connected pieces of the cut, e.g. to drop a sliver of thigh skin."""
    k = keep(V)
    faces = [f for f in F if all(k[j] for j in f)]
    if accept:
        faces = [f for g in components(faces) if accept(V[[j for f in g for j in f]].mean(0), len(g)) for f in g]
    used_v = sorted({j for f in faces for j in f}); remap = {o: n for n, o in enumerate(used_v)}
    ob = make(name, V[used_v], [[remap[j] for j in f] for f in faces], C["skin"], {"fma_id": "FMA7163", "fma_name": "skin"})
    # the cap stage thickens the skin inward, so its normals must face out of the body
    me = ob.data; bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    c = sum((v.co for v in bm.verts), __import__("mathutils").Vector()) / max(1, len(bm.verts))
    out = sum((f.normal.dot(f.calc_center_median() - c) for f in bm.faces))
    if out < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
# head: everything above a plane rising from under the chin (z 1.47) to the nape (z 1.55), so the back of the neck
# shows its muscles instead of a skin collar
part("Skin of head", lambda v: v[:, 2] > np.maximum(1.4705, 1.4705 + 0.6 * (v[:, 1] + 0.06)), accept=lambda c, n: n > 200)
part("Skin of hand.l", lambda v: (v[:, 2] < 0.86) & (v[:, 0] > 0.17), accept=lambda c, n: abs(c[0]) > 0.20)
part("Skin of hand.r", lambda v: (v[:, 2] < 0.86) & (v[:, 0] < -0.17), accept=lambda c, n: abs(c[0]) > 0.20)
part("Skin of foot.l", lambda v: (v[:, 2] < 0.0995) & (v[:, 0] > 0))
part("Skin of foot.r", lambda v: (v[:, 2] < 0.0995) & (v[:, 0] <= 0))
# Bring muscles and bones to about the polygon density of the Z-Anatomy master (collapse decimation, shape kept).
RATIO = float(os.environ.get("BP3D_RATIO", "0.12"))
dec = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Skin of") and len(o.data.polygons) > 600]
for o in dec:
    m = o.modifiers.new("dec", "DECIMATE"); m.ratio = max(RATIO, 600 / len(o.data.polygons)); m.use_collapse_triangulate = True
dg = bpy.context.evaluated_depsgraph_get()
for o in dec:
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg); o.modifiers.clear()
    old = o.data; o.data = me; me.name = old.name; bpy.data.meshes.remove(old)
    for p in me.polygons: p.use_smooth = True
print("IMPORTED", dict(counts), "polys", sum(len(o.data.polygons) for o in bpy.data.objects), round(time.time() - t0, 1), "s")
bpy.context.scene["source"] = "BodyParts3D 3.0 (2011-09-15), CC BY 4.0, uniform scale %.6f" % S
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print("SAVED", OUT)
