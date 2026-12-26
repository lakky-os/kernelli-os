#!/bin/bash
# install_xmd_config.sh v3 — Kernelli OS: Openbox + tint2 + jgmenu, СВЕТЛАЯ (белая) тема,
# обычный шрифт TTF с кириллицей (DejaVu), реальные GNU-иконки (gnome-icon-theme),
# курсор Adwaita, pcmanfm-стол, текстовая kernel panic, никакой графики в консоли.
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R=$B/rootfs
S="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

# ---------- 1. пользователь и sudo ----------
grep -qs "^user:" "$R/etc/passwd" || echo "user:x:1000:1000:Kernelli OS User:/home/user:/bin/bash" >> "$R/etc/passwd"
grep -qs "^user:" "$R/etc/group"  || echo "user:x:1000:" >> "$R/etc/group"
# системные пользователи служб (postinst пакетов не выполняется при dpkg-deb -x):
grep -qs '^messagebus:' "$R/etc/passwd" || {
  echo 'messagebus:x:100:100::/nonexistent:/usr/sbin/nologin' >> "$R/etc/passwd"
  grep -qs '^messagebus:' "$R/etc/group" || echo 'messagebus:x:100:' >> "$R/etc/group"
}
grep -qs '^polkitd:' "$R/etc/passwd" || {
  echo 'polkitd:x:101:101::/run/polkitd:/usr/sbin/nologin' >> "$R/etc/passwd"
  grep -qs '^polkitd:' "$R/etc/group" || echo 'polkitd:x:101:' >> "$R/etc/group"
}
# PulseAudio в системном режиме: пользователь pulse + группа pulse-access
grep -qs '^pulse:' "$R/etc/passwd" || {
  echo 'pulse:x:102:102::/var/lib/pulse:/usr/sbin/nologin' >> "$R/etc/passwd"
  grep -qs '^pulse:' "$R/etc/group" || echo 'pulse:x:102:' >> "$R/etc/group"
}
grep -qs '^pulse-access:' "$R/etc/group" || echo 'pulse-access:x:103:' >> "$R/etc/group"
# ВАЖНО: pulse ДОЛЖЕН состоять в audio — иначе системный PulseAudio не откроет
# /dev/snd (они root:audio 0660) и появится только null-sink: звук «воспроизводится»,
# но не слышен (баг 1.4/1.4.1: sed ниже срабатывал только на пустой список).
# Заменяем список участников целиком — работает и для пустого, и для непустого.
sed -i -E 's/^(audio:[^:]*:[^:]*):.*/\1:root,user,pulse/' "$R/etc/group"
sed -i -E 's/^(pulse-access:[^:]*:[^:]*):.*/\1:root,user,pulse/' "$R/etc/group"
mkdir -p "$R/run/polkitd" "$R/var/lib/polkit-1"
mkdir -p "$R/etc/sudoers.d"
rm -f "$R/etc/sudoers.d/90-xmd"
echo "user ALL=(ALL) NOPASSWD: ALL" > "$R/etc/sudoers.d/90-xmd"
chmod 440 "$R/etc/sudoers.d/90-xmd"
mkdir -p "$R/home/user/Desktop" "$R/home/user/.config" "$R/home/user/.local/share/xorg" \
         "$R/root/.config" "$R/root/.local/share/xorg" "$R/root/Desktop"
chown -R 1000:1000 "$R/home/user" 2>/dev/null || true

# образцы на рабочем столе (pcmanfm --desktop показывает иконки ~/Desktop)
printf 'Привет, Kernelli OS!\nПравый клик на рабочем столе — создать папку/файл.\n' > "$R/root/Desktop/Привет.txt"
mkdir -p "$R/root/Desktop/Мои файлы"

# ---------- 2. бинарники XMD ----------
mkdir -p "$R/usr/bin" "$R/usr/local/bin" "$R/usr/lib/xmd" "$R/usr/share/pixmaps"
[ -f "$R/usr/bin/xmd-services" ] || { echo "!! xmd-services не собран"; exit 1; }
# иконка панели пользователя — левый край tint2
cp -f "$KERNELLI_UPLOAD"/icon_tint2.png "$R/usr/share/pixmaps/icon_tint2.png"

# ---------- 3. xmd CLI ----------
cat > "$R/usr/local/bin/xmd" <<'EOF'
#!/bin/bash
# XMD — управление режимом восстановления Kernelli OS
case "${1:-status}" in
  status)
    MODE="$(cat /proc/cmdline 2>/dev/null | tr ' ' '\n' | grep -o 'xmd=[a-z]*' | head -1)"
    if [ -n "$MODE" ]; then
      echo "XMD: активен режим recovery (${MODE#xmd=}); корень — XMD ROOT (только чтение)"
    else
      echo "XMD: обычный режим; recovery: пункт «XMD Recovery» в меню GRUB, команда: xmd recovery"
    fi ;;
  recovery|reboot-recovery)
    echo "XMD: перезагрузка в recovery..."
    /usr/local/bin/xmd-reboot || { echo "не удалось поставить флаг на ESP"; exit 1; }
    systemctl --force reboot ;;
  panic)
    echo "Kernelli OS: вызываю НАСТОЯЩУЮ kernel panic — дамп будет в текстовой консоли (не в графике)"
    echo 1 > /proc/sys/kernel/sysrq 2>/dev/null
    echo c > /proc/sysrq-trigger
    ;;
  shell) echo "используйте: xmd recovery (или пункт меню GRUB)" ;;
  help|*) echo "XMD: команды — status | recovery | panic | help" ;;
esac
EOF
chmod 755 "$R/usr/local/bin/xmd"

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
chmod 755 "$R/usr/local/bin/xmd-reboot"

cat > "$R/usr/local/bin/xmd-fsnew" <<'EOF'
#!/bin/bash
# xmd-fsnew dir|file — создать папку или файл на рабочем столе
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
chmod 755 "$R/usr/local/bin/xmd-fsnew"

# ---------- 4. xmd-menu: кнопка панели -> jgmenu ----------
cat > "$R/usr/local/bin/xmd-menu" <<'EOF'
#!/bin/bash
# Меню приложений Kernelli OS (jgmenu): реальные GNU-иконки, подразделы
D="$HOME/.config/jgmenu"
mkdir -p "$D"
cp -f /etc/jgmenu/jgmenurc "$D/jgmenurc" 2>/dev/null || true
exec jgmenu_run "$@" >/tmp/jgmenu.log 2>&1
EOF
chmod 755 "$R/usr/local/bin/xmd-menu"

# ---------- 5. jgmenu: белый стиль + CSV с подразделами (иконки Adwaita) ----------
mkdir -p "$R/etc/jgmenu"
cat > "$R/etc/jgmenu/jgmenurc" <<'EOF'
# Kernelli OS — меню jgmenu (клик по иконке слева на панели tint2).
# Светлое меню на фоне тёмной панели; иконки — Adwaita.
position_mode      = fixed
menu_margin_x      = 6
menu_margin_y      = 42
menu_halign        = left
menu_valign        = bottom
menu_width         = 340
menu_height_min    = 180
menu_height_max    = 560
menu_padding_top   = 6
menu_padding_right = 4
menu_padding_bottom= 6
menu_padding_left  = 4
item_height        = 30
item_padding       = 6
item_radius        = 2
item_border        = 0
item_font          = DejaVu Sans 11
font               = DejaVu Sans 11
icon_size          = 24
icon_theme         = gnome
csv_cmd            = cat /etc/jgmenu/xmd.csv
sep_font           = DejaVu Sans 10
sep_markup         = <b>%s</b>
sep_halign         = left
color_menu_bg      = #ffffff 100
color_menu_border  = #b4b4b4
color_norm_fg      = #000000
color_sel_bg       = #e8e8e8 100
color_sel_fg       = #000000
color_sel_border   = #e8e8e8
color_sep_fg       = #8a8a8a
color_scrollbar_fg = #c8c8c8
EOF

