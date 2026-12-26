#!/bin/bash
# Сборка initramfs: busybox + модули ядра + свой init (live-поиск носителя, overlay, XMD)
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R=$B/rootfs
INIT=$B/initramfs
KVER=$(ls "$R/usr/lib/modules" | head -1)

rm -rf "$INIT"
mkdir -p "$INIT"/{bin,dev,etc,lib,mnt,proc,sys,run,tmp,overlay/upper,overlay/work,newroot,squash,lib/modules}

# busybox-static
if [ ! -x "$B/tools/busybox/usr/bin/busybox" ]; then
  python3 - "$B" <<'PY'
import importlib.util, urllib.request, os, subprocess, sys
b = sys.argv[1]
spec = importlib.util.spec_from_file_location("pkgbuild", b + "/../scripts/pkgbuild.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
pkgs = m.parse_index()
st = pkgs["busybox-static"]
dest = b + "/debs/" + os.path.basename(st["Filename"])
urllib.request.urlretrieve("https://deb.debian.org/debian/" + st["Filename"], dest)
subprocess.run(["dpkg-deb","-x",dest,b+"/tools/busybox"], check=True)
print("busybox ok")
PY
fi
cp "$B/tools/busybox/usr/bin/busybox" "$INIT/bin/busybox"
chmod 755 "$INIT/bin/busybox"

# модули ядра: распаковать .ko.xz -> .ko, depmod, замыкание зависимостей
cp -a "$R/usr/lib/modules/$KVER" "$INIT/lib/modules/"
find "$INIT/lib/modules" -name '*.ko.xz' -print0 | xargs -0 -P2 -n1 xz -d -q
echo "модулей распаковано: $(find "$INIT/lib/modules" -name '*.ko' | wc -l)"

export LD_LIBRARY_PATH="$R/usr/lib/x86_64-linux-gnu:$R/lib/x86_64-linux-gnu"
"$B/tools/kmod/usr/sbin/depmod" -b "$INIT" "$KVER"

# --- замыкание: только модули ранней загрузки (init + GPU/ввод/сеть) ---
python3 - "$INIT" "$KVER" <<'PYEOF'
import sys, os
init, kver = sys.argv[1], sys.argv[2]
depfile = f"{init}/lib/modules/{kver}/modules.dep"
deps = {}
for line in open(depfile, encoding="utf-8", errors="replace"):
    line = line.strip()
    if not line: continue
    path, _, rest = line.partition(":")
    deps[path] = [x for x in rest.split() if x]
wanted = """virtio virtio_ring virtio_pci virtio_blk virtio_scsi virtio_net
ata_piix ahci libahci libata ata_generic nvme nvme_core
usb_common usbcore xhci_hcd xhci_pci xhci_pci_renesas ehci_hcd ehci_pci uhci_hcd ohci_pci
hid_generic usbhid uas usb_storage sd_mod sr_mod cdrom isofs
fat vfat nls_cp437 nls_ascii nls_utf8
mmc_core mmc_block sdhci sdhci_pci
loop squashfs overlay ext4 jbd2 mbcache crc16 crc32c_generic
bochs bochs_drm drm drm_kms_helper ttm
e1000 r8169 tg3 i8042 atkbd libps2 serio vga_arbiter
syscopyarea sysfillrect sysimgblt fb_sys_fops cfbcopyarea cfbfillrect cfbimgblt fb
fbdev cfb8 cfb16 cfb24 cfb32""".split()

keep = set()
def add(path):
    if path in keep or path not in deps: return
    keep.add(path)
    for d in deps[path]:
        add(d)
for name in wanted:
    for path in deps:
        if path.split("/")[-1].rsplit(".", 1)[0] == name:
            add(path)
removed = 0
base = f"{init}/lib/modules/{kver}/kernel"
for root, dirs, files in os.walk(base):
    for f in files:
        p = os.path.join(root, f)
        rel = os.path.relpath(p, f"{init}/lib/modules/{kver}")
        if rel not in keep:
            os.remove(p); removed += 1
print(f"оставлено модулей: {len(keep)}, удалено: {removed}")
PYEOF

"$B/tools/kmod/usr/sbin/depmod" -b "$INIT" "$KVER"
rm -f "$INIT/lib/modules/$KVER"/modules.order "$INIT/lib/modules/$KVER"/modules.builtin "$INIT/lib/modules/$KVER"/modules.builtin.modinfo
echo "модулей после замыкания: $(find "$INIT/lib/modules" -name '*.ko' | wc -l)"

# init
cat > "$INIT/init" <<'EOF'
#!/bin/busybox sh
export PATH=/bin
/bin/busybox --install -s /bin 2>/dev/null

mount -t proc     proc     /proc
mount -t sysfs    sysfs    /sys
mount -t devtmpfs devtmpfs /dev
mkdir -p /run /tmp /mnt /newroot /squash /overlay/upper /overlay/work

echo "Kernelli OS 1.6: initramfs, kernel $(uname -r)"

# --- параметры: xmd=shell|fix (recovery), lang=ru|en ---
XMD_MODE=""
XMD_LANG="ru"
for p in $(cat /proc/cmdline); do
  case "$p" in
    xmd=shell) XMD_MODE=shell ;;
    xmd=fix)   XMD_MODE=fix ;;
    lang=*)    XMD_LANG="${p#lang=}" ;;
  esac
done
# recovery => ищем xmd.squashfs, иначе rootfs.squashfs
if [ -n "$XMD_MODE" ]; then TARGET="xmd.squashfs"; else TARGET="rootfs.squashfs"; fi

