#!/usr/bin/env python3
"""Boot HelenOS image with timeout and screenshot."""
import os, subprocess, time, pty, signal

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
IMG = "/home/z/my-project/download/os/build/helenos.img"

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in ["/tmp/helenos1.ppm", "/tmp/helenos1.png"]:
    if os.path.exists(f):
        try: os.unlink(f)
        except: pass

# Kill any existing QEMU
os.system("pkill -9 qemu-system-i386 2>/dev/null")
time.sleep(1)

master, slave = pty.openpty()
proc = subprocess.Popen([
    QEMU_BIN, "-L", QEMU_BIOS,
    "-drive", f"file={IMG},format=raw,if=floppy",
    "-boot", "a", "-m", "32",
    "-display", "none",
    "-monitor", "stdio",
    "-serial", "file:/tmp/helenos_serial.log",
    "-d", "int",  # log interrupts
], stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
time.sleep(0.5)
os.set_blocking(master, False)
try: os.read(master, 4096)
except: pass

# Wait for boot
print("Waiting 10s...")
time.sleep(10)

# Take screenshot
try:
    os.write(master, b"screendump /tmp/helenos1.ppm\n")
    time.sleep(2)
except: pass

# Quit
try:
    os.write(master, b"quit\n")
    time.sleep(1)
except: pass

# Force kill if still running
try:
    proc.terminate()
    proc.wait(timeout=3)
except:
    proc.kill()
    proc.wait()

os.close(master)

# Convert
from PIL import Image
if os.path.exists("/tmp/helenos1.ppm"):
    img = Image.open("/tmp/helenos1.ppm")
    img.save("/tmp/helenos1.png")
    print(f"Screenshot: /tmp/helenos1.png ({os.path.getsize('/tmp/helenos1.png')}b)")
else:
    print("No screenshot produced")

# Serial log
print("\n=== SERIAL LOG ===")
if os.path.exists("/tmp/helenos_serial.log"):
    with open("/tmp/helenos_serial.log") as f:
        print(f.read()[:2000])
