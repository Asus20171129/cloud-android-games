#!/bin/bash
# Cari proxy HTTP dari Indonesia yang bisa dipakai (bisa HTTPS juga).
# Cetak "IP:PORT" kalau ketemu, kosong kalau tidak ada.
set -u
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

LIST_URL="https://api.proxyscrape.com/v4/free-proxy-list/get?request=display_proxies&country=id&protocol=http&proxy_format=ipport&format=text"
curl -s --max-time 30 "$LIST_URL" | tr -d '\r' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:[0-9]+$' > "$TMP/list.txt" || true
echo "Daftar proxy Indonesia: $(wc -l < "$TMP/list.txt")" >&2

test_one() {
  p="$1"
  r=$(curl -s --max-time 10 -x "http://$p" "http://ip-api.com/json/?fields=countryCode,city,query" 2>/dev/null)
  echo "$r" | grep -q '"countryCode":"ID"' || return 1
  c=$(curl -s -o /dev/null -w "%{http_code}" --max-time 12 -x "http://$p" "https://play.google.com/" 2>/dev/null)
  case "$c" in 200|301|302) ;; *) return 1 ;; esac
  echo "$p"
}
export -f test_one

cat "$TMP/list.txt" | xargs -P 30 -I{} bash -c 'test_one "{}"' > "$TMP/ok.txt" 2>/dev/null || true
echo "Proxy Indonesia yang lolos: $(wc -l < "$TMP/ok.txt")" >&2
head -1 "$TMP/ok.txt" | tr -d ' '
