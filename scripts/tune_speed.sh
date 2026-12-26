#!/bin/bash
# tune_speed.sh — отзывчивость и скорость (v1.1):
#  1) sysctl: меньше своппинга, агрессивнее кеш VFS, реже flush
#  2) zram: сжатый swap в RAM (lz4/zstd) — не виснет при нехватке памяти
#  3) udev: планировщик I/O "none" (flash/SSD/виртуалка — без лишней очереди)
#  4) GTK: без a11y-моста (atk-bridge) и лишних модулей — быстрый старт приложений
#  5) journald: volatile, маленький — меньше записи
#  6) маскировка фоновых таймеров (apt-daily и пр.) — ничто не отвлекает CPU
#  7) systemd: DefaultEnvironment для X-сессии, низкие таймауты
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R=$B/rootfs

# ---------- 1. sysctl ----------
mkdir -p "$R/etc/sysctl.d"
cat > "$R/etc/sysctl.d/99-speed.conf" <<'EOF'
# Kernelli OS: отзывчивость и скорость
vm.swappiness = 10
vm.vfs_cache_pressure = 50
vm.dirty_writeback_centisecs = 6000
vm.dirty_expire_centisecs = 6000
kernel.sched_autogroup_enabled = 1
kernel.numa_balancing = 0
fs.file-max = 131072
EOF

# ---------- 2. zram swap ----------
mkdir -p "$R/usr/local/sbin" "$R/etc/systemd/system"
cat > "$R/usr/local/sbin/zram-setup.sh" <<'EOF'
#!/bin/sh
# zram: сжатый swap в RAM. Размер — 50% MemTotal, сжатие zstd (быстрое).
modprobe zram 2>/dev/null || exit 0
z="/dev/$(ls /sys/block | grep -m1 '^zram' 2>/dev/null)"
[ -n "$z" ] && [ -e "$z" ] || exit 0
devn=$(basename "$z")
echo zstd > "/sys/block/$devn/comp_algorithm" 2>/dev/null || echo lz4 > "/sys/block/$devn/comp_algorithm" 2>/dev/null
memkb=$(awk '/MemTotal/{print $2}' /proc/meminfo)
echo "$(( memkb / 2 ))K" > "/sys/block/$devn/disksize" 2>/dev/null || exit 0
mkswap "$z" >/dev/null 2>&1
swapon -p 10 "$z" 2>/dev/null
EOF
chmod 755 "$R/usr/local/sbin/zram-setup.sh"

cat > "$R/etc/systemd/system/zram-setup.service" <<'EOF'
[Unit]
Description=Сжатый zram swap (Kernelli OS: скорость и устойчивость к нехватке памяти)
After=systemd-modules-load.service
Before=multi-user.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/zram-setup.sh
[Install]
WantedBy=multi-user.target
EOF
ln -sfn ../zram-setup.service "$R/etc/systemd/system/multi-user.target.wants/zram-setup.service"

# ---------- 3. планировщик I/O ----------
mkdir -p "$R/etc/udev/rules.d"
cat > "$R/etc/udev/rules.d/60-io-scheduler.rules" <<'EOF'
# flash/SSD/виртуальные диски: планировщик "none" — минимальная латентность
ACTION=="add|change", KERNEL=="sd[a-z]|vd[a-z]|nvme[0-9]*n[0-9]*|mmcblk[0-9]", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="none"
ACTION=="add|change", KERNEL=="sd[a-z]|vd[a-z]|nvme[0-9]*n[0-9]*|mmcblk[0-9]", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="mq-deadline"
EOF

# ---------- 4. GTK: без лишних модулей и a11y ----------
mkdir -p "$R/etc/systemd/system.conf.d"
cat > "$R/etc/systemd/system.conf.d/speed.conf" <<'EOF'
[Manager]
DefaultEnvironment=GTK_MODULES= GTK_A11Y=none GSK_RENDERER=gl
DefaultTimeoutStopSec=3s
DefaultTimeoutStartSec=30s
EOF
# и в сессиях X (на случай прямого startx)
for x in "$R/root/.xinitrc" "$R/home/user/.xinitrc"; do
  [ -f "$x" ] && grep -qs "GTK_A11Y" "$x" || sed -i 's|^export XCURSOR_THEME=Adwaita|export XCURSOR_THEME=Adwaita\nexport GTK_MODULES=\nexport GTK_A11Y=none|' "$x"
done

# ---------- 5. journald: volatile, маленький ----------
mkdir -p "$R/etc/systemd/journald.conf.d"
cat > "$R/etc/systemd/journald.conf.d/live.conf" <<'EOF'
[Journal]
Storage=volatile
RuntimeMaxUse=16M
Compress=no
SyncIntervalSec=60
EOF

# ---------- 6. фоновые таймеры под маску ----------
mkdir -p "$R/etc/systemd/system"
for t in apt-daily.timer apt-daily-upgrade.timer apt-daily.service apt-daily-upgrade.service \
         e2scrub_all.timer fstrim.timer man-db.timer logrotate.timer dpkg-db-backup.timer \
         e2scrub_reap.service systemd-timesyncd.service; do
  ln -sfn /dev/null "$R/etc/systemd/system/$t"
done

# ---------- 7. тёмные пути: ldconfig маскирован уже, добавим earlyoom-подобный guard ----------
# при исчерпании памяти zram+OOM-killer решают; никакого лишнего демона не заводим.

echo "=== tune_speed: применено ==="
for f in etc/sysctl.d/99-speed.conf usr/local/sbin/zram-setup.sh \
         etc/systemd/system/zram-setup.service etc/udev/rules.d/60-io-scheduler.rules \
         etc/systemd/system.conf.d/speed.conf etc/systemd/journald.conf.d/live.conf; do
  [ -e "$R/$f" ] && echo "OK  $f" || echo "НЕТ $f"
done
