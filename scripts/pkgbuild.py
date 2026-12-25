#!/usr/bin/env python3
"""Мини-резолвер Debian-пакетов: без root, без apt.
Разбирает Packages, разрешает Depends/Pre-Depends, качает и распаковывает
в rootfs, генерирует /var/lib/dpkg/status."""
import re, os, sys, subprocess, urllib.request, concurrent.futures as cf

BUILD = "/home/z/my-project/build"
INDEX = os.path.join(BUILD, "Packages")
ROOTFS = os.path.join(BUILD, "rootfs")
MIRROR = "https://deb.debian.org/debian/"
UA = {"User-Agent": "pkgbuild/1.0 (live-image builder)"}

def parse_index():
    pkgs = {}
    cur = {}
    with open(INDEX, encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line:
                if cur.get("Package"):
                    name, arch = cur["Package"], cur.get("Architecture", "all")
                    key = (name, "amd64" if arch in ("amd64", "all") else arch)
                    prev = pkgs.get(name)
                    if prev is None or (arch == "amd64" and prev.get("Architecture") != "amd64"):
                        pkgs[name] = cur
                    cur = {}
                continue
            if line[0] in " \t":
                continue
            if ":" in line:
                k, v = line.split(":", 1)
                cur[k.strip()] = v.strip()
    return pkgs

def dep_names(field):
    out = []
    if not field:
        return out
    for group in field.split(","):
        alts = []
        for alt in group.strip().split("|"):
            name = re.sub(r"\([^)]*\)", "", alt).strip()
            name = name.split(":")[0]
            if name:
                alts.append(name)
        if alts:
            out.append(alts)
    return out

def resolve(pkgs, roots):
    needed = {}
    missing = []
    def visit(name, chain):
        if name in needed:
            return True
        if name not in pkgs:
            return False
        st = pkgs[name]
        needed[name] = st
        for alts in dep_names(st.get("Pre-Depends")) + dep_names(st.get("Depends")):
            ok = False
            for a in alts:
                if a == name or visit(a, chain + [name]):
                    ok = True
                    break
            if not ok:
                missing.append((name, alts))
        return True
    for r in roots:
        if not visit(r, []):
            missing.append(("<root>", [r]))
    return needed, missing

def download(args):
    url, dest = args
    if os.path.exists(dest) and os.path.getsize(dest) > 0:
        return dest, 0
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=60) as r, open(dest + ".part", "wb") as f:
        while True:
            chunk = r.read(1 << 20)
            if not chunk:
                break
            f.write(chunk)
    os.replace(dest + ".part", dest)
    return dest, 1

def human(n):
    for u in ("B", "KiB", "MiB", "GiB"):
        if n < 1024 or u == "GiB":
            return f"{n:.1f} {u}"
        n /= 1024

def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "list"
    global ROOTFS
    if len(sys.argv) > 3:
        ROOTFS = sys.argv[3]
    pkgs = parse_index()
    print(f"индекс: {len(pkgs)} пакетов")
    base_required = [n for n, st in pkgs.items()
                     if st.get("Essential") == "yes" or st.get("Priority") == "required"]
    extra = sys.argv[2].split(",") if len(sys.argv) > 2 and sys.argv[2] else []
    roots = base_required + extra
    needed, missing = resolve(pkgs, roots)
    total = sum(int(st.get("Installed-Size", 0)) for st in needed.values()) * 1024
    dl = sum(int(st.get("Size", 0)) for st in needed.values())
    print(f"к установке: {len(needed)} пакетов; ~{human(total)} на диске, {human(dl)} скачать")
    if missing:
        print("НЕ НАЙДЕНЫ (пропущены):")
        for who, alts in missing:
            print(f"  {who}: {alts}")
    if mode == "list":
        return
    os.makedirs(ROOTFS, exist_ok=True)
    cache = os.path.join(BUILD, "debs")
    os.makedirs(cache, exist_ok=True)
    jobs = []
    for st in needed.values():
        fn = os.path.join(cache, os.path.basename(st["Filename"]))
        jobs.append((MIRROR + st["Filename"], fn))
    got = 0
    with cf.ThreadPoolExecutor(max_workers=8) as ex:
        for dest, flag in ex.map(download, jobs):
            got += flag
    print(f"скачано новых: {got}")
    order = sorted(needed.items())
    for name, st in order:
        fn = os.path.join(cache, os.path.basename(st["Filename"]))
        r = subprocess.run(["dpkg-deb", "-x", fn, ROOTFS])
        if r.returncode != 0:
            sys.exit(f"ОШИБКА распаковки {name}")
    print("распаковано в", ROOTFS)
    dp = os.path.join(ROOTFS, "var/lib/dpkg")
    for d in ("info", "updates", "triggers"):
        os.makedirs(os.path.join(dp, d), exist_ok=True)
    status = os.path.join(dp, "status")
    if not os.path.exists(status):
        open(status, "w").close()
    with open(status, "a", encoding="utf-8") as f:
        for name, st in order:
            f.write(f"Status: install ok installed\n")
            f.write(f"Package: {name}\n")
            f.write(f"Version: {st.get('Version','')}\n")
            f.write(f"Architecture: {st.get('Architecture','amd64')}\n")
            f.write(f"Maintainer: {st.get('Maintainer','')}\n")
            f.write(f"Installed-Size: {st.get('Installed-Size','0')}\n")
            f.write(f"Description: {st.get('Description','(no description)').splitlines()[0]}\n")
            f.write("\n")
    print("dpkg status записан")

if __name__ == "__main__":
    main()
