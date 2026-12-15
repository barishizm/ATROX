# Stage 2: one shared material driven by object colour, studio lights, cameras, render presets.
# Run: blender -b stage1.blend --python stage2.py -- <out.blend> <render_dir> [MODE]
import bpy, sys, math, os, json
from mathutils import Vector
argv = sys.argv[sys.argv.index("--") + 1:]
OUT, RDIR = argv[0], argv[1]
os.makedirs(RDIR, exist_ok=True)
sc = bpy.data.scenes["ATROX"]
bpy.context.window.scene = sc if bpy.context.window else None

def hex2lin(h):
    c = [int(h[i:i+2], 16) / 255 for i in (1, 3, 5)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]

INK = "#16181D"; BLUE = "#3A6BE0"; APRICOT = "#F0904A"
TONE = {"muscle": 0.30, "tendon": 0.38, "bone": 0.40, "skin": 0.30, "tissue": 0.31}  # narrow gap: no white stripes   # linear greys

# ---------- material ----------
mat = bpy.data.materials.get("ATROX_Anatomy") or bpy.data.materials.new("ATROX_Anatomy")
mat.use_nodes = True
nt = mat.node_tree; nt.nodes.clear()
out = nt.nodes.new("ShaderNodeOutputMaterial")
bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
attr = nt.nodes.new("ShaderNodeAttribute"); attr.attribute_type = "OBJECT"; attr.attribute_name = "color"
nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.62
bsdf.inputs["Specular IOR Level"].default_value = 0.35
bsdf.inputs["Sheen Weight"].default_value = 0.25
bsdf.inputs["Sheen Roughness"].default_value = 0.6
bsdf.inputs["Subsurface Weight"].default_value = 0.0
# subtle micro surface: very low bump so fibres read without sharp grooves
noise = nt.nodes.new("ShaderNodeTexNoise"); noise.inputs["Scale"].default_value = 900.0; noise.inputs["Detail"].default_value = 2.0
bump = nt.nodes.new("ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.04; bump.inputs["Distance"].default_value = 0.0005
nt.links.new(noise.outputs["Fac"], bump.inputs["Height"]); nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

meshes = [o for o in sc.objects if o.type == "MESH"]
for o in meshes:
    o.data.materials.clear(); o.data.materials.append(mat)
    for p in o.data.polygons: p.use_smooth = True
    v = TONE.get(o.get("role"), 0.4); o.color = (v, v * 0.985, v * 0.97, 1.0)

# ---------- world, render ----------
w = bpy.data.worlds.get("ATROX_World") or bpy.data.worlds.new("ATROX_World"); sc.world = w
w.use_nodes = True; bg = w.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (*hex2lin(INK), 1); bg.inputs["Strength"].default_value = 0.35
r = sc.render
r.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE_NEXT"
r.resolution_x, r.resolution_y, r.resolution_percentage = 1000, 1800, 100
r.film_transparent = True  # background composited to the exact brand ink afterwards
sc.eevee.taa_render_samples = 64
try:
    sc.eevee.use_raytracing = True; sc.eevee.use_shadows = True
except Exception: pass
sc.view_settings.view_transform = "AgX"; sc.view_settings.look = "AgX - Base Contrast" if "AgX - Base Contrast" in [i.identifier for i in sc.view_settings.bl_rna.properties["look"].enum_items] else "None"
sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"

# ---------- bounds ----------
mn = Vector((1e9,) * 3); mx = Vector((-1e9,) * 3)
for o in meshes:
    for c in o.bound_box:
        p = o.matrix_world @ Vector(c); mn = Vector(map(min, mn, p)); mx = Vector(map(max, mx, p))
ctr = (mn + mx) / 2; H = mx.z - mn.z

rig = bpy.data.collections.get("Studio") or bpy.data.collections.new("Studio")
if rig.name not in [c.name for c in sc.collection.children]: sc.collection.children.link(rig)
def light(name, kind, energy, loc, size, color=(1, 1, 1)):
    ld = bpy.data.lights.new(name, kind); ld.energy = energy; ld.color = color
    if kind == "AREA": ld.shape = "RECTANGLE"; ld.size, ld.size_y = size
    ob = bpy.data.objects.new(name, ld); rig.objects.link(ob); ob.location = loc
    d = (ctr - Vector(loc)); ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return ob
light("key", "AREA", 110, (1.6, -2.6, 2.6), (1.4, 2.0))
light("fill", "AREA", 35, (-2.2, -2.0, 1.2), (2.0, 2.0), (0.92, 0.95, 1.0))
light("rim_l", "AREA", 120, (-1.6, 2.4, 2.2), (0.6, 2.4), (0.85, 0.9, 1.0))
light("rim_r", "AREA", 120, (1.6, 2.4, 2.2), (0.6, 2.4), (1.0, 0.95, 0.9))
light("top", "AREA", 30, (0, 0, 3.4), (1.2, 1.2))

cams = {}
# The app shows a static front/back figure turned slightly off-axis, which reads as a body rather than a chart.
ANGLED = float(os.environ.get("ANGLED_DEG", "20"))
VIEWS = {"front": 0, "back": 180, "side": 90, "front_angled": ANGLED, "back_angled": 180 + ANGLED}
for name, ang in VIEWS.items():
    cd = bpy.data.cameras.new("cam_" + name); cd.lens = 100; cd.clip_end = 50
    ob = bpy.data.objects.new("cam_" + name, cd); rig.objects.link(ob)
    dist = H * 1.06 / (36 / cd.lens) * (1800 / 1000) / 1.8 * 1.0
    a = math.radians(ang)
    ob.location = Vector((ctr.x + dist * math.sin(a), ctr.y - dist * math.cos(a), ctr.z))
    ob.rotation_euler = (math.radians(90), 0, a)
    cd.sensor_fit = "VERTICAL"; cd.sensor_height = 36
    cams[name] = ob
# lights follow the camera for back view: rotate the studio rig instead of re-placing lights
def set_view(name):
    sc.camera = cams[name]
    ang = VIEWS[name]
    for ob in rig.objects:
        if ob.type == "LIGHT":
            base = ob.get("base")
            if base is None: ob["base"] = list(ob.location); base = ob["base"]
            a = math.radians(ang); x, y, z = base
            ob.location = (x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a), z)
            d = ctr - ob.location; ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()