cat > "$R/etc/jgmenu/xmd.csv" <<'EOF'
Системные,^checkout(sys),applications-system
Пользовательские,^checkout(user),folder
Интернет,^checkout(net),web-browser
Мультимедиа,^checkout(media),applications-multimedia
^sep()
Перезагрузка,sudo systemctl reboot,system-shutdown
Выключение,sudo systemctl poweroff,system-shutdown
^tag(sys)
Настройки Kernelli OS,kernelli-settings,preferences-system
Службы системы,xmd-services,applications-system
Настройки рабочего стола,pcmanfm --desktop-pref,preferences-system
Терминал,xterm -title Терминал,utilities-terminal
Терминал XFCE,xfce4-terminal,utilities-terminal
Файловый менеджер,pcmanfm,system-file-manager
Монитор процессов,xterm -title Монитор -e htop,utilities-system-monitor
Paint (рисование),drawing,applications-graphics
Просмотр изображений,nomacs,multimedia-photo-viewer
Установить Kernelli OS,calamares,drive-harddisk
^tag(user)
Текстовый редактор (Mousepad),mousepad,accessories-text-editor
Консольный редактор,xterm -title Редактор -e nano,accessories-text-editor
Привет.txt,mousepad /home/user/Привет.txt,accessories-text-editor
^tag(net)
Firefox (браузер),firefox-esr,firefox
Surf (WebKit),firefox-esr,web-browser
NetSurf (лёгкий браузер),netsurf-gtk,/usr/share/pixmaps/netsurf.png
^tag(media)
Видеоплеер (VLC),xmd-vlc,vlc
Микшер громкости (PulseAudio),pavucontrol,multimedia-volume-control
EOF

# старые/csv-остатки в домашних каталогах не должны влиять на меню
rm -f "$R/root/.config/jgmenu/append.csv" "$R/root/.config/jgmenu/prepend.csv" \
      "$R/home/user/.config/jgmenu/append.csv" "$R/home/user/.config/jgmenu/prepend.csv"

# ---------- 6. tint2: ЦЕЛЬНАЯ ПРОЗРАЧНАЯ ЧЁРНАЯ панель внизу, белый текст часов ----------
mkdir -p "$R/etc/tint2"
cat > "$R/etc/tint2/xmd.tint2rc" <<'EOF'
# Kernelli OS 1.6 — цельная чёрная панель во всю ширину внизу, белые часы.
# Слева иконка (клик — jgmenu), задачи белым, справа трей и белые часы.
panel_items = PTSC
panel_size = 100% 34
panel_margin = 0 0
panel_padding = 2 0 4
panel_position = bottom center horizontal
panel_window_name = tint2
panel_dock = 0
panel_layer = top
# ВАЖНО: идентификаторы фонов tint2 начинаются с 1 (первый блок = bg 1)
panel_background_id = 1
taskbar_background_id = 1
disable_transparency = 1

# Background 1 — панель: цельная чёрная (ARGB-прозрачность отключена:
# без композитора с GPU она рендерится некорректно — проверено в QEMU)
# Background 2 — активная задача (светлее, для различения)
rounded = 0
border_width = 0
background_color = #000000 100
border_color = #000000 0

rounded = 0
border_width = 0
background_color = #404040 100
border_color = #404040 0

# кнопка-меню: пользовательская иконка icon_tint2.png в левом краю панели
button = new
button_icon = /usr/share/pixmaps/icon_tint2.png
button_lclick_command = xmd-menu
button_tooltip = Меню приложений
button_max_icon_size = 24
button_padding = 6 2
button_background_id = 1
button_centered = 1

taskbar_mode = single_desktop
taskbar_padding = 0 0 4
task_font = DejaVu Sans 10
task_font_color = #ffffff 100
task_active_font_color = #ffffff 100
task_background_id = 1
task_active_background_id = 2
task_maximum_size = 200

clock_font_color = #ffffff 100
time1_format = %H:%M
time1_font = DejaVu Sans 11
clock_tooltip = %A, %d %B %Y

systray_icon_size = 18
EOF

# ---------- 7. openbox: ЭТАЛОННЫЙ rc.xml из deb-пакета + патчи ----------
# ВАЖНО: раньше здесь был самодельный rc.xml с урезанной секцией <mouse>
# (только Root/Desktop/Client) — окна НЕ ДВИГАЛИСЬ и НЕ ЗАКРЫВАЛИСЬ мышью.
# Теперь берём ПОЛНЫЙ rc.xml из пакета openbox (в нём есть всё: перетаскивание
# за заголовок, кнопки Close/Iconify/Maximize, resize за рамки/углы,
# Alt+drag/Alt+resize, client-menu, Alt+Tab) и накладываем свои настройки:
# тема Clearlooks, шрифт DejaVu Sans 10, один рабочий стол, хоткеи Kernelli OS.
mkdir -p "$R/etc/xdg/openbox"
STOCK=""
if ls "$B"/debs/openbox_*.deb >/dev/null 2>&1; then
  rm -rf /tmp/obstock && mkdir -p /tmp/obstock
  dpkg-deb -x "$B"/debs/openbox_*.deb /tmp/obstock
  STOCK=/tmp/obstock/etc/xdg/openbox/rc.xml
elif [ -f /tmp/obstock-persist/etc/xdg/openbox/rc.xml ]; then
  # резерв: эталонный rc.xml, заранее распакованный (когда deb-кеш удалён)
  STOCK=/tmp/obstock-persist/etc/xdg/openbox/rc.xml
fi
[ -n "$STOCK" ] && [ -f "$STOCK" ] || { echo "!! нет эталонного rc.xml (openbox)"; exit 1; }
python3 - "$STOCK" "$R/etc/xdg/openbox/rc.xml" <<'PYEOF'
import re, sys
import xml.etree.ElementTree as ET
src, dst = sys.argv[1], sys.argv[2]
s = open(src, encoding="utf-8").read()
# тема Clearlooks
s = re.sub(r"(<theme>\s*<name>)[^<]+(</name>)", r"\g<1>Clearlooks\g<2>", s)
# шрифт DejaVu Sans 10 во всех местах (ActiveWindow, MenuHeader, ...)
s = re.sub(r'(<font place="[^"]+">\s*<name>)[^<]+(</name>\s*<size>)\d+(</size>)',
           r"\g<1>DejaVu Sans\g<2>10\g<3>", s)
# один рабочий стол
s = re.sub(r"(<desktops>\s*<number>)\d+(</number>)", r"\g<1>1\g<2>", s)
# меню — наш menu.xml
s = re.sub(r"(<menu>\s*<file>)[^<]+(</file>)", r"\g<1>/etc/xdg/openbox/menu.xml\g<2>", s)
# хоткеи Kernelli OS (не конфликтуют со стандартными)
extra = (
    '    <keybind key="A-t"><action name="Execute"><command>xterm -title Терминал</command></action></keybind>\n'
    '    <keybind key="A-f"><action name="Execute"><command>pcmanfm</command></action></keybind>\n'
    '    <keybind key="A-m"><action name="Execute"><command>xmd-menu</command></action></keybind>\n'
    '    <keybind key="A-s"><action name="Execute"><command>xmd-services</command></action></keybind>\n')
