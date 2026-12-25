#!/usr/bin/env python3
"""Докачка новых пакетов в deb-кеш (openbox, tint2, jgmenu + зависимости)."""
import importlib.util, os, concurrent.futures as cf

B = "/home/z/my-project/build"
spec = importlib.util.spec_from_file_location("pkgbuild", "/home/z/my-project/scripts/pkgbuild.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

pkgs = m.parse_index()
roots = ["openbox", "tint2", "jgmenu"]
needed, missing = m.resolve(pkgs, roots)
total = sum(int(st.get("Size", 0)) for st in needed.values())
print(f"к докачке: {len(needed)} пакетов, {total/1e6:.1f} MB")
if missing:
    print("НЕ НАЙДЕНЫ:")
    for who, alts in missing:
        print("  ", who, alts)

have = 0
for name, st in sorted(needed.items()):
    fn = os.path.join(B, "debs", os.path.basename(st["Filename"]))
    if os.path.exists(fn) and os.path.getsize(fn) > 0:
        continue
    have += 1
    print("новый:", os.path.basename(st["Filename"]))
with cf.ThreadPoolExecutor(max_workers=8) as ex:
    jobs = [(m.MIRROR + st["Filename"], os.path.join(B, "debs", os.path.basename(st["Filename"])))
            for st in needed.values()]
    list(ex.map(m.download, jobs))
print("готово; скачано новых:", have)
