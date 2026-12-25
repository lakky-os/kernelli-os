#!/usr/bin/env python3
"""Конвертация PPM (P6) -> PNG без PIL (zlib + struct)."""
import struct, sys, zlib

def ppm_to_png(src, dst):
    data = open(src, "rb").read()
    # парсим заголовок P6, пропуская комментарии
    parts = []
    i = 0
    while len(parts) < 4:
        # пропустить пробелы
        while i < len(data) and data[i:i+1].isspace():
            i += 1
        if data[i:i+1] == b"#":
            while i < len(data) and data[i] != 0x0a:
                i += 1
            continue
        j = i
        while j < len(data) and not data[j:j+1].isspace():
            j += 1
        parts.append(data[i:j])
        i = j
    magic, w, h, maxv = parts[0], int(parts[1]), int(parts[2]), int(parts[3])
    assert magic == b"P6", f"не P6: {magic}"
    i += 1  # один пробел после maxval
    raw = data[i:i + w * h * 3]
    assert len(raw) == w * h * 3, f"короткий raster: {len(raw)}"

    def chunk(tag, payload):
        c = struct.pack(">I", len(payload)) + tag + payload
        return c + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    rows = b"".join(b"\x00" + raw[y*w*3:(y+1)*w*3] for y in range(h))
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
           + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))
    open(dst, "wb").write(png)
    print(f"{dst}: {w}x{h}, {len(png)} байт")

if __name__ == "__main__":
    ppm_to_png(sys.argv[1], sys.argv[2])
