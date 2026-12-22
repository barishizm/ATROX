#!/bin/bash
# Film strip of a recording: tools/autopilot/strip.sh VIDEO FROM TO OUT.jpg [MAX_FRAMES=12] [WIDTH=200]
# Seconds from the start of the video. Frames are spread evenly; the name of each is its time.
cd "$(dirname "$0")/../.." || exit 1
SCAN=${TMPDIR:-/tmp}/atrox-scan
[ "$SCAN" -nt tools/autopilot/scan.swift ] || swiftc -suppress-warnings -O tools/autopilot/scan.swift -o "$SCAN" || exit 1
D=$(mktemp -d "${TMPDIR:-/tmp}/strip.XXXXXX") || exit 1; "$SCAN" "$1" "$D" "$2" "$3" > /dev/null
python3 - "$D" "${5:-12}" > "$D/list" <<'PY'
import sys
from pathlib import Path
files = sorted(Path(sys.argv[1]).glob("*.png")); n = int(sys.argv[2])
if len(files) > n: files = [files[round(i * (len(files) - 1) / (n - 1))] for i in range(n)]
print("\n".join(map(str, files)))
PY
echo "$(ls "$D"/*.png | wc -l) frames"; python3 tools/autopilot/sheet.py "$4" "${6:-200}" $(cat "$D/list"); rm -rf "$D"
