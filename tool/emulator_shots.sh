#!/usr/bin/env bash
# Runs on the CI runner inside an Android emulator: installs the capture build,
# walks the app by its own on-screen text, and captures real screenshots from
# the device. CAPTURE_LOCALE picks the language of the walk (en or ar).
set -uo pipefail

pkg=com.roidnet.home.cleaning.rotation
out=build/emulator-shots
mkdir -p "$out"

shot() { local f="$out/$1.png"; for i in 1 2; do adb exec-out screencap -p > "$f" 2>/dev/null; [ -s "$f" ] && break; sleep 2; done; [ -s "$f" ] || { echo "::error::screencap wrote nothing for $1 after two attempts; this lane's evidence would be missing that frame"; exit 1; }; echo "captured $1"; }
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
    sys.exit(4)
pat = re.compile(sys.argv[1])
clipped = False
for node in root.iter('node'):
    text = (node.get('text') or '') + ' ' + (node.get('content-desc') or '')
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (text.strip() and pat.search(text) and m):
        continue
    x1, y1, x2, y2 = (int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4)))
    # The dump's window ends at the navigation bar's top edge and an immersive
    # app paints underneath it, so a label down there comes back clipped to
    # nothing. That is not the same as absent: exit 3 says "it is there but the
    # viewport ate it", and the walk scrolls by the inset before refusing.
    if x2 - x1 < 2 or y2 - y1 < 2:
        clipped = True
        continue
    print((x1 + x2) // 2, (y1 + y2) // 2)
    sys.exit(0)
sys.exit(3 if clipped else 4)
PY
}

inset_px() {  # the navigation bar's height in px, from this device's own density
  local dpi
  dpi=$(adb shell wm density 2>/dev/null | sed -n 's/.*: *//p' | tr -dc '0-9')
  [ -z "$dpi" ] && dpi=288
  echo $(( 48 * dpi / 160 ))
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
    coords=$(find_node "$pattern"); rc=$?
    if [ "$rc" -eq 0 ]; then echo "'$pattern' on screen after ${t}s"; return 0; fi
    sleep 3; t=$((t + 3))
  done
  echo "'$pattern' never appeared"; return 1
}

# Taps the node matching a regex, retrying the lookup before falling back to a
# fraction of the screen (fx fy, 0-1). Every tap goes through here so a missed
# dump never turns into a silent no-op.
tapw() {
  local pattern="$1" fx="${2:-0.5}" fy="${3:-0.5}" wait="${4:-3}" tries="${5:-3}" coords rc=0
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
  if [ "$rc" -eq 3 ]; then
    local ins W H
    ins=$(inset_px)
    read W H <<EOF2
$(adb shell wm size | sed 's/.*: //' | tr 'x' ' ')
EOF2
    echo "tapw '$pattern': the label is in the dump but the viewport clipped it to nothing - scrolling $ins px (48 dp at this density) and reading again"
    adb shell input swipe $((W/2)) $((H*3/5)) $((W/2)) $((H*3/5 - ins)) 400 || true
    sleep 2
    coords=$(find_node "$pattern")
    if [ -n "$coords" ]; then
      echo "tap '$pattern' at $coords"; adb shell input tap $coords || true; sleep "$wait"; return 0
    fi
  fi
  echo "tapw '$pattern': no node matched - the screen is not the one this step expects"
  for i in 1 2; do adb exec-out screencap -p > "/tmp/missed_${pattern// /_}.png" 2>/dev/null; [ -s "/tmp/missed_${pattern// /_}.png" ] && break; sleep 2; done
  [ -s "/tmp/missed_${pattern// /_}.png" ] || { echo "::error::screencap wrote nothing for _}.png after two attempts"; exit 1; }
  echo "dumped the screen to /tmp/missed_${pattern// /_}.png; stopping rather than tapping a guessed point"
  exit 1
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
adb shell settings put global anr_show_background 0 || true
echo "installing"
adb install -r build/app/outputs/flutter-apk/app-debug.apk
echo "launching"
adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 || true
sleep 12
LOC="${CAPTURE_LOCALE:-en}"
if [ "$LOC" = "ar" ]; then
  L_HOME='بيتك نظيف'; L_START='ابدأ'; L_DONE='^تم$'; L_GREAT='أحسنت'
  L_FINISH='أنهِ لليوم'; L_GUESTS='ضيوف جايين'; L_WHEN='متى جايين'
  L_ROOMS='^الغرف$'; L_FAMILY='^العائلة$'; L_SETTINGS='^الإعدادات$'
  L_UPGRADE='الترقية إلى Pro'; L_MIN='15 د'
else
  L_HOME='Your home is'; L_START='Start — one task'; L_DONE='^Done$'; L_GREAT='Great job'
  L_FINISH='Finish for today'; L_GUESTS='Guests are coming'; L_WHEN='When are they coming'
  L_ROOMS='^Rooms$'; L_FAMILY='^Family$'; L_SETTINGS='^Settings$'
  L_UPGRADE='Upgrade to Pro'; L_MIN='15 min'
fi
wait_node "$L_HOME" 240; sleep 2; shot 01-home
tapw "$L_START" 0.5 0.65 4; sleep 2; shot 02-task
tapw "$L_DONE" 0.5 0.85 4; wait_node "$L_GREAT" 60 || true; sleep 1; shot 03-celebration
tapw "$L_FINISH" 0.5 0.62 4; sleep 3; back 2; wait_node "$L_HOME" 60 || true; shot 04-home-after
tapw "$L_GUESTS" 0.5 0.75 4; wait_node "$L_WHEN" 60 || true; sleep 1; shot 05-guests
back 2; tapw "$L_ROOMS" 0.37 0.95 4; sleep 2; shot 06-rooms
adb shell input swipe 540 1800 540 700 400; sleep 2; shot 07-rooms-locked
tapw "$L_FAMILY" 0.62 0.95 4; sleep 2; shot 08-family
tapw "$L_SETTINGS" 0.87 0.95 4; sleep 2; shot 09-settings
tapw "$L_UPGRADE" 0.5 0.45 5; sleep 2; shot 10-paywall
echo "done"; ls -la "$out"
