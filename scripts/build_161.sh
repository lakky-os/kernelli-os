#!/bin/bash
# build_161.sh — Kernelli OS 1.6.1: сборка гибридного ISO (GRUB BIOS+UEFI).
# BBTK, IMG и XMD-Recovery убраны (в прошлом); собирается ТОЛЬКО ISO.
#
# Скрипт идемпотентен: уже готовые шаги (rootfs, ядро, initramfs, локаль)
# пропускаются. Полная сборка с нуля:
#   make deps     — установить зависимости хоста
#   make fetch    — скачать deb-кеш Debian trixie
#   make          — собрать ISO (этот скрипт)
#   make run      — запустить ISO в QEMU
#
# Переменные окружения:
#   KERNELLI_BUILD — рабочая папка (по умолчанию <репозиторий>/build)
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R="$B/rootfs"
S="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"   # скрипты из репозитория
export KERNELLI_BUILD="$B"
export KERNELLI_UPLOAD="${KERNELLI_UPLOAD:-$(dirname "$ROOT_GUESS")/upload}"
export KERNELLI_WALLPAPERS="${KERNELLI_WALLPAPERS:-$ROOT_GUESS/wallpapers}"
DEBS="$B/debs"

mkdir -p "$B"

echo "=== [1/9] инструменты хоста из deb-кеша (mksquashfs/xorriso/grub) ==="
if [ ! -x "$B/tools/bin/usr/bin/mksquashfs" ]; then
  bash "$S/restore_tools.sh"
else
  echo "tools: OK"
fi

echo "=== [2/9] dev-заголовки для сборки приложений (hosttools) ==="
PREBUILT="$B/apps-prebuilt"
if [ -x "$PREBUILT/kernelli-settings" ] && [ -x "$PREBUILT/xmd-services" ]; then
  echo "hosttools: ПРОПУСК (приложения уже собраны в $PREBUILT)"
