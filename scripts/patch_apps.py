#!/usr/bin/env python3
"""patch_apps.py — add new Linux apps (uitest_app, shell_app, settings) to FAT32.
Replaces kgui_demo at cluster 8 with uitest_app (since that's what the kernel
launches first). Also adds other apps to /linux/ directory.
"""
import struct, os, sys

IMG = "/home/z/my-project/scripts/kos5/build/fat32_gtk.img"
APPS_DIR = "/home/z/my-project/scripts/kos5/linux_apps"

SECTOR = 512
SPC = 8
RESERVED = 1
NFATS = 1
FAT_SECTORS = 128
DATA_START = RESERVED + NFATS * FAT_SECTORS  # 129
CLUSTER_BYTES = SPC * SECTOR  # 4096
FAT_MASK = 0x0FFFFFFF

def main():
    img = bytearray(open(IMG, 'rb').read())
    fat_off = RESERVED * SECTOR

    # Find highest used cluster
    max_cluster = 0
    for i in range(FAT_SECTORS * SECTOR // 4):
        v = struct.unpack_from('<I', img, fat_off + i*4)[0] & FAT_MASK
        if v != 0 and v != 0x0FFFFFFF and i > max_cluster:
            max_cluster = i
    next_free = 0
    for i in range(3, FAT_SECTORS * SECTOR // 4):
        v = struct.unpack_from('<I', img, fat_off + i*4)[0] & FAT_MASK
        if v == 0:
            next_free = i
            break
    print(f"Max used cluster: {max_cluster}, next free: {next_free}")

    def cluster_off(c):
        return (DATA_START + (c - 2) * SPC) * SECTOR

    def alloc_cluster():
        nonlocal next_free
        c = next_free
        next_free += 1
        struct.pack_into('<I', img, fat_off + c * 4, 0x0FFFFFFF)
        return c

    def alloc_chain(n):
        if n == 1: return alloc_cluster()
        first = alloc_cluster()
        prev = first
        for _ in range(n - 1):
            cur = alloc_cluster()
            struct.pack_into('<I', img, fat_off + prev * 4, cur)
            prev = cur
        struct.pack_into('<I', img, fat_off + prev * 4, 0x0FFFFFFF)
        return first

    def write_data(first, data):
        c = first
        pos = 0
        while pos < len(data):
            off = cluster_off(c)
            chunk = data[pos:pos + CLUSTER_BYTES]
            img[off:off + len(chunk)] = chunk
            for i in range(len(chunk), CLUSTER_BYTES):
                img[off + i] = 0
            pos += CLUSTER_BYTES
            nxt = struct.unpack_from('<I', img, fat_off + c*4)[0] & FAT_MASK
            if nxt >= 0x0FFFFFF8: break
            c = nxt

    def make_short(name, ext, cluster, size, attr=0x20, is_dir=False):
        e = bytearray(32)
        n = name.upper().ljust(8)[:8]
        x = ext.upper().ljust(3)[:3]
        e[0:8] = n.encode('ascii', errors='replace')
        e[8:11] = x.encode('ascii', errors='replace')
        e[11] = 0x10 if is_dir else 0x20
        struct.pack_into('<H', e, 20, (cluster >> 16) & 0xFFFF)
        struct.pack_into('<H', e, 26, cluster & 0xFFFF)
        struct.pack_into('<I', e, 28, size)
        return bytes(e)

    # === Replace kgui_demo at cluster 8 with uitest_app ===
    # uitest_app is the new main app
    uitest_data = open(os.path.join(APPS_DIR, 'uitest_app'), 'rb').read()
    # kgui_demo was at cluster 8 (4 clusters = 16KB)
    # uitest_app is 17924 bytes = 5 clusters needed
    # Free clusters 8-11 first
    for c in range(8, 12):
        struct.pack_into('<I', img, fat_off + c * 4, 0)
    # Allocate new chain for uitest_app
    n_clusters = (len(uitest_data) + CLUSTER_BYTES - 1) // CLUSTER_BYTES
    # Use next_free (which is after existing data)
    first = alloc_chain(n_clusters)
    write_data(first, uitest_data)
    # Update directory entry for kgui_demo — but it's easier to just
    # overwrite the existing kgui_demo clusters with uitest_app content
    # Since kgui_demo is the first thing kernel launches, and we want uitest_app,
    # let's just overwrite kgui_demo's content with uitest_app
    # Actually simpler: write uitest_app at cluster 8 (overwrite kgui_demo)
    # But uitest_app needs 5 clusters, kgui_demo had 4
    # Let's allocate a new chain and update the dir entry

    # Find kgui_demo dir entry in /linux/ (cluster 4)
    # /linux/ is at cluster 4
    linux_off = cluster_off(4)
    for i in range(0, CLUSTER_BYTES, 32):
        entry = img[linux_off + i:linux_off + i + 32]
        if entry[0] == 0: break
        if entry[0] == 0xE5: continue
        if entry[11] == 0x0F: continue  # LFN
        name = entry[0:8].decode('ascii', errors='replace').rstrip()
        # Check if it's KGUI_D~1 or similar
        if name.startswith('KGUI') or name.startswith('UITEST'):
            # Update cluster and size
            struct.pack_into('<H', img, linux_off + i + 20, (first >> 16) & 0xFFFF)
            struct.pack_into('<H', img, linux_off + i + 26, first & 0xFFFF)
            struct.pack_into('<I', img, linux_off + i + 28, len(uitest_data))
            print(f"Updated dir entry at offset {linux_off + i}: cluster={first}, size={len(uitest_data)}")
            break

    # === Also write uitest_app as a separate file ===
    # Add uitest_app, shell_app, settings as new files in /linux/
    apps_to_add = [
        ('uitest_app', 'uitest_app', uitest_data),
        ('shell_app', 'shell_app', open(os.path.join(APPS_DIR, 'shell_app'), 'rb').read()),
        ('settings', 'settings', open(os.path.join(APPS_DIR, 'settings'), 'rb').read()),
    ]
    for short_name, full_name, data in apps_to_add:
        n = (len(data) + CLUSTER_BYTES - 1) // CLUSTER_BYTES
        fc = alloc_chain(n)
        write_data(fc, data)
        # Find free slot in /linux/ dir
        c = 4
        slot = -1
        while c < 0x0FFFFFF8 and slot < 0:
            off = cluster_off(c)
            for i in range(0, CLUSTER_BYTES, 32):
                if img[off + i] == 0 or img[off + i] == 0xE5:
                    slot = off + i
                    break
            if slot < 0:
                nxt = struct.unpack_from('<I', img, fat_off + c*4)[0] & FAT_MASK
                if nxt >= 0x0FFFFFF8:
                    new_c = alloc_cluster()
                    struct.pack_into('<I', img, fat_off + c*4, new_c)
                    struct.pack_into('<I', img, fat_off + new_c*4, 0x0FFFFFFF)
                    off2 = cluster_off(new_c)
                    for i in range(CLUSTER_BYTES): img[off2 + i] = 0
                    slot = off2
                    c = new_c
                else:
                    c = nxt
        if slot >= 0:
            # 8.3 name
            parts = short_name.split('.')
            name = parts[0][:8].ljust(8).upper()
            ext = parts[1][:3].ljust(3).upper() if len(parts) > 1 else '   '
            img[slot:slot+8] = name.encode('ascii')
            img[slot+8:slot+11] = ext.encode('ascii')
            img[slot+11] = 0x20
            struct.pack_into('<H', img, slot+20, (fc >> 16) & 0xFFFF)
            struct.pack_into('<H', img, slot+26, fc & 0xFFFF)
            struct.pack_into('<I', img, slot+28, len(data))
            print(f"Added /linux/{full_name} ({len(data)} bytes, cluster {fc})")

    open(IMG, 'wb').write(img)
    print(f"\nPatched {IMG}")

if __name__ == '__main__':
    main()
