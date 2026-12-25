#!/usr/bin/env python3
"""Обои Kernelli OS: чисто белый рабочий стол (белая тема)."""
from PIL import Image

W, H = 1920, 1080
img = Image.new("RGB", (W, H), (255, 255, 255))
out = "/home/z/my-project/build/rootfs/usr/share/backgrounds/white.png"
img.save(out)
print("wallpaper: white", img.size, "->", out)
