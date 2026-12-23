#!/bin/bash
# The app at a window size, on the usual simulator: tools/autopilot/duo.sh OUT.jpg 951x669 SCREEN…  (env as in shots.sh)
OUT=$1; SIZE=$2; shift 2; D=$(mktemp -d "${TMPDIR:-/tmp}/duo.XXXXXX")
EXTRA="-debug-window $SIZE $EXTRA" WAIT=${WAIT:-10} "$(dirname "$0")/shots.sh" "$D" "$@" > /dev/null
python3 - "$D" "$SIZE" "$OUT" <<'PY'
import glob, sys
from PIL import Image
folder, size, out = sys.argv[1:]
a, b = map(int, size.split("x")); wide = a > 600; per, width = (3, 850) if wide else (6, 420); shots = []
for name in sorted(glob.glob(folder + "/*.png")):
    image = Image.open(name).convert("RGB"); W, H = image.size; scale = min(W / a, H / b); w, h = int(a * scale), int(b * scale)
    x, y = (W - w) // 2, 0
    shots.append(image.crop((x, y, x + w, y + h)).resize((width, width * b // a)))
    print(name.split("/")[-1])
rows = -(-len(shots) // per); h = width * b // a
sheet = Image.new("RGB", (min(per, len(shots)) * (width + 8), rows * (h + 8)), (120, 120, 120))
for k, image in enumerate(shots): sheet.paste(image, ((k % per) * (width + 8), k // per * (h + 8)))
sheet.save(out, quality=85)
PY
rm -rf "$D"
