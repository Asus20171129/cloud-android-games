#!/bin/bash
# Buka game, tutup dialog sistem satu per satu, ambil screenshot + catat aplikasi yang tampil.
set -u
OUT="${OUT:-out}"
mkdir -p "$OUT"
PKG="com.animals.star.tap"

say() { echo "[game] $*"; }
shot() { adb shell screencap -p /sdcard/_g.png >/dev/null 2>&1; adb pull /sdcard/_g.png "$OUT/$1.png" >/dev/null 2>&1; }
dump() { adb shell uiautomator dump /sdcard/_gu.xml >/dev/null 2>&1; adb pull /sdcard/_gu.xml "$OUT/$1.xml" >/dev/null 2>&1; }
top_app() { adb shell dumpsys activity activities 2>/dev/null | grep -E "mResumedActivity|topResumedActivity" | head -2 | tr -d '\r'; }

find_xy() {
  local file="$1" pat="$2"
  python3 - "$file" "$pat" <<'PY'
import sys, re
try:
    xml = open(sys.argv[1], encoding='utf-8', errors='ignore').read()
except Exception:
    sys.exit(0)
pat = sys.argv[2]
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    t = re.search(r'text="([^"]*)"', tag)
    d = re.search(r'content-desc="([^"]*)"', tag)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b:
        continue
    vals = [x.group(1) for x in (t, d) if x and x.group(1)]
    for v in vals:
        if re.search(pat, v.strip(), re.I):
            x1, y1, x2, y2 = map(int, b.groups())
            print((x1 + x2) // 2, (y1 + y2) // 2)
            sys.exit(0)
PY
}

tap_text() {
  local name="$1" pat="$2" tries="${3:-1}" i xy
  for ((i = 1; i <= tries; i++)); do
    dump "ui-$name"
    xy=$(find_xy "$OUT/ui-$name.xml" "$pat")
    if [ -n "$xy" ]; then
      say "tap [$name] di $xy"
      adb shell input tap $xy
      return 0
    fi
    sleep 3
  done
  return 1
}

print_text() {
  python3 - "$1" <<'PY'
import sys, re
try:
    xml = open(sys.argv[1], encoding='utf-8', errors='ignore').read()
except Exception:
    sys.exit(0)
ts = [re.sub(r'\s+', ' ', m.group(1)).strip() for m in re.finditer(r'text="([^"]+)"', xml)]
print(' | '.join([t for t in ts if t][:30]))
PY
}

adb shell dumpsys account >"$OUT/account.txt" 2>&1 || true
if ! grep -q "boslilin321@gmail.com" "$OUT/account.txt"; then
  say "AKUN BELUM MASUK, lewati cek game"
  exit 0
fi

adb logcat -c >/dev/null 2>&1 || true
say "buka halaman Play Store lalu tap tombol Play"
adb shell am start -a android.intent.action.VIEW -d "market://details?id=$PKG" >/dev/null 2>&1
sleep 10
shot "07-playstore"
tap_text "playbtn" "^(play|buka|open|mainkan)$" 5 || true
for ((t = 1; t <= 10; t++)); do
  sleep 5
  say "tunggu $t: $(top_app)"
  if top_app | grep -q "$PKG"; then break; fi
done
shot "07-buka"
dump "buka"
say "layar awal: $(print_text "$OUT/buka.xml")"

say "tutup dialog satu per satu"
for ((d = 1; d <= 10; d++)); do
  dump "dialog$d"
  tapped=0
  if tap_text "gotit$d" "^(got it|mengerti|ok)$" 1; then tapped=1; fi
  if [ "$tapped" = "0" ] && tap_text "allow$d" "^(allow|izinkan|don.t allow|jangan izinkan)$" 1; then tapped=1; fi
  if [ "$tapped" = "0" ] && tap_text "close$d" "^(not now|no thanks|skip|nanti|tidak sekarang)$" 1; then tapped=1; fi
  [ "$tapped" = "1" ] || break
  sleep 4
  shot "08-popup-$d"
  say "setelah popup $d, aplikasi depan: $(top_app)"
done

say "layar setelah popup: $(print_text "$OUT/ui-gotit$d.xml")"

say "lewati persetujuan dan tutorial"
for ((k = 1; k <= 10; k++)); do
  dump "step$k"
  tapped=0
  if tap_text "continue$k" "^(continue|continuar|aceitar|agree|concordo|i agree)$" 1; then tapped=1; fi
  if [ "$tapped" = "0" ]; then adb shell input tap 540 1200 >/dev/null 2>&1 || true; fi
  sleep 6
  shot "09-step-$k"
  dump "step-$k"
  say "langkah $k [$(top_app)]: $(print_text "$OUT/step-$k.xml")"
done

for ((s = 1; s <= 6; s++)); do
  sleep 12
  shot "07-main-$s"
  dump "main-$s"
  say "layar $s [$(top_app)]: $(print_text "$OUT/main-$s.xml")"
  if top_app | grep -q "$PKG"; then
    adb shell input tap 540 1200 >/dev/null 2>&1 || true
  fi
done

adb logcat -d > "$OUT/game-logcat.log" 2>&1 || true
say "cek logcat: $(grep -ciE "FATAL EXCEPTION|ANR in|am_crash|Force finishing" "$OUT/game-logcat.log") baris error"
grep -iE "FATAL EXCEPTION|ANR in com.animals|Process: com.animals|am_crash|Force finishing" "$OUT/game-logcat.log" | tail -8

if grep -qiE "watch|tonton|reward|hadiah|claim|klaim|iklan" "$OUT/main-6.xml" 2>/dev/null; then
  say "ADA kata iklan/hadiah di layar"
else
  say "TIDAK ADA kata iklan/hadiah di layar"
fi
say "SELESAI cek game"
