#!/usr/bin/env python3
"""Извлечение dev-пакетов (заголовки для компиляции) в отдельный каталог."""
import importlib.util, os, subprocess, sys, concurrent.futures

B = "/home/z/my-project/build"
spec = importlib.util.spec_from_file_location("pkgbuild", "/home/z/my-project/scripts/pkgbuild.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

target = sys.argv[1]
roots = sys.argv[2].split(",")

pkgs = m.parse_index()
# только целевые пакеты + зависимости, БЕЗ base_required
needed, missing = m.resolve(pkgs, roots)
total = sum(int(st.get("Size", 0)) for st in needed.values())
print(f"dev: {len(needed)} пакетов, {total/1e6:.1f} MB")
if missing:
    print("НЕ НАЙДЕНЫ:")
    for who, alts in missing:
        print("  ", who, alts)

os.makedirs(os.path.join(B, "debs"), exist_ok=True)
jobs = [(m.MIRROR + st["Filename"], os.path.join(B, "debs", os.path.basename(st["Filename"])))
        for st in needed.values()]
with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
    list(ex.map(m.download, jobs))

os.makedirs(target, exist_ok=True)
for name, st in sorted(needed.items()):
    fn = os.path.join(B, "debs", os.path.basename(st["Filename"]))
    subprocess.run(["dpkg-deb", "-x", fn, target], check=True)
print("распаковано в", target)
