#!/usr/bin/env python3
"""fc-cache для rootfs (sysroot-трюк): кеш шрифтов строится на этапе сборки,
   чтобы tint2/pcmanfm/GTK-приложения не сканировали шрифты 20-30 секунд при старте."""
import os, re, subprocess

R = os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build")) + "/rootfs"
src = os.path.join(R, "etc/fonts/fonts.conf")
if not os.path.exists(src):
    raise SystemExit("нет etc/fonts/fonts.conf — пакет fontconfig не распакован?")

text = open(src, encoding="utf-8").read()
# <dir>... -> абсолютный путь в rootfs; <cachedir> -> rootfs/var/cache/fontconfig
def fix_dir(m):
    return m.group(1) + os.path.join(R, m.group(2).strip()) + m.group(3)
text = re.sub(r'(<dir[^>]*>)([^<]+)(</dir>)', fix_dir, text)
text = re.sub(r'(<cachedir[^>]*>)([^<]+)(</cachedir>)',
              lambda m: m.group(1) + os.path.join(R, "var/cache/fontconfig") + m.group(3),
              text)
tmp = "/tmp/fc-rootfs.conf"
open(tmp, "w").write(text)

env = dict(os.environ)
env["FONTCONFIG_FILE"] = tmp
env["LD_LIBRARY_PATH"] = (f"{R}/usr/lib/x86_64-linux-gnu:{R}/lib/x86_64-linux-gnu")
# fc-cache из rootfs (та же версия fontconfig, что будет в системе)
exe = os.path.join(R, "usr/bin/fc-cache")
if not os.path.exists(exe):
    exe = "fc-cache"
r = subprocess.run([exe, "-f"], env=env, capture_output=True, text=True)
print(r.stdout[-500:] if r.stdout else "", r.stderr[-500:] if r.stderr else "")
n = sum(len(files) for _, _, files in os.walk(os.path.join(R, "var/cache/fontconfig")))
print("кеш-файлов в rootfs/var/cache/fontconfig:", n)
