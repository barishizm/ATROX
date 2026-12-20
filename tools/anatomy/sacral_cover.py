# Stage 1c: soft-tissue cover over the sacrum and the back of the pelvis.
#
# BodyParts3D has no thoracolumbar fascia, sacral fat pad or skin over the lower back, so after posing the sacrum,
# the posterior iliac spines and the iliac crests show as bare bone between the tops of the gluteus maximus, and at
# the top of the natal cleft there is a gap straight through to the abdominal wall. A real back shows one smooth,
# shallow diamond there (the sacral triangle with its two dimples) running into the cleft.
#
# This stage adds a tissue sheet (role tissue) built as a height field seen from behind, in two objects: "lumbar_cover"
# (group lower_back) above SPLIT_Z and "sacral_cover" (ungrouped) below:
#   1. Ray-cast the posterior surface over a window around the sacrum (3 mm grid); misses count as deep.
#   2. Morphological closing with a disc (fills hollows narrower than the disc, keeps the convex bellies) and a
#      Gaussian blur, which gives the envelope a tissue sheet would drape along.
#   3. Fill = envelope - surface, faded by a soft window and reduced towards the bottom so the cleft stays a groove
#      (CLEFT_D deep at the coccyx) instead of being bridged.
#   4. Where the fill is under 0.5 mm (after dropping the shallow relief) the sheet sinks 4 mm below the surface, so it never covers muscle it does not
#      need to (the glute masks keep their edges) and never z-fights with it.
# The group count stays 17: the lumbar part joins lower_back, the sacral part is treated like bone and skin.
# Run: blender -b stage1p.blend --python sacral_cover.py -- <out.blend>
#   env CLOSE_R (m, disc radius, default 0.065), BLUR (m, default 0.016), CLEFT_D (m, default 0.025),
#       SHALLOW (m, default 0.004), MAX_FILL (m, flank cap, default 0.012)
import bpy, sys, os, math
import numpy as np
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1]
CLOSE_R = float(os.environ.get("CLOSE_R", "0.065"))
BLUR = float(os.environ.get("BLUR", "0.016"))
CLEFT_D = float(os.environ.get("CLEFT_D", "0.025"))
SHALLOW = float(os.environ.get("SHALLOW", "0.004"))
MAX_FILL = float(os.environ.get("MAX_FILL", "0.012"))
STEP = 0.003
X0, X1, Z0, Z1 = -0.14, 0.14, 0.82, 1.06

sc = bpy.data.scenes["ATROX"]
bpy.context.window_manager  # make sure the scene is live in background mode
dg = bpy.context.evaluated_depsgraph_get()

def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

xs = np.arange(X0, X1 + 1e-9, STEP); zs = np.arange(Z0, Z1 + 1e-9, STEP)
Y = np.full((len(zs), len(xs)), -0.10)
hitm = np.zeros(Y.shape, bool)
hitg = np.full(Y.shape, "", dtype=object)
for iz, z in enumerate(zs):
    for ix, x in enumerate(xs):
        hit, loc, _n, _i, hob, _m = sc.ray_cast(dg, Vector((x, 2.0, z)), Vector((0, -1, 0)))
        if hit: Y[iz, ix] = loc.y; hitm[iz, ix] = True; hitg[iz, ix] = hob.get("group") or ""

def shift(a, dz, dx, fill):
    out = np.full_like(a, fill)
    zs_, zd = (slice(dz, None), slice(None, -dz)) if dz > 0 else ((slice(None, dz), slice(-dz, None)) if dz < 0 else (slice(None), slice(None)))
    xs_, xd = (slice(dx, None), slice(None, -dx)) if dx > 0 else ((slice(None, dx), slice(-dx, None)) if dx < 0 else (slice(None), slice(None)))
    out[zs_, xs_] = a[zd, xd]
    return out

R = int(round(CLOSE_R / STEP))
disc = [(dz, dx) for dz in range(-R, R + 1) for dx in range(-R, R + 1) if dz * dz + dx * dx <= R * R]
dil = np.max([shift(Y, dz, dx, -1.0) for dz, dx in disc], axis=0)
clo = np.min([shift(dil, dz, dx, 1.0) for dz, dx in disc], axis=0)
clo = np.maximum(clo, Y)

def blur(a, sigma):
    r = int(3 * sigma / STEP); k = np.exp(-0.5 * (np.arange(-r, r + 1) * STEP / sigma) ** 2); k /= k.sum()
    for ax in (0, 1):
        pad = [(0, 0), (0, 0)]; pad[ax] = (r, r); p = np.pad(a, pad, mode="edge"); acc = np.zeros_like(a)
        for t, w in enumerate(k):
            sl = [slice(None), slice(None)]; sl[ax] = slice(t, t + a.shape[ax]); acc += w * p[tuple(sl)]
        a = acc
    return a

