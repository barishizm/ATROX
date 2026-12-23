#!/bin/bash
# The app at a window size, on the usual simulator: tools/autopilot/duo.sh OUT.jpg 951x669 SCREEN…  (env as in shots.sh)
# Taken in strips at the real size and put together, so that positions on the screen are right.
OUT=$1; SIZE=$2; shift 2; D=$(mktemp -d "${TMPDIR:-/tmp}/duo.XXXXXX"); BASE=$EXTRA
for ((X = 0; X < ${SIZE%x*}; X += 390)); do
  EXTRA="-debug-window $SIZE -debug-window-x $X $BASE" WAIT=${WAIT:-10} "$(dirname "$0")/shots.sh" "$D/$X" "$@" > /dev/null
done
python3 - "$D" "$SIZE" "$OUT" <<'PY'
import glob, os, sys
from PIL import Image
folder, size, out = sys.argv[1:]
a, b = map(int, size.split("x")); per, width = (3, 850) if a > 600 else (6, 420); shots = []
for name in sorted(os.path.basename(p) for p in glob.glob(folder + "/0/*.png")):
    whole = None
    for x in range(0, a, 390):
        strip = Image.open(f"{folder}/{x}/{name}").convert("RGB"); f = strip.size[0] / 390
        if whole is None: whole = Image.new("RGB", (int(a * f), int(b * f)))
        whole.paste(strip, (int(x * f), 0))
    shots.append(whole.resize((width, width * b // a))); print(name)
rows = -(-len(shots) // per); h = width * b // a
sheet = Image.new("RGB", (min(per, len(shots)) * (width + 8), rows * (h + 8)), (120, 120, 120))
for k, image in enumerate(shots): sheet.paste(image, ((k % per) * (width + 8), k // per * (h + 8)))
sheet.save(out, quality=85)
PY
rm -rf "$D"
