# ATROX anatomy build, stage 1: select, bake, rename to stable IDs, organise, faceless skin caps.
# Run: blender -b --factory-startup --disable-autoexec ../source/Startup.blend --python build.py -- <out.blend>
import bpy, bmesh, sys, re, json, os, time
from mathutils import Vector, Matrix
t0 = time.time()
OUT = sys.argv[sys.argv.index("--") + 1]

SUFFIX = re.compile(r"\.([a-z]{1,2})$")
def keep_name(n):
    m = SUFFIX.search(n)
    return (m is None) or m.group(1) in ("l", "r")

def sid(n):
    s = n.strip().lower()
    s = re.sub(r"\.(l|r)$", r"_\1", s)
    s = re.sub(r"[^a-z0-9]+", "_", s).strip("_")
    return s

# Tissue rules for the muscular collection
DROP = re.compile(r"bursa|sheath|septum|retinacul|ligament|capsule|cartilage|disc|meniscus|deltoid fascia|fascia lata|crural fascia|brachial fascia|antebrachial|"
                  r"pectoral fascia|axillary fascia|clavipectoral|endothoracic|transversalis|iliopsoas fascia|investing|pretracheal|prevertebral|"
                  r"masseteric|parotid|temporal fascia|nuchal fascia|gluteal fascia|thoracolumbar fascia\b.*anterior|^anterior layer|^middle layer|"
                  r"membrane|tendinous arch|iliopectineal|^\(|carotid sheath|buccopharyngeal|spermatic|cremaster|dartos|fundiform|suspensory", re.I)
TENDON = re.compile(r"tendon|tract|aponeuros|linea alba|thoracolumbar|fascia", re.I)
KEEP_FASCIA = re.compile(r"posterior layer of thoracolumbar fascia", re.I)  # only fascia kept: it is the lat/erector aponeurosis surface
EYE_ETC = re.compile(r"orbicularis oculi|levator palpebrae|rectus muscle$|oblique muscle of eye|superior oblique|inferior oblique muscle\b(?!.*head)|"
                     r"tarsal muscle|auricular|nasalis|procerus|levator labii|zygomatic|risorius|depressor (anguli|labii)|mentalis|orbicularis oris|buccinator|"
                     r"corrugator|occipitofrontalis|epicranial|temporoparietalis|trochlea", re.I)  # facial muscles: covered by the head cap anyway
INTERNAL = re.compile(r"diaphragm|tongue|genio|hyoglossus|mylohyoid|stylohyoid|digastric|palat|pharyn|laryn|crico|thyroarytenoid|arytenoid|vocal|uvula|platysma|stapedius|tensor tympani|"
                      r"levator ani|coccygeus|pubo-?analis|puborectalis|pubococcygeus|iliococcygeus|sphincter|perine|bulbospong|ischiocav|transversus thoracis|subcostal|innermost|"
                      r"cremaster|dartos|detrusor", re.I)

