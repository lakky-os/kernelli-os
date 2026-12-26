#!/bin/bash
# retry161.sh — дожать unpack недостающих deb (идемпотентно, с мониторингом диска)
B=/home/z/my-project/build
R=$B/rootfs
LOG=/home/z/my-project/build/retry.log
EXCLUDE="busybox-static|xorriso|grub-common|grub-pc-bin|grub-efi-amd64-bin|mtools|squashfs-tools|^fdisk_|libisoburn1t64|libisofs6t64|libburn4t64|libjte2|libdevmapper1.02.1|linux-image-amd64_|linux-image-6.12|qemu-system|qemu-utils|seabios|ipxe-qemu|-dev_|-dev\.|gcc-14|cpp-14|binutils|g\+\+|gfortran|linux-headers|libgtk-4-dev"
exec >>"$LOG" 2>&1
date
n=0; fail=0
for d in "$B"/debs/*.deb; do
  base=$(basename "$d")
  if echo "$base" | grep -qE "$EXCLUDE"; then continue; fi
  if ! dpkg-deb -x "$d" "$R" 2>/dev/null; then
    echo "FAIL: $base"; fail=$((fail+1))
  else
    n=$((n+1))
  fi
  if [ $(( (n+fail) % 60 )) -eq 0 ]; then
    echo "df: $(df -m / | tail -1 | awk '{print $4}')M free (ok=$n fail=$fail)"
  fi
done
echo "RETRY: ok=$n fail=$fail"
date
touch /tmp/RETRY-DONE
