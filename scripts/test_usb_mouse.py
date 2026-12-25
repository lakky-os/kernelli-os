#!/usr/bin/env python3
"""Move mouse around with -mouse absolute via QEMU tablet mode."""
import socket, time, subprocess, os, sys
from PIL import Image

IMG = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/ser.log"
QEMU = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"

env = os.environ.copy()
env["PATH"] = "/home/z/my-project/tools/bin:" + env["PATH"]
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in (SERIAL_LOG, "/tmp/s1.ppm", "/tmp/s2.ppm", "/tmp/s3.ppm", "/tmp/s4.ppm"):
    try: os.remove(f)
    except: pass

proc = subprocess.Popen([
    QEMU,
    "-drive", f"file={IMG},format=raw,if=floppy",
    "-boot", "a", "-m", "32", "-display", "none",
    "-serial", f"file:{SERIAL_LOG}",
    "-monitor", "tcp:127.0.0.1:55555,server,nowait",
    "-L", QEMU_BIOS,
    "-device", "usb-tablet",
], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

sock = None
for _ in range(50):
    try:
        sock = socket.create_connection(("127.0.0.1", 55555), timeout=0.5)
        break
    except OSError:
        time.sleep(0.2)
if sock is None:
    print("ERROR: monitor connect failed"); proc.kill(); sys.exit(1)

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

time.sleep(8)
# Move mouse to 4 different positions to verify cursor follows
positions = [
    (100, 100, "/tmp/s1.ppm"),
    (500, 500, "/tmp/s2.ppm"),
    (900, 100, "/tmp/s3.ppm"),
    (200, 600, "/tmp/s4.ppm"),
]
for x, y, path in positions:
    send(f"mouse_move {x} {y}")
    time.sleep(1.5)
    sock.sendall(f"screendump {path}\n".encode())
    time.sleep(2.5)
    drain()

sock.sendall(b"quit\n")
time.sleep(1); sock.close()
try: proc.wait(timeout=3)
except subprocess.TimeoutExpired: proc.kill()

blue = (64, 64, 128)
for x, y, path in positions:
    if os.path.exists(path):
        im = Image.open(path)
        im.save(path.replace(".ppm", ".png"))
        w, h = im.size
        xs, ys = [], []
        for py in range(h):
            for px in range(w):
                if im.getpixel((px, py)) != blue:
                    xs.append(px); ys.append(py)
        if xs:
            print(f"mouse_move({x},{y}) -> cursor x={min(xs)}-{max(xs)} y={min(ys)}-{max(ys)}")
        else:
            print(f"mouse_move({x},{y}) -> no cursor")
    else:
        print(f"missing {path}")
