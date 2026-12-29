#!/usr/bin/env bash
# 1 emulator: install 7 game, jalan bergantian pakai koordinat dari turbo.
set -uo pipefail

OUT="out"
mkdir -p "$OUT"
IDX="${PHONE_IDX:-0}"
CONF=".github/scripts/games.conf"

echo "== phone $IDX =="
adb devices

SIZE=$(adb shell wm size | tr -d '\r' | awk -F'[: x]+' '{print $3, $4}')
H=${SIZE##* }
[ -z "${H:-}" ] && H=1920
SY=$(awk -v h="$H" 'BEGIN {printf "%.4f", h/1920}')
echo "layar tinggi $H, skala y=$SY"

tapsc() {
  local x="$1" y="$2"
  local ny
  ny=$(awk -v y="$y" -v s="$SY" 'BEGIN {printf "%d", y*s}')
  adb shell input tap "$x" "$ny" || true
}

install_apk() {
  local xapk="$1"
  if [ -f "$xapk" ]; then
    rm -rf xapk_tmp && mkdir xapk_tmp
    unzip -o -q "$xapk" -d xapk_tmp || true
    mapfile -t APKS < <(find xapk_tmp -name '*.apk' | sort)
    if [ "${#APKS[@]}" -gt 0 ]; then
      adb install-multiple -r -g "${APKS[@]}" || adb install -r -g xapk_tmp/*.apk || true
    else
      # bisa jadi filenya APK biasa, bukan zip xapk
      adb install -r -g "$xapk" || true
    fi
  else
    echo "SKIP: $xapk tidak ada"
  fi
}

# install semua game dulu
while IFS='|' read -r name xapk pkg _cx _cy _claim _wait; do
  case "$name" in \#*|"") continue;; esac
  echo "== install $name =="
  install_apk "$xapk"
done < "$CONF"

BATAS=$(( 5 * 3600 + 30 * 60 ))
MULAI=$(date +%s)
RONDE=0

while :; do
  if [ $(( $(date +%s) - MULAI )) -ge "$BATAS" ]; then
    echo "waktu habis setelah $RONDE ronde"
    break
  fi
  RONDE=$(( RONDE + 1 ))
  echo "== ronde $RONDE =="

  while IFS='|' read -r name xapk pkg cx cy claim wait_ad; do
    case "$name" in \#*|"") continue;; esac
    if [ $(( $(date +%s) - MULAI )) -ge "$BATAS" ]; then
      echo "waktu habis di tengah ronde"
      break 2
    fi
    if ! adb shell pm list packages | grep -q "$pkg"; then
      echo "NOT INSTALLED: $name, lewati"
      continue
    fi

    echo "== $name =="
    adb shell am force-stop "$pkg" || true
    adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 || true
    sleep 10

    # tutup popup, lalu tap tombol claim / auto
    tapsc "$cx" "$cy"
    sleep 2
    tapsc 540 "$claim"

    # tunggu iklan; berhenti lebih awal kalau game sudah mati
    elapsed=0
    while [ "$elapsed" -lt "$wait_ad" ]; do
      sleep 5
      elapsed=$(( elapsed + 5 ))
      if ! adb shell pidof "$pkg" >/dev/null 2>&1; then
        echo "$name mati saat iklan, lanjut"
        break
      fi
    done

    adb exec-out screencap -p > "$OUT/${name}-${RONDE}.png" || true
    adb shell am force-stop "$pkg" || true
    echo "selesai $name"
  done < "$CONF"
done
