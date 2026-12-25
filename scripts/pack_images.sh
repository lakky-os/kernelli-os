#!/bin/bash
# Упаковка initramfs -> initrd.xz + сборка squashfs (rootfs и xmdrootfs)
set -e
B=/home/z/my-project/build
export PATH="$B/tools/bin/usr/bin:$B/tools/bin/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$B/tools/bin/usr/lib/x86_64-linux-gnu:$B/tools/bin/lib/x86_64-linux-gnu"

# --- initrd.xz ---
echo "=== упаковка initrd.xz ==="
( cd "$B/initramfs" && find . -print0 | cpio -0 -o -H newc --quiet | xz -T1 -9e --check=crc32 ) > "$B/initrd.xz"
ls -la "$B/initrd.xz"

# --- очистка дерева initramfs (модули больше не нужны отдельно) ---
du -sh "$B/initramfs" | cut -f1

# --- rootfs.squashfs ---
echo "=== mksquashfs rootfs ==="
rm -f "$B/iso-root.squashfs"
mksquashfs "$B/rootfs" "$B/iso-root.squashfs" -comp xz -b 1M -Xdict-size 100% -noappend -all-root -no-progress 2>&1 | tail -2

# --- xmd.squashfs ---
echo "=== mksquashfs xmdrootfs ==="
rm -f "$B/xmd.squashfs"
mksquashfs "$B/xmdrootfs" "$B/xmd.squashfs" -comp xz -b 1M -Xdict-size 100% -noappend -all-root -no-progress 2>&1 | tail -2

ls -la "$B/iso-root.squashfs" "$B/xmd.squashfs"
echo "=== готово ==="
