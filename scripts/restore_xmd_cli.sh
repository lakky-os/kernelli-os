#!/bin/bash
# restore_xmd_cli.sh — CLI-скрипты XMD в rootfs (xmd, xmd-reboot, xmd-fsnew, guard)
set -e
B=/home/z/my-project/build
R=$B/rootfs
mkdir -p "$R/usr/lib/xmd" "$R/usr/local/bin" "$R/usr/share/xmd/apps"

cat > "$R/usr/local/bin/xmd" <<'EOF'
#!/bin/bash
# XMD — управление режимом восстановления KernelOS
case "${1:-status}" in
  status)
    MODE="$(cat /proc/cmdline 2>/dev/null | tr ' ' '\n' | grep -o 'xmd=[a-z]*' | head -1)"
    if [ -n "$MODE" ]; then
      echo "XMD: активен режим recovery (${MODE#xmd=}); корень — XMD ROOT (только чтение)"
    else
      echo "XMD: обычный режим; recovery: F9/Shift в splash BBTK или 'xmd recovery'"
    fi ;;
  recovery|reboot-recovery)
    echo "XMD: перезагрузка в recovery..."
    /usr/local/bin/xmd-reboot || { echo "не удалось поставить флаг на ESP"; exit 1; }
    systemctl --force reboot ;;
  shell) echo "используйте: xmd recovery (или F9/Shift в splash BBTK)" ;;
  help|*) echo "XMD: команды — status | recovery | help" ;;
esac
EOF

cat > "$R/usr/local/bin/xmd-reboot" <<'EOF'
#!/bin/bash
# Ставит одноразовый флаг \boot\xmd.flag на ESP
found=0
for dev in $(lsblk -rno NAME,FSTYPE 2>/dev/null | awk '$2=="vfat"{print "/dev/"$1}'); do
  m=$(mktemp -d)
  if mount -o rw "$dev" "$m" 2>/dev/null; then
    if [ -e "$m/efi/boot/bootx64.efi" ] || [ -e "$m/boot/vmlinuz" ]; then
      echo recovery > "$m/boot/xmd.flag" 2>/dev/null
      umount "$m"; found=1
      echo "флаг XMD установлен на $dev"
      break
    fi
    umount "$m"
  fi
  rmdir "$m" 2>/dev/null
done
[ "$found" = "1" ] || { echo "ESP не найден"; exit 1; }
EOF

cat > "$R/usr/local/bin/xmd-fsnew" <<'EOF'
#!/bin/bash
# xmd-fsnew dir|file — создать папку или файл на рабочем столе (JWM: правая кнопка)
D="$HOME/Desktop"; mkdir -p "$D"
case "$1" in
  dir)  base="Новая папка"; ext="";     act="mkdir" ;;
  file) base="Новый файл";  ext=".txt"; act="touch" ;;
  *) echo "использование: xmd-fsnew dir|file"; exit 1 ;;
esac
p="$D/$base$ext"; n=1
while [ -e "$p" ]; do p="$D/$base ($n)$ext"; n=$((n+1)); done
$act "$p"
EOF

cat > "$R/usr/lib/xmd/xmd-guard" <<'EOF'
#!/bin/bash
# XMD guard: следит за стартом X; при отказе или xmd=panic рисует свой KERNEL PANIC
if grep -qs 'xmd=panic' /proc/cmdline; then
  sleep 2
  pkill -f xmd-fbsplash 2>/dev/null
  exec /usr/bin/xmd-fbpanic --reason "Демонстрационный режим (xmd=panic). Собственный экран критической ошибки KernelOS: красный фон, синее окно, тень, обводка." --timeout 180
fi
i=0
while [ $i -lt 240 ]; do
  [ -e /run/xmd/splash.stop ] && exit 0
  sleep 1; i=$((i+1))
done
pkill -f xmd-fbsplash 2>/dev/null
exec /usr/bin/xmd-fbpanic --reason "Не удалось запустить графическую сессию X11 (JWM + tint2). Нажмите R для перезагрузки или O для выключения." --timeout 60
EOF

chmod 755 "$R/usr/local/bin/xmd" "$R/usr/local/bin/xmd-reboot" \
          "$R/usr/local/bin/xmd-fsnew" "$R/usr/lib/xmd/xmd-guard"
echo "XMD CLI восстановлен"
