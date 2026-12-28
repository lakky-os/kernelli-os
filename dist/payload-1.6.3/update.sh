#!/bin/bash
# ============================================================
# update.sh для пакета 1.6.3 — post-apply скрипт kos-updater.
# $1 = старая версия.
# 1.6.3 = ТЕСТОВОЕ обновление: добавляет приложение kos-hello
# + исправляет меню (статичное русское CSV) и панель tint2
# (tint2 17 читает ~/.config/tint2/tint2rc — кладём наш конфиг
#  в домашние каталоги всех пользователей).
# ============================================================
set -e

echo "$(date '+%F %T') KernelOS обновлён: $1 -> $(cat /etc/kernelli/version 2>/dev/null)" \
  >> /var/log/kernelli-updates.log

# 1. пункты меню: добавить «Тест обновлений KernelOS» в корень меню,
#    если его там ещё нет
if [ -f /etc/jgmenu/menu.csv ] && ! grep -q "kos-hello" /etc/jgmenu/menu.csv; then
  sed -i 's/^Установить Kernelli OS,.*$/Тест обновлений KernelOS,kos-hello,\/usr\/share\/pixmaps\/kernelos-logo.png\n&/' \
    /etc/jgmenu/menu.csv 2>/dev/null || true
fi

# 2. конфиг панели tint2: в домашние каталоги (tint2 17 читает
#    ~/.config/tint2/tint2rc вместо /etc/xdg)
for u in /home/*; do
  [ -d "$u" ] || continue
  mkdir -p "$u/.config/tint2"
  cp -f /etc/xdg/tint2/tint2rc "$u/.config/tint2/tint2rc" 2>/dev/null || true
  chown "$(stat -c %u:%g "$u")" "$u/.config/tint2/tint2rc" 2>/dev/null || true
done

# 3. кэш десктоп-файлов
update-desktop-database /usr/share/applications 2>/dev/null || true

# 4. перезапустить панель, чтобы применились исправления tint2
if command -v tint2 >/dev/null 2>&1; then
  pkill -x tint2 2>/dev/null || true
  sleep 1
  # перезапуск в сессии пользователя (если есть X)
  for u in /home/*; do
    u_name=$(basename "$u")
    SU_X=$(ls /tmp/.X11-unix/ 2>/dev/null | head -1 | sed 's/^X/:/')
    if [ -n "$SU_X" ]; then
      sudo -u "$u_name" env DISPLAY="$SU_X" \
        XAUTHORITY="/home/$u_name/.Xauthority" \
        nohup tint2 >/dev/null 2>&1 &
    fi
  done
fi

exit 0
