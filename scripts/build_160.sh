#!/bin/bash
# build_160.sh — полная пересборка Kernelli OS 1.6.0 из deb-кеша.
# Экономия диска (в песочнице всего ~7 ГБ свободно):
#   * deb-кеш удаляется сразу после распаковки rootfs
#   * rootfs удаляется сразу после squashfs
#   * IMG строится ПЕРЕД ISO (IMG требует squashfs, ISO тоже — порядок не важен,
#     но IMG идёт первым, чтобы в конце не держать оба образа + squashfs)
set -e
cd /home/z/my-project
B=/home/z/my-project/build
R=$B/rootfs
S=/home/z/my-project/kernelli-os/scripts
export PKG_CONFIG_PATH="$B/hosttools/usr/lib/x86_64-linux-gnu/pkgconfig:$B/hosttools/usr/share/pkgconfig"
export PKG_CONFIG_SYSROOT_DIR="$B/hosttools"

echo "=== [1/11] hosttools (dev-заголовки для сборки) ==="
mkdir -p "$B/hosttools"
n=0
for d in "$B"/debs/*-dev_*.deb "$B"/debs/pkgconf_*.deb; do
  [ -e "$d" ] || continue
  dpkg-deb -x "$d" "$B/hosttools" 2>/dev/null && n=$((n+1))
done
echo "распаковано dev-пакетов: $n"

echo "=== [2/11] rootfs из deb-кеша ==="
bash "$S/rebuild_rootfs.sh" 2>&1 | tail -3
python3 "$S/fix_symlinks.py" 2>&1 | tail -1

echo "=== [3/11] ядро + модули + depmod ==="
rm -rf /tmp/limg && mkdir -p /tmp/limg
dpkg-deb -x "$B"/debs/linux-image-6.12.117+deb13-amd64_*.deb /tmp/limg
rm -rf "$R"/usr/lib/modules
mkdir -p "$R"/usr/lib/modules "$R"/boot "$B"/kernel
cp -a /tmp/limg/usr/lib/modules/6.12.117+deb13-amd64 "$R"/usr/lib/modules/
cp /tmp/limg/boot/vmlinuz-6.12.117+deb13-amd64 "$R"/boot/
cp /tmp/limg/boot/vmlinuz-6.12.117+deb13-amd64 "$B"/kernel/
cp /tmp/limg/boot/System.map-6.12.117+deb13-amd64 "$R"/boot/ 2>/dev/null || true
cp /tmp/limg/boot/config-6.12.117+deb13-amd64 "$R"/boot/ 2>/dev/null || true
export LD_LIBRARY_PATH="$B/tools/kmod/usr/lib/x86_64-linux-gnu"
"$B/tools/kmod/usr/sbin/depmod" -b "$R" 6.12.117+deb13-amd64
unset LD_LIBRARY_PATH
# memtest86+ для ISO (deb-кеш потом удалим — копируем в build/kernel)
MT=$(find /tmp/limg -name 'memtest86+x64.bin' -o -name 'memtest86+.bin' 2>/dev/null | head -1)
if [ -z "$MT" ]; then
  rm -rf /tmp/mt86 && mkdir -p /tmp/mt86
  dpkg-deb -x "$B"/debs/memtest86+_*.deb /tmp/mt86 2>/dev/null
  MT=$(find /tmp/mt86/boot -name 'memtest86+x64.bin' -o -name 'memtest86+.bin' | head -1)
fi
[ -n "$MT" ] && cp "$MT" "$B/kernel/memtest86+x64.bin" && echo "memtest86+: OK ($(du -h "$MT" | cut -f1))"

echo "=== [4/11] удаление deb-кеша (экономия ~650МБ) ==="
du -sh "$B/debs" | cut -f1
rm -rf "$B/debs"

echo "=== [5/11] initramfs (среда: overlay + /run/live/medium для Calamares) ==="
rm -f "$B/initrd.xz"
bash "$S/build_initramfs.sh" 2>&1 | tail -3
python3 "$S/mkinitramfs.py" 2>&1 | tail -2

echo "=== [6/11] локаль ru_RU.UTF-8 ==="
LP="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
I18NPATH="$R/usr/share/i18n" "$R/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2" \
  --library-path "$LP" "$R/usr/bin/localedef" --no-archive --prefix="$R" \
  -i ru_RU -f UTF-8 -c ru_RU.UTF-8
ls "$R/usr/lib/locale/ru_RU.utf8/" 2>/dev/null | head -2

echo "=== [7/11] кеш pixbuf/mime + иконки ==="
mkdir -p "$R"/usr/share/backgrounds "$R"/usr/share/icons
cp -f /home/z/my-project/upload/icon_tint2.png "$R/usr/share/pixmaps/icon_tint2.png" 2>/dev/null || true
python3 "$S/make_wallpaper.py" >/dev/null 2>&1 || true
[ -f "$R/usr/share/backgrounds/white.png" ] || python3 -c "from PIL import Image; Image.new('RGB',(1920,1080),(255,255,255)).save('$R/usr/share/backgrounds/white.png')"
bash "$S/make_pixbufcache.sh" 2>&1 | tail -1
export LD_LIBRARY_PATH="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
XDG_DATA_DIRS="$R/usr/share" "$R/usr/bin/update-mime-database" "$R/usr/share/mime" 2>/dev/null || true
unset LD_LIBRARY_PATH

echo "=== [8/11] сборка приложений (Xlib: xmd-services; GTK3: kernelli-settings) ==="
gcc -O2 -Wall $(pkgconf --cflags x11 xft 2>/dev/null || true) "$S/xmd/xmd-services.c" \
    -o "$R/usr/bin/xmd-services" \
    -L"$R/usr/lib/x86_64-linux-gnu" -L"$R/lib/x86_64-linux-gnu" \
    -Wl,-rpath-link,"$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu" \
    $(pkgconf --libs x11 xft 2>/dev/null || true)
echo "xmd-services: $(stat -c%s "$R/usr/bin/xmd-services") байт"
gcc -O2 -Wall $(pkgconf --cflags gtk+-3.0) "$S/settings_app160.c" \
    -o "$R/usr/bin/kernelli-settings" \
    -L"$R/usr/lib/x86_64-linux-gnu" -L"$R/lib/x86_64-linux-gnu" \
    -Wl,-rpath-link,"$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu" \
    $(pkgconf --libs gtk+-3.0)
echo "kernelli-settings: $(stat -c%s "$R/usr/bin/kernelli-settings") байт"

echo "=== [9/11] конфигурация (openbox/xfwm4, чёрная панель, Adwaita, apt, calamares) ==="
bash "$S/configure_rootfs.sh" 2>&1 | tail -2
bash "$S/install_xmd_config.sh" 2>&1 | tail -6
bash "$S/tune_speed.sh" 2>&1 | tail -1
bash "$S/branding.sh" 2>&1 | tail -3
bash "$S/calamares_config.sh" 2>&1 | tail -2
# обрезка тяжёлого перед squashfs (доки/man/лишние локали — не нужны в live)
rm -rf "$R/usr/share/doc" "$R/usr/share/man" "$R/usr/share/info" "$R/usr/share/gtk-doc" \
       "$R/usr/share/gnome-help" "$R/usr/share/help" 2>/dev/null || true
for d in "$R"/usr/share/locale/*/; do
  l=$(basename "$d")
  case "$l" in ru*|en*|C*|de*|fr*|es*) ;; *) rm -rf "$d" ;; esac
