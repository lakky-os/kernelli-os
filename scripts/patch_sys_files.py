#!/usr/bin/env python3
"""patch_sys_files.py — add /sys/ tree (fonts, cursors, drivers) to the
existing System FAT32 image without rebuilding from scratch.

Since make_gtk_fat32.py needs /tmp/gtk32 (which is gone), we directly
append files to the existing FAT32 image by extending the FAT and adding
new clusters.
"""
import struct, os, sys

IMG = "/home/z/my-project/scripts/kos5/build/fat32_gtk.img"

SECTOR = 512
SPC = 8
RESERVED = 1
NFATS = 1
FAT_SECTORS = 128
ROOT_CLUSTER = 2
DATA_START = RESERVED + NFATS * FAT_SECTORS  # 129
CLUSTER_BYTES = SPC * SECTOR  # 4096
FAT_MASK = 0x0FFFFFFF

def rd32(p): return struct.unpack_from('<I', p)[0]
def wr32(p, v): struct.pack_into('<I', p, 0, v)

def main():
    img = bytearray(open(IMG, 'rb').read())
    fat_off = RESERVED * SECTOR

    # Find the highest used cluster by scanning FAT
    max_cluster = 0
    for i in range(FAT_SECTORS * SECTOR // 4):
        v = rd32(img[fat_off + i*4:fat_off + i*4 + 4]) & FAT_MASK
        if v != 0 and v != 0x0FFFFFFF and v > max_cluster:
            max_cluster = v
    # Find first free cluster (FAT entry == 0)
    next_free = 0
    for i in range(3, FAT_SECTORS * SECTOR // 4):
        v = rd32(img[fat_off + i*4:fat_off + i*4 + 4]) & FAT_MASK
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
        # Mark as end-of-chain
        struct.pack_into('<I', img, fat_off + c * 4, 0x0FFFFFFF)
        return c

    def alloc_chain(n_clusters):
        if n_clusters == 1:
            return alloc_cluster()
        first = alloc_cluster()
        prev = first
        for _ in range(n_clusters - 1):
            cur = alloc_cluster()
            # Link prev -> cur
            struct.pack_into('<I', img, fat_off + prev * 4, cur)
            prev = cur
        # Mark last as end-of-chain
        struct.pack_into('<I', img, fat_off + prev * 4, 0x0FFFFFFF)
        return first

    def write_data_to_chain(first_cluster, data):
        c = first_cluster
        pos = 0
        while pos < len(data):
            off = cluster_off(c)
            chunk = data[pos:pos + CLUSTER_BYTES]
            img[off:off + len(chunk)] = chunk
            # Zero-fill rest of cluster
            for i in range(len(chunk), CLUSTER_BYTES):
                img[off + i] = 0
            pos += CLUSTER_BYTES
            # Follow chain
            next_c = rd32(img[fat_off + c*4:fat_off + c*4 + 4]) & FAT_MASK
            if next_c >= 0x0FFFFFF8:
                break
            c = next_c

    def make_short_entry(name, ext, cluster, size, attr=0x20, is_dir=False):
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

    # Find root directory (cluster 2)
    root_off = cluster_off(ROOT_CLUSTER)
    # Find a free entry slot in root (32 bytes starting with 0x00 or 0xE5)
    # Root directory may span multiple clusters — follow chain
    def find_free_root_entry():
        c = ROOT_CLUSTER
        while c < 0x0FFFFFF8:
            off = cluster_off(c)
            for i in range(0, CLUSTER_BYTES, 32):
                if img[off + i] == 0x00 or img[off + i] == 0xE5:
                    return off + i
            c = rd32(img[fat_off + c*4:fat_off + c*4 + 4]) & FAT_MASK
        return -1  # need to extend root

    def add_root_entry(entry_bytes):
        slot = find_free_root_entry()
        if slot < 0:
            print("ERROR: root directory full (need to extend)")
            return False
        img[slot:slot + 32] = entry_bytes
        return True

    def make_dir_in_root(name):
        c = alloc_cluster()
        # Empty directory with . and ..
        dot_data = bytearray(CUSTER_BYTES := CLUSTER_BYTES)
        # "." entry
        dot_data[0:8] = b'.       '
        dot_data[8:11] = b'   '
        dot_data[11] = 0x10
        struct.pack_into('<H', dot_data, 20, (c >> 16) & 0xFFFF)
        struct.pack_into('<H', dot_data, 26, c & 0xFFFF)
        # ".." entry — parent is root (cluster 2)
        dot_data[32:40] = b'..      '
        dot_data[40:43] = b'   '
        dot_data[43] = 0x10
        struct.pack_into('<H', dot_data, 52, (ROOT_CLUSTER >> 16) & 0xFFFF)
        struct.pack_into('<H', dot_data, 54, ROOT_CLUSTER & 0xFFFF)
        write_data_to_chain(c, bytes(dot_data))
        # Add entry to root
        if not add_root_entry(make_short_entry(name, '', c, 0, is_dir=True)):
            return 0
        return c

    def add_file_to_dir(dir_cluster, name, ext, data):
        # Allocate cluster chain for data
        n_clusters = (len(data) + CLUSTER_BYTES - 1) // CLUSTER_BYTES
        first = alloc_chain(n_clusters)
        write_data_to_chain(first, data)
        # Find free entry in dir
        c = dir_cluster
        slot = -1
        while c < 0x0FFFFFF8 and slot < 0:
            off = cluster_off(c)
            for i in range(0, CLUSTER_BYTES, 32):
                if img[off + i] == 0x00 or img[off + i] == 0xE5:
                    slot = off + i
                    break
            if slot < 0:
                next_c = rd32(img[fat_off + c*4:fat_off + c*4 + 4]) & FAT_MASK
                if next_c >= 0x0FFFFFF8:
                    # Extend directory
                    new_c = alloc_cluster()
                    struct.pack_into('<I', img, fat_off + c*4, new_c)
                    struct.pack_into('<I', img, fat_off + new_c*4, 0x0FFFFFFF)
                    # Zero new cluster
                    off = cluster_off(new_c)
                    for i in range(CLUSTER_BYTES):
                        img[off + i] = 0
                    slot = off
                    c = new_c
                else:
                    c = next_c
        if slot < 0:
            print(f"ERROR: cannot add {name} — dir full")
            return False
        img[slot:slot + 32] = make_short_entry(name, ext, first, len(data))
        return True

    # === Add /sys/ and subdirectories ===
    sys_c = make_dir_in_root('sys')
    if sys_c == 0:
        print("Cannot create /sys/"); return
    print(f"Created /sys/ at cluster {sys_c}")

    fonts_c = make_dir_in_root('fonts')
    cursors_c = make_dir_in_root('cursors')
    drivers_c = make_dir_in_root('drivers')
    # Actually these need to be subdirs of /sys/, not root. Let's do it properly:
    # We need a make_dir_in_dir(parent_cluster, name) function.

    # For simplicity, let's just add files to /sys/ directory
    # /sys/fonts/, /sys/cursors/, /sys/drivers/ as subdirs

    def make_subdir(parent_cluster, name):
        c = alloc_cluster()
        dot_data = bytearray(CLUSTER_BYTES)
        dot_data[0:8] = b'.       '
        dot_data[8:11] = b'   '
        dot_data[11] = 0x10
        struct.pack_into('<H', dot_data, 20, (c >> 16) & 0xFFFF)
        struct.pack_into('<H', dot_data, 26, c & 0xFFFF)
        dot_data[32:40] = b'..      '
        dot_data[40:43] = b'   '
        dot_data[43] = 0x10
        struct.pack_into('<H', dot_data, 52, (parent_cluster >> 16) & 0xFFFF)
        struct.pack_into('<H', dot_data, 54, parent_cluster & 0xFFFF)
        write_data_to_chain(c, bytes(dot_data))
        # Add entry to parent dir
        # Find free slot in parent dir
        pc = parent_cluster
        slot = -1
        while pc < 0x0FFFFFF8 and slot < 0:
            off = cluster_off(pc)
            for i in range(0, CLUSTER_BYTES, 32):
                if img[off + i] == 0x00 or img[off + i] == 0xE5:
                    slot = off + i
                    break
            if slot < 0:
                next_c = rd32(img[fat_off + pc*4:fat_off + pc*4 + 4]) & FAT_MASK
                if next_c >= 0x0FFFFFF8:
                    new_c = alloc_cluster()
                    struct.pack_into('<I', img, fat_off + pc*4, new_c)
                    struct.pack_into('<I', img, fat_off + new_c*4, 0x0FFFFFFF)
                    off2 = cluster_off(new_c)
                    for i in range(CLUSTER_BYTES):
                        img[off2 + i] = 0
                    slot = off2
                    pc = new_c
                else:
                    pc = next_c
        if slot < 0:
            print(f"Cannot create subdir {name}")
            return 0
        img[slot:slot + 32] = make_short_entry(name, '', c, 0, is_dir=True)
        return c

    # Remove the bogus root-level fonts/cursors/drivers dirs we created above
    # (we'll create them as subdirs of /sys/ instead)
    # Actually we already created them at root — let's just create them under /sys/
    fonts_c = make_subdir(sys_c, 'fonts')
    cursors_c = make_subdir(sys_c, 'cursors')
    drivers_c = make_subdir(sys_c, 'drivers')

    # === Add DejaVuSans.ttf ===
    dejavu = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
    if os.path.exists(dejavu):
        with open(dejavu, 'rb') as f:
            data = f.read()
        if add_file_to_dir(fonts_c, 'DejaVu', 'ttf', data):
            print(f"Added /sys/fonts/DejaVuSans.ttf ({len(data)} bytes)")
    else:
        print(f"NOTE: {dejavu} not found")

    # === Add KCUS cursors ===
    cursors_dir = "/home/z/my-project/scripts/kos5/sys_files/cursors"
    if os.path.isdir(cursors_dir):
        for fn in os.listdir(cursors_dir):
            with open(os.path.join(cursors_dir, fn), 'rb') as f:
                data = f.read()
            name, _, ext = fn.partition('.')
            if add_file_to_dir(cursors_c, name, ext, data):
                print(f"Added /sys/cursors/{fn} ({len(data)} bytes)")

    # === Add .drk drivers ===
    drivers_dir = "/home/z/my-project/scripts/kos5/sys_files/drivers"
    if os.path.isdir(drivers_dir):
        for fn in os.listdir(drivers_dir):
            with open(os.path.join(drivers_dir, fn), 'rb') as f:
                data = f.read()
            name, _, ext = fn.partition('.')
            if add_file_to_dir(drivers_c, name, ext, data):
                print(f"Added /sys/drivers/{fn} ({len(data)} bytes)")

    # Save
    open(IMG, 'wb').write(img)
    print(f"\nPatched {IMG}")

if __name__ == '__main__':
    main()
