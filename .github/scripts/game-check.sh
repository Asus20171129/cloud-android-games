#!/bin/bash
# Buka game, tutup dialog sistem yang menghalangi, lalu ambil screenshot untuk cek iklan.
set -u
OUT="${OUT:-out}"
mkdir -p "$OUT"
PKG="com.animals.star.tap"

say() { echo "[game] $*"; }
shot() { adb shell screencap -p /sdcard/_g.png >/dev/null 2>&1; adb pull /sdcard/_g.png "$OUT/$1.png" >/dev/null 2>&1; }
dump() { adb shell uiautomator dump /sdcard/_gu.xml >/dev/null 2>&1; adb pull /sdcard/_gu.xml "$OUT/$1.xml" >/dev/null 2>&1; }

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
  local name="$1" pat="$2" tries="${3:-4}" i xy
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

say "buka game"
adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 25

say "tutup dialog sistem (layar penuh / izin notifikasi)"
for ((d = 1; d <= 8; d++)); do
  dump "dialog$d"
  tapped=0
  if tap_text "gotit$d" "^(got it|mengerti|ok)$" 1; then tapped=1; sleep 3; fi
  if tap_text "allow$d" "^(allow|izinkan|don.t allow|jangan izinkan)$" 1; then tapped=1; sleep 3; fi
  if tap_text "close$d" "^(not now|no thanks|skip|nanti|tidak sekarang)$" 1; then tapped=1; sleep 3; fi
  [ "$tapped" = "1" ] || break
done

say "cek layar game"
for ((s = 1; s <= 6; s++)); do
  sleep 10
  shot "07-main-$s"
  dump "main-$s"
  say "layar $s: $(print_text "$OUT/main-$s.xml")"
  adb shell input tap 540 1200 >/dev/null 2>&1 || true
done

say "cari kata iklan/hadiah di layar terakhir"
if grep -qiE "watch|tonton|reward|hadiah|claim|klaim|iklan" "$OUT/main-6.xml" 2>/dev/null; then
  say "ADA kata iklan/hadiah di layar"
else
  say "TIDAK ADA kata iklan/hadiah di layar"
fi
say "SELESAI cek game"
