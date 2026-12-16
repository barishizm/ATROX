# Reference compositor for the app: neutral render + per-group masks -> level-tinted figure.
# out = base * (1 - a) + (luma(base) * gain * level_colour) * a, with a = mask * strength. Mirrors what the
# SwiftUI view does with one Image per mask and .colorMultiply / blend modes.
# Run: python3 figure_demo.py <render_dir> <mask_dir> <out.png>
import sys, json
import numpy as np
from PIL import Image
rdir, mdir, out = sys.argv[1:4]
INK = np.array([0x16, 0x18, 0x1D]) / 255
LOW, HIGH = np.array([0x3A, 0x6B, 0xE0]) / 255, np.array([0xF0, 0x90, 0x4A]) / 255   # brand blue -> apricot
LEVELS = {"chest": 0.95, "shoulders": 0.8, "triceps": 0.6, "biceps": 0.45, "abdominals": 0.3, "quadriceps": 0.7,
          "lats": 0.85, "traps": 0.55, "middle_back": 0.5, "lower_back": 0.35, "glutes": 0.65, "hamstrings": 0.4, "calves": 0.2}
idx = json.load(open(f"{mdir}/figure_index.json"))
tiles = []
for view in ("front_angled", "back_angled"):
    im = np.asarray(Image.open(f"{rdir}/neutral_{view}.png").convert("RGBA")).astype(float) / 255
    rgb, al = im[..., :3], im[..., 3:]
    luma = (rgb @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
    for g, lv in LEVELS.items():
        m = np.asarray(Image.open(f"{mdir}/{view}_{g}.png").convert("L")).astype(float)[..., None] / 255
        col = LOW * (1 - lv) + HIGH * lv
        rgb = rgb * (1 - m * 0.85) + np.clip(luma * 2.3 * col, 0, 1) * m * 0.85
    comp = rgb * al + INK * (1 - al)
    tiles.append((comp * 255).astype(np.uint8))
Image.fromarray(np.concatenate(tiles, 1)).resize((1000, 900)).save(out)
print("DEMO", out)
