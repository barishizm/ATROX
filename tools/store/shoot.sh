#!/bin/bash
# The app pictures behind the App Store screenshots, in both languages: tools/store/shoot.sh RAW_DIR
# Uses the installed Debug build with made-up data (-debug-showcase; the man of 66 kg has scores on two levels).
# Then: python3 tools/store/compose.py RAW_DIR OUT_DIR
cd "$(dirname "$0")/../.." || exit 1
export EXTRA="-debug-showcase -debug-man -debug-weight 66"
for LANG_CODE in ${LANGS:-en tr}; do
  export LANG_CODE
  WAIT=12 tools/autopilot/shots.sh "$1/$LANG_CODE" analysis analysis/score:1 workout workout/templates workout/exercise-history nutrition coach
  WAIT=14 tools/autopilot/shots.sh "$1/$LANG_CODE" workout/summary workout/summary:1
  WAIT=13 tools/autopilot/shots.sh "$1/$LANG_CODE" workout/live-rest
  EXTRA="$EXTRA -debug-page 6" WAIT=9 tools/autopilot/shots.sh "$1/$LANG_CODE" recap/year
done
