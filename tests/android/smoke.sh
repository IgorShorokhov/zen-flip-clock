#!/bin/bash
set -u
APP=io.zenflip.app
ACTIVITY=$APP/org.qtproject.qt.android.bindings.QtActivity
OUT=android-screens
FAILED=0
mkdir -p "$OUT"

say() { echo "== $*"; }
fail() { echo "::error::$*"; FAILED=1; }
shot() { sleep "${2:-1.2}"; adb exec-out screencap -p > "$OUT/$1.png"; }
version() { adb shell dumpsys package $APP | sed -n 's/.*versionName=//p' | head -n 1 | tr -d '\r'; }
tap() { adb shell input tap $(( $1 * DENSITY / 160 )) $(( $2 * DENSITY / 160 )); }
back() { adb shell input keyevent KEYCODE_BACK; sleep 1; }

turn() {
    adb shell cmd window user-rotation lock "$1"
    if [ "$1" = 0 ]; then W=$SHORT; H=$LONG; else W=$LONG; H=$SHORT; fi
    sleep 3
}

nav() {
    if [ "$W" -lt "$H" ]; then tap $(( W * (2 * $1 + 1) / 10 )) $(( H - 60 )); else tap 40 $(( 8 + 34 * (2 * $1 + 1) )); fi
}

tab() {
    if [ "$W" -lt "$H" ]; then tap $(( 16 + (W - 84) * (2 * $1 + 1) / 6 )) 28; else tap $(( 92 + 280 * (2 * $1 + 1) / 6 )) 32; fi
}

gear() {
    if [ "$W" -lt "$H" ]; then tap $(( W - 36 )) 28; else tap 40 $(( H - 28 )); fi
}

screens() {
    nav 0; shot "$1-stopwatch"
    nav 2; shot "$1-pomodoro"
    nav 3; shot "$1-now"
    tab 1; shot "$1-day"
    tab 2; shot "$1-tasks"
    nav 4; shot "$1-chat"
    gear; shot "$1-settings" 2
    back
}

DENSITY=$(adb shell wm density | grep -oE '[0-9]+' | tail -n 1)
read -r PX PY < <(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -n 1 | tr x ' ')
SHORT=$(( PX * 160 / DENSITY ))
LONG=$(( PY * 160 / DENSITY ))
say "screen ${SHORT}x${LONG} dp, density $DENSITY"

adb reverse tcp:8094 tcp:8094
adb shell settings put secure immersive_mode_confirmations confirmed
turn 0
curl -fsSL -o apk/old.apk https://github.com/IgorShorokhov/zen-flip-clock/releases/download/v1.2.0/ZenFlip-arm64-v8a.apk
adb install -r apk/old.apk && adb shell am start -W -n $ACTIVITY && shot 00-old 8
adb uninstall $APP
adb install -r apk/current.apk
BEFORE=$(version)
say "installed $BEFORE"
adb logcat -c
adb shell am start -W -n $ACTIVITY
shot 01-clock 6
shot 02-clock-bare 5

screens 10-portrait
nav 3; sleep 1; tab 1; sleep 1
tap $(( W - 44 )) $(( H - 132 ))
shot 20-editor
tap $(( W / 2 )) $(( H - 440 ))
shot 21-editor-keyboard 3
adb shell input text "Test"
shot 22-editor-typed
back; back
nav 4; sleep 1
tap $(( W / 2 - 40 )) $(( H - 128 ))
shot 23-chat-keyboard 3
back

turn 1
screens 30-landscape
nav 1; shot 31-landscape-clock-bare 6
turn 0

say "pairing"
LINK=$(python3 -c 'import sys, urllib.parse; print("zenflip://pair?link=" + urllib.parse.quote("http://127.0.0.1:8094/link#" + sys.argv[1], safe=""))' "$PAIR_TOKEN")
adb shell am start -W -a android.intent.action.VIEW -d "'$LINK'" $APP
shot 40-pair-question 2
tap $(( W - 90 )) $(( H - 76 ))
shot 41-paired 2
gear; shot 42-settings-paired 2
tap 109 365; shot 43-wallpaper-theme 2
adb shell appops set $APP REQUEST_INSTALL_PACKAGES allow
for _ in 1 2 3 4 5; do adb shell input swipe $(( PX / 2 )) $(( PY * 8 / 10 )) $(( PX / 2 )) $(( PY * 3 / 10 )) 200; done
shot 44-update-card
tap $(( W / 2 )) $(( H - 84 ))
shot 45-updating 1
for _ in $(seq 12); do
    [ "$(version)" = "9.9.9" ] && break
    sleep 3
done
shot 46-after-update
AFTER=$(version)
say "version before $BEFORE, after $AFTER"
[ "$AFTER" = "9.9.9" ] || fail "the app did not update itself"

adb shell am start -W -n $ACTIVITY
shot 50-new-version 6
adb shell cmd overlay enable com.android.internal.display.cutout.emulation.tall
turn 1; shot 51-cutout-landscape 4
turn 0; shot 52-cutout-portrait 3
adb shell pidof $APP > /dev/null || fail "the app is not running"
adb logcat -d > "$OUT/logcat.txt"
grep -E "FATAL EXCEPTION|qrc:/.*(Error|not defined|Unable)|Fatal signal" "$OUT/logcat.txt" && fail "errors in the log"
cp "$RUNNER_TEMP/server.log" "$OUT/" 2>/dev/null
exit $FAILED
