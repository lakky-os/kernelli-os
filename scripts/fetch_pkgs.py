#!/usr/bin/env python3
"""Резолвер зависимостей из Packages-индекса + докачка debs."""
import os, sys, re, json, urllib.request

B = "/home/z/my-project/build"
IDX = os.path.join(B, "Packages")

def parse_index():
    pkgs = {}
    cur = {}
    with open(IDX, encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line:
                if cur.get("Package"):
                    pkgs.setdefault(cur["Package"], cur)
                cur = {}
                continue
            if line[0] in " \t":
                if cur and "Depends" not in cur and line.strip().startswith("Depends"):
                    cur["Depends"] = line.strip()[8:].strip()
                continue
            if ":" in line:
                k, v = line.split(":", 1)
                cur[k.strip()] = v.strip()
    if cur.get("Package"):
        pkgs.setdefault(cur["Package"], cur)
    return pkgs

DEP_RE = re.compile(r'^([a-z0-9][a-z0-9.+-]*)')

def dep_names(depstr):
    out = []
    if not depstr:
        return out
    for alt in depstr.split(","):
        m = DEP_RE.match(alt.strip())
        if m:
            out.append(m.group(1))
    return out

def main():
    pkgs = parse_index()
    want = sys.argv[1:]
    seen, order = set(), []
    stack = list(want)
    while stack:
        p = stack.pop()
        if p in seen or p not in pkgs:
            continue
        seen.add(p)
        order.append(p)
        for d in dep_names(pkgs[p].get("Depends")):
            if d not in seen:
                stack.append(d)
    miss = []
    for p in order:
        fn = os.path.basename(pkgs[p]["Filename"])
        dest = os.path.join(B, "debs", fn)
        if os.path.exists(dest) and os.path.getsize(dest) > 0:
            continue
        miss.append((p, fn))
    print(f"пакетов в графе: {len(order)}, докачать: {len(miss)}")
    for p, fn in miss:
        url = "https://deb.debian.org/debian/" + pkgs[p]["Filename"]
        dest = os.path.join(B, "debs", fn)
        try:
            urllib.request.urlretrieve(url, dest + ".part")
            os.replace(dest + ".part", dest)
            print("скачан", fn)
        except Exception as e:
            print("!! ОШИБКА", p, e)

main()
