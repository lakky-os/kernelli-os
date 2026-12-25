#!/usr/bin/env python3
"""Генерация 8x16 битмап-шрифта для BBTK (ASCII + кириллица) из DejaVu Sans Mono."""
from PIL import Image, ImageFont, ImageDraw

CHARS = ""
CHARS += "".join(chr(c) for c in range(0x20, 0x7F))            # ASCII
CHARS += "".join(chr(c) for c in range(0x410, 0x450))          # А-я (без ё)
CHARS += "Ёё"

W, H = 8, 16
font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf", 14)

glyphs = []
index = {}
for ch in CHARS:
    img = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(img)
    # центрируем глиф в клетке 8x16
    bbox = font.getbbox(ch)
    gw = bbox[2] - bbox[0]
    x0 = max(0, (W - gw) // 2 - bbox[0])
    y0 = max(0, (H - (bbox[3] - bbox[1])) // 2 - bbox[1])
    d.text((x0, y0), ch, fill=255, font=font)
    bits = [sum((1 if img.getpixel((x, y)) > 100 else 0) << (7 - x) for x in range(W))
            for y in range(H)]
    index[ch] = len(glyphs)
    glyphs.append(bits)

with open("/home/z/my-project/scripts/bbtk/bbtk_font.h", "w") as f:
    f.write("/* автогенерация: scripts/make_font.py — шрифт 8x16 (ASCII + кириллица) */\n")
    f.write(f"#define FONT_W {W}\n#define FONT_H {H}\n#define FONT_COUNT {len(glyphs)}\n")
    f.write("/* индекс: код символа -> номер глифа; '?' для отсутствующих */\n")
    f.write("typedef struct { UINT32 code; UINT8 glyph; } FONT_IDX;\n")
    f.write("static const FONT_IDX font_idx[] = {\n")
    for ch, gi in index.items():
        f.write("  { 0x%04x, %d },\n" % (ord(ch), gi))
    f.write("};\n")
    f.write("static const UINT8 font_bits[FONT_COUNT][FONT_H] = {\n")
    for g in glyphs:
        f.write("  {" + ",".join("0x%02x" % b for b in g) + "},\n")
    f.write("};\n")
print("глифов:", len(glyphs))
