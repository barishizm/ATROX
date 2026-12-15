# Faceless pass on the stage-1 head cap.
# 1. Fill: every concavity of the face (eye sockets, mouth, nostrils, the hollow under the cheekbones) is pulled out
#    to the convex hull of the head, built WITHOUT the nose; so the face becomes one smooth convex surface and only
#    the nose stays raised.
# 2. Smooth over a wide, softly fading mask (forehead, temples, cheeks, chin) so no "mask edge" is left.
# 3. Tuck: the lower rim of the cap (the cut under the jaw and at the nape) is drawn in toward the neck axis and
#    down under the neck muscles, so the head does not sit on the neck like a hood.
# Run: blender -b stage1.blend --python head_faceless.py -- <out.blend>
import bpy, bmesh, sys, os
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
argv = sys.argv[sys.argv.index("--") + 1:]
OUT = argv[0]
FILL = float(os.environ.get("FACE_FILL", "0.95"))      # share of the way to the hull
NOSE_KEEP = float(os.environ.get("NOSE_KEEP", "0.8"))  # how much of the nose survives the smoothing
TUCK = float(os.environ.get("NECK_TUCK", "0.014"))     # metres the rim is drawn in
sc = bpy.data.scenes["ATROX"]
ob = bpy.data.objects["skin_head"]
if ob.name not in bpy.context.scene.collection.objects: bpy.context.scene.collection.objects.link(ob)
def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def faceless_pass(FILL, TUCK):
    mw = ob.matrix_world; loc = np.array(mw.translation)
    me = ob.data
    n = len(me.vertices); a = np.empty(n * 3); me.vertices.foreach_get("co", a); L = a.reshape(n, 3); P = L + loc
    ymin, zmin, zmax = P[:, 1].min(), P[:, 2].min(), P[:, 2].max()

    # nose: narrow midline block on the front, between the nose base and the bridge
    nose = ss(0.026, 0.012, np.abs(P[:, 0])) * ss(zmax - 0.19, zmax - 0.175, P[:, 2]) * ss(zmax - 0.09, zmax - 0.105, P[:, 2]) * ss(ymin + 0.045, ymin + 0.03, P[:, 1])
    # face: wide, soft — front 9 cm of the head, chin to upper forehead, temples included
    face = ss(ymin + 0.10, ymin + 0.035, P[:, 1]) * ss(zmin + 0.005, zmin + 0.03, P[:, 2]) * ss(zmax - 0.03, zmax - 0.07, P[:, 2]) * ss(0.095, 0.06, np.abs(P[:, 0]))

    # 1. fill to the hull of the head without the nose
    bm = bmesh.new()
    for p, w in zip(P, nose):
        if w < 0.05: bm.verts.new(p)
    hull = bmesh.ops.convex_hull(bm, input=bm.verts)
    for g in hull["geom_interior"] + hull["geom_unused"]:
        if isinstance(g, bmesh.types.BMVert) and g.is_valid: bm.verts.remove(g)
    bvh = BVHTree.FromBMesh(bm); bm.free()
    Q = P.copy()
    for i in np.nonzero(face > 0.01)[0]:
        hit = bvh.find_nearest(Vector(P[i]))
        if hit[0] is not None:
            Q[i] = P[i] + face[i] * (1 - nose[i]) * FILL * (np.array(hit[0]) - P[i])
    P = Q

    # 3. tuck the lower rim under the neck muscles
    cut = np.maximum(1.4705, 1.4705 + 0.6 * (P[:, 1] + 0.06))        # the plane the cap was cut with (bp3d_import)
    rim = ss(0.03, 0.0, P[:, 2] - cut) * (1 - face * 0.5)
    axis = np.array([0.0, 0.01])
    d = P[:, :2] - axis; r = np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
    P[:, :2] -= (rim * TUCK)[:, None] * d / r
    P[:, 2] -= rim * TUCK * 0.5
    me.vertices.foreach_set("co", (P - loc).ravel()); me.update()

    # 2. smooth: strong on the face (the nose mostly kept), light along the rim
    vg = ob.vertex_groups.get("faceless") or ob.vertex_groups.new(name="faceless")
    wgt = np.clip(np.maximum(face * (1 - NOSE_KEEP * nose), rim * 0.6), 0, 1)
    for i, w in enumerate(wgt): vg.add([i], float(w), "REPLACE")
    m1 = ob.modifiers.new("faceless", "LAPLACIANSMOOTH"); m1.iterations = 200; m1.lambda_factor = 4.0; m1.use_volume_preserve = True; m1.vertex_group = "faceless"
    m2 = ob.modifiers.new("polish", "SMOOTH"); m2.factor = 0.8; m2.iterations = 40; m2.vertex_group = "faceless"
    m3 = ob.modifiers.new("relax", "CORRECTIVE_SMOOTH"); m3.iterations = 12; m3.factor = 0.5; m3.use_only_smooth = True
    dg = bpy.context.evaluated_depsgraph_get()
    new = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
    ob.modifiers.clear(); old = ob.data; ob.data = new; bpy.data.meshes.remove(old); new.name = "skin_head"
    ob.vertex_groups.clear()

# two passes: the second fill catches what the first smoothing pulled back in; the rim is tucked once
faceless_pass(FILL, TUCK)
faceless_pass(1.0, 0.0)
bpy.context.scene.collection.objects.unlink(ob)
print("HEAD faceless: two passes, fill", FILL, "nose", NOSE_KEEP, "tuck", TUCK)
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
