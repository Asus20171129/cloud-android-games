#!/bin/bash
# Login Play Store di emulator pakai akun Google dari environment:
#   GMAIL_EMAIL, GMAIL_PASSWORD
# Semua langkah cetak status ke stdout + simpan screenshot/ui dump ke out/.
set -u
OUT="${OUT:-out}"
mkdir -p "$OUT"
LOG="$OUT/login.log"
: > "$LOG"
say() { echo "[login] $*" | tee -a "$LOG"; }

shot() {
  adb exec-out screencap -p > "$OUT/login-$1.png" 2>/dev/null || true
}

dump_ui() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb shell cat /sdcard/ui.xml > "$OUT/ui-$1.xml" 2>/dev/null || true
}

# cari node dengan text/desc cocok regex, cetak "x y"
find_xy() {
  local pat="$1" file="$2"
  python3 - "$pat" "$file" <<'PY'
import re, sys, xml.etree.ElementTree as ET
pat, path = sys.argv[1], sys.argv[2]
try:
    root = ET.parse(path).getroot()
except Exception:
    sys.exit(0)
r = re.compile(pat, re.I)
for n in root.iter('node'):
    t = (n.get('text') or '') + '|' + (n.get('content-desc') or '')
    if r.search(t):
        m = re.search(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds',''))
        if m:
            x1,y1,x2,y2 = map(int, m.groups())
            print((x1+x2)//2, (y1+y2)//2)
            sys.exit(0)
PY
}

# tunggu teks muncul lalu tap. wait_tap <nama> <regex> <percobaan>
wait_tap() {
  local name="$1" pat="$2" tries="${3:-12}" i xy
  for ((i=1; i<=tries; i++)); do
    dump_ui "$name"
    xy=$(find_xy "$pat" "$OUT/ui-$name.xml")
    if [ -n "$xy" ]; then
      say "tap [$name] '$pat' di $xy"
      shot "tap-$name"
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

esc() { printf '%s' "$1" | sed -e 's/ /%s/g' -e 's/[^A-Za-z0-9._@%-]/\\&/g'; }

# tap kolom EditText pertama, lalu ketik
type_field() {
  local name="$1" val="$2" file="$OUT/ui-$name.xml" xy
  python3 - "$file" <<'PY' > /tmp/xy.txt
import sys, xml.etree.ElementTree as ET, re
try: root = ET.parse(sys.argv[1]).getroot()
except Exception: sys.exit(0)
for n in root.iter('node'):
    if 'EditText' in (n.get('class') or ''):
        m = re.search(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds',''))
        if m:
            x1,y1,x2,y2 = map(int, m.groups()); print((x1+x2)//2,(y1+y2)//2); sys.exit(0)
PY
  xy=$(cat /tmp/xy.txt)
  [ -z "$xy" ] && xy="540 900"
  say "ketik [$name] di $xy"
  adb shell input tap $xy
  sleep 2
  adb shell input text "$(esc "$val")"
  sleep 2
}

login() {
  local E="${GMAIL_EMAIL:-}" P="${GMAIL_PASSWORD:-}"
  if [ -z "$E" ] || [ -z "$P" ]; then
    say "GMAIL_EMAIL / GMAIL_PASSWORD belum diisi di GitHub Secrets. Login dilewati."
    return 1
  fi
  say "mulai login Play Store sebagai $E"
  adb shell pm clear com.android.vending >/dev/null 2>&1 || true
  adb shell am start -a android.intent.action.VIEW -d "market://search?q=animals+star+tap" >/dev/null 2>&1
  sleep 10
  shot "01-playstore"

  # layar awal Play Store: tombol Sign in / Add account / Masuk
  if ! wait_tap "signin" "(sign in|masuk|add account|tambah akun)" 10; then
    say "tombol sign in tidak ada, coba buka login GMS langsung"
    adb shell am start -n com.google.android.gms/.auth.uiflows.minutemaid.MinuteMaidActivity >/dev/null 2>&1 || true
    sleep 8
    shot "01b-gms"
  fi

  # layar email
  dump_ui "email"
  type_field "email" "$E"
  shot "02-email"
  wait_tap "next1" "(next|berikutnya)" 8 || adb shell input keyevent 66

  sleep 5
  shot "03-after-email"
  dump_ui "pass"
  type_field "pass" "$P"
  shot "04-pass"
  wait_tap "next2" "(next|berikutnya)" 8 || adb shell input keyevent 66

  sleep 8
  shot "05-after-pass"
  dump_ui "agree"
  # bisa muncul halaman persetujuan / verifikasi
  wait_tap "agree" "(i agree|saya setuju|accept|terima|allow|izinkan)" 6 || say "tidak ada tombol persetujuan"

  sleep 10
  shot "06-akhir"
  dump_ui "akhir"
  sleep 15
  shot "07-playstore-akhir"
  dump_ui "playstore-akhir"
  say "SELESAI percobaan login. cek out/login-*.png untuk hasil."
}

if [ "${1:-}" = "login" ]; then
  login
fi