def render(path):
    r.filepath = path; bpy.ops.render.render(write_still=True, scene=sc.name)

# ---------- dev colouring helpers (stored on the scene for the app's palette reference) ----------
PALETTE = {"chest": "#3A6BE0", "shoulders": "#F0904A", "biceps": "#4FA3E8", "triceps": "#7B8CF0", "forearms": "#5CC8C2",
           "abdominals": "#E8C15A", "traps": "#E07A7A", "lats": "#8F6BE0", "middle_back": "#C77BD9", "lower_back": "#D98F6B",
           "neck": "#A6C76B", "glutes": "#E0874A", "abductors": "#E3A86B", "quadriceps": "#4AC0E0", "hamstrings": "#6B9FE0",
           "adductors": "#9FD96B", "calves": "#5AD1A0"}
sc["atrox_palette"] = json.dumps(PALETTE)
def colour_mode(mode, focus=None):
    for o in meshes:
        g = o.get("group", ""); base = TONE.get(o.get("role"), 0.4)
        if mode == "neutral":
            o.color = (base, base * 0.985, base * 0.97, 1)
        elif mode == "groups":
            if g: o.color = (*hex2lin(PALETTE[g]), 1)
            else: o.color = (base * 0.8, base * 0.8 * 0.985, base * 0.8 * 0.97, 1)
        elif mode == "highlight":
            if g == focus: o.color = (*hex2lin(BLUE), 1)
            else: d = base * 0.6; o.color = (d, d * 0.985, d * 0.97, 1)

MODE = argv[2] if len(argv) > 2 else "all"
if MODE in ("all", "neutral"):
    colour_mode("neutral")
    for v in ("front", "back", "side", "front_angled", "back_angled"):
        set_view(v); render(os.path.join(RDIR, f"neutral_{v}.png"))
if MODE in ("all", "dev"):
    colour_mode("groups")
    for v in ("front", "back", "front_angled", "back_angled"):
        set_view(v); render(os.path.join(RDIR, f"groups_{v}.png"))
    colour_mode("highlight", "chest"); set_view("front"); render(os.path.join(RDIR, "highlight_chest_front.png"))
    colour_mode("highlight", "lats"); set_view("back"); render(os.path.join(RDIR, "highlight_lats_back.png"))
colour_mode("neutral"); set_view("front")
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print("STAGE2 DONE", r.engine)
