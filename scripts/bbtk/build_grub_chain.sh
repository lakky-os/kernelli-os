#!/bin/bash
# Пересборка GRUB-EFI цепочки BBTK (grubn/grubs/grubf) с ОПТИМИЗИРОВАННЫМ cmdline:
# preempt=full threadirqs mitigations=off nowatchdog — отзывчивость и скорость.
set -e
B=/home/z/my-project/build
T=$B/tools/bin
BB=/home/z/my-project/scripts/bbtk
OUT=$BB/grub
mkdir -p "$OUT"

CMDLINE="quiet loglevel=3 panic=0 console=tty1 console=ttyS0,115200n8 preempt=full threadirqs mitigations=off nowatchdog"

mkchain() { # $1=имя, $2=доп. cmdline
  local name="$1" extra="$2"
  cat > /tmp/grub-early-$name.cfg <<EOF
search --no-floppy --file /boot/vmlinuz --set=root
set prefix=(\$root)/
linux (\$root)/boot/vmlinuz $CMDLINE $extra
initrd (\$root)/boot/initrd.xz
boot
EOF
  grub-mkimage -O x86_64-efi -d "$T/usr/lib/grub/x86_64-efi" \
    -c /tmp/grub-early-$name.cfg \
    -o "$OUT/$name.efi" -p '(hd0,gpt1)/' \
    search search_fs_file search_label search_fs_uuid linux configfile minicmd \
    echo test ls sleep halt reboot gzio normal terminal efi_gop efi_uga \
    all_video video font fat iso9660 part_gpt part_msdos
  echo "$name.efi: $(stat -c%s "$OUT/$name.efi") байт (cmdline: $CMDLINE $extra)"
}

mkchain grubn ""
mkchain grubs "xmd=shell"
mkchain grubf "xmd=fix"
echo "=== GRUB-EFI цепочка пересобрана ==="
