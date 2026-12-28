# App assets for the static figure: crop both angled views to one shared frame, scale to the display height, and
# write per view: the neutral base (RGBA), 17 group masks (8-bit grey) and a hit map (8-bit, value = 1-based index
# of the group in Muscle.allCases order, which is alphabetical by raw value; 0 = no muscle).
# Run: python3 app_assets.py <render_dir> <mask_dir> <out_dir> [height]
import sys, os, json
import numpy as np
from PIL import Image
rdir, mdir, out = sys.argv[1:4]; H = int(sys.argv[4]) if len(sys.argv) > 4 else 1200
os.makedirs(out, exist_ok=True)
idx = json.load(open(os.path.join(mdir, "figure_index.json")))
groups = sorted(idx["groups"])
assert len(groups) == 17, groups
views = {"front": "front_angled", "back": "back_angled"}
box = None
for v in views.values():
    a = np.asarray(Image.open(os.path.join(rdir, f"neutral_{v}.png")).convert("RGBA"))[..., 3]
    ys, xs = np.nonzero(a > 4)
    b = np.array([xs.min(), ys.min(), xs.max() + 1, ys.max() + 1])
    box = b if box is None else np.array([min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3])])
pad = 8; box = (int(box[0] - pad), int(box[1] - pad), int(box[2] + pad), int(box[3] + pad))
W = round((box[2] - box[0]) * H / (box[3] - box[1]))
def fit(im, resample=Image.LANCZOS): return im.crop(box).resize((W, H), resample)
for face, v in views.items():
    fit(Image.open(os.path.join(rdir, f"neutral_{v}.png")).convert("RGBA")).save(os.path.join(out, f"anatomy_{face}_base.png"), optimize=True)
    stack = []
    # Seen only through gaps from the wrong side: a sliver nobody means to touch.
    hidden = {"front": {"glutes", "lower_back", "middle_back"}, "back": {"chest"}}[face]
    for g in groups:
        m = fit(Image.open(os.path.join(mdir, f"{v}_{g}.png")).convert("L"))
        m = m.point(lambda v: min(255, round(v / 17) * 17))  # 16 grey steps: same edge, a fraction of the bytes
        if g in hidden: m = Image.new("L", m.size, 0)
        m.save(os.path.join(out, f"anatomy_{face}_{g}.png"), optimize=True); stack.append(np.asarray(m))
    S = np.stack(stack)                                  # 17 x H x W
    hit = np.where(S.max(0) >= 128, S.argmax(0) + 1, 0).astype(np.uint8)
    Image.fromarray(hit, "L").save(os.path.join(out, f"anatomy_{face}_hit.png"), optimize=True)
    present = sorted({groups[i - 1] for i in np.unique(hit) if i})
    print(face, "size", (W, H), "groups visible", len(present))
print("crop", box)
