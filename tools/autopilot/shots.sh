#!/bin/bash
# Pictures of screens without a test run: tools/autopilot/shots.sh OUT_DIR [screen[:scroll] ...]
# Uses the installed Debug build with the in-memory demo account, so the simulator's own account is never touched.
# Environment: UDID, LANG_CODE=en|tr, THEME=dark|light, TEXT=accessibility-extra-large, WAIT=seconds, EXTRA="more launch arguments",
# START="-x" for screens before the tabs (onboarding/lifts, onboarding/result …)
UDID=${UDID:-6167C52B-1138-4104-B243-51175030CB77}
APP=${APP:-$(xcrun simctl listapps "$UDID" | grep -oE 'com\.barishizm\.atrox[a-z.]*' | grep -v widgets | sort -u | head -1)}
OUT=$1; shift; mkdir -p "$OUT"
LANG_CODE=${LANG_CODE:-en}; [ "$LANG_CODE" = tr ] && LOCALE=tr_TR || LOCALE=en_US
xcrun simctl ui "$UDID" content_size "${TEXT:-large}" >/dev/null 2>&1
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 >/dev/null 2>&1
screens=("$@")
[ ${#screens[@]} -eq 0 ] && screens=(nutrition nutrition:1 workout workout:1 workout/programs workout/program workout/day workout/create \
  workout/templates workout/library workout/exercise workout/exercise:1 workout/exercise-history workout/history workout/detail \
  workout/weekly workout/live workout/summary workout/summary:1 analysis analysis:1 analysis:2 analysis/muscle analysis/score \
  analysis/score:1 analysis/measurements analysis/add-measurement coach profile profile:1 profile/settings profile/settings:1 \
  profile/workout-settings profile/coach-settings profile/privacy profile/paywall profile/paywall:1 profile/edit profile/about \
  profile/how profile/delete profile/ranking profile/sharing profile/people)
for item in "${screens[@]}"; do
  screen=${item%%:*}; scroll=0; [ "$screen" != "$item" ] && scroll=${item#*:}
  # shellcheck disable=SC2086
  xcrun simctl launch --terminate-running-process "$UDID" "$APP" -uitest-fake-auth -uitest-fake-coach -uitest-fake-social \
    -uitest-fake-health ${START:--uitest-onboarded -uitest-demo-history} -AppleLanguages "($LANG_CODE)" -AppleLocale "$LOCALE" \
    -settings.theme "${THEME:-dark}" -debug-open "$screen" -debug-scroll "$scroll" $EXTRA >/dev/null || echo "launch failed: $item"
  extra=0; [ "$scroll" != 0 ] && extra=2
  sleep $(( ${WAIT:-6} + extra ))
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/$(echo "$item" | tr '/:' '--').png" >/dev/null 2>&1
done
ls "$OUT" | grep -c png
