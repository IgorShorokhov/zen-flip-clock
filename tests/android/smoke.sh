#!/bin/bash
set -u
APP=io.zenflip.app
ACTIVITY=$APP/org.qtproject.qt.android.bindings.QtActivity
OUT=android-screens
FAILED=0
mkdir -p "$OUT"

say() { echo "== $*"; }
fail() { echo "::error::$*"; FAILED=1; }
shot() {
    sleep "${2:-1.2}"
    adb exec-out screencap -p > "$OUT/$1.png"
    [ "$(stat -c %s "$OUT/$1.png")" -gt 30000 ] || fail "$1 is an empty screen"
}
version() { adb shell dumpsys package $APP | sed -n 's/.*versionName=//p' | head -n 1 | tr -d '\r'; }
tap() { adb shell input tap $(( $1 * DENSITY / 160 )) $(( $2 * DENSITY / 160 )); }
back() { adb shell input keyevent KEYCODE_BACK; sleep 1; }
front() { adb shell am start -W -n $ACTIVITY > /dev/null; sleep 1; }

turn() {
    adb shell cmd window user-rotation lock "$1"
    if [ "$1" = 0 ]; then W=$SHORT; H=$LONG; else W=$LONG; H=$SHORT; fi
    sleep 3
}

nav() {
    if [ "$W" -lt "$H" ]; then tap $(( W * (2 * $1 + 1) / 10 )) $(( H - 60 )); else tap $(( CUT + 40 )) $(( 8 + 34 * (2 * $1 + 1) )); fi
}

tab() {
    if [ "$W" -lt "$H" ]; then tap $(( 16 + (W - 84) * (2 * $1 + 1) / 6 )) $(( CUT + 28 )); else tap $(( CUT + 92 + 280 * (2 * $1 + 1) / 6 )) 32; fi
}

gear() {
    if [ "$W" -lt "$H" ]; then tap $(( W - 36 )) $(( CUT + 28 )); else tap $(( CUT + 40 )) $(( H - 28 )); fi
}

wait_update() {
    for _ in $(seq 12); do
        [ "$(version)" = "9.9.9" ] && return
        sleep 3
    done
}

screens() {
    nav 0; shot "$1-stopwatch" 2
    nav 2; shot "$1-pomodoro"
    nav 3; shot "$1-now"
    tab 1; shot "$1-day"
    tab 2; shot "$1-tasks"
    nav 4; shot "$1-chat"
    gear; shot "$1-settings" 2
    back; front
}

DENSITY=$(adb shell wm density | grep -oE '[0-9]+' | tail -n 1)
read -r PX PY < <(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -n 1 | tr x ' ')
SHORT=$(( PX * 160 / DENSITY ))
LONG=$(( PY * 160 / DENSITY ))
cutout() {
    (adb shell dumpsys display; adb shell dumpsys window displays) | grep -oE 'DisplayCutout\{insets=Rect\([0-9]+, [0-9]+' | grep -oE '[0-9]+$' | sort -n | tail -n 1
}
for _ in $(seq 10); do
    CUT=$(cutout)
    [ "${CUT:-0}" -gt 0 ] && break
    sleep 2
done
CUT=$(( ${CUT:-0} * 160 / DENSITY ))
[ "$CUT" -gt 0 ] || fail "no display cutout found, taps in landscape would miss"
say "screen ${SHORT}x${LONG} dp, density $DENSITY, cutout $CUT dp"

adb reverse tcp:8094 tcp:8094
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell settings put global hide_error_dialogs 1
turn 0
timeout 60 adb shell am wait-for-broadcast-idle > /dev/null
sleep 30
adb install -r apk/current.apk
BEFORE=$(version)
say "installed $BEFORE"
adb logcat -c
adb shell am start -W -n $ACTIVITY
shot 01-clock 8
shot 02-clock-bare 5
tap $(( W / 2 )) $(( H / 2 )); sleep 1

screens 10-portrait
nav 3; sleep 2; tab 1; sleep 2
tap $(( W - 44 )) $(( H - 132 ))
shot 20-editor 2.5
tap $(( W / 2 )) $(( H - 405 ))
shot 21-editor-keyboard 3
adb shell input text "Test"
shot 22-editor-typed
back; back; front

say "pairing"
LINK=$(python3 -c 'import sys, urllib.parse; print("zenflip://pair?link=" + urllib.parse.quote("http://127.0.0.1:8094/link#" + sys.argv[1], safe=""))' "$PAIR_TOKEN")
adb shell am start -W -a android.intent.action.VIEW -d "'$LINK'" $APP
shot 40-pair-question 4
tap $(( W - 90 )) $(( H - 76 ))
shot 41-paired 3
nav 4; sleep 2
tap $(( W / 2 - 40 )) $(( H - 128 ))
shot 42-chat-keyboard 3
back; front
gear; shot 43-settings-new-version 2
back; front
gear; sleep 2
tap 109 $(( CUT + 365 )); shot 44-wallpaper-theme 2
adb shell appops set $APP REQUEST_INSTALL_PACKAGES allow
for _ in 1 2 3 4 5; do adb shell input swipe $(( PX / 2 )) $(( PY * 8 / 10 )) $(( PX / 2 )) $(( PY * 3 / 10 )) 200; done
shot 45-update-card
tap $(( W / 2 )) $(( H - 84 ))
shot 46-updating 1
wait_update
for attempt in 1 2; do
    [ "$(version)" = "9.9.9" ] && break
    say "update again, attempt $attempt"
    adb shell am force-stop $APP
    front; sleep 9
    adb shell input keyevent KEYCODE_S
    shot 47-again-$attempt 3
    tap $(( W / 2 )) $(( H - 84 ))
    wait_update
done
shot 47-after-update
AFTER=$(version)
say "version before $BEFORE, after $AFTER"
[ "$AFTER" = "9.9.9" ] || fail "the app did not update itself"

adb shell am start -W -n $ACTIVITY
shot 50-new-version 8
adb shell input keyevent KEYCODE_HOME; sleep 2
adb shell am start -W -n $ACTIVITY
shot 51-after-return 3
turn 1; shot 52-after-return-landscape 2
screens 30-landscape
nav 1; shot 31-landscape-clock-bare 6
tap $(( W / 2 )) $(( H / 2 )); sleep 1; nav 3
nav 3; sleep 1
for round in $(seq 12); do
    tab 2; shot 60-round 0.8
    nav 4; shot 60-round 0.8
    gear; shot 60-round 1.5
    back; front
    nav 3; shot 60-round 0.8
done
turn 0; shot 53-portrait-again 1

front
adb shell pidof $APP > /dev/null || fail "the app is not running"
adb logcat -d > "$OUT/logcat.txt"
grep -E "FATAL EXCEPTION|qrc:/.*(Error|not defined|Unable)|Fatal signal" "$OUT/logcat.txt" && fail "errors in the log"
cp "$RUNNER_TEMP/server.log" "$OUT/" 2>/dev/null
exit $FAILED
