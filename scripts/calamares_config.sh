#!/bin/bash
# calamares_config.sh — конфигурация установщика Calamares для Kernelli OS 1.6.
# Обои/брендинг + последовательность модулей + unpackfs из live-носителя
# (initramfs монтирует носитель в /run/live/medium).
set -e
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
R=$B/rootfs

C="$R/etc/calamares"
mkdir -p "$C/modules" "$C/branding/kernelli"

# ---------- settings.conf: последовательность модулей ----------
cat > "$C/settings.conf" <<'EOF'
modules-search: [local]

sequence:
  - show:
      - welcome
      - locale
      - keyboard
      - partition
      - users
      - summary
  - exec:
      - partition
      - mount
      - unpackfs
      - machineid
      - fstab
      - locale
      - keyboard
      - users
      - networkcfg
      - grubcfg
      - bootloader
      - umount
  - show:
      - finished

branding: kernelli
prompt-install: true
dont-chroot: false
EOF

# ---------- unpackfs: rootfs.squashfs с live-носителя ----------
cat > "$C/modules/unpackfs.conf" <<'EOF'
unpack:
  - source: "/run/live/medium/live/rootfs.squashfs"
    sourcefs: "squashfs"
    destination: ""
EOF

# ---------- bootloader: GRUB + EFI id ----------
cat > "$C/modules/bootloader.conf" <<'EOF'
efiBootLoaderId: "Kernelli"
bootloaderEntryName: "Kernelli OS"
EOF

# ---------- users: live-пользователь ----------
cat > "$C/modules/users.conf" <<'EOF'
defaultGroups:
  - user
  - video
  - audio
  - input
  - render
autologinGroup: user
doAutologin: false
sudoersGroup: sudo
setRootPassword: false
userShell: /bin/bash
EOF

# ---------- partition: разрешения для live ----------
cat > "$C/modules/partition.conf" <<'EOF'
efiSystemPartition: "/boot/efi"
userSwapChoices:
  - none
  - small
  - swap
defaultFileSystemType: "ext4"
drawColumnPicture: true
EOF

# ---------- branding: kernelli ----------
cat > "$C/branding/kernelli/branding.desc" <<'EOF'
---
componentName: kernelli

strings:
    productName:         Kernelli OS
    shortProductName:    Kernelli
    version:             1.6
    shortVersion:        1.6
    versionedName:       Kernelli OS 1.6
    shortVersionedName:  Kernelli 1.6
    bootloaderEntryName: Kernelli OS

images:
    productLogo:         "logo.png"
    productIcon:         "logo.png"
    productWelcome:      "logo.png"

slideshow: "slideshow.qml"
slideshowAPI: 2

style:
   sidebarBackground:    "#2b2b2b"
   sidebarText:          "#ffffff"
   sidebarTextSelect:    "#3584e4"
EOF

# логотип: обои «волны» (компактная версия) либо текущий wallpaper
python3 - "$B" "$KERNELLI_WALLPAPERS/waves.png" <<'PYEOF'
import sys, os
from PIL import Image
b = sys.argv[1]
src = sys.argv[2]
out = f"{b}/rootfs/etc/calamares/branding/kernelli/logo.png"
if os.path.exists(src):
    im = Image.open(src).convert("RGB")
    im.thumbnail((320, 200))
    im.save(out)
else:
    Image.new("RGB", (320, 200), (46, 52, 64)).save(out)
print("calamares logo:", out, os.path.getsize(out), "bytes")
PYEOF

# простой слайдшоу (без тяжёлых картинок)
cat > "$C/branding/kernelli/slideshow.qml" <<'EOF'
import QtQuick 2.0;
Presentation
{
    id: presentation;
    function nextSlide() {}
    Slide {
        Text {
            anchors.centerIn: parent;
            text: "Добро пожаловать в Kernelli OS 1.6!\nУстановка системы на ваш диск.\n";
            font.pointSize: 18;
            color: "#ffffff";
        }
    }
}
EOF

echo "=== calamares config готова ==="
ls "$C" "$C/branding/kernelli" 2>/dev/null
