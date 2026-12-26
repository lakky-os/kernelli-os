#!/bin/bash
# restore_rootfs.sh — извлечение rootfs из собранного squashfs (с исключениями жирного)
B=/home/z/my-project/build
R=$B/rootfs
LOG=$B/restore_rootfs.log
exec >>"$LOG" 2>&1
set -x
date
export PATH="$B/tools/bin/usr/bin:$PATH"
export LD_LIBRARY_PATH="$B/tools/bin/usr/lib/x86_64-linux-gnu:$B/tools/bin/lib/x86_64-linux-gnu"
cd "$B"
rm -rf "$R" /tmp/sqv /tmp/sqv2 /tmp/sqx /tmp/sqx2 /tmp/fixdir
unsquashfs -f -d "$R" iso-root.squashfs \
  usr etc home root lib lib64 bin sbin opt run srv boot \
  var/log var/lib/dpkg var/lib/systemd var/lib/pulse var/lib/alsa var/lib/polkit-1 \
  var/lib/dbus var/lib/systemd var/spool 2>&1 | tail -3
# пароль/пользователи и etc уже внутри; ярлык установщика вернуть
cp -f "$R/usr/share/applications/kernelli-install.desktop" \
      "$R/root/Desktop/Установить Kernelli OS на диск.desktop"
cp -f "$R/usr/share/applications/kernelli-install.desktop" \
      "$R/home/user/Desktop/Установить Kernelli OS на диск.desktop"
chown -R 1000:1000 "$R/home/user" 2>/dev/null || true
date
touch /tmp/ROOTFS-RESTORED
