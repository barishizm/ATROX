#!/bin/bash
# Local test gate for the autopilot run. Copies the simulator app's data first, runs, then prints only the verdict.
#   tools/autopilot/test.sh build            build the app and the tests
#   tools/autopilot/test.sh unit [Suite...]  app unit tests (all, or the named suites)
#   tools/autopilot/test.sh ui [Suite...]    UI tests, one after another
#   tools/autopilot/test.sh pkg [Name...]    Swift package tests (all four by default)
#   tools/autopilot/test.sh lint             the cheap CI checks
cd "$(dirname "$0")/../.." || exit 1
UDID=${UDID:-6167C52B-1138-4104-B243-51175030CB77}   # iPhone 14, iOS 27.3
LOGS=${LOGS:-${TMPDIR:-/tmp}/atrox-autopilot}; mkdir -p "$LOGS"
DEST="platform=iOS Simulator,id=$UDID"
XC=(xcodebuild -project ios/ATROX.xcodeproj -scheme ATROX -destination "$DEST" -parallel-testing-enabled NO)
FILTER='Test run with|Executed [1-9][0-9]* test|TEST (EXECUTE |BUILD )?(FAILED|SUCCEEDED)|✘|: error:|^error:|: warning:|failed \('

backup() {
  local group; group=$(xcrun simctl get_app_container "$UDID" com.barishizm.atrox.debug group.com.barishizm.atrox.debug 2>/dev/null) || return 0
  local to="$LOGS/backup-$(date +%m%d-%H%M%S)"; mkdir -p "$to"
  cp -p "$group/Library/Application Support/"ATROX.store* "$to/" 2>/dev/null
  ls -dt "$LOGS"/backup-* | tail -n +11 | xargs rm -rf
}
run() { local log="$LOGS/$1.log"; shift; "$@" > "$log" 2>&1; local code=$?; grep -E "$FILTER" "$log" | cut -c1-260 | sort -u | tail -40; echo "exit $code  ($log)"; return $code; }

mode=$1; shift; date; status=0
case $mode in
  build) (cd ios && xcodegen generate --quiet) ; run build "${XC[@]}" build-for-testing || status=1 ;;
  unit|ui)
    backup; target=ATROXTests; [ "$mode" = ui ] && target=ATROXUITests
    only=(); for s in "$@"; do only+=("-only-testing:$target/$s"); done; [ ${#only[@]} -eq 0 ] && only=("-only-testing:$target")
    run "$mode" "${XC[@]}" test-without-building "${only[@]}" || status=1 ;;
  pkg) [ $# -eq 0 ] && set -- StrengthKit DesignSystem CoachKit DataKit
    for p in "$@"; do echo "== $p"; run "pkg-$p" swift test --package-path "ios/Packages/$p" || status=1; done ;;
  lint)
    for s in test_check_localization check_localization test_check_privacy_manifest check_privacy_manifest; do run "$s" python3 "tools/$s.py" || status=1; done
    run recipes python3 tools/recipes/build_recipes.py --check || status=1
    if command -v swiftlint >/dev/null; then swiftlint lint --strict --quiet | tail -30; [ "${PIPESTATUS[0]}" -eq 0 ] || status=1; else echo "swiftlint not installed"; fi ;;
  *) sed -n 2,8p "$0"; exit 2 ;;
esac
date; exit $status
