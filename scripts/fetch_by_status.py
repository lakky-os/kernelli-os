#!/usr/bin/env python3
"""Докачка недостающих deb-пакетов: по rootfs/var/lib/dpkg/status + список инструментов.
Индекс: deb.debian.org/debian/dists/trixie/main/binary-amd64/Packages.gz."""
import concurrent.futures, gzip, io, os, sys, time, urllib.request

B = "/home/z/my-project/build"
DEBS = f"{B}/debs"
STATUS = f"{B}/rootfs/var/lib/dpkg/status"
IDX = f"{B}/Packages.idx.gz"

# инструменты для build/tools (restore_tools.sh)
TOOL_PKGS = """xorriso libisoburn1t64 libisofs6t64 libburn4t64 libjte2 libacl1 libattr1
squashfs-tools liblzo2-2 mtools grub-common grub-pc-bin grub-efi-amd64-bin
util-linux fdisk libfdisk1 libmount1 libblkid1 libuuid1 libsmartcols1 libtinfo6
libselinux1 libpcre2-8-0 cpio libgcc-s1 libstdc++6 libdevmapper1.02.1 pkgconf
kmod libzstd1 liblzma5 zlib1g busybox-static
qemu-system-x86 qemu-system-common qemu-system-data qemu-system-gui
seabios ipxe-qemu qemu-utils""".split()

# пакет ядра (в status не попадал — был в EXCLUDE)
EXTRA_PKGS = ["linux-image-6.12.117+deb13-amd64"]


def parse_index() -> dict:
    """Package -> dict(Filename, Version, Size) из Packages.gz."""
    if not os.path.exists(IDX):
        url = "https://deb.debian.org/debian/dists/trixie/main/binary-amd64/Packages.gz"
        for i in range(4):
            try:
                urllib.request.urlretrieve(url, IDX)
                break
            except Exception as e:
                if i == 3:
                    raise
                time.sleep(3)
    raw = gzip.open(IDX, "rb").read().decode("utf-8", "replace")
    idx, cur = {}, {}
    for line in raw.split("\n"):
        if not line.strip():
            if cur.get("Package"):
                idx[cur["Package"]] = cur
            cur = {}
            continue
        if ":" in line:
            k, _, v = line.partition(":")
            cur[k.strip()] = v.strip()
    if cur.get("Package"):
        idx[cur["Package"]] = cur
    return idx


def needed_names() -> set:
    names = set()
    if os.path.exists(STATUS):
        pkg = None
        for line in open(STATUS, encoding="utf-8", errors="replace"):
            line = line.strip()
            if line.startswith("Package: "):
                pkg = line[9:]
            elif line.startswith("Version: ") and pkg:
                names.add(pkg)
                pkg = None
    return names | set(EXTRA_PKGS) | set(TOOL_PKGS)


def fetch(job):
    url, dest = job
    part = dest + ".part"
    for i in range(4):
        try:
            urllib.request.urlretrieve(url, part)
            os.replace(part, dest)
            return ("ok", dest)
        except Exception:
            if i == 3:
                return ("fail", url)
            time.sleep(2 * (i + 1))
    return ("fail", url)


def main():
    os.makedirs(DEBS, exist_ok=True)
    idx = parse_index()
    print(f"индекс: {len(idx)} пакетов")
    want = needed_names()
    missing, have, absent = [], 0, []
    for name in want:
        st = idx.get(name)
        if not st:
            absent.append(name)
            continue
        dest = os.path.join(DEBS, os.path.basename(st["Filename"]))
        if os.path.exists(dest) and os.path.getsize(dest) > 0:
            have += 1
            continue
        missing.append(("https://deb.debian.org/debian/" + st["Filename"], dest))
    print(f"нужно {len(want)}: есть {have}, докачать {len(missing)}, нет в индексе {len(absent)}")
    for n in absent:
        print("  нет в индексе:", n)
    total = 0
    done = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
        for state, obj in ex.map(fetch, missing):
            done += 1
            if done % 25 == 0:
                print(f"  {done}/{len(missing)}")
            if state == "fail":
                print("  FAIL:", obj)
            else:
                total += os.path.getsize(obj)
    print(f"докачано: {len(missing)} файлов, {total/1e6:.1f} MB")


if __name__ == "__main__":
    main()
