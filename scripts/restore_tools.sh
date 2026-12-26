#!/bin/bash
# Восстановление сборочных инструментов из deb-кеша (докачка: scripts/fetch_by_status.py)
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
T=$B/tools
mkdir -p "$T/bin" "$T/kmod" "$T/busybox"

PKGS_BIN="xorriso libisoburn1t64 libisofs6t64 libburn4t64 libjte2 libacl1 libattr1 \
squashfs-tools liblzo2-2 mtools grub-common grub-pc-bin grub-efi-amd64-bin \
util-linux fdisk libfdisk1 libmount1 libblkid1 libuuid1 libsmartcols1 libtinfo6 \
libselinux1 libpcre2-8-0 cpio libgcc-s1 libstdc++6 libdevmapper1.02.1 pkgconf"
PKGS_KMOD="kmod libzstd1 liblzma5 zlib1g"
PKGS_BUSYBOX="busybox-static"

for p in $PKGS_BIN $PKGS_KMOD $PKGS_BUSYBOX; do
  deb=$(ls "$B/debs/${p}_"*.deb 2>/dev/null | head -1)
  [ -n "$deb" ] || { echo "!! нет deb для $p (запусти: python3 scripts/fetch_by_status.py)"; exit 1; }
  case "$p" in
    kmod) dpkg-deb -x "$deb" "$T/kmod" ;;
    busybox-static) dpkg-deb -x "$deb" "$T/busybox" ;;
    *) dpkg-deb -x "$deb" "$T/bin" ;;
  esac
  echo "распакован: $p"
done

export LD_LIBRARY_PATH="$T/bin/usr/lib/x86_64-linux-gnu:$T/bin/lib/x86_64-linux-gnu"
export PATH="$T/bin/usr/bin:$T/bin/usr/sbin:$PATH"
echo "=== smoke tests ==="
xorriso --version 2>&1 | head -1
mksquashfs -version 2>&1 | head -1
grub-mkimage --version 2>&1 | head -1
mformat --version 2>&1 | head -1
sfdisk --version 2>&1 | head -1
"$T/kmod/usr/sbin/depmod" --version 2>&1 | head -1 || "$T/kmod/bin/kmod" --version 2>&1 | head -2
"$T/busybox/usr/bin/busybox" | head -1
ls "$T/bin/usr/lib/grub/i386-pc/boot_hybrid.img" >/dev/null && echo "boot_hybrid.img OK"
for m in iso9660 fat ext2 search_fs_file normal linux all_video gfxterm; do ls "$T/bin/usr/lib/grub/x86_64-efi/$m.mod" >/dev/null || echo "!! нет модуля $m"; done; echo "grub EFI modules OK"
cpio --version 2>&1 | head -1
echo "=== инструменты восстановлены ==="
