#!/usr/bin/env python3
"""fix_symlinks.py: usrmerge-симлинки (bin/sbin/lib -> usr/...) + проверка ключевых файлов rootfs."""
import os, sys

R = os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build")) + "/rootfs"

# 1. usrmerge-симлинки
links = {"bin": "usr/bin", "sbin": "usr/sbin", "lib": "usr/lib"}
for name, target in links.items():
    p = os.path.join(R, name)
    if not os.path.lexists(p):
        os.symlink(target, p)
        print(f"симлинк: /{name} -> {target}")

# lib64: обычно каталог со ld-linux; если нет — симлинк на usr/lib64 или usr/lib
p64 = os.path.join(R, "lib64")
if not os.path.lexists(p64):
    if os.path.isdir(os.path.join(R, "usr/lib64")):
        os.symlink("usr/lib64", p64)
    else:
        os.symlink("usr/lib", p64)
    print("симлинк: /lib64")

# 2. проверка ключевых компонентов
checks = [
    "usr/bin/nano", "usr/bin/htop", "usr/bin/sudo", "usr/bin/xterm",
    "usr/bin/pcmanfm", "usr/bin/tint2", "usr/bin/openbox", "usr/bin/jgmenu_run",
    "usr/bin/Xorg", "usr/bin/hsetroot", "usr/bin/alsamixer", "usr/bin/surf",
    "usr/bin/netsurf-gtk", "bin/bash", "bin/mawk", "usr/bin/udevadm",
    "usr/lib/systemd/systemd", "usr/lib/systemd/systemd-networkd",
    "usr/lib/systemd/systemd-resolved", "usr/lib/systemd/systemd-udevd",
    "usr/lib/systemd/systemd-logind", "usr/bin/gdk-pixbuf-query-loaders",
    "usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
    "usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "usr/lib/x86_64-linux-gnu/libICE.so.6", "usr/lib/x86_64-linux-gnu/libcairo.so.2",
    "usr/lib/x86_64-linux-gnu/libX11.so.6", "usr/lib/x86_64-linux-gnu/libXft.so.2",
    "usr/lib/x86_64-linux-gnu/libfontconfig.so.1",
    "usr/share/icons/gnome/index.theme", "usr/share/themes/Clearlooks/gtk-2.0/gtkrc",
    "usr/share/consolefonts/CyrKoi-TerminusBold16.psf.gz",
]
bad = []
for c in checks:
    if os.path.lexists(os.path.join(R, c)):
        print(f"OK   {c}")
    else:
        print(f"НЕТ  {c}")
        bad.append(c)

# 3. модули ядра должны быть (кладутся отдельно rebuild_all шаг 2)
mods = os.path.join(R, "usr/lib/modules")
if os.path.isdir(mods):
    k = os.listdir(mods)
    kdirs = [d for d in k if os.path.isdir(os.path.join(mods, d, "kernel"))]
    if kdirs:
        n = sum(len(f) for _, _, f in os.walk(os.path.join(mods, kdirs[0], "kernel")))
        print(f"модулей в rootfs: {n}")
    else:
        print("НЕТ kernel-каталога модулей (поставит rebuild_all шаг 2)")
        bad.append("modules")
else:
    print("НЕТ usr/lib/modules")
    bad.append("modules")

if bad:
    print("ПРОПУСКИ:", ", ".join(bad))
sys.exit(0)
