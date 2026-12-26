#!/usr/bin/env python3
"""Сборка initramfs: cpio 'newc' из дерева + device-ноды, сжатие xz."""
import os, sys, subprocess, stat

BUILD = "os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build"))"
TREE = os.path.join(BUILD, "initramfs")
OUT = os.path.join(BUILD, "initrd")

#Device-ноды, которые нельзя создать mknod-ом без root
DEVNODES = {
    "dev/console": (stat.S_IFCHR, 0o600, 5, 1),
    "dev/null": (stat.S_IFCHR, 0o666, 1, 3),
    "dev/tty": (stat.S_IFCHR, 0o666, 5, 0),
    "dev/zero": (stat.S_IFCHR, 0o666, 1, 5),
}

def cpio_entry(name, mode, uid=0, gid=0, size=0, nlink=1, rdev=(0, 0), data=b""):
    if isinstance(name, str):
        name = name.encode()
    fields = {
        "ino": 0, "mode": mode, "uid": uid, "gid": gid,
        "nlink": nlink, "mtime": 0, "filesize": size,
        "devmajor": 0, "devminor": 0, "rdevmajor": rdev[0], "rdevminor": rdev[1],
        "namesize": len(name) + 1, "check": 0,
    }
    hdr = b"070701" + b"".join(f"{v:08X}".encode() for v in fields.values())
    rec = hdr + name + b"\0"
    if len(rec) % 4:
        rec += b"\0" * (4 - len(rec) % 4)
    rec += data
    if len(data) % 4:
        rec += b"\0" * (4 - len(data) % 4)
    return rec

def main():
    out_cpio = OUT + ".cpio"
    count = 0
    with open(out_cpio, "wb") as f:
        # сначала device-ноды (консоль критична)
        for name, (typ, mode, maj, mi) in DEVNODES.items():
            f.write(cpio_entry(name, typ | mode, rdev=(maj, mi)))
            count += 1
        for root, dirs, files in os.walk(TREE):
            rel = os.path.relpath(root, TREE)
            if rel == ".":
                rel = ""
            for d in sorted(dirs):
                full = os.path.join(root, d)
                n = os.path.join(rel, d)
                st = os.lstat(full)
                f.write(cpio_entry(n, (st.st_mode & 0o7777) | stat.S_IFDIR, nlink=2))
                count += 1
            for fn in sorted(files):
                full = os.path.join(root, fn)
                n = os.path.join(rel, fn)
                st = os.lstat(full)
                if stat.S_ISLNK(st.st_mode):
                    target = os.readlink(full)
                    f.write(cpio_entry(n, stat.S_IFLNK | 0o777, size=len(target),
                                       data=target.encode(), nlink=1))
                    count += 1
                elif stat.S_ISREG(st.st_mode):
                    with open(full, "rb") as src:
                        data = src.read()
                    f.write(cpio_entry(n, stat.S_IFREG | (st.st_mode & 0o7777),
                                       size=len(data), data=data, nlink=1))
                    count += 1
        trailer = b"TRAILER!!!"
        f.write(cpio_entry(trailer, 0, size=0))
        pos = f.tell()
        pad = (512 - pos % 512) % 512
        f.write(b"\0" * pad)
    print(f"cpio: {count} записей, {os.path.getsize(out_cpio)/1e6:.1f} MB")
    # сжатие xz (ядро Debian: CONFIG_RD_XZ=y)
    subprocess.run(["xz", "-9e", "-T2", "--check=crc32", "-f", out_cpio], check=True)
    os.replace(out_cpio + ".xz", OUT + ".xz")
    print(f"initrd: {OUT}.xz, {os.path.getsize(OUT + '.xz')/1e6:.1f} MB")

if __name__ == "__main__":
    main()
