# Static app figure: for each angled view, one anti-aliased coverage mask per app muscle group, rendered with the
# full body as occluder, plus a silhouette. The app tints the neutral render with mask_g * colour(level of g).
# Run: blender -b stage2.blend --python figure_masks.py -- <out_dir>
import bpy, sys, os, json
OUT = sys.argv[sys.argv.index("--") + 1]; os.makedirs(OUT, exist_ok=True)
sc = bpy.data.scenes["ATROX"]
meshes = [o for o in sc.objects if o.type == "MESH"]
groups = sorted({o.get("group") for o in meshes if o.get("group")})
r = sc.render
r.engine = "BLENDER_WORKBENCH"; r.film_transparent = False
r.image_settings.file_format = "PNG"; r.image_settings.color_mode = "BW"; r.image_settings.color_depth = "8"
sc.display.render_aa = "32"
sh = sc.display.shading; sh.light = "FLAT"; sh.color_type = "OBJECT"; sh.background_type = "VIEWPORT"; sh.background_color = (0, 0, 0)
sh.show_cavity = False; sh.show_object_outline = False; sh.show_shadows = False; sh.show_specular_highlight = False
sc.view_settings.view_transform = "Standard"; sc.view_settings.look = "None"
cams = {o.name[4:]: o for o in sc.objects if o.type == "CAMERA"}
index = {"views": {}, "groups": groups, "resolution": [r.resolution_x, r.resolution_y]}
for view in ("front_angled", "back_angled"):
    sc.camera = cams[view]; index["views"][view] = []
    for g in groups + ["_silhouette"]:
        for o in meshes:
            on = (g == "_silhouette") or (o.get("group") == g)
            o.color = (1, 1, 1, 1) if on else (0, 0, 0, 1)
        f = f"{view}_{g.lstrip('_')}.png"; r.filepath = os.path.join(OUT, f)
        bpy.ops.render.render(write_still=True, scene=sc.name); index["views"][view].append(f)
json.dump(index, open(os.path.join(OUT, "figure_index.json"), "w"), indent=1)
print("MASKS", len(groups), "groups x", len(index["views"]), "views ->", OUT)
