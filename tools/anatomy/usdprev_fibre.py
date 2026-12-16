# Re-import the USDZ and render an EEVEE close-up of the upper arm and chest, with and without the fibre normal map.
import bpy, sys, math
from mathutils import Vector
args = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.wm.usd_import(filepath=args[0])
sc = bpy.context.scene
objs = [o for o in sc.objects if o.type == "MESH"]
print("IMPORTED", len(objs), sum(len(o.data.polygons) for o in objs))
r = sc.render; r.engine = "BLENDER_EEVEE"; r.resolution_x = 900; r.resolution_y = 700; sc.eevee.taa_render_samples = 32
sc.view_settings.view_transform = "AgX"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[1].default_value = 0.25
ld = bpy.data.lights.new("k", "SUN"); ld.energy = 3.5; L = bpy.data.objects.new("k", ld); sc.collection.objects.link(L); L.rotation_euler = (math.radians(55), 0, math.radians(-35))
cd = bpy.data.cameras.new("c"); cd.lens = 85; cam = bpy.data.objects.new("c", cd); sc.collection.objects.link(cam); sc.camera = cam
tgt = Vector((0.22, -0.0, 1.22))   # model left shoulder/upper arm (Y-up import converted back to Z-up)
cam.location = tgt + Vector((0.25, -0.75, 0.1)); cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
mat = bpy.data.materials.get("atrox_muscle")
nm = [n for n in mat.node_tree.nodes if n.type == "NORMAL_MAP" or n.type == "TEX_IMAGE"]
print("MUSCLE NODES", [n.type for n in mat.node_tree.nodes])
r.filepath = args[1] + "_with.png"; bpy.ops.render.render(write_still=True)
bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
for l in list(bsdf.inputs["Normal"].links): mat.node_tree.links.remove(l)
r.filepath = args[1] + "_without.png"; bpy.ops.render.render(write_still=True)
