#!/bin/bash
# Films the screen as it is, SECONDS long, while something else drives it: tools/autopilot/tapfilm.sh OUT.mov SECONDS
UDID=${UDID:-6167C52B-1138-4104-B243-51175030CB77}
xcrun simctl io "$UDID" recordVideo --codec h264 --force "$1" >/dev/null 2>&1 & REC=$!
sleep "$2"; kill -INT $REC; wait $REC 2>/dev/null; ls -la "$1"
