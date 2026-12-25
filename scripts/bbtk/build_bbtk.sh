#!/bin/bash
# Сборка BBTK (UEFI-загрузчик) через gnu-efi
set -e
B=/home/z/my-project/build
S=/home/z/my-project/scripts/bbtk
GE=$B/tools/gnuefi

# распаковка gnu-efi
if [ ! -d "$GE/usr/include/efi" ]; then
  mkdir -p "$GE"
  deb=$(ls "$B"/debs/gnu-efi_*.deb 2>/dev/null | head -1)
  if [ -z "$deb" ]; then
    python3 - "$B" <<'PY'
import sys, os, urllib.request
b = sys.argv[1]
pkgs = {}; cur = {}
for line in open(b + "/Packages", encoding="utf-8", errors="replace"):
    line = line.rstrip("\n")
    if not line:
        if cur.get("Package"): pkgs.setdefault(cur["Package"], cur); cur = {}
        continue
    if line[0] in " \t": continue
    if ":" in line:
        k, v = line.split(":", 1); cur[k.strip()] = v.strip()
if cur.get("Package"): pkgs.setdefault(cur["Package"], cur)
st = pkgs["gnu-efi"]
fn = os.path.basename(st["Filename"])
urllib.request.urlretrieve("https://deb.debian.org/debian/" + st["Filename"], os.path.join(b, "debs", fn))
print("скачан", fn)
PY
    deb=$(ls "$B"/debs/gnu-efi_*.deb | head -1)
  fi
  dpkg-deb -x "$deb" "$GE"
fi

INC=$(dirname $(find "$GE/usr/include" -name efi.h | head -1))
LIBDIR=$(dirname $(find "$GE/usr/lib" -name "elf_x86_64_efi.lds" | head -1))
echo "efi.h: $INC; libs: $LIBDIR"

cd "$S"
EXTRA=""
if [ "$1" = "--test" ]; then EXTRA="-DBBTK_TEST"; fi
gcc -O2 -Wall -fpic -ffreestanding -fno-stack-protector -fno-stack-check -fshort-wchar \
    -mno-red-zone -mno-mmx -mno-sse -mno-sse2 \
    -DEFI_FUNCTION_WRAPPER $EXTRA -I"$INC" -I"$INC/x86_64" \
    -o bbtk.o -c bbtk.c

ld -nostdlib -shared -Bsymbolic -T "$LIBDIR/elf_x86_64_efi.lds" \
   "$LIBDIR/crt0-efi-x86_64.o" bbtk.o "$LIBDIR/libgnuefi.a" "$LIBDIR/libefi.a" \
   -o bbtk.so

objcopy -j .text -j .sdata -j .data -j .rodata -j .dynamic -j .dynsym -j .rel -j .rela -j .reloc \
        --target=efi-app-x86_64 bbtk.so bootx64.efi

ls -la bootx64.efi
echo "=== BBTK собран ==="
