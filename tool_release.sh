#!/usr/bin/env bash
# Release-build emulator proof for 1.1.0: clean install, onboarding one
# question per page, first task + timer + Done, home ring, guests, rooms
# locked/rewarded entry, family, full settings, Arabic RTL, paywall prices,
# banner above bottom nav, ad logs. Fails on FATAL or missing core screens.
set -uo pipefail
pkg=com.roidnet.home.cleaning.rotation
out=build/release-emulator
mkdir -p "$out"
fail=0
shot() { local f="$out/$1.png"; for i in 1 2; do adb exec-out screencap -p > "$f" 2>/dev/null; [ -s "$f" ] && break; sleep 2; done; [ -s "$f" ] || { echo "::error::screencap wrote nothing for $1 after two attempts; this lane's evidence would be missing that frame"; exit 1; }; echo "captured $1"; }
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
  local pattern="$1" limit="${2:-90}" t=0 coords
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
  echo "tapw '$pattern': no node matched - the screen is not the one this step expects"
  for i in 1 2; do adb exec-out screencap -p > "/tmp/missed_${pattern// /_}.png" 2>/dev/null; [ -s "/tmp/missed_${pattern// /_}.png" ] && break; sleep 2; done
  [ -s "/tmp/missed_${pattern// /_}.png" ] || { echo "::error::screencap wrote nothing for _}.png after two attempts"; exit 1; }
  echo "dumped the screen to /tmp/missed_${pattern// /_}.png; stopping rather than tapping a guessed point"
  exit 1
sleep "$wait"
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
# Onboarding step 1: rooms (EN or AR depending on device locale; force EN text
# search with Arabic fallback).
if ! wait_node 'Which rooms do you have|ما هي غرف بيتك' 90; then echo "ONBOARDING NOT REACHED"; fail=1; fi
sleep 2; shot 01-onboarding-rooms
tapw '^Next$|^التالي$' 0.5 0.92 3
wait_node 'How many minutes a day|كم دقيقة باليوم' 30 || fail=1
shot 02-onboarding-minutes
tapw '15 minutes|15 دقيقة' 0.5 0.45 2
tapw '^Next$|^التالي$' 0.5 0.92 3
wait_node 'Who helps you|مين يساعدك' 30 || fail=1
shot 03-onboarding-family
tapw '^Skip$|^تخطي$' 0.5 0.85 3
wait_node 'When should we remind you|متى نذكّرك' 30 || fail=1
shot 04-onboarding-reminder
tapw '^Skip$|^تخطي$' 0.5 0.85 4
# First task straight after onboarding, no paywall before first value.
wait_node '^Done$|^تم$' 60 || { echo "FIRST TASK NOT REACHED"; fail=1; }
shot 05-first-task-timer
tapw '^Done$|^تم$' 0.5 0.85 4
wait_node 'Great job|أحسنت' 30 || echo "celebration not found"
shot 06-celebration
# Paywall may appear once after first value; capture then continue free.
sleep 3; shot 07-after-first-value
tapw 'Continue for free|Continue free|تابع مجانًا' 0.5 0.9 3 || true
tapw 'Finish for today|أنهِ لليوم' 0.5 0.7 4 || true
# Interstitial may show after session; close it if present.
sleep 3; shot 08-after-session
back 3
wait_node 'Your home is|بيتك نظيف|Start — one task|ابدأ' 60 || { echo "HOME NOT REACHED"; fail=1; }
sleep 4; shot 09-home-banner-above-nav
# Guests flow.
tapw 'Guests are coming|ضيوف جايين' 0.5 0.75 4
wait_node 'When are they coming|متى جايين' 30 || echo "guest page not reached"
shot 10-guests
back 2
# Rooms tab: dirtiness bars + locked/rewarded.
tapw '^Rooms$|^الغرف$' 0.37 0.95 4
wait_node 'Your rooms|غرف بيتك' 30 || echo "rooms not reached"
shot 11-rooms
adb shell input swipe 540 1800 540 700 400; sleep 2
shot 12-rooms-locked-rewarded
# Family tab.
tapw '^Family$|^العائلة$' 0.62 0.95 4
wait_node "This week|سباق هذا الأسبوع|Family|العائلة" 30 || echo "family not reached"
shot 13-family
# Settings tab: full standard settings.
tapw '^Settings$|^الإعدادات$' 0.87 0.95 4
wait_node '^Settings$|^الإعدادات$' 30 || echo "settings not reached"
shot 14-settings
adb shell input swipe 540 1800 540 600 400; sleep 2
shot 15-settings-scrolled
adb shell input swipe 540 1800 540 600 400; sleep 2
shot 16-settings-developer
# Arabic RTL: switch language (scroll back to top first).
adb shell input swipe 540 600 540 1800 400; sleep 1
adb shell input swipe 540 600 540 1800 400; sleep 2
tapw 'العربية' 0.3 0.3 4 || true
shot 17-settings-arabic-rtl
tapw 'الرئيسية' 0.12 0.95 4 || true
shot 18-home-arabic-rtl
adb logcat -d > "$out/logcat.txt" || true
echo "--- ad log lines ---"
grep -E 'AdsInit:' "$out/logcat.txt" | head -60 || true
grep -E 'AdsInit: (banner|rewarded|interstitial|appopen) (loaded|shown)' "$out/logcat.txt" > "$out/ads-loaded-shown.txt" || true
cat "$out/ads-loaded-shown.txt" || true
if grep -A5 'FATAL EXCEPTION' "$out/logcat.txt" | grep -q "$pkg"; then
  echo "FATAL crash for $pkg"; fail=1
fi
pid=$(adb shell pidof "$pkg" | tr -d '\r')
echo "app pid: ${pid:-none}"
[ -n "$pid" ] || fail=1
ls -la "$out"
exit $fail
