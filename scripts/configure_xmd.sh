#!/bin/bash
# Конфигурация XMD recovery rootfs: минимум служб, openbox, панель, shell, fix
set -e
B=/home/z/my-project/build
R=$B/xmdrootfs
S=/home/z/my-project/scripts/xmd
KVER=$(ls "$R/lib/modules" 2>/dev/null | head -1)

# ---------- users ----------
if [ ! -f "$R/etc/passwd" ]; then
  cp "$R/usr/share/base-passwd/passwd.master" "$R/etc/passwd" 2>/dev/null || true
  cp "$R/usr/share/base-passwd/group.master" "$R/etc/group" 2>/dev/null || true
fi
chmod 644 "$R/etc/passwd" "$R/etc/group" 2>/dev/null || true
grep -q '^root:' "$R/etc/passwd" && sed -i 's|^root:[^:]*:|root:x:|' "$R/etc/passwd"

# ---------- базовые /etc ----------
printf 'xmd\n' > "$R/etc/hostname"
cat > "$R/etc/hosts" <<'EOF'
127.0.0.1       localhost
127.0.1.1       xmd
::1             localhost
EOF
cat > "$R/etc/nsswitch.conf" <<'EOF'
passwd:         files
group:          files
shadow:         files
hosts:          files dns
services:       files
protocols:      files
EOF
cat > "$R/etc/profile" <<'EOF'
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export PATH
umask 022
EOF
cat > "$R/etc/fstab" <<'EOF'
tmpfs   /tmp    tmpfs   defaults,nosuid,nodev,mode=1777 0 0
EOF
printf 'C.UTF-8\n' > "$R/etc/environment"
printf 'Etc/UTC\n' > "$R/etc/timezone"
ln -sf /usr/share/zoneinfo/Etc/UTC "$R/etc/localtime"
python3 -c "import uuid;open('$R/etc/machine-id','w').write(uuid.uuid4().hex)"
mkdir -p "$R/var/lib/dbus" && cp "$R/etc/machine-id" "$R/var/lib/dbus/machine-id"

# ---------- login.defs / securetty (иначе login падает "Critical error") ----------
cat > "$R/etc/login.defs" <<'EOF'
PASS_MAX_DAYS 99999
PASS_MIN_DAYS 0
PASS_WARN_AGE 7
LOGIN_RETRIES 5
LOGIN_TIMEOUT 60
LOG_OK_LOGINS yes
TTYPERM 0600
CHFN_RESTRICT *
ENV_SUPATH /usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ENV_PATH /usr/local/bin:/usr/bin:/bin
EOF
cat > "$R/etc/securetty" <<'EOF'
console
tty1
tty2
tty3
tty4
tty5
tty6
tty7
tty8
tty9
tty10
tty11
ttyS0
EOF
mkdir -p "$R/var/log" "$R/var/run"
touch "$R/var/log/lastlog" "$R/var/log/faillog" "$R/var/run/utmp"
chmod 664 "$R/var/log/lastlog" "$R/var/run/utmp" 2>/dev/null || true

# ---------- systemd: минимум ----------
mkdir -p "$R/etc/systemd/system.conf.d"
cat > "$R/etc/systemd/system.conf.d/live.conf" <<'EOF'
[Manager]
DefaultTimeoutStopSec=3s
EOF
mkdir -p "$R/etc/systemd/system/getty@tty1.service.d"
cat > "$R/usr/local/bin/xmd-autoshell" <<'EOF'
#!/bin/sh
exec /usr/local/bin/xmd-boot-menu
EOF
chmod 755 "$R/usr/local/bin/xmd-autoshell" 2>/dev/null || true
cat > "$R/etc/systemd/system/getty@tty1.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --login-program /usr/local/bin/xmd-autoshell --noclear %I $TERM
EOF
mkdir -p "$R/etc/systemd/system/getty.target.wants"
ln -sf /usr/lib/systemd/system/getty@tty1.service "$R/etc/systemd/system/getty.target.wants/getty@tty1.service"
mkdir -p "$R/etc/systemd/system/serial-getty@ttyS0.service.d"
cat > "$R/etc/systemd/system/serial-getty@ttyS0.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --login-program /bin/sh --login-options "-c 'exec bash -l'" --noclear %I 115200,38400,9600 $TERM
EOF
ln -sf /usr/lib/systemd/system/serial-getty@.service "$R/etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service"
for m in systemd-firstboot systemd-pcrlock systemd-pcrmachine systemd-networkd systemd-resolved systemd-journal-upload; do
  ln -sf /dev/null "$R/etc/systemd/system/$m.service"
