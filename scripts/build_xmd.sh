#!/bin/bash
# build_xmd.sh — пересборка xmd.squashfs (раздел XMD ROOT / recovery) из ТЕКУЩЕГО rootfs.
# v2: лёгкая обрезка (без модулей ядра/доков/лишних локалей/WebKit/Python —
# экономия ~430 МБ), НОРМАЛЬНЫЙ shell (bash, приветствие, команды) и
# ИСПРАВЛЕНИЕ ОШИБОК: xmd-fix умеет реально чинить ФС (e2fsck/fsck.vfat),
# смотреть журналы, сбрасывать recovery-флаг. Раньше в recovery НЕТ даже e2fsck.
set -e
B=/home/z/my-project/build
R=$B/rootfs
X=$B/xmdroot
SQ="$B/tools/bin/usr/bin/mksquashfs"

[ -x "$SQ" ] || SQ=mksquashfs
[ -f "$B/iso-root.squashfs" ] || { echo "!! нет iso-root.squashfs — сначала mksquashfs"; exit 1; }

# unsquashfs/mksquashfs — из tools (полный путь + библиотеки)
export PATH="$B/tools/bin/usr/bin:$B/tools/bin/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$B/tools/bin/usr/lib/x86_64-linux-gnu:$B/tools/bin/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

echo "=== [1/5] копия в xmdroot (unsquashfs С ИСКЛЮЧЕНИЯМИ тяжёлых каталогов) ==="
rm -rf "$X"
mkdir -p "$X"
# исключаем тяжёлое ещё на этапе распаковки (экономия ~1.5 ГБ temp):
cat > "$B/xmd-excludes.txt" <<'EOF'
usr/lib/modules
usr/lib/python3*
usr/bin/python3*
usr/share/doc
usr/share/man
usr/share/info
usr/share/gtk-doc
usr/lib/x86_64-linux-gnu/libwebkit2gtk*
usr/lib/firmware
usr/lib/firefox-esr
usr/bin/firefox-esr
usr/lib/x86_64-linux-gnu/vlc
usr/share/vlc
usr/share/icons/gnome
usr/lib/x86_64-linux-gnu/libQt5*
usr/lib/x86_64-linux-gnu/gstreamer-1.0
usr/lib/x86_64-linux-gnu/libav*
usr/lib/x86_64-linux-gnu/dri
usr/lib/x86_64-linux-gnu/girepository-1.0
usr/share/mime
usr/bin/surf
usr/bin/netsurf*
EOF
unsquashfs -d "$X" -f -exclude-file "$B/xmd-excludes.txt" "$B/iso-root.squashfs" >/dev/null 2>&1

echo "=== [2/5] обрезка (recovery не нужен webkit/python/доки/модули/локали) ==="
rm -rf  "$X/usr/lib/modules"
rm -rf  "$X/usr/lib/python3" "$X/usr/lib/python3."* "$X/usr/bin/python3" "$X/usr/bin/python3."*
rm -rf  "$X/usr/share/doc" "$X/usr/share/man" "$X/usr/share/info" "$X/usr/share/gtk-doc"
rm -rf  "$X/usr/lib/x86_64-linux-gnu/libwebkit2gtk"*
rm -rf  "$X/usr/lib/firmware"
rm -rf  "$X/usr/lib/firefox-esr"
rm -f   "$X/usr/bin/firefox-esr"
rm -rf  "$X/usr/lib/x86_64-linux-gnu/vlc" "$X/usr/share/vlc"
rm -rf  "$X/usr/share/icons/gnome"
rm -rf  "$X/usr/lib/x86_64-linux-gnu/libQt5"* "$X/usr/lib/x86_64-linux-gnu/gstreamer-1.0"
rm -rf  "$X/usr/lib/x86_64-linux-gnu/libav"* "$X/usr/lib/x86_64-linux-gnu/dri"
rm -rf  "$X/usr/lib/x86_64-linux-gnu/girepository-1.0"
rm -rf  "$X/usr/share/mime"
rm -f   "$X/usr/bin/surf" "$X/usr/bin/netsurf"*
rm -rf  "$X/usr/share/locale"
mkdir -p "$X/usr/share/locale"
for l in ru RU en en_US; do
  [ -d "$R/usr/share/locale/$l" ] && cp -a "$R/usr/share/locale/$l" "$X/usr/share/locale/" 2>/dev/null || true
done
# скомпилированная локаль — чтобы bash/coreutils в recovery говорили по-русски
[ -d "$R/usr/lib/locale/ru_RU.utf8" ] && cp -a "$R/usr/lib/locale/ru_RU.utf8" "$X/usr/lib/locale/" 2>/dev/null || true

