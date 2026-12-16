# Front ray scan of a region: prints depth (y of first hit, cm) and first-hit object per cell. Args: x0,x1,z0,z1,step
import bpy, sys
from mathutils import Vector
x0, x1, z0, z1, st = map(float, sys.argv[sys.argv.index("--") + 1].split(","))
sc = bpy.data.scenes["ATROX"]; dg = bpy.context.evaluated_depsgraph_get()
names = {}
z = z1
while z >= z0:
    row = []; x = x0
    while x <= x1:
        hit, loc, n, i, ob, m = sc.ray_cast(dg, Vector((x, -2, z)), Vector((0, 1, 0)))
        if hit:
            k = names.setdefault(ob.name, len(names)); row.append("%3d%s" % (round(loc.y * 100), chr(65 + k % 26) if k < 26 else chr(97 + (k - 26) % 26)))
        else: row.append("  . ")
        x += st
    print("RS %.3f " % z + "".join(row)); z -= st
for nme, k in sorted(names.items(), key=lambda t: t[1]): print("RSN", chr(65 + k % 26) if k < 26 else chr(97 + (k - 26) % 26), nme)
