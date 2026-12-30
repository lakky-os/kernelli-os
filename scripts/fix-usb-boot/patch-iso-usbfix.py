#!/usr/bin/env python3
"""Патч ISO 1.6.5: восстановление USB-загрузки (BIOS).
Заменяет eltorito.img на образ с early.cfg (поиск grub.cfg на любом устройстве)
и применяет полный набор патчей, как их делает xorriso --grub2-boot-info:
  - eltorito bytes 8-11: PVD LBA (16)
  - eltorito bytes 12-15: boot LBA (2048-блок eltorito = 1092)
  - eltorito bytes 16-19: размер файла (194295)
  - eltorito bytes 20-23: сумма 32-битных LE-слов с офсета 64 до конца файла
  - eltorito byte 2548 (diskboot kernel_sector, 64-bit LE): 1092*4+5 = 4373
  - MBR byte 0x1b0 (DAP LBA, 64-bit LE): 1092*4+4 = 4372
"""
import struct

ISO = '/home/z/my-project/kerneliols-1.6.5.iso'
NEW_ELTORITO = '/tmp/eltorito-trim.img'
B = 1092                # 2048-блок начала eltorito.img в ISO
OLD_SIZE = 194295       # размер файла в записи каталога ISO (не меняем)

f = open(ISO, 'r+b')
img = open(NEW_ELTORITO, 'rb').read()
assert len(img) <= OLD_SIZE, f"новый eltorito {len(img)} > старого {OLD_SIZE}"
padded = img + b'\x00' * (OLD_SIZE - len(img))
assert len(padded) == OLD_SIZE

# 1) записать новый eltorito.img на его место
base = B * 2048
f.seek(base); f.write(padded)

# 2) boot info table + grub2 boot info внутри eltorito
f.seek(base + 8);  f.write(struct.pack('<I', 16))        # PVD LBA
f.seek(base + 12); f.write(struct.pack('<I', B))          # boot LBA
f.seek(base + 16); f.write(struct.pack('<I', OLD_SIZE))  # imgsize
checksum = 0
off = 64
while off <= OLD_SIZE - 4:
    checksum = (checksum + struct.unpack('<I', padded[off:off+4])[0]) & 0xffffffff
    off += 4
if off < OLD_SIZE:  # неполное последнее слово — дополняем нулями
    tail = padded[off:OLD_SIZE]
    last = tail + b'\x00' * (4 - len(tail))
    checksum = (checksum + struct.unpack('<I', last)[0]) & 0xffffffff
f.seek(base + 20); f.write(struct.pack('<I', checksum))
# grub2 boot info: kernel_sector на байте 2548
f.seek(base + 2548); f.write(struct.pack('<Q', B * 4 + 5))

# 3) MBR DAP LBA
f.seek(0x1b0); f.write(struct.pack('<Q', B * 4 + 4))

f.close()

# контроль
f = open(ISO, 'rb')
f.seek(base); head = f.read(24)
print("eltorito bytes 0-23:", head.hex(' '))
print("  PVD LBA =", struct.unpack('<I', head[8:12])[0])
print("  boot LBA =", struct.unpack('<I', head[12:16])[0])
print("  imgsize =", struct.unpack('<I', head[16:20])[0])
print("  checksum = 0x%08x" % struct.unpack('<I', head[20:24])[0])
f.seek(base + 2548); print("  kernel_sector =", struct.unpack('<Q', f.read(8))[0])
f.seek(0x1b0); print("  MBR DAP LBA =", struct.unpack('<Q', f.read(8))[0])
print("ПАТЧ ГОТОВ")
