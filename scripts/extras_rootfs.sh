#!/bin/bash
# Интеграция в rootfs: иконки GNOME, xmd CLI, GTK4-приложение служб, Xlib-панель recovery
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R=$B/rootfs
X=$B/xmdrootfs
S="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
XS=$S/xmd

mkdir -p "$R/usr/share/icons/xmd" "$R/usr/local/bin" "$R/usr/bin" "$R/usr/share/applications"
mkdir -p "$X/usr/local/bin"

# ---------- 1. шестерёнки из GNOME (gnome-icon-theme / adwaita) ----------
GEARS=""
for d in "$B/debs/gnome-icon-theme_"*.deb; do [ -e "$d" ] || continue
  tmp=$(mktemp -d); dpkg-deb -x "$d" "$tmp"
  GEARS=$(find "$tmp/usr/share/icons" \( -name "applications-system.png" -o -name "preferences-system.png" \) 2>/dev/null | sort | tail -1)
  [ -n "$GEARS" ] && break || rm -rf "$tmp"
done
if [ -z "$GEARS" ]; then
  python3 - "$B" <<'PY'
import sys, os, urllib.request
b = sys.argv[1]
pkgs = {}; cur = {}
for line in open(b + "/Packages", encoding="utf-8", errors="replace"):
    line = line.rstrip("\n")
    if not line:
        if cur.get("Package"): pkgs.setdefault(cur["Package"], cur); cur = {}
        continue
    if line[0] in " \t": continue
    if ":" in line:
        k, v = line.split(":", 1); cur[k.strip()] = v.strip()
if cur.get("Package"): pkgs.setdefault(cur["Package"], cur)
st = pkgs["gnome-icon-theme"]
fn = os.path.basename(st["Filename"])
urllib.request.urlretrieve("https://deb.debian.org/debian/" + st["Filename"], os.path.join(b, "debs", fn))
print("скачан", fn)
PY
  d=$(ls "$B"/debs/gnome-icon-theme_*.deb | head -1)
  tmp=$(mktemp -d); dpkg-deb -x "$d" "$tmp"
  GEARS=$(find "$tmp/usr/share/icons" \( -name "applications-system.png" -o -name "preferences-system.png" \) 2>/dev/null | sort | tail -1)
fi
if [ -n "$GEARS" ]; then
  cp "$GEARS" "$R/usr/share/icons/xmd/applications-system.png"
  echo "шестерёнки: $GEARS -> applications-system.png ($(stat -c%s "$GEARS") байт)"
else
  echo "!! шестерёнки не найдены"
  exit 1
fi

# ---------- 2. K-логотип ----------
cp "$S/bbtk/k_logo_256.png" "$R/usr/share/icons/xmd/k-logo.png"
cp "$S/bbtk/k_logo_256.png" "$X/usr/share/icons/xmd/k-logo.png" 2>/dev/null || mkdir -p "$X/usr/share/icons/xmd" && cp "$S/bbtk/k_logo_256.png" "$X/usr/share/icons/xmd/k-logo.png"

# ---------- 3. иконки IceWM из icons.rar ----------
if command -v unrar >/dev/null 2>&1 && [ -f "$KERNELLI_UPLOAD"/icons.rar ]; then
  t=$(mktemp -d)
  unrar x -y "$KERNELLI_UPLOAD"/icons.rar "$t/" >/dev/null 2>&1
  for n in xterm folder gnome file xload shutdown settings programs; do
    f="$t/icons/${n}_32x32.xpm"
    [ -e "$f" ] && cp "$f" "$R/usr/share/icons/xmd/"
  done
  rm -rf "$t"
  echo "иконки IceWM скопированы"
fi

