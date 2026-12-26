#!/bin/bash
# Конфигурация rootfs: X11 + IceWM + автологин + пейджер/пагинг + BBTK/XMD
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R=$B/rootfs
KVER=$(ls "$R/lib/modules" | head -1)
echo "kernel: $KVER"

# ---------- /etc/passwd, group, shadow из мастеров base-passwd ----------
if [ ! -f "$R/etc/passwd" ]; then
  cp "$R/usr/share/base-passwd/passwd.master" "$R/etc/passwd"
  cp "$R/usr/share/base-passwd/group.master" "$R/etc/group"
  awk -F: '{print $1":!:"$3":"$4":::::"}' "$R/etc/passwd" > "$R/etc/shadow"
  awk -F: '{print $1":::"}' "$R/etc/group" > "$R/etc/gshadow"
fi
chmod 644 "$R/etc/passwd" "$R/etc/group"; chmod 600 "$R/etc/shadow" "$R/etc/gshadow"
for g in video audio input render tty; do
  grep -q "^$g:" "$R/etc/group" && sed -i "s/^$g:\([^:]*\):\([^:]*\):$/$g:\1:\2:user/" "$R/etc/group"
done
grep -q '^user:' "$R/etc/passwd" || echo 'user:x:1000:1000:Live User:/home/user:/bin/bash' >> "$R/etc/passwd"
grep -q '^user:' "$R/etc/group" || echo 'user:x:1000:' >> "$R/etc/group"
grep -q '^user:' "$R/etc/shadow" || echo 'user:!:::::::' >> "$R/etc/shadow"
grep -q '^user:' "$R/etc/gshadow" || echo 'user::' >> "$R/etc/gshadow"
mkdir -p "$R/home/user" "$R/root"

