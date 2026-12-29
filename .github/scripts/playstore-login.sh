#!/bin/bash
# Login akun Google di emulator pakai akun dari environment:
#   GMAIL_EMAIL, GMAIL_PASSWORD
# v4: tutup dulu dialog "isn't responding" (launcher ANR) yang menutupi layar,
#     baru masuk Settings > Add account > Google.
set -u
set -x
OUT="${OUT:-out}"
mkdir -p "$OUT"
LOG="$OUT/login.log"
: > "$LOG"
say() { echo "[login] $*" | tee -a "$LOG"; }
trap 'echo "[login] EXIT kode=$?" | tee -a "$LOG"' EXIT

shot() { adb exec-out screencap -p > "$OUT/login-$1.png" 2>/dev/null || true; }

dump_ui() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb shell cat /sdcard/ui.xml > "$OUT/ui-$1.xml" 2>/dev/null || true
}

find_xy() {
  python3 - "$1" "$2" <<'PY'
import re, sys, xml.etree.ElementTree as ET
pat, path = sys.argv[1], sys.argv[2]
try: root = ET.parse(path).getroot()
except Exception: sys.exit(0)
r = re.compile(pat, re.I)
for n in root.iter('node'):
    t = (n.get('text') or '') + '|' + (n.get('content-desc') or '')
    if r.search(t):
        m = re.search(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds',''))
        if m:
            x1,y1,x2,y2 = map(int, m.groups()); print((x1+x2)//2, (y1+y2)//2); sys.exit(0)
PY
}

find_edit_xy() {
  python3 - "$1" <<'PY'
import sys, re, xml.etree.ElementTree as ET
try: root = ET.parse(sys.argv[1]).getroot()
except Exception: sys.exit(0)
for n in root.iter('node'):
    if 'EditText' in (n.get('class') or ''):
        m = re.search(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds',''))
        if m:
            x1,y1,x2,y2 = map(int, m.groups()); print((x1+x2)//2,(y1+y2)//2); sys.exit(0)
PY
}

# tutup dialog ANR / popup sistem yang menutupi layar
dismiss_popups() {
  local i xy
  for ((i=1; i<=6; i++)); do
    dump_ui "popup"
    if grep -qiE "isn't responding|not responding|tidak merespons|Close app|Tutup aplikasi" "$OUT/ui-popup.xml"; then
      xy=$(find_xy "(^wait$|^tunggu$|wait)" "$OUT/ui-popup.xml")
      if [ -n "$xy" ]; then
        say "tutup dialog ANR, tap Wait di $xy"
        adb shell input tap $xy
        sleep 4
        continue
      fi
    fi
    return 0
  done
}

wait_tap() {
  local name="$1" pat="$2" tries="${3:-12}" i xy
  for ((i=1; i<=tries; i++)); do
    dismiss_popups
    dump_ui "$name"
    xy=$(find_xy "$pat" "$OUT/ui-$name.xml")
    if [ -n "$xy" ]; then
      say "tap [$name] '$pat' di $xy"
      adb shell input tap $xy
      sleep 3
      return 0
    fi
    sleep 3
  done
  say "TIDAK KETEMU [$name] '$pat'"
  shot "miss-$name"
  return 1
}

wait_edit_type() {
  local name="$1" val="$2" i xy
  for ((i=1; i<=25; i++)); do
    dismiss_popups
    dump_ui "$name"
    xy=$(find_edit_xy "$OUT/ui-$name.xml")
    if [ -n "$xy" ]; then
      say "ketik [$name] di $xy (percobaan $i)"
      adb shell input tap $xy
      sleep 2
      adb shell input text "$(esc "$val")"
      sleep 3
      shot "isi-$name"
      return 0
    fi
    say "kolom [$name] belum ada (percobaan $i)"
    [ $i -eq 5 ] && shot "tunggu-$name"
    sleep 3
  done
  say "GAGAL: kolom [$name] tidak muncul"
  shot "gagal-$name"
  return 1
}

esc() { printf '%s' "$1" | sed -e 's/ /%s/g' -e 's/[^A-Za-z0-9._@%-]/\\&/g'; }

login() {
  local E="${GMAIL_EMAIL:-}" P="${GMAIL_PASSWORD:-}"
  if [ -z "$E" ] || [ -z "$P" ]; then
    say "GMAIL_EMAIL / GMAIL_PASSWORD belum diisi di GitHub Secrets. Login dilewati."
    return 1
  fi
  say "mulai login akun Google sebagai $E"
  adb shell pm clear com.android.vending >/dev/null 2>&1 || true
  sleep 10
  dismiss_popups
  shot "01-awal"

  say "buka Settings > Add account"
  adb shell am start -a android.settings.ADD_ACCOUNT_SETTINGS --es account_types com.google >/dev/null 2>&1
  sleep 10
  dismiss_popups
  shot "02-add-account"
  dump_ui "addaccount"

  if ! wait_tap "google" "(^google$|google)" 10; then
    say "coba intent akun GMS langsung"
    adb shell am start -n com.google.android.gms/.auth.uiflows.minutemaid.MinuteMaidActivity >/dev/null 2>&1 || true
    sleep 12
    shot "02b-gms"
  fi
  sleep 10
  dismiss_popups
  shot "03-layar-login"
  dump_ui "intro"

  # layar perkenalan Google: lewati pencarian akun lewat nomor HP
  if grep -qiE "sign in with ease|skip|lewati" "$OUT/ui-intro.xml"; then
    say "layar perkenalan Google, tap SKIP"
    wait_tap "skip" "(^skip$|^lewati$|skip)" 6 || adb shell input tap 100 2290
    sleep 8
    dismiss_popups
    shot "03b-setelah-skip"
    dump_ui "setelahskip"
    if ! grep -qi "EditText" "$OUT/ui-setelahskip.xml"; then
      say "belum ada kolom, tap NEXT"
      wait_tap "next0" "(^next$|^berikutnya$|next)" 5 || true
      sleep 8
      shot "03c-setelah-next"
    fi
  fi
  sleep 5
  shot "04-sebelum-email"

  wait_edit_type "email" "$E" || return 1
  wait_tap "next1" "(next|berikutnya)" 10 || adb shell input keyevent 66
  sleep 12
  dismiss_popups
  shot "05-setelah-email"

  wait_edit_type "pass" "$P" || return 1
  wait_tap "next2" "(next|berikutnya|sign in|masuk)" 10 || adb shell input keyevent 66
  sleep 14
  dismiss_popups
  shot "06-setelah-pass"

  wait_tap "agree" "(i agree|saya setuju|accept|terima|allow|izinkan|setuju)" 10 || say "tidak ada tombol persetujuan"
  sleep 10
  dismiss_popups
  shot "07-akhir"
  dump_ui "akhir"
  adb shell dumpsys account | grep -i -m10 "google" || say "belum ada akun google di perangkat"
  say "SELESAI percobaan login"
}

if [ "${1:-}" = "login" ]; then
  login
fi
