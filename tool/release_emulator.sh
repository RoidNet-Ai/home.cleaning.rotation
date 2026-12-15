#!/usr/bin/env bash
# Release-build emulator proof: clean install (no seeded data), cold launch,
# home -> time choice -> rooms (free/locked) -> locked paywall -> packs ->
# settings -> Arabic. Fails on FATAL/crash in logcat or missing home screen.
set -uo pipefail
pkg=com.roidnet.home.cleaning.rotation
out=build/release-emulator
mkdir -p "$out"
fail=0
shot() { adb exec-out screencap -p > "$out/$1.png" || true; echo "captured $1"; }
back() { adb shell input keyevent 4 || true; sleep "${1:-2}"; }
dump_ui() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
}
find_node() {
  dump_ui
  python3 - "$1" <<'PY'
import re, sys, xml.etree.ElementTree as ET
try: root = ET.parse('/tmp/ui.xml').getroot()
except Exception: sys.exit(0)
pat = re.compile(sys.argv[1])
for node in root.iter('node'):
    text = (node.get('text') or '') + ' ' + (node.get('content-desc') or '')
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if text.strip() and pat.search(text) and m:
        print((int(m.group(1))+int(m.group(3)))//2, (int(m.group(2))+int(m.group(4)))//2)
        break
PY
}
wait_node() {
  local pattern="$1" limit="${2:-120}" t=0 coords
  while [ "$t" -lt "$limit" ]; do
    coords=$(find_node "$pattern")
    if [ -n "$coords" ]; then echo "'$pattern' on screen after ${t}s"; return 0; fi
    sleep 3; t=$((t+3))
  done
  echo "'$pattern' never appeared"; return 1
}
tapw() {
  local pattern="$1" fx="${2:-0.5}" fy="${3:-0.5}" wait="${4:-3}" coords
  coords=$(find_node "$pattern")
  if [ -n "$coords" ]; then echo "tap '$pattern' at $coords"; adb shell input tap $coords || true; sleep "$wait"; return 0; fi
  local size w h x y
  size=$(adb shell wm size | tr -d '\r' | awk -F'[: ]+' '{print $NF}')
  w=${size%x*}; h=${size#*x}
  x=$(python3 -c "print(int($w*$fx))"); y=$(python3 -c "print(int($h*$fy))")
  echo "no node for '$pattern', tapping $x,$y"; adb shell input tap "$x" "$y" || true; sleep "$wait"
}
echo "waiting for device"; adb wait-for-device
for s in window_animation_scale transition_animation_scale animator_duration_scale; do
  adb shell settings put global "$s" 0 || true
done
adb shell wm size || true
echo "clean install release APK"
adb uninstall "$pkg" >/dev/null 2>&1 || true
adb install build/app/outputs/flutter-apk/app-release.apk || exit 1
adb logcat -c || true
echo "cold launch"
adb shell am start -W -n "$pkg/com.roidnet.home_cleaning_rotation.MainActivity"
sleep 10
# UMP consent may appear first; accept/continue if present.
tapw '^(Consent|Agree|Accept|Continue|Got it)$' 0.5 0.85 3 || true
if ! wait_node 'How much time' 90; then echo "HOME NOT REACHED"; fail=1; fi
sleep 2; shot 01-home
tapw '10 min' 0.18 0.20 4
wait_node 'What are you cleaning for' 30 || fail=1
shot 02-choice
tapw 'Your rooms' 0.5 0.62 4
wait_node 'Only include the spaces' 30 || fail=1
shot 03-rooms-free-locked
# Scroll to locked rooms and tap one (locked rows show free/locked counts).
adb shell input swipe 540 1800 540 700 400; sleep 2
shot 04-rooms-scrolled
tapw 'locked' 0.5 0.5 5
wait_node 'Explore the full version|Watch an ad|Continue for free' 30 || echo "paywall text not found (store may have no prices yet)"
shot 05-paywall
tapw 'Continue for free' 0.5 0.9 3
wait_node 'Only include the spaces' 30 || true
back 2
wait_node 'What are you cleaning for' 30 || true
# Packs: back to choice if needed, then Cleaning packs.
tapw 'Cleaning packs' 0.5 0.5 4
wait_node 'What are you getting ready for' 30 || echo "packs page not reached"
shot 06-packs
back 2
tapw 'Settings' 0.93 0.06 4
wait_node 'Settings' 30 || echo "settings not reached"
shot 07-settings
tapw 'العربية' 0.3 0.3 4
shot 08-settings-arabic
adb logcat -d > "$out/logcat.txt" || true
if grep -E 'FATAL EXCEPTION|AndroidRuntime.*FATAL|Process .* has died' "$out/logcat.txt" | grep -v 'FATAL EXCEPTION: ' ; then :; fi
if grep -A5 'FATAL EXCEPTION' "$out/logcat.txt" | grep -q "$pkg"; then
  echo "FATAL crash for $pkg"; fail=1
fi
pid=$(adb shell pidof "$pkg" | tr -d '\r')
echo "app pid: ${pid:-none}"
[ -n "$pid" ] || fail=1
ls -la "$out"
exit $fail
