#!/usr/bin/env python3
"""Иконки KernelOS/XMD — ТОЛЬКО реальные иконки GNU (gnome-icon-theme), без самодельных.
   Плюс: k-логотип (BBTK) и icon_tint2.png (иконка кнопки меню в панели)."""
import os, glob, subprocess

B = "os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build"))"
OUT = f"{B}/rootfs/usr/share/icons/xmd"
os.makedirs(OUT, exist_ok=True)

# ---------- распаковка gnome-icon-theme ----------
tmp = "/tmp/gnome-icons"
subprocess.run(["rm", "-rf", tmp]); os.makedirs(tmp, exist_ok=True)
deb = glob.glob(f"{B}/debs/gnome-icon-theme_*.deb")[0]
subprocess.run(["dpkg-deb", "-x", deb, tmp], check=True)
ROOT = f"{tmp}/usr/share/icons/gnome"

def pick(icon):
    """последний (обычно больший) png иконки по всем размерам"""
    hits = sorted(glob.glob(f"{ROOT}/*/*/{icon}.png"), key=os.path.getsize)
    return hits[-1] if hits else None

REAL = {
    # шестерёнки (пары) — системные/службы/настройки
    "applications-system.png": "applications-system",     # категория: одна шестерёнка
    "preferences-system.png":  "preferences-system",      # пара шестерёнок — настройки
    # приложения
    "utilities-terminal.png":  "utilities-terminal",
    "system-file-manager.png": "system-file-manager",
    "text-editor.png":         "text-editor",
    # места и действия
    "folder.png":              "folder",
    "system-shutdown.png":     "system-shutdown",
    "computer.png":            "computer",
}
missing = []
for name, icon in REAL.items():
    src = pick(icon)
    if not src:
        missing.append(icon); continue
    os.system(f'cp -f "{src}" "{OUT}/{name}"')
    print(f"GNU-иконка: {name}  <- {src.split('/icons/gnome/')[1]}")

if missing:
    print("!! не найдены:", missing)

# ---------- K-логотип (BBTK) и иконка панели ----------
src = "os.environ.get("KERNELLI_PROJECT", os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))/scripts/bbtk/k_logo_256.png"
if os.path.exists(src):
    os.system(f'cp -f "{src}" "{OUT}/k-logo.png"')
    print("иконка: k-logo.png (BBTK)")

tint = "os.environ.get("KERNELLI_UPLOAD", os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "upload"))/icon_tint2.png"
if os.path.exists(tint):
    os.system(f'cp -f "{tint}" "{OUT}/icon_tint2.png"')
    print("иконка: icon_tint2.png (кнопка меню в tint2)")

print("всего в /usr/share/icons/xmd:", len(os.listdir(OUT)))
