#!/bin/bash
# trim161.sh — подрезка rootfs после распаковки (экономия места под полный unpack)
R=/home/z/my-project/build/rootfs
LOG=/home/z/my-project/build/trim.log
exec >>"$LOG" 2>&1
date
# 1) firmware: оставить только wi-fi/bt/sof/ucode
rm -rf "$R/usr/lib/firmware" 2>/dev/null
mkdir -p "$R/usr/lib/firmware"
D=/home/z/my-project/build/debs
for p in firmware-linux-free firmware-iwlwifi firmware-realtek firmware-sof-signed firmware-atheros; do
  d=$(ls $D/${p}_*.deb 2>/dev/null | head -1)
  [ -n "$d" ] && dpkg-deb -x "$d" "$R" 2>/dev/null
done
# 2) duse dri: только swrast/llvmpipe (QEMU stdvga)
if [ -d "$R/usr/lib/x86_64-linux-gnu/dri" ]; then
  for f in "$R"/usr/lib/x86_64-linux-gnu/dri/*_dri.so; do
    case "$(basename "$f")" in
      swrast_dri.so|llvmpipe_dri.so|kms_swrast_dri.so|zink_dri.so) ;;
      *) rm -f "$f" ;;
    esac
  done
fi
# 3) темы иконок gnome: убрать крупные размеры, оставить 16/24/48/scalable
if [ -d "$R/usr/share/icons/gnome" ]; then
  for s in 20x20 22x22 32x32 36x36 96x96 256x256 512x512; do
    rm -rf "$R/usr/share/icons/gnome/$s" 2>/dev/null
  done
fi
# 4) ядровы лишние локалями уже подрезаны; хвосты:
rm -rf "$R/usr/share/doc" "$R/usr/share/man" "$R/usr/share/info" \
       "$R/usr/share/gtk-doc" "$R/usr/share/help" 2>/dev/null
date
touch /tmp/TRIM-DONE
