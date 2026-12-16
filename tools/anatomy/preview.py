# Quick workbench preview of a stage file: front, back, side at 1/2 res. Args: <out_prefix>
import bpy, sys, math
from mathutils import Vector
out = sys.argv[sys.argv.index("--") + 1]
sc = bpy.data.scenes["ATROX"]; bpy.context.window_manager
objs = [o for o in sc.objects if o.type == "MESH" and not o.hide_render]
mn = Vector((1e9,)*3); mx = Vector((-1e9,)*3)
for o in objs:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c); mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
ctr = (mn+mx)/2; h = mx.z-mn.z
import os
if os.environ.get("FOCUS"):
    z0, z1 = map(float, os.environ["FOCUS"].split(",")); ctr.z = (z0+z1)/2; h = (z1-z0)
    ctr.x += float(os.environ.get("FOCUSX", "0"))
cd = bpy.data.cameras.new("pc"); cd.type = "ORTHO"; cd.ortho_scale = h*1.05; cd.clip_end = 100
cam = bpy.data.objects.new("pc", cd); sc.collection.objects.link(cam); sc.camera = cam
r = sc.render; r.engine = "BLENDER_WORKBENCH"; r.resolution_x = 520; r.resolution_y = 1100; r.film_transparent = False
sh = sc.display.shading; sh.light = "STUDIO"; sh.color_type = "OBJECT"; sh.show_cavity = False; sh.background_type = "VIEWPORT"
sh.background_color = (0.086, 0.094, 0.114)
tones = {"muscle": 0.62, "tendon": 0.8, "bone": 0.85, "skin": 0.55}
for o in objs: v = tones.get(o.get("role"), 0.6); o.color = (v, v*0.97, v*0.95, 1)
import os
for name, rot, off in [("front", (90,0,0), (0,-5,0)), ("back", (90,0,180), (0,5,0)), ("side", (90,0,90), (5,0,0))]:
    cam.location = ctr + Vector(off); cam.rotation_euler = [math.radians(a) for a in rot]
    r.filepath = f"{out}_{name}.png"; bpy.ops.render.render(write_still=True, scene=sc.name)
print("BBOX", tuple(round(x,3) for x in mn), tuple(round(x,3) for x in mx))
