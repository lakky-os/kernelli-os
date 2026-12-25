#!/usr/bin/env python3
"""Test sendkey with single characters and dump serial."""
import socket, time, subprocess, os, sys

IMG = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/ser.log"
QEMU = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"

env = os.environ.copy()
env["PATH"] = "/home/z/my-project/tools/bin:" + env["PATH"]
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in (SERIAL_LOG, "/tmp/shot.ppm"):
    try: os.remove(f)
    except: pass

proc = subprocess.Popen([
    QEMU,
    "-drive", f"file={IMG},format=raw,if=floppy",
    "-boot", "a", "-m", "32", "-display", "none",
    "-serial", f"file:{SERIAL_LOG}",
    "-monitor", "tcp:127.0.0.1:55555,server,nowait",
    "-L", QEMU_BIOS,
], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

sock = None
for _ in range(50):
    try:
        sock = socket.create_connection(("127.0.0.1", 55555), timeout=0.5)
        break
    except OSError:
        time.sleep(0.2)

sock.settimeout(0.5)
def drain():
    try:
        while True:
            data = sock.recv(4096)
            if not data: break
    except socket.timeout:
        pass
def send(cmd):
    sock.sendall((cmd + "\n").encode())
    time.sleep(0.3)
    drain()

# Wait for boot
time.sleep(8)

# Type "help" — QEMU monitor `sendkey` syntax.  Letters are lowercase.
# Key names: a, b, c, ..., z, ret, space, etc.
for k in ["h", "e", "l", "p", "ret"]:
    send(f"sendkey {k}")
    time.sleep(0.5)

time.sleep(1)
sock.sendall(b"screendump /tmp/shot.ppm\n")
time.sleep(2)
drain()
sock.sendall(b"quit\n")
time.sleep(1); sock.close()
try: proc.wait(timeout=3)
except subprocess.TimeoutExpired: proc.kill()

# Check what's on the screen
from PIL import Image
im = Image.open("/tmp/shot.ppm")
# Print all rows that have content
print("Body content rows:")
for row in range(0, 25):
    y = 233 + 8 + row * 12
    line_chars = []
    for col in range(64):
        x = 242 + col * 8
        # Check if any pixel in 8x8 is white (text) or green (prompt)
        has_white = False
        has_green = False
        for dy in range(8):
            for dx in range(8):
                p = im.getpixel((x + dx, y + dy))
                if p == (255, 255, 255): has_white = True
                if p == (64, 255, 0): has_green = True    # BGR: B=0, G=0xFF, R=0x40 → greenish
        if has_white: line_chars.append('#')
        elif has_green: line_chars.append('$')
        else: line_chars.append('.')
    line = ''.join(line_chars)
    if line != '.' * 64:
        print(f"  row {row:2d}: {line}")
