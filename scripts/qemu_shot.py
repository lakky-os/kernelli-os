#!/usr/bin/env python3
"""Drive QEMU via the monitor socket: send mouse_move + screendump."""
import socket, time, subprocess, os, signal, sys

IMG = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/ser.log"
SHOT_PPM = "/tmp/shot.ppm"
QEMU = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"

env = os.environ.copy()
env["PATH"] = "/home/z/my-project/tools/bin:" + env["PATH"]
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

# Clean previous artifacts
for f in (SERIAL_LOG, SHOT_PPM):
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

# Wait for monitor socket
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
    """Read anything pending from the monitor."""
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

# Give kernel + wm.bin time to boot and reach the cursor loop
print("Waiting 10s for boot to settle...")
time.sleep(10)

print("Moving mouse to several positions...")
send("mouse_move 500 400")
time.sleep(1)
send("mouse_move 200 200")
time.sleep(1)
send("mouse_move 800 600")
time.sleep(1)
send("mouse_move 100 100")
time.sleep(1)

print("Taking screenshot...")
sock.sendall(b"screendump /tmp/shot.ppm\n")
time.sleep(3)
drain()

print("Quitting QEMU...")
sock.sendall(b"quit\n")
time.sleep(1)
sock.close()
try:
    proc.wait(timeout=3)
except subprocess.TimeoutExpired:
    proc.kill()

if os.path.exists(SHOT_PPM):
    sz = os.path.getsize(SHOT_PPM)
    print(f"Screenshot saved: {SHOT_PPM} ({sz} bytes)")
else:
    print("No screenshot file produced")
