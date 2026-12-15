# Body widths for the volume check: bideltoid, chest depth, waist width, mid-thigh width (soft tissue only).
import bpy, numpy as np
sc = bpy.data.scenes["ATROX"]
P = []
for o in sc.objects:
    if o.type == "MESH" and o["role"] in ("muscle", "tendon"):
        n = len(o.data.vertices); a = np.empty(n * 3); o.data.vertices.foreach_get("co", a)
        P.append(a.reshape(n, 3) + np.array(o.location))
P = np.concatenate(P)
def band(z0, z1, xmax=None):
    q = P[(P[:, 2] >= z0) & (P[:, 2] < z1)]
    return q if xmax is None else q[np.abs(q[:, 0]) < xmax]
sh = [o for o in sc.objects if o.type == "MESH" and o.get("group") == "shoulders"]
xs = np.concatenate([np.abs(np.array([tuple(o.matrix_world @ v.co) for v in o.data.vertices])[:, 0]) for o in sh])
t = band(1.22, 1.28, 0.16); w = band(1.00, 1.06, 0.20); th = band(0.62, 0.66); th = th[th[:, 0] > 0.02]
print("M2 bideltoid %.3f chest_depth %.3f waist_width %.3f thigh_width %.3f thigh_depth %.3f" % (
    2 * xs.max(), np.ptp(t[:, 1]), np.ptp(w[:, 0]), np.ptp(th[:, 0]), np.ptp(th[:, 1])))
