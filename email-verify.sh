#!/bin/bash
# Verifikasi Google via email recovery (Get a verification code at).
OUT=${OUT:-out}
mkdir -p "$OUT"
shot(){ adb exec-out screencap -p > "$OUT/$1" 2>/dev/null; }
dump(){ adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$OUT/$1" 2>/dev/null; }
find_xy(){ python3 - "$OUT/$1" "$2" <<'PY'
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
texts(){ grep -o 'text="[^"]\+"' "$OUT/$1" 2>/dev/null | sed 's/text=//' | sort -u | head -40; }

echo "=== email-verify mulai ==="
dump e-00.xml; shot e-00.png; echo "--- layar awal ---"; texts e-00.xml
xy=$(find_xy e-00.xml 'try another way|cara lain|other way')
if [ -z "$xy" ]; then echo "TIDAK KETEMU try another way"; exit 0; fi
adb shell input tap $xy; sleep 6
dump e-01.xml; shot e-01.png; echo "--- pilihan ---"; texts e-01.xml
xy=$(find_xy e-01.xml 'get a verification code at')
if [ -z "$xy" ]; then echo "TIDAK KETEMU pilihan email"; exit 0; fi
adb shell input tap $xy; sleep 10
dump e-02.xml; shot e-02.png; echo "--- layar kode email ---"; texts e-02.xml

for i in $(seq 1 90); do
  curl -s "https://raw.githubusercontent.com/Asus20171129/cloud-android-games/main/code.txt" -o "$OUT/code.txt" 2>/dev/null
  c=$(grep -o '[0-9]\{6\}' "$OUT/code.txt" 2>/dev/null | head -1)
  if [ -n "$c" ]; then
    echo "kode dari repo: $c"
    adb shell input text "$c"; sleep 3
    dump e-03.xml; shot e-03.png; texts e-03.xml
    xy=$(find_xy e-03.xml '^next$|^berikutnya$|^verify$|^verifikasi$|^i agree$|^saya setuju$|^accept$|^terima$')
    if [ -n "$xy" ]; then echo "tap next di $xy"; adb shell input tap $xy; sleep 20; fi
    dump e-akhir.xml; shot e-akhir.png; echo "--- layar akhir ---"; texts e-akhir.xml
    adb shell dumpsys account | head -20
    exit 0
  fi
  sleep 10
done
echo "kode tidak datang dalam waktu"
shot e-akhir.png
