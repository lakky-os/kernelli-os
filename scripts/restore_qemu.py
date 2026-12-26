#!/usr/bin/env python3
"""Восстановление QEMU+OVMF из Debian-индекса в tools/qemu (использует pkgbuild.py)."""
import importlib.util, os, subprocess, sys

B = "/home/z/my-project/build"
spec = importlib.util.spec_from_file_location("pkgbuild", "/home/z/my-project/kernelli-os/scripts/pkgbuild.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

pkgs = m.parse_index()
roots = ["qemu-system-x86", "qemu-system-common", "qemu-system-data",
         "ovmf", "seabios", "vgabios", "ipxe-qemu"]
needed, missing = m.resolve(pkgs, roots)
total = sum(int(st.get("Size", 0)) for st in needed.values())
print(f"к установке: {len(needed)} пакетов, {total/1e6:.1f} MB")
if missing:
    print("НЕ НАЙДЕНЫ:")
    for who, alts in missing:
        print("  ", who, alts)

os.makedirs(os.path.join(B, "debs"), exist_ok=True)
jobs = []
for st in needed.values():
    dest = os.path.join(B, "debs", os.path.basename(st["Filename"]))
    jobs.append((m.MIRROR + st["Filename"], dest))
got = 0
import concurrent.futures as cf
with cf.ThreadPoolExecutor(max_workers=8) as ex:
    for dest, flag in ex.map(m.download, jobs):
        got += flag
print(f"скачано новых: {got}")

target = os.path.join(B, "tools", "qemu")
os.makedirs(target, exist_ok=True)
for name, st in sorted(needed.items()):
    fn = os.path.join(B, "debs", os.path.basename(st["Filename"]))
    r = subprocess.run(["dpkg-deb", "-x", fn, target])
    if r.returncode != 0:
        sys.exit(f"ОШИБКА распаковки {name}")
print("распаковано в", target)
