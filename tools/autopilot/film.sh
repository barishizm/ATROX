#!/bin/bash
# Films one screen from launch: tools/autopilot/film.sh OUT.mov SECONDS SCREEN ["extra launch arguments"]
# Idle motion and celebrations are on. Cut it with strip.sh.
UDID=${UDID:-6167C52B-1138-4104-B243-51175030CB77}
APP=${APP:-$(xcrun simctl listapps "$UDID" | grep -oE 'com\.barishizm\.atrox[a-z.]*' | grep -v widgets | sort -u | head -1)}
LANG_CODE=${LANG_CODE:-en}; [ "$LANG_CODE" = tr ] && LOCALE=tr_TR || LOCALE=en_US
xcrun simctl io "$UDID" recordVideo --codec h264 --force "$1" >/dev/null 2>&1 & REC=$!
sleep 1.5
# shellcheck disable=SC2086
xcrun simctl launch --terminate-running-process "$UDID" "$APP" -uitest-fake-auth -uitest-fake-coach -uitest-fake-social \
  -uitest-fake-health ${START:--uitest-onboarded -uitest-demo-history} -uitest-celebrations -AppleLanguages "($LANG_CODE)" \
  -AppleLocale "$LOCALE" -settings.theme "${THEME:-dark}" -debug-open "$3" $4 >/dev/null
sleep "$2"; kill -INT $REC; wait $REC 2>/dev/null; ls -la "$1"
