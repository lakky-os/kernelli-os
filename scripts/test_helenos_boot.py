#!/usr/bin/env python3
"""Boot the HelenOS-style image and screenshot the VGA screen."""
import os, subprocess, time, pty

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
IMG = "/home/z/my-project/download/os/build/helenos.img"
SERIAL_LOG = "/tmp/helenos_qemu.log"

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in [SERIAL_LOG, "/tmp/helenos1.ppm", "/tmp/helenos1.png"]:
    if os.path.exists(f):
        try: os.unlink(f)
        except: pass

master, slave = pty.openpty()
proc = subprocess.Popen([
    QEMU_BIN, "-L", QEMU_BIOS,
    "-drive", f"file={IMG},format=raw,if=ide",
    "-boot", "c", "-m", "32",
    "-display", "none",
    "-monitor", "stdio",
    "-serial", f"file:{SERIAL_LOG}",
], stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
time.sleep(0.5)
os.set_blocking(master, False)
try: os.read(master, 4096)
except BlockingIOError: pass

def send(cmd, wait=0.2):
    os.write(master, (cmd + "\n").encode())
    time.sleep(wait)

print("Waiting 8s for boot...")
time.sleep(8)
send("screendump /tmp/helenos1.ppm", wait=2.0)

send("quit")
time.sleep(0.5)
try: proc.wait(timeout=3)
except subprocess.TimeoutExpired: proc.kill()
os.close(master)

from PIL import Image
if os.path.exists("/tmp/helenos1.ppm"):
    img = Image.open("/tmp/helenos1.ppm")
    img.save("/tmp/helenos1.png")
    print(f"Saved /tmp/helenos1.png ({os.path.getsize('/tmp/helenos1.png')}b)")
else:
    print("No screenshot produced")

print("\n=== SERIAL LOG ===")
if os.path.exists(SERIAL_LOG):
    with open(SERIAL_LOG) as f:
        print(f.read()[:2000])
