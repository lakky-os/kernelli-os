#!/usr/bin/env python3
"""Boot wm.bin without moving mouse — just check it doesn't crash."""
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

# Wait for boot + wm.bin to start
time.sleep(8)
# Send a few keystrokes via QEMU monitor: type "help"
# QEMU monitor doesn't send key events directly.  We'd need to use `sendkey`.
# Let's try a few keystrokes: "h", "e", "l", "p", return
for key in ["h", "e", "l", "p", "ret"]:
    sock.sendall(f"sendkey {key}\n".encode())
    time.sleep(0.4)
    drain()

time.sleep(1)
# Take screenshot
sock.sendall(b"screendump /tmp/shot.ppm\n")
time.sleep(2)
drain()

sock.sendall(b"quit\n")
time.sleep(1); sock.close()
try: proc.wait(timeout=3)
except subprocess.TimeoutExpired: proc.kill()

print("--- SERIAL ---")
with open(SERIAL_LOG) as f:
    print(f.read())

if os.path.exists("/tmp/shot.ppm"):
    from PIL import Image
    im = Image.open("/tmp/shot.ppm")
    im.save("/home/z/my-project/download/wm_terminal_shell.png")
    print(f"Saved: {im.size}")
    # Sample window area
    print("Window area samples:")
    samples = [
        (240, 210, "title top"),
        (240, 232, "title bottom"),
        (240, 240, "body top (text area)"),
        (300, 240, "body — banner text?"),
        (240, 540, "body bottom"),
        (790, 215, "close button"),
        (766, 215, "maximize button"),
        (742, 215, "minimize button"),
    ]
    for x, y, name in samples:
        print(f"  {name:30s} ({x},{y}) = {im.getpixel((x,y))}")
