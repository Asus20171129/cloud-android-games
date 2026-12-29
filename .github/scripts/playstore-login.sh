#!/bin/bash
# Login Play Store di emulator pakai akun Google dari environment:
#   GMAIL_EMAIL, GMAIL_PASSWORD
# Semua langkah cetak status ke stdout + simpan screenshot/ui dump ke out/.
# v2: tambah trace (set -x), trap keluar, dan tunggu kolom email lebih sabar.
set -u
set -x
OUT="${OUT:-out}"
mkdir -p "$OUT"
LOG="$OUT/login.log"
: > "$LOG"
say() { echo "[login] $*" | tee -a "$LOG"; }
trap 'echo "[login] EXIT kode=$?" | tee -a "$LOG"' EXIT

shot() {
  adb exec-out screencap -p > "$OUT/login-$1.png" 2>/dev/null || true
}

dump_ui() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb shell cat /sdcard/ui.xml > "$OUT/ui-$1.xml" 2>/dev/null || true
}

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

has_edit() {
  grep -q 'android.widget.EditText' "$1" 2>/dev/null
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

wait_tap() {
  local name="$1" pat="$2" tries="${3:-12}" i xy
  for ((i=1; i<=tries; i++)); do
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

# tunggu kolom isian muncul (sampai 90 detik), lalu ketik
wait_edit_type() {
  local name="$1" val="$2" i xy
  for ((i=1; i<=30; i++)); do
    dump_ui "$name"
    if has_edit "$OUT/ui-$name.xml"; then
      xy=$(find_edit_xy "$OUT/ui-$name.xml")
      [ -z "$xy" ] && { sleep 3; continue; }
      say "ketik [$name] di $xy (percobaan $i)"
      adb shell input tap $xy
      sleep 2
      adb shell input text "$(esc "$val")"
      sleep 3
      shot "isi-$name"
      return 0
    fi
    say "kolom [$name] belum ada (percobaan $i)"
    [ $i -eq 6 ] && shot "tunggu-$name"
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
  say "mulai login Play Store sebagai $E"
  adb shell pm clear com.android.vending >/dev/null 2>&1 || true
  adb shell am start -a android.intent.action.VIEW -d "market://search?q=animals+star+tap" >/dev/null 2>&1
  sleep 12
  shot "01-playstore"

  if ! wait_tap "signin" "(sign in|masuk|add account|tambah akun)" 10; then
    say "tombol sign in tidak ada, coba buka login GMS langsung"
    adb shell am start -n com.google.android.gms/.auth.uiflows.minutemaid.MinuteMaidActivity >/dev/null 2>&1 || true
    sleep 10
    shot "01b-gms"
  fi
  sleep 8
  shot "02-setelah-signin"

  wait_edit_type "email" "$E" || return 1
  wait_tap "next1" "(next|berikutnya)" 10 || adb shell input keyevent 66
  sleep 8
  shot "03-setelah-email"

  wait_edit_type "pass" "$P" || return 1
  wait_tap "next2" "(next|berikutnya|sign in|masuk)" 10 || adb shell input keyevent 66
  sleep 10
  shot "04-setelah-pass"

  wait_tap "agree" "(i agree|saya setuju|accept|terima|allow|izinkan)" 8 || say "tidak ada tombol persetujuan"

  sleep 10
  shot "05-akhir"
  dump_ui "akhir"
  say "SELESAI percobaan login"
  adb shell dumpsys account | grep -i -m10 "google" || say "belum ada akun google di perangkat"
}

if [ "${1:-}" = "login" ]; then
  login
fi
