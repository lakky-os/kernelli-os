#!/bin/bash
# Полное восстановление фикса USB-загрузки: eltorito + патч ISO
set -e
export PATH=/home/z/my-project/tools-root/usr/bin:/home/z/my-project/qemu-root/root/usr/bin:$PATH
export LD_LIBRARY_PATH=/home/z/my-project/tools-root/usr/lib/x86_64-linux-gnu:/home/z/my-project/qemu-root/root/usr/lib/x86_64-linux-gnu
ISO=/home/z/my-project/kerneliols-1.6.5.iso
X=/home/z/my-project/qemu-root/root/usr/bin/xorriso

echo "=== 1. извлечение модулей grub из ISO ==="
rm -rf /tmp/iso-grub /tmp/mkmods /tmp/live
mkdir -p /tmp/iso-grub /tmp/mkmods /tmp/live
$X -osirrox on -indev $ISO \
  -extract /boot/grub/i386-pc /tmp/iso-grub/i386-pc \
  -extract /live/vmlinuz /tmp/live/vmlinuz \
  -extract /live/initrd.img /tmp/live/initrd.img 2>&1 | tail -1
chmod -R u+rw /tmp/iso-grub /tmp/live

echo "=== 2. каталог для mkimage ==="
cp /tmp/iso-grub/i386-pc/*.mod /tmp/mkmods/ 2>/dev/null || true
# eltorito.img в извлечённом каталоге не модуль — не копируем
cp /home/z/my-project/tools-root/usr/lib/grub/i386-pc/*.lst /tmp/mkmods/
cp /home/z/my-project/qemu-root/root/usr/lib/grub/i386-pc/{kernel.img,lzma_decompress.img,cdboot.img,diskboot.img,boot.img,modinfo.sh} /tmp/mkmods/
echo "файлов в mkmods: $(ls /tmp/mkmods | wc -l)"

echo "=== 3. early.cfg ==="
printf 'search --no-floppy --file --set=root /boot/grub/grub.cfg\nset prefix=($root)/boot/grub\n' > /tmp/early.cfg

echo "=== 4. сборка eltorito.img ==="
grub-mkimage -d /tmp/mkmods -O i386-pc-eltorito \
  -c /tmp/early.cfg -p '(cd)/boot/grub' -o /tmp/eltorito-trim.img \
  biosdisk iso9660 normal configfile search search_fs_file search_label search_fs_uuid \
  linux all_video gfxterm gfxterm_background gfxmenu font png test true halt reboot boot \
  minicmd
ls -la /tmp/eltorito-trim.img
[ $(stat -c%s /tmp/eltorito-trim.img) -le 194295 ] && echo "РАЗМЕР ОК (<= 194295)" || { echo "СЛИШКОМ БОЛЬШОЙ!"; exit 1; }

echo "=== 5. патч ISO ==="
python3 /home/z/my-project/scripts/patch-iso-usbfix.py