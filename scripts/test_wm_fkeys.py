#!/usr/bin/env python3
"""Boot MyOS, wait for wm.bin to start, press F2 to switch to Files window,
screenshot. Then press Down arrow a few times to test navigation, screenshot.
"""
import os, subprocess, time, pty

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
FLOPPY = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/qemu_wm.log"

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in [SERIAL_LOG] + [f"/tmp/s{i}.ppm" for i in range(5)] + [f"/tmp/s{i}.png" for i in range(5)]:
    if os.path.exists(f):
        try: os.unlink(f)
        except: pass

master, slave = pty.openpty()
proc = subprocess.Popen([
    QEMU_BIN, "-L", QEMU_BIOS,
    "-drive", f"file={FLOPPY},format=raw,if=floppy",
    "-boot", "a", "-m", "32",
    "-display", "none",
    "-monitor", "stdio",
    "-serial", f"file:{SERIAL_LOG}",
], stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
time.sleep(0.5)
os.set_blocking(master, False)
try:
    os.read(master, 4096)
except BlockingIOError:
    pass

def send(cmd, wait=0.2):
    os.write(master, (cmd + "\n").encode())
    time.sleep(wait)

# Wait for boot
print("Waiting 15s for boot...")
time.sleep(15)
send("screendump /tmp/s0.ppm", wait=1.0)
print("Shot 0 (Terminal window)")

# Press F2 to switch to Files window
print("Pressing F2 to switch to Files window...")
send("sendkey f2", wait=0.3)
time.sleep(1)
send("screendump /tmp/s1.ppm", wait=1.0)
print("Shot 1 (Files window)")

# Press Down arrow 3 times to test navigation
print("Pressing Down arrow 3 times...")
for _ in range(3):
    send("sendkey up", wait=0.2)
    time.sleep(0.3)
send("screendump /tmp/s2.ppm", wait=1.0)
print("Shot 2 (after Down 3x)")

# Press Down arrow
print("Pressing Down arrow 3 times...")
for _ in range(3):
    send("sendkey down", wait=0.2)
    time.sleep(0.3)
send("screendump /tmp/s3.ppm", wait=1.0)
print("Shot 3 (after Down 3x)")

# Press F1 to switch back to Terminal
print("Pressing F1 to switch back to Terminal...")
send("sendkey f1", wait=0.3)
time.sleep(1)
send("screendump /tmp/s4.ppm", wait=1.0)
print("Shot 4 (back to Terminal)")

# Quit
send("quit")
time.sleep(0.5)
try:
    proc.wait(timeout=3)
except subprocess.TimeoutExpired:
    proc.kill()
os.close(master)

# Convert PPMs
from PIL import Image
for i in range(5):
    src = f"/tmp/s{i}.ppm"
    dst = f"/tmp/s{i}.png"
    if os.path.exists(src):
        try:
            img = Image.open(src)
            img.save(dst)
            print(f"Converted {src} -> {dst} ({os.path.getsize(dst)}b)")
        except Exception as e:
            print(f"Convert failed: {e}")

# Print serial log
print("\n=== SERIAL LOG ===")
if os.path.exists(SERIAL_LOG):
    with open(SERIAL_LOG, "r", errors="replace") as f:
        print(f.read()[-2000:])
