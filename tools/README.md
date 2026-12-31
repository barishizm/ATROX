# tools/

Scripts for content, artwork and checks. Nothing here is part of the app at run time. Run the scripts from the repository root unless noted.

| Path | Purpose |
|---|---|
| `catalog/` | Exercise catalogue: import, translation, scoring taxonomy, images, publishing |
| `recipes/` | Recipe catalogue with calculated calories and macros |
| [`musclemap/`](musclemap/README.md) | Muscle map paths as Swift data |
| [`anatomy/`](anatomy/README.md) | Rendered anatomy figure (Blender) |
| `mascot/` | Cuts the mascot pictures into layers that can move |
| `widgets/` | Small copies of the app's pictures for the widgets |
| `store/` | App Store screenshots and preview videos |
| `release/` | `testflight.py`: builds for TestFlight and refuses to upload unless the app and the production server fit together |
| `autopilot/` | Local build, screenshots and recordings in the simulator |

## Repository checks

| Script | Checks |
|---|---|
| `scan-secrets.sh` | Tracked files contain no credentials |
| `check_localization.py` | Every text is translated, with matching format specifiers |
| `check_privacy_manifest.py` | Privacy manifests match the APIs the code uses |
| `test_web_csp.py` | The script hash in `web/vercel.json` is current |
| `unused_strings.py` | Lists texts no source file names (not run in CI) |

## Exercise catalogue

A Python project of its own (`uv`), based on free-exercise-db; see [`catalog/SOURCES.md`](catalog/SOURCES.md) and
[`catalog/IMAGES.md`](catalog/IMAGES.md).

```bash
cd tools/catalog
uv run catalog-import            # download and normalise the source
uv run catalog-taxonomy          # scoring taxonomy
uv run catalog-translate check   # Turkish texts; "run" translates missing ones
uv run catalog-images build      # thumbnails
uv run catalog-build             # out/catalog.v*.json and the copy in the app
uv run catalog-seed --dry-run    # what publishing to Supabase would change
```

`catalog-seed` without `--dry-run` and `catalog-images upload` write to Supabase and need the service key.

## Recipes

`recipes/build_recipes.py` writes `ios/App/Resources/recipes.v1.json` from `recipes.json` and `ingredients.json`. With `--check` it only
verifies that the committed file is current, as CI does.

## Store pictures

`store/shoot.sh` photographs the installed Debug build with made-up data, and `store/compose.py` turns the pictures into screenshots.
`store/preview.py` makes the preview videos from recordings by `autopilot/film.sh`.

## Autopilot

`autopilot/build.sh` makes an incremental Debug build and installs it; `autopilot/shots.sh OUT_DIR [screen ...]` takes pictures of single
screens. The simulator IDs in these scripts belong to one Mac: set `UDID` (and `DERIVED` for the build folder) to use your own.

## Generated artwork

These pictures were generated with Higgsfield; the people in them do not exist. All paths are under `ios/App/Resources/`.

| Files | Notes |
|---|---|
| `recipe-<id>.jpg` | GPT Image 2.6, 1168 × 880. Prompts in `recipes/photo_prompts.json`: join the recipe's prompt with `_style`, make a 4:3 picture and save it as JPEG at quality 82 |
| `Assets.xcassets/Meal{Breakfast,Lunch,Dinner,Snack}.imageset` | GPT Image 2.6, transparent, 1024 × 1024. "Soft 3D icon, matte felt texture like a plush toy". Cropped with 4% padding, saved at 72 and 108 px |
| `Assets.xcassets/Water{Tea,Glass,Large,Jug}.imageset` | Made the same way |
| `Assets.xcassets/Train*.imageset`, `Meal*Photo.imageset` | 4:5, saved at 1080 × 1350, JPEG quality 80. One scene for all: a dark gym at night, cold blue light from the left, faint warm light from the right, the lower 40% black for the titles |
| `Assets.xcassets/Setup*.imageset` | Photographs of the first setup |