done
du -sh "$R" | cut -f1

echo "=== [10/11] squashfs (zstd-12) ==="
export PATH="$B/tools/bin/usr/bin:$B/tools/bin/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$B/tools/bin/usr/lib/x86_64-linux-gnu:$B/tools/bin/lib/x86_64-linux-gnu"
rm -f "$B/iso-root.squashfs"
mksquashfs "$R" "$B/iso-root.squashfs" -comp zstd -Xcompression-level 12 -b 1M -noappend -all-root -quiet
unset LD_LIBRARY_PATH
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
echo "squashfs: $(du -h "$B/iso-root.squashfs" | cut -f1)"
df -h / | tail -1

echo "=== [11/11] образы: xmd -> IMG -> ISO (rootfs/deb удалены — места хватает) ==="
rm -rf "$R"    # rootfs больше не нужна (всё в squashfs)
rm -rf "$B/hosttools" "$B/initramfs"   # тоже не нужны
bash "$S/build_xmd.sh" 2>&1 | tail -3
rm -rf "$B/xmdroot"    # temp от build_xmd
bash "$S/build_img.sh" 2>&1 | tail -4
bash "$S/build_iso.sh" 2>&1 | tail -3
rm -rf "$B/isotree" "$B/iso-cfg"

echo "=== ВСЁ СОБРАНО ==="
ls -la "$B/icelive.iso" "$B/icelive.img" "$B/iso-root.squashfs" "$B/xmd.squashfs" 2>/dev/null
df -h / | tail -1
