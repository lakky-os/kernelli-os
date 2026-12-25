#!/usr/bin/env python3
"""patch_kgui_demo.py — replace /linux/kgui_demo inside the FAT32 GTK image
without rebuilding the whole 37MB image (which needs /tmp/gtk32 that no
longer exists). The new kgui_demo must be <= the old one's allocated space.
"""
import struct, sys, os

IMG_PATH = "/home/z/my-project/scripts/kos5/build/fat32_gtk.img"
NEW_BIN  = "/home/z/my-project/scripts/kos5/linux_apps/kgui_demo"

SECTOR = 512
SPC = 8                 # sectors per cluster
RESERVED = 1
NUM_FATS = 1
FAT_SECTORS = 128
ROOT_CLUSTER = 2
CLUSTER_SIZE = SPC * SECTOR  # 4096 bytes
FAT_OFFSET = RESERVED * SECTOR
DATA_START = RESERVED + NUM_FATS * FAT_SECTORS  # in sectors
FAT_MASK = 0x0FFFFFFF

img = bytearray(open(IMG_PATH, 'rb').read())
new_data = open(NEW_BIN, 'rb').read()
print(f"Image: {len(img)} bytes, new kgui_demo: {len(new_data)} bytes")

def cluster_to_offset(c):
    return (DATA_START + (c - 2) * SPC) * SECTOR

def fat_get(c):
    return struct.unpack_from('<I', img, FAT_OFFSET + 4*c)[0] & FAT_MASK

def read_dir(cluster):
    """Read directory entries from a cluster chain. Returns list of dicts."""
    # Follow chain
    entries = []
    c = cluster
    seen = set()
    while c < 0x0FFFFFF8 and c not in seen:
        seen.add(c)
        off = cluster_to_offset(c)
        data = img[off:off+CLUSTER_SIZE]
        for i in range(0, len(data), 32):
            e = data[i:i+32]
            if e[0] == 0: break       # end
            if e[0] == 0xE5: continue # deleted
            if e[11] == 0x0F: continue # LFN entry
            name = e[0:8].decode('ascii', errors='replace').rstrip()
            ext  = e[8:11].decode('ascii', errors='replace').rstrip()
            full = name + ('.'+ext if ext else '')
            start = struct.unpack_from('<H', e, 26)[0] | (struct.unpack_from('<H', e, 20)[0] << 16)
            size  = struct.unpack_from('<I', e, 28)[0]
            entries.append({'name': full, 'start': start, 'size': size, 'entry_off': off + i})
        c = fat_get(c)
    return entries

# 1. Find /linux/ in root directory
root_entries = read_dir(ROOT_CLUSTER)
print("Root entries:")
for e in root_entries:
    print(f"  {e['name']:20s} start={e['start']} size={e['size']}")

linux_dir = None
for e in root_entries:
    if e['name'].upper() == 'LINUX':
        linux_dir = e
        break
if not linux_dir:
    print("ERROR: /linux/ not found in root"); sys.exit(1)

# 2. Find kgui_demo in /linux/
linux_entries = read_dir(linux_dir['start'])
print("\n/linux/ entries:")
for e in linux_entries:
    print(f"  {e['name']:20s} start={e['start']} size={e['size']}")

target = None
for e in linux_entries:
    # Match either the 8.3 short name (KGUI_D~1) or long name (kgui_demo)
    n = e['name'].upper()
    if n.startswith('KGUI_D') or n.upper() == 'KGUI_DEMO':
        target = e
        break
if not target:
    print("ERROR: /linux/kgui_demo not found"); sys.exit(1)

print(f"\nTarget: start_cluster={target['start']} size={target['size']}")
old_size = target['size']
if len(new_data) > old_size:
    print(f"ERROR: new file ({len(new_data)}) > old ({old_size})"); sys.exit(1)

# 3. Follow cluster chain and overwrite data
c = target['start']
written = 0
clusters_used = 0
while written < len(new_data) and c < 0x0FFFFFF8:
    off = cluster_to_offset(c)
    chunk = new_data[written:written+CLUSTER_SIZE]
    img[off:off+len(chunk)] = chunk
    # Zero-fill rest of last cluster
    if len(chunk) < CLUSTER_SIZE:
        img[off+len(chunk):off+CLUSTER_SIZE] = b'\x00' * (CLUSTER_SIZE - len(chunk))
    written += len(chunk)
    clusters_used += 1
    c = fat_get(c)

print(f"Wrote {written} bytes in {clusters_used} clusters")

# 4. Update directory entry size (if changed)
if len(new_data) != old_size:
    struct.pack_into('<I', img, target['entry_off'] + 28, len(new_data))
    print(f"Updated directory entry size: {old_size} -> {len(new_data)}")

# 5. Write back
open(IMG_PATH, 'wb').write(img)
print(f"Patched {IMG_PATH}")
