# Sourced by the other scripts: the simulator tests run on. Never the user's own (iPhone 14, 6167C52B…): iOS sometimes starts
# the freshly installed app in the background without the test arguments, the test then drives the real store, and a tour
# "saves" workouts into the account signed in there (happened on 22 December).
UDID=${UDID:-786A5733-FABB-469D-B69E-B554BD5C894B}   # "ATROX Autopilot iPhone 14", iOS 27.3, nobody signed in
if [[ $UDID == 6167C52B-* ]]; then echo "That simulator holds the user's account; tests do not run on it."; exit 1; fi