echo "=== [3/5] recovery-конфиг: identity, службы, getty ==="
# --- identity: Kernelli OS (recovery) ---
cat > "$X/usr/lib/os-release" <<'EOF'
NAME="Kernelli OS"
VERSION="1.0 (trixie)"
VERSION_ID="1.0"
VERSION_CODENAME=trixie
ID=kernelli
ID_LIKE=debian
PRETTY_NAME="Kernelli OS 1.0 (XMD Recovery)"
ANSI_COLOR="1;36"
EOF
rm -f "$X/etc/os-release"
ln -sfn ../usr/lib/os-release "$X/etc/os-release"
printf 'XMD Recovery — Kernelli OS 1.0 \\n \\l\n\n' > "$X/etc/issue"
printf 'XMD Recovery — Kernelli OS 1.0 \\n\n'      > "$X/etc/issue.net"
cat > "$X/etc/motd" <<'EOF'
XMD ROOT — режим восстановления Kernelli OS
===========================================
Корень только для чтения (squashfs), изменения — в ОЗУ (overlay).
Shell: bash. Команды восстановления:
  xmd-fix   — проверка и ИСПРАВЛЕНИЕ ошибок (fsck, журналы, флаг recovery)
  xmd-logs  — журнал загрузки (dmesg + journalctl)
  xmd-info  — сведения о разделе XMD ROOT
  startx    — графика VESA (Openbox + панель XMD)
  reboot / poweroff
EOF
printf 'kernelli\n' > "$X/etc/hostname"
sed -i 's/^127\.0\.1\.1.*/127.0.1.1       kernelli/' "$X/etc/hosts"

# --- режим по умолчанию (initramfs перезапишет при xmd=... ) ---
echo shell > "$X/etc/xmd-mode"

# --- службы: X в recovery не стартует автоматически ---
rm -f "$X/etc/systemd/system/multi-user.target.wants/xmd-x.service"
ln -sfn /dev/null "$X/etc/systemd/system/xmd-x.service"
# serial-diag (диагностика сборки) не нужен
rm -f "$X/etc/systemd/system/multi-user.target.wants/serial-diag.service" \
      "$X/etc/systemd/system/serial-diag.service"

# --- getty tty1 (VGA) + ttyS0 (serial): autologin root -> xmd-autoshell ---
mkdir -p "$X/etc/systemd/system/getty@tty1.service.d" \
         "$X/etc/systemd/system/serial-getty@ttyS0.service.d" \
         "$X/etc/systemd/system/getty.target.wants"
rm -f "$X/etc/systemd/system/getty@tty1.service"
for t in tty1 ttyS0; do
  f="$X/etc/systemd/system/$([ "$t" = tty1 ] && echo getty || echo serial-getty)@$t.service.d/autologin.conf"
  cat > "$f" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --login-program /usr/local/bin/xmd-autoshell --noclear %I $TERM
EOF
done
ln -sfn /usr/lib/systemd/system/getty@.service        "$X/etc/systemd/system/getty.target.wants/getty@tty1.service"
ln -sfn /usr/lib/systemd/system/serial-getty@.service "$X/etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service"

echo "=== [4/5] XMD recovery shell + fixer ==="
# --- вход из getty ---
cat > "$X/usr/local/bin/xmd-autoshell" <<'EOF'
#!/bin/sh
exec /usr/local/bin/xmd-boot-menu
EOF
chmod 755 "$X/usr/local/bin/xmd-autoshell"

# --- меню XMD (VGA/serial) ---
cat > "$X/usr/local/bin/xmd-boot-menu" <<'EOF'
#!/bin/bash
# Меню XMD Recovery (Kernelli OS): стрелки + Enter; Serial/VGA.
MODE="$(cat /etc/xmd-mode 2>/dev/null || echo shell)"
LANG_XMD="$(cat /etc/xmd-lang 2>/dev/null || echo ru)"
sel=0
sel_default=0
[ "$MODE" = "fix" ] && sel_default=1

