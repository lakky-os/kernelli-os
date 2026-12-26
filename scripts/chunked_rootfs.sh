#!/bin/bash
# chunked_rootfs.sh — сборка rootfs по манифестам БЕЗ хранения всего deb-кеша:
# для каждого манифеста: скачать → распаковать в rootfs → удалить deb.
# Итог тот же, что у rebuild_rootfs.sh (etc/home/root сохраняются), но пик
# использования диска — размер ОДНОГО манифеста, а не всего кеша.
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R="$B/rootfs"
S="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
export KERNELLI_BUILD="$B"
MANS="${MANIFESTS:-full kernel media ru tools qemu_full vlcl10n 160 dev apps essentials}"
TMP="$B/chunk-tmp"
mkdir -p "$TMP" "$R/var/lib/dpkg/info" "$R/var/lib/dpkg/updates" "$R/var/lib/dpkg/triggers"
: > "$R/var/lib/dpkg/status"

# очистка бинарных деревьев; etc/home/root (конфиги) сохраняются
rm -rf "$R"/usr "$R"/var "$R"/lib "$R"/bin "$R"/sbin "$R"/boot \
       "$R"/dev "$R"/proc "$R"/sys "$R"/run "$R"/tmp "$R"/mnt "$R"/media

EXCLUDE="busybox-static|xorriso|grub-common|grub-pc-bin|grub-efi-amd64-bin|mtools|squashfs-tools|^fdisk_|libisoburn1t64|libisofs6t64|libburn4t64|libjte2|libdevmapper1.02.1|linux-image-amd64_|linux-image-6.12|qemu-system|qemu-utils|seabios|ipxe-qemu|-dev_|gcc-14|cpp-14|binutils|g\+\+|gfortran|linux-headers|libgtk-4-dev"

n=0; fail=0
for m in $MANS; do
  echo "=== chunk: manifest_$m ==="
  rm -rf "$TMP"; mkdir -p "$TMP"
  python3 "$S/fetch_debs.py" "$S/manifest_$m.txt" --include-installed >/dev/null 2>&1 || true
  for d in "$B"/debs/*.deb; do
    [ -e "$d" ] || continue
    base=$(basename "$d")
    if echo "$base" | grep -qE "$EXCLUDE"; then continue; fi
    if ! dpkg-deb -x "$d" "$R" 2>/dev/null; then echo "FAIL: $base"; fail=$((fail+1)); continue; fi
    n=$((n+1))
    { echo "Status: install ok installed"
      echo "Package: $(dpkg-deb -f "$d" Package)"
      echo "Version: $(dpkg-deb -f "$d" Version)"
      echo "Architecture: $(dpkg-deb -f "$d" Architecture)"
      echo "Installed-Size: $(dpkg-deb -f "$d" Installed-Size)"
      echo
    } >> "$R/var/lib/dpkg/status" 2>/dev/null || true
    if [ $((n % 40)) -eq 0 ]; then
      rm -rf "$R/usr/share/doc" "$R/usr/share/man" "$R/usr/share/info" \
             "$R/usr/share/gtk-doc" "$R/usr/share/help" "$R/usr/share/gnome-help" \
             "$R/usr/share/OVMF" "$R/usr/lib/x86_64-linux-gnu/sane" 2>/dev/null
      find "$R/usr/share/locale" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | \
        grep -vE '/(ru|en|C)(\.|$)' | xargs -r rm -rf 2>/dev/null
      # прошивки: только wi-fi/bt/ucode (пик экономии ~200М)
      if [ -d "$R/usr/lib/firmware" ]; then
        rm -rf "$R/usr/lib/firmware"/{amdgpu,radeon,nvidia,netronome,qed,bnx2,cxgb4,cxgb3,mlxsw,dpaa2,tegra,xilinx,ti-connectivity,i915,qcom,meson,rockchip} 2>/dev/null
        for f in "$R"/usr/lib/firmware/*.ucode "$R"/usr/lib/firmware/*.bin; do
          [ -f "$f" ] || continue
          case "$(basename "$f")" in
            iwlwifi*|ath*|rtw*|brcm*|cypress*|qca*|sof*|intel*|ibt*|amd-ucode*|scsi*) ;;
            *) [ $(stat -c%s "$f") -gt 500000 ] && rm -f "$f" ;;
          esac
        done
      fi
      # gnome-icon-theme: оставить 16/24/48 + scalable
      for s in 20x20 22x22 32x32 36x36 96x96 256x256 512x512; do
        rm -rf "$R/usr/share/icons/gnome/$s" 2>/dev/null
      done
    fi
  done
  rm -f "$B"/debs/*.deb
done
echo "распаковано пакетов: $n (ошибок: $fail)"

# хвостовая подрезка
rm -rf "$R/usr/share/doc" "$R/usr/share/man" "$R/usr/share/info" \
       "$R/usr/share/gtk-doc" "$R/usr/share/help" "$R/usr/share/gnome-help" 2>/dev/null
find "$R/usr/share/locale" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | \
  grep -vE '/(ru|en|C)(\.|$)' | xargs -r rm -rf 2>/dev/null
rm -rf "$R/usr/share/OVMF" "$R/usr/lib/x86_64-linux-gnu/sane" 2>/dev/null
if [ -d "$R/usr/lib/firmware" ]; then
  rm -rf "$R/usr/lib/firmware"/{amdgpu,radeon,nvidia,netronome,qed,bnx2,cxgb4,cxgb3,mlxsw,dpaa2,tegra,xilinx,ti-connectivity,i915,qcom,meson,rockchip} 2>/dev/null
  for f in "$R"/usr/lib/firmware/*.ucode "$R"/usr/lib/firmware/*.bin; do
    [ -f "$f" ] || continue
    case "$(basename "$f")" in
      iwlwifi*|ath*|rtw*|brcm*|cypress*|qca*|sof*|intel*|ibt*|amd-ucode*|scsi*) ;;
      *) [ $(stat -c%s "$f") -gt 500000 ] && rm -f "$f" ;;
    esac
  done
fi
rm -f "$R"/usr/lib/x86_64-linux-gnu/libwebkit2gtk-4.*.so* \
      "$R"/usr/lib/x86_64-linux-gnu/libjavascriptcoregtk-4.*.so* \
      "$R"/usr/lib/x86_64-linux-gnu/libgs.so.* \
      "$R"/usr/lib/x86_64-linux-gnu/libKF6BreezeIcons.so.* 2>/dev/null
rm -f "$R/usr/bin/surf" 2>/dev/null

mkdir -p "$R/var/lib/dpkg/info" "$R/var/lib/dpkg/updates" "$R/var/lib/dpkg/triggers"
echo "status пакетов: $(grep -c '^Package:' "$R/var/lib/dpkg/status" 2>/dev/null)"
echo "=== chunked rootfs готова ==="
du -sh "$R" 2>/dev/null | cut -f1