else
  if [ ! -d "$B/hosttools/usr/include/gtk-3.0" ]; then
    mkdir -p "$B/hosttools"
    n=0
    for d in "$DEBS"/*-dev_*.deb "$DEBS"/pkgconf_*.deb; do
      [ -e "$d" ] || continue
      dpkg-deb -x "$d" "$B/hosttools" 2>/dev/null && n=$((n+1))
    done
    echo "распаковано dev-пакетов: $n"
    RT="libgtk-3-0t64 libatk1.0-0t64 libatspi2.0-0t64 libpango-1.0-0 libpangocairo-1.0-0 \
libpangoft2-1.0-0 libharfbuzz0b libcairo2 libcairo-gobject2 libgdk-pixbuf-2.0-0 \
libglib2.0-0t64 libpixman-1-0 libpng16-16t64 libfreetype6 libfontconfig1 libexpat1 \
libbrotli1 libgraphite2 libthai0 libthai-data libdatrie1 libxcb1 libx11-6 libxext6 \
libxrender1 libxi6 libxrandr2 libxcursor1 libxcomposite1 libxdamage1 libxfixes3 \
libxinerama1 libxkbcommon0 libwayland-client0 libcloudproviders0 libjpeg62-turbo \
libtiff6 libwebpdemux2 libwebpmux3 libwebp7 libxml2 libdeflate0 libjbig0 liblerc4 \
libsharpyuv0 libzstd1 liblzma5 libffi8 libpcre2-8-0 libmount1 libselinux1 libblkid1 \
libcap2 libgcrypt20 liblz4-1 libsystemd0 libdbus-1-3 libepoxy0 libxau6 libxdmcp6 \
libfribidi0 libgpg-error0 libbz2-1.0 libudev1 libuuid1 libidn2-0 libunistring5 \
libhogweed6t64 libnettle8t64 libtasn1-6 libgnutls30t64 libxxf86vm1 libxcb-shm0 \
libxcb-render0 libxcb-xfixes0 libxcb-shape0 libxkbfile1 libice6 libsm6 \
libatspi2.0-dev libdbus-1-dev libsystemd-dev"
    for p in $RT; do
      d=$(ls "$DEBS"/${p}_*.deb 2>/dev/null | head -1)
      [ -n "$d" ] && dpkg-deb -x "$d" "$B/hosttools" 2>/dev/null
    done
    echo "hosttools: runtime-библиотеки GTK3 unpacked"
  else
    echo "hosttools: OK"
  fi
  export PKG_CONFIG_PATH="$B/hosttools/usr/lib/x86_64-linux-gnu/pkgconfig:$B/hosttools/usr/lib/pkgconfig:$B/hosttools/usr/share/pkgconfig"
  export PKG_CONFIG_SYSROOT_DIR="$B/hosttools"
fi

echo "=== [3/9] rootfs из deb-кеша ==="
if [ ! -x "$R/usr/bin/xfwm4" ]; then
  bash "$S/rebuild_rootfs.sh" 2>&1 | tail -3
  python3 "$S/fix_symlinks.py" 2>&1 | tail -1
else
  echo "rootfs: OK ($(du -sh "$R" 2>/dev/null | cut -f1))"
fi

echo "=== [4/9] ядро 6.12.117 + модули + memtest86+ ==="
if [ ! -d "$R/usr/lib/modules" ] || [ ! -f "$B/kernel/vmlinuz-6.12.117+deb13-amd64" ]; then
  rm -rf /tmp/limg && mkdir -p /tmp/limg
  dpkg-deb -x "$DEBS"/linux-image-6.12.117+deb13-amd64_*.deb /tmp/limg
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
fi
# memtest86+ (реальный тест ОЗУ в меню GRUB)
MT="$B/kernel/memtest86+x64.bin"
if [ ! -f "$MT" ]; then
  rm -rf /tmp/mt86 && mkdir -p /tmp/mt86
  dpkg-deb -x "$DEBS"/memtest86+_*.deb /tmp/mt86 2>/dev/null || true
  SRCT=$(find /tmp/mt86 /tmp/limg -name 'memtest86+x64.bin' -o -name 'memtest86+.bin' 2>/dev/null | head -1)
  [ -n "$SRCT" ] && cp "$SRCT" "$MT" && echo "memtest86+: OK ($(du -h "$MT" | cut -f1))"
fi
[ -f "$MT" ] || echo "!! memtest86+ не найден в deb-кеше (пункт меню GRUB будет пропущен)"

echo "=== [5/9] initramfs (overlay + /run/live/medium для Calamares) ==="
if [ ! -f "$B/initrd.xz" ]; then
  rm -f "$B/initrd.xz"
  bash "$S/build_initramfs.sh" 2>&1 | tail -3
  python3 "$S/mkinitramfs.py" 2>&1 | tail -2
else
  echo "initramfs: OK ($(du -h "$B/initrd.xz" | cut -f1))"
fi

echo "=== [6/9] локаль ru_RU.UTF-8 ==="
if [ ! -d "$R/usr/lib/locale/ru_RU.utf8" ]; then
  LP="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
  I18NPATH="$R/usr/share/i18n" "$R/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2" \
    --library-path "$LP" "$R/usr/bin/localedef" --no-archive --prefix="$R" \
    -i ru_RU -f UTF-8 -c ru_RU.UTF-8
  ls "$R/usr/lib/locale/ru_RU.utf8/" 2>/dev/null | head -2
else
  echo "локаль: OK"
fi

echo "=== [7/9] обои + кеши pixbuf/mime ==="
mkdir -p "$R"/usr/share/backgrounds "$R"/usr/share/icons
python3 "$S/make_wallpaper.py" >/dev/null 2>&1 || true
[ -f "$R/usr/share/backgrounds/white.png" ] || python3 -c "from PIL import Image; Image.new('RGB',(1920,1080),(255,255,255)).save('$R/usr/share/backgrounds/white.png')"
bash "$S/make_pixbufcache.sh" 2>&1 | tail -1
export LD_LIBRARY_PATH="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
XDG_DATA_DIRS="$R/usr/share" "$R/usr/bin/update-mime-database" "$R/usr/share/mime" 2>/dev/null || true
unset LD_LIBRARY_PATH

echo "=== [8/9] приложения + конфигурация Kernelli OS 1.6.1 ==="
# xmd-services (Xlib) и kernelli-settings (GTK3, settings_app161.c);
# если приложения уже собраны (apps-prebuilt) — используем их, gcc не нужен
if [ -x "$PREBUILT/kernelli-settings" ] && [ -x "$PREBUILT/xmd-services" ]; then
  cp -f "$PREBUILT/kernelli-settings" "$R/usr/bin/kernelli-settings"
  cp -f "$PREBUILT/xmd-services" "$R/usr/bin/xmd-services"
  echo "приложения: из apps-prebuilt ($(stat -c%s "$R/usr/bin/kernelli-settings") + $(stat -c%s "$R/usr/bin/xmd-services") байт)"
else
  gcc -O2 -Wall $(pkgconf --cflags x11 xft 2>/dev/null || true) "$S/xmd/xmd-services.c" \
      -o "$R/usr/bin/xmd-services" \
      -L"$R/usr/lib/x86_64-linux-gnu" -L"$R/lib/x86_64-linux-gnu" \
      -Wl,-rpath-link,"$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu" \
      $(pkgconf --libs x11 xft 2>/dev/null || true)
  echo "xmd-services: $(stat -c%s "$R/usr/bin/xmd-services") байт"
  gcc -O2 -Wall $(pkgconf --cflags gtk+-3.0) "$S/settings_app161.c" \
      -o "$R/usr/bin/kernelli-settings" \
      -L"$R/usr/lib/x86_64-linux-gnu" -L"$R/lib/x86_64-linux-gnu" \
      -Wl,-rpath-link,"$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu" \
      $(pkgconf --libs gtk+-3.0)
  echo "kernelli-settings: $(stat -c%s "$R/usr/bin/kernelli-settings") байт"
fi

bash "$S/configure_rootfs.sh" 2>&1 | tail -2
bash "$S/install_xmd_config.sh" 2>&1 | tail -6
bash "$S/tune_speed.sh" 2>&1 | tail -1
bash "$S/branding.sh" 2>&1 | tail -3
bash "$S/calamares_config.sh" 2>&1 | tail -2
bash "$S/fix_161.sh" 2>&1 | tail -8
# библиотеки nomacs/calamares живут в нестандартных каталогах — ld.so должен их видеть
mkdir -p "$R/etc/ld.so.conf.d"
echo "/usr/lib/nomacs"     > "$R/etc/ld.so.conf.d/nomacs.conf"
echo "/usr/lib/calamares/lib" > "$R/etc/ld.so.conf.d/calamares.conf"
if [ -x "$R/sbin/ldconfig" ]; then
  "$R/sbin/ldconfig" -r "$R" 2>/dev/null && echo "ldconfig rootfs: OK"
fi
# обрезка тяжёлого перед squashfs (доки/man/лишние локали — не нужны в live)
rm -rf "$R/usr/share/doc" "$R/usr/share/man" "$R/usr/share/info" "$R/usr/share/gtk-doc" \
       "$R/usr/share/gnome-help" "$R/usr/share/help" 2>/dev/null || true
for d in "$R"/usr/share/locale/*/; do
  l=$(basename "$d")
  case "$l" in ru*|en*|C*|de*|fr*|es*) ;; *) rm -rf "$d" ;; esac
