#!/bin/bash
# Гибридный ISO: UEFI через BBTK (свой загрузчик), BIOS через GRUB (fallback)
# efi.img (FAT) содержит BBTK + vmlinuz + initrd.xz — BBTK читает их из своего тома
set -e
B=/home/z/my-project/build
R=$B/rootfs
ISO=$B/isotree
# vmlinuz: из build/kernel (если rootfs уже удалена после сборки squashfs) либо из rootfs
VMLSRC=$(ls "$B"/kernel/vmlinuz-* 2>/dev/null | head -1)
[ -n "$VMLSRC" ] || VMLSRC=$(ls "$R/boot"/vmlinuz-* | head -1)
KVER=$(basename "$VMLSRC" | sed 's/vmlinuz-//')

export PATH="$B/tools/bin/usr/bin:$B/tools/bin/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$B/tools/bin/usr/lib/x86_64-linux-gnu:$B/tools/bin/lib/x86_64-linux-gnu"
GRUB_PC="$B/tools/bin/usr/lib/grub/i386-pc"

BBTK=/home/z/my-project/scripts/bbtk/bootx64.efi
[ -e "$BBTK" ] || { echo "нет BBTK bootx64.efi"; exit 1; }
[ -f "$B/xmd.squashfs" ] || { echo "нет xmd.squashfs — сначала build_xmd.sh"; exit 1; }

rm -rf "$ISO"; mkdir -p "$ISO"/boot/grub $ISO/live $ISO/efi/boot

# --- содержимое ISO (малые файлы); большие squashfs идут graft-точками в xorriso
# (экономия ~850МБ места на диске: без копий в дереве) ---
cp "$VMLSRC" "$ISO/boot/vmlinuz"
cp "$B/initrd.xz" "$ISO/boot/initrd.xz"
cp "$BBTK" "$ISO/efi/boot/bootx64.efi"
ROOTSQ="$B/iso-root.squashfs"
XMDQ="$B/xmd.squashfs"
[ -f "$ROOTSQ" ] || { echo "нет iso-root.squashfs"; exit 1; }
[ -f "$XMDQ" ] || { echo "нет xmd.squashfs — сначала build_xmd.sh"; exit 1; }

cat > "$ISO/boot/grub/grub.cfg" <<EOF
set timeout=5
set default=0
insmod all_video
insmod gfxterm
insmod png
set gfxmode=1024x768
# обычный шрифт GRUB с кириллицей (DejaVu): unicode.pf2
loadfont /boot/grub/fonts/unicode.pf2
terminal_output gfxterm
# картинка на заднем плане; рамку меню рисует сам GRUB (текст, без темы)
background_image /boot/grub/background.png
set color_normal=white/black
set menu_color_normal=white/black
set menu_color_highlight=black/light-gray
menuentry "Запуск Kernelli OS (X11: Openbox + tint2)" {
    echo "Загрузка ядра..."
    linux /boot/vmlinuz quiet loglevel=3 panic=0 console=tty1 console=ttyS0,115200n8 preempt=full threadirqs mitigations=off nowatchdog
    echo "Загрузка initramfs..."
    initrd /boot/initrd.xz
}
menuentry "Демонстрация Kernel Panic (текстовый режим)" {
    linux /boot/vmlinuz loglevel=7 panic=0 console=tty1 console=ttyS0,115200n8 preempt=full threadirqs mitigations=off nowatchdog panic_demo
    initrd /boot/initrd.xz
}
menuentry "XMD Recovery: Shell" {
    linux /boot/vmlinuz quiet loglevel=3 panic=0 console=tty1 console=ttyS0,115200n8 preempt=full threadirqs mitigations=off nowatchdog xmd=shell
    initrd /boot/initrd.xz
}
menuentry "XMD Recovery: Устранение ошибок" {
    linux /boot/vmlinuz quiet loglevel=3 panic=0 console=tty1 console=ttyS0,115200n8 preempt=full threadirqs mitigations=off nowatchdog xmd=fix
    initrd /boot/initrd.xz
}
menuentry "Диагностика: звук, сеть, приложения" {
    linux /boot/vmlinuz quiet loglevel=3 panic=0 console=tty1 console=ttyS0,115200n8 preempt=full threadirqs mitigations=off nowatchdog testmedia=1
    initrd /boot/initrd.xz
}
menuentry "Перезагрузка" { reboot }
menuentry "Выключение" { halt }
EOF

