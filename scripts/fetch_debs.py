#!/usr/bin/env python3
"""Загрузка deb-пакетов Debian trixie по манифесту с рекурсивным разрешением зависимостей.
Использование: fetch_debs.py <manifest.txt> [--extract PREFIX] [--include-installed]
Скачивает в build/debs; с --extract распаковывает dpkg-deb -x в PREFIX.
"""
import gzip, io, os, re, subprocess, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor

BASE = "http://deb.debian.org/debian"
SUITE, ARCH = "trixie", "amd64"
ROOT = os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build"))
CACHE = f"{ROOT}/debs"
# компоненты: main + non-free-firmware (прошивки wifi/звука) + non-free
COMPONENTS = ["main", "non-free-firmware", "non-free"]
IDX = f"{ROOT}/Packages.gz"          # сводный индекс (все компоненты)
IDX_MAIN = f"{ROOT}/Packages-main.gz"

def http_get(url, dest=None):
    req = urllib.request.Request(url, headers={"User-Agent": "icelive-builder/1.1"})
    with urllib.request.urlopen(req, timeout=120) as r:
        data = r.read()
    if dest:
        with open(dest, "wb") as f:
            f.write(data)
    return data

def load_index():
    """Сводный индекс main + non-free-firmware + non-free (кеш < 24ч или при отсутствии)."""
    import time
    need = (not os.path.exists(IDX)) or os.path.getsize(IDX) < 1000000 \
           or (time.time() - os.path.getmtime(IDX)) > 86400
    if need:
        import shutil
        if not os.path.exists(IDX_MAIN) or os.path.getsize(IDX_MAIN) < 1000000 \
           or (time.time() - os.path.getmtime(IDX_MAIN)) > 86400:
            http_get(f"{BASE}/dists/{SUITE}/main/binary-{ARCH}/Packages.gz", IDX_MAIN)
        merged = {}
        for comp in COMPONENTS:
            cidx = f"{ROOT}/Packages-{comp}.gz"
            try:
                http_get(f"{BASE}/dists/{SUITE}/{comp}/binary-{ARCH}/Packages.gz", cidx)
            except Exception as e:
                print(f"  ! индекс {comp}: {e}")
                if comp == "main":
                    shutil.copyfile(IDX_MAIN, cidx)
            with gzip.open(cidx, "rt", encoding="utf-8", errors="replace") as f:
                cur, last = {}, None
                for line in f:
                    if line == "\n":
                        if "Package" in cur:
                            merged.setdefault(cur["Package"], cur)
                        cur, last = {}, None
                        continue
                    if line[0] in " \t" and last:
                        cur[last] += "\n" + line.strip()
                        continue
                    if ":" in line:
                        last, val = line.split(":", 1)
                        cur[last] = val.strip()
        with gzip.open(IDX, "wt", encoding="utf-8") as f:
            for p in merged.values():
                for k, v in p.items():
                    v1 = v.replace("\n", "\n ") if "\n" in v else v
                    f.write(f"{k}: {v1}\n")
                f.write("\n")
    pkgs = {}
    with gzip.open(IDX, "rt", encoding="utf-8", errors="replace") as f:
        cur = {}
        last = None
        for line in f:
            if line == "\n":
                if "Package" in cur:
                    pkgs[cur["Package"]] = cur
                cur, last = {}, None
                continue
            if line[0] in " \t" and last:
                cur[last] += "\n" + line.strip()
                continue
            if ":" in line:
                last, val = line.split(":", 1)
                cur[last] = val.strip()
    return pkgs

def installed_names():
    names = set()
    with open("/var/lib/dpkg/status", encoding="utf-8", errors="replace") as f:
        for line in f:
            if line.startswith("Package: "):
                names.add(line[9:].strip())
    return names

def deps_of(pkg):
    raw = pkg.get("Depends", "")
    out = []
    for group in re.split(r"\s*,\s*", raw):
        if not group:
            continue
        out.append([re.match(r"([a-z0-9][a-z0-9.+-]*)", a).group(1)
                    for a in re.split(r"\s*\|\s*", group)])
    return out

def resolve(manifest, pkgs, skip_installed):
    inst = installed_names() if skip_installed else set()
    todo, seen, order = [], set(), []
    for m in manifest:
        if m in pkgs and m not in seen:
            todo.append(m)
    while todo:
        p = todo.pop()
        if p in seen:
            continue
        seen.add(p)
        if skip_installed and p in inst:
            continue
        if p not in pkgs:
            print("  ! нет в индексе:", p)
            continue
        order.append(p)
        for alts in deps_of(pkgs[p]):
            pick = next((a for a in alts if a in pkgs), None)
            if pick and pick not in seen:
                todo.append(pick)
    return order

def main():
    args = sys.argv[1:]
    manifest_path = args[0]
    extract = None
    skip_installed = True
    if "--extract" in args:
        extract = args[args.index("--extract") + 1]
    if "--include-installed" in args:
        skip_installed = False
    manifest = [l.strip() for l in open(manifest_path) if l.strip() and not l.startswith("#")]
    os.makedirs(CACHE, exist_ok=True)
    pkgs = load_index()
    order = resolve(manifest, pkgs, skip_installed)
    print(f"к загрузке: {len(order)} пакетов")

    def dl(name):
        fn = pkgs[name]["Filename"]
        dest = os.path.join(CACHE, os.path.basename(fn))
        if os.path.exists(dest) and os.path.getsize(dest) > 0:
            return name, dest, 0
        try:
            http_get(BASE + "/" + fn, dest)
            return name, dest, 1
        except Exception as e:
            print("  !! ошибка", name, e)
            return name, dest, -1

    got = 0
    with ThreadPoolExecutor(max_workers=10) as ex:
        for name, dest, st in ex.map(dl, order):
            if st == 1:
                got += 1
    print(f"скачано новых: {got}, всего файлов в кеше: {len(os.listdir(CACHE))}")

    if extract:
        os.makedirs(extract, exist_ok=True)
        ok = fail = 0
        for p in order:
            fn = pkgs[p]["Filename"]
            dest = os.path.join(CACHE, os.path.basename(fn))
            r = subprocess.run(["dpkg-deb", "-x", dest, extract],
                               capture_output=True, text=True)
            if r.returncode == 0:
                ok += 1
            else:
                fail += 1
                print("  !! распаковка", p, r.stderr[-120:])
        print(f"распаковано: {ok}, ошибок: {fail} -> {extract}")

if __name__ == "__main__":
    main()
