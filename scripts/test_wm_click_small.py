#!/usr/bin/env python3
"""Test mouse click with many small moves to ensure each packet is processed."""
import os, subprocess, time, pty

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
FLOPPY = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/qemu_wm.log"

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in [SERIAL_LOG] + [f"/tmp/c{i}.ppm" for i in range(4)] + [f"/tmp/c{i}.png" for i in range(4)]:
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
try: os.read(master, 4096)
except BlockingIOError: pass

def send(cmd, wait=0.1):
    os.write(master, (cmd + "\n").encode())
    time.sleep(wait)

print("Waiting 15s for boot...")
time.sleep(15)
send("screendump /tmp/c0.ppm", wait=1.0)

# Use small steps to move cursor: x=0->209, y=0->753
# Use dx=10, 21 times = 210 (close enough)
# Use dy=10, 76 times = 760 (close enough)
print("Moving mouse in small steps...")
for i in range(21):
    send("mouse_move 10 0", wait=0.04)
for i in range(76):
    send("mouse_move 0 10", wait=0.04)
time.sleep(0.5)
send("screendump /tmp/c1.ppm", wait=1.0)
print("Shot 1 (after small moves)")

# Click
print("Clicking...")
send("mouse_button 1", wait=0.3)
send("mouse_button 0", wait=0.5)
time.sleep(1.5)
send("screendump /tmp/c2.ppm", wait=1.0)
print("Shot 2 (after click)")

# Try F2 as a control test
print("Pressing F2 to verify Files window works...")
send("sendkey f2", wait=0.5)
time.sleep(1)
send("screendump /tmp/c3.ppm", wait=1.0)
print("Shot 3 (after F2)")

send("quit")
time.sleep(0.5)
try: proc.wait(timeout=3)
except subprocess.TimeoutExpired: proc.kill()
os.close(master)

from PIL import Image
for i in range(4):
    src = f"/tmp/c{i}.ppm"
    dst = f"/tmp/c{i}.png"
    if os.path.exists(src):
        try:
            img = Image.open(src)
            img.save(dst)
            print(f"Converted {src} -> {dst}")
        except Exception as e:
            print(f"Convert failed: {e}")
