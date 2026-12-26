#!/bin/bash
# build_iso.sh — гибридный ISO 1.6: GRUB и для BIOS, и для UEFI (BBTK убран).
# BIOS: El Torito eltorito.img (cdboot.img + core.img i386-pc)
# UEFI: El Torito efi.img (FAT с bootx64.efi = grub x86_64-efi)
# GRUB сам читает iso9660, поэтому squashfs в efi.img не нужен.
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
GRUB_EFI="$B/tools/bin/usr/lib/grub/x86_64-efi"

[ -f "$B/xmd.squashfs" ] || { echo "нет xmd.squashfs — сначала build_xmd.sh"; exit 1; }

rm -rf "$ISO"; mkdir -p "$ISO"/boot/grub/fonts $ISO/live

# --- содержимое ISO (малые файлы); большие squashfs идут graft-точками в xorriso
# (экономия ~850МБ места на диске: без копий в дереве) ---
cp "$VMLSRC" "$ISO/boot/vmlinuz"
cp "$B/initrd.xz" "$ISO/boot/initrd.xz"
# memtest86+ (реальный тест ОЗУ в меню GRUB) — из build/kernel или deb-кеша
if [ -f "$B/kernel/memtest86+x64.bin" ]; then
  cp "$B/kernel/memtest86+x64.bin" "$ISO/boot/memtest86+.bin"
  echo "memtest: $(du -h "$ISO/boot/memtest86+.bin" | cut -f1)"
elif ls "$B"/debs/memtest86+_*.deb >/dev/null 2>&1; then
  rm -rf /tmp/mt86 && mkdir -p /tmp/mt86
  dpkg-deb -x "$B"/debs/memtest86+_*.deb /tmp/mt86
  MT=$(find /tmp/mt86/boot -name 'memtest86+x64.bin' -o -name 'memtest86+.bin' | head -1)
  [ -n "$MT" ] && cp "$MT" "$ISO/boot/memtest86+.bin" && echo "memtest: $(du -h "$ISO/boot/memtest86+.bin" | cut -f1)"
fi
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
# автоподгонка под экран: GRUB выбирает родное разрешение монитора
set gfxmode=auto
set gfxpayload=keep
loadfont /boot/grub/fonts/unicode.pf2
terminal_output gfxterm
background_image /boot/grub/background.png
set color_normal=white/black
set menu_color_normal=white/black
set menu_color_highlight=black/light-gray
menuentry "Запуск Kernelli OS 1.6 (X11: Openbox/XFWM4 + tint2)" {
    echo "Загрузка ядра..."
    linux /boot/vmlinuz quiet loglevel=3 panic=0 console=tty1 console=ttyS0,115200n8 preempt=full threadirqs mitigations=off nowatchdog
    echo "Загрузка initramfs..."
    initrd /boot/initrd.xz
}
menuentry "Кернелли ОС — консольный режим (apt и Recovery в тексте)" {
    linux /boot/vmlinuz quiet loglevel=3 panic=0 console=tty1 console=ttyS0,115200n8 mitigations=off nowatchdog systemd.unit=multi-user.target
    initrd /boot/initrd.xz
}
menuentry "Проверка оперативной памяти (memtest86+)" {
    linux16 /boot/memtest86+.bin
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
if [ -f "$B/tools/bin/usr/share/grub/unicode.pf2" ]; then
  cp -f "$B/tools/bin/usr/share/grub/unicode.pf2" "$ISO/boot/grub/fonts/unicode.pf2"
else
  rm -rf /tmp/grubcom && mkdir -p /tmp/grubcom
  dpkg-deb -x "$B"/debs/grub-common_*.deb /tmp/grubcom
  cp -f /tmp/grubcom/usr/share/grub/unicode.pf2 "$ISO/boot/grub/fonts/unicode.pf2"
fi
cp -f "$B/grub-theme/background.png" "$ISO/boot/grub/background.png"

# --- ранний конфиг GRUB (общий для BIOS и EFI): поиск носителя по файлу ---
cat > "$B/grub-early.cfg" <<'EOF'
search --no-floppy --set=root --file /live/rootfs.squashfs
set prefix=($root)/boot/grub
normal
EOF

# копия grub.cfg для build_img.sh (ESP и p2 FAT)
mkdir -p "$B/iso-cfg"
cp -f "$ISO/boot/grub/grub.cfg" "$B/iso-cfg/grub.cfg"

# --- BIOS: core.img + cdboot.img -> El Torito образ ---
grub-mkimage -O i386-pc -d "$GRUB_PC" -c "$B/grub-early.cfg" \
  -o "$B/grub-core-bios.img" -p '(cd0)/boot/grub' \
  biosdisk iso9660 part_msdos part_gpt search search_fs_file search_label \
  normal linux linux16 echo test ls sleep halt reboot \
  font video all_video gfxterm gfxmenu gfxterm_background gfxterm_menu \
  png jpeg video_bochs video_cirrus terminal gzio configfile minicmd
cat "$GRUB_PC/cdboot.img" "$B/grub-core-bios.img" > "$ISO/boot/grub/eltorito.img"

# --- UEFI: bootx64.efi = grub x86_64-efi с ранним конфигом (BBTK убран) ---
grub-mkimage -O x86_64-efi -d "$GRUB_EFI" -c "$B/grub-early.cfg" \
  -o "$B/grubx64.efi" -p '(cd0)/boot/grub' \
  iso9660 fat part_gpt part_msdos search search_fs_file search_label \
  normal linux echo test ls sleep halt reboot \
  font video all_video gfxterm gfxmenu gfxterm_background gfxterm_menu \
  png jpeg terminal gzio configfile minicmd efi_gop efi_uga
echo "grubx64.efi: $(du -h "$B/grubx64.efi" | cut -f1)"

# --- efi.img: FAT только с bootx64.efi (GRUB читает ISO сам) ---
rm -f "$ISO/boot/efi.img"
truncate -s 8M "$ISO/boot/efi.img"
mformat -i "$ISO/boot/efi.img" -C -t 64 -h 16 -s 63 ::
mmd -i "$ISO/boot/efi.img" ::/efi ::/efi/boot
mcopy -i "$ISO/boot/efi.img" "$B/grubx64.efi" ::/efi/boot/bootx64.efi
echo "efi.img содержимое:"; mdir -i "$ISO/boot/efi.img" ::/efi/boot | grep -E "efi"

# --- сборка гибридного ISO (большие файлы — graft-точками, без копий в дереве) ---
xorriso -as mkisofs \
  -o "$B/icelive.iso" \
  -volid KERNELLI_16 \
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