# --- демонстрация настоящей текстовой KERNEL PANIC (по запросу panic_demo) ---
# до загрузки KMS-модулей: паника попадает в классическую VGA-текстовую консоль
if grep -qs 'panic_demo' /proc/cmdline; then
  echo "panic_demo: вызываю настоящую KERNEL PANIC — вывод будет в текстовой консоли"
  echo 1 > /proc/sys/kernel/sysrq 2>/dev/null
  echo c > /proc/sysrq-trigger 2>/dev/null
  sleep 5
fi

KVER="$(uname -r)"
for m in virtio virtio_ring virtio_pci virtio_blk virtio_scsi \
         ata_piix ahci libahci ata_generic \
         nvme nvme_core \
         usb_common usbcore xhci_hcd xhci_pci ehci_hcd ehci_pci uhci_hcd ohci_pci \
         hid_generic usbhid uas usb_storage \
         sd_mod sr_mod isofs \
         fat vfat nls_cp437 nls_ascii nls_utf8 \
         mmc_core mmc_block sdhci sdhci_pci \
         loop squashfs overlay ext4 jbd2 mbcache crc16 \
         bochs bochs_drm; do
  modprobe "$m" 2>/dev/null
done

fail() {
  echo "!! $1"
  echo "Скорлупа аварийного восстановления (busybox, текстовый режим). Выйдите (exit) для повторной попытки."
  while true; do
    sh </dev/console >/dev/console 2>&1
    echo "--- повторяю поиск носителя..."
    break
  done
}

# --- поиск нужного squashfs: rootfs (обычный) или xmd (recovery) ---
SQPATH=""
find_medium() {
  for dev in /dev/sr[0-9] /dev/sd[a-z][0-9] /dev/sd[a-z][0-9][0-9] \
             /dev/nvme[0-9]*n[0-9]*p[0-9] /dev/vd[a-z][0-9] \
             /dev/mmcblk[0-9]p[0-9] /dev/sd[a-z] /dev/vd[a-z] /dev/mmcblk[0-9]; do
    [ -b "$dev" ] || continue
    mount -t auto -o ro "$dev" /mnt 2>/dev/null || continue
    # обычный режим: /live/rootfs.squashfs; recovery: /live/xmd.squashfs или /xmd/xmd.squashfs
    if [ "$TARGET" = "rootfs.squashfs" ] && [ -f /mnt/live/rootfs.squashfs ]; then
      echo "носитель: $dev"; SQPATH=/mnt/live/rootfs.squashfs; return 0
    fi
    if [ "$TARGET" = "xmd.squashfs" ]; then
      if [ -f /mnt/xmd/xmd.squashfs ]; then echo "носитель XMD: $dev (раздел XMD ROOT)"; SQPATH=/mnt/xmd/xmd.squashfs; return 0; fi
      if [ -f /mnt/live/xmd.squashfs ]; then echo "носитель XMD: $dev (live)"; SQPATH=/mnt/live/xmd.squashfs; return 0; fi
    fi
    umount /mnt 2>/dev/null
  done
  return 1
}

FOUND=""
i=0
while [ $i -lt 90 ]; do
  if find_medium; then FOUND=1; break; fi
  sleep 0.5
  i=$((i+1))
done

if [ -z "$FOUND" ]; then
  fail "Не найден носитель с /live/$TARGET (ISO/IMG не смонтирован?)"
  exec sleep infinity
fi

echo "подключаю корень: $SQPATH + tmpfs overlay"
mount -t squashfs -o ro "$SQPATH" /squash || fail "$TARGET не смонтировался"
mount -t tmpfs -o size=60% tmpfs /overlay || fail "tmpfs не смонтировался"
mkdir -p /overlay/upper /overlay/work /newroot
mount -t overlay overlay \
  -o lowerdir=/squash,upperdir=/overlay/upper,workdir=/overlay/work /newroot \
  || fail "overlay не смонтировался"

[ -x /newroot/sbin/init ] || fail "в корне нет /sbin/init"

# носитель целиком: переносим mount /mnt в /run/live/medium новой системы —
# оттуда его берёт Calamares (unpackfs: /run/live/medium/live/rootfs.squashfs)
mkdir -p /newroot/run/live/medium
mount --move /mnt /newroot/run/live/medium 2>/dev/null \
  || echo "(носитель остался в initramfs, /run/live/medium пуст)"

# 1.6: обои по умолчанию — тёмные (matrix), тёмный корень до X (панель tint2
# прозрачная и на тёмном выглядит цельной чёрной, часы белым).
# Файлы в overlay: конфиг pcmanfm + .xinitrc.
for f in /newroot/root/.config/pcmanfm/default/pcmanfm.conf \
         /newroot/home/user/.config/pcmanfm/default/pcmanfm.conf; do
  sed -i 's|wallpaper=/usr/share/backgrounds/waves.png|wallpaper=/usr/share/kernelli/wallpapers/matrix.png|' "$f" 2>/dev/null
  sed -i 's|wallpaper=/usr/share/backgrounds/white.png|wallpaper=/usr/share/kernelli/wallpapers/matrix.png|' "$f" 2>/dev/null
done
for f in /newroot/root/.xinitrc /newroot/home/user/.xinitrc; do
  sed -i 's|hsetroot -solid "#ffffff"|hsetroot -solid "#0a0a12"|' "$f" 2>/dev/null
done

# передаём режим XMD в систему через /etc (верхний слой overlay)
if [ -n "$XMD_MODE" ]; then
  mkdir -p /newroot/etc
  echo "$XMD_MODE" > /newroot/etc/xmd-mode
  echo "$XMD_LANG" > /newroot/etc/xmd-lang
fi

echo "switch_root..."
umount /proc /sys /dev 2>/dev/null
exec switch_root /newroot /sbin/init
EOF
chmod 755 "$INIT/init"

echo "initramfs-дерево готово: $INIT ($(du -sh "$INIT" | cut -f1))"