if 'key="A-m"' not in s:
    s = s.replace('</keyboard>', extra + '  </keyboard>', 1)
# контроль: секция mouse обязана содержать контексты управления окнами
# (имена контекстов Openbox 3.5+: Iconify/Maximize/Close покрывают кнопки заголовка)
need = ['name="Titlebar"', 'name="Iconify"', 'name="Maximize"', 'name="Close"',
        'name="Frame"', 'name="TRCorner BRCorner TLCorner BLCorner"']
missing = [c for c in need if c not in s]
assert not missing, f"rc.xml потерял mouse-контексты: {missing}"
ET.fromstring(s)  # XML валиден?
open(dst, "w", encoding="utf-8").write(s)
print(f"rc.xml: эталонный + патчи OK (mouse-контекстов: {s.count('<context name=')})")
PYEOF

cat > "$R/etc/xdg/openbox/menu.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu xmlns="http://openbox.org/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:schemaLocation="http://openbox.org/ file:///usr/share/openbox/menu.xsd">
  <menu id="root-menu" label="Kernelli OS">
    <item label="Создать папку"><action name="Execute"><execute>xmd-fsnew dir</execute></action></item>
    <item label="Создать файл"><action name="Execute"><execute>xmd-fsnew file</execute></action></item>
    <separator />
    <item label="Терминал"><action name="Execute"><execute>xterm -title Терминал</execute></action></item>
    <item label="Терминал XFCE"><action name="Execute"><execute>xfce4-terminal</execute></action></item>
    <item label="Файлы (PCManFM)"><action name="Execute"><execute>pcmanfm</execute></action></item>
    <item label="Firefox"><action name="Execute"><execute>firefox-esr</execute></action></item>
    <item label="Видеоплеер VLC"><action name="Execute"><execute>xmd-vlc</execute></action></item>
    <item label="Просмотр изображений"><action name="Execute"><execute>nomacs</execute></action></item>
    <item label="Paint (рисование)"><action name="Execute"><execute>drawing</execute></action></item>
    <item label="Текстовый редактор"><action name="Execute"><execute>mousepad</execute></action></item>
    <item label="Настройки Kernelli OS"><action name="Execute"><execute>kernelli-settings</execute></action></item>
    <item label="Службы системы"><action name="Execute"><execute>xmd-services</execute></action></item>
    <separator />
    <item label="Установить Kernelli OS на диск"><action name="Execute"><execute>calamares</execute></action></item>
    <separator />
    <item label="Перезагрузка"><action name="Execute"><execute>sudo systemctl reboot</execute></action></item>
    <item label="Выключение"><action name="Execute"><execute>sudo systemctl poweroff</execute></action></item>
  </menu>
</openbox_menu>
EOF

: > "$R/etc/xdg/openbox/autostart"

# копия конфигов в ~/.config/openbox (XDG_CONFIG_HOME приоритетнее /etc/xdg)
for h in /root /home/user; do
  mkdir -p "$R$h/.config/openbox"
  cp -f "$R/etc/xdg/openbox/rc.xml"    "$R$h/.config/openbox/rc.xml"
  cp -f "$R/etc/xdg/openbox/menu.xml"  "$R$h/.config/openbox/menu.xml"
  # старые следы тёмной темы убираем
  rm -f "$R$h/.config/gtk-4.0/gtk.css" "$R$h/.config/gtk-3.0/gtk.css"
  mkdir -p "$R$h/.config/gtk-3.0" "$R$h/.config/gtk-4.0" "$R$h/.config/jgmenu"
  cp -f "$R/etc/jgmenu/jgmenurc" "$R$h/.config/jgmenu/jgmenurc"
done
chown -R 1000:1000 "$R/home/user/.config" 2>/dev/null || true

# ---------- 8. GTK: системные настройки (белая тема, DejaVu, иконки gnome, курсор Adwaita) ----------
mkdir -p "$R/etc/gtk-3.0" "$R/etc/gtk-4.0"
cat > "$R/etc/gtk-3.0/settings.ini" <<'EOF'
[Settings]
gtk-theme-name = Adwaita
gtk-application-prefer-dark-theme = false
gtk-icon-theme-name = Adwaita
gtk-font-name = DejaVu Sans 10
gtk-cursor-theme-name = Adwaita
gtk-cursor-theme-size = 24
EOF
cat > "$R/etc/gtk-4.0/settings.ini" <<'EOF'
[Settings]
gtk-theme-name = Adwaita
gtk-application-prefer-dark-theme = false
gtk-icon-theme-name = Adwaita
gtk-font-name = DejaVu Sans 10
gtk-cursor-theme-name = Adwaita
gtk-cursor-theme-size = 24
EOF

# ---------- 9. .desktop файлы ----------
mkdir -p "$R/usr/share/applications"
cat > "$R/usr/share/applications/xmd-menu.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Меню Kernelli OS
Comment=Открыть меню приложений (jgmenu)
Exec=/usr/local/bin/xmd-menu
Icon=/usr/share/pixmaps/icon_tint2.png
Categories=Utility;
EOF

cat > "$R/usr/share/applications/kernelli-settings.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Настройки Kernelli OS
Comment=Обои, звук, экран, оконный менеджер, о системе
Exec=kernelli-settings
Icon=preferences-system
Terminal=false
Categories=Settings;Utility;
EOF

cat > "$R/usr/share/applications/kernelli-install.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Установить Kernelli OS
Comment=Установка системы на жёсткий диск (Calamares)
Exec=calamares
Icon=drive-harddisk
Terminal=false
Categories=System;
EOF

cat > "$R/usr/share/applications/xmd-services.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Службы системы (XMD)
Comment=Просмотр всех служб: X11, Openbox, tint2, systemd
Exec=xmd-services
Icon=applications-system
Terminal=false
Categories=System;
EOF

cat > "$R/usr/share/applications/surf.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Surf (WebKit)
Comment=Минималистичный браузер на WebKitGTK
Exec=surf
Icon=web-browser
Terminal=false
Categories=Network;WebBrowser;
EOF

# ---------- 9b. выбор WM: /etc/kernelli/wm (по умолчанию openbox) ----------
mkdir -p "$R/etc/kernelli"
printf 'openbox\n' > "$R/etc/kernelli/wm"

# xmd-session: ЦИКЛ сессии. Пока X жив, цикл читает /etc/kernelli/wm и держит
# активный WM в переднем плане. Смена WM = запись файла + убить старый WM
# (kernelli-wm-apply) — панель tint2, стол и Xorg НЕ перезапускаются.
cat > "$R/usr/local/bin/xmd-session" <<'EOF'
#!/bin/sh
# Сессия Kernelli OS: WM в переднем плане, переключение «на живую».
while :; do
  WM=$(cat /etc/kernelli/wm 2>/dev/null | head -1)
  case "$WM" in
    xfwm4)
      if command -v xfwm4 >/dev/null 2>&1; then
        xfwm4 --sm-client-disable >/dev/null 2>&1 || true
      else
        openbox
      fi
      ;;
    ""|openbox)
      openbox
      ;;
    *)
      if command -v "$WM" >/dev/null 2>&1; then
        "$WM"
      else
        openbox
      fi
      ;;
  esac
  sleep 0.5
