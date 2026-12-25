#!/usr/bin/env python3
"""Test dragging windows: send mouse_move + mouse_button events."""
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

for f in (SERIAL_LOG, "/tmp/before.ppm", "/tmp/after.ppm"):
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
# Take "before" screenshot
sock.sendall(b"screendump /tmp/before.ppm\n")
time.sleep(2.5)
drain()

# Move mouse to title bar of Window 0 (Terminal) at (220, 52)
# In QEMU mouse coords are scaled to 0..32767, so for screen 1024x768:
#   220 -> 220/1024 * 32767 = 7035
#   52 -> 52/768 * 32767 = 2217
send("mouse_move 7035 2217")
time.sleep(1)
# Press left button
send("mouse_button 1")
time.sleep(0.5)
# Drag mouse to (600, 400)
#   600 -> 19173, 400 -> 17066
send("mouse_move 19173 17066")
time.sleep(1)
# Release
send("mouse_button 0")
time.sleep(0.5)

# Take "after" screenshot
sock.sendall(b"screendump /tmp/after.ppm\n")
time.sleep(2.5)
drain()

sock.sendall(b"quit\n")
time.sleep(1); sock.close()
try: proc.wait(timeout=3)
except subprocess.TimeoutExpired: proc.kill()

# Compare positions of Win0 Terminal title bar
def find_win(im, title_color):
    """Find topmost window with given title color."""
    w, h = im.size
    blue = (64, 64, 128)
    # Look for first pixel of title color
    for y in range(h):
        for x in range(w):
            if im.getpixel((x, y)) == title_color:
                # Find extent right
                x_end = x
                while x_end < w and im.getpixel((x_end, y)) == title_color:
                    x_end += 1
                # Find extent down
                y_end = y
                while y_end < h and im.getpixel((x, y_end)) == title_color:
                    y_end += 1
                return (x, y, x_end - x, y_end - y)
    return None

before = Image.open("/tmp/before.ppm")
after = Image.open("/tmp/after.ppm")

# PIL Image.getpixel on a 32bpp framebuffer gives BGR byte order in RGB tuple.
# So C_TITLE_FOC = 0x00A06000 → byte 0 (B) = 0xA0 = 160, byte 1 (G) = 0x60 = 96,
# byte 2 (R) = 0x00 = 0.  In a normal RGB tuple this prints as (0, 96, 160) but
# on a QEMU screendump where bytes are dumped raw, the tuple is (B, G, R) = (160, 96, 0).
title_focused_bgr = (160, 96, 0)
b_pos = find_win(before, title_focused_bgr)
a_pos = find_win(after, title_focused_bgr)
print(f"Win0 Terminal (focused blue) BEFORE: {b_pos}")
print(f"Win0 Terminal (focused blue) AFTER:   {a_pos}")
if b_pos and a_pos:
    dx = a_pos[0] - b_pos[0]
    dy = a_pos[1] - b_pos[1]
    print(f"Window moved by ({dx}, {dy})")
    if abs(dx) > 50 and abs(dy) > 50:
        print("PASS: window moved!")
    else:
        print("FAIL: window did not move enough")
else:
    print("Could not find window in one of the shots")