items=("Shell (командная строка)" "Проверка и исправление ошибок (fsck)" "Журналы загрузки" "Графика VESA (X11: Openbox + панель XMD)" "Язык / Language: Русский" "Перезагрузка")
N=${#items[@]}
sel=$sel_default

sh -c 'echo XMD_MENU_READY > /dev/console' 2>/dev/null

draw() {
  clear
  echo
  echo "   XMD  -  Bridge To Bootloader To Kernel   (recovery)"
  echo
  echo "  +----------------------------------------------------------+"
  echo "  |  Kernelli OS: XMD ROOT (только чтение, изменения в ОЗУ)  |"
  echo "  |  Стрелки + Enter. Режим: $MODE                            |"
  echo "  +----------------------------------------------------------+"
  echo
  for ((i=0; i<N; i++)); do
    if [ $i -eq $sel ]; then
      echo "  > ${items[$i]}"
    else
      echo "    ${items[$i]}"
    fi
  done
  echo
  echo "  [F9/Shift в splash BBTK — то же меню]"
}

while true; do
  draw
  IFS= read -rsn1 key
  case "$key" in
    A) sel=$(( (sel + N - 1) % N )) ;;
    B) sel=$(( (sel + 1) % N )) ;;
    "")
      case $sel in
        0) clear; exec bash -l ;;
        1) clear; /usr/local/bin/xmd-fix; echo; echo "Enter — вернуться в меню"; read -rs ;;
        2) clear; /usr/local/bin/xmd-logs; echo; echo "Enter — вернуться в меню"; read -rs ;;
        3) clear; export XMD_MODE="$MODE"; export XMD_LANG="$LANG_XMD"; exec startx -- vt1 -keeptty ;;
        4) if [ "$LANG_XMD" = "ru" ]; then LANG_XMD=en; items[4]="Язык / Language: English"; else LANG_XMD=ru; items[4]="Язык / Language: Русский"; fi
           echo "$LANG_XMD" > /etc/xmd-lang ;;
        5) systemctl --force reboot 2>/dev/null || reboot -f; sleep 10 ;;
      esac ;;
  esac
done
EOF
chmod 755 "$X/usr/local/bin/xmd-boot-menu"

# --- xmd-fix v2: диагностика + НАСТОЯЩЕЕ исправление ---
cat > "$X/usr/local/bin/xmd-fix" <<'EOF'
#!/bin/bash
# XMD: исправление ошибок (Kernelli OS recovery).
# 1. Диагностика. 2. fsck -fy на неподключённых ФС. 3. Сброс флага recovery.
export LANG=ru_RU.UTF-8

hdr(){ echo; echo "=== $1 ==="; }

hdr "Параметры загрузки"; cat /proc/cmdline; echo
hdr "Службы с ошибками (systemd)"
FAILED="$(systemctl --failed --no-pager --no-legend 2>/dev/null | head -10)"
[ -n "$FAILED" ] && echo "$FAILED" || echo "(все службы в порядке)"
hdr "Ошибки ядра (dmesg)"
DM="$(dmesg 2>/dev/null | grep -iE 'error|fail|panic|oops' | tail -8)"
[ -n "$DM" ] && echo "$DM" || echo "(пусто)"
hdr "Диски"
lsblk -ro NAME,SIZE,FSTYPE,MOUNTPOINT 2>/dev/null || lsblk 2>/dev/null
hdr "Место / память"
df -h 2>/dev/null | head -8
free -m 2>/dev/null | head -2

echo
echo "ИСПРАВЛЕНИЕ ОШИБОК:"
echo "  1) Проверить И исправить ФС (fsck -fy) на неподключённых разделах"
echo "  2) Только проверить ФС без изменений (fsck -f)"
echo "  3) Сбросить флаг recovery (\\boot\\xmd.flag на ESP)"
echo "  4) Показать журнал загрузки"
echo "  0) Выход"
read -rp "Выберите действие [1/2/3/4/0]: " ans

case "$ans" in
  1|2)
    [ "$ans" = "1" ] && OPTS="-fy" || OPTS="-f"
    echo
    OK=0; BAD=0; SKIP=0
    echo "--- кандидаты (ext2/3/4, vfat) — подключённые пропускаются:"
    for d in $(lsblk -rno NAME,FSTYPE 2>/dev/null | awk '$2 ~ /^ext[234]$/ || $2=="vfat" {print "/dev/"$1}'); do
      [ -b "$d" ] || continue
      case "$d" in */zram*|*/loop*|*/sr*) continue ;; esac
      if grep -qs "^$d " /proc/mounts; then
        echo "   ПРОПУЩЕН (подключён): $d"; SKIP=$((SKIP+1)); continue
      fi
      fstype=$(lsblk -rno FSTYPE "$d" 2>/dev/null | head -1)
      echo
      echo ">>> $d ($fstype):"
      case "$fstype" in
        ext[234])
          e2fsck $OPTS "$d"; rc=$?
          case $rc in 0|1) OK=$((OK+1)) ;; *) BAD=$((BAD+1)) ;; esac ;;
        vfat)
          fsck.vfat -a -y "$d" 2>&1 | tail -4; rc=${PIPESTATUS[0]}
          case $rc in 0|1) OK=$((OK+1)) ;; *) BAD=$((BAD+1)) ;; esac ;;
        *) echo "   (тип $fstype не поддерживается этим fixer'ом)" ;;
      esac
    done
    echo
    echo "=== РЕЗУЛЬТАТ: исправлено/без ошибок: $OK, с ошибками: $BAD, пропущено: $SKIP ==="
    echo "Подсказки: повторите после перезагрузки; ФС, подключённые на момент загрузки,"
    echo "чинятся из recovery при следующем старте (они тогда не подключены) или вручную: umount, затем xmd-fix."
    ;;
  3)
    echo
    FOUND=0
    for dev in $(lsblk -rno NAME,FSTYPE 2>/dev/null | awk '$2=="vfat"{print "/dev/"$1}'); do
      m=$(mktemp -d)
      if mount -o rw "$dev" "$m" 2>/dev/null; then
        if [ -e "$m/boot/xmd.flag" ] || [ -e "$m/xmd.flag" ]; then
          rm -f "$m/boot/xmd.flag" "$m/xmd.flag"
          echo "флаг recovery удалён: $dev ($m/boot/xmd.flag)"
          FOUND=1
        else
          echo "$dev: ESP без флага recovery"
        fi
        umount "$m"
      else
        echo "$dev: не смонтировать (пропуск)"
      fi
      rmdir "$m" 2>/dev/null
    done
    [ "$FOUND" = "1" ] || echo "флагов не найдено — система и так загрузится обычным режимом"
    ;;
  4)
    /usr/local/bin/xmd-logs ;;
