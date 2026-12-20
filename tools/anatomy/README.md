# Anatomy figure pipeline

These scripts produce the anatomical figure on the Muscles section of the Analysis tab
(`ios/Packages/DesignSystem/Sources/DesignSystem/AnatomyFigure`, drawn by `AnatomyFigureView`).
They run headless in Blender 5.3. The source meshes and the intermediate `.blend` files stay outside the repository.

## Source

- **Data:** BodyParts3D release 3.0 (2011-09-15), `BodyParts3D_3.0_obj_95.zip`, together with `parts_list_e.txt`
  (saved as `pl30.txt`) and `conventional_part_of.txt`. All are from https://dbarchive.biosciencedbc.jp/data/bodyparts3d/20110915/.
- **Licence:** "BodyParts3D, © The Database Center for Life Science licensed under CC Attribution 4.0 International".
  The credit is shown under Profile → About → Open-source licenses.
- **Why 3.0:** release 4.0 lacks the latissimus dorsi and rectus abdominis; 3.0 has both, and the skin.
- **Do not use Z-Anatomy meshes.** They are CC BY-SA 4.0, and the Z-Anatomy maintainer requires apps that use them to
  publish all of their code. See `docs/00-KARARLAR.md` §5.4.

## Chain

```bash
B="blender -b --factory-startup --disable-autoexec"
$B --python bp3d_import.py -- <bp3d_dir> bp3d.blend       # OBJ parts -> one scene in metres, names, skin patches
$B bp3d.blend    --python build.py -- stage1.blend         # selection, stable IDs, 17 app groups, skin caps
$B stage1.blend  --python head_faceless.py -- stage1f.blend # faceless mannequin head, neck rim tucked in
$B stage1f.blend --python pose_volume.py -- stage1p.blend 13 1.6   # A-pose (13°), athletic soft-tissue field
                                                                    # (env ARM_G=0.9, BACK_G=0.7: fuller arms and upper back)
$B stage1p.blend --python sacral_cover.py -- stage1c.blend          # tissue sheet over the lumbar region and sacrum
$B stage1c.blend --python stage2.py -- stage2.blend renders all     # material, lights, cameras, renders (20° views)
$B stage2.blend  --python figure_masks.py -- figure                 # one coverage mask per group and view
python3 app_assets.py renders figure ../../ios/Packages/DesignSystem/Sources/DesignSystem/AnatomyFigure 1200
```

`sacral_cover.py` exists because BodyParts3D has no thoracolumbar fascia or fat over the lower back: without it the
sacrum and the posterior iliac spines show as bare bone between the glutes, with a gap at the top of the cleft. The
sheet is a height field draped over that region from behind; its lumbar part belongs to `lower_back` (it is what you
see of the erectors on a real back), its sacral part has no group.

`export.py` writes a USDZ of the same model for a possible interactive 3D view. The app does not use it.

## App assets

`app_assets.py` crops both views to one shared frame and scales them to 1200 px high (sharp at full width on a 3x phone). For each view it writes:

- `anatomy_<view>_base.png`: the neutral render (RGBA).
- `anatomy_<view>_<muscle>.png`: one grey coverage mask per muscle, posterised to 16 steps; the body occludes correctly.
- `anatomy_<view>_hit.png`: a hit map. Each pixel's value is the 1-based index of its muscle in `Muscle.allCases`, which is alphabetical by raw value; 0 means no muscle.

The helper scripts handle measuring and checking:

- `measure.py`, `measure2.py`, `contour.py`: proportions, widths and the hip outline.
- `ray.py`, `rayscan.py`: name the object under a pixel.
- `preview.py`, `sheet.py`: quick renders and contact sheets.
- `verify_*.py`, `usdprev_fibre.py`: USDZ checks.
