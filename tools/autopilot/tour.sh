#!/bin/bash
# Pictures of every screen: tools/autopilot/tour.sh OUT_DIR [testWorkout testLiveWorkout ...]
# Environment: UDID, LANG_CODE=en|tr, THEME=dark|light, TEXT=UICTContentSizeCategoryAccessibilityXL
cd "$(dirname "$0")/../.." || exit 1
UDID=${UDID:-6167C52B-1138-4104-B243-51175030CB77}; OUT=$1; shift; mkdir -p "$OUT"
only=(); for t in "$@"; do only+=("-only-testing:ATROXUITests/ScreenTourUITests/$t"); done
[ ${#only[@]} -eq 0 ] && only=("-only-testing:ATROXUITests/ScreenTourUITests")
TEST_RUNNER_TOUR_DIR="$OUT" TEST_RUNNER_TOUR_LANG=${LANG_CODE:-en} TEST_RUNNER_TOUR_THEME=${THEME:-dark} TEST_RUNNER_TOUR_TEXT=${TEXT:-} \
xcodebuild -project ios/ATROX.xcodeproj -scheme ATROX -destination "platform=iOS Simulator,id=$UDID" \
  -parallel-testing-enabled NO test-without-building "${only[@]}" > "$OUT/tour.log" 2>&1
echo "exit $?"; grep -E "TOUR missing|error:|Executed .* tests" "$OUT/tour.log" | sort -u | cut -c1-220; ls "$OUT" | grep -c png
