#!/bin/bash
# Login akun Google di emulator pakai akun dari environment:
#   GMAIL_EMAIL, GMAIL_PASSWORD
set -u
set -x
OUT="${OUT:-out}"
mkdir -p "$OUT"
LOG="$OUT/login.log"
: > "$LOG"
say() { echo "[login] $*" | tee -a "$LOG"; }
trap 'echo "[login] EXIT kode=$?" | tee -a "$LOG"' EXIT

shot() { adb exec-out screencap -p > "$OUT/login-$1.png" 2>/dev/null || true; }

publish() {
  mkdir -p results/latest 2>/dev/null || return 0
  cp "$OUT"/login-*.png results/latest/ 2>/dev/null || true
  cp "$OUT"/*.xml results/latest/ 2>/dev/null || true
  cp "$OUT"/login.log results/latest/ 2>/dev/null || true
  git config user.name "tes-login-bot" >/dev/null 2>&1
  git config user.email "tes-login@example.com" >/dev/null 2>&1
  git add results/latest >/dev/null 2>&1 || return 0
  git commit -q -m "live layar login" >/dev/null 2>&1 || return 0
  git push -q >/dev/null 2>&1 || true
}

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
    for t in ((n.get('text') or ''), (n.get('content-desc') or '')):
        if t and r.search(t):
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

find_button_xy() {
  python3 - "$1" "$2" <<'PY'
import re, sys, xml.etree.ElementTree as ET
pat, path = sys.argv[1], sys.argv[2]
try: root = ET.parse(path).getroot()
except Exception: sys.exit(0)
r = re.compile(pat, re.I)
hits = []
for n in root.iter('node'):
    if 'Button' not in (n.get('class') or ''):
        continue
    for t in ((n.get('text') or ''), (n.get('content-desc') or '')):
        if t and r.search(t):
            m = re.search(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds',''))
            if m:
                x1,y1,x2,y2 = map(int, m.groups()); hits.append(((x1+x2)//2, (y1+y2)//2))
            break
if hits:
    print(*max(hits, key=lambda p: p[1]))
PY
}

tap_button() {
  local name="$1" pat="$2" tries="${3:-8}" i xy
  for ((i=1; i<=tries; i++)); do
    dump_ui "$name"
    xy=$(find_button_xy "$pat" "$OUT/ui-$name.xml")
    if [ -n "$xy" ]; then
      say "tap tombol [$name] di $xy"
      adb shell input tap $xy
      sleep 4
      return 0
    fi
    sleep 4
  done
  say "TIDAK KETEMU tombol [$name] $pat"
  return 1
}

dismiss_popups() {
  local i xy
  for ((i=1; i<=4; i++)); do
    dump_ui "popup"
    if grep -qiE "isn't responding|not responding|tidak merespons" "$OUT/ui-popup.xml"; then
      xy=$(find_xy "(^wait$|^tunggu$|wait)" "$OUT/ui-popup.xml")
      if [ -n "$xy" ]; then
        say "tutup dialog ANR"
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

edit_text() {
  python3 - "$1" <<'PY'
import sys, xml.etree.ElementTree as ET
try: root = ET.parse(sys.argv[1]).getroot()
except Exception: sys.exit(0)
for n in root.iter('node'):
    if 'EditText' in (n.get('class') or ''):
        print((n.get('text') or '').strip())
        sys.exit(0)
PY
}

type_field() {
  local name="$1" val="$2" rnd="$3" i xy got
  for ((i=1; i<=12; i++)); do
    dismiss_popups
    dump_ui "$name"
    xy=$(find_edit_xy "$OUT/ui-$name.xml")
    if [ -n "$xy" ]; then
      say "ketik [$name] di $xy (ronde $rnd percobaan $i)"
      adb shell input tap $xy
      sleep 2
      adb shell input keyevent 123
      adb shell input keyevent 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67
      sleep 1
      adb shell input text "$(esc "$val")"
      sleep 2
      adb shell input keyevent 67
      sleep 1
      adb shell input text "$(esc "${val: -1}")"
      sleep 2
      dump_ui "$name-cek"
      got=$(edit_text "$OUT/ui-$name-cek.xml")
      shot "isi-$name-$rnd"
      if [ "$got" = "$val" ]; then
        say "isi [$name] cocok"
        return 0
      fi
      say "isi [$name] masih beda: '$got', ulangi"
      continue
    fi
    say "kolom [$name] belum ada (percobaan $i)"
    sleep 3
  done
  say "GAGAL: kolom [$name] tidak siap"
  shot "gagal-$name"
  return 1
}

esc() { printf '%s' "$1" | sed -e 's/ /%s/g' -e 's/[^A-Za-z0-9._@%-]/\\&/g'; }

login_once() {
  local E="${GMAIL_EMAIL:-}" P="${GMAIL_PASSWORD:-}"
  if [ -z "$E" ] || [ -z "$P" ]; then
    say "GMAIL_EMAIL / GMAIL_PASSWORD belum diisi di GitHub Secrets. Login dilewati."
    return 1
  fi
  say "mulai login akun Google sebagai $E"
  adb shell pm clear com.android.vending >/dev/null 2>&1 || true
  sleep 8
  dismiss_popups

  say "buka Settings > Add account > Google"
  adb shell am start -a android.settings.ADD_ACCOUNT_SETTINGS --es account_types com.google >/dev/null 2>&1
  sleep 8
  dismiss_popups
  shot "01-add-account"
  wait_tap "google" "(^google$|google)" 10 || return 1
  sleep 10
  dismiss_popups
  shot "02-setelah-google"

  dump_ui "intro"
  if grep -qiE "sign in with ease|sign in|masuk" "$OUT/ui-intro.xml"; then
    say "layar perkenalan, tekan NEXT"
    wait_tap "next0" "(^next$|^berikutnya$)" 6 || true
    sleep 8
    dismiss_popups
    shot "03-setelah-next"
    dump_ui "setelahnext"
  fi

  local i
  for ((i=1; i<=10; i++)); do
    dump_ui "flow$i"
    if grep -qi "EditText" "$OUT/ui-flow$i.xml"; then
      say "kolom isian sudah muncul (ronde $i)"
      break
    fi
    if grep -qiE "sign in another way|masuk dengan cara lain" "$OUT/ui-flow$i.xml"; then
      say "tap SIGN IN ANOTHER WAY (ronde $i)"
      wait_tap "another$i" "(sign in another way|masuk dengan cara lain)" 3 || true
      sleep 6
      shot "04-anotherway"
      continue
    fi
    if ! grep -qE "com.google.android.gms|com.android.settings|com.google.android.gsf" "$OUT/ui-flow$i.xml"; then
      say "layar login tertutup, buka ulang (ronde $i)"
      adb shell am start -a android.settings.ADD_ACCOUNT_SETTINGS --es account_types com.google >/dev/null 2>&1
      sleep 8
      wait_tap "googlere$i" "(^google$|google)" 8 || true
      sleep 10
      dump_ui "introre$i"
      wait_tap "nextre$i" "(^next$|^berikutnya$)" 6 || true
      sleep 8
      continue
    fi
    if grep -qiE "use email|gunakan email|email instead|another|other way" "$OUT/ui-flow$i.xml"; then
      say "tap opsi email (ronde $i)"
      wait_tap "opt$i" "(use email|gunakan email|email instead)" 3 || true
      sleep 6
      continue
    fi
    sleep 4
  done
  shot "04-sebelum-email"

  local ea ok
  ok=0
  for ((ea=1; ea<=4; ea++)); do
    type_field "email" "$E" "$ea" || return 1
    if ! wait_tap "next1" "(^next$|^berikutnya$|next)" 10; then
      say "tombol Next tidak terbaca, tap posisi tetap"
      adb shell input tap 908 1290
      sleep 2
      adb shell input keyevent 66
    fi
    sleep 10
    dismiss_popups
    shot "05-setelah-email-$ea"
    dump_ui "setelahemail$ea"
    if grep -qiE "enter an email or phone number|masukkan email" "$OUT/ui-setelahemail$ea.xml"; then
      say "halaman bilang email kosong, ulangi isi (ronde $ea)"
      continue
    fi
    ok=1
    break
  done
  [ "$ok" = "1" ] || say "email tetap ditolak, lanjut saja"

  type_field "pass" "$P" "1" || return 1
  sleep 3
  wait_tap "next2" "(^next$|^berikutnya$|sign in|masuk)" 10 || adb shell input keyevent 66
  sleep 5

  local vi
  for ((vi=1; vi<=48; vi++)); do
    shot "06-setelah-pass-$vi"
    dump_ui "verify$vi"
    if [ $((vi % 3)) = 0 ]; then publish; fi
    if grep -qi "i agree\|saya setuju" "$OUT/ui-verify$vi.xml"; then
      say "layar persetujuan sudah muncul (ronde $vi)"
      break
    fi
    if grep -qi "too many attempts\|terlalu banyak percobaan" "$OUT/ui-verify$vi.xml"; then
      say "kena blokir too many attempts (ronde $vi)"
      break
    fi
    if grep -qi "verify it.s you\|pastikan ini anda\|check your phone" "$OUT/ui-verify$vi.xml"; then
      [ $((vi % 3)) = 1 ] && say "menunggu angka verifikasi ditap (ronde $vi)"
    fi
    sleep 6
  done
  publish
  dismiss_popups

  # tutup keyboard kalau masih muncul di layar persetujuan
  if adb shell dumpsys input_method 2>/dev/null | grep -q "mInputShown=true"; then
    say "tutup keyboard dulu"
    adb shell input keyevent 4
    sleep 2
  fi
  # tombol I agree baru aktif setelah teks digulir sampai bawah
  local sc
  for ((sc=1; sc<=8; sc++)); do
    dump_ui "scroll$sc"
    if ! grep -qi "scroll down\|gulir ke bawah" "$OUT/ui-scroll$sc.xml"; then
      say "teks setuju sudah sampai bawah (ronde $sc)"
      break
    fi
    say "gulir teks setuju (ronde $sc)"
    adb shell input swipe 540 1150 540 650 300
    sleep 2
  done

  local ag xy agreed
  agreed=0
  for ((ag=1; ag<=6; ag++)); do
    dismiss_popups
    dump_ui "agree$ag"
    if ! grep -qi "i agree\|saya setuju" "$OUT/ui-agree$ag.xml"; then
      say "layar persetujuan sudah lewat (ronde $ag)"
      agreed=1
      break
    fi
    xy=$(find_button_xy "(i agree|saya setuju|accept|terima|setuju)" "$OUT/ui-agree$ag.xml")
    [ -n "$xy" ] || xy="886 1459"
    say "tap setuju di $xy (ronde $ag)"
    adb shell input tap $xy
    sleep 5
    dump_ui "agreecek$ag"
    if grep -qi "i agree\|saya setuju" "$OUT/ui-agreecek$ag.xml"; then
      say "layar belum pindah, coba tahan dan tekan enter"
      adb shell input swipe $xy $xy 300
      sleep 4
      adb shell input keyevent 66
      sleep 3
    fi
    sleep 3
  done
  [ "$agreed" = "1" ] || say "layar setuju tidak mau pindah setelah 6 ronde"
  sleep 6
  tap_button "agree2" "(i agree|saya setuju|accept|terima|setuju|got it|ok)" 4 || true
  sleep 10
  dismiss_popups
  shot "07-akhir"
  dump_ui "akhir"
  publish
  adb shell dumpsys account > "$OUT/account.txt" 2>&1 || true
  if grep -q "boslilin321@gmail.com" "$OUT/account.txt"; then
    say "AKUN GOOGLE SUDAH MASUK"
  else
    say "belum ada akun google di perangkat"
  fi
  say "SELESAI percobaan login"
}

if [ "${1:-}" = "login" ]; then
  :
  for att in 1 2; do
    say "=== percobaan login ke-$att ==="
    login_once
    adb shell dumpsys account > "$OUT/account.txt" 2>&1 || true
    if grep -q "boslilin321@gmail.com" "$OUT/account.txt"; then
      say "AKUN GOOGLE SUDAH MASUK (percobaan $att)"
      publish
      exit 0
    fi
    say "akun belum masuk, ulangi login dari awal (percobaan $att)"
    sleep 10
  done
  say "GAGAL TOTAL: akun google belum masuk setelah 2 percobaan"
  publish
  exit 1
fi
