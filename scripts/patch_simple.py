#!/usr/bin/env python3
"""Simple direct patcher — overwrite kgui_demo at known offset in FAT32 image.
kgui_demo is at cluster 8 = offset 90624 in fat32_gtk.img."""
import sys

IMG = sys.argv[1] if len(sys.argv) > 1 else "/home/z/my-project/scripts/kos5/build/fat32_gtk.img"
NEW = "/home/z/my-project/scripts/kos5/linux_apps/kgui_demo"

img = bytearray(open(IMG, 'rb').read())
new = open(NEW, 'rb').read()
print(f"Image: {len(img)} bytes, new kgui_demo: {len(new)} bytes")

# kgui_demo is at cluster 8. Cluster N offset = (129 + (N-2)*8) * 512.
# Cluster 8 = (129 + 48) * 512 = 177 * 512 = 90624
BASE = 90624
print(f"Writing {len(new)} bytes at offset {BASE}")

# Verify: before patch, what's at BASE?
print(f"Before patch, first 16 at BASE: {img[BASE:BASE+16].hex()}")

# Overwrite
img[BASE:BASE+len(new)] = new

# Verify: after patch
print(f"After patch, first 16 at BASE: {img[BASE:BASE+16].hex()}")
print(f"After patch, main bytes at BASE+0x1a8d: {img[BASE+0x1a8d:BASE+0x1a8d+20].hex()}")

open(IMG, 'wb').write(img)
print(f"Wrote {IMG}")
