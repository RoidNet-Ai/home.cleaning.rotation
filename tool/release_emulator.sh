#!/usr/bin/env bash
# Release-build emulator proof (Arabic): clean install, launcher icon,
# onboarding, first task with Latin digits and unclipped Done/Skip/Later,
# banner fully above the slim bottom bar, native ad labelled in the rooms
# list, family add/edit/delete/swap turn, paywall then discount offer on
# close, settings WhatsApp button with no phone number shown, app-open on
# warm resume, ad load logs. Fails on FATAL, eastern Arabic digits on
# screen, clipped task buttons, missing discount page or visible phone.
set -uo pipefail
pkg=com.roidnet.home.cleaning.rotation
out=build/release-emulator
mkdir -p "$out"
fail=0
shot() { local f="$out/$1.png"; for i in 1 2; do timeout 20 adb exec-out screencap -p > "$f" 2>/dev/null; [ -s "$f" ] && break; sleep 2; done; [ -s "$f" ] || { echo "::error::screencap wrote nothing for $1 after two attempts; this lane's evidence would be missing that frame"; exit 1; }; echo "captured $1"; }
back() { adb shell input keyevent 4 || true; sleep "${1:-2}"; }
dump_ui() {
  # uiautomator can hang on ad webviews; never let one dump stall the walk.
  timeout 15 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  timeout 15 adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
}
find_node() {
  dump_ui
  python3 - "$1" <<'PY'
import re, sys, xml.etree.ElementTree as ET
try: root = ET.parse('/tmp/ui.xml').getroot()
except Exception: sys.exit(0)
pat = re.compile(sys.argv[1])
nodes = sorted(root.iter('node'), key=lambda n: n.get('clickable') != 'true')
for node in nodes:
    text = ((node.get('text') or '') + ' ' + (node.get('content-desc') or '')).strip()
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if text.strip() and pat.search(text) and m:
        print((int(m.group(1))+int(m.group(3)))//2, (int(m.group(2))+int(m.group(4)))//2)
        break
PY
}
has_node() { [ -n "$(find_node "$1")" ]; }
wait_node() {
  local pattern="$1" limit="${2:-90}" t=0
  while [ "$t" -lt "$limit" ]; do
    if has_node "$pattern"; then echo "'$pattern' on screen after ${t}s"; return 0; fi
    sleep 3; t=$((t+3))
  done
  echo "'$pattern' never appeared"; return 1
}
tap_exact() {
  local pattern="$1" wait="${2:-3}" coords
  coords=$(find_node "$pattern")
  if [ -z "$coords" ]; then echo "TAP MISS '$pattern'"; return 1; fi
  echo "tap '$pattern' at $coords"; adb shell input tap $coords || true; sleep "$wait"
}
tap_maybe() { tap_exact "$1" "${2:-3}" || true; }
save_dump() { dump_ui; cp /tmp/ui.xml "$out/$1.xml" 2>/dev/null || true; }
assert_no_eastern() {
  dump_ui
  if python3 -c "
import re,sys
t=open('/tmp/ui.xml',encoding='utf-8',errors='ignore').read()
sys.exit(1 if re.search('[\u0660-\u0669\u06f0-\u06f9]',t) else 0)"; then
    echo "no eastern Arabic digits on screen ($1)"
  else
    echo "EASTERN ARABIC DIGITS ON SCREEN ($1)"; fail=1
  fi
}
assert_no_phone() {
  dump_ui
  if grep -qE '\+90|\+963|905510185488|963933025098' /tmp/ui.xml; then
    echo "PHONE NUMBER VISIBLE ON SCREEN ($1)"; fail=1
  else
    echo "no phone number visible ($1)"
  fi
}
wait_log() {
  local pattern="$1" limit="${2:-90}" t=0
  while [ "$t" -lt "$limit" ]; do
    if adb logcat -d 2>/dev/null | grep -q "$pattern"; then
      echo "log '$pattern' after ${t}s"; return 0
    fi
    sleep 3; t=$((t+3))
  done
  echo "log '$pattern' never appeared"; return 1
}
banner_loaded_count() { adb logcat -d 2>/dev/null | grep -c 'AdsInit: banner loaded' || true; }
wait_new_banner() {
  # Wait until THIS screen's banner instance loads (count grows), so the
  # screenshot proves a visible banner, not an earlier screen's load.
  local before="$1" limit="${2:-120}" t=0 now
  while [ "$t" -lt "$limit" ]; do
    now=$(banner_loaded_count)
    if [ "$now" -gt "$before" ]; then echo "banner loaded on this screen after ${t}s"; return 0; fi
    sleep 3; t=$((t+3))
  done
  echo "banner no-fill on this screen within ${limit}s (collapsed, no empty frame)"; return 1
}
echo "waiting for device"; adb wait-for-device
for s in window_animation_scale transition_animation_scale animator_duration_scale; do
  adb shell settings put global "$s" 0 || true
done
adb shell wm size || true
echo "clean install release APK"
adb uninstall "$pkg" >/dev/null 2>&1 || true
adb install build/app/outputs/flutter-apk/app-release.apk || exit 1
adb shell cmd locale set-app-locales "$pkg" --locales ar >/dev/null 2>&1 || true
adb logcat -c || true
adb shell input keyevent 3; sleep 2
adb shell input swipe 540 2250 540 700 300; sleep 2
adb shell input swipe 540 1800 540 600 300; sleep 3
shot 00-launcher-drawer
save_dump 00-launcher-drawer
back 2
echo "cold launch"
adb shell am start -W -n "$pkg/com.roidnet.home_cleaning_rotation.MainActivity"
sleep 10
tap_maybe '^(Consent|Agree|Accept|Continue|Got it)$' 3
if ! wait_node 'ما هي غرف بيتك|Which rooms do you have' 90; then
  echo "ONBOARDING NOT REACHED"; fail=1
fi
sleep 2; shot 01-onboarding-rooms; assert_no_eastern onboarding
tap_exact '^التالي$|^Next$' 3 || fail=1
wait_node 'كم دقيقة باليوم|How many minutes' 30 || fail=1
shot 02-onboarding-minutes
tap_maybe '^15 د$|^15 min$' 2
tap_exact '^التالي$|^Next$' 3 || fail=1
wait_node 'مين يساعدك|Who helps you' 30 || fail=1
shot 03-onboarding-family
tap_exact '^تخطي$|^Skip$' 3 || fail=1
wait_node 'متى نذكّرك|When should we remind' 30 || fail=1
shot 04-onboarding-reminder
assert_no_eastern reminder
tap_exact '^تخطي$|^Skip$' 4 || fail=1
banner_before_task=$(banner_loaded_count)
if ! wait_node '^تم$|^Done$' 60; then echo "FIRST TASK NOT REACHED"; fail=1; fi
wait_new_banner "$banner_before_task" 120 || true
sleep 2; shot 05-first-task-arabic; save_dump 05-first-task-arabic
assert_no_eastern task
assert_no_phone task
python3 - <<'PY' || fail=1
import re, subprocess, sys, xml.etree.ElementTree as ET
size = subprocess.check_output(['adb','shell','wm','size']).decode()
h = int(re.search(r'(\d+)x(\d+)', size).group(2))
root = ET.parse('/tmp/ui.xml').getroot()
texts = {}
for node in root.iter('node'):
    text = ((node.get('text') or '') or (node.get('content-desc') or '')).strip()
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if text and m:
        texts[text] = tuple(int(x) for x in m.groups())
print('task screen texts:', sorted(texts)[:40])
latin = [t for t in texts if re.search(r'[0-9]+\s*(دقائق|دقيقة|min)', t)]
print('latin-digit task line:', latin)
if not latin:
    print('NO LATIN-DIGIT TASK LINE'); sys.exit(1)
for label in ['تم', 'تخطي', 'لاحقًا', 'Done', 'Skip', 'Later']:
    if label in texts:
        bottom = texts[label][3]
        print(label, 'bounds', texts[label], 'screen height', h)
        if bottom > h:
            print('CLIPPED BUTTON', label); sys.exit(1)
for needed in [('تم', 'Done'), ('تخطي', 'Skip'), ('لاحقًا', 'Later')]:
    if not any(n in texts for n in needed):
        print('MISSING BUTTON', needed); sys.exit(1)
print('task buttons fully on screen, Latin digits confirmed')
PY
tap_exact '^تم$|^Done$' 4 || fail=1
wait_node 'أحسنت|Great job' 30 || echo "celebration not found"
shot 06-celebration
sleep 4; shot 07-after-first-value
if has_node '^تابع مجاناً$|^تابع مجانًا$|^Continue for free$'; then
  shot 07-paywall
  tap_exact '^تابع مجاناً$|^تابع مجانًا$|^Continue for free$' 4 || fail=1
  if wait_node 'لحظة — سعر أقل|Wait — a lower price' 20; then
    shot 08-discount-offer; assert_no_eastern discount
    tap_exact '^تابع مجاناً$|^تابع مجانًا$|^Continue for free$' 3 || fail=1
  else
    echo "DISCOUNT OFFER MISSING AFTER FIRST PAYWALL"; fail=1
  fi
else
  echo "intro paywall not shown (store prices unavailable on emulator)"
fi
tap_maybe '^أنهِ لليوم$|^Finish for today$' 5
sleep 3; shot 09-after-session
if ! has_node 'بيتك نظيف|Your home is|ابدأ — مهمة واحدة|Start — one task'; then
  back 3
fi
banner_before_home=$(banner_loaded_count)
wait_node 'بيتك نظيف|Your home is' 60 || { echo "HOME NOT REACHED"; fail=1; }
wait_new_banner "$banner_before_home" 150 || true
sleep 2; shot 10-home-banner-above-nav; assert_no_eastern home
adb shell input swipe 540 1700 540 800 300; sleep 2
shot 11-home-rewarded-entry
tap_exact '^الغرف(\n|$)|^Rooms(\n|$)' 4 || fail=1
wait_node 'غرف بيتك|Your rooms' 30 || fail=1
shot 12-rooms
adb shell input swipe 540 1800 540 700 400; sleep 2
adb shell input swipe 540 1800 540 700 400; sleep 2
wait_log 'AdsInit: native loaded' 60 || echo "native not loaded (no-fill?)"
shot 13-rooms-native-ad; save_dump 13-rooms-native-ad
if has_node '^إعلان$|^Ad$'; then echo "native ad label visible"; else echo "native label not in dump (ad may be below fold)"; fi
# Family: explanation, add two names, today's turn, swap, edit, delete.
tap_exact '^العائلة(\n|$)|^Family(\n|$)' 4 || fail=1
sleep 2; shot 14-family-intro; assert_no_eastern family
wait_node 'أضف أسماء العائلة|Add your family names' 20 || { echo "FAMILY INTRO MISSING"; fail=1; }
add_member() {
  tap_exact '^أضف فردًا من العائلة$|^Add a family member$' 3 || return 1
  adb shell input text "$1"; sleep 1
  shot "14-family-add-$1"
  tap_exact '^أضف فردًا من العائلة$|^Add a family member$' 3 || return 1
}
adb shell input swipe 540 1700 540 700 300; sleep 1
add_member Sara || fail=1
add_member Omar || fail=1
adb shell input swipe 540 700 540 1700 300; sleep 2
shot 15-family-turn
wait_node 'دور اليوم:|Today' 20 || { echo "TODAY TURN MISSING"; fail=1; }
tap_maybe '^بدّل الدور$|^Swap turn$' 3
shot 16-family-turn-swapped
adb shell input swipe 540 1700 540 700 300; sleep 1
adb shell input swipe 540 1700 540 700 300; sleep 2
shot 17-family-members
wait_node '^تعديل$|^Edit$' 20 || { echo "EDIT BUTTON MISSING"; fail=1; }
wait_node '^حذف$|^Delete$' 20 || { echo "DELETE BUTTON MISSING"; fail=1; }
# Edit first member Sara -> Mona.
tap_exact '^تعديل$|^Edit$' 3 || fail=1
adb shell input keyevent 123; sleep 1
for i in 1 2 3 4 5 6; do adb shell input keyevent 67; done
adb shell input text Mona; sleep 1
shot 18-family-edit
tap_exact '^حفظ الاسم$|^Save name$' 3 || fail=1
wait_node 'Mona' 20 || { echo "EDITED NAME NOT SHOWN"; fail=1; }
shot 19-family-edited
# Delete a member with confirmation.
tap_exact '^حذف$|^Delete$' 3 || fail=1
wait_node 'حذف .*؟|Delete .*?' 20 || { echo "DELETE CONFIRM MISSING"; fail=1; }
shot 20-family-delete-confirm
tap_exact '^حذف$|^Delete$' 3 || fail=1
shot 21-family-after-delete
assert_no_eastern family-after
# Settings + paywall/discount + WhatsApp card.
tap_exact '^الإعدادات(\n|$)|^Settings(\n|$)' 4 || fail=1
wait_node 'الترقية إلى Pro|Upgrade to Pro|المظهر|Appearance' 30 || fail=1
shot 22-settings-arabic; assert_no_eastern settings; assert_no_phone settings
if tap_exact 'الترقية إلى Pro|Upgrade to Pro' 5; then
  shot 23-paywall
  assert_no_eastern paywall; assert_no_phone paywall
  tap_exact '^تابع مجاناً$|^تابع مجانًا$|^Continue for free$' 4 || fail=1
  if wait_node 'لحظة — سعر أقل|Wait — a lower price' 20; then
    shot 24-discount-offer; save_dump 24-discount-offer
    assert_no_eastern discount; assert_no_phone discount
    tap_exact '^تابع مجاناً$|^تابع مجانًا$|^Continue for free$' 3 || fail=1
  else
    echo "DISCOUNT OFFER MISSING FROM SETTINGS PAYWALL"; fail=1
  fi
else
  echo "settings upgrade entry not found"; fail=1
fi
adb shell input swipe 540 1800 540 600 400; sleep 1
adb shell input swipe 540 1800 540 600 400; sleep 2
shot 25-settings-whatsapp; save_dump 25-settings-whatsapp
assert_no_phone whatsapp-card
if has_node '^واتساب$|^WhatsApp$'; then echo "WhatsApp button visible, no number"; else echo "WhatsApp button not in dump"; fail=1; fi
# App-open on warm resume (background > 30s, capped in code).
adb shell input keyevent 3; sleep 35
adb shell am start -n "$pkg/com.roidnet.home_cleaning_rotation.MainActivity" >/dev/null 2>&1 || true
sleep 6; shot 26-appopen-resume
back 2
adb logcat -d > "$out/logcat.txt" || true
echo "--- ad log lines ---"
grep -E 'AdsInit:' "$out/logcat.txt" | head -80 || true
grep -E 'AdsInit: (banner|native|rewarded|interstitial|appopen) (loaded|shown)' "$out/logcat.txt" > "$out/ads-loaded-shown.txt" || true
cat "$out/ads-loaded-shown.txt" || true
for kind in banner native rewarded interstitial appopen; do
  if grep -q "AdsInit: $kind loaded" "$out/logcat.txt"; then
    echo "$kind loaded: yes"
  else
    echo "$kind loaded: NO"; fail=1
  fi
done
if grep -A5 'FATAL EXCEPTION' "$out/logcat.txt" | grep -q "$pkg"; then
  echo "FATAL crash for $pkg"; fail=1
fi
pid=$(adb shell pidof "$pkg" | tr -d '\r')
echo "app pid: ${pid:-none}"
[ -n "$pid" ] || fail=1
ls -la "$out"
exit $fail