done
du -sh "$R" | cut -f1

echo "=== [9/9] squashfs (zstd-12) + ISO ==="
export PATH="$B/tools/bin/usr/bin:$B/tools/bin/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$B/tools/bin/usr/lib/x86_64-linux-gnu:$B/tools/bin/lib/x86_64-linux-gnu"
rm -f "$B/iso-root.squashfs"
mksquashfs "$R" "$B/iso-root.squashfs" -comp zstd -Xcompression-level 12 -b 1M -noappend -all-root -quiet
unset LD_LIBRARY_PATH
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
echo "squashfs: $(du -h "$B/iso-root.squashfs" | cut -f1)"
df -h / | tail -1

# на дисках с малым запасом: удалить rootfs перед ISO (KERNELLI_DROP_ROOTFS=1)
if [ "${KERNELLI_DROP_ROOTFS:-0}" = "1" ]; then
  echo "=== освобождение: rootfs -> /tmp/TRASH (фон) ==="
  mkdir -p /tmp/TRASH
  mv "$R" /tmp/TRASH/rootfs
  nohup rm -rf /tmp/TRASH/rootfs >/dev/null 2>&1 &
  # ждём, пока место реально освободится (медленная ФС)
  for w in $(seq 1 60); do
    FREE=$(df -m / | awk 'END{print $4}')
    [ "$FREE" -ge 900 ] && break
    sleep 3
  done
  echo "свободно перед ISO: ${FREE}M"
fi

bash "$S/build_iso.sh" 2>&1 | tail -3

echo "=== ВСЁ СОБРАНО: Kernelli OS 1.6.1 ==="
ls -la "$B/icelive.iso" "$B/iso-root.squashfs"
sha256sum "$B/icelive.iso" | tee "$B/icelive.iso.sha256"
df -h / | tail -1
