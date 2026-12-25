#!/usr/bin/env python3
"""patch_assets.py — add /sys/buttons/ PNG files to FAT32 and verify cursors/fonts.
Also renames files so kernel can find them with short names.
"""
import struct, os, sys

IMG = "/home/z/my-project/scripts/kos5/build/fat32_gtk.img"
ASSETS = "/home/z/my-project/scripts/kos5/sys_files"

SECTOR = 512
SPC = 8
RESERVED = 1
NFATS = 1
FAT_SECTORS = 128
DATA_START = RESERVED + NFATS * FAT_SECTORS
CLUSTER_BYTES = SPC * SECTOR
FAT_MASK = 0x0FFFFFFF

def main():
    img = bytearray(open(IMG, 'rb').read())
    fat_off = RESERVED * SECTOR

    # Find next free cluster
    next_free = 0
    for i in range(3, FAT_SECTORS * SECTOR // 4):
        v = struct.unpack_from('<I', img, fat_off + i*4)[0] & FAT_MASK
        if v == 0:
            next_free = i
            break
    print(f"Next free cluster: {next_free}")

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

    def find_free_slot_in_dir(dir_cluster):
        """Find a free 32-byte slot in directory, extending if needed."""
        c = dir_cluster
        while c < 0x0FFFFFF8:
            off = cluster_off(c)
            for i in range(0, CLUSTER_BYTES, 32):
                if img[off + i] == 0 or img[off + i] == 0xE5:
                    return off + i
            nxt = struct.unpack_from('<I', img, fat_off + c*4)[0] & FAT_MASK
            if nxt >= 0x0FFFFFF8:
                # Extend directory
                new_c = alloc_cluster()
                struct.pack_into('<I', img, fat_off + c*4, new_c)
                struct.pack_into('<I', img, fat_off + new_c*4, 0x0FFFFFFF)
                off2 = cluster_off(new_c)
                for i in range(CLUSTER_BYTES): img[off2 + i] = 0
                return off2
            c = nxt
        return -1

    def add_file_to_dir(dir_cluster, short_name, short_ext, data):
        n = (len(data) + CLUSTER_BYTES - 1) // CLUSTER_BYTES
        fc = alloc_chain(n)
        write_data(fc, data)
        slot = find_free_slot_in_dir(dir_cluster)
        if slot < 0:
            print(f"ERROR: no slot for {short_name}")
            return False
        entry = make_short(short_name, short_ext, fc, len(data))
        img[slot:slot+32] = entry
        print(f"  Added {short_name}.{short_ext} ({len(data)} bytes, cluster {fc})")
        return True

    def make_subdir(parent_cluster, name):
        c = alloc_cluster()
        # Create . and .. entries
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
        write_data(c, bytes(dot_data))
        # Add entry to parent
        slot = find_free_slot_in_dir(parent_cluster)
        if slot < 0: return 0
        img[slot:slot+32] = make_short(name, '', c, 0, is_dir=True)
        return c

    # Find /sys/ directory (first one, cluster 20)
    # Read root dir to find SYS
    sys_cluster = 0
    c = 2  # root
    while c < 0x0FFFFFF8:
        off = cluster_off(c)
        for i in range(0, CLUSTER_BYTES, 32):
            e = img[off+i:off+i+32]
            if e[0] == 0: break
            if e[0] == 0xE5: continue
            if e[11] == 0x0F: continue
            name = e[0:8].decode('ascii', errors='replace').rstrip()
            if name.upper() == 'SYS' and (e[11] & 0x10):
                start = struct.unpack_from('<H', e, 26)[0] | (struct.unpack_from('<H', e, 20)[0] << 16)
                sys_cluster = start
                break
        if sys_cluster: break
        c = struct.unpack_from('<I', img, fat_off + c*4)[0] & FAT_MASK

    if not sys_cluster:
        print("ERROR: /sys/ not found")
        return

    print(f"/sys/ at cluster {sys_cluster}")

    # Create /sys/buttons/ directory
    buttons_cluster = make_subdir(sys_cluster, 'BUTTONS')
    if buttons_cluster:
        print(f"Created /sys/buttons/ at cluster {buttons_cluster}")

        # Add button PNGs
        buttons_dir = os.path.join(ASSETS, 'buttons')
        if os.path.isdir(buttons_dir):
            for fn in sorted(os.listdir(buttons_dir)):
                if not fn.endswith('.png'): continue
                fpath = os.path.join(buttons_dir, fn)
                with open(fpath, 'rb') as f:
                    data = f.read()
                # 8.3 name: CLOSE.PNG, MINIM.PNG, MAXIM.PNG
                base = fn[:-4].upper()[:5]
                add_file_to_dir(buttons_cluster, base, 'PNG', data)

    # Verify cursors — check if DEFAULT.KCU exists
    # The kernel looks for 'default.kcus' but FAT32 8.3 gives DEFAULT.KCU
    # We need to fix the kernel to search case-insensitive and try .KCU extension
    # OR rename files. Let's also add a proper DEFAULT.KCUS (but 8.3 limits to .KCU)
    # Actually FAT32 with LFN can store 'default.kcus'. Let's add LFN entry.

    # For now, let's verify existing cursors
    print("\n=== Verifying cursors ===")
    # /sys/cursors/ is at cluster 25
    cursors_cluster = 25
    c = cursors_cluster
    while c < 0x0FFFFFF8:
        off = cluster_off(c)
        for i in range(0, CLUSTER_BYTES, 32):
            e = img[off+i:off+i+32]
            if e[0] == 0: break
            if e[0] == 0xE5: continue
            if e[11] == 0x0F: continue
            name = e[0:8].decode('ascii', errors='replace').rstrip()
            ext = e[8:11].decode('ascii', errors='replace').rstrip()
            start = struct.unpack_from('<H', e, 26)[0] | (struct.unpack_from('<H', e, 20)[0] << 16)
            size = struct.unpack_from('<I', e, 28)[0]
            print(f"  {name}.{ext}: cluster={start}, size={size}")
        c = struct.unpack_from('<I', img, fat_off + c*4)[0] & FAT_MASK

    # Save
    open(IMG, 'wb').write(img)
    print(f"\nPatched {IMG}")

if __name__ == '__main__':
    main()
