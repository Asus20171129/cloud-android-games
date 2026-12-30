#!/bin/bash
# Tap "Try another way" di layar verifikasi Google, lalu dump semua pilihan.
OUT=${OUT:-out}
mkdir -p "$OUT"
shot(){ adb exec-out screencap -p > "$OUT/$1" 2>/dev/null; }
dump(){ adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$OUT/$1" 2>/dev/null; }

find_xy(){
  python3 - "$1" "$2" <<'PY'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
pat=re.compile(sys.argv[2],re.I)
for m in re.finditer(r'<node[^>]*>',xml):
    t=m.group(0)
    tx=re.search(r'text="([^"]*)"',t)
    if not tx: continue
    if pat.search(tx.group(1)):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x=(int(b.group(1))+int(b.group(3)))//2
            y=(int(b.group(2))+int(b.group(4)))//2
            print(x,y); sys.exit(0)
PY
}

echo "=== alt-verify mulai ==="
dump alt-00.xml; shot alt-00.png
echo "teks di layar:"; grep -o 'text="[^"]\+"' "$OUT/alt-00.xml" | sed 's/text=//' | sort -u | head -40

xy=$(find_xy "$OUT/alt-00.xml" 'try another way|cara lain|other way')
if [ -z "$xy" ]; then echo "TIDAK KETEMU tombol try another way"; shot alt-akhir.png; exit 0; fi
echo "tap try another way di $xy"
adb shell input tap $xy
sleep 6
dump alt-01.xml; shot alt-01.png
echo "=== pilihan verifikasi ==="
grep -o 'text="[^"]\+"' "$OUT/alt-01.xml" | sed 's/text=//' | sort -u | head -40
shot alt-akhir.png
echo "=== alt-verify selesai ==="
