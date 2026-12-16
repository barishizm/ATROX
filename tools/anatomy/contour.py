# Outer left contour (max x) per height band, with the object that forms it. Args: z0,z1,step
import bpy, sys, numpy as np
z0, z1, st = map(float, sys.argv[sys.argv.index("--") + 1].split(","))
sc = bpy.data.scenes["ATROX"]
best = {}
for o in sc.objects:
    if o.type != "MESH" or o.get("role") == "skin": continue
    n = len(o.data.vertices); a = np.empty(n * 3); o.data.vertices.foreach_get("co", a); P = a.reshape(n, 3) + np.array(o.location)
    P = P[(P[:, 0] > 0.05) & (P[:, 0] < 0.26) & (P[:, 2] >= z0) & (P[:, 2] <= z1)]   # left hip/thigh, arm excluded by x<0.26 check below
    for b in np.unique(np.floor((P[:, 2] - z0) / st).astype(int)):
        q = P[np.floor((P[:, 2] - z0) / st).astype(int) == b]
        x = q[:, 0].max()
        if b not in best or x > best[b][0]: best[b] = (x, o.name)
for b in sorted(best, reverse=True):
    print("CT z=%.3f  x=%.1f cm  %s" % (z0 + b * st, best[b][0] * 100, best[b][1]))
