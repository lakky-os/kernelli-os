#!/usr/bin/env python3
"""XYZKonpyuta ALT -> три формата:
   1) PSF2 12x16 для консоли Linux (с unicode-таблицей)  -> rootfs/usr/share/consolefonts/XYZK16.psf
   2) xmd_font.h (12x16, ASCII+кириллица+box drawing)    -> scripts/xmd/xmd_font.h  (для fb-splash/panic)
   3) превью /tmp/xyz_psf_preview.png
"""
import os
from PIL import Image, ImageFont, ImageDraw

FONT = "/home/z/my-project/upload/XYZKonpyutaALTFixed-Regular.otf"
B = "/home/z/my-project/build"
S = "/home/z/my-project/scripts"

CELL_W, CELL_H = 12, 16
PSIZE = 16  # 24 units advance при upem 32 -> ровно 12 px

CHARS = []
CHARS += [chr(c) for c in range(0x20, 0x7F)]                # ASCII
CHARS += [chr(c) for c in range(0x410, 0x450)]              # А-я
CHARS += ["Ё", "ё"]
CHARS += [chr(c) for c in range(0x2500, 0x253D)]            # ─│┌┐└┘├┤┬┴┼
CHARS += [chr(c) for c in range(0x2550, 0x256D)]            # ═║╔╗╚╝╠╣╦╩╬
CHARS += list("«»„“”–—…°·±№©")                                # пунктуация

font = ImageFont.truetype(FONT, PSIZE)

glyphs = []
index = {}
for ch in CHARS:
    img = Image.new("L", (CELL_W, CELL_H), 0)
    d = ImageDraw.Draw(img)
    bbox = font.getbbox(ch)
    gw, gh = bbox[2] - bbox[0], bbox[3] - bbox[1]
    if gw <= 0:
        # пробел и пустые глифы — пустая клетка
        index[ch] = len(glyphs)
        glyphs.append([0] * CELL_H)
        continue
    x0 = max(0, (CELL_W - gw) // 2 - bbox[0])
    y0 = max(0, (CELL_H - gh) // 2 - bbox[1])
    d.text((x0, y0), ch, fill=255, font=font)
    rows = []
    for y in range(CELL_H):
        b = 0
        for x in range(CELL_W):
            if img.getpixel((x, y)) > 100:
                b |= 0x80 >> x
        rows.append(b)
    index[ch] = len(glyphs)
    glyphs.append(rows)

# ---------- PSF2 ----------
bytes_per_row = (CELL_W + 7) // 8
charsize = bytes_per_row * CELL_H
table = b""
for ch, gi in sorted(index.items(), key=lambda kv: kv[1]):
    cps = [ord(ch)]
    # алиасы, как в стандартных кириллических шрифтах
    if ch == "Ё": cps.append(0x0401)
    if ch == "ё": cps.append(0x0451)
    for cp in cps:
        table += cp.to_bytes(4, "little")
    table += (0xFFFF).to_bytes(2, "little")
table += (0xFFFE).to_bytes(2, "little")

headersize = 32
magic = bytes([0x72, 0xB5, 0x4A, 0x86])
hdr = magic
hdr += headersize.to_bytes(4, "little")
hdr += (1).to_bytes(4, "little")               # flags: есть unicode-таблица
hdr += len(glyphs).to_bytes(4, "little")
hdr += charsize.to_bytes(4, "little")
hdr += CELL_H.to_bytes(4, "little")
hdr += CELL_W.to_bytes(4, "little")
hdr += b"\x00" * (headersize - len(hdr))

fontdata = b"".join(bytes(g) for g in glyphs)
os.makedirs(f"{B}/rootfs/usr/share/consolefonts", exist_ok=True)
with open(f"{B}/rootfs/usr/share/consolefonts/XYZK16.psf", "wb") as f:
    f.write(hdr + fontdata + table)
print("PSF2:", len(glyphs), "глифов, файл",
      os.path.getsize(f"{B}/rootfs/usr/share/consolefonts/XYZK16.psf"), "байт")

# ---------- xmd_font.h ----------
with open(f"{S}/xmd/xmd_font.h", "w") as f:
    f.write("/* автогенерация: scripts/make_fonts.py — шрифт XYZKonpyuta ALT 12x16 (ASCII+кириллица+box) */\n")
    f.write(f"#define FONT_W {CELL_W}\n#define FONT_H {CELL_H}\n#define FONT_COUNT {len(glyphs)}\n")
    f.write("typedef struct { unsigned int code; unsigned short glyph; } FONT_IDX;\n")
    f.write("static const FONT_IDX font_idx[] = {\n")
    for ch, gi in index.items():
        f.write("  { 0x%04x, %d },\n" % (ord(ch), gi))
    f.write("};\n")
    f.write("static const unsigned char font_bits[FONT_COUNT][FONT_H] = {\n")
    for g in glyphs:
        f.write("  {" + ",".join("0x%02x" % b for b in g) + "},\n")
    f.write("};\n")
print("xmd_font.h готов")

# ---------- превью (имитация консоли) ----------
img = Image.new("L", (CELL_W * 60, CELL_H * 8), 0)
d = ImageDraw.Draw(img)
lines = [
    "KernelOS 6.12.117+deb13 tty1",
    "root@icelive:~# systemctl --failed",
    "  UNIT LOAD ACTIVE SUB DESCRIPTION",
    "0 loaded units listed. Всё работает.",
    "┌─[ XMD Recovery ]─────────┐  ╔══════╗",
    "│ Через 5 секунд ребут...  │  ║  OK  ║",
    "└──────────────────────────┘  ╚══════╝",
]
for i, ln in enumerate(lines):
    for j, ch in enumerate(ln):
        gi = index.get(ch, index.get("?"))
        if gi is None: continue
        g = glyphs[gi]
        for y in range(CELL_H):
            for x in range(CELL_W):
                if g[y] & (0x80 >> x):
                    px = 255
                    img.putpixel((j * CELL_W + x, i * CELL_H + y), px)
img.resize((img.width * 2, img.height * 2), Image.NEAREST).save("/tmp/xyz_psf_preview.png")
print("превью: /tmp/xyz_psf_preview.png")
