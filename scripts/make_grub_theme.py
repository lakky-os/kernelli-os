#!/usr/bin/env python3
"""GRUB-тема KernelOS: фон kernelios_wallpaper.png + квадратное меню по центру
   (стиль Ventoy) + шрифт XYZKonpyuta ALT (кириллица)."""
import os
from PIL import Image

B = "os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build"))"
OUT = f"{B}/grub-theme"
os.makedirs(OUT, exist_ok=True)

W, H = 1024, 768

# ---------- фон: картинка пользователя (kernelios_wallpaper.png) ----------
wp = Image.open("os.environ.get("KERNELLI_UPLOAD", os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "upload"))/kernelios_wallpaper.png").convert("RGB")
# cover-fit в 1024x768
scale = max(W / wp.width, H / wp.height)
nw, nh = round(wp.width * scale), round(wp.height * scale)
img = wp.resize((nw, nh), Image.LANCZOS)
img = img.crop(((nw - W) // 2, (nh - H) // 2, (nw - W) // 2 + W, (nh - H) // 2 + H))
img.save(f"{OUT}/background.png")
print("background.png <- kernelios_wallpaper.png")

# ---------- 9-patch: menu (тёмный полупрозрачный с синей рамкой) и hl (подсветка) ----------
def patches(prefix, center, border):
    c = Image.new("RGBA", (1, 1), center)
    c.save(f"{OUT}/{prefix}_c.png")
    e = Image.new("RGBA", (6, 1), border)
    e.save(f"{OUT}/{prefix}_w.png"); e.save(f"{OUT}/{prefix}_e.png")
    e2 = Image.new("RGBA", (1, 6), border)
    e2.save(f"{OUT}/{prefix}_n.png"); e2.save(f"{OUT}/{prefix}_s.png")
    for nm in ("nw", "ne", "sw", "se"):
        p = Image.new("RGBA", (6, 6), border)
        p.save(f"{OUT}/{prefix}_{nm}.png")

# стиль Ventoy: тёмный полупрозрачный фон, синяя рамка, голубая подсветка
patches("menu", (10, 14, 34, 200), (59, 110, 165, 255))
patches("hl",   (43, 108, 176, 235), (99, 179, 237, 255))
print("menu_*/hl_* патчи")

# ---------- шрифт pf2 (XYZKonpyuta, кириллица) — уже сгенерирован make_fonts-шагом ----------
# (pf2 создаётся отдельно grub-mkfont: XYZKonpyuta16.pf2)

# ---------- theme.txt: квадратное меню по центру ----------
with open(f"{OUT}/theme.txt", "w") as f:
    f.write("""# KernelOS GRUB theme — стиль Ventoy: квадратное меню по центру, фон kernelios_wallpaper
desktop-image: "background.png"
desktop-color: "#0a0e22"
title-text: ""
+ boot_menu {
    left = 50%-280
    top = 50%-180
    width = 560
    height = 360
    item_height = 38
    item_padding = 8
    item_spacing = 8
    item_icon_space = 0
    item_font = "XYZKonpyuta ALT Regular 16"
    item_color = "#dfe8f8"
    selected_item_font = "XYZKonpyuta ALT Regular 16"
    selected_item_color = "#ffd24a"
    menu_pixmap_style = "menu_*.png"
    selected_item_pixmap_style = "hl_*.png"
    scrollbar = false
}
""")
print("theme.txt")
print("файлы:", len(os.listdir(OUT)))
