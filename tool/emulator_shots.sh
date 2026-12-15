#!/usr/bin/env bash
# Runs on the CI runner inside an Android emulator: installs the capture build,
# walks the app by its own on-screen text, and captures real screenshots from
# the device. CAPTURE_LOCALE picks the language of the walk (en or ar).
set -uo pipefail

pkg=com.roidnet.home.cleaning.rotation
out=build/emulator-shots
mkdir -p "$out"

shot() { adb exec-out screencap -p > "$out/$1.png" || true; echo "captured $1"; }
back() { adb shell input keyevent 4 || true; sleep "${1:-2}"; }

dump_ui() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
}

# Prints "x y" for the first node whose text or content-desc matches the regex.
find_node() {
  dump_ui
  python3 - "$1" <<'PY'
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    sys.exit(0)
pat = re.compile(sys.argv[1])
for node in root.iter('node'):
    text = (node.get('text') or '') + ' ' + (node.get('content-desc') or '')
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (text.strip() and pat.search(text) and m):
        continue
    print((int(m.group(1)) + int(m.group(3))) // 2,
          (int(m.group(2)) + int(m.group(4))) // 2)
    break
PY
}

# Prints "x y" for the nth checkable node on screen (0-based).
find_box() {
  dump_ui
  python3 - "$1" <<'PY'
import sys, xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    sys.exit(0)
want = int(sys.argv[1])
seen = 0
for node in root.iter('node'):
    if node.get('checkable') != 'true':
        continue
    import re
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not m:
        continue
    if seen == want:
        print((int(m.group(1)) + int(m.group(3))) // 2,
              (int(m.group(2)) + int(m.group(4))) // 2)
        break
    seen += 1
PY
}

wait_node() {
  local pattern="$1" limit="${2:-150}" t=0 coords
  while [ "$t" -lt "$limit" ]; do
    coords=$(find_node "$pattern")
    if [ -n "$coords" ]; then echo "'$pattern' on screen after ${t}s"; return 0; fi
    sleep 3; t=$((t + 3))
  done
  echo "'$pattern' never appeared"; return 1
}

# Taps the node matching a regex, retrying the lookup before falling back to a
# fraction of the screen (fx fy, 0-1). Every tap goes through here so a missed
# dump never turns into a silent no-op.
tapw() {
  local pattern="$1" fx="${2:-0.5}" fy="${3:-0.5}" wait="${4:-3}" tries="${5:-3}" coords
  local t=0
  while [ "$t" -lt "$tries" ]; do
    coords=$(find_node "$pattern")
    if [ -n "$coords" ]; then
      echo "tap '$pattern' at $coords"
      adb shell input tap $coords || true
      sleep "$wait"
      return 0
    fi
    sleep 2; t=$((t + 1))
  done
  local size w h
  size=$(adb shell wm size | tr -d '\r' | awk -F'[: ]+' '{print $NF}')
  w=${size%x*}; h=${size#*x}
  local x y
  x=$(python3 -c "print(int($w*$fx))"); y=$(python3 -c "print(int($h*$fy))")
  echo "no node for '$pattern', tapping $x,$y"
  adb shell input tap "$x" "$y" || true
  sleep "$wait"
}

tapbox() {
  local index="$1" wait="${2:-2}" coords t=0
  while [ "$t" -lt 3 ]; do
    coords=$(find_box "$index")
    if [ -n "$coords" ]; then
      echo "tap checkbox $index at $coords"
      adb shell input tap $coords || true
      sleep "$wait"
      return 0
    fi
    sleep 2; t=$((t + 1))
  done
  echo "no checkbox $index on screen"
  return 1
}

echo "waiting for device"; adb wait-for-device
for s in window_animation_scale transition_animation_scale animator_duration_scale; do
  adb shell settings put global "$s" 0 || true
done
adb shell wm size || true
adb shell am force-stop com.google.android.apps.nexuslauncher || true
adb shell settings put global anr_show_background 0 || true

echo "installing"
adb install -r build/app/outputs/flutter-apk/app-debug.apk

echo "launching"
adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 || true
sleep 12

LOC="${CAPTURE_LOCALE:-en}"
if [ "$LOC" = "ar" ]; then
  L_HOME='وقت للتنظيف'; L_TEN='دقائق'; L_TWENTY='٢٠'; L_FORTY='٤٠'
  L_CHOICE='لأي غرض'; L_ROTATION='التنظيف الدوري'; L_PACKS='قوائم للمناسبات'
  L_ROOMS='غرف بيتك'; L_PLAN='خطتك لليوم'; L_FINISH='إنهاء تنظيف اليوم'
  L_DONE='انتهيت لليوم'; L_START='العودة إلى البداية'; L_PACKPAGE='لأي مناسبة'
  L_SETTINGS='الإعدادات'; L_PRIVACY='خصوصية التطبيق'; L_OTHER='اقترح غرفة أخرى'
else
  L_HOME='How much time'; L_TEN='^10 minutes$'; L_TWENTY='^20 minutes$'; L_FORTY='^40 minutes$'
  L_CHOICE='What are you cleaning for'; L_ROTATION='Routine rotation'; L_PACKS='Cleaning packs'
  L_ROOMS='Your rooms'; L_PLAN='YOUR PLAN FOR TODAY'; L_FINISH='Finish for today'
  L_DONE='Done for today'; L_START='Back to start'; L_PACKPAGE='What are you getting ready for'
  L_SETTINGS='Settings'; L_PRIVACY='App privacy'; L_OTHER='Suggest another room'
fi

# 1. The home, with a week of cleaning behind it.
wait_node "$L_HOME" 240
sleep 2
shot 01-home

# 2. The time question, opened from the home.
tapw "$L_TEN" 0.2 0.35 4
wait_node "$L_CHOICE" 90
sleep 2
shot 02-time

# 3. A room's plan, with part of the session already ticked.
tapw "$L_ROTATION" 0.5 0.35 4
wait_node "$L_PLAN" 90
sleep 2
tapbox 0 2
tapbox 1 2
sleep 1
shot 03-plan

# 4. Finishing the session.
tapw "$L_FINISH" 0.5 0.12 4
wait_node "$L_DONE" 90
sleep 2
shot 04-done

# 5. The ready-made checklists, one of them under way.
tapw "$L_START" 0.5 0.45 4
wait_node "$L_HOME" 90
tapw "$L_FORTY" 0.8 0.35 4
wait_node "$L_CHOICE" 90
tapw "$L_PACKS" 0.5 0.5 4
wait_node "$L_PACKPAGE" 90
sleep 2
shot 05-packs

# 6. Which rooms join the rotation.
back 2
wait_node "$L_CHOICE" 90
tapw "$L_ROOMS" 0.5 0.62 4
wait_node "$L_ROOMS" 90
sleep 2
shot 06-rooms

# 7. Settings.
back 2
wait_node "$L_CHOICE" 90
tapw "$L_SETTINGS" 0.93 0.1 4
wait_node "$L_SETTINGS" 90
sleep 2
shot 07-settings

# 8. The privacy page the listing links to.
tapw "$L_PRIVACY" 0.5 0.72 4
wait_node "$L_PRIVACY" 90
sleep 2
shot 08-privacy

# 9. A second room's plan: the rotation, one room further on.
back 3
back 2
wait_node "$L_CHOICE" 90
tapw "$L_ROTATION" 0.5 0.35 4
wait_node "$L_PLAN" 90
sleep 2
tapw "$L_OTHER" 0.5 0.12 4
wait_node "$L_PLAN" 90
sleep 2
shot 09-plan-next

# 10. A longer block of time suggests a different room.
back 2
wait_node "$L_CHOICE" 90
back 2
wait_node "$L_HOME" 90
tapw "$L_TWENTY" 0.5 0.35 4
wait_node "$L_CHOICE" 90
sleep 2
shot 10-time-long

echo "done"; ls -la "$out"
