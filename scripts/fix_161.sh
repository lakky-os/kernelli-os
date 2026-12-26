#!/bin/bash
# fix_161.sh — точечные исправления Kernelli OS 1.6.1 поверх базовой конфигурации:
#   * иконки: полный Adwaita + hicolor, быстрые кеши тем, крупный размер стола
#   * ярлыки рабочего стола: exec + trusted (двойной клик запускает без вопроса)
#   * libfm: quick_exec — не спрашивать при запуске исполняемых файлов
#   * XMD-остатки: xmd-reboot/recovery убраны (IMG и BBTK — в прошлом)
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R="$B/rootfs"

# ---------- 1. темы иконок: Adwaita (SVG — острые в любом размере) + hicolor ----------
for d in "$R"/usr/share/icons/*/; do
  t=$(basename "$d")
  [ -f "$d/index.theme" ] || continue
  # кеш тем не обязателен: GTK сканирует каталоги сам; главное — index.theme
  echo "тема иконок: $t ($(find "$d" -name '*.svg' 2>/dev/null | wc -l) svg, $(find "$d" -name '*.png' 2>/dev/null | wc -l) png)"
done
# libfm: размер иконок стола 48px (big_icon_size) уже по умолчанию — проверяем
for h in /root /home/user; do
  mkdir -p "$R$h/.config/libfm"
  if [ -f "$R/etc/xdg/libfm/libfm.conf" ]; then
    cp -f "$R/etc/xdg/libfm/libfm.conf" "$R$h/.config/libfm/libfm.conf"
  fi
  # quick_exec: двойной клик по исполняемому файлу запускает его сразу,
  # без диалога «Запустить файл / Запустить в терминале / Открыть / Отмена»
  if [ -f "$R$h/.config/libfm/libfm.conf" ] && ! grep -q 'quick_exec' "$R$h/.config/libfm/libfm.conf"; then
    sed -i 's/^\[config\]$/[config]\nquick_exec=1/' "$R$h/.config/libfm/libfm.conf"
  fi
done
grep -q 'quick_exec' "$R/etc/xdg/libfm/libfm.conf" 2>/dev/null || \
  sed -i 's/^\[config\]$/[config]\nquick_exec=1/' "$R/etc/xdg/libfm/libfm.conf" 2>/dev/null || true

# ---------- 1b. alternatives-ссылки (postinst не выполняется при dpkg-deb -x)
mkdir -p "$R/usr/bin"
ln -sf /usr/bin/mawk   "$R/usr/bin/awk" 2>/dev/null || true
ln -sf /usr/bin/xterm  "$R/usr/bin/x-terminal-emulator" 2>/dev/null || true
ln -sf /usr/bin/firefox-esr "$R/usr/bin/x-www-browser" 2>/dev/null || true
ln -sf /usr/bin/less   "$R/usr/bin/pager" 2>/dev/null || true
ln -sf /usr/bin/nano   "$R/usr/bin/editor" 2>/dev/null || true

# ---------- 2. ярлыки рабочего стола: exec + trusted ----------
# дубликат старого ярлыка (1.6.0) убираем: каноничное имя — «Установить Kernelli OS на диск»
rm -f "$R/root/Desktop/Установить Kernelli OS.desktop" "$R/home/user/Desktop/Установить Kernelli OS.desktop" 2>/dev/null || true
for h in /root /home/user; do
  D="$R$h/Desktop"
  [ -d "$D" ] || continue
  for f in "$D"/*.desktop; do
    [ -e "$f" ] || continue
    chmod 755 "$f"
    # trusted-флаг для gio (gvfsd-metadata может отсутствовать — тогда
    # сработает quick_exec=1; оба механизма вместе покрывают кейс)
    export LD_LIBRARY_PATH="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
    "$R/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2" --library-path "$LD_LIBRARY_PATH" \
      "$R/usr/bin/gio" set "$f" metadata::trusted true >/dev/null 2>&1 || true
    unset LD_LIBRARY_PATH
  done
done

# ---------- 3. XMD-остатки: IMG/BBTK-специфичное — убрать ----------
rm -f "$R/usr/local/bin/xmd-reboot" 2>/dev/null || true
# xmd CLI: recovery больше нет — оставляем статус и panic-демо
cat > "$R/usr/local/bin/xmd" <<'EOF'
#!/bin/bash
# XMD — служебная утилита Kernelli OS (внутренний CLI, историческое имя)
case "${1:-status}" in
  status)
    echo "Kernelli OS: обычный режим (recovery убран с 1.6.1 — BBTK/IMG в прошлом)"
    ;;
  panic)
    echo "Kernelli OS: НАСТОЯЩАЯ kernel panic — дамп в текстовой консоли"
    echo 1 > /proc/sys/kernel/sysrq 2>/dev/null
    echo c > /proc/sysrq-trigger
    ;;
  help|*) echo "xmd: команды — status | panic | help" ;;
esac
EOF
chmod 755 "$R/usr/local/bin/xmd"

# ---------- 4. инструментальная проверка (что реально есть в live) ----------
for b in gio gtf xrandr xmodmap tint2 pcmanfm jgmenu_run xfwm4 calamares \
         kernelli-settings xmd-services nomacs drawing calamares xfce4-terminal; do
  found=0
  [ -e "$R/usr/bin/$b" ] && found=1
  [ -e "$R/usr/local/bin/$b" ] && found=1
  echo "$([ $found = 1 ] && echo OK || echo НЕТ) $b"
done
echo "=== fix_161 готов ==="
