#!/bin/bash
# Records tour tests and prints every flash, blink and jump: tools/autopilot/record.sh OUT_DIR testAnalysis [testProfile ...]
# Scrolling and page changes are jumps too: look at the frames (scan VIDEO DIR FROM TO) before calling one a defect.
cd "$(dirname "$0")/../.." || exit 1
UDID=${UDID:-6167C52B-1138-4104-B243-51175030CB77}; OUT=$1; shift; mkdir -p "$OUT"
SCAN=${TMPDIR:-/tmp}/atrox-scan
[ "$SCAN" -nt tools/autopilot/scan.swift ] || swiftc -O tools/autopilot/scan.swift -o "$SCAN" || exit 1
xcrun simctl io "$UDID" recordVideo --codec h264 --force "$OUT/flow.mov" > "$OUT/record.log" 2>&1 &
PID=$!; sleep 2
UDID=$UDID tools/autopilot/tour.sh "$OUT" "$@"
kill -INT $PID; wait $PID 2>/dev/null
"$SCAN" "$OUT/flow.mov"
