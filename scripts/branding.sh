#!/bin/bash
# branding.sh — ОС называет себя Kernelli OS (не Debian) на всех уровнях идентичности:
#   os-release, issue, issue.net, motd, lsb-release, dpkg-origins, hostname, GECOS.
# /etc/debian_version сохраняется (служебный файл apt/установщиков, имя не раскрывает).
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R=$B/rootfs

# ---------- 1. os-release (Debian: /etc/os-release -> ../usr/lib/os-release) ----------
cat > "$R/usr/lib/os-release" <<'EOF'
NAME="Kernelli OS"
VERSION="1.6.1 (trixie)"
VERSION_ID="1.6.1"
VERSION_CODENAME=trixie
ID=kernelli
ID_LIKE=debian
PRETTY_NAME="Kernelli OS 1.6.1"
ANSI_COLOR="1;36"
HOME_URL="https://github.com/lakky-os/kernelli-os"
EOF
[ -L "$R/etc/os-release" ] || cp "$R/usr/lib/os-release" "$R/etc/os-release"

# ---------- 2. issue / issue.net / motd ----------
printf 'Kernelli OS 1.6.1 \\n \\l\n\n' > "$R/etc/issue"
printf 'Kernelli OS 1.6.1 \\n\n'      > "$R/etc/issue.net"
cat > "$R/etc/motd" <<'EOF'
Kernelli OS 1.6.1 (live)
X11: Openbox/XFWM4 + tint2 + jgmenu. Настройки: kernelli-settings.
apt работает: apt-get update && apt-get install <пакет>.
EOF

# ---------- 3. lsb-release (если пакет не ставился — создаём сами) ----------
if [ ! -f "$R/etc/lsb-release" ]; then
cat > "$R/etc/lsb-release" <<'EOF'
DISTRIB_ID=KernelliOS
DISTRIB_RELEASE=1.6.1
DISTRIB_CODENAME=trixie
DISTRIB_DESCRIPTION="Kernelli OS 1.6.1"
EOF
fi

# ---------- 4. dpkg origins: вендор Kernelli OS (apt/dpkg считают ОС своей) ----------
mkdir -p "$R/etc/dpkg/origins"
cat > "$R/etc/dpkg/origins/kernelli" <<'EOF'
Vendor: Kernelli OS
Bugs: https://kernelli.os/bugs
EOF
ln -sfn kernelli "$R/etc/dpkg/origins/default"

# ---------- 5. hostname + hosts ----------
printf 'kernelli\n' > "$R/etc/hostname"
if [ -f "$R/etc/hosts" ]; then
  sed -i 's/^127\.0\.1\.1.*/127.0.1.1       kernelli/' "$R/etc/hosts"
  grep -q '127.0.1.1' "$R/etc/hosts" || echo -e '127.0.1.1\tkernelli' >> "$R/etc/hosts"
fi

# ---------- 6. GECOS пользователя ----------
sed -i 's/^\(user:x:1000:1000:\)[^:]*:/\1Kernelli OS User:/' "$R/etc/passwd"

# ---------- 7. проверка ----------
echo "=== брендинг Kernelli OS применён ==="
grep -E '^(NAME|PRETTY_NAME|ID)=' "$R/usr/lib/os-release"
echo "hostname: $(cat "$R/etc/hostname")"
echo "vendor:   $(cat "$R/etc/dpkg/origins/default")"
grep '^user:' "$R/etc/passwd"
head -1 "$R/etc/issue"
