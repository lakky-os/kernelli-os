#!/bin/bash
# build_img.sh — диск GPT для записи на флешку (1.6, BBTK убран):
# p1 ESP (grubx64.efi + vmlinuz + initrd.xz + grub.cfg),
# p2 ROOT (FAT32, /live/rootfs.squashfs + /boot/grub/grub.cfg),
# p3 XMDROOT (запасное ядро + grubx64.efi + xmd.squashfs).
# UEFI: firmware -> p1/efi/boot/bootx64.efi -> early cfg ищет /live/rootfs.squashfs
# (есть на p2 FAT) -> prefix ($root)/boot/grub -> grub.cfg.
set -e
B=/home/z/my-project/build
T=$B/tools/bin
export PATH="$T/usr/bin:$T/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$T/usr/lib/x86_64-linux-gnu:$T/lib/x86_64-linux-gnu"

IMG=$B/icelive.img
GRUB_EFI=$B/grubx64.efi
# vmlinuz: из build/kernel (если rootfs удалена) либо из rootfs
VMLINUZ=$(ls "$B"/kernel/vmlinuz-* 2>/dev/null | head -1)
[ -n "$VMLINUZ" ] || { KVER=$(ls "$B/rootfs/boot" | grep vmlinuz | sed 's/vmlinuz-//'); VMLINUZ=$B/rootfs/boot/vmlinuz-$KVER; }

[ -f "$B/iso-root.squashfs" ] || { echo "нет iso-root.squashfs"; exit 1; }
[ -f "$B/xmd.squashfs" ]      || { echo "нет xmd.squashfs"; exit 1; }
[ -f "$GRUB_EFI" ] || { echo "нет grubx64.efi (сначала build_iso.sh)"; exit 1; }

SQ=$(stat -c%s "$B/iso-root.squashfs")
XSQ=$(stat -c%s "$B/xmd.squashfs")
VML=$(stat -c%s "$VMLINUZ")
echo "rootfs.squashfs: $SQ байт; xmd.squashfs: $XSQ байт; vmlinuz: $VML байт"

# ---------- геометрия (сектора 512Б) ----------
CYL=1008                                                  # 16 голов * 63 сектора
P1_START=2048;   P1_SIZE=262080                           # 128M ESP
P2_START=264128                                           # сразу после ESP
# p2 ROOT: размер по факту squashfs + запас 40M, кратно цилиндру; не меньше 700M
P2_MIN=$(( (SQ + 40*1024*1024 + CYL*512 - 1) / (CYL*512) * CYL ))
P2_SIZE=1433376                                           # 700M по умолчанию
[ "$P2_MIN" -gt "$P2_SIZE" ] && P2_SIZE=$P2_MIN
P3_START=$(( P2_START + P2_SIZE ))
# p3 в СЕКТОРАХ: (xmd.squashfs + vmlinuz + grub + запас 40M), кратен цилиндру
P3_SIZE=$(( (XSQ + VML + $(stat -c%s "$GRUB_EFI") + 40*1024*1024 + CYL*512 - 1) / (CYL*512) * CYL ))
# +4096 секторов (2M) — резерв GPT (backup-заголовок+таблица) после последнего раздела
IMG_SIZE=$(( (P3_START + P3_SIZE + 4096) * 512 ))
P2_OFF=$(( P2_START * 512 )); P3_OFF=$(( P3_START * 512 ))
P2_CYL=$(( P2_SIZE / CYL ));  P3_CYL=$(( P3_SIZE / CYL ))
echo "p2 ROOT: $P2_SIZE секторов ($(( P2_SIZE * 512 / 1024 / 1024 ))M, offset $P2_OFF); p3 XMDROOT: $P3_SIZE секторов ($(( P3_SIZE * 512 / 1024 / 1024 ))M, offset $P3_OFF); IMG: $IMG_SIZE байт"

# ---------- p1: ESP (GRUB EFI + ядро + initrd + cfg) ----------
rm -f "$B/esp.img"
truncate -s $((P1_SIZE * 512)) "$B/esp.img"
mformat -i "$B/esp.img" -C -t 260 -h 16 -s 63 ::
mmd -i "$B/esp.img" ::/efi ::/efi/boot ::/boot ::/boot/grub
mcopy -i "$B/esp.img" "$GRUB_EFI" ::/efi/boot/bootx64.efi
# копия grub.cfg на ESP: ранний конфиг ищет /live/rootfs.squashfs (на p2),
# но на случай смены приоритета ищем и cfg прямо на ESP
mcopy -i "$B/esp.img" "$B/iso-cfg/grub.cfg" ::/boot/grub/grub.cfg
mcopy -i "$B/esp.img" "$VMLINUZ" ::/boot/vmlinuz
mcopy -i "$B/esp.img" "$B/initrd.xz" ::/boot/initrd.xz
echo "p1 ESP готов ($(mdir -i "$B/esp.img" ::/efi/boot ::/boot/grub 2>/dev/null | grep -cE "efi|vmlinuz|initrd|cfg") файлов)"

# ---------- GPT-разметка: dd ESP теперь, таблицу — В КОНЦЕ ----------
rm -f "$IMG"
truncate -s $IMG_SIZE "$IMG"

dd if="$B/esp.img" of="$IMG" bs=512 seek=$P1_START conv=notrunc status=none
rm -f "$B/esp.img"

# p2 ROOT: FAT32 прямо в IMG (mtools offset) — геометрия по факту P2_SIZE
mformat -i "$IMG@@$P2_OFF" -t $P2_CYL -h 16 -s 63 ::
mmd -i "$IMG@@$P2_OFF" ::/live ::/boot ::/boot/grub
mcopy -i "$IMG@@$P2_OFF" "$B/iso-root.squashfs" ::/live/rootfs.squashfs
mcopy -i "$IMG@@$P2_OFF" "$B/iso-cfg/grub.cfg" ::/boot/grub/grub.cfg
mcopy -i "$IMG@@$P2_OFF" "$VMLINUZ" ::/boot/vmlinuz
mcopy -i "$IMG@@$P2_OFF" "$B/initrd.xz" ::/boot/initrd.xz
echo "p2 ROOT готов"

# p3 XMDROOT: запасное ядро + grub EFI + xmd.squashfs
mformat -i "$IMG@@$P3_OFF" -t $P3_CYL -h 16 -s 63 ::
mmd -i "$IMG@@$P3_OFF" ::/xmd ::/boot ::/efi ::/efi/boot
mcopy -i "$IMG@@$P3_OFF" "$B/xmd.squashfs" ::/xmd/xmd.squashfs
mcopy -i "$IMG@@$P3_OFF" "$VMLINUZ" ::/boot/vmlinuz
mcopy -i "$IMG@@$P3_OFF" "$GRUB_EFI" ::/efi/boot/bootx64.efi
echo "p3 XMDROOT готов"

# mformat/mcopy могут «усечь» образ до конца p3-региона — восстанавливаем размер
truncate -s "$IMG_SIZE" "$IMG"

# ---------- GPT-таблица последней операцией ----------
sfdisk "$IMG" <<EOF
label: gpt
unit: sectors
first-lba: 2048
p1: start=$P1_START, size=$P1_SIZE, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="ESP"
p2: start=$P2_START, size=$P2_SIZE, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, name="ROOT"
p3: start=$P3_START, size=$P3_SIZE, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, name="XMDROOT"
EOF

echo "=== IMG готов: $IMG ($(du -h "$IMG" | cut -f1)) ==="
