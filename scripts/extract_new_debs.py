#!/usr/bin/env python3
"""Распаковка НОВЫХ deb-пакетов в rootfs: берёт resolved-список манифеста,
пропускает пакеты, уже присутствующие в rootfs/var/lib/dpkg/status.
Так уже настроенные пакеты не затираются дефолтными конфигами из deb.
Использование: extract_new_debs.py <manifest.txt> [ROOTFS]
"""
import os, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fetch_debs as F

manifest_path = sys.argv[1]
ROOTFS = sys.argv[2] if len(sys.argv) > 2 else "/home/z/my-project/build/rootfs"
STATUS = f"{ROOTFS}/var/lib/dpkg/status"

manifest = [l.strip() for l in open(manifest_path) if l.strip() and not l.startswith("#")]
pkgs = F.load_index()

def rootfs_installed():
    names = set()
    with open(STATUS, encoding="utf-8", errors="replace") as f:
        for line in f:
            if line.startswith("Package: "):
                names.add(line[9:].strip())
    return names

have = rootfs_installed()
order = F.resolve(manifest, pkgs, skip_installed=False)
new = [p for p in order if p not in have]
print(f"resolved всего: {len(order)}, уже в rootfs: {len(order) - len(new)}, распаковываем: {len(new)}")

ok = fail = 0
missing = []
for p in order:
    if p in have:
        continue
    if p not in pkgs:
        missing.append(p)
        continue
    fn = pkgs[p]["Filename"]
    dest = os.path.join(F.CACHE, os.path.basename(fn))
    if not os.path.exists(dest) or os.path.getsize(dest) == 0:
        # докачиваем точечно (пакет был пропущен как host-installed)
        try:
            F.http_get(F.BASE + "/" + fn, dest)
        except Exception as e:
            print(f"  !! докачка {p}: {e}")
            missing.append(p)
            continue
    r = subprocess.run(["dpkg-deb", "-x", dest, ROOTFS], capture_output=True, text=True)
    if r.returncode == 0:
        ok += 1
    else:
        fail += 1
        print(f"  !! распаковка {p}: {r.stderr[-120:]}")

print(f"распаковано: {ok}, ошибок: {fail}, недоступно: {len(missing)} {missing[:8]}")

# дописываем статус новых пакетов (как делает rebuild_rootfs.sh)
with open(STATUS, "a", encoding="utf-8") as f:
    for p in order:
        if p in have or p not in pkgs:
            continue
        cur = pkgs[p]
        f.write("Status: install ok installed\n")
        f.write(f"Package: {p}\n")
        f.write(f"Version: {cur.get('Version', 'unknown')}\n")
        f.write(f"Architecture: {cur.get('Architecture', 'amd64')}\n")
        f.write(f"Installed-Size: {cur.get('Installed-Size', '0')}\n\n")
print("status дополнен")
