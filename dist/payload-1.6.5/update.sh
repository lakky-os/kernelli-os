#!/bin/bash
# ============================================================
# update.sh для пакета 1.6.5 — post-apply скрипт kos-updater.
# $1 = старая версия.
# 1.6.5 = «как было в 1.6.1»: восстановлены zstd (обновления снова
# работают), блокнот, приложение настроек, иконки в меню
# (icon_theme=gnome), все старые обои + переключатель.
# ============================================================
set -e

# 0. версия и маркер
printf '1.6.5\n' > /etc/kernelli/version
mkdir -p /usr/share/kernelli
printf '%s\n' "1.6.5 ($(date '+%F %H:%M'))" > /usr/share/kernelli/last-update

echo "$(date '+%F %T') KernelOS обновлён: $1 -> $(cat /etc/kernelli/version 2>/dev/null)" \
  >> /var/log/kernelli-updates.log

# 1. конфиг обоев для всех пользователей (wallpaper=waves.png,
#    как в 1.6.1) и в skel для новых пользователей
WALL_CONF='[config]
[volume]
[desktop]
show_wallpaper=1
wallpaper=/usr/share/backgrounds/waves.png
wallpaper_mode=stretch
show_wm_menu=0
[ui]'
for d in /home/*/.config/pcmanfm/default /root/.config/pcmanfm/default /etc/skel/.config/pcmanfm/default; do
  mkdir -p "$d"
  printf '%s\n' "$WALL_CONF" > "$d/pcmanfm.conf"
done
for u in /home/*; do
  [ -d "$u" ] || continue
  chown -R "$(stat -c %u:%g "$u")" "$u/.config/pcmanfm" 2>/dev/null || true
done

# 2. конфиг панели tint2 — в домашние каталоги (tint2 17 читает
#    ~/.config/tint2/tint2rc)
for u in /home/*; do
  [ -d "$u" ] || continue
  mkdir -p "$u/.config/tint2"
  cp -f /etc/xdg/tint2/tint2rc "$u/.config/tint2/tint2rc" 2>/dev/null || true
  chown "$(stat -c %u:%g "$u")" "$u/.config/tint2/tint2rc" 2>/dev/null || true
done

# 3. кэш десктоп-файлов
update-desktop-database /usr/share/applications 2>/dev/null || true

# 4. перезапустить панель
if command -v tint2 >/dev/null 2>&1; then
  pkill -x tint2 2>/dev/null || true
  sleep 1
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
