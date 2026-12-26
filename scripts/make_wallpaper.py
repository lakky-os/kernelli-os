#!/usr/bin/env python3
"""Обои Kernelli OS: чисто белый рабочий стол (белая тема)."""
from PIL import Image

W, H = 1920, 1080
img = Image.new("RGB", (W, H), (255, 255, 255))
out = "os.environ.get("KERNELLI_BUILD", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build")) + "/rootfs"/usr/share/backgrounds/white.png"
img.save(out)
print("wallpaper: white", img.size, "->", out)
