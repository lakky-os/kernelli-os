#!/usr/bin/env python3
"""Генерация логотипа 'K из блоков' (KernelOS): PNG + C-заголовок для BBTK + XPM для Xlib."""
from PIL import Image

BLOCK = 4          # 4x4 px на блок
GRID = 16          # 16x16 блоков
W = H = BLOCK * GRID  # 64x64

# палитра блоков
BLUE   = (43, 108, 176)
DBLUE  = (26, 54, 93)
LBLUE  = (99, 179, 237)
NAVY   = (16, 33, 74)
ORANGE = (237, 137, 54)

# шаблон K: список (кол, ряд, цвет) — буква K из блоков 16x16
def k_blocks():
    blocks = []
    # вертикальная стойка: колонки 0-3, все ряды
    for row in range(GRID):
        for col in range(4):
            c = BLUE if row % 3 else LBLUE
            if row in (0, GRID-1): c = DBLUE
            blocks.append((col, row, c))
    # верхняя диагональ: от (5,7) вверх-вправо до (15,0)
    for i in range(11):          # i: 0..10
        col = 5 + i
        row = 7 - i
        if row < 0: break
        blocks.append((col, row, BLUE))
        if row >= 1: blocks.append((col, row - 1, LBLUE))
        if i % 4 == 3: blocks.append((col, row, ORANGE))
    # нижняя нога: от (5,8) вниз-вправо до (15,15)
    for i in range(11):
        col = 5 + i
        row = 8 + i
        if row > GRID - 1: break
        blocks.append((col, row, DBLUE))
        if col + 1 < GRID: blocks.append((col, row, ORANGE if i % 5 == 2 else DBLUE))
    # основание-подложка снизу
    for col in range(2, 8):
        blocks.append((col, GRID - 1, NAVY))
    return blocks

blocks = k_blocks()
img = Image.new("RGB", (W, H), (10, 14, 34))
px = img.load()

def shade(c, top_left=True):
    r, g, b = c
    if top_left:
        return (min(r + 28, 255), min(g + 28, 255), min(b + 28, 255))
    return (max(r - 32, 0), max(g - 32, 0), max(b - 32, 0))

for col, row, color in blocks:
    x0, y0 = col * BLOCK, row * BLOCK
    for dy in range(BLOCK):
        for dx in range(BLOCK):
            if dx == 0 or dy == 0:
                px[x0 + dx, y0 + dy] = shade(color, True)
            elif dx == BLOCK - 1 or dy == BLOCK - 1:
                px[x0 + dx, y0 + dy] = shade(color, False)
            else:
                px[x0 + dx, y0 + dy] = color

img.save("os.environ.get("KERNELLI_PROJECT", os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))/scripts/bbtk/k_logo.png")
img.resize((256, 256), Image.NEAREST).save("os.environ.get("KERNELLI_PROJECT", os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))/scripts/bbtk/k_logo_256.png")

# C-заголовок
data = list(img.getdata())
with open("os.environ.get("KERNELLI_PROJECT", os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))/scripts/bbtk/bbtk_logo.h", "w") as f:
    f.write("/* автогенерация: scripts/make_logo.py — логотип K из блоков */\n")
    f.write(f"#define LOGO_W {W}\n#define LOGO_H {H}\n")
    f.write("static const UINT8 k_logo_rgb[] = {\n")
    for i in range(0, len(data), 8):
        chunk = data[i:i+8]
        f.write("  " + ",".join(f"{v}" for c in chunk for v in c) + ",\n")
    f.write("};\n")
print("logo:", W, "x", H, "blocks:", len(blocks))
