#!/bin/bash
# rebuild_all.sh — полная пересборка Kernelli OS из deb-кеша:
# rootfs -> ядро -> шрифты -> локаль -> иконки -> приложения -> конфиги ->
# initramfs -> squashfs -> ISO -> IMG -> icelive.zip
set -e
cd /home/z/my-project
B=/home/z/my-project/build
R=$B/rootfs
S=/home/z/my-project/scripts

echo "=== [1/9] rootfs из deb-кеша ==="
bash "$S/rebuild_rootfs.sh" 2>&1 | tail -4
python3 "$S/fix_symlinks.py"

echo "=== [2/9] ядро + модули + depmod ==="
rm -rf /tmp/limg && mkdir -p /tmp/limg
dpkg-deb -x "$B"/debs/linux-image-6.12.117+deb13-amd64_*.deb /tmp/limg
rm -rf "$R"/usr/lib/modules
mkdir -p "$R"/usr/lib/modules "$R"/boot
cp -a /tmp/limg/usr/lib/modules/6.12.117+deb13-amd64 "$R"/usr/lib/modules/
cp /tmp/limg/boot/vmlinuz-6.12.117+deb13-amd64 "$R"/boot/
cp /tmp/limg/boot/System.map-6.12.117+deb13-amd64 "$R"/boot/ 2>/dev/null || true
cp /tmp/limg/boot/config-6.12.117+deb13-amd64 "$R"/boot/ 2>/dev/null || true
export LD_LIBRARY_PATH="$B/tools/kmod/usr/lib/x86_64-linux-gnu"
"$B/tools/kmod/usr/sbin/depmod" -b "$R" 6.12.117+deb13-amd64
unset LD_LIBRARY_PATH

echo "=== [3/10] локаль ru_RU.UTF-8 ==="
mkdir -p "$B/loc-src"
dpkg-deb -x "$B"/debs/locales_*.deb "$B/loc-src"
gunzip -c "$B/loc-src/usr/share/i18n/charmaps/UTF-8.gz" > "$B/loc-src/charmap.UTF-8"
[ -f "$B/loc-src/i18n_redirect.so" ] || gcc -shared -fPIC -o "$B/loc-src/i18n_redirect.so" "$S/i18n_redirect.c" -ldl
LD_PRELOAD="$B/loc-src/i18n_redirect.so" localedef --no-archive --prefix="$R" \
  -i ru_RU -f "$B/loc-src/charmap.UTF-8" ru_RU.UTF-8 || true
ls "$R/usr/lib/locale/" | head -2

echo "=== [4/10] обои (белый стол), кеш pixbuf/mime ==="
mkdir -p "$R"/usr/share/backgrounds "$R"/usr/share/icons
cp -f /home/z/my-project/upload/icon_tint2.png "$R/usr/share/pixmaps/icon_tint2.png" 2>/dev/null || mkdir -p "$R/usr/share/pixmaps" && cp -f /home/z/my-project/upload/icon_tint2.png "$R/usr/share/pixmaps/icon_tint2.png"
python3 "$S/make_wallpaper.py"
bash "$S/make_pixbufcache.sh"
export LD_LIBRARY_PATH="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
XDG_DATA_DIRS="$R/usr/share" "$R/usr/bin/update-mime-database" "$R/usr/share/mime" || true
unset LD_LIBRARY_PATH

echo "=== [5/10] компиляция приложений (Xlib+Xft — реальный XMD) ==="
# dev-заголовки лежат в build/hosttools (dpkg-deb -x без root)
export PKG_CONFIG_PATH="$B/hosttools/usr/lib/x86_64-linux-gnu/pkgconfig:$B/hosttools/usr/share/pkgconfig"
gcc -O2 -Wall $(pkgconf --cflags x11 xft fontconfig) "$S/xmd/xmd-services.c" \
    -o "$R/usr/bin/xmd-services" $(pkgconf --libs x11 xft fontconfig)
echo "xmd-services собран: $(ls -la "$R/usr/bin/xmd-services" | awk '{print $5}') байт"
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

echo "=== [6/10] конфигурация (openbox+tint2+jgmenu, белая тема, русский) ==="
bash "$S/configure_rootfs.sh" 2>&1 | tail -2
bash "$S/install_xmd_config.sh" 2>&1 | tail -3
bash "$S/tune_speed.sh" 2>&1 | tail -1
bash "$S/branding.sh" 2>&1 | tail -2

echo "=== [7/10] initramfs ==="
if [ -f "$B/initrd.xz" ]; then
  echo "initrd.xz уже готов ($(du -h "$B/initrd.xz" | cut -f1)) — пропускаю пересборку"
else
  bash "$S/build_initramfs.sh" 2>&1 | tail -3
  python3 "$S/mkinitramfs.py"
fi

echo "=== [8a/10] squashfs rootfs ==="
export PATH="$B/tools/bin/usr/bin:$B/tools/bin/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$B/tools/bin/usr/lib/x86_64-linux-gnu:$B/tools/bin/lib/x86_64-linux-gnu"
rm -f "$B/iso-root.squashfs"
# zstd: декомпрессия в 5-10 раз быстрее xz — система отзывчивее на чтении squashfs
mksquashfs "$R" "$B/iso-root.squashfs" -comp zstd -Xcompression-level 12 -b 1M -noappend -all-root -quiet
unset LD_LIBRARY_PATH
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

echo "=== [8b/10] xmd.squashfs (XMD ROOT recovery: shell + исправление ошибок) ==="
bash "$S/build_xmd.sh" 2>&1 | tail -3

echo "=== [9/10] ISO + IMG ==="
bash "$S/build_iso.sh" 2>&1 | tail -2
bash "$S/build_img.sh" 2>&1 | tail -2

echo "=== ВСЁ СОБРАНО ==="
ls -la "$B/icelive.iso" "$B/icelive.img" "$B/initrd.xz" "$B/iso-root.squashfs"