# ---------- 4. xmd CLI в обычную систему ----------
cat > "$R/usr/local/bin/xmd" <<'EOF'
#!/bin/bash
# XMD — управление режимом восстановления (Bridge To Bootloader To Kernel)
case "${1:-status}" in
  status)
    MODE="$(cat /proc/cmdline 2>/dev/null | tr ' ' '\n' | grep -o 'xmd=[a-z]*' | head -1)"
    if [ -n "$MODE" ]; then
      echo "XMD: активен режим recovery (${MODE#xmd=}); корень — XMD ROOT (только чтение)"
    else
      echo "XMD: обычный режим; XMD ROOT доступен: F9/Shift в splash BBTK, 'xmd recovery', меню IceWM"
    fi ;;
  recovery|reboot-recovery)
    echo "XMD: перезагрузка в recovery..."
    /usr/local/bin/xmd-reboot || { echo "не удалось поставить флаг на ESP"; exit 1; }
    systemctl --force reboot ;;
  shell) echo "используйте: xmd recovery (или F9/Shift в splash BBTK)" ;;
  help|*) echo "XMD: команды — status | recovery | help" ;;
esac
EOF
chmod 755 "$R/usr/local/bin/xmd"

cat > "$R/usr/local/bin/xmd-reboot" <<'EOF'
#!/bin/bash
# Ставит одноразовый флаг \boot\xmd.flag на ESP (BBTK прочитает и загрузит XMD)
found=0
for dev in $(lsblk -rno NAME,FSTYPE 2>/dev/null | awk '$2=="vfat"{print "/dev/"$1}'); do
  m=$(mktemp -d)
  if mount -o rw "$dev" "$m" 2>/dev/null; then
    if [ -e "$m/efi/boot/bootx64.efi" ] || [ -e "$m/boot/vmlinuz" ]; then
      date > "$m/boot/xmd.flag" 2>/dev/null || echo recovery > "$m/boot/xmd.flag"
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

# ---------- 5. GTK4-приложение служб ----------
export PKG_CONFIG_LIBDIR="$B/tools/gtk4dev/usr/lib/x86_64-linux-gnu/pkgconfig:$B/tools/gtk4dev/usr/share/pkgconfig:$B/tools/gtk4dev/usr/lib/pkgconfig"
export PKG_CONFIG_SYSROOT_DIR="$B/tools/gtk4dev"
PKGC="$B/tools/bin/usr/bin/pkgconf"
[ -x "$PKGC" ] || PKGC=pkgconf
echo "=== компиляция xmd-services (GTK4) ==="
gcc -O2 $( "$PKGC" --cflags gtk4 ) "$XS/xmd-services.c" -o "$R/usr/bin/xmd-services" \
    $( "$PKGC" --libs gtk4 ) -L"$B/tools/gtk4dev/usr/lib/x86_64-linux-gnu" 2>&1 | tail -3
ls -la "$R/usr/bin/xmd-services"

# ---------- 6. Xlib-панель для recovery ----------
echo "=== компиляция xmd-panel (Xlib) ==="
gcc -O2 -I"$B/tools/x11dev/usr/include" -I"$XS" \
    "$XS/xmd-panel.c" -o "$X/usr/local/bin/xmd-panel" \
    -L"$X/usr/lib/x86_64-linux-gnu" -lX11 2>&1 | tail -3
ls -la "$X/usr/local/bin/xmd-panel"

# ---------- 7. .desktop ----------
cat > "$R/usr/share/applications/xmd-services.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Службы системы (XMD)
Comment=Просмотр служб: X11, IceWM, XMD и systemd
Exec=xmd-services
Icon=/usr/share/icons/xmd/applications-system.png
Terminal=false
Categories=System;
EOF

# ---------- 8. шрифты для recovery (xterm в X) ----------
for p in xfonts-base fonts-dejavu-core; do
  d=$(ls "$B"/debs/${p}_*.deb 2>/dev/null | head -1)
  [ -n "$d" ] && dpkg-deb -x "$d" "$X" && echo "$p -> xmdrootfs" || echo "нет deb: $p"
done

echo "=== интеграция готова ==="
