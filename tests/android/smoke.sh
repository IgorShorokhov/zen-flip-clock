#!/bin/bash
set -u
APP=io.zenflip.app
OUT=android-screens
FAILED=0
mkdir -p "$OUT"

say() { echo "== $*"; }
fail() { echo "::error::$*"; FAILED=1; }
shot() { sleep "${2:-1.5}"; adb exec-out screencap -p > "$OUT/$1.png"; }
version() { adb shell dumpsys package $APP | sed -n 's/.*versionName=//p' | head -n 1 | tr -d '\r'; }
dump() { adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1; adb exec-out cat /sdcard/ui.xml; }
tap_dp() { adb shell input tap $(( $1 * DENSITY / 160 )) $(( $2 * DENSITY / 160 )); }

tap_text() {
    local point
    for _ in 1 2 3 4 5 6; do
        point=$(dump | python3 -c '
import re, sys
import xml.etree.ElementTree as tree
text = sys.stdin.read()
root = tree.fromstring(text[text.index("<"):])
for node in root.iter("node"):
    if sys.argv[1].lower() in (node.get("text", "").lower(), node.get("content-desc", "").lower()):
        x1, y1, x2, y2 = map(int, re.findall(r"-?\d+", node.get("bounds")))
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
' "$1" 2>/dev/null)
        if [ -n "$point" ]; then
            adb shell input tap $point
            return 0
        fi
        sleep 2
    done
    dump > "$OUT/no-$1.xml"
    return 1
}

rotate() {
    adb shell settings put system accelerometer_rotation 0
    adb shell settings put system user_rotation "$1"
    sleep 3
}

DENSITY=$(adb shell wm density | grep -oE '[0-9]+' | tail -n 1)
read -r WIDTH HEIGHT < <(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -n 1 | tr x ' ')
W=$(( WIDTH * 160 / DENSITY ))
H=$(( HEIGHT * 160 / DENSITY ))
say "screen ${W}x${H} dp, density $DENSITY"

adb shell cmd overlay enable com.android.internal.display.cutout.emulation.hole
adb reverse tcp:8094 tcp:8094
adb install -r apk/current.apk
BEFORE=$(version)
say "installed $BEFORE"
adb logcat -c
adb shell am start -W -n $APP/org.qtproject.qt.android.bindings.QtActivity
shot 01-clock 6
shot 02-clock-bare 5

screens() {
    local prefix=$1 name
    for name in Секундомер Помодоро План Чат; do
        tap_text "$name" || fail "no button $name ($prefix)"
        shot "$prefix-$name" 1.5
    done
    tap_text План
    tap_text Задачи || fail "no tab Задачи ($prefix)"
    shot "$prefix-Задачи"
    tap_text День
    shot "$prefix-День"
    tap_text Настройки || fail "no settings button ($prefix)"
    shot "$prefix-Настройки" 2
    adb shell input keyevent KEYCODE_BACK
    sleep 1
}

rotate 0
screens 10-portrait
tap_text "Новый блок" || fail "no new block button"
shot 20-editor
tap_text "Что делаем" || true
shot 21-editor-keyboard 3
adb shell input text "Test"
shot 22-editor-typed 2
adb shell input keyevent KEYCODE_BACK
sleep 1
adb shell input keyevent KEYCODE_BACK
sleep 1
tap_text Чат
tap_text "Что спланировать?" || true
shot 23-chat-keyboard 3
adb shell input keyevent KEYCODE_BACK
sleep 1

rotate 1
screens 30-landscape
rotate 0

say "pairing"
LINK=$(python3 -c 'import sys, urllib.parse; print("zenflip://pair?link=" + urllib.parse.quote("http://127.0.0.1:8094/link#" + sys.argv[1], safe=""))' "$PAIR_TOKEN")
adb shell am start -W -a android.intent.action.VIEW -d "'$LINK'" $APP
shot 40-pair-question 2
tap_text Подключить || fail "no pairing button"
shot 41-paired 3
adb shell appops set $APP REQUEST_INSTALL_PACKAGES allow
tap_text Обновить || fail "no update message"
sleep 4
shot 42-update 1
for _ in $(seq 20); do
    [ "$(version)" = "9.9.9" ] && break
    for button in Update Install; do
        dump | grep -q "text=\"$button\"" && tap_text "$button"
    done
    sleep 2
done
shot 43-after-update 2
AFTER=$(version)
say "version before $BEFORE, after $AFTER"
[ "$AFTER" = "9.9.9" ] || fail "the app did not update itself"
adb shell am start -W -n $APP/org.qtproject.qt.android.bindings.QtActivity
shot 44-new-version 6
adb shell pidof $APP > /dev/null || fail "the app is not running"
adb logcat -d > "$OUT/logcat.txt"
grep -E "FATAL EXCEPTION|qrc:/.*(Error|not defined|Unable)|libc.*Fatal signal" "$OUT/logcat.txt" && fail "errors in the log"
cp "$RUNNER_TEMP/server.log" "$OUT/" 2>/dev/null
exit $FAILED
