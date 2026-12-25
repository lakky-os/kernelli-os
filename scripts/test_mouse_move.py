#!/usr/bin/env python3
"""Test mouse movement via QEMU monitor: take screenshots at different mouse positions."""
import socket, time, subprocess, os, sys

IMG = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/ser.log"
QEMU = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"

env = os.environ.copy()
env["PATH"] = "/home/z/my-project/tools/bin:" + env["PATH"]
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

# Clean previous
for f in (SERIAL_LOG, "/tmp/shot1.ppm", "/tmp/shot2.ppm", "/tmp/shot3.ppm"):
    try: os.remove(f)
    except: pass

proc = subprocess.Popen([
    QEMU,
    "-drive", f"file={IMG},format=raw,if=floppy",
    "-boot", "a",
    "-m", "32",
    "-display", "none",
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
if sock is None:
    print("ERROR: could not connect to QEMU monitor")
    proc.kill()
    sys.exit(1)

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

# Mouse positions to test (QEMU mouse_move uses 0..32767 absolute coordinates)
positions = [
    (8192, 8192, "/tmp/shot1.ppm"),   # center
    (1638, 3840,  "/tmp/shot2.ppm"),   # ~5%, 12% (upper-left area)
    (24576, 19200, "/tmp/shot3.ppm"),  # 75%, 58%
]
for x, y, path in positions:
    send(f"mouse_move {x} {y}")
    time.sleep(1.5)
    sock.sendall(f"screendump {path}\n".encode())
    time.sleep(2.5)
    drain()

print("Quitting QEMU...")
sock.sendall(b"quit\n")
time.sleep(1)
sock.close()
try:
    proc.wait(timeout=3)
except subprocess.TimeoutExpired:
    proc.kill()

# Analyze all three screenshots
from PIL import Image
blue = (64, 64, 128)
for x, y, path in positions:
    if not os.path.exists(path):
        print(f"NO {path}")
        continue
    im = Image.open(path)
    w, h = im.size
    xs, ys = [], []
    for py in range(h):
        for px in range(w):
            if im.getpixel((px, py)) != blue:
                xs.append(px); ys.append(py)
    if xs:
        print(f"mouse_move({x},{y}) -> cursor at x={min(xs)}..{max(xs)}, y={min(ys)}..{max(ys)}")
    else:
        print(f"mouse_move({x},{y}) -> no cursor found")
