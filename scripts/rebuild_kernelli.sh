#!/bin/bash
# rebuild_kernelli.sh — пересборка поверх готового rootfs:
# брендинг Kernelli OS + XMD recovery (shell, fsck) + squashfs + ISO + IMG.
# Полная пересборка rootfs не нужна: deb-кеш уже распакован (build/rootfs).
set -e
cd /home/z/my-project
B=/home/z/my-project/build
R=$B/rootfs
S=/home/z/my-project/scripts

echo "=== [1/8] xmd-services (строки Kernelli OS) ==="
export PKG_CONFIG_PATH="$B/hosttools/usr/lib/x86_64-linux-gnu/pkgconfig:$B/hosttools/usr/share/pkgconfig"
gcc -O2 -w $(pkgconf --cflags x11 xft fontconfig) "$S/xmd/xmd-services.c" \
    -o "$R/usr/bin/xmd-services" $(pkgconf --libs x11 xft fontconfig)
unset PKG_CONFIG_PATH
echo "собран: $(stat -c%s "$R/usr/bin/xmd-services") байт"

echo "=== [2/8] конфиги (новые строки) ==="
bash "$S/install_xmd_config.sh" 2>&1 | tail -2
bash "$S/tune_speed.sh" 2>&1 | tail -1

echo "=== [3/8] брендинг Kernelli OS ==="
bash "$S/branding.sh"

echo "=== [4/8] squashfs rootfs ==="
export PATH="$B/tools/bin/usr/bin:$B/tools/bin/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$B/tools/bin/usr/lib/x86_64-linux-gnu:$B/tools/bin/lib/x86_64-linux-gnu"
rm -f "$B/iso-root.squashfs"
mksquashfs "$R" "$B/iso-root.squashfs" -comp zstd -Xcompression-level 12 -b 1M -noappend -all-root -quiet
unset LD_LIBRARY_PATH
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

echo "=== [5/8] xmd.squashfs (recovery: shell + fsck) ==="
bash "$S/build_xmd.sh" 2>&1 | grep -Ev "^$" | tail -4

echo "=== [6/8] ISO ==="
bash "$S/build_iso.sh" 2>&1 | tail -2

echo "=== [7/8] IMG ==="
bash "$S/build_img.sh" 2>&1 | tail -4

echo "=== [8/8] Готово ==="
ls -la "$B/icelive.iso" "$B/icelive.img" "$B/iso-root.squashfs" "$B/xmd.squashfs"
df -h / | tail -1