GROUPS = [  # app taxonomy (DesignSystem Muscle enum); first match wins. Every muscle lands in one of the 17 groups:
            # deep or small muscles join the app group of the region and movement they work with.
    ("chest", r"pectoralis (major|minor)|subclavius|serratus anterior"),
    ("shoulders", r"deltoid|supraspinatus|subscapularis"),
    ("biceps", r"biceps brachii|brachialis muscle|coracobrachialis"),
    ("triceps", r"triceps brachii|anconeus"),
    ("forearms", r"brachioradialis|carpi |palmaris longus|pronator (teres|quadratus)|flexor digitorum (superficialis|profundus)|flexor pollicis (longus|brevis)|^extensor digitorum( muscle)?\.|^extensor digiti minimi( muscle)?\.|^extensor indicis|abductor pollicis (longus|brevis)|extensor pollicis|supinator|"
                  r"of hand|opponens pollicis|adductor pollicis|lumbrical|interosse|palmaris brevis|flexor digiti minimi brevis of hand"),
    ("abdominals", r"rectus abdominis|abdominal oblique|(external|internal) oblique muscle|pyramidalis|transversus abdominis|intercostal|iliacus|psoas"),
    ("traps", r"trapezius|levator scapulae"),
    ("lats", r"latissimus dorsi"),
    ("neck", r"sternocleidomastoid|splenius|scalen|longus (capitis|colli)|omohyoid|sternohyoid|sternothyroid|thyrohyoid|(spinalis|semispinalis|multifidus|interspinales|rotatores) (capitis|colli|cervicis)|rectus capitis|obliquus capitis|intertransversarii (colli|cervicis)|cervical rotator"),
    ("middle_back", r"rhomboid|infraspinatus|teres major|teres minor|serratus posterior superior|levatores (breves |longi )?costarum"),
    ("lower_back", r"iliocostalis|longissimus|spinalis (thoracis|lumborum)|semispinalis thoracis|quadratus lumborum|multifidus|rotatores|rotator muscle|interspinales|intertransversari|serratus posterior inferior"),
    ("glutes", r"gluteus maximus|piriformis|gemellus|obturator|quadratus femoris"),
    ("abductors", r"gluteus medius|gluteus minimus|tensor fasciae latae"),
    ("quadriceps", r"rectus femoris|vastus|sartorius|articularis genus"),
    ("hamstrings", r"biceps femoris|semitendinosus|semimembranosus"),
    ("adductors", r"adductor (longus|brevis|magnus|minimus)|gracilis|pectineus"),
    ("calves", r"gastrocnemius|soleus|plantaris|popliteus|tibialis|fibularis|peroneus|extensor (digitorum|hallucis) (longus|brevis)|flexor (digitorum|hallucis) longus|of foot|abductor hallucis|quadratus plantae"),
]
GROUPS = [(g, re.compile(p, re.I)) for g, p in GROUPS]
def group_of(n):
    for g, p in GROUPS:
        if p.search(n): return g
    return ""

def top_region(o, root):
    # nearest Z-Anatomy sub-collection under the system collection, kept as anatomical hierarchy metadata
    best = ""
    for c in root.children_recursive:
        if o.name in c.objects:
            best = c.name; break
    return best

src = {}
mroot = bpy.data.collections["4: Muscular system"]
sroot = bpy.data.collections["1: Skeletal system"]
for o in mroot.all_objects:
    if o.type != "MESH" or not keep_name(o.name) or DROP.search(o.name) or INTERNAL.search(o.name) or EYE_ETC.search(o.name):
        continue
    if re.search(r"fascia", o.name, re.I) and not KEEP_FASCIA.search(o.name):
        continue
    role = "tendon" if (TENDON.search(o.name) and not re.search(r"muscle", o.name, re.I)) else "muscle"
    src[o.name] = (o, role, top_region(o, mroot))
for o in sroot.all_objects:
    if o.type != "MESH" or not keep_name(o.name) or re.search(r"^coccyx$|coccygeal|membrane|ligament|meniscus|intervertebral|tooth|teeth|incisor|canine|premolar|molar|ossicle|malleus|incus|stapes|hyoid|cartilage|sesamoid|^\(", o.name, re.I):
        continue
    src.setdefault(o.name, (o, "bone", top_region(o, sroot)))

# Throat: without the airway the front of the neck opens onto the cervical vertebrae. Fill it with the
# laryngeal cartilages, trachea and thyroid gland as a neutral "tissue" role.
NECK_FILL = {"Trachea", "Thyroid cartilage", "Cricoid cartilage", "Thyroid gland"}
for o in bpy.data.objects:
    if o.type == "MESH" and o.name in NECK_FILL:
        src[o.name] = (o, "tissue", o.users_collection[0].name)

# Skin caps: head (above chin), hands (below wrist), feet (below ankle) from the region patches.
HAIR = re.compile(r"hair|eyelash|eyebrow|beard|mustache", re.I)
def zr(o):
    zs = [(o.matrix_world @ Vector(c)).z for c in o.bound_box]; return min(zs), max(zs)
caps = {"head": [], "hand_l": [], "hand_r": [], "foot_l": [], "foot_r": []}
for o in bpy.data.collections["9: Regions of human body"].all_objects:
    if o.type != "MESH" or not keep_name(o.name) or HAIR.search(o.name):
        continue
    lo, hi = zr(o)
    cx = sum((o.matrix_world @ Vector(c)).x for c in o.bound_box) / 8
    if lo > 1.47:
        caps["head"].append(o)
    elif re.search(r"hand|palm|nail plate\.|perionyx\.|wrist|thenar|radial foveola|finger|thumb|digit", o.name, re.I) and hi < 1.0 and lo > 0.5:  # "digit" also names toe patches
        caps["hand_l" if cx > 0 else "hand_r"].append(o)
    elif hi <= float(os.environ.get("FOOT_TOP", "0.10")) or (lo < 0.06 and hi < 0.16 and re.search(r"heel|calcane|ankle|malleol|sole|foot|toe|plantar", o.name, re.I)):
        caps["foot_l" if cx > 0 else "foot_r"].append(o)

