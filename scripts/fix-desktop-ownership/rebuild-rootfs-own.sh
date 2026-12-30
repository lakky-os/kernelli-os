#!/bin/bash
# fix-desktop-ownership/rebuild-rootfs-own.sh
# Фикс «после загрузки нет рабочего стола» для Kernelli OS 1.6.5.
#
# СИМПТОМ: GRUB-меню и ядро грузятся (тексты бегут), потом чёрный экран
# с мигающим курсором — и всё. lightdm падает в цикле перезапуска:
#   - сессия пользователя не создаётся (нет прав на /home/user);
#   - greeter не может записать /var/lib/lightdm/.Xauthority.
#
# ПРИЧИНА: squashfs корневой ФС собран с единым владельцем root:root
# (mksquashfs -force-uid 0 -force-gid 0). В live-системе lightdm
# работает от пользователя lightdm (101:104), а сессия — от user (1000).
#
# МЕТОД: пересборка squashfs с шимом владения (см. squashfs-own.c):
#   /home/user/**            -> 1000:1000 (user)
#   /var/lib/lightdm/**      -> 101:104  (lightdm)
#   /var/cache/lightdm/**    -> 101:104
#   /var/lib/lightdm-data/** -> 101:104
#   /var/spool/mail/user      -> 1000:8   (user:mail)
#   dbus-launch-helper        -> root:messagebus
#   utempter, wall, write     -> root:tty
#   всё остальное             -> root:root
#
# Затем squashfs заменяется в ISO (xorriso 1.5.6, -boot_image any replay —
# корректно перепатчивает гибридный MBR и El Torito).
#
# Проверка приёмки: QEMU загрузка с диска (BIOS и UEFI) до рабочего стола
# (обои «Волны» + панель tint2), см. scripts/full-boot-fixed.sh,
# scripts/uefi-boot-fixed.sh.

set -euo pipefail

PROJ=${PROJ:-/home/z/my-project}
ISO=$PROJ/kerneliols-1.6.5.iso        # база: ISO с исправленным загрузчиком
SQ=/tmp/rootfs-src.squashfs
TREE=/tmp/rfs-own
NEWSQ=/tmp/fixed.squashfs
NEWISO=${NEWISO:-/tmp/kerneliols-1.6.5-fixed.iso}
XORRISO=$PROJ/qemu-root/root/usr/bin/xorriso   # 1.5.6 — без бага isohybrid
UNSQUASHFS=${UNSQUASHFS:-unsquashfs}
MKSQUASHFS=${MKSQUASHFS:-mksquashfs}
export LD_LIBRARY_PATH=$PROJ/tools-root/usr/lib/x86_64-linux-gnu:$PROJ/qemu-root/root/usr/lib/x86_64-linux-gnu

echo "== 1. вырезаем squashfs из ISO (по магии hsqs) =="
python3 $PROJ/scripts/carve-squashfs.py "$ISO" "$SQ"

echo "== 2. извлекаем дерево =="
rm -rf $TREE
$UNSQUASHFS -d $TREE "$SQ" >/dev/null

echo "== 3. шим владения =="
if [ ! -f $PROJ/scripts/libsqown.so ]; then
    gcc -shared -fPIC -O2 -o $PROJ/scripts/libsqown.so \
        "$(dirname "$0")/squashfs-own.c" -ldl
fi

echo "== 4. пересборка squashfs (zstd 19, как в оригинале) =="
rm -f $NEWSQ
OWN_CHROOT=$TREE LD_PRELOAD=$PROJ/scripts/libsqown.so \
    $MKSQUASHFS $TREE $NEWSQ -comp zstd -Xcompression-level 19 \
    -b 1M -noappend -exports 2>&1 | tail -5
# контроль: среди uid должны быть root(0), 1000, 101; среди gid — 0, 5, 997, 104

echo "== 5. замена в ISO с сохранением загрузки =="
rm -f $NEWISO
$XORRISO -indev "$ISO" -outdev $NEWISO \
    -boot_image any replay \
    -update $NEWSQ /live/filesystem.squashfs -commit 2>&1 | tail -5

echo "== 6. байтовая проверка загрузочной цепочки =="
python3 $PROJ/scripts/verify-iso.py $NEWISO

echo "готово: $NEWISO"
sha256sum $NEWISO
