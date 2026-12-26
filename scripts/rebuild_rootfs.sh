#!/bin/bash
# Пересборка rootfs из deb-кеша: распаковка + dpkg status + системные каталоги
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R=$B/rootfs

# --- очистка бинарных деревьев; etc/home/root (конфиги) сохраняются ---
rm -rf "$R"/usr "$R"/var "$R"/lib "$R"/bin "$R"/sbin "$R"/boot \
       "$R"/dev "$R"/proc "$R"/sys "$R"/run "$R"/tmp "$R"/mnt "$R"/media

# --- инструментные пакеты в rootfs не кладём (они только для сборки) ---
EXCLUDE="busybox-static|xorriso|grub-common|grub-pc-bin|grub-efi-amd64-bin|mtools|squashfs-tools|^fdisk_|libisoburn1t64|libisofs6t64|libburn4t64|libjte2|libdevmapper1.02.1|linux-image-amd64_|linux-image-6.12|qemu-system|qemu-utils|seabios|ipxe-qemu|-dev_|-dev\.|gcc-14|cpp-14|binutils|g++|gfortran|linux-headers|libgtk-4-dev"

n=0; fail=0
for d in "$B"/debs/*.deb; do
  base=$(basename "$d")
  if echo "$base" | grep -qE "$EXCLUDE"; then continue; fi
  if ! dpkg-deb -x "$d" "$R" 2>/dev/null; then echo "FAIL: $base"; fail=$((fail+1)); continue; fi
  n=$((n+1))
  # каждые 40 пакетов подрезаем тяжёлое — пик использования диска ниже
  if [ $((n % 40)) -eq 0 ]; then
    rm -rf "$R/usr/share/doc" "$R/usr/share/man" "$R/usr/share/info" \
           "$R/usr/share/gtk-doc" "$R/usr/share/help" "$R/usr/share/gnome-help" 2>/dev/null
    find "$R/usr/share/locale" -maxdepth 1 -type d 2>/dev/null | \
      grep -vE '/(ru|en|C)(\.|$)' | grep -v 'locale"$' | xargs -r rm -rf 2>/dev/null
  fi
done
# второй проход: докачка упавших (место освободилось после подрезки)
for d in "$B"/debs/*.deb; do
  base=$(basename "$d")
  if echo "$base" | grep -qE "$EXCLUDE"; then continue; fi
  if ! dpkg-deb -x "$d" "$R" 2>/dev/null; then echo "RETRY-FAIL: $base"; fi
done
rm -rf "$R/usr/share/doc" "$R/usr/share/man" "$R/usr/share/info" \
       "$R/usr/share/gtk-doc" "$R/usr/share/help" "$R/usr/share/gnome-help" 2>/dev/null
find "$R/usr/share/locale" -maxdepth 1 -type d 2>/dev/null | \
  grep -vE '/(ru|en|C)(\.|$)' | grep -v 'locale"$' | xargs -r rm -rf 2>/dev/null
echo "распаковано пакетов: $n (ошибок: $fail)"

# --- dpkg status из метаданных debs ---
mkdir -p "$R"/var/lib/dpkg/{info,updates,triggers}
: > "$R"/var/lib/dpkg/status
for d in "$B"/debs/*.deb; do
  base=$(basename "$d")
  if echo "$base" | grep -qE "$EXCLUDE"; then continue; fi
  pkg=$(dpkg-deb -f "$d" Package)
  ver=$(dpkg-deb -f "$d" Version)
  arch=$(dpkg-deb -f "$d" Architecture)
  ins=$(dpkg-deb -f "$d" Installed-Size)
  {
    echo "Status: install ok installed"
    echo "Package: $pkg"
    echo "Version: $ver"
    echo "Architecture: $arch"
    echo "Installed-Size: $ins"
    echo
  } >> "$R"/var/lib/dpkg/status
done
echo "status пакетов: $(grep -c '^Package:' "$R"/var/lib/dpkg/status)"

# --- базовые системные каталоги ---
mkdir -p "$R"/{dev,proc,sys,run,tmp,mnt,media,root,home/user,opt,selinux,srv}
chmod 1777 "$R"/tmp
mkdir -p "$R"/var/{cache,log,spool/mail,lib/{dbus,systemd},empty}
mkdir -p "$R"/var/log/{apt,wtmp} 2>/dev/null || true
chmod 1777 "$R"/var/spool/mail 2>/dev/null || true
touch "$R"/var/log/{wtmp,btmp,lastlog,faillog}
chmod 664 "$R"/var/log/lastlog; chmod 660 "$R"/var/log/btmp 2>/dev/null || true
ln -sfn /run/systemd/resolve/stub-resolv.conf "$R"/etc/resolv.conf 2>/dev/null || true

echo "=== rootfs распакована ==="
