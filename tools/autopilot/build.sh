#!/bin/bash
# Incremental Debug build, installed on the simulator: tools/autopilot/build.sh   (UDID, DERIVED to override)
cd "$(dirname "$0")/../.." || exit 1
UDID=${UDID:-6167C52B-1138-4104-B243-51175030CB77}
DERIVED=${DERIVED:-"$HOME/Library/Application Support/Claude/simulator-builds/ee443ffd9b572ee1/DerivedData"}
LOG=${TMPDIR:-/tmp}/atrox-build.log
START=$(date +%s)
(cd ios && xcodegen generate >/dev/null)
xcodebuild -project ios/ATROX.xcodeproj -scheme ATROX -configuration Debug -skipMacroValidation COMPILER_INDEX_STORE_ENABLE=NO \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DERIVED" build > "$LOG" 2>&1
CODE=$?
echo "build exit $CODE after $(( $(date +%s) - START )) s"
if [ $CODE -ne 0 ]; then grep -E "error:" "$LOG" | sort -u | cut -c1-300 | head -30; exit $CODE; fi
[ -n "$NO_INSTALL" ] || xcrun simctl install "$UDID" "$DERIVED/Build/Products/Debug-iphonesimulator/ATROX.app" && echo installed