done

# ---------- PAM (запуск из live, пароля нет) ----------
cat > "$R/etc/pam.d/common-auth" <<'EOF'
auth    [success=1 default=ignore]      pam_unix.so nullok
auth    requisite                       pam_deny.so
auth    required                        pam_permit.so
EOF
cat > "$R/etc/pam.d/common-account" <<'EOF'
account required                        pam_unix.so
account optional                        pam_permit.so
EOF
cat > "$R/etc/pam.d/common-session" <<'EOF'
session [default=1]                     pam_permit.so
session requisite                       pam_deny.so
session required                        pam_permit.so
session required                        pam_unix.so
session optional                        pam_systemd.so
EOF

# ---------- motd ----------
cat > "$R/etc/motd" <<'EOF'

  XMD ROOT — режим восстановления KernelOS/IceLive
  =================================================
  Раздел только для чтения: запасной загрузчик (BBTK), ядро, xmd.squashfs.
  Команды: xmd-fix (диагностика и устранение ошибок), xmd-info (о разделе),
           startx (графика VESA: Openbox + панель XMD), reboot.
EOF

# ---------- root home: меню вместо shell ----------
cat > "$R/root/.bash_profile" <<'EOF'
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
if [ "$(tty)" = "/dev/tty1" ]; then
  while true; do /usr/local/bin/xmd-boot-menu || break; done
  exec bash -l
fi
exec bash -l
EOF
chmod 755 "$R/root/.bash_profile"

# ---------- xinitrc: openbox + панель XMD ----------
cat > "$R/root/.xinitrc" <<'EOF'
#!/bin/sh
export XMD_MODE="$(cat /etc/xmd-mode 2>/dev/null || echo shell)"
export XMD_LANG="$(cat /etc/xmd-lang 2>/dev/null || echo ru)"
xsetroot -cursor_name left_ptr -solid "#001038"
sh -c 'echo XMD_X_STARTED > /dev/console' 2>/dev/null
( sleep 1; /usr/local/bin/xmd-panel "$XMD_LANG" ) &
exec openbox
EOF
chmod 755 "$R/root/.xinitrc"

# ---------- xmd-boot-menu: синий VGA-экран, панель выбора ----------
cat > "$R/usr/local/bin/xmd-boot-menu" <<'EOF'
#!/bin/bash
# Синий экран VGA: панель выбора XMD (как панель выбора языка)
MODE="$(cat /etc/xmd-mode 2>/dev/null || echo shell)"
LANG_XMD="$(cat /etc/xmd-lang 2>/dev/null || echo ru)"
sel=0
sel_default=0
[ "$MODE" = "fix" ] && sel_default=1

