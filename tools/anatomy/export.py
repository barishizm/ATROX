# Stage 3: visibility pass, hierarchy empties, per-object decimation, USDZ export.
# Run: blender -b stage2.blend --python export.py -- <master_out.blend> <export_dir> <tri_budget>
import bpy, bmesh, sys, os, math, json, time
from mathutils import Vector
argv = sys.argv[sys.argv.index("--") + 1:]
MASTER, EDIR, BUDGET = argv[0], argv[1], int(argv[2])
os.makedirs(EDIR, exist_ok=True)
t0 = time.time()
sc = bpy.data.scenes["ATROX"]
meshes = [o for o in sc.objects if o.type == "MESH"]
for o in meshes:
    if o.name not in bpy.context.scene.collection.objects and bpy.context.scene != sc:
        pass
dg = bpy.context.evaluated_depsgraph_get() if bpy.context.scene == sc else sc.view_layers[0].depsgraph

# ---------- visibility: orthographic ray grids around the body ----------
mn = Vector((1e9,) * 3); mx = Vector((-1e9,) * 3)
for o in meshes:
    for c in o.bound_box:
        p = o.matrix_world @ Vector(c); mn = Vector(map(min, mn, p)); mx = Vector(map(max, mx, p))
ctr = (mn + mx) / 2
hits = {}
STEP = 0.006
views = [(az, el) for el in (-25, 0, 25) for az in range(0, 360, 30)] + [(0, 80), (0, -80)]
for az, el in views:
    a, e = math.radians(az), math.radians(el)
    d = -Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))  # looking toward the centre
    d.normalize()
    up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((0, 1, 0))
    right = d.cross(up).normalized(); up2 = right.cross(d).normalized()
    origin0 = ctr - d * 4
    nu, nv = int(0.8 / STEP), int(1.85 / STEP)
    for i in range(-nu // 2, nu // 2):
        for j in range(-nv // 2, nv // 2):
            org = origin0 + right * (i * STEP) + up2 * (j * STEP)
            ok, loc, n, idx, ob, m = sc.ray_cast(dg, org, d)
            if ok: hits[ob.name] = hits.get(ob.name, 0) + 1
print("VIS views", len(views), "objects hit", len(hits), round(time.time() - t0, 1), "s")

deep = bpy.data.collections.get("Deep_NotExported") or bpy.data.collections.new("Deep_NotExported")
root = bpy.data.collections["ATROX_Anatomy"]
if deep.name not in [c.name for c in root.children]: root.children.link(deep)
visible, hidden = [], []
for o in meshes:
    o["visible_hits"] = hits.get(o.name, 0)
score = {o["atrox_id"]: hits.get(o.name, 0) for o in meshes}
def mirror(i): return i[:-2] + ("_r" if i.endswith("_l") else "_l") if i[-2:] in ("_l", "_r") else i
for o in meshes:
    # left/right pairs are exported together so both sides stay anatomically consistent
    seen = max(score[o["atrox_id"]], score.get(mirror(o["atrox_id"]), 0))
    (visible if seen >= 4 else hidden).append(o)
# hidden objects stay in their anatomical collection; flag them and add a link to the review collection
for o in hidden:
    o["export"] = False
    if o.name not in deep.objects: deep.objects.link(o)
for o in visible: o["export"] = True
bpy.ops.wm.save_as_mainfile(filepath=MASTER, compress=True)
print("MASTER saved", MASTER, "visible", len(visible), "hidden", len(hidden))

# ---------- export scene: decimated copies under hierarchy empties ----------
# The master is on disk; free the clean names in this session so the export copies keep the stable IDs exactly.
for o in meshes:
    o.name = o.name + "__src"; o.data.name = o.data.name + "__src"
ex = bpy.data.scenes.new("ATROX_Export")
def tris(me): return sum(len(p.vertices) - 2 for p in me.polygons)
total = sum(tris(o.data) for o in visible)
ratio = min(1.0, BUDGET / total)
print("TRIS visible", total, "ratio", round(ratio, 4))
# ---------- muscle fibre normal map ----------
# One small tileable texture for every muscle. Each muscle gets UVs along its own principal axis, so the fibre
# stripes run lengthwise along the belly. TILE metres of surface map to one texture repeat.
import numpy as np
TILE = 0.03
def fibre_normal_png(path, n=512, seed=7):
    rng = np.random.default_rng(seed)
    fx = np.fft.fftfreq(n) * n; fy = np.fft.fftfreq(n) * n
    FX, FY = np.meshgrid(fx, fy)
    amp = np.exp(-(FX / 2.5) ** 2 - (FY / 18.0) ** 2) * (np.abs(FY) > 3)   # long along u, fine across v
    h = np.real(np.fft.ifft2(amp * np.exp(2j * np.pi * rng.random((n, n)))))
    h = (h - h.mean()) / h.std()
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
    s = 0.35
    N = np.dstack([-gx * s, -gy * s, np.ones_like(h)]); N /= np.linalg.norm(N, axis=2, keepdims=True)
    rgba = np.dstack([N * 0.5 + 0.5, np.ones((n, n))]).astype(np.float32)
    img = bpy.data.images.new("atrox_fibre_normal", n, n, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(rgba.ravel()); img.filepath_raw = path; img.file_format = "PNG"; img.save()
    return img
TEX_DIR = os.path.join(EDIR, "textures")
os.makedirs(TEX_DIR, exist_ok=True)
FIBRE = fibre_normal_png(os.path.join(TEX_DIR, "atrox_fibre_normal.png"))
def muscle_uvs(me):
    """Cylindrical UVs about the muscle's principal axis: u along the fibres, v around; an integer number of
    texture repeats around the circumference keeps the wrap seam invisible."""
    n = len(me.vertices); P = np.empty(n * 3); me.vertices.foreach_get("co", P); P = P.reshape(n, 3)
    c = P.mean(0); Q = P - c
    _, _, Vt = np.linalg.svd(Q, full_matrices=False); ax, e1, e2 = Vt[0], Vt[1], Vt[2]
    t = Q @ ax; a1, a2 = Q @ e1, Q @ e2
    ang = np.arctan2(a2, a1); r = np.sqrt(a1 ** 2 + a2 ** 2).mean()
    reps = max(1, round(2 * math.pi * r / TILE))
    uv = me.uv_layers.new(name="st")
    li = np.empty(len(me.loops), dtype=np.int64); me.loops.foreach_get("vertex_index", li)
    U = t[li] / TILE; A = ang[li]
    for p in me.polygons:   # unwrap the angle inside each face so no face spans the seam backwards
        s0, k = p.loop_start, p.loop_total
        a0 = A[s0]; seg = A[s0:s0 + k]
        A[s0:s0 + k] = a0 + (seg - a0 + math.pi) % (2 * math.pi) - math.pi
    V = A / (2 * math.pi) * reps
    uv.data.foreach_set("uv", np.c_[U, V].ravel().astype(np.float32))

ROLE_MAT = {}
def role_mat(role):
    if role in ROLE_MAT: return ROLE_MAT[role]
    m = bpy.data.materials.new("atrox_" + role); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    v = {"muscle": 0.30, "tendon": 0.38, "bone": 0.40, "skin": 0.30, "tissue": 0.31}[role]
    b.inputs["Base Color"].default_value = (v, v * 0.985, v * 0.97, 1); b.inputs["Roughness"].default_value = 0.62
    b.inputs["Specular IOR Level"].default_value = 0.35
    if role == "muscle":
        nt = m.node_tree
        tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = FIBRE; tex.extension = "REPEAT"; tex.interpolation = "Linear"
        nm = nt.nodes.new("ShaderNodeNormalMap"); nm.inputs["Strength"].default_value = 1.0; nm.uv_map = "st"
        nt.links.new(tex.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    ROLE_MAT[role] = m; return m
rootE = bpy.data.objects.new("atrox_anatomy", None); ex.collection.objects.link(rootE)
parents = {}
def parent_for(o):
    role, g = o["role"], o.get("group", "")
    key = ("muscles_" + (g or "other")) if role == "muscle" else {"tendon": "tendons", "bone": "skeleton", "skin": "skin", "tissue": "neck_tissue"}[role]
    if key not in parents:
        e = bpy.data.objects.new(key, None); ex.collection.objects.link(e); e.parent = rootE; parents[key] = e
    return parents[key]
out_manifest = []
done_tris = 0
for o in visible:
    oid = o["atrox_id"]
    me = o.data.copy(); me.name = oid
    bm = bmesh.new(); bm.from_mesh(me)
    t = tris(me)
    target = max(400 if o["role"] == "muscle" else 200, int(t * ratio))
    if target < t:
        bm.to_mesh(me); bm.free()
        tmp = bpy.data.objects.new("tmp", me); bpy.context.scene.collection.objects.link(tmp)
        dm = tmp.modifiers.new("dec", "DECIMATE"); dm.ratio = target / t; dm.use_collapse_triangulate = True
        d2 = bpy.context.evaluated_depsgraph_get()
        me2 = bpy.data.meshes.new_from_object(tmp.evaluated_get(d2), depsgraph=d2); me2.name = oid
        bpy.data.objects.remove(tmp); bpy.data.meshes.remove(me); me = me2
    else:
        bm.free()
    if o["role"] == "muscle": muscle_uvs(me)
    me.materials.clear(); me.materials.append(role_mat(o["role"]))
    for p in me.polygons: p.use_smooth = True
    c = bpy.data.objects.new(oid, me); c.location = o.location
    for k in ("atrox_id", "ta_name", "role", "group", "side", "region"):
        c[k] = o.get(k, "")
    ex.collection.objects.link(c); c.parent = parent_for(o)
    done_tris += tris(me)
    out_manifest.append({k: o.get(k, "") for k in ("atrox_id", "ta_name", "role", "group", "side", "region")} | {"tris": tris(me), "visible_hits": o["visible_hits"]})
print("EXPORT tris", done_tris, "objects", len(out_manifest))
json.dump({"model": "atrox_anatomy", "units": "meters", "up": "Y", "origin": "between the feet on the floor",
           "objects": sorted(out_manifest, key=lambda m: m["atrox_id"])}, open(os.path.join(EDIR, "atrox_anatomy_manifest.json"), "w"), indent=1)

bpy.context.window_manager
win_scene = bpy.context.scene
for o in ex.objects: o.select_set(False) if o.name in bpy.context.view_layer.objects else None
kw = dict(filepath=os.path.join(EDIR, "atrox_anatomy.usdz"), export_materials=True, export_custom_properties=True,
          merge_parent_xform=True, author_blender_name=False, export_uvmaps=True, export_textures_mode="NEW", overwrite_textures=True, generate_preview_surface=True, rename_uvmaps=False, custom_properties_namespace="atrox", root_prim_path="/atrox",
          convert_orientation=True, export_global_forward_selection="NEGATIVE_Z", export_global_up_selection="Y")
import inspect
props = {p.identifier for p in bpy.ops.wm.usd_export.get_rna_type().properties}
kw = {k: v for k, v in kw.items() if k in props}
if "selected_objects_only" in props: kw["selected_objects_only"] = False
if "visible_objects_only" in props: kw["visible_objects_only"] = False
with bpy.context.temp_override(scene=ex):
    bpy.ops.wm.usd_export(**kw)
print("USD props used", sorted(kw))
print("DONE", round(time.time() - t0, 1), "s")
