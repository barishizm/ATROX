#!/bin/bash
# Taps in events.txt can lie 10 s beside the video on a busy machine: find the moment by looking, not by the number.
# Records tour tests and prints every flash, blink and jump: tools/autopilot/record.sh OUT_DIR testAnalysis [testProfile ...]
# Scrolling and page changes are jumps too: look at the frames (scan VIDEO DIR FROM TO) before calling one a defect.
cd "$(dirname "$0")/../.." || exit 1
. tools/autopilot/device.sh
OUT=$1; shift; mkdir -p "$OUT"
SCAN=${TMPDIR:-/tmp}/atrox-scan
[ "$SCAN" -nt tools/autopilot/scan.swift ] || swiftc -O tools/autopilot/scan.swift -o "$SCAN" || exit 1
xcrun simctl io "$UDID" recordVideo --codec h264 --force "$OUT/flow.mov" > "$OUT/record.log" 2>&1 &
PID=$!; sleep 2; until grep -q "Recording started" "$OUT/record.log" || ! kill -0 $PID 2>/dev/null; do sleep 0.1; done
STARTED=$(python3 -c 'import time; print(time.time())')
UDID=$UDID tools/autopilot/tour.sh "$OUT" "$@"
kill -INT $PID; wait $PID 2>/dev/null
python3 tools/autopilot/events.py "$OUT/tour.log" "$STARTED" > "$OUT/events.txt"   # taps, in seconds of the video
"$SCAN" "$OUT/flow.mov"