done
EOF
chmod 755 "$R/usr/local/bin/xmd-session"

# kernelli-wm-apply: применить смену WM, не трогая панель/стол/Xorg
cat > "$R/usr/local/bin/kernelli-wm-apply" <<'EOF'
#!/bin/sh
# Убивает активный WM; цикл xmd-session перечитывает /etc/kernelli/wm
# и запускает новый. tint2/pcmanfm/nm-applet продолжают работать.
wm=$(cat /etc/kernelli/wm 2>/dev/null | head -1)
echo "kernelli-wm-apply: переключаю на ${wm:-openbox}"
pgrep -x xfwm4 >/dev/null 2>&1 && pkill -x xfwm4 2>/dev/null
pgrep -x openbox >/dev/null 2>&1 && openbox --exit >/dev/null 2>&1
pgrep -x icewm  >/dev/null 2>&1 && pkill -x icewm 2>/dev/null
pgrep -x marco  >/dev/null 2>&1 && pkill -x marco 2>/dev/null
pgrep -x fluxbox >/dev/null 2>&1 && pkill -x fluxbox 2>/dev/null
exit 0
EOF
chmod 755 "$R/usr/local/bin/kernelli-wm-apply"

# kernelli-screen-init: автоподгонка + добавление популярных режимов экрана
# (cvt + xrandr --newmode/--addmode), чтобы в настройках был выбор, а не один режим.
cat > "$R/usr/local/bin/kernelli-screen-init" <<'EOF'
#!/bin/sh
# Автоподгонка под экран + полный список разрешений.
xrandr --auto >/dev/null 2>&1 || true
for OUT in $(xrandr --current 2>/dev/null | awk '/ connected/{print $1}'); do
  for RES in 800x600 1024x768 1152x864 1280x720 1280x800 1366x768 1440x900 1600x900 1680x1050 1920x1080; do
    xrandr --current 2>/dev/null | grep -qE "^   $RES( |$)" && continue
    MODELINE=$(gtf ${RES%x*} ${RES#*x} 60 2>/dev/null | awk '/Modeline/{sub(/^[[:space:]]*Modeline /,""); print; exit}')
    [ -n "$MODELINE" ] || continue
    NAME=$(echo "$MODELINE" | awk '{print $1}' | tr -d '"')
    xrandr --newmode $MODELINE >/dev/null 2>&1 || continue
    xrandr --addmode "$OUT" "$NAME" >/dev/null 2>&1 || true
  done
done
exit 0
EOF
chmod 755 "$R/usr/local/bin/kernelli-screen-init"

# xmd-startwm оставлен как точка входа (используется .xinitrc): сессия-цикл
cat > "$R/usr/local/bin/xmd-startwm" <<'EOF'
#!/bin/sh
# Точка входа сессии: бесконечный цикл xmd-session (смена WM без перезапуска X).
exec /usr/local/bin/xmd-session
EOF
chmod 755 "$R/usr/local/bin/xmd-startwm"

# ---------- 9c. mimeapps: изображения — nomacs (все форматы), папки — pcmanfm ----------
for h in /root /home/user; do
  mkdir -p "$R$h/.config"
  cat > "$R$h/.config/mimeapps.list" <<'EOF'
[Default Applications]
inode/directory=pcmanfm.desktop
text/plain=mousepad.desktop
image/bmp=nomacs.desktop
image/gif=nomacs.desktop
image/jpeg=nomacs.desktop
image/jpg=nomacs.desktop
image/png=nomacs.desktop
image/svg+xml=nomacs.desktop
image/tiff=nomacs.desktop
image/webp=nomacs.desktop
image/x-ico=nomacs.desktop
image/x-portable-pixmap=nomacs.desktop
image/x-xpixmap=nomacs.desktop
image/x-tga=nomacs.desktop
image/x-cmu-raster=nomacs.desktop
image/vnd.microsoft.icon=nomacs.desktop

[Added Associations]
image/png=nomacs.desktop;eog.desktop;
image/jpeg=nomacs.desktop;
image/gif=nomacs.desktop;
image/tiff=nomacs.desktop;
image/webp=nomacs.desktop;
image/bmp=nomacs.desktop;
image/svg+xml=nomacs.desktop;
EOF
done
chown -R 1000:1000 "$R/home/user/.config" 2>/dev/null || true

# ---------- 9d. apt: полный доступ к репозиториям Debian из live-сессии ----------
mkdir -p "$R/etc/apt"
cat > "$R/etc/apt/sources.list" <<'EOF'
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
EOF
# apt-пакеты должны ставиться без запросов (live-сессия)
mkdir -p "$R/etc/apt/apt.conf.d"
cat > "$R/etc/apt/apt.conf.d/90kernelli" <<'EOF'
APT::Install-Recommends "false";
Acquire::Languages "none";
EOF
# каталог для списков пакетов (в overlay поверх squashfs)
mkdir -p "$R/var/lib/apt/lists" "$R/var/cache/apt/archives"

# ---------- 9e. обои Kernelli (7 картинок из репозитория) для настроек ----------
mkdir -p "$R/usr/share/kernelli/wallpapers"
W="$KERNELLI_WALLPAPERS"
for w in "$W"/*.png; do
  [ -e "$w" ] && cp -f "$w" "$R/usr/share/kernelli/wallpapers/"
done
ls "$R/usr/share/kernelli/wallpapers" 2>/dev/null | wc -l

# ---------- 9f. ярлыки на рабочем столе (root + user) ----------
for h in /root /home/user; do
  mkdir -p "$R$h/Desktop"
  cp -f "$R/usr/share/applications/kernelli-settings.desktop" "$R$h/Desktop/Настройки.desktop"
  cp -f "$R/usr/share/applications/kernelli-install.desktop"  "$R$h/Desktop/Установить Kernelli OS на диск.desktop"
done
chown -R 1000:1000 "$R/home/user/Desktop" 2>/dev/null || true

# ---------- 10. реестр .xapp (своё расширение приложений Kernelli OS) ----------
mkdir -p "$R/usr/share/xmd/apps"
cat > "$R/usr/share/xmd/apps/services.xapp" <<'EOF'
[XMD-App]
Name=Службы системы
Comment=Просмотр служб systemd, X11 и XMD
Exec=/usr/bin/xmd-services
Icon=applications-system
Category=System;
Version=1.0
Type=xmd-app
EOF

cat > "$R/usr/share/xmd/apps/files.xapp" <<'EOF'
[XMD-App]
Name=Файловый менеджер
Comment=PCManFM — файлы, папки, рабочий стол
Exec=pcmanfm
Icon=system-file-manager
Category=Utility;
Version=1.0
Type=xmd-app
EOF

cat > "$R/usr/share/xmd/apps/terminal.xapp" <<'EOF'
[XMD-App]
Name=Терминал
Comment=xterm — терминал X11 (русский язык, шрифт DejaVu Sans Mono)
Exec=xterm
Icon=utilities-terminal
Category=Terminal;
Version=1.0
Type=xmd-app
EOF

# ---------- 11. сессия root: белый стол, pcmanfm --desktop, tint2, openbox ----------
# Общая подготовка X-сессии (root и user) — вынесена в kernelli-session-prep:
cat > "$R/usr/local/bin/kernelli-session-prep" <<'EOF'
#!/bin/sh
# Подготовка X-сессии Kernelli OS: локаль, раскладка, экран, звук, D-Bus,
# одиночные экземпляры панели/стола/апплета (без дублей tint2) и доверие ярлыкам.
export LANG=ru_RU.UTF-8
[ -f "$HOME/.Xresources" ] && xrdb -merge "$HOME/.Xresources" 2>/dev/null
export XCURSOR_THEME=Adwaita
export XCURSOR_SIZE=24
hsetroot -solid "#101018"
xsetroot -cursor_name left_ptr
xset m 1 1
# русский язык в X11: us/ru переключение Alt+Shift
setxkbmap -layout us,ru -option grp:alt_shift_toggle,grp_led:scroll 2>/dev/null
# автоподгонка под экран + полный список разрешений (cvt/xrandr)
/usr/local/bin/kernelli-screen-init >/dev/null 2>&1 || true
# звук: миксеры ALSA в рабочее состояние (PulseAudio уже запущен службой
# xmd-audio.service при загрузке — сокет /var/run/pulse/native)
/usr/sbin/alsactl init 0 >/dev/null 2>&1 || true
amixer sset Master 100% unmute >/dev/null 2>&1 || true
amixer sset PCM 100% unmute >/dev/null 2>&1 || true
# XDG runtime-каталог (logind замаскирован — создаём сами) + сессионный D-Bus
export XDG_RUNTIME_DIR=/run/user/$(id -u)
mkdir -p "$XDG_RUNTIME_DIR" 2>/dev/null; chmod 700 "$XDG_RUNTIME_DIR" 2>/dev/null
eval "$(dbus-launch --sh-syntax --exit-with-session 2>/dev/null)" >/dev/null 2>&1 || true
# ОДИНОЧНЫЕ экземпляры панели и стола: старые убиваем до запуска новых —
# иначе после перезапуска X появляются ДВЕ панели tint2 (баг 1.6.0)
pkill -f 'tint2 -c /etc/tint2' >/dev/null 2>&1 || true
pkill -f 'pcmanfm --desktop' >/dev/null 2>&1 || true
pkill -x nm-applet >/dev/null 2>&1 || true
sleep 0.3
# Доверие ярлыкам рабочего стола: двойной клик запускает приложение сразу,
# без диалога «Запустить файл…» (metadata::trusted, как требует pcmanfm)
for f in "$HOME"/Desktop/*.desktop; do
  [ -e "$f" ] || continue
  chmod +x "$f" 2>/dev/null || true
  gio set "$f" metadata::trusted true >/dev/null 2>&1 || true
done
true
EOF
chmod 755 "$R/usr/local/bin/kernelli-session-prep"

cat > "$R/root/.xinitrc" <<'EOF'
#!/bin/sh
# ВАЖНО: именно source (точка) — чтобы export LANG/DBUS попали в сессию
export LANG=ru_RU.UTF-8
. /usr/local/bin/kernelli-session-prep
echo OPENBOX-STARTED > /dev/console 2>/dev/null || true
# апплет NetworkManager в трее панели (сеть/Wi-Fi, manage — щелчком по значку)
( sleep 3; nm-applet >/tmp/nm-applet.log 2>&1 ) &
# рабочий стол pcmanfm: обои, иконки ~/Desktop, правый клик — меню стола
pcmanfm --desktop --profile default >/tmp/pcmanfm.log 2>&1 &
# панель tint2 внизу (клик по иконке слева — jgmenu)
tint2 -c /etc/tint2/xmd.tint2rc >/tmp/tint2.log 2>&1 &
# тестовые режимы: testapps=1 — службы; testmenu=1 — открыть меню
if grep -qs 'testapps=1' /proc/cmdline; then ( sleep 4; /usr/bin/xmd-services >/tmp/xmd-services.log 2>&1; echo "exit=$?" >>/tmp/xmd-services.log ) & fi
if grep -qs 'testmenu=1' /proc/cmdline; then ( sleep 5; xmd-menu ) >/dev/null 2>&1 & fi
if grep -qs 'testdiag=1' /proc/cmdline; then ( sleep 14; echo "--- tint2.log:"; cat /tmp/tint2.log 2>&1; echo "--- pcmanfm.log:"; cat /tmp/pcmanfm.log 2>&1; echo "--- jgmenu.log:"; cat /tmp/jgmenu.log 2>&1; echo "--- процессы:"; ps ax | grep -v grep | grep -E "tint2|pcmanfm|openbox|Xorg|jgmenu"; echo "--- окна:"; DISPLAY=:0 xwininfo -root -tree 2>&1 | head -16 ) >/dev/console 2>&1 & fi
# brandcheck: идентичность ОС + активный WM (для автотеста QEMU)
if grep -qs 'brandcheck=1' /proc/cmdline; then ( sleep 12; echo "=== BRANDCHECK ==="; grep -E '^(NAME|PRETTY_NAME|ID)=' /usr/lib/os-release; echo "hostname: $(hostname)"; echo "lsb: $(cat /etc/lsb-release 2>/dev/null | grep DISTRIB_ID)"; WID=$(xprop -root _NET_SUPPORTING_WM_CHECK 2>/dev/null | grep -oE '0x[0-9a-f]+' | head -1); echo "WM: $(xprop -id $WID _NET_WM_NAME 2>/dev/null)"; echo "=== END BRANDCHECK ===" ) >/dev/console 2>&1 & fi
# диагностика звука/сети/приложений: testmedia=1 (пункт GRUB «Диагностика»)
if grep -qs 'testmedia=1' /proc/cmdline; then ( sleep 16; /usr/local/bin/xmd-media-diag ) >/dev/console 2>&1 & fi
# diag1: диагностика запуска приложений (для автотеста 1.6.1)
if grep -qs 'diag1=1' /proc/cmdline; then ( sleep 12; echo "=== DIAG1 ==="; ps ax | grep -E "openbox|xfwm|tint2|pcmanfm" | grep -v grep; echo "--- Desktop:"; ls -la /root/Desktop/ 2>&1; echo "--- gio:"; gio info /root/Desktop/Настройки.desktop 2>&1 | grep -iE "trusted|executable|content_type" | head -4; echo "--- launch:"; DISPLAY=:0 timeout 8 /usr/bin/kernelli-settings 2>&1 | tail -6; echo "LAUNCH-EXIT=$?"; echo "--- pcmanfm.log:"; tail -4 /tmp/pcmanfm.log 2>&1; echo "=== END DIAG1 ===" ) >/dev/console 2>&1 & fi
# wmcheck: список режимов xrandr + число панелей tint2 (для автотеста 1.6.1)
if grep -qs 'wmcheck=1' /proc/cmdline; then ( sleep 10; echo "=== WMCHECK ==="; WID=$(xprop -root _NET_SUPPORTING_WM_CHECK 2>/dev/null | grep -oE '0x[0-9a-f]+' | head -1); echo "WM: $(xprop -id $WID _NET_WM_NAME 2>/dev/null)"; echo "tint2 count: $(pgrep -cx tint2 2>/dev/null)"; echo "pcmanfm count: $(pgrep -cx pcmanfm 2>/dev/null)"; echo "--- modes:"; xrandr --current 2>/dev/null | sed -n '1,12p'; echo "=== END WMCHECK ===" ) >/dev/console 2>&1 & fi
exec /usr/local/bin/xmd-startwm
EOF
chmod 755 "$R/root/.xinitrc"

cat > "$R/home/user/.xinitrc" <<'EOF'
#!/bin/sh
export LANG=ru_RU.UTF-8
. /usr/local/bin/kernelli-session-prep
( sleep 3; nm-applet >/tmp/nm-applet.log 2>&1 ) &
pcmanfm --desktop --profile default >/tmp/pcmanfm.log 2>&1 &
tint2 -c /etc/tint2/xmd.tint2rc >/tmp/tint2.log 2>&1 &
if grep -qs 'testapps=1' /proc/cmdline; then ( sleep 4; /usr/bin/xmd-services >/tmp/xmd-services.log 2>&1 ) & fi
if grep -qs 'testmenu=1' /proc/cmdline; then ( sleep 5; xmd-menu ) >/dev/null 2>&1 & fi
exec /usr/local/bin/xmd-startwm
EOF
chmod 755 "$R/home/user/.xinitrc"
chown 1000:1000 "$R/home/user/.xinitrc" 2>/dev/null || true

# .Xresources: xterm — белый фон, обычный чёрный текст, DejaVu Sans Mono (TTF, кириллица)
# ВАЖНО: без xterm*title — xrdb экранирует кириллицу, заголовок задаётся в командах
# запуска (xterm -title Терминал), он попадает в _NET_WM_NAME как честный UTF-8.
cat > "$R/root/.Xresources" <<'EOF'
xterm*faceName: DejaVu Sans Mono
xterm*faceSize: 11
xterm*utf8Title: true
xterm*background: #ffffff
xterm*foreground: #000000
xterm*cursorColor: #555555
xterm*scrollBar: true
xterm*rightScrollBar: true
xterm*loginShell: true
xterm*locale: true
EOF
cp -f "$R/root/.Xresources" "$R/home/user/.Xresources"
chown 1000:1000 "$R/home/user/.Xresources" 2>/dev/null || true

cat > "$R/home/user/.profile" <<'EOF'
# Kernelli OS: сессией X управляет xmd-x.service (openbox + tint2 + jgmenu)
if [ "$(tty)" = "/dev/tty1" ]; then
  echo "Kernelli OS: графическая сессия уже запущена (xmd-x). Терминал — Alt+T в X."
fi
EOF
chown 1000:1000 "$R/home/user/.profile" 2>/dev/null || true

cat > "$R/home/user/Привет.txt" <<'EOF'
Привет, Kernelli OS!
Русский язык работает: консоль, терминал X11 и все меню.
WM — Openbox (тема Clearlooks), панель — tint2 внизу (белая),
меню — jgmenu по клику на иконку слева на панели (подразделы Системные/Пользовательские/Интернет).
Шрифт системы — DejaVu Sans (TTF, кириллица), иконки — gnome-icon-theme, курсор — Adwaita.
Браузер — Firefox ESR (меню «Интернет»), плеер — VLC (видео и музыка, «Мультимедиа»),
редактор — Mousepad (и nano в терминале).
Звук — PulseAudio (микшер pavucontrol). Сеть — NetworkManager: Ethernet и Wi-Fi
настраиваются сами, апплет в трее — щелчок по значку сети.
EOF
chown 1000:1000 "$R/home/user/Привет.txt" 2>/dev/null || true

# pcmanfm: белый рабочий стол (для root и user), меню WM объединено с меню стола
for h in /root /home/user; do
  mkdir -p "$R$h/.config/pcmanfm/default"
  cat > "$R$h/.config/pcmanfm/default/pcmanfm.conf" <<EOF
[config]
[volume]
[desktop]
show_wallpaper=1
wallpaper=/usr/share/backgrounds/waves.png
wallpaper_mode=stretch
show_wm_menu=0
EOF
done
chown -R 1000:1000 "$R/home/user/.config" 2>/dev/null || true

# ---------- 12. getty: автологин tty1 + serial ----------
mkdir -p "$R/etc/systemd/system/getty@tty1.service.d" "$R/etc/systemd/system/serial-getty@ttyS0.service.d"
cat > "$R/etc/systemd/system/getty@tty1.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin user --noclear %I $TERM
EOF
cat > "$R/etc/systemd/system/serial-getty@ttyS0.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin user --noclear %I 115200,38400,9600 $TERM
EOF
mkdir -p "$R/etc/systemd/system/getty.target.wants"
ln -sfn /usr/lib/systemd/system/serial-getty@.service "$R/etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service"

cat > "$R/home/user/.bash_profile" <<'EOF'
[ -r "$HOME/.bashrc" ] && . "$HOME/.bashrc"
EOF

# ---------- 13. systemd юниты (без fb-сплеша и fb-паники: всё текстом) ----------
cat > "$R/etc/systemd/system/xmd-x.service" <<'EOF'
[Unit]
Description=Kernelli OS X11 session (Openbox + tint2 + jgmenu, tty1)
After=xmd-console.service userhome.service
ConditionKernelCommandLine=!xmd=shell
ConditionKernelCommandLine=!xmd=fix
[Service]
Type=simple
User=root
TTYPath=/dev/tty1
TTYReset=yes
TTYVHangup=yes
StandardInput=tty
StandardOutput=journal
StandardError=journal
ExecStart=/usr/bin/xinit /root/.xinitrc -- /usr/bin/Xorg -nolisten tcp -logfile /var/log/Xorg.0.log -keeptty vt1
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF

# русская консоль: шрифт Terminus (кириллица) + раскладка us/ru (Alt+Shift)
cat > "$R/etc/systemd/system/xmd-console.service" <<'EOF'
[Unit]
Description=Русская консоль: шрифт Terminus + раскладка us/ru (Alt+Shift)
After=systemd-udevd.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'setfont CyrKoi-TerminusBold16 2>/dev/null || setfont CyrKoi-Terminus16 2>/dev/null || setfont TerminusBold16 2>/dev/null; loadkeys /etc/console-setup/ru-us.kmap 2>/dev/null || loadkeys /etc/console-setup/cached_UTF-8.kmap.gz 2>/dev/null; true'
[Install]
WantedBy=multi-user.target
EOF

# старые fb-юниты убираем (паника теперь только текстовая)
rm -f "$R/etc/systemd/system/xmd-splash.service" \
      "$R/etc/systemd/system/xmd-panic-guard.service" \
      "$R/etc/systemd/system/multi-user.target.wants/xmd-splash.service" \
      "$R/etc/systemd/system/multi-user.target.wants/xmd-panic-guard.service" \
      "$R/usr/bin/xmd-fbsplash" "$R/usr/bin/xmd-fbpanic"

mkdir -p "$R/etc/systemd/system/multi-user.target.wants"
ln -sfn ../xmd-console.service     "$R/etc/systemd/system/multi-user.target.wants/xmd-console.service"
ln -sfn ../xmd-x.service           "$R/etc/systemd/system/multi-user.target.wants/xmd-x.service"

# маскируем медленные одноразовые юниты
ln -sfn /dev/null "$R/etc/systemd/system/ldconfig.service"
ln -sfn /dev/null "$R/etc/systemd/system/systemd-hwdb-update.service"
ln -sfn /dev/null "$R/etc/systemd/system/systemd-update-done.service"

# logind маскируем: Xorg запускается как root на VT1 напрямую, а logind
# отбирает DRM master у «чужого» Xorg — сессия падает. dbus оставляем (glib-приложениям).
ln -sfn /dev/null "$R/etc/systemd/system/systemd-logind.service"
ln -sfn /dev/null "$R/etc/systemd/system/dbus-org.freedesktop.login1.service"
ln -sfn /usr/lib/systemd/system/dbus.service "$R/etc/systemd/system/multi-user.target.wants/dbus.service"
mkdir -p "$R/etc/systemd/system/sockets.target.wants"
ln -sfn /usr/lib/systemd/system/dbus.socket "$R/etc/systemd/system/sockets.target.wants/dbus.socket"

# tty1 полностью за X-сессией: getty@tty1 выключаем, иначе getty и xmd-x
# конфликтуют за tty1 (Conflicts) и циклически убивают друг друга
rm -f "$R/etc/systemd/system/getty.target.wants/getty@tty1.service"
ln -sfn /dev/null "$R/etc/systemd/system/getty@tty1.service"

# Xorg: glamor ВКЛЮЧЁН (mesa-llvmpipe). Вариант без glamor (ShadowFB) ломал
# XRender-заливки: фон панели tint2 рендерился белым (баг 1.6, проверено).
# Старый конфиг удаляем, если попал в rootfs.
rm -f "$R/etc/X11/xorg.conf.d/10-noglamor.conf" 

# ---------- 14. локаль и клавиатура ----------
echo 'LANG=ru_RU.UTF-8' > "$R/etc/environment"
echo 'LANG=ru_RU.UTF-8' > "$R/etc/default/locale"
cat > "$R/etc/default/keyboard" <<'EOF'
XKBMODEL="pc105"
XKBLAYOUT="us,ru"
XKBVARIANT=""
XKBOPTIONS="grp:alt_shift_toggle,grp_led:scroll"
BACKSPACE="guess"
EOF
cat > "$R/etc/default/console-setup" <<'EOF'
ACTIVE_CONSOLES="/dev/tty[1-6]"
CHARMAP="UTF-8"
CODESET="CyrKoi"
FONTFACE="Terminus"
FONTSIZE="16"
VIDEOMODE=
EOF
echo 'ru_RU.UTF-8 UTF-8' > "$R/etc/locale.gen"

# ---------- 15. русская консольная раскладка us+ru через ckbcomp (console-setup) ----------
if [ -f "$B/debs/console-setup_1.242~deb13u1_all.deb" ] && [ ! -f "$R/etc/console-setup/ru-us.kmap" ]; then
  rm -rf /tmp/cs && mkdir -p /tmp/cs
  dpkg-deb -x "$B/debs/console-setup_1.242~deb13u1_all.deb" /tmp/cs 2>/dev/null || true
  if command -v perl >/dev/null && [ -f /tmp/cs/usr/bin/ckbcomp ]; then
    perl /tmp/cs/usr/bin/ckbcomp -rules evdev -model pc105 -option grp:alt_shift_toggle us ru \
      > "$R/etc/console-setup/ru-us.kmap" 2>/dev/null || true
    [ -s "$R/etc/console-setup/ru-us.kmap" ] && echo "ru-us.kmap: $(wc -l < "$R/etc/console-setup/ru-us.kmap") строк" \
      || rm -f "$R/etc/console-setup/ru-us.kmap"
  fi
fi

# ---------- 16. звук: ALSA-стат по умолчанию (в сессии поднимаем amixer'ом) ----------
mkdir -p "$R/var/lib/alsa"

# ---------- 17. сеть: NetworkManager вместо systemd-networkd ----------
# NM управляет Ethernet+Wi-Fi (DHCP, DNS), апплет nm-applet — в трее tint2.
mkdir -p "$R/etc/NetworkManager/conf.d" "$R/etc/systemd/system/multi-user.target.wants"
cat > "$R/etc/NetworkManager/NetworkManager.conf" <<'EOF'
[main]
plugins=keyfile
dns=default
rc-manager=file
[device]
wifi.scan-rand-mac-address=no
EOF
# systemd-networkd/resolved выключаем (конфликт за интерфейсы и resolv.conf)
rm -f "$R/etc/systemd/system/multi-user.target.wants/systemd-networkd.service" \
      "$R/etc/systemd/system/multi-user.target.wants/systemd-resolved.service" \
      "$R/etc/systemd/network/80-dhcp.network"
# NM стартует при загрузке + D-Bus-алиас (активация по требованию)
ln -sfn /usr/lib/systemd/system/NetworkManager.service "$R/etc/systemd/system/multi-user.target.wants/NetworkManager.service"
ln -sfn /usr/lib/systemd/system/NetworkManager.service "$R/etc/systemd/system/dbus-org.freedesktop.NetworkManager.service"
# ---------- 17b. PulseAudio: системный режим (звук для root-сессии и user-приложений) ----------
mkdir -p "$R/var/lib/pulse" "$R/var/run/pulse" "$R/etc/pulse"
cat > "$R/etc/pulse/system.pa" <<'PAPA'
#!/usr/bin/pulseaudio -nF
# Kernelli OS: PulseAudio в системном режиме (live-система, X-сессия root)
# tsched=0 — стабильнее на реальных ноутбуках (SOF/HDA); порты — авто-переключение
load-module module-udev-detect tsched=0
load-module module-switch-on-port-available
load-module module-native-protocol-unix auth-anonymous=1 socket=/var/run/pulse/native
load-module module-always-sink
PAPA
cat > "$R/etc/pulse/client.conf" <<'PAPA'
# Все клиенты (Firefox/VLC/pavucontrol/paplay) подключаются к системному серверу
default-server = unix:/var/run/pulse/native
autospawn = no
PAPA
chown -R 102:102 "$R/var/lib/pulse" 2>/dev/null || true

# ---------- 17c. Служба аудио: системный PulseAudio при загрузке (до X) ----------
# ВАЖНО (баг 1.4.2 «только писк»): PA обязан стартовать ПОСЛЕ sound.target —
# раньше карта ещё не привязана, udev-monitor PA падал («Failed to get udev
# device object from monitor») и карта никогда не добавлялась — оставался
# только null-sink, звук «воспроизводился» в никуда.
# Страховка: через 6с и 16с проверяем наличие alsa_output; если udev-detect
# не увидел карту — догружаем module-detect (перечисление карт напрямую через
# ALSA, без udev) — покрывает и поздние SOF/USB-карты на реальном железе.
cat > "$R/etc/systemd/system/xmd-audio.service" <<'EOF'
[Unit]
Description=Kernelli OS audio: system PulseAudio + ALSA mixer init
After=dbus.service systemd-udevd.service sound.target alsa-restore.service
Wants=dbus.service sound.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c '/usr/sbin/alsactl init 0 >/dev/null 2>&1 || true; /usr/bin/amixer sset Master 100% unmute >/dev/null 2>&1 || true; /usr/bin/amixer sset PCM 100% unmute >/dev/null 2>&1 || true; exec /usr/bin/pulseaudio --system --daemonize'
ExecStartPost=-/bin/sh -c 'sleep 6; /usr/bin/pactl list short sinks | grep -q alsa_output || /usr/bin/pactl load-module module-detect'
ExecStartPost=-/bin/sh -c 'sleep 10; /usr/bin/pactl list short sinks | grep -q alsa_output || /usr/bin/pactl load-module module-detect'
Restart=on-failure
RestartSec=2
[Install]
WantedBy=multi-user.target
EOF
ln -sfn /etc/systemd/system/xmd-audio.service "$R/etc/systemd/system/multi-user.target.wants/xmd-audio.service"

# resolv.conf — обычный файл с резервными DNS; NM перезапишет его по DHCP
rm -f "$R/etc/resolv.conf"
printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\n' > "$R/etc/resolv.conf"
# nftables в live-системе не нужен (FAILED-шум при загрузке убираем)
ln -sfn /dev/null "$R/etc/systemd/system/nftables.service"
ln -sfn /dev/null "$R/etc/systemd/system/systemd-firstboot.service"

# ---------- 18. VLC: без диалога приватности при первом запуске ----------
for h in /root /home/user; do
  mkdir -p "$R$h/.config/vlc"
  cat > "$R$h/.config/vlc/vlcrc" <<'EOF'
[qt]
qt-privacy-ask=0
qt-updates-notif=0
[core]
metadata-network-access=0
EOF
done
chown -R 1000:1000 "$R/home/user/.config" 2>/dev/null || true

# VLC категорически отказывается работать под root — обходим:
# xmd-vlc запускает vlc от пользователя 'user', звук — через сокет PulseAudio
# (root-сервер) с заранее синхронизированным cookie.
mkdir -p "$R/root/.config/pulse" "$R/home/user/.config/pulse"
python3 -c "import os,sys; open('"${KERNELLI_BUILD:-$ROOT_GUESS/build}"/rootfs/root/.config/pulse/cookie','wb').write(os.urandom(256))"
cp -f "$R/root/.config/pulse/cookie" "$R/home/user/.config/pulse/cookie"
chown -R 1000:1000 "$R/home/user/.config/pulse" 2>/dev/null || true
cat > "$R/usr/local/bin/xmd-vlc" <<'EOF'
#!/bin/sh
# VLC под root запрещён самим VLC — стартуем от 'user',
# звук берём от сервера PulseAudio root-сессии через PULSE_SERVER + общий cookie.
exec su user -c 'exec env XDG_RUNTIME_DIR=/run/user/1000 DISPLAY=:0 vlc "$@"' xmd-vlc "$@"
EOF
chmod 755 "$R/usr/local/bin/xmd-vlc"

# обои по умолчанию — тёмные (Волны); панель tint2 прозрачная и на них
# выглядит как цельная чёрная, часы белым (см. историю 1.6)
mkdir -p "$R/usr/share/backgrounds"
python3 "$ROOT_GUESS"/scripts/make_wallpaper.py >/dev/null 2>&1 || true
cp -f "$R/usr/share/kernelli/wallpapers/waves.png" "$R/usr/share/backgrounds/waves.png" 2>/dev/null || true
[ -f "$R/usr/share/backgrounds/white.png" ] || python3 -c "from PIL import Image; Image.new('RGB',(1920,1080),(255,255,255)).save('"${KERNELLI_BUILD:-$ROOT_GUESS/build}"/rootfs/usr/share/backgrounds/white.png')"
[ -f "$R/usr/share/backgrounds/white.png" ] && echo "wallpaper: OK" || echo "!! wallpaper не создан"

# приглашение bash (свежая /etc без .bashrc)
printf '%s\n' 'PS1="\\u@\\h:\\w\\$ "' > "$R/root/.bashrc"
printf '%s\n' 'PS1="\\u@\\h:\\w\\$ "' > "$R/home/user/.bashrc"
chown 1000:1000 "$R/home/user/.bashrc" 2>/dev/null || true

# ---------- 19. glib-схемы: без компиляции nm-applet и GSettings-приложения падают ----------
if command -v glib-compile-schemas >/dev/null 2>&1; then
  mkdir -p "$R/usr/share/glib-2.0/schemas"
  glib-compile-schemas --strict --targetdir="$R/usr/share/glib-2.0/schemas" \
    "$R/usr/share/glib-2.0/schemas" 2>/dev/null || true
  [ -f "$R/usr/share/glib-2.0/schemas/gschemas.compiled" ] \
    && echo "gschemas.compiled: OK" || echo "!! gschemas.compiled не создан"
else
  echo "!! нет glib-compile-schemas на хосте"
fi

# ---------- 19b. диагностика звука/сети/приложений (xmd-media-diag, testmedia=1) ----------
mkdir -p "$R/usr/local/bin"
cat > "$R/usr/local/bin/xmd-media-diag" <<'EOF'
#!/bin/sh
# xmd-media-diag — самопроверка звука, приложений и сети Kernelli OS
echo "=== MEDIA-TEST: ЗВУК ==="
aplay -l 2>&1 | sed -n '1,7p'
echo "-- PulseAudio --"
id
echo "-- /dev/snd --"
ls -la /dev/snd/ 2>&1 | head -7
pactl info 2>&1 | grep -E 'Server Name|Default Sink' || echo "pactl: нет связи"
pactl list short sinks 2>&1 | head -4
echo "-- группы (audio обязана содержать pulse) --"
getent group audio pulse 2>&1
echo "-- воспроизведение --"
paplay /usr/share/sounds/alsa/Front_Center.wav 2>&1 && echo "PAPLAY-OK"
echo "=== MEDIA-TEST: ПРИЛОЖЕНИЯ ==="
for b in firefox-esr vlc mousepad pavucontrol; do
  command -v $b >/dev/null 2>&1 && echo "OK  $b" || echo "НЕТ $b"
done
echo "=== MEDIA-TEST: СЕТЬ ==="
nmcli general status 2>&1 | sed -n '1,3p'
nmcli device status 2>&1 | sed -n '1,6p'
getent hosts deb.debian.org >/dev/null 2>&1 && echo "DNS: OK ($(getent hosts deb.debian.org | head -1))" || echo "DNS: не работает"
curl -m 10 -sI http://deb.debian.org/ 2>&1 | head -1 || echo "HTTP: не работает"
echo "=== MEDIA-TEST END ==="
EOF
chmod 755 "$R/usr/local/bin/xmd-media-diag"

# ---------- 20. проверка ----------
echo "=== установлено ==="
for f in etc/tint2/xmd.tint2rc etc/jgmenu/jgmenurc etc/jgmenu/xmd.csv \
         etc/xdg/openbox/rc.xml etc/gtk-3.0/settings.ini etc/gtk-4.0/settings.ini \
         usr/bin/xmd-services usr/bin/xterm usr/bin/pcmanfm usr/bin/surf usr/bin/netsurf-gtk \
         usr/bin/alsamixer usr/share/pixmaps/icon_tint2.png \
         usr/bin/firefox-esr usr/bin/vlc usr/bin/mousepad usr/bin/pavucontrol \
         usr/bin/pulseaudio usr/bin/pactl usr/bin/nmcli usr/bin/dbus-launch \
         usr/local/bin/xmd-media-diag etc/NetworkManager/NetworkManager.conf \
         lib/firmware/iwlwifi-100-5.ucode etc/resolv.conf \
         usr/share/applications/xmd-menu.desktop usr/share/applications/surf.desktop \
         usr/share/consolefonts/CyrKoi-TerminusBold16.psf.gz \
         etc/console-setup/ru-us.kmap usr/share/icons/Adwaita/index.theme \
         usr/share/icons/gnome/index.theme root/.xinitrc usr/bin/kernelli-settings \
         usr/bin/drawing usr/bin/nomacs usr/bin/xfwm4 usr/bin/xfce4-terminal \
         usr/bin/calamares etc/apt/sources.list etc/kernelli/wm \
         usr/share/kernelli/wallpapers root/Desktop/Настройки.desktop \
         root/Desktop/Установить\ Kernelli\ OS.desktop; do
  [ -e "$R/$f" ] && echo "OK  $f" || echo "НЕТ $f"
done
echo "=== темы openbox ==="
ls "$R/usr/share/themes/" 2>/dev/null | head -8
