#!/usr/bin/env python3
"""incremental_fill.py — добавляет в существующую rootfs пакеты, которых нет в
var/lib/dpkg/status (после догрузки deb-кеша), и регенерирует status из ВСЕХ debs.
Использование: incremental_fill.py [BUILDDIR]
"""
import os, re, subprocess, sys

B = sys.argv[1] if len(sys.argv) > 1 else "/tmp/my-project/build"
R = f"{B}/rootfs"
DEBS = f"{B}/debs"
EXCLUDE_RE = re.compile(
    r"busybox-static|xorriso|grub-common|grub-pc-bin|grub-efi-amd64-bin|mtools|"
    r"squashfs-tools|^fdisk_|libisoburn1t64|libisofs6t64|libburn4t64|libjte2|"
    r"libdevmapper1.02.1|linux-image-amd64_|linux-image-6.12|qemu-system|qemu-utils|"
    r"seabios|ipxe-qemu"
)

# 1) какие пакеты уже в status (терпимо к старым двойным префиксам "Package: Package: X")
status = f"{R}/var/lib/dpkg/status"
have = set()
with open(status, encoding="utf-8", errors="replace") as f:
    for ln in f:
        if ln.startswith("Package: "):
            name = ln.split(":", 1)[1].strip()
            if name.startswith("Package: "):
                name = name.split(":", 1)[1].strip()
            have.add(name)

# 2) распаковка только новых
n = fail = 0
for fn in sorted(os.listdir(DEBS)):
    if not fn.endswith(".deb"):
        continue
    if EXCLUDE_RE.search(fn):
        continue
    pkg = re.sub(r"_[^_]+_[^_]+\.deb$", "", fn)
    if pkg in have:
        continue
    deb = f"{DEBS}/{fn}"
    r = subprocess.run(["dpkg-deb", "-x", deb, R], capture_output=True, text=True)
    if r.returncode:
        fail += 1
        print(f"FAIL {fn}: {r.stderr.strip()[:120]}")
    else:
        n += 1
        have.add(pkg)
print(f"доп. распаковано: {n} (ошибок: {fail})")

# 3) регенерация status из всех debs (как rebuild_rootfs.sh)
os.makedirs(f"{R}/var/lib/dpkg/updates", exist_ok=True)
os.makedirs(f"{R}/var/lib/dpkg/triggers", exist_ok=True)
out = []
for fn in sorted(os.listdir(DEBS)):
    if not fn.endswith(".deb") or EXCLUDE_RE.search(fn):
        continue
    deb = f"{DEBS}/{fn}"
    try:
        meta = subprocess.run(
            ["dpkg-deb", "-f", deb, "Package", "Version", "Architecture", "Installed-Size"],
            capture_output=True, text=True, check=True,
        ).stdout.splitlines()
        # dpkg-deb -f печатает строки вида "Field: value" — срезаем префикс поля
        vals = []
        for ln in (meta + ["", "", "", "", ""])[:8]:
            if ": " in ln:
                vals.append(ln.split(": ", 1)[1])
            elif ln:
                vals.append(ln)
        pkg, ver, arch, ins = (vals + ["", "", "", ""])[:4]
    except Exception as e:
        print(f"META-FAIL {fn}: {e}")
        continue
    out.append(f"Status: install ok installed\nPackage: {pkg}\nVersion: {ver}\n"
               f"Architecture: {arch}\nInstalled-Size: {ins}\n\n")
with open(status, "w", encoding="utf-8") as f:
    f.writelines(out)
print(f"status пакетов: {sum(1 for l in out if 'Package: ' in l)}")
