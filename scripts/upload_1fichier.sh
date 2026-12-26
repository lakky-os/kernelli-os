#!/bin/bash
# Гостевая загрузка файла на 1fichier.com (стриминг curl, без буферов в RAM).
# Использование: upload_1fichier.sh [файл] [суффикс-лога]
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
BUILD="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
UA="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
ZIP="${1:-$(dirname "$ROOT_GUESS")/download/icelive.zip}"
SFX="${2:-}"
LOG="$BUILD/1f_upload${SFX}.log"
OUT="$BUILD/1f_link${SFX}.txt"
JAR="/tmp/fibig${SFX}.jar"
[ -f "$ZIP" ] || { echo "нет файла: $ZIP"; exit 1; }

{
  echo "=== 1fichier upload $(date) ==="
  rm -f "$JAR" /tmp/fibig.html /tmp/fibig_end.html
  ID=$(curl -A "$UA" -c "$JAR" -L -sS -m 60 "https://www.1fichier.com/upload.pl" -o /tmp/fibig.html \
       && rg -o 'upload\.cgi\?id=([a-zA-Z0-9]+)' -r '$1' /tmp/fibig.html | head -1)
  if [ -z "$ID" ]; then echo "FAIL: no token"; exit 1; fi
  echo "token: $ID"
  echo "upload started: $(date)"
  curl -A "$UA" -b "$JAR" -c "$JAR" -L -sS --max-time 5400 \
       -F "file[]=@$ZIP" "https://up3.1fichier.com/upload.cgi?id=$ID" \
       -o /tmp/fibig_end.html -w "HTTP %{http_code} url=%{url_effective} speed=%{speed_upload}\n"
  echo "upload finished: $(date)"
  DL=$(rg -o 'https://1fichier\.com/\?[a-zA-Z0-9]{8,30}' /tmp/fibig_end.html | head -1)
  RM=$(rg -o 'https://1fichier\.com/remove/[a-zA-Z0-9]+/[a-zA-Z0-9]+' /tmp/fibig_end.html | head -1)
  echo "DL: $DL"
  echo "RM: $RM"
  printf '%s\n%s\n' "$DL" "$RM" > "$OUT"
} >> "$LOG" 2>&1