esac
echo
echo "Готово. Enter — продолжить."
read -rs
EOF
chmod 755 "$X/usr/local/bin/xmd-fix"

# --- xmd-logs ---
cat > "$X/usr/local/bin/xmd-logs" <<'EOF'
#!/bin/bash
# Журнал загрузки (XMD Recovery, Kernelli OS)
export LANG=ru_RU.UTF-8
echo "=== dmesg (последние 40 строк) ==="
dmesg 2>/dev/null | tail -40
echo
echo "=== journalctl -b (последние 60 строк) ==="
journalctl -b --no-pager 2>/dev/null | tail -60 || echo "(журнал недоступен)"
echo
echo "=== неудавшиеся службы ==="
systemctl --failed --no-pager --no-legend 2>/dev/null || true
EOF
chmod 755 "$X/usr/local/bin/xmd-logs"

# --- xmd-info ---
cat > "$X/usr/local/bin/xmd-info" <<'EOF'
#!/bin/bash
echo "XMD ROOT (Kernelli OS 1.0) — раздел восстановления"
echo "  состав: bootx64.efi (BBTK, запасной), vmlinuz, initrd.xz, xmd.squashfs"
echo "  корень: squashfs, только для чтения; изменения — только в ОЗУ (overlay)"
echo "  режим:  $(cat /etc/xmd-mode 2>/dev/null || echo -)   язык: $(cat /etc/xmd-lang 2>/dev/null || echo -)"
echo "  вход:   F9/Shift в splash BBTK, флаг \\boot\\xmd.flag, GRUB «XMD Recovery», команда xmd"
echo "  shell:  bash + xmd-fix (исправление ошибок) / xmd-logs / xmd-info / startx"
EOF
chmod 755 "$X/usr/local/bin/xmd-info"

# --- профиль shell: приветствие, подсказки, алиасы ---
mkdir -p "$X/etc/profile.d" "$X/usr/local/share"
cat > "$X/etc/profile.d/xmd-shell.sh" <<'EOF'
# XMD Recovery shell (Kernelli OS)
export LANG=ru_RU.UTF-8
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
PS1='\[\e[01;33m\]xmd-recovery\[\e[0m\]:\w> '
alias ll='ls -la'
alias fix='xmd-fix'
alias logs='xmd-logs'
alias info='xmd-info'
echo "XMD Recovery — Kernelli OS. Исправление ошибок: xmd-fix. Журналы: xmd-logs. Справка: xmd-help."
EOF
cat > "$X/usr/local/bin/xmd-help" <<'EOF'
#!/bin/bash
cat <<'TXT'
XMD Recovery (Kernelli OS) — команды:
  xmd-fix      — проверка и ИСПРАВЛЕНИЕ ошибок: fsck -fy ext2/3/4 и vfat на
                 неподключённых разделах, сброс флага recovery, журнал загрузки
  xmd-logs     — dmesg + journalctl неудавшихся служб
  xmd-info     — сведения о разделе XMD ROOT
  startx       — графика VESA (Openbox + панель XMD)
  fsck.vfat -y /dev/??  — починка FAT32 вручную
  e2fsck -fy /dev/??    — починка ext4 вручную
  mount /dev/?? /mnt    — подключить раздел (чтение/запись)
  reboot / poweroff
TXT
EOF
chmod 755 "$X/usr/local/bin/xmd-help"
echo "=== [5/5] mksquashfs ==="
rm -f "$B/xmd.squashfs"
"$SQ" "$X" "$B/xmd.squashfs" -comp zstd -Xcompression-level 15 -b 1M -noappend -all-root -quiet
rm -rf "$X"
echo "=== xmd.squashfs: $(du -h "$B/xmd.squashfs" | cut -f1) ==="
