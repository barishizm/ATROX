# Identify objects under preview pixels. Args: "view,px,py;..." (preview is 520x1100, ortho scale h*1.05)
import bpy, sys, math
from mathutils import Vector
specs = sys.argv[sys.argv.index("--") + 1]
sc = bpy.data.scenes["ATROX"]
objs = [o for o in sc.objects if o.type == "MESH" and not o.hide_render]
mn = Vector((1e9,)*3); mx = Vector((-1e9,)*3)
for o in objs:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c); mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
ctr = (mn+mx)/2; ps = (mx.z-mn.z)*1.05/1100
dg = bpy.context.evaluated_depsgraph_get()
for spec in specs.split(";"):
    v, px, py = spec.split(","); px, py = int(px), int(py)
    sx = (px-260)*ps; z = ctr.z + (550-py)*ps
    if v == "front": org, d = Vector((ctr.x+sx, -5, z)), Vector((0,1,0))
    elif v == "back": org, d = Vector((ctr.x-sx, 5, z)), Vector((0,-1,0))
    else: org, d = Vector((5, ctr.y+sx, z)), Vector((-1,0,0))
    hits = []; o2 = org.copy()
    for _ in range(3):
        hit, loc, n, i, ob, m = sc.ray_cast(dg, o2, d)
        if not hit: break
        hits.append(ob.name); o2 = loc + d*0.0005
    print("RAY", spec, hits)
