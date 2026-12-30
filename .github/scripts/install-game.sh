#!/bin/bash
# Setelah login Play Store berhasil: install Animals Star Tap dari Play Store, lalu buka & cek iklan.
set -u
OUT="${OUT:-out}"
mkdir -p "$OUT"
PKG="com.animals.star.tap"

say() { echo "[install] $*"; }

shot() { adb shell screencap -p /sdcard/_s.png >/dev/null 2>&1; adb pull /sdcard/_s.png "$OUT/$1.png" >/dev/null 2>&1; }
dump() { adb shell uiautomator dump /sdcard/_u.xml >/dev/null 2>&1; adb pull /sdcard/_u.xml "$OUT/$1.xml" >/dev/null 2>&1; }

# cari koordinat tengah elemen teks yang cocok pola, cetak "x y" atau kosong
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
  local name="$1" pat="$2" tries="${3:-8}" i xy
  for ((i = 1; i <= tries; i++)); do
    dump "ui-$name"
    xy=$(find_xy "$OUT/ui-$name.xml" "$pat")
    if [ -n "$xy" ]; then
      say "tap [$name] di $xy"
      adb shell input tap $xy
      return 0
    fi
    sleep 4
  done
  say "TIDAK KETEMU [$name] $pat"
  return 1
}

adb shell dumpsys account >"$OUT/account.txt" 2>&1 || true
if grep -q "boslilin321@gmail.com" "$OUT/account.txt"; then
  say "AKUN GOOGLE SUDAH MASUK"
else
  say "AKUN GOOGLE BELUM ADA"
  shot "01-belum-login"
  exit 1
fi

say "buka halaman Animals Star Tap di Play Store"
adb shell am start -a android.intent.action.VIEW -d "market://details?id=$PKG" >/dev/null 2>&1
sleep 20
shot "02-playstore"
dump "playstore"

tap_text "setuju" "(accept|i agree|got it|ok|not now|no thanks|skip|sign in)" 3 || true
sleep 6
shot "03-setelah-popup"

if tap_text "install" "(^install$|^instal$|^pasang$)" 10; then
  sleep 25
  shot "04-setelah-install"
fi

say "tunggu unduhan selesai (maks 5 menit)"
for ((w = 1; w <= 30; w++)); do
  if adb shell pm path "$PKG" 2>/dev/null | grep -q package; then
    say "paket sudah ada (ronde $w)"
    break
  fi
  sleep 10
done
sleep 15
shot "05-setelah-tunggu"

if adb shell pm path "$PKG" | grep -q package; then
  say "TERINSTALL: $PKG"
  say "buka game dari tombol Open di Play Store"
  tap_text "open" "^(open|buka|play|mainkan)$" 6 || true
  sleep 10
  for ((g = 1; g <= 5; g++)); do
    sleep 15
    shot "06-game-$g"
    dump "game-$g"
    say "game ronde $g, teks layar:"
    python3 - "$OUT/game-$g.xml" <<'PY2' || true
import sys, re
try:
    xml = open(sys.argv[1], encoding='utf-8', errors='ignore').read()
except Exception:
    sys.exit(0)
ts = [re.sub(r'\s+', ' ', m.group(1)).strip() for m in re.finditer(r'text="([^"]+)"', xml)]
print(' | '.join([t for t in ts if t][:25]))
PY2
  done
  say "cek screenshot 06-game-*.png: game kebuka? iklan muncul?"
else
  say "BELUM TERINSTALL, cek screenshot play store"
  shot "06-gagal-install"
  dump "gagal-install"
fi
say "SELESAI install"
