#!/bin/bash
# build_img.sh — диск GPT для записи на флешку: p1 ESP (BBTK+GRUB+ядро+initrd),
# p2 ROOT (FAT32, rootfs.squashfs), p3 XMDROOT (запасное ядро+BBTK+xmd.squashfs).
# v2: p3 вычисляется по факту (xmd.squashfs+vmlinuz+запас), FAT p2/p3 пишутся
# прямо в IMG через mtools offset (-i img@байт) — без временных part-файлов.
set -e
B=/home/z/my-project/build
T=$B/tools/bin
export PATH="$T/usr/bin:$T/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$T/usr/lib/x86_64-linux-gnu:$T/lib/x86_64-linux-gnu"

IMG=$B/icelive.img
BBTK=/home/z/my-project/scripts/bbtk/bootx64.efi
# vmlinuz: из build/kernel (если rootfs удалена) либо из rootfs
VMLINUZ=$(ls "$B"/kernel/vmlinuz-* 2>/dev/null | head -1)
[ -n "$VMLINUZ" ] || { KVER=$(ls "$B/rootfs/boot" | grep vmlinuz | sed 's/vmlinuz-//'); VMLINUZ=$B/rootfs/boot/vmlinuz-$KVER; }

[ -f "$B/iso-root.squashfs" ] || { echo "нет iso-root.squashfs"; exit 1; }
[ -f "$B/xmd.squashfs" ]      || { echo "нет xmd.squashfs"; exit 1; }
[ -e "$BBTK" ] || { echo "нет BBTK"; exit 1; }

SQ=$(stat -c%s "$B/iso-root.squashfs")
XSQ=$(stat -c%s "$B/xmd.squashfs")
VML=$(stat -c%s "$VMLINUZ")
GRUBS=$(stat -c%s /home/z/my-project/scripts/bbtk/grub/grubn.efi)
GRUBS=$(( GRUBS + $(stat -c%s /home/z/my-project/scripts/bbtk/grub/grubs.efi) + $(stat -c%s /home/z/my-project/scripts/bbtk/grub/grubf.efi) + $(stat -c%s "$BBTK") ))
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
# p3 в СЕКТОРАХ: (xmd.squashfs + vmlinuz + загрузчики + запас 40M), кратен цилиндру
P3_SIZE=$(( (XSQ + VML + GRUBS + 40*1024*1024 + CYL*512 - 1) / (CYL*512) * CYL ))
# +4096 секторов (2M) — резерв GPT (backup-заголовок+таблица) после последнего раздела
IMG_SIZE=$(( (P3_START + P3_SIZE + 4096) * 512 ))
P2_OFF=$(( P2_START * 512 )); P3_OFF=$(( P3_START * 512 ))
P2_CYL=$(( P2_SIZE / CYL ));  P3_CYL=$(( P3_SIZE / CYL ))
echo "p2 ROOT: $P2_SIZE секторов ($(( P2_SIZE * 512 / 1024 / 1024 ))M, offset $P2_OFF); p3 XMDROOT: $P3_SIZE секторов ($(( P3_SIZE * 512 / 1024 / 1024 ))M, offset $P3_OFF); IMG: $IMG_SIZE байт"

# ---------- p1: ESP (BBTK + GRUB-EFI + ядро + initrd) ----------
rm -f "$B/esp.img"
truncate -s $((P1_SIZE * 512)) "$B/esp.img"
mformat -i "$B/esp.img" -C -t 260 -h 16 -s 63 ::
mmd -i "$B/esp.img" ::/efi ::/efi/boot ::/boot
mcopy -i "$B/esp.img" "$BBTK" ::/efi/boot/bootx64.efi
for g in grubn grubs grubf; do
  mcopy -i "$B/esp.img" "/home/z/my-project/scripts/bbtk/grub/$g.efi" ::/efi/boot/$g.efi
done
mcopy -i "$B/esp.img" "$VMLINUZ" ::/boot/vmlinuz
mcopy -i "$B/esp.img" "$B/initrd.xz" ::/boot/initrd.xz
echo "p1 ESP готов ($(mdir -i "$B/esp.img" ::/efi/boot ::/boot 2>/dev/null | grep -cE "efi|vmlinuz|initrd") файлов)"

# ---------- GPT-разметка: dd ESP теперь, таблицу — В КОНЦЕ (после mformat,
# иначе mformat -C @offset обрезает хвост файла и GPT backup-заголовок пропадает)
rm -f "$IMG"
truncate -s $IMG_SIZE "$IMG"

dd if="$B/esp.img" of="$IMG" bs=512 seek=$P1_START conv=notrunc status=none
rm -f "$B/esp.img"

# p2 ROOT: FAT32 прямо в IMG (mtools offset) — геометрия по факту P2_SIZE
mformat -i "$IMG@@$P2_OFF" -t $P2_CYL -h 16 -s 63 ::
mmd -i "$IMG@@$P2_OFF" ::/live
mcopy -i "$IMG@@$P2_OFF" "$B/iso-root.squashfs" ::/live/rootfs.squashfs
echo "p2 ROOT готов"

# p3 XMDROOT: запасное ядро + BBTK + GRUB + xmd.squashfs
mformat -i "$IMG@@$P3_OFF" -t $P3_CYL -h 16 -s 63 ::
mmd -i "$IMG@@$P3_OFF" ::/xmd ::/boot ::/efi ::/efi/boot
mcopy -i "$IMG@@$P3_OFF" "$B/xmd.squashfs" ::/xmd/xmd.squashfs
mcopy -i "$IMG@@$P3_OFF" "$VMLINUZ" ::/boot/vmlinuz
mcopy -i "$IMG@@$P3_OFF" "$BBTK" ::/efi/boot/bootx64.efi
for g in grubn grubs grubf; do
  mcopy -i "$IMG@@$P3_OFF" "/home/z/my-project/scripts/bbtk/grub/$g.efi" ::/efi/boot/$g.efi
done
echo "p3 XMDROOT готов"

# mformat/mcopy могут «усечь» образ до конца p3-региона — восстанавливаем размер
# с GPT-резервом (4096 секторов), иначе sfdisk не сможет положить backup-заголовок
truncate -s "$IMG_SIZE" "$IMG"

# ---------- GPT-таблица последней операцией (файл больше не меняется) ----------
sfdisk "$IMG" <<EOF
label: gpt
unit: sectors
first-lba: 2048
p1: start=$P1_START, size=$P1_SIZE, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="ESP"
p2: start=$P2_START, size=$P2_SIZE, type=4F68BCE3-E8CD-4DB1-96E7-FBCAF984B709, name="ROOT"
p3: start=$P3_START, size=$P3_SIZE, type=4F68BCE3-E8CD-4DB1-96E7-FBCAF984B709, name="XMDROOT"
EOF

echo "=== IMG готов: $IMG ($(du -h "$IMG" | cut -f1)) ==="