EYES = re.compile(r"^(sclera|cornea)\.[lr]$", re.I)
caps["head"] += [o for o in bpy.data.collections["7: Nervous system & Sense organs"].all_objects if o.type == "MESH" and EYES.search(o.name)]
# Evaluate with subdivision off (base cage) so the master stays near the authored resolution.
ctx = bpy.context.scene
everything = [v[0] for v in src.values()] + sum(caps.values(), [])
for o in everything:
    if o.name not in ctx.collection.objects:
        ctx.collection.objects.link(o)
    o.hide_viewport = False
    for m in o.modifiers:
        if m.type == "SUBSURF":
            m.levels = 0
dg = bpy.context.evaluated_depsgraph_get()

def baked_mesh(o, name):
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg)
    me.transform(o.matrix_world)
    me.name = name
    return me

def recentre(me):
    vs = [v.co for v in me.vertices]
    if not vs: return Vector()
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    c = (mn + mx) / 2
    me.transform(Matrix.Translation(-c))
    return c

# Fresh scene and collection tree
scene = bpy.data.scenes.new("ATROX")
root = bpy.data.collections.new("ATROX_Anatomy"); scene.collection.children.link(root)
def coll(path):
    parent = root
    for part in path:
        c = bpy.data.collections.get(part)
        if c is None or c.name not in [x.name for x in parent.children]:
            c = bpy.data.collections.new(part); parent.children.link(c)
        parent = c
    return parent