items=("Shell (командная строка)" "Устранение ошибок" "Графика VESA (X11 + Openbox + панель XMD)" "Язык / Language: Русский" "Перезагрузка")
N=${#items[@]}
sel=$sel_default

sh -c 'echo XMD_MENU_READY > /dev/console' 2>/dev/null

draw() {
  clear
  printf '\033[1;44m'
  echo
  echo "   XMD  -  Bridge To Bootloader To Kernel   (VGA recovery)"
  printf '\033[0m'
  printf '\033[44m'
  echo
  echo "  +----------------------------------------------------------+"
  echo "  |  XMD ROOT: только чтение. Запасной загрузчик и ядро.     |"
  echo "  |  Стрелки + Enter. Режим: $MODE                            |"
  echo "  +----------------------------------------------------------+"
  echo
  for ((i=0; i<N; i++)); do
    if [ $i -eq $sel ]; then
      printf '  \033[7m  %s  \033[0m\033[44m\n' "${items[$i]}"
    else
      printf '     %s\n' "${items[$i]}"
    fi
  done
  printf '\033[0m'
  echo
  echo "  [F9/Shift в BBTK splash — то же меню]"
}

while true; do
  draw
  IFS= read -rsn1 key
  case "$key" in
    A) sel=$(( (sel + N - 1) % N )) ;;
    B) sel=$(( (sel + 1) % N )) ;;
    "") 
      case $sel in
        0) clear; echo "XMD Shell. Команды: xmd-fix, xmd-info, startx, reboot."; exec bash -l ;;
        1) clear; /usr/local/bin/xmd-fix; echo; echo "Enter — вернуться в меню"; read -rs ;;
        2) clear; export XMD_MODE="$MODE"; export XMD_LANG="$LANG_XMD"; exec startx -- vt1 -keeptty ;;
        3) if [ "$LANG_XMD" = "ru" ]; then LANG_XMD=en; items[3]="Язык / Language: English"; else LANG_XMD=ru; items[3]="Язык / Language: Русский"; fi
           echo "$LANG_XMD" > /etc/xmd-lang ;;
        4) systemctl --force reboot 2>/dev/null || reboot -f; sleep 10 ;;
      esac ;;
  esac
done
EOF
chmod 755 "$R/usr/local/bin/xmd-boot-menu"

# ---------- xmd-fix: диагностика и устранение ошибок ----------
cat > "$R/usr/local/bin/xmd-fix" <<'EOF'
#!/bin/bash
echo "=== XMD: устранение ошибок ==="
echo "-- время:";            date
echo "-- параметры загрузки:"; cat /proc/cmdline; echo
echo "-- блокировки/panic в dmesg:"; dmesg 2>/dev/null | grep -iE "error|fail|panic|oops" | tail -10 || echo "(пусто)"
echo "-- журнал systemd:"; journalctl -b --no-pager 2>/dev/null | grep -iE "fail|error" | tail -10 || echo "(журнал недоступен)"
echo "-- диски:"; lsblk 2>/dev/null || echo "(нет lsblk)"
echo "-- место:"; df -h 2>/dev/null | head -10
echo "-- память:"; free -m 2>/dev/null
echo "-- PCI и драйверы:"; lspci -k 2>/dev/null | head -30
echo "-- USB:"; lsusb 2>/dev/null | head -10
echo
echo "-- проверка ФС (только чтение, без изменений):"
for d in $(lsblk -no NAME,FSTYPE 2>/dev/null | awk '$2 ~ /ext/ {print "/dev/"$1}'); do
  echo "   fsck -n $d"; fsck -n "$d" 2>&1 | tail -2
done
echo
echo "Подсказки:"
echo "  modprobe <модуль>        — загрузить драйвер вручную"
echo "  lspci -k                 — посмотреть, какой драйвер занял устройство"
echo "  dmesg | tail -30         — свежие сообщения ядра"
echo "  journalctl -b            — журнал загрузки"
EOF
chmod 755 "$R/usr/local/bin/xmd-fix"

# ---------- xmd-info ----------
cat > "$R/usr/local/bin/xmd-info" <<'EOF'
#!/bin/bash
echo "XMD ROOT v1.0 — раздел восстановления"
echo "  состав: bootx64.efi (BBTK, запасной), vmlinuz, initrd.xz, xmd.squashfs"
echo "  корень: squashfs, только для чтения; изменения — только в ОЗУ (overlay)"
echo "  режим:  $(cat /etc/xmd-mode 2>/dev/null || echo -)   язык: $(cat /etc/xmd-lang 2>/dev/null || echo -)"
echo "  вход:   F9/Shift в splash BBTK, flag \\boot\\xmd.flag, меню IceWM, команда xmd"
EOF
chmod 755 "$R/usr/local/bin/xmd-info"

# ---------- depmod для xmdrootfs (модулей нет — ядро общее, udev всё равно хочет базу) ----------
if [ -n "$KVER" ] && [ -x "$B/tools/kmod/usr/sbin/depmod" ]; then
  export LD_LIBRARY_PATH="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
  "$B/tools/kmod/usr/sbin/depmod" -b "$R" "$KVER" 2>/dev/null && echo "depmod xmdrootfs OK"
fi

echo "=== конфигурация XMD rootfs готова ==="