env = blur(clo, BLUR)
ZZ, XX = np.meshgrid(zs, xs, indexing="ij")
# Below the sacrum only a narrow strip down the cleft is covered (it closes the gap there), so the window's lower edge never crosses the glutes.
window = ss(0.115, 0.095, np.abs(XX)) * ss(1.05, 1.01, ZZ) * ss(0.82, 0.85, ZZ) * np.maximum(ss(0.88, 0.92, ZZ), ss(0.022, 0.010, np.abs(XX)))
cleft = CLEFT_D * ss(0.875, 0.835, ZZ) * ss(0.03, 0.0, np.abs(XX))
# Shallow differences are the fibre relief of the bellies, not hollows: they are dropped (SHALLOW) so the sheet meets
# the muscle tangentially instead of mottling it. Deep holes are capped (MAX_FILL): the gap at the top of the cleft
# closes into a groove (no cap in the middle), and over the flanks, where the surface turns away from the view,
# the fill is capped at MAX_FILL so no wall hangs off the side.
cap = 0.20 + (MAX_FILL - 0.20) * ss(0.045, 0.085, np.abs(XX))   # deep in the middle, shallow over the flanks
shallow = SHALLOW * ss(0.03, 0.07, np.abs(XX))   # over the sacrum itself even the shallow relief is covered
fill = window * np.minimum(cap, np.maximum(0.0, env - Y - cleft - shallow))
# Between the thighs the rays reach the perineum far forward: the sheet must not show from the front there.
fill = np.where((ZZ < 0.85) & (Y < 0.0), 0.0, fill)
fill = np.where(hitm, fill, 0.0)
raised = fill > 0.0005
S = np.where(raised, Y + fill, Y - 0.004)

verts = [(float(XX[i, j]), float(S[i, j]), float(ZZ[i, j])) for i in range(len(zs)) for j in range(len(xs))]
nx = len(xs)
faces = []
for i in range(len(zs) - 1):
    for j in range(nx - 1):
        q = (i * nx + j, i * nx + j + 1, (i + 1) * nx + j + 1, (i + 1) * nx + j)
        cells = ((i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j))
        # A face is kept only if it carries some fill, and none of its sunk corners lies in the front half of the
        # body: there the surface seen from behind is really the far side of a gap (between the thighs), and a sunk
        # corner would show from the front.
        if any(raised[c] for c in cells) and all(raised[c] or (hitm[c] and Y[c] > 0.0) for c in cells):
            faces.append(q)
# Labels. Where the sheet lies over a muscle of its own group (gluteus medius, the glutes, the obliques) that part takes
# the group of the muscle under it, so the sheet steals no colour or tap area from them. The rest is the
# thoracolumbar fascia: above the V boundary over the erectors it joins lower_back (otherwise the sheet would hide
# almost all of that group in the back view), below it, over the sacrum, it has no group, like bone.
SPLIT_Z = float(os.environ.get("SPLIT_Z", "0.945"))
KEEP_UNDER = {"abductors", "abdominals", "glutes"}
def make(name, fs, group):
    used = sorted({v for f in fs for v in f}); remap = {v: n for n, v in enumerate(used)}
    me = bpy.data.meshes.new(name)
    me.from_pydata([verts[v] for v in used], [], [tuple(remap[v] for v in f) for f in fs])
    me.update()
    for p in me.polygons: p.use_smooth = True
    if me.polygons and sum(p.normal.y for p in me.polygons) < 0: me.flip_normals()   # seen from behind: +y
    ob = bpy.data.objects.new(name, me)
    ref = next(o for o in sc.objects if o.type == "MESH" and o.get("role") == "muscle")
    ref.users_collection[0].objects.link(ob)
    ob["atrox_id"] = name; ob["role"] = "tissue"; ob["side"] = ""
    if group: ob["group"] = group
    ob["source"] = "ATROX: soft-tissue cover over the lower back and sacrum (thoracolumbar fascia, fat pad), height field"
    return ob
# The lumbar boundary is a shallow V pointing down to the top of the sacrum (the upper half of the sacral diamond).
def is_lumbar(f):
    x = sum(verts[v][0] for v in f) / 4; z = sum(verts[v][2] for v in f) / 4
    return z >= SPLIT_Z - 0.035 + min(0.6 * abs(x), 0.035)
def under(c):
    # the muscle seen from behind at this cell; a hit on the front half (through the cleft) does not count
    return hitg[c] if hitm[c] and Y[c] > 0.0 and hitg[c] in KEEP_UNDER else ""
nxz = len(xs)
def label(f):
    gs = [under(divmod(v, nxz)) for v in f]
    best = max(set(gs), key=gs.count)
    if best and gs.count(best) >= 2: return best
    return "lower_back" if is_lumbar(f) else None
parts = {}
for f in faces: parts.setdefault(label(f), []).append(f)
for o in [o for o in sc.objects if o.get("atrox_id", "").endswith("_cover") or o.get("atrox_id", "").startswith("cover_")]:
    bpy.data.objects.remove(o, do_unlink=True)
for g, fs in parts.items():
    make("sacral_cover" if g is None else "lumbar_cover" if g == "lower_back" else "cover_" + g, fs, g)
print("COVER parts", {str(g): len(fs) for g, fs in parts.items()})
print("COVER cells", int(raised.sum()), "of", raised.size, "max fill mm", round(float(fill.max()) * 1000, 1), "faces", len(faces))
sc["atrox_sacral_cover"] = "close %.3f blur %.3f cleft %.3f" % (CLOSE_R, BLUR, CLEFT_D)
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print("SAVED", OUT)
