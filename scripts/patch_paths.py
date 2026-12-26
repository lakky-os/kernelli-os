#!/usr/bin/env python3
"""Patch pipeline scripts: replace hardcoded /home/z/my-project paths with
portable defaults (relative to the repo) + KERNELLI_BUILD env override."""
import os, re

S = os.path.dirname(os.path.abspath(__file__))          # kernelli-os/scripts
REPO = os.path.dirname(S)

SH_HEADER = 'ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"\n'
# shell: B=...
def patch_sh(fn, extra=None):
    p = os.path.join(S, fn)
    s = open(p, encoding="utf-8").read()
    orig = s
    if '/home/z/my-project/build' in s:
        s = s.replace('B=/home/z/my-project/build',
                      SH_HEADER + 'B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"')
        s = s.replace('R=/home/z/my-project/build/rootfs',
                      SH_HEADER + 'B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"\nR=$B/rootfs')
        s = re.sub(r'B=/home/z/my-project/build/rootfs',
                   SH_HEADER + 'B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"\nR=$B/rootfs', s)
        s = s.replace('/home/z/my-project/build', '"${KERNELLI_BUILD:-$ROOT_GUESS/build}"')
    if '/home/z/my-project/scripts' in s:
        s = s.replace('S=/home/z/my-project/scripts', 'S="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"')
        s = s.replace('/home/z/my-project/scripts', '"$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"')
    if '/home/z/my-project/kernelli-os/wallpapers' in s:
        s = s.replace('/home/z/my-project/kernelli-os/wallpapers', '"$KERNELLI_WALLPAPERS"')
    if '/home/z/my-project/kernelli-os' in s:
        s = s.replace('/home/z/my-project/kernelli-os', '"$ROOT_GUESS"')
    if '/home/z/my-project/upload' in s:
        s = s.replace('/home/z/my-project/upload', '"$KERNELLI_UPLOAD"')
    s = s.replace('/home/z/my-project', '"${KERNELLI_PROJECT:-$ROOT_GUESS}"')
    if extra:
        s = extra(s)
    if s != orig:
        open(p, "w", encoding="utf-8").write(s)
        print("patched:", fn)

for fn in ["restore_tools.sh","rebuild_rootfs.sh","configure_rootfs.sh","install_xmd_config.sh",
           "branding.sh","tune_speed.sh","calamares_config.sh","extras_rootfs.sh","build_iso.sh",
           "build_initramfs.sh","boot_qemu.sh","upload_1fichier.sh","fetch_by_status.py".replace(".py",".py")]:
    if os.path.exists(os.path.join(S, fn)) and fn.endswith(".sh"):
        patch_sh(fn)

# python scripts
for fn in ["fetch_debs.py","mkinitramfs.py","make_wallpaper.py","make_pixbufcache.sh",
           "fix_symlinks.py","make_fccache.py","make_grub_theme.py","make_icons.py","make_logo.py"]:
    p = os.path.join(S, fn)
    if not os.path.exists(p):
        continue
    s = open(p, encoding="utf-8").read()
    orig = s
    if fn.endswith(".py"):
        s = s.replace('ROOT = "/home/z/my-project/build"',
                      'ROOT = os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build"))')
        s = s.replace('R=/home/z/my-project/build/rootfs', '')
        s = s.replace('R = "/home/z/my-project/build/rootfs"',
                      'R = os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build")) + "/rootfs"')
        s = s.replace('/home/z/my-project/build/rootfs',
                      'os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build")) + "/rootfs"')
        s = s.replace('/home/z/my-project/kernelli-os/wallpapers',
                      'os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "wallpapers")')
        s = s.replace('/home/z/my-project/upload',
                      'os.environ.get("KERNELLI_UPLOAD", os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "upload"))')
        s = s.replace('/home/z/my-project/build',
                      'os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build"))')
        s = s.replace('/home/z/my-project',
                      'os.environ.get("KERNELLI_PROJECT", os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))')
    else:  # make_pixbufcache.sh is shell
        s = s.replace('R=/home/z/my-project/build/rootfs',
                      SH_HEADER + 'B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"\nR=$B/rootfs')
    if s != orig:
        open(p, "w", encoding="utf-8").write(s)
        print("patched:", fn)

print("done")