# ---------- базовые /etc файлы ----------
printf 'icelive\n' > "$R/etc/hostname"
cat > "$R/etc/hosts" <<'EOF'
127.0.0.1       localhost
127.0.1.1       icelive
::1             localhost ip6-localhost ip6-loopback
EOF
cat > "$R/etc/nsswitch.conf" <<'EOF'
passwd:         files
group:          files
shadow:         files
gshadow:        files
hosts:          files dns
networks:       files
protocols:      files
services:       files
ethers:         files
rpc:            files
netgroup:       files
EOF
cat > "$R/etc/profile" <<'EOF'
# /etc/profile
if [ "$(id -u)" -eq 0 ]; then PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"; else PATH="/usr/local/bin:/usr/bin:/bin"; fi
export PATH
umask 022
if [ -d /etc/profile.d ]; then for i in /etc/profile.d/*.sh; do [ -r $i ] && . $i; done; unset i; fi
EOF
cat > "$R/etc/fstab" <<'EOF'
# live-система: корень — overlay, постоянных ФС нет
tmpfs   /tmp    tmpfs   defaults,nosuid,nodev,mode=1777 0 0
EOF
cat > "$R/etc/environment" <<'EOF'
LANG=C.UTF-8
EOF
cat > "$R/etc/default/locale" <<'EOF'
LANG=C.UTF-8
EOF
printf 'Etc/UTC\n' > "$R/etc/timezone"
ln -sf /usr/share/zoneinfo/Etc/UTC "$R/etc/localtime"
python3 -c "import uuid;open('$R/etc/machine-id','w').write(uuid.uuid4().hex)"
mkdir -p "$R/var/lib/dbus"
cp "$R/etc/machine-id" "$R/var/lib/dbus/machine-id"
mkdir -p "$R/etc/systemd/system.conf.d"
cat > "$R/etc/systemd/system.conf.d/live.conf" <<'EOF'
[Manager]
DefaultTimeoutStopSec=5s
EOF

# ---------- сеть: DHCP на всех интерфейсах ----------
mkdir -p "$R/etc/systemd/network"
cat > "$R/etc/systemd/network/80-dhcp.network" <<'EOF'
[Match]
Name=en* eth* wl*

[Network]
DHCP=yes
EOF
mkdir -p "$R/etc/systemd/system/multi-user.target.wants"
ln -sf /usr/lib/systemd/system/systemd-networkd.service "$R/etc/systemd/system/multi-user.target.wants/systemd-networkd.service"
ln -sf /usr/lib/systemd/system/systemd-resolved.service "$R/etc/systemd/system/multi-user.target.wants/systemd-resolved.service"
rm -f "$R/etc/resolv.conf"
# DNS: если resolved есть в rootfs — stub; иначе DNS пишет networkd
if [ -e "$R/usr/lib/systemd/systemd-resolved" ]; then
  ln -s /run/systemd/resolve/stub-resolv.conf "$R/etc/resolv.conf"
else
  ln -s /run/systemd/netif/resolv.conf "$R/etc/resolv.conf"
fi

for m in systemd-firstboot systemd-pcrlock systemd-pcrmachine; do
  ln -sf /dev/null "$R/etc/systemd/system/$m.service"
done

# ---------- getty tty1: автологин user ----------
mkdir -p "$R/etc/systemd/system/getty@tty1.service.d"
cat > "$R/etc/systemd/system/getty@tty1.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin user --noclear %I $TERM
EOF
mkdir -p "$R/etc/systemd/system/getty.target.wants"
ln -sf /usr/lib/systemd/system/getty@tty1.service "$R/etc/systemd/system/getty.target.wants/getty@tty1.service"

mkdir -p "$R/etc/systemd/system/serial-getty@ttyS0.service.d"
cat > "$R/etc/systemd/system/serial-getty@ttyS0.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin user --noclear %I 115200,38400,9600 $TERM
EOF
ln -sf /usr/lib/systemd/system/serial-getty@.service "$R/etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service"

# ---------- автодиагностика на serial (boot-тесты) ----------
cat > "$R/etc/systemd/system/serial-diag.service" <<'EOF'
[Unit]
Description=Serial diagnostics dump (live build)
After=multi-user.target getty@tty1.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'sleep 75; { echo "=== DIAG START ==="; echo "--- ps:"; ps ax | grep -vE "kworker|rcu_|ksoftirq|idle_inject|cpuhp|kdevtmpfs|kauditd|khungtaskd|oom_reaper|migration|irq|scsi|nvme|jbd2|ext4|kblockd|writeback|kcompactd|ksmd|systemd-journal" | head -32; echo "--- X socket:"; ls -la /tmp/.X11-unix/ 2>&1; echo "--- tint2.log:"; cat /tmp/tint2.log 2>&1; echo "--- pcmanfm.log:"; cat /tmp/pcmanfm.log 2>&1; echo "--- Xorg tail:"; tail -30 /var/log/Xorg.0.log 2>&1; echo "--- journal tail:"; journalctl -b --no-pager | tail -30; echo "=== DIAG END ==="; } > /dev/ttyS0 2>&1'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
ln -sf ../serial-diag.service "$R/etc/systemd/system/multi-user.target.wants/serial-diag.service"

# ---------- подготовка /home/user ----------
cat > "$R/etc/systemd/system/userhome.service" <<'EOF'
[Unit]
Description=Prepare live user home
DefaultDependencies=no
After=systemd-tmpfiles-setup.service
Before=sysinit.target getty@tty1.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'mkdir -p /home/user; chown -R 1000:1000 /home/user; chmod 755 /home/user'

[Install]
WantedBy=sysinit.target
EOF
mkdir -p "$R/etc/systemd/system/sysinit.target.wants"
ln -sf ../userhome.service "$R/etc/systemd/system/sysinit.target.wants/userhome.service"

# ---------- sudo ----------
mkdir -p "$R/etc/sudoers.d"
rm -f "$R/etc/sudoers.d/live"
echo 'user ALL=(ALL:ALL) NOPASSWD:ALL' > "$R/etc/sudoers.d/live"
chmod 0440 "$R/etc/sudoers.d/live"

# ---------- PAM ----------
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
cat > "$R/etc/pam.d/common-session-noninteractive" <<'EOF'
session [default=1]                     pam_permit.so
session requisite                       pam_deny.so
session required                        pam_permit.so
session required                        pam_unix.so
EOF
cat > "$R/etc/pam.d/common-password" <<'EOF'
password        [success=1 default=ignore]      pam_unix.so obscure yescrypt
password        requisite                       pam_deny.so
password        required                        pam_permit.so
EOF

# ---------- DRM-модуль QEMU stdvga ----------
mkdir -p "$R/etc/modules-load.d"
echo bochs > "$R/etc/modules-load.d/bochs.conf"

# ---------- пользователь: профиль без startx (сессией управляет xmd-x.service) ----------
cat > "$R/home/user/.bash_profile" <<'EOF'
[ -r "$HOME/.bashrc" ] && . "$HOME/.bashrc"
EOF
cat > "$R/home/user/.bashrc" <<'EOF'
export PS1='\u@\h:\w\$ '
alias ls='ls --color=auto'
alias ll='ls -l'
EOF
cat > "$R/home/user/.xinitrc" <<'EOF'
#!/bin/sh
[ -f "$HOME/.Xresources" ] && xrdb -merge "$HOME/.Xresources"
xsetroot -cursor_name left_ptr -solid "#2e3440"
sudo sh -c 'echo ICEWM_STARTED > /dev/console' 2>/dev/null
# тестовый режим: testapps=1 — автозапуск просмотрщика служб XMD
if grep -qs 'testapps=1' /proc/cmdline; then
  ( sleep 3; /usr/bin/xmd-services ) >/dev/null 2>&1 &
fi
exec icewm-session 2>/dev/null || exec icewm
EOF
chmod +x "$R/home/user/.xinitrc"
cat > "$R/home/user/.Xresources" <<'EOF'
XTerm*faceName: DejaVu Sans Mono
XTerm*faceSize: 11
XTerm*scrollBar: true
XTerm*rightScrollBar: true
XTerm*background: #2e3440
XTerm*foreground: #d8dee9
EOF

# ---------- IceWM: пейджер, пагинг, меню ----------
mkdir -p "$R/home/user/.icewm"
cat > "$R/home/user/.icewm/preferences" <<'EOF'
# Рабочие столы и пейджер
Workspaces="1 2 3 4"
TaskBarShowWorkspaces=1
TaskBarShowWindows=1
TaskBarShowShowDesktopButton=1
TaskBarShowClock=1
TaskBarShowTray=1
TaskBarKeepOnTop=1

# Пагинг: переключение при движении мыши к краю экрана
EdgeSwitch=1
ContinuousEdgeSwitch=1
EdgeSwitchDelay=500
HorizontalEdgeSwitch=1
VerticalEdgeSwitch=1

# Быстрый переключатель окон (Alt+Tab)
QuickSwitch=1
QuickSwitchHorizontal=1

# Внешний вид
DesktopBackgroundColor="#2e3440"
TimeFormat="%H:%M"
DateFormat="%d.%m.%Y"
EOF
cat > "$R/home/user/.icewm/keys" <<'EOF'
# Пагинг по рабочим столам
key "Ctrl+Alt+Right"      workspaceRight
key "Ctrl+Alt+Left"       workspaceLeft
key "Ctrl+Alt+Down"       workspaceDown
key "Ctrl+Alt+Up"         workspaceUp
key "Ctrl+Alt+End"        workspaceLast
key "Ctrl+Alt+Home"       workspaceFirst
key "Mod4+Right"          workspaceRight
key "Mod4+Left"           workspaceLeft
key "Mod4+1"              workspace1
key "Mod4+2"              workspace2
key "Mod4+3"              workspace3
key "Mod4+4"              workspace4

# Терминал и приложения
key "Ctrl+Alt+t"          xterm
key "Ctrl+Alt+f"          pcmanfm
key "Ctrl+Alt+s"          xmd-services
key "Ctrl+Alt+Delete"     logoutconfirm

# Управление окнами
key "Alt+F4"              close
key "Alt+F9"              minimize
key "Alt+F10"             maximize
EOF
cat > "$R/home/user/.icewm/menu" <<'EOF'
prog "Терминал" "/usr/share/icons/xmd/xterm_32x32.png" xterm
prog "Файловый менеджер" "/usr/share/icons/xmd/folder_32x32.png" pcmanfm
prog "Браузер (Netsurf)" "/usr/share/icons/xmd/gnome_32x32.png" netsurf-gtk
prog "Редактор (nano)" "/usr/share/icons/xmd/file_32x32.png" xterm -e nano
prog "Монитор (htop)" "/usr/share/icons/xmd/xload_32x32.png" xterm -e htop
separator
prog "Службы системы (XMD)" "/usr/share/icons/xmd/applications-system.png" xmd-services
separator
menu "Система" folder {
  prog "Информация о дисках" "" xterm -e df -h
  prog "Процессы" "" xterm -e ps aux
  prog "Перезагрузка в XMD (recovery)" "/usr/share/icons/xmd/shutdown_32x32.png" sudo /usr/local/bin/xmd recovery
}
EOF

mkdir -p "$R/root/.icewm"
cp "$R/home/user/.icewm/preferences" "$R/root/.icewm/" 2>/dev/null || true

# ---------- depmod для rootfs ----------
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
if [ -x "$B/tools/kmod/usr/sbin/depmod" ]; then
  export LD_LIBRARY_PATH="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
  "$B/tools/kmod/usr/sbin/depmod" -b "$R" "$KVER"
  echo "depmod rootfs OK"
fi

echo "=== конфигурация rootfs готова ==="