manifest = []
used = set()
WRIST_Z, HAND_X, ANKLE_Z = 0.845, 0.17, float(os.environ.get("ANKLE_Z", "0.085"))
def clip_extremities(me):
    """Hands and feet are shown as skin caps: cut away anything inside them so tendons and bones never poke through."""
    bm = bmesh.new(); bm.from_mesh(me)
    lowz = min((v.co.z for v in bm.verts), default=1)
    if lowz < WRIST_Z:
        for z, test in ((WRIST_Z, lambda c: c.z < WRIST_Z and abs(c.x) > HAND_X), (ANKLE_Z, lambda c: c.z < ANKLE_Z)):
            geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
            bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, z), plane_no=(0, 0, 1))
            dead = [f for f in bm.faces if all(test(v.co) for v in f.verts)]
            bmesh.ops.delete(bm, geom=dead, context="FACES")
        loose = [v for v in bm.verts if not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(me)
    bm.free()

# Source naming defect: a few lateral structures lack the .l/.r suffix. Assign the side from the position.
fixed_names = []
for name in list(src):
    if SUFFIX.search(name) is None:
        o = src[name][0]
        cx = sum((o.matrix_world @ Vector(c)).x for c in o.bound_box) / 8
        if abs(cx) > 0.02:
            new = name + (".l" if cx > 0 else ".r")
            if new not in src:
                src[new] = src.pop(name); fixed_names.append((name, new))
print("SIDEFIX", fixed_names)
HEAD_FLOOR = 1.47  # everything wholly above the chin sits inside the faceless head cap
for name, (o, role, region) in sorted(src.items()):
    if zr(o)[0] > HEAD_FLOOR:
        continue
    i = sid(name)
    if i in used: i = i + "_" + role
    used.add(i)
    me = baked_mesh(o, i)
    clip_extremities(me)
    if len(me.polygons) == 0:
        bpy.data.meshes.remove(me); continue
    loc = recentre(me)
    ob = bpy.data.objects.new(i, me)
    ob.location = loc
    g = group_of(name) if role == "muscle" else ""
    side = "l" if name.endswith(".l") else ("r" if name.endswith(".r") else "c")
    for k, v in {"atrox_id": i, "ta_name": name, "role": role, "group": g, "side": side, "region": region}.items():
        ob[k] = v
    if role == "muscle":
        c = coll(["Muscles", "M_" + (g or "other")])
    elif role == "tendon":
        c = coll(["Tendons_Fascia"])
    elif role == "tissue":
        c = coll(["Neck_Tissue"])
    else:
        c = coll(["Skeleton"])
    c.objects.link(ob)
    for p in me.polygons: p.use_smooth = True
    manifest.append({k: ob[k] for k in ("atrox_id", "ta_name", "role", "group", "side", "region")} | {"polys": len(me.polygons)})

# Skin caps: weld, voxel remesh, smooth. Head gets heavy smoothing to become a neutral mannequin head.
# Give every patch a real inward thickness so the voxel remesh closes it instead of punching holes.
THICK = {"head": 0.008, "hand_l": 0.003, "hand_r": 0.003, "foot_l": 0.004, "foot_r": 0.004}  # thinner than a finger
for key, parts in caps.items():
  for o in parts:
    for m in o.modifiers:
        if m.type == "SOLIDIFY": m.show_viewport = False
    sm = o.modifiers.new("cap_thickness", "SOLIDIFY"); sm.thickness = THICK[key]; sm.offset = -1.0; sm.use_even_offset = False
dg = bpy.context.evaluated_depsgraph_get()
VOX = {"head": 0.003, "hand_l": 0.0018, "hand_r": 0.0018, "foot_l": 0.0022, "foot_r": 0.0022}
for key, parts in caps.items():
    bm = bmesh.new()
    for o in parts:
        me = baked_mesh(o, "tmp"); bm.from_mesh(me); bpy.data.meshes.remove(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0015)
    me = bpy.data.meshes.new("skin_" + key); bm.to_mesh(me); bm.free()
    loc = recentre(me)
    ob = bpy.data.objects.new("skin_" + key, me); ob.location = loc; ob.matrix_world = Matrix.Translation(loc)
    coll(["Skin"]).objects.link(ob)
    ctx.collection.objects.link(ob)  # modifiers need the context depsgraph in background mode
    r = ob.modifiers.new("remesh", "REMESH"); r.mode = "VOXEL"; r.voxel_size = VOX[key]; r.use_smooth_shade = True
    if key == "head":
        d0 = bpy.context.evaluated_depsgraph_get()
        rm = bpy.data.meshes.new_from_object(ob.evaluated_get(d0), depsgraph=d0)
        ob.modifiers.clear(); old = ob.data; ob.data = rm; bpy.data.meshes.remove(old)
        if os.environ.get("HEAD_MODE", "smooth") == "wrap":
            # Wrap a dense sphere onto the closed head: it bridges eye pits, nostrils and ear canals, and gives a clean
            # single-surface topology that smooths evenly. Then soften the face and ears into a neutral mannequin head.
            vs = [ob.matrix_world @ v.co for v in rm.vertices]
            lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
            hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
            hc = (lo + hi) / 2; he = (hi - lo) / 2
            pass  # print("HEADDBG", len(rm.vertices), tuple(round(x,3) for x in lo), tuple(round(x,3) for x in hi), tuple(round(x,3) for x in ob.matrix_world.translation))
            target = bpy.data.objects.new("head_target", rm); ctx.collection.objects.link(target); target.matrix_world = ob.matrix_world.copy()
            bm2 = bmesh.new(); bmesh.ops.create_icosphere(bm2, subdivisions=6, radius=1.0)
            for v in bm2.verts: v.co = Vector((v.co.x * he.x * 1.1, v.co.y * he.y * 1.1, v.co.z * he.z * 1.1)) + hc - ob.matrix_world.translation
            sme = bpy.data.meshes.new("skin_head"); bm2.to_mesh(sme); bm2.free()
            ob.data = sme
            sw = ob.modifiers.new("wrap", "SHRINKWRAP"); sw.target = target; sw.wrap_method = "NEAREST_SURFACEPOINT"
            d0 = bpy.context.evaluated_depsgraph_get()
            rm = bpy.data.meshes.new_from_object(ob.evaluated_get(d0), depsgraph=d0)
            ob.modifiers.clear(); ob.data = rm
            bpy.data.objects.remove(target); bpy.data.meshes.remove(sme)
        else:
            # Morphological closing (grow, remesh, shrink) fills nostrils, eye corners and ear canals.
            R = float(os.environ.get("CLOSE_R", "0.006"))
            d1 = ob.modifiers.new("grow", "DISPLACE"); d1.strength = R; d1.mid_level = 0; d1.direction = "NORMAL"
            r1 = ob.modifiers.new("remesh_c", "REMESH"); r1.mode = "VOXEL"; r1.voxel_size = 0.0025
            d2 = ob.modifiers.new("shrink", "DISPLACE"); d2.strength = -R; d2.mid_level = 0; d2.direction = "NORMAL"
            d0 = bpy.context.evaluated_depsgraph_get()
            rm2 = bpy.data.meshes.new_from_object(ob.evaluated_get(d0), depsgraph=d0)
            ob.modifiers.clear(); old = ob.data; ob.data = rm2; bpy.data.meshes.remove(old); rm = rm2
        vg = ob.vertex_groups.new(name="face")
        for v in rm.vertices:
            w = ob.matrix_world @ v.co
            face = max(0.0, min(1.0, (-(w.y) - 0.03) / 0.03)) * max(0.0, min(1.0, (1.67 - w.z) / 0.03))
            ear = max(0.0, min(1.0, (abs(w.x) - 0.06) / 0.012)) * max(0.0, min(1.0, (1.67 - w.z) / 0.02))
            vg.add([v.index], max(0.25, face, ear), "REPLACE")
        sm = ob.modifiers.new("face_soften", "LAPLACIANSMOOTH"); sm.iterations = int(os.environ.get("HEAD_IT", "80")); sm.lambda_factor = float(os.environ.get("HEAD_L", "3.0")); sm.use_volume_preserve = True; sm.vertex_group = "face"
        sp = ob.modifiers.new("face_polish", "SMOOTH"); sp.factor = 0.6; sp.iterations = 12; sp.vertex_group = "face"
        s3 = ob.modifiers.new("relax", "CORRECTIVE_SMOOTH"); s3.iterations = 10; s3.factor = 0.5; s3.use_only_smooth = True
    else:
        # Close the seams between fingertip/nail patches so the digits read as one surface.
        # (keeps the first voxel remesh: displacing the raw patch soup would tear it)
        d1 = ob.modifiers.new("grow", "DISPLACE"); d1.strength = 0.0012; d1.mid_level = 0; d1.direction = "NORMAL"
        r1 = ob.modifiers.new("remesh_c", "REMESH"); r1.mode = "VOXEL"; r1.voxel_size = 0.0018
        d2 = ob.modifiers.new("shrink", "DISPLACE"); d2.strength = -0.0012; d2.mid_level = 0; d2.direction = "NORMAL"
        s = ob.modifiers.new("relax", "CORRECTIVE_SMOOTH"); s.iterations = 6; s.factor = 0.5; s.use_only_smooth = True
    d = bpy.context.evaluated_depsgraph_get()
    newme = bpy.data.meshes.new_from_object(ob.evaluated_get(d), depsgraph=d)
    ob.modifiers.clear(); old = ob.data; ob.data = newme; bpy.data.meshes.remove(old); newme.name = "skin_" + key
    if key.startswith("foot"):  # trim the flared ankle lip; the clipped leg ends sit just below this rim
        bm = bmesh.new(); bm.from_mesh(newme)
        TOP = ANKLE_Z + 0.004 - ob.location.z
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, TOP), plane_no=(0, 0, 1), clear_outer=True)
        bm.to_mesh(newme); bm.free()
    ctx.collection.objects.unlink(ob)
    for k, v in {"atrox_id": "skin_" + key, "ta_name": key, "role": "skin", "group": "", "side": key[-1] if key[-2:] in ("_l", "_r") else "c", "region": "Regions of human body"}.items():
        ob[k] = v
    manifest.append({"atrox_id": "skin_" + key, "role": "skin", "polys": len(newme.polygons), "parts": len(parts)})

# Remove the source scene's data from the file: keep only the new scene.
for s in list(bpy.data.scenes):
    if s != scene: bpy.data.scenes.remove(s)
bpy.context.window_manager  # noop
for c in list(bpy.data.collections):
    if c.users == 0 or (c.name[:1].isdigit() and ":" in c.name):
        try: bpy.data.collections.remove(c)
        except Exception: pass
bpy.data.orphans_purge(do_recursive=True)

json.dump(manifest, open(os.path.splitext(OUT)[0] + "_manifest.json", "w"), indent=1)
roles = {}
for m in manifest: roles.setdefault(m["role"], [0, 0]); roles[m["role"]][0] += 1; roles[m["role"]][1] += m["polys"]
print("ROLES", roles)
print("GROUPS", {g: sum(1 for m in manifest if m.get("group") == g) for g, _ in GROUPS})
print("CAPS", {k: len(v) for k, v in caps.items()})
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print("SAVED", OUT, round(time.time() - t0, 1), "s")
