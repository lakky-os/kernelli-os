#!/bin/bash
# resume_160.sh — продолжение build_160.sh после нехватки mksquashfs/openbox deb:
# rootfs уже собрана и настроена (шаги 1-9), deb-кеш удалён.
# 1) докачка tools + openbox; 2) restore_tools; 3) повтор конфигурации;
# 4) squashfs -> xmd -> IMG -> ISO (с освобождением места).
set -e
cd /home/z/my-project
B=/home/z/my-project/build
R=$B/rootfs
S=/home/z/my-project/kernelli-os/scripts

echo "=== [R1] докачка deb: tools + openbox ==="
printf 'openbox\n' > /tmp/m_openbox.txt
python3 "$S/fetch_debs.py" "$S/manifest_tools.txt" --include-installed 2>&1 | tail -1
python3 "$S/fetch_debs.py" /tmp/m_openbox.txt --include-installed 2>&1 | tail -1

echo "=== [R2] restore_tools ==="
bash "$S/restore_tools.sh" 2>&1 | tail -4

echo "=== [R3] повтор конфигурации (install_xmd_config полностью) ==="
bash "$S/install_xmd_config.sh" 2>&1 | tail -8
bash "$S/tune_speed.sh" 2>&1 | tail -1
bash "$S/branding.sh" 2>&1 | tail -2
echo "--- контроль конфигов ---"
for f in etc/tint2/xmd.tint2rc etc/jgmenu/xmd.csv etc/xdg/openbox/rc.xml \
         etc/gtk-3.0/settings.ini etc/apt/sources.list etc/kernelli/wm \
         usr/bin/kernelli-settings usr/local/bin/xmd-startwm \
         root/Desktop/Настройки.desktop; do
  [ -e "$R/$f" ] && echo "OK  $f" || echo "НЕТ $f"
done
grep -m1 'background_color' "$R/etc/tint2/xmd.tint2rc"
grep -m1 'gtk-icon-theme-name' "$R/etc/gtk-3.0/settings.ini"

echo "=== [R4] обрезка + squashfs ==="
rm -rf "$R/usr/share/doc" "$R/usr/share/man" "$R/usr/share/info" "$R/usr/share/gtk-doc" \
       "$R/usr/share/gnome-help" "$R/usr/share/help" 2>/dev/null || true
for d in "$R"/usr/share/locale/*/; do
  l=$(basename "$d")
  case "$l" in ru*|en*|C*|de*|fr*|es*) ;; *) rm -rf "$d" ;; esac
done
du -sh "$R" | cut -f1
export PATH="$B/tools/bin/usr/bin:$B/tools/bin/usr/sbin:$PATH"
export LD_LIBRARY_PATH="$B/tools/bin/usr/lib/x86_64-linux-gnu:$B/tools/bin/lib/x86_64-linux-gnu"
rm -f "$B/iso-root.squashfs"
mksquashfs "$R" "$B/iso-root.squashfs" -comp zstd -Xcompression-level 12 -b 1M -noappend -all-root -quiet
echo "squashfs: $(du -h "$B/iso-root.squashfs" | cut -f1)"
df -h / | tail -1

echo "=== [R5] xmd -> IMG -> ISO ==="
rm -rf "$R" "$B/hosttools" "$B/initramfs"
bash "$S/build_xmd.sh" 2>&1 | tail -3
rm -rf "$B/xmdroot"
bash "$S/build_img.sh" 2>&1 | tail -4
bash "$S/build_iso.sh" 2>&1 | tail -3
rm -rf "$B/isotree" "$B/iso-cfg"

echo "=== ГОТОВО ==="
ls -la "$B/icelive.iso" "$B/icelive.img"
df -h / | tail -1
