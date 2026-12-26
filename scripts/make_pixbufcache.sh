#!/bin/bash
# make_pixbufcache.sh — кеш загрузчиков gdk-pixbuf в rootfs (быстрый старт GTK-приложений).
# Бинарник и библиотеки — из rootfs; пути в кеше заменяются на системные (/usr/...).
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R=$B/rootfs
LOADERS_DIR="$R/usr/lib/x86_64-linux-gnu/gdk-pixbuf-2.0/2.10.0/loaders"
CACHE="$LOADERS_DIR/loaders.cache"

QL="$R/usr/lib/x86_64-linux-gnu/gdk-pixbuf-2.0/gdk-pixbuf-query-loaders"
[ -x "$QL" ] || QL="$R/usr/bin/gdk-pixbuf-query-loaders"
[ -x "$QL" ] || { echo "нет gdk-pixbuf-query-loaders ($QL)"; exit 1; }
mkdir -p "$LOADERS_DIR"

export LD_LIBRARY_PATH="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
tmp=$(mktemp)
"$QL" "$LOADERS_DIR"/*.so > "$tmp" 2>/dev/null \
  || "$QL" > "$tmp" 2>/dev/null || true
unset LD_LIBRARY_PATH

if [ -s "$tmp" ]; then
  sed -i "s|$R/usr|/usr|g; s|$R/|/|g" "$tmp"
  cp -f "$tmp" "$CACHE"
  echo "loaders.cache: $(grep -c '^"' "$CACHE") загрузчиков"
else
  rm -f "$tmp"
  echo "пустой вывод query-loaders — кеш не трогаю"
fi