# --- фон GRUB + шрифт с кириллицей (обычный, от grub-common) ---
# (grub-common уже распакован в tools/bin — deb-кеш может отсутствовать)
mkdir -p "$ISO/boot/grub/fonts"
if [ -f "$B/tools/bin/usr/share/grub/unicode.pf2" ]; then
  cp -f "$B/tools/bin/usr/share/grub/unicode.pf2" "$ISO/boot/grub/fonts/unicode.pf2"
else
  rm -rf /tmp/grubcom && mkdir -p /tmp/grubcom
  dpkg-deb -x "$B"/debs/grub-common_*.deb /tmp/grubcom
  cp -f /tmp/grubcom/usr/share/grub/unicode.pf2 "$ISO/boot/grub/fonts/unicode.pf2"
fi
cp -f "$B/grub-theme/background.png" "$ISO/boot/grub/background.png"

# --- ранний конфиг GRUB (BIOS): поиск носителя по файлу ---
cat > "$B/grub-early.cfg" <<'EOF'
search --no-floppy --set=root --file /live/rootfs.squashfs
set prefix=($root)/boot/grub
normal
EOF

# --- BIOS: core.img + cdboot.img -> El Torito образ (только fallback) ---
grub-mkimage -O i386-pc -d "$GRUB_PC" -c "$B/grub-early.cfg" \
  -o "$B/grub-core-bios.img" -p '(cd0)/boot/grub' \
  biosdisk iso9660 part_msdos part_gpt search search_fs_file search_label \
  normal linux linux16 echo test ls sleep halt reboot \
  font video all_video gfxterm gfxmenu gfxterm_background gfxterm_menu \
  png jpeg video_bochs video_cirrus terminal gzio configfile minicmd
cat "$GRUB_PC/cdboot.img" "$B/grub-core-bios.img" > "$ISO/boot/grub/eltorito.img"

# --- efi.img: FAT с BBTK + GRUB-EFI цепочкой + vmlinuz + initrd.xz (32M достаточно) ---
rm -f "$ISO/boot/efi.img"
truncate -s 32M "$ISO/boot/efi.img"
mformat -i "$ISO/boot/efi.img" -C -t 64 -h 16 -s 63 ::
mmd -i "$ISO/boot/efi.img" ::/efi ::/efi/boot ::/boot
mcopy -i "$ISO/boot/efi.img" "$BBTK" ::/efi/boot/bootx64.efi
mcopy -i "$ISO/boot/efi.img" /home/z/my-project/scripts/bbtk/grub/grubn.efi ::/efi/boot/grubn.efi
mcopy -i "$ISO/boot/efi.img" /home/z/my-project/scripts/bbtk/grub/grubs.efi ::/efi/boot/grubs.efi
mcopy -i "$ISO/boot/efi.img" /home/z/my-project/scripts/bbtk/grub/grubf.efi ::/efi/boot/grubf.efi
mcopy -i "$ISO/boot/efi.img" "$ISO/boot/vmlinuz"   ::/boot/vmlinuz
mcopy -i "$ISO/boot/efi.img" "$ISO/boot/initrd.xz" ::/boot/initrd.xz
echo "efi.img содержимое:"; mdir -i "$ISO/boot/efi.img" ::/efi/boot ::/boot | grep -E "efi|vmlinuz|initrd"

# --- сборка гибридного ISO (большие файлы — graft-точками, без копий в дереве) ---
xorriso -as mkisofs \
  -o "$B/icelive.iso" \
  -volid BBTK_LIVE \
  -isohybrid-mbr "$GRUB_PC/boot_hybrid.img" \
  -partition_cyl_align on \
  -b boot/grub/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table \
  -eltorito-alt-boot -e boot/efi.img -no-emul-boot \
  -isohybrid-gpt-basdat \
  -graft-points \
  "$ISO" \
  /live/rootfs.squashfs="$ROOTSQ" \
  /live/xmd.squashfs="$XMDQ"

echo "=== ISO готов: $B/icelive.iso ($(du -h "$B/icelive.iso" | cut -f1)) ==="
